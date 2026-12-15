# Pins and the game's own map pin (S27, M1-085, 2026-12-14)

Not seen in game. Off-game tests only.

## What was wrong

`Pins.lua` puts Candle's pins on the game's world map as frames of ours on its canvas. Until S27, when placing them
raised an error, a local `waypoint(p)` set the game's own user waypoint (`C_Map.SetUserWaypoint`) to the newest pin.
It was called from two places, and neither is a press of a control that says "set the game's map pin":

| Path to `waypoint()` (before S27) | What starts it | A click of the player's? |
|---|---|---|
| `fail()` <- `Pins.worldRefresh()` | the game's map opening (`HookScript(WorldMapFrame, "OnShow")`) | no |
| same | the game's map changing zone or level (`hooksecurefunc(WorldMapFrame, "OnMapChanged")`) | no |
| same | `changed()`, after `Pins.add` / `remove` / `clear` | a press of "Pin on map", "Remove pin", "Clear pins" or `/candle pins clear`, none of which names the game's pin |
| same | `/candle pins world on|off`, `/candle pins art` | typed, but not "set the game's pin" |
| `Pins.worldRefresh()` with `world.failed` set | every one of the above, for the rest of the session: every map open and every zone change set the waypoint again | no |

Login (`NS.onStart`) and `ADDON_LOADED` ("Blizzard_WorldMap") only hook the map; they never refreshed. No file in
`KoboldsCandle/` other than `Pins.lua` named the waypoint, cleared it (`ClearUserWaypoint` was never called) or
super-tracked anything.

## What it does now

- `waypoint()` is gone. No file of the addon names `SetUserWaypoint`, `ClearUserWaypoint`, `UiMapPoint`,
  `C_SuperTrack` or `SetSuperTrackedUserWaypoint` in its code. Candle neither sets nor clears the game's pin, so a pin
  the player set themselves is never touched.
- When placing fails: our frames on the game's map are hidden, the failure is kept for the session, and one chat line
  says so, once: "Candle could not put its pins on the game's world map; they show on Candle's own map. /candle pins
  world on tries again." (`Pins.FAILED_LINE`). Later refreshes say nothing and try nothing.
- `/candle pins world on`, typed by the player, clears the failure and tries again (one line more if it fails again).
- The pins' list says "Candle's map only (could not put them on the game's map)"; `/candle pins` adds "Candle could
  not put them on the game's map; they show on Candle's map (/candle pins world on tries again)", and with no pins
  its help says "now on (failed this session)". (Not "refused": `fail()` catches any error in placing, ours too, and
  whether the game ever refuses frames on its canvas is not known; review S27, SF4.)

What the player loses: after a failure, the newest pin no longer shows as the game's own pin (its single map pin).
The pins still show on Candle's own map, as before.

**No click path is kept.** Whether a control of Candle's may set the game's pin is the owner's question (M1-079-D1,
the gap list's Q10). If he says yes, that control's click is the only place it may be called, it must clear only a
pin Candle set on such a click, and `tests/lua/pinsworld_mock.lua` section 4 has to change with it.

## What PLAN.md records, and what is assumed

- Recorded (PLAN 2.3): `C_Map.SetUserWaypoint` and `ClearUserWaypoint` are in Forever's client. Frames of ours
  parented to the game's map canvas sit where x / 100 x width says (PLAN 7, seen with the marks, 2026-11-19).
- The owner's decision (PLAN 1): "No automation (no auto accept, turn in, track, or waypoint)".
- PLAN's M5 ("The map") still says to fall back to `C_Map.SetUserWaypoint` when placing fails; that line is
  overruled by the rule above and by this slice.
- Not known: whether placing on the canvas ever fails on Forever (it has not been reported); U9 (taint) is open for
  pins. The failure is simulated in the tests by a canvas whose `GetWidth` raises.

## Tests

`tests/lua/pinsworld_mock.lua`: the whole `.toc` loaded, Candle's window and the pins' panel open; placing failing,
then every registered event, every slash word, 400 s of timers and OnUpdate, every hover, every OnClick / OnMouseDown /
OnMouseUp of every frame (left and right; no click path is kept), the map's hooks and scripts, a second login, zone
changes and the pin calls: the waypoint and every `C_SuperTrack` call untouched, the line said once; the same with
placing working; the retry by `/candle pins world on`; and no file naming the calls.

`tests/lua/actions_mock.lua` records the waypoint, `UiMapPoint` and every `C_SuperTrack` call in its sweep too.
`tests/lua/noauto_test.lua` (since the S27 review, SF1): rule 1 names `SetUserWaypoint`, `ClearUserWaypoint`,
`SetSuperTrackedUserWaypoint`, `C_SuperTrack` and `UiMapPoint`; rule 8 fails a name built with `..` from
`Waypoint`, `SuperTrack` or `UiMapPoint`, and a `C_Map[...]` / `rawget(C_Map, ...)` lookup unless the key is a
getter's plain string (Get / Is / Has / Can). Not seen: a name built with `string.format` or `table.concat`, a
local alias of `C_Map` indexed by a computed key (the rule test's documented limit; the runtime sweeps cover what runs).
