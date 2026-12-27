CREATE OR REPLACE FUNCTION public.admin_global_chat_delete_message(
  p_message_id uuid,
  p_reason text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_message public.global_chat_messages%rowtype;
  v_reason text := trim(coalesce(p_reason, ''));
BEGIN
  IF NOT public.is_solyx_admin() THEN
    RAISE EXCEPTION 'Admin access required' USING errcode = '42501';
  END IF;
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode = '42501';
  END IF;
  IF p_message_id IS NULL OR length(v_reason) < 3 OR length(v_reason) > 1000 THEN
    RAISE EXCEPTION 'Message id and a 3-1000 character reason are required' USING errcode = '22023';
  END IF;

  DELETE FROM public.global_chat_messages
  WHERE id = p_message_id
  RETURNING * INTO v_message;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO core.audit_events(
    product_key, actor_user_id, event_type, target_type, target_id, details
  )
  VALUES(
    'admin', v_actor, 'global_chat.message_deleted', 'global_chat_message',
    p_message_id::text,
    jsonb_build_object(
      'reason', v_reason,
      'sender_id', v_message.sender_id,
      'created_at', v_message.created_at
    )
  );

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_global_chat_review_report(
  p_report_id uuid,
  p_status text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_report public.global_chat_reports%rowtype;
BEGIN
  IF NOT public.is_solyx_admin() THEN
    RAISE EXCEPTION 'Admin access required' USING errcode = '42501';
  END IF;
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode = '42501';
  END IF;
  IF p_report_id IS NULL OR p_status NOT IN ('reviewed', 'dismissed') THEN
    RAISE EXCEPTION 'Invalid report id or status' USING errcode = '22023';
  END IF;

  UPDATE public.global_chat_reports
  SET status = p_status, reviewed_at = now(), reviewed_by = v_actor
  WHERE id = p_report_id
  RETURNING * INTO v_report;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO core.audit_events(
    product_key, actor_user_id, event_type, target_type, target_id, details
  )
  VALUES(
    'admin', v_actor, 'global_chat.report_reviewed', 'global_chat_report',
    p_report_id::text,
    jsonb_build_object(
      'status', p_status,
      'message_id', v_report.message_id,
      'reporter_id', v_report.reporter_id,
      'reason', v_report.reason
    )
  );

  RETURN true;
END;
$function$;
