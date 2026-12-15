# Kobold DB: one database for every Kobold addon. A proposal (2026-11-17)

**Status: DECIDED (owner, 2026-11-17: "Ill go with recommendations for all on the DB side"). All twelve
questions at the end are answered with the recommendation. Nothing is built yet; "Order of work" step 1 is
next, when the owner says to start.** The counts come from the two addons' shipped
data and from the Forever client's own tables, downloaded today from wago.tools (build 1.60.1.70938, the build
the owner plays) into `sources/dbc/` with `tools/fetch_dbc.py`.

The owner, 2026-11-17: "we are now on 2 addons. both being kinda similar in scope to where we want to act as a
database and then perform transformations on that data. I think we should make a Kobold DB which all the addons
would use their own portion of that data ... this would allow us to not have to get information multiple times.
We can attempt to gather everything we can think we'd need and organize it in a nice way that all of our addons
could call from."

## The recommendation

1. **One workshop, one database, one data addon.** A new repo holds every source, every fetch script, every
   reading collected from the game and one build. The build fills a real database with tables (a SQLite file,
   Python's standard library, no new dependency) and packs from it the addon `KoboldDB`, which Kobold's Shiny,
   Kobold's Candle and any later addon list as a dependency.
2. **Facts in the database, logic in the addons.** The database says what is (an item's vendor value, a recipe's
   materials, where a quest giver stands). Routes, profit, quest states, advice and windows stay in the addon
   that owns them.
3. **The game's own ids are the keys** (item id, spell id, quest id, NPC id, object id, map id, faction id,
   skill line id), one row per id, the two factions inside the row. Names are never keys.
4. **One value per fact in the addon, and that value is the truth** (owner, 2026-11-17). The workshop keeps
   what every source says and decides between them with one order for both addons: the game > the client's
   tables > authored fixes and player traces > Wowhead's Forever pages > other sites > the original game's data.
   Only the winner is shipped.
5. **One collector and one saved store** in the data addon, so a vendor, a trainer or a quest read by either
   addon is read once and both see it.

## Decided by the owner (2026-11-17, after reading the first version)

- **One value in the shipped database.** "For our workshop area thats fine but in the database thats on the
  addon I'd want 1 value and that to be the source of truth."
- **When the game differs, update and note it in the addon**; a later database release carries the correction
  and the note goes away. See "When the game disagrees" below.
- **Everything that can come from the game does**, "including scanning/mining more data that we already have
  just to confirm its correct". See "Confirming from the game" below.
- **No table for what a row already says.** Who starts and ends a quest is in the quest row; a lookup the other
  way is an index the build makes. The same goes for every reverse lookup.

## Why now: what the two addons already duplicate

| Fact | Kobold's Shiny has it as | Kobold's Candle has it as |
|---|---|---|
| Items (name, vendor value) | `Data.lua` items, `KoboldsShinyDB.sell`, 3,990 ids | `DataItems.lua`, 6,538 ids, names only |
| NPCs with a place | `Places.lua` (trainers, vendors: name, zone, x, y, side) | `DataNpcs.lua` (7,011 with spawn points) |
| Vendors: who sells what | `vendors.json` (original game), merchants read in game | `item.vendors` (ids from QuestieDB) |
| Zones and maps | English zone names as text | 121 zones keyed by map id |
| Factions, reputation | Durotar Supply and Logistics and one more, by hand | 144 factions by id |
| What the game showed | `KoboldsShinyDB.collect` | `KoboldsCandleDB.collect` |
| Wowhead fetch, source checkouts, build and tests | one set of scripts | a second set |
| The window kit | `LedgerUI.lua` | `CandleUI.lua` (a copy) |

The Shiny writs are quests and its crates are hand-ins at quest NPCs: the two subjects already overlap.

## What the client's tables add (measured today)

58 tables are on disk (53 fetched today, none refused, 19 MB). Four checks against what we already trust:

- **Recipes**: all 2,084 of Shiny's recipes are in the client's `SkillLineAbility` by spell id. **Materials and
  counts are identical for all 2,084** (`SpellReagents`); yellow is the same for 2,082, grey for 2,062 (22
  differ: Coarse Grinding Stone grey 75 in Shiny, 90 in the client; to check in game). The client lists 580 more
  profession spells Shiny does not have. Learn levels are not in the client (server side, as Shiny's notes say).
- **Quest XP**: the client's `QuestXP` table (quest level x seven tiers) holds the base figures the two sweeps
  measured. 4,096 of the 4,474 XP figures confirmed by the game are exact entries of the quest's level row (The
  People's Militia, level 12: tier 5 = 910); 99 more are a tier times 2, 2.5 or 3; 279 (dungeon quests mostly)
  are not in the table. So for most quests XP is "level + tier", and a tier is one small number.
- **Items**: `ItemSparse` has 19,325 items with name, quality, item level, required level, vendor sell and buy
  price, stack, bonding, required skill, and gear statistics. Minor Mana Oil: sell 5s, as the owner saw in game.
  6,654 are new in Forever (id from 200,000); 3,043 of those have a vendor value. Shiny's notes list about 750
  new items with no sell price: this table is where they would come from.
- **Legacy talents and Merchant's Favor have ids**: Working Overtime is spell 1225451, Performance Bonus
  1225456, Master Chef 1225457, Bartering 1225459, Diplomat 1225485; Merchant's Favor is currency 3402. Shiny
  matches these by English name today. The client holds one fixed value per talent (Working Overtime 10, Master
  Chef 30, Bartering -10, Performance Bonus 15, Diplomat 10), which is the sentence the tooltip shows at every
  rank: the value per rank is still only knowable in game (Master Chef is 50% at 5 of 5 by the owner's crafts).

## The tables

`K` = primary key. "Have" = already in one of the addons. "Client" = the downloaded tables. "Game" = read by a
collector or a sweep. `~` = original-game data until something better confirms it.

### Things

| Table | K | Columns | Have | Can add |
|---|---|---|---|---|
| `item` | item id | name, quality, class, subclass, slot, item level, required level, stack, bonding, sell, buy, icon, starts quest, teaches spell, required skill and rank, races, classes, set, new in Forever, renamed from | Candle 6,538 names; Shiny 3,990 with values | Client: all 19,325 (`ItemSparse`, `Item`, `ItemEffect`). Game: sell value on every scan |
| `item_stat` | item id | armour, damage, speed, the stat lines | none | Client (`ItemSparse`); for a later gear addon |
| `spell` | spell id | name, cast time, cooldown, icon | Shiny: cast time per recipe | Client: 32,491 (`SpellName`, `SpellMisc`, `SpellCastTimes`, `SpellCooldowns`) |
| `npc` | NPC id | name, title, level min and max, rank, side, what it is (vendor, trainer, quest giver, flight master, innkeeper) | Candle 7,011; Shiny about 600 trainers and vendors | QuestieDB has every NPC, not only quest ones; game positions |
| `object` | object id | name | Candle 1,028 | QuestieDB all; client `GameObjects` 1,526 placed ones |
| `quest` | quest id | Candle's record (PLAN 3.4), one row per id with the faction differences inside | Candle 5,543 | Client `QuestV2`: 6,626 ids (about 1,080 we do not ship) |
| `faction` | faction id | name, side, parent, starting standing | Candle 144 | Client `Faction` 253, `FactionTemplate` |
| `skill` | skill line id | name, kind (profession, secondary, class, weapon), ranks and caps | Shiny: nine professions | Client `SkillLine` 154 |
| `currency` | currency id | name, cap | Shiny: Merchant's Favor by hand | Client `CurrencyTypes` |
| `talent` | spell id | name, kind (class, Legacy), ranks, value per rank, seen in game | Shiny: 4 Legacy talents by name | Client: class talents in `Talent` (432); Legacy talents are spells (ids above), values per rank from the game |
| `race`, `class` | game id | name, side | Candle: its own 1 to 10 index | Client `ChrRaces`, `ChrClasses` |

### Where things are

| Table | K | Columns | Have | Can add |
|---|---|---|---|---|
| `map` | map id | name, parent, kind (world, continent, zone, city, dungeon, raid), area ids | Candle 121 zones, 45 with art | Client `UiMap`, `Map`, `AreaTable` (1,404 areas and sub-zones) |
| `place` | number | map, x, y, name, kind (town, camp, hub) | Candle: hub names from the game | Client `AreaPOI` 372 named places |
| `spawn` | (kind, id, map) | points; walking paths | Candle: every quest NPC and object | QuestieDB for the rest; game positions |
| `area_trigger` | id | map, x, y, radius | none | Client `AreaTrigger` 333 (explore objectives) |
| `flight_point` | node id | name, map, x, y, side | Candle: 74 seen in game | Client `TaxiNodes` 101 (the game's word for a flight master's point is "taxi node") |
| `flight_route` | (from, to) | fare, length of the flight | none | Client `TaxiPath` 328 (which two points connect, and the fare), `TaxiPathNode` 10,965 (the line flown, so its length) |
| `link` | number | from map, to map, kind (border, boat, zeppelin, tram) | none | by hand + the collector's zone crossings |
| `reveal` | map id | the map pieces that lift the fog | Candle 45 maps | done |

### Who gives what

| Table | K | Columns | Have | Can add |
|---|---|---|---|---|
| `sells` | (NPC, item) | price, currency, limited stock, side, seen in game on | Shiny: original-game list + game readings; Candle: ids | Game: every vendor window opened |
| `teaches` | (NPC, spell) | fee, skill needed, seen in game on | Shiny: rule by trainer rank + four windows read | Game: every trainer window opened |
| `drops` | (source kind, source id, item) | chance, count, measured kills | Candle: ids only | Sites (to be judged per source); game: a loot counter |
| `disenchant` | (quality, kind, item level band, item) | chance, min, max, measured casts | Shiny: tables from memory `~` + its log | Client `ItemDisenchantLoot`: the 54 bands; game log |

Who starts and ends a quest is not here: it is two columns of `quest` (lists of NPC, object and item ids).

### Crafting

**How `recipe` differs from `spell`.** To the game every craft is a spell: making an Elixir of Minor Defense is
spell 7183, in the same list as Fireball and every talent. `spell` is the row every spell has (name, cast time,
cooldown, icon). `recipe` is the extra columns only a craft has (profession, item made, materials, colours, learn
level, where it is learned), under the same id. Of 32,491 spells 2,664 are crafts, so those columns would be
empty on 92% of `spell`. Nothing is stored twice: a recipe's name and cast time are read from its `spell` row.
`skill` is the profession itself (Blacksmithing is skill line 164); a recipe points at one. The addon ships a
`spell` row only when something points at it (a recipe, a talent, an item's effect, a quest objective).

| Table | K | Columns | Have | Can add |
|---|---|---|---|---|
| `recipe` | spell id | skill line, item made, made min and max, orange / yellow / green / grey, learn level, source kind, recipe item, fee, cast time, cooldown, gear, new in Forever | Shiny 2,084 | Client: 2,664 profession spells, yellow, grey, points per craft; game lists |
| `recipe_material` | (spell, item) | count | Shiny | Client `SpellReagents` (identical today) |
| `recipe_item` | item id | spell taught, skill needed | Shiny | Client `ItemEffect` |
| `crate`, `crate_option` | crate item id | tier, kind, Favor, silver, seen in game; (crate, item) -> quantity | Shiny 30 crates, 96 options | game |
| `writ` | writ item id | rank, item wanted, quantity, reputation, customer NPC, quest id | Shiny 150 | game |
| `enchant` | enchant id | name, effect | none | Client `SpellItemEnchantment` 2,219 |

### Tables of numbers and rules

| Table | K | Columns | Have | Can add |
|---|---|---|---|---|
| `quest_xp` | (level, tier) | base XP | measured per quest | Client `QuestXP` |
| `quest_money` | (level, tier) | money | per quest | Client `QuestMoneyReward` |
| `level_xp` | level | XP to the next level | none | Client `LevelExperience` (the table the "I want X XP" plan lacked) |
| `rule` | name | value, seen in game, note | spread over both CLAUDE.md files | one place: XP falloff 100 / 80 / 60 / 50, rounding, skill-up chance, Working Overtime +2 a rank, Master Chef, Bartering, reputation steps |

### Indexes (lookups the build makes; never a second copy of a fact)

Each fact is stored once, in the row it belongs to. Every lookup the other way round is an index made from those
rows by the build, so it cannot disagree with them:

| Index | Made from | Answers |
|---|---|---|
| NPC / object / item -> quests it starts or ends | `quest.starts`, `quest.ends` | "what does this NPC give" |
| quest -> quests it opens | `quest.preAll`, `preAny`, `parent` | "what does this unlock" |
| chain -> its quests in order | the same | chains |
| zone -> its quests; zone -> quests that start here but belong elsewhere | `quest.zone`, the starters' `spawn` | the zone's lists (this replaces the lists inside the zone record) |
| item -> recipes that use it, quests that want it, crates and writs that take it | `recipe_material`, `quest.objectives`, `crate_option`, `writ` | "what is this for" |
| NPC -> what it sells and teaches | `sells`, `teaches` | vendors and trainers |

In the workshop's SQLite file a list column (a quest's starters, a recipe's materials) is a small child table,
because that is how SQL holds a list; in the addon it is a list inside the row.

### Where a value came from (workshop only)

`source_value` (table, key, column, source) -> value, day, client build: everything every source says, kept in
the workshop so the build can decide and the report can list every disagreement. **None of it is shipped.** The
addon gets the winning value and, per value, one flag: whether the game itself has confirmed it (what `~` shows
today). The flag is not a second value; whether to keep it is question 11.

Where the two factions really differ (124 quests today), that is two true values keyed by faction, not two
opinions: the row holds both and a reader always gets the one for its side.

## When the game disagrees with the database

An addon cannot rewrite its own data files; it can only write its saved file. So "update" works like this:

1. The collector reads a value from the game and compares it with the shipped one.
2. If it differs, the game's value is saved as a correction (`KoboldDBSaved.fix[table][id][column]`) and one line
   goes to a log (day, what, shipped value, the game's value, client build).
3. From then on every reader gets the game's value: `KoboldDB.item(id).sell` gives one number, and it is the
   corrected one. No addon ever sees both.
4. A **Corrections** list in the addon shows the log ("Minor Mana Oil: vendor value 10s -> 5s, seen 17 Nov"),
   with a count on its button. This is what Shiny's "Vendor values from the game" card already does for one
   column, made general.
5. The saved file sent to the workshop folds the corrections into the next release. On load, a correction that
   now equals the shipped value is dropped, and its line leaves the list.

**Not every reading is a fact about the game.** The game is never wrong, but some answers are about the asking
character: reward XP is reduced above a quest's level, a vendor's price carries reputation and Bartering
discounts, a quest's level can follow the asker (Battle of Warsong Gulch), choice rewards are not listed for a
quest that is not in the log, and an empty answer means "not told", not "none". So each column has a stated rule
for when a reading counts (XP only from a character not above the quest's level; a vendor price only from the
dearest reading; an empty list never removes anything). The two quest sweeps taught these; the rules move into
the database's collector as they are.

## Confirming from the game

Every column falls in one of three groups, and the build report says how much of each is confirmed:

| Group | What | How it is confirmed |
|---|---|---|
| **Can be asked for any id** | quests (title, level, tag, XP, money, reward items: done for 5,004 of 5,543); items (name, quality, levels, class, stack, vendor value); spells (name, cast time); maps, factions, currencies | A sweep the player starts, like `/candle mine`: walks every id in the database a few a second and saves what the game says. One sweep per table, on any character. |
| **Only when the player is there** | what a vendor sells and charges; what a trainer teaches and charges; a profession's recipes, materials and colours (the open profession window lists all of its recipes, learned or not); an NPC's level and place; flight points; loot | The collector records it whenever it is on screen. Each new character, faction and profession adds to it. A page in the addon lists what is still unconfirmed nearby ("3 vendors in this town not read yet"). |
| **Never told to an addon** | which quests a quest needs first; drop chances (unless counted from loot); a trainer recipe's learn level before the trainer is visited | Sources, marked `~`; the collector's evidence (offers seen after a turn-in, loot counted) is reported as a suggestion. |

Known to work on Forever today: the quest calls (two sweeps), item data and vendor value by id (Shiny's scans read
it for every item they load), the profession window's full recipe list, merchant and trainer windows. **To be
probed before a sweep is built on it**: spell data by id, faction and currency data by id, and whether an NPC's
name can be asked by id at all.

The first new sweep would be items: 19,325 ids, the same request-then-read loop Shiny's scan uses, checking
name, quality, item level, required level, stack and vendor value against the client's table.

## What stays out of the database

Each addon keeps its own: settings, the windows, routes and plans, auction house prices and sale history
(Shiny), goals, pins and marks (Candle), and advice tables such as Candle's "Quests to consider" (derived by
Candle's own rules from the database).

## How it is laid out

```
kobold-db/                      one repo, the workshop
  sources/                      checkouts and downloads (git-ignored): QuestieDB, Questie, client tables, ...
  fetch/                        one script per outside source (Wowhead quests, Wowhead professions, wago.tools)
  collected/                    readings merged from saved files, per table (committed)
  build/                        one script per table: sources + collected -> rows
  out/kobold.sqlite             the database (git-ignored, rebuilt by the build; open it with any SQLite tool)
  out/report.md                 what changed since the last build, disagreements between sources
  KoboldDB/                     the addon: API + packed data files, generated
  tests/
```

- **In the game**: `KoboldDB.item(id)`, `.quest(id, side)`, `.recipe(spellId)`, `.npc(id)`, `.sellers(item)`,
  `.drops(item)`, `.recipesUsing(item)`, `.find(text)`, each decoding one packed string on first use, as both
  addons do today. `KoboldDB.api` is a number; an addon written for a newer one says so instead of failing.
- **Data in parts**: `KoboldDB` (the API, items, NPCs, maps, numbers) plus `KoboldDB_Quests` and
  `KoboldDB_Crafts` as folders of their own, so a player with only Shiny does not load 4.7 MB of quests. Each
  addon names the parts it needs in its `.toc`. A release is one zip with the folders that addon needs.
- **Saved store**: `KoboldDBSaved`, account-wide, holding only what the game showed (items, vendors, trainers,
  quests, positions, flight points, loot, disenchants), stamped with client build, day and the faction that read
  it. On first load it copies what `KoboldsShinyDB.collect` and `KoboldsCandleDB.collect` already hold.
- **The two addons keep their own data shapes at first**: Candle's `DB.lua` and Shiny's `Data.lua` readers
  become thin layers over `KoboldDB` that return exactly what they return today, so the 36 Candle test files
  and Shiny's 484 compared routes are the proof nothing moved.

## Order of work (each step leaves both addons working)

1. Repo, the SQLite build, and Candle's whole data build moved in unchanged; `KoboldDB_Quests` gives Candle the
   same records. Candle is not released, so it goes first.
2. The client's tables in: all items, the number tables, flight network, areas and places. Candle gains item
   levels and vendor values, the XP-per-level table and hub names.
3. Candle's data rework lands here rather than in Candle: one row per quest, the index tables, drops with
   chances, "Quests to consider" reading the tables.
4. Recipes built from the client's tables + Wowhead + the game, compared row by row with Shiny's 2,084; the
   differences go to the owner before anything switches.
5. Shiny reads items, recipes, vendors and trainers from `KoboldDB`; its own data scripts retire once its tests
   agree.
6. One collector, one saved store, the copy of the old readings.

## What can be gathered beyond today's two addons

Listed so the tables above have room for them; none is proposed as an addon here.

- **From the client's tables, now**: gear statistics and sets for every item; every spell with the skill line
  and level it belongs to; lock difficulty (`Lock`); enchantments; the whole flight network with fares.
- **From the game, by a collector that only watches**: what each vendor stocks and charges; what each trainer
  teaches and charges; loot per kill (drop chances measured, not copied); herb and ore node positions when
  gathered; fishing catches by zone; disenchant results; flight times; reputation per quest and kill; XP per
  kill by level difference; skill-ups per craft by colour (the chance rule, measured).
- **From sites, each judged before use**: Wowhead's Forever pages (quests and professions are in; item and NPC
  pages carry drop rates but the site stops automated reading after a few dozen pages), QuestieDB (more than
  quests: every NPC and object), seemeta, wow.gg.

## Not known, or assumed

- **Licence**: QuestieDB's data is GPLv3, so a database that ships it is GPLv3 and its build scripts are public.
  Shiny's data scripts are private today and Shiny has no licence file. Moving recipes into the same database
  makes those scripts public too. This is the owner's decision; nothing here is legal advice.
- Whether an addon can name another addon as a dependency on the Forever client is the standard `.toc`
  mechanism but has not been tried on this client; step 1 tries it first.
- Loading on demand is not assumed anywhere: every part is an ordinary addon folder.
- Sizes are estimates until built: all 19,325 items packed is about 1.2 MB; every NPC from QuestieDB is not
  measured yet.
- Names are English, as today; the game's own name replaces a shipped one whenever the client gives it.

## Questions for the owner (all answered 2026-11-17: the recommendation, every one)

So: one database, one workshop repo `Kobold-DB`, one data addon `KoboldDB` in parts (`KoboldDB`,
`KoboldDB_Quests`, `KoboldDB_Crafts`), saved table `KoboldDBSaved`; public under GPLv3 with Shiny's data scripts
included; a SQLite file as the workshop's database; one collector and one saved store; auction house prices stay
in Shiny; every item shipped, NPCs only when named; Candle first, Shiny when its 484 routes agree; the second
half of Candle's data rework is built in the new repo; one "confirmed by the game" flag per shipped value;
corrections from friends as text to send: later.

1. **One database, one workshop repo, one data addon that both addons depend on?** Recommended: yes.
2. **Licence: the database and its build scripts public under GPLv3, Shiny's data scripts included?**
   Recommended: yes, it is the simple reading of QuestieDB's licence; the alternative is to keep recipes out of
   the shared database, which gives up most of the benefit for Shiny.
3. **The data addon in parts (`KoboldDB`, `KoboldDB_Quests`, `KoboldDB_Crafts`), or one folder with
   everything?** Recommended: parts; a release zip still installs in one copy.
4. **A SQLite file as the workshop's database** (queryable by hand, rebuilt by the build, never shipped)?
   Recommended: yes.
5. **One collector and one saved store in the data addon**, with the two addons' old readings copied over once?
   Recommended: yes.
6. **Auction house prices stay in Shiny** (they are not facts about the game)? Recommended: yes for now; a
   shared `market` table can come when a second addon wants prices.
7. **Ship every item and every NPC, or only what some quest, recipe, crate or writ names?** Recommended: every
   item (1.2 MB, and tooltips and searches work for anything); NPCs only when named, until an addon needs more.
8. **Candle first, Shiny when its routes agree?** Recommended: yes; Shiny is the one friends already use.
9. **The second half of Candle's data rework (one row per quest, index tables) is built in the new repo, not in
   Candle?** Recommended: yes; that is why only the first half (drop chances, new labels) is being built now.
10. **Names**: repo `Kobold-DB`, addon folder `KoboldDB`, saved table `KoboldDBSaved`?
11. **Keep one "confirmed by the game" flag per value in the addon** (so `~` can still be shown), now that only
    one value is shipped? Recommended: yes; it is one bit, not a second value.
12. **Corrections from friends**: their own game corrects their own copy at once. Should the addon also offer
    "copy my corrections" as text to send, so they reach the workshop? Recommended: later.
