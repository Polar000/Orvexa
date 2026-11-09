-- El proyecto pasa solo a "completado" cuando los reportes cubren el total de incas.
-- Va en la base (no en la app) porque el último reporte suele enviarlo un operador,
-- que no puede modificar proyectos, y el admin puede no tener la app abierta.
--
-- Vuelve a "activo" solo si estaba cubierto y deja de estarlo (corrigieron o borraron un
-- reporte, o subieron el total). Un proyecto completado a mano sin cubrir el total no se reabre.
-- Los proyectos sin total de incas (total_units = 0) nunca se completan solos.

create or replace function public.sync_project_completion(p_project uuid, p_delta bigint)
returns void language plpgsql security definer set search_path = public as $$
declare
  p public.projects;
  done bigint;
begin
  -- El bloqueo ordena reportes simultáneos: cada uno ve lo que el anterior ya guardó.
  select * into p from public.projects where id = p_project for update;
  if p.id is null or p.total_units <= 0 then return; end if;

  select coalesce(sum(units_done), 0) into done from public.daily_reports where project_id = p_project;

  if done >= p.total_units then
    if p.status <> 'completado' then
      update public.projects set status = 'completado' where id = p_project;
    end if;
  elsif p.status = 'completado' and done - p_delta >= p.total_units then
    update public.projects set status = 'activo' where id = p_project;
  end if;
end $$;

create or replace function public.reports_sync_project()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.sync_project_completion(new.project_id, new.units_done);
  elsif tg_op = 'DELETE' then
    perform public.sync_project_completion(old.project_id, -old.units_done);
  elsif new.project_id is distinct from old.project_id then
    perform public.sync_project_completion(old.project_id, -old.units_done);
    perform public.sync_project_completion(new.project_id, new.units_done);
  else
    perform public.sync_project_completion(new.project_id, new.units_done - old.units_done);
  end if;
  return null;
end $$;

create trigger daily_reports_sync_project
after insert or delete or update of units_done, project_id on public.daily_reports
for each row execute function public.reports_sync_project();

-- Si el admin cambia el total de incas, se recalcula en el mismo guardado.
create or replace function public.projects_total_changed()
returns trigger language plpgsql security definer set search_path = public as $$
declare done bigint;
begin
  if new.total_units is not distinct from old.total_units then return new; end if;
  select coalesce(sum(units_done), 0) into done from public.daily_reports where project_id = new.id;
  if new.total_units > 0 and done >= new.total_units then
    new.status := 'completado';
  elsif new.status = 'completado' and old.total_units > 0 and done >= old.total_units then
    new.status := 'activo';
  end if;
  return new;
end $$;

create trigger projects_total_changed
before update of total_units on public.projects
for each row execute function public.projects_total_changed();

-- Solo las usan los triggers: no se pueden llamar desde la app.
revoke execute on function public.sync_project_completion(uuid, bigint) from public, anon, authenticated;
revoke execute on function public.reports_sync_project() from public, anon, authenticated;
revoke execute on function public.projects_total_changed() from public, anon, authenticated;

-- Proyectos que ya estaban cubiertos.
update public.projects p set status = 'completado'
where p.status <> 'completado' and p.total_units > 0
  and (select coalesce(sum(units_done), 0) from public.daily_reports r where r.project_id = p.id) >= p.total_units;
