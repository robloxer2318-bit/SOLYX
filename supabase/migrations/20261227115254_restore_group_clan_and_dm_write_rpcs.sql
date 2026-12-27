-- Enforce one clan per user, one clan leader per clan, and one group owner per conversation.
CREATE UNIQUE INDEX IF NOT EXISTS solyx_clan_members_one_clan_per_user
  ON public.solyx_clan_members(user_id);
CREATE UNIQUE INDEX IF NOT EXISTS solyx_clan_members_one_leader_per_clan
  ON public.solyx_clan_members(clan_id) WHERE role = 'leader';
CREATE UNIQUE INDEX IF NOT EXISTS solyx_group_roles_one_owner_per_conversation
  ON public.solyx_group_roles(conversation_id) WHERE role = 'owner';

CREATE OR REPLACE FUNCTION public.solyx_clan_create(p_name text, p_tag text, p_description text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  chatid uuid;
  clean_name text := trim(coalesce(p_name, ''));
  clean_tag text := upper(trim(coalesce(p_tag, '')));
  clean_description text := coalesce(p_description, '');
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF length(clean_name) NOT BETWEEN 2 AND 48
     OR length(clean_tag) NOT BETWEEN 2 AND 8
     OR clean_tag !~ '^[A-Z0-9]+$'
     OR length(clean_description) > 500 THEN
    RAISE EXCEPTION 'Invalid clan name, tag, or description' USING errcode = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.solyx_clan_members WHERE user_id = uid) THEN
    RAISE EXCEPTION 'Already in a clan' USING errcode = '23505';
  END IF;

  INSERT INTO public.conversations(kind, created_by) VALUES ('group', uid) RETURNING id INTO chatid;
  INSERT INTO public.conversation_members(conversation_id, user_id) VALUES (chatid, uid);
  INSERT INTO public.solyx_clans(name, tag, description, leader_id, chat_conversation_id)
  VALUES (clean_name, clean_tag, clean_description, uid, chatid)
  RETURNING id INTO cid;
  INSERT INTO public.solyx_clan_members(clan_id, user_id, role) VALUES (cid, uid, 'leader');
  RETURN cid;
END;
$function$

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
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  SELECT role INTO member_role
  FROM public.solyx_clan_members
  WHERE clan_id = p_clan AND user_id = uid
  FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF member_role = 'leader' THEN
    RAISE EXCEPTION 'Leader must transfer leadership or disband clan';
  END IF;

  SELECT chat_conversation_id INTO chatid FROM public.solyx_clans WHERE id = p_clan;
  DELETE FROM public.solyx_clan_members WHERE clan_id = p_clan AND user_id = uid;
  IF chatid IS NOT NULL THEN
    DELETE FROM public.conversation_members WHERE conversation_id = chatid AND user_id = uid;
  END IF;
  RETURN true;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_clan_request_join(p_clan uuid, p_message text DEFAULT ''::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  clean_message text := coalesce(p_message, '');
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF p_clan IS NULL OR length(clean_message) > 300 THEN
    RAISE EXCEPTION 'Invalid clan or message' USING errcode = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.solyx_clan_members WHERE user_id = uid) THEN
    RAISE EXCEPTION 'Already in a clan';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.solyx_clans WHERE id = p_clan) THEN
    RAISE EXCEPTION 'Clan not found';
  END IF;
  INSERT INTO public.solyx_clan_join_requests(clan_id, user_id, message)
  VALUES (p_clan, uid, clean_message)
  ON CONFLICT (clan_id, user_id)
  DO UPDATE SET message = EXCLUDED.message, created_at = now();
  RETURN true;
END;
$function$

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
  IF uid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.solyx_clan_members m
    WHERE m.clan_id = p_clan AND m.user_id = uid AND m.role IN ('leader', 'officer')
  ) THEN
    RAISE EXCEPTION 'Leadership permission required' USING errcode = '42501';
  END IF;

  PERFORM 1
  FROM public.solyx_clan_join_requests
  WHERE clan_id = p_clan AND user_id = p_user
  FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;

  IF p_accept THEN
    IF EXISTS (SELECT 1 FROM public.solyx_clan_members WHERE user_id = p_user) THEN
      RAISE EXCEPTION 'User already belongs to a clan';
    END IF;
    SELECT chat_conversation_id INTO chatid FROM public.solyx_clans WHERE id = p_clan;
    INSERT INTO public.solyx_clan_members(clan_id, user_id, role)
    VALUES (p_clan, p_user, 'member');
    IF chatid IS NOT NULL THEN
      INSERT INTO public.conversation_members(conversation_id, user_id)
      VALUES (chatid, p_user)
      ON CONFLICT DO NOTHING;
    END IF;
  END IF;

  DELETE FROM public.solyx_clan_join_requests WHERE clan_id = p_clan AND user_id = p_user;
  RETURN true;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_clan_set_role(p_clan uuid, p_user uuid, p_role text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE uid uuid := auth.uid();
BEGIN
  IF p_role NOT IN ('officer', 'member') THEN RAISE EXCEPTION 'Invalid role' USING errcode = '22023'; END IF;
  IF uid IS NULL OR NOT EXISTS (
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
$function$

CREATE OR REPLACE FUNCTION public.solyx_clan_transfer_leader(p_clan uuid, p_new_leader uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Leader permission required' USING errcode = '42501'; END IF;
  PERFORM 1 FROM public.solyx_clans WHERE id = p_clan FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_clan_members
    WHERE clan_id = p_clan AND user_id = uid AND role = 'leader'
  ) THEN
    RAISE EXCEPTION 'Leader permission required' USING errcode = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_clan_members
    WHERE clan_id = p_clan AND user_id = p_new_leader
  ) THEN
    RAISE EXCEPTION 'Target must be clan member';
  END IF;

  UPDATE public.solyx_clan_members SET role = 'officer'
  WHERE clan_id = p_clan AND user_id = uid;
  UPDATE public.solyx_clan_members SET role = 'leader'
  WHERE clan_id = p_clan AND user_id = p_new_leader;
  UPDATE public.solyx_clans SET leader_id = p_new_leader WHERE id = p_clan;
  RETURN true;
END;
$function$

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
  clean_name text := trim(coalesce(p_name, ''));
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF length(clean_name) < 1 OR length(clean_name) > 64 THEN
    RAISE EXCEPTION 'Group name must be 1-64 characters' USING errcode = '22023';
  END IF;

  ids := ARRAY(
    SELECT DISTINCT x
    FROM unnest(coalesce(p_member_ids, '{}'::uuid[])) AS x
    WHERE x IS NOT NULL AND x <> uid
  );
  IF cardinality(ids) > 49 THEN RAISE EXCEPTION 'Group limit is 50 members'; END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(ids) AS x
    WHERE NOT EXISTS (
      SELECT 1 FROM public.friendships f
      WHERE (f.user_a = uid AND f.user_b = x) OR (f.user_b = uid AND f.user_a = x)
    )
  ) THEN RAISE EXCEPTION 'Only friends can be invited'; END IF;
  IF EXISTS (SELECT 1 FROM unnest(ids) AS x WHERE public.solyx_is_blocked_between(uid, x)) THEN
    RAISE EXCEPTION 'Blocked user in invite list';
  END IF;

  INSERT INTO public.conversations(kind, created_by) VALUES ('group', uid) RETURNING id INTO cid;
  INSERT INTO public.conversation_members(conversation_id, user_id) VALUES (cid, uid);
  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role) VALUES (cid, uid, 'owner');
  INSERT INTO public.solyx_group_metadata(conversation_id, name) VALUES (cid, clean_name);
  INSERT INTO public.conversation_members(conversation_id, user_id)
    SELECT cid, x FROM unnest(ids) AS x;
  INSERT INTO public.solyx_group_roles(conversation_id, user_id, role)
    SELECT cid, x, 'member' FROM unnest(ids) AS x;
  RETURN cid;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_delete_dm_message(p_message uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  deleted_count integer;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  DELETE FROM public.chat_messages c
  WHERE c.id = p_message
    AND c.sender_id = uid
    AND EXISTS (
      SELECT 1 FROM public.conversation_members m
      WHERE m.conversation_id = c.conversation_id AND m.user_id = uid
    );
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN deleted_count = 1;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_edit_dm_message(p_message uuid, p_body text)
 RETURNS chat_messages
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  msg public.chat_messages;
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF length(trim(coalesce(p_body, ''))) < 1 OR length(p_body) > 4000 THEN
    RAISE EXCEPTION 'Message length invalid' USING errcode = '22023';
  END IF;
  UPDATE public.chat_messages c
  SET body = trim(p_body), edited_at = now()
  WHERE c.id = p_message
    AND c.sender_id = uid
    AND EXISTS (
      SELECT 1 FROM public.conversation_members m
      WHERE m.conversation_id = c.conversation_id AND m.user_id = uid
    )
    AND c.deleted_at IS NULL
  RETURNING c.* INTO msg;
  IF msg.id IS NULL THEN RAISE EXCEPTION 'Message not found or cannot edit'; END IF;
  RETURN msg;
END;
$function$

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
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles r
    WHERE r.conversation_id = p_conversation AND r.user_id = uid AND r.role IN ('owner', 'admin')
  ) THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );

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
      WHERE (f.user_a = uid AND f.user_b = x) OR (f.user_b = uid AND f.user_a = x)
    )
  ) THEN RAISE EXCEPTION 'Can add only your friends'; END IF;
  IF EXISTS (SELECT 1 FROM unnest(ids) AS x WHERE public.solyx_is_blocked_between(uid, x)) THEN
    RAISE EXCEPTION 'Blocked user in invite list';
  END IF;
  IF (SELECT count(*) FROM public.conversation_members WHERE conversation_id = p_conversation)
       + cardinality(ids) > 50 THEN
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
$function$

CREATE OR REPLACE FUNCTION public.solyx_group_remove_member(p_conversation uuid, p_user uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  role_self text;
  role_target text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF p_user IS NULL THEN RAISE EXCEPTION 'Target user is required' USING errcode = '22023'; END IF;

  SELECT role INTO role_self
  FROM public.solyx_group_roles
  WHERE conversation_id = p_conversation AND user_id = uid;
  SELECT role INTO role_target
  FROM public.solyx_group_roles
  WHERE conversation_id = p_conversation AND user_id = p_user;

  IF role_self IS NULL OR role_target IS NULL THEN RETURN false; END IF;

  IF uid = p_user THEN
    IF role_self = 'owner' AND EXISTS (
      SELECT 1 FROM public.conversation_members
      WHERE conversation_id = p_conversation AND user_id <> uid
    ) THEN
      RAISE EXCEPTION 'Owner must transfer ownership first';
    END IF;
  ELSE
    IF role_self NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
    END IF;
    IF role_target = 'owner' OR (role_self = 'admin' AND role_target = 'admin') THEN
      RAISE EXCEPTION 'Cannot remove this role';
    END IF;
  END IF;

  DELETE FROM public.conversation_members
  WHERE conversation_id = p_conversation AND user_id = p_user;
  DELETE FROM public.solyx_group_roles
  WHERE conversation_id = p_conversation AND user_id = p_user;
  RETURN true;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_group_set_avatar(p_conversation uuid, p_avatar_url text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles
    WHERE conversation_id = p_conversation AND user_id = auth.uid() AND role IN ('owner', 'admin')
  ) THEN
    RAISE EXCEPTION 'Admin permission required' USING errcode = '42501';
  END IF;
  IF p_avatar_url IS NOT NULL AND (length(p_avatar_url) > 500 OR p_avatar_url !~ '^https?://') THEN
    RAISE EXCEPTION 'Avatar URL must be HTTP(S)' USING errcode = '22023';
  END IF;
  UPDATE public.solyx_group_metadata
  SET avatar_url = p_avatar_url, updated_at = now()
  WHERE conversation_id = p_conversation;
  RETURN FOUND;
END;
$function$

CREATE OR REPLACE FUNCTION public.solyx_group_set_name(p_conversation uuid, p_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles
    WHERE conversation_id = p_conversation AND user_id = auth.uid() AND role IN ('owner', 'admin')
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
$function$

CREATE OR REPLACE FUNCTION public.solyx_group_transfer_owner(p_conversation uuid, p_new_owner uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Owner permission required' USING errcode = '42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.solyx_group_roles
    WHERE conversation_id = p_conversation AND user_id = uid AND role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Owner permission required' USING errcode = '42501';
  END IF;
  IF p_new_owner IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.conversation_members
    WHERE conversation_id = p_conversation AND user_id = p_new_owner
  ) THEN
    RAISE EXCEPTION 'Target must be a member';
  END IF;
  UPDATE public.solyx_group_roles SET role = 'admin'
  WHERE conversation_id = p_conversation AND user_id = uid;
  UPDATE public.solyx_group_roles SET role = 'owner'
  WHERE conversation_id = p_conversation AND user_id = p_new_owner;
  RETURN true;
END;
$function$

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
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  SELECT c.conversation_id INTO cid
  FROM public.chat_messages c
  JOIN public.conversation_members m ON m.conversation_id = c.conversation_id
  WHERE c.id = p_message AND m.user_id = uid;
  IF cid IS NULL THEN RAISE EXCEPTION 'Message unavailable'; END IF;
  INSERT INTO public.chat_message_pins(conversation_id, message_id, pinned_by)
  VALUES (cid, p_message, uid)
  ON CONFLICT DO NOTHING;
  RETURN true;
END;
$function$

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

  IF NOT public.solyx_can_start_dm(other_user) THEN
    RAISE EXCEPTION 'Direct messages are not allowed by the recipient privacy settings or block rules'
      USING errcode = '42501';
  END IF;

  pair_key := least(me::text, other_user::text) || ':' || greatest(me::text, other_user::text);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('solyx-dm:' || pair_key, 0));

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
    AND (SELECT count(*) FROM public.conversation_members m WHERE m.conversation_id = c.id) = 2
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
$function$

CREATE OR REPLACE FUNCTION public.solyx_toggle_dm_reaction(p_message uuid, p_emoji text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  removed boolean;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  IF p_emoji IS NULL OR p_emoji NOT IN ('👍', '❤️', '😂', '😮', '😢', '🔥', '🎉', '👎') THEN
    RAISE EXCEPTION 'Reaction not allowed' USING errcode = '22023';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.chat_messages c
    JOIN public.conversation_members m ON m.conversation_id = c.conversation_id
    WHERE c.id = p_message AND m.user_id = uid
  ) THEN
    RAISE EXCEPTION 'Not a conversation member' USING errcode = '42501';
  END IF;

  DELETE FROM public.chat_message_reactions
  WHERE message_id = p_message AND user_id = uid AND emoji = p_emoji;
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
$function$

CREATE OR REPLACE FUNCTION public.solyx_unpin_dm_message(p_message uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated' USING errcode = '42501'; END IF;
  SELECT conversation_id INTO cid
  FROM public.chat_message_pins
  WHERE message_id = p_message;
  IF cid IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.conversation_members m
    WHERE m.conversation_id = cid AND m.user_id = uid
  ) THEN
    RETURN false;
  END IF;
  DELETE FROM public.chat_message_pins
  WHERE message_id = p_message AND conversation_id = cid;
  RETURN true;
END;
$function$
