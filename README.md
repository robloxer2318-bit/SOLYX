# SOLYX

SOLYX is a planned ecosystem of user-facing services and desktop tools.

> **Project status:** in development. This repository is being initialized; a working public client and release package are not yet present.

## Planned components

| Component | Purpose | Current status |
|---|---|---|
| SOLYX Account | User accounts and identity | Backend development |
| SOLYX Guard | Security and account protection | Planned |
| SOLYX Workshop | User-facing tools and extensions | Planned |
| SOLYX Studio | Creator and project tools | Planned |
| SOLYX Launcher | Desktop entry point and application management | Planned |

The Minecraft launcher functionality is out of scope.

## Release target

The current target date is **7 January 2027**. This is a target, not a guarantee. Features will be marked as released only after they are implemented and verified.

## Current implementation\n\n- SOLYX Account: initial browser client with email registration, sign-in, password recovery, and profile editing.\n- Supabase Edge Function sources are tracked under `supabase/functions/`.\n- Database hardening migrations from the current work are tracked under `supabase/migrations/`.\n- CI checks TypeScript and creates a production web build.\n\nThe account client still needs project environment configuration and live end-to-end testing. It is not yet a production release.\n\n## Repository layout

```text
.
├── README.md
├── docs/
│   ├── ACCOUNT_CLIENT.md\n│   ├── ARCHITECTURE.md
│   ├── ROADMAP.md
│   └── SECURITY.md
├── supabase/\n│   └── migrations/\n├── supabase/tests/\n│   └── security_contracts.sql\n└── .gitignore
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
