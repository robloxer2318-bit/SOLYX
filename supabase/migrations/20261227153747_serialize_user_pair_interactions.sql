CREATE OR REPLACE FUNCTION public.solyx_block_user(p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;
  IF p_user IS NULL OR p_user = uid THEN
    RAISE EXCEPTION 'Invalid target' USING errcode = '22023';
  END IF;

  -- Update triggers lock the request row before they acquire the pair lock.
  -- Take those row locks first to keep the lock order consistent and avoid
  -- a row-lock/advisory-lock deadlock while an existing request is accepted.
  PERFORM 1
  FROM public.friend_requests fr
  WHERE (fr.sender_id = uid AND fr.receiver_id = p_user)
     OR (fr.sender_id = p_user AND fr.receiver_id = uid)
  ORDER BY fr.id
  FOR UPDATE;

  -- All pair-scoped interactions (DMs, requests, and group invites) serialize here.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'solyx-user-pair:' ||
      least(uid::text, p_user::text) || ':' ||
      greatest(uid::text, p_user::text),
      0
    )
  );

  INSERT INTO public.solyx_user_blocks(blocker_id, blocked_id)
  VALUES (uid, p_user)
  ON CONFLICT DO NOTHING;

  DELETE FROM public.friend_requests
  WHERE (sender_id = uid AND receiver_id = p_user)
     OR (sender_id = p_user AND receiver_id = uid);

  DELETE FROM public.friendships
  WHERE (user_a = uid AND user_b = p_user)
     OR (user_a = p_user AND user_b = uid);

  RETURN jsonb_build_object('success', true, 'blocked_user', p_user);
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_create_group(p_name text, p_member_ids uuid[] DEFAULT '{}'::uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  ids uuid[];
  member_id uuid;
  clean_name text := trim(coalesce(p_name, ''));
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;
  IF length(clean_name) < 1 OR length(clean_name) > 64 THEN
    RAISE EXCEPTION 'Group name must be 1-64 characters' USING errcode = '22023';
  END IF;

  ids := ARRAY(
    SELECT DISTINCT members.member_id
    FROM unnest(coalesce(p_member_ids, '{}'::uuid[])) AS members(member_id)
    WHERE members.member_id IS NOT NULL AND members.member_id <> uid
  );

  IF cardinality(ids) > 49 THEN
    RAISE EXCEPTION 'Group limit is 50 members';
  END IF;

  -- Acquire all pair locks in deterministic order to avoid deadlocks when
  -- multiple group members are invited in the same transaction.
  FOR member_id IN
    SELECT members.member_id
    FROM unnest(ids) AS members(member_id)
    ORDER BY
      least(uid::text, members.member_id::text) || ':' ||
      greatest(uid::text, members.member_id::text)
  LOOP
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'solyx-user-pair:' ||
        least(uid::text, member_id::text) || ':' ||
        greatest(uid::text, member_id::text),
        0
      )
    );
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM unnest(ids) AS members(member_id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.friendships f
      WHERE (f.user_a = uid AND f.user_b = members.member_id)
         OR (f.user_b = uid AND f.user_a = members.member_id)
    )
  ) THEN
    RAISE EXCEPTION 'Only friends can be invited';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(ids) AS members(member_id)
    WHERE public.solyx_is_blocked_between(uid, members.member_id)
  ) THEN
    RAISE EXCEPTION 'Blocked user in invite list';
  END IF;

  INSERT INTO public.conversations(kind, created_by)
  VALUES ('group', uid)
  RETURNING id INTO cid;

  INSERT INTO public.conversation_members(conversation_id, user_id)
  VALUES (cid, uid);
  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role)
  VALUES (cid, uid, 'owner');
  INSERT INTO public.solyx_group_metadata(conversation_id, name)
  VALUES (cid, clean_name);

  INSERT INTO public.conversation_members(conversation_id, user_id)
  SELECT cid, members.member_id FROM unnest(ids) AS members(member_id);
  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role)
  SELECT cid, members.member_id, 'member'
  FROM unnest(ids) AS members(member_id);

  RETURN cid;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_enforce_block_on_friend_request()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  -- The trigger fires for both inserts and responses to pending requests.
  -- Lock the pair before checking block/privacy rules so they serialize with
  -- block/unblock and DM/group-invite operations.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'solyx-user-pair:' ||
      least(NEW.sender_id::text, NEW.receiver_id::text) || ':' ||
      greatest(NEW.sender_id::text, NEW.receiver_id::text),
      0
    )
  );

  IF public.solyx_is_blocked_between(NEW.sender_id, NEW.receiver_id) THEN
    RAISE EXCEPTION 'User interaction is blocked' USING errcode = '42501';
  END IF;
  IF NOT public.solyx_can_receive_friend_request(NEW.receiver_id) THEN
    RAISE EXCEPTION 'Friend requests are disabled' USING errcode = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_group_add_members(p_conversation uuid, p_member_ids uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  ids uuid[];
  member_id uuid;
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
    SELECT DISTINCT members.member_id
    FROM unnest(coalesce(p_member_ids, '{}'::uuid[])) AS members(member_id)
    WHERE members.member_id IS NOT NULL
      AND members.member_id <> uid
      AND NOT EXISTS (
        SELECT 1 FROM public.conversation_members m
        WHERE m.conversation_id = p_conversation
          AND m.user_id = members.member_id
      )
  );
  IF cardinality(ids) = 0 THEN
    RETURN 0;
  END IF;

  -- Use the same lock as block/unblock and DM/request operations. Sorted
  -- acquisition prevents deadlocks for multi-user group additions.
  FOR member_id IN
    SELECT members.member_id
    FROM unnest(ids) AS members(member_id)
    ORDER BY
      least(uid::text, members.member_id::text) || ':' ||
      greatest(uid::text, members.member_id::text)
  LOOP
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'solyx-user-pair:' ||
        least(uid::text, member_id::text) || ':' ||
        greatest(uid::text, member_id::text),
        0
      )
    );
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM unnest(ids) AS members(member_id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.friendships f
      WHERE (f.user_a = uid AND f.user_b = members.member_id)
         OR (f.user_b = uid AND f.user_a = members.member_id)
    )
  ) THEN
    RAISE EXCEPTION 'Can add only your friends';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(ids) AS members(member_id)
    WHERE public.solyx_is_blocked_between(uid, members.member_id)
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
  SELECT p_conversation, members.member_id
  FROM unnest(ids) AS members(member_id)
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS added = ROW_COUNT;

  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role)
  SELECT p_conversation, members.member_id, 'member'
  FROM unnest(ids) AS members(member_id)
  ON CONFLICT DO NOTHING;

  RETURN added;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_start_dm(other_user uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  me uuid := auth.uid();
  cid uuid;
  pair_key text;
BEGIN
  IF me IS NULL OR other_user IS NULL OR me = other_user THEN
    RAISE EXCEPTION 'Invalid user' USING errcode = '22023';
  END IF;

  pair_key :=
    'solyx-user-pair:' ||
    least(me::text, other_user::text) || ':' ||
    greatest(me::text, other_user::text);

  -- Acquire the shared pair lock BEFORE checking block/privacy state.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(pair_key, 0)
  );

  IF NOT public.solyx_can_start_dm(other_user) THEN
    RAISE EXCEPTION 'Direct messages are not allowed by the recipient privacy settings or block rules'
      USING errcode = '42501';
  END IF;

  SELECT c.id INTO cid
  FROM public.conversations c
  WHERE c.kind = 'dm'
    AND EXISTS (
      SELECT 1 FROM public.conversation_members m
      WHERE m.conversation_id = c.id AND m.user_id = me
    )
    AND EXISTS (
      SELECT 1 FROM public.conversation_members m
      WHERE m.conversation_id = c.id AND m.user_id = other_user
    )
    AND (
      SELECT count(*) FROM public.conversation_members m
      WHERE m.conversation_id = c.id
    ) = 2
  LIMIT 1;

  IF cid IS NULL THEN
    INSERT INTO public.conversations(kind, created_by)
    VALUES ('dm', me)
    RETURNING id INTO cid;

    INSERT INTO public.conversation_members(conversation_id, user_id)
    VALUES (cid, me), (cid, other_user);
  END IF;

  RETURN cid;
END;
$function$;

CREATE OR REPLACE FUNCTION public.solyx_unblock_user(p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING errcode = '42501';
  END IF;
  IF p_user IS NULL OR p_user = uid THEN
    RAISE EXCEPTION 'Invalid target' USING errcode = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'solyx-user-pair:' ||
      least(uid::text, p_user::text) || ':' ||
      greatest(uid::text, p_user::text),
      0
    )
  );

  DELETE FROM public.solyx_user_blocks
  WHERE blocker_id = uid AND blocked_id = p_user;

  RETURN jsonb_build_object('success', true, 'unblocked_user', p_user);
END;
$function$;
