# Supabase Edge Functions

The function sources in this directory were copied from the active Supabase deployment on 27 December 2026.

## Functions

- `solyx-latest-release` — public read-only release metadata endpoint. It returns a short-lived signed download URL only for a published release.
- `solyx-telegram-publish` — privileged Telegram publication endpoint. It authenticates with the `x-publish-key` header and uses server-side secrets.

## Required secrets

Configure secrets in the Supabase project secret manager. Never commit values:

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY` or the supported `SUPABASE_SECRET_KEYS` value
- `SOLYX_TELEGRAM_BOT_TOKEN`
- `SOLYX_TELEGRAM_PUBLISH_KEY`

## Deployment

Deploy only after reviewing the diff and confirming the required secrets exist. The Telegram function has `verify_jwt = false` because it uses its own publish-key authentication; do not remove that application-level check. The latest-release function is intentionally public and must continue to return only published metadata and a short-lived signed URL.

## Recovery warning

If Telegram publication returns an ambiguous network error, do not immediately retry. Check the channel first. Only use the stale-reservation recovery flag after confirming the version was not posted.
