# Wave A merge (2026-11-19): KEYS, LIST, QUEST, MAPS, TIPS made whole

Integration of the five wave A items (`notes/own-window-plan.md` 4.2) in `_agents/own/merged/kebolds-candle`.
Off-game tests only; **nothing here is seen in game.** No commit, no push, no copy to the game folder. `PLAN.md`,
`CHANGELOG.md`, `CLAUDE.md` untouched.

## 1. Files changed

| File | Why |
|---|---|
| `tests/lua/window_mock.lua` | Rebuilt the broken merge: base lines 1-885, LIST's block (its copy 886-1184), MAPS's block (its copy 886-947), base tail. MAPS's block now tracks 788 through `NS.Game.track` instead of laying `env.tracked` on the env; `boot` takes `o.events` (extra client events); new MERGE block (22 checks, below). |
| `tests/lua/world_mock.lua` | The owner's rule kept: checks that want spots track their quests through `NS.Game.track` (`trackIds` helper; LOG, BIG, the mouse case, the window cap); the MAPS block starts with "at login, nothing tracked: no spots, the ready ?" and tracks / stops through `Game.track`; `env.tracked == nil` kept as one labelled "not known" case laid on the env by hand; debug lines read `from own`. |
| `tests/lua/picture_scenes.lua` | `world-marks` (via `gameMap`) tracks its three quests; `candle-places` tracks 365 / 381 through `Game.track` (the `NS.env` wrapper is gone); LIST's `listEnv` wrapper replaced by `Game.track` + the stand-in's `C_QuestLog.GetMaxNumQuestsCanAccept` = 40; new scenes `candle-whole`, `candle-whole-quest`. |
| `tests/py/test_picture.py` | The two new scenes: minimum counts, excluded from the "zone is Undercity" check, and their own checks (count line, group, tracked rows, spots, "?", the three buttons, Description). |
| `tests/lua/toc_mock.lua` | Game.lua before Window.lua and WorldMap.lua (they subscribe at load); the header comment names every listed file; no file described outside the numbered list. |
| `KoboldsCandle/Game.lua` | `Game.onTrack(fn)` / `Game.trackChanged(why)`: fired on every successful `Game.track`, on `trackReset`, and on `QUEST_WATCH_LIST_CHANGED` / `QUEST_WATCH_UPDATE`. No new game call; the track call still lives only in `setWatch` (noauto unchanged and passing). |
| `KoboldsCandle/Window.lua` | Subscribes to `Game.onTrack`: `later({ marks, listPlace, box })` (marks, the gold strip, the foot's label; never `map`). New `Win.openHere([showList])`. |
| `KoboldsCandle/WorldMap.lua` | Subscribes to `Game.onTrack`: `WM.questEvent()` (marks only, coalesced, only while shown). |
| `KoboldsCandle/State.lua` | `openQuest` sets `picked = true` (WN2: an explicit open survives `Window.toggle(true)`'s follow until the next zone event). |
| `KoboldsCandle/Keys.lua` | `Keys.open` uses `Window.openHere(which == "quest")` when it exists; the old path stays as the fall back. |
| `KoboldsCandle/WindowEntry.lua` | One comment line: the keys open through `Window.openHere`. |
| `KoboldsCandle/KoboldsCandle.toc` | Header comment: `Marks.lua` as 4b in the numbered list, `MineIds` named, a line that 5b / 5c need nothing of the drawing at load, "36 files". Load order unchanged (it was sound: Keys reaches `NS.Window` only on a key press, Tips / TipIndex use no Skin). |
| `notes/wave-a-merge.md` | This note. |

## 2. Wiring done

- **(a) Tracking reaches both maps**: Candle's Track button, a shift-click and the game's own tracker (watch events)
  go through `Game.onTrack`; Candle's window repaints marks + list placement + box, the game's map gets
  `WorldMap.questEvent`. Tested (MERGE block): marks repaint counted, map layout count unchanged, `questEvents` grows.
- **(b)** LIST's shift-click passes `not tracked` as `on`; `Game.track(id, on)` honours it. Tested with the real
  `Game.track`: strip, foot label ("Stop tracking"), spots all follow the button, the shift-click and the game's tracker.
- **(c)** LIST's and MAPS's `NS.env` wrappers removed from the scenes: state set through `Game.track` and the stand-in.
  `candle-foot` keeps its stand-in bar on purpose (LIST's scene for the foot's placement).
- **(d)** `Window.openHere([showList])` added and used by `Keys.lua`; keys_mock's "map key as left / quest key the
  list" checks pass unchanged.
- **(e) WN2**: fixed in `State.openQuest` (an open is a pick). Tested: `/candle look quest 870` with the window closed
  after a zone change opens the quest (the check fails with the line removed); a control check shows the follow still
  works on a plain reopen; `openHere(true)` / `openHere(false)`.
- **(f)** `.toc` header tidy; toc_mock checks it.

## 3. Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **41 passed, 0 failed** (was 38 / 3).
window_mock 440, world_mock 279, toc_mock 328 (36 files), test_picture 316, noauto 350 (unchanged file),
keys_mock 204, actions_mock 91, state_test 50.

## 4. Pictures (`python tools/picture.py --all`): all 19 scenes clean

0 unresolved, 0 missing calls, 0 text over its box, 0 outside parent / window, 0 zero size, every scene.
- `candle-places`: Tirisfal, four held; Fields of Grief and The Scarlet Crusade have the gold strip and their spots
  (25 + 25, two colours); A Putrid Task (untracked) has none; the ready 370's "?" at Executor Zygand; "4 in your log"
  (no cap on that stand-in).
- `candle-elsewhere`: Undercity, "In your log, elsewhere 7" unfolded: Silverpine Forest folded, The Barrens and
  Tirisfal Glades open with ready quests first; Plainstrider Menace and Rear Guard Patrol with the strip; "7 / 40 in
  your log".
- `candle-objectives`: To Steal From Thieves held: counts, where lines, and the real Abandon / Share / Track row at
  the foot of the quest box (untracked: "Track").
- `candle-actions`: QUEST's own frame: timer, "Requires 1g 50s", Description, rewards, Abandon / Share / Stop tracking.
- `world-marks`: the game's map stand-in, the candle button's menu open; report 8 giver marks and 75 objective spots
  (three tracked quests x 25). The menu covers most of the stand-in canvas, so few marks are visible in the PNG.
- `candle-whole` (new): Tirisfal, level 11, five held in two zones; "In your log 3" (370 ready first, 381, Fields of
  Grief with strip), "In your log, elsewhere 2" unfolded with its Silverpine Forest group (Prove Your Worth with
  strip, Arugal's Folly), "5 / 40 in your log", the 25 spots of 365 only, the ready "?".
- `candle-whole-quest` (new): Fields of Grief open: objective, Description (the stand-in's placeholder text, read by
  log index), Starts at / Turn in, Abandon / Share / Stop tracking at the foot, Starts / Ends flames and its 25 spots.

## 5. Builder defects noticed (not integration; not fixed)

- `world-marks` scene: the menu is open over the canvas, hiding most of what the scene is meant to show (MAPS's
  scene composition).
- `Window.toggle(true)` on a window never shown (`st.zone == false`) with a quest opened whose data has no `home`:
  the first paint's `st:start` resets `sel` / `open`. The WN2 fix covers every quest with a home zone only.
- `Game.track(id, on)` when the game's state already equals `on` returns `true, nil` without a change; fine, but the
  own-set path does not re-check the log after a hand-in in the same frame (not tested either way).
- In `candle-whole-quest` the objective sentence of Fields of Grief ends "... Apothecary Johaan in" then the item
  line "Tirisfal Pumpkin": the data's sentence looks cut (data, not this wave).

## 6. Could not make work / left

- Nothing open. Assumption carried by the tests: the stand-in clients have no call that reads tracking, so tracked
  sets in tests and scenes are Candle's own set (`trackSrc = "own"`); the MERGE block adds the wiki's
  `C_QuestLog.GetQuestWatchType` and the watch events to check the game's own tracker path.
- For `CLAUDE.md` (owner's file, lines to hand back): the `.toc` has 36 files (`Marks`, `Keys`, `TipIndex`, `Tips`
  in, `WorldPanel` out); the hard-rule line about noauto can point at the strict check; `Window.openHere` is the
  keys' way in; an opened quest counts as a pick for the follow.

## 7. Fix round (2026-11-19): six fix agents merged, the seams closed

All 41 test files pass (`KOBOLD_DB=... python tools/build.py --test`: 41 passed, 0 failed); every picture report clean
(`python tools/picture.py --all`, 21 scenes: 0 unresolved, 0 missing calls, 0 over its box, 0 outside, 0 zero size).

### 7.1 The items

1. **done** `tests/lua/world_mock.lua`. (a) The main block's close and reopen now runs with the REAL
   `Window.onShown` and checks `watchWindow() == "onShown"`; the MT5 block no longer fakes `onShown` (it asserts
   Window.lua has its own and runs close / reopen through it). A new block "MT5 fall back" takes `onShown` away just
   before `WorldMarks.lua` loads (a `loadfile` wrapper in the test: WorldMarks picks its way at load), checks
   `"hooks"`, puts `onShown` back, and checks the open quest's places leave and return on a real close and reopen,
   with the guard clean. (b) GM6: `Where.spots` no longer gives (-1, -1) (pinned in `where_test`); the check now feeds
   Marks a stand-in `Where.spots` that adds (-1, -1), (50, 100.5) and one spot on the map (42, 58): no spot off the
   map on either map, the on-map one drawn on both, `Marks.onMap` as before; the real `Where.spots` put back.
2. **done** `Game.lua`: after login (`PLAYER_ENTERING_WORLD`, once a session) `NS.after(0, warmStep)` calls
   `NS.Model.warmNames(env.side, Game.WARM_SLICE = 300)` once a frame until it answers true. Inside `pcall`; an error
   stops it for good (`failed` = the message); no timer = stops ("no timer", the first question builds the index as
   before); the faction not read yet = waits a frame (300 frames at most). No game call. `Game.warmState()` for the
   tests. `game_mock`: 1000 stand-in quests in 4 slices, nothing in the login frame itself, the index whole after,
   the first `sameName` afterwards reads under 400 quests (about 1,330 without the warming), nothing more once whole, an error = one call then
   stopped, no `C_Timer` = left to the first question. `noauto_test` passes unchanged (the warm function is not a
   holder or entry).
3. **done** `picture_scenes.lua` `candle-actions`: a second held quest (367 "A New Plague", log index 3, its own
   stand-in text) so the description guard has a quest to compare with; the Description shows again ("text by
   GetQuestLogQuestText(log index)"). `candle-whole-quest` already had five held quests with texts per index: its
   Description shows; no change.
4. **done** `State.lua` `filterMarker` keeps the mark's own ids (`filter.ids`, a set) when it carries them;
   `filterIds` returns those (after the keys are still found on the map; a quest gone since drops out because rows
   come from View). A mark without ids works them out from its keys as before. `state_test` (61 -> 64): a mark showing
   1 of its people's 3 quests lists exactly that one; without ids = worked out; a single-key mark keeps its ids.
   `window_mock` R17's "no ids" check now asks for the mark's own ids (count unchanged).
5. **done** `test_picture.py`: `candle-picker` in `CANDLE` and `MIN` (40, 60); its generic checks already passed (the
   loop runs every scene; count unchanged at 348).
6. **done** (small): `readLog` returns the walk's order (walk, then the ids kept) before its sort; `env.logOrder`
   carries it; a change of order alone updates `logOrder` on the env in use (no new env, as `map`). `WorldMap.lua`
   `A.logOrder` returns `NS.env().logOrder` when it is a table, else walks as before. `game_mock`: the log's order;
   `world_mock` GM13 d: `A.logOrder()` is the env's list, in order, and a refresh calls `C_QuestLog.GetInfo` 0 times
   (8 with the env path taken out: the check catches it). `Window.lua`'s `logOrder` goes through the adapter, so it
   gains too.
7. **done, nothing to change**: every allow-listed name exists (`Panel.rowClick` Panel.lua:242, `g` Keys.lua:66,
   `Sheet.coinText` QuestSheet.lua:94, `api` CandleMap.lua:50, `Skin.clientFont` Skin.lua:93, `gfn` Skin.lua:809,
   `freeName` Window.lua:223, `A:click` QuestSheet.lua:670). `Panel.rowClick` passes `Game.track`'s `why` to the
   player (every refusal of `Game.track` returns words) and says a raising call; `window_mock` LK5 pins it.
8. **done**: all reports clean; what the pictures show is below.

### 7.2 Files changed

`KoboldsCandle/Game.lua` (warming, `env.logOrder`), `KoboldsCandle/State.lua` (MT8 ids), `KoboldsCandle/WorldMap.lua`
(`A.logOrder` from the env), `tests/lua/world_mock.lua` (441 -> 455), `tests/lua/game_mock.lua` (210 -> 220),
`tests/lua/state_test.lua` (61 -> 64), `tests/lua/window_mock.lua` (522, one check reworded), `tests/lua/picture_scenes.lua`
(candle-actions), `tests/py/test_picture.py` (348), this note.

### 7.3 Pictures

- `candle-whole`: Tirisfal, three held here, "In your log, elsewhere" unfolded to Silverpine (2), "5 / 40 in your
  log", only 365's 25 spots (tracked, this map). Reads well; the strip under the map's legend is empty (about 80 px).
- `candle-whole-quest`: Fields of Grief open, Description, Abandon / Share / Stop tracking. **Reads badly**: the
  Objective's third line ("Brill.") is missing: the text ends "Apothecary Johaan in" and the next line is the
  objective row; the report counts no overflow, so the box's height estimate and the picture's wrap disagree (same
  class as the wider client font warning in CLAUDE.md; check in game).
- `candle-actions`: the page with timer, 1g 50s, Description back, the three buttons. **Reads badly**: the reward
  buttons' name backdrop starts above the icon and runs under "Choose one reward:".
- `candle-places`: blue and red spot clusters for the two tracked quests, marks with counts. Clean.
- `candle-picker`: the zone picker over the map, groups Eastern Kingdoms / Kalimdor / Dungeons. **Reads badly**:
  "Blackrock Depths" twice in a row (two zone keys with one name, not told apart) and "Arathi Basin" under Dungeons;
  17 of 129 lines shown with no visible sign that more follow.
- `candle-elsewhere`: Undercity; the elsewhere section by zone (Silverpine folded "+", The Barrens and Tirisfal
  open), "7 / 40 in your log". Clean.
- `world-marks`: the stand-in game map with the candle button, giver marks and three spot clusters. Clean.

### 7.4 Noticed, not fixed

- The whole-quest objective clipping and the picker's duplicate "Blackrock Depths" above (data or `View` zone
  naming; Model.taggedName-like naming for zones is not there).
- `filterMarker` with kept ids: a quest a person newly offers after the click does not join the filtered list until
  the mark is clicked again (the trade the MT8 item chose).
- `env.logOrder` is not in the env key: a log reordered with no other change updates the order on the current env
  table but does not bump `envVersion`; anything caching on the version would keep the old order (WorldMarks reads it
  fresh at each refresh, so the marks follow).
