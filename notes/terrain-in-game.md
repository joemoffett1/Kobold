# The detailed map: what to try in game (P2-031 steps 3 to 7, built 2026-11-27)

**M1-055 (2026-12-13):** the probe of step 1 (`TerrainProbe.lua`, `/candle terrain probe`, `tests/lua/terrain_probe_mock.lua`) was deleted; `Terrain.lua` and the `/candle terrain` switches stay.

**Not seen in game.** How it works: `notes/terrain.md`. Copy the four folders to the game and **restart the
game** (a new file, `Terrain.lua`; `/reload` is not enough). The probe's own list is further down.

## The shortest way to see it

1. Open Candle's window on **Durotar**.
2. Roll the wheel in over the map **three notches**: 1.25x, 1.6x, then **2x**. At 2x the painted map turns into
   the game's own ground pictures.
3. Keep rolling. It goes past 4x, down to **32x** in Durotar.

## The list (one line each)

| # | Do | Good | Bad |
|---|---|---|---|
| 1 | Durotar, wheel in to 2x | the painted map is replaced by one seamless picture of the ground, north up, the same places under the same marks | green squares; squares that do not join; ground that does not match the marks; the painted map stays |
| 2 | Wheel out one notch (1.6x) | the painted map is back, as it always was | the ground stays, or flickers |
| 3 | Wheel in as far as it goes | it stops at 32x; the chip top right says "Zoom 32x, reset"; the picture stays sharp and inside the map's box | it stops at 4x; pictures spill out of the box; an error |
| 4 | At 8x, drag the map around, slowly then fast | the ground follows, new squares fill in at the edge within a blink, no stutter | the game hitches; squares stay empty or show the painted map for long; a square shows the wrong ground for a moment |
| 5 | Drag to the zone's edge | it stops at the edge, as the painted map does | it goes on past the edge, or shows black |
| 6 | Stand somewhere you know, zoom in on yourself | your arrow is on the ground you stand on | it is off, mirrored, or a square away |
| 7 | Marks and pins while zoomed deep | each sits on the same spot of the ground at every zoom | they drift as you zoom |
| 8 | Durotar, zoom in on **Skull Rock** (map position 53, 9) to 10x or more | the game's painted map of Skull Rock appears on the cave's place, over darkened ground; faint from 6.4x, whole from 10x | green squares; the cave map sits beside the cave; it is upside down or the tiles are mixed up |
| 9 | Walk into Skull Rock with the map zoomed on it | your arrow moves through the painted cave map along the corridor you walk | the arrow is outside the cave map, or in the wrong corridor |
| 10 | Marks menu | two new rows at the bottom: "Detailed terrain" ticked, "Caves" not ticked | the rows are missing |
| 11 | Untick "Detailed terrain" while zoomed past 4x | the map jumps back to 4x and is the painted map again; the wheel stops at 4x | ground pieces stay; an error |
| 12 | A continent (Kalimdor) | 4x at most and the painted map, as before | ground pieces, or a deeper zoom |
| 13 | Close the window while zoomed deep, open it again | it opens on the whole map at 1x | pictures left on screen; an error |
| 14 | **Caves** (off until this is tried): tick "Caves", Durotar, 32x on map position 41, 68, and walk into the cave there | see "What to compare in a cave you can walk" in `notes/terrain.md` | rooms over each other, the cave mirrored or turned, your arrow outside it |
| 15 | Elwynn Forest, 20x on Fargodeep Mine (40, 80) | the mine's painted map, its upper floor | green squares; or it is the lower floor |

If a painted cave map gets in the way: `/candle terrain painted off`. `/candle terrain` says what the map is
drawing right now; send that line with anything that looks wrong.

## The probe again (two faults fixed, 2026-11-27)

| Line | What changed | Good | Bad |
|---|---|---|---|
| `/candle terrain probe missing` | a rounding difference in the size is no longer called a difference | chat: "no reading tells them apart", and "(GetSize differed by less than 0.01: that is rounding ...)" | chat names a reading that tells them apart: then send the saved file, that would be news |
| `/candle terrain probe drag`, drag far and fast for ten seconds, right click | a piece still on screen keeps its picture; only pieces that come in are set, and they are counted | chat: "while you dragged, N new pieces came in over M goes ...; the frames right after took X ms at worst". X under about 30 is fine | "NO new piece came in": drag farther. X of 100 or more: say so, the map then sets fewer per frame |
| `/candle terrain probe zoom 64`, drag | the same counting | as above | as above |

Before the fix the probe gave every square a new picture on every move (saved file of 2026-11-26: 384 pictures
set in 6 goes with 64 on screen), so its frame times were for something the map never does.

# The terrain probe: what to try in game (P2-031 step 1, built 2026-11-22)

**Not seen in game yet.** `/candle terrain probe` is a look-only, throwaway command (`KoboldsCandle/TerrainProbe.lua`,
plan: `notes/terrain-map-plan.md` section 6). It draws test pictures in a box of Candle's own in the middle of the
screen. It touches nothing of the game's and does nothing by itself.

## Before you start

1. Copy the addon folder to the game. **Restart the game** (a new file in the `.toc`; `/reload` is not enough).
2. Stand outdoors in Elwynn Forest (anywhere outdoors works; Fargodeep Mine is the cave the pictures come from).
3. Close the box any time: right click it, or `/candle terrain probe off`.
4. When done: `/reload`, then send the saved file. Everything the probe read is in it.

## The list (one line each: type it, look, say good or bad)

| # | Type | Good | Bad |
|---|---|---|---|
| 7a | `/candle terrain probe where` | a chat line with a column and a row. **Send that line**: the nine numbers for the next step are looked up from it | "the game gave no world position here" outdoors |
| 1 | `/candle terrain probe ground` and the nine numbers you are sent | one seamless picture of the ground around you, north at the top | green squares; pieces that do not join |
| 7b | the same picture: look at the pink dot | the dot sits on the same ground as your arrow on the minimap | the dot is elsewhere (say how: mirrored, one piece off) |
| 2 | `/candle terrain probe cave` | 4 rows of mine pictures. Column 1: a bit of tunnel. Column 2: the same, no worse. Column 3: the same turned a quarter. Column 4: the same at half size in the middle of its square, nothing around it | green squares; smears or repeated copies around the small picture in column 4; chat says "the client refused" |
| 2b | `/candle terrain probe cave` and the numbers you are sent (later) | the mine's tunnels join into one layout | pieces that do not join or are turned wrong |
| 3 | `/candle terrain probe missing` | left a real picture; say what the right one looks like. One second later chat says which readings "tell a missing file from a real one" | chat says "no reading tells them apart" (still an answer) |
| 4 | `/candle terrain probe zoom 16`, drag it; then `zoom 32`, then `zoom 64` | pictures fill the box, the three pink dots stay on the same spot of the pictures while you drag, pictures stop at the box's edge, no error | empty or black box; dots that drift; pictures spilling out of the box; the game slows |
| 5 | `/candle terrain probe drag`, drag fast for ten seconds, right click it | no stutter. Chat prints the worst frame time: under about 30 ms is fine | the game hitches; squares fill in late; a worst frame of 100 ms or more |
| 6 | `/candle terrain probe tiles` and the twelve numbers you are sent (later) | one painted cave map, four tiles across and three down | green squares |

`/candle terrain probe` alone prints the list in chat. `/candle terrain probe report` says what is saved so far.

## Why three lines need numbers typed

The probe ships no numbers it could not get from the game's own tables in the workshop.

| Probe | Needs | Why it is typed for now |
|---|---|---|
| 1 and 7b, `ground` | nine file numbers, north row first, west to east | ground pieces are in no table of the game's; they are in OpenMap's and TerrainWorldMap's lists, which step 2 of the plan fetches. Nothing was downloaded for step 1 |
| 2b, `cave <numbers>` | per picture: file, x, y, side, turn, and optionally a crop (l r t b); pictures split by `;`; a `+` first adds to those typed before | where each cave picture sits is OpenMap's data (step 2). x grows to the east, y to the south, in yards from any shared point |
| 6, `tiles` | twelve file numbers, top row first | the game's map table has no entry for Fargodeep Mine; OpenMap lists the tiles (step 2) |

Probes 2, 3, 4 and 5 need nothing typed: they use Fargodeep Mine's minimap pictures (file numbers 214612 to
214632, WMO 996) and the 64 consecutive numbers from 214612, all rows of the game's own `WMOMinimapTexture` table
(`kobold-db/sources/dbc/WMOMinimapTexture.csv`). In probes 4 and 5 those pictures only stand in for ground pieces:
the picture shown is not a real place.

## What is assumed, not known

- That 99999999 is no file (it is far above the table's largest number, 8,539,444). `missing <number>` tries another.
- The rule that turns a world position into a column and a row (plan section 4), and that `UnitPosition`'s first
  answer is the north-south one. Probe 7 is the check.
- Every call the probe makes on a picture (`SetTexture` with the wrap words, `SetRotation`, `SetTexCoord` outside
  0..1, `IsObjectLoaded`, `C_Texture.GetFileTextureInfo`) and `SetClipsChildren`: each is looked up first and its
  answer or error is saved.

## What it saves

`KoboldsCandleDB.collect.survey.terrain.probes`, one entry per probe (`where`, `ground`, `cave`, `missing`,
`zoom16` / `zoom32` / `zoom64`, `drag`, `tiles`): the numbers used, what each call answered, the world position
and map for `where` and `ground`, frame times for `zoom` and `drag`. No player name and no GUID. A full
`/candle survey` keeps it.

## Tests

`tests/lua/terrain_probe_mock.lua` (220 checks). 40 guards were each broken in a scratch copy of the file and the
test failed every time (the list is in the ticket's Review).

## The numbers (from P3-037, 2026-11-24)

The map data is built (`kobold-db/notes/map-data.md`). These lines are made from it: copy one, paste it in chat.
None of them has been tried in game. If a line is refused as too long, say so.

### Probe 1 and 7b: the nine ground pieces

Standing in Goldshire (column 31, row 49):

```
/candle terrain probe ground 204413 204453 204493 204414 204454 204494 204415 204455 204495
```

Anywhere else in Elwynn Forest: type `/candle terrain probe where`, read the column and row it prints, and use
that line of this table. Each line is the three pieces north of you, then your row, then the three south, west
to east.

| Column | Row | Type this |
|---|---|---|
| 29 | 46 | `/candle terrain probe ground 204330 204370 204410 204331 204371 204411 204332 204372 204412` |
| 30 | 46 | `/candle terrain probe ground 204370 204410 204450 204371 204411 204451 204372 204412 204452` |
| 31 | 46 | `/candle terrain probe ground 204410 204450 204490 204411 204451 204491 204412 204452 204492` |
| 32 | 46 | `/candle terrain probe ground 204450 204490 204530 204451 204491 204531 204452 204492 204532` |
| 33 | 46 | `/candle terrain probe ground 204490 204530 204570 204491 204531 204571 204492 204532 204572` |
| 34 | 46 | `/candle terrain probe ground 204530 204570 204612 204531 204571 204613 204532 204572 204614` |
| 35 | 46 | `/candle terrain probe ground 204570 204612 204652 204571 204613 204653 204572 204614 204654` |
| 29 | 47 | `/candle terrain probe ground 204331 204371 204411 204332 204372 204412 204333 204373 204413` |
| 30 | 47 | `/candle terrain probe ground 204371 204411 204451 204372 204412 204452 204373 204413 204453` |
| 31 | 47 | `/candle terrain probe ground 204411 204451 204491 204412 204452 204492 204413 204453 204493` |
| 32 | 47 | `/candle terrain probe ground 204451 204491 204531 204452 204492 204532 204453 204493 204533` |
| 33 | 47 | `/candle terrain probe ground 204491 204531 204571 204492 204532 204572 204493 204533 204573` |
| 34 | 47 | `/candle terrain probe ground 204531 204571 204613 204532 204572 204614 204533 204573 204615` |
| 35 | 47 | `/candle terrain probe ground 204571 204613 204653 204572 204614 204654 204573 204615 204655` |
| 29 | 48 | `/candle terrain probe ground 204332 204372 204412 204333 204373 204413 204334 204374 204414` |
| 30 | 48 | `/candle terrain probe ground 204372 204412 204452 204373 204413 204453 204374 204414 204454` |
| 31 | 48 | `/candle terrain probe ground 204412 204452 204492 204413 204453 204493 204414 204454 204494` |
| 32 | 48 | `/candle terrain probe ground 204452 204492 204532 204453 204493 204533 204454 204494 204534` |
| 33 | 48 | `/candle terrain probe ground 204492 204532 204572 204493 204533 204573 204494 204534 204574` |
| 34 | 48 | `/candle terrain probe ground 204532 204572 204614 204533 204573 204615 204534 204574 204616` |
| 35 | 48 | `/candle terrain probe ground 204572 204614 204654 204573 204615 204655 204574 204616 204656` |
| 29 | 49 | `/candle terrain probe ground 204333 204373 204413 204334 204374 204414 204335 204375 204415` |
| 30 | 49 | `/candle terrain probe ground 204373 204413 204453 204374 204414 204454 204375 204415 204455` |
| 31 | 49 | `/candle terrain probe ground 204413 204453 204493 204414 204454 204494 204415 204455 204495` |
| 32 | 49 | `/candle terrain probe ground 204453 204493 204533 204454 204494 204534 204455 204495 204535` |
| 33 | 49 | `/candle terrain probe ground 204493 204533 204573 204494 204534 204574 204495 204535 204575` |
| 34 | 49 | `/candle terrain probe ground 204533 204573 204615 204534 204574 204616 204535 204575 204617` |
| 35 | 49 | `/candle terrain probe ground 204573 204615 204655 204574 204616 204656 204575 204617 204657` |
| 29 | 50 | `/candle terrain probe ground 204334 204374 204414 204335 204375 204415 204336 204376 204416` |
| 30 | 50 | `/candle terrain probe ground 204374 204414 204454 204375 204415 204455 204376 204416 204456` |
| 31 | 50 | `/candle terrain probe ground 204414 204454 204494 204415 204455 204495 204416 204456 204496` |
| 32 | 50 | `/candle terrain probe ground 204454 204494 204534 204455 204495 204535 204456 204496 204536` |
| 33 | 50 | `/candle terrain probe ground 204494 204534 204574 204495 204535 204575 204496 204536 204576` |
| 34 | 50 | `/candle terrain probe ground 204534 204574 204616 204535 204575 204617 204536 204576 204618` |
| 35 | 50 | `/candle terrain probe ground 204574 204616 204656 204575 204617 204657 204576 204618 204658` |
| 29 | 51 | `/candle terrain probe ground 204335 204375 204415 204336 204376 204416 204337 204377 204417` |
| 30 | 51 | `/candle terrain probe ground 204375 204415 204455 204376 204416 204456 204377 204417 204457` |
| 31 | 51 | `/candle terrain probe ground 204415 204455 204495 204416 204456 204496 204417 204457 204497` |
| 32 | 51 | `/candle terrain probe ground 204455 204495 204535 204456 204496 204536 204457 204497 204537` |
| 33 | 51 | `/candle terrain probe ground 204495 204535 204575 204496 204536 204576 204497 204537 204577` |
| 34 | 51 | `/candle terrain probe ground 204535 204575 204617 204536 204576 204618 204537 204577 204619` |
| 35 | 51 | `/candle terrain probe ground 204575 204617 204657 204576 204618 204658 204577 204619 204659` |

A column or row outside this table: send the `where` line as before.

### Probe 6: Fargodeep Mine's painted map

The mine has two floors, each a map of twelve tiles. The upper one (the game's map 38):

```
/candle terrain probe tiles 603267 603271 603272 603273 603274 603275 603276 603277 603278 603268 603269 603270
```

The lower one (map 39):

```
/candle terrain probe tiles 603279 603283 603284 603285 603286 603287 603288 603289 603290 603280 603281 603282
```

### Probe 2b: a cave placed from its minimap pictures

**Not Fargodeep Mine.** OpenMap places minimap pictures only for caves the game painted no map of, and Fargodeep
Mine has a painted map (probe 6). So the placed cave is another one. You do not have to stand near it: the probe
draws in its own box.

A crypt just south of Elwynn Forest, in Duskwood (11 pictures; cave 105 of the data). Type the lines in order:

```
/candle terrain probe cave 214491 150.5 68.9 128 2.897; 214494 312.1 94.1 128 2.897; 214495 214.8 101.7 128 2.897; 214493 331 206.2 128 2.897; 214489 64.5 113.7 128 2.897 0 2 0 1; 214488 16.3 203.7 128 2.897 0 1 -1 1
/candle terrain probe cave + 214492 27 220.3 128 2.897 0 8 0 1; 214496 97.7 243.8 128 2.897 0 1 -1 1; 214497 86 276.6 128 2.897 0 1 -1 1; 214487 3.8 265 128 2.897 0 1 -3 1; 214490 75.9 260.7 32 2.897
```

A larger one, the mushroom cave on the border of Elwynn Forest and Redridge (19 pictures, two different turns;
cave 92):

```
/candle terrain probe cave 215054 89.3 209.6 128 -0.654; 215055 167.2 108 128 -0.654; 215056 143.6 239.5 64 -0.654; 215058 220.3 189.1 128 -0.654; 215052 219.1 264.6 128 -0.654 0 2 0 1; 215053 204.6 118 128 -0.654 0 1 -1 1
/candle terrain probe cave + 215138 327.1 127.1 128 0.864; 215057 153.5 266.1 128 -0.654 0 1 -1 1; 215154 315.9 107.2 32 0.864 0 1 -1 1; 215160 388.4 127.1 32 0.864 0 2 0 1; 215150 269.8 138 64 0.864; 215164 389.1 96.7 64 0.864 0 2 0 1
/candle terrain probe cave + 215134 301.8 15.4 128 0.864; 215130 343.3 94.1 64 0.864; 215126 379.8 15.6 128 0.864 0 2 0 1; 215158 376.7 -4.1 64 0.864 0 1 -1 1; 215159 400.6 24.8 32 0.864; 215142 284.9 82.1 64 0.864 0 1 -1 1
/candle terrain probe cave + 215146 311.3 98.7 32 0.864
```

Each picture is `file x y side turn`, and `0 u1 v0 1` after it where the picture fills only part of its square.
x and y are yards east and south of the cave box's north-west corner; the turn is in radians, as OpenMap lists it.
Good: the rooms and tunnels join into one layout. Bad: pieces turned the wrong way, mirrored, or apart.

Flagged for a look: file 215101 (in caves 31 and 234 of the data, not in the two above). OpenMap ships a mended
copy of it because the game's own has "an opaque white block over its tunnel's mouth". Kobold DB ships the
game's number, not OpenMap's copy. `/candle terrain probe missing 215101` shows it on the right.
