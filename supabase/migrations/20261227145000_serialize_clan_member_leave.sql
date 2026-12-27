CREATE OR REPLACE FUNCTION public.solyx_clan_leave(p_clan uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  chatid uuid;
  member_role text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;

  -- Use the same clan-row lock as leadership and role mutations so a
  -- concurrent transfer cannot race with a member leaving.
  PERFORM 1 FROM public.solyx_clans WHERE id = p_clan FOR UPDATE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  SELECT role INTO member_role
  FROM public.solyx_clan_members
  WHERE clan_id = p_clan AND user_id = uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF member_role = 'leader' THEN
    RAISE EXCEPTION 'Leader must transfer leadership or disband clan';
  END IF;

  SELECT chat_conversation_id INTO chatid
  FROM public.solyx_clans
  WHERE id = p_clan;

  DELETE FROM public.solyx_clan_members
  WHERE clan_id = p_clan AND user_id = uid;

  IF chatid IS NOT NULL THEN
    DELETE FROM public.conversation_members
    WHERE conversation_id = chatid AND user_id = uid;
  END IF;

  RETURN true;
END;
$function$;
