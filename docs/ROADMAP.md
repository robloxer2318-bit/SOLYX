# SOLYX roadmap

This roadmap separates confirmed backend work from work that remains planned. A checklist item must not be marked complete merely because its design exists.

## Current baseline

- [x] GitHub repository initialized.
- [x] Supabase project exists and core account-related backend work has begun.
- [x] Conversation membership RLS correlation fixes deployed.
- [x] Friend-request participant/update protections deployed.
- [x] Group ownership and membership mutation operations serialized against concurrent role changes.
- [x] Anonymous execution restricted for user-scoped RPC functions.
- [x] Telegram publication Edge Function deployed with duplicate protection and explicit stale-reservation recovery.
- [x] Latest-release metadata Edge Function deployed.
- [x] Initial SOLYX Account browser client (email auth, password recovery, profile editing, avatar upload, and privacy settings including selected-friend presence).
- [ ] Desktop launcher implementation and packaging.
- [ ] Published release record and downloadable release artifact.
- [ ] End-to-end authentication and account flows tested against the live Supabase project.
- [ ] Release smoke test and rollback procedure.
- [x] GitHub Actions CI for Account TypeScript typecheck and production build.

## Phase 1 — establish a verifiable foundation

- [ ] Decide and document the supported desktop platform(s).
- [ ] Choose the frontend and desktop application stack.
- [ ] Add reproducible local development instructions.
- [ ] Add automated formatting, linting, and tests.
- [ ] Define environment-variable names using placeholders only; never commit secret values.

## Phase 2 — SOLYX Account

- [x] Implement registration, sign-in, sign-out, and session persistence in the client.
- [x] Implement profile viewing, editing, and avatar upload.
- [x] Implement privacy settings, including selected-friend presence allowlists.
- [ ] Verify authorization boundaries against the deployed Supabase policies.
- [ ] Test account recovery and error handling.

## Phase 3 — Guard and supporting services

- [ ] Define the user-facing security features and threat model.
- [ ] Audit privileged database functions and administrative actions.
- [ ] Configure leaked-password protection in the Supabase project settings.
- [ ] Add abuse controls, audit logging, and operational documentation.

## Phase 4 — Workshop, Studio, and Launcher

- [ ] Define the first small, shippable feature for each component.
- [ ] Implement and test each component independently.
- [ ] Add update integrity checks and safe failure behavior to the launcher.
- [ ] Verify compatibility claims on actual supported systems.

## Phase 5 — release

- [ ] Create a versioned release build.
- [ ] Publish verified release metadata and artifact.
- [ ] Test clean installation, upgrade, and rollback.
- [ ] Publish release notes and known limitations.

**Target date:** 7 January 2027. The target should be revised if security, testing, or packaging gates are not met.
