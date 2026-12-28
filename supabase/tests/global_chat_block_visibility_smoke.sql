-- Transactional smoke test for block-aware global-chat SELECT RLS.
-- Run from Supabase SQL Editor as the database owner.
-- This verifies an authenticated user can still read their own message and
-- that the block-visibility helper never hides the current user's own message.
-- The message insert is rolled back at the end of the test.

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
    RAISE EXCEPTION 'Global-chat visibility smoke test requires an Auth user';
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

DO $global_chat_smoke$
DECLARE
  inserted_id uuid;
  visible_count integer;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authenticated role did not receive a user identity';
  END IF;

  IF public.solyx_should_hide_global_message(auth.uid()) THEN
    RAISE EXCEPTION 'The block-visibility helper must never hide the current user own messages';
  END IF;

  INSERT INTO public.global_chat_messages(sender_id, body)
  VALUES (auth.uid(), 'SOLYX transactional global-chat visibility smoke test')
  RETURNING id INTO inserted_id;

  SELECT count(*) INTO visible_count
  FROM public.global_chat_messages
  WHERE id = inserted_id;

  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Authenticated user cannot read their own global-chat message through RLS';
  END IF;
END;
$global_chat_smoke$;

ROLLBACK;

SELECT 'SOLYX block-aware global-chat visibility smoke test passed; all changes rolled back' AS result;
