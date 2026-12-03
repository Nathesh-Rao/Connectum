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

The two defines are optional: `BASE_URL` and `WS_URL` default to these production values, so an Xcode archive (TestFlight), which passes no dart-defines, is production. Local dev builds must pass their own (`http://10.0.2.113`, `ws://10.0.2.113/ws`). A release build with an http/ws URL refuses to start and logs an error (`AppLog` tag `config`). The Logs screen shows the server host once at startup.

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

## Google Maps keys

Location fields use Google for maps, place search and address lookup. The keys are never in git. Without them every build still works, the map areas say "Map unavailable (missing key)" and search and addresses use the phone's geocoder. The same key serves the SDK and the REST calls; the app reads it from the native config, so no dart-define is needed (also in an Xcode archive).

| Platform | Where to put it | Template | How it reaches the app |
| --- | --- | --- | --- |
| Android | `MAPS_API_KEY=...` in `android/local.properties` (or a Gradle property or environment variable of that name) | `android/maps.properties.example` | `build.gradle.kts` > manifest placeholder > `com.google.android.geo.API_KEY` |
| iOS | `GOOGLE_MAPS_API_KEY=...` in `ios/Flutter/Maps.xcconfig` | `ios/Flutter/Maps.xcconfig.example` | `Debug.xcconfig` / `Release.xcconfig` > `Info.plist` `GoogleMapsApiKey` > `AppDelegate` (`GMSServices.provideAPIKey`) |

A CI or archive machine needs its own copy of both. The App Clip uses `Clip.xcconfig`, links no pods and gets no key.

### Google Cloud setup (manual)

1. In the Google Cloud console pick (or create) the project and link a billing account.
2. Enable **Maps SDK for Android**, **Maps SDK for iOS**, **Places API (New)** (not the legacy "Places API") and **Geocoding API**. The Routes API is not used; do not enable it.
3. Create an Android key. Application restriction: Android apps, package `com.agile.connectum`, with the SHA-1 of the debug keystore, of the upload key and of the Play app signing key (Play Console > App integrity). API restriction: Maps SDK for Android, Places API (New), Geocoding API.
4. Create an iOS key. Application restriction: iOS apps, bundle id `com.agile.connectum`. API restriction: Maps SDK for iOS, Places API (New), Geocoding API.
5. Put the keys in the two files above and rebuild.
6. Quotas and budget: set a per-day and per-minute quota on Places API (New) and Geocoding API (start low, for example a few thousand requests a day, and raise it from real use) and a budget alert with e-mail thresholds (50, 90, 100 %). A budget alert does not stop spending; a quota does. The app also limits itself per run (`mobile-handoff/forms.md`, "Location field").
7. Update App Store privacy and Play Data safety (`mobile-handoff/forms.md`, "Location field").

### Header-based restriction of the REST calls

The app sends `X-Goog-Api-Key` (Geocoding: also the `key` parameter) with `X-Android-Package` and `X-Android-Cert` (SHA-1 of the installed app's signing certificate, upper-case hex without colons, read at run time) or `X-Ios-Bundle-Identifier`.

- Google says app restrictions "may not be fully supported on older legacy" services (the Geocoding web service is one of them) and asks to test that a wrong package, certificate or bundle id is **rejected**: <https://developers.google.com/maps/api-security-best-practices>. Test both web APIs with each key before release.
- If a restricted key is refused for an API, the app falls back to the phone's geocoder for that API and logs which one (`google_maps`: "places refused" or "geocoding refused"). If Geocoding cannot take app restrictions, the choices are to accept the fallback, or the proxy server Google recommends (a backend change). Removing the app restriction from a key shipped in the app is not advised.
- These headers can be copied by anyone who extracts the key, so the quotas above are the real cost limit.

## iOS App Clip version

The App Clip (`Connectum Clip`) takes its version from `ios/Flutter/Clip.xcconfig` (`CURRENT_PROJECT_VERSION = $(FLUTTER_BUILD_NUMBER)`, `MARKETING_VERSION = $(FLUTTER_BUILD_NAME)`), so it always equals Runner's. Bump only `version:` in `pubspec.yaml`; App Store and device installs reject a Clip whose `CFBundleVersion` differs from the app's.

## iPad (portrait only)

The app runs on iPad in portrait. The plist lists all four iPad orientations (App Store validation asks for them) and `main.dart` locks every device to `portraitUp` at startup, so it never rotates. Content is centred at most `AppSpacing.contentMaxWidth` (640) wide; sheets too, dialogs `AppSpacing.dialogMaxWidth` (560).

App Store Connect needs iPad screenshots (portrait, PNG or JPEG, no alpha, 2 to 10 each). Check the page in App Store Connect before you upload; Apple changes the list.
- iPad 13-inch display (required, since the app runs on iPad): 2064 x 2752 or 2048 x 2732.
- iPad 11-inch display (optional; Apple scales the 13-inch set when it is missing): 1668 x 2420, 1668 x 2388, 1640 x 2360 or 1488 x 2266.
- Simulators for the shots: iPad Pro 13-inch (M4) and iPad Pro 11-inch (M4). Take them with the app in portrait.

## Save to device (3 Dec 2026): permissions and store forms

- Android: `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="28"` (asked only on Android 9 and older, only when saving). Android 10 and newer save through MediaStore with no permission. Pictures go to `Pictures/Connectum`, other files to `Download/Connectum`.
- iOS: `NSPhotoLibraryAddUsageDescription` (add-only): "Connectum adds a picture to your photo library only when you choose to save it to this device." Other files go through the share sheet (Save to Files).
- App Store Connect > App Privacy: check the answers with Photos add-only in mind. Nothing is read from the library and nothing new is collected or sent.
- Play Console > Data safety: no new data is collected or shared; saving writes a copy on the person's own device.

