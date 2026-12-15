# Candle's marks around the game's minimap (`MiniMarks.lua`), 2026-11-20

**M1-055 (2026-12-13):** `/candle mini status` was removed; `/candle mini` alone says on or off; `MM.status()` stays for the tests.

Wave B, item MINI (`notes/own-window-plan.md` 4.4; overlay plan stage 3, T1). One Opus agent in
`_agents/b/mini/kebolds-candle`. **Off-game tests only: nothing of this note has been seen in game.** A new `.toc`
file (37 files): **the game must be restarted.**

## 1. What it draws

Exactly what `Marks.build` (the one model of what a map draws) gives for the character's own zone
(`Model.hereZone(env)`), with the game's map's saved layer switches (`WorldMap.layers("game")`: take, log, spots on;
not yet, done, might be off), cut to what lies inside the minimap:

- givers of quests that can be taken ("!"), turn-ins ready (yellow "?") and in progress (grey "?");
- the objective places of tracked quests (Marks.lua's tracked rule, not forked: an untracked held quest's places and
  its in-progress turn-in do not show; a ready "?" always shows; `env.tracked == nil` shows every held quest's);
- **the quest open in Candle's window** (while the window is shown, `WorldMarks.openQuest`): its places show
  inside the range as on the maps; when none of them is inside, its NEAREST place (a giver mark or a badge) is held
  on the rim in its own direction, the same art, one level higher. No arrow.

The same art as the maps: `Skin.mark` for a giver (no count beside it on the minimap), `Skin.badge` for a place (the
quest's colour, the sign of its kind). Merging of givers is View's, at the distance one mark covers on the minimap at
the zoom in use (worked out again when the zoom changes).

## 2. Geometry

Everything is in the zone map's units: the character from `C_Map.GetPlayerMapPosition(<zone map>, "player")`
(0..1), each mark from the model (0..100). The map's size in yards from `C_Map.GetMapWorldSize(map)` when the
client has it (not recorded on Forever), else from `C_Map.GetWorldPosFromMapPos(map, <corner>)` at (0, 0) and
(1, 1) (recorded as answering in probe P7), with `CreateVector2D` when it exists, else a plain `{ x, y }` with
`GetXY`. **Assumed**: the world position's x runs north-south and its y east-west (the modern client's convention),
so the width is the difference of the two y and the height the difference of the two x. Cached per map.

- offset (yards): east = (mx / 100 - px) x width, north = -(my / 100 - py) x height;
- turned when `rotateMinimap` is "1" (`C_CVar.GetCVar`, else `GetCVar`): right = e cos f + n sin f, up = -e sin f +
  n cos f, with f = `GetPlayerFacing()` (taken as radians, 0 north, counter-clockwise; facing west puts north on
  the right);
- pixels: x (half the minimap's width / the radius in yards);
- shown when the centre lies within half the minimap less half a mark (round), or within the square for
  `GetMinimapShape() == "SQUARE"`; any other shape (corners, sides) is drawn as round and the status says so.

**The radius table is an estimate** (`MiniMarks.RADIUS`, yards from the centre to the edge, zoom 0 to 5): outdoors
233.33, 200, 166.67, 133.33, 100, 66.67; indoors 150, 120, 90, 60, 40, 25 (half the diameters the original game's
minimap is known to show, as minimap addons ship them; from memory, not a Forever value). Zoom from
`Minimap:GetZoom()`; a zoom past the table takes its last value; indoors from `IsIndoors()` (missing: outdoors).
`/candle mini radius <yards>` sets the owner's own value for the zoom and the place (indoors / outdoors) he is in
now (`settings.miniMarks.radius.o3` and the like), which beats the table.

## 3. Frames, mouse, levels

- One holder, `KoboldsCandleMiniMarks`, a child of `Minimap`, `SetAllPoints(Minimap)`, no mouse; its level is
  Minimap's own + 5 (`MiniMarks.LEVEL`, a guess; `/candle mini level <n>`). Places + 1, givers + 2, the rim mark + 3.
- Marks are Buttons of ours in the holder, at most 60, one pool (a frame is a giver or a place as needed). A giver
  is 14 px (16 px frame), a place 12 px (`MARK_PX`, `SPOT_PX`, guesses; `/candle mini size <px>`). Only that area
  takes the mouse. The right button passes through to the minimap (`SetPassThroughButtons("RightButton")`, never
  called in combat: made in combat, called when it ends, as on the game's map).
- On `Minimap`: getters only (`GetZoom`, `GetZoomLevels`, `GetWidth`, `GetHeight`, `GetFrameLevel`, `IsVisible`,
  `IsShown`). No hook, nothing written, no method that changes it. `tests/lua/mini_mock.lua` fails on anything else.

## 4. When work happens

- One look every 0.2 s while switched on (`C_Timer.After` chained; with no timer an `OnUpdate` of ours gated to
  0.2 s). A look reads a few getters; it **re-places** only when the position, the zoom, the size, the shape, the
  rotate setting, the facing (when turning) or the model changed: at most 5 re-placings a second, none while
  standing still.
- The **model** (`Marks.build`) is built again only when the zone, its map, `NS.envVersion()`, the layers, the open
  quest or the merge distance changed, or after a quest event (`QUEST_LOG_UPDATE`, `QUEST_ACCEPTED`,
  `QUEST_TURNED_IN`, `QUEST_REMOVED`, `QUEST_WATCH_LIST_CHANGED`, `PLAYER_LEVEL_UP`, `UPDATE_FACTION`,
  `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`, a layer switched), at most once a second (`MODEL_WAIT`).
- Counted in `MiniMarks.stats()`: looks, idle looks, placings, model builds, frames made.
- Nothing drawn (and the status says why): switched off, no `Minimap`, the minimap hidden, `IsInInstance()` true,
  not in a zone Candle has, no position on the zone's map, no size for the map, no width for the minimap.

## 5. Hover and click

Hover: the maps' lines (`Marks.giverTip` / `Marks.spotTip`, inked as on the game's map) with a last line: "Click:
show in Candle" (giver), "Click: open the quest in Candle" (place), "Open in Candle: its nearest place is further
away" (the rim mark). Left click on a giver: `WorldMap.openMarker` (Candle's window at the zone, the list showing
that giver's quests), as a mark on the game's map does. Left click on a place: Candle's window with that quest open.
Right click: nothing of ours.

## 6. Commands

```
/candle mini [status]           what each call answered, the zoom, the radius used, what was placed, the counts
/candle mini on | off           the switch (on by default; saved as settings.miniMarks.on)
/candle mini radius <yards>     yards to the edge for the zoom and place you are on now; radius reset clears yours
/candle mini indoors auto|in|out which radius table: as IsIndoors() says (auto), or the one you choose
/candle mini size <px>          a giver mark's size (6 to 40; places follow, 12 / 14 of it)
/candle mini level <n>          our frames' level above the minimap's (0 to 500)
```

The word `marks` may follow `mini` (`/candle mini marks on`). `/candle minimap` stays the minimap BUTTON's
(`WindowEntry.lua`). Saved: `settings.miniMarks = { on, radius = { o0..o5, i0..i5 }, size, level }`, all read
through the typed readers (junk is dropped).

## 6b. Review fixes (2026-11-20, `notes/review-wave-b.md` M1, M3, M7, M8, M11; off-game only)

- **M1, turning**: while rotate is on and marks are drawn, an `OnUpdate` of ours (the spinner, `MM.spinning()`) reads
  `GetPlayerFacing` every frame and, when it changed, moves the drawn marks to where the new facing puts them, from
  their offsets in yards kept at the placing (`d.e`, `d.n`): positions only, no model build, no table or string. A
  round minimap needs nothing more (what is inside does not change as it turns); a square one is also placed again by
  the 0.2 s look, and a mark turned past a corner is hidden until then. The look itself turns them too when it sees
  the facing changed. **Rotate on with no facing number: nothing is drawn** ("the minimap turns with you ... but
  GetPlayerFacing gives no number"), never north-up marks on a turned minimap. `stats().spins` counts.
- **M3, indoors**: `/candle mini indoors auto | in | out` (`settings.miniMarks.indoors`, typed reader `rdEnum`, default
  auto = `IsIndoors()`). The status says which table was used and what `IsIndoors()` said, e.g. "indoor table (you
  chose in; IsIndoors() said false)". `/candle mini radius` saves under the place chosen.
- **M7, idle**: a look compares what it read with the last placing value by value (no key or signature strings),
  `gcall` and the getters make no table or closure, the call notes are written only while the status runs, the game
  map's layer switches are kept (WorldMap.layers makes a new table each call) and asked again after its settings
  signal, a quest event or 2 s, and "nothing can be drawn" for the same reason does nothing the second time. A
  placing touches only what changed (size, look, level, place, shown). Measured (stand-in, JIT off, one vector
  answered for the position): an idle look 2.447 KB before, 0.000 KB after; in an instance 0.516 KB before, 0.000
  after; an unchanged re-place after a model build: 22 widget calls before, 0 after.
- **M8**: the minimap hidden hides our marks and the status says "nothing drawn: the minimap is hidden".
- **M11**: a mark whose parts (`Skin.mark`, `Skin.badge`) cannot be made: hidden, and no other made until `/reload`
  (`MM.broken`, a status line); before, one more frame on every look (10 in 10 looks).

## 7. Tests and pictures

`tests/lua/mini_mock.lua` (132 checks): the guard itself; the geometry alone; Gornek's mark at a known distance at
zoom 0, 3, 5 (gone), past the table, indoors, with the owner's radius and after reset; rotate with facing west and
south, off again; every mark drawn inside, every giver inside drawn; standing still 5 s (no placing, no build),
moving every frame 2 s (9 to 11 placings), six quest events (one or two builds); hover and click on a giver and a
place; the tracked rule (untracked: none of its places; tracked: drawn); the open quest far away (one rim mark,
on the rim, toward its nearest place, above the others, gone when the window closes); the map's size from
`GetMapWorldSize`, from the corners with plain vectors and with `CreateVector2D`; nothing drawn and the status
saying why for an instance, no map size, no Minimap, no position; the minimap hidden (no placing); the switch, the
status lines (saved under `collect.said`), size, level, a bad word, a bad radius; junk saved settings; a square and
a corner shape; every getter answering junk; no `C_Timer` (OnUpdate, about 5 looks a second); nothing tracked by a
look, a hover or the status. After every part: nothing but getters on `Minimap`, no key written on it.

Pictures (`python tools/picture.py mini-marks | mini-rim`, both reports clean): a 198 px stand-in minimap (square:
the picture cannot clip to a circle; the round edge is drawn as dots) near Brill, three tracked quests: 6 givers,
6 places of A Putrid Task; and the same far away with A Putrid Task open in Candle's window: one badge on the rim
toward its places.
