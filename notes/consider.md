# Quests to consider: the derivation (work item C1, agent C, 2026-11-17)

Built off-game only; nothing here has been seen in game. Owner's rule (`notes/quests-to-consider.md`, "Decided by
the owner"): rows are exceptions only, every exception is shown, no count, no weight, no ranking.

Files (all new): `tools/consider.py`, `tools/consider_notes.py`, `KoboldsCandle/Consider.lua`,
`tests/py/test_consider.py`, `tests/lua/consider_test.lua`, this note. Not wired into `tools/build.py`, not in the
`.toc`, nothing shipped. `python tools/consider.py [shipped.json] [--out DIR] [--zones m1436,m1413]` reads
the kobold-db workshop's live `out/quests/shipped.json` (`KOBOLD_DB`, else `../kobold-db`; until 2026-11-21 Candle's
frozen `tools/out/shipped.json`) and writes `tools/out/consider.json` and `tools/out/consider-report.md` (3.7 s).

## The rules as built

**Where a quest is done (its places).** For each objective, the spawn points of what it names: its NPC, its
object, or for an item the NPCs it drops from and the objects it is found in (vendors do not place anything).
Then, per map:

| Threshold | Value | Meaning |
|---|---|---|
| `LINK` | 3 map units | two spawn points this close are in one cluster (single link, grid hashed) |
| `PLACE_R` | 8 | a cluster is a place only when every point is within 8 of its middle (16 across at most) |
| `PLACE_SHARE` | 15% | ... and it holds at least 15% of that objective's spawn points on that map |
| `PLACE_CHANCE` | 2% | a drop source with a recorded chance under 2% does not place an item |
| `DROP_MAX` | 20 NPCs | an item dropping from more than 20 NPCs is a drop from anywhere: no place |
| main map | | when a quest's places fall on several maps, only its home zone's map counts (else the map with most points) |
| instance points | | spawn points at (-1, -1) (inside an instance) are not places |

A quest may have several places (two camps of the same mob, two objectives far apart). A target spread thinly
over the zone falls into one wide chain that is wider than 16 across, or into knots under 15%: it has no place and
makes no area. This replaces the first measurement's "middle of all spawn points" (which put the Barrens' roaming
mobs at the Crossroads).

**Hubs**: as `Model.hubs` (givers' first spawn on the map, single link within `HUB` = 6), over every quest of the
view. A quest belongs to the hub of any of its starters on that map.

**Areas**: every place of every quest on a map, linked when middles are within `NEAR` = 5, merged closest pair
first, and a merge is refused when the area would become wider than `AREA_W` = 12 (largest distance between two of
its places). So a chain of places cannot run across a zone.

**`also`** (an exception in an area): per area, group the quests by (hub, kind). The hub with the most quests
there owns it (two or more needed). Ordinary quests count first; a class / profession / seasonal / dungeon group
owns an area only when no hub has two ordinary quests there. **On a tie, every tied hub owns it** (each one's
quests are the other's exceptions). An exception is a quest with a place in the area that:
is not a quest of the owning hub; has the same kind as the owner group (`kind_key`: ordinary, or class with the
same class set, profession with the same skill, seasonal, dungeon with the same home); has a placed giver (an
item-started quest is picked up where the item drops, so it is left out); is within `LEVELS` = 5 of the median
level of the owner's quests there; does not need (transitively, preAll / preAny / parent) any of them; is not
repeatable (specialFlags 1); is takeable by the view's faction. One row per exception and owning hub (a quest
done in two areas of one hub is one row with two places). Only maps whose zone kind is `zone`.

**`before`**: a quest whose home is a zone needs (preAll, each one; or preAny when every alternative is homed
elsewhere) a quest homed in another zone or category, and that quest is not its lead-in (`breadcrumbFor` /
`breadcrumbs`). Both takeable by the faction.

**`back`**: B needs A for sure (preAll, or a preAny of one quest), A and B have places within `NEAR` on the same
map, A's ender stands at least `BACK_FAR` = 15 from that place or on another map, same kind key, neither
repeatable.

**`crumb`**: a zone's quest has a lead-in (`breadcrumbs`) whose giver stands on another map.

Not rows: "turned in outside the zone" (already a label).

## Counts (tools/out/shipped.json, built 2026-11-17)

| | Alliance | Horde |
|---|---|---|
| also | 123 (28 picked up in another zone) | 104 (26) |
| before | 148 | 146 |
| back | 23 | 36 |
| crumb | 37 | 26 |
| note | 0 | 0 |
| zones with a row | 43 | 40 |
| rows per zone: median, most | 6, 23 (Tanaris) | 6, 29 (The Barrens) |
| quests takeable / with spawn points / with a place | 3,853 / 1,657 (43%) / 1,216 (31%) | 3,551 / 1,665 (46%) / 1,217 (34%) |

The first measurement, on zones only: 127 `also` in 28 zones (A), 141 in 25 (H). The difference is not a
cleaner signal everywhere: some areas got more (several places per quest), the false chains are gone.

Rows per zone, Alliance: Elwynn 4, Westfall 11, Dun Morogh 21, Stranglethorn 19, Tanaris 23, Winterspring 23,
Western Plaguelands 21, Ironforge 18 (all `before`), Darkshore 16. Horde: Barrens 29, Stranglethorn 25,
Orgrimmar 22 (mostly `before`), Winterspring 22, Tanaris 19, Western Plaguelands 17. The whole table per zone is
in `tools/out/consider-report.md`.

## Westfall, Alliance (11 rows)

also (8):
- Keeper of the Flame (Captain Grayson, 30, 86) is done where 3 quests from near Farmer Saldean are (37, 52):
  The Killing Fields, Westfall Stew, Harvesting the Harvesters
- The People's Militia [14] (Gryan Stoutmantle) at the same Saldean area (37, 52)
- Humble Beginnings (picked up in Stormwind City) at the same Saldean area (37, 52)
- The Coast Isn't Clear (Captain Grayson) where 4 Sentinel Hill quests are (29, 49): People's Militia [14],
  Patrolling Westfall, Murloc Gills, The State of the Mines
- The Forgotten Heirloom (Farmer Furlbrow, 60, 19) where 3 Sentinel Hill quests are (48, 22): People's Militia
  [12], Red Leather Bandanas, The State of the Mines
- Harvesting the Harvesters (Ozwin Ironsprocket) and The Killing Fields (Farmer Saldean) at that same (48, 22)
  area: a TIE, Sentinel Hill and the Saldeans have three quests each there, so each is the other's exception
- Bewitchments and Glamours (Stormwind City) where 5 Sentinel Hill quests are (44, 69, Moonbrook)

before: Destruction in Deadmines needs Destruction in Deadmines (The Deadmines); Journey to Sentinel Hill needs
Welcome to Azeroth (Stormwind City). back: The People's Militia [14] then [17], both at (41, 69), the first
turned in 27 map units away.

**The first measurement's six, explained:**
- **Bewitchments and Glamours**: kept.
- **Poor Old Blanchy**: dropped. Its oats now place at (57, 17), next to its own giver; the nearest place of a
  Saldean quest is 7 to 8 away ((51, 23) The Killing Fields, (53, 24) Harvesting the Harvesters), over `NEAR`.
  The old rule put the Saldean quests at the middle of all their golems.
- **The People's Militia [12]**: still found, but at (48, 22) the Saldeans and Sentinel Hill tie and it is
  Sentinel Hill's own quest, so it is not an exception there; it is now one of the area's quests.
- **Collecting Memories, Oh Brother...**: dropped by the dungeon rule: both carry Wowhead's tag "dungeon" and home
  The Deadmines, and the area's quests are ordinary.
- **Destruction in Deadmines**: dropped: its giver Alba Fairmoon's FIRST spawn on Westfall's map is at Sentinel
  Hill (52, 53), so it is Sentinel Hill's own quest (her other spawn is at the Deadmines, 39, 84). `Model.hubs`
  uses the first spawn too.
- Added: Keeper of the Flame, People's Militia [14], Humble Beginnings, Coast Isn't Clear, Forgotten Heirloom and
  the two tie rows: each is a quest from another giver with a place inside one hub's area.

## The Barrens

Horde (29 rows; the first measurement had 18 `also` rows, 11 of them on one area of 13 Crossroads quests; the
proposal note says 24 rows). That area is gone: the largest Barrens area now holds 6 quests of one hub, and
Smart Drinks, Deviate Hides, Serpentbloom, Trouble at the Docks, Root Samples, Bruised Pride, Ishamuhale and Chen's
Empty Keg no longer hang on it.

also (17): Blood Shards of Agamaggan and Tribes at War (Mangletooth) where Mankrik's 3 are (52, 54); Consumed by
Hatred (Mankrik) where Taurajo's 3 are (44, 52); Chen's Empty Keg (Ratchet) where 4 Crossroads quests are (56, 26: Disrupt the
Attacks, The Disruption Ends, Supplies for the Crossroads, Chol'aruk) and where 5 quests from near Wizzlecrank's
Shredder are (54, 10); Gann's Reclamation, Revenge of Gann (two ids) and Field to
Clear where Taurajo's 6 are (47, 82); Harpy Raiders, Harpy Lieutenants, Serena Bloodfeather (Darsok Swiftdagger)
and The Demon Seed (Ak'Zeloth) where Vrang Wildgore's 4 are (43, 15); Echeyakee and Prowlers of the Barrens
(Sergra Darkthorn) at that same (54, 10) area; Ishamuhale (Jorn Skyseer) and Bruised Pride and Lion Hides
(Vrang Wildgore) where 2 quests from the WANTED poster near Ratchet are (62, 36).
before (3): In Nightmares needs The Glowing Shard (Wailing Caverns); Sergra Darkthorn needs The Hunter's Way
(Mulgore); Journey to the Crossroads needs Welcome to Azeroth (Orgrimmar).
back (6): Lost in Battle then Her Name Is Olgra (20 away, Mankrik); Blood Shards then Betrayal from Within (24);
Harpy Raiders then Harpy Lieutenants (20); Harpy Lieutenants then Serena Bloodfeather (22); Prowlers then
Echeyakee (15); Enraged Thunder Lizards then Cry of the Thunderhawk (18).
crumb (3): Report to Kadrak (Stonetalon) -> The Warsong Reports; Sergra Darkthorn (Thunder Bluff) -> Plainstrider
Menace; The Barrens Oases (Thunder Bluff) -> The Forgotten Pools.

Alliance (3 rows, all `before`): The Crone of the Kraul needs Lonebrow's Journal (Thousand Needles); In
Nightmares needs The Glowing Shard; Stepping Stones needs "... and that note you found" (Westfall). The first
measurement's two Alliance rows (Secrets of the Dreamers, Deviate Hides at the Wailing Caverns oasis) are gone:
Smart Drinks, Trouble at the Docks and Deviate Hides carry the dungeon tag, which leaves no hub with two ordinary
quests there.

## Assumptions (none confirmed in game)

- QuestieDB's spawn points say where a quest is done; a cluster is a place by the thresholds above (chosen by
  looking at Westfall, the Barrens, Dun Morogh and Stranglethorn, not checked in game).
- Drop chances are the original game's (`~`); they only decide whether a source places an item (2%).
- A giver belongs to the hub of its first spawn on the map (as `Model.hubs`); a giver standing in two places
  counts at the first only (Alba Fairmoon).
- Wowhead's "dungeon" tag and the home zone decide the dungeon kind; class quests by `classes` or a class
  category; profession by `skill` or a profession category; seasonal by category or the "world event" tag.
- Hub names: "near <the hub's giver of most of these quests>", preferring an NPC; an object's name is used when no
  NPC gives any ("near WANTED" in the Barrens).

## Cases I think are wrong or useless at the source

- Journey to Sentinel Hill needs Welcome to Azeroth (Stormwind City), and the Horde twin Journey to the Crossroads
  needs Welcome to Azeroth (Orgrimmar): character-creation quests, true and useless. Candidates for `DROP` once
  the owner says so (left in: the hand-written table must not be filled from memory).
- Continent maps carry the zone kind in the data (`m1415` Eastern Kingdoms has 6 rows, `m947` Azeroth exists):
  quests homed on a continent get `before` / `crumb` rows there.
- Orgrimmar 20 and Ironforge 18 `before` rows: mostly class and dungeon quests homed in a city with a prerequisite
  elsewhere (in Orgrimmar 8 rows need The Challenge, 9015, homed in Blackrock Depths). True; `Consider.lua` hides class
  rows from other classes.
- Dun Morogh 21: Coldridge Valley's two starting hubs (7 apart, just over `HUB`) are each other's exceptions
  (10 rows); Wolves Across the Border (an Elwynn quest) places in Dun Morogh because its item drops from wolves of
  both zones and the Elwynn wolves have no 15% knot.
- Camping "The Great Outdoors" (three race variants from Elwynn, Zephras Isle, Teldrassil) are `also` rows in
  Dun Morogh; `Consider.lua` hides them for races they are not for.
- Repeatable "A Donation of Silk / Wool" and Craftsman's Writs are not flagged repeatable (specialFlags) in the
  data; they produce no rows today only because their givers are not on the map.

## Consider.lua (pure logic)

`Consider.setData(t)` (the consider.json table; otherwise `NS.DataConsider`), `Consider.rows(zoneKey, env)`,
`Consider.forQuest(questId, env)`, `Consider.words(row, side)`, `Consider.matters(row, env, side)`. A shown row:
`{ id, kind, zone, text, quests = {ids in the order the text names them}, subject, dim, level, place, origin,
row }`. Hidden: subject done (or marked done), or not takeable (side, class, race; unknown env never hides);
`also` exception in the log, or every area quest done / untakeable; `before` prerequisite done (any-of: one);
`back` first or second done; `crumb` destination in the log, lead-in done or in the log; `note` its quest done.
Dimmed: grey (level < env.level - env.trivial, only when the game gave the range) or minLevel above env.level +
env.soon (3). Wording, e.g.: "Lost Lamb (from Old Farmer (60, 19)) is done where 3 quests from near Camp Leader
are (40, 23): Field Work, Field Pests, Field Hunt." No row says what to do.

**Packing later (for D3 / the data owner)**: `NS.DataConsider = { quests = { A = {[id] = {name, level, minLevel,
side, classes, races}}, H = ... }, A = { [zoneKey] = { rows } }, H = ... }` with numeric keys; drop `places`
(keep `place`) and `meta`. consider.json is 309 KB compact today; in the database it is the `consider` table plus
the `quest -> rows` index that `forQuest` builds lazily now. Quest names could come from `DB.quest` instead of
`quests` once it is packed with the data.

## Tests

- `tests/py/test_consider.py`: 69 checks, 0 failed (made-up zones: each kind and edge: level, follow-up,
  repeatable, faction, class beside ordinary, roaming target, item starter, two camps, 12 units outside, tie, one
  quest no area, near turn-in, any-of; place and area cuts; notes add / drop and seven failure messages; the real
  snapshot: counts per kind and per zone pinned in `PINNED`, rows only in zones, ids unique, no other-faction
  quest, Barrens without the false area, Westfall's 8 `also` rows with their hubs, coverage 25-40%).
- `tests/lua/consider_test.lua`: 54 checks, 0 failed.
- `python tools/build.py --test --no-build`: 39 passed, 0 failed, 2 skipped (crosscheck, roundtrip: need sources/).

## Lines for the planning session

- `.toc` (when C2 ships the data; harmless before, it shows no rows without data): `Consider.lua` after
  `Where.lua`; the data file (`DataConsider.lua`, another agent's) with the other `Data*.lua` before `DB.lua`.
  A new `.toc` file needs the game restarted.
- `tools/build.py`, after chain names (when it is wired):
  `if os.path.exists(os.path.join(TOOLS, "consider.py")): step("consider", [sys.executable, os.path.join(TOOLS, "consider.py")])`
  (a bad id in `consider_notes.py` exits non-zero with the message, so the build stops).
- `PLAN.md` section 7: "C1 Quests to consider (2026-11-17, off-game): `tools/consider.py` derives `also` / `before`
  / `back` / `crumb` rows per faction from the shipped records, placing a quest by its objectives' clusters of
  spawn points (link 3, at most 16 across, 15% share; items from more than 20 NPCs have no place); areas link
  places within 5 and never grow wider than 12; Alliance 123 / 148 / 23 / 37, Horde 104 / 146 / 36 / 26 in 43 and
  40 zones, median 6 a zone; `tools/consider_notes.py` (add / drop, empty); `Consider.lua` filters rows for a
  character. Not shipped, not in the window (C2). `notes/consider.md`."
- `CHANGELOG.md` under Added: "Quests to consider, the derivation: exceptions per zone (a quest done in another
  hub's area, a prerequisite from another zone, a quest that sends you back after a far turn-in, a lead-in that
  is lost), worked out from where objectives' spawn points cluster; the hand-written add / drop table; the logic
  that keeps only the rows that still matter to a character. Not shown in the addon yet."
- `CLAUDE.md`, Build and test: "`python tools/consider.py` writes `tools/out/consider.json` and
  `consider-report.md` (Quests to consider, `notes/consider.md`); `tools/consider_notes.py` is the third
  hand-written list (add / drop by quest id; never filled from memory)."
