CREATE OR REPLACE FUNCTION public.solyx_clan_set_role(p_clan uuid, p_user uuid, p_role text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF p_role IS NULL OR p_role NOT IN ('officer', 'member') THEN
    RAISE EXCEPTION 'Invalid role' USING errcode = '22023';
  END IF;
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Leader permission required' USING errcode = '42501';
  END IF;

  -- Serialize the leadership check with transfers and other clan role changes.
  PERFORM 1 FROM public.solyx_clans WHERE id = p_clan FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_clan_members
    WHERE clan_id = p_clan AND user_id = uid AND role = 'leader'
  ) THEN
    RAISE EXCEPTION 'Leader permission required' USING errcode = '42501';
  END IF;

  UPDATE public.solyx_clan_members
  SET role = p_role
  WHERE clan_id = p_clan AND user_id = p_user AND role <> 'leader';
  RETURN FOUND;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_clan_review_join(p_clan uuid, p_user uuid, p_accept boolean)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  chatid uuid;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Leadership permission required' USING errcode = '42501';
  END IF;

  -- Serialize the officer/leader permission check with concurrent role changes.
  PERFORM 1 FROM public.solyx_clans WHERE id = p_clan FOR UPDATE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_clan_members m
    WHERE m.clan_id = p_clan
      AND m.user_id = uid
      AND m.role IN ('leader', 'officer')
  ) THEN
    RAISE EXCEPTION 'Leadership permission required' USING errcode = '42501';
  END IF;

  PERFORM 1
  FROM public.solyx_clan_join_requests
  WHERE clan_id = p_clan AND user_id = p_user
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF p_accept THEN
    IF EXISTS (
      SELECT 1 FROM public.solyx_clan_members WHERE user_id = p_user
    ) THEN
      RAISE EXCEPTION 'User already belongs to a clan';
    END IF;

    SELECT chat_conversation_id INTO chatid
    FROM public.solyx_clans WHERE id = p_clan;

    INSERT INTO public.solyx_clan_members(clan_id, user_id, role)
    VALUES (p_clan, p_user, 'member');

    IF chatid IS NOT NULL THEN
      INSERT INTO public.conversation_members(conversation_id, user_id)
      VALUES (chatid, p_user)
      ON CONFLICT DO NOTHING;
    END IF;
  END IF;

  DELETE FROM public.solyx_clan_join_requests
  WHERE clan_id = p_clan AND user_id = p_user;
  RETURN true;
END;
$function$;
