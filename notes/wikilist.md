# The Compendium's list widget (WikiList.lua, ticket M1-034, 2026-12-13)

`KoboldsCandle/WikiList.lua` (`NS.WikiList`), in the `.toc` after `Settings.lua`. Off-game tests only, NOT seen in
game. The API is in the file's head comment. Nothing draws it yet: the Compendium's pages will.

## What it is

- One list for every Compendium page (search results, a creature's drops, all recipes). Rows are plain tables the
  caller hands over; columns say how to show them: `kind` text, number, money, link, icon (+ text), source (a short
  mark such as `~` or `F`, explained in the row's tooltip by `marks`).
- **A fixed pool**: as many row frames as rows show, repainted from an offset (TableView.lua's way). 10,000 rows,
  scrolled and sorted: no frame made after the first paint (`tests/lua/wikilist_test.lua`).
- Widths: Shiny's `fitColumns` without its density (`width` fixed, `min` + `flex` share, `drop` = gives way first).
- Sorting: a click on a title (again: reversed), the sort mark beside it (TableView's `SORT_MARK`, one switch).
  `WikiList.sorted` makes each row's key once and sorts once: stable, nil last both ways, text without case.
- Two forms: **given a height** (`Layout(w, h)`): scrolls, the pager line "1 to 50 of 2,319" at the foot's right;
  **embedded** (`Layout(w)`, `opts.limit`): shows `limit` rows then "show all N" at the foot's left; opened, up to
  `maxRows` (30) rows then it scrolls. `opts.onHeight` hears the new height.
- Cut text: the game's `IsTruncated` when it answers, else `Skin.textWidth`; the row's tooltip shows each cut text
  whole (`Skin.tipShow`).
- Colours: `WikiList.LOOKS` names Skin.C tokens only: `dark` (the window's) and `parchment` (the page's; titles in
  capitals as the prototype draws them).

## After the review (2026-12-12)

- **Garbage a scroll step**, measured off-game in `tests/lua/wikilist_test.lua` (frames stubbed to no-ops, so only
  WikiList's own waste counts; 22 rows, 4 columns, 1,000 steps): **before 16.9 KB a step** (the reviewer measured
  about 21 KB in his setup), **after about 0.15 to 0.2 KB onto rows never shown** (a new text per cell, kept) and
  **about 0.01 KB over rows already seen** (the pager line). The test fails above 0.5 KB and 0.05 KB. How:
  - `L:cellText`: a cell's text made once per row index of the current row set, one table per column (no table a
    row); `SetRows` and `Sort` start afresh (`resort`); a column keeps at most `WL.CACHE_ROWS` (4,000) texts.
  - `L:paintRow`: a row frame repaints only when its row, its index, the layout (`gen`) or the row set (`dgen`)
    changed; cells are placed only after a new layout; `SetText` (and the cut measure, the link button's size) only
    when the text changed. Each pooled row keeps its own `txt` / `cutc` / `texts` / `cut` / `rec` tables.
  - `list.view.rows` and `list.view.thumb` are the pool's own records, refilled (read them before the next paint).
  - `WL.money` makes no table, `WL.num` returns at once below 1,000.
- **The tooltip under a still pointer**: `rowEnter` remembers the frame; after every repaint `refreshTip` says the
  new row's tooltip, or hides it when the frame holds no row or the client says (`IsMouseOver`, behind `type()` and
  `pcall`) that the pointer left. No answer from the client keeps the hover.
- **Column titles** get a width: their own measure (the client's `GetStringWidth`) plus a tenth and 4 px, never
  more than the column less its padding and, when sorted, less the mark's own measured width. A cut title shows
  whole in the head's tooltip. The slack exists because a box exactly the measured width was cut in the picture
  tool (its browser draws a little wider than the stand-in measures); it only widens the gap before the mark.
- **Checks on the frames**: `wikilist_test.lua` now also reads the stand-in frames (the text on each row's font
  strings, the row frame's place, shown or hidden, the pager's and the empty line's font strings, the sort mark)
  for the first paint, the middle, the end, a sort, fewer rows, no rows, and the embedded list opened and folded.

## Shared later (not done: TableView.lua is outside M1-034)

Written twice, once here and once in `TableView.lua`: the **row pool** (a fixed set of row buttons repainted from an
offset, hidden past the end), **the scroll bar of ours** (a track and a draggable thumb: `thumb` maths, a click on
the track moves a page, the drag by `GetCursorPosition` / `IsMouseButtonDown`), **the wheel** (rows a notch), and
**the sort mark** beside a title (`SORT_MARK`, already one table). TableView could later draw with WikiList, or both
take one shared piece; WikiList's garbage and tooltip fixes above are not in TableView.

## Pictures

`python tools/picture.py wikilist-drops` (parchment, 15 of 108 drops then "show all 108 drops") and `wikilist-long`
(dark, 2,319 rows by level highest first, scrolled to row 1,201, one cut name). Made-up rows shaped like the HTML
prototype's (`docs/work/kobolds-compendium/prototype`, shots `creatures_1.png`, `items_0.png`).

## Not known, to check in game

- The sort of 10,000 rows is one `table.sort` in one frame (LuaJIT here: a few ms); the game's Lua may take longer.
  TableView slices its sort for this reason; WikiList does not yet.
- That `IsTruncated` answers on Forever, and that the game draws the ellipsis on a cut cell.
- A link cell's button hugs its text by `GetStringWidth`; with the owner's wider replacement font it still follows
  the client's own measure.
- The wheel reaching the body through the row buttons (as in TableView, not seen in game).
- That `IsMouseOver` answers on Forever (the tooltip refresh works without it, trusting OnEnter / OnLeave), and that
  the game sends no OnEnter when a row frame's content changes under a still pointer (the reason for the refresh).
- That `SetWidth(0)` on a font string lets `GetStringWidth` give the title's whole width (assumed; the title is
  measured after it), and that the title's slack is enough with the owner's wider font: a title that fits must show
  without "...".
- That the scroll really feels smooth while the thumb is dragged (the garbage is measured off-game only).
