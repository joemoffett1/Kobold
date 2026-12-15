# Wave B, builder PEOPLE: hand-back (2026-11-20)

Copy: `../_agents/b/people/kebolds-candle`. Off-game tests only: **nothing here has been seen in
game**. Details: `notes/people.md`.

## What was built

`KoboldsCandle/People.lua` (`NS.People`): party and raid members, spirit healers (while dead), flight masters, and
towns / dungeon entrances on Candle's own map, as four layers of the window's layer host (`NS.Window.mapLayer`, keys
`people.group`, `people.graves`, `people.flight`, `people.places`). The host is MAPWIN's and is NOT in this copy: at run
time People.lua then draws nothing and says so; the tests and pictures use a stand-in host (`tests/lua/people_host.lua`).

- **Members**: a class coloured dot per member on the map shown (`C_Map.GetPlayerMapPosition(map, "partyN" /
  "raidN")`, the character left out of a raid's units), the game's blip atlas tinted when the client has one, else our
  dot; hover: name in class colour, level and class, Offline / Dead, party or raid. Placed at most 5 times a second
  while the window is shown and someone is in the group, and on the roster events; nothing out of a group.
- **Spirit healers** only while dead (`C_DeathInfo.GetGraveyardsForMap`), with the POI sheet picture when the client
  gives `GetPOITextureCoords`, else a pale blue dot.
- **Flight masters**: the client's nodes for the map shown (`C_TaxiMap.GetTaxiNodesForMap`), the collector's recorded
  nodes (`collect.taxi`), the shipped ones if `DB.flightPoints` ever exists (not today); the character's known ones
  (`chars[...].taxi`) at full strength on top, the rest at 45%; the other side's left out only through the client's
  `Enum.FlightPathFaction`.
- **Towns and entrances**: the client's area POIs (own atlas, else texture index on the POI sheet, else our dot, name
  and description on hover) and the data's dungeon / raid entrances where no POI of that name is near.
- **Switches** (own, not the Marks menu: section "Needed from files I do not own"): `settings.people.{on, group,
  graves, flight, places}` through `NS.rdBool`; `NS.People.layers()`, `setLayer(key, on)`, `on()`, `setOn(v)`,
  `listen(fn)`, `LAYERS`. Defaults all on.
- **Commands**: `/candle people` / `/candle people status` (per layer: switch, call, exists, last answer, drawn,
  placed, art; then the probes, every atlas found or missing, every event registered or refused), `/candle people
  on|off`, `/candle people group|flight|places|graves on|off`.
- No arrow, no line, no click script; every frame hover only (clicks fall through to the marks) or, on a client
  without `SetMouseClickEnabled`, no mouse at all. Every game call behind `type()` / `pcall`.

## Files

Added:
- `KoboldsCandle/People.lua` (1,060 lines)
- `tests/lua/people_mock.lua` (136 checks)
- `tests/lua/people_host.lua` (the stand-in layer host; not a test file by name)
- `notes/people.md`, `notes/wave-b-people.md` (this file)

Changed:
- `KoboldsCandle/KoboldsCandle.toc`: `People.lua` as the last file line; the header gains
  `#  16. People.lua          party and raid members, flight masters, towns, spirit healers on Candle's map (/candle people)`
  and `# 36 files.` becomes `# 37 files.`
- `tests/lua/toc_mock.lua`: `ok(#files == 36 ...)` becomes 37, and one line added after it:
  `before("Window.lua", "People.lua"); before("Skin.lua", "People.lua"); ok(at["People.lua"] ~= nil, "the .toc lists People.lua")`
- `tests/lua/picture_scenes.lua`: the block "PEOPLE (wave B ...)" with scenes `candle-people` and `candle-people-dead`,
  inserted right after the `candle-corpse` scene.
- `KoboldsCandle/Skin.lua`: **not changed** (People.lua uses `Skin.atlasOk`, `Skin.resolve("kind:dungeon"|"kind:raid")`,
  `Skin.tipShow` / `tipHide`, all existing).
- `tests/lua/noauto_test.lua`: not changed (it reads every file by itself; 39 files, clean).

## Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **42 passed, 0 failed, 0 skipped** (41
before; `people_mock` new, 136 checks). `toc_mock` 37 files, 333 checks; `noauto_test` 39 files, 126 checks;
`actions_mock` 138; `window_mock` 644; `test_picture` 480 (the two new scenes held to the whole report).

Pictures (`python tools/picture.py candle-people` / `candle-people-dead`, `tools/out/pictures/`): both reports clean
(0 unresolved, 0 calls the stand-in lacks, 0 text over its box, 0 outside the parent or the window, 0 zero size).
candle-people: group 3, flight 2, places 3 drawn; candle-people-dead: also 1 spirit healer and the body. One new
"global read that the stand-in lacks": `Enum` (People's probe of `Enum.FlightPathFaction`; a read, not a call).

## Lines for PLAN.md section 7

```
- **People and places on Candle's map (wave B PEOPLE, 2026-11-20; `notes/people.md`; off-game tests only, NOT seen in
  game)**: `People.lua` (new `.toc` file, 37: restart the game) draws four layers through the window's layer host
  (`NS.Window.mapLayer`): party and raid members as class coloured dots with the name on hover
  (`C_Map.GetPlayerMapPosition(map, "partyN" / "raidN")`, at most 5 placings a second while the window is shown and
  someone is in the group, and on `GROUP_ROSTER_UPDATE`), spirit healers while dead (`C_DeathInfo.GetGraveyardsForMap`),
  flight masters (the client's nodes for the map, the recorded `collect.taxi`; known ones from `chars[...].taxi` bright,
  the rest dim; no flight points are shipped yet: `DB.flightPoints` is the data step), towns and dungeon entrances
  (`C_AreaPoiInfo` with the POI's own atlas or texture index, plus the data's entrances). None of these calls, atlases or
  events is surveyed on Forever: `/candle people status` records what answered. Frames are hover only
  (`SetMouseClickEnabled(false)`), no mouse at all where the client lacks it. Own switches under `settings.people`
  (`NS.People.layers()` / `setLayer`), `/candle people on|off|<layer> on|off`. Pictures `candle-people`,
  `candle-people-dead`; `people_mock.lua` 136 checks; 42 test files pass.
```

## Lines for CHANGELOG.md `[Unreleased]`

```
### Added
- Party and raid members on Candle's map, class coloured, with their name when you hover them; spirit healers while
  you are dead; flight masters (the ones you know brighter); towns and dungeon entrances (People.lua, notes/people.md;
  a new file: restart the game). `/candle people status` says what the game answered; `/candle people on|off` and
  `/candle people <layer> on|off` switch them.
```

## Lines for CLAUDE.md

"The `.toc` lists 36 files" becomes "37 files"; after "`WorldMarks.lua` (the same marks on its canvas, one coalesced
refresh a frame)" add ", and `People.lua` (party and raid members, spirit healers, flight masters, towns and entrances
on Candle's own map through the window's layer host; `/candle people`, `notes/people.md`)".

## Assumptions not recorded in PLAN.md (each needs the game)

1. `C_Map.GetPlayerMapPosition(map, "party1")` / `"raid1"` answers a position for a group member in the open world on
   Forever (only the "player" unit is recorded). In an instance it is expected to answer nothing (no dot, no error).
2. `GetNumGroupMembers` counts the character; a raid's `raid1..raidN` include the character (left out through
   `UnitIsUnit(u, "player")`, else by name); `IsInRaid`, `UnitExists`, `UnitIsUnit`, `UnitIsConnected` exist.
3. The atlas names for party / raid blips and flight nodes are guesses (Blizzard's retail / classic UI, from memory);
   `/candle people status` says which were found. Missing = our dots.
4. `SetMouseClickEnabled(false)` with `SetMouseMotionEnabled(true)` lets a click through to the frame below (the
   quest marks) while the hover text still shows.
5. `C_DeathInfo.GetGraveyardsForMap` returns `{ name, position, textureIndex }` entries; `GetPOITextureCoords(index)`
   gives the coordinates on `Interface\Minimap\POIIcons` (the same sheet the body's mark uses, also unconfirmed).
6. `C_AreaPoiInfo.GetAreaPOIForMap` returns ids and `GetAreaPOIInfo(map, id)` `{ name, description, position,
   atlasName, textureIndex }`; whether Forever lists towns as POIs at all is not known (the client's AreaPOI table has
   372 rows, feature inventory M10).
7. `GetTaxiNodesForMap`'s `faction` uses `Enum.FlightPathFaction` (Horde / Alliance by name); without that enum the
   other side's nodes are drawn too (dim, "not learned").
8. The events `GROUP_ROSTER_UPDATE`, `UNIT_CONNECTION`, `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST` (the last three
   registered on Forever per PLAN 7), `AREA_POIS_UPDATED` exist; the old `PARTY_MEMBERS_CHANGED` / `RAID_ROSTER_UPDATE`
   are expected to be refused (recorded).
9. The layer host's contract as read here: `toPixel(x, y)` gives `px` from the holder's left and `py` from its top
   (downwards positive), nil outside what is shown; the holder is NOT scaled with the zoom (so our frames keep their
   size); `place` with `ctx.shown == false` or `hide` when nothing is shown; the frames are placed with
   `SetPoint("CENTER", holder, "TOPLEFT", px, -py)`.
10. Sizes (party 14, raid 12, flight 16, places 18, spirit healer 18) and levels (+240, +220, 0, 0) read well at the
    owner's scale.

## What the owner should try in game

Restart the game after copying (one new file). **Nothing draws until MAPWIN's layer host is merged**: the first status
line says "Layer host: no NS.Window.mapLayer" until then.

1. `/candle people status`, then `/reload`: the file keeps the lines under `collect.said["people status"]` (calls that
   exist, atlases found, events registered).
2. Join a party with someone in the same zone, out of any instance. Open Candle (`/candle`) on that zone: a class
   coloured dot where each member stands, moving as they move. Hover a dot: the name. Click a quest mark that sits
   under a dot: the list still filters (the dot must not take the click). Type `/candle people status` while grouped.
3. In a raid if one is at hand: the same, and your own dot not doubled.
4. Talk to a flight master and open the flight map once, close it, then open Candle on a zone with flight masters:
   the ones you know bright, the others dim; hover one. `/candle people status`.
5. Open Candle on a zone with towns, and on Tirisfal Glades (the Scarlet Monastery entrance from the data); hover them.
   `/candle people status`.
6. While dead (ghost): open Candle on the zone you died in: the spirit healer(s), and the body. Type
   `/candle people status` and `/candle map debug` while dead.
7. `/candle people group off`, `/candle people group on`, `/candle people off`, `/candle people on`.
8. `/reload` at the end so the saved file has every status typed; send the file or screenshots of each step.

## Needed from files I do not own

1. **Window.lua (MAPWIN)**: the layer host itself, as in RULES.md. Two points People relies on beyond the table: the
   holder must take no mouse (`EnableMouse(false)`) so the quest marks under it keep their clicks, and it must not be
   scaled with the zoom (or tell the layers a scale in `ctx`). And `NS.Window.onShown` must keep working (it starts the
   group's ticker).
2. **The window's Marks menu (MAPWIN / window owner)**: list People's switches beside the marks' layers, from
   `NS.People.LAYERS` (label) / `NS.People.layer(key)` (tick) / `NS.People.setLayer(key, on)` (click), and repaint ticks
   on `NS.People.listen(fn)`. Not done through `Marks.LAYERS`: that table is shared with the game's map (WorldMap.lua
   reads its defaults at load and lists it in the game's map menu, where these layers draw nothing, and `WM.set`
   would refuse the keys).
3. **kobold-db + DB.lua (data step)**: pack the `flight_point` table (schema `flight_point.json`, `ships: true`, 101
   nodes) into `KoboldDB`'s core with a reader, and add `DB.flightPoints(mapID) -> { { id, name, map, x, y (percent),
   side = "A" | "H" | "both" } }` to `DB.lua`. People.lua already reads it when present (tested with a stand-in).
4. **tests/py/test_picture.py**: nothing needed; the two scenes are in Undercity to satisfy its "the zone is
   Undercity" rule (they were first drawn in Tirisfal Glades).
