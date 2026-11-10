-- Cuando un proyecto pasa a "completado" (solo o a mano), sus asignaciones activas terminan
-- con la fecha de hoy y cada máquina vuelve a "disponible", salvo que siga asignada a otro
-- proyecto o esté en mantenimiento / fuera de servicio.
--
-- Si después el proyecto se reabre (corrigieron un reporte), las asignaciones no vuelven
-- solas: el admin las crea de nuevo, igual que al terminar una asignación a mano.

create or replace function public.release_project_machines()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  hoy date := (now() at time zone 'America/Guatemala')::date;
  maquinas uuid[];
begin
  if new.status <> 'completado' or old.status = 'completado' then return null; end if;

  with fin as (
    update public.assignments
       set active = false, end_date = coalesce(end_date, hoy)
     where project_id = new.id and active
    returning machine_id
  )
  select array_agg(distinct machine_id) into maquinas from fin;

  if maquinas is null then return null; end if;

  update public.machines m set status = 'disponible'
   where m.id = any(maquinas) and m.status = 'en_proyecto'
     and not exists (select 1 from public.assignments a where a.machine_id = m.id and a.active);

  return null;
end $$;

create trigger projects_release_machines
after update on public.projects
for each row execute function public.release_project_machines();

revoke execute on function public.release_project_machines() from public, anon, authenticated;

-- Proyectos que ya estaban completados con asignaciones abiertas
-- (primero las máquinas, mientras aún se ve qué asignaciones siguen abiertas).
update public.machines m set status = 'disponible'
 where m.status = 'en_proyecto'
   and exists (select 1 from public.assignments a join public.projects p on p.id = a.project_id
                where a.machine_id = m.id and a.active and p.status = 'completado')
   and not exists (select 1 from public.assignments a join public.projects p on p.id = a.project_id
                    where a.machine_id = m.id and a.active and p.status <> 'completado');

update public.assignments a
   set active = false, end_date = coalesce(a.end_date, (now() at time zone 'America/Guatemala')::date)
  from public.projects p
 where p.id = a.project_id and p.status = 'completado' and a.active;
