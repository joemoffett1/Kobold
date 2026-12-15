# The dungeon's map in a dungeon (wave B, DUNGEON), 2026-11-20

**M1-055 (2026-12-13):** the probe half of `Dungeon.lua` is removed: `/candle dungeon` (the look), `dungeon status`, `dungeon watch on|off`, `dungeon art [show|mini|hide]` and their saved record `collect.survey.dungeon` (dropped at load). The dungeon map, `dungeon turn | piece | hide | show` and `Dungeon.mapLine()` stay; `/candle dungeon` alone now gives the usage.

The owner, 2026-11-20: "I can't see the dungeon map in dungeons. I would also like to be able to see my characters
location in a dungeon map but thats actually not currently a base feature this would be an enhancement."

Built in `_agents/b/dungeon/kebolds-candle`; **nothing seen in game**, off-game tests only. New file
`KoboldsCandle/Dungeon.lua` (last in the `.toc`): **the game must be restarted.**

Nobody knows what Forever answers inside an instance. So the file is first a probe the owner runs once in a dungeon,
then the code that uses whatever answers.

## Commands

```
/candle dungeon              look now: every call below, saved; then the plain answers
/candle dungeon status       the plain answers from what is saved (no new look)
/candle dungeon watch on     log every zone event of this session (200 entries at most), until watch off or /reload
/candle dungeon watch off
```

The answers, in plain words: is there a map for this instance (with a picture?), how many floors, does the client
give a position inside, does facing answer (and speed), do sub-zone names change as you move (from the watch), and
what Candle's window can show here.

## What the probe asks (each behind `type()` and `pcall`; a missing call is saved as missing)

`IsInInstance()`, `GetInstanceInfo()`, `C_Map.GetBestMapForUnit("player")`, `C_Map.GetMapInfo` of it (name, type,
parent, flags), `C_Map.GetMapArtLayers` / `GetMapArtLayerTextures(map, 1)` (size, tile count), `C_Map.GetMapArtID`,
`C_Map.GetMapGroupID` and `C_Map.GetMapGroupMembersInfo` (floors, each floor's art), `C_Map.GetPlayerMapPosition(map,
"player")` and `(map, "party1")` (position only, no name), `UnitPosition("player")`, `GetPlayerFacing()`,
`GetUnitSpeed("player")`, `GetSubZoneText()`, `GetMinimapZoneText()`, `GetRealZoneText()`, `GetZoneText()`;
`C_Map.GetWorldPosFromMapPos` when a map position answered, `C_Map.GetMapPosFromWorldPos` when `UnitPosition` answered
(through `CreateVector2D`). The watch logs, per `ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ZONE_CHANGED_NEW_AREA`,
`PLAYER_ENTERING_WORLD`: the four zone texts, the best map, inside or not, whether a position / `UnitPosition` /
facing answered at that moment, the speed, and the area Candle would name. A map or floor change that `here()` sees
with no zone event is logged too ("map changed (no event)"): it tells whether a floor change comes with an event.

Saved under `KoboldsCandleDB.collect.survey.dungeon` (shape at the top of `Dungeon.lua`): the newest 10 looks and the
watch's list. `/candle survey` rewrites `collect.survey` whole and keeps only `map`; `Dungeon.lua` puts its record
back on `PLAYER_LOGOUT` (before the file is written, `/reload` included) and on its next look. Its lines are saved
under `collect.said` as every command's are.

## Review fixes (2026-11-20, `notes/review-wave-b.md` M9, M10)

- **M9**: each `watch on` raises `watch.seq`; every watch entry carries it (`s`) and the instance it was in (`iid`,
  `iname`, from `GetInstanceInfo`). "Do sub-zone names change as you move?" and the watch line count only the latest
  watch, and inside it only the instance of its latest entry inside; the rest is named ("N entries of earlier
  watches or other instances not counted (still saved)"). Entries saved before this fix carry no `s` and are never
  counted.
- **M10**: the look asks `C_Map.GetMapPosFromWorldPos` with both orders of `UnitPosition`'s two values
  (`mapFromWorld` = (second, first) as before, `mapFromWorldAlt` = (first, second)) and records which gave a point
  inside 0..1 (`mapFromWorldOrder` = "first, second" | "second, first" | "both" | "neither"); the status says it.
  This also settles the convention `MiniMarks.lua` assumes for `GetWorldPosFromMapPos` (world x = UnitPosition's
  first value): ask the owner for `/candle dungeon` once inside with a position.

## What uses the answers

- `NS.Dungeon.here()` (wave B contract): `{ map, name, floors = { { map, name, art } }, floor, kind, instanceID }`
  when the character is in an instance AND the client gives a best map WITH art; nil otherwise. Floors come from the
  map group sorted by `relativeHeightIndex`; no group = one floor. Cached; stale after a zone event or 2 s, worked out
  only when asked (no per-frame work). `NS.Dungeon.onChange(fn)` is called when the map or floor differs.
- `NS.Dungeon.area()`: the sub-zone text, else the minimap's zone text, inside an instance, when it is not just the
  instance's (or the floor's) own name; nil otherwise.
- The layer `dungeon` through `NS.Window.mapLayer` (MAPWIN's): the character's own marker is the window's
  (`Win.placeYou` already draws it wherever `C_Map.GetPlayerMapPosition` answers on the map shown), so the layer is
  the fallback only: on the instance map, when no position answers, a caption "You are in: Mast Room" at the map's
  top; on another floor of the group, "You are on another floor: <floor> (<area>)". Nothing when the game names no
  area. **No guessed arrow, no dead reckoning from speed and facing** (it drifts; the owner does not want it).
  Without `NS.Window.mapLayer` nothing is drawn and nothing fails. Picture: `python tools/picture.py dungeon-caption`.

## Request to the data workshop (kobold-db), for a later build

What would let Candle light up the room the character is in, and pick floors, without asking the client:

1. **Floors per instance**: for every dungeon and raid zone record, the list of its floor maps (uiMapID, the game's
   floor name, height order). Today a zone record has one `map`; Dire Maul (234 to 237) and Blackrock Depths
   (242, 243) appear as separate records with the same name, so the floors are only implied. A field such as
   `floors = { { map, name } }` on the first record, and the others pointing to it, would do.
2. **Named areas per floor**: the sub-zone names the game shows inside each instance (AreaTable rows whose parent is
   the instance's area), each with its region on the floor's map in 0..1 coordinates (a rectangle or a polygon), so
   that `NS.Dungeon.area()`'s name can be drawn as a lit region. The owner's watch log (`collect.survey.dungeon.watch`)
   gives names seen in game for the dungeons he walks; positions come only if the client answers them.
3. **Instance id to zone key**: `GetInstanceInfo()`'s 8th value (the instance's map id) for every dungeon zone record,
   so the window can find the record even when `C_Map.GetBestMapForUnit` gives nothing.
4. Whether Forever changed any instance's floors or names (Wowhead's Forever zone pages, then the game).

## Assumptions (none seen on Forever)

1. `IsInInstance()` returns (inInstance, instanceType); `GetInstanceInfo()` returns name, instanceType, difficultyID,
   difficultyName, maxPlayers, dynamicDifficulty, isDynamic, instanceID (8th), instanceGroupSize, LfgDungeonID.
2. `C_Map.GetMapGroupMembersInfo` entries carry `mapID`, `relativeHeightIndex`, `name`.
3. `UnitPosition` returns y first, then x, z, instance id; `GetMapPosFromWorldPos(continentID, vector, uiMapID)`.
4. A position of (0, 0) means "none", as `Win.playerOn` already assumes.
5. `PLAYER_LOGOUT` fires before the saved file is written on `/reload` and logout.
6. A sub-zone text equal to the instance's or the floor's own name is not an area.
7. A floor change may come with no zone event: `here()` is worked out again after 2 s when asked.

## The dungeons' own map tiles in the window (2026-11-20 evening; off-game only, NOT seen in game; `/reload`)

After `/candle dungeon art` ("Maps look good", PLAN 7): the window draws the 26 original dungeons and raids from the
client's own files, `Interface\WorldMap\<Folder>\<Folder><floor>_<1..12>`, by path. No picture is shipped. Design of
the map widget: `notes/window.md` section 16.

**Which dungeon.** Each `Dungeon.ART` entry gained `id` (the instance id, `GetInstanceInfo()`'s 8th value) and `zones`
(Candle's zone keys for it, the one with the quests first). Instance ids from the client's own Map table
(`kobold-db/sources/dbc/Map.csv`, build 1.60.1.70938; `dungeon_mock` reads the CSV and checks each id's name and
InstanceType 1 or 2); zone keys checked against KoboldDB's zone records of kind dungeon / raid (`dungeon_mock`: every
key is such a record with the art's name, the first has the most quests, and every dungeon / raid record of the data
is tied to an art or listed as having none).

| key | instance id | zone keys | | key | instance id | zone keys |
|---|---|---|---|---|---|---|
| ragefire | 389 | m213 | | depths | 230 | m242 |
| wailing | 43 | m279 | | spire | 229 | m253 |
| deadmines | 36 | m291 | | diremaul | 429 | m234 |
| shadowfang | 33 | m310 | | stratholme | 329 | m317 |
| blackfathom | 48 | m221 | | scholomance | 289 | m306 |
| stockade | 34 | m225 | | moltencore | 409 | m232 |
| gnomeregan | 90 | m226 | | onyxia | 249 | m248 |
| kraul | 47 | m301 | | blackwing | 469 | m287 |
| monastery | 189 | m302 | | zulgurub | 309 | m233 |
| downs | 129 | m300 | | ruins | 509 | m247 |
| uldaman | 70 | m230 | | ahnqiraj | 531 | m320 |
| zulfarrak | 209 | m219 | | naxxramas | 533 and 2921 | m166 |
| maraudon | 349 | m280 | | temple | 109 | m220 |

Map.csv has a second Naxxramas, 2921 (InstanceType 1): it draws the same art. Dungeon and raid zones with no art:
d16544 City of Dalaran, d16611 Ruins of Lordaeron, d16732 Excavation Site: Wetlands, d16919 The Hall of Thanes and
the 19 instances of kobold-db's `seed/instances.txt`.

Since P2-040 (2026-11-22) the data has ONE zone record per instance (the second records m243, m235, m236, m237 and
d1477 are gone), so each art has one zone key. The Deeprun Tram (d2257) is a plain zone and the three battlegrounds
(m1459 / m1460 / m1461) are kind `battleground`: neither is a dungeon or raid zone any more.

**Calls** (`Dungeon.lua`, the art section after the command's helpers):
- `Dungeon.artHere()` -> `{ key, name, folder, floors = n, floor = 1, zoneKey, instanceID, inside = true }` | nil: in
  an instance whose id is in `ART_BY_ID` and whose floor 1 tiles (1 and 12) the client knows (`artTest`). `artWhy` says
  why not.
- `Dungeon.artFor(zoneKey)` -> the same facts for one of Candle's zones (any of the dungeon's keys) | nil.
- `Dungeon.artMap(key, floor [, zoneKey])` -> what CandleMap draws: `{ art, name, zoneKey, floor, floors, file, tiles =
  { 12 paths }, w = 1002, h = 668 }` | nil (no such floor, or its tile 1 or 12 not known: nothing drawn, no green
  squares).
- File tests are kept for the session per path (`artAsked` counts them) and asked again when the client's two test
  calls are other functions.
- `Dungeon.mapLine()`: "map in use: ..." (the game's own map / the client's tiles / none, and why), printed by
  `/candle dungeon status` and `/candle view`.
- `Dungeon.here()` keeps its contract (a real client map, never on Forever); the window asks `here()` first, then
  `artHere()`.

**Caption.** On an art map (`ctx.art`), inside that dungeon: "You are inside The Deadmines.\nThe game gives no position
here: pick the floor you are on." (one floor: "... no position here."), hung from the map's FOOT (the floor and zoom
chips are at its top); inside another art dungeon, or on a zone's map inside one: "You are inside <art name>, a
dungeon.\nThis map is not where you are."; inside an instance with no art: today's caption word for word; outside:
none.

**Assumptions (not in PLAN.md):** that a zone event (`ZONE_CHANGED_NEW_AREA`) comes on entering and leaving an
instance (the fresh open asks anyway); that `GetInstanceInfo()`'s 8th value on Forever is the Map.csv ID for the
original dungeons as it was for Ruins of Lordaeron (2999); that the two file tests answer the same for every tile of a
floor as for tiles 1 and 12; that floor numbers in the file names follow the dungeon's own floor order; that the
zone records' entrances are right on Forever.

## Maps for the dungeons new in Forever, from the minimap's own pieces (P2-030, 2026-11-22; NOT seen in game)

The nine dungeons new in Forever have no map picture in the client, so `Dungeon.ART` cannot hold them. Their maps
are put together from the minimap's own pieces. The data is the optional folder `KoboldDB_Maps` of the data addon
(`KoboldDB.dungeonTiles`, kobold-db `notes/dungeon-tiles.md`): per dungeon a box in yards and a list of pieces,
each with the client's file number, its centre, its size, 0 to 3 quarter turns, a left-over turn and a draw level.
The layout is TerrainWorldMap's (MIT, credited in `NOTICE.md`); every piece is a row of the client's own table.

**Installing.** A fourth folder, `KoboldDB_Maps`, beside `KoboldDB`, `KoboldDB_Quests` and `KoboldsCandle`, and a
changed `.toc` (`## OptionalDeps: KoboldDB_Maps`): **restart the game**. Without the folder Candle is as before.

| Dungeon | Zone key | Instance | Pieces | What to expect |
|---|---|---|---|---|
| The Hall of Thanes | d16919 | 3065 | 45 | a whole map; no piece needs a turning call: **look at this one first** |
| Alcaz Prison | d16620 | 2994 | 30 | a whole map; no turning call either |
| Blackmaw Hold | d16554 | 2974 | 49 | caves and halls; 23 pieces turned by an angle; 25 ground pieces missing |
| The Drowned City | d16550 | 2970 | 18 | a few buildings and a cave on an empty box; 24 ground pieces missing |
| The Shaper's Terrace | d16667 | 3001 | 46 | buildings and caves scattered over 1.6 km; 12 ground pieces missing |
| Krol'dok Stronghold | d16842 | 3039 | 63 | buildings scattered over 2 km; 12 ground pieces missing |
| City of Dalaran | d16544 | 2959 | 356 | small buildings scattered over 2.9 km; 25 ground pieces missing |
| Ruins of Lordaeron | d16611 | 2999 | 0 | no map: "No map can be drawn for Ruins of Lordaeron: it is an outdoor place, and the pieces of its ground are not in Candle's data." |
| Excavation Site: Wetlands | d16732 | 2998 | 0 | the same sentence with its name |

The ground pieces are in no table of the game's that the workshop holds, so they are not shipped; decision
P3-028-D2 asks the owner whether to ship them unchecked.

**Calls** (`Dungeon.lua`, the section before `infoOf`):
- `Dungeon.piecesFor(zone key | instance id)` -> the data's record | nil (no folder, no entry, a reader that raises).
- `Dungeon.artFor(zoneKey)` now also answers for a new dungeon that can be drawn: `{ key = "t3065", name, floors =
  1, zoneKey, instanceID, pieces = n }`. `Dungeon.artMap("t3065")` -> `{ art, name, zoneKey, floor = 1, floors = 1,
  tiles = {}, pieces = { { file, x, y, w, h, coords, rot, level } }, w, h, sense }`; `Dungeon.artHere()` answers
  inside one. The window needed no change for these: an art key is an art key.
- `Dungeon.piecesWhy(zoneKey)` -> the plain words when the dungeon has an entry and no map can be drawn; the
  window hands it to `CandleMap` (`opts.why`), which shows it in place of "No map for X."
- `Dungeon.piecesProbe(file)`: a texture of Candle's own (made once, used again): `SetTexture(number)` (raises or
  answers false = refused), `SetTexCoord` with eight numbers, `SetRotation`. Refused: the reason is said, nothing
  is drawn. No `SetRotation`: the dungeons with turned pieces say so, the two without are drawn. **Only a "yes" is
  kept for the session** (review fix 2026-11-24). A "no" is kept for that one file number only: the dungeon whose
  first piece was refused keeps its sentence, and the next dungeon is asked with its own first piece. Before, one
  refused piece made all seven say "did not take a map piece by its file number" until `/reload`.
- `CandleMap`: an art with `pieces` is drawn piece by piece (pool `room`): `SetTexture(file number)`, centred at
  the data's place, then **`SetRotation` for the left-over turn FIRST and `SetTexCoord` for the quarter turn
  LAST** (review fix 2026-11-24; it was the other way round, with `SetRotation(0)` for a piece with no turn). Why:
  on a client where `SetRotation` works by rewriting the texture numbers, a turn told after `SetTexCoord` throws
  the quarter turn away, and every piece of every map would sit turned wrong. A piece with no left-over turn now
  gets no `SetRotation` call at all, unless its texture was turned for another piece before (then it is put
  straight once). Which kind of client Forever is has NOT been seen. Draw sublevel `level - 8` so lower pieces are
  under higher ones. One piece refused while drawing: every piece is
  hidden and the map says "No map can be drawn for X: this game client refused n of its m map pieces."
- No "you are here": an art map has no map id, so the window draws no marker and no coordinates on it; inside the
  dungeon the caption is "You are inside X.\nThe game gives no position here."
- `/candle dungeon turn`: turns the left-over turn the other way for the session (`Dungeon.TURN_SENSE`) **and
  draws the map again at once** (`NS.Window.redrawMap`; review fix 2026-11-24: it used to call a function that did
  not exist, so the picture never changed, and picking the dungeon again did not help either because the window
  remembered the map it had drawn). Chat says "The map was drawn again." when the window was there to redraw.
  `/candle dungeon status` names the map in use ("45 of the minimap's own pieces of The Hall of Thanes ...").

**What the off-game pictures show** (`python tools/picture.py dungeon-pieces-picked | dungeon-pieces-alcaz |
dungeon-pieces-none`): the picture tool has no picture of the client's files and does not turn textures, so each
piece is a plain sand-coloured rectangle where and how big the data puts it. They show the layout, the title, the
zone list beside it and the sentence for a dungeon with no map. They cannot show what the pieces look like, whether
they join, or whether they are turned right.

**To try in game** (restart first):
1. Open Candle, zone list, Dungeons, **The Hall of Thanes**. Seen in game: a map of rooms and corridors that join,
   north at the top. Bad: nothing, green squares, the sentence "this game client ...", rooms that do not join.
2. **Alcaz Prison**: the same.
3. **Blackmaw Hold** (23 of its 49 pieces have a left-over turn): see the table below.
4. **Ruins of Lordaeron**: the sentence above, and its entrance line.
5. Walk into one of them and open Candle: its map, and "You are inside ... The game gives no position here."
6. City of Dalaran (356 pieces): say if the window is slow to open or to zoom.

**What to look at after the review fixes of 2026-11-24, and what each outcome means** (`/reload` is enough for
these fixes; the folder `KoboldDB_Maps` must be installed):

| Look at | You see | It means | Then |
|---|---|---|---|
| The Hall of Thanes (no piece has a left-over turn) | rooms and corridors join, north at the top | the quarter turns work | go on to Blackmaw Hold |
| | every room is there but each is turned on the spot (doors do not meet) | the quarter turn is not applied on this client | tell the agent: say "Hall of Thanes pieces each turned wrong" |
| | "No map can be drawn ... refused n of its 45 map pieces" | the game does not take those files by number | tell the agent the sentence |
| Blackmaw Hold, as it opens | caves and halls join | the left-over turns are right as shipped | nothing to do |
| | some pieces sit crooked against their neighbours | the left-over turn is wrong, or lost | type `/candle dungeon turn` (the map redraws by itself) |
| Blackmaw Hold after `/candle dungeon turn` | the crooked pieces now join | the turn sense was the wrong way round | tell the agent "the other way is right": it becomes the default |
| | the picture did not change at all, though chat says "The map was drawn again." | this client throws the left-over turn away when the quarter turn is set (the two calls cannot both hold) | tell the agent: the angled pieces need another way of drawing |
| | it changed, and both ways look crooked | the angles in the data do not fit this client | tell the agent, with a screenshot of each way |

Type `/candle dungeon turn` a second time to go back to the shipped way. The setting is not saved: `/reload`
also puts it back.

**Assumptions (none seen on Forever):** `SetTexture(number)` shows a minimap piece (seen for three Deadmines pieces
only, `/candle dungeon art mini`); a refused file answers false or raises (if it silently draws nothing or green,
Candle cannot tell: the owner would see it); `SetTexCoord` with eight numbers turns a picture; `SetRotation` turns
the rectangle, and the sense of it; draw sublevels order overlapping pieces; `## OptionalDeps` is read by Forever;
the layout's north is up; each zone key above is that instance (names checked against the client's Map table).

## The ground pieces (P3-028-D2, applied 2026-11-24; NOT seen in game; `/reload` is enough)

The owner's yes of 2026-11-24: "Ship them, checked by you in game". The data now also lists the open-air floor
of the new dungeons: 146 ground pieces, each one square of 533 yards, first in a dungeon's list and under its
indoor pieces. **All nine dungeons have a map now.** The table further up is the state before this.

| Dungeon | Pieces now | Of them ground | What to expect |
|---|---|---|---|
| Ruins of Lordaeron | 9 | 9 | **new: a map**, three rows of three squares, the ruined city seen from above |
| Excavation Site: Wetlands | 39 | 39 | **new: a map**, 39 squares |
| City of Dalaran | 381 | 25 | the city's ground under its buildings |
| The Drowned City | 42 | 24 | ground under a few buildings and a cave |
| Blackmaw Hold | 74 | 25 | ground under the caves and halls |
| The Shaper's Terrace | 58 | 12 | ground under buildings and caves |
| Krol'dok Stronghold | 75 | 12 | ground under the buildings |
| Alcaz Prison, The Hall of Thanes | 30, 45 | 0 | unchanged |

**Nothing could check a ground piece's file number**: they are in no table of the game's that the workshop holds
and no second source lists them (kobold-db `notes/dungeon-tiles.md`). So:

- A ground piece the client refuses is left out and counted (`model.groundBad`); the rest of the map is still
  drawn. An indoor piece refused still means no map and the sentence "refused n of its m map pieces", as before.
- A map that is ground only (Ruins of Lordaeron, Excavation Site) asks the client about its ground pieces one
  after another until one is taken, so one wrong number does not cost the whole map.
- `/candle dungeon status` adds: "n of them are ground pieces; n of those could not be checked against the game's
  own tables: a green or empty square on the map is a wrong one, say which dungeon and where."
- "No map can be drawn for X: ..." stays for a dungeon the data has an entry for and no piece. None is like that
  today; the tests and the scene `dungeon-pieces-none` make one up.

The five mixed dungeons' boxes grew to hold their ground (Blackmaw Hold: 2.7 km instead of 1.1 km), so their
rooms look smaller when the map opens: zoom in with the wheel.

**To look at in game** (the folder `KoboldDB_Maps` copied in; `/reload`):

| Look at | You see | It means | Then |
|---|---|---|---|
| Ruins of Lordaeron in the zone list | nine squares that join into one picture of the ruins, north at the top | the ground pieces are right | go on |
| | one or more squares green, black or empty, the rest fine | that square's file number is wrong | tell the agent which dungeon and which square (row and column from the top left) |
| | every square green or empty | the game does not show these files by number, or all nine numbers are wrong | tell the agent; `/candle dungeon status` and its line |
| | the squares each look right but do not join (the picture is cut up wrong) | the squares are in the wrong order or turned | tell the agent, with a screenshot |
| Blackmaw Hold, zoomed in | the caves and halls sit where the ground shows their entrances | ground and rooms are in the same place | nothing to do |
| | the rooms sit beside the ground they belong to | the two are laid out by different rules | tell the agent, with a screenshot |
| City of Dalaran | opens and zooms without a pause | 381 pieces are fine | nothing to do |

Pictures off-game (plain rectangles, no game art): `python tools/picture.py dungeon-ground-ruins |
dungeon-ground-excavation | dungeon-ground-blackmaw`. They show the squares tile with no gap and Blackmaw Hold's
rooms on its ground.

**Assumptions added (none seen on Forever):** the 146 file numbers are those squares' pictures; a ground picture
is north-up and needs no turn; a file the client does not have draws green or empty (if the client answers
"false" for it instead, Candle leaves the square out); draw sublevel -8 puts the ground under every room.

## The boss list beside a dungeon's map (P2-050, 2026-11-27; NOT seen in game)

Candle's window shows the bosses of the dungeon or raid whose map it shows: the game's own names in the game's own
order, in a box at the map's left edge. The names come from the optional data folder `KoboldDB_Maps`
(`DataDungeonBosses.lua`, kobold-db `notes/dungeon-bosses.md`): 43 dungeons and raids, 343 names. No mark is drawn
on the map by this ticket.

**Installing.** `KoboldDB_Maps` gained a file, so **restart the game** after copying it in; for Candle's own
changed files `/reload` is enough. Without the folder, or with an older one, there is no list and nothing fails.

**Calls.**
- `DB.dungeonBosses(id)`: the data's reader (instance id or zone key), nil without the folder.
- `Dungeon.bossesFor(id)` (zone key, instance id or a piece map's art key such as `"t3065"`) -> the data's record.
- `Dungeon.bossList(id)` -> `{ map, zone, title = "Bosses", rows = { { id, ids, name, order, placed, boss } },
  placed, foot }`. `foot` is "Nobody has recorded where these bosses stand yet." while no boss of the dungeon has
  a place in the data, else nil.
- `Dungeon.bossFit(n, room, foot)` -> shown, more, height: how many of n names fit in `room` pixels. When they do
  not all fit, the last line says "and N more: a bigger window shows them".
- `Dungeon.BOSS`: the measures (width 260, 38 px kept above for the chips' row, 92 px kept at the map's foot for
  the caption and the entrance note, 15 px a line).
- `Win.paintBosses()` (called at the end of `paintMapUi`): the box, a child of the chips' frame `mapUi`, made on
  first use. `Win.view.bosses` = `{ key, map, names, shown, more, foot, top, bottom, limit, mapH, empty, inBand }`
  or nil. `Win.bossRow(encounter number)` -> `{ id, name, boss, fs }`: **the hook for P2-051 and later**, to light a
  boss's line or its mark from the other.

**Where it sits.** Under the row of the floor chip (top left) and the zoom chip (top right), never in it. It ends
above the room of the caption at the map's foot. Over a dungeon with no map it ends above the "No map for X."
words in the middle. When a map is narrower than its room and the dark band at its left holds the whole box, the
box goes into the band and covers nothing; otherwise it lies over the map's left edge (drag or zoom the map to
see what is under it). It takes no mouse.

**What it shows today** (the data of 2026-11-27, which another ticket is still adding places to): the closing
line for every original dungeon and for Blackmaw Hold, Alcaz Prison and The Shaper's Terrace; no closing line
for the six new dungeons that have boss places (The Hall of Thanes among them), whose marks come with P2-051.
**Since the data of 2026-11-29 (kobold-db P3-052)** Blackmaw Hold and Alcaz Prison have boss places too: of the
new dungeons only The Shaper's Terrace (eleven names) still shows the closing line, and the picture
`dungeon-bosses-noplaces` now shows that one.

Tests: `tests/lua/bosslist_mock.lua` (123 checks), `nomaps_mock.lua` (without the folder). Pictures:
`python tools/picture.py dungeon-bosses-painted | dungeon-bosses-pieces | dungeon-bosses-noplaces |
dungeon-bosses-long`.

**To look at in game:** open Candle, zone list, Dungeons: **Ragefire Chasm** (four names, Oggleflint first,
Bazzalan last, then the closing line) and **Blackmaw Hold** (seven names, Withermaw first, Unbound Spirit last;
no closing line since the data of 2026-11-29 placed its bosses) and **The Shaper's Terrace** (eleven names,
Titanosaur first, then the closing line). Bad: no box, a name cut short, the box over the Floor button or over the words at the
map's foot, a click on the box that does not reach the map.

**Assumptions (none seen on Forever):** that the game's order is the order players meet the bosses in (it is the
order of the game's table); that every named boss is in the dungeon on Forever; that the closing line fits in
three lines in the owner's wider font (it is one line in the narrow one).

## Boss marks on the six new dungeons' maps (P2-051, 2026-11-27; NOT seen in game)

Six of the nine new dungeons have boss places in the data (`KoboldDB_Maps`, kobold-db ticket P3-043): where EG
Link's players met each boss, 32 bosses. Candle draws one mark for each on the dungeon's map of pieces.

| Dungeon | Marks | Bosses with no place |
|---|---|---|
| City of Dalaran | 8 of 9 | Mana Wraith |
| The Drowned City | 6 of 6 | |
| Excavation Site: Wetlands | 3 of 4 | Highland Horror |
| Ruins of Lordaeron | 6 of 7 | Lordaeron Captain |
| Krol'dok Stronghold | 5 of 5 | |
| The Hall of Thanes | 4 of 4 | |

**Since the data of 2026-11-29 (kobold-db P3-052) there are eight, 44 marks:** Blackmaw Hold 7 of 7 and Alcaz
Prison 5 of 5 joined the table above. The Shaper's Terrace alone has no place: its list and its closing line,
no mark. `tests/lua/bossmarks_mock.lua` checks the eight and the one.

**Installing.** `/reload` is enough when the `KoboldDB_Maps` folder with the boss places is already in the game
(it gained no file since P2-050). No new file in Candle's `.toc`.

**The look.** A pale hollow ring with a dot on a faint dark backing, 18 px (`Dungeon.BOSS_MARK`). Every place
today is "unconfirmed" (other players saw it, we did not), and the ring is that look; a place Candle is sure of
is a filled mark, as the quest marks are. Lit (pointed at): bigger and gold. The "?" key has the line "boss, not
confirmed" while marks are drawn.

**Calls.**
- `DB.dungeonBossSpots(id)`: the data's reader, nil without the folder.
- `Dungeon.bossMarks(id)` -> `{ map, w, h, marks = { { id, ids, name, x, y (0..1 of the box), unconfirmed,
  oneFight, walks, fights, players, source, boss } } }` or nil. `Dungeon.bossMarksOn(art)`: the same for the art
  map shown, nil when the switch is off.
- `Dungeon.bossTip(mark or list)`: the hover's rows. Name; "Other players met this boss here."; "We have not
  confirmed it ourselves."; "Seen in one fight only." or "This boss walks: this is only the first place it was
  met." where the data says so; "Seen in N fights, by at least M players."; the credit line.
- The layer `Dungeon.bossLayer` (key `dungeon-bosses`, level 30) through `NS.Window.mapLayer`: placed again after
  every paint, zoom and pan with `ctx.toPixel`, so a mark stays on its place; a mark outside the part shown is
  hidden. `Dungeon.bossView` = `{ map, n, drawn, lit, hover }`.
- Hover: no frame of ours takes the mouse (as the people marks, review M12), so the map keeps its drag and
  clicks. `Dungeon.bossHover()` runs 5 times a second while marks are drawn and reads the cursor's place: on a
  line of the boss list (`Win.bossRowAt`) the boss's mark lights; on a mark (`Dungeon.bossMarkAt`, 10 px reach)
  the hover text shows and its line lights (`Win.bossLight`). Two bosses at one spot (Fel Ancient and Atrexis the
  Grave Knight in Dalaran are 2 yards apart) are both named in one hover. Another tooltip already up wins.
- The switch: `WM.bossMarks()` / `WM.setBossMarks(on)`, saved as `worldMap.bossMarks`, the row "Dungeon bosses"
  in the Marks menu of Candle's window (only with the boss places installed). It is not one of `Marks.LAYERS`.
- The list: a boss with no place in a dungeon where others have one is greyed, "Name (not placed)".

Tests: `tests/lua/bossmarks_mock.lua` (95 checks). Pictures: `python tools/picture.py dungeon-bossmarks-hall |
dungeon-bossmarks-dalaran` (the tool draws the ring as a plain disc outline, not the ring's own picture).

**To look at in game:**

| Look at | Good | Bad |
|---|---|---|
| The Hall of Thanes | four pale rings, each inside a room | a ring in the black, on a wall, or none |
| City of Dalaran | the rings sit on buildings near the middle; pointing at one names the boss | rings on open ground far from any building |
| Point at a ring | the name, "Other players met this boss here.", "We have not confirmed it ourselves." | no text, or the text stays after the cursor leaves |
| Point at a name in the list | its ring grows and turns gold | nothing, or the wrong ring |
| Drag and zoom the map | the rings stay on their rooms | rings slide off |
| Marks menu, "Dungeon bosses" | off: rings gone, list stays; still off after `/reload` | |

**Assumptions (none seen on Forever):** the places are right (they are other players' combat logs: where a fight
began, not always where the boss stands); the box of pieces and the world's yards line up in game as in the data;
`GetCursorPosition`, `GetLeft`, `GetTop` and `GetEffectiveScale` answer for these frames as for the people marks;
the ring picture (`Art/pin_ring.tga`) reads as a ring at 18 px on the map's art.

## White blocks and slanted pieces on City of Dalaran (2026-11-27; NOT seen in game; `/reload` is enough)

The owner, 2026-11-24, on the build of 2026-11-22: solid white blocks over parts of the middle and one lower-left
building, groups at a slant, "looks a bit rough".

**The white blocks.** A file that does not exist draws green on this client (seen in game 2026-11-26), so a white
block is one of the game's own pictures, and the white is in the picture. OpenMap's authors found the same fault
in a cave picture (215101, "an opaque white block over its tunnel's mouth") and ship a mended copy. Which of
Dalaran's 248 different pictures are like that cannot be worked out here: the workshop holds no picture file, no
table of the game's says what a picture looks like, the layout data gives no flag for it, and an addon cannot read a
picture's colours. The owner's words narrow it: "the middle" is the city's own model (95 pieces, file numbers
8112645 to 8280040, all turned 15 degrees); the lower-left building is one of the old small houses and halls the
map reuses (file numbers 209xxx to 213xxx).

**What was built.** The player names the block and takes it off:

```
/candle dungeon piece          the pieces under the mouse, top first (it only reads)
/candle dungeon hide           takes the top piece under the mouse off the map, and draws the map again
/candle dungeon hide <number>  the same by file number
/candle dungeon show <number>  puts one back;  /candle dungeon show all  puts every piece back
/candle dungeon show           lists what is hidden
```

A hidden file is left out wherever it stands, in every dungeon (a white picture is white in each place). The
list is saved (`KoboldsCandleDB.settings.dungeonHide = { [file] = true }`) and `/candle dungeon status` names it.
`Dungeon.PIECE_HIDE` is the list for everyone: it ships EMPTY, and a number goes in only after the owner has
hidden it in game and said the block was gone (better still: the number moves into Kobold DB's data). Calls:
`Dungeon.piecesAt(art, x, y)`, `piecesUnderCursor()`, `pieceHide(file, on)`, `pieceHidden(file)`,
`piecesHiddenList()`, `piecesShowAll()`; the art model carries `hidden` (how many pieces were left out). A turned
piece is found turned both ways, because which way `SetRotation` turns on this client is not seen. "Top" is the
higher draw layer, then the later piece in the data; if the game stacks two pieces of one layer the other way, the
first `hide` takes the wrong one: `show <number>` it and hide the next number `/candle dungeon piece` lists.

**The slant is in the data, and mostly meant.** Dalaran is 37 different models, each set down at its own angle;
335 of its 356 indoor pieces have a left-over turn (the city itself 15 degrees, the caves 41.5 and -22.5, each
little house its own). A group that sits at a slant but whose own rooms join is right. What is NOT known is the
direction: `/candle dungeon turn` flips it (table further up). The 25 ground squares came after the owner's
screenshot and are the check: with the right direction each building sits on its own footprint on the ground.

**"Rough" has two more causes, both in the data (Kobold DB), not built here:**
1. Every floor of a building is drawn, one over the other (cellar, ground floor, upstairs; the city's sewers
   under its streets, rooms 300 yards up). TerrainWorldMap, whose layout this is, has a height slider and a
   per-group switch for exactly that. Candle has neither, and the data dropped the group names and heights.
2. The draw order is 16 layers for the whole 314 yards of height, so two floors of one house (4 to 5 yards apart)
   often share a layer and stack by chance.

**To look at in game** (`/reload`; the build with the ground pieces):

| Do | Good | Then |
|---|---|---|
| City of Dalaran, zoom into a white block, hold the mouse on it, `/candle dungeon hide` | the block is gone and a floor or street shows under it | read out the "Hidden now:" numbers in chat: they become the list for everyone |
| | another piece went and the block stays | `/candle dungeon show <that number>`, then `/candle dungeon piece` and hide the next number it lists |
| | chat says the mouse is not over the map | the mouse must stay on the map while you type |
| Look at a slanted group | its rooms join each other and it sits on its footprint on the ground | the slant is right |
| | it lies across its footprint | `/candle dungeon turn`, look again, say which way fits |

Tests: `tests/lua/pieces_mock.lua` (96 checks, 22 of them new).

## Boss marks on the painted maps of the original dungeons and raids (P2-052, 2026-11-28; NOT seen in game)

The 26 original dungeons and raids are drawn from the game's own painted floors. The data folder `KoboldDB_Maps`
now says which piece of the world each painted floor shows, and for 218 of their 251 bosses a place and the
floors whose picture holds it (kobold-db `notes/dungeon-floors.md`, `notes/dungeon-bosses.md`). Candle draws the
same ring as in the new dungeons, on the floor's own picture.

| Of the 218 placed bosses | Bosses | What Candle does |
|---|---|---|
| a certain floor (115 by the pictures alone, 50 by the dungeon journal addon's floor number) | 165 | a mark on that floor and on no other; the list says "floor 2" |
| floor not certain (the raids, Blackrock Spire and four others) | 41 | a fainter mark on every floor it could be on; the list says "floors 1 to 6, unsure" |
| off the painted pictures (all Scholomance) | 12 | no mark; the list says "not on this map" |

83 places are players' (EG Link), 135 the original game's alone (cmangos). 33 bosses have no place: "not placed".
64 of the 69 painted floors have a box; the 5 without are Blackrock Spire's seventh and the four Scholomance
pictures Candle draws today.

**Installing.** `KoboldDB_Maps` gained files since P2-051 (`DataDungeonFloors.lua`, `DataDungeonQuests.lua`):
**restart the game** after copying it in. For Candle's own changed files `/reload` is enough (no new `.toc` file).

**What the hover says.** Name, then what the place rests on: "Other players met this boss here." / "We have not
confirmed it ourselves." (EG Link), or "This place is from the original game's data (2006)." / "It has not been
seen in WoW Forever." (cmangos). Then, where it applies: "Its floor is not certain: floors 1 to 6.", "Floor from
the dungeon journal addon, not seen by us.", "A fight against several: this is the middle of them.", "A summoned
boss: this is where the fight starts.", "Players and the original game disagree about this place." (the two
sources more than 30 yards apart), and the credit line of each source.

**The list.** In a dungeon with more than one painted floor each line ends with the boss's floor, and **takes a
click**: the map turns to that floor and the boss's mark and line light. A boss whose floor is not certain turns
to the next of its floors on each click. Only such a line takes the mouse: the box itself, and every line in a
dungeon with one floor or of pieces, still take none. A floor with no box shows the list, no mark, and the closing
line "No boss is marked on this floor: Candle's data cannot place anything on this picture."

**Scholomance: one setting.** `Dungeon.SCHOLOMANCE_FOLDER` (in `Dungeon.lua`, under `Dungeon.ART`) is the picture
set Candle draws: `"Scholomance"` today. The data's boxes are for the other set the client holds,
`"ScholomanceOLD"`, so today no Scholomance boss can be marked and all twelve are "not on this map". Writing
`"ScholomanceOLD"` there is the whole change: Candle then draws that set and the twelve go onto its floors (two
on a certain floor, ten unsure). Which set is the dungeon players walk in is the owner's look in game.

**Wailing Caverns.** The data marks all eight bosses on the one picture (the owner's answer P3-046-D2: until he
has looked, they stay). If the picture turns out to lack the eastern caves, the data flags those bosses as off the
map and Candle lists them as "not on this map" with no code change: the test makes that data up for Lord Pythas
and Skum and checks it.

**Calls** (`Dungeon.lua`): `Dungeon.artEntry(id)`, `floorFit(id)` (Candle's floor i <-> the data's floor with the
same picture folder and floor number), `bossFloors(fit, boss)`, `floorsOfPlace(fit, place)`, `floorWords(floors)`,
`floorBossMarks(id, floor)` -> `{ map, floor, marks }` (a mark also carries `unseen`, `floors`, `floorUnsure`,
`fromJournal`, `floorSeen`, `group`, `summoned`, `far`, `painted`), `bossGo(row, shown)`, `bossLitNow()`.
`Dungeon.bossList(id, view)` takes the art map shown and gives rows `note`, `dim`, `floors`, `floor`, `unsure`,
`offMap`. `Dungeon.bossMarksOn(art)` answers for a painted floor too. `Win.bossPick(id)`; `DB.dungeonFloors`,
`DB.dungeonBossFloorSpots`.

Tests: `tests/lua/bossfloors_mock.lua` (127 checks). Pictures: `python tools/picture.py
dungeon-bossfloors-shadowfang | -deadmines-2 | -wailing | -spire | -nobox | -scholomance` (a painted floor is a
plain rectangle in the tool: the pictures show where a mark falls on the floor, not the room).

**To look at in game** (restart; all four folders):

| Look at | Good | Bad, and what to say |
|---|---|---|
| The Deadmines, floor 1, then click "Edwin VanCleef (floor 2)" in the list | the map turns to floor 2 and his ring is gold, on the ship | the ring is in rock or water: say which boss and where it should be |
| Any boss you know, in a dungeon with several floors | its ring is in the room where the boss stands, on the right floor | wrong floor: say the boss and the floor you met it on (it goes into the data's own list) |
| Scholomance: Candle's map beside the dungeon journal's | the same layout | a different layout: say so, the setting above is switched and you look again |
| Wailing Caverns | you say whether the picture shows the eastern caves (Lord Pythas, Skum) | (this is P3-046-D2's look) |
| Blackrock Spire | fainter rings, the same ones on floors 1 to 6; floor 7 has the closing line | |
| Point at a ring | the lines above | no text |

**Assumptions (none seen on Forever):** that each box fits the visible picture (kobold-db's own list of what is
not confirmed); that the original game's places still hold on Forever; that a click on a line of the list reaches
it (it is a button on the frame of the map's chips, as the Floor chip is); that a fainter ring reads as "not
certain" on the map's art; that the list's longest lines ("... (floors 1 to 6, unsure)") fit its 260 px in the
owner's wider font (a line too long is cut by the game).

## The fallback view: an original dungeon from the minimap's pieces (P2-053, 2026-11-28; NOT seen in game)

The owner's ruling P2-048-D1: where the painted floors cannot carry every mark, the dungeon falls back to a map
made of minimap pieces. The data ships such a map for the original dungeons that need one (kobold-db
`notes/dungeon-tiles.md`, `KoboldDB.dungeonFallback`): **today Blackrock Spire (89 pieces) and Scholomance (21
pieces). Not Wailing Caverns**: the data packs its map only once its eastern bosses are flagged as off the
picture, which waits on the owner's look (P3-046-D2).

**What the player sees.** The Floor button goes through the painted floors as before ("Floor 1 of 7" ... "Floor 7
of 7") and then shows one more choice, named **"Whole dungeon, from the minimap"**. The painted floor 1 is still
what opens first, and the painted floors are drawn from the same pictures as before. On the minimap view every
boss with a place that falls on a piece has a ring (Blackrock Spire 11, Scholomance 12), at full strength: the
view has no floors, so there is no floor doubt. The hover is the same as on a painted floor.

**The list.** A boss that was "not on this map" now says "on the minimap view" and a click on it turns the map
there (all twelve of Scholomance today). A boss whose floor is not certain keeps its words ("floors 1 to 6,
unsure"); clicking it goes through its floors and then to the minimap view. On the minimap view itself the words
"on the minimap view" are left off. A dungeon with no fallback map in the data is unchanged: 24 of the 26 today.

**Calls** (`Dungeon.lua`): `Dungeon.fallbackFor(id)` (the data's record, only when this client can draw its
pieces: the same probe as for a new dungeon), `Dungeon.FALLBACK_NAME`, `Dungeon.BOSS_ON_FALLBACK`,
`Dungeon.fallbackBossMarks(id)` -> `{ map, w, h, view, fallback = true, marks }`. `Dungeon.artFor` / `artHere`
answer `floors = painted + 1`, `painted`, `fallback = true`; `Dungeon.artMap(key, painted + 1)` is the view (`art`
= the dungeon's own key, `fallback = true`, `pieces`, `w` and `h` in yards); a painted floor's map carries
`painted` and `hasFallback`. `Dungeon.bossList` rows gain `onFallback` and `go` (the views a click goes through);
the list has `views`. `Win.view.floor` gains `label`, `painted`, `fallback`. `/candle dungeon turn`, `piece`,
`hide` and `show` work on this view as on a new dungeon's map. `DB.dungeonFallback`, `DB.dungeonFallbackSpot`,
`DB.dungeonFallbackBossSpots`.

Tests: `tests/lua/fallback_mock.lua` (60 checks; Wailing Caverns' case is made up there from Scholomance's
record). Pictures: `python tools/picture.py dungeon-fallback-scholomance | dungeon-fallback-spire` (each piece a
plain rectangle, as for the new dungeons).

**To look at in game** (restart; all four folders):

| Look at | Good | Bad, and what to say |
|---|---|---|
| Scholomance, click the Floor button four times | "Whole dungeon, from the minimap": rooms that join, twelve rings inside rooms | green or white blocks, crooked pieces (`/candle dungeon turn`), rings in the black |
| Blackrock Spire, the eighth choice | the same, eleven rings | many floors drawn over each other and hard to read: say so |
| Scholomance, floor 1, click a boss in the list | the map turns to the minimap view and that boss's ring is gold | nothing happens |

**Assumptions (none seen on Forever):** everything assumed of a new dungeon's map of pieces (file numbers,
turns, draw order); that the two dungeons' pieces read as one map although every storey is drawn over the others
(the data has no height switch); that the boss places and the pieces line up.

## Quest marks inside a dungeon (P2-054, 2026-11-28; NOT seen in game)

Outdoors Candle marks where a quest's giver, hand-in person and objectives are. Inside a dungeon it marked
nothing. The data folder `KoboldDB_Maps` now holds where the original game's database puts the people and things
of the quests of the 26 original dungeons and raids (kobold-db `notes/dungeon-quests.md`: 386 quests with a place,
395 creatures and objects, 1,011 places). **Every one is the original game's (2006), not seen in WoW Forever**,
and every mark's hover says so: "This place is from the original game's data: not seen in WoW Forever."

**One model.** What is drawn is decided by `Marks.lua`, the same model as every other map: `Marks.build(zone, env,
{ dungeon = places, ... })`. So inside a dungeon, exactly as outdoors:

- a quest of the dungeon's list that is not in the log has its mark where its **giver** stands; a quest in the log
  has it where the person it is **handed to** stands (only people who stand inside the dungeon: most stand in a
  city and have no mark here);
- a held quest's **objectives** not finished yet are badges in the quest's colour (the same eight colours, handed
  out in the log's order), with the same signs (kill, loot, object ...);
- the Marks menu's switches hide the same things; a held quest shows its places only when it is tracked (or open
  in the quest box, or when the game's tracking is not known); a quest ready to hand in has no objective badge.

**Floors.** A place with a certain floor is on that floor only (437 of the data's places). A place whose floor
is not certain is on every floor it could be on, and its hover adds "Its floor is not certain: floors 1 to 6."
(564 places: more than half). A place off the painted pictures (10, all Scholomance) is drawn on no painted floor
and on the fallback view ("Whole dungeon, from the minimap") where the dungeon has one.

**Too many places.** A creature or object with more than 8 spawn points inside the dungeon has no mark (180 of
them: a dot on every trogg would cover the map). The quest's box names it under the objectives: "Ragefire Trogg:
in 29 places inside the dungeon, too many to mark on its map (the original game's data)".

**The new dungeons.** Nobody has a place for a quest person or object inside a dungeon new in Forever. The only
quest marks there are on bosses: a boss that a shown quest asks for adds "Wanted for: <quest>" to its hover (18
quests in six dungeons are tied to a boss). "Shown" is the model's answer: a quest in the log that is not ready,
passes the tracked rule and has the objectives' layer on; or a quest not in the log whose own layer is on.

**A quest mark and a boss mark on one spot** (a boss is often a quest's target). The boss mark is then drawn as
its ring alone (no dark backing, no dot), so the quest's badge shows through the ring. Pointing at the spot shows
ONE hover text with the quest's lines and the boss's. How: the quest mark is a frame with the mouse, the boss mark
takes none (P2-051), so the boss hover's look (5 times a second) adds the boss's lines to the quest mark's own
tooltip when the cursor is on both, and puts the quest's own text back when it leaves the boss.

**Calls.** `Dungeon.questPlaces(art)` (where each place falls on the map shown, map units 0 to 100),
`Dungeon.questLeftOut(zoneKey, questId)`, `Dungeon.questBosses(id)`. `Marks.build(..., { dungeon = })` gives a
model with `dungeon = true`; givers and spots carry `dungeon`, `unseen`, `floorUnsure`, `floors`;
`Marks.dungeonPlaces`, `Marks.bossQuests(zone, env, { ties, layers, open })`, `Marks.DUNGEON_NOTE`,
`Marks.DUNGEON_FLOOR`. `Box.dungeonLeftOut(id, env)` (the quest box's lines). `Win.view.dungeonQuests` = `{ art,
floor, fallback }` while the marks are a dungeon's; `Win.bossQuests(zoneKey)`; a mark's button has `candleTip()`
(its hover rows now). `DB.dungeonQuests`, `DB.dungeonQuestFloorSpots`, `DB.dungeonQuestBosses`. No "Starts" /
"Ends" flag is put on a dungeon's map (those are places on the zone's own map).

Tests: `tests/lua/dungeonquests_mock.lua` (80 checks). Pictures: `python tools/picture.py dungeon-quests-ragefire
| dungeon-quests-leftout | dungeon-quests-hall`.

**To look at in game** (restart: `KoboldDB_Maps` has a new file):

| Look at | Good | Bad, and what to say |
|---|---|---|
| A dungeon whose quest you hold and track, on its floor | a coloured badge where the target really is; the hover names the quest and says "not seen in WoW Forever" | the badge is in the wrong room or on the wrong floor: say the quest and where the target is |
| A quest whose hand-in person stands inside (Ragefire Chasm: "Searching for the Lost Satchel", Maur Grimtotem) | his mark is on the map where he stands | no mark, or far from him |
| A new dungeon with a quest in the log that wants a boss (The Hall of Thanes: "An Ancient Grudge") | pointing at that boss's ring shows "Wanted for: An Ancient Grudge" | no such line (is the quest tracked?) |
| A boss that is also a quest target | the quest's badge shows inside the ring; one hover text with both | the badge is hidden, or only one of the two is named |
| Marks menu | the same switches hide the same things as outdoors | |

**Assumptions (none seen on Forever):** that the original game's quest people and objects are where they were
(Forever may have moved or removed them); that a giver or hand-in person the data places inside a dungeon is the
one the quest uses on Forever; that the boss hover's look can re-show the quest mark's tooltip with more lines
(`GameTooltip:GetOwner` answering the quest mark's button); that a ring with no backing still reads as a boss
mark over a badge.


## S26: a dungeon's bosses under the map (ticket M1-077, 2026-12-14)

With the hub's layout on (`/candle hub on`), a dungeon's or open raid's bosses are the shelf's **Bosses** tab, the
first tab (`HubShelfData.bossRows`, notes/hub-shelf-data.md), and the box over the map is not drawn: `Win.paintBosses`
returns at once while the hub's layout is applied (a box made before the switch is only hidden). With the hub off
nothing changed: the box, its rows, its click, its hover, as before (window_mock, bossmarks, bossfloors, bosslist
unchanged).

**The caption (2026-12-14, the owner in game: nothing of ours on the map).** With the hub's layout applied the
caption layer does not draw its text or backing on the map (`Dungeon.captionOnMap` false). `Dungeon.shown` still
holds the words, and the strip under the map says them first among its notes, in one line, cut by the game when
too long and whole in its tooltip (`HubMapTools.notes`, notes/hub-map-tools.md). With the hub off: on the map as
before. `dungeon_mock` checks both, in the real window too. Not seen in game.

- **One order.** The rows are `WikiDungeon.bossRows(key)`, the dungeon page's order and numbers. `Dungeon.bossNumbers(id)`
  reads the same, `{ [encounter] = number }`, cached per data load; with the hub on each mark on our map shows its
  row's number in place of its dot (`Dungeon.BOSS_NUMBER`; a shared ring puts it at its top right). Hub off: no number
  is made (`rec.num` stays nil), `Dungeon.bossView.numbered` nil.
- **A row picked** (`Hub.select(row)`; rows carry `encounter`, `zone`, `list` = the boss list's row): its mark is lit at
  once and stays lit while the mouse is on nothing (`Dungeon.bossPicked`, read by the hover ticker); if the boss is on
  another floor the map turns there on the **next frame** (`Dungeon.bossTurnNow`, one OnUpdate of a frame of ours made
  on the first pick), never inside the hub's news. `Dungeon.bossTurnLog = { turns, last }` for the tests.
- **Listening.** `Dungeon.bossListen()` registers one `Hub.listen` the first time a mark layer is placed with the hub on;
  with the hub off it is never registered (`Dungeon.bossListening()`).
- **Floors.** The tab lists every boss of every floor (as the box did), with its floor words; there is no rare or
  optional mark: the data has no such flag.
- **Rings apart (review S26 SF6).** With the hub on, a numbered ring closer than a ring's width (`BOSS_MARK.size`)
  to one placed before it (data order) moves right by a ring's width until clear; `rec.truePx` keeps its true
  place, `rec.nudged` the move. Hub off: nothing moves.
