-- Security contract for opt-in MFA enforcement.
DO $$
DECLARE
  helper_oid oid;
  missing_table_policies integer;
BEGIN
  SELECT p.oid INTO helper_oid
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'private'
    AND p.proname = 'solyx_requires_mfa'
    AND pg_get_function_identity_arguments(p.oid) = '';

  IF helper_oid IS NULL THEN
    RAISE EXCEPTION 'MFA helper is missing';
  END IF;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = helper_oid) THEN
    RAISE EXCEPTION 'MFA helper must be SECURITY DEFINER';
  END IF;

  IF NOT (SELECT coalesce(array_to_string(proconfig, ','), '') LIKE '%search_path=""%' FROM pg_proc WHERE oid = helper_oid) THEN
    RAISE EXCEPTION 'MFA helper must use an empty search_path';
  END IF;

  IF has_function_privilege('anon', helper_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute the MFA helper';
  END IF;

  IF NOT has_function_privilege('authenticated', helper_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute the MFA helper for RLS policies';
  END IF;

  SELECT count(*) INTO missing_table_policies
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE c.relkind = 'r'
    AND c.relrowsecurity
    AND n.nspname IN ('public', 'account')
    AND (
      has_table_privilege('authenticated', c.oid, 'select')
      OR has_table_privilege('authenticated', c.oid, 'insert')
      OR has_table_privilege('authenticated', c.oid, 'update')
      OR has_table_privilege('authenticated', c.oid, 'delete')
    )
    AND NOT EXISTS (
      SELECT 1
      FROM pg_policies p
      WHERE p.schemaname = n.nspname
        AND p.tablename = c.relname
        AND p.policyname = 'solyx_mfa_aal2_for_enrolled_users'
        AND p.permissive = 'RESTRICTIVE'
        AND p.cmd = 'ALL'
        AND p.roles @> ARRAY['authenticated']::name[]
    );

  IF missing_table_policies > 0 THEN
    RAISE EXCEPTION 'MFA restrictive policy missing on % accessible tables', missing_table_policies;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'solyx_mfa_aal2_for_enrolled_users'
      AND permissive = 'RESTRICTIVE'
      AND cmd = 'ALL'
      AND roles @> ARRAY['authenticated']::name[]
  ) THEN
    RAISE EXCEPTION 'Storage MFA restrictive policy is missing';
  END IF;
END
$$;
