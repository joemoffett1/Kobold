# Wave A: what to do and look at in game (2026-11-19)

Nothing of wave A has been seen in the game. Every client call it uses is either from the API documentation or
from Blizzard's UI source; the four status commands below print what Forever really answers. This list is in the
order that finds the most with the least play. Each builder's own longer list is in `notes/keys.md`,
`notes/actions.md`, `notes/tips.md`, `notes/view.md` (9, 10), `notes/window.md` (12), `notes/worldmarks.md` (9, 10).

**2026-11-20: section 1 was run; what the client answered is at the end of PLAN.md section 7.** Every `/candle`
command's lines are now saved (`collect.said`), so from here on type the command and `/reload`; no screenshots
of chat are needed. Still open from section 1: `/candle map debug` with the game's map OPEN, `/candle keys status`
after pressing L and M once, and `/candle map debug` while dead (the body).

**Install:** all three folders (`KoboldsCandle`, `KoboldDB`, `KoboldDB_Quests`), then **restart the game** (four
new files in the `.toc`, one removed). Watch for any "action blocked" line throughout, and say when it came.

## 1. Four status commands (two minutes, changes nothing)

Type each and send the lines (or `/reload` and send the saved file):

1. `/candle keys status` with the switches off: are all eight calls "yes"; are your map and quest log keys listed
   under the right command?
2. `/candle quest status`, once with no quest selected in the game's log and once with one selected: which calls
   exist (the three `QuestMapQuestOptions_*` functions, the watch calls, the quest text call, "the mark read back
   by"), and the tracked count and where it came from.
3. `/candle tips status` after hovering an item, a mob and a chest or plant: "Item / Unit / Object registered",
   where the ids were read from, "other tooltips seen".
4. `/candle map debug` with the game's map open: the `tracked:` line and the `marks:` line.

## 2. Does Forever track a quest when you accept it?

Accept any quest, then `/candle quest status` again. If the tracked count went up by itself, your map will fill
without a press and "nothing tracked" will be rare: say so, because the rule may want a second look.

## 3. Candle's window (`/candle`)

1. The list: "In your log" first; "In your log, elsewhere" is one line; unfold it: groups by zone with a fold sign,
   the zone's name a link to that zone's map, ready quests first. The head reads "N / 40 in your log" and N is the
   number of quests in the game's log.
2. Open a held quest: its Description is the RIGHT quest's text; "Time left" on a timed quest; "Requires ..." on
   one that needs money. At the foot, not scrolling: **Abandon, Share, Track**. Compare the order and the look
   with the game's own quest page and send a screenshot of both.
3. **Track:** the quest appears in the game's tracker beside the minimap, its row gets a gold strip, its objective
   places appear on Candle's map (coloured dots) and on the game's map. Stop tracking takes all of that away.
   Remove it in the game's tracker: Candle's button and maps follow. Shift-click a held row: the same.
4. With nothing tracked: only "!" marks for quests you can take, and a "?" for a quest ready to hand in.
5. **Share** (in a party, out of combat): does the other player get the offer? Out of a party and in combat the
   button is grey with its reason in the tooltip.
6. **Abandon** (use a quest you do not mind losing): the game's own "Abandon <quest>?" appears, naming the quest
   on Candle's page, even with a different quest selected in the game's log. No abandons nothing and leaves the
   game's selection as it was. Yes lets the game abandon it. On a quest that carries quest items: the "items will
   be destroyed" popup.
7. The zone picker (click the zone's name): one name per line. The "Marks" button on the map: its menu closes on
   a click outside and on Escape before the window does.
8. Read a quest while crossing a zone border: the quest box stays open.
9. Close the window on another zone, with a quest open or a quest giver clicked, and open it again: your own
   zone, the list, nothing open, "show all" not needed. Click a quest giver, then click the map beside it: the
   list shows everything again.

## 4. The keys

1. `/candle keys both`: the chat line says "press M once to confirm" and whether Shift + key was taken.
2. Press each key: Candle's window opens at your zone; the same key closes it. `/candle keys status` now says
   "Confirmed" for both. **If a key does nothing**, Candle should give the keys back by itself with a line in
   chat; if it does not, Shift + key, the micro button and `/candle keys off` are the ways out: tell me.
3. Hold the map key two seconds: the window opens once and stays open.
4. Shift + the key: the game's own map or quest log opens.
5. In combat: the key still opens Candle's window. `/candle keys off` in combat: the reply says the keys go back
   when combat ends, and they do.
6. Rebind a key in the game's key bindings: the new key is Candle's, the old one free. Log out and in: the keys
   are Candle's at once.
7. With EllesmereUI running: does a status line say another addon took a key; does "stopped answering binding
   changes" ever appear?
8. A battleground or arena, if convenient: the key opens the game's map there, Candle's again afterwards.

Decided 2026-11-19: every open is fresh (your zone, the list, nothing open, no filter); the other key closes the
window rather than switching views.

## 5. The game's own map

1. Zoom in and out with the wheel: the marks keep their size and place during the zoom and merge or split once it
   stops; dots, padlocks and counts stay the same size on screen.
2. Open the map for the first time in a session during a fight: no "action blocked"; after the fight a right click
   on a mark still goes to the map.
3. Open a quest in Candle, close Candle's window: its places leave the game's map; reopen: they come back.
4. A click on a mark opens Candle's window at that giver.

## 6. Tooltips

1. An item a held quest needs: "Needed for <quest> 3 / 10", once, and the tooltip grows to fit.
2. A mob that is an objective or drops a needed item; a chest or plant: do lines show at all? (Whether objects pass
   through the tooltip processor on Forever is not known.)
3. A chat link and a shift-compare tooltip: do Candle's lines show there too?
4. After a kill or a loot the count follows within a moment.
5. The other quest addon's lines are untouched beside Candle's.

## 7. Smaller things

- Search typing feels smooth; the first window open of a session is not slow.
- Scroll the list half a row and click the "Show done and not for you" chip: the chip reacts, not the row under it.
- Drag the minimap button around the minimap: it follows the cursor.
- In a dungeon, objective places read "place not known", not "1 known spot".
