# Connectum forms and fields: how they work today (for the mobile team)

Written 2 December 2026, from the code on `dev` (not from older docs). Every claim carries a file and line, or is marked **NOT VERIFIED**. Where an older doc and the code disagree, this document follows the code and says so. Paths are relative to `connectum/` in the Axi-apps repo. Nothing here was run against a live backend: it is a reading of the code, tests and git history.

## The 12 things that matter most (read this first)

1. **Empty dropdowns the first time.** The most likely cause is that the request goes out before the parent value is in the `values` map (the server then answers `waiting: true` with `options: []`). `waiting` does **not** mean "still being prepared"; polling never helps. In a grid, send `{...outerValues, ...thatRow}` (row wins). Also: data-source and API dropdowns allow only **4 requests in flight per connection**; the 5th gets `busy`, and a client that treats errors as "no options" shows an empty list. Full recipe in Part 2, section 6.
2. **The web does not prefetch, cache or retry dropdown options.** Each selection cell loads itself when it mounts, shows "Loading..." (disabled) until it has the list, and reloads when its parent values change. Nothing has to be loaded before the field renders; the field just must not look empty and enabled while loading (Part 2, section 4).
3. **Types that do not exist:** `image`, `signature`, `radio`, `checkbox`, `multiline`, `label`, `heading`, `datetime`, `decimal`. Use `file`, `list`, `toggle`, `text` with `multiline: true`, and `date` + `time` (Part 1, section 1).
4. **Names that do not exist:** `hiddenFields` (the real name is the per-field `hidden: true`), `editableIn`, `minRows`/`maxRows`, `regex`/`pattern`/`minLength`/`maxLength`, `placeholder`, `helpText`. `keyField` and `canEdit` exist, with limits (Part 1 section 2, Part 4).
5. **Never show:** fields with `hidden: true` or `statusLocked: true`, and any field or grid section whose own or section `condition` is false. **Never send:** an `autogenerate` value, a hidden ordinary field, or a field not shown by its conditions. **Hidden but still sent:** a hidden field that has `calc`, `fetch` or fill (Part 1, section 2.3).
6. **Show read-only:** `readOnly` fields, `autogenerate` and fill fields, a `calc` field (unless `calc.editable`), and a field locked by `inherit`.
7. **Location** is `{lat, lng, address?}`, provider independent. The web uses Leaflet + OpenStreetMap tiles + Nominatim in the browser; the server only validates. Mobile can use Google Maps with **no server change**. There is no accuracy or geofence rule (Part 3, Location).
8. **The server does run `calc` and `rule` on save**, for fields **outside grids** only, and only while the form-logic service is up (otherwise the record is saved as sent). Some older docs say "the server never runs them": that is out of date. Calcs and rules **inside grid rows** are trusted from the device (Part 3, Grids and calculations).
9. **Use the published form-logic bundle** (`/form-logic/form-logic.bundle.js`, now version 1.7.0 or newer) for conditions, calculations and rules. Do not write your own `evalCondition`. An app on a bundle older than 1.7.0 can show or hide fields differently from the web (`valueField`), older than 1.5.0 (`match`/`also`), older than 1.6.0 (calculations held back by empty text fields).
10. **Send `Yes`/`No` for switches, `yyyy-mm-dd` for dates, `HH:MM` for times, plain numbers (no commas).** Whitespace-only text counts as empty on the server.
11. **No draft concept on the server.** A record is `saved`, or `pending` when the form has an approval flow. Keep offline drafts on the device and submit with a `cid` (idempotency key, 24 h).
12. **Edit rules:** there is no view/edit/create permission triple, and no per-field or per-stage permission. Edit is per record: show **Edit** only when the row came from `submissions.list` with `withDetails: true` and `canEdit === true`. A record is locked while `pending` or `approved`; `rejected` (returned) is editable.

## What changed recently, and what to re-check

Dates from git. The five that matter most for mobile are in bold.

| Date | What | Re-check on mobile |
|---|---|---|
| 2026-11-25 | A status can say who may set it (`statusWho`, #997); Building forms is a permission `forms.manage` (#996) | status dropdown choices (use `record.actions` `statuses`); hide builder UI without `forms.manage` |
| **2026-11-24** | **A field can be compared with another field (`valueField`), form logic 1.7.0 (#963)** | take bundle 1.7.0 |
| 2026-11-22 | Empty text no longer holds a calculation back; `IIF` reads only the taken branch (1.6.0) | take bundle 1.6.0 |
| 2026-11-19 | Several rules per condition (`match`, `also`; 1.5.0) | take bundle 1.5.0 |
| 2026-11-18 | Calculated fields in a grid can be hidden (#872) | hidden calc columns are still sent |
| **2026-11-16** | **Auto Fill became a setting (`autoFill: true`) of an ordinary field; the field keeps its own type** | a fill is `autoFill === true` OR `type === "fill"` |
| 2026-11-16 | Hidden fields are left out of the Smart view forms list (#804) | |
| 2026-11-16 | People dropdowns: Show / Save, conditions from other forms (#792, #819, #821) | send the saved value, not the label |
| 2026-11-12 | Status form changes: required file and hours on Update status (#778) | |
| 2026-11-11 | Record actions (Send, Update status) replace the old ticket flow (#752) | |
| **2026-11-06** | **Record number is `connectum_recordno` in every API call (#701); `requiredWhen` added (#698)** | reserved field name |
| 2026-11-04 | `calc.editable`; server checks calcs and rules on save (#675) | |
| **2026-11-02** | **`rev`, `etag`, `cacheSec`, `ifNoneMatch`; form-logic bundle, shim and conformance file (#616)** | |
| 2026-11-01 | A hidden field that works itself out is still sent (#589) | |

**No commit in the last three months fixes empty dropdowns or first-load options.** That behaviour is not a known, fixed web bug: the web avoids it by construction (Part 2, sections 4 and 6).

**Planned or in progress:** nothing found in the repo docs for dropdown first-load/prefetch, per-field permissions, stage-based field editability or a draft state. The wizard (steps) builder is "On hold" (`docs/REQUIREMENTS_STATUS.md:96`). Connectum data sources (join) are built but **switched off by default** (`CONNECTUM_DATA_SOURCES=1`). **NOT VERIFIED:** any plan outside the repo; please ask the product owner for anything not in this file.

## Where the older docs are wrong (so you do not follow them)

| Doc | Says | Code says |
|---|---|---|
| `FORM_LOGIC_FOR_MOBILE.md` section 6; `FORM_FIELD_TYPES.md` lines 3 and 55; `sample-forms/cases.json` "about" | the server never runs `calc` or `rule` | it does, via `sd_formlogic:check` (`sd_config_values.erl:62-69`), outside grids, when the form-logic service is up |
| `FORM_LOGIC_FOR_MOBILE.md` section 7 | `waiting: true` = "a list still being prepared" | it means a parent field is empty; polling never helps (`sd_query.erl:569`) |
| `FORM_LOGIC_FOR_MOBILE.md` section 7 | `options_changed` refreshes dropdown choices; `datasource.refresh` is callable | `options_changed` is the Options menu only (`sd_cmds.erl:883`); `datasource.refresh` is a published-API operation |
| `FORM_FIELD_TYPES.md:57` | the server does not apply `dependsOn` | it does for people lists (`sd_config.erl:748-768`) |
| `FORM_FIELD_TYPES.md`, `FORM_LOGIC_FOR_MOBILE.md` 3b | `valueField` beside `in`/`between`/`notempty` is refused on save | it is left out and the rule kept (`sd_config_forms.erl:793`, 24 Nov) |
| `FORM_LOGIC_FOR_MOBILE.md` 3b | `"  "` is a value | true in the client (`condition.js:19`), but the server trims: it is empty there (`sd_config_values.erl:473-478`) |
| `TSTRUCT_STATUS_AND_SCRIPTS.md` | `editableIn` per stage | not in the code |
| `GRID_SECTIONS.md` | `minRows`/`maxRows` ignored | no handling of those keys found either way (NOT VERIFIED) |
| `SPRINT.md`, `REQUIREMENTS_STATUS.md:31` | grid sections left out; field-type rows open | grid sections are built and tested |

## Contents

1. Field types, values and visibility (including layout and labels, section 4 of that part)
2. Dropdowns and data sources
3. Location and maps; grids and calculations; validation and submission
4. Permissions and workflow
5. Sample form definitions (appendix files at the end)

Section numbers inside each part are that part's own. The questions in the request map to the parts as: 1 and 2 = Part 1; 3 = Part 2; 4, 5, 6 = Part 3; 7 = Part 1 (layout); 8 = Part 4.

---

# Part 1


## Form field types, values and visibility (verified against the code, 2 Dec 2026)

Paths are under `connectum/`. `values.erl` = `connectum-backend/src/forms/sd_config_values.erl`, `forms.erl` = `.../forms/sd_config_forms.erl`, `engine.js` = `chat-app/features/connectumChat/utils/formEngine.js`, `modal.jsx` = `chat-app/features/connectumChat/components/modals/SmartStructureModal.jsx`. Where an existing doc and the code disagree, the code is followed and the disagreement is listed at the end.

### 1. Field type keys the server accepts

The server accepts exactly these `type` keys (`forms.erl:11-13`, check at `forms.erl:157-163`; a form with any other key is refused with "type must be one of ..."):

`text, date, time, wholenumber, number, email, url, mobile, location, list, selection, fill, barcode, autogenerate, slot, payment, file, toggle`

- The key is all lower case: `wholenumber`. The form builder's own model says `wholeNumber` and converts at the edge (`form-studio/src/core/api.js:243-244`). The mobile app always sees `wholenumber`.
- `fill` is legacy. A form saved now keeps the field's own kind (text, email, url, mobile, wholenumber, number, date, time) and adds `autoFill: true` plus `fillFrom` and `sourceProp` (`forms.erl:153-155, 174`; `sd_util.erl:165-170`). A client must treat a field as a fill when `autoFill === true` or `type === "fill"` (`engine.js`, `isFill`).
- "Select from API" is `selection` with `api` and/or `source` (`forms.erl:548-568`). The builder shows one "Drop Down" for both `list` and `selection` (`form-studio/src/core/fieldTypes.js`, the `selection` entry is `hidden: true`).
- `status` is NOT a type. A status is a `list` field with `status: true`, `finalOptions` and optional `statusWho` (`sd_actions.erl:65-90`). (`sd_config_autogen.erl:13` lists `status` in an unused macro; ignore it.)
- Does NOT exist (the server refuses the key): `image`, `signature`, `radio`, `checkbox`, `multiline`, `label`, `heading`, `section`, `grid`, `richtext`, `decimal`, `integer`, `string`, `boolean`, `datetime`, `password`. Nearest things:
  - multi-line text: `text` with `multiline: true` (the builder's "Large Text"). `rich: true` is also stored, but both clients draw it as the same plain textarea (`modal.jsx:410`).
  - image / signature: `file` (photos, scans, PDFs; no signature pad). Barcode / QR: `barcode`.
  - radio or checkbox group: `list` (single) or `list` with `multi: true` (the builder's "Multi Select"). A single yes/no: `toggle`.
  - label / heading: none. A form has only fields and `sections`; a section has a caption (see section 4).
  - date and time together: none. Use one `date` and one `time` field.
  - grid: not a field type. It is a section with `grid: true`.
- Settings the builder UI might suggest but the server does not store (the field object is rebuilt from a fixed set of keys, `forms.erl:169-177`, so unknown keys are dropped): `placeholder`, `helpText`, `regex` / `pattern`, `format`, icons. The only length-like settings are `length` and `decimals` (below). NOT VERIFIED that the client never shows its own fixed placeholders: it does for `url` ("https://"), `autogenerate` ("Generated when you submit") and `fill` ("Filled in automatically") (`modal.jsx:420, 465, 468`).

#### What each type reads and how the value is sent

Everything is JSON in `tstruct.submit {name, values:{field: value}}`. A refused value comes back as `invalid_values` with `error.details.fields {field: message}`; a grid cell is `section.row.field`, rows from 0. Empty means: missing, `null`, `""`, `[]`, or text that is only spaces (`values.erl:473-478`); an empty value is skipped unless required.

| Type | Config the server reads | Send | Saved as (check at) |
|---|---|---|---|
| `text` | `length` 1..5000 (characters), `multiline`, `rich`, `default`, `unique` | text, at most 5000 characters and 20000 bytes | as sent (`values.erl:606-618`; `forms.erl:258-278, 492-494`) |
| `email` | `default`, `unique` | text | trimmed, lower case (`values.erl:623`) |
| `url` | `default`, `unique` | text matching `^https?://[^\s]+$` | as sent (`values.erl:626`) |
| `mobile` | `withCountryCode` (validation), `countryPicker`, `defaultCountry` (display hints only) | text | `sd_util:norm_mobile`: spaces and dashes removed, `+` kept; with `withCountryCode` the `+` is required (`values.erl:631`; `forms.erl:495-501`) |
| `wholenumber` | `min`, `max` (numbers), `length` 1..18 digits | number or digit text | JSON integer; `7.0` becomes `7`, `7.5` refused (`values.erl:687`, `num_size` 801+) |
| `number` | `min`, `max`, `length` 1..18, `decimals` 0..10 (not above `length`) | number or text like `"12.50"` (a thousands comma is refused) | JSON number (`values.erl:693`) |
| `date` | `min`, `max` (text `yyyy-mm-dd`), `default`, `defaultNow` | text `yyyy-mm-dd` | as sent. No `dd/mm/yyyy` on the wire (`values.erl:640`) |
| `time` | `min`, `max` (text `HH:MM`), `default`, `defaultNow` | `HH:MM` 24 hour, `HH:MM:SS` allowed | as sent (`values.erl:649`) |
| `slot` | `of` (required: the field holding the person booked) | `yyyy-mm-dd HH:MM` | as sent (`values.erl:654`; `forms.erl:570-574`) |
| `location` | `defaultNow` | `{lat, lng, address?}` or text `"lat,lng"` (lat -90..90, lng -180..180) | object `{lat, lng}` plus `address` if given (`values.erl:698-716`) |
| `barcode` | none | text, at most 5000 bytes | as sent (`values.erl:620`) |
| `payment` | `amount` (default fee, number >= 0), `currency`, `methods` (default Cash, Card, UPI) | `{amount, method?, status?}`; `status` is `paid` or `pending` (default `pending`); `paid` needs a `method` | `{amount, method, status, currency?}`; method in the form's spelling (`values.erl:659-674`; `forms.erl:481-488`) |
| `file` | `multi` | the id (text) of an already uploaded file, or a list of ids; at most 1 file, or 10 with `multi` | a list of ids (`values.erl:675-686`; upload is `POST /api/sd/files?name=...`) |
| `toggle` | `default` | `"Yes"`/`"No"`; the server also takes `true`, `false`, `y`, `n`, `t`, `f`, `on`, `off`, any capitals | the text `Yes` or `No` (`values.erl:780-791`). Send `Yes`/`No` and keep that text in values used for conditions |
| `list` | `options` (fixed list) or `source` (one of `branches, departments, designations, users, people, categories, affiliates, roles`, or `isource:<name>`), `multi`, `allowAll` (multi + source only), `prefill`, `dependsOn {field, prop}`, `labelProp`, `saveProp`, `where`, `subject`, `involve`, `status`, `myBranch`, `myDepartment` | one option text, or a list when `multi` | the option; from a `source` it is the list's own spelling, case-insensitive match (`values.erl:717-754`; `forms.erl:502-545`; `LIST_SOURCES` `forms.erl:23`). `"All"` allowed only when `multi`, sourced and `allowAll` |
| `selection` | `api` (URL, fetched by the client), `source` (`{type:"query"\|"datasource"\|"api", ...}`), `multi`, `allowTyping` | one text up to 500 characters; with `multi` a list of at most 50 (each up to 500) | the text or de-duplicated list (`values.erl:757-772`; `forms.erl:548-568`). The choice is also checked against the live source on submit |
| `fill` / `autoFill:true` | `fillFrom` (drop-down field name), `sourceProp` (column; empty = label) | normally not sent: the client copies it from the chosen item. If sent: text up to 500 | as sent (`values.erl:773`) |
| `autogenerate` | `prefix`, `suffix` (each at most 20 chars), `digits` 1..18 (default 4), `start` (default 1), `resetEvery` `never`\|`year`\|`month` | do not send | text like `INV-0017`, made by the server on save (`forms.erl:583-597`; `sd_config_autogen.erl:34-65`). A caller may name a number, but it is kept only if it is exactly what the field would make and not yet given out (`sd_config_autogen.erl:67-75`); a phone should never send one |

Settings any field can carry: `name` (valid identifier, unique, not `connectum_recordno`), `caption`, `required`, `section`, `condition`, `requiredWhen`, `hidden`, `readOnly`, `default`, `rule {expr, message}`, `calc {expr, editable?}`, `fetch`, `unique`, `uniqueMessage`, `inherit`, `axpertField` (`forms.erl:149-180, 196-244, 299-357`).
- `default` is allowed only on text, email, url, mobile, wholenumber, number, date, time, single `list` and toggle (`forms.erl:191, 309-311`).
- `defaultNow` (date, time, location) starts the field on today, now or here unless false (`forms.erl:192, 323-326`).
- `calc` is allowed on text, wholenumber, number, date, single `list`; it cannot be `required` (`forms.erl:403, 415-420`).
- `rule` is not allowed on `autogenerate` or `fill`.
- `fetch` is allowed on the single-value kinds, including single `list` (`forms.erl:427`).
- `rule`, `calc` and `fetch`: the app runs them live. On save the server re-checks `rule` and read-only `calc` for fields outside grids (Part 3, "Grids and calculations"); `fetch` is only ever done by the app.
- `length` and `decimals` exist only on text, wholenumber, number (`forms.erl:258-278`).

Real examples (from `docs/sample-forms/*.json`; the submitted value is one plausible record, each checked by `connectum-backend/test/connectum_sample_forms_test.mjs` against `docs/sample-forms/cases.json`):

```json
{ "name": "count", "type": "wholenumber", "caption": "Whole number", "min": 0, "max": 1000 }      // send 42 or "42" -> saved 42
{ "name": "mobileIntl", "type": "mobile", "caption": "Mobile with country code", "withCountryCode": true } // send "+91 98765 43210" -> "+919876543210"
{ "name": "pay", "type": "payment", "caption": "Payment", "methods": ["Cash","Card","UPI"], "currency": "INR" } // send {"amount":250,"method":"upi","status":"paid"} -> {"amount":250,"method":"UPI","status":"paid","currency":"INR"}
{ "name": "invoice", "type": "autogenerate", "caption": "Invoice number", "prefix": "INV-", "digits": 4 } // not sent -> "INV-0001"
{ "name": "agree", "type": "toggle", "caption": "I agree", "required": true }                       // send true -> "Yes"
{ "name": "photo", "type": "file", "caption": "One photo", "required": true }                       // send "<file id>" -> ["<file id>"]
{ "name": "kind", "type": "list", "caption": "Kind of leave", "options": ["Sick","Casual","Other"], "required": true } // send "Sick"
{ "name": "pick", "type": "selection", "caption": "Colour", "source": {"type":"query","form":"sample_colour","valueField":"colour","labelField":"colour","columns":["code"]}, "required": true } // send "Red"
{ "name": "pickCode", "type": "fill", "caption": "Code", "fillFrom": "pick", "sourceProp": "code" }   // legacy shape; a new form would be {"type":"text","autoFill":true,"fillFrom":"pick","sourceProp":"code"}
```

A `list` or `selection` returns the values in the same shapes the sample records show. The submitted value for a `location` is `{"lat": 12.97, "lng": 77.59, "address": "..."}`. The sample forms contain no real customer data.

### 2. Visibility, precedence, and what the server does on submit

Mobile and web evaluate the same logic: the mobile app is meant to run the published `form-logic` bundle (`docs/FORM_LOGIC_FOR_MOBILE.md`), and the web's own mirror is `engine.js`. There is no property named `hiddenFields`, and no per-field "show on new / edit / view" or per-role flag in the field definition (NOT found in `forms.erl`; `sd_config_forms.erl:169-177` shows the full set of keys kept). Role-style differences come from other mechanisms (see 2.6).

#### 2.1 Order the client applies (web `engine.js:129-141, 199-215`; `modal.jsx:1000-1030`)
1. `hidden` or `statusLocked`: the field is not drawn at all (`isFieldVisible`, `engine.js:133`).
2. The field's own `condition` must hold (`evalCondition`, `form-studio/src/core/condition.js`).
3. The field's section's `condition` must hold (`engine.js:136-140`). A grid section with a false condition keeps no rows (`engine.js:84`; `values.erl:386-387`).
4. Only then is the field drawn, as editable, or read-only if `readOnly`, or its `calc` is not `editable`, or `inherit.lock` locks it (`modal.jsx:503-505`).
Sent fields: the field is sent if it is shown, or if it is hidden but "made for the person" (`calc`, `fetch`, `autogenerate`, fill) and its own and section conditions hold (`isSentField`, `engine.js:129`). Empty values are not sent. A drawn `autogenerate` is never sent (`engine.js:154-155`).

#### 2.2 What the server does, in order (`values.erl:285-309`, `check_values_m`)
1. `inject_read_only` (`values.erl:331-343`): for a `readOnly` field, or a `hidden` field whose value is not made for the person (`hides_value`, `values.erl:325-327`):
   - new record: the value becomes the field's fixed `default`; with no default, a readOnly field keeps what was sent (the field's `defaultNow` value etc.), a hidden one is removed;
   - edit: the saved value is kept, whatever was sent.
2. A switch is normalised to `Yes`/`No` first so conditions see that text (`values.erl:313-320`).
3. Section conditions are evaluated; a field is "visible" when its section and its own `condition` hold (`values.erl:292, 466-471`).
4. A field that is `autogenerate` or not visible is skipped: not checked, not required, its value is not saved (`check_one`, `values.erl:357-359`).
5. For a visible field: empty and required (`required`, or `requiredWhen` holding) gives "This field is required."; empty and not required is skipped; otherwise `check_type` by `sd_util:kind` (a fill is checked as `fill`: any text up to 500).
6. `requiredWhen` is judged against the "counted" values: the form's values minus fields that are not shown (`values.erl:295, 373-378`).
7. Grid sections: each non-empty row is checked field by field, with the row's values over the form's (`values.erl:384-432`). Maximum 200 rows. A row holding only a number the server makes or a read-only default is empty and dropped (`values.erl:447-454`).
8. The server then adds the `autogenerate` numbers (`sd_config_autogen.erl:34-50`).

#### 2.3 Hidden, exactly (`forms.erl:303-305`, `values.erl:322-327`; `docs/FIELD_DEFAULTS.md`)
- Ordinary `hidden` field (typed by a person): do not show it and do not send it. The server ignores any value and saves its `default` (new) or the saved value (edit).
- `hidden` + `calc` / `fetch` / `autogenerate` / fill: hide on screen, still compute and send (except `autogenerate`: never send). The server takes, checks and saves it.
- A hidden field cannot be `required` unless it has a default, a calc, or is an autogenerate (`forms.erl:331-332`) and cannot have `requiredWhen` (`forms.erl:374`).
- A hidden column of a grid is not shown or asked for; if made for the person (calc, fetch, autogenerate, fill) it stays in the rows and is sent (`engine.js:23-26`).
- A hidden field is also left out of the Smart view's forms list; in the Studio list it is shown only to the structure's creator and administrators (`docs/FORM_FIELD_TYPES.md` table row `hidden`; commit d38ea884). NOT VERIFIED here: the exact server filter for this.

#### 2.4 Read only
- `readOnly: true` on an ordinary field (`forms.erl:302`): draw it inert with a lock mark (`modal.jsx:503-505`), show its value, do not let it be edited. A new record gets the fixed `default` whatever was sent; an edit keeps the saved value.
- `autogenerate` and fill (`autoFill` / `type fill`) are read-only by nature (`forms.erl:301`) and are not marked `readOnly`. The web draws them as read-only text inputs with the placeholders "Generated when you submit" / "Filled in automatically" (`modal.jsx:463-468`), unless `hidden`.
- A `calc` is read-only unless `calc.editable` is true (`fieldCalc.js:26`); if editable, the typed value wins and clearing it brings the calculation back.
- `inherit` (start from another record): locked or not by a Yes/No field named in `inherit.lock` (`forms.erl:280-297`; `modal.jsx` `inheritLocked`).
- A status dropdown (`list` with `status: true`) is `statusLocked` on the entry form: not drawn (`engine.js:133`, `sd_actions.erl:333-339`); it starts at the first status and changes through Update status.

#### 2.5 Conditions (`values.erl:480-581`, `forms.erl:776-800`)
- Shapes: `{field, op, value}`; `{all:[...]}` / `{any:[...]}`; or several rules in one object: `{field, op, value, match:"all"|"any", also:[...]}` (at most 10 rules in all).
- `op` is one of `eq, ne, gt, lt, gte, lte, in, between, notempty`.
- `valueField` compares with another field of the same form (only `eq, ne, gt, lt, gte, lte`).
- The same shape works for a field's `condition`, a field's `requiredWhen` and a section's `condition`.
- Numbers compare as numbers when both sides are numbers, else as text (capitals count). Ordering operators are false on an empty value. A list value (multi select) holds the item or not for `eq`/`ne`. An unknown operator counts as met.
- The mobile app should call `ConnectumFormLogic.evalCondition`, not write its own.

#### 2.6 Role and stage visibility
- A form is offered through an option; options carry "applicable to" rules (category, affiliate, department, branch, designation) (`docs/REQUIREMENTS_STATUS.md` R10, done). That decides who sees the form, not which field.
- Field-level role visibility: none exists. Per-field `myBranch` / `myDepartment` only narrow a list of branches/departments/designations to the person's own (`forms.erl:215-227`).
- Stage-based: a status field can restrict who may move a record into each status (`statusWho`, `sd_actions.erl:84-132`, commit b2b6569d). This is an action permission, not field visibility.
- Form-level `hideFromManagers` exists (`sd_config.erl:1436`). NOT VERIFIED how it reaches the client.

#### 2.7 Mobile summary
- Never show: any field with `hidden: true`, and any field with `statusLocked: true`; any field or grid section whose own or section `condition` is false.
- Never send: a hidden non-computed field; a field not shown by its conditions (the server drops it anyway); an `autogenerate` value; empty values.
- Show read-only: `readOnly`; `autogenerate` and fill fields (once they have a value, or with the placeholder text); a `calc` field without `editable`; a field locked by `inherit`.
- Hidden but still sent: `hidden` fields with `calc`, `fetch`, or fill whose conditions hold (compute them with the form-logic bundle; `fetch` is the app's call to `form.options`).
- Serial number / created by / created on: not form fields in the code searched. The record number appears in API data as `connectum_recordno`, a reserved field name (`forms.erl:156-159`). NOT VERIFIED: where "created by/on" is returned for a record on the phone.

### 3. What changed recently (git, since Oct 2026)

Dates are from `git log --date=short` on the form files and docs.
- 2026-11-25 `b2b6569d` A status can say who may set it (per-status `statusWho`) (#997)
- 2026-11-25 `5d5f5533` Building forms is a permission (Build forms) (#996)
- 2026-11-24 `03d4598f` `valueField` beside `in`, `between`, `notempty` is left out, not refused
- 2026-11-24 `ac98e999` Compare a field with another field (`valueField`), form logic 1.7.0 (#963)
- 2026-11-22 `5707753f` An empty text field no longer blocks a calculation; `IIF` reads only the taken branch, form logic 1.6.0 (#939)
- 2026-11-19 `ef7f4bad` Several rules per condition (`match`, `also`), form logic 1.5.0
- 2026-11-18 `4184e548` Calculated fields in a grid can be hidden (#872)
- 2026-11-17 `74681498` File fields with several files: each attaches as it uploads (#854)
- 2026-11-16 `361f89c4`, `ad998486` Auto Fill became a setting (`autoFill: true`) of an ordinary field; a self-filling field keeps its own kind (#836, #830)
- 2026-11-16 `d38ea884` Hidden fields are not in the Smart view; Studio list shows them only to creator and administrators (#804)
- 2026-11-16 `0ec7247f`, `0f5f8e7c`, `0562ebbb` People drop-downs get Show, Save, conditions, order and columns (#792, #819, #821)
- 2026-11-12 `c587c650` Status: required file and hours worked on Update status, four hidden fields that keep the latest of each (#778)
- 2026-11-11 `46a8e0e0` Record actions (Send, Update status) replace the old ticket flow (#752)
- 2026-11-06 `67c78780` Record number is `connectum_recordno` in every API call (#701)
- 2026-11-06 `47c42bbc` `requiredWhen` (#698)
- 2026-11-04 `22a0f422` Calculation Read only switch (`calc.editable`), drop-down fill from another form, form logic on the server (#675)
- 2026-11-02 `553f1644`, `7058a977`, `2c6626b2` Form-logic bundle/shim/conformance, `rev`/`etag`/`cacheSec`, conditions in the published logic, `toggle` spellings (#616, #615, #624)
- 2026-11-02 `24d3d317`, `41ba38a7` Status field type (a `list` flag), hidden status/completion on entry forms
- 2026-11-01 `c4044ab7` A field that works itself out or fills itself can be hidden and is still sent (#589)

Planned / not done in docs: the section-grid "multiple values" feature was "left out on purpose" on 21 Oct (`docs/REQUIREMENTS_STATUS.md:31`), yet a grid section with `grid: true` is built and tested now (so that line is stale). `R33` wizard builder and runner (steps with conditions) is "On hold" (`docs/REQUIREMENTS_STATUS.md:96`). `docs/SPRINT.md:47-58` still shows the field-type and condition items unchecked, although `REQUIREMENTS_STATUS.md` marks R24-R26 done. `docs/NEXT_STEPS.md` has no open form-field items (it says it is history only). No form TODO was found in these three files.

### 4. Layout and labels

- Order: the form's `fields` array order is the order. The web draws first the fields outside any section, then each section in the order of `sections`; a grid section is a card of its own (`engine.js:199-215`; `modal.jsx:1000-1010`). Fields keep array order inside a section.
- Sections: `{name, caption, condition, grid?}` only (`forms.erl:627-650`). A field joins one with `section: "<name>"`. There are no tabs, steps or wizard pages in the form definition; no column width, row/column span or grouping setting is stored. The web uses one rule: a large text (`multiline` or `rich`) and a `file` field are drawn full width (`modal.jsx:551, 1014`); everything else is one standard cell, responsive. NOT VERIFIED how the design pack's phone layout should map this.
- Grid (repeating) sections: `grid: true`. The person adds rows; each row holds the section's fields; at most 200 rows; a row with nothing in it is dropped. Hidden columns are skipped (`engine.js:23-26`).
- Labels: `caption` is the label (the server falls back to `name` when `caption` is missing, `forms.erl:170`). A section has its own `caption`. `*` is shown when the field is required now (`required`, or `requiredWhen` holding). A lock mark with the text "Read only" marks read-only fields (`modal.jsx:505`).
- Localization: no translation of captions was found in the code (no `i18n` or `useTranslation` in `chat-app`); captions are whatever text the form's author saved. NOT VERIFIED beyond a search for those two names.
- Help text, placeholder, icons, formatting hints: none stored (see section 1). Number inputs get `min`/`max`; `mobile` and `date` take `defaultCountry`, `min`/`max` hints (`modal.jsx:418-433`).
- Per-person layout: a person can reorder fields, sections and grid columns in their own view, kept on the server (`formlayout.get / save / reset`, `sd_formlayout.erl`; `docs/FORM_LAYOUT.md`). The server checks only the shape and sizes (names up to 100 characters, 500 per list, 200 sections, 64 KB, 300 forms per person) and drops repeated names. Names no longer on the form are ignored and new fields come last. The web offers this only for a form opened through an option, not when editing a saved record. The saved layout is still shown while editing (`docs/FORM_LAYOUT.md`).

### 5. Doc versus code disagreements

1. `docs/FORM_FIELD_TYPES.md` (condition row) and `docs/FORM_LOGIC_FOR_MOBILE.md` (3b, "Saving") say a `valueField` beside `in`, `between` or `notempty` is refused when the form is saved. The code leaves it out and validates the rule without it (`forms.erl:793`, commit `03d4598f`, 24 Nov).
2. `docs/FORM_LOGIC_FOR_MOBILE.md` 3b says spaces are a value, so `"  "` is not empty and `notempty` is true. That is true of the client (`condition.js:19`), but the server's `empty/1` trims text (`values.erl:473-478`), so on the server `"  "` is empty (not required-satisfying, `notempty` false). Do not send whitespace-only text as a value.
3. `docs/FORM_FIELD_TYPES.md` lists no `length`, `decimals`, `multiline`, `rich`, `inherit`, `statusWho`, `status`, `myBranch`, `myDepartment`, `allowTyping`, `prefill` or `labelProp`/`saveProp`; the code reads all of them (sections 1 and 2.4).
4. `docs/FORM_FIELD_TYPES.md` calls `selection` "Select from API"; the type key is `selection`, and there is no key named `Select from API`.
5. `docs/FORM_FIELD_TYPES.md` (lines 3, 55) and `FORM_LOGIC_FOR_MOBILE.md` section 6 say the server never runs `calc` or `rule`. That is stale: `sd_config_values.erl:62-69` calls `sd_formlogic:check` after every other check passes (see Part 3). It applies only outside grids and only while the form-logic service answers.
6. `sd_config_forms.erl:427` allows `list` in `FETCH_TYPES`, but the same list in `sd_config_autogen.erl:24`, `sd_config_options.erl:26` and `sd_config_orgrecords.erl:24` does not (duplicated macros). `sd_config_forms` is the module that validates fields, so `list` is accepted for `fetch`. The docs say only "text, email, ... time".
7. `docs/SPRINT.md` shows the field-type and condition rows unchecked and `docs/REQUIREMENTS_STATUS.md:31` says grid sections were left out; both are stale (grid sections exist; R24-R26 are done).
8. Frontend hides a `hidden` grid column unless it is made for the person (`engine.js:23-26`), which `docs/FIELD_DEFAULTS.md:38` states correctly; no disagreement, listed only for completeness.



---

# Part 2


## Dropdowns and data sources

Verified against the code on `dev` (2 Dec 2026). Paths are under `connectum/`. Where a doc and the code disagree, the code is what is written here. "NOT VERIFIED" marks what could not be checked.

### 1. The short version

- **Two families of dropdown.** `type: "list"` (static options, or an organisation list named by a text `source`) is carried **inside `tstruct.get`**, so no extra call is needed. `type: "selection"` (a `source` that is an object: another form, a data source or an API) is **never** carried with the form. Its choices must be asked for with `form.options` (or `datasource.run`).
- **`waiting: true` does NOT mean "the list is still being prepared".** It means "a field this list depends on is empty, so nothing is offered yet". The reply has `options: []` and the server did no lookup (`sd_query.erl:569`, `sd_datasource.erl:344`, `sd_api.erl:1314`, `sd_config.erl:635`). Asking again with the same `values` gives `waiting: true` again, so polling does nothing. The only fix is to send the parent's value. `FORM_LOGIC_FOR_MOBILE.md` section 7 ("a list still being prepared") is wrong on this point.
- **The server never sees grid rows.** `form.options` takes one flat `values` map. For a dropdown in a grid row the client must send the outer fields **merged with that row's own cells** (row wins). This is the most likely cause of "empty the first time, fine after add and remove a row": the first request goes out before the parent value is in the map, or with only the outer values.
- A request can also fail with `busy` or `rate_limited` (section 5). A client that treats any error as "no options" will show an empty dropdown, and nothing retries it.

### 2. Every way a dropdown gets its options

| # | Kind | Field definition | Where the choices come from | Needs a call? |
|---|---|---|---|---|
| a | Static list | `type:"list"`, `options:["A","B"]`, `multi?` | the form itself | No |
| b | Organisation list | `type:"list"`, `source: "branches" \| "departments" \| "designations" \| "categories" \| "affiliates" \| "roles" \| "users" \| "people"`, `where?`, `myBranch?`, `myDepartment?`, `allowAll?` (multi), `dependsOn?` | `tstruct.get` fills `options` at the time of the call (`sd_config.erl:546-604`, `sd_config_values.erl`: `source_names`) | No |
| c | Connectum data-source list | `type:"list"`, `source: "isource:<name>"` | same, `options` + `optionLabels` + `optionData` (`sd_config.erl:547-565`). Switched off unless the server has `CONNECTUM_DATA_SOURCES=1` (`sd_util.erl:195`) | No |
| d | People list | `type:"list"`, `source:"users"` or `"people"`, optional `labelProp` (Show), `saveProp` (Save), `peopleQuery` | `tstruct.get` carries the people (`options` = what is saved, `optionLabels` = what is shown). **Exception:** if `peopleQuery.params` is non-empty (its conditions wait on another field), it is not carried but asked for with `form.options` (`sd_config_values.erl:178-181`, web: `waitsOnForm` / `asSelection`, `selectionSource.js:62-64`) | Only when `peopleQuery.params` is set |
| e | Selection from another form | `type:"selection"`, `source:{type:"query", form, valueField, labelField?, columns?, where?, sort?, limit?, params?}` | `form.options` | Yes |
| f | Selection from a data source or API | `type:"selection"`, `source:{type:"datasource"\|"api", name, params:{p:{field:"<field>"} \| {value:"<fixed>"}}, valueColumn?, labelColumn?}`, `allowTyping?` | `form.options` | Yes |
| g | Cascading (parent and child) | list: `dependsOn:{field, prop}` with `prop` in `department \| branch \| designation \| city` (`sd_config.erl:786-791`). Selection: `source.params` (`{field}`) and, for a query, conditions `{field, op, param}` | list: filtering is done **by the client** from `optionProps`. Selection: the server filters, via the `values` you send | list: No. Selection: Yes, again on every parent change |
| h | Search as you type | only `source.type:"query"` (and people lists that wait on the form) | `form.options` with `search` | Yes |
| i | Paging | only `source.type:"query"`: `limit`, `offset` | `form.options` | Yes |

Limits on what a `tstruct.get` carries (kinds a to d): at most **1000** options per list. There is **no truncation flag**; a list longer than that is silently cut (`sd_config.erl:552`, `sd_config.erl:575`, `sd_config.erl:579`). A multi-select fed from data allows at most 50 choices (`sd_config_options.erl:21`).

#### 2.1 Lists carried in `tstruct.get` (kinds a to d)

The field comes back with these extra keys (`sd_config.erl:546-604`):

```json
{ "name": "person", "type": "list", "source": "people",
  "dependsOn": { "field": "department", "prop": "department" },
  "options":      ["asha", "bala"],
  "optionLabels": { "asha": "Asha Rao", "bala": "Bala K" },
  "optionProps":  { "asha": "Ops", "bala": ["Ops", "Sales"] },
  "optionData":   { "asha": { "city": "Pune" } } }
```

(constructed from the code, not a captured reply)

- `options` are the **values to save**. `optionLabels` maps value to the **text to show** (missing means show the value). `optionProps` is only present when `dependsOn` is set: each option's profile property, as a text or a list of texts when a person holds several departments, branches or designations. `optionData` is only present when another field of the form is a Fill that copies a column of this list (`fillFrom` and `sourceProp`), or the list has "Also bring" columns.
- **Client-side cascade for kind g (list)**: show only options whose `optionProps[o]` equals (ignoring case and spaces) the parent field's current value; with no parent value show nothing. When the parent changes, drop a chosen value that no longer fits (a single choice becomes empty, a multi keeps the ones that still fit). Web: `form-studio/src/core/listChoices.js:8-44`, `SmartStructureModal.jsx:294-320` (`ListSelect`).
- The server **does** check `dependsOn` for people lists when the record is saved: "Choose only people who fit <parent>." and "Choose <parent> first." (`sd_config.erl:748-768`, `list_check`). `FORM_FIELD_TYPES.md:57` says it does not: wrong for people lists.
- An organisation list that is narrowed per person (`myBranch`, `myDepartment`) is built for **the person who calls `tstruct.get`** (`sd_config.erl:572`). Do not share a cached `tstruct.get` between people.
- Show and Save: the value saved for a people list is the username unless `saveProp` says otherwise (`PEOPLE_DROPDOWN_SHOW_SAVE.md`). Always send the **value**, never the label.

#### 2.2 `form.options` (kinds d-with-params, e, f, g-selection, h, i)

**Request** (WebSocket `/sd`, action `form.options`, level user, runs as a "slow" action, 30 s hard limit: `sd_lane.erl:23`):

```json
{ "tstruct": "sample_selection", "scope": "admin", "field": "pick",
  "values": { "cityfield": "Goa" },
  "search": "gre", "limit": 50, "offset": 0,
  "ifNoneMatch": "3fa9c1d2b7e04a55" }
```

| Param | Meaning |
|---|---|
| `tstruct`, `field` | required, text. Otherwise `invalid` "tstruct and field are required." (`sd_config_values.erl:166`) |
| `scope` | `"user"` for a form a person made themselves (`tstruct.user.*`), anything else (or left out) means an administrator-made form. Use the same scope you got the form from |
| `values` | a **flat** map `{fieldName: value}` of the form's current values. The server reads only the fields named in the source's `params` and conditions. A value may be a text, a number, or an object `{value, label}` (it uses `value`). The web flattens objects first |
| `search` | text typed. Query sources and "waiting" people lists only. Capitals do not matter; "starts with" matches come first, then "contains" (`FETCH_FROM_CONNECTUM.md`) |
| `limit`, `offset` | **query sources only**. `limit` is clamped to the author's `source.limit` (default 500, max 2000); `offset` 0 to 10,000,000 (`sd_query.erl:40-41`, `sd_query.erl:589`). Datasource and API sources ignore both and always return at most **500** rows (`sd_datasource.erl:366`, `sd_api.erl:1328`) |
| `ifNoneMatch` | the `etag` you hold. A different or non-text value just gets the full answer |

The web does not call `form.options`. It calls `datasource.run` with `{tstruct, scope, field, values, limit: 500, search?}` (`form-studio/src/core/api.js:679-690`, `SmartStructureModal.jsx:73-84`), which runs the same code (`sd_cmds_forms.erl:457`) but has **no `etag`, `notModified` or `cacheSec` handling**. Either action works for mobile. Use `form.options` if you want the etag.

**Response, query source** (kind e; real shape from `sd_query.erl:841-850`, example values from `sample_selection` in `FETCH_FROM_CONNECTUM.md` and `connectum_form_cache_test.mjs`):

```json
{ "options": [ {"value":"Green","label":"Green"}, {"value":"Red","label":"Red"} ],
  "columns": ["value","label","code"],
  "rows":    [ {"value":"Green","label":"Green","code":"G-02"}, {"value":"Red","label":"Red","code":"R-01"} ],
  "total": 2, "truncated": false, "waiting": false,
  "cached": false, "ready": true, "refreshedAt": 1764660000000,
  "cacheSec": 0, "etag": "3fa9c1d2b7e04a55" }
```

**Response, data source or API** (`sd_datasource.erl:389-393`): same keys except `rows` hold the source's own columns (the keys are the source's column names, not `value`/`label`), there is no `ready`, and `cacheSec` is the source's own (0 to 3600, `sd_cmds_forms.erl`/`sd_config_values.erl:cache_sec`). `options` are built from `valueColumn` and `labelColumn`, de-duplicated by value, empty values dropped (`sd_datasource.erl:409-419`).

```json
{ "options": [ {"value":"P1","label":"Alpha"}, {"value":"P2","label":"Beta"} ],
  "columns": ["id","name"],
  "rows":    [ {"id":"P1","name":"Alpha"}, {"id":"P2","name":"Beta"} ],
  "total": 2, "truncated": false, "waiting": false, "cached": false,
  "refreshedAt": 1764660000000, "cacheSec": 120, "etag": "9e1c0b6a44d2f801" }
```

(constructed from the code; `connectum_form_cache_test.mjs:75-90` checks `cacheSec: 120` and an etag, `sample-forms/README.md:53` says three rows)

**Field meanings**

| Key | Meaning |
|---|---|
| `options[].value` | what to **save** (always text) |
| `options[].label` | what to **show**; equals `value` when the source has no label |
| `columns` | for a query source: `["value","label", ...columns the author asked for]`. For data source or API: the source's own column names |
| `rows` | one object per choice with every column. Use it for **fill-from-selection**: `rows[i][sourceProp]`. A multiple-choice field of the source makes several rows |
| `total` | how many matched (query: before paging) |
| `truncated` | the list was cut (the 500 rows, the author's limit, or a source that said so). Show a "type to narrow" search box when true and the source is a query |
| `waiting` | see section 3: a parent field is empty. `options` is `[]` |
| `cached` | the server reused its own copy (20 s for a query per form version; 30 s or the source's `cacheSec` for a data source or API) |
| `ready` | query only: `false` means the index is still being built in the background; the answer is **complete but slower** (`sd_query.erl:524-542`). Not a reason to retry |
| `cacheSec` | how long the **server** keeps this answer; 0 for a query (it is read live). A hint for how long the app may keep its copy |
| `etag` | a fingerprint of `options`, `columns`, `rows` and `truncated`. Absent while `waiting` is true |
| `notModified` | with `ifNoneMatch` equal to the etag the whole answer is `{ "notModified": true, "etag": "...", "cacheSec": N }` and nothing else (`sd_cmds_forms.erl:733-742`). Keep what you hold |

**Errors** to handle (all end in an empty list if ignored): `forbidden` (the person may not read the source), `not_found` ("The data source for this field no longer exists." / "The form behind this field no longer exists."), `invalid` ("That field does not read a data source or an API."), `rate_limited`, `busy`, and a source that did not answer within 30 s.

Other single-value answers: for a field with `fetch` (not `source`) the reply is the first match only (section 6).

### 3. What `waiting: true` is, and what to do

- A selection's `source.params` (and a query's `where` conditions that use `param`) name fields of this form. If any of those fields is empty (`null`, `""`, `[]`) the server answers `{options:[], columns:[], rows:[], total:0, truncated:false, waiting:true}` immediately, with no `etag` (`sd_query.erl:569-577`, `sd_datasource.erl:355-360`, `sd_api.erl:1313-1319`).
- A param marked `optional: true` (query sources) does not make the list wait; it is just null.
- **Do not poll.** The answer cannot change until the parent value changes. The right behaviour is the web's: show the dropdown disabled with "Choose <Parent> first", **do not send the request at all** when a required param is empty (the web checks this itself with `sourceParams` and never calls the server, `selectionSource.js:20-33` and `:49-53`), and send it as soon as the parent has a value. Treat any `waiting: true` you do get as "not ready, ask again when a parent changes", never as "this list is empty".
- Because the server does not mark which field it is waiting for, work out the missing parents from the field definition: every `source.params.<p>.field` without `optional`.
- On the web a chosen child value that is not on the new list is cleared when the list loads (`SmartStructureModal.jsx:143-159`, same rule as the list cascade). While the list is empty because it is waiting this also clears the child.

### 4. When options are loaded (web behaviour, verified)

1. **Lists in `tstruct.get`** (kinds a to d without params): nothing else to load. They are ready the moment the form arrives.
2. **Selections** are loaded **lazily, per field, when the field is drawn**: each `SelectionField` runs its own load in a `useEffect` when it mounts, and again whenever its **key** changes (`SmartStructureModal.jsx:103-141`). The key is `JSON.stringify([source.name or source.form, {param: value}])` (`sourceKey`, `selectionSource.js:56`). There is **no prefetch, no cache, no polling and no retry timer** in the web. A load that fails shows "Couldn't load options (...)" with a **Retry** button (`:176-179`), or, if `allowTyping`, a text box.
3. Until the answer arrives the web shows the dropdown **disabled with "Loading..."** (`items === null`). It is never shown enabled and empty (`:168`).
4. The server also lists `datasource.run` / `form.options` for own-store sources (query) in a worker pool of 64, and for data sources and APIs in a pool of **4 in flight per connection** (section 5).

### 5. Why mobile dropdowns can come up empty (checked against the server)

1. **Parent value missing from `values`** (most likely). The reply is `waiting: true` and an empty list. In a grid, a parent that lives in the same row must be in `values` too (section 6).
2. **`busy` error.** Data-source and API selections count as "slow" actions: at most **4 in flight per connection**; the 5th is answered at once with `busy` "Too many requests at once -- wait a moment and retry." (`sd_lane.erl:20-24`, `:162-163`). A form with many such dropdowns, or a grid that opens a row of them, fires more than 4 at once. Selections that read **Connectum's own forms** (query sources) get a separate pool of 64 (`sd_lane.erl:56-61`, `sd_config_values.erl:130-141`). The web is not hit by this much because it mounts one dropdown per visible field; a mobile app that prefetches every row at once will be. **Queue the requests (at most 3 to 4 at once) and retry on `busy`.**
3. **`rate_limited`.** Data sources and APIs: 240 lookups a minute per person (`sd_datasource.erl:346`, `sd_api.erl:1322`); query sources 3000 a minute (`sd_query.erl:593`).
4. Treating `rate_limited` / `busy` / a timeout as "no options".
5. A field whose options are `[]` because **the person is allowed none** (an organisation list narrowed by `myBranch`, a people list with conditions that offer nobody, a form whose fetch rule denies them). The reply is a normal empty list. Not an error.

### 6. Dropdowns inside a grid (table)

How the server sees it:
- A grid cell is an ordinary field whose `section` is a section with `grid: true`. `form.options` has **no row parameter**: the server only reads the flat `values` map. A grid cell's `source.params.<p>.field` may name a field **outside** the grid or a **sibling cell of the same row**.
- Saving checks each row on its own, with the row's cells merged over the outer values, and names the bad cell `section.row.field` with rows counted from 0, for example `lines.1.who` (`connectum_query_test.mjs:367-384`, `sd_config_values.erl:check_grid`).
- A record may ask for at most 40 different source lookups at once; a grid with more distinct parent values is refused on save with "This record asks for more than 40 different lists of choices at once." (`sd_config_values.erl:240`). The same lookup is made once however many rows use it.
- The test `connectum_query_test.mjs:384` shows the form asking for a row's dropdown with `datasource.run {tstruct, field:"who", values:{cityfield:"Pune"}}` and getting that city's list.

What the web does, for **every** row (new, added, or an existing record opened for view or edit) is the same code path:
1. `RepeatBody` builds the row's context as `{...outer, ...row}` (`rowContext`, `form-studio/src/core/gridModel.js:49`; `SmartStructureModal.jsx:545`). `outer` is the values of the fields outside the grids.
2. It draws every visible cell with `FieldInput ... values={ctx}` (`:562`). A selection cell is the same `SelectionField` as outside a grid (`:448`), so it runs `loadSelectionOptions` on mount with `ctx` as the form data (`:103-141`) and sends `datasource.run {tstruct, scope, field: <cell name>, values: <ctx, objects flattened>, limit: 500}` (`:73-84`).
3. The cell has its own key (parent values inside `ctx`), so when the parent in the same row or outside changes, **that cell** reloads and nothing else does.
4. An existing record: its saved rows are loaded into state first; each row's cells then mount and load their own lists in the same way. The saved value stays on screen (the child is only cleared when the list has loaded and does not contain it, `:143-159`). `fromRecordRef` additionally keeps a value that comes from the chosen record (`inherit`).
5. A cell is not shown at all until its show-condition holds, so its list loads when it appears (`rowFieldVisible`, `:552`).
6. **Nothing is preloaded before the row renders, there is no shared cache across rows, and nothing retries on its own.** The guarantee on the web is simply: the cell is disabled and reads "Loading..." until it has its list, and its request always carries the merged outer + row values. Every cell makes its own request, so ten rows with the same parent make ten calls (the server answers repeats from its 20 s or 30 s cache).
7. To read a saved record without loading any list, show `labels[field] ?? values[field]` (`submissions.list` with `withDetails`, `submission.get`; documented in `CONNECTUM_API.md:1295`; the label is stored at save time for selections, and people are labelled under `labels`). For a grid cell the key form is **NOT VERIFIED**; the web's own view uses the same field lookups. For a view-only screen this avoids every list call.

**Recipe for the mobile app (grids)**

1. When the form opens, get it with `tstruct.get`. Kinds a to d are ready. Remember `rev`.
2. For each grid cell of type `selection`, record its `source.params` and which parent fields it needs (the non-optional `{field}` entries). For a query source, also the conditions' `param`s.
3. Build the **request map for a row** as `{...topLevelValues, ...thatRow'sCellValues}` (row wins). Flatten `{value,label}` objects to their `value`. Send **only** the fields it needs if you like, but always include sibling cells it reads.
4. Never send the request while a required parent is empty. Show the cell disabled with "Choose <Parent> first". When the parent gets a value (in the row or outside), request.
5. Key your in-memory result by `(form, field, JSON of the parent values)`. A new row, an added row, a removed row (renumbering rows does not matter: the key has no row number) or a row opened from a saved record all reuse a result you already have.
6. **Open an existing record in this order**: set the rows' values first, then compute each cell's key and request. Do not request before the row values (and the outer values it depends on) are set: that is what makes the first request `waiting: true` and empty.
7. Queue the requests: at most 3 to 4 running at once for data-source/API fields (query sources can go wider, 8 is safe). On `busy`, `rate_limited` or a timeout, retry after a short wait with back-off, and show a Retry button after the second failure. Never show an empty enabled dropdown while a request is running or failed: show "Loading..." (disabled) or the Retry state.
8. A saved value must remain visible while its list loads or fails (use `labels[field] ?? value`), and must not be cleared because the list has not arrived. Clear a child only after you hold a **successful, non-waiting** list for the new parent value and the child is not on it.
9. If you use `ifNoneMatch`, keep the etag with the same key as in step 5. `notModified` means "keep what you have".
10. On save the server checks every choice against the live source: "That is not one of the choices on offer." (a source cut at its limit accepts the value). A field with `allowTyping: true` skips that check.

Things the web does **not** do that mobile might assume: it does not prefetch lists before a row renders, it does not poll `waiting`, and it does not call `form.options` or use `etag`.

#### Recent changes on this area (git, last 3 months)

I found **no commit** whose message says it fixes empty dropdowns or first-load options. Commits that touch the relevant code (`git log --since=2026-09-01`):

| Date | Commit | What |
|---|---|---|
| 2026-11-16 | `0f5f8e7c` (#819) | people lists get the conditions of any other form (`selectionSource.js` `waitsOnForm`/`asSelection`) |
| 2026-11-16 | `ad998486` (#830) | Auto Fill is a setting (`autoFill`) of an ordinary field |
| 2026-11-12 | `68d9ba03` (#772) | multi-select values brought in whole |
| 2026-11-06 | `34f0b2d4` (#682) | slow-changing answers kept on the device (IndexedDB); this is the organisation list, not form options |
| 2026-11-05 | `fd7801da` (#677) | Connectum data sources (find a field, join) |
| 2026-11-02 | `553f1644` (#616) | `rev`, `etag`, `cacheSec`, `ifNoneMatch` introduced (form logic for the mobile app) |
| 2026-11-24/25 | `deef8659` (#989) | "my designation" in conditions (sd_query) |
| 2026-10-31 | `223da258` (#572) | folder rename (`web` to `form-studio`, `src` to `chat-app`) |

### 7. Fill-from-selection (`fillFrom`, `sourceProp`) and fetch

**Fill from a selection** (`FIELD_FILL_FROM_SELECTION.md`; verified in `SmartStructureModal.jsx:700-710`, `:752-760`)
- A field is a fill when `autoFill === true` **or** `type === "fill"` (old forms). It carries `fillFrom` (the dropdown's field name) and `sourceProp` (a column name; empty means the item's label). Never required, read-only, text copied as is.
- **Trigger:** when the person **chooses** an item in the field named by `fillFrom` (and when it is cleared: the fill is set to empty). It is applied in the same step as the choice, in the **same row** for a grid. There is **no server call**: the client copies from the chosen item's row: `raw[sourceProp]` where `raw` is the `rows[i]` object of the `form.options` answer (selection) or `optionData[value]` (a list), falling back to `raw.value`/`raw.name` when `sourceProp` is empty (`:707`). The fill columns reach the app because the source's `columns` include them (query sources: `source.columns` or "Also bring"; lists: `optionData`).
- What is sent on save: the fill's value is **sent and saved** like any other field, even when hidden (`FORM_LOGIC_FOR_MOBILE.md` section 6).
- A fill whose `fillFrom` is not a field of the form is filled from the person's own details (`currentUser[fillFrom]`, `:486-488`).

**Fetch** (`fetch: {type:"query"|"api", ...}` on a text, email, url, mobile, number, date, time or single-choice list field; not inside a grid, not multi) (`form-studio/src/core/fetchFill.js`, `ui/useFetchFill.js`)
- **Trigger:** whenever a field named in `fetch.params` (or an API's parameters) changes. It waits (does not call) while any is empty, and if the field was filled by the fetch it empties it. A request is sent **250 ms** after the last change; a late answer for an older value is dropped.
- **Request:** `datasource.run {tstruct, scope, field, values: {<fields named in fetch.params>}, limit: 1}` (`SmartStructureModal.jsx:689`). Server: `fetch.type:"query"` reads one row, joined (`sd_config_values.erl:183`); `fetch.type:"api"` returns one record: `rows:[{value, label, record:{...}}]` and the **other** fields of the form whose id or caption matches a node of `record` are filled too (`FETCH_FROM_CONNECTUM.md`, "Get from an API"; `sample-forms/README.md:53`).
- **Rules:** nothing matched or an error: leave the field empty, quietly. A value the person typed is theirs: a later answer replaces only an empty value or one the fetch itself put there. A number field takes a number; a date takes `yyyy-mm-dd`; a drop-down takes it only when it is one of its options (any capitals, stored in the option's spelling).
- Server never overrules a typed value. `combine` (count, sum, avg, min, max, stddev, median) gives one answer over all the matching records (at most 10,000 read; `truncated` says so).

### 8. Caching and offline (what the server gives, what the web does)

- **Server keeps** answers: query 20 s per form version (every save of a record of that form starts a new version), data source 30 s (or its `cacheSec` if larger), API per `cacheSec`. `datasource.refresh` is a **published API operation** (an administrator's system), not something the app can call (`connectum_pubapi_test.mjs:260`).
- **`rev`** on `tstruct.get`: a fingerprint of the form's definition. It changes when a field, rule or **fixed** option changes, and **not** when a sourced list's current choices change (`sd_cmds_forms.erl:720-729`). Note: lists carried in `tstruct.get` (kinds b to d) are excluded from `rev`, so a new department does **not** change `rev`; ask `tstruct.get` again to see it.
- **Event `options_changed`** is about the **Options menu** (the forms and links in the Options section: `sd_cmds.erl:883`), not about the choices of a dropdown. Do not use it to refresh lists. `FORM_LOGIC_FOR_MOBILE.md` section 7 reads as if it did.
- The web does not cache form options at all (section 4).
- Suggested keying (from `FORM_LOGIC_FOR_MOBILE.md` section 7, a recommendation): `(form, field, parent values)` plus the form's `rev`; drop on sign-out, organisation change, `rev` change or a refused choice.

### 9. Planned or not built

Nothing in these docs says any of this is planned, in progress or changing soon. Facts about status:
- **Connectum data sources (find a field across forms, join forms)**: built, **switched off by default** on the server (`CONNECTUM_DATA_SOURCES=1` turns it on; `sd_util.erl:193-195`, `CONNECTUM_DATA_SOURCES_JOIN_SPEC.md` status line). Joins are limited to 3 sources in the first release, "more later" (decision D3, spec section 3.2).
- Old Axpert SQL is not converted (`FETCH_FROM_CONNECTUM.md`, "Limits worth knowing").
- Single-node caches: with several servers behind one Redis an answer can be up to 20 s old on another server (`FETCH_FROM_CONNECTUM.md`).
- The send picker for thousands of people with a custom Show or Save has not been measured (`PEOPLE_DROPDOWN_SHOW_SAVE.md`).
- Nothing planned about a first-load, prefetch or a `waiting` retry. NOT VERIFIED: any plan outside the repo.

### 10. Where to look

- Server: `connectum-backend/src/forms/sd_config_values.erl:161-200` (`form_options`), `core/sd_cmds_forms.erl:408-409` and `:731-742` (`form.options`, `options_reply`), `forms/sd_query.erl` (`form_rows`, `go`, `shape`), `integrations/sd_datasource.erl:331-419`, `integrations/sd_api.erl:1300-1340`, `forms/sd_config.erl:546-604` (`with_sources`), `core/sd_lane.erl` (limits).
- Web: `form-studio/src/core/selectionSource.js`, `form-studio/src/core/listChoices.js`, `form-studio/src/core/gridModel.js:49`, `chat-app/features/connectumChat/components/modals/SmartStructureModal.jsx:73-190` (SelectionField), `:294-320` (ListSelect), `:538-570` (grid row), `form-studio/src/ui/useFetchFill.js`.
- Tests with real shapes: `connectum-backend/test/connectum_form_cache_test.mjs`, `connectum_query_test.mjs` (incl. "A drop down inside the rows of a grid"), `connectum_dsfield_test.mjs`, `connectum_sample_forms_test.mjs`; sample forms `docs/sample-forms/sample_selection.json`, `sample_cascade.json`.



---

# Part 3


## Location and maps

**Field type key:** `location` (`connectum-backend/src/forms/sd_config_values.erl:698-716`).

**Value you send** (either form is accepted):
- an object `{"lat": 12.918567, "lng": 77.574457, "address": "1st Main Road, Bengaluru ..."}` (`address` optional)
- or the text `"12.918567,77.574457"` (split on one comma, no address).

**Value that is stored and returned** (`sd_place:clean/1`, `src/forms/sd_place.erl:11-23`): always an object `{"lat": <number>, "lng": <number>}` plus `"address"` only when non-empty.
- `lat` must be a JSON number from -90 to 90, `lng` from -180 to 180. Numbers as text inside an object are refused. Only the bare `"lat,lng"` string form is parsed from text.
- `address` must be text or null. Anything else is refused: "The address of a location must be text." Control characters become spaces, whitespace is squeezed and trimmed, and it is cut at **300 characters** (`sd_place.erl:7`). An empty address is dropped.
- Wrong shape error: "Enter coordinates as {lat,lng}." (object or other type) or "Enter coordinates as lat,lng." (bad text).

**No accuracy or geofence rule exists.** The server checks only that the point is on the earth. There is no accuracy field, no radius, no "must be within X metres of Y", and no check that the address matches the coordinates. NOT VERIFIED in the form builder UI beyond a grep of backend and `form-studio/src`; no such property was found.

**Config properties a location field reads:** the generic ones only: `required`, `requiredWhen`, `hidden`, `readOnly`, `default`, `defaultNow`, `condition`, `section`. `defaultNow` is allowed for `date`, `time` and `location` (`NOW_TYPES`, `sd_config_values.erl:24`); the doc says it opens on "here" (`docs/FORM_FIELD_TYPES.md:40`). `defaultNow` is done by the **client** (it needs the device GPS); the server just validates whatever is sent. `min`/`max`/`rule`/`calc` do not apply (calc is not allowed on location, `FIELD_RULES.md`; rule values for a location are left out).
- A `readOnly` location with no fixed default keeps the value the form put there (the place), per `FORM_FIELD_TYPES.md:38`.
- Location fields cannot be imported from a sheet (`sd_dataimport.erl:108`) and cannot be made unique (`UNIQUE_AND_SCOPE.md`).
- A location field may sit in a grid section, one place per row.

**How the web picks it today** (two ways, same stored value):
1. **Device GPS button** ("Capture my location"): `navigator.geolocation.getCurrentPosition(..., {timeout: 10000})` in `chat-app/features/connectumChat/components/modals/LocationField.jsx:29-44`. The studio version `form-studio/src/ui/useDevicePosition.js:18-21` uses `{timeout: 15000, maximumAge: 60000}`. No `enableHighAccuracy`. The position is saved first, then the address is looked up and added.
2. **Pick on map** (`form-studio/src/ui/MapPicker.jsx`): a Leaflet map, search box, and a "locate me" button; the user moves the map/pin and confirms, giving `{lat, lng, address}`.

**Map library, tiles and geocoder in use TODAY (all in the browser, none on the server):**
- Leaflet 1.9.4, self-hosted from `/vendor/` (`docs/EXTERNAL_DEPENDENCIES.md:18`).
- Tiles: OpenStreetMap, `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, maxZoom 19, no API key (`MapPicker.jsx:20,284`).
- Address lookup and search: OpenStreetMap **Nominatim**, called straight from the browser: `/reverse?format=jsonv2&zoom=18` and `/search?format=jsonv2&limit=5` (`MapPicker.jsx:21,316,346`; `form-studio/src/core/reverseGeocode.js:3-9`). The stored `address` is Nominatim's `display_name`. Lookup is best effort: on failure the point is saved without an address.
- No Google Maps, no key, no server-side geocoder. `sd_place.erl` only validates, cleans and formats the stored value (and turns it into address text, or `"lat, lng"` with 6 decimals, when a record is sent to an external system: a Put API, the company database, Axpert, `sd_place:external_values/2`, `sd_place.erl:54-70`). `sd_geo.erl` is **unrelated**: it serves the country and city lists for sign-up, branches and so on from compiled-in data (`sd_geo.erl:1-5`), not map picking.

**Provider independence:** the stored value is only `{lat, lng, address?}` with no provider id, tile or place id. Mobile can use Google Maps (or any map/geocoder) to produce the same object with **no server change**. Notes: the `address` text will then be Google's wording rather than Nominatim's; the server treats it as opaque text (max 300 chars, cut silently). Neither side verifies it.

**CSP / network implications:** `docs/EXTERNAL_DEPENDENCIES.md:31-32` lists `nominatim.openstreetmap.org` (connect) and `tile.openstreetmap.org` (img-src) as the only map hosts; a private cloud must point the map at its own tile server or turn it off (`:41`). The CSP doc itself (`docs/CSP.md:59`) says `img-src`/`connect-src` are still any `https:` today, to be narrowed to that list. This only matters for the web app; a native mobile app is not subject to the web CSP. Related: `deploy/vm/nginx-security-headers.conf:2-5` sets `Permissions-Policy: geolocation=(self)` (web GPS needs it). Caveat: `deploy/vm/nginx-connectum.conf:123-147` still has `geolocation=()` in several blocks. NOT VERIFIED which of the two is live on a given server.

**Other places a location value goes:** when a record leaves Connectum (Put API, company DB, Axpert), the location is turned into its address text (or `"lat, lng"`), not the object (`sd_place.erl:54-70`). The Put-API preview sample is an address string (`sd_apipreview.erl:155`).

---

## Grids and calculations

**How a grid is defined** (`docs/GRID_SECTIONS.md`; sample `docs/sample-forms/sample_grid.json`): the form has `sections: [{name:"items", caption:"Items", grid:true}, ...]`, and each column is an ordinary field whose `section` is that section's name. A grid section is a **repeating section** (each repeat = one row, shown in the web as a panel).

**Row limits:**
- **Maximum 200 rows** per grid section (`?GRID_ROWS_MAX 200`, `sd_config_values.erl:29`; error on the section name: "Add at most 200 rows.", `:397`). Counted **after** empty rows are dropped.
- **No minimum and no maximum configurable.** `minRows`/`maxRows` are no longer used and are read as absent (`GRID_SECTIONS.md:7`). A form can be saved with zero rows. A required column is only required inside a row that has something in it. NOT VERIFIED: that `minRows`/`maxRows` keys are ignored by the server (only the doc says it; no `minRows` in `sd_config_values.erl`).
- Number of grid sections per form: NOT VERIFIED.

**Wire shape of the values** (the grid section's name is the key; value is an ordered list of row objects keyed by field name):
```json
{ "customer": "Acme",
  "items": [ { "item": "Bolt", "qty": 4, "rate": 2.5 },
             { "item": "Nut",  "qty": 9, "rate": 1 } ] }
```
- Rows keep their order. A row that has nothing in it is left out of what is saved. Send blank rows as `{}` if you want row numbers in errors to match what the person sees (the web does this; errors are numbered by position in the array **sent**, from 0, `sd_config_values.erl:394`).
- Each row must be a JSON object; the list must be all objects, otherwise `items: "The rows must be a list of rows."` (`:393`).
- A hidden grid (its section `condition` not met) keeps no rows (`:388`).
- The server returns the rows **cleaned** (types normalised per cell, empty rows removed).

**Row-level validation:** each cell is checked exactly like an ordinary field (type, required, requiredWhen, min/max, options, files, data-source choice, unique is NOT allowed inside a grid). A cell sees its own row's values on top of the form's values for conditions and requiredWhen (`:411-412`). Errors come back as `"items.1.qty": "This field is required."` (`section.<row from 0>.<field>`) and `"items": "Add at most 200 rows."` for the count.
- **Totals / cross-row rules are not a server concept**: there is no min/max total, no per-grid rule. A total is just a normal calc field outside the grid that reads a column.
- **Add and remove rules:** purely client side (the web has Repeat, Remove, View buttons). The server only sees the final list, so mobile can add, remove and reorder rows freely subject to the 200 limit.
- **Files in a grid row:** allowed; each row holds its own file ids; only the uploader can attach; the error key is `items.1.receipt` (`GRID_SECTIONS.md:25`).
- Auto Generate fields in a row: the server keeps a client-sent number as a "claim" and decides whether it is true (`sd_config_values.erl:390,424`). Do not invent one on a new record. NOT VERIFIED beyond that comment.

**Calculations: who calculates what.**
- Field definitions carry `calc: {expr, editable?}` (value worked out) and `rule: {expr, message?}` (validation), both in the Axpert expression language (`docs/FIELD_RULES.md`).
- **Device (web and mobile) engine, live as the person types:** the same published JS files (`/form-logic/...`, bundle `form-logic.bundle.js`) run in the browser and in the mobile app's embedded engine (`FORM_LOGIC_FOR_MOBILE.md`). Mobile must call `ConnectumFormLogic.applyFormCalcs(fields, grids, values, idOf)`, `fieldRuleError(...)` and so on, and recompute after every change, also when a record is opened for edit.
- **Inside a grid:** a calc field in a grid column is worked out in **every row** from that row's cells and from fields outside any grid (`qty*rate`). A cell does not see other rows or other grids. Row functions (`Total`, `GetRowCount`) inside a cell see one row only. A calc **outside** the grid can read a whole column (`Total(lineTotal)`, `Total("lineTotal")`), and must be recomputed whenever rows are added, changed or removed. Order and circles: dependents are worked out after what they read; circular references settle after a few passes. An empty number or date input holds the calc back (stays empty); empty text/drop-down inputs do not.
- **Calc field kinds:** text, whole number, number, date, single-choice list. Not email, mobile, location, file, payment, Auto Fill, Auto Generate, multiple choice. `calc.editable: true` means the calc is only the starting value; it is not available inside a grid.
- **Server side:** see below.

**Contradiction in the docs, resolved against the code.**
- `docs/FORM_LOGIC_FOR_MOBILE.md:132` (section 6) says "The server never runs the expression language ... a record sent straight to the API with a short phone is saved". `docs/FORM_FIELD_TYPES.md:3` and `:55` and the `about` line of `docs/sample-forms/cases.json` say the same. This is **stale**.
- `docs/FORM_LOGIC_ON_THE_SERVER.md` and `FIELD_RULES.md` say the server now recomputes **read-only calcs** and enforces **rules** on every save. The code confirms this: `check_values_l` calls `sd_formlogic:check(User, Def, Clean)` after every other check passes (`sd_config_values.erl:62-69`), which calls a local Node service (`tools/formlogic/server.mjs`, `127.0.0.1:9104`) running the same bundle (`sd_formlogic.erl:11-17,37-48`).
- What the server does on save: read-only calc fields get the value the server worked out, whatever the client sent; an editable calc keeps the client's value unless empty; a rule that is false refuses the record (`invalid_values`, `details.fields = {field: message}`); fields that are not shown and empty values are not judged.
- **Caveats the mobile team must know:** (1) only if the form-logic service is installed and answering; if it is away or too slow the record is saved **as the client sent it** (one warning in the log, service left alone for 30 s, `CONNECTUM_FORMLOGIC_AWAY_MS`); (2) a form with no calc and no rule makes no request; (3) **calcs and rules inside grid rows are NOT recomputed or enforced by the server** (`sd_formlogic.erl:11,138-139` uses only fields not in grid sections), so grid-row calcs are trusted from the device; (4) a rule that needs a `login_*` detail not supplied is skipped; (5) `CONNECTUM_FORMLOGIC_ENFORCE=0` turns save checking off. Whether the service is installed on the production VM: NOT VERIFIED.
- Calculated values come back from `form.evaluate` as text (`"8"`), saved numbers for number fields (`FORM_LOGIC_ON_THE_SERVER.md`, doc claim; the `"8"` text is NOT VERIFIED by running it).

**`form.evaluate` action** (`core/sd_cmds_forms.erl:495-503`, listed at `core/sd_cmds.erl:192`): request `{ "tstruct": "order", "values": { "age": 30, "qty": 4, "price": 2 } }`; reply `data: {"values": {"grp":"Adult","total":"8"}, "errors": {"phone":"Ten digits please"}, "skipped": []}`. Nothing is saved. Errors: `unavailable` when the service is away, `not_found` for an unknown form, `invalid` for missing `tstruct` or non-object `values`. Any signed-in person who may open the form can call it. It evaluates top-level fields only (same limit as the save check). Use it for a thin client; the mobile team's embedded engine is the primary route.

**Transport note (important for grids):** form actions are not HTTP endpoints. They are WebSocket commands `/sd <action> <json>` that carry a `reqId` (`core/sd_cmds.erl:80-98`, `http/chat_web.erl:1100`). The only per-frame limit is `MAX_WS_FRAME_LEN = 262144` bytes (256 KiB, `chat.hrl:7`, enforced in `chat_web_frame.erl:46`). A grid of 200 rows with many columns plus text can approach this. The general `/api/sd/*` HTTP POST body limit is 64 KiB (`sd_http.erl:31,675-690`) but applies to sign-in and similar calls, not to `tstruct.submit` over WS. Published-API calls have a 1 MB body (`sd_http.erl:383`).

---

## Validation and submission

**What the server validates on `tstruct.submit`, `tstruct.user.submit` and `submissions.update`** (same path, `check_values_l`, `sd_config_values.erl:44-78`):
- **required:** `"This field is required."` for a field that is shown and empty. `requiredWhen` (same shape as `condition`) makes it required only while that holds (`:372-375`). A hidden field (its condition or its section's not met) is not required and its value is dropped.
- **conditions:** `condition` / `requiredWhen` use `{field, op, value}` with ops `eq ne gt lt gte lte in between notempty`, `{all:[..]}`/`{any:[..]}`, `match`/`also` for several rules, `valueField` to compare two fields. Evaluate with the shared `evalCondition`; do not port (`FORM_LOGIC_FOR_MOBILE.md` section 3b).
- **number limits:** `min` / `max` for `number`, `wholenumber`: "Must be at least N." / "Must be at most N." (`:840-848`). Dates: `min`/`max` as `yyyy-mm-dd`: "Must be on or after ..." / "Must be on or before ..." (`:795-802`). Time `min`/`max`: per `FORM_FIELD_TYPES.md:39`, NOT VERIFIED in code. Number-only size options exist: `length` (total digits) and `decimals` (digits after the point): "At most N digits." / "At most N decimal places." / "Enter a whole number." (`:808-825`).
- **text length:** fixed cap of **5000 characters** for `text` (and `barcode`) with an extra 20000-byte guard: "Too long (max 5000 characters)." (`:607-608,621`). `selection` text is 500 characters ("Too long."), up to 50 items when `multi`.
- **No `minLength`, `maxLength`, `pattern` or `regex` property exists** on a field: grep of `connectum-backend/src/forms/*.erl` finds none (only unrelated regexes). The only per-field text-format validation is through the optional `rule` (an Axpert expression, for example `Length(phone)=10` or `CheckEmail(x)`), and the fixed type checks (`email`, `url`, `mobile`, `date`, `time`). So a regex or length rule on mobile must be a `rule`, run by the shared engine, and it is enforced on the server too when the form-logic service is up.
- **Cross-field rules and date ranges:** only via `rule` expressions or `condition` with `valueField` (compare with another field). A date range "end not before start" needs `NetworkDays(start,end,0)>=0` (`DaysElapsed` is always non-negative, `Val` compares only the day number; `FIELD_RULES.md:33-40`). Sample: `docs/sample-forms/sample_rule.json`. Date format inside the engine is `dd/mm/yyyy`; send and store `yyyy-mm-dd`.
- **Types and options:** per `docs/FORM_FIELD_TYPES.md` table (verified against `check_type` for location, number, toggle; other rows NOT re-verified line by line). A toggle is stored as `Yes` / `No`. A `list` must be one of its options; a `selection` is matched against the source for a query source.
- **Files:** a file field takes the id returned by `POST /api/sd/files?name=...` (reply `file.id`); at most 1 file (10 when `multi`); the file must exist and have been uploaded by the same person (admins excepted): "You can attach only files you uploaded yourself." (`:83-94`).

**Unique / key.** Two separate features, both real:
1. **`unique: true` on a field** ("No duplicates", `docs/UNIQUE_AND_SCOPE.md`, `sd_unique.erl`): same value cannot appear in two records of the structure. Kinds allowed: text, numbers, date, time, email, url, mobile, list, selection. Not toggle, file, payment, location, barcode, Auto Generate, or inside a grid. Comparison ignores case and surrounding/inner spaces; empty is never a clash; atomic claim so concurrent saves resolve to one winner. Message: "Already used: another record has this value." or the field's own `uniqueMessage` (max 200 chars, cleaned).
2. **`keyField` on the structure** (`sd_config.erl:826-935`): names one field as the record's key; value required (`"This is the record's key, so it can't be empty."`) unless the field is an Auto Generate; duplicate gives the same unique message; key compared lower-cased and trimmed (`norm_key`, `:813-815`). It can only be set when existing records are all different (`:927`). The old name `keyField` in the question is correct; there is no `key` property.
Both come back in the normal field-errors map.

**Error response shape** (`http/sd_http.erl:590-606`, the WS reply wraps the same envelope with `type:"sd"`, `action`, `reqId`):
```json
{ "ok": false,
  "error": { "code": "invalid_values",
             "message": "Some fields need attention.",
             "details": { "fields": { "qty": "Must be at least 1.", "items.1.item": "This field is required." } } } }
```
- Success: `{"ok": true, "data": {...}}`.
- `invalid_values` is returned for every field-level problem (`sd_config.erl:289-293,345`); it holds **all** the failing fields at once, not just the first. Exception: if any basic field fails, the formlogic check does not run (rules are judged only after every other check passed, `sd_config_values.erl:61-69`), and in a grid row with cell errors the row's data-source choices are checked later (`:420-422`). So fix-and-resubmit can reveal further errors.
- Other codes seen on submit/update: `bad_request` ("values must be an object."), `invalid` ("ref must be text, at most 200 characters.", "meta must be a JSON object.", bad `cid`), `not_found` ("No such structure."), `forbidden` ("That form isn't available to you."; "You can only edit your own submission."), `submission_locked` ("It is waiting for approval or already approved, so it can no longer be changed.", HTTP-equivalent 409), `in_progress` (cid still running), `unavailable`, `rate_limited` (also `"Too many commands -- slow down and retry."` on the WS limiter), `unauthenticated`, `session_expired`, `internal`. `approval_required` / `not_connected` only for the Axpert `saveTo` option.
- `error.retryAfter` (whole seconds) sits next to `code` and `message`, not in `details` (`sd_http.erl:603-611`).

**Submit.** Action `tstruct.submit` for an admin-managed structure; `tstruct.user.submit` for a user-created structure (`core/sd_cmds_forms.erl:118,268`).
Request (WS line): `/sd tstruct.submit {"reqId":"r1","cid":"3f2a...","name":"order","values":{"customer":"Acme","items":[{"item":"Bolt","qty":4,"rate":2.5}]},"ref":"PO-17","meta":{"src":"mobile"}}`
- `name`: the structure's id (required). `values`: object (required, else `bad_request`). Optional: `ref` (text, at most 200 chars, indexed record-level reference), `meta` (JSON object), `chat` (post the form into a chat), `saveTo` (`db` / `axpert` / `both`) plus `axpert {app, transid}`.
- Success reply: `data: { "submission": { "id": 123, "by": "...", "values": {...cleaned...}, "status"?: "pending", ... }, "recordStatus": "saved" | "pending" }`. `recordStatus` is `"pending"` when the form needs approval (the record is held until approved), else `"saved"` (`sd_cmds_forms.erl:649-651`). Other keys may appear (`message`, thread info). Full submission field list: NOT VERIFIED.
- Hidden / not-shown fields: values ignored. Auto Generate: do not send, the server makes it. A record's initial status is set by the server (`sd_actions:on_create`) whatever is sent.

**Update.** Action `submissions.update` (also `tstruct.user.update` exists for user structures, `sd_cmds.erl:198`; its exact args NOT VERIFIED): `/sd submissions.update {"reqId":"r2","cid":"...","id":123,"values":{...the FULL values...},"meta":{...}}`.
- `id` must be an integer, else `bad_request` "id (number) and changes are required." `values` replaces the whole values object; omitted `values` keeps the old ones. Send every field again, not a patch (the values are re-validated as a whole, `sd_config.erl:1476-1486`). Only values that **changed** are re-checked for some list rules, per `UNIQUE_AND_SCOPE.md`.
- Only the owner (or somebody with edit rights, `sd_dataaccess:can_edit`) may edit; a locked record (waiting for approval or approved) gives `submission_locked`.
- `externalId` cannot be changed.
- Reply: `data: { "submission": {...} }`.
- The published API has a different route (partial merge `sd_pubrecords.erl:391`), not covered here.

**Idempotency (`cid`).** Applies to `tstruct.submit`, `tstruct.user.submit`, `submissions.update`, `submission.resubmit`, `group.create` (`sd_cmds.erl:222`). Optional `cid`: 1 to 64 characters, letters, digits and `- _ . :` (`valid_cid`, `:237`); otherwise `invalid` "cid must be 1 to 64 characters: letters, digits, - _ . :". The first call runs; the **answer is remembered for 24 h** (`CONNECTUM_CID_TTL_SEC`, default 86400, clamped 60 s to 7 days, `:223`), keyed per person + action + cid. A repeat with the same cid returns the first answer with `duplicate: true` and saves nothing; the answer carries `cid`. If the first call is still running, the repeat gets `in_progress` ("Try again in a moment with the same cid."). The cid store being unavailable gives `unavailable`. Per the comment at `sd_cmds.erl:220-221` an error answer is not kept (so the retry may run again): the comment is cut in my read, NOT VERIFIED exactly. Use a new random cid per user action (for example one UUID per form screen) and reuse it only for retries of the same save.

**Draft vs submitted.** **No draft concept exists in the server.** A grep for `draft` in `sd_config.erl` and `sd_cmds_forms.erl` finds nothing; the only "draft" in the docs is the AI structure designer (`AI_AGENT_ROLES.md`). A saved record is either `saved` or, when the form has an approval flow, `pending`/approved/rejected (`sd_subflow.erl`). The only way to save an incomplete form is for the form's author to not mark fields required. So an offline "draft" must be kept on the device and sent as a normal submit (with a `cid`) when complete. The web app's closest thing is the local unsent form state; NOT VERIFIED whether the web persists drafts.

**Size and rate limits (verified values).**
| Limit | Value | Where |
|---|---|---|
| text field | 5000 characters (and 20000 bytes) | `sd_config_values.erl:607-608` |
| `selection` text / items | 500 chars each / 50 items | `FORM_FIELD_TYPES.md` (doc) |
| location address | 300 characters, cut silently | `sd_place.erl:7` |
| grid rows | 200 per grid section | `sd_config_values.erl:29` |
| files per field | 1, or 10 when `multi` | `sd_config_values.erl`/`FORM_FIELD_TYPES.md` (doc); `sd_actions.erl:22` MAX_FILES is for status files |
| file size | **10 MB** by default (`CONNECTUM_MAX_FILE_MB` overrides, `sd_files.erl:36-42`); web multi-upload refuses larger before sending | |
| uploads | **60 per hour per person** (`sd_http.erl:457`: `sd_db:rate(["files:", User], 60, 3600)`), error `rate_limited` "Too many uploads -- try again later." Also a per-person storage allowance (`sd_allowance`) | |
| WS command frame | 262144 bytes (256 KiB) | `chat.hrl:7`, `chat_web_frame.erl:46` |
| WS command rate | a per-connection limiter exists (`check_rate_limit`, `chat_web.erl:649-661`); the numbers are NOT VERIFIED | |
| `/api/sd/*` JSON POST body | 65536 bytes | `sd_http.erl:31` |
| upload HTTP body | `MAX_VIDEO_SIZE + 1 MB` = 26 MB for the chat uploader (`chat_web_upload.erl:11`); `/api/sd/files` uses `sd_files:max_bytes()` | |
| published API body | 1 MB (more with files, `CONNECTUM_PUBAPI_MAX_BODY_MB`) | `sd_http.erl:383` |
| `ref` | 200 characters | `sd_config.erl` do_submit |
| `cid` | 64 characters | `sd_cmds.erl:237` |
| rule expr / message | 500 / 200 characters | `FIELD_RULES.md` |
| `uniqueMessage` | 200 characters | `UNIQUE_AND_SCOPE.md` |
| conditions on one field | up to 10 rules | `FORM_FIELD_TYPES.md` |

**Offline / race notes for mobile:** validate with the shared engine before sending; always send a `cid`; send blank grid rows as `{}` only if you need positions to line up with the screen (they are dropped on save and the saved list is shorter); re-fetch `tstruct.get` and compare `rev` before filling a cached form (`FORM_LOGIC_FOR_MOBILE.md` section 7).



---

# Part 4


## A. Permissions and workflow (verified against code, 2 Dec 2026; paths relative to `connectum/`)

### A.1 Per-form permissions
There is no single "view/edit/create" triple per form. The real model:
- **Enter records** (create): `sd_config_user:may_enter/2` (`connectum-backend/src/forms/sd_config_user.erl:116`). False for system and history forms. Smart View exposes it as `canAdd` (`src/core/sd_cmds.erl:541`).
- **Read its data** / **See every record** / **Approve** / **Get told**: the other rows in Admin console > Permissions (docs/PERMISSIONS.md "Forms: one place for each form"). A form is visible if any of enter, read or see-every holds (PERMISSIONS.md "Seeing a form does not need Enter records").
- **Edit** is NOT a form permission. It is per record: the author, or someone a data-access (branch) rule lets edit (`sd_dataaccess:can_edit/2`, `src/forms/sd_dataaccess.erl:47`), and never while the record is locked (see A.3). Managers' read access (reporting line, team rule) is read only (PERMISSIONS.md "Who reads a record").
- **Build forms** = permission id `forms.manage`, label "Build forms" (`src/people/sd_perm.erl:39`; prefix map `admin.tstruct.` -> `forms.manage` at :52). The server refuses `tstruct.user.save/update/clone/delete` without it (`src/core/sd_cmds_forms.erl:246-249`). Web checks `permissions.includes("forms.manage")` (`chat-app/features/connectumChat/utils/adminTabs.js:19-20`; used in `TStructUserModal.jsx:40`, `navItems.js:16`). Mobile: read it from the user's `permissions` array.
- A person linked to a record reads it even with no permission on its form (`sd_recaccess`, `sd_subflow:can_view/2`); the form definition is handed over only with `tstruct.get {record:id}` (`def_for_record`, sd_cmds_forms.erl).

### A.2 Per-field permissions
**None exist** (no per-field "who may edit"). Field flags (`src/forms/sd_config_forms.erl:186-189, 301-305`; `src/forms/sd_config_values.erl:322-340`):
- `readOnly: true`: the person cannot change it. New record: the fixed `default` is saved whatever was sent (with no default it keeps what the form put there: today, now, location). Edit: the stored value is kept. A required read-only field needs a default (sd_config_forms.erl:331).
- `hidden: true`: left out of the screen. For an ordinary field its `default` is saved; anything sent is ignored; on edit the stored value is kept. If the value is made for the person (`autogenerate`, `fill`, `calc`, `fetch`) it is only hidden, still worked out and saved (`hides_value/1`, sd_config_values.erl:325).
- `statusWho` on the status field (commit b2b6569d, 2026-11-25, #997): per status, who may move a record INTO it: `{ "Done": {designations, categories, users, fields, initiator, assignor} }`. Nobody named = everyone who may update; an administrator always may; `record.actions` returns only the allowed `statuses`; the server refuses with `forbidden` "You cannot set this record to Done." (`src/forms/sd_actions.erl:78-135`; docs/RECORD_ACTIONS.md:21). This is about status values, not about editing fields.
- The status field itself cannot be changed through an edit: `invalid` "The status changes through Update status only." (`sd_actions:guard_edit/3`, sd_actions.erl:308-319, `?REFUSE_EDIT` :39).

### A.3 Edit rules by status, and `canEdit`
- `canEdit` exists verbatim, but ONLY on rows of `submissions.list` with `withDetails: true` (`src/core/sd_cmds_forms.erl:136`; also :355 for the fetch path). NOT on `records.mine` rows (docs/MOBILE_SMART_VIEW.md:23, 915-917), not on `record.actions`, not on `submission.get`. Meaning (`sd_config_orgrecords:may_edit/2`, `src/forms/sd_config_orgrecords.erl:223-228`): author OR data-access edit rule, AND not a system/history record, AND not locked, AND the form still exists. Web uses it in `chat-app/features/smartView/SmartView.jsx:379` (`recordOf(id)?.canEdit === true`). Administrators get `canEdit:false` on records they did not author (MOBILE_SMART_VIEW.md:564).
- Lock rule: `sd_subflow:locked/1` (`src/forms/sd_subflow.erl:1108`): locked iff `status` is `pending` or `approved`. **`rejected` (declined or returned) is NOT locked**: the author may edit (`submissions.update`) and `canEdit` is true. Re-entering the chain is `submission.resubmit {id, values?, meta?}`, only if the approver allowed it (`allowResubmit`); otherwise `not_resubmittable` (`sd_subflow.erl:1059-1085`). "Returned" = `status:"rejected"` plus `rejection.returned:true` (`sd_subflow.erl:1030-1039`; web label "Returned to you", `chat-app/features/connectumChat/utils/submissionState.js`).
- A record with a status workflow (ticket): a received record (holder, not author) is NOT editable; use `record.actions` `items[].enabled` (MOBILE_SMART_VIEW.md:916-917).
- Final statuses: `update_submission` does not refuse edits for a final status by itself; `record.send` / status updates refuse (`invalid`) on a final or approval-waiting record (RECORD_ACTIONS.md:52). Not tested by me.

### A.4 Stage-based per-field editability
**None in code.** `editableIn` appears only in docs/TSTRUCT_STATUS_AND_SCRIPTS.md (purchase-request example, ~l.204-207); a search of `connectum-backend/src`, `chat-app` and `form-studio` finds no use. Treat it as not implemented. The whole-record lock at `pending`/`approved` is the only stage rule.

### A.4b The user's terms
| Term | In code? | Real name |
|---|---|---|
| `canEdit` | yes, verbatim, on `submissions.list` rows (withDetails) | same |
| `hiddenFields` | NO (no match in erl/js/jsx/mjs) | per-field boolean `hidden: true`; Smart View UI "Show hidden fields"; the Send hidden fields `send_to`, `send_reason`, `send_remarks`, `send_files` |
| `keyField` | yes, verbatim: a structure setting naming one field as the unique key (`sd_config.erl:808-907`; returned by `sd_cmds.erl:531`, `null` when none) | same; `externalId` is the separate id for the published API |

### A.5 Forbidden writes: codes and text
`submissions.update` (`sd_config.erl:1458-1530`): `not_found` "No such submission."; `forbidden` "You can only edit your own submission."; `submission_locked` "It is waiting for approval or already approved, so it can no longer be changed."; `forbidden` for system records ("This record is kept up to date by Connectum. Change it in Org setup.", rule records, "The history cannot be changed."); `invalid` status text above; `invalid_values` "Some fields need attention." with `details.fields {field: message}` (rules, key and unique conflicts, slots); `bad_request` "id (number) and changes are required."; `invalid` when an external ID is sent (sd_cmds_forms.erl:148). Others: opening an unlinked record `forbidden` "I cannot view it." (PERMISSIONS.md:52); `record.*` actions `forbidden` / `stale` / `invalid` / `not_found` (RECORD_ACTIONS.md:52). Add by someone without Enter records, and `tstruct.user.save` without `forms.manage`: refused by the server, exact code and text NOT VERIFIED here.

### A.6 What mobile should check before showing Edit
1. The row came from `submissions.list` with `withDetails:true` and `canEdit === true` (do not infer from `status` alone; never offer Edit on `records.mine` rows).
2. Also hide Edit when `status` is pending or approved (`canEdit` already includes it).
3. For a status-workflow record, change data fields via `submissions.update` and the status via `record.actions` / Update status, offering only the `statuses` returned.
4. Still handle a refusal (`forbidden`, `submission_locked`, `invalid_values`) and show the server message. Apply `readOnly` / `hidden` from the definition (the server keeps the stored value anyway).
5. Show Build forms UI only if `permissions` contains `forms.manage`.

### A.7 Recent changes (git log, from 2026-10-01; permissions and record editing)
- 2026-11-25 b2b6569d #997 a status can say who may set it
- 2026-11-25 5d5f5533 #996 Build forms permission (`forms.manage`)
- 2026-11-24 ab81cd41 #982 associates and affiliates permissions; f46b42da #983 test
- 2026-11-24 24b4678f #955 compact Approve / Reject on cards
- 2026-11-20 46eb3c87, 4f6b38eb Smart View permission (#937, #938)
- 2026-11-19 1b94bfa9 #901 clearer edit-refusal on import; 313819f6 published API record update
- 2026-11-17 17a46861 #858, 41dea484 #860 Send options and Send hidden fields
- 2026-11-16 6dfeaedc #828 status and completion rules for mobile; d38ea884 #804 hidden fields kept out of Smart View
- 2026-11-14 6c9b00f5 #789 managers read direct reports' records (`hideFromManagers`)
- 2026-11-13 4a0b33cb #784 seeing a structure does not need Enter records
- 2026-10-27 401b3e4c access view and permission structures
- 2026-10-22 cc9279eb default values and read-only fields

### A.8 Planned items
NOT FOUND: a grep of docs/NEXT_STEPS.md, SPRINT.md and REQUIREMENTS_STATUS.md shows nothing planned for per-field permissions or stage-based editability.



## C. Doc vs code disagreements
1. `editableIn` (docs/TSTRUCT_STATUS_AND_SCRIPTS.md ~l.204-207): not in code; no stage-based field editability.
2. `hiddenFields`: the term does not exist; the real one is the per-field `hidden`.
3. The comment above `update_submission` (`sd_config.erl:1447-1456`, "only the author, no host override") is stale: data-access editors are allowed and locked records are refused.
4. docs/CONNECTUM_HANDOFF.md:136 says to disable Edit when the server answers `submission_locked`; `canEdit` (withDetails) tells beforehand.
5. `canEdit` is absent on `records.mine` and `submission.get`; any doc implying a general record `canEdit` is wrong.



---

# Part 5


## B. Sample form definitions

### B.1 Inventory (`docs/sample-forms/`)
All 18 JSON files (12 samples, `cases.json`, `index.json`, 4 in `needs-setup/`) parse as valid JSON. Shape: `{name, caption, sections?, fields:[{name, type, caption, ...}]}`; what the studio saves, loaded by `tools/sample-forms/load.mjs`, tested by `connectum-backend/test/connectum_sample_forms_test.mjs`. Customer data: none seen. `cases.json` uses obviously fake values (`9876543210`, `+919876543210`, `Asha.RAO@Example.COM`, `a@b.co`, "Asha Rao"); they look invented, though I cannot prove a name is not real.

| Requested case | Covered by an existing sample? |
|---|---|
| every field type | `sample_types.json` (text, email, url, mobile, mobileIntl, wholenumber, number, date, time, location, barcode, payment, autogenerate); list, selection, fill, toggle, file in other samples. `status` and `slot` not covered. |
| hidden field | partly: `sample_calc.json` `stamp` (hidden + calc). Missing: hidden with a fixed default, hidden autogenerate |
| auto-generated | `sample_types.json` `invoice`. Missing: suffix, start, resetEvery |
| dependent dropdown | `sample_cascade.json` (`dependsOn`) |
| dropdown in a grid | MISSING (`sample_grid.json` has no list) |
| location | only inside `sample_types.json` (`place`); no focused sample |
| conditional visibility | `sample_condition.json` (`condition` with `field/op/value` and `any:[...]`) |

Excerpts of existing ones:
```json
{"name":"stamp","type":"wholenumber","hidden":true,"calc":{"expr":"qty*1000+age"}}
{"name":"person","type":"list","source":"people","dependsOn":{"field":"department","prop":"department"}}
{"name":"carNumber","type":"text","required":true,"condition":{"field":"hasCar","op":"eq","value":"Yes"}}
{"name":"place","type":"location","caption":"Location"}
{"name":"invoice","type":"autogenerate","prefix":"INV-","digits":4}
```

### B.2 Gap samples (scratchpad, not the repo)
Modelled on the existing samples and on test `connectum_grid_sections_test.mjs:15` (a list with `options` and `section` in a grid), `connectum_hidden_field_test.mjs:21-55` (hidden with default, hidden autogenerate) and `sd_config_forms.erl:583-596` (autogenerate keys: prefix, suffix, digits 1-18, start, resetEvery never/year/month). All parse as JSON. They were NOT loaded into a running backend (none available), so server acceptance is NOT VERIFIED.

Files in `C:\Users\Gunn\AppData\Local\Temp\claude\62ae068467d6c25b\1252335a-7d30-4ab4-8652-70dfa6d8b894\scratchpad\`: `gap_grid_dropdown.json`, `gap_hidden.json`, `gap_location.json`, `gap_autogenerate.json`.

Dropdown in a grid (section `{"name":"items","caption":"Items","grid":true}`):
```json
{"name":"unit","type":"list","caption":"Unit","section":"items","options":["Piece","Box","Kg"],"required":true}
```

Hidden fields:
```json
{"name":"source","type":"text","hidden":true,"default":"mobile"}
{"name":"ref","type":"autogenerate","hidden":true,"prefix":"REF-","digits":4}
{"name":"locked","type":"text","readOnly":true,"default":"Standard"}
```

Location:
```json
{"name":"place","type":"location","caption":"Where are you","required":true}
{"name":"placeAuto","type":"location","caption":"Where the form was opened (read only)","readOnly":true}
```
(A read-only location keeps what the form put there, the place where the person is, per the comment in sd_config_values.erl; not run.)

Auto-generate:
```json
{"name":"yearly","type":"autogenerate","prefix":"INV/","suffix":"/26","digits":4,"start":100,"resetEvery":"year"}
```



### Added by this document: samples for the cases the repo lacked

These four were written for this document, modelled on the existing samples and tests. They parse as JSON but were **not loaded into a backend**, so server acceptance is **NOT VERIFIED**; load them with `tools/sample-forms/load.mjs` on a test organisation before relying on them. They contain no customer data.

#### Dropdown inside a grid

```json
{
  "name": "sample_grid_dropdown",
  "caption": "Sample: a drop down inside a grid",
  "sections": [
    { "name": "items", "caption": "Items", "grid": true },
    { "name": "summary", "caption": "Summary" }
  ],
  "fields": [
    { "name": "item", "type": "text", "caption": "Item", "section": "items", "required": true },
    { "name": "unit", "type": "list", "caption": "Unit", "section": "items", "options": ["Piece", "Box", "Kg"], "required": true },
    { "name": "qty", "type": "wholenumber", "caption": "Quantity", "section": "items", "required": true, "min": 1 },
    { "name": "customer", "type": "text", "caption": "Customer", "section": "summary", "required": true }
  ]
}
```

#### Hidden fields

```json
{
  "name": "sample_hidden",
  "caption": "Sample: hidden fields (kept off the screen, still saved)",
  "fields": [
    { "name": "title", "type": "text", "caption": "Title", "required": true },
    { "name": "source", "type": "text", "caption": "Source (hidden, fixed value)", "hidden": true, "default": "mobile" },
    { "name": "internalNote", "type": "text", "caption": "Internal note (hidden, no value)", "hidden": true },
    { "name": "ref", "type": "autogenerate", "caption": "Reference (hidden, made by the server)", "hidden": true, "prefix": "REF-", "digits": 4 },
    { "name": "locked", "type": "text", "caption": "Fixed text (read only, shown)", "readOnly": true, "default": "Standard" }
  ]
}
```

#### Location fields

```json
{
  "name": "sample_location",
  "caption": "Sample: location fields",
  "fields": [
    { "name": "site", "type": "text", "caption": "Site name", "required": true },
    { "name": "place", "type": "location", "caption": "Where are you", "required": true },
    { "name": "placeAuto", "type": "location", "caption": "Where the form was opened (read only)", "readOnly": true }
  ]
}
```

#### Auto-generated numbers

```json
{
  "name": "sample_autogenerate",
  "caption": "Sample: numbers made by the server",
  "fields": [
    { "name": "title", "type": "text", "caption": "Title", "required": true },
    { "name": "plain", "type": "autogenerate", "caption": "Plain counter", "prefix": "T-", "digits": 3 },
    { "name": "yearly", "type": "autogenerate", "caption": "Yearly counter", "prefix": "INV/", "suffix": "/26", "digits": 4, "start": 100, "resetEvery": "year" }
  ]
}
```

Existing samples covering the other requested cases (all in `docs/sample-forms/`): every basic type `sample_types.json`; dependent dropdown `sample_cascade.json`; conditional visibility `sample_condition.json`; grid with totals `sample_grid.json`; hidden + calc `sample_calc.json`; selection from another form `sample_selection.json`; file `sample_file.json`. `cases.json` holds the expected results for each.
