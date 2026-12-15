# Escort routes: where the path could come from (research, 2026-11-21)

Stage D item ESCORT (`notes/wave-c-d-plan.md` section 4). Read-only research; nothing is built.
The owner's wish (2026-11-19): "active escort quest path/progress".

## Answer: partly

| Source | Escort routes? |
|---|---|
| QuestieDB / Questie (what Candle ships from) | No. It has where an escort starts (the NPC's spawn) and where it ends (`triggerEnd`, one point), not the route. Its 463 NPCs with `waypoints` are patrols; of 16 well-known escort NPCs checked, 13 have none and 3 have only an idle or caravan patrol |
| The client's tables (`kobold-db/sources/dbc`, 53 CSVs) | No. No creature path table |
| **cmangos classic-db** (`script_waypoint`, and six named paths in `waypoint_path`) | **Yes, for original-game escorts**: 33 of the 39 original quests the data marks as escorts by their text, plus about nine escort-like quests the text match misses. 0 of the 13 new in Forever |

- cmangos classic-db is stated as GPL v3 (its `LICENSE.md` and README; the README also says it "contains
  copyrighted materials that are not part of the GPL v3": read both files directly before relying on it). A copy
  is already on this machine in the Shiny workshop (`forever-profit-ledger/.../ext/cdb/Full_DB/`), not in
  `kobold-db/sources`.
- Its coordinates are world yards; the workshop's own conversion (`build/client/dbc_read.py`, class `Regions`)
  puts them on the zone map. Checked on four routes: the last point lands on Questie's own end point each time
  (Gilthares 62.29, 39.08 against 62.27, 39.09; Keeshan, the Defias Traitor and Kaya as close).
- The storage and the drawing already exist: the workshop keeps NPC paths (`spawn` table, `place = "path"`),
  `DB.npc().paths` returns them and `CandleMap.lua` `routeOf` draws segments. Only the source is missing.

## The data step, if wanted

1. cmangos classic-db as a pinned source (`setup_sources.py`, `NOTICE.md` credit with its commit).
2. A producer: for each quest-starting NPC with a `script_waypoint` path (or a hand-listed `waypoint_path`),
   points in order, the continent from `creature.map`, converted with `Regions`.
3. Stored per QUEST (a route belongs to a quest; one NPC can start two): a small `quest_route` table.
4. Shipped, and read through `DB.lua` (`DB.escortRoute(questId)`); drawn with the existing route drawing.
5. Tests: the last point within about one map unit of the quest's `triggerEnd`; the first near the NPC's spawn.

## What cannot be covered

- Every escort quest new in Forever (13 by text, likely more): no emulator data can hold them.
- "Follow me" escorts with no fixed route (Shay Leafrunner, Tooga, Kerlonian Evershade, Mist, Kernobee).
- Escorts inside dungeons, unless the points land on Candle's dungeon maps (not tested; the client has no map
  assignment for instances).
- Any original route Forever changed: the data is a reconstruction of patch 1.12, not Forever's.
- **Progress along the path**: the escorted NPC's position cannot be read by an addon (only the player's and
  group members').

## The other way: record it in game

The only possible source for Forever's new escorts: while an escort quest is active, sample the PLAYER's own map
position every second or so until the quest completes or fails, and save the trail by quest id. It approximates
the route (with noise from fights), exists only after someone has done the quest once, and would come in through
the collector like other readings.

## Not confirmed

That Forever walks the same routes as the 1.12 reconstruction (four end points match, which is suggestive only);
the exact licence wording; the true number of escort quests (52 by a text match, which misses some); whether
every scripted escort NPC has a row giving its continent.
