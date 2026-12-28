-- Enforce AAL2 for users who have opted into a verified MFA factor.
-- The helper reads Auth's private factor table without exposing factor metadata.
create or replace function private.solyx_requires_mfa()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
     and exists (
       select 1
       from auth.mfa_factors as f
       where f.user_id = (select auth.uid())
         and f.status = 'verified'
     );
$function$;

revoke all on function private.solyx_requires_mfa() from public, anon, authenticated;
grant execute on function private.solyx_requires_mfa() to authenticated;

do $migration$
declare
  target record;
  policy_name text := 'solyx_mfa_aal2_for_enrolled_users';
  policy_expr text := '(not private.solyx_requires_mfa() or (select auth.jwt()->>''aal'') = ''aal2'')';
begin
  for target in
    select n.nspname as schema_name, c.relname as table_name
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r'
      and c.relrowsecurity
      and n.nspname in ('public', 'account')
      and (
        has_table_privilege('authenticated', c.oid, 'select')
        or has_table_privilege('authenticated', c.oid, 'insert')
        or has_table_privilege('authenticated', c.oid, 'update')
        or has_table_privilege('authenticated', c.oid, 'delete')
      )
  loop
    execute format('drop policy if exists %I on %I.%I', policy_name, target.schema_name, target.table_name);
    execute format(
      'create policy %I on %I.%I as restrictive for all to authenticated using (%s) with check (%s)',
      policy_name, target.schema_name, target.table_name, policy_expr, policy_expr
    );
  end loop;
end
$migration$;

-- Apply the same enrolled-user MFA gate to authenticated Storage operations.
drop policy if exists solyx_mfa_aal2_for_enrolled_users on storage.objects;
create policy solyx_mfa_aal2_for_enrolled_users
on storage.objects
as restrictive
for all
to authenticated
using (not private.solyx_requires_mfa() or (select auth.jwt()->>'aal') = 'aal2')
with check (not private.solyx_requires_mfa() or (select auth.jwt()->>'aal') = 'aal2');
