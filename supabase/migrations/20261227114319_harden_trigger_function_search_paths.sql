-- Trigger functions are invoked by PostgreSQL triggers, not exposed as client RPCs.
-- Their relation/function references are schema-qualified, so a mutable public search_path is unnecessary.
ALTER FUNCTION public.solyx_activity_friendship_created() SET search_path = '';
ALTER FUNCTION public.solyx_chat_enforce_moderation() SET search_path = '';
ALTER FUNCTION public.solyx_enforce_block_on_dm_message() SET search_path = '';
ALTER FUNCTION public.solyx_enforce_block_on_friend_request() SET search_path = '';
ALTER FUNCTION public.solyx_friend_request_accept() SET search_path = '';
ALTER FUNCTION public.solyx_global_chat_guard() SET search_path = '';
ALTER FUNCTION public.solyx_global_chat_prepare() SET search_path = '';
ALTER FUNCTION public.solyx_notify_dm_message() SET search_path = '';
ALTER FUNCTION public.solyx_notify_friend_request() SET search_path = '';
ALTER FUNCTION public.solyx_notify_friend_request_response() SET search_path = '';
ALTER FUNCTION public.solyx_notify_moderation() SET search_path = '';
