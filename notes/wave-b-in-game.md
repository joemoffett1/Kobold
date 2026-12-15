# Wave B: what to do and look at in game (2026-11-20)

Nothing of wave B has been seen in the game. Every status and debug command's lines are saved by themselves
(`collect.said`): type the command, and `/reload` at the end of a sitting; no screenshots of chat are needed.
Screenshots help only for how things LOOK. Each builder's longer list is in `notes/wave-b-<name>.md`.

**Install:** all three folders (`KoboldsCandle`, `KoboldDB`, `KoboldDB_Quests`), then **restart the game** (three
new files: `People.lua`, `MiniMarks.lua`, `Dungeon.lua`). Watch for "action blocked" or "Interface action failed
because of an addon" throughout, and say when it came.

In the order that finds the most with the least play.

## 1. Five status commands (three minutes, change nothing)

1. `/candle keys status`: which combination is on the line "the game's map opens with: ..." (CTRL-M expected).
2. `/candle tips status`: the line "held quests: N (A active, R ready ...)". If nearly all read "ready", that is
   why no tooltip line ever showed. Note the "try these items / creatures / objects" lines for step 4.
3. `/candle people status`
4. `/candle mini status`
5. `/candle view` (with Candle's window open)

## 2. The keys and the way back to the game's map

1. Press M: Candle's window opens; M again closes it. Same with L.
2. Press the combination from 1.1 (Ctrl + M): the game's own map opens, and closes on a second press. Shift + M
   is still the battlefield minimap.
3. `/candle keys status`: it should now read "N clicks reached Candle's button" and "last press seen: map key
   ... opened Candle's window". `/reload`, status again: the last press is still there ("before this session").
4. **The "Game's map" chip** (beside "Marks" over Candle's map), out of combat: does the game's map open? In
   combat it should refuse and name the key. Then `/candle map debug` (the "game's map button:" line).
   **This chip is your decision** (it calls a game function to show the game's window, which goes past the
   written rule, and may cause "Interface action failed" in a later fight). If any such message appears after
   using it, that settles it: say so and it goes.
5. `/candle reset` is NOT needed for testing; if you ever use it, the keys should go back to the game at once.

## 3. Candle's map: zoom, pan, full screen

1. Wheel over the map: zooms about the cursor, up to 4x; marks keep their size. Wheel over the list: scrolls the
   list, not the map.
2. Drag while zoomed: the map pans, and letting go does not count as a click. A plain click still does what it
   did. Double click, or the "Zoom ..., reset" chip: back to the whole map.
3. Close while zoomed, open again: the whole map, your zone (every open is fresh).
4. Right click the map (up to the continent), then loot something or wait: it must stay on the continent.
5. "Full screen" in the bar, then "Restore".
6. The status line's right end: "Cursor x, y · You x, y". Hover a chip or the zone list: no cursor numbers.
7. Open the zone list or the Marks menu and turn the wheel over the map beside it: no zoom.
8. `/candle view`: send the "mouse:" and "coordinates:" lines (they say what the client answered).
9. To judge and tell me: the zoom steps, how far a press must move to be a drag, where the chips sit.

## 4. Tooltips

1. Hover one item named on "try these items:" (in your bags, or a chat link): an orange "Needed for ..." line?
2. Hover one mob named on "try these creatures:".
3. Hover one chest, plant or box named on "try these objects:".
4. `/candle tips status` again. The lines that matter: "ids looked up", "no line because", "last items",
   "last creatures", "last objects", "objects by name", "object tooltip 1..3".

## 5. People and places (needs a second player for the first part)

1. In a party, same zone, outdoors: a class coloured dot per member on Candle's map, the name beside it, moving
   as they move. Hover a dot: its lines. Hover a quest mark under a dot: the MARK's tooltip shows.
2. Open a flight map at a flight master once. Then Candle on that zone: flight masters, the ones you know
   brighter. Towns and dungeon entrances on a zone that has them (Tirisfal Glades: the Scarlet Monastery).
3. While dead: the spirit healer(s) and your body. The body now uses the game's own picture: is it the right one?
4. `/candle people status` after each of these. `/candle people names off` if the names crowd the map.

## 6. The minimap marks

1. Near a town with quests to take: "!" marks on the minimap. Track a quest with places nearby: its badges.
2. **Calibrate** (the distances are estimates): compare where Candle's "!" sits with the game's own dot for that
   person. Candle's nearer the centre = the radius is too large: `/candle mini radius <smaller yards>`; further
   out = larger. At two or three zoom levels, and once indoors (`/candle mini indoors in|out` if indoors is off
   by a lot). If marks are on the wrong SIDE (east and west swapped, or north and south), say so: that is the
   axis assumption, not the radius.
3. Open a far-away quest in Candle: one mark on the minimap's edge, on its side. Close Candle: it goes.
4. Click a "!": Candle opens at that person. Right click on a mark: the minimap's own right click still works?
5. `/console rotateMinimap 1`, turn with the keyboard: the marks turn smoothly. (`/console rotateMinimap 0`.)
6. `/candle mini status`. `/candle mini off` if any of it is in the way.

## 7. In a dungeon (this decides the dungeon map and your position on it)

1. Enter any dungeon. `/candle dungeon`.
2. `/candle dungeon watch on`, walk through two or three rooms (change floor if it has more than one).
3. `/candle dungeon status`: it answers in plain words whether there is a map, how many floors, whether the game
   gives a position inside, whether facing answers, whether area names change as you move.
4. Open Candle there: the dungeon's map, or the old empty state? Your marker on it, or the caption "You are in:
   ..."? `/candle view`.
5. The minimap marks should draw nothing in there (`/candle mini status` says "in an instance").

## 8. Still open from wave A

- `/candle map debug` with the GAME'S map open (Ctrl + M now gets you there).
- Track / Share / Abandon on the quest page, and the list, as in `notes/wave-a-in-game.md` section 3.
- 25 of your 36 quests are tracked without a press: is that the game on accept, or your other quest addon?

`/reload` when done, and tell me; I read the saved file.
