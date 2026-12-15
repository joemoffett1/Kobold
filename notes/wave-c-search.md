# Wave C, SEARCH: hand-back (2026-11-21; off-game tests only, NOT seen in game)

## What was built

The Search view, `KoboldsCandle/SearchView.lua` (design and behaviour: `notes/searchview.md`). Typing in the top
bar shows four groups, **Quests, People, Items, Zones**, each with its count, 8 rows and "Show all N" unfolding in
place. A quest opens the quest box (`Win.openQuest`); a person opens the Zone view on their zone centred on them
(`Win.openZone(zoneKey, { x, y, map })`) and unfolds the quests they give and take; an item unfolds the quests that
need, reward or start it and where it is got in the quest box's words, and shows the game's item tooltip on hover;
a zone (dungeons and raids too, with their kind, level range and done / total) opens the Zone view. Nothing found
says what was searched and suggests fewer letters; one or two letters give a hint and no search. The index is built
in slices (`Now.index` with a budget of 400, then this file's own names and rewards), "Building the index ... N%"
while it builds, and the search runs again when it is ready; searches are debounced 0.15 s through `NS.after`.
`/candle find <text>` prints the grouped results in chat (works with or without the shell); `/candle find status`
says whether the view is registered, the index's state and sizes, the last search and its time.

Pieces `Now.search` lacked, added in my file as a separate logic section (Now.lua untouched): quest matching with an
order (`Model.findQuests` keeps only exact names when one is exact), rewards (Now's index has none), folded
matching (accents, `Names.fold`), the match order (exact, starts, word start, inside, words apart), zones by the
client's names.

**Changed after the planning session's two messages:** registration now goes to `NS.Window.registerView(spec)`,
else a callable `NS.Window.view` (function or table with `__call`), at load and once more from `NS.onStart`
(I had first written `NS.Window.view(spec)` for a function only); `/candle find <text>` with the shell sets the top
bar's text, `state:setView("search")` and `Win.toggle(true)`. LANG's `NS.Names` contract is followed
(`questTagged`, `folded` per id for the index, items with `noLoad`, `matchFolded` ranks, `fold` for sorting,
`onChange` once with a coalesced repaint); the tests stand both in.

## Files

- Added: `KoboldsCandle/SearchView.lua`, `tests/lua/search_mock.lua`, `notes/searchview.md`, `notes/wave-c-search.md`.
- `KoboldsCandle/KoboldsCandle.toc`: `SearchView.lua` added as the last line (after `Dungeon.lua`); the header's
  list gained "19. SearchView.lua ..." and "# 40 files." (was 39). **A new .toc file: the game must be restarted.**
- `tests/lua/toc_mock.lua`: `#files == 39` -> `40`; one line added: SearchView.lua after Window.lua and Now.lua.
- `tests/lua/picture_scenes.lua`: five scenes inserted right after `candle-picker`: `search-groups` ("gnomeregan":
  all four groups on one screen), `search-many` ("scarlet": groups of more than 8 with Show all), `search-group-open`
  (People unfolded by Show all), `search-person` (Thrall unfolded with his 29 quests), `search-nothing`.
  All five reports clean (0 unresolved, 0 calls missing, 0 text over its box, 0 outside).
- Nothing else touched.

## Tests

`KOBOLD_DB=... python tools/build.py --test`: **46 passed, 0 failed** (45 before + `search_mock.lua`, 120 checks).
`toc_mock` 346 checks, `noauto_test` 42 files 132 checks, `test_picture` 612 checks, all 0 failed.

## Lines for PLAN.md section 7

### The Search view (wave C, SEARCH, 2026-11-21; off-game tests only, NOT seen in game; new .toc file: restart)
- `SearchView.lua` (`notes/searchview.md`), registered through SHELL's `NS.Window.registerView{ key = "search",
  order = 90, search = true }`: the top bar's text shows Quests, People, Items, Zones, each with its count, 8 rows and "Show all
  N". Quest -> quest box; person -> Zone view on their zone centred on them, their quests unfolded under the row;
  item -> the quests that need / reward / start it and where it is got ("Drops from X (level 3), ~80% · Tirisfal
  Glades"), the game's item tooltip on hover; zone (kind, level range, done / total) -> Zone view. Nothing found and
  too few letters say so. Matching: folded (accents, `Names.fold` when LANG is merged), exact > starts > word
  start > inside > words apart; quests by this file's own walk (client's and data's names), people and items
  through `Now.search` (English data names), rewards indexed here. The index is built a slice a frame (400 quests,
  about 28 slices); a search takes about 17 ms in the tests' LuaJIT. `/candle find <text>`, `/candle find status`.
- Assumed: `Win.openZone`'s `at` is `{ x, y, map }` in the data's 0..100 units; the game's Lua builds the index and
  searches fast enough (status says the time).

## Lines for CHANGELOG.md (under [Unreleased], Added)

- The Search view: typing in the window's search box lists matching quests, people, items and zones in four groups
  (8 each, "Show all"); people open their zone on the map with their quests listed, items list the quests that need
  or reward them and where they are got, zones open the map (the quick way to a dungeon). `/candle find <text>`
  prints the same in chat; `/candle find status`.

## Assumptions not recorded in PLAN.md

1. `NS.Window.openZone(zoneKey, at)` takes `at = { x, y, map }` with x, y in 0..100 (the data's spot units). If SHELL
   uses 0..1, change the `at = ...` line in `SV.lines` (person rows).
2. `paint(frame, scopes, env)` is called by the shell whenever `state.find` changes (the view reads it there; the
   debounce absorbs repeated paints).
3. A view's `onShow` is called when it shows (the index build starts there); without it the first search starts it.
4. `GameTooltip:SetItemByID` draws the game's item tooltip on Forever (QuestSheet's probe has the same doubt).
5. The index's speed in the game's Lua (28 frames of 400 quests; LuaJIT took 0.15 s for all) and a search's
   (~17 ms in LuaJIT; Now.search scans names twice): `/candle find status` reports the time.
6. The data's item records have no quality: items are drawn white; the quality colour is used when one appears.

## What the owner should try in game (after a restart, with SHELL merged)

1. Type `scarlet` in the window's search box. Expect the Search view: Quests, People, Items, Zones with counts;
   the status line "Search "scarlet" · N matches · N ms".
2. Click "Show all" under People: every match listed in place; scroll with the wheel.
3. Click a person with a place (e.g. type `thrall`, click Thrall): the Zone view on Orgrimmar centred on him, and
   his quests listed under his row; click one of them: its quest box.
4. Type `armband`, click "Scarlet Armband": the quest that needs it and "Drops from ..." lines; hover the item: the
   game's own item tooltip.
5. Type `gnomer` and click the zone Gnomeregan (or `deadmines`, `monastery`): the Zone view on that dungeon.
6. Type two letters: the hint; type `zqxjvw`: "Nothing found".
7. `/candle find scarlet` and `/candle find status`; tell the time taken it reports, and whether the first search
   after a `/reload` showed "Building the index" (and for how long).

## Needed from files I do not own

- **SHELL** (`Window.lua`): `NS.Window.registerView(spec)` (or a callable `view`), `state:setView`, calling `build`, `layout(frame, w, h)`, `paint(frame, scopes, env)` on a
  `find` change, `onShow` / `onHide`; `NS.Window.openQuest(id)`; `NS.Window.openZone(zoneKey, at)` honouring the
  centring (`at` as in assumption 1). Until then the view is not shown; `/candle find` works.
- **Now.lua** (optional, not needed): `Now.search(text, env, { noQuests = true })` skipping the quest part would halve
  the cost of a search (the view matches quests itself).
- **LANG**: `NS.Names.npc / item` let people and items rank on the client's names, but they are found through
  `DB.find`'s English names only; a client-language index of people and items would need LANG's names for every id.
