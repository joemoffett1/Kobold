# The Compendium's page facts (WikiData.lua, ticket M1-037, 2026-12-12)

`KoboldsCandle/WikiData.lua` (`NS.WikiData`), in the `.toc` after `WikiList.lua`. Logic only: no game call, no frame.
Off-game tests only (`tests/lua/wikidata_test.lua`); NOT seen in game. The API is in the file's head comment. Nothing
calls it yet: the Compendium's creature and item pages will.

## What it gives

`WD.creature(id)` and `WD.item(id)` return one table, filled in place: the cheap part at once (the record, places,
dialogue, lessons, what a recipe teaches), the rest as `WD.step()` slices finish. `facts.ready`, `facts.wait[block]`,
`facts.progress` (0..1). Every list is an array of plain rows, sorted, for WikiList: drops and droppers by rate
(unknown rate last), goods and sellers by name, quests by level. A missing value is nil. A part that is not
installed: its blocks are nil and `facts.why[block]` says which folder is missing. The creature's type is not in the
shipped data (nil, with a reason). `opts.now = true` finishes at once (tests and tools only: a creature page is
40 to 80 ms of LuaJIT work).

Source marks (`WD.MARKS`, for WikiList's `source` column): `C` counted in WoW Forever by players (`n` = corpses
counted), `F` seen in WoW Forever, `G` read from the game's own window, `~` the original game's, not seen in Forever.

## Gathering lines filed under a spell (fixed 2026-12-13, after the review)

EG Link's readings of skinning, mining, herb gathering and opening are stored in the World part under the SPELL cast,
`x<spell>_<id><letter><chance>[n<count>]` (DataDrops.lua; SQLite `drops.how = 'spell<id>'`, `source_id` = the id),
with no letter saying whether the id is a creature or an object, and the two id ranges overlap (119 is Longsnout and
Abercrombie's Crate). The shipped data names none of these spells (Crafts holds crafting spells only), so
`WD.GATHER` sorts them by spell id (all 33 in the 2026-12-13 snapshot): Skinning 8613 / 8617 / 8618 / 10768 and Pick
Pocket -> a creature; Mining and Herbalism -> an object when the id is a shipped object, else a creature when it is
a shipped creature (Rock Elemental 92 is mined), else an object; the Opening / Unlocking spells -> an object always;
any other (Raptor Feather, Harvest Silithid Egg, ...) as Mining. `holderGuessed` marks a kind inferred with neither
table saying so. **Assumed, not confirmed:** this split; the workshop should say the kind (M1-041 `dropsBy`).

- Creature page: these lines now show, `how` = skin / pick / mine / herb / spell, `spell` set, in `dropBlocks`
  (Drops, Skinning, Pickpocketing, Mining, Herb gathering, Gathered with a spell). Stonetusk Boar: 29 drops, 6
  skinning lines (Light Leather 34.72 % of 72 corpses C and 43.75 % of 64 C under two skinning spells, 39.3 % ~ the
  original game's). A Forever line and the original game's line for one item both show, each with its mark.
- Item page: each dropper row has `holder` (creature / object / item / zone) and its name from that kind's table; a
  creature not shipped is "creature 123" with `nameKnown = false`. Light Leather: 442 droppers (408 skinning, 123
  filed under a spell, 54 named "creature <id>"), 29 contained in; opening spells' rows moved to `containedIn`.

## The queue

The page opened, or asked for again while it waits, last goes first. `WD.cancel(facts)` or `WD.cancel(kind, id)`
stops a closed page: marked `cancelled`, never filled further; asking again makes a new table. A read done when a page
opens (Q.npc, T.npc, C.trainer, C.teaches, I.item, C.sellers, C.recipeItem) is guarded: a damaged part leaves the
block nil with `why[block] = "could not be read: ..."`.

## Which way each part keeps its lists

| List on the page | Kept by the part | How WikiData gets it |
|---|---|---|
| creature: name, levels, rank, spawns | Quests `npc(id)` | forward, one decode |
| creature: lessons, trainer | Crafts `teaches(npc)`, `trainer(npc)` | forward |
| creature: dialogue | Text `npc(id)` | forward |
| creature: drops (kill, skin, pockets) | World keeps item -> droppers only | **reverse**: scan of DataDrops + DataDropsShared (pattern find per item string, parse only the hits) |
| creature: goods sold | Crafts keeps item -> sellers only | **reverse**: plain find of `[<npc>,` in the sellers strings |
| creature: quests it starts, ends, is the target of | Quests keeps quest -> people only | **reverse**: plain find of the id's digits, decode only those quests |
| item: record | Items `item(id)` | forward |
| item: dropped by, contained in | World `drops` string of the item | forward, parsed in slices (Aquamarine has 1,900 lines) |
| item: sold by | Crafts `sellers(item)` | forward |
| item: what a recipe teaches | Crafts `recipeItem(item)` | forward |
| item: made by, used in | Crafts keeps recipe -> product and materials | **reverse**: plain find, decode only those recipes |
| item: starts, reward of, needed for, given by | Quests keeps quest -> items | **reverse**: as for a creature |

Crafts' own `makes(item)` and `teachers(spell)` and World's `dropsFrom` build their whole reverse table in one call:
WikiData never calls them (the test does, as its reference).

## Slices, measured (2026-12-12, this machine, LuaJIT, best of three runs)

`WD.SLICE`: 600 strings or 80 KB looked at, 30 decodes, 600 drop lines, 120 rows a slice. With a clock passed in
(`WD.setClock(debugprofilestop)`, by the shell: this file calls nothing of the game's) a slice also stops after
`WD.SLICE_MS` (2 ms), checked every 4 to 32 units, so a slower Lua gives more, shorter slices. The test fails above
5 ms, cold (the first pages and indexes of a fresh process, clock passed in) and warm (best of three, no clock).
Assumed: the game's Lua is 3 to 5 times slower than LuaJIT here.

2026-12-13: the cold drop index had one 7 to 8.5 ms slice. Not the garbage collector (the same with it stopped): Lua's
string table doubling, because the builder made a string of each of its ~250,000 lines. It now parses in place;
cold longest 2.1 ms, the build 169 ms instead of 226. Cold run: creature 3715 2.25 ms, item 7909 1.6 ms, drop
index 2.1 ms, quest index 0.9 ms. Warm: longest 2.3 ms (creature 3715). A creature page costs ~60 ms in all (was
~45): the scan now also looks for the creature's id after a spell.

| Work | Slices | LuaJIT in all |
|---|---|---|
| a creature page (Wrathtail Sea Witch, 187 drops) | ~75 | ~45 ms |
| a quest giver (High Executor Derrington) | ~74 | ~40 ms |
| creature id 1 (the worst case for the digit prefilter) | ~250 | ~80 ms |
| an item page (Linen Cloth / Aquamarine) | 50 / 61 | 4 / 6 ms |

A creature page costs ~45 ms in all because three lists are found by scanning: in game that is a few frames to a
third of a second before drops, goods and quests show. That is the case for the indexes below.

## Whole indexes (`WD.build(name)`): built in slices, memory measured

| Index | Slices | LuaJIT | Memory |
|---|---|---|---|
| quests (npc / object / item -> quest, role, side) | 219 | 49 ms | 1.3 MB |
| recipes (item -> made by; item -> used in) | 42 | 8 ms | 0.6 MB |
| sells (npc -> item, source, stock, limited) | 24 | 8 ms | 0.9 MB |
| drops (how -> id/1024 -> id -> item, rate, n, source) | 420 | 211 ms | 12 MB |

The drop index keeps flat number arrays (4 values a line) bucketed by id / 1024: a table a row took about 140 MB
and 0.5 s in one go (the reviewer's measure). The buckets matter: one big table's rehash cost a single 4 to 9 ms
slice. One spike that remains outside WikiData: Lua's string table doubles as strings are made (seen once, about
4 ms, on the first cold run); a running game has the same.

Nothing builds an index unless asked. The game should not build the drop index at all: ask the workshop instead.

## What the workshop should precompute (for M1-041)

So the game never builds a reverse list. Same packed format as the parts (`KoboldDB.decode`), keyed by the id the page
opens with:

- `dropsBy[how][id] = "<item><letter><chance>[n<count>],..."`: how `k` kill, `s` skin, `p` pocket, `o` object, `i`
  container item, `f` fishing (id = ui map), `x<spell>` gathering; the line format of DataDrops.lua with the item in
  the place of the dropper, sorted by rate. The share-alike lines in their own file (`dropsByShared`, CC BY-SA 4.0),
  as DataDropsShared.lua is now.
- `sellsBy[npc] = "[[item,code,stock,limited],...]"`: the sellers lines turned round.
- `questsOf.npc[id]`, `questsOf.object[id]` = `"[[quest,role,side],...]"`, role `s` starts, `e` ends, `o` objective;
  `questsOf.item[id]` with roles `s` starts, `r` reward, `c` choice, `n` needed, `o` objective, `g` given; side
  `A`, `H` or nil (both).
- `recipesOf[item] = "[[made by spells],[[used-in spell,count],...]]"`.

With these every reverse list is one decode, and `WD` reads them where it scans today (one place each: the phases in
`WD.creature` and `WD.item` that call `scanPhase`).

## Tests

`tests/lua/wikidata_test.lua` (928 checks): 20 creatures and 20 items picked by rule from the newest snapshot
(`kobold-2026-12-13f.sqlite` since the part's fifth round) by `tools/wikidata_expect.py` (writes `tests/lua/wikidata_expect.lua`; run it again on
a newer snapshot), pinned loosely (names, levels exactly; counts within a quarter; 80 % of samples) and six drop lines
an id with rate and mark straight from SQLite (an item's droppers also with holder kind and name; the script sorts
spells by their NAME, WikiData by id, so the two do not share a mistake); the same 40 ids exactly against the shipped
files through the parts' own readers; Stonetusk Boar's skinning line and every dropper of Light Leather; sliced = at
once = from the indexes; promote, cancel, no late rows; damaged parts; each part absent; no global but Lua's,
`KoboldDB` and the namespace; cold and warm timing and memory. If Kobold DB
is mid-rebuild the test waits and retries loading (6 times, 10 s).

## Not known, to check in game

- The 3 to 5 times slower game Lua is assumed, not measured: `/candle wiki probe` (M1-032) measures the game's own
  speed on a similar job.
- How many slices a frame the shell can afford.
- The quest roles use the Alliance record and the Horde one; a row's `side` says when a link is one side's only.
  `questsH` holds only the Horde records that differ (938 of them), so a quest with no Horde record is both sides'
  (`side` nil); before the review of 2026-12-13 those were all marked "A". The quest's own race limit is not read:
  a Horde-only quest with one record still has `side` nil.

## 2026-12-13: the Compendium part (ticket M1-053)

`KoboldDB_Compendium` (M1-041, the workshop's `notes/compendium-part.md`) is an optional part since this ticket: the
`.toc` names it under `## OptionalDeps`, and the workshop's `seed/parts.json` carries it in Candle's download. Without
it everything works as before (every test above runs without it; section 9 of `wikidata_test.lua` loads it).
Off-game tests only; NOT seen in game.

**Additive only.** No field WD returned before was renamed or removed. New fields, each nil when not known, each fact
with its mark (`C` counted in Forever, `F` seen in Forever, `G` the game's own tables, `K` worked out by Kobold DB,
`~` the original game's, not seen in Forever):

| On | Field | What |
|---|---|---|
| both | `hidden`, `hiddenWhy` | `WD.hidden(kind, id)`: true and `"closed"` / `"junk"` when the part leaves it out; false without the part. A page shows "Not known to be in WoW Forever" |
| both | `why.measured` | the reason the part's facts are missing (`WD.WHY.Compendium`: not installed) |
| creature | `name`, `nameMark` (`F`), `nameSource` (`eg-link` / `polestar`), `fromCompendium` | a creature the Quests part lacks (3,137): its English name; `why.basic` is then cleared |
| creature | `places` | for such a creature, one place `{ map, zone, count = 1, points = { { x, y } }, mark, source }` (the same shape as before, two new keys) |
| creature | `type`, `typeMark` (`G`), `family`, `familyMark` | the client's Creature table. **Known for only 479 creatures** in the database (Timber Wolf has none): `why.type` says so |
| creature | `friendlyTo` (`"A"` / `"H"` / `"AH"` / nil), `friendlyMark` (`K`), `sideFixed` | the side it is friendly to after the workshop's fix: `sideFixed = true` = the npc table said "both" but it has a kill list and serves nobody: attackable (239 creatures). Without a kind row, `friendlyTo` copies `side` (the Quests part's, no mark) |
| creature | `reactSeen = { side, react, mark = "F" }` | the reaction our collector saw, raw |
| creature | `battlemaster` | true for a battlemaster |
| creature | `levelsSeen = { lo, hi, n, mark = "C" }` | the levels EG Link's combat readings saw, n readings |
| creature | `nearest = { name, place, dist, map, x, y, mark = "K" }` | the nearest named place within 6 map percent |
| creature | `combat = { { level, spawns, health (list), healthMax, healthSeen, meleeLow, meleeHigh, meleeHits, mark = "C" } }` | per level seen, level ascending; level 0 = readings with no level (all levels together). A boss: health only (owner, M1-019-D2) |
| creature | `seen = { players, spawns, deaths, mark }`, `mana` (list), `manaMark` | how often EG Link's players saw it; its mana where measured |
| creature | `xp = { { characterLevel, creatureLevel, xp, kills, mark = "C" } }` | XP a kill gave, by character and creature level |
| creature | `casts = { { spell, name, school, schools, castMs, starts, successes, kills, perKill, mark = "C" } }` | spells cast. `name` only where the Crafts part knows the spell (crafting spells): today always nil, use the game's spell name. `schools` = the mask as names (`WD.schoolNames`). A boss: spell, school, cast time only |
| creature | `original = { armor, resist = { holy, fire, nature, frost, shadow, arcane }, respawnMin, respawnMax, mark = "~" }` | the original game's (CMaNGOS), not seen in Forever. `armor` nil where the workshop doubts it (`armor_doubt`, Ghamoo-ra 4887) |
| creature | `fights = { { encounter, instance, pulls, kills, players, runs, mark = "C" } }` | boss fights EG Link saw: the encounters the Maps part's boss lists name after this creature (a plain find of the name; Edwin VanCleef: 7 pulls, 7 kills) |
| item | `armor`, `dps`, `numbersMark` (`G`) | the list columns (10,353 items) |
| item | `durability`, `durabilityPlayers`, `durabilityMark` (`C`) | maximum durability EG Link's players saw |
| item `droppedBy` row | `nameMark`, `nameSource` | a creature the Quests part lacks, named from the part (Light Leather: 53 of the 54 "creature <id>" rows get a name, 0 left) |
| item `droppedBy` row | `holderFrom` (`"part"` / `"guess"`), `spellName` | where a gathering line's kind came from, the spell's name ("Skinning") |
| item `soldBy` row | `nameMark` | as for droppers |

New calls: `WD.hidden(kind, id)`, `WD.compendium()`, `WD.gatherOf(spell, id)`, `WD.gatherSpells()`,
`WD.creatureFacts(f, id)` (used by `WD.creature`), `WD.schoolNames(mask)`, `WD.foreverDbSells(npc, hits)`,
`WD.READY_MADE`; `WD.index(name)` gives a fourth value, `fromPart`.

### Gathering rows: the part's spell table

`WD.gatherOf(spell, id)` asks the part's `gather(spell)` / `gatherHolder(spell, id)` (EG Link's evidence of what each
spell was cast on) and falls back to the guess (`WD.GATHER`, `WD.holderOf`, kept unchanged) when the part is absent
or lacks the spell. Every one of the 739 (spell, id) pairs in the World part is answered by the part. They differ from
the guess in two, both bugs of the guess (`wikidata_test` pins them; a new difference fails the test):

- Mining 10248 on 2734 (Ridge Stalker Patriarch): the guess says object (an object 2734 exists), EG Link saw it
  mined as a creature.
- Unlocking 1277271 on 257017: the guess said "open = always an object"; EG Link saw it done on a creature.

The guess also has no entry for 4982, 5166, 5316, 6805, 8386 (Pillar Delving, Harvest Silithid Egg, Raptor Feather,
Dousing, Attacking): it falls to its "spell" rule, which happens to agree with the part on every id.

### The ready-made lookups

With the part, a page reads its ready-made reverse lists instead of scanning (`WD.READY_MADE = false` turns that off):
quests (`questsOf`), recipes (`recipesOf`), goods sold (`sellsBy`, plus the forever-db recipe vendor lines, which
ship in Crafts only: `WD.foreverDbSells` looks at Crafts' sellers of the ~2,000 recipe items) and drops (the part's
`dropsBy` strings, read directly). Drop Tables' share-alike lines are still found by a scan of the World part's
`DataDropsShared.lua` alone (1,810 strings, a few slices): the part's own `dropsBy()` turns that whole file round on
its first call, 1.5 MB kept and 1.8 MB of garbage, so WikiData does not call it. `WD.build(name)` with the part is
"ready" at once, `fromPart`, nothing built. The part refuses its lists when an installed World, Crafts, Quests or Items
part is of another data build (its `listsCurrent()`, added by the workshop the same night); WikiData then scans and
builds as without the part (`readyMade()` asks it first). `wikidata_test` section 9: 55 pages are identical both ways.

Measured 2026-12-13 (LuaJIT 2.1, this machine; `wikidata_test.lua --measure`, a fresh process each, a cold start; the
item page of Light Leather 2318 then the creature page of Wrathtail Sea Witch 3715, a slice at a time, no clock;
the part as rebuilt late that night, with its search list):

| Way | Data loaded | Garbage made | Kept after | Time |
|---|---|---|---|---|
| without the part (scans, today's way) | 19.9 MB | 1.1 MB | 0.8 MB | 44 ms |
| with the part (ready-made lists) | 27.3 MB (the part: 7.4 MB) | 1.4 MB | 0.95 MB | 6 ms |
| without the part, the four lists built first (`WD.build`) | 19.9 MB | 34.5 MB | 16.5 MB | 196 ms |

So for two pages the part saves time (about 7 times faster), not memory: the scans make little garbage. What it saves
is the built lists (16.5 MB kept, 34.5 MB of garbage); the 197 MB of garbage seen in game came from building
everything at once. Its cost is its own 7.4 MB loaded at login.

The part's lists leave out what it hides: a quest it hides is not in `questsOf`, a craft whose product it hides is
not in `recipesOf`. WikiData drops the same rows on the built path (`quests` of both pages, an item's `usedIn`) so
the two ways agree; without the part `WD.hidden` is false and nothing is dropped.

Review fix (2026-12-13): the World part's own lines still name left-out content (297 left-out items, 6,409 lines of
left-out creatures, e.g. Gurubashi Headhunter 11351 on Mageroyal 785), and these reach a visible page by every path,
ready-made or not: an item's `droppedBy` / `containedIn` (read from World directly), `soldBy`, and a creature's drops
and goods on the scan and built paths. `WD.dropHidden(list, field, kind)` now removes them, and `WD.craftHidden(spell,
C)` leaves out a craft whose product OR any material is left out (the workshop's `closed_craft` rule; Runecloth 14047
listed craft 30021 by scan, not ready-made). `wikidata_test` section 9 pins both and simulates a refused part
(`listsCurrent` false: built again).

### Search

`SearchView` asks `WD.hidden` for every name at index build, as before. With the part, its junk list replaces the
temporary junk rule (`SV.junkName`) for creatures and items; quests keep the rule (the part lists no junk quest). Without
the part the rule is the fallback, unchanged. Checked: no name the rule calls junk is missed by the part's list.

## 2026-12-13: the part's fourth round

- Creature type: `kind(id).type` with a mark from its source, `WD.kindMark(type_mark, type_from)`: the original game
  (`original`, `cmangos`) "~", a sighting "F", the game's tables or cache "G". The creature lead says "beast ~" and the
  info box's Kind "Beast ~" for a type read from the original game.
- `WD.itemLimit(item)`: the part's `limitOf` worded "Unique-Equipped: <name> (<qty>)" (flags & 1) or "Unique: ...";
  the item info box's Item group shows it after Binds.
- A page's facts remember what they were read from (`facts.of`: the part, else the core); a page read before the
  part loaded is not handed out again once it is there.
- **The one check of every kept list** (fix round of the wiring review, 2026-12-13): `WD.dataOf()` (the Compendium
  part's table, else Kobold DB's core, else false) and `WD.stale(kept)` (`kept.of` differs). Used by WikiData's pages,
  WikiClassData's cache, WikiDungeon's instance list, spawn scan and landing rows, WikiFactionData's list and rep index
  (its rows are kept by the index's gen), WikiPlaceData's kept lists and level index (a change calls `PD.reset`),
  WikiProfData's state and WikiPvpData's lists. In the game the part is in `## OptionalDeps` and loads first, so this
  guards a late load or test order, not play. `wikipages_test` section 10 builds each before the part, lets it arrive and
  checks the next read is fresh (each check fails when its key is dropped: proved on a scratch copy). SearchView keeps its
  own check (the parts' count, the hidden function, the part's presence): its index covers every part, not just this one.
- Kobold DB now packs no left-out content into any part: items 21436, 21438, 22198 and Lord Kazzak 12397 are gone,
  Aquamarine 7909's containers fewer. `wikidata_test` pins this as rules (`LEFT_OUT_NOW`, and every sampled member a
  page lost must be one the part hides), not counts; the expectations file was not regenerated (its snapshot is older
  than the part; regenerating needs a new snapshot from the workshop).

## 2026-12-13: the part's fifth round (data 2026121308, snapshot 13f)

New calls, each the one guarded path (type()-checked, pcall; nil / unchanged without the part or the call):
`WD.bossOrder(enc)` -> n, OrderIndex; `WD.orderBosses(rows)` (a boss list in the client's OrderIndex of each row's
own encounter, ties by encounter number, renumbered; WikiDungeon and WikiMap's panel: `notes/wiki-dungeon.md`);
`WD.bossChests(enc)`, `WD.chestsIn(instance)`, `WD.objectDrops(object)` (a chest's drops as page rows, left-out items
out, at most `WD.KEEP_CHESTS` lists kept), `WD.objectName(id)`; `WD.seenItem(item)` (an item page the Items part lacks
opens with the part's name, `f.nameMark` F and `f.seen = { craft, mark }`); `WD.serviceInfo(npc)` (a creature the
Quests part lacks takes title, levels and side from it: `f.serviceMark` F).

Expectations: `tools/wikidata_expect.py` run on `kobold-2026-12-13f.sqlite` (was 13c). Every changed line of
`tests/lua/wikidata_expect.lua` judged an intended data change:
- the snapshot name (2 lines);
- trainers: Mathrengyl Bearwalker 4217 out, Sheal Runetotem 3034 ("trainer") and Kym Wildmane 3036 ("class trainer")
  in: the Quests part now carries QuestieDB's trainers, so lower ids rank first; with two trainer picks the list's
  20th, the elite Mine Spider 43, falls off;
- "most levels seen": Ribbly's Crony 10043 out, Lava Spout Totem 6017 in (seen in Forever is never left out);
- creature types: 8996, 8904, 54, 60, 69, 4887, 14123, 920 now have a type (and family): `npc_kind` has a type for
  7,517 creatures (479 in 13c); "type known" now picks the lowest ids, Flesh Eater 3 and Kobold Vermin 6, instead of
  the Deer 883 and Ragged Scavenger 1509;
- "most armour": Jagged Obsidian Shield 22198 out (closed content, left out since the third round), Premier High
  Warlord's Shield Wall 272591 in.
Pinned by name besides (the database agent named it): the Deer 883's nearest place is Maclure Vineyards.
