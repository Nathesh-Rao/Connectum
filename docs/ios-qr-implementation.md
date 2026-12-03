# Connectum iOS QR Implementation

Implement iOS QR installation and connection using the same HTTPS links and the same authenticated connection flow as Android. This is a handoff for an implementation agent. Check the current checkout before editing. The Android flow is the regression baseline.

## Expected behaviour

| Entry | Existing Android behaviour to preserve | Required iOS behaviour |
|---|---|---|
| App installed | Android App Link opens Connectum with the original URL | Universal Link opens Connectum with the original URL on cold and warm launch |
| App missing | Landing page sends the user to Google Play with an install referrer | QR or Safari opens the App Clip. The Clip captures the invite and offers the full app |
| First launch after that install | Kotlin supplies the Play referrer to Flutter | The full app imports the saved Clip invite, including when launched from the home screen |
| After sign-in | The pending invite resumes through the existing Connectum flow | The same flow receives the same validated target |

The user approves the iOS installation. Automatic recovery requires a successfully saved App Clip handoff. A plain App Store install can recover through reopening the original QR or explicitly copying and pasting it. Preserve sign-in, enterprise approval, and person confirmation. The handoff grants no membership or connection by itself.

## Scope and ownership

- **iOS and Flutter** own the App Clip, signing entitlements, native bridge, pending invite import, and device tests.
- **Web and backend** own the Connectum landing page and Apple association response. The backend source may be in a separate repository. Find its owner and current source before editing. Report proposed backend changes and blockers if that repository or its deployment settings are unavailable.
- **Release owner** supplies the signed full-app identifier, signed Clip identifier, App Group ID, and numeric App Store ID. Use placeholders in examples until those values are confirmed. App Store Connect configuration and production deployment require the release owner's access.
- Keep changes feature-scoped. Preserve Android's manifest, package ID, Play listing and opt-in URLs, referrer fields and encoding, retry behaviour, and first-start marker. Leave unrelated auth, session, QR rotation, and routing code alone.
- Read the repository instructions and the current QR contract in `reference/MOBILE_QR.md`. Confirm actual build and test commands in the checkout. Inspect the worktree and preserve existing edits.

## Existing code to reuse

| Concern | Entry point |
|---|---|
| Android baseline | `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/agile/connectum/MainActivity.kt`, `lib/core/utils/install_referrer.dart` |
| Native iOS channel | `ios/Runner/AppDelegate.swift`, channel `connectum/device` |
| Link parsing and pending state | `lib/core/utils/connect_code.dart`, `lib/core/routes/deep_link_service.dart` |
| Startup and service wiring | `lib/features/splash/splash_controller.dart`, `lib/core/routes/initial_binding.dart` |
| Authenticated continuation | `lib/features/enterprises/enterprises_controller.dart`, `lib/features/connect/connect_controller.dart`, `lib/features/connect_target/connect_target_controller.dart` |
| Existing manual recovery | `lib/features/invite_code/invite_code_view.dart` |

## Step 1 Web and backend

1. Keep the canonical route `https://connectum.app/connect/<CODE>`. Preserve `org` and `branch` exactly through URL encoding and decoding. Use the server's validated target when rendering actions. Keep the existing Android HTML and Play fallback semantics.
2. Serve the association file directly over HTTPS with valid JSON and no redirect at `/.well-known/apple-app-site-association`. Add the full app identifier under `applinks`, scoped to the existing QR routes, and the signed Clip identifier under `appclips`. Merge with existing entries. Keep the Android `assetlinks.json` response intact. Example using placeholders:

```json
{
  "applinks": {
    "details": [
      {
        "appIDs": ["<APP_ID_PREFIX>.com.agile.connectum"],
        "components": [{ "/": "/connect/*" }]
      }
    ]
  },
  "appclips": {
    "apps": ["<APP_ID_PREFIX>.<CLIP_BUNDLE_ID>"]
  }
}
```

3. Reuse the existing Mobile app settings for the full app and App Store URL. Extend the association output for a configured Clip identifier if missing. Emit the App Clip entry and iOS card markup only when their required settings are valid. Keep the browser landing and manual recovery usable while configuration is incomplete.
4. Add Apple’s Safari App Clip markup to the existing landing template. Escape all dynamic HTML attributes. Use the page URL that retains the invite context and is covered by the Clip invocation experience.

```html
<meta name="apple-itunes-app"
      content="app-id=<NUMERIC_STORE_ID>, app-clip-bundle-id=<CLIP_BUNDLE_ID>, app-clip-display=card">
```

5. Provide an explicit **Copy invite link** action that copies the full canonical HTTPS URL. Keep a visible fallback when the Clip cannot open. If the page shows the legacy `connectum://` action for iOS, either validate native scheme support or use the supported HTTPS and paste paths for the iOS action. Do not redirect iOS to an intent URL.
6. Cover organisation, person, and encoded branch URLs in the landing tests. Include `Café & Bar+Co` to detect loss of spaces, accents, ampersands, or literal plus signs. Assert that the Android Play links and their decoded referrer values remain equivalent.

## Step 2 Native iOS and App Store Connect

1. Add Associated Domains to the signed Runner target. Use `applinks:connectum.app` for Universal Links. Add `appclips:connectum.app` to the full app and Clip targets as required by Apple's website association. Configure both provisioning profiles and confirm the signed entitlements. Review Flutter's native link handling for the locked `app_links` version and make sure each URL reaches the existing listener once.
   - Installed-app link handling (app_links 7.0.0, no UIScene manifest): `ios/Runner/Info.plist` sets `FlutterDeepLinkingEnabled` = false, so Flutter does not also push the URL as a route; the plugin is the only receiver. `AppDelegate.application(_:continue:restorationHandler:)` returns true for an `https://connectum.app/connect/*` web activity (the plugin itself answers false, and iOS then opens Safari). It logs one `os_log` line (subsystem `app.connectum`, category `deeplink`; never the URL). Dart never opens an invite link externally (`LinkLauncher` refuses it). The Logs viewer shows tag `deep_link`: `link received` (source cold/warm, scheme, host, connect yes/no, code length, org/branch yes/no), `pending stored`, `navigating to <route>`.
   - Phone check: install a build, scan the QR with the Camera app (cold: app killed; warm: app in background), signed in and signed out; the app must open and stay in the app (no Safari). Console.app filter `subsystem:app.connectum` shows `returned=yes`.
2. Add a small native App Clip target to the Xcode project. Give it a useful invite preview and a full-app install action. Read the invocation URL via `NSUserActivity` on start and on subsequent invocations. Validate the HTTPS host and path before writing. Show a retry or rescan state if no invocation URL is available. Preserve `org` and `branch`. Leave person identity resolution to the authenticated app.
3. Configure an App Group shared by the corresponding targets. Store a single versioned, short-lived pending invite record. Store only the fields below. A newer valid Clip invocation replaces an older one. Avoid logging or attaching raw invite URLs to analytics.

```json
{
  "version": 1,
  "id": "<unique handoff ID>",
  "url": "https://connectum.app/connect/Y2NHGHP6?branch=Head%20office",
  "receivedAtMs": 0
}
```

`receivedAtMs` is the real device epoch time in milliseconds at capture. Zero is illustrative and would be expired.

4. Save the complete record before offering installation through StoreKit's `SKOverlay.AppClipConfiguration`. If saving fails, show a recovery action and preserve the original URL for copying. Configure the App Clip experience in App Store Connect so the existing QR route family invokes the Clip and retains the original path and query. Verify ordinary camera-scanned QR URLs. Creating an App Clip Code is not a substitute for testing the existing printed QRs.
5. Extend the existing `connectum/device` handler in Runner. Keep its existing methods and return types.

| Method | Contract |
|---|---|
| `readAppClipInvite` | Returns the pending record or null. Reading does not remove it. Native failures are distinguishable from no invite |
| `ackAppClipInvite` | Takes an `id`. Clears only an exact matching record. Repeated calls and IDs that no longer match are harmless |

Serialize shared record reads, replacement, and acknowledgment where needed. A stale acknowledgment must leave a newer record intact. Never expose credentials or session tokens through this bridge.

## Step 3 Flutter startup and persistence

1. Wire an iOS-specific, injectable invite source into `InitialBinding` and `DeepLinkService` or its existing startup boundary. Keep `PlayInstallReferrerSource` and Android's `runFirstStart` semantics intact. Do not gate the Clip import on Android's `install.first_start` key. Non-iOS platforms must never invoke the new bridge.
2. Coordinate initial App Links, secure-storage restore, and Clip import as a single startup decision. A fresh, explicitly opened link wins. An unexpired pending invite already being handled wins over a Clip import. Only import a valid Clip invite when neither is present. Recheck after asynchronous reads and before applying the result. A late result must never overwrite a newer explicit link.
3. Parse the URL with `ConnectLinkParser` and keep the current expiry policy. Compute expiry from the Clip capture time. Reject malformed records, unsupported versions, timestamps outside the accepted window, invalid hosts, and invalid codes. The startup path must still reach onboarding, authentication, enterprise list, or home if native storage is unavailable or slow.
4. Persist an accepted pending invite and its handoff ID durably before acknowledging it to native code. The current `keep()` schedules background writes and is unsuitable as a durable acknowledgment boundary. Use an awaited path with a single authoritative record or an equivalent commit protocol. If changing the pending storage shape, read the existing key pair during migration and keep existing invites recoverable. Avoid broad storage changes if a separate import receipt can give the same guarantees.
5. Treat re-reading an already imported handoff as acknowledgment recovery. If startup stops after persistence and before acknowledgment, the next launch must recognize the same ID and avoid presenting a duplicate. Retain the receipt through invite dismissal or completion long enough to prevent replay. A native acknowledgment failure must leave the persisted invite usable. A failed persistence attempt must leave the native record available for retry. Permanently invalid or expired records can be discarded by matching ID.
6. Pass the accepted target into the existing pending invite continuation. Reuse account and enterprise routing. Do not issue `join`, `enter`, or `connect.scan` from the bridge or Clip. Follow the existing join, approval, switch, and person confirmation rules. Preserve the missing-invite fallback using the current manual entry screen.

## Step 4 Verification and release

| Check | Pass criteria |
|---|---|
| iOS installed | Camera and Notes open the signed app with the full URL on cold and warm launch. Check organisation, branch, and person links |
| iOS fresh install | Scan on a clean physical iPhone, open the Clip, install the full app, launch from the home screen, and sign in. Correct target resumes without a rescan |
| Branch and person | Branch survives with exact encoding. Cross-enterprise person targets use the named enterprise and respect pending approval |
| Handoff retries | Interrupted persistence, failure to acknowledge, duplicate launch, and stale acknowledgment preserve the correct invite and avoid replay |
| Precedence and fallback | A newer explicit link wins during startup. Expired and invalid records recover safely. Users who skip the Clip can reopen or paste the full invite |
| Android regression | Installed links, scanner/manual entry, Play install with organisation or branch referrer, and test-track opt-in still follow the current workflow |
| Release configuration | Signed entitlement IDs match the live file. QR invocation works on the device and the claimed build or distribution track |

Use fakes to cover import ordering, expiry, bridge failure, and acknowledgment retries. Run static analysis for the touched code. Follow the repository's test execution rules and use approved test accounts and environments for real joins. Verify signed iOS builds on macOS and physical iPhones. A simulator or synthetic bridge response does not establish the App Store install handoff. Keep unverified signed-device outcomes marked as pending.

Deploy the association and landing changes with the actual signed identifiers and configured Clip experience. Keep fallback controls usable throughout rollout. Do not remove Android configuration or invalidate existing QR URLs. Roll back the iOS card independently if needed while retaining the installed-app Universal Link and manual recovery.

## Examples and sources

- Organisation — https://connectum.app/connect/Y2NHGHP6
- Branch — https://connectum.app/connect/Y2NHGHP6?branch=Head%20office
- Person URL shape — https://connectum.app/connect/KVZDHDQD?org=Y2NHGHP6. Generate a current personal QR from an approved test account for live verification.
- [Apple App Clip experiences](https://developer.apple.com/documentation/appclip/configuring-the-launch-experience-of-your-app-clip)
- [Apple App Clip website association](https://developer.apple.com/documentation/appclip/associating-your-app-clip-with-your-website)
- [Apple App Clip data sharing](https://developer.apple.com/documentation/appclip/sharing-data-between-your-app-clip-and-your-full-app)
- [Google Play Install Referrer](https://developer.android.com/google/play/installreferrer)
