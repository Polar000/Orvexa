-- Planilla por proyecto, con quincenas que se crean solas.
--
-- - Cada periodo de planilla pertenece a un proyecto. Al cerrarlo se paga solo a la gente de ese
--   proyecto, y solo se bloquean los reportes de ese proyecto en esas fechas.
-- - Dos periodos del mismo proyecto no pueden cruzarse; los de proyectos distintos sí.
-- - Las quincenas se crean solas: al crear el proyecto (o cambiar su fecha de inicio) y cuando
--   llega un reporte o un adelanto, bono o descuento de un día sin periodo.
-- - Adelantos, bonos y descuentos se cargan a un proyecto: el que diga el admin o, si no dice,
--   el proyecto donde estaba la persona en esa fecha.
-- - Periodos anteriores a este cambio (sin proyecto) siguen valiendo para todos los proyectos.
-- - La fecha de inicio del proyecto pasa a ser obligatoria.

-- ---------------------------------------------------------------- quitar la versión anterior
-- (una primera versión de esta migración creaba quincenas para toda la empresa)
drop trigger if exists daily_reports_ensure_period on public.daily_reports;
drop trigger if exists payroll_adjustments_ensure_period on public.payroll_adjustments;
drop trigger if exists payroll_adjustments_fill_project on public.payroll_adjustments;
drop trigger if exists projects_ensure_period on public.projects;
drop function if exists public.ensure_payroll_period(date);

-- ---------------------------------------------------------------- columnas
alter table public.payroll_periods
  add column if not exists project_id uuid references public.projects(id) on delete set null;
create index if not exists payroll_periods_project_start_idx on public.payroll_periods (project_id, start_date);

alter table public.payroll_adjustments
  add column if not exists project_id uuid references public.projects(id) on delete set null;
create index if not exists payroll_adjustments_project_date_idx on public.payroll_adjustments (project_id, adj_date);

update public.projects set start_date = (created_at at time zone 'America/Guatemala')::date where start_date is null;
alter table public.projects alter column start_date set default ((now() at time zone 'America/Guatemala')::date);
alter table public.projects alter column start_date set not null;

-- ---------------------------------------------------------------- proyecto de una persona en una fecha
create or replace function public.project_of_person_on(p_person uuid, p_day date)
returns uuid language sql stable security definer set search_path = public as $$
  select a.project_id from public.assignments a
   where (a.operator_id = p_person or a.helper_id = p_person)
   order by (a.start_date <= p_day and (a.end_date is null or a.end_date >= p_day)) desc,
            a.active desc, a.start_date desc
   limit 1;
$$;
revoke execute on function public.project_of_person_on(uuid, date) from public, anon;
grant execute on function public.project_of_person_on(uuid, date) to authenticated;

-- Ajustes sin proyecto: se cargan al proyecto de la persona en esa fecha.
create or replace function public.fill_adjustment_project()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.project_id is null then
    new.project_id := public.project_of_person_on(new.person_id, new.adj_date);
  end if;
  if new.project_id is null then
    raise exception 'Esa persona no tiene proyecto asignado: elige a qué proyecto cargar el ajuste.'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- periodos sin cruzarse (por proyecto)
-- Reemplaza la regla de 0008: ahora solo choca con periodos del mismo proyecto
-- (o con los antiguos sin proyecto, que valen para todos).
create or replace function public.check_payroll_period_overlap()
returns trigger language plpgsql security definer set search_path = public as $$
declare o public.payroll_periods;
begin
  if new.project_id is null and (tg_op = 'INSERT' or old.project_id is not null) then
    raise exception 'Elige el proyecto del periodo.' using errcode = 'P0001';
  end if;
  select * into o from public.payroll_periods
   where id <> new.id
     and (project_id is not distinct from new.project_id or project_id is null or new.project_id is null)
     and daterange(start_date, end_date, '[]') && daterange(new.start_date, new.end_date, '[]')
   limit 1;
  if o.id is not null then
    raise exception 'Ya hay un periodo del % al % que se cruza con esas fechas.',
      to_char(o.start_date, 'DD/MM/YYYY'), to_char(o.end_date, 'DD/MM/YYYY')
      using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists payroll_periods_no_overlap on public.payroll_periods;
create trigger payroll_periods_no_overlap
before insert or update of start_date, end_date, project_id on public.payroll_periods
for each row execute function public.check_payroll_period_overlap();

-- ---------------------------------------------------------------- crear la quincena sola
create or replace function public.ensure_payroll_period(p_project uuid, p_day date)
returns void language plpgsql security definer set search_path = public as $$
declare
  q_start date;
  q_end date;
begin
  if p_project is null or p_day is null then return; end if;
  -- Dos reportes al mismo tiempo no deben crear dos periodos.
  perform pg_advisory_xact_lock(hashtext('ensure_payroll_period'), hashtext(p_project::text));

  if exists (select 1 from public.payroll_periods
              where (project_id = p_project or project_id is null)
                and p_day between start_date and end_date) then
    return;
  end if;

  if extract(day from p_day) <= 15 then
    q_start := date_trunc('month', p_day)::date;
    q_end := q_start + 14;
  else
    q_start := date_trunc('month', p_day)::date + 15;
    q_end := (date_trunc('month', p_day) + interval '1 month - 1 day')::date;
  end if;

  -- Sin cruzarse con los periodos que ya existen antes o después de ese día.
  select greatest(q_start, coalesce(max(end_date) + 1, q_start)) into q_start
    from public.payroll_periods
   where (project_id = p_project or project_id is null) and end_date < p_day and end_date >= q_start;
  select least(q_end, coalesce(min(start_date) - 1, q_end)) into q_end
    from public.payroll_periods
   where (project_id = p_project or project_id is null) and start_date > p_day and start_date <= q_end;

  insert into public.payroll_periods (project_id, start_date, end_date) values (p_project, q_start, q_end);
end $$;

create or replace function public.payroll_period_for_report()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.project_id, new.report_date);
  return null;
end $$;

create or replace function public.payroll_period_for_adjustment()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.project_id, new.adj_date);
  return null;
end $$;

create or replace function public.payroll_period_for_project()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.id, new.start_date);
  return null;
end $$;

create trigger payroll_adjustments_fill_project
before insert or update of project_id, person_id, adj_date on public.payroll_adjustments
for each row execute function public.fill_adjustment_project();

create trigger daily_reports_ensure_period
after insert or update of report_date, project_id on public.daily_reports
for each row execute function public.payroll_period_for_report();

create trigger payroll_adjustments_ensure_period
after insert or update of adj_date, project_id on public.payroll_adjustments
for each row execute function public.payroll_period_for_adjustment();

create trigger projects_ensure_period
after insert or update of start_date on public.projects
for each row execute function public.payroll_period_for_project();

-- ---------------------------------------------------------------- bloqueo por proyecto
-- Un periodo pagado solo bloquea los reportes de su proyecto.
create or replace function public.check_report_payroll_open()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  per public.payroll_periods;
  new_project uuid;
begin
  -- Mantenimiento desde el panel de Supabase.
  if auth.uid() is null then return coalesce(new, old); end if;
  -- Borrado en cascada (se borró el proyecto o la asignación completa): los pagos ya quedaron
  -- guardados en payroll_payments, así que no se bloquea.
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then return old; end if;

  -- Este disparador corre antes del que llena project_id: se toma de la asignación.
  if tg_op <> 'DELETE' then
    new_project := coalesce(new.project_id, (select project_id from public.assignments where id = new.assignment_id));
  end if;

  select * into per from public.payroll_periods
  where status = 'pagado'
    and ((tg_op <> 'INSERT' and old.report_date between start_date and end_date
          and (project_id is null or project_id = old.project_id))
      or (tg_op <> 'DELETE' and new.report_date between start_date and end_date
          and (project_id is null or project_id = new_project)))
  limit 1;

  if per.id is not null then
    raise exception 'La planilla del % al % ya está cerrada: reábrela para cambiar reportes de esas fechas.',
      to_char(per.start_date, 'DD/MM/YYYY'), to_char(per.end_date, 'DD/MM/YYYY')
      using errcode = 'P0001';
  end if;
  return coalesce(new, old);
end $$;

-- ---------------------------------------------------------------- cerrar: solo la gente del proyecto
create or replace function public.close_payroll(p_period uuid, p_until date default null)
returns integer language plpgsql security definer set search_path = public as $$
declare
  per public.payroll_periods;
  n integer;
  cut date;
  old_end date;
begin
  if not public.is_admin() then raise exception 'Solo administradores'; end if;
  select * into per from public.payroll_periods where id = p_period for update;
  if per.id is null then raise exception 'Periodo no existe'; end if;
  if per.status = 'pagado' then raise exception 'El periodo ya está cerrado'; end if;

  cut := least(per.end_date, coalesce(p_until, (now() at time zone 'America/Guatemala')::date));
  if cut < per.start_date then
    raise exception 'El periodo empieza el %: todavía no se puede cerrar.', to_char(per.start_date, 'DD/MM/YYYY')
      using errcode = 'P0001';
  end if;

  if cut < per.end_date then
    old_end := per.end_date;
    update public.payroll_periods set end_date = cut where id = p_period;
    insert into public.payroll_periods (project_id, start_date, end_date) values (per.project_id, cut + 1, old_end);
    per.end_date := cut;
  end if;

  insert into public.payroll_payments (period_id, person_id, person_name, role, days, gross, bonuses, advances, deductions, net)
  with rep as (
    select r.* from public.daily_reports r
     where r.report_date between per.start_date and per.end_date
       and (per.project_id is null or r.project_id = per.project_id)
  ), work as (
    select r.operator_id as person_id, count(*) filter (where r.operator_pay > 0) as days, sum(r.operator_pay) as gross
      from rep r
     where r.operator_id is not null
     group by r.operator_id
    union all
    select a.helper_id, count(*) filter (where r.helper_pay > 0), sum(r.helper_pay)
      from rep r join public.assignments a on a.id = r.assignment_id
     where a.helper_id is not null and r.helper_pay > 0
     group by a.helper_id
  ), w as (
    select person_id, sum(days)::int days, sum(gross) gross from work group by person_id
  ), adj as (
    select person_id,
           sum(amount) filter (where kind = 'bono') bonuses,
           sum(amount) filter (where kind = 'adelanto') advances,
           sum(amount) filter (where kind = 'descuento') deductions
      from public.payroll_adjustments
     where adj_date between per.start_date and per.end_date
       and (per.project_id is null or project_id = per.project_id)
     group by person_id
  ), people as (
    select person_id from w union select person_id from adj
  )
  select p_period, pr.id, pr.full_name, pr.role::text,
         coalesce(w.days, 0), coalesce(w.gross, 0),
         coalesce(adj.bonuses, 0), coalesce(adj.advances, 0), coalesce(adj.deductions, 0),
         coalesce(w.gross, 0) + coalesce(adj.bonuses, 0) - coalesce(adj.advances, 0) - coalesce(adj.deductions, 0)
    from people
    join public.profiles pr on pr.id = people.person_id
    left join w on w.person_id = people.person_id
    left join adj on adj.person_id = people.person_id;
  get diagnostics n = row_count;

  update public.payroll_periods set status = 'pagado', paid_at = now() where id = p_period;
  return n;
end $$;

-- ---------------------------------------------------------------- el operador ve los periodos de sus proyectos
-- (para saber qué días ya están cerrados, aunque no tenga pago en ellos)
drop policy if exists periods_mine on public.payroll_periods;
create policy periods_mine on public.payroll_periods for select to authenticated
  using (id in (select period_id from public.payroll_payments where person_id = (select auth.uid()))
      or project_id in (select project_id from public.assignments where id in (select public.my_assignment_ids()))
      or project_id is null);

revoke execute on function public.fill_adjustment_project() from public, anon, authenticated;
revoke execute on function public.ensure_payroll_period(uuid, date) from public, anon, authenticated;
revoke execute on function public.payroll_period_for_report() from public, anon, authenticated;
revoke execute on function public.payroll_period_for_adjustment() from public, anon, authenticated;
revoke execute on function public.payroll_period_for_project() from public, anon, authenticated;

-- ---------------------------------------------------------------- lo que ya existe
-- Ajustes anteriores: se cargan al proyecto de la persona en su fecha.
update public.payroll_adjustments set project_id = public.project_of_person_on(person_id, adj_date)
 where project_id is null;

-- Periodos abiertos sin proyecto y sin pagos: se quitan y se crean de nuevo por proyecto.
delete from public.payroll_periods p
 where p.project_id is null and p.status = 'abierto'
   and not exists (select 1 from public.payroll_payments pp where pp.period_id = p.id);

-- Quincenas para proyectos que siguen abiertos (desde su inicio y la de hoy) y para reportes o
-- ajustes de días sin periodo.
do $$
declare x record;
begin
  for x in
    select project_id, d from (
      select id as project_id, start_date as d from public.projects where status <> 'completado'
      union select id, greatest(start_date, (now() at time zone 'America/Guatemala')::date)
        from public.projects where status <> 'completado'
      union select project_id, report_date from public.daily_reports
      union select project_id, adj_date from public.payroll_adjustments where project_id is not null
    ) y order by project_id, d
  loop
    perform public.ensure_payroll_period(x.project_id, x.d);
  end loop;
end $$;
