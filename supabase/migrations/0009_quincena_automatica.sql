-- La planilla se crea sola: nadie tiene que crear la quincena a mano.
--
-- - Al crear un proyecto (o cambiar su fecha de inicio) se crea la quincena de esa fecha.
-- - Al llegar un reporte, adelanto, bono o descuento de un día que no tiene periodo, se crea su
--   quincena (del 1 al 15, o del 16 a fin de mes).
-- - Si ya hay periodos alrededor (por ejemplo, uno recortado al cerrarse antes de tiempo), la
--   quincena nueva se ajusta para no cruzarse con ellos.
-- - El admin puede seguir creando periodos a mano (por semana, por ejemplo).
--
-- Además, la fecha de inicio del proyecto pasa a ser obligatoria.

create or replace function public.ensure_payroll_period(p_day date)
returns void language plpgsql security definer set search_path = public as $$
declare
  q_start date;
  q_end date;
begin
  if p_day is null then return; end if;
  -- Dos reportes del mismo día al mismo tiempo no deben crear dos periodos.
  perform pg_advisory_xact_lock(hashtext('ensure_payroll_period'));

  if exists (select 1 from public.payroll_periods where p_day between start_date and end_date) then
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
    from public.payroll_periods where end_date < p_day and end_date >= q_start;
  select least(q_end, coalesce(min(start_date) - 1, q_end)) into q_end
    from public.payroll_periods where start_date > p_day and start_date <= q_end;

  insert into public.payroll_periods (start_date, end_date) values (q_start, q_end);
end $$;

revoke execute on function public.ensure_payroll_period(date) from public, anon, authenticated;

-- ---------------------------------------------------------------- disparadores
create or replace function public.payroll_period_for_report()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.report_date);
  return null;
end $$;

create trigger daily_reports_ensure_period
after insert or update of report_date on public.daily_reports
for each row execute function public.payroll_period_for_report();

create or replace function public.payroll_period_for_adjustment()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.adj_date);
  return null;
end $$;

create trigger payroll_adjustments_ensure_period
after insert or update of adj_date on public.payroll_adjustments
for each row execute function public.payroll_period_for_adjustment();

create or replace function public.payroll_period_for_project()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.ensure_payroll_period(new.start_date);
  return null;
end $$;

create trigger projects_ensure_period
after insert or update of start_date on public.projects
for each row execute function public.payroll_period_for_project();

revoke execute on function public.payroll_period_for_report() from public, anon, authenticated;
revoke execute on function public.payroll_period_for_adjustment() from public, anon, authenticated;
revoke execute on function public.payroll_period_for_project() from public, anon, authenticated;

-- ---------------------------------------------------------------- fecha de inicio obligatoria
update public.projects set start_date = (created_at at time zone 'America/Guatemala')::date where start_date is null;
alter table public.projects alter column start_date set default ((now() at time zone 'America/Guatemala')::date);
alter table public.projects alter column start_date set not null;

-- ---------------------------------------------------------------- lo que ya existe
-- Quincenas para proyectos que siguen abiertos y para reportes o ajustes sin periodo.
select public.ensure_payroll_period(d) from (
  select start_date d from public.projects where status <> 'completado'
  union select report_date from public.daily_reports
  union select adj_date from public.payroll_adjustments
) x order by d;
