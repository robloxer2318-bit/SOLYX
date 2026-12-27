# SOLYX

SOLYX is an ecosystem of user-facing services and desktop tools.

> **Project status:** in development. The Account web client is implemented as an initial version; production deployment and live end-to-end verification are still pending.

## Components

| Component | Purpose | Status |
|---|---|---|
| SOLYX Account | User accounts, identity, and profile | Initial web client implemented; live verification pending |
| SOLYX Guard | Security and account protection | Planned |
| SOLYX Workshop | User-facing tools and extensions | Planned |
| SOLYX Studio | Creator and project tools | Planned |
| SOLYX Launcher | Desktop entry point and application management | Planned |

The Minecraft launcher functionality is out of scope.

## Release target

The current target date is **7 January 2027**. This is a target, not a guarantee. Features will be marked as released only after they are implemented and verified.

## Current implementation

- SOLYX Account browser client: email registration, sign-in, password recovery, profile editing, avatar upload, and privacy settings.
- Supabase Edge Function sources are tracked under `supabase/functions/`.
- Recent database hardening migrations are tracked under `supabase/migrations/`.
- GitHub Actions CI runs TypeScript typechecking and a production Vite build.
- Database security contract checks are tracked under `supabase/tests/`.

The Account client still needs project environment configuration and live end-to-end testing. It is not yet a production release.

## Repository layout

```text
.
├── .github/workflows/ci.yml
├── docs/
│   ├── ACCOUNT_CLIENT.md
│   ├── ARCHITECTURE.md
│   ├── BACKEND_STATUS.md
│   ├── MIGRATION_HISTORY_GAP.md
│   ├── ROADMAP.md
│   └── SECURITY.md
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
