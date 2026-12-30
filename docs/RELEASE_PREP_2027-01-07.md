# SOLYX — release preparation plan

**Target date:** 7 January 2027  
**Status:** preparation in progress; this is a target, not a guarantee.

## Release principle

Publish only features that have passed their relevant checks. Do not advertise a downloadable desktop installer until a real artifact exists and clean installation has been tested. The public website at `/` remains an information and download page and must not require visitor sign-in. The account application remains separate at `/account`.

## Current baseline

- [x] Public information website with responsive layout.
- [x] Public root route separated from the account portal.
- [x] Account web client: email auth, profile, avatar, and privacy settings.
- [x] Guard web flows: TOTP enrollment, verification, and MFA sign-in gate.
- [x] Workshop web flows: catalog, search, filters, ZIP publication, and signed downloads.
- [x] CI for dependency installation, dependency audit, TypeScript, and production build.
- [ ] Verify the current website changes pass CI.
- [ ] Confirm the live Supabase Auth configuration, redirect URLs, and email delivery.
- [ ] Complete browser-based Account and Guard smoke tests with a test account.
- [ ] Complete Workshop upload, catalog, download, and deletion smoke tests.
- [ ] Review remaining high-priority security findings and document unresolved warnings.
- [ ] Confirm the release scope and decide whether the first public release is a web beta.
- [ ] Publish release notes with explicit limitations.

## Day-by-day focus

| Date | Focus | Exit condition |
|---|---|---|
| 30 Dec | Public website accuracy and component status | Website describes only existing features and clearly marks unfinished work |
| 31 Dec | Navigation, responsive layout, accessibility, metadata | No broken internal links; mobile layout and keyboard navigation reviewed |
| 1 Jan | Account and Guard verification | Registration/sign-in/recovery and MFA scenarios pass with a test account |
| 2 Jan | Workshop verification | Upload, listing, signed download, and owner deletion scenarios pass |
| 3 Jan | Backend and security review | Critical release blockers fixed or explicitly excluded |
| 4 Jan | Release scope and documentation | Supported features, limitations, and setup steps are documented |
| 5 Jan | Build and artifact preparation | Reproducible build; artifact only if it exists and is installable |
| 6 Jan | Release smoke test | Clean-user test, links, metadata, and rollback notes checked |
| 7 Jan | Target publication | Publish only the verified web beta/release scope |

## Explicit exclusions unless completed and verified

- Native desktop Launcher and auto-updater.
- A downloadable installer or desktop package.
- Full production readiness of Supabase-backed features before live tests pass.
- Claims that the whole ecosystem is complete while Studio or Launcher remains unfinished.

## Release decision

If the desktop Launcher and installer are still unavailable, do not label them as released. The public website and verified web components may be published as an initial web release, with Launcher and Studio shown as planned.
