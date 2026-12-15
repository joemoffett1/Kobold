# M7 web session: the web view (2026-11-15)

Files written: `KoboldsCandle/Graph.lua` (new, logic), `KoboldsCandle/PageWeb.lua` (new, page),
`tests/lua/graph_test.lua` (new), `tests/lua/web_mock.lua` (new), this file. One edit of `KoboldsCandle/PageGoals.lua`
(additions only: the Web action on a chain). `Chains.lua`, `CandleUI.lua`, `CandleShell.lua` needed no change.
Nothing committed. **Nothing seen in game; two new files, so the game must be restarted.**

## What was built

| Part | What |
|---|---|
| `Graph.lua` (`NS.Graph`, no game call) | `Graph.around(id, env [, depth])` (default depth 2), `Graph.chain(id \| chainKey, env)` (keys `c<root>`, `n:<named>`, a named key, a quest id), `Graph.expand(graph, [id,] env)` (one level more from one node, or from every node with more beyond), `Graph.layout(graph [, opts])`, plus `Graph.restate(graph, env)` (states again, nothing moves), `Graph.overlaps(layout)`, `Graph.neighbours(id, side)`, `Graph.CAP = 150`, `Graph.SIZE`. |
| `PageWeb.lua` (`NS.Web`) | Page key `web`, order 3.5 (right after Goals in the rail), `NS.QuestPane.use` for the details pane. `NS.Web.show(id [, { chain = true, depth = n }])`, `NS.Web.rows()`, `.expand([id])`, `.click(id, button)`, `.zoom(step)`, `.fit()`, `.summary()`, `.menuItems(id)`, `.command(rest)`. `/candle web <id or name>`, `/candle web chain <quest, chain name or key>`, `/candle web` (the page) through `NS.command`. |
| `PageGoals.lua` | A chain's checklist ends with "Show as a web"; a chain's line has it in its right-click menu; a "Web" footer button while a chain is picked. Each only when `NS.Web.show` exists (`GP.hasWeb`, `GP.showWeb`, `GP.webItem`). |

### The graph (`Graph.lua`)

- **Edges** from the quest records (PLAN 4.5), always from the quest done first to the one it leads to: `preAll` ->
  `all`, `preAny` -> `any`, `parent` (and the parent's `children`) -> `parent`, `next` -> `next`, `breadcrumbFor` (and
  the target's `breadcrumbs`) -> `breadcrumb`. One edge per pair; the stronger kind wins (`all` > `any` > `parent` >
  `next` > `breadcrumb`): 200's `next = 201` beside 201's `preAll = {200}` is one `all` link.
- **Neighbours** (what Around and Expand walk): those fields both ways, `opens`, and who names the quest as `next`
  (worked out once per chain group from `Chains.index`, because `next` has no reverse field and the baked index keeps
  no `nextIn`), and `exclusive`: a rival is shown, **marked on the nodes, never drawn as an edge**
  (`graph.exclusive = { {ids} }`, `node.exclusive` = its index). `Graph.chain` adds the rivals of its quests too,
  since the chain group is built without `exclusive` (241 / 242 of the fixture are in different groups).
- **"Any of"**: one junction per quest whose `preAny` alternatives shown number two or more: every alternative's line
  ends at the junction (a point in the gap before the quest) and one line goes from it into the quest. With one
  alternative shown it is a plain `any` link.
- Left out: quests locked to the other faction and ids not in the data, counted in `graph.left = { side, missing }`.
- **Cap**: 150 nodes, breadth first from the quest asked for (Chain: from the quest asked for, else the chain's next
  step, so a capped chain keeps what you are doing). `graph.capped` = how many quests found were left out; Expand at
  the cap adds nothing and says so.
- **Layout**: longest-path layers left to right, back edges of a loop the build missed are ignored for layering (and
  drawn flagged `back`); a quest with nothing before it sits just before the first quest it leads to (a breadcrumb
  beside its target); a quest linked to nothing shown but a rival sits in its rival's layer. Long edges get a
  placeholder per layer they pass (`dummies`). Order inside a layer: barycentre sweeps down and up (6 each way), the
  order with the fewest crossings is kept. y: each element as near the mean of its neighbours as the order and gaps
  allow (least squares under the order, by pool-adjacent-violators), four passes. Every edge is orthogonal: out of a
  node's right side, in at its left side; the edges into one quest come in at their own height and turn at their own
  x in the gap (top to bottom), so they do not run on top of each other. Integers, deterministic (every sort has a
  full tie-break).
- Output: `{ nodes = { { id, layer, row, x, y, w, h, state, colour, hard, name, level, exclusive, frontier, more,
  root } }, edges = { { from, to, kind, points = { {x, y}, ... }, junction, back, flat } }, junctions = { { key =
  "j:<to>", to, from = {ids}, x, y, edges, index } }, capped, width, height, layers, crossings, crossings0, dummies,
  byId }`. The junction's own edge has `from = "j:<to>"`. Layers and rows count from 1.

### The page (`PageWeb.lua`)

- Bar: Around | Whole chain (toggles), Expand, `-`, `+`, Fit, then the shell's Details. Left of the split: the canvas
  (clips its children), a "world" frame inside it that holds the boxes and links and is moved to pan; right: the quest
  pane (`QuestPane.use`).
- A box per quest: dark background, a 3 px state bar and a thin outline in the state's colour (the quest table's
  `QT.COLOUR` keys from `Rules.colour`), the name in that colour, marks at its right: amber `!` = one of an exclusive
  group, dim `+n` = n more linked to it not shown. The quest asked for has a white outline, the one selected gold.
  Below 55% zoom the names are hidden (the tooltip still names it).
- Links by kind: needs (light grey), one of (gold, meeting at a small gold square), taken while in the log (blue),
  followed by (dim grey), breadcrumb (orange). The footer's tooltip is the key; each node's tooltip names what it comes
  after in words, so nothing is said by colour alone.
- **Line objects** are probed once (`world:CreateLine` returns a table with `SetStartPoint` / `SetEndPoint`); without
  them every piece is a plain texture (exact, since every piece is level or upright) and the footer says "(plain
  lines)".
- Click a box: selects it and opens it in the pane (`QuestPane.click`; a second click on the selected box folds the
  pane). Right-click: Show details, Expand from here (n more), Web around this quest, Whole chain, Its chain's
  checklist (Goals), then the quest table's own items (Mark done, Ignore, Set as goal, Pin giver). A press that moves
  4 px or more is a drag, not a click, also when it starts on a box. The wheel zooms by one step about the middle of
  the view. Zoom steps 40 / 50 / 60 / 70 / 85 / 100 / 120 / 140%; a new web opens at the saved step, or smaller when
  the web is larger than the view, never below 70% (then centred on the quest asked for).
- States follow the character: when `NS.envVersion()` or the Character dropdown moves, every node is judged again;
  another faction's view builds the graph again.
- Rows (`NS.Web.rows()`): a heading (`kind = "head"`, "Web of X: 5 quests, 6 links, 3 steps deep"), the cap note
  (`kind = "cap"`), what was not drawn (`kind = "left"`), one row per quest in layer / row order (`kind = "node"`,
  `id`, `layer`, `row`, `state`, `colour`, `root`, `frontier`, `exclusive`, `selected`, `x`, `y`, `left` = "2. Name !
  +3", `c2` = "after A; after one of B, C", `right` = the state), one per junction (`kind = "junction"`). An empty
  state ("No web shown", button Browse chains) when nothing is shown.
- Saved: `settings.web = { zoom = step, last = quest id, chain = bool }` through `NS.rdNum` / `NS.rdBool` (a damaged
  value reads as the default). After a reload the page opens on the last quest at the saved zoom.
- `/candle web <text>`: a number = that quest; else a named chain (`Chains.find`), else the quest whose name is
  exactly the text, else the first quest of this side whose name contains it. "chain" as the first word = the whole
  chain, unless the whole text is a quest's exact name ("Chain End"). Answers in chat with the summary; without the
  window the first 20 rows go to chat.

## .toc lines (for the planning session)

```
Graph.lua      after Chains.lua (logic; reads Chains, DB, Rules only inside functions)
PageWeb.lua    after PageGoals.lua (needs CandleShell.lua and PaneQuest.lua before it; QuestPane.use is read when it loads)
```
Both are new files: the game must be restarted. Add both to `tests/lua/toc_mock.lua`'s list and to `real_mock.lua`
if it lists files. Until then `web_mock.lua` loads them itself after the `.toc`'s files.

## Tests and check counts

```
luajit tests/lua/graph_test.lua KoboldsCandle     # 135 checks
luajit tests/lua/web_mock.lua KoboldsCandle       # 157 checks
```
`python tools/build.py --test --no-build`: **34 test files, 0 failed, 0 skipped** (with where_test / where_mock of
the objectives session). Unchanged and passing: `goals_mock` 472, `chains_test` 80, `ui_test` (all), `shell_mock`
296, `noauto_test` 377 (it scans 37 files, Graph.lua and PageWeb.lua included), `toc_mock` 131.

`graph_test.lua`: a diamond, the fixture chain 200 (fixed layers, two junctions, each with its lines ending at it and
one line into the quest, edge kinds incl. next folded into preAll, parent), the same input twice gives the same
layout, two crossing strands untangled (0 crossings), a long edge through placeholders, an exclusive group marked
and not drawn (and its rival beside it), a breadcrumb just before its target, an uncut loop (one back edge, no hang),
the other faction and a missing id left out and counted, states and colours from Rules, Around depth 0 / 1 / 2,
Expand from all and from one quest, a quest with no neighbours, a quest not in the data, a fan of 201 (150 kept,
`capped` 51, Expand at the cap adds nothing, the chain view holds the cap and keeps the quest asked for), named chain
keys, Graph.lua loading alone with nothing defined, no game call names in its source; then the **real data**.

`web_mock.lua`: the page registers right after Goals and uses the quest pane; the empty state; `NS.Web.show` on a
quest (5 node rows, selected and open in the pane, boxes drawn) and on a chain (10 rows, 2 junction rows, 2 junction
squares) and by chain key; Around / Whole chain; a node click (by `NS.Web.click` and by the box's own mouse-up)
opens the pane; the right-click menu (no automation in it); the tooltip; Expand 2 -> 5, from one quest, the button
greyed out with its reason when nothing is left; the cap row, the note on the web and in the footer; zoom steps,
saved zoom, the + button greyed out at the largest step, Fit, the wheel; drag of the canvas, a drag starting on a box
does not select it, a press without moving does, no drag and no error without `GetCursorPosition`; a quest done
since shows done; `/candle web 201`, `web chain 201`, `web Chain End`, `web fork join`, an unknown name, `web 788`
(not in the fixture: says so), `web` alone, `/candle help`, `/candle print`; the Goals page's "Show as a web" row
and menu item; a reload keeps the zoom and the last quest; damaged saved values; with Line objects (lines used, no
plain textures) and without; without PaneQuest.lua (the page's own details); without Graph.lua; PageWeb.lua alone;
and on the **real data** `/candle web 788` and a named chain.

## Numbers on the real data (LuaJIT, this machine)

- Every chain of three or more quests a side may take, laid out with `Graph.chain` + `Graph.layout`: **Alliance 319,
  Horde 288, both sides in 0.54 s**, no error, no overlapping boxes, every edge orthogonal, none capped.
- Largest: Alliance "Rites of the Earthmother" (the Camping group, c6) **95 quests, 11 layers, 2154 x 1582 px** at
  100%; Horde "Naxxramas attunement" (c9033) **94 quests in 4 layers, 768 x 2798 px** (the armour quests in one tall
  column: at the smallest zoom, 40%, it is still 1119 px tall, so Fit cannot show all of it). Deepest: Zephras Isle
  story line, 30 layers (A); Saving the Best for Last, 29 (H).
- Crossings: the Camping group goes from 7,311 (order found) to 4,092 after the sweeps; everything else is small.
- `/candle web 788` (Cutting Teeth, the stand-in troll): 17 quests at depth 2, 0.009 s. Onyxia's Lair attunement as a
  web (H): 17 quests.

## Decisions taken where the plan was silent

1. Edge direction: always from the quest done first. `parent` points from the parent to the child (the child is
   taken while the parent is in the log); a breadcrumb points to its target.
2. Exclusive rivals are neighbours (shown and marked) although they are not edges, and the chain view adds them,
   because "taking this locks out X" is what a web is for. Not drawn as a link.
3. A junction only for two or more alternatives shown.
4. Cap: breadth first from the quest asked for; a capped chain starts from its next step.
5. The Expand button expands every node with more beyond by one level; Expand from one quest is in its right-click
   menu.
6. Page order 3.5 (between Goals 3 and Search 4); icon `Spell_Nature_Web`.
7. `/candle web chain X` treats "chain" as a keyword unless "chain X" is itself a quest's exact name.
8. Saved: zoom step, last quest, chain switch. Pan and expansions are this session only.

## Assumptions not confirmed in game

- That `Frame:CreateLine` exists on Forever and its lines take `SetStartPoint("TOPLEFT", frame, x, y)` /
  `SetEndPoint` / `SetThickness` / `SetColorTexture` (probed; plain textures otherwise). `CandleMap.lua` makes the same
  assumption.
- That `SetClipsChildren` clips the boxes and links at the canvas's edge (pcall'd; without it a panned web would draw
  over the window's other parts).
- That `GetCursorPosition` / `GetEffectiveScale` give the cursor in the canvas's units (the same calls as the map and
  the minimap button), and that `OnMouseDown` / `OnMouseUp` reach a Button child of the canvas with mouse enabled.
- That `OnMouseWheel` reaches the canvas with `EnableMouseWheel(true)`.
- That the icon file `Interface\Icons\Spell_Nature_Web` exists (a missing file shows green).
- That `UI.menu` (MenuUtil) shows the divider and the quest table's items as on other pages.
- That 150 Button frames, about 600 line pieces and the repaint on every zoom step stay smooth in the game's Lua.

## Requests

- **Planning**: the two `.toc` lines above, the `toc_mock.lua` list (34 -> 36 files with these two; 37 with
  `Where.lua`), the CHANGELOG bullets and PLAN section 7's entry below. `KoboldsCandle.toc`, `CHANGELOG.md`, `PLAN.md`
  were not touched.
- **objectives (PaneQuest.lua)**: nothing needed; the pane's Web button calls `NS.Web.show(id)` (Around, depth 2),
  which works from any page. If the pane wants the whole chain from its chain row, call
  `NS.Web.show(chainKey, { chain = true })` there.
- Note: `PageGoals.lua` was edited with Python's text mode on Windows, so its line endings are now CRLF (the folder
  already mixes both; nothing is committed, so no diff noise). Say if LF is wanted.

## Sizes and behaviours to check in game (all in `WEB` at the top of `PageWeb.lua` and `Graph.SIZE`)

1. Boxes 150 x 22 px at 100%, 48 px between columns, 10 between boxes: does the name fit (cut with "..." beyond
   about 22 characters at normal rows)? Is the text readable at 85% and 70%? Names hide below 55%.
2. Lines: 2 px at 80% zoom and above, thinner below. Do Line objects draw (footer says "(plain lines)" when not)?
   Are the five link colours told apart on the dark background?
3. The junction square (6 px) and where the lines of "one of" meet: clear enough?
4. The `!` and `+n` marks at a box's right (30 px kept for them).
5. Drag: does a press on a box and a small move still count as a click (4 px)? Does the web stay at least 40 px in
   view when dragged away?
6. The wheel: one step a notch, about the view's middle. Fit on a tall chain (Naxxramas: cannot fit at 40%).
7. Bar row: Around, Whole chain, Expand, -, +, Fit and Details on one row at 920 / 1010 / 1050.
8. The cap note (bottom left, amber) and the hint (bottom right, dim) do not overlap at the smallest window.
9. The rail: Web between Goals and Search, its icon.
10. Clicking a box while the pane is folded opens it (tested off-game through `NS.detailClick`); `NS.Web.show`
    leaves a folded pane folded. Is that what you want when the pane's own Web button is used?

## CHANGELOG bullets (for `## [Unreleased]`)

- Added: the Web page (M7): a quest's neighbourhood (two steps each way) or a whole chain drawn as a web, left to
  right in the order the quests are done, boxes in the colours the lists use, one junction where "one of these" meet,
  exclusive choices marked. Drag, zoom, Fit, Expand one level at a time, at most 150 quests with a note. A click opens
  the quest in the details pane. `/candle web <quest id or name>`, `/candle web chain <quest or chain>`.
- Added: `Graph.lua`, the web's layout (logic, no game call): layers by longest path, barycentre ordering, orthogonal
  links.
- Added: "Show as a web" on a chain on the Goals page (checklist, line menu, footer button).
- Tests: `graph_test.lua` (135 checks; every chain of three or more quests of both factions laid out: 319 Alliance,
  288 Horde, 0.54 s), `web_mock.lua` (157 checks).

## Dated finding for PLAN section 7

- 2026-11-15 (M7, off-game): `Graph.lua` and the Web page built and tested off-game (graph_test 135, web_mock 157
  checks; suite 34 files, 0 failed). On the real data every chain of three or more quests lays out (319 Alliance, 288
  Horde, 0.54 s under LuaJIT, no overlap); the largest is the Camping group (95 quests, Alliance) and the tallest
  Naxxramas attunement (94 quests in 4 layers, 2798 px at 100%). Nothing seen in game; two new files (restart).
