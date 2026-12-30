# SOLYX

SOLYX is an ecosystem of user-facing services and desktop tools.

> **Project status:** in development. The public website is implemented and its latest CI build passed. Production hosting and live end-to-end verification are still pending.

## Public website

The root route (`/`) is the public SOLYX information site. It does not require registration or sign-in. It contains project information, feature descriptions, a download center, updates, and community links. Official installers will be linked here after a release is published.

The previous account interface remains available separately under `/account`; it is not part of the public landing page.

## Components

| Component | Purpose | Status |
|---|---|---|
| SOLYX Public Website | Public project information, updates, and downloads | Implemented; production publication pending |
| SOLYX Account | User accounts, identity, profile, and privacy | Web client implemented; live Auth/E2E verification pending |
| SOLYX Guard | TOTP two-factor authentication and protected sign-in | Web flows implemented; live MFA verification pending |
| SOLYX Workshop | Community catalog, search, ZIP publication, and downloads | Web flows implemented; live upload/download verification pending |
| SOLYX Studio | Creator and project tools | Planned; not part of the first verified release |
| SOLYX Launcher | Desktop entry point, application management, and updates | Not implemented; no installer is available |

The Minecraft launcher functionality is out of scope.

## Release target

The current target date is **7 January 2027**. This is a target, not a guarantee. Features will be marked as released only after they are implemented and verified.

## Current implementation

- Public SOLYX website with responsive layout, project overview, download placeholder, updates, and community section.
- SOLYX Account browser client: email registration, sign-in, password recovery, profile editing, avatar upload, and privacy settings.
- Supabase Edge Function sources are tracked under `supabase/functions/`.
- Recent database hardening migrations are tracked under `supabase/migrations/`.
- GitHub Actions CI runs dependency audit, TypeScript typechecking, and a production Vite build.
- Database security contract checks are tracked under `supabase/tests/`.

The Account client still needs project environment configuration and live end-to-end testing. It is not yet a production release. The public website build is verified by CI, but a live production URL has not yet been confirmed.

## Repository layout

```text
.
├── .github/workflows/ci.yml
├── docs/
├── public/
│   └── favicon.svg
├── src/
├── supabase/
│   ├── functions/
│   ├── migrations/
│   └── tests/
├── index.html
├── package.json
└── vite.config.ts
```

## Development principles

- Keep the status of every feature explicit: planned, in progress, implemented, or verified.
- Prefer secure defaults and least-privilege access.
- Never commit API keys, service-role keys, bot tokens, passwords, private user data, or production secrets.
- Review database access policies and authorization checks whenever backend behavior changes.
- Document setup and verification steps before calling a component ready.

## Contributions

The repository is currently maintained as the project workspace. Contribution guidelines and licensing will be added when those decisions are finalized.

## License

No license has been selected yet. Until one is added, do not assume that the repository grants permission to reuse or redistribute its contents.
