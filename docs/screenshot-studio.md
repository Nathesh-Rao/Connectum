# Screenshot Studio

A debug-only route that draws the real Connectum screens on fake, in-memory data, frozen in an exact-size frame, so you can export clean PNGs for the App Store, Play Store and promo material. It needs no sign-in, no network, no database and no websocket, and it is not part of release builds.

## Open it

- In the app (debug or profile build): navigate to `/debug/screenshots`, pick a scene.
- Straight to a scene, with no sign-in: `flutter run --dart-define=START_ROUTE=/debug/screenshots/chat_group`
- Scene ids: see [Scenes](#scenes) below. The gallery groups them by section (Chat, Notifications, Inbox, Smart View, Forms).

The route is registered only when `!kReleaseMode` (`AppPages.build`), and `START_ROUTE` is ignored in release. `test/debug_screenshots/studio_release_guard_test.dart` checks both, and that nothing outside `lib/debug/` refers to the studio.

## Toolbar

A floating toolbar sits under the frame, outside the capture.

| Control | What it does |
| --- | --- |
| Preset | iPhone 6.9", iPad 13", Android phone, or Device size |
| Mock status bar | Draws 9:41, full signal, wifi and full battery over the top inset (no real status bar is ever captured) |
| Clean | Hides the toolbar. A long press on the frame does the same and brings it back |
| Export PNG | Captures the frame at the preset's pixel ratio, saves it in the temp folder as `<scene>_<preset>.png` (for example `chat_group_iphone69.png`) and opens the share sheet (AirDrop, Save Image, Files) |
| Next scene / All scenes | Step through the scenes of the same section (it wraps inside its section), or go back to the list |

The frame is fixed: text scale 1.0, light theme only, reduced motion (no typing dots, cursor blink, shimmer or entrance), no debug banner. "Device size" uses the screen as it is and exports at the device pixel ratio.

## Store sizes

| Preset | Logical size | Ratio | Export |
| --- | --- | --- | --- |
| iPhone 6.9" | 430 x 932 | 3x | 1290 x 2796 |
| iPad 13" | 1032 x 1376 | 2x | 2064 x 2752 |
| Android phone | 411 x 731 | 2.625x | 1079 x 1919 (about 1080 x 1920) |

App Store Connect takes 1290 x 2796 for the 6.9" iPhone and 2064 x 2752 for the 13" iPad. Google Play takes 1080 x 1920 phone screenshots.

## Scenes

### Chat

`chat_group`, `chat_list_swipe` (the chat list with a row swiped left: Pin, Mute, Rename), `chat_approvals`, `connection_request_workspace`, `connection_request_chat`, `chat_list_with_requests` (a waiting form's row and connections with no chat yet), `chat_direct`, `chat_composer_tray`, `chat_composer_reply`, `chat_composer_edit`, `chat_composer_emoji_panel`, `chat_composer_emoji_suggestion`, `chat_selection`, `chat_states`, `voice_recording`, `voice_locked`, `voice_preview`, `voice_bubbles` (sent, received, playing, in a group).

### Notifications

The real `NotificationsView` and `NotificationsController` on a feed set in memory (`StudioFeed`, no socket).

| Id | Shows |
| --- | --- |
| `notifications_all` | The list: mention, approval needed, task assigned, group message (with a count), approved, returned, declined, ticket, reminder, security, direct message, team, announcement; unread dots and read rows; the All / High / Medium / Low / Resolved chips with counts |
| `notifications_actions` | The three-dot menu open: group switch, Unread only, Mark all read, Mark all resolved, Clear resolved |
| `notifications_swipe` | A tile dragged half way, with the swipe's Dismiss background |
| `notifications_empty` | The real empty state |
| `notifications_off` | The "Notifications are off on this phone" row with Turn on |
| `notifications_permission` | The permission explainer sheet over the list |

The real screen has no avatars and no Today / Yesterday headings: each tile has an icon, and the time is relative ("6m", "2h", "Yesterday", "Sun"). The studio shows exactly that. There is no in-app banner widget in the app.

### Inbox

The real `InboxView` and `InboxController` on the real repositories, over a socket that answers `records.query`, `records.counts`, `records.people`, `people.cards`, `inbox.views.get` and `req.list` from `StudioWork` (`data/studio_inbox.dart`).

| Id | Shows |
| --- | --- |
| `inbox_records_me` | Records tab, Me selected, the open view chip, a removable date chip, record cards in every status |
| `inbox_records_team` | The same with My Team selected |
| `inbox_records_search` | Search open with a query and its matches (the keyboard is a system layer and is never captured) |
| `inbox_approvals` | Approvals tab: the purple count pill, requests with Approve / Decline / Return / Dismiss, and answered ones |
| `inbox_filter_popup` | The Approvals filter popup (Status, Scope, Entries) at full size over the list |
| `inbox_empty` | The real empty state |
| `inbox_dense` | Many records, for scroll density |

### Smart View

The real `SmartViewView` and `SmartViewController` over a socket that answers `ai.enterprise`, `submissions.list`, `records.mine` and `smartview.views` from `StudioSmartData` (`data/studio_smart_view.dart`). Files are made in code (`data/studio_files.dart`); the file repository writes them in place of downloading.

| Id | Shows |
| --- | --- |
| `smartview_overview` | Purchase requests as cards, saved-view tabs, the speed dial button |
| `smartview_table` | The same records as a table |
| `smartview_drawer` | The drawer: Find and the list of structures, one open |
| `smartview_search` | Search open with a query |
| `smartview_views` | A saved view ("By stage") with grouped cards |
| `smartview_fab` | The speed dial fanned out: Add record, KPI, Charts |
| `smartview_kpi` | The KPI sheet |
| `smartview_charts` | The Charts sheet (donut; bar and line are one tap away on a device) |
| `smartview_record` | The record sheet of one card |
| `smartview_xlsx` | Spreadsheet preview with two sheets |
| `smartview_pdf` | PDF preview |
| `smartview_image` | Picture preview |
| `smartview_docx` | Word preview |
| `smartview_pptx` | Slides preview |
| `smartview_zip` | Zip listing |
| `smartview_text` | Text preview |
| `smartview_csv` | CSV as a sheet |

### Forms

| Id | Shows |
| --- | --- |
| `forms_sheet` | The forms sheet: nine sample forms, three used lately (`data/studio_forms_sheet.dart`) |
| `forms_sheet_search` | The same with "re" typed in the search |
| `form_all_fields` | The real form screen on the all-types sample (`docs/form-samples/all_field_types.json`, copied into `data/studio_all_fields.dart`), a few answers filled in. The controller is real; the server, logic and location are answered from memory (`data/studio_form.dart`) |
| `form_read_only` | Read-only fields: the flat neutral look (no outline, no lock) beside the dashed generated field |
| `form_location` | The location field: empty, filled with its still map, and read only. The map is drawn in code (`data/studio_places.dart`); no map or location plugin runs |
| `form_location_picker` | "Pick on map": search, the fixed pin, the address and Confirm |

The drawer lists structures only: the app has no folders or "recent items" there.

Popups, menus and sheets that are routes in the app (the Approvals filter popup, the three-dot menu, the permission sheet, the KPI and Charts sheets, the record sheet, the file dialog) are drawn inside the frame by the same widgets, because a route is a separate layer that the capture cannot see. Three small seams make that possible: `AppSheetBody` (public now), `AppSpeedDial.isInitiallyOpen` and `SmartViewView.isDialOpen`; `RelativeTime.clock` is the clock the screens read, and the studio freezes it.

## How the scenes are made

The Chat scenes put the real widgets together from plain data instead of a controller; the chat list, Notifications, Inbox and Smart View scenes run the real controller on a scripted socket (`StudioSocket`, `data/studio_fakes.dart`) and register it with `StudioScope`, the one place of the studio that registers a controller. The chat scenes: the real header, `MessageBubble`, `AppFormCard`, the record status block and action bar, dividers, selection bar and reaction bar, `ComposerSurface`, reply and edit cards, attachment tray and `DocumentCard`. Three small seams in the app code make that possible: `RecordCardActionsBody`, `ComposerInputRow` and `AttachmentTrayView` (the controller-bound widgets now wrap them). Nothing here reads a repository.

- Clock: `StudioClock` is Tuesday 1 December 2026, 9:41. Day separators, message times and record times come from it.
- People: `StudioPeople` is a made-up team. No real names or brands.
- Pictures: `StudioArt` draws gradient pictures with `dart:ui`; the tray writes them to temp files because its thumbnails read a path. No assets are added.

## Add a scene

1. Add a widget under `lib/debug/screenshots/scenes/`. For a chat, build a `StudioThread` with `ThreadBuilder` and return a `StudioChat`. For another screen, return that screen's real widgets fed with fixed data (add a controller-free seam where a widget needs a controller, like the three above).
2. Register it in `lib/debug/screenshots/studio_registry.dart`:

   ```dart
   StudioScene(
     id: 'workspace_home',
     title: 'My Work Space',
     group: 'Workspace',
     builder: (_) => const WorkspaceHomeScene(),
   ),
   ```

3. `test/debug_screenshots/studio_scenes_test.dart` builds every registered scene at the three presets and fails on an exception or an overflow.

Before release nothing needs removing: the code is tree-shaken. To delete it anyway: `lib/debug/screenshots/`, the two routes in `app_routes.dart` and `app_pages.dart`, and `test/debug_screenshots/`.
