create table if not exists public.workshop_download_events (
  item_id uuid not null references public.workshop_items(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  downloaded_at timestamptz not null default now(),
  primary key (item_id, user_id)
);
alter table public.workshop_download_events enable row level security;
revoke all on public.workshop_download_events from anon, authenticated;
grant insert on public.workshop_download_events to authenticated;
drop policy if exists workshop_download_event_insert_own on public.workshop_download_events;
create policy workshop_download_event_insert_own on public.workshop_download_events
for insert to authenticated with check (user_id = (select auth.uid()));

create or replace function private.workshop_count_download()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.workshop_items
  set downloads = downloads + 1
  where id = new.item_id;
  return new;
end;
$$;
revoke all on function private.workshop_count_download() from public, anon, authenticated;
drop trigger if exists workshop_count_download_after_insert on public.workshop_download_events;
create trigger workshop_count_download_after_insert
after insert on public.workshop_download_events
for each row execute function private.workshop_count_download();

drop function if exists public.workshop_record_download(uuid);
