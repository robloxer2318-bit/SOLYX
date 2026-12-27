-- Hardening pass: remove mutable public search_path from schema-qualified
-- SECURITY DEFINER functions. Keep the existing function grants unchanged.
ALTER FUNCTION public.admin_global_chat_delete_message(uuid, text) SET search_path = '';
ALTER FUNCTION public.admin_global_chat_list_reports(integer) SET search_path = '';
ALTER FUNCTION public.admin_global_chat_review_report(uuid, text) SET search_path = '';
ALTER FUNCTION public.solyx_block_user(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_can_receive_friend_request(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_can_start_dm(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_can_view_presence(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_is_blocked_between(uuid, uuid) SET search_path = '';
ALTER FUNCTION public.solyx_search_users(text) SET search_path = '';
ALTER FUNCTION public.solyx_should_hide_global_message(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_start_dm(uuid) SET search_path = '';
ALTER FUNCTION public.solyx_unblock_user(uuid) SET search_path = '';

-- Qualify the two previously unqualified table references before clearing
-- the search_path. Function signature and result shape remain unchanged.
CREATE OR REPLACE FUNCTION public.solyx_my_clan()
RETURNS TABLE(
  clan_id uuid,
  clan_name text,
  clan_tag text,
  clan_description text,
  clan_avatar_url text,
  leader_id uuid,
  chat_conversation_id uuid,
  my_role text,
  member_count bigint,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT c.id, c.name, c.tag, c.description, c.avatar_url, c.leader_id,
         c.chat_conversation_id, m.role,
         (SELECT count(*) FROM public.solyx_clan_members cm WHERE cm.clan_id = c.id),
         c.created_at
  FROM public.solyx_clan_members m
  JOIN public.solyx_clans c ON c.id = m.clan_id
  WHERE m.user_id = auth.uid()
  LIMIT 1;
$function$;
