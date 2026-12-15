# "Getting there" (`Travel.lua`, ticket P2-035, 2026-11-22)

A line of words that says how to reach a place: the flight to take, then the walk. **Words only: nothing is drawn
on any map, no arrow, no route line.** Off-game tests only: nothing here has been seen in game. One new `.toc`
file (`Travel.lua`, after `Marks.lua`): restart the game.

## Where it shows

- **A quest's page** (`Box.boxBlocks`, through `Box.thereLine`): one small grey line under the place the player
  goes to next. Before the quest is taken that is the first giver with a place, under "Starts at". While the quest
  is in the log it is the first turn-in with a place, under "Turn in". A done quest has no line. The block is
  `{ kind = "note", there = true, text }`: the page draws it as any other note.
- **A person** in the Search view (`SearchView.thereText`): when the person is unfolded, the line is the first row
  under the name (`{ kind = "source", there = true }`).

## What it says

| Case | Text |
|---|---|
| No flight map read for this character yet | `Getting there: open a flight map at a flight master once, so Candle knows your flight points.` |
| Points known, none on the place's continent | `Getting there: you know no flight point on Kalimdor yet.` |
| A known flight gets closer | `Getting there: fly from Undercity, Tirisfal to The Sepulcher, Silverpine Forest, then walk north, about 900 yards.` |
| The place is next to the flight master (under 60 yards) | `Getting there: fly to Crossroads, The Barrens; it is a few steps from the flight master.` |
| Where the character stands is not known (another character's view, inside a dungeon) | `Getting there: fly to Camp Taurajo, The Barrens, then walk south-west, about 550 yards.` |
| The character is on the other continent | `Getting there: it is on Kalimdor. Fly to Camp Taurajo, The Barrens, then walk ...` |
| Walking from here is no longer than walking to and from the flight points | `Getting there: walk east, about 1,650 yards. No flight you know gets you closer.` |
| The place has no position on the world (a dungeon map, "place not known"), or the data addon has no routes | no line |

## How it is worked out

- **Known flight points** are `env.taxi`, a copy of `chars[<character>].taxi` made by `Game.lua`. That set is filled
  only while a flight map is open at a flight master (`Collect.readTaxi(true)` on `TAXIMAP_OPENED`), with the nodes
  `C_TaxiMap.GetAllTaxiNodes` gives the state Current or Reachable. A point once read stays known. `Game.noteTaxi`
  makes a new env when it adds a point, so an open page gets the new line.
- **The rule changed with this ticket.** Until now a node also counted as known when `GetTaxiNodesForMap` said
  `isUndiscovered == false`. PLAN.md section 7 (U5) records that Forever says that of every node, and the owner's
  saved file of 2026-11-22 shows the result: one Horde character's set held 38 nodes, 15 of them Alliance only.
  So: that test is gone from the collector; a set read by the new rule carries `chars[...].taxiBy = "state"`;
  a set without the mark is left out of `env.taxi` (the line shows the hint) and is emptied by the first read at
  a flight master under the new rule. Since the review fix of 2026-11-24 `People.lua` (the flight masters on
  Candle's map) follows the same rule: it reads only a set marked `taxiBy = "state"`, this character's and another
  character's of the same side alike, so an old set is no longer shown as "you know this flight point".
- **A second guard**: a point the client's table gives to the other faction alone is never used, whatever the
  saved set says.
- **Only known points are ever named.** `tests/lua/travel_test.lua` checks every line against every flight point
  name in the data.
- **Where the character stands** is `env.spot()` (`Game.spot`: `C_Map.GetBestMapForUnit` and
  `C_Map.GetPlayerMapPosition`, guarded), asked when the line is written. The line is not rewritten as the character
  walks: it is as fresh as the page's last repaint.
- **Places become yards** through the data addon's map rectangles (`DB.mapWorld`: the client's `UiMapAssignment`).
  Lengths are straight lines, rounded (to 10 under 200 yards, else to 50). The direction is one of eight compass
  words.
- **Which flight.** `from` is the known point nearest the character. `to` is the known point nearest the place among
  those the client's flight legs (`DB.flightRoutes`, the client's `TaxiPath`) reach from `from` passing only through
  known points. If walking to `from` plus walking from `to` is not shorter than walking straight, the line says to
  walk. The stops on the way are not named: which legs the game chains is its own choice, and the recorded flights
  of other players are neither always the fewest legs, the cheapest nor the shortest.

## Assumed, not seen in game

- That a flight goes only through points the character knows (true of the original game; not recorded for
  Forever). If it is wrong, the line names a farther known point than it had to, never an unknown one.
- **That the flight map's `state` is filled on Forever and that Current / Reachable mean "this character knows
  it".** This is the one thing the whole line rests on. If Forever gives no state, nothing is ever saved as known
  and the hint stays; if it gives Reachable for points the character has not learned, the line would name them.
  The owner checks it at a flight master: the points the line names must be points he has.
- That `C_Map.GetPlayerMapPosition` gives a position on the map `GetBestMapForUnit` names (the collector already
  relies on it).
- The fare is in the data (`cost`) and is not shown: it depends on reputation (10% off was seen by other players
  at Honored and Revered).
- No boats, zeppelins or the tram: the line does not say how to change continent (PLAN.md M9's zone graph is not
  built).
- A person's line in the Search view is one row high: in a narrow window a long line may be cut at the right edge.

## Tests and pictures

`tests/lua/travel_test.lua` (82 checks, on the real flight data), `tests/lua/game_mock.lua` (`env.taxi`,
`Game.spot`, the unmarked set), `tests/lua/collect_mock.lua` (known only by the flight map's state),
`tests/lua/toc_mock.lua` (48 files, the order). Scenes: `there-quest`, `there-none`, `there-person`
(`python tools/picture.py there-quest`).
