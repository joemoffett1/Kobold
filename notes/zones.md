# M2's pages: Zones table and quest details (zones session, 2026-11-15)

Built by the zones session of the second wave. **Nothing here has been seen in game**; every size and position is a
guess until the owner's screenshots (numbered list at the end). Nothing committed.

## What was built

| File | What |
|---|---|
| `KoboldsCandle/QuestTable.lua` (new) | `NS.QuestTable`: `columns([opts])` and `rows(ids, env [, opts])` exactly as 5b, so Now, Search, Goals and Zones show a quest the same way. Columns Quest (state colour, marks `~ * ?`), Level, Needs, XP (at the viewed level; every bracket in the tooltip), Rewards, Labels, Starts at (giver · hub), State; `opts.zone = true` adds Zone. Also `menu(id, env)` (Mark done, Ignore, Set as goal when `NS.Goals` exists, Pin giver on map), `pin(place)`, `pinWay()`, `giverPlace`, `placeOf`, `setMark`, `markWhy`, `mine`, `env()`, `itemName`, `rewardText`, `paint`, `dim`, `COLOUR`, `LEGEND`, `STATE_SHORT`, `fromModel(modelRow, env, opts)`, `sortKey`. |
| `KoboldsCandle/PaneQuest.lua` (new) | `NS.QuestPane`: `use(def)`, `rows(id, env) -> rows, info` (`info.actions` = the buttons), `show(id)`, `section(fn)`, plus `build / layout / paint / click / back / current / actions` (what `use` wires). Title (with `#id`), labels, state line, level and level needed, XP at your level, XP at every bracket (one row each, yours in gold), Requirements (yes / no / not known / not judged; lines naming a quest are clickable and have the quest menu), breadcrumb warnings, `suggest` lines, Needs first (states, clickable), Opens (states, clickable), Starts at / Ends at (name and title, then zone + coordinates + spots with a real **Pin on map** button; items with drop sources; where *your* game showed the giver / ender when DB has `giverAt` / `enderAt`), Objectives (and the game's own description in a tooltip when DB has `desc`), Rewards (XP, money, items with icons, "Choose one of", reputation; "not known yet"), Chain (n of m), Data (origin of each field, what `~` means), then other sessions' sections. A Back button keeps up to 20 quests opened from links. Buttons over the pane: Back, Mark done / Clear done, Ignore / Stop ignoring, Set as goal / Remove goal (only with `NS.Goals`). |
| `KoboldsCandle/PageZones.lua` (new) | `NS.Zones` (`open`, `current`, and `listRows`, `questRows`, `step`, `counting`, `setShow`, `setMine`, `setHideIgnored`, `setFind`, `filterGiver`, `clearGiver`, `sortBy`, `setView`, `bringSide`, `pick`, `place`, `listW`, `tableMin`, `count`, `countText`, `settings`, `driver`, `pageDef`). Registers `NS.page{ key = "zones", order = 2 }` with the quest pane. Left of the split: the zone list (All zones, continents A-Z, then Dungeons, Raids, Classes, Professions, Seasonal, Other; foldable groups with their own done / total; each zone with done / total and level range; where you stand in gold) or, with `NS.Map` and the Map switch, Candle's map; then the quest table. Bar: Map (only with `NS.Map`), Zones / Map (brings a side that gave way back), Show, My faction, Hide ignored, Find, and the shell's Details. |
| `KoboldsCandle/Model.lua` (changed, every old function and return shape kept) | Added `zoneCountCached(key, env)` (never judges), `levelRangeCached(key, side) -> lo, hi, known` (ranges cached per side, cleared by `resetHubs`), `zoneList(env, { ranges = false })`, `keepRow` (the filters, now with `giver` / `hub`), `sortRows` (now with a `zone` sort), `starterOf`, row fields `starterKeys` and `home`; continent and world maps that the data lists as zones (Eastern Kingdoms m1415, Azeroth m947) go under Other. |
| `tests/lua/fixtures_zones.lua` (new) | The stand-in set-up shared by `zones_mock` and `pane_mock` (widgets, shell, logic on `fixtures_logic.lua`'s data, loaded and not edited; two characters; stand-ins of `NS.Map`, `Pins`, `Goals`, `Counts`, `Collect`, the waypoint calls; `files5b(dir)` = every file present in 5b's order). |
| `tests/lua/zones_mock.lua`, `pane_mock.lua` (new), `model_test.lua` (19 checks added) | below |

`CandleShell.lua`, `CandleUI.lua`, `CandleEntry.lua` needed no change.

## .toc lines and order

After `CandleShell.lua` (and after `CandleMap.lua` / `Pins.lua`, which they only read inside functions), before
`PageNow.lua` (which asks for `NS.QuestPane` at load):

```
QuestTable.lua
PaneQuest.lua
PageZones.lua
```

All three are new files, so the game must be restarted. `PageZones.lua` reads no other module at load (the
pane's fields are written out on the page definition and call `NS.QuestPane` when they run); it calls `NS.page` at
load, as 5b allows.

## Tests

```
luajit tests/lua/zones_mock.lua KoboldsCandle     # zones_mock: 488 checks, 0 failed
luajit tests/lua/pane_mock.lua KoboldsCandle      # pane_mock: 152 checks, 0 failed
luajit tests/lua/model_test.lua KoboldsCandle     # model_test: 161 checks, 0 failed (142 before)
python tools/build.py --test                      # tests: 30 passed, 0 failed, 0 skipped
```

`zones_mock`, in two stand-in clients (no templates; templates with children): every Show filter against the
Model's own filtering, every one of the nine states listed and coloured (red, amber, grey, orange "Hard", dim with
`*` for ignored), My faction on and off (both factions' quests), Hide ignored, Find (name, id, giver, nothing
matching -> empty state with "Show everything"), the sections (hub headings, "Starts here, belongs to <zone>" per
zone, Repeatable, Unlisted from `NS.Collect.unknownIn`), hub and giver filters, sorting (every column; a second
click descends; a third goes back to hub, then level), the menu and marks, another character (other states, marks
refused), the counting pass (at most about 200 quests a step, ends, every line then counted, equal to
`Model.zoneCount`), the collection log on the group headings, folding, the Settings defaults, the table fitting at
920 / 1010 / 1050 (and 1060, 1600) in each Row size with the pane open and folded, in List and Map view, the bar on
one row, the map slot with a stand-in `NS.Map` (made once, callbacks, highlight, counts from a stand-in
`NS.Counts`, a map that fails to be made), every optional module missing, no data. Then the **real data**: every
file present in 5b's order (34 files, including the other sessions' Map, Pins, Counts, Goals, Collect) through
`tests/lua/client.lua`; Durotar (m1411) builds (141 rows, 788 listed and done for the stand-in troll), every one of
the 121 zones opens, the counting pass ends, the real map draws Durotar in the Map view (at least 360 wide), and
`NS.Counts` agrees with `Model.zoneCount`.

`pane_mock`: rows for a quest in each of the nine states, the XP fixture of PLAN 4.2 (brackets 2,450 / ~1,950 /
... / ~250), requirement lines (yes, no, not known, not judged, clickable with a menu, the level line not), steps
and Opens with states, suggestions, places with Pin on map, items, objectives, rewards, chain, data; the buttons;
another character; `QuestPane.section` (including one that errors); on the page: a click opens, a second click on
the same line folds, a right click gives the menu and keeps the pane, links and Back, the Pin button drawn over the
row, `QuestPane.use` on another page, `QuestPane.show` from a page with and without the pane; every optional
module missing; the waypoint fall-back (and a map the game refuses); the real data: the pane for 788 and the
plan's fixtures, a real pin, the real Goals module.

## What still runs in one frame (for PLAN 3.5)

Measured under LuaJIT on the real data (the game's Lua is slower, likely several times):
1. **The first chain question** of a session: the first quest row calls `Labels.of` -> `Chains.of`, which builds
   `Chains.index(side)` over every quest. Durotar's first table with it: 0.04 to 0.14 s; again: 0.02 s.
2. **One zone's rows**: the biggest, Stormwind City (m1453, 282 quests listed), 0.044 s; Durotar 141 rows.
   Cached until the zone, a filter, the sort, the env or the collector's data change.
3. The zone list's names once per side (121 zones, a `mapInfo` each, cached by Game.lua).
4. The showing zone's count (caption and footer) and the pane's quest (`Chains.before` / `after` of one quest).

Spread over frames: every other zone's done / total and level range (an `OnUpdate` driver while the page shows,
at most 200 quests a frame, lines on screen first: 23 steps for all 121 zones). With `NS.Counts` present its
figures are used and only the level ranges are this page's.

## Decisions taken where the plan was silent

1. **Row texts go in `cols`.** 5b gives the column key `quest` and the row field `quest = id`; a kit table would
   show the id in the Quest column. Rows carry `cols` (one text per column of the same opts) and `cell` (by key).
   Pass the same opts to `columns()` and `rows()`.
2. `QuestTable.rows` applies the Zones filters when opts carry them; **My faction defaults to on** there too
   (`myFaction = false` lists both); `filter = false` skips all; `sort = false` keeps the order of `ids`.
3. **Hub headings** in the default order (hub, then level): a dim gold line per hub with its count; a click lists
   only that hub's quests (the same filter `onGiver` uses), with a line that clears it. No headings when sorted by
   a column.
4. **Columns give way** Rewards, then Starts at (the hub headings say it), Labels, Needs, XP, Level, State; the
   quest's name never. At the default 1060 x normal with the pane folded: Quest, Level, Needs, XP, Labels, State.
5. **The zone list (or the map) gives way** to the table when the pane is open and the list side is too narrow
   for both (the table keeps Quest, Level, XP, State); a "Zones" (or "Map") button in the bar brings it back and
   folds the pane. At 1060 x normal the list shows only with the pane folded; at 1600 both fit.
6. **Map view**: the map takes `max(360, min(list side - 8 - table minimum, 1.5 x height))`, the table the rest.
   Without `NS.Map` there is no switch and a saved Map view reads as List. The widget is made once per page.
7. Requirement ticks are **words** (yes / no / not known / not judged), coloured, not icons (no texture escape is
   recorded as drawing on Forever).
8. XP brackets are **one row each**, the viewed character's bracket in gold with "(you)"; the one-line `Xp.line`
   is the rows' tooltip.
9. A **third click** on a column head goes back to the default order.
10. **Unlisted** quests show only under Show Everything or Not done, without a giver filter, and Find applies to
    their names.
11. The Settings page's `myFaction` / `hideIgnored` (M4, read with `NS.rdBool`) are where the two switches start;
    a choice made on the page is saved only while it differs from that default (`zonesMine`, `zonesHideIgnored`).
12. Saved keys under `settings`: `zonesKey`, `zonesView` ("map" or nil), `zonesShow`, `zonesMine`,
    `zonesHideIgnored`, `zonesSort`, `zonesDesc`, `zonesFold` (each made sound on every read; nil = default).
    Find, the giver filter and the pane's quest are not saved.
13. The page starts on `zonesKey`, else where the character stands (`Model.hereZone`), else the first zone listed.
14. Marks and goals are offered only for the character playing; for another the items are greyed with the reason.
15. Reward items the data does not name are named by the client when it can (`C_Item.GetItemNameByID`, then
    `GetItemInfo`), else "item <id>".
16. The long description is shown only as the player's own game showed it (`q.desc` from the collector), in a
    tooltip; nothing from Wowhead.
17. Continent and world maps that the data lists as zones go under Other (a zone whose map is an ancestor of
    another listed zone's map), not under a group named after their parent ("Cosmic", "Azeroth").
18. "All zones" heads the list with the overall done / total (`NS.Counts.total`, else the sum once every zone is
    counted; a quest under two zones counts in both, as `Model.zoneCount` and `NS.Counts` do).

## Assumptions not confirmed in game

- `UiMapPoint.CreateFromCoordinates(map, x, y)` (0 to 1) and `C_Map.CanSetUserWaypointOnMap(map)` exist on Forever
  (probed; only `C_Map.SetUserWaypoint` is recorded in PLAN 2.3). Without them Pin falls back to "no way to pin".
- `C_Item.GetItemNameByID` / `C_Item.GetItemInfo` give reward items' names (probed; an item not loaded yet comes
  back nil and shows "item <id>" until the next paint).
- That judging 200 quests a frame keeps the game smooth on Forever's Lua, and that the first chain index (item 1
  above) does not stall noticeably.
- The colours chosen (hex in `QuestTable.COLOUR`): red ff3b3b, amber ffb84d, grey 8a8a8a, green 40c040, yellow
  ffff00, orange ff8040, gold ffd100, dim 707070; hub headings c8b27a.
- Every width (the kit's text-width estimate decides button and dropdown widths).
- That an `OnUpdate` script runs every frame on a shown frame of ours parented to nothing.

## Requests for other sessions (I worked around each)

- **Planning session**: (1) the three `.toc` lines above; (2) PLAN 5b's quest table contract could say "texts in
  `row.cols`, the same opts for `columns()` and `rows()`" (decision 1) and that `rows()` filters with My faction on
  unless told; (3) the CHANGELOG bullets below; (4) the section 7 entry below.
- **data2**: (1) reward items are not in `DataItems.lua` (only items a quest asks for), so Rewards say
  "item 11845" in the stand-in; shipping their names (id and name only) would name them without the client;
  (2) `DataZones.lua` lists Azeroth (m947, 0 quests, 1 starts-here) and Eastern Kingdoms (m1415, 10 quests) as
  zones: is that meant? The page files them under Other.
- **goals** (`Chains.lua`): the first chain question builds `Chains.index(side)` over every quest in one frame
  (measured above). A `Chains.warm(side, budget)` that builds the index a slice at a time would let this page and
  Now warm it over frames before the first table.
- **mapwidget**: your three requests are done: the `shown` error is gone (the zone list and quest table now sit
  in host frames that are shown and hidden; a kit table keeps a field named `shown`, which the stand-in's `Hide`
  overwrote); `QuestTable.pin` passes on the reason `Pins.add` gives (no second notice); the widget is made once
  per page. The page calls `map:Show(zoneKey)` when the zone changes from the list or `NS.Zones.open`, not when it
  came from your `onZone`, and `map:Highlight(giver | hub | nil)` with the filter.
- **now**: your four requests are done (Settings defaults; `NS.Counts` for zone lines, continent headings and All
  zones, "..." while counting; `QuestTable.rows` takes ids from any zone and sets `quest`; `QuestPane.use` keeps
  every field and sets `onClick` only when the def has none).
- **collect**, **data2** (`giverAt`, `enderAt`, `desc`, `DB.hubName` through `Model.hubs`): used as described.

## For PLAN section 7 (dated)

- 2026-11-15 (zones session): M2's pages built: `QuestTable.lua`, `PaneQuest.lua`, `PageZones.lua`, additions to
  `Model.lua`. Off-game tests only: zones_mock 488, pane_mock 152, model_test 161 checks; the suite 30 files,
  0 failed. **Not seen in game.** On the real data with every module loaded: Durotar 141 rows in 0.04 to 0.14 s
  under LuaJIT including the first chain index (0.02 s cached); the biggest zone (Stormwind City, 282 quests)
  0.044 s; the counting pass 23 frames of at most 200 quests; the pane for 788 in 1 ms.
- 2026-11-15: reward items have no names in the shipped data; the page asks the client for them.
- 2026-11-15: the data lists two continent / world maps as zones (m1415 Eastern Kingdoms with 10 quests, m947
  Azeroth with none); the page files them under Other.

## Sizes and positions only a look in game can settle

1. The zone list: columns Zone (100, flexible), Done (44), Levels (36), stated for compact rows: 228 / 276 / 294 px
   wide by Row size; 8 px between it and the table. Do zone names fit, and is "done / total" readable?
2. The quest table's columns, compact widths: Quest 120 (flexible x2), Level 30, Needs 34, XP 46, Rewards 90
   (flexible), Labels 84, Starts at 100, State 62. Which give way at 1060: Rewards and Starts at.
3. The table's least width (Quest, Level, XP, State): 308 / 370 / 392 px; under it the zone list or map gives way.
4. The Map view: map 420 / 448 / 466 px at the smallest windows (498 at 1060 x normal), the table 308 / 370 / 392 beside it.
5. The bar on one row: Map, Zones (only when the side gave way), Show (caption + box), My faction, Hide ignored,
   Find (130 px), Details at the right: does it fit at 920 compact without wrapping?
6. The caption row (zone name, done / total, levels) and the hub headings: band and colour (c8b27a) legible?
7. The pane's button bar (26 px row, buttons as wide as their text + 24), the table 4 px below it.
8. The pane's columns: text flexible from 120, the right column 84 (yes / no, XP figures, Pin on map).
9. The Pin on map button: 84 wide, the control height of the Row size (18 / 22), 2 px from the line's right end:
   does it cover the coordinates on a 300 px pane?
10. "..." while a zone is counting, and the gold of the zone you stand in.
11. Long requirement and step lines are cut; is the tooltip with the whole text enough?
12. The "All zones" line and the group headings' gold figures in the Done column.

## For CHANGELOG.md

- Added: the Zones page: every zone, dungeon and category with its done / total and level range, grouped by
  continent, and a table of the zone's quests (level, level needed, XP at your level, rewards, labels, where they
  start, state) with Show, My faction, Hide ignored and Find; quests by hub, "starts here" and repeatable sections;
  the map in place of the list when the map is there.
- Added: the quest details pane: what a quest needs (each requirement ticked or crossed, the quests before it, all
  clickable), XP at every level, what it opens, where it starts and ends with Pin on map, objectives, rewards,
  chain step and where every value came from; Mark done, Ignore and Set as goal.
- Added: one look for a quest in every list (`NS.QuestTable`), with a right-click menu to mark, ignore, set as a
  goal or pin its giver.

## Follow-up (2026-11-15, after the wave-2 merge, asked by the planning session)

- 2026-11-15: `Model.questDetail` marks the chain row `~` from `Chains.of`'s `estimate` (was `named`), so a name backed by Wowhead's series loses its `~`; a click on the pane's chain row calls `NS.GoalsPage.showChain(row.chain)` when that function exists (left click only; the row stays plain without it). The chain line and the breadcrumb warning stay in this pane; the goals session drops its duplicates. Checks: model_test 164 (+3), pane_mock 156 (+4), zones_mock 488.
