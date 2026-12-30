# SOLYX

SOLYX is an ecosystem of user-facing services and desktop tools.

> **Project status:** in development. The public website and the first desktop shell are being prepared. Production hosting and live end-to-end verification are still pending.

## SOLYX Desktop for Linux

The repository now includes an Electron desktop shell that opens the local SOLYX web interface in its own application window. It is not a browser shortcut and does not require an external browser.

Linux package targets:
- Arch Linux and compatible distributions: `.pkg.tar.zst` (pacman).
- Debian and Ubuntu: `.deb` (dpkg/apt).

Build locally on a supported Linux build environment:

```bash
npm ci
npm install --no-save --package-lock=false electron@35.7.5 electron-builder@26.0.12
npm run typecheck
npm run desktop:package
```

Artifacts are written to `release/`. The GitHub Actions workflow `Linux desktop packages` builds both package formats and uploads them as a workflow artifact. These artifacts are CI test builds, not yet a signed public release.

## Public website

The root route (`/`) is the public SOLYX information site. It does not require registration or sign-in. It contains project information, feature descriptions, a download center, updates, and community links. Official installers will be linked here after a release is published.

The previous account interface remains available separately under `/account`; it is not part of the public landing page.

## Components

| Component | Purpose | Status |
|---|---|---|
| SOLYX Public Website | Public project information, updates, and downloads | Implemented; production publication pending |
| SOLYX Desktop | Standalone Linux desktop shell | Initial packaging implementation; runtime verification pending |
| SOLYX Account | User accounts, identity, profile, and privacy | Web client implemented; live Auth/E2E verification pending |
| SOLYX Guard | TOTP two-factor authentication and protected sign-in | Web flows implemented; live MFA verification pending |
| SOLYX Workshop | Community catalog, search, ZIP publication, and downloads | Web flows implemented; live upload/download verification pending |
| SOLYX Studio | Creator and project tools | Planned |
| SOLYX Launcher | Desktop entry point, application management, and updates | Not implemented |

The Minecraft launcher functionality is out of scope.

## Release target

The current target date is **7 January 2027**. This is a target, not a guarantee. Features will be marked as released only after they are implemented and verified.

## Development principles

- Keep the status of every feature explicit: planned, in progress, implemented, or verified.
- Prefer secure defaults and least-privilege access.
- Never commit API keys, service-role keys, bot tokens, passwords, private user data, or production secrets.
- Review database access policies and authorization checks whenever backend behavior changes.
- Test packages on real Arch and Debian/Ubuntu systems before public release.

## License

No license has been selected yet. Until one is added, do not assume that the repository grants permission to reuse or redistribute its contents.
