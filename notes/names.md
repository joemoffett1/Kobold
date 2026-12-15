# Names and fonts in the client's language (wave C, LANG, 2026-11-21)

**M1-055 (2026-12-13):** `/candle lang` (and `Names.statusLines`) was removed; `Names.stats()` and `Skin.fontStatus()` stay for the tests.

Review R15 (fonts with no fallback), R16 (search matches English names only), U18. Built off-game only: **nothing here
has been seen on a client that is not English.** `Names.lua` is a new `.toc` file (the game must be restarted).

## 1. Fonts (`Skin.lua`, the font block only)

- `Skin.font(fs, role [, size])` is unchanged on every locale but four. `Skin.SCRIPT_LOCALES` = ruRU (Cyrillic), koKR,
  zhCN, zhTW: there each role takes the FILE of the game's own font object for that kind of text, read with
  `GetFont`, at the ROLE's size and flags (`Skin.FALLBACK_FONT_OBJECTS_FOR`):

  | object | roles |
  |---|---|
  | `GameFontNormalLarge` | title, zone |
  | `GameFontNormal` | crumbZone |
  | `GameFontHighlight` | body |
  | `QuestTitleFont` | sheetTitle, sheetHead |
  | `QuestFont` | sheetBody |
  | `ChatFontNormal` | line, head, count, status, crumb, button, chip, input, key, small, badge, chain, tip, sheetSmall |
  | none (no obvious object) | name: `UNIT_NAME_FONT` first |
  | kept on Candle's face (`Skin.SYMBOL_ROLES`) | glyph, num (digits and the ! ? signs) |

  Fall backs in order: the object's file, then `UNIT_NAME_FONT` for `name`, `STANDARD_TEXT_FONT`, `UNIT_NAME_FONT`,
  `Skin.clientFont()` (the old list), then Candle's face; a file SetFont refuses goes on to Candle's face and the old
  refused path, as before.
- **Why the object's file and not the object itself:** `tests/lua/window_mock.lua` (SHELL's) pins that no game font
  object is given to our text and that `Skin.lua` never names `SetFontObject`; the owner's client replaces those
  objects' files with a wider face; and the role's size keeps every box the size the pictures prove. If the planning
  session prefers the object itself (it would carry colour and the client's sizes), that window_mock check has to
  change first.
- **enUS does not change by one pixel:** `tests/lua/names_mock.lua` carries a copy of the font block as it was and
  requires the same calls (SetFont / GetFont, their arguments, the answer) for every role, two sizes, four kinds of
  font string, with and without objects and `STANDARD_TEXT_FONT`, on enUS, deDE and no locale; no object is read;
  `GetLocale` once. A locale outside both lists (none known) now keeps the faces (before: the client's file).
- `Skin.clientFont(objectName)` (new optional argument) reads one object's file; `Skin.locale()` -> locale, script;
  `Skin.fontStatus()` -> lines; `Skin.FONT_ROLES` (the order); `Skin.LATIN_LOCALES` is gone (unused).
- `/candle lang` ("lang" is used by no file and is not a removed word): the locale and what it means, then one line
  per role: the file and size in use, what gave it and why, or "not drawn yet; would take ...". Then the names'
  counts (below). Saved under `collect.said["lang"]` like every command.

## 2. Names (`Names.lua`, `NS.Names`)

| call | client's name from | else |
|---|---|---|
| `quest(id [, side or env])` | `C_QuestLog.GetTitleForQuestID` (recorded, PLAN 2.3): the client's cached title; no load is asked | `DB.quest(id, side).name` (already the game's title where the collector read one) |
| `item(id [, { noLoad = true }])` | `C_Item.GetItemNameByID`, `C_Item.GetItemInfo` (recorded, PLAN 7), the global `GetItemInfo` (absent on Forever, harmless); when none answers, `C_Item.RequestLoadItemDataByID` ONCE, at most `LOAD_PER_SECOND` (30) a second | `DB.item(id).name` meanwhile |
| `npc(id)`, `object(id)` | the name the collector saved when the game showed it (`collect.npcs["n:<id>"]` / `["o:<id>"]`); no game call: the only call that names an NPC by id answers 2 s later (PLAN 7) | `DB.npc` / `DB.object` |
| `zone(zoneKey)` | `NS.Game.mapInfo(zone.map).name` (`C_Map.GetMapInfo`, recorded) | `DB.zone(key).name` |

### The game calls `Names.item` makes, by mode (review F4, F5, F9; 2026-11-21)

| case | calls | then |
|---|---|---|
| id the client said it **cannot load** (an item event with `success == false`) | none | the data's name, for the rest of the session (`Names.reset()` forgets it) |
| `noLoad = true`, `C_Item.IsItemDataCachedByID` present and says loaded | `IsItemDataCachedByID`, then `GetItemNameByID` (then `C_Item.GetItemInfo`, `GetItemInfo` if it gave nothing) | cached normally |
| `noLoad = true`, the check says not loaded, or the client has no such check | `IsItemDataCachedByID` (when present), nothing else | the data's name, cached as **soft**: another `noLoad` call answers it with no call; a plain call drops it and asks for real (F9) |
| plain, the check says loaded | the check and the reads; **no budget** (nothing can start a query) | cached |
| plain, not loaded or no check, budget left | the reads (`GetItemNameByID`, `C_Item.GetItemInfo`, `GetItemInfo`), then `RequestLoadItemDataByID` once when they named nothing | `asked`; never asked again |
| plain, budget spent (`LOAD_PER_SECOND` = 30 IDS a second; 500 in all with no clock) | none | the data's name, `retry` at the next second |

The budget counts ids, not calls: the up to four calls for one id can start one load of that item at most.
**Assumed, not recorded in PLAN.md**: that `C_Item.IsItemDataCachedByID` exists on Forever and reads only the
client's cache (it is probed; absent, `noLoad` makes no item call at all, and `/candle lang` says which); that
`GetItemNameByID` / `GetItemInfo` may start a query for an item not loaded (so they are treated as requests).
Quests: `C_QuestLog.GetTitleForQuestID` only (recorded as the client's cached title). Zones: `NS.Game.mapInfo`.
NPCs and objects: no game call.

### Events: told once per real change

- `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT` `(itemID, success)` for a cached id: `success == false` marks
  the id "the client cannot name it" (no request again, the data's name stays, **nobody is told**). Otherwise the
  name is read again (the item is loaded now: no request) and the entry updated **in place**; listeners hear
  `onChange("item", id)` only when the shown name changed. The same arrival five times tells nobody after the first
  change. An id nobody asked for (not cached) is left alone.
- `QUEST_DATA_LOAD_RESULT` / `QUEST_ACCEPTED` and the collector's quest readings: each cached side's title read
  again; one `onChange("quest", id)` when either side's name changed. The collector's NPC / object readings: the
  saved name read again; told when it changed.
- `Names.forget(kind, id)` takes a number or a string for every kind (zones are keyed as text).
- So SEARCH can refold one entry on `onChange(kind, id)`: it never fires twice for the same id without the name
  changing in between.

- Every call returns `name, src`: `"client"` when the game's name is used and differs from the data's, `"data"`
  otherwise (equal names are `"data"`), `nil, nil` when neither knows the id.
- **Cached per id, misses included.** A game call is made once per id; the events above read a cached id again in
  place (they no longer drop it), and listeners are told only of a real change. Zones are kept for the session (Game.mapInfo's own
  cache). The test paints 300 quests, 8 items and 4 zones twice: the second paint makes no game call.
- `Names.both(kind, id [, side])` -> shown, other (other = the data's when the two differ, else nil).
- `Names.fold(text)`: TipIndex.fold's escapes (colour codes, `|r`, textures, atlases, links to their text, `||`,
  non-breaking space), then A-Z by byte range, Latin-1 lower case without accents (`ß` ss, `æ` ae, `œ` oe, `þ` th),
  Cyrillic lower case with `ё` as `е`, U+2019 as `'`, spaces collapsed. Korean and Chinese unchanged. On ASCII it
  equals `TipIndex.fold` (pinned). `TipIndex.fold` is not changed.
- `Names.match(needle, hay)` -> `Names.RANK` 1 exact, 2 start of text, 3 start of a word (after an ASCII space or
  sign), 4 inside, nil. `Names.matchFolded` on folded texts. `Names.folded(kind, id [, side])` -> both names
  folded, cached. `Names.matchAny(needle, kind, id [, side])` -> best rank, which name matched.
- `Names.questTagged(id, env)` = `Model.taggedName`'s text with the client's title (same-named quests).
- `Names.stats()`, `Names.forget(kind [, id])`, `Names.reset()`.

## 3. How SEARCH, TABLE and LIST should call it

Always behind `local N = NS.Names` and `if N then ... end`: absent, keep the data's names (contract 3.1).
- **Showing a name:** `local name = N and N.quest(id, env) or q.name`; for a quest beside others, `N.questTagged(id,
  env)` in place of `Model.taggedName(id, env)` (same three returns). Items `N.item(id)`, people `N.npc(id)`, objects
  `N.object(id)`, zones `N.zone(zoneKey)`.
- **Indexing for search (SEARCH, TABLE's text filter):** once per id, `local f1, f2 = N.folded(kind, id, side)`
  (items: `N.folded("item", id, { noLoad = true })` so an index of thousands of items asks no loads); keep both.
  Per keystroke `local n = N.fold(text)`, then `rank = min(N.matchFolded(n, f1), N.matchFolded(n, f2))` (either may
  be nil); sort by rank, then name. Without `Names`: `text:lower()` and `find(..., true)` as today.
- **Sorting by name:** compare `N.fold(name)` (case and accents do not split the list).
- **Repaint when names arrive:** `N.onChange(function(kind, id) <mark the view dirty> end)` once at build; coalesce
  to one repaint a frame (an item search can bring many).
- `DB.find(text)` still matches English only; SEARCH should rank over `Names.folded` rather than `DB.find` when
  Names exists.

## 4. Assumptions (none recorded in PLAN.md)

- That ruRU / koKR / zhCN / zhTW are the locales whose letters our three files lack, and that the four game font
  object names above exist on Forever and read back a file with those letters. `/candle lang` says what answered.
- That `GetTitleForQuestID` answers in the client's language, and only from data the client already has.
- That `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT` carry the item id first (both register on Forever, PLAN 7;
  their payload is not recorded) and `QUEST_DATA_LOAD_RESULT` the quest id first (Mine.lua relies on it already);
  that their second value is `success` (false = the client cannot load the item; nil is treated as an arrival).
- That `C_Item.IsItemDataCachedByID` reads the cache only, and that `GetItemNameByID` / `GetItemInfo` can start a
  query (section 2's table).
- `Skin.font` keeps one record per role, written in place (review F11: no table per call; pinned by allocation in
  `names_mock.lua`: 5,000 calls under 100 KB, about 780 KB before).
- That a name the collector saved came from a client in the same language (it is shown as the client's).
- `ё` folded to `е` (a Russian reader types either); accents folded only for Latin letters.
