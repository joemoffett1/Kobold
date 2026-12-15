# data2 session (second wave): type tags, the import, live readings in DB.lua (2026-11-15)

Files written: `tools/make_data.py`, `tools/build.py`, `tools/import_collected.py` (new), `KoboldsCandle/DB.lua`,
`KoboldsCandle/Labels.lua`, the generated `KoboldsCandle/Data{Quests,Npcs,Objects,Items,Zones}.lua`,
`tests/lua/db_test.lua`, `tests/lua/labels_data_test.lua` (new), `tests/py/test_import.py` (new), this file.
`tools/origins.py`, `tools/wowhead_facts.py` and `collected/` are unchanged (`collected/` stays empty until the
owner sends a saved file). Nothing committed. **Nothing seen in game.**

## What was built

### 1. Type tags from Wowhead
- **Zone kind** (`make_data.py`): an instance zone (one in `dungeons.lua`) is `raid` when most of its quests carry
  Wowhead's tag "raid", or (second signal, the old rule) most carry questFlags 64. The build report has a new
  section "Instance zones" with every instance zone, its kind and both counts.
- **Labels** (`Labels.lua`, `Labels.of` keeps its shape and every label): `q.tag` as shipped (a string) now gives
  Raid / Dungeon (the quest's own tag first, then its home zone's kind, then questFlags 64), Elite (`tag ==
  "elite"` or `q.elite == true`; `q.elite == false` read in game beats Wowhead's tag), PvP (once, also with a PvP
  category), World event (left out when the quest already has Seasonal), Group (n) from `q.groupSize`. The old
  table form `q.tag = { elite, group }` is still read. Each tip says where the tag came from ("Wowhead's Forever
  quest page" or "your game").
- **Required level 1**: counted; Wowhead's 1 is a value, not "not stated", so nothing changed (numbers below). The
  build report prints the counts every build.
- **A crash fixed on the way**: with the complete `wowhead/quests.json` (6,225 quests) the old script stopped
  with `KeyError: 'object'`: Wowhead's overlay fills an empty `starts` with only the kinds it names. Every quest's
  `starts` / `ends` are now normalised after the overlay (`normalize_givers`). The rebuild with the complete file
  added 3 NPCs, 1 object and 7 starters to the data; that rebuild is the "today" every later comparison uses.

### 2. The import: `tools/import_collected.py <saved file>...`
- Reads the saved file statically (`LuaLiteral`, on `origins.py`'s tokenizer with its own string unescape: `\"`,
  `\\`, `\n`, `\ddd` bytes as UTF-8, `-- [1]` comments). Only `KoboldsCandleDB.collect` is used, in the shapes of
  PLAN 3.6; a record or field of another shape is skipped and counted, never guessed. A file that does not parse
  is reported and the others are still imported (exit code 1).
- Merges into `collected/` (JSON, sorted keys, LF): `quests.json`, `unknown.json` (`{"v":1,"quests": {id:
  {"readings": {"<build>|<side>": record}, "conflicts": [...]}}}`), `npcs.json` (`{"n:3143": [[name, map, x, y,
  sub]]}`, distinct readings), `turnins.json`, `offers.json` (sorted by time, no duplicates), `explored.json`
  (`{"<uiMapID>": ["w;h;offsetX;offsetY;fileID,..."]}`, PLAN M3's shape, duplicates removed), `edges.json` (largest
  count per pair), `taxi.json`. Importing the same file twice changes nothing (tested); `--suggest` re-writes
  only the suggestions.
- Writes `collected/suggestions.json` and `suggestions.md`: prerequisites (with "ship", "confirms", the windows),
  XP factors by level difference, full XP per quest, positions more than 2 map units from every shipped spawn of
  that giver on that map (or on a map with none), hub names (sub-zone texts with their points), unknown quests,
  conflicts, fields that changed between client builds, titles / levels the game shows differently.
- The overlay functions live in the same module (`overlay_quest`, `combined`, `full_xp_readings`,
  `seen_positions`, `hub_points`, `load_collected`, `is_empty`), so `make_data.py` and the test call the same
  code. `make_data.py` runs them after the Wowhead overlay (the game beats Wowhead) and before the zone kinds
  (a tag read in game counts). `CANDLE_COLLECTED=<folder>` points the build at another folder.
- **Shipped from collected/**: title, level, tag, `elite`, `groupSize`, reward money / items / choices, full XP,
  giver and ender ids (origin `game`); `seen = [map, x, y]` on NPC and object records; `misc.hubs` =
  `{uiMapID: [[x, y, text]]}` for `DB.hubName`; `q.suggest` from the prerequisites marked "ship".
- **Empty `collected/` = byte-for-byte the same output** (checked: all five data files and `shipped.json`
  identical before and after the import code; the report gains one line "none: collected/ is empty"). With the
  test fixture imported, the build round-trips (`test_data_roundtrip`: 34,907 checks) and DB decodes the game
  fields, `seen`, `suggest` and the hub texts; then it was rebuilt from the empty folder and compared again.

### 3. DB.lua: the player's own readings, live
- `DB.quest(id, side)` lays `KoboldsCandleDB.collect.quests[id]` (through `NS.saved()`, inside functions only)
  over the shipped record as origin `game`: title, level (not over a scaling -1), tag, `elite`, `groupSize`, `text`
  (objective text), `desc` (the long text, game only), reward, giver and ender ids (only for the reading's own
  faction view), `giverAt` / `enderAt` = `{ map, x, y, sub }`, and full XP from `collect.turnins`. The shipped
  record is never changed: a quest with a reading gets a merged copy, cached, rebuilt when the reading changes
  (also in place: a field-by-field compare with a copy) or the turn-in list moves (count and last line).
- `DB.hubName(map, x, y)`: the nearest sub-zone text within 6 map units, from the live `collect.npcs` and quest
  giver / ender readings first, then the shipped `misc.hubs`.
- `DB.refresh([id])`: drops the merged records (one quest or all) and the live hub texts, calls
  `NS.Model.resetHubs()` always and `NS.Chains.reset()` only when a title changed (the chain index is a pass over
  every quest; an accept or turn-in that changes no title does not throw it away). `DB.refreshHubs()`: hub texts
  only. DB registers itself once on `NS.Collect.onChange(fn)` (when it first reads the saved table):
  kind quest / unknown / turnin -> `DB.refresh(id)`, npc -> `DB.refreshHubs()`, offer / explored / edge / taxi ->
  nothing, no kind -> `DB.refresh(id or nil)`. Nobody else needs to wire it.
- Loading stays lazy: `DB.lua` makes no `NS.saved()` call at load (tested); the turn-in index and live hub texts
  are built on first use. Every existing `DB` function and shape is kept; new: `DB.hubName`, `DB.refresh`,
  `DB.refreshHubs`, quest fields `elite`, `groupSize`, `desc`, `giverAt`, `enderAt`, NPC / object field `seen`.
  A corrupt saved table (collect, quests, a reading, every field of the wrong type, `NS.saved` absent or raising)
  gives the shipped record unchanged.

## Numbers

- **Instance zones by kind** (quests, tagged raid, questFlags 64):

  | key | zone | kind | quests | tag raid | flag 64 |
  |---|---|---|---|---|---|
  | m166 | Naxxramas | raid | 91 | 90 | 91 |
  | m233 | Zul'Gurub | **raid** (was dungeon) | 86 | 78 | 42 |
  | m320 | Ahn'Qiraj | **raid** (was dungeon) | 79 | 76 | 5 |
  | m226 | Gnomeregan | **raid** (was dungeon) | 1 | 1 | 0 |
  | m247 | Ruins of Ahn'Qiraj | raid | 1 | 1 | 1 |
  | m248 | Onyxias Lair | raid | 1 | 1 | 1 |
  | m287 | Blackwing Lair | raid | 2 | 2 | 2 |
  | m1459 | Alterac Valley | raid | 66 | 2 | 50 |
  | m232 | Molten Core | **dungeon** | 7 | 1 | 2 |
  | m253 | Blackrock Spire | dungeon | 39 | 5 | 16 |
  | m1460 / m1461 | Warsong Gulch / Arathi Basin | dungeon | 30 / 38 | 0 | 0 / 8 |
  | the other 26 | (dungeons; 7 hold no quest) | dungeon | 0 to 42 | 0 | 0 or 1 |

  Zones and categories: zone 52, dungeon 31, raid 8, category 30 (was dungeon 34, raid 5).
  **Molten Core stays `dungeon`**: 6 of its 7 quests are the Thorium Brotherhood's "Favor Amongst the
  Brotherhood" turn-ins and "Attunement to the Core", which Wowhead tags "dungeon" (they are done outside the
  raid). Its quests' labels follow their own tags (5 Dungeon, 1 Raid for 8578). Gnomeregan's one quest is 80325
  "The Mad King" (level 40, new in Forever), tagged raid by Wowhead.
- **Labels** (Alliance view, all 5,535 quests, chain label not counted): before this wave dungeon 510, raid 276,
  elite 0, PvP 0, world event 0; now **dungeon 582, raid 461, elite 330, PvP 126, world event 1**. Unchanged:
  breadcrumb 207, buyable 373, choice 516, class 1,023, escort 52, starts from an item 373, new 1,612,
  profession 236, repeatable 619, seasonal 7. Group: 0 (only the game knows sizes).
- **Required level 1**: a `classic` required level above 1 replaced by Wowhead's 1: **3 quests** (619 Enticing
  Negolash 35, 4295 Rocknot's Ale 42, 6846 Begin the Attack! 51). Of Wowhead's 4,799 quests of level 20 and above,
  **455 (9.5%)** carry required level 1, and QuestieDB already says 1 for **322** of them (127 are not in the
  snapshot); levels 20 to 59: 47 of 3,140 (1.5%); level 60: 408 of 1,659. Wowhead stores 0 (8 quests), not 1, where
  it has no number. So 1 is a value: **nothing changed**; the 3 stay at 1, origin `wowhead`.
- **Data size**: 4,624,208 bytes for all `Data*.lua` (**55% of 8 MB**): DataQuests 2,020,711, DataNpcs 1,763,480,
  DataObjects 409,978, DataItems 280,871, DataZones 52,354, DataChains 77,259 (goals session), DataMaps 19,555.
  Quests 5,535, NPCs 6,999, objects 1,027, items 3,826, zones 121, 0 cycles.

## Tests

```
luajit tests/lua/db_test.lua KoboldsCandle            # 209 checks (168 before): + overlay, origins, refresh, hubName
luajit tests/lua/labels_data_test.lua KoboldsCandle   # 54 checks (new): tag labels, zone kinds on the real data
python tests/py/test_import.py                        # 51 checks (new): reader, merge, conflict, suggestions,
                                                      #   idempotence, overlay as game (no sources/ needed)
python tests/py/test_data_roundtrip.py                # 34,907 checks (needs sources/)
python tests/py/test_wowhead.py                       # 18 tests, unchanged
python tools/build.py --test                          # everything
```

Last full run (with `sources/`, end of this session): **29 test files, 0 failed, 0 skipped**. No other session's
test pins a count this session changed: `real_mock.lua` gives the same states as in PLAN section 7 (Horde open 385,
locked 2,426, never 2,644; Alliance open 692), its checks are bounds. `goals_mock.lua` failed once while the goals
session was editing it and passed on the next run, with these files and with the wave-1 `DB.lua` / `Labels.lua`.

## Decisions taken where the plan was silent

1. Readings are kept per **client build and faction** (`"<build>|<side>"`), not per build alone: a Horde and an
   Alliance character see different givers for faction-split quests, which is not a conflict.
2. Inside one build and side the newer reading (`day`) wins field by field and the older fills what the newer
   lacks; a field where they differ is a conflict (kept, reported). Across builds the newest build's value wins,
   and a field the newest build did not read keeps an older build's game reading (`combined`).
3. **XP**: the quest window's XP is the reader's own (possibly reduced) amount, so `collect.quests[id].xp` is never
   laid over as the full XP and is left out of conflicts. Full XP comes only from a turn-in at or below the
   quest's level and below 60 (no rule reduces XP there); the newest such turn-in wins. The factor table uses all
   turn-ins below 60 against that full XP (or the shipped one); "measured" = 5 at one difference within 2% of their
   median (PLAN M3); nothing is applied to `Xp.FALLOFF`.
4. **Money** read in game is laid over as the quest's money (PLAN lists it as a hard fact).
5. A giver or ender the game names goes first in its kind's list; the shipped ones stay (QuestieDB may list
   several). It is laid over only the view of the reading's own faction.
6. The tag read in game is `tagName` lower-cased when it is one of 3.4's tag words; other tag names (e.g. "Group")
   are not tags. `elite = true` ships; `elite = false` is used live only (the packed format has no false).
7. A level read in game is not laid over a scaling quest (level -1).
8. **Positions** never change `spawns`: the game's place goes to the NPC / object field `seen` (newest quest reading
   naming it, else its last `npcs` reading), so the import's "more than 2 map units" check stays stable after a
   build.
9. **Hub names**: the nearest sub-zone text within 6 map units (the hub distance of M2); points come from
   `collect.npcs` and from quest giver / ender readings; empty texts are ignored.
10. **Prerequisite inference**: for each quest a giver offered, the latest offer of that giver before the first
    offer listing it (not listing it as available or active) opens a window; quests turned in inside it are
    candidates; across windows (one per giver) only candidates in every window remain; shipped prerequisites are
    "confirms", not suggestions. A quest ships `q.suggest` when 1 to 3 candidates remain. A level-up inside the
    window (turn-in levels crossing the quest's `minLevel`) is flagged. Turn-ins carry no character, so another
    character's turn-in in the window is noise (another reason they are only suggestions).
11. `edges` merge as the largest count any file reported, so a second import adds nothing (counts are not
    summed across files).
12. The import compares against the committed `KoboldsCandle/Data*.lua` (decoded in Python), so it works without
    `sources/`.
13. `make_data.py`'s budget total now counts every `Data*.lua` it does not write (DataMaps, DataChains), as
    `build.py` does.

## Assumptions not confirmed in game

- Wowhead's required level 1 is a real value (the counts above say so; 4295 Rocknot's Ale and 619 Enticing
  Negolash still need a look in game).
- Zul'Gurub and Ahn'Qiraj as raids, Gnomeregan as a raid (one quest, tagged raid: Forever may have made it a raid;
  not stated anywhere in PLAN), Molten Core as a dungeon zone, Alterac Valley as a raid and the other
  battlegrounds as dungeons (zone kinds have no "pvp").
- That `GetRewardMoney` in the quest window is the quest's money at every level (at 60 the game may add money in
  place of XP). A conflict will show it if two readings differ.
- That a turn-in at or below the quest's level gives the full XP on Forever.
- That `tagName` reads "Elite", "Dungeon", "Raid", "PvP", "World Event", "Legendary" in English clients.
- That the giver's place is within 2 map units of where the player stood (interaction range).

## Requests

- **Planning session**: (1) No new `.toc` line from this session (`DB.lua`, `Labels.lua` are already listed).
  (2) `tools/build.py` has a marked place right after the data step for `tools/chain_names.py` ("Steps after the
  data, in order"; a commented `step("chain names", ...)` line); the size check already counts `DataChains.lua`.
  (3) PLAN 3.4: the raid rule ("most of its quests carry Wowhead's tag raid, else questFlags 64"); quest fields
  `elite`, `groupSize` (game), `desc`, `giverAt`, `enderAt` (live only); NPC / object `seen = {map, x, y}`;
  `DB.hubName`, `DB.refresh([id])`, `DB.refreshHubs()`. PLAN 4.4: Elite / Group from the tag or the game,
  World event. (4) Owner to decide: battleground zones (Alterac Valley `raid`, Warsong Gulch and Arathi Basin
  `dungeon`) maybe a kind of their own; Molten Core's kind.
- **collect session**: none blocking. DB wires itself to `NS.Collect.onChange` and filters on `kind` as asked.
- **zones session**: `DB.hubName` answers within 6 map units of the hub's centre; the pane can show `q.giverAt`
  (where this player's game showed the giver) and `q.desc`; `q.src.<field> == "game"` marks what the game showed.
- **mapwidget session**: `collected/explored.json` keys are strings (`"1411"`); an NPC's `seen` is a place the
  game showed (not part of `spawns`).
- **goals session**: `Chains.reset()` is now called by `DB.refresh` only when a title changed.

## For PLAN section 7 (dated)

- 2026-11-15 (data2): Wowhead's tag decides raid zones: Zul'Gurub, Ahn'Qiraj and Gnomeregan (one quest, tagged
  raid) are now `raid`; Molten Core stays `dungeon` (6 of its 7 quests are Thorium Brotherhood turn-ins tagged
  dungeon). Zone kinds: zone 52, dungeon 31, raid 8, category 30.
- 2026-11-15 (data2): Wowhead's required level 1 is a value: 455 of its 4,799 quests of level 20 and above carry
  it, QuestieDB already says 1 for 322 of them, and Wowhead stores 0 where it has no number. Only 3 inherited
  levels became 1 (619, 4295, 6846). To check in game: 4295 Rocknot's Ale, 619 Enticing Negolash.
- 2026-11-15 (data2): labels from tags: Elite 330, PvP 126, Raid 461, Dungeon 582 (Alliance view).
- 2026-11-15 (data2): the import is built (`tools/import_collected.py`), the game overlay in the build and live in
  `DB.lua`; no saved file has been imported yet, `collected/` is empty and the data is unchanged by it.
- 2026-11-15 (data2): the complete `wowhead/quests.json` made the old data script crash (`starts` written with only
  some kinds); fixed. With it: 6,999 NPCs (+3), 1,027 objects (+1), 119 quests without a starter (was 126).

## CHANGELOG bullets

- Added: `tools/import_collected.py` folds the game's own readings from a saved file into `collected/` and writes
  suggestions (prerequisites, XP by level difference, giver positions, hub names, unknown quests) for review;
  the data build lays the hard facts over the shipped data as "game", and the addon shows a player's own readings
  at once, without waiting for an import.
- Changed: Raid and Dungeon labels and zone kinds now follow Wowhead's quest tags (Zul'Gurub and Ahn'Qiraj are
  raids), and quests get Elite, PvP and World event labels from the same tags.
- Fixed: the data build stopped with the complete Wowhead file; it now builds (3 more NPCs, 7 more quest givers).

## 2026-11-15, after the wave-2 merge: four follow-ups from the planning session

Files changed: `tools/make_data.py`, `KoboldsCandle/DB.lua`, the generated data, `tests/lua/db_test.lua` (218
checks). `python tools/build.py --test` (with `sources/`, chain names step included): **30 test files, 0 failed**.

1. **Reward item names.** Every item a quest rewards or offers as a choice is shipped. Items a quest also needs
   keep their full record; a reward-only item carries name and class, and `DB.item(id)` gives it empty
   `vendors` / `drops` / `objects` (shape unchanged). 2,882 reward and choice items: 157 were already shipped,
   2,705 added, **20 stay unnamed** (not in QuestieDB's item table; Wowhead's `quests.json` holds ids only), listed
   in the build report. Items 3,826 -> 6,531. DataItems 280,871 -> 387,745 bytes; **all `Data*.lua` 4,732,900 bytes,
   56% of 8 MB**.
2. **One home per quest.** Why: all 43 are one pattern, the library-book quests (78124 Nar'thalas Almanac ...
   79951, 78150 Friend of the Library, 79536 Greater Friend of the Library), which QuestieDB's faction-dependent
   fix files under Stormwind City (m1453) in the Alliance view and Undercity (m1458) in the Horde view, each with
   its own faction's librarian (211033 / 211022) plus the book object. Both homes are right, each for its own
   faction; one home for both would have put the Horde's library quests in Stormwind, which is the very symptom
   of item 3 (the troll's "41 open in Stormwind" were these quests, not quests without a giver faction). Fix:
   zone records carry `only` / `startsOnly` = `{questId: "A" | "H"}` for a quest only one view files there, and
   **`DB.zone(key, side)`** returns that faction's view: per view **0** quests are in two zones (before: 43;
   without a side the union is unchanged, still 43 listed in both). `q.home` already differed per view and is
   unchanged. **Request (zones, now, goals sessions)**: pass the faction to `DB.zone` where lists are counted or
   shown: `Model.lua` `Z(key)` (lines 18, 156 `zoneCount`, 194 `hubs`, 309, 516 `questRows`), `Now.lua` `Z` (36),
   `Counts.lua` `Z` (39), `QuestTable.lua` 411, `Chains.lua` 503; `env.side` there. Until then the counters still
   count those 43 twice. A zone with no such quest returns the same record with or without a side.
3. **A faction from the givers.** Rule as asked, with one addition: the side is set only when **both** faction
   views agree. Result: **A 1** (84151 An Earnest Proposition, level 60), **H 0**, origin `giver` (packed `n`, new
   in `DB.ORIGINS`; shown `~` by whoever reads `src`). 18 more quests pass the rule in one view each but each view's
   starter is its own faction's NPC (687 Theldurin the Lost, 737 Forbidden Knowledge, 1718 The Islander, 1947 and
   1953 the Marsh quests, 2861 Tabetha's Task, 5050, 7562, 8151, 8233, 8250, 8254, 8417, 8419, 78150, 79536, 82208,
   97286): open to both, so no side (setting "A" in the Alliance view and "H" in the Horde one would read as
   "Alliance only" wherever the default view is shown). Far from "hundreds of neutral quests", so it ships.
   `tests/lua/real_mock.lua` states: Horde locked 2,426 -> 2,425, never 2,644 -> 2,645 (84151); everything else and
   the Alliance counts unchanged.
4. **Continents as zones.** Eastern Kingdoms (m1415) holds 10 quests: Bodley's Dungeon Set 2 line (8961 Three
   Kings of Flame, 8962 to 8965 Components of Importance, 8985 to 8988 More Components of Importance, 8994 Final
   Preparations). They have no zone of their own (`zoneOrSort` empty), so the home is the giver's map: Bodley (16033)
   stands in area 10074, which QuestieDB's own `areaIdToUiMapIdOverride` maps to 1415, the continent. Azeroth (m947)
   lists 8598 "rAnS0m" in `startsHere`: its starter object 180652 Freshly Dug Dirt is in area 10089, mapped to 947.
   Left as they are (the page files them under Other).
- **`s0` (no zone recorded), for the record**: 198 quests; 150 start from an item, 41 have no starter, 6 an NPC, 1 an
  object. 149 are Craftsman's Writs (level 60, level needed 1), each started by its own writ item (e.g. 94004
  Elixir of Ogre's Strength from item 264011) and filed under no zone or sort in QuestieDB.

For PLAN section 7 (dated 2026-11-15, data2): the 43 library quests have one home per faction (Stormwind for the
Alliance, Undercity for the Horde) and `DB.zone(key, side)` lists them so; reward and choice items now carry
their names (20 of 2,882 not named by any source on disk); one quest (84151) gets a faction from its giver.
CHANGELOG: "Added: reward and choice item names (2,862 of 2,882) so rewards no longer read as item numbers.
Fixed: the 43 library quests are listed once per faction (Stormwind for the Alliance, Undercity for the Horde),
not in both capitals."
