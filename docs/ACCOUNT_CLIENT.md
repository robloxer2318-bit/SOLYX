# SOLYX Account client

The repository now includes a first web client for SOLYX Account.

## Implemented in this client

- Email/password registration.
- Email/password sign-in.
- Password reset email flow.
- Password update after the recovery link is opened.
- Session persistence and sign-out.
- Network-failure handling for session restoration, profile/settings loading, profile saves, avatar uploads (including best-effort cleanup), privacy saves, password changes, and sign-out; operations always release the busy state after failures.
- Initial profile creation and display-name editing through `public.solyx_profiles`.
- Avatar upload to the public `solyx-avatars` bucket, restricted to the signed-in user's storage folder.
- Privacy settings for presence, friend requests, direct messages, search visibility, and selected-friend presence allowlists.
- Russian-language responsive interface.

This is an initial account client, not the complete SOLYX ecosystem or desktop launcher.

## Local setup

1. Install Node.js 22 or a compatible supported Node.js release.
2. Copy `.env.example` to `.env.local`.
3. Set `VITE_SUPABASE_URL` to the SOLYX Core project URL.
4. Set `VITE_SUPABASE_ANON_KEY` to the project's public/publishable key.
5. Install dependencies with `npm install`.
6. Run `npm run dev`.
7. Run `npm run typecheck` and `npm run build` before publishing.

Never use a Supabase service-role key in any variable prefixed with `VITE_`. Vite variables are bundled into browser code.

## Supabase configuration

- Enable Email authentication.
- Configure the site's allowed redirect URLs for the local development origin and the eventual production domain.
- Keep Row Level Security enabled.
- The client uses `public.solyx_profiles`; its policies must continue to restrict INSERT and UPDATE to the current user.
- Email confirmation behavior depends on the project's Auth settings.

## Current limitations

- No production domain is configured.
- No OAuth providers are configured in this client.
- Account deletion, MFA enrollment, and device/session management are not implemented.
- CI verifies dependency installation, TypeScript, and the production browser build. Live Auth flow still needs a real authenticated project smoke test before the client is called production-ready.
