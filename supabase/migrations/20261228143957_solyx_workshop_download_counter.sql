create or replace function public.workshop_record_download(p_item_id uuid)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare v_downloads bigint;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  update public.workshop_items
  set downloads = downloads + 1, updated_at = now()
  where id = p_item_id
  returning downloads into v_downloads;
  if v_downloads is null then
    raise exception 'Workshop item not found' using errcode = 'P0002';
  end if;
  return v_downloads;
end;
$$;
revoke all on function public.workshop_record_download(uuid) from public, anon;
grant execute on function public.workshop_record_download(uuid) to authenticated;
