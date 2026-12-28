-- Transactional smoke test for serialized user-pair interaction paths.
-- Run from Supabase SQL Editor as the database owner.
-- This uses one existing Auth account plus a deliberately nonexistent target UUID.
-- Every mutation is rolled back; the expected FK/authorization rejections prove
-- that the relevant RPCs reached the guarded write path without persisting data.

BEGIN;

DO $prepare$
DECLARE
  test_user_id uuid;
  target_user_id uuid := gen_random_uuid();
BEGIN
  SELECT id INTO test_user_id
  FROM auth.users
  ORDER BY created_at
  LIMIT 1;

  IF test_user_id IS NULL THEN
    RAISE EXCEPTION 'Pair interaction smoke test requires an Auth user';
  END IF;

  IF EXISTS (SELECT 1 FROM auth.users WHERE id = target_user_id) THEN
    RAISE EXCEPTION 'Generated target unexpectedly exists';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', test_user_id::text, true);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', test_user_id, 'role', 'authenticated', 'aal', 'aal2')::text,
    true
  );
  PERFORM set_config('solyx.smoke.target_user_id', target_user_id::text, true);
END;
$prepare$;

SET LOCAL ROLE authenticated;

DO $pair_smoke$
DECLARE
  target_user_id uuid := current_setting('solyx.smoke.target_user_id')::uuid;
  group_id uuid;
  failure_message text;
  result_json jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authenticated role did not receive a user identity';
  END IF;

  -- Unblock is idempotent and should succeed without requiring the target row.
  result_json := public.solyx_unblock_user(target_user_id);
  IF result_json->>'success' <> 'true' THEN
    RAISE EXCEPTION 'Unblock did not return success';
  END IF;

  -- Block reaches the pair lock and fails only at the expected FK boundary
  -- because this test intentionally does not create a second Auth user.
  BEGIN
    PERFORM public.solyx_block_user(target_user_id);
    RAISE EXCEPTION 'PAIR_SMOKE_UNEXPECTED_BLOCK_SUCCESS';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;

  -- DM creation reaches its serialized path, then fails at the target membership FK.
  BEGIN
    PERFORM public.solyx_start_dm(target_user_id);
    RAISE EXCEPTION 'PAIR_SMOKE_UNEXPECTED_DM_SUCCESS';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;

  -- A friend request reaches its BEFORE trigger (including the pair lock);
  -- the nonexistent recipient then fails the table FK.
  BEGIN
    INSERT INTO public.friend_requests(sender_id, receiver_id, status)
    VALUES (auth.uid(), target_user_id, 'pending');
    RAISE EXCEPTION 'PAIR_SMOKE_UNEXPECTED_REQUEST_SUCCESS';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;

  -- Group creation must acquire the pair lock before rejecting a non-friend.
  BEGIN
    PERFORM public.solyx_create_group('Pair lock smoke test', ARRAY[target_user_id]);
    RAISE EXCEPTION 'PAIR_SMOKE_UNEXPECTED_GROUP_CREATE_SUCCESS';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS failure_message = MESSAGE_TEXT;
    IF failure_message <> 'Only friends can be invited' THEN
      RAISE EXCEPTION 'Unexpected create_group failure: %', failure_message;
    END IF;
  END;

  -- Create an empty temporary group, then verify adding a non-friend is rejected
  -- by the normal group-authorized pair-lock path.
  group_id := public.solyx_create_group('Pair lock smoke test', '{}'::uuid[]);
  BEGIN
    PERFORM public.solyx_group_add_members(group_id, ARRAY[target_user_id]);
    RAISE EXCEPTION 'PAIR_SMOKE_UNEXPECTED_GROUP_ADD_SUCCESS';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS failure_message = MESSAGE_TEXT;
    IF failure_message <> 'Can add only your friends' THEN
      RAISE EXCEPTION 'Unexpected group_add_members failure: %', failure_message;
    END IF;
  END;
END;
$pair_smoke$;

ROLLBACK;

SELECT 'SOLYX serialized user-pair interaction smoke test passed; all changes rolled back' AS result;
