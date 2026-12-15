# KEYS: the map key and the quest log key (wave A, 2026-11-19)

**M1-055 (2026-12-13):** `/candle keys status` and the saved copy of the last press (`collect.survey.keys`, dropped at load) were removed; `Keys.statusLines()` stays for the tests and counts this session only.

Built to `notes/own-window-plan.md` section 6 and item KEYS of 4.2. Off-game tests only; **nothing of it seen in
game**. A new `.toc` file: the game must be restarted.

## Files

- new `KoboldsCandle/Keys.lua` (the whole item)
- `KoboldsCandle/KoboldsCandle.toc`: `Keys.lua` after `Chat.lua`, before `Skin.lua` (34 files); header line `5b.`
  (placed there, not beside `WindowEntry.lua`, to stay clear of MAPS removing `WorldPanel.lua` at the end)
- `KoboldsCandle/WindowEntry.lua`: comments name the keys as a way in; `/candle look help` lists `/candle keys`
- new `tests/lua/keys_mock.lua` (204 checks at wave A, 302 after the review fixes; `KEYS_SHOW=1` prints a
  sample `/candle keys status`)
- `tests/lua/toc_mock.lua`: 34 files, `Keys.lua` order and `NS.Keys`, the `keys` words run, the help lists
  `/candle keys`; the stand-in knows `UPDATE_BINDINGS`, `PLAYER_REGEN_ENABLED`, `PLAYER_REGEN_DISABLED`
- `tests/lua/client.lua`: **not changed** (the binding stand-in lives in `keys_mock.lua`; both tests add the three
  events to `client.events` themselves)

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **39 passed, 0 failed, 0 skipped**
(baseline 38 + `keys_mock.lua`). `keys_mock: 204 checks, 0 failed`; `toc_mock: 34 files, 306 checks, 0 failed`.
No picture scene: nothing visible changed (the button is never shown).

## What it does

- Settings `settings.keys = { quest, map }` through `NS.rdObj` / `NS.rdBool`, both off by default; junk is healed.
- `/candle keys quest | map [on | off]` (no word = toggle), `both`, `off`, `status`; `/candle keys` alone = usage.
  Turning one on when a needed call (`GetBindingKey`, `SetOverrideBindingClick`, `ClearOverrideBindings`,
  `CreateFrame`) is missing leaves it off and says why.
- A hidden `Button` `KoboldsCandleKeyButton` (never shown; `RegisterForClicks("AnyUp", "AnyDown")`). For every
  key `GetBindingKey("TOGGLEQUESTLOG")` / `("TOGGLEWORLDMAP")` answers: `SetOverrideBindingClick(button, false,
  key, "KoboldsCandleKeyButton", "quest" | "map")`. A press = one action, decided by the click's `down` argument
  and the pairing of down and up, never by a timer (review fix LK2): a down click acts; once a down has been seen
  for a key, its up clicks do nothing; a client that never sends a down acts on up; a second down before the up
  (a key held, once an up has been seen for that key) is the same press and counted as a repeat.
- Shift + the key: `SetOverrideBinding(button, false, "SHIFT-<key>", <the game's command>)` only when
  `GetBindingAction("SHIFT-<key>", true)` answers nothing (Shift is put in the order ALT-CTRL-SHIFT; a key that
  already has Shift or Meta gets none). Without `GetBindingAction` or `SetOverrideBinding` Shift is not taken.
  **Since wave B (WAYBACK, below) Ctrl, Alt, Ctrl + Shift and Alt + Shift are tried after Shift.**
- Applied at `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD`, a switch change, `PLAYER_REGEN_ENABLED` when a change was
  held, and `ZONE_CHANGED_NEW_AREA` when battleground / arena changed. Every apply first clears ours, then reads
  the keys. `UPDATE_BINDINGS` (review fixes LK3, LK6; the 1 s quiet window is gone): events fired by our own calls
  inside an apply are ignored; any other schedules ONE look 0.2 s later (at once without `C_Timer`), which
  re-applies only when the bindings read differently from right after the last apply (`readSig`: the keys of
  both commands and the SAVED action, `GetBindingAction(shiftKey)` without overrides, of each Shift + key). No
  look in combat, in a battleground or while switched off. After 5 re-applies within 30 s (`LOOP_MAX`,
  `LOOP_SPAN`) Candle stops answering binding changes, leaves the keys with whoever has them, says so once in
  chat and in `status`; any switch command starts over.
- In combat (`InCombatLockdown`, else the `PLAYER_REGEN_*` events) no binding call is made: held, done when combat ends.
- In a battleground or an arena (`IsInInstance()` type `pvp` / `arena`) everything is cleared until the character
  leaves. Without `IsInInstance` there is no stepping aside and the status says the place is not known.
- A press: if Candle's window is shown, `NS.toggleWindow()` closes it. Otherwise `Window.openHere(which ==
  "quest")` (since the wave A merge; the old `zoneEvent` + `toggle(true)` path stays as the fall back, now with
  `state:back()` before the open so it paints once).
- **A taken key is never dead (review fix LK1).** A press that does not end with the window shown or hidden as
  meant ("not opened": the build failed, opening raised, `toggle` answered false; "not closed"; or `Keys.open`
  raised) gives every key back (`Keys.giveBack`): both switches off, `apply` (out of combat at once, else held to
  `PLAYER_REGEN_ENABLED`), one chat line with why (the build error when there is one) and `/candle keys
  map | quest | both` to try again. Status: "Candle gave the keys back by itself: ..." and "presses that did
  nothing N". A click that never arrives cannot be seen: every key switched on by a command is "not confirmed
  yet" until the first click of it reaches the button (`view.confirmed`, this session only); the switch-on line
  says "press M once to confirm", names the way back (SHIFT-M opens the game's map, or why Shift + M could not
  be taken) and `/candle keys off`.
- A held change (combat) no longer empties what the status says of the keys still set (LK8 a); the status and
  the command say what waits ("Candle takes the map key" / "every key goes back to the game"). A failed
  `ClearOverrideBindings` is said on `/candle keys off` and in `status`, and tried once more 2 s later (LK8 b).
- Nothing of the game's is called to open or close its windows; nothing written on a Blizzard table; no hook.
  The test checks the strict map window stand-in, and that `Keys.lua` never names `ToggleWorldMap`,
  `ToggleQuestLog`, `WorldMapFrame`, `QuestMapFrame`, `QuestLogFrame`, `SetBinding`, `SaveBindings`, `hooksecurefunc`.
- `/candle keys status`: the switches; every call (yes / MISSING); events the client refused; the button; combat
  and where combat was read from; the place; per command the keys found, what `GetBindingKey` answers while ours
  are set, per key what it does NOW (`GetBindingAction(key, true)` read when the status is printed, LK7):
  "Candle's (reads back: ...)", or "was Candle's when set (...), now does: ..." when another addon or the game
  has it, or why not; for a key switched on, confirmed / not yet; Shift + key taken or why not; the Shift
  overrides read now; the number set; what waits for combat; why nothing is set; a failed clear; refused calls;
  a give-back; a stop of answering binding changes; the last apply and its count; presses seen (down / up,
  repeats while held), opens / closes / presses that did nothing.

## Wave B, WAYBACK (2026-11-20, off-game only; no new `.toc` file, `/reload` is enough)

Seen in game the same day (PLAN.md 7): Shift + M is the game's `TOGGLEBATTLEFIELDMINIMAP`, so with M on Candle the
owner had no key for the game's map; and the status read "Presses seen 0, not confirmed" with no way to tell
whether he had pressed anything (the counts were this session's only).

- **The way back by key.** Each taken key + a modifier, in the order of `Keys.WAYS`: Shift, Ctrl, Alt, Ctrl +
  Shift, Alt + Shift (modifiers the key already has are skipped, the game's order ALT-CTRL-SHIFT kept). The first
  combination that `GetBindingAction(combo, true)` answers empty for (the same test the Shift one used: neither a
  saved binding nor another addon's override) and that is not Candle's own key gets `SetOverrideBinding(button,
  false, combo, <the game's command>)`. One per key. The switch-on line and the status say which, and what each one
  tried before it does ("CTRL-M opens the game's map (SHIFT-M already does TOGGLEBATTLEFIELDMINIMAP)"), or that
  none was free and to use the micro button. Status: "M + a modifier, for the game's map: ..." and "the game's map
  opens with: CTRL-M". `readSig` reads the saved action of every combination, so binding one of them later moves
  ours to the next. Being an override on the same button, it is given back by every existing path (off,
  battleground, give-back by itself, held in combat). `Keys.combo(key, mods)`, `Keys.wayBack(which) -> key or nil,
  why` (the combination while the plain key is Candle's, else the plain key).
- **Presses.** The bug found: a click whose mouse button name was not `quest` / `map` was counted under "other"
  and did nothing, so such a key was dead AND never given back (LK1 did not cover it). Now it acts for the key of
  Candle's it can only be (the only one set; with both set the map key: both open the window the same way) and is
  counted with its name ("clicks with another button name ... (last: LeftButton)"). Down-only and up-only clients
  were already handled (13). The status now says "keys last set N ago (why): no press has reached Candle's button
  since then" or "N clicks reached ...", and "last press seen: map key (button name map, down) 5 s ago: opened
  Candle's window" / "arrived, but Candle's window did not open". The last set time, the count since and the
  last press are saved under `KoboldsCandleDB.collect.survey.keys` (wall clock, typed readers), so a /reload does
  not hide them ("..., before this session").
- `tests/lua/keys_mock.lua` sections 18 and 19 (391 checks; 8 older checks reworded for the new status words).

## Review of wave B (2026-11-20, `notes/review-wave-b.md`, findings K1 to K7, K12; off-game only)

| id | what | pinned by |
|---|---|---|
| K1 | `/candle reset` (and `reset all yes`) gives the keys back at once: Core offers `NS.onReset(fn)`, run after the settings are replaced; Keys registers an apply there. In combat the apply is held to the end of combat like every other change | `core_mock` (hooks run, see the new settings, a failing hook is said), `keys_mock` 20 (K1) |
| K4 | `readSig` also reads, WITH overrides, what each way-back combination Candle set does now (one `GetBindingAction` per combination set): another addon's later override on it is noticed on the existing look and ours moves to the next free combination | `keys_mock` 20 (K4): Ctrl-M taken by another addon -> Alt-M, one re-apply, no loop |
| K5 | A rebind made in combat takes effect only when combat ends: no binding call is made in combat, by rule, so this stays. | none (no code) |
| K6 | `view.reason` / `view.outcome` = the last apply ATTEMPTED and what it did ("held until combat ends", "set 4 overrides", "nothing to do: ..."); `view.setReason` = the last apply that actually set keys. The status says both: "last apply: switch (held until combat ends); keys last set by: login" and "keys last set 65 s ago (login)" | `keys_mock` 20 (K6) |
| K7 | A click with another mouse button name is no longer guessed as the map key. `Keys.oddWhich(down)`: on a down click, `IsKeyDown` (and `IsShiftKeyDown` / `IsControlKeyDown` / `IsAltKeyDown` where present) on each of Candle's keys tells which key is held; none held = not a key press (nothing done, said in the status); both commands' keys Candle's and nothing readable = the window toggles at the character's zone with neither key counted or confirmed; only one command's key Candle's = that key, as before. An up click ends the down it follows (a client that sends downs: an odd up does nothing) | `keys_mock` 20 (K7 a-d), 19 (b), 3 |

Assumed, not seen: that `IsKeyDown("M")` answers true while the key is held during the down click of its binding
(if it answers false there, such a click is taken as "not a key press" and does nothing; the status then counts
"... that came while IsKeyDown read no key of Candle's held": copy that line to me). Odd names are not expected
at all: the binding sends "quest" / "map" as the button name.

## Review fixes (2026-11-19, `_agents/own/review/waveA-list-keys.md`)

| id | what | check in keys_mock (each fails against the wave A `Keys.lua` or by mutation) |
|---|---|---|
| LK1 | keys given back by itself; "press once to confirm"; the switch-on line names the way back | 12 (a)-(f) |
| LK2 | one toggle per press, by down / up pairing | 13: held 1 s and 5 s, repeated downs, down only, up only |
| LK3 | binding changes looked at, never dropped | 14: keys 0.5 s after login, two changes 0.5 s apart, Shift-M bound 0.5 s after on, no timers |
| LK6 | no apply for other addons' overrides; stop after 5 in 30 s | 15: the reviewer's F9 echo 0 applies in 30 s (22 before); a changing exchange stops, said once, a command starts over, combat does not trip it |
| LK7 | status reads each key now | 16 |
| LK8 | a held apply keeps the status; what waits is said; failed clear said and retried once | 5, 17 |
| LK12 | the stand-in holds a key (`press(key, hold)`, `B.clicks` = both / down / up); the two surviving mutations now fail | 6 (switches off: UPDATE_BINDINGS reads nothing), 7 (zone change outside battlegrounds applies nothing) |

All 23 mutations tried on the new `Keys.lua` (each new condition removed or inverted) fail the test.
Assumed, not seen: that a binding's click arrives as a down and / or an up with `down` set (a client that repeats
downs while a key is held is recognised only after its first up); that clearing the overrides from inside the
button's own click is allowed; that `GetBindingAction(key)` without the second argument reads the saved binding.
LK13 (both keys open at the character's zone; the other key closes) is the owner's call and unchanged.

## Lines for CHANGELOG.md (`## [Unreleased]`, Added)

- The map key and the quest log key can open Candle's window: `/candle keys quest | map | both | off`, off by
  default. Each key the game has on its "toggle quest log" / "toggle world map" commands gets an override of
  Candle's (your saved bindings are untouched; off gives them back at once); Shift + the key opens the game's own
  window when that combination is free. Set only out of combat; given back in battlegrounds and arenas.
  `/candle keys status` reports what the client answered. New file `Keys.lua`: restart the game.

## Lines for PLAN.md section 7

- **KEYS built (2026-11-19, wave A, off-game only, NOT seen in game; new `.toc` file `Keys.lua`, restart).**
  `settings.keys = { quest, map }` (off by default), `/candle keys quest | map [on|off] | both | off | status`. A
  hidden button `KoboldsCandleKeyButton`; `SetOverrideBindingClick(button, false, key, name, "quest" | "map")` for
  every key of `TOGGLEQUESTLOG` / `TOGGLEWORLDMAP`; Shift + key = `SetOverrideBinding` to the game's own command
  when `GetBindingAction(shiftKey, true)` is empty. Set out of combat only (held to `PLAYER_REGEN_ENABLED`),
  cleared in `pvp` / `arena` instances, re-read on `UPDATE_BINDINGS`. Both keys open the window at the
  character's zone (`state:zoneEvent()` then `Window.toggle(true)`); the quest key goes back to the list; the
  same key closes. `tests/lua/keys_mock.lua` (204 checks). `/candle keys status` is the first probe of every
  binding call on Forever.

## For the owner to check in game (in this order)

1. `/candle keys status` with the switches off: are all eight calls "yes"? Are your map and quest log keys
   listed under the right command (M and L, or what you use)? Any event refused?
2. `/candle keys both`: the chat says "press M once to confirm" and whether SHIFT-M opens the game's map. Then
   `/candle keys status`: does each key read back `CLICK KoboldsCandleKeyButton:...`? What does "GetBindingKey
   with ours set answers" say (whether overrides count)? Was Shift taken? Both keys "Not confirmed yet"?
3. Press the map key and the quest log key once each: does Candle's window open at your zone, and close on a
   second press? `status`: both "Confirmed"? One down and one up per press, or only one of them? If a key does
   nothing and stays "Not confirmed yet": Shift + key, the micro button or `/candle keys off`, and tell me. Any
   "action blocked" message?
4. HOLD the map key for two seconds, then let go: the window opens once and stays open ("repeats while held" in
   the status says whether the client repeats the click).
5. Shift + the key: does the game's own map / quest log open? Then bind Shift + M to something in the game's key
   bindings: does it do what you bound (Candle drops its own Shift + M)?
6. Enter combat, press the key: does Candle's window still open? Type `/candle keys off` in combat: the reply and
   the status say "every key goes back to the game" when combat ends, and the keys come back after the fight.
7. Change a key binding in the game's key bindings window: is the new key Candle's afterwards and the old one free?
   Log out and in with the keys on: are they Candle's at once (if not, `/candle keys status`)?
8. In a battleground or arena: does the key open the game's map there, and Candle's again after leaving?
9. With EllesmereUI (or another addon that sets overrides) running: does it take the keys back? Each key's line
   reads what the key does at that moment ("was Candle's ..., now does: ..."). After a minute, does "last applied
   ... (N times)" stand still, with no "stopped answering binding changes"? Controller mode: what does the key do?
10. Only if something went wrong: a chat line "Candle gave the ... key back to the game: ..." means a press did not
   open or close the window; copy it to me.
11. Not built: an instance without a Candle map does not step aside (only battlegrounds and arenas do; section 6
   mentions both).

## Needed from files I do not own

- `Window.openHere` (wave A merge) is used. It still paints twice for the quest key with a page open
  (`toggle(true)` paints, then `st:back()` repaints; review LK14 a): calling `st:back()` before `Win.toggle(true)`
  in `Window.openHere` would paint once. `Window.lua` is not mine.
- Merge: `KoboldsCandle.toc` and `tests/lua/toc_mock.lua` will meet MAPS (removes `WorldPanel.lua`) and TIPS (adds
  `Tips.lua`): the file count line in `toc_mock.lua` ends at 33 (33 - 1 + 1 + 1), and the `NS.<module>` list there
  gained `"Keys"` on the line that also names `"WorldPanel"`.
- `CLAUDE.md` "The `.toc` lists 33 files" and its file list should name `Keys.lua` (`/candle keys`).

## The wiki key (M1-096, 2026-12-15; off-game only)

`Bindings.xml` has a second binding, `KOBOLDSCANDLE_WIKI`, under the same "Kobold's Candle" header, named
`BINDING_NAME_KOBOLDSCANDLE_WIKI` = "Open wiki page for what is under the mouse" (`Keys.lua`). It has **no default key**:
the player sets one in the game's Key Bindings. Its function `KoboldsCandle_WikiUnderMouse()` calls
`NS.WikiMenu.underMouse()` (guarded): what is under the mouse, in this order, a frame of ours carrying a subject
(`WikiMenu.tag`), the game's tooltip (`GetItem`, `GetUnit` + `UnitGUID`, read only), the mouseover unit's GUID; then
its page opens through `NS.Hub.go` (the window opens if closed). Nothing: one chat line, "Nothing under the mouse that
Candle has a page for." It is a key the player presses: it acts on nothing in the game (noauto_test, actions_mock).
Probes, the checklist and the rest: `notes/wiki-menu.md`.
