# SOLYX architecture

## High-level model

SOLYX is intended to use a client application connected to a hosted backend.

- **Client applications:** user interface, session handling, and user-initiated workflows.
- **Supabase Auth:** identity and session management.
- **Postgres:** application data, protected by Row Level Security (RLS).
- **Edge Functions:** narrowly scoped server-side operations that require trusted credentials or external API calls.
- **External services:** integrations such as Telegram, accessed only from server-side code.

This document describes the intended boundaries. It does not claim that all clients or services have been implemented.

## Security boundaries

1. A client is untrusted. Never embed a service-role key, bot token, or other privileged secret in a desktop or web bundle.
2. Use the public/anonymous Supabase key only with RLS enabled and correctly configured.
3. Enforce ownership and role checks in the database or trusted server-side code, not only in the UI.
4. Keep SECURITY DEFINER functions narrowly scoped, qualify database objects, and set a safe search_path.
5. Restrict function execution grants to the roles that actually need them.
6. Treat external webhook and publication endpoints as privileged interfaces; authenticate requests and validate their payloads.
7. Do not expose private user data through public discovery or release endpoints.

## Current backend notes

The existing Supabase project contains account and social-feature backend work, including conversation membership, friend requests, clan-related functions, and release/Telegram Edge Functions.

The backend has received several RLS and function-permission hardening changes. A full review of all privileged functions and all remaining linter warnings is still required.

## Release metadata

The latest-release endpoint is intended to return published release metadata and a short-lived signed download URL. A release must not be advertised as available until a real artifact has been uploaded, its metadata has been published, and the download has been verified.

## Configuration

Document required environment variable names and safe local setup instructions when the client stack is selected. Store actual secret values only in the relevant provider's secret manager or local untracked environment files.
