# The detailed map: how it works (P2-031 steps 3 to 7, built 2026-11-27)

**Off-game tests only. None of this has been seen in game.** The plan is `notes/terrain-map-plan.md`; what the
owner has to try is the first section of `notes/terrain-in-game.md`. This note says what the code does.

## In ten lines

1. Far out, the map is the painted map, as before. Nothing changes at 1x.
2. Zoom into a zone and, from a switch point on, the game's own minimap pieces are drawn as the ground.
3. The wheel then goes deeper than 4x, to a view about 150 yards across.
4. Only pieces on screen exist: at most 64, and a piece still on screen keeps its picture while you drag.
5. New pieces are set a few a frame (12), never all in one frame.
6. Close to a cave the game painted a map of, that painted map is laid on the cave's place.
7. Caves made of minimap pictures are built but switched OFF: one cave only partly joined in game (P2-031-D7).
8. Two switches in the Marks menu: "Detailed terrain" (on) and "Caves" (off).
9. Without the folder `KoboldDB_Maps` none of it exists: same steps, same 4x, same menu as before.
10. Nothing is detected, guessed or downloaded: only file numbers from the data are ever drawn.

## Files

| File | What it holds |
|---|---|
| `KoboldsCandle/Terrain.lua` | arithmetic only, no game call: zoom steps, the deepest zoom, the switch point, squares on screen, cave fade, the pool |
| `KoboldsCandle/CandleMap.lua` | the drawing: section "the detailed ground: drawing", `Map.terrainOf`, `proto:terrainSync`, `terrainFill`, `terrainOff` |
| `KoboldsCandle/WorldMap.lua` | the three switches (`WM.terrain`, `WM.setTerrain`, `WM.hasTerrain`) and the two menu rows |
| `KoboldsCandle/Window.lua` | hands the switches to the map; `/candle terrain`; puts the detail away when the window closes |
| `KoboldsCandle/DB.lua` | `DB.ground`, `DB.caves`, `DB.caveMaps`: defined only when the data folder is installed |
| `tests/lua/terrain_test.lua` | the arithmetic on the real data (108 checks) |
| `tests/lua/terrain_mock.lua` | the map in the window on the real data (100 checks) |
| `tests/lua/nomaps_mock.lua` | the map without the data folder: exactly as before |

## Zoom levels and the switch point

| Item | Value | Where |
|---|---|---|
| Steps | 1, 1.25, 1.6, 2, 2.5, 3.2, 4, then 5, 6.4, 8, 10, 12.8, 16, 20, 25, 32, 40, 50, 64 | `Terrain.STEPS` |
| Deepest zoom on a zone | the last step whose view is still 150 yards wide, and whose canvas is no wider than 32,768 | `Terrain.maxZoom` |
| Deepest zoom elsewhere | 4x, as before: continents, the world, dungeon maps, no data folder, "Detailed terrain" off | `proto:maxZoom` |
| Detail starts | when 6 squares or fewer span the view AND the painted map is stretched past 1.25 times its size; never at 1x | `Terrain.detail` |

| Zone (map box 660 wide) | Width in yards | Detail from | Deepest zoom |
|---|---|---|---|
| Durotar | 5,288 | 2x | 32x |
| Elwynn Forest | 3,471 | 2x | 20x |
| The Barrens | 10,133 | 3.2x | 40x (64x by the 150-yard rule; see below) |

**The canvas limit is new, not in the plan.** At 64x in the usual window the canvas would be 42,240 wide. The
widest canvas seen drawn, clipped and dragged in game is 32,768 (the probe, P2-031-D9). So no step that makes a
wider canvas is offered: The Barrens stops at 40x in the usual window, and full screen stops earlier. It is one
number, `Terrain.MAX_CANVAS`; raise it once a wider canvas has been seen.

## The pieces

| Item | How |
|---|---|
| Which squares | those that overlap the part shown, cut to the zone's own rectangle (`Terrain.squares`) |
| Where a square sits | from the zone's rectangle in world yards (`DB.mapWorld` at the map's corners); column = floor(32 - west / 533.33), row = floor(32 - north / 533.33), the rule the owner saw right on 2026-11-26 |
| The pool | `Terrain.newPool(64)` / `Terrain.assign`: a square still wanted keeps its texture; one no longer wanted gives it up; a new one takes a free texture |
| A zoom step | every piece is placed again (the canvas changed size); pictures are not set again |
| A pan | one range check. Pieces are worked out again only when the view crosses into a new row or column, and then only the new ones are set |
| The fill | new pictures are queued, nearest the middle first, and 12 are set per frame by a frame of ours that has a script only while some wait |
| Under the ground | the painted map stays, so open sea (no piece in the data) and pieces not yet set show the painted map, not a hole |
| Over the ground | the reveal pieces are left out (P2-031-D2: zoomed in, everything shows); marks, pins, the route, "you" are untouched: they are placed by map position, which does not change |
| Put away | below the switch point, on another map, with the switch off, or with the window closed: every texture hidden and its file set to nothing |
| Dragging | stops at the zone's edge (P2-031-D3): the map's own clamp, unchanged |

The calls are the ones the probe made in game on 2026-11-26, in the same order: `SetTexture(number)` then
`SetTexCoord(0, 1, 0, 1)` for a ground piece.

## Painted cave maps (39 in the data)

- Drawn when the view is less than 4 times the cave's longer side, whole at 2 times, on the cave's own box in
  the world, over dimmed ground. Twelve tiles in the data's order, four across and three down, cut at the right
  and bottom edge like a zone's map.
- Every painted map's box has the shape of a zone's map (3 : 2), checked on the data.
- **The "you" mark needs nothing new.** The game gives a world position inside an outdoor cave (seen in Skull
  Rock, 2026-11-26), the zone's map shows that position, and it falls inside the cave's box, so the mark the
  window already draws lands on the painted cave map. Whether it lands on the right corridor is for the owner
  to look at.
- **Floors are not handled.** Where two painted maps lie over each other (Tiragarde Keep, Fargodeep Mine,
  Blackrock Mountain, The Master's Cellar, Ban'ethil Barrow Den, Maraudon) only the first in the data is drawn.
- A cave that has both a painted map and minimap pictures shows the painted map only.
- Switch: `/candle terrain painted off`. There is no menu row for it.

## Caves made of minimap pictures (248 in the data), behind "Caves", off by default

Each picture is drawn exactly as the data lists it, with the calls the mine-pictures probe proved (P2-031-D6), in
the probe's order:

1. `SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")`
2. `SetTexCoord(0, u1, v0, 1)`
3. `SetRotation(turn)`
4. its square: centre (north, west), side in yards, placed on the zone's map

Pictures are drawn lowest first, as listed. A cave shorter than 94 yards fades in as if it were 94 yards, so the
small ones are whole at the deepest zoom (agent's call; half of the caves are under 75 yards). At most 200
pictures at once, whole caves only, nearest the middle first.

**The turn direction is one line:** `Map.CAVE_TURN_SENSE = 1` in `KoboldsCandle/CandleMap.lua` (line 521 today).
Change it to `-1` and every cave picture turns the other way. Nothing else has to change.

### What to compare in a cave you can walk

Why this is not settled: the one cave tried in the probe (a crypt in Duskwood) joined on its right half and
overlapped itself on its left. The likely cause is floors stacked on top of each other, which a flat picture
cannot separate. A one-level cave tells us whether the placing and the turn are right.

1. Marks menu: tick "Caves".
2. Open Durotar and zoom all the way in (32x) on map position 41, 68. The data has a cave there of five
   pictures, all on one level by the look of the numbers (cave 196). I think that is the cave in the Valley of
   Trials; the data does not name it, so that is a guess.
3. Walk into that cave with Candle's map open. Compare three things with the game's minimap:

| Look at | Good | Bad, and what it means |
|---|---|---|
| Do the pictures join into one cave | walls meet, no doubled room | rooms lie over each other or apart: the placing is wrong, or it has floors |
| Does the cave point the same way as on the minimap | the entrance faces the same way | it is the mirror image, or turned: the turn direction. Tell me which way; the fix is the one line above |
| Is your arrow in the corridor you stand in | yes | the cave is right but shifted: the centre rule is wrong |

Other one-turn caves in Durotar's data, if that one is not walkable: cave 187 at 28, 12 (11 pictures) and cave
191 at 24, 57 (7 pictures).

## The switches

| Switch | Where | Default | What it does |
|---|---|---|---|
| Detailed terrain | Marks menu, `/candle terrain detail` | on | off: the painted map only, 4x at most, as before the ticket |
| Caves | Marks menu, `/candle terrain caves` | **off** | on: caves made of minimap pictures are drawn when zoomed close |
| Painted cave maps | `/candle terrain painted` only | on | off: no painted cave map; the ground stays |

Saved with the mark layers (`KoboldsCandleDB.settings.worldMap`: `terrainDetail`, `terrainCaves`,
`terrainPainted`). The two menu rows exist only when the data folder is installed. `/candle terrain` alone says
the switches, the zone's width, the switch point, the deepest zoom and how many pieces are drawn.

## A missing file cannot be told (P2-031-D8)

A file number that does not exist draws as a solid green square, and no call tells it from a real one. So
nothing here tries: only numbers from the data are set, and a green square is something to report (zone, zoom,
where on the map), then fixed in the data.

## Not confirmed

- That 64 ground pieces coming in a few at a time while dragging is smooth (the probe's first version set all
  of them again on every move; the fixed probe measures the right thing: `notes/terrain-in-game.md`).
- That the painted base under the ground never shows at a seam.
- That a painted cave map reads well at half strength while it fades in.
- That other languages have the painted cave tiles (OpenMap reports esMX, ruRU and itIT lack some; not checked).
- That `SetAlpha` and a draw sublevel on a turned, cropped cave picture behave (the probe used neither).
- That the frame's `OnHide` runs when the window closes (the window also calls `terrainOff` itself).
- Every cave from minimap pictures, until one has been compared in game.

## Not done

- Floors of a painted cave (a way to pick the lower one).
- A cave name on the map.
- Detail on continents and the world (the plan leaves it out).
- The probe's file is still in the `.toc`; it goes when the owner says the map is right.

## Wanted from Kobold DB

Nothing blocks. Three things would make this simpler or better:

| Want | Why |
|---|---|
| `KoboldDB.caveMaps(zone)` on `KoboldDB` itself | today it is only `KoboldDB.Maps.caveMaps`; Candle reaches into the part's table |
| A floor number (or "same cave as") on painted maps that share a box | so the upper floor is the one drawn and the lower can be picked |
| A name on each minimap-picture cave | to tell the owner which cave to walk, and to label it |
