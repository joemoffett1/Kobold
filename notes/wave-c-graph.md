# Wave C, GRAPH: hand-back (2026-11-21)

## What was built

"Needs and opens", a small picture on the quest page of what a quest needs (left) and what it opens (right), two
steps each way, fitted to the block's width; one step each way with "+N more before / after" when too narrow;
"all of" / "one of" told apart by line colour, a label above the quest and a junction dot; a click on a node opens
that quest, hover shows the list's tooltip lines; "Show the whole chain" swaps in the whole chain, dragged sideways
when wider than the block, "Back to this quest" returns; a quest with nothing before or after takes one line.
Registered through `QuestSheet.block` (SHEET's contract; absent in this copy, so stood in by the tests and the
scenes; at run time without it nothing is registered). `/candle graph <quest id>` prints the neighbourhood as text,
`/candle graph status` what was drawn, `/candle graph lines auto|rects`. Details: `notes/graphbox.md`.

## Files

- Added: `KoboldsCandle/GraphBox.lua`, `tests/lua/graphbox_mock.lua`, `notes/graphbox.md`, this note.
- Changed: `KoboldsCandle/KoboldsCandle.toc` (header line "19. GraphBox.lua ...", "# 40 files.", `GraphBox.lua`
  as the last file); `tests/lua/toc_mock.lua` (the count 39 -> 40, nothing else); `tests/lua/picture_scenes.lua`
  (four scenes `graph-needs-and-opens`, `graph-nothing`, `graph-whole-chain`, `graph-narrow` and their helpers
  `graphStandIn`, `graphOpen`, `graphNote`, inserted right after `candle-whole-quest`).
- **A new `.toc` file: the game must be restarted.**

## Tests

`KOBOLD_DB=... python tools/build.py --test`: **46 passed, 0 failed** (45 before + `graphbox_mock.lua`, 106 checks).
`noauto_test` 42 files 132 checks 0 failed; `toc_mock` 40 files 343 checks 0 failed; `test_picture` 605 checks.
Picture reports of the four scenes: 0 unresolved, 0 calls the stand-in lacks, 0 text over its box, 0 outside.

## For PLAN.md section 7

### "Needs and opens" in the quest box (wave C, GRAPH; off-game tests only, NOT seen in game; new .toc file)
- `GraphBox.lua` (`notes/graphbox.md`): a block of the quest page through `QuestSheet.block("graph", { order = 50,
  title = "Needs and opens", paint })`: `Graph.around(id, env, 2)` laid out by `Graph.layout` with node widths from
  the block's width (50 to 150; five layers of about 55 fit the standard 327 wide box); under 50, one step each way
  and "+N more before / after". Nodes: the list's mark and a bar in the state's colour, `Model.taggedName` cut by
  the font string (two lines beside the mark from 90 wide, three under a corner mark below that), heights from the
  game's measured line height; the open quest dark with a gold name. "all of" (two or more preAll lines in) and
  "one of" (the layout's junctions, with a red dot) as a label above the quest and ink / red lines. Hover:
  `Panel.questTip` without the shift-click line; click: `NS.Window.openQuest`, else `NS.Window.open`. "Show the
  whole chain": `Graph.chain` in a ScrollFrame, dragged sideways (an OnUpdate only while pressed). A quest with
  nothing: one line. Pools per block; the same quest, width, mode and env version places nothing.
  `/candle graph <id> | status | lines auto|rects`.
- Assumed: `CreateLine` on Forever's frames (probed; rects otherwise; the status says which); the nested ScrollFrame
  clipping in the quest sheet; `GetCursorPosition` for the drag; node buttons getting the mouse inside the sheet.

## For CHANGELOG.md (under [Unreleased], Added)

- "Needs and opens" on the quest page: what a quest needs and what it opens as a small picture, two steps each way
  (one with "+N more" when the box is narrow), "all of" and "one of" marked, a click opens a quest, "Show the whole
  chain" drags sideways. `/candle graph <quest id>` prints the same as text; `/candle graph status`.

## Assumptions not recorded in PLAN.md

1. SHEET's `paint(parent, id, env, w)`: `parent` is a frame of SHEET's placed at the block's top left, the painter
   draws from its top left, SHEET draws the title and folds the block if it folds; `id` is the open quest. If SHEET
   instead hands the sheet's content frame and a y, GraphBox needs a one-line change (an offset).
2. The order value 50 is a guess (SHEET's own block orders are not known here).
3. After the chain link's click the height changes; GraphBox asks `NS.QuestSheet.changed()` first (not in the
   contract), then the window's `state:emit(State.scopes("box"))`, then repaints in place.
4. "+N more" sides: a quest of the two-step picture in the quest's own layer counts as "after".
5. `CreateLine` is assumed to behave as in modern clients (see `notes/graphbox.md`); the picture tool has no
   CreateLine, so the scenes force rects (`GraphBox.LINES = "rects"`).
6. All sizes are guesses for the first look in game.

## What the owner must try in game (after a restart)

1. `/candle graph status`: read the first line (is the block on the quest page?) and the "lines:" line (CreateLine
   or rects, and why).
2. Open Bandarion Keep (96899, Tirisfal Glades) or any quest in a chain in Candle's window and scroll the quest box
   to its end: is "Needs and opens" there, readable, with "all of" above Bandarion Keep?
3. Hover a node: the quest's tooltip lines. Click one that is not the open quest: that quest opens in the box.
4. Click "Show the whole chain" on a long chain (The Dead Fields, 437): the chain shows; drag it sideways with the
   left button; "Back to this quest" returns. Watch for "something of Candle's failed" in chat.
5. Open The Chill of Death (375): one line says nothing comes before or after it.
6. `/candle graph 96899` in chat: the text form. Then `/candle graph status` again and send the lines
   (they are saved under `collect.said`).
7. If the lines look wrong (thick, missing, misplaced): `/candle graph lines rects`, reopen the quest, compare.

## Needed from files I do not own

- **SHEET (`QuestSheet.lua`)**: `QuestSheet.block` as in the contract, calling `paint(parent, id, env, w)` with a
  frame of its own per block placed at the block's top left. Please also offer `QuestSheet.changed()` (repaint and
  re-lay the page) so a block whose height changes on a click of its own can ask for it; without it GraphBox uses
  the window's box signal (`NS.Window.state:emit(NS.State.scopes("box"))`), which reaches only the window's panel.
- **SHELL (`Window.lua`)**: `Win.openQuest(id)` per the contract (GraphBox falls back to `Win.open(id)`).
- **Picture tool (`tests/lua/picture_client.lua`, not mine)**: a stand-in `CreateLine` (a line region drawn by
  `tools/picture.py`) would let the scenes show the CreateLine path; today they force rects.
