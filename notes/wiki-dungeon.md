# The dungeon and raid pages (M1-046)

`KoboldsCandle/WikiDungeon.lua` (logic only, no game call), after `WikiFaction.lua` in the `.toc`. Prototype:
`docs/work/kobolds-compendium/prototype/sections/dungeons.js`, shots `dungeons_0.png` (list), `dungeons_1.png`
(Scholomance). Test: `tests/lua/wikidungeon_test.lua`. Scenes: `compendium-dungeon-list`, `-page`, `-lower`,
`-floor`, `-loading`, `-boss`, `-boss-lower`, `-loot`, `-loot-feet`, `compendium-raid-onyxia`, `compendium-raid-hyjal`.

## Ids

- Page kind `dungeon`, id = Candle's zone key: `"m306"` (a zone with a map number), `"d16597"` (a zone without one).
  `WikiDungeon.keyOf(id)` also takes the map number (306), the zone number or the instance id and returns the key.
- Variants of kind `dungeon` (fix round, 2026-12-13): `"boss:<encounter>"` the boss page (the prototype's
  dungeons:2, `dungeons_2.png`), `"loot"`, `"loot:b<encounter>"`, `"loot:n<creature>"` the Loot page (dungeons:3,
  `dungeons_3.png`). `WikiDungeon.variantOf(v)`. Both sit under their dungeon in the path (`crumbs`).
- Page kind `dungeons`: the landing (no id). Section `dungeons`; the tree lists "All dungeons and raids" and each
  instance (raids end in " (raid)").
- Which instances: Kobold DB's zones of kind dungeon or raid, not in the "unconfirmed" group, not hidden by
  `Model.placeHidden` (the six closed raids: Molten Core, Blackwing Lair, Zul'Gurub, AQ 20, AQ 40, Naxxramas).
  That is 28 dungeons and 3 raids (Onyxia's Lair, Hyjal Summit, The Barrow Deeps). A hidden one opens
  `Wiki.HIDDEN`'s page.

## Blocks and their data

| Block | Data | When missing |
|---|---|---|
| Sub line, lead | zone name, players, levels, boss count | each part "no data yet" |
| Door line | `DB.zone(key).entrance` (zone name from `DB.zone("m"..map)`), Compendium part `C.lockouts` | Key or quest to enter: always "no data yet" (the database has no keys) |
| Lockout | owner's ruling: raids weekly ("Weekly lockout (seen in game)"), dungeons none | "no data yet" without the Compendium part |
| Players | a dungeon: its normal-mode lockout row's `max_players` (reset 0: the same row the Lockout line words, so the page shows one count; 5, Blackrock Spire and Krol'dok Stronghold 10); a raid: `C.maxPlayers(map)` (Onyxia 40), else its row's. The game's Map.MaxPlayers is the instance's CAP (10 on 14 dungeons, 20 Sunken Temple): never shown for a dungeon (fix round of the wiring review, 2026-12-13). The fifth round's `maxPlayers` is the group size and equals the page on all 31 (26 dungeons 5, the two 10, Onyxia 40, Hyjal Summit and The Barrow Deeps no data yet; tested) | an old part with neither: "no data yet" |
| Levels | Quests part spawns in the zone, the prototype's rule (hostile, rank 0/1, ≥ 5 creatures, 15th to 85th percentile), marked `~` | fewer than 5 such creatures |
| Map | `NS.Dungeon.artFor` / `artMap` (Candle's own floor art) drawn small by `WikiMap.thumb`; floor picker; boss marks from `Dungeon.floorBossMarks`, numbered by boss order, faint when the floor is not sure; the big view is `WikiMap.show` | "Map: no data yet" (Hyjal, Barrow Deeps, any instance without art) |
| Bosses | `Dungeon.bossList` (Maps part, its list order); each row opens its boss page; creature through `WikiMap.bossNpcs` (below); level from `DB.npc`; place from the row's note, or the other picture set's floors | a boss with no creature: level and loot "no data yet" |
| Drops | `WikiData` creature facts per boss, merged by `WikiCreature.dropGroups` | "no data yet" |
| Boss fights | health (`WikiCreature.measured`), logged pulls and kills (`C.encounter`) | Abilities, damage and timings: always "no data yet" (owner: nothing shipped) |
| Monsters | the zone's non-boss spawns in the Quests part | none spawned |
| Quests inside | the zone's quests minus not-in-game and hidden | none |

## The boss page (`WikiDungeon.bossModel`)

Lead, the boss's own floors with its mark alone (floor picker when several), then the CREATURE page's own blocks:
`WikiCreature.model`'s Abilities and Drops over WikiData's facts of the boss's creature (the build waits on
`WikiCreature.workOf`), then Before / Next / Loot links. Info box: the creature's model, Boss (Dungeon, Order,
Creature: a link on to the creature page, Level, Rank, Place, Logged), Fight (Health; Damage and Timings "no data
yet"). A boss with no creature keeps its page; Abilities and Drops are "no data yet".

## The Loot page (`WikiDungeon.lootModel`)

Every boss's kill drops (the dungeon's job: one boss's facts at a time, the page refreshed as each lands), or one
boss's (`loot:b`), or one monster's (`loot:n`, WikiData's facts of it, asked when picked). Columns Item (quality
colour, icon), Slot, Type (`WikiItem.head` and its class words), Armour and DPS (`C.itemNumbers`), Chance and its
mark. Pickers: armour (All armour, Cloth, Leather, Mail, Plate) and slot in two rows (one row does not fit the
column; the second row marks nothing when the choice is in the first: `picker.noDefault`, an additive field of
`Wiki.lua`'s picker). Hidden items left out (`Wiki.hidden("item")`). The prototype's left column of bosses,
monsters and chests is the info box (right): All bosses, each boss with its count, up to 30 monsters inside by
spawn count; Chests from the part's `chestsIn` (section "Chests" below; "no data yet" without it).

## The boss's creature (`WikiMap.bossNpcs(names, maps, encs)`, the one resolver)

1. `KoboldDB.Compendium.bossNpc(encounter)` first, when the part has it (type()-checked, pcall; each of the boss's
   encounter numbers; a hidden creature refused). Not in the shipped part on 2026-12-13.
2. Else the exact name: a creature known to stand on the dungeon's maps (its zone, its instance map, its painted
   floors' map ids from `dungeonFloors`: Blackrock Depths' 243, Dire Maul's 235 to 240) first; then one standing on
   the door's map (`maps.door`; Polestar places City of Dalaran's creatures in Alterac Mountains); then one with no
   place known; a creature known to stand only elsewhere is never taken (City of Dalaran's Mana Elemental is not
   the world's 240352). Two or more left in the tier: plain text, no guess.
Counts (31 open instances, 272 bosses): 220 with a creature by name; 237 with a stand-in of `bossNpc` made of the
prototype's tie (the test's). WikiMap's map panel hands in the encounter numbers and the same maps too
(`WikiMap.bossCreatures`, M1-045 fix round): panel and page agree on all 272 (wikiprof_test).

## Boss order

Since the Compendium part's fifth round (data 2026121308, wired 2026-12-13, M1-053): `WikiData.orderBosses(rows)`
puts `Dungeon.bossList`'s rows in the order of the client's DungeonEncounter.OrderIndex of each row's own encounter
(`C.bossOrder(enc)`'s second answer; the first, the place among one mode's fights, is not used: a list mixes modes),
ties by encounter number, and numbers them again. That is the prototype's sort, so Blackfathom Deeps (Ghamoo-ra
first), Gnomeregan (Grubbis first) and Sunken Temple (Atal'alarion, Festering Rotslime, Avatar of Hakkar ...) now
match it. A row's other modes' encounters count only when its own has no order (Sunken Temple's Avatar of Hakkar is
3583 at 1000 and 492 at -500). One order everywhere: `WDg.bossRows` (the dungeon page, the boss page's Before / Next
and "boss i of n", the Loot page's groups and box, the landing's counts) and `WikiMap.bossesOf` (the map panel's
list and its numbered marks). Candle's own quest window (`Window.lua`'s boss list) keeps the Maps part's order.
Without the part or the call (or a failing one): the Maps part's list order, as before. Test: every open instance's
list never goes down in the prototype's OrderIndex (wikidungeon_test, section 3).

## Chests (fifth round)

- `C.bossChests(enc)` (The Seven 169243, King Gordok 179564, Prince Tortheldrin 179545): the chest's drops
  (`WikiData.objectDrops`: the part's `dropsBy("object")`, left-out items out) join the boss's kill drops in one list
  on the dungeon page's Drops and the Loot page's boss group (`WDg.withChest`, one line an item); on the boss page they
  are a group of Drops headed by the chest's name (the Quests part names none of the three: "object 169243", the
  prototype's words).
- `C.chestsIn(instance)`: the Loot page's box lists them under Chests by name (the prototype's `chestsOf`), each a
  link to `loot:o<object>` (loaded only when picked, as the prototype); a chest whose list is a level band's world
  drops (`C.pool("object", id)`) shows the one line "World drops for levels X to Y" (Dark Coffer 160845). 16 instances
  have chests (Blackrock Depths 11; none in the dungeons new in Forever or the raids). Without the calls: Chests "no data yet" as before.
- Scenes `compendium-dungeon-loot-chest`, `compendium-dungeon-boss-chest`.

## Scholomance's floors

The data's painted-floor boxes and every Scholomance boss place are of the picture set `ScholomanceOLD` (`other`
in `dungeonFloors`); Candle's art draws the newer `Scholomance` set, which the data marks unfit. When none of
Candle's floors has a box and the data's boxes are another folder's, the page draws that folder's floors
(`WikiDungeon.otherSet`, the same file test as Candle's own) with their marks (`dungeonBossFloorSpots`): 7 / 12 /
12 / 13 marks on floors 1 to 4, as the prototype. Places read "floor 1, 2, 3 or 4". The minimap view stays as the
last choice; a page opens on the painted floor with the most marks (the prototype's rule), the minimap view only
when no painted floor has one. Unsure in game: that the client knows `Interface\WorldMap\ScholomanceOLD\` files.

## Memory and slices

The spawn scan reads the Quests part's NPC strings 400 at a time (`WikiDungeon.scanStep`), keeps one small row per
creature that spawns in a dungeon (about 130 KB for all), and is freed 30 s after the player leaves the section.
A page's job: resolve the bosses, scan, then ask WikiData for one boss's facts at a time (WikiData keeps at most
four pages waiting). Leaving cancels the job and the waiting facts; coming back gathers anew.

## Differences from the prototype

- One column with the info box (the door's map thumbnail: a click is "Show on map") instead of layout B's two columns;
  Monsters below Bosses.
- The Loot "button" is a link line under the Door line; the Loot page's list of bosses and monsters is the info box
  (right), not a left column; its Chests (since the fifth round) carry no count until picked, as the prototype's. A
  boss whose loot is in a chest shows it on the boss page (the prototype's bossDrops reads only the creatures). The boss page's Before / Next are link lines.
- The landing's Zone picker is the page model's picker (All zones / My zone: doors on the player's map), not the
  prototype's drop-down of every zone.
- No "Quests that name it", no right-side counts on block heads.
- Names are the zone names ("The Deadmines", "The Stockade").
- Monsters come from the Quests part's spawns, not EG Link's instance spawns: counts differ.

## Unsure in game

Whether the client answers the floor art's file tests (else no Map), the marks' places on the small art,
players and lockout wording, and "Show on map" opening the right zone.
