# Escort quest paths on the map (ticket P2-032, 2026-11-22)

An escort quest shows the path the escorted person walks, on Candle's own map and on the game's map.
**Off-game tests only: nothing here has been seen in game.** No new `.toc` file in Candle; the data addon has one
(`KoboldDB_Quests/DataEscorts.lua`): install the rebuilt Kobold DB folders and restart the game.

## What a player sees

- **A dotted path** in the quest's colour, from where the person starts to where the walk ends, and **a badge
  with the "go" sign** at the end. Hovering the badge says "The walk ends here", the quest's name, and "The path
  is the original game's. It may differ here."
- **When**: while the quest is in the log and tracked (the same rule as objective places), until it is ready to
  hand in; and while the quest is open in Candle's quest box, in the log or not. So a quest can be opened before
  it is taken to see where the walk goes.
- **Switch**: the Marks menu's "Where your quests' objectives are". No new menu line.
- **On the quest page**, the Escort label's hover says either "The map draws the path while the quest is tracked
  or open, if "Where your quests' objectives are" is on in the Marks menu: the original game's path, which may
  differ here." or "No path is known for this one, so the map draws none." (The switch is named since the review
  fix of 2026-11-24: with that layer off no path is drawn. `escort_mock.lua` holds the sentence to the menu's own
  words.)
- **An escort quest with no route** (22 of the 53: all 14 new in Forever, and 8 original ones) shows nothing on
  the map, and its label says so. Nothing is guessed.
- **Where the person is on the path is not shown.** An addon cannot read the position of an NPC. Nothing moves
  along the path and nothing pretends to.
- A walk is short next to a zone: at the whole-zone view most paths are a handful of dots (Escorting Erland is
  270 yards, 5 dots). Zoomed in, the gap between dots stays the same on screen, so the path gains dots.
- Map pictures overlap at their edges, so a path near a border shows on the neighbour's map too. On a continent
  map it shows very small (Candle's own map only).

**Since 2026-11-24 (ticket P2-047, `notes/trail.md`)** an escort with no route can get one: Candle records the
player's own walk while such a quest runs, the workshop imports it, and the path then draws like the others, with
"recorded in Forever" in its hover and on its label. No real trail exists yet, so the numbers above stand.

## Where the routes come from

Kobold DB ships them (`kobold-db/notes/escort-routes.md`): 39 quests, the original game's walks from the CMaNGOS
classic-db (GPLv3, owner's yes P3-020-D2), each tied to its quest and checked against the quest's known end
point. They are a source's value, not a reading of this game, so they are shown without the `~` mark (owner,
P3-016-D5: the mark is for our own guesses) and the hover says plainly where they are from.

## How it is built

| Part | File |
|---|---|
| Readers | `DB.escortRoute(questId)`, `DB.worldMap(mapID, instance, north, west)` in `DB.lua`: thin calls into the data addon. World yards become map percent through the data addon's map rectangles, the same ones `DB.mapWorld` uses (P2-035) |
| The model (logic) | `Marks.lua`: `Marks.routeOn(questId, mapID)` (the walk's runs of points that lie on that map), `Marks.routeDots(route, cw, ch, gap)` (one dot at the start, then one every `gap` along the path), and in `Marks.build` `model.routes` plus one spot per route end (`kind = "go"`, `route = true`). A quest with a route counts as having a place, so it gets a colour of the palette |
| Candle's map | `Window.lua`, `paintRoutes` in `paintMarkers`: textures of the marks frame, so every mark is drawn over them; `Window.view.routes` |
| The game's map | `WorldMarks.lua`, `drawRoutes`: one frame of ours, a child of the map's canvas and covering it, holds the dots; no mouse; at the spots' frame level. A dot's size is divided by the canvas scale so it keeps its size on screen; the dots are laid out again when the zoom changes. `WorldMarks.view.routes` |
| The label | `Labels.lua`: `Labels.ESCORT_PATH`, `Labels.ESCORT_NO_PATH` |

Numbers: a dot is 4 px on a 6 px dark rim, 7 px apart on screen, at most 600 on one map (`Marks.ROUTE_DOT`,
`ROUTE_STEP`, `ROUTE_DOTS`). The dots use `Art/dot.tga`, tinted.

On the game's frames Candle still only reads and creates children: the dot frame is a child of the canvas, as the
marks are. `tests/lua/escort_mock.lua` runs against the strict stand-in of the map window and requires no
mutating call on a game frame.

## Tests and pictures

- `tests/lua/escort_mock.lua` (61 checks): the data, `routeOn` on its own map, a neighbour, the continent and the
  other continent; the dots' spacing, bends, runs and cap; the tracked rule, the layer switch, ready to hand in,
  open but not in the log, an escort with no walk; the label; the game's map (dots on one frame of ours, zoom,
  another map, tracking stopped); Candle's map (open, closed, no walk).
- Scenes (`tests/lua/picture_scenes.lua`, `python tools/picture.py <scene>`): `escort-window`,
  `escort-window-zoom`, `escort-window-open`, `escort-world`. The stand-in map has no terrain, so the pictures
  show the place and the look of the dots, not how they read on a real map.

## Assumed, not seen in game

- That Forever's escorts walk the original game's routes. **This is the owner's check** (below).
- That 4 px dots on a dark rim read on the game's map art and on Candle's.
- That a texture on a child frame of the game's canvas draws at the spots' level as the spot frames do.
- That the game's map, zoomed, keeps the dots where they belong (they are placed in canvas units, as the marks
  are; the marks were seen working in game on 2026-11-19).
- With Candle's own tracked set (a client that cannot read the game's tracking), the game's map hears of a
  quest being untracked at its next refresh, as its objective places do.

## For the owner in game

1. Install the rebuilt `KoboldDB` and `KoboldDB_Quests` folders and Candle; restart the game.
2. Easiest for a Horde character of level 36 to 38: **Galen's Escape** (1393), Swamp of Sorrows, level 38, can be
   taken from level 30, no quest needed first, given by Galen Goodward. Second choice: **Stinky's Escape** (1270),
   Dustwallow Marsh, level 37, Horde.
3. Before taking it: open the quest in Candle's window. A dotted path should run from Galen to a badge.
4. Take it, track it, and walk the escort. Compare where Galen walks with the dots, on Candle's map and on the
   game's map (zoom in). Say where it differs, or that it matches.
