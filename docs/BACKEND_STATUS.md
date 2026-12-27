# Backend status

This file records verified backend state; it is not a claim that the client application is complete.

## Supabase project

- Project: SOLYX Core.
- Current database migration history contains 49 entries as of 27 December 2026.
- The latest recorded migration is `20261227114035_harden_public_definer_search_paths`.
- The repository is being brought into alignment incrementally. Nine recent migrations are mirrored; 49 historical migration SQL sources are not yet recovered. See `docs/MIGRATION_HISTORY_GAP.md`. Do not treat this repository as a complete, reproducible database baseline yet.

## Verified controls

- RLS is enabled on the public application tables reviewed in the current security pass.
- Conversation-membership RLS policies were corrected to correlate membership against the requested conversation.
- A dedicated membership helper is used by the relevant policies.
- Friend-request INSERT policy requires the authenticated sender to match `auth.uid()`, a different receiver, and initial status `pending`.
- Friend-request UPDATE protection keeps sender/receiver immutable and restricts pending responses to the recipient.
- Direct execution of trigger-returning functions is restricted.
- Anonymous execution is restricted for user-scoped RPC functions.
- Public SECURITY DEFINER functions and trigger functions reviewed in the current pass use an empty search_path with schema-qualified application objects. A database check found zero public SECURITY DEFINER functions still using search_path=public.\n- Trigger-returning functions are not directly executable by authenticated or anonymous API roles.\n- Group, clan, DM edit/delete, pin, and reaction write RPCs now use SECURITY DEFINER with an empty search_path and explicit caller/member/role checks because their underlying tables intentionally have no direct client write policies.\n- Unique indexes enforce one clan per user, one leader per clan, and one owner per group. DM creation is serialized per canonical user pair; group-member additions and removals are serialized per conversation. When the final group owner leaves an empty group, the group is now disbanded and dependent rows are cascade-deleted.\n- Anonymous API access to public tables is restricted to SELECT on `app_releases`; anonymous INSERT, UPDATE, DELETE and sequence access were revoked.\n- Anonymous execution of public RPC functions is now zero; implicit `PUBLIC EXECUTE` grants on existing public functions were revoked. Authenticated RPC grants remain in place.
- The Telegram publication Edge Function and latest-release metadata Edge Function are deployed.

## Outstanding security work

- Supabase Auth leaked-password protection is disabled and needs to be enabled in project settings. The current connector does not expose that Auth dashboard setting.
- Remaining SECURITY DEFINER functions require individual review. The current linter reports authenticated execution warnings for privileged functions; some are intentionally callable and enforce authorization internally, but every entry needs a caller/authorization review.
- The current performance linter reports no warnings. The security linter currently flags 47 authenticated-callable SECURITY DEFINER functions; each has internal role/ownership checks or is a user-scoped helper, but the warnings remain for review. Four multiple-permissive-policy warnings seen earlier were subsequently cleared by later database changes.
- End-to-end tests from real authenticated and anonymous client sessions have not yet been completed.

## Release readiness

- No published release row or downloadable release artifact is present.\n- Group/clan and DM write RPC definitions have been hardened, but real multi-user end-to-end tests are still required to confirm all flows under authenticated sessions.
- Initial SOLYX Account web client is present; GitHub Actions successfully completed TypeScript typecheck and production build. Live Auth smoke tests and deployment are still outstanding.\n- No desktop launcher installer or release package is present in this repository yet.
- Do not announce a production-ready release until authentication, authorization, packaging, installation, upgrade, and rollback tests pass.
