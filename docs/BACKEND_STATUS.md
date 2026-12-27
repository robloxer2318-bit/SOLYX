# Backend status

This file records verified backend state; it is not a claim that the client application is complete.

## Supabase project

- Project: SOLYX Core.
- Current database migration history contains 66 entries as of 27 December 2026.
- The latest recorded migration is `20261227154820_enforce_global_chat_block_visibility`.
- The repository is being brought into alignment incrementally. Seventeen recent migrations are mirrored; 49 historical migration SQL sources are not yet recovered. See `docs/MIGRATION_HISTORY_GAP.md`. Do not treat this repository as a complete, reproducible database baseline yet.

## Verified controls

- RLS is enabled on the public application tables reviewed in the current security pass.
- Conversation-membership RLS policies were corrected to correlate membership against the requested conversation.
- A dedicated membership helper is used by the relevant policies.
- Friend-request INSERT policy requires the authenticated sender to match `auth.uid()`, a different receiver, and initial status `pending`.
- Friend-request UPDATE protection keeps sender/receiver immutable and restricts pending responses to the recipient.
- Direct execution of trigger-returning functions is restricted.
- Anonymous execution is restricted for user-scoped RPC functions.
- Public SECURITY DEFINER functions and trigger functions reviewed in the current pass use an empty search_path with schema-qualified application objects. A database check found zero public SECURITY DEFINER functions still using search_path=public.
- Trigger-returning functions are not directly executable by authenticated or anonymous API roles.
- Group, clan, DM edit/delete, pin, and reaction write RPCs use SECURITY DEFINER with an empty search_path and explicit caller/member/role checks because their underlying tables intentionally have no direct client write policies.
- Group member addition, name changes, and avatar changes share the same transaction advisory lock as owner transfer/removal, so role checks occur after concurrent ownership changes are serialized.
- Block/unblock, friend-request insertion/response, direct-message creation, group creation, and group invitations now share one canonical per-user-pair advisory lock. Block operations also lock existing friend-request rows before taking the pair lock, matching the row-lock order of friend-request UPDATE triggers and avoiding a row/advisory-lock inversion.
- Clan role changes, join-request reviews, and member departures lock the clan row before checking member/leader permissions, serializing those checks with leadership transfers and role changes. A focused review found that `solyx_clan_leave` was the exception; migration `20261227152217_serialize_clan_member_leave` now applies the same clan-row lock before reading the member role. A review of message pins found that `solyx_pin_dm_message` accepted soft-deleted messages; migration `20261227152507_reject_pinning_deleted_messages` now rejects them and locks the message row before inserting a pin. The two privacy-settings RPCs are invoker functions with authenticated-only grants; their `search_path` was also changed from `public` to empty in migration `20261227152604_harden_privacy_rpc_search_paths`.
- Unique indexes enforce one clan per user, one leader per clan, and one owner per group. DM creation is serialized per canonical user pair; group-member additions and removals are serialized per conversation. When the final group owner leaves an empty group, the group is now disbanded and dependent rows are cascade-deleted.
- Anonymous API access to public tables is restricted to SELECT on `app_releases`; anonymous INSERT, UPDATE, DELETE and sequence access were revoked.
- Anonymous execution of public RPC functions is now zero; implicit `PUBLIC EXECUTE` grants on existing public functions were revoked. Authenticated RPC grants remain in place.
- The internal tables `service_events`, `services`, and `telegram_release_publications` have RLS enabled, no policies, and ACLs limited to `postgres` and `service_role`. The current advisor's three `rls_enabled_no_policy` findings are INFO-level notices for these intentionally non-client tables, not evidence of public API access.
- Source review of 14 privileged account/admin/KeyGuard functions confirmed explicit Founder or SOLYX-admin authorization checks, or an admin-only result filter, in the reviewed definitions. A further focused review of 12 public SECURITY DEFINER functions covered admin moderation/report/audit/user listings, friend-request eligibility, presence visibility, clan search, current-clan/access status, user search, and conversation membership. Admin-only functions delegate to `public.is_solyx_admin()` → `account.has_admin_access()` → `private.has_admin_access()`, whose predicate checks `auth.uid()` against non-revoked global `founder`/`administrator` roles with no product scope. The helper functions have explicit ACLs for `authenticated` and `postgres`, no `anon`/`PUBLIC` execute, and empty `search_path`. User-facing lookup functions inspected constrain results by `auth.uid()`, privacy settings, block relationships, or membership as applicable. This remains a focused source review, not a complete audit of every privileged function.
- The Telegram publication Edge Function and latest-release metadata Edge Function are deployed.

## Outstanding security work

- Supabase Auth leaked-password protection is disabled and needs to be enabled in project settings. The current connector does not expose that Auth dashboard setting.
- Remaining SECURITY DEFINER functions require individual review. The current linter reports authenticated execution warnings for privileged functions; some are intentionally callable and enforce authorization internally, but every entry needs a caller/authorization review.
- The current performance linter reports no warnings. The security linter currently flags 47 authenticated-callable SECURITY DEFINER functions. Initial screening found identity or role-check references in the reviewed definitions, but this does not replace individual authorization review; keep all 47 warnings open until that review is complete. The earlier multiple-permissive-policy warnings were cleared by later database changes.
- A fresh catalog/ACL screen on 27 December 2026 found 58 public SECURITY DEFINER functions: all 58 have explicit ACLs and an empty `search_path` setting; zero are executable by `anon`; 46 are executable by `authenticated`; and zero authenticated-callable non-trigger functions lacked the simple source markers `auth.uid()`, `is_solyx_admin()`, or `founder`. The advisor's 47 warnings and this public-schema count have different query scopes and are not assumed to be a one-to-one match. This is a screening result only: those markers do not prove that each authorization path is correct, and the linter warnings remain open pending per-function review.
- The SQL security-contract script passed after the clan-leave, deleted-message pin/reaction, privacy RPC search-path, Storage, pair-lock, and global-chat visibility fixes. It covers anonymous privilege boundaries, unauthenticated mutation-RPC rejection, clan-row lock ordering, deleted-message pin/reaction guards, empty search_path assertions for privacy RPCs, avatar bucket size/MIME/per-user-folder policies, pair-lock ordering for block/unblock, DMs, friend requests, and group invitations, plus the block-aware global-chat SELECT policy.
- Additional unauthenticated checks for the friend-list and privacy-settings RPCs passed; no rows were returned and no privacy records were created.
- The latest advisor run reports zero critical issues and zero performance warnings. Forty-seven authenticated-callable SECURITY DEFINER warnings remain open for individual review. Three additional INFO-level `rls_enabled_no_policy` notices correspond to the internal tables documented above.
- A transactional Account smoke test now simulates the `authenticated` database role using an existing Auth user and verifies privacy reads, friend-list reads, profile upsert, and selected-presence privacy updates. It passed and the outer transaction rolled back; post-test counts confirmed zero profile, privacy-settings, and selected-presence rows were left behind. This does not substitute for an HTTP Auth/browser end-to-end test.
- Global chat SELECT policy previously returned every authenticated message despite an existing `solyx_should_hide_global_message` helper. Migration `20261227154820_enforce_global_chat_block_visibility` now applies the helper in RLS, so a user's blocked accounts' messages are filtered at the database layer for direct reads and Realtime subscriptions.
- A concurrency-focused review found block/request/DM/group-invite checks could race across separate transactions. Migration `20261227153747_serialize_user_pair_interactions` applies one canonical pair lock across those paths; the SQL contract asserts lock ordering and confirms the friend-request guard remains trigger-only. A later message-state review also found that reactions did not reject soft-deleted messages; migration `20261227154138_reject_reactions_on_deleted_messages` now applies the same row-lock and `deleted_at IS NULL` guard as message pinning.
- `supabase/tests/user_pair_interaction_smoke.sql` also passed against the live database. It exercised unblock, block, DM creation, friend-request trigger, group creation, and group-member addition using an existing Auth user and a nonexistent target; expected FK/authorization rejections were observed, and the outer transaction rolled back.
- `supabase/tests/dm_message_deleted_state_smoke.sql` passed against the live database. It created a temporary group/message as an authenticated user, toggled a reaction on and off, pinned the active message, soft-deleted it as the database owner, and verified new reaction/pin operations were rejected. Everything was rolled back.
- Network-failure handling was added to Account session restoration, profile/settings loading, profile saves, avatar upload/cleanup, privacy saves, password changes, and sign-out. The latest client source passed CI run #101 (typecheck and production build).

## Release readiness

- No published release row or downloadable release artifact is present.
- Group/clan and DM write RPC definitions have been hardened, but real multi-user end-to-end tests are still required to confirm all flows under authenticated sessions.
- Initial SOLYX Account web client is present. GitHub Actions run #123 passed `npm install`, TypeScript typecheck, production build, and build-artifact upload while capturing the lockfile. The current workflow has since switched to `npm ci`; its passing run is tracked separately after the lockfile-backed workflow change. Earlier run #121 also passed for the latest database migration/test and documentation updates. The CI workflow checks the actual commit, supports manual dispatch, and uploads the `dist/` build artifact.
- `package-lock.json` is now committed. CI uses `npm ci` against that lockfile; a main-only workflow refreshes it when `package.json` changes using `npm install --package-lock-only --ignore-scripts`.
- Live Auth smoke tests and deployment are still outstanding.
- No desktop launcher installer or release package is present in this repository yet.
- Do not announce a production-ready release until authentication, authorization, packaging, installation, upgrade, and rollback tests pass.
