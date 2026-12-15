# The map click (slice S22, 2026-12-13)

The owner saw in game on 2026-12-12: "clicking the map does not move to another map" (the in-game checklist of
Kobold's Compendium, section "Candle's window, seen 2026-12-12"). Off-game the click works.

**The cause is NOT established.** Nothing below was seen in game. This note says what was read, what each possible
cause has for and against it, what was changed against each, and the one look in game that settles it. The work was
reviewed the same day (`docs/work/kobolds-compendium/research/own-window/review-S22.md` in the workspace); its
findings are taken in here.

## What is recorded about the look

- The sentence above, and nothing else: not which map was shown, not which button, not what was open. The same look
  also covered the search view, the All quests table and the Maraudon dungeon map.
- The window opens on the map of where the character stands: a zone, a city, or inside a dungeon that dungeon's
  picture (`Win.openOn` / `Win.openHere`). None of those lists a zone to click.
- The owner's saved file (read in place, not copied): no click log was ever saved, and no caught error is in it.
  On 2026-12-12 nothing saved either, so the absence proves nothing. Its one print of the window's status is from
  2026-11-21 (window 1100 x 660, the map part 714 x 476, five layers). The removed wiki probe's leftovers say the game
  has `C_Map.GetMapInfoAtPosition`, that a frame has `SetMouseClickEnabled`, and that the game's own map canvas has
  `NavigateToCursor` and `NavigateToParentMap`; the probe's "enter a zone by click" and "right click out" were never
  tried.
- **Nothing printed the click log.** The log was added on 2026-12-12 for `/candle view`, and the status lines lost
  their slash word the next day (M1-055). `/candle view` alone printed its usage line only. The hand-over list that
  says `/candle view` keeps "map clicks:" was wrong; audit 1 was right.
- A click on Candle's own map changing the map, by either button, on any map, has never been seen in game.

## The click path, as read

`CandleMap.lua`: the canvas (a plain frame, mouse on) has OnMouseDown / OnUpdate / OnMouseUp. A release calls
`release` (a press that moved is a drag, a double release while zoomed resets the zoom, anything else is a click),
then `ClickAt` (a guarded call of `clickAt`, logged). A right click calls `Up` (the parent map; from a picture of a
place, the map shown before, else the world). A left click asks `areaAt` for the zone under the cursor:
`C_Map.GetMapInfoAtPosition` first, then the rectangles of the zones the map lists (`C_Map.GetMapChildrenInfo`,
continents and zones with a sound `C_Map.GetMapRectOnMap`), and shows it; the window's `onZone` then moves the list
(a zone with quests) or just repaints. On a picture of a place the game is not asked and a left click opens nothing.

Over the canvas, from the bottom: the widget's own mark and pin layers, the window's marks layer (quest marks:
Buttons that take the mouse; objective badges: hover only), the flags, the corpse, the arrow, the map's buttons
(the coordinates, the reset, full screen, "Game's map"), the layers' holders (people and places, the dungeon's;
`Win.makeHolder`, no mouse), and, only while a popup is open, the full-screen catcher.

## The candidates

| # | Candidate | For | Against | What was done |
|---|---|---|---|---|
| 1 | A left click on the map the window opens on has nothing to open, by design: a zone or city map lists no zones (the client's own map table has no zone under a zone), and the game's answer was used only for a zone in the list. | Follows from the code alone, needs no difference in the client. Another addon written for Forever, installed in the owner's game folder, says in its code that the game's call names "a neighbour drawn on" a zone map (KNOWN on disk, not seen by us). The owner compares with the game's map. | His words do not say which map or button. | A left click now also opens a zone or a continent the game names under the cursor that is not the map shown and not the map above (`areaAt`, `otherArea`). Where the game names the map shown, the map above, or nothing, a left click still opens nothing. |
| 2 | A right click over a quest mark is kept by that frame (the marks registered for the left button only). Over a pin it REMOVES the pin, and the map does not move. | The same other addon passes the right button on from its own map pins by a call of its own, "so a right click goes on to the map" (KNOWN on disk, not seen by us). A zone map can hold many marks; the owner has pins. | Marks and pins cover a small part of a map: it cannot fail every time. | A quest mark hands a right click to the map (`Win.passClick`, `map:PassClick`); a pin hands on a left click. A pin's right click still removes the pin (left as it is; the print says so when the mouse is over one). No protected call is used. |
| 3 | An objective badge (click off, hover on) still takes the click on Forever. | Unknown either way. `notes/wave-b-people.md` lists it as an assumption. | Nothing recorded. | Should a badge get a click, it hands it to the map. The print names what has the mouse. |
| 4 | A press that moves 4 units or more before the release was a "drag": never a click, nothing happened on the whole map, and nothing was logged. | A real hole: a click lost this way left no trace. | It cannot fail every time; a right click has no press and cannot slip. | On the whole map (1x) a press that slipped up to 12 units is a click (`Map.SLIP_PX`); farther, or zoomed in, it is a drag as before, and a drag at 1x is now counted and logged. |
| 5 | An error inside the click path was swallowed (the owner's client shows no Lua errors). | A real hole. | No line that raises was found by reading. | An error in `clickAt`, in `release` or in a click handed on is counted, logged, saved with Candle's other caught errors and said once in chat (`NS.caught`). |
| 6 | The click works and the map then goes back by itself (the window showing its own zone again). | Happened once before (review W1). | Every sequence traced in the code stays, a picture of a place too. | Nothing changed. `mapclick_mock.lua` clicks, fires the game's events, waits, and requires the map to stay (a copy with W1 undone fails it). The print counts the maps shown since the last click and the zone the window last asked for. |
| 7 | The game's calls answer differently on Forever (no zones listed for a continent, no sound rectangle, another shape). The click from a continent into a zone has never been seen in game, and the stand-in proves nothing about the client's answers. | Not known. | Documented calls, documented shapes, two fall-backs. Nobody reported the zone names missing on the continent, and nobody reported seeing them either. | With candidate 1's change the game's own answer under the cursor opens the zone even when the list is empty. The print shows the game's raw list (how many, which types, how many left out for no rectangle, a missing or failing call) and what it names under the cursor, with its type. |
| 8 | Another frame has the mouse over the map, so the canvas never gets the click. | Would explain every click failing. Happened once in this window (2026-11-21, the zone list). | By the code, and by `mapclick_mock.lua` part B (real rectangles, strata and levels, 384 points), nothing of ours over a continent takes the mouse, and over a zone map only the marks, pins and the map's own buttons do. A frame of another addon or of the game cannot be ruled out off-game. | Nothing changed. The print counts presses that reached the map, entries of the mouse onto it, and names what the mouse is over. |
| 9 | He was inside the dungeon (Maraudon was looked at the same evening): on a dungeon's picture a left click opens nothing, and a right click goes to the map shown before, else the world, never to the dungeon's zone. (The reviewer's candidate.) | Read in the code. | A right click does move to another map there. | Left as it is. The print says "a picture of a place (a dungeon)" when one is shown, where a right click goes from it, and whether the character is inside a dungeon. The log told a right click off a picture as "no map above" even when it moved; it now tells the move. |

Read from the code alone, candidate 1 is the most likely meaning of the owner's sentence (he opened the window, it
showed where he stood, he clicked the map, nothing happened), with candidate 2 behind a right click that did nothing
over a mark. That is a reading, not a finding.

## What changed

- `CandleMap.lua`: `areaAt` and `otherArea` (candidates 1 and 7; the map above is refused, so a left click never goes
  up a level); `Map.SLIP_PX` and the drag's log in `release` (4); `ClickAt`, `release` and `PassClick` report an
  error (5, `fault`); `PassClick` and the pin's left click (2, 3); `afterClick` tells the window after a left click
  into a map Candle has no zone for (the world map into a continent); the click log keeps what the click was made
  ON, what the game named, why a named map was not opened and how the click came; `count`, `clickLines`,
  `clickReport`; the model keeps the game's raw list (`model.raw`); the hover asks the game only when the cursor, the
  map shown or its size changed (before the review a mouse resting on a zone map asked 20 times a second).
- `Window.lua`, three places marked S22: the mark's click in `markerWidget`; `Win.passClick`; `Win.clickLines` with
  the `clicks` word in `Win.statusCommand`. `/candle view` prints its usage and the click lines, `/candle view
  clicks` the click lines alone. The whole status (`Win.statusLines`) is still printed by nothing (M1-055;
  `shellfix_mock.lua` holds that). `Win.clickLines` reads `w.catcher`, `w.marks`, `w.mapUi`, `w.mapHost`,
  `w.mapArea`, `w.markerPool`, `w.mapZone`, `Win.layerList`, `Win.popupShown`, `Win.artShown`: if the layout change
  moves one, nothing breaks, the print says "ANOTHER FRAME" or "not readable" for that part.
- `tests/lua/mapclick_mock.lua`: part A on the shared stand-in, part B on the stand-in with real geometry, where a
  click is given to the frame on top at the cursor. The rules of part B (what takes the mouse, which frame is on
  top, which button a Button gets) are written out there; they are how the game is TAKEN to work, not Forever facts.
  The stand-in differs from the client's own map table in two places the test leans on: Darkspear Islands is a zone
  there (a battleground-type map in the table, so not a zone to click in game), and Azeroth has a parent.

## The print

One click a line, the newest first: a saved line is cut at 600 characters (`Core.lua`), and the log on one line lost
its newest clicks there from the fifth click on (review, must-fix 1). Six clicks are kept. The lines:

```
map clicks: presses N, releases N, drags N, handed on by a mark or pin N, errors N, presses dropped N, the mouse came onto the map N times, a map was shown N times since the last click; the last N clicks follow, newest first
last click: left on map 1414 at 0.40, 0.55 (4 zones to click; the game names map 1413 there): into map 1413
1 before: right on map 1411 at 0.50, 0.50 (0 zones to click): into the map above, 1414
2 before: left on map 1411 at 0.50, 0.50 (0 zones to click; the game names map 1411 there (the map shown)): this map has no zone to click
map shown: ... (zone key, kind, type, parent), zones to click N, zoom; a right click goes to: ...
the game's list of maps under this one: N listed (type 3 xN; a zone is type 3, a continent 2), N kept as zones to click, N left out for no sound rectangle; answered
cursor: x, y of the map; the game names map N Name (type T)[, why it is not opened]; a left click here would open ...
map frames: canvas: shown, visible, mouse, strata, level, rect; its box: ...
mouse is over: WHO (its name): shown, visible, mouse, strata, level, rect        (one line a frame)
over the map: quest marks shown N, badges shown N, of them taking the mouse N; popup ..., its catcher shown ...; zone of the list ..., the window last asked the map for ..., inside a dungeon ..., a dungeon's picture shown ..., view ..., window shown ...
```

## The one look in game

After `/reload` (no new file, so no restart), standing outdoors, not in a dungeon:

1. Open Candle's map. Left click the middle of the map. Right click an empty spot of the map.
2. If the continent shows: left click a zone on it.
3. Keep the mouse on the map, type `/candle view clicks`, then `/reload`. Say which of the three clicks was "the bug".

Nothing to copy: the lines are in the saved file (`collect.said["view clicks"]`) and in chat. `mouse is over:` is
the frame under the mouse when the command is typed, not at the click: the mouse must stay.

How to read it:

| The print says | Then |
|---|---|
| `presses 0, releases 0` after the clicks | The clicks never reached the map (candidate 8 or 3). `mouse is over:` names the frame that has them; `the mouse came onto the map 0 times` says the map never had the mouse at all. |
| Releases fewer than presses | A release went to another frame. |
| Fewer click lines than releases, `errors` above 0 | An error on the way (candidate 5); its text is in a click line and in chat. |
| `left on map <a zone> (0 zones to click; the game names map <the same> there (the map shown))` | Candidate 1: there was nothing to open there. Compare with the game's own map at the same place. |
| `the game's list ...: 0 listed` on a continent, or `N listed` with `0 kept` | Candidate 7: the list, the types or the rectangles differ on Forever; the line says which. |
| `... the game names nothing there): no zone under the cursor` on a zone's picture | The game's answer and the rectangles both missed. |
| `the game names map N there (a map of type T, not a zone or a continent)` | The game named a map Candle does not open (a battleground-type map, for one). |
| `into map <id>` and the map on screen did not change | Candidate 6 or the paint. `map shown:` says what the widget holds, `a map was shown N times since the last click` whether something showed another, `the window last asked the map for` which. |
| `a drag, not a click` | Candidate 4, a long slip. |
| `handed on by a mark or pin` above 0 | Candidate 2 or 3 was met and handled. |
| `right on map <id> ...: no map above` on a zone | The game gave the zone no parent map (`map shown:` has the parent it read). |
| `map shown: none ... a picture of a place (a dungeon)`, `inside a dungeon YES` | Candidate 9: he was in a dungeon. |
| `mouse is over: A PIN OF THE MAP` | A right click there removes the pin (candidate 2). |

## For the merger

**CHANGELOG.md, under `## [Unreleased]`:**

- Candle's map: a right click on a quest mark goes out a map like anywhere else on the map, a click that slips a
  few pixels still counts, and a neighbouring zone or a city the game shows on a zone map can be clicked. Not seen in
  game.
- `/candle view clicks` prints what the last six clicks on the map met, one click a line, so one look in game can
  tell why a click did nothing (`/candle view` alone prints its words and the same lines).

**PLAN.md, section 7, one entry:**

> 2026-12-13, S22 (the map click; `notes/hub-mapclick.md`). The owner's "clicking the map does not move to another
> map" (2026-12-12): cause NOT established; nine candidates listed. Built, off-game only, none of it seen in game: a
> left click opens a zone or continent the game names under the cursor that is not in the list of the map shown
> (never the map above); quest marks, badges and pins hand the map a click that is not their own; a press that slips
> up to 12 units on the whole map is a click; errors on the click's way go to `NS.caught`; `/candle view clicks`
> prints the click log, the game's raw list and what has the mouse. ASSUMED, not seen: that the game names another
> map under the cursor of a zone map, and that a Button taking the mouse keeps a button it did not register for
> (both KNOWN only from another addon's code for Forever); that a frame with clicks switched off lets them through.
> SEEN so far: nothing; a click on Candle's own map changing the map has never been seen in game.

**The plan:** its S17-b ("click the next zone at a zone's edge") is done by S22's `otherArea`; what is left of it is
the look in game.

## Assumed, not seen in game

- That the game names a neighbour, a city or any map other than the one shown under the cursor of a zone map.
- That the game's own map goes to the map that call names (Blizzard's map code as recalled, not seen on Forever).
- That a Button which takes the mouse keeps a button it did not register for, and that a frame with clicks switched
  off lets them through.
- That 12 units is a slip and not a wish to drag (a number picked, not measured; in the map's own units, so the same
  share of the map on any screen).
- Nothing in this note or in the code it describes has been seen in game.

## Left as it is

- A right click on a dungeon's picture goes to the map shown before, or the world, not to the entrance's zone.
- A pin's right click removes the pin where the game's map would go out a level.
- A battleground-type map the game names is not opened.
- A press that begins on a quest mark does not pan the zoomed map.
- The layers' own frames (`People.lua`, `Dungeon.lua`) were not changed; by reading, none takes the mouse.
- No picture was made (`tests/lua/hub_mapclick_scenes.lua`): the only visible change is a tooltip on zone maps.
