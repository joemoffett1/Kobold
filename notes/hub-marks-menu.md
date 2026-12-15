# Every mark's switch in the Marks menu (slice S24, ticket M1-075, 2026-12-14)

The map's "Marks" menu is the one place that decides what Candle's map shows. People and places (party and raid
members, spirit healers, flight masters, towns and dungeon entrances) were switched only in the Settings panel; they
are now rows of the menu too. **Not seen in game.**

## Where it lives

The menu's rows are built in `KoboldsCandle/WorldMap.lua` (`menuItems`, `paintRows`, `WM.newMenu`,
`WM.paintMenuOf`). `Window.lua` only makes the one menu (`Win.marksMenu`: `WM.newMenu(w.frame, "window")`), hangs it
from a button and opens it as the window's popup. There is ONE menu: the hub's Marks button (`HubMapTools.lua`,
`notes/hub-map-tools.md`) hands its own button as the anchor; the old window's chip uses `w.marksB`. So the rows are
the same with the hub on or off, and nothing here needed a line in `Window.lua`, `Settings.lua` or `People.lua`.

## The rows (15 with every data folder installed; 10 before S24)

| # | Key | Row | Reads / writes |
|---|---|---|---|
| 1-6 | `take` .. `unsure` | the six quest layers | `WM.layer(key, "window")` / `WM.set` |
| 7 | `people` | People and places | `People.on()` / `People.setOn` |
| 8-11 | `people-group`, `-graves`, `-flight`, `-places` | its four layers, indented 14 | `People.layer(key)` / `People.setLayer` |
| 12 | `allmarks` | Candle's marks on the game's map | `WM.on()` / `WM.set("on")` |
| 13-14 | `terrain-detail`, `terrain-caves` | only with KoboldDB_Maps | `WM.terrain` / `WM.setTerrain` |
| 15 | `bosses` | only with the boss places | `WM.bossMarks` / `WM.setBossMarks` |

The labels are `People.LAYERS`' own and "People and places", the same words as the Settings rows. "Towns and
dungeon entrances" is ONE layer in `People.lua` (`places`), so the ticket's "five switches" are the master switch and
four layers. "Names beside group members" is a three-way choice, not a mark: it stays in Settings only.

## One setting, two places

- Both the menu and the Settings rows call People's and WorldMap's own readers and setters; nothing is copied.
- A click in the menu: the setter saves, `People.setLayer` / `setOn` ask the window to place that layer again
  (`NS.Window.layerDirty`, next frame); the menu repaints its own ticks at once; Settings hears `People.listen` and
  repaints its section when shown, and reads the saved value when next opened.
- A change in Settings (or `/candle people ...`): `WM.hearPeople` (registered at start) repaints any open menu.
- With "People and places" off the four rows are drawn faint (label `C.faint`, tick `C.faint`, box edge `C.line`, as
  the Settings row draws them) and a click on one is taken but changes nothing, exactly as the Settings rows are grey
  and refuse a change ("People and places are off (above)"). A grey row still lights its hover fill (left as is).
- No default changed: People's four layers and the master switch stay on; opening the menu saves nothing.

## The popup rule

Each row is its own Button, a child of the popup, given the popup's level + 1 on every paint (the window may change
the popup's level when it adopts it). The hover is a BACKGROUND fill shown on enter and hidden on leave (no HIGHLIGHT
texture). Labels are one line: the kit's `Skin.text` already turns word wrap off, and each paint turns it off again
(a pooled label switched to wrap elsewhere is put back): a label wider than its row is cut, never run into the next row.

The menu is painted before `Win.popup` adopts it (`Window.lua`); today the popup's level is 5 either way. If the
catcher's level ever changes, the first paint after it would use the old level (review note N4; Window.lua's).

## Length and the smallest window

Measured off-game (`tests/lua/hubmarksmenu_mock.lua` part B, real geometry): at 940 x 560 the hub's Marks button
leaves 295 below it inside the map's box and 467 inside the window. With the hub on, `paintMenuOf` reads that room
(`menuRoom`: the bottom of the button the menu hangs from, down to the bottom of `NS.Window.hubHolder("mapTools")`)
and closes the rows up, from 20 down to at least `WM.MENU_MIN_ROW` = 16, so the menu ends inside the map's box:
15 rows at 18 (250 x 282), 16 rows at 17 (both checked). With the hub off, or where an edge cannot be read, the
pitch stays 20, as before S24. At the mock-up's size (1200 x 740) the room is ample and the pitch is 20.

Up to 17 rows fit the box at the smallest size; from 18 to 22 rows the menu runs past the map's foot over the shelf,
still inside the window (room for 22 is checked). Past `WM.MENU_MAX_ROWS` = 22 the rows wrap into columns side by
side, growing to the LEFT of the button (the anchor is `Window.lua`'s TOPRIGHT). That case is checked only for its
shape (two columns, every row inside the menu, a level above it), NOT for fitting the window: a second column needs
492 across and the map at that size has about 350 left of the button, so it would stick out of the window's left
edge. Look again before the menu grows past 17.

## Tests and pictures

- `tests/lua/hubmarksmenu_mock.lua`: the five rows and their order; the words the same as Settings'; the indent; the
  hover; nothing saved on open; a switch flipped in the menu saves, unticks, repaints the map (a known flight master
  goes and comes back) and the Settings row reads the same; the reverse from `Settings.change` and `/candle people`;
  the master switch greys the four; the panel opened next shows the menu's value; the hub off, the chip opens the same
  menu with the same rows; no People.lua, no rows and nothing raised; a grey row's tick and edge faint, and full again.
  Part B: the smallest window, each row inside the menu, a level above the popup, on top at its centre; every label
  one line; 15 and 16 rows inside the map's box at a pitch of at least 16; two columns when forced.
- A click paints the menu twice (the People listener, then the row's own repaint): harmless at 15 rows, left.
- Pictures: `hub-marks-menu`, `hub-marks-menu-off`, `hub-marks-menu-min`, `hub-marks-menu-wide-font`
  (`tests/lua/hub_marksmenu_scenes.lua`). The mock-up has no picture of this menu.

## Not seen in game

All of it. In particular: that switching Flight masters in the menu makes the marks go and come back on the map at
once (the ticket's in-game line), and that the wider face keeps each label on one line.
