-- Los operadores solo registran o corrigen reportes si el proyecto está "activo".
-- El admin no tiene esta restricción.
--
-- Excepción: reportes guardados en el teléfono sin señal. Si el proyecto dejó de estar activo
-- mientras tanto, se aceptan los que tengan fecha de hasta el último día en que estuvo activo.
-- Así, si dos máquinas trabajan el último día y una completa el proyecto, la otra no pierde
-- su reporte. La app ya no deja crear reportes en ese estado, así que esto solo cubre envíos pendientes.

alter table public.projects add column last_active_on date;

create or replace function public.track_project_active_day()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'activo' and new.status <> 'activo' then
    new.last_active_on := (now() at time zone 'America/Guatemala')::date;
  end if;
  return new;
end $$;

-- El nombre importa: Postgres corre los BEFORE por orden alfabético y este debe ir después de
-- projects_total_changed, que también puede cambiar el estado.
create trigger projects_track_active_day
before update on public.projects
for each row execute function public.track_project_active_day();

create or replace function public.check_report_project_active()
returns trigger language plpgsql security definer set search_path = public as $$
declare p public.projects;
begin
  if auth.uid() is null or public.is_admin() then return new; end if;

  select pr.* into p
  from public.assignments a join public.projects pr on pr.id = a.project_id
  where a.id = new.assignment_id;

  -- Sin asignación: lo rechaza fill_daily_report.
  if p.id is null or p.status = 'activo' or new.report_date <= p.last_active_on then
    return new;
  end if;

  raise exception 'El proyecto no está activo: no se pueden registrar ni corregir reportes.'
    using errcode = 'P0001';
end $$;

-- Por el nombre corre antes de daily_reports_fill.
create trigger daily_reports_check_active
before insert or update on public.daily_reports
for each row execute function public.check_report_project_active();

-- Solo las usan los triggers: no se pueden llamar desde la app.
revoke execute on function public.track_project_active_day() from public, anon, authenticated;
revoke execute on function public.check_report_project_active() from public, anon, authenticated;
