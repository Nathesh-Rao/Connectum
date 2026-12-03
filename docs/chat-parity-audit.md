# Chat and chat list parity: web vs mobile (audit, 2 Dec 2026)

Web paths are in `~/Development/Axi-apps/connectum` at `origin/main` (read only; the local checkout is 44 commits behind, so every line number below is from `origin/main`). `ccs` = `chat-app/features/connectumChat/ConnectumChatScreen.jsx`, `wcs` = `components/WorkspaceChatsSlider.jsx`, `cards` = `utils/approvalCards.js`.

## 0. Root cause: why approval cards are missing on mobile

**An approval card is not a chat message.** The server never sends one in `history`, `conv.list` or a live message event, so there is nothing on the wire for mobile to drop. The web builds them on the screen:

- `ccs:1515` calls `approvalCards(approvals, me, {workspace, chatUser})` and merges the result into the thread by time (`mergeByTime`, `ccs:1517`). The input is the one request list the screen keeps (`useApprovals`, i.e. `req.list` + `request_created` / `request_resolved`), the same list the Inbox uses.
- `ccs:1424-1443` does the same for the chat list: `waitingFormSenders(approvals)` adds a direct row for every sender whose form waits for me (even a non-contact), sets `preview = "<form caption> waiting for your approval"` and `unread = max(server unread, waiting count)`.

Mobile has no counterpart:

- `lib/features/conversation/conversation_controller.dart:914` (`_rebuild`) builds the thread only from the stored `messages` rows (history, live events, outbox). `ApprovalRepository` is not a dependency of `ConversationController` or `ChatsController` (`grep ApprovalRepository lib/features/conversation lib/features/chats` finds nothing), and `ChatItemKind` (`lib/features/conversation/models/chat_item.dart:5`) has no approval kind.
- `lib/features/conversation/conversation_view.dart:271` (`_row`) has no branch for one.
- The Approvals list in the Inbox works because `ApprovalRepository.all` (`lib/data/repositories/approval_repository.dart:38`) is read by the Inbox only; the repository is also started only by the Inbox (`inbox_controller.dart:430`), so before the Inbox is opened it is empty.
- The chat list row (`lib/features/chats/chats_controller.dart:138`, `_source`) comes straight from `ConversationRepository`; nothing adds waiting senders or the waiting preview/unread.

No BE change is needed for the cards: the data is `req.list` which mobile already reads.

## 1. Recent chats list

### Web (`origin/main`)

| Topic | Web |
|---|---|
| Source | Socket only: `/conversations` (`chatEvents/history.js:onConversations`, DMs with a last message: `with`, `text`, `ts`), `/groups`, `/hosts`, `conv.list {full}` (unread, pin, mute, archive), plus the online/associate lists (`utils/sidebarRows.js:buildConversations`) which add placeholder rows (web only). |
| Order | `byRecentActivity` (`sidebarRows.js`, `wcs:134`): by `lastTs` desc, stable; My Work Space pinned on top (`pinWorkspaceGroup`, `wcs:175`). The web has no pin of its own. |
| Tabs | `CHAT_FILTERS` (`utils/chatCategory.js`): **All, Chats, Threads, Saved**. Threads only while a thread exists (`wcs:242`). `Chats` = not My Work Space, not a shared thread, not a host chat. `Saved` replaces the list by the bookmarked messages (`msg.saved {limit, offset}` -> `{items, total}`, `SavedMessagesList.jsx`). Only Threads has a count badge (sum of unread). |
| Never listed | `room-general`, "General Broadcast"; a record conversation whose structure has `recordThreadInList:false` (outside Threads); archived (unless "archived only"). |
| Count | "Active conversations" heading with a count of the listed rows (`wcs:329`). |
| Row fields | title (`chatTitle`), time, preview (`c.preview`, or "Waiting on you: `pendingNote`", or a draft), unread badge, muted icon, presence dot from the online list, the person's status line (`c.status`) when it differs from the preview, third line `typeLine` = kind label + " · " + designation ("Direct message · Manager"). |
| Preview rules | text with the forward line parsed; attachment gives "📎 ..." text (`getAttachmentPreviewText`); a form message gives its one-line text; a waiting approval from this person gives `"<caption> waiting for your approval"` (`ccs:1441`). |
| Unread | server `unread` (`conv.list`), set to 0 when the chat is opened (`ccs:644`, `markChatRead`); for a person with forms waiting for me: `max(unread, waiting count)` (`ccs:1441`), so it falls only when the request is answered, not when the chat is opened. |
| Live | `message`, `private`, `group_message` events update preview/time/unread; `request_created`/`request_resolved` re-read `req.list` and the card rows follow. |

### Mobile (before this change)

Loaded by `ConversationRepository` (`/conversations`, `/groups`, `/hosts`, `conv.list {full:true}`, `record.names`, `care.names`) into SQLite `conversations`; `ChatsController._apply` sorts (pinned first, then `lastTs`), `ChatFilter` applies the chips, `ConversationTile` draws the row. Live: socket events write SQLite, the list follows.

### Differences

| # | Topic | Web | Mobile before | Status |
|---|---|---|---|---|
| L1 | Waiting-form preview | "`<caption>` waiting for your approval" | last message text | **done** (Part B) |
| L2 | Unread of such a chat | max(server, waiting count) | server only | **done** |
| L3 | Chat of a sender with a waiting form that I have no chat with | row is added | not listed | **done** (in-memory row) |
| L4 | Tab "Chats" | no My Work Space, no threads, no hosts | "Direct & Teams": includes threads | **done** (renamed, threads out, same as web) |
| L5 | Tab "Saved" | bookmarked messages list (`msg.saved`) | none | follow-up (new list screen; call documented in `workspace-notifications.md:56`, not built) |
| L6 | "Active conversations" count | count next to the heading | none | **done** if the list header has room, else follow-up (see section 6) |
| L7 | Third line "Direct message · designation" | yes | "Direct message" only | **done** when `people.cards` is cached (`InboxRepository.cardOf`) |
| L8 | Presence/status line | dot + `c.status` line | dot on avatar + mood | partly present; status text line not drawn (row has no room) -> follow-up |
| L9 | Sort | `lastTs` only | pinned first, then `lastTs` | kept: the server has `conv.pin` (the web app does not use it) |
| L10 | General Broadcast | never | never (`showGeneralBroadcast=false`) | same |
| L11 | Search | name, title, preview | title and last text | same |
| L12 | Drafts ("Draft: ...") in the row | yes | none | follow-up |
| L13 | `pendingNote` ("Waiting on you: ...") | yes | none | follow-up (needs the task/pending source, `loadPending`) |
| L14 | Threads chip count, hidden record threads, thread titles | yes | yes | already done (`chat-filters-web-vs-mobile.md`) |

## 2. Message kinds

Wire: `history.list[].kind` is `"chat"` or `"form"` (`messages-and-receipts.md:74`). Everything else on the web is produced on the client.

| Kind | Web renders (`MessageList.jsx`) | Mobile parses / stores | Mobile renders | Mobile drops |
|---|---|---|---|---|
| text (`chat`) | text bubble, forward banner, reply quote, reactions, edited | `MessageRepository._upsert`, SQLite `messages.kind='chat'` | `MessageBubble` | no |
| file / image / video / audio / gallery | parsed from the text tag (`parseAttachmentFromText`) | same row, parsed by `AttachmentMessage` | `AttachmentView` | no |
| `form` | `formToCard` -> card (`msg.kind === "card"`) | `kind='form'`, `form` JSON in `form_json` | `AppFormCard` (`conversation_view.dart:312`) | no |
| approval request cards | client-built from `req.list` (`approvalCards.js`) | n/a (never a message) | none before this change | n/a, never built |
| outcome cards ("You approved ...") | client-built, in a chat with a person and My Workspace | n/a | none before | n/a |
| `summary` (AI chat summary) | client only (`CareSummaryCard`) | n/a | n/a | n/a |
| `ai` (inline AI) | client only | AI chat has its own screen | own screen | n/a |
| `system` (group system lines, `#` results) | client only | `group_system` only refreshes `/groups` (not stored); `#` results are `ChatItem.system` rows | `SystemRow` | group system lines are not drawn (follow-up, listed in `chat-message-ui-audit.md`) |
| polls | not found in the web renderer | n/a | n/a | n/a |
| unknown `kind` | falls through to the text branch | stored as is (`idText(item['kind'])`, no whitelist) | before: text bubble; **now: neutral fallback card** | not dropped |

The parse has **no whitelist**: `message_repository.dart:3150` stores whatever `kind` arrives. `_message` in `conversation_view.dart:312` drew every non-`form` kind as a text bubble.

## 3. Approval cards

Payload (`req.list` item / `request_created` / `request_resolved`, `docs/APPROVALS_AND_SIGNUP.md`): `id`, `type` (`onboarding`, `submission`, `membership`, `associate`, `handover`, `group_invite`, `host_transfer`), `status` (`pending`, `accepted`/`approved`, `rejected`, `ignored`), `canRespond`, `direction`, `from`, `fromName`, `subject`, `createdTs`, `resolvedBy(+Name,+Designation)`, `resolvedTs`, `reason`, `comment`, `returned`, `returnTo`, `canReturnToPrevious`, `previousApproverName/Active`, and `data` (`caption`, `tstruct`, `submissionId`, `message`, `stage`, `stages`, `summary:[{caption,value}]`, `returned:{...}`). Mobile parses all of it in `Approval.tryParse` (`lib/data/models/approval.dart`).

**Same request id, same model.** The chat card, the Inbox Approvals pane and the Inbox button use `ApprovalRepository.all` (`Approval`, key `id`). The web does the same (`useApprovals`). `req.respond` and the events write the one list, so a card in the chat and in the Inbox cannot disagree.

Card rules on the web (`cards`):

- Waiting for me: `status === "pending" && canRespond`, shown in the chat with the sender (`fromUser === chatUser`), for **every** type; a form only there (not in My Workspace); other kinds wait in My Workspace.
- Outcome: in a chat with a person, answered requests between the two of us (I answered theirs, or they answered mine), not `ignored`, newest 20.
- Actions: form = Approve, Decline, Return; other = Approve, Reject.

Kinds seen: record approval (`submission`), sign-up (`onboarding`), connection (`membership`/`associate`), introduction (`handover`), group invitation (`group_invite`), host transfer (`host_transfer`). The Inbox lists all of them (`ApprovalPane.isListed`: waiting, approved, declined, returned; dismissed/withdrawn are not listed, as on the web). Not listed in the Inbox: `ignored` (by design, same as web), and requests the person sent whose status is outside those (none seen). `leave request` is a `submission` with `caption`.

## 4. Gaps

BE gaps for Part A and B: **none**. Everything needed is already read by mobile.

Other gaps (not blocking):

- Approvals are memory only on mobile (`ApprovalRepository.all`, not SQLite). After a cold start with no connection no card can be drawn. A SQLite copy is a follow-up (needs a table, migration, scoping by org and user).
- "Saved" tab and message bookmarks (`msg.save`, `msg.saved`, `saved_changed`): documented, not built.
- The web unread rule keeps the waiting count after the chat is opened (it falls on answer). The task text says "drops to zero on open"; the web code does not do that for waiting forms. Mobile follows the web code. Ask if the other rule is wanted.
- The status text line (`c.status`) and the draft line need row space the current design does not have.

## 5. Implemented (2 Dec 2026)

Part A, approval cards in a direct chat
- `lib/data/models/approval_chat_cards.dart`: the web's card rules (`ApprovalChatCards.forPeer`, `waitingSenders`), pure.
- `ApprovalCardView` (in `inbox/widgets/approval_card.dart`) is the Inbox card without a controller; the Inbox `ApprovalCard` and the chat's `ChatApprovalCard` both use it (same header, status chip, "Show more", three actions, result strip).
- `ChatApprovals` (`features/conversation/chat_approvals.dart`) reads `ApprovalRepository.all` (the one list), answers through `ApprovalRepository.respond` with the existing `ApprovalAnswerSheet` and `ApprovalRules` gating. Answering in the chat or the Inbox, or a `request_resolved` event, updates both and the Inbox count.
- `ConversationController._rebuild` merges the cards into the thread by time (`ChatItemKind.approval`). Cards are not in `SelectableRow`, so there is no copy / reply / forward / select menu for them.
- Offline: buttons are replaced by a hint (`ApprovalTexts.offlineAnswer`); the card still draws from the list in memory.
- Unknown message kind: `UnsupportedMessageCard` ("This message type isn't supported on mobile yet" + time), one `AppLog.w` line with the kind name only.

Part B, chat list
- A DM whose sender has a form waiting for me shows "<caption> waiting for your approval" with a `fact_check` icon and unread = max(server, waiting count); a sender with no chat gets a row (`ChatsController._source`).
- Tab renamed "Chats" and now excludes threads (web `chatInCategory`).
- Third line "Direct message · <designation>" from `people.cards` (`InboxRepository.cardOf`).
- `ApprovalRepository.start(isKept: true)` from the Chats list keeps the list read for the whole session.

## 6. Follow-ups

- "Saved" tab (`msg.saved`, `msg.unsave`, `saved_changed`) and bookmarks.
- "Active conversations" count heading: the list has no heading row; adding one changes the design.
- Status text line and "Draft:" / "Waiting on you: <pendingNote>" lines: no row space.
- Outcome and approval cards when the card is for a non-DM (the web only draws them in DMs and My Workspace; My Workspace on mobile is a separate screen and does not draw them yet).
- Approvals are memory only: with no connection after a cold start there are no cards. A SQLite copy needs a table and migration.
- Search inside a conversation does not find a card's title (cards are not messages).
- Approval requests are read through `req.list` pages (200, at most 5 pages). A request older than that is not fetched by id: BE gap, a `req.get {id}` call would be needed (none documented).
- Unread rule: the task text says unread drops to zero when the chat is opened; the web keeps the waiting count until the request is answered (`ccs:1441`). Mobile follows the web. Confirm which is wanted.
- Group invitations, sign-ups and other non-form requests wait in My Workspace on the web, not in a DM; same here (not drawn in a DM unless the sender raised them, as the web).

## 7. Phone check

Open a DM with a sender who has a waiting form: card with three actions, answer in the chat then open the Inbox (state and count agree); answer on the web while the chat is open; airplane mode (hint, no buttons); 320 dp width with large text; the Chats list row (preview, icon, badge, job title line).
