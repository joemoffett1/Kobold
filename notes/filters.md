# The filter bar (wave C, FILTERS, 2026-11-21): `KoboldsCandle/Filters.lua`

One component any list of quests can hold (LIST's panel, TABLE's All quests): a row of chips, one per filter of
`Query.lua`, each with a menu, and a one-line summary. The spec it makes is Query's own (`{ filters = { [key] =
value } }`, notes/query.md) and runs through `Query.run` unchanged. Off-game only: **not seen in game.**

## API

```lua
local bar = NS.Filters.create(parent, {
  keys = { "level", "labels", "state", "chain", "zone" },   -- the default (Filters.DEFAULT_KEYS)
  onChange = function(spec) ... end,   -- once per change
  spec = { filters = { ... }, sort = ..., columns = ... },   -- shown at first (no onChange)
  env = fn() | table,                  -- default NS.env(): the level for "around your level", the zone list
  values = { giver = fn(env) | list }, -- choices for a set Query has no list for: { {value, text [, group]} }
  onLayout = fn(height),               -- the bar laid itself out again after a change and is now this high
  more = { ... },                      -- optional: filters behind one "More filters" chip (below)
})
bar.frame                -- child of parent; the holder anchors it (TOPLEFT) and calls Layout
bar.Layout(w) -> height  -- wraps the chips onto lines at width w; sets the frame's size
bar.spec()               -- a copy: filters plus any other field of the spec given (sort, columns)
bar.set(spec)            -- shows a spec; NOT a change (no onChange)
bar.summary()            -- Query.describe(spec, env): "Level 30 to 40 · Can take · Dungeon", "Every quest"
bar.clear()              -- everything off; one onChange when anything was set
bar.open(key) / bar.close() / bar.menuKey() / bar.menuRows() / bar.keys() / bar.view / bar.notes
```

Dot or colon both work. Keys Query does not know are left out and listed in `bar.notes`.

## What each chip does

- A chip shows Query's own **title** (Level, Labels, State, Chain, Zone ...) and, when set, Query's own words for
  the value (`Query.describe`'s part for that key: "Level 10 to 20", "Can take or Soon", "Zone: Westfall", "In a
  chain"), drawn "on" (the kit's `Skin.chip` / `setOn`). A small **x** beside a set chip clears it; **Clear all**
  follows the last chip while anything is set. No second vocabulary: "kind" (dungeon, raid, PvP, class,
  profession, elite ... and the objective kinds) is Query's `labels` filter and its chip says "Labels".
- **set** filters with choices (`Query.values` or `opts.values`): a menu of lines with tick boxes, several at once
  (Query takes a list for every set), "Any" first, grouped under headings when the values carry groups (labels:
  "Labels" then "Objective"; zone: the continents, Dungeons, Raids, Unconfirmed dungeons). Long lists scroll with
  the wheel (14 lines shown, a thumb at the right).
- **chain** and **rep** without a list (Query reads `true` for both: "in any chain", "any reputation") and every
  **flag** (ignored, unseen): the click toggles `true` on and off; no menu.
- **range** (level, needs): From and to boxes, "Around your level (L-3 to L+3)" when the level is known, 1 to 10,
  10 to 20 ... 50 to 60, Any. The preset that equals the range is ticked.
- **number** (xpNow, xpFull, money): one "At least" box; **text**: one "Contains" box.
- A set with no list (giver, hub, rewardItem): the menu says "Chosen from a quest's page or a list" and lists what
  is set, ticked, so it can be taken off.
- Typed numbers and text become ONE change `Filters.TYPE_WAIT` (0.3 s) after the last key (`NS.after`; without a
  timer at once); Enter, leaving the box or closing the menu takes them at once.

## More filters (`opts.more`, 2026-11-21, the review's "Also to settle")

```lua
NS.Filters.create(parent, { keys = { "level", "zone", "state", "labels", "chain", "side" },
  more = { "needs", "xpNow", "xpFull", "money", "rep", "text", ... }, onChange = ... })
```

- `keys` are the chips always on the bar; `more` are behind ONE **More filters** chip placed after them (before
  Clear all). Its menu (titled "More filters", lines without tick boxes, Query's titles, in `more` order) lists the
  `more` filters NOT on the bar; with all of them on the bar the chip is hidden.
- Choosing a line closes the menu and **adds that filter's chip** to the bar (after the `keys` chips, in `more`
  order). Adding is not a change (no `onChange`). A filter whose chip has a menu (set, range, number, text) opens
  its menu at once; a toggle (flag, chain / rep without a list) just appears, to be clicked.
- An added chip **has an x at all times**: unset, the x takes it off the bar; set, the x clears it (one
  `onChange`) and takes it off. It stays on the bar while set and while the player has not taken it off.
- A spec (`set(spec)`, `opts.spec`, or a value set any way) that sets a `more` filter shows its chip. `set()`
  keeps the chips the player added and has not used yet, adds those the new spec sets, and drops those that were
  set and are no longer. `clear()` takes every added chip off (one `onChange` only if something was set).
- `bar.keys()` = the chips on the bar now; `bar.moreKeys()` = the `more` list; `bar.moreChip()` = `{ b, fs }` or
  nil. `bar.open(key)` on a `more` key adds its chip first. A key in both lists counts once (noted).
- Absent `more`: exactly the bar as before (no More chip; `keys()` unchanged).

## The keyboard (review F1, 2026-11-21)

**While an edit box of a menu holds the keyboard, nothing but the player takes it away**: a click elsewhere (a
menu line, the chip, a click outside closing the popup), Enter, Escape, the menu closing or being hidden by
anything (`OnHide` of the menu, hooked: the window closing, its owner). A repaint of the menu, the 0.3 s commit of
what is typed, the holder's `set()` or `Layout()` never hide, re-anchor, re-level, rewrite (`SetText`,
`SetNumeric`, `SetMaxLetters`, `SetWidth`) or unfocus that box: the rest of the menu is updated around it; only
boxes no drawn line uses are hidden. Focus is read with the box's `HasFocus()`, else what `OnEditFocusGained` /
`OnEditFocusLost` last said. Clicking From then To at once: From's focus-lost commits From, To keeps the keyboard.
Before the fix every paint hid each box and called `ClearFocus`, so after a pause the next key went to the GAME.
- A preset or **Any** clicked while typing wins (review F6): the typed value is dropped, the boxes give the
  keyboard back and show the preset; one `onChange`.
- No change, no `onChange` (F7): a value equal to the current one (deep) is not a change.
- Boxes take 2 digits for a level, **7 for the number filters** (XP, money in copper: 999g 99s 99c; F3), 60
  letters for text (`Filters.MAX_LETTERS`, widths `Filters.BOX_W`: 44 / 64).
- Values (F8): `rep = false` is off (Query's `asSet(false)` is nil); `chain = false` stays "not in a chain"; "Any"
  is ticked only when the value is off (`labels = { none = {...} }` is not "Any"); `chain = true` / `rep = true`
  with a list of choices shows a ticked line to take it off, and ticking a value replaces the `true`.
- Other edit boxes: `Skin.editBox` (this kit) is used by `Filters.lua` only. Not this file's: `Window.lua`'s zone
  list filter (SHELL; review S4) and `Panel.searchBox` (its `sync` writes the text only when it differs after
  trimming, so a repaint does not rewrite what is typed).

## Menus are popups

`NS.Window.popup(frame, onClose)` when it exists (SHELL's contract, not in this copy: stood in by the test). Without
it the menu is a plain child of the bar's parent, a level 20 above the bar, closed by its **Close** control or a
click on the chip again (Escape does not close it then). Each line is a Button of its own, its box from the menu's
edges, a level above the menu's, with a HIGHLIGHT texture. Title and Close are anchored to each other.

## Layout

Chips are placed left to right, `Filters.GAP` 6 apart, a new line when the next does not fit, lines 4 apart. A
chip's width is its label's width **as the client measures it** (`GetStringWidth`, through the new
`Skin.textWidth`) plus the kit's padding (9 a side); the x and Clear all likewise. Where the client answers no
number (the tests' stand-in) the width is an ESTIMATE: characters x the face's size x 0.5 (`Skin.EST_CHAR`). Line
height is the label's `GetStringHeight` + 8 (estimate: size x 1.2). A chip wider than the bar is cut to fit
(`SetWidth` on its label). The x is anchored to its chip's right edge, Clear all to the line.

## Added to `Skin.lua` (one block at its end, nothing existing changed)

`Skin.EST_CHAR`, `Skin.textWidth(fs, role) -> width, "client"|"estimate"`, `Skin.textHeight(fs, role)`,
`Skin.editBox(parent, role, width, height)` (an EditBox in the input colours with a 1 px edge, no auto focus).

## Tests and pictures

`tests/lua/filters_mock.lua` (needs kobold-db, 266 checks; a local stand-in of the keyboard focus: one box holds
it, Hide and ClearFocus drop it, a key with no box focused counts as gone to the game; F1, F3, F6, F7, F8 and More
filters pinned): every chip's spec through `Query.run` with
`Query.strict` on, compared row for row with the same filters written by hand; one change per click, per typing
burst (0.3 s), per clear; set() no change; the summary; wrapping at 150 / 260 / 400; the client's measured width
used; popups through a stand-in `NS.Window.popup` / `popupClose` and the fall back (child of the holder, Close);
menu lines' boxes, levels and HIGHLIGHT textures; the zone list's length and the wheel; a failing onChange caught
(`NS.caught`); nothing saved; no `C_` call, no `_G`, no strata, no UIParent in the file.
Scenes (`python tools/picture.py <name>`, all clean): `filters-bar`, `filters-wrapped` (300 wide, three set, two
lines), `filters-set-menu` (State, two ticked), `filters-range-menu` (Level 33 to 39 = around level 36).

## Assumed, not seen in game

- That an EditBox of ours takes `SetFont` with our file (the kit's `Skin.font`), `SetNumeric`, `SetMaxLetters`,
  `SetTextInsets`, and fires `OnTextChanged` / `OnEnterPressed` / `OnEditFocusLost` as the retail client does.
- That `SetWidth(0)` on a font string gives it back its own width after a cut.
- That the wheel reaches the menu (`EnableMouseWheel`) once it is a child of the catcher.
- The sizes: 236 wide menus, 22 px lines, 14 lines before scrolling.
