# Wave C, FILTERS: hand-back (2026-11-21)

## What was built

`NS.Filters.create(parent, { keys, onChange, spec, env, values, onLayout })` -> `{ frame, Layout(w) -> height,
spec(), set(spec), summary(), clear(), open, close, menuKey, menuRows, keys, view, notes }`: the filter bar, one
component for LIST and TABLE (contract of `notes/wave-c-d-plan.md` 3.1, plus `clear()` and the optional `env`,
`values`, `onLayout`). Default chips: level, labels (Query's "kind" filter: dungeon, raid, PvP, class, profession,
elite ... and objective kinds), state, chain (only chains), zone. Titles, kinds, values and the chip's words are
Query's own (`Query.filter`, `Query.values`, `Query.describe`); the spec runs through `Query.run` unchanged.
Set filters: a ticked, multi-select menu, grouped, scrolling; range: From / to boxes + around your level, 1-10 ...
50-60, Any; number / text: one box; flags and chain / rep: a toggle. An x on each set chip, Clear all. Typing is
coalesced to one change 0.3 s after the last key (`NS.after`). Menus go through `NS.Window.popup` when it exists,
else a child of the holder with a Close control. Details: `notes/filters.md`.

## Files

- added `KoboldsCandle/Filters.lua`, `tests/lua/filters_mock.lua`, `notes/filters.md`, this note
- `KoboldsCandle/Skin.lua`: ONE block appended at the end (nothing existing changed): `Skin.EST_CHAR`,
  `Skin.textWidth(fs, role)`, `Skin.textHeight(fs, role)`, `Skin.editBox(parent, role, width, height)`
- `KoboldsCandle/KoboldsCandle.toc`: `Filters.lua` as the last line; header line "19. Filters.lua ..." and
  "# 40 files." (was 39)
- `tests/lua/toc_mock.lua`: `#files == 40` (was 39) and one line: `before("Skin.lua", "Filters.lua");
  before("Query.lua", "Filters.lua"); ok(at["Filters.lua"] ~= nil, ...)`. Other builders add files too: the
  merging session sets the final count.
- `tests/lua/picture_scenes.lua`: four scenes inserted at the very end, before the command-line block:
  `filters-bar`, `filters-wrapped`, `filters-set-menu`, `filters-range-menu` (all reports clean: 0 unresolved, 0
  calls missing, 0 text over its box, 0 outside).
- `noauto_test.lua` unchanged (Filters.lua passes it).

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **46 passed, 0 failed** (45 before +
`filters_mock.lua`, 206 checks).

## Lines for PLAN.md section 7

- **The filter bar** (`Filters.lua`, wave C FILTERS, `notes/filters.md`; off-game only, NOT seen in game; new
  `.toc` file: restart): `NS.Filters.create(parent, opts)` -> a row of chips over Query's filters (level, labels,
  state, chain, zone by default), each with a menu (ticked multi-select lists, grouped and scrolling; From / to
  boxes and level presets; a toggle for flags and "only chains"), an x per set chip and Clear all; the spec is
  Query's own and runs through `Query.run` unchanged; typed numbers are one change 0.3 s after the last key.
  Menus go through `NS.Window.popup` (SHELL) when it exists, else a child of the holder with Close. Chip widths
  are the client's `GetStringWidth` (`Skin.textWidth`); the stand-in has none, so off-game they are an estimate.
  Not known on Forever: our EditBox's fonts and scripts, `SetWidth(0)` after a cut label, the wheel on a popup.

## Lines for CHANGELOG.md (Unreleased, Added)

- The filter bar: chips for level, labels, state, only chains and zone, each with a menu, an x to clear it, Clear
  all and a one-line summary; a component the zone list and All quests can hold (`Filters.lua`). New file: the
  game must be restarted.

## Assumptions not in PLAN.md

- The EditBox calls (`SetFont` via `Skin.font`, `SetNumeric`, `SetMaxLetters`, `SetTextInsets`, `ClearFocus`)
  and its scripts (`OnTextChanged`, `OnEnterPressed`, `OnEscapePressed`, `OnEditFocusLost`) behave as retail's.
  Typing is told from our own setting of the text by a guard and by comparing the text, not by `userInput`.
- `FontString:SetWidth(0)` restores the natural width after a long label was cut.
- `EnableMouseWheel` on the menu reaches it once the popup is a child of the catcher.
- `Query`'s `chain` and `rep` take `true` (read from Query.lua's norm functions): their chips toggle.
- Without `NS.Window.popup` Escape does not close a menu (Close, the chip again, or another chip do).
- Sizes: chip padding 9 x 4 (the kit's), gaps 6 / 4, menus 236 wide, 22 px lines, 14 lines before scrolling,
  level presets of ten, "around your level" = 3 either side.

## What the owner tries in game (once LIST or TABLE holds the bar)

1. Restart the game (new `.toc` file). Open the view that holds the bar.
2. The chips sit on one line at full width; make the window narrow: they wrap onto a second line, nothing cut or
   overlapping, and the x of a set chip sits right after it.
3. Click Level: the menu opens under the chip; the mouse lights each line (the highlight); "Around your level"
   reads your level +/- 3; click "10 to 20": the chip reads "Level 10 to 20", the list changes once.
4. Type 12 in From: the list changes once, a moment after you stop typing (not per key); Enter takes it at once.
5. Click State, tick Can take and Soon: both ticked, the chip reads "Can take or Soon"; click outside: it closes.
6. Click Labels: the headings Labels and Objective; Zone: the continents and dungeons; the wheel scrolls both.
7. Click Chain: the chip turns on ("In a chain") with no menu; again: off.
8. Click an x: that filter goes; Clear all: every filter goes. Tell me if any click did nothing (`/candle view`
   and `collect.said["(errors)"]` keep what failed).

## Needed from files I do not own

- **SHELL** (`Window.lua`): `NS.Window.popup(frame, onClose) -> ok` and `NS.Window.popupClose()` as RULES.md says.
  The bar relies on: `popup` returning true when it took the frame, calling `onClose` once when the popup goes
  (outside click, Escape, another popup), and `popupClose()` closing the popup now shown and calling its
  `onClose`. The menu is anchored to its chip BEFORE `popup` is called.
- **LIST** / **TABLE**: create the bar with `onChange` (re-run or start the Query job) and call `bar.Layout(w)` in
  their own layout, placing what follows under `bar.frame` by the height it returns (or `onLayout`). They keep the
  spec if they want it saved.
