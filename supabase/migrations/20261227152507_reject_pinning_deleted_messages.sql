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

  IF cid IS NULL THEN
    RAISE EXCEPTION 'Message unavailable';
  END IF;

  INSERT INTO public.chat_message_pins(conversation_id, message_id, pinned_by)
  VALUES (cid, p_message, uid)
  ON CONFLICT DO NOTHING;

  RETURN true;
END;
$function$;
