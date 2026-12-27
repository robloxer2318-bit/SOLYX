# Supabase migration history gap

The live SOLYX Core database currently records **65 migrations**. The repository mirrors the **16 recent migrations** listed under `supabase/migrations/` from the 27 December 2026 hardening pass.

The SQL source for the earlier **49 migrations** is not available through the connected migration-history listing, which exposes version/name metadata but not the original SQL bodies. Those migrations are listed here so they are not silently forgotten. Do not run a reconstructed baseline over the live project as a substitute for the original migration source.

## Historical migrations not yet mirrored

- `20261111142723` — `grant_profile_self_update_columns`
- `20261111145400` — `lock_down_account_api_grants`
- `20261111150134` — `harden_role_assignment_and_audit_trail`
- `20261111150228` — `tighten_internal_trigger_function_grants`
- `20261112130609` — `solyx_ecosystem_foundation_v1`
- `20261112130847` — `solyx_use_canonical_account_schema`
- `20261112143254` — `keyguard_invite_lifecycle_v1`
- `20261112143558` — `keyguard_require_verified_discord_identity`
- `20261116141439` — `solyx_events_pins_backend`
- `20261116141453` — `solyx_admin_status_rpc`
- `20261116141558` — `solyx_resolve_username_for_admin`
- `20261116141618` — `harden_solyx_admin_helpers`
- `20261117143950` — `solyx_event_pin_claim_rpc`
- `20261117144005` — `solyx_event_pin_claim_api`
- `20261117144849` — `solyx_release_channel_v1`
- `20261117153917` — `solyx_admin_console_rpc_v1`
- `20261118003500` — `admin_moderation_warn_ban_mute_v1`
- `20261118003757` — `solyx_moderation_status_rpc_v1`
- `20261118003802` — `solyx_moderation_status_rpc_fix_v1`
- `20261118004005` — `solyx_moderation_enforcement_helper_v1`
- `20261118004413` — `solyx_chat_foundation_friends_dm_v1`
- `20261118004423` — `solyx_chat_realtime_publication_v1`
- `20261118004451` — `solyx_chat_friend_directory_rpc_v1`
- `20261118004649` — `solyx_global_chat_v1`
- `20261118005259` — `solyx_global_chat_profiles_reports_moderation_v1`
- `20261118005530` — `solyx_notifications_center_v1`
- `20261118005624` — `solyx_notifications_readonly_fields_hardening_v1`
- `20261118023916` — `solyx_profiles_update_and_notifications_readonly_fields_v1`
- `20261118024841` — `solyx_user_search_rpc_v1`
- `20261118031434` — `solyx_activity_feed_v1`
- `20261118042528` — `solyx_privacy_center_v14`
- `20261118042912` — `solyx_block_ignore_v15`
- `20261118051147` — `solyx_dm_message_upgrade_v16`
- `20261118061845` — `solyx_group_chats_v17`
- `20261118062154` — `solyx_clan_chat_v18`
- `20261118062433` — `solyx_clan_tab_v19`
- `20261118062443` — `solyx_clan_tab_v19_fix`
- `20261119161524` — `telegram_release_duplicate_guard`
- `20261201015826` — `fix_conversation_member_rls_policy_correlations`
- `20261201015851` — `add_safe_conversation_membership_rls_helper`
- `20261201020805` — `protect_friend_request_participants_on_update`
- `20261201020816` — `restrict_direct_execution_of_public_trigger_functions`
- `20261201020835` — `restrict_anonymous_access_to_user_scoped_rpc_functions`
- `20261226162544` — `fix_ban_enforcement_in_message_guard`
- `20261226162706` — `harden_dm_block_helpers_and_rls_policies`
- `20261226162739` — `secure_service_tables_and_index_foreign_keys`
- `20261226162802` — `restrict_anonymous_clan_search`
- `20261226162818` — `restrict_public_clan_search_to_authenticated_users`
- `20261226162905` — `require_global_scope_for_admin_access`

## Repository history search

The Git commit history currently available for this repository begins with its initialization commits on 27 December 2026. Reviewing the full available commit list and the separate `ci/verify-latest-account` branch did not reveal the 49 historical migration SQL bodies. The CI branch is older than `main` and contains only an earlier subset of the recent migration files. This confirms that the missing sources are not recoverable from the currently available Git history; it does not prove that no external backup exists.

## Required recovery work

- Export the original SQL for each historical migration from the authoritative source or an existing deployment backup.
- Compare each recovered migration against the live database before adding it to this repository.
- Preserve the exact migration version identifiers.
- Do not mark the repository as a reproducible full database baseline until all historical migrations are recovered and a clean-project replay has been tested.
