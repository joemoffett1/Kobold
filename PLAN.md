# Kobold's Candle: build plan

Written 2026-11-15 from the owner's answers to the grilling list. This file is the whole brief: a builder who
has read only this file and `CLAUDE.md` beside it should be able to build each milestone without asking.

Kobold's Candle is a World of Warcraft addon for **WoW Forever** (client 1.60.1, interface 16001). It is a
**quest reference**: every quest in every zone, what each one needs before you can take it, what it gives, where
its people stand, and what this character has already done. It shows; it never plays for you.

---

## 1. What the owner decided

| Topic | Decision |
|---|---|
| Name | Kobold's Candle. Its own addon and its own repo. Spelt Kebold until 2026-12-13, when the owner had the spelling corrected everywhere (ticket M1-054); the saved table carries over from the old name by itself. |
| Audience | Shared from day one: both factions, any realm, nothing tied to the owner's saved data. English only. |
| Scope | Every quest that exists: zone, dungeon, raid, class, profession, repeatable, seasonal, Crafting, Camping. |
| Feel | A resource, not a guide. **No automation** (no auto accept, turn in, track, or waypoint), **no arrow**, no route forced on the player. Players plan their own journey. |
| Nothing hidden | No quest is hidden by default. Colour says the state: **red = you cannot take it**, **grey = gives no XP**, as the game does. Filters exist but start open. |
| Data | A snapshot of QuestieDB's Forever data built by a script and shipped inside the addon (one folder to install). GPLv3, source public. What QuestieDB lacks (reward items, money, XP gaps, tags) comes from **Wowhead's Forever quest pages**, fetched off-game (M1b). **The data must be complete without anyone having to play the quests** (owner, 2026-11-15); what the game shows only confirms and corrects it. |
| Trust | The game beats every source. Anything not seen in Forever is marked `~`. |
| Collector | Silent, always on: records what the game shows on accept and turn in. An import script folds saved files back into the shipped data. |
| Prerequisites | Shown in the quest's details: level needed, XP at every level bracket, quests needed first. Inferred ones are suggestions only. Unknown ones say "requirements not known", never "available". |
| Completion | Read from the game per character, saved, viewable for the account's other characters. Manual "done" / "ignore" marks. |
| Labels | Every quest carries type labels, several at once: dungeon, raid, elite, group, class, profession, repeatable, seasonal, breadcrumb, exclusive, buyable, chain, new in Forever. Each label explains itself in a tooltip. |
| Zones | The centre of the addon: an interactive map inside Candle's own window (click a zone, no fog: the map is drawn fully explored, see M5), the zone's quest givers, a table of its quests with XP and rewards, a done / total counter like a collection log. |
| Pins | Only on request ("Pin on map"). Candle's own pin art, several at once, a legend. |
| Chains | Full chain back to its root, forward view ("this unlocks"), named chains, a goal you can pin, and a web view of how quests connect. |
| Travel | Text directions from known zone links, boats and zeppelins. No arrow. |
| Later, research first | Where objectives are, NPC and mob pictures, "I want X XP" planner. |
| Not wanted | A web page. Lines in tooltips or on Blizzard's map beyond requested pins. |
| Window (2026-11-16, 17) | The first look ("the style from kebolds shiny") is not wanted: "a more modern style with a nice visual map". **All three layouts as views of one window** (Map, Table as a query table, Both); the look test has the go-ahead. `notes/ui-proposal.md`. **After seeing the look test in game (2026-11-17)**: "I dont really like this look very much"; the quest detail box should follow the game's own quest page, as a Dungeon Journal addon he showed does (parchment, Objective / Starts at / Turn in / Rewards, reward item buttons); finer details in a detailed view and in the table; "Lets go back to the drawing board ... Can start from scratch on the UI if needed." `notes/ui-proposal-v2.md`, waiting for his answers. |
| Labels (2026-11-16) | The objective type is a label; reputation is not (it is a field to query); "Ends in another zone" and "Returns" are labels. |
| Zone records (2026-11-16) | Quest lists do not belong in a zone record; the link goes from the quest. Zones get "Quests to consider" as a table of its own (`notes/quests-to-consider.md`, a proposal). |
| Drop chances (2026-11-16) | Wanted per monster for items. |
| The game first (2026-11-16) | "When data is from the game its never wrong so if we can get data from the game reliably i'd want to do so for most cases." |
| Kobold DB (2026-11-17) | One shared database for every Kobold addon, each using its own part, so nothing is gathered twice: "gather everything we can think we'd need and organize it in a nice way that all of our addons could call from". `notes/kobold-db-proposal.md` is the proposed structure, waiting for the owner's answers. The data rework keeps it in mind. **Decided the same day**: the shipped database holds ONE value per fact, "the source of truth" (the workshop may keep every source's value); when the game differs the addon updates to the game's value and notes it in the addon until a database release carries it; everything that can come from the game must, including sweeps that only confirm what is already shipped; a reverse lookup is an index, not a table. |
| Outside tables (2026-11-17) | "I am ok with downloading table data from sources we can trust to be reliable and use it in our db." wago.tools' client tables are fetched by `tools/fetch_dbc.py`. |

Runs beside Questie (the owner runs it and it works on Forever). Candle does not depend on it or on QuestieDB at
runtime.

---

## 2. Facts established (and where each came from)

### 2.1 The data source: QuestieDB (`github.com/Questie/QuestieDB`, branch `master`, GPLv3)

- Forever raw files in `data/Forever/`: `foreverQuestDB.lua` 1.06 MB, `foreverNpcDB.lua` 2.03 MB,
  `foreverObjectDB.lua` 1.01 MB, `foreverItemDB.lua` 2.18 MB. Each is a header (`QuestieDB.questKeys = {...}`)
  then **a long-bracket string** `QuestieDB.questData = [[return { [id] = {...}, ... }]]`, one row per line.
- Layers applied on top, in this order: raw base, `src/corrections/Forever/legacy/*` (inherited Classic fixes),
  `generated/foreverBase*.lua`, `traces/forever*Traces.lua` (from 206,378 player trace files),
  `traces/foreverQuestRelationTraces.lua`, authored `forever*Fixes.lua` `Load()`, then `LoadDynamic()` (chosen by
  faction, race or class).
- **Quest fields (36)**: name 1, startedBy 2 `{npcIds, objectIds, itemIds}`, finishedBy 3 `{npcIds, objectIds}`,
  requiredLevel 4, questLevel 5, requiredRaces 6, requiredClasses 7, objectivesText 8, triggerEnd 9,
  objectives 10 (creature, object, item, reputation, kill credit, spell), sourceItemId 11, preQuestGroup 12
  (all of), preQuestSingle 13 (one of), childQuests 14, inGroupWith 15, exclusiveTo 16, zoneOrSort 17 (positive
  = area id, negative = quest sort), requiredSkill 18 `{skillId, value}`, requiredMinRep 19, requiredMaxRep 20
  `{factionId, value}`, requiredSourceItems 21, nextQuestInChain 22, questFlags 23, specialFlags 24
  (1 = repeatable), parentQuest 25, reputationReward 26, breadcrumbForQuestId 27, breadcrumbs 28,
  extraObjectives 29, requiredSpell 30, requiredSpecialization 31, requiredMaxLevel 32,
  availableUntilCompleted 33, availableStartingWith 34, requiredRanks 35, disabledByQuest 36.
  The authority for meanings is `src/meta/questMeta.lua` (read its comments before using a field).
- **NPC fields (15)**: name 1, minLevel 4, maxLevel 5, rank 6, spawns 7 `{[areaId] = {{x, y}, ...}}` (x, y in
  0 to 100 on that area's map), waypoints 8, zoneID 9, questStarts 10, questEnds 11, factionID 12,
  friendlyToFaction 13 ("A", "H", "AH", nil), subName 14, npcFlags 15.
  **Object fields (7)**: name, questStarts, questEnds, spawns, zoneID, factionID, waypoints.
  **Item fields (16)**: name, npcDrops, objectDrops, itemDrops, startQuest, questRewards, flags, foodType,
  itemLevel, requiredLevel, ammoType, class, subClass, vendors, relatedQuests, teachesSpell.
- **Not in QuestieDB**: reward items, reward money, the long quest description, elite / group / dungeon tags.
- Support tables in `support/Forever/`: `Zones/areaIdToUiMapId.lua` (area id to UiMapID, with overrides),
  `Zones/uiMapIdToAreaId.lua`, `Zones/subZoneToParentZone.lua`, `Zones/dungeons.lua` (instance, name, parent
  zone, entrance coordinates), `QuestXP/xpDB-classic.lua` then `QuestXP/xpDB-traces.lua`
  (`[questId] = {questLevel, xp}`, traces override), `DropTables/`, `FactionTemplates/`.
- Enums in `src/corrections/enum/`: `quests.lua` (questFlags: RAID 64, DAILY 4096, WEEKLY 32768, MONTHLY 65536;
  specialFlags REPEATABLE 1; sortKeys for class, profession, holiday, and Forever's NIGHT_ELF -676, CAMPING -666,
  THE_HIGH_ORDER -660), `zones.lua`, `expansions.lua` (race masks incl. Skyborne), `factions.lua`,
  `professions.lua`.
- Race bits: Human 1, Orc 2, Dwarf 4, Night Elf 8, Undead 16, Tauren 32, Gnome 64, Troll 128,
  Skyborne Alliance 4294967296, Skyborne Horde 8589934592. Class bits: Warrior 1, Paladin 2, Hunter 4, Rogue 8,
  Priest 16, Shaman 64, Mage 128, Warlock 256, Druid 1024. 0 means no restriction.
- Forever-new maps: 2482 Mount Hyjal (area 616), 2521 Zephras Isle (16593), 2524 Darkspear Islands (16606),
  2548 Riverglades (16591), 2652 Shen'dralas (16651). Examples of old ones: 1411 Durotar (14), 1426 Dun Morogh
  (1), 1453 Stormwind (1519).
- The repo has its own emulator and offline commands (`./questiedb.sh generate|check Forever`,
  `lua5.1 test.lua --flavor=Forever`) that load the Forever flavour under plain Lua 5.1.
- Releases every day or two (1.0.13 on 8 Nov to 1.1.1 on 14 Nov 2026).
- Its docs say Forever is **incomplete**: objectives, restrictions and placement of new content are still being
  filled in. Treat every inherited value as unconfirmed.
- **Licence**: `LICENSE.md` says the Questie team is fine with copying under GPLv3 terms but "can not promise all
  contributors are", and that the permission does not cover the Questie name and logo. So: Candle is GPLv3,
  credits QuestieDB and Questie with the commits used, and never uses the Questie name or logo as its own.
  No AI-tool restriction is stated in either repo's `AGENTS.md`.

### 2.2 The seed zip (`../wow-forever-quest-data.zip`)

A Horde-only flat table made for an XP page: 3,546 quests, 113 zones and categories, 1,063 new in Forever, 755
without XP, 412 without objective text, 229 without a required level. No prerequisites, givers or coordinates.
Useful parts: `scripts/build_forever_csv.py` (a working static Lua-table parser and the layer order, Horde
only, 11 quest fields), the XP table handling, the "buyable" rule, and the CSV as a cross-check.

### 2.3 The game client (Blizzard's own UI source, `github.com/Gethe/wow-ui-source` branch `forever`, 1.60.1.70938)

Documented there, so they exist on Forever:

- `C_QuestLog`: `GetAllCompletedQuestIDs()`, `IsQuestFlaggedCompleted(id)`, `GetNumQuestLogEntries()`,
  `GetInfo(index)`, `GetQuestIDForLogIndex`, `GetLogIndexForQuestID`, `IsOnQuest(id)`, `IsComplete(id)`,
  `ReadyForTurnIn(id)`, `IsFailed`, `GetQuestObjectives(id)`, `GetTitleForQuestID(id)`,
  `RequestLoadQuestByID(id)`, `GetQuestDifficultyLevel(id)`, `GetQuestTagInfo(id)` (tagName, tagID, isElite),
  `GetQuestType(id)`, `GetSuggestedGroupSize`, `IsRepeatableQuest(id)`, `IsQuestTrivial(id)`,
  `GetTrivialRange()`, `GetRequiredMoney`.
- Events: `QUEST_ACCEPTED`, `QUEST_TURNED_IN` (**questID, xpReward, moneyReward**), `QUEST_REMOVED`,
  `QUEST_DETAIL`, `QUEST_COMPLETE`, `QUEST_PROGRESS`, `QUEST_GREETING`, `QUEST_FINISHED`, `QUEST_LOG_UPDATE`,
  `QUEST_DATA_LOAD_RESULT`.
- `C_GossipInfo.GetAvailableQuests()` / `GetActiveQuests()`: title, questLevel, isTrivial, repeatable, questID.
- `C_Map`: `GetMapInfo`, `GetMapChildrenInfo`, `GetMapRectOnMap`, `GetMapArtLayers`, `GetMapArtLayerTextures`,
  `GetMapArtID`, `GetBestMapForUnit`, `GetPlayerMapPosition`, `GetMapInfoAtPosition`,
  `GetMapHighlightInfoAtPosition`, `GetAreaInfo`, `GetWorldPosFromMapPos`, `GetMapPosFromWorldPos`,
  `SetUserWaypoint`, `ClearUserWaypoint`, `GetMapLinksForMap`.
- `C_MapExplorationInfo.GetExploredMapTextures(mapID)`: used by Blizzard's own map; each entry has
  textureWidth, textureHeight, offsetX, offsetY, fileDataIDs.
- `C_TaxiMap.GetTaxiNodesForMap(mapID)` (nodeID, position, name, faction, **isUndiscovered**),
  `GetAllTaxiNodes(mapID)` (state Current / Reachable / Unreachable), `TAXIMAP_OPENED`.
- `C_QuestInfoSystem.GetQuestRewardSpells(id)`.
- The quest giver window is `QuestFrame` and uses the globals `GetQuestID`, `GetTitleText`, `GetQuestItemInfo`,
  `GetNumQuestChoices`, `GetNumQuestItems`, `GetQuestMoneyToGet`, `GetAvailableQuestInfo`, `GetActiveQuestID`.
- The quest log is the modern one inside the world map (`QuestMapFrame`); there is no classic `QuestLogFrame`.
  `WorldMapFrame` is a `MapCanvasMixin` with data providers and pins.
- Questie tells Forever apart by `interface >= 16000 and < 17000` (the project id is shared with Retail), and
  notes that skills are read through `C_SkillInfo` on Forever.

Assumed present because every client has them, and confirmed by the survey before anything relies on them:
`UnitFactionGroup`, `UnitRace`, `UnitClass`, `UnitLevel`, `UnitGUID`, `UnitOnTaxi`, `GetSubZoneText`,
`GetZoneText`, and the events `GOSSIP_SHOW`, `PLAYER_LEVEL_UP`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`.

From Kobold's Shiny's own in-game survey (`forever-profit-ledger/.../addon/PLAN.md`, "What the survey found"):
the old global item, profession and merchant functions do not exist; `C_Item`, `C_TooltipInfo`,
`TooltipDataProcessor`, `C_Map.SetUserWaypoint` do; a new file in the `.toc` needs a game restart, a changed
file only `/reload`.

### 2.4 Not known. Each is settled in game, never by a guess

U1 to U4 and U6 are answered by the survey's saved file. U5, U7 and U9 need the owner's eyes during the survey
(the survey shows what to look at). U8 is answered by the collector's turn-ins (M3). U10 by the collector's zone
moves and the owner's word (M9).

| # | Unknown | Decides |
|---|---|---|
| U1 | Do the reward globals exist: `GetRewardXP`, `GetRewardMoney`, `GetNumQuestRewards`, `GetQuestText`, `GetObjectiveText`, `GetRewardText`, `GetQuestLogRewardXP(id)`, `GetQuestLogRewardMoney(id)`, `GetNumQuestLogRewards(id)`, `GetQuestLogRewardInfo`, `GetQuestLogChoiceInfo`, `GetNumQuestLogChoices` | What the collector can record (M3) |
| U2 | For a quest **not in the log**, after `RequestLoadQuestByID`: do title, difficulty level, tag, objectives, reward XP / money / items come back? Does `C_TooltipInfo.GetHyperlink("quest:<id>")` give text? | Whether a "mining" sweep can fill rewards and tags for every quest without doing them (M3) |
| U3 | Does a `PlayerModel` frame exist with `SetCreature(npcID)`, and does it draw an NPC the character has never met? `SetDisplayInfo`, `SetUnit`? | NPC and mob pictures (M8) |
| U4 | `GetMapArtLayerTextures` and `GetExploredMapTextures` results for a zone, a continent and the world map; do the texture ids draw in our own frame | Candle's own map (M5) |
| U5 | Does `GetTaxiNodesForMap` report `isUndiscovered` correctly away from a flight master | Known flight paths (M9) |
| U6 | Reputation: `C_Reputation.GetFactionDataByID` or `GetFactionInfoByID`; skills: `C_SkillInfo` function names and returns | Requirement checks (M1) |
| U7 | Does `C_PlayerInfo.GetContentDifficultyQuestForPlayer(id)` exist and what colour rule does Forever use | Difficulty colours (M1) |
| U8 | How XP falls off above the quest's level in Forever | XP brackets (M1, corrected in M3) |
| U9 | Whether a frame of ours placed on `WorldMapFrame`'s canvas taints anything | Pins on Blizzard's map (M5) |
| U10 | How the new zones connect to the old world | Travel (M9) |
| U11 | Where the map reveal table for the Forever build comes from: the client's own map tables (`WorldMapOverlay`, `WorldMapOverlayTile`, `UiMapArt`, `UiMapXMapArt`) exported for build 1.60.x, or a fog addon that already works on Forever and whose licence allows reuse | The fog-free map (M5) |
| U12 | What Wowhead's Forever quest **list** rows carry (rewards, money, XP per row, or only on each quest's own page) | How many pages M1b has to load (about 120 lists, or thousands of quest pages) |

**U11 and U12 are answered (2026-11-15, section 7).** U11: wago.tools publishes the Forever client's tables as
product `wowf`; the reveal table is built from them. U12: Wowhead's list rows carry level, required level,
side, XP, money, reward and choice items, reputation and type; start, end and series are on each quest's page.

U1 and U2 matter less since 2026-11-15: rewards come from Wowhead first (M1b), so the game's reward calls only
confirm them.

### 2.5 Wowhead's Forever pages (checked 2026-11-15)

- `https://www.wowhead.com/forever/quest=<id>` returns a real page to a plain fetch. For quest 2 it showed the
  provided item, "100 reputation with Thunder Bluff", a "Gains" section, and "Requires" / "Unlocks" / "Related"
  headings. The XP number and the quick facts are filled in by the page's script, so a plain fetch does not see
  them; a real browser does.
- `https://nether.wowhead.com/forever/tooltip/quest/<id>` returns JSON with `name` and `tooltip` (title,
  objective, requirement counts). **No rewards, money or XP in it.**
- Kobold's Shiny reads Wowhead's Forever profession pages with a visible Edge window driven by Playwright
  (`forever-profit-ledger/.../fetch_wowhead.py`: the lists live in the page's `g_listviews`; a hidden browser
  got an error page). Checked there against the game: Wowhead's Forever data was right on every reagent and
  every trainer learn level seen in game, so it is a trusted Forever source.
- Not known (U12): the fields of a quest list row.

### 2.6 How a fog-free map works

The game client already holds the art of every explored area; it simply does not draw the pieces a character
has not discovered. Fog-removing addons ship **a table saying which of the game's own map pieces go where**
(per map: piece width, height, offset, and the client's texture file ids) and draw them all. No pictures of the
map are shipped, and none are needed: shipping full-map images would mean hundreds of megabytes and a character
that has explored everything. That table is what the client's `WorldMapOverlay` and `WorldMapOverlayTile`
database tables contain. QuestieDB's docs show the Forever client's database tables are obtainable for build
1.60.1 (they diff `AreaTable 1.60.1.70291` against Era). `wago.tools` publishes such tables as CSV but refused
an automated fetch (HTTP 403) while this plan was written, so whether it lists the Forever build is U11.

---

## 3. Architecture

### 3.1 Repo layout (this folder, `kobolds-candle/`, one git repo, GPLv3)

```
CLAUDE.md  PLAN.md  README.md  LICENSE  NOTICE.md  CHANGELOG.md  .gitignore
KoboldsCandle/            the addon, flat, shipped exactly as it is
tools/                    setup_sources.py  build.py  dump_questiedb.lua  origins.py  make_data.py
                          fetch_wowhead_quests.py  make_reveal.py  make_art.py  import_collected.py
wowhead/                  what fetch_wowhead_quests.py saved (JSON, committed)
seed/                     the zip's contents, for reference and cross-checks
collected/                merged in-game readings (JSON, committed)
sources/                  QuestieDB and Questie checkouts, JSON dumps (git-ignored)
tests/lua/  tests/py/     LuaJIT and Python tests
```

**Since 2026-11-17 the data is not in this repo**: it is the shared database addon `KoboldDB` +
`KoboldDB_Quests`, built by the workshop `../kobold-db/` (Kobold DB step 1). The dump,
origins, `make_data`, Wowhead's facts, the import of collected readings, chain names, the map reveal table, the
source setup and fetch scripts, and `collected/`, `wowhead/`, `seed/`, `sources/` live there; the tree above
is as it was before that move. Here remain `KoboldsCandle/` (no data files), `tools/` (`build.py` runs the tests
and finds the data addon, `make_art.py`, `consider.py`, `make_mine_ids.py`, `research/`), `tests/` and `notes/`.

Unlike Kobold's Shiny there is no private workshop: GPLv3 wants the scripts that generate the data public too,
so the workshop is public as well. It has no remote until the owner asks.

### 3.2 Three layers, never mixed

1. **Data** (`Data*.lua`, generated, never edited by hand) and `DB.lua`, the only reader of it. `DB.lua` makes
   no game call. From M3 it also lays the collector's own saved readings (`KoboldsCandleDB.collect.quests`) over
   a quest as origin `game`, so a player sees what their own game showed without waiting for an import.
2. **Logic** (`Rules.lua`, `Xp.lua`, `Chains.lua`, `Graph.lua`, `Labels.lua`, `Travel.lua`, `Model.lua`): plain
   Lua 5.1, **no game call at all**. Every function takes an `env` table of character facts. This is what the
   LuaJIT tests run.
3. **Game** (`Game.lua` builds `env` from the client; `Collect.lua`, `Survey.lua`; the UI files). Every game
   call is checked with `type(fn) == "function"` and wrapped in `pcall`; a missing call degrades to "not known",
   never an error.

Pages produce **row tables**; tests and `/candle print` read rows, never pixels (Kobold's rule).

**Module contract** (every file, so parts built separately fit together):

- Every addon file starts with `KoboldsCandleNS = KoboldsCandleNS or {}` and `local NS = KoboldsCandleNS`. That
  global table is the only thing files share. No other global is created except `KoboldsCandleDB` (saved),
  `KoboldsCandleUI` (the kit), the slash command and named frames.
- Each module hangs off it under a fixed name: `NS.DB`, `NS.Rules`, `NS.Xp`, `NS.Labels`, `NS.Chains`,
  `NS.Model`, `NS.Graph`, `NS.Travel` (logic); `NS.Game`, `NS.Collect`, `NS.Survey` (game); `NS.UI` (the kit).
  Where this plan writes `DB.quest`, `Rules.state` and so on, it means `NS.DB.quest`, `NS.Rules.state`.
- A logic file must load under plain LuaJIT with nothing defined but `KoboldsCandleNS` (and `NS.DB` when it
  reads data). It must not read another module at load time, only inside functions.
- `Core.lua` provides: `NS.saved()` (the `KoboldsCandleDB` root with defaults ensured), `NS.settings()` (its
  `settings` table), the typed readers `NS.rdNum / rdEnum / rdBool / rdObj / rdArr / rdStr(table, key, default,
  ...)`, `NS.print(text)`, `NS.command(word, fn, help)` (registers `/candle <word>`; any file may add one),
  `NS.charKey()` ("Name-Realm"), `NS.on(event, fn)` (one shared event frame).
- `Game.lua` provides `NS.env()` (the current character's `env`, cached), `NS.env(charKey)` (a saved
  character's), `NS.envVersion()` (a number that grows whenever `env` changes; caches key on it).
- Tests live in `tests/lua/` as `*_test.lua` (pure logic) or `*_mock.lua` (against the stand-in client), take the
  addon folder as their first argument, exit non-zero on a failure, and print one summary line.
  `tests/py/test_*.py` run with plain `python`. `tools/build.py --test` discovers and runs every one of them, so
  adding a test never means editing `build.py`.

### 3.3 `env`: the character as the logic sees it

```lua
env = {
  side = "H" | "A",        race = <race bit>,       class = <class bit>,     level = 1..60,
  done = { [questId] = true },                      -- from the game, or a saved character
  log  = { [questId] = "active" | "ready" | "failed" },
  mark = { [questId] = "done" | "ignore" },         -- the player's own marks
  skill = { [skillId] = value },                    -- nil table = not known
  rep   = { [factionId] = value },                  -- nil table = not known
  spell = function(id) -> true | false | nil,       -- nil = not known
  spec  = function(id) -> true | false | nil,       -- profession specialization; nil = not known
  isTrivial = function(questId) -> true | false | nil,   -- the game's own answer for that quest, nil = no answer
  trivial = <levels below which a quest is grey> | nil,  -- C_QuestLog.GetTrivialRange(); nil = not known
  mapInfo = function(uiMapID) -> { name, parent, type } | nil,   -- C_Map.GetMapInfo; names and continents
  soon = 3,                                         -- levels ahead that count as "soon"
}
```

A value that is `nil` means "not known" and must give the state `unknown` for a requirement that needs it, never
pass and never fail.

### 3.4 The shipped data: decoded shapes (the contract)

`make_data.py` may pack these any way it likes (see 3.5); `DB.lua` must return exactly these.

```lua
DB.quest(id, side) -> {                         -- side "A" | "H": which faction's view (from env.side)
  id, name, level, minLevel, maxLevel,          -- level -1 = scales; minLevel nil = not known
  races = <own race set or nil>, classes = <own class set or nil>, side = "A" | "H" | nil (both),
  starts = { npc = {ids}, object = {ids}, item = {ids} },   ends = { npc = {ids}, object = {ids} },
  zone = <uiMapID or nil>, sort = <negative quest sort or nil>, home = <key of its zone or category>,
  text = "objective text" | nil,
  objectives = { { kind = "npc"|"object"|"item"|"rep"|"credit"|"spell"|"area", id, n, text } },
  needItems = {ids},  sourceItem = id,
  preAll = {ids}, preAny = {ids}, parent = id, children = {ids}, group = {ids},
  exclusive = {ids}, next = id, breadcrumbFor = id, breadcrumbs = {ids},
  opens = {ids},                                 -- reverse index built by make_data: quests that name this one in preAll / preAny / parent
  suggest = {ids},                               -- prerequisites inferred from collected readings, NOT applied to the state
  untilDone = {ids}, startingWith = {ids}, disabledBy = {ids},   -- fields 33, 34, 36
  skill = {skillId, value}, ranks = {{skillId, value}}, minRep = {factionId, value}, maxRep = {factionId, value},
  spell = id, spec = id,
  flags = <questFlags>, special = <specialFlags>,
  xp = <full XP or nil>, xpSrc = "game" | "trace" | "classic",
  repReward = { {factionId, value} },
  reward = { money, items = {{id, n}}, choices = {{id, n}} } | nil,   -- from Wowhead (M1b), confirmed by the game
  src = { <field name> = "game" | "fix" | "trace" | "wowhead" | "base" | "classic" },   -- where each shown value came from
  new = true | nil,                                                    -- not in the original game
}
DB.npc(id)    -> { id, name, title, minLevel, maxLevel, rank, side, flags,
                   spawns = { [uiMapID] = { {x, y}, ... } }, paths = { [uiMapID] = { { {x, y}, ... } } },
                   unmapped = { [areaId] = { {x, y}, ... } } | nil }   -- areas with no map; never mixed into spawns
DB.object(id) -> { id, name, spawns = {...}, unmapped = {...} | nil }
DB.item(id)   -> { id, name, class, vendors = {npcIds}, drops = {npcIds}, objects = {objectIds}, startsQuest = id }
DB.zone(key)  -> { key, name, map = uiMapID | nil, kind = "zone"|"dungeon"|"raid"|"category",
                   quests = {ids}, startsHere = {ids}, entrance = { map, x, y } | nil }
DB.zones()    -> { keys }     DB.questIds() -> {ids}     DB.find(text) -> { quests = {ids}, npcs = {ids}, items = {ids} }
DB.cuts       -> { {from, to}, ... }             -- prerequisite edges the build removed to break a cycle
DB.meta       -> { built = "YYYY-MM-DD", questiedb = "<commit>", questie = "<commit>", counts = {...} }
```

Zone keys: `"m<uiMapID>"` for a zone with a map (`"m1411"`), `"d<areaId>"` for a dungeon or raid that has no
map of its own, `"s<n>"` for quest sort `-n` (`"s61"`). `kind`: `dungeon` when the area is in `dungeons.lua`,
`raid` when it is and most of its quests carry questFlags 64, `category` for a quest sort, else `zone`.
**Replaced on 2026-11-22 (P2-040; the end of section 7): `kind` is `"zone"|"dungeon"|"raid"|"battleground"|"category"`,
and dungeon / raid / battleground is what the client's own Map table says of the instance (Map.InstanceType 1 / 2 /
3). An instance has one record, whichever of its areas, floors or wings QuestieDB names.** The zone
name shipped is English; at run time `env.mapInfo(map).name` replaces it and `parent` gives the continent for
grouping (so no continent table is written by hand). `DB.zones()` is in key order; the page sorts.

Where a value came from (`src`), by the layer that last set that field for that id:

| Layer | Origin | Shown |
|---|---|---|
| raw `data/Forever/*.lua` (the original game's data, converted) and `legacy/*` | `classic` | `~` |
| `generated/foreverBase*.lua` (from Forever's client data) | `base` | plain |
| `traces/*` including the relation traces, and `xpDB-traces.lua` | `trace` | plain |
| authored `forever*Fixes.lua`, static and dynamic | `fix` | plain |
| Wowhead's Forever quest pages (M1b) | `wowhead` | plain |
| Candle's collector, live or imported | `game` | plain, check mark in the Data section |

Wowhead fills a field QuestieDB leaves empty, and replaces a value whose origin is `classic` (Wowhead's page is
about Forever; the `classic` value is the original game's). It never replaces a `trace`, `fix` or `game` value:
those disagreements are listed in the build report for the owner, who said the game is the one sure authority
and the order among the rest is not settled.

Added to the shapes by the first wave (2026-11-15), all in use:
- `q.tag` ("elite" | "dungeon" | "raid" | "pvp" | "world event" | "legendary" | "life", from Wowhead; nil when it
  has none) and `q.series` ({ids} in order, from Wowhead's quest page). `q.races` / `q.classes` are sets
  `{ [index] = true }`: races 1 to 10 in the order of 2.1 (Human .. Troll, Skyborne Alliance 9, Skyborne Horde
  10), classes by the game's class id. Every list field is a table, empty when there is nothing.
- NPC `side` may also be "AH" (friendly to both).
- A category zone carries `group` ("class" | "profession" | "seasonal" | "pvp"). Zone key `s0` ("No zone
  recorded") holds quests with neither a zone nor a placed starter.
- `DB.raceSet(gameRaceId)`, `DB.classSet(gameClassId)`, `DB.faction(id)`, `DB.skillName(id)`,
  `DB.sortGroup(sort)`, `DB.reset()`. `DB.quest(id)` with no side gives the Alliance view.
- `NS.DataMaps` and `NS.DataMapsMeta` (the reveal table and its source, build and `recorded` maps).

Added by the second wave (2026-11-15):
- An instance zone is `raid` when most of its quests carry Wowhead's tag "raid", else when most carry
  questFlags 64 (this replaces the rule under "Zone keys" above).
- Quest fields `elite`, `groupSize` (from the game), and live only (the player's own readings, never shipped):
  `desc` (the long text), `giverAt` / `enderAt` = `{ map, x, y, sub }`. NPC and object field `seen = { map, x, y }`
  (where a game showed it; never mixed into `spawns`). `DB.hubName(map, x, y)`, `DB.refresh([id])`,
  `DB.refreshHubs()`.
- `NS.DataChains` (generated by `tools/chain_names.py` after the data): named chains and every chain group with
  each quest's depth, per side, stamped with the data build; `Chains.lua` uses it only while the stamp equals
  `DB.meta`, else it indexes live.

Added by the data rework, part 1 (2026-11-17, `notes/data3.md`); appended last in the packed records, so older
fields keep their positions:
- `DB.item(id).chance = { [npcId] = percent }` and `.chanceSrc = { [npcId] = "server" | "observed" | "fix" }`:
  the ORIGINAL game's drop chances from QuestieDB's `support/Forever/DropTables/`, always shown `~`. Only NPC
  drops have one, not objects.
- `DB.quest(...).endsIn = <uiMapID or nil>` and `.returns = true | nil`, worked out by
  `make_data.quest_geometry`.

`new = true` when the quest id is neither in raw `data/Forever/foreverQuestDB.lua` nor added by a `legacy/*` file
(the seed script's `forever_new` rule).

Rules for the build:

- Coordinates are converted from area id to **uiMapID** at build time with `areaIdToUiMapId.lua`; a sub-zone's
  quests are folded into its parent zone with `subZoneToParentZone.lua`. A spawn whose area has no map is kept
  under its area id in a separate `unmapped` count and reported, not dropped silently.
- `home` is the zone of `zoneOrSort` when positive, the category when negative, else the zone of the first
  starter. `startsHere` lists quests whose starter stands in a zone that is not their `home`.
- Race and class masks are converted at build time to Candle's own small sets (indices 1..10), because the race
  masks exceed 32 bits. **Do not use the `bit` library or `goto`** (LuaJIT accepts them, the game's Lua may not
  behave the same); test a bit with `math.floor(mask / bit) % 2 == 1` where needed.
- Dynamic corrections differ by faction: build both an Alliance and a Horde view and store the difference per
  quest, which `DB.quest(id, side)` applies. The build also lists every dynamic correction chosen by **race or
  class** rather than faction; those are not applied, are printed in the build report, and the count goes into
  section 7 so the owner can decide whether per-race views are worth building.
- `q.side` is derived from the race set: only Alliance races = "A", only Horde races = "H", else nil.
- Only NPCs, objects and items that some quest refers to (starter, ender, objective, drop source or vendor of an
  objective item) are shipped.
- Quests that Questie's blacklist marks plainly `true` for Forever are left out; `HIDE_ON_MAP` ones are kept.
- Every field value carries its origin (table above). Origins are worked out by a static pass over the layer
  files that only needs each row's id and field keys (`tools/origins.py`, built on the seed script's parser),
  independent of how the values themselves are dumped.

### 3.5 Size and load

Data files are Lua files holding **packed strings** (one string per record or per zone), decoded on first use
and cached, as Kobold's `Data.lua` does. Budget: **all `Data*.lua` together at most 8 MB**; `tools/build.py`
prints the sizes and fails above the budget. If spawns blow it, cap the points kept per NPC per map at 40
(evenly thinned) before cutting anything else. `DataMaps.lua` (the map reveal table, M5) is inside the same budget. Loading
must not freeze the game: nothing is decoded at login except `DB.meta` and the zone list. Zone counters are
worked out when a zone's line is first drawn and cached until `env` changes; continent and overall totals are
filled by a pass that judges at most 200 quests a frame, showing "counting" until done.

### 3.6 Saved data (`KoboldsCandleDB`, account-wide; every key read through a typed reader)

```lua
KoboldsCandleDB = {
  v = 1,
  chars = { ["Name-Realm"] = { side, race, class, level, at = <time>, done = "1,2,5,...", doneN = n,
                               mark = { [id] = "done"|"ignore" }, taxi = { [nodeID] = true },
                               taxiBy = "state" } },   -- taxiBy: the set was read from the flight map's states (7, P2-035)
  settings = { ... },     ui = { ... },      goals = { ["Name-Realm"] = { questIds } },
  collect = { v, build, quests = {}, unknown = {}, npcs = {}, offers = {}, turnins = {}, explored = {},
              edges = {}, taxi = {}, survey = {} },
}
```

Collector records (exact shapes; strings keep the saved file small; `;` and `,` never occur inside a field
because free text is stored only in the table form):

```lua
collect.quests[id] = {        -- one per quest the game has shown; collect.unknown[id] has the same shape
  t = title, lv = level, tag = tagID, tagName = "Elite", elite = true|false, group = n, type = n,
  obj = "objective text", desc = "long description", objs = { { text, kind, n } },
  xp = n, money = n, items = "id:n,id:n", choices = "id:n,id:n", spells = "id,id",   -- only what U1 / U2 can read
  giver = "n:3143" | "o:123" | "i:456", gmap = uiMapID, gx = x, gy = y, gsub = "sub-zone text",
  ender = "n:3143", emap, ex, ey, esub,
  side = "A"|"H", build = <client build>, day = <day number>,
}
collect.npcs["n:3143"] = "name;uiMapID;x;y;sub-zone"
collect.turnins = { "time;questId;playerLevel;xp;money;secondsSinceAccept" }       -- newest 2,000
collect.offers  = { "time;giverKey;uiMapID;available ids,comma;active ids,comma" } -- newest 3,000
collect.explored[uiMapID] = { "w;h;offsetX;offsetY;fileID,fileID,..." }            -- no duplicates
collect.edges["<fromMap>><toMap>"] = count                                          -- on foot only
collect.taxi[nodeID] = "name;uiMapID;x;y"
```

As the collector writes them (second wave): `build` is the client build as a number; `time` is `time()`, `day`
is floor(time / 86400); coordinates are 0 to 100 on that map with 2 decimals (the units of `DB.npc().spawns`);
`objs` entries are positional `{ text, kind, n }`; in a quest record an absent field means not read and `""`
means read and empty; in a `;` string an empty field means not known; `;`, `,`, `|` and line breaks inside names
become a space. Also saved under `settings`: `pins["Name-Realm"]` (at most 100), `goalsPage`, the `zones*` keys,
`myFaction`, `hideIgnored`, `levelUpLine`, `nowView`, `collectChat`, `pinsWorld`, `pinArt`. Goals: at most 50 a
character.

Added 2026-11-20: `collect.said["<word> <rest>"] = { at = <time>, lines = { ... } }`: what each `/candle` command
printed while it ran (at most 400 lines), the newest 40 commands, each replaced when typed again; `/candle reset`
is not recorded. It is how a status or debug command's answer is read after a `/reload` without copying chat
(`Core.lua`, `remember`). Lines a command prints later from a timer or an event are not in it.

`turnins` in time order is also the record of what was done when, which is what lets the import script see that
a quest was first offered after another was turned in.

Added 2026-11-16 by the mining sweep (exact shapes in `notes/mine.md`): `collect.mined[id]` (3.6's quest field
names where they overlap, plus `rep`, `plv` = the level of the character that asked, `xpAt`), `collect.mine` (the
last sweep's summary: build, day, total, read, done, `miss`, seconds, raw `samples` of the reward item calls) and
`settings.mineRate`. A mined XP is laid over `q.xp` only when `plv <= lv` and `plv < 60`; mined money only when
`plv < 60`; a collector reading beats a mined one field by field.

Added 2026-11-24 (ticket P2-047, `notes/trail.md`): `collect.trails[questId] =
"build;day;seconds;uiMapID;x,y;x,y;...;uiMapID;x,y;..."`: the player's own map positions while an escort quest with
no shipped path ran, from accept until the game said its objectives were done (a failed, abandoned or interrupted
run saves nothing). A field with a comma is a point (percent of the map, 2 decimals), a field without one names
the map of the points after it. Digits, dots, commas and semicolons only: no name, no realm, no GUID. At most 400
points a trail and 100 trails. None of it has been seen in game.

A corrupt or older table must never break loading: readers fall back to defaults, and the whole start-up runs
inside a `pcall` whose failure prints one line and offers `/candle reset`.

### 3.7 UI kit

Copy Kobold's kit into Candle: `LedgerUI.lua` becomes `CandleUI.lua` (global `KoboldsCandleUI` in place of
`KoboldsShinyUI`, report saved under `KoboldsCandleDB.ui`, and its skin / Row size / icon settings read from
`KoboldsCandleDB.settings` where the original reads `KoboldsShinyDB.ledger`). Its widget stubs
(`tests/lua/widgets.lua`, 60 lines) and `ui_test.lua` come with it by rename; `widgets.lua` is copied in **M0**
because the shared stand-in client needs it. `toggle.lua` drives Kobold's own shell and is **not** copied: Candle
gets its own equivalent in M2.

One shared stand-in client, `tests/lua/client.lua`, is written in M0 and grown by each milestone: frames (from
`widgets.lua`), event delivery, and stand-ins for `C_QuestLog`, `C_GossipInfo`, `C_Map`, `C_MapExplorationInfo`,
`C_TaxiMap`, the unit functions and `C_Timer`, shaped like the documented returns in 2.3 and corrected from the
survey's real payloads. `client.without("C_QuestLog.GetTrivialRange")` removes one call so every test can prove
the addon degrades.

The kit gives the window, buttons, dropdowns, `UI.table`, `UI.split`, `UI.card`,
`UI.stack`, `UI.nav`, `UI.empty`, `UI.flow`, `UI.choice`, menus, popups, tooltips and the Row size setting, all
with a plain fallback when a Blizzard template is missing. The shell (`CandleShell.lua`: window, rail of pages,
page registry `NS.page{...}`, split with a details pane, footer, notice bar) is **written new**, modelled on the
shell part of Kobold's `Ledger.lua`; do not copy `Ledger.lua` (it is the professions logic). The copy is the
owner's own code and becomes GPLv3 inside Candle; Kobold's Shiny is not affected.

Kit rules that carry over: detect a template's children with `type(x) == "table"`, never by truthiness; in the
tests' stand-in every unknown key is a function, so a field that is read must be initialised (`t.x = false`);
state kept on a frame must be `false`, not `nil`; column widths are stated once for compact rows; no side
scrolling, every page fits its box at the smallest window; `UI.textWidth` is the only estimate of text width.

### 3.8 Blizzard's windows

Frames of ours may be children of Blizzard's windows. Never write a field onto a Blizzard table, never replace a
Blizzard script (`hooksecurefunc` / `HookScript` only), never insert into Blizzard's own lists, never call a
function that accepts, completes, abandons, tracks or shares a quest. A test searches the addon source for those
names as **whole identifiers** (`AcceptQuest`, `CompleteQuest`, `GetQuestReward`, `AbandonQuest`,
`SelectAvailableQuest`, `SelectActiveQuest`, `AddQuestWatch`, `SetSuperTrackedQuestID`, `QuestLogPushQuest`) and
fails if one appears; `GetQuestRewardSpells` and other longer names are not matches.

---

## 4. The rules (logic layer)

### 4.1 State of a quest: `Rules.state(q, env) -> state, reasons`

Checked in this order; the first that applies wins.

| State | When | Shown |
|---|---|---|
| `done` | `env.done[id]`, or mark "done" | dim, check mark |
| `ready` | in the log, objectives complete | gold |
| `active` | in the log | white |
| `never` | race, class or faction does not match | red, "not for a <class>" |
| `lost` | permanently gone: an `exclusive` quest is done; `next` is done or in the log; a `breadcrumbFor` target is done or in the log; an `untilDone` quest is done; `maxLevel` passed; a `parent` quest is done and not repeatable; every `preAny` alternative (or a negative-id `preAll` prerequisite) is closed because one of its own `exclusive` quests is done | red, "locked out: you did <X>" ("you took <X>" when X is only in the log) |
| `soon` | the **only** requirement that definitely fails is level, and it is within `env.soon` levels | red name with "level N" in amber |
| `locked` | at least one requirement **definitely** fails but can still be met: level, `preAll`, `preAny`, `startingWith`, `parent` not in the log, `skill`, every pair of `ranks`, `minRep`, `maxRep`, `spell`, `spec`, an `exclusive` quest only in the log | red, one "why not" line per failed requirement; requirements that could not be judged are listed too, as "not known" |
| `unknown` | nothing definitely fails, but a requirement cannot be judged (an `env` value is nil), or the quest is new in Forever (`q.new`) and has **no `minLevel` or no starter** in the data | amber, "requirements not known" |
| `open` | every requirement definitely passes | difficulty colour (4.3) |

`reasons` is a list of `{ kind, ok = true|false|nil, text, quest = id, need, have }`, one per requirement, passed
ones included, so the details pane can show the whole checklist with ticks. A manual "ignore" mark does not
change the state; it adds a flag the filters use.

Fields that never change the state, only inform: `group` ("done together with"), `children` (listed under their
parent; the child itself is judged through its own `parent`), `needItems` and `sourceItem` ("you will need"),
`breadcrumbs` (a warning on the destination quest, 4.5, except that a lead-in in the log locks it), `suggest` ("players' readings suggest this needs <X>:
not confirmed"). Seasonal and event-gated quests are **not** judged by whether the event is running (nothing
tells the addon); they carry the Seasonal label and its tooltip says so.

A new Forever quest that has a `minLevel` and a starter but no prerequisite in any layer is judged normally, and
its Requirements heading carries `~` with the tooltip "no prerequisite has been recorded for this quest yet".

`untilDone` (field 33), `startingWith` (34) and `disabledBy` (36), read from `questMeta.lua` on 2026-11-15:
33 "must remain uncompleted" (the quest is `lost` once that one is done); 34 "must be active or completed" (the
quest is `locked` until that one is in the log or done); 36 "temporarily disables this quest **while active**"
(the quest is `locked` while that one is in the log, and free again afterwards: not a permanent lock-out). Each
holds a single quest id; `DB` gives it as a list of one.

Checked field by field against Questie's `IsDoable` and `IsDoableVerbose` at d0fe921 on 2026-11-17
(`notes/rules-check.md`): every relation field agrees. A lead-in (`breadcrumbFor`) is lost once its target is in
the log or done, and only then; its target is `locked` while the lead-in is in the log; a lead-in that is done,
or `never` / `lost` for the character, gives the target no warning. No quest in the data carries both `preAll`
and `preAny`. Questie's rule is its authors' finding, not something seen in the game by us.

The semantics of each relation field must be **ported from Questie's own availability check** (`IsDoable` in
Questie's `Database/QuestieDB.lua`, GPLv3, credited in `NOTICE.md`) and from the comments in QuestieDB's
`src/meta/questMeta.lua`; do not invent them. Known from those sources: `preAny` = at least one done; `preAll` =
all done; `parent` = must be in the log; `requiredSpell` negative = must not know it; rep `min` = at least the
value, `max` = below it; 0 or empty means no requirement.

### 4.2 XP: `Xp.at(q, playerLevel) -> xp, estimate` and `Xp.brackets(q) -> { {fromLevel, toLevel, xp} }`

**`q.xp` is the quest's base figure, which the game never shows as it is** (second sweep, 2026-11-17, a level 1
character): the game rounds the base for the full amount too. For all 2,006 quests below level 36 whose base
comes from player traces, `round(base)` is the full XP the game answered at level 1 and
`round(floor(base x factor))` what it answered at level 36 (The People's Militia: base 910, the game shows 900
in full and 460 at half; from 900 the half would be 450). So the data keeps the base and every figure shown goes
through `Xp.round` (`Xp.full(q)` for the full amount). A game reading replaces a shipped base only when the
shipped base does not round to it; then the base is the game's full figure, or, when that does not give the
reduced XP a higher character was told, the nearest multiple of 5 that gives every reading (every base in the
data is a multiple of 5). `import_collected.xp_base` and `DB.quest` hold this rule; after the second sweep the
data reproduces all 6,647 readings of both sweeps. Known limit: where only the game's rounded full figure is
known (quests at or above the highest sweeping character whose shipped base was wrong), a reduced amount can be
one rounding step off; it carries no mark.

**Forever's falloff, measured from the game on 2026-11-16 (U8 answered)**: the first
`/candle mine`, a level 36 character, the game's own reward XP for 2,173 quests below its level.
Player level up to quest level + 5 = 100%, +6 = 80%, +7 = 60%, **+8 and more = 50%** (seen for every difference
from 8 to 35; the original game went on to 40, 20 and 10%).
Rounding: the product is rounded **down** to a whole number, then `x <= 100: 5 * floor((x + 2) / 5)`;
`x <= 500: 10 * floor((x + 5) / 10)`; `x <= 1000: 25 * floor((x + 12) / 25)`; else `50 * floor((x + 25) / 50)`.
Factors and rounding together reproduce all 1,789 readings whose full XP comes from player traces (rounding the
product up, as the original server does, misses 135 of them). These are the reward call's answers, not turn-ins;
where the two can be compared (1,562 quests at or above the character's level) the call equals the traces' figure
or is within 10%.
The factors live in one table (`Xp.FALLOFF`, with `Xp.CONFIRMED`); a factor not confirmed is shown with `~`.
A quest with level -1 (scaling) or no XP entry shows "not known". At level 60 the line says XP is not gained.
The details pane shows all brackets in one line, e.g. for a level 30 quest worth 2,450:
`2,450 to level 35 · 1,950 at 36 · 1,450 at 37 · 1,250 from 38`
(1,960, 1,470 and 1,225 before rounding). This line is a test fixture.

### 4.3 Colour

Red is reserved for "cannot take it". Grey is "gives no XP worth having": the quest's level below
`env.level - env.trivial` (`C_QuestLog.GetTrivialRange()`, documented on Forever), else, when that cannot say (no
range, no level, a scaling quest), `env.isTrivial(id)` (`Game.lua` backs it with `C_QuestLog.IsQuestTrivial`). If
neither is available nothing is shown grey and the page's footer says the game did not report its grey range; no
table of grey levels is written from memory. **The order was the other way round until P2-045 (2026-11-22). Seen in
game by the owner that day, level 44: the level 37 quest Coolant Heads Prevail, in his log, was grey in Candle and
green in the game's quest log.** With the data's level 37 the only way to grey in the code was `IsQuestTrivial`
answering true, so that call does not follow the quest log's colour on Forever (deduced, NOT read in game: what it
returned was not recorded). Not known either: what `GetTrivialRange()` answers at level 44 (7 at level 36, section
7); with 7 or 8 the level 37 quest is green. The owner has to compare in game after the fix.
Quests that are open use the game's difficulty colours: orange (3 or more
levels above), yellow (within 2), green (below, not yet grey). A quest 5 or more levels above the player that can
be taken is **orange with the label "hard"**, not red.

### 4.4 Labels: `Labels.of(q) -> { {key, text, tip, estimate} }`

| Label | From |
|---|---|
| Dungeon, Raid | `home` zone kind (from `dungeons.lua`; raid = questFlags 64 or the instance is a raid) |
| Elite, Group (n) | the game's tag (`GetQuestTagInfo`, `GetSuggestedGroupSize`) via the collector; absent until read |
| Class, Profession, Seasonal, PvP | quest sort; `requiredClasses`; `requiredSkill` |
| Repeatable, Daily, Weekly, Monthly | specialFlags 1; questFlags 4096 / 32768 / 65536 |
| Chain n of m | `Chains` (4.5) |
| Breadcrumb | has `breadcrumbFor` |
| Choice | has `exclusive` |
| Starts from an item | `starts.item` |
| Buyable | every objective is an item and each is sold by a vendor (item `vendors`) or is of class 2, 4, 5 or 7; `estimate = true` |
| Escort | objective text matches "escort"; `estimate = true` |
| New | `q.new` |
| Kill, Collect, Use an object, Explore or event, Reach a standing, Cast a spell, Deliver, Talk to | one per kind of objective (`Labels.OBJECTIVE`, `group = "objective"`); Deliver / Talk to = no objective at all, `estimate = true` on a quest new in Forever |
| Ends in <zone> | `q.endsIn`: no ender stands on a map a starter stands on (a city is its own zone) |
| Returns | `q.returns`: a later quest of the chain starts or ends back within 6 map units of where this one starts, after the chain has been to a giver elsewhere |

Reputation given or needed adds no label (owner, 2026-11-16: it is a field to query).

Every label has a one-sentence tooltip saying what it means and where it came from.

### 4.5 Chains and goals (`Chains.lua`)

- Edges: `preAll` and `preAny` (needs), `parent`, `next`, `breadcrumbFor`. Built once for all quests.
- `Chains.before(id, env) -> steps`: every quest needed first, back to the roots, in an order that can be done
  top to bottom, each with its state; an "any of" group is one step listing its alternatives with the one already
  done, or the one with the fewest missing steps, first. Cycles in the data are cut and reported by the build.
- `Chains.after(id) -> ids`: what completing it opens (direct, from `q.opens`), and `Chains.afterAll(id)`
  (everything downstream).
- `Chains.of(id) -> { key, name, ids, index, count }`: the connected group the quest belongs to (connected
  through the edges above, direction ignored). `index` = the quest's depth: 1 for a quest with nothing before
  it, else 1 + the deepest quest it needs. `count` = the deepest depth in the group. "Chain 3 of 7" therefore
  reads "third step of a chain seven deep", also when the chain branches. The group's name is the hand-given
  one when there is one, else the name of its deepest quest (lowest id on a tie). A group of one quest is not a
  chain.
- `Chains.line(id, env) -> line` (M1-056): the chain a quest PAGE shows: the quest data's own line through the
  quest (back along the prerequisite, forward along `next`), lead-ins apart, other chains met there as links. A
  group can hold several lines; a line never joins two lines that only touch. Every step number and chain length
  a player sees comes from the line: `Chains.shown(id, env)` (the page's view: other-faction steps kept greyed and
  numbered, only "one of" alternatives hidden) for the page and the Compendium, `Chains.pos(id, env)` (a bounded
  cache by quest id, keyed by side, race, class and the not-in-game switch, never the quest log; dropped with the
  data) for the labels, the list badge, the Chain column and `/candle chain`. Groups (`Chains.of`) stay only where a
  group is meant: the chains list, the Chain filter (its words say "Chain group"), GraphBox and goals. Every chain
  name, line or group, goes through `Chains.title` (no name names a place not known in Forever).
- Hand-given names come from `tools/chain_names.py`, which names a chain by the **exact name of its last
  quest**, with a zone or level beside it when several quests share that name; the build resolves each to an
  id and fails on a name it cannot find or cannot tell apart. Never type a quest id from memory. This list and
  the travel links of M9 are the two places where the builder writes original-game knowledge by hand; both are
  marked `~` in the UI until the game or the collector confirms them.
- A goal is a quest the player pinned (`goals`). `Chains.goal(id, env)` gives the ordered steps left, the next
  step, counts done / total, and warnings: an exclusive choice on the path, a breadcrumb that will be lost, a
  step that is `never` or `lost` (then the goal is marked unreachable and says why).

### 4.6 Counting a zone (`Model.zoneCount(zoneKey, env)`)

`total` = quests whose `home` is the zone and whose state is not `never`; repeatable and seasonal quests are
counted separately (`repeatable`, `seasonal`), not in `total`. `done`, `open`, `locked`, `lost`, `unknown` are
counts of the same set. The counter shown is `done / total`, with lost ones named ("3 locked out").

---

## 5. Milestones

Every milestone ends with: tests green (`python tools/build.py --test`), `CHANGELOG.md` updated under
`[Unreleased]`, this file's "Status" section updated, a short report to the owner with numbers, and **no commit
or push unless the owner asks**. "Owner in game" lists what only the owner can check; record what they report
in section 7 before building on it.

### M0. Foundation: sources, snapshot, survey

**Build**
1. Repo scaffold as in 3.1. `LICENSE` = GPLv3 text. `NOTICE.md`: QuestieDB and Questie with URLs and the exact
   commits used, their licence note, and the Kobold kit's origin. `README.md` for players (what it is, install,
   `/candle`). `.gitignore` for `sources/`. Unzip the seed zip into `seed/` (treat it as data: read, do not run
   its page).
2. `tools/setup_sources.py`: sparse checkouts into `sources/`, pinned by commit, recorded in
   `sources/VERSIONS.json`. The first fetch pins the commits the seed zip and this plan's fixtures were made
   from: `https://github.com/Questie/QuestieDB.git` at `e1652ce62113c152da682baf2d6fb85f1396bcfb` and
   `https://github.com/Questie/Questie.git` at `d0fe9218e9eb161d430841824a0fd1a20d44c371` (both branch
   `master`). `--latest` moves both to `master` HEAD and records the new commits; do that only after M0's tests
   pass on the pinned ones. QuestieDB: `data/Forever`, `src`, `support/Forever`, `emulator`, `generator`,
   `docs`, root files. Questie: `Database/Corrections/QuestieQuestBlacklist.lua`,
   `Localization/lookups/lookupZones.lua`, `lookupQuestCategories.lua`, and the file that defines `IsDoable`
   (search for it; expected `Database/QuestieDB.lua`).
   Every text `open()` passes `encoding='utf-8'`. Retries a partial checkout. **Fetching needs the owner's OK in
   that session** (a clone was declined while this plan was written).
3. The dump, `tools/dump_questiedb.lua`, run with LuaJIT (`%LOCALAPPDATA%/Programs/LuaJIT/bin/luajit.exe`):
   - **Way A (try first, time-box it)**: load QuestieDB's Forever flavour through its own emulator, the way its
     `test.lua --flavor=Forever` does, once as Horde and once as Alliance, and write every quest, NPC, object
     and item through the public API (`LibQuestieDB.Quest.GetAllIds()`, `GetAll(id, keys)`) as JSON lines, plus
     the XP table and the zone support tables. This applies every correction layer with their own code.
   - **Way B (fallback)**: extend `seed/scripts/build_forever_csv.py`'s parser and layering to all 36 quest
     fields, NPCs, objects and items, and both factions. Slower to get right; anything its parser cannot evaluate
     statically is listed in the build report, never dropped silently.
   - Either way the result is `sources/dump/{quests,npcs,objects,items,xp,zones}.json` for each faction, and
     `sources/dump/origins.json` from `tools/origins.py` (3.4): for every entity and field, the last layer whose
     file sets it. The origin pass reads ids and field keys only, so it works whichever way produced the values.
4. `tools/make_data.py`: dump to `KoboldsCandle/Data*.lua` as in 3.4 and 3.5, plus `tools/out/shipped.json`
   (exactly the records it packed, git-ignored) and `tools/build_report.txt` (counts, sizes, unmapped spawns,
   cut cycles, race- or class-keyed dynamic corrections not applied, quests without level / XP / text / starter,
   per-zone counts). `Data*.lua` are committed, so the addon and most tests work without `sources/`.
5. `KoboldsCandle/DB.lua`, `tests/lua/client.lua` (3.7), `tests/lua/widgets.lua` (copied), `tests/lua/db_test.lua`.
6. `KoboldsCandle.toc` (`## Interface: 16001`, `## SavedVariables: KoboldsCandleDB`, title "Kobold's Candle"),
   `Core.lua` (namespace `KoboldsCandleNS`, typed readers, `/candle`), `Survey.lua` (`/candle survey`).
7. `tools/build.py`: dump, origins, make data, tests. `--data` only re-bakes; `--test` runs everything. When
   `sources/` is absent it skips the dump and the tests that need it, **printing each skipped test by name**,
   and tests the committed `Data*.lua`.

**The survey** (`/candle survey`, saves under `collect.survey`, prints a summary and what to look at):
- existence (`type(...)`) of every function named in 2.3 and 2.4, and of `PlayerModel`, `ModelScene`,
  `C_Reputation.*`, `C_SkillInfo.*` (list the table's keys), `C_PlayerInfo.GetContentDifficultyQuestForPlayer`,
  `GetQuestDifficultyColor`, `C_TooltipInfo.GetHyperlink`, `WorldMapFrame.GetCanvas`, `AddDataProvider`; for
  each event named in 2.3, whether `pcall(frame.RegisterEvent, frame, name)` succeeds;
- the character: side, race id and name, class id, level, map, position, client build, interface number;
- completed quests: count and the first 20 ids; quest log: every entry's `GetInfo` fields;
- for 12 quest ids **not in the log**, chosen by plain criteria from `DB` and the completed list (4 that are in
  the completed list; 4 not completed whose level is within 2 of the character's; 4 whose `minLevel` is at
  least 10 above the character): `RequestLoadQuestByID`, then on `QUEST_DATA_LOAD_RESULT` every getter of U1
  and U2 with its returns;
- U7: `GetQuestDifficultyColor(level)` for the character's level -12 to +12 and
  `GetContentDifficultyQuestForPlayer` for the 12 ids, when they exist, with `GetTrivialRange()`;
- U9: when the world map is next opened, one plain test frame of ours is parented to the map canvas at the
  centre for that session; the summary asks the owner whether it sits at the centre of each map they open and
  whether "action blocked" ever appears while using the map and quest log;
- U5: the names from `GetTaxiNodesForMap` marked discovered are printed; the owner says whether they match the
  flight paths the character really has;
- for the same ids `C_TooltipInfo.GetHyperlink("quest:<id>")` lines;
- maps: `GetMapArtLayers`, `GetMapArtLayerTextures`, `GetExploredMapTextures`, `GetMapChildrenInfo`,
  `GetMapRectOnMap` for the current zone, its continent and the world;
- taxi: `GetTaxiNodesForMap` for the current map;
- a `PlayerModel` test frame shown for 5 seconds with `SetCreature` on a quest giver id from `DB` in another
  zone, and one in this zone; the owner says whether a model appeared.
Everything behind `pcall`; a missing call is recorded as missing. `tests/lua/survey_mock.lua` runs it against a
stand-in.

**Tests** (fixtures as of QuestieDB `4dbb824`; if upstream changed one, check upstream and update the fixture,
do not weaken the test)
- Quest 788 "Cutting Teeth": starter and ender NPC 3143, min level 1, level 2, creature objective 3098.
- Quest 2 "Sharptalon's Claw": level 30, min level 20, XP 2450.
- Quest 16 "Give Gerard a Drink": Alliance (races include Skyborne Alliance), repeatable, item objective 159.
- NPC 234 "Gryan Stoutmantle": side "A", a spawn within 0.1 of 56.33, 47.52 on Westfall's map.
- Maps 2482, 2521, 2524, 2548, 2652 exist as zones named Mount Hyjal, Zephras Isle, Darkspear Islands,
  Riverglades, Shen'dralas.
- Cross-check with `seed/data/forever_horde_all.csv`: of its 3,546 quest ids at least 99% exist in the Horde
  view with the same name, level and required level; every difference is listed in the report.
- Every quest id named in any relation field exists or is listed in the report; no prerequisite cycle is left
  uncut and each cut edge is in `DB.cuts`; every record `DB` decodes equals its record in
  `tools/out/shipped.json` (round trip, after conversion and thinning, not against the raw dump); `q.opens` is
  the exact reverse of `preAll` / `preAny` / `parent`; data size within budget.
- The four fixtures above also hold in the Alliance and Horde views where the quest exists for that side.

**Done when** `python tools/build.py --test` passes with `sources/` present, passes with it absent (source tests
reported as skipped), and the addon loads in the stand-in.
**Owner in game**: install (copy `KoboldsCandle/` into `Interface/AddOns/`, restart), `/candle survey`, say
whether the two test models appeared, `/reload`, send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua`.
The builder writes the answers into section 7 and adjusts later milestones where a table in this plan says so.

### M1. The logic, in chat

**Build** `Rules.lua`, `Xp.lua`, `Labels.lua`, `Chains.lua`, `Model.lua` (4.1 to 4.6) and `Game.lua`:
- `Game.env()`: side (`UnitFactionGroup`), race and class (`UnitRace`, `UnitClass` ids mapped to Candle's sets;
  Skyborne ids from QuestieDB's `expansions.lua`), level, `done` (`C_QuestLog.GetAllCompletedQuestIDs`, cached,
  refreshed on `QUEST_TURNED_IN`), `log` (walk `GetNumQuestLogEntries` / `GetInfo`, `IsComplete`, `IsFailed`),
  skills and reputation per the survey (U6; until known they are `nil` = not known), `trivial`.
- Saves the character under `chars` at login and on every turn in. `Game.env(charKey)` builds an `env` from a
  saved character for viewing an alt (log empty, skills and rep not known).
- Chat commands, all printing the same rows the pages will show: `/candle quest <id or name>`, `/candle zone
  [name]` (default: where you stand), `/candle count`, `/candle chain <id or name>`, `/candle find <text>`.

**Tests** `tests/lua/rules_test.lua`: one synthetic quest set covering every row of the state table, every
relation field, `nil` env values giving `unknown`, both factions, the Skyborne race bits, XP brackets and
rounding for levels 1 to 60, colours, labels, `before` ordering with an "any of" group, a cut cycle, goal
warnings, zone counts. `tests/lua/game_mock.lua`: `Game.env()` against a stand-in client, with each optional
call missing in turn. The no-automation grep test (3.8).

**Done when** tests pass and the chat output for a real zone reads sensibly in the stand-in.
**Owner in game**: `/candle count` in the current zone and `/candle quest` on a quest they know; report anything
that disagrees with the game (wrong state, wrong level, a quest that does not exist).

### M1b. Rewards and missing facts from Wowhead (off-game)

The owner wants rewards and the like to come from research, not from playing each quest. This milestone can
run any time after M0 and does not block M2.

**Build** `tools/fetch_wowhead_quests.py`, modelled on Kobold's `fetch_wowhead.py` (Playwright driving the
installed Edge, **a visible window**, a few seconds between pages, every page's result cached in `wowhead/` so a
stopped run resumes and nothing is fetched twice; `encoding='utf-8'` everywhere).
1. **Probe first (settles U12)**: load one quest list page (`https://www.wowhead.com/forever/quests`, then one
   zone or category list reached from it) and one quest page (`/forever/quest=2`). Save everything the page's
   script holds for quests (`g_listviews` and any per-quest data object) and write into section 7: the exact
   field names found for level, required level, side, XP, money, reward items, choice items, reputation, type or
   tag, category, start and end, and series. Do not assume a field name before it has been seen.
2. **If list rows carry the rewards**: fetch the lists category by category (lists are cut at a row limit, so
   narrow by zone or category until each list is whole; the page's own note says when one is cut). About 120
   page loads.
3. **Only for quests still missing a wanted field**: fetch that quest's own page, at most 300 a run, a run a
   day, resumable. Before starting step 3 for more than 300 quests, tell the owner the count and the time it
   will take and wait for a yes.
4. `wowhead/quests.json`: per quest id only **facts**: levels, side, XP, money, reward item ids and counts,
   choice item ids and counts, reputation gains, tag (elite, group, dungeon, raid), start and end ids, series
   ids. **No description or dialogue text is saved** (that text is Blizzard's; objective text already comes
   from QuestieDB).
5. `make_data.py` lays it over the snapshot as origin `wowhead` by the rule in 3.4, and adds quests Wowhead has
   that the snapshot lacks to the report (not to the data, until the owner says).
6. `NOTICE.md` names Wowhead as the source of those facts.

**Tests** `tests/py/test_wowhead.py` on saved sample pages (no network in tests): parsing, the overlay rule, a
`classic` value replaced, a `trace` value kept and reported.
**Done when** the build report shows how many quests now have rewards, money and XP, and how many still lack each.
**Owner**: an Edge window opens while it runs; say yes before any run of more than 300 quest pages.

### M2. The window: Zones table and quest details

**Build** `CandleUI.lua` (copied kit), `CandleShell.lua`, `PageZones.lua`, `PaneQuest.lua`, `CandleEntry.lua`
(minimap button, addon compartment entry, key binding, `/candle`).
- Window about 1060 x 640, resizable, rail of pages: Now, Zones, Goals, Search, Settings (pages not built yet
  show an empty state saying which milestone brings them).
- **Zones page**: left, a list of zones grouped by continent, then Dungeons, Raids, Classes, Professions,
  Seasonal, Other; each line shows `done / total` and the zone's level range (10th to 90th percentile of its
  quests' levels). The map replaces this list's top part in M5. Right, the zone's quest **table**: Quest (name
  with state colour and marks), Level, Needs (min level), XP (at your level, full in the tooltip), Rewards
  (money and reward items from Wowhead or the game, reputation from the data, "not known yet" where neither has it; the first
  column to give way when the pane is open), Labels, Starts at (giver and hub), State. Sortable by every
  column; default: hub, then level. Controls: Show (Everything | Can take | Not done | Done | Ignored), My
  faction switch (default on: quests the other faction alone can take are listed only when it is off), Find.
  Quests marked "ignore" stay in every list, dimmed, unless a "Hide ignored" switch is on (default off).
- **Hubs** are logic, built here: `Model.hubs(zoneKey)` groups the zone's starters whose spawns lie within 6 map
  units of each other (single-link on the first spawn of each) and returns `{ {key, name, x, y, givers}, ... }`.
  A hub's name is "near <the giver with most quests>" until the collector has recorded a sub-zone text there
  (M3), which then replaces it. Sections "Starts here, belongs to <zone>" and "Repeatable".
  Nothing else is hidden by default.
- **Details pane** (right side of the split, opened by a click on a row, folded by a second click):
  name, labels, state line; Level and level needed; **XP at every bracket** (4.2); **Requirements** checklist
  (one line per reason, tick or cross, clickable when it names a quest; then any `suggest` quests as "players'
  readings suggest this needs <X>: not confirmed"); **Needs first** (the chain before, with states, clickable);
  **Opens** (direct); Starts at and Ends at (name, title, zone, coordinates, a "Pin on
  map" button (a pin of Candle's, `NS.Pins.add`; it never sets the game's own map pin, S27)); Objectives; Rewards (XP, reputation;
  money and items once the collector has them, else "not read yet"); Chain (n of m); Data (where the values came
  from, `~` meaning); buttons Mark done, Ignore, Set as goal.
- Marks: `~` estimate or inherited, `*` your own mark, `?` not known; a `?` button beside the page name lists them.
- Viewing another character: a "Character" dropdown in the window's title area lists saved characters; states
  then come from the saved `env`.

**Tests** `tests/lua/zones_mock.lua`, `pane_mock.lua`: rows for a synthetic zone in every filter; the table fits
at the smallest window in each Row size; the pane's rows for a quest of each state; a click toggles the pane;
viewing a saved character changes states. `ui_test.lua` from the kit still passes.
**Done when** the window works in the stand-in end to end.
**Owner in game**: screenshots of the Zones page and the pane; sizes and positions are guesses until seen.

### M3. Collector, import, "not in the database"

The collector is the **second** source, not the first: the shipped data must already be whole from QuestieDB and
Wowhead. What the game shows confirms it (origin `game`), corrects it, catches quests no site lists, and
measures what no site has (XP by level difference, time taken, where a giver really stands).

**Build** `Collect.lua` (silent; `/candle collect` prints a summary, `/candle collect chat on` shows lines):
- `QUEST_DETAIL` / `QUEST_PROGRESS` / `QUEST_COMPLETE`: quest id, title, the texts and rewards that U1 found
  readable, the giver from `UnitGUID("npc")` or `"questnpc"` (kind and id parsed from the GUID), the player's map
  and position as the giver's place, `GetSubZoneText()`.
- `QUEST_ACCEPTED`: id, time, player level; tag, group size, difficulty level, objectives.
- `QUEST_TURNED_IN`: id, xpReward, moneyReward, player level, seconds since accept (same session only), the
  ender as above.
- Every gossip or greeting window: the giver and the list of quest ids it offers and has active
  (`C_GossipInfo.GetAvailableQuests`, `GetAvailableQuestInfo`), with the time. This is the evidence for
  prerequisites: "offered after X was done".
- A quest id the game shows that `DB` lacks goes to `collect.unknown` with everything read.
- Per map visited: explored textures (U4), zone-to-zone moves on foot (`edges`), taxi nodes known.
- Saved shapes and caps are those of 3.6, exactly. From this milestone `DB.quest` lays the player's own
  `collect.quests[id]` over the shipped record (title, level, tags, texts, rewards, giver, position) with origin
  `game`, so friends who never run the import still see what their own game showed.
- The import merges every file's `explored` into `collected/explored.json`
  (`[uiMapID] = { "w;h;offsetX;offsetY;fileID,..." }`, duplicates removed), which `tools/make_reveal.py` (M5)
  uses for any map its own table lacks, and writes `collected/suggestions.json`
  (inferred prerequisites, shipped as `q.suggest`), measured XP factors by level difference (U8: a factor
  replaces the Classic one in `Xp.FALLOFF` once 5 turn-ins at that difference agree within 2%), and hub names.
- If U2 says quests can be read without being in the log: `/candle mine` reads every `DB` quest id slowly
  (at most 10 a second, stops on combat or when asked), saving title, level, tag, objectives and whatever reward
  values come back. It is a read, started by the player, with a progress line. If U2 says no, this is not built.
- `tools/import_collected.py <saved file>...`: merges into `collected/*.json` (per quest: the newest reading per
  client build wins, conflicting readings are both kept and reported), and writes
  `collected/suggestions.md`: prerequisites inferred from offers, XP factors by level difference, positions that
  differ from the shipped ones by more than 2 map units, unknown quests. **Nothing inferred is applied
  automatically**; hard facts read from the game (title, level, XP, money, reward items, tags, giver id, position)
  are laid over the snapshot by `make_data.py` as origin `game`.
- UI: an "Unlisted" section at the end of a zone's table for `collect.unknown` quests seen there; a Data card in
  Settings (what was collected, how to send the file).

**Tests** `tests/lua/collect_mock.lua` (each event with realistic payloads shaped like the survey's, each optional
call missing in turn, saved shapes exact), `tests/py/test_import.py` (merge, conflict, overlay, suggestions).
**Owner in game**: play normally for a session, send the saved file; the builder checks real payloads against the
stand-in and fixes the stand-in first.

### M4. Now, Search, counters, alerts

**Build**
- **Now page**: "Here" (the zone you stand in: can take, in your log, ready to turn in, soon) and "At your
  level" (every zone with quests you can take that are not grey: zone, count, level range, XP available, sorted
  by count; a click opens the zone). No route, no order of play.
- **Search page**: by quest name, NPC name, item name, zone; results in the same table; `/candle find`.
- **Collection log** line on Zones and a Summary card on Now: done / total per zone, continent and overall, with
  repeatable and seasonal counted apart and "locked out" named.
- Level-up: one chat line, "Level 27: 5 more quests open to you (/candle)". Nothing on turn in. A setting turns
  it off.
- Settings page: Row size, Soon window (levels), My faction default, level-up line, minimap button, reset.

**Tests** `now_mock.lua`, `search_mock.lua`; counts agree with `Model.zoneCount`.

### M5. The map

**Build** `CandleMap.lua` (the widget), `PageZones.lua` (uses it), `Pins.lua`.
- Candle's own map inside the Zones page, drawn from `C_Map.GetMapArtLayers` and `GetMapArtLayerTextures` tiles:
  world, continent, zone. Zone hit areas on a continent come from `GetMapChildrenInfo` + `GetMapRectOnMap`
  (highlight on hover with `GetMapHighlightInfoAtPosition` when it gives a texture, else a plain outline); a
  click opens the zone, right click goes up. Each zone shows its `done / total`.
- **No fog** (see 2.6): every map is drawn fully explored from `KoboldsCandle/DataMaps.lua`, a table of the
  game's own map pieces: `[uiMapID] = { "w;h;offsetX;offsetY;fileID,fileID,..." }`, the same shape
  `GetExploredMapTextures` returns, drawn over the base tiles. `tools/make_reveal.py` builds it. Its source is
  U11, settled **before** this milestone's map work starts, in this order:
  1. The Forever client's own tables (`WorldMapOverlay`, `WorldMapOverlayTile`, `UiMapArt`, `UiMapXMapArt`) as
     CSV for build 1.60.x, put in `sources/dbc/`. Try `wago.tools` in the Playwright Edge window (a plain fetch
     was refused); if it lists the Forever build, the script downloads the four tables; if a browser is needed,
     the owner saves the four CSVs by hand. Join them into the table above and write the column names found
     into section 7.
  2. If the Forever build is not published anywhere: a fog addon that already draws Forever's maps explored,
     **only if its licence allows reuse** (read the licence file; "all rights reserved" means no), credited in
     `NOTICE.md`. Ask the owner which one they use.
  3. Until one of those lands, and for any map they lack (new Forever zones are the likely gap): the pieces any
     character has recorded (`collect.explored` live, `collected/explored.json` shipped). Such a map shows
     whatever is known and a quiet note.
  The result is checked against the game: for every map the owner's character has explored, each piece
  `GetExploredMapTextures` returned must be in the table with the same size, offset and file ids
  (`tests/py/test_reveal.py`, using the survey's and collector's recordings as the fixture).
  Givers, hubs and pins never depend on the reveal.
- On a zone: quest givers as small markers (on by default for the zone's own map, a switch turns them off),
  grouped by `Model.hubs` (M2); hover lists the giver's quests with states; a click filters the table to that
  giver or hub. "Show route" on an NPC with `paths` draws its
  path as a line.
- **Pins by request**: "Pin on map" on a giver, ender, or (M8) an objective adds a Candle pin to **Candle's map
  and to Blizzard's world map**: a candle-flame marker with a letter, coloured by kind (starts, ends, objective,
  item source), any number at once, a legend and "Clear pins" in Candle. The art is Candle's own:
  `tools/make_art.py` writes `KoboldsCandle/Art/pin.tga` and `pin_ring.tga` (64 x 64, 32-bit uncompressed TGA,
  white on transparent, written with the standard library) and the addon tints them. A texture that fails to
  load cannot be detected from Lua (it shows as a green square), so the owner's first screenshot decides; the
  fallback is a tinted plain square with the letter. On Blizzard's map the pins are plain
  frames of ours parented to the map canvas and re-placed when the map changes (`hooksecurefunc`); no Blizzard pin
  pool or data provider. If placing them there fails, the pins stay on Candle's own map only and one chat line
  says so, once a session; `/candle pins world on` tries again. Candle never sets, moves or clears the game's own
  map pin (`C_Map.SetUserWaypoint`) and super-tracks nothing: not from a refresh, an event, a timer, a login or a
  click (S27, M1-085, 2026-12-14; whether a click of the player's may ever set it is the owner's, M1-079-D1). If
  the owner's test shows taint or misplacement (U9), `/candle pins world off` keeps them on Candle's map only.

**Tests** `map_mock.lua`: tile layout maths for a layer of known size, zone rect hit testing, hub clustering on
fixed points, pin placement and re-placement, the union of explored overlays, no call on a Blizzard pin pool.
**Owner in game**: screenshots of world, continent and zone; whether textures draw, pins sit right on both
maps, and anything shows "action blocked". This milestone is the most likely to need a second pass.

### M6. Chains and goals

**Build** `PageGoals.lua`: named chains with progress (`tools/chain_names.py`, baked into the data: attunements, keys, class lines, the
Forever-new story lines; names resolved at build time), every chain of 3 or more quests listed by zone, a chain's
ordered checklist, the forward view, pinned goals with next step, counts and the warnings of 4.5. The details
pane gains "Taking this locks out <X>" and "Do <breadcrumb> first or lose it" lines. Copy as text
(`/candle copy`) for a chain.
**Tests** `goals_mock.lua`; build fails on an unresolved chain name.

### M7. The web view

**Build** `Graph.lua` (logic: layered layout of a chain or of one quest's neighbourhood, depth 2 by default:
longest-path layers left to right, barycentre ordering to reduce crossings, coordinates for nodes and edge
segments) and `PageWeb.lua` (nodes as small frames coloured by state, edges as `Line` objects with a plain
texture fallback, pan by drag, zoom steps, a click selects and opens the pane, "Expand" one level at a time).
Cap at 150 nodes on screen with a note. "Web" button on the pane and on a chain.
**Tests** `graph_test.lua`: fixed small graphs give fixed layers and no overlapping nodes; an "any of" group
draws as one junction; the cap holds.

### M8. Where objectives are, and pictures

The research the owner asked for is done for locations: QuestieDB carries, for Forever, the spawn points of the
NPCs and objects quests name and the drop and vendor sources of quest items (2.1), the same data Questie draws
from, with the same caveat that new content is still being filled in. Pictures depend on U3.
**Build**: objectives in the pane list their targets (NPC, object, or item with its
drop sources and vendors, from `DB`), each with zone, number of known spots and "Pin on map" (pins the spots,
thinned to 25, as one kind of pin). If U3 passed: a model picture of the giver in the pane and of a mob
objective on hover (`PlayerModel:SetCreature`), with the plain text kept when no model appears within a
second. If U3 failed: no pictures; write up what was tried in section 7 and leave it.

### M9. Getting there

**Build** `Travel.lua`: a zone graph (walking borders, boats, zeppelins, the tram, capital links) as generated
data from `tools/travel_links.py`: a hand-written table of zone names resolved to maps at build time (the
second allowed hand-written list, see 4.5; every link is `~` until the collector's `edges` or
`C_Map.GetMapLinksForMap` has shown it), new Forever zones added only from the collector's `edges` or the
owner's word (U10). `Travel.route(fromMap, toMap,
env)` gives the fewest-links path as text ("Durotar > Orgrimmar > zeppelin to Grom'gol > Stranglethorn Vale")
and names the nearest flight point the character knows in the target zone (`chars[...].taxi`, U5). Shown in the
pane under Starts at ("How to get there") and on a zone. Text only.
**Tests** `travel_test.lua`.

### M10. "I want X XP" (research first)

Do not build before a written proposal the owner has read. The collector has been timing quests since M3
(accept to turn in, same session), so by now there is real data. The proposal must state: the pool (quests the
character can take now, not grey, in zones reachable per M9), the estimate of minutes per quest (measured
medians where there are at least 5 readings, a stated guess by objective type elsewhere, always marked `~`),
how travel is counted, and how the result is shown (a ranked pool the player picks from, never an ordered
route). Then build it as a section of the Now page.

### M11. Release

README for players, `NOTICE.md` complete, licence headers, version 1.0, a `publish` note. Create the public
repo and push **only when the owner asks**; commits use the no-reply address.

---

## 5b. Second wave (started 2026-11-15): who owns what, and the contracts between the parts

Six sessions build M2 to M6 at the same time in one folder with no branches. **A session edits only the files it
owns.** A change it needs in someone else's file goes under "Requests" in its notes, and it works around the gap
from its own files (a guard, a fallback, a wrapper). Nobody edits `KoboldsCandle.toc`, `PLAN.md`, `CLAUDE.md` or
`CHANGELOG.md`: the planning session merges those from the notes. Nobody commits.

| Session | Milestone | Owns (may create and edit) | Notes file |
|---|---|---|---|
| zones | M2 | `PageZones.lua`, `PaneQuest.lua`, `QuestTable.lua`, `Model.lua`, `CandleShell.lua`, `CandleUI.lua`, `CandleEntry.lua`; tests `zones_mock`, `pane_mock`, `model_test`, `shell_mock`, `ui_test`, `fixtures_zones.lua` | `notes/zones.md` |
| collect | M3 (game side) | `Collect.lua`, `Core.lua`, `Game.lua`, `Survey.lua`; tests `client.lua`, `collect_mock`, `core_mock`, `game_mock`, `survey_mock`, `noauto_test` | `notes/collect.md` |
| data2 | M3 (import, overlays) + data fixes | `tools/make_data.py`, `origins.py`, `build.py`, `import_collected.py`, `wowhead_facts.py`, `DB.lua`, `Labels.lua`, generated `Data*.lua` except `DataMaps.lua` and `DataChains.lua`, `collected/`; tests `db_test`, `tests/py/test_data_*`, `test_import`, `test_wowhead` | `notes/data2.md` |
| now | M4 | `PageNow.lua`, `PageSearch.lua`, `PageSettings.lua`, `Now.lua`, `Counts.lua`, `Alerts.lua`; tests `now_mock`, `search_mock`, `counts_mock` | `notes/now.md` |
| mapwidget | M5 | `CandleMap.lua`, `Pins.lua`, `tools/make_reveal.py`, `make_art.py`, `KoboldsCandle/Art/`, `DataMaps.lua`; tests `map_mock`, `tests/py/test_reveal` | `notes/mapwidget.md` |
| goals | M6 | `PageGoals.lua`, `Goals.lua`, `Chains.lua`, `Rules.lua`, `Xp.lua`, `Chat.lua`, `tools/chain_names.py`, generated `DataChains.lua`; tests `goals_mock`, `chains_test`, `rules_test`, `xp_test`, `chat_mock`, `fixtures_logic.lua` | `notes/goals.md` |

The planning session owns `KoboldsCandle.toc`, `tests/lua/toc_mock.lua`, `tests/lua/real_mock.lua`, `PLAN.md`,
`CLAUDE.md`, `CHANGELOG.md`. `tests/lua/widgets.lua` is frozen. A test that needs a stand-in the shared
`client.lua` lacks defines it in its own test file after `client.install()`.

Planned load order (the `.toc` is merged at the end): `Data*.lua`, `DataChains.lua`, `DB.lua`, `Core.lua`,
`Rules.lua`, `Xp.lua`, `Labels.lua`, `Chains.lua`, `Model.lua`, `Now.lua`, `Game.lua`, `Goals.lua`, `Counts.lua`,
`Collect.lua`, `Survey.lua`, `Alerts.lua`, `Chat.lua`, `CandleUI.lua`, `CandleShell.lua`, `CandleMap.lua`,
`Pins.lua`, `QuestTable.lua`, `PaneQuest.lua`, `PageZones.lua`, `PageNow.lua`, `PageGoals.lua`, `PageSearch.lua`,
`PageSettings.lua`, `CandleEntry.lua`. A file must not read another module at load time, only inside functions
(a page file may call `NS.page`, `NS.addSettingsCard` and `NS.command` at load).

**Contracts between the sessions.** Each name below is built by its owner exactly as written. Every other session
calls it only after `type(x) == "function"` (or `"table"`) and has a plain fallback, so each part works and is
tested alone; its mock also runs once with the owner's real file loaded when that file exists.

- **Quest table (zones)**: `NS.QuestTable.columns([opts]) -> column defs` for `UI.table` (keys `quest`, `level`,
  `needs`, `xp`, `rewards`, `labels`, `starts`, `state`, with `drop` numbers; `opts.zone = true` adds a Zone
  column for lists that cross zones) and `NS.QuestTable.rows(ids, env [, opts]) -> rows`, each with `key = id`,
  `quest = id`, the cells, `tip`, `menu` (Mark done, Ignore, Set as goal, Pin giver). Every page that lists
  quests uses these, so a quest looks the same everywhere. As built: a row's texts are in `row.cols` (one per
  column) and `row.cell` (by key), so pass the same `opts` to `columns()` and `rows()`; `rows()` applies the
  Zones filters when `opts` carry them, with My faction on unless `myFaction = false` (`filter = false` skips
  all, `sort = false` keeps the order of `ids`).
- **Quest pane (zones)**: `NS.QuestPane.use(pageDef) -> pageDef` adds the pane's `detail*` fields to a page
  definition before `NS.page{}`: a click on a row with `row.quest` opens that quest on the split's right side.
  `NS.QuestPane.rows(id, env) -> rows` (the pane's content as rows, for tests and `/candle print`),
  `NS.QuestPane.show(id)` (open a quest from anywhere: on the showing page when it has the pane, else on Zones
  in the quest's home zone), `NS.QuestPane.section(fn)` where `fn(id, env) -> rows | nil` adds a section at the
  end of the pane (how other sessions add lines without editing `PaneQuest.lua`).
- **Zones page (zones)**: `NS.Zones.open(zoneKey [, opts])` shows the Zones page on that zone; `opts.giver` /
  `opts.hub` filter its table. `NS.Zones.current() -> zoneKey`.
- **Map (mapwidget)**: `NS.Map.create(parent, opts) -> map` with `opts.onZone(zoneKey)`, `opts.onGiver(giverKey,
  hubKey)` (giver keys as the collector's: `"n:3143"`, `"o:123"`), `opts.countText(zoneKey) -> text | nil`.
  `map.frame`; `map:Layout(w, h)` (any size from 240 x 160, the map keeps its shape inside it);
  `map:Show(zoneKey | uiMapID | nil)` (nil = the world); `map:Current() -> uiMapID, zoneKey | nil`;
  `map:SetMarkers(on)`; `map:Highlight(giverKey | hubKey | nil)`; `map:Refresh()`; `map:Rows() -> rows` (what it
  shows, for tests). The zones session places the widget on its page and passes the callbacks; the mapwidget
  session never edits `PageZones.lua`.
- **Pins (mapwidget)**: `NS.Pins.add{ kind = "start" | "end" | "objective" | "source", map = uiMapID, x, y, text,
  quest = id, key = "n:3143" } -> pinId` (x, y in the units `DB.npc(id).spawns` uses), `NS.Pins.remove(pinId)`,
  `NS.Pins.clear()`, `NS.Pins.list() -> pins`, `NS.Pins.find(key, quest) -> pinId | nil`, `NS.Pins.onChange(fn)`.
  The pane's "Pin on map" calls `NS.Pins.add`; without it the button is not shown, never
  `C_Map.SetUserWaypoint` (S27, M1-085).
- **Counts (now)**: `NS.Counts.zone(zoneKey [, charKey]) -> count | nil` (nil = still counting; the count table is
  `Model.zoneCount`'s), `NS.Counts.continent(uiMapID)`, `NS.Counts.total()`, `NS.Counts.onChange(fn)`. It judges
  at most 200 quests a frame (3.5) and caches until `NS.envVersion()` moves. Pages that show `done / total` read
  it when it exists, else `Model.zoneCount` directly.
- **Goals (goals)**: `NS.Goals.has(id [, charKey])`, `NS.Goals.add(id)`, `NS.Goals.remove(id)`, `NS.Goals.list([charKey])
  -> ids`, `NS.Goals.onChange(fn)` (saved as `KoboldsCandleDB.goals[charKey]`, 3.6). `Chains.warnings(id, env) ->
  { { text, level = "warn" | "info", quest = id } }` ("Taking this locks out X", "Do X first or lose it"), which
  the goals session also adds to the pane through `NS.QuestPane.section`. Chain names come from `NS.DataChains`
  (generated by `tools/chain_names.py`), read by `Chains.lua`.
- **Collector (collect)**: saved shapes exactly as 3.6. `NS.Collect.unknownIn(zoneKey) -> { { id, t, lv, giver,
  x, y } }` (quests the game showed that `DB` lacks, seen in that zone), `NS.Collect.summary() -> rows`,
  `NS.Collect.onChange(fn)`. It never writes `chars` (Game does).
- **Data (data2)**: `DB.quest` lays the player's own `KoboldsCandleDB.collect.quests[id]` over the shipped
  record as origin `game` (3.2); `DB.hubName(map, x, y) -> text | nil`; `q.suggest`; `DB.lua` reads the saved
  table through `NS.saved()` inside functions and calls `Model.resetHubs()` / `Chains.reset()` when the overlay
  changes. `tools/import_collected.py` reads the saved-file shapes of 3.6 and nothing else of the collector.
- **Settings**: every session adds its settings as a card through `NS.addSettingsCard`; `PageSettings.lua` (now)
  holds M4's own cards and does not replace the `settings` page.
- **Characters**: every page builds its `env` with `NS.env(NS.viewChar())`.

---

## 5c. Third wave (started 2026-11-15): the parts that do not wait for the survey

Three sessions, same rules as 5b: one folder, no branches, **a session edits only the files it owns**, a change
needed elsewhere goes under "Requests" in its notes with a guarded workaround in its own files. Nobody edits
`KoboldsCandle.toc`, `PLAN.md`, `CLAUDE.md`, `CHANGELOG.md`, `tests/lua/toc_mock.lua`, `tests/lua/real_mock.lua`
(the planning session merges those from the notes). `tests/lua/client.lua` and `tests/lua/widgets.lua` are
frozen: a missing stand-in is defined in the test's own file after `client.install()`. Nobody rebuilds or edits
the generated `Data*.lua`; the data scripts (`tools/make_data.py`, `origins.py`, `build.py`, `wowhead_facts.py`,
`import_collected.py`, `chain_names.py`) are nobody's this wave: a missing fact is a Request. Nobody commits.
Run tests with `python tools/build.py --test --no-build`.

| Session | Milestone | Owns (may create and edit) | Notes file |
|---|---|---|---|
| web | M7 | new `Graph.lua`, `PageWeb.lua`; `PageGoals.lua` (only to add "Web" on a chain), `Chains.lua` (additions only, no result changed), `CandleUI.lua` and `CandleShell.lua` (additions only); tests `graph_test`, `web_mock`, and the existing `goals_mock`, `chains_test`, `ui_test`, `shell_mock` | `notes/web.md` |
| objectives | M8 without pictures | new `Where.lua`; `PaneQuest.lua`, `Model.lua`, `Pins.lua`, `CandleMap.lua`, `DB.lua` (additions only); tests `where_test`, `where_mock`, and the existing `pane_mock`, `model_test`, `map_mock`, `db_test`, `zones_mock` | `notes/objectives.md` |
| xpplan | M10's proposal only | `notes/xp-planner-proposal.md`, `tools/research/` (analysis scripts, never run by the build) | the proposal itself |

Pictures (U3), `Travel.lua` (U5, U10) and `/candle mine` (U2) wait for the survey and are in no session.

Load order additions (merged at the end): `Graph.lua` after `Chains.lua`, `Where.lua` after `Model.lua` (both
logic: no game call), `PageWeb.lua` after `PageGoals.lua`.

**Contracts.** Built by the owner as written, called by others only behind `type()` with a fallback.

- **Web (web)**: `NS.Graph` is pure logic. `Graph.around(id, env, depth) -> graph` (one quest's neighbourhood,
  depth 2 by default), `Graph.chain(id | chainKey, env) -> graph`, `Graph.expand(graph, id, env) -> graph` (one
  level more from that node), `Graph.layout(graph [, opts]) -> { nodes = { { id, layer, row, x, y, w, h, state } },
  edges = { { from, to, kind, points = { {x, y}, ... } } }, junctions = { ... }, capped = n | nil }`. Edge kinds
  are 4.5's: `all`, `any` (one junction per "any of" group), `parent`, `next`, `breadcrumb`; an exclusive group
  is marked on its nodes, not drawn as edges. At most 150 nodes, with `capped` = how many were left out.
  `NS.Web.show(id [, { chain = true }])` opens the Web page on that quest (or its whole chain) from anywhere;
  `NS.Web.rows() -> rows` says what is on screen (for tests and `/candle print`); `/candle web <id or name>`.
  The page is registered with key `web`, after Goals in the rail, and uses `NS.QuestPane.use` so a click on a
  node opens the quest. It adds no automation: nodes show and open, nothing more.
- **Web button**: the web session adds it to a chain on the Goals page (its one edit of `PageGoals.lua`). The
  objectives session, which owns `PaneQuest.lua` this wave, adds "Web" to the pane's chain row and to a quest
  with no chain but something before or after it; both call `NS.Web.show` only when `type(NS.Web) == "table"`.
- **Where (objectives)**: `NS.Where` is pure logic over `DB`. `Where.targets(q, side) -> { { objective = i, kind
  = "npc" | "object" | "item", id, name, n, sources = { { how = "kill" | "use" | "drop" | "vendor" | "object",
  kind = "npc" | "object", id, name, level, places = { { map, zoneKey, zone, spots = n } } } } } }` (an item
  objective lists its drop sources, vendors and objects; an NPC or object objective has itself as the one
  source; `needItems` and `sourceItem` are listed the same way). `Where.spots(kind, id [, map]) -> { { map, x,
  y } }`, `Where.thin(spots, max) -> spots` (at most `max`, 25 by default, spread over the area, same result
  for the same input). Everything original-game is marked `~` by its `src` as elsewhere.
- **Objective pins (objectives)**: "Pin on map" on a source pins its spots in one zone as ONE pin entry of
  kind `objective` (or `source` for a vendor) carrying up to 25 spots, so it counts once against the 100.
  `NS.Pins.add` gains `spots = { {x, y}, ... }`; the old single `x, y` form keeps working. Candle's map and the
  world-map overlay (when that setting is on) draw every spot of the entry; removing the entry removes them all.
- **Pane (objectives)**: the Objectives section lists each objective's targets from `Where.targets` (name, how,
  zone, number of known spots, Pin on map), folded to the nearest zones first when there are many; "Not
  recorded" stays when the data has nothing. `Model.questDetail` carries the same as rows so `/candle quest`
  prints it.

As built (details in `notes/web.md` and `notes/objectives.md`):
- Graph: edges always run from the quest done first; one edge per pair, the stronger kind wins (`all` > `any` >
  `parent` > `next` > `breadcrumb`); a junction only when two or more alternatives are shown; exclusive rivals
  are neighbours (shown, marked) but never edges; `graph.left = { side, missing }`; also `Graph.restate`,
  `Graph.overlaps`, `Graph.neighbours`, `Graph.CAP`, `Graph.SIZE`. The cap keeps the quest asked for (breadth
  first from it). Web: `.expand`, `.click`, `.zoom`, `.fit`, `.summary`, `.menuItems`; `NS.Web.show(chainKey,
  { chain = true })` takes a chain key too.
- Where: a target also has `role` ("objective" | "need" | "given"), `text`, `credit`; `how` gains "credit" (a
  kill-credit NPC, worded "Counts for it:"); a source also has `levelMax`, `rank`, `side`, `spots`, `unmapped`,
  `home`, `known`. `Where.pinEntry(source, map, quest [, text])`, `Where.summary(side)`, `Where.MAX = 25`.
  `thin` is farthest-point sampling from the spot nearest the middle. "Nearest first" means the zone the
  character stands in, then the quest's own zone, then the zone with most spots: no distance is used.
- `Model.questDetail(id, env [, opts])` with row kinds `tsource`, `tplace`, `tnone`, `tmore`, `tsub`;
  `opts.unfold[key]` shows everything. Pins: `Pins.spotsOf(p)`, `Pins.count(p)`, `Pins.SPOTS = 25`; a
  several-spot entry's markers are drawn at 0.75 of a pin's size, each with the entry's letter.

---

## 6. Rules for whoever builds this

- Read this file and `CLAUDE.md` first. The parent folder's notes are about Kobold's Shiny, a different addon;
  its conventions that apply here are restated in `CLAUDE.md`.
- One milestone at a time, in order. M1 and M2 do not wait for the survey; anything marked U1 to U10 does.
- **Never state a game fact that is not in section 2 or 7.** If it is not there, probe for it at run time and
  degrade, and add the question to the next thing the owner checks in game. The only exceptions are the two
  hand-written lists of 4.5 (chain names, travel links), which are resolved by name at build time and shown `~`.
- When the owner reports one wrong value, fix it, then look for the same class of mistake everywhere.
- Never edit a generated file (`Data*.lua`). Change the script.
- Off-game tests cannot show a window: say plainly what was not seen in game.
- No new dependency (library, pip or npm package) without the owner's approval. Python standard library and
  LuaJIT only, plus Playwright with the installed Edge for the two fetch scripts (already installed for Kobold's
  Shiny; the owner asked for the Wowhead route on 2026-11-15).
- Fetching from a site: a visible browser window, unhurried, cached, resumable, facts only. Never more than 300
  single pages in a run without the owner's yes.
- Do not copy code or data tables from other addons except QuestieDB / Questie under GPLv3 as described, with
  credit. Do not use Auctionator's source (its authors ask AI tools not to).
- `git commit`, `git push` and tags only when the owner asks. Commit messages `type(scope): summary`.

## 7. Status and in-game findings

- 2026-11-15: plan written. Nothing built. Survey not yet run.
- 2026-11-15 (owner, after reading the plan): rewards and other missing facts should come from research such as
  Wowhead, not from playing the quests (M1b added, the collector became the second source); the map should be
  fog-free the way existing addons do it (2.6 and M5 rewritten, U11 added).

- 2026-11-15, first wave (six parallel sessions; each wrote `notes/<name>.md`, which holds the detail):
  - Built and passing off-game: `Core.lua`, `Game.lua`, `Survey.lua` (core session); `Rules.lua`, `Xp.lua`,
    `Labels.lua`, `Chains.lua`, `Model.lua`, `Chat.lua` (logic session); `CandleUI.lua`, `CandleShell.lua`,
    `CandleEntry.lua`, `Bindings.xml` (UI session). 12 Lua test files and 2 Python, 0 failures, including
    `tests/lua/toc_mock.lua`, which loads every `.toc` file in order, logs in, runs the first commands and
    reloads. **Nothing seen in game.**
  - The `.toc` lists those 12 files. `DB.lua`, the `Data*.lua` files and `DataMaps.lua` are added when the data
    and map sessions finish. The addon is installable now for the survey: it runs without data.
  - Still running: data (the dump through QuestieDB's own emulator works, about 2 s a faction, fixtures hold,
    124 quests differ between the two faction views), map, and the Wowhead list fetch (146 list pages).
  - Wowhead's lists are cut at 1,000 rows (a category list reported 6,225 found), so lists alone will not reach
    every quest; the session reports what they missed when the run ends.
  - `env.race` / `env.class` are Candle's own index (Human 1 .. Troll 8, Skyborne Alliance 9, Skyborne Horde
    10; class = the game's class id), agreed between the core and logic sessions; `DB.raceSet` / `DB.classSet`
    must return the same.
  - QuestieDB's fields 33, 34 and 36 are single quest ids, not lists (logic session, from `questMeta.lua`);
    the logic reads both forms.
  - Remote: `git@github.com:joemoffett1/Kobold-s-Candle.git` (set as `origin`; nothing committed or pushed).

- 2026-11-15, first wave complete. `python tools/build.py --test`: 19 test files, 0 failed, 0 skipped
  (with `sources/`). **Nothing seen in game.** Detail in `notes/data.md`, `notes/map.md`, `notes/wowhead.md`.
  - **Data**: 5,535 quests shipped (5,914 in QuestieDB, 379 blacklisted left out). Horde view 3,546 (the seed's
    exact count), Alliance view 3,846, 1,612 new in Forever. 6,996 NPCs, 1,026 objects, 3,826 items, 121 zones
    and categories. All `Data*.lua` 4.55 MB (54% of the budget), no spawn thinning needed. 0 prerequisite
    cycles. The dump went Way A (QuestieDB's own emulator under LuaJIT), with a workaround for LuaJIT's limit
    of 65,536 constants per function. 8 class-keyed dynamic corrections are not applied (quests 8315, 8978,
    8977, 8998, 8997, 9015). Seed cross-check 3,544 of 3,546.
  - QuestieDB objectives carry **no counts** (only reputation has its value); "kill 10" is in the objective
    text only. Still missing after the Wowhead overlay: XP on about 720 quests, objective text 568, starter
    126; 198 quests have neither zone nor starter (zone key `s0`).
  - **U12 answered**: see 2.4. Wowhead has 6,225 Forever quests; lists are cut at 1,000 rows and the site
    ignores negative sort categories, so 146 category lists plus 12 level bands reached all of them. Rewards
    or choices on 2,409, money 1,409, XP 5,126, reputation 3,628, a type tag 1,434. **700 quests are on
    Wowhead only** (reported, not added to the data; owner to decide). The overlay replaced 246 `classic`
    values, kept 331 trace / fix / base values that Wowhead disagrees with, and compares name and side only.
    Single quest pages (start, end, series): 28 of 207 fetched when the site's "confirm you are human" page
    stopped the run; the cache is kept. The site showed that page once after 59 pages at 4 s; not at 8 s.
  - **To check in game**: the overlay replaced some inherited required levels with 1 (4295 Rocknot's Ale 42
    to 1, 619 Enticing Negolash 35 to 1). Either Forever lowered them or Wowhead stores 1 for "none".
  - **U11 answered**: see 2.4. `DataMaps.lua` is 19.1 KB: 45 maps, 572 pieces. Forever's overlays use new
    texture file ids, so a table from the original game would have been wrong for most zones. New maps
    covered: Mount Hyjal, Zephras Isle, Riverglades, Shen'dralas. **Darkspear Islands (2524) has no overlays
    in the client's table** (drawn revealed, or nothing to reveal: a recording will tell). One gap: overlay
    5252 (Stranglethorn Vale, the Zul'Gurub corner) has no tile rows. Cities, continents and battlegrounds
    have no pieces. `sources/dbc/` is git-ignored, so a fresh checkout needs `make_reveal.py --fetch`.
  - Before writing the map drawing code (M5), read `MapExplorationPinMixin` in wow-ui-source's `forever`
    branch for how a piece's tiles are laid out (rows of 256 px tiles, last row and column cropped).
  - Raid kind: by the rule in 3.4 Naxxramas, AQ20, Onyxia's Lair and Blackwing Lair come out `raid` but
    Molten Core and Zul'Gurub come out `dungeon`. Wowhead's `tag` is the better signal (second wave).
  - **The parts fit on the real data** (`tests/lua/real_mock.lua`): every shipped quest through `Rules.state`,
    colour, labels, XP, chains and the details rows, as the stand-in's Horde troll (level 12) and an Alliance
    human (level 30): no error; states Horde open 385, soon 33, locked 2,426, never 2,644, lost 2, unknown 18,
    done 24; Alliance open 692, soon 16, locked 2,425, never 2,349, lost 7, unknown 46. That sweep (9 calls a
    quest, two characters) took 8 s under LuaJIT; the game's Lua is slower, so zone counters must be spread
    over frames as 3.5 says, and the first chain question (which indexes every quest) needs a look in game.
  - Game race ids of the Skyborne races: 95 (Alliance) and 96 (Horde), from QuestieDB's `expansions.lua`.

- 2026-11-15, second wave started (owner: "Yes, start wave 2"): six sessions on M2 to M6, files and interfaces
  in section 5b. A restore copy of the first wave is at `../kebolds-candle-wave1-backup.tar.gz`
  (outside the repo; nothing is committed yet). Not started: the in-game survey, the 179 remaining Wowhead
  quest pages, M7 and later.

- 2026-11-15, second wave complete and merged (detail in `notes/zones.md`, `collect.md`, `data2.md`, `now.md`,
  `mapwidget.md`, `goals.md`). The `.toc` lists 34 files in 5b's order; `tools/build.py` runs `chain_names.py`
  after the data. `python tools/build.py --test`: **30 test files, 0 failed, 0 skipped**; `toc_mock.lua` loads
  all 34 files, logs in, shows every page with the window open and runs the new commands. **Nothing seen in
  game; 17 new files, so the game must be restarted.**
  - **M2** Zones page, shared quest table, details pane. On the real data: Durotar 141 rows, the biggest zone
    (Stormwind City, 282 quests) 0.044 s, zone counters 23 frames of at most 200 quests. Columns give way
    Rewards, Starts at, Labels, Needs, XP, Level, State; at 1060 with normal rows the zone list (or the map)
    shows only with the pane folded.
  - **M3** collector (`Collect.lua`, 10,027 checks) in 3.6's shapes; `/candle mine` not built (U2 open). Import
    (`tools/import_collected.py`), the `game` overlay in the build and live in `DB.lua`. `collected/` is empty:
    no saved file has been imported. The survey now also records 7 calls the collector probes that 2.3 does not
    name (`GetNumAvailableQuests`, `GetAvailableTitle`, `GetNumActiveQuests`, `GetActiveTitle`,
    `GetQuestItemLink`, `C_Item.GetItemIDByGUID`, `GetTaxiMapID`).
  - **M4** Now, Search, counters, level-up line, settings cards. A full count for the stand-in's troll: 5,578
    quest lines in 28 frames, 0.16 s under LuaJIT. 43 quests sat under two zones and were counted twice (sent
    to the data session).
  - **M5** map widget and pins (271 checks). All 572 reveal pieces lay out at one tile per file and fill the
    1002 x 668 zone layer. The tile layout was then **confirmed against Blizzard's
    `MapExplorationDataProvider.lua`** (branch `forever`): tile size is the art layer's `tileWidth` /
    `tileHeight`, tiles wide = ceil(w / tile), file index (row - 1) * wide + column, the last column / row is
    mod(size, tile) pixels out of a power-of-two file from 16, anchored TOPLEFT at offset + tile * (n - 1).
    Blizzard hides pieces flagged `isShownByMouseOver` until hovered; the shipped table has no such flag.
  - **M6** 19 named chains (3 attunements, 4 keys, 8 class lines, 4 Forever-new story lines), all `~`; 465
    chain groups of 3 or more a side; goals (50 a character), the Goals page, warnings, `/candle copy | goal |
    goals`. The baked chain index makes the first chain question 0.003 s instead of 0.1 s a side. Molten Core
    and Blackwing Lair attunements are single quests in the data (no chain).
  - **Data**: Wowhead's tag decides raid zones (Zul'Gurub, Ahn'Qiraj, Gnomeregan's one quest now `raid`; Molten
    Core stays `dungeon`: 6 of its 7 quests are Thorium Brotherhood turn-ins tagged dungeon). Zone kinds: zone
    52, dungeon 31, raid 8, category 30. Labels (Alliance view): Dungeon 582, Raid 461, Elite 330, PvP 126.
    Wowhead's required level 1 is a value, not "not stated" (455 of its 4,799 quests of level 20 and above
    carry it, QuestieDB agrees on 322, Wowhead stores 0 for none): only 3 inherited levels became 1 (619,
    4295, 6846). The complete Wowhead file crashed the old data script; fixed (6,999 NPCs, 1,027 objects).
    All `Data*.lua` 4.62 MB (55% of the budget).
  - **For the owner to decide**: battleground zones' kind (Alterac Valley comes out `raid`, Warsong Gulch and
    Arathi Basin `dungeon`); a name for the Camping chain (167 quests joined to a Mulgore line); the 700
    Wowhead-only quests (still not shipped).
  - Follow-ups after the merge, all done the same day (detail at the end of each session's notes); final
    `python tools/build.py --test`: **30 test files, 0 failed**:
    - Reward and choice items ship with their names: 2,862 of 2,882 (20 are in no source on disk). Items
      3,826 -> 6,531; all `Data*.lua` 4,732,900 bytes (56% of the budget).
    - The 43 quests under two zones are the library-book quests (78124 Nar'thalas Almanac and the rest), which
      QuestieDB files under Stormwind City for the Alliance and Undercity for the Horde. **`DB.zone(key, side)`**
      now gives a faction's own view; `Model`, `Counts` and `Now` pass `env.side`, so no quest is listed or
      counted twice (`real_mock.lua` pins it). The stand-in troll's total went 2,562 -> 2,518.
    - A faction from one-faction givers (`src.side = "giver"`, shown `~`), only when both faction views agree:
      1 quest (84151). The troll's "41 open quests in Stormwind" were the library quests above, not this.
    - "At your level" lists zones, dungeons and raids first, then "Not tied to a zone" (categories). `s0` holds
      198 quests, 149 of them Craftsman's Writs (level 60, level needed 1, each started by its own writ item).
    - Eastern Kingdoms (m1415) holds the 10 quests of Bodley's dungeon set line (his area maps to the
      continent in QuestieDB); left as it is, the page files it under Other.
    - 21 named chains (Thunderfury and Atiesh added as kind `legendary`). The pane shows the chain once; its
      chain row opens the chain's checklist on the Goals page.
    - The map takes its tile size from the art layer (256 only as the fallback) and does not draw live pieces
      flagged `isShownByMouseOver`.

- 2026-11-15, **third wave complete and merged** (5c; off-game tests only, NOT seen in game; three new files in
  the `.toc`, so the game must be restarted). A restore copy of the second wave is
  `../kebolds-candle-wave2-backup.tar.gz`. `python tools/build.py --test`: **34 test files,
  0 failed**; `.toc` 37 files (`Graph.lua` after `Chains.lua`, `Where.lua` after `Model.lua`, `PageWeb.lua` after
  `PageGoals.lua`); `toc_mock` 153 checks, the rail has six pages (now, zones, goals, web, search, settings).
  - **M7 web view** (`notes/web.md`): `Graph.lua` (logic) and `PageWeb.lua` (`NS.Web`, page key `web`, order 3.5),
    `/candle web <id or name>`, `/candle web chain <quest or chain>`, "Show as a web" on a chain on the Goals
    page. graph_test 135, web_mock 157. On the real data every chain of three or more quests lays out with no
    overlap (319 Alliance, 288 Horde, 0.54 s); largest the Camping group (95 quests, 11 layers, 2154 x 1582 px
    at 100%), tallest Naxxramas attunement (94 quests in 4 layers, 2798 px: Fit cannot show all of it at the
    smallest zoom, 40%). Saved `settings.web = { zoom, last, chain }`. Assumed: `Frame:CreateLine`,
    `SetClipsChildren`, mouse wheel and drag on a child of the canvas, the icon `Spell_Nature_Web`.
  - **M8 without pictures** (`notes/objectives.md`): `Where.lua` (logic), target rows in `Model.questDetail` and
    the pane's Objectives section (folded to 3 sources and 2 zones, 30 unfolded), objective pins as one entry of
    up to 25 spots on both maps (`Pins.add{ spots = ... }`, old single-spot pins unchanged), Web in the pane's
    chain row. where_test 40, where_mock 71. **Of 5,347 objectives with a target, 4,065 (76%) have a known
    spot, 1,282 (24%) none**; item objectives 4,110, a source recorded for 3,023; 221 sources an item names are
    not in the shipped data; the largest set is 806 spots on one map (NPC 253272 Magram Necromancer on map 2652,
    Shen'dralas: not checked whether that placement is right). The `~` on a target follows the quest's own
    `src.objectives`, because NPC and object spawn lists carry no origin. A "Connections" line for a quest with
    neighbours but no chain is built but cannot occur on today's data (every connected quest has a chain).
  - **M10 proposal** (`notes/xp-planner-proposal.md`, scripts in `tools/research/`): **waiting for the owner's
    answer; nothing built.** Recommends a pool ranked by XP and grouped by zone as an "XP goal" view on the Now
    page, no guessed minutes. Measured: 38 to 121 solo full-XP quests in the pool at each of levels 10 to 50,
    half of its XP in 2 to 5 zones; 0 quest timings exist; a guessed time table keeps only 1 to 11 of the top 20
    by XP. Facts it found: the turn-in line's seconds are filled only when accept and turn-in fall in one session
    and are clock time shared by everything in the log; no XP-per-level table is in the repo and the XP bar's
    calls are not in 2.3 (the survey must probe them); 187 to 218 open quests at each level have no XP figure
    (mostly the writs in `s0`).
  - **Open data requests** (the data scripts were nobody's this wave): ship the area-trigger coordinates of the
    143 area objectives; ship the 221 NPCs / objects that objective items name but the data lacks; an origin per
    spawn list so `~` can follow the spot; look at NPC 253272's 806 spawns; a "shared seconds" field at turn-in
    (`Collect.lua`, `import_collected.py`) if the owner says yes to the proposal's question 5.
- 2026-11-16, **installed and loaded in game for the first time**. The addon folder was copied to
  `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\KoboldsCandle` (42 files; a copy, so every
  later change must be copied again). The owner: "an ok start but I really don't like the UI direction. Using the
  style from kebolds shiny ui is a bit clunky and hard to read a lot of text ... I want a more modern style with a
  nice visual map as well (can have a map and a table view)." He reported no error text and did not say what the
  map, the pins or the Web page looked like: **U1 to U10 are still open**, and so is whether our art files load.
  - **UI redesign proposal**: `notes/ui-proposal.md`, mockups `notes/ui-mockups.html`. Three layouts (Atlas,
    Journal, Workbench), three looks (Slate, Parchment, Candlelight). The owner the same day: he likes all
    three, wants the Journal "more table view like with queryable values", and asked whether all three is scope
    creep. Answered: all three as views of one window sharing their parts (Map | Table with a query bar | Both,
    built in that order, Both last so it can be cut); saved queries, a typed query language and exports kept
    out. **Waiting for his go-ahead and the remaining answers (look, font, window size, what the first build
    did in game, dropping the old look); build nothing of it before them.** This will replace 3.7 (the copied kit and the
    rail shell) once he chooses; the logic layer and the pages' row models are not touched by it.
  - **Data questions from the owner the same day** (answered in chat; nothing built):
    - He wants **drop chances per monster on items**. Found: QuestieDB already ships
      `support/Forever/DropTables/classicItemDrops.lua` (`[itemId] = { [npcId] = percent }`, 2,032 items, 19,182
      pairs, generated from Wowhead's original-game data) and `itemDropCorrections.lua`; `make_data.py` reads
      neither. Against Candle's data: 1,616 items have a drop source, 1,123 of them have at least one rate, 10,110
      of 17,250 item / NPC pairs have one. Those are original-game values (`~`). Forever's own rates would need
      Wowhead's Forever item pages (not checked that they carry them; the human check applies) and the game has
      no call for a drop chance. Proposed: ship QuestieDB's rates as `drops = { {npcId, percent} }`, `~`.
    - He questioned the Horde-only tables. As built: the main tables are the Alliance view; `questsH` (69),
      `npcsH` (6), `objectsH` (3), `itemsH` (5) hold a whole second record where the Horde view differs (quests:
      starts 59, ends 44, home / zone 43, text 40, next 10, breadcrumbFor 1). Proposed: one record per id with
      only the differing fields per side inside it, and no "Alliance by default"; `DB.quest(id, side)` unchanged.
    - `elite` duplicates `tag`: proposed `tags` as a set, each with its origin, and `elite` dropped.
    - Measured: tags elite 330, dungeon 503, raid 296, pvp 126, world event 1, none 4,279; XP from traces 3,546,
      Wowhead 1,241, original game 26, none 722; 2 quests scale (level -1); 42 have a `maxLevel`; 119 quests have
      no starter in the data and 10 more a starter with no position; 409 NPCs have no spawn on a map; questFlags
      bits seen 1, 2, 4, 8, 32, 64, 256 (no daily / weekly / monthly bit on any quest); specialFlags 1 on 619
      and 2 on 179 (bit 2's meaning is not recorded here and is not used).
  - **Sources moved to the newest commits at the owner's word** ("Questie db has surely been updated so make
    sure to get the updates from there"): QuestieDB `e1652ce` (1.1.2, 11 commits: quest fixes, new NPC / object
    / item / quest traces, XP data), Questie `d0fe921` (its `IsDoable` and blacklist did not change).
    `setup_sources.py`, `NOTICE.md` and M0's pin follow. Rebuilt: quests 5,535 -> 5,543, NPCs 6,999 -> 7,011,
    objects 1,027 -> 1,028, items 6,531 -> 6,538; XP from traces 3,546 -> 3,572, from Wowhead 1,241 -> 1,223,
    none still 722; all `Data*.lua` 4,655,753 bytes; 34 tests pass. The seven data files were copied into the
    game's AddOns folder again (identical to the project). The figures in `notes/` written before this date
    are the old build's.
  - **His decisions and wishes on the data, same day** (nothing built yet):
    - Tags: objective type "definitely should be a tag"; reputation is NOT a tag (it is a field the query can
      use); "ends in another zone" is fine; add "Returns" for a chain that comes back to where this quest
      started (exact rule to confirm with him).
    - "When data is from the game its never wrong so if we can get data from the game reliably i'd want to do so
      for most cases."
    - `quests` and `startsHere` do not belong in the zone record (to become index tables of their own).
    - Wanted instead: **"Quests to consider" per zone**, probably its own table: quests to pick up before
      coming (a prerequisite or a quest given elsewhere and done here), quests done at the same spot to take
      together, quests whose follow-up sends you back to the same place. Automatic rules need a usefulness
      filter and a hand-written list on top. To be designed as a proposal before building.
    - Seen while checking: Questie's `IsDoable` also makes the destination quest unavailable **while one of its
      breadcrumbs is in the log**; Candle only warns (4.1). To check against `Rules.lua`.
  - **First `/candle survey`, same day** (saved file read from the game's WTF folder, imported into `collected/`;
    details and the client-table study in `notes/client-data.md`). Client 1.60.1 build 70938, interface 16001.
    - **U1, U2 answered yes**: `RequestLoadQuestByID` answered for 12 of 12 quests not in the log (4 of them far
      away), then title, level, tag, group size, objective text, objectives, `GetQuestLogRewardXP`, money, reward
      and choice counts and an item id all came back. A mining sweep (`/candle mine`) is possible.
    - **U8 open, and 4.2's 10% floor looks wrong**: the reward-XP call gave the shipped full XP for quests at or
      above the character's level and exactly 50% for quests 13, 14, 15 and 28 levels below. Differences 6 to 12
      not sampled. `Xp.FALLOFF` is NOT changed yet (needs those samples or a real turn-in).
    - **U3 not yet**: `PlayerModel` and `SetCreature` exist and ran; a model file id came back only for the NPC in
      the same zone; the owner saw an empty box.
    - **U4**: map calls answer as assumed (1002 x 668, 256 px tiles, 12 textures a map). Drawing: not reported.
    - **U5 answered no**: `isUndiscovered` is false for every node, the other faction's included. Known flight
      points only from an open flight map.
    - **U6**: `C_Reputation.GetFactionDataByID`; `C_SkillInfo.GetSkillLineInfoByID`. Missing:
      `GetFactionInfoByID`, `GetNumSkillLines`, `GetSkillLineInfo`.
    - **U7**: `GetContentDifficultyQuestForPlayer` exists; the game's colours at level 36 by level difference:
      grey from -6, green -5, yellow -4 to +2, orange +3 and +4, red from +5 (4.3 says orange from +3 and never
      red for a quest that can be taken: the owner's rule stands, the game's bands are recorded here).
      `GetTrivialRange()` = 7.
    - **U9**: hook installed; the owner has not said whether the orange square showed or "action blocked" came.
    - Money from the game differed from Wowhead's for 2 of 4 quests with money (964: 1g 18s 13c vs 0; 969:
      2g 43s vs 90s).
    - The collector works in the real client (7 quests, 8 givers, 8 offers, 5 turn-ins, 74 flight points, two
      Horde characters).
  - **Client tables** (wago.tools `wowf` 1.60.1.70938, 619 tables, looked at in the browser, none downloaded):
    quests are only an id list (`QuestV2`, 6,626 ids against our 5,543) plus reward scales and `LevelExperience`;
    NPCs are absent (189 rows); no loot or drop table exists; items are complete (`ItemSparse` 19,326 with
    sell and buy price); flight network, area names, named places and area triggers are there. The game's quest
    tags are exactly seven: Elite, Life, PvP, Raid, Dungeon, World Event, Legendary.
  - The owner confirmed the "Returns" tag rule: a later step of the quest's chain starts or ends back at the
    hub where this quest starts.
  - **Seen in game by the owner, same day (two screenshots)**: "World map worked and the candle map did work."
    - **U4 answered yes**: Candle's own map drew Arathi Highlands from the game's map pieces, fully explored,
      with no seam or fogged patch visible in the screenshot, inside the Zones page (Map view) beside the quest
      table. The giver dots and hub rings drew, so **our own art files load** (`dot.tga`, `pin_ring.tga`).
      The window, rail, plan bar, table and footer all drew with Blizzard's frame template.
    - **U9**: the game's world map and quest log worked with Candle loaded (his word; Questie's icons on it as
      usual). He did not mention the orange square or any "action blocked", and none shows in the screenshot.
      Treated as "no problem seen", not as proof for pins (no pin was placed).
    - To look at later, from the screenshot: with Show on "Can take" the giver dots on the map are red; the
      window title reads "Kobold's Candle - Arathi Highlands"; the footer still says "counting zones...".
    - He asked for the mining sweep: **`/candle mine` is built** (`Mine.lua`, the 38th `.toc` file, so the game
      must be restarted; `notes/mine.md`; off-game tests only, NOT yet run in game; 36 test files pass).
      It walks `DB.questIds()` at 10 a second, at most 5 loads waiting, and saves `collect.mined[id]`;
      `import_collected.py` writes `collected/mined.json` and `collected/mined-report.md` (every field where the
      game disagrees with the shipped data); `make_data.py` and `DB.lua` lay the readings over as "game".
      Found while building, from the survey file: `GetQuestLogRewardInfo` answered count 1 and quality 0 with no
      name for every item, also for quests with no item (quest 189: Wowhead says 8 of item 4598), so **a count is
      believed only when the item's name comes with it**; else the id alone is saved and the shipped count kept.
      "No tag" and "not repeatable" from the game remove nothing the data has (listed in the report instead).
      Not covered yet: the about 1,080 `QuestV2` ids our data lacks; objective counts are saved, not laid over.
      Copied into the game's AddOns folder the same day.
  - **First `/candle mine`, run by the owner the same day** (level 36 Horde Paladin; saved file imported;
    `collected/mined-report.md`): 5,543 asked, **4,996 read, 547 no answer, 615 seconds**. The game stayed up.
    - It answers for the **other faction's quests** too (Westfall's read fine for a Horde character). The 547
      with no answer: 267 limited to another class, 239 tagged raid, 297 repeatable.
    - **Reward items**: a second look a second later gives name, count and quality; positions confirmed for
      `GetQuestLogRewardInfo` and `GetQuestLogChoiceInfo` (1 name, 3 count, 4 quality, 6 item id). 893 quests
      with reward items; only 1 quest's count not read.
    - **What the sweep cannot be trusted for** (so these never remove or replace anything; rule added to
      `DB.lua`, `import_collected.overlay_mined` and their tests): it lists **no choice items** for a quest that
      is not in the log (693 quests where the data has them; the 41 with choices are quests in or near his
      log), sometimes no reward items (79) or fewer (6), never "repeatable" (0 of 4,996; 322 shipped ones),
      never a group size above 1, and the asking character's own level for a quest that scales (1 quest).
      An empty answer removes nothing; a list is laid over only when it names every shipped item.
    - **Laid over as "game"** at the rebuild: 23 titles (spelling), 1 level, 7 tags (raid -> dungeon: the Upper
      Blackrock Spire quests), 386 objective texts, 605 rewards (money: Wowhead had 0 or another figure on 604)
      and **609 XP figures**. Of those 407 replaced Wowhead's: on dungeon quests the game's XP is 1.5 to 2.4 times
      Wowhead's on 275 of 299, while every one of the 1,562 trace figures equals the game's or is within 10%. So
      Wowhead's dungeon-quest XP was wrong, not the game's.
    - **U8 answered**: 4.2 rewritten (100 / 80 / 60 / 50%, product rounded down); `Xp.lua` and its tests follow.
    - 2,296 quests now have full XP confirmed by the game; 2,173 were below the character and need a sweep
      by a lower character (the level 25 one covers 25 to 35).
    - 36 test files pass; the addon was copied to the game's folder again.

- **Second `/candle mine` (2026-11-17)**: the owner ran it on a new level 1 Alliance character (2,798 ids
  asked: the quests whose XP was read reduced plus those without an answer; 2,258 read, 540 no answer, 300 s).
  5,004 quests now have a reading.
    - **The shipped XP is a base and the game rounds it** (4.2 rewritten, `Xp.lua` rounds the full amount too,
      `Xp.full`). The first sweep's overlay had replaced 1,087 finer bases by the game's rounded figures; the
      rule now keeps them (origin `game`: confirmed). All 6,647 XP readings of both sweeps, 1,907 of them
      reduced ones, are reproduced by the rebuilt data.
    - Full XP is from the game for 4,474 of the 4,821 quests that have XP (319 Wowhead, 26 original game and
      2 trace figures are left: quests that gave no answer). 381 Wowhead figures were wrong, 101 of them found by
      this sweep (The Defias Brotherhood 2,600 -> 6,200); for 16 the base was worked out from the two readings.
    - **Money does not depend on the character's level**: equal for all 2,250 quests read by both characters
      (levels 1 and 36).
    - **A quest's level can follow the asker**: Battle of Warsong Gulch 8389 answered 19 to the level 36 and 10
      to the level 1 character (its level range). Two characters of one client build told different levels =
      `scales`: neither level nor XP is laid over (`Mine.lay` sets `scales = true` in the saved record,
      `mined_view` works it out from the readings). 8389 keeps Wowhead's level 19 and XP 730.
    - **No answer is about the quest, not the character**: the same 540 quests failed for a level 1 Alliance
      character as for the level 36 Horde paladin (8 more answered, none of them explained by class). 519 of
      the 540 are level 60; 262 carry a class (about 30 per class: raid set and class epic quests), 296 are
      repeatable. The earlier guess "other classes' quests" was wrong as a cause.
    - **Choice items are listed for some quests the other character had done**: the level 1 character was told
      the choices of 27 Horde quests the level 36 Horde character got none for (Free at Last, Battle of
      Hillsbrad, Isha Awak ...), all equal to the shipped data. Not understood (the client's quest cache is a
      guess); "an empty answer removes nothing" covers it.
    - 36 test files pass; the addon was copied to the game's folder again (`/reload` is enough, no new file).

- 2026-11-17: first commit on `main` (owner: "lets commit"), everything built so far in one commit. Not pushed.

- **2026-11-17, after the first commit** (owner: Kobold DB wanted, look test and data rework go-ahead, table
  downloads allowed, write up "Quests to consider"):
    - **Client tables on disk**: `python tools/fetch_dbc.py` (a visible Edge window, as `make_reveal.py --fetch`)
      fetched 53 more tables from wago.tools for build 1.60.1.70938; `sources/dbc/` now holds 58, none refused,
      19 MB, git-ignored, recorded in `sources/dbc/VERSION.json`. Nothing reads them in the build yet.
    - **The client's `QuestXP` table holds the XP bases** (rows = quest level, `Difficulty_1` to `_7` = seven
      tiers; row 12 is 90, 225, 455, 680, 910, 1150, 1350). 4,096 of the 4,474 XP figures confirmed by the game
      are exact entries of their level's row, 99 more a tier times 2, 2.5 or 3; 279 (mostly dungeon quests) are
      not in the table. All 319 figures still taken from Wowhead are table entries too, which says only that
      Wowhead works from the same table. `LevelExperience` has the XP each level needs (400, 900, 1,400 ...).
    - **The client's recipe tables agree with Kobold's Shiny**: all 2,084 Shiny recipes are in
      `SkillLineAbility` by spell id, materials and counts identical for all (`SpellReagents`), yellow equal for
      2,082, grey for 2,062; the client lists 580 more profession spells.
    - `ItemSparse`: 19,325 items with vendor sell and buy price (Minor Mana Oil sells for 5s, as seen in game);
      6,654 have ids from 200,000, 3,043 of them with a sell price.
    - Legacy talents are spells (Working Overtime 1225451, Performance Bonus 1225456, Master Chef 1225457,
      Bartering 1225459, Diplomat 1225485); Merchant's Favor is currency 3402. The client's value for each is
      one fixed number (10, 15, 30, -10, 10), not a value per rank.
    - `notes/kobold-db-proposal.md` (tables, layout, order of work, 10 questions) and
      `notes/quests-to-consider.md` (a `consider` table of derived rows plus a hand-written file, 6 questions;
      numbers from `tools/research/consider_numbers.py`: per zone a median of 3 "needs a quest from another
      zone", 8 "picked up elsewhere", 7 "same spot" groups; objective places known for 44% of quests; the plain
      rules are too noisy to ship without weights and a review) are written. **Nothing of either is built.**
    - The second half of the data rework (one row per quest, index tables in place of `zone.quests` /
      `startsHere`) waits for the owner's answer on the Kobold DB structure.

- 2026-11-17 (data rework part 1, `notes/data3.md`): **drop chances** are in the data. QuestieDB's item
  records carry ids only; its `support/Forever/DropTables/` has rates as the ORIGINAL game's figures (Wowhead's
  loot statistics 15,355 pairs, a reconstructed server table 3,827, hand corrections 336), which its own docs
  call an Era seed, so every chance is shown `~`: 10,140 of 17,282 item and NPC pairs (59%), 1,127 of the 1,617
  items that drop. Rule: a numeric correction, else the table a correction points at, else the server figure,
  else Wowhead's. **The default order is inferred** from the corrections file (Questie's code that picks is not
  in the checkout), and where both tables have a figure they differ by 29 points at the median. An item's
  sources are listed highest chance first after the quest's own zone. No source for Forever's own chances is on
  disk (Wowhead's Forever item pages have them; not fetched).
- 2026-11-17 (same): **new labels**: one per kind of objective (Alliance view: Kill 452, Collect 1,886, Use an
  object 39, Explore or event 74, Reach a standing 130, Cast a spell 2, Deliver 549, Talk to 877; Deliver and
  Talk to are a guess on new quests), "Ends in <zone>" (614 Alliance, 530 Horde) and "Returns" (481 / 390).
  "Returns" needs the chain to have been to a giver elsewhere before it comes back; without that it would be
  2,001 quests. **Open for the owner**: whether "Reach a standing" stays (it is an objective kind; reputation
  given or needed adds no label). Data size 4,759,335 bytes (57%). Nothing seen in game.

- **Look test built (2026-11-17, owner's go-ahead; `notes/looktest.md`)**: `Kit.lua` (the new kit: three looks
  as colour tables, type scale 20 / 14 / 13 / 12 through `SetFont`, a font probe, a canvas of pooled pieces) and
  `LookTest.lua` (`/candle look`: a window of its own, 1100 x 700, with one zone's two-line quest list and the
  picked quest's page; switches for Look, Size, Font and a sample sheet). The old window and all logic are
  untouched. The `.toc` lists 40 files: **the game must be restarted**. `tests/lua/look_mock.lua` 374 checks;
  39 test files pass. **Nothing seen in game.**
    - Font files are probed, never assumed: read from the game's font objects with `GetFont()`, four file names
      tried as guesses, kept only when `SetFont` took. What was found is saved under `collect.look`.
    - Saved: `settings.look`, `lookFace`, `lookSize`, `lookWin`.
    - Open until the owner's screenshots: whether `SetFont` takes and reads back, whether `GetStringHeight`
      gives a wrapped height, whether our art loads (round chips or green squares), the width guess
      `Kit.CHAR_EM` 0.55, every colour.
    - Requirements show a coloured square and "met / not met / not known" (a tick or cross needs new art).
    - The list's label "Chain n of m" counts depth (`Chains.of`); the page numbers `Chains.steps`. They can
      differ; which one the redesign shows is undecided.

- **The look test seen in game (2026-11-17, four screenshots of `/candle look`)**. Facts for Forever:
  `FontString:SetFont` takes and reads back (four faces: `Fonts\FRIZQT__.TTF` read from `GameFontHighlight`,
  `Fonts\ARIALN.TTF` from `ChatFontNormal`, and the two guessed file names shown as Morpheus and Skurri; sizes
  11 to 22); a wrapped paragraph's height is read from the game; **our own art loads** (round chips and the
  flame, no green square); `SetColorTexture` panels draw. Not reported: wheel, drag, resize, Escape; the saved
  `collect.look` has not been read. **The owner does not like the look** and wants the quest box to follow the
  game's own quest page (decision row "Window" in section 1). `notes/ui-proposal-v2.md` and
  `notes/ui-mockups-v2.html` (a game-style quest box beside the map or the table, two frame styles) are the
  second round; nothing of it is built. `Kit.lua` / `LookTest.lua` stay in the `.toc` until the next test
  replaces them.

- **Owner's answers, 2026-11-17 (evening)**:
    - **Kobold DB**: the recommendation on all twelve questions (`notes/kobold-db-proposal.md`, status
      DECIDED). Step 1 of its order of work (the new repo `Kobold-DB`, the SQLite build, Candle's data build
      moved in unchanged) is not started.
    - **Quests to consider**: recommended on all but one: no default count, **exceptions only** ("a quest hub
      has a lot of do x here stuff and then theres another quest giver in another location that also gives
      quests in that area"). Measured with that rule: 127 exceptions in 28 zones (Alliance), 141 in 25 (Horde),
      a median of 4 a zone; the Barrens' 24 show the spawn-middle problem that must be fixed first.
    - **M10 is parked**: "Lets not work on the I want X xp feature for now."
    - **UI round two**: More details is good, on the same page; "Where this came from" is not shown to the
      player; both frames go into the next test; the list beside the map as drawn.
- **The game's own quest page, from Blizzard's UI source** (`Gethe/wow-ui-source`, branch `forever`, tree
  3d8abb1, read 2026-11-17; files under `Interface/AddOns/Blizzard_UIPanels_Game/Mainline/` and
  `Blizzard_SharedXML/Mainline/`; **none of it seen in game by us**):
    - Fonts: `QuestTitleFont` (title and section headers), `QuestFont` (body), `QuestFontNormalSmall`
      (objective lines), `QuestFont_Huge`. Their files and sizes were not found.
    - Paper: atlas `QuestBG-Parchment` (`QuestFramePanelTemplate`, the quest-giver page) and
      `QuestDetailsBackgrounds` (the quest log's detail page). Text colours come from
      `GetMaterialTextColors(material)`; its values were not found.
    - Reward buttons: `LargeItemButtonTemplate` / `SmallItemButtonTemplate` (their definitions not read; quest
      templates add `IconBorder`, `IconOverlay`); name background `Interface\QuestFrame\UI-QuestItemNameFrame`;
      the client fills them through `Item:CreateFromItemID(id):ContinueOnItemLoad(...)`, `SetItemButtonTexture`,
      `SetItemButtonCount`, `SetItemButtonQuality`.
    - XP icon `Interface\Icons\XP_Icon`; money through `MoneyFrameTemplate`; the available-quest icon
      `Interface\GossipFrame\AvailableQuestIcon`; the other state icons are set by `QuestUtil` (not read).
    - Frames: `ButtonFrameTemplate`, `PortraitFrameTemplate`, `InsetFrameTemplate`, `UIPanelButtonTemplate`,
      `PanelTabButtonTemplate` exist in the branch; scroll through `ScrollFrameTemplate`.

- **Second look test built (2026-11-17; `notes/looktest2.md`)**, after the owner's answers to
  `notes/ui-proposal-v2.md`. `/candle look` now opens one window with Candle's map on the left (the widget
  unchanged; its giver dots off, one numbered circle per group of givers and the open quest's start and end
  drawn over its canvas by the test) and, 410 wide on the right, the zone's list or the picked quest's box as
  the game's quest page (title, level and state, Objective, Starts at, Turn in, Rewards as item buttons and XP /
  money / reputation boxes; More details underneath, no data sources). Two frames, switched in the window and
  saved (`settings.lookFrame`): "Game style" (the old kit's window and red buttons) and "Flat" (`Kit.lua`).
  `LookTest.lua` is rewritten, `Kit.lua` gained the probes; no new `.toc` file, **`/reload` is enough**.
  `tests/lua/look_mock.lua` 210 checks; 39 test files pass. **Nothing seen in game.**
    - The game's parts are probed, each with a fallback: font objects `QuestTitleFont`, `QuestFont`,
      `QuestFontNormalSmall`; atlas `QuestBG-Parchment` (else `QuestDetailsBackgrounds`) checked with
      `C_Texture.GetAtlasInfo`; `GetMaterialTextColors("Parchment")`; `LargeItemButtonTemplate` (children
      `Icon`, `Name`, `Count`); `C_Item.GetItemInfo`, `Item:CreateFromItemID(id):ContinueOnItemLoad`,
      `C_Item.RequestLoadItemDataByID`; `GameTooltip:SetItemByID`; `GetCoinTextureString`. What each probe
      found is saved under `collect.look.parts` (`/candle look parts` prints it).
    - Texture files that cannot be probed (a missing one is a green square):
      `Interface\GossipFrame\AvailableQuestIcon`, `Interface\Icons\XP_Icon`, `Interface\Icons\INV_Misc_Book_09`.
    - Open until the owner's screenshots: every probe's answer, whether the parchment stretches cleanly, the
      item buttons' size, the Game frame's bar position and body top, the circles' place on the map. Only "Can
      take" has a game icon; the other states are a letter or a dot of ours. Switching frames re-centres the
      window. Hub circles have no hover text.
- **Wave 1 launched (2026-11-17, owner: "start as much as possible right now")**: seven Opus agents, each in
  its own copy of the tree under `../_agents/` (`base` is the untouched copy) or in the
  new `../kobold-db/` (contract: its `CONTRACT.md`). Items and ownership:
  `notes/work-plan.md`, "Wave 1 as launched".

- **Rules checked against Questie's own rule** (2026-11-17, agent G of wave 1, off-game,
  `notes/rules-check.md`): `IsDoable` / `IsDoableVerbose` at d0fe921 read field by field; Candle agreed on every
  relation field. Changed: a quest whose parent is done (not repeatable), or whose every "one of" alternative is
  closed by that alternative's own exclusive quest, is now `lost` instead of `locked`; "you took X" when X is
  only in the log; a lead-in already done, or one the character can never take, no longer warns "take it first
  or lose it"; a lost quest's state line names the lock-out, not a missing level. Stand-ins: Horde 1 state
  changed (795 Seal of the Earth locked -> lost), 117 lines; Alliance 0 and 88. `rules_test.lua` 236 checks.
  Not confirmed in game: that the target is refused while its lead-in is in the log; that a done parent's child
  is gone. Not in the checkout, so not read: Questie's `AvailableQuests.lua` (child quests), its profession,
  reputation and daily checks.

- **Recipes from the client's tables, compared with Kobold's Shiny** (2026-11-17, agent F of wave 1; in
  `../kobold-db/`: `build/client/recipes.py`, `reports/recipes-vs-shiny.md`,
  `notes/recipes.md`; 46 checks pass). Nothing in Shiny changed.
    - Client: 2,493 crafts (12 trade skill lines, a `SpellReagents` row), 8,413 material rows, 2,014 recipe
      items. Orange, green, learn level, source and fee are not in the client. `MinSkillLineRank` equals the
      game's trainer level for 2 of 91 recipes.
    - All 2,084 Shiny recipes found: skill line, item made and materials identical for all; made counts never
      differ (all 794 game readings equal the client; the made range is `ceil(B(1-V/2))` to `floor(B(1+V/2))`,
      a fitted rule); yellow differs for 2, grey for 22 (19 of them Forever's new structures and kits).
    - **Cast time differs for 722**: 658 are Forever-new recipes where Shiny has 60 s and the client 3 to 25 s.
      Only Iron Grenade's 8.0 s has been seen in game (both agree). To check in game: one new recipe.
    - **The client's vendor value is NOT the game's for gear**: it disagrees with the game's reading on 63 of
      795 items, 60 of them Blacksmithing gear (Forest Defender's Axe: game 10g 85s 6c, client 50s 62c); Shiny's
      values equal the game's in all 63. So `ItemSparse.SellPrice` cannot be shipped as confirmed for gear.
    - The client names a recipe item for 76 recipes Shiny has none for, and has a vendor value for 360 of the
      559 made items Shiny has none for.
    - Open for wave 2: `recipe_item` repeats `item.teaches` (agent E's table) for 1,813 items and adds 201 items
      that have no `ItemSparse` row; one of the two must go.

- 2026-11-17 (Q1, agent B of wave 1, `notes/query.md`): the query logic for the Table view, `Query.lua`
  (`NS.Query`): 18 filters (zone, level, needs, XP now / full, state, ignored, labels any / all / none, side,
  giver, hub, reward item, money, reputation, chain, not yet seen in Forever, quests to consider when
  `NS.Consider` is loaded, text), 20 columns (10 on by default, as mockup v2) with cell, sort key and tip, a
  total order (nil last, then level, name, id), a step-wise job (50 quests a step, the sort a step of its own, a
  new start replaces the old job) and `Query.describe` for the chips. Real data: Westfall 52 for the Alliance,
  17 can take at level 13; whole pass 304 ms under LuaJIT (1,139 ms before a per-step memo of `Chains.of`;
  `Chains.of` re-sorts its chain group on every call). "Not yet seen in Forever" follows the `~` the table
  shows (name, level, level needed, XP): 556 quests; a `~` in any field would be 4,201. Step size 50 assumes the
  game's Lua is 2 to 3 times slower than LuaJIT: not measured in game. The `.toc` lists 41 files (a new file:
  game restart). Off-game tests only; nothing seen in game.

- **The client's tables as database rows** (2026-11-17, agent E of wave 1; in
  `../kobold-db/`: `build/client/{items,spells,basics,world,numbers}.py`, 31 `schema/`
  files, `notes/client-tables.md`; 403 checks pass). 31 tables: `item` 19,325, `item_stat`, `item_set`,
  `item_effect`, `spell` 32,491, `skill` 154, `faction` 253, `faction_template`, `currency` 9, `race`, `class`,
  `map` 60 (ui map ids), `map_region`, `area` 1,404, `instance` 78, `place` 372, `area_trigger` 333,
  `flight_point` 101, `flight_route` 328, `quest_xp`, `quest_money`, `level_xp`, `quest_id` 6,626, and smaller
  ones. Not loaded into SQLite yet (agent A's loader).
    - **World position to map position works**: the formula from `UiMapAssignment` reproduces all 74 flight
      point positions the game gave (`collected/taxi.json`) to the readings' two decimals. Choosing WHICH map a
      point is on is the hard part where zone rectangles overlap; a point gets a map only when one rectangle
      holds it, or its name or area says which (flight points: 84 of 101 placed; places 312 of 372; area
      triggers 76 of 333).
    - **`ItemSparse` is not every item**: the client's `Item` table has 32,008 ids and 12,683 of them have no
      `ItemSparse` row (no name, level or price). **559 of Candle's 6,539 shipped items are in that group**, so
      the item sweep in game (G3) is needed for them, not only as a confirmation.
    - "New in Forever" is not in the client's item tables (`new` is null on every row).
    - Gear statistics are stored as allocations, not amounts; the tables that turn them into amounts are not
      downloaded, so armour, damage and stat amounts are left out. Skill ranks and caps need `SkillTiers`, lock
      type names `LockType`: not downloaded either.
    - Flight time is not in the client (only the length of the line flown); a route's key is its path id.
    - Open for wave 2: which spell a recipe item teaches is in three places (`item.teaches`, `item_effect`,
      agent F's `recipe_item`); one must own it.

- **C1 Quests to consider, the derivation** (2026-11-17, agent C of wave 1, off-game, `notes/consider.md`):
  `tools/consider.py` derives `also` / `before` / `back` / `crumb` rows per faction from
  `tools/out/shipped.json` into `tools/out/consider.json` and `consider-report.md`. It places a quest by its
  objectives' clusters of spawn points (link 3 map units, at most 16 across, 15% of the objective's points; an
  item dropping from more than 20 NPCs, or at under 2%, has no place). Areas link places within 5 and never grow
  wider than 12; the hub with most quests there owns an area, and on a tie every tied hub does. Alliance 123 /
  148 / 23 / 37, Horde 104 / 146 / 36 / 26, in 43 and 40 zones, a median of 6 a zone. A place is known for 31%
  (Alliance) and 34% (Horde) of takeable quests. The Barrens' false area of 13 Crossroads quests is gone (largest
  area: 6 quests of one hub). `tools/consider_notes.py` (add / drop, empty). `Consider.lua` filters rows for a
  character (`Consider.rows(zoneKey, env)`, `Consider.forQuest(id, env)`). **Not wired into the build, not in
  the `.toc`, not shown (C2).**
    - **For the owner's review before it ships**: Westfall now has 8 `also` rows and they differ from the first
      measurement's six (Poor Old Blanchy dropped: its oats place 7 to 8 map units from the nearest Saldean
      quest, over the limit of 5; Collecting Memories and Oh Brother... dropped as dungeon quests; a tied area
      lists each hub's quests as the other's exceptions). `before` has many true-but-useless rows (both
      "Journey to ..." quests need Welcome to Azeroth; 20 class and dungeon chain rows in Orgrimmar, 18 in
      Ironforge; continent maps count as zones). Thresholds were chosen by reading four zones.

- 2026-11-17 (wave 1, agent D, `notes/probes.md`): `/candle survey` also probes by id: 11 items (load
  request, Item mixin, load signals and timing, every `C_Item` value), 12 spells (5 Legacy talents, 2 from the
  data, original-game craft guesses), 6 factions, currencies 3402 / 1792 / 515, 6 NPC names through a unit
  hyperlink (exploratory), and all 86 map ids of the data. **Every call name tried is a guess until the owner's
  saved file shows what answered.** `/candle mine more` walks the 1,712 `QuestV2` ids Candle does not ship
  (`MineIds.lua`, generated by `tools/make_mine_ids.py`; a new `.toc` file, so the game must be restarted). It
  saves apart in `collect.minedMore` / `collect.mineMore` (shapes of `collect.mined` / `collect.mine`), cap
  4,000, and nothing is laid over the data. `collect.survey` gains `items`, `itemEvents`, `spells`, `factions`,
  `currencies`, `npcNames`, `mapIds`, `mapIdsDone`. Off-game tests only (survey_mock 927 checks, mine_mock
  17,780, test_mine_ids 15). NOT seen in game.
    - Found from the tables: 629 shipped quest ids are not in `QuestV2` and the game answered 337 of them, so
      `QuestV2` is not every quest the server knows.
    - Objective counts, for the data side (not built): the sweeps saved 6,457 objective lines, 6,210 with a
      count; 2,766 of 3,487 shipped quests with objectives match by position and kind (4,102 counts). Lay a
      count only on a full match, never a reputation count (the game gives 1 where the data holds the standing),
      with an origin of its own; the importer must also read `minedMore` / `mineMore` into their own file.

- **Kobold DB step 1** (2026-11-17, agent A of wave 1, merged the same day; off-game tests only, NOT seen in
  game; `../kobold-db/notes/step1.md`): Candle's data build moved into the workshop
  `kobold-db` unchanged (its staged files are byte for byte the old `Data*.lua`); the data ships as two addon
  folders, `KoboldDB` (zones, factions, hub names, the reveal table, the API: one global `KoboldDB`, `api = 1`)
  and `KoboldDB_Quests` (quests, NPCs, objects, items, chains and their reader, `KoboldDB.part("Quests")`).
  `DB.lua` is a thin layer over them and returns exactly what it returned (40,380 checks against the frozen
  snapshot `tools/out/shipped.json`, 0 differ); the layering of the player's own saved readings stays Candle's.
  The `.toc` lost its seven `Data*.lua` lines and gained `## Dependencies: KoboldDB, KoboldDB_Quests` (35 files
  now). `collected/`, `wowhead/`, `seed/`, the data scripts of `tools/` and eight Python tests moved to the
  workshop; `tools/build.py` only finds the data addon (`KOBOLD_DB`, else `../kobold-db`) and runs the tests.
  After the merge with the other six agents' work: Candle 37 test files pass, the workshop 17.
    - The workshop's SQLite file `out/kobold.sqlite` has 42 tables and 240,679 rows: nine staged copies of the
      shipped quest-side records (`quest` 5,543, `npc` 7,011, `object` 1,028, `quest_item` 6,539, `spawn`
      119,063 ...) plus agent E's 31 client tables and agent F's three recipe tables. The addon is still packed
      from the old format, not from SQLite (step 3).
    - **Not known: whether the Forever client loads an addon's dependency folders.** The game folder still
      holds the last one-folder build (kept at `WowMerch/_agents/pre-step1/KeboldsCandle`); the three folders
      go in when the owner says. Success: `/run print(KoboldDB and KoboldDB.api, KoboldsCandleNS.DB.source)`
      prints `1 KoboldDB`. Failure: Candle disabled with "Dependency missing", or no zones and `KoboldDB` nil.
    - Left for wave 2: `tools/consider.py` and `tools/make_mine_ids.py` still read Candle's frozen
      `tools/out/shipped.json` and Candle's `sources/dbc/`; the live files are `kobold-db/out/quests/shipped.json`
      and `kobold-db/sources/dbc/`. Candle's own `sources/` folder is no longer read by anything else.
- **Wave 1 is complete** (2026-11-17): all seven agents merged (`notes/work-plan.md`).

- **Seen in game, 2026-11-17 evening (the owner's four screenshots of `/candle look` and the saved file, copy
  at `WowMerch/_agents/saved/KeboldsCandle-look2.lua`; the owner's character, level 36 Undead Paladin).**
  **The client is now build 1.60.1.70959** (built Nov 13 2026; the sweeps of 16 and 17 November were 70938).
    - **Look test 2 works on Forever** (`collect.look.parts`): font objects `QuestFont`, `QuestTitleFont`,
      `QuestFontNormalSmall`, `GameFontNormal`, `GameFontHighlightSmall` found; atlas `QuestBG-Parchment`
      found and drawn as the paper; `LargeItemButtonTemplate` found; `GetMaterialTextColors` answered; item icon
      through `C_Item.GetItemIconByID`, info through `C_Item.GetItemInfo`, loading through
      `Item:CreateFromItemID`, quality colour through `C_Item.GetItemQualityColor`, coins through
      `C_CurrencyInfo.GetCoinTextureString`; the Game frame is `ButtonFrameTemplate` with `UIPanelButtonTemplate`
      buttons. Drawn without a green square: `Interface\GossipFrame\AvailableQuestIcon` (the yellow "!") and
      `Interface\Icons\XP_Icon`. Font files that took: `Fonts\FRIZQT__.TTF`, `Fonts\ARIALN.TTF`,
      `Fonts\MORPHEUS.TTF`, `Fonts\SKURRI.TTF`. Candle's map draws inside the window with the hub circles.
    - **The owner on look test 2**: "a decent start"; the right-hand side "looks a little off compared to the
      game style. I want it to be more game styled but still very readable"; the other quests of a chain should
      show in the quest box; keep the yellow "!" with yellow quest names; "There are a lot of duplicates here
      make sure duplicate quests don't show up in weird ways"; the list should break a hub's group down by quest
      giver; the list rows should carry the quest type and the objectives ("if there are too many to show all it
      can show a ... that when you hover shows the rest").
    - Same-named quests, measured: within one zone 222 names are shared by 756 quests in the Horde view (245 /
      861 Alliance): 145 are steps of one chain, 25 race variants, 21 exclusive choices, 13 from other givers, 11
      repeatable sets, 5 class variants, 2 true doubles. Seen in the test as "Opens Seeping Corruption / Do one
      of: Seeping Corruption / Gone once you take Seeping Corruption".
    - Wording faults seen: "Met  Gone once you take <X>" (a note shown as a requirement); "Not judged  Lead-in
      done: <X>" (the new reason kind of the rules check is not known to the test); one section header
      ("Before this") in the body font; the map letterboxed with black bands.
    - **The new survey probes answered** (the calls now KNOWN to work on Forever, each by id):
      `C_Item.GetItemInfo` after a load request gives 18 values (1 name, 2 link, 3 quality, 4 item level, 5
      required level, 6 type, 7 subtype, 8 stack, 9 slot, 10 icon, **11 vendor sell price**, 12 class id, 13
      subclass id, 14 bind type); also `C_Item.GetItemInfoInstant`, `GetItemNameByID`, `GetItemQualityByID`,
      `GetItemIconByID`, `GetItemMaxStackSizeByID`, `GetDetailedItemLevelInfo`, `GetItemSpell`,
      `IsItemDataCachedByID`, `C_TooltipInfo.GetItemByID`; all 11 items loaded at once, the never-seen one
      included. The global `GetItemInfo` does not exist. `C_Spell.GetSpellInfo` gives a table (name, castTime,
      iconID: Smelt Copper 3000 ms); `C_Spell.GetSpellName`, `GetSpellDescription` (Working Overtime "by 10%",
      Master Chef "30% chance", Performance Bonus "15% chance": the fixed sentences), `GetSpellTexture`,
      `GetSpellLink`, `GetSpellCooldown`, `DoesSpellExist`, `C_TooltipInfo.GetSpellByID`; the global spell
      functions do not exist. `C_Reputation.GetFactionDataByID` gives data for the character's own side's
      factions and nothing for the other side's (Ironforge, asked by a Horde character).
      `C_CurrencyInfo.GetCurrencyInfo` / `GetBasicCurrencyInfo` / `GetCurrencyLink` work (3402 Merchant's Favor,
      1792 Honor Points, 515 Darkmoon Prize Ticket). The events `ITEM_DATA_LOAD_RESULT`,
      `GET_ITEM_INFO_RECEIVED`, `SPELL_DATA_LOAD_RESULT` register.
    - **An NPC can be asked by id**: `C_TooltipInfo.GetHyperlink("unit:Creature-0-0-0-0-<id>-0000000000")`
      answered nothing at once and, 2 seconds later, the NPC's name, its title line, "Level ??" and its creature
      type, for all 6 NPCs tried (near and far). So names, titles and types of every shipped NPC can be confirmed
      by a sweep; levels cannot (the game answers "??").
    - `C_Map.GetMapInfo` named 56 of the 86 map ids of the data; the 30 without a name are all dungeon and raid
      ids (213 Ragefire Chasm ... 320 Ahn'Qiraj).
    - **`/candle mine more`**: 1,712 ids asked, 386 answered, 1,326 no answer, 178 seconds. Of the 386, 69 are
      plainly test or unused quests ("Test Kill Quest", "<UNUSED>") and 317 have real-looking names (the Lunar
      Festival elders, "Duskwood Mission ...", "Dragonslayer's Helm", "An Epic Ride"). Saved under
      `collect.minedMore`; not imported (the importer does not read it yet, wave 2).

- **Third look test built (2026-11-17; `notes/looktest3.md`; one Opus agent)**, after the owner's verdict on
  the second ("a decent start"). The list beside the map is grouped by the map's circles, which now show the
  group's NUMBER (the list's group header shows the same), then by quest giver where a group has several, then
  "No giver on this map"; each row's second line is the quest's type and objectives
  (`Model.objectiveSummary`), cut with "..." and whole in a hover tooltip (our lines on `GameTooltip`).
  Same-named quests carry a tag everywhere (`Model.distinct` / `Model.questTag`: chain part, race, class,
  choice, repeatable, giver, giver's spot, ender, what it asks for, level, id last); a variant for another race
  or class is left out when one for the character is listed (said once). Measured (quests that start in the
  zone counted too, so higher than the 222 / 756 above): Horde 295 shared names / 991 quests in zone lists,
  Alliance 332 / 1,125; after tagging 0 alike in any zone or chain; 27 / 30 tags still need the id (4 / 7
  names: A Sealed Crate, To Serve Kum'isha, An Earnest Proposition, End of the Dark Horde; Alliance also Your
  First Horse, Divine Grace, Confounding Flash). The quest box: state as icon and words (no chip), Pin on map
  as the game's small button, a Quest chain section in the first view (folded beyond 7 steps), XP icon with the
  figure in `NumberFontNormal`, coins, reputation as a line, every header in `QuestTitleFont`, Requirements
  apart from "Keep in mind" notes (no "Not judged" for a reason with `ok = true`). The map's letterbox bands
  carry the zone, done / total and levels, and a key. New probes: tick / cross atlases (ten names tried, all
  guesses from other clients), `NumberFontNormal`, the tooltip; saved under `collect.look` (`v = 3`). No new
  `.toc` file. 38 test files pass (`names_test.lua` new, 41 checks; `look_mock.lua` 360). **Nothing seen in
  game.** Known limits: list tags are worked out within the zone and box tags across every quest of the name,
  so the two can differ; "+ N more sources" does not unfold; the list takes 40 to 80 ms in LuaJIT on the
  largest zones (cached afterwards).
- **The three folders are in the game folder** (2026-11-17, the owner: "Yes, together"): `KoboldsCandle` (look
  test 3, no `Data*.lua`), `KoboldDB`, `KoboldDB_Quests`. The game must be restarted. Whether Forever loads the
  dependency folders is still NOT known; the one-folder fallback is `WowMerch/_agents/pre-step1/KeboldsCandle`.

- **Seen in game, 2026-11-18 (one screenshot of `/candle look` in Undercity, copy at
  `WowMerch/_agents/shots/17.webp`).**
    - **Forever loads an addon's dependency folders.** With `KoboldDB`, `KoboldDB_Quests` and `KoboldsCandle`
      installed and the game restarted, the owner: "The kebold db shows the command printed back a 1. no
      dependencies missing"; the look test opened with Undercity's quests and map. The one-folder fallback is no
      longer needed.
    - Look test 3 draws: numbered circles on the map (1 to 16) and the same number on the list's group header,
      a giver line under it, rows with the yellow "!" and a type-and-objectives line, the bands above and below
      the map.
    - **The owner: "this still looks a lot like the last attempt and not much like the artifacts that were
      made. What is needed now to make this look like that".** Measured against `notes/ui-mockups-v2.html`:
        - the text is not in the faces the mockup stands for. The list, the chips and the title bar use the
          game's general font objects (`GameFontHighlight` ...), and on the owner's client those show a wide
          sans face at about 12 px (my reading: a UI addon replaced them; not checked). The mockup has names at
          17 px in a Friz Quadrata-like face and small lines in a narrow face;
        - the surfaces are near-black (`1b1917`) with hairlines; the mockup has warm brown panels (`2b2520`),
          each row a card (`3a2d1c`, edge `4a3d2b`, 4 px apart, selected `5a431f`) and a gold edge (`7a6236`);
        - about 250 of the window's 870 px of height are chrome: Blizzard's portrait title bar, a row of test
          buttons (Map, Game style, Flat), a zone band above the map, a key band and a debug line below it.
          The mockup has one 48 px bar (flame, title, Map / Table / Now / Goals, search, Close), one
          breadcrumb line, and the map filling the rest;
        - "Game style" in the mockup is our own frame with a gold hairline and red buttons, not
          `ButtonFrameTemplate` with a portrait;
        - Table, Now, Goals and search are in the mockup and not in any look test.
    - Faults in the screenshot: "Owen Thadd(73.4, 33.0)" lacks a space; the head says "13 / 70 done" while the
      list says "175 of 175 shown" (two different counts side by side); the zone name is in `QuestTitleFont`
      (Morpheus) where the mockup has the display face.
    - Why three rounds did not converge: each look test was briefed as changes to the one before, the off-game
      tests read rows and never pixels, and nothing compared a round with the mockup before it went to the game.

- **The owner asks for a full rebuild of the window** (2026-11-18): "Yes I would like a full rebuild of the
  screen. Don't need to use any of the visual elements of the last attempt. The mock up isn't perfect either
  but a lot better than it is now." The direction given, in the owner's words:
    - the map: "Instead of just a circle and a number on the map I'd prefer it be a ! or ? for turn ins";
    - what opens: "the default when opening it to show all the quests you have in your log and all the quests
      that you can take (including those locked behind further quest lines)";
    - the aim: "for players to be able to tell the difference easily without having to read a lot. The goal is
      to reduce mental clutter when it comes to questing. Color coding is likely our best way to do this. We
      need to come up with quest states and the colors associated with them";
    - colours he named: a quest you can take that is under-levelled grey; green, yellow, orange as the game
      shows them to the player; "I dont want to use the games red as a distinction as there are red quests you
      can often take. I want red to be for quests that you cannot take because you are too low of a level";
      repeatable blue; PvP "the orange they are now"; a colour needed for "a quest you cannot take due to
      other reasons" and for "Quests you can turn in"; "Consideration for making a color for
      raid/dungeon/profession/class quests. Open to suggestions here".
    - Proposed back the same day (NOT decided): the shape says what to do ("!" take, "?" in your log), the
      colour says one thing. "!": grey / green / yellow / orange by difficulty (the game's red, 5 or more
      levels above, counts as orange with "hard"), blue repeatable, red = level too low (with the levels to
      go), purple = something else first (an earlier quest, a standing, a skill). "?": teal = ready to turn
      in, white = in your log, not finished. Kinds (dungeon, raid, class, profession, elite, PvP) as a short
      tag on the row, not a colour: PvP in orange would collide with orange difficulty. Order when several
      apply: not yet (red, purple), turn in, in your log, repeatable, difficulty. Done, "not for you" and
      locked-out quests are off the default view. `Rules.state` / `Rules.colour` already give every one of
      these states; only the mapping to colours changes ("ready" is gold and every lock red today).
    - Started the same day: the off-game picture tool (one Opus agent; `notes/picture.md` when done), so a
      build is compared with the mockup before it goes into the game. The window itself waits for the colours.

- **Picture tool built (2026-11-18; `notes/picture.md`; one Opus agent)**, so a window can be compared with the
  mockup before it goes to the game: `tests/lua/picture_client.lua` (a stand-in client with real geometry:
  anchors, scale, strata, levels, layers, clipping; font objects, template sizes and art are stand-ins, never
  Forever facts), `tests/lua/picture_scenes.lua` (look-undercity, look-quest, look-flat; a new scene is a few
  lines), `python tools/picture.py <scene> | --all` (PNG + HTML + JSON in `tools/out/pictures`, and a layout
  report: unresolved regions, calls the stand-in lacks, text over its box, regions outside parent or window,
  zero-size; `--saved` loads a real saved file, `--under` draws over a real screenshot). Checked against the
  owner's screenshot `17.webp` (window 1100 x 700 at a UI scale of about 1.2, inferred from the screenshot, not
  read): the 16 circles land on the game's, and bands, buttons, list rows and status line agree within 2 to 4
  px. Differences: the owner's client draws the general font objects in a wide replacement face (in game "Owen
  Thadd" runs into "(73.4, 33.0)" because the addon places the second text by `Kit.textWidth`'s estimate; the
  rebuild must anchor one text to the other, or measure, never estimate), the art, and the hub name and done
  count of a saved file a day older. Mouse and hover are not drawn. `tests/py/test_picture.py` (43 checks) is in
  the build: 39 test files pass.

- **The owner answers the colour proposal: the game's colours, and symbols for the rest** (2026-11-18). This
  replaces the proposed scheme above (teal, white and purple are dropped; kinds are symbols, not tags):
  "instead of colors I actually think using wows colors (with the exception of red quests you can get still
  showing as orange) but instead using symbols and showing the symbols in the quest log. So quest turn ins ?.
  Color dependent on the quest it is from. Quest colors are the same as the quest colors in game. Since
  repeatable as blue is so recgonizable I dont think we need a symbol for that. We need one for Chain quest
  With a x/x symbol indicating which part of the chain it is. a pvp quest symbol. A dungeon quest symbol. A
  class quest symbol (just be the classes icon for all) a profession quest symbol (same as class symbol if
  there is a good one for each of the professions). Ect if theres anything else you can think of".
    - Decided by that: a quest's colour is the game's difficulty colour (grey, green, yellow, orange; the
      game's red, when the quest can be taken, shows orange); a turn-in is "?" in its quest's colour;
      repeatable is blue with no symbol; symbols for chain (with part x/x), PvP, dungeon, class (the class's
      own icon), profession (the profession's own icon).
    - Proposed back the same day (NOT decided): "!" can take, solid "?" ready to turn in, hollow or dimmed "?"
      in the log and not finished (grey alone would collide with a grey quest), a padlock in place of "!" for
      a quest that cannot be taken yet (red with the level needed when the reason is level, which keeps the
      owner's earlier "red = too low a level"; the quest's colour otherwise). Extra symbols suggested: raid
      (apart from dungeon), elite / group, choice (taking it locks another out). Everything else `Labels.of`
      knows (breadcrumb, starts from an item, escort, ends elsewhere, seasonal, new) stays words in the quest
      box. A row shows at most two kind symbols; the map shows only "!" / "?" / padlock.
    - Read as: "the quest log" is Candle's own list and map, not the game's quest log window (ASSUMED; asked).
    - What the data has, per side, of 5,543 quests (`tools/out/shipped.json`, counted with the rules of
      `Labels.of`, the zone-kind rule approximated): dungeon 589, raid 365, elite 331, class 1,023, profession
      236 (12 skills, 11 to 52 quests each), PvP 126, seasonal or world event 8, repeatable 619, choice 516,
      breadcrumb 206, starts from an item 373. 3,345 quests carry no kind symbol, 1,718 one, 480 two, none
      three. Chain parts were not counted (they need `Chains.of`).
    - Not known: which of the game's own icons (class, profession, PvP, dungeon, raid, elite, padlock) the
      Forever client has. The rebuild probes them and draws its own glyph where one is missing; a texture file
      cannot be probed, only an atlas, so the first in-game picture decides.

- **The game's own icons for the symbols** (2026-11-18; the owner on the symbol sketch: "This looks better. Are
  there any in game symbols you can use for actual in game feel?"). Answered from the client's own tables,
  fetched the same day into `kobold-db/sources/dbc` from wago.tools (`UiTextureAtlasMember` 20,685 atlas names,
  `UiTextureAtlas`, `ManifestInterfaceData` 134,284 interface files; build 1.60.1.70938, the game is 70959).
  **A table says the client ships the art; none of these has been drawn by us in game** except where noted.
  Atlas names compare without case (`QuestBG-Parchment`, found in game, is `questbg-parchment` in the table).
    - State marks (atlas, size, all in `Interface\Minimap\ObjectIconsAtlas`): `questnormal` 64 ("!"),
      `questturnin` 32 ("?"), `questdaily`, `questrepeatableturnin`, `quest-repeatable-available`,
      `quest-repeatable-turnin`, `trivialquests`, `quest-repeatable-trivial`; in progress
      `quest-in-progress-icon-yellow` / `-brown`. Files: `Interface\GossipFrame\AvailableQuestIcon` (seen in
      game), `ActiveQuestIcon`, `IncompleteQuestIcon`, `DailyQuestIcon`, `DailyActiveQuestIcon`.
    - Kind symbols, the quest log's own set (18 x 18, `Interface\Questframe\QuestLogQuestTypeIcons`; each has a
      `-2x`): `questlog-questtypeicon-dungeon`, `-raid`, `-pvp`, `-group`, `-class`, `-lock`, `-daily`,
      `-weekly`, `-monthly`, `-heroic`, `-horde`, `-alliance`, `-story`, `-legendary`, `-questfailed`,
      `-quest`; `questlog-storylineicon` (22 x 22: a candidate for the chain mark).
    - Elite: `nameplates-icon-elite-gold` / `-silver` (80 x 80). Padlocks besides the quest log's:
      `QuestSharing-Padlock` (24 x 29), `LFG-lock`. Map pins: `dungeon`, `raid` (50 x 50).
    - Class: atlas `classicon-<class>` for all nine Forever classes (128 x 128), and
      `ChrClasses.IconFileDataID` (626008 Warrior, 626003 Paladin, 626000 Hunter, 626005 Rogue, 626004 Priest,
      626006 Shaman, 626001 Mage, 626007 Warlock, 625999 Druid = `Interface\ICONS\ClassIcon_<Class>`).
    - Profession: `SkillLine.SpellIconFileID` for the 12 skills quests ask for: 164 Blacksmithing 136241, 165
      Leatherworking 136247, 171 Alchemy 136240, 182 Herbalism 136246, 185 Cooking 133971, 186 Mining 136248,
      197 Tailoring 136249, 202 Engineering 136243, 333 Enchanting 136244, 356 Fishing 136245, 393 Skinning
      134366, 129 First Aid 135966 (`Interface\ICONS\Trade_*` and three item or spell icons).
    - Not known until seen in game: what each picture looks like at row size; whether the yellow "!" and "?"
      take a colour well (they are painted yellow, so green / orange / grey / blue means `SetDesaturated` then
      `SetVertexColor`; the game ships ready-made grey and blue ones but no green or orange); whether a texture
      takes a file id in `SetTexture` on Forever. The rebuild checks every atlas with
      `C_Texture.GetAtlasInfo` and keeps a glyph of its own for each.
    - Also seen while looking: `collect.look` of look test 3 (v = 3, build 70959) found the atlases
      `common-icon-checkmark` and `common-icon-redx` and the font object `NumberFontNormal`. The owner's AddOns
      folder holds `EllesmereUI*` (a UI replacement): my reading is that it is what changes the general font
      objects' face (NOT checked).

- **The owner: "Yes, build it"** (2026-11-18, to "Start the window rebuild with the game's own icons?"). Two
  Opus agents, one after the other: the logic, then the window.
- **View.lua, the logic under the rebuilt window** (2026-11-18; `notes/view.md`; off-game tests only, NOT seen in
  game): `View.mark` (mark take / turnin / progress / lock, done / never outside the default view; colour = the
  game's difficulty colour, the game's red shown orange with `hard`, blue for repeatable, red only for a lock
  whose failing reason is level, with `need`; `why` in a few words), `View.kinds` (raid, dungeon, elite or
  group, PvP, class with the class index, profession with the skill line, all returned; the window draws two),
  `View.chain` ("2/7"), `View.rows` (sections In your log, In your log elsewhere, You can take, Not yet, and
  with `all` Done or not for you) and `View.markers` (one per giver for quests to take or not yet, one per
  ender for quests in the log; the most useful quest's mark and colour, a count, optional single-link merge).
  Real data, level 36, nothing done, all 121 zones: Horde take 904, not yet 2,733, other 1,203, 1,071 markers
  (532 merged at 2.5 map units); Alliance 1,042 / 2,946 / 1,185, 1,273 (648); slowest zone 30 ms in LuaJIT once
  the data is decoded. 40 test files pass (`tests/lua/view_test.lua`, 80 checks).
    - Assumed: blue wins over grey for a repeatable quest and applies to a repeatable turn-in; `hard` is set in
      every state; "In your log, elsewhere" lists every log quest of another zone, in every zone.
    - Found while building, NOT fixed: the data puts 42 Horde and 46 Alliance givers at (-1, -1) on instance
      maps (`Model.hubs` makes hubs there; View leaves them off the map); `Rules.reasons` keeps no faction id
      on a reputation reason and no skill id on a skill reason (View reads the name back from the text);
      `Model.taggedName` costs about 3 ms on a cold cache; `Chains.of` re-sorts its chain group on every call
      (Query and View keep a memo). A reputation requirement shows the raw number: no standing names are
      recorded.

- **The window rebuilt (2026-11-18; `notes/window.md`; one Opus agent; off-game tests only, NOT seen in game,
  NOT installed)**: `/candle look` is a new window (`Skin.lua`, `Window.lua`, two new `.toc` files: the game
  must be restarted); the third look test is `/candle look3`. Our own warm frame (`#2b2520`, gold edge), a 46
  bar (flame, title, search, Close), a breadcrumb over the map (continent up one map, the zone opens a zone
  picker, levels), the map with one marker per giver from `View.markers` (the game's "!" / "?" / in-progress /
  padlock art tinted by `SetDesaturated` + `SetVertexColor`, glyphs of ours with `/candle marks glyph` or when
  an atlas is missing, a count, a click filters the list), one key line, the list as cards from `View.rows`
  (one count, "Show done and not for you", "In your log, elsewhere" folded, two kind icons and the chain part
  per row, search with "Elsewhere"), the quest box on the parchment from `Look.boxBlocks`, one status line.
  Faces by file (Friz, Arial Narrow, Morpheus); no game font object, no text placed by an estimated width.
  `/candle icons` shows every probed picture at 16 / 20 / 32 found or missing and every mark in six colours as
  art and as glyph; probes saved under `collect.look` (`v = 4`). Pictured off-game in seven scenes
  (`candle-list`, `-quest`, `-marker`, `-icons`, `-glyph`, `-noart`, `-noart-icons`), each with a clean layout
  report; looked at beside the mockup by the planning session: the same design (bar, breadcrumb, map, brown
  cards, parchment box). 41 test files pass (`window_mock.lua` new, 172 checks).
    - Differs from the mockup: at 1100 x 660 the map is limited by its width (714 x 476), so about 55 units
      under it are dark with the key line at their top; no Map / Table / Now / Goals buttons and no "Set as
      goal" (not built); a lock's level number is under the padlock, not beside it.
    - Changed after the hand-back: the "Starts" / "Ends" label is above its flame (under it, it sat on the
      spot's own marker).
    - Not confirmed on Forever, one screenshot each: the new atlases exist (the tables say so); desaturate +
      vertex colour gives readable green, orange, grey, blue and red marks; `SetTexture(<file id>)` works for
      class and profession icons (a wrong id would be a green square); `QuestDifficultyColors` exists with
      trivial / standard / difficult / verydifficult; the font sizes take and Friz with OUTLINE works for
      glyphs; every size (bar 46, breadcrumb 26, list 384, row 46, marker 22, kind icon 16); hiding the map
      widget's own Up and Clear pins buttons; Escape through `UISpecialFrames`.
    - In the pictures the atlases are stand-in shapes: what the real art looks like at row size is unknown.

- **The rebuilt window is in the game folder** (2026-11-18, the owner: "Yes, install it"): `KoboldsCandle` copied
  over the installed one (44 files, identical to the source; three new files `View.lua`, `Skin.lua`,
  `Window.lua`, 38 in the `.toc`), so the game must be restarted. The copy that was installed before (look test
  3) is kept at `WowMerch/_agents/look3-installed/KeboldsCandle`. `KoboldDB` and `KoboldDB_Quests` were not
  touched (the workshop's copies differ from them by the build day only). Asked for: a screenshot of
  `/candle look` as it opens and one of `/candle icons`.

- **Seen in game, 2026-11-18 late (two screenshots, copies at `WowMerch/_agents/shots/18.webp` and `19.webp`;
  The owner's character now level 38, in Riverglades, a zone new in Forever).** The rebuilt window works on Forever: the map
  with markers and counts, the breadcrumb, search ("rock"), the quest box on parchment with the chain, the
  three faces. The owner: "I really like the direction of this one. We can make it more clean and percise but
  this is an amazing change from the last." Asked for: objectives "where its an x of x broken out 1 line per
  objective and showing how many you have".
    - Faults read from the screenshot: the tinted padlock art is a dark blob (colour unreadable); the
      in-progress art (`quest-in-progress-icon-yellow`) is a row of tiny dots. The "!" art tints well.
    - **A starter that does not offer the quest** (the owner: the window "shows the quest start location at
      this guy when its not showing up ... Questie also has this bug"): Step One: Rock (95183) lists Gorgegut
      (259988) and Hamur (263440) as starters; Gorgegut has no "!" in game. Cause: the starters come from
      QuestieDB's player traces (`src.starts = "trace"`; `traces/foreverNpcTraces.lua`: Gorgegut
      `questStarts_add = {95183}`, and `foreverQuestTraces.lua`: `startedBy_add = {{259988, 263440}}`; generated
      by "QuestieTrace extract" from 220,198 trace files). The client-derived base files name no starter for
      the quest, and no Wowhead page for it was fetched. Questie reads the same database, hence the same
      fault. WHY the traces credit Gorgegut is not known (he stands 4.8 map units from Hamur).
    - **The game's own record**: the collector's `offers` has `1795055332;n:259988;2548;;`: the owner opened
      Gorgegut's window at level 38 (the quest's minimum) and he offered nothing. Hamur has not been talked to,
      so whether Hamur offers it is NOT known.
    - Audit (`kobold-db/build/quests/audit_starters.py`, read-only; Horde view, 5,543 quests): 80 quests have
      two or more NPC starters (54 from the original game's data, 14 from traces, 11 from fixes, 1 base). The
      same shape (one starter is also the ender, the other has no other part in any quest) occurs twice, both
      new and from traces: 95183, and 93791 Speak with Belann (Anathamaas Aetherwind + Belann Windwood, who is
      also its ender: there the ender looks like the wrong starter). The other 12 trace cases are listed by
      the script. Against the owner's 88 offer windows (50 givers, 473 quests done): 5 quests a visited NPC
      should have offered by the data and never did: three battleground quests of the Horde Warbringer
      (original-game data), Smuggler's Paradise 95288 at Friz Frazzlespark (offered 95062 only while 94930 and
      95144 were active: looks like a missing prerequisite), and 95183 at Gorgegut.
    - Not decided: what Candle does with "you talked to this NPC and it did not offer the quest" (proposed:
      take that starter off the map for this character and say so on the quest; fix the data once Hamur is
      seen offering it).

- **Follow-up to what was seen (2026-11-18; `notes/window.md` 7, `notes/view.md` 7; the same Opus agent;
  off-game tests only, NOT seen in game; no new `.toc` file, `/reload` is enough)**: the lock mark is Candle's
  own drawn padlock in the mark's colour everywhere; in progress is the "?" art at half strength (the "?" glyph
  at half in glyph mode); both game pictures stay on `/candle icons` marked "not used". The quest box lists
  each objective on its own line with how many you have ("3 / 10", ticked when done, "2 in bags"), from
  `C_QuestLog.GetQuestObjectives` (it answers for quests not in the log too: seen in the mined readings of
  build 70938), else the bags (`C_Item.GetItemCount` / `GetItemCount`, NOT recorded on Forever: probed, saved
  under `collect.look`), else the data; the row's tooltip has the same lines (`View.objectives`,
  `env.objectives`, `env.itemCount` in `Game.lua`). The window repaints on `BAG_UPDATE_DELAYED` (not recorded
  on Forever either). Scenes `candle-objectives` and `candle-bags`. 41 test files pass (view_test 95,
  window_mock 189, test_picture 168). Installed in the game folder the same evening (the copy installed before
  is at `WowMerch/_agents/window1-installed`).
    - Not confirmed: that `numFulfilled` / `finished` are filled for a quest in the log; that the game lists
      objectives in the data's order (matched by position when the counts of entries agree); that the "?" at
      half strength reads as "not finished" and our padlock reads as a padlock at 16 to 22 px.
    - The shipped data has no count for most objectives (QuestieDB lists what is needed, not how many), so the
      counts come from the game, or from the bags for items.

- **Read from the saved file of 2026-11-18 21:51 (after the owner: "I did talk to hamur. did the look and the
  reload")**:
    - **Hamur left no record at all**: no `offers` line and no `npcs` entry for `n:263440`, and the quest
      reading of 95183 is still the mined one (level 36, build 70938), so no quest page for it was shown. The
      collector was recording throughout: Gorgegut's empty window 21:28:52, Jom-jom offering 94556 at 21:41:59,
      the turn-in of 94556 at 21:50:26. My reading (NOT confirmed, the owner was asked what the click showed): a
      click on Hamur opened no gossip, greeting or quest window, so NEITHER starter offers Step One: Rock to
      this character at level 38, and Candle's "Can take" is wrong for it as well: a requirement the data
      lacks. The other possibility is a window the collector does not see.
    - **`collect.look` v = 4, build 70959** (the client answered): every atlas asked for is FOUND
      (`questnormal`, `questturnin`, `quest-in-progress-icon-yellow`, `questlog-questtypeicon-dungeon` / `-raid`
      / `-pvp` / `-group` / `-lock`, `nameplates-icon-elite-gold`, `classicon-` for all nine classes,
      `common-icon-checkmark`, `common-icon-redx`) except `quest-repeatable-available` and
      `quest-repeatable-turnin` (MISSING on Forever, though the 70938 atlas table lists them: a blue mark is
      the normal art tinted). The global `QuestDifficultyColors` exists and gives the quest colours. Profession
      icons were set by file id (whether they drew right needs `/candle icons` seen). No `env;objectives` /
      `env;itemCount` line was saved: no quest box was opened in that session before `/candle look parts`.

- **Seen in game again, 2026-11-18 night (a screenshot of the quest box, copy at
  `WowMerch/_agents/shots/20.png`, and one of the Riverglades list)**: the objective line works for a quest in
  the log ("0 / 12 Kill Meadowsbrook Farmhand": the game's own progress), our padlock reads in yellow, orange
  and red on the map and in the chain, the chain shows "Step 1 of 39", 17 quests in the log list with "turn in
  to <name>". The owner: "Can the Objectives be pushed to the left too" and "Id also like for in progress to be
  ... instead of ? unless they can be turned in" (the half-strength "?" read like a full one).
    - Changed by the planning session (off-game tests only; `/reload` is enough; installed): the objective
      lines start at the sheet's left edge: count, then a tick's place only when a line of that quest is
      finished, then the name; the count column is as wide as the widest count the game measures
      (`GetStringWidth` after `SetText`), 58 when it gives none. **In progress is three dots of OURS**
      (`Art/dot.tga` three times with a dark rim, in the mark's colour) in both marks modes; "?" is only
      "ready to turn in". The game's dots art stays on the icon sheet, not used. 41 test files pass
      (window_mock 191).
    - Not seen in game: the dots at marker size (22) and row size (20), the left-aligned lines.

- **"Terrors From the Deep" (2026-11-18 night; the owner, with a screenshot of the quest offered by "Painted
  Hide", copy at `WowMerch/_agents/shots/21.webp`: "Can you see why this quest wasnt in ours or questies
  db?")**: it IS in both. Quest 95260, level 42, from level 38, started by the OBJECT Painted Hide (629761) at
  Riverglades 72.3, 61.9, ended by Argo Brinewhistle (260231), then It Takes Guts (95261); starts and ends from
  QuestieDB's traces (`foreverObjectTraces.lua`, `foreverQuestTraces.lua`), level and text from the game's
  mined readings. For the owner's character (level 38, 391 quests done) the window had it: state open, a lone
  orange "!" marker at 72.3, 61.9 (visible in the Riverglades screenshot of the same evening) and row 24 of 28
  under "You can take" ("Level 42 · Painted Hide"), below the 17 quests of the log. Why it read as missing is
  my reading, NOT confirmed: the row is far down the list, the marker carries no name until hovered, and the
  search matched quest names only. Why Questie did not show it is not known (its database has the object).
  The saved file of 22:23 predates the find: no game reading of the object yet.
    - Changed (off-game tests only; installed; `/reload`): the list's search also matches who or what starts a
      quest (`View.rows`, `opts.find`: the row's giver name), so "painted" finds it; the search box reads
      "Search quests or quest givers". 41 test files pass.

- **One window: the old views removed (2026-11-18 night; `notes/standard-window.md`; the window's Opus agent;
  off-game tests only, NOT seen in game)**, the owner: "Can you completely remove the old view and make the
  candle look view the new standard view Its actually at a point now where I like it". Deleted: CandleUI,
  CandleShell, QuestTable, PaneQuest, the six Page files, CandleEntry, Kit and LookTest (13 files; a full copy
  of the addon and its tests from before is at `WowMerch/_agents/before-old-view-removal`). `/candle` opens the
  window (`/candle look` too); the key binding, the addon compartment and the minimap button (moved into
  `Window.lua`; `/candle minimap on|off` new) open it. The box's logic moved unchanged to `Box.lua` (`NS.Box`,
  a new `.toc` file: the game must be restarted), the Kit parts the window used into `Skin.lua`; `CandleMap.lua`
  and `Pins.lua` no longer use the old kit. `.toc` 26 files; 35 test files pass (41 before; `box_test.lua` new,
  101 checks; shell / pane / zones / web / search / ui / look tests deleted with what they tested); Lua in the
  addon 29,710 -> 18,573 lines. The nine `candle-*` pictures are pixel for pixel what they were.
    - Commands kept: `/candle`, `look` (`zone|quest|find|more|parts|print`), `icons`, `marks art|glyph`,
      `minimap on|off`, `pins [clear|world on|off|art candle|plain]`, `quest`, `zone`, `count`, `chain`, `find`,
      `copy`, `goal`, `goals`, `collect`, `survey`, `mine`, `reset`, `help`. Removed: `tab`, `print`, `window`,
      `size`, `skin`, `ui`, `search`, `web`, `look3`.
    - **No longer possible anywhere** (the cost; the owner was shown this list): the Now page (Here / At your
      level), the Zones page's sortable zone table and filtered quest table, the Goals page (goals still work
      through `/candle goal`, but none can be set from the window), the Web graph, the Search page over people
      and items, the quest pane's Mark done / Ignore / Set as goal / Web buttons (saved marks are still read,
      nothing sets them), Pin on map for an objective's spots, the Character dropdown (another saved
      character's view), the Settings page ("soon" distance and the level-up chat line keep their saved values
      but cannot be changed; "Only my faction" and "Hide ignored" have no effect now), the minimap button's
      right-click menu, the map's own giver dots and menus, the look test.
    - Left in place though nothing draws them: `Collect.dataCard`, `Pins.panel`; two comments in `Now.lua` name
      the old table and pane. Not confirmed on Forever: the chat copy window's new plain frame and that Escape
      closes it.

- **The single-window version is in the game folder** (2026-11-19, the owner: "Yes, install it"): the 13
  removed files deleted from the installed `KoboldsCandle`, the rest copied over (32 files, identical to the
  source; 26 in the `.toc`). `Box.lua` is new, so the game must be restarted. The copy installed before is at
  `WowMerch/_agents/window2-installed`. The two data folders were not touched.

- **Committed, not pushed (2026-11-19, the owner: "Yes, commit" and, for the workshop, "Yes, commit it")**:
  Candle `d772a60` (was `44d145b` before the name clean-up of 2026-11-22) "feat(window): one rebuilt window on the shared Kebold DB" (everything since `e71b16c`, 352
  files, 35 test files passing) and kobold-db `d118cc6` (was `a28c11a`) "feat: shared Kebold DB workshop and data addon" (its
  first commit, 332 files, 17 test files passing; it had no git identity, so it was given Candle's repo-local
  one, the no-reply address). Neither checkout shows anything pushed (Candle has `origin` but no
  remote-tracking branch; kobold-db has no remote).
    - **Found while checking what would be committed, NOT fixed: quest text read from the game carries the
      reading character's name** (the game fills the name in): the name is in 5 quest texts of
      `KoboldDB_Quests/DataQuests.lua` (installed in the game folder too) and in `collected/quests.json` (6),
      `mined.json` (5), `mined-report.md` (1); the same was already in Candle's first commit. Another player
      would read the owner's character name in those quests. To fix: the collector and the mining sweep put
      the name back as a placeholder when they read a text, the import scrubs the readings it already has, the
      data is rebuilt. Before any push or release.
    - Also for a push: the Windows user folder name is in paths of 4 Candle files and 5 kobold-db files.

- **Your character on Candle's map (2026-11-19; `notes/window.md` 10; the window's Opus agent; off-game tests
  only, NOT seen in game; `/reload` is enough; installed)**, the owner: "This is a great start. I want to make
  it where your character shows on the map like the real map." A marker of where the character stands, on the
  map shown (`C_Map.GetPlayerMapPosition(<shown map>, "player")`, so a continent too), turned by
  `GetPlayerFacing()` (NOT recorded before: probed, upright when nil) through `SetRotation`; art atlas
  `minimaparrow`, then `ui-hud-minimap-arrow-player`, then the file `Interface\Minimap\MinimapArrow`, then a
  gold dot of ours; above the quest markers, no mouse; moved at most 10 times a second while the window is
  shown, nothing rebuilt. On `/candle icons`; recorded under `collect.look` (`player;rotation|facing|position`).
  35 test files pass (window_mock 217); scene `candle-player`.
    - **The "no arrow" rule**: read by the planning session as "no guidance arrow" (section 1: "A resource, not
      a guide ... no arrow, no route forced on the player"). This marker shows only where the character stands
      and faces and never points at a quest, an objective or a pin. The owner was told of this reading and that
      a plain dot is the alternative.
    - Not confirmed: `GetPlayerFacing` and `Texture:SetRotation` on Forever; that `minimaparrow` points up
      unrotated and reads at 24 px; that the position call answers for a continent map.

- **New goal, review and next-tier proposal (2026-11-19; `notes/review-2026-11-19.md`,
  `notes/feature-inventory.md`; three Opus readers, read-only; NOTHING built, the proposal waits for the owner)**.
  The owner: "I want this to basically replace questies functionality while also working as everything the base
  game does in the quest log/map menu so that when we go to the quest log or map menu it opens up candle
  (basically being the default if you download it)."
    - **This goal collides with the hard rule** "never accepts, completes, abandons, tracks or shares a quest, and
      draws no arrow": a quest log needs track, share and abandon. Proposed wording (not decided): Candle acts on
      a quest only when the player presses a button that names the action (track, stop tracking, share, abandon
      through the game's own confirmation); it never accepts or hands in a quest, never acts by itself, and draws
      no arrow. Until the owner answers, the rule stands as written.
    - Review, highest first: the window never follows the character to a new zone (`Window.lua:1712`); a
      repeatable quest taken again reads "done", not "in your log" (`Rules.lua:506`); a collapsed header in the
      game's log may drop its quests (`Game.lua:161`, not seen); a log quest the data lacks is not shown
      (`View.lua:570`); 106 quests Candle cannot judge sit under "You can take" (profession skill is never read);
      every change repaints everything, the map twice (17 search keys = 0.26 s under LuaJIT). No protected call,
      no leak (30 repaints, 0 new frames). `Query`, `Graph`, `Counts`, `Consider` are dead (2,535 lines).
    - Counts: of the game's 22 quest-log functions Candle has 5 and part of 4; of 23 world-map functions 6 and
      part of 5; of 75 Questie features 8 and part of 17. Nothing takes over a key; none of the client names
      involved has been surveyed on Forever (the quest log is a panel inside the world map, 2.3).
    - Proposed tiers: 1 Candle is the quest log (probe round first; review fixes; a Log view beside the Zone view;
      the quest's text and track / share / abandon; objective spots on Candle's map from `Where.spots`; the quest
      log key through an override binding; a settings panel), 2 Candle is the map (party, corpse, flight masters,
      coordinates, zoom; only then the map key), 3 out in the world (minimap, tooltips, tracker), 4 depth.

- **Decided: Candle goes onto the game's own map window (2026-11-19; `notes/overlay-plan.md`; NOTHING built)**.
  The owner, on the proposal above: "we might not actually need to make a whole new map system we can overay the
  ingame system wherever possible", then "Yes lets plan for an overlay. this also is good with our approach of
  making the ah tool an upgrade to the base UI for kebold shiny. upgrading what is already there is great. We can
  definitely add a new view as well for anything else."
    - So: no key is taken over; the game's map window stays the map and the quest log, and its own track, share
      and abandon stay the only way to act on a quest. **The hard rule stands as written**; the reworded rule of
      the proposal above is dropped. Candle adds marks on the map's canvas, small marks and lines on the game's
      own rows and pages, and a panel fixed to the window's outer edge; never a frame over a Blizzard control.
      Candle's own window stays as the other view.
    - Stages: 0 a look-only round in game (`/candle survey map`: the window's parts, the canvas and its zoom,
      three test marks, the game's quest buttons in and out of combat); 1 quest givers, turn-ins and objective
      spots on the game's map, with the review's fixes that decide what a mark says (R2 to R6, R12, R18, R19,
      R9) and R1, R10, R11, R22; 2 Candle's list and quest box as a panel on the map window, with the window's
      refactor (R7, R8, R14, R17, R21); 3 minimap marks and tooltips; 4 Candle's own window grown as the other
      view. Sections 6.1 to 6.3 of `notes/review-2026-11-19.md` are replaced by this.
    - Not known and decided by stage 0: every name and size inside the map window, how the canvas scales, whether
      our frames there leave the game's quest buttons clean (U9 was never tested with a mark placed).

- **Overlay wave 1 (2026-11-19 night; `notes/overlay-plan.md` section 8; three Opus agents, each in its own copy
  of the tree under `WowMerch/_agents/overlay`; off-game tests only, NOTHING seen in game, nothing installed)**.
  The owner: "Are all the stages fully planned out? If not can you plan out the stages as well as they can be and
  then get opus agents to work on them". Every stage is now written as work items (section 8). Built and merged:
    - **P0, the look-only round**: `/candle survey map` (also `map status`, `map off`), in `Survey.lua` (no new
      file). Records under `collect.survey.map`: the parts of `WorldMapFrame` and `QuestMapFrame` two levels down,
      the canvas and its scale at each zoom, three orange test squares (Y at the character, C centre, K at 10, 10)
      and an empty box on the window's outer right edge, every `ADDON_ACTION_BLOCKED` / `_FORBIDDEN` event with
      whether in combat, `GetQuestsOnMap`, the mouse calls a frame has, non-player GUIDs of target and mouseover,
      minimap calls, the log walk with folded headers, the quest cap, loaded addon names. Only getters,
      `HookScript` and `hooksecurefunc` on the game's frames; `tests/lua/survey_map_mock.lua` (459 checks) fails on
      any mutating call or written key on the stand-in Blizzard frames.
    - **L1, what a mark says** (`notes/view.md` 8, `notes/rules.md`): the log comes before "done" (R2); "Failed"
      (R18); quests under a folded header kept while `C_QuestLog.IsOnQuest` says so, `env.logPartial` (R3); a log
      quest the data lacks gets a row and a short box (R4); a new section **"Might be for you"** for requirements
      Candle cannot judge, off the map by default, with profession skill read from the first of three calls that
      answers (`Game.probes.skill`) (R5); an empty completed list at login is not "nothing done" (reads at 3, 10,
      30 s) (R6); lists no longer dropped for a map change or a reputation gain that changes no answer, a search
      filters cached rows, `View.count`, same-named lookups from an index (R7 to R9); every giver and ender gets a
      marker, `row.givers` / `row.enders` (R12); objectives paired by kind and name (R13); tagged names in lock
      reasons, chain names, chat and goal lines (R14); no (-1, -1) spots or hubs, 19 hubs a faction gone (R19);
      clearer "why" words (R20). All zones at level 36: Horde "You can take" 904 -> 832 with 72 "Might be for
      you", Alliance 1,042 -> 959 with 83. Left: a spell "no" is still not believed (`Game.probes.spell` records
      whether the game ever answers false); specialization still not known.
    - **W1, the window made ready to share** (`notes/window.md` 11): `Window.lua` 2,241 -> 1,120 lines, split
      into `State.lua` (what a view shows and its commands, logic only), `QuestSheet.lua`, `Panel.lua` (the list
      and quest box as a component any frame can hold) and `WindowEntry.lua` (commands, icon sheet, minimap
      button, binding). **Four new `.toc` files (30): the game must be restarted.** Painting in scopes: a wheel
      notch, typing or reopening lays the map out 0 times (was 2), a first open once (was 3). R1 (follows the
      character unless a zone was picked since the last zone change), R8 (search waits 0.15 s, other zones from
      3 letters), R10, R11, R15 (client font fall back), R17, R21 (`UISpecialFrames` now holds
      `KoboldsCandleWindowEscape`, so Escape closes the zone picker before the window), R24. With W1 alone the ten
      pictures were pixel for pixel what they were; with L1 merged eight differ as expected (Undercity "You can
      take" 62 -> 60).
    - Merged tree: **37 test files pass**; every scene's report clean. Restore points: `_agents/overlay/base`
      (before the wave), `_agents/overlay/merged1` (after it).
    - Not confirmed on Forever (each guarded): the second value of `GetNumQuestLogEntries` is the quests held;
      `GetInfo` gives `isCollapsed`; `C_QuestLog.IsOnQuest`, `GetTitleForQuestID`, `IsRepeatableQuest`; which
      profession call answers; `STANDARD_TEXT_FONT`; how Escape treats a listed frame of ours; everything the
      probe is there to find.

- **Overlay wave 2: marks on the game's map and Candle's panel beside it (2026-11-19 night; M1 and D1 of
  `notes/overlay-plan.md` section 8; `notes/worldmarks.md`; one Opus agent in its own copy; off-game tests only,
  NOTHING seen in game, nothing installed)**. **Three more `.toc` files (33 in all, seven new since the last
  install): the game must be restarted.**
    - `WorldMap.lua` (711 lines): the ONE place that reaches the game's map window (`WorldMapFrame`, its canvas,
      scale, map id, size, hooks), every call guarded with a plain fall back; the settings; a candle button on the
      map with a menu of ours (a tick per layer, Candle's panel, Open Candle, the "soon" distance, the level-up
      line, the minimap button); `/candle map`, `map on|off`, `map <take|log|spots|notyet|done|unsure> on|off`,
      `map button <x> <y>|reset`, `map debug` (prints everything the adapter found).
    - `WorldMarks.lua` (465): quest givers and turn-ins from `View.markers`, objective spots of the log's quests
      from `Where` (one of eight colours a quest), as frames of ours on the canvas: 22 px on screen at every zoom,
      merged again when the zoom changes, at most 25 spots an objective and 300 frames in one pool, refreshed on
      show, map change, zoom and coalesced quest events, never per frame. Layers: take, log, spots on; notyet,
      done, unsure off. Hover is the game's tooltip; a left click on a giver opens it in Candle's panel (else
      Candle's window); the right click is passed to the map where a frame has `SetPassThroughButtons`. Zone maps
      only. One chat line a session when another addon that marks the map is loaded.
    - `WorldPanel.lua` (290): W1's panel under a frame of ours on the map window's outer right edge, 384 wide,
      its own state, following the map the game shows, without the "In your log" sections (`Panel` option
      `hide`); hidden when the screen has no room or the map is full size; `/candle panel [on|off]`; a strip of
      layer switches at its foot.
    - On the game's frames: getters, `CreateFrame` with theirs as parent, `HookScript` (OnShow, OnHide,
      OnSizeChanged), `hooksecurefunc` (OnMapChanged, OnCanvasScaleChanged). `tests/lua/world_mock.lua` (173
      checks) checks after every scenario that no mutating call reached a stand-in Blizzard frame and no key was
      added. Merged tree: **38 test files pass**; the eleven earlier pictures unchanged; scenes `world-marks` (8
      giver marks, 75 spots) and `world-panel`, reports clean.
    - Known and left: the "done" layer draws nothing (`View.markers` has no option for done quests); a click on a
      mark holding only "might be for you" quests shows the whole list; the button's menu closes only by its
      button; the docked panel's "N for you now" still counts log quests; the count beside a mark is a font of
      11 / scale, which the client may refuse at the closest zoom; spots are skipped for a finished objective.
    - **Everything about the game's window here is a guess until the round in game**: that marks parented to the
      canvas sit where x / 100 x width says, that `GetCanvasScale` is the zoom, that `OnMapChanged` and
      `OnCanvasScaleChanged` are called, that none of this blocks the game's own quest buttons. `/candle survey
      map` and `/candle map debug` are how the owner's session answers it. Still waiting, per the plan: D2, D3
      (the probe's answers), stage 3 (minimap, tooltips), stage 4.

- **First look at the overlay in game (2026-11-19, the owner; two screenshots of Orgrimmar and `/candle map debug`)**.
  Installed the same day (33 files; full restart). The probe (`/candle survey map`) was NOT run: the saved file
  has no map reading yet.
    - **Seen and now known for Forever** (the debug lines): `WorldMapFrame` has `GetCanvas`, `GetCanvasScale`,
      `GetMapID`, `IsMaximized`, `OnMapChanged`, `OnCanvasScaleChanged`, `HookScript`, `GetRight`,
      `GetEffectiveScale`; the canvas is 1002 x 668 and has `GetScale`; canvas scale 0.696 windowed; Orgrimmar is
      map 1454, `mapType` 3, Candle's zone `m1454`; all five hooks took; frames of ours parented to the canvas sit
      where x / 100 x width says (marks under the right people in the screenshots); `SetPassThroughButtons` exists
      on our frames ("right click passes to the map: yes"); the panel sits outside the window's right edge and has
      room at 1365 px; no error. The map window is `IsMaximized` false when windowed.
    - **"The icons only seem to show up in org ... only showing up in cities for some reason not in zones."**
      Cause, from Blizzard's own UI source (wow-ui-source, `classic_era`: `MapCanvas_PinFrameLevelsManager.lua`,
      `MapCanvas_DataProviderBase.lua`, `Blizzard_WorldMap/Vanilla/Blizzard_WorldMap.lua`,
      `MapExplorationDataProvider.lua`): the game's pins take ABSOLUTE frame levels from 2000 up, in the order
      their types are registered, and the first, the explored-area layer (`PIN_FRAME_LEVEL_MAP_EXPLORATION`), is a
      frame as large as the canvas. Candle's marks sat at the canvas's own level + 50 to + 99, so on a zone map
      they were drawn under the explored art; a city has none. **Not seen on Forever itself**: the source is the
      original game's client; the fix reads the levels at run time.
      Fix (`WorldMap.lua` `A.levels`, used by `WorldMarks.lua`, `Pins.lua`'s flames on the game's map, the probe's
      three squares and the candle button): (1) the window's `GetPinFrameLevelsManager():GetValidFrameLevel(type)`,
      getters only: spots at the area POI level + 1, givers + 2 to + 41, flames + 46, all far under the group
      members' and the player's pins; the button above every pin type + 20; (2) no manager: above the highest shown
      child of the canvas that is not ours (`WM.own` keeps our frames; this also covers the player's arrow);
      (3) neither: the canvas's level + 50 / 60 / 100 / 150 as before. `/candle map debug` has a `levels:` line
      (where they came from, the explored layer's level, the group members', the canvas's highest child).
    - **The candle button could not be seen**: three round buttons of other addons stack at the map's top left
      corner where it was (10, -10). Default place now (44, -10); it draws above every pin, so it no longer sits
      under them either. `/candle map button <x> <y>` still moves it.
    - **"I dont see in progress quests on the candle window. We definitely want that."** The docked panel left
      "In your log" out on purpose (default 3 of `notes/overlay-plan.md` section 7: the game's list is beside it).
      Reversed: the zone's log quests are the panel's first section again; only "In your log, elsewhere" stays out
      (my reading: the panel is about the map shown; ask if the owner wants those too). My reading of "the candle
      window" is the panel beside the map; Candle's own window always listed them.
    - The owner had switched every layer on (Not yet, Done, Maybe): the padlock marks in the screenshots are the
      "Not yet" layer, not a fault.
    - Tests: `world_mock` 197 checks (levels from the manager, without it, with neither, the cap, no climbing over
      our own frames on a second refresh, the panel's log section), 38 files pass, 13 pictures with clean reports.
      Off-game only; NOT seen in game.

- **Second look at the overlay in game (2026-11-19, the owner; Ashenvale, a level 26 orc mage; the frame level fix
  installed and `/reload`)**.
    - **Seen**: marks and objective spots show on a zone map (Ashenvale: 4 giver marks, 73 spots), so the frame
      level fix works. `/candle map debug`: `levels: spots 2025, givers 2026 to 2065, button 2943, from the game's
      pin levels (GOSSIP 2024); canvas 3, explored layer 2002, group members 2920, highest child 2920`. **Forever
      has the pin level manager; `PIN_FRAME_LEVEL_AREA_POI` is not a level of its own there (GOSSIP was the highest
      of Candle's candidates), the explored layer is 2002, group members 2920.** The candle button shows at (44,
      -10) beside the other addons' three. `/candle survey map` was run and its file saved (the frame tree of the
      game's map window and quest log is in `collect.survey.map`); **its answers have not been read yet** (D2 and
      D3 wait on them).
    - **"Can you research why these quests in ashenvale aren't here. I think questie says they would be ... this
      could be a consistent problem"**: the panel beside the map showed "11 for you now" and "You can take 7" with
      no "In your log". Reproduced off-game with the character from the saved file (side, level, class, race, the
      176 done quests) and the log on the screenshot: **the data is right**. Candle gives the same header (11 for
      you now, 29 in the zone, 7 to take) and the 11 holds four log quests listed first: Between a Rock and a
      Thistlefur and Troll Charm (Ashenvale), The Essence of Aku'Mai and Amongst the Ruins (Blackfathom Deeps;
      given at Zoram'gar). All nine log quests on the screenshot are in the data under the zone the game's log
      names. **Most likely cause of the picture: the list was two wheel notches down** (240 units puts "You can
      take" 36 units under the list's top with a blank band above, as on the screenshot; the list dropped rows that
      were half out, its scroll bar was 3 px wide, and nothing else moves the list: a zone change resets it). Not
      proven: nobody saw the wheel turn.
    - Changed because of it: (1) a list that cuts its children at its edge draws half rows instead of leaving
      them out (`Panel` `o.clips`; a client without `SetClipsChildren` keeps whole rows), and the scroll bar is 6
      px; (2) **a log quest the game files under another zone is this zone's "In your log" when its turn-in stands
      on this map or an objective not finished yet is found on it** (`View` `hereFor`; `row.away` = that zone's
      name, `row.here` = "turnin" | "objective", the line ends "listed under The Barrens", `info.awayHere`). The
      Warsong Reports is a Barrens quest whose three deliveries are in Ashenvale: it was under "elsewhere", which
      the docked panel leaves out. It counts in "for you now", not in "in the zone". Candle's own window gets the
      same rule. (3) `/candle map debug` has a `panel:` line (zone, what each section holds, rows drawn, how far
      scrolled).
    - Also on the screenshot, not changed: the other quest addon's tracker shows through the docked panel (it is
      drawn above it).
    - **"I'd also like for the quests to always tell the user where to get the item they need. Hovering over could
      show the item too"** (with Waters of Xavian open: "0 / 1 Xavian Water Sample" and nothing about where).
      Candle knew (Found in Xavian Waterfall, Ashenvale: 1 known spot) but only under More details. Now, in the
      quest box's first view, under every objective not finished yet: one small line from `Box.objectiveWhere`
      (the same `Model.questDetail` rows as "Where to find"): "Found in Xavian Waterfall · Ashenvale", "Drops from
      Venture Co. Enforcer (level 14-17), ~10% · The Barrens (+2 more)", "Ashenvale: 22 known spots" for a
      creature, "Where to get it: not recorded". Hovering the objective shows the game's own item tooltip
      (`GameTooltip:SetItemByID`) with every source under it; for a creature or object, Candle's lines.
      **Not confirmed on Forever**: that lines can be added to the tooltip after `SetItemByID`.
    - Tests: `world_mock` 220 checks, `view_test` 164 (fixture quests 301 and 302), 38 files pass, 13 pictures
      clean (`candle-objectives` shows the lines). Off-game only; none of this round's changes seen in game.

- **The map probe's answers, read 2026-11-19 (the saved file of the second look; `collect.survey.map`, one look:
  Ashenvale, windowed, no zoom change, no quest selected, not in combat)**. Seen on Forever (build 1.60.1.70959):
    - **The quest panel is the modern one**: `QuestMapFrame` 330 x 506, strata HIGH, level 2, a child area of the
      1035 x 534 windowed `WorldMapFrame`; its parts `ContentsAnchor` (330 x 497), `QuestsFrame` (308 x 497, with
      `ScrollFrame` 308 x 468 and a hidden `CampaignOverview`), `DetailsFrame` (308 x 502, hidden until a quest is
      opened, 9 children that the walk did not record), `EventsFrame` and `MapLegend` (both hidden), the three
      tabs `QuestsTab` / `EventsTab` / `MapLegendTab` (**all hidden**: Forever shows the quest list only),
      `QuestSessionManagement` (hidden). The two border frames inside sit at level 102.
    - The map window: `BorderFrame` (close button and the maximize button at level 510), `NavBar` 583 x 33,
      `ScrollContainer` 697 x 465 with the 1002 x 668 canvas (211 children), `SidePanelToggle` (the game's own
      button that opens and closes the quest panel), `WorldMapTrackingOptionsButton`, `WorldMapTrackingPinButton`.
    - The log: 30 entries, 11 headers, 8 of them folded, and the walk still found all 19 quests (R3's fix holds).
      `C_QuestLog.GetMaxNumQuestsCanAccept()` = 40, `GetMaxNumQuests()` = 175. No quest was selected, so the quest
      text call was not tried (D3 still open).
    - `C_QuestLog.GetQuestsOnMap(1440)` answers: 8 quests, each with `questID`, `x`, `y`, `inProgress`,
      `isQuestStart`, `numObjectives`, `isDaily`, `isMeta`, `isMapIndicatorQuest`, `isCombatAllyQuest`, `mapID`.
    - A frame of ours has `SetPassThroughButtons`, `SetPropagateMouseClicks`, `SetPropagateMouseMotion`,
      `SetMouseClickEnabled`, `SetMouseMotionEnabled`.
    - A creature's GUID is readable on mouseover (`Creature-0-...-11901-...`: the NPC id is in it), and the tooltip
      processor has the types `Unit`, `Item`, `Object`, `Quest`: stage 3's mob tooltips can know the mob.
    - The minimap answers `GetZoom` (5 of 6 levels), size 198, `GetPlayerFacing`, `UnitPosition`,
      `C_Map.GetWorldPosFromMapPos`; rotate is off: stage 3's minimap marks can be placed.
    - 61 addons, among them Questie, EllesmereUI, RareScanner, ForeverDungeonJournal.
    - **Not answered**: full size against windowed, any zoom but the first, whether "action blocked" ever comes
      (no combat, no press of the game's track / share / abandon while armed), the quest text.
- **The owner, 2026-11-19, after the write-up: "I also do not want a side panel. I basically want to replace the
  base quest panel. That might require reworking the logic of how that generates."** This reverses default 1 of
  `notes/overlay-plan.md` section 7 and takes D1's host (the outer right edge) and D2 (lines on the game's own
  rows and page) out of the plan. **Nothing is built for it; what it takes was laid out to the owner the same day
  and three decisions are his**: (1) track, share and abandon, which a replaced panel must offer itself, so the
  hard rule's wording has to change or the game's page has to be reachable for them; (2) cover the game's list
  with a frame of ours in its slot (recommended; nothing of theirs hidden) or hide it; (3) what the slot shows:
  the whole log first, the zone's offers after it, or two tabs.
  From Blizzard's source (`Gethe/wow-ui-source`, branch `forever`, read the same day, not seen in game): the list
  is rebuilt by `QuestLogQuests_Update` into pooled rows under `QuestScrollFrame.Contents`; a quest's page is
  `QuestMapFrame_ShowQuestDetails(questID)` / `_CloseQuestDetails` / `_OpenToQuestDetails`, all plain globals a
  post-hook can follow; its three buttons call `QuestMapQuestOptions_AbandonQuest` / `_ShareQuest` / `_TrackQuest`;
  no protected template and no combat check was found in `QuestMapFrame.lua` or its XML.
- **The owner, 2026-11-19, evening, after that write-up: Candle's own window becomes the quest and map screen;
  the game's window is left whole.** His words: "I actually think that the zone first approach as long as it
  shows anything that can touch the zone you are viewing is great. Because the in your log but elsewhere section
  covers most of that. It can be broken down by zone too but minimizing only shows just that 1 line. I think
  track is good to keep. We can use it like blizzard uses it to show our areas/quest locations on the map." and
  "as long as we get all functionality into candle we don't even need to replace the map/quest screen. we can
  just have the map and quest keybinds go to that screen when enabled. that way we dont have to worry about
  breaking up any elements".
    - **Decided**: (1) nothing of Candle's goes into the game's quest panel (the idea of the entry above is
      dropped, with the side panel and D2); (2) the map key and the quest log key open Candle's window when the
      player switches that on (this reverses "takes over no key" of the morning); (3) the list stays zone first,
      with "In your log, elsewhere" grouped by zone and one line when folded: **no log-centred rework**;
      (4) **Candle gets Track**, and tracked quests are the ones whose places show on the map. The hard rule in
      `CLAUDE.md` was reworded for Track the same day; share and abandon are NOT decided, accept, hand in and the
      arrow stay out.
    - **The plan is `notes/own-window-plan.md`** (what the game's screen does that the window lacks, the work
      items K1 keys, L2 the log in the list, Q1 the quest complete, T1 track, M2 objective places on Candle's own
      map, X1 retire the side panel, M3 people and places, M4 zoom, A1 share and abandon). **Nothing is built.**
    - My readings, not his words: Track sets the game's own tracked state (a list of Candle's own if the game
      refuses the call); nothing is tracked by itself; with nothing tracked the log's quests' places still show;
      the marks on the game's own map stay behind their switch. Four questions for him are at the end of the plan.
    - Not known on Forever (wiki only, never surveyed): `GetBindingKey("TOGGLEWORLDMAP")` /
      `("TOGGLEQUESTLOG")`, `SetOverrideBindingClick`, `ClearOverrideBindings`, `InCombatLockdown`,
      `C_QuestLog.AddQuestWatch` / `RemoveQuestWatch` / `GetQuestWatchType`, the party, corpse, graveyard and
      point-of-interest calls. K1's `/candle keys status` is the first probe.
    - **Later the same evening, the owner on the plan's questions**: "I think share and abandon should be in
      similar spots as they would in the quest details part in the normal log. we can definitely include that
      here." (decided: Candle has Share and Abandon, a row of buttons at the foot of the quest's page; the hard
      rule in `CLAUDE.md` reworded again; item A1 moved into wave 2). "With nothing tracked i'd expect it to look
      something similar to this where its just the open quests available as you aren't tracking any of your
      quests you have to do. Tracking should just be if it shows on the map/minimap for the objective
      areas/markers." (with a picture of the game's Orgrimmar map carrying Candle's giver marks; decided: a held
      quest's objective places and markers show only when it is tracked; this replaces my reading above that the
      log's places show when nothing is tracked). **He asked for Track to be explained before deciding what it
      is**: a set of Candle's own (recommended after this message: no game call, the game's and other addons'
      trackers untouched, nothing can fill the map by itself) or the game's own tracked state; the comparison is
      section 5 of the plan. My readings: a quest ready to hand in keeps its "?" untracked, and the open quest's
      places show while its page is open. Looked for and not found in the game's saved files: any saved setting
      for tracking on accept, and the names of the map and quest log key commands (only changed bindings are
      saved).
    - **Then, on Track: "oh yes lets use the games state of tracked. we dont need to follow its rules 100% on how
      that displays on the map/minimap but we will follow it mostly."** Decided: Track sets and reads the game's
      own tracked state (so the game's tracker on screen and Candle agree, and anything that tracks on accept
      shows on Candle's map without a press); how a tracked quest is drawn is Candle's own. Fall back when the
      client refuses or lacks the call: a set of Candle's own. Every question of the plan but one is answered
      (left: whether the marks on the game's own map stay on once the keys are Candle's).
    - **Code review, as asked by the owner the same evening**: the three-reader review of the morning
      (`notes/review-2026-11-19.md`, R1 to R24) read the code as it was BEFORE the overlay waves. Everything built
      after it has tests and pictures but no independent read: wave 1 (P0 in `Survey.lua`, L1's logic fixes in
      `View` / `Rules` / `Game` / `Model`, W1's split into `State`, `QuestSheet`, `Panel`, `WindowEntry`), wave 2
      (`WorldMap.lua` 808 lines, `WorldMarks.lua` 469, `WorldPanel.lua` 314) and the two fix rounds after the
      looks in game (frame levels, `hereFor`, the "where to get it" lines, the clipped list). Against the last
      commit that is 13 files changed (+2,701 / -1,782) and 7 new files, none committed. Of the review's own
      findings, R16 (other languages) waits as V8.
    - **Dispatched the same night** (owner: "Go ahead and do a fable code review in the side. lets not let this
      stop production. If the plans for the next waves are fully built we can dispatch opus. if not please work on
      the plans and dispatch opus on them. We can use as many opus agents right now to expedite work. After they
      are done do reviewer agents"). The work items were re-cut so no two agents own one file, with the contracts
      between them written down (`notes/own-window-plan.md` sections 4.1 and 4.2). **Wave A, five Opus agents,
      each in its own copy under `WowMerch/_agents/own/<item>`** (`base` there is the restore point and the merge
      base; baseline 38 test files pass): KEYS (`Keys.lua`, the map and quest log keys), LIST (`View`, `Panel`,
      `State`: "elsewhere" by zone, "19 / 40", tracked rows, the quest box's foot), QUEST (`Game`, `Box`,
      `QuestSheet`, `Chat`: the description text, failed / timer / money, Track on the game's state, Share,
      Abandon, the stricter no-automation test), MAPS (`WorldMarks`, `WorldMap`, `Window`, `CandleMap`: quest
      places on Candle's own map by the tracked rule, the side panel deleted), TIPS (`Tips.lua`: "needed for" in
      tooltips, overlay-plan T2, unblocked by the probe). **Three Fable readers, read-only**, on the code built
      since the morning's review: findings go to `_agents/own/review/{game-map,window,logic}.md`. Wave B (minimap
      marks, people and places, zoom) is outlined in 4.4 and gets its last details when wave A is merged. NOTHING
      of this is merged, installed or seen in game yet.
    - **State late that night (work in progress; the main tree is still untouched)**. All five builders
      finished; their copies were merged three-way into `_agents/own/merged` (`_agents/own/merge.py`; set
      `MERGE_INTO`), an integration agent made the wave whole there: **41 test files pass, 19 picture scenes
      clean** (`notes/wave-a-merge.md` in that copy; scenes `candle-whole`, `candle-whole-quest`). `.toc` 36 files
      (`Marks`, `Keys`, `TipIndex`, `Tips` added, `WorldPanel` gone): a restart is needed when it is installed.
      Reviews, all Fable, in `_agents/own/review/`: the earlier code `window.md` (13), `logic.md` (13),
      `game-map.md` (13); the wave itself `waveA-quest.md` (18; QA1 high: the abandon fall back acted on an
      unverified selection), `waveA-list-keys.md` (14; LK1 high: a taken key with no way back by itself),
      `waveA-maps-tips.md` (16). 87 findings, 5 high. **Six Opus fix agents are running**, each in a copy of the
      merged tree (`_agents/own/base2` is their merge base): `fixquest`, `fixlogic`, `fixkeys`, `fixwindow`,
      `fixmap`, `fixtips`, cut by file ownership. Left for the owner, not changed: LK13 (both keys open the window
      at the character's zone, as the game's map key does; plan section 6 also said "as it was left").
      Next: merge the six into `merged`, every test and picture, then bring `merged` into the main tree.
    - **Wave A is in the main tree (2026-11-19, end of the night; off-game tests only, NOTHING of it seen in
      game, not installed, not committed)**. The six fix agents were merged into `merged`, a last integration
      agent closed what they handed each other (`notes/wave-a-merge.md` section 7), and `merged` was brought into
      this tree three-way against `_agents/own/base` (51 files; `WorldPanel.lua` deleted). **Here: 41 test files
      pass; 21 picture scenes, every report clean.** `.toc` 36 files: restart needed.
        - What the reviews changed, per file group: `notes/actions.md` 6 (quest actions: QA1 to QA18, LG8 to
          LG10), `notes/view.md` 10 and `notes/rules.md` (logic: LG1 to LG7, LG11 to LG13, LK9, LK10),
          `notes/window.md` 12 (WN1 to WN13, LK4, LK5, MT7, MT9, MT10), `notes/keys.md` (LK1 to LK3, LK6 to LK8,
          LK12), `notes/tips.md` 7 (MT3, MT4, MT11 to MT13), `notes/worldmarks.md` 10 (GM1 to GM13, MT1, MT2,
          MT5, MT6, MT8). Each fix has a check that fails without it (mutation runs are named in those notes).
        - **Not fixed, on purpose or for later**: LK13 (the owner's call: both keys open at the character's
          zone); GM13 a and b, MT16 a, c, d and WN13 c (duplicated helpers and frame code across files:
          tidy-ups); the zone picker lists "Blackrock Depths" twice and Arathi Basin under Dungeons, and shows 17
          of 129 lines with no sign that more follow (needs `Model.zoneList`); a quest a person offers after a
          mark was clicked joins the filtered list only at the next click.
        - **Seen in the pictures, to check in game**: in `candle-whole-quest` the objective sentence loses its
          last line ("... Apothecary Johaan in" without "Brill."): the height the sheet estimates and the
          picture's wrapping disagree; in `candle-actions` a reward button's name plate starts above its icon.
        - **`notes/wave-a-in-game.md` is the one ordered list of what the owner has to try.** Its first step is
          four status commands (`/candle keys status`, `quest status`, `tips status`, `map debug`) that change
          nothing and say which of the calls Forever has. Nothing about the key, track, share, abandon, quest
          text or tooltip calls is known on Forever until then.
        - New contracts since the plan's 4.1: `NS.Game.track(id [, on]) -> ok, why` (false with words when the
          game answered but did not show the change; Candle's own list only when the calls are missing or raise,
          for the session); `Game.onTrack(fn)`; `env.logOrder`; `Win.openHere([showList])`, `Win.onShown(fn)`;
          `Marks.build(zoneKey, env, opts)` is what a minimap item reads (`notes/worldmarks.md` 9).
        - Restore points: `_agents/own/base` (before wave A), `base2` (wave A merged, before the fixes),
          `merged` (what is here now). Agents used: 5 builders, 6 fix agents, 2 integration agents (Opus); 6
          reviewers (Fable).
        - **Installed 2026-11-19 at the owner's word ("Yes, install")**: `KoboldsCandle` copied into the game's
          `Interface/AddOns` (identical to this tree afterwards; `WorldPanel.lua` removed there; 36 files in
          the `.toc`). The folder as it was before is `_agents/waveA-installed-before`. `KoboldDB` and
          `KoboldDB_Quests` were left as installed: they differ from the workshop's only in the build date
          line. The game was running during the copy: it has to be closed and started again (a `/reload` is
          not enough: four files are new to the `.toc`). Not seen in game yet; not committed.
- **First look at wave A in game (2026-11-19, the owner; one screenshot of the game's map on Thousand Needles, and
  the saved file after his restart and `/reload`)**. His words: "I've done it and reloaded. Its still showing the
  old quest but the map icons still work. i dont have the side bar anymore sadly".
    - **Seen**: the new build loads (the saved look record is version 4 of today and carries the new lines); Candle's
      marks still draw on the game's map; the candle button is in its place. From the saved record, now known on
      Forever: `C_QuestLog.GetQuestWatchType` exists and answers (`env;trackRead`), so tracking is read from the
      game; `C_QuestLog.GetMaxNumQuestsCanAccept` answers (the game's own list reads "Quests: 24/40");
      `GetProfessions` answers; `C_SkillInfo.GetSkillLineInfoByID` exists (not called); `GetPlayerFacing` and
      `Texture:SetRotation` answer (the player arrow); font locale `enUS`.
    - **On the screenshot every quest of the game's log carries its tick** (the game's tracked column): either
      Forever tracks a quest when it is accepted or something else tracks them all. If so `env.tracked` holds the
      whole log and "nothing tracked" will be rare. Not settled: `/candle quest status` before and after accepting
      a quest will say.
    - **Why the game's own quest log still opened**: the keys are off by default and the saved `settings.keys` is
      empty, so `/candle keys both` was never typed; the map key is still the game's. None of the four status
      commands was run (no `collect.survey.tips`), so the key, share, abandon, quest text and tooltip calls are
      still not known.
    - **"i dont have the side bar anymore sadly"**: the side panel was removed on his word of the same day ("I also
      do not want a side panel"). With the keys off, the game's map now shows Candle's marks and nothing of
      Candle's list. Told him: switch the keys on (the list is in Candle's own window), and that the panel is in
      the restore point (`_agents/own/base`: `WorldPanel.lua`, its menu entry and tests) if he wants it back for the
      times the game's map is open. **Not decided.**
- **Second look at wave A: Candle's own window in game (2026-11-19, the owner; a screenshot of the window on
  Thousand Needles)**. **Seen working**: the window with the game's map art, the giver marks, the turn-in "?" and
  in-progress dots, objective spots in one colour a quest (so the game's tracked state is read and the tracked
  rule draws), the "Marks" button, "16 for you now · 74 in the zone", "24 / 40 in your log" (the same 24 / 40 the
  game's own list showed), a marker filter ("Showing: Scrolls · show all") with its one quest.
    - **His words**: "There are some usability issues. I'd expect if you close the map and open it back up no
      matter where you ended you should start back in your current zone. It shouldn't auto have a quest open. It
      often opens to a drilled down quest giver. I think if you click off of the quest giver on the map it should
      auto click the 'show all'."
    - **Changed because of it (off-game tests only, not installed yet)**: (1) **every plain open starts fresh**:
      `State.fresh()` (no quest open, no marker filter, no search, the list at its top, nothing picked) and then a
      forced follow to the character's zone: `Win.toggle(show, keep)` and `Win.openHere`. `keep = true` is only for
      a caller that has just said what to show: `/candle look quest | zone` and a mark clicked on the game's map
      (`WorldMap.openMarker`, `openWindow`). This reverses the morning's rule that a picked zone or an opened quest
      survives closing the window, and **settles LK13**: both keys open the list at the character's zone.
      Crossing a zone border while reading a quest still keeps the quest open (WN7). (2) **a click on the map that
      is not on a giver clears the marker filter**: `CandleMap` tells its host about a click that hit no zone
      (`opts.onMiss`), and a click inside the zone shown does the same. An open quest box is left alone by it.
    - Tests: `window_mock` 522 -> 532 checks (the fresh rule, the click, `keep`), three older checks turned
      around; `keys_mock` and `world_mock` follow the new rule (a quest's places come back on the game's map only
      when the window is opened with the quest kept). 41 test files pass.
- **Third look at wave A: the list and the marks (2026-11-19, the owner; a screenshot of the window on Thousand
  Needles, eight held quests, "25 / 40 in your log")**. **Seen working**: "In your log" with eight rows, ready
  quests first, the chain badges, the elite sign, "listed under Thunder Bluff" on Steelsnap (the rule that a quest
  the game files elsewhere is listed where it has something to do), "+ In your log, elsewhere 17" as one folded
  line, "You can take". **Every held row carries the tracked strip**: all his quests are tracked, so the strip says
  nothing as it is.
    - **His notes**: "active escort quest path/progress"; "Quests to turn in are grouped by turn in location
      (person/item)"; "Update in progress to show objective"; "Quests to pick up are sorts by area then quest
      giver"; "Cant see dead body on map"; and "The dots are not that descriptive for the quest objectives when
      multiple are out. the ... should just be a grey ? like when you cant turn a quest in".
    - **Dispatched the same hour, two Opus agents in copies under `_agents/own/looklist` and `lookmarks` (merge
      base `b3`)**; the items and the contracts between them are `notes/own-window-plan.md` 4.2b. LIST2: ready
      quests grouped by where they are handed in, a quest in progress shows what is left to do, "You can take" by
      area then giver, the tracked strip in its places' colour, hover. MARKS2: a grey "?" for a quest in progress
      (this replaces the three dots; the earlier "?" at half strength had not read in game, hence the dots), an
      objective place as a badge that says its kind, one colour a quest per map, hover both ways, the corpse on
      Candle's map. Not built yet; the fresh-open change above is not installed either.
    - **The escort's path is not in the batch**: the shipped data only knows a quest is an escort (from its text).
      Looked for a route source: neither the workshop's source checkout (`kobold-db/sources/Questie/Database`:
      `QuestieDB.lua` and `Corrections` only) nor the installed quest addon's `Database` folder holds a file that
      names waypoints. Where a route for an escorted person could come from is not known.
    - **LIST2 and MARKS2 built, merged here and installed (2026-11-19; off-game tests only, NOT seen in game)**.
      `notes/view.md` 11 and `notes/worldmarks.md` 11 are the builders' notes. In the tree: ready quests under a
      header per hand-in person or object (`View.logGroups`); a quest in progress reads "Level N · 4 / 8 Kill ...
      +1 more" (`View.todo`); "You can take" under area headers, nearest first, a "Low level" group last
      (`View.areas`); the grey "?" for a quest in progress (the three dots are gone); objective places as 17 px
      badges in the quest's colour with a sign for kill, loot, use or open, talk to, go to (the game's cursor
      atlases first, our own `Art/sign_*.tga` as the fall back; `tools/make_art.py`), spots of one objective kept
      2 map units apart (`Marks.SPREAD`, the builder's addition); colours handed out per map (`Marks.colourOf`),
      the tracked row's strip in that colour; hover both ways (`state:setHover`, scope `hover`); the body on
      Candle's map when dead (`C_DeathInfo.GetCorpseMapPosition`, API documentation only; a `body:` line in
      `/candle map debug`). Merge: two files conflicted whole because one builder wrote CRLF line endings
      (merged again with the endings made the same); two checks that tested "no setHover" hid the real one.
      **41 test files pass, 26 picture scenes clean.** Installed at the owner's word ("install it when the marks
      builder is done") together with the fresh-open change; the folder as it was before is
      `_agents/look2-installed-before`. Six new `.tga` files: a `/reload` loads the Lua, but new art may need the
      game restarted (a green square means the file was not found). No reviewer has read this batch yet.
    - **Then the owner, with a screenshot of the quest chain's "1. One of: A or B or C ..." paragraph (about forty
      quest names run together)**: "lists like this are a little cluttered. can they be bulleted/labeled better and
      easy to see as an item with a hover state and saying where its from". Dispatched as CHAIN2 (one Opus agent,
      `_agents/own/lookchain`, merge base `b3`; owns `Box.lua` and `QuestSheet.lua` outside `Sheet.actions`): a set
      of alternatives becomes a heading and one item per quest with its mark, its name and who gives it where, a
      hover state, a click that opens it, folded past about eight; the same item wherever the box runs several
      quests into one sentence. Not built yet.
    - **The owner's correction on the grey "?" (same hour)**: "you turned quests still in the logs as grey ?'s. I
      actually only meant for that for icons on the map that only include guys to turn in quests to that aren't
      finished. Those can still be ! as in your log and not having a ? is implied to be not finished". So: **the
      grey "?" is the MAP's** (a person who takes a quest that is not finished); **on a list row, in the quest
      page and in a list item a held quest that is not finished is a "!"**, and only a ready one is a "?". Done
      where the mark is set (`Panel.lua` row, `QuestSheet.lua` three places: `mark == "progress"` draws "take");
      `Skin`'s "progress" stays the grey "?" for the maps and the key.
    - **CHAIN2 built and merged (`notes/window.md` 13; off-game only, NOT seen in game)**: a set of two or more
      quests in the quest box is a label ("1. One of these 40 quests") and one item per quest (mark, tagged name,
      under it who gives it and where), ordered this quest / in your log / can take / not yet / done, folded at 8
      with "Show all N" / "Show fewer", each list folding on its own (`host.view.lists`); the item lights under
      the mouse without a paint, shows the row's tooltip and opens the quest on a click. Also Before this, Opens,
      Requirements ("Do one of these N quests"), Keep in mind, and a locked quest's state line ("Locked: Do one
      of 40 quests"). Three files conflicted on line endings again and one `end` was lost between two test blocks
      in the merge (put back). **41 test files pass, 28 picture scenes clean** (`candle-oneof`,
      `candle-oneof-all`). **Installed with the correction** (the installed folder matches this tree; `/reload`
      is enough). No reviewer has read LIST2, MARKS2 or CHAIN2 yet; nothing is committed.
    - **The owner could not find how to track (same day, with a screenshot of Stranglethorn Vale: "I dont know how
      to change my tracked/untracked"; then "Yes, add it").** Seen in that screenshot: only some held rows carry the
      strip, so not every quest is tracked on Forever any more. Built in the main tree (`Panel.lua` only; off-game,
      NOT seen in game; installed the same day at the owner's word, backup `_agents/track-box-installed-before`): **a drawn tick box at the right end of line two of every quest in the log**
      (14 px, `Panel.TRACK_BOX`; outline `Panel.TRACK_EDGE`; filled in the strip's colour when tracked). A plain
      click on it is `Panel.rowClick(..., true)`, the row's own shift-click, so `Game.track` is still reached from
      that one function and only from a click (`noauto_test` unchanged). Its tooltip is `Panel.trackTip` ("Track" /
      "Stop tracking", the quest, what it does); the row's tooltip says "Shift-click, or the box on the right, to
      track". Line two stops short of the box. Not shown when the tracked state is not known or the quest is not
      held. **Not done: "tracked" in the key under the map** (the key has no reading of the tracked set; said to
      the owner). I first proposed the box at the left edge; it is at the right because the left would have pushed
      held rows' marks out of line with the others. 41 test files pass (window_mock 641 checks), 28 pictures clean.

(Add dated entries here: what the survey answered for U1 to U10, what the owner saw, what changed because of it.)

### Wave A, the four status commands in game (owner, 2026-11-20; screenshots of chat and the saved file)

Installed files equal the workshop's (the two data folders differ only in the build date line). Client build 71037.

- **Keys** (`/candle keys status`, both switches on): all eight calls exist (`GetBindingKey`,
  `SetOverrideBindingClick`, `ClearOverrideBindings`, `SetOverrideBinding`, `GetBindingAction`, `InCombatLockdown`,
  `IsInInstance`, `CreateFrame`). The binding names are right: `TOGGLEQUESTLOG` = L, `TOGGLEWORLDMAP` = M. An
  override on a key that already has a game command is accepted and reads back as ours (`CLICK
  KoboldsCandleKeyButton:quest` / `:map`). Shift + L was free and now opens the game's quest log (reads back
  `TOGGLEQUESTLOG`). **Shift + M is the game's `TOGGLEBATTLEFIELDMINIMAP` on a default client, so the map key has
  no Shift way to the game's map**: another way is needed (another modifier, or a button in Candle's window).
  Presses seen 0 when the status was typed: whether a press opens the window is still not recorded.
- **Quest page** (`/candle quest status`, nothing selected in the game's log): 36 held,
  `C_QuestLog.GetMaxNumQuestsCanAccept` 40, `GetSelectedQuest` 0. `GetQuestLogQuestText(log index)` gave the
  right quest's description (371 characters) and objective text. `C_QuestLog.GetTimeAllowed` nothing (not a timed
  quest), `C_QuestLog.GetQuestTimers` a table of 0; **missing: the global `GetQuestTimers`, `GetQuestIndexForTimer`,
  `IsQuestWatched`**. `C_QuestLog.GetRequiredMoney` answers **-1** for a quest that needs none (not 0).
  `C_QuestLog.GetQuestWatchType` 1, `GetNumQuestWatches` 25; `QUEST_WATCH_LIST_CHANGED` and `QUEST_WATCH_UPDATE`
  register. Exist: `QuestMapQuestOptions_TrackQuest` / `_ShareQuest` / `_AbandonQuest`, `C_QuestLog.AddQuestWatch`,
  `RemoveQuestWatch`, `SetSelectedQuest`, `SetAbandonQuest`, `GetAbandonQuest`, `GetAbandonQuestItems`,
  `QuestLogPushQuest`, `StaticPopup_Show` / `_Hide` / `_Visible`. None of the acting calls was pressed yet.
- **Tracked: 25 of 36 held quests, from the game, with no press in Candle.** So something tracks quests by itself
  (the game on accept, or the other quest addon), and 25 looks like a cap. Not known which. Decision 7's "with
  nothing tracked only quests that can be taken show" will rarely apply to this character; the owner decides
  whether the rule wants a second look.
- **Tooltips** (`/candle tips status`): Item, Unit and Object post calls register. Item ids come from the
  tooltip data (2,780 of 2,780). Creature ids come from the data's GUID (20; 481 were not creatures).
  **Object tooltips give no id: 0 from the data, 0 from a GUID, 42 not readable**, so objects get no line as
  built. 3,324 tooltips seen, 0 errors, **0 lines added** (index: 36 quests, 32 items, 76 creatures, 10 objects):
  not known whether a needed item or mob was hovered; hover one and look.
- **The game's map** (`/candle map debug`, map window closed): every call and hook answered (`GetCanvas`,
  `GetCanvasScale`, `GetMapID`, `IsMaximized`, `OnMapChanged`, `OnCanvasScaleChanged`, the five hooks); the death
  events register; pin levels read from the game (GOSSIP 2024). Marks 0 because the map was not open: the open-map
  lines (canvas laid out, marks placed, zoom) are still to be read.
- **Owner the same day**: on Candle's map he cannot see allies or his body, and there is no dungeon map in a
  dungeon; he would also like his own position on a dungeon map (the game does not show it: an enhancement).
  The body is built (`Window.corpse`, 4.2b) but the debug line read "not asked yet" (he was alive when he typed
  it): type `/candle map debug` while dead. Roadmap: `notes/own-window-plan.md` 4.4.
- **Second run the same day, read from `collect.said`** (the recorder works in game):
  - **The body: seen in game.** `UnitIsDeadOrGhost` true, `C_DeathInfo.GetCorpseMapPosition(1458)` answered 63.7,
    43.9, drawn; all five death events register. The owner: "It does look like the death icon shows. it is
    different than the base games icon a bit". It now uses the game's own picture (Blizzard's UI source, classic
    branch, `DeathMapDataProvider.xml`, `CorpsePinTemplate`: `Interface\Minimap\POIIcons`, coordinates 0.875, 1.0,
    0.0, 0.125, 24 x 24; `Skin.CORPSE_POI`, `Skin.CORPSE_GAME = false` goes back). NOT compared in game yet: a
    file cannot be probed, so a wrong picture there means Forever's sheet differs.
  - **A ready quest's "?" is yellow whatever the quest's level** (owner: "lets not have the turn in question
    marks on the map green or orange even if the quest is. we can keep it yellow or grey like the quest giver
    would have over their head regardless of the level. The quest text can still show green"). Yellow = ready,
    grey = not finished, blue kept for a repeatable quest; the name keeps the level colour. `Skin.lua`, the mark's
    `Set`; it applies wherever the mark is drawn (rows and both maps).
  - Keys: still "Presses seen: 0, not confirmed" when the status was typed; not known whether L / M were pressed
    before it. The game's map was closed again for `map debug`: with M on Candle and no Shift + M he has no key
    for it, which is the missing way back noted above.
  - Tooltips: 300 seen (97 items, 10 creatures, 39 objects not readable), 0 lines added, 0 errors. Two sessions
    with no line: the status should say how many ids seen were in the index, so the next run settles it.
- **Since 2026-11-20 every `/candle` command's lines are saved** under `collect.said` (3.6): type the command,
  `/reload`, and the file has it.

### Wave B built, merged, reviewed and fixed (2026-11-20; off-game tests only, NOT seen in game)

The owner: "Yes, dispatch B". Six Opus builders in their own copies (`WowMerch/_agents/b/<name>`, `base` = the
restore point, `RULES.md` = the rules and contracts), a three-way merge (one conflict, `toc_mock.lua`), four
failures where one builder's stand-in met another's real code (fixed), three Fable reviewers on the merged tree
(34 findings: 1 high, 10 medium, the rest low; `notes/review-wave-b.md`), four Opus fix agents by file ownership.
**45 test files pass.** Three new `.toc` files (39 in all): `People.lua`, `MiniMarks.lua`, `Dungeon.lua`: **the
game must be restarted.** Each builder's note is `notes/wave-b-<name>.md`; what the owner tries is
`notes/wave-b-in-game.md`.

- **The window** (`Window.lua`, `CandleMap.lua`, `State.lua`; `notes/window.md` 0, 14, 15): wheel zoom about the
  cursor (1, 1.25, 1.6, 2, 2.5, 3.2, 4x), drag to pan (a press that moves more than 4 units is a drag, never a
  click, at 1x too), double click or the "Zoom Nx, reset" chip back to 1x, marks keep their size and are merged
  again 0.2 s after a zoom; "Full screen" / "Restore" (`candleWin.full`); "Cursor x, y · You x, y" in the status
  line; the layer host `NS.Window.mapLayer{ key, level, build, place, hide }` / `layerDirty(key)` (holder not
  scaled, no mouse, level relative to the marks' current level, `toPixel` from the top left and nil outside; `ctx`
  is ONE table filled again at every placing: a layer copies what it keeps); the "Game's map" chip; the dungeon's
  map on a fresh open and on the follow when `NS.Dungeon.here()` answers, with a "Floor" chip; `/candle view`.
  Review fixes W1 to W10: a right click up to the continent stays through later events; **every open is the whole
  map at 1x**; a press whose release never came is dropped; an old dungeon's map is dropped after leaving; the map
  declines the wheel on an empty state and behind the picker or the Marks menu; cursor coordinates only while the
  mouse focus is the map's. Not known on Forever: `EnableMouseWheel(false)` passing the wheel on,
  `IsMouseButtonDown`, `GetMouseFoci` / `GetMouseFocus`, `SetHitRectInsets`, `SetClipsChildren` on grandchildren:
  `/candle view`'s "mouse:" and "coordinates:" lines say what answered.
- **People and places** (`People.lua`, `notes/people.md`): four layers through the host: party and raid members
  (class coloured dots, names beside them: `/candle people names auto|on|off`), spirit healers while dead, flight
  masters (known ones bright and on top; a node whose side cannot be told is left out unless learned by a
  character of this side), towns and dungeon entrances. People frames take NO mouse (a frame that takes motion
  steals the quest mark's hover); hover text comes from the cursor position and yields to any tooltip not
  Candle's. Nothing is redone while nothing changed. None of `C_Map.GetPlayerMapPosition(map, "partyN")`,
  `C_DeathInfo.GetGraveyardsForMap`, `C_TaxiMap.GetTaxiNodesForMap`, `C_AreaPoiInfo.*`, `GetPOITextureCoords` /
  `C_Minimap.GetPOITextureCoords`, the atlases or the roster events is surveyed: `/candle people status`. **Data
  step wanted:** the workshop's `flight_point` table (101 nodes) is not in the shipped addon (the quest part holds
  10 flight masters); `DB.flightPoints(mapID)` is read when it exists.
- **Minimap marks** (`MiniMarks.lua`, `notes/minimarks.md`; `/candle mini on|off|status|radius|size|level|indoors`,
  also `/candle minimap marks ...`): Marks.lua's model for the character's zone inside the minimap's edge, the
  quest open in Candle held on the rim; follows a turning minimap every frame (positions only). **Estimates the
  owner must calibrate:** yards to the edge per zoom (outdoors 233 / 200 / 167 / 133 / 100 / 67, indoors 150 / 120
  / 90 / 60 / 40 / 25, from memory of the original game), which way `Minimap:GetZoom()` counts, world x as
  north-south, `IsIndoors()` choosing the table (`/candle mini indoors auto|in|out` overrides), 14 px marks.
- **Dungeons** (`Dungeon.lua`, `notes/dungeon.md`): the look-only probe `/candle dungeon`, `status`, `watch
  on|off` (saved under `collect.survey.dungeon`, which a `/candle survey` run now carries over with `keys` and
  `tips`); `NS.Dungeon.here()`, `.area()`, `.onChange(fn)`; when the client gives no position inside, a caption
  "You are in: <area>". The character's marker on a dungeon map is the window's own whenever a position answers.
  No dead reckoning. **Everything about instances waits for the owner's run of the probe in a dungeon.**
- **The way back to the game's map** (`Keys.lua`, `WorldMap.lua`, `notes/keys.md`): when Shift + key is taken,
  Ctrl, Alt, Ctrl + Shift, Alt + Shift in turn, the first free one, named in the chat line and the status; moved
  when another addon or the player takes it. `NS.WorldMap.openGame()` behind the "Game's map" chip: refused in
  combat (naming the key) and in controller mode when that can be told; else `ToggleWorldMap()`.
  **Open, the owner decides (review K2, K3):** this calls a game function to show the game's window, which goes
  past the letter of the hard rule ("on the game's frames only: read, create children of ours, hook") and of
  `Keys.lua`'s header, and may taint the map ("Interface action failed because of an addon" in a later fight):
  keep it and reword the rule, or drop the chip and keep the key. Bugs fixed: a click with an unexpected button
  name did nothing and was never given back (now told from the key held, `IsKeyDown`: not seen on Forever);
  `/candle reset` left the keys bound (`NS.onReset`); press counts were the session's only (now saved under
  `collect.survey.keys`), the likely reason the owner read "Presses seen 0" after a `/reload`.
- **Tooltips** (`Tips.lua`, `TipIndex.lua`, `notes/tips.md` 8, 9): no bug found that explains the zero lines; the
  path gives a line for every indexed item and creature of 25 real quests (`tests/lua/tips_real_mock.lua`).
  `/candle tips status` now says, per kind, how many ids seen were in the index, how many had nothing left (ready
  / done), why nothing was added, the held quests by state, the last five ids with the index's answer and five
  ids to hover on purpose. Objects are matched by the tooltip's first line, folded, against the names of the
  objects the held quests need (a same-named object nobody needs gets the line too: accepted; English names only).
- `Core.lua`: `collect.said` drops an entry when its command prints nothing; a saved line is cut at 600 characters.

### The dungeon probe in game (owner, 2026-11-20 evening; `collect.said`, `collect.survey.dungeon`)

Inside **Ruins of Lordaeron** (a 5-player instance, instance id 2999, `GetInstanceInfo`), wave B installed:
`C_Map.GetBestMapForUnit("player")` nil; so no map, no floors, no art; `C_Map.GetPlayerMapPosition` not askable;
`UnitPosition("player")` nil, nil, nil, 2999; `GetPlayerFacing()` nil; `GetUnitSpeed` answers; sub-zone text "",
minimap / zone / real zone text "Ruins of Lordaeron"; the watch logged no zone event in about 100 s. `IsIndoors()`
false there. The minimap marks drew nothing ("in an instance"), as meant.
**The client ships no dungeon maps at all**: its `UiMap` table (the workshop's `sources/dbc/UiMap.csv`, build
1.60.1.70938) has 60 rows: 1 world, 4 continents, 51 zones, 4 battleground maps (type 6), and no type 4 (dungeon)
row; `UiMapAssignment` names no instance map but the battlegrounds'. So a dungeon's map cannot come from the game,
in any dungeon, and neither can the character's position inside one. A dungeon map in Candle would have to be
pictures Candle ships itself, with no marker on them. Not decided.
Seen in the owner's screenshot: opened with M inside the instance, Candle's window showed Undercity (the last
zone) with its normal list and nothing saying the character is in a dungeon the game has no map for. To fix.

### The dungeon art probe in game (owner, 2026-11-20, 21:50; `/candle dungeon art`, `collect.said`)

**The client's own dungeon map tiles are in the install and draw in a frame of ours.** `C_UIFileAsset.GetFileID`
and `GetFileIDFromPath` both exist and gave the same positive file id for the first and last tile of **69 of 69
floors, 26 of 26 dungeons and raids** (`Dungeon.ART`: the 23 with floor names, and Zul'Farrak, Zul'Gurub and
Ruins of Ahn'Qiraj under the plain `<Folder><n>` naming). `art show deadmines` and `art show monastery 3` drew by
PATH (`Interface\WorldMap\<Folder>\<Folder><floor>_<i>`); the owner: "Maps look good". `art mini` drew the three
minimap tiles of The Deadmines by NUMBER (211409, 211410, 211411): three separate pieces of a top-down picture,
seen in his screenshot, so `SetTexture(fileDataID)` works for the minimap's own tiles too. enUS client; other
locales not checked. Not done: laying minimap pieces out into one picture (needs the layout data), and showing
any of it in the window. Research and recommendation: `notes/dungeon-maps-research.md`.

### The dungeons' own map tiles in the window (2026-11-20, late; off-game tests only, NOT seen in game; `/reload`)

The owner: "Yes, build it". One Opus builder in the main tree; 45 test files pass. Candle's window draws the 26
original dungeons and raids from the client's own world-map tiles, by path; nothing is shipped.
- Inside one, matched by instance id (`GetInstanceInfo()` 8th value; ids from the client's Map table, checked in
  `dungeon_mock.lua` against `kobold-db/sources/dbc/Map.csv`; Naxxramas is 533 and 2921): a fresh open and the
  follow after a zone event show that dungeon's map, floor 1 first, the list on the dungeon's own zone,
  "<dungeon> > back to <zone>", a "Floor 1 of 2" chip (no floor names: none are recorded), and at the map's foot
  "You are inside The Deadmines. The game gives no position here: pick the floor you are on."
- A dungeon's zone picked from anywhere (zone picker, link, `/candle zone`) shows its map in place of the empty
  state, with a quiet "Entrance: <zone> x, y" note. The floor last chosen per dungeon is kept for the session.
- All 26 are tied to a zone of Candle's (`Dungeon.ART[i].zones`, the first has the most quests: Sunken Temple
  d1477, Dire Maul m234, Blackrock Depths m242). Dungeon zones with no art: Deeprun Tram, City of Dalaran, Ruins
  of Lordaeron, Excavation Site: Wetlands, The Hall of Thanes.
- Instances without art, and clients whose file tests do not know tiles 1 and 12 of the floor (`Dungeon.artTest`),
  keep the earlier caption and behaviour.
- `CandleMap.lua`: `map:Show(art)` / `opts.art = fn(zoneKey)`; an art map goes through the same paint as a zone
  map (zoom, pan, layers, full screen unchanged). `map:Current()` is `nil, zoneKey` on it: no marks, no character
  marker, no coordinates, no people layers. `State`: `setInstance{ art = ... }`, `artNow()`, `artFloor`.
  `Dungeon.artHere()`, `artFor(zoneKey)`, `artMap(key, floor, zoneKey)`, `mapLine()`; `here()` is asked first.
  `/candle view` and `/candle dungeon status` say which map is in use and why. `notes/window.md` 16.
- Assumed: a zone event fires on entering and leaving an instance; the 8th value equals the Map table's id for
  the original dungeons (seen only for 2999); a client that knows tiles 1 and 12 knows all 12; the floor numbers
  in the file names are the order a player meets them; the zone records' entrance coordinates. Known and left:
  leaving a dungeon with a quest page open leaves the list on the dungeon's zone (a follow never closes a quest).

### The zone list's clicks, and the dungeons new in Forever (2026-11-21)

- **Seen in game: the zone list and the dungeons' maps work.** The owner picked dungeons from the zone list and
  their maps drew ("Looks like it loads great now"). Before that no click on a name did anything: `/candle view`
  with the mouse resting on a name showed the full-screen catcher (DIALOG, level 1, a child of UIParent) had the
  mouse although the list (a child of the window, HIGH strata, with its own strata DIALOG level 5, then
  FULLSCREEN_DIALOG) was shown, mouse-enabled and above it. Not explained. **Fix: a popup (the zone list, the Marks
  menu) is a CHILD of the catcher** (`Win.adoptPopup`, the window's scale carried over); a line of the list has
  its own box from the list's edges, a level of its own, either mouse button and a highlight. Do not go back to
  a popup that is a child of the window with a strata of its own. `/candle view` keeps its "zone list" lines
  (what has the mouse, each frame's strata, level and rect). A click's error is now caught, said once and saved
  (`NS.caught`, `collect.said["(errors)"]`): the owner's client shows no Lua errors.
- **New Forever instances in the zone list** (owner: "You can add those and put them under unconfirmed dungeons.
  The ones dungeon journal has are legit"; `kobold-db/seed/instances.txt`; off-game only, NOT seen in game; data
  files changed: `/reload`). Five legit dungeons under "Dungeons": Krol'dok Stronghold d16842 (14 quests), Alcaz
  Prison d16620 (15), Blackmaw Hold d16554 (11), The Drowned City d16550 (8), The Shaper's Terrace d16667 (0: the
  six quests Wowhead files under that name sit in the Un'Goro sub-zone of the same name and stay in Un'Goro).
  Fourteen under a new group **"Unconfirmed dungeons"** after Raids (nine dungeons, five raids; `group =
  "unconfirmed"` on the record, `Model.unconfirmed`; the level line says "unconfirmed" / "unconfirmed raid"):
  Manor Mistmantle, The Searing Basin (`d-2720`: no area of its own, keyed by the map), Demon Fall Canyon, Shadow
  Hold, The Burning of Andorhal, Starfall Barrow Den, Deadwind Pass, Karazhan Crypts, The Scarab Dais, The Tainted
  Scar, Storm Cliffs, The Crystal Vale, Nightmare Grove (`d-2832`), Scarlet Enclave. Names and kinds from the
  client's Map table. **48 quests moved** to the four dungeons, all by Wowhead's Forever category where QuestieDB
  names no zone (a quest QuestieDB files under any zone stays there; none moved by its text). The snapshot was
  refreshed on purpose: 19 zone records added, 48 quest homes changed, 14 chain entries, the consider counts;
  nothing else. None has map art. Workshop 18 test files, Candle 45.
- **Known and left** (the owner has not asked): Dire Maul listed four times (m234 has the quests), Blackrock
  Depths twice, Sunken Temple m220 beside The Temple of Atal'Hakkar d1477; Gnomeregan among Raids and Molten Core
  among Dungeons (kind taken from one quest's tag); the battlegrounds among Dungeons and Raids.

### Wave C built, merged, reviewed and fixed (2026-11-21; off-game tests only, NOT seen in game)

How it ran: ten Opus builders, each in its own copy under `WowMerch/_agents/c/<name>` (`base` = the restore point,
`RULES.md` = the rules and contracts: SHELL, LIST, TABLE, SEARCH, LEVEL, FILTERS, SHEET, GRAPH, SETTINGS, LANG); a
three-way merge, which two files saved with CRLF line endings broke and which was redone on LF copies; an
integration fixer where one builder's stand-in met another's real code (`tests/lua/wavec_mock.lua`: the whole addon
in `.toc` order, no stand-in of any wave C contract); four read-only reviewers on the merged tree (52 findings, 5
high: F1, V1, V2, L1, S1; `notes/review-wave-c.md`); four fix agents by file ownership; a finishing pass for the
joins they left between them (All quests' "More filters", `WorldMap.setSoon`, Query's `opts.ids`, `popupClose(frame)`).
**54 test files pass.** Seven new `.toc` files (46 in all): `Names.lua` (after `Tips.lua`), then `Filters.lua`,
`TableView.lua`, `SearchView.lua`, `LevelView.lua`, `GraphBox.lua`, `Settings.lua` at the end: **the game must be
restarted.** Each builder's note is `notes/wave-c-<name>.md`; what the owner tries is `notes/wave-c-in-game.md`.
`noauto_test.lua` and `actions_mock.lua` are byte-identical to before the wave: nothing new reaches `Game.track` /
`share` / `abandon`.

- **The shell** (`Window.lua`, `State.lua`, `WindowEntry.lua`; `notes/window.md` 17, 18): a top bar with one chip per
  view (Zone built in, then All quests, At my level; Search's chip only while a search is typed), the search box
  between two anchors, Settings (while `NS.Settings.open` exists), Full screen and a small X. `NS.Window.registerView`
  (and the callable `NS.Window.view{}`) hosts a view in the whole body (build once, layout, paint, onShow / onHide);
  `Win.openQuest(id)` shows the quest box in a column beside a view, Back returns; `Win.openZone(key, at)` centres a
  spot at 2x. Status line: "N / cap in your log", the character, the data's date. The key is a "?" popup beside
  Marks. **The open rule** (S1 to S3, `Win.openOn`): every open of a closed window starts fresh (the character's
  zone, the Zone view, nothing open, no search, the whole map at 1x) and then shows exactly what the open asked for
  (`/candle table`, `/candle find`, `/candle level`, a mark on the game's map or the minimap); `toggle(true, keep)`
  keeps nothing by itself. **The popup contract** (S5, S6, finishing pass): `NS.Window.popup(frame [, onClose [,
  kind]])` makes the frame a child of the full-screen catcher (`Win.adoptPopup`), refuses while the window is not
  shown, closes any other popup first, queues one asked for while an `onClose` runs; `onClose` runs exactly once per
  popup shown; a frame hidden by its owner is closed as a popup (its `OnHide` hooked); `popupClose(frame [, why])`
  closes only when that frame is the current popup, and every owner now passes its own frame (a late close never
  closes another's popup). A paint is skipped while the interface is hidden (S10); the character's ticker runs only
  under the Zone view (S9). Assumed, not seen: that an EditBox anchored at both ends sizes like any frame; that
  Escape in a focused box reaches its `OnEscapePressed` before `UISpecialFrames`.
- **The zone list** (SHELL): done / total at each line's right (`Counts.zone`), a filter box at its top, jump links
  Zones · Dungeons · Raids · Unconfirmed. **The box does not take the keyboard on open** (S4: only a click in it
  does), and Enter with nothing typed only gives the keyboard back. Not seen: whether the client sends no movement
  key to the box while it is not focused (it should not).
- **The list** (LIST, `Panel.lua`, `View.lua`; `notes/view.md` 12): one-line rows by default (`settings.rowSize`
  compact / normal / roomy; names and second halves cut by the game's own measure), "You can take" ordered by
  closeness of level and by area, "Well above your level", then "Low level" folded; a Goals section; the chain badge
  with a sign and "step 1 of 2"; the filter bar in the head (labels, state, level, chain) with Query judging the rows
  (`Panel.judge`, Query's `opts.ids`). **A quest in the log is never hidden by a filter** (L1): "Your log is always
  shown." under the bar while a filter is set; a filter that could not be applied says so and shows every quest
  (L2). Assumed: `GetUnboundedStringWidth` / `GetStringWidth` answer our font strings' real width; the row heights
  20 / 26 / 46 and the column widths.
- **All quests** (TABLE, `TableView.lua`, `notes/tableview.md`): every quest in one sortable table (the ten default
  columns, a column picker through the popup), judged a slice a frame while shown; a click opens the quest box
  beside it. Starts with the chips level, zone, state, labels, chain and **Side set to the character's side and
  "both"** (cleared, `settings.table.sideCleared` remembers it), every other Query filter behind **"More filters"**
  (a saved spec that sets one shows its chip). A refresh keeps the rows, their order, the scroll place and the
  selection until the new job is whole (V2); sorting is sliced (V8). Assumed: Arial Narrow's triangles U+25B2 /
  U+25BC for the sort mark (`TV.SORT_MARK`), the client's ellipsis on a cut cell, Query's 50 quests a frame.
- **Search** (SEARCH, `SearchView.lua`, `notes/searchview.md`): typing in the top bar shows the Search view: Quests,
  People, Items, Zones with counts, 8 rows and "Show all N"; a quest opens its box, a person unfolds their quests
  (a click) or opens their zone centred on them (the small gold "map" link, V6), an item lists the quests that need,
  reward or start it, a zone opens the Zone view (the quick way to a dungeon). The index is built in slices; a search
  is a job a frame (V5); item names are read without asking the client to load them (V1), a name that arrives
  refolds that one entry. People and items match on the data's English names only. Assumed: `GameTooltip:SetItemByID`
  on Forever; the cost in the game's Lua (`/candle find status` says the time).
- **At my level** (LEVEL, `LevelView.lua`, `notes/levelview.md`): zones with something for the character now, by
  continent, Other, then Dungeons and raids; chips "My level ±3" / "Everything I can take" and "Hide dungeons"
  (session only); a zone unfolds to six quests. A recount keeps what is shown until it is whole (V3). Assumed:
  continents from `C_Map` parents (Forever's new zones may fall under Other), sizes.
- **The quest page** (SHEET, `QuestSheet.lua`, `Box.lua`, `Model.lua`; `notes/actions.md` 7): chips under the
  title: Set as goal / Remove goal, Hide this quest / Show this quest again, Mark done / Not done (Candle's own
  saved data only). **"Mark done"** is offered only for the character playing, a quest not in the log, when no
  completed-quest call answered (`env.doneSrc` not "game" / "flag"), the client's answer is not still awaited (the
  login grace, L4), the quest is not done and not hidden (L6). **The game wins**: a done mark on a quest the game's
  answered list says is not done is overruled on the page, which says "You marked this done; the game says it is
  not" and offers "Clear my mark"; the list, the maps and Query follow the same rule (`Rules.state` counts a done
  mark only while the game's list has not answered). Long chains open at the step in front of the player; "Pin on map" is a chip. Assumed: that a
  client answering the completed list knows every quest's done state.
- **Blocks and the graph** (SHEET, GRAPH; `GraphBox.lua`, `notes/graphbox.md`): `QuestSheet.block(name, { order,
  title, paint })`, foldable heads, a raising block left out (its error kept once), a block that re-lays itself from
  its own paint gets one more repaint only (L7). "Needs and opens" (order 45, after Turn in): what a quest needs and
  opens as a picture, "all of" / "one of" marked; **one step each way with wider nodes** when two steps would make
  nodes narrower than 90 (the standard box), "+N more"; a click opens a quest; "Show the whole chain" dragged
  sideways from anywhere on the picture (L3), the drag position kept through quest events (L5). Assumed:
  `CreateLine` on Forever (`/candle graph status` says what answered; rects otherwise), the nested ScrollFrame's
  clipping, `GetCursorPosition` for the drag, every size.
- **The filter bar** (FILTERS, `Filters.lua`, `notes/filters.md`): `NS.Filters.create(parent, { keys, more, spec,
  env, values, onChange, onLayout })`, one chip per Query filter with its menu (ticked lists, From / to boxes and
  level presets, toggles), an x per set chip, Clear all, "More filters" with `more`. **The focus rule** (F1): while a
  box of a menu holds the keyboard only the player takes it away (a click elsewhere, Enter, Escape, the menu
  closing); no repaint, commit, `set()` or `Layout()` touches that box; typed numbers are one change 0.3 s after the
  last key; a preset clicked while typing wins (F6); the number boxes take 7 digits (F3). Assumed: the EditBox
  calls and scripts behave as retail's, `FontString:SetWidth(0)` restores the natural width, the wheel reaches a
  menu that is a child of the catcher.
- **Settings** (SETTINGS, `Settings.lua`, `notes/settings.md`): one panel through the popup (`/candle settings`):
  Keys, Tooltips, Candle's map, the game's map, Minimap, the list (row size, "soon", the level-up line), Look, Data
  (the build stamp, "Clear..."). It owns no setting: each row reads its owner's value and writes through the
  owner's setter or command. "Clear..." asks first, "Keep them" lands where "Clear..." was and clicks are ignored for
  0.4 s after asking (F2). "Soon" goes through `WorldMap.setSoon(n)`: one signal, one repaint (F10). Assumed: that
  `PLAYER_REGEN_DISABLED` / `_ENABLED` arrive promptly enough for the Keys rows' grey.
- **Names and fonts** (LANG, `Names.lua`, `Skin.lua`; `notes/names.md`): `NS.Names.quest / item / npc / object /
  zone` give the client's name when it has one now, else the data's; one fold (case, Latin accents, Cyrillic,
  colour codes) and a ranked match; item loads asked once per id, at most 30 ids a second, never for a cached miss
  or under `noLoad` (F4, F5, F9). On ruRU / koKR / zhCN / zhTW each role but digits takes the file of the game's own
  font object for that kind of text; enUS is unchanged call for call (pinned). `/candle lang`. Assumed: which locales
  our three faces lack, that those font objects exist on Forever's other clients, that `GetTitleForQuestID` answers
  in the client's language, that `C_Item.IsItemDataCachedByID` reads the cache only, the item events' payloads.

**Decided by the planning session without the owner, each one constant to change:**
- The other faction's quests are left out by default in all three views (Search, All quests, At my level), and the
  counts say how many: `SV.OTHER_SIDE`, `TV.OTHER_SIDE`, `LV.OTHER_SIDE` (false). In All quests it is a Side chip the
  player can clear.
- All quests' default chips are level, zone, state, labels, chain, side (`TV.FILTER_KEYS`); every other Query filter
  is behind "More filters" (`TV.filterMore()`).
- The graph shows one step each way with wider boxes in the quest column: two steps only while nodes are at least
  90 wide (`GraphBox.SIZE.minW`, was 50).
- The Search view keeps a chip in the top bar while there is search text (`Win.paintBar`: a `search = true` view's
  chip shows while `state.find` is not empty).
- Typing in the top bar opens the Search view instead of filtering the list in place (`search = true` on
  `SearchView`'s registration; without such a view the list filters in place as before).

### Stage D, run beside wave C (2026-11-21; off-game only, NOT seen in game)

The owner: "hold off on quests to consider for a bit"; the rest of what could run beside wave C was run.
- **Flight points in the shipped data** (built in a copy of the workshop, merged after wave C; the quest data byte
  for byte unchanged; workshop 20 test files, Candle 54): the data addon's core ships the client's 101 taxi nodes
  (`KoboldDB/DataFlight.lua`, `KoboldDB.flightPoints(map [, all])` / `flightPoint(id)`; 84 have a zone or city map,
  73 of those a side and are listed by default). `DB.flightPoints(mapID)` / `DB.flightPoint(id)` read them and
  People's flight layer draws them beside the client's and the recorded nodes (stand-in: The Barrens, Horde: 3
  nodes, all from the data). World to map by the workshop's own `Regions` (worst difference 0.005 map percent
  against the 74 positions the game gave). A node with no side flag is NOT a usable flight master: none of the 11
  placed unflagged nodes has a flight path, and the game's own list of 74 holds every flagged node but Alterac
  Valley's two and no unflagged one (Booty Bay 9 and Eastern Plaguelands 15 are old duplicates of 18 / 19 and
  67 / 68). Open: Powderfuse Port 3274 / 3275 and Tidegear Coast 3205 may be switched on later. Not seen in game:
  that the shipped positions match the flight map's markers.
- **Maps for the new dungeons from the minimap's tiles: blocked on the owner.** `WMOMinimapTexture` and
  `WMOAreaTable` were fetched (wago.tools answered) and say WHICH tiles belong to a dungeon (Ruins of Lordaeron:
  model 20736, Forever's copy of the Undercity model, 217 tiles in 196 groups; City of Dalaran 95; Blackmaw Hold
  175 and Alcaz Prison 30 by name only; The Drowned City 9; none for Krol'dok Stronghold, The Hall of Thanes and
  Excavation Site: Wetlands, which look like terrain maps) but not WHERE each goes, which floor, or the scale:
  that is in the model files. What unblocks it: TerrainWorldMap's `Data_Forever/mapdata_wmo_tiles_dungeons.lua`
  (MIT), read at build time and credited: **a new outside source, needs the owner's yes.** No position was
  invented. `kobold-db/notes/dungeon-tiles.md` has the proposed shipped shape.
- **Escort routes: research only** (`notes/escort-routes-research.md`): our data and the client's tables have none;
  cmangos classic-db (stated GPL v3; a copy is in the Shiny workshop) has routes for 33 of the 39 original escort
  quests and none of Forever's new ones; an addon cannot read the escorted NPC's position, so no progress along
  the path; the only source for the new quests is the player's own recorded trail. **Needs the owner's yes** for
  the new source and for recording.

### The owner's decisions of 2026-11-21 (evening), after wave C was copied to the game

- **The "Game's map" chip stays**: "Lets have an option to open the original game map still lets keep the button
  for now." Written into `CLAUDE.md`'s hard rules as a named exception (the one place Candle calls a game function
  to show a game window; it goes if "Interface action failed because of an addon" is ever seen after using it).
- **TerrainWorldMap's data may be used**, with a condition: "Yes for terrain world maps assuming this info is meant
  to be open source im ok with using their setup as it uses no art of their own." So its licence and whether it
  covers the data files must be READ before anything is taken (research running); read at build time, credited in
  `NOTICE.md`, every tile id checked against the client's own `WMOMinimapTexture`.
- **cmangos classic-db may be used for escort routes**: "We can use that db for escorts as well." Its README's
  sentence about copyrighted material outside the GPL v3 is to be read first (research running).
- **Wanted: a zoomable, detailed world map built from the minimap's tiles, with cave layouts appearing when zoomed
  in far enough** ("there is an addon I think called clearmap or something of the sort that does that"). Not
  planned yet; the map widget's change (any number of tiles at any place, only those on screen) is shared with the
  new dungeons' maps.
- **Research asked for**: where these projects get all their data, as a source map for the whole of Kobold DB
  ("they basically have all the data we'd need for the entire kebold db project"). Two researchers dispatched.
- "Quests to consider": on hold ("hold off on quests to consider for a bit").

### A picture of the person on the quest page: the answers read, a probe added (2026-11-21; NOT seen in game)

- **U3 stays open, and nothing was built on the quest page** (`notes/faces.md`). The survey of 2026-11-17 (17:43 local; build
  70959, read from the game's saved file) recorded for both test boxes, the giver in the character's zone
  included: the `PlayerModel` was created, `SetCreature(npcId)` raised no error, and `GetModelFileID()` answered
  nil one second later. With the first survey that is no model loaded three times of four, and nothing drawn the
  fourth. `SetUnit` and `SetDisplayInfo` exist and have never been called.
- **`/candle survey faces`** (`Survey.lua`, look-only, `/reload`): a row of test boxes for 15 seconds, filled by
  `SetUnit("player")`, `SetUnit("target")`, `SetCreature` on the target's own number and `SetCreature` on two
  givers from the data. The owner says which show a figure. Assumed: the target's GUID has the shape recorded
  for mouseover; `SetUnit` takes a unit word. `tests/lua/survey_faces_mock.lua`, 36 checks; 55 test files pass.
  (Review fixes, 2026-11-22: 79 checks; 18 guards each broken in a scratch copy, all caught; two chat lines made true.)

### The quest giver's picture on the quest page (P2-037, 2026-11-27; the probe SEEN in game 2026-11-26, the page not)

- **U3 is answered (seen in game 2026-11-26, Orgrimmar, decision P2-037-D1).** A `PlayerModel` frame of ours
  draws on Forever. `SetUnit("player")`, `SetUnit("target")`, `SetCreature(<the target's own number>)` and
  `SetCreature(<a giver from the data standing in the same zone>)` each drew a figure; `SetCreature` on a giver
  in another zone drew nothing. `GetModelFileID()` one second later (and four seconds later) answered a number
  for each box that drew (959310 for the player, 917116 for the three orcs) and nothing for the empty one.
  `SetCreature` returns nothing either way. A target's GUID has the mouseover shape (`Creature-...-<npc id>-...`).
- **Built** (`notes/faces.md` section 0): a 64 x 72 model box at the right of the quest page's head, under the
  title, for the first giver named when that giver is a person; asked for with the probe's calls in the probe's
  order, shown only when `GetModelFileID()` answers a number one second later, otherwise the page is as it was.
  No text is moved for it: it is asked for only where the head's lines leave that corner free by the game's own
  measure. One frame per page, one timer per ask, nothing running otherwise. Switch: Settings, Look (on by
  default, `settings.giverPicture`). `tests/lua/giver_picture_mock.lua`, 116 checks; scene `candle-giver`.
- **The probe `/candle survey faces` is removed** (and its test). Its saved record stays in the saved file.
- **Not seen in game:** the figure on the quest page itself; how it is framed at that size; whether a model frame
  is cut at the page's edge when scrolled (the picture is taken off while the page is scrolled past it).

### The zoomable map's probe command (P2-031 step 1, 2026-11-22; NOT seen in game)

- **`/candle terrain probe`** (`TerrainProbe.lua`, a new file last in the `.toc`: restart the game; look-only,
  throwaway). The seven probes of `notes/terrain-map-plan.md` section 6; the owner's list is
  `notes/terrain-in-game.md`. Nothing about the map itself is built.
- **Nothing here is a game fact yet.** Assumed, each to be answered by the probe: `SetTexture(number)` draws an
  outdoor ground piece; the wrap words, `"TRILINEAR"`, `SetRotation` and a crop outside 0..1 work on a minimap
  picture; `SetClipsChildren` clips a canvas up to 32,768 wide; `IsObjectLoaded` / `GetSize` /
  `C_Texture.GetFileTextureInfo` tell a missing file from a real one; `UnitPosition`'s first answer is the
  north-south one and the plan's column and row rule holds; 99999999 is no file.
- The ground pieces' numbers, each cave picture's place and a painted cave map's twelve tiles are typed
  arguments until Kobold DB's step 2 fetches OpenMap's and TerrainWorldMap's lists (nothing was downloaded).
  The numbers the file holds are rows of the client's own `WMOMinimapTexture` table (WMO 996, Fargodeep Mine).
- `tests/lua/terrain_probe_mock.lua`, 220 checks; 40 guards each broken in a scratch copy, all caught.

### The detailed map: ground, deeper zoom, caves (P2-031 steps 3 to 7, 2026-11-27; NOT seen in game)

- **Seen in game on 2026-11-26 with the probe (decisions P2-031-D5 to D11), and built on:** `SetTexture(number)`
  draws an outdoor ground piece, nine of them join seamlessly with north up, and column = floor(32 - west /
  533.33), row = floor(32 - north / 533.33) puts a world position on the right square (D5). A minimap picture
  draws plain, with `"CLAMPTOBLACKADDITIVE"` twice and `"TRILINEAR"`, turned a quarter by `SetRotation`, and at
  half size by a crop outside 0..1 with nothing around it (D6). A painted cave map's twelve tiles draw in order,
  four across and three down (D11, Skull Rock). A canvas up to 32,768 wide draws, clips at the box and keeps its
  dots (D9). 64 pictures drag at a mean 12.6 ms a frame with one frame of 59 ms (D10). A file number that does
  not exist draws as a solid green square and no call tells it from a real one (D8). A whole cave put together
  from minimap pictures only partly joined; not settled (D7). `UnitPosition` answers inside an outdoor cave.
- **Built** (`notes/terrain.md`): `Terrain.lua` (logic; a new file before `CandleMap.lua`: restart the game), the
  drawing in `CandleMap.lua`, three switches in `WorldMap.lua`, `/candle terrain` in `Window.lua`, three readers in
  `DB.lua`. Past a switch point (2x on most zones in the usual window) the ground is drawn from `KoboldDB.ground`,
  at most 64 pieces, a piece on screen keeping its texture, new ones set 12 a frame; the wheel goes on to the last
  step whose view is 150 yards wide and whose canvas is no wider than 32,768; the 39 painted cave maps are laid on
  their boxes when zoomed close; the 248 caves from minimap pictures are behind "Caves", off by default.
- **Assumed, not seen:** that pieces coming in while dragging are smooth; that the painted base never shows at a
  seam; `SetAlpha` and a draw sublevel on a turned, cropped picture; that a frame's `OnHide` runs when the window
  closes (the window calls `terrainOff` as well); that a canvas wider than 32,768 would work (it is not offered);
  that other languages have the painted cave tiles; every cave from minimap pictures.
- **The agent's own calls:** the canvas limit (The Barrens stops at 40x in the usual window, not 64x); the painted
  base kept under the ground instead of hidden; a cave shorter than 94 yards fades in as a 94-yard one; painted
  cave maps follow "Detailed terrain" with a command-only switch of their own; of painted maps that share a box
  (floors) only the first is drawn.
- Tests: `terrain_test.lua` 108 checks, `terrain_mock.lua` 100, `nomaps_mock.lua` 30, `terrain_probe_mock.lua` 234;
  24 guards each broken in a scratch copy, all caught. Picture scenes `terrain-ground`, `terrain-switch`,
  `terrain-off`, `terrain-cave`, `terrain-cave-pictures`, `terrain-menu` (pieces as plain boxes).

### The reader's markers in quest text (P2-046, 2026-11-22; NOT seen in game)

- The Kobold DB import puts the game's marker `$N` back where a recording held a player's name; five shipped quest
  texts carry it (544, 6187, 7632, 8306, 8315). `Box.readerText(text, who)` (logic) fills `$N`, `$C`, `$R`, `$B`
  and `$G a:b;` in where the quest box shows a shipped objective or description; the data, the search and the
  saved file keep the marker. With no name known nothing is invented (the marker leaves with its comma, or stays).
- Assumed: `UnitSex("player")` answers 3 for a female character (never seen here; guarded, the first form
  otherwise); `UnitClass` / `UnitRace` give the localized names first. `tests/lua/readertext_test.lua`, 79 checks.

### "Getting there" in words (P2-035, 2026-11-22; NOT seen in game)

- **Built** (`notes/travel.md`): `Travel.lua` (logic, the 48th `.toc` file, after `Marks.lua`: restart the game). A
  quest's page shows one small line under "Starts at" (under "Turn in" while the quest is in the log), and a person
  unfolded in the Search view shows the same: "Getting there: fly from Undercity, Tirisfal to The Sepulcher,
  Silverpine Forest, then walk north, about 900 yards." Words only; nothing is drawn. This is M9's flight half; the
  zone graph (boats, zeppelins, the tram) is not built.
- **Data** (Kobold DB, `KoboldDB/DataFlight.lua`): the client's 295 flight legs between nodes a flight map shows
  (`TaxiPath`; fare and length) and the world rectangle of 56 maps (`UiMapAssignment`), read through
  `DB.flightRoutes`, `DB.mapWorld`, `DB.mapLand`. Checked against EG Link's 377 recorded flights: every leg flown
  is one of the client's, all 400 fares agree.
- **Found in the owner's saved file of 2026-11-22**: a Horde character's `chars[...].taxi` held 38 nodes, 15 of
  them Alliance only. The collector counted a node as known when `isUndiscovered == false`, which U5 (above)
  already recorded as false for every node. **Changed**: known = the nodes `C_TaxiMap.GetAllTaxiNodes` gives the
  state Current or Reachable while the flight map is open, nothing else; a set read that way is marked
  `taxiBy = "state"`; an unmarked set is not used by the line and is emptied at the first such read.
- **Assumed, for the owner to check at a flight master**: that Forever fills `state` and that Current / Reachable
  are the points the character has (if it fills none, the line keeps asking for a flight map); that a flight
  goes only through points the character knows; that the straight-line lengths and compass words read right.
  `People.lua` still reads the saved set as before.

### Escort quest paths on both maps (P2-032, 2026-11-22; NOT seen in game)

- **Built** (`notes/escort.md`): an escort quest's path, the walk of the escorted person, is drawn as dots in the
  quest's colour on Candle's map (`Window.lua`) and on the game's map (`WorldMarks.lua`, one more frame of ours on
  the canvas), with a "go" badge where the walk ends. One model for both (`Marks.lua`: `routeOn`, `routeDots`,
  `model.routes`). It shows by the tracked rule, until the quest is ready to hand in, and for the quest open in
  Candle's quest box whether held or not. It sits under the "Where your quests' objectives are" switch. No new
  `.toc` file in Candle; the data addon has one (`DataEscorts.lua`): restart the game.
- **Data** (Kobold DB, `kobold-db/notes/escort-routes.md`): 39 routes from the CMaNGOS classic-db (the original
  game; GPLv3; owner's yes P3-020-D2), 31 of the 39 original escort quests and 8 escort-like quests; none of the
  14 new in Forever. Each walk is tied to its quest by the NPC that walks it and checked against QuestieDB's end
  point of the quest: every route's last point is within 25 yards of it (median 3.2, largest 20.8). World yards
  become map percent through the map rectangles P2-035 shipped (`DB.worldMap`, the reverse of `DB.mapWorld`).
- **The research's count corrected**: cmangos has a walk for 33 of the 39 original escort quests, but 2 of them
  are inside dungeons and cannot be put on a world map, so 31 are drawn.
- **Not shown, and not faked**: where the escorted person is on the path (an addon cannot read an NPC's place).
- **Assumed, for the owner to check**: that Forever's escorts walk the original game's routes (try Galen's
  Escape, 1393, Swamp of Sorrows); that the dots read on the real map art. An escort with no route shows nothing
  and its Escort label says no path is known. The trail recorder for Forever's new escorts (owner's yes,
  P2-032-D1) is not built.
- `tests/lua/escort_mock.lua`, 61 checks; scenes `escort-window`, `escort-window-zoom`, `escort-window-open`,
  `escort-world`.

### The zone list's dungeons, raids and battlegrounds (P2-040, 2026-11-22; off-game only)

The owner's list of what was wrong: Dire Maul four times, Blackrock Depths twice, Sunken Temple beside The Temple
of Atal'Hakkar, Gnomeregan among the raids, Molten Core among the dungeons, the battlegrounds among both.

- **Where each came from: the shipped data, none from Candle's code** (kobold-db `build/quests/make_data.py`).
  QuestieDB gives each floor or wing a map id of its own (Dire Maul 234 to 237, Blackrock Depths 242 and 243) and
  two area ids to the Sunken Temple (1417, 1477), and the build made a record for each. The kind was a guess from
  how most of a zone's quests are tagged (the rule of 3.4, second wave), and everything in QuestieDB's dungeon
  table counted as a dungeon, battlegrounds and the Deeprun Tram included.
- **Now**: one record per instance. Dungeon, raid or battleground is the client's own word: `Map.InstanceType` (1,
  2, 3) of the instance's map in `Map.csv`, reached from the area through `Map.AreaTableID` or
  `AreaTable.ContinentID`. No hand list: a floor or wing is folded by QuestieDB's own dungeon table (an area's
  alternative ids; an entry the client has no instance for joins the entry of the same name under the same parent
  zone). The old tag guess stays only for a dungeon-table entry the client has no area for (none today).
- **The entries after** (quests filed under each): Dungeons 28: Alcaz Prison 15, Blackfathom Deeps 14, Blackmaw
  Hold 11, Blackrock Depths 42, Blackrock Spire 39, City of Dalaran 8, Dire Maul 35, Excavation Site: Wetlands 14,
  Gnomeregan 22, Krol'dok Stronghold 14, Maraudon 12, Ragefire Chasm 6, Razorfen Downs 9, Razorfen Kraul 6, Ruins
  of Lordaeron 13, Scarlet Monastery 8, Scholomance 12, Shadowfang Keep 3, Stratholme 16, Sunken Temple 9, The
  Deadmines 6, The Drowned City 8, The Hall of Thanes 4, The Shaper's Terrace 0, The Stockade 6, Uldaman 29,
  Wailing Caverns 9, Zul'Farrak 12. Raids 7: Ahn'Qiraj 79, Blackwing Lair 2, Molten Core 7, Naxxramas 91, Onyxia's
  Lair 1, Ruins of Ahn'Qiraj 1, Zul'Gurub 86. Unconfirmed dungeons 14 (9 dungeons, 5 raids, no quests).
  Battlegrounds 3: Alterac Valley 66, Arathi Basin 38, Warsong Gulch 30. 135 zone records (140 before).
- **Quests that moved**: 9 from the second Sunken Temple record to the one that is left; 66 from the zone outside
  the door to the dungeon (Gnomeregan 21 from Dun Morogh, Uldaman 29 from Badlands, Zul'Farrak 10 from Tanaris,
  Razorfen Kraul 6 from The Barrens): QuestieDB files them under the area outside that carries the dungeon's name,
  which its own dungeon table lists as the dungeon's other id; 62 of the 66 carry the tag dungeon. Those whose
  giver stands outside are still listed there under "starts here". 5,662 quests before and after, each with one
  home; nothing else in a quest record changed but `endsIn` of one quest (2945, which now ends in its own zone).
- **The session's own calls** (change any by saying so): battlegrounds get a group of their own, "Battlegrounds",
  after Unconfirmed dungeons, with a jump link (this plan did not say; "For the owner to decide: battleground
  zones' kind" above was never answered); their quests are labelled PvP, and their doors stay on the map as
  "Battleground entrance"; the one Sunken Temple entry keeps the name "Sunken Temple" (the client's name for the
  instance map and for area 1417; its area 1477 is "The Temple of Atal'Hakkar"); the Deeprun Tram, which the
  client's Map table does not call an instance, is a plain zone under Other and its door is no longer marked as a
  dungeon entrance; in "At my level" the battlegrounds are a group of their own and "Hide dungeons" no longer
  hides them.
- **Assumed, for the owner to check in game**: that the game's quest log heads the 66 moved quests with the
  dungeon's name (it is what the area's name says; not seen in Forever); that five jump links fit on one line in
  the client's wider font (they do in the picture `shell-zonelist-battlegrounds`).
- `tests/lua/zonelist_data_test.lua` (42 checks) here, `tests/test_kdb_quests_zone_kinds.py` (197 checks) in
  kobold-db; 62 test files pass here, 37 there.

### Maps for the dungeons new in Forever (P2-030 with kobold-db P3-028, 2026-11-22; NOT seen in game)

- **What it is.** The nine dungeons new in Forever have no map picture in the client. The optional data folder
  `KoboldDB_Maps` (kobold-db `notes/dungeon-tiles.md`) carries, per dungeon, which of the client's own minimap
  pieces belong to it and where each sits: TerrainWorldMap's layout (MIT), every piece checked against the
  client's `WMOMinimapTexture` table (607 of 607). `Dungeon.lua` turns a record into an art map (`artFor`,
  `artMap`, `artHere`; key `t<instance id>`, one floor) and `CandleMap` draws each piece as a texture of ours by
  file NUMBER. Seven dungeons have pieces; Ruins of Lordaeron and Excavation Site: Wetlands have none (outdoor
  ground pieces are in no table of the client's, so none ships: decision P3-028-D2 asks the owner).
- **No game fact is assumed to draw it.** A texture of Candle's own is asked once a session
  (`Dungeon.piecesProbe`): does `SetTexture(number)` raise or answer false, is there `SetTexCoord`, is there
  `SetRotation`. What the client cannot do is said in plain words in the map's place; a piece refused while
  drawing takes the whole map down to one sentence. `.toc`: `## OptionalDeps: KoboldDB_Maps`.
- **Assumed, for the owner to check in game** (none recorded as seen): that `SetTexture(number)` shows these
  minimap pieces (seen only for three Deadmines pieces through `/candle dungeon art mini`); that `SetTexCoord`
  with eight numbers shows a picture turned by quarter turns; that north is up as laid out; that
  `SetRotation` turns the drawn rectangle, and which way (shipped in TerrainWorldMap's sense; `/candle dungeon
  turn` flips it; The Hall of Thanes and Alcaz Prison need no such turn and are the ones to look at first); that
  Forever reads `## OptionalDeps` (it reads `## Dependencies`, seen 2026-11-18); that 356 textures (Dalaran) cost
  nothing noticeable; that a missing file shows as nothing or green and does not raise.
- `tests/lua/pieces_mock.lua` (51 checks), `dungeon_mock.lua` (222), `map_mock.lua` (382); pictures
  `dungeon-pieces-picked`, `dungeon-pieces-alcaz`, `dungeon-pieces-none`. What to try: `notes/dungeon.md`, last section.

### The wave 2 review's fixes (2026-11-24; off-game only, NOT seen in game)

- The review is `docs/work/kobolds-candle/reviews/wave2-review.md` in the folder above this repo; its last section
  lists what was done with each of the 26 findings.
- **Dungeon maps from pieces (P2-030).** `/candle dungeon turn` now redraws the map (`NS.Window.redrawMap`; the
  window's "which map did I draw" key also carries the turn sense). Each piece is told its left-over turn
  (`SetRotation`) BEFORE its quarter turn (`SetTexCoord`), and a piece with no left-over turn gets no `SetRotation`
  call. `Dungeon.piecesProbe` keeps only a "yes" for the session; a "no" is kept per file number.
- **Still assumed, for the owner to check in game:** which way the left-over turn goes, and whether this client
  keeps a `SetRotation` when `SetTexCoord` follows it (if it does not, Blackmaw Hold's angled pieces sit straight
  and `/candle dungeon turn` changes nothing: `notes/dungeon.md` has the table of what to look at).
- **Flight masters on Candle's map (P2-035).** `People.lua` reads a saved set of flight points only when it is
  marked `taxiBy = "state"`, the same rule as `env.taxi`; an unmarked set (this character's or an alt's) is ignored.
- **Escort label (P2-032, P2-047).** Both "the map draws the path" sentences name the Marks menu switch.
- Tests: new `nomaps_mock.lua` (the addon really loaded without `KoboldDB_Maps`) and `battleground_mock.lua`;
  `escort_mock.lua` looks at the dots on both maps, with an older data folder and for "no arrow"; the three Python
  tests that compare with Kobold DB's list fail (not skip) when the data folder is there and the list is not; the
  cap on quests named only by their id is held at the measured H 47, A 52.
- Not changed: the grey rule of P2-045 (waits on the owner's comparison in game) and the 12 judgement calls.

### The new dungeons' ground pieces (2026-11-24, the owner's yes to P3-028-D2; off-game only, NOT seen in game)

- The owner: "Ship them, checked by you in game". The data (`KoboldDB_Maps`) now lists 146 ground pieces for seven
  of the nine new dungeons; all nine have a map (Ruins of Lordaeron 9 squares, Excavation Site: Wetlands 39).
- `CandleMap` draws a ground piece like any piece, under the rooms. A ground piece the client refuses is hidden
  and counted (`model.groundBad`), the rest stays; a room refused still means no map. `Dungeon.piecesAsk` asks the
  client about the first room, or for a ground-only map about its ground pieces until one is taken.
- **Assumed, for the owner to check in game:** the 146 file numbers are those squares' pictures (nothing off-game
  could check one); a ground picture is north-up with no turn; a file the client lacks shows green or empty.
- Tests: `pieces_mock.lua` 74 checks, `dungeon_mock.lua` 235; pictures `dungeon-ground-ruins`,
  `dungeon-ground-excavation`, `dungeon-ground-blackmaw`. What to look at: `notes/dungeon.md`, last section.
- **The boss list beside a dungeon's map (P2-050, 2026-11-27; off-game only, NOT seen in game).** The window
  shows the game's own boss names in the game's order beside the map of every dungeon and raid the data names
  bosses for (43; optional folder `KoboldDB_Maps`), with a closing line while nobody has recorded where they
  stand. `Dungeon.bossList` / `bossFit`, `Win.paintBosses`, `Win.bossRow`; `bosslist_mock.lua` 123 checks;
  pictures `dungeon-bosses-painted`, `-pieces`, `-noplaces`, `-long`. Assumed: the table's order is the order the
  bosses are met in. What to look at: `notes/dungeon.md`, last section.
- **Boss marks on the six new dungeons' maps (P2-051, 2026-11-27; off-game only, NOT seen in game).** Each boss
  with a place in the data (32, in six dungeons; `DB.dungeonBossSpots`, EG Link's players, every one
  "unconfirmed") has a hollow ring on its dungeon's map of pieces, through the layer `dungeon-bosses`. Hover text
  and lighting come from the cursor's place (no frame of ours takes the mouse). Switch "Dungeon bosses" in the
  Marks menu (`worldMap.bossMarks`, on at first). `Dungeon.bossMarks` / `bossTip` / `bossHover`,
  `Win.bossRowAt` / `bossLight`; `bossmarks_mock.lua` 95 checks; pictures `dungeon-bossmarks-hall`, `-dalaran`.
  Assumed, none seen on Forever: that the places are right (they are other players' logs); that the box of
  pieces and the world's yards line up in game as they do in the data; that `GetCursorPosition` and a frame's
  `GetLeft` / `GetTop` / `GetEffectiveScale` answer as they do for the people marks. What to look at:
  `notes/dungeon.md`, last section.
- **White blocks on City of Dalaran's map (2026-11-27; off-game only, NOT seen in game).** Seen in game by the
  owner on 2026-11-24: solid white blocks on that map. Since a missing file draws green (seen 2026-11-26), the
  white is in the game's own pictures; which pictures cannot be told off-game. Built: `/candle dungeon piece`,
  `hide`, `show` (point at a block and take it off; saved in `settings.dungeonHide`), and the empty list
  `Dungeon.PIECE_HIDE` for numbers confirmed in game. Assumed: the piece on top is the higher draw layer, then
  the later in the data. `notes/dungeon.md`, last section.
- **Boss marks on the painted maps of the 26 original dungeons and raids (P2-052, 2026-11-28; off-game only, NOT
  seen in game).** The data (`KoboldDB_Maps`) now says what ground each painted floor shows and, for 218 of 251
  bosses, a place and its floors: 165 on a certain floor (a mark there and nowhere else), 41 floor not certain (a
  fainter mark on every floor it could be on, "unsure" in the list), 12 off the pictures (Scholomance: "not on
  this map"). The hover says whether the place is players' or the original game's ("not seen in WoW Forever").
  The list says each boss's floor and a click on a line turns the map there. One setting,
  `Dungeon.SCHOLOMANCE_FOLDER`, says which Scholomance picture set is drawn. `Dungeon.floorFit` /
  `floorBossMarks` / `bossGo`, `Win.bossPick`; `bossfloors_mock.lua` 127 checks; pictures `dungeon-bossfloors-*`.
  Assumed, none seen on Forever: that the boxes fit the pictures, that the original game's places still hold, that
  a line of the list gets its click. Wailing Caverns: all eight bosses marked until the owner has looked
  (P3-046-D2). What to look at: `notes/dungeon.md`, the section of this ticket.
- **The fallback view of an original dungeon (P2-053, 2026-11-28; off-game only, NOT seen in game).** Where the
  data ships a map of minimap pieces for an original dungeon (today Blackrock Spire and Scholomance; NOT Wailing
  Caverns, which waits on P3-046-D2), the Floor button offers it after the painted floors as "Whole dungeon, from
  the minimap"; the painted floor 1 still opens first. Bosses that fall on a piece are marked there (11 and 12);
  a boss that was "not on this map" says "on the minimap view" and a click turns the map there.
  `Dungeon.fallbackFor` / `fallbackBossMarks`, `Dungeon.artMap(key, painted + 1)`; `fallback_mock.lua` 60 checks;
  pictures `dungeon-fallback-scholomance`, `-spire`. Assumed: as for the new dungeons' maps of pieces.
- **Quest marks inside a dungeon (P2-054, 2026-11-28; off-game only, NOT seen in game).** The quests of an
  original dungeon have their giver, hand-in person and objective places marked on the dungeon's map, floor by
  floor, out of the ONE marks model (`Marks.build` with `opts.dungeon`: the same layers, tracked rule, colours and
  cap as outdoors). The places are the data's (`KoboldDB_Maps`, cmangos: 386 quests, 1,011 places, 564 of them
  with a floor that is not certain), every one the original game's and said so in the hover. A thing with more
  than 8 spawn points has no mark and is named in the quest's box. In a new dungeon the only quest mark is a line
  on a boss's hover ("Wanted for: ..."). A boss mark on a quest mark is drawn as its ring alone and one hover text
  names both. `Dungeon.questPlaces` / `questLeftOut` / `questBosses`, `Marks.bossQuests`, `Box.dungeonLeftOut`,
  `Win.bossQuests`; `dungeonquests_mock.lua` 80 checks; pictures `dungeon-quests-ragefire`, `-leftout`, `-hall`.
  Assumed: that the original game's places still hold; that the tooltip's owner can be read (the joined hover).
- **Quests that are not in the game yet are hidden (P2-055, 2026-11-29; off-game only, NOT seen in game).** The
  owner's ruling P3-051-D2: hidden from the map, the zone lists and the level view; still found by search, greyed,
  with the label "not in the game yet"; one switch in the options shows them everywhere; certain and likely alike.
  The mark is the data addon's (`KoboldDB_Quests/DataPresence.lua`, kobold-db P3-053: 612 of 5,644 quests, 462
  certain, 150 likely; `DB.notInGame`). ONE rule, `Model.notInGameHidden(id, env)`: marked, the switch off, and
  not in the character's log nor handed in (the game beats the mark). Asked in `View.lua`'s zone build (the zone
  list and every quest mark on every map, the minimap and the dungeon maps come from it), `Model.zoneCount` and
  `Counts.lua`, `Now.atLevel` / `here` / `opened`, `Query.lua`'s job (the All quests table), `Model.hubs`,
  `Model.questRows`. Search (`SV.questRow`, the list's "Elsewhere" rows) finds them grey with the label; the
  quest page has the line "Not in the game yet: <reason>." (`Box.boxBlocks`). The switch is Settings, "The list",
  "Show quests that are not in the game yet", off at first, saved as `settings.showNotInGame`
  (`WorldMap.showNotInGame` / `setShowNotInGame`, carried by `env.showNotInGame`). An older data addon without
  the mark changes nothing. `notingame_mock.lua` 102 checks; pictures `sheet-notingame`, `search-notingame`,
  `settings-notingame`; `notes/not-in-game.md`. Chosen here, not by the owner: the All quests table hides them
  too, and the level-up line does not count them. Not done: the quest page's "Needs and opens" graph still names
  a marked quest like any other.
- **Boss marks test brought up to the data (2026-11-29).** kobold-db P3-052 placed the bosses of Blackmaw Hold
  (7) and Alcaz Prison (5): eight new dungeons with marks, 44 marks; only The Shaper's Terrace has none.
  `bossmarks_mock.lua` checks the eight and the one; the picture `dungeon-bosses-noplaces` shows The Shaper's
  Terrace.
- **Every Kobold DB part named in the `.toc` (M1-033, 2026-12-12; NOT seen in game).** `## OptionalDeps:
  KoboldDB_Maps, KoboldDB_Items, KoboldDB_Crafts, KoboldDB_World, KoboldDB_Text` (the Compendium reads them);
  `## Dependencies` unchanged. Nothing of Candle reads the four new parts yet; a reader asks `KoboldDB.part(name)`
  (nil when absent). `parts_mock.lua` loads every part and the whole addon; the other tests are the "absent" case.
  Installing: kobold-db's `python build/install_parts.py --go` (the owner runs it; kobold-db `notes/parts.md`).
- **The Compendium's frame (M1-035, 2026-12-13; NOT seen in game).** `Wiki.lua` (logic: the page stack, the
  registry of page kinds, the breadcrumb, the side tree), `WikiPage.lua` (a page model drawn on parchment; the link
  seam, links as rows of their own until the probe M1-032 says inline `|H` links work; the map slot seam for M1-036),
  `Compendium.lua` (its own window, not a view of Candle's: `KoboldsCompendiumWindow` in `UISpecialFrames`). Ways in:
  "Compendium" beside the candle button on the game's map (`WM.wikiButton`), in Candle's bar, `/candle wiki`. Built
  before the owner ran the probe (orchestrator's override). `notes/wiki.md` says how a page kind is added.
- **Search over every creature, item, quest and zone (M1-038, 2026-12-13; NOT seen in game).** `SearchView.lua`
  only: after the quests' walk the index reads every NPC of the Quests part, every item of the Items part (else the
  quest items) and every zone, name first, a slice a frame (38,126 names; 3.6 MB off-game). A keystroke is a sliced
  scan (8,000 names a step, 4 ms cap) narrowed from the last scan when the text only grew, then a top-200 per group
  by a bounded heap; 3 letters still needed. Groups Quests, Creatures and people, Items, Zones. A click calls
  `NS.Wiki.open(kind, id)` when that kind of page is registered, else does what it did. Not-in-game quests still
  found (owner's question M1-038-D1). A ready-made list (M1-042) drops in through `SV.adopt`.
  `searchwide_mock.lua`; picture `search-wide`; `notes/searchview.md` "M1-038".
- **The wiki probe, seen in game 2026-12-13 (M1-032; the owner's saved file; `notes/wiki-probe.md` "Seen in game
  2026-12-13" has each answer and its evidence).** Seen: `C_AddOns.LoadAddOn` loads a folder marked LoadOnDemand
  (4 ms); `OnHyperlinkEnter` fires on `|H` links in a font string (a click was not tried); `WorldMapFrame` is not
  protected, its parent is UIParent, 1004 x 689, 39 data providers, and has `SetMapID`, `NavigateToParentMap`,
  `NavigateToCursor`, `AddCanvasClickHandler`, `AddOverlayFrame`, `AcquirePin`, `AddDataProvider`; the templates
  `MapCanvasFrameTemplate`, `WorldMapFrameTemplate` and `WorldMapFloorNavigationFrameTemplate` exist; a frame made
  from `MapCanvasFrameTemplate` has no ScrollContainer, `SetMapID` and `AddDataProvider` raise on it and it raised an
  error every frame while shown (a blank map; the owner had to `/reload`); `C_Map.GetMapGroupID(280)` and
  `GetMapInfo(280)` answer nothing (Maraudon's later-version floor ids are not maps on Forever); `SetDisplayInfo` and
  `SetCreature` on a `PlayerModel` draw a model for a creature of the client's table; `GameTooltip:SetSpellByID`
  works; one plain pass over 41,500 names takes 3 ms and the whole drop index 1.1 s and 197 MB: the game's Lua is
  about as fast as LuaJIT off-game, memory is the cost. NOT answered: link clicks, clicks / zoom on a second canvas,
  `WorldMapFrameTemplate` as a second map (the guarded trial `/candle wiki probe map2`, M1-036).
- **The Compendium's map, built off-game 2026-12-13 (M1-036; `notes/wiki.md` "The map"; NOT seen in game).** The
  orchestrator's design call, after the probe: the Compendium's map is the game's own map window with ours attached
  (a second map canvas of ours errs on Forever). `WikiMap.lua` (new in the `.toc`, a game restart): a strip above the
  window (title, crumbs, Compendium, Search), a parchment panel below it or beside it by the measured room (a zone's
  quests, flight points, dungeons, places; a dungeon's bosses with floors), a border one strata under the window, boss
  marks on a dungeon's canvas; all children of ours, following the map through WorldMap.lua's
  `hooksecurefunc(WorldMapFrame, "OnMapChanged")` (not `AddDataProvider`, which writes into the game's table). The
  Compendium's Map button and an info box's thumbnail open the game's map through the click-only `openGame`.
  `WikiMap.NAVIGATE = false`: turning the game's map to a place (`SetMapID`) waits for the owner's yes. **The owner,
  2026-12-13, in game: "assume Candle's version will go away for a remade one in the new style"**: Candle's own map
  window is on its way out (its quest list, table, search and level views stay until M1-044 / M1-050 give them a
  home); `CandleMap.lua` stays as the engine of the info box's thumbnail. Seen in his screenshot the same day: the
  Compendium draws above the game's map and Candle's window, and the "Compendium" button shows beside the candle
  button. The probe's canvas now dies at its first error (`WikiProbe.kill`); `/candle wiki probe map2` is a new
  one-off trial of `WorldMapFrameTemplate`. Candle's map "a click does not change maps": off-game a click through the
  canvas's own scripts enters the zone under it (window_mock), so the cause is not found; `/candle view` now keeps
  the last clicks ("map clicks:"); not pursued further, per the owner's word above.
- **The owner's ruling M1-036-D1, 2026-12-13: yes.** "Show on map" may turn the game's map to the place
  (`WorldMapFrame:SetMapID`), from a click only, never in combat (`WikiMap.NAVIGATE = true`; tests/lua/noauto_test.lua
  rule 9). If "Interface action failed because of an addon" is ever seen after it, NAVIGATE goes back to false.
  Whether this goes into the hard rules is the owner's to say: CLAUDE.md's Hard rules are not changed.
- **The Compendium's map after its review (M1-036, 2026-12-13; off-game only, NOT seen in game).** The wiki probe is
  REMOVED (`WikiProbe.lua`, its `.toc` line: 57 files; `/candle wiki probe`; its test; `probe/KoboldsCandle_ProbeLoD`;
  its saved answers `collect.wikiProbe`, 23 KB of the owner's 3.8 MB file, set to nil at load): its "map move" moved
  the game's own map window. The panel is placed by the room measured at each paint (screen, UI scale, the window's
  edges, the game's action bar frames read only): below, else beside (right with the quest log side panel closed,
  else left), else a one-line strip with More, else More in the top strip; it never lies over an action bar and takes
  no mouse but its links. ASSUMED, not seen: the Blizzard names of the bar frames on Forever (`WikiMap.BARS`), and that
  `QuestMapFrame:IsVisible()` says the side panel is open. Boss links open the boss's CREATURE page: the boss data
  carries encounter numbers only, so the creature is found by exact name (the dungeon's spawns break a tie; none or a
  tie: plain text). A dungeon's floor shows the whole dungeon's list, numbered in the game's order, the shown floor's
  bosses first; the marks carry the same numbers and are the shown floor's.
- **The creature and item pages (M1-039, 2026-12-12; NOT seen in game).** `WikiCreature.lua` and `WikiItem.lua` (new
  in the `.toc` after `Compendium.lua`, logic only; a game restart): the builders turning WikiData's facts into the
  page model, laid out as the prototype's creature and item pages (every block drawn, empty or not: "gathering...",
  "none known" or "no data yet"), and the two section pages "NPCs and monsters" and "Items and gear" (every name with
  its level and zone or kind, read in slices). Search results and every creature or item link open them. Data fills
  in slices (`Wiki.wait`, WikiPage's pump in the page frame's OnUpdate, repaint keeps scroll, sort and "show all";
  leaving cancels). Info box: the creature's figure (a PlayerModel of ours, gone when the game draws none) above the
  first zone's map; the item's own game tooltip on a dark card ("Retrieving item information" until the item
  arrives). Hidden (`WikiData.hidden` / `KoboldDB.hidden`): "Not known to be in WoW Forever." alone. Waiting on
  M1-041's Compendium part: abilities, the measured numbers, the original game's armour/resistances/respawn, kind,
  near, seen in Forever. `wikipages_test.lua` (12 creatures, 12 items against the prototype's data); pictures
  `compendium-creature-page|vendor|loading|empty`, `compendium-item-page|empty`; `notes/wiki-pages.md` (the template
  for the later section pages).
- **The Compendium part read by Candle (M1-053, 2026-12-13; NOT seen in game).** `KoboldDB_Compendium` is the sixth
  name under `## OptionalDeps` (the workshop's `seed/parts.json` carries it in Candle's download). `WikiData.hidden`
  passes through to `KoboldDB.hidden` (false without the part); search leaves out the part's closed and junk ids and,
  with the part, keeps the temporary junk rule for quests only. `WikiData` adds the part's facts as new fields
  (creature: name for the 3,137 the Quests part lacks, type, friendly side after the fix, nearest place, levels,
  health, melee, mana, XP, spells, fights, the original game's armour etc. "~"; item: armour, DPS, durability), takes
  the gathering kind from the part's spell table (the guess stays as the fallback; it was wrong for 2 of 739 pairs)
  and reads the ready-made reverse lists instead of scanning (7 times faster for two pages; same memory; the built
  lists it replaces kept 16.5 MB). Assumed, not seen: the part loads in the game in about 40 ms and costs 7.4 MB.
  `notes/wikidata.md` "2026-12-13: the Compendium part", `notes/searchview.md`.
- **A quest page's chain is the quest's line (M1-056, 2026-12-13; NOT seen in game).** The chain on Candle's quest
  page (`Box.chainBlocks`) and the Compendium's (`WQ.chain`, which reads it) is `Chains.line`: back along the
  prerequisite (the one whose `next` names the quest, else the first of preAll then preAny), forward along `next`,
  as the approved prototype draws it. It was the whole connected group (4.5 `Chains.of`), which joined every quest
  that touches another: Scarlet Diversions (5096) was step 4 of 26 (three lead-ins, the key line, the cauldron line,
  Alas, Andorhal); now step 1 of 8. Lead-ins (breadcrumbs of the first step and of the open quest) are a block of
  their own, never steps; a lead-in's own page shows the line it leads to with no step number. What the open quest
  opens or needs off its line is "Also opens / Also needs, another chain" (Candle's page; the Compendium's says
  "Handing this in also opens"). A step whose next quest needs one of several is that set. A hand-given name naming a
  dungeon or raid not known in Forever (`Model.placeHidden`, so only with the Compendium part) gives way to the first
  quest's name: "Naxxramas attunement" (9122) is titled "The Dread Citadel - Naxxramas". A line whose every quest is
  hidden as not in the game is none. Groups (`Chains.of`, `Chains.steps`, `Chains.list`) are unchanged: the All
  quests Chain column, the chains list and "Part of" still count the group (a later ticket if the owner wants them
  the same). Sample of 510 quests (Horde): 183 groups, 87 with a step not linked to the one before; after, 300 lines,
  3 with a gap (the other faction's quest left out between two steps). Against the prototype's 677 chains: 590 equal,
  43 differ by the lead-in rule, 44 by the faction filter, 0 otherwise. `tests/lua/chainline_test.lua`,
  `notes/goals.md` "Lines".
  **Fix round (2026-12-13, after review; NOT seen in game).** The "590 equal, 0 otherwise" above was measured on
  a sample and is replaced by the whole set: of 3,973 quests with a chain in the prototype, 3,065 are equal; the 908
  others differ for a known reason: 270 every quest of the chain not in the game (no chain shown), 185 the lead-in
  rule, 182 the symmetric walk, 123 walking on to the one quest opened, 97 the prerequisite for this side, 50 walking
  on from a breadcrumb, 1 the prerequisite picked; 0 otherwise. Fixed: (1) one number everywhere: the labels
  ("Chain 1 of 8", was "Chain 2 of 12"), the detail row, the list badge and its tip, the All quests Chain column and
  `/candle chain` read `Chains.pos` (a cache by quest id, capped at 8,000 in four buckets, dropped with the data);
  the page and the Compendium read `Chains.shown`. Groups stay for the Chain filter, the chains list, GraphBox and
  goals. (2) A title never names a place not known to be in Forever: hidden places from the Compendium part, else
  from the data (a dungeon or raid 90% or more of whose quests are marked not in the game: exactly the six closed
  raids today); a hand-given name naming one gives way to the first in-game quest's name, and to "Chain of N
  quests" when that names one too: 9122 is "Chain of 4 quests" with and without the part. (3) The walk is symmetric
  (a step's next is followed only if its previous is that step): over all quests no step has two numbers. (4)
  `line.key` is the lowest id of step 1 and the last step; the chains board lists no line twice. (5) The other
  faction's steps are shown greyed and numbered (34 pages). Pictures: `sheet-chain-line`, `sheet-chain-labels`,
  `list-chain-scarlet`, `table-chain-scarlet`. `tests/lua/chainline_test.lua` (260 checks).
  **Second fix round (2026-12-13, after the second review; NOT seen in game).** (1) `Chains.pos` no longer keys on
  the env version: a quest-log change refilled it (0.6 s, 17 MB). It keys on side, race, class and the not-in-game
  switch; an answer whose line holds a quest marked not in the game is checked against the log per answer. Line
  shapes are kept per line, `prevOf` / `nextRaw` / place names per quest or name, the unnamed name is worked out when
  read. JIT off, 3,600 Horde quests in steps of 50: cold 464 ms / 96.6 MB allocated (worst step 127 ms) -> 52 ms /
  12.9 MB (worst step 6 ms); a quest turned in 353 ms / 66.3 MB -> 1 ms / 0.2 MB. (2) One title rule,
  `Chains.title`, for lines and groups: the Chain filter ("Chain group: ...", it means the group, no step count),
  the chains list, `/candle copy` and `Chains.find` no longer show "Naxxramas attunement". (3) 1794 and 7670 have
  their chains again: a step's same-named variants linked by `next` only are one "one of" set with it. (4) `/candle
  chain` prints the page's line (`Box.chainBlocks`), equal to the page on 504 sampled quests. (5) Fork starts (a quest
  opening two ways, no `next`: 20) stay as the approved prototype draws them: no line of their own, step 1 on each
  way's page (54 on Horde, none the prototype gives a chain). (6) The closed-place rule below. `chainline_test` 298.
  **ASSUMPTION (not the owner's word, not seen in game): without the Compendium part, a dungeon or raid is taken as
  closed when 9 in 10 or more of its quests are marked not in the game and it has 5 quests or more
  (`Chains.CLOSED_SHARE`, `Chains.CLOSED_MIN`); Onyxia's Lair, Hyjal Summit and The Barrow Deeps are never closed
  (the owner's ruling, seen in game 2026-12-12; `Chains.OPEN_PLACES`), with or without the part.** On today's data
  it closes Naxxramas, Ahn'Qiraj, Zul'Gurub and Molten Core; Blackwing Lair (2 quests) and Ruins of Ahn'Qiraj (1)
  are too few to judge. It is used only to retitle a chain.
- **The one window (2026-12-13 night to 2026-12-14, off-game only: NONE of it seen in game).** After the owner saw
  the installed build on 2026-12-13 ("We are very far from what the mock up showed"; "I still have 2 different
  maps") he ruled "lets go back to our own window". Built behind `/candle hub on` (default OFF; off is the window
  as before): one window of ours with one map of ours, laid out as the mock-up picture
  `docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png`. The plan is
  `docs/work/kobolds-compendium/research/own-window/build-plan.md` (Revision 2), the contract `notes/hub.md`, each
  part's note `notes/hub-*.md`, each part's independent review `review-S*.md` beside the plan. Wave 0 (S00, S22,
  S23), wave 1 (S01a, S01b, S02 to S10), the join (S11) and wave 2 (S12 to S15, S24 to S27) are built, reviewed
  and fixed: the top bar (crumbs with place lists, search with suggestions as you type), our map with Marks /
  Zoom / Full screen, the shelf of tabs under it (a Bosses tab first in a dungeon), "Your quests" cards, a quest
  or a monster beside the map, a picked row's places as dots on our map (the new home of the Herbs and Ore dots),
  wiki pages in the same window; the game's own map plain with one "Compendium" button. **S27 (M1-085): Candle
  never sets the game's own map pin; the waypoint fallback in `Pins.lua` is removed; a failed placement is said
  once a session.** What is ASSUMED and waits for the owner's one install: everything in
  `docs/work/kobolds-compendium/in-game-checks.md`; above all that the keyboard is never held (the window takes
  keys only while the game's own map is behind it, never in a fight, `Win.TAKE_KEYS`), that the game's "are you
  sure" box shows above the window, that dots draw under the quest marks, and how the owner's wider font sets the
  texts. The cause of "clicking the map did nothing" (seen 2026-12-12) is still NOT established
  (`notes/hub-mapclick.md`: three clicks, then `/candle view clicks`). Not built yet: S16 to S18 (wait on the
  owner's answers), the flip (S19) and the deletions (S20, S21).
- **SEEN IN GAME 2026-12-14 (the owner's first look at the one window, Undercity, hub on; installed that morning).**
  The window opens in the new layout and draws: the game's own map art, marks, legend, coordinates, the tabs with
  counts, the table, Your quests. **The owner's verdict: he likes the colours, the look and the condensed one-line
  quest rows; the map is too small ("it takes up more space with a smaller map", with spare room at its sides);
  buttons lying on the map are "an issue" (take room from the margins); the rows under the map and the cards are
  too tall and their text too big ("I'd like to see a lot more at a time"); finished and unfinished quests should
  be clearer in the condensed rows.** Also seen on his screenshot: only five rows under the map, the sixth cut by
  the window's bottom edge; the "map pieces are not known yet" note squeezed under the legend. This overrules the
  mock-up's spacing (not its layout or colours). Nothing else of `in-game-checks.md` is tried yet.

## 8. Defaults taken where the owner did not say (change any by saying so)

1. "Prerequisites shown in the quest window" was read as **Candle's own details pane**. Nothing is added to
   Blizzard's quest giver window or quest log.
2. Quests only the other faction can take are in the data but listed only with the "My faction" switch off.
3. A takeable quest 5 or more levels above you is orange with a "hard" label, so that red always means "cannot".
4. One public repo holds the addon and its build scripts (GPLv3). No private workshop.
5. Kobold's UI kit is copied into Candle and that copy becomes GPLv3.
6. No lines are added to NPC or item tooltips.
7. The level-up line is the only alert.
8. A quest new in Forever shows "requirements not known" only when its level needed or its giver is missing.
   One that has both and no recorded prerequisite is judged normally, with `~` on its requirements.
9. The map is fog-free from a table of the game's own map pieces (2.6, M5), not from shipped pictures. Where
   that table has a gap, the map shows what characters have recorded.
10. Seasonal quests are not judged by whether their event is running; they carry a label that says so.
11. Corrections QuestieDB applies per race or class (rather than per faction) are not applied at first; the
    build reports how many there are.
