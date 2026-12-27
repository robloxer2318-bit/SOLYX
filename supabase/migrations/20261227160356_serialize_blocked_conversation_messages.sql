CREATE OR REPLACE FUNCTION public.solyx_can_send_conversation_message(p_conversation uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  conversation_kind text;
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

  IF conversation_kind = 'dm'
     AND (
       SELECT count(*)
       FROM public.conversation_members m
       WHERE m.conversation_id = p_conversation
     ) <> 2 THEN
    RETURN false;
  END IF;

  -- Lock every participant pair in a deterministic order. This matches block,
  -- unblock, DM creation, and group-invitation lock ordering.
  FOR other_user IN
    SELECT m.user_id
    FROM public.conversation_members m
    WHERE m.conversation_id = p_conversation
      AND m.user_id <> uid
    ORDER BY
      least(uid::text, m.user_id::text) || ':' ||
      greatest(uid::text, m.user_id::text)
  LOOP
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'solyx-user-pair:' ||
        least(uid::text, other_user::text) || ':' ||
        greatest(uid::text, other_user::text),
        0
      )
    );

    IF public.solyx_is_blocked_between(uid, other_user) THEN
      RETURN false;
    END IF;
  END LOOP;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_enforce_block_on_dm_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.sender_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Sender mismatch' USING errcode = '42501';
  END IF;

  IF NOT public.solyx_can_send_conversation_message(NEW.conversation_id) THEN
    RAISE EXCEPTION 'Messaging is blocked between participants'
      USING errcode = '42501';
  END IF;

  RETURN NEW;
END;
$function$;
