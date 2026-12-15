# The client's own data: what can be derived (2026-11-16)

Two sources, both looked at on 2026-11-16 at the owner's request ("a deep dive into the clients own data to see
what more can be derived such as npc information/item and recipe info"):

1. **The client's database tables**, as wago.tools publishes them (product `wowf`, build 1.60.1.70938, the same
   build the owner plays). 619 tables. Read in the browser, header and row count only, on 2026-11-16.
   **Since 2026-11-17, 58 of them are on disk** in `sources/dbc/` (`python tools/fetch_dbc.py`, with the owner's
   yes); what the first reads of them showed is in PLAN.md section 7 and `notes/kobold-db-proposal.md`.
2. **What the running game answers an addon**: the owner's first `/candle survey` (Horde Undead Paladin, level
   36, in Undercity; saved file of 2026-11-16).

## 1. The tables

### Quests: the id list and the reward scales, not the quests themselves

| Table | Rows | Columns that matter | Use |
|---|---|---|---|
| `QuestV2` | 6,626 | ID | **Every quest id the client knows.** Candle ships 5,543: about 1,080 ids are in the client and not in our data (or are blacklisted / test quests). The list a mining sweep walks. |
| `QuestXP` | 100 | ID (level), Difficulty_0..9 | XP by quest level and difficulty tier |
| `QuestMoneyReward` | 100 | same shape | Money by level and tier |
| `QuestFactionReward` | 2 | Difficulty_0..9 | Reputation tiers |
| `LevelExperience` | 123 | Level, ContentSetID, Experience | **XP needed per level** (the table the M10 planner lacked) |
| `QuestInfo` | 7 | ID, InfoName | The game's quest tags, all of them: Elite 1, Life 21, PvP 41, Raid 62, Dungeon 81, World Event 82, Legendary 83 |
| `QuestSort` | 39 | ID, SortName | Category names |
| `QuestLine`, `QuestLineXQuest` | 3, 22 | | Almost empty: no chain data here |
| `QuestPOIBlob`, `QuestPOIPoint` | 57, 121 | UiMapID, QuestID, X, Y | Objective areas for a few dozen new quests only |
| `ContentTuning` | 100 | XpMultQuest and level fields | Not read yet |

Not in any table: a quest's title, text, objectives, giver, prerequisites, rewards. The server sends those; see
part 2.

### NPCs and objects: almost nothing

| Table | Rows | What |
|---|---|---|
| `Creature` | 189 | Name, title, type, display ids, but only for 189 creatures (pets and the like), not the world's NPCs |
| `CreatureDifficulty` | 189 | Min / max level, faction template for the same 189 |
| `CreatureDifficultyTreasure` | 14,621 | Links only (no item, no chance) |
| `GameObjects` | 1,526 | Name and world position of objects the client places itself (signs, mailboxes, doors) |
| `FactionTemplate`, `Faction` | 454, 253 | Who is friendly to whom; faction names and reputation bases |

NPC names, levels, positions, what they sell and what they drop are server data. **No loot table and no drop
chance is in the client** (the tables with "loot" in their name are `ItemDisenchantLoot` and `ItemSalvageLoot`).

### Items: everything about the item itself

| Table | Rows | Columns that matter |
|---|---|---|
| `ItemSparse` | 19,326 | Name, quality, item level, required level, **SellPrice, BuyPrice**, stack size, StartQuestID, required skill and rank, bonding, allowed races / classes |
| `Item` | 32,008 | Class, subclass, inventory type, icon |
| `ItemSearchName` | 6,653 | Name, quality, required level and skill |
| `ItemEffect`, `ItemXItemEffect` | 12,696, 12,682 | The spell an item casts or teaches (a recipe item's spell) |
| `ItemDisenchantLoot` | 54 | The disenchant **bands** (class, quality, min / max item level, skill required); not what drops |
| `ItemSet` | 545 | Sets |

Checked against a value seen in game: Minor Mana Oil `SellPrice` 500 (5s, as the owner saw; the original game's
data said 10s). `BuyPrice` 2500.

### Recipes (this is Kobold's Shiny's subject, noted here because it was asked)

| Table | Rows | Columns that matter |
|---|---|---|
| `SkillLineAbility` | 7,853 | SkillLine, Spell, **TrivialSkillLineRankLow (yellow), TrivialSkillLineRankHigh (grey)**, NumSkillUps, MinSkillLineRank, AcquireMethod, TradeSkillCategoryID |
| `SpellReagents` | 3,319 | SpellID, Reagent_0..7, ReagentCount_0..7 |
| `SpellEffect` | 43,519 | EffectItemType (the item made), base points (how many) |
| `SpellName` | 32,491 | ID, name |
| `SpellMisc` + `SpellCastTimes` | 32,470, 72 | Cast time |
| `SkillLine`, `TradeSkillCategory`, `TradeSkillItem` | 154, 216, 3,242 | Professions, their categories, crafted item levels |
| `Talent`, `TalentTab` | 432, 27 | Talents (not checked whether the Legacy talents are among them) |

`MinSkillLineRank` is **not** the trainer learn level: Bronze Mace 75 (the game: 85), Heavy Weightstone 1 (the
game: 100), Iron Grenade 1 (175). So learn levels stay server-side, as Shiny's notes say. Yellow and grey are
there (Bronze Mace 115 / 145, Iron Grenade 175 / 215, Big Black Mace 230 / 255).

### The world: zones, places, flight paths

| Table | Rows | Columns that matter | Use |
|---|---|---|---|
| `TaxiNodes` | 101 | Name, world position, ContinentID, Flags, ID | Every flight point |
| `TaxiPath` | 328 | FromTaxiNode, ToTaxiNode, Cost | **Which points connect, and the fare** |
| `TaxiPathNode` | 10,965 | PathID, NodeIndex, position | The route flown (length = flight time estimate) |
| `AreaTable` | 1,404 | Name, ParentAreaID, ExplorationLevel, FactionGroupMask | Zones and sub-zones with their names |
| `AreaPOI` | 372 | Name, position, AreaID, Icon | Named places (towns, camps): hub names |
| `AreaTrigger` | 333 | Position, radius or box | Where "explore" objectives fire (PLAN's open request for 143 area objectives) |
| `UiMapAssignment` | 61 | UiMapID, world region | Turns a world position into a map position |
| `Map`, `UiMap`, `PlayerCondition` | 80, 60, 2,025 | | Instances; map tree; conditions with a failure text |

## 2. What the game answers (survey of 2026-11-16)

91 of 94 probed functions exist (missing: `GetFactionInfoByID`, `GetNumSkillLines`, `GetSkillLineInfo`); 19 of
19 events registered.

- **U1 and U2: yes.** For 12 quests (4 done, 4 near, 4 far, none in the log) `RequestLoadQuestByID` answered for
  all 12, and after it the game gave: title, level (`GetQuestDifficultyLevel`), tag (`GetQuestTagInfo`: "Elite",
  tagID 1), group size, type, repeatable, trivial, the objective text (tooltip of `quest:<id>`), objectives,
  **reward XP (`GetQuestLogRewardXP`), money, the number of reward and choice items and an item id**
  (`GetQuestLogRewardInfo`). The frameless reward globals (`GetRewardXP` and the like) exist and answer zero
  away from a quest giver.
- **XP in that answer is for the asking character.** Level 36 character: quests at 35 to 60 gave exactly the
  shipped full XP (2,050, 2,150, 2,850, 4,500, 6,600, 8,300); quests 13, 14, 15 and 28 levels below gave
  **50%** of the shipped figure (650 of 1,300; 825 of 1,650; 1,150 of 2,300; 85 of 175). The original game's
  rule in PLAN 4.2 says 10% there. Differences 6 to 12 were not sampled. **U8 is open, and the 10% floor looks
  wrong for Forever.**
- **Money disagreed twice of four**: quest 964 the game 1g 18s 13c, shipped 0; quest 969 the game 2g 43s,
  shipped 90s (Wowhead). The game wins; whether its figure depends on the character's level is not known.
- **U3 (pictures): not yet.** `PlayerModel` exists with `SetCreature`, `SetDisplayInfo`, `SetUnit`,
  `GetModelFileID`. `SetCreature` ran without error for both NPCs; a model file id came back for the NPC in the
  same zone (997378) and none for the NPC in another zone. The owner saw a box and nothing in it.
- **U4 (map data): as assumed.** Layers 1002 x 668, 256 px tiles, 12 texture ids a map, children with names
  and types. Whether they draw in our frame is still the owner's eyes.
- **U5 (flight points): `isUndiscovered` cannot be trusted.** It said false for every node, Alliance ones
  included, for a Horde character standing in Undercity. Known flight points must come from an open flight map.
- **U6**: reputation through `C_Reputation.GetFactionDataByID`; skills through `C_SkillInfo`
  (`GetSkillLineInfoByID` and seven more).
- **U7**: `C_PlayerInfo.GetContentDifficultyQuestForPlayer` exists. The game's own colours by quest level
  minus player level, at level 36: grey from -6, green at -5, yellow -4 to +2, orange +3 and +4, red from +5.
  `GetTrivialRange()` answered 7.
- **U9**: the world map hook installed. The owner has not said whether the orange square showed or whether
  "action blocked" appeared.
- The collector is working: 7 quests, 8 givers, 8 offers, 5 turn-ins, 3 maps' explored pieces, 74 flight
  points, from two Horde characters (level 25 and 36).

## 3. What this makes possible

1. **A mining sweep** (`/candle mine`): walk the 6,626 ids of `QuestV2` (or our 5,543), load each, and record
   what the game says. Fills from the game itself: title, level, tag, group size, repeatable, objective text,
   reward XP, money, reward and choice items. XP counts as "full" only when the character is not above the
   quest's level. Unknown: whether the other faction's quests answer, how fast the game allows it, whether
   class-only quests answer for another class.
2. **XP falloff measured without turn-ins**: the same call on a high character gives the reduced figure for
   every quest below it; dividing by the full figure gives the factor per level difference.
3. **Ship from the tables** (needs the owner's yes to download them into `sources/dbc/`): XP per level
   (`LevelExperience`), the flight network with fares (`TaxiNodes`, `TaxiPath`), hub names (`AreaPOI`,
   `AreaTable`), explore-objective spots (`AreaTrigger`), item names / levels / vendor value for every reward
   item (`ItemSparse`), the full id list (`QuestV2`).
4. **For Kobold's Shiny**: vendor sell and buy prices for all 19,326 items, yellow / grey skill levels, skill
   points per craft, reagents and counts, the disenchant bands. Each would replace a site reading by the
   client's own value. Not learn levels, not drop or disenchant results.

Cannot be had from either source: prerequisites, NPC positions and levels, vendors' stock, drop chances.
