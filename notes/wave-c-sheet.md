# Wave C, builder SHEET: Goals, Hide, Mark done on the quest page (2026-11-21)

Off-game only; **nothing here has been seen in game**. No commit, no push, no copy to the game folder. No new file in
the `.toc`: **`/reload` is enough**. Details for later readers: `notes/actions.md` section 7.

## What was built

1. **Three controls under the quest page's title**, as the kit's chips (`Skin.chip`), far from the Abandon / Share /
   Track row at the foot: **Set as goal / Remove goal** (`NS.Goals.add` / `remove`), **Hide this quest / Show this
   quest again** (saved mark `ignore`), **Mark done / Not done** (saved mark `done`). A chip is "on" (gold) while
   the goal / hidden / done mark holds. They change Candle's own saved data only, never the game; `noauto_test.lua`
   is unchanged and passes; `actions_mock.lua` is unchanged and passes (138).
   - **When "Mark done" shows** (`Box.canMarkDone`): the log is known and the quest is not in it, AND no
     completed-quest call answered: `env.doneSrc` is neither `"game"` (C_QuestLog.GetAllCompletedQuestIDs) nor
     `"flag"` (C_QuestLog.IsQuestFlaggedCompleted), i.e. `"saved"`, `"none"` or absent, AND the quest is not done.
     "Not done" shows whenever the mark is set. A quest marked done shows no Hide chip (one mark per quest).
   - No chips on another character's page (`env.mine == false`) or for a log quest Candle has no data for.
2. **Model setters** (one appended block in `Model.lua`, nothing existing changed): `Model.setMark(id, value,
   charKey)`, `Model.clearMark`, `Model.markOf(id, env)`, `Model.onMarkChange(fn)`, `Model.MARK_VALUES`. Typed
   readers (`NS.rdObj`) all the way down to `chars[key].mark`; bad entries dropped as Game.lua drops them; then
   `NS.Game.changed()` (new env) and the signal. No game call in Model (the caller passes `env.key`).
3. **Repaint through the signals**: QuestSheet listens once to `Goals.onChange` and `Model.onMarkChange`
   (`QuestSheet.hear`); `QuestSheet.changed()` asks each foot bar's host to repaint (Panel's bar host emits box,
   list and marks), else the painters' own hosts (box). So the list and the maps repaint after every change, also
   after `/candle goal ...`.
4. **`QuestSheet.block(name, { order, title, paint(parent, id, env, w) -> height })`** (plan 3.1), with
   `QuestSheet.ORDER` (title 10, controls 12, state 15, Objective 20, Description 25, Starts at 30, Turn in 40, Quest
   chain 50, Rewards 60, Before this 110, Opens 120, Requirements 130, Keep in mind 140, XP by your level 150, Where
   to find 160, Labels 170; a block without order: 55). A block of order o is drawn after every page section of order
   <= o. Its head is the page's head style with "Hide" / "Show" at the right; a click on the head folds it
   (`QuestSheet.folded[name]`, session, all quests; paint is not asked while folded). The body is a frame of ours
   (`parent`, w wide), its height asked again on every paint; 0 = left out. A paint that raises is left out and its
   error saved once per text through `NS.caught` (`QuestSheet.blockErr`). `block(name, nil)` removes it.
   `QuestSheet.blockList()`; `host.view.blocks`, `host.view.layout` for tests.
5. **The chain opens at the step in front of the player** (review U17): the first step in the log, else the first
   not done; two steps before, two after, plus the open quest's own step; dim "gap" lines for the rest; "Show all N
   steps" unfolds, "Show fewer steps" folds. The front step reads "(you are here)" when it is not the open quest.
6. **"Pin on map" / "Remove pin"** is a chip (review U16).
7. Click areas of the sheet (lines, list items) now pass their errors to `NS.caught`.
8. Everything else on the page is unchanged: description, objectives with where each is got, rewards, the
   Abandon / Share / Track bar and its guards.

## Files

Changed: `KoboldsCandle/QuestSheet.lua`, `KoboldsCandle/Box.lua`, `KoboldsCandle/Model.lua` (appended block only),
`tests/lua/box_test.lua` (new SHEET and U17 checks; the old long-chain check rewritten for the new window; the R18
check reads the state line by kind, since the controls block is now `b[2]`), `tests/lua/goals_mock.lua` (section
2b: the mark setters), `tests/lua/window_mock.lua` (ONE new block, "SHEET", inserted just before "no automation";
no existing check changed), `tests/lua/picture_scenes.lua` (five scenes right after `candle-foot`), `notes/actions.md`
(section 7). Added: this note. `Goals.lua` unchanged (its API was enough). Not touched: `.toc`, `toc_mock.lua`,
`noauto_test.lua`, `actions_mock.lua`.

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **45 passed, 0 failed** (as at the
start). box_test 168 -> 189, goals_mock 394 -> 416, window_mock 812 -> 848, test_picture 577 -> 612 (the new scenes),
noauto_test 130 (41 files, unchanged), actions_mock 138 (unchanged).
Pictures (`python tools/picture.py <scene>`), all clean (0 unresolved, 0 calls missing, 0 over, 0 outside parent,
0 outside window, 0 zero size): `sheet-controls` (three chips, Mark done: the completed calls taken away),
`sheet-nomark` (two chips: the game answers), `sheet-goal-hidden` (Remove goal and Show this quest again, both on),
`sheet-block` (a stand-in block between Starts at and Turn in), `sheet-chain39` (Riverglades story line, 39 steps,
16 done, opened at step 17: "... 14 earlier steps", 15 to 19, "... 20 more steps", "Show all 39 steps").
`candle-foot` still clean.

## Lines for PLAN.md section 7

- **SHEET (wave C, 2026-11-21; off-game only, NOT seen in game; `/reload`; `notes/actions.md` 7)**: the quest page has
  chips under its title: Set as goal / Remove goal (`Goals.add` / `remove`), Hide this quest / Show this quest again
  (saved mark `ignore`), Mark done / Not done (saved mark `done`, offered only when the quest is not in the log and no
  completed-quest call answered: `env.doneSrc` not "game" / "flag"). Candle's own saved data only: `noauto_test` and
  `actions_mock` unchanged. `Model.setMark / clearMark / markOf / onMarkChange` (typed readers, then
  `Game.changed`); QuestSheet hears `Goals.onChange` / `Model.onMarkChange` and repaints box, list and maps through
  the foot bar's host. `QuestSheet.block(name, { order, title, paint })` with `QuestSheet.ORDER`; foldable head; a
  raising block left out, its error kept once. Long chains open at the step in front of the player (two before, two
  after, the open quest's step; "Show all N steps"). "Pin on map" is a chip. Tests 45 pass; scenes `sheet-*` clean.

## Lines for CHANGELOG.md (`## [Unreleased]`)

- Added: on a quest's page, under its title: "Set as goal" / "Remove goal", "Hide this quest" / "Show this quest
  again", and "Mark done" / "Not done" (only for a quest the game cannot tell Candle about). They change only
  Candle's own saved data; the list and the maps follow at once.
- Added: other files can add a foldable block to the quest page (`QuestSheet.block`).
- Changed: a long quest chain opens at the step in front of you, with two steps each side and the quest you opened;
  "Show all N steps" shows the rest.
- Changed: "Pin on map" is a small button like the page's other controls, not a red underlined link.

## Assumptions not recorded in PLAN.md

1. When a client answers the completed-quest calls, it knows every quest's done state, so "Mark done" is never needed
   there. (If Forever's list misses some quests, the owner will not be offered Mark done on them.)
2. During the 30 s login grace (`doneSrc = "saved"`, the game's list empty) Mark done is offered, because the game has
   not answered yet.
3. A quest marked done gets no "Hide this quest" chip (done already leaves the default list; one mark per quest in
   the saved table). Hiding a held quest is allowed (it stays in the log section until LIST decides otherwise).
4. Marks and goals are changed for the character playing only (other characters' pages show no chips), as Goals
   already did.
5. The chips' colours (the kit's dark chip on the parchment, gold when on) are untested in game: the off-game
   picture proves layout only.
6. A block's fold state is kept for the session and for every quest (one switch per block name), not saved.

## What the owner should try in game (`/reload`)

1. Open a quest you can take in Candle's window: under the title, "Set as goal" and "Hide this quest" (and NOT "Mark
   done" if the game knows your completed quests). Send a screenshot: do the chips read well on the parchment?
2. Press "Set as goal": the chip turns gold and reads "Remove goal"; `/candle goals` lists it. Press again: gone.
3. Press "Hide this quest": the chip reads "Show this quest again". Go Back: whether the quest leaves the list
   depends on LIST's change below (until then it stays listed). With "Show done and not for you" on it shows.
   Press "Show this quest again" to undo.
4. Find a quest Candle shows as "Can take" that you know you did (a quest the game's completed list does not
   carry, if any): is "Mark done" there? If it never appears anywhere, that is expected on a client that answers
   the completed list (send `/candle quest status` if unsure).
5. Open a quest of a long chain (the Riverglades story line, 39 steps): the chain section should show the step you
   are on with two before and two after, "... N earlier steps", "... N more steps" and "Show all 39 steps".
6. "Pin on map" under Starts at: now a small dark button; press it, the map gets the pin and the button reads
   "Remove pin".
7. If anything fails, Candle says "something of Candle's failed" once and saves it under `collect.said["(errors)"]`:
   send the saved file after a `/reload`.

## Needed from files I do not own

1. **View.lua (LIST)**, for "a hidden quest leaves the list unless Show done and not for you is on" (and leaves the
   zone map's markers, which take every section but "other"): in `View.mark`, after the line
   `if reasons and reasons.ignored then out.ignored = true end` (about line 279), add
   `if out.ignored and out.section ~= "log" then out.section = "other" end`
   (a held quest stays in the log section; LIST may prefer to send it to "other" too). The reading exists; this is
   the only missing piece of the "end to end" for Hide. window_mock's SHEET block accepts either (row gone, or row
   flagged `mark.ignored`); once the change is in, tighten that check to "row gone".
2. **Panel.lua (LIST)**, optional: the painter's own host `changed` emits only the box scope; QuestSheet repaints
   the list and maps through the foot bar's host, which is enough while Panel makes the bar. If LIST wants the
   "Goals" section to follow goal changes without the bar, listen to `NS.Goals.onChange` there.
3. **GRAPH**: `QuestSheet.block` is as plan 3.1 says; suggested order 52 (right after the chain) or 55. `paint`
   is asked on every page paint (pool your frames on `parent`); `w` is the sheet's width; return 0 to draw
   nothing (the head is then left out too). `id` may be a log quest Candle has no data for.
4. **CLAUDE.md / PLAN.md**: the lines above. The hard-rule paragraph needs no change (no new caller of the game's
   actions).

## Addendum: GRAPH's reading of the block contract (planning session's message, same day)

1. **A frame per block**: as built. `parent` is a frame of Candle's, one per block name per quest page, reused on
   every paint, placed at the block's top left UNDER the head that QuestSheet draws (title left, "Hide" / "Show"
   right; a click on the head folds). GRAPH may create and pool its own children on it. `paint` returns the height
   used; the next block is laid under it. While folded `paint` is not called and the frame is hidden.
2. **`QuestSheet.changed()` now means "a block's height changed: re-lay the page"**: every quest page's own host is
   asked to repaint its box (every block's height asked again), coalesced to ONE repaint on the next frame (a frame
   of ours whose OnUpdate runs once and clears itself; without frames, at once). The goal / mark signals use the
   immediate `QuestSheet.refreshAll()` instead (box, list and maps through the foot bar's host). Tested in
   window_mock: three calls, one re-lay on the next frame, nothing on the frames after.
3. **Registration timing**: the registry is module-level and read on every paint, so a block registered before the
   first page is kept, and one registered later is drawn on the next paint (tested). GRAPH's file must load AFTER
   `QuestSheet.lua` in the `.toc` (`NS.QuestSheet.block` does not exist before; QuestSheet keeps a table that was
   already there, but not a call made before it loads).
4. **Orders** (`QuestSheet.ORDER`; a block of order o is drawn after every section of order <= o): title 10,
   controls 12, state line 15, Objective 20, Description 25, Starts at 30, Turn in 40, **Quest chain 50**, **Rewards
   60**, then More details: Before this 110, Opens 120, Requirements 130, Keep in mind 140, XP by your level 150,
   Where to find 160, Labels 170. **The page follows the game's order: the chain comes BEFORE Rewards.** GRAPH's
   order 50 therefore lands after the Quest chain section and before Rewards. "After the objectives, before the
   chain" is 45 (after Turn in); "after rewards" is 65. GRAPH's file is not mine: the planning session picks.

window_mock now 852 checks (4 more); all 45 test files pass.
