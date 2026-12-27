-- Transactional live test for blocking an existing DM.
-- Run from Supabase SQL Editor as the database owner.
-- A temporary Auth user is inserted inside the transaction and removed by
-- ROLLBACK. The test verifies normal DM sending, block enforcement for new
-- messages/reactions/pins, unchanged group-chat availability, and unblock.

BEGIN;

DO $setup$
DECLARE
  blocker_id uuid;
  blocked_id uuid := gen_random_uuid();
  conversation_id uuid;
BEGIN
  SELECT id INTO blocker_id
  FROM auth.users
  ORDER BY created_at
  LIMIT 1;

  IF blocker_id IS NULL THEN
    RAISE EXCEPTION 'DM block smoke test requires an existing Auth user';
  END IF;

  INSERT INTO auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    is_sso_user, is_anonymous
  )
  VALUES (
    blocked_id,
    'authenticated',
    'authenticated',
    'solyx-block-smoke-' || replace(blocked_id::text, '-', '') || '@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now(),
    false,
    false
  );

  PERFORM set_config('request.jwt.claim.sub', blocker_id::text, true);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', blocker_id, 'role', 'authenticated')::text,
    true
  );
  PERFORM set_config('solyx.smoke.blocked_user', blocked_id::text, true);

  INSERT INTO public.conversations(kind, created_by)
  VALUES ('dm', blocker_id)
  RETURNING id INTO conversation_id;

  INSERT INTO public.conversation_members(conversation_id, user_id)
  VALUES (conversation_id, blocker_id), (conversation_id, blocked_id);

  PERFORM set_config('solyx.smoke.dm_conversation', conversation_id::text, true);
END;
$setup$;

SET LOCAL ROLE authenticated;

DO $dm_block_smoke$
DECLARE
  blocked_id uuid := current_setting('solyx.smoke.blocked_user')::uuid;
  dm_id uuid := current_setting('solyx.smoke.dm_conversation')::uuid;
  dm_message_id uuid;
  group_id uuid;
  failure_message text;
BEGIN
  IF NOT public.solyx_can_send_conversation_message(dm_id) THEN
    RAISE EXCEPTION 'An unblocked DM should allow sending';
  END IF;

  IF NOT public.solyx_can_send_messages() THEN
    RAISE EXCEPTION 'The existing test account is muted or banned; cannot exercise the DM policy';
  END IF;

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (dm_id, auth.uid(), 'Before block: temporary DM smoke test')
  RETURNING id INTO dm_message_id;

  PERFORM public.solyx_block_user(blocked_id);

  IF public.solyx_can_send_conversation_message(dm_id) THEN
    RAISE EXCEPTION 'A blocked existing DM still allows sending';
  END IF;

  BEGIN
    INSERT INTO public.chat_messages(conversation_id, sender_id, body)
    VALUES (dm_id, auth.uid(), 'This blocked DM insert must fail');
    RAISE EXCEPTION 'DM_BLOCK_UNEXPECTED_MESSAGE_INSERT';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.solyx_pin_dm_message(dm_message_id);
    RAISE EXCEPTION 'DM_BLOCK_UNEXPECTED_PIN_SUCCESS';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS failure_message = MESSAGE_TEXT;
    IF failure_message <> 'Message unavailable' THEN
      RAISE EXCEPTION 'Unexpected blocked pin result: %', failure_message;
    END IF;
  END;

  BEGIN
    PERFORM public.solyx_toggle_dm_reaction(dm_message_id, '👍');
    RAISE EXCEPTION 'DM_BLOCK_UNEXPECTED_REACTION_SUCCESS';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  -- Blocking one person must not disable unrelated group conversations.
  group_id := public.solyx_create_group('Block behavior smoke test', '{}'::uuid[]);
  IF NOT public.solyx_can_send_conversation_message(group_id) THEN
    RAISE EXCEPTION 'Blocking a DM partner unexpectedly disabled group chat';
  END IF;

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (group_id, auth.uid(), 'Group chat remains available during DM block');

  PERFORM public.solyx_unblock_user(blocked_id);

  IF NOT public.solyx_can_send_conversation_message(dm_id) THEN
    RAISE EXCEPTION 'Unblocking should restore DM sending';
  END IF;

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (dm_id, auth.uid(), 'After unblock: temporary DM smoke test');
END;
$dm_block_smoke$;

ROLLBACK;

SELECT 'SOLYX existing-DM block/unblock smoke test passed; all temporary users and messages were rolled back' AS result;
