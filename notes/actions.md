# QUEST: the quest page complete, and Track, Share, Abandon (wave A, 2026-11-19)

**M1-055 (2026-12-13):** `/candle quest status` and `Game.questStatus` were removed; `/candle quest track game` stays.

Hand-back of the QUEST item of `notes/own-window-plan.md` 4.2. Built off-game only; **nothing of it has been seen in
game**. No commit, no push, no copy to the game folder.

## 1. Files

Changed:
- `KoboldsCandle/Game.lua`: the quest page readings (`env.questText`, `env.questTimer`, `env.questMoney`, `env.logCap`),
  tracking (`env.tracked`, `env.trackSrc`, `NS.Game.track`, `NS.Game.trackReset`), share (`NS.Game.canShare`,
  `NS.Game.share`), abandon (`NS.Game.abandon`), `NS.Game.questStatus()`, events `QUEST_WATCH_LIST_CHANGED` /
  `QUEST_WATCH_UPDATE`, own set cleaned on `QUEST_REMOVED` / `QUEST_TURNED_IN`. Header comment rewritten.
- `KoboldsCandle/Box.lua`: `Box.pageBlocks(id, env, q)` (failed line, "Time left", "Requires <money>", "Description"),
  `Box.timeText`; used by `boxBlocks` (after the objective sentence) and `unknownBlocks`. Still no game call.
- `KoboldsCandle/QuestSheet.lua`: block kind `money`; `NS.QuestSheet.actions(parent, host) -> bar` (4.1 contract).
- `KoboldsCandle/Chat.lua`: `/candle quest status`, `/candle quest track game`, help text.
- `tests/lua/noauto_test.lua`: rewritten (blanket list + strict check + self-checks).
- `tests/lua/box_test.lua`, `tests/lua/game_mock.lua`, `tests/lua/chat_mock.lua`: new checks.
- `tests/lua/picture_scenes.lua`: scene `candle-actions`, inserted just BEFORE the closing `if arg and arg[0] ...`
  block (the last lines run the command line, so a scene added after them would never be registered).

Added: `tests/lua/actions_mock.lua`, `notes/actions.md` (this note).

Shared stand-ins (`client.lua`, `picture_client.lua`, `widgets.lua`): **nothing added**. The stand-in calls live in
`actions_mock.lua` and in the scene.

## 2. Tests and picture

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **39 passed, 0 failed** (baseline 38;
`actions_mock.lua` is the new one). actions_mock 91 checks, box_test 121, game_mock 203, chat_mock 52, noauto_test
323 (34 files), test_picture 231.

noauto's stricter check was tried against three planted violations in scratch copies of the addon (the real tree
untouched): a strict name in a comment of `Window.lua`, `C_QuestLog.AddQuestWatch` in a second function of
`Game.lua`, and a new `Game.auto()` calling the track holder. Each failed with its own message.

`python tools/picture.py candle-actions`: 0 unresolved, 0 calls missing, 0 text over its box, 0 outside parent,
0 outside the window, 0 zero size. Looked at: title, level, "In your log", Objective with two count lines, "Time
left: 12 min", "Requires 1g 50s" with coins, Description paragraph, Starts at / Turn in, Rewards, then a rule and
Abandon (left), Share (middle), Stop tracking (right) in Candle's red buttons. The scene's frame clips its children as
the panel's quest box does (the reward template's name plate in the stand-in reaches past its button otherwise).

## 3. Lines for CHANGELOG.md and PLAN.md section 7

CHANGELOG, `## [Unreleased]`:
- Added: the quest page of a held quest shows the quest's own description (under "Description"), "This quest has
  failed.", the time left on a timed quest and "Requires <money>" when the quest needs money, each only when the
  client answers (never by changing the game's selected quest).
- Added: Track / Stop tracking, Share and Abandon for a held quest (`NS.QuestSheet.actions`, the row at the foot of
  the quest's page; placed by the panel). Track uses the game's own tracked state and reads it back; when the game
  does not take it Candle keeps its own list per character and says so. Share is greyed with its reason (not
  shareable, not in a party, in combat). Abandon only ever shows the game's own "are you sure".
- Added: `/candle quest status` (what the client answered for every call of the quest page and the three actions,
  the tracked count and its source) and `/candle quest track game` (use the game's tracked quests again).
- Changed: `tests/lua/noauto_test.lua`: the calls behind the three buttons each live in one local function of
  `Game.lua` reached only from `Game.track` / `share` / `abandon`; accept, complete, reward, select-available /
  -active, super-track and the abandon call itself stay forbidden everywhere.

PLAN.md section 7:
- **QUEST (wave A, 2026-11-19, off-game only, NOT seen in game; `notes/actions.md`)**: `env.tracked` /
  `env.trackSrc` / `env.logCap`, `NS.Game.track(questId, on) -> ok, why` (game's own
  `QuestMapQuestOptions_TrackQuest` toggle, else `C_QuestLog.AddQuestWatch` / `RemoveQuestWatch`; state read back
  with `C_QuestLog.GetQuestWatchType`, else `GetNumQuestWatches` + `GetQuestIDForQuestWatchIndex`, else
  `IsQuestWatched`; Candle's own set in `chars[key].track`, `chars[key].trackOwn` = why, until `/candle quest track
  game`), `NS.Game.share` (`QuestMapQuestOptions_ShareQuest`, else select + `QuestLogPushQuest(logIndex)` + the
  selection put back), `NS.Game.abandon` (`QuestMapQuestOptions_AbandonQuest`, else select + `SetAbandonQuest` +
  `StaticPopup_Show("ABANDON_QUEST")` + selection back; the game abandons on its own yes), `NS.QuestSheet.actions`,
  the page's description (`GetQuestLogQuestText(logIndex)`, checked against another quest's index so a call that
  ignores the index is not believed), timer (`C_QuestLog.GetTimeAllowed`, else `GetQuestTimers` /
  `C_QuestLog.GetQuestTimers` + `GetQuestIndexForTimer`), money (`C_QuestLog.GetRequiredMoney(id)`),
  `/candle quest status`. Tests: actions_mock 91, noauto 323, 39 files pass; picture `candle-actions` clean.

## 4. What the owner must do and look at in game (every client fact here is an assumption)

1. `/candle quest status` once with no quest selected in the game's log and once with one selected: send the lines.
   They say which of these exist and what they answered: `GetQuestLogQuestText` (with an index, and whether it
   ignores it), `C_QuestLog.GetTimeAllowed`, `GetQuestTimers` / `C_QuestLog.GetQuestTimers`,
   `GetQuestIndexForTimer`, `C_QuestLog.GetRequiredMoney`, `C_QuestLog.GetQuestWatchType` /
   `GetNumQuestWatches`, `C_QuestLog.IsPushableQuest`, `IsInGroup`, `InCombatLockdown`, the two watch events, and
   whether `QuestMapQuestOptions_TrackQuest` / `_ShareQuest` / `_AbandonQuest`, `C_QuestLog.SetSelectedQuest`,
   `SetAbandonQuest`, `StaticPopup_Show` and the `ABANDON_QUEST` popup exist. Nothing is changed by it.
2. Open a quest of the log in Candle: does the Description show the quest's own text, and is it the RIGHT quest's
   text (the index check is the only guard)? A timed quest: is "Time left" right (it is the time when the page was
   drawn, it does not tick)? A quest that needs money: "Requires ..."?
3. Track (once the panel places the bar): the quest should appear in the game's tracker beside the minimap; Stop
   tracking should take it off; taking it off in the game's tracker should change Candle's button. If Candle prints
   "Candle keeps its own tracked list ...", send the reason. Try once in combat: Candle should refuse and not switch.
   Assumed: Blizzard's `QuestMapQuestOptions_TrackQuest` flips the state (it is called only when the state read
   differs from the wish); whether it also super-tracks on Forever is not known (Candle never does).
4. Does Forever track a quest by itself when it is accepted? (`/candle quest status` before and after accepting.)
5. Share, in a party, out of combat: does the other player get the offer? Any "action blocked" line? Out of a party
   and in combat the button must be grey with its reason in the tooltip.
6. Abandon: the game's own "Abandon <quest>?" popup must appear. Press No: nothing is abandoned. Press Yes: the
   game abandons it. Afterwards the quest the game's log had selected should still be selected.
7. The look: three red buttons at the foot of the quest box, Abandon left, Share middle, Track right (the order of
   Blizzard's source; not compared with Forever's own page in game). Greyed: a dark plate with faint text.

## 5. Needed from files I do not own

- **Panel.lua (LIST)**: make the bar once when `NS.QuestSheet.actions` exists, fix `bar.frame` to the bottom of the
  quest box, call `bar:paint(st.sel, env, width)` on every box paint and end the scrolled sheet above the height it
  returns (0 = hidden). The bar repaints itself after a click and calls `host.changed()`; the host should then
  repaint the box (env changed: `NS.envVersion()` moved for Track). Shift-click on a held row: `NS.Game.track(id)`
  with no second argument flips.
- **MAPS / LIST**: `env.tracked` is `{}` (not nil) whenever the log is known; with no read call on the client
  `trackSrc` is `"own"` from the start. Readers that want "as before this wave" for a client that cannot track should
  look at `trackSrc` too, or the map shows no in-progress places until something is tracked.
- **CLAUDE.md** (owner's file): its hard-rule line says noauto "still forbids every name until the items that add
  them (A1, T1) are built"; that is now done: the line can point at the strict check.

## 6. Review fixes (2026-11-19, after `review/waveA-quest.md` QA1-QA18 and `review/logic.md` LG8-LG10)

Off-game only; nothing seen in game. No commit, no push, no copy to the game folder.

| id | state | what changed |
|---|---|---|
| QA1 | fixed | Abandon fall back: the selection is READ BACK after selecting (stops, puts it back, sends the player to the game's log when it did not follow); the mark is read back (`C_QuestLog.GetAbandonQuest`, else `GetAbandonQuestName`; refused up front when neither exists) and must be the quest asked for (by name only when no other held quest has that name); the popup's title is the MARKED quest's; the mark is read again after the selection is put back (popup taken away if it moved). Blizzard's own function: the mark is read back too when a call reads it. |
| QA2 | fixed | Share fall back: same selection read-back; refused when the quest has no log index. |
| QA3 | fixed | A change the game answered but did not show is NOT a switch: `Game.track` returns false, "the game did not take it (its tracker may be full)", stays on the game's state and reads it again at 1 s and 3 s (`Game.TRACK_LOOK`) and on the watch event. Only missing or raising calls switch to the own list, for the SESSION only (never saved; an old saved `trackOwn` is cleared on read). The same press again while the answer may still be coming is not sent (a second toggle flip would undo the first). |
| QA4 | fixed | Both abandon popups hidden (`StaticPopup_Hide`, required for the fall back) just before the mark and again after any failure. |
| QA5 | fixed | Blizzard's own share / abandon function run inside `withSelected(..., false)`: on a raise or a wrong mark the selection is put back and the popups hidden. |
| QA6 | fixed | `GetAbandonQuestItems`: a text, or a list of item ids turned into names (`C_Item.GetItemNameByID`, else `GetItemInfo`), shows `ABANDON_QUEST_WITH_ITEMS`; an item with no name yet, or no items dialog, refuses (never the plain popup over destroyed items). When the client has no `GetAbandonQuestItems` the plain popup shows and `Game.probes.abandonPopup` says "whether items are destroyed is not known": **owner to check in game**. |
| QA7 | fixed | `noauto_test.lua` rewritten: entries callable only in `QuestSheet.lua A:click` (all three) and `Panel.lua Panel.rowClick` (track), elsewhere only `type()` / `isFn()` presence tests; local aliases of `NS.Game` followed; `NS.Game[...]`, `Game.call`, `Game.fnAt` outside Game.lua fail; a holder only as a call, and in `questStatus` only as `holder(nil)`; holders, entries and the allow-listed functions may not register events, timers, slash commands or scripts; click functions only inside an OnClick / button closure. |
| QA8 | fixed | New forbidden names (`ConfirmAcceptQuest`, `SelectGossip*`, `SelectOption`, `SelectQuestLogEntry`, `OnAccept`, `AcknowledgeAutoAcceptQuest`, ...), `:Click()` / `"Click"`; `StaticPopup_Show`, `StaticPopup_Hide`, `ABANDON_QUEST`, `ABANDON_QUEST_WITH_ITEMS` strict to `showAbandon`; `StaticPopupDialogs` only read for existence in Game.lua; `..` building a quest-like name, `_G[...]` / `rawget(_G, ...)` with a computed key outside a short allow list, `loadstring` / `getglobal` / `setfenv` fail; `.xml` files and every `.toc` file (sub-folders) are read. |
| QA9 | fixed | `actions_mock.lua`: fires every event any frame registered (21, three argument shapes), runs every `/candle` word with seven tails (147 runs), runs timers and OnUpdate for 45 s, hovers every frame with OnEnter (33), right-clicks the three buttons; requires zero calls of every recorded game-changing stand-in (track, share, select, mark, popup show / hide, the popup's yes, accept, complete, reward, gossip, super-track). Buttons are pressed through their own `OnClick` scripts; `popupFirst()` counts only a popup the game returned. |
| QA10 | fixed | No comparison possible (no other held quest with a log index) and the quest not selected: the text is not used. |
| QA11 | fixed | The switch is no longer saved; the session reason is cut to 200 characters. |
| QA12 | fixed | `Game.trackReset()` -> false, why when nothing reads the game's tracking; the own list is kept; Chat prints the reason. |
| QA13 | fixed | `Game.pruneOwn()` after every log read: own ids the game says the character is not on (`IsOnQuest == false`; without that call, ids missing from a whole log) leave the saved set. |
| QA14 | fixed | When Blizzard's toggle raises, `AddQuestWatch` / `RemoveQuestWatch` are tried, then read back. |
| QA15 | fixed | The Share tooltip repaints the button (and its view) when its state changed. |
| QA16 | half | Own-list sentence returned once a session (Game.lua). **Needs Panel.lua (LIST)**: `Panel.rowClick` should print the `why` that `NS.Game.track` returns. |
| QA17 | fixed | `logIndexMap()`: one walk of the log per tracked read when `GetLogIndexForQuestID` is missing (17 entries: 165 `GetInfo` calls before, 34 now). |
| QA18 | fixed | Comments: the button order and what Blizzard's functions do inside are "read from Blizzard's UI source, NOT recorded in PLAN.md". |
| LG8 | fixed | Trade-skill call answering 0 for every line is not believed alone: next source asked; "no profession" only when GetProfessions agrees; else not known. |
| LG9 | fixed | Comments say what PLAN records (all 19 quests found with 8 of 11 headers folded; `GetNumSkillLines` / `GetSkillLineInfo` missing on Forever, U6); a header answering nil for expanded counts as folded; `Game.probes.skillInfoByID` records whether `C_SkillInfo.GetSkillLineInfoByID` exists (not called: its answer is not recorded). |
| LG10 | fixed | Login grace ends at once when `NS.after(30, ...)` cannot schedule. |

Planted violations (reviewer's `mutate.py`, re-pointed at this tree; M10 corrected to add a real `.toc` line): noauto now
FAILS on every one of M1-M11 (the review found them passing the old test), and controls C1-C3 still fail. actions_mock also fails
at run time on M1, M2, M3, M5, M6, M7, M9, M10, C1, C2 (M4, M5b, M8, M11 can only be seen statically).
Against the files before this round (Game.lua, QuestSheet.lua, Chat.lua of `base2`): actions_mock 45 of 136 failed,
game_mock 5, chat_mock 2, noauto 11; all pass now.

Tests: 41 of 41 files pass; actions_mock 138, noauto 124 (38 files; checks were regrouped per file), game_mock 210,
chat_mock 54. Pictures `candle-actions` and `candle-whole-quest`: 0 unresolved, 0 calls missing, 0 over, 0 outside,
0 zero. `candle-actions` no longer shows the Description: its stand-in log holds ONE quest, so QA10 does not use the
text (**picture_scenes.lua, not mine: give that scene a second held quest** to show it again).

Contract change (own-window-plan 4.1): `NS.Game.track` now returns `false, why` when the game answered but did not
show the change (it was `true, "own list"` before); `NS.Game.trackReset` returns `ok, why`.

For the owner in game (adds to section 4): `/candle quest status` now prints "the mark read back by:" (which of
`C_QuestLog.GetAbandonQuest` / `GetAbandonQuestName` exists), whether `C_QuestLog.GetAbandonQuestItems` and
`StaticPopup_Visible` exist, and the last `abandonMark` / `abandonItems` / `selection`. Try: Abandon with another quest
selected in the game's log (popup names Candle's quest; No; the game's selection unchanged); Abandon a quest with quest
items (the "items destroyed" popup?); Track with the tracker full (Candle must say the game did not take it, not switch
to its own list); Track twice quickly.

## 7. SHEET (wave C, 2026-11-21): goals, Hide, Mark done on the quest page; blocks of other files; the long chain

Off-game only; nothing seen in game. Hand-back: `notes/wave-c-sheet.md`. **Nothing here touches the game**: the three
new controls change Candle's own saved data only, so `noauto_test.lua`'s allow-lists are unchanged (A:click and
Panel.rowClick are still the only callers of Game.track / share / abandon) and it passes as it was.

- **Controls under the title** (Box.pageControls -> a `controls` block right after the title; QuestSheet draws the
  kit's chips, `Skin.chip`, whose clicks are wrapped by `NS.caught`), well away from the Abandon / Share / Track row
  at the box's foot:
  - **Set as goal / Remove goal**: `NS.Goals.add` / `remove` (the character playing; the chip is on while a goal).
  - **Hide this quest / Show this quest again**: the saved mark `ignore` (`Model.setMark`), on while hidden.
  - **Mark done / Not done**: the saved mark `done`. "Mark done" is offered ONLY when (`Box.canMarkDone`) the log is
    known and the quest is not in it, AND no completed-quest call answered (`env.doneSrc` is not `"game"`
    (GetAllCompletedQuestIDs) and not `"flag"` (IsQuestFlaggedCompleted): `"saved"`, `"none"` or absent), AND the
    quest is not done already. "Not done" shows whenever the mark is there. A quest marked done shows no Hide chip
    (one mark a quest; done already leaves the default list).
  - None on another character's page (`env.mine == false`) or on a quest Candle has no data for.
  - `QuestSheet.applyControl(key, id, env) -> ok, why`; a refusal (50 goals, ...) is printed.
- **Saved marks** (`Model.lua`, one appended block): `Model.setMark(id, "done" | "ignore" | nil, charKey) -> ok, why`,
  `Model.clearMark`, `Model.markOf(id, env)`, `Model.onMarkChange(fn)` (fn(id, value, charKey)). Written to
  `KoboldsCandleDB.chars[key].mark` through `NS.rdObj` (bad entries dropped as Game.lua drops them), then
  `NS.Game.changed()` (a new env: every cache keyed on `NS.envVersion()` is built again), then the signal.
  Model asks the game nothing (the caller passes `env.key`). `Game.setMark` (older, same table) is untouched.
- **Repaint**: QuestSheet hears `Goals.onChange` and `Model.onMarkChange` once (`QuestSheet.hear`), and
  `QuestSheet.changed()` asks every foot bar's host to repaint (Panel: box, list and marks); painters' own hosts
  (box only) only when no bar exists. A change from `/candle goal` repaints the open pages the same way.
- **`QuestSheet.block(name, { order, title, paint(parent, id, env, w) -> height })`** (plan 3.1): the page's own
  order is `QuestSheet.ORDER` (title 10, controls 12, state 15, Objective 20, Description 25, Starts at 30, Turn in 40,
  Quest chain 50, Rewards 60, More details' sections 110 to 170; default for a block 55). A block with order o is drawn
  after every section of order <= o. It gets a head like the page's (its title, "Hide" / "Show" at the right; a click
  on the head folds it: `QuestSheet.folded[name]`, this session, every quest) and a frame of ours under it, `w` wide,
  sized to the height `paint` returns (0 = nothing drawn, head too). Asked again on every paint of the page. A paint
  that raises is left out (frame hidden), its error saved through `NS.caught` once per text (`QuestSheet.blockErr`).
  Only on a quest's page (blocks starting with a title). `block(name, nil)` removes it. `host.view.blocks` and
  `host.view.layout` (the heads and blocks with their y) say what was drawn.
- **The chain opens at the step in front of the player** (review U17; Box.chainBlocks): the first step in the log,
  else the first not done (`front`, marked "(you are here)" when it is not the open quest), with two steps before and
  two after (`Box.CHAIN_AROUND`), plus the open quest's own step; the steps left out are dim "gap" lines ("... 14
  earlier steps", "... 11 steps", "... 20 more steps"); a fold link "Show all 39 steps" unfolds, "Show fewer steps"
  folds. Only chains longer than `Box.CHAIN_FOLD` (7).
- **"Pin on map" / "Remove pin"** is a chip of the kit (review U16), on while pinned.
- The line and list-item click areas of the sheet now catch their errors through `NS.caught` (RULES).
- Tests: box_test 189 (controls in every case, the chain windows on a 10- and a 39-step chain), goals_mock 416 (the
  mark setters), window_mock 848 (block "SHEET": chips pressed through OnClick, goal, hide, Mark done with the
  completed calls taken away, a stand-in block between Starts at and Turn in, its fold, a raising block, the pin
  chip; Game.track / share / abandon counted and 0). Scenes `sheet-controls`, `sheet-nomark`, `sheet-goal-hidden`,
  `sheet-block`, `sheet-chain39` (after `candle-foot`): all clean.

### 7.1 Review fixes (2026-11-21, `notes/review-wave-c.md` L4, L6, L7, L8; off-game only)

- **"Mark done", the rule as it now stands** (`Box.canMarkDone`): offered only for the character playing, when the log
  is known and the quest is not in it, AND no completed-quest call answered (`env.doneSrc` not `"game"` / `"flag"`),
  AND the client's answer is not still awaited (`Box.doneAwaited`: `env.doneWait == true` when Game.lua gives it, else
  `env.doneSrc == "saved"` while `Game.probes.doneEmpty` is set, which Game.lua sets only in the login grace when an
  empty list came and the saved list stood in), AND it is not done already, AND it is not hidden (L6: one mark a quest;
  "Mark done" would silently overwrite the hide, so a hidden quest is shown again first; `applyControl` refuses too).
  A client that refused or lacks the call for good (`"saved"` without the probe, or `"none"`) is offered it.
- **The game wins** (L4): `Model.markOverruled(id, env)` is true for a `done` mark on a quest not in the log that the
  game's answered list (`"game"`, or `"flag"` quest by quest) says is NOT done. The quest page works its state and its
  mark out without that mark (`Model.gameWins(id, env)`: a copy of env without that one mark, used by `Box.boxBlocks`
  and the sheet's state line), the controls block carries `note` = "You marked this done; the game says it is not.
  The game's answer is used." (drawn above the chips), and the chip reads **"Clear my mark"**. The list, the maps and
  Query follow the same rule: `Rules.state` counts a done mark only while the game's list has not answered (applied
  after the fix pass; `reasons.markOverruled` otherwise).
- **L7**: a block that calls `QuestSheet.changed()` from inside its own paint gets ONE more repaint
  (`QuestSheet.PAINT_RELAYS`); the next such call, from inside the repaint it caused, returns false and is kept once
  through `NS.caught`. A paint the relay did not cause, or a call from outside a paint, starts the count again
  (`QuestSheet.relay`: `inPaint`, `loop`, `fromPaint`, `refused`).
- **L8**: the Hide chip's tooltip says "Show done and not for you" brings a hidden quest back in the LIST only; the
  maps never draw it (`View.markersOf` skips section "other").
- Tests: box_test (Mark done in the grace, the overruled mark, the hidden quest, the tooltip), window_mock SHEET (the
  hidden quest, the completed list answering after a Mark done: "Clear my mark", the note, the state; a looping
  block).

## The chat link (2026-12-14, the shelf tabs' review MF1)

`NS.Game.chatLink(itemId)` sits beside track / share / abandon: a shift-click on an item row of the shelf's Items or
Professions tab, with the chat box already open, puts the game's own link of the item into that box. Its one holder,
`insertLink`, is the only place that names the insert (`ChatFrameUtil.InsertLink` first, the old `ChatEdit_InsertLink`
as fallback; which one Forever has is assumed, not seen in game: `/candle hub link` tells). It needs the game's link
modifier (`IsModifiedClick("CHATLINK")`, else `IsShiftKeyDown`) and an active box (`ChatFrameUtil.GetActiveWindow`,
else `ChatEdit_GetActiveWindow`); success is the call's own `true`, or (nil or an error) the box's text grew and holds
the item's link (lengths and the id only, the text never kept); anything else: the caller does what a click does. The
calls that OPEN chat are forbidden (M1-086). Details: `notes/hub-tab-items.md` "Probes". Callers: `HubTabItems.pressRow`, and the Professions tab's `P.chatLink` from `P.pressRow` (`noauto_test` rule 10;
the press functions are named only on lines that make a click). `actions_mock` holds Shift and an open box through
its whole sweep (events, slash words, timers, hovers) and requires nothing inserted. Not seen in game. The hard rule
in `CLAUDE.md` does not name it yet: that line is the owner's.
