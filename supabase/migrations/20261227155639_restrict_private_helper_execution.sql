CREATE OR REPLACE FUNCTION account.has_admin_access()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT private.has_admin_access();
$function$;

CREATE OR REPLACE FUNCTION public.claim_event_pin(p_event_id uuid)
RETURNS TABLE(event_id uuid, pin_id uuid, awarded boolean)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT * FROM private.claim_event_pin(p_event_id);
$function$;

CREATE OR REPLACE FUNCTION public.resolve_solyx_username(p_username text)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT private.resolve_solyx_username(p_username);
$function$;

REVOKE ALL ON FUNCTION private.claim_event_pin(uuid) FROM authenticated;
REVOKE ALL ON FUNCTION private.has_admin_access() FROM authenticated;
REVOKE ALL ON FUNCTION private.resolve_solyx_username(text) FROM authenticated;

GRANT EXECUTE ON FUNCTION account.has_admin_access() TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_event_pin(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.resolve_solyx_username(text) TO authenticated, service_role;
