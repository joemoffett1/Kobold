# All quests: the reference table (wave C, TABLE, 2026-11-21)

`KoboldsCandle/TableView.lua` (`NS.TableView`), last in the `.toc`. Off-game tests only, NOT seen in game. The
owner: "the list view is very important ... something people can use to reference easily". Built on Query.lua
(`notes/query.md`); the old work plan's U3.

## What it is

A view of Candle's window (the shell's, SHELL's `Window.lua`), key `all`, title "All quests", order 20:

- **Filter bar** at the top: FILTERS' `NS.Filters.create(frame, { keys = every Query filter key, env, spec,
  onChange, onLayout })`; the table sits under the height `bar.Layout(w)` answers and is laid out again on
  `onLayout`. The bar saves nothing: the table keeps the spec in `settings.table.filters` and hands it back as
  `spec` next time. Without `NS.Filters`: a dim note "Filters are not loaded: every quest is shown."
- **Count line**: while judging "312 found, 2,050 of 5,543 judged ...", then "312 of 5,543: Zone: Westfall ·
  Level 10 to 18" (`Query.describe`; "Every quest" with no filter). At its right the **Columns** button (it reads
  "Columns (3 hidden)" when columns gave way to the width).
- **Header**: a button per column with its title; a click sorts by it (low first), again reverses. The sorted
  title is gold with a triangle beside it, anchored to the title (before it on a right-aligned column).
- **Rows**: a pool as tall as the view (23 frames at 660 high), re-filled on scroll; mouse wheel 3 rows a notch;
  a scroll bar of ours (thumb dragged with the cursor, a click on the track moves a page). Each row: the mark of
  the zone list (`View.mark` from the state Query judged, `Skin.mark`, "progress" drawn as "take" as the list does),
  the name in the quest's colour, named through `Model.taggedName` (or `NS.Names.questTagged`), then the cells of
  `Query.columns()`. Done, "not for you" and locked-out quests are dim (0.55), never hidden by the table itself.
  A click selects the row and calls `NS.Window.openQuest(id)`; the hover shows the list's own tooltip
  (`Panel.questTip`, read only, from a row shaped as the list's) plus the tips of the shown columns (reward items,
  reputation, chain ...).
- **Never a freeze**: `Query.start(spec, env, { keep = true })`, one `job:step(Query.BUDGET)` a frame from an
  OnUpdate that is set only while the job runs AND the view is shown (hidden: it stops; shown again: it goes on).
  Rows show in the order judged while judging, sorted when done. A new filter spec starts a new job (the old one
  cancelled); a sort re-sorts what was found (`job:sort`, nothing judged again); a new `NS.envVersion()` on a
  paint judges again keeping the scroll place.
- **Widths** (`TableView.widths(keys, w) -> boxes, dropped`): number columns fixed (`TV.WIDTH`), text columns a
  wanted and a least width, the name the rest (at least `TV.NAME_MIN` = 180, 60% of any spare width). Short of
  room the text columns come down to their least, then columns give way in `TV.DROP` order (type, reward, ...,
  needs, money ...). At 1100 the ten default columns all show; beside the quest box (about 700) Type, Reward and
  Needs give way. Cell texts are given a width and cut by the game (no text is measured).
- **Column picker**: a popup through `NS.Window.popup(frame, onClose)` (a child of the window's catcher; each line
  its own box, a level above the popup, a HIGHLIGHT texture), else a plain child of the view with a Close line.
  A tick per column (Quest always), "Default columns".
- **Saved** (`settings.table`, typed readers): `columns` (rdArr, unknown keys dropped, name always, empty =
  defaults), `sort` (rdStr, an unknown column reads as level), `desc` (rdBool), `filters` (rdObj, keys that are
  not Query filters dropped). Default: the ten default columns, by level, low first.
- **NS.Names** (LANG): the name through `questTagged`, the Zone column through `zone`, a sort by name re-done on
  `fold` of `quest` once per finished job or sort; `onChange` listened to once, one repaint a frame (coalesced
  through `NS.after(0)`).

## After the review (2026-11-21, `notes/review-wave-c.md` V2, V8, V9, V11, V12, V16; off-game tests only)

- **A refresh keeps what is shown** (V2): a new `NS.envVersion()` on a paint (or on the next show when it moved while
  hidden) starts a new job with `start(true)`: the rows drawn and their order are held (`self.hold`), the scroll place
  and the selection (a quest id) stay, the count line says "(updating ...)"; the new rows replace them when the job
  is whole and sorted (clamped only if the list is shorter). Hidden: nothing is judged.
- **Sorting is sliced** (V8): above `TV.SORT_SLICE` (600) rows the keys are made `TV.KEY_BUDGET` (400) rows a frame
  and the rows merged `TV.SORT_BUDGET` (3,000) moves a frame (a stable bottom-up merge sort, Query.sortRows' order,
  pinned against it), the rows keeping their order meanwhile; a sort by name with `NS.Names` folds each name once in
  the key pass, never in the comparator. Level descending over 3,551 rows: about 16 frames of at most 400 keys or
  3,000 moves (it was one frame: Query's sort, then 3,551 `Names.quest` + fold and another full sort).
  Query's own job still sorts every found row in its last step (one frame; Query.lua is not this file's).
- **The other faction** (V9): `TV.OTHER_SIDE = false`: the table starts with Side = the character's side and "both"
  (a chip; cleared, `settings.table.sideCleared` remembers it and every quest shows, the other faction's dimmed as
  not for you). The count line says what it counts: "3,551 of 5,543 quests match: Side: Horde or Both factions".
- **The chips** (finishing pass): `keys` = `TV.FILTER_KEYS` (level, zone, state, labels, chain, side), `more` = every
  other filter of Query in `Query.filters()` order (`TV.filterMore()`), behind the bar's "More filters" chip. A saved
  spec that sets a `more` filter shows its chip by itself (Filters.lua), so the old "a chip for any saved key" is gone.
- The Columns button is unlit when the picker closes by an outside click or Escape (V11); the selected row is no
  longer drawn selected once `NS.Window.state.open` is false (Back, V12); `/candle table <text>` reuses one frame (V16).

## Registration and the chat command

`TableView.register()` at load and again from `NS.onStart`: `NS.Window.registerView(def)` when it exists, else a
callable `NS.Window.view` (a function or a table with `__call`); neither = no shell. `/candle table` with the view
registered: `NS.Window.state:setView("all")` then `NS.Window.toggle(true)`. Without it, or `/candle table <text>`:
the query judged a slice a frame, then the count line and the first 10 rows (name · level · state · zone) in chat.

## Tests and pictures

`tests/lua/table_mock.lua` (138 checks, the real data) with `tests/lua/table_shell.lua`, a stand-in of the shell
(registerView, openQuest with a real Panel as the quest box, popup / popupClose with a catcher, state:setView,
toggle). Scenes `table-default`, `table-level-desc`, `table-filters` (stand-in bar, a row clicked, the quest box
beside), `table-picker` (`python tools/picture.py <scene>`).

## Not known, to check in game

- The sort triangles (U+25B2 / U+25BC) in Arial Narrow: a box would show on a face without them
  (`TableView.SORT_MARK = { asc = "^", desc = "v" }` switches).
- That the game draws an ellipsis on a cut cell (`SetWidth`, no word wrap), as on retail.
- The per-frame cost: 50 quests a step from Query's own timing guess; not measured in game.
- `GetCursorPosition` / `IsMouseButtonDown` for the thumb's drag (both behind type() and pcall).
