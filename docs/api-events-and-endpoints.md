# Connectum mobile: API events and endpoints

Every WebSocket action and line the app sends, every server push it handles, and every HTTP call it makes. Read from the app's code, and confirmed against the web repository (`origin/dev`, `a9e9b22e`, 2 Dec 2026) where the app does not read a reply. Request keys are what the app sends; response keys are what the app reads (a server may send more). Anything that could not be confirmed says **NOT FOUND IN CODE** and is listed under [Open questions for BE](#open-questions-for-be). Examples use placeholders (`<...>`, `0`); they are not captured traffic. The **Pushes triggered** line of a card is the exception to the rule above: it names pushes the app handles that the call is expected to cause, and was not traced through the server.

**Counts:** 100 WebSocket request actions (`/sd`), 29 other lines the app sends, 79 server pushes (47 typed frames, 32 `sd_event` names), 38 HTTP calls (35 Connectum, 3 Google).

`test/core/api_reference_doc_test.dart` fails when an endpoint or action constant is missing from this file, or a sample stops parsing.

## Overview

### Base URLs

| Name | Default | Notes |
|---|---|---|
| `BASE_URL` | `https://connectum.app` | the server origin; dart-define |
| `WS_URL` | `wss://connectum.app/ws` | the socket; dart-define |
| API base | `<BASE_URL>/api/sd` | `ApiEndpoints.prefix` = `/api/sd` |
| Chat uploads | `<BASE_URL>/upload`, `<BASE_URL>/uploads/<name>` | from the origin, not the prefix |

`/sd` is **not** a URL path: it is the first word of a WebSocket text line. A release build must use https / wss. Source: lib/core/config/app_config.dart, lib/core/network/api_endpoints.dart.

### Authentication

- Two tokens: the **account (identity) session** from sign-in (used for `/me`, `/enter`, join and password calls) and the **organisation session** from `/enter` (everything else, and the socket).
- HTTP: `Authorization: Bearer <token>`; JSON bodies. Google calls carry no Connectum header (see Forms, Location lookups).
- Socket: after connecting, the first frame is `{"username":"<username, lower case>","token":"<token>"}`; the server answers `{"type":"welcome"}`. Before `welcome`, an `error` frame with `Username taken`, `Sign in to Connectum first` or `different username` ends the session; any other text is checked with `GET /api/sd/session` (401 ends it, otherwise retry).

Source: lib/data/api/api_client.dart, lib/data/socket/socket_service.dart.

### HTTP envelope, timeouts, retry

```json
{"ok":true,"data":{}}
{"ok":false,"error":{"code":"<code>","message":"<text>","details":{},"retryAfter":0}}
```

| Client | Timeouts | Retry |
|---|---|---|
| API (`ApiClient`) | connect 30 s, receive 30 s | GET, and the three `start` POSTs, on 503 or a dropped connection: after 0.5 s and 1.5 s. Other POSTs never |
| Files (`AttachmentRepository.dio`) | connect 30 s, send 2 min, receive 30 s | none |
| Google (`GoogleMapsApi`) | 8 s | none |

`Retry-After` (header or `error.retryAfter`) is kept for the countdown. A 429 without a body is `rate_limited`; any other transport failure is `network`; an unexpected body is `bad_response`. A 401 on a call made with the stored organisation token ends the session (not for `otp_invalid` / `invalid_credentials`). Debug builds accept a self-signed certificate for the configured hosts only. File calls (`/upload`, `/api/sd/files`) do not use the envelope helper; their shapes are on their cards.

### WebSocket request and reply

One text frame per line. A request action:

```text
/sd <action> {"<key>":"<value>","reqId":"m-1"}
```

```json
{"type":"sd","action":"<action>","reqId":"m-1","ok":true,"data":{}}
{"type":"sd","action":"<action>","reqId":"m-1","ok":false,"error":{"code":"<code>","message":"<text>","details":{}}}
{"type":"sd_event","event":"<name>","data":{}}
```

- `reqId` is `m-<n>`, echoed back; a `#` line is answered with `reqId` `#<command>`.
- Reply timeout 12 s unless a card says otherwise (form saves 30 s).
- Other lines are chat commands (`/msg ...`) answered by typed frames (`{"type":"dm_ack",...}`) with no request id.
- There is no `payload` / `id` wrapper: the arguments are the JSON object after the action.

### Error codes and what the app does

**Made by the app (never on the wire)**

| Code / state | Meaning | App |
|---|---|---|
| `not_connected` | nothing left the phone | offline state or message; a form says it is offline and queues nothing |
| `disconnected`, `timeout` | sent, no answer | reads: keep the cache; writes: "unknown outcome", no automatic repeat except with a `cid` / `requestId` |
| offline | no network | cached screens show the offline bar; connection-only screens the offline state |
| `bad_reply`, `bad_response`, `parse` | unreadable answer | treated as a failed read |
| `error` | no code, or the expected object missing | generic words |

**`sd` error codes**

| Code | App |
|---|---|
| `invalid_values` | form fields get `details.fields` messages |
| `busy` | read gate pauses 1, 2, 3, 4 s then gives up; choices retried 0.4, 1, 2.5 s; record actions retry once; otherwise "server is busy" |
| `rate_limited` | as `busy`; record actions back off; sign-in shows the server words and a countdown |
| `waiting` | **not an error**: `form.options` answers `waiting:true` while a parent field is empty; the field asks to choose the parent first |
| `in_progress` | same `cid` again every 2 s, 5 tries |
| `unavailable` | "server is busy" on a save |
| `unauthenticated`, `session_expired` | a save signs in again once; elsewhere the session handling takes over |
| `submission_locked`, `not_resubmittable` | server words; the record cannot be changed |
| `forbidden` | server words; a record card is read again |
| `not_found` | the item is dropped or the screen closes |
| `stale` | record read again |
| `duplicate` | a record action counts as done |
| `already_resolved` | request list read again |
| `invalid`, `bad_request` | server words |
| `limit` | saved / pinned limit; E2E device limit sheet |
| `already_associated` | connection row fixed |
| `wrong_org`, `no_access`, `not_configured` | words for QR and links |
| `not_waiting` | history hand-over stops |
| `password_change_required` | people lists say so |
| `bad_json`, `internal` | "something went wrong" |
| AI codes | see `assistant.relay` |

**REST codes:** `no_account`, `otp_invalid`, `otp_locked`, `invalid_credentials`, `rate_limited`, `invalid`, `exists`, `invalid_mobile`, `no_pending_setup`, `no_pending`, `pending_approval`, `rejected`, `account_inactive`, `not_member`, `already`, `code_required`, `password_reused`, `password_history_unavailable`, `unauthenticated`, `not_found`, `network`. Words: lib/data/api/api_messages.dart; the server message is preferred where it is sent.

**Chat `error` frame codes:** `rate_limited` / "Too many commands" (all sending pauses 2-4 s), `e2e_required`, `e2e_peer_not_ready`, `e2e_disabled`, `e2e_unsupported`, `bad_envelope`, `too_long` (the send fails in plain words, never downgraded to plain), `e2e_stale_devices` (device lists re-read, sealed again under the same `cid`, a limited number of times), `bad_cid`, `cid_unsupported`, `unknown_command`, `usage`, `invalid_encoding`, `internal`.

### Idempotency

| Id | Used by | Rule |
|---|---|---|
| `cid` on a save | `tstruct.submit`, `tstruct.user.submit`, `submissions.update`, `submission.resubmit` | one per form screen, reused on every retry; the server remembers the answer 24 h and repeats it with `duplicate:true`; errors are not remembered |
| `/c <cid>` | DM, group, host, self sends and replies; some `#` lines | `m-` + UUID v4; the app gives up on an unconfirmed send after 23 h |
| `requestId` | `record.status`, `record.send` | one per intent; the repeat answers `repeated:true` |

### Size and rate limits

| Limit | Value | App |
|---|---|---|
| WebSocket line | 262144 bytes (256 KiB) | `RecordSize` measures a save before sending and names the largest fields; incoming frames over 64 K characters are decoded in an isolate |
| Commands | 30 per 10 s per connection; `/cmds` and `/cmdcomplete` 120 (BE `chat.hrl`) | 400 ms between lines; reads share 20 per 10 s |
| Chat upload | image, audio 8 MB; document 20 MB; video 25 MB | checked before upload |
| Record / form file | 10 MB, at most 10 per field | checked before upload |

### Reconnect and heartbeat

WebSocket ping every 20 s; connect timeout 15 s; handshake (`welcome`) timeout 15 s. Retry after 1, 2, 4, 8, then 15 s, each ±20%; the delay restarts after a connection held 10 s. A network regain or app resume connects at once. Never retried: `session_replaced`, `session_expired`, `session_ended`, `connection_superseded`, an auth failure. `/quit` is sent on a deliberate close.


## Index

| Area | Name | Type | Direction | Purpose | Source |
|---|---|---|---|---|---|
| Auth and session | [`POST /api/sd/login/start`](#post-apisdloginstart) | HTTP POST | app → server | Ask for a sign-in code, or sign in at once with a remembered-device token. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/login/verify`](#post-apisdloginverify) | HTTP POST | app → server | Sign in with the e-mailed code. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/login/password`](#post-apisdloginpassword) | HTTP POST | app → server | Sign in with a password. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/enter`](#post-apisdenter) | HTTP POST | app → server | Enter one organisation with the account session; returns the organisation session. | lib/data/api/api_client.dart |
| Auth and session | [`GET /api/sd/session`](#get-apisdsession) | HTTP GET | app → server | Check whether the stored organisation token still works. | lib/data/api/api_client.dart |
| Auth and session | [`POST /api/sd/logout`](#post-apisdlogout) | HTTP POST | app → server | End one session (organisation or account token). | lib/data/repositories/session_repository.dart |
| Auth and session | [`GET /api/sd/me`](#get-apisdme) | HTTP GET | app → server | Refresh the account: memberships and session expiry. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/account/password/start`](#post-apisdaccountpasswordstart) | HTTP POST | app → server | E-mail a code that confirms setting or removing the password. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/account/password/set`](#post-apisdaccountpasswordset) | HTTP POST | app → server | Set or change the password. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/account/password/remove`](#post-apisdaccountpasswordremove) | HTTP POST | app → server | Remove the password. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/password/check`](#post-apisdpasswordcheck) | HTTP POST | app → server | Does a password meet the rules (nothing stored). | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/password/forgot`](#post-apisdpasswordforgot) | HTTP POST | app → server | E-mail a reset code. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`POST /api/sd/password/reset`](#post-apisdpasswordreset) | HTTP POST | app → server | Set a new password with the e-mailed code and sign in. | lib/data/repositories/auth_repository.dart |
| Auth and session | [`/sd`](#sd) | WS command | app → server | The envelope of every request/reply action: `/sd <action> <json>`. | lib/data/socket/socket_service.dart |
| Auth and session | [`/quit`](#quit) | WS command | app → server | Say goodbye before the app closes the socket. | lib/data/socket/socket_service.dart |
| Auth and session | [`welcome`](#welcome) | WS push | server → app | The handshake succeeded. | lib/data/socket/socket_service.dart |
| Auth and session | [`error`](#error) | WS push | server → app | A refused line. Before `welcome` it is a handshake failure. | lib/data/socket/socket_service.dart |
| Auth and session | [`sd`](#sd-1) | WS push | server → app | The reply to an `/sd` line (and to a custom `#` line). | lib/data/socket/socket_service.dart |
| Auth and session | [`sd_event`](#sd_event) | WS push | server → app | The envelope of a live push. | lib/data/socket/socket_service.dart |
| Auth and session | [`session_replaced`](#session_replaced) | WS push (sd_event) | server → app | This account signed in elsewhere. | lib/data/socket/socket_service.dart |
| Auth and session | [`session_expired`](#session_expired) | WS push (sd_event) | server → app | The session ran out. | lib/data/socket/socket_service.dart |
| Auth and session | [`session_ended`](#session_ended) | WS push (sd_event) | server → app | The server ended the session. | lib/data/socket/socket_service.dart |
| Auth and session | [`connection_superseded`](#connection_superseded) | WS push (sd_event) | server → app | Another connection of this session took over. | lib/data/socket/socket_service.dart |
| Auth and session | [`disconnected`](#disconnected) | WS push (sd_event) | server → app | The server is closing the connection. | lib/data/socket/socket_service.dart |
| Profile and profile picture | [`profile.get`](#profileget) | WS request | app → server | Read my private details, roles and designation. | lib/data/repositories/profile_repository.dart |
| Profile and profile picture | [`profile.update`](#profileupdate) | WS request | app → server | Change my private details. Only changed keys are sent; an emptied one is `null`. | lib/data/repositories/profile_repository.dart |
| Profile and profile picture | [`/setstatus`](#setstatus) | WS command | app → server | Set or clear my status text. | lib/data/repositories/profile_repository.dart |
| Profile and profile picture | [`/setpresence`](#setpresence) | WS command | app → server | Set my chosen presence. | lib/data/repositories/profile_repository.dart |
| Profile and profile picture | [`/setavatar`](#setavatar) | WS command | app → server | Make an uploaded picture my profile photo. | lib/data/repositories/profile_photo_repository.dart |
| Profile and profile picture | [`/removeavatar`](#removeavatar) | WS command | app → server | Remove my profile photo. | lib/data/repositories/profile_photo_repository.dart |
| Profile and profile picture | [`ack`](#ack) | WS push | server → app | Yes to a profile command. | lib/data/repositories/profile_repository.dart |
| Profile and profile picture | [`profile`](#profile) | WS push | server → app | Somebody's status, presence or picture changed. | lib/data/repositories/people_profiles.dart |
| Contacts and presence | [`users.colleagues`](#userscolleagues) | WS request | app → server | One page of colleagues and connections. | lib/data/repositories/people_repository.dart |
| Contacts and presence | [`users.search`](#userssearch) | WS request | app → server | Find people by exact user name, e-mail or mobile number (or by text where the organisation allows it). | lib/data/repositories/people_repository.dart |
| Contacts and presence | [`assoc.list`](#assoclist) | WS request | app → server | My connections. | lib/data/repositories/people_repository.dart |
| Contacts and presence | [`assoc.remove`](#assocremove) | WS request | app → server | End a connection. | lib/data/repositories/connections_repository.dart |
| Contacts and presence | [`assoc.invite`](#associnvite) | WS request | app → server | Ask a person to connect. | lib/data/repositories/people_repository.dart |
| Contacts and presence | [`connect.lookup`](#connectlookup) | WS request | app → server | Who is behind a code (connects nothing). | lib/data/repositories/connect_repository.dart |
| Contacts and presence | [`connect.scan`](#connectscan) | WS request | app → server | Connect to the person behind a code. | lib/data/repositories/connect_repository.dart |
| Contacts and presence | [`connect.my`](#connectmy) | WS request | app → server | My QR codes (person, organisation, branches). | lib/data/repositories/qr_repository.dart |
| Contacts and presence | [`connect.rotate`](#connectrotate) | WS request | app → server | A new personal code; the old one stops working. | lib/data/repositories/qr_repository.dart |
| Contacts and presence | [`people.cards`](#peoplecards) | WS request | app → server | Name, designation, role and picture of user names. | lib/data/repositories/inbox_repository.dart |
| Contacts and presence | [`/list`](#list) | WS command | app → server | Ask who is online. | lib/data/repositories/presence_repository.dart |
| Contacts and presence | [`users`](#users) | WS push | server → app | Who is online now. | lib/data/repositories/presence_repository.dart |
| Contacts and presence | [`presence`](#presence) | WS push | server → app | One person came online or left. | lib/data/repositories/presence_repository.dart |
| Contacts and presence | [`request_created`](#request_created) | WS push (sd_event) | server → app | A request reached me (connection, approval and other kinds). Also listed under Submissions and approvals. | lib/data/repositories/approval_repository.dart |
| Contacts and presence | [`request_resolved`](#request_resolved) | WS push (sd_event) | server → app | A request was answered. | lib/data/repositories/approval_repository.dart |
| Contacts and presence | [`associations_changed`](#associations_changed) | WS push | server → app | A connection was added or removed. | lib/data/repositories/connections_repository.dart |
| Contacts and presence | [`membership_added`](#membership_added) | WS push | server → app | A new membership of mine. | lib/data/repositories/connections_repository.dart |
| Chats and messages | [`/conversations`](#conversations) | WS command | app → server | Ask for my direct chats. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`/groups`](#groups) | WS command | app → server | Ask for my groups with members. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`/hosts`](#hosts) | WS command | app → server | Ask for host and department threads. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conversations`](#conversations-1) | WS push | server → app | My direct chats. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`groups`](#groups-1) | WS push | server → app | My groups. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`hosts`](#hosts-1) | WS push | server → app | Host threads. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.list`](#convlist) | WS request | app → server | Every conversation with unread count and positions. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.pin`](#convpin) | WS request | app → server | Pin a conversation (needs a connection). | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.unpin`](#convunpin) | WS request | app → server | Unpin a conversation (needs a connection). | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.mute`](#convmute) | WS request | app → server | Mute a conversation (needs a connection). | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.unmute`](#convunmute) | WS request | app → server | Unmute a conversation (needs a connection). | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.read`](#convread) | WS request | app → server | Move my read position forward (debounced, kept offline). | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.delivered`](#convdelivered) | WS request | app → server | Say direct messages arrived, so the sender's second tick shows. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.unread`](#convunread) | WS request | app → server | Mark a chat unread from a message on. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conversation_changed`](#conversation_changed) | WS push (sd_event) | server → app | A chat's state changed on one of my devices. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`conv.readers`](#convreaders) | WS request | app → server | Who of a group read my message. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`receipt`](#receipt) | WS push (sd_event) | server → app | The other person received or read up to an id. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_read`](#dm_read) | WS push | server → app | The peer read my direct messages (legacy form of `receipt`). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`conv_changed`](#conv_changed) | WS push (sd_event) | server → app | Something of mine changed on another device. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/c`](#c) | WS command | app → server | Wrap a command with a client id so a retry is not sent twice. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/msg`](#msg) | WS command | app → server | Direct message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/groupmsg`](#groupmsg) | WS command | app → server | Group message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/hostmsg`](#hostmsg) | WS command | app → server | Message to a host / department thread (never encrypted). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/self`](#self) | WS command | app → server | My Work Space note (sent encrypted when the organisation requires it). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/replydm`](#replydm) | WS command | app → server | Reply in a direct chat. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/replygroup`](#replygroup) | WS command | app → server | Reply in a group. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/replyself`](#replyself) | WS command | app → server | Reply to my own note. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/reply`](#reply) | WS command | app → server | Reply in the global room (no cid). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/edit`](#edit) | WS command | app → server | Edit my own text message (no age limit; the server judges). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/delete`](#delete) | WS command | app → server | Delete my message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/react`](#react) | WS command | app → server | Set, replace or remove my one reaction. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/typing`](#typing) | WS command | app → server | Say I am typing (throttled). | lib/features/conversation/conversation_controller.dart |
| Chats and messages | [`/history`](#history) | WS command | app → server | Read a page of a conversation. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`private`](#private) | WS push | server → app | A direct message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_message`](#group_message) | WS push | server → app | A group message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`host_message`](#host_message) | WS push | server → app | A host thread message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`chat`](#chat) | WS push | server → app | A global room message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_ack`](#dm_ack) | WS push | server → app | Ack of a direct send or reply. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_msg_ack`](#group_msg_ack) | WS push | server → app | Ack of a group send or reply. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`host_ack`](#host_ack) | WS push | server → app | Ack of a host send. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`own_message_id`](#own_message_id) | WS push | server → app | Ack of my global room message (no cid). | lib/data/repositories/message_repository.dart |
| Chats and messages | [`self_message`](#self_message) | WS push | server → app | A note of mine (this or another device). Also arrives as an `sd_event` of the same name. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`self_ack`](#self_ack) | WS push | server → app | Ack of my note. Also as `sd_event`. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`self_edited`](#self_edited) | WS push | server → app | A note was edited. Also as `sd_event`. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`self_deleted`](#self_deleted) | WS push | server → app | A note was deleted. Also as `sd_event`. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`history`](#history-1) | WS push | server → app | A page of one conversation, oldest first. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`edited`](#edited) | WS push | server → app | A message was edited. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_edited`](#dm_edited) | WS push | server → app | A message was edited. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_edited`](#group_edited) | WS push | server → app | A message was edited. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`edit_denied`](#edit_denied) | WS push | server → app | My edit was refused. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`deleted`](#deleted) | WS push | server → app | A message was deleted. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_deleted`](#dm_deleted) | WS push | server → app | A message was deleted. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_deleted`](#group_deleted) | WS push | server → app | A message was deleted. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`delete_denied`](#delete_denied) | WS push | server → app | My delete was refused. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`reaction`](#reaction) | WS push | server → app | The full reaction list of a message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_reaction`](#dm_reaction) | WS push | server → app | The full reaction list of a message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_reaction`](#group_reaction) | WS push | server → app | The full reaction list of a message. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`typing_dm`](#typing_dm) | WS push | server → app | Someone types in a direct chat. | lib/data/repositories/typing_repository.dart |
| Chats and messages | [`group_typing`](#group_typing) | WS push | server → app | Someone types in a group. | lib/data/repositories/typing_repository.dart |
| Chats and messages | [`typing`](#typing-1) | WS push | server → app | Someone types in the global room. | lib/data/repositories/typing_repository.dart |
| Chats and messages | [`form_message`](#form_message) | WS push (sd_event) | server → app | A form card was posted into a conversation. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`form_message_updated`](#form_message_updated) | WS push (sd_event) | server → app | A form card was rewritten. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`/creategroup`](#creategroup) | WS command | app → server | Create a group. | lib/data/repositories/group_repository.dart |
| Chats and messages | [`/addmember`](#addmember) | WS command | app → server | Add one person to a group. | lib/data/repositories/group_repository.dart |
| Chats and messages | [`group_created`](#group_created) | WS push | server → app | A group of mine was created or changed. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`added_to_group`](#added_to_group) | WS push | server → app | I was added to a group. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`group_invite_pending`](#group_invite_pending) | WS push | server → app | The person was invited, not added yet. | lib/data/repositories/group_repository.dart |
| Chats and messages | [`group_system`](#group_system) | WS push | server → app | Group membership changed. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`link_preview`](#link_preview) | WS push | server → app | A link preview arrived. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`dm_link_preview`](#dm_link_preview) | WS push | server → app | A link preview arrived. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`group_link_preview`](#group_link_preview) | WS push | server → app | A link preview arrived. | lib/data/repositories/message_repository.dart |
| Chats and messages | [`left_group`](#left_group) | WS push | server → app | I left a group. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`msg.save`](#msgsave) | WS request | app → server | Save a message (My Work Space notes in the app). | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`msg.unsave`](#msgunsave) | WS request | app → server | Remove from saved. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`msg.saved`](#msgsaved) | WS request | app → server | The ids of my saved messages. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`msg.pin`](#msgpin) | WS request | app → server | Pin a message. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`msg.unpin`](#msgunpin) | WS request | app → server | Unpin a message. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`msg.pins`](#msgpins) | WS request | app → server | The pinned messages of a conversation. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`pins_changed`](#pins_changed) | WS push (sd_event) | server → app | Pins of a conversation changed. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`saved_changed`](#saved_changed) | WS push (sd_event) | server → app | A message was saved or unsaved on one of my devices. | lib/data/repositories/marks_repository.dart |
| Chats and messages | [`record.names`](#recordnames) | WS request | app → server | Titles of record conversations, which I may rename, which are hidden from the list. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`record.rename`](#recordrename) | WS request | app → server | Rename a record conversation. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`care.names`](#carenames) | WS request | app → server | Titles of shared care threads. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`org.name`](#orgname) | WS request | app → server | The organisation's name. | lib/data/repositories/conversation_repository.dart |
| Chats and messages | [`/cmds`](#cmds) | WS command | app → server | The `#` command catalogue. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`cmd_catalog`](#cmd_catalog) | WS push | server → app | The catalogue. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`/cmdcomplete`](#cmdcomplete) | WS command | app → server | Suggestions while typing a `#` line. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`cmd_suggestions`](#cmd_suggestions) | WS push | server → app | A page of suggestions. | lib/data/commands/command_reply.dart |
| Chats and messages | [`#help`](#help) | WS command | app → server | Full help of one command (the only `#` line the app builds itself). | lib/data/repositories/command_repository.dart |
| Chats and messages | [`cmd_help`](#cmd_help) | WS push | server → app | One command in full. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`cmd.list`](#cmdlist) | WS request | app → server | The organisation's own commands. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`perm.mine`](#permmine) | WS request | app → server | My permissions. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`permissions_changed`](#permissions_changed) | WS push (sd_event) | server → app | My permissions changed. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`roles_changed`](#roles_changed) | WS push (sd_event) | server → app | Roles changed. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`org_config_changed`](#org_config_changed) | WS push (sd_event) | server → app | Organisation configuration changed. | lib/data/repositories/command_repository.dart |
| Chats and messages | [`ai.agents`](#aiagents) | WS request | app → server | The AI agents I may use. | lib/data/ai/ai_repository_impl.dart |
| Chats and messages | [`assistant.relay`](#assistantrelay) | WS request | app → server | Send one question to the agent's provider through the server. | lib/data/ai/ai_repository_impl.dart |
| Chats and messages | [`care.thread`](#carethread) | WS request | app → server | The care thread of a person. | lib/data/ai/ai_repository_impl.dart |
| Chats and messages | [`care.summary`](#caresummary) | WS request | app → server | Summary, stats and team of a care thread. | lib/data/ai/ai_repository_impl.dart |
| Chats and messages | [`ai_agents_changed`](#ai_agents_changed) | WS push (sd_event) | server → app | The AI agents changed. | lib/data/ai/ai_repository_impl.dart |
| Files and media | [`POST /upload`](#post-upload) | HTTP POST | app → server | Upload a chat file, an encrypted blob or a profile picture (from the server origin). | lib/data/repositories/attachment_repository.dart |
| Files and media | [`GET /uploads/{name}`](#get-uploadsname) | HTTP GET | app → server | Download a chat file or picture (no `Authorization` header; the random name is the secret). | lib/data/attachment_cache.dart |
| Files and media | [`POST /api/sd/files`](#post-apisdfiles) | HTTP POST | app → server | Upload a file for a form field, status update or send. | lib/data/repositories/form_file_repository.dart |
| Files and media | [`GET /api/sd/files/{id}`](#get-apisdfilesid) | HTTP GET | app → server | Download a record file. | lib/data/repositories/sv_file_repository.dart |
| Files and media | [`GET /api/sd/files/{id}/link`](#get-apisdfilesidlink) | HTTP GET | app → server | A signed short-lived link to a record file. | lib/data/repositories/sv_file_repository.dart |
| End-to-end encryption keys | [`e2e.status`](#e2estatus) | WS request | app → server | Organisation mode, device limit and my devices. | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.register`](#e2eregister) | WS request | app → server | Register this phone's public keys. | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.remove`](#e2eremove) | WS request | app → server | Remove one of my devices. | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.devices`](#e2edevices) | WS request | app → server | Public devices of people (1 to 50). | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.group_devices`](#e2egroup_devices) | WS request | app → server | Public devices of a group's members. | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.sync.pending`](#e2esyncpending) | WS request | app → server | Which devices wait for history, and which can give it. | lib/data/repositories/e2e_repository.dart |
| End-to-end encryption keys | [`e2e.sync.page`](#e2esyncpage) | WS request | app → server | A page of stored envelopes to make boxes for. | lib/data/e2e/hand_on_job.dart |
| End-to-end encryption keys | [`e2e.sync.put`](#e2esyncput) | WS request | app → server | Store boxes for a waiting device. | lib/data/e2e/hand_on_job.dart |
| End-to-end encryption keys | [`e2e.sync.done`](#e2esyncdone) | WS request | app → server | The hand-over finished. | lib/data/e2e/hand_on_job.dart |
| End-to-end encryption keys | [`e2e.sync.approved`](#e2esyncapproved) | WS request | app → server | I approved giving history to a device. | lib/data/repositories/hand_on_repository.dart |
| End-to-end encryption keys | [`e2e_devices_changed`](#e2e_devices_changed) | WS push (sd_event) | server → app | Somebody's devices changed. | lib/data/repositories/e2e_repository.dart |
| Organisations and workspaces | [`GET /api/sd/geo/countries`](#get-apisdgeocountries) | HTTP GET | app → server | Country list for sign-up. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`GET /api/sd/geo/cities`](#get-apisdgeocities) | HTTP GET | app → server | Cities of a country. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`GET /api/sd/enterprises`](#get-apisdenterprises) | HTTP GET | app → server | Search organisations. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`GET /api/sd/enterprise/{id}`](#get-apisdenterpriseid) | HTTP GET | app → server | An organisation's public page (join form rules). | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`GET /api/sd/connect/{code}`](#get-apisdconnectcode) | HTTP GET | app → server | The public card of a scanned or typed code (no session needed). | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`GET /api/sd/connect/claim/{token}`](#get-apisdconnectclaimtoken) | HTTP GET | app → server | Exchange a referrer claim token for its invite (once, 24 h). | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/join/check`](#post-apisdjoincheck) | HTTP POST | app → server | Check one step of the join form (nothing stored). | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/join`](#post-apisdjoin) | HTTP POST | app → server | Ask to join an organisation. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/register/start`](#post-apisdregisterstart) | HTTP POST | app → server | Start creating an account. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/register/verify`](#post-apisdregisterverify) | HTTP POST | app → server | Confirm the new account. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/setup/start`](#post-apisdsetupstart) | HTTP POST | app → server | Start setting up a new organisation. | lib/data/repositories/auth_repository.dart |
| Organisations and workspaces | [`POST /api/sd/setup/verify`](#post-apisdsetupverify) | HTTP POST | app → server | Create the organisation and enter it. | lib/data/repositories/auth_repository.dart |
| Forms | [`options.list`](#optionslist) | WS request | app → server | Everything I may run from the forms button. | lib/data/repositories/form_options_repository.dart |
| Forms | [`options.categories`](#optionscategories) | WS request | app → server | The categories of the Forms sheet. | lib/data/repositories/form_options_repository.dart |
| Forms | [`options_changed`](#options_changed) | WS push (sd_event) | server → app | The options changed. | lib/data/repositories/form_options_repository.dart |
| Forms | [`option.run`](#optionrun) | WS request | app → server | Press a link option. | lib/data/repositories/form_options_repository.dart |
| Forms | [`link.open`](#linkopen) | WS request | app → server | The address of a link. | lib/data/repositories/form_options_repository.dart |
| Forms | [`tstruct.get`](#tstructget) | WS request | app → server | The definition of an administrator-made form. Every per-type key: `docs/forms-json-model.md` and the sample. | lib/data/repositories/submission_repository.dart |
| Forms | [`tstruct.user.get`](#tstructuserget) | WS request | app → server | The definition of a form a person made. | lib/data/repositories/submission_repository.dart |
| Forms | [`tstruct.user.open`](#tstructuseropen) | WS request | app → server | What `#tstruct-add <name>` does first: resolve a name or caption and check the person may fill it. | lib/data/repositories/submission_repository.dart |
| Forms | [`tstructs_changed`](#tstructs_changed) | WS push (sd_event) | server → app | A form definition changed. | lib/data/repositories/smart_view_repository.dart |
| Forms | [`form.options`](#formoptions) | WS request | app → server | The choices of a `selection`, `fetch` or parameterised people field. Data-source and API sources are asked through this action too. | lib/data/repositories/form_options_repository.dart |
| Forms | [`form.inherit`](#forminherit) | WS request | app → server | The values of fields that start from a chosen record. | lib/data/repositories/form_options_repository.dart |
| Forms | [`avail.slots`](#availslots) | WS request | app → server | Days and times a person can be booked (`slot` field). | lib/data/repositories/form_options_repository.dart |
| Forms | [`isource.values`](#isourcevalues) | WS request | app → server | Values of an organisation list (`isource:<name>`) when the definition carries no options. | lib/data/repositories/form_options_repository.dart |
| Forms | [`cfg.lookups`](#cfglookups) | WS request | app → server | Organisation lists (`branches`, `departments`, ...) when the definition carries no options. | lib/data/repositories/form_options_repository.dart |
| Forms | [`globals.list`](#globalslist) | WS request | app → server | The person's login values the form logic reads (`login_*`). | lib/data/form_logic/form_logic_service.dart |
| Forms | [`globals.resolve`](#globalsresolve) | WS request | app → server | The values that need a lookup, merged over `globals.list`. | lib/data/form_logic/form_logic_service.dart |
| Forms | [`tstruct.submit`](#tstructsubmit) | WS request | app → server | Save a new record of an administrator-made form (`targetScope` other than `user`). | lib/data/repositories/submission_repository.dart |
| Forms | [`tstruct.user.submit`](#tstructusersubmit) | WS request | app → server | Save a new record of a person's form (`targetScope` `user`). | lib/data/repositories/submission_repository.dart |
| Forms | [`submissions.update`](#submissionsupdate) | WS request | app → server | Edit a record. | lib/data/repositories/submission_repository.dart |
| Forms | [`submission.resubmit`](#submissionresubmit) | WS request | app → server | Send a returned record again. | lib/data/repositories/submission_repository.dart |
| Forms | [`submissions.delete`](#submissionsdelete) | WS request | app → server | Delete a record. There is no separate cancel action. | lib/data/repositories/submission_repository.dart |
| Forms | [`POST https://places.googleapis.com/v1/places:autocomplete`](#post-httpsplacesgoogleapiscomv1placesautocomplete) | HTTP POST | app → server | Address suggestions. | lib/data/location/google_maps_api.dart |
| Forms | [`GET https://places.googleapis.com/v1/places/{placeId}`](#get-httpsplacesgoogleapiscomv1placesplaceid) | HTTP GET | app → server | A suggested place's position. | lib/data/location/google_maps_api.dart |
| Forms | [`GET https://maps.googleapis.com/maps/api/geocode/json`](#get-httpsmapsgoogleapiscommapsapigeocodejson) | HTTP GET | app → server | Address of a position. | lib/data/location/google_maps_api.dart |
| Forms | [`GET /api/sd/ocr`](#get-apisdocr) | HTTP GET | app → server | Is document reading on for this person. | lib/data/repositories/ocr_repository.dart |
| Forms | [`POST /api/sd/ocr`](#post-apisdocr) | HTTP POST | app → server | Read the text of a photo, scan or PDF. | lib/data/repositories/ocr_repository.dart |
| Forms | [`POST /api/sd/ocr/maps/list`](#post-apisdocrmapslist) | HTTP POST | app → server | The mappings the organisation remembers for a form. | lib/data/repositories/ocr_repository.dart |
| Forms | [`POST /api/sd/ocr/maps/save`](#post-apisdocrmapssave) | HTTP POST | app → server | Remember where the filled values sat on this kind of document. | lib/data/repositories/ocr_repository.dart |
| Submissions and approvals | [`submissions.list`](#submissionslist) | WS request | app → server | Records I may read: mine, or one form's. | lib/data/repositories/submission_repository.dart |
| Submissions and approvals | [`submission.get`](#submissionget) | WS request | app → server | One record. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`records.mine`](#recordsmine) | WS request | app → server | Records sent to me, raised by me or involving me. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`records.summary`](#recordssummary) | WS request | app → server | The state of up to a chunk of records, for chat cards. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.actions`](#recordactions) | WS request | app → server | The menu and state of one record. The server alone decides who may do what. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`submission.history`](#submissionhistory) | WS request | app → server | The history of a record, oldest first. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.status`](#recordstatus) | WS request | app → server | Status update of a record. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.send`](#recordsend) | WS request | app → server | Send (forward) a record to someone. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.targets`](#recordtargets) | WS request | app → server | What Send may offer now. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.people`](#recordpeople) | WS request | app → server | People a record can be sent to. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`record.thread`](#recordthread) | WS request | app → server | The conversation of a record. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`records.query`](#recordsquery) | WS request | app → server | The Inbox list: the server filters. | lib/data/repositories/inbox_repository.dart |
| Submissions and approvals | [`records.counts`](#recordscounts) | WS request | app → server | Counts per Inbox view. | lib/data/repositories/inbox_repository.dart |
| Submissions and approvals | [`records.people`](#recordspeople) | WS request | app → server | The people the Inbox filter offers. | lib/data/repositories/inbox_repository.dart |
| Submissions and approvals | [`record.card`](#recordcard) | WS request | app → server | One record as an Inbox card (a notification's "View submission"). | lib/data/repositories/inbox_repository.dart |
| Submissions and approvals | [`inbox.views.get`](#inboxviewsget) | WS request | app → server | My saved Inbox views. | lib/data/repositories/inbox_views_repository.dart |
| Submissions and approvals | [`inbox.views.save`](#inboxviewssave) | WS request | app → server | Save a view. | lib/data/repositories/inbox_views_repository.dart |
| Submissions and approvals | [`inbox.views.delete`](#inboxviewsdelete) | WS request | app → server | Delete a view. | lib/data/repositories/inbox_views_repository.dart |
| Submissions and approvals | [`inbox.views.default`](#inboxviewsdefault) | WS request | app → server | Choose the view the Inbox opens on. | lib/data/repositories/inbox_views_repository.dart |
| Submissions and approvals | [`req.list`](#reqlist) | WS request | app → server | My requests. | lib/data/repositories/approval_repository.dart |
| Submissions and approvals | [`req.team`](#reqteam) | WS request | app → server | Requests my direct reports raised (read only). | lib/data/repositories/approval_repository.dart |
| Submissions and approvals | [`req.respond`](#reqrespond) | WS request | app → server | Approve, decline or return a request. | lib/data/repositories/approval_repository.dart |
| Submissions and approvals | [`submissions_changed`](#submissions_changed) | WS push (sd_event) | server → app | A record changed. Events carry no status. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`ticket_assigned`](#ticket_assigned) | WS push (sd_event) | server → app | A record is with me now. | lib/data/repositories/ticket_repository.dart |
| Submissions and approvals | [`submission_rejected`](#submission_rejected) | WS push (sd_event) | server → app | My submission was declined or returned. | lib/data/repositories/submission_repository.dart |
| Submissions and approvals | [`submission_approved`](#submission_approved) | WS push (sd_event) | server → app | A submission was approved. | lib/data/smart_view/smart_view_commands.dart |
| Submissions and approvals | [`ai.enterprise`](#aienterprise) | WS request | app → server | The forms that can be opened as a table (the server leaves hidden fields out). | lib/data/repositories/smart_view_repository.dart |
| Submissions and approvals | [`smartview.views`](#smartviewviews) | WS request | app → server | Saved views of one source. | lib/data/repositories/sv_saved_views_repository.dart |
| Submissions and approvals | [`smartview.views.save`](#smartviewviewssave) | WS request | app → server | Replace my views of a source (read again first; there is no revision). | lib/data/repositories/sv_saved_views_repository.dart |
| Tasks and timesheets | [`task.list`](#tasklist) | WS request | app → server | Tasks. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task.get`](#taskget) | WS request | app → server | One task. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task.create`](#taskcreate) | WS request | app → server | Create a task. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task.update`](#taskupdate) | WS request | app → server | Change a task. Only changed keys. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task.send`](#tasksend) | WS request | app → server | Hand a task on. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task_assigned`](#task_assigned) | WS push (sd_event) | server → app | A task reached me. | lib/data/repositories/task_repository.dart |
| Tasks and timesheets | [`task_updated`](#task_updated) | WS push (sd_event) | server → app | A task changed. | lib/data/repositories/task_repository.dart |
| Notifications and push tokens | [`feed.summary`](#feedsummary) | WS request | app → server | Notification counts. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed.list`](#feedlist) | WS request | app → server | A page of notifications. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed.read`](#feedread) | WS request | app → server | Mark read or unread. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed.resolve`](#feedresolve) | WS request | app → server | Resolve one or all. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed.dismiss`](#feeddismiss) | WS request | app → server | Remove one. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed.clear`](#feedclear) | WS request | app → server | Remove the resolved ones. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed_item`](#feed_item) | WS push (sd_event) | server → app | A new or changed notification. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed_removed`](#feed_removed) | WS push (sd_event) | server → app | Notifications removed. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`feed_changed`](#feed_changed) | WS push (sd_event) | server → app | Read state changed. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`submission_notice`](#submission_notice) | WS push (sd_event) | server → app | Something the feed should re-read. | lib/data/repositories/feed_repository.dart |
| Notifications and push tokens | [`broadcast`](#broadcast) | WS push (sd_event) | server → app | An announcement. | lib/data/repositories/feed_repository.dart |
| Sync and offline | [`resync`](#resync) | WS push (sd_event) | server → app | The server asks for lists to be read again. | lib/data/records/record_commands.dart |
| Debug or diagnostic calls | [`GET /api/sd/version`](#get-apisdversion) | HTTP GET | app → server | Server environment and release, printed once at startup (debug and profile only). | lib/core/routes/initial_binding.dart |

## Auth and session

### `POST /api/sd/login/start`

**Name:** `POST /api/sd/login/start` (HTTP POST)  
**Purpose:** Ask for a sign-in code, or sign in at once with a remembered-device token.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `trust` | `string` | n | only when a remember token is stored for this e-mail |

```json
{"email":"<email>","trust":"<trust>"}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `sent` | `bool` | `false` = throttled |
| `retryAfter` | `int?` | seconds, when throttled |
| `expiresInSec` | `int?` | default 300 |
| `trusted` | `bool?` | `true`: signed in, no code. The body then also carries the identity keys of `login/verify` |
| `token` | `string?` | with `trusted:true` |

```json
{"sent":true,"retryAfter":0,"expiresInSec":0,"trusted":true,"token":"<token>"}
```

**Errors:** REST errors (Overview). `no_account`, `invalid`, `rate_limited` shown with the server message. A refused trusted start (any other code) is retried without `trust`. Retried on 503 / dropped connection.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.startLogin`, `silentRelogin`; sign-in screen  
**Source:** lib/data/repositories/auth_repository.dart; lib/core/network/api_endpoints.dart

### `POST /api/sd/login/verify`

**Name:** `POST /api/sd/login/verify` (HTTP POST)  
**Purpose:** Sign in with the e-mailed code.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `otp` | `string` | y |  |
| `deviceId` | `string` | y | app install id (not the E2E device id) |
| `remember` | `bool` | n | sent only as `true` (box ticked) |

```json
{"email":"<email>","otp":"<otp>","deviceId":"<deviceId>","remember":true}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `token` | `string` | Account (identity) session token |
| `expiresTs` | `int?` | epoch ms |
| `identity.email` | `string` | falls back to the typed address |
| `identity.connectumId` | `string` |  |
| `identity.name` | `string` |  |
| `identity.username` | `string` |  |
| `identity.hasPassword` | `bool` |  |
| `enterprises[].enterprise` | `string` | organisation id |
| `enterprises[].name` | `string` |  |
| `enterprises[].city` | `string` |  |
| `enterprises[].category` | `string` |  |
| `enterprises[].username` | `string` | the person's user name there |
| `enterprises[].status` | `string` | `active` when absent |
| `trust` | `string?` | only with `remember:true`; kept per e-mail in secure storage |
| `totpDue` | `bool?` | `true`: the app stops (unsupported step) |
| `mustChangePassword` | `bool?` | `true`: the app stops (unsupported step) |

```json
{"token":"<token>","expiresTs":0,"identity":{"email":"<email>","connectumId":"<connectumId>","name":"<name>","username":"<username>","hasPassword":true},"enterprises":[{"enterprise":"<enterprise>","name":"<name>","city":"<city>","category":"<category>","username":"<username>","status":"<status>"}],"trust":"<trust>","totpDue":true,"mustChangePassword":true}
```

**Errors:** REST errors (Overview). `otp_invalid` (a 401 with this code does not end the session), `otp_locked`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.verifyLogin`; code screen  
**Source:** lib/data/repositories/auth_repository.dart; lib/data/models/session_info.dart; lib/data/models/identity_info.dart

### `POST /api/sd/login/password`

**Name:** `POST /api/sd/login/password` (HTTP POST)  
**Purpose:** Sign in with a password.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `password` | `string` | y |  |
| `deviceId` | `string` | y |  |
| `remember` | `bool` | n | sent only as `true` |

```json
{"email":"<email>","password":"<password>","deviceId":"<deviceId>","remember":true}
```

**Response** (success)
Same keys as `POST /api/sd/login/verify`.

**Errors:** REST errors (Overview). `invalid_credentials` (one message for wrong or unset password), `rate_limited` (lock; offers the emailed code).  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.loginWithPassword`; password form  
**Source:** lib/data/repositories/auth_repository.dart; lib/data/api/api_messages.dart

### `POST /api/sd/enter`

**Name:** `POST /api/sd/enter` (HTTP POST)  
**Purpose:** Enter one organisation with the account session; returns the organisation session.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `enterprise` | `string` | y |  |
| `deviceId` | `string` | y |  |
| `client` | `"mobile"` | y | always `mobile` |

```json
{"enterprise":"<enterprise>","deviceId":"<deviceId>","client":"mobile"}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `token` | `string` | organisation session token (REST `Authorization` and the socket handshake) |
| `expiresTs` | `int?` | epoch ms |
| `enterprise` | `string` |  |
| `user.username` | `string` |  |
| `user.name` | `string?` | the person's name inside this organisation; stored with the organisation session and shown as the own name before the account's |
| `totpDue` | `bool?` | stops the sign-in |
| `mustChangePassword` | `bool?` | stops the sign-in |

```json
{"token":"<token>","expiresTs":0,"enterprise":"<enterprise>","user":{"username":"<username>","name":"<name>"},"totpDue":true,"mustChangePassword":true}
```

**Errors:** REST errors (Overview). `unauthenticated` clears the account session. `pending_approval`, `rejected`, `account_inactive`, `not_member`.  
**Pushes triggered (expected; not traced in server code):** The server may end this person's previous mobile session (`session_replaced`).  
**Called from:** `AuthRepository.enter`; organisation list. Bearer = account token  
**Source:** lib/data/api/api_client.dart; lib/data/repositories/auth_repository.dart

### `GET /api/sd/session`

**Name:** `GET /api/sd/session` (HTTP GET)  
**Purpose:** Check whether the stored organisation token still works, read the account mode, and keep the own organisation name current.

**Request payload**
No keys.

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `mode` | `string` | `strict` or `open`; read by the new chat sheet |
| `user.username` | `string` | a name is only stored when this is mine |
| `user.name` | `string?` | the person's name inside this organisation; stored with the session. Key absent: the stored name stays; blank: none |

```json
{"mode":"<mode>","user":{"username":"<username>","name":"<name>"}}
```

**Errors:** 401 → the usual signed-out handling. A failed name refresh keeps the stored name, silently.  
**Pushes triggered:** none noted.  
**Called from:** `OrgSessionRepository.fetch` (socket handshake error, new chat sheet) and `OrgSessionRepository.refresh` (app start after the session is restored, socket welcome, app resume while online; at most once in 60 seconds)  
**Source:** lib/data/api/api_client.dart; lib/data/repositories/org_session_repository.dart

### `POST /api/sd/logout`

**Name:** `POST /api/sd/logout` (HTTP POST)  
**Purpose:** End one session (organisation or account token).

**Request payload**
Empty JSON object `{}`; the session is the `Authorization` header.

**Response** (success)
Not read by the app.

**Errors:** Best effort: failures are logged and ignored (3 s timeout on log out).  
**Pushes triggered:** none noted.  
**Called from:** `SessionRepository.signOut`, `logOut`, `leaveCurrent`; `AuthRepository.signOutIdentity`  
**Source:** lib/data/repositories/session_repository.dart; lib/data/repositories/auth_repository.dart

### `GET /api/sd/me`

**Name:** `GET /api/sd/me` (HTTP GET)  
**Purpose:** Refresh the account: memberships and session expiry.

**Request payload**
No keys.

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `identity.connectumId` | `string` |  |
| `identity.hasPassword` | `bool` |  |
| `enterprises[].enterprise` | `string` | same item as `login/verify` |
| `enterprises[].status` | `string` |  |
| `sessionExpiresTs` | `int?` | epoch ms |

```json
{"identity":{"connectumId":"<connectumId>","hasPassword":true},"enterprises":[{"enterprise":"<enterprise>","status":"<status>"}],"sessionExpiresTs":0}
```

**Errors:** REST errors (Overview). 401 as usual.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.refreshMe` (account token)  
**Source:** lib/data/repositories/auth_repository.dart

### Passwords

### `POST /api/sd/account/password/start`

**Name:** `POST /api/sd/account/password/start` (HTTP POST)  
**Purpose:** E-mail a code that confirms setting or removing the password.

**Request payload**
Empty JSON object `{}` (account token).

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `sent` | `bool` | `false` = throttled |
| `retryAfter` | `int?` | seconds, when throttled |
| `expiresInSec` | `int?` | default 300 |

```json
{"sent":true,"retryAfter":0,"expiresInSec":0}
```

**Errors:** REST errors (Overview).   
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.startPasswordChange`; Profile > Security  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/account/password/set`

**Name:** `POST /api/sd/account/password/set` (HTTP POST)  
**Purpose:** Set or change the password.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `otp` | `string` | y |  |
| `newPassword` | `string` | y | 8 to 128 characters (server rule) |

```json
{"otp":"<otp>","newPassword":"<newPassword>"}
```

**Response** (success)
Not read by the app.

**Errors:** `otp_invalid`, `invalid` (weak), `password_reused`, `password_history_unavailable` / 503, `rate_limited` / 429.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.setPassword`  
**Source:** lib/data/repositories/auth_repository.dart; lib/data/api/api_messages.dart

### `POST /api/sd/account/password/remove`

**Name:** `POST /api/sd/account/password/remove` (HTTP POST)  
**Purpose:** Remove the password.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `otp` | `string` | y |  |

```json
{"otp":"<otp>"}
```

**Response** (success)
Not read by the app.

**Errors:** As `account/password/set`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.removePassword`  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/password/check`

**Name:** `POST /api/sd/password/check` (HTTP POST)  
**Purpose:** Does a password meet the rules (nothing stored).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `password` | `string` | y | sent exactly as typed |

```json
{"password":"<password>"}
```

**Response** (success)
Success has no keys read.

**Errors:** `invalid` is a result (the server message is shown).  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.passwordCheck`  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/password/forgot`

**Name:** `POST /api/sd/password/forgot` (HTTP POST)  
**Purpose:** E-mail a reset code.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |

```json
{"email":"<email>"}
```

**Response** (success)
The same neutral answer for every address; no keys read.

**Errors:** REST errors (Overview).   
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.passwordForgot`  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/password/reset`

**Name:** `POST /api/sd/password/reset` (HTTP POST)  
**Purpose:** Set a new password with the e-mailed code and sign in.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `otp` | `string` | y |  |
| `newPassword` | `string` | y |  |
| `deviceId` | `string` | y |  |

```json
{"email":"<email>","otp":"<otp>","newPassword":"<newPassword>","deviceId":"<deviceId>"}
```

**Response** (success)
Same keys as `POST /api/sd/login/verify`.

**Errors:** As `account/password/set`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.passwordReset`  
**Source:** lib/data/repositories/auth_repository.dart

### WebSocket session

### `/sd`

**Name:** `/sd` (WS command)  
**Purpose:** The envelope of every request/reply action: `/sd <action> <json>`.

**Request payload**
See Overview, "WebSocket request and reply". Each action below is one use of this line.

**Response** (success)
The `sd` frame (Overview).

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `SocketService.sdCall`  
**Source:** lib/data/socket/socket_service.dart; lib/core/network/ws_actions.dart

### `/quit`

**Name:** `/quit` (WS command)  
**Purpose:** Say goodbye before the app closes the socket.

**Request payload**
No keys.

```text
/quit
```

**Response** (success)
No reply awaited.

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `SocketService.stop` (sign out, organisation switch)  
**Source:** lib/data/socket/socket_service.dart

### `welcome`

**Name:** `welcome` (WS push)  
**Purpose:** The handshake succeeded.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `SocketService._handleFrame`: state online, outbox flush and every `listenOnline` reader  
**Source:** lib/data/socket/socket_service.dart

### `error`

**Name:** `error` (WS push)  
**Purpose:** A refused line. Before `welcome` it is a handshake failure.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"error"` |  |
| `text` | `string` | words; matched for `Username taken`, `Sign in to Connectum first`, `different username`, `Too many commands`, `already in the group` |
| `code` | `string?` | see Overview, chat error codes |
| `cmd` | `string?` | the command word, e.g. `react`, `setstatus` |
| `conv` | `string?` | conversation id of a refused send |
| `mid` | `string?` | `e2e_stale_devices`: the envelope id |
| `users` | `array<string>?` | `e2e_stale_devices` |
| `usage` | `string?` | `#` command usage |
| `suggestions` | `array<string>?` | `unknown_command` |

```json
{"type":"error","text":"<text>","code":"<code>","cmd":"<cmd>","conv":"<conv>","mid":"<mid>","users":["<users>"],"usage":"<usage>","suggestions":["<suggestions>"]}
```

**Handled by:** `SocketService`, `MessageRepository._onError`, `CommandReply.fromFrame`, `ProfileRepository`, `GroupRepository`  
**Source:** lib/data/socket/socket_service.dart; lib/data/repositories/message_repository.dart; lib/data/commands/command_reply.dart

### `sd`

**Name:** `sd` (WS push)  
**Purpose:** The reply to an `/sd` line (and to a custom `#` line).

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"sd"` |  |
| `action` | `string` |  |
| `reqId` | `string` | echo of the request's `reqId`; `#<name>` for a `#` line |
| `ok` | `bool` |  |
| `data` | `object?` | when `ok` |
| `error.code` | `string?` | when not `ok` |
| `error.message` | `string?` |  |
| `error.details` | `object?` |  |

```json
{"type":"sd","action":"<action>","reqId":"<reqId>","ok":true,"data":{},"error":{"code":"<code>","message":"<message>","details":{}}}
```

**Handled by:** `SocketService._handleFrame`  
**Source:** lib/data/socket/socket_service.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds.erl

### `sd_event`

**Name:** `sd_event` (WS push)  
**Purpose:** The envelope of a live push.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"sd_event"` |  |
| `event` | `string` | the names listed as `WS push (sd_event)` below |
| `data` | `object?` |  |
| `reason` | `string?` | only read for `disconnected` |

```json
{"type":"sd_event","event":"<event>","data":{},"reason":"<reason>"}
```

**Handled by:** `SocketService._handleFrame`, then every repository listener  
**Source:** lib/data/socket/socket_service.dart

### `session_replaced`

**Name:** `session_replaced` (WS push (sd_event))  
**Purpose:** This account signed in elsewhere.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `SocketService` → `SessionRepository.handleSessionReplaced`: wipe that organisation and user, sign-in screen  
**Source:** lib/data/socket/socket_service.dart; lib/data/repositories/session_repository.dart

### `session_expired`

**Name:** `session_expired` (WS push (sd_event))  
**Purpose:** The session ran out.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `SocketService` → token cleared, sign-in screen; rows and outbox stay  
**Source:** lib/data/socket/socket_service.dart

### `session_ended`

**Name:** `session_ended` (WS push (sd_event))  
**Purpose:** The server ended the session.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** as `session_expired`  
**Source:** lib/data/socket/socket_service.dart

### `connection_superseded`

**Name:** `connection_superseded` (WS push (sd_event))  
**Purpose:** Another connection of this session took over.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `SocketService` → state superseded; never retried, never silent re-login  
**Source:** lib/data/socket/socket_service.dart

### `disconnected`

**Name:** `disconnected` (WS push (sd_event))  
**Purpose:** The server is closing the connection.

**Request payload**
None (the server sends it).

**Push payload**
`reason` (string) on the event frame.

**Notes:** `account_deactivated` → sign-in screen; anything else → reconnect with backoff.  
**Handled by:** `SocketService`  
**Source:** lib/data/socket/socket_service.dart

## Profile and profile picture

### `profile.get`

**Name:** `profile.get` (WS request)  
**Purpose:** Read my private details, roles and designation.

**Request payload**
No keys.

```text
/sd profile.get {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `profile.gender` | `string` | `male`, `female`, `other`, `prefer_not_to_say` or empty; the keys are read from `profile`, or from the top level when there is no `profile` |
| `profile.dob` | `string (yyyy-mm-dd)` |  |
| `profile.address` | `string` |  |
| `profile.education` | `string` |  |
| `profile.skills` | `array<string>` |  |
| `profile.roles` | `array<string>` |  |
| `profile.designation` | `string` |  |
| `profile.role` | `string` | used when `designation` is empty |

```json
{"type":"sd","action":"profile.get","reqId":"m-1","ok":true,"data":{"profile":{"gender":"<gender>","dob":"yyyy-mm-dd","address":"<address>","education":"<education>","skills":["<skills>"],"roles":["<roles>"],"designation":"<designation>","role":"<role>"}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ProfileRepository.loadRecord`; Profile  
**Source:** lib/data/repositories/profile_repository.dart; lib/data/profile/personal_details.dart

### `profile.update`

**Name:** `profile.update` (WS request)  
**Purpose:** Change my private details. Only changed keys are sent; an emptied one is `null`.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `gender` | `string?` | n |  |
| `dob` | `string (yyyy-mm-dd)?` | n |  |
| `address` | `string?` | n |  |
| `education` | `string?` | n |  |
| `skills` | `array<string>?` | n |  |

```text
/sd profile.update {"gender":"<gender>","dob":"yyyy-mm-dd","address":"<address>","education":"<education>","skills":["<skills>"],"reqId":"m-1"}
```

**Response** (success `data`)
Same keys as `profile.get`.

**Errors:** Server message shown on the screen.  
**Pushes triggered:** none noted.  
**Called from:** `ProfileRepository.updateDetails`; Profile  
**Source:** lib/data/repositories/profile_repository.dart; lib/data/profile/personal_details.dart

### `/setstatus`

**Name:** `/setstatus` (WS command)  
**Purpose:** Set or clear my status text.

**Request payload**
`/setstatus <text>`; a bare `/setstatus` clears it (limit 140 characters in `chat.hrl`).

```text
/setstatus <text>
```

**Response** (success)
`ack` push with `cmd:"setstatus"`.

**Errors:** `error` with `cmd:"setstatus"`; `offline`, `timeout` (8 s) from the app.  
**Pushes triggered (expected; not traced in server code):** `profile`  
**Called from:** `ProfileRepository.setStatus`  
**Source:** lib/data/repositories/profile_repository.dart; lib/data/profile/status_text.dart

### `/setpresence`

**Name:** `/setpresence` (WS command)  
**Purpose:** Set my chosen presence.

**Request payload**
`/setpresence <word>`; the words are `Presence.wire`.

```text
/setpresence <presence>
```

**Response** (success)
`ack` push with `cmd:"setpresence"`.

**Errors:** As `/setstatus`.  
**Pushes triggered (expected; not traced in server code):** `profile`  
**Called from:** `ProfileRepository.setPresence`  
**Source:** lib/data/repositories/profile_repository.dart; lib/data/profile/presence.dart

### `/setavatar`

**Name:** `/setavatar` (WS command)  
**Purpose:** Make an uploaded picture my profile photo.

**Request payload**
`/setavatar <url>`; `<url>` is the `/uploads/...` answer of `POST /upload` (the app uploads `avatar.png`, `image/png`).

```text
/setavatar /uploads/<name>
```

**Response** (success)
No reply awaited.

**Errors:** `offline` when the line cannot be sent.  
**Pushes triggered (expected; not traced in server code):** `profile`  
**Called from:** `ProfilePhotoRepositoryImpl.upload`  
**Source:** lib/data/repositories/profile_photo_repository.dart

### `/removeavatar`

**Name:** `/removeavatar` (WS command)  
**Purpose:** Remove my profile photo.

**Request payload**
No keys.

```text
/removeavatar
```

**Response** (success)
No reply awaited.

**Errors:** `offline`.  
**Pushes triggered (expected; not traced in server code):** `profile`  
**Called from:** `ProfilePhotoRepositoryImpl.remove`  
**Source:** lib/data/repositories/profile_photo_repository.dart

### `ack`

**Name:** `ack` (WS push)  
**Purpose:** Yes to a profile command.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"ack"` |  |
| `cmd` | `string` | e.g. `setstatus` |
| `ok` | `bool` |  |

```json
{"type":"ack","cmd":"<cmd>","ok":true}
```

**Handled by:** `ProfileRepository._command`  
**Source:** lib/data/repositories/profile_repository.dart

### `profile`

**Name:** `profile` (WS push)  
**Purpose:** Somebody's status, presence or picture changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"profile"` |  |
| `user` | `string` |  |
| `status` | `string?` |  |
| `presence` | `string?` | missing on my own event: keep the current one |
| `avatar` | `string?` | `/uploads/...`; empty or missing removes it |

```json
{"type":"profile","user":"<user>","status":"<status>","presence":"<presence>","avatar":"<avatar>"}
```

**Handled by:** `PeopleProfiles.onEvent`, `PeopleAvatars`  
**Source:** lib/data/repositories/people_profiles.dart; lib/data/repositories/people_avatars.dart

## Contacts and presence

### `users.colleagues`

**Name:** `users.colleagues` (WS request)  
**Purpose:** One page of colleagues and connections.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `q` | `string` | n | the people repository always sends it (empty for the default list); the group screen only when typed |
| `limit` | `int` | y | 30 |
| `after` | `string` | n | the previous `next` |

```text
/sd users.colleagues {"q":"<q>","limit":0,"after":"<after>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `people[].username` | `string` | rows without one are skipped |
| `people[].name` | `string` |  |
| `people[].designation` | `string` |  |
| `people[].department` | `string` |  |
| `people[].avatar` | `string` |  |
| `people[].connected` | `bool` |  |
| `hasMore` | `bool` |  |
| `next` | `string?` |  |

```json
{"type":"sd","action":"users.colleagues","reqId":"m-1","ok":true,"data":{"people":[{"username":"<username>","name":"<name>","designation":"<designation>","department":"<department>","avatar":"<avatar>","connected":true}],"hasMore":true,"next":"<next>"}}
```

**Errors:** `rate_limited` / `busy` (read gate), `forbidden`, `password_change_required`, `bad_response` (no `people` list), `bad_json`, `internal`.  
**Pushes triggered:** none noted.  
**Called from:** `PeopleRepository.colleagues`, `GroupRepository.colleagues`; new chat, add members  
**Source:** lib/data/repositories/people_repository.dart; lib/data/repositories/group_repository.dart

### `users.search`

**Name:** `users.search` (WS request)  
**Purpose:** Find people by exact user name, e-mail or mobile number (or by text where the organisation allows it).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `q` | `string` | y | may be empty (list-field fallback) |

```text
/sd users.search {"q":"<q>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `users[].username` | `string` |  |
| `users[].name` | `string` |  |
| `users[].avatar` | `string` |  |
| `users[].designation` | `string` |  |
| `users[].department` | `string` |  |
| `users[].connected` | `bool` |  |
| `users[].canInteract` | `bool?` | `false`: messaging them is refused |

```json
{"type":"sd","action":"users.search","reqId":"m-1","ok":true,"data":{"users":[{"username":"<username>","name":"<name>","avatar":"<avatar>","designation":"<designation>","department":"<department>","connected":true,"canInteract":true}]}}
```

**Errors:** Generic. The list-field fallback also accepts `hits` or `list` in place of `users`.  
**Pushes triggered:** none noted.  
**Called from:** `PeopleRepository.search`, `GroupRepository.search`, `CommandRepository`, `FormOptionsRepository` (source `users` / `people`)  
**Source:** lib/data/repositories/people_repository.dart; lib/data/repositories/form_options_repository.dart; lib/data/repositories/command_repository.dart

### `assoc.list`

**Name:** `assoc.list` (WS request)  
**Purpose:** My connections.

**Request payload**
No keys.

```text
/sd assoc.list {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `associates[].user.username` | `string` |  |
| `associates[].user.name` | `string` |  |
| `associates[].user.designation` | `string` |  |
| `associates[].user.department` | `string` |  |
| `associates[].user.avatar` | `string` |  |

```json
{"type":"sd","action":"assoc.list","reqId":"m-1","ok":true,"data":{"associates":[{"user":{"username":"<username>","name":"<name>","designation":"<designation>","department":"<department>","avatar":"<avatar>"}}]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `PeopleRepository.connections`, `CommandRepository` (`#connections`)  
**Source:** lib/data/repositories/people_repository.dart; lib/data/repositories/command_repository.dart

### `assoc.remove`

**Name:** `assoc.remove` (WS request)  
**Purpose:** End a connection of mine.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `user` | `string` | y | user name |

```text
/sd assoc.remove {"user":"<user>","reqId":"m-1"}
```

**Response** (success `data`)
Not read by the app (the server answers `{removed:true}`, web repo origin/main: connectum/connectum-backend/src/core/sd_cmds_people.erl).

**Errors:** `not_found` (not connected), `not_allowed` (a host link): the server's words are shown and the row comes back.  
**Pushes triggered (expected; not traced in server code):** `associations_changed` to both people  
**Called from:** `ConnectionsRepository.disconnect`; chat info of a connected person  
**Source:** lib/data/repositories/connections_repository.dart

### `assoc.invite`

**Name:** `assoc.invite` (WS request)  
**Purpose:** Ask a person to connect.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `to` | `string` | y | user name |

```text
/sd assoc.invite {"to":"<to>","reqId":"m-1"}
```

**Response** (success `data`)
Not read by the app (the server answers `{request}`, web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_people.erl).

**Errors:** `invalid`, `not_found`, `already_associated`, `forbidden`, `duplicate`, `rate_limited`: each has its own words and row fix (`PeopleRepository.explain`).  
**Pushes triggered (expected; not traced in server code):** `request_created`  
**Called from:** `PeopleRepository.invite`; new chat  
**Source:** lib/data/repositories/people_repository.dart

### `connect.lookup`

**Name:** `connect.lookup` (WS request)  
**Purpose:** Who is behind a code (connects nothing).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `code` | `string` | y | the whole connect link |

```text
/sd connect.lookup {"code":"<code>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `type` | `string` | `person`, otherwise an organisation card |
| `user.name` | `string` | person |
| `user.username` | `string` | person |
| `user.designation` | `string` | person |
| `user.department` | `string` | person |
| `user.branch` | `string` | person |
| `user.branchUnavailable` | `bool?` | person |
| `connected` | `bool?` | already associates (lookup) |
| `alreadyConnected` | `bool?` | already associates (scan) |
| `branchUnavailable` | `bool?` |  |
| `enterprise` | `object?` | organisation: the keys of `GET /api/sd/connect/{code}` |

```json
{"type":"sd","action":"connect.lookup","reqId":"m-1","ok":true,"data":{"type":"<type>","user":{"name":"<name>","username":"<username>","designation":"<designation>","department":"<department>","branch":"<branch>","branchUnavailable":true},"connected":true,"alreadyConnected":true,"branchUnavailable":true,"enterprise":{}}}
```

**Errors:** `wrong_org`, `not_found`, `rate_limited` (lookup and scan share one limit).  
**Pushes triggered:** none noted.  
**Called from:** `ConnectRepository.lookup`; QR and invite screens  
**Source:** lib/data/repositories/connect_repository.dart; lib/data/models/connect_lookup.dart

### `connect.scan`

**Name:** `connect.scan` (WS request)  
**Purpose:** Connect to the person behind a code.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `code` | `string` | y | the whole connect link |

```text
/sd connect.scan {"code":"<code>","reqId":"m-1"}
```

**Response** (success `data`)
Same keys as `connect.lookup`.

**Errors:** As `connect.lookup`.  
**Pushes triggered:** none noted.  
**Called from:** `ConnectRepository.scan`  
**Source:** lib/data/repositories/connect_repository.dart

### `connect.my`

**Name:** `connect.my` (WS request)  
**Purpose:** My QR codes (person, organisation, branches).

**Request payload**
No keys.

```text
/sd connect.my {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `person.name` | `string` |  |
| `person.username` | `string` |  |
| `person.display` | `string` |  |
| `person.payload` | `string` |  |
| `person.url` | `string?` |  |
| `enterprise.name` | `string` |  |
| `enterprise.display` | `string` |  |
| `enterprise.payload` | `string` |  |
| `enterprise.url` | `string?` |  |
| `branches[].name` | `string` |  |
| `branches[].city` | `string?` |  |
| `branches[].payload` | `string` |  |
| `branches[].url` | `string?` |  |

```json
{"type":"sd","action":"connect.my","reqId":"m-1","ok":true,"data":{"person":{"name":"<name>","username":"<username>","display":"<display>","payload":"<payload>","url":"<url>"},"enterprise":{"name":"<name>","display":"<display>","payload":"<payload>","url":"<url>"},"branches":[{"name":"<name>","city":"<city>","payload":"<payload>","url":"<url>"}]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `QrRepository.load`; My QR  
**Source:** lib/data/repositories/qr_repository.dart; lib/features/qr/models/qr_models.dart

### `connect.rotate`

**Name:** `connect.rotate` (WS request)  
**Purpose:** A new personal code; the old one stops working.

**Request payload**
No keys.

```text
/sd connect.rotate {"reqId":"m-1"}
```

**Response** (success `data`)
Not read by the app (the server answers `{person}`; `connect.my` is read again).

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `QrRepository.regenerate`  
**Source:** lib/data/repositories/qr_repository.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_people.erl

### `people.cards`

**Name:** `people.cards` (WS request)  
**Purpose:** Name, designation, role and picture of user names.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `usernames` | `array<string>` | y | at most 60 |

```text
/sd people.cards {"usernames":["<usernames>"],"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `people` | `map<string, object>` | user name → `{name, designation, role, avatar}` (all string) |

```json
{"type":"sd","action":"people.cards","reqId":"m-1","ok":true,"data":{"people":{}}}
```

**Errors:** A failed batch is forgotten and asked again later.  
**Pushes triggered:** none noted.  
**Called from:** `InboxRepository.loadCards`; Inbox cards  
**Source:** lib/data/repositories/inbox_repository.dart; lib/features/inbox/models/inbox_page.dart

### `/list`

**Name:** `/list` (WS command)  
**Purpose:** Ask who is online.

**Request payload**
No keys.

```text
/list
```

**Response** (success)
`users` push.

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `PresenceRepository.refresh` (online and on resume)  
**Source:** lib/data/repositories/presence_repository.dart

### `users`

**Name:** `users` (WS push)  
**Purpose:** Who is online now.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"users"` |  |
| `list` | `array<string>` | user names; a `#users` answer may carry objects with `user` / `username` / `name` |

```json
{"type":"users","list":["<list>"]}
```

**Handled by:** `PresenceRepository`, `CommandRepository` (`#users`)  
**Source:** lib/data/repositories/presence_repository.dart; lib/data/repositories/command_repository.dart

### `presence`

**Name:** `presence` (WS push)  
**Purpose:** One person came online or left.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"presence"` |  |
| `user` | `string` |  |
| `online` | `bool` |  |

```json
{"type":"presence","user":"<user>","online":true}
```

**Handled by:** `PresenceRepository`  
**Source:** lib/data/repositories/presence_repository.dart

### `request_created`

**Name:** `request_created` (WS push (sd_event))  
**Purpose:** A request reached me (connection, approval and other kinds). Also listed under Submissions and approvals.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| (data) | `object` | the request view of `req.list` (or `{request: view}`) |

```json
{"type":"sd_event","event":"request_created","data":{"id":0,"type":"<type>","status":"pending"}}
```

**Handled by:** `ApprovalRepository.onEvent`, `PeopleRepository.linkChange`, `FeedRepository`  
**Source:** lib/data/repositories/approval_repository.dart; lib/data/repositories/people_repository.dart

### `request_resolved`

**Name:** `request_resolved` (WS push (sd_event))  
**Purpose:** A request was answered.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| (data) | `object` | the request view of `req.list` (or `{request: view}`) |

```json
{"type":"sd_event","event":"request_resolved","data":{"id":0,"type":"<type>","status":"accepted"}}
```

**Handled by:** as `request_created`  
**Source:** lib/data/repositories/approval_repository.dart

### `associations_changed`

**Name:** `associations_changed` (WS push (sd_event))  
**Purpose:** A connection of mine was added or removed. A hint only.

**Request payload**
None (the server sends it).

**Push payload**

No keys read.

```json
{"type":"sd_event","event":"associations_changed","data":{}}
```

**Handled by:** `ConnectionsRepository.onEvent` -> `assoc.list` (once per 300 ms burst)  
**Source:** lib/data/repositories/connections_repository.dart

### `membership_added`

**Name:** `membership_added` (WS push (sd_event))  
**Purpose:** A new membership was added to my account.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `data.by` | `string` | not read |

```json
{"type":"sd_event","event":"membership_added","data":{"by":"<user>"}}
```

**Handled by:** `ConnectionsRepository` -> `assoc.list`; the chat list says so and reads `options.list` again  
**Source:** lib/data/repositories/connections_repository.dart

## Chats and messages

Conversation ids: `dm:<user>`, `group:<name>`, `global`, `host:<key>`, `self`.

### Lists and conversation state

### `/conversations`

**Name:** `/conversations` (WS command)  
**Purpose:** Ask for my direct chats.

**Request payload**
No keys.

```text
/conversations
```

**Response** (success)
`conversations` push.

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository` (online)  
**Source:** lib/data/repositories/conversation_repository.dart

### `/groups`

**Name:** `/groups` (WS command)  
**Purpose:** Ask for my groups with members.

**Request payload**
No keys.

```text
/groups
```

**Response** (success)
`groups` push.

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository`, `GroupRepository.isMyGroup`  
**Source:** lib/data/repositories/conversation_repository.dart; lib/data/repositories/group_repository.dart

### `/hosts`

**Name:** `/hosts` (WS command)  
**Purpose:** Ask for host and department threads.

**Request payload**
No keys.

```text
/hosts
```

**Response** (success)
`hosts` push.

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### `conversations`

**Name:** `conversations` (WS push)  
**Purpose:** My direct chats.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"conversations"` |  |
| `list[].with` | `string` |  |
| `list[].text` | `string` | last message |
| `list[].ts` | `int` | epoch ms |
| `list[].from` | `string` |  |
| `list[].archived` | `bool` |  |
| `list[].avatar` | `string?` |  |
| `list[].e2e` | `bool?` | `text` is an envelope |
| `list[].id` | `int?` | last message id (used to open an encrypted preview) |

```json
{"type":"conversations","list":[{"with":"<with>","text":"<text>","ts":0,"from":"<from>","archived":true,"avatar":"<avatar>","e2e":true,"id":0}]}
```

**Handled by:** `ConversationRepository._onEvent`  
**Source:** lib/data/repositories/conversation_repository.dart

### `groups`

**Name:** `groups` (WS push)  
**Purpose:** My groups.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"groups"` |  |
| `list[].name` | `string` |  |
| `list[].members` | `array<string>` |  |
| `list[].owner` | `string` |  |

```json
{"type":"groups","list":[{"name":"<name>","members":["<members>"],"owner":"<owner>"}]}
```

**Handled by:** `ConversationRepository`, `GroupRepository`, `CommandRepository` (`#groups`)  
**Source:** lib/data/repositories/conversation_repository.dart; lib/data/repositories/group_repository.dart

### `hosts`

**Name:** `hosts` (WS push)  
**Purpose:** Host threads.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"hosts"` |  |
| `list[].kind` | `string` | only `department` is kept |
| `list[].key` | `string` |  |
| `list[].name` | `string` |  |

```json
{"type":"hosts","list":[{"kind":"<kind>","key":"<key>","name":"<name>"}]}
```

**Handled by:** `ConversationRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.list`

**Name:** `conv.list` (WS request)  
**Purpose:** Every conversation with unread count and positions.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `full` | `bool` | y | always `true` |

```text
/sd conv.list {"full":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversations[].kind` | `string` | `dm`, `group`, `global`; others skipped |
| `conversations[].with` | `string?` | dm |
| `conversations[].group` | `string?` | group |
| `conversations[].lastId` | `int?` |  |
| `conversations[].readId` | `int?` |  |
| `conversations[].unread` | `int` | at most 99 |
| `conversations[].unreadMore` | `bool` |  |
| `conversations[].pinned` | `bool` |  |
| `conversations[].pinnedTs` | `int?` |  |
| `conversations[].muted` | `bool` |  |
| `conversations[].archived` | `bool` |  |
| `conversations[].deliveredId` | `int?` |  |
| `conversations[].peerReadId` | `int?` | dm |
| `conversations[].peerDeliveredId` | `int?` | dm |
| `conversations[].avatar` | `string?` |  |

```json
{"type":"sd","action":"conv.list","reqId":"m-1","ok":true,"data":{"conversations":[{"kind":"<kind>","with":"<with>","group":"<group>","lastId":0,"readId":0,"unread":0,"unreadMore":true,"pinned":true,"pinnedTs":0,"muted":true,"archived":true,"deliveredId":0,"peerReadId":0,"peerDeliveredId":0,"avatar":"<avatar>"}]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.syncInbox` (online, other-device sync)  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.pin`

**Name:** `conv.pin` (WS request)  
**Purpose:** Pin a conversation (needs a connection).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |

```text
/sd conv.pin {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.pinned` | `bool` |  |
| `conversation.pinnedTs` | `int?` |  |
| `conversation.muted` | `bool` |  |

```json
{"type":"sd","action":"conv.pin","reqId":"m-1","ok":true,"data":{"conversation":{"pinned":true,"pinnedTs":0,"muted":true}}}
```

**Errors:** Server refusal shown; nothing changes locally.  
**Pushes triggered (expected; not traced in server code):** `conv_changed` to my other devices (`by`).  
**Called from:** `ConversationRepository.setPinned` / `setMuted`; chat list  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.unpin`

**Name:** `conv.unpin` (WS request)  
**Purpose:** Unpin a conversation (needs a connection).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |

```text
/sd conv.unpin {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.pinned` | `bool` |  |
| `conversation.pinnedTs` | `int?` |  |
| `conversation.muted` | `bool` |  |

```json
{"type":"sd","action":"conv.unpin","reqId":"m-1","ok":true,"data":{"conversation":{"pinned":true,"pinnedTs":0,"muted":true}}}
```

**Errors:** Server refusal shown; nothing changes locally.  
**Pushes triggered (expected; not traced in server code):** `conv_changed` to my other devices (`by`).  
**Called from:** `ConversationRepository.setPinned` / `setMuted`; chat list  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.mute`

**Name:** `conv.mute` (WS request)  
**Purpose:** Mute a conversation (needs a connection).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |

```text
/sd conv.mute {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.pinned` | `bool` |  |
| `conversation.pinnedTs` | `int?` |  |
| `conversation.muted` | `bool` |  |

```json
{"type":"sd","action":"conv.mute","reqId":"m-1","ok":true,"data":{"conversation":{"pinned":true,"pinnedTs":0,"muted":true}}}
```

**Errors:** Server refusal shown; nothing changes locally.  
**Pushes triggered (expected; not traced in server code):** `conv_changed` to my other devices (`by`).  
**Called from:** `ConversationRepository.setPinned` / `setMuted`; chat list  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.unmute`

**Name:** `conv.unmute` (WS request)  
**Purpose:** Unmute a conversation (needs a connection).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |

```text
/sd conv.unmute {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.pinned` | `bool` |  |
| `conversation.pinnedTs` | `int?` |  |
| `conversation.muted` | `bool` |  |

```json
{"type":"sd","action":"conv.unmute","reqId":"m-1","ok":true,"data":{"conversation":{"pinned":true,"pinnedTs":0,"muted":true}}}
```

**Errors:** Server refusal shown; nothing changes locally.  
**Pushes triggered (expected; not traced in server code):** `conv_changed` to my other devices (`by`).  
**Called from:** `ConversationRepository.setPinned` / `setMuted`; chat list  
**Source:** lib/data/repositories/conversation_repository.dart

### Read and delivery ticks

### `conv.read`

**Name:** `conv.read` (WS request)  
**Purpose:** Move my read position forward (debounced, kept offline).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |
| `upTo` | `int` | y | message id |

```text
/sd conv.read {"id":"<id>","upTo":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.readId` | `int?` |  |
| `conversation.unread` | `int` |  |
| `conversation.unreadMore` | `bool` |  |

```json
{"type":"sd","action":"conv.read","reqId":"m-1","ok":true,"data":{"conversation":{"readId":0,"unread":0,"unreadMore":true}}}
```

**Errors:** A connection gap keeps the position for later; any other refusal drops it.  
**Pushes triggered (expected; not traced in server code):** `receipt` to the other person (direct chats); `dm_read`; `conv_changed`.  
**Called from:** `ConversationRepository._flushRead`  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.unread`

**Name:** `conv.unread` (WS request)  
**Purpose:** "Mark as unread": the chat counts as unread from one message on, for me only.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | conversation id |
| `messageId` | `int` | y | first message that counts |

```text
/sd conv.unread {"id":"<id>","messageId":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.unread` | `int` |  |
| `conversation.unreadMore` | `bool` |  |
| `conversation.unreadFrom` | `int` | cleared by the next `conv.read` |

```json
{"type":"sd","action":"conv.unread","reqId":"m-1","ok":true,"data":{"conversation":{"unread":1,"unreadMore":false,"unreadFrom":0}}}
```

**Errors:** `invalid`, `not_found`; the old count is put back.  
**Pushes triggered:** `conversation_changed` to my devices.  
**Called from:** `ConversationRepository.markUnread`; the mark is cleared with `conv.read {id}` when the chat is opened (`clearUnreadMark`).  
**Source:** lib/data/repositories/conversation_repository.dart

### `conversation_changed`

**Name:** `conversation_changed` (WS push (sd_event))  
**Purpose:** One of my devices changed a chat's state.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `id` | `string` | conversation id |
| `change` | `string` | only `unread` is acted on: `conv.list` is read again |
| `conversation` | `object` | not read |

```json
{"type":"sd_event","event":"conversation_changed","data":{"id":"<id>","change":"unread","conversation":{}}}
```

**Handled by:** `ConversationRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.delivered`

**Name:** `conv.delivered` (WS request)  
**Purpose:** Say direct messages arrived, so the sender's second tick shows.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | `dm:<user>` |
| `upTo` | `int` | y |  |

```text
/sd conv.delivered {"id":"<id>","upTo":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation.deliveredId` | `int?` |  |

```json
{"type":"sd","action":"conv.delivered","reqId":"m-1","ok":true,"data":{"conversation":{"deliveredId":0}}}
```

**Errors:** As `conv.read`.  
**Pushes triggered (expected; not traced in server code):** `receipt` to the other person.  
**Called from:** `ConversationRepository._flushDelivered`  
**Source:** lib/data/repositories/conversation_repository.dart

### `conv.readers`

**Name:** `conv.readers` (WS request)  
**Purpose:** Who of a group read my message.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | `group:<name>` |
| `messageId` | `int` | y |  |

```text
/sd conv.readers {"id":"<id>","messageId":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `messageId` | `int` |  |
| `total` | `int` | other members |
| `readCount` | `int` |  |
| `readers[].user` | `string` |  |
| `readers[].readTs` | `int?` |  |

```json
{"type":"sd","action":"conv.readers","reqId":"m-1","ok":true,"data":{"messageId":0,"total":0,"readCount":0,"readers":[{"user":"<user>","readTs":0}]}}
```

**Errors:** `not_found`, `forbidden` (not the author), `invalid` (not a group).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.readers`; message info  
**Source:** lib/data/repositories/conversation_repository.dart; web repo origin/dev: connectum/connectum-backend/src/forms/sd_conv.erl

### `receipt`

**Name:** `receipt` (WS push (sd_event))  
**Purpose:** The other person received or read up to an id.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `conversation` | `string` | `dm:<user>` |
| `upTo` | `int` |  |
| `kind` | `string` | `read`, otherwise delivered |
| `by` | `string` |  |

```json
{"type":"sd_event","event":"receipt","data":{"conversation":"<conversation>","upTo":0,"kind":"<kind>","by":"<by>"}}
```

**Handled by:** `MessageRepository._onReceipt`  
**Source:** lib/data/repositories/message_repository.dart

### `dm_read`

**Name:** `dm_read` (WS push)  
**Purpose:** The peer read my direct messages (legacy form of `receipt`).

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"dm_read"` |  |
| `from` | `string` |  |

```json
{"type":"dm_read","from":"<from>"}
```

**Handled by:** `MessageRepository._onRead`  
**Source:** lib/data/repositories/message_repository.dart

### `conv_changed`

**Name:** `conv_changed` (WS push (sd_event))  
**Purpose:** Something of mine changed on another device.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `by` | `string` | `mobile` is ignored |

```json
{"type":"sd_event","event":"conv_changed","data":{"by":"<by>"}}
```

**Handled by:** `MessageRepository._onConvChanged` → `conv.list` and latest pages  
**Source:** lib/data/repositories/message_repository.dart

### Sending

Every direct, group, host and self send, reply is wrapped in `/c <cid>`; the global room cannot take a cid. Text of an encrypted thread is the `e2e1:{...}` envelope. Attachments are a text tag inside the message (see Files and media).

### `/c`

**Name:** `/c` (WS command)  
**Purpose:** Wrap a command with a client id so a retry is not sent twice.

**Request payload**
`/c <cid> <command>`; `<cid>` = `m-` + UUID v4. Used for `/msg`, `/groupmsg`, `/hostmsg`, `/self`, `/replydm`, `/replygroup`, `/replyself` and for `#` lines whose handler asks for it.

```text
/c <cid> /msg <username> <text>
```

**Response** (success)
The command's own ack; a repeat carries `duplicate:true`.

**Errors:** `error` `bad_cid`, `cid_unsupported`: the one in-flight send fails.  
**Pushes triggered:** none noted.  
**Called from:** `MessageRepository.wireCommand`, `CommandRepository._send`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/models/ids.dart

### `/msg`

**Name:** `/msg` (WS command)  
**Purpose:** Direct message.

**Request payload**
`/msg <username> <text>`

```text
/c <cid> /msg <username> <text>
```

**Response** (success)
`dm_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `private` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/groupmsg`

**Name:** `/groupmsg` (WS command)  
**Purpose:** Group message.

**Request payload**
`/groupmsg <group> <text>`

```text
/c <cid> /groupmsg <group> <text>
```

**Response** (success)
`group_msg_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `group_message` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/hostmsg`

**Name:** `/hostmsg` (WS command)  
**Purpose:** Message to a host / department thread (never encrypted).

**Request payload**
`/hostmsg <key> <text>`

```text
/c <cid> /hostmsg <key> <text>
```

**Response** (success)
`host_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `host_message` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/self`

**Name:** `/self` (WS command)  
**Purpose:** My Work Space note (sent encrypted when the organisation requires it).

**Request payload**
`/self <text>`

```text
/c <cid> /self <text>
```

**Response** (success)
`self_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `self_message` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/replydm`

**Name:** `/replydm` (WS command)  
**Purpose:** Reply in a direct chat.

**Request payload**
`/replydm <username> <messageId> <text>`

```text
/c <cid> /replydm <username> <messageId> <text>
```

**Response** (success)
`dm_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `private` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/replygroup`

**Name:** `/replygroup` (WS command)  
**Purpose:** Reply in a group.

**Request payload**
`/replygroup <group> <messageId> <text>`

```text
/c <cid> /replygroup <group> <messageId> <text>
```

**Response** (success)
`group_msg_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `group_message` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/replyself`

**Name:** `/replyself` (WS command)  
**Purpose:** Reply to my own note.

**Request payload**
`/replyself <messageId> <text>`

```text
/c <cid> /replyself <messageId> <text>
```

**Response** (success)
`self_ack` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `self_message` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

### `/reply`

**Name:** `/reply` (WS command)  
**Purpose:** Reply in the global room (no cid).

**Request payload**
`/reply <messageId> <text>`

```text
/reply <messageId> <text>
```

**Response** (success)
`own_message_id` push.

**Errors:** `error` with `conv` (refusal: the message fails with the server words) or an e2e code (Overview). No ack in 15 s: left pending, then reconciled by history; failed after 23 h.  
**Pushes triggered (expected; not traced in server code):** `chat` to the others.  
**Called from:** `MessageRepository` outbox flush; conversation, workspace  
**Source:** lib/data/repositories/message_repository.dart

The global room takes plain text with no command word: the line is the message itself (a text starting with `#` is sent as `#<text>`). Ack: `own_message_id`; others get `chat`.

### `/edit`

**Name:** `/edit` (WS command)  
**Purpose:** Edit my own text message (no age limit; the server judges).

**Request payload**
`/edit dm <username> <messageId> <text>`, `/edit group <group> <messageId> <text>`, `/edit global <messageId> <text>`, `/edit self <messageId> <text>`

```text
/edit dm <username> <messageId> <text>
```

**Response** (success)
`edited` / `dm_edited` / `group_edited` (self: `self_edited`).

**Errors:** `edit_denied` with `reason` `deleted`, `not_found`, `expired` (operator limit), other: old text restored, server words shown.  
**Pushes triggered (expected; not traced in server code):** The same event to everyone in the conversation.  
**Called from:** `MessageRepository`  
**Source:** lib/data/repositories/message_repository.dart

### `/delete`

**Name:** `/delete` (WS command)  
**Purpose:** Delete my message.

**Request payload**
`/delete dm <username> <messageId>`, `/delete group <group> <messageId>`, `/delete global <messageId>`, `/delete self <messageId>`

```text
/delete dm <username> <messageId>
```

**Response** (success)
`deleted` / `dm_deleted` / `group_deleted` (self: `self_deleted`).

**Errors:** `delete_denied`; no answer in 8 s = failed; offline = needs connection.  
**Pushes triggered (expected; not traced in server code):** The same event to everyone.  
**Called from:** `MessageRepository.delete`  
**Source:** lib/data/repositories/message_repository.dart

### `/react`

**Name:** `/react` (WS command)  
**Purpose:** Set, replace or remove my one reaction.

**Request payload**
`/react dm <username> <messageId> <emoji>`, `/react group <group> <messageId> <emoji>`, `/react global <messageId> <emoji>`. The same emoji again removes it.

```text
/react dm <username> <messageId> <emoji>
```

**Response** (success)
`reaction` / `dm_reaction` / `group_reaction`.

**Errors:** `error` with `cmd:"react"` or no answer in 10 s: the old list returns with a notice.  
**Pushes triggered (expected; not traced in server code):** The reaction event to everyone.  
**Called from:** `MessageRepository.react`  
**Source:** lib/data/repositories/message_repository.dart

### `/typing`

**Name:** `/typing` (WS command)  
**Purpose:** Say I am typing (throttled).

**Request payload**
`/typing dm <username>`, `/typing group <group>`, `/typing global`

```text
/typing dm <username>
```

**Response** (success)
None.

**Errors:** The generic ones (see Overview).  
**Pushes triggered (expected; not traced in server code):** `typing_dm` / `group_typing` / `typing` to the others.  
**Called from:** `ConversationController`  
**Source:** lib/features/conversation/conversation_controller.dart

### `/history`

**Name:** `/history` (WS command)  
**Purpose:** Read a page of a conversation.

**Request payload**
`/history <scope>`, `/history <scope> before <messageId>`, `/history <scope> delta <afterId> <sinceMs>` where `<scope>` is `dm <username>`, `group <group>`, `host <key>`, `global` or `self`.

```text
/history dm <username> before <messageId>
```

**Response** (success)
`history` push.

**Errors:** Waited 10 s, then given up (cache stays).  
**Pushes triggered:** none noted.  
**Called from:** `MessageRepository`  
**Source:** lib/data/repositories/message_repository.dart

### Message pushes

A message item (live and in history) has these keys; the table of each push lists what differs.

### `private`

**Name:** `private` (WS push)  
**Purpose:** A direct message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"private"` |  |
| `id` | `int` | server message id (stored as text) |
| `from` | `string` |  |
| `text` | `string` | plain text, attachment tag or `e2e1:` envelope |
| `ts` | `int` | epoch ms |
| `replyTo` | `int?` |  |
| `e2e` | `bool?` | history; live envelopes are recognised by the `e2e1:` prefix |
| `editedTs` | `int?` |  |
| `deleted` | `bool?` |  |
| `reactions` | `array<object>?` | `[{user, emoji}]`, newest first |
| `form` | `object?` | a form card, see `form_message` |

```json
{"type":"private","id":0,"from":"<from>","text":"<text>","ts":0,"replyTo":0,"e2e":true,"editedTs":0,"deleted":true,"reactions":[{}],"form":{}}
```

**Handled by:** `MessageRepository._incoming`, `TypingRepository` (ends typing)  
**Source:** lib/data/repositories/message_repository.dart

### `group_message`

**Name:** `group_message` (WS push)  
**Purpose:** A group message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_message"` |  |
| `group` | `string` |  |
| `id` | `int` | server message id (stored as text) |
| `from` | `string` |  |
| `text` | `string` | plain text, attachment tag or `e2e1:` envelope |
| `ts` | `int` | epoch ms |
| `replyTo` | `int?` |  |
| `e2e` | `bool?` | history; live envelopes are recognised by the `e2e1:` prefix |
| `editedTs` | `int?` |  |
| `deleted` | `bool?` |  |
| `reactions` | `array<object>?` | `[{user, emoji}]`, newest first |
| `form` | `object?` | a form card, see `form_message` |

```json
{"type":"group_message","group":"<group>","id":0,"from":"<from>","text":"<text>","ts":0,"replyTo":0,"e2e":true,"editedTs":0,"deleted":true,"reactions":[{}],"form":{}}
```

**Handled by:** `MessageRepository._incoming`, `TypingRepository` (ends typing)  
**Source:** lib/data/repositories/message_repository.dart

### `host_message`

**Name:** `host_message` (WS push)  
**Purpose:** A host thread message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"host_message"` |  |
| `host` | `string` |  |
| `id` | `int` | server message id (stored as text) |
| `from` | `string` |  |
| `text` | `string` | plain text, attachment tag or `e2e1:` envelope |
| `ts` | `int` | epoch ms |
| `replyTo` | `int?` |  |
| `e2e` | `bool?` | history; live envelopes are recognised by the `e2e1:` prefix |
| `editedTs` | `int?` |  |
| `deleted` | `bool?` |  |
| `reactions` | `array<object>?` | `[{user, emoji}]`, newest first |
| `form` | `object?` | a form card, see `form_message` |

```json
{"type":"host_message","host":"<host>","id":0,"from":"<from>","text":"<text>","ts":0,"replyTo":0,"e2e":true,"editedTs":0,"deleted":true,"reactions":[{}],"form":{}}
```

**Handled by:** `MessageRepository._incoming`, `TypingRepository` (ends typing)  
**Source:** lib/data/repositories/message_repository.dart

### `chat`

**Name:** `chat` (WS push)  
**Purpose:** A global room message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"chat"` |  |
| `id` | `int` | server message id (stored as text) |
| `from` | `string` |  |
| `text` | `string` | plain text, attachment tag or `e2e1:` envelope |
| `ts` | `int` | epoch ms |
| `replyTo` | `int?` |  |
| `e2e` | `bool?` | history; live envelopes are recognised by the `e2e1:` prefix |
| `editedTs` | `int?` |  |
| `deleted` | `bool?` |  |
| `reactions` | `array<object>?` | `[{user, emoji}]`, newest first |
| `form` | `object?` | a form card, see `form_message` |

```json
{"type":"chat","id":0,"from":"<from>","text":"<text>","ts":0,"replyTo":0,"e2e":true,"editedTs":0,"deleted":true,"reactions":[{}],"form":{}}
```

**Handled by:** `MessageRepository._incoming`, `TypingRepository` (ends typing)  
**Source:** lib/data/repositories/message_repository.dart

### `dm_ack`

**Name:** `dm_ack` (WS push)  
**Purpose:** Ack of a direct send or reply.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"dm_ack"` |  |
| `with` | `string` |  |
| `id` | `int` |  |
| `ts` | `int` |  |
| `status` | `string?` | `delivered` shows the second tick (direct only) |
| `cid` | `string` | matches the outbox row |
| `duplicate` | `bool?` | a normal ack of a repeat |

```json
{"type":"dm_ack","with":"<with>","id":0,"ts":0,"status":"<status>","cid":"<cid>","duplicate":true}
```

**Handled by:** `MessageRepository._ack`  
**Source:** lib/data/repositories/message_repository.dart

### `group_msg_ack`

**Name:** `group_msg_ack` (WS push)  
**Purpose:** Ack of a group send or reply.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_msg_ack"` |  |
| `group` | `string` |  |
| `id` | `int` |  |
| `ts` | `int` |  |
| `status` | `string?` | `delivered` shows the second tick (direct only) |
| `cid` | `string` | matches the outbox row |
| `duplicate` | `bool?` | a normal ack of a repeat |

```json
{"type":"group_msg_ack","group":"<group>","id":0,"ts":0,"status":"<status>","cid":"<cid>","duplicate":true}
```

**Handled by:** `MessageRepository._ack`  
**Source:** lib/data/repositories/message_repository.dart

### `host_ack`

**Name:** `host_ack` (WS push)  
**Purpose:** Ack of a host send.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"host_ack"` |  |
| `host` | `string` |  |
| `id` | `int` |  |
| `ts` | `int` |  |
| `status` | `string?` | `delivered` shows the second tick (direct only) |
| `cid` | `string` | matches the outbox row |
| `duplicate` | `bool?` | a normal ack of a repeat |

```json
{"type":"host_ack","host":"<host>","id":0,"ts":0,"status":"<status>","cid":"<cid>","duplicate":true}
```

**Handled by:** `MessageRepository._ack`  
**Source:** lib/data/repositories/message_repository.dart

### `own_message_id`

**Name:** `own_message_id` (WS push)  
**Purpose:** Ack of my global room message (no cid).

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"own_message_id"` |  |
| `id` | `int` |  |
| `ts` | `int` |  |

```json
{"type":"own_message_id","id":0,"ts":0}
```

**Handled by:** `MessageRepository._ack`  
**Source:** lib/data/repositories/message_repository.dart

### `self_message`

**Name:** `self_message` (WS push)  
**Purpose:** A note of mine (this or another device). Also arrives as an `sd_event` of the same name.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"self_message"` |  |
| `id` | `int` |  |
| `text` | `string` |  |
| `ts` | `int` |  |
| `replyTo` | `int?` |  |

```json
{"type":"self_message","id":0,"text":"<text>","ts":0,"replyTo":0}
```

**Handled by:** `MessageRepository._onSelfMessage`  
**Source:** lib/data/repositories/message_repository.dart

### `self_ack`

**Name:** `self_ack` (WS push)  
**Purpose:** Ack of my note. Also as `sd_event`.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"self_ack"` |  |
| `id` | `int` |  |
| `ts` | `int` |  |
| `cid` | `string` |  |
| `duplicate` | `bool?` |  |

```json
{"type":"self_ack","id":0,"ts":0,"cid":"<cid>","duplicate":true}
```

**Handled by:** `MessageRepository._onSelfAck`  
**Source:** lib/data/repositories/message_repository.dart

### `self_edited`

**Name:** `self_edited` (WS push)  
**Purpose:** A note was edited. Also as `sd_event`.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"self_edited"` |  |
| `messageId` | `int` |  |
| `text` | `string` |  |
| `editedTs` | `int?` |  |

```json
{"type":"self_edited","messageId":0,"text":"<text>","editedTs":0}
```

**Handled by:** `MessageRepository._onSelfEdited`  
**Source:** lib/data/repositories/message_repository.dart

### `self_deleted`

**Name:** `self_deleted` (WS push)  
**Purpose:** A note was deleted. Also as `sd_event`.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"self_deleted"` |  |
| `messageId` | `int` |  |

```json
{"type":"self_deleted","messageId":0}
```

**Handled by:** `MessageRepository._onSelfDeleted`, `MarksRepository`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/marks/mark_commands.dart

### `history`

**Name:** `history` (WS push)  
**Purpose:** A page of one conversation, oldest first.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"history"` |  |
| `scope` | `string` | `dm`, `group`, `host`, `global`, `self` |
| `with` | `string?` | dm |
| `group` | `string?` |  |
| `host` | `string?` |  |
| `list[].id` | `int` | message item (table above) |
| `list[].from` | `string` |  |
| `list[].text` | `string` |  |
| `list[].ts` | `int` |  |
| `list[].kind` | `string?` | `chat` (default), `form` |
| `list[].replyTo` | `int?` |  |
| `list[].e2e` | `bool?` |  |
| `list[].editedTs` | `int?` |  |
| `list[].deleted` | `bool?` |  |
| `list[].reactions` | `array<object>?` |  |
| `list[].form` | `object?` |  |
| `hasMore` | `bool` | read with `before` |
| `next` | `int?` | the id to page from |
| `before` | `int?` | present on an older page |
| `delta` | `bool?` | only what changed |
| `now` | `int` | server time, the next `delta` point |

```json
{"type":"history","scope":"<scope>","with":"<with>","group":"<group>","host":"<host>","list":[{"id":0,"from":"<from>","text":"<text>","ts":0,"kind":"<kind>","replyTo":0,"e2e":true,"editedTs":0,"deleted":true,"reactions":[{}],"form":{}}],"hasMore":true,"next":0,"before":0,"delta":true,"now":0}
```

**Handled by:** `MessageRepository._onHistory`  
**Source:** lib/data/repositories/message_repository.dart

### `edited`

**Name:** `edited` (WS push)  
**Purpose:** A message was edited.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"edited"` |  |
| `messageId` | `int` |  |
| `text` | `string` |  |
| `editedTs` | `int?` |  |

```json
{"type":"edited","messageId":0,"text":"<text>","editedTs":0}
```

**Handled by:** `MessageRepository._onEdited`  
**Source:** lib/data/repositories/message_repository.dart

### `dm_edited`

**Name:** `dm_edited` (WS push)  
**Purpose:** A message was edited.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"dm_edited"` |  |
| `messageId` | `int` |  |
| `text` | `string` |  |
| `editedTs` | `int?` |  |

```json
{"type":"dm_edited","messageId":0,"text":"<text>","editedTs":0}
```

**Handled by:** `MessageRepository._onEdited`  
**Source:** lib/data/repositories/message_repository.dart

### `group_edited`

**Name:** `group_edited` (WS push)  
**Purpose:** A message was edited.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_edited"` |  |
| `messageId` | `int` |  |
| `text` | `string` |  |
| `editedTs` | `int?` |  |

```json
{"type":"group_edited","messageId":0,"text":"<text>","editedTs":0}
```

**Handled by:** `MessageRepository._onEdited`  
**Source:** lib/data/repositories/message_repository.dart

### `edit_denied`

**Name:** `edit_denied` (WS push)  
**Purpose:** My edit was refused.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"edit_denied"` |  |
| `messageId` | `int` |  |
| `reason` | `string` | `deleted`, `not_found`, `expired`, other |
| `text` | `string?` | words to show |

```json
{"type":"edit_denied","messageId":0,"reason":"<reason>","text":"<text>"}
```

**Handled by:** `MessageRepository._onEditDenied`  
**Source:** lib/data/repositories/message_repository.dart

### `deleted`

**Name:** `deleted` (WS push)  
**Purpose:** A message was deleted.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"deleted"` |  |
| `messageId` | `int` |  |

```json
{"type":"deleted","messageId":0}
```

**Handled by:** `MessageRepository._setDeleted`  
**Source:** lib/data/repositories/message_repository.dart

### `dm_deleted`

**Name:** `dm_deleted` (WS push)  
**Purpose:** A message was deleted.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"dm_deleted"` |  |
| `messageId` | `int` |  |

```json
{"type":"dm_deleted","messageId":0}
```

**Handled by:** `MessageRepository._setDeleted`  
**Source:** lib/data/repositories/message_repository.dart

### `group_deleted`

**Name:** `group_deleted` (WS push)  
**Purpose:** A message was deleted.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_deleted"` |  |
| `messageId` | `int` |  |

```json
{"type":"group_deleted","messageId":0}
```

**Handled by:** `MessageRepository._setDeleted`  
**Source:** lib/data/repositories/message_repository.dart

### `delete_denied`

**Name:** `delete_denied` (WS push)  
**Purpose:** My delete was refused.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"delete_denied"` |  |
| `messageId` | `int` |  |
| `reason` | `string?` |  |

```json
{"type":"delete_denied","messageId":0,"reason":"<reason>"}
```

**Handled by:** `MessageRepository`  
**Source:** lib/data/repositories/message_repository.dart

### `reaction`

**Name:** `reaction` (WS push)  
**Purpose:** The full reaction list of a message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"reaction"` |  |
| `messageId` | `int` |  |
| `reactions[].user` | `string` |  |
| `reactions[].emoji` | `string` |  |

```json
{"type":"reaction","messageId":0,"reactions":[{"user":"<user>","emoji":"<emoji>"}]}
```

**Handled by:** `MessageRepository._onReaction`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/models/reaction.dart

### `dm_reaction`

**Name:** `dm_reaction` (WS push)  
**Purpose:** The full reaction list of a message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"dm_reaction"` |  |
| `messageId` | `int` |  |
| `reactions[].user` | `string` |  |
| `reactions[].emoji` | `string` |  |

```json
{"type":"dm_reaction","messageId":0,"reactions":[{"user":"<user>","emoji":"<emoji>"}]}
```

**Handled by:** `MessageRepository._onReaction`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/models/reaction.dart

### `group_reaction`

**Name:** `group_reaction` (WS push)  
**Purpose:** The full reaction list of a message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_reaction"` |  |
| `messageId` | `int` |  |
| `reactions[].user` | `string` |  |
| `reactions[].emoji` | `string` |  |

```json
{"type":"group_reaction","messageId":0,"reactions":[{"user":"<user>","emoji":"<emoji>"}]}
```

**Handled by:** `MessageRepository._onReaction`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/models/reaction.dart

### `typing_dm`

**Name:** `typing_dm` (WS push)  
**Purpose:** Someone types in a direct chat.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"typing_dm"` |  |
| `from` | `string` |  |

```json
{"type":"typing_dm","from":"<from>"}
```

**Handled by:** `TypingRepository`  
**Source:** lib/data/repositories/typing_repository.dart

### `group_typing`

**Name:** `group_typing` (WS push)  
**Purpose:** Someone types in a group.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_typing"` |  |
| `group` | `string` |  |
| `from` | `string` |  |

```json
{"type":"group_typing","group":"<group>","from":"<from>"}
```

**Handled by:** `TypingRepository`  
**Source:** lib/data/repositories/typing_repository.dart

### `typing`

**Name:** `typing` (WS push)  
**Purpose:** Someone types in the global room.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"typing"` |  |
| `text` | `string` | the user name |

```json
{"type":"typing","text":"<text>"}
```

**Handled by:** `TypingRepository`  
**Source:** lib/data/repositories/typing_repository.dart

### `form_message`

**Name:** `form_message` (WS push (sd_event))  
**Purpose:** A form card was posted into a conversation.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `conversation` | `string` | conversation id |
| `id` | `int` |  |
| `from` | `string` |  |
| `ts` | `int` |  |
| `text` | `string?` |  |
| `form.structure` | `string` | form name |
| `form.submissionId` | `string` | a numeric one makes a record card |
| `form.caption` | `string` |  |
| `form.fields[].name` | `string` |  |
| `form.fields[].caption` | `string` |  |
| `form.fields[].value` | `object` |  |
| `form.fields[].label` | `string?` | shown instead of `value` |
| `form.fields[].hidden` | `bool?` |  |
| `form.scope` | `string` |  |
| `form.by` | `string` |  |
| `form.forwardedBy` | `string?` |  |
| `form.result` | `object?` | a data-source result |
| `form.readonly` | `bool?` |  |
| `form.record` | `object?` | `{status, holder, claimants, completion, final, ts, by}` |

```json
{"type":"sd_event","event":"form_message","data":{"conversation":"<conversation>","id":0,"from":"<from>","ts":0,"text":"<text>","form":{"structure":"<structure>","submissionId":"<submissionId>","caption":"<caption>","fields":[{"name":"<name>","caption":"<caption>","value":{},"label":"<label>","hidden":true}],"scope":"<scope>","by":"<by>","forwardedBy":"<forwardedBy>","result":{},"readonly":true,"record":{}}}}
```

**Handled by:** `MessageRepository._onFormMessage`, `TicketRepository`  
**Source:** lib/data/repositories/message_repository.dart; lib/data/models/form_card.dart; lib/data/models/record_live.dart

### `form_message_updated`

**Name:** `form_message_updated` (WS push (sd_event))  
**Purpose:** A form card was rewritten.

**Request payload**
None (the server sends it).

**Push payload**
Same keys as `form_message`.

**Handled by:** as `form_message`  
**Source:** lib/data/repositories/message_repository.dart

### Groups and members

There is no group-info, remove-member or rename action in the app; leaving a group is the typed `#leavegroup` command.

### `/creategroup`

**Name:** `/creategroup` (WS command)  
**Purpose:** Create a group.

**Request payload**
`/creategroup <name>`

```text
/creategroup <group>
```

**Response** (success)
`group_created` push.

**Errors:** `error` without `conv` (server words). No answer: `/groups` is read to see whether it exists.  
**Pushes triggered (expected; not traced in server code):** `group_created`  
**Called from:** `GroupRepository.create`  
**Source:** lib/data/repositories/group_repository.dart

### `/addmember`

**Name:** `/addmember` (WS command)  
**Purpose:** Add one person to a group.

**Request payload**
`/addmember <group> <username>`

```text
/addmember <group> <username>
```

**Response** (success)
`group_created` (member list) or `group_invite_pending`.

**Errors:** `error`; "already in the group" counts as added.  
**Pushes triggered (expected; not traced in server code):** `added_to_group` to the person.  
**Called from:** `GroupRepository.addMember`  
**Source:** lib/data/repositories/group_repository.dart

### `group_created`

**Name:** `group_created` (WS push)  
**Purpose:** A group of mine was created or changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_created"` |  |
| `name` | `string` |  |
| `members` | `array<string>` |  |
| `owner` | `string` |  |

```json
{"type":"group_created","name":"<name>","members":["<members>"],"owner":"<owner>"}
```

**Handled by:** `ConversationRepository._upsertGroup`, `GroupRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### `added_to_group`

**Name:** `added_to_group` (WS push)  
**Purpose:** I was added to a group.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"added_to_group"` |  |
| `name` | `string` |  |
| `members` | `array<string>` |  |
| `owner` | `string` |  |

```json
{"type":"added_to_group","name":"<name>","members":["<members>"],"owner":"<owner>"}
```

**Handled by:** `ConversationRepository._upsertGroup`, `GroupRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### `group_invite_pending`

**Name:** `group_invite_pending` (WS push)  
**Purpose:** The person was invited, not added yet.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"group_invite_pending"` |  |
| `group` | `string` |  |
| `user` | `string` |  |

```json
{"type":"group_invite_pending","group":"<group>","user":"<user>"}
```

**Handled by:** `GroupRepository.addMember`, `CommandRepository`  
**Source:** lib/data/repositories/group_repository.dart

### `group_system`

**Name:** `group_system` (WS push)  
**Purpose:** A line about a group (someone was added...). Shown in the thread for this session only.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `group` | `string` | group name |
| `text` | `string` | the line |
| `ts` | `number` | optional |

```json
{"type":"group_system","group":"<group>","text":"<text>","ts":0}
```

**Handled by:** `ConversationRepository` -> thread line + `/groups`  
**Source:** lib/data/repositories/conversation_repository.dart

### `link_preview`

**Name:** `link_preview` (WS push)  
**Purpose:** The preview of a link, after its message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `messageId` | `number` |  |
| `previewUrl` | `string` |  |
| `previewTitle` | `string` |  |
| `previewDescription` | `string` |  |
| `previewImage` | `string` | stored, never fetched |

```json
{"type":"link_preview","messageId":0,"previewUrl":"<url>","previewTitle":"<title>","previewDescription":"","previewImage":""}
```

**Handled by:** `MessageRepository._onLinkPreview` -> `messages.preview_json`  
**Source:** lib/data/repositories/message_repository.dart

### `dm_link_preview`

**Name:** `dm_link_preview` (WS push)  
**Purpose:** The preview of a link, after its message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `messageId` | `number` |  |
| `previewUrl` | `string` |  |
| `previewTitle` | `string` |  |
| `previewDescription` | `string` |  |
| `previewImage` | `string` | stored, never fetched |

```json
{"type":"dm_link_preview","messageId":0,"previewUrl":"<url>","previewTitle":"<title>","previewDescription":"","previewImage":""}
```

**Handled by:** `MessageRepository._onLinkPreview` -> `messages.preview_json`  
**Source:** lib/data/repositories/message_repository.dart

### `group_link_preview`

**Name:** `group_link_preview` (WS push)  
**Purpose:** The preview of a link, after its message.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `messageId` | `number` |  |
| `previewUrl` | `string` |  |
| `previewTitle` | `string` |  |
| `previewDescription` | `string` |  |
| `previewImage` | `string` | stored, never fetched |

```json
{"type":"group_link_preview","messageId":0,"previewUrl":"<url>","previewTitle":"<title>","previewDescription":"","previewImage":""}
```

**Handled by:** `MessageRepository._onLinkPreview` -> `messages.preview_json`  
**Source:** lib/data/repositories/message_repository.dart

### `left_group`

**Name:** `left_group` (WS push)  
**Purpose:** I left a group.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"left_group"` |  |
| `text` | `string` | group name |

```json
{"type":"left_group","text":"<text>"}
```

**Handled by:** `ConversationRepository`, `CommandRepository`  
**Source:** lib/data/repositories/conversation_repository.dart

### Saved and pinned messages

Saved and pinned messages are used in direct chats, groups, the general room (save only) and My Work Space (`self`). A change is stored as a wish and shown at once; it is sent when online, and a refusal puts the old state back (`limit` shows the server's words).

### `msg.save`

**Name:** `msg.save` (WS request)  
**Purpose:** Save a message (My Work Space notes in the app).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `conv` | `string` | y | `dm:<user>`, `group:<name>`, `global` or `self` |
| `id` | `int` | y |  |

```text
/sd msg.save {"conv":"<conv>","id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `saved` | `bool` | `true`; not read |

```json
{"type":"sd","action":"msg.save","reqId":"m-1","ok":true,"data":{"saved":true}}
```

**Errors:** `not_found`, `invalid`, `limit` (500), `rate_limited`.  
**Pushes triggered (expected; not traced in server code):** `saved_changed`  
**Called from:** `MarksRepository`  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `msg.unsave`

**Name:** `msg.unsave` (WS request)  
**Purpose:** Remove from saved.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd msg.unsave {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `saved` | `bool` | `false`; not read |

```json
{"type":"sd","action":"msg.unsave","reqId":"m-1","ok":true,"data":{"saved":true}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered (expected; not traced in server code):** `saved_changed`  
**Called from:** `MarksRepository`  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `msg.saved`

**Name:** `msg.saved` (WS request)  
**Purpose:** The ids of my saved messages.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `ids` | `bool` | y | `true` |

```text
/sd msg.saved {"ids":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `ids` | `array<int>` |  |

```json
{"type":"sd","action":"msg.saved","reqId":"m-1","ok":true,"data":{"ids":[0]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `MarksRepository.refreshSaved` (`{ids:true}`) and `refreshSavedPage` (`{limit:30, offset}`: `items:[{id, conv, from, text, ts, kind, savedTs}]`, `total`)  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `msg.pin`

**Name:** `msg.pin` (WS request)  
**Purpose:** Pin a message.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `conv` | `string` | y |  |
| `id` | `int` | y |  |

```text
/sd msg.pin {"conv":"<conv>","id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `pinned` | `bool` | not read |
| `count` | `int` | not read |

```json
{"type":"sd","action":"msg.pin","reqId":"m-1","ok":true,"data":{"pinned":true,"count":0}}
```

**Errors:** `not_found`, `invalid`, `limit` (10), `rate_limited`.  
**Pushes triggered (expected; not traced in server code):** `pins_changed`  
**Called from:** `MarksRepository`  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `msg.unpin`

**Name:** `msg.unpin` (WS request)  
**Purpose:** Unpin a message.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `conv` | `string` | y |  |
| `id` | `int` | y |  |

```text
/sd msg.unpin {"conv":"<conv>","id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `pinned` | `bool` | not read |
| `count` | `int` | not read |

```json
{"type":"sd","action":"msg.unpin","reqId":"m-1","ok":true,"data":{"pinned":true,"count":0}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered (expected; not traced in server code):** `pins_changed`  
**Called from:** `MarksRepository`  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `msg.pins`

**Name:** `msg.pins` (WS request)  
**Purpose:** The pinned messages of a conversation.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `conv` | `string` | y |  |

```text
/sd msg.pins {"conv":"<conv>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `pins[].id` | `int` |  |
| `pins[].by` | `string` |  |
| `pins[].ts` | `int` |  |
| `pins[].message.text` | `string` |  |
| `max` | `int` | pin limit |

```json
{"type":"sd","action":"msg.pins","reqId":"m-1","ok":true,"data":{"pins":[{"id":0,"by":"<by>","ts":0,"message":{"text":"<text>"}}],"max":0}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `MarksRepository.refreshPins`  
**Source:** lib/data/repositories/marks_repository.dart; lib/data/marks/mark_commands.dart

### `pins_changed`

**Name:** `pins_changed` (WS push (sd_event))  
**Purpose:** Pins of a conversation changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `conv` | `string` |  |
| `id` | `int` |  |
| `pinned` | `bool` |  |
| `by` | `string` |  |
| `deleted` | `bool?` | the message was deleted for everyone: its marks go |

```json
{"type":"sd_event","event":"pins_changed","data":{"conv":"<conv>","id":0,"pinned":true,"by":"<by>","deleted":true}}
```

**Handled by:** `MarksRepository.onEvent`  
**Source:** lib/data/repositories/marks_repository.dart

### `saved_changed`

**Name:** `saved_changed` (WS push (sd_event))  
**Purpose:** A message was saved or unsaved on one of my devices.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `id` | `int` |  |
| `saved` | `bool` |  |

```json
{"type":"sd_event","event":"saved_changed","data":{"id":0,"saved":true}}
```

**Handled by:** `MarksRepository`  
**Source:** lib/data/repositories/marks_repository.dart

### Thread names

### `record.names`

**Name:** `record.names` (WS request)  
**Purpose:** Titles of record conversations, which I may rename, which are hidden from the list.

**Request payload**
No keys.

```text
/sd record.names {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `names` | `map<string, string>` | group name → title |
| `canRename` | `array<string>` |  |
| `hidden` | `array<string>` |  |

```json
{"type":"sd","action":"record.names","reqId":"m-1","ok":true,"data":{"names":{},"canRename":["<canRename>"],"hidden":["<hidden>"]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.loadRecordNames`  
**Source:** lib/data/repositories/conversation_repository.dart; lib/data/models/thread_names.dart

### `record.rename`

**Name:** `record.rename` (WS request)  
**Purpose:** Rename a record conversation.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y | record id |
| `name` | `string` | y | empty = the made title back |

```text
/sd record.rename {"id":0,"name":"<name>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `id` | `int` |  |
| `title` | `string` |  |

```json
{"type":"sd","action":"record.rename","reqId":"m-1","ok":true,"data":{"id":0,"title":"<title>"}}
```

**Errors:** The title is put back and the error shown.  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.renameRecord`  
**Source:** lib/data/repositories/conversation_repository.dart

### `care.names`

**Name:** `care.names` (WS request)  
**Purpose:** Titles of shared care threads.

**Request payload**
No keys.

```text
/sd care.names {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `names` | `map<string, string>` | user name → name |

```json
{"type":"sd","action":"care.names","reqId":"m-1","ok":true,"data":{"names":{}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.loadCareNames`  
**Source:** lib/data/repositories/conversation_repository.dart; lib/data/models/thread_names.dart

### `org.name`

**Name:** `org.name` (WS request)  
**Purpose:** The organisation's name.

**Request payload**
No keys.

```text
/sd org.name {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `name` | `string` |  |

```json
{"type":"sd","action":"org.name","reqId":"m-1","ok":true,"data":{"name":"<name>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `ConversationRepository.loadCareNames`  
**Source:** lib/data/repositories/conversation_repository.dart

### `#` commands and permissions

### `/cmds`

**Name:** `/cmds` (WS command)  
**Purpose:** The `#` command catalogue.

**Request payload**
No keys.

```text
/cmds
```

**Response** (success)
`cmd_catalog` push.

**Errors:** 8 s timeout: the kept catalogue stays. Has its own server budget (120 per 10 s).  
**Pushes triggered:** none noted.  
**Called from:** `CommandRepository`  
**Source:** lib/data/repositories/command_repository.dart; web repo origin/dev: connectum/connectum-backend/src/http/chat_web_send.erl

### `cmd_catalog`

**Name:** `cmd_catalog` (WS push)  
**Purpose:** The catalogue.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"cmd_catalog"` |  |
| `commands[].name` | `string` |  |
| `commands[].aliases` | `array<string>` |  |
| `commands[].category` | `string` |  |
| `commands[].summary` | `string` |  |
| `commands[].usage` | `string` |  |
| `commands[].args[].name` | `string` |  |
| `commands[].args[].type` | `string` | default `word` |
| `commands[].args[].required` | `bool` |  |
| `commands[].args[].values` | `array<string>` |  |
| `commands[].args[].rest` | `bool` |  |
| `commands[].args[].max` | `int?` |  |
| `commands[].reply` | `array<string>` | reply frame types |
| `commands[].available` | `bool` |  |
| `commands[].requires` | `string` | default `none` |
| `categories[].id` | `string` |  |
| `categories[].label` | `string` |  |

```json
{"type":"cmd_catalog","commands":[{"name":"<name>","aliases":["<aliases>"],"category":"<category>","summary":"<summary>","usage":"<usage>","args":[{"name":"<name>","type":"<type>","required":true,"values":["<values>"],"rest":true,"max":0}],"reply":["<reply>"],"available":true,"requires":"<requires>"}],"categories":[{"id":"<id>","label":"<label>"}]}
```

**Handled by:** `CommandRepository`  
**Source:** lib/data/repositories/command_repository.dart; lib/data/models/hash_command.dart

### `/cmdcomplete`

**Name:** `/cmdcomplete` (WS command)  
**Purpose:** Suggestions while typing a `#` line.

**Request payload**
`/cmdcomplete <json>` with `input` (string, at most 512 bytes), `page` (int), `pageSize` (int, 10), `reqId` (int).

```text
/cmdcomplete {"input":"<text>","page":1,"pageSize":10,"reqId":1}
```

**Response** (success)
`cmd_suggestions` push with the same `reqId`.

**Errors:** 5 s timeout: no suggestions.  
**Pushes triggered:** none noted.  
**Called from:** `CommandRepository._complete`  
**Source:** lib/data/repositories/command_repository.dart; lib/data/commands/command_reply.dart

### `cmd_suggestions`

**Name:** `cmd_suggestions` (WS push)  
**Purpose:** A page of suggestions.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"cmd_suggestions"` |  |
| `input` | `string` |  |
| `reqId` | `int` |  |
| `kind` | `string` | `command`, `arg`, `text`, `none` |
| `token` | `string` |  |
| `command` | `string` |  |
| `arg.name` | `string` |  |
| `arg.index` | `int` |  |
| `items[].value` | `string` |  |
| `items[].label` | `string` |  |
| `items[].hint` | `string` |  |
| `page` | `int` |  |
| `hasMore` | `bool` |  |
| `total` | `int` |  |

```json
{"type":"cmd_suggestions","input":"<input>","reqId":0,"kind":"<kind>","token":"<token>","command":"<command>","arg":{"name":"<name>","index":0},"items":[{"value":"<value>","label":"<label>","hint":"<hint>"}],"page":0,"hasMore":true,"total":0}
```

**Handled by:** `CommandRepository`  
**Source:** lib/data/commands/command_reply.dart

### `#help`

**Name:** `#help` (WS command)  
**Purpose:** Full help of one command (the only `#` line the app builds itself).

**Request payload**
`#help <name>`

```text
#help <name>
```

**Response** (success)
`cmd_help` push.

**Errors:** Falls back to the catalogue entry.  
**Pushes triggered:** none noted.  
**Called from:** `CommandRepository.detail`  
**Source:** lib/data/repositories/command_repository.dart

### `cmd_help`

**Name:** `cmd_help` (WS push)  
**Purpose:** One command in full.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `type` | `"cmd_help"` |  |
| `command` | `object?` | a catalogue entry |
| `commands` | `array<object>?` | the first is read when `command` is absent |

```json
{"type":"cmd_help","command":{},"commands":[{}]}
```

**Handled by:** `CommandRepository`  
**Source:** lib/data/repositories/command_repository.dart

Other `#` lines are what the person types: they are sent as typed (with `/c <cid>` where the handler asks). The answer is whichever frame the catalogue lists in `reply`, an `sd` frame with `reqId:"#<name>"`, or `error` (`unknown_command` with `suggestions`, `usage`, `not_connected`, `rate_limited`, `invalid_encoding`, `internal`). `#tstruct-add` is not sent: it opens the form screen (`tstruct.user.open`). Source: lib/data/repositories/command_repository.dart, lib/data/commands/command_reply.dart.

### `cmd.list`

**Name:** `cmd.list` (WS request)  
**Purpose:** The organisation's own commands.

**Request payload**
No keys.

```text
/sd cmd.list {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `commands[].name` | `string` | same entry shape as `cmd_catalog` |

```json
{"type":"sd","action":"cmd.list","reqId":"m-1","ok":true,"data":{"commands":[{"name":"<name>"}]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `CommandRepository._fetch`  
**Source:** lib/data/repositories/command_repository.dart

### `perm.mine`

**Name:** `perm.mine` (WS request)  
**Purpose:** My permissions.

**Request payload**
No keys.

```text
/sd perm.mine {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `permissions` | `array<string>` |  |
| `isAdmin` | `bool` |  |

```json
{"type":"sd","action":"perm.mine","reqId":"m-1","ok":true,"data":{"permissions":["<permissions>"],"isAdmin":true}}
```

**Errors:** `rate_limited` / `busy` (read gate).  
**Pushes triggered:** none noted.  
**Called from:** `CommandRepository._loadPermissions`  
**Source:** lib/data/repositories/command_repository.dart

### `permissions_changed`

**Name:** `permissions_changed` (WS push (sd_event))  
**Purpose:** My permissions changed.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `CommandRepository` → `perm.mine` (debounced)  
**Source:** lib/data/repositories/command_repository.dart

### `roles_changed`

**Name:** `roles_changed` (WS push (sd_event))  
**Purpose:** Roles changed.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `CommandRepository` → `perm.mine`  
**Source:** lib/data/repositories/command_repository.dart

### `org_config_changed`

**Name:** `org_config_changed` (WS push (sd_event))  
**Purpose:** Organisation configuration changed.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `CommandRepository` → `perm.mine`  
**Source:** lib/data/repositories/command_repository.dart

### AI in a chat

Never used in encrypted chats.

### `ai.agents`

**Name:** `ai.agents` (WS request)  
**Purpose:** The AI agents I may use.

**Request payload**
No keys.

```text
/sd ai.agents {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `agents[].id` | `string` |  |
| `agents[].name` | `string` |  |
| `agents[].alias` | `string` |  |
| `agents[].provider` | `string` | `anthropic`, `gemini`, anything else is treated as the OpenAI shape |
| `agents[].model` | `string` |  |
| `agents[].modelChoice` | `bool` |  |

```json
{"type":"sd","action":"ai.agents","reqId":"m-1","ok":true,"data":{"agents":[{"id":"<id>","name":"<name>","alias":"<alias>","provider":"<provider>","model":"<model>","modelChoice":true}]}}
```

**Errors:** No agents = not set up.  
**Pushes triggered:** none noted.  
**Called from:** `AiRepositoryImpl.getSetupState`  
**Source:** lib/data/ai/ai_repository_impl.dart; lib/data/ai/ai_models.dart

### `assistant.relay`

**Name:** `assistant.relay` (WS request)  
**Purpose:** Send one question to the agent's provider through the server.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `agent` | `string` | y | agent id |
| `payload` | `object` | y | the provider body (`AiRelay.payload`: anthropic `{model?, max_tokens, temperature, system, messages}`; gemini `{systemInstruction, contents, generationConfig}`; else `{model?, temperature, messages}`) |
| `timeoutMs` | `int` | y | 30000 |

```text
/sd assistant.relay {"agent":"<agent>","payload":{},"timeoutMs":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `status` | `int` | provider HTTP status |
| `body` | `object` | provider answer body |

```json
{"type":"sd","action":"assistant.relay","reqId":"m-1","ok":true,"data":{"status":0,"body":{}}}
```

**Errors:** `timeout`, `test_timeout`, `no_agent`, `no_access`, `not_found`, `no_key`, `key_unreadable`, `forbidden_address`, `rate_limited`, `too_large`, `upstream_timeout`, `upstream_unavailable`; provider `no_credit`, `bad_key` from the body. App waits 40 s.  
**Pushes triggered:** none noted.  
**Called from:** `AiRepositoryImpl`; chat AI  
**Source:** lib/data/ai/ai_repository_impl.dart; lib/data/ai/ai_relay.dart

### `care.thread`

**Name:** `care.thread` (WS request)  
**Purpose:** The care thread of a person.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `person` | `string` | y | user name |

```text
/sd care.thread {"person":"<person>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation` | `string` |  |
| `person` | `string` |  |

```json
{"type":"sd","action":"care.thread","reqId":"m-1","ok":true,"data":{"conversation":"<conversation>","person":"<person>"}}
```

**Errors:** `not_found` → "not started" / "not found".  
**Pushes triggered:** none noted.  
**Called from:** `AiRepositoryImpl.careThread`  
**Source:** lib/data/ai/ai_repository_impl.dart

### `care.summary`

**Name:** `care.summary` (WS request)  
**Purpose:** Summary, stats and team of a care thread.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `person` | `string` | y |  |

```text
/sd care.summary {"person":"<person>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `person.name` | `string` |  |
| `stats.forms` | `number` |  |
| `stats.messages` | `number` |  |
| `stats.truncated` | `bool` |  |
| `team[].username` | `string` |  |
| `team[].name` | `string` |  |
| `team[].roles` | `array<string>` |  |
| `team[].role` | `string?` |  |
| (other keys) | `object` | turned into text by `CareSummaryText` |

```json
{"type":"sd","action":"care.summary","reqId":"m-1","ok":true,"data":{"person":{"name":"<name>"},"stats":{"forms":0,"messages":0,"truncated":true},"team":[{"username":"<username>","name":"<name>","roles":["<roles>"],"role":"<role>"}]}}
```

**Errors:** As `care.thread`.  
**Pushes triggered:** none noted.  
**Called from:** `AiRepositoryImpl`  
**Source:** lib/data/ai/ai_repository_impl.dart; lib/data/ai/care_summary_text.dart

### `ai_agents_changed`

**Name:** `ai_agents_changed` (WS push (sd_event))  
**Purpose:** The AI agents changed.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `AiRepositoryImpl.onEvent`  
**Source:** lib/data/ai/ai_repository_impl.dart

## Files and media

### `POST /upload`

**Name:** `POST /upload` (HTTP POST)  
**Purpose:** Upload a chat file, an encrypted blob or a profile picture (from the server origin).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `file` | `binary (multipart)` | y | part name `file`; encrypted blob: filename `attachment.e2e`, type `application/x-connectum-e2e`; avatar: `avatar.png`, `image/png` |

```text
multipart/form-data, Authorization: Bearer <token>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `url` | `string` | `/uploads/<name>`; a blob's ends in `.e2e` |
| `type` | `string?` | MIME type |

```json
{"url":"<url>","type":"<type>"}
```

**Errors:** Body `{"error": text}`: 401, 413, 415, 429, 5xx, each with its own words. Sizes: image and audio 8 MB, document 20 MB, video 25 MB, blob 25.5 MB.  
**Pushes triggered:** none noted.  
**Called from:** `AttachmentRepository.upload`, `uploadBlob`, `ProfilePhotoRepositoryImpl.upload`  
**Source:** lib/data/repositories/attachment_repository.dart; lib/data/repositories/profile_photo_repository.dart; lib/core/network/api_endpoints.dart

### `GET /uploads/{name}`

**Name:** `GET /uploads/{name}` (HTTP GET)  
**Purpose:** Download a chat file or picture (no `Authorization` header; the random name is the secret).

**Request payload**
No keys.

**Response** (success)
The file bytes.

**Errors:** Words per failure (`AttachmentCache._fail`); an empty file is refused. Only this server's `/uploads/` paths are fetched.  
**Pushes triggered:** none noted.  
**Called from:** `AttachmentCache.fetch`; attachments, avatars  
**Source:** lib/data/attachment_cache.dart; lib/core/utils/attachment_tag.dart

**Attachment tag, decryption keys, thumbnails, save to device.** A message with a file carries a text tag built by `AttachmentTag.build` (keys in order `kind, name, size, url, type`, then `e2e` for an encrypted blob). The per-file key and IV travel inside that tag, which is itself inside the encrypted message; there is **no key or thumbnail call**: images are shown from the downloaded (and locally decrypted) file. Save and share use the system sheet on the cached file, with no server call. Source: lib/core/utils/attachment_tag.dart, lib/data/attachment_cache.dart, lib/data/repositories/attachment_repository.dart.

**Voice messages.** No call of their own: `POST /upload` (part type `audio/mp4`, filename `voice-note-<ms>.m4a`; a sealed one as the usual blob), then an ordinary message whose text is one tag. The app sends:

```text
[ATTACHMENT:{"kind":"audio","name":"Voice note (0:07)","size":"41 KB","url":"/uploads/<name>.m4a","type":"audio/mp4","dur":7}]
```

`dur` (integer seconds) is the optional key of `docs/E2E_ATTACHMENTS.md`; a sealed tag adds `e2e` after it. The web sends no `dur` and an empty `size`, and its `type` is `audio/webm`, `audio/ogg` or `audio/mp4`; the length is then read from the `(m:ss)` in `name`. No peaks and no played state travel. Audio limit 8 MB; the server takes only those three audio types. See `docs/voice-message-parity.md`.

### `POST /api/sd/files`

**Name:** `POST /api/sd/files` (HTTP POST)  
**Purpose:** Upload a file for a form field, status update or send.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string (query)` | y | the file name |
| (body) | `binary` | y | the raw bytes, `Content-Type` = the file's MIME type, `Content-Length` |

```text
POST /api/sd/files?name=<fileName>  (raw bytes), Authorization: Bearer <token>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `ok` | `bool` |  |
| `data.file.id` | `string` | what goes into `values` / `files` |
| `data.file.name` | `string` |  |
| `data.file.size` | `int` |  |

```json
{"ok":true,"data":{"file":{"id":"<id>","name":"<name>","size":0}}}
```

**Errors:** Over 10 MB refused before sending. 401/403: session ended; 413; 4xx server message (`error.message`); 60 uploads per hour per person (`rate_limited`, BE).  
**Pushes triggered:** none noted.  
**Called from:** `FormFileRepository.upload`; form file field, record actions  
**Source:** lib/data/repositories/form_file_repository.dart; lib/core/network/api_endpoints.dart

### `GET /api/sd/files/{id}`

**Name:** `GET /api/sd/files/{id}` (HTTP GET)  
**Purpose:** Download a record file.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string (path)` | y | 24-hex file id |
| `If-None-Match` | `string (header)` | n | `"<etag>"` of the kept copy |

```text
GET /api/sd/files/{id}, Authorization: Bearer <token>
```

**Response** (success)
The bytes with a strong `ETag` (64 hex). 304: keep the copy.

**Errors:** 403 / 404 delete the kept copy; a network failure shows it as possibly out of date. Error body `{error:{message}}`, `{message}` or `{error}`.  
**Pushes triggered:** none noted.  
**Called from:** `SvFileRepository`; Smart View and record files  
**Source:** lib/data/repositories/sv_file_repository.dart

### `GET /api/sd/files/{id}/link`

**Name:** `GET /api/sd/files/{id}/link` (HTTP GET)  
**Purpose:** A signed short-lived link to a record file.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string (path)` | y |  |

```text
GET /api/sd/files/{id}/link, Authorization: Bearer <token>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `data.url` | `string?` | null when the server has none (the file is then fetched); read from `data` or the top level |
| `data.expiresIn` | `int` | default 60 |
| `data.etag` | `string?` |  |

```json
{"data":{"url":"<url>","expiresIn":0,"etag":"<etag>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `SvFileRepository.link`  
**Source:** lib/data/repositories/sv_file_repository.dart

## End-to-end encryption keys

Algorithms and envelope: `mobile-handoff/e2e.md`. A device record is `{id, ecdh, sign, label, ts, seen, recovery, late}` (ecdh/sign base64url).

### `e2e.status`

**Name:** `e2e.status` (WS request)  
**Purpose:** Organisation mode, device limit and my devices.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | n | this device id |

```text
/sd e2e.status {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `mode` | `string` | `off`, `optional`, `required` |
| `maxDevices` | `int` |  |
| `devices[].id` | `string` |  |
| `devices[].ecdh` | `string` | base64url public key |
| `devices[].sign` | `string` | base64url public key |
| `devices[].label` | `string` |  |
| `devices[].ts` | `int` |  |
| `devices[].seen` | `int` |  |
| `devices[].recovery` | `bool` |  |
| `devices[].late` | `bool` |  |
| `recovery` | `bool?` |  |

```json
{"type":"sd","action":"e2e.status","reqId":"m-1","ok":true,"data":{"mode":"<mode>","maxDevices":0,"devices":[{"id":"<id>","ecdh":"<ecdh>","sign":"<sign>","label":"<label>","ts":0,"seen":0,"recovery":true,"late":true}],"recovery":true}}
```

**Errors:** Kept status stays.  
**Pushes triggered:** none noted.  
**Called from:** `E2eRepository.refreshStatus`, `EncryptionPolicy`  
**Source:** lib/data/repositories/e2e_repository.dart; lib/data/repositories/encryption_policy.dart

### `e2e.register`

**Name:** `e2e.register` (WS request)  
**Purpose:** Register this phone's public keys.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | device id |
| `ecdh` | `string` | y | base64url |
| `sign` | `string` | y | base64url |
| `label` | `string` | y |  |
| `proof` | `string` | y | signature over the registration |

```text
/sd e2e.register {"id":"<id>","ecdh":"<ecdh>","sign":"<sign>","label":"<label>","proof":"<proof>","reqId":"m-1"}
```

**Response** (success `data`)
Not read by the app (`{device}`, BE).

**Errors:** `limit` (device limit sheet), `rate_limited` (30 per hour; backoff), other refusals drop the new keys.  
**Pushes triggered (expected; not traced in server code):** `e2e_devices_changed`  
**Called from:** `E2eRepository`  
**Source:** lib/data/repositories/e2e_repository.dart; lib/data/e2e/e2e_crypto.dart; web repo origin/dev: connectum/connectum-backend/src/security/sd_e2e.erl

### `e2e.remove`

**Name:** `e2e.remove` (WS request)  
**Purpose:** Remove one of my devices.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y |  |

```text
/sd e2e.remove {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)
Not read (`{removed:true}`, BE).

**Errors:** `not_found` counts as removed.  
**Pushes triggered (expected; not traced in server code):** `e2e_devices_changed`  
**Called from:** `E2eRepository.removeDevice`  
**Source:** lib/data/repositories/e2e_repository.dart

### `e2e.devices`

**Name:** `e2e.devices` (WS request)  
**Purpose:** Public devices of people (1 to 50).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `users` | `array<string>` | y |  |

```text
/sd e2e.devices {"users":["<users>"],"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `users` | `map<string, array<object>>` | user name → device records |

```json
{"type":"sd","action":"e2e.devices","reqId":"m-1","ok":true,"data":{"users":{}}}
```

**Errors:** 600 per 600 s (BE). A failed lookup never downgrades to plain.  
**Pushes triggered:** none noted.  
**Called from:** `E2eRepository.devicesOf`, `EncryptionPolicy`  
**Source:** lib/data/repositories/e2e_repository.dart

### `e2e.group_devices`

**Name:** `e2e.group_devices` (WS request)  
**Purpose:** Public devices of a group's members.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `group` | `string` | y |  |

```text
/sd e2e.group_devices {"group":"<group>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `members` | `map<string, array<object>>` | user name → device records |

```json
{"type":"sd","action":"e2e.group_devices","reqId":"m-1","ok":true,"data":{"members":{}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `E2eRepository.groupDevices`, `EncryptionPolicy`  
**Source:** lib/data/repositories/e2e_repository.dart

### `e2e.sync.pending`

**Name:** `e2e.sync.pending` (WS request)  
**Purpose:** Which devices wait for history, and which can give it.

**Request payload**
No keys.

```text
/sd e2e.sync.pending {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `waiting[].id` | `string` |  |
| `waiting[].label` | `string` |  |
| `waiting[].ts` | `int` |  |
| `helpers[].id` | `string` |  |
| `helpers[].label` | `string` |  |

```json
{"type":"sd","action":"e2e.sync.pending","reqId":"m-1","ok":true,"data":{"waiting":[{"id":"<id>","label":"<label>","ts":0}],"helpers":[{"id":"<id>","label":"<label>"}]}}
```

**Errors:** `rate_limited`.  
**Pushes triggered:** none noted.  
**Called from:** `E2eRepository.refreshPending`, `HandOnRepository`  
**Source:** lib/data/repositories/e2e_repository.dart; lib/data/repositories/hand_on_repository.dart

### `e2e.sync.page`

**Name:** `e2e.sync.page` (WS request)  
**Purpose:** A page of stored envelopes to make boxes for.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `cursor` | `object` | n | the previous `next`, sent back as it is |

```text
/sd e2e.sync.page {"cursor":{},"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `items[].text` | `string` | `e2e1:` envelope |
| `next` | `object?` | absent or null: the end |

```json
{"type":"sd","action":"e2e.sync.page","reqId":"m-1","ok":true,"data":{"items":[{"text":"<text>"}],"next":{}}}
```

**Errors:** `invalid` (stale cursor: start over), `rate_limited` (600 per 600 s).  
**Pushes triggered:** none noted.  
**Called from:** `HandOnJob`  
**Source:** lib/data/e2e/hand_on_job.dart; lib/data/repositories/hand_on_repository.dart

### `e2e.sync.put`

**Name:** `e2e.sync.put` (WS request)  
**Purpose:** Store boxes for a waiting device.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `device` | `string` | y | target device id |
| `items[].mid` | `string` | y | envelope id |
| `items[].iv` | `string` | y | base64url |
| `items[].w` | `string` | y | base64url wrapped key |
| `items[].ek` | `string` | y | base64url ephemeral key |

```text
/sd e2e.sync.put {"device":"<device>","items":[{"mid":"<mid>","iv":"<iv>","w":"<w>","ek":"<ek>"}],"reqId":"m-1"}
```

**Response** (success `data`)
Not read (`{stored}`, BE).

**Errors:** `not_found`, `invalid`, `not_waiting`, `rate_limited` (400 per 600 s).  
**Pushes triggered:** none noted.  
**Called from:** `HandOnJob`  
**Source:** lib/data/e2e/hand_on_job.dart; lib/data/e2e/e2e_crypto.dart

### `e2e.sync.done`

**Name:** `e2e.sync.done` (WS request)  
**Purpose:** The hand-over finished.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `device` | `string` | y |  |

```text
/sd e2e.sync.done {"device":"<device>","reqId":"m-1"}
```

**Response** (success `data`)
Not read (`{done:true}`).

**Errors:** `not_found`.  
**Pushes triggered (expected; not traced in server code):** `e2e_devices_changed`  
**Called from:** `HandOnJob`  
**Source:** lib/data/e2e/hand_on_job.dart

### `e2e.sync.approved`

**Name:** `e2e.sync.approved` (WS request)  
**Purpose:** I approved giving history to a device.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `device` | `string` | y |  |

```text
/sd e2e.sync.approved {"device":"<device>","reqId":"m-1"}
```

**Response** (success `data`)
Not read (`{approved, device, ts}`, BE).

**Errors:** `not_found`, `not_waiting`, `rate_limited` (60 per 600 s).  
**Pushes triggered:** none noted.  
**Called from:** `HandOnRepository`  
**Source:** lib/data/repositories/hand_on_repository.dart

### `e2e_devices_changed`

**Name:** `e2e_devices_changed` (WS push (sd_event))  
**Purpose:** Somebody's devices changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `user` | `string` | empty: drop every cached list |

```json
{"type":"sd_event","event":"e2e_devices_changed","data":{"user":"<user>"}}
```

**Handled by:** `E2eRepository`, `HandOnRepository`  
**Source:** lib/data/repositories/e2e_repository.dart

## Organisations and workspaces

### `GET /api/sd/geo/countries`

**Name:** `GET /api/sd/geo/countries` (HTTP GET)  
**Purpose:** Country list for sign-up.

**Request payload**
No keys.

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `countries` | `array<string>` |  |

```json
{"countries":["<countries>"]}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.countries`  
**Source:** lib/data/repositories/auth_repository.dart; lib/core/network/api_endpoints.dart

### `GET /api/sd/geo/cities`

**Name:** `GET /api/sd/geo/cities` (HTTP GET)  
**Purpose:** Cities of a country.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `country` | `string (query)` | y |  |

```text
GET /api/sd/geo/cities?country=<country>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `cities` | `array<string>` |  |

```json
{"cities":["<cities>"]}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.cities`  
**Source:** lib/data/repositories/auth_repository.dart

### `GET /api/sd/enterprises`

**Name:** `GET /api/sd/enterprises` (HTTP GET)  
**Purpose:** Search organisations.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `q` | `string (query)` | y |  |

```text
GET /api/sd/enterprises?q=<query>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `enterprises[].enterprise` | `string` |  |
| `enterprises[].name` | `string` |  |
| `enterprises[].city` | `string` |  |

```json
{"enterprises":[{"enterprise":"<enterprise>","name":"<name>","city":"<city>"}]}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.search`; join  
**Source:** lib/data/repositories/auth_repository.dart

### `GET /api/sd/enterprise/{id}`

**Name:** `GET /api/sd/enterprise/{id}` (HTTP GET)  
**Purpose:** An organisation's public page (join form rules).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string (path)` | y |  |

```text
GET /api/sd/enterprise/{id}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `enterprise` | `string` |  |
| `name` | `string` |  |
| `categories` | `array<string>` |  |
| `affiliates[].name` | `string` |  |
| `affiliates[].category` | `string` |  |
| `affiliates[].branches` | `array<string>` |  |
| `onboarding` | `map<string, object>` | category → `{requiredFields: array<string>}` |
| `designationRules[].name` | `string` |  |
| `designationRules[].acrossOrg` | `bool` |  |
| `designationRules[].branches` | `array<object>` | names or `{name}` |
| `designations` | `array<object>` | used without `designationRules` |
| `branches` | `array<object>` | names or `{name}` |
| `departments` | `array<object>` | names or `{name}` |
| `employeeSignup.codeRequired` | `bool` |  |

```json
{"enterprise":"<enterprise>","name":"<name>","categories":["<categories>"],"affiliates":[{"name":"<name>","category":"<category>","branches":["<branches>"]}],"onboarding":{},"designationRules":[{"name":"<name>","acrossOrg":true,"branches":[{}]}],"designations":[{}],"branches":[{}],"departments":[{}],"employeeSignup":{"codeRequired":true}}
```

**Errors:** `not_found` → no hit.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.byId`, `publicPage`; join  
**Source:** lib/data/repositories/auth_repository.dart; lib/data/models/join_page.dart

### `GET /api/sd/connect/{code}`

**Name:** `GET /api/sd/connect/{code}` (HTTP GET)  
**Purpose:** The public card of a scanned or typed code (no session needed).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `code` | `string (path)` | y |  |
| `org` | `string (query)` | n |  |
| `branch` | `string (query)` | n |  |

```text
GET /api/sd/connect/{code}?org=<org>&branch=<branch>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `enterprise.code` | `string` |  |
| `enterprise.display` | `string` |  |
| `enterprise.name` | `string` |  |
| `enterprise.location.city` | `string` |  |
| `enterprise.location.country` | `string` |  |
| `enterprise.location.address` | `string` |  |
| `enterprise.categories` | `array<string>` |  |
| `enterprise.branch` | `string` |  |
| `enterprise.branchUnavailable` | `bool?` |  |
| `branchUnavailable` | `bool?` |  |
| `fromPersonLink` | `bool?` |  |

```json
{"enterprise":{"code":"<code>","display":"<display>","name":"<name>","location":{"city":"<city>","country":"<country>","address":"<address>"},"categories":["<categories>"],"branch":"<branch>","branchUnavailable":true},"branchUnavailable":true,"fromPersonLink":true}
```

**Errors:** `not_found`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.connectCard`  
**Source:** lib/data/repositories/auth_repository.dart; lib/data/models/connect_card.dart

### `GET /api/sd/connect/claim/{token}`

**Name:** `GET /api/sd/connect/claim/{token}` (HTTP GET)  
**Purpose:** Exchange a referrer claim token for its invite (once, 24 h).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `token` | `string (path)` | y |  |

```text
GET /api/sd/connect/claim/{token}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `code` | `string` |  |
| `org` | `string` |  |
| `branch` | `string` |  |

```json
{"code":"<code>","org":"<org>","branch":"<branch>"}
```

**Errors:** 404 / `not_found`: used or expired.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.claimInvite`; install referrer, App Clip import  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/join/check`

**Name:** `POST /api/sd/join/check` (HTTP POST)  
**Purpose:** Check one step of the join form (nothing stored).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `enterprise` | `string` | y |  |
| `isEmployee` | `bool` | n |  |
| `employeeCode` | `string` | n |  |
| `category` | `string` | n |  |
| `affiliate` | `string` | n |  |
| `affiliateBranch` | `string` | n |  |
| `mobile` | `string` | n |  |
| `username` | `string` | n |  |
| `final` | `bool` | n | details step |
| (the wanted fields) | `string` | n | the category's `requiredFields` |

```json
{"enterprise":"<enterprise>","isEmployee":true,"employeeCode":"<employeeCode>","category":"<category>","affiliate":"<affiliate>","affiliateBranch":"<affiliateBranch>","mobile":"<mobile>","username":"<username>","final":true}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `ok` | `bool?` | `false`: refused |
| `fields` | `map<string, string>?` | field → words |

```json
{"ok":true,"fields":{}}
```

**Errors:** `unauthenticated` → sign in; `rate_limited` does not block.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.joinCheck`; join steps  
**Source:** lib/data/repositories/auth_repository.dart; lib/features/connect/models/join_flow.dart

### `POST /api/sd/join`

**Name:** `POST /api/sd/join` (HTTP POST)  
**Purpose:** Ask to join an organisation.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `enterprise` | `string` | y |  |
| `connectBranch` | `string` | n | from the link |
| `name` | `string` | n |  |
| `mobile` | `string` | n |  |
| `username` | `string` | n |  |
| `isEmployee` | `bool` | y |  |
| `employeeCode` | `string` | n | claiming an existing record |
| `branch` | `string` | n | employee |
| `department` | `string` | n | employee |
| `designation` | `string` | n | employee |
| `country` | `string` | n | non-employee |
| `city` | `string` | n |  |
| `pin` | `string` | n |  |
| `affiliate` | `string` | n |  |
| `affiliateBranch` | `string` | n |  |
| `skills` | `array<string>` | n | when the category asks |

```json
{"enterprise":"<enterprise>","connectBranch":"<connectBranch>","name":"<name>","mobile":"<mobile>","username":"<username>","isEmployee":true,"employeeCode":"<employeeCode>","branch":"<branch>","department":"<department>","designation":"<designation>","country":"<country>","city":"<city>","pin":"<pin>","affiliate":"<affiliate>","affiliateBranch":"<affiliateBranch>","skills":["<skills>"]}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `status` | `string?` | `pending` → request sent |
| `nextStep` | `string?` | `approval` → request sent |
| `awaitingApprovalFrom` | `int?` | count of approvers |
| `welcome` | `string?` |  |

```json
{"status":"<status>","nextStep":"<nextStep>","awaitingApprovalFrom":0,"welcome":"<welcome>"}
```

**Errors:** `already`, `code_required`, `rate_limited`, field errors in `error.details.fields`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.join`  
**Source:** lib/data/repositories/auth_repository.dart; lib/features/connect/connect_controller.dart; lib/features/connect/models/join_flow.dart

### `POST /api/sd/register/start`

**Name:** `POST /api/sd/register/start` (HTTP POST)  
**Purpose:** Start creating an account.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `username` | `string` | y |  |
| `email` | `string` | y |  |
| `mobile` | `string` | n |  |
| `country` | `string` | n |  |
| `state` | `string` | n |  |
| `city` | `string` | n |  |

```json
{"username":"<username>","email":"<email>","mobile":"<mobile>","country":"<country>","state":"<state>","city":"<city>"}
```

**Response** (success)
No keys read.

**Errors:** `exists`, `invalid` (`details.field`), `invalid_mobile`, `rate_limited`. Retried on 503 / dropped connection.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.startRegister`  
**Source:** lib/data/repositories/auth_repository.dart; lib/features/authentication/authentication_controller.dart

### `POST /api/sd/register/verify`

**Name:** `POST /api/sd/register/verify` (HTTP POST)  
**Purpose:** Confirm the new account.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `otp` | `string` | y |  |
| `deviceId` | `string` | y |  |

```json
{"email":"<email>","otp":"<otp>","deviceId":"<deviceId>"}
```

**Response** (success)
Same keys as `POST /api/sd/login/verify`.

**Errors:** `otp_invalid`, `otp_locked`, `no_pending`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.verifyRegister`  
**Source:** lib/data/repositories/auth_repository.dart

### `POST /api/sd/setup/start`

**Name:** `POST /api/sd/setup/start` (HTTP POST)  
**Purpose:** Start setting up a new organisation.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `org` | `string` | y | organisation name |
| `name` | `string` | y | owner name |
| `email` | `string` | y |  |
| `mobile` | `string` | y |  |

```json
{"org":"<org>","name":"<name>","email":"<email>","mobile":"<mobile>"}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `sent` | `bool` | `false` = throttled |
| `retryAfter` | `int?` | seconds, when throttled |
| `expiresInSec` | `int?` | default 300 |

```json
{"sent":true,"retryAfter":0,"expiresInSec":0}
```

**Errors:** `exists`, `invalid`, `invalid_mobile`. Retried on 503 / dropped connection.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.startSetup`  
**Source:** lib/data/repositories/auth_repository.dart; lib/features/authentication/authentication_controller.dart

### `POST /api/sd/setup/verify`

**Name:** `POST /api/sd/setup/verify` (HTTP POST)  
**Purpose:** Create the organisation and enter it.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `email` | `string` | y |  |
| `otp` | `string` | y |  |
| `deviceId` | `string` | y |  |

```json
{"email":"<email>","otp":"<otp>","deviceId":"<deviceId>"}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `token` | `string` | account token |
| `identity.email` | `string` |  |
| `enterprises` | `array<object>` | as `login/verify` |
| `enterprise` | `string` |  |
| `name` | `string` |  |
| `session.token` | `string` | organisation token |
| `session.expiresTs` | `int?` |  |
| `session.enterprise` | `string` |  |
| `session.user.username` | `string` |  |
| `session.user.name` | `string?` | the person's name inside the new organisation; stored with its session and shown as the own name |
| `session.totpDue` | `bool?` |  |
| `session.mustChangePassword` | `bool?` |  |

```json
{"token":"<token>","identity":{"email":"<email>"},"enterprises":[{}],"enterprise":"<enterprise>","name":"<name>","session":{"token":"<token>","expiresTs":0,"enterprise":"<enterprise>","user":{"username":"<username>","name":"<name>"},"totpDue":true,"mustChangePassword":true}}
```

**Errors:** `otp_invalid`, `no_pending_setup`.  
**Pushes triggered:** none noted.  
**Called from:** `AuthRepository.verifySetup`  
**Source:** lib/data/repositories/auth_repository.dart

**My Work Space** has no calls of its own: it is built on the phone from `submissions.list` and `records.mine` (see Submissions and approvals), and its notes are `/self` lines. Source: lib/data/repositories/workspace_repository.dart. A workspace here is not a server object.

## Forms

The server contract is `docs/Connectum_Forms_and_Fields_for_Mobile.md`; how the app parses and draws a definition is `docs/forms-json-model.md`. Full definition shape: [form-samples/all_field_types.json](form-samples/all_field_types.json). Samples of every frame are listed at the end of this section.

### The list of forms (the Forms sheet)

### `options.list`

**Name:** `options.list` (WS request)  
**Purpose:** Everything I may run from the forms button.

**Request payload**
No keys.

```text
/sd options.list {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `options[].id` | `string` | option id |
| `options[].caption` | `string` | `target` when empty |
| `options[].type` | `string` | `data_input` = a form, `link` = a link; others are listed as unavailable |
| `options[].target` | `string` | **the form id** (`tstruct` name) of a `data_input` option |
| `options[].targetScope` | `string` | `user` (a person's form) or `admin` |
| `options[].category` | `string` | category id |
| `options[].order` | `int` |  |

```json
{"type":"sd","action":"options.list","reqId":"m-1","ok":true,"data":{"options":[{"id":"<id>","caption":"<caption>","type":"<type>","target":"<target>","targetScope":"<targetScope>","category":"<category>","order":0}]}}
```

**Errors:** The kept list stays; an error state only when nothing is kept. No icon or colour key is read on an option: the app picks them from names (`lib/core/utils/form_icons.dart`).  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.refresh`; Forms sheet  
**Source:** lib/data/repositories/form_options_repository.dart; lib/data/models/form_option.dart

### `options.categories`

**Name:** `options.categories` (WS request)  
**Purpose:** The categories of the Forms sheet.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `includeEmpty` | `bool` | y | always `true` |

```text
/sd options.categories {"includeEmpty":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `categories[].id` | `string` |  |
| `categories[].label` | `string` |  |
| `categories[].icon` | `string` |  |
| `categories[].executable` | `bool` | default true |

```json
{"type":"sd","action":"options.categories","reqId":"m-1","ok":true,"data":{"categories":[{"id":"<id>","label":"<label>","icon":"<icon>","executable":true}]}}
```

**Errors:** As `options.list`. No colour key is read.  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.refresh`  
**Source:** lib/data/repositories/form_options_repository.dart; lib/data/models/form_option.dart

### `options_changed`

**Name:** `options_changed` (WS push (sd_event))  
**Purpose:** The options changed.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `FormOptionsRepository.clearOrg`: every kept choice list goes  
**Source:** lib/data/repositories/form_options_repository.dart

### `option.run`

**Name:** `option.run` (WS request)  
**Purpose:** Press a link option.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | option id |

```text
/sd option.run {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `link.id` | `string` |  |
| `link.name` | `string` |  |
| `link.structure` | `string?` | non-empty: the app cannot open it yet |

```json
{"type":"sd","action":"option.run","reqId":"m-1","ok":true,"data":{"link":{"id":"<id>","name":"<name>","structure":"<structure>"}}}
```

**Errors:** `no_access`, `not_found`, `not_configured`, `rate_limited`, connection gap (40 s).  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.resolveLink`  
**Source:** lib/data/repositories/form_options_repository.dart

### `link.open`

**Name:** `link.open` (WS request)  
**Purpose:** The address of a link.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y | link id |

```text
/sd link.open {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `url` | `string` |  |
| `name` | `string` |  |

```json
{"type":"sd","action":"link.open","reqId":"m-1","ok":true,"data":{"url":"<url>","name":"<name>"}}
```

**Errors:** As `option.run` (20 s).  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.resolveLink`  
**Source:** lib/data/repositories/form_options_repository.dart

### Get one form definition

### `tstruct.get`

**Name:** `tstruct.get` (WS request)  
**Purpose:** The definition of an administrator-made form. Every per-type key: `docs/forms-json-model.md` and the sample.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | form id |

```text
/sd tstruct.get {"name":"all_field_types","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `tstruct.name` | `string` |  |
| `tstruct.caption` | `string` |  |
| `tstruct.fields[].name` | `string` | key in `values` |
| `tstruct.fields[].type` | `string` | `text, date, time, wholenumber, number, email, url, mobile, location, list, selection, fill, barcode, autogenerate, slot, payment, file, toggle` |
| `tstruct.fields[].caption` | `string` |  |
| `tstruct.fields[].section` | `string?` |  |
| `tstruct.sections[].name` | `string` |  |
| `tstruct.sections[].caption` | `string` |  |
| `tstruct.sections[].grid` | `bool?` |  |
| `tstruct.sections[].condition` | `object?` |  |
| `tstruct.dateFormat` | `string?` |  |
| `tstruct.hiddenFields` | `array<string>?` | treated as `hidden` on each |
| `rev` | `string` | fingerprint; a new one drops kept choice lists |

```json
(full reply: docs/form-samples/all_field_types.json)
```

**Errors:** `not_found`, `forbidden`; the kept copy is used. When the scope is unknown `tstruct.user.get` is tried first.  
**Pushes triggered:** none noted.  
**Called from:** `SubmissionRepository.definition`, `SampleForms` (debug)  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/models/form_definition.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl

### `tstruct.user.get`

**Name:** `tstruct.user.get` (WS request)  
**Purpose:** The definition of a form a person made.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | form id |

```text
/sd tstruct.user.get {"name":"<name>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `tstruct.name` | `string` |  |
| `tstruct.caption` | `string` |  |
| `tstruct.fields[].name` | `string` | key in `values` |
| `tstruct.fields[].type` | `string` | `text, date, time, wholenumber, number, email, url, mobile, location, list, selection, fill, barcode, autogenerate, slot, payment, file, toggle` |
| `tstruct.fields[].caption` | `string` |  |
| `tstruct.fields[].section` | `string?` |  |
| `tstruct.sections[].name` | `string` |  |
| `tstruct.sections[].caption` | `string` |  |
| `tstruct.sections[].grid` | `bool?` |  |
| `tstruct.sections[].condition` | `object?` |  |
| `tstruct.dateFormat` | `string?` |  |
| `tstruct.hiddenFields` | `array<string>?` | treated as `hidden` on each |
| `rev` | `string?` | read by the app; the server code sends none here (Open questions) |

```json
{"type":"sd","action":"tstruct.user.get","reqId":"m-1","ok":true,"data":{"tstruct":{"name":"<name>","caption":"<caption>","fields":[{"name":"<name>","type":"<type>","caption":"<caption>","section":"<section>"}],"sections":[{"name":"<name>","caption":"<caption>","grid":true,"condition":{}}],"dateFormat":"<dateFormat>","hiddenFields":["<hiddenFields>"]},"rev":"<rev>"}}
```

**Errors:** As `tstruct.get`.  
**Pushes triggered:** none noted.  
**Called from:** `SubmissionRepository.definition`  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/models/form_definition.dart

### `tstruct.user.open`

**Name:** `tstruct.user.open` (WS request)  
**Purpose:** What `#tstruct-add <name>` does first: resolve a name or caption and check the person may fill it.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | name or caption as typed |
| `mode` | `string` | y | `add` |

```text
/sd tstruct.user.open {"name":"<name>","mode":"<mode>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `tstruct.name` | `string` |  |
| `tstruct.caption` | `string` |  |
| `tstruct.fields[].name` | `string` | key in `values` |
| `tstruct.fields[].type` | `string` | `text, date, time, wholenumber, number, email, url, mobile, location, list, selection, fill, barcode, autogenerate, slot, payment, file, toggle` |
| `tstruct.fields[].caption` | `string` |  |
| `tstruct.fields[].section` | `string?` |  |
| `tstruct.sections[].name` | `string` |  |
| `tstruct.sections[].caption` | `string` |  |
| `tstruct.sections[].grid` | `bool?` |  |
| `tstruct.sections[].condition` | `object?` |  |
| `tstruct.dateFormat` | `string?` |  |
| `tstruct.hiddenFields` | `array<string>?` | treated as `hidden` on each |
| `rev` | `string?` | read by the app; the server code sends none here (Open questions) |
| `scope` | `string` | `admin`, anything else is read as `user` |
| `submissions` | `array<object>?` | my records of this form; not read |
| `editRecordId` | `object?` | not read |

```json
{"type":"sd","action":"tstruct.user.open","reqId":"m-1","ok":true,"data":{"tstruct":{"name":"<name>","caption":"<caption>","fields":[{"name":"<name>","type":"<type>","caption":"<caption>","section":"<section>"}],"sections":[{"name":"<name>","caption":"<caption>","grid":true,"condition":{}}],"dateFormat":"<dateFormat>","hiddenFields":["<hiddenFields>"]},"rev":"<rev>","scope":"<scope>","submissions":[{}],"editRecordId":{}}}
```

**Errors:** `not_found` (server words); offline: the kept form opens.  
**Pushes triggered:** none noted.  
**Called from:** `SubmissionRepository.openStructure`  
**Source:** lib/data/repositories/submission_repository.dart

### `tstructs_changed`

**Name:** `tstructs_changed` (WS push (sd_event))  
**Purpose:** A form definition changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `name` | `string?` | form id; empty = all |

```json
{"type":"sd_event","event":"tstructs_changed","data":{"name":"<name>"}}
```

**Handled by:** `SmartViewRepository` (sources and open tables read again)  
**Source:** lib/data/repositories/smart_view_repository.dart; lib/data/smart_view/smart_view_commands.dart

### Choices: options, data sources, API lookups, people

### `form.options`

**Name:** `form.options` (WS request)  
**Purpose:** The choices of a `selection`, `fetch` or parameterised people field. Data-source and API sources are asked through this action too.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `tstruct` | `string` | y | form id |
| `scope` | `string` | y | `user` or `admin` |
| `field` | `string` | y | field name |
| `values` | `object` | y | flat `{field: value}` the source's params read |
| `limit` | `int` | y | 500 by default; paging asks 100; a `fetch` field asks 1 |
| `offset` | `int` | n | when above 0 |
| `search` | `string` | n | typed text |
| `ifNoneMatch` | `string` | n | the kept `etag` |

```text
/sd form.options {"tstruct":"<tstruct>","scope":"<scope>","field":"<field>","values":{},"limit":0,"offset":0,"search":"<search>","ifNoneMatch":"<ifNoneMatch>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `options[].value` | `string` | what is saved (an item may be a bare string) |
| `options[].label` | `string` | what is shown |
| `columns` | `array<string>` |  |
| `rows` | `array<object>` | objects, or arrays matched to `columns` |
| `truncated` | `bool` |  |
| `waiting` | `bool` | `true`: a parent field is empty; never treated as an empty list |
| `etag` | `string` |  |
| `cacheSec` | `int` | how long a kept copy is reused; 0 = ask every time |
| `notModified` | `bool?` | with `ifNoneMatch`: keep the held list |

```json
{"type":"sd","action":"form.options","reqId":"m-1","ok":true,"data":{"options":[{"value":"<value>","label":"<label>"}],"columns":["value","label"],"rows":[{"value":"<value>","label":"<label>"}],"truncated":false,"waiting":false,"etag":"<etag>","cacheSec":0}}
```

**Errors:** `busy`, `rate_limited`, `timeout`: retried after 0.4 s, 1 s, 2.5 s (±20%); `rate_limited` also pauses the read gate. After a last `timeout` a recently kept list is shown, marked old. `forbidden`, `not_found`, `invalid`: shown on the field. A reply with neither `waiting`, `options` nor `rows` is `bad_reply`. Offline: the kept list, marked old. At most 3 slow and 8 query asks at once; the same ask is reused for 10 minutes. Request timeout 30 s.  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.fieldRows` through `OptionsLoader`; form screen  
**Source:** lib/data/repositories/form_options_repository.dart; lib/data/repositories/options_loader.dart; lib/data/models/form_option.dart

**`datasource.run`, `api.run`:** NOT SENT BY THE APP. The server has both (`web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl`); the web uses `datasource.run` for choices, the phone uses `form.options`. A field's `api` URL is never called by the phone.

**Paging keys:** requests carry `limit` / `offset` / `search`; the reply says `truncated`. There is no `next` or `total` read for choices.

### `form.inherit`

**Name:** `form.inherit` (WS request)  
**Purpose:** The values of fields that start from a chosen record.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `tstruct` | `string` | y |  |
| `scope` | `string` | y | `user` or `admin` |
| `values` | `object` | y |  |

```text
/sd form.inherit {"tstruct":"<tstruct>","scope":"<scope>","values":{},"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `values` | `object` | field → value |
| `locked` | `array<string>` | fields the person may not change |

```json
{"type":"sd","action":"form.inherit","reqId":"m-1","ok":true,"data":{"values":{},"locked":["<locked>"]}}
```

**Errors:** Any failure: nothing changes.  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.inherit`  
**Source:** lib/data/repositories/form_options_repository.dart; lib/features/forms/form_rules.dart

### `avail.slots`

**Name:** `avail.slots` (WS request)  
**Purpose:** Days and times a person can be booked (`slot` field).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `user` | `string` | y |  |
| `days` | `int` | y | 14 |

```text
/sd avail.slots {"user":"<user>","days":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `days[].date` | `string (yyyy-mm-dd)` |  |
| `days[].slots[].time` | `string (HH:MM)` |  |
| `days[].slots[].free` | `bool` |  |

```json
{"type":"sd","action":"avail.slots","reqId":"m-1","ok":true,"data":{"days":[{"date":"yyyy-mm-dd","slots":[{"time":"HH:MM","free":true}]}]}}
```

**Errors:** Any failure: no slots shown.  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.slots`  
**Source:** lib/data/repositories/form_options_repository.dart

### `isource.values`

**Name:** `isource.values` (WS request)  
**Purpose:** Values of an organisation list (`isource:<name>`) when the definition carries no options.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `key` | `string` | y | the name after `isource:` |

```text
/sd isource.values {"key":"<key>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `values` | `array<object>` | strings or `{value |

```json
{"type":"sd","action":"isource.values","reqId":"m-1","ok":true,"data":{"values":[{}]}}
```

**Errors:** `not_found`; no choices.  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.choicesFor`  
**Source:** lib/data/repositories/form_options_repository.dart; web repo origin/dev: connectum/connectum-backend/src/forms/sd_isource.erl

### `cfg.lookups`

**Name:** `cfg.lookups` (WS request)  
**Purpose:** Organisation lists (`branches`, `departments`, ...) when the definition carries no options.

**Request payload**
No keys.

```text
/sd cfg.lookups {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `branches` | `array<string>` |  |
| `departments` | `array<string>` |  |
| `designations` | `array<string>` |  |
| `categories` | `array<string>` |  |
| `affiliates[].name` | `string` |  |
| `affiliates[].category` | `string?` |  |
| `employeeFields` | `array<object>` | not read |

```json
{"type":"sd","action":"cfg.lookups","reqId":"m-1","ok":true,"data":{"branches":["<branches>"],"departments":["<departments>"],"designations":["<designations>"],"categories":["<categories>"],"affiliates":[{"name":"<name>","category":"<category>"}],"employeeFields":[{}]}}
```

**Errors:** A source with no key here gives no choices (`roles` has none: see Open questions).  
**Pushes triggered:** none noted.  
**Called from:** `FormOptionsRepository.choicesFor`  
**Source:** lib/data/repositories/form_options_repository.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl

### `globals.list`

**Name:** `globals.list` (WS request)  
**Purpose:** The person's login values the form logic reads (`login_*`).

**Request payload**
No keys.

```text
/sd globals.list {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `values` | `object` | name → value |

```json
{"type":"sd","action":"globals.list","reqId":"m-1","ok":true,"data":{"values":{}}}
```

**Errors:** The form reads them as empty.  
**Pushes triggered:** none noted.  
**Called from:** `FormLogicService.ensurePerson`  
**Source:** lib/data/form_logic/form_logic_service.dart

### `globals.resolve`

**Name:** `globals.resolve` (WS request)  
**Purpose:** The values that need a lookup, merged over `globals.list`.

**Request payload**
No keys.

```text
/sd globals.resolve {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `values` | `object` |  |

```json
{"type":"sd","action":"globals.resolve","reqId":"m-1","ok":true,"data":{"values":{}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `FormLogicService`  
**Source:** lib/data/form_logic/form_logic_service.dart

People fields take their options from the definition; a people field with `peopleQuery.params` asks `form.options`. A list with `source` `users` / `people` and no options falls back to `users.search {"q":""}`.

### Submit, edit, resubmit, delete

### `tstruct.submit`

**Name:** `tstruct.submit` (WS request)  
**Purpose:** Save a new record of an administrator-made form (`targetScope` other than `user`).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | form id |
| `values` | `object` | y | see "Value formats" |
| `chat` | `string` | n | `group:<name>` only for a form opened from a shared thread (`care-*`, `rec-*`) |
| `cid` | `string` | y | one per form screen, reused on every retry |

```text
(full frame: docs/form-samples/all_field_types.request.submit.json)
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission.id` | `int` |  |
| `submission.by` | `string` |  |
| `submission.tstruct` | `string` |  |
| `submission.ts` | `int` |  |
| `submission.values` | `object` | as the server saved them |
| `submission.status` | `string?` | e.g. `pending` |
| `recordStatus` | `string` | `saved` or `pending` (sent for approval) |
| `message` | `object?` | the posted chat card; `null` with `chat` = saved but not posted |
| `cid` | `string` |  |
| `duplicate` | `bool?` | a repeat of the same `cid`: normal success |

```json
{"type":"sd","action":"tstruct.submit","reqId":"m-1","ok":true,"data":{"submission":{"id":0,"by":"<by>","tstruct":"<tstruct>","ts":0,"values":{},"status":"<status>"},"recordStatus":"<recordStatus>","message":{},"cid":"<cid>","duplicate":true}}
```

**Errors:** `invalid_values` → each `details.fields` message under its field; kept choice lists of refused fields are dropped. `in_progress` → same `cid` again every 2 s, 5 tries. `session_expired` / `unauthenticated` → one silent sign-in, then again. `not_connected` before sending → offline, nothing queued; `timeout` / `disconnected` after sending → "couldn't confirm". With `chat`: `not_found` / `invalid` means the chat was refused. Others show the server words (`forbidden`, `submission_locked`, `rate_limited`, `busy`, `unavailable`). Timeout 30 s. Over 256 KiB is refused before sending.  
**Pushes triggered (expected; not traced in server code):** `form_message` (with `chat`, or the form's own thread), `submissions_changed`, `request_created` (approval), `feed_item`.  
**Called from:** `SubmissionRepository.send` → `FormSubmitter`; form screen  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/form_submitter.dart; lib/data/records/record_commands.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl

### `tstruct.user.submit`

**Name:** `tstruct.user.submit` (WS request)  
**Purpose:** Save a new record of a person's form (`targetScope` `user`).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | form id |
| `values` | `object` | y | see "Value formats" |
| `chat` | `string` | n | `group:<name>` only for a form opened from a shared thread (`care-*`, `rec-*`) |
| `cid` | `string` | y | one per form screen, reused on every retry |

```text
/sd tstruct.user.submit {"name":"<name>","values":{},"chat":"<chat>","cid":"<cid>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission.id` | `int` |  |
| `submission.by` | `string` |  |
| `submission.tstruct` | `string` |  |
| `submission.ts` | `int` |  |
| `submission.values` | `object` | as the server saved them |
| `submission.status` | `string?` | e.g. `pending` |
| `recordStatus` | `string` | `saved` or `pending` (sent for approval) |
| `message` | `object?` | the posted chat card; `null` with `chat` = saved but not posted |
| `cid` | `string` |  |
| `duplicate` | `bool?` | a repeat of the same `cid`: normal success |

```json
{"type":"sd","action":"tstruct.user.submit","reqId":"m-1","ok":true,"data":{"submission":{"id":0,"by":"<by>","tstruct":"<tstruct>","ts":0,"values":{},"status":"<status>"},"recordStatus":"<recordStatus>","message":{},"cid":"<cid>","duplicate":true}}
```

**Errors:** `invalid_values` → each `details.fields` message under its field; kept choice lists of refused fields are dropped. `in_progress` → same `cid` again every 2 s, 5 tries. `session_expired` / `unauthenticated` → one silent sign-in, then again. `not_connected` before sending → offline, nothing queued; `timeout` / `disconnected` after sending → "couldn't confirm". With `chat`: `not_found` / `invalid` means the chat was refused. Others show the server words (`forbidden`, `submission_locked`, `rate_limited`, `busy`, `unavailable`). Timeout 30 s. Over 256 KiB is refused before sending.  
**Pushes triggered (expected; not traced in server code):** `form_message` (with `chat`, or the form's own thread), `submissions_changed`, `request_created` (approval), `feed_item`.  
**Called from:** `SubmissionRepository.send` → `FormSubmitter`; form screen  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/form_submitter.dart; lib/data/records/record_commands.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl

### `submissions.update`

**Name:** `submissions.update` (WS request)  
**Purpose:** Edit a record.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y | record id |
| `values` | `object` | y | the FULL values, not a patch |
| `cid` | `string` | y |  |

```text
/sd submissions.update {"id":0,"values":{},"cid":"<cid>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission.id` | `int` |  |
| `submission.values` | `object` |  |
| `recordStatus` | `string?` |  |
| `cid` | `string` |  |
| `duplicate` | `bool?` |  |

```json
{"type":"sd","action":"submissions.update","reqId":"m-1","ok":true,"data":{"submission":{"id":0,"values":{}},"recordStatus":"<recordStatus>","cid":"<cid>","duplicate":true}}
```

**Errors:** `invalid_values` → each `details.fields` message under its field; kept choice lists of refused fields are dropped. `in_progress` → same `cid` again every 2 s, 5 tries. `session_expired` / `unauthenticated` → one silent sign-in, then again. `not_connected` before sending → offline, nothing queued; `timeout` / `disconnected` after sending → "couldn't confirm". With `chat`: `not_found` / `invalid` means the chat was refused. Others show the server words (`forbidden`, `submission_locked`, `rate_limited`, `busy`, `unavailable`). Timeout 30 s. Over 256 KiB is refused before sending. Also `submission_locked`, `forbidden` (not mine / not allowed).  
**Pushes triggered (expected; not traced in server code):** `submissions_changed`, `form_message_updated`.  
**Called from:** `SubmissionRepository.send` (edit)  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/form_submitter.dart

### `submission.resubmit`

**Name:** `submission.resubmit` (WS request)  
**Purpose:** Send a returned record again.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y | record id |
| `values` | `object` | y | the FULL values, not a patch |
| `cid` | `string` | y |  |

```text
/sd submission.resubmit {"id":0,"values":{},"cid":"<cid>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission.id` | `int` |  |
| `submission.values` | `object` |  |
| `recordStatus` | `string?` |  |
| `cid` | `string` |  |
| `duplicate` | `bool?` |  |

```json
{"type":"sd","action":"submission.resubmit","reqId":"m-1","ok":true,"data":{"submission":{"id":0,"values":{}},"recordStatus":"<recordStatus>","cid":"<cid>","duplicate":true}}
```

**Errors:** `invalid_values` → each `details.fields` message under its field; kept choice lists of refused fields are dropped. `in_progress` → same `cid` again every 2 s, 5 tries. `session_expired` / `unauthenticated` → one silent sign-in, then again. `not_connected` before sending → offline, nothing queued; `timeout` / `disconnected` after sending → "couldn't confirm". With `chat`: `not_found` / `invalid` means the chat was refused. Others show the server words (`forbidden`, `submission_locked`, `rate_limited`, `busy`, `unavailable`). Timeout 30 s. Over 256 KiB is refused before sending. Also `not_resubmittable` (declined, or waiting).  
**Pushes triggered (expected; not traced in server code):** `request_created`, `submissions_changed`.  
**Called from:** `SubmissionRepository.send` (resubmit)  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/form_submitter.dart

### `submissions.delete`

**Name:** `submissions.delete` (WS request)  
**Purpose:** Delete a record. There is no separate cancel action.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd submissions.delete {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)
Not read by the app (`{deleted:true}`, BE).

**Errors:** `not_found` (forgotten locally), `submission_locked`, `forbidden`, `rate_limited`; never queued.  
**Pushes triggered (expected; not traced in server code):** `submissions_changed` (`action` deleted).  
**Called from:** `SubmissionRepository.deleteSubmission`; record screen, My Submissions  
**Source:** lib/data/repositories/submission_repository.dart; web repo origin/dev: connectum/connectum-backend/src/core/sd_cmds_forms.erl

### Value formats in `values`

Built by `FormRules.toSent` (lib/features/forms/form_rules.dart). Sent: shown fields, and hidden `calc` / `fetch` / fill fields whose conditions hold. Never sent: an `autogenerate` value, an empty value, a hidden ordinary field, a field its conditions hide.

| Type | JSON | Format |
|---|---|---|
| `text`, `email`, `url`, `mobile`, `barcode`, `fill` | string | trimmed |
| `wholenumber` | int | |
| `number` | number | |
| `date` | string | yyyy-mm-dd |
| `time` | string | HH:MM |
| `slot` | string | yyyy-mm-dd HH:MM |
| `toggle` | string | `Yes` or `No` |
| `list`, `selection` | string, or array<string> with `multi` | the value, never the label |
| `file` | string, or array<string> with `multi` | ids from `POST /api/sd/files` |
| `payment` | object | `{amount: number, method?: string, status: "paid"\|"pending"}` |
| `location` | object | `{lat: number, lng: number, address?: string}` |
| grid section | array<object> under the section name | one object per row, every row in place, an untouched row `{}` |


### `invalid_values`, field by field

```json
{"type":"sd","action":"tstruct.submit","reqId":"m-2","ok":false,"error":{"code":"invalid_values","message":"Some fields need attention.","details":{"fields":{"<field>":"<message>","<gridSection>.<row>.<field>":"<message>"}}}}
```

Keys are a field name, a section name, or `section.row.field` (rows from 0). Parsed by `FormRules.serverErrors`. Source: lib/features/forms/form_rules.dart, web repo origin/dev: connectum/connectum-backend/src/forms/sd_config.erl.

### Punch In

The definition in [punch_in.json](form-samples/punch_in.json) is **ACTUAL** (web test fixture, an older shape without the key field). [punch_in_RECONSTRUCTED.json](form-samples/punch_in_RECONSTRUCTED.json) is **RECONSTRUCTED, not actual data** and is the only one with the "only one allowed" key field. Whether Punch In is an administrator or a person's form on your server is NOT FOUND IN CODE; the samples show the administrator actions.

#### Punch In: get the definition

**Name:** `tstruct.get` (WS request)  
**Purpose:** Load Punch In.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | `punch_in` |

```text
/sd tstruct.get {"name":"punch_in","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `tstruct.name` | `string` |  |
| `tstruct.caption` | `string` |  |
| `tstruct.fields[].name` | `string` | key in `values` |
| `tstruct.fields[].type` | `string` | `text, date, time, wholenumber, number, email, url, mobile, location, list, selection, fill, barcode, autogenerate, slot, payment, file, toggle` |
| `tstruct.fields[].caption` | `string` |  |
| `tstruct.fields[].section` | `string?` |  |
| `tstruct.sections[].name` | `string` |  |
| `tstruct.sections[].caption` | `string` |  |
| `tstruct.sections[].grid` | `bool?` |  |
| `tstruct.sections[].condition` | `object?` |  |
| `tstruct.dateFormat` | `string?` |  |
| `tstruct.hiddenFields` | `array<string>?` | treated as `hidden` on each |
| `rev` | `string` | fingerprint; a new one drops kept choice lists |

```json
(ACTUAL: docs/form-samples/punch_in.response.get.json)
```

**Errors:** As `tstruct.get`.  
**Pushes triggered:** none noted.  
**Called from:** `SubmissionRepository.definition`  
**Source:** lib/data/repositories/submission_repository.dart


#### Punch In: submit

**Name:** `tstruct.submit` (WS request)  
**Purpose:** Save one punch. `tstruct.user.submit` when the option's `targetScope` is `user`.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | form id |
| `values` | `object` | y | see "Value formats" |
| `chat` | `string` | n | `group:<name>` only for a form opened from a shared thread (`care-*`, `rec-*`) |
| `cid` | `string` | y | one per form screen, reused on every retry |

```text
(frame: docs/form-samples/punch_in.request.submit.json; RECONSTRUCTED form: punch_in_RECONSTRUCTED.request.submit.json)
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission.id` | `int` |  |
| `submission.by` | `string` |  |
| `submission.tstruct` | `string` |  |
| `submission.ts` | `int` |  |
| `submission.values` | `object` | as the server saved them |
| `submission.status` | `string?` | e.g. `pending` |
| `recordStatus` | `string` | `saved` or `pending` (sent for approval) |
| `message` | `object?` | the posted chat card; `null` with `chat` = saved but not posted |
| `cid` | `string` |  |
| `duplicate` | `bool?` | a repeat of the same `cid`: normal success |

```json
SHAPE FROM CODE, no captured reply: docs/form-samples/punch_in.response.submit.ok.json
```

**Errors:** `invalid_values` → each `details.fields` message under its field; kept choice lists of refused fields are dropped. `in_progress` → same `cid` again every 2 s, 5 tries. `session_expired` / `unauthenticated` → one silent sign-in, then again. `not_connected` before sending → offline, nothing queued; `timeout` / `disconnected` after sending → "couldn't confirm". With `chat`: `not_found` / `invalid` means the chat was refused. Others show the server words (`forbidden`, `submission_locked`, `rate_limited`, `busy`, `unavailable`). Timeout 30 s. Over 256 KiB is refused before sending.  
**Pushes triggered (expected; not traced in server code):** As `tstruct.submit`.  
**Called from:** `SubmissionRepository.send`  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/form_submitter.dart


#### Punch In: "only one allowed" rejection

**Name:** `tstruct.submit` (WS request)  
**Purpose:** A second punch for the same key is refused.

**Request payload**
Same frame as the submit above.

**Response** (success `data`)
Not a success: `ok:false`, `error.code` `invalid_values`, the key field in `error.details.fields` with the field's `uniqueMessage` (RECONSTRUCTED: field `punchKey`).

```json
{"type":"sd","action":"tstruct.submit","reqId":"m-2","ok":false,"error":{"code":"invalid_values","message":"Some fields need attention.","details":{"fields":{"punchKey":"Punch in already submitted for this date."}}}}
```

**Errors:** The message shows under the key field; the form stays open. The ACTUAL fixture has no key field: there the server re-checks the `punchInTime` rule instead (docs/form-samples/punch_in.response.submit.invalid.json).  
**Pushes triggered:** none noted.  
**Called from:** `FormRules.serverErrors`  
**Source:** lib/features/forms/form_rules.dart; web repo origin/dev: connectum/connectum-backend/src/forms/sd_config.erl


### Files for file fields
`POST /api/sd/files` (Files and media) returns `data.file.id`; the id (or ids) goes into `values`. The file must have been uploaded by the same person.

### Form samples

| Form | Get request | Get response | Submit request | Submit ok | Submit refused |
|---|---|---|---|---|---|
| all field types (made up) | [request.get](form-samples/all_field_types.request.get.json) | [response.get](form-samples/all_field_types.response.get.json) | [request.submit](form-samples/all_field_types.request.submit.json) | [ok](form-samples/all_field_types.response.submit.ok.json) | [invalid](form-samples/all_field_types.response.submit.invalid.json) |
| Punch In (ACTUAL definition) | [request.get](form-samples/punch_in.request.get.json) | [response.get](form-samples/punch_in.response.get.json) | [request.submit](form-samples/punch_in.request.submit.json) | [ok](form-samples/punch_in.response.submit.ok.json) | [invalid](form-samples/punch_in.response.submit.invalid.json) |
| Punch In (RECONSTRUCTED) | as above | [punch_in_RECONSTRUCTED.json](form-samples/punch_in_RECONSTRUCTED.json) | [request.submit](form-samples/punch_in_RECONSTRUCTED.request.submit.json) | none | [invalid](form-samples/punch_in_RECONSTRUCTED.response.submit.invalid.json) |

A request file holds `action`, `args` and `frame` (the exact text frame). Replies other than the definitions are **SHAPE FROM CODE, no captured reply**: zeros and `<...>` are placeholders, not values.

### How to capture the real ones
Debug and profile builds only; nothing of this exists in a release build. Open `/debug/form-json` (also `/gallery` → `debug/form-json`).
- **Definitions:** open the form once online, then copy or share it from the list (`FormDefinitionExport`: secrets dropped, people and organisation lists replaced). Captions and fixed options are kept: read it before passing it on.
- **Frames:** use the app (open a form, submit it, provoke the refusal), come back, press refresh under "Last socket frames" and copy the action you want. You get the last request and reply with **every value replaced by its type** (`<string>`, `<number>`, `<bool>`, `<string:yyyy-mm-dd>`, `<string:HH:MM>`, `<string:Yes\|No>`); only `type`, `action`, `event`, `ok` and `error.code` stay. Server messages are masked too. Keys keyed by data (users, files, labels) become `<key1>`...; field names stay. Pushes are listed as `push <name>`. Lists show 5 items. Kept in memory only. Source: lib/data/socket/frame_capture.dart, lib/features/debug_form_json/.


### Location lookups (Google, location fields only)

Not the Connectum server: no Connectum token or header. Own `Dio`: 8 s timeouts, no redirects, every status accepted and mapped to denied / quota / network / other. Headers: `X-Goog-Api-Key`, `X-Android-Package`, `X-Android-Cert`, `X-Ios-Bundle-Identifier`. Requests and answers are never logged.

### `POST https://places.googleapis.com/v1/places:autocomplete`

**Name:** `POST https://places.googleapis.com/v1/places:autocomplete` (HTTP POST)  
**Purpose:** Address suggestions.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `input` | `string` | y |  |
| `sessionToken` | `string` | y |  |
| `languageCode` | `string` | y |  |
| `locationBias.circle.center.latitude` | `number` | n |  |
| `locationBias.circle.center.longitude` | `number` | n |  |
| `locationBias.circle.radius` | `number` | n | 20000 m |

```json
{"input":"<input>","sessionToken":"<sessionToken>","languageCode":"<languageCode>","locationBias":{"circle":{"center":{"latitude":0,"longitude":0},"radius":0}}}
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `suggestions[].placePrediction.placeId` | `string` |  |
| `suggestions[].placePrediction.structuredFormat.mainText.text` | `string` |  |
| `suggestions[].placePrediction.structuredFormat.secondaryText.text` | `string` |  |
| `suggestions[].placePrediction.text.text` | `string` | used without a main text |

```json
{"suggestions":[{"placePrediction":{"placeId":"<placeId>","structuredFormat":{"mainText":{"text":"<text>"},"secondaryText":{"text":"<text>"}},"text":{"text":"<text>"}}}]}
```

**Errors:** 429 / `RESOURCE_EXHAUSTED` quota; 401/403 / `PERMISSION_DENIED` denied. At most 5 shown.  
**Pushes triggered:** none noted.  
**Called from:** `GoogleMapsApi.autocomplete`; location picker  
**Source:** lib/data/location/google_maps_api.dart; lib/core/network/google_endpoints.dart

### `GET https://places.googleapis.com/v1/places/{placeId}`

**Name:** `GET https://places.googleapis.com/v1/places/{placeId}` (HTTP GET)  
**Purpose:** A suggested place's position.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `placeId` | `string (path)` | y |  |
| `sessionToken` | `string (query)` | y |  |
| `languageCode` | `string (query)` | y |  |
| `X-Goog-FieldMask` | `string (header)` | y | `location,formattedAddress` |

```text
GET https://places.googleapis.com/v1/places/{placeId}?sessionToken=<token>&languageCode=<language>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `location.latitude` | `number` |  |
| `location.longitude` | `number` |  |
| `formattedAddress` | `string` |  |

```json
{"location":{"latitude":0,"longitude":0},"formattedAddress":"<formattedAddress>"}
```

**Errors:** As autocomplete.  
**Pushes triggered:** none noted.  
**Called from:** `GoogleMapsApi.placeDetails`  
**Source:** lib/data/location/google_maps_api.dart

### `GET https://maps.googleapis.com/maps/api/geocode/json`

**Name:** `GET https://maps.googleapis.com/maps/api/geocode/json` (HTTP GET)  
**Purpose:** Address of a position.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `latlng` | `string (query)` | y | `<lat>,<lng>` |
| `language` | `string (query)` | y |  |
| `key` | `string (query)` | y | never logged |

```text
GET https://maps.googleapis.com/maps/api/geocode/json?latlng=<lat>,<lng>&language=<language>&key=<apiKey>
```

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `status` | `string` | `OK`, `ZERO_RESULTS`, `REQUEST_DENIED`, `OVER_QUERY_LIMIT`, `OVER_DAILY_LIMIT` |
| `results[].formatted_address` | `string` |  |
| `results[].types` | `array<string>` | plus codes are skipped |

```json
{"status":"<status>","results":[{"formatted_address":"<formatted_address>","types":["<types>"]}]}
```

**Errors:** As autocomplete.  
**Pushes triggered:** none noted.  
**Called from:** `GoogleMapsApi.reverse`  
**Source:** lib/data/location/google_maps_api.dart

### `GET /api/sd/ocr`

**Name:** `GET /api/sd/ocr` (HTTP GET)  
**Purpose:** Is document reading on for this person (plugin, permission, OCR service healthy).

**Request payload**
No keys.

**Response** (success)
```json
{"ok":true,"data":{"enabled":true}}
```
Only `enabled === true` shows the button.

**Errors:** Any failure means off. An answer is kept 30 s; asked again on `sd_event plugins_changed` and after a reconnect.  
**Pushes triggered:** none noted.  
**Called from:** `OcrRepository.refresh`  
**Source:** lib/data/repositories/ocr_repository.dart; docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md

### `POST /api/sd/ocr`

**Name:** `POST /api/sd/ocr` (HTTP POST)  
**Purpose:** Read the text of a document. Nothing is stored by the server.

**Request payload**
The raw file bytes as the body (not multipart, not JSON); `Content-Type` is the file's type, or `application/octet-stream`. At most 10 MB, checked before sending. Receive timeout 120 s. 10 a minute per person.

**Response** (success)
```json
{"ok":true,"data":{"text":"<text>","lines":[],"pages":0,"ocrPages":0}}
```
The app reads `text` only; empty after trimming means no text was found.

**Errors:** `unauthenticated` / `session_expired` 401, `plugin_off` 403, `rate_limited` 429, `too_large` 413, `invalid` / `bad_request` 400, `ocr_busy` / `ocr_unavailable` 503. The server's message is shown. Request and answer are never logged or reported.  
**Pushes triggered:** none noted.  
**Called from:** `OcrRepository.read`  
**Source:** lib/data/repositories/ocr_repository.dart; docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md

### `POST /api/sd/ocr/maps/list`

**Name:** `POST /api/sd/ocr/maps/list` (HTTP POST)  
**Purpose:** The mappings remembered for one form, shared by the organisation.

**Request payload**
```json
{"tstruct":"<form name>"}
```

**Response** (success)
```json
{"ok":true,"data":{"templates":[{"id":"<digits>","fp":[0],"map":{"<field>":{"k":"cell","l":0,"r":0,"c":0}},"ts":0}]}}
```

**Errors:** Any failure means no templates (silent).  
**Pushes triggered:** none noted.  
**Called from:** `OcrRepository.templates`  
**Source:** lib/data/repositories/ocr_repository.dart; docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md

### `POST /api/sd/ocr/maps/save`

**Name:** `POST /api/sd/ocr/maps/save` (HTTP POST)  
**Purpose:** Remember where the filled values sat. A template with the same `id` replaces the old one.

**Request payload**
```json
{"tstruct":"<form name>","template":{"id":"<digits>","fp":[0],"map":{"<field>":{"k":"after","l":0,"r":0,"c":0}}}}
```
Integers as numbers; never sent with an empty `map` or a value outside the server's ranges. 60 a minute per person, 12 templates per form, 500 forms per organisation.

**Response** (success)
```json
{"ok":true,"data":{"saved":true}}
```

**Errors:** Silent: the form was filled anyway.  
**Pushes triggered:** none noted.  
**Called from:** `OcrRepository.save`  
**Source:** lib/data/repositories/ocr_repository.dart; docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md

## Submissions and approvals

Records and tickets use the record flow over the WebSocket only.

### `submissions.list`

**Name:** `submissions.list` (WS request)  
**Purpose:** Records I may read: mine, or one form's.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `tstruct` | `string` | n | one form (Smart View, record screens) |
| `offset` | `int` | n |  |
| `limit` | `int` | n | Smart View 500 (newest 50) |
| `fetch` | `bool` | n | Smart View |
| `withDetails` | `bool` | n | labels, file names, `canEdit` |
| `fileMeta` | `int` | n | 2: `ext`, `uploadedAt`, `etag` per file |

```text
/sd submissions.list {"tstruct":"<tstruct>","offset":0,"limit":0,"fetch":true,"withDetails":true,"fileMeta":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submissions[].id` | `int` |  |
| `submissions[].tstruct` | `string` |  |
| `submissions[].scope` | `string` |  |
| `submissions[].by` | `string` |  |
| `submissions[].ts` | `int` |  |
| `submissions[].values` | `object` |  |
| `submissions[].labels` | `object?` | what the person saw for sourced choices |
| `submissions[].status` | `string?` |  |
| `submissions[].canEdit` | `bool?` | only with `withDetails` |
| `submissions[].approval` | `object?` |  |
| `submissions[].rejection` | `object?` | `{returned, allowResubmit, ...}` |
| `submissions[].editedTs` | `int?` |  |
| `submissions[].files` | `object?` | file details with `withDetails` / `fileMeta` |
| `structures` | `map<string, object>` | form → `{caption, fields, hiddenFields?, creatorCanEdit?, creatorCanDelete?, owner?}` |
| `total` | `int?` |  |
| `hasMore` | `bool` |  |

```json
{"type":"sd","action":"submissions.list","reqId":"m-1","ok":true,"data":{"submissions":[{"id":0,"tstruct":"<tstruct>","scope":"<scope>","by":"<by>","ts":0,"values":{},"labels":{},"status":"<status>","canEdit":true,"approval":{},"rejection":{},"editedTs":0,"files":{}}],"structures":{},"total":0,"hasMore":true}}
```

**Errors:** The cached rows stay. Own sync reads at most 10 pages of 100. `not_found` = no access (Smart View). Read gate: `rate_limited` / `busy` pause 1-4 s.  
**Pushes triggered:** none noted.  
**Called from:** `SubmissionRepository.syncFromServer`, `SmartViewRepository`, `StructRecordsRepository`  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/repositories/smart_view_repository.dart; lib/data/repositories/struct_records_repository.dart; lib/data/smart_view/models/sv_row.dart

### `submission.get`

**Name:** `submission.get` (WS request)  
**Purpose:** One record.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd submission.get {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submission` | `object` | a record as in `submissions.list` / `records.mine`: `id, tstruct, scope, by, ts, values, labels, status, holder, assignor, completion, participants, branch, host, editedTs, canEdit, rejection, files` |
| `structures` | `map<string, object>?` |  |

```json
{"type":"sd","action":"submission.get","reqId":"m-1","ok":true,"data":{"submission":{},"structures":{}}}
```

**Errors:** `not_found` (also "may not see"): the listed row is shown if there is one.  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.get`, `SmartViewRepository`, `SubmissionRepository.resolveLegacy`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/repositories/submission_repository.dart; lib/data/models/ticket.dart

### `records.mine`

**Name:** `records.mine` (WS request)  
**Purpose:** Records sent to me, raised by me or involving me.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `as` | `string` | y | `with`, `raised`, `involved` |
| `limit` | `int` | y | 1-200; `raised` always 200 |
| `offset` | `int` | n |  |
| `fileMeta` | `int` | n | 2 |

```text
/sd records.mine {"as":"<as>","limit":0,"offset":0,"fileMeta":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submissions[].id` | `int` |  |
| `submissions[].tstruct` | `string` |  |
| `submissions[].by` | `string` |  |
| `submissions[].byName` | `string?` |  |
| `submissions[].ts` | `int` |  |
| `submissions[].values` | `object` |  |
| `submissions[].labels` | `object?` |  |
| `submissions[].status` | `string?` |  |
| `submissions[].holder` | `string?` |  |
| `submissions[].claimants` | `array<string>?` |  |
| `submissions[].assignor` | `string?` |  |
| `submissions[].completion` | `int?` | 0-100 |
| `submissions[].participants` | `array<string>?` |  |
| `submissions[].files` | `object?` |  |
| `structures` | `map<string, object>` | form → `{caption, fields, status: {field, statuses, final}, recordThread?, creatorCanEdit?, hiddenFields?}` |
| `total` | `int` |  |
| `hasMore` | `bool` |  |
| `next` | `int?` | real for `raised` and `team`; null for `with` and `involved` |

```json
{"type":"sd","action":"records.mine","reqId":"m-1","ok":true,"data":{"submissions":[{"id":0,"tstruct":"<tstruct>","by":"<by>","byName":"<byName>","ts":0,"values":{},"labels":{},"status":"<status>","holder":"<holder>","claimants":["<claimants>"],"assignor":"<assignor>","completion":0,"participants":["<participants>"],"files":{}}],"structures":{},"total":0,"hasMore":true,"next":0}}
```

**Errors:** Read gate; cached rows stay.  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.mine`, `WorkspaceRepository`, `SmartViewRepository`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/ticket.dart; lib/data/repositories/workspace_repository.dart

### `records.summary`

**Name:** `records.summary` (WS request)  
**Purpose:** The state of up to a chunk of records, for chat cards.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `ids` | `array<int>` | y |  |

```text
/sd records.summary {"ids":[0],"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `summaries[].id` | `int` |  |
| `summaries[].record` | `object?` | `{status, holder, claimants, completion, final, ts, by}` |

```json
{"type":"sd","action":"records.summary","reqId":"m-1","ok":true,"data":{"summaries":[{"id":0,"record":{}}]}}
```

**Errors:** `rate_limited` / `busy`: asked again later.  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.requestSummaries`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_live.dart

### `record.actions`

**Name:** `record.actions` (WS request)  
**Purpose:** The menu and state of one record. The server alone decides who may do what.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd record.actions {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `items[].id` | `string` | `send` or `status` (others ignored) |
| `items[].label` | `string` |  |
| `items[].enabled` | `bool` | default true |
| `items[].why` | `string` |  |
| `holder` | `string` |  |
| `claimants` | `array<string>` |  |
| `initiator` | `string` |  |
| `assignor` | `string` |  |
| `status` | `string` |  |
| `statuses` | `array<string>` |  |
| `finalStatuses` | `array<string>` | or `final` |
| `completion` | `int?` |  |
| `minCompletion` | `int?` |  |
| `hours` | `string?` |  |
| `commentsRequired` | `bool` |  |
| `completionRequired` | `bool` |  |
| `hoursRequired` | `bool` |  |
| `filesRequired` | `bool` |  |
| `isAdmin` | `bool` |  |
| `hasRules` | `bool` |  |
| `lastUpdate` | `object?` |  |
| `files` | `array<string>` |  |

```json
{"type":"sd","action":"record.actions","reqId":"m-1","ok":true,"data":{"items":[{"id":"<id>","label":"<label>","enabled":true,"why":"<why>"}],"holder":"<holder>","claimants":["<claimants>"],"initiator":"<initiator>","assignor":"<assignor>","status":"<status>","statuses":["<statuses>"],"finalStatuses":["<finalStatuses>"],"completion":0,"minCompletion":0,"hours":"<hours>","commentsRequired":true,"completionRequired":true,"hoursRequired":true,"filesRequired":true,"isAdmin":true,"hasRules":true,"lastUpdate":{},"files":["<files>"]}}
```

**Errors:** `not_found` with a readable record: opened read-only.  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.actions` (queue: one at a time, cache 60 s)  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_state.dart

### `submission.history`

**Name:** `submission.history` (WS request)  
**Purpose:** The history of a record, oldest first.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd submission.history {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `events[].id` | `int` |  |
| `events[].op` | `string` | `created, edited, deleted, sent_for_approval, waiting, approved, declined, returned, resubmitted, approved_final, sent, status, reassigned` |
| `events[].by` | `string` |  |
| `events[].ts` | `int` |  |
| `events[].to` | `array<string>` |  |
| `events[].reason` | `string` |  |
| `events[].remarks` | `string` |  |
| `events[].via` | `string` |  |
| `events[].value` | `string` |  |
| `events[].fromHolder` | `string` |  |
| `events[].asAdmin` | `bool` |  |
| `events[].claimed` | `bool` |  |
| `events[].status` | `string` |  |
| `events[].fromStatus` | `string` |  |
| `events[].toStatus` | `string` |  |
| `events[].completion` | `string` |  |
| `events[].hours` | `string` |  |
| `events[].final` | `bool` |  |
| `events[].files` | `array<string>` |  |
| `events[].changes[].field` | `string` |  |
| `events[].changes[].from` | `string` |  |
| `events[].changes[].to` | `string` |  |
| `names` | `map<string, string>` | user → name |
| `files` | `map<string, object>` | id → `{id, name, size, mime}` |
| `fields` | `map<string, string>` | field → label |
| `caption` | `string` |  |

```json
{"type":"sd","action":"submission.history","reqId":"m-1","ok":true,"data":{"events":[{"id":0,"op":"<op>","by":"<by>","ts":0,"to":["<to>"],"reason":"<reason>","remarks":"<remarks>","via":"<via>","value":"<value>","fromHolder":"<fromHolder>","asAdmin":true,"claimed":true,"status":"<status>","fromStatus":"<fromStatus>","toStatus":"<toStatus>","completion":"<completion>","hours":"<hours>","final":true,"files":["<files>"],"changes":[{"field":"<field>","from":"<from>","to":"<to>"}]}],"names":{},"files":{},"fields":{},"caption":"<caption>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.history`; record screen  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_state.dart

### `record.status`

**Name:** `record.status` (WS request)  
**Purpose:** Status update of a record.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `status` | `string` | y |  |
| `comments` | `string` | n | at most 1000 |
| `percent` | `int` | n | 0-100 |
| `hours` | `string` | n | dot decimal, at most 24 |
| `files` | `array<string>` | n | ids, at most 10 |
| `expected.status` | `string` | n | what the screen showed |
| `expected.holder` | `string` | n |  |
| `requestId` | `string` | y | one per intent, reused on retry, at most 100 bytes |

```text
/sd record.status {"id":0,"status":"<status>","comments":"<comments>","percent":0,"hours":"<hours>","files":["<files>"],"expected":{"status":"<status>","holder":"<holder>"},"requestId":"<requestId>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `id` | `int` |  |
| `holder` | `string` |  |
| `assignor` | `string?` | `record.send` only |
| `status` | `string` |  |
| `completion` | `int?` |  |
| `hours` | `string?` |  |
| `final` | `bool` |  |
| `files` | `array<string>` |  |
| `repeated` | `bool?` | a retried `requestId`: success |

```json
{"type":"sd","action":"record.status","reqId":"m-1","ok":true,"data":{"id":0,"holder":"<holder>","assignor":"<assignor>","status":"<status>","completion":0,"hours":"<hours>","final":true,"files":["<files>"],"repeated":true}}
```

**Errors:** `duplicate` = success; `stale`: read again; `not_found`: leave the screen; `busy`: one retry, same `requestId`; `rate_limited`: back off; `forbidden`, `invalid`: server words. `record.actions` and history are read again after any action.  
**Pushes triggered (expected; not traced in server code):** `submissions_changed`, `ticket_assigned`, `form_message_updated`.  
**Called from:** `TicketRepository.setStatus`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/features/tickets/models/ticket_input.dart; lib/data/models/record_state.dart

### `record.send`

**Name:** `record.send` (WS request)  
**Purpose:** Send (forward) a record to someone.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `via` | `string` | y | `user`, `designation`, `category`, `initiator`, `assignor` |
| `person` | `string` | n | `via` = user |
| `value` | `string` | n | `via` = designation or category |
| `reason` | `string` | n |  |
| `remarks` | `string` | n |  |
| `files` | `array<string>` | n |  |
| `expected.status` | `string` | n |  |
| `expected.holder` | `string` | n |  |
| `requestId` | `string` | y |  |

```text
/sd record.send {"id":0,"via":"<via>","person":"<person>","value":"<value>","reason":"<reason>","remarks":"<remarks>","files":["<files>"],"expected":{"status":"<status>","holder":"<holder>"},"requestId":"<requestId>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `id` | `int` |  |
| `holder` | `string` |  |
| `assignor` | `string?` | `record.send` only |
| `status` | `string` |  |
| `completion` | `int?` |  |
| `hours` | `string?` |  |
| `final` | `bool` |  |
| `files` | `array<string>` |  |
| `repeated` | `bool?` | a retried `requestId`: success |

```json
{"type":"sd","action":"record.send","reqId":"m-1","ok":true,"data":{"id":0,"holder":"<holder>","assignor":"<assignor>","status":"<status>","completion":0,"hours":"<hours>","final":true,"files":["<files>"],"repeated":true}}
```

**Errors:** `duplicate` = success; `stale`: read again; `not_found`: leave the screen; `busy`: one retry, same `requestId`; `rate_limited`: back off; `forbidden`, `invalid`: server words. `record.actions` and history are read again after any action.  
**Pushes triggered (expected; not traced in server code):** `ticket_assigned` to the new holder, `submissions_changed`.  
**Called from:** `TicketRepository.send`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/features/tickets/models/ticket_input.dart

### `record.targets`

**Name:** `record.targets` (WS request)  
**Purpose:** What Send may offer now.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd record.targets {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `unrestricted` | `bool` |  |
| `designations` | `array<string>` |  |
| `categories` | `array<string>` |  |
| `initiator` | `string` |  |
| `assignor` | `string` |  |
| `blocked` | `bool` |  |

```json
{"type":"sd","action":"record.targets","reqId":"m-1","ok":true,"data":{"unrestricted":true,"designations":["<designations>"],"categories":["<categories>"],"initiator":"<initiator>","assignor":"<assignor>","blocked":true}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.targets`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_state.dart

### `record.people`

**Name:** `record.people` (WS request)  
**Purpose:** People a record can be sent to.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `q` | `string` | n |  |
| `designation` | `string` | n |  |
| `category` | `string` | n |  |

```text
/sd record.people {"id":0,"q":"<q>","designation":"<designation>","category":"<category>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `people[].username` | `string` |  |
| `people[].name` | `string` |  |
| `people[].designation` | `string` |  |

```json
{"type":"sd","action":"record.people","reqId":"m-1","ok":true,"data":{"people":[{"username":"<username>","name":"<name>","designation":"<designation>"}]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.people`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_state.dart

### `record.thread`

**Name:** `record.thread` (WS request)  
**Purpose:** The conversation of a record.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd record.thread {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `conversation` | `string` | `group:rec-...` |
| `title` | `string` |  |

```json
{"type":"sd","action":"record.thread","reqId":"m-1","ok":true,"data":{"conversation":"<conversation>","title":"<title>"}}
```

**Errors:** `not_found`: it has none.  
**Pushes triggered:** none noted.  
**Called from:** `TicketRepository.thread`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/record_state.dart

### Inbox

### `records.query`

**Name:** `records.query` (WS request)  
**Purpose:** The Inbox list: the server filters.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `scope` | `array<string>` | n | `me`, `team`; absent = both |
| `forms` | `array<string>` | n | at most 50 names (each list) |
| `createdBy` | `array<string>` | n |  |
| `sentBy` | `array<string>` | n |  |
| `sentTo` | `array<string>` | n |  |
| `taggedTo` | `array<string>` | n |  |
| `from` | `string (yyyy-mm-dd)` | n |  |
| `to` | `string (yyyy-mm-dd)` | n |  |
| `status` | `string` | n | `open` or `closed` |
| `views` | `array<object>` | n | at most 8 |
| `groups[].form` | `string` | n | at most 10 groups |
| `groups[].createdBy` | `array<string>` | n |  |
| `groups[].sentBy` | `array<string>` | n |  |
| `groups[].sentTo` | `array<string>` | n |  |
| `groups[].conditions[].field` | `string` | n | at most 20 |
| `groups[].conditions[].op` | `string` | n |  |
| `groups[].conditions[].value` | `string` | n |  |
| `groups[].conditions[].value2` | `string` | n | `between` |
| `groups[].conditions[].join` | `string` | n | `and` / `or` |
| `facets` | `bool` | n | also `formCounts` and `people` |
| `team.members` | `array<string>` | n | Smart View only |
| `team.linked` | `array<string>` | n | Smart View only |
| `limit` | `int` | y | 1-200 |
| `offset` | `int` | y | 0-1000000 |
| `withDetails` | `bool` | n |  |
| `fileMeta` | `int` | n | 2 |

```text
/sd records.query {"scope":["<scope>"],"forms":["<forms>"],"createdBy":["<createdBy>"],"sentBy":["<sentBy>"],"sentTo":["<sentTo>"],"taggedTo":["<taggedTo>"],"from":"yyyy-mm-dd","to":"yyyy-mm-dd","status":"<status>","views":[{}],"groups":[{"form":"<form>","createdBy":["<createdBy>"],"sentBy":["<sentBy>"],"sentTo":["<sentTo>"],"conditions":[{"field":"<field>","op":"<op>","value":"<value>","value2":"<value2>","join":"<join>"}]}],"facets":true,"team":{"members":["<members>"],"linked":["<linked>"]},"limit":0,"offset":0,"withDetails":true,"fileMeta":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `submissions[].id` | `int` |  |
| `submissions[].tstruct` | `string` |  |
| `submissions[].by` | `string` |  |
| `submissions[].byName` | `string?` |  |
| `submissions[].ts` | `int` |  |
| `submissions[].values` | `object` |  |
| `submissions[].labels` | `object?` |  |
| `submissions[].status` | `string?` |  |
| `submissions[].holder` | `string?` |  |
| `submissions[].claimants` | `array<string>?` |  |
| `submissions[].assignor` | `string?` |  |
| `submissions[].completion` | `int?` | 0-100 |
| `submissions[].participants` | `array<string>?` |  |
| `submissions[].files` | `object?` |  |
| `structures` | `map<string, object>` | form → `{caption, fields, status: {field, statuses, final}, recordThread?, creatorCanEdit?, hiddenFields?}` |
| `total` | `int` |  |
| `hasMore` | `bool` |  |
| `next` | `int?` | real for `raised` and `team`; null for `with` and `involved` |
| `submissions[].team` | `object?` | `{via, members, links}` |
| `submissions[].actedBy` | `string?` |  |
| `submissions[].externalId` | `string?` |  |
| `capped` | `bool?` |  |
| `formCounts` | `map<string, int>?` | with `facets` |
| `people` | `object?` | with `facets`: `createdBy, sentBy, sentTo, taggedTo` name lists |

```json
{"type":"sd","action":"records.query","reqId":"m-1","ok":true,"data":{"submissions":[{"id":0,"tstruct":"<tstruct>","by":"<by>","byName":"<byName>","ts":0,"values":{},"labels":{},"status":"<status>","holder":"<holder>","claimants":["<claimants>"],"assignor":"<assignor>","completion":0,"participants":["<participants>"],"files":{},"team":{},"actedBy":"<actedBy>","externalId":"<externalId>"}],"structures":{},"total":0,"hasMore":true,"next":0,"capped":true,"formCounts":{},"people":{}}}
```

**Errors:** Read gate; failure keeps the old list with retry; unreadable reply = `parse`.  
**Pushes triggered:** none noted.  
**Called from:** `InboxRepository.query`, `queryFacets`, `SmartViewRepository`  
**Source:** lib/data/repositories/inbox_repository.dart; lib/features/inbox/models/inbox_query.dart; lib/features/inbox/models/inbox_page.dart; lib/features/inbox/models/inbox_row.dart

### `records.counts`

**Name:** `records.counts` (WS request)  
**Purpose:** Counts per Inbox view.

**Request payload**
No keys.

```text
/sd records.counts {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `me` | `int` |  |
| `team` | `int` |  |
| `all` | `int` |  |
| `reports` | `int` |  |
| `cap` | `int` |  |

```json
{"type":"sd","action":"records.counts","reqId":"m-1","ok":true,"data":{"me":0,"team":0,"all":0,"reports":0,"cap":0}}
```

**Errors:** Without `me`, `team`, `all` the read failed.  
**Pushes triggered:** none noted.  
**Called from:** `InboxRepository.loadCounts`  
**Source:** lib/data/repositories/inbox_repository.dart; lib/features/inbox/models/inbox_page.dart

### `records.people`

**Name:** `records.people` (WS request)  
**Purpose:** The people the Inbox filter offers.

**Request payload**
No keys.

```text
/sd records.people {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `team` | `array<string>` |  |
| `sentBy` | `array<string>` |  |
| `sentTo` | `array<string>` |  |

```json
{"type":"sd","action":"records.people","reqId":"m-1","ok":true,"data":{"team":["<team>"],"sentBy":["<sentBy>"],"sentTo":["<sentTo>"]}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `InboxRepository.loadPeople`  
**Source:** lib/data/repositories/inbox_repository.dart; lib/features/inbox/models/inbox_page.dart

### `record.card`

**Name:** `record.card` (WS request)  
**Purpose:** One record as an Inbox card (a notification's "View submission").

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `fileMeta` | `int` | y | 2 |

```text
/sd record.card {"id":0,"fileMeta":0,"reqId":"m-1"}
```

**Response** (success `data`)
The `records.query` keys with one record in `submissions`.

**Errors:** Server words ("I cannot view it.", "No such submission.").  
**Pushes triggered:** none noted.  
**Called from:** `InboxRepository.loadCard`  
**Source:** lib/data/repositories/inbox_repository.dart

### `inbox.views.get`

**Name:** `inbox.views.get` (WS request)  
**Purpose:** My saved Inbox views.

**Request payload**
No keys.

```text
/sd inbox.views.get {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `views[].name` | `string` |  |
| `views[].view` | `object` | the saved filter setup |
| `views[].savedTs` | `int` |  |
| `default` | `string?` |  |

```json
{"type":"sd","action":"inbox.views.get","reqId":"m-1","ok":true,"data":{"views":[{"name":"<name>","view":{},"savedTs":0}],"default":"<default>"}}
```

**Errors:** Old list stays; server words.  
**Pushes triggered:** none noted.  
**Called from:** `InboxViewsRepository.load`  
**Source:** lib/data/repositories/inbox_views_repository.dart; lib/features/inbox/models/inbox_saved_view.dart

### `inbox.views.save`

**Name:** `inbox.views.save` (WS request)  
**Purpose:** Save a view.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y | at most 40 |
| `view` | `object` | y |  |
| `default` | `bool` | n | `true` only |

```text
/sd inbox.views.save {"name":"<name>","view":{},"default":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `views[].name` | `string` |  |
| `views[].view` | `object` | the saved filter setup |
| `views[].savedTs` | `int` |  |
| `default` | `string?` |  |

```json
{"type":"sd","action":"inbox.views.save","reqId":"m-1","ok":true,"data":{"views":[{"name":"<name>","view":{},"savedTs":0}],"default":"<default>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `InboxViewsRepository.save`  
**Source:** lib/data/repositories/inbox_views_repository.dart

### `inbox.views.delete`

**Name:** `inbox.views.delete` (WS request)  
**Purpose:** Delete a view.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string` | y |  |

```text
/sd inbox.views.delete {"name":"<name>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `views[].name` | `string` |  |
| `views[].view` | `object` | the saved filter setup |
| `views[].savedTs` | `int` |  |
| `default` | `string?` |  |

```json
{"type":"sd","action":"inbox.views.delete","reqId":"m-1","ok":true,"data":{"views":[{"name":"<name>","view":{},"savedTs":0}],"default":"<default>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `InboxViewsRepository.delete`  
**Source:** lib/data/repositories/inbox_views_repository.dart

### `inbox.views.default`

**Name:** `inbox.views.default` (WS request)  
**Purpose:** Choose the view the Inbox opens on.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `name` | `string?` | y | `null` = none |

```text
/sd inbox.views.default {"name":"<name>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `views[].name` | `string` |  |
| `views[].view` | `object` | the saved filter setup |
| `views[].savedTs` | `int` |  |
| `default` | `string?` |  |

```json
{"type":"sd","action":"inbox.views.default","reqId":"m-1","ok":true,"data":{"views":[{"name":"<name>","view":{},"savedTs":0}],"default":"<default>"}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `InboxViewsRepository.setDefault`  
**Source:** lib/data/repositories/inbox_views_repository.dart

### Approvals and requests

### `req.list`

**Name:** `req.list` (WS request)  
**Purpose:** My requests.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `status` | `string` | y | `pending, accepted, rejected, ignored, all` |
| `limit` | `int` | y | 200 |
| `offset` | `int` | n |  |

```text
/sd req.list {"status":"<status>","limit":0,"offset":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `requests[].id` | `int` |  |
| `requests[].type` | `string` | `onboarding, associate, host_transfer, group_invite, membership, submission, handover` |
| `requests[].status` | `string` | `pending, accepted, rejected, ignored` |
| `requests[].from` | `string` |  |
| `requests[].fromName` | `string` |  |
| `requests[].fromUser` | `string` | else `username` |
| `requests[].subject` | `string` |  |
| `requests[].subjectName` | `string` |  |
| `requests[].approvers` | `array<string>` |  |
| `requests[].direction` | `string` | `incoming, outgoing, other` |
| `requests[].canRespond` | `bool` |  |
| `requests[].createdTs` | `int` |  |
| `requests[].resolvedTs` | `int?` |  |
| `requests[].resolvedBy` | `string?` |  |
| `requests[].resolvedByName` | `string` |  |
| `requests[].resolvedByDesignation` | `string?` |  |
| `requests[].tstruct` | `string` |  |
| `requests[].submissionId` | `int?` | submission requests |
| `requests[].reason` | `string` |  |
| `requests[].comment` | `string` |  |
| `requests[].returned` | `bool` |  |
| `requests[].returnTo` | `string` | `initiator`, `previous` |
| `requests[].fellBack` | `bool` |  |
| `requests[].canReturnToPrevious` | `bool?` | key present = new Return contract |
| `requests[].previousApproverName` | `string` |  |
| `requests[].previousApproverActive` | `bool` |  |
| `requests[].team` | `bool?` |  |
| `requests[].data.caption` | `string` |  |
| `requests[].data.message` | `string` |  |
| `requests[].data.stage` | `int?` |  |
| `requests[].data.stages` | `int?` |  |
| `requests[].data.summary[].caption` | `string` |  |
| `requests[].data.summary[].value` | `string` |  |
| `requests[].data.returned` | `object?` | `{by, byName, reason, ts, fromStage}` |
| `total` | `int` |  |
| `hasMore` | `bool` |  |

```json
{"type":"sd","action":"req.list","reqId":"m-1","ok":true,"data":{"requests":[{"id":0,"type":"<type>","status":"<status>","from":"<from>","fromName":"<fromName>","fromUser":"<fromUser>","subject":"<subject>","subjectName":"<subjectName>","approvers":["<approvers>"],"direction":"<direction>","canRespond":true,"createdTs":0,"resolvedTs":0,"resolvedBy":"<resolvedBy>","resolvedByName":"<resolvedByName>","resolvedByDesignation":"<resolvedByDesignation>","tstruct":"<tstruct>","submissionId":0,"reason":"<reason>","comment":"<comment>","returned":true,"returnTo":"<returnTo>","fellBack":true,"canReturnToPrevious":true,"previousApproverName":"<previousApproverName>","previousApproverActive":true,"team":true,"data":{"caption":"<caption>","message":"<message>","stage":0,"stages":0,"summary":[{"caption":"<caption>","value":"<value>"}],"returned":{}}}],"total":0,"hasMore":true}}
```

**Errors:** Read gate; at most 5 pages; the old list stays.  
**Pushes triggered:** none noted.  
**Called from:** `ApprovalRepository.list`, `PeopleRepository.pendingLinks`; Inbox  
**Source:** lib/data/repositories/approval_repository.dart; lib/data/models/approval.dart

### `req.team`

**Name:** `req.team` (WS request)  
**Purpose:** Requests my direct reports raised (read only).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `status` | `string` | y | `all` |
| `limit` | `int` | y | 200 |
| `offset` | `int` | n |  |

```text
/sd req.team {"status":"<status>","limit":0,"offset":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `requests[].id` | `int` |  |
| `requests[].type` | `string` | `onboarding, associate, host_transfer, group_invite, membership, submission, handover` |
| `requests[].status` | `string` | `pending, accepted, rejected, ignored` |
| `requests[].from` | `string` |  |
| `requests[].fromName` | `string` |  |
| `requests[].fromUser` | `string` | else `username` |
| `requests[].subject` | `string` |  |
| `requests[].subjectName` | `string` |  |
| `requests[].approvers` | `array<string>` |  |
| `requests[].direction` | `string` | `incoming, outgoing, other` |
| `requests[].canRespond` | `bool` |  |
| `requests[].createdTs` | `int` |  |
| `requests[].resolvedTs` | `int?` |  |
| `requests[].resolvedBy` | `string?` |  |
| `requests[].resolvedByName` | `string` |  |
| `requests[].resolvedByDesignation` | `string?` |  |
| `requests[].tstruct` | `string` |  |
| `requests[].submissionId` | `int?` | submission requests |
| `requests[].reason` | `string` |  |
| `requests[].comment` | `string` |  |
| `requests[].returned` | `bool` |  |
| `requests[].returnTo` | `string` | `initiator`, `previous` |
| `requests[].fellBack` | `bool` |  |
| `requests[].canReturnToPrevious` | `bool?` | key present = new Return contract |
| `requests[].previousApproverName` | `string` |  |
| `requests[].previousApproverActive` | `bool` |  |
| `requests[].team` | `bool?` |  |
| `requests[].data.caption` | `string` |  |
| `requests[].data.message` | `string` |  |
| `requests[].data.stage` | `int?` |  |
| `requests[].data.stages` | `int?` |  |
| `requests[].data.summary[].caption` | `string` |  |
| `requests[].data.summary[].value` | `string` |  |
| `requests[].data.returned` | `object?` | `{by, byName, reason, ts, fromStage}` |
| `total` | `int` |  |
| `hasMore` | `bool` |  |

```json
{"type":"sd","action":"req.team","reqId":"m-1","ok":true,"data":{"requests":[{"id":0,"type":"<type>","status":"<status>","from":"<from>","fromName":"<fromName>","fromUser":"<fromUser>","subject":"<subject>","subjectName":"<subjectName>","approvers":["<approvers>"],"direction":"<direction>","canRespond":true,"createdTs":0,"resolvedTs":0,"resolvedBy":"<resolvedBy>","resolvedByName":"<resolvedByName>","resolvedByDesignation":"<resolvedByDesignation>","tstruct":"<tstruct>","submissionId":0,"reason":"<reason>","comment":"<comment>","returned":true,"returnTo":"<returnTo>","fellBack":true,"canReturnToPrevious":true,"previousApproverName":"<previousApproverName>","previousApproverActive":true,"team":true,"data":{"caption":"<caption>","message":"<message>","stage":0,"stages":0,"summary":[{"caption":"<caption>","value":"<value>"}],"returned":{}}}],"total":0,"hasMore":true}}
```

**Errors:** Any error = empty team list, never shown.  
**Pushes triggered:** none noted.  
**Called from:** `ApprovalRepository.listTeam`  
**Source:** lib/data/repositories/approval_repository.dart

### `req.respond`

**Name:** `req.respond` (WS request)  
**Purpose:** Approve, decline or return a request.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `action` | `string` | y | `accept`, `reject` (decline, final), `return` |
| `reason` | `string` | n | return and decline of a form |
| `comment` | `string` | n |  |
| `to` | `string` | n | return only: `initiator` (default), `previous` |
| `allowResubmit` | `bool` | n | only the legacy return of an old server: `action:"reject"`, `allowResubmit:true` |

```text
/sd req.respond {"id":0,"action":"<action>","reason":"<reason>","comment":"<comment>","to":"<to>","allowResubmit":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `request` | `object` | a request view as in `req.list` |
| `fellBack` | `bool?` | asked `previous`, went to the initiator |

```json
{"type":"sd","action":"req.respond","reqId":"m-1","ok":true,"data":{"request":{},"fellBack":true}}
```

**Errors:** `forbidden`, `already_resolved`, `not_found`, `invalid`, `busy`; no request in the answer = `error`. The app never sends Dismiss (`ignore`).  
**Pushes triggered (expected; not traced in server code):** `request_resolved`, `submission_approved` / `submission_rejected`, `submissions_changed`, `form_message`.  
**Called from:** `ApprovalRepository.respond`; `ApprovalActionBar`  
**Source:** lib/data/repositories/approval_repository.dart; lib/data/models/approval.dart

### `submissions_changed`

**Name:** `submissions_changed` (WS push (sd_event))  
**Purpose:** A record changed. Events carry no status.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `id` | `int?` |  |
| `tstruct` | `string?` |  |
| `action` | `string?` | `deleted` removes it |
| `record` | `object?` | the record summary, when the server sends it |

```json
{"type":"sd_event","event":"submissions_changed","data":{"id":0,"tstruct":"<tstruct>","action":"<action>","record":{}}}
```

**Handled by:** `TicketRepository`, `SmartViewRepository`, `WorkspaceRepository`, `ConversationRepository`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/repositories/smart_view_repository.dart; lib/data/smart_view/smart_view_commands.dart

### `ticket_assigned`

**Name:** `ticket_assigned` (WS push (sd_event))  
**Purpose:** A record is with me now.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `id` | `int` |  |
| `tstruct` | `string` |  |
| `action` | `string` | `Raised` for a new one |
| `by` | `string` |  |
| `record` | `object?` |  |

```json
{"type":"sd_event","event":"ticket_assigned","data":{"id":0,"tstruct":"<tstruct>","action":"<action>","by":"<by>","record":{}}}
```

**Handled by:** `TicketRepository`, `WorkspaceRepository`, `SmartViewRepository`, `FeedRepository`  
**Source:** lib/data/repositories/ticket_repository.dart; lib/data/models/ticket.dart

### `submission_rejected`

**Name:** `submission_rejected` (WS push (sd_event))  
**Purpose:** My submission was declined or returned.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `submissionId` | `int` | or `id` |
| `tstruct` | `string` |  |
| `status` | `string` | `rejected` or `returned` |
| `allowResubmit` | `bool?` | read as returned |

```json
{"type":"sd_event","event":"submission_rejected","data":{"submissionId":0,"tstruct":"<tstruct>","status":"<status>","allowResubmit":true}}
```

**Handled by:** `SubmissionRepository`, `TicketRepository`, `MessageRepository` (removes the waiting card), `WorkspaceRepository`  
**Source:** lib/data/repositories/submission_repository.dart; lib/data/models/submission_verdict.dart

### `submission_approved`

**Name:** `submission_approved` (WS push (sd_event))  
**Purpose:** A submission was approved.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `id` | `int?` |  |
| `tstruct` | `string?` |  |
| `record` | `object?` |  |

```json
{"type":"sd_event","event":"submission_approved","data":{"id":0,"tstruct":"<tstruct>","record":{}}}
```

**Handled by:** `SmartViewRepository`, `FeedRepository`  
**Source:** lib/data/smart_view/smart_view_commands.dart; lib/data/repositories/feed_repository.dart

### Smart View (`#view`)

Rows are kept in memory only; hidden fields are cut out of every row. Rows come from `submissions.list`, `records.query` (team lines), `records.mine` and `submission.get`.

### `ai.enterprise`

**Name:** `ai.enterprise` (WS request)  
**Purpose:** The forms that can be opened as a table (the server leaves hidden fields out).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `what` | `string` | y | `forms` |

```text
/sd ai.enterprise {"what":"<what>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `forms[].name` | `string` |  |
| `forms[].caption` | `string` |  |
| `forms[].sections[].name` | `string` |  |
| `forms[].sections[].grid` | `bool` |  |
| `forms[].fields[].name` | `string` |  |
| `forms[].fields[].caption` | `string` |  |
| `forms[].fields[].type` | `string` |  |
| `forms[].fields[].section` | `string?` |  |
| `forms[].fields[].rich` | `bool?` |  |
| `forms[].fields[].hidden` | `bool?` |  |
| `forms[].hiddenFields` | `array<string>?` |  |
| `forms[].keyField` | `string?` |  |
| `forms[].owner` | `string` |  |
| `forms[].system` | `bool?` |  |
| `forms[].canFetch` | `bool?` |  |
| `forms[].canAdd` | `bool?` |  |
| `forms[].creatorCanDelete` | `bool?` |  |
| `forms[].creatorCanEdit` | `bool?` |  |
| `forms[].recordThread` | `bool?` |  |
| `forms[].status` | `object?` | `{field, statuses, final}` |

```json
{"type":"sd","action":"ai.enterprise","reqId":"m-1","ok":true,"data":{"forms":[{"name":"<name>","caption":"<caption>","sections":[{"name":"<name>","grid":true}],"fields":[{"name":"<name>","caption":"<caption>","type":"<type>","section":"<section>","rich":true,"hidden":true}],"hiddenFields":["<hiddenFields>"],"keyField":"<keyField>","owner":"<owner>","system":true,"canFetch":true,"canAdd":true,"creatorCanDelete":true,"creatorCanEdit":true,"recordThread":true,"status":{}}]}}
```

**Errors:** Needs a connection; read gate; kept 60 s.  
**Pushes triggered:** none noted.  
**Called from:** `SmartViewRepository.sources`  
**Source:** lib/data/repositories/smart_view_repository.dart; lib/data/smart_view/smart_view_commands.dart; lib/data/smart_view/models/sv_source.dart

### `smartview.views`

**Name:** `smartview.views` (WS request)  
**Purpose:** Saved views of one source.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `kind` | `string` | y | `structure` |
| `name` | `string` | y | form id |

```text
/sd smartview.views {"kind":"<kind>","name":"<name>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `mine` | `array<object>` | view: `{id, name, search, filters, sort: {col, dir}?, groupBy, hidden, order, widths, kpis, charts}` (unknown keys kept) |
| `shared` | `array<object>` | read only |
| `canPublish` | `bool` |  |

```json
{"type":"sd","action":"smartview.views","reqId":"m-1","ok":true,"data":{"mine":[{}],"shared":[{}],"canPublish":true}}
```

**Errors:** `forbidden`, `not_allowed`, `permission_denied`, `no_permission`.  
**Pushes triggered:** none noted.  
**Called from:** `SvSavedViewsRepository.load`  
**Source:** lib/data/repositories/sv_saved_views_repository.dart; lib/data/smart_view/sv_saved_view.dart

### `smartview.views.save`

**Name:** `smartview.views.save` (WS request)  
**Purpose:** Replace my views of a source (read again first; there is no revision).

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `kind` | `string` | y | `structure` |
| `name` | `string` | y |  |
| `views` | `array<object>` | y | the whole list |

```text
/sd smartview.views.save {"kind":"<kind>","name":"<name>","views":[{}],"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `views` | `array<object>` | the saved list |

```json
{"type":"sd","action":"smartview.views.save","reqId":"m-1","ok":true,"data":{"views":[{}]}}
```

**Errors:** As `smartview.views`; a view moved elsewhere asks before overwriting.  
**Pushes triggered:** none noted.  
**Called from:** `SvSavedViewsRepository.apply`  
**Source:** lib/data/repositories/sv_saved_views_repository.dart

## Tasks and timesheets

**Timesheets:** NOT FOUND IN CODE. The app sends no timesheet action or endpoint; hours go with `record.status`. Tasks and records are unrelated.

### `task.list`

**Name:** `task.list` (WS request)  
**Purpose:** Tasks.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `as` | `string` | y | `assigned, created, all` |
| `status` | `string` | y | `active, open, in_progress, done, cancelled, all` |
| `limit` | `int` | y | 50 |
| `offset` | `int` | n |  |

```text
/sd task.list {"as":"<as>","status":"<status>","limit":0,"offset":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `tasks` | `array<object>` | task views (keys of `task.get`) |
| `total` | `int` |  |
| `hasMore` | `bool` |  |

```json
{"type":"sd","action":"task.list","reqId":"m-1","ok":true,"data":{"tasks":[{}],"total":0,"hasMore":true}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `TaskRepository.list`; Tasks  
**Source:** lib/data/repositories/task_repository.dart; lib/data/models/task.dart

### `task.get`

**Name:** `task.get` (WS request)  
**Purpose:** One task.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |

```text
/sd task.get {"id":0,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `task.id` | `int` |  |
| `task.title` | `string` |  |
| `task.description` | `string` |  |
| `task.creator` | `string` |  |
| `task.creatorName` | `string` |  |
| `task.assignee` | `string` |  |
| `task.assigneeName` | `string` |  |
| `task.due` | `int?` | epoch ms |
| `task.priority` | `string` | unknown = `normal` |
| `task.status` | `string` | default `open` |
| `task.created` | `int` |  |
| `task.updated` | `int` |  |
| `task.doneTs` | `int?` |  |
| (a bare view) | `object` | also accepted |

```json
{"type":"sd","action":"task.get","reqId":"m-1","ok":true,"data":{"task":{"id":0,"title":"<title>","description":"<description>","creator":"<creator>","creatorName":"<creatorName>","assignee":"<assignee>","assigneeName":"<assigneeName>","due":0,"priority":"<priority>","status":"<status>","created":0,"updated":0,"doneTs":0}}}
```

**Errors:** No task in the answer = `error`.  
**Pushes triggered:** none noted.  
**Called from:** `TaskRepository.get`  
**Source:** lib/data/repositories/task_repository.dart

### `task.create`

**Name:** `task.create` (WS request)  
**Purpose:** Create a task.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `title` | `string` | y |  |
| `description` | `string` | n |  |
| `due` | `int` | n | epoch ms (`TaskFormRules.dueOf`) |
| `priority` | `string` | y |  |
| `assignee` | `string` | n | absent = me |

```text
/sd task.create {"title":"<title>","description":"<description>","due":0,"priority":"<priority>","assignee":"<assignee>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `task.id` | `int` |  |
| `task.title` | `string` |  |
| `task.description` | `string` |  |
| `task.creator` | `string` |  |
| `task.creatorName` | `string` |  |
| `task.assignee` | `string` |  |
| `task.assigneeName` | `string` |  |
| `task.due` | `int?` | epoch ms |
| `task.priority` | `string` | unknown = `normal` |
| `task.status` | `string` | default `open` |
| `task.created` | `int` |  |
| `task.updated` | `int` |  |
| `task.doneTs` | `int?` |  |

```json
{"type":"sd","action":"task.create","reqId":"m-1","ok":true,"data":{"task":{"id":0,"title":"<title>","description":"<description>","creator":"<creator>","creatorName":"<creatorName>","assignee":"<assignee>","assigneeName":"<assigneeName>","due":0,"priority":"<priority>","status":"<status>","created":0,"updated":0,"doneTs":0}}}
```

**Errors:** Server words (`invalid`, `forbidden`).  
**Pushes triggered (expected; not traced in server code):** `task_assigned`  
**Called from:** `TaskRepository.create`  
**Source:** lib/data/repositories/task_repository.dart; lib/features/tasks/models/task_form_rules.dart

### `task.update`

**Name:** `task.update` (WS request)  
**Purpose:** Change a task. Only changed keys.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `title` | `string` | n |  |
| `description` | `string` | n |  |
| `due` | `int` | n |  |
| `priority` | `string` | n |  |
| `status` | `string` | n |  |

```text
/sd task.update {"id":0,"title":"<title>","description":"<description>","due":0,"priority":"<priority>","status":"<status>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `task.id` | `int` |  |
| `task.title` | `string` |  |
| `task.description` | `string` |  |
| `task.creator` | `string` |  |
| `task.creatorName` | `string` |  |
| `task.assignee` | `string` |  |
| `task.assigneeName` | `string` |  |
| `task.due` | `int?` | epoch ms |
| `task.priority` | `string` | unknown = `normal` |
| `task.status` | `string` | default `open` |
| `task.created` | `int` |  |
| `task.updated` | `int` |  |
| `task.doneTs` | `int?` |  |

```json
{"type":"sd","action":"task.update","reqId":"m-1","ok":true,"data":{"task":{"id":0,"title":"<title>","description":"<description>","creator":"<creator>","creatorName":"<creatorName>","assignee":"<assignee>","assigneeName":"<assigneeName>","due":0,"priority":"<priority>","status":"<status>","created":0,"updated":0,"doneTs":0}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered (expected; not traced in server code):** `task_updated`  
**Called from:** `TaskRepository.update`  
**Source:** lib/data/repositories/task_repository.dart

### `task.send`

**Name:** `task.send` (WS request)  
**Purpose:** Hand a task on.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `int` | y |  |
| `to` | `string` | y | user name |

```text
/sd task.send {"id":0,"to":"<to>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `task.id` | `int` |  |
| `task.title` | `string` |  |
| `task.description` | `string` |  |
| `task.creator` | `string` |  |
| `task.creatorName` | `string` |  |
| `task.assignee` | `string` |  |
| `task.assigneeName` | `string` |  |
| `task.due` | `int?` | epoch ms |
| `task.priority` | `string` | unknown = `normal` |
| `task.status` | `string` | default `open` |
| `task.created` | `int` |  |
| `task.updated` | `int` |  |
| `task.doneTs` | `int?` |  |

```json
{"type":"sd","action":"task.send","reqId":"m-1","ok":true,"data":{"task":{"id":0,"title":"<title>","description":"<description>","creator":"<creator>","creatorName":"<creatorName>","assignee":"<assignee>","assigneeName":"<assigneeName>","due":0,"priority":"<priority>","status":"<status>","created":0,"updated":0,"doneTs":0}}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered (expected; not traced in server code):** `task_assigned`  
**Called from:** `TaskRepository.send`  
**Source:** lib/data/repositories/task_repository.dart

### `task_assigned`

**Name:** `task_assigned` (WS push (sd_event))  
**Purpose:** A task reached me.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `task` | `object` | a task view |

```json
{"type":"sd_event","event":"task_assigned","data":{"task":{}}}
```

**Handled by:** `TaskRepository`, `FeedRepository`  
**Source:** lib/data/repositories/task_repository.dart

### `task_updated`

**Name:** `task_updated` (WS push (sd_event))  
**Purpose:** A task changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `task` | `object` | a task view |

```json
{"type":"sd_event","event":"task_updated","data":{"task":{}}}
```

**Handled by:** `TaskRepository`, `FeedRepository`  
**Source:** lib/data/repositories/task_repository.dart

## Notifications and push tokens

**Push tokens:** no call is made. `PushTokenRegistry` keeps the token on the phone; `push.register` and `push.unregister` are only proposed in a plan: NOT FOUND IN CODE. Source: lib/data/notifications/push/push_token_registry.dart. The feed is used over the socket only (the server also has `GET /api/sd/feed`, not called).

### `feed.summary`

**Name:** `feed.summary` (WS request)  
**Purpose:** Notification counts.

**Request payload**
No keys.

```text
/sd feed.summary {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `high` | `int` |  |
| `medium` | `int` |  |
| `low` | `int` |  |
| `resolved` | `int` |  |
| `unread` | `int` |  |
| `total` | `int` |  |

```json
{"type":"sd","action":"feed.summary","reqId":"m-1","ok":true,"data":{"high":0,"medium":0,"low":0,"resolved":0,"unread":0,"total":0}}
```

**Errors:** The generic ones (see Overview).  
**Pushes triggered:** none noted.  
**Called from:** `FeedRepository.refresh`  
**Source:** lib/data/repositories/feed_repository.dart; lib/features/notifications/models/feed_item.dart

### `feed.list`

**Name:** `feed.list` (WS request)  
**Purpose:** A page of notifications.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `priority` | `string` | y | `all` or one priority |
| `unreadOnly` | `bool` | n | `true` only |
| `limit` | `int` | y | 50 |
| `before` | `int` | n | `ts` of the oldest shown |
| `beforeId` | `string` | n | its id |

```text
/sd feed.list {"priority":"<priority>","unreadOnly":true,"limit":0,"before":0,"beforeId":"<beforeId>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `notifications[].id` | `string` |  |
| `notifications[].priority` | `string` |  |
| `notifications[].category` | `string?` |  |
| `notifications[].title` | `string` |  |
| `notifications[].message` | `string` |  |
| `notifications[].ts` | `int` |  |
| `notifications[].icon` | `string?` |  |
| `notifications[].read` | `bool` |  |
| `notifications[].actionType` | `string?` |  |
| `notifications[].actionLabel` | `string?` |  |
| `notifications[].chatId` | `string?` |  |
| `notifications[].ref` | `object` |  |
| `notifications[].count` | `int` |  |
| `notifications[].resolved` | `bool` |  |
| `notifications[].resolvedTs` | `int?` |  |
| `notifications[].e2e` | `bool` |  |
| `notifications[].from` | `string?` |  |
| `notifications[].chat` | `object?` | `{scope, with |
| `notifications[].outcome` | `string?` |  |
| `notifications[].source` | `string?` |  |
| `notifications[].httpStatus` | `int?` |  |
| `notifications[].data` | `object?` |  |
| `notifications[].via` | `string?` |  |
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |
| `hasMore` | `bool` |  |

```json
{"type":"sd","action":"feed.list","reqId":"m-1","ok":true,"data":{"notifications":[{"id":"<id>","priority":"<priority>","category":"<category>","title":"<title>","message":"<message>","ts":0,"icon":"<icon>","read":true,"actionType":"<actionType>","actionLabel":"<actionLabel>","chatId":"<chatId>","ref":{},"count":0,"resolved":true,"resolvedTs":0,"e2e":true,"from":"<from>","chat":{},"outcome":"<outcome>","source":"<source>","httpStatus":0,"data":{},"via":"<via>"}],"counts":{},"hasMore":true}}
```

**Errors:** Error state only when nothing is held.  
**Pushes triggered:** none noted.  
**Called from:** `FeedRepository`; Notifications  
**Source:** lib/data/repositories/feed_repository.dart; lib/features/notifications/models/feed_item.dart

### `feed.read`

**Name:** `feed.read` (WS request)  
**Purpose:** Mark read or unread.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `ids` | `array<string>` | n |  |
| `read` | `bool` | n | `false` = unread |
| `all` | `bool` | n | `true` instead of `ids` |

```text
/sd feed.read {"ids":["<ids>"],"read":true,"all":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd","action":"feed.read","reqId":"m-1","ok":true,"data":{"counts":{}}}
```

**Errors:** Optimistic: rolled back on an error.  
**Pushes triggered (expected; not traced in server code):** `feed_changed`  
**Called from:** `FeedRepository.setRead`, `markAllRead`  
**Source:** lib/data/repositories/feed_repository.dart

### `feed.resolve`

**Name:** `feed.resolve` (WS request)  
**Purpose:** Resolve one or all.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | n |  |
| `all` | `bool` | n |  |

```text
/sd feed.resolve {"id":"<id>","all":true,"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `notification` | `object?` | the item (one id) |
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd","action":"feed.resolve","reqId":"m-1","ok":true,"data":{"notification":{},"counts":{}}}
```

**Errors:** Optimistic: rolled back on an error.  
**Pushes triggered (expected; not traced in server code):** `feed_changed` / `feed_item`  
**Called from:** `FeedRepository`  
**Source:** lib/data/repositories/feed_repository.dart

### `feed.dismiss`

**Name:** `feed.dismiss` (WS request)  
**Purpose:** Remove one.

**Request payload**

| Key | Type | Required | Notes |
|---|---|---|---|
| `id` | `string` | y |  |

```text
/sd feed.dismiss {"id":"<id>","reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd","action":"feed.dismiss","reqId":"m-1","ok":true,"data":{"counts":{}}}
```

**Errors:** Optimistic: rolled back on an error.  
**Pushes triggered (expected; not traced in server code):** `feed_removed`  
**Called from:** `FeedRepository.dismiss`  
**Source:** lib/data/repositories/feed_repository.dart

### `feed.clear`

**Name:** `feed.clear` (WS request)  
**Purpose:** Remove the resolved ones.

**Request payload**
No keys.

```text
/sd feed.clear {"reqId":"m-1"}
```

**Response** (success `data`)

| Key | Type | Notes |
|---|---|---|
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd","action":"feed.clear","reqId":"m-1","ok":true,"data":{"counts":{}}}
```

**Errors:** Optimistic: rolled back on an error.  
**Pushes triggered (expected; not traced in server code):** `feed_removed`  
**Called from:** `FeedRepository.clearResolved`  
**Source:** lib/data/repositories/feed_repository.dart

### `feed_item`

**Name:** `feed_item` (WS push (sd_event))  
**Purpose:** A new or changed notification.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `notification.id` | `string` |  |
| `notification.priority` | `string` |  |
| `notification.category` | `string?` |  |
| `notification.title` | `string` |  |
| `notification.message` | `string` |  |
| `notification.ts` | `int` |  |
| `notification.icon` | `string?` |  |
| `notification.read` | `bool` |  |
| `notification.actionType` | `string?` |  |
| `notification.actionLabel` | `string?` |  |
| `notification.chatId` | `string?` |  |
| `notification.ref` | `object` |  |
| `notification.count` | `int` |  |
| `notification.resolved` | `bool` |  |
| `notification.resolvedTs` | `int?` |  |
| `notification.e2e` | `bool` |  |
| `notification.from` | `string?` |  |
| `notification.chat` | `object?` | `{scope, with |
| `notification.outcome` | `string?` |  |
| `notification.source` | `string?` |  |
| `notification.httpStatus` | `int?` |  |
| `notification.data` | `object?` |  |
| `notification.via` | `string?` |  |
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd_event","event":"feed_item","data":{"notification":{"id":"<id>","priority":"<priority>","category":"<category>","title":"<title>","message":"<message>","ts":0,"icon":"<icon>","read":true,"actionType":"<actionType>","actionLabel":"<actionLabel>","chatId":"<chatId>","ref":{},"count":0,"resolved":true,"resolvedTs":0,"e2e":true,"from":"<from>","chat":{},"outcome":"<outcome>","source":"<source>","httpStatus":0,"data":{},"via":"<via>"},"counts":{}}}
```

**Handled by:** `FeedRepository`, `WorkspaceRepository`; local notification  
**Source:** lib/data/repositories/feed_repository.dart

### `feed_removed`

**Name:** `feed_removed` (WS push (sd_event))  
**Purpose:** Notifications removed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `ids` | `array<string>` |  |
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd_event","event":"feed_removed","data":{"ids":["<ids>"],"counts":{}}}
```

**Handled by:** `FeedRepository`  
**Source:** lib/data/repositories/feed_repository.dart

### `feed_changed`

**Name:** `feed_changed` (WS push (sd_event))  
**Purpose:** Read state changed.

**Request payload**
None (the server sends it).

**Push payload**

| Key | Type | Notes |
|---|---|---|
| `ids` | `array<string>` |  |
| `read` | `bool` | default true |
| `counts` | `object` | `{high, medium, low, resolved, unread, total}` (int) |

```json
{"type":"sd_event","event":"feed_changed","data":{"ids":["<ids>"],"read":true,"counts":{}}}
```

**Handled by:** `FeedRepository`  
**Source:** lib/data/repositories/feed_repository.dart

### `submission_notice`

**Name:** `submission_notice` (WS push (sd_event))  
**Purpose:** Something the feed should re-read.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `FeedRepository` (debounced refresh)  
**Source:** lib/data/repositories/feed_repository.dart

### `broadcast`

**Name:** `broadcast` (WS push (sd_event))  
**Purpose:** An announcement.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `FeedRepository` (debounced refresh)  
**Source:** lib/data/repositories/feed_repository.dart

## Sync and offline

SQLite is what the screens read; calls only write into it.
- **On every `welcome`:** `/conversations`, `/groups`, `/hosts`, `conv.list`, `/history` latest pages (back up to 10 pages until the last known id appears), `/history self`, `submissions.list`, `options.list`, `e2e.status`, `msg.pins` (My Work Space, open chats, chats with pins), `msg.saved`, thread names, then the outbox flush.
- **Outbox:** one chat command in flight per conversation, paced under 30 per 10 s, same `cid` on retry, dropped as unconfirmed after 23 h. Forms are never queued.
- **Read budget:** every list read shares `ReadGate`: 20 reads per 10 s, one at a time, 300 ms apart.
- **Offline:** login, uploads, form submits, Smart View and AI need a connection.
Source: lib/data/repositories/message_repository.dart, lib/data/socket/read_gate.dart, CLAUDE.md "Offline".

### `resync`

**Name:** `resync` (WS push (sd_event))  
**Purpose:** The server asks for lists to be read again.

**Request payload**
None (the server sends it).

**Push payload**
No keys read.

**Handled by:** `TicketRepository`, `SmartViewRepository`, `WorkspaceRepository`, `ConversationRepository`  
**Source:** lib/data/records/record_commands.dart; lib/data/repositories/ticket_repository.dart

## Debug or diagnostic calls

**Debug and profile builds only.** `/debug/socket` sends whatever is typed (any line or `sd` action). `SubmissionRepository.debugCidTest` sends `tstruct.submit` twice with one `cid`. `SampleForms` reads `tstruct.get` / `tstruct.user.get` for `sample_*` forms. `/debug/form-json` sends nothing.

### `GET /api/sd/version`

**Name:** `GET /api/sd/version` (HTTP GET)  
**Purpose:** Server environment and release, printed once at startup (debug and profile only).

**Request payload**
No keys.

**Response** (success)

| Key | Type | Notes |
|---|---|---|
| `environment` | `string` |  |
| `release` | `string` |  |

```json
{"environment":"<environment>","release":"<release>"}
```

**Errors:** Logged only (4 s timeout, no retry).  
**Pushes triggered:** none noted.  
**Called from:** `_logEnvironment`  
**Source:** lib/core/routes/initial_binding.dart; lib/data/api/api_client.dart

## Findings

### Hard-coded paths and action names found at call sites

- **HTTP paths:** none. Every Connectum path comes from `ApiEndpoints` (guard: `test/core/no_hardcoded_endpoints_test.dart`); Google URLs come from `GoogleEndpoints`. Query strings are added at the call site (`connectCard`, `cities`, `search`, form files `name`).
- **Action names:** many `sd` actions and every chat command word were string literals at call sites (forms, options, people, connect, profile, conversations, feed, encryption, saved views, AI; `connect.` + a suffix in `ConnectRepository`). They are now constants in `lib/core/network/ws_actions.dart` (`WsActions`, `WsCommands`), with no change in what is sent. Records, tasks, saved / pinned messages and Smart View already had constants (`RecordCmd`, `TaskCmd`, `MarkCmd`, `SvCmd`).
- **Still literals:** the names of pushes (`type` / `event`) where they are listened for, outside `RecordEvents`, `MarkEvents` and `SvEvents`; the redaction list in `lib/core/log/log_redaction.dart`; log labels. The coverage test therefore checks requests and endpoints, not pushes.

### Where this differs from the BE forms doc (`docs/Connectum_Forms_and_Fields_for_Mobile.md`)

| Doc says | Code says |
|---|---|
| On the socket `error.retryAfter` sits next to `code` and `message` | That is the HTTP wrapper (`sd_http.erl`). The socket envelope (`sd_cmds.erl` `err/5`) has only `code`, `message`, `details`; a wait time there would be inside `details` |
| No property `hiddenFields` exists | `sd_config.erl` adds `hiddenFields` to the `structures` entry of record lists, and the app reads it |
| `submissions.update` with a non-integer `id` → `bad_request` "id (number) and changes are required." | `sd_cmds_forms.erl` answers `invalid` "id (number) is required." |
| Compare `rev` after re-reading `tstruct.get` | `tstruct.user.get` and `tstruct.user.open` send no `rev`, so a change of a person's own form cannot be seen that way |
| Command rate numbers NOT VERIFIED | `chat.hrl`: 30 per 10 s; `/cmds`, `/cmdcomplete` 120 |
| The web asks choices with `datasource.run`; either works | The app uses `form.options` only |

## Open questions for BE

NOT FOUND IN CODE, ready to paste:

1. **Timesheets:** is there any timesheet action or endpoint meant for mobile? The app calls none.
2. **Push tokens:** `push.register` / `push.unregister` are only proposed. What are the final names, payloads and replies?
3. **Option icon and colour:** `options.list` entries carry no icon or colour the app reads, and `options.categories` no colour. Is there such a key?
4. **`rev` for people's forms:** `tstruct.user.get` and `tstruct.user.open` send no `rev` on `origin/dev`. Can they?
5. **`cfg.lookups` and `roles`:** a list with `source: "roles"` that carries no options falls back to `cfg.lookups`, which has no `roles` key. Where should the phone read roles?
6. **`users` / `people` fallback:** the app asks `users.search {"q":""}`; in strict mode that finds nobody. Is `users.colleagues` the right call?
7. **Punch In:** please send the current real definition (with the key field), its option's `targetScope`, and the real refusal of a second punch. Ours is reconstructed.
8. **Real submit replies:** the full `data` of `tstruct.submit` / `tstruct.user.submit` (all keys of `submission`, `message`, thread keys), saved and pending.
9. **`form.inherit`, `link.open`, `option.run`, `care.summary`:** please give full reply samples; the app reads only the keys listed.
10. **Push payloads:** please give samples of `submission_approved`, `submission_notice`, `broadcast`, `group_system` and `resync`; the app reads no or few keys.
11. **Submissions:** please give the full list of `approval` and `rejection` keys on a submission.
12. **Pushes per call:** please confirm the "Pushes triggered" line of the cards (who receives which `sd_event` / frame after each action).
13. **Wait times on the socket:** which `sd` actions send a wait time, and as `error.details.retryAfter`?

## What to capture from the running app

Use `/debug/form-json` → "Last socket frames" (debug or profile build), then replace the samples:

| Do this | Copy | Replaces |
|---|---|---|
| Open Punch In online | the definition export, and `tstruct.get` / `tstruct.user.get` | `punch_in_RECONSTRUCTED.json`, `punch_in.request.get.json` |
| Submit Punch In | `tstruct.submit` or `tstruct.user.submit` | `punch_in.request.submit.json`, `punch_in.response.submit.ok.json` |
| Submit it a second time the same day | the same action | `punch_in.response.submit.invalid.json` and the RECONSTRUCTED refusal |
| Submit the all-types form (or any form) with a bad value | the submit action, `push form_message` | `all_field_types.response.submit.*.json` |
| Open a form with a dependent drop-down | `form.options`, `form.inherit` | the examples on those cards |
| Open the Forms sheet | `options.list`, `options.categories` | the examples; answers question 3 |
