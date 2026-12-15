# M0 data half: sources, dump, origins, data, DB.lua, build (data session, 2026-11-15)

Built by the data session. Files owned and written: `LICENSE`, `NOTICE.md`, `README.md`, `.gitignore` (unchanged:
it already ignored `sources/` and `tools/out/`), `seed/**`, `tools/setup_sources.py`, `tools/dump_questiedb.lua`,
`tools/origins.py`, `tools/make_data.py`, `tools/build.py`, `tools/build_report.txt`, `tools/out/**`,
`KoboldsCandle/DB.lua`, `KoboldsCandle/Data{Quests,Npcs,Objects,Items,Zones}.lua`, `tests/lua/db_test.lua`,
`tests/py/test_data_{roundtrip,crosscheck,size}.py`, this file. Nothing else was touched. Nothing committed.
Nothing seen in game.

## Result (QuestieDB 4dbb824, Questie da56b36, both pinned)

- `python tools/build.py --test`: 18 test files pass with `sources/` (13 Lua, 5 Python, the other sessions' tests
  included); without it (`CANDLE_SOURCES=<missing folder>`) 16 pass and 2 are skipped by name
  (`test_data_crosscheck.py`, `test_data_roundtrip.py`).
- **Quests**: 5,535 shipped (5,914 in QuestieDB, 379 blacklisted by Questie left out, 92 `HIDE_ON_MAP` kept).
  Horde view (side H or both): **3,546**, the seed's exact count; Alliance view: **3,846**. 69 quests have a
  separate Horde record (124 differ in the raw dump; the rest differ only in fields not shipped). 1,612 new in
  Forever (both factions).
- **NPCs 6,996** (of 15,564), **objects 1,026** (of 7,289), **items 3,826** (of 23,862): only those a quest names
  (starter, ender, objective, kill credit, drop source / vendor of an objective item, starting item, source and
  needed items). 121 zones and categories (52 zones, 34 dungeons, 5 raids, 30 categories).
- **Size**: 4,546,153 bytes for all `Data*.lua` incl. `DataMaps.lua` (54% of 8 MB): DataQuests 2.02 MB, DataNpcs
  1.76 MB, DataObjects 0.41 MB, DataItems 0.28 MB, DataZones 0.05 MB. No spawn thinning was needed.
- **Unmapped spawns**: 25 NPCs (25 points) and 2 objects (2 points), in areas 16611 Ruins of Lordaeron (14),
  16919 The Hall of Thanes (7), 2257 Deeprun Tram (3), 2917 Hall of Legends (2), 2918 Champions' Hall (1).
- **Cycles cut**: 0. No prerequisite cycle exists in the data (preAll / preAny / parent, both views).
- **Race- or class-keyed dynamic corrections not applied**: 8 (4 per faction), all class-keyed
  `nextQuestInChain` in `legacy/classicQuestFixes.lua` `LoadFactionFixes`: quests 8315 The Calling (both),
  8978 Return to Mokvar (H), 8977 Return to Deliana (A), 8998 / 8997 Back to the Beginning, 9015 The Challenge
  (both). None is race-keyed.
- **Missing** (shipped, after the Wowhead overlay): level 0 (2 scale, -1), required level 8 (all new in Forever),
  XP 722, objective text 568, starter 126; 198 quests have neither zone nor starter (home `s0`). QuestieDB alone:
  level 10, required level 237, XP 980.
- **Seed cross-check**: 3,544 of 3,546 (99.94%) have the same name, level and required level in QuestieDB's
  values; the 2 differences (97176, 99204) are quests QuestieDB has no name for. The Wowhead overlay then
  changed 339 of them (listed in `tools/out/crosscheck.txt`).
- **Wowhead overlay** (the hook ran: `wowhead/quests.json` exists): replaced 246, kept 331, differs 161 (listed
  in the report); 700 quests on Wowhead not in the snapshot (listed, not added). XP origin now: trace 3,546,
  wowhead 1,241, classic 26.
- Round trip: all 34,899 decoded records (quests, NPCs, objects, items per side, zones, cuts, meta) equal
  `tools/out/shipped.json`, with a negative control.

## Load order and .toc lines (for the planning session)

Before `Core.lua`, in this order (the data files must come before `DB.lua`: it decodes `DB.meta`, the zone list
and `DB.cuts` from `NS.Data.misc` at load):

```
DataQuests.lua
DataNpcs.lua
DataObjects.lua
DataItems.lua
DataZones.lua
DataMaps.lua
DB.lua
```

All are new files, so the game must be restarted. Each data file starts with `KoboldsCandleNS = KoboldsCandleNS
or {}` and fills `NS.Data.<table>`; nothing else is global.

## How to run

```
python tools/setup_sources.py            # sparse checkouts, pinned; sources/VERSIONS.json (owner said yes 2026-11-15)
python tools/build.py                    # dump (LuaJIT) -> origins -> make_reveal (if sources/dbc) -> data -> sizes
python tools/build.py --data             # only make_data.py from the existing dump
python tools/build.py --test             # + every test; --test --no-build runs only the tests
luajit tests/lua/db_test.lua KoboldsCandle          # 168 checks, committed data only
python tests/py/test_data_roundtrip.py              # needs: sources (tools/out/shipped.json)
python tests/py/test_data_crosscheck.py             # needs: sources
python tests/py/test_data_size.py
```

A test that needs `sources/` says `needs: sources` in its first five lines (`# needs: sources` /
`-- needs: sources`); `build.py` then skips it by name without them. `CANDLE_SOURCES=<folder>` points the build
at another sources folder (a missing one tests the no-sources path). `build.py` also runs
`tools/make_reveal.py` (no `--fetch`) when `sources/dbc/` exists, as the map session asked.

## Findings for PLAN.md section 7 (2026-11-15)

- **The dump ended on Way A** (QuestieDB's own emulator under LuaJIT, both factions, about 2 s each), with two
  LuaJIT-only workarounds in `tools/dump_questiedb.lua`: (1) LuaJIT allows 65,536 constants per function;
  `traces/foreverNpcTraces.lua` and the raw NPC payload exceed it. QuestieDB's source reader calls `loadstring`
  on the payload and **silently gets no NPCs** when it fails; the dump wraps `loadfile` / `loadstring` and splits
  the one big `return { ... }` into slices of 1,500 entries (later keys still win). (2) The sparse checkout has
  no `l10n/`; a missing l10n file loads as an empty chunk (English only). The sparse checkout also needs
  `data/_end.lua` (added to `setup_sources.py`).
- `LibQuestieDB.GetProvenance` answers the correction *owner* ("QuestieDB"), not the layer, so origins come from
  `tools/origins.py`'s static pass as planned. Layers applied in QuestieDB's order (`src/config.lua`): raw, legacy
  statics, generated base, traces, relation traces, authored statics, then all dynamics (legacy faction fixes
  last-but-one, Forever `LoadDynamic` last). A legacy faction fix therefore beats an authored static fix
  (origin `classic`). 31 layer tables read.
- QuestieDB objectives carry **no counts**: `objectives[i].n` is nil except for reputation (the value needed).
  Entry shape is `{id, text?, index}`; kill credit `{{npc ids}, baseId, text?, index}`; triggerEnd `{text,
  {[area] = {{x, y}}}}`.
- Fields 33, 34, 36 are single quest ids (u24): 25, 2 and 18 quests use them. `questMeta.lua`: 33 "must remain
  uncompleted", 34 "must be active or completed", 36 "temporarily disables this quest **while active**" (not a
  permanent lock-out; the logic session's notes already correct 4.1).
- QuestieDB's derived pass sets `requiredRaces` from the starter's faction when a quest has none (no layer file
  names it); such values get origin `classic` (shown `~`).
- Game race ids of the Skyborne races: 95 (Alliance) and 96 (Horde), from QuestieDB `enum/expansions.lua`
  `raceMaskById`; `DB.raceSet` maps them to 9 and 10.
- `requiredLevel` and `questLevel` 0 are read as "not known" (nil).

## Shape: what DB.lua returns beyond or around PLAN 3.4 (none of 3.4's shapes changed)

- `q.races` / `q.classes`: sets `{ [index] = true }` (races 1..10 in 2.1's order, classes = the game's class id);
  nil when there is no restriction or every race / class is allowed.
- Every list field is always a table (`{}` when empty): `needItems preAll preAny children group exclusive
  breadcrumbs opens suggest untilDone startingWith disabledBy ranks repReward objectives`, and `starts.npc /
  object / item`, `ends.npc / object`. Scalars are nil when absent. `untilDone`, `startingWith`, `disabledBy` are
  lists of one id.
- Two extra quest fields from the Wowhead overlay: `tag` ("elite" | "dungeon" | "raid" | ...) and `series`
  ({ids}); nil when Wowhead has none. `reward = { money, items = {{id, n}}, choices = {{id, n}} }` (lists always
  tables when `reward` exists).
- `q.src[field]`: origins for `name level minLevel maxLevel races side classes starts ends zone sort home text
  objectives ...`; `xp` uses `xpSrc`. Fields with a value and no layer naming them get `classic`.
- `DB.quest(id)` without a side gives the Alliance view. `DB.npc / object / item(id [, side])` take an optional
  side (the same two-view rule; only a handful differ).
- NPC `side` keeps QuestieDB's `friendlyToFaction`: "A", "H", **"AH"** (friendly to both) or nil (hostile to
  both).
- `DB.zone(key)` lists the quests of **both** faction views; a quest whose home differs by faction is in both
  zones. Zone records also carry `group` ("class" | "profession" | "seasonal" | "pvp") on categories. A new key
  **`s0`** ("No zone recorded", kind category) holds the 198 quests with neither a zone nor a placed starter.
  Raid rule as written in 3.4: Naxxramas, AQ20, Onyxia's Lair, BWL come out `raid`; Molten Core and Zul'Gurub
  come out `dungeon` because most of their quests lack questFlags 64.
- `DB.cuts` entries are `{from, to, [1] = from, [2] = to}`.
- Also: `DB.raceSet(gameRaceId)` / `DB.classSet(gameClassId)` (aliases `raceIndex` / `classIndex`),
  `DB.faction(id)`, `DB.skillName(id)`, `DB.sortGroup(sort)`, `DB.decode(str)`, `DB.reset()`,
  `DB.QUEST_FIELDS` and the other field lists. Not provided: `DB.chainName` / `chainNames` (M6), `DB.hubName`
  (M3), `q.elite` / `q.groupSize` (the collector, M3; Wowhead's `tag` exists now).
- Files in `sources/dump/`: `<side>/{quests,npcs,objects,items}.jsonl` (one `[id, [fields]]` per line, `false` =
  nil), `zones.json`, `xp.json`, `info.json`, and `origins.json`. PLAN M0 step 3 wrote `.json`; these are JSON lines
  per side.

## Assumptions not confirmed

- Faction and skill names are QuestieDB's enum constant names title-cased ("Thunder Bluff", "Darkspear Trolls");
  some may not read as the game names them. Zone names come from Questie's lookup, then the zone enum
  ("Onyxias Lair" has no apostrophe: enum fallback).
- A quest's zone folds sub-zones into their parent (`subZoneToParentZone`); spawn coordinates are never folded
  (they are on their own area's map; an area with no map goes to `unmapped`).
- `home` falls back to the map where the first starter NPC (else object) has most spawns, then `s0`.
  `startsHere` uses each starter's main map.
- Objective text: `$B` becomes a line break; other `$` tokens are left as they are.
- Hidden objectives (`extraObjectives`, 93 quests) and the coordinates of area triggers are not shipped (M8 may
  want them: add them in `make_data.py`, not by hand).
- The data files are tested under LuaJIT only; the game's Lua 5.1 allows more constants per function, and each
  slice function holds at most 4,000 entries. Not loaded in game yet.
- `DB.reset()` clears quest and zone caches, not the NPC / object / item caches (nothing changes those yet).

## For other sessions

- **Planning session**: add the `.toc` lines above; record the findings above in PLAN section 7; consider adding
  `tag`, `series`, zone `group`, NPC side "AH" and the `s0` key to 3.4. Suggested CHANGELOG bullets: "Added: quest
  data snapshot from QuestieDB 4dbb824 (5,535 quests, 6,996 NPCs, 1,026 objects, 3,826 items, 4.5 MB) with
  per-field origins and faction views; `NS.DB` reader; `tools/build.py` build and test runner; LICENSE (GPLv3),
  NOTICE, README."
- **Wowhead session**: the hook calls `W.load()` once and `W.overlay(q, q['src'], facts.get(id))` for every quest
  of both faction views, before cycles and the reverse index; only the Alliance view's report lines are kept.
  Worth a look: it replaced some `classic` required levels with 1 (4295 Rocknot's Ale 42 -> 1, 619 Enticing
  Negolash 35 -> 1), and filled level for quests with none.
- **Logic session**: `q.preAll` keeps QuestieDB's sign (2 negative ids in the data); `opens` and the cycle check
  use the absolute id.
- **Owner**: whether to move both sources to master HEAD (`python tools/setup_sources.py --latest`, a fetch) now
  that M0's tests pass on the pinned commits.
