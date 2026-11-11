-- Cerrar una planilla antes de que termine el periodo ya no bloquea los días que faltan.
--
-- Antes: si la quincena del 1 al 15 se pagaba el día 9, quedaban cerrados también del 10 al 15
-- y los operadores no podían reportar esos días.
-- Ahora: al cerrar, el periodo se recorta hasta la fecha de pago (hoy, o la que elija el admin)
-- y los días restantes pasan a un periodo nuevo, abierto, que se paga después.
--
-- Además, dos periodos ya no pueden cruzarse en fechas (evita pagar el mismo día dos veces).

-- ---------------------------------------------------------------- arreglar lo que ya está cerrado
-- Periodos pagados antes de su fecha final: se recortan al día en que se pagaron, siempre que no
-- haya reportes ni ajustes con fecha posterior (esos sí entraron en el pago y no se tocan).
do $$
declare c record;
begin
  for c in
    select p.id, (p.paid_at at time zone 'America/Guatemala')::date as cut, p.end_date as old_end
      from public.payroll_periods p
     where p.status = 'pagado'
       and p.paid_at is not null
       and (p.paid_at at time zone 'America/Guatemala')::date between p.start_date and p.end_date - 1
       and not exists (select 1 from public.daily_reports r
                        where r.report_date > (p.paid_at at time zone 'America/Guatemala')::date
                          and r.report_date <= p.end_date)
       and not exists (select 1 from public.payroll_adjustments a
                        where a.adj_date > (p.paid_at at time zone 'America/Guatemala')::date
                          and a.adj_date <= p.end_date)
  loop
    update public.payroll_periods set end_date = c.cut where id = c.id;

    -- Periodos abiertos que se cruzaban con lo recortado: empiezan el día siguiente al corte.
    update public.payroll_periods set start_date = c.cut + 1
     where status = 'abierto' and start_date <= c.cut and end_date > c.cut;

    -- Si nadie cubre los días restantes, se crea el periodo abierto para ellos.
    if not exists (select 1 from public.payroll_periods o
                    where daterange(o.start_date, o.end_date, '[]') && daterange(c.cut + 1, c.old_end, '[]')) then
      insert into public.payroll_periods (start_date, end_date) values (c.cut + 1, c.old_end);
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------- periodos sin cruzarse
create or replace function public.check_payroll_period_overlap()
returns trigger language plpgsql security definer set search_path = public as $$
declare o public.payroll_periods;
begin
  select * into o from public.payroll_periods
   where id <> new.id
     and daterange(start_date, end_date, '[]') && daterange(new.start_date, new.end_date, '[]')
   limit 1;
  if o.id is not null then
    raise exception 'Ya hay un periodo del % al % que se cruza con esas fechas.',
      to_char(o.start_date, 'DD/MM/YYYY'), to_char(o.end_date, 'DD/MM/YYYY')
      using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger payroll_periods_no_overlap
before insert or update of start_date, end_date on public.payroll_periods
for each row execute function public.check_payroll_period_overlap();

revoke execute on function public.check_payroll_period_overlap() from public, anon, authenticated;

-- ---------------------------------------------------------------- cerrar hasta una fecha
-- p_until: último día que se paga. Si no se manda, hoy (hora de Guatemala).
-- Si es antes del final del periodo, el periodo se recorta y el resto queda en uno nuevo abierto.
drop function if exists public.close_payroll(uuid);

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
    insert into public.payroll_periods (start_date, end_date) values (cut + 1, old_end);
    per.end_date := cut;
  end if;

  insert into public.payroll_payments (period_id, person_id, person_name, role, days, gross, bonuses, advances, deductions, net)
  with work as (
    select r.operator_id as person_id, count(*) filter (where r.operator_pay > 0) as days, sum(r.operator_pay) as gross
      from public.daily_reports r
     where r.report_date between per.start_date and per.end_date and r.operator_id is not null
     group by r.operator_id
    union all
    select a.helper_id, count(*) filter (where r.helper_pay > 0), sum(r.helper_pay)
      from public.daily_reports r join public.assignments a on a.id = r.assignment_id
     where r.report_date between per.start_date and per.end_date and a.helper_id is not null and r.helper_pay > 0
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

revoke execute on function public.close_payroll(uuid, date) from public, anon;
grant execute on function public.close_payroll(uuid, date) to authenticated;
