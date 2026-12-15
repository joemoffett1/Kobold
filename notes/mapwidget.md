# Map widget and pins (M5, second wave): notes

Session of 2026-11-15 (mapwidget). Owns `KoboldsCandle/CandleMap.lua`, `KoboldsCandle/Pins.lua`,
`KoboldsCandle/Art/`, `DataMaps.lua` (through `tools/make_reveal.py`), `tools/make_reveal.py`, `tools/make_art.py`,
`tests/lua/map_mock.lua`, `tests/py/test_reveal.py`, this file. **Nothing here has been seen in game.** Every test is
off-game, against `tests/lua/client.lua` plus the stand-ins `map_mock.lua` adds.

## What was built

| File | What |
|---|---|
| `KoboldsCandle/CandleMap.lua` | `NS.Map`: the widget of PLAN 5b ("Map") and its pure geometry. |
| `KoboldsCandle/Pins.lua` | `NS.Pins`: the contract of 5b ("Pins"), the game's world map side, the legend / rows / small panel, the Settings card, `/candle pins`. |
| `KoboldsCandle/Art/dot.tga` | New: a filled round dot, 64 x 64, white on transparent (giver markers). `pin.tga` and `pin_ring.tga` unchanged. |
| `tools/make_art.py` | Writes `dot.tga` too (`ART_FILES['dot']`). Re-running it rewrote the two old files from the same deterministic drawing (`test_reveal.py` checks them against it). |
| `tests/lua/map_mock.lua` | 284 checks. |
| `tests/py/test_reveal.py` | The dot added to the art checks, plus `test_dot_filled_and_round` (22 run, 21 passed, 1 skipped by name). |

`DataMaps.lua` and `make_reveal.py` were not changed.

### The map widget (`NS.Map.create(parent, opts) -> map`)

Exactly the 5b contract: `map.frame`, `:Layout(w, h)` (never below 240 x 160; the map keeps its shape inside, centred),
`:Show(zoneKey | uiMapID | nil)`, `:Current() -> uiMapID, zoneKey | nil`, `:SetMarkers(on)`, `:Highlight(key | nil)`,
`:Refresh()`, `:Rows()`; callbacks `opts.onZone(zoneKey)`, `opts.onGiver(giverKey, hubKey)`, `opts.countText(zoneKey)`.
Extras the tests and the menus use: `:ClickAt(fx, fy, button)`, `:HoverAt(fx, fy)`, `:HoverRows(key)`,
`:ShowRoute(giverKey | nil)`, `:Up()`.

- **Base map**: `C_Map.GetMapArtLayers(id)[1]` (`layerWidth`, `layerHeight`, `tileWidth`, `tileHeight`; the tile
  size is the layer's, 256 only when it gives none or 0, for the base art and the pieces alike) and
  `GetMapArtLayerTextures(id, 1)`: ceil(w / tile) x ceil(h / tile) tiles, textures row by row, each tile cut at the
  layer's edge with texture coordinates (a 1002 x 668 layer = 4 x 3 tiles, the last column 234 of 256, the last row
  156 of 256).
- **No fog**: drawn over the base, the union (exact string, first source wins) of `NS.DataMaps[id]`,
  `KoboldsCandleDB.collect.explored[id]` and what `C_MapExplorationInfo.GetExploredMapTextures(id)` returns now.
  A piece's tiles: numWide = ceil(w / tile), file index (row - 1) * numWide + col, a full tile is tile x tile, the
  last column / row shows w % tile (or a full tile) out of a power-of-two file of at least 16 px (texture
  coordinates pw / fileW, ph / fileH), drawn on ARTWORK (sublevel 0; 1 for a live piece with `isDrawOnTopLayer`).
  A live piece with `isShownByMouseOver` is left out (Blizzard shows it only while the mouse is over its hit rect:
  a hover highlight, not explored ground; counted as `hoverOnly` in the `reveal` row). **The shipped table and the
  saved recordings carry neither flag**, so a hover-only piece in them would be drawn as ground (see the
  screenshot list). A quiet note on a zone-type map the table lacks: "Map pieces for X are not
  known yet ..." when nothing is known, "Drawn from what you have explored ..." when only recordings have it.
- **Zones to click**: children of the shown map of type continent or zone (`GetMapChildrenInfo`) with a sound
  `GetMapRectOnMap(child, shown)`. The point under the mouse is matched first through `GetMapInfoAtPosition` (the
  zone's real shape) when it names one of those children, else the smallest rectangle holding it. Hover:
  `GetMapHighlightInfoAtPosition`'s texture when it gives a file, else a 1 px gold outline of the rectangle; a
  tooltip with the name, `countText` and "Click to open. Right click: the map above." On the world and continents
  each zone's name and `countText` are drawn at its rectangle's centre when the canvas is at least 300 px wide.
- **Clicks**: left on a zone shows it and calls `onZone("m<id>")` (when the data has that zone key); right goes up.
  An "Up" button does the same.
- **Givers**: `NS.Model.hubs(zoneKey, env.side)`, one dot per giver (7 / 9 / 11 px by canvas width), tinted by the
  best of its quests' `Rules.colour` for `NS.env(NS.viewChar())`; a faint ring round a hub of two or more givers.
  Hover lists up to 15 quests ("[level] name" in its colour, then `Rules.stateLine`). Left click: highlight +
  `onGiver(giverKey, hubKey)`. Right click: a menu with Show route / Hide route (when `DB.npc(id).paths[map]`
  exists) and Pin on map / Remove pin. `:Highlight(key)` enlarges the giver, or every giver of a hub and rings it.
- **Route**: one NPC at a time, reset when the map changes; Line objects (`CreateLine`) when the client gives one,
  else dots every 6 px; at most 400 points.
- **Empty states, never an error**: a key with no map (`d<areaId>`, `s<n>`) says "No map for X." and, for a
  dungeon with an entrance, "Its entrance is in Y at x, y: click to show it" (the click shows Y with a gold ring on
  the spot); a map with no art: "The game has no picture for X."; without `GetMapArtLayers` /
  `GetMapArtLayerTextures`: "The map is not available in this client." Every other missing call only removes its
  part (tested one by one, 16 paths).
- `:Rows()`: `map`, `art` (tiles, drawn size), `reveal` (pieces, counts by source), `note`, `empty`, `zone`, `hub`,
  `giver`, `pin`, `route`, `spot`; each with `left` / `right` text and the fields the tests read.
- Pure functions (no frames): `NS.Map.parsePiece`, `pieceString`, `unionPieces`, `layerTiles`, `pieceTiles`,
  `fileSize`, `fit`, `toPixel`, `hitTest`, `onParent`, `giverTone`, `buildModel`, `routeOf`, `worldMap`.

### Pins (`NS.Pins`)

The 5b contract (`add`, `remove`, `clear`, `list`, `find`, `onChange`) plus `rows()`, `legend()`, `onMap(id)`,
`get(id)`, `tip(pin)`, `dress(button, pin, size, parent, px, py)`, `panel(parent)` (legend, count, Clear pins,
`:Layout(w, h)`), `worldRefresh()`, `hookWorld()`, `reset()`, `command(rest)`, `worldOn()`, `artMode()`, `CAP`.

- Saved per character: `settings.pins["Name-Realm"] = { { id, map, x, y, kind, text, quest, key, label, at }, ... }`.
  Read with Core's typed readers on first use; a bad value is dropped or replaced (kind -> "start", a key that is
  not `n:` / `o:` / `i:` + digits -> none, text -> "", a repeated letter -> the lowest free one), a pin without id,
  map or x / y in 0 to 100 is dropped. **Cap: 100 pins a character**; the 101st is refused with a notice
  ("clear some first").
- Letters A to Z, then "27" to "100"; a new pin takes the lowest free one. Ids are never reused. Adding the same
  thing again (same map, kind, key, quest, place) returns the pin it already has.
- Kinds and tints: start gold (ffd100), end green (5ae05a), objective orange (ff6a33), item source blue (73b8ff).
  The flame (`Art/pin.tga`) is anchored with its round body on the spot (texture centre size / 8 above it), the
  letter on the body in black. `settings.pinArt = "plain"`: a tinted square, letter centred.
- A pin on a zone also shows on any map that contains it (its position through `GetMapRectOnMap(pin.map, shown)`):
  a Durotar pin on Kalimdor, an Orgrimmar pin on Durotar if the game reports that rect.
- **The game's world map**, only while `settings.pinsWorld` is on (default): one plain frame of ours per pin,
  `CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())`, `SetFrameLevel(canvas level + 100)`, size 2.6% of the
  canvas's width (at least 16), mouse motion only (`SetMouseClickEnabled(false)`, so map clicks go through) for a
  tooltip. Placed on `WorldMapFrame:HookScript("OnShow")` and `hooksecurefunc(WorldMapFrame, "OnMapChanged")`, hooked
  once (at start, at `ADDON_LOADED` of `Blizzard_WorldMap`, or at the first pin). Nothing is written onto
  `WorldMapFrame` or its canvas and no method of theirs is called except reads (`GetCanvas`, `GetMapID`, `GetWidth`,
  `GetHeight`, `GetFrameLevel`, `IsShown`) and the one `HookScript`: the test records every call and write.
- **Fallback (U9)**: when placing raises an error (pcall), the frames are hidden for the session, the newest pin
  becomes the game's waypoint (`C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))`,
  else a `{ uiMapID, position }` table), and one notice says so; each later pin moves the waypoint to it. Without
  `SetUserWaypoint` the notice says pins stay on Candle's map.
- Settings card "Map pins" (`NS.addSettingsCard`, order 40): "Also on the game's world map", "Plain square pins",
  Clear pins. `/candle pins` (list), `/candle pins clear`, `/candle pins world on|off`, `/candle pins art
  candle|plain`.

## `.toc` lines (for the planning session)

```
CandleMap.lua
Pins.lua
```
After `CandleShell.lua` and before the page files (5b's order). `Pins.lua` calls `NS.command`, `NS.addSettingsCard`,
`NS.on` and `NS.onStart` at load when they exist (Core and the shell first), and works without them.
`CandleMap.lua` reads nothing at load. `Art/dot.tga` is not listed in a `.toc`. Two new files: **the game must be
restarted**, not only `/reload`.

## Tests

```
luajit tests/lua/map_mock.lua KoboldsCandle      # map_mock: 284 checks, 0 failed
python tests/py/test_reveal.py                   # 22 run, 21 passed, 0 failed, 1 skipped (by name, until collected/explored.json exists)
python tools/build.py --test --no-build          # 23 test files: 21 passed, 2 failed (not mine, below)
```
`map_mock.lua` loads the `.toc`'s files with `CandleMap.lua` and `Pins.lua` placed after the shell (whatever the
`.toc` says today), on the real data, and also a light set (Core, kit, shell, `DataMaps.lua`, the two files) with no
quest data. It covers: base tile maths for 1002 x 668 and 512 x 512; piece maths on real rows (Mulgore, Durotar,
Alterac Mountains); **all 572 shipped pieces lay out with one tile per file, inside 1002 x 668, rows and columns
adding up to the piece**; parse / string form / union of pieces; fit at the three sizes; hit testing (smallest wins,
edges, outside) and the game's own answer winning over the rectangle; outline vs highlight texture; a click through
the canvas's own script reaching `onZone` and opening the zone; right click and Up to the world and no further;
Durotar's givers grouped exactly as `Model.hubs` says, hover rows equal to `Rules.state` / `Rules.colour`, the
marker's own scripts (tooltip, `onGiver`), highlight of a giver and of a hub, routes (one at a time, none for an NPC
without a path), the giver menu, markers off and on; recorded pieces added to a shipped map and alone on a map the
table lacks, with the note; the layer's own tile size (128: base art 8 x 6, a 256 piece as two full tiles, a 300 x 100 piece cropped to 44 of a 64 file) and 256 when the layer gives none or 0; a live `isShownByMouseOver` piece left out and an `isDrawOnTopLayer` piece drawn one sublevel up; a dungeon key's empty state and its entrance click; a category and an unknown map; a stub
page at 240 x 160, 360 x 300, 700 x 480 reading `Rows()`; pins add / same twice / find / refuse bad input / remove /
lowest free letter / ids not reused / shown on Candle's map and on the continent / saved per character / junk in the
saved table repaired after a reload / `/candle pins` and `clear` / rows / the 100 cap / numbers after Z / the Settings
card / plain art; world map placement, re-placement on OnMapChanged (continent, another continent, OnShow), the
setting off and on, **no mutating call or field write on the stand-in `WorldMapFrame` or canvas, no data provider,
no pin call, one `HookScript`**; placing failing -> one waypoint for the newest pin, one notice, the next pin moves
it; 16 calls or globals missing in turn (`C_Map.*`, `C_Map`, `C_MapExplorationInfo`, `WorldMapFrame`,
`hooksecurefunc`, `GameTooltip`, `GetCursorPosition`); the source has no Blizzard pin / provider / super-track /
quest automation identifier, no `goto`, no `bit.`, no field assignment on `WorldMapFrame`.

**Failures in other sessions' tests (reported, not touched)** in the same run:
- `tests/lua/db_test.lua`: 2 failed ("refresh, nothing renamed", "the collector's signal refreshes; a new title
  resets Chains").
- `tests/lua/now_mock.lua`: 8 failed (Here rows, two width checks at 1010 / 1050 with the pane open, three level-up
  line checks).

## Decisions taken where the plan was silent

1. **The world** = from the player's map, up the parents to the last map below a Cosmic one; 947 (the client's
   Azeroth, from the UiMap table in `notes/map.md`) when the player's map is not known.
2. Zones to click on **any** map, children of type continent or zone only (so a city that the game places inside a
   zone can be clicked; caves and micro maps cannot). Names and counts drawn only on the world and continents and
   only from 300 px of canvas; otherwise they are in the tooltip.
3. `onZone` is called after the widget has itself shown the zone, and only when the data has a zone for that map
   (it also fires for a continent the data keeps as a zone, such as `m947` with no quests).
4. Right click / Up: the parent map; nothing on the top map; for a map the game gives no info for, or an empty
   state, the map shown before (a history of 20), else the world.
5. The reveal also uses what the game reveals now (`GetExploredMapTextures`), not only the saved recordings; the
   note shows only on zone-type maps the shipped table lacks.
6. One marker per giver (not one per hub): hubs are a ring and the grouping of `Rows()` / the highlight.
7. Pins: 100 a character (refused, not rolled over); a pin on a zone also shows on maps containing it; the world map
   side hooks lazily; the waypoint fallback is used for the session once placing failed (not retried).
8. The pin's size on the game's map is 2.6% of the canvas's width: it grows and shrinks with the map's zoom (the
   canvas is scaled as a whole). Not compensated.
9. A new art file `dot.tga` for the givers (the plan allowed one if the widget needed it). The hub ring is
   `pin_ring.tga`.

## Not confirmed in game (each needs the survey's recordings or the owner's eyes)

- **Confirmed 2026-11-15 (Blizzard's source, not the game)**: the overlay tile layout. The planning session had
  `Interface/AddOns/Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua` (wow-ui-source, branch
  `forever`) read: `MapExplorationPinMixin:RefreshOverlays` uses the layer's `tileWidth` / `tileHeight`, file
  `fileDataIDs[(row - 1) * tilesWide + column]`, full tiles but the last of a row / column, which is mod(size,
  tile) or a full tile, the file size from 16 doubling while below the pixel size, texture coordinates 0 .. pixel /
  file, TOPLEFT at (offsetX + tileWidth * (column - 1), -(offsetY + tileHeight * (row - 1))), no scale; ARTWORK
  layer, one sublevel up for `isDrawOnTopLayer`; `isShownByMouseOver` pieces hidden until hovered. `CandleMap.lua`
  does all of that (hover pieces are left out rather than shown on hover). Whether the textures draw in our frame
  is still U4.
- Not confirmed: whether any shipped piece is really a hover-only one (the table cannot say).
- The base tile layout (row by row, full 256 tiles cut at the layer's edge) is recalled from Blizzard's detail layer,
  also not re-read.
- Return shapes: `GetMapArtLayers` (`layerWidth`, `layerHeight`, `tileWidth`, `tileHeight`; layer 1 used),
  `GetMapArtLayerTextures(id, 1)` (file ids, row by row), `GetMapChildrenInfo` (`mapID`, `name`, `mapType`),
  `GetMapRectOnMap(child, parent)` -> minX, maxX, minY, maxY in 0 to 1, `GetMapInfoAtPosition(id, x, y)` -> the
  child under the point, `GetMapHighlightInfoAtPosition(id, x, y)` -> fileDataID, atlasID, texture share x / y,
  texture size x / y and position x / y as shares of the canvas (the atlas is not used), `Enum.UIMapType` (else 0
  Cosmic, 1 World, 2 Continent, 3 Zone).
- That zone layers are 1002 x 668 (the stand-in's figure; the shipped pieces fit it exactly).
- **U4**: that a file data id from those calls or from the reveal table draws through `Texture:SetTexture` in our
  own frame.
- **U9**: whether frames of ours on `WorldMapFrame:GetCanvas()` taint anything; that `WorldMapFrame` has
  `GetCanvas`, `GetMapID` and an `OnMapChanged` method to hook; that the canvas's width and height are in the units
  pins should be placed in.
- `UiMapPoint.CreateFromCoordinates` and `C_Map.SetUserWaypoint` for the fallback (Kobold's Shiny found
  `SetUserWaypoint` on Forever; the point helper is not recorded).
- Strata and levels: our markers at canvas level + 4, our pins at + 8 inside Candle's map; on the game's map pins at
  the canvas's level + 100 (above Blizzard's own pins? not known).
- `SetClipsChildren`, `CreateLine` / `SetStartPoint` / `SetEndPoint` / `SetThickness`, `SetMouseClickEnabled`,
  `SetMouseMotionEnabled`, `GetCursorPosition` with `GetEffectiveScale`: all probed and wrapped, none confirmed.
- The art: that `pin.tga`, `pin_ring.tga` and the new `dot.tga` load (a missing one is a green square: then
  `/candle pins art plain` for pins; the giver dots have no fallback switch yet).
- Every size and position: title at (6, -4), Up button top right, Clear pins and the legend bottom right, note bottom
  left, markers 7 / 9 / 11 px, pins 16 / 20 px on Candle's map.

## Requests for other sessions

- **Planning session**: the two `.toc` lines above; the CHANGELOG bullets and the section 7 entry below.
- **Zones session**:
  1. Seen in a scratch load of every file present in 5b's order (not a committed test): opening the window on Zones
     in list view prints `CandleUI.lua:1968: attempt to index field 'shown'` three times. Trace: `CandleShell.lua:905`
     OnShow -> `refresh` -> `PageZones.lua:712` -> `paintList` (`:708`) -> `UI.table:SetRows` -> `Paint`, before the
     table was ever laid out (`self.shown` is the column list `Layout` sets; in the stand-in a frame's own `shown`
     boolean is there instead, in game it would be nil). It appears only when `Pins.lua` is loaded; I could not
     find out why without editing files I do not own. In map view, and in `map_mock.lua`, nothing errors.
  2. `QuestTable.pin` drops the reason `NS.Pins.add` returns (`nil, why`), e.g. the 100-pin cap. `Pins.add` also says
     it through `NS.notice`, so this is cosmetic.
  3. Create the widget once per page (as `mapFor` does): each `NS.Map.create` adds one `NS.Pins.onChange` listener.
- **Collect session**: `collect.explored[uiMapID]` is read exactly in 3.6's shape (strings); pieces with no file id are
  ignored.

## For PLAN.md section 7 (2026-11-15)

- M5's widget and pins built (`CandleMap.lua`, `Pins.lua`, `Art/dot.tga`), off-game only: `map_mock.lua` 284
  checks, `test_reveal.py` 21 passed + 1 skipped. **Not seen in game.** Candle's own map draws world, continent and
  zone from the client's art layers with every piece of `DataMaps.lua` (plus recorded and currently revealed pieces)
  on top, zones to click with their done / total, quest givers by hub, one NPC route at a time; pins on Candle's map
  and, by setting (default on), on the game's world map as frames of ours on its canvas, with the waypoint
  fallback.
- All 572 shipped reveal pieces lay out at one tile per file id and fill the 1002 x 668 zone layer exactly. The
  layout rule was confirmed against Blizzard's `MapExplorationPinMixin:RefreshOverlays` (wow-ui-source `forever`)
  the same day; the tile size is the layer's `tileWidth` / `tileHeight` (256 only as a fallback). Live pieces with
  `isShownByMouseOver` are not drawn; the shipped table carries no such flag.
- Pins: at most 100 a character, saved under `settings.pins["Name-Realm"]`.

## What the owner should screenshot in game

1. Candle's map on the **world**, a **continent** (Kalimdor) and a **zone** (Durotar): does the art draw (U4), does
   any part look fogged or misplaced, are there seams between tiles, do zone names and counts sit on their zones?
   **A zone drawn with a bright patch over part of it** would be a hover-only piece in the shipped table (it cannot
   tell them apart): note the zone.
2. Hover a zone on the continent: a highlight in the zone's shape (the game's texture) or a gold rectangle?
3. A zone with givers: the dots (or green squares = `dot.tga` did not load), a hub's ring, the hover list, a click
   filtering the table, Show route on Cook Torka or Lar Prowltusk in Durotar.
4. A pin (Pin on map in a quest's details) on **Candle's map and on the game's world map** (M, then the zone and its
   continent): the flame with its letter, sitting on the giver; the same with `/candle pins art plain`.
5. **Any "action blocked" or "interface action failed" message** while the game's map or quest log is used with
   pins on it (U9). If so: `/candle pins world off`, and tell me.
6. A dungeon in the zone list (Map view): the empty state and its entrance click.

## CHANGELOG bullets (Unreleased)

- Added: Candle's own map (M5): world, continents and zones drawn fully explored from the game's own map pieces;
  click a zone to open it (right click goes up), each zone shows its done / total, quest givers as dots grouped by
  hub with their quests on hover, and one NPC's walking route on request.
- Added: map pins: "Pin on map" puts a candle-flame pin with a letter, coloured by kind, on Candle's map and (setting,
  on by default) on the game's world map; at most 100 a character; `/candle pins`, `/candle pins clear`; plain
  square pins as a fallback. If the game's map refuses them, the newest pin becomes the map's waypoint.
- Added: `Art/dot.tga` for the quest giver dots.
