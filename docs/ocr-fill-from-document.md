# Fill from a document (OCR)

The mobile implementation of "Fill from a document". **The engine is ported from the web code at tag `v0.2.127` (commit `089c520c`)**, `connectum-plugins/ocr/frontend/documentMapper.js` and `FillFromDocument.jsx`. `docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md` still holds for the server calls and the fillable fields, but its Appendix A and section 9 are older than that code (list below); where they differ, the code counts. The server reads the text; matching it to the form's fields and remembering the mapping happen on the phone, bit for bit like the web, because the remembered mappings are shared per organisation.

## Files

| File | What it holds |
|---|---|
| `lib/features/forms/ocr/document_mapper.dart` | The line by line port of `documentMapper.js` (pure Dart) |
| `lib/features/forms/ocr/phone_country.dart` | The part of the web's `withCountry` that needs no phone library |
| `lib/features/forms/ocr/ocr_scan_diagnostics.dart` | Debug and profile only: why a mapping and a match came out as they did |
| `lib/features/forms/ocr/js_compat.dart`, `js_lowercase_data.dart` | Where Dart differs from JavaScript; the lowercase table is generated |
| `lib/features/forms/ocr/ocr_fields.dart` | Which fields a document may fill (section 4) |
| `lib/features/forms/ocr/ocr_fill_controller.dart` | The card's state: pick, read, cancel, errors |
| `lib/features/forms/ocr/ocr_review_controller.dart` | The review: automatic match, remembered mapping, choices, apply |
| `lib/features/forms/ocr/ocr_form.dart` | What a scan needs of the open form |
| `lib/features/forms/ocr/widgets/` | Entry card and source sheet, review screen, text chooser, `DocumentScanAnimation` (the painted page shown in the card while reading) |
| `lib/features/forms/widgets/location_texts.dart` (`OcrTexts`) | The strings |
| `lib/data/repositories/ocr_repository.dart` | The four calls, the availability value, the checks before a save |
| `lib/data/ocr/ocr_documents.dart` | Camera, gallery and file picking; temporary copies; downscaling |
| `lib/data/models/ocr_template.dart` | A remembered mapping |
| `lib/data/api/api_client.dart` (`unreported`) | A call that never reaches a crash report |

## Appendix A of the contract against the real code

| Where | Appendix A | v0.2.127 |
|---|---|---|
| `norm`, `words` | keep `\p{L}`, `\p{N}` | also `\p{M}`: vowel signs stay, so every hash and fingerprint of Indian-script text changed |
| `SEP` | `^\s*[:：=\-–—\|]+\s*` | `^[\s.]*[:：=\-–—\|]+\s*\|^\.\s+` (a caption ending in a full stop) |
| `withCountry` (new, imports `phone.js`) | | a matched mobile number carries its country code |
| `latinDigits`, `ZEROS`, `NUMERIC` (new) | | digits of other scripts read as 0-9 for date, time, number, whole number, mobile |
| `coerce` mobile | the digits | `withCountry(...)`, whatever `withCountryCode` says |
| `coerce` text | cut at 500 / 4000 | single line: trailing space `, ; . :` removed; fewer than 2 letters or digits is no value |
| `afterLabel` | next character letter or digit ends the match | combining marks too |
| `SCRIPTS`, `afterLabelInside`, `labelIn` (new) | label only at a cell's start | also in the middle, after a separator, digit, symbol or another script |
| `MULTILINE_ROWS` = 6, `beginsWithLabel`, `rowsBelow` (new) | | a multi-line text field takes all rows under its label, up to one that begins with another label |
| `garbledWord`, `looksGarbled` (new) | | unreadable text is never proposed for a text field |
| `mapDocumentToFields` last step (new) | | a single-choice list still unmatched takes the one option all of whose words are words of the whole text (`words()` split on space), `sure:false`, `found` = the option's label; two or more such options: nothing; no `taken`; field order; multi lists never; options may be texts or `{value,label}` |
| `piecesOf` | label from the row above only for a one-cell row | the first cell of any row under a one-cell row gets that label |
| `labelKey`, `labelHash` (new) | label hashed whole | hashed from what follows the last `/` or `\|` |
| `shapeOf`, `shapeHash` (new), `locatorOf` | `l` = 0 without a label | `l` = hash of the piece's shape (`shape:` + capitals A, small a, digits 9, runs squeezed by code unit) |
| `locate` | label, then place | label (either hash), then same shape nearest the old row, then place |

Unchanged: `rowsOf`, `levenshtein`, the date, time and number parsers, `parseMobile`, `matchOption`, `labelsOf`, `isAnyLabel`, `hash53`, `looksLikeLabel`, `fingerprintOf`, `similarity`, `SAME_KIND` 0.5, `bestTemplate` (`>=`), `templateFrom`, the error texts.

Section 9 values that changed: the hash of `नाम`, the label of piece 1 (`Name` is now labelled `Government of India`), the phone value (`+919886012345`), and `l` of a piece without a label.

## The review against the contract's sections 6 and 8

| | Contract | v0.2.127, and now the app |
|---|---|---|
| Remembered mapping | replaces the guess when the value is valid | also never when it points a text field at unreadable text; found among the matched texts too |
| Saving | the filled fields | without unreadable text (filled, not remembered) |
| Main button | "Fill N field(s)" | "Verify and release" |
| A choice's text | cut at 70 | over 70 is cut to 67 and "…" |
| Under a row | one of error, check, replaces | the error, or "Check this one." and "Replaces …" together |

Same as before: automatic match first, then the mapping replaces only the fields it names (the others keep their match); the three help lines; chosen fields first, then "Other fields (N)" / "Fields (N)", open when nothing matched; only fields a person can type into (`typableNamesOf`), asked again at apply.

## Where the app differs from the web, on purpose

- **The automatic match reads a list exactly as the web does**: on the definition's stored `options` only. Shown words (`optionLabels`) never change what it fills. Only a list whose definition carries no options takes the loaded choices, shown words included (`automaticFieldOf`).
- The person's own choice (picker, a remembered mapping) also counts the shown words (`matchChoice`). A list shown as it is stored behaves as the web's. Before matching, `documentOptions` loads what the definition does not carry: at most 3 at a time, 4 s in all (`ocr_options.dart`).
- **A guess (`sure:false` from the automatic match) shows "Check this one."** The web's review judges the flag from the chosen text again, so it shows none for a lone e-mail or an unlabelled choice.
- **Mobile numbers without libphonenumber**: `withCountry` gives a country code only for numbers written with `+` or `00` (8 to 15 digits, not checked against the country's plan; `+91` must have 10 digits after it) and Indian mobile numbers (10 digits from 6 to 9, with or without `0` or `91`). Other numbers stay as digits, where the web may find a country (landlines, other countries' national numbers, 8-digit numbers). The web's own country comes from the browser; the app assumes India.
- A line under a field says why a remembered text was not used, or "Not remembered yet. Pick the text once and it will be remembered."; such a reason opens the folded group.
- Debug and profile builds: a folded "Scan diagnostics" block and a line of codes under each list field and unfilled field.
- A photo over 10 MB or HEIC is turned into JPEG (see Flow). Not ported: the web's separate "read text into this field" icon on multi-line fields (`ScanButton.jsx`).

## JavaScript to Dart

| `documentMapper.js` | Dart |
|---|---|
| `norm`, `words`, `rowsOf`, `levenshtein` | same names |
| `parseDate`, `parseTime`, `parseNumber`, `parseMobile`, `matchOption`, `coerce` | same names |
| `MAPPABLE` | `mappableTypes` |
| `labelsOf`, `afterLabel`, `afterLabelInside`, `labelIn`, `isAnyLabel` | the same with `_` |
| `beginsWithLabel`, `rowsBelow`, `garbledWord`, `looksGarbled` | `_beginsWithLabel`, `_rowsBelow`, `_isGarbledWord`, `looksGarbled` |
| `latinDigits`, `withCountry`, `labelKey`, `shapeOf` | same names |
| `mapDocumentToFields` | `mapDocumentToFields` |
| `hash53`, `hashOf`, `looksLikeLabel`, `piecesOf`, `fingerprintOf` | same names |
| `similarity`, `SAME_KIND`, `bestTemplate`, `locatorOf`, `locate`, `templateFrom`, `valueFor` | `similarity`, `sameKind`, the rest the same |

### Where Dart differs from JavaScript

| Difference | Handling |
|---|---|
| `toLowerCase`: the Dart VM misses 466 pairs, the final sigma, and turns "İ" into "i" only | `jsLowerCase` with a table made from node; checked once over every code point |
| `trim` also removes U+0085 | `jsTrim` |
| `List.sort` need not keep equal items in order | `jsSorted` |
| `String(number)`: no ".0", no "-0" | `jsNumberText` |
| `shapeOf` squeezes runs without the `u` flag (an emoji's two halves are never a run) | no `unicode:` on that one expression |
| Speed: the Dart match was about 30 times slower | `norm` and the script test are memoised for the length of one match |
| `Math.imul`, signed 32-bit operators | unsigned 32-bit values masked in `hash53` |
| `\p{L}` / `\p{N}`: the Dart SDK's Unicode tables are older than node 22's (Unicode 17); about 9,000 newly added characters (mostly rare CJK extensions and new scripts) are not letters in Dart | not handled; browsers differ among themselves here too |

Regular expression `\s`, `\d` and `\b` behave the same.

## Flow

1. A form asks `GET /ocr` when it opens; the answer is kept 30 s and asked again on `plugins_changed` and after a reconnect. The card shows when the answer is yes and the phone is online.
2. A source is picked. The document is taken into memory and the picker's temporary copy deleted at once. A photo over 10 MB, or in a kind the reader does not take (HEIC), becomes a JPEG with a long side of 2400 px at quality 85 (our choice, not in the contract). A file over 10 MB is refused. On iOS the gallery picker itself re-encodes a picture as JPEG; "Choose a file" sends the original bytes.
3. Reading and loading the remembered mappings run at the same time. The mappings are kept under the definition's own `name`.
4. Fillable fields: the form's own `isVisible` and `isOutOfReach`, no grid section, a mappable type, and not a `subject` list fixed by the care thread or the saved record.
5. Automatic match, then `bestTemplate` over the list in the server's order.
6. Apply: fillable fields are worked out again, values go in through `setValue`, the mapping is saved silently (it replaces the one with the same id; only filled fields). Cancel writes and saves nothing.

Nothing of a scan (file, text, pieces, values) is logged, cached or reported: `/ocr` is in `ApiEndpoints.sensitivePrefixes`, the calls skip Crashlytics, and the catches log the error's type only.

## Tests

```
flutter test test/forms/ocr
```

`document_mapper_web_test.dart` holds every case of the web's `documentMapper.test.mjs`; `document_mapper_test.dart` compares against `test/fixtures/ocr_vectors.json`, made by running the web's code; `ocr_unlabelled_choice_test.dart` covers an unlabelled choice through the review. The web's `deploy/redis/forms/aadhaar-card.json` was not in the tag: the Gender field in the vectors was written from its definition as given.

## How to re-port when the web plugin changes

1. `git -C ~/Development/Axi-apps/connectum fetch origin --tags` (the web repository is only read).
2. Diff the old and new tag: `connectum-plugins/ocr/frontend/{documentMapper.js,FillFromDocument.jsx,documentReading.js}`, `connectum-plugins/ocr/tests/frontend/documentMapper.test.mjs`, `connectum-plugins/ocr/backend/src/sd_ocr_maps.erl`, and `formEngine.js` / `SmartStructureModal.jsx` (`typableNamesOf`, `isFixedField`).
3. In a folder outside both repositories, write those files with `git show <tag>:<path>`, keeping the repository paths (`phone.js` goes to `connectum/chat-app/features/connectumChat/utils/`), add a `package.json` with `"type": "module"`, and `npm install --ignore-scripts libphonenumber-js` there.
4. Run the web's tests there with `node --test`.
5. `LANG=en_IN.UTF-8 node tool/ocr/make_vectors.mjs <folder>/connectum-plugins/ocr/frontend/documentMapper.js` (and `node tool/ocr/make_lowercase_table.mjs` after a node upgrade).
6. Port the diff line by line, add the new web test cases to `document_mapper_web_test.dart`, run `flutter test test/forms/ocr`. Check every regular expression for the `u` flag.
7. Update the tag, the commit and the tables here.

Screenshot Studio scenes: `ocr_entry_card`, `ocr_reading` (the animation held still), `ocr_review_automatic`, `ocr_review_remembered`, `ocr_review_nothing_matched`.

## Testing on a phone without the OCR service

`/debug/ocr` (gallery, "debug/ocr"; absent in release) shows a sample form whose every source "reads" the invented sample of section 9. Nothing is sent. Fill, scan again, and the review shows the remembered mapping. Before release it can be removed with `lib/debug/ocr/`.

## Not verified yet

- A real call from a phone to the OCR service.
- The PDF page limit (not given by the contract).
- The OCR service runs on one production node, so availability can be false on another node.
- Real documents in scripts other than Latin and Devanagari. The extra vectors (Tamil, Telugu, Kannada, Arabic and others) agree with the web code, but they are invented text, not OCR output.
- Camera, gallery, file picker, permission refusals and HEIC conversion on real devices.

## Questions for the BE team

1. Section 5 says a lone mobile number goes to the only open mobile field; the code of Appendix A only does this for e-mail and web address. The app follows the code.
2. Rule 3 excludes a calculation with a non-empty `expr`; this app locks any `calc` object that is not `editable`, so it excludes one with an empty `expr` too.
3. Rule 5: this app neither pre-fills nor locks the `subject` field on a form opened from a care thread, as the web does. A scan leaves it alone; typing is still possible.
4. The web form hides the field named by `registers.subject`; this app does not read that. May a document fill it?
5. `tstruct` must be printable ASCII without spaces. A form whose `name` is not would never get remembered mappings.
6. "With the existing template's id": the app reuses the id whenever a template of the same kind was found, also if none of its fields applied.
7. Section 8.3 lists the error, "Check this one." and "Replaces" with "or"; the real web shows the last two together, and so does the app now. May the contract say so, and Appendix A and section 9 be refreshed from v0.2.127?
8. List fields: the web mapper matches the stored `options` only, never `optionLabels`. Is that intended for lists stored as codes? (The app's automatic match does the same.)
9. Mappings are listed newest first (`sd_ocr_maps.erl`), and `bestTemplate` takes the later one on a tie: the **oldest** of equally alike mappings wins, so a newer correction is passed over. Both clients keep this until it is decided.
10. A save replaces a mapping by id, so a field left unfilled loses its remembered place. Should the clients (or the server) merge?
11. Should the review flag a guess of the automatic match? The web's judges the chosen text again and does not.
12. `withCountry` needs libphonenumber. May the app carry it (or its India plan), or is the narrower rule enough?
13. Mappings the app saved before `norm` kept combining marks have other fingerprints for Indian-script documents; they age out of the 12.
