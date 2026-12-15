# Waves C and D (planned 2026-11-20)

The owner, 2026-11-20: "Lets scope out C quite a bit now. I do think the list view is very important to plan as
thats gonna be something people can use to reference easily. Searching over items and people is very very good
and would be quite useful. ... unless you think its super important im ok with getting proof of concepts out. For
the scoped but no stage can we also plan this for a stage D?"

Wave B is `notes/own-window-plan.md` section 4.4 (eight items). This file is what comes after it. Nothing here is
built. The rules for every agent are those of `notes/own-window-plan.md` section 4 (own copy of the tree, own
files only, hand lines back for `PLAN.md` / `CHANGELOG.md` / `CLAUDE.md` / the `.toc`, no commit, no copy to the
game folder, a picture scene for every visible change, the test counts in the hand-back note).

## 1. What wave C is

Candle's window today answers one question: "what is in this zone". Wave C makes it a reference: every quest in
one sortable list, search over people and items, zones at your level, goals, filters, and a settings panel.
**Almost all the logic is already written and tested** (it fed the first window, removed 2026-11-18); wave C is
mostly drawing it in the rebuilt window:

| Written, not shown | File | What it gives |
|---|---|---|
| `Now.search(text, env)` | `Now.lua` | quests, people, items and zones matching a text, with a reverse index person / item -> quests |
| `Now.atLevel(env)` | `Now.lua` | zones with quests for the character now, with counts |
| `Query.start / run / filters / columns / sortRows / describe` | `Query.lua` | filter, sort and columns over all 5,543 quests, a slice at a time |
| `Graph.around / chain / layout` | `Graph.lua` | what a quest needs and opens, laid out as a picture |
| `Goals.add / remove / list / summary` | `Goals.lua` | pinned goals per character |
| `Counts.zone / continent / groups` | `Counts.lua` | done / total per zone |
| saved marks `done` / `ignore` | `Model.lua`, saved `chars[...].mark` | read today, cannot be set from the window |

## 2. Defaults taken without asking (say if any is wrong)

1. **"The list view" is read as two things, both in C:** the zone list made denser and better ordered (LIST), and
   a new **All quests** view: one table of every quest with columns, sorting and filters, the quest box beside it
   (TABLE). TABLE moves here from the old work plan's U3.
2. The window gets **views**, chosen from the top bar: **Zone** (today's, and still what a fresh open shows, as
   decided 2026-11-19), **All quests**, **At my level**, and **Search** (shown when a search is typed, gone when
   it is cleared). No new window.
3. Search results are grouped **Quests, People, Items, Zones**, at most 8 a group with "show all N". A person
   opens their zone's map at their spot with their quests listed; an item lists the quests that need it, reward
   it or are started by it, and where it is got.
4. **Ignore** is called "Hide this quest" and only hides it in Candle (a saved mark). **Mark done** is offered
   only for a quest the game cannot tell us about. Neither touches the game, so the no-automation rule is not in
   play.
5. Rows default to one line with the objective or giver as a dim second half, XP at the right; the present
   two-line card stays available as the "roomy" row size.
6. The key under the map (about 100 px) becomes a "?" button that shows it on demand.
7. Wave C starts from wave B's merged tree. Only SHELL needs that; the agents that own new files can start at
   once.

## 3. The work items of wave C

Ten agents, no file shared. A view is its own file and registers with the shell, so the view builders never
touch `Window.lua`.

| Agent | Item | Owns | Reads | Done when |
|---|---|---|---|---|
| **SHELL** | The window's top bar and the view host | `Window.lua`, `State.lua`, `WindowEntry.lua`, their tests | review U3 to U5, U19; section 4 below | the top bar holds the view buttons, the search box, a settings button and a small X; `Win.view{}` (contract below) hosts a view in the body; the status line says log count, coordinates and whether the data is whole; the key under the map is a "?" button; done / total in the zone picker (`Counts`); every existing scene still clean |
| **LIST** | The zone list as a quest log reads | `Panel.lua`, `View.lua`, their tests | review U6 to U10; `Goals.lua` | one-line rows (objective or giver, XP right); "You can take" ordered by nearness, then by closeness to the character's level, so a level 36 character does not open on level 60 quests; a "Goals" section at the top when the character has goals; the chain badge says "step 1 of 2"; row size compact / normal / roomy |
| **FILTERS** | The filter bar, one component | new `Filters.lua` + test | `Query.filters()`, `Query.values()`, `Query.describe()` | a row of chips (level range, kind: dungeon / raid / PvP / class / profession, state, only chains, zone) with a menu each and a one-line summary; `Filters.create(parent, opts)` (contract below); used by LIST's panel and by TABLE; a spec it produces runs in `Query.run` unchanged |
| **TABLE** | All quests: the reference list | new `TableView.lua` + test | `Query.lua`, `notes/query.md`, the old work plan's U3 | every quest in a table: sortable columns, a column picker, FILTERS above it, the quest box beside it on a click; fills a slice a frame (never a freeze on 5,543 rows); the count line says "312 of 5,543: Zone: Westfall · Level 10 to 18" |
| **SEARCH** | Search over quests, people, items, zones | new `SearchView.lua` + test | `Now.search`, `Now.index`, default 3 above | typing in the top bar's box shows the four groups; a person goes to their place on the map with their quests; an item shows the quests that need, reward or start it and its sources; nothing found says what was searched; builds its index in slices |
| **LEVEL** | At my level | new `LevelView.lua` + test | `Now.atLevel`, `Counts` | zones with quests the character can take now, each with counts (can take, in log, done / total) and its level range, nearest level first; a click goes to that zone |
| **SHEET** | Goals, Hide, Mark done on the quest page | `QuestSheet.lua`, `Box.lua`, `Goals.lua`, `Model.lua` (the mark setters only), their tests | default 4 above; `tests/lua/noauto_test.lua` | "Set as goal" / "Remove goal", "Hide this quest", "Mark done" beside the page's title, away from the Abandon / Share / Track row; `QuestSheet.block(name, painter)` (contract below); the chain block opens at the step in front of the player (review U17); `noauto_test` still passes with its allow-lists unchanged |
| **GRAPH** | What a quest needs and opens, as a picture | new `GraphBox.lua` + test | `Graph.around`, `Graph.layout`, SHEET's block contract | a foldable block in the quest box: the quest in the middle, what it needs to the left, what it opens to the right, two steps each way, each node a quest in its state's colour and a click away; "show the whole chain" expands it |
| **LANG** | Other languages | `Skin.lua` (the font block only), new `Names.lua` + test | review R15, R16 | fonts fall back to the game's own font objects when a face lacks the client's script; `Names.quest / npc / item / zone(id)` give the client's name when the client has it, else the data's; `Names.fold(text)` for matching; SEARCH and TABLE match on both names |
| **SETTINGS** | A settings panel | new `Settings.lua` + test | `Keys.lua`, `Tips.lua`, `Marks.lua` (their switches) | one panel opened from the shell's button: the two key switches with their status, tooltip lines, which marks show on each map, the minimap button, row size, "soon" distance, the level-up line; every control writes through the owning file's own setter |

### 3.1 Contracts

| Name | Made by | Read by | Meaning |
|---|---|---|---|
| `Win.view{ key, title, order, build(parent) -> frame, layout(frame, w, h), paint(frame, scopes, env), onShow, onHide, search = bool }` | SHELL | TABLE, SEARCH, LEVEL | registers a view; the shell owns the top bar button, shows one view's frame in the body, and calls `layout` and `paint`. A view with no map takes the whole body |
| `state:setView(key)`, `state.view`, scope `view`; `state.find` (existing) | SHELL (`State.lua`) | all views | which view shows; a non-empty `find` shows the view registered with `search = true` and clearing it goes back |
| `Win.openQuest(id)`, `Win.openZone(zoneKey [, at])` | SHELL | every view | the quest box beside the view; the Zone view at a zone, optionally centred on a place |
| `Filters.create(parent, { keys, onChange(spec) }) -> { frame, Layout(w), spec(), set(spec), summary() }` | FILTERS | LIST, TABLE | `spec` is `Query`'s own, unchanged |
| `QuestSheet.block(name, { order, title, paint(parent, id, env, w) -> height })` | SHEET | GRAPH, later CONSIDER | a block of the quest page drawn by another file |
| `Names.*`, `Names.fold` | LANG | SEARCH, TABLE, LIST | as above; absent `Names` = the data's names (so no agent waits on LANG) |
| `Settings.open()` | SETTINGS | SHELL's button | absent = the button is not shown |

Every reader treats an absent contract as "not there yet" and draws without it, so the ten can be built side by
side and merged in any order; SHELL merges first.

### 3.2 Review and what the owner sees

As on 2026-11-19: Fable reviewers on the side while the builders work, a merge, reviewer agents on the merged
tree, fix agents cut by file ownership. Then one list of what to try in game (`notes/wave-c-in-game.md`), written
by the merging session. Off-game pictures prove layout, not look: the first look in game decides sizes.

## 4. Stage D: what was scoped and had no stage

| Item | What | Waits for | Size |
|---|---|---|---|
| **CONSIDER** | "Quests to consider" shown: a section in the zone list, a block on the quest page, a column in All quests | wave C (LIST, SHEET's block, TABLE); a data step in `kobold-db` to ship `consider.json` in the data addon; `Consider.lua` into the `.toc` | small |
| **BOTH** | The "both" view: the map above the All quests table, each selecting in the other | TABLE and wave B's zoom | medium |
| **TRAVEL** | "Getting there" text on a quest and a person: the flight to take, then the walk, as words only (no arrow, no route line) | a data step: flight points and routes are in the workshop database, not in the shipped addon; the character's known nodes are already recorded | medium |
| **ESCORT** | An escort quest's path on both maps | research first: whether any source we may use holds the escorted person's route. If none, it can only come from the game (recorded while the owner walks one) | unknown until the research |
| **WORLD** | The rest of "out in the world", the owner picks: quest links in chat with Candle's lines, nameplate marks for quest mobs, sounds, a tracker of Candle's own. None is designed | his pick | each small to large |
| **FACES** | A picture of the person on the quest page (the game's model view) | **built 2026-11-27** after the owner's answer of 2026-11-26 (a giver the game has loaded draws, one in another zone does not): `notes/faces.md` section 0. Waits on him seeing it on the quest page | small |
| **ALTS** | A character dropdown: another character's log, goals and done counts from the saved file | wave C | small |
| **DATA** | Kobold DB's next steps, which Candle's data quality rides on: one row per quest built from the sources, the addon packed from the database, the shared collector with the Corrections list, the item sweep | its own track in `kobold-db` (old work plan D3, D4, G3) | large |
| **RELEASE** | Ready for other players: the three folders packaged, README, NOTICE, version, a publish script, the first push | waves B and C seen in game; the owner's word to commit and push | medium |

Not in any stage, unchanged: the XP planner (parked by the owner), the quest item button (needs a secure button),
battleground flags and vignettes, other addons' marks on Candle's map (cannot be built).

**What of stage D can be built the same day as C:** CONSIDER's data step, TRAVEL's data step, ESCORT's research,
FACES' probe and ALTS do not touch wave C's files. BOTH, CONSIDER's drawing and RELEASE come after C is merged.

## 5. Known limits of doing B and C in one day

- Nothing since wave A has been judged in game except the body mark. B and C add about eighteen items on top of
  an unseen base; a wrong assumption in the shell is repeated in every view. The contracts above keep each view
  thin so a change of the shell is one file.
- Wave B's dungeon items and several of its probes need the owner in the game; they end the day as probes.
- There are two commits and a large uncommitted tree. A commit (or the `_agents` restore copy) before each wave
  is the way back.
