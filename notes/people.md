# People and places on Candle's map (`People.lua`, wave B PEOPLE, 2026-11-20)

**M1-055 (2026-12-13):** `/candle people status` was removed; `/candle people` alone now says the switches; `P.statusLines()` stays for the tests.

The owner, 2026-11-20: "I cant see allies or my dead body on the map so it doesn't currently function 100% as the
game map". The body is `Window.lua`'s (4.2b, seen in game the same day). This file adds the allies and the places the
game's map shows. **Off-game tests only: nothing here has been seen in game.** One new `.toc` file: restart the game.

## 1. What it draws

Four layers, each a layer of the window's layer host (`NS.Window.mapLayer`, the wave B contract in
`_agents/b/RULES.md`, made by builder MAPWIN). People.lua makes no frame on the map by itself: without the host it
draws nothing and `/candle people status` says "no NS.Window.mapLayer".

| Layer (key, host key) | Level over the marks | What | Calls (each behind `type()` and `pcall`) |
|---|---|---|---|
| Party and raid members (`group`, `people.group`) | +240 (marks +1..+201, flags +210, body +230, you +250) | a dot per member on the map shown, class coloured; hover: name in the class colour, "Level N Class", Offline / Dead, "In your party / raid" | `GetNumGroupMembers` (else `GetNumRaidMembers` / `GetNumPartyMembers`), `IsInRaid`, `UnitExists`, `UnitIsUnit` (else names compared), `C_Map.GetPlayerMapPosition(map, "partyN" / "raidN")`, `UnitName`, `UnitClass`, `UnitLevel`, `UnitIsConnected`, `UnitIsDeadOrGhost`; colours `C_ClassColor.GetClassColor`, else `RAID_CLASS_COLORS`, else ours (`P.CLASS_RGB`) |
| Spirit healers (`graves`) | +220 | only while `UnitIsDeadOrGhost("player")`: each graveyard of the map with a place; hover: its name, "Spirit healer: where you can come back to life" | `C_DeathInfo.GetGraveyardsForMap(map)` |
| Flight masters (`flight`) | 0 (under the quest marks) | the client's nodes for the map shown, the nodes the collector recorded (`collect.taxi`, "name;map;x;y"), the shipped ones when `DB.flightPoints` exists (since 2026-11-21, section 4). Known to this character (`chars[...].taxi`, read at a flight master) at full strength and drawn on top; not learned at 45% (the known picture desaturated, or a grey dot); hover says which and where the place came from | `C_TaxiMap.GetTaxiNodesForMap(map)`; the other side's nodes are left out only through the client's own `Enum.FlightPathFaction` (no enum: all shown, since which number is which side is not recorded) |
| Towns and dungeon entrances (`places`) | 0 | the client's area POIs with a place (the POI's own `atlasName` when the client has it, else its `textureIndex` on `Interface\Minimap\POIIcons` through `GetPOITextureCoords`, else our gold dot); hover: name and description. Plus the data's dungeon and raid entrances on that map (`DB.zone(k).entrance`, kind dungeon / raid) where no POI has the same name or sits within 1.5 %: Skin's dungeon / raid symbol, else our violet / red dot; hover "Dungeon entrance", "Place: Candle's data" | `C_AreaPoiInfo.GetAreaPOIForMap(map)`, `GetAreaPOIInfo(map, id)` |

Fallback art is `Art/dot.tga` twice (a dark rim and a coloured disc), as the character's fallback marker. Atlases
tried (none recorded on Forever; `Skin.atlasOk` probes them): party `WhiteCircle-RaidBlips`, `PlayerPartyBlip`; raid
`WhiteDotCircle-RaidBlips`, `WhiteCircle-RaidBlips`, `PlayerRaidBlip` (tinted in the class colour); flight known
`TaxiNode_Neutral`, `Taxi_Frame_Green`, `FlightMaster`; not learned `TaxiNode_Undiscovered`, `Taxi_Frame_Gray`. No file
picture is used for them (a file cannot be probed; a wrong one is a green square).

Sizes (UI units, kept at every zoom: the frames are not scaled): party 14, raid 12, flight 16 / 14 not learned,
POI 18, entrance 16 (our dot 12), spirit healer 18 (our dot 16). Caps: 40 members, 20 graveyards, 60 flight points,
80 places.

**Mouse** (changed 2026-11-20 by the review's M12): **no people frame takes the mouse** (`EnableMouse(false)`, no
script at all). A hover-only frame (`SetMouseClickEnabled(false)`, motion on) still becomes the mouse focus: the quest
mark under a party dot got no `OnEnter`, and the map's canvas got `OnLeave`, so its zone highlight dropped. The client
has `SetPropagateMouseMotion` (PLAN 7, probe P5), but it passes motion only to the frame's parents (our holder, then
the map's frame), never to the mark or the canvas beside them, so no mouse call gives both. Instead:
- **Hover text from the cursor's place** (`P.hoverCheck`, run by the ticker 5 times a second while the window is
  shown): `GetCursorPosition` against the holder's `GetEffectiveScale` / `GetLeft` / `GetTop`, the drawn dot within half
  its size + 1 px, layers highest first (members, spirit healers, places, flight masters). It shows only while
  `GameTooltip` is hidden or already Candle's (`IsShown`, `GetOwner`): **a quest mark's own tooltip always wins**, and
  Candle never hides a tooltip that is not its own. Any of these calls missing: no hover text, said in the status.
- **Names beside the members' dots** (`settings.people.names` = `auto` | `on` | `off`, typed reader `rdEnum`, default
  `auto` = in a party, not in a raid; `/candle people names auto|on|off`): an outlined small text (`Skin.text` role
  `num`) anchored to the dot's right edge, in the class colour.

**Doing nothing when nothing changed** (M6): the group's ticker reads the members itself and asks the window for a
placing only when one moved, came, left or changed (`P.asked` counts the asks); a member's item and hover rows are
rebuilt only when its name, class, level, online, dead or colour changed (positions updated in place); a frame is
dressed only when its look changed, moved only when its place changed, shown only when hidden; the view tables are
kept and filled again. Measured on the stand-in (JIT off): the group ticker alone, a party of four standing still, 100
ticks = 0.000 KB; the whole run minus the same run with the layer off was 11.6 KB a tick before the fix. An unchanged
re-place makes no widget call (108 before); one member moved = one `ClearAllPoints` + one `SetPoint`.

**Frames that cannot be made** (M11): when a frame's textures cannot be made it is hidden and no other is made until
`/reload` (`P.broken`, a status line), instead of one more on every place.

**Flight masters, which side** (M4, 2026-11-20): a node is drawn only when its side is known to be this one or
neutral: the client's `Enum.FlightPathFaction` for a live node, the data's side, a character of this side
(`chars[k].side` + `chars[k].taxi`) has learned it, or this character has. **A saved set counts only when it
carries `chars[k].taxiBy == "state"`** (read from an open flight map by the rule of P2-035, `Game.noteTaxi`; review fix
2026-11-24): a set without the mark is from the old rule, which listed every node including the other faction's, and
is ignored for this character and for an alt alike (an alt never logged in again is never cleaned, so the mark is the
only guard). With no marked set the hover says "open a flight map once ...". A node whose side cannot be told is left out
and counted ("side not known N" in the status). Known nodes are kept first, so the cap of 60 never cuts them, and are
drawn one frame level above the others (M5).

**POI pictures** (M2): the global `GetPOITextureCoords`, else `C_Minimap.GetPOITextureCoords`; the status names the
one that answered.

## 2. When it is placed

- The host calls `place(holder, ctx)` after every paint, zoom, pan, and after `layerDirty`.
- **Group**: an `OnUpdate` on a frame of ours, gated to 0.2 s (`P.EVERY`): at most 5 placings a second, only while
  the window is shown (`NS.Window.onShown`), only when someone is in the group or a dot is still drawn, the layer is
  on, and (M6) a member moved or changed since the last read. The same tick runs the hover check. Roster events: `GROUP_ROSTER_UPDATE`, `PARTY_MEMBERS_CHANGED`, `RAID_ROSTER_UPDATE`,
  `UNIT_CONNECTION` (each registered or recorded "refused").
- **Graves**: `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST`; the answer is kept per map and alive / dead.
- **Flight**: `TAXIMAP_OPENED` asks again 0.5 s later (the collector reads the flight map on the same event); kept
  per map otherwise.
- **Places**: `AREA_POIS_UPDATED`; kept per map. The data's entrances are worked out once per map.

## 3. Switches and commands

Saved under `settings.people = { on, group, graves, flight, places }`, read with `NS.rdBool` only (a bad value is
removed and the default used). Defaults: everything on (spirit healers only drawn while dead).

- `NS.People.layers()` -> `{ group, graves, flight, places }` (the layer switches), `NS.People.setLayer(key, on)`,
  `NS.People.on()` / `setOn(v)`, `NS.People.listen(fn)` (fn(key) after a change), `NS.People.LAYERS` (key, label,
  def, level, cap in menu order): for the window owner's menu.
- `/candle people` or `/candle people status`: the host, hover mode, ticks; per layer: switch, the call used and
  whether it exists, what it last answered, how many were drawn, how often placed, the art used; then the group
  count call, the class colour source, dead state, side, `Enum.FlightPathFaction`, POI pictures, every atlas found
  or missing, every event registered or refused. The lines are saved under `collect.said["people status"]`.
- `/candle people on|off`; `/candle people group|flight|places|graves on|off` (also party, raid, taxi, towns,
  entrances, spirit ...).

**Not in the Marks menu**: `Marks.LAYERS` is shared with the game's map (WorldMap.lua builds its defaults from it at
load and its menu lists it for both maps); entries appended from here would show in the game's map menu too, where
they draw nothing, and `WorldMap.set` would refuse them. So the switches are People's own (section 6 of the hand-back
asks the window owner to list them).

## 4. Flight points in the shipped data (since 2026-11-21)

The data addon's core ships the client's 101 taxi nodes (`kobold-db`: `build/client/pack_flight.py` ->
`KoboldDB/DataFlight.lua`; 84 on a zone or city map). `DB.lua` offers `NS.DB.flightPoints(mapID)` (defined only when
the data addon has flight points) -> `{ { id = nodeID, name, map, x, y (percent), side = "A" | "H" | "both" } }` in
node id order, and `NS.DB.flightPoint(id)` -> one node with its continent place (`cmap`, `cx`, `cy`), or nil.
People.lua merges them with the client's and the collector's nodes as before (`tests/lua/db_test.lua` pins The
Barrens 25 / 77 / 80, Durotar none, Orgrimmar's city map one).
Only nodes with a side (TaxiNodes.Flags 0x1 Alliance / 0x2 Horde) are listed: 73 placed nodes. The 11 placed nodes
with neither bit are left out, and the data says they are not flight masters: none has a single flight path in
TaxiPath, none is among the 74 nodes the game itself listed (`collected/taxi.json`, which holds every flagged node
but Alterac Valley's two), and Booty Bay 9 / Eastern Plaguelands 15 are old duplicates of the real flagged nodes
(Booty Bay 18 H / 19 A, Light's Hope 67 A / 68 H, all in the game's list). The rest are transports, Southshore
Ferry, Fishing Village, Tidegear Coast, Zephras Isle's quest path and two new Powderfuse Port nodes (3274 / 3275,
no paths yet; the game listed the old flagged `zzOLD` Powderfuse 3208 instead). Not seen in game: that the shipped
positions match the flight map's markers on every map.

## 5. Tests and pictures

- Review fixes (2026-11-20, M2, M4, M5, M6, M11, M12): `people_mock.lua` sections 11 to 15 and the changed checks in
  2, 4, 5 and 8 (186 checks in all). `tests/lua/people_host.lua` gained `H.live` (layerDirty places at once with one
  kept ctx).
- `tests/lua/people_mock.lua` (136 checks at the build): no host (nothing, the status says why, the window still opens); the
  stand-in host (`tests/lua/people_host.lua`): four layers, levels, keys, no double registration; party (positions
  through `toPixel`, another map, offline, hover text, class colours from each source, hover only, no click script,
  toPixel nil, `shown = false`, hide); raid (the character left out, 39 of 40, the atlas tinted, never over 40); the
  ticker (none out of a group or closed, 8 to 10 in 2 s in a group, the roster event, a refused event recorded, off
  switch); flight (client + recorded + known, the client's position first, another map's node not drawn, the enum,
  shipped data and its other side, the call missing, never read at a master, `TAXIMAP_OPENED`); places (atlas, POI
  sheet, dot, (0, 0) is no place, the data's Scarlet Monastery entrance at 82.6, 33.8, a POI of the same name wins, the
  calls missing); spirit healers (alive: not asked; dead; kept; alive again; missing); switches and typed readers,
  the commands, no mouse where clicks cannot pass; every call missing; no goto / bit, no forbidden call, no click script.
- Pictures `candle-people` and `candle-people-dead` (Undercity: `tests/py/test_picture.py` wants every candle-* scene
  there): a party of four as class coloured dots, a learned and a not learned flight master, two places and the data's
  Ruins of Lordaeron entrance; dead: a spirit healer and the body. Every party, flight and POI atlas is absent in the
  stand-in, so the pictures show our dots. Both reports clean.
