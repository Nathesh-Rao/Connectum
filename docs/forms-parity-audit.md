# Forms parity audit: mobile against the web contract

Contract: `docs/Connectum_Forms_and_Fields_for_Mobile.md` (2 Dec 2026). Web code read at `Axi-apps` `f02bc87f` (30 Nov). This is the state before the fixes; the fix status is at the end.

## Owner decisions

1. **Edit on `rejected`.** The new doc says `rejected` is editable (returned there is `rejected` + `rejection.returned`). `CLAUDE.md` (Approvals) says only `returned` may be edited. Kept: the `CLAUDE.md` rule, with an old `rejected` marked returned read as `returned`. To confirm with the backend team.
2. **Send hidden fields on record cards.** The web's `hiddenNamesOf` (`formEngine.js`) leaves the kept fields (status update parts and `send_*`) out of the hidden set, so record cards show them. Followed the web code.
3. **Calc, rule and fetch.** The app already embeds the published form-logic bundle in a JS runtime (`quickjs_engine`, `lib/data/form_logic/`). No new runtime or Dart port is needed.

## Form model

| Topic | Contract | Mobile before | Gap |
|---|---|---|---|
| Accepted types | 18 keys | `FormRules.supportedTypes` is the same 18 | none |
| Fill | `autoFill === true` or `type == "fill"` | `autoFill` counts only on 8 kinds | yes |
| Multi-line | `multiline`; web also draws `rich` so | `multiline` only | `rich` |
| Status | `list` + `status:true`, not a type | same | none |
| Unknown type | read-only text, one log line | "Supported in the next update", no value, no log; an edit can drop its value | yes |
| Invented types | none | none in the form model or renderers. `SvColumns.typeOf` maps `datetime`, `status`, `people`, `phone`; `inbox_field_kind.dart` knows `radio`, `decimal` (icon and column mapping) | kept |
| `requiredWhen` | star and check | not implemented | yes |
| `calc.editable` | typed value wins | every calc locked and overwritten | yes |
| `inherit.lock` | locks the field | not implemented | yes |

## Per field type

| Type | Wire format (contract) | Mobile before | Gap |
|---|---|---|---|
| text | text | trimmed text | `rich`; length conflict below |
| email | text, server lower-cases | trimmed | none |
| url | `^https?://` | same check | none |
| mobile | as typed; server normalises; `withCountryCode` needs `+` | spaces and dashes removed | send as typed |
| wholenumber | integer; `length`; `min`/`max` | int; `min`/`max` | `length` ignored; `7.0` refused |
| number | no commas; `length`, `decimals` | `min`/`max` | `length`, `decimals` ignored |
| date | `yyyy-mm-dd`, `min`/`max` | same | none |
| time | `HH:MM[:SS]` | same | `min`/`max` NOT VERIFIED: kept |
| slot | `yyyy-mm-dd HH:MM` | same | none |
| location | `{lat, lng, address?}` | same: device position or map picker, `defaultNow` (`mobile-handoff/forms.md`, "Location field") | search is the platform geocoder, not Places |
| barcode | text, 5000 bytes | same | none |
| payment | `{amount, method?, status?}` | same | none that is certain |
| file | id, or ids when `multi`; 1 / 10 | same | none |
| toggle | `Yes` / `No` | same | none |
| list | option value; list when `multi` | same | people list with `peopleQuery.params` not asked through `form.options` |
| selection | text up to 500; list of at most 50 | no 500 check | yes |
| fill | copied text, sent | copied from the chosen row | no fill from the person's own details |
| autogenerate | never sent; "Generated when you submit" | "Generated when saved" | placeholder |

## Visibility and conditions

- **Gap:** a `hidden` or `statusLocked` field with no condition is drawn on the form (`FormFieldRow` checks visibility only when the field has a condition).
- **Gap:** hidden grid columns are removed altogether, so hidden calc, fetch and fill columns are not sent and an edit loses them.
- Sent fields outside grids match the web's `isSentField`.
- Conditions run in the bundle's `evalCondition`; no Dart copy exists.
- **Gap:** the bundle treats whitespace-only text as a value; the server says empty.
- **Gap:** the bundled `form-logic.bundle.js` differs from the web checkout's (the web's has an extra `columnsIn` step for grid columns in `applyFormCalcs`). The conformance file is identical.
- A section whose fields are all hidden still shows its caption.

## Calc, rule, fetch today

- calc: `applyFormCalcs` in the bundle after every change, grid rows included (hidden columns excepted).
- rule: `fieldRuleError` in the bundle, on submit, filled values only.
- fetch: Dart, `form.options` with `limit: 1`, outside grids; not for single-choice `list`; an API fetch does not fill other fields from `record`.
- Options: keep the bundle and update it (recommended); `form.evaluate` for fields outside grids (needs a connection); a Dart port (against `CLAUDE.md`).

## Validation, submit, update, resubmit

| Topic | Mobile before | Gap |
|---|---|---|
| Server `invalid_values` | fields, grids, `section.row.field` marked | an error on a field not drawn is lost |
| Refused edit or resubmit | notice only; typed values cannot be reopened | yes |
| `cid`, `duplicate`, `in_progress`, `rate_limited` | handled | none |
| `unavailable`, `session_expired` | entry fails | should stay queued |
| `submission_locked`, `forbidden` | own wording | show the server's message |
| Blank rows `{}`, 200 rows, 256 KB, full values on update, saved or pending | done | none |

## Edit gating

- **Gap:** `SubmissionRepository._sync` calls `submissions.list` without `withDetails`; cards infer Edit from author and status.
- **Gap:** `StructRecordsRepository.canEdit` ignores `canEdit` and offers Edit on approved records.
- Record screen: relies on `submission.get`'s `canEdit`; the doc says that key does not exist there.

## Record views: shown by mobile but not by the web

| View | hidden | statusLocked | condition false | labels |
|---|---|---|---|---|
| Submits, detail, workspace, cached chat card (`FormCardData._fromValues`) | shown | shown | shown | ignored |
| Pending chat card (`pendingFormJson`) | shown | shown | absent | n/a |
| Server chat card (`fromMessage`) | as sent | as sent | as sent | used |
| Record cards and rows (`fromTicket`, `ticketValueRows`) | `hiddenFields` only | status columns filtered | shown | ignored |
| Inbox (`inboxCardRows`) | `hiddenFields` only (hides `send_*` named there) | status field filtered | shown | used |
| `#tstruct` records screen | shown to creator and administrators | shown | shown | used |
| Smart View (`SvField.tryParse`) | not filtered | shown | shown | used |

`FormDefinition.captionsJson` drops `hiddenFields` from `structures`.

## Not verified in the doc (current behaviour kept)

Web placeholders beyond url, autogenerate and fill; the server filter for hidden fields in Smart View; time `min`/`max`; `minRows`/`maxRows`; number of grid sections; autogenerate claims in rows; full submission field list; `tstruct.user.update` arguments; error `cid` caching; WS rate numbers; grid-cell label keys; "created by/on"; `hideFromManagers` on the client.

## Text length conflict (nothing changed)

The doc: `text` is at most 5000 characters and 20000 bytes. The earlier BE note (`mobile-handoff/forms.md`): 50,000 on the dev server, which the app uses.

## Follow-ups

Per-person layout (`formlayout.*`); a queue of 3 to 4 `form.options` calls with retry on `busy`; `source` condition params in the waiting check; list `prefill`.

## Corrections to this audit

- `allowAll`: nothing in `lib/` reads it, so a multi-choice list never offers "All" (follow-up).
- There is no "Trace" screen in the app, and Screenshot Studio has no form scene.
- The app's bundle passes the web's conformance file (318 of 318); only the `columnsIn` step differs.

## Fix status (phase 2)

Fixed: `hidden` / `statusLocked` never drawn; hidden calc, fetch and fill grid columns kept and sent; `requiredWhen`; `calc.editable`; `inherit` (lock, and values from `form.inherit`, outside grids); number `length` / `decimals`; `7.0` as a whole number; 500 characters per selection choice; mobile as typed; `rich` as multi-line; fill definition; unknown type fallback and one log line; whitespace-only text is empty for conditions; record views filter hidden and locked fields, keep the Send fields and read labels; server errors for fields off screen; server's own refusal words; `unavailable` / `session_expired` stay queued; refused edits come back; `canEdit` requested, stored (database version 19) and required for Edit.

Condition-false fields in record views: no client filter. The server does not store the value of a field that is not shown, and the app does not send one, so a record holds none.

Not fixed:

- Fill from the person's own details when `fillFrom` is not a field; list `prefill`; `allowAll`.
- People lists with `peopleQuery.params` are not asked through `form.options`.
- `fetch` on a single-choice list; an API fetch filling other fields.
- `form.options`: no queue of 3 to 4, no retry on `busy`; `source` condition params are not part of the waiting check.
- The record screen offers Edit on someone else's record only if `submission.get` says `canEdit`, which the contract says it does not.
- A refused edit whose refusal removes the Edit button (locked, `canEdit` false) cannot be reopened; what was typed stays in the outbox.
- The form-logic bundle is not updated.

