# SOLYX Account — implemented modules

Current web client modules on `main`:

## Account
- Supabase email/password sign-up and sign-in.
- Email confirmation and password recovery flows.
- Profile display name and avatar upload (PNG/JPEG/WebP, 5 MB cap).
- Server-backed privacy settings for presence, friend requests, direct messages, and profile search.
- Selected-friends presence visibility.

## Guard
- Live session and email-confirmation status.
- TOTP multi-factor authentication enrollment through Supabase Auth.
- QR setup plus manual secret fallback.
- Verification of the first TOTP challenge before the factor is treated as enabled.
- Listing and removal of enrolled TOTP factors.
- Password update from the security panel.

The TOTP workflow requires Supabase Auth MFA/TOTP support to be available for the project. Users should store their authenticator recovery material safely. The application does not collect or transmit the TOTP secret to a SOLYX-owned service; Supabase Auth handles factor enrollment and verification.

## Workshop
- Steam-inspired Workshop hub with separate Overview, My Works, and Upload sections.
- Community catalog with search, category filters, and Popular/New sorting.
- Creator uploads for ZIP projects (up to 100 MiB) and optional PNG/JPEG/WebP covers (up to 5 MiB).
- Private Supabase Storage bucket with signed download links.
- Owner-scoped row and Storage policies; users can remove only their own publications.
- Unique-download counting through an RLS-protected event table and a private trigger.
- Security contract checks in `supabase/tests/workshop_security_contracts.sql`.

The catalog and upload path are implemented against the connected Supabase project. Ratings, comments, subscriptions/favorites, creator moderation queues, and realtime catalog updates are not implemented yet.

## Not included in this web build
- Native desktop launcher or auto-updater.
- Full Guard device/session management, recovery-code management, or passkeys.
- Workshop plugin marketplace, creator uploads, or cloud project storage.
- CAPTCHA provider widget integration. Supabase currently requires a CAPTCHA token for protected Auth requests; the provider site key and matching Supabase Auth configuration must be supplied before sign-up can be considered production-ready.
- Production hosting/domain configuration and end-to-end browser tests against a production deployment.

Do not mark the product as generally released based only on the web CI build. The CI validates dependency installation, TypeScript, and Vite production compilation; it does not prove that external Supabase settings, email delivery, CAPTCHA, storage policies, or production hosting are configured correctly.
