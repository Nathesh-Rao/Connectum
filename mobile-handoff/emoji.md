# Composer layout and the emoji experience

Mobile only; no backend change. Emoji travel in the message text as ordinary characters.

## Composer layout

`[emoji] [text field] [attach] [add] [send]` inside the one rounded surface (`ComposerSurface`, `ComposerInputRow` in `conversation_composer.dart`). The workspace composer has no attach button: `[emoji] [field] [add] [send]`.

- "add" is the forms button (`add_forms.png`); "attach" is the paperclip. What each opens did not change (attach sheet, forms picker, `#` commands, mentions, drafts, edit and reply cards, the attachment carousel, the sending spinner).
- Colours come from `ChatPalette` (accent for send / attach / add, tinted `incomingBorder` for the surface, `onSoft` for the emoji icon).
- Narrow rows: if the field would be narrower than `ComposerInputRow.minFieldWidth` (120 dp), attach and add fold into one "Add" button that opens a small sheet with Attach (dimmed, with its reason, where files cannot be sent) and Forms. That happens below about 375 dp of screen width (the inner row is about 48 dp narrower than the screen). Every button is 44 x 44 dp with a tooltip and a semantics label.

## The emoji panel

Code: `lib/features/conversation/emoji/`.

- The emoji button toggles between the keyboard and `EmojiPanel`. The panel sits in `EmojiPanelSlot` under the composer. Its height is the last keyboard height seen (`KeyboardMemory`, in memory; a fallback of 40 % of the screen before one was seen) minus what is still covered, so the composer does not move when the keyboard and the panel swap. A tap on the field (or the keyboard icon on the button) brings the keyboard back and the panel keeps its room until the keyboard has risen (`isHolding`). The system back gesture closes the panel first (`EmojiBackGuard`, a `PopScope`).
- The search field has its own keyboard: while it has focus the panel shrinks to a short strip above the keyboard and the grid shows results only.
- Contents: search, a Recent section first (shown only when there are recents: with none, no section, no tab and no hint, and the panel opens on the first category; the first use makes it appear at the start), eight category tabs (smileys and people, animals and nature, food, activities, travel, objects, symbols, flags), a backspace key (hold repeats) and a lazy grid with fixed 44 dp cells. A tap inserts at the caret (over a selection), through `ComposerEmoji`, which then calls the screen's `onChanged`, so `#` command and `@` mention logic see the text change like typing.
- Skin tones: a long press on a person emoji opens a sheet with the default and the five tones; the pick is inserted and remembered per base emoji.
- The reaction picker's "+" opens the same panel (no backspace key); a pick there counts as a recent too.

## Recents and tones (stored on the device)

`EmojiRecentsRepository` (SQLite, schema version 18): `emoji_recents(org_id, user_id, emoji, use_count, used_ts)` and `emoji_tones(org_id, user_id, base, tone)`. Both tables are in `AppDatabase._scopedTables`, so a sign out, a `session_replaced` wipe or a scope clear removes them with the other per-user rows. Most recent first, deduplicated, capped at 32 (`EmojiRecentsRepository.capacity`); the use count ranks frequent emoji in suggestions. Only emoji are stored, never what was typed, and nothing here is logged.

## Quick suggestions from the word being typed

Local, no network. `ComposerEmoji` watches the text and the caret; after a 120 ms pause `EmojiSuggester` looks at the word that ends at the caret.

- The word needs at least 2 characters, only letters, digits and an apostrophe, the caret at its end, and no character right after it. So no suggestion inside a URL (`https://x.com/lol`), an e-mail address, an `@mention`, a `#tag`, on any line of a `#` command, when the word already has an emoji right after it, while the panel is open or when the field has no focus.
- Matching: the chat-word alias map (`emoji_aliases.dart`: "lol", "ok", "thanks", "love", "happy", "sad", "party", "thumbs"...) first; then an exact label or tag; then a label word; then a prefix (3 letters or more only, and no flags for words under 3 letters, so "us" and "it" stay quiet). A short stop-word list (`the`, `is`, `to`...) never matches the data. What I use lifts an emoji inside its tier (use count and recency; never across a tier).
- Result: up to 5 emoji. The best one replaces the icon on the emoji button (cross-fade with a gentle scale; instant with reduced motion). A tap on the button inserts it right after the word (the word stays) and the button returns to the smiley. There is no tray above the field: the button is the only place a suggestion shows. While a suggestion shows, a long press on the button opens the full panel (tooltip and semantics hint "Long press for all emoji"); with no suggestion a tap opens the panel. Nothing is suggested in URLs, e-mails, mentions, `#` commands, after an emoji already there, or while the panel is open. Each suggestion has the emoji's name as its semantics label.

## Emoji data and licence

`assets/emoji/emoji.json` (about 160 KB; about 40 KB compressed in the APK/IPA) holds, per emoji: the character, label, tab, search tags and the five skin-tone variants. 1805 emoji.

- Source: the `emojibase-data` npm package (English data set; MIT licence, Copyright Miles Johnson), whose labels and tags are derived from the Unicode CLDR / Unicode emoji data (Unicode License v3, Copyright Unicode, Inc.). It is not a dependency of the app and is not in `pubspec.yaml`: the asset is generated once by `tool/emoji/generate_emoji.mjs`.
- Version cap: **Emoji 13.0** (2020). Everything newer is dropped, so the system fonts draw every emoji offered: iOS 14.2 and later, which covers our iOS 15 minimum, and Android 11 and later. Android 8 to 10 may still show a box for the Emoji 12 and 13 additions. Raise `MAX_VERSION` in the script when the Android minimum rises (Emoji 14 needs Android 12L, iOS 15.4).
- Licence notices to keep in the app's credits: emojibase (MIT) and the Unicode CLDR / Unicode License v3 (https://www.unicode.org/license.txt).

### Regenerate

```
mkdir /tmp/emojibase && cd /tmp/emojibase && npm init -y && npm install emojibase-data
cd <repo> && node tool/emoji/generate_emoji.mjs /tmp/emojibase assets/emoji/emoji.json
```

Run the emoji tests afterwards (`flutter test test/emoji`). `EmojiData` reads the file once and shares it.

## Tests

`test/emoji/emoji_logic_test.dart` (data, word detection, ranking, exclusions, text edits), `test/emoji/emoji_recents_test.dart` (order, cap, dedupe, persistence, scope) and `test/emoji/composer_emoji_test.dart` (layout order, narrow fold, panel open and close with back, no jump, insertion, search, tones, suggestions (no tray, long press, tap), recents hidden when empty, reduced motion, semantics, no overflow at 320 dp and 1.3 text).

Phone check still needed: how smooth the keyboard / panel swap is on a real iPhone and a real Android phone (the swap relies on the window's keyboard inset animating while the panel gives up the same room).

## Follow-ups

- Persist the last keyboard height between launches.
- A "frequently used" row beyond the 32 recents.
