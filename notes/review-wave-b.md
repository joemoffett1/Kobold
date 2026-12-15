# Wave B: the review of the merged tree (2026-11-20)

Three read-only reviewers on the merged tree (45 test files passing). No finding makes an error in a handler that
runs all the time; the geometry of the minimap marks and of the layers was checked and is right. Findings are
numbered per group; "C" = confirmed (read fully or reproduced on the stand-in), "P" = plausible.

## W: the window (`Window.lua`, `CandleMap.lua`, `State.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| W1 | high | C | `Window.lua` `Win.onView`, `how == "map"` sets `w.mapZone = false`: after a right click up to the map above (Durotar -> Kalimdor), the next game event (`later()` marks every scope; `placeMap` sees `w.mapZone ~= want`) calls `m:Show(st.zone)` and the map jumps back about 0.3 s later. Same after a right click on a dungeon map. The breadcrumb's own "up" link does not clear `mapZone` and stays put, as the base did for a right click. |
| W2 | med | C | Zoom and pan survive close and open: the view is reset only when `Show` gets another map; a fresh open in the same zone never calls `Show`, and nothing in `toggle` / `showWindow` / `State:fresh` resets it. The owner's rule: every open is fresh (his zone, whole map). |
| W3 | med | P | `CandleMap.lua`: a press that never gets its `OnMouseUp` (the window hidden with the button held) leaves `m.press` set; on reopen the map follows the cursor with no button held and the next click is swallowed. Clear the press on hide and when the canvas is next entered without the button. |
| W4 | med | C | `state.instance` outlives the dungeon when the window is opened with `keep` (`/candle look quest N`, a mark clicked on the game's map): the old dungeon's map with the quest page, no marks, and later events do not fix it. Only `fresh()`, a zone change other than a follow, and `applyInstance` clear it. |
| W5 | low | C | `CandleMap.lua` `release`: any button's release clears the left press (a right click during a left drag stops the drag; the later left release is then a plain click). |
| W6 | low | C | The canvas takes the wheel always: on a map with no picture it is swallowed and does nothing; with the zone picker or the Marks menu open, a wheel outside the popup zooms the map behind it. |
| W7 | low | C | `CursorAt` / `Win.placeCoords`: "Cursor x, y" shows while the cursor is on the picker, the Marks menu, a chip or another window over the map (worked out from the cursor alone, not from `m.over`). |
| W8 | low | P | `makeHolder`: `o.marksLevel` is an absolute frame level captured once at build; a layer registered after a click raised the toplevel window may land under the marks. `mapLayer` called again for a key with another `level` never re-levels the holder. |
| W9 | low | C | Per-frame work while dragging: `placeCanvas` makes a new insets table; `cullFrames` calls `View()` (a new table, two `Map.fit`s) once per pin; `panMoved` builds two more `View()` tables and a new ctx and closure and runs every layer's `place`. No leak. |
| W10 | low | P | `statusLines`: `" at " .. sx .. ", " .. sy` raises when `candleWin.y` was dropped by the typed reader; `/candle view` then prints nothing. |

## K: keys, the game's map button, tooltips, the planning edits

| # | Sev | | Finding |
|---|---|---|---|
| K1 | med | C | `/candle reset` (`Core.lua`) replaces `db.settings` but nothing calls `Keys.apply`: M and L still open Candle while the status says off, until a reload. (Wave A behaviour.) |
| K2 | med | P | `WM.openGame` runs `ToggleWorldMap()` from addon code: the map's show path runs tainted; possible "Interface action failed because of an addon" in a later fight. Cannot be settled off-game. If `InputUtil.IsGamepadUIEnabled` is missing, controller mode is not refused. |
| K3 | low | C | The button goes past the letter of two written rules (`CLAUDE.md`: "On the game's frames only: read, create children of ours, hook"; `Keys.lua`'s header: "Candle calls nothing of the game's to open or close the game's windows"). `noauto_test.lua` has no rule for `ToggleWorldMap` / `ShowUIPanel`. **The owner decides** (keep and reword, or drop the button). |
| K4 | low | P | "Free" is read with overrides at apply time, but the change detector reads saved bindings only: another addon's later override on Candle's way-back combination is not noticed until another re-apply. |
| K5 | low | C | A rebind made in combat takes effect when combat ends (inherent to the no-combat rule). Leave; say so in the notes. |
| K6 | low | C | `Keys.lua`: `view.reason` is overwritten by every apply, including one that was held or did nothing; the status prints it as why the keys were last SET. |
| K7 | low | C | `guessWhich()` gives "map" for every odd button name whenever the map key is Candle's: a client that sends its own name for the quest log key loses "the quest key shows the list first" and confirms the wrong key. |
| K8 | low | C | `Tips.lua` `objectIdOf` -> `keysOf`: on every object tooltip without an id (the normal case) up to 40 keys are walked, a string built per key, sorted and joined, for the diagnosis only. Do it only for the tooltips whose record is kept (the ring of 3), or only when the first line differs from the last one recorded. `said` (distinct error texts) is the one unbounded table: cap it. |
| K9 | low | C | `Tips.lua`: `refresh` sets `index = nil` whenever there is no env, so the "no character data" counter can never count; a missing env is reported as "no index yet". |
| K10 | low | C | `TipIndex.fold` strips `|cXXXXXXXX`, `|r`, `|T..|t` only: `|cnNAME:` colours, `|A..|a` atlas escapes and non-breaking spaces stay, and "||r" loses its "|r". Fails towards no match. |
| K11 | low | P | `Tips.lua` "already there" falls back to `n == rec.n` when the line text cannot be read: Candle's line can be missing on a different tooltip with the same line count. |
| K12 | low | C | `Core.lua` recorder: a run that prints nothing leaves the previous run's lines and time under that key. A line's length is not capped. |

## M: the new map files (`People.lua`, `MiniMarks.lua`, `Dungeon.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| M1 | med | C | `MiniMarks.lua`: with the minimap set to rotate, marks are re-placed once every 0.2 s, so they trail the turning minimap in steps (up to about 36 degrees on a keyboard turn). While rotate is on and the facing changed, re-place every frame (positions only). Also: rotate on but `GetPlayerFacing` giving no number draws marks north-up on a turned minimap and the status does not say so. |
| M2 | med | P | `People.lua` `poiCoords` tries only the global `GetPOITextureCoords`; modern clients keep it at `C_Minimap.GetPOITextureCoords`. Try both. |
| M3 | med | P | `MiniMarks.lua`: the indoor radius table is chosen from `IsIndoors()`, not from the minimap's own indoor state; where they disagree every mark is at the wrong distance (factor 1.56), and `/candle mini radius` cannot fix it because the override uses the same choice. Let the owner force indoor / outdoor and say in the status which was used and why. |
| M4 | low-med | C | `People.lua`: the other faction's flight masters are filtered only when the client has `Enum.FlightPathFaction` and lists the node live. `collect.taxi` is account-wide with no side. Without the Enum, a Horde character sees Alliance flight masters as dim "not learned". Use what else is known (the data's side where there is one; nodes a character of this side has learned) and leave out a recorded node whose side cannot be told unless it is learned by this character. |
| M5 | low | C | `People.lua` `mergeFlight` sorts unlearned first and `place` stops at the cap of 60 in that order: past the cap the nodes cut are the ones the character knows. Drawing order among frames of one level is not creation order. |
| M6 | low | C | `People.lua` `place` calls `dress` for every item on every place (texture, atlas, coords, size, colour) though only the position changed; while dragging that is every frame for four layers. The group ticker rebuilds every member's item, tip rows and strings 5 times a second while nobody moves (about 2,000 tables a second in a 40-man raid). Dress on change only; rebuild a member only when what is shown changed. |
| M7 | low | C | `MiniMarks.lua`: an idle look allocates about 2.5 KB (pcall result tables, closures, key concats), 5 times a second. In an instance / no data / no position every tick runs `hideAll` over the pool and makes a new `MM.view`. Do nothing on a tick whose state equals the last one's. |
| M8 | low | C | `MiniMarks.lua`: with the minimap hidden the look returns without touching `MM.view`; `/candle mini status` then prints the last visible counts and never says "the minimap is hidden" (`stats.why` is not printed). |
| M9 | low | C | `Dungeon.lua`: `watch on` appends to the saved list without clearing; "Do sub-zone names change as you move? Yes: N names over M zone events" counts earlier sessions and other dungeons. Mark where this session (and this instance) starts and count from there. |
| M10 | low | P | `Dungeon.lua`: the probe builds the world vector as `(up[2], up[1])`; under the convention `MiniMarks.lua` assumes that is swapped. Record BOTH orders' answers and say which gave a point inside 0..1. |
| M11 | low | P | `MiniMarks.lua` / `People.lua`: a frame is created before its parts; if `Skin.mark` / `Skin.badge` raises or `CreateTexture` fails the frame is never pooled and another is made on each later look. Pool it first, or give up for the session after the first failure. |
| M12 | low | C | `People.lua`: the hover-only frames take mouse motion: a party dot over a quest mark shows the member's text and the mark gets no `OnEnter`; over any people frame the map canvas gets `OnLeave`, so the zone highlight drops. Add the member's line to nothing of the mark's; instead make the hover area small, and for flight / place icons under the marks let the mark win. |
