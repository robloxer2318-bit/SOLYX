# SOLYX security baseline

## Non-negotiable rules

- Never commit secrets, credentials, access tokens, private keys, service-role keys, bot tokens, or production environment files.
- Never put privileged credentials in client-side code.
- Require RLS for user-scoped database tables.
- Validate authorization on the server/database for every privileged action.
- Apply least-privilege grants to tables, views, and RPC functions.
- Avoid broad SECURITY DEFINER functions. Where required, use a fixed empty search_path, fully qualified object names, explicit identity/role checks, and narrowly scoped grants. Use them for RPCs that must perform protected multi-table writes when direct client DML policies are intentionally absent.
- Do not log passwords, tokens, signed URLs, or sensitive personal data.
- Treat user-generated content and external API responses as untrusted input.
- The public `solyx-avatars` bucket is intentionally readable; authenticated uploads, reads of object metadata, updates, and deletes must be restricted to the caller's own UUID folder. Keep the 5 MiB limit and PNG/JPEG/WebP MIME allowlist.
- Global chat reads must apply `solyx_should_hide_global_message(sender_id)` in the SELECT RLS policy, so blocks are enforced by the database rather than only by client-side filtering.
- Existing DMs and shared conversations must serialize sends against block/unblock using the canonical per-user-pair advisory lock. Enforce this in both the BEFORE INSERT trigger and the `chat_messages` INSERT RLS policy; message pin/reaction RPCs must apply the same check.
- Internal functions in the `private` schema should not be directly executable by `authenticated`; expose only narrow API wrappers with an empty `search_path`, explicit role/identity checks in the protected helper, and narrowly scoped grants.

## Review checklist for database changes

- [ ] Is RLS enabled on every user-scoped table?
- [ ] Do SELECT, INSERT, UPDATE, and DELETE policies enforce the intended ownership and role rules?
- [ ] Are auth identity references safely evaluated and correctly correlated to the target row?
- [ ] Are sender/owner/role fields immutable where required?
- [ ] Are SECURITY DEFINER functions necessary, narrowly scoped, and safe against search_path manipulation?
- [ ] Are EXECUTE grants restricted to intended roles?
- [ ] Are anonymous/public access paths intentional and limited to public data?
- [ ] Have positive and negative authorization cases been tested?

## Current known follow-ups

- Review remaining SECURITY DEFINER functions individually; do not blanket-revoke them without understanding callers.
- Keep direct EXECUTE grants on internal `private` helpers revoked; test any public wrapper that delegates to those helpers before changing its security mode.
- Enable and verify leaked-password protection in Supabase Auth settings.
- Perform end-to-end authorization tests from an untrusted client before release.
- Confirm the moderation role hierarchy before granting Administrator roles: `admin_moderation_action` currently checks global SOLYX-admin status but does not impose a separate target-role hierarchy (for example, protecting Founder or Administrator targets from lower-ranked moderators).
- Confirm the intended unpin policy: `solyx_unpin_dm_message` currently allows any member of the conversation to remove a pin; decide whether that is the intended shared-chat behavior or whether pin ownership/moderator checks are required.
- `supabase/tests/admin_authorization_smoke.sql` is the negative test for non-admin access to privileged admin/KeyGuard RPCs. It does not test the unresolved admin-to-admin role hierarchy above.

## Incident response

If a secret is committed or exposed, revoke/rotate it at its provider immediately. Removing it from the latest commit is not sufficient because Git history may retain it. Review logs and affected resources for unauthorized use.
