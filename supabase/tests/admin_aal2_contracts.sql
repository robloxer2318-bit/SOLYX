-- Privileged SOLYX administration must always require AAL2.
DO $$
DECLARE
  target record;
  function_definition text;
BEGIN
  function_definition := pg_get_functiondef('private.has_admin_access()'::regprocedure);
  IF position('aal2' in lower(function_definition)) = 0
     OR position('auth.jwt' in lower(function_definition)) = 0 THEN
    RAISE EXCEPTION 'Global admin authorization must require JWT AAL2';
  END IF;

  FOR target IN
    SELECT *
    FROM (VALUES
      ('account', 'assign_administrator', 'uuid'),
      ('public', 'keyguard_create_admin_invite', ''),
      ('public', 'keyguard_list_admin_invites', ''),
      ('public', 'keyguard_revoke_admin_invite', 'uuid'),
      ('public', 'keyguard_redeem_admin_invite', 'text')
    ) AS expected(schema_name, function_name, argument_signature)
  LOOP
    SELECT pg_get_functiondef(p.oid) INTO function_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = target.schema_name
      AND p.proname = target.function_name
      AND pg_get_function_identity_arguments(p.oid) = CASE
        WHEN target.argument_signature = '' THEN ''
        WHEN target.argument_signature = 'uuid' THEN 'p_user_id uuid'
        ELSE 'p_invite_code text'
      END;

    IF function_definition IS NULL OR position('aal2' in lower(function_definition)) = 0 THEN
      RAISE EXCEPTION 'AAL2 check missing from %.%', target.schema_name, target.function_name;
    END IF;
  END LOOP;
END
$$;
