-- Datos de contacto que muestra la página web (orvexa).
-- Son públicos: cualquiera puede leerlos, sin iniciar sesión. Solo un admin los cambia
-- (desde la app: menú ⋮ → Página web).

create table public.site_contact (
  id smallint primary key default 1 check (id = 1),
  whatsapp text not null default '' check (whatsapp ~ '^[0-9]*$'), -- con código de país, solo dígitos: 50212345678
  phone text not null default '',     -- como se muestra: +502 1234 5678
  email text not null default '',
  city text not null default '',
  updated_at timestamptz not null default now()
);
insert into public.site_contact (id) values (1) on conflict (id) do nothing;

alter table public.site_contact enable row level security;

create policy site_contact_read on public.site_contact for select to anon, authenticated
  using (true);
create policy site_contact_admin on public.site_contact for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

grant select on public.site_contact to anon;
grant select, update on public.site_contact to authenticated;
