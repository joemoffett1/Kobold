# The strip under the hub's map: legend, notes, coordinates, Floor, Marks, Zoom, Full screen

Slice S09, ticket M1-068, 2026-12-13. **Rebuilt 2026-12-14 after the owner saw the hub in game**: "Having buttons
on top of the map as well is an issue. I'd rather some area be taken from the margins at the top or anywhere that
makes sense". So nothing of ours lies on the map any more: on it are only marks, dots, rings and the player's arrow.

`KoboldsCandle/HubMapTools.lua` fills the slot `mapTools` (`notes/hub.md` 3.3.2). Its holder is the rectangle
`tools` of `NS.Hub.rects`: **one line, 28 high, directly under the map and above the shelf's tab strip, as wide as
the map's column**. It is paid for by the top bar (52 before, 38 now). **The strip has not been seen in game.**

## What is drawn, left to right

| Part | What it does |
|---|---|
| Legend | fixed, four entries: take (yellow "!"), hard for you (orange "!"), repeatable (blue "!"), hand in (yellow "?"). Kit marks at 14, words in `line`. Each mark is anchored to the word before it, each word to its own mark. Hovered: the four in words (a tooltip). |
| Notes | what the map itself has to say, in this order: the dungeon's caption (`NS.Dungeon.shown`: "You are inside ..., a dungeon. ... this map is not where you are", "You are on another floor: ...", "You are in: ..."; with the hub on `Dungeon.lua`'s layer does not draw it on the map, `Dungeon.captionOnMap` is false), then through `NS.Window.mapFoot()` (`noteText`, `keyText`) CandleMap's note ("Map pieces for ... are not known yet", a dungeon's "Entrance: ...") and the pins' key. While the coordinates say nothing (no position, the cursor off the map: inside a dungeon) the note runs on over their room, to the buttons (`o.noteWide`). ONE line, anchored at BOTH ends (left to the legend's end, right to the coordinates), no wrap: a longer text is cut by the game's own ellipsis and read whole in a tooltip (`o.noteHit`). |
| Coordinates | the window's own text `NS.Window.view.coords.text`, at ONE measured width (`T.COORD_SAMPLES`; it only grows if a wider text is ever written), so nothing beside it moves when the cursor's part comes and goes. |
| Floor | only where the map shown has more than one floor (`NS.Window.view.floor`, its `label`): "Floor 2 of 2", "Floor: Lower (2 of 2)". A press: the next floor (`state:setFloor()`, what the old chip on the map did). Hover: `NS.Window.floorTip()`. |
| Marks | today's Marks menu: `NS.Window.marksMenu(show, anchor, onClose, true)`. The last argument makes it open UPWARD from this button (its bottom right corner on the button's top right, 4 above), over the map while it is open. It is the window's own popup (`NS.Window.popup`, a child of the full-screen catcher); this file makes no popup. The button is drawn "on" while the menu is open. |
| Zoom | reads "Zoom" on the whole map, "Zoom 2x" while zoomed, at ONE width (the widest of `T.ZOOM_SAMPLES`, measured). On the whole map a press zooms to 2x about the middle; at any other zoom, back to the whole map. |
| Full screen | `NS.Window.setFull()`; reads "Restore" while the window is full screen. In full screen the strip is still directly under the map. |

The "Game's map" button is not drawn (M1-068-D1, as recommended, not yet ruled).

## What gives way in a narrow strip

By MEASURED widths (`GetStringWidth`), never estimated; the owner's client uses a wider face. The buttons always
show (a long Floor label is cut before a button goes, never under `T.FLOOR_MIN`).

**The note comes before the legend** (review of 2026-12-14, Should fix 3: a note was squeezed to 70 beside a legend
with all its words; the legend's words are in its tooltip, the note is said nowhere else). The note's whole width
is measured on a text of ours that is never shown (`o.noteRule`: the note itself is anchored at both ends). Then:

1. the note WHOLE: beside the legend's words if that fits; else beside its four marks; else with no legend;
2. a note too long even with no legend is cut by the game (its ellipsis; whole in its tooltip) and has all the room
   from the strip's left end to the coordinates; when that is under `T.NOTE_MIN` (70) the coordinates go, and last
   the note;
3. no note: the legend's words go first, then the legend, then the coordinates.

So a note is never cut beside a legend. With the same note, nothing that shows at one width is missing at a wider
one. What is chosen is decided with the coordinates' room kept, so the legend does not flicker when the cursor
enters and leaves the map. `o.how = { legend = "words" | "marks" | "none", coords, note, noteWhole, noteWidth,
measured }` says what was chosen.

With the stand-in's font (the owner's wider face moves each step to a wider strip):

| Strip | No note | "Entrance: Westfall" | "Map pieces for The Temple of Atal'Hakkar ..." (the longest) |
|---|---|---|---|
| 528 (the 940 x 560 window) | marks, coordinates | no legend, note whole | no legend, note cut |
| 618 | words | marks, note whole | no legend, note cut |
| 738 (the 1200 x 740 window) | words | words, note whole | no legend, note cut |
| 978 (the default window) | words | words, note whole | marks, note whole |
| 1380 | words | words, note whole | words, note whole |

The "Map pieces for Tirisfal Glades ..." note: whole with no legend at 738, whole beside the words at 978.

## Rules kept

- **Nothing on the map.** The strip's holder does not overlap the map's box. The window's old chips over the map
  (`zoomB`, `floorB`) stay hidden while the hub is on. CandleMap's note and pins' key are children of a frame of the
  window's that is never shown (`built().hub.quiet`), so they draw nowhere; the hub off gives them back
  (`placeOld`). Their words are said here.
- **The mouse and the wheel.** The strip and its holder take both everywhere: the wheel over the strip does nothing
  and never zooms the map; a click on an empty part reaches nothing under it.
- **Text beside text.** Anchors only. The one measured decision is what to show (above); no text is placed by a width.
- **Cheap.** An `OnUpdate` wakes every 0.1 s (`T.EVERY`) and compares the coordinates, zoom, full screen, the menu,
  the floor and the notes with what it drew: only a change is written or placed again. The slot's `hide` takes the
  ticker off, its `layout` and `paint` put it back.
- **No keyboard.** Nothing here takes or gives the keyboard.

## Pictures

`python tools/picture.py <scene>` (`tests/lua/hub_maptools_scenes.lua`):

- `hub-maptools` (1200 x 740), `hub-maptools-default` (nothing saved on a 2140 x 1200 screen: 1440 x 966);
- the note before the legend: `hub-maptools-note-default` (whole beside the words), `hub-maptools-note-short` (a
  short note at 738: the legend as marks), `hub-maptools-note` (the "Map pieces ..." note at 738: no legend, the note
  whole), `hub-maptools-min` (528: no legend, the note cut);
- `hub-maptools-floor` (two floors and an entrance note), `hub-maptools-zoom`, `hub-maptools-full`;
- the shelf folded (its tab strip alone, the window's ground under it): `hub-maptools-shut` (1200 x 740),
  `hub-maptools-shut-default` (1440 x 966), `hub-maptools-shut-wide` (1900 x 1000: no ground left);
- `hub-maptools-menu`, `hub-maptools-menu-min` (the Marks menu open upward);
- `hub-maptools-min` (940 x 560), `hub-maptools-wide-font` (every text 50% wider, with a floor);
- `hub-a-dungeon-inside`, `hub-a-dungeon-inside-740` (`hub_dungeon_scenes.lua`): inside The Deadmines, the caption in the strip.

The layout report counts a note cut on purpose as "text over its box": expected in the scenes that say so.

## Tests

`tests/lua/hubmaptools_mock.lua` (needs kobold-db). Part A on the shared stand-in: the parts, the anchors, the
presses (Marks, Zoom, Full screen, Floor), the notes and the coordinates written only on a change, the hub off.
Part B on real geometry: the strip under the map and over the shelf; the shelf's box ending inside the window; no
band; no click of ours anywhere over the map's box; every part inside the strip and none over another; the wheel;
Zoom's and the coordinates' one width; the notes said in the strip and drawn nowhere on the map; the Marks menu
upward and inside the window; full screen; strips from 330 to 2000 wide with three floor labels and three notes
(none, a short one, the longest: no note is cut beside a legend); the smallest window. Added by the review of
2026-12-14: the Marks button is drawn off AT ONCE when the menu is closed by a click outside or by Escape (the
menu's `onClose`), and by the strip's own tick when nobody told it (two guards, each checked alone); a mark made
while the map is zoomed is hidden when its place is off the part shown (`Window.lua`'s `showAt`: a widget the pool
grows by is born shown; before, it stayed shown outside the map's box until the next pan).
41 breaks were tried on a scratch copy on 2026-12-14 (with `hub_test`, `hubseam_mock`, `dungeon_mock`); all
were seen red. (Of the first 26, four stayed green: three were second guards and got a check of their own; the
fourth, a second hide of the old Floor chip, did nothing the map's own paint does not do and was removed.)

## Assumed, not seen in game

- That `GetStringWidth` answers the drawn width of our text on the owner's client (what shows, Zoom's width).
- That a font string with `SetWordWrap(false)` / `SetMaxLines(1)` and both ends anchored is cut with "..." by the game.
- That a frame with `EnableMouseWheel(true)` and an empty `OnMouseWheel` keeps the wheel from the map beside it.
