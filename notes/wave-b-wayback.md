# Wave B, WAYBACK: the way back to the game's map (2026-11-20)

Builder WAYBACK. Off-game tests only: **nothing of it is seen in game.** No new `.toc` file: `/reload` is enough.

## What was built

1. **The way back by key** (`Keys.lua`). For each key Candle takes, the key + a modifier is set (an override on
   Candle's hidden button) to the game's own command, trying in order Shift, Ctrl, Alt, Ctrl + Shift, Alt + Shift
   (`Keys.WAYS`) and taking the first that is free. "Free" is the test the Shift one already used:
   `GetBindingAction(combo, true)` answers empty (no saved binding and no other addon's override), and the
   combination is not one of Candle's own keys. Modifiers the key already has are skipped; the game's order
   ALT-CTRL-SHIFT is kept. The switch-on line says, e.g., "CTRL-M opens the game's map (SHIFT-M already does
   TOGGLEBATTLEFIELDMINIMAP)", or "no key + modifier opens the game's map (...each one tried and what it does...):
   use the game's micro button". `/candle keys status` gives per key "M + a modifier, for the game's map: taken:
   CTRL-M ..." and "the game's map opens with: CTRL-M". `Keys.wayBack(which) -> key or nil, why` names it (the
   plain key while it is the game's: off, in a battleground). Binding-change watching (`readSig`) reads every
   combination's saved action, so if the player binds Ctrl + M later, ours moves to Alt + M. It is an override on
   the same button, so it is given back by every existing path: off, battleground / arena, give-back by itself,
   held to the end of combat. The player's saved bindings are never touched.
2. **The way back by button** (`WorldMap.lua`): `NS.WorldMap.openGame() -> ok, why`, for MAPWIN's "Game's map"
   button.
   - Map already shown: `true, "the game's map is open already"`, nothing called (a toggle would close it).
   - In combat (read through `Keys.inCombat`, else `InCombatLockdown`): `false, "in combat: use CTRL-M"` (the key
     from `Keys.wayBack("map")`; the micro button when there is none). Nothing in `PLAN.md` records that opening
     the game's map from addon code in combat is allowed, and Questie refuses it (notes/feature-inventory.md).
   - Controller mode (`InputUtil.IsGamepadUIEnabled()` true): refused, as Questie does (its comment: opening from
     addon code in controller mode crashes Forever).
   - Otherwise ONE call: the game's own toggle `ToggleWorldMap()`; only if it is missing or raised,
     `ShowUIPanel(WorldMapFrame)`. Then the map is read back: `true, "opened"`, or `false, "the game's map did
     not open (...): use M"`.
   - Looked at, never used: `ToggleFrame` and `WorldMapFrame:Show` (a mutating call on the game's frame outside
     its panel manager), the micro button's click handler (clicking the game's button by code).
   - `/candle map debug` has a new line: "game's map button: ToggleWorldMap yes, ShowUIPanel yes, ToggleFrame yes
     (not used), WorldMapFrame:Show yes (not used), WorldMapMicroButton yes|no (not used); controller mode ...;
     key for the map now: CTRL-M; pressed N (opened N, refused N); last: ok, opened [ToggleWorldMap ran], combat
     read from Keys".
3. **"Presses seen 0"** (`Keys.lua`).
   - **A real bug, fixed**: a click that reached the button with a mouse button name other than `quest` / `map`
     was counted ("other") and did nothing, so that key was dead and never given back (the LK1 give-back did not
     cover it). Now it acts for the key of Candle's it can only be (the only one set; with both set, the map key:
     both keys open the window the same way), and the status counts such clicks with the name seen. Down-only and
     up-only clients were already handled. No other path was found where the override is set and a press is not
     counted: every click of the button reaches `Keys.press` (the OnClick script), whatever its `down`.
   - **The status can now tell the cases apart**: "keys last set 3 min ago (login): no press has reached Candle's
     button since then (if you pressed the key, the client did not deliver it: tell me)" against "2 clicks reached
     Candle's button since then (a press can be a down and an up)"; and "last press seen: map key (button name
     map, down) 5 s ago: opened Candle's window" / "...: arrived, but Candle's window did not open".
   - The last set time, the count since and the last press are **saved** under
     `KoboldsCandleDB.collect.survey.keys` (wall clock `time()`, read through the typed readers, junk dropped), so a
     `/reload` no longer hides a press: after one the line ends ", before this session". The session counts
     ("Presses seen: quest N down / N up ...") are unchanged. The likely reason for the 0 in game: the counts were
     this session's only, so a press before a `/reload` showed as 0; or no press was made before the status.
4. Kept: confirmation, giving the keys back by itself, combat rules, battlegrounds (all old checks pass).

## Files changed

- `KoboldsCandle/Keys.lua` (the ways back, `Keys.combo`, `Keys.wayBack`, `Keys.saved`, the press fix and record)
- `KoboldsCandle/WorldMap.lua` (`WM.openGame`, `WM.openWays`, `WM.openLine`, `WM.opened`, `WM.keyForMap`; one
  debug line)
- `tests/lua/keys_mock.lua` (sections 18 and 19; 8 checks reworded for the new status words; `boot` takes `o.db`;
  `KEYS_SHOW=1` now prints the owner's case)
- `tests/lua/world_mock.lua` (one block "WAYBACK" at the end, before `t.done`; the WorldMarks checks untouched)
- `notes/keys.md` (section "Wave B, WAYBACK"), this file
- Not changed: `.toc`, `toc_mock.lua`, `noauto_test.lua`, `actions_mock.lua`

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **41 passed, 0 failed, 0 skipped**.
`keys_mock: 391 checks, 0 failed` (was 302), `world_mock: 500 checks, 0 failed` (was 472), `noauto_test: 38 files,
124 checks, 0 failed`. No picture scene: nothing in a window changed (chat and status lines only).

world_mock's WAYBACK block: open out of combat through `ToggleWorldMap` once; already open calls nothing; in
combat refused with "use M" / "use CTRL-M" / the micro button; controller mode refused; `ShowUIPanel` when
`ToggleWorldMap` is missing or raises; neither: refused; a toggle that leaves the map closed: said, no second
call; the debug line; a sweep of every registered event, every slash word with 8 endings, 20 s of timers and every
hover calls neither entry point; a static check that every `.lua` file names `openGame` only in its definition,
a presence test (`isFn(...)` / `type(...)`) or inside an `OnClick` closure / a `button(` line; the strict stand-in
saw no mutating call on the game's frames.

## For noauto_test

It does not need a line: `openGame` changes nothing about quests, and its reachability is checked in world_mock
(above). If the planner wants it there too: add `openGame` to rule 6's patterns (`"[:%.]click%s*%("`,
`"rowClick%s*%("`) as `"openGame%s*%("`, which applies the same OnClick-closure rule in every file.

## For MAPWIN (Window.lua, not mine)

Call it inside the button's own click closure, written on the line that makes the button or sets `OnClick`, e.g.
`K.button(bar, "Game's map", function() local ok, why = NS.WorldMap.openGame() ... end)` or
`b:SetScript("OnClick", function() ... NS.WorldMap.openGame() ... end)`. A named helper called from the click
fails world_mock's static check. When `ok` is false, show `why` (a notice or the tooltip); with `ok` true Candle's
window may stay open. Test for it with `type(NS.WorldMap.openGame) == "function"` (a presence test is allowed).

## Lines for PLAN.md section 7

- **WAYBACK built (2026-11-20, wave B, off-game only, NOT seen in game; no new `.toc` file, `/reload`).** The way
  back by key: each key Candle takes gets key + modifier (Shift, Ctrl, Alt, Ctrl + Shift, Alt + Shift, the first
  free one: `GetBindingAction(combo, true)` empty and not Candle's own key) as an override to the game's own
  command; the switch-on line and `/candle keys status` name it ("the game's map opens with: CTRL-M") or say none
  was free. `Keys.wayBack(which)`. The way back by button: `NS.WorldMap.openGame() -> ok, why` for MAPWIN's
  "Game's map" button: refused in combat ("in combat: use CTRL-M") and in controller mode; else `ToggleWorldMap()`,
  then `ShowUIPanel(WorldMapFrame)` only if that is missing or raised; read back; `/candle map debug` line "game's
  map button". Bug fixed: a click with a mouse button name other than quest / map did nothing and was never given
  back. `/candle keys status` now says the time since the keys were set, whether any press reached the button
  since then, and the last press with what it did; saved under `collect.survey.keys`, so a `/reload` keeps it.
  keys_mock 391 checks, world_mock 500.

## Lines for CHANGELOG.md (`## [Unreleased]`)

- Added: when Shift + the map key (or quest log key) is already in use, Candle tries Ctrl, Alt, Ctrl + Shift and
  Alt + Shift in turn and sets the first free one to open the game's own window; the chat line and `/candle keys
  status` say which, or that none was free.
- Added: `NS.WorldMap.openGame()` for a "Game's map" button in Candle's window (refused in combat, where it names the
  key to use instead, and in controller mode); `/candle map debug` says what the client offered and answered.
- Fixed: a key press that reached Candle with an unexpected mouse button name did nothing and the key was never
  given back.
- Changed: `/candle keys status` says how long ago the keys were set, whether any press has reached Candle since,
  and the last press and what it did; kept across `/reload`.

## Assumptions not recorded in PLAN.md

- That Ctrl / Alt combinations of M are free on the owner's client: the probe decides (a default client may bind
  Ctrl + M to something; the line says what each one does).
- That `ToggleWorldMap()` exists on Forever, opens the map from an addon's click out of combat, and does not taint
  the game's panels (a later "action blocked" in combat would point at it). Not recorded; Blizzard's source and
  the wiki only.
- That opening the game's map from addon code in combat may be blocked: assumed (Questie refuses it); the button
  refuses rather than probing it.
- That `InputUtil.IsGamepadUIEnabled` is how Forever says controller mode; when missing, controller mode is "not
  known" and not refused.
- That a click with another mouse button name can only come from Candle's own bindings (the button is hidden and
  never shown; a `/click KoboldsCandleKeyButton` macro would also reach it), and that with both keys set treating
  it as the map key is right (both open the window the same way).
- That `time()` exists on Forever (without it the status says the time is not known).
- Kept from before: "free" is read WITH overrides (`GetBindingAction(combo, true)`), as the Shift test did; the
  brief's "read without overrides" describes `readSig`, which watches the saved binding of every combination.

## What the owner must try in game

1. `/reload` (no restart needed). `/candle keys status`: the map key's lines should read "M + a modifier, for the
   game's map: taken: CTRL-M opens the game's map (tried first: SHIFT-M already does TOGGLEBATTLEFIELDMINIMAP)" or
   name ALT-M (or later) when Ctrl + M is in use; and "the game's map opens with: <that combination>". Note which
   it is. If it says none was free, copy the line.
2. Press that combination (e.g. Ctrl + M): does the game's own map open? Press it again: does it close? Shift + M
   should still be the battlefield minimap.
3. Type `/candle keys status` right away, without pressing M first: the line should read "keys last set ... : no
   press has reached Candle's button since then" and "last press seen: ...".
4. Press M once (Candle's window should open), then `/candle keys status` again: "N clicks reached Candle's button
   since then" and "last press seen: map key (button name map, down|up) N s ago: opened Candle's window". If it
   still says no press reached it, or "clicks with another button name ... (last: <name>)", copy those lines.
   Then `/reload` and `/candle keys status`: the last press should still be there with "before this session".
5. Press L once and check the same for the quest log key.
6. Once MAPWIN's "Game's map" button is in Candle's window: click it out of combat: does the game's map open? Then
   `/candle map debug`: copy the "game's map button:" line. In combat, click it: it should refuse and name the key
   (e.g. "in combat: use CTRL-M"), and that key should open the game's map in combat.
7. Watch for any "action blocked" or "interface action failed" line after using the button, especially in a
   later fight (taint from opening the map by code would show there).
8. In a battleground: `/candle keys status` should say the keys are the game's and "the game's map opens with: M".

## Needed from files I do not own

- `Window.lua` (MAPWIN): the "Game's map" button calling `NS.WorldMap.openGame()` in its click closure (see above).
- `PLAN.md`, `CHANGELOG.md`: the lines above. `CLAUDE.md` needs no change (no new file).
- `notes/wave-a-in-game.md` keys steps could point at the new status lines (step numbers above).
