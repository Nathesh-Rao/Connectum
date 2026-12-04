# Message actions: web and mobile parity

Studied 4 Dec 2026 from the web repo `~/Development/Axi-apps`, read only, at
`origin/main` (`6bf8a7ec`, VERSION 1.5.0.106). `origin/dev` (`a9e9b22e`) has no
change to the message menu, marks or links; `sd_msgmarks.erl` there only reads
archived messages differently.

Sources: `chat-app/features/connectumChat/components/{MessageList,MessageMenu,
MessageActions,QuickReactPopup,PinnedBar,SavedMessagesList}.jsx`,
`utils/{useMessageMarks,messageLink,useOpenMessageLink,showMessage,convOfChat,
formMessages,replyQuote,savedMessages,pinList,messageAffordances,editRollback}.js`,
`chatActions/{forward,editMessage,markUnread}.js`, `hooks/useMessageGestures.js`,
`connectum-backend/src/forms/sd_msgmarks.erl`, `sd_conv.erl`,
`chat/chat_store.erl`, `chat/chat_room.erl`, `http/sd_connectpage.erl`,
`integrations/sd_applinks.erl`, `docs/MESSAGE_OPTIONS.md`,
`docs/e2e-message-marks-replies.json`.

## 1. Every action the web offers on a message

### 1.1 Surfaces

| Surface | How it opens | Contents |
|---|---|---|
| Hover bar | pointer over a bubble (never over a card) | 👍 ❤️ 😂 😮, more reactions, Edit (own text), More |
| Menu | More, right click, 500 ms press on touch, the ⋮ on a card | the list below |
| Emoji popup | "More reactions" | 👍 ❤️ 😂 😮 😢 🙏, then 🔥 🎉 👏 💯 🚀 ✨ 🤝 🥰 🤩 👀 |
| Reaction pills | under the bubble | tap toggles |
| Touch gestures | pull right / double tap | reply / 👍 |
| Selection toolbar | **does not exist** | the web has no multi-select |

### 1.2 The menu, in order

| Group | Label (key) | Icon | Shown when |
|---|---|---|---|
| 1 | Reply with quote (Q) | format_quote | every message that has an id |
| 1 | Forward (F) | shortcut | an ordinary message a person wrote (kind none, text, file, image, video, audio). Never a card: form, record, task, ticket, approval, API result, summary, assistant, system |
| 1 | Copy text (C) | content_copy | `msg.text` is not empty (text, caption, card summary line) |
| 1 | Copy link (L) | link | the chat has an id and the message is not a card |
| 1 | Edit (E) | edit | my own, and it is text with words or a several-files message |
| 2 | Save this message / Remove from saved (S) | bookmark_border / bookmark_remove | chat is direct, group, general or My Work Space, the message has a server id, kind is not `form` |
| 2 | Pin for everyone / Pin (workspace) / Unpin (P) | push_pin | as Save, but not in the general room |
| 2 | Mark as unread (U) | mark_chat_unread | as Save, and the message is not mine |
| 3 | Send, Update status | send, published_with_changes | a record card, from `record.actions`; disabled with the server's `why` |
| 4 | Delete (⌫, danger) | delete_outline | my own ordinary message. Never a card |

Card buttons (not in the menu): Edit / Fix and send again, History, Approve /
Reject, the record's own bar. Download buttons sit on file, image and video
bubbles.

**The web does not have:** delete for me on one message, a delete
confirmation, message info or "read by", download in the menu, share,
translate, report, create task, select / multi-select.

### 1.3 By type, sender, chat, state, permission, connection

| Dimension | Rule |
|---|---|
| Cards (form, record, approval, API) | no hover bar, so no reactions from the UI; no Copy link, Forward, Edit, Delete. The menu shows Save and Pin, but the server refuses forms (`invalid`) |
| Image, video, voice, file | Reply, Forward, Copy text (only with a caption), Copy link, Save, Pin, Mark as unread (theirs), Delete (mine). No Edit |
| Several files in one message | as above, plus Edit (the words only) |
| Forwarded | an ordinary message whose text starts `↪ [Forwarded by <name> • from <author>]: ` |
| Reply | no difference |
| System line, summary card, AI card | no menu |
| Deleted | removed from the list at once; there is no tombstone to act on |
| Undecryptable | no special rule; Save and Pin work (the server keeps pointers) |
| Mine / theirs | Edit and Delete: mine. Mark as unread: theirs |
| General room | no Pin |
| Department channel (`host-`) | no Save, Pin or Mark as unread |
| My Work Space | `conv: "self"`; the pin reads "Pin"; no reactions |
| Sending / failed | no server id: no Save, Pin, Unread, Edit |
| Sent / delivered / read / edited | no difference |
| Group admin | no extra right on messages |
| Age limits | none for delete. Edit none unless the operator sets `CHAT_EDIT_WINDOW_SEC` |
| Offline | Edit is refused with a toast; Save and Pin fail with the call's error; nothing is queued |

## 2. Server calls and events

`/sd <action> {json with reqId}` unless shown as a command.

| Action | Call | Reply | Errors | Events to others | Web's optimism |
|---|---|---|---|---|---|
| Reply | `/reply` variants | message / ack | send errors | the message | temp bubble |
| Forward | ordinary send to each target, text prefixed `↪ [Forwarded by A • from B]: ` | ack | send errors | the message | temp bubble |
| React | `/react <scope> <name?> <id> <emoji>` | `reaction` events with the full list | refusal | `reaction`, `dm_reaction`, `group_reaction` | waits for the event |
| Edit | `/edit <scope> <name?> <id> <text>` (an envelope in an encrypted chat) | `edited`, `dm_edited`, `group_edited`, `self_edited` | `edit_denied {reason: forbidden, not_found, deleted, expired}`, `error e2e_required` | the same events | new text at once, put back on refusal |
| Delete (everyone) | `/delete global <id>`, `/delete dm <user> <id>`, `/delete group <name> <id>`, `/delete self <id>` | `deleted`, `dm_deleted`, `group_deleted`, `self_deleted` | `delete_denied {reason: forbidden, not_found, form_message}` | the same; plus `pins_changed {deleted:true}` | removed at once, never put back |
| Save | `msg.save {conv, id}` | `{saved:true}` | `limit` (500), `not_found`, `invalid`, `rate_limited` (300 writes a minute) | `saved_changed {id, saved}` to my devices | toggled at once, put back with the server's words |
| Unsave | `msg.unsave {id}` | `{saved:false}` | `invalid` | as above | as above |
| Saved list | `msg.saved {limit?, offset?}` or `{ids:true}` | `{items:[{id, conv, from, text, ts, kind, savedTs}], total, limit (≤100), offset}` / `{ids}` | `rate_limited` | | |
| Pin | `msg.pin {conv, id}` | `{pinned:true, count}` | `limit` (10), `not_found`, `invalid` (general room, form), `rate_limited` | `pins_changed {conv, id, pinned, by}` to every member, `conv` named from each one's side | not optimistic; re-reads the pins |
| Unpin | `msg.unpin {conv, id}` | `{pinned:false, count}` | as above | as above | not optimistic |
| Pins | `msg.pins {conv}` | `{pins:[{id, by, ts, message:{id, conv, from, text, ts, kind}}], max}` newest pin first | `invalid` | | |
| Mark as unread | `conv.unread {id, messageId}` | `{conversation}` with `unreadFrom`, `unread` | `invalid`, `not_found` | `conv_changed` to my devices; nothing to other people | count set at once; `conv.read {id}` on the next open |
| Copy text, Copy link | local | | | | toast |

`conv` is `dm:<user>`, `group:<name>`, `global` (save, unread) or `self`.
Department channels, workspace and AI chats are `invalid`.

## 3. Pins

* **Universal:** one list per conversation, seen by everyone in it. `self` is
  mine alone.
* **Who:** either person of a direct chat, any member of a group, me in My
  Work Space. Anyone in the conversation may unpin. Not the general room, not
  department channels. No admin rule.
* **Limit:** 10 per conversation (`CONNECTUM_PINS_MAX`); the 11th is refused
  with `limit`: "A conversation can have at most 10 pinned messages: unpin one
  first."
* **Expiry or duration:** none.
* **Events:** `pins_changed {conv, id, pinned, by}`; with `deleted: true` when
  the message was deleted for everyone (the pin is gone for good). The web also
  drops the pin on the delete events themselves.
* **Where shown:** a bar under the chat header only. Not in chat info.
* **Several pins:** the bar shows the **newest** one ("Pinned by <who>", one
  line), a "n pinned" button opens a drop-down list, ✕ unpins the shown one.
  **The web does not cycle** through pins.
* **Tap:** scrolls to the message and flashes it (2.4 s). A message that is not
  loaded: "That message is older than what this chat shows. Scroll up to find
  it." (the web never pages back for it).
* **Preview:** the plain words (formatting stripped) clipped to one line;
  `e2e1:` text shows "Encrypted message"; no words: "Attachment" for another
  kind, else "Message". No thumbnails, duration, file name or status.
* **On the bubble:** a small `push_pin` mark after the time.
* **Reload:** on opening the chat, on reconnect, on `pins_changed`.

## 4. Saved messages

* Private, per person, from every chat; 500 at most.
* **Where:** the "Saved" pill of the chats panel replaces the conversation list;
  the panel's search box narrows it.
* **Row:** sender, "in <chat>" (General, My Work Space, `@user`, group name),
  the message's date and time, the words (or "Encrypted message",
  "Attachment"). 30 per page, "Show more".
* **Tap:** opens the chat and flashes the message (same path as a link).
  **Remove:** the bookmark button (`msg.unsave`), optimistic.
* **Empty:** "Nothing saved yet." / "Open a message's menu and choose Save to
  keep it here." **Error:** "Could not load your saved messages." with Try
  again.
* **Delete for everyone:** the entry is forgotten for good. A message cleared
  by "delete conversation for me" is not listed.
* **Sync:** `saved_changed`, and a re-read on reconnect.
* **On the bubble:** a small `bookmark` mark after the time.
* **Mobile before this work:** `MarksRepository` served My Work Space notes
  only (`conv: self`): local table `message_marks`, a queued wish per change,
  a pinned bar like the web's, and a "Saved notes" sheet (notes on the phone
  only) behind the bookmark icon in the My Work Space header.

## 5. Copy and Copy link

**Copy text** copies `msg.text` as it is: the words, a caption, the words of a
several-files message, a forwarded message **with** its forward line, a card's
summary line. A file name, location or form title is not copied on its own. An
encrypted message copies what is shown. Nothing is blocked beyond "no text".

**Copy link:** `<origin>/?chat=<chat id>&msg=<message id>`
* chat id: `user-<username>`, `room-<group>`, `room-general`, `host-<key>`
  (`encodeURIComponent`); validated `^(user|room|host)-.{1,80}$`, no control
  characters; msg `^\d{1,18}$`.
* No token, org or text in it.
* Opening (web): the link is kept for an hour, used once, survives sign-in; the
  address is cleaned. Chat not mine after 20 s: "That chat is not available to
  you." Message not among the loaded ones after 6 s: "That message is older
  than what this chat shows. Scroll up to find it." Access is simply what the
  person's own chats hold.
* **Web bug:** in My Work Space the menu offers Copy link with chat
  `workspace`, which its own reader rejects.
* **Mobile / universal links:** the server's `apple-app-site-association` lists
  only `/connect/*`, and the Android filter is `pathPrefix="/connect"`. A
  message link tapped outside the app therefore opens the browser.

## 6. Mobile before this work, and the gaps

Verified in code (`conversation_controller.dart`, `conversation_selection.dart`,
`selection_rules.dart`, `card_menu.dart`, `marks_repository.dart`,
`workspace_*`, `deep_link_service.dart`).

| Web behaviour | Mobile before | To do |
|---|---|---|
| Menu on long press with reactions on top | long press = selection mode, reaction pill, icon bar | anchored menu; selection stays behind "Select" |
| Reply | selection bar and swipe; not on form rows of the bar | menu |
| Forward | yes, same allow-list | menu |
| Copy text | "Copy", drops the forward line and tags | menu, "Copied" toast |
| Copy link | none | build |
| Edit | yes | menu |
| Save / unsave | My Work Space only; "coming soon" on cards | all chats |
| Pin / unpin | My Work Space only | direct chats, groups, My Work Space |
| Mark as unread | "coming soon" on cards, absent elsewhere | build |
| Save / Pin on form cards | "coming soon" rows | removed (server refuses forms) |
| Delete | confirm sheet, own messages | keep the confirm (mobile only) |
| Pinned bar | My Work Space, text only | every pinnable chat, previews per type |
| Pin mark on bubble | My Work Space only | all chats |
| Saved list | My Work Space notes on the phone | all chats, server list, cached |
| Open a message link | none | in-app open; external blocked by app-link paths |
| Double tap to like | none | not part of the message menu; not added |

## 7. What mobile does now, and where it differs

Built (4 Dec 2026):

* **Presentation:** the WhatsApp-style selection mode, as before. A long press
  selects the row (full-width band, haptic), the header becomes the selection
  bar (close, count, icons, ⋮) and, for one message that takes reactions, the
  floating reaction pill sits over or under it. Tapping more rows multi-selects.
  The web's anchored menu was tried and removed: one long-press path.
* **Actions, in order** (`SelectionRules`): icons Retry, Reply, Edit, Save,
  Delete, Forward (four at 320 dp, five otherwise; the rest move to ⋮ on their
  own); ⋮ holds Save to device, Copy text, Copy link, Pin, Mark as unread, Form
  actions. Availability is `MessageActionRules` / the controllers' `targetOf`,
  shared and UI-free.
* **Pins** in direct chats, groups and My Work Space (`MarksRepository`,
  `msg.pin`, `msg.unpin`, `msg.pins`, `pins_changed`, reread on reconnect).
  The bar shows one pin with a position bar stack and `n/m`; a tap shows that
  message (reading older pages if needed) and moves to the next pin; the list
  button opens all pins. One shared `MessagePreview` builds every preview.
* **Saved:** every chat, `/saved` screen behind the bookmark icon of My Work
  Space, server pages plus cache, jump to the message, unsave.
* **Links:** Copy link makes the web's `/?chat=&msg=`; a tapped link of this
  server opens in the app. Opening from outside the app is blocked by the
  server's app-link paths (open question 1).
* **Mark as unread:** `conv.unread`, cleared by `conv.read` on opening.

**Differs from the web:** the web cycles nothing (mobile cycles pins); mobile
confirms Delete in a sheet; no Save/Pin on form cards (the server refuses
them); My Work Space has no Copy link (the web's own reader rejects it); Mark
as unread is not shown for My Work Space notes.

## 8. Open questions for BE

1. Add the message link to `apple-app-site-association` and to Android App
   Links (a path such as `/m/...`, or the `/?chat=&msg=` query), so a link
   opens the app. Which form should it be?
2. The web offers Save and Pin on form cards although `msg.save` / `msg.pin`
   refuse forms. Should forms and record cards ever be pinnable?
3. `msg.pins` / `msg.saved` give `text` and `kind` only. For a message the
   phone does not hold, a form title, link preview or file facts cannot be
   drawn beyond what the text carries. Could the item carry `form` and
   `preview`?
4. There is no "fetch one message" or "history around id" call. A far pin or
   saved message needs paging back page by page. Is `/history ... around <id>`
   possible?
5. `msg.saved` items do not say whether the message was forwarded, edited or a
   reply; is that wanted?
6. `conv.unread`: is the `conv_changed` event guaranteed to other devices, and
   does it carry `unreadFrom`?
7. Location and contact messages: no wire format exists. Are they planned?
