# Recording the walk of an escort quest (ticket P2-047, 2026-11-24)

**REMOVED by M1-055 (2026-12-13):** Candle's walk recorder (the Trails part of `Collect.lua`, its words and `tests/lua/trail_mock.lua`) is gone; Kobold DB's own collector records escort walks. The paths drawn from the data (`notes/escort.md`) stay, and walks already saved under `collect.trails` stay in the file because the workshop's import reads them. This note stays as the record.

The escort paths on the map are the original game's (`notes/escort.md`). That data knows none of Forever's 14 new
escort quests and misses 8 old ones. The owner ruled (decision P2-032-D1): a new escort gets a rough path after
someone has done the quest once. This is the recorder, the import and the drawing of such a path.
**Off-game tests only: nothing here has been seen in game, and no real trail exists yet.**
No new `.toc` file: `/reload` is enough for Candle. The Kobold DB folders need reinstalling only after an import.

## What it records

An addon cannot read where the escorted person is. **The trail is where the player stood** while the quest ran.
It is a rough path: the player fights, runs ahead and wanders.

| | |
|---|---|
| Which quests | An escort by Candle's own text rule (the quest's text or an objective's text says "escort": the shipped data's, or what the game itself showed of the quest), for which the data addon has no path (`DB.escortRoute(id)` is nil) |
| Starts | At `QUEST_ACCEPTED`, in this session. A quest that was already in the log at log in or after a `/reload` is never recorded: nobody knows how far its walk has gone |
| Rate | One look every 3 seconds. A point is kept only when the player moved 5 yards from the last point kept (0.1 of a map unit when the data addon cannot give yards) |
| Not recorded | While dead or a ghost, on a flight, or where the game gives no position (inside most dungeons) |
| Cap | 400 points. When reached, every second point is dropped and the spacing doubles (10 yards, then 20), so the whole walk stays in, start to end |
| Stops and saves | When the game says the quest's objectives are done (`C_QuestLog.ReadyForTurnIn` / `IsComplete`), seen at the next look, so at most 3 seconds late. Also when it is handed in between two looks |
| Stops and saves nothing | The quest failed (`C_QuestLog.IsFailed`); it left the log without being done (abandoned); it is still not done after 30 minutes; fewer than 5 points; a `/reload`, log out or crash in the middle (the trail is only in memory until the quest is done); a client that cannot say how a quest stands; no timer on the client |
| Nothing left running | The 3 second timer is set again only while a trail runs. No per-frame work, no new event: it rides on the collector's existing `QUEST_ACCEPTED` and `QUEST_TURNED_IN` |

**"Running" and "just in the log".** Candle cannot see the escorted person start walking. It takes "accepted just
now" as the start, because for an escort accepting is what starts the walk, and it takes "the objectives are done"
as the end. If the player accepts and then stands about before the person moves, those points are on the trail
too; if the person never moves, the run ends by one of the "saves nothing" rules.

A quest taken again after a failure starts a fresh trail. The newest finished run of a quest replaces an older one.

## What is saved (PLAN.md 3.6)

```lua
collect.trails[questId] = "build;day;seconds;uiMapID;x,y;x,y;...;uiMapID;x,y;..."
-- for example  "71037;20416;185;1411;50,50;50.2,50.1;50.4,50.3;..."
```

A field with a comma is a point (percent of that map, 2 decimals); a field without one names the map of the points
after it. `build` is the client build (may be empty), `day` is the day number (not the time of day), `seconds` is
how long the run took. **Digits, dots, commas and semicolons only: no character name, no realm, no GUID.** At most
100 quests. A saved value that is not exactly this is dropped when the saved file is read.

`/candle collect` has a line "Escort walks recorded", which also says when a walk is being recorded right now
(with `/candle collect chat on`, a chat line at the start, at the end, and when a run is not kept).

## Where the code is

| Part | File |
|---|---|
| The game's answers | `Game.lua`: `Game.questRun(id)` ("active", "ready", "failed", "gone", nil = cannot say), `Game.away()` (dead, ghost, on a flight). Reading only |
| The recorder | `Collect.lua`, section "Trails": `trailStart`, `trailTick`, `trailPoint`, `trailSave`; `Collect.trailing()`, `Collect.isEscort(id)`. The position is the collector's own `where()` (a cave map is replaced by its zone when the zone gives a position) |
| The import | `kobold-db/build/quests/import_collected.py` -> `collected/trails.json` (numbers only; the newest run wins) |
| Shipping | `kobold-db/build/quests/escorts.py`: `recorded_routes` (`kobold-db/notes/escort-routes.md`, "Recorded trails"). Only for a quest with no cmangos route; filed as our own reading in WoW Forever |
| Drawing | `Marks.lua`: the route and its end spot carry `recorded = true`; drawn by the same code as every other path. `Marks.ROUTE_NOTE_RECORDED` is the hover's last line, `Labels.ESCORT_PATH_RECORDED` the Escort label's |

What a player sees for a recorded path: the same dotted line and end badge. The badge's hover ends with "The path
was recorded in Forever: one player's own walk, so it is rough." and the Escort label on the quest page says the
same, instead of "the original game's path".

## Tests and the picture

- `tests/lua/trail_mock.lua` (60 checks): a run from accept to done, the rate, dead / flight / no position, the
  saved string, no name in it, no timer left; failed, abandoned, timed out, too short, reloaded, handed in between
  looks, a client that cannot say; which quests are recorded; the cap, two maps, map units; healing.
- `tests/lua/escort_mock.lua` (78 checks, 17 new): a made-up recorded path draws on both maps and its hover and
  label say recorded in Forever.
- `kobold-db/tests/test_kdb_trails.py` (44 checks) and `tests/lua/kdb_trail_test.lua` (37): the chain from a
  made-up saved file to the addon's reader.
- Scene `escort-recorded` (`python tools/picture.py escort-recorded`): a made-up path in Durotar.

## Assumed, not seen in game

- That `QUEST_ACCEPTED` fires for these quests and that `C_QuestLog.IsComplete` / `ReadyForTurnIn` turn true when
  the escort ends, not only at the turn-in. If the game never says "done", nothing is saved.
- That accepting is what starts the walk for Forever's new escorts.
- That the player keeps close enough to the escorted person for the trail to be a fair path.
- That `C_Map.GetPlayerMapPosition` answers in these places (some of the new quests are in caves: no position
  there means no points there).
- That `UnitIsDeadOrGhost` answers on Forever (if not, a corpse run would be on the trail).
- The text rule: a new escort whose text never says "escort" is not recorded.

## For the owner in game

1. Install Candle and `/reload` (no new file). With a Horde character of level 36 to 38 the easiest is **Lost in
   the Shadows** (99123): Durotar, Kolkar Crag, level 8, from Pal'juh, no quest needed first, any Horde race. If
   that character has done it: **The Longwalkers** (98430, Mulgore, Palemane Rock, level 8) or **Seeking Refuge**
   (99144, Tirisfal Glades, level 7, orc or undead only).
2. Optional: `/candle collect chat on` first, to see "recording the walk of quest 99123" when you accept it.
3. Accept it and walk with the person to the end. Stay close; do not run ahead.
4. When the quest says complete, `/candle collect` should count one under "Escort walks recorded".
5. Log out (or `/reload`): the game writes the saved file only then.
6. In the workshop: `python build/saved_copy.py`, then `python build/quests/import_collected.py <the copy>`, then
   `python build.py --test`. Install the rebuilt `KoboldDB_Quests` folder, `/reload`, open the quest in Candle:
   the dotted path should show.
