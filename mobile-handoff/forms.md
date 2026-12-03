# Forms: schema, submit/edit, submission object, chat card

## 0. Which schema the chat uses

The chat uses the **"lite tstruct"** schema defined and validated by the backend (`axi-chat-backend/src/sd_config.erl`, types in `?FIELD_TYPES`). Field key is `name`, type `wholenumber` (lower case). The forms-studio builder in `web/` uses a different editor model (`id`, `wholeNumber`, see `web/src/core/builderModel.js`, `fieldTypes.js`) and its output is saved to the same server structure; the chat's `defaults.js` accepts both spellings. **Mobile should code against the server shape below.** The chat form itself is `SmartStructureModal.jsx`; shared pure logic comes from `web/src/core/{defaults,fieldRule,fieldCalc}.js`. docs/LITE_TSTRUCT.md is referenced by code comments but **does not exist** in docs/.

## 1. Form definition (what `tstruct.get` / `tstruct.user.get` returns as `tstruct`)

```json
{
  "name": "expense_claim", "caption": "Expense claim", "description": "", "allowForward": true,
  "sections": [
    {"name": "main", "caption": "Details", "condition": null},
    {"name": "items", "caption": "Items", "condition": {"field":"amount","op":"gt","value":0}, "grid": true}
  ],
  "fields": [
    {"name":"amount","type":"number","caption":"Amount","required":true,"section":null,"condition":null,"min":0,"max":100000}
  ]
}
```

Definition-level keys also present (not needed to render): `saveToDb`, `axpert`, approval/notify settings, `readableBy`, `keyField`, `fetchRules`. Limits: name `^[A-Za-z][A-Za-z0-9_]{0,39}$`, up to 100 fields, field names unique.

### Common field properties (every field)

| Key | Meaning |
|---|---|
| `name` | id used in submission `values` |
| `type` | one of the types below |
| `caption` | label (defaults to name) |
| `required` | bool (never for `autogenerate`) |
| `section` | section name or `null` |
| `condition` | show-only-when rule (section 3) or `null` |
| `readOnly` | bool; person cannot edit. New record gets `default`; edit keeps saved value. Required + readOnly needs a default or date/time/location start. |
| `default` | fixed starting value; only for text, email, url, mobile, wholenumber, number, date, time, single-choice list |
| `defaultNow` | date/time/location: `false` turns off "start on today / now / current location" |
| `rule` | `{"expr":"Length(phone)=10","message":"Ten digits please"}`; Axpert expression, max 500 / 200 chars. Not for autogenerate/fill. |
| `calc` | `{"expr":"IIF(age>18,\"Adult\",\"Minor\")"}`; auto value for text, wholenumber, number, date, single list; makes the field locked, not required |
| `fetch` | self-fill from another form or a Get API; types text, email, url, mobile, wholenumber, number, date, time |
| `axpertField` | Axpert mapping name, ignore in UI |

### Text length and the 256 KB request (confirmed 2 Dec 2026)

- **Key**: `length` on the field, an integer (the server also accepts a whole float or a numeric text; the app reads all three, and ignores 0, negatives, fractions and junk). Source: `sd_config_forms.erl` `field_limits`, `sd_config_values.erl` `check_type`, `DEVELOPER_API_CONTRACT.md` (read from the local `origin/dev`, dated 30 Nov 2026, which still says 1 to 5000; the 50,000 change itself was NOT in the local copy, so the new maximum comes from the BE message only).
- **Which types**: `text` (a single line and a multiline text are the same type) counts **characters**. For `wholenumber` and `number` the same key means the most **digits in all** (1 to 18; the sign and the point do not count) and `decimals` the digits after the point (0 to 10). Nothing else may have a `length`. The app uses `length` for `text` only.
- **Counting**: Unicode **code points** (`unicode:characters_to_list`), not bytes, not UTF-16 units, not what the eye sees as one character. An emoji is 1, a family emoji is 7, `e` plus a combining accent is 2, a composed `é` is 1. The app counts the same way (`FormFormats.charCount`, `CodePointLimiter`); the platform's own limit counts what the eye sees, so it is not used. A `barcode` is counted in **bytes**, up to 5000 (unchanged).
- **Limit in the app**: the field's `length`, never above 50,000; 50,000 when the form sets none.
- **Refusal wording** (in `error.details.fields[name]`): old server `Too long (max 5000 characters).` over the cap, and `Too long (at most N character(s)).` over the field's `length`. The new server's wording for 50,000 is not in the local docs; the app shows whatever the server sends.
- **256 KB per request**: the phone measures the text frame it would send (`/sd <action> <json>` plus a `reqId`, UTF-8 bytes) before it saves and again when the outbox sends. Over 256 KB it is **not sent**: the form screen shows "This record is too large to send: N KB, and one save can be 256 KB at most. The largest: ..." with the two largest fields marked; from the outbox the entry goes to `failed` with the same words, keeps its values, and "Edit and resend" opens it with those fields marked. Trying again without a change fails the same way at once (never retried in a loop). UNCLEAR: the error code or the close behaviour of a server refusal for size is not documented; any refusal that is not a connection gap already ends as `failed` with the server's own message and is kept editable.
- **Long text on screens**: lists and cards cut a text to 400 characters (`LongText.card`); detail screens show 1,500 and a "Show more" (`AppLongText`).

### Field types

| `type` | Extra properties | Value in submission |
|---|---|---|
| `text` | `multiline`, `rich` (bool) | string, max = the field's `length` when set, else 50000 (was 5000; BE dev, 2 Dec 2026). One request is at most 256 KB |
| `email` | | string, lowercased/normalised, must be valid |
| `url` | | string, must match `^https?://` |
| `mobile` | `withCountryCode` (needs `+...`), `countryPicker`, `defaultCountry` | string normalised (web `toStored`: "+", country code, digits) |
| `wholenumber` | `min`, `max` | integer (sent as number) |
| `number` | `min`, `max` | number (decimal) |
| `date` | `min`, `max` (`YYYY-MM-DD`) | string `"YYYY-MM-DD"`, must be a real date inside min/max |
| `time` | `min`, `max`, `defaultNow` | string `"HH:MM"` or `"HH:MM:SS"` |
| `list` (dropdown) | `options`: [string] **or** `source`: one of `branches, departments, designations, users, people, categories, affiliates, roles` or `isource:<name>`; `multi`, `allowAll` (multi+source), `where`, `dependsOn {field,prop}`, `prefill` (person detail), `subject`, `involve` | single: string that matches an option (case-insensitive for sourced lists); `multi`: array of strings; `"All"` if `allowAll` |
| `selection` | `api` (URL), `source` {type: `datasource`\|`api`\|`query`, name, params {p:{field}\|{value}}}, `allowTyping` | string (<=500). The server also stores a display label in `labels[name]` |
| `fill` (Auto Fill) | `fillFrom` (field name), `sourceProp` | string, read-only, copied from the chosen selection |
| `location` | `defaultNow` | `{"lat":12.97,"lng":77.59}` (newer backend also keeps `address`; the test server 2026-10-29 keeps only lat/lng; in a *form message* this server sends the value as a JSON **string**, newer ones as the address text). Also accepts string `"lat,lng"` |
| `file` | `multi` | array of file ids (max 1, or 10 if `multi`); upload first via the files API (`src/services/connectumFiles.js`, `sd_files`) |
| `payment` | `amount` (usual fee), `currency` (label), `methods` (default `["Cash","Card","UPI"]`) | `{"amount":500,"method":"UPI","status":"paid"\|"pending"}`; amount >= 0; method must be on the list and is required when `paid` |
| `slot` (booking time) | `of` (name of the field holding the person booked) | string `"YYYY-MM-DD HH:MM"`, chosen from `avail.slots {user, days}` |
| `barcode` | none | string (scanned), <=5000 (unchanged) |
| `autogenerate` | `prefix`, `suffix` (<=20), `digits` (1-18), `start`, `resetEvery` (`never\|year\|month`) | **never sent**; the server makes it (e.g. `INV-0001`) and returns it in the saved values |

**Yes/No: there is no boolean or yes/no field type** (`check_type` has no boolean clause; unknown types are refused). UNCLEAR: how should a yes/no question be modelled; presumably `list` with `options:["Yes","No"]`, but no code or doc says so. (Only the card summary helper prints a JSON boolean as `yes`/`no`.)

**Amount:** either a `number` field (plain) or a `payment` field (amount + method + paid status). Money has no currency formatting rule except the optional `currency` label.

## 2. Defaults and read-only (when the form opens)

Order: fixed `default`; else `date` = today, `time` = now (unless `defaultNow:false`); `location` = device position (ask permission once for the form). Dates/times are clamped into min/max. Not applied to autogenerate, fill, file, payment, slot, selection, barcode. Numbers are held as text in the editor. Edits show the saved record, not defaults. A grid row starts with the same defaults; a row holding only form-supplied values counts as empty.

## 3. Conditional logic

A `condition` (on a field or section) is evaluated on the client against the current values and again on the server:

```json
{"field":"leaveType","op":"eq","value":"Sick"}
{"all":[ {...}, {...} ]}      {"any":[ {...}, {...} ]}
```

| `op` | Meaning |
|---|---|
| `eq`, `ne` | equal / not equal (if the value is an array, "includes") |
| `gt`, `lt`, `gte`, `lte` | numeric if both numbers, else text compare; false when empty |
| `in` | value is one of `value` (array) |
| `between` | `value:[from,to]` inclusive |
| `notempty` | has a value (no `value`) |

A field is visible if its own condition **and** its section's condition hold. Hidden fields are not required, not validated and not sent. A grid field's condition sees its own row first, then the form values. A condition outside a grid cannot reference a field inside a grid. Source: `src/features/connectumChat/utils/formEngine.js` (`evalCondition`), `utils/conditions.js`, server `sd_config:eval/2`.

## 4. Grid sections (repeating rows)

Section `{"grid": true}`; its fields (those with `section` = that name) live in the rows. Value: `values["items"] = [{"item":"Bolt","qty":4},{"item":"Nut","qty":9}]`. Max 200 rows. The client sends **every row in place**; an empty row is `{}` (server drops it) so error indexes match. Not allowed inside a grid: `slot`, `payment`, `file`, `subject`/`involve` lists. Errors: `items` for the count, `items.1.item` (row from 0) for a cell. See docs/GRID_SECTIONS.md.

## 5. Validation

- Client pre-check (`requiredErrors`): required (visible fields only, message "This field is required."), the field `rule` (if any, "<field> is not valid" or its message), phone validity for `mobile`. Rules are evaluated only on the client (the server stores them but does not run them); `calc` likewise.
- Server (`sd_config:check_values`, authoritative): required, type checks, ranges (`Must be at least N.` / `Must be at most N.` / `Must be on or after DATE.`), list membership, payment, file ids exist, read-only enforcement, conditions, grid rules.
- Error shape: `{"ok":false,"error":{"code":"invalid_values","message":"Some fields need attention.","details":{"fields":{"amount":"Enter a number.","items.1.item":"This field is required."}}}}`. Other codes seen: `submission_locked`, `forbidden`, `not_found`, `invalid`, `duplicate`.

## 6. Submitting

All over the WebSocket `/sd` envelope (see messages-and-receipts.md section 7).

| Step | Action and payload |
|---|---|
| List what the user can fill | `options.list` (options have `type:"data_input"`, `target` = form name, `targetScope`), `options.categories` |
| Get definition | `tstruct.get {"name":"expense_claim"}` (admin forms) or `tstruct.user.get` (forms made by people) -> `data.tstruct` |
| Submit | `tstruct.submit {"name":"expense_claim","values":{...}}` or `tstruct.user.submit` for person-made forms. `chat` is optional and the app sends it **only** for a shared thread (`group:<name>` where the name matches `ChatThread.isThreadName`: `care-*` / `rec-*`); never `dm:<user>` (servers >= v0.2.47 ignore it, older ones behave differently), never for a team group (pending BE doc), host, global or the workspace. A bad `group:` target is checked **before** saving (`not_found`, `invalid`): nothing is saved. Optional: `ref` (text <=200), `meta` (JSON object, returned unchanged and **not** a duplicate guard), `cid` (1-64 chars of letters, digits and `- _ . : ;`; idempotency key per person + action + cid, not per structure; the same cid again returns the first answer with `duplicate:true` even if the payload changed; `in_progress` = retry the same cid shortly; `unavailable` = transient). |
| Reply | `{"ok":true,"data":{"submission":{...},"recordStatus":"saved"\|"pending","message":{"id":901,"ts":...,"conversation":"group:care-ana"}}}`. The `message` key is **absent** whenever no chat was given; it is `null` only when a chat was given, the record was saved and the post failed. `pending` = needs approval: nothing is posted at submit, the server remembers the group target and posts the card on approval (live `form_message` with `form.submissionId`); on rejection no card is ever posted. |
| Edit | `submissions.update {"id":42,"values":{...}}` (full values object, the same validation, read-only fields keep the saved value). Only author (or user with edit access). Locked while `status` is `pending` or `approved` (`submission_locked`). Refreshes every chat card of that submission. |
| Fix after rejection | `submission.resubmit {"id":42,"values":{...}}` (only if approver allowed) |
| Fetch one | `submission.get {"id":42}` -> `data.submission`; `submission.history {"id"}` -> events |
| List mine | `submissions.list {"offset":0}` (paged: `total, offset, limit, hasMore`) |
| Delete | `submissions.delete {"id":42}` |
| Forward card | **Removed on the server**: `forms.forward` answers `forbidden` "Forms are not forwarded.". The app has no forward action on form cards. |

What the web client sends as `values` (`buildSubmission`): only visible, non-empty fields; strings trimmed; `wholenumber` -> integer, `number` -> number; `mobile` normalised; `payment` -> `{amount, status, method?}` (omitted if no amount); `autogenerate` omitted; grid sections as row arrays.

## 7. Submission object

```json
{
  "id": 42, "tstruct": "expense_claim", "scope": "global",
  "by": "alice", "host": null, "branch": "HQ", "ts": 1790071256909,
  "values": {"amount": 500, "date": "2026-10-28", "type": "Travel"},
  "labels": {"customer": "Acme Ltd"},
  "editedTs": 1790071999999,
  "status": "pending", "approval": {"stages":[{"type":"manager","status":"pending","name":"..."}], "current":0},
  "rejection": {"returned": true},
  "ref": "...", "meta": {}
}
```

`scope` is `"global"` (admin form) or `"user"` (person-made). `status` is absent for a plain record, else `pending` / `approved` / `rejected` (client `submissionState.js`). `editedTs` only after an edit. `labels` hold the text the person saw for sourced choices (also `"section.row.field"` keys for grids). Ids come from the server counter `sd:seq:sub`. Responses may add `files`, `byName`.

## 8. Form message in the conversation, and the chat card

A posted form is a normal chat message with `kind:"form"`, **stored once** and rewritten on edit (same id, `editedTs` set). It reaches the client three ways:

1. History item: `{id, ts, from, kind:"form", text:"Expense claim: Amount 500, Date 2026-10-28", form:{...}}` (`form` omitted if deleted).
2. Live: `{"type":"sd_event","event":"form_message","data":{"conversation":"dm:bob"|"group:name","id":901,"ts":...,"from":"alice","form":{...},"text":"<summary>"}}`; `conversation` is relative to the receiver.
3. Edit: `{"type":"sd_event","event":"form_message_updated","data":{same fields}}` (replace the card with the same id; show "edited").

`form` document (`sd_formmsg:payload`):

```json
{"structure":"expense_claim","scope":"global","caption":"Expense claim","submissionId":42,"by":"alice",
 "fields":[{"name":"amount","caption":"Amount","value":500},
           {"name":"paid","caption":"Payment","value":"500 INR, UPI, paid"},
           {"name":"doctor","caption":"Doctor","value":"dr.rao","label":"Dr. Rao"},
           {"name":"scan","caption":"Scan","value":"a.pdf","files":[{"id":"..","name":"a.pdf","mime":"application/pdf","size":123}]}],
 "about":"patient1","aboutCard":{"name":"..","username":"..","rows":[{"label":"Age","value":"34 years"}]},
 "forwardedBy":"carol","result":{"total":3,"message":"..."}}
```

Value rules in the card document (max 40 fields, each value clipped to 300 chars): payment becomes the string `"<amount> <currency>, <method>, paid|to pay"`; multi-choice list becomes `"A, B"`; numbers and booleans stay as is; null for empty; `label` carries the display text for sourced choices; `files` for file fields; `subject: true` marks the "about" field. Only fields present in `values` are included.

Card build (`utils/formMessages.js::formToCard`, rendered by `MessageList.jsx`): `title = form.caption || form.structure || "Form"`; subtitle/status = `Form #<submissionId>`; `details` = ordered map `caption (or name) -> displayValue(label ?? value)`; `detailFiles` from `files`; `dir` out if `from` is me; message id = server message id. If `aboutCard` is present, a first row (caption of the `subject` field, else "About") shows `name · age · gender · mobile · city` and the subject field is skipped. The author (and only when not forwarded and no `result`) can tap to re-open and edit via `submission.get` then `submissions.update`. Forwarded cards show "forwarded by". `displayValue`: arrays joined by ", "; object with `lat` -> `address` or "Pinned location"; object with `amount` -> `amount, method, paid|to pay`; else `String(v)`.

| Field kind | On the card (text) |
|---|---|
| Yes/No | no dedicated type (see UNCLEAR above); a list answer is the chosen string |
| Date | raw `YYYY-MM-DD` string; no locale formatting in the card |
| Amount (number) | the number as text, no currency |
| Amount (payment) | `"500 INR, UPI, paid"` (or `to pay`) |
| Location | `Pinned location` (or address if present) |

Summary `text` (sidebar preview, notifications): `"<caption>: <field caption> <value>, ..."` for the first 6 fields, with `-` for null, `yes`/`no` for booleans; a result document shows `"<caption> (N rows)"`. The conversation list shows this text only if the viewer may see the form, else empty.

Visibility: the submitter, the person it is about (`about`), admins, any user with access to the structure (or read access `readableBy`) see it; others in the conversation never receive it. Forms can be posted only to a DM or group, never the global room.

UNCLEAR: are grid-section rows included in the chat card? `payload` only takes fields whose name is a top-level key of `values`, and grid fields live inside `values[sectionName]`, so rows look to be omitted from the `form.fields` list, yet docs/GRID_SECTIONS.md says the chat card shows "1. Bolt, 4; 2. Nut, 9". Not confirmed by running it.

UNCLEAR: submission `status`/`approval` shape beyond `pending|approved|rejected` and `stages` (owned by `sd_subflow.erl`, not read in detail).

## Source files

- axi-chat-backend/src/sd_config.erl (types, validate_fields, field_extras, check_type, check_values, do_submit, update_submission, eval), sd_formmsg.erl, sd_cmds.erl (tstruct.*, submissions.*, submit_with_chat, submit_reply), sd_notify.erl
- src/features/connectumChat/utils/formEngine.js, formMessages.js, conditions.js, submissionState.js
- src/features/connectumChat/components/modals/SmartStructureModal.jsx (submit/edit), src/features/connectumChat/ConnectumChatScreen.jsx (form_message handlers, openSubmissionEdit), components/MessageList.jsx
- web/src/core/defaults.js, fieldTypes.js, validation.js (studio side), docs/FIELD_DEFAULTS.md, FIELD_RULES.md, GRID_SECTIONS.md, FETCH_RULES.md

## Client id (`cid`) on form saves (backend update 2)

Add `cid` (1 to 64 characters: letters, digits and `- _ . :`) to `tstruct.submit`, `tstruct.user.submit`, `submissions.update` and `submission.resubmit`.
- A retry with the same `cid` returns the **first answer** with `duplicate:true` and saves nothing. The id is remembered for one day per person. Mobile treats `duplicate:true` as a normal success.
- A save that was **refused** is not remembered, so the same `cid` can be retried.
- Two calls with the same `cid` at the same instant: one saves, the other gets error `in_progress` (retry after a short delay with the same `cid`).
- `meta` comes back unchanged but does **not** prevent duplicates. Mobile no longer sends `meta.clientId`.
- Mobile keeps one `cid` per outbox item and reuses it on every retry; an entry first sent more than 23 hours ago fails with "couldn't confirm delivery" and tap-to-retry (the server remembers the id for one day). An entry sent before client ids existed that was never confirmed goes to tap-to-retry too.
