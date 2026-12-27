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

  IF message_conversation IS NULL THEN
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
