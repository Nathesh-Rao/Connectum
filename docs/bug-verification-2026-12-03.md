# Bug verification, 3 December 2026

Tester list of 30 November to 3 December (Karthikeyan). Checked against the working tree (not committed). No phone run: every "phone check" below is still to do.

Important when comparing with the tester's build: much of the form work that fixes bugs 1, 2, 3, 10 and 11 is uncommitted and not in 1.5.0+9, and the photo fix of bug 4 (`e84ebd4`) was committed on 3 December at 11:22, after the first reports.

## Status

| # | Bug | Status | Evidence | Test | Phone check |
|---|---|---|---|---|---|
| 1 | Punch In location asks for a number | FIXED | The committed build drew `location` as a typed "Latitude, longitude" box. The definition's `punchInLocation` is type `location`, required, read only. Now the location control (`form_field_row.dart:103`); an empty field without permission asks by itself (`form_controller.dart:1398`, `form_location_field.dart:45`). `defaultNow: false` is still honoured (contract). | `test/forms/punch_in_location_test.dart` | New Punch In with permission never asked: rationale, system prompt, filled. Then with permission denied for good, and with GPS off. |
| 2 | Punch In validation only after the card is sent | FIXED | Online-first save: `invalid_values` keeps the form open with the error on the field (`form_controller.dart:2046`), nothing is written before a yes (`submission_repository.dart:284`), one `cid` per form screen (`form_controller.dart:123`). | `test/forms/online_submit_test.dart`, "invalid_values (a refused punch)..." | Punch in twice: the second stays on the form with the server's words; no card in the chat. |
| 3 | Ticket: hidden "My Category" visible | FIXED (no real Ticket definition seen) | Hidden or locked is never drawn (`form_field_row.dart:41`), then own and section condition (`form_controller.dart:448`). Fixed today: a failed calculation left every condition unanswered, so all fields showed (`:1669`); a removed or added file did not re-run conditions (`:1597`); the record screen listed hidden values when the reply carried no structure (`ticket_detail_controller.dart:307`, grid columns `ticket_rows.dart:23`). | `test/forms/hidden_fields_test.dart`, `test/forms/form_record_views_test.dart` | Open the real Ticket: new, view, edit. If "My Category" still shows, send its field JSON (`/debug/form-json`). |
| 4 | Profile picture cannot be uploaded | FIXED earlier (`e84ebd4`, "Prompt D") | It was done. Cause: the crop route was registered only in debug builds; now with the normal routes (`app_pages.dart:242`). Upload is `POST /upload` then `/setavatar` (`profile_photo_repository.dart:35`). Verified by tests only. | `test/profile_photo/profile_photo_repository_test.dart` ("upload against a fake server reply"), `profile_photo_flow_test.dart`, `test/release/release_guard_test.dart` | On a release build (Android and iPhone): camera and library, crop, upload; the picture shows in profile and header. Include an iCloud HEIC photo. |
| 5 | A new picture shows in the open chat only after re-login | FIXED (client); the exact report was not reproduced | The server does push `{"type":"profile","user","avatar"}` on every change, and the app handles it (`people_avatars.dart:121`). Fixed today: several avatars of a new picture downloaded into one file at once, which could leave one on the initials (`avatar_image.dart:81`); header and list now fall back to the learned picture when the chat row has none (`conversation_avatar.dart:50`). The cache key is the address, which the server makes new and random for every upload; the event carries no version. | `test/profile_photo/avatar_live_refresh_test.dart` | Two phones: change the picture on one while the other has the direct chat, a group, the list and chat info open. |
| 6 | Files cannot be saved to the device | ADDED | See "Save to device" below (`device_save_service.dart:97`). | `test/device_save/*` | See the list below. |
| 7 | Completion stops at 99 | FIXED | The slider goes to 100 (`ticket_action_form.dart:93`). On a status that does not close, 100 picks the closing status, because the server refuses 100 elsewhere; moving back returns to the earlier status (`:149`). Step is still 1. | `test/tickets/ticket_status_rules_test.dart` | Slide to 100 and send; the record closes at 100%. |
| 8 | A completed task shows a warning icon | FIXED | One rule (`record_completion.dart:11`) and one mark (green check in a circle): status sheet note and pill, ticket pill, chip, card status block, Inbox card and strip (`inbox_card_frame.dart:15`), history, task card and task sheet. A dropped, cancelled or declined status is not "done". | `test/tickets/done_mark_test.dart`, `ticket_history_timeline_test.dart` | Complete a ticket; look at the sheet, card, Inbox and history. |
| 9 | Ticket history shows ids instead of file names | PARTLY, rest NEEDS SERVER | An edit event's `changes[].from/to` of a file field are stored ids; `files` of the reply names only ids from `events[].files`. Now every known name is shown, old and new (`ticket_history_timeline.dart:45`, `:54`); an unknown one reads "File (name not available)". | `test/tickets/history_file_names_test.dart` with `test/fixtures/history_file_change.json` | Ticket with a file, forward, another member replaces it, open history from the Inbox. The new name shows; the old one may read "not available" until the server change. |
| 10a | TimeSheet: hidden fields in grid rows | FIXED (no real TimeSheet definition seen) | Conditions run per row over the form's values; hidden columns are never drawn. | `test/forms/timesheet_grid_test.dart`, "each row judges its own conditions" | Real TimeSheet with rows of type Ticket and another type. |
| 10b | Deleted and re-added row keeps state | FIXED | Rows have their own ids; a new row's conditions are asked at once (`form_controller.dart:732`). | same file, "a row deleted and added again starts clean" | Delete a filled row, add one: empty, only its own fields. |
| 10c | First Save does not save | FIXED for one cause found; not proven to be the tester's | A calculation overtaken by a newer one reported success before the conditions were answered, so Save checked old ones (`form_controller.dart:1666`). | same file, "a Save overtaken by a newer calculation..." | Fill a TimeSheet and tap Done once. If it needs two taps, note the banner text and send the definition. |
| 10d | A submitted record can still be edited | FIXED | Edit needs the server's `canEdit` and is never offered while pending, approved or declined (`form_card.dart:88`, `struct_records_repository.dart:117`, `ticket_detail_controller.dart:145`); the submission page now reads the record again after a save (`submission_detail_controller.dart:88`). See the open point below. | `timesheet_grid_test.dart` ("a submitted record opened again"), `submission_detail_refresh_test.dart`, `form_edit_gating_test.dart` | Submit, go back, reopen while pending: no Edit. Return it: "Fix and send again". |
| 11 | Hidden fields visible when editing a submitted ticket | FIXED (same as 3) | Conditions are asked after the saved values load and after every change, also after a failed calculation or a file change. | `hidden_fields_test.dart`, "edit with saved values..." and "the edit screen draws no hidden field" | Edit a submitted Ticket and scroll to the end. |

## For the backend team (bug 9)

`submission.history` (`sd_cmds_forms.erl`, `history_answer`; `sd_subhist.erl`, `diff`):

1. Missing: `files["<id>"] = {id, name, size, mime}` for every id that appears in `events[].changes[].from` or `.to` of a file field. Today `files` is built only from `events[].files`.
2. The name must still be there for a file the edit took off the record (`sd_fileref:detach_removed`); not verified whether it is kept.
3. `from` / `to` are cut at 200 bytes, which cuts a list of about 8 or more ids.

The web history prints the stored value too.

## Open points

- "Rejected or returned is editable" (bug 10): returned is editable. A declined (`rejected`) record stays locked, as CLAUDE.md says and as the server enforces (`sd_config_orgrecords.erl`, `edit_verdict`: "It was declined, which is final"). An old `rejected` marked returned counts as returned.
- Bugs 3, 10 and 11 were checked with definitions shaped like Ticket and TimeSheet; the real ones are not in the repository.
- Bug 5: someone who changed their picture while this phone was offline, and is not in the people the server announces after `welcome`, stays old until a list names them (open question 1 of `mobile-handoff/profile-picture.md`).

## Save to device

- Where: the picture viewer's top bar, the record file viewer's top bar, "Save to device" in the selected message's menu, and a long press on a file card (now Share or Save).
- Android: pictures to `Pictures/Connectum`, other files to `Download/Connectum`; a taken name gets " (1)". iOS: pictures to Photos (add only), other files through the share sheet.
- Encrypted files are saved decrypted; the temporary copy is removed after the save. Decryption holds the file in memory, as the viewer does; unencrypted files are streamed.
- No new package. Android native code in `DeviceSave.kt`, iOS in `AppDelegate.swift`.
- Permissions: Android `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="28"`; iOS `NSPhotoLibraryAddUsageDescription`. Update the App Store privacy answers (Photos add only) and check the Play Data safety form (no new data collected).

Phone checks (nothing native has run on a device):

1. Android 10+: save a picture and a PDF twice; second name gets " (1)"; "Open" opens it.
2. Android 9 or older: the storage prompt; refuse it, then use Settings.
3. iPhone: save a picture (allow, then refuse in Settings); "Open" goes to Photos (uses the `photos-redirect://` address, which Apple does not document: confirm it works, or drop the action on iOS). Save a PDF through "Save to Files". On an iPad, the share sheet appears.
4. An encrypted chat: the saved picture and file open correctly.
5. Flight mode: a file already opened saves; one never opened says you are offline.
