-- Un proyecto no se finaliza mientras tenga planilla sin pagar.
--
-- - "Planilla sin pagar": reportes o adelantos, bonos y descuentos del proyecto con fecha que no
--   cae en un periodo ya pagado.
-- - Si los reportes cubren el total de incas pero falta pagar, el proyecto sigue activo.
-- - Al cerrar la planilla que paga lo último, el proyecto se completa solo (si ya cubrió el total).
-- - Si el admin lo intenta finalizar a mano con planilla pendiente, se le pide cerrar la planilla.

create or replace function public.project_payroll_pending(p_project uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.daily_reports r
     where r.project_id = p_project
       and not exists (select 1 from public.payroll_periods per
                        where per.status = 'pagado'
                          and (per.project_id = p_project or per.project_id is null)
                          and r.report_date between per.start_date and per.end_date)
  ) or exists (
    select 1 from public.payroll_adjustments a
     where a.project_id = p_project
       and not exists (select 1 from public.payroll_periods per
                        where per.status = 'pagado'
                          and (per.project_id = p_project or per.project_id is null)
                          and a.adj_date between per.start_date and per.end_date)
  );
$$;
revoke execute on function public.project_payroll_pending(uuid) from public, anon;
grant execute on function public.project_payroll_pending(uuid) to authenticated;

-- Corre después de projects_total_changed (orden alfabético de los disparadores BEFORE).
create or replace function public.projects_wait_payroll()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'completado' or old.status = 'completado' then return new; end if;
  if not public.project_payroll_pending(new.id) then return new; end if;

  -- Se completó solo (último reporte o cambio del total): queda como estaba hasta cerrar planilla.
  if pg_trigger_depth() > 1 or new.total_units is distinct from old.total_units then
    new.status := old.status;
    return new;
  end if;

  raise exception 'Este proyecto tiene planilla sin pagar: ciérrala antes de finalizarlo.'
    using errcode = 'P0001';
end $$;

create trigger projects_wait_payroll
before update of status, total_units on public.projects
for each row execute function public.projects_wait_payroll();

revoke execute on function public.projects_wait_payroll() from public, anon, authenticated;

-- Al cerrar planilla: si ya no queda nada por pagar y el avance cubre el total, se completa.
create or replace function public.complete_project_if_ready(p_project uuid)
returns void language plpgsql security definer set search_path = public as $$
declare p public.projects; done bigint;
begin
  select * into p from public.projects where id = p_project;
  if p.id is null or p.status = 'completado' or p.total_units <= 0 then return; end if;
  if public.project_payroll_pending(p_project) then return; end if;
  select coalesce(sum(units_done), 0) into done from public.daily_reports where project_id = p_project;
  if done >= p.total_units then
    update public.projects set status = 'completado' where id = p_project;
  end if;
end $$;
revoke execute on function public.complete_project_if_ready(uuid) from public, anon, authenticated;

create or replace function public.payroll_closed_complete_project()
returns trigger language plpgsql security definer set search_path = public as $$
declare x record;
begin
  if new.status <> 'pagado' or old.status = 'pagado' then return null; end if;
  -- Periodo de un proyecto, o uno antiguo sin proyecto (puede cubrir varios).
  for x in
    select id from public.projects
     where (new.project_id is not null and id = new.project_id)
        or (new.project_id is null and status <> 'completado')
  loop
    perform public.complete_project_if_ready(x.id);
  end loop;
  return null;
end $$;

create trigger payroll_periods_complete_project
after update of status on public.payroll_periods
for each row execute function public.payroll_closed_complete_project();

revoke execute on function public.payroll_closed_complete_project() from public, anon, authenticated;
