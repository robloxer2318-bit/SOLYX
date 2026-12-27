-- Transactional negative tests for privileged Account/Admin RPC authorization.
-- Run in Supabase SQL Editor as the database owner.
-- Creates one temporary Auth user and rolls the entire transaction back.

BEGIN;

DO $setup$
DECLARE
  test_user_id uuid := gen_random_uuid();
BEGIN
  INSERT INTO auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    is_sso_user, is_anonymous
  )
  VALUES (
    test_user_id,
    'authenticated',
    'authenticated',
    'solyx-admin-auth-smoke-' || replace(test_user_id::text, '-', '') || '@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now(),
    false,
    false
  );

  PERFORM set_config('request.jwt.claim.sub', test_user_id::text, true);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', test_user_id, 'role', 'authenticated')::text,
    true
  );
END;
$setup$;

SET LOCAL ROLE authenticated;

DO $admin_auth_smoke$
DECLARE
  denied boolean;
  row_count bigint;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Test user identity was not established';
  END IF;

  IF public.is_solyx_admin() OR account.has_admin_access() THEN
    RAISE EXCEPTION 'Temporary test user unexpectedly has admin access';
  END IF;

  IF public.admin_get_moderation_status(auth.uid()) IS NOT NULL THEN
    RAISE EXCEPTION 'Non-admin received moderation status details';
  END IF;

  SELECT count(*) INTO row_count
  FROM public.admin_global_chat_list_reports(10);
  IF row_count <> 0 THEN
    RAISE EXCEPTION 'Non-admin received global-chat reports';
  END IF;

  denied := false;
  BEGIN
    PERFORM account.assign_administrator(auth.uid());
  EXCEPTION WHEN SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'assign_administrator did not reject a non-Founder'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_list_audit(10);
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_list_audit did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_list_moderation(10);
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_list_moderation did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_list_users(10);
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_list_users did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_global_chat_delete_message(gen_random_uuid(), 'authorization smoke test');
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_global_chat_delete_message did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_global_chat_review_report(gen_random_uuid(), 'dismissed');
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_global_chat_review_report did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_moderation_action(gen_random_uuid(), 'ban', 'authorization smoke test', 5);
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_moderation_action did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.admin_review_creator(gen_random_uuid(), 'approved', 'authorization smoke test');
  EXCEPTION WHEN SQLSTATE 'P0001' OR SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'admin_review_creator did not reject a non-admin'; END IF;

  denied := false;
  BEGIN
    PERFORM public.keyguard_create_admin_invite();
  EXCEPTION WHEN SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'keyguard_create_admin_invite did not reject a non-Founder'; END IF;

  denied := false;
  BEGIN
    PERFORM public.keyguard_list_admin_invites();
  EXCEPTION WHEN SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'keyguard_list_admin_invites did not reject a non-Founder'; END IF;

  denied := false;
  BEGIN
    PERFORM public.keyguard_revoke_admin_invite(gen_random_uuid());
  EXCEPTION WHEN SQLSTATE '42501' THEN
    denied := true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'keyguard_revoke_admin_invite did not reject a non-Founder'; END IF;
END;
$admin_auth_smoke$;

ROLLBACK;

SELECT 'SOLYX privileged RPC non-admin authorization smoke test passed; temporary user and all data rolled back' AS result;
