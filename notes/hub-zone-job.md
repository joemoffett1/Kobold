# A zone's items and profession lines (`HubZoneJob.lua`, slice S08, ticket M1-067)

The rows behind the shelf's **Items** and **Professions** tabs. No ready list per zone exists for either, so they are
worked out a slice at a time. Logic only: no game call, no frame, no timer of its own (the caller steps the job).
The file's head is the one full list of fields; the contract text for `notes/hub.md` is at the foot of this note.
**Not seen in game.** Every number below was measured off-game (LuaJIT, the stand-in client, data of 2026-12-13).
Fix round after the review `docs/work/kobolds-compendium/research/own-window/review-S08.md` (same day).

## Use

```
local job = NS.HubZoneJob.start(map)      -- kept: the same zone again answers the same job, finished or not
job.step()                                -- one bounded slice; true while more is to do (call it from OnUpdate)
job.ready, job.done, job.total            -- creatures read of the zone's creatures; total 0 until they are listed
job.items, job.note                       -- the Items list as HubZoneJob.CUT cuts it, and its one note line
job.all                                   -- every item row, uncut
job.profs                                 -- the Professions lines
job.missing                               -- nil, or why items and recipes could not be read ("no data yet")
job.cancel()                              -- stops it and forgets it
NS.HubZoneJob.cut(job, "A")               -- another cut of the same job: rows, note
NS.HubZoneJob.apply(job, env)             -- owned / tone / have of the prof rows for this character (below)
NS.HubZoneJob.setClock(fn | false)        -- optional; without it the clock is SearchView's SV.realClock
```

Two zones are kept (`KEEP = 2`): the one shown and the one before, so going back is free. A third zone forgets the
oldest; an unfinished forgotten job is cancelled. A kept job read from other data (`WikiData.stale`) is not answered.

## What is read (only what the Compendium's pages read, so nothing left out of WoW Forever appears)

| Rows | From |
|---|---|
| the zone's creatures | `WikiPlaceData`'s `PD.scan(map)`, the same scan the Monsters / NPCs tabs and the zone page use (hidden creatures are not in it; shared, not re-read) |
| what each drops | the Compendium part's `dropsBy("kill" / "skin" / "pick", npc)` |
| what each sells | its `sellsBy(npc)`, plus the Crafts part's forever-db recipe vendor lines (`WikiData.foreverDbSells`' reading, turned round) |
| every item | passed through `WikiData.hidden("item")`, as the creature page does |
| world drops | the Compendium part's `worldDrop(item)` |
| zones an item is sold in | the Crafts part's `sellers[item]`, each vendor's first map |
| recipe lines | the Crafts part's `recipeItem` of an item given here; **the profession is the recipe's own** (`crafts.recipe[spell]`, as WikiProfData reads it: the First Aid manuals' item records carry skill line 2942, their recipes 129); left out when its spell is hidden |
| trainer lines | the Crafts part's `teaches` of a creature here: a trainer of a profession when it teaches one of its recipes (WikiProfData's rule) |
| node lines | `WikiProfData.nodePoints(prof, map)` (the profession page's zone pick) |

`hidden("craft", ...)` was dropped (review N1): `KoboldDB.hidden` has no such kind; a left-out craft is not written
into the Crafts part at all, and the job reads recipes only when the part's lists are current.
Not read: gathering done on a corpse (filed under a spell), fishing (no skill data), "Worth", "Worth a kill", auction
prices (no source; farming is on hold).

## The marks ("~": only the original game records it)

Each giver line keeps its mark (`C` counted, `F` seen in Forever, `G` the game's window, `~` the original game's).
An item row's `mark` is `"~"` when every line behind it is the original game's, else the best of C, F, G. Its `source`
writes `"~ "` before each part whose every line is the original game's: "drops from 31 creatures here; ~ sold by 2
vendors here". A rate is shown when one creature drops it: "(12.5%)", "(0.25%)", "(under 0.01%)" (it read "0%" under
0.05 %); the part's "~ " covers the rate. A recipe line's `mark` and `from` ("~ Pawani, The Crossroads") follow the
same rule; a vendor row's `source` too ("~ sells 81 things"). Node skills keep `levelText` "~ 150".

## The cut (review S1; the owner chooses, `HubZoneJob.CUT` is the one line)

| Cut | The rule | The Barrens | Orgrimmar |
|---|---|---|---|
| `"all"` | everything a creature here drops or sells | 1,356 | 838 |
| `"A"` | common or better; a drop kept at 1 % or more; every sold item kept | 914 (+442 note) | 766 (+72) |
| `"B"` | common or better; a drop at 1 % or more, or sold in fewer than five zones | 785 (+571) | 622 (+216) |
| `"C"` | common or better, no world drop; a drop at 5 % or more, or sold in fewer than three zones | 612 (+744) | 468 (+370) |
| **`"D"` (default)** | drops here only: common or better, no world drop, 5 % or more; then one row a vendor; note "+N world drops" | **98 drops + 48 vendors**, "+465 world drops" | **4 drops + 63 vendors**, "+92 world drops" |

B and C read "sold in N zones" as the distinct first maps of the item's vendors everywhere; the reviewer's counts (705,
551) used another reading. A drop of unknown rate (Drop Tables' "rate not known") is in "all" only. The note of A, B,
C is "+N more not listed".

**A vendor row** (cut D): `{ id = npc, kind = "creature", vendor = true, link = { kind = "creature", id = npc }, name,
type = its title ("Trade Supplies"), else "Vendor", source = "sells 81 things" ("~ " first when every line is the
original game's), goods = 81, mark, sell = nil }`. The columns show: Item = the vendor's name (the link opens the
creature page), Kind = its title, Comes from = "sells 81 things", Sells for = empty (`sell` nil and no `noSale`).
Rows: D's drop rows first (quality, then name), then the vendors by name. The shelf's data builder needs no change:
`job.items` is the cut list; it may add `job.note` as its `note` line.

The Professions list is not cut: the Barrens has 332 "Recipe sold" lines from seven vendors. Folding them by vendor
(about 20 lines) is the same question; not built until the owner has chosen for Items.

## owned, tone, have

`apply(job, env)`: `have` = `env.skill[profession]` (0 when `env.skillAll` is not false and it is not listed);
`tone = "red"` when it is 0 (every kind of line, trainers too: the spec reds a profession you lack) or under the
line's `level` (recipe and node lines); `owned` only from an `env.recipeKnown(spell)` answering true or false. **No env
has `recipeKnown` today**: whether the game tells an addon which recipes the character knows while the profession
window is shut is not established (spec part 5, line 17). Never guessed.

## Bounded work (measured 2026-12-13, `tests/lua/hubzonejob_test.lua`)

A step does one of: one slice of the zone's creature scan (`PD.SLICE`, 600 records: PD's own, not cut by our clock),
at most `SLICE` = 8 creatures, at most `FDB_SLICE` = 300 recipe items, at most `ROW_SLICE` = 120 item rows, or the
last step (trainer, node and vendor lines, the sorts, the cut: one piece, not cut by the clock; up to about 4 ms in
the Barrens). With a clock, creature and row steps also stop at `SLICE_MS` = 4 ms (one unit at least).

**The clock** (review S4): with no `setClock` call the job takes `NS.SearchView.realClock` (the game's
`debugprofilestop`, read in that file; `os.clock` off-game), so the cap is on in game without the drawer doing
anything. `setClock(false)` turns it off (tests); `setClock(fn)` hands another.

| Zone | Creatures | Steps | Longest step | Total | Rows |
|---|---|---|---|---|---|
| The Barrens 1413 (the worst of 75 zone maps) | 376 | 80 | 4.5 to 6.5 ms | about 145 ms | 1,356 items uncut, 146 shown (cut D), 477 profession lines |
| Orgrimmar 1454 | 259 | 61 | 3.8 ms | | 838 uncut (747 sold, 98 dropped), 67 shown, 20 trainer lines |
| a map nobody stands on | 0 | 23 | | | none |

The longest single step over every zone map, with the clock on, was 20.8 ms once: the garbage collector (the reviewer
measured the same, in a different zone each run; the slowest creature's lists read in 0.05 ms). At one step a frame
the Barrens fill in 80 frames.

**Memory** (review S5): when the job ends its working tables (`acc`, `seen`, the zone's creatures, the trainers, the
vendors, the vendors' maps) are let go; the job keeps its rows only. The test walks the step's upvalues to prove it.

## The Items tab's part (2026-12-14, `HubTabItemsData.lua`; `notes/hub-tab-items.md`)

Not seen in game. Added for the Items tab's design A; the profession lines and their row shape are unchanged (the
Professions tab reads them; `hubzonejob_test` 11 compares them, and the item rows, with and without the part).

- **New fields on every item row** (read from the Items part's record, `WikiData.head(s, 16)`: field 11 bonding, 13
  buy, 14 buy_count, 15 icon, 16 starts_quest; `kobold-db/notes/client-tables.md` "item"): `quest` (true: class 12, or
  binds as a quest item, bonding 4, or the item starts a quest), `bonding`, `buy`, `buyCount`, `icon` (the drawing asks
  the game instead). A "sell" line of `from` carries `stock` and `limited` from the part's `sellsBy`.
- **Added in the review's fix round** (same day): `startsQuest` (true: field 16), `slot`, `itemLevel`, `reqLevel`
  (fields 6, 7, 8; the Items tab tells same-named rows apart with them), and on a world drop `worldLevel` and
  `worldUp` (the Compendium part's `worldDrop(item)`: `level`, `upward` 1 = "and up"). `quest` keeps its meaning;
  the Items tab no longer files a class-12 item a vendor here sells under "Quest" (`notes/hub-tab-items.md`).
- **`job.tab`**: when `NS.HubTabItemsData` is loaded, the job hands it every row as it is made (`T.begin` on the first
  row slice, `T.add(tab, row)` once a row: at most `ROW_SLICE` rows a step), then one extra phase, `"tab"`, orders it
  one slice a step (`T.step`: whole category-and-quality buckets, `SORT_SLICE` 200 rows unless one bucket alone is
  larger) before the last step. Each call is behind a `pcall`: a failure costs the tab alone (`job.tab` nil,
  `job.tabFailed` the reason, said once through `NS.caught`); the job, its rows and its profession lines go on.
- **`HubZoneJob.peek(map)`**: the kept job of a zone or nil; never starts one (the Items tab's label asks it on every
  repaint, shown or not).
- Cost: The Barrens' part takes 9 ordering steps (the biggest bucket 233 rows; world drops are ordered too since the
  fix round), Undercity 3 (272: its white vendor gear), Orgrimmar 5, Western Plaguelands 2.

## Tests (`tests/lua/hubzonejob_test.lua`, needs kobold-db)

The Barrens: every item given by a creature of the zone and every creature's goods listed (read back from the part's
own lists), one row an item, the count, the order, the fields; the "~" part by part and on the row; rates under 1 %;
every recipe item's lines with the recipe's own profession (Manual: Strong Anti-Venom 6454); the working tables let
go. The cuts: each kept row passes its rule and each left-out row fails it, in the Barrens and Orgrimmar; D's vendor
rows and note; `HubZoneJob.CUT` drives `job.items`. No step over its slice; with no `setClock` a stand-in SearchView
clock stops a step at 4 ms. The kept-job rule, a stale job, cancel, an empty zone, no map, every hidden place; Orgrimmar;
Silithus (nothing hidden appears; an item and a creature made hidden disappear); lists of another build; `apply`;
every zone measured. Eleven mutations of the fixes (each "~" rule, the rate words, the recipe's profession, the
default clock, the tables let go, cut D's rule, its vendor rows, the trainers' red, `CUT` ignored): each turned the
test red.

## For notes/hub.md, the zone job

(The final text for the merger: it replaces `notes/hub.md`'s paragraph "The zone job", l.392 to 395.)

```
**The zone job** (`HubZoneJob.lua`, S08; every field at the file's head and in `notes/hub-zone-job.md`):
`HubZoneJob.start(map) -> job { map, ready, done, total, items, all, note, cut, profs, missing, step() -> more, cancel() }`.
It keeps two zones; a second start for the same zone answers the kept job, finished or not; a third zone forgets the
oldest (an unfinished one is cancelled: `step()` false, `ready` false; call `start` again). `done` / `total` are
creatures read of the zone's creatures. `missing` is nil, or why items and recipes could not be read (the Compendium
part absent or of another build): the job is then ready with trainers and nodes only. Read the lists when `ready`.
`HubZoneJob.apply(job, env)` sets `tone`, `owned` and `have` on the prof rows in place (call it once the job is ready
and again when the env changes). A step stops after `SLICE_MS` by SearchView's clock (`SV.realClock`) unless
`HubZoneJob.setClock(fn | false)` says otherwise; nobody has to hand a clock in.
`all`, every item row: { id, kind = "item", link = { kind = "item", id }, name, type, source, sell, noSale, mark,
  quality, count, droppers, sellers, best, world, zones, chance, chanceMark, from = { { npc, name, how, chance, mark } } }
  sell in copper; nil with noSale = true when the game buys it for nothing (draw "no sale"). mark is "~" when every
  line behind the row is the original game's, and source then writes "~ " before each such part ("drops from 31
  creatures here; ~ sold by 2 vendors here"). chance only when one creature drops it.
`items` = `HubZoneJob.cut(job, HubZoneJob.CUT)`, `note` its one line under the list. Cuts: "all", "A", "B", "C", "D"
  (notes/hub-zone-job.md); the owner chooses; "D" today: the drops of this zone (common or better, no world drop,
  5 % or more), then one row a vendor, note "+465 world drops". A vendor row: { id = npc, kind = "creature",
  vendor = true, link = { kind = "creature", id = npc }, name, type (its title, else "Vendor"), source ("sells 81
  things"), goods, mark, sell = nil }: drawn as an item row (the name opens the creature's page, "Sells for" empty).
`profs`, the shelf's "prof" rows, one of three kinds:
  recipe  { id = recipe item, kind = "recipe", link = { kind = "item", id }, prof, profId, what = "Recipe sold" |
            "Recipe that drops", name, level, levelText, spell, mark, from, count, owned, tone, have }
  node    { id = object, kind = "node", link = { kind = "profession", id = profId, variant = "nodes@<map>" }, prof,
            profId, what = "Herb node" | "Ore node", name, level, levelMark, levelText ("~ 150"), count, from, tone, have }
  trainer { id = npc, kind = "creature", link = { kind = "creature", id }, prof, profId, what = "Trainer", name,
            level = nil, recipes, upTo, from (its nearest named place; nil when none is known: "no data yet"), tone, have }
  The level column draws levelText (never the bare number: the "~" lives there). A recipe line's from carries "~ "
  when its mark is "~". owned: true "Yes", false "No", nil "no data yet" on a recipe line and empty on the others (no
  env tells it today). tone "red": the profession lacking (every line, trainers too) or its skill under level
  (recipe and node lines). have: the character's skill in that profession (nil when the env does not say).
Stub: never ready, 0 of 0, both lists empty, step() false.
```
