# SOLYX for Android

The Android app is a native Android shell around the existing SOLYX web interface, built with Capacitor. It uses the same web UI and backend as the website; it is not a separate native rewrite.

## CI test APK

1. Open the [Android APK workflow](https://github.com/robloxer2318-bit/SOLYX/actions/workflows/android.yml).
2. Open the latest successful run.
3. Download the `solyx-android-...` artifact and extract the ZIP.
4. Transfer `app-debug.apk` to the Android device.
5. Install it for testing. Android may ask you to allow installation from the file manager used to open the APK; only enable this for a trusted file you intentionally downloaded.

The workflow currently produces a **debug APK** for testing. It is not a Play Store release and is not signed with a production release key. Do not distribute it as a stable public release.

## Build locally

Requirements: Node.js 22, npm, Java 21, Android SDK, and Android platform tools.

```bash
npm ci
npm install --no-save --package-lock=false @capacitor/core@^7 @capacitor/cli@^7 @capacitor/android@^7
npm run typecheck
npm run build
npx cap add android
npx cap sync android
cd android
./gradlew assembleDebug
```

The APK is created at `android/app/build/outputs/apk/debug/app-debug.apk`.

## Release readiness

Before publishing a release, configure a production signing key outside the repository, add secure signing secrets to GitHub Actions, test login and MFA on physical devices, verify deep links and file downloads, and review Android permissions. Never commit signing keys or passwords.
