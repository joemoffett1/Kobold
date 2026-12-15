# Wave C, LIST: the zone list as a quest log reads (2026-11-21; off-game tests only, NOT seen in game)

The design, the order and the assumptions are in `notes/view.md` section 12. No new file: **`/reload` is enough.**

## What was built

1. **One-line rows by default** (`normal`, 26 high): the mark, the name in its level colour, a dim second half
   anchored to the name (in progress: what is left, "0 / 1 Marcel's Head +1 more"; to take: the giver, left out
   under a "near <giver>" header; ready: nothing), then from the right the track box, the XP at your level ("2,800
   xp", "~" for an estimate), the level, the chain badge, two kind symbols. `compact` (20 high) is tighter;
   `roomy` is the old two-line card. Saved as `settings.rowSize` through `NS.rdEnum`; `Panel.rowSize()` answers
   exactly "compact" | "normal" | "roomy"; `Panel.setRowSize(size)` saves it and rebuilds every panel's list.
   No text is placed by an estimated width: the name and the second half are sized by the game's own measure and
   shortened with "..." by it (`Panel.fitText`); the level and XP are right-aligned boxes for the named face.
2. **"You can take" order** (U7): for you (not grey, not 5+ above) by closeness of level to the character's, cut by
   area (nearest area first when on the map, else the area with the closest quest), then "Well above your level"
   (lowest first), then "Low level", folded. A level 36 character in Undercity now opens on To Steal From Thieves
   (36), not on level 60 books. The map's markers keep their old order (so merged markers are named as before).
3. **Goals section** at the top when `NS.Goals.list()` has goals: each goal one row with what is in its way
   (`NS.Goals.summary`): next step, lock, reason it cannot be reached, "Done"; another zone's goal starts "in
   <zone>" and opens there. The panel also listens to `NS.Goals.onChange`.
4. **Chain badge**: a chain sign of ours (1 px rules, no art) beside "1/2"; the tooltip says "Chain X: step 1 of 2".
5. **Filter slot**: with `NS.Filters.create`, the head holds the bar (keys `labels`, `state`, `level`, `chain`), laid
   out by `bar.Layout(w)` and placed by the height it returns; the list keeps what Query keeps (`Panel.judge`).
6. Kept: the log first, ready quests by hand-in place, "In your log, elsewhere" by zone and folding, the tracked
   strip, hover lighting, shift-click through `Panel.rowClick` (not renamed).

Asked by the planning session during the work, **in**: `View.mark` puts an `ignore`d quest ("Hide this quest") in
section `other` unless it is in the log (view_test checks both); the list's search matches through
`NS.Names.folded / fold / matchFolded` when LANG's `NS.Names` is there (stand-in test); `Panel.rowSize()` is the
reader SETTINGS wants; the FILTERS bar is called as its builder describes (`bar.Layout(w)` with a dot).

## Files changed (no file added)

- `KoboldsCandle/Panel.lua`: row sizes, the one-line layout, `fitText` / `measure`, Goals, filter slot and spec,
  folded Low level, the chain sign, tooltip lines (XP, step N of M, goal); `lineOf` no longer repeats an unsure
  quest's reason; `Paint` wraps `paintNow` (a `painting` flag for the bar's own re-layout).
- `KoboldsCandle/View.lua`: `View.band`, `View.closeness`, the new "You can take" sort, `View.areas` with
  `HIGH_AREA`, `row.xpEst`, `full.placed` + `sortByPlace` for the markers, the `ignore` section rule, `NS.Names`
  matching in the search.
- `tests/lua/view_test.lua`: part 6's area checks follow the new order; part 7 (LIST3, Undercity at 36, Names);
  part 1 the hidden-quest checks.
- `tests/lua/window_mock.lua`: **only the new block "LIST3"**, inserted between the LIST2 block and the MAPS block
  (one `do ... end`; nothing else in the file touched).
- `tests/lua/picture_scenes.lua`: scenes `list-normal`, `list-compact`, `list-roomy`, `list-goals`, `list-filter`,
  right after `candle-log`. All five reports clean (no unresolved region, no missing call, no overflow).
- `notes/view.md` section 12; this file.

## Tests

`KOBOLD_DB=... python tools/build.py --test`: **45 passed, 0 failed** (was 45). view_test 223 -> 242 checks,
window_mock 812 -> 861, test_picture 577 -> 612 (the five new scenes), world_mock 504 unchanged.

## Lines for PLAN.md section 7

```
- **The zone list as a quest log reads** (wave C, LIST, 2026-11-21; notes/view.md 12; off-game only, NOT seen in
  game; /reload): one-line rows by default (name, a dim second half with what is left or the giver, level and XP
  at the right), compact and roomy (the old card) as settings.rowSize (Panel.rowSize / setRowSize); names and
  second halves sized and cut by the game's own text measure. "You can take" for you first by closeness of level,
  by area (nearest first on the map), then "Well above your level", then "Low level" folded: a level 36 character
  in Undercity opens on To Steal From Thieves, no longer on level 60 books. A Goals section at the top (NS.Goals),
  the chain badge with a sign and "step 1 of 2", the filter bar's slot (NS.Filters; Query judges the rows). A
  hidden quest (mark ignore) leaves the list unless "Show done and not for you". Assumed: GetStringWidth /
  GetUnboundedStringWidth answer for our font strings.
```

## Lines for CHANGELOG.md `[Unreleased]`

```
### Changed
- The zone list reads like a quest log: one line per quest (name, what is left or who gives it, level, XP), with
  compact and roomy sizes; "You can take" starts with quests near your level, quests far above you after them,
  low-level ones folded at the end; the chain badge shows a chain sign and says "step 1 of 2".
### Added
- A Goals section at the top of the zone list, saying what is still in each goal's way.
- The zone list takes the filter bar (kind, state, level range, only chains) when it is there.
```

## Assumptions not in PLAN.md

- `GetUnboundedStringWidth` (or `GetStringWidth`) answers our font strings' real width on Forever, and `SetWidth(0)`
  frees a font string's width. Without a measure, the one-line name is not capped.
- Hubs named "near <name>" name their main giver (Model.hubs does so); rows under such a header omit that giver.
- Row heights 20 / 26 / 46, XP box 54 and level box 22 for ARIALN 12, the name's 0.62 share: first look in game.
- The filter spec is kept per window state, not saved; held quests the data lacks are never filtered out.
- Goals are hidden while a search or a marker filter is in use.

## For the owner, in game (after /reload)

1. Open Candle in a city you have quests in: each quest is one line; the second half says what is left (in
   progress) or who gives it; level and XP at the right. Check nothing overlaps and long names end in "...".
2. Under "You can take": the first quests are near your level; "Well above your level" comes after; "Low level"
   is folded at the end, a click opens it.
3. Hover a row with a chain badge: the tooltip says "step 1 of 2". Check the small chain sign is readable.
4. Set a quest as a goal (quest page): a Goals section appears at the top; a goal in another zone says "in <zone>";
   a click opens it there.
5. When the settings panel has Row size: try compact and roomy.
6. When the filter bar is there: set Level and Only chains, the list follows; clear them, everything is back.

## Needed from files I do not own

- `Query.lua` (owner of Query): an `opts.ids` for `Query.start` (judge only these ids). `Panel.judge` now replaces
  `job.queue` / `job.pos` after `Query.start`, which works with today's Query but relies on those two fields.
- Nothing else; `.toc`, `toc_mock.lua`, `noauto_test.lua` unchanged.
