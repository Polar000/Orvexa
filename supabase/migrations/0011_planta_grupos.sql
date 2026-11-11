-- Módulo de planta: un encargado registra lo que hace cada grupo por día (estructuras y paneleo)
-- y paga a cada grupo por unidad hecha.
--
-- - Rol nuevo "encargado": solo ve la planta. El admin también la ve.
-- - Una sola planta (por ahora): nombre, totales a hacer y precio por estructura y por panel.
-- - Grupos: se paga al grupo completo (a su jefe).
-- - Registro diario por grupo: cada registro guarda el precio vigente ese día; si cambia el precio,
--   lo ya registrado no cambia.
-- - Pago: el encargado decide hasta qué fecha paga. Se paga desde el día siguiente al último pago.
--   Los días pagados quedan bloqueados. Solo el último pago se puede deshacer.
--
-- Nota: el valor nuevo del enum no se puede usar en esta misma transacción; por eso las funciones
-- comparan role::text.

alter type public.user_role add value if not exists 'encargado';

create or replace function public.is_plant_user()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                  where id = auth.uid() and active and role::text in ('admin', 'encargado'));
$$;
revoke execute on function public.is_plant_user() from public, anon;
grant execute on function public.is_plant_user() to authenticated;

-- ---------------------------------------------------------------- tablas
create table if not exists public.plant (
  id smallint primary key default 1 check (id = 1),
  name text not null default 'Planta',
  total_structures integer not null default 0 check (total_structures >= 0),
  total_panels integer not null default 0 check (total_panels >= 0),
  price_structure numeric(10,2) not null default 0 check (price_structure >= 0), -- Q por estructura
  price_panel numeric(10,2) not null default 0 check (price_panel >= 0),         -- Q por panel
  updated_at timestamptz not null default now()
);
insert into public.plant (id) values (1) on conflict (id) do nothing;

create table if not exists public.crews (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  leader text,
  phone text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.crew_payouts (
  id uuid primary key default gen_random_uuid(),
  start_date date not null,
  end_date date not null,
  paid_at timestamptz not null default now(),
  paid_by uuid references public.profiles(id) on delete set null,
  check (end_date >= start_date)
);

create table if not exists public.crew_payout_lines (
  id uuid primary key default gen_random_uuid(),
  payout_id uuid not null references public.crew_payouts(id) on delete cascade,
  crew_id uuid references public.crews(id) on delete set null,
  crew_name text not null,
  leader text,
  days integer not null default 0,
  structures integer not null default 0,
  panels integer not null default 0,
  amount numeric(12,2) not null default 0,
  unique (payout_id, crew_id)
);

create table if not exists public.crew_reports (
  id uuid primary key default gen_random_uuid(),
  crew_id uuid not null references public.crews(id) on delete restrict,
  report_date date not null,
  structures integer not null default 0 check (structures >= 0),
  panels integer not null default 0 check (panels >= 0),
  price_structure numeric(10,2) not null default 0,
  price_panel numeric(10,2) not null default 0,
  amount numeric(12,2) generated always as (structures * price_structure + panels * price_panel) stored,
  notes text,
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (crew_id, report_date)
);
create index if not exists crew_reports_date_idx on public.crew_reports (report_date);

-- ---------------------------------------------------------------- precio congelado y días pagados
create or replace function public.crew_report_before()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  paid_until date;
  pl public.plant;
begin
  select max(end_date) into paid_until from public.crew_payouts;
  if paid_until is not null then
    if (tg_op <> 'INSERT' and old.report_date <= paid_until)
       or (tg_op <> 'DELETE' and new.report_date <= paid_until) then
      raise exception 'Ese día ya está pagado (pagos hasta el %).', to_char(paid_until, 'DD/MM/YYYY')
        using errcode = 'P0001';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;

  if tg_op = 'INSERT' then
    select * into pl from public.plant where id = 1;
    new.price_structure := coalesce(pl.price_structure, 0);
    new.price_panel := coalesce(pl.price_panel, 0);
  else
    -- El precio queda como estaba el día que se registró.
    new.price_structure := old.price_structure;
    new.price_panel := old.price_panel;
    new.updated_at := now();
  end if;
  return new;
end $$;

drop trigger if exists crew_reports_before on public.crew_reports;
create trigger crew_reports_before
before insert or update or delete on public.crew_reports
for each row execute function public.crew_report_before();

-- ---------------------------------------------------------------- pagar hasta una fecha
create or replace function public.pay_crews(p_until date)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_start date;
  v_id uuid;
  today date := (now() at time zone 'America/Guatemala')::date;
begin
  if not public.is_plant_user() then raise exception 'Sin permiso'; end if;
  if p_until is null or p_until > today then
    raise exception 'Elige una fecha de hoy o anterior.' using errcode = 'P0001';
  end if;
  -- Un pago a la vez.
  perform pg_advisory_xact_lock(hashtext('pay_crews'));

  select max(end_date) + 1 into v_start from public.crew_payouts;
  if v_start is null then
    select min(report_date) into v_start from public.crew_reports;
  end if;
  if v_start is null or p_until < v_start
     or not exists (select 1 from public.crew_reports where report_date between v_start and p_until) then
    raise exception 'No hay trabajo por pagar hasta esa fecha.' using errcode = 'P0001';
  end if;

  insert into public.crew_payouts (start_date, end_date, paid_by) values (v_start, p_until, auth.uid())
  returning id into v_id;

  insert into public.crew_payout_lines (payout_id, crew_id, crew_name, leader, days, structures, panels, amount)
  select v_id, c.id, c.name, c.leader,
         count(*) filter (where r.structures > 0 or r.panels > 0),
         sum(r.structures), sum(r.panels), sum(r.amount)
    from public.crew_reports r join public.crews c on c.id = r.crew_id
   where r.report_date between v_start and p_until
   group by c.id, c.name, c.leader;

  return v_id;
end $$;
revoke execute on function public.pay_crews(date) from public, anon;
grant execute on function public.pay_crews(date) to authenticated;

-- Deshacer el último pago (para corregir un error). Los días vuelven a quedar abiertos.
create or replace function public.undo_last_crew_payout()
returns void language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if not public.is_plant_user() then raise exception 'Sin permiso'; end if;
  select id into v_id from public.crew_payouts order by end_date desc limit 1;
  if v_id is null then raise exception 'No hay pagos' using errcode = 'P0001'; end if;
  delete from public.crew_payouts where id = v_id;
end $$;
revoke execute on function public.undo_last_crew_payout() from public, anon;
grant execute on function public.undo_last_crew_payout() to authenticated;

revoke execute on function public.crew_report_before() from public, anon, authenticated;

-- ---------------------------------------------------------------- permisos
alter table public.plant enable row level security;
alter table public.crews enable row level security;
alter table public.crew_reports enable row level security;
alter table public.crew_payouts enable row level security;
alter table public.crew_payout_lines enable row level security;

drop policy if exists plant_read on public.plant;
drop policy if exists plant_write on public.plant;
create policy plant_read on public.plant for select to authenticated using ((select public.is_plant_user()));
create policy plant_write on public.plant for update to authenticated
  using ((select public.is_plant_user())) with check ((select public.is_plant_user()));

drop policy if exists crews_all on public.crews;
create policy crews_all on public.crews for all to authenticated
  using ((select public.is_plant_user())) with check ((select public.is_plant_user()));

drop policy if exists crew_reports_all on public.crew_reports;
create policy crew_reports_all on public.crew_reports for all to authenticated
  using ((select public.is_plant_user())) with check ((select public.is_plant_user()));

-- Pagos: solo lectura; se crean y deshacen con las funciones.
drop policy if exists crew_payouts_read on public.crew_payouts;
create policy crew_payouts_read on public.crew_payouts for select to authenticated
  using ((select public.is_plant_user()));
drop policy if exists crew_payout_lines_read on public.crew_payout_lines;
create policy crew_payout_lines_read on public.crew_payout_lines for select to authenticated
  using ((select public.is_plant_user()));

revoke insert, update, delete on public.crew_payouts, public.crew_payout_lines from anon, authenticated;
revoke insert, delete on public.plant from anon, authenticated;
