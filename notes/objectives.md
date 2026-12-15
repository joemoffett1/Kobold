# M8 without pictures: where objectives are (objectives session, third wave, 2026-11-15)

Built by the objectives session of PLAN 5c. **Nothing here has been seen in game**; every size is a guess until the
owner's screenshots (list at the end). Nothing committed. Model pictures (U3) are not built.

Files: `KoboldsCandle/Where.lua` (new), `KoboldsCandle/Model.lua`, `KoboldsCandle/PaneQuest.lua`,
`KoboldsCandle/Pins.lua`, `KoboldsCandle/CandleMap.lua` (all changed, every old function and shape kept),
`tests/lua/where_test.lua`, `tests/lua/where_mock.lua` (new), `tests/lua/fixtures_zones.lua` (`Where.lua` added to
`ORDER_5B` after `Model.lua`, so `zones_mock`, `pane_mock` and `where_mock` load it on the real data), this file.
`DB.lua` needed no change. Not touched: the `.toc`, `PLAN.md`, `CLAUDE.md`, `CHANGELOG.md`, `toc_mock`, `real_mock`,
`client.lua`, `widgets.lua`, the kit, the shell, any `Data*.lua`, any script.

## What was built

| File | What |
|---|---|
| `Where.lua` (new, logic: no game call) | `NS.Where`: `targets(q, side)`, `spots(kind, id [, map])`, `thin(spots, max)` exactly as 5c, plus `pinEntry(source, map, quest [, text])` (the table `Pins.add` takes), `summary(side)` (the coverage report), `homeMap(q)`, `MAX = 25`. |
| `Model.lua` | `Model.questDetail(id, env [, opts])`: under each objective its targets as rows `tsource` / `tplace` / `tnone` / `tmore`, and under "You will need" the needed / given items (`tsub` heading when there are several). `opts.unfold[key]` shows everything. Also `Model.whereCount`, `HOW_TEXT`, `levelText`, `WHERE_SOURCES` (3), `WHERE_PLACES` (2), `WHERE_ALL` (30). Objective rows carry `index` and `mark`. |
| `PaneQuest.lua` | The Objectives section shows those rows with **Pin on map** / **Unpin** buttons, "(you are here)", tooltips, a gold "+ N more sources, M more zones (click to show)" line; `QP.pinSpots(spec)`, `QP.pinOf(spec)`, `QP.unfold`, `QP.toggleFold(key)`, `QP.whereRow`. **Web** on the chain row, or on a "Connections" line ("2 quests before it, 1 after it"), only when `type(NS.Web) == "table"` and `NS.Web.show` is a function; it calls `NS.Web.show(id)` inside `pcall`. |
| `Pins.lua` | `Pins.add{ ..., spots = { {x, y}, ... } }`: ONE entry, at most `Pins.SPOTS` (25) spots, counted once against the 100. `x, y` may be left out (they become the first spot). Saved as `spots` on the pin; read back through the typed readers (a bad spot is dropped; no sound spot and no x, y = the pin is dropped). `Pins.spotsOf(p)`, `Pins.count(p)`, `Pins.cleanSpots`. `onMap` places every spot through the zone's rect on a parent map. The world-map overlay draws one frame per spot (`world.shown` = frames, `world.entries` = entries). Tooltip "Durotar: 25 spots (one pin)"; `rows()` and `/candle pins` print "Durotar, 25 spots" on the entry's one line. |
| `CandleMap.lua` | `paintPins` draws every spot of an entry (`Map.spotsOf`), each with the entry's letter; `:Rows()` pin rows carry `spots` and `points`, right text "objective, 25 spots". |

Rules kept: spots are shown, never ordered: no arrow, no route between spots, no "go here next". "Nearest first" is
only which zone is listed first: the zone the character stands in (`env.map`, up its parents to a zone of the
data), then the quest's own zone, then the zone with most spots.

### Shapes (for PLAN 5c; additions to the contract, nothing in it changed)

- Target: `{ objective = i | nil, role = "objective" | "need" | "given", kind, id, name, n, text, credit = true |
  nil, sources }`. A kill-credit objective (`kind = "credit"` in the data, 12 objectives) is an NPC target whose one
  source has `how = "credit"` (shown "Counts for it: <NPC>"); 5c's list of `how` gains "credit".
- Source: 5c's fields plus `levelMax`, `rank`, `side` (the NPC's), `spots` (total), `unmapped` (spots in an area
  with no map), `home` (has a place on the quest's own map), `known` (the record is in the data).
- Order: sources home zone first, then those with a spot, then most spots, then kill / use / credit, drop, object,
  vendor, then id; places home first, then most spots, then map id. The Model puts the zone you stand in first.
- `thin`: farthest-point sampling: the spot nearest the middle of them all first, then each time the one farthest
  from those kept (spots on another map count as infinitely far), ties to the earlier spot; returns the input's own
  tables in the input's order. Same input, same result.
- Pin entry kind: `objective` for kill / use / credit / drop / object, `source` for a vendor (5c). Key `n:<id>` /
  `o:<id>`. Adding the same source, zone and quest again returns the entry it has; a second click on the button
  removes it.

## Numbers (real shipped data, `where_test.lua`; both factions give the same figures)

- 5,535 quests, 5,636 objectives: item 4,110, NPC 1,132, object 93, kill credit 12; reputation 143, area 143,
  spell 3 have no target (289).
- **Of the 5,347 objectives with a target, 4,065 (76%) have at least one known spot; 1,282 (24%) have none.**
- Item objectives 4,110: a source is recorded for 3,023 (74%), a spot for 2,850 (69%).
- Items needed or given (`needItems`, `sourceItem`): 1,428 listed, 348 with a source (a given item with none shows
  no line: the giver hands it over).
- 40,328 sources listed in all; 6,230 distinct: 221 are not in the shipped data (e.g. object 177785 for quest 28's
  Shrine Bauble: shown "Found in object 177785 / place not known"), 436 are in it with no spot, 24 have spots only
  in an area with no map (shown "N spots in an area with no map").
- Sources per target (Horde): none 2,167, 1 to 3: 3,388, 4 to 10: 519, 11 or more: 701; the most is 757 (quest
  94213, the Lesser Mana Potion writ). Hence the folding: 3 sources and 2 zones each, 30 unfolded.
- **Largest spot count on one map before thinning: 806** (NPC 253272 Magram Necromancer on map 2652, Shen'dralas:
  worth a look, Magram are a Desolace name; QuestieDB's area-to-map conversion may have put them there).
- Speed under LuaJIT: every quest's targets for both factions 0.53 s; thinning 806 spots to 25 about 1 ms.

## .toc line (for the planning session)

```
Where.lua
```
After `Model.lua` (5c). Logic only: it reads nothing at load. A new file: **the game must be restarted**. Add it to
`tests/lua/toc_mock.lua`'s and `real_mock.lua`'s lists too (theirs, not mine). Everything that calls it guards with
`type(NS.Where) == "table"`, so the addon loads and the pane works (no target rows) without it.

## Tests

```
luajit tests/lua/where_test.lua KoboldsCandle    # where_test: 40 checks, 0 failed (prints the numbers above)
luajit tests/lua/where_mock.lua KoboldsCandle    # where_mock: 71 checks, 0 failed
python tools/build.py --test --no-build          # tests: 33 passed, 0 failed, 0 skipped
```
Unchanged and passing: pane_mock 156, model_test 164, map_mock 284, zones_mock 488, db_test 218 (zones_mock and
pane_mock now load `Where.lua` on the real data through `ORDER_5B`).

`where_test`: on made-up records (ids and names invented): every source kind, levels, places and zone keys, a map
with no zone, unmapped spots, home first, kill credit, an unknown NPC, needItems / sourceItem, `spots`, `pinEntry`
(kind objective / source, none without spots), `thin` (25 of a 900-point grid, stable, own tables, spread from x 6 or
less to 81 or more, edge sizes, a far spot kept). On the real data, both factions: every quest's targets build, the
report, the largest set read back and thinned to 25 (own spots, stable), 400 real places through `thin` and
`pinEntry` (never over 25 or the count, nothing invented, stable).

`where_mock` (real data, the shared stand-in client, every file in 5b's order plus `Where.lua`): the pane for 788
(kill: "Durotar: 64 known spots", "(you are here)", Pin on map, no source line, `~` by origin, the 25-spot tooltip);
a collect quest found in the data with a drop and a vendor ("Drops from ... (level ...)", "Sold by", the Model's
rows the same, `/candle quest` prints them); an object quest; a quest with no data ("Not recorded"); an item with no
source ("Where to get it: not recorded"); folding to 3 with the "more" line, unfold, fold back; standing in another
zone puts its source and zone first. Pins: Pin on map adds ONE entry of kind objective with 25 of the NPC's own spots
(x, y = the first), the button then says Unpin, adding again gives the same entry; Candle's map lists one pin with 25
spots and draws 25 markers; on Kalimdor the entry is placed through the rect; the world-map overlay draws 25 frames
for 1 entry; `/candle pins` prints one line "Durotar, 25 spots"; a vendor's entry is of kind source. A saved old
single-spot pin, an entry with junk spots and one with no sound spot, then a reload: the entry comes back with the same
25 spots in order, the old pin is one spot, junk is repaired or dropped; the single x, y form still adds once and
dedups; an entry with no sound spot is refused; Candle's map draws every spot of every pin; removing the entry removes
its 25 markers, its row and its world-map frames; 100 entries (one of 25 spots) fill the cap and the 101st is
refused. Web: none without `NS.Web`, on the chain row with it (calls `NS.Web.show(id)`), a Connections line when a
quest has neighbours but no chain (made by hiding the chain: on the real data `Chains.of` names a chain for every
group of two or more, so that line does not occur today), none for a quest with no neighbours, none for an `NS.Web`
without `show`. The pane paints with a real Pin on map button over a place line; without `NS.Where` the pane and
`Model.questDetail` work as before; `Where.lua` names no game call.

## Assumptions not confirmed

- **The spots are QuestieDB's original-game positions for most NPCs**; NPC and object records carry no origin of
  their own, so the `~` on a target follows the quest's own `src.objectives` (needed / given items: `src.needItems`
  / `src.sourceItem`). A spot from a `base` or `trace` layer under a `classic` objective list is shown `~` too.
- That an item's `drops`, `vendors` and `objects` are where Forever gives it. New Forever content is still being
  filled in (24% of objectives have no spot; the pane says "place not known" or "not recorded", it never guesses).
- That a kill credit's NPC is the one to look for (`how = "credit"`, worded "Counts for it:", not "Kill").
- Which zone is "nearest": the zone the character stands in, not a distance (`env.map`; no position is used).
- Fold sizes (3 sources, 2 zones, 30 unfolded) and that the fold is kept for the session only (not saved).
- A several-spot entry's markers are drawn at 0.75 of a pin's size (`Map.MULTI_SIZE`, `Pins.MULTI_SIZE`: 15 px on
  Candle's map from 300 px of canvas, 12 below; on the game's map 0.75 x 2.6% of the canvas width, at least 12), each
  with the entry's letter.
- Worst case on the game's world map: 100 entries x 25 spots = 2,500 frames of ours on the canvas (only those on the
  map shown are placed). Whether that many frames there is smooth, or taints anything, is U9 and not known.

## Requests

- **Planning session**: (1) the `.toc` line above and the same in `toc_mock.lua` / `real_mock.lua`; (2) 5c's Where
  contract could add the fields under "Shapes" (`how = "credit"`, `role`, `levelMax`, `rank`, `side`, `spots`,
  `unmapped`, `home`, `known`, `pinEntry`, `summary`) and `Model.questDetail(id, env [, opts])` with its four new row
  kinds; (3) the CHANGELOG bullets and the section 7 entry below; (4) **5c's "Web on a quest with no chain but
  something before or after it" cannot happen on today's data** (every connected quest has a chain of 2 or more):
  the line is built and tested with a hidden chain, nothing more needed unless chains change.
- **Data (`tools/make_data.py`, nobody's this wave)**: (1) ship the area-trigger coordinates of the 143 area
  objectives (`triggerEnd`, noted as not shipped in `notes/data.md`): they would become places like the rest;
  (2) ship the 221 NPCs / objects an objective item names but the data lacks (e.g. object 177785), at least their
  names and spawns; (3) an origin per NPC / object spawn list, so `~` can follow the spot and not the quest;
  (4) look at NPC 253272 Magram Necromancer's 806 spawns on map 2652 (Shen'dralas).
- **Web session**: nothing; the pane only calls `NS.Web.show(id)` when it exists.

## What to check in game (sizes and looks, all guesses)

1. The Objectives section in a 300 px pane: are "Durotar: 64 known spots ~ (you are here)" lines readable beside
   the 84 px Pin on map button (they are cut with the whole text in the tooltip)?
2. Two-level indents ("  Drops from ...", "    Zone: n known spots") and the gold "+ N more sources" line.
3. **25 spots of one entry on Candle's map**: 15 px flames with a letter each: legible, or a blur over a camp of
   mobs? Would a plain dot per spot (and the letter once) read better?
4. **The same on the game's world map** (with "Also on the game's world map" on): 25 frames, at 0.75 of a pin; do
   they sit on the mobs, and does anything say "action blocked" (U9)?
5. A Kalimdor / Eastern Kingdoms view of a zone entry: 25 spots placed through the zone's rect.
6. Unpin from the pane, Remove pin from the map's right click, `/candle pins` with an entry: one line, "25 spots".
7. Two entries in one zone (an objective and a vendor): orange and blue legible apart?

## Left for the pictures (U3)

Not built: a model picture of the giver in the pane and of a mob objective on hover (`PlayerModel:SetCreature`).
The `tsource` rows already carry `npc` / `object` ids, and the `tplace` rows their source, so a picture can hang off
them once the survey says a model draws an NPC the character has never met.

## For PLAN section 7 (dated)

- 2026-11-15 (objectives session): M8 without pictures built: `Where.lua` (new), the pane's Objectives section with
  each objective's targets (drop sources with the mob's level, vendors, objects; zone, known spots, Pin on map),
  objective pins as one entry of up to 25 spots on both maps, Web in the pane when `NS.Web` exists. Off-game tests
  only: where_test 40, where_mock 71; the suite 33 files, 0 failed. **Not seen in game.** On the real data, 4,065 of
  5,347 objectives with a target (76%) have a known spot, 1,282 (24%) none; item objectives 4,110, 3,023 with a
  source; the largest set is 806 spots on one map, thinned to 25.

## For CHANGELOG.md

- Added: where a quest's objectives are: under each objective, the NPC or object itself, or for an item the mobs it
  drops from (with their level), its vendors and the objects it is found in; each with its zones and the number of
  known spots, the zone you stand in first, folded when there are many. Shows "place not known" or "not recorded"
  when the data has nothing.
- Added: Pin on map for an objective: one pin with up to 25 of its spots, spread over the area, on Candle's map and
  the game's world map; Unpin or Remove pin takes all of them away. `/candle pins` lists it as one line.
- Added: a Web button in the quest details (on the chain line) when the Web view is installed.
