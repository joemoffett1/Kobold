# data3: drop chances and three new labels (data rework, part 1; 2026-11-17)

The owner gave the go-ahead for the data rework on 2026-11-17, with the shared "Kebold DB" in mind. This part only
**adds** facts and derived labels. No record was reshaped, no field renamed, no file moved. Left for after the
owner's answer on the Kobold DB structure: one record per id across factions, index tables in place of
`zone.quests` / `startsHere`, moving the data files.

Files changed: `tools/dump_questiedb.lua`, `tools/make_data.py`, `KoboldsCandle/DB.lua`, `Where.lua`, `Model.lua`,
`PaneQuest.lua` (two places: the drop line's tooltip, the droppers named for a starting item), `Labels.lua`, the
generated `Data{Quests,Items,Zones,Chains}.lua`, `tools/build_report.txt`, `tests/lua/where_test.lua`,
`tests/lua/where_mock.lua`; new `tests/lua/labels_kinds_test.lua`, `tests/py/test_drops.py`, this file.
Not touched: the `.toc`, `toc_mock.lua`, `CandleUI.lua`, the pages, `PLAN.md`, `CHANGELOG.md`, `CLAUDE.md`. No new
`.toc` file, so `/reload` is enough. Nothing downloaded, nothing committed, the game copy not refreshed.
**Nothing seen in game.**

## 1. Drop chances

### What QuestieDB carries (commit e1652ce, read from the files)

- The item records carry **ids only**: `npcDrops`, `objectDrops`, `itemDrops`, `vendors` (`src/meta/itemMeta.lua`).
- The chances are in **`support/Forever/DropTables/`**, loaded for the Forever flavour (`src/config.lua`,
  `supportData.perFlavor.Forever`):
  - `classicItemDrops.lua`: two tables `[itemId] = { [npcId] = percent }`. `wowheadData` ("automatically generated
    from wowhead data based upon objective data from our DB"): 1,219 items, 15,355 pairs. `cmangosData`
    ("automatically generated from cmangos data"): 813 items, 3,827 pairs.
  - `itemDropCorrections.lua`: hand corrections per expansion. `Era`: 86 items, 336 pairs, of which 228 are the
    key `WOWHEAD` (-1, "use the Wowhead figure") and 108 are numbers. `PSERVER` (-2) exists as a key and is used
    nowhere. `Tbc` (64 items) and `MoP` (4) are later expansions' and are not applied: Forever's rules are
    `Classic` (`config.flavors`).
- **They are the original game's figures.** QuestieDB's `docs/forever-data.md` calls this folder "an independently
  maintained Era seed, not verified new Forever content". A few hand corrections are Forever's own (commit
  7b9abd1, "fix(forever): ... lion hide rates": Savannah Lion Hide 269715, 31.42 and 4.08), but the file does not
  mark which, and the older versions of the file are not in the checkout (a blob-less clone), so they cannot be
  told apart off-line. **Every chance is therefore shown with `~`.**
- Only NPC drops have a figure. Nothing for objects, containers or vendors.
- The two tables disagree a lot: 2,204 shipped pairs have both figures, and they differ by 29 points at the
  median (Gnoll Paw from NPC 98: 14.17 on Wowhead, 80 in the server table). Which one is used matters.

### The rule (`make_data.drop_chance`)

1. a numeric hand correction is the chance (`fix`);
2. a correction that points at a table: that table's figure, else the other's;
3. no correction: the server figure (`server`), else Wowhead's (`observed`).

**Assumption**: step 3's order. Questie's own code that picks (`dropDB.lua`) is not in the sparse checkout. The
order follows from the corrections file itself: all 228 key corrections redirect a pair to the Wowhead figure,
which only makes sense when the server figure is what is used otherwise. A figure outside 0 to 100 is dropped (2
pairs). Chances are rounded to two decimals.

### Result

| | |
|---|---|
| Shipped items with a drop | 1,617 (17,282 item and NPC pairs) |
| Items with at least one chance | **1,127** |
| Pairs with a chance | **10,140 (59%)**: server 3,199, observed 6,833, fix 108 |
| Pairs in the tables whose NPC is not in the item's drop list (not added) | 2,328 |

Examples: Gnoll Paw (725) from NPC 98: 14.17, observed (the correction points away from the server's 80).
Tunnel Rat Ear (3110) from NPC 1172: 50, server. Savannah Lion Hide (269715) from NPC 3241: 31.42, fix.
Painted Gnoll Armband from Riverpaw Outrunner: 40. Garrick's Head from Garrick Padfoot: 100.

### How it flows

- `tools/dump_questiedb.lua` writes the three tables raw to `sources/dump/<side>/drops.json` (both sides get the
  same file). A dump without it gives no chances and no error.
- `make_data.py`: `load_drops`, `drop_chance`, `drop_chances`; an item record gains `chance = {npcId: percent}`
  and `chanceSrc = {npcId: "server" | "observed" | "fix"}`, both only for NPCs already in `drops`. Packed
  (`pack_item`) as a list beside `drops` in the same order (`~` where there is none, trailing gaps cut) and one
  code a drop (`p`, `w`, `m`, `.`). `ITEM_FIELDS` gained the two names **at the end**. The build report has a
  "Drop chances" section.
- `DB.item(id)` returns `chance` and `chanceSrc` as tables keyed by NPC id (empty when there is none);
  `DB.CHANCE_SRC` maps the codes. `drops` is unchanged.
- `Where.lua`: a `drop` source carries `chance` and `chanceFrom`. **Order of an item's sources**: the quest's own
  zone first, then those with a known spot, then **the highest chance first** (no chance after), then spots, kind,
  id. Without chances the order is as it was. New `Where.drops(item)`: the droppers, likeliest first.
- `Model.lua`: the pane's drop line reads `Drops from Riverpaw Outrunner (level 9-10), ~40%` (row field `chance`);
  `Model.chanceText` (whole percents from 10, one decimal below, two below 1), `Model.CHANCE_FROM` (the source in
  words), `Model.dropNames(item, max)` for the "drops from A, B, C" of a starting item (likeliest first, with `~N%`).
- `PaneQuest.lua`: the drop line's tooltip adds "Drop chance about 40%, from <source>. ~ = the original game's
  figure, not seen in Forever."

## 2. Labels (`Labels.lua`; PLAN 4.4)

`Labels.of(q, side)` keeps its shape; each label may now carry `group = "objective"`. The new ones come last, in
this order: Ends in ..., Returns, then the objective types.

### Objective types (owner: "Objective types definitely should be a tag")

One label per kind of objective the quest has (`q.objectives`, QuestieDB's objective groups). `Labels.OBJECTIVE`
lists the eight in order with key, text and tooltip, so a query can offer exactly these; `Labels.objectiveTypes(q)`
gives the set of keys and whether it is a guess.

| key | text | from | Alliance view (3,853) | Horde view (3,551) |
|---|---|---|---|---|
| `kill` | Kill | an `npc` or `credit` objective | 452 | 469 |
| `collect` | Collect | an `item` objective | 1,886 | 1,870 |
| `useobject` | Use an object | an `object` objective | 39 | 39 |
| `explore` | Explore or event | an `area` objective (QuestieDB's `triggerEnd`) whose text does not mention an escort | 74 | 72 |
| `standing` | Reach a standing | a `rep` objective | 130 | 128 |
| `cast` | Cast a spell | a `spell` objective | 2 | 1 |
| `deliver` | Deliver | no objective at all, and the quest hands over an item (`sourceItem`) | 549 (124 a guess) | 430 (81) |
| `talk` | Talk to | no objective at all | 877 (353 a guess) | 711 (315) |
| `escort` | Escort (existed; now `group = "objective"`) | the text mentions an escort: a guess | 37 | 35 |

Every quest has at least one of them. Counts are over the quests a character of that faction can take or see.

- **A guess (`~`)**: Deliver / Talk to on a quest that is new in Forever. QuestieDB is still filling in the
  objectives of new content (quest 92893's text says "slay 5 Gelkis Captives" and it has no objective recorded),
  so "no objective" may be missing data there.
- **Kill is not always a kill**: 63 `npc` objective entries carry a text that is not one ("Blacksmith Assaulted",
  "Vylestem Vines healed"). The data does not say which, the tooltip does.
- **`standing` is for the parent to decide.** The owner said reputation is not a tag because it is a field; that
  was about the reputation a quest gives or needs, which still adds no label (tested). This label is the
  *objective* "reach a standing". To drop it: remove its line from `Labels.OBJECTIVE` and `rep` from `KIND_KEY`.

### Ends in another zone (key `elsewhere`, text "Ends in <zone>")

Baked as `q.endsIn = <uiMapID>` by `make_data.quest_geometry`: no ender (NPC or object) stands on a map that a
starter stands on; the value is the ender's map with most spots. A quest started by an item alone counts as
starting in its home zone (43 quests get the label that way). Text falls back to "Ends in another zone" for a map
with no zone record (1 quest, map 238).

Alliance view 614, Horde view 530 (all 5,543 records of a view: 954).

- A zone here is a map: a city is another zone than the land around it.
- A quest filed under one zone but started in another reads by its givers: 81 Ripple Delivery (filed under
  Orgrimmar, started in Durotar) is "Ends in Orgrimmar".
- A starter or ender with no known spot gives no label.

### Returns (key `returns`)

The definition the owner confirmed ("Yes you have returns right") was my line of 2026-11-16: *"a later step of
this quest's chain starts or ends back at the hub where this one starts"*, to his "if the chain returns back to
where this one started". **My reading of "back": after the chain has been to a giver somewhere else.** Without
that, every quest whose giver has a follow-up would carry the label.

Baked as `q.returns = true` by `make_data.quest_geometry`:

- later steps = downstream through `opens` (the reverse of `preAll` / `preAny` / `parent`), `next`, `breadcrumbFor`;
- "where this one starts" = within **6 map units** (Model's hub range) of any spot of any of its starters, same map;
- walking the chain in order (this quest's end, then each later quest's start and end), some place is away from
  there and a later one is back there;
- quests of the other faction alone are not followed (a one-faction quest is walked as its own faction).

Alliance view **481**, Horde view **390** (all records of a view: 697 / 702; 11 quests differ between the views,
so the Horde records went from 97 to 107). The literal reading, without "after it has left", would label 2,001.

Checked on The Defias Brotherhood: 65 (Gryan Stoutmantle to Wiley in Lakeshire): Ends in Redridge Mountains,
Returns. 132 (back to Gryan): Ends in Westfall, no Returns. 135 (Gryan to Stormwind): Ends in Stormwind City,
Returns. 142 and later (all at Gryan): neither. The People's Militia (one giver): neither.

**Assumptions**: "the same place" is the 6-unit radius, not `Model.hubs`' single-link group (which can be wider in
a town); a giver with several spots counts at any of them; a player's own readings of where a giver stands do not
re-work these two fields (they are from the shipped spots).

## Size and tests

- All `Data*.lua`: **4,759,335 bytes, 57% of 8 MB** (was 4,660,322): DataItems 388,262 to 463,241, DataQuests
  2,029,132 to 2,053,164. `make_data.py` takes about 6.5 s (5 s before): it builds the entity records once more
  for the geometry.
- `python tools/build.py --test` with `sources/`: **38 test files, 0 failed, 0 skipped** (36 before, plus the two
  new ones). `tests/lua/labels_kinds_test.lua` 99 checks (made-up quests for every label, counts and known quests
  on the real data); `tests/py/test_drops.py` 39 checks (the rule on made-up tables, packing, `quest_geometry` on a
  made-up chain map, the hub range equal to `Model.HUB_RANGE`); `where_test.lua` 53 (order by chance,
  `Where.drops`, three shipped fixtures, every shipped chance 0 to 100 for an NPC in `drops`); `where_mock.lua` 75
  (the pane's drop line and its tooltip on a real quest). The round trip (`test_data_roundtrip.py`) covers the new
  fields.

## A trustworthy source for Forever's own chances

None is on disk. The client's tables have no loot data (`notes/client-data.md`). What could give Forever figures:

- **Wowhead's Forever item pages** ("Dropped by" with a percent), fetched the way `fetch_wowhead_quests.py` works.
  Not fetched; the site's human check stopped the single-page run before.
- **The collector**: counting loot per kill in game is possible but slow to become a rate, and the addon would
  have to watch loot windows. Not proposed.

## For the planning session

**PLAN 3.4** (shapes):

```
DB.item(id) -> { ..., drops = {npcIds}, chance = { [npcId] = percent }, chanceSrc = { [npcId] = "server" |
                 "observed" | "fix" } }      -- the ORIGINAL game's figures (QuestieDB support/Forever/DropTables), shown ~
DB.quest    -> { ..., endsIn = <uiMapID or nil>, returns = true | nil }   -- worked out by make_data.quest_geometry
```

**PLAN 4.4** (label table), three rows:

| Label | From |
|---|---|
| Kill, Collect, Use an object, Explore or event, Reach a standing, Cast a spell, Deliver, Talk to | one per kind of objective (`Labels.OBJECTIVE`, `group = "objective"`); Deliver / Talk to = no objective at all, `estimate = true` on a quest new in Forever |
| Ends in <zone> | `q.endsIn`: no ender stands on a map a starter stands on |
| Returns | `q.returns`: a later quest of the chain starts or ends back within 6 map units of where this one starts, after the chain has been to a giver elsewhere |

**PLAN section 7**:

- 2026-11-17 (data3, data rework part 1): **drop chances** are in the data. QuestieDB carries them for Forever
  in `support/Forever/DropTables/` as the ORIGINAL game's figures (Wowhead's statistics, a reconstructed server
  table, hand corrections), so every one is shown `~`: 10,140 of 17,282 item and NPC pairs (59%), 1,127 of the
  1,617 items that drop. Rule: a numeric correction, else the table a correction points at, else the server
  figure, else Wowhead's (the default order is inferred from the corrections file; Questie's code is not in the
  checkout). An item's sources are listed highest chance first after the quest's own zone.
- 2026-11-17 (data3): **new labels**: one per kind of objective (Kill 452, Collect 1,886, Use an object 39,
  Explore or event 74, Reach a standing 130, Cast a spell 2, Deliver 549, Talk to 877 in the Alliance view;
  Deliver / Talk to are a guess on new quests), "Ends in <zone>" (614 Alliance, 530 Horde) and "Returns" (481 /
  390), the last two baked as `q.endsIn` / `q.returns`. "Returns" needs the chain to have been to a giver
  elsewhere before it comes back within 6 map units of where the quest starts; without that it would be 2,001
  quests. Open: whether "Reach a standing" should stay (reputation given or needed adds no label).
- Data size 4,759,335 bytes (57%); Horde records 97 to 107; 38 test files pass. Nothing seen in game.

**CHANGELOG**, under Added:

- Drop chances: under an item objective each monster shows its chance (`Drops from Riverpaw Outrunner (level
  9-10), ~40%`), the likeliest first. The figures are the original game's (through QuestieDB), marked `~`, for
  10,140 of 17,282 item and monster pairs.
- New labels: what a quest asks for (Kill, Collect, Use an object, Explore or event, Reach a standing, Cast a
  spell, Deliver, Talk to), "Ends in <zone>" when it is turned in in another zone than it starts in, and
  "Returns" when a later quest of its chain brings you back to where it starts.
