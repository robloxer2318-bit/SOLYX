-- Transactional smoke test for private helper API boundaries.
-- Run in Supabase SQL Editor as the database owner.
-- This verifies private helpers are not directly executable by authenticated,
-- while their narrow public/account wrappers remain callable. All writes are
-- absent; event lookup uses a fresh UUID and must return the expected not-found.

BEGIN;

DO $prepare$
DECLARE
  test_user_id uuid;
BEGIN
  SELECT id INTO test_user_id
  FROM auth.users
  ORDER BY created_at
  LIMIT 1;

  IF test_user_id IS NULL THEN
    RAISE EXCEPTION 'Private-helper smoke test requires an Auth user';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', test_user_id::text, true);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', test_user_id, 'role', 'authenticated', 'aal', 'aal2')::text,
    true
  );
END;
$prepare$;

SET LOCAL ROLE authenticated;

DO $private_helper_smoke$
DECLARE
  has_admin boolean;
BEGIN
  IF has_function_privilege('authenticated', 'private.claim_event_pin(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('authenticated', 'private.has_admin_access()'::regprocedure, 'EXECUTE')
     OR has_function_privilege('authenticated', 'private.resolve_solyx_username(text)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role retains direct execution of a private helper';
  END IF;

  BEGIN
    PERFORM private.has_admin_access();
    RAISE EXCEPTION 'PRIVATE_HELPER_UNEXPECTED_DIRECT_SUCCESS';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  SELECT account.has_admin_access() INTO has_admin;
  IF has_admin IS NULL THEN
    RAISE EXCEPTION 'Account admin access wrapper returned NULL';
  END IF;

  BEGIN
    PERFORM public.claim_event_pin(gen_random_uuid());
    RAISE EXCEPTION 'PRIVATE_HELPER_UNEXPECTED_EVENT_CLAIM_SUCCESS';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  -- A non-admin gets the expected denial; a Founder/Administrator may resolve
  -- the intentionally nonexistent username and receive NULL.
  BEGIN
    PERFORM public.resolve_solyx_username('solyx-smoke-user-does-not-exist');
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
END;
$private_helper_smoke$;

ROLLBACK;

SELECT 'SOLYX private-helper access smoke test passed' AS result;
