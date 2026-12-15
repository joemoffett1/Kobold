# Wave C, LANG: hand-back (2026-11-21; off-game tests only, NOT seen in game)

## What was built

1. **Fonts (R15, U18)**, `Skin.lua`'s font block only. On ruRU / koKR / zhCN / zhTW (`Skin.SCRIPT_LOCALES`,
   `GetLocale` behind type() / pcall, read once) each role takes the file of the game's own font object for that
   kind of text (`Skin.FALLBACK_FONT_OBJECTS_FOR`: GameFontNormalLarge, GameFontNormal, GameFontHighlight,
   QuestTitleFont, QuestFont, ChatFontNormal), read with GetFont, at the role's size and flags; `name` has no
   obvious object and takes `UNIT_NAME_FONT`; then `STANDARD_TEXT_FONT`, `UNIT_NAME_FONT`, the old
   `Skin.clientFont()`, Candle's face. glyph and num (digits, ! ?) keep Candle's face everywhere. **enUS unchanged**:
   the test replays the old block and requires the same calls for every role. `Skin.fontStatus()`, `Skin.locale()`,
   `Skin.clientFont(objectName)`, `Skin.FONT_ROLES`; `Skin.LATIN_LOCALES` removed (unused).
   I read the object's FILE rather than giving the object to our text because `tests/lua/window_mock.lua` (SHELL's)
   forbids `SetFontObject` in Skin.lua and allows game font object names only on `FALLBACK_FONT_OBJECTS` lines;
   the table is written on such lines. Changing to the object itself needs that check changed first.
2. **Names (R16)**, new `Names.lua`: `NS.Names.quest / item / npc / object / zone` -> name, "client" | "data";
   `both`, `fold`, `match` / `matchFolded` / `matchAny` (ranks 1 exact, 2 start, 3 word start, 4 inside),
   `folded`, `questTagged`, `onChange`, `forget`, `reset`, `stats`. Cached per id with misses; dropped on
   GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT, QUEST_DATA_LOAD_RESULT / QUEST_ACCEPTED and Collect.onChange.
   Item loads asked once per id, at most 30 a second. NPCs and objects: the collector's saved names only (no call
   names them by id at once, PLAN 7).
3. **`/candle lang`**: the locale, the font per role and why, the names' counts and which events answered.
4. `notes/names.md`: the whole design and **exactly how SEARCH, TABLE and LIST should call it (section 3)**.

## Files

- Changed: `KoboldsCandle/Skin.lua` (font block: lines 81 to 274, plus three header comment lines).
- Added: `KoboldsCandle/Names.lua`, `tests/lua/names_mock.lua` (486 checks), `notes/names.md`, this note.
- `.toc`: **`Names.lua` added after `Tips.lua`, before `Skin.lua`** (after Game.lua and the collectors, before every
  view), header comment line "5d. Names.lua ...", "# 40 files." **New `.toc` file: the game must be restarted.**
- `tests/lua/toc_mock.lua`: `#files == 39` -> `40`; added order checks Game < Names, Collect < Names, Names < Skin,
  Names < Panel, Names < Window, and "the .toc lists Names.lua". Nothing else.
- No picture scene: nothing visible changes on the owner's (enUS) client; `test_picture` passes unchanged.

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **46 passed, 0 failed** (45 before +
names_mock). noauto_test and window_mock pass unchanged.

## Lines for PLAN.md section 7

### Other languages (wave C, LANG, 2026-11-21; off-game tests only, NOT seen in game; new .toc file: restart)
- Fonts: on ruRU, koKR, zhCN and zhTW every role but digits and signs takes the file of the game's own font object
  for that kind of text (read with GetFont, Candle's sizes kept); every other locale keeps Candle's three faces with
  exactly the calls made before (pinned). Not known on Forever: which files its non-English clients have, whether
  those font objects exist there. `/candle lang` says per role what is in use.
- `Names.lua`: the client's name for a quest (`C_QuestLog.GetTitleForQuestID`), item (`C_Item.GetItemNameByID`,
  one load asked), zone (`C_Map.GetMapInfo`) when the client has it now, else the data's, with the source; NPCs and
  objects by the collector's saved names only. One fold (`Names.fold`: case, Latin accents, Cyrillic, colour codes
  and links) and a ranked match; `Names.both` / `folded` let search match the client's and the English name.
  SEARCH, TABLE and LIST read it when it exists (`notes/names.md` 3). Nothing else calls it yet.

## Lines for CHANGELOG.md (`## [Unreleased]`)

### Added
- `/candle lang`: the client's locale, the font each kind of text uses, and where names come from.
- Names in the client's language for quests, items and zones (and NPCs and objects the game showed), and one fold
  for search that ignores case, accents and colour codes (`Names.lua`, not yet used by the views).
### Fixed
- On a Russian, Korean or Chinese client Candle's text takes the game's own font files, so names are no longer
  boxes (not seen in game). The English client is unchanged.

## Lines for CLAUDE.md

- The file list: "The `.toc` lists 40 files" and, after the tooltip files, "`Names.lua` (names in the client's
  language, `Names.fold` for matching; `/candle lang`, `notes/names.md`)".

## Assumptions not recorded in PLAN.md

1. ruRU / koKR / zhCN / zhTW are the locales whose letters FRIZQT__, ARIALN and MORPHEUS lack; other locales'
   letters are in them.
2. GameFontNormalLarge, GameFontNormal, GameFontHighlight, QuestTitleFont, QuestFont, ChatFontNormal exist on
   Forever's non-English clients and read back a file with that script; `UNIT_NAME_FONT` exists.
3. `GetTitleForQuestID` answers in the client's language and only from data the client already has.
4. The item events' first payload value is the item id; `QUEST_ACCEPTED`'s numeric values include the quest id.
5. A name the collector saved for an NPC / object was read on a client of the same language.
6. 30 item load requests a second is harmless.
7. `ё` is matched as `е`.

## What the owner must try in game (enUS is all he has; a friend's client for the rest)

1. Restart the game (new file). Open Candle: the window must look exactly as before (fonts, sizes).
2. `/candle lang`: the first line says "locale: enUS: Candle's own faces"; one line per role, those drawn naming
   `Fonts\FRIZQT__.TTF`, `ARIALN.TTF` or `MORPHEUS.TTF` with "Candle's own face"; then the names' counts and
   "listening: GET_ITEM_INFO_RECEIVED heard, ...". Send the saved file (`collect.said["lang"]`) or a screenshot.
3. If a friend has a Russian, Korean or Chinese client: the same `/candle lang` there, and a screenshot of the
   window with a zone and a quest open (names readable, nothing in boxes, no text running out of its box).

## Needed from files I do not own

- `Skin.lua` outside the font block: the letter badge takes `(name or "?"):sub(1, 1)` (lines 543 and 544, in `Skin.resolve`): on a Cyrillic or CJK name that is half a letter (a broken byte). Take the first UTF-8 character:
  `name:match("^[%z\1-\127\194-\244][\128-\191]*")`.
- `Skin.probes` / `Skin.record` (outside the block) could add one "font;role;<role>;<file> <size> <via>" line per
  drawn role, so the saved look probes carry what `/candle lang` says.
- SHELL (`Window.lua`): the breadcrumb (R16, "a client-language continent with an English zone") should take the
  zone through `NS.Names.zone(key)` when it exists; LIST (`View.lua` 615) and SEARCH should match through
  `Names.folded` / `Names.matchFolded` as in `notes/names.md` 3.
- If the planning session wants the game's font OBJECT given to our text rather than its file: `window_mock.lua`
  lines 3089 to 3095 (the "no game font object for our text" check) must change first.
