-- Run from the Supabase SQL editor as the database owner.
-- This script creates no rows. It verifies anonymous privilege boundaries,
-- key uniqueness indexes, and that mutation RPCs reject missing authentication.

DO $test$
DECLARE
  f record;
BEGIN
  IF has_table_privilege('anon', 'public.solyx_profiles', 'INSERT')
     OR has_table_privilege('anon', 'public.solyx_profiles', 'UPDATE')
     OR has_table_privilege('anon', 'public.solyx_profiles', 'DELETE') THEN
    RAISE EXCEPTION 'anon unexpectedly has profile write privileges';
  END IF;

  IF NOT has_table_privilege('anon', 'public.app_releases', 'SELECT') THEN
    RAISE EXCEPTION 'anon release metadata read privilege is missing';
  END IF;

  -- Internal service tables are intentionally inaccessible to browser roles.
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.service_events'),
      ('public.services'),
      ('public.telegram_release_publications')
    ) AS internal_tables(relation_name)
    WHERE to_regclass(relation_name) IS NULL
       OR NOT (
         SELECT c.relrowsecurity
         FROM pg_class c
         WHERE c.oid = to_regclass(relation_name)
       )
       OR EXISTS (
         SELECT 1
         FROM pg_policies p
         WHERE (p.schemaname || '.' || p.tablename) = relation_name
       )
       OR has_table_privilege('anon', relation_name, 'SELECT')
       OR has_table_privilege('anon', relation_name, 'INSERT')
       OR has_table_privilege('anon', relation_name, 'UPDATE')
       OR has_table_privilege('anon', relation_name, 'DELETE')
       OR has_table_privilege('authenticated', relation_name, 'SELECT')
       OR has_table_privilege('authenticated', relation_name, 'INSERT')
       OR has_table_privilege('authenticated', relation_name, 'UPDATE')
       OR has_table_privilege('authenticated', relation_name, 'DELETE')
  ) THEN
    RAISE EXCEPTION 'internal service tables must keep RLS enabled, no client policies, and no browser-role table privileges';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'global_chat_messages'
      AND policyname = 'global_chat_read_authenticated'
      AND cmd = 'SELECT'
      AND roles @> ARRAY['authenticated']::name[]
      AND coalesce(qual, '') LIKE '%NOT solyx_should_hide_global_message(sender_id)%'
  ) THEN
    RAISE EXCEPTION 'global chat RLS must hide messages from users blocked by the current account';
  END IF;

  IF (
    SELECT count(*)
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'global_chat_messages'
      AND cmd = 'SELECT'
  ) <> 1 THEN
    RAISE EXCEPTION 'global chat must not have additional permissive SELECT policies that bypass block visibility';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.solyx_should_hide_global_message(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.solyx_should_hide_global_message(uuid)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'global chat block-visibility helper grants are incorrect';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM storage.buckets b
    WHERE b.id = 'solyx-avatars'
      AND b.public = true
      AND b.file_size_limit = 5242880
      AND cardinality(b.allowed_mime_types) = 3
      AND b.allowed_mime_types @> ARRAY['image/png', 'image/jpeg', 'image/webp']::text[]
  ) THEN
    RAISE EXCEPTION 'avatar bucket must remain public, limited to 5 MiB, and restricted to PNG/JPEG/WebP';
  END IF;

  IF NOT has_table_privilege('authenticated', 'storage.objects', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'storage.objects', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'storage.objects', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'storage.objects', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated role is missing required avatar object privileges';
  END IF;

  IF EXISTS (
    SELECT required.command
    FROM (VALUES
      ('INSERT', 'solyx_avatars_user_insert'),
      ('SELECT', 'solyx_avatars_user_select'),
      ('UPDATE', 'solyx_avatars_user_update'),
      ('DELETE', 'solyx_avatars_user_delete')
    ) AS required(command, policy_name)
    WHERE NOT EXISTS (
      SELECT 1
      FROM pg_policies p
      WHERE p.schemaname = 'storage'
        AND p.tablename = 'objects'
        AND p.policyname = required.policy_name
        AND p.cmd = required.command
        AND (coalesce(p.qual, '') || ' ' || coalesce(p.with_check, '')) LIKE '%solyx-avatars%'
        AND (coalesce(p.qual, '') || ' ' || coalesce(p.with_check, '')) LIKE '%storage.foldername(name)%'
        AND (coalesce(p.qual, '') || ' ' || coalesce(p.with_check, '')) LIKE '%auth.uid()%'
    )
  ) THEN
    RAISE EXCEPTION 'avatar Storage policies must restrict each operation to the authenticated user folder';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'anon can execute a public RPC';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND coalesce(array_to_string(p.proconfig, ','), '') LIKE '%search_path=public%'
  ) THEN
    RAISE EXCEPTION 'a public SECURITY DEFINER function still uses search_path=public';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname IN ('public', 'account')
      AND p.prosecdef
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND (
        coalesce(array_to_string(p.proconfig, ','), '') NOT LIKE '%search_path=""%'
        OR has_function_privilege('anon', p.oid, 'EXECUTE')
      )
  ) THEN
    RAISE EXCEPTION 'authenticated-callable public/account SECURITY DEFINER RPCs must use an empty search_path and remain unavailable to anon';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private'
      AND p.proname IN ('claim_event_pin', 'has_admin_access', 'resolve_solyx_username')
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'authenticated must not execute internal private helper functions directly';
  END IF;

  IF EXISTS (
    SELECT required.signature
    FROM (VALUES
      ('account.has_admin_access()'::regprocedure),
      ('public.claim_event_pin(uuid)'::regprocedure),
      ('public.resolve_solyx_username(text)'::regprocedure)
    ) AS required(signature)
    JOIN pg_proc p ON p.oid = required.signature
    WHERE NOT p.prosecdef
       OR coalesce(array_to_string(p.proconfig, ','), '') NOT LIKE '%search_path=""%'
       OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
       OR has_function_privilege('anon', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'private helper API wrappers must be hardened SECURITY DEFINER functions callable only by authenticated users';
  END IF;

  IF to_regclass('public.solyx_clan_members_one_clan_per_user') IS NULL
     OR to_regclass('public.solyx_clan_members_one_leader_per_clan') IS NULL
     OR to_regclass('public.solyx_group_roles_one_owner_per_conversation') IS NULL THEN
    RAISE EXCEPTION 'one or more uniqueness indexes are missing';
  END IF;

  IF position('pg_advisory_xact_lock' in pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure)) = 0
     OR position('pg_advisory_xact_lock' in pg_get_functiondef('public.solyx_group_set_avatar(uuid,text)'::regprocedure)) = 0
     OR position('pg_advisory_xact_lock' in pg_get_functiondef('public.solyx_group_set_name(uuid,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'group admin mutations must serialize role checks with ownership changes';
  END IF;

  IF position('FOR UPDATE' in pg_get_functiondef('public.solyx_clan_set_role(uuid,uuid,text)'::regprocedure)) = 0
     OR position('FOR UPDATE' in pg_get_functiondef('public.solyx_clan_review_join(uuid,uuid,boolean)'::regprocedure)) = 0
     OR position('FROM public.solyx_clans WHERE id = p_clan FOR UPDATE' in pg_get_functiondef('public.solyx_clan_leave(uuid)'::regprocedure)) = 0
     OR position('FROM public.solyx_clans WHERE id = p_clan FOR UPDATE' in pg_get_functiondef('public.solyx_clan_leave(uuid)'::regprocedure))
        > position('SELECT role INTO member_role' in pg_get_functiondef('public.solyx_clan_leave(uuid)'::regprocedure)) THEN
    RAISE EXCEPTION 'clan role mutations and member departures must serialize permission checks with leadership changes';
  END IF;

  IF position('c.deleted_at IS NULL' in pg_get_functiondef('public.solyx_pin_dm_message(uuid)'::regprocedure)) = 0
     OR position('FOR UPDATE OF c' in pg_get_functiondef('public.solyx_pin_dm_message(uuid)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'pinning must reject deleted messages and lock the message row';
  END IF;

  IF position('c.deleted_at IS NULL' in pg_get_functiondef('public.solyx_toggle_dm_reaction(uuid,text)'::regprocedure)) = 0
     OR position('FOR UPDATE OF c' in pg_get_functiondef('public.solyx_toggle_dm_reaction(uuid,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'reactions must reject deleted messages and lock the message row';
  END IF;

  IF coalesce(array_to_string((SELECT p.proconfig FROM pg_proc p WHERE p.oid = 'public.solyx_get_my_privacy_settings()'::regprocedure), ','), '') NOT LIKE '%search_path=""%'
     OR coalesce(array_to_string((SELECT p.proconfig FROM pg_proc p WHERE p.oid = 'public.solyx_update_my_privacy_settings(text,text,text,boolean,uuid[])'::regprocedure), ','), '') NOT LIKE '%search_path=""%' THEN
    RAISE EXCEPTION 'privacy RPCs must use an empty search_path';
  END IF;

  IF position('FOR UPDATE' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure)) = 0
     OR position('FOR UPDATE' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure))
        > position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure))
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure))
        > position('INSERT INTO public.solyx_user_blocks' IN pg_get_functiondef('public.solyx_block_user(uuid)'::regprocedure)) THEN
    RAISE EXCEPTION 'block_user must lock pending requests and then the user pair before writing the block';
  END IF;

  IF position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_unblock_user(uuid)'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_unblock_user(uuid)'::regprocedure))
        > position('DELETE FROM public.solyx_user_blocks' IN pg_get_functiondef('public.solyx_unblock_user(uuid)'::regprocedure)) THEN
    RAISE EXCEPTION 'unblock_user must serialize with pair interactions';
  END IF;

  IF position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_start_dm(uuid)'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_start_dm(uuid)'::regprocedure))
        > position('solyx_can_start_dm' IN pg_get_functiondef('public.solyx_start_dm(uuid)'::regprocedure)) THEN
    RAISE EXCEPTION 'start_dm must acquire the pair lock before checking block/privacy state';
  END IF;

  IF position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_enforce_block_on_friend_request()'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_enforce_block_on_friend_request()'::regprocedure))
        > position('solyx_is_blocked_between' IN pg_get_functiondef('public.solyx_enforce_block_on_friend_request()'::regprocedure))
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_enforce_block_on_friend_request()'::regprocedure))
        > position('solyx_can_receive_friend_request' IN pg_get_functiondef('public.solyx_enforce_block_on_friend_request()'::regprocedure)) THEN
    RAISE EXCEPTION 'friend request trigger must serialize before block/privacy checks';
  END IF;

  IF NOT (SELECT p.prosecdef
          AND coalesce(array_to_string(p.proconfig, ','), '') LIKE '%search_path=""%'
          FROM pg_proc p
          WHERE p.oid = 'public.solyx_enforce_block_on_friend_request()'::regprocedure)
     OR has_function_privilege('authenticated', 'public.solyx_enforce_block_on_friend_request()'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.solyx_enforce_block_on_friend_request()'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'friend-request trigger function must remain hardened and trigger-only';
  END IF;

  IF position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_create_group(text,uuid[])'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_create_group(text,uuid[])'::regprocedure))
        > position('FROM public.friendships' IN pg_get_functiondef('public.solyx_create_group(text,uuid[])'::regprocedure))
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_create_group(text,uuid[])'::regprocedure))
        > position('solyx_is_blocked_between' IN pg_get_functiondef('public.solyx_create_group(text,uuid[])'::regprocedure)) THEN
    RAISE EXCEPTION 'create_group must lock invited user pairs before membership checks';
  END IF;

  IF position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure)) = 0
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure))
        > position('FROM public.friendships' IN pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure))
     OR position('solyx-user-pair:' IN pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure))
        > position('solyx_is_blocked_between' IN pg_get_functiondef('public.solyx_group_add_members(uuid,uuid[])'::regprocedure)) THEN
    RAISE EXCEPTION 'group_add_members must lock invited user pairs before membership checks';
  END IF;

  IF position('pg_advisory_xact_lock' IN pg_get_functiondef('public.solyx_can_send_conversation_message(uuid)'::regprocedure)) = 0
     OR position('pg_advisory_xact_lock' IN pg_get_functiondef('public.solyx_can_send_conversation_message(uuid)'::regprocedure))
        > position('solyx_is_blocked_between' IN pg_get_functiondef('public.solyx_can_send_conversation_message(uuid)'::regprocedure))
     OR NOT has_function_privilege('authenticated', 'public.solyx_can_send_conversation_message(uuid)'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.solyx_can_send_conversation_message(uuid)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'conversation send helper must serialize pair checks and remain authenticated-only';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'chat_messages'
      AND policyname = 'messages_insert_member_allowed'
      AND cmd = 'INSERT'
      AND coalesce(with_check, '') LIKE '%solyx_can_send_conversation_message%'
  ) THEN
    RAISE EXCEPTION 'chat message INSERT policy must apply block-aware conversation send checks';
  END IF;

  IF position('solyx_can_send_conversation_message' IN pg_get_functiondef('public.solyx_enforce_block_on_dm_message()'::regprocedure)) = 0
     OR has_function_privilege('authenticated', 'public.solyx_enforce_block_on_dm_message()'::regprocedure, 'EXECUTE')
     OR has_function_privilege('anon', 'public.solyx_enforce_block_on_dm_message()'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'chat message BEFORE trigger must use the lock-aware helper and remain trigger-only';
  END IF;

  IF position('solyx_can_send_conversation_message' IN pg_get_functiondef('public.solyx_pin_dm_message(uuid)'::regprocedure)) = 0
     OR position('solyx_can_send_conversation_message' IN pg_get_functiondef('public.solyx_toggle_dm_reaction(uuid,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'pin and reaction RPCs must enforce the same blocked-conversation rule';
  END IF;

  FOR f IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'solyx_start_dm','solyx_block_user','solyx_unblock_user','solyx_clan_create','solyx_clan_leave',
        'solyx_clan_request_join','solyx_clan_review_join',
        'solyx_clan_set_role','solyx_clan_transfer_leader',
        'solyx_create_group','solyx_group_add_members',
        'solyx_group_remove_member','solyx_group_set_avatar',
        'solyx_group_set_name','solyx_group_transfer_owner',
        'solyx_delete_dm_message','solyx_edit_dm_message',
        'solyx_pin_dm_message','solyx_unpin_dm_message',
        'solyx_toggle_dm_reaction'
      )
      AND (
        NOT p.prosecdef
        OR coalesce(array_to_string(p.proconfig, ','), '') NOT LIKE '%search_path=""%'
        OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
        OR has_function_privilege('anon', p.oid, 'EXECUTE')
      )
  LOOP
    RAISE EXCEPTION 'RPC security configuration failed: %', f.signature;
  END LOOP;
END;
$test$;

DO $auth_tests$
BEGIN
  BEGIN PERFORM public.solyx_start_dm(gen_random_uuid()); RAISE EXCEPTION 'start_dm accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' OR SQLSTATE '22023' THEN NULL; END;
  BEGIN PERFORM public.solyx_block_user(gen_random_uuid()); RAISE EXCEPTION 'block_user accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_unblock_user(gen_random_uuid()); RAISE EXCEPTION 'unblock_user accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_create('Test Clan','TST',''); RAISE EXCEPTION 'clan_create accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_leave(gen_random_uuid()); RAISE EXCEPTION 'clan_leave accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_request_join(gen_random_uuid(),''); RAISE EXCEPTION 'clan_request_join accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_review_join(gen_random_uuid(),gen_random_uuid(),true); RAISE EXCEPTION 'clan_review_join accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_set_role(gen_random_uuid(),gen_random_uuid(),'member'); RAISE EXCEPTION 'clan_set_role accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_clan_transfer_leader(gen_random_uuid(),gen_random_uuid()); RAISE EXCEPTION 'clan_transfer_leader accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_create_group('Test Group','{}'::uuid[]); RAISE EXCEPTION 'create_group accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_group_add_members(gen_random_uuid(),'{}'::uuid[]); RAISE EXCEPTION 'group_add_members accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_group_remove_member(gen_random_uuid(),gen_random_uuid()); RAISE EXCEPTION 'group_remove_member accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_group_set_avatar(gen_random_uuid(),NULL); RAISE EXCEPTION 'group_set_avatar accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_group_set_name(gen_random_uuid(),'Test'); RAISE EXCEPTION 'group_set_name accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_group_transfer_owner(gen_random_uuid(),gen_random_uuid()); RAISE EXCEPTION 'group_transfer_owner accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_delete_dm_message(gen_random_uuid()); RAISE EXCEPTION 'delete_dm_message accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_edit_dm_message(gen_random_uuid(),'test'); RAISE EXCEPTION 'edit_dm_message accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_pin_dm_message(gen_random_uuid()); RAISE EXCEPTION 'pin_dm_message accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_unpin_dm_message(gen_random_uuid()); RAISE EXCEPTION 'unpin_dm_message accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
  BEGIN PERFORM public.solyx_toggle_dm_reaction(gen_random_uuid(),'👍'); RAISE EXCEPTION 'toggle_dm_reaction accepted no-auth'; EXCEPTION WHEN SQLSTATE '42501' THEN NULL; END;
END;
$auth_tests$;

SELECT 'SOLYX backend security checks passed' AS result;
