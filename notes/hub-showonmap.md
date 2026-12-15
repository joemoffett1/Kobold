# "Map" and "Show on map" open our map (slice S23, 2026-12-13)

Slice S23 of the one-window plan (`docs/work/kobolds-compendium/research/own-window/build-plan.md`, 3.4, wave 0;
its review's correction MF1 is applied). Reviewed the same night (`review-S23.md`, same folder) and fixed: the
last section says what changed. Built and tested off-game only. **Nothing here has been seen in game.**

## What changed for a player

- The Compendium's **Map** button, the **Map** line of its Browse tree and the **small map** on every wiki page
  (its click is "Show on map") open **Candle's own window**. They no longer open the game's map, so there is no
  second map.
- "Show on map" opens the place's zone, zooms the map in about the spot and puts a hollow red square around it.
- Until the wiki pages are a view of Candle's window (slice S07) there are two windows. The Compendium steps aside
  when the map opens. **The way back to the same page is the "Compendium" button in Candle's top bar.**
  `/candle wiki` opens the Compendium's home page, not the page you left (Back, once, returns to it).
- The Compendium steps aside whenever it is a window of its own, whatever the hub's switch says. Once its frame is
  Candle's window (S07), nothing is hidden.

## What the code does

| Thing | Where | Note |
|---|---|---|
| `WikiMap.show(spec [, opener])` | `WikiMap.lua` | resolves the spec, opens our map, marks the spot, says in chat what it could not do |
| `WikiMap.target(spec)` | `WikiMap.lua` | `{ zone = key, map = id, x, y, floor, label, name }` or nil. `WikiMap.resolve` answers two values (`id, key`), not a table. A zone key that has a zone record is taken as it is (see "Zone keys") |
| `WikiMap.twoWindows()` | `WikiMap.lua` | true while the Compendium's frame is not Candle's window: then it steps aside |
| `WikiMap.ours(target)` | `WikiMap.lua` | `NS.Hub.showOnMap(target)` when the hub's file is loaded; when it is absent or answers false, `NS.Window.openZone(key, { x, y, map })` |
| `WikiMap.spot()` | `WikiMap.lua` | the place marked, whether the mark is drawn now, the mark's frame |
| the mark | `WikiMap.lua`, layer `wikiSpot` | a layer of the window's own layer host (`NS.Window.mapLayer`), level 205: above the quest marks, under the character. It takes no mouse |
| `Compendium.map()` | `Compendium.lua` | `NS.Hub.go("hub")` when the hub's file is loaded, else `NS.Window.openOn{ view = "zone" }`. Neither answer is taken on trust: the map counts as opened only when Candle's window is shown afterwards. It takes no argument any more |
| the small map's click and tooltip | `WikiMap.thumb` | the click calls `WikiMap.show(t.spec)`; the tooltip says "Click: show it on Candle's map." |

No game function is called in any of it. Only frames of ours are shown.

The `opener` argument of `WikiMap.show` is kept for one reason: `tests/lua/wikiprof_test.lua` (lines 650 to 669,
not this slice's file) hands one in and expects the Herbs layer of the GAME's map to go on. So a caller's own
opener is still called (with the target) and still switches `spec.layer` on. Nothing in the addon hands one in.
Our own way never switches that layer on: its marks are drawn on the game's map, which is no longer opened. Both
go when the layers go (S10); the dots' new home on our map is S13.

## What "Show on map" does in each case

Checked against `NS.Window.openZone` as it is today (`Window.lua`, `Win.openZone` and `Win.openOn`).

| Case | What happens | Chat |
|---|---|---|
| The window is closed | It opens fresh on the place's zone, zoomed 2x about the spot, the spot marked | nothing |
| The window is open on another view (All quests, Search) | It goes to its map view, at the zone, the spot marked | nothing |
| The window goes to another view and back, the zone unchanged | The mark is kept and drawn again | |
| The window's map is turned to another zone afterwards | The mark is forgotten; going back does not bring it back (the plan: "until the zone changes or the window hides") | |
| The window is closed afterwards | The mark is forgotten. Only `NS.Window.toggle(false)` tells us; every close of today ends there. A new way to close (S01b's Escape) must end in the same call | |
| A page with a zone and no spot (a profession in a zone, a battleground) | The zone opens, the whole map, nothing marked | "Show on map: The Barrens: no spot is known, the whole map is shown." |
| A dungeon or raid with no map of ours to draw | Its zone opens (the list, the boss list); nothing can be marked | "Show on map: Candle has no map of Molten Core to draw (the place is at 10.0, 20.0); its zone is opened." |
| A dungeon floor's own map (the spec carries `art` or `marks`, no spot), key `m291` or `d16554` | The dungeon's zone opens; the window draws its own floor and boss marks | nothing |
| A zone with a record and no map of ours (the Deeprun Tram `d2257`, a quest category `s...`) | Its zone opens (the list); nothing can be marked | "Show on map: Candle has no map of Deeprun Tram to draw; its zone is opened." |
| A map no zone record of ours names (Deadwind Pass 1430, Kalimdor 1414, an unknown id) | **Nothing opens. The Compendium stays open** | "Show on map: Candle has no map to open for Deadwind Pass." |
| The Settings panel or the Marks menu is open in Candle's window | The zone changes and the spot is drawn under the panel, which stays open. Closing it is the window's job (`Win.openZone`), not this file's: handed on | nothing |
| A place with no map id at all | The small map is not drawn, so there is nothing to click. Called by code: nothing opens | "Show on map: no map is known for ..." |
| In combat | The same as out of combat: only our own frames are shown. Not seen in game | |
| The window raises an error | Caught (`NS.caught`), false | "Show on map: the window raised an error." |

## Zone keys

The data's zone keys have three forms (122 keys counted on 2026-12-13; `wikimap_mock.lua` fails when a fourth
form appears):

| Form | How many | What | "Show on map" |
|---|---|---|---|
| `m<map number>` | 81 | zones, the older dungeons and raids, battlegrounds | the zone; the map when we have one |
| `d<number>` | 12 | the 9 dungeons and 2 raids new in Forever, and the Deeprun Tram. A zone record, **no map number** | the zone; the dungeon's own map when the data has its art |
| `s<number>` | 29 | quest categories. A record, no map | the zone's list; the chat says there is no map |

`WikiMap.resolve` knows map numbers and names only. `WikiMap.target` therefore takes a key that has a zone record
as it is, with `map = nil`. Before this fix the click on the own map of a `d` dungeon's page said "no map is
known" and opened nothing.

With no map number, x and y are read as the window reads them when it zooms (`Window.lua`, `zoomAt`): 0..100 when
a value is above 1, else 0..1. No page hands in a spot for such a zone today.

## Known gaps

- **Kalimdor's page** (the atlas of `WikiPlace.lua`) and **Deadwind Pass**: our window shows only maps that have
  a zone record, so "Show on map" says so and opens nothing. Eastern Kingdoms (1415) and map 947 do have a zone
  record and open. A matter of the data. A later slice could give the window a way to show a map by its number.
- **The mark does not come back** when you leave its zone and return (by the plan). "Show on map" again draws it.
- **The floor is not acted on.** A boss page's map of floor 2 opens the dungeon at the floor last chosen there.
  `Hub.showOnMap` says the same of itself (the window's own floor chip chooses).
- **The Herbs and Ore dots** do not show on our map yet (S13). The small map's tooltip no longer promises them.

## The game's map: what is left

- `WorldMapFrame:SetMapID` is called nowhere in the addon, and the switch `WikiMap.NAVIGATE` is gone. The owner's
  yes to it (M1-036-D1) is unused.
- The game's map is opened by us from one place only: `NS.WorldMap.openGame` (`WorldMap.lua`), called by the
  "Game's map" chip of Candle's window (`Window.lua`). The owner decides about that chip (D4 of the plan).
- `tests/lua/noauto_test.lua`, rule 9, now holds: the map-turning names are in no file (comments included); the
  game's own map openers (`ToggleWorldMap`, `ShowUIPanel`, `OpenWorldMap`, `ToggleFrame`) are named only in
  `WorldMap.lua`; outside it nothing calls `Show` or `SetShown` on `WorldMapFrame` or on a name the file assigns
  it to; `openGame` is named only in its definition, a presence test, or a click in `Window.lua`, and by one click
  at most.

## Tests and pictures

- `tests/lua/wikimap_mock.lua`: the click in every case of the table above, both ways to the window (a stand-in
  hub that opens, one that answers false, the hub on, no hub, the real hub switched on), the Map button, and that
  the game's map is never opened and no mutating call reaches its frames. Also: every one of the data's zone keys
  is a target; the real page of Blackmaw Hold (`dungeon d16554`), its own map, the real click; the square's
  frame level (the marks' level + 205).
- `tests/lua/wiki_test.lua`: the tree's Map line and the bar's Map button.
- `tests/lua/noauto_test.lua`: rule 9.
- Pictures (`tests/lua/hub_showonmap_scenes.lua`): `showonmap-ours`, `showonmap-ours-nospot`,
  `showonmap-ours-dungeon` (Blackmaw Hold, a `d` key), `showonmap-ours-refused`.

## To check in game

- "Show on map" on a quest's page: Candle's window opens at the giver, a red square around the spot, and the
  game's map did not open.
- The giver's own mark inside the square still shows its tooltip and takes a click.
- The Compendium's Map button and the tree's Map line open Candle's window, not the game's map.
- After either, the "Compendium" button in Candle's top bar brings the same page back.
- The small map on the page of a dungeon new in Forever (Blackmaw Hold): Candle's window opens on the dungeon's
  own map.
- "Show on map" during a fight.

## The review's fix round (2026-12-13)

| Finding | What was done |
|---|---|
| Must 1: the `d` keys | fixed in `WikiMap.target`; tested through the real page; every key form tested |
| SF1: `/candle wiki` opens Home | the wording is corrected here and in the two files' comments. The behaviour is `Chat.lua`'s (M1-050) and is not changed; S07 makes the page a place in the one history |
| SF2: the hub on, two frames | fixed: the Compendium steps aside whenever its frame is not the window's. The empty "Map" page its own listener paints for kind "hub" is S07's (it moves that listener) |
| SF3: Map hides the Compendium and shows nothing | fixed in `Compendium.map`: the window must be shown |
| SF7: rule 9 | `ToggleFrame`, and `Show` / `SetShown` on the game's map frame, added |
| SF8: the square's level | tested |
| The plan's Revision 2, check 3 | the mark is now forgotten when the zone changes |
| SF4, SF5, SF6 | not this slice's files: handed to the merger as exact lines |
