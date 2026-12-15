# Work plan after the decisions of 2026-11-17

> **2026-11-19: the current plan is `notes/overlay-plan.md`** (Candle on the game's own map window, in stages 0
> to 4). What follows is the plan of 2026-11-17; its UI items (U1 to U4) are done or replaced, its data items
> still stand.

What is decided, what each piece of work is, what it waits for, and which pieces can be built at the same time.
The owner wants the builds done by **Opus agents** once this plan is agreed (2026-11-17). Each item below is
written so a fresh agent can take it: it names what to read, which files it owns, and what "done" means.

Rules for every agent: read `CLAUDE.md` and the sections of `PLAN.md` named in the item first; touch only the
files the item owns; never edit `PLAN.md`, `CHANGELOG.md`, `CLAUDE.md` or the `.toc` (hand the lines back; the
planning session merges); never edit `Data*.lua` by hand; no commit, no push, no copy to the game folder, no
network fetch; run `python tools/build.py --test` (or `--no-build` when told) and report the result with numbers;
write a handoff note in `notes/`; state every assumption that is not recorded in `PLAN.md`.

## Decided (not to be re-asked)

- UI: one window, views Map / Table / Both; the quest box follows the game's own quest page; More details on the
  same page; no "where this came from"; list beside the map as in `notes/ui-mockups-v2.html`; both frames (Game
  style, Flat) in the next test (`notes/ui-proposal-v2.md`).
- Kobold DB: all twelve questions as recommended (`notes/kobold-db-proposal.md`).
- Quests to consider: exceptions only, no default count (`notes/quests-to-consider.md`, "Decided by the owner").
- Labels: objective type, "Ends in <zone>", "Returns" are in. Drop chances are in (original game's, `~`).
- "I want X XP" (M10): parked. Do not raise it.

## The items

| # | Item | Waits for | Size |
|---|---|---|---|
| U1 | In-game look test 2 (map, list, game-style quest box, both frames) | in progress | medium |
| U2 | The real window: top bar, tabs, search box, the map with zoom, drag, hub circles and linked selection | U1 seen in game (which frame, which game parts draw) | large |
| U3 | Table view: the query bar, column picker, sorting, quest box beside it | Q1, U2 | large |
| U4 | Quest box and More details moved from the test into the window; Now, Goals, Chains, Search results, Settings re-dressed; the old kit and old window removed | U2 | large |
| U5 | Both view (map over table) | U3, U4 | medium |
| Q1 | Query logic: filter, sort and columns over every quest, pure logic, no window | nothing | medium |
| C1 | Quests to consider: the derivation (exception rule, nearest spawn cluster), the hand-written file, the logic that filters rows for a character | nothing | medium |
| C2 | Quests to consider shown on the zone panel, the quest box and the table | C1, U4 | small |
| D1 | Kobold DB step 1: the new repo, the SQLite build, Candle's data build moved in unchanged, `KoboldDB` + `KoboldDB_Quests`, Candle reading through it with every test passing | nothing | large |
| D2 | Kobold DB step 2: the client's tables in (all items, quest XP / money / level tables, flight points and routes, areas and places, factions, currencies, skills) | D1 | large |
| D3 | Kobold DB step 3: one row per quest, the indexes, quest lists out of the zone record, `consider` reading the tables | D1, C1 | medium |
| D4 | One collector and one saved store in `KoboldDB`, the Corrections list, the copy of old readings | D1; its page needs U2 | large |
| D5 | Recipes built from the client's tables + Wowhead + the game, compared row by row with Shiny's 2,084; report to the owner | D2 | medium |
| D6 | Kobold's Shiny reads from `KoboldDB`; its 484 compared routes must agree | D5, the owner's look at the report | large |
| G1 | Game probes: what the game answers by id for items, spells, factions, currencies and NPC names (added to `/candle survey`) | nothing; then the owner runs it | small |
| G2 | Wider quest sweep: the about 1,080 quest ids the client knows and we do not ship; objective counts from the sweeps laid over the data | game side: nothing; data side: D1 | small |
| G3 | Item sweep: every item id checked against the client's table (name, quality, levels, stack, vendor value) | G1's answer, D2 | medium |
| X1 | XP bases from the client's `QuestXP` table (removes "a reduced amount can be one rounding step off") | D2 | small |

Not in this plan: M9 travel text (the flight network arrives with D2; build it after), pictures of NPCs, M10,
M11 release.

## Waiting on the owner (nothing can be built until answered)

- The look test 2 screenshots (which frame; whether the game's parchment, fonts and reward buttons drew).
- Whether "Reach a standing" stays as a label.
- Still open from UI round one: which view the window opens on, the table's filters, the window size, dropping
  the old window.
- Wowhead's human check for the 179 single quest pages; the 700 quests only Wowhead lists; battleground zone
  kinds; the Camping chain's name.
- Kobold's Shiny has no licence file yet; `KoboldDB` is GPLv3.

## Waves

**Wave 1: can start now, four agents at once, no shared files.**

| Agent | Item | Owns | Reads | Done when |
|---|---|---|---|---|
| A | D1 | new folder `../kobold-db/` (everything in it); in Candle: `tools/*` data scripts, `KoboldsCandle/DB.lua`, the `Data*.lua` files, their tests | `notes/kobold-db-proposal.md`, PLAN 3.1 to 3.5, `notes/data.md`, `data2.md`, `data3.md` | `kobold-db` builds `out/kobold.sqlite` and the two addon folders from the same sources; Candle's `DB.lua` returns exactly what it returns today (round-trip test against today's `tools/out/shipped.json`); all Candle test files pass; a note says how the game finds the data addon (dependency line) and what the owner must check in game |
| B | Q1 | new `KoboldsCandle/Query.lua`, `tests/lua/query_test.lua`, `query_mock.lua` | `notes/ui-proposal.md` (Table view), `notes/ui-mockups-v2.html`, PLAN 3.2, 3.4, 4.1 to 4.6, `Model.lua`, `Labels.lua`, `Counts.lua` | `Query.run(filters, sort, env)` gives row ids in order for every filter the proposal lists (zone, level range, needs level, XP at least, state, labels, side, giver, reward item / money / reputation by faction, chain, not yet seen in Forever, text), spread over frames like `Counts`; a column list with keys, titles and cell text; tests on made-up quests and counts on the real data |
| C | C1 | new `tools/consider.py`, `tools/consider_notes.py`, `KoboldsCandle/Consider.lua`, `tests/py/test_consider.py`, `tests/lua/consider_test.lua` | `notes/quests-to-consider.md` (the "Decided by the owner" section wins), `tools/research/consider_numbers.py`, PLAN 3.4, `Model.lua` (hubs) | rows for every zone by the exception rule, using each objective's nearest cluster of spawn points (the Barrens must no longer chain 13 Crossroads quests into one area); the hand-written add / drop file with the build failing on an unknown id; `Consider.rows(zoneKey, env)` and `Consider.forQuest(id, env)`; counts per zone in the report; NOT wired into `tools/build.py` or shipped yet (it reads `tools/out/shipped.json`, writes `tools/out/consider.json`) |
| D | G1 + G2 game side | `KoboldsCandle/Survey.lua`, `Mine.lua`, `tests/lua/survey_mock.lua`, `mine_mock.lua`, a generated id list file if needed (say so: a new `.toc` file means a game restart) | PLAN 2.3, 2.4, section 7 (both sweeps), `notes/mine.md`, `notes/client-data.md`, `notes/kobold-db-proposal.md` ("Confirming from the game") | `/candle survey` also records, each behind `type()` and `pcall`: item info by id for 12 items (which values come back, after a load request), spell name / cast time / icon by id, faction and currency data by id, whether an NPC's name can be asked by id; `/candle mine more` walks the client's quest ids we do not ship (the list comes from `sources/dbc/QuestV2.csv`), saving them apart from shipped quests; nothing else changes in a sweep |

The planning session merges the `.toc`, `PLAN.md`, `CHANGELOG.md` and `CLAUDE.md` lines, runs every test on the
combined tree, copies to the game folder and reports.

**Wave 1 as launched (2026-11-17, owner: "start as much as possible right now"): seven Opus agents.** Three
more items turned out to be startable: the client-table readers of D2 and the recipe comparison of D5 (both only
read the downloaded tables and write into the new repo under the contract `kobold-db/CONTRACT.md`), and the
check of `Rules.lua` against Questie's own rule for lead-in quests.

| Agent | Item | Works in | Owns |
|---|---|---|---|
| A | D1 | `_agents\A\kebolds-candle` (a full copy with `sources/`) and `kobold-db\` | as in the table above; in its copy it may also edit the `.toc` and `tests/lua/toc_mock.lua` and reports the exact change |
| B | Q1 | `_agents\B\kebolds-candle` | `KoboldsCandle/Query.lua`, `tests/lua/query_test.lua`, `query_mock.lua` |
| C | C1 | `_agents\C\kebolds-candle` | `tools/consider.py`, `tools/consider_notes.py`, `KoboldsCandle/Consider.lua`, `tests/py/test_consider.py`, `tests/lua/consider_test.lua` |
| D | G1 + G2 game side | `_agents\D\kebolds-candle` | `KoboldsCandle/Survey.lua`, `Mine.lua`, `MineIds.lua` (new, generated), `tools/make_mine_ids.py`, `tests/lua/survey_mock.lua`, `mine_mock.lua` |
| E | D2 readers | `kobold-db\` | `build/client/*.py` (not `recipes.py`), their `schema/` files and tests |
| F | D5 first half | `kobold-db\` | `build/client/recipes.py`, the three recipe `schema/` files, its test, `reports/recipes-vs-shiny.md` |
| G | Rules check | `_agents\G\kebolds-candle` | `KoboldsCandle/Rules.lua`, `tests/lua/rules_test.lua` |

All under the folder above this repo (`../`). Each Candle agent has its own copy of the tree as it stood at launch
(`_agents\base` is the untouched copy and the restore point), so nobody's half-finished change breaks another's
tests. The planning session copies each agent's owned files back into the real tree, merges the handed-back
lines, and runs every test on the result. In the copies `tests/lua/look_mock.lua` and `toc_mock.lua` may fail:
the look test was being rewritten in the real tree when the copies were taken; ignore those two.

**Wave 1 is done and merged (2026-11-17).** D1, Q1, C1, G1, G2 (game side), the readers of D2, the first half
of D5 and the rules check are in the real trees: Candle 37 test files pass, `kobold-db` 17. What each found is in
`PLAN.md` section 7. Waiting on the owner in game: the three-folder install (does a dependency load), `/candle
survey`, `/candle mine more`, the look test 2 screenshots; and his review of Westfall's "Quests to consider" rows.

**Wave 2: after wave 1 and the owner's look-test screenshots.** U2 (window and map), U3 (table view on Q1), D2
(client tables), D3 (rework, with C1's rows), G2 data side, X1. U2 and U3 share the kit, so one agent owns the
kit and the shell and the other waits for its contract, as PLAN 5b did.

**Wave 3.** U4, C2, D4, D5, G3; then U5 and D6 last.

## Risks the plan carries

- D1 moves the data build while other agents read its output: agents B, C and D do not run the data build
  (`--no-build`), and agent A keeps `tools/out/shipped.json` in place.
- Whether an addon can depend on another addon folder on this client has not been tried. D1 ends with a
  two-folder install for the owner to load once; if it fails, the fallback is one folder until it is understood.
- Every UI item after U1 depends on what the owner sees: off-game tests cannot see pixels.
- Nothing since the first commit is committed. A commit (or a backup archive) before wave 1 gives a restore
  point.
