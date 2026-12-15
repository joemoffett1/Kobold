# A zoomable, detailed map with caves: the plan (P2-031, written 2026-11-21)

**Steps 1 to 7 of section 9 are built. The probe (step 1) was run in game on 2026-11-26 (decisions P2-031-D5 to
D11); steps 3 to 7 were built on 2026-11-27, off-game tests only, not seen in game: `notes/terrain.md` says how
they work and where they differ from this plan (a widest canvas, the painted map kept under the ground, the
"Caves" switch off by default). The owner's list of things to try is `notes/terrain-in-game.md`.** This is the plan the ticket asks for first. Research behind it:
`notes/terrain-map-research.md`. The owner's yes to OpenMap's data: decision P2-031-D1 (answered 2026-11-22).

## The ten-line summary

1. Far out, Candle's map stays the painted map it draws today. Nothing changes at 1x.
2. Zoom in far enough and the painted picture is swapped for the game's own minimap pieces, which are sharper.
3. Those pieces are already in every player's game files. Candle ships only a list of numbers saying which piece goes where.
4. Only the pieces on screen exist: at most 64 at a time, reused as you pan.
5. The zoom goes much deeper than today's 4x: down to a view about 150 yards across.
6. Zoom close to a cave or mine and its layout appears over the ground, drawn from the game's own files too.
7. The "where" data comes from OpenMap and TerrainWorldMap (both MIT, both credited). No picture is shipped.
8. The data lives in Kobold DB, about 0.2 MB; as a new optional folder `KoboldDB_Maps` if you say yes (P2-031-D4).
9. Five things must be tried in game before the build, with one new probe command (section 6).
10. Three questions are on the board for you: unexplored land (D2), dragging past a zone's edge (D3), the new folder (D4).

## 1. What the player sees

| Zoom | What is drawn | Change from today |
|---|---|---|
| 1x up to the switch | the painted zone map, the reveal pieces, marks | none |
| past the switch | the game's minimap pieces for that ground, marks on top | new |
| close to a cave | the cave's layout over a dimmed patch of ground | new |
| continents and the world | the painted map only, 4x at most | none |
| a dungeon's map | as today (its own tiles) | none |

- Marks, pins, the route line, coordinates and the "you" marker keep working: they are placed by map position, which does not change.
- The zoom chip reads the zoom as today; one new switch, "Detailed terrain", goes in the Marks menu (on by default).
- A second switch, "Caves", goes beside it (on by default).
- This is Candle's own window only. The game's map window is not touched (hard rule).

## 2. Zoom levels and the switch point

Facts used: one minimap piece covers 533.33 yards and is 256 pixels wide; a painted zone map is 1002 pixels wide;
zones are 790 yards (Ironforge) to 10,133 yards (The Barrens) wide, most about 3,500 to 4,200
(`kobold-db/sources/dbc/UiMapAssignment.csv`, build 1.60.1.70938).

| Item | Choice (agent call) | Why |
|---|---|---|
| Zoom steps | today's 1, 1.25, 1.6, 2, 2.5, 3.2, 4, then 5, 6.4, 8, 10, 12.8, 16, 20, 25, 32, 40, 50, 64 | the same 1.25 rhythm, so the wheel feels the same |
| Deepest zoom on a zone | the last step whose view is still 150 yards wide or more | deeper than that even cave pictures blur |
| Deepest zoom without the data part, or with the switch off | 4x, as today | the painted map is mush past that |
| Switch to detail | when BOTH: 6 pieces or fewer span the view, AND the painted map is stretched past 1.25 times its own size | the first keeps the count under 64; the second means detail only replaces a picture that has started to blur |
| Switch back | one step earlier than the switch in (the rule is checked per step, so it cannot flicker) | steps are discrete |

Worked examples (map box 660 wide, the usual window):

| Zone | Width in yards | Detail from | Deepest zoom |
|---|---|---|---|
| Ironforge | 791 | 2x | 5x |
| Elwynn-sized zone | about 3,500 | 2x | 20x |
| Silverpine Forest | 4,200 | 2x | 25x |
| The Barrens | 10,133 | 3.2x | 64x |

Full screen (box about 1,500 wide) the painted map is stretched at once, so detail starts at 1.25x on most zones.

## 3. Many pieces, only those on screen

| Item | Plan |
|---|---|
| Where they are drawn | plain textures on the map's canvas (`CandleMap.lua`), between the painted base and the marks |
| Pool | the widget's own pool (`take` / `hideUnused`), new pool names `detail` and `cave` |
| How many | at most 64 terrain pieces; at most 200 cave pictures, nearest the view's centre first |
| Which ones | the pieces whose square overlaps the part shown, plus none outside it |
| When the set is worked out | on a zoom step, and on a pan only when the view crosses into a new row or column of pieces |
| A pan inside the same pieces | moves the canvas only, as today (nothing built, nothing placed) |
| The painted base and reveal pieces in detail mode | hidden (their textures stay in the pool) |
| Leaving the map or closing the window | every detail texture hidden; their file set to nothing so the client may free them |

Expected cost (estimates, nothing measured):

| What | Estimate |
|---|---|
| Lua work per zoom step | up to 64 pieces placed: well under a millisecond |
| Lua work per pan frame | one range check; a new row or column re-places up to 64 textures |
| Texture memory (the client's, not Lua's) | 64 pieces of 256 x 256: about 3 MB if compressed, about 22 MB if not |
| Lua memory for the data at rest | about 0.2 to 0.3 MB (kept as packed text, opened per continent and per cave when first needed) |
| Shipped size | about 0.2 MB (OpenMap's three files are 30 KB + 8 KB + 117 KB) |
| The real unknown | the hitch when the client first loads a piece from disk during a fast pan: probe 5 |

## 4. Where the detail comes from, and the calls that draw it

All pictures are the client's own files, drawn by file number. Candle ships numbers and positions only.

| Layer | The client's files | Who says which file goes where |
|---|---|---|
| Outdoor ground | the minimap's terrain pieces, one per 533-yard square | OpenMap `Minimap.lua` (about 1,700 squares, two continents); TerrainWorldMap `mapdata_tiles_continents.lua` as the cross-check and for Zephras Isle |
| Caves the game drew no map of (about 247) | the minimap's pictures of each cave model | OpenMap `CaveMinimap.lua` |
| Caves the game painted a map of (39) | 12 map tiles each, the same shape as a zone map | OpenMap `Caves.lua` |

How a map point becomes a piece: the zone's rectangle in world yards comes from the client's own table
(`UiMapAssignment`, 61 rows; the workshop's formula already reproduces 74 flight points to two decimals), shipped
with the data, so no game call is needed for it. Column = floor(32 - worldY / 533.33), row = floor(32 - worldX / 533.33).

| Call | Used for | State on this client |
|---|---|---|
| `Texture:SetTexture(number)` | every piece | **confirmed** for minimap pictures of a dungeon model (PLAN 7, 2026-11-20: 211409 to 211411 drew); **not tried** for outdoor ground pieces: probe 1 |
| `Texture:SetTexCoord(l, r, t, b)` inside 0..1 | cropping | **confirmed** (the painted map uses it) |
| `Texture:SetTexCoord` with values outside 0..1 | cave pictures (their data uses up to 8 and down to -7) | **not tried**: probe 2 |
| `SetTexture(number, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")` | cave pictures: nothing drawn outside the picture; smooth when stretched | **not tried**: probe 2 |
| `Texture:SetRotation(radians)` | cave pictures are turned | **answers** (PLAN 7: the player arrow); not seen on a map picture: probe 2 |
| `SetClipsChildren`, wheel, drag, `SetHitRectInsets` | the zoomed canvas | built in wave B; the owner has not yet reported on them (`notes/wave-b-in-game.md`) |
| A canvas 16 to 64 times the map's box | deep zoom | **not tried**: probe 4 |
| A test that a file NUMBER exists | hiding a missing piece | **none known** (PLAN: a missing file is a green square and Lua cannot tell): probe 3 looks for one |
| `C_Map.GetWorldPosFromMapPos` | not needed (rectangles are shipped) | answers; its axis order is still unconfirmed, which is why the plan avoids it |

## 5. Caves and mines: the placement data

| Question | Answer |
|---|---|
| What is needed | per cave: continent, its box in world yards, and per picture: file number, centre, side in yards, turn, crop |
| Where from | OpenMap, `OpenMap/Data/Forever/CaveMinimap.lua` and `Caves.lua`, generated by its own tools from wago.tools and the client (build 1.60.1.70245) |
| Licence | MIT, "Copyright (c) 2026 OpenMap contributors"; its text says the licence covers code, data tables and tools and does not cover its shipped textures. Read again 2026-11-21 at `github.com/openmap-world/openmap` (`LICENSE`, README) |
| The owner's yes | P2-031-D1: "Yes: caves come sooner, with OpenMap credited" |
| Credit | a section in `NOTICE.md` of both repos with repository, commit, MIT notice, what was taken; a credit line in Kobold DB's ledger (its build fails without one) |
| Size | 117 KB + 8 KB as published; about 247 caves and 2,000 to 2,500 pictures (a summariser's count, to be counted by the importer) |
| Floors | none named: pictures are listed lowest first and drawn in that order |
| **Must be left out** | entries whose file is a path into OpenMap's own "mended" pictures: those are its shipped art, not MIT. The importer drops them and counts them. Where the path ends in a number, that number is the client's original file and is used instead, flagged, and looked at in probe 2 |
| Also left out | `DungeonMinimap.lua` (points at OpenMap's pictures) and `MinimapLOD.lua` (its shrunken copies) |
| Check off-game | every cave picture's file number must be a row of the client's own `WMOMinimapTexture` table (97,172 rows, already in the workshop); outdoor numbers are in no table, so OpenMap and TerrainWorldMap are checked against each other square by square |
| Lives in | **Kobold DB**, not Candle: its plan already names a `minimap_tile` table and both sources, and it is map data any Kobold addon could draw |
| Shipped as | recommended: a new part, `KoboldDB_Maps` (one generated file), an OPTIONAL dependency of Candle: without it the map is today's map. **Asked: P2-031-D4** (Candle's rule: no new dependency without the owner's yes) |

Why a part of its own (the recommendation): the core part is 65 KB and Shiny loads it too; this would triple it for an addon
that never draws a map. It follows the owner's ruling that each addon ships the parts it needs.

When a cave shows: it starts to appear when the view is 4 times the cave's longer side and is fully drawn at 2
times (OpenMap uses 4 and 1.8). Under it, the ground inside the cave's box is dimmed so the layout reads.
Where a cave has both a painted map and minimap pictures, the painted map is used.

## 6. What must be tried in game first (the probes)

One new look-only command, `/candle terrain probe`, drawing in a frame of Candle's own and saving what it can read
to `collect.survey`. Each line is one thing to look at and say yes or no to.

| # | Try | Looking for |
|---|---|---|
| 1 | Draw the nine ground pieces around the character by number (stand in Elwynn Forest) | a seamless 3 x 3 picture of the ground you stand on, not green squares; north at the top |
| 2 | Draw one cave (Fargodeep Mine) from its minimap pictures with the wrap words, the smooth filter, the turn and the crop | the mine's tunnels in one piece, no stray squares or smears around each picture; then the same cave from an "unmended" original number |
| 3 | Set a number that is no file, then read back `GetTexture()`, `IsObjectLoaded()`, `GetSize()`, and `C_Texture.GetFileTextureInfo` if present | any answer that differs from a real piece (so a missing piece can be hidden instead of green) |
| 4 | `/candle view zoom 16`, then 32 and 64, on a zone and pan around | the map still draws, marks stay put, no error, no slowdown |
| 5 | With 64 pieces shown, drag fast across a zone | whether the game stutters or pieces pop in late; `/candle terrain probe` reports the worst frame time it saw |
| 6 | Draw one painted cave map's 12 tiles by number (Fargodeep Mine) | the painted cave map, as the dungeon tiles looked on 2026-11-20 |
| 7 | Stand at a known spot and compare the piece under the "you" marker with the minimap | the ground lines up with the marker (checks the row and column rule and the continent numbers 0 and 1) |

Probes 1 and 2 decide whether the idea works at all. 3 to 7 decide details.

**Built 2026-11-22 (`KoboldsCandle/TerrainProbe.lua`; the owner's list, one line per probe with what good and bad
look like: `notes/terrain-in-game.md`).** How the command differs from the table above:

- Probes 1, 6 and the placed cave of probe 2 take their file numbers as typed arguments (`ground <9>`,
  `tiles <12>`, `cave <file x y side turn ...>`): the research on file holds no such number and step 1 downloads
  nothing. `/candle terrain probe where` prints the column and row the nine ground numbers are looked up from.
- Probe 2 without arguments draws four of Fargodeep Mine's minimap pictures (the client's own
  `WMOMinimapTexture` table, WMO 996) four ways: plain, with the wrap words and smooth filter, turned, cropped
  outside 0..1. That answers the calls; the cave in one piece waits for step 2's placement data.
- Probe 4 is the probe's own canvas (`zoom 16 | 32 | 64`), not `/candle view zoom`: the map's deeper zoom is step 4.
- Probes 4 and 5 use 64 consecutive minimap pictures from the same table as stand-ins for ground pieces.

## 7. Files

| File | Change |
|---|---|
| `kobold-db/build/maps/` (new: fetch at a pinned commit, import, cross-check) | new |
| `kobold-db/sources/openmap/`, `sources/terrainworldmap/` (the fetched files and their licence texts) | new |
| `kobold-db/schema/minimap_tile.json`, `cave.json`, `cave_picture.json` | new |
| `kobold-db/KoboldDB_Maps/` (`.toc`, generated `DataTerrain.lua`) | new part |
| `kobold-db/KoboldDB/KoboldDB.lua` | accessors: tiles of a continent, a map's world rectangle, caves in a rectangle |
| `kobold-db/NOTICE.md`, `kobolds-candle/NOTICE.md` | the two credits |
| `KoboldsCandle/Terrain.lua` | **new**, logic only: zoom cap, switch rule, pieces for a view, caves for a view, cave fade |
| `KoboldsCandle/TerrainProbe.lua` | **new**: the probe command (may be removed after) |
| `KoboldsCandle/CandleMap.lua` | longer zoom steps, the per-map cap, the `detail` and `cave` pools in `paint` and `placeCanvas` |
| `KoboldsCandle/Window.lua` | the two switches in the Marks menu; merge-zoom still follows the zoom |
| `KoboldsCandle/DB.lua` | thin readers over the new accessors (nil when the part is absent) |
| `KoboldsCandle/KoboldsCandle.toc` | the two new files; `KoboldDB_Maps` under `## OptionalDeps` (game restart) |
| `CHANGELOG.md`, `PLAN.md` section 7, `notes/terrain-in-game.md` | the record and the owner's list |

## 8. Tests that run off-game

| Test | Holds |
|---|---|
| `tests/lua/terrain_test.lua` (new) | the switch rule and zoom cap per zone size; the pieces for a view (count never over 64, right rows and columns at a zone's corners); cave fade; no game call in `Terrain.lua` |
| `tests/lua/map_mock.lua` | in detail mode the base and reveal textures are hidden, pieces are set by number, a pan inside the same pieces creates and places nothing, pools are reused |
| `tests/lua/window_mock.lua` | the switches; with the part absent the zoom stops at 4x and nothing new is drawn |
| `tests/lua/picture_scenes.lua` | scenes `candle-terrain` and `candle-cave` (pieces as labelled boxes): no unresolved region, no missing call |
| `tests/lua/toc_mock.lua`, `noauto_test.lua` | the new files load in order; nothing new can act on the game |
| Kobold DB tests | every cave file number is in `WMOMinimapTexture`; no shipped value is a path; the two outdoor sources agree or the difference is listed; every source has a credit; part size under 0.5 MB |

## 9. Order of work (each step could be one ticket)

| # | Step | Repo | Needs the owner |
|---|---|---|---|
| 1 | The probe command with a handful of numbers, and its list of things to try | Candle | yes: run it once |
| 2 | Fetch, import, cross-check and pack `KoboldDB_Maps`; credits | Kobold DB (a ticket under PRD-003) | no |
| 3 | `Terrain.lua` and its tests (logic only) | Candle | no |
| 4 | Deeper zoom steps and the per-map cap | Candle | to look |
| 5 | Ground pieces drawn, the switch, the "Detailed terrain" switch | Candle | to look |
| 6 | Caves from minimap pictures, the "Caves" switch | Candle | to look |
| 7 | The 39 painted cave maps | Candle | to look |
| 8 | Whatever D2 and D3 are answered with (hiding unexplored ground; dragging past the edge) | Candle | no |

Step 2 waits for D4 only for where the file is packed. Until D2 and D3 are answered the build follows their
recommended options (show everything; stop at the zone's edge). Steps 2 and 3 can run beside step 1. Steps 4 to 7 wait for probes 1, 2 and 4.

## 10. Risks, and what would stop it

| Risk | Effect | What then |
|---|---|---|
| Outdoor pieces do not draw by number (probe 1) | no detailed ground | **the idea stops here**; caves alone could still go over the painted map |
| Wrap words or crop outside 0..1 refused (probe 2) | cave pictures smear at their edges | crop inside 0..1 with a worked-out size instead; more maths, same data |
| A wrong or missing number draws a green square and cannot be detected | green patches | the cross-checks above; a `/candle terrain report` line the player can send; the switch turns it all off |
| The data is from build 70245 or 70291, the client is newer | a few pieces wrong after a patch | the build lists every disagreement between the two sources and the client's table |
| Other languages lack the painted cave tiles (reported by OpenMap for esMX, ruRU, itIT; not checked) | green cave maps there | step 7 stays behind its own switch; minimap-picture caves do not have this problem as far as known |
| Hitch on first load of pieces | stutter on a fast pan | lower the cap from 64, or load a ring ahead only when the pan is slow |
| Very large canvas misbehaves (probe 4) | deep zoom breaks | draw the pieces in a holder the size of the part shown instead of on the grown canvas (same logic file) |
| TerrainWorldMap's Yatlas ancestry | a licence doubt on its CODE | only its generated data is read, and only as a cross-check plus Zephras Isle; OpenMap is the main source |
| Zephras Isle and the new zones | may be in neither source | those zones keep the painted map; the importer says which |

## 11. Not in this plan

- Detail on continents and the world (they would need Candle to ship shrunken art, which it does not do).
- The inside of dungeons from minimap pieces: that is P2-030 and P3-028, and uses the same drawing once built.
- City buildings' interiors (TerrainWorldMap has them; later).
- A "you are here" inside caves beyond today's marker (it works wherever the game gives a position).
- Anything on the game's own map window.

## 12. Not confirmed

- Exact counts of squares, caves and pictures (read through a summariser; the importer will count).
- Which commit of each source will be pinned (none fetched yet).
- That OpenMap's continent numbers 0 and 1 are Eastern Kingdoms and Kalimdor (they match the client's map ids; probe 7).
- The unit of the "turn" value (taken to be radians, as OpenMap passes it straight to the call).
- Every frame-time and memory figure in section 3.
