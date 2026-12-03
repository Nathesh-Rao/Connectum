# How the app receives and builds a form

What the app does today, read from its code. The server contract is `docs/Connectum_Forms_and_Fields_for_Mobile.md` and `mobile-handoff/forms.md`; this file does not replace them.

## Samples

| File | What it is |
|---|---|
| [form-samples/all_field_types.json](form-samples/all_field_types.json) | **Made up.** A `tstruct.get` reply with every field type and variant |
| [form-samples/all_field_types.values.json](form-samples/all_field_types.values.json) | The matching submit: action and arguments with a `values` map |
| [form-samples/punch_in.json](form-samples/punch_in.json) | **Actual form definition**, taken from the web repository's test fixture `connectum/tests/frontend/fixtures/punch_in.json` (`origin/dev`). Owner and designations replaced; the source is named in its `_source` block |
| [form-samples/punch_in_RECONSTRUCTED.json](form-samples/punch_in_RECONSTRUCTED.json) | **RECONSTRUCTED, not actual data.** The Punch In form as the app shows it (Employee Code, Employee Name, Doc ID, Punch Date, Punch In Time, Note, Location, the one-per-day key field). Names, settings and expressions are guesses |

The actual fixture is an older shape of Punch In: it has no Doc ID, Note or key field. To replace the reconstruction with real data, use the export screen below.

`test/forms/form_samples_test.dart` parses them with the app's own parser and builds the form, so they stay valid.

## Pipeline

### 1. The WebSocket calls

Every call is one text frame `/sd <action> <json>` with a `reqId`; the answer is `{"type":"sd","action":...,"reqId":...,"ok":true,"data":{...}}` or `ok:false` with `error {code, message, details}` (`SocketService.sdCall`, which returns `data`).

| Action | Sent | `data` the app reads |
|---|---|---|
| `tstruct.get` (admin form), `tstruct.user.get` (a person's form) | `{name}` | `tstruct` (the definition), `rev` |
| `tstruct.user.open` (`#tstruct-add`) | `{name, mode:"add"}` | `tstruct`, `scope`, `rev` |
| `form.options` | `{tstruct, scope:"user"\|"admin", field, values, limit, offset?, search?, ifNoneMatch?}` | `options`, `rows`, `columns`, `truncated`, `waiting`, `etag`, `cacheSec`, `notModified` |
| `form.inherit` | `{tstruct, scope, values}` | `values`, `locked` |
| `avail.slots` | `{user, days:14}` | `days[{date, slots[{time, free}]}]` |
| `submissions.list` | `{offset, withDetails:true}` | `submissions[{id, tstruct, scope, by, ts, values, labels, status, canEdit, approval, rejection, editedTs}]`, `structures{name:{caption, fields, hiddenFields?, creatorCanEdit?, creatorCanDelete?, owner?}}`, `hasMore` |

When a scope is not known, `tstruct.user.get` is tried first, then `tstruct.get`.

### 2. Parsing and storage

| Step | Code | Class |
|---|---|---|
| Definition | `lib/data/models/form_definition.dart` | `FormDefinition`, `FormFieldDef` (keeps the server's map in `raw`), `FormSectionDef` |
| Fetch and cache | `lib/data/repositories/submission_repository.dart` (`definition`, `openStructure`) | table `form_definitions` (`definition_json` is the `tstruct` object as sent, plus `rev`, `fetched_ts`, per organisation and user) |
| Captions-only copy | `FormDefinition.captionsJson` | from the `structures` map of `submissions.list`; marked `captionsOnly`, never replaces a full one |
| Choices | `lib/data/models/form_option.dart` (`FieldRows.fromReply`, `FormChoice`), `form_options_repository.dart`, `options_loader.dart` | table `form_choice_cache` |
| A saved record | `lib/data/models/form_submission.dart` | `FormSubmission`, table `form_submissions` |
| A value as read | `lib/data/models/form_entry.dart` | `FormEntry` |

Parsing never throws: a field without a `name`, or a section without one, is left out. A type the app does not know is shown read only and goes back as it was saved.

### 3. The controller (`lib/features/forms/form_controller.dart`)

1. **Load**: the definition (`openedAt` age for a new record), the date format, the person's details for the logic, kept answers.
2. **Build**: one `FieldInput` per field outside grids, a `GridInput` with `RowInput`s per grid section. Starting values come from `FormRules.startingValue` (new) or `FormRules.fromSaved` (edit).
3. **Visibility**: never `hidden` or `statusLocked`; then the field's `condition` and its section's, answered by the form-logic bundle (`evalConditions`). `requiredWhen` is judged against the fields whose conditions hold. A condition not answered yet counts as met.
4. **Calculations**: `applyFormCalcs` fills `calc` fields; a typed value of an editable calc wins.
5. **Options**: a `list` is ready from the definition (`options`). A `selection`, or a people list with `peopleQuery.params`, asks `form.options` once every required parent is filled; a changed parent asks again after a short delay. `fill` copies a column of the chosen row; `fetch` asks with `limit:1`; `inherit` asks `form.inherit`.
6. **Submit**: calculations, then checks (`FormRules.check`, `rule` through the logic), then `buildValues`, then `SubmissionRepository.send` -> `FormSubmitter`. Online only; the form closes on the server's yes.

### 4. Which widget draws a field (`lib/features/forms/widgets/`)

| Type | Widget |
|---|---|
| any | `FormFieldRow` (label, control, error); `FormFieldShell` is the box, `FormIconTile` its tile, icons from `form_field_icons.dart` |
| `text`, `email`, `url`, `mobile`, `wholenumber`, `number` | `AppTextField` with the tile |
| `barcode` | the same, with a scan button |
| `date`, `time` | box opening the system pickers |
| `toggle` | box with a switch |
| `list`, `selection` | box with `FormChoiceMenu` (chips when `multi`, dots when the choices rank); a `selection` with no `source` object is typed |
| `autogenerate`, `fill` | dashed box |
| `location` | `FormLocationField` -> `LocationCard`, `LocationPickerSheet` |
| `file` | `FormFileField` |
| `payment` | `FormPaymentField` |
| `slot` | `FormSlotField` |
| grid section | `FormGridEditor` (a card per row, Add row) |
| unknown, or locked | read-only box with a lock |

Icons are not stored in a definition. The order of the rules is written at the top of `FormFieldIcons`.

### 5. The submit

| Save | Action | Arguments |
|---|---|---|
| new record, admin form | `tstruct.submit` | `{name, values, cid, chat?}` |
| new record, person's form | `tstruct.user.submit` | the same |
| edit | `submissions.update` | `{id, values, cid}` |
| resubmit a returned record | `submission.resubmit` | `{id, values, cid}` |

`chat` only for a form opened from a shared thread (`group:<name>`). A refusal `invalid_values` carries `details.fields {name | section | section.row.field: message}`.

**What is in `values`**: shown fields, and hidden `calc` / `fetch` / fill / `autogenerate`-like fields whose conditions hold. Never an `autogenerate` value, an empty value, a hidden ordinary field or a field its conditions hide. A grid is `section: [row, ...]`, every row in place, an untouched row as `{}`.

| Type | Held in the editor | Sent |
|---|---|---|
| `text`, `email`, `url`, `mobile`, `barcode`, `slot`, `fill` | text | trimmed text (`slot`: `yyyy-mm-dd HH:MM`; mobile as typed) |
| `wholenumber` | text | integer |
| `number` | text | number |
| `date` | `yyyy-mm-dd` (shown by the form's date format) | the same |
| `time` | `HH:MM` | the same |
| `toggle` | `Yes` / `No` | `Yes` / `No` |
| `list`, `selection` | text, or a list of texts | the value(s), never the label |
| `file` | list of file ids | one id, or a list with `multi` |
| `payment` | `{amount, method, status}` as text | `{amount: number, method?, status: "paid"\|"pending"}` |
| `location` | `{lat, lng, address?}` or `"lat, lng"` | `{lat, lng, address?}` |
| `autogenerate` | the saved number | never |

## Definition keys

"App" says whether the phone reads the key. "Server" keys act only on save or elsewhere.

### Form

| Key | Type | Default | App | Meaning |
|---|---|---|---|---|
| `name` | text | required | yes | id of the form |
| `caption` | text | `name` | yes | title |
| `description` | text | empty | no | |
| `fields` | list | `[]` | yes | |
| `sections` | list | `[]` | yes | |
| `dateFormat` | `dd/mm/yyyy` \| `mm/dd/yyyy` | `dd/mm/yyyy` | yes | how dates are shown and read by the logic |
| `hiddenFields` | list of names | none | yes | treated like `hidden` on each (the contract names only the per-field flag) |
| `keyField` | field name | none | records lists | no two records share its value; the server enforces it |
| `owner` | username | none | yes | owner may always delete |
| `creatorCanEdit`, `creatorCanDelete` | bool | `true` | yes | `false` removes the author's Edit / Delete |
| `saveToDb`, `allowForward`, approval, notify, `readableBy`, `fetchRules` and similar | | | no | server |
| `rev` (beside `tstruct`) | text | empty | yes | fingerprint of the definition; a new one drops kept choice lists |

### Section

| Key | Type | Default | App | Meaning |
|---|---|---|---|---|
| `name` | text | required | yes | fields point at it |
| `caption` | text | `name` | yes | heading |
| `grid` | bool | `false` | yes | rows the person adds (at most 200) |
| `condition` | condition | `null` | yes | hides the whole section |

### Field, every type

| Key | Type | Default | App | Meaning |
|---|---|---|---|---|
| `name` | text | required | yes | key in `values` |
| `type` | `text`, `date`, `time`, `wholenumber`, `number`, `email`, `url`, `mobile`, `location`, `list`, `selection`, `fill`, `barcode`, `autogenerate`, `slot`, `payment`, `file`, `toggle` | | yes | |
| `caption` | text | `name` | yes | label |
| `section` | name | `null` | yes | |
| `required` | bool | `false` | yes | ignored on a fill; never on `autogenerate` or `toggle` checks |
| `requiredWhen` | condition | none | yes | required only while it holds |
| `hidden` | bool | `false` | yes | not drawn; still sent when the value is made for the person |
| `readOnly` | bool | `false` | yes | locked look |
| `statusLocked` | bool | `false` | yes | not drawn on the entry form |
| `condition` | `{field, op, value}`, `{all:[]}`, `{any:[]}`, or with `match`, `also`, `valueField` | `null` | yes | show only while it holds (`eq, ne, gt, lt, gte, lte, in, between, notempty`) |
| `default` | value | none | yes | starting value (text, email, url, mobile, numbers, date, time, single list, toggle) |
| `defaultNow` | bool | `true` for date, time, location | yes | start on today, now or here |
| `calc` | `{expr, editable?}` | none | yes | worked out; read only unless `editable` (always in a grid) |
| `rule` | `{expr, message}` | none | yes | checked on submit |
| `fetch` | `{type:"query"\|"api", form, valueField, params, where, sort, limit}` | none | `type`, `params` | the value is asked from other records (`form.options`) |
| `inherit` | `{from, field, lock?}` | none | yes | starts from the record chosen in `from`; `lock` names a Yes/No field that unlocks it |
| `unique`, `uniqueMessage` | bool, text | `false` | no | server refuses duplicates |
| `autoFill` | bool | `false` | yes | a fill that keeps its own kind |
| `fillFrom` | field name | none | yes | the drop down a fill copies from |
| `sourceProp` | column | empty = value or name or label | yes | the column copied |
| `axpertField`, `noAutoFill`, `registers` | | | no | server or form builder |

### By type

| Key | Types | Type | Default | App | Meaning |
|---|---|---|---|---|---|
| `length` | text, wholenumber, number | whole number | text 50000 | yes | characters; digits for numbers |
| `decimals` | number | 0..10 | none | yes | digits after the point |
| `min`, `max` | wholenumber, number | number | none | yes | |
| `min`, `max` | date, time | `yyyy-mm-dd`, `HH:MM` | none | yes | picker range and check |
| `multiline`, `rich` | text | bool | `false` | yes | either gives the tall box (3 lines or more) |
| `withCountryCode` | mobile | bool | `false` | yes | the `+` is required |
| `countryPicker`, `defaultCountry` | mobile | bool, text | none | no | web display hints |
| `options` | list | list of values | `[]` | yes | the choices; empty means the person is allowed none |
| `optionLabels` | list | `{value: text}` | value | yes | what is shown |
| `optionData` | list | `{value: {column: v}}` | none | yes | columns a fill copies |
| `optionProps` | list with `dependsOn` | `{value: text or list}` | none | yes | what `dependsOn` compares |
| `dependsOn` | list | `{field, prop}` | none | yes | offer only options whose property equals the parent's value |
| `multi` | list, selection, file | bool | `false` | yes | several values (file: at most 10) |
| `source` (text) | list | `branches`, `departments`, `designations`, `users`, `people`, `categories`, `affiliates`, `roles`, `isource:<name>` | none | yes | where the server took `options` from; also picks the icon |
| `source` (object) | selection | `{type:"query", form, valueField, labelField, columns, where, sort, limit, params}` or `{type:"datasource"\|"api", name, params, valueColumn, labelColumn}` | none | `type`, `params`, `valueColumn`, `labelColumn` | choices asked with `form.options` |
| `params` (in a source) | | `{p: {field, optional?} \| {value}}` | none | yes | parent fields; an empty required one means "Choose X first" |
| `where` | list (people), source, fetch | object | none | no | server filter |
| `peopleQuery` | list of people | `{params, where, columns}` | none | `params` | non-empty `params`: asked with `form.options` |
| `labelProp`, `saveProp` | list of people | text | name, username | no | server builds `options` and `optionLabels` from them |
| `api` | selection | URL | `null` | no | the web calls it; the phone does not |
| `allowTyping` | selection | bool | `false` | yes | a failed single list becomes a text box |
| `allowAll`, `prefill`, `myBranch`, `myDepartment`, `subject`, `involve`, `keepEarlier` | list | | | no | server or web |
| `status`, `finalOptions`, `statusWho` | list | bool, list, object | none | `status` (records) | a status; changed through record actions |
| `of` | slot | field name | required | yes | the field holding the person booked |
| `amount` | payment | number | none | yes | starting fee |
| `currency` | payment | text | empty | yes | shown before the amount |
| `methods` | payment | list | `Cash, Card, UPI` | yes | |
| `prefix`, `suffix` | autogenerate | text, 20 characters | empty | no | server makes the number |
| `digits`, `start` | autogenerate | whole numbers | 4, 1 | no | |
| `resetEvery` | autogenerate | `never`, `year`, `month` | `never` | no | |

## Capturing real definitions (debug and profile builds)

`/debug/form-json` (also in `/gallery` as `debug/form-json`; not in release builds) lists the full form definitions this phone holds, which are the `tstruct` objects as the server sent them, and copies or shares one as a `tstruct.get` reply. Open a form once while online and it appears.

The export is definitions only: no record values are read. Before it leaves the phone, keys that look like secrets are dropped, `owner` and user lists become `<user>`, organisation and people lists are replaced by `Option 1`, `Option 2`..., e-mail addresses become `<email>` and the query part of a web address is cut. Captions, fixed options, defaults and expressions are kept: read the JSON before you pass it on. Code: `lib/features/debug_form_json/`.
