# Neighbouring zones' marks on Candle's map (owner, 2026-12-14)

**Off-game tests only. Not seen in game.** The owner, in game on Alterac Mountains: "Can we have all zones show
somehow so its easier to see objectives that are right across the border technically in another zone". Fixed after
the review `docs/work/kobolds-compendium/research/own-window/review-neighbours.md` (same day).

## What it does

A zone's map picture also shows the edges of the zones around it. Every mark a neighbouring zone's own map would
draw (givers, turn-ins, objective spots of held / tracked quests: the same filter as `Marks.build`, the same layers of
the Marks menu, the same tracked rule, the open quest) whose place falls inside the picture shown is drawn there too:
the same glyph in its quest's colour, at 70% inside a thin dark ring (`Window.NEAR_LOOK` "ring"), UNDER the zone's own
marks (frame level +1; the zone's own +2 and up). The hover's first line is "In <zone>". A click on a giver does what
it does on its own map: that zone is shown and the list keeps only those people's quests (`Window.nearClick`).

The look was picked by picture (`hub-near` against `hub-near-dim`): plain 55% looked washed out (a grey "!" nearly
vanished); the ring reads as "another kind of mark" and keeps the colour. `Window.NEAR_LOOK = "dim"` brings the other
back.

Candle's own window only (hub on and off share `Window.lua`'s map). The game's map window (`WorldMarks.lua`) does not
draw them. A dungeon's map does not either.

## Which maps

| Piece | Source |
|---|---|
| A map's picture in the world | `DB.mapWorld` / `DB.worldMap` = `KoboldDB.mapWorld` / `worldMap`: the client's `UiMapAssignment` rectangles. PLAN.md: the formula reproduces all 74 flight point positions the game gave |
| Zone A percent to zone B percent | `Marks.toMap(from, x, y, to)`: A percent -> world yards -> B percent |
| Outdoor or not | `Marks.outdoor(map)`: the map has map reveal pieces in the shipped table (`NS.DataMaps`, from the client's UiMap "show overlays" flag). The six capitals, the continents, Darkspear Islands and the battlegrounds have none. No reveal table loaded: no neighbours at all |
| Hand list | `Marks.NEAR_NOT = { [2652] = "Shen'dralas" }`: the data cannot tell it from a zone (UiMap flags, AreaTable flags and reveal pieces all look outdoor; its rectangle lies inside The Barrens' and Mulgore's). The owner's ruling: treated as a city |
| Which zones are neighbours | `Marks.neighbours(map)`: only for an outdoor map shown; every outdoor zone of the same world whose rectangle overlaps the shown one's (an area, not an edge), never one whose rectangle holds the whole shown map. "Wholly inside" cannot be the rule (Mulgore lies wholly inside The Barrens' picture) |

Alterac Mountains: 6 (Arathi Highlands, Hillsbrad Foothills, Silverpine Forest, The Hinterlands, Tirisfal Glades,
Western Plaguelands). Tirisfal Glades: no Undercity. Undercity shown: none. The Barrens: 8 (Durotar, Mulgore,
Ashenvale, Thousand Needles, Stonetalon Mountains, Desolace, Feralas, Dustwallow Marsh).

## The cap

`Marks.NEAR_CAP` = 60, and never past `Marks.CAP` with the zone's own. ALL neighbours' marks ranked together before the
cut: 1 objective spots of held quests (the open quest's first), 2 hand-ins of held quests, 3 givers of quests to take
now, 4 the rest ("not yet"); inside a rank the nearer to the shown zone (the picture's middle) first. The rest is said
in the strip's note: "N more marks across the border not drawn." `job.keptRanks` / `job.cutRanks` for the checks.

Nothing drawn twice: a person (any giver key in common) within 2 x `Marks.SPREAD` of one drawn already (the zone's own
or another neighbour's), a spot (same quest and thing) within `Marks.SPREAD`.

## Cost

| Item | Value |
|---|---|
| Read | per shown map and neighbour, kept for the session (`Marks.NEAR_KEEP_MAPS` = 4 shown maps, the oldest goes): a neighbour's people (its markers inside the clip, its rows), read alone in a step; each held quest's spots in that neighbour (clipped), in slices of `Marks.NEAR_BUDGET` = 400 work units |
| Read again | people: when the env's contents change apart from the tracked set (`Marks.nearSig`); a quest's spots: when its log state or objectives change. A Track click reads nothing: the last step filters again |
| Last step | the filter, placing, the dedupe, the rank and the cap |
| Counted | work units: rows, markers, targets calls, spawn points, marks looked at (`job.stepLog`, `job.most`, `job.perZone`); no clock |

The Barrens, Horde level 18 holding 9 Stonetalon quests, all tracked (`neighbours_mock`): the zone's own model 330
units; before (one whole neighbour a step) the most 176 in one step; after 17 steps, the most 135 (one neighbour's
people; a spots slice 127). 60 drawn, 12 cut. A Track change after: 1 step, 106 units, nothing read.

## The switch

Marks menu: "Neighbouring zones", on at first, saved with the layers (`KoboldsCandleDB.settings.worldMap.nearZones`;
`WorldMap.nearZones` / `setNearZones`).

## Colours

A quest keeps its one colour: a spot across the border takes the colour the shown map handed its quest; a quest whose
places on this picture are all across the border takes the next free one, written into the shown model's own colour
table so `Marks.colourOf` for the zone answers it too.

## Files

`Marks.lua` (`Marks.rect`, `toMap`, `outdoor`, `neighbours`, `nearSig`, `nearJob`, `forgetNear`, the hover's zone
line; `opts.clip` in `Marks.build`), `Window.lua` (`nearJobFor`, the drawing and levels in `paintMarkers`,
`Win.nearStart` / `nearStep`, `Win.nearClick`, the ring, the cut in `Win.mapFoot`), `WorldMap.lua` (the switch and its
menu row). Tests: `tests/lua/neighbours_test.lua` (logic, real rectangles and reveal table),
`tests/lua/neighbours_mock.lua` (the window). Pictures: `hub-near`, `hub-near-dim`, `hub-near-off`,
`hub-near-tirisfal`, `hub-near-old` (`tests/lua/hub_near_scenes.lua`).

## Not confirmed

- That the ring reads as "across the border" on the game's real map art.
- That a mark lands on the spot in game (the rectangles are the client's own; the creatures' places are the data's).
- That a step of 135 units is smooth in game (counted, not timed).
- No zone border line is drawn: the data has no border shape, only the rectangles.
