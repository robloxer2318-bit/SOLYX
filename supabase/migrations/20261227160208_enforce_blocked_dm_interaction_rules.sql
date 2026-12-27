CREATE OR REPLACE FUNCTION public.solyx_can_send_conversation_message(p_conversation uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  conversation_kind text;
  member_count integer;
  other_user uuid;
BEGIN
  IF uid IS NULL OR p_conversation IS NULL THEN
    RETURN false;
  END IF;

  SELECT c.kind INTO conversation_kind
  FROM public.conversations c
  WHERE c.id = p_conversation
    AND EXISTS (
      SELECT 1
      FROM public.conversation_members m
      WHERE m.conversation_id = c.id
        AND m.user_id = uid
    );

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  -- Shared groups/clan chats remain usable when two members block each other.
  IF conversation_kind <> 'dm' THEN
    RETURN true;
  END IF;

  SELECT count(*), (array_agg(m.user_id ORDER BY m.user_id))[1]
    INTO member_count, other_user
  FROM public.conversation_members m
  WHERE m.conversation_id = p_conversation
    AND m.user_id <> uid;

  -- A DM must contain exactly the caller and one other participant.
  IF member_count <> 1 OR other_user IS NULL THEN
    RETURN false;
  END IF;

  -- Serialize DM sends and message interactions with block/unblock and DM creation.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'solyx-user-pair:' ||
      least(uid::text, other_user::text) || ':' ||
      greatest(uid::text, other_user::text),
      0
    )
  );

  RETURN NOT public.solyx_is_blocked_between(uid, other_user);
END;
$function$;

REVOKE ALL ON FUNCTION public.solyx_can_send_conversation_message(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.solyx_can_send_conversation_message(uuid) TO authenticated;

ALTER POLICY messages_insert_member_allowed
ON public.chat_messages
WITH CHECK (
  sender_id = (SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.conversation_members m
    WHERE m.conversation_id = chat_messages.conversation_id
      AND m.user_id = (SELECT auth.uid())
  )
  AND public.solyx_can_send_messages()
  AND public.solyx_can_send_conversation_message(chat_messages.conversation_id)
);

CREATE OR REPLACE FUNCTION public.solyx_pin_dm_message(p_message uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;

  -- Lock the message row and reject soft-deleted messages before creating a pin.
  SELECT c.conversation_id INTO cid
  FROM public.chat_messages c
  JOIN public.conversation_members m
    ON m.conversation_id = c.conversation_id
  WHERE c.id = p_message
    AND m.user_id = uid
    AND c.deleted_at IS NULL
  FOR UPDATE OF c;

  IF cid IS NULL OR NOT public.solyx_can_send_conversation_message(cid) THEN
    RAISE EXCEPTION 'Message unavailable';
  END IF;

  INSERT INTO public.chat_message_pins(conversation_id, message_id, pinned_by)
  VALUES (cid, p_message, uid)
  ON CONFLICT DO NOTHING;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_toggle_dm_reaction(p_message uuid, p_emoji text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  message_conversation uuid;
  removed boolean;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;

  IF p_emoji IS NULL
     OR p_emoji NOT IN ('👍', '❤️', '😂', '😮', '😢', '🔥', '🎉', '👎') THEN
    RAISE EXCEPTION 'Reaction not allowed' USING errcode = '22023';
  END IF;

  -- Serialize reaction changes with message deletion and reject soft-deleted rows.
  SELECT c.conversation_id INTO message_conversation
  FROM public.chat_messages c
  JOIN public.conversation_members m
    ON m.conversation_id = c.conversation_id
  WHERE c.id = p_message
    AND m.user_id = uid
    AND c.deleted_at IS NULL
  FOR UPDATE OF c;

  IF message_conversation IS NULL
     OR NOT public.solyx_can_send_conversation_message(message_conversation) THEN
    RAISE EXCEPTION 'Message unavailable' USING errcode = 'P0002';
  END IF;

  DELETE FROM public.chat_message_reactions
  WHERE message_id = p_message
    AND user_id = uid
    AND emoji = p_emoji;

  IF FOUND THEN
    removed := true;
  ELSE
    INSERT INTO public.chat_message_reactions(message_id, user_id, emoji)
    VALUES (p_message, uid, p_emoji)
    ON CONFLICT DO NOTHING;
    removed := false;
  END IF;

  RETURN jsonb_build_object('removed', removed, 'emoji', p_emoji);
END;
$function$;
