create table if not exists public.workshop_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 3 and 64),
  description text not null default '' check (char_length(description) <= 1200),
  category text not null default 'other' check (category in ('games','maps','mods','skins','tools','other')),
  package_path text not null,
  package_name text not null check (char_length(package_name) between 1 and 180),
  package_size bigint not null check (package_size between 1 and 104857600),
  package_mime text not null check (package_mime = 'application/zip'),
  cover_path text,
  downloads bigint not null default 0 check (downloads >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint workshop_package_owner_path check (split_part(package_path, '/', 1) = user_id::text),
  constraint workshop_cover_owner_path check (cover_path is null or split_part(cover_path, '/', 1) = user_id::text)
);
create index if not exists workshop_items_created_at_idx on public.workshop_items (created_at desc);
create index if not exists workshop_items_category_created_idx on public.workshop_items (category, created_at desc);
create index if not exists workshop_items_owner_created_idx on public.workshop_items (user_id, created_at desc);
alter table public.workshop_items enable row level security;
revoke all on public.workshop_items from anon;
grant select, insert, update, delete on public.workshop_items to authenticated;
drop policy if exists workshop_items_read on public.workshop_items;
create policy workshop_items_read on public.workshop_items for select to authenticated using (true);
drop policy if exists workshop_items_insert_own on public.workshop_items;
create policy workshop_items_insert_own on public.workshop_items for insert to authenticated
with check (user_id = (select auth.uid()) and split_part(package_path, '/', 1) = (select auth.uid())::text and (cover_path is null or split_part(cover_path, '/', 1) = (select auth.uid())::text));
drop policy if exists workshop_items_update_own on public.workshop_items;
create policy workshop_items_update_own on public.workshop_items for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()) and split_part(package_path, '/', 1) = (select auth.uid())::text and (cover_path is null or split_part(cover_path, '/', 1) = (select auth.uid())::text));
drop policy if exists workshop_items_delete_own on public.workshop_items;
create policy workshop_items_delete_own on public.workshop_items for delete to authenticated using (user_id = (select auth.uid()));
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('solyx-workshop', 'solyx-workshop', false, 104857600, array['application/zip','image/png','image/jpeg','image/webp'])
on conflict (id) do update set public = false, file_size_limit = 104857600, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists workshop_storage_read on storage.objects;
create policy workshop_storage_read on storage.objects for select to authenticated
using (bucket_id = 'solyx-workshop' and ((storage.foldername(name))[1] = (select auth.uid())::text or exists (select 1 from public.workshop_items wi where wi.package_path = name or wi.cover_path = name)));
drop policy if exists workshop_storage_insert_own on storage.objects;
create policy workshop_storage_insert_own on storage.objects for insert to authenticated with check (bucket_id = 'solyx-workshop' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists workshop_storage_update_own on storage.objects;
create policy workshop_storage_update_own on storage.objects for update to authenticated using (bucket_id = 'solyx-workshop' and (storage.foldername(name))[1] = (select auth.uid())::text) with check (bucket_id = 'solyx-workshop' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists workshop_storage_delete_own on storage.objects;
create policy workshop_storage_delete_own on storage.objects for delete to authenticated using (bucket_id = 'solyx-workshop' and (storage.foldername(name))[1] = (select auth.uid())::text);
