# Dungeon quests: the one rule and where it shows (2026-12-14)

Built off-game on 2026-12-14 after the owner's report from the game that day. The Grave Knight (96986, handed in at
Tarren Mill) appeared under "Still to do here" in Hillsbrad. Its page said "Place not known". The owner said: "The
grave knight quest is a quest in city of dalaran which is a new dungeon. The game doesn't know where that is and this
also isn't showing as a dungeon quest like it should. we need a dungeon quest icon". The rule was rebuilt the same day
after an independent review: about 1 in 6 badges of the first rule were wrong (its review is
`docs/work/kobolds-compendium/research/own-window/review-dungeon-quests.md` in the top folder).

**Nothing here has been seen in game.**

## Why The Grave Knight looked wrong

The data already says what the quest is:
- its home is City of Dalaran (`d16544`, a dungeon);
- its tag is "dungeon";
- its one objective, Atrexis the Grave Knight, stands only in that dungeon's area (no map place).

Candle's list put it under "here" because the person who hands it in stands in Hillsbrad. The page had no outdoor
place to show for the objective.

## The rule: `Model.dungeonOf(id [, env])` (Model.lua)

It returns nil, or this table:

`{ key, name, kind = "dungeon" | "raid", map, how, entrance = nil | { zone, map, x, y, name, seen } }`

A quest is a dungeon quest only when something it makes the player **do** is inside. Being filed under an instance
and tagged is not enough.

**"Inside" means** any of these:
- on the instance's own map;
- on one of its floors' maps (Kobold DB's painted floors, through `DB.dungeonFloorMaps` and `DB.dungeonFloors`;
  for example Dire Maul 235 to 240, Blackrock Depths 242 / 243);
- in its area, with no map place.

Each result has a `how` of the form "\<named by\>+\<done inside\>":

| `how` | When |
|---|---|
| `zone+target` | Filed under the instance. If tagged: some objective's creature, object or item source stands inside. If untagged: every objective with a place stands inside. |
| `zone+boss` | Filed under it, and the data ties the quest to one of its bosses (`DB.dungeonQuestBosses`). |
| `zone+giver` | Filed under it, and no objective has a place. Either the hand-in stands inside, or the quest has objectives with no place (an escort or event) and its giver stands inside. |
| `zone+area` | Filed under it and tagged, no objective has a place, and one objective is of kind "area". |
| `tag+target` | Tagged, filed elsewhere, and every objective with a place stands inside ONE open instance and nowhere else. |
| `tag+giver` | Tagged, filed elsewhere, no objective with a place, and the hand-in (or the escort's giver) stands inside one open instance. |

A quest's own giver counts only for escorts and events. For a quest the player holds, the giver is already behind
them: The Bearer of Bad News is given inside Blackrock Depths and handed in at Orgrimmar.

**What it leaves unmarked, and why.** Unmarked on purpose (`Model.dungeonWhy` gives the reason; counted over the
5,030 quests not marked "not in the game yet"):

| Reason | Count | Example |
|---|---|---|
| `nothingInside`: filed and tagged, nothing of it done inside | 86 | The talk-only hand-ins in cities: Tinkmaster Overspark, The Platinum Discs |
| `tagOnly`: tagged, no one instance named | 110 | Class quests, tier-0.5, Seeking the Kor Gem (its target stands inside and outside) |
| `untaggedMixed`: filed under it, untagged, a target outside | 20 | Vorrel's Revenge |
| `closed`: an instance not known to be in Forever | 1 | (`Model.placeHidden`) |

**Outer caves.** The data cannot tell the open cave in front of an instance from the instance itself. So a quest
done there is marked only if the data puts its target inside. Agmond's Fate (urns on Badlands) and The Love Potion
(gathered outdoors, handed in inside) stay unmarked.

**Known misses** (a data limit, not the rule):
- Trouble at the Docks (959): the data puts Mad Magglish on The Barrens.
- Save Techbot's Brain! (2922): the data puts Techbot on Dun Morogh.
- The Forging of Quel'Serrar (7509): its blade has no source in the data, and its hand-in stands in Dire Maul.

**Totals.** 315 marked:

| `how` | Count |
|---|---|
| `zone+target` | 229 |
| `zone+giver` | 43 |
| `tag+target` | 37 |
| `tag+giver` | 4 |
| `zone+area` | 2 |

The first rule marked 393.

**Answer keys** (`tests/lua/dungeonof_test.lua`):

| Key | Written from | Score |
|---|---|---|
| The builder's | The data's records | All agree |
| The reviewer's | The original game | 46 of 47 right; the miss is 959 |
| The builder's classic key | The original game itself | 22 of 23 right; the miss is 2922 |

## The entrance

- `Model.SEEN_ENTRANCES` (Model.lua, empty as shipped) holds the doors **the owner read in game**: `[zone key] = {
  map, x, y, seen = "YYYY-MM-DD" }`. A reading there replaces the data's entrance, and it shows without `~`.
- Otherwise the entrance is the data's zone record, which comes from QuestieDB's dungeon table (Kobold DB's
  `make_data.py`). It has not been seen in Forever, so it is printed with `~`: "Entrance: Alterac Mountains ~8.5,
  59.2", and the map's hover says "~8.5, 59.2" the same way.
- City of Dalaran's door is Alterac Mountains 8.46, 59.21 in the data. The owner has not confirmed it.
- Hyjal Summit and The Barrow Deeps have no entrance in the data (0 quests each). For a quest of such an instance,
  no mark is drawn, and the page says "Its entrance is not in the data yet."

## Where it shows

| Place | What it shows |
|---|---|
| Your quests (`HubCardsData`, `HubCards`) | A held dungeon quest that is not ready goes under its own heading, "In a dungeon" (after "Still to do here"), when this zone holds its hand-in or the instance's entrance. Otherwise it is a row of "Still to do, elsewhere", with the dungeon's name as its place. A ready one stays under its "ready" group. The kind symbol (`Skin.kind`, the atlas `questlog-questtypeicon-dungeon` / `-raid`, PLAN.md 7) sits before the name. An objective with no place says "in City of Dalaran (dungeon)", placed at the entrance. |
| Shelf, "You can take" / "Quests you have" (`HubShelfData`, `WikiList`) | The symbol at the start of the name cell: the column's `lead`. |
| Quest page (`Box.objectiveWhere`, `Box.dungeonBlock`) | Under the objective: "In the dungeon City of Dalaran". Then the entrance with "Pin on map", or "Its entrance is not in the data yet." |
| Map (`Marks.spotsOf`) | One spot of kind "dungeon" / "raid" at the entrance, in the quest's colour, while an objective is left to do. It follows the spot layer and the tracked rule, and is carried across a border when inside the picture. Its hover (`Marks.spotTip`) says the objectives are inside and gives the door's place. `Skin.BADGE_ORDER` lists the kind, so the map's key shows it with no change to `Window.lua`. |

## Tests

- `tests/lua/dungeonof_test.lua`: the real data. The rule and its three keys, the totals band, the owner's readings
  overriding the data, the page's words and pin, and the map's spot and hover.
- `tests/lua/dungeoncards_test.lua`: made-up quests. The grouping, the words on the cards, and the shelf's `lead`.
- Picture scenes:
  - `hub-cards-dungeon`, `hub-cards-dungeon-folded`, `hub-cards-dungeon-no-entrance` (`hub_cards_scenes.lua`);
  - `hub-a-dungeon-hillsbrad`, `hub-a-dungeon-have`, `hub-a-quest-dungeon`, `hub-a-quest-dungeon-door`
    (`hub_quest_scenes.lua`).
