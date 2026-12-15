# Collect session (second wave, M3 game side): notes, 2026-11-15

**M1-055 (2026-12-13), the collecting nothing read, removed:** in `Collect.lua` the zone-to-zone moves (`collect.edges`), the escort walk recorder (`collect.trails`, `notes/trail.md`), `/candle collect` with its chat line per reading (`settings.collectChat`), the summary and the Data card; the readings themselves (quests, givers, offers, turn-ins, explored pieces, flight points) record silently as before. `Survey.lua` (`/candle survey`, `survey map`, `collect.survey`) and `TerrainProbe.lua` were deleted, with the dungeon probe, `/candle icons`, `/candle look parts`, `/candle lang` and the status words (view, map debug, quest, people, mini, level, find, settings, keys, tips). At load `Core.lua` drops `collect.survey`, `collect.look`, `collect.wikiProbe` and `settings.collectChat` (`NS.DEAD_KEYS`); `collect.edges` and `collect.trails` stay in the file because kobold-db's `build/quests/import_collected.py` reads them.

Built `KoboldsCandle/Collect.lua`, the quiet always-on collector. **Nothing here has been seen in game**; every
test is off-game, against the stand-in client. Nothing committed.

## What was built

| File | Change |
|---|---|
| `KoboldsCandle/Collect.lua` (new) | `NS.Collect`: the collector, `/candle collect`, the Settings "Data" card. |
| `KoboldsCandle/Game.lua` | `Game.noteTaxi(ids [, charKey])`: flight points the character knows -> `chars[key].taxi` (Game owns `chars`). |
| `KoboldsCandle/Survey.lua` | 7 more names in the existence check, all probed by the collector and not named in PLAN 2.3: `GetNumAvailableQuests`, `GetAvailableTitle`, `GetNumActiveQuests`, `GetActiveTitle`, `GetQuestItemLink`, `C_Item.GetItemIDByGUID`, `GetTaxiMapID`. |
| `tests/lua/client.lua` | Grown (everything existing kept): `state.npc` (UnitGUID / UnitName for "npc" and "questnpc"), `state.window` (the QuestFrame globals), `state.greeting` and the greeting globals, `GetQuestItemInfo` (6 returns) and `GetQuestItemLink`, `state.onTaxi`, `GetTaxiMapID`, `C_Item.GetItemIDByGUID`, reward spells and objectives per quest, `client.guid(kind, id)`. Documented in its header. |
| `tests/lua/collect_mock.lua` (new) | 10,027 checks. |
| `tests/lua/game_mock.lua` | +6 checks for `noteTaxi` (170). |

What it records (all into `KoboldsCandleDB.collect`, PLAN 3.6 shapes):
- `QUEST_DETAIL` / `QUEST_PROGRESS` / `QUEST_COMPLETE`: quest id (`GetQuestID`), title, description and objective
  text (detail only), XP, money, reward items, choice items (detail and reward window), reward spells; by id:
  title, difficulty level, tag, type, objectives, group size (in the log). Detail = giver, progress / reward
  window = ender: key from `UnitGUID("npc")` then `"questnpc"`, the player's map and position, `GetSubZoneText()`.
  The NPC or object goes to `npcs`. A detail window from an NPC or object is also an offer (see decisions).
- `QUEST_ACCEPTED`: tag, group size, difficulty level, objectives, title and level from the log entry, XP and
  money from `GetQuestLogRewardXP/Money(id)` when nothing gave them yet. The accept time and level are kept in
  memory for the turn in (3.6 has no field for them).
- `QUEST_TURNED_IN (questID, xpReward, moneyReward)`: a `turnins` line; the ender from the last progress /
  reward window of that quest (10 minutes), else whoever is in front of the player.
- `GOSSIP_SHOW` (`C_GossipInfo.GetAvailableQuests` / `GetActiveQuests`) and `QUEST_GREETING`
  (`GetAvailableQuestInfo(i)` 5th return, `GetActiveQuestID(i)`): an `offers` line, the giver in `npcs`, the giver
  and place on every available quest's record.
- Any quest id `NS.DB.quest(id, side)` returns nil for goes to `collect.unknown` with everything read.
- Explored pieces of the current map (and its zone, for a micro map) 2 s after login and every zone change;
  zone-to-zone moves on foot into `edges`; flight points of the zone and continent maps into `collect.taxi`, and
  at the flight master the character's known nodes into `chars[key].taxi` through `Game.noteTaxi`.
- Interface: `NS.Collect.unknownIn(zoneKey)`, `NS.Collect.summary()` (rows `{ key, left, right }`),
  `NS.Collect.onChange(fn)`: `fn(questId, kind, key)`, questId = the quest id for kind quest | unknown | turnin,
  nil for offer | npc | explored | edge | taxi (so DB.lua's `function(id)` gets a quest id or nil); key = what
  changed (giver key, uiMapID, "from>to"). Extras: `writable()`, `parseGUID`, `zoneOf`, `where`, `known`, `pieceText`, `acceptedId`, `dataCard`.
- `/candle collect` prints the summary and how to send the file; `/candle collect chat on|off`
  (`settings.collectChat`, default off) prints "collected: ..." per reading.
- Settings "Data" card (key `data`, order 80) through `NS.addSettingsCard`, registered in `NS.onStart` (the shell
  loads after Collect.lua); its `rows` are the summary, so `/candle print` on Settings shows them.
- **`/candle mine` is not built**: it depends on U2, which the survey has not answered (PLAN M3 says to build it
  only if U2 says quests can be read without being in the log).

## .toc

One new line, `Collect.lua`, after `Game.lua` (and after `Goals.lua` / `Counts.lua` if they are there, as PLAN
5b's order says) and before `Survey.lua`. A new file: the game must be restarted. Checked off-game: the current
`.toc` with `Collect.lua` inserted after `Game.lua` loads, logs in, runs `/candle collect`, `/candle tab
settings`, `/candle print` (the Data card's rows appear) and reloads with no error.

## Tests

```
luajit tests/lua/collect_mock.lua KoboldsCandle      # 10,027 checks
luajit tests/lua/game_mock.lua KoboldsCandle         # 170
luajit tests/lua/survey_mock.lua KoboldsCandle       # 558 (530 + the 7 new names removed in turn)
luajit tests/lua/core_mock.lua KoboldsCandle         # 93, unchanged
luajit tests/lua/noauto_test.lua KoboldsCandle       # every addon file, Collect.lua clean
python tools/build.py --test --no-build              # 25 test files, 0 failed, 0 skipped (at the end of this session)
```
`collect_mock` covers: every event with a documented-shape payload; the accept event in both forms; items from
the item, from its GUID, from DB; a player-shared quest; caps (2,000 / 3,000, an over-long saved list cut at
load); 4 corrupt saved tables and a newer one; 56 calls / namespaces removed in turn and 11 events refused in
turn (no error, nothing printed, shapes still exact, what survives checked for several); no DB; a quest moving
from `unknown` to `quests`; chat lines off and on; a reload; the Data card without the kit and with the real
shell; the real `DB.lua` + `Data*.lua` (788 known, a made-up id unknown); every saved record checked field by
field against PLAN 3.6 (names, types, string patterns, no extra `collect` keys). `CANDLE_SAVED=<file>` also runs
the events over a real saved file.

I ran `build.py --test --no-build` rather than a full build: the generated data belongs to the data2 session,
which is changing the build at the same time.

## Decisions where the plan was silent (also told to data2 in the shared notes folder)

- `build` (record and `collect.build`) = the client build **as a number** (`GetBuildInfo`'s 2nd return).
- `time` = `time()`; `day` = floor(time / 86400); seconds since accept from `GetTime()`, rounded.
- Coordinates 0 to 100 on that uiMapID's map (as `DB.npc().spawns`), 2 decimals; in strings "45.2", trailing zeros
  cut. On a micro map (type 5 / 6, a cave) the zone above is used when the zone gives a position.
- `objs` entries are positional `{ text, kind, n }` (`kind` = the objective's `type`, `n` = `numRequired`).
- In a quest record an absent field = not read; `""` = read and empty (no reward items). In a `;` string an empty
  field = not known (a turn-in without an accept this session ends in `;`; an offer without a giver has `;;`).
- `;`, `,`, `|` and line breaks in names and sub-zones (inside strings) become a space. Description and objective
  text are kept as the game gave them (table form), cut at 2,000 characters.
- Fields are laid over the older reading: a field not read this time keeps the older value; newest wins.
- A detail window opened straight from an NPC or object (no gossip) is written as an offer of that one quest,
  unless a gossip / greeting offer by the same giver in the last minute already listed it. The same giver
  showing the same lists again within a minute is not a new offer.
- Gossip writes the giver and place on every **available** quest's record; active quests in gossip only go into
  the offer line (and `unknown` when DB lacks them), because "active at this NPC" is not proof it is the ender.
- `elite = false` is written only when the quest is in the log and `GetQuestTagInfo` returned nothing.
- Group size only for a quest in the log.
- Item-started quests: giver `"i:<id>"` from `QUEST_DETAIL`'s argument, else `C_Item.GetItemIDByGUID`, else the
  only starting item DB lists; no place is recorded for an item or a player.
- `collect.taxi` holds **every** node the client lists (a node's place is a fact whether known or not); known
  nodes go to `chars[key].taxi` only while the flight map is open (U5), and are never removed. A reading on a
  zone map is not replaced by one from a continent.
- `edges`: zones are compared after folding dungeon / micro / orphan maps into their zone; not counted on a
  taxi, nor within 5 s of a loading screen (`PLAYER_ENTERING_WORLD`).
- A quest DB lacks goes to `unknown`, not `quests`; without DB it goes to `quests` (cannot tell). A quest in
  `unknown` that DB later has moves to `quests` with its old reading on its next reading.
- A `collect` table whose `v` is newer than 1 is left alone: the collector writes nothing and the summary says so.
- Corrupt parts are healed once a session (wrong types dropped; turnins / offers / explored strings that do not
  look like their line dropped; duplicate pieces removed; lists cut to their cap).

## Assumptions not confirmed in game (the survey and a session of play will tell)

- That `QUEST_DETAIL`, `QUEST_PROGRESS`, `QUEST_COMPLETE`, `QUEST_GREETING`, `GOSSIP_SHOW`, `TAXIMAP_OPENED`,
  `ZONE_CHANGED` fire on Forever as on Blizzard's documented client, and that `GetQuestID()` names the window's
  quest at all three window events.
- `QUEST_DETAIL`'s first argument is the starting item's id for an item quest (modern client); `QUEST_ACCEPTED`
  is `(questID)` or `(questLogIndex, questID)` (both read).
- GUIDs are in the modern format `Creature-0-server-instance-zone-<npcID>-spawn` (`GameObject-...`, `Item-...`,
  `Player-...`), and `UnitGUID("npc")` / `"questnpc"` name the quest giver or object while its window is open.
- U1: the reward globals (`GetRewardXP`, `GetRewardMoney`, `GetNumQuestRewards`, `GetNumQuestChoices`,
  `GetQuestText`, `GetObjectiveText`, `GetQuestLogRewardXP/Money(id)`) exist and read the open window;
  `GetQuestItemInfo(kind, i)`'s 6th return is the item id (else `GetQuestItemLink`, not in 2.3, is parsed).
- `C_QuestInfoSystem.GetQuestRewardSpells(id)` returns a list of spell ids.
- `C_GossipInfo` entries carry `questID`, `title`, `questLevel` (2.3 says so); the greeting window's
  `GetAvailableQuestInfo(i)` returns `isTrivial, frequency, isRepeatable, isLegendary, questID`;
  `GetNumAvailableQuests`, `GetNumActiveQuests`, `GetAvailableTitle`, `GetActiveTitle` exist (not in 2.3;
  without them the list is read until an id is missing, with no titles).
- U4: `GetExploredMapTextures` entries have `textureWidth`, `textureHeight`, `offsetX`, `offsetY`, `fileDataIDs`;
  newly explored pieces are there 2 s after `ZONE_CHANGED`.
- U5: `GetTaxiNodesForMap` nodes have `nodeID`, `name`, `position` (0 to 1), `isUndiscovered`; `GetAllTaxiNodes`
  `state` follows `Enum.FlightPathState` (0 current, 1 reachable, 2 unreachable); `GetTaxiMapID` (not in 2.3).
- Map types follow `Enum.UIMapType` (2 continent, 3 zone, 4 dungeon, 5 micro, 6 orphan);
  `GetPlayerMapPosition` on the parent zone works while in a micro map.
- `UnitOnTaxi("player")` is true while flying; a hearthstone or portal inside a continent (no loading screen) is
  **not** told apart from walking and would add a false edge: the import should treat a link seen once with care.
- `C_Item.GetItemIDByGUID` (not in 2.3) exists.
- `time()` and `date()` exist in the game's Lua (they do on every client; not in 2.3).

## Requests for other sessions

- **Planning**: the `.toc` line above. PLAN 3.6 could say what this file chose (build as a number, coordinate
  units, positional `objs`, "" vs absent); copy from "Decisions" if you agree.
- **data2 (DB.lua, import)**: `DB.quest(id, side)` must return nil for an id that is only in
  `collect.unknown` (if it ever builds records from `unknown`, the collector would move those to `quests`). To
  refresh the overlay after a reading, `NS.Collect.onChange(fn)` calls `fn(questId, kind, key)`: your current
  `function(id)` gets the quest id for quest / unknown / turn-in readings and **nil for the others** (offers, NPCs,
  map pieces, moves, flight points), which your code reads as "refresh everything": filter on the second argument
  (`kind`) to skip those. The string
  forms and decisions are in the shared notes folder (`collect.md`) and above.
- **zones (PageZones)**: the "Unlisted" section reads `NS.Collect.unknownIn(zoneKey)`; it matches a zone by
  `"m<uiMapID>"`, by a number, or by `DB.zone(key).map`, and folds micro maps into their zone.
- **now (PageSettings)**: the Data card is registered under key `data`, order 80; nothing else needed.

## Findings for PLAN section 7 (dated)

- 2026-11-15: M3 game side built (`Collect.lua`), tested off-game only: collect_mock 10,027 checks, game_mock 170,
  survey_mock 558, full suite 25 files 0 failed. **Not seen in game.** `/candle mine` not built (U2 open).
- 2026-11-15: the collector is the first to need `GetQuestItemLink`, `C_Item.GetItemIDByGUID`, `GetTaxiMapID` and
  the greeting window's count / title globals; the survey now records whether they exist.

## What the owner should do in game

1. Install with the new `.toc` line and **restart the game** (new file).
2. Play normally for a session: talk to a few quest givers (one with several quests, one with a single quest),
   accept two or three quests, turn one in, open a quest board or an item that starts a quest if one comes up,
   open a flight master's map, walk from one zone into the next, and take one flight.
3. `/candle collect` and say whether the counts look right (quests read, offers, turn-ins, flight points, map
   pieces, zone moves). `/candle collect chat on` shows each reading as it happens if something looks off.
4. `/reload` (the game writes the file then) and send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua`.
   The builder then checks the real payloads against the stand-in, fixes the stand-in first, and checks that a
   flight or hearthstone did not add a false zone move.

## For CHANGELOG.md

- Added: a quiet collector that records what your game shows about quests (givers and where they stand,
  rewards, XP at turn-in, which quests a giver offers), explored map pieces, zone crossings on foot and flight
  points, to correct and complete Candle's data.
- Added: `/candle collect` (what has been collected, how to send the file; `chat on|off` for a line per
  reading) and a Data card on the Settings page.
- Added: the survey also checks the greeting window's, item link and flight map calls the collector uses.
