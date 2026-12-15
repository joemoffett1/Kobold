# Wave B, builder MAPWIN: hand-back (2026-11-20)

Candle's own window: zoom and pan on its map, full screen, coordinates in the status line, the layer host for PEOPLE
and DUNGEON, a "Game's map" button, the dungeon's map on open. Design: `notes/window.md` section 0 (written first),
details in section 14. **Off-game tests only: nothing here has been seen in game.** No new `.toc` file: `/reload`
is enough.

## What was built

- **Zoom** (`CandleMap.lua`): the wheel over the map steps 1, 1.25, 1.6, 2, 2.5, 3.2, 4x about the cursor (the point
  under it stays). The canvas grows and moves inside the clipping map frame; its mouse area is cut to the part shown
  (`SetHitRectInsets`), so the wheel over the list still scrolls the list. Only a map with a picture zooms.
- **Pan**: a left press moving more than 4 units is a drag (pans while zoomed, does nothing at 1x) and never a click;
  a still press is a click as before.
- **Back to 1x**: a double click while zoomed (0.35 s, 6 units; the first release is still a click), the "Zoom 2x,
  reset" chip at the map's top right (shown only while zoomed), `/candle view zoom reset`. Any other map (zone change,
  picker, map click, right click up) is 1x again.
- **Marks keep their size** at every zoom (marks, badges, rings, flags, arrow, body, the widget's own giver dots and
  pins): placed at the zoomed canvas, never scaled. Marks whose centre is off the part shown are hidden (no mouse
  there). A zoom step re-places the frames from the kept marks model; the merging is worked out again once the zoom
  has been still 0.2 s (`Window.ZOOM_QUIET`), as `WorldMarks.lua` does. A pan builds and places nothing: it shows /
  hides the frames already placed and places the layers.
- **Full screen**: "Full screen" in the bar (left of Close) fills the screen less 16 a side (UIParent's size, else
  `GetScreenWidth/Height`); it then reads "Restore". The size and place to go back to stay in `candleWin.w/h/x/y`;
  `candleWin.full` through `rdBool`; the corner is hidden and the bar does not move the window while full; the full
  size is worked out again at each open.
- **Coordinates** at the right end of the status line, anchored to it (the character text's right edge is anchored to
  their left): "Cursor 45.2, 61.8 · You 44.0, 60.1", 0-100 one decimal; the cursor's while over the part shown, the
  character's while on the map shown; read by the character's 0.1 s ticker, text set only when it changes.
- **Layer host**: `NS.Window.mapLayer{ key, level, build, place, hide }`, `NS.Window.layerDirty(key)` (no key = all)
  as RULES.md, adjusted to the coordinator's 2026-11-20 message: holder = frame of ours, child of the map frame,
  covering the part shown (not scaled with the zoom), clips its children, `EnableMouse(false)`, frame level = marks'
  frame level + `level` (`level` may be 0 or down to -10: under the marks; at most 240, the arrow is +250). `ctx.toPixel`
  answers px from the holder's left, py from its top (down), nil outside. place after every map paint, zoom, pan, on
  open, and coalesced on the next frame after `layerDirty`; hide when the window closes or the map shows nothing. A
  layer's errors are kept and shown in `/candle view`, never raised. `NS.Window.onShown` unchanged.
- **Game's map** chip left of "Marks" in the breadcrumb, shown only while `type(NS.WorldMap.openGame) == "function"`;
  the call is made on the chip's own line inside its click closure (WAYBACK's static check); a `false, why` answer or
  an error goes in the chip's tooltip (red line) and `/candle view`.
- **Dungeon**: on a fresh open, on the follow after a zone change, and on `NS.Dungeon.onChange` (heard once when it
  exists; followed while the window shows the dungeon or is free to follow), `NS.Dungeon.here()` sets
  `state.instance` (`State:setInstance`) and the map shows its floor's map; "Floor: <name> (1 of 2)" chip at the map's
  top left cycles floors when there are two or more; the breadcrumb reads "<dungeon> › back to <zone>" and its click
  leaves it; any zone pick leaves it. Without `NS.Dungeon`, or `here()` nil / raising: exactly today's behaviour.
  `here()` is never called per frame.
- **`/candle view`** (status), `/candle view full`, `/candle view zoom <n>|reset`: window size / full / screen read,
  map id, zoom, centre, merge zoom, marks hidden off the part, pans, merges, wheel and hit-rect calls present, the
  coordinates, every layer (level, built, placed / hidden counts, last placing and what it returned, last error), the
  game's map button and last answer, the dungeon probe. Through `NS.print` (saved in `collect.said`).
  ("/candle window" was not usable: `toc_mock` pins it as a removed word of the old view.)

## Files changed (no file added; `.toc` unchanged)

- `KoboldsCandle/CandleMap.lua`: zoom / pan pure functions (`Map.zoomStep`, `clampCentre`, `zoomAbout`, `viewBox`,
  `toView`, constants), widget `zoom/cx/cy`, `:baseBox`, `:canvasBox` (zoomed), `:View`, `:toView`, `:canvasShows`,
  `:CursorAt`, `:placeCanvas`, `:cullFrames`, `:SetView`, `:ZoomAt`, `:ResetView`, `:dragTo`, `:release`; canvas wheel /
  down / up / update scripts; `opts.onView(how, map)` ("zoom", "pan", "panEnd", "reset", "map" after a right click up);
  Show resets the view on another map; giver dot and pin sizes from the unzoomed width.
- `KoboldsCandle/Window.lua`: everything above (section "MAPWIN" before "Painting"), the bar's Full screen button,
  coordinates text, Game's map chip, the zoom / floor chips, culling in `paintMarkers`, merge zoom, `placeMap` shows
  the dungeon's map, `showWindow` / `later` ask the dungeon, OnShow / OnHide place / hide layers.
- `KoboldsCandle/State.lua`: `instance` field, `setInstance`, `setFloor`, `instanceMap`; cleared by any zone change but
  a follow, and by `fresh` (which then also signals `map`).
- `tests/lua/window_mock.lua`: block `==== MAPWIN` (84 checks), 644 -> 728.
- `tests/lua/map_mock.lua`: section 3b (28 checks), 286 -> 314.
- `tests/lua/state_test.lua`: 14 checks, 72 -> 86.
- `tests/lua/picture_scenes.lua`: scenes `candle-places-zoom`, `candle-max`, `candle-layer`, `candle-dungeon`, inserted
  before the first `Scenes.add("candle-list"...)` call (after `openWindow`, which they use).
- `notes/window.md`: section 0 (the design) at the top, section 14 at the end.

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **41 passed, 0 failed** (was 41).
window_mock 728, map_mock 314, state_test 86, test_picture 452 -> 507 (the four new scenes, all held to the whole
report), toc_mock 328, noauto_test 124 (38 files), world_mock 472: unchanged counts elsewhere.
Picture reports, all clean (0 unresolved, 0 missing calls, 0 text over its box, 0 outside parent / window, 0 zero
size): `candle-places-zoom` (2x about Brill, merged at 2x, 17 marks, 6 off the part shown, cursor and you
coordinates), `candle-max` (full screen, Restore), `candle-layer` (1.6x, a stand-in layer of three named dots, the
Game's map chip), `candle-dungeon` (The Deadmines stood in, floor chip, "back to Undercity"). Existing pictures change
only in the bar: the search box moved left of the new Full screen button.

## Lines for PLAN.md section 7

```
- **MAPWIN (wave B, 2026-11-20; `notes/window.md` 0 and 14; `notes/wave-b-mapwin.md`; off-game tests only, NOT seen in
  game; /reload)**: Candle's map zooms with the wheel about the cursor (1 to 4x in seven steps), pans by dragging,
  back to 1x by a double click or the "Zoom 2x, reset" chip, 1x on any other map; marks keep their size, those off the
  part shown are hidden, the merging is redone 0.2 s after the zoom stops. "Full screen" / "Restore" in the bar (the
  screen less 16 a side; `candleWin.full`). Cursor and character coordinates at the status line's right end. The layer
  host `NS.Window.mapLayer` / `layerDirty` for PEOPLE and DUNGEON (holder not scaled, no mouse, level relative to the
  marks, 0 = under them). A "Game's map" chip calling WAYBACK's `NS.WorldMap.openGame` (shown only when it exists;
  a refusal in its tooltip). The dungeon's map from `NS.Dungeon.here()` / `onChange` on open and on the zone follow,
  a floor chip (`State:setInstance` / `setFloor`). `/candle view` (status), `view full`, `view zoom n|reset`.
  41 test files pass; scenes candle-places-zoom, candle-max, candle-layer, candle-dungeon.
```

## Lines for CHANGELOG.md `[Unreleased]`

```
### Added
- Candle's map zooms with the mouse wheel (up to 4x, about the cursor) and moves by dragging; a double click or the
  "Zoom ... reset" chip shows the whole map again. Marks keep their size at every zoom.
- A Full screen / Restore button on the window.
- The cursor's and your character's map coordinates in the status line.
- A "Game's map" button over Candle's map (when the game's map can be opened from Candle).
- Inside a dungeon Candle's window opens on the dungeon's map, with a floor button when it has several floors.
- `/candle view`: what the window's map, zoom, layers, coordinates and buttons answered; `/candle view full`,
  `/candle view zoom 2 | reset`.
- For other parts of Candle: layers drawn over Candle's map (`NS.Window.mapLayer`).
```

## Assumptions not recorded in PLAN.md (each needs the game)

1. `EnableMouseWheel` and `OnMouseWheel` on a plain Frame (our canvas); `OnMouseDown` / `OnMouseUp` / `OnUpdate` while
   a button is held keep reaching the canvas after the cursor leaves it (else a drag stops at the map's edge).
2. `SetHitRectInsets` on a plain Frame cuts its mouse area (else the zoomed canvas, which reaches under the list and
   the breadcrumb but is clipped there, could take their wheel and clicks; the list's own frames are drawn above it,
   which should win anyway). `/candle view` says whether it exists.
3. `SetClipsChildren` on the map frame clips the canvas's textures and its children's frames (grandchildren
   included) to the map's box.
4. `GetCursorPosition` / `GetEffectiveScale` / `GetLeft` / `GetTop` give the cursor's place in the canvas while zoomed,
   as at 1x (the same calls the hover used).
5. `SetSize` larger than `SetResizeBounds`' maximum (1900 x 1300) is allowed for full screen (only the corner drag is
   bound), and UIParent's `GetWidth` / `GetHeight` are the screen in UI units.
6. Many textures (12 base tiles + reveal pieces) re-placed per zoom step and one `SetPoint` per frame while dragging
   are cheap enough.
7. A press that moves 4 units is a drag: a shaky click that moves more is not a click (also at 1x, where it used to
   count as one).

## What the owner must try in game (`/reload`)

1. `/candle`, wheel over the map: it zooms where the cursor is, up to 4x; the marks and badges stay their size and
   on their places; a moment after the wheel stops, close marks merge or split. Wheel over the list: the list scrolls.
2. Zoomed, drag the map with the left button: it follows the mouse and nothing is clicked. A plain click still clears
   a giver filter / opens a zone. Double-click: the whole map again; the "Zoom ... reset" chip top right does the same.
   Drag past the map's edge: does the drag continue (assumption 1)?
3. Hover marks near the map's edge while zoomed; hover the breadcrumb and the list next to a zoomed map: do they
   still take their hover, wheel and clicks (assumption 2)?
4. Change zone (picker, a zone on the continent, right click up): the map is whole again.
5. "Full screen" (left of Close): the window fills the screen with a small margin; "Restore" puts it back where it was;
   close and open while full: still full. Any part off screen?
6. Status line right end: "Cursor x, y · You x, y" while the cursor is over the map; only "You" when it is not. Do the
   numbers agree with another addon's coordinates?
7. With WAYBACK merged: the "Game's map" chip left of "Marks"; click it out of combat (the game's map opens) and in
   combat (its tooltip should show the refusal, e.g. "in combat: use CTRL-M").
8. With DUNGEON merged, inside a dungeon: `/candle` opens on the dungeon's map; a floor chip when it has floors;
   "back to <zone>" in the breadcrumb leaves it.
9. `/candle view`, then `/reload`, and send the lines (or the saved file): zoom, layers, wheel / hit rect calls,
   coordinates, game's map button, dungeon probe.

Sizes to judge: the zoom steps (1.25 ... 4), drag threshold 4 units, double click 0.35 s / 6 units, merge delay 0.2 s,
full screen margin 16, the chips' places (zoom top right, floor top left, 8 in), the coordinates' text and spacing.

## Needed from files I do not own

- `WorldMap.lua` (WAYBACK): optional, `/candle map debug` could add the lines of `NS.Window.statusLines()` (a
  function returning strings), so one command answers both maps.
- The command word `view` is new; if another builder registers `view`, one must rename.
- `tests/lua/picture_scenes.lua`: my four scenes are inserted before `Scenes.add("candle-list"` (the first real call;
  the first literal `Scenes.add(` text is in the header comment), since they use `openWindow` defined just above.
- Note: one throw-away empty file `/tmp/x.py` was created by mistake in the shell's temp folder (outside the copy);
  left untouched as the rules say to delete nothing outside the copy.
