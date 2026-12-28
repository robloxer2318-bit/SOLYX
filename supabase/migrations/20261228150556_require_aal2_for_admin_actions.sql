-- Require a second factor for every global administrator authorization check.
-- This applies even when an admin has not yet enrolled MFA: admin access remains denied until AAL2.
create or replace function private.has_admin_access()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
     and (select auth.jwt()->>'aal') = 'aal2'
     and exists (
       select 1
       from account.user_roles ur
       join account.roles r on r.role_id = ur.role_id
       where ur.user_id = (select auth.uid())
         and ur.revoked_at is null
         and r.role_key in ('founder', 'administrator')
         and r.scope = 'global'
         and ur.product_key is null
     );
$function$;

-- The founder-only assignment entrypoint performs its own role check, so gate it explicitly too.
create or replace function account.assign_administrator(p_user_id uuid)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_role_id smallint;
  v_assignment_id bigint;
begin
  if v_actor is null or (select auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'An authenticated Founder with AAL2 is required' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from account.user_roles ur
    join account.roles r on r.role_id = ur.role_id
    where ur.user_id = v_actor
      and r.role_key = 'founder'
      and r.scope = 'global'
      and ur.revoked_at is null
      and ur.product_key is null
  ) then
    raise exception 'Only an active global Founder may assign Administrator' using errcode = '42501';
  end if;

  select role_id into v_role_id
  from account.roles
  where role_key = 'administrator' and scope = 'global';

  if v_role_id is null then
    raise exception 'Administrator role is not configured' using errcode = '23503';
  end if;

  select user_role_id into v_assignment_id
  from account.user_roles
  where user_id = p_user_id
    and role_id = v_role_id
    and product_key is null
    and revoked_at is null;

  if v_assignment_id is not null then
    return v_assignment_id;
  end if;

  perform set_config('solyx.authorized_admin_assignment', 'on', true);
  insert into account.user_roles (user_id, role_id, product_key, assigned_by)
  values (p_user_id, v_role_id, null, v_actor)
  returning user_role_id into v_assignment_id;
  perform set_config('solyx.authorized_admin_assignment', 'off', true);

  return v_assignment_id;
end;
$function$;
