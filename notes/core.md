# Core, Game, Survey: session notes (2026-11-15)

Written by the session that built `Core.lua`, `Game.lua`, `Survey.lua`, the `.toc` and the shared stand-in client.
**Nothing here has been seen in game.** Every test is off-game, against `tests/lua/client.lua`.

## What was built

| File | What it is |
|---|---|
| `KoboldsCandle/KoboldsCandle.toc` | Interface 16001, title "Kobold's Candle", `SavedVariables: KoboldsCandleDB`, the intended load order as a comment, and only the three files below (other files are added by the planning session). No compartment entry: `CandleEntry.lua` defines its function (see `notes/ui.md`). |
| `KoboldsCandle/Core.lua` | Everything the Module contract says Core provides, the saved shapes of 3.6, start-up guard, `/candle`. |
| `KoboldsCandle/Game.lua` | `NS.env()`, `NS.env(charKey)`, `NS.envVersion()`, `NS.charList()`, saving the character, `NS.Game.*`. |
| `KoboldsCandle/Survey.lua` | `/candle survey`: exactly the M0 bullets, saved under `collect.survey`, summary and checklist. |
| `tests/lua/client.lua` | The one shared stand-in client (3.7), built on `widgets.lua` (not edited). |
| `tests/lua/core_mock.lua` | 93 checks. |
| `tests/lua/game_mock.lua` | 164 checks, including 28 calls removed in turn. |
| `tests/lua/survey_mock.lua` | 530 checks, including every one of the survey's 87 probed names and 15 more (whole namespaces, `CreateFrame`, `C_Timer`, frame types) removed in turn. |
| `tests/lua/noauto_test.lua` | The 3.8 grep over every `KoboldsCandle/*.lua` (12 files at the time of writing, all clean). |

## .toc lines and load order

```
Core.lua
Game.lua
Survey.lua
```
Order relative to the others: Data*.lua, DB.lua, **Core.lua**, logic files, **Game.lua**, Collect.lua,
**Survey.lua**, CandleUI.lua, CandleShell.lua and pages, CandleEntry.lua. Core must come before every file that
calls `NS.command` / `NS.on` at load (Chat.lua, CandleShell.lua tolerate it missing). Game.lua and Survey.lua read
`NS.DB` only inside functions, so DB.lua may load anywhere before the first login.

## How to run the tests

```
luajit tests/lua/core_mock.lua KoboldsCandle
luajit tests/lua/game_mock.lua KoboldsCandle
luajit tests/lua/survey_mock.lua KoboldsCandle
luajit tests/lua/noauto_test.lua KoboldsCandle
```
(`%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe`.) Each prints one summary line and exits non-zero on a failure.
`noauto_test.lua` lists the folder with `dir /b` on Windows, `ls` elsewhere.

## Core.lua: the contract as built

- `NS.saved()`: the root, with `v`, `chars`, `settings`, `ui`, `goals`, `collect` and `collect.{quests, unknown,
  npcs, offers, turnins, explored, edges, taxi, survey}` ensured (`offers`, `turnins` as arrays). Non-table
  `chars` / `goals` entries are dropped. A non-table root is replaced. A **newer** `v` is kept as it is.
- Typed readers `NS.rdNum(t, k, default, min, max, whole)`, `rdEnum(t, k, default, allowed)` (array or set),
  `rdBool`, `rdStr(t, k, default, maxLen)`, `rdObj(t, k, default)`, `rdArr(t, k, default)`. A bad stored scalar is
  **removed** (set to nil) and the default returned; a scalar default is never written, so a later change of a
  default reaches old files. `rdObj` / `rdArr` store what they return; `rdArr` compacts a sparse table. (The
  shell keeps its own readers that store defaults back: see `notes/ui.md`.)
- `NS.print(text)`: one chat line prefixed "Candle" (falls back to `print`).
- `NS.command(word, fn, help)`: `fn(rest, word)`; words are lower-cased; an error inside `fn` is printed, never
  raised. `/candle` alone calls `NS.toggleWindow()` when defined (the shell defines it), else prints the list.
  `/candle help` lists. Core registers `reset` itself.
- `NS.charKey()`: `UnitName("player")` .. "-" .. `GetRealmName()`, realm as the game gives it (spaces kept:
  "Testtroll-Stand In"); nil when either is missing.
- `NS.on(event, fn)`: **`fn(event, ...)`**, one shared frame; returns false when the client refuses the event
  (recorded in `NS.refusedEvents`) or there is no frame; a handler's error is printed once per handler and does
  not stop the others.
- Extras: `NS.after(seconds, fn)` (C_Timer.After, false without it), `NS.onStart(fn)` (runs after ADDON_LOADED
  of "KoboldsCandle"; at once if already started), `NS.loaded`, `NS.failed`, `NS.start()`, `NS.help()`,
  `NS.slash(text)`.
- Start-up: every `onStart` function runs in its own pcall; the first failure prints **one** line ("could not
  start: ... Type /candle reset ... then /reload") and the rest still run.
- `/candle reset` clears `settings` and `ui` only (characters, goals, marks, collected readings kept);
  `/candle reset all` asks, `/candle reset all yes` replaces the whole table. Both say to /reload.

## Game.lua: env as built

PLAN 3.3 fields plus: `key`, `name`, `mine`, `raceId` / `classId` (the game's ids), `raceIndex` / `classIndex`,
`map` (uiMapID where the character stands, from `C_Map.GetBestMapForUnit("player")`; asked for by the logic
session), `doneSrc`, `logKnown`.

- `race` / `class` = `NS.DB.raceSet(raceId)` / `NS.DB.classSet(classId)` when DB.lua defines them, else nil (not
  known). `raceIndex` / `classIndex` carry the same value (Rules reads those first).
- `done`: `GetAllCompletedQuestIDs` ("game"); else `IsQuestFlaggedCompleted` asked per quest through a lazy table
  ("flag"); else the saved character's list ("saved"); else **nil** ("none"). A quest turned in this session counts
  as done at once, until the game's list has it. An empty list right after login never replaces a saved one; the
  list is read and saved again 3 s after entering the world.
- `log`: walk of `GetNumQuestLogEntries` / `GetInfo` (headers skipped; `GetQuestIDForLogIndex` when `GetInfo` is
  missing); `IsFailed` -> "failed", `ReadyForTurnIn` or `IsComplete` -> "ready", else "active". **nil** when the
  client has no log calls.
- `skill`: **always nil** (U6: no skill call is named in PLAN; the survey lists `C_SkillInfo`'s keys).
- `rep`: nil when neither `C_Reputation.GetFactionDataByID` nor `GetFactionInfoByID` exists; else a table that asks
  per faction when read: `currentStanding`, else `GetFactionInfoByID`'s 6th return. **A faction the client gives
  nothing for reads nil = not known** (Rules already treats a non-number as not known).
- `spell(id)`: true when `IsPlayerSpell` or `IsSpellKnown` says so, **nil otherwise, never false** (neither call is
  named in PLAN 2.3; a wrong "no" would lock quests). `spec(id)`: always nil.
- `isTrivial(id)`: `C_QuestLog.IsQuestTrivial`, boolean or nil. `trivial`: first return of `GetTrivialRange()` when
  a number. `mapInfo(id)`: `{ name, parent = parentMapID, type = mapType }`, cached per session. `soon`:
  `settings.soon` (0 to 60, default 3).
- `NS.env(charKey)` for another saved character: `log = {}`, `skill`, `rep`, `trivial`, `map` nil, `spell`, `spec`,
  `isTrivial` answer nil. nil when no such character.
- Versions grow on: log changes (QUEST_ACCEPTED / REMOVED / LOG_UPDATE, only when the log really changed),
  QUEST_TURNED_IN, PLAYER_LEVEL_UP (its level is used until `UnitLevel` catches up), zone changes, UPDATE_FACTION,
  SKILL_LINES_CHANGED, `NS.Game.setMark`, `NS.Game.changed()`. A new `env` table is built after each change;
  the same table is returned while nothing changed.
- `chars[key]` = `{ side = "H"|"A", race = <game race id>, class = <game class id>, level, at = time(),
  done = "1,2,5" (sorted), doneN, mark = {}, taxi = {} }`, written at PLAYER_LOGIN, PLAYER_ENTERING_WORLD (+3 s),
  every turn in, level up and logout. **race / class are the game's ids, not Candle's sets** (mapped when read).
  `done` is written only from the game's full list.
- `NS.Game`: `setMark(id, "done"|"ignore"|nil [, key])`, `saveChar()`, `changed()`, `invalidate([what])`,
  `refresh()`, `has(path)`, `call(path, ...)`, `fnAt(path)`, `mapInfo`, `parseDone`, `savedChar`.
- `NS.charList()`: `{ { key, text = "Name - Realm (level 30, Alliance)" }, ... }`, the character playing first
  (asked for by the UI session's shell).

## Survey.lua as built

`/candle survey` records, then waits up to 10 s for `QUEST_DATA_LOAD_RESULT`, then prints a summary and the
checklist. Saved shape is in the file's header comment. Choices made where PLAN was silent:
- Existence of 87 names (2.3, 2.4, plus `IsSpellKnown`, `IsPlayerSpell`, `GetNumSkillLines`, `GetSkillLineInfo`,
  `C_TradeSkillUI.GetProfessionInfoBySkillLineID`), keys of `C_SkillInfo`, `C_Reputation`, `C_PlayerInfo`,
  `C_QuestInfoSystem`, and whether `CreateFrame("PlayerModel")` / `("ModelScene")` work (and the model's methods).
- 19 events tried with `pcall(RegisterEvent)` on a frame of its own (2.3's plus UPDATE_FACTION,
  SKILL_LINES_CHANGED, ZONE_CHANGED, PLAYER_LOGOUT, which Game.lua uses).
- The 12 quests: **done** = 4 spread evenly over the sorted completed list; **near** = the first 4 by id, not done,
  not in the log, `q.level` > 0 within 2 of the character's, `q.side` nil or the character's; **far** = the first
  4 likewise with `minLevel >= level + 10`. Without `NS.DB`: up to 4 of the log's own quests (they ARE in the log,
  saved with `why = "log"`) and done ones to make 12. The title is read before the load request too.
- Per quest: `GetTitleForQuestID`, `GetQuestDifficultyLevel`, `GetQuestTagInfo`, `GetQuestType`,
  `GetSuggestedGroupSize`, `GetQuestObjectives`, `IsRepeatableQuest`, `IsQuestTrivial`, `IsQuestFlaggedCompleted`,
  `IsOnQuest`, `GetRequiredMoney`, `GetQuestRewardSpells`, `GetQuestLogRewardXP` / `Money`,
  `GetNumQuestLogRewards`, `GetQuestLogRewardInfo(1, id)`, `GetNumQuestLogChoices`, `GetQuestLogChoiceInfo(1, id)`
  (argument order guessed), `GetContentDifficultyQuestForPlayer`, `C_TooltipInfo.GetHyperlink("quest:<id>")`.
  The U1 globals that read the open quest window (`GetRewardXP` and the like) are called once with no argument
  (`frameless`).
- U6 extras: `GetProfessionInfoBySkillLineID` for 12 profession skill lines when it exists (Kobold's Shiny reads
  skill levels with it on Forever; that is another addon's finding, not in this PLAN); reputation probed with both
  calls for up to 6 factions named by the scanned quests' `minRep` / `maxRep` (none without quest data).
- Maps: the chain from the current map up through its parents (zone, continent, world, cosmic; at most 5), each
  with info, art layers, layer textures, explored textures, children, rect on its parent, art id, map links.
  Taxi: the zone and its continent; names with `isUndiscovered == false` are printed for U5.
- U3: two `PlayerModel` frames in the middle of the screen for 5 s, each with a dark box and a caption, on a
  quest giver from DB standing elsewhere (left) and in the current map (right), quests of the character's side
  only; `GetModelFileID` read after 1 s. Without quest data the models are not tested and the checklist says so.
- U9: a 40 x 40 orange square, a child of `WorldMapFrame:GetCanvas()` at its centre, placed on the map's next
  `OnShow` (`HookScript`), once per session; hooked when `Blizzard_WorldMap` loads if the map was not there yet.
- Saved values: tables copied (functions dropped), at most 200 entries a table, 6 levels, strings cut at 600.

## Dated findings for PLAN.md section 7

- 2026-11-15: M0 step 6 (`.toc`, `Core.lua`, `Survey.lua`) and `Game.lua` of M1 built, tested off-game only
  (core 93, game 164, survey 530, no-automation 127 checks). **Not run in game; the survey has not been run.**
- 2026-11-15: decisions where PLAN was silent (see above): `env.skill` stays nil until U6 is answered;
  `env.spell` answers true or nil, never false, until the survey shows `IsPlayerSpell` / `IsSpellKnown` answer
  correctly; `chars[...].race/class` hold the game's ids; `env.done` is nil when nothing is known; `env.map` added.

## Assumptions not confirmed (all need the survey or the owner)

- That the documented 2.3 calls return the shapes the stand-in gives (QuestInfo fields, `GetTrivialRange` a number,
  `GetPlayerMapPosition` a vector with `GetXY`, `GetFactionInfoByID`'s 6th return the standing value).
- That `C_Reputation.GetFactionDataByID().currentStanding` and `GetFactionInfoByID`'s 6th return are the absolute
  standing QuestieDB's `requiredMinRep` / `requiredMaxRep` compare with.
- That the completed list can be empty in the first moments of a login (guarded against; not seen).
- That `IsComplete` / `ReadyForTurnIn` mean "objectives complete" for a quest in the log.
- That ZONE_CHANGED, UPDATE_FACTION, SKILL_LINES_CHANGED, PLAYER_LOGOUT exist (refused events are harmless).
- That calling the frameless U1 globals with no quest window open is harmless (they are reads).
- That parenting a frame to the world map canvas does not taint (that is U9 itself).
- The stand-in cannot remove a frame's method (every unknown key of a stand-in frame is a function), so
  `WorldMapFrame.GetCanvas` missing is not tested.

## What other sessions must change for this to fit

- **Data session (DB.lua)**: define `NS.DB.raceSet(gameRaceId)` and `NS.DB.classSet(gameClassId)` returning Candle's
  index (the logic session's `notes`: race Human 1 .. Troll 8, Skyborne Alliance 9, Skyborne Horde 10; class index
  = the game's class id). Without them `env.race` / `env.class` stay nil (not known). The game race ids of the two
  Skyborne races are not known: the survey records the owner's own race id only. The survey also reads
  `NS.DB.questIds()`, `NS.DB.quest(id, side)` (`level`, `minLevel`, `side`, `starts.npc`, `minRep`, `maxRep`) and
  `NS.DB.npc(id)` (`name`, `spawns` keyed by uiMapID).
- **Logic session**: `env.race` / `env.class` are Candle's **index**, the same value as `env.raceIndex` /
  `env.classIndex`, never a Questie bit (Rules reads the index first, so it fits today; do not drop that order).
  `env.rep[f] == nil` = not known for that faction. `env.done` / `env.log` may be nil.
- **UI session**: `NS.charList()` exists now. After changing `settings.soon`, call `NS.Game.changed()` so the env
  carries the new value.
- **Collector (M3)**: Game already saves the character on every turn in; Collect.lua should not write `chars`.
- **Planning session**: the three `.toc` lines above. `tests/lua/client.lua` API is in its header comment
  (`install`, `without("path" | "event:X" | "frame:X")`, `load`, `login`, `fire`, `tick`, `slash`, `said`,
  `reload`, `checker`, `state`, `calls`, `canvas`); other sessions ask for additions through their notes.
