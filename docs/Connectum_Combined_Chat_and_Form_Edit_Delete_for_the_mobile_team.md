# Mobile handoff: combined chat message, and form edit / delete restriction

Written 30 November 2026 against `dev`. Two independent changes. Both are additive: an app that does nothing keeps working, but the first change should ship on both sides together (see 1.6).

Paths are from `connectum/`. Full detail lives in the docs named in each section; this page says what the mobile app must do.

---

## 1. Several files and words go as ONE message (PR #1064)

### 1.1 What changed
Before, the web composer took one file only and shared each file straight away as its own message. Now a person picks, pastes or drops several files into a **tray above the message box**, adds words if they like, and presses send once: **one message, one bubble**.

### 1.2 The wire format (nothing new on the socket)
A file travels inside the message text as a tag:

```
[ATTACHMENT:{"kind","name","size","url","type","e2e"?}]
```

- `kind`: `image`, `video`, `audio` or `file`. `e2e` only for an encrypted file (`{key, iv}`, see `E2E_ATTACHMENTS.md`).
- **A message with several files = the words (may be empty), then one tag per file, in the order shown, sent as ONE text** with the ordinary `/msg`, `/groupmsg`, `/reply...`, broadcast or `/edit`.
- A message with one tag and no words is the old single-file message, unchanged.

### 1.3 Limits
| Rule | Value | Who enforces |
|---|---|---|
| Tags per message | 10 | **Server** ("Too many attachments (max 10)") and the app |
| Words (text without tags) and each tag | 2000 characters each; the whole line may exceed 2000 only when it carries valid tags. A line without valid tags keeps the 2000 cap | **Server** ("Message too long") |
| Total size per message | 100 MB | **App only** (server does not check) |
| Per file | pictures and sound 8 MB, documents 20 MB, video 25 MB | Upload (`POST /upload`) |
| End-to-end message | envelope up to 120000 characters | as before |

The tray also refuses, with a reason shown to the person: an empty file, a file already in the tray (same name, size, date), a full tray, a file over its limit, or going over 100 MB. Nothing is dropped silently; one short sentence covers all of them (`"x.pdf" is too big (at most 20 MB for this kind of file), and 2 more were not added.`).

### 1.4 What mobile must adopt
1. **Send** the tray as one message in the format above. Never one message per file.
2. **Receive**: read **every** tag of a received text, not only the first. Words are what is left after the tags are removed. A tag that is not valid JSON stays in the words.
3. **Show** the pictures as a tidy grid that opens a photo viewer (1 picture: one column; 2 or 4: two columns; otherwise three), every other file as the usual file card, one tap saves it.
4. **Counts**: the quote of a reply, the chat-list preview and the notification say **"N attachments"** (or "1 attachment") when there are several files and no words.
5. **Edit**: an edit changes the words and sends the **same tags again**. Files are never changed by an edit.
6. **Forward** keeps the text as it is (words and tags).
7. **End-to-end chats**: each file is encrypted and uploaded on its own, with its own `key` and `iv` in its own tag; the whole text is then one envelope as before. Open them one by one on the device; if one cannot be opened, say so for that file only ("could not open this file").

### 1.5 The upload flow the web uses (copy it)
- A file is uploaded **only when the message is sent**, not when it is picked. Up to **3 uploads at the same time**.
- Upload with the **strict** call: if an upload fails, **do not fall back to a data URL** (the old behaviour). The failed file stays in the tray with its reason, to retry or remove. **If any file fails, nothing is sent** and the person is told (`2 files could not be uploaded. Try again, or remove them; nothing was sent.`).
- While files are on their way: no adding, no removing (the message must go with the files the person was shown).
- A file uploaded for a plain chat and then sent to an end-to-end chat (or the other way) is uploaded again for the right kind.
- Changing conversation empties the tray, and the person is told (`Attachments were removed because you changed conversation.`).
- Each tray item shows a thumbnail for a picture, the name, the size, its state (waiting, uploading, ready, error with reason) and a remove button.

### 1.6 Old and new apps together
Old apps are expected to show the first file and the other tags as raw text (not tested). That is why both sides should ship together. Old apps keep working otherwise; sending is unchanged on the wire.

### 1.7 Test it
- 1 picture + words; 3 pictures, no words; 2 documents + a video; 10 files (ok) and 11 (refused); 100 MB in all (ok) and over (refused); an empty file; the same file twice.
- One file fails to upload: nothing is sent, the file stays with its reason, retry works.
- Plain chat and end-to-end chat; open an encrypted file, and a broken one.
- Reply to, forward and edit a message with files; list preview, quote and notification text.
- Receive a message from the web with several files; receive one with a bad tag (stays in the words).

**Docs:** `docs/CHAT_PROTOCOL.md` "One message, several files", `docs/E2E_ATTACHMENTS.md`.

---

## 2. A form can stop the creator editing or deleting their own records

### 2.1 What changed
Two switches on the **form** (not permissions), both default **on**, set in the builder under **Editing and deleting records**:

| Field | Meaning when `false` |
|---|---|
| `creatorCanEdit` | the person who made a record can no longer **edit** it (a punch-in, for example) |
| `creatorCanDelete` | the person who made a record can no longer **delete** it |

Absent means `true`, so every form made before is unchanged. Only `false` is stored. Old clients ignore the new fields.

### 2.2 Who is held by it
| Person | Edit (`creatorCanEdit: false`) | Delete (`creatorCanDelete: false`) |
|---|---|---|
| Author of the record | **refused** | **refused** |
| Owner of the form, on a record they made | **refused** (held like any author) | **still allowed** |
| Owner of the form, on someone else's record | no change | no change |
| People the data-access rules let edit | keep their right | n/a |
| Administrator who is not the owner | no change | no change (refused with the usual words, as before) |
| Published API administrator | keeps the right | keeps the right |

The switch is read **at the time of the action**, so it covers records made before it was turned off; turning it on again changes no record. An author is not given the right back by a data-access rule. Approval locks, an updated ticket, Connectum's own records and the history keep their own rules.

### 2.3 What the server says
- Edit refused: `403 forbidden` **"Records of this form can't be edited by the person who created them."** (the record is not touched).
- Delete refused: `403 forbidden` **"Records of this form can't be deleted by the person who created them."**
- Setting a switch to anything but true or false (`"false"`, `0`, a list): `400 invalid` ("creatorCanEdit must be true or false." / "creatorCanDelete must be true or false.").

### 2.4 What stays open to the author (not edits)
- **`submission.resubmit`**: fixing a record an approver declined or returned ("can be sent again"). **Keep "Fix and send again" on a declined record.** It does **not** apply to the system's own "nobody holds the designation" rejection (can be sent again unchanged, not with new values).
- **Send** (`record.send`), **Update status** (`record.status`), comments.
- Reading is never affected.

### 2.5 Where mobile reads it
| Where | Field |
|---|---|
| `ai.enterprise {what:"forms"}` rows | `creatorCanEdit` and `creatorCanDelete`, **always a boolean** |
| `submissions.list` `structures` map | `creatorCanEdit: false` / `creatorCanDelete: false` **with `owner`**, only for a form that turned it off (absent otherwise) |
| `submissions.list` rows with `withDetails:true` | `canEdit` is `false` for the author of a record of such a form |
| `submission.get` | the `submission` now also carries `canEdit` |
| `admin.tstruct.get`, `tstruct.get`, `tstruct.user.get` | the form's own setting (absent when on) |
| Saving | `admin.tstruct.save`, `tstruct.user.save`, `tstruct.user.update`; `true` or `null` removes the key, a key not sent keeps what is there; `tstruct.user.clone` copies it |

Note: `canEdit` is only present with `withDetails:true`, and there is still **no** `canEdit` / `canDelete` on `records.mine` rows and **no** delete flag on `submissions.list` rows. For delete, mobile computes the rule itself (below).

### 2.6 What mobile must do
1. **Edit**: hide the Edit action when `canEdit` is `false`, and in every case when the form says `creatorCanEdit: false` and the record is the person's own (this includes the form's `owner` on a record they made). Show a read-only view.
2. **Delete**: hide Delete for the author when `creatorCanDelete` is `false`. **Keep it for the form's `owner`.** The rule is: the form's owner, or the author unless the form turned it off.
3. **Keep** "Fix and send again", Send, Update status and comments (2.4).
4. **Still show the server's words** if the call is refused anyway (an older app only gets the refusal, nothing breaks).
5. The builder (if mobile has one) gets the same two switches under **Editing and deleting records**, sent with the other form settings; only people who may change the form can change them (no new permission).
6. A form an administrator made in the admin builder has **no owner**: with delete switched off, nobody in the app can delete its records (only the published API's administrator can). Do not offer Delete to anybody there.

### 2.7 Test it
- Form with both on: author edits and deletes, as before.
- `creatorCanEdit: false`: author sees no Edit and gets the refusal if the call is sent; the form owner on their own record also; a data-access editor still edits; a declined record can still be fixed and sent again; Send and Update status still work.
- `creatorCanDelete: false`: author sees no Delete and gets the refusal; the form owner still deletes; an administrator who is not the owner is refused as before.
- Turn a switch off and open an old record: it is covered at once. Turn it on again: nothing changes on the records.
- Record waiting for approval or approved: the approval lock still wins.
- Bad value on save: refused with the message above.

**Docs:** `docs/CONNECTUM_API.md` (`creatorCanEdit`, `creatorCanDelete`), `docs/DEV_API_CHANGES.md` (26 and 27 Nov 2026 entries, with the **MOBILE TEAM** notes), `docs/PERMISSIONS.md`, `docs/SMART_VIEW.md`, `docs/MOBILE_SMART_VIEW.md` (sections on `canEdit` and Delete).

---

## 3. Open points for the mobile team
- The server does not check the 10-file / 100 MB rule's 100 MB part; keep it in the app.
- Old-app behaviour with several tags is untested; ship the sending and reading sides together.
- `canEdit` / `canDelete` on `records.mine` rows are still not built; until they are, apply the rule in 2.6 yourself.
