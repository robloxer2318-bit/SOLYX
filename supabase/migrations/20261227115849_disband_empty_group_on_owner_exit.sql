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

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('solyx-group:' || p_conversation::text, 0)
  );

  SELECT role INTO role_self
  FROM public.solyx_group_roles
  WHERE conversation_id = p_conversation AND user_id = uid;
  SELECT role INTO role_target
  FROM public.solyx_group_roles
  WHERE conversation_id = p_conversation AND user_id = p_user;

  IF role_self IS NULL OR role_target IS NULL THEN RETURN false; END IF;

  IF uid = p_user THEN
    IF role_self = 'owner' THEN
      IF EXISTS (
        SELECT 1 FROM public.conversation_members
        WHERE conversation_id = p_conversation AND user_id <> uid
      ) THEN
        RAISE EXCEPTION 'Owner must transfer ownership first';
      END IF;

      -- The final owner leaving disbands the group. Related members, roles,
      -- metadata, messages, and pins are removed by their ON DELETE CASCADE FKs.
      DELETE FROM public.conversations
      WHERE id = p_conversation AND kind = 'group';
      RETURN FOUND;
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
