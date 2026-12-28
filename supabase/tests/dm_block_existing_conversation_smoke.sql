-- Transactional live test for blocking an existing DM and shared conversation.
-- Run from Supabase SQL Editor as the database owner.
-- A temporary Auth user is inserted inside the transaction and removed by
-- ROLLBACK. The test verifies normal DM sending, block enforcement for new
-- messages/reactions/pins, shared-conversation restrictions, unrelated group
-- availability, and unblock recovery.

BEGIN;

DO $setup$
DECLARE
  blocker_id uuid;
  blocked_id uuid := gen_random_uuid();
  dm_id uuid;
  blocked_group_id uuid;
  unrelated_group_id uuid;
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
    json_build_object('sub', blocker_id, 'role', 'authenticated', 'aal', 'aal2')::text,
    true
  );
  PERFORM set_config('solyx.smoke.blocked_user', blocked_id::text, true);

  INSERT INTO public.conversations(kind, created_by)
  VALUES ('dm', blocker_id)
  RETURNING id INTO dm_id;
  INSERT INTO public.conversation_members(conversation_id, user_id)
  VALUES (dm_id, blocker_id), (dm_id, blocked_id);

  INSERT INTO public.conversations(kind, created_by)
  VALUES ('group', blocker_id)
  RETURNING id INTO blocked_group_id;
  INSERT INTO public.conversation_members(conversation_id, user_id)
  VALUES (blocked_group_id, blocker_id), (blocked_group_id, blocked_id);

  INSERT INTO public.conversations(kind, created_by)
  VALUES ('group', blocker_id)
  RETURNING id INTO unrelated_group_id;
  INSERT INTO public.conversation_members(conversation_id, user_id)
  VALUES (unrelated_group_id, blocker_id);

  PERFORM set_config('solyx.smoke.dm_conversation', dm_id::text, true);
  PERFORM set_config('solyx.smoke.blocked_group', blocked_group_id::text, true);
  PERFORM set_config('solyx.smoke.unrelated_group', unrelated_group_id::text, true);
END;
$setup$;

SET LOCAL ROLE authenticated;

DO $dm_block_smoke$
DECLARE
  blocked_id uuid := current_setting('solyx.smoke.blocked_user')::uuid;
  dm_id uuid := current_setting('solyx.smoke.dm_conversation')::uuid;
  blocked_group_id uuid := current_setting('solyx.smoke.blocked_group')::uuid;
  unrelated_group_id uuid := current_setting('solyx.smoke.unrelated_group')::uuid;
  dm_message_id uuid;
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

  IF public.solyx_can_send_conversation_message(blocked_group_id) THEN
    RAISE EXCEPTION 'A shared conversation with a blocked participant should be restricted';
  END IF;

  BEGIN
    INSERT INTO public.chat_messages(conversation_id, sender_id, body)
    VALUES (blocked_group_id, auth.uid(), 'This blocked group message must fail');
    RAISE EXCEPTION 'DM_BLOCK_UNEXPECTED_SHARED_GROUP_INSERT';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  IF NOT public.solyx_can_send_conversation_message(unrelated_group_id) THEN
    RAISE EXCEPTION 'An unrelated group without blocked participants should remain usable';
  END IF;

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (unrelated_group_id, auth.uid(), 'Unrelated group remains available during block');

  PERFORM public.solyx_unblock_user(blocked_id);

  IF NOT public.solyx_can_send_conversation_message(dm_id)
     OR NOT public.solyx_can_send_conversation_message(blocked_group_id) THEN
    RAISE EXCEPTION 'Unblocking should restore conversation sending';
  END IF;

  INSERT INTO public.chat_messages(conversation_id, sender_id, body)
  VALUES (dm_id, auth.uid(), 'After unblock: temporary DM smoke test');
END;
$dm_block_smoke$;

ROLLBACK;

SELECT 'SOLYX existing-DM and shared-conversation block/unblock smoke test passed; all temporary data was rolled back' AS result;
