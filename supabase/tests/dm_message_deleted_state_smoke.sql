-- Transactional live-message reaction/pin smoke test.
-- Run from Supabase SQL Editor as the database owner.
-- It creates a temporary group and message as an authenticated user, toggles
-- a reaction on/off, pins the active message, then soft-deletes it as the owner
-- and verifies new reaction/pin operations are rejected. The outer transaction
-- rolls back all rows and the soft-delete.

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
    RAISE EXCEPTION 'DM message smoke test requires an Auth user';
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

DO $create_message$
DECLARE
  conversation_id uuid;
  message_id uuid;
  toggle_result jsonb;
BEGIN
  conversation_id := public.solyx_create_group(
    'Deleted-message smoke test',
    '{}'::uuid[]
  );

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (conversation_id, auth.uid(), 'Temporary deleted-message smoke test')
  RETURNING id INTO message_id;

  PERFORM set_config('solyx.smoke.conversation_id', conversation_id::text, true);
  PERFORM set_config('solyx.smoke.message_id', message_id::text, true);

  toggle_result := public.solyx_toggle_dm_reaction(message_id, '👍');
  IF toggle_result->>'removed' <> 'false' THEN
    RAISE EXCEPTION 'Adding a reaction to an active message did not succeed';
  END IF;

  toggle_result := public.solyx_toggle_dm_reaction(message_id, '👍');
  IF toggle_result->>'removed' <> 'true' THEN
    RAISE EXCEPTION 'Removing a reaction from an active message did not succeed';
  END IF;

  PERFORM public.solyx_pin_dm_message(message_id);
END;
$create_message$;

RESET ROLE;

UPDATE public.chat_messages
SET deleted_at = now()
WHERE id = current_setting('solyx.smoke.message_id')::uuid;

DO $verify_deleted$
DECLARE
  message_id uuid := current_setting('solyx.smoke.message_id')::uuid;
  failure_message text;
BEGIN
  BEGIN
    PERFORM public.solyx_toggle_dm_reaction(message_id, '👍');
    RAISE EXCEPTION 'DM_SMOKE_UNEXPECTED_REACTION_SUCCESS';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.solyx_pin_dm_message(message_id);
    RAISE EXCEPTION 'DM_SMOKE_UNEXPECTED_PIN_SUCCESS';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS failure_message = MESSAGE_TEXT;
    IF failure_message <> 'Message unavailable' THEN
      RAISE EXCEPTION 'Unexpected pin failure: %', failure_message;
    END IF;
  END;
END;
$verify_deleted$;

ROLLBACK;

SELECT 'SOLYX active/deleted DM message smoke test passed; all changes rolled back' AS result;
