-- Transactional smoke test for the Account client data path.
-- Run in the Supabase SQL Editor as the database owner.
-- This selects an existing Auth user without returning its identifier, simulates
-- the authenticated API role, exercises profile/privacy reads and writes, then
-- rolls every change back. This is not a substitute for an HTTP Auth test.
BEGIN;

DO $prepare$
DECLARE
  test_user_id text;
BEGIN
  SELECT id::text
    INTO test_user_id
  FROM auth.users
  ORDER BY created_at
  LIMIT 1;

  IF test_user_id IS NULL THEN
    RAISE EXCEPTION 'Account smoke test requires at least one Auth user';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', test_user_id, true);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', test_user_id, 'role', 'authenticated', 'aal', 'aal2')::text,
    true
  );
END;
$prepare$;

SET LOCAL ROLE authenticated;

DO $account_smoke$
DECLARE
  privacy_before jsonb;
  privacy_after jsonb;
  affected_rows integer;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authenticated role did not receive a user identity';
  END IF;

  privacy_before := public.solyx_get_my_privacy_settings();
  IF privacy_before IS NULL THEN
    RAISE EXCEPTION 'Privacy settings read returned NULL';
  END IF;

  -- The Account page loads the current user's friend list at sign-in.
  PERFORM public.solyx_list_friends();

  -- Match the client's profile upsert. Any update to an existing profile is
  -- temporary because the outer transaction is rolled back below.
  INSERT INTO public.solyx_profiles (user_id, display_name)
  VALUES (auth.uid(), 'SOLYX Transactional Smoke Test')
  ON CONFLICT (user_id)
  DO UPDATE SET display_name = EXCLUDED.display_name;

  GET DIAGNOSTICS affected_rows = ROW_COUNT;
  IF affected_rows <> 1 THEN
    RAISE EXCEPTION 'Profile upsert did not affect exactly one row';
  END IF;

  -- Exercise the selected-friends branch without creating any relationships.
  privacy_after := public.solyx_update_my_privacy_settings(
    p_presence_visibility => 'selected',
    p_friend_request_visibility => 'everyone',
    p_dm_visibility => 'friends',
    p_searchable => true,
    p_selected_friend_ids => '{}'::uuid[]
  );

  IF privacy_after->>'presence_visibility' <> 'selected'
     OR jsonb_array_length(privacy_after->'selected_friends') <> 0 THEN
    RAISE EXCEPTION 'Privacy settings update returned an unexpected result';
  END IF;
END;
$account_smoke$;

ROLLBACK;

SELECT 'SOLYX Account authenticated-role smoke test passed; all changes rolled back' AS result;
