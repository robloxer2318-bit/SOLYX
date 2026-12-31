# SOLYX

SOLYX is an ecosystem of user-facing services and desktop tools.

> **Project status:** in development. CI artifacts are test builds, not signed stable releases.

## Desktop packages

### Windows 10 / 11 (x64)

The Windows workflow builds an NSIS installer. Open [Windows desktop packages](https://github.com/robloxer2318-bit/SOLYX/actions/workflows/windows-desktop.yml), select the latest successful run, and download the `solyx-windows-...` artifact. Extract its ZIP archive first. Run the setup executable and follow the installer wizard.

**Windows 7 is not supported** by this Electron 35 build. Use Windows 10 or 11 x64.

### Arch Linux / FurrOS

Download the `.pacman` file from the [Linux desktop packages workflow](https://github.com/robloxer2318-bit/SOLYX/actions/workflows/linux-desktop.yml), extract the artifact ZIP, then run:

```bash
sudo pacman -U ./SOLYX-0.1.0-x64.pacman
```

### Debian / Ubuntu

Download and extract the Linux workflow artifact, then run:

```bash
sudo apt install ./SOLYX-0.1.0-x64.deb
```

### Android

The Android workflow builds a debug APK using Capacitor. Open the [Android APK workflow](https://github.com/robloxer2318-bit/SOLYX/actions/workflows/android.yml), download the latest successful `solyx-android-...` artifact, and extract `app-debug.apk`. This is a test build, not a Play Store release. See [Android installation and build instructions](docs/ANDROID.md).

## Public website

The root route (`/`) is the public SOLYX information site. It does not require registration or sign-in. It contains project information, feature descriptions, a download center, updates, and installation instructions. The previous account interface remains available separately under `/account`.

## Components

| Component | Purpose | Status |
|---|---|---|
| SOLYX Public Website | Public project information, updates, downloads, and installation guide | Implemented; production publication pending |
| SOLYX Desktop | Standalone Electron desktop shell | Initial Windows/Linux packaging; runtime verification pending |
| SOLYX Account | User accounts, identity, profile, and privacy | Web client implemented; live Auth/E2E verification pending |
| SOLYX Guard | TOTP two-factor authentication and protected sign-in | Web flows implemented; live MFA verification pending |
| SOLYX Workshop | Community catalog, search, ZIP publication, and downloads | Web flows implemented; live upload/download verification pending |
| SOLYX Studio | Creator and project tools | Planned |
| SOLYX Launcher | Desktop entry point, application management, and updates | Not implemented |

The Minecraft launcher functionality is out of scope.

## Development principles

- Keep the status of every feature explicit: planned, in progress, implemented, or verified.
- Prefer secure defaults and least-privilege access.
- Never commit API keys, service-role keys, bot tokens, passwords, private user data, or production secrets.
- Review database access policies and authorization checks whenever backend behavior changes.
- Test packages on real Windows, Arch, and Debian/Ubuntu systems before public release.

## License

No license has been selected yet. Until one is added, do not assume that the repository grants permission to reuse or redistribute its contents.
