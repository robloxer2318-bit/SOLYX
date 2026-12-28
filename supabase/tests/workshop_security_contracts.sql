-- Run from the Supabase SQL editor as the database owner.
-- Contract checks for the authenticated Workshop catalog and private Storage.

DO $test$
BEGIN
  IF to_regclass('public.workshop_items') IS NULL
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.workshop_items'::regclass) THEN
    RAISE EXCEPTION 'Workshop catalog table is missing or RLS is disabled';
  END IF;

  IF has_table_privilege('anon', 'public.workshop_items', 'SELECT')
     OR has_table_privilege('anon', 'public.workshop_items', 'INSERT')
     OR has_table_privilege('anon', 'public.workshop_items', 'UPDATE')
     OR has_table_privilege('anon', 'public.workshop_items', 'DELETE') THEN
    RAISE EXCEPTION 'anon unexpectedly has Workshop catalog privileges';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.workshop_items', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.workshop_items', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.workshop_items', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.workshop_items', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated Workshop catalog privileges are incomplete';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='workshop_items' AND policyname='workshop_items_insert_own' AND cmd='INSERT' AND coalesce(with_check,'') LIKE '%auth.uid()%')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='workshop_items' AND policyname='workshop_items_update_own' AND cmd='UPDATE' AND coalesce(qual,'') LIKE '%auth.uid()%' AND coalesce(with_check,'') LIKE '%auth.uid()%')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='workshop_items' AND policyname='workshop_items_delete_own' AND cmd='DELETE' AND coalesce(qual,'') LIKE '%auth.uid()%') THEN
    RAISE EXCEPTION 'Workshop item mutations are not owner-scoped';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='solyx-workshop' AND public=false AND file_size_limit=104857600 AND allowed_mime_types @> ARRAY['application/zip','image/png','image/jpeg','image/webp']::text[]) THEN
    RAISE EXCEPTION 'Workshop Storage bucket settings are incorrect';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='workshop_storage_insert_own' AND cmd='INSERT' AND coalesce(with_check,'') LIKE '%auth.uid()%')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='workshop_storage_delete_own' AND cmd='DELETE' AND coalesce(qual,'') LIKE '%auth.uid()%') THEN
    RAISE EXCEPTION 'Workshop Storage writes are not scoped to the owner folder';
  END IF;

  IF to_regclass('public.workshop_download_events') IS NULL
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.workshop_download_events'::regclass)
     OR has_table_privilege('authenticated','public.workshop_download_events','SELECT')
     OR NOT has_table_privilege('authenticated','public.workshop_download_events','INSERT') THEN
    RAISE EXCEPTION 'Workshop download event permissions are incorrect';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='workshop_count_download_after_insert' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='workshop_count_download' AND p.prosecdef AND coalesce(array_to_string(p.proconfig,','),'') LIKE '%search_path=""%' AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE')) THEN
    RAISE EXCEPTION 'Workshop download counter trigger is missing or exposed';
  END IF;

  IF to_regprocedure('public.workshop_record_download(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'Deprecated public Workshop download RPC still exists';
  END IF;
END;
$test$;
