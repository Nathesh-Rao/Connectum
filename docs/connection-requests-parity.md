# Connection requests and type parity: web vs mobile (4 Dec 2026)

Web source: `~/Development/Axi-apps` at the local ref `origin/main` (`6bf8a7ec`, 1 Dec 2026), read only. Nothing was fetched.
Paths below: `web/` = `connectum/chat-app/features/connectumChat/`, `be/` = `connectum/connectum-backend/src/`.

## 1. Connection requests on the web

A connection request is **not a chat message and has no list of its own**. It is a request in the one approval list (`req.list`), of type `associate`. Related types: `membership` ("one more connection of mine"), `handover` (introduction), `group_invite`.

### 1.1 Calls, replies and events

| What | Wire | Reply / payload | Source |
|---|---|---|---|
| Create | `/sd assoc.invite {"to":"<username, e-mail or mobile>"}` | `{request: <view>}`. Errors `invalid`, `not_found`, `already_associated`, `forbidden`, `duplicate` | `be/core/sd_cmds_people.erl`, `be/people/sd_reqs.erl` (`create_associate`) |
| Introduce | `/sd assoc.handover {"person","to"}` | `{request}` (type `handover`) | same |
| Read | `/sd req.list {"status":"all"}` | `{requests, total, offset, limit, hasMore}`; at most 200 a page | `web/utils/useApprovals.js` |
| Answer | `/sd req.respond {"id", "action": "accept"\|"reject"\|"ignore", "reason"?}` | `{request}` | `useApprovals.js`, `sd_reqs:respond` |
| Remove a connection | `/sd assoc.remove {"user"}` | `{removed:true}`; `not_found`, `not_allowed` (host links) | `web/components/ChatModals.jsx` |
| My connections | `/sd assoc.list {}` | `{associates:[{user, relation, online, careThread?, threadOnly?}]}` | `ConnectumChatScreen.jsx` |
| Incoming | event `request_created` (to the approvers) | the request view | `sd_reqs:announce_created` |
| Answered | event `request_resolved` (to sender and approvers) | the request view, `status`, `resolvedBy`, `resolvedByName`, `resolvedTs` | `sd_reqs:resolve` |
| Connected or removed | event `associations_changed` (both people) | `{}` (a hint) | `be/people/sd_users.erl` |
| Membership added | event `membership_added` | `{by}` | `sd_reqs:on_accept` |
| Handed over | event `associate_connected` | `{user, via, from}`; the web has no handler, a feed item says it | `sd_reqs:tell_receiver` |
| Refused message | frame `error` `{code:"not_associated"\|"not_allowed", text, to, conv:"dm:<user>", sent:false}` | | `ConnectumChatScreen.jsx` (`markMessageRefused`) |

Request view: `id, type, status (pending|accepted|rejected|ignored), from, fromName, subject, subjectName, approvers[], data{label|to|group|…}, createdTs, resolvedTs, resolvedBy, resolvedByName, resolvedByDesignation, direction, canRespond, toName`.

**Not on the web (none found):** cancel a sent request, block a person, report a person. `ignore` is the approver's "Dismiss" and cannot be used by the sender.

### 1.2 Where the web shows it

| Place | What | Source |
|---|---|---|
| My Work Space | Card per waiting non-form request: title "Connection request", rows From and Request ("X wants to connect with you."), status "Waiting for you", buttons Approve / Reject. Reject answers at once; a sign-up first offers an optional reason | `web/utils/approvalCards.js`, `components/ApprovalCardActions.jsx` |
| My Work Space | Outcome cards (newest 20): "Your connection request was approved", "You declined X's connection request"; rows By or For, Request, Reason | `approvalCards.js` |
| Chat with that person | The same waiting card for any request they raised; outcome cards between the two of you | `approvalCards.js` |
| Chat with that person | Refused message: "Not sent", a system line (server text, else "You can't message this person yet.") with **Ask to connect**; after it "Connection request sent to @x. You can message them once they accept." | `ConnectumChatScreen.jsx` |
| Outgoing, nothing refused | Nothing in the chat. The Approvals dialog shows "Waiting for their agreement" | `modals/ApprovalsPanel.jsx` |
| Chat list | No Requests entry, section or badge. Every connection with no chat yet has a row (designation or status, else "Tap to chat in workspace"; time "available") | `utils/sidebarRows.js` |
| Banner | "N requests waiting for your decision" / Review, or for entry requests only "N Users Waiting for Entry Approval" / Review & Allow Entry; 8 seconds | `components/ChatScreen.jsx` |
| Toasts | "A new request is waiting for you from X", "New sign-up waiting for you: X", "A new connection was added to your account", "Connection request sent to @x", "Disconnected @x" | `chatEvents/workspace.js`, `ConnectumChatScreen.jsx` |
| Approvals dialog | Buttons by type: "Accept Introduction" / "Decline"; membership "Approve" / "Decline"; others "Allow Entry to Chat" / "Reject Access"; plus "Dismiss" | `ApprovalsPanel.jsx` |
| Directory | Disconnect, confirm "Disconnect @x?" (button "Disconnect") | `modals/AssociatesModal.jsx` |
| Notification text (server) | "X wants to connect with you." | `sd_reqs:request_text`, `be/forms/sd_feed.erl` |

## 2. Message and card types on the web

Source: `web/components/MessageList.jsx`, `utils/chatMessages.js`, `chatEvents/*`. WS = My Work Space, DM = personal chat, G = group.

| Type key | Views | Layout and actions | Chat list preview | Mobile |
|---|---|---|---|---|
| `text` (and emoji only) | all | bubble; reply, react, edit, forward, delete | text; group "sender: text" | had it |
| `file` | all | file row, download | 📎 name | had it; preview fixed |
| `image` / `video` | all | media | 📷 Photo / 🎥 Video | had it; preview fixed |
| `audio` | all | voice bubble | 🎙️ Voice note | had it |
| `gallery` | all | several files | 📎 N attachments | had it |
| forwarded (text prefix) | all | "Forwarded by" banner | ↪ name: preview | banner had; preview added |
| reply (`replyTo`) | all | quote | as its kind | had it |
| link preview (`preview*`) | all | card under text | as text | **added** (no picture) |
| `card` from a form | all | rows, Edit, History, record actions | form line | had it |
| `card` submission / record | WS, threads | rows, Edit or "Fix and send again", History | n/a | had it |
| `card` approval, waiting | WS (non-form), DM | Approve, Reject (form: Approve, Decline, Return) | form: "<caption> waiting for your approval" | DM had it; **WS added** |
| `card` approval, outcome | WS, DM | status only | n/a | DM had it; **WS added**, web titles added |
| `card` API message | WS | tag "Succeeded · HTTP n", "from source", text, "The response", Mark resolved, Dismiss | n/a | **added** |
| `system` group line | G, threads | centred line (live only) | n/a | **added** |
| `system` refused message | DM | line + Ask to connect | n/a | **added** |
| `system` `#` result | all | centred line | n/a | had it |
| added to a group (event) | list | toast | "Added by x" / "You have been added to the thread" / "Group created" | **added** |
| deleted | all | removed from the thread | n/a | had it |
| encrypted, unreadable | DM, G | placeholder | "Encrypted message" | had it |
| `summary` (AI summary card) | thread | assistant card | n/a | mobile has its own summary screen |
| `ai` (inline assistant) | thread, WS | card | n/a | mobile has its own AI screens |
| Data Bin report (`reportJob`) | AI replies | download, open report | n/a | not built (gap) |
| task card | not found in the renderer | | | |
| call or meeting item, poll | not found | | | |
| unknown kind | falls to text | | | neutral fallback card (had it) |

## 3. Chat list on the web

Source: `web/components/WorkspaceChatsSlider.jsx`, `utils/sidebarRows.js`, `utils/chatCategory.js`.

- Sources: `/conversations`, `/groups`, `/hosts`, `conv.list`, `assoc.list`, and in open mode the online directory.
- Order: My Work Space on top, then by last activity; rows with none keep their order. The web has no pin. The organise-by modes in `chatOrganiser.js` are not reachable (`organiseBy` is fixed to `"none"`).
- Tabs: All, Chats, Threads (only while one exists, unread badge), Saved (bookmarked messages).
- Sections: "Active conversations" with a count; an "Archived (n)" row and view. Archive and mute are kept in the browser (`utils/chatPrefs.js`).
- Row: title, time, preview (or "Waiting on you: …", or "Draft: …"), unread badge, muted icon, presence dot, status line, kind and designation line. No typing line in the list. No mention badge found.
- Search: name, title and preview.

## 4. Gap table

| Web behaviour | Mobile before | Now |
|---|---|---|
| Waiting and outcome request cards in My Work Space | none | done |
| Web titles and rows for connection, sign-up, introduction, invitation, outcomes | generic | done (chat and My Work Space; the Inbox is unchanged) |
| Approve / Reject answers | done through the shared action bar | unchanged: Approve / Decline with the app's confirm sheet; never Dismiss |
| Answer shows at once, rolls back on error | waited for the server | done for `associate`, `membership`, `handover` |
| Refused message with Ask to connect | failed bubble only | done (uses the web's fallback words, not the server's text) |
| `assoc.remove` with confirmation | none | done, on the chat info page of a connected person |
| `associations_changed` | ignored | done |
| `membership_added` | ignored | done (notice, `assoc.list`, `options.list`) |
| Notices on `request_created` | feed notification only | done |
| Requests banner (8 s) | none | done, in My Work Space only |
| Rows for connections with no chat | none | done (not in open-mode "online directory" rows; thread-only people left out) |
| Previews per type | caption or file name | done |
| Group system lines | not drawn | done (this session only, as the web) |
| `group_deleted` | deleted message | unchanged |
| API message cards | none | done; the text is the feed's 200-character clip |
| Link preview | none | done; the picture is not fetched (privacy) |
| Saved tab (`msg.saved`) and saving chat messages | workspace notes only | **not done** |
| Archived row and view; archive and unarchive actions | archived rows hidden | **not done** |
| "Draft: …" line and keeping drafts | none | **not done** |
| "Waiting on you: <note>" line | none | **not done** |
| "Active conversations" count, status text line | none | **not done** (no room in the row design) |
| Data Bin report card | none | **not done** |
| Pin | mobile has `conv.pin` | kept |

No database change was needed: `messages.preview_json` has existed since version 1.

## 5. Open questions for BE

1. Can the sender cancel a pending `associate` request? There is no call for it.
2. Is there any block or report of a person? None was found.
3. `group_system` has no id and is not in `history`. Should these lines be stored?
4. `request_resolved` reaches `from` and `approvers` only. For `handover` and `membership`, how should the subject learn the outcome live?
5. The web banner counts every pending request, including ones the viewer sent. Mobile counts only those the viewer may answer. Is the web count intended?
6. `req.list` has no read by id; a request older than 1000 entries cannot be fetched.
7. The feed clips an API message to 200 characters on mobile. Is there a call for the full text?
