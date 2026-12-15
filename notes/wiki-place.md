# The Compendium's place pages (M1-043)

`KoboldsCandle/WikiPlace.lua` (the page models, logic only) and `KoboldsCandle/WikiPlaceData.lua` (the reading, logic
only), after the other Wiki page kinds in the `.toc`. Test: `tests/lua/wikiplace_test.lua` (against
`tests/lua/wikiplace_expect.lua`, made by `tools/wikiplace_expect.py` from the HTML prototype's data). Pictures:
`python tools/picture.py compendium-place-zone` (also `-creatures`, `-gather`, `-town`, `-city`, `-atlas`,
`-atlas-chart`, `-bare`, `-loading`, `-nopart`); compare with the prototype's `tools/shots/places_0.png` .. `places_2.png`.

None of it has been seen in game: `docs/work/kobolds-compendium/in-game-checks.md`, "Place pages (M1-043)".

## Ids

- Page kind `place`. The id is the zone's map number (`"m1422"` -> `1422`), or the zone key when the zone has no map
  (`"d2257"`, `"d16597"`). `WikiPlaceData.idOf` is the same rule as `SearchView`'s `SV.placeId`; the test checks
  every zone key, and `keyOf(idOf(k))` gives the same zone back.
- A town is the zone's page with a variant, the town's name: `("place", 1413, "The Crossroads")`.
- 947, 1415 and 1414 open the atlas of that continent; kind `places` is the section's own page (Eastern Kingdoms).
- Every map number a creature, object or named place stands on opens a page (fix round 2026-12-13, tested by a sweep
  of the Quests part's spawns and the Compendium part's creatures and places):
  - a zone key's number (`2257`, `16544`: spawns name the `d` zones so) is that zone (`PD.keyOf`);
  - a dungeon floor's ui map (Dire Maul 235 to 240, Blackrock Depths 243, Gnomeregan 229 ...) is its dungeon's page:
    `PD.dungeonOf` reads the Maps part's painted floors (each floor's `ui`), and the `place` kind's `redirect` makes
    `Wiki.open("place", 235)` open `("dungeon", "m234")` (an additive hook in Wiki.lua); `WPl.build(235)` answers the
    dungeon's page too;
  - a map no zone record names that something stands on (Deadwind Pass 1430, the honour halls 2917 / 2918, 1464,
    2665) is a bare record `{ key = "m1430", map, kind = "zone", quests = {}, bare = true }`, its name the game's own
    (`env.mapInfo`), else "Map 1430"; its page is the zone page from what the parts hold.
  - Not a page: the World part's fishing lines name 10 waters by AREA id (38, 44, 357, 382, 445, 448, 454, 456, 598,
    1578), not by ui map as its reader says; nothing shipped names an area. Item pages link them; reported to Kobold DB.
- A zone `Model.placeHidden` hides (the closed raids) is `Wiki.HIDDEN`, "Not known to be in WoW Forever".

## What fills each block

| Block | From | Missing in the shipped data (drawn "no data yet") |
|---|---|---|
| Levels ~ | 15th to 85th percentile of the minimum levels of the zone's hostile creatures, at least 5, rank 0 or 1, levels 2 to 62; never for the six cities (the prototype's export rule). Else (a city, a small zone, a zone with no map) the 15th to 85th percentile of its quests' levels: the Quests part's zone list less hidden and "not in the game yet" quests, level above 0 (the prototype's page, places.js levels(): Stormwind City ~ 20 to 60, Orgrimmar ~ 33 to 60, Deeprun Tram ~ 12). The level index works the quest ranges out in a second sliced part (`PD.QUEST_SLICE` zones a slice) | a zone with neither (Hyjal Summit) |
| Side (zone, place) | - | shipped since the part's fourth round (`area`/`areasIn`): see "Areas" below |
| Area level, Level column | - | same |
| Neighbours | not shown: the prototype has no row and the data has no adjacency (map rectangles overlap too loosely: The Barrens would list Feralas) | |
| Places tab, towns | the quest hub texts (`KoboldDB.hubs`), the Compendium part's named places, the flight points; merged by name. `PD.NOT_TOWNS` leaves out "Under Attack" (the Scourge invasion points: a world event's places, shipped as plain named places in 4 zones by the data of 2026-12-13d) | the prototype's longer area list |
| Quests | `Q.zone(key).quests`, "not in the game yet" left out, same-named ones through `Model.taggedName`, grouped by side | |
| Creatures / People (split for the player's side: "Who is to whom" below) | a sliced scan of the Quests part's creatures with a spawn on the map, plus the Compendium part's creatures named only (no level, side from the part's kind record). A name-only creature whose one point lies off every explored piece of the map (`KoboldDB.reveal`, the 1002 x 668 canvas: every Quests-part point on Durotar lies on them) is left out (`PD.onLand`): the part puts about 115 creatures on Durotar, 63 of them off its land (The Barrens'); a city has no pieces and keeps its name-only creatures | levels and flags of the name-only ones |
| Gathering | the Compendium part's `nodesIn(map)`, skill from `objectLock` (~), the items from `node(object)`; fishing per map | everything, without the part |
| Flight points | `KoboldDB.flightPoints(map)`; routes `flightRoutes` (cost, yards), times `flightTimes` (C, the part) | times, without the part |
| Dungeons | the entrances of non-zone kinds whose door is on this map, hidden ones left out; battlegrounds plain text | |
| Who is here (town) | creatures and objects whose nearest named place (the part's `near` / `nearObject`) is one of the town's; else, for a hub or flight point, the prototype's rough rule: a spawn within 4 percent of the town's marks | mailboxes (no object in the data) |
| Services | npc flags of the People (the player's side's: an Alliance camp's flight master is no Horde service): flight master 8, vendor 4, trainer 16, innkeeper 128, banker 256, repairs 16384; one row a service in that order, the names joined (the prototype's svc()). A box row holds one link: a service one person gives links that person; a shared one's names are plain (each is a link in Who is here) | flags of the part's name-only people: Chillwind Camp's and Ratchet's flight masters do not show |

## Who is to whom (2026-12-14, the owner's Undercity report; the fix round after its review)

The owner saw Undercity's own people listed as monsters (Horde, "Monsters 116"). 114 of them were creatures the Quests
part lacks, named by the Compendium part with no side (2,873 of the part's 2,930 such creatures have none; 1,538 no
kind record). The review of the first fix (`docs/work/kobolds-compendium/research/own-window/review-monsters.md`)
found about 91 wrong names in 1,880; the coordinator's rulings ("a wrong name is worse than a missing one; guess
less") are the rule now. One rule, `WikiPlaceData.standing(row, side)` (the shelf, the zone tabs, a town's Who is
here and the creature page use it):

> 1. The side the data states is used as it is: the quest data's side (none there: hostile to both), the database's
>    side fix, its kind side, a trainer's side.
> 2. What YOUR side saw in Forever beats it: friendly (5 and up) or attackable (below 4). Neutral (4) decides
>    nothing, except that a neutral creature that serves players is an NPC. A sighting by one side says nothing of
>    the other: for the other side it stays not known.
> 3. A creature with no side in the data gets a guess, "~", in this order: in a capital, the capital's side; a
>    service (it serves players): the zone's side, else both; a kill list or kill XP on a creature named like a guard
>    (`PD.GUARD_WORDS`) in a one-side zone: that zone's side (a kill says who fights it, not who it serves); a kill
>    list or kill XP on anything else but a person standing at a town: hostile. Else none: "side not known", left
>    out, never a monster for that alone. No zone guess outside the capitals. Critters, pets and totems get none.
> 4. A creature the quest data lists with no side, in a capital, serving nobody, with no kill list (the riding mounts
>    on show) is no monster (`row.display`), left out.
> Monsters are what your side can attack that are nobody's people. The other side's people are attackable but never
> listed among the monsters: counted on the shelf, listed last under People on the zone page and a town's Who is
> here, their side first under What they do.

- Service flags read (QuestieDB's npcFlags enum, `src/corrections/enum/expansions.lua`, every one but gossip 1):
  quest giver 2, vendor 4, flight master 8, trainer 16, spirit healer 32, spirit guide 64, innkeeper 128, banker
  256, petitioner 512, tabard designer 1024, battlemaster 2048, auctioneer 4096, stable master 8192, repairs 16384
  (`PD.ROLE_FLAGS`). A creature the Compendium part names has no flags and no title: its role comes from the part's
  `questsOf` / `sellsBy` / `serviceInfo`, Crafts' `trainer`, and the words its name begins with (`PD.ROLE_NAMES`:
  Auctioneer, Banker, Innkeeper, Stable Master, Battlemaster, Spirit Healer, Flight / Gryphon / Wind Rider /
  Hippogryph Master, Bat Handler; marked "~").
- Fields of a scan row: at once (`enrich`) `role` from the flags or a battlemaster, `critter`, `kind`,
  `reactSide` / `react`; in the scan's own slices (`enrichMore`, `PD.ENRICH` = 30 rows a step) `does`, the
  serviceInfo side, `sideGuess` ("A" | "H" | "AH" | "none") with `sideHow` ("city" | "role" | "guard" | "kills"),
  `display`. `person` is kept for old readers: `standing(row, nil) == "friend"`.
- `PD.sideOfRow(row)` -> side, guessed; `PD.standing(row, side)` -> standing, guessed, seen; `PD.split(rows, side)`
  -> { foe, theirs, friend (with a role), folk (friendly with no role, a critter, a mount on show), unknown };
  `PD.whoSplit(rows, side)` -> people (friend, folk, unknown, then theirs), monsters (foe), the count of theirs.
  `PD.here` / `PD.areaHere` take the side (kept per side). A town's Services read its people, both sides (review
  SF8: kept side-free, the side in the row).
- Friendly to (`WPl.friendly`): "Alliance", "Horde", "both sides", "hostile", "~ " before a guess, nil ("no data
  yet"); when your side's sighting decided the list it says so: "Horde (seen)", "hostile (seen)" (review SF6).
- The creature page (WikiCreature): a creature the Compendium part names with no side gets the lists' row
  (`PD.rowFor(id)`) and its guess (`WC.sideOf` -> side, guessed; Reaction "friendly ~" / "not friendly ~"); with no
  guess it is tagged "Creature", Reaction "no data yet", no monster blocks.
- The work of a scan step is counted (wikiplace_test 3d): at most 400 part calls (the area index in slices of
  `PD.AREA_SLICE` = 200, the zone's side and towns, then the records, then the lookups); 385 at worst over the 81
  maps, was 1,589 in Stormwind's first step.
- The answer key (wikiplace_test 3c): 93 named creatures written by hand with the list each lands in for the Horde,
  the Alliance and a side not known, every name the review listed among them.
- Numbers: `notes/hub-shelf-data.md`, "Monsters and NPCs by side". Not seen in game.

## Memory and time

- A zone's creature scan is sliced (`PD.SLICE` = 600 records looked at a slice, a plain `find` of the map in the
  spawn field); the last 2 zones are kept (`PD.KEEP`). The Barrens: 12 slices, about 6 ms, about 0.4 MB kept.
- The atlas needs every zone's level range: `PD.levelIndex()`, one sliced pass over every creature (`PD.INDEX_SLICE`
  = 250), kept once built. About 28 slices, 20 ms.
- Pages open at once and fill through `Wiki.wait` / `Wiki.refresh`; leaving a page cancels its scan (`S.cancel`), and
  a cancelled scan steps no further. `PD.free()` runs 30 s after the Compendium closes.

## Differences from the prototype

- The atlas: "Zones by level" is a list, not bars: the prototype's rows in its order (first level, last level, name),
  grouped by the band of ten levels each starts in, with the range marked ~ (no side letter: not shipped). The title
  is the continent's name ("Places" only on the section's own page) so the crumbs do not read "Places > Places".
- The atlas map: one mark a zone at the middle of the zone's own map put on the continent (the game's map rectangles,
  `KoboldDB.mapWorld` / `worldMap`, not the prototype's hand-placed spots); its name and range show on HOVER ONLY
  (WikiPage's `markTips`, an additive hover over each square `WikiMap.thumb` draws; a click opens the zone). Drawn
  on their points the labels pile up (a city stands inside its zone; the continent fills a third of the map's
  width), and no label is moved aside by a guessed width. Not drawn (WikiMap's marks are one kind, a red square):
  the flight points by side, the dungeon diamonds with their names, the layer toggles. What they need: marks with a
  kind (dot / diamond / pill), a colour, and a name anchored beside the mark on a side the caller gives.
- The zone panel: the zone the player stands in (`env.map`) when it is on the continent, in place of the continent's
  counts, as the prototype's selected zone; no zone picker (a picker row cannot hold 26 zones).
- Places tab: see "Areas" below (Level and Side from the part's areas since its fourth round).

## Areas (the part's fourth round, wired 2026-12-13)

- `PD.zoneArea(key)`: a zone's area. A `d<id>` key is the area id; else the parentless area of the same name, the one
  on the zone's own map winning (instance map, then continent 0/1, then most children). `PD.zoneSide` (side, or
  "neither"; nil without areas), `PD.subAreas` (descendants), `PD.subArea(key, name)`.
- Zone page: info box and atlas Side (`WPl.sideText`, the prototype's: "neither" when the files give none); Places tab
  rows are the zone's sub-areas (Level = area level, Side blank when none, as the prototype) merged with the towns of
  the same name (also "The " + name), sorted by level then name.
- Town page: a sub-area alone is a page too (Goldshire, Valley of Trials, Hearthglen): Inside, Area level, Side.
  Side is the prototype's `sideText(a.side)`: "neither" when the area has no side (fix round of the wiring review; it
  said "no data yet"), "no data yet" only without the area.
- A town the data has no hub or placed named place for: the part's `areaPeople(area)` (`PD.areaHere`, how "area") and
  `areaPoint(area)` (`PD.areaPoint`: Stands at and the box's map) when shipped (part 2026121307: Goldshire 32 people at
  42.4, 66.6; Valley of Trials and Hearthglen have no marker). Without them, as the prototype's townPage: Who is here
  "no data yet" (an empty list's line), no Quests given here, Services and Stands at "no data yet"; the Places tab lists
  it as the prototype does (Where "no data yet", nothing under Has).
- Without the call (old part): no Side / Area level ("no data yet"), Places tab sorted by name as before.
- Fifth round (data 2026121308): the moved data, re-pinned in wikiplace_test: Orgrimmar m1454 has 101 quests (936
  "Assisting Arch Druid Runetotem" ships); the part's PlaceMap files no name-only creature off Durotar's land any more
  (its Barrens creatures moved to The Barrens: `off == 0`, was 30 or more). `areaPoint` / `areaPeople` are read as
  wired in the fourth round; nothing to change.
- `fresh()`: every kept list (named places, towns, areas, scans, and the ready level index: `PD.reset`) is dropped when
  `NS.WikiData.stale` says the data changed (the part loads late, on demand): the "cached before the part loaded" bug.
- The zone map in the off-game picture is the stand-in's blank tile grid; the game draws its own art.
