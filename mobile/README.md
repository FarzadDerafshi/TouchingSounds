# TouchingSounds for Android

The native app (Flutter). It does what the web app does, through the same server; *This tablet* or
*This phone* plays the radio on the device itself. Android 8 or newer.

## Build

Needs Flutter and the Android SDK (36).

1. Copy `app.properties.example` to `app.properties` (git-ignored); fill in your server and app ID.
2. Make a signing key once and **keep a backup**: without it, updates can't be installed over the app.
   Put `storeFile`, `storePassword`, `keyAlias` and `keyPassword` in
   `~/.android-keys/touchingsounds-key.properties`.
3. `powershell -ExecutionPolicy Bypass -File mobile\build.ps1` tests, builds and checks
   `build/TouchingSounds-<version>.apk`. The version comes from `app/version.py`.

## Try it in the emulator

Start the dev copy with its fake speakers (`docker-compose.dev.yml`), then
`adb reverse tcp:18000 tcp:18000` and `flutter run`. This installs as a second app, *TS dev*.

## Where things are

| File in `lib/` | What |
| --- | --- |
| `store.dart` | all state and logic; the screens only show it |
| `radio.dart` | playing on the device, reconnecting, lock screen and car |
| `api.dart`, `login.dart` | the server, and signing in when it's behind Cloudflare Access |
| `player.dart`, `library.dart`, `sheets.dart`, `cover.dart` | the screens |
| `wizard*.dart` | speakers: add, settings, remove |

`test/screens_test.dart` opens every screen on five sizes, with normal and large text.
