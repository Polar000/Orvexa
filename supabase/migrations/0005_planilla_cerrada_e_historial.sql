-- 1) Reportes de una planilla cerrada no se pueden crear, corregir ni borrar, tampoco el admin:
--    lo pagado debe coincidir con los reportes. Para cambiarlos hay que reabrir la planilla.
-- 2) Historial: cada corrección o borrado de un reporte guarda cómo estaba, cómo quedó y quién
--    lo hizo. Solo el admin lo puede ver y nadie lo puede modificar.

create or replace function public.check_report_payroll_open()
returns trigger language plpgsql security definer set search_path = public as $$
declare per public.payroll_periods;
begin
  -- Mantenimiento desde el panel de Supabase.
  if auth.uid() is null then return coalesce(new, old); end if;
  -- Borrado en cascada (se borró el proyecto o la asignación completa): los pagos ya quedaron
  -- guardados en payroll_payments, así que no se bloquea.
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then return old; end if;

  select * into per from public.payroll_periods
  where status = 'pagado'
    and ((tg_op <> 'INSERT' and old.report_date between start_date and end_date)
      or (tg_op <> 'DELETE' and new.report_date between start_date and end_date))
  limit 1;

  if per.id is not null then
    raise exception 'La planilla del % al % ya está cerrada: reábrela para cambiar reportes de esas fechas.',
      to_char(per.start_date, 'DD/MM/YYYY'), to_char(per.end_date, 'DD/MM/YYYY')
      using errcode = 'P0001';
  end if;
  return coalesce(new, old);
end $$;

-- Por el nombre corre después de daily_reports_check_active y antes de daily_reports_fill.
create trigger daily_reports_check_payroll
before insert or update or delete on public.daily_reports
for each row execute function public.check_report_payroll_open();

create table public.daily_report_changes (
  id bigint generated always as identity primary key,
  report_id uuid not null,          -- sin llave foránea: se conserva aunque borren el reporte
  project_id uuid,
  report_date date,
  action text not null check (action in ('update', 'delete')),
  changed_by uuid references public.profiles(id) on delete set null,
  changed_at timestamptz not null default now(),
  before jsonb,
  after jsonb
);
create index on public.daily_report_changes (report_id, changed_at desc);
create index on public.daily_report_changes (project_id, changed_at desc);

alter table public.daily_report_changes enable row level security;
create policy report_changes_admin_read on public.daily_report_changes for select to authenticated
  using ((select public.is_admin()));
-- Solo lo escribe el trigger: nadie desde la app puede agregar, cambiar ni borrar.
revoke all on public.daily_report_changes from anon, authenticated;
grant select on public.daily_report_changes to authenticated;

create or replace function public.log_report_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and to_jsonb(new) = to_jsonb(old) then return null; end if;
  insert into public.daily_report_changes (report_id, project_id, report_date, action, changed_by, before, after)
  values (old.id, old.project_id, old.report_date, lower(tg_op), auth.uid(), to_jsonb(old),
          case when tg_op = 'UPDATE' then to_jsonb(new) end);
  return null;
end $$;

create trigger daily_reports_log_change
after update or delete on public.daily_reports
for each row execute function public.log_report_change();

-- Solo las usan los triggers: no se pueden llamar desde la app.
revoke execute on function public.check_report_payroll_open() from public, anon, authenticated;
revoke execute on function public.log_report_change() from public, anon, authenticated;
