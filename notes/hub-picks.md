# See it on the map (slice S13, ticket M1-072, 2026-12-14)

`KoboldsCandle/HubPicks.lua` draws the places of what is picked on the shelf (`NS.Hub.selected()`) on OUR map, and
`KoboldsCandle/HubShelf.lua` says what is shown in one line over the shelf's table: "Showing: ● Plague Lurker · 75
places · show all". This is the new home of the Herbs and Ore dots, which drew on the game's map until S10 took them
off it. The contract is `notes/hub.md`. **Not seen in game.**

## What a player gets

| Pick | Dots | The line |
|---|---|---|
| a Monsters row | its spawn points, red | "Showing: ● Plague Lurker · 75 places · show all" (the monster also at the side, S25) |
| a Gathering row (its row, not its name) | its nodes, green for a herb, orange for an ore | "Showing: ● Arthas' Tears · 65 places" |
| "Show on map" on a gathering profession's zone map (`spec.layer` "prof:182" / "prof:186") | every herb (ore) node of that zone, also with no row on the shelf | "Showing: ● Every herb node · 300 of 550 places" |
| a giver's mark clicked on the map (the marker filter, `model.showing`) | none (the quest tabs narrow) | "Showing: Mulgris Deepriver · show all" |
| a fishing line, a row with no places | none | "Showing: ● Fish · no place known" |
| a Bosses-tab row on a dungeon's map (S26) | none of ours: `Dungeon.lua` lights the boss's own numbered mark | "Showing: Edwin VanCleef · mark 8 on the map" (the number from `Dungeon.bossNumbers`, the row's `encounter`); a boss with no ring (`Dungeon.bossList`'s row not placed or off the map: 43 bosses, review S26 MF1) reads "no place known". A boss row with no single monster (kind "boss": Ring of Law, Hyjal Summit's) is picked AND opens its own page through its `link` (`HubShelf.pressRow`, review S26 SF1) |
| any row while the map shows the continent, another zone or a dungeon's own art | none | "not on this map" / "not drawn on the dungeon's own map" |
| a pick and a giver at once | the pick's | "Showing: ● Plague Lurker; quests of Mulgris Deepriver · 75 places" (the count is the pick's) |

"show all" clears both what is picked (`Hub.select(nil)`) and the giver's filter (`state:filterMarker(nil)`). The pick
also goes on a zone change from one zone to another, a quest opened, "< back" on the side page, the hub switched off
and the window closed: all of these are the window's (`Window.lua`; one owner for every kind since the review of S25,
SF2). HubPicks listens to none of them. A tab change keeps the pick, its dots and the line.

**The continent (review S13, MF1).** A right click up to the continent does not change the state's zone, so the pick
is KEPT: the continent is not "another known zone" for the window's clearing. The layer draws only on the map whose own
zone key (`ctx.zoneKey`) equals the pick's `at.zone`; the continent has none, so nothing is drawn and the line says
"not on this map". Back down to the zone, the dots and the count come back. The line reads the map SHOWN
(`HubPicks.lineOf`, through `Win.layerCtx`), never the shelf model's zone; when the map under the same pick changes, the
layer asks the host to paint the shelf again on the next frame (`host.dirty("shelf")`).

## The layer

- ONE `NS.Window.mapLayer{ key = "hubPick", level = -1 }`, registered at the FIRST pick with the hub on (never at
  load: with the hub off no frame or texture of this file exists; a `Hub.listen` function is the only thing stored).
- Level -1 over the marks' frame: under every quest mark (+1 .. +201) and under People's towns and flight masters (0).
  The holder takes no mouse (the host's rule); the dots are textures on it, never frames: no dot takes a map click and
  a quest mark over a dot keeps its hover and click. **No tooltip** (review S13 SF3, not built): the layer host
  gives no hover; the only way that keeps the map's click is People.lua's, a second OnUpdate reading the cursor five
  times a second, hit-testing up to 300 dots and sharing the game's tooltip with People's own. Not cheap, and for one
  pick the tooltip would repeat the line. What it would add is the herb's name on an "Every herb node" dot: a later
  slice, if the owner wants it.
- A dot: our round `Art/dot.tga`, a 9 px dark rim and a 7 px disc in the kind's colour (the mock-up's `.dot`: 9 px,
  red, a dark edge; `mapHTML(true)` in `compendium.html`; `hubD()` itself draws no picked row's places). Colours are
  the hub's tokens: monster `hubRed`, herb `hubGreen`, ore `hubOrange` (the colours the dots had on the game's map),
  anything else `hubBlue`. The size does not change with the zoom, as the marks'.
- The host places it after every map paint, zoom, pan and full screen, and hides it on a wiki page and when the window
  closes. A pick's news asks `Win.layerDirty("hubPick")` (one placing on the next frame).
- Only the zone the map shows: a row's points are its own map's (`at.zone`); another map's row, or any row on a map with
  no zone key (a continent), draws nothing ("not on this map"). "Also in ..." is not said: the scan's rows do not carry
  other zones cheaply.
- A dungeon's own map (`ctx.art`: the client's tiles, no map units) takes no dot: "not drawn on the dungeon's own map".
  **Floors are not looked at**: a dungeon's points are not split by floor.

## One place: a ring above the marks (review of M1-097 H1, 2026-12-15)

A pick of ONE place (a person from the Professions or Items tab, any one-point row) is drawn on a second layer,
`hubPickTop` at level 210 (over every quest mark, +1 .. +201): a gold ring of 18 px in a dark edge of 22 px, the dot
in it (`HubPicks.placeTop`; `HubPicks.top` says what it drew). Nothing larger is drawn over the map. Its holder takes
no mouse, so the marks under it keep their hover and click. Two places or more stay dots under the marks.
Picture: `hub-pick-person-gishah`.

## The cap

At most `Marks.CAP` (300) places are drawn. Past it, 300 are drawn **spread evenly over all** (every k-th, so the
drawn ones still show where the thing is), and the rest are said in words, never dropped silently:

- the line's count: "300 of 550 places";
- the shelf's note, through ONE line the merger adds to `HubShelfData.model` (the file is S26's in this wave):
  `HubPicks.note(zone)` -> "+250 more places than the map can show". Without that line the count in the line says it.

The data's "place not known" (-1, -1) and anything off 0..100 is no place and is not counted.

## The line over the table

A band of its own (`HubShelf.SHOW_H`, 24 high) between the tabs and the table's head (review S13 SF2: it used to
overlay the head and hide the column titles). While it shows, the table moves down by that band and gives it that
height: honest, the titles stay. "show all" stands at the right end; the count is anchored to its left edge; the name
lies between "Showing:" (or the dot) and the count and is cut by its own box (two anchors give it its width). No width
is guessed. It goes with the list (a folded shelf, a shelf too low for a row). A giver and a pick at once: the pick
first, then "; quests of <giver>"; the count is the pick's; "show all" clears both.

## Cost (measured off-game, the shipped data of 2026-12-14, os.clock at 1 ms)

- The Barrens: 244 monsters; the most spawns Sunscale Screecher, 169 places (no monster there passes the cap); the
  herb with the most nodes Earthroot, 143; every herb node of the zone 550 places in 11 nodes (capped to 300).
- A summary (`HubPicks.of`, one pass over the places, then 300 picks) under 1 ms, worked out once per row and zone.
- Placing 300 dots: under 1 ms on the stand-in. "Show on map" with the Herbs layer of The Barrens, all in: 9 to
  17 ms in this test's runs, 3 to 6 ms warm in the reviewer's (the zone opened, the window painted, the 550 points
  read through `WikiProfData.nodePoints`).
- Nothing is worked out with the hub off, with the window closed, or on a wiki page (the host does not call place
  then, and the shelf does not paint).

## Seams

```
HubPicks.KEY, LEVEL, DOT, DISC, ART, INK, LAYER_WORDS, cap()
HubPicks.of(row, zone, art) / summary(zone, art) -> { label, ink, total, drawn, more, words, points, zone, boss }
HubPicks.mapNow(zone) -> the shown map's zone key (nil on a continent), art; lineOf(zone) -> the line's summary
HubPicks.note(zone) -> nil | "+N more places than the map can show"
HubPicks.showLayer(spec) -> ok, why          spec = { zone, map, layer = "prof:182" | "prof:186" }; the hub on only
HubPicks.register(), registered(), heard(why), build / place / hide, dots(), view, log
HubShelf.showingOf(o, m), showWidget(o), placeShowing(o, L), pressShowAll(frame); view(frame).showing =
  { name, count, ink, pick, filter, frame, nameFs, countFs, allFs, all, dot }
```

"Show on map" reaches `showLayer` through two merged lines (`WikiMap.target` carries `spec.layer`; `Hub.showOnMap`
hands it on after the map opened). `tests/lua/hubpicks_mock.lua` runs the real lines and counts one `showLayer` a
click.

## Tests and pictures

- `tests/lua/hubpicks_mock.lua` (the whole addon, the real data, the hub on and off; up to the continent and back; a
  tab change; a quest opened; The Deadmines' art map with a boss and a monster picked; 23 deliberate breaks in the
  first build and 14 in the fix round, all caught).
- `tests/lua/hubshelf_mock.lua`, its "Showing" block (the made-up models).
- `tests/lua/hub_picks_scenes.lua`: `hub-pick-creature`, `hub-pick-herb`, `hub-pick-cap` (The Barrens, every herb node),
  `hub-pick-min`, `hub-pick-wide-font`, `hub-pick-boss` (The Deadmines, Edwin VanCleef: "mark 8 on the map").

## Not established

- That a texture of a holder one level under the marks' frame draws under the marks in the game (the layer host's
  rule, PLAN.md's wave B record; not seen for this layer).
- That `Art/dot.tga` tinted reads as a dot at 7 px on the owner's screen.
- How the table moving down by the line's band reads to the owner.
- That a boss's number on the line matches the mark the owner sees (`Dungeon.bossNumbers`; not seen in game).
