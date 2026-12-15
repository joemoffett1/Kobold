# Wave C, TABLE: hand-back (2026-11-21)

## What was built

"All quests": every quest in one table, a view of Candle's window (`KoboldsCandle/TableView.lua`; design and
details in `notes/tableview.md`). Filter bar on top (FILTERS' component, or a note without it), a count line
("312 found, 2,050 of 5,543 judged ..." then "312 of 5,543: Zone: Westfall · Level 10 to 18"), a header that sorts
on a click (again: reversed, a triangle on the sorted title), rows as a pool as tall as the view with the list's
marks, names through `Model.taggedName` / `NS.Names.questTagged`, done and "not for you" rows dim; wheel and a
draggable scroll bar of ours; a column picker through `NS.Window.popup`; a click selects and calls
`NS.Window.openQuest(id)`; hover shows `Panel.questTip`'s lines plus the shown columns' tips. Judged a slice a frame
only while shown. Columns give way to the width in a fixed order (said on the Columns button) so the table fits
beside the quest box. Columns, sort and filters saved under `settings.table`.

Registration follows the planning session's correction: `NS.Window.registerView(def)`, else a callable
`NS.Window.view`, at load and again from `NS.onStart` (once). `/candle table` opens the view through
`NS.Window.state:setView("all")` + `NS.Window.toggle(true)` when registered; otherwise (and with `/candle table
<text>`) it prints the count line and the first 10 rows in chat, judged a slice a frame. FILTERS' final contract
(`env`, `spec`, `onLayout`, `Layout(w) -> height`) and LANG's `NS.Names` (questTagged, zone, quest + fold for the
name sort, `onChange` once with one coalesced repaint) are used, both stood in by the test.

## Files

- Added: `KoboldsCandle/TableView.lua`, `tests/lua/table_mock.lua`, `tests/lua/table_shell.lua` (stand-in shell,
  used by the test and the scenes; not a test itself), `notes/tableview.md`, this note.
- `KoboldsCandle/KoboldsCandle.toc`: `TableView.lua` as the last line, header item "19. TableView.lua", "40 files".
  **A new .toc file: the game must be restarted.**
- `tests/lua/toc_mock.lua`: 39 -> 40 files; `before("Window.lua" / "Query.lua" / "Panel.lua", "TableView.lua")`;
  and the help check `not help:find("/candle tab", 1, true)` became `not help:find("/candle tab%f[^%w]")`, because
  `/candle table` contains the removed word "tab" (forced by the new command).
- `tests/lua/picture_scenes.lua`: four scenes after `candle-oneof-all`: `table-default`, `table-level-desc`,
  `table-filters`, `table-picker`.

## Tests

`python tools/build.py --test`: **46 passed, 0 failed** (45 before + `table_mock.lua`, 138 checks; noauto_test
42 files, 0 failed). Pictures: `table-default`, `table-level-desc`, `table-picker` clean (0 in every section);
`table-filters` has one "text over its box": a quest name ("The Sparklematic 5200! (part 1 of 2) ?") cut in the
name column beside the quest box, which the game draws with an ellipsis by design (the stand-in counts any cut text).

## Lines for PLAN.md section 7

- **All quests** (wave C TABLE, `TableView.lua`, `notes/tableview.md`; off-game only, NOT seen in game; new .toc
  file, restart): a view of the window, key `all`. Every quest in one table: filter bar, count line from
  `Query.describe`, sortable columns (`Query.columns()`, defaults the ten of `notes/query.md`), a column picker,
  the list's marks and colours, done quests dim; a click opens the quest box beside it. Judged a slice a frame
  (`Query.BUDGET`) while shown only; rows are a pool. Columns give way to the width in `TV.DROP` order. Saved:
  `settings.table = { columns, sort, desc, filters }`. `/candle table` opens it (without the view host: rows in
  chat). Assumed: the sort triangles in Arial Narrow, the game's ellipsis on a cut cell, the per-frame cost.

## Lines for CHANGELOG.md ([Unreleased])

- Added: "All quests", every quest in one sortable table with a column picker and the filter bar; a click opens
  the quest beside it. `/candle table`.

## Assumptions not in PLAN.md

1. Arial Narrow on Forever has the triangles U+25B2 / U+25BC (sort mark); else a box shows (`TV.SORT_MARK`).
2. A non-wrapping font string with a set width is cut with an ellipsis by the client (as on retail).
3. 50 quests a frame (Query's figure) keeps a frame light in game; not measured.
4. Defaults chosen here: sort by level, low first; a first click on a title sorts low first; no filter at first, so
   a Horde character sees Alliance quests too (dim, "not for you") until a filter says otherwise. The owner may
   want "my faction" as the starting filter (FILTERS' bar or a default spec here: one line).
5. While judging, rows show in the order judged, sorted once the job is done (no re-sort every frame).
6. Done, "not for you" and locked-out rows are dimmed (the brief named done ones).
7. `GetCursorPosition` / `IsMouseButtonDown` for the thumb drag, behind type() and pcall.
8. The shell calls `onShow(frame)` / `onHide(frame)` / `layout(frame, w, h)` / `paint(frame, scopes, env)` with the
   frame `build` returned (the view also works with nil: the last view built).

## What the owner should try in game (after a restart)

1. Open Candle's window, pick "All quests" in the top bar (or `/candle table`). The count line should run up
   ("... judged ...") for a second or two with no stutter, then read "5,5xx of 5,5xx: Every quest".
2. Scroll with the wheel and by dragging the thumb at the right; every row must keep its columns lined up.
3. Click "Level" twice: highest first, a small triangle beside the title (a box instead = assumption 1 wrong).
4. Click "Columns", tick "Zone", untick "Type"; close with a click outside; `/reload`: the same columns and sort.
5. Click a row: the quest box opens beside the table and the table narrows; the button should read
   "Columns (N hidden)"; long names end in "..." (assumption 2).
6. Hover a row: the list's tooltip, then Reward / Reputation lines.
7. Set a filter in the bar (e.g. Can take, Level 30 to 40): the count line names it; `/reload` keeps it.
8. If anything fails, `/reload` and send `collect.said["(errors)"]` from the saved file.

## Needed from files I do not own

- SHELL: `NS.Window.registerView`, `NS.Window.openQuest(id)`, `NS.Window.popup` / `popupClose`, `state:setView`,
  `NS.Window.toggle` as the planning session described (stood in by `tests/lua/table_shell.lua`).
- Query.lua (not changed): rows built while judging cannot be read through the API (`job:rows()` is nil until done);
  the table reads `job.found` directly. A `job:partial()` accessor would make that a contract. Also Query sorts
  names on the data's lower case; with `NS.Names` the table re-sorts by `Names.fold` itself.
