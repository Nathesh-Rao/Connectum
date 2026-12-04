# Voice messages: web study and mobile parity

Studied: `Axi-apps` `origin/main` at `6bf8a7ec` (1 December 2026), folder `connectum/`. `origin/dev` (`a9e9b22e`) has the same voice code; its only changes in the two related files are an upload writer refactor and avatar taps. Read only: the tree was exported with `git archive` and read from a temporary folder. Paths below are relative to `connectum/`.

Checked by running, not only by reading: Google Chrome 158 with a fake microphone and the web's own call (`new MediaRecorder(stream)`) produced `audio/webm;codecs=opus`, mono, 48 kHz, 60 ms packets, with no duration in the file. That recording is `test/fixtures/voice/chrome.webm`.

## 1. Recording (`chat-app/features/connectumChat/components/Composer.jsx`)

| Topic | Web behaviour |
|---|---|
| Start | **Tap** the mic button (`composer-mic-btn-3d`, title "Record Voice Note"). It replaces Send when there is nothing to send. Not in the rich text editor. Disabled while disconnected. `startVoiceRecording` |
| Recording bar | Pulsing dot, timer `m:ss`, 12 decorative animated bars (not a level meter), a delete button, a send button. `connectum-recording-bar-3d`; CSS `styles/02-chat-window-and-composer.css` |
| Stop / send | Send button only (`stopAndSendVoiceRecording`). No separate stop |
| Cancel | Delete button (`cancelVoiceRecording`): chunks dropped |
| Hold, lock, slide, pause, resume | None |
| Preview before sending | **None** |
| Minimum / maximum duration | **None.** Duration is `elapsed || 1` whole seconds, so the shortest label is `0:01`. The only ceiling is the 8 MB upload limit |
| Timer | `setInterval` adds 1 each second, started at the tap (also while the permission prompt is open) |
| Level meter / waveform | None; the bars are decoration |
| Permission | `getUserMedia({ audio: true })`. Denied or no microphone: only a `console.warn`; the bar stays, and Send then says "Microphone not available. Allow microphone access and try again." |
| MIME type and codec | `new MediaRecorder(stream)` with **no options**: no `mimeType` list, no fallback order, no `isTypeSupported`. The browser decides (table in section 7) |
| Bitrate / sample rate | Not set |
| Chunks | `ondataavailable` collects into an array; `start()` without a timeslice, so one chunk at stop |
| Tab hidden, errors | Not handled |
| File | `new File([blob], "voice-note-<ms>.<ext>")`, `ext` = `ogg` if the type contains ogg, `m4a` if mp4, else `webm`. The type is the recorder's type without the codec part |

## 2. Preview before sending

The web has none.

## 3. Sending

**Upload** (`chat-app/services/connectumApi.js`, `uploadAttachment`): `POST <origin>/upload`, `multipart/form-data`, one part `file`, header `Authorization: Bearer <session>`. Answer `{"url":"/uploads/<48 hex>.<ext>","type":"audio/webm","size":<bytes>,"name":"..."}`. Errors `{"error":"..."}` with 400, 401, 403, 413, 415, 429 (20 uploads a minute per person) or 502. On a failed upload the web toasts "Couldn't send the voice note. Please try again." and the recording is lost.

**End-to-end** (`e2e/e2eMedia.js` `uploadEncrypted`, `e2e/e2eCrypto.js` `encryptFile`): the bytes are sealed with AES-256-GCM (random 32-byte key, 12-byte iv, additional data `e2e1-file`), uploaded as `application/x-connectum-e2e`; `key` and `iv` (base64url) go in the tag, which is inside the encrypted message. Same as every attachment.

**The message** (`chatActions/attachFile.js`, `utils/attachmentTags.js`): an ordinary message whose text is one tag.

```
[ATTACHMENT:{"kind":"audio","name":"Voice note (0:05)","size":"","url":"/uploads/<48 hex>.webm","type":"audio/webm"}]
```

| Key | Type | Value |
|---|---|---|
| `kind` | string | `"audio"` |
| `name` | string | `"Voice note (m:ss)"`; **the only place the duration is** |
| `size` | string | `""` from the web composer (it passes no size). `docs/MOBILE_OPEN_QUESTIONS.md` Q6 describes it as the usual size label; the server never reads it |
| `url` | string | `/uploads/<name>` (`.e2e` when sealed) |
| `type` | string | `audio/webm`, `audio/ogg` or `audio/mp4` |
| `e2e` | object, optional | `{"key": string, "iv": string}` |

There is **no duration key, no waveform or peaks, no played state**. `docs/E2E_ATTACHMENTS.md` and `docs/MOBILE_OPEN_QUESTIONS.md` Q3 allow an optional `dur` (number, seconds): the server never reads the tag and the web parser ignores unknown keys.

The web ignores a pending reply when it sends a voice note (`attachFile` passes `replyTo: null`). Voice is offered in every chat, including My Workspace (`/self`, sealed for scope `self`), teams and the general room (never sealed there).

## 4. Receiving and playing (`components/MessageList.jsx`, `VoiceNoteBubbleInner`)

| Topic | Web behaviour |
|---|---|
| Layout | Round play / pause button, 24 bars, under them the duration on the left and a mic icon with "Voice Note" on the right |
| Waveform | **Fixed decoration**: bar `i` of 24 is `7 + ((i*5+7) % 17)` px high in a 24 px row, 3 px wide, 2.5 px apart. The same for every message. Bars bounce while playing |
| Progress | Bar is filled when `i/24*100 <= progress`; `progress = currentTime / duration` of the `<audio>` element. A Chrome WebM file reports no duration, so for those the bars likely do not advance |
| Seek | None |
| Time | Only `msg.duration || "0:05"`. `msg.duration` exists only on the sender's own optimistic copy: **every received voice note, and every one after a reload, shows 0:05** (a web bug) |
| Speed | None |
| Played state, sync, ticks | None; ticks are those of any message |
| One at a time, auto-play next | Neither |
| Leaving the chat | The element is removed with the list |
| Download, caching | The browser's. Sealed: `useDecryptedMedia` fetches and decrypts to a `blob:` address cached for the page; "Decrypting attachment…" / "can't be decrypted on this device" |
| Transcript | "Show text" under the bubble, using the organisation's speech plugin (sold separately, a stub in this source); never for sealed audio |

## 5. Everywhere else

| Place | Web |
|---|---|
| Chat list, incoming | "🎙️ Voice note" (`utils/chatMessages.js` `getAttachmentPreviewText`) |
| Chat list, my own send | "You: 📎 Voice note (0:05)" (`attachFile.js` `previewLabel`) |
| Reply quote | "Voice message" (`utils/replyQuote.js`) |
| Forward | Allowed (an ordinary message); the tag goes again. Preview `Voice note (…)` (`ForwardModal.jsx`) |
| Notifications | The file's name; for sealed text "🎙️ Voice note" (`services/connectumSocket.js` `e2ePreview`) |
| Delete | Own messages, as any message |
| Shared items | Kind `audio` (`utils/sharedItems.js`) |
| Old format | "🎙️ Voice Note: <name>" text is read as audio with no address |
| Approvals | Not part of them |

## 6. Backend (`connectum-backend/src/http/chat_web_upload.erl`)

- Audio types taken: `audio/webm`, `audio/ogg`, `audio/mp4`. Anything else (`audio/aac`, `audio/x-m4a`, `audio/mpeg`, `audio/wav`) is 415. A codec parameter is stripped before the check.
- Signature check: WebM `1A 45 DF A3`, Ogg `OggS`, MP4 `....ftyp`.
- Limit 8 MB; sealed blob 25.5 MB. nginx in the repo allows 27 MB on `/upload`; a server with the older file allows 10 MB.
- No transcoding, no re-encoding. Programs and scripts are refused by name and bytes.
- Stored name is random; extension from the type (`.webm`, `.ogg`, `.m4a`); served with that content type and with `Range` support, with no sign-in.
- The message text limit is 2000 characters and 10 tags.
- `deploy/vm/nginx-security-headers.conf` keeps `microphone=(self)`.

## 7. Compatibility

What the web records (the code leaves it to the browser):

| Browser | Records | Upload type |
|---|---|---|
| Chrome, Edge, Android Chrome | WebM / Opus (confirmed in Chrome 158) | `audio/webm` |
| Firefox | Ogg / Opus (not run here) | `audio/ogg` |
| Safari, macOS and iOS | MP4 / AAC (not run here) | `audio/mp4` |

**Mobile must record AAC-LC in an MP4 (`.m4a`) container, type `audio/mp4`.** Chrome, Edge, Firefox and Safari all play it in `<audio>`, and the server takes it. Both phones record it natively.

What the phones can play:

| Web recording | Android | iOS (AVPlayer) |
|---|---|---|
| `audio/mp4` (Safari) | yes | yes |
| `audio/webm` (Chrome, Edge) | yes | **no** |
| `audio/ogg` (Firefox) | yes | **no** (do not rely on it) |

**So the most common web voice notes would not play on iPhone as they are.** Options:

| Option | Effect | Cost |
|---|---|---|
| A. Web records `audio/mp4` where `MediaRecorder.isTypeSupported("audio/mp4")` | Fixes new notes from Chrome, Edge, Safari | Small web change; Firefox still Ogg; old notes unchanged |
| B. Server transcodes | Cannot work for sealed chats (the server has no key) | Not recommended |
| C. **Built in the app:** on iOS, move the Opus packets of the WebM or Ogg file into a CoreAudio CAF file, which AVPlayer plays | Works for old, new and sealed notes. No re-encoding, no library | About 300 lines of Dart (`lib/data/voice/opus_caf.dart`); needs a check on a real iPhone |
| D. Bundle ffmpeg | Not done, and not needed | Large |

C is in the app. A is still worth asking for.

## 8. Mobile before this work

- `AttachmentTag` reads `kind: "audio"`; label "Voice note". Audio was drawn as a plain document card: download, then the system viewer (on iPhone a web WebM note had nothing to open it).
- No recorder, no microphone permission (`AndroidManifest.xml`, `Info.plist`).
- Packages: `video_player` (already used to play audio in Smart View). No recorder package.
- Audio files cannot be attached from the file picker (unchanged).

## 9. Gap table

| Web behaviour | Mobile before | To do |
|---|---|---|
| Mic replaces Send when empty | Send, dimmed | Mic button |
| Tap, bar with timer and delete / send | None | Hold to record, slide to cancel, lock; screen reader tap starts locked |
| No preview, no limits | None | Preview only after Stop, an interruption or a failed send; minimum 1 s, maximum 15 min (mobile additions) |
| Records the browser default | None | AAC in `.m4a` |
| Tag with `kind`, `name`, `size`, `url`, `type`, `e2e` | Reads it | Send the same, plus the sanctioned `dur` |
| 24 fixed bars | None | A richer waveform (section 11) |
| Play / pause, progress | Document card | Player bubble; seek and speeds as mobile additions |
| No played state | None | Local unplayed dot only |
| "Voice note" / "Voice message" labels | "Voice note", no icon or length | Mic icon and duration |
| WebM / Ogg playback (browser) | None | Native on Android, CAF repackaging on iOS |

## 10. Open questions for the BE and web team

1. Can the web record `audio/mp4` when the browser supports it (option A)?
2. The web shows `0:05` for every received voice note. Can it read `dur`, or the `m:ss` in `name`?
3. Should the tag carry real waveform peaks (for example `"peaks": [0..100] x 24`)? Both sides draw the fixed pattern until a key is agreed.
4. Should there be a maximum length? The app stops at 15 minutes.
5. Should "played" be synced to the sender and to other devices?
6. A Chrome WebM file has no duration: does the web progress bar move for those?
7. Does every production server have the 27 MB nginx file? (A 15-minute note is under 8 MB either way.)
8. The web drops a pending reply when sending a voice note; is that intended? The app keeps it.

## 11. What was built (4 December 2026)

| Part | Where |
|---|---|
| Rules, formats, texts | `lib/core/utils/voice_note.dart`, `voice_texts.dart`, `attachment_tag.dart` (`dur`) |
| Microphone, player, audio session, download, iOS repackaging | `lib/data/voice/` |
| Unplayed dot (local) | `lib/data/repositories/voice_played_repository.dart`, table `voice_played` (schema 21) |
| Recording, composer, bubble, waveform | `lib/features/conversation/voice/` |
| Studio scenes | `voice_recording`, `voice_locked`, `voice_preview`, `voice_bubbles` |
| Tests | `test/voice/`, `test/support/voice_fakes.dart`, one case in `test/chats/conversation_tile_test.dart` |

Packages added: `record` (the recorder; there was none) and `audio_session` (back to the playback category on iOS after recording, and the headphones-pulled event). Playback uses `video_player`, already in the app. Permissions: Android `RECORD_AUDIO` (microphone feature not required), iOS `NSMicrophoneUsageDescription`. No storage permission.

### Differences from the web

| Topic | Web | App | Why |
|---|---|---|---|
| Starting | Tap | Hold, release sends; slide to cancel, slide up to lock; screen reader activate starts locked | Phone idiom |
| Preview | None | Only after Stop, an interruption, the limit, or a failed send | A recording is never lost or sent by itself |
| Minimum, maximum | None | Under 1 s dropped with a hint; stops at 15 min | |
| Format | Browser default | AAC mono 44.1 kHz 48 kb/s, `.m4a`, `audio/mp4` | Plays everywhere |
| Tag | no `dur`, `size` empty | adds `dur`, fills `size` | Sanctioned key; the web ignores both |
| Reply while recording | Dropped | Kept | |
| Where recording is offered | Every chat | Direct chats and groups, as other attachments | The app sends no attachments in teams, the general room or My Work Space |
| Waveform in a bubble | 24 fixed bars, the same for every message | A speech-like shape drawn from the file's address, as many bars as the width takes, continuous fill and a thumb | Owner request for a richer design (4 December 2026). It is decoration on both sides: no peaks are on the wire, so the shapes differ between web and app. Real levels show in the live meter and the preview |
| Speed control | None | A round button that slides in before play once a note is playing or paused part way, and leaves when it ends | Owner design |
| Bubble badge | "Voice Note" with a mic | The mic only, with the length on the message's time line | Owner design |
| Recording UI | A bar inside the composer | A panel of its own in place of the composer (holding, hands-free, preview) | |
| Seek, speeds 1×, 1.5×, 2× | None | Both | App addition |
| One at a time, pause on leaving or backgrounding | No | Yes | |
| Auto-play next | No | No | |
| Played | None | Unplayed dot on this phone only; never synced, no effect on ticks | |
| Length of a received web note | Always 0:05 | Read from the name | |
| "Show text" transcript | With the speech plugin | Not built | The plugin is not part of this installation's source |
| Failed upload | Recording lost | Kept as a preview | Offline, as other attachments: nothing is queued before the upload |

Other places: the chat list shows a mic and "Voice note (m:ss)"; a reply quotes "Voice message (m:ss)" with a mic; forwards, notifications and search show "Voice note (m:ss)"; delete is as for any message; "Save to device" and share use the name `Voice note (m-ss).m4a` (or `.webm` / `.ogg`). My Work Space plays voice notes made on the web but does not record. Approvals have no voice. The app has no message info screen. The undecryptable placeholder and the encryption notice are unchanged.

### Checked on this Mac, not on a phone

AVPlayer on macOS could not open the Chrome recording, and opened, played and sought the repackaged CAF of: the Chrome recording, its Ogg copy, a 20 ms WebM and a stereo Ogg. iOS uses the same framework, but a real iPhone check is still needed.
