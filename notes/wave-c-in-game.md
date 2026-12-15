# Wave C: what to do and look at in game (2026-11-21)

Nothing of wave C has been seen in the game. Every status command's lines are saved by themselves
(`collect.said`): type the command, and `/reload` at the end of a sitting; no screenshots of chat are needed.
Screenshots help only for how things LOOK. Each builder's longer list is in `notes/wave-c-<name>.md` (shell, list,
table, search, level, filters, sheet, graph, settings, lang); what each fix changed is in `notes/review-wave-c.md`
and the notes it names.

**Install:** all three folders (`KoboldsCandle`, `KoboldDB`, `KoboldDB_Quests`), then **restart the game** (seven
new files: `Names.lua`, `Filters.lua`, `TableView.lua`, `SearchView.lua`, `LevelView.lua`, `GraphBox.lua`,
`Settings.lua`). Watch for "something of Candle's failed" in chat and for "action blocked" or "Interface action
failed because of an addon" throughout, and say when it came.

In the order that finds the most with the least play: the things that could hurt first. About twenty minutes.

## 1. Keys must never reach the game by mistake (do this first, standing somewhere safe)

1. Open Candle (`/candle`), click **All quests** in the top bar, then the **Level** chip. In the menu click the
   **From** box and type `1`. Wait two full seconds. Type `2`. The box must read **12**; your character must not
   move and no action bar button may fire. Then type `w`, `a`, `s`, `d` slowly into the same box: nothing in the
   game moves (the box takes only digits, so nothing appears in it either).
2. Click the **To** box at once and type `20`: From keeps 12, To reads 20. Press Enter: the chip reads
   "Level 12 to 20" and the list changes once. Now press `w`: your character moves (the box gave the keyboard back).
3. Open the Level menu again, type `3` in From and at once click the preset "30 to 40": the chip reads
   "Level 30 to 40" (the preset wins over what you were typing).
4. Click the zone's name above the map to open the **zone list**. Without clicking anything, press `w`: your
   character moves (the list's filter box must NOT have the keyboard when the list opens). Click in the box, type
   `dead`: only matching zones. Escape: the text clears. Escape again: the list closes. Open it again, click in the
   box and press Enter with nothing typed: no zone is picked, the list stays.
5. `/candle view`: send the "popup:" and "zone list" lines.

## 2. Every popup closes on a click outside and on Escape

For each of these: open it, click somewhere outside it (the click must only close it, nothing under it reacts);
open it again and press Escape (it closes, the window stays; a second Escape closes the window).
1. The zone list. 2. **Marks**. 3. **?** beside Marks (the key). 4. In All quests: **Columns** (the button
   is no longer lit after it closes), a chip's menu (**State**), **More filters**. 5. **Settings**.
6. Open the State menu, then click **Settings** without closing it: the menu goes, the settings panel opens. Close
   the panel with its Close: nothing else opens or closes. Open the Columns picker, then the State menu: the picker
   goes and the State menu stays.
7. Close the window with a popup open, then `/candle`: no popup is left over the game, and your next click in the
   world works.

## 3. Settings: "Clear..." must ask

1. Click **Settings**, scroll to the foot (Data). **Double click** "Clear..." quickly. Nothing may be cleared: the
   question shows, with **Keep them** where "Clear..." was (under your cursor) and Clear to its left.
2. Click **Keep them**. Your settings are as before (check one switch you know, e.g. Tooltips).
3. `/candle settings status`.

## 4. The top bar and the views

1. The bar: the flame and title, **Zone**, **All quests**, **At my level**, the search box filling the middle,
   **Settings**, **Full screen**, a small **X**. The status line at the bottom: "N / cap in your log", your
   character, "data of <date>".
2. Choose All quests, close the window with X, type `/candle`: it opens on the Zone view of your zone (every open is
   fresh). Close it in the Zone view and type `/candle table`: it opens on All quests. `/candle level`: on At my
   level. `/candle find scarlet`: on the Search view with "scarlet" typed.
3. Choose All quests, click a row: the quest box opens at the right, the table narrows. Back: the table takes the
   whole window again and no row is drawn selected.
4. `/candle view`: send the "views:" and "opens:" lines.

## 5. All quests

1. The chips read Level, Zone, State, Labels, Chain, **Side: Horde or Both factions** (set already), then
   **More filters**. The count line: "N of 5,5xx quests match: Side: ..." after counting for a second or two, with no
   stutter (tell me if the game hitched).
2. Click the x on the Side chip: the Alliance quests appear, dimmed. `/reload`, All quests: the Side chip stays
   cleared. (To have it back, set Side in its menu.)
3. **More filters**: the menu lists Level needed, XP at your level, Giver, Money, Reputation, Not yet seen in
   Forever and the others; pick
   "Not yet seen in Forever": its chip joins the bar with an x. Click the x: the chip leaves the bar.
4. Click **Level** in the header twice: highest first, a small triangle beside the title (a box instead of a triangle
   means the font lacks it: say so).
5. Scroll halfway down, click a row, press **Track** in the quest box: the table must keep its place and the
   selected row ("(updating ...)" in the count line for a moment), not jump to the top.
6. Long names end in "..." in the narrow table (say if they are cut without dots).

## 6. Search

1. Type `scarlet`: Quests, People, Items, Zones with counts; the line above them says "N matches · N ms".
2. Type `thrall`. Click **Thrall** (on the name): his quests unfold under him and the search stays. Click the small
   gold **map** at his row's right: the Zone view on Orgrimmar, centred on him.
3. Type `armband`, click the item: the quests that need it and "Drops from ..." lines; hover the item: the game's
   own item tooltip.
4. Type `gnomer` and click the zone: the Zone view on Gnomeregan. Clear the search text: back to the view you were
   in before typing.
5. `/candle find status` (the index's state and the last search's time).

## 7. At my level

1. Choose **At my level**: "counting ..." for a moment, then "Level N · M zones with something for you". The first
   zones should be the ones you would quest in now: say any that is clearly wrong.
2. Click a zone's "+": up to six quests; click one: its quest box. Try "Everything I can take" and "Hide dungeons".
3. Accept or hand in a quest with the view open: the counts change within a moment, the list does not jump.
4. `/candle level status`.

## 8. The zone list's rows and its filter bar

1. In a zone where you hold quests: one line per quest (name, what is left or who gives it, level and XP at the
   right). Nothing overlaps; long names end in "...".
2. Under "You can take": quests near your level first, "Well above your level" after, "Low level" folded at the end.
3. In the list's filter bar set **Level** to a range far from your quests (e.g. 55 to 60): "In your log" keeps every
   quest you hold, and the head says **"Your log is always shown."** Clear all: everything is back.
4. Settings, "Row size": Compact, then Roomy, then Normal.

## 9. The quest page

1. Open a quest you can take: under its title **Set as goal** and **Hide this quest**; normally no "Mark done" (the
   game says which quests you have done). Set as goal: a Goals section at the top of the list. Remove it.
2. Right after a `/reload`, open a quest you can take within the first seconds: no "Mark done" either (the game has
   not answered yet). If "Mark done" ever shows anywhere, say on which quest, and send `/candle quest status`.
3. Hide this quest, Back: it leaves the list. Open it again (search its name) and press "Show this quest again".
4. If a quest ever reads **"You marked this done; the game says it is not"** with **Clear my mark**: the game's
   list disagrees with an old mark of yours; press Clear my mark and say which quest.

## 10. Needs and opens

1. `/candle graph status`: the first line (is the block on the quest page?) and the "lines:" line (CreateLine or
   rects, and why).
2. Open a quest in a chain and scroll the quest box: "Needs and opens" after Turn in, one step each way, readable.
   Hover a box: its tooltip; click one: that quest opens.
3. "Show the whole chain" on a long chain: press ON a box and drag sideways: the chain moves (it used to move only
   from the gaps), and letting go does not open that quest. While it is dragged aside, accept or loot something: it
   must not jump back. "Back to this quest" returns.

## 11. Settings, the rest

1. Change **"Soon": levels ahead** to 8, then back to 3: each is one change, the list redraws once, no flicker.
2. Switch "Tooltips" off and on; "Glyphs" and "The game's art" under Look.
3. `/candle settings status` again.

## 12. Language

1. `/candle lang`: the first line should say "locale: enUS: Candle's own faces", then one line per kind of text and
   where names come from. The window must look exactly as before wave C (fonts, sizes).

## What is a guess (judge these; the command reports the real figure where there is one)

- Every size and width of wave C: the top bar's chips and the search box (`/candle view`, "window:"), the filter
  bar's chips and menus (236 wide, 22 px lines), the table's columns, the list's rows (20 / 26 / 46), the settings
  panel (560 wide; `/candle settings status` gives its content height), At my level's rows, the graph's boxes
  (`/candle graph status`). Screenshots of each view at your usual window size settle most of them.
- Speeds: the search (`/candle find status`, the time of the last search), At my level's count (`/candle level
  status`), All quests' count (how long the count line says "judged ..."; no command), the 0.3 s after the last key
  before a typed filter applies, the 0.4 s "Clear..." ignores clicks.
- Fonts: the sort triangles, the "..." on cut text, other languages' fonts (`/candle lang`).
- What the client answers: CreateLine (`/candle graph status`), item names and their events (`/candle lang`),
  the mouse on popups and the zone list (`/candle view`).
