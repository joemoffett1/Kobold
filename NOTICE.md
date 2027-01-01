<!-- The credits of Kobold's Candle, then those of Kobold DB. Script and folder paths named below belong to the workshop the data is built in, which is not in this repository. -->

# Notice

Kobold's Candle is free software under the GNU General Public License, version 3 (see `LICENSE`), with one
exception: the font file named under "The small text's face" below is not ours to license. It is
not made or endorsed by the Questie team, Wowhead or Blizzard Entertainment. It does not use the Questie name
or logo as its own.

## Quest data: QuestieDB and Questie

The quest, NPC, object and item data Kobold's Candle reads is a snapshot of **QuestieDB**'s WoW Forever data.
Since 2026-11-17 it is shipped in the Kobold DB data addon (`KoboldDB`, `KoboldDB_Quests`) and converted by the
scripts of the Kobold DB workshop (`kobold-db`, GPLv3), which carries these same credits.

| Project | Repository | Commit used | What is used |
|---|---|---|---|
| QuestieDB | <https://github.com/Questie/QuestieDB> | `05524aea41ad5189ea65738efa94297ecd2dbf87` (2026-12-19) | `data/Forever/*`, the Forever correction layers in `src/corrections/Forever/`, the enums in `src/corrections/enum/`, `src/meta/*`, `support/Forever/` (zone maps, dungeons, quest XP). The workshop's `build/quests/dump_questiedb.lua` loads them through QuestieDB's own offline emulator (`emulator/`). |
| Questie | <https://github.com/Questie/Questie> | `ffbc7a3c9a109b0bbeb3e2bc14043762744ad9a9` (2026-12-20) | `Database/Corrections/QuestieQuestBlacklist.lua` (quests left out), `Localization/lookups/lookupZones.lua` and `lookupQuestCategories.lua` (English zone and category names). |

The two source commits for the quest data are in the workshop's `sources/VERSIONS.json` and in the data itself
(`DB.meta`). The workshop's `build/quests/setup_sources.py` fetches them.

Candle's `KoboldsCandle/Rules.lua` follows QuestieDB's field comments in `src/meta/questMeta.lua` at
`4dbb82440a27856f8dccf57094a5d792cdc7cc9b` and Questie's availability checks in `Database/QuestieDB.lua`
(`QuestieDB.IsDoable`, `IsPreQuestGroupFulfilled`, `IsPreQuestSingleFulfilled`) at
`da56b36c54ca4777c1d4747bdb9c009b37560307`. On 2026-11-17 we checked the rules again against QuestieDB
`e1652ce62113c152da682baf2d6fb85f1396bcfb` and Questie `d0fe9218e9eb161d430841824a0fd1a20d44c371`
(see `notes/rules-check.md`).

Licence note, from both projects' `LICENSE.md`: they historically had no licence; the Questie team is fine
with others copying the code and data under the GPLv3 terms, but cannot promise that every historic contributor
agrees, and the permission does **not** extend to the Questie name and logo. Contributions made after
21.10.2026 are GPLv3. Kobold's Candle is published under the GPLv3 accordingly, and credits both projects here.

The workshop's `build/quests/origins.py` and its seed files reuse a small Lua table parser written for an earlier snapshot of the same
QuestieDB data (`seed/scripts/build_forever_csv.py`, `seed/`), itself derived from the GPLv3 projects above; the
seed's own licence copies are in `seed/licenses/`.

## Reward facts: Wowhead

The workshop checks quest rewards, XP, reputation and quest types against Wowhead's
WoW Forever quest pages (<https://www.wowhead.com/forever/quests>), read off-game by
the workshop's `build/quests/fetch_wowhead_quests.py`. Only facts are kept (its `wowhead/quests.json`); no description, dialogue or user
text is saved. Only individually approved exceptions may ship on Wowhead evidence alone. The workshop lists
these limits in `seed/last_resort.json`.

## Escort routes: CMaNGOS classic-db

The path Candle draws for an escort quest is the walk of the escorted person as the **CMaNGOS classic-db**
(<https://github.com/cmangos/classic-db>, GPLv3, commit `13e933726f386399d9820138fbd1123e7cda86c8`) holds it for
the original game: positions only, no name and no text. The Kobold DB workshop ties each walk to its quest and
ships it in the data addon (`KoboldDB_Quests/DataEscorts.lua`); its `NOTICE.md` carries the same credit with the
licence as read. The routes have not been compared with WoW Forever.

## Map pieces: the game client's own tables

The map reveal table (`KoboldDB/DataMaps.lua`, in the data addon) is built from the WoW Forever client's map tables
(`WorldMapOverlay`, `WorldMapOverlayTile`, `UiMapArt`, `UiMapXMapArt`), read from the installed game client by the
Kobold DB workshop (build 1.60.1.71542 since 2026-12-20; until 2026-12-12 as published by <https://wago.tools>). The
build in use is in the data itself (`revealMeta`). No map pictures are shipped: the addon draws the game's own
textures.

## Dungeon map layouts: TerrainWorldMap

For the dungeons new in WoW Forever the game has no map picture. Candle puts their maps together from the
minimap's own pieces in the player's client. Where each piece sits is from the layout data of **TerrainWorldMap**
(<https://github.com/Dramacydal/TerrainWorldMap>, MIT licence, Copyright (c) 2026 Dramacydal, commit
`f4634d1cd579ef102feb4d7fd7cb67ace719bb99`; TerrainWorldMap started life as Yatlas, by Boo Diddly). Which piece
files exist is the game client's own table (`WMOMinimapTexture`, read from the installed game client). The Kobold
DB workshop reads the layout at build time only, checks every piece against the client's table and ships the
result in the optional data folder `KoboldDB_Maps`; its `NOTICE.md` carries the same credit with the licence as
read. None of TerrainWorldMap's code or pictures is used, and no map picture is shipped.

## The detailed map and caves: OpenMap

Zoomed in, Candle's map draws the game's own minimap pictures of the ground, and close to a cave the cave's own
pictures or the map the game painted of it. All of those pictures are in the player's own game; none is shipped.
Which picture is which ground square, where each cave picture sits (its centre, size, turn and crop) and which
twelve tiles make a painted cave map are from the data tables of **OpenMap**
(<https://github.com/openmap-world/openmap>, MIT licence, Copyright (c) 2026 OpenMap contributors, commit
`cb40f458f81d3bf12d868185f23fa854596e1b80`, the tag v0.8.19.2: `OpenMap/Data/Forever/Minimap.lua`,
`CaveMinimap.lua`, `Caves.lua`). Its licence covers its code, data tables and tools and not its own textures:
none of OpenMap's pictures or code is used, and an entry that points at one of its own pictures is left out.
A ground square ships only where TerrainWorldMap's list (above) names the same file; every cave picture is
checked against the game client's own table (`WMOMinimapTexture`, read from the installed game client). The
Kobold DB workshop reads the tables at build time and ships the result in the optional data folder
`KoboldDB_Maps`; its `NOTICE.md` carries the same credit with the licence as read. The way a cave picture is
drawn (two wrap words, a smooth filter, a turn, a crop outside the picture) and the limit of 64 ground pieces at
a time follow what OpenMap does; no code was copied.

## Encounter guides and boss notes

The guides are original writing. Observed casts and encounter details summarize data from **Efficient Games**
(<https://efficient.games>), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), from
[EG Link output](https://github.com/JIVESCORP/eg-link-output-wowf/tree/b0d2b4e) aggregated by Kobold DB. Spell
names come from Blizzard Entertainment's client data. Unverified guidance on Miner Johnson and Onyxia draws on
**CMaNGOS classic-db** (GPLv3, the commit named under "Escort routes"). No scripts or dialogue are reproduced.

Creature display numbers and creature types for encounter portraits are also **data from Efficient Games**
(<https://efficient.games>), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Candle takes the first listed appearance in the newest available
[EG Link creature record](https://github.com/JIVESCORP/eg-link-output-wowf/tree/b0d2b4e/data/wowf)
for each linked boss, helper or dungeon creature. The local game client supplied the appearance of Restless Soul
(build 71542). The game renders the portraits and supplies the fallback icons.

## Boss places in the new dungeons: Efficient Games (EG Link)

The boss marks on the maps of nine dungeons new in WoW Forever say where other players met each boss. Those
places are **data from Efficient Games** (<https://efficient.games>), licensed under CC BY 4.0
(<https://creativecommons.org/licenses/by/4.0/>), from the output of its EG Link addon
(<https://github.com/JIVESCORP/eg-link-output-wowf>, commit `b0d2b4e293834cf6113b69d29aa71dfd959bb6da`): where
its players' combat logs say a boss fight began. The Kobold DB workshop merged them across client builds and
thinned them to one point per boss, and ships the result in the optional data folder `KoboldDB_Maps`; its
`NOTICE.md` carries the same credit and the licence text. Candle changes nothing of it: it draws each point on
its own map and says in the mark's hover that the place is not confirmed, with the credit. The boss names and
their order are the game client's own table.

## Boss places in the original dungeons and raids: CMaNGOS classic-db, Efficient Games, the game's floor table

The boss marks on the painted maps of the 26 original dungeons and raids come from three sources, all through
the optional data folder `KoboldDB_Maps` of the Kobold DB workshop, whose `NOTICE.md` carries each credit with
the licence as read:

- **Where a boss stands.** For a boss EG Link's players have fought: **data from Efficient Games**
  (<https://efficient.games>, CC BY 4.0, the EG Link output named above), where a fight began; the mark's hover
  says other players met the boss there and that we have not confirmed it. For every other boss: the
  **CMaNGOS classic-db** (<https://github.com/cmangos/classic-db>, GPLv3, the commit named under "Escort routes"),
  the original game's database of 2006: one spot per boss, positions only, no name; the mark's hover says it is
  from the original game and has not been seen in WoW Forever.
- **Which piece of the world each painted floor shows** (so that a position can be put on a picture): the game's
  own table `UiMapAssignment` of a later version of the game (© Blizzard Entertainment), as exported by
  <https://wago.tools> and taken from **Questie's repository** (<https://github.com/Questie/Questie>, commit
  `d0fe9218e9eb161d430841824a0fd1a20d44c371` originally). The current data commit above contains identical
  `UiMapAssignment` and `UiMap` floor files. Their fit to WoW Forever's pictures still needs checking in game.
- **Which floor a boss is on, for 50 bosses** whose place the pictures of several floors hold: the floor number,
  and nothing else, from the addon **DungeonJournal by Exehn** (version 2.1.0; it states no licence; used by the
  owner's decision of 2026-11-28). The mark's hover says "Floor from the dungeon journal addon, not seen by us."

Candle changes nothing of these: it draws each place on the floor's picture and says in the hover what it rests
on. The boss names and their order are the game client's own table.

## Quest places inside the original dungeons: CMaNGOS classic-db

The quest marks on the maps of the 26 original dungeons and raids (where a quest's giver, its hand-in person and
the creatures and objects it wants stand inside the dungeon) are positions from the **CMaNGOS classic-db**
(<https://github.com/cmangos/classic-db>, GPLv3, the commit named under "Escort routes"): the original game's
database of 2006. Positions only; no name and no text of it is taken. The Kobold DB workshop ships them in the
optional data folder `KoboldDB_Maps` (its `NOTICE.md` carries the same credit); which quest names which creature
or object is Candle's own quest data. Every such mark's hover says the place is from the original game's data
and has not been seen in WoW Forever. In the dungeons new in WoW Forever no such place exists: there a boss that
a quest asks for names the quest, and which creature is which boss fight comes from **Efficient Games' EG Link**
(credited above).

## User interface kit

`KoboldsCandle/CandleUI.lua` is the widget kit of Kobold's Shiny (`LedgerUI.lua`), the owner's own earlier
addon, copied and renamed. The copy is GPLv3 inside Kobold's Candle; Kobold's Shiny is not affected.

## The small text's face: Expressway (licence NOT settled)

`KoboldsCandle/Fonts/Expressway.ttf` is the typeface **Expressway** (the file names itself "Expressway Rg Bold",
version 2.100), drawn by **Ray Larabie** and published by **Typodermic Fonts** (<https://typodermicfonts.com>).
Kobold's Candle sets its small text in it since 2026-12-16. The file is a byte-for-byte copy of the one the
Details addon carries (`Details/fonts/Expressway.TTF`); nothing in it was changed.

**Kobold's Candle holds no licence to ship this file.** Stated plainly:

- The file's own copyright line reads: "(c) 2005 Typodermic. Do not distribute."
- Typodermic's free desktop licence, as read on the maker's own licence page on 2026-12-16, does not cover putting
  the font inside software, an app or a game, and does not cover sharing the font file. An addon folder that
  carries the file does both.
- The font is **not** under the GPLv3 that covers the rest of Kobold's Candle. The GPL gives nobody a right to
  copy, change or pass on this file; only its maker can.
- Other addons carry the same file. That is not a licence.

The owner of Kobold's Candle decided on 2026-12-16 to ship the face, having been told the above. **Before the
addon is next published, one of two things has to happen:** a licence from Typodermic that covers embedding the
font in the addon and handing the file on with it, with its terms written here; or the file is replaced by an
open twin with the same letter widths (EUI Highway, made by the authors of the EllesmereUI addon and released by
them under the SIL Open Font License 1.1), with its licence text shipped beside it and its credit here. Until
then the file must not go into the public repository.

## The dungeon pointer's method

The companion addon `KoboldsCandleZF` (the "you are here" on the dungeon maps) reads where the game draws its
tracking arrow for far flight points. Two ideas in it were learned from reading the dungeon journal addon by
Exehn (Forever Dungeon Journal, no licence stated) on the owner's computer: that an arrow parked on the bottom
edge of the screen tells the angle of a landmark behind the camera, and that the height the character stands at
can be remembered between fits. No code, number, position, text or picture of that addon is in ours: the
arithmetic is written here, the bottom edge is measured on the player's own screen, and the landmarks are the
client's own flight point table (`TaxiNodes`). Whether this use stands is the owner's ruling on P2-059-D1.

## Game API

The client calls Kobold's Candle uses were checked against Blizzard's own interface source for WoW Forever
(<https://github.com/Gethe/wow-ui-source>, branch `forever`). World of Warcraft is a trademark of Blizzard
Entertainment.


# Notice

<!-- Generated by build/ledger.py from seed/sources.json. Do not edit this file: change the seed file and
     run the build. The build fails when a source has no credit line. -->

Kobold DB (the workshop in this repository and the data addon it builds, `KoboldDB` and its parts such as
`KoboldDB_Quests`) is free software under the GNU General Public License, version 3 (see `LICENSE`). It is
not made or endorsed by the Questie team, Wowhead, wago.tools or Blizzard Entertainment. It does not use
the Questie name or logo as its own.

We credit everything we use from anyone: data, text, a file layout, a method, code or a tool, whether or
not its licence asks for it.

## Where the data comes from

### Wowhead Forever recipe item sources

Missing recipe item sources come from Wowhead's cached Forever profession lists (https://www.wowhead.com).

- Where: https://www.wowhead.com/forever/skills/professions
- Licence: No licence. Counted last-resort facts approved in P3-027-D1.
- Version used: Kobold's Shiny cached wowhead/*.json, d1a57c461bd5ece3eeed6795c2983bb531fdbdc6. Selected IDs and kinds in seed/shiny_places.json.
- What we take: Only missing recipe item source kinds and IDs. No names, text, prices, rates or positions.
- Kind of source: `last` (`wowhead-places` in the workshop's database)

### Recipe requirements observed in World of Warcraft Forever

Trainer requirements checked by the owner in World of Warcraft Forever, by Blizzard Entertainment.

- Where: seed/shiny_learning.json
- Licence: Our own observations under GPLv3. The game is Blizzard Entertainment's.
- Version used: Kobold's Shiny notes/game-facts.md, in-game trainer checks recorded before the move.
- What we take: The owner's four trainer skill checks. Archived trainer-window records in the same file are credited to the Kobold collector.
- Kind of source: `game` (`shiny-owner` in the workshop's database)

### Wowhead Forever profession lists

Missing trainer skill requirements and fees, and that a trainer teaches a recipe where nothing else says so, come from Wowhead's cached Forever profession lists (https://www.wowhead.com).

- Where: https://www.wowhead.com/forever/skills/professions
- Licence: No licence. Only counted last-resort facts approved by the owner in P3-027-D1.
- Version used: Kobold's Shiny cached wowhead/*.json, d1a57c461bd5ece3eeed6795c2983bb531fdbdc6. Selected numbers in seed/shiny_learning.json.
- What we take: Only missing trainer learn skills and fees, and (P3-082) that a trainer teaches a recipe where its cached fee is the only evidence of it. Never NPCs, colour thresholds, text, item requirements or indicators of new recipes.
- Kind of source: `last` (`wowhead-recipes` in the workshop's database)

### Artisan crate rewards observed in World of Warcraft Forever

Artisan crate rewards observed by the owner in World of Warcraft Forever, by Blizzard Entertainment.

- Where: notes/parts.md (Merchant's Favor)
- Licence: Our own readings under GPLv3. The game is Blizzard Entertainment's.
- Version used: Horde hand-ins in the Barrens on 2026-11-15, recorded in Kobold's Shiny.
- What we take: The owner saw 20 Favor and 10 silver for a white sealed Artisan crate and 40 Favor and 20 silver for a green one. Empty and sealed crates are matched by tier and quality.
- Kind of source: `game` (`artisan-handin` in the workshop's database)

### World of Warcraft Forever combat log measurements

Measured by Kobold DB from local combat logs of World of Warcraft Forever, by Blizzard Entertainment.

- Where: seed/boss_positions.json and collected/proc-count.json (optional workshop input)
- Licence: Our own readings under GPLv3. World of Warcraft is Blizzard Entertainment's.
- Version used: Item proc imports must match the workshop client build. Boss positions use the first eligible advanced reading per fight in the owner's Forever logs (format 22, project 18).
- What we take: Boss positions in KoboldDB_Maps/DataDungeonBosses.lua from our own advanced combat logs. Item proc rates measured from anonymous counts of the wearer's activations and eligible triggers in complete encounters. Only resolved rates with at least 200 activations can replace simulator estimates. No raw log enters the workshop.
- Kind of source: `game` (`combat-log` in the workshop's database)

### The game, read by the Kobold addons

Read in World of Warcraft: Forever by the Kobold addons' own collectors; the game and its text are Blizzard Entertainment's.

- Where: collected/ (this repository)
- Licence: our own readings (GPLv3 with the rest of this repository); the game itself is Blizzard's
- Version used: the saved files imported by build/quests/import_collected.py (Kobold's Candle) and build/saved_shiny.py (Kobold's Shiny); last copied out of the game folder 2026-11-22
- What we take: Quest names, levels, objective text, rewards, XP and type tags, giver and turn-in sightings, sub-zone names at places, flight nodes and explored maps, as the Kobold addons' collectors read them in game. Since 2026-11-22 also whole quests: the real-looking quests that Kobold's Candle's second sweep found and nobody lists ship with the name, level, objective text, rewards and XP the game gave (reports/sweep-quests.md). From Kobold's Shiny's saved file: the vendor value the game gives for an item, item lines, the recipes of a profession window (item made, number made, grey skill, skill-ups, the colour seen at a skill), trainer and vendor windows, disenchant casts and the Legacy talents. Since 2026-11-24 (Kobold's Candle's ticket P2-047) also the trail of an escort quest: the walking player's own map positions while the quest ran, shipped as that quest's route only where the original game's data has none (none recorded yet). Nothing about the character is copied in: no name, realm, level, known recipes or talent ranks; a reader's name inside a quest text is put back as the game's marker $N. Since 2026-11-29 (ticket P3-024) also what the shared collector, KoboldDB_Collect, records (build/saved_collect.py -> collected/collect/): the text of the quest windows (description, objectives, progress, completion), NPC greetings, gossip pages and options, books and plaques, and what NPCs say and emote; of these the text part ships progress and completion text, NPC dialogue and books (build/text.py). The reader's name, class and race are markers ($N, $C, $R); a line that could name another player is held back.
- Kind of source: `game` (`kobold-collector` in the workshop's database)

### The game, read by a friend's Kobold collector

Read in World of Warcraft: Forever by friends who use the Kobold addons and chose to send what their collector recorded. No names are kept: a contributor is a number.

- Where: collected/collect/ (this repository)
- Licence: readings a friend chose to send (opt-in: the collector's export is off until they turn it on); GPLv3 with the rest of this repository; the game itself is Blizzard's
- Version used: the exports imported by build/saved_collect.py --friend; none yet (2026-11-29)
- What we take: What a friend's shared collector recorded and they chose to export (ticket P3-033): vendor and trainer windows, loot counts, NPC sightings, crafts, quest and NPC text. Each value is labelled with an anonymous contributor label (f1, f2 ...): no character name, no realm, no chat. A friend's reading is the game's own, read by somebody else.
- Kind of source: `game` (`kobold-contributor` in the workshop's database)

### The owner's game client cache files

Read from the World of Warcraft: Forever client's own cache files on the owner's computer; the game and its text are Blizzard Entertainment's.

- Where: collected/cache/ (this repository), copied from the game folder's Cache/ by build/cache_copy.py
- Licence: the owner's own client's files; the game and its text are Blizzard Entertainment's, no licence asked or given
- Version used: build 1.60.1.71542, copied 2026-12-20 (collected/cache/build-71542/20261220-233524 UTC, from the game folder after the owner's session, primary quest and hotfix copy; ticket P3-090). The same build's 20261220-230940 copy (the game's files of 2026-12-19, from an insurance copy taken with the game closed) also contributes creature and presence evidence. For absent IDs only, collected/cache/build-71427/20261215-162854 (2026-12-15) and then collected/cache/build-71346/20261212-221717 (2026-12-12) supply prior confirmations, quest texts, otherwise missing objective counts and creature types or families, each credited to the copy it came from; the newest copy of every older build confirms quest series steps. Older copies 71139 (2026-11-26) and 71037 (2026-11-22) remain for tests and historical presence evidence.
- What we take: The server's answers the client kept, read by build/cache_read.py. What ships since 2026-11-26 (ticket P3-038, build/quests/cache_facts.py): from the quest records, a quest's required level, type tag, reward (items, choices, money) and reputation, the zone a new dungeon's quest is filed under and the steps of a quest series, each only where the value shipped from Wowhead alone before; money and reputation tiers are turned into figures with the client's own tables of the same build. P3-060 also takes current required levels and type tags over other sources, except direct game readings and impossible levels, and added explicit missing faction losses; since 2026-12-21 (the owner's answer to P3-091-D2) a quest's reputation is the record's own list wherever the record states it, over every source but a game reading (each side's view keeps its own side's factions), so the share the side's other cities get is not listed. No XP comes from the cache. P3-065 retains 71346 confirmations only for missing quests with unchanged values (including identical reputation tiers); P3-090 puts the 71427 copy in front of it on 71542. Since 2026-11-29 (ticket P3-024) the description ships in the text part, KoboldDB_Text, as the record holds it (the markers $N, $C, $R, $G unfilled). Kept in the workshop only: the quest records' other texts (objectives summary, event line); unused creature fields and game object records; everything else, compared with what we know (build/cache_check.py, reports/cache-vs-known.md, reports/cache-71139-vs-shipped.md). Since ticket M1-052 (2026-12-13) also, in table quest_objective: what each quest's objectives ask for and how many, as the record states it; counts ship in KoboldDB_Compendium. Since the third review of ticket M1-041 (2026-12-13) the creature records' type (Beast, Humanoid...) and family (Wolf, Cat, Boar...) ship in KoboldDB_Compendium where our collector's sighting and the client's Creature table have none.
- Kind of source: `cache` (`client-cache` in the workshop's database)

### The game client's own tables

Game data from the World of Warcraft: Forever client, © Blizzard Entertainment, as read from the installed game client (before build 71346 as published by wago.tools).

- Where: the installed game client (read-only, build/client/game_tables.py); before 2026-12-12 https://wago.tools/db2/<table>/csv?build=<build>
- Licence: Blizzard's game data, used as facts; read from the installed game client (until 2026-12-12 as wago.tools published it: "All rights reserved", no terms page found)
- Version used: build 1.60.1.71542 since 2026-12-20 (ticket P3-090), 140 tables read from the installed client plus combatratings.txt, every table's layout, columns and kinds the same as on 71427. The 106 held tables retain 1,920 rows from 71427 (including older 71346 and 71139 rows) where parts are encrypted; three CurvePoint rows are gone. Hotfixes from collected/cache/build-71542/20261220-233524/ADB/enUS/DBCache.bin only. Previously build 1.60.1.71427 since 2026-12-15, 140 tables read from the installed client plus combatratings.txt. The 106 held tables retained 1,899 rows from 71346 (including older 71139 rows) where parts are encrypted. Hotfixes from collected/cache/build-71427/20261215-162854/ADB/enUS/DBCache.bin only. Previously build 1.60.1.71346 since 2026-12-12: every held table read from the installed game, read-only (build/client/game_tables.py --into-dbc; the rows the game's file holds only in encrypted parts kept from build 71139, sources/dbc/VERSION.json kept_from_older), hotfix rows from the owner's own client cache (Cache/ADB/enUS/DBCache.bin) of the same build. Before that: build 1.60.1.71139, fetched 2026-11-26 (SpellPower, SpellDuration, SpellRange, SpellAuraOptions, SpellProcsPerMinute, SpellClassOptions and SpellEquippedItems of the same build fetched 2026-12-11, ticket P4-005; RandPropPoints of the same build fetched 2026-12-11, ticket P4-006, when wago.tools had neither ItemRandomProperties nor ItemRandomSuffix for it, and the client has no file for either; ItemBonus, ItemNameDescription, ItemXBonusTree and ItemBonusTreeNode of the same build fetched 2026-12-11, ticket P4-006, second pass); hotfix rows from the owner's own client cache (Cache/ADB/enUS/DBCache.bin) of the same build, copied 2026-11-26; since 2026-12-11 (ticket P3-058, owner's yes M1-021-D3) also tables read straight from the installed game, read-only (build/client/game_tables.py): 34 tables of build 1.60.1.71309 and ArmorLocation of build 1.60.1.71346 (the game had been patched again), in sources/dbc-game-<build>/, their columns named with WoWDBDefs (source wowdbdefs); the hotfix cache, of build 71139, is not laid over them (a hotfix row is laid over only the build it was sent for)
- What we take: The client's tables (items, spells, recipes, maps, areas, factions, flight points and the rest of the tables in out/kobold.sqlite), the map reveal table (KoboldDB/DataMaps.lua) and, in KoboldDB/DataFlight.lua, the flight points, the flight routes between them with fare and length (TaxiPath, TaxiPathNode) and the world rectangle each map shows (UiMapAssignment). The boss fights of every dungeon and raid, their names and the game's own order (DungeonEncounter), in KoboldDB_Maps/DataDungeonBosses.lua. P3-066 inspects Blizzard's minimap pixels and Scholomance model 3293 in place to reject placeholders and assign rooms to the measured pages. No map pictures are shipped: an addon draws the game's own textures. Since 2026-12-11 (ticket P4-005, for Kobold's Club) also the spell numbers in the tables spell_detail, spell_effect and spell_cost: each spell's effects and amounts, spell power and attack power shares, tick periods, triggered spells, costs, durations, schools, ranges, levels, stacks, proc chances and the gear a spell needs (SpellEffect, SpellMisc, SpellLevels, SpellPower, SpellDuration, SpellRange, SpellAuraOptions, SpellProcsPerMinute, SpellClassOptions, SpellEquippedItems). Since 2026-12-11 (ticket P4-006, for Kobold's Club) also the stat budget per item level, quality and slot group, table rand_prop_points (RandPropPoints): with an item's own allocations it gives the amount of each stat. And the random suffixes ("of the Monkey"), which in this client are item bonuses: tables item_bonus, item_name_description, item_bonus_tree_node and item_x_bonus_tree (ItemBonus, ItemNameDescription, ItemBonusTreeNode, ItemXBonusTree) and, worked out from them, item_suffix: which suffixes each item can roll and what each gives. The corrections and extra rows the game server sent the owner's client afterwards (hotfix rows) are laid over the tables (build/client/hotfix.py). Since 2026-12-11 (ticket P3-058) also, from tables read from the installed game: the armour, weapon damage, DPS and stat amounts an item's tooltip shows, worked out (table item_tooltip, from ItemArmorQuality, ItemArmorTotal, ItemArmorShield, ArmorLocation and the ItemDamage tables with ItemSparse); spell ranks, descriptions and buff texts (spell_text, Spell); spell radii (spell_radius, SpellRadius); the battlegrounds and their level brackets (battleground, pvp_bracket: BattlemasterList, PvpDifficulty); titles (title, CharTitles); and the unique-equipped limits (item_limit, ItemLimitCategory). Since 2026-12-11 (ticket P4-022, for Kobold's Club) also: which spell each item set gives at how many pieces (table item_set_bonus, ItemSetSpell); the curves item bonus rows name, among them the "Restored" gear's item level by player level (item_bonus_curve, Curve and CurvePoint); the item effect a bonus list gives, such as "of Eluding"'s dodge (item_bonus_effect, ItemBonus and ItemEffect); every area spell effect joined to its two radii (spell_effect_radius, SpellEffect and SpellRadius); which race and class pairs exist (class_base.in_client, CharBaseInfo of build 71427, read from the installed game); and attack power per strength and agility and ranged attack power per agility per class (class_stat_rule, ChrClasses.AttackPowerPerStrength, AttackPowerPerAgility, RangedAttackPowerPerAgility). Since the P4-022 review also the game table gametables/combatratings.txt (file id 1391669, build 71427), copied read-only out of the installed game by build/client/combat_numbers.py --copy-game-tables: what one point of each combat rating is worth (table rating_worth). Since ticket M1-041 (2026-12-13) shipped in KoboldDB_Compendium: talents with names and ranks and the talent trees (TalentTab, SkillLineXTraitTree), playable races and classes, racial traits (SkillLine, SkillLineAbility), factions with their shown flag, battlegrounds and their level brackets, titles, item limits, spell radius, class skills and instance lockouts (marked where nobody saw them in Forever), creature type and family, and per item its armour and weapon DPS. M1-151 also ships supported class ability names, literal ranks, levels, icons, timings and race masks from the spell tables and SkillLineAbility. Class lessons and teaching items filter the list, with evidence recorded per spell in the ledger.
- Kind of source: `client` (`client` in the workshop's database)

### Kobold DB's own rules and lists

Worked out by the Kobold DB build; estimates and guesses are marked.

- Where: build/ and seed/ (this repository)
- Licence: GPLv3
- Version used: this repository
- What we take: Values worked out by this build from stated data (which quests a quest opens, new in Forever, where a quest ends, named chains, the owner's list of new instances, a quest no source files anywhere filed under the map its giver stands on, and since 2026-11-29 (ticket P3-053) the mark "not in the game yet" per quest, in two levels: certain where the game server never described the quest to our sweeps, the game's quest cache or any EG Link player's game, likely where it belongs to closed content, by the owner's ruling that no raid is open (P3-051-D3) and seed/closed_content.json) and, marked as such, its true guesses (a quest's side taken from who gives it). Since ticket M1-041 (2026-12-13) shipped in KoboldDB_Compendium: the left-out and junk lists (build/compendium_rules.py), nearest named places, gathering nodes, world-drop level bands, and the reverse lists (what drops from, who sells, which quests name, which recipes make or use a thing) made from the other parts' lines. Since the reviews of ticket M1-041 (2026-12-13) also two small hand lists that ship in KoboldDB_Compendium: each playable race's capital city (seed/race_capital.json, from the game's race descriptions and the original game's lore) and the creatures of three group or plural boss fights (seed/boss_npc.json). Since ticket P3-095 (2026-12-21) also a hand list that ships in KoboldDB_Crafts: the base Merchant's Favor of the six supply crates below Artisan (seed/crate_favor.json), every figure the crate's recorded silver at the 50 copper a point the owner saw on the Artisan crates.
- Kind of source: `own` (`kobold` in the workshop's database)

### QuestieDB (original-game data)

Quest, NPC, object and item data from QuestieDB (https://github.com/Questie/QuestieDB), GPLv3.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, with the Questie team's caveat that not every historic contributor can be vouched for (LICENSE.md)
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: data/Forever/* and the legacy corrections: quests, NPCs, objects, items, spawn points, zones and dungeons, loaded through QuestieDB's own offline emulator. Also stands for the QuestieDB tables not yet split value by value (NPCs, objects, quest items, spawn points, zone records, faction names).
- Kind of source: `open-old` (`questiedb` in the workshop's database)

### QuestieDB (its Forever layer)

WoW Forever quest data from QuestieDB's Forever layer (https://github.com/Questie/QuestieDB), GPLv3; QuestieDB derived it from Wowhead.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, same caveat
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: src/corrections/Forever/generated/foreverBase*.lua: the values QuestieDB added for WoW Forever. QuestieDB built this layer from Wowhead's pages; it is used as open data by the owner's ruling of 2026-11-21.
- Kind of source: `open` (`questiedb-forever` in the workshop's database)

### QuestieDB (player traces)

Values recorded by QuestieDB's players on WoW Forever (https://github.com/Questie/QuestieDB), GPLv3.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, same caveat
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: src/corrections/Forever/traces/* and support/Forever/QuestXP/xpDB-traces.lua: values QuestieDB gathered from its players' recorded play on Forever.
- Kind of source: `open` (`questiedb-trace` in the workshop's database)

### QuestieDB (hand corrections)

Corrections written by QuestieDB's maintainers (https://github.com/Questie/QuestieDB), GPLv3.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, same caveat
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: src/corrections/Forever/forever*Fixes.lua: the corrections QuestieDB's maintainers wrote by hand, drop chances among them.
- Kind of source: `open` (`questiedb-fix` in the workshop's database)

### QuestieDB (observed drop chances)

Drop chances from QuestieDB's drop tables (https://github.com/Questie/QuestieDB), GPLv3; QuestieDB took these figures from Wowhead's loot statistics.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, same caveat
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: support/Forever drop tables, the `wowhead` figures: drop chances that are Wowhead's loot statistics, by way of QuestieDB (open by licence; owner's ruling of 2026-11-21).
- Kind of source: `open` (`questiedb-drops-observed` in the workshop's database)

### QuestieDB (reconstructed drop chances)

Original-game drop chances from QuestieDB's drop tables (https://github.com/Questie/QuestieDB), GPLv3, reconstructed there from the CMaNGOS classic database.

- Where: https://github.com/Questie/QuestieDB
- Licence: GPLv3, same caveat
- Version used: 05524aea41ad5189ea65738efa94297ecd2dbf87 (2026-12-19); 736bca3f9b8bfc67db6f7c05274d73d005e1ba44 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: support/Forever drop tables, the `cmangos` figures: original-game drop chances QuestieDB reconstructed from the CMaNGOS classic database.
- Kind of source: `open-old` (`questiedb-drops-server` in the workshop's database)

### Questie

Quest blacklist and zone and category names from Questie (https://github.com/Questie/Questie), GPLv3. Kobold DB does not use the Questie name or logo as its own.

- Where: https://github.com/Questie/Questie
- Licence: GPLv3, with the Questie team's caveat; the permission does not extend to the Questie name and logo
- Version used: ffbc7a3c9a109b0bbeb3e2bc14043762744ad9a9 (2026-12-20); 625611b1052d54c728ba408a5c12b1d86c18e8d3 (2026-12-11) before, moved by ticket P3-091 on the owner's yes of 2026-12-20
- What we take: Database/Corrections/QuestieQuestBlacklist.lua (quests left out), Localization/lookups/lookupZones.lua and lookupQuestCategories.lua (English zone and category names).
- Kind of source: `open` (`questie` in the workshop's database)

### The game's own map tables of a later game version, as Questie's repository holds them

What ground each painted dungeon floor covers: the game's own data (the table UiMapAssignment of a later version of the game, © Blizzard Entertainment), as exported by wago.tools and taken from Questie's repository (https://github.com/Questie/Questie).

- Where: https://github.com/Questie/Questie/tree/ffbc7a3c9a109b0bbeb3e2bc14043762744ad9a9/ExternalScripts(DONOTINCLUDEINRELEASE)/DBC%20-%20WoW.tools
- Licence: Blizzard's game data, used as facts. The two files are tables of the game client (the Wrath of the Lich King version of World of Warcraft Classic), exported as CSV by wago.tools (the folder is named "DBC - WoW.tools", the site's earlier name) and kept in Questie's repository, which is GPLv3 for Questie's own work. Neither Questie nor wago.tools claims the game's data as its own.
- Version used: ffbc7a3c9a109b0bbeb3e2bc14043762744ad9a9 (2026-12-20), the commit pinned for Questie (the two files are byte for byte the ones first fetched at d0fe9218e9eb161d430841824a0fd1a20d44c371 on 2026-11-27, on the owner's yes, decision P2-048-D1; the checkout moved to b65e134446b46a989fe377eba6375dd3da620dfc on 2026-11-30 with his yes to fetching Questie's newest data, to 625611b1052d54c728ba408a5c12b1d86c18e8d3 on 2026-12-11, ticket P3-060, on his word that he had updated his own copy, and to this commit on 2026-12-20, ticket P3-091, on his yes of that day ("yes, re-read the game and fetch all of them"); the two files are the same git blobs at all four commits), these two files only: ExternalScripts(DONOTINCLUDEINRELEASE)/DBC - WoW.tools/uimapassignment_wotlk.csv (168,166 bytes, sha256 8d708a8cc1b96c3963a7b95c62f403188f32e71007b661c00ca225b45312f2a4) and uimap_wotlk.csv (11,315 bytes, sha256 5757e03b543235002a52285738988d3d69bc84e40d7ce919bd9042a278013950)
- What we take: What ships (KoboldDB_Maps/DataDungeonFloors.lua, ticket P3-045): for the painted map of each floor of the 26 original dungeons and raids, the box of ground it shows (north and west of its corner, width and height, in the world's yards), read from the table UiMapAssignment; the table UiMap is read for each map page's name only, to tell which set of pictures a page belongs to, and no name ships. The table is from a later game version than WoW Forever, so a box ships only for a floor whose twelve picture files WoW Forever's own client holds; which picture is which floor follows the table's numbering and has not been seen in game. Not taken: anything else in that folder or in the two files (the outdoor maps, the later versions' dungeons). No picture is shipped.
- Kind of source: `open-old` (`questie-game-tables` in the workshop's database)

### Wowhead

Some quest facts (rewards, required levels, type tags, reputation) come from Wowhead (https://www.wowhead.com) where no other source has them yet.

- Where: https://www.wowhead.com/forever/quests
- Licence: no licence; its terms do not allow collecting by script. Used as a last resort only, by the owner's ruling of 2026-11-21, on the counted list in seed/last_resort.json; everything else from it is for checking only
- Version used: fetched 2026-11-15 (wowhead/quests.json); the quest pages of the second sweep's quests fetched 2026-11-22
- What we take: Facts from its WoW Forever quest pages where no other source has the value: reward items and choices, required level, type tag, reputation amounts, the zone of new-dungeon quests, XP, starters and enders, series. Since 2026-11-22 (the owner's yes, P3-018-D1) also the giver and the turn-in of the quests the game's second sweep found and nobody lists; nothing else is taken from Wowhead for those quests. No description, dialogue or user text is saved.
- Kind of source: `last` (`wowhead` in the workshop's database)

### DungeonJournal, an addon by Exehn (the dungeon journal addon the owner has installed)

Which painted floor 50 dungeon bosses are on comes from the addon DungeonJournal by Exehn, where our own data could not tell the floors apart: the floor number only, marked in the data as from that addon and not seen by us. The addon states no licence; this one fact per boss is used by the owner's decision of 2026-11-28, and nothing else of the addon is used.

- Where: the owner's own game folder: Interface/AddOns/ForeverDungeonJournal (where it is published was not read)
- Licence: No licence. Read from the installed files on 2026-11-24 (research P2-049) and again on 2026-11-28: the addon's folder has no licence file of its own (the only one, Libs/LibDeflate/LICENSE.txt, belongs to a bundled library by another author), and its README.txt, its .toc and its code say nothing about reuse. So every right stays with its author, and it is NOT an open source. The owner ruled on 2026-11-27 (decision P2-049-D1) "Check only: nothing of theirs ships", and on 2026-11-28 (decision P3-046-D1) made one exception, accepting that it bends the first ruling: "Take the floor number, and only that, from the dungeon journal addon"
- Version used: DungeonJournal 2.1.0 (its .toc: Title DungeonJournal, Author Exehn, Version 2.1.0), as installed on the owner's computer; read in place on 2026-11-28 by build/journal_floors.py; no file of it is copied into this repository
- What we take: One fact per boss, and nothing else: which of the game's own painted floors the addon shows a boss on, for the bosses of the original dungeons whose place of ours (EG Link's or cmangos') the boxes of several painted floors hold, so that our own data cannot say which floor it is: 50 bosses in 9 dungeons on 2026-11-28 (seed/boss_floors_journal.json, written by build/journal_floors.py; in KoboldDB_Maps/DataDungeonBosses.lua such a floor carries the flag j, "from the dungeon journal addon, not seen by us"). A floor is taken only where the addon's floor is one of the floors our own place fits; the owner's own sightings (seed/boss_floors_seen.json) beat it. NOT taken, and never shipped: its positions, its texts, its pictures, its spellings. Its marks are also read on the owner's computer as a check of our own positions (build/journal_check.py): that list stays in out/ and no value of it enters the database or an addon.
- Kind of source: `last` (`dungeon-journal` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Maps/THIRD-PARTY-LICENCES.txt`):

```text
DungeonJournal, an addon for World of Warcraft by Exehn (version 2.1.0). No licence is stated for it.

What this folder holds of it: for 50 bosses of the original dungeons, WHICH PAINTED FLOOR the boss is on (DataDungeonBosses.lua, the places flagged j). Kobold DB's own data could not tell the floors apart there, because the pictures of several floors cover the same ground. Each such floor is marked as from the dungeon journal addon and not seen by us.
Nothing else of the addon is here: no position, no text, no picture.
Kobold DB's owner decided on 2026-11-28 to use this one fact per boss, with this credit. If you are the addon's author and want it removed, say so and it will be.
```

### Wowhead (item tooltips, by way of Kobold's Shiny)

Vendor values from Wowhead's item tooltips (https://www.wowhead.com), shipped by Kobold's Shiny until the game has read them, are counted here and not shipped from this database.

- Where: https://www.wowhead.com/forever (item tooltips); here: seed/shiny_wowhead_sell.json
- Licence: no licence; its terms do not allow collecting by script. For checking and counting only in this database
- Version used: as Kobold's Shiny shipped them on 2026-11-22 (its forever_sell_fix.json, forever_gear_sell.json and forever_misc_sell.json; taken by build/saved_shiny.py --shipped)
- What we take: Nothing that ships from this database. The vendor values Kobold's Shiny ships from Wowhead's item tooltips are kept so the build can count how many of them the game or the client's tables have not replaced yet (seed/last_resort.json, the shiny lines).
- Kind of source: `qa` (`wowhead-items` in the workshop's database)

### wowsims/forever (the WoW Forever simulator)

Item and enchantment proc rates from wowsims/forever (https://github.com/wowsims/forever), Copyright (c) 2022 wowsims team, MIT.

- Where: https://github.com/wowsims/forever
- Licence: MIT, Copyright (c) 2022 wowsims team. Read from LICENSE in the pinned checkout; read again on 2026-12-21 at the tag v1.0.110: LICENSE and README.md are the same files as at 9774cb9 (same git blobs).
- Version used: d500f7ebbf2848242ab567c536bcdccb9748d1ee (2026-12-20, the tag v1.0.110), sources/open/wowsims-forever; fetched again on 2026-12-21 (ticket P3-093) with the owner's yes of 2026-12-20 ("yes, re-read the game and fetch all of them"); 9774cb96397cddfccfc6b421bbf4c022c0110050 (2026-12-11) before
- What we take: Item and enchantment proc rates and hidden cooldowns in KoboldDB_Items (M1-099). Read as data from tools/database/overrides/weapon_procs.go, enchant_procs.go and spell_overrides.go, with the evidence tag for each value. The client wins. The combat spell slot chance rule follows tools/database/dbc/enchant.go. For our own combat log measurements (M1-101), the 50 ms grouping and base-speed weighting follow EV-0136. Trigger bits and damage classes follow sim/core/dbcenums/proc_flags.go and tools/database/dbc/spell.go. No simulator code runs.
- Kind of source: `open` (`wowsims-forever` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Items/THIRD-PARTY-LICENCES.txt`):

```text
MIT License

Copyright (c) 2022 wowsims team

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### CMaNGOS classic-db (the original game)

The routes of escort quests (the walk of the person the quest follows), where the bosses of the original dungeons and raids stood in the original game (flagged as not seen in WoW Forever), where the people and objects of those dungeons' quests stood inside them (flagged the same way), and original-game facts kept for checking (vendors, trainers, drops, quest facts, positions inside dungeons), which random suffixes an item could roll in the original game (kept for checking, not seen in WoW Forever), and creatures' armour, resistances and respawn times, objects' locks and starting places (shown in the Compendium, marked as not seen in WoW Forever), from the CMaNGOS classic-db (https://github.com/cmangos/classic-db), GPLv3.

- Where: https://github.com/cmangos/classic-db
- Licence: GPLv3 for the database; the game's own content is excepted. Read from the raw files on 2026-11-22. README.md: "Classic-DB is released under the GPL v3. The file (LICENSE.md) must be a part of any redistributable packages made from this software." and "Classic-DB contains copyrighted materials that are not part of the GPL v3. Informations about copyrighted materials are located in the file (COPYRIGHT.md)." COPYRIGHT.md: "World of Warcraft content and materials are trademarks and copyrights of Blizzard or its licensors. All rights reserved." LICENSE.md is the GNU General Public License, version 3
- Version used: 13e933726f386399d9820138fbd1123e7cda86c8 (2026-11-21), Full_DB/ClassicDB_1_12_1_z2815.sql.gz
- What we take: What ships: since 2026-11-27 (ticket P3-015) also the credit for the reward of 83 quests, where its quest row states the same reward as the value that shipped from Wowhead alone (60 rows state that the quest gives nothing, 23 the same item and the same hand-in cost): the shipped value did not change, only whose it is. And the walks of the people escort quests follow (escort routes: positions in the world, in walking order, per quest), by the owner's yes of 2026-11-21 (decision P3-020-D2). They are original-game facts and have not been read in WoW Forever. Which quest a walk belongs to is worked out in our build from three things the database states (the NPC that walks it, the quests that NPC gives, the quests that end by a script event) and checked against QuestieDB's end point of the quest. Also shipped (ticket P3-046, KoboldDB_Maps/DataDungeonBosses.lua, on the owner's rulings P2-048-D1 and P2-049-D1): where a boss of the 20 original dungeons and Onyxia's Lair stands, for the bosses EG Link's players have not fought: one spot per boss (north and west in the world's yards; the height is not shipped), 13 bosses with EG Link's data of 2026-12-20 (ticket P3-091: players have since fought 7 more of the 20 that shipped since the review of 2026-12-12 left the six closed raids out) (72 with EG Link's data of 2026-12-11 (112 with the data of 2026-11-28, 135 before: players have since fought 63 of those, and their place now comes from EG Link)). Which creature is which boss is worked out in our build (a creature number EG Link names for the fight, the boss's name, or the hand list seed/boss_ties.json); for a fight against several creatures the middle of them ships. Every such place is flagged in the data as the original game's, not seen in WoW Forever. Everything else is kept in the workshop only, as facts (ids, numbers, coordinates): who sells what and limited stock, what trainers teach with fee, skill and level (original-game values), drop tables, quest levels, rewards, givers and enders, and positions inside dungeons: where each creature and object stands inside the 26 original dungeons and raids (north, west and height in the world's yards, 14,682 places; original-game values, not seen in WoW Forever; loaded by ticket P3-042 after the owner's answer to P2-049-D1). No name is taken from it. Its quest and NPC text is a source of its own with its own credit (`cmangos-text`, below), because its README puts the game's text outside the GPL. Since ticket P3-023 its vendor lines (which NPC sells which item, and the stock of a limited line) ship in KoboldDB_Crafts/DataSellers.lua where neither a vendor window we read nor EG Link states the line (8,116 lines on 2026-11-27): the original game's vendors, not seen in WoW Forever, and every such line is labelled so. Since part two of P3-023 also: which NPCs are trainers and of what kind, where no source from WoW Forever says (KoboldDB_Crafts/DataTrainers.lua; its lists of what a trainer teaches do NOT ship: they name the teaching spell and their learn levels are wrong for Forever), and its drops with their designed rates where no source from WoW Forever states a rate (KoboldDB_World/DataDrops.lua): original-game values, not seen in WoW Forever, each labelled so. Since ticket P3-049 also where it puts the creatures and objects that the quests of the 26 original dungeons and raids name (who gives a quest, who takes it, what it wants), inside those dungeons (KoboldDB_Maps/DataDungeonQuests.lua: 395 creatures and objects with 1,011 places on 2026-11-28; a creature or object with more than 8 spawn points inside ships no place, only its count): positions only, no name and no text; original-game values, not seen in WoW Forever, and the file says so. Since ticket P4-006 (2026-12-11, for Kobold's Club) also which random suffixes each of 1,693 items could roll in the original game and how often (item_template.RandomProperty and item_enchantment_template: numbers only, no name), kept in the workshop only (tbl suffix_pool among every source's statements); original-game values, not seen in WoW Forever, and each row's note says so. Nothing of it ships. Kept for checking only (ticket P4-022): its item_template's damage range, armour and stat lines, against which reports/combat-numbers.md and tests/test_kdb_combat_numbers.py check the client-worked item_tooltip; nothing of it ships. Since ticket M1-052 (2026-12-13) also, kept in the workshop only (tables npc_original, object_lock, race_start; label open-old, NOT SEEN IN WOW FOREVER): creatures' armour, six resistances and respawn times (for the creatures the database already has, closed raids left out), which lock an object has (joined to the client's own Lock table for the skill and rank it needs and its keys), and where a new character of each race and class starts. Numbers only; nothing of it ships. Since ticket M1-041 (2026-12-13) these numbers ship in KoboldDB_Compendium, every one marked as the original game's, not seen in WoW Forever: armour (none where it is doubtful), resistances, respawn times, object locks and starting places; and the world-drop lists behind the level bands of chests and containers (P3-061). Still no name and no text. Since the third review of ticket M1-041 (2026-12-13) also a creature's type and family (creature_template's CreatureType and Family), where neither our collector, the client's table nor the game's creature cache has one, marked as the original game's. Since the other reviews of ticket M1-041 (2026-12-13) also where it places each creature, by map (workshop table npc_map_original: ids and counts only): read to leave out a creature that stands only in closed raids, to tie a boss fight to the creature of its name on its instance's map (KoboldDB_Compendium's bossNpc, which ships creature ids only), and for the list of creatures standing on a map (creaturesOn: ids only, the original game's places where no source from WoW Forever places them). Since the sixth round of ticket M1-041 (2026-12-13) also where it places each object, by map (workshop table object_map_original: ids and counts only), and where it places a creature decides closed-raid content: a creature or object cmangos stands only in closed raids is left out whatever stray point another source gives, unless a sighting in WoW Forever stood it elsewhere. M1-099 compares the original proc rates (item_template, spell_template, spell_proc_event and spell_proc_item_enchant) in reports/proc-rates.md. Those rates stay in the workshop.
- Kind of source: `open-old` (`cmangos` in the workshop's database)

### The original game's quest and NPC text, as the CMaNGOS classic-db holds it

Original-game quest and NPC text, as a gap filler until the game's own text is recorded, from the copy the CMaNGOS classic-db holds (https://github.com/cmangos/classic-db). The text is Blizzard's: CMaNGOS' README puts it outside its GPLv3, so no open licence covers it, and the owner accepted that risk on 2026-11-22 (decision P3-020-D3).

- Where: https://github.com/cmangos/classic-db
- Licence: No open licence covers this text. Read from the raw files on 2026-11-22. CMaNGOS' own README.md puts it outside its GPLv3: "Classic-DB contains copyrighted materials that are not part of the GPL v3. Informations about copyrighted materials are located in the file (COPYRIGHT.md)." COPYRIGHT.md: "World of Warcraft content and materials are trademarks and copyrights of Blizzard or its licensors. All rights reserved." So the text is Blizzard's; CMaNGOS holds a copy of it and gives no permission for it. The owner accepted that risk on 2026-11-22 (decision P3-020-D3), as he did on 2026-11-21 for the text our own addons record in the game
- Version used: 13e933726f386399d9820138fbd1123e7cda86c8 (2026-11-21), Full_DB/ClassicDB_1_12_1_z2815.sql.gz
- What we take: Ships since 2026-11-29 (ticket P3-024, build/text.py) in the text part, KoboldDB_Text, as a gap filler only: a quest's progress and completion text, and its description where the game's own quest record has none; an NPC's greeting and gossip pages, gossip options and spoken lines, for NPCs that ship. Every such text is marked in its record as the original game's, not seen in WoW Forever (`from` = "old"), and is dropped as soon as a Kobold collector has recorded the game's own text for it. Left out for a quest that was rewritten for Forever (its objective text is less than half like the original's). Kept in the workshop only: the objective text, end text and objective labels, broadcast and script texts no NPC is tied to. The original game's (2006) text, taken by the owner's ruling of 2026-11-22 (P3-020-D3). The player's name, class and race stay as the markers CMaNGOS has ($N, $C, $R ...). No quest title and no NPC, object or item name is taken.
- Kind of source: `open-old` (`cmangos-text` in the workshop's database)

### EG Link output (Efficient Games)

Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/); merged across client builds and reduced to facts by Kobold DB; its boss positions (where players' combat logs say a boss fight began) are merged across builds and thinned to one point per boss; its quest scan and its players' hand-ins are used as evidence for the mark "not in the game yet"; its creature numbers, XP per kill, flight times and durability are merged across builds with the counts behind them (P3-057); its players' supply crate hand-ins give the silver of the crates we have not handed in ourselves (P3-095).

- Where: https://github.com/JIVESCORP/eg-link-output-wowf
- Licence: CC BY 4.0. Read from the raw files on 2026-11-22. README.md: "The data in this repository is licensed under Creative Commons Attribution 4.0 International (CC BY 4.0). You may use it for anything, including commercial and closed-source projects, as long as you give credit." and "Say so if you changed the data." and, of the game's names and text, "It grants no rights in Blizzard's content." LICENSE is the CC BY 4.0 text. Read again on 2026-12-20 (ticket P3-091): LICENSE and README.md are byte for byte the same (the same sha256), so these quotes stand
- Version used: b0d2b4e293834cf6113b69d29aa71dfd959bb6da (2026-12-20), data/wowf/ every dataset, 26 build folders 1.60.1.70205 to 1.60.1.71542; fetched again on 2026-12-20 (ticket P3-091) with the owner's yes of that day ("yes, re-read the game and fetch all of them"); 4168be383450c5ffe20ee12fbcd751c2c7ba6c65 (2026-12-11, 24 builds) before, fetched on 2026-12-11 with the owner's yes of that day ("Get a full download of drop tables and eg link"); 62b0bbc6786fb719ace03c57b39f3255e908f06f (2026-11-28, 17 builds) before, fetched on 2026-11-29 with the owner's yes (decision P3-051-D1); 1bf749ba19be7e699822d6587db0cb85b1b0bc3b (2026-11-21) before that
- What we take: Since 2026-11-29 (tickets P3-052 and P3-053, owner's yes P3-051-D1) its quest scan (quest_scan.json: for every quest the client lists, how many of its players' games got the server's description and how many got none) and which quests its players handed in or were offered: used as evidence for the mark "not in the game yet" that ships per quest in KoboldDB_Quests/DataPresence.lua. Only quest ids and counts are read. A quest its players did is never marked; a quest no scan of theirs and no reading of ours ever got an answer for is marked certain. The mark itself is Kobold DB's own rule, not EG Link's statement. Quest facts as the server describes them (required level, level, type, reward items and money) and which NPCs players saw give and end quests: kept in the workshop and compared with what ships; where one states the same value as a value that so far only Wowhead gave, that shipped value is credited to it. Its flights (which flight points a flight went through and the fare paid at each standing) are kept in the workshop as a check of the client's flight routes, which are what ships: every leg its players flew is one of the client's and every fare is the sum of the client's fares (tests/test_kdb_flight.py). Also kept, not shipped yet: vendors (what they sell, stack, limited stock, the prices players saw at each standing), trainers (what they teach, learn level, prices seen), loot counts, and the names and places of vendors and trainers. Changed by us: the per-build folders are merged (a fact takes the newest build's value, loot counts are added up) and drop chances are worked out from the counts. Its boss fights (encounters.json: where its players' combat logs say each boss fight began, in the world's own yards, with how many fights and players stand behind it and the creature numbers it names for the boss) are loaded by the game's own encounter number (ticket P3-041). What ships of them (ticket P3-043, KoboldDB_Maps/DataDungeonBosses.lua): for the bosses of the new dungeons its players logged, one point per boss, with the number of fights and players behind it; 54 bosses in nine dungeons with the data of 2026-12-20 (ticket P3-091: The Shaper's Terrace's ten, each from one fight; 44 in eight with the data of 2026-11-28 and 2026-12-11, 32 in six before). Since ticket P3-046 also for the bosses of the original dungeons its players fought: 171 bosses in 20 dungeons, one point each, with the data of 2026-12-20 (165 in 19 with the data of 2026-12-11, 114 in 17 with that of 2026-11-28, 83 in 13 before). Every such place is flagged in the data as seen by players and not confirmed by us. These are what other players saw, not something Kobold DB confirmed. Changed by us: the builds' files are merged per boss (points kept in build order, fights added up, players counted as at least the largest build's count), and where a boss position ships it is thinned to one point per boss. Its quest and dialogue text is not taken. Since ticket P3-023 its vendor lines (which NPC sells which item, and the stock of a limited line) ship in KoboldDB_Crafts/DataSellers.lua wherever we have not read that vendor's own window (5,837 lines on 2026-11-27): seen by players of WoW Forever, not confirmed by us. Since part two of P3-023 also: which NPCs are trainers and what each teaches, with the skill and level needed and the fee as its players saw it (KoboldDB_Crafts/DataTrainers.lua, wherever we have not read that trainer's own window), and its drops (KoboldDB_World/DataDrops.lua), a counted rate only from 50 looted corpses, else the drop with no rate. Since ticket P3-049 also which creature numbers a boss fight is, used to tie 18 quests of the dungeons new in WoW Forever to the boss they want (KoboldDB_Maps/DataDungeonQuests.lua). Since ticket P3-057 (owner's yes M1-021-D2, 2026-12-11: "Use all of eg link thats fine") the rest of its data set is read too (build/open_eglink_rest.py), all of it measured in WoW Forever by its players: from its creatures' combat logs each creature's maximum health per level, maximum mana or other power, the lowest and highest melee hit per level (before armour) and which spells it casts, with how often per creature killed (tables npc_seen, npc_combat, npc_casts); XP paid per kill by character and creature level (npc_xp); flight times (flight_time); items' maximum durability (item_durability); the counts behind its boss fights, their difficulties and which fights share a run (encounter_seen, workshop only). Each value comes with the count of creatures, hits, kills, flights or players behind it. No part carries these tables yet (the Compendium's creature and dungeon pages will). Kept in the workshop only: its spell and talent tooltip scans, weapon tooltips (the game's text and numbers as its players' clients showed them) and the quests every seen character had done before accepting a quest (quest_prerequisites: a superset of the real prerequisites, used for checking only). A boss fight, spell or item the client's tables on disk do not hold is left out until they are read again. Its probes are not read. Since ticket M1-052 (2026-12-13) also, in the workshop only (table quest_objective): the objective counts its quest files state, for the quests our own quest cache copy lacks. Since ticket M1-041 (2026-12-13) shipped in KoboldDB_Compendium, each value marked as counted in WoW Forever with its count: creature health per level, mana, melee damage (not for bosses), XP per kill, the spells creatures cast with their counts (for bosses only which spells, owner M1-019-D2), boss fights seen (pulls, kills), flight times, item durability, English names for creatures the quest data lacks, the levels creatures were seen at, quest objective counts our cache copy lacks, and which kind of thing a gathering spell is used on (its loot files' npc or object keys, table gather_holder). Since ticket P3-095 (2026-12-21) also the silver its players were paid for handing in the sealed supply crates (turn_ins.json, every build: the money only, no level, side or character), shipped in KoboldDB_Crafts for each crate we have no hand-in of our own for (five of the eight), and kept beside our own amounts as a check: wherever both exist they must be the same or the build stops.
- Kind of source: `open` (`eg-link` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Maps/THIRD-PARTY-LICENCES.txt`):

```text
Creative Commons Attribution 4.0 International (CC BY 4.0)
https://creativecommons.org/licenses/by/4.0/

Attribution: Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0.
Source: https://github.com/JIVESCORP/eg-link-output-wowf

What this folder holds of it: where its players' combat logs say a boss fight began, for bosses of dungeons new in WoW Forever and of the original dungeons (DataDungeonBosses.lua). Also which creature a boss fight is, used to tie quests of the new dungeons to the boss they want (DataDungeonQuests.lua). In KoboldDB_Quests: which quests its players' games were told about by the server and which quests its players did, used as evidence for the mark "not in the game yet" (DataPresence.lua); the mark is Kobold DB's own rule.
Also, in the Kobold database and for the pages to come (ticket P3-057): creatures' health, power, melee hits and the spells they cast, XP per kill, flight times and items' durability, as its players measured them in WoW Forever.
Changes made by Kobold DB: its per-build files were merged per boss by the game's encounter number, and thinned to one point per boss (the first); the fights and players behind each point were counted up. Creature numbers are merged over builds: counts added, health and power from the newest build that measured them, melee pooled (lowest low, highest high), a combat-log record repeated under a second build taken once; flight time is the middle of the measured flights; the quests done first are intersected over builds.
These positions are what other players saw. Kobold DB has not confirmed them.

The licence grants no rights in Blizzard's content and comes with no warranty; its full text is at the address above.
```

### Polestar's forever-db

WoW Forever quest facts, item sources, NPC names and spawn points from Polestar's forever-db (https://github.com/fitzforge/polestar), GPL-3.0.

- Where: https://github.com/fitzforge/polestar (forever-db/)
- Licence: GPL-3.0 for the tables used. Read from the raw files on 2026-11-22. forever-db/README.md: "GPL-3.0 (LICENSE): the database: data/quest*.jsonl, data/npc.jsonl, data/object.jsonl, data/spawn.jsonl, data/item.jsonl, data/item_source.jsonl, data/ui_map.jsonl." Its own guide layer (mechanic, step, note) is CC BY 4.0 and is not fetched. forever-db/NOTICE.md credits its sources: EG Link (CC BY 4.0), CMaNGOS classic-db (GPL-3.0), VMaNGOS through pfQuest and Factoruide (GPL-2.0-or-later), ForeverTDB (GPL-2.0), QuestieDB, the client's tables and pfQuest (MIT); it does not say which value came from which. Read again on 2026-12-21 at the tag data-v2026.12.1 (ticket P3-092): forever-db/LICENSE (the tables' GPL-3.0) and forever-db/LICENSE-CC-BY-4.0.txt are byte for byte the same files (the same git blobs), so the quotes above stand. Changed wording, quoted: forever-db/README.md now adds "Neither licence covers the game's own words, which stay Blizzard's: the names and titles in the tables, and the quest objective lines in `corrections/quests.json` (a quest's lines as its quest log shows them, such as "Fully explore Frostmane Hold"). Those lines are copied from the game's quest records as QuestieDB, EG Link's client data and players' recordings hold them." and forever-db/NOTICE.md ends "Names, ids and numbers describe the game for players. No game assets are included. The game's own text is limited to names, titles and the quest objective lines the corrections carry; that text is Blizzard's and neither of this data set's licences covers it." (the names we take are credited to Blizzard as the game's; we do not read corrections/). The root LICENSE's credit paragraph for Polestar's walking-router code grew (code we do not take), and LICENSE-EXCEPTION.md is now "Additional permissions", adding a "Skin addons" exception ("distribute an addon that changes Polestar's look only by calling the documented Skin API ... under terms of your choice"), which says nothing about the data
- Version used: ca47a79499df17026c035db02f5f7e173740856e (tag data-v2026.12.1, 2026-12-09), built on client build 1.60.1.71346; taken 2026-12-21 on the owner's ruling P3-092-D2 (25bab52, the tag data-v2026.11.1, before)
- What we take: Quest facts kept in the workshop and compared with what ships: required level, level, XP, type, givers and enders, reward items and choices, reputation. Where one of them states the same value as a value that so far only Wowhead gave, that shipped value is credited to it. Since part two of ticket P3-023 also shipped: which NPC or object gives an item, with the chance where it has one (KoboldDB_World/DataDrops.lua, where EG Link has no counted rate for that drop). Kept and not shipped: NPC names and spawn points (for the visit lists). Its guide layer is not taken. Since ticket M1-041 (2026-12-13) also shipped in KoboldDB_Compendium: English names and one place for creatures the quest data lacks, where EG Link names none, and its drop lines turned round.
- Kind of source: `open` (`polestar` in the workshop's database)

### pfQuest (original-game database)

Original-game drop chances and vendor lists from pfQuest (https://github.com/shagu/pfQuest), MIT licence, Copyright (c) 2017-2021 Eric Mauser (Shagu).

- Where: https://github.com/shagu/pfQuest
- Licence: MIT. Read from the raw file on 2026-11-22. LICENSE: "MIT License", "Copyright (c) 2017-2021 Eric Mauser (Shagu)". Its README says the original-game version "is powered by the database of VMaNGOS"; it states no separate licence for that data
- Version used: 104f35678ca39ab1fb78b655f815cc7016f5e0c8 (2025-08-25), db/items.lua
- What we take: Since ticket P3-023 its vendor lines (which NPC sells which item, and the stock of a limited line) ship in KoboldDB_Crafts/DataSellers.lua where no vendor window we read, EG Link or cmangos states the line (979 lines on 2026-11-27): the original game's vendors, not seen in WoW Forever, and every such line is labelled so. Since part two of P3-023 also its drops, with their rates, where EG Link, Polestar and cmangos state none (KoboldDB_World/DataDrops.lua): original-game values, not seen in WoW Forever, each labelled so. The rest is kept in the workshop as a cross-check: per item, which NPCs and objects drop it with the chance, and which vendors sell it with the stock (original-game values). Its quest text and names are not taken. Since ticket M1-041 (2026-12-13) also in KoboldDB_Compendium: its drop and vendor lines turned round (what a creature drops, what a vendor sells), the same lines as KoboldDB_World and KoboldDB_Crafts ship, and its lists behind the world-drop level bands.
- Kind of source: `open-old` (`pfquest` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Crafts/THIRD-PARTY-LICENCES.txt`):

```text
MIT License

Copyright (c) 2017-2021 Eric Mauser (Shagu)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### TerrainWorldMap (layout data for WoW Forever)

Where the minimap pieces of the new dungeons sit (the layout of each dungeon's map), and of the original dungeons that fall back to such a map, from TerrainWorldMap (https://github.com/Dramacydal/TerrainWorldMap), MIT licence, Copyright (c) 2026 Dramacydal. TerrainWorldMap started life as Yatlas (Boo Diddly). The ground pieces of the new dungeons are from its list too (not checked against the game's own tables). Its list of ground squares is the cross-check for the detailed map's ground.

- Where: https://github.com/Dramacydal/TerrainWorldMap
- Licence: MIT. Read from the raw file on 2026-11-22. LICENSE: "MIT License", "Copyright (c) 2026 Dramacydal". No file in the checkout sets the data apart from the code, so the data files are under the same licence. Its README: "TerrainWorldMap was greatly inspired by, and started life as, **Yatlas**"; the checkout states no licence for Yatlas. The file we read is not from Yatlas: its own head says "GENERATED FILE -- do not hand-edit, regenerate with scripts/gen_wmo_tiles.js", and Docs/ChangeLog.txt adds dungeon maps in 2.0.0 (October 3, 2026), fifteen years after the last Yatlas entry (0.8.5, August 15, 2011). Full finding: notes/terrainworldmap-licence.md
- Version used: f4634d1cd579ef102feb4d7fd7cb67ace719bb99 (2026-11-13, the tag v2.4.0), Data_Forever/mapdata_wmo_tiles_dungeons.lua; for the new dungeons' ground pieces Data_Forever/mapdata_tiles_dungeons.lua; and, for the ground squares (P3-037), Data_Forever/mapdata_tiles_continents.lua
- What we take: What ships (KoboldDB_Maps/DataDungeonTiles.lua, owner's yes 2026-11-21, decision P3-028-D1, and 2026-11-22 for the download): for the dungeons new in WoW Forever, where each minimap piece of the dungeon's interior sits (its centre, size and turn, in yards), worked into our own north-up picture per dungeon. Which piece files exist is the client's own table (WMOMinimapTexture): every piece is checked against it and none ships that the table does not hold under the same model and group. Read at build time only. Since 2026-11-24 (owner's yes, decision P3-028-D2: "Ship them, checked by you in game") also its list of the ground pieces of those dungeons (Twm_TileFileID in mapdata_tiles_dungeons.lua: which minimap file is which ground square): 146 file numbers, each flagged in the data as NOT checked, because ground pieces are in no table of the client's that the workshop holds and no second source lists them; a wrong one shows as a green or empty square in game until the owner reports it. Since ticket P3-047 (owner's ruling P2-048-D1: a painted floor the floor table does not fit falls back to a map made of minimap pieces) also, from the same layout file, where the minimap pieces sit for the original dungeons that need such a fallback map: Blackrock Spire and Scholomance today, 110 pieces, checked against the client's table like the others and shipped in tables of their own in the same data file; which dungeons need one is worked out in our build, and no ground piece ships for them. Not taken: its code, its pictures, its names, and mapdata_poi_graveyards.lua. Since P3-037 its list of ground squares of the two continents (Twm_TileFileID in mapdata_tiles_continents.lua, generated by its own scripts from the client's world files and a community listfile) is read as the second source for KoboldDB_Maps/DataGround.lua: a ground square ships only where OpenMap's list and this one name the same file.
- Kind of source: `open` (`terrainworldmap` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Maps/THIRD-PARTY-LICENCES.txt`):

```text
MIT License

Copyright (c) 2026 Dramacydal

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### OpenMap (map data tables for WoW Forever)

Which minimap piece is which ground square, where the minimap pictures of caves sit, and the list of the cave maps the game painted, from OpenMap's data tables (https://github.com/openmap-world/openmap), MIT licence, Copyright (c) 2026 OpenMap contributors. None of OpenMap's pictures is used.

- Where: https://github.com/openmap-world/openmap
- Licence: MIT for its code, data tables and tools; its shipped textures are NOT covered. Read from the files on disk on 2026-11-24. LICENSE: "MIT License", "Copyright (c) 2026 OpenMap contributors", and below the MIT text: "This licence covers OpenMap's code, data tables and tools. It does not cover the textures made from World of Warcraft's own art (listed in OpenMap/Media/Textures/NOTICE.md), nor the hand-edited copies of its map art and border in art/edits/". README.md: "The code, data tables and tools are MIT, see [LICENSE](LICENSE)." Only numbers and names from three data tables are taken; an entry that is a path into its own pictures is left out. Read again on 2026-12-21 at the tag v0.8.19.2 (ticket P3-092): LICENSE, README.md, OpenMap/LICENSE.txt and tools/map-data/README.md are byte for byte the same files (the same git blobs), so these quotes stand; only OpenMap/Media/Textures/Forever/NOTICE.md changed, with new rows for textures of other languages, none of which we take. Full finding: notes/openmap-licence.md
- Version used: cb40f458f81d3bf12d868185f23fa854596e1b80 (2026-12-18, the tag v0.8.19.2), OpenMap/Data/Forever/Minimap.lua, CaveMinimap.lua, Caves.lua; fetched again on 2026-12-21 (ticket P3-092) with the owner's yes of 2026-12-20 ("yes, re-read the game and fetch all of them"); 6c2299f6e1f9bdce1bbd92145f84a05b0c6c05a7 (2026-11-22, the tag v0.8.13) before
- What we take: What ships (KoboldDB_Maps/DataGround.lua and DataCaves.lua; owner's yes 2026-11-22, decision P2-031-D1, and 2026-11-24 for the download): which of the client's minimap files is which ground square of the two continents (only where TerrainWorldMap's list names the same file); for the caves the game drew no map of, each cave's continent and box and each minimap picture's file number, centre, side, turn and crop (every file number checked against the client's WMOMinimapTexture); for the caves the game painted a map of, the name, continent, box and twelve tile file numbers (every tile checked against the client's own file list). Read at build time only. Not taken: its code, its pictures (an entry that points into its own mended pictures is left out; where such a path ends in a number, that number is the client's original file and is used instead, flagged), the two underground cities at the end of CaveMinimap.lua, DungeonMinimap.lua and MinimapLOD.lua. At the tag v0.8.19.2 (ticket P3-092): 250 caves with 1,592 pictures and 38 painted cave maps (248, 1,584 and 39 at v0.8.13): it added the Frostmane Hold area and Chogg'Zac's cave in Riverglades and dropped the painted map of Frostmane Hold (470), which it now draws from the game's own minimap pictures.
- Kind of source: `open` (`openmap` in the workshop's database)

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_Maps/THIRD-PARTY-LICENCES.txt`):

```text
MIT License

Copyright (c) 2026 OpenMap contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### WoWDBDefs (the community's column definitions of World of Warcraft's table files; column names only)

Column names of the game's tables from WoWDBDefs, by the WoWDBDefs contributors (https://github.com/wowdev/WoWDBDefs), CC BY-SA 4.0.

- Where: https://github.com/wowdev/WoWDBDefs
- Licence: CC BY-SA 4.0 for its definitions, BSD-3-Clause for its code (no code is used). Read from the raw file on 2026-12-11. LICENSE.md says: "Data" is licensed as CC BY-SA 4.0. "Code" is licensed as BSD-3-Clause. And, among the folders "licensed as CC BY-SA 4.0", "definitions"; the code licence's notice reads "Copyright 2022 WoWDBDefs Contributors". What is taken: the names (and, to check a table file's shape, the order, widths and kinds) of the columns of 35 client tables, used by the workshop's scripts to read the game's own files (build/client/dbd.py). No definition file is copied into the database or an addon; the database's column names are our own and its values are Blizzard's. Share-alike: what is adapted from the definitions and shared must be CC BY-SA 4.0, which is one-way compatible with the GPL version 3 only, not 'or later' (the same finding as for Drop Tables, notes/droptables-licence.md); nothing adapted from them is shared today. Full finding: notes/open-sources.md
- Version used: dcc52f39eb07829a277f34922e1aaa218acea9aa (master, committed 2026-12-10), LICENSE.md, README.md and definitions/<Table>.dbd for the 35 tables (build/open_fetch.py folder wowdbdefs)
- What we take: The column names of the client tables read from the installed game that carry none (P3-058, owner P3-058-D1, 2026-12-11: "Take them from WoWDBDefs, credited, after checking its licence."): 34 tables of build 1.60.1.71309 and ArmorLocation of build 1.60.1.71346, each matched to a definition block that lists both the file's layout hash and our build. No value comes from it. On 2026-12-15, 34 positional tables at 71427 use the same layouts as 71346. The pinned definitions list those layouts but do not yet list build 71427.
- Kind of source: `open` (`wowdbdefs` in the workshop's database)

### foreverfraddons' forever-db (candidate: only its recipe vendor lines may ship)

Recipe vendor lines that no other source has, from foreverfraddons' forever-db (https://github.com/foreverfraddons/forever-db), GPLv3. Its other vendor lists and its drop chances are kept for checking and not shipped.

- Where: https://github.com/foreverfraddons/forever-db
- Licence: GPLv3 for the merged data. Read from the raw file on 2026-11-22. LICENSE-DATA.txt: "The merged data as a whole is distributed under the GNU General Public License v3.0". It lists its sources: QuestieDB, VMaNGOS (GPL v2 or later), cMaNGOS classic-db, AllTheThings (MIT), LegacyForever, Shortest Path Forever, pfQuest (MIT), Drop Tables (CC BY-SA 4.0, with counts from Blackthornes Farmer, EG Link and Everloot) and players' recordings; "Wowhead is not scraped by this project."
- Version used: 3fc36e124764b1d4f556ec592bff48fee5f1bc1e (2026-11-22), ForeverDB/*.lua (the addon slice: a list is capped at its best 30 or 40 sources)
- What we take: What may ship (owner, 2026-11-24, decision P3-031-D2: "Recipe lines only: 479 lines ship, credited to forever-db, about 3 in 100 wrong; the 1,853 other lines become a "visit these vendors" list and do not ship."): a vendor line (who sells what) for a recipe item the game client has, where no other source the workshop holds and no vendor window our addons have read states that line: 479 lines on 73 vendors on 2026-11-24. A line is replaced by the game's own the moment the vendor's window is read. Since ticket P3-023 these lines ship in KoboldDB_Crafts/DataSellers.lua (475 on 2026-11-27; the other four are on vendors whose window we have read). Everything else it holds is for checking only, and the build stops if a shipped value names it as its source: its 1,853 other vendor lines that nothing else has (the list of vendors to visit, reports/vendors-to-visit.md), its 993 lines for items the client does not have, its drop chances, and its items, quests and NPCs.
- Kind of source: `qa` (`forever-db` in the workshop's database)

### Drop Tables (candidate: only its drops no other source has may ship, in a share-alike file of their own)

Drops that no other source has, and their counted rates, from Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/). Drop Tables holds, and changed, counts from three projects, credited as it asks: Data from Everloot (https://everloot.app), CC BY-SA 4.0. Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Counts from Blackthornes Farmer (https://github.com/Blackthornes/Blackthornes_Farmer, commit 43bc5ee), MIT License, Copyright (c) 2026 Blackthornes. We changed the data: only drops no other source has are taken, and a rate only where the NPC has 50 or more counted kills. Its other counts are kept for checking and not shipped.

- Where: https://github.com/valcheffnet/DropTables
- Licence: CC BY-SA 4.0 for the data; the addon's code is all rights reserved and is not used. Read from the raw files on 2026-11-22 and again on 2026-12-11 at the newer commit: still CC BY-SA 4.0, and the credit it asks for is now "Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables" (it was "Drop Tables contributors" on 2026-11-22). LICENSE-DATA as first read: "The drop counts that players send in are shared under the Creative Commons Attribution-ShareAlike 4.0 International license (CC BY-SA 4.0). That covers everything in data/" and: credit it as "Drop Tables contributors, https://github.com/valcheffnet/DropTables" and "share what you make from it under CC BY-SA 4.0 as well." It holds counts from Blackthornes Farmer (MIT, Copyright (c) 2026 Blackthornes), EG Link (CC BY 4.0) and Everloot (CC BY-SA 4.0). Confirmed online on 2026-11-24 (notes/droptables-licence.md, with the quotes): Creative Commons' own list names the GPLv3 as a "BY-SA Compatible License" for version 4.0, one way only: "The GNU General Public License version 3 was declared a “BY-SA–Compatible License” for version 4.0 on 8 October 2015." (https://creativecommons.org/share-your-work/licensing-considerations/compatible-licenses/). The GNU project's licence list says the same and adds that it holds for version 3 of the GPL exactly: "CC BY-SA 4.0 is one-way compatible with the GNU GPL version 3" (https://www.gnu.org/licenses/license-list.html#ccbysa). So its data may be adapted into a GPL version 3 work with its credit lines kept, but not into one offered as "version 3 or any later version"; the Kobold addons say "GPL-3.0-or-later", and keep that line. So the data is NOT worked into the addons' own data: the owner ruled on 2026-11-24 (decision P3-031-D3) that it ships "As a file of its own inside the data folder, marked as share-alike (CC BY-SA 4.0) with its four credit lines". That file stays under CC BY-SA 4.0; anyone who builds on it shares it the same way. Everloot's own pages state its licence: "Observations uploaded by players, and the facts derived from them, are CC BY-SA 4.0, credited to Everloot contributors." (https://everloot.app/docs/licence). Read again on 2026-12-21 at commit 64f9182 (ticket P3-092): LICENSE-DATA, LICENSE, README.md and data/README.md are byte for byte the same files as at 9497e31 (the same git blobs), and the license and attribution fields inside data/shared.json are unchanged, so these quotes stand
- Version used: 64f9182eee68b5815fcb218b74146ff6169d0758 (2026-12-21, main that day), data/shared.json; fetched again on 2026-12-21 (ticket P3-092) with the owner's yes of 2026-12-20 ("yes, re-read the game and fetch all of them"); 9497e31d03ff2bbec34cbbb0753966988b70dd03 (2026-12-11) before, a3df896 (2026-11-22) before that
- What we take: What may ship (owner, 2026-11-24, decision P3-031-D1: "Yes, with a kill floor: a drop it saw ships where no other source has it; its rate ships only from 50 kills, shown as a counted rate; under 50 kills the addon says "drops, rate not known". Needs the licence point confirmed online first."): that an NPC drops an item when killed, where no other source the workshop holds has that drop (cmangos' shared loot lists included): 1,850 drops on 2026-11-24; with its rate, shown as a counted rate with its kills, only where the NPC has 50 or more counted kills (449 of them); the other 1,401 ship as "drops, rate not known". The licence point was confirmed online on 2026-11-24 and holds with one condition (see the licence line), and the owner ruled on how it is packed (2026-11-24, decision P3-031-D3: "As a file of its own inside the data folder, marked as share-alike (CC BY-SA 4.0) with its four credit lines: your addons keep their licence line as it is, and a player sees no difference; the build has to keep those drops in their own file instead of mixing them into the main drop table."). The build stops if a value from it is packed into any other file, if anything else is packed into its file, or if the file lacks the licence or a credit line. Since part two of ticket P3-023 they ship in that file, KoboldDB_World/DataDropsShared.lua. The part that is EG Link's is taken from EG Link itself. Everything else it holds is for checking only, and the build stops if a shipped value names it as its source: a drop another source also has, a rate from fewer than 50 kills, skinning, money per kill, kill spots, names and levels. What ships from it is shared under CC BY-SA 4.0 as its licence asks, with the four credit lines below. With the data of 2026-12-21 (ticket P3-092): 9,571 drops on 2,276 NPCs ship, 5,811 with a counted rate and 3,760 as "drops, rate not known" (6,007 with the data of 2026-12-11: 2,909 and 3,098); 87 drops it no longer lists left the file.
- Kind of source: `qa` (`droptables` in the workshop's database)

How it ships (the owner's ruling P3-031-D3): as a data file of its own inside the data folder, never mixed into another data file; that file is share-alike and carries the licence and the four credit lines at its head. The addons keep their own licence line (GPL-3.0-or-later). The build stops if a Drop Tables value is packed into any other file, if a value of another source is packed into this one, or if the file lacks the licence or a credit line.

- Licence of that file: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)
- The file: `KoboldDB_World/DataDropsShared.lua`
- The credit lines the file carries, word for word:

  1. Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/).
  2. Data from Everloot (https://everloot.app), CC BY-SA 4.0.
  3. Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).
  4. Counts from Blackthornes Farmer (https://github.com/Blackthornes/Blackthornes_Farmer, commit 43bc5ee), MIT License, Copyright (c) 2026 Blackthornes.

Its licence text, kept whole as the licence asks (it also ships in `KoboldDB_World/THIRD-PARTY-LICENCES.txt`):

```text
The copyright and permission notice of Blackthornes Farmer, whose counts are part of Drop Tables' data (as printed in Drop Tables' LICENSE-DATA):

MIT License

Copyright (c) 2026 Blackthornes

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Layouts, methods, code and tools

| Kind | From | Licence | What we took | Used in |
|---|---|---|---|---|
| data | Blizzard Entertainment (https://worldofwarcraft.blizzard.com) | © Blizzard Entertainment; no licence asked or given | The game itself: every name, quest objective line, number and table in this database is a fact about, or text from, World of Warcraft: Forever. Text and data © Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment. | everything |
| data | wago.tools (https://wago.tools) | "All rights reserved"; no terms page found | Publishing the client's tables as CSV files, which is how this workshop gets them. | build/quests/fetch_dbc.py, build/quests/make_reveal.py, sources/dbc/ |
| layout | wago.tools (https://wago.tools) | "All rights reserved"; no terms page found | The column names of the client's tables, as its CSV export writes them. | build/client/*.py |
| layout | wowdev.wiki (https://wowdev.wiki) | No licence is stated for the wiki's text. Read on 2026-11-24: the pages https://wowdev.wiki/Main_Page and https://wowdev.wiki/DBCache.bin carry no licence line (their foot links only to a privacy policy, "About wowdev" and "Disclaimers"); https://wowdev.wiki/wowdev:Copyrights does not exist (404); https://wowdev.wiki/wowdev:General_disclaimer names a licence for one thing only: "Expansion icons by Wowpedia, licensed under the Creative Commons Attribution-Share Alike 3.0 Unported license." What we take is the names of two flag bits, which are facts about the game client's own files; no text of the wiki is copied. | The names of the flight-point flag bits (ShowOnAllianceMap, ShowOnHordeMap). | build/client/world.py, notes/client-tables.md |
| layout | wowdev.wiki (https://wowdev.wiki/DBCache.bin) | No licence is stated for the wiki's text. Read on 2026-11-24: the pages https://wowdev.wiki/Main_Page and https://wowdev.wiki/DBCache.bin carry no licence line (their foot links only to a privacy policy, "About wowdev" and "Disclaimers"); https://wowdev.wiki/wowdev:Copyrights does not exist (404); https://wowdev.wiki/wowdev:General_disclaimer names a licence for one thing only: "Expansion icons by Wowpedia, licensed under the Creative Commons Attribution-Share Alike 3.0 Unported license." What we take is the layout of two of the client's cache files, which are facts about the game client's own files; no text of the wiki is copied. | The layout of the client's hotfix cache file (DBCache.bin, version 9: header, entries, the entry states valid / removed / invalid / not public) and the hash by which it names a table. The column widths of a record are not taken from anyone: the build works them out from the tables' own rows. Also the container of the client's WDB cache files (header, then id + length + body per record), recalled, not fetched. | build/client/hotfix.py, notes/hotfix.md, build/cache_read.py, notes/cache-files.md |
| layout | TrinityCore (https://github.com/TrinityCore/TrinityCore) | GPL-2.0 | The field names and their order in the quest, creature and game object query answers (QueryQuestInfoResponse, QueryCreatureResponse, QueryGameObjectResponse), used as labels for the fields of the cache records. Recalled, not fetched; no code or data copied. Where the owner's files differ, the files decided. | build/cache_read.py, notes/cache-files.md |
| layout | TrinityCore (https://github.com/TrinityCore/TrinityCore) | GPL-2.0 | The usual meaning of the client's spell codes named in the column notes of spell_effect, spell_detail and spell_cost (spell effect numbers such as 2 school damage and 6 apply an aura, aura numbers such as 3 periodic damage and 42 proc a spell, power types, school bits, target codes, the spell family numbers), as its SharedDefines.h and SpellAuraDefines.h name them for the original game; and the way the original game's servers read three of the numbers, named as assumptions in the same notes (an amount grows per level from the spell's level up to its MaxLevel, a ProcChance of 101 means "always", the spread of an amount is Variance around its base points). Recalled, not fetched; no code or data copied. Each meaning is marked "the game's usual codes" and none is seen in Forever yet. | build/client/spells.py, schema/spell_detail.json, schema/spell_effect.json, schema/spell_cost.json, build/client/spell_numbers_report.py, notes/client-tables.md |
| layout | TrinityCore (https://github.com/TrinityCore/TrinityCore) | GPL-2.0 | Which of the five stat budgets of RandPropPoints an item slot uses (0 head, chest, legs, shirt, robe, two-hand weapon; 1 shoulder, waist, feet, hands, trinket; 2 neck, wrist, finger, back, shield, held in off hand; 3 one-hand, main-hand and off-hand weapon; 4 bow, gun, crossbow, wand, thrown) and the rule amount = allocation x budget / 10000, as its servers for the later game read them. Recalled, not fetched; no code or data copied. Checked in our build against the original game's stat amounts (cmangos): for every slot with items it is the budget that gives the most exact amounts. Since the second pass of P4-006 also the meaning of two ItemBonus types (2 a stat with its allocation, 5 a name suffix: ITEM_BONUS_STAT, ITEM_BONUS_SUFFIX; and, since its review, 3 quality, 13 an item level that follows the player's level along a curve, 23 an item effect: ITEM_BONUS_QUALITY, ITEM_BONUS_SCALING_STAT_DISTRIBUTION_FIXED, ITEM_BONUS_ITEM_EFFECT_ID, which item_suffix.scaling and .other name) and the item stat codes named in item_suffix.stats (ItemModType: 3 agility, 4 strength, 5 intellect, 6 spirit, 7 stamina, 12 defense, 38 attack power, 41 healing, 42 spell damage, 43 and 46 mana and health every 5 seconds, 45 spell power, 51 to 56 resistances), recalled, not fetched; each agrees with the client's own suffix names that use it. | build/client/suffixes.py, schema/rand_prop_points.json, schema/item_stat.json, schema/item_bonus.json, schema/item_suffix.json, build/client/item_suffix_report.py, reports/item-suffixes.md, notes/client-tables.md |
| method | wowsims/forever (the WoW Forever simulator) (https://github.com/wowsims/forever) | MIT, Copyright (c) 2022 wowsims team (its LICENSE, read from the pinned copy on 2026-12-11 and again on 2026-12-21 at the tag v1.0.110, unchanged) | The lead that WoW Forever's random suffixes are item bonuses: its data reading uses the client tables RandPropPoints, SpellItemEnchantment and ItemBonus and neither ItemRandomProperties nor ItemRandomSuffix (passed on as a pointer for P4-006; the tables themselves are the client's own). Since P4-002 (owner's yes P4-002-D1, 2026-12-11) one copy is on disk to read, never run and never shipped: build/open_fetch.py folder wowsims-forever, pinned to commit d500f7ebbf2848242ab567c536bcdccb9748d1ee (the tag v1.0.110, 2026-12-20; fetched again on 2026-12-21 for P3-093; 9774cb96397cddfccfc6b421bbf4c022c0110050 of 2026-12-11 before), its source text, saved test results, docs and spec presets; licence MIT, 'Copyright (c) 2022 wowsims team', read from its LICENSE file on 2026-12-11, whose README asks for 'a user visible link back to the original project'. Read for Kobold's Club's engine: how it plays a fight, its hit, crit, glancing and resist rules, its stat sums, its paladin model and its hand-supplied numbers (docs/work/kobolds-club/research/wowsims-porting-notes.md in the top folder). Its suffix rule, round(allocation x RandPropPoints / 10000) on ItemBonus lists, was read there and agrees with ours. Under this credit no code or data of it is copied into Kobold DB; the numbers of it loaded into the database since ticket P4-022 are named in its own data credit below. | build/client/suffixes.py, notes/client-tables.md, build/open_fetch.py (the pinned copy), notes/open-sources.md |
| layout | Warcraft Wiki (https://warcraft.wiki.gg) | CC BY-SA 4.0 for the wiki's own text. Read on 2026-11-24, https://warcraft.wiki.gg/wiki/Warcraft_Wiki:Copyrights: "All textual and graphical content on Warcraft Wiki that we may lawfully license is licensed to you under the Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0) license." and "Warcraft content and materials are the intellectual property of Blizzard Entertainment." What we take is the names Blizzard gave its own map types, which are Blizzard's and not the wiki's to license; no text of the wiki is copied. | The names of Blizzard's map types (Enum.UIMapType), from its C_Map API pages. | build/client/world.py |
| layout | QuestieDB (https://github.com/Questie/QuestieDB) | GPLv3, with the Questie team's caveat | The quest, NPC, object and item field names and the order of its correction layers, which the quest build reads and follows. | build/quests/dump_questiedb.lua, build/quests/origins.py, build/quests/make_data.py |
| method | Questie (https://github.com/Questie/Questie) | GPLv3, with the Questie team's caveat | The rules for when a quest is available (Database/QuestieDB.lua), whose meaning Kobold's Candle's Rules.lua follows and this database's quest fields are shaped for. | KoboldDB_Quests/Quests.lua, Kobold's Candle |
| method | CMaNGOS (mangos-classic) (https://github.com/cmangos/mangos-classic) | GPL version 2 or any later version. Read on 2026-11-24: https://raw.githubusercontent.com/cmangos/mangos-classic/master/LICENSE is the "GNU GENERAL PUBLIC LICENSE", "Version 2, June 1991"; its README (https://raw.githubusercontent.com/cmangos/mangos-classic/master/README.md): "either version 2 of the License, or (at your option) any later version." and "World of Warcraft® content and materials mentioned or referenced are copyrighted by Blizzard Entertainment, Inc. or its licensors." The head of the source file the formula is in (src/game/Quests/QuestDef.cpp) says the same. Nothing from it ships. | The quest XP formula (Quest::XPValue), used to cross-check XP in the seed files. Nothing from it ships. | seed/ (seed/README.md) |
| data | CMaNGOS classic-db (https://github.com/cmangos/classic-db) | GPLv3 (README.md and LICENSE.md, read from the raw files on 2026-11-22); the game's own content is excepted (COPYRIGHT.md) | Original-game quest XP, as a cross-check only in the seed files. Nothing from it ships directly. | seed/data/cmangos_classic_horde_all.csv |
| code | QuestieDB (https://github.com/Questie/QuestieDB) | GPLv3, with the Questie team's caveat | Its own offline emulator (emulator/), which the build runs under LuaJIT to load every correction layer by QuestieDB's own code. | build/quests/dump_questiedb.lua |
| code | QuestieDB and Questie (https://github.com/Questie) | GPLv3; licence copies in seed/licenses/ | A small Lua table reader written for an earlier snapshot of the same QuestieDB data, itself derived from the two projects. | seed/scripts/build_forever_csv.py, build/quests/origins.py |
| tool | LuaJIT (Mike Pall) (https://luajit.org) | MIT | Runs QuestieDB's code at build time and the Lua tests. | build.py, tests/lua/ |
| tool | Python and SQLite (https://www.python.org, https://www.sqlite.org) | PSF licence; public domain | The build scripts and the workshop's database file. | build.py, build/, out/kobold.sqlite |
| tool | Playwright (Microsoft) (https://playwright.dev) | Apache-2.0 | Opens the visible browser window the fetch scripts read pages through. | build/quests/fetch_dbc.py, build/quests/fetch_wowhead_quests.py, build/quests/make_reveal.py |
| layout | Polestar (fitzforge) (https://github.com/fitzforge/polestar) | GPL-3.0 | Its map frames (forever-db/data/ui_map.jsonl: where each in-game map lies in world yards), used to turn a spawn point into map percent for the visit lists. | build/open_sources.py, out/coverage.md |
| method | Drop Tables (valcheffnet) (https://github.com/valcheffnet/DropTables) | data and its README CC BY-SA 4.0; code all rights reserved (not used) | Its formula for a drop chance from its counts (lootable / kills * drops / opened), as its data README states it. | build/open_sources.py |
| method | wowsims/forever (the WoW Forever simulator) (https://github.com/wowsims/forever) | MIT, Copyright (c) 2022 wowsims team (its LICENSE, read from the pinned copy on 2026-12-11 and again on 2026-12-21 at the tag v1.0.110, unchanged) | How an item's armour and weapon damage are worked out from the client's tables, read in the pinned copy (tools/database/dbc/item.go GetArmorValue, item_damage.go): a shield's armour from ItemArmorShield; other armour from ItemArmorTotal x ItemArmorQuality x ArmorLocation, rounded half up; the damage table per weapon kind, with the caster tables and the reduced caster share (2/3, 29/39) of the flagged weapons, and the damage range from DPS, speed, spread and quality modifier with its roundings. No code or data copied; our own Python. Checked against the original game's numbers (cmangos), not seen in Forever. | build/client/game_more.py (table item_tooltip), notes/client-tables.md |
| layout | wowdev.wiki (https://wowdev.wiki) | No licence is stated for the wiki's text (read on 2026-11-24, see the entry for DBCache.bin). What is taken is the layout of the game's file store and table files, facts about the game client's own files; no text of the wiki is copied. | The layout of the installed game's file store and table files, as build/client/game_tables.py reads them (P3-058): the CASC store (.build.info, the build config, the encoding and root files, the index files and data archives), BLTE, and the WDC5 table format. | build/client/game_tables.py, build/client/INTEGRATION-client-tables.md, notes/client-tables.md |
| data | wowsims/forever (the WoW Forever simulator) (https://github.com/wowsims/forever) | MIT, Copyright (c) 2022 wowsims team (its LICENSE, read from the pinned copy on 2026-12-11 and again on 2026-12-21 at the tag v1.0.110, unchanged) | Since ticket P4-022 (2026-12-11), numbers the game's files on our disk do not state, read as data from the pinned copy (commit d500f7ebbf2848242ab567c536bcdccb9748d1ee, the tag v1.0.110, since P3-093 on 2026-12-21; 9774cb96397cddfccfc6b421bbf4c022c0110050 of 2026-12-11 before; never run) and loaded into the database, every row naming its file and line and marked "from wowsims, not seen in Forever by us": the level 60 base stats of every class and race (sim/core/base_stats.go ClassBaseStats, RaceOffsets, ClassBaseDodge; sim/core/base_stats_auto_gen.go ExtraClassBaseStats: base mana and crit) -> table class_base; crit per agility and per intellect (base_stats_auto_gen.go CritPerAgiMaxLevel, CritPerIntMaxLevel), dodge per agility (base_stats.go dodgePerAgility), mana per intellect (sim/core/mana.go), health per stamina and armour per agility (sim/core/character.go), and its class files' attack power rules for comparison -> table class_stat_rule; which race and class pairs it knows (sim/core/character_constants.go ClassRaceCapabilities); its own rating constants -> table rating_worth (column wowsims_constant), and its copy of the game table combatratings.txt (assets/db_inputs/basestats/combatratings.txt), which since the P4-022 review only checks the game's own copy (the same table line for line) and stands in for it, marked, where the game's copy is not on disk; the names of the item stat codes (tools/database/dbc/enums.go ItemModType) -> table stat_code. Read in it, not loaded: where the game keeps combatratings.txt (tools/db2tool/tact/fdid.go, file id 1391669: the id our copy is read by), which stat a rating mask bit and an item stat code feed (sim/core/dbcenums/ratings.go, tools/database/dbc/maps.go; to check the column order and stat_code.ratings) and its copies of chancetomeleecritbase.txt and chancetospellcritbase.txt, used only to check class_base. Since P4-008's second pass (2026-12-11), its rule for a caster weapon's spell power and healing (tools/database/dbc/item.go:255-282, the flags in tools/database/dbc/flags.go:206-207, its evidence EV-0112): which ItemSparse Flags_4 bits carry it, which budget column and allocations it takes and how it rounds -> table item_caster_power (the flags, budgets and allocations themselves are the client's). A link back to the project goes with it, as its README asks. | build/client/combat_numbers.py (tables class_base, class_stat_rule, rating_worth, stat_code, item_caster_power), build/client/combat_numbers_report.py, reports/combat-numbers.md, tests/test_kdb_combat_numbers.py, notes/client-tables.md |
| layout | TrinityCore (https://github.com/TrinityCore/TrinityCore) | GPL-2.0 | Since ticket P4-022 (2026-12-11): which combat ratings an item stat code raises (hit rating 31 the melee, ranged and spell hit columns, crit rating 32 the three crit columns, haste rating 36 the three haste columns, resilience 35 both resilience columns, and each single-kind rating its own column; column stat_code.ratings), the meaning of ItemBonus type 27 (a required level that follows the player's level along a curve) and reading a curve as straight lines between its points, as its servers for the later game do. Recalled, not fetched; no code or data copied; not seen in Forever. | build/client/combat_numbers.py, schema/stat_code.json, schema/item_bonus_curve.json, notes/client-tables.md |
| layout | TrinityCore (https://github.com/TrinityCore/TrinityCore) | GPL-2.0 | Since ticket M1-052 (2026-12-13): the usual names of the quest objective type codes EG Link's files leave unnamed (4 currency, 5 learnSpell, 6 minReputation, 7 maxReputation, 8 money, 9 playerKills, 17 haveCurrency, 21 killWithLabel: QuestObjectiveType), and the usual meaning of MapDifficulty.ResetInterval 0 / 1 / 2 (none, daily, weekly). Recalled, not fetched; no code or data copied. | build/quests/objectives.py (table quest_objective), build/client/game_rules.py (table instance_lockout) |
| data | CMaNGOS ClassicDB (https://github.com/cmangos/classic-db) | GPLv3. Spell IDs only. | Compare recipe spell IDs with the original game using spell_template in the pinned ClassicDB dump. | KoboldDB_Crafts (new recipes in Forever) |
| method | wowdev.wiki (https://wowdev.wiki) | No licence stated for the text. No text taken. | Green skill threshold from the midpoint of yellow and grey, as recorded in the workshop plan. | KoboldDB_Crafts |

Licence note, from QuestieDB's and Questie's `LICENSE.md`: they historically had no licence; the
Questie team is fine with others copying the code and data under the GPLv3 terms, but cannot promise
that every historic contributor agrees, and the permission does **not** extend to the Questie name
and logo. Contributions made after 21.10.2026 are GPLv3. Kobold DB is published under the GPLv3
accordingly. The licence copies are in `seed/licenses/`.

World of Warcraft is a trademark of Blizzard Entertainment.
