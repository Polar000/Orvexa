-- Tarifas fijas desde el primer reporte, para que lo ya trabajado no cambie de valor.
--
-- Asignación: el pago diario del operador y del ayudante se puede corregir mientras no haya
-- reportes. Después queda fijo; para otra tarifa se termina la asignación y se crea una nueva
-- (o se da un bono en la planilla). Si estaba en 0 (nunca se puso), se puede poner una vez.
--
-- Proyecto: la forma de cobro, el precio por inca y la tarifa por día quedan fijos desde el
-- primer reporte, porque el ingreso se calcula con el precio actual sobre todas las incas.
-- Para otro precio se crea un proyecto nuevo.
--
-- Desde el panel de Supabase (sin usuario de la app) se puede cambiar en casos excepcionales.

create or replace function public.lock_assignment_pay()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if not exists (select 1 from public.daily_reports where assignment_id = new.id) then return new; end if;

  if (new.operator_daily_pay is distinct from old.operator_daily_pay and old.operator_daily_pay <> 0)
     or (new.helper_daily_pay is distinct from old.helper_daily_pay and old.helper_daily_pay <> 0) then
    raise exception 'Esta asignación ya tiene reportes: el pago diario quedó fijo. Para otra tarifa, termina la asignación y crea una nueva.'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger assignments_lock_pay
before update of operator_daily_pay, helper_daily_pay on public.assignments
for each row execute function public.lock_assignment_pay();

create or replace function public.lock_project_billing()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if not exists (select 1 from public.daily_reports where project_id = new.id) then return new; end if;

  if new.billing_mode is distinct from old.billing_mode
     or (new.price_per_unit is distinct from old.price_per_unit and old.price_per_unit <> 0)
     or (new.daily_rate is distinct from old.daily_rate and old.daily_rate <> 0) then
    raise exception 'Este proyecto ya tiene reportes: el cobro quedó fijo. Para otro precio, crea un proyecto nuevo.'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger projects_lock_billing
before update of billing_mode, price_per_unit, daily_rate on public.projects
for each row execute function public.lock_project_billing();

-- Solo las usan los triggers: no se pueden llamar desde la app.
revoke execute on function public.lock_assignment_pay() from public, anon, authenticated;
revoke execute on function public.lock_project_billing() from public, anon, authenticated;
