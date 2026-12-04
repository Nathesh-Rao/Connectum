# Mobile contract: "Fill from a document" (OCR plugin)

For the mobile team. Everything here is taken from the web implementation and the backend source of Connectum (release v0.2.119 and the code it contains). Where something was **not** verified, it says so in section 11. Nothing is invented: when the source does not say, this document says "not specified".

Source files (repo `Axi-apps`):
- Matching, parsing, remembering: `connectum-plugins/ocr/frontend/documentMapper.js` (reproduced in full in Appendix A; port it line by line)
- Calls to the server: `connectum-plugins/ocr/frontend/documentReading.js`
- Screen: `connectum-plugins/ocr/frontend/FillFromDocument.jsx`
- Which fields may be filled: `chat-app/features/connectumChat/utils/formEngine.js` (`typableNamesOf`, `groupBySection`, `isFieldVisible`) and `SmartStructureModal.jsx` (`isRO`, `isFixedField`)
- Server: `connectum-plugins/ocr/backend/src/sd_plugin_ocr.erl`, `sd_ocr.erl`, `sd_ocr_maps.erl`; response/error shapes in `connectum-backend/src/http/sd_http.erl`

## 1. What the feature does
The person photographs or picks a document (an ID card, a form migrated from another application, a PDF). The server reads its text. The app matches the text to **this form's fields**, shows a review, the person corrects anything and applies. Nothing is written to the form before they apply. Whatever they choose is **remembered for that form and that kind of document** (shared by the whole organisation), so the next document of that kind is filled by itself.

The server does the reading (OCR). The matching and the remembering are done **on the client**, so the mobile app must implement them, and must do so **exactly like the web app**: remembered mappings are shared per organisation between web and mobile, and a mapping saved by one must be found by the other (section 6).

## 2. Availability (show or hide the button)
`GET {base}/ocr` with `Authorization: Bearer <session token>`.
Response `200`: `{"ok": true, "data": {"enabled": true|false}}`.
- `enabled` is true only when the plugin is on for the organisation, the person has permission `plugin.ocr` (default: everyone), and the OCR service on the server answers its health check (checked at most every 20 s on the server).
- Show "Fill from a document" only when `enabled === true`. Treat any failure (network, non-200) as `false`.
- The web app asks again at once when it gets the socket event `{type:"sd_event", event:"plugins_changed"}` and after a socket reconnect, and caches the answer for 30 s. Do the same if the app has the socket.
- `{base}` is the API base of the organisation, e.g. `https://<host>/api/sd`. So the call is `GET https://<host>/api/sd/ocr`.

## 3. Read a document
`POST {base}/ocr`, headers `Authorization: Bearer <token>` and `Content-Type: <the file's mime type>` (the web app sends `file.type`, or `application/octet-stream` when unknown). The body is the **raw file bytes** (not multipart, not JSON).
- The web app accepts `image/*` and `application/pdf` (`OCR_ACCEPT`). The service itself lists jpeg, png, webp, bmp, tiff and PDF.
- Largest file: **10 MB** by default (server setting `CONNECTUM_OCR_MAX_MB`); the web app refuses larger files before sending ("That file is too large (10 MB at most)."). An empty file: "There was no file."
- Rate limit: **10 scans a minute per person** by default (`CONNECTUM_OCR_RATE`). The server waits up to 120 s for the reader.

Success `200`: `{"ok":true,"data":{"text": string, "lines": [...], "pages": int, "ocrPages": int}}`. The web app uses only `text` (trimmed) and `pages`. `lines` is a list of `{"text", "score" (0..1), "box": [x0,y0,x1,y1]}` as written by the OCR service (`connectum-plugins/ocr/deploy/server.py`), in reading order; the web app does not use it. Accepted by the service: jpeg, png, webp, bmp, tiff and PDF (a PDF page that already has text is read without recognition, otherwise it is rendered and recognised; a page limit applies). If `text` is empty after trimming, the web app says "No text could be found in that file."

Errors: `{"ok":false,"error":{"code": string,"message": string, ["retryAfter": seconds]}}`. The web app shows `error.message` as it is, and falls back to "Document reading is not available right now." Codes and HTTP statuses this call can give:

| code | HTTP | message |
|---|---|---|
| `unauthenticated` / `session_expired` | 401 | (session) |
| `plugin_off` | 403 | Document reading is not switched on for you. |
| `rate_limited` | 429 | Too many scans; try again in a minute. |
| `too_large` | 413 | That file is too large. |
| `invalid` | 400 | There was no file. / That file could not be read. |
| `bad_request` | 400 | Couldn't read the file. |
| `ocr_busy` | 503 | Document reading is busy; try again in a moment. |
| `ocr_unavailable` | 503 | Document reading is not available right now. (also: ...is not turned on / ...gave an answer that could not be read.) |

Nothing is stored by the server: the file and the text are not kept.

## 4. Which fields a document may fill
Only fields of these types: `text`, `number`, `wholenumber`, `date`, `time`, `email`, `url`, `mobile`, `list` (`MAPPABLE`). Files, payments, places, slots, barcodes, generated or copied values are never filled by a document.

**Rule (new in v0.2.119): a document may only fill a field the person could type into.** A read-only field is never listed, never filled and never remembered, even if the document has a value for it (example: Employee Code). A field is **excluded** when any of these holds:
1. It is hidden by the form's owner (`hidden === true`), or `statusLocked` is true, or its own `condition` does not hold on the current values, or its section's `condition` does not hold (`isFieldVisible`). A condition that becomes true after filling brings the field in on a later scan, not during the same review.
2. It is inside a repeat (grid) section (a section with `grid` rows): rows are never filled by a scan.
3. It is read only: `readOnly === true` and its type is not `autogenerate` and it is not an "auto fill" field (`autoFill === true` or `type === "fill"`); or it has a calculation that nobody can type over (`calc.expr` non-empty and `calc.editable !== true`).
4. Its type is `autogenerate` (a number the server makes).
5. It is fixed by where the form was opened (the web app's `lockedFields`: a list field marked `subject` whose value is the person of the conversation or the record's subject).
6. Its value is inherited from a chosen record and locked (`inherit.from` and `inherit.field` set, and either no `inherit.lock` field or that switch is not Yes).

The web app enforces this twice: when it builds the list of fields (so they do not appear and are not used for the automatic match or a remembered mapping), and again when applying (any chosen value for a non-typable field is dropped). Do the same twice. If the mobile form already has its own "is this field editable now" test, use it, and make sure it agrees with the six rules above.

## 5. Matching a document to the fields
Run on the client, on `text` from section 3, over the fields of section 4. All the code is in Appendix A; this is what it does.

1. **Rows and cells** (`rowsOf`): split on newlines, remove `\r`, replace each U+00A0 (non-breaking space) by a normal space, trim, drop empty lines; split each line into cells on **two or more spaces or a tab**, trim, drop empty cells.
2. **Automatic match** (`mapDocumentToFields(text, fields)`) returns `{matches:[{name, caption, type, value, sure, found}], unmatched:[names]}`. For each field (longest label first) it looks for the field's labels (caption, name, and `aliases` if the form has them) at the start of a cell, then takes the value: after the label in the same cell ("Name: Asha Rao"); else in the next cell of the row; else in the cell below (up to two rows). The value is then converted by `coerce` for the field's type (dates to `YYYY-MM-DD`, numbers, mobile, e-mail, web address, the field's own list options). A value that does not suit the type is not a match. A lone e-mail, web address or mobile number in the document is given to the only open field of that type, with `sure:false`.
3. **Pieces to choose from** (`piecesOf(text)`): every cell, the part after `label:` of a cell (`kind:"after"`), and a whole row of several cells (`kind:"row"`), each `{text, kind:"cell"|"after"|"row", row, cell, label}`. Pieces longer than 300 characters are dropped. This is the list the person chooses from for each field.
4. **Value for a chosen piece** (`valueFor(field, text)`): `{value, sure}` or `{error}`. Errors (exact words): date "That is not a date this field accepts.", time "That is not a time.", number "That is not a number this field accepts.", wholenumber "That is not a whole number this field accepts.", email "That is not an e-mail address.", url "That is not a web address.", mobile "That is not a mobile number.", list "That does not match any of this field's options.", any other "That cannot go in this field." A field with an error is not filled.
5. `sure:false` means the value is a guess (shown with a "check" flag in the web app).

## 6. Remembering the mapping (must match the web app bit for bit)
A remembered mapping ("template") stores only **where** each value sat, as numbers, plus a fingerprint of the document's printed words. No personal text is stored.

**Normalising text** (`norm`): lowercase (JavaScript `toLowerCase()`, the default, locale-independent Unicode lowercase), then delete every character that is not a Unicode letter (`\p{L}`) or digit (`\p{N}`).

**Hash** (`hash53`, over the **UTF-16 code units** of the normalised text; JavaScript strings are UTF-16, so on Android/Kotlin/Java use `char`s, on iOS use `utf16`, in Dart `codeUnits`). 32-bit integer arithmetic with `Math.imul` (wrap-around multiply). The full code is in Appendix A. `hashOf(t)` = `0` when `norm(t)` is empty, else `hash53(norm(t))`. The result is a number up to 2^53-1: use a 64-bit integer, and send it as a JSON **number**.

**Fingerprint** (`fingerprintOf(pieces)`): for every piece with `kind === "cell"` whose text looks like a label (contains a letter, is at most 40 characters, and has no run of three or more digits), take `hashOf(text)`; remove duplicates and zeros, sort ascending as numbers, keep the first 60.

**Same kind of document** (`bestTemplate`): similarity of two fingerprints = (number of common values) / (size of a + size of b - common) (Jaccard). The best stored template with similarity **>= 0.5** wins (on a tie in score, the later one in the list). Below 0.5: none.

**Locator** of a chosen piece (`locatorOf`): `{k: kind, l: hashOf(label) or 0 when the piece has no label, r: row, c: cell}`.

**Finding a remembered locator in a new document** (`locate(pieces, loc)`): first the piece with the same `kind` and a label whose hash equals `loc.l` (only when `loc.l` is not 0); if none, the piece with the same `kind`, `row` and `cell`; else not found (-1). A remembered value is used only if the piece is found and `valueFor(field, piece.text)` has no error (else the automatic match, if any, stays).

**Order of the web app on scan:** (1) automatic match (a matched text that has no piece of its own is added as a `cell` piece with no row, so it is offered but never remembered); (2) load the remembered mappings; take `bestTemplate`; for each field in its `map` that is in the fillable list, locate it and, if it gives a valid value, it **replaces** the automatic guess. The two loads (read + remembered mappings) are done at the same time.

**Saving** (when the person applies): `templateFrom(existing, fp, choice)` where `choice` = field name -> the chosen piece, only for the fields that were filled: `{id: existing template's id, or String(hash53(fp.join(",")))` (fp joined with commas, NOT normalised), `fp, map: {fieldName: locator}}`. Pieces with no row (see above) are left out of `map`. Saving is silent: if it fails the form was filled anyway.

Note on fields not filled: a field the person left empty is not in the new template's `map`; a template saved with the same `id` **replaces** the old one entirely (the server replaces by `id`).

## 7. The two server calls for remembered mappings
Both need the plugin on for the person (same rule as section 2; `plugin_off` 403 otherwise). Both are `POST`, `Authorization: Bearer <token>`, `Content-Type: application/json`.

**List** `POST {base}/ocr/maps/list`, body `{"tstruct": "<form id>"}`.
`200`: `{"ok":true,"data":{"templates":[ {id, fp, map, ts}, ... ]}}`. `ts` is the server's time of saving in milliseconds. The web app treats any failure as "no templates" and carries on mapping by hand.
`tstruct` is the form's `name` (the same value the web app passes: `tstruct.name`); 1 to 120 characters, each printable ASCII (33 to 126), else `400` `invalid` "tstruct is required."

**Save** `POST {base}/ocr/maps/save`, body `{"tstruct": "<form id>", "template": {"id": "<digits>", "fp": [numbers], "map": {"<field name>": {"k":"cell|after|row","l":n,"r":n,"c":n}}}}`.
`200`: `{"ok":true,"data":{"saved":true}}`.
Validation (`400 invalid` "That mapping is not valid."): `id` a string of 1 to 24 digits; `fp` at most 60 integers each 0 to 9007199254740991; `map` has 1 to 200 entries; each key 1 to 100 bytes; each locator has exactly the four keys `k` (one of `cell`,`after`,`row`), `l` (integer 0 to 9007199254740991), `r` and `c` (integers 0 to 100000). Missing `tstruct` or `template`: `400 invalid` "tstruct and template are required."
Limits: 60 saves a minute per person (`429 rate_limited` "Too many saves; try again in a minute."); **12 templates per form** (the oldest by `ts` is dropped); **500 forms** with a mapping per organisation (`400` code `limit` "Too many forms have a remembered mapping."). A map with an empty `map` is invalid, so never save when nothing was filled.
Storage (for information): Redis hash `sd:ocr:maps` of the organisation, one field per form.

## 8. Screen behaviour (what the web app does; follow the same behaviour, in the mobile design language)
1. Button "Fill from a document" (hidden when not available; also hidden when the form is view-only or being arranged). While reading: "Reading the document…".
2. After reading, one review screen, titled "From your document", with one line of help: remembered: "Filled the way you mapped this kind of document before."; automatic: "Matched what we could. Check each one."; nothing matched: "Nothing matched by itself. Pick the text for each field."
3. Fields that have a text chosen come first, each as: caption, and a chooser listing **"Leave empty"** followed by every piece's text (clipped to 70 characters with "…"). Under a row only when needed: the error in words (section 5), or "Check this one." for a guess, or "Replaces <current value>" when the form already holds a different value in that field.
4. The fields with nothing chosen are in a collapsible group "Other fields (N)" (open by default when nothing was matched, titled "Fields (N)"). Fields that are read-only or otherwise not typable (section 4) are **not shown at all**.
5. If the form has no fillable field: "This form has no field a document can fill."
6. Buttons: Cancel; "Fill N field(s)" (disabled when N is 0). N counts the fields that have a chosen text with no error.
7. Apply: set each value into the form, then save the mapping (section 6), then close the review. Cancel closes it and saves nothing.
8. Reading error: show the message under the button (section 3).
Phone layout in the web app: the caption sits above the chooser. Use the mobile app's own components and theme; no new colours.

## 9. Test vectors (generated by running the real `documentMapper.js`; your port must give identical results)
Hash and locator `l` values (`locatorOf` with that label):
- `"Employee Code"` -> `3654834809564277`
- `"Date of Birth"` -> `176437001601875`
- `"Name"` -> `508214603349370`
- `"Government of India"` -> `2822222741181985`
- `"नाम"` -> `2747859031070175`
- `"Fullname"` -> `7085398381757619`
- `"ID: 12"` -> `1465226370749190`
- `"  A-b_c  "` -> `5059922895146125`
- `"!!!"` -> `0`

Document text used below (lines separated by newline; the two spaces between "Name" and "Asha Rao" are two spaces):
```
Government of India
Name  Asha Rao
Date of Birth: 04/07/1990
Phone: 98860 12345  Email: asha@example.com
Address
12 MG Road, Bengaluru
```
`piecesOf` gives (in this order): 
0. `{"text": "Government of India", "kind": "cell", "row": 0, "cell": 0, "label": ""}`
1. `{"text": "Name", "kind": "cell", "row": 1, "cell": 0, "label": ""}`
2. `{"text": "Asha Rao", "kind": "cell", "row": 1, "cell": 1, "label": "Name"}`
3. `{"text": "Name Asha Rao", "kind": "row", "row": 1, "cell": 0, "label": ""}`
4. `{"text": "Date of Birth: 04/07/1990", "kind": "cell", "row": 2, "cell": 0, "label": ""}`
5. `{"text": "04/07/1990", "kind": "after", "row": 2, "cell": 0, "label": "Date of Birth"}`
6. `{"text": "Phone: 98860 12345", "kind": "cell", "row": 3, "cell": 0, "label": ""}`
7. `{"text": "98860 12345", "kind": "after", "row": 3, "cell": 0, "label": "Phone"}`
8. `{"text": "Email: asha@example.com", "kind": "cell", "row": 3, "cell": 1, "label": ""}`
9. `{"text": "asha@example.com", "kind": "after", "row": 3, "cell": 1, "label": "Email"}`
10. `{"text": "Phone: 98860 12345 Email: asha@example.com", "kind": "row", "row": 3, "cell": 0, "label": ""}`
11. `{"text": "Address", "kind": "cell", "row": 4, "cell": 0, "label": ""}`
12. `{"text": "12 MG Road, Bengaluru", "kind": "cell", "row": 5, "cell": 0, "label": "Address"}`


Fingerprint: `[147722168260462, 508214603349370, 2822222741181985, 3956554784009697, 5467089848907190, 8470688861590426]`. Fields: `[{"name": "name", "caption": "Name", "type": "text"}, {"name": "dob", "caption": "Date of Birth", "type": "date"}, {"name": "phone", "caption": "Phone", "type": "mobile"}, {"name": "email", "caption": "Email", "type": "email"}, {"name": "address", "caption": "Address", "type": "text"}]`.
Automatic match result: `{"matches": [{"name": "name", "caption": "Name", "type": "text", "value": "Asha Rao", "sure": true, "found": "Asha Rao"}, {"name": "dob", "caption": "Date of Birth", "type": "date", "value": "1990-07-04", "sure": true, "found": "04/07/1990"}, {"name": "phone", "caption": "Phone", "type": "mobile", "value": "9886012345", "sure": true, "found": "98860 12345"}, {"name": "email", "caption": "Email", "type": "email", "value": "asha@example.com", "sure": true, "found": "asha@example.com"}, {"name": "address", "caption": "Address", "type": "text", "value": "12 MG Road, Bengaluru", "sure": true, "found": "12 MG Road, Bengaluru"}], "unmatched": []}`.
If the person chooses "Asha Rao" (piece 2) for `name` and "04/07/1990" (the `after` piece, piece 5) for `dob`, the template to save is:
`{"id": "566202268082213", "fp": [147722168260462, 508214603349370, 2822222741181985, 3956554784009697, 5467089848907190, 8470688861590426], "map": {"name": {"k": "cell", "l": 508214603349370, "r": 1, "c": 1}, "dob": {"k": "after", "l": 176437001601875, "r": 2, "c": 0}}}`
and `locate` on this same document returns `{"name": 2, "dob": 5}` (piece indexes).
Similarity of `[1,2,3,4]` and `[3,4,5,6]` = 1/3 (0.3333...).

Parsing vectors `[input, result]`:
- `parseDate`: [["04/07/1990", "1990-07-04"], ["1990-07-04", "1990-07-04"], ["31/12/2020", "2020-12-31"], ["12/31/2020", "2020-12-31"], ["4th July 1990", "1990-07-04"], ["July 4, 1990", "1990-07-04"], ["04-07-90", "1990-07-04"], ["30/02/2020", null], ["15 Mar 51", "1951-03-15"], ["1899-01-01", null]]
- `parseTime`: [["9:30", "09:30"], ["09.30 pm", "21:30"], ["12:15 AM", "00:15"], ["13:00 PM", null], ["24:00", null], ["10:75", null]]
- `parseNumber` `[input, wholeOnly, result]`: [["Rs. 1,25,000.50", false, "125000.5"], ["₹ 4,500/-", false, "4500"], ["12 kg", false, "12"], ["(250)", false, "-250"], ["-7", false, "-7"], ["abc", false, null], ["3.5", true, null], ["42", true, "42"]]
- `parseMobile` `[input, withCountryCode, result]`: [["+91 98860 12345", false, "9886012345"], ["098860 12345", false, "9886012345"], ["98860-12345", false, "9886012345"], ["+1 (415) 555-0100", false, "4155550100"], ["12345", false, null], ["9886012345", true, "+919886012345"], ["+44 20 7946 0958", true, "+442079460958"]]
- `matchOption` `[text, options, result]`: [["Male", ["Male", "Female"], {"value": "Male", "sure": true}], ["MALE", ["Male", "Female"], {"value": "Male", "sure": true}], ["Femle", ["Male", "Female"], {"value": "Female", "sure": false}], ["Mr Ravi Kumar", ["Ravi", "Ravi Kumar"], {"value": "Ravi Kumar", "sure": true}], ["Sin", ["Single", "Married"], {"value": "Single", "sure": false}], ["xyz", ["Male", "Female"], null]]
- `coerce` `[field, text, result]`: [[{"type": "text"}, "Hello", {"value": "Hello", "sure": true}], [{"type": "date", "min": "2000-01-01"}, "04/07/1990", null], [{"type": "number", "min": 5}, "3", null], [{"type": "email"}, "Mail: A.B@X.com now", {"value": "a.b@x.com", "sure": true}], [{"type": "url"}, "see www.example.com/x, ok", {"value": "https://www.example.com/x", "sure": true}], [{"type": "list", "multi": true, "options": ["Red", "Green", "Blue"]}, "red, blue and pink", {"value": ["Red", "Blue"], "sure": false}]]
- `valueFor({type:"date"}, "Asha")` = `{"error": "That is not a date this field accepts."}`

## 10. Hostile and edge input (what the web app does)
- A file larger than 10 MB, an empty file, a wrong type: refused before or by the server with the messages in section 3.
- OCR text is untrusted: it is only ever put into a field after `coerce` for that field's type, with `min`/`max` of the field honoured for dates and numbers, text cut at 500 characters (4000 for multiline or rich text). Never run or render it as markup.
- A document that matches nothing: the person maps by hand (section 8.2).
- A remembered mapping whose piece is missing in the new document, or gives an invalid value: ignored for that field.
- Server unavailable when loading mappings: treated as none. When saving: silent.
- The server refuses malformed templates (section 7), so a client must never send values outside those ranges: numbers are integers, never strings, never fractions.

## 11. What was verified, and what was not
Verified: every route, field, limit, error code, HTTP status and message in sections 2, 3 and 7 was read from the server source (`sd_plugin_ocr.erl`, `sd_ocr.erl`, `sd_ocr_maps.erl`, `sd_http.erl`). Sections 5 and 6 and all vectors in section 9 come from the actual code (Appendix A), run with Node, not written by hand. The fillable-field rules in section 4 come from `typableNamesOf`, `isRO` and `isFixedField` in the web app, and are covered by the web app's unit tests; the backend routes by the suite `connectum_ocr_test`.
Not verified: (a) a real call from a phone app was not made; (b) the PDF page limit value (`MAX_PAGES`) was not read; (c) the web review screen's new layout was built and tested by unit tests and the build, not looked at in a real browser by the author at the time of writing; (d) the OCR service currently runs on **one** production node only, so `GET /ocr` can say `enabled:false` on another node; (e) whether a plugin licence is required in production depends on a server setting not read here; (f) hash vectors for scripts other than Latin and Devanagari were not generated.

## Appendix A. `documentMapper.js` (the reference implementation, verbatim)
Port this. `norm`, `words`, `rowsOf`, `parseDate`, `parseTime`, `parseNumber`, `parseMobile`, `matchOption`, `coerce`, `mapDocumentToFields`, `hash53`, `piecesOf`, `fingerprintOf`, `similarity`, `bestTemplate`, `locatorOf`, `locate`, `templateFrom`, `valueFor`. Regular expressions use Unicode property classes (`\p{L}`, `\p{N}`) and the `u` flag.

```js
// Fill a form from a document: the text read from a photo, scan or PDF (document reading plugin) is matched to the fields of ANY t-struct.
// Generic: it knows nothing of a particular form. It looks for each field's caption / name (and its `aliases`, if the form has them) in the text, takes the value that sits
// after it ("Name: Asha Rao"), beside it (a table cell) or under it (label on one line, value on the next), and turns it into what the field takes (a date as YYYY-MM-DD, a
// number, a choice from the field's own options ...). It never writes anything itself: it returns proposals with a confidence, and the person reviews them before they are applied.

const norm = (x) => String(x ?? "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
const words = (x) => String(x ?? "").toLowerCase().replace(/[_\-./]+/g, " ").replace(/[^\p{L}\p{N} ]+/gu, " ").replace(/\s+/g, " ").trim();
// a cell that goes "<words> : <value>"
const SEPARATED = /[:：=]/;
const SEP = /^\s*[:：=\-–—|]+\s*/;

// field types a document can fill (the others need a person: files, payments, places, slots, barcodes, generated or copied values)
export const MAPPABLE = new Set(["text", "number", "wholenumber", "date", "time", "email", "url", "mobile", "list"]);

/** The rows of a text read from a page: each row a list of cells (cells are separated by two or more spaces or a tab). */
export function rowsOf(text) {
  return String(text ?? "").replace(/\r/g, "").split("\n").map((l) => l.replace(/ /g, " ").trim()).filter(Boolean)
    .map((l) => l.split(/\s{2,}|\t+/).map((c) => c.trim()).filter(Boolean));
}

function levenshtein(a, b) {
  if (a === b) return 0;
  if (!a.length) return b.length;
  if (!b.length) return a.length;
  let prev = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const cur = [i];
    for (let j = 1; j <= b.length; j++) cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    prev = cur;
  }
  return prev[b.length];
}

// ---- values -----------------------------------------------------------------------------------------------------------------------------------------
const MONTHS = { jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6, jul: 7, aug: 8, sep: 9, sept: 9, oct: 10, nov: 11, dec: 12 };
const monthNo = (w) => { const k = String(w).toLowerCase(); return MONTHS[k] || MONTHS[k.slice(0, 3)] || null; };
const pad = (n) => String(n).padStart(2, "0");
function validDate(y, m, d) {
  if (y < 1900 || y > 2200 || m < 1 || m > 12 || d < 1) return null;
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d ? `${y}-${pad(m)}-${pad(d)}` : null;
}
const year4 = (y) => (String(y).length === 2 ? (+y > 50 ? 1900 + +y : 2000 + +y) : +y);

/** A date in the usual written forms -> "YYYY-MM-DD", or null. Day first when it is ambiguous (31/12 and 01/02 are day/month), as it is written in most of the world. */
export function parseDate(s) {
  const t = String(s ?? "").trim();
  let m;
  if ((m = t.match(/\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b/))) return validDate(+m[1], +m[2], +m[3]);
  if ((m = t.match(/\b(\d{1,2})[-/.\s](\d{1,2})[-/.\s](\d{4}|\d{2})\b/))) {
    const a = +m[1], b = +m[2], y = year4(m[3]);
    return validDate(y, b, a) || (a <= 12 && b > 12 ? validDate(y, a, b) : null);
  }
  if ((m = t.match(/\b(\d{1,2})(?:st|nd|rd|th)?[\s\-./,]*([A-Za-z]{3,9})\.?[\s\-./,]*(\d{4}|\d{2})\b/)) && monthNo(m[2])) return validDate(year4(m[3]), monthNo(m[2]), +m[1]);
  if ((m = t.match(/\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b/)) && monthNo(m[1])) return validDate(+m[3], monthNo(m[1]), +m[2]);
  return null;
}

export function parseTime(s) {
  const m = String(s ?? "").match(/\b(\d{1,2})[:.](\d{2})\s*([AaPp]\.?[Mm]\.?)?/);
  if (!m) return null;
  let h = +m[1]; const min = +m[2];
  if (min > 59) return null;
  if (m[3]) { const pm = /p/i.test(m[3]); if (h < 1 || h > 12) return null; h = (h % 12) + (pm ? 12 : 0); }
  return h > 23 ? null : `${pad(h)}:${pad(min)}`;
}

/** A number as people write it ("Rs. 1,25,000.50", "₹ 4,500/-", "12 kg", "(250)"), or null. */
export function parseNumber(s, whole = false) {
  const t = String(s ?? "").replace(/\s/g, "");
  const m = t.match(/[-+(]?\d[\d,]*(?:\.\d+)?\)?/);
  if (!m) return null;
  let raw = m[0];
  const neg = raw.startsWith("-") || (raw.startsWith("(") && raw.endsWith(")"));
  raw = raw.replace(/[(),+\-]/g, "");
  if (!raw || /^\./.test(raw)) return null;
  let n = Number(raw.replace(/,/g, ""));
  if (!Number.isFinite(n)) return null;
  if (neg) n = -n;
  if (whole && !Number.isInteger(n)) return null;
  return String(n);
}

const EMAIL = /[A-Za-z0-9._%+'-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+/;
const URL_RE = /\b(?:https?:\/\/|www\.)[^\s,;]+/i;
export function parseMobile(s, withCountryCode = false) {
  const t = String(s ?? "");
  const m = t.match(/(\+?\d[\d\s\-().]{7,}\d)/);
  if (!m) return null;
  const plus = m[1].trim().startsWith("+");
  const digits = m[1].replace(/\D/g, "");
  if (digits.length < 8 || digits.length > 15) return null;
  if (withCountryCode) return plus ? `+${digits}` : digits.length === 10 ? `+91${digits}` : `+${digits}`;
  return plus && digits.length > 10 ? digits.slice(-10) : digits.length > 10 && digits.startsWith("0") ? digits.slice(-10) : digits;
}

/** Which of the field's own options does this text mean? -> { value, sure } | null (exact, then contained, then a near spelling: OCR drops and swaps letters). */
export function matchOption(text, options) {
  const opts = (options || []).map(String);
  const n = norm(text);
  if (!n || !opts.length) return null;
  const exact = opts.find((o) => norm(o) === n);
  if (exact) return { value: exact, sure: true };
  const inText = opts.filter((o) => norm(o).length >= 2 && n.includes(norm(o))).sort((a, b) => norm(b).length - norm(a).length);
  if (inText.length === 1 || (inText.length > 1 && norm(inText[0]).length > norm(inText[1]).length)) return { value: inText[0], sure: true };
  if (inText.length > 1) return null;
  const inOpt = opts.filter((o) => n.length >= 3 && norm(o).includes(n));
  if (inOpt.length === 1) return { value: inOpt[0], sure: false };
  let best = null, bestD = 99;
  for (const o of opts) {
    const d = levenshtein(n, norm(o));
    const lim = Math.max(1, Math.floor(Math.max(n.length, norm(o).length) / 5));
    if (d <= lim && d < bestD) { best = o; bestD = d; } else if (d === bestD && d <= lim) best = null;
  }
  return best ? { value: best, sure: false } : null;
}

/** The text -> what this field takes: { value, sure } or null when the text cannot be this kind of value. */
export function coerce(field, text) {
  const t = String(text ?? "").trim();
  if (!t) return null;
  switch (field.type) {
    case "date": { const d = parseDate(t); if (!d) return null; if ((field.min && d < field.min) || (field.max && d > field.max)) return null; return { value: d, sure: true }; }
    case "time": { const v = parseTime(t); return v ? { value: v, sure: true } : null; }
    case "wholenumber": case "number": {
      const v = parseNumber(t, field.type === "wholenumber");
      if (v === null) return null;
      if ((field.min !== undefined && field.min !== null && +v < +field.min) || (field.max !== undefined && field.max !== null && +v > +field.max)) return null;
      return { value: v, sure: /^[\s\S]{0,24}$/.test(t) };
    }
    case "email": { const m = t.match(EMAIL); return m ? { value: m[0].toLowerCase(), sure: true } : null; }
    case "url": { const m = t.match(URL_RE); return m ? { value: /^www\./i.test(m[0]) ? `https://${m[0]}` : m[0], sure: true } : null; }
    case "mobile": { const v = parseMobile(t, field.withCountryCode); return v ? { value: v, sure: true } : null; }
    case "list": {
      if (field.multi) {
        const parts = t.split(/[,;/|]+|\band\b/i).map((x) => x.trim()).filter(Boolean);
        const hits = [...new Set(parts.map((p) => matchOption(p, field.options)).filter(Boolean).map((h) => h.value))];
        return hits.length ? { value: hits, sure: hits.length === parts.length } : null;
      }
      return matchOption(t, field.options);
    }
    case "text": return { value: t.slice(0, field.multiline || field.rich ? 4000 : 500), sure: true };
    default: return null;
  }
}

// ---- finding the value next to a label --------------------------------------------------------------------------------------------------------------
function labelsOf(f) {
  const out = new Set();
  for (const x of [f.caption, f.name, ...(Array.isArray(f.aliases) ? f.aliases : [])]) { const w = words(x); if (w) out.add(w); }
  return [...out].sort((a, b) => b.length - a.length);
}

// does `cell` START with this label (as whole words, ignoring spaces and punctuation: OCR often runs words together, "Fullname:Asha")? -> the text after it, or null
function afterLabel(cell, label) {
  const target = norm(label);
  if (!target) return null;
  for (let i = 1; i <= cell.length; i++) {
    const got = norm(cell.slice(0, i));
    if (got.length > target.length) return null;
    if (got !== target) continue;
    if (/[\p{L}\p{N}]/u.test(cell[i] ?? "")) return null; // the label's last word goes on ("Date" inside "Dates")
    return cell.slice(i).replace(SEP, "").trim();
  }
  return null;
}

// the cell is one of the form's labels, alone or followed by a value ("Phone: 98860 ..." is a label with its value, not a value)
function isAnyLabel(cell, allLabels) {
  const n = norm(cell);
  if (!n) return false;
  for (const l of allLabels) if (norm(l) === n) return true;
  if (!SEPARATED.test(cell)) return false;
  for (const l of allLabels) if (afterLabel(cell, l) !== null) return true;
  return false;
}

/**
 * -> { matches: [{ name, caption, type, value, sure, found }], unmatched: [name] }
 * `found` is the text the value came from (shown in review). Fields that cannot be filled from a document (files, payments ...) are left out of both lists.
 */
export function mapDocumentToFields(text, fields) {
  const rows = rowsOf(text);
  const list = (fields || []).filter((f) => f && MAPPABLE.has(f.type));
  const allLabels = new Set(list.flatMap(labelsOf));
  const taken = new Set(); // "row:cell" already used as a value
  const matches = [], unmatched = [];

  // longest labels first, so "Date of birth" is claimed before "Date"
  const order = [...list].sort((a, b) => Math.max(...labelsOf(b).map((l) => l.length), 0) - Math.max(...labelsOf(a).map((l) => l.length), 0));
  const done = new Map();
  for (const f of order) {
    let hit = null;
    for (const label of labelsOf(f)) {
      for (let r = 0; r < rows.length && !hit; r++) {
        const cells = rows[r];
        for (let c = 0; c < cells.length && !hit; c++) {
          if (taken.has(`${r}:${c}`)) continue;
          const rest = afterLabel(cells[c], label);
          if (rest === null) continue;
          const tryVal = (txt, key, exactLabelCell) => {
            if (!txt || isAnyLabel(txt, allLabels)) return null;
            const k = coerce(f, txt);
            return k ? { ...k, found: txt, key, exactLabelCell } : null;
          };
          // 1. same cell: "Name: Asha Rao"
          if (rest) hit = tryVal(rest, [`${r}:${c}`]);
          // 2. the next cell of the row (a table): "Name | Asha Rao"
          if (!hit && !rest) for (let k = c + 1; k < cells.length && !hit; k++) { if (isAnyLabel(cells[k], allLabels)) break; hit = tryVal(cells[k].replace(SEP, ""), [`${r}:${k}`]); if (hit) break; }
          // 3. the label is the last thing on its row but the row goes on after the value ("Name: Asha | Age: 31"): handled by 1/2. 4. under the label
          if (!hit && !rest && c === 0) {
            for (let nr = r + 1; nr <= r + 2 && nr < rows.length && !hit; nr++) {
              const below = rows[nr][Math.min(c, rows[nr].length - 1)];
              if (!below || isAnyLabel(below, allLabels) || rows[nr].some((x, i) => i > 0 && isAnyLabel(x, allLabels) && false)) break;
              if (rows[nr].length && rows[nr].every((x) => isAnyLabel(x, allLabels))) break;
              hit = tryVal(below, [`${nr}:${Math.min(c, rows[nr].length - 1)}`]);
              if (!hit && f.type !== "text") break;
            }
          }
          if (hit) hit.key.forEach((k) => taken.add(k));
        }
      }
      if (hit) break;
    }
    if (hit) done.set(f.name, { name: f.name, caption: f.caption || f.name, type: f.type, value: hit.value, sure: hit.sure, found: hit.found });
  }

  // fields with no label in the document: a lone email / web address / mobile number in the text can only mean the one field of that kind
  const joined = rows.map((r) => r.join("  ")).join("\n");
  for (const type of ["email", "url", "mobile"]) {
    const open = list.filter((f) => f.type === type && !done.has(f.name));
    if (open.length !== 1) continue;
    const re = type === "email" ? new RegExp(EMAIL, "g") : type === "url" ? new RegExp(URL_RE, "gi") : null;
    const found = type === "mobile" ? null : [...new Set(joined.match(re) || [])];
    if (found && found.length === 1) { const k = coerce(open[0], found[0]); if (k) done.set(open[0].name, { name: open[0].name, caption: open[0].caption || open[0].name, type, value: k.value, sure: false, found: found[0] }); }
  }

  for (const f of list) { if (done.has(f.name)) matches.push(done.get(f.name)); else unmatched.push(f.name); }
  return { matches, unmatched };
}

// ---- choosing by hand, and remembering it --------------------------------------------------------------------------------------------------------------
// The automatic match cannot know every form. So the person can also point ANY fillable field at ANY piece of text the document gave, and the choice is remembered for that
// kind of document (an Aadhaar card, a PAN card ...): the next one is mapped by itself. What is remembered is WHERE the value sits (the label next to it, and its row and cell),
// as numbers: never a person's text, so no personal data is kept.

// a fast 53-bit hash (not secret: it only keeps readable text out of what is stored)
function hash53(str, seed = 0) {
  let h1 = 0xdeadbeef ^ seed, h2 = 0x41c6ce57 ^ seed;
  for (let i = 0; i < str.length; i++) { const ch = str.charCodeAt(i); h1 = Math.imul(h1 ^ ch, 2654435761); h2 = Math.imul(h2 ^ ch, 1597334677); }
  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
  return 4294967296 * (2097151 & h2) + (h1 >>> 0);
}
const hashOf = (t) => { const n = norm(t); return n ? hash53(n) : 0; };
const looksLikeLabel = (t) => /\p{L}/u.test(t) && t.length <= 40 && !/\d{3,}/.test(t);

/**
 * The pieces of text of a document a person can point a field at, in reading order: each cell of each row, the part after "label:" of a cell, and a whole row of several cells.
 * -> [{ text, kind: "cell" | "after" | "row", row, cell, label }]  (`label`: the words next to the piece that name it, "" when there are none). No duplicate text at the same place.
 */
export function piecesOf(text) {
  const out = [], seen = new Set();
  const add = (t, kind, row, cell, label) => {
    const v = String(t ?? "").trim();
    const key = `${kind}:${row}:${cell}:${v}`;
    if (!v || v.length > 300 || seen.has(key)) return;
    seen.add(key); out.push({ text: v, kind, row, cell, label: label || "" });
  };
  const rows = rowsOf(text);
  rows.forEach((cells, row) => {
    cells.forEach((c, cell) => {
      const colon = c.match(/^([^:：=]{1,60})[:：=]\s*(.+)$/);
      const before = cell > 0 ? cells[cell - 1] : (cells.length === 1 && row > 0 && rows[row - 1].length === 1 ? rows[row - 1][0] : "");
      add(c, "cell", row, cell, looksLikeLabel(before) ? before : "");
      if (colon) add(colon[2], "after", row, cell, colon[1]);
    });
    if (cells.length > 1) add(cells.join(" "), "row", row, 0, "");
  });
  return out;
}
export const candidatesOf = (text) => piecesOf(text).map((p) => p.text);

/** What kind of document this is, as numbers: the printed words that carry no digits (headings, labels, "Government of India"), hashed, at most 60. */
export function fingerprintOf(pieces) {
  const set = new Set();
  for (const p of pieces) if (p.kind === "cell" && looksLikeLabel(p.text)) { const h = hashOf(p.text); if (h) set.add(h); }
  return [...set].sort((a, b) => a - b).slice(0, 60);
}
export function similarity(a, b) {
  if (!a?.length || !b?.length) return 0;
  const bs = new Set(b); let both = 0;
  for (const x of a) if (bs.has(x)) both++;
  return both / (a.length + b.length - both);
}
export const SAME_KIND = 0.5;       // how alike two documents' printed words must be to count as the same kind of document
/** The remembered mapping that suits this document best -> the template or null. */
export function bestTemplate(templates, fp) {
  let best = null, top = SAME_KIND;
  for (const t of templates || []) { const s = similarity(t.fp, fp); if (s >= top) { best = t; top = s; } }
  return best;
}
/** Where a chosen piece sits, as numbers: { k: kind, l: hash of its label (0 = none), r: row, c: cell }. */
export const locatorOf = (p) => ({ k: p.kind, l: p.label ? hashOf(p.label) : 0, r: p.row, c: p.cell });
/** The piece of a new document that a remembered locator points at: the same label first, then the same place. -> index into `pieces` or -1 */
export function locate(pieces, loc) {
  if (!loc || typeof loc !== "object") return -1;
  if (loc.l) { const i = pieces.findIndex((p) => p.kind === loc.k && p.label && hashOf(p.label) === loc.l); if (i >= 0) return i; }
  return pieces.findIndex((p) => p.kind === loc.k && p.row === loc.r && p.cell === loc.c);
}
/** The mapping to remember from what the person chose: { id, fp, map: { field: locator } } (nothing for a piece that has no place in the document) */
export function templateFrom(existing, fp, choice) {
  const map = {};
  for (const [name, p] of Object.entries(choice)) if (p && p.row !== undefined) map[name] = locatorOf(p);
  return { id: existing?.id || String(hash53(fp.join(","))), fp, map };
}

const NOT_THIS_KIND = {
  date: "That is not a date this field accepts.", time: "That is not a time.", number: "That is not a number this field accepts.", wholenumber: "That is not a whole number this field accepts.",
  email: "That is not an e-mail address.", url: "That is not a web address.", mobile: "That is not a mobile number.", list: "That does not match any of this field's options.",
};
/** The text the person chose for a field -> { value, sure } to put in it, or { error } in words (nothing is guessed: a date field never takes "Asha"). */
export function valueFor(field, text) {
  const k = coerce(field, text);
  return k ? { value: k.value, sure: k.sure } : { error: NOT_THIS_KIND[field.type] || "That cannot go in this field." };
}
```
