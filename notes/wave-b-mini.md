# Wave B, builder MINI: minimap marks (hand-back, 2026-11-20)

Copy: `../_agents/b/mini/kebolds-candle`. Off-game tests only: **nothing seen in game.** No
commit, no push, nothing copied to the game. Design and details: `notes/minimarks.md`.

## What I built

`KoboldsCandle/MiniMarks.lua` (new, last in the `.toc`): Candle's quest marks around the game's minimap, our own
placement, no library.
- **What shows**: `Marks.build`'s model for the character's own zone (`Model.hereZone`) with the game's map's saved
  layers, cut to what is inside the minimap: "!" givers, yellow / grey "?" turn-ins, and the places of TRACKED
  quests (Marks.lua's tracked rule, not forked). The quest open in Candle's window: when none of its places is
  inside, its nearest one is held on the rim (same art, no arrow). Art: `Skin.mark` and `Skin.badge`.
- **Geometry**: character and marks both in the zone map's units (`C_Map.GetPlayerMapPosition` and the model); the
  map's yards from `C_Map.GetMapWorldSize`, else `C_Map.GetWorldPosFromMapPos` at two corners. Radius per zoom /
  indoors from ONE table of estimates (`MiniMarks.RADIUS`), overridable per zoom with `/candle mini radius
  <yards>`. Turned with `GetPlayerFacing` when `rotateMinimap` is "1". Round, or square when `GetMinimapShape()`
  says "SQUARE".
- **Frames**: a holder of ours (child of `Minimap`, no mouse) and up to 60 small Buttons in it. On `Minimap`:
  getters only, no hook, nothing written.
- **Work**: a look every 0.2 s; re-placing only when something moved (at most 5 a second, none standing still);
  the model only when what it is built from changed or a quest event came (at most once a second). Counted in
  `MiniMarks.stats()`.
- **Hover / click**: the maps' hover lines plus a hint; a giver opens Candle's window at that giver
  (`WorldMap.openMarker`), a place opens that quest.
- **Switch**: `/candle mini on | off | status | radius <yards> | radius reset | size <px> | level <n>` (also
  `/candle mini marks ...`). On by default. `status` prints what every call answered, the zoom, the radius used and
  where it came from, the map's size and how, what was placed, the counts, and why nothing is drawn (instance, no
  position, ...). **I registered the word `mini`**: `/candle minimap` belongs to the minimap button in
  `WindowEntry.lua`, which I do not own.

## Files

| File | Change |
|---|---|
| `KoboldsCandle/MiniMarks.lua` | new (logic and drawing in one file; the geometry is `MiniMarks.geo`, pure functions) |
| `KoboldsCandle/KoboldsCandle.toc` | `MiniMarks.lua` after `WorldMarks.lua`; header comment line "16. MiniMarks.lua ..." and "# 37 files." |
| `tests/lua/toc_mock.lua` | the file count 36 -> 37 (line 87), nothing else |
| `tests/lua/mini_mock.lua` | new, 132 checks, strict `Minimap` stand-in |
| `tests/lua/picture_scenes.lua` | two scenes `mini-marks`, `mini-rim` (and their helper), at the end, before the command-line block |
| `notes/minimarks.md`, `notes/wave-b-mini.md` | new |

`noauto_test.lua` needed no change (39 files, all rules pass).

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **42 passed, 0 failed** (41 before + the
new `mini_mock`: 132 checks). `toc_mock` 330 checks (37 files), `noauto_test` 39 files 126 checks, `test_picture`
452 -> 466 (the two new scenes; every other count unchanged). Pictures: both reports clean (0 unresolved, 0 calls
missing, 0 text over its box, 0 outside, 0 zero size).

## Lines for PLAN.md section 7

```
- **Minimap marks (wave B, MINI; 2026-11-20; `notes/minimarks.md`; off-game tests only, NOT seen in game)**: new
  `MiniMarks.lua` (37 files: restart the game). Marks.lua's model for the character's zone (the game's map's
  layers and the tracked rule) drawn around the minimap, inside its edge only; the quest open in Candle's window
  keeps its nearest place on the rim. Both positions in the zone map's units: `C_Map.GetPlayerMapPosition` and the
  model; the map's yards from `C_Map.GetMapWorldSize`, else `C_Map.GetWorldPosFromMapPos` at two corners (world x
  taken as north-south: assumed). Yards to the edge per zoom are ESTIMATES (outdoors 233, 200, 167, 133, 100, 67;
  indoors 150, 120, 90, 60, 40, 25), the owner's `/candle mini radius <yards>` beats them per zoom. Turned with
  `GetPlayerFacing` when `rotateMinimap` is 1; square for `GetMinimapShape() == "SQUARE"`. A holder of ours on
  Minimap (getters only on it), marks 14 / 12 px at Minimap's level + 5 (guesses). A look every 0.2 s, re-placing
  only on movement (at most 5 a second), the model only on change (at most once a second). `/candle mini on | off
  | status | radius | size | level`. 42 test files pass (mini_mock 132 checks).
```

## Lines for CHANGELOG.md `[Unreleased]`

```
### Added
- Candle's quest marks on the minimap: quest givers, turn-ins and the places of your tracked quests near you, the
  same marks as on the maps; the quest open in Candle keeps its nearest place on the minimap's edge. Hover for the
  quests, click to open them in Candle. /candle mini on | off | status; /candle mini radius <yards> if the marks
  sit too far in or out at a zoom.
- One new file: restart the game.
```

## Lines for CLAUDE.md

"The `.toc` lists 36 files" -> "37 files"; after `WorldMarks.lua` (the same marks on its canvas ...) add: "and
`MiniMarks.lua` (the same model around the minimap, our own placement; `/candle mini`, `notes/minimarks.md`)".

## Assumptions not recorded in PLAN.md (each to be checked in game)

1. **The radius table** (yards from the centre to the edge per zoom, indoors and outdoors): from memory of the
   original game's minimap, not a Forever value. The most likely thing to be wrong.
2. `Minimap:GetZoom()` is 0 for the widest view and counts up (PLAN.md records "GetZoom (5 of 6 levels)" without
   saying which way).
3. `C_Map.GetMapWorldSize` may not exist; then the corners of `C_Map.GetWorldPosFromMapPos`, whose world x is taken
   as north-south and world y as east-west, and which is taken to accept a vector made by `CreateVector2D` or a
   plain `{ x, y }` table at (0, 0) and (1, 1). If the two axes are swapped, marks east and west of you sit too
   close or too far by the map's width / height ratio (about 1.5).
4. `GetPlayerFacing()` is radians, 0 = north, growing counter-clockwise; `rotateMinimap` reads "1" when on.
5. `IsIndoors()` tells the minimap's indoor zoom; without it outdoors is assumed.
6. `GetMinimapShape` is the global other addons define for a square minimap; any shape but "SQUARE" is drawn round.
7. `C_Map.GetPlayerMapPosition` answers on the zone's map when the character stands in a sub-map of it (a cave, a
   town map); else nothing is drawn there and the status says "no position".
8. Mark size 14 px, place 12 px, frame level Minimap + 5: guesses (a minimap button of another addon might sit
   under or over them).
9. A frame of ours with `SetAllPoints(Minimap)` follows the minimap when another addon moves or resizes it.

## For the owner in game

1. Copy the addon and **restart the game** (one new file).
2. Stand near a town with quests to take: "!" marks on the minimap where the givers are, the same as on Candle's
   map. Type `/candle mini status` and send the lines (or `/reload` and the saved file: they are kept under
   `collect.said`).
3. **Check the radius** (the main unknown): find a quest giver whose "!" shows on the minimap, walk until the
   game's own dot or the person's name on the minimap and Candle's "!" should be at the same place. If Candle's
   mark sits nearer the centre than the real person, the radius is too large: `/candle mini radius <smaller>`;
   further out, too small. Do it at two or three zoom levels (the minimap's + and -), and once indoors. Send the
   values you settle on (status prints them under "yours").
4. Track a quest whose objectives are nearby: its badges appear around you; untrack it: they go. A quest ready to
   hand in: its yellow "?" stays either way.
5. Open a quest in Candle's window whose places are far away: one of its marks sits on the minimap's edge, on the
   side where they are; close the window: it goes.
6. Hover a mark (the lines as on the map), click a "!" (Candle opens at that person), click a badge (Candle opens
   at that quest). Right-click on a mark: the minimap's own right click should still work; say if not.
7. Turn on "Rotate Minimap" in the game's options: the marks should turn with the minimap as you turn.
8. Enter a dungeon: nothing drawn; `/candle mini status` says "in an instance".
9. If marks sit under or over another addon's minimap buttons, `/candle mini level <n>`; if too small or large,
   `/candle mini size <px>`. `/candle mini off` turns it all off.
10. Watch for lag while running: `status` gives looks, placings and model builds.

## Needed from files I do not own

- `WindowEntry.lua` (the `minimap` command, around line 372): for `/candle minimap marks on|off|status` as the brief
  wrote it, forward that word: at the start of the handler, `if tostring(rest):lower():match("^%s*marks") and
  type(NS.MiniMarks) == "table" then NS.MiniMarks.command(rest) return end`. Until then the word is `/candle mini`.
- `tests/lua/toc_mock.lua` (optional, beyond what the new file forced): `before("WorldMarks.lua", "MiniMarks.lua")`
  and `"MiniMarks"` in the list of namespaces checked at line 139.
- `PLAN.md`, `CHANGELOG.md`, `CLAUDE.md`: the lines above.
