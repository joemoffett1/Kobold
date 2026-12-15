# Wave B, DUNGEON: hand-back (2026-11-20)

Copy: `../_agents/b/dungeon/kebolds-candle`. Nothing has been seen in game: every test is off-game.
Nothing committed. **A new `.toc` file (`Dungeon.lua`): the owner must restart the game, not just /reload.**

## What I built

1. **The probe, `/candle dungeon`** (also `status`, `watch on|off`). It only looks. One look records, each behind
   `type()` and `pcall`: `IsInInstance`, `GetInstanceInfo`, `C_Map.GetBestMapForUnit("player")`, `GetMapInfo` of it,
   the map's art (`GetMapArtLayers` / `GetMapArtLayerTextures`: size and tile count), `GetMapArtID`, `GetMapGroupID` +
   `GetMapGroupMembersInfo` (every floor, each floor's art), `GetPlayerMapPosition(map, "player")` and `(map,
   "party1")`, `UnitPosition("player")`, `GetPlayerFacing`, `GetUnitSpeed("player")`, `GetSubZoneText`,
   `GetMinimapZoneText`, `GetRealZoneText`, `GetZoneText`, and `GetWorldPosFromMapPos` / `GetMapPosFromWorldPos` when
   there is a position to give them. `watch on` logs, for this session (200 entries at most, the oldest dropped and
   counted), every `ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD` with the
   zone texts, the best map, inside or not, whether a position / UnitPosition / facing answered, the speed and the area
   Candle would name; and a "map changed (no event)" entry when `here()` sees the map or floor move without a zone event.
   The status answers in plain words: is there a map for this instance (and a picture), how many floors (with names),
   does the client give a position inside, does facing answer (and speed), do sub-zone names change as you move, and
   what Candle's window can show here. Saved under `KoboldsCandleDB.collect.survey.dungeon` (newest 10 looks + the
   watch); its lines also go to `collect.said` through `NS.print`.
2. **`NS.Dungeon.here()`** as the contract: `{ map, name, floors = { { map, name, art } }, floor }` (plus `kind`,
   `instanceID`) when in an instance and the client gives a best map WITH art; nil otherwise. Floors from the map
   group by height, one floor without a group. Cached; stale on the zone events or after 2 s, worked out only when
   asked. Extra: `NS.Dungeon.onChange(fn)` (called when the map or floor differs), `NS.Dungeon.forget()`.
3. **The character on a dungeon map**: the window's own marker (`Win.placeYou`) already draws the character wherever
   `C_Map.GetPlayerMapPosition` answers on the map shown, so I did not duplicate it. My layer (`Dungeon.layer`, key
   `dungeon`, registered through `NS.Window.mapLayer` when it exists, at load and again at start) is the fallback: on
   the instance map with no position, a caption "You are in: Mast Room" hung from the map's top (the backing anchored
   to the text's own edges); on another floor of the group, "You are on another floor: <floor> (<area>)". Nothing
   when the game names no area. `NS.Dungeon.area()` gives the area's name (sub-zone text, else the minimap's zone
   text, unless it is the instance's or floor's own name). No arrow, no dead reckoning.
4. **The data request** is in `notes/dungeon.md` ("Request to the data workshop"): floors per instance, named areas
   with their regions per floor, instance id to zone key.

## Files

| File | Change |
|---|---|
| `KoboldsCandle/Dungeon.lua` | new (the probe, `here`, `area`, `caption`, the layer, the command) |
| `KoboldsCandle/KoboldsCandle.toc` | `Dungeon.lua` added last (after `WorldMarks.lua`); header item 16 added; "36 files" -> "37 files" |
| `tests/lua/dungeon_mock.lua` | new, 107 checks |
| `tests/lua/toc_mock.lua` | `#files == 36` -> `37`; one line: `before("Window.lua", "Dungeon.lua")` and "the .toc lists Dungeon.lua" |
| `tests/lua/picture_scenes.lua` | scene `dungeon-caption` inserted right after `candle-list` (named without `candle-` because `tests/py/test_picture.py` requires every `candle-*` scene to show Undercity) |
| `notes/dungeon.md` | new |
| `notes/wave-b-dungeon.md` | this note |

`tests/lua/noauto_test.lua` needed no change (it reads every file itself: 39 files, 126 checks, clean).

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **42 passed, 0 failed** (41 before + the new
`dungeon_mock`). `toc_mock` 37 files, 332 checks. `python tools/picture.py dungeon-caption`: 0 unresolved, 0 calls the
stand-in lacks, 0 text over its box (the "globals read that the stand-in lacks" line lists only the ones every window
scene lists). `dungeon_mock` covers: outside / inside, the cache (100 asks = 1 work-out; a zone event or 2 s = one
more; frames with nobody asking = none), area and its fall back to the minimap text, the caption on the map / another
floor / another map / no area / a position answering, the layer's build, place and hide on a frame of ours, every
status sentence, the watch (entries, names changing, the 200 cap, off), a floor change with no event, a position
answering (and the two conversions asked), a map without art, missing calls (group, facing, minimap text, both
instance calls), a call that raises, the 10-look cap, `/candle survey` replacing `collect.survey` and `PLAYER_LOGOUT`
putting the record back, a reload, an event the client refuses, and a client with no `C_Map` at all.

## For PLAN.md section 7

- **DUNGEON (wave B, 2026-11-20, off-game only, NOT seen in game; new `.toc` file `Dungeon.lua`, restart needed).**
  `/candle dungeon` (look, saved under `collect.survey.dungeon`), `/candle dungeon status`, `/candle dungeon watch
  on|off` (zone events of one session, 200 at most): what the client answers inside an instance (map, art, floors,
  position for player and party1, UnitPosition, facing, speed, the three zone texts, world/map conversions), in plain
  words. `NS.Dungeon.here()` (the contract) answers only with an instance map that has art; `NS.Dungeon.area()` the
  named area. The character's marker on a dungeon map is the window's own (`Win.placeYou`) when a position answers;
  otherwise a caption layer "You are in: <area>" (`Dungeon.layer`, through MAPWIN's `NS.Window.mapLayer`). No arrow,
  no dead reckoning. Data request for floors and named areas: `notes/dungeon.md`. 42 test files pass
  (`dungeon_mock` 107 checks); picture `dungeon-caption` clean.

## For CHANGELOG.md (under [Unreleased])

- Added: `/candle dungeon` (with `status` and `watch on|off`), a look-only probe of what the game answers inside a
  dungeon: is there a map, how many floors, is there a position, does facing answer, do area names change as you move.
- Added: inside a dungeon whose map the game gives, Candle knows the map and its floors (`NS.Dungeon.here()`); when the
  game gives no position there, the map says which named area you are in ("You are in: Mast Room").

## Assumptions not recorded in PLAN.md

1. `IsInInstance()` returns (inInstance, instanceType); `GetInstanceInfo()`'s 8th value is the instance id.
2. `C_Map.GetMapGroupMembersInfo` entries carry `mapID`, `relativeHeightIndex`, `name`.
3. `UnitPosition` returns y, x, z, instance id; `GetMapPosFromWorldPos(continentID, vector, uiMapID)` takes a
   `CreateVector2D` vector.
4. A map position of (0, 0) means none (as `Win.playerOn` assumes).
5. `PLAYER_LOGOUT` fires before the saved file is written on `/reload` and logout (it is how the record survives a
   `/candle survey` run).
6. A sub-zone text equal to the instance's or the floor's own name is not an area.
7. A floor change may come with no zone event, so `here()` is worked out again after 2 s when asked; the watch logs
   whether it happened.
8. `ZONE_CHANGED_INDOORS` exists on Forever (if refused, the watch records it as refused).

## What the owner should do in game

1. Copy the addon folder and **restart the game** (a new file, `Dungeon.lua`).
2. Enter any dungeon (any instance with rooms; a short one is enough).
3. Type `/candle dungeon`.
4. Type `/candle dungeon watch on`.
5. Walk through two or three rooms (and down or up a floor if the dungeon has one).
6. Type `/candle dungeon status`.
7. `/reload` (the file is written; the lines are under `collect.said` and the record under
   `collect.survey.dungeon`), then send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua` or a screenshot of the
   status lines.

## What I need from files I do not own

1. **`Window.lua` (MAPWIN)**: (a) `NS.Window.mapLayer` / `layerDirty` as the contract (my layer registers through
   them; without them nothing is drawn). (b) When `NS.Dungeon.here()` answers, show `here.map` instead of the zone's
   empty state with the entrance, offer a floor picker from `here.floors`, and follow `NS.Dungeon.onChange(fn)` (it
   is called with the new `here()` or nil when the map or floor changes). `here()` is cheap after the first call
   (cached), but call it on paints and zone events, not every frame. (c) The window's `you` marker then shows the
   character on the instance map by itself whenever `C_Map.GetPlayerMapPosition` answers there; nothing to add.
2. **`Survey.lua`** (one line, in `Survey.run`, beside the `map` carry-over): `if type(old) == "table" and
   type(old.dungeon) == "table" then s.dungeon = old.dungeon end`. Until then `Dungeon.lua` puts its record back on
   `PLAYER_LOGOUT` and on its next look, so nothing is lost; with the line, that is only a second safety.
3. **`Keys.lua`** (optional, for whoever owns it): its "steps aside where Candle has no map (an instance without a
   map)" could ask `NS.Dungeon.here()`: when it answers, Candle has the instance's map and the key need not step aside.
4. **`tests/py/test_picture.py`** (planner): nothing needed; the scene is named `dungeon-caption` so it is outside the
   `candle-*` Undercity rule.
