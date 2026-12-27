CREATE OR REPLACE FUNCTION public.solyx_group_add_members(p_conversation uuid, p_member_ids uuid[])
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  ids uuid[];
  added integer;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;

  -- Serialize permission checks and membership changes with ownership transfers.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles r
    WHERE r.conversation_id = p_conversation
      AND r.user_id = uid
      AND r.role IN ('owner', 'admin')
  ) THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  ids := ARRAY(
    SELECT DISTINCT x
    FROM unnest(coalesce(p_member_ids, '{}'::uuid[])) AS x
    WHERE x IS NOT NULL
      AND x <> uid
      AND NOT EXISTS (
        SELECT 1 FROM public.conversation_members m
        WHERE m.conversation_id = p_conversation AND m.user_id = x
      )
  );
  IF cardinality(ids) = 0 THEN RETURN 0; END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(ids) AS x
    WHERE NOT EXISTS (
      SELECT 1 FROM public.friendships f
      WHERE (f.user_a = uid AND f.user_b = x)
         OR (f.user_b = uid AND f.user_a = x)
    )
  ) THEN
    RAISE EXCEPTION 'Can add only your friends';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(ids) AS x
    WHERE public.solyx_is_blocked_between(uid, x)
  ) THEN
    RAISE EXCEPTION 'Blocked user in invite list';
  END IF;

  IF (
    SELECT count(*) FROM public.conversation_members
    WHERE conversation_id = p_conversation
  ) + cardinality(ids) > 50 THEN
    RAISE EXCEPTION 'Group limit is 50 members';
  END IF;

  INSERT INTO public.conversation_members(conversation_id, user_id)
  SELECT p_conversation, x FROM unnest(ids) AS x
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS added = ROW_COUNT;

  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role)
  SELECT p_conversation, x, 'member' FROM unnest(ids) AS x
  ON CONFLICT DO NOTHING;

  RETURN added;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_group_set_avatar(p_conversation uuid, p_avatar_url text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  -- Match the lock used by owner transfer, member addition, and member removal.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles
    WHERE conversation_id = p_conversation
      AND user_id = auth.uid()
      AND role IN ('owner', 'admin')
  ) THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  IF p_avatar_url IS NOT NULL
     AND (length(p_avatar_url) > 500 OR p_avatar_url !~ '^https?://') THEN
    RAISE EXCEPTION 'Avatar URL must be HTTP(S)' USING errcode = '22023';
  END IF;

  UPDATE public.solyx_group_metadata
  SET avatar_url = p_avatar_url, updated_at = now()
  WHERE conversation_id = p_conversation;
  RETURN FOUND;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_group_set_name(p_conversation uuid, p_name text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  -- Match the lock used by owner transfer, member addition, and member removal.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles
    WHERE conversation_id = p_conversation
      AND user_id = auth.uid()
      AND role IN ('owner', 'admin')
  ) THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  IF length(trim(coalesce(p_name, ''))) < 1 OR length(trim(p_name)) > 64 THEN
    RAISE EXCEPTION 'Invalid name' USING errcode = '22023';
  END IF;

  UPDATE public.solyx_group_metadata
  SET name = trim(p_name), updated_at = now()
  WHERE conversation_id = p_conversation;
  RETURN FOUND;
END;
$function$;
