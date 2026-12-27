-- Explicit NULL arguments must not turn a bounded list into an unbounded query.
CREATE OR REPLACE FUNCTION public.admin_global_chat_list_reports(p_limit integer DEFAULT 100)
RETURNS TABLE(
  report_id uuid,
  message_id uuid,
  reporter_id uuid,
  reason text,
  status text,
  created_at timestamptz,
  message_body text,
  message_sender uuid,
  message_author text,
  message_created_at timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT r.id, r.message_id, r.reporter_id, r.reason, r.status, r.created_at,
         m.body, m.sender_id, m.author_name, m.created_at
  FROM public.global_chat_reports r
  JOIN public.global_chat_messages m ON m.id = r.message_id
  WHERE public.is_solyx_admin()
  ORDER BY r.created_at DESC
  LIMIT greatest(1, least(coalesce(p_limit, 100), 250));
$function$;

CREATE OR REPLACE FUNCTION public.solyx_clan_list(p_limit integer DEFAULT 30)
RETURNS TABLE(
  clan_id uuid,
  name text,
  tag text,
  description text,
  avatar_url text,
  leader_id uuid,
  members_count bigint,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SET search_path = ''
AS $function$
  SELECT c.id, c.name, c.tag, c.description, c.avatar_url, c.leader_id,
         count(m.user_id), c.created_at
  FROM public.solyx_clans c
  LEFT JOIN public.solyx_clan_members m ON m.clan_id = c.id
  GROUP BY c.id
  ORDER BY count(m.user_id) DESC, c.created_at DESC
  LIMIT greatest(1, least(coalesce(p_limit, 30), 100));
$function$;
