-- Documentos del personal: DPI, antecedentes, CV, licencia, etc.
-- Son datos sensibles: solo los administradores pueden verlos, subirlos o borrarlos.
-- Archivos en el bucket privado "personal", ruta <id de la persona>/<id del documento>.<ext>

create table public.person_documents (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind <> ''),
  title text not null default '',
  path text not null unique,
  mime text not null,
  size_bytes integer,
  expires_on date,
  uploaded_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index person_documents_profile_idx on public.person_documents (profile_id);
create index person_documents_uploaded_by_idx on public.person_documents (uploaded_by);

alter table public.person_documents enable row level security;
create policy person_documents_admin on public.person_documents for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('personal', 'personal', false, 15728640, array['image/jpeg', 'image/png', 'application/pdf'])
on conflict (id) do nothing;

create policy personal_select on storage.objects for select to authenticated
  using (bucket_id = 'personal' and (select public.is_admin()));
create policy personal_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'personal' and (select public.is_admin()));
create policy personal_update on storage.objects for update to authenticated
  using (bucket_id = 'personal' and (select public.is_admin()));
create policy personal_delete on storage.objects for delete to authenticated
  using (bucket_id = 'personal' and (select public.is_admin()));
