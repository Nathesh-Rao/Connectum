# Release build for Play

Measured on 27 Nov 2026 (arm64, `flutter build ... --release`). Default repo builds are unchanged: no obfuscation is enabled in the repo, it is only a command-line option below.

## What the Gradle setup does today
- `android/app/build.gradle.kts` has no `minifyEnabled`, `shrinkResources`, `ndk.abiFilters` or `proguard-rules.pro`. R8 and resource shrinking still run: Flutter's Gradle plugin turns them on for release (a `mapping.txt` is written to `build/app/outputs/mapping/release/`). No keep rules of our own exist.
- There is no ABI filter. Several plugins ship their own `.so` for armeabi-v7a, arm64-v8a and x86_64 (pdfium, ML Kit barhopper, webcrypto, quickjs), so a plain `flutter build apk` carries all three. Play serves each device only its own ABI from an app bundle, so ship the bundle, not the APK, and do not add `abiFilters` for it.
- Tree-shaking of icon fonts is on by default; nothing to do.

## Steps
1. `tool/release_prepare.sh`: runs `flutter pub get`, then `dart run pdfrx:remove_wasm_modules`. This comments out the `- assets/` line in pdfrx's own `pubspec.yaml` **in the pub cache** (`~/.pub-cache/hosted/pub.dev/pdfrx-<version>/pubspec.yaml`), so the web-only `pdfium.wasm`, `pdfium_worker.js` and `pdfium_client.js` are not bundled (about 2.0 MB less in the APK/AAB, about 4 MB raw). The app never uses them on Android or iOS. The cache is shared by every project on the machine.
2. `flutter clean`. Needed once after step 1 (and after undoing it): Flutter keeps old assets in `build/app/intermediates`, so without a clean the WASM files stay in the build. A clean also drops stale native libraries left by earlier builds (about 9 MB of old `libsqlite3.so` and non-arm64 `libwebcrypto.so` were in a build before the first clean). Always build a release from a clean tree.
3. Build:

```
flutter build appbundle --release \
  --obfuscate --split-debug-info=build/symbols/<version> \
  --dart-define=BASE_URL=https://connectum.app --dart-define=WS_URL=wss://connectum.app/ws
```

`<version>` is the `versionName+versionCode` of the build (for example `1.4.0+37`). Never `flutter install` or `flutter run --release` onto the dev phone (see CLAUDE.md, Release signing).

Without `--obfuscate`/`--split-debug-info` the same command still works; the app is 2.2 MB bigger (libapp.so 14.8 MB against 12.6 MB) and stack traces show real names.

4. Undo the cache edit when the release is done: `tool/release_prepare.sh --revert` (or `dart pub cache repair`), then `flutter clean` once before the next debug build.

## The symbols folder and Crashlytics
`build/symbols/<version>/` holds `app.android-arm64.symbols`, `app.android-arm.symbols`, `app.android-x64.symbols`. Without them an obfuscated Dart crash in Crashlytics is unreadable.
- Upload after every release build, with the Firebase CLI (logged in as a project member): `firebase crashlytics:symbols:upload --app=<FIREBASE_ANDROID_APP_ID> build/symbols/<version>`. The app id is `mobilesdk_app_id` in `android/app/google-services.json`.
- Keep the folder (per version, outside git: `build/` and `app.*.symbols` are git-ignored) for as long as that version can be installed. A copy next to the uploaded AAB is enough.
- R8's `mapping.txt` (Java/Kotlin names) is uploaded by the Crashlytics Gradle plugin that the app already applies; nothing to do.

## Things obfuscation changes in our code (read before turning it on)
- `error.runtimeType` is logged in many `AppLog`/`debugPrint` lines and in `sanitizeError` (`lib/core/crash/expected_errors.dart`): with `--obfuscate` the type shows as a short mangled name. Crash types in Crashlytics are still grouped by stack, but the type text is not readable.
- `LogRedaction` (`lib/core/log/log_redaction.dart`) compares `v.runtimeType.toString() == 'FormData'`; obfuscated, a file upload is shown as `<mangled>` instead of `<file upload N bytes, name masked>`. Nothing leaks, the label is just less specific. Fix before enabling obfuscation for releases: test with `is FormData`.
- No other logic reads type names.

## Size numbers (arm64)
See the report in the task that added this file; in short: the Play download for an arm64 phone is about 22-23 MB (compressed arm64 split of the bundle), the installed APK for arm64 about 45 MB.
