# iOS QR handoff (Flutter and Runner side)

Specs: `docs/ios-qr/ios-qr-implementation.md` (wins) and the plan `.docx`. QR contract: `reference/MOBILE_QR.md`. Android is untouched (Play referrer, `install.first_start`).

## Flow

1. App installed: the Universal Link reaches `DeepLinkService.receive` (app_links), as on Android.
2. App missing: the App Clip (separate target, not in this repo state) saves one record in the App Group, then offers the full app.
3. First launch of the full app, and every launch after: `SplashController` -> `DeepLinkService.runFirstStart()` -> `AppClipInviteImporter.run()` (iOS only; not gated by the first-start marker). The splash still ends within its own 6 s limit if native is slow.
4. The accepted target is the normal pending invite (`DeepLinkService.pending`); the existing sheets, join, approval and person confirmation continue it. The importer never calls join, enter or connect.scan. Manual entry (`invite_code`) stays the fallback.

## Record (App Group file `connectum_app_clip_invite.json`)

`{"version":1,"id":"<handoff id>","url":"https://connectum.app/connect/CODE[?org=..][&branch=..]","receivedAtMs":<epoch ms at capture>}`

One record; a newer Clip invocation replaces it. Never log it. Accepted by Flutter only if: version 1, id 1-128 chars, `https`, host allowed by `ConnectLinkParser`, path `/connect/<code>`, `receivedAtMs` > 0, not more than 5 min ahead, younger than 24 h (`DeepLinkService.expiry`, measured from `receivedAtMs`). Otherwise it is acknowledged by id and dropped. Org and branch are re-encoded by the parser (`Café & Bar+Co` <-> `Caf%C3%A9%20%26%20Bar%2BCo`); a literal `+` in the Clip's URL reads as a space, so the Clip must keep the percent-encoded URL.

## Channel `connectum/device` (Runner)

| Method | Answer |
|---|---|
| `readAppClipInvite` | map `{version,id,url,receivedAtMs}`, or `nil` for no invite. Never removes. Errors: `not_configured` (no `ConnectumAppGroupId` in Info.plist, empty, or container unavailable), `corrupt_record`, `io_failed` |
| `ackAppClipInvite(id)` | `true` if the record with exactly that id was removed, `false` if none matched (stale or repeated: harmless). Same error codes |

`ios/Runner/AppClipInviteStore.swift` holds the record read/write/ack (flock + lock, atomic write); add this one file to the Clip target too. The App Group id comes from Info.plist key `ConnectumAppGroupId` (`$(CONNECTUM_APP_GROUP_ID)`; define that build setting in Runner and the Clip). Non-iOS never calls the channel (`NoAppClipInviteSource`, and `IosAppClipInviteSource` checks the platform).

## Startup decision (`AppClipInviteImporter`)

Precedence: a link opened this run (`DeepLinkService.explicitStamp` changed) > an unexpired pending invite > a valid Clip record. The stamp and pending are rechecked after the native read and again around the awaited write (`DeepLinkService.keepImported`), so a late result never overwrites a newer link; a record older than a fresh explicit link is acknowledged and dropped. A pending invite that wins leaves the record in native storage until it expires or is imported.

## Durability and the receipt

Order: write `connect.pending` + `connect.pending.at` (awaited; saved-at = `receivedAtMs`, existing keys unchanged) -> write receipt `connect.import` `{id, at, acked}` -> `ackAppClipInvite(id)` -> receipt `acked:true`.

- Persist fails: nothing applied, nothing acked; the native record is retried next launch.
- Receipt write fails: invite kept, no ack; next launch sees the same invite (same link and saved-at), rewrites the receipt and acks.
- Death or failure between persist and ack: next launch reads the same id, matches the receipt, acks, shows no duplicate, even if the invite was dismissed meanwhile.
- Receipt is kept while the invite it guards is pending. With no native record, an unacked receipt is dropped; an acked one is dropped once its invite is no longer pending.
- A corrupt native file is not removed by an ack (no id matches); it stays an error until the Clip writes a new record.

## Universal Links (app_links 7.0.0, iOS)

Plugin code read, not changed. Cold start: the plugin stores the first URL and returns it from `getInitialLink` and also sends it on the stream when it starts listening, so the same URL can arrive twice; `DeepLinkService.receiveCode` drops a repeat of the same link within 10 s. Warm start: one stream event per URL (`application(_:continue:)`; no scene manifest in Info.plist). Debug builds started outside Flutter tooling skip registration (plugin note).

Runner has no `Runner.entitlements`; Associated Domains are not wired from here (needs the App ID capability and profiles). Xcode: Runner target > Signing & Capabilities > + Associated Domains > `applinks:connectum.app` and `appclips:connectum.app`; also add an App Groups capability with the group id, and set `CONNECTUM_APP_GROUP_ID`.

## Pending on a signed physical iPhone

App Group file shared between a real Clip and the app; the Clip actually receiving the URL and saving; App Store install keeping the Clip's data; `applinks`/`appclips` entitlements and the live apple-app-site-association; Universal Link cold and warm from camera and Notes; the full journey (scan, Clip, install, home-screen launch, sign-in, target resumes); `not_configured` when the group id is missing. Unit tests use fakes and prove ordering and recovery logic only.

## App Clip (target "Connectum Clip", com.agile.connectum.Clip)

Pure Swift/SwiftUI in `ios/Connectum Clip/`, no Flutter, Firebase or Pods; deployment target 15.0; light only (`UIUserInterfaceStyle` Light). Colours and sizes come from `ClipTheme.swift` only (mirrors `lib/core/theme`).

Files: `ClipInvite.swift` (link validation), `ClipInviteModel.swift` (save + state), `ContentView.swift` (the one screen), `Connectum_ClipApp.swift` (entry), plus the shared `ios/Runner/AppClipInviteStore.swift` (member of both targets). The build setting `CONNECTUM_APP_GROUP_ID = group.com.agile.connectum` is set at project level, so Runner and the Clip both read it through Info.plist `ConnectumAppGroupId`.

Behaviour:

1. The invocation URL comes from `NSUserActivity` (`NSUserActivityTypeBrowsingWeb`) at launch and on later invocations (`onContinueUserActivity`).
2. Valid only if: https, host `connectum.app`, no user info, port none or 443, path exactly `/connect/<code>` (trailing slash allowed), code = 8 characters of `0123456789ABCDEFGHJKMNPQRSTVWXYZ` after upper-casing and dropping spaces and dashes (no O/I/L/U forgiveness, same as the parser's link path), at most 300 characters, no control characters. An invalid `org` is ignored; a `branch` over 60 characters or with control characters is not shown. The URL text is kept exactly as received.
3. The Clip never resolves a person, and makes no network call (no join, enter or connect.scan).
4. Save: a new record (`UUID` id, `receivedAtMs` = device epoch ms) replaces any older one, then it is read back and compared. Only a verified save shows "Get the app", which presents `SKOverlay.AppClipConfiguration` at the bottom.
5. States: no URL after 1.5 s or an invalid URL: "No invite link found" and a rescan hint, no buttons. Save failed: "Try again" and "Copy invite link". Saved: "Get the app" and "Copy invite link" (copies the full original URL). The link is never logged and never sent anywhere.

Record (unchanged): `{"version":1,"id":"<uuid>","url":"https://connectum.app/connect/CODE[?org=..][&branch=..]","receivedAtMs":<epoch ms>}`, file `connectum_app_clip_invite.json` in the App Group, written atomically under a flock.

Clip entitlements: `com.apple.developer.associated-domains` = `appclips:connectum.app`; `com.apple.developer.parent-application-identifiers` = `$(AppIdentifierPrefix)com.agile.connectum`; `com.apple.security.application-groups` = `group.com.agile.connectum`. Info.plist: `NSAppClip` (ephemeral notification and location confirmation both false), `ConnectumAppGroupId`, `UIUserInterfaceStyle` = Light. No camera or photo strings.

### App Store Connect checklist

- [ ] Both bundle ids have the capabilities (Associated Domains, App Groups `group.com.agile.connectum`, the Clip also App Clip) and profiles.
- [ ] Upload a build that contains the Clip (the Clip is embedded in the app archive; the app and Clip build numbers are set).
- [ ] App Clip experience > Advanced: invocation URL prefix `https://connectum.app/connect` (must also be served by the live apple-app-site-association `appclips` entry).
- [ ] Card: title up to 30 characters, subtitle up to 56 characters, header image 1800x1200 px (PNG or JPEG, no alpha), action "Open".
- [ ] Pick the build that contains the Clip for the experience.

### Test on a physical iPhone (local experience)

1. Install a signed debug or ad hoc build of the app (with the Clip) on the iPhone.
2. Settings > Developer > Local Experiences > Register Local Experience.
3. URL prefix `https://connectum.app/connect`, bundle id `com.agile.connectum.Clip`, title and subtitle of your choice, any photo.
4. Scan a QR for `https://connectum.app/connect/<CODE>` (and one with `?branch=Head%20office`) with the Camera; tap the card.
5. Check the Clip shows the code (and branch), "Get the app" opens the overlay, then install or open the app and confirm the invite resumes after sign-in.
6. Also check: scanning a second QR replaces the first; an invalid link shows the rescan message; "Copy invite link" pastes the exact original URL.

Nothing in this section is verified on a signed device yet.

### Manual checks (no Clip test target exists)

URL validation: wrong scheme (http), wrong host, extra path, bad code (O, I, L, U, length 7 or 9), user info, port 8443, trailing slash, `+` and `%20` in branch (kept in the saved URL), `Café & Bar+Co`. Record: encode/decode, newer record replaces older, stale acknowledgement leaves the newer one (the Runner side is covered by the Flutter importer tests with fakes).
