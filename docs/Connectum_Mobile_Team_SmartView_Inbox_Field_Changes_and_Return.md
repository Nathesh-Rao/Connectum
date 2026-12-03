# Smart View and Inbox: field changes and the new Return (for the mobile team)

**Date:** 30 Nov 2026. **Schema:** `1` (nothing here raises it; a client that ignores what it does not know keeps working).
**Scope of this note:** only what a client can **see on the wire**: new or changed request and answer fields, statuses, error codes, events and the rules the server holds. **No screen or layout changes are listed or needed**; section 6 names what the web app changed that mobile can ignore.
**Sources (in the repo):** `docs/DEV_API_CHANGES.md` (newest first, the master list), `docs/APPROVAL_DECLINE_RETURN_SPEC.md`, `docs/CONNECTUM_API.md`, `docs/MOBILE_RECORDS_OVERVIEW.md`.
**This note replaces one statement** in the earlier note `Connectum_Mobile_Team_Inbox_Changes.md`: a returned request is **no longer** "a rejection with `returned: true`" only. A return now has its own record status, `returned` (section 1).

---

## 1. Return: the three answers of a record approval

A record approval is a request with `type: "submission"` in `req.list` / `req.team`. It now has **exactly three answers**, the same everywhere:

| Answer | `req.respond` | Reason | Record's status after | Can the author fix and resend? |
|---|---|---|---|---|
| **Approve** | `action: "accept"` | optional `comment` (500 chars at most) | next stage, or `approved` at the last | n/a |
| **Decline** | `action: "reject"` | **required** (500 chars at most) | `rejected`: **final** | **No.** `submission.resubmit` answers `not_resubmittable`; `submissions.update` answers `submission_locked` |
| **Return** | `action: "return"` | **required** (500 chars at most) | depends on `to` (below) | **Yes**, when it was returned to the initiator |

The old "allow the sender to fix it" option on a decline (`allowResubmit`) is **gone from the product**: a decline is final, a return is the way to ask for a fix.

### 1.1 `req.respond` for a record

`{ id, action, reason?, comment?, to? }`

| Field | Meaning |
|---|---|
| `reason` | required for `reject` and `return` of a **form** (text, trimmed, at most 500 chars); a sign-up or a connection needs none |
| `comment` | optional text, at most 500 chars, kept on the stage and in the record's history (any answer) |
| `to` | **new**, for `return` only: `"initiator"` (default) or `"previous"`; anything else answers `invalid` ("to must be …") |

Replies: `forbidden` (not yours to answer, or your own request), `already_resolved`, `not_found`, `invalid`, and **new `busy`** (the same request is being answered at that moment: try again; of two answers sent together, the second gets `already_resolved`).

### 1.2 Where a Return goes

| `to` | What happens to the record | What the initiator or approver gets |
|---|---|---|
| `"initiator"` (default) | `status` becomes the **new value `returned`**; `rejection` holds `returned: true`, `allowResubmit: true`, `by`, `reason` | The author edits it and calls `submission.resubmit`; **the whole chain runs again from stage 1** |
| `"previous"` | the record **stays `pending`** | The person who approved the nearest earlier stage gets a **new request** (a normal `request_created` event and a new `req.list` row) with all three answers. When they **Approve**, it comes back to the approver who returned it; the chain does **not** restart |

Rules around `to: "previous"`:
- At the **first stage** there is nobody before: the answer is `invalid` ("There is no previous approver for this record: return it to the initiator.").
- The earlier approver gets it only while they are **still active and the stage's rule still names them**; otherwise it goes to the **initiator** instead and the answer says so (`fellBack: true`).
- A record may be sent back to an earlier approver **at most 20 times per run of its chain** (then `invalid` in words: return it to the initiator or decline). The initiator's resend starts the count again.

### 1.3 Fields to read (new, all optional for a client to ignore)

**On a request the viewer may answer** (`req.list` / `req.team`):

| Field | Use |
|---|---|
| `canReturnToPrevious` | offer "to the previous approver" only when `true` |
| `previousApproverName` | who it would go to |
| `previousApproverActive` | `false`: tell the person it will go to the initiator instead |

**On an answered form request:** `reason`, `comment`, `resolvedBy`, `resolvedByName`; for a return also `returned: true`, `returnTo` (`"initiator"` or `"previous"`) and `fellBack`. The request's `status` stays **`rejected`** for a return, so an app that does not know `returned` still lists it with the declined.

**On a request that came back to an earlier approver:** `data.returned = { by, byName, reason, ts, fromStage }`.

**On a record** (`submissions.list`, `submission.get`, `records.*`, the `structures` status text, the history):
- new status value **`returned`**. An app that does not know it must treat it like `rejected` for display, **but it is the only unsettled one that can be edited and sent again** (`rejection.allowResubmit` is `true`).
- history entries: `declined` and `returned` (with `to: "initiator"` or `"previous"`).
- `records.overview` counts a `returned` record **with the ones sent back** (`rejected`), so no new bucket appears.

### 1.4 Events

`submission_rejected` is still sent for **both** a decline and a return. Its `data.status` says `rejected` or `returned`, and `data.allowResubmit` is `true` only for a return. An app that refreshes on this event keeps working; decide "declined" or "returned" from `status`.

### 1.5 Edge cases the server holds (so the app need not)

| Case | Server behaviour |
|---|---|
| Dismiss (`action: "ignore"`) on a **record's** approval | **refused** (`invalid`: "A record's approval cannot be dismissed: Decline it (final) or Return it, with a reason."). Still works for sign-ups and connections. **Remove any Dismiss for record approvals.** |
| Two people answer at once | one wins; the other gets `already_resolved`; `busy` while a lock is held. Who may answer is checked **before** the lock, so someone who may not answer gets `forbidden` at once |
| A double click on **resend** | `submission.resubmit` is idempotent: the same author's second call within 10 seconds with nothing new to save answers as **done** with the already-sent record |
| Resend of a record that is not returned | `not_resubmittable` (a decline is final; a pending record cannot be resent with changes) |
| Edit of a declined record | `submissions.update` answers `submission_locked` |
| `creatorCanEdit: false` form | the author can **still** correct and resend a **returned** record (as before for a resend) |
| Nobody holds a designation a stage needs | the **system returns** the record to the initiator (`rejection.by: "system"`, `code: "no_approvers"`, status `returned`; it used to be `rejected` with a resend allowed) |
| Old data | a record declined **before** with "allow resend" (`rejection.allowResubmit: true`) is **read as `returned`**, with no rewrite. A plain decline stays `rejected` |
| Old apps | `reject` with `allowResubmit: true` is treated as **Return to the initiator**; `return` without `to` goes to the initiator; `allowResubmit` is still accepted (true or false, anything else is `invalid`) |

**Mobile to do (behaviour only):**
1. Send `to` on a return, and only offer `"previous"` when `canReturnToPrevious` is true.
2. Treat `returned` as its own status: it is the only one that can be edited and sent again; `rejected` never can.
3. Stop sending `allowResubmit` with a decline, and stop offering Dismiss on a record approval.
4. Handle the new reply `busy` (retry) and `fellBack`.
5. Refresh on `submission_rejected` as before, and read `data.status`.

---

## 2. Field-level changes on the Smart View and Inbox reads (only what changed)

Everything below is **additive**: old clients ignore the new keys. Dates are from `DEV_API_CHANGES.md`.

| Where | New or changed field | Since | What to do |
|---|---|---|---|
| status of a record (list calls, `submission.get`, `records.*`) | new value `returned` | 30 Nov (dev) | see section 1 |
| `req.list` / `req.team` rows | `canReturnToPrevious`, `previousApproverName`, `previousApproverActive`, `reason`, `comment`, `resolvedBy`, `resolvedByName`, `returned`, `returnTo`, `fellBack`, `data.returned` | 30 Nov (dev) | section 1.3 |
| `structures` map beside records (`submissions.list`, `records.mine`, `records.query`, `records.about_me`, `submission.get`) | `hiddenFields: [name, …]` (only when a form has hidden fields) | 27 Nov | **skip those names when you draw a record from its `values`** (the record still holds them) |
| same `structures` map | `creatorCanEdit: false` and `creatorCanDelete: false` (with `owner`) for a form that turned them off | 26 to 27 Nov | hide Edit or Delete for the **author** (the form's `owner` keeps Delete; for `creatorCanEdit` the owner who made the record is held too). The server refuses anyway; keep "fix and send again" on a returned record |
| `submissions.list` rows (with `withDetails`) and `submission.get` | `canEdit` (false for the author of a record of a `creatorCanEdit: false` form) | 27 Nov | use it to decide whether Edit is available |
| `submission.get {id}` | new `files`: `{ <field>: [{ id, name, mime, size }] }` and `"<section>.<row>.<field>"` for repeating-section rows (`fileMeta: 2` adds `ext`, `uploadedAt`, `etag`) | 30 Nov | show the **names** of files the person did not upload themselves on an edit form (`GET /files` lists only their own uploads) |
| `submissions.list` (with `withDetails`), `records.mine`, `records.query` | `fileMeta: 2` option: file entries also carry `ext`, `uploadedAt`, `etag` | 24 Nov | optional; without the option every reply is as before |
| a structure's key | `keyField` is now `"connectum_recordno"` (was `null`) for a form with no key field of its own, and `keyValue` is the record's number | 30 Nov (v0.2.85) | a receiver that treats `keyField` as a name just works; `null` now means "no structure" |
| `ai.enterprise {what:"forms"}` rows | `creatorCanEdit`, `creatorCanDelete` (always booleans); hidden fields are **not** in `fields` | 16 to 27 Nov | the list has no hidden column |
| form settings (`admin.tstruct.save`, `tstruct.user.save`, `tstruct.user.update`, `*.get`) | `creatorCanEdit`, `creatorCanDelete`, `hideFromManagers` (booleans, default as before) | 14 to 27 Nov | read them back from `tstruct.get` |
| `records.mine {as: "team"}` and the person's own object | list a manager's team records; `hasReports` on the person (`me`, sign-in answers, `profile.get`) | 14 Nov | offer the Team list only when `hasReports` is true |
| `req.team` | a manager's read-only list of requests their direct reports raised (`team: true` on each), same shape as `req.list` | dev | empty when the caller has no reports; an older server errors: treat as empty |
| `record.card {id, fileMeta?}` | one record, with its form captions, as the Inbox cards read it (`{submissions, structures}`) | dev | open a record from a notification (`ref.submissionId`); same read check as `submission.get` |
| a fetch or source of `type: "query"` | optional `includePending: true` (a field that fills itself from another form may include the person's own records that wait for approval) | 28 Nov | optional; off when absent |
| `records.overview {tstruct?, tzOffsetMinutes?}` | exact server-side counts per structure (status split, seven day bars) | 24 Nov | see `MOBILE_RECORDS_OVERVIEW.md` |
| every event that says a record changed | carries `tstruct`; an event without it, or `resync`, means refresh all | 24 Nov | refresh the right list |

Release state: the **Return** changes (section 1) are on `dev` and **not yet in a release tag** as of today. `keyField: "connectum_recordno"` is in `v0.2.85`. For the other rows the release tag was not checked; the dates above are the days they reached `dev`.

---

## 3. Inbox: what the server does that mobile may need

- **Approvals list data** comes from `req.list` (own and incoming) and `req.team` (a manager's reports). Each request carries `direction` (`incoming`, `outgoing`, `other`), `canRespond` (show an answer only when `true`), `fromUser`, `approvers`, `status`, and now the Return fields above.
- **A returned request keeps `status: "rejected"`** on the request itself (older apps list it with the declined); read `returned: true` and `returnTo` to tell it apart.
- **Saved Inbox views** (`inbox.views.*`) hold the main Inbox's filters only. The Approvals filter is **not** part of a saved view, so no mobile work is needed for it.
- **Open a record from a notification:** `ref: { submissionId, tstruct }` on a "New submission" notification; read it with `record.card` (access is `submission.get`'s own check: a record the caller may not read answers "I cannot view it."; one that does not exist answers "No such submission.").
- **Counts** (`records.counts`, `records.overview`) are exact server-side numbers; a `returned` record counts with `rejected`.

---

## 4. Compatibility (what happens to an app that does nothing)

| App does nothing about… | Result |
|---|---|
| the new `returned` status | shown as declined, **but cannot resend**: a returned record needs the app to call `submission.resubmit` |
| `to` on a return | goes to the initiator (the default) |
| the Return request fields | ignored; the request still lists with the declined |
| `hiddenFields` | a card may show a field the form hides |
| `creatorCanEdit` / `creatorCanDelete` | the server refuses the call with `forbidden`; no data is changed |
| `busy` | shown as an error; the user can retry |
| `allowResubmit: true` on a decline (older app) | treated as a Return to the initiator |

---

## 5. Checks mobile can run against a server

1. Decline a record approval with a reason: status `rejected`; `submission.resubmit` answers `not_resubmittable`; `submissions.update` answers `submission_locked`.
2. Return to the initiator: status `returned`; the author calls `submission.resubmit`; the record is `pending` at stage 1.
3. Return to the previous approver at stage 2: the record stays `pending`; a new request appears for the stage-1 approver; their Approve sends it back to the returner.
4. `to: "previous"` at stage 1: `invalid`.
5. `action: "ignore"` on a record approval: `invalid`.
6. Answer the same request twice: the second gets `already_resolved` (or `busy` while the first is running).
7. `req.list`: `canReturnToPrevious` is `false` at stage 1, and `true` with a named, active earlier approver.
8. Read a record of a form with hidden fields: `structures[<form>].hiddenFields` lists them.
9. A form with `creatorCanEdit: false`: the author's `submissions.update` is `forbidden`; `submission.resubmit` on a returned record still works.

---

## 6. Not needed on mobile (web screens only)

The web app also changed these. They involve **no API or field change**, and mobile does not need to copy them:
- the Approve / Decline / Return buttons, the reason box and the "Approve this record?" confirmation, and how an Inbox card's answer form scrolls;
- the Inbox card layout, size, columns and file rows, the Approvals chips and the Me / My Team toggle, and the filter panel;
- the Smart View's saved-view order and its Options menu;
- Form Studio's records list tags ("Waiting for approval", "Declined", "Returned") and its header counts.

## 7. Verified and not verified

**Read in the repo today:** `docs/DEV_API_CHANGES.md`, `docs/APPROVAL_DECLINE_RETURN_SPEC.md`, the `req.respond` change in `sd_cmds_people.erl`, the `unsettled/1` status list in `sd_subflow.erl`, and the `returned` counting rule in `sd_recoverview.erl`.
**Not verified:** this note was **not** run against a live server; the checks in section 5 are not run. The release tags of the older rows in section 2 were not checked. Questions go to the web owner.
