-- KeyGuard manages privileged roles and invite secrets; every operation requires AAL2.
create or replace function public.keyguard_create_admin_invite()
returns table(invite_code text, expires_at timestamp with time zone)
language plpgsql security definer set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_role_id smallint;
  v_code text;
  v_expires timestamptz;
begin
  if v_actor is null or (select auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'Founder authentication with AAL2 is required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from account.user_roles ur join account.roles r on r.role_id = ur.role_id
    where ur.user_id = v_actor and r.role_key = 'founder' and r.scope = 'global'
      and ur.product_key is null and ur.revoked_at is null
  ) then
    raise exception 'Only an active Founder may issue KeyGuard Administrator invites' using errcode = '42501';
  end if;
  select role_id into v_role_id from account.roles
  where role_key = 'administrator' and scope = 'global';
  if v_role_id is null then raise exception 'Global Administrator role is not configured' using errcode = '23503'; end if;
  v_code := encode(extensions.gen_random_bytes(32), 'hex');
  v_expires := clock_timestamp() + interval '15 minutes';
  insert into public.access_invites (code_hash, invite_type, target_role_id, issued_by, expires_at)
  values (encode(extensions.digest(convert_to(v_code, 'UTF8'), 'sha256'), 'hex'), 'keyguard_admin', v_role_id, v_actor, v_expires);
  insert into core.audit_events (product_key, actor_user_id, event_type, target_type, target_id, details)
  values ('admin', v_actor, 'keyguard.invite.created', 'public.access_invites', null,
          jsonb_build_object('invite_type', 'keyguard_admin', 'expires_at', v_expires));
  return query select v_code, v_expires;
end;
$function$;

create or replace function public.keyguard_list_admin_invites()
returns table(invite_id uuid, created_at timestamp with time zone, expires_at timestamp with time zone,
               consumed_at timestamp with time zone, consumed_by uuid, revoked_at timestamp with time zone, status text)
language plpgsql security definer set search_path = ''
as $function$
declare v_actor uuid := auth.uid();
begin
  if v_actor is null or (select auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'Founder authentication with AAL2 is required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from account.user_roles ur join account.roles r on r.role_id = ur.role_id
    where ur.user_id = v_actor and r.role_key = 'founder' and r.scope = 'global'
      and ur.product_key is null and ur.revoked_at is null
  ) then
    raise exception 'Only an active Founder may view KeyGuard Administrator invites' using errcode = '42501';
  end if;
  return query
  select i.id, i.created_at, i.expires_at, i.consumed_at, i.consumed_by, i.revoked_at,
         case when i.consumed_at is not null then 'consumed'
              when i.revoked_at is not null then 'revoked'
              when i.expires_at <= clock_timestamp() then 'expired'
              else 'active' end
  from public.access_invites i where i.invite_type = 'keyguard_admin'
  order by i.created_at desc limit 100;
end;
$function$;

create or replace function public.keyguard_revoke_admin_invite(p_invite_id uuid)
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare v_actor uuid := auth.uid(); v_invite public.access_invites%rowtype;
begin
  if v_actor is null or (select auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'Founder authentication with AAL2 is required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from account.user_roles ur join account.roles r on r.role_id = ur.role_id
    where ur.user_id = v_actor and r.role_key = 'founder' and r.scope = 'global'
      and ur.product_key is null and ur.revoked_at is null
  ) then
    raise exception 'Only an active Founder may revoke KeyGuard Administrator invites' using errcode = '42501';
  end if;
  update public.access_invites set revoked_at = clock_timestamp(), revoked_by = v_actor
  where id = p_invite_id and invite_type = 'keyguard_admin' and consumed_at is null
    and revoked_at is null and expires_at > clock_timestamp()
  returning * into v_invite;
  if not found then return false; end if;
  insert into core.audit_events (product_key, actor_user_id, event_type, target_type, target_id, details)
  values ('admin', v_actor, 'keyguard.invite.revoked', 'public.access_invites', v_invite.id::text,
          jsonb_build_object('invite_type', 'keyguard_admin', 'issued_by', v_invite.issued_by, 'expires_at', v_invite.expires_at));
  return true;
end;
$function$;

create or replace function public.keyguard_redeem_admin_invite(p_invite_code text)
returns bigint language plpgsql security definer set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_invite public.access_invites%rowtype;
  v_role_id smallint;
  v_assignment_id bigint;
begin
  if v_actor is null or (select auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'Authentication with AAL2 is required to redeem an Administrator invite' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.identities i where i.user_id = v_actor and i.provider = 'discord'
                 and nullif(trim(i.provider_id), '') is not null) then
    raise exception 'Link a Discord account before redeeming a KeyGuard invite' using errcode = '42501';
  end if;
  if p_invite_code is null or length(trim(p_invite_code)) <> 64
     or trim(p_invite_code) !~ '^[0-9a-fA-F]{64}$' then
    raise exception 'Invalid or expired invite' using errcode = '22023';
  end if;
  update public.access_invites set consumed_at = clock_timestamp(), consumed_by = v_actor
  where code_hash = encode(extensions.digest(convert_to(lower(trim(p_invite_code)), 'UTF8'), 'sha256'), 'hex')
    and invite_type = 'keyguard_admin' and expires_at > clock_timestamp()
    and consumed_at is null and revoked_at is null returning * into v_invite;
  if not found then raise exception 'Invalid, expired, revoked, or already used invite' using errcode = '42501'; end if;
  select role_id into v_role_id from account.roles where role_key = 'administrator' and scope = 'global';
  if v_role_id is null or v_invite.target_role_id is distinct from v_role_id then
    raise exception 'Invite role configuration mismatch' using errcode = '23514';
  end if;
  select user_role_id into v_assignment_id from account.user_roles
  where user_id = v_actor and role_id = v_role_id and product_key is null and revoked_at is null limit 1;
  if v_assignment_id is null then
    perform set_config('solyx.authorized_admin_assignment', 'on', true);
    insert into account.user_roles (user_id, role_id, product_key, assigned_by)
    values (v_actor, v_role_id, null, v_invite.issued_by) returning user_role_id into v_assignment_id;
    perform set_config('solyx.authorized_admin_assignment', 'off', true);
  end if;
  insert into core.audit_events (product_key, actor_user_id, event_type, target_type, target_id, details)
  values ('admin', v_actor, 'keyguard.invite.redeemed', 'public.access_invites', v_invite.id::text,
          jsonb_build_object('invite_type', 'keyguard_admin', 'issued_by', v_invite.issued_by,
                             'role_assignment_id', v_assignment_id,
                             'discord_user_id', (select i.provider_id from auth.identities i
                               where i.user_id = v_actor and i.provider = 'discord' limit 1)));
  return v_assignment_id;
end;
$function$;
