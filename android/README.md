# TouchingSounds for Android

A small app (a Trusted Web Activity) that opens your TouchingSounds website full screen in
Chrome's engine. It has no code of its own, so a new web release reaches the app without a new APK.
Chrome does the playing: sound with the screen off, media controls and song pictures work as in
Chrome. The phone needs Chrome.

## Build

1. Copy `twa.properties.example` to `twa.properties` (git-ignored); fill in your host and app ID.
2. Make a signing key once and **keep a backup**: without it, updates can't be installed over the
   app. Put `storeFile`, `storePassword`, `keyAlias` and `keyPassword` in
   `~/.android-keys/touchingsounds-key.properties`, or give another path with
   `-PtouchingsoundsKeyProperties=<path>`. Without a key the APK stays unsigned.
3. `gradlew assembleRelease` (needs `JAVA_HOME` and `ANDROID_HOME`, SDK 36). The APK is in
   `app/build/outputs/apk/release/`. Its version comes from `app/version.py`.

## Without an address bar

Android hides the address bar only if the site confirms the app:

1. In the server's `.env`, set `TS_ANDROID_APP_ID` and `TS_ANDROID_CERT` (the key's SHA-256, from
   `keytool -list -v`), then release. The server then serves `/.well-known/assetlinks.json`.
2. Behind Cloudflare Access: Android can't log in, so add a *Bypass* for **exactly** the path
   `/.well-known/assetlinks.json`. It contains only the app's ID and the key's public fingerprint.

Until then the app works, with an address bar.

## Test in the emulator

`gradlew assembleDebug` makes a second app (ID ending in `.dev`) that opens the dev copy with its
fake speakers: `adb reverse tcp:18000 tcp:18000`. To see it without the address bar, start Chrome with
`--disable-digital-asset-link-verification-for-url=http://localhost:18000`.
