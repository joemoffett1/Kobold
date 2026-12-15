# Notice

Kobold's Candle is free software under the GNU General Public License, version 3 (see `LICENSE`). It is
not made or endorsed by the Questie team, Wowhead or Blizzard Entertainment. It does not use the Questie name
or logo as its own.

## Quest data: QuestieDB and Questie

The quest, NPC, object and item data Kobold's Candle reads is a snapshot of **QuestieDB**'s WoW Forever data.
Since 2026-11-17 it is shipped in the Kobold DB data addon (`KoboldDB`, `KoboldDB_Quests`) and converted by the
scripts of the Kobold DB workshop (`kobold-db`, GPLv3), which carries these same credits.

| Project | Repository | Commit used | What is used |
|---|---|---|---|
| QuestieDB | <https://github.com/Questie/QuestieDB> | `e1652ce62113c152da682baf2d6fb85f1396bcfb` (2026-11-16) | `data/Forever/*`, the Forever correction layers in `src/corrections/Forever/`, the enums in `src/corrections/enum/`, `src/meta/*`, `support/Forever/` (zone maps, dungeons, quest XP). The workshop's `build/quests/dump_questiedb.lua` loads them through QuestieDB's own offline emulator (`emulator/`). |
| Questie | <https://github.com/Questie/Questie> | `d0fe9218e9eb161d430841824a0fd1a20d44c371` (2026-11-16) | `Database/Corrections/QuestieQuestBlacklist.lua` (quests left out), `Localization/lookups/lookupZones.lua` and `lookupQuestCategories.lua` (English zone and category names), and the availability rules of `Database/QuestieDB.lua` (`QuestieDB.IsDoable`, `IsPreQuestGroupFulfilled`, `IsPreQuestSingleFulfilled`), whose meaning `KoboldsCandle/Rules.lua` follows. |

The exact commits of the last build are in the workshop's `sources/VERSIONS.json` and in the data itself
(`DB.meta`). The workshop's `build/quests/setup_sources.py` fetches them.

Licence note, from both projects' `LICENSE.md`: they historically had no licence; the Questie team is fine
with others copying the code and data under the GPLv3 terms, but cannot promise that every historic contributor
agrees, and the permission does **not** extend to the Questie name and logo. Contributions made after
21.10.2026 are GPLv3. Kobold's Candle is published under the GPLv3 accordingly, and credits both projects here.

The workshop's `build/quests/origins.py` and its seed files reuse a small Lua table parser written for an earlier snapshot of the same
QuestieDB data (`seed/scripts/build_forever_csv.py`, `seed/`), itself derived from the GPLv3 projects above; the
seed's own licence copies are in `seed/licenses/`.

## Reward facts: Wowhead

Reward items, money, XP where QuestieDB has none, reputation gains and quest type tags come from Wowhead's
WoW Forever quest pages (<https://www.wowhead.com/forever/quests>), read off-game by
the workshop's `build/quests/fetch_wowhead_quests.py`. Only facts are kept (its `wowhead/quests.json`); no description, dialogue or user
text is saved.

## Escort routes: CMaNGOS classic-db

The path Candle draws for an escort quest is the walk of the escorted person as the **CMaNGOS classic-db**
(<https://github.com/cmangos/classic-db>, GPLv3, commit `13e933726f386399d9820138fbd1123e7cda86c8`) holds it for
the original game: positions only, no name and no text. The Kobold DB workshop ties each walk to its quest and
ships it in the data addon (`KoboldDB_Quests/DataEscorts.lua`); its `NOTICE.md` carries the same credit with the
licence as read. The routes have not been compared with WoW Forever.

## Map pieces: the game client's own tables

The map reveal table (`KoboldDB/DataMaps.lua`, in the data addon) is built from the WoW Forever client's map tables
(`WorldMapOverlay`, `WorldMapOverlayTile`, `UiMapArt`, `UiMapXMapArt`, build 1.60.1.70938) as published by
<https://wago.tools>. No map pictures are shipped: the addon draws the game's own textures.

## Dungeon map layouts: TerrainWorldMap

For the dungeons new in WoW Forever the game has no map picture. Candle puts their maps together from the
minimap's own pieces in the player's client. Where each piece sits is from the layout data of **TerrainWorldMap**
(<https://github.com/Dramacydal/TerrainWorldMap>, MIT licence, Copyright (c) 2026 Dramacydal, commit
`f4634d1cd579ef102feb4d7fd7cb67ace719bb99`; TerrainWorldMap started life as Yatlas, by Boo Diddly). Which piece
files exist is the game client's own table (`WMOMinimapTexture`, as published by <https://wago.tools>). The Kobold
DB workshop reads the layout at build time only, checks every piece against the client's table and ships the
result in the optional data folder `KoboldDB_Maps`; its `NOTICE.md` carries the same credit with the licence as
read. None of TerrainWorldMap's code or pictures is used, and no map picture is shipped.

## The detailed map and caves: OpenMap

Zoomed in, Candle's map draws the game's own minimap pictures of the ground, and close to a cave the cave's own
pictures or the map the game painted of it. All of those pictures are in the player's own game; none is shipped.
Which picture is which ground square, where each cave picture sits (its centre, size, turn and crop) and which
twelve tiles make a painted cave map are from the data tables of **OpenMap**
(<https://github.com/openmap-world/openmap>, MIT licence, Copyright (c) 2026 OpenMap contributors, commit
`6c2299f6e1f9bdce1bbd92145f84a05b0c6c05a7`, the tag v0.8.13: `OpenMap/Data/Forever/Minimap.lua`,
`CaveMinimap.lua`, `Caves.lua`). Its licence covers its code, data tables and tools and not its own textures:
none of OpenMap's pictures or code is used, and an entry that points at one of its own pictures is left out.
A ground square ships only where TerrainWorldMap's list (above) names the same file; every cave picture is
checked against the game client's own table (`WMOMinimapTexture`, as published by <https://wago.tools>). The
Kobold DB workshop reads the tables at build time and ships the result in the optional data folder
`KoboldDB_Maps`; its `NOTICE.md` carries the same credit with the licence as read. The way a cave picture is
drawn (two wrap words, a smooth filter, a turn, a crop outside the picture) and the limit of 64 ground pieces at
a time follow what OpenMap does; no code was copied.

## Boss places in the new dungeons: Efficient Games (EG Link)

The boss marks on the maps of six dungeons new in WoW Forever say where other players met each boss. Those
places are **data from Efficient Games** (<https://efficient.games>), licensed under CC BY 4.0
(<https://creativecommons.org/licenses/by/4.0/>), from the output of its EG Link addon
(<https://github.com/JIVESCORP/eg-link-output-wowf>, commit `1bf749ba19be7e699822d6587db0cb85b1b0bc3b`): where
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
  `d0fe9218e9eb161d430841824a0fd1a20d44c371`). Not seen in game: that these boxes fit WoW Forever's pictures.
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

## Game API

The client calls Kobold's Candle uses were checked against Blizzard's own interface source for WoW Forever
(<https://github.com/Gethe/wow-ui-source>, branch `forever`). World of Warcraft is a trademark of Blizzard
Entertainment.
