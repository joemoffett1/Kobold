# The profession pages (M1-045)

`WikiProfData.lua` (the facts, logic only) and `WikiProf.lua` (the page kinds, logic only), after `WikiClass.lua` in
the `.toc`. Layout frozen to the prototype's `sections/profs.js` (shots `profs_0` .. `profs_4.png`).

## Page kinds

| Kind, variant | What |
|---|---|
| `profs` | the landing: Your professions (from `NS.env().skill`), All professions grouped Crafting, Gathering, Secondary |
| `profession`, id | a profession: crafting (Recipes by skill, Materials, Trainers) or gathering (What it gathers, By zone, Trainers) |
| `profession`, id, `@<map>` | a gathering profession in one zone: its nodes and the zone's map thumbnail (click: Show on map, `WikiMap.show`, with the node layer on for herbs and ore) |
| `profession`, id, `recipes` | every recipe: Learn / Yellow / Grey, Makes, Materials, Learned from; picker "Learned from" (`Wiki.pick "from"`) |
| `profession`, id, `nodes` / `nodes@<map>` | every node (Herbalism, Mining), creature (Skinning) or water (Fishing) |

The twelve professions, their order and kinds are `PD.PROFS`.

## The facts (WikiProfData)

One shared state `PD.data()`, read in slices by `PD.step()` (phases recipes, items, teach, trainers, nodes, nodesIn,
skin, fish, finish; about 120 slices, 1 to 2 ms each, 25 ms in all on the data of 2026-12-13). The page's work
(`PF.workOf`) steps it through `Wiki.wait`; leaving cancels; `PD.reset()` lets it go (a stale work object never steps
a new state). About 4.7 MB while kept; let go 30 s after the last profession page (`Wiki.listen`).

- Trainers of a profession: the NPCs of `crafts.teaches` teaching one of its recipes (the prototype's rule). Before
  Kobold DB's fifth round 74 of the 156 trainer rows were named only by the Compendium part (Level and Faction "no data
  yet"). Since it (data 2026121308) the Quests part carries QuestieDB's trainers and flight masters: all 156 have a
  level, side and title from it. `PD.npc` also reads the part's `serviceInfo(npc)` (through `WikiData.serviceInfo`)
  for a trainer the Quests part lacks: level, side, title, marked F in the Level and Faction cells ("Alliance F"; no
  side: "no data yet"); no profession trainer needs it on 13f (tested with Murak Winterborn 373). The creature page
  takes the same (`WD.creatureFacts`: title, level, side, `f.serviceMark`; About's Level "62 F").
- A seen item (the part's `seenItem`) carries its mark: "Goblin "Boom" Box F" in Makes and Materials
  (`PF.itemShown`); its item page opens with its name, "seen in WoW Forever F" and how it comes (`WD.item` sets
  `f.seen`, `f.nameMark`; `WikiItem.model`'s lead), never "not in the data".
- A recipe is left out when its spell, product or a material is hidden, or when it is learned only from hidden recipe
  items. **Which crafts stay is the data part's decision** (fix 2026-12-13, `PD.partDecides()`): when the Compendium
  part is installed and `C.listsCurrent()` is true, the workshop decided every craft at the source (kobold-db
  `build/left_out.py` `crafts_out`: a left-out craft is not shipped in the Crafts part; a craft our collectors saw in
  WoW Forever is kept even when the client has no record of its items) and the part's `hidden()` is the only rule
  here. Only when it cannot answer (no part, an older reader, parts of another build) Candle's own fallback applies:
  a product or material not in the Items part (the client has no record of it) leaves the recipe out. The 2026-12-13
  rule had left out 245 recipes, 57 of them known to the owner's character (Goblin "Boom" Box, Speedstone, Dirge's
  Chops, Core Marksman Rifle). An item the Items part lacks takes its name from the part's `seenItem`; one with no
  name yet (a material) shows "item <id>" in the "no data yet" style (`Wiki.noData(text)`), never blank. Learn at: the trainer's skill, else the recipe item's rank, else
  the client's `min_rank`.
- Fishing keys are mixed: EG Link's are map ids, CMaNGOS' are AREA ids (300 Misty Reed Strand, not map 300 Razorfen
  Downs). A water whose lines are all CMaNGOS' (`~`) is not named as a map: "area <id>", no zone (12 of 28). No part
  ships area names; the prototype named them (Cliffspring Falls, Sar'theris Strand ...).
- Node skill: `Compendium.objectLock` (the original game's, always shown `~`). Node items have no rates.
- Skinning: `compendium.dropsBy.s` (every skinnable creature; the prototype counted 269 from one source, the part 875).
  Fishing: `dropsBy.f`; an area id with no zone record shows "area <id>".

Fishing waters (2026-12-13): a water's name is the part's `area(id).name` (fourth round; CMaNGOS' fishing keys are
area ids), guarded; "area <id>" only when the call is missing or fails. `PD.data()` is kept per part table (a state
made before the part loaded is made again).

## Differences from the prototype

- No search box on the recipes page (edit box rules); the "Learned from" picker only.
- The zone tool is All zones / My zone / the picked zone (no popup list of every zone).
- No green-skill column: not a departure. The prototype's code draws Learn / Yellow / Grey only (`dot('o' | 'y' |
  'x')`; its CSS has a green swatch it never uses). Green would be derivable ((yellow + grey) / 2 matched Shiny's for
  every recipe, kobold-db notes/recipes.md) but the frozen layout does not show it.
- Enchantment names with the game's `$` codes show `?`.
- The prototype draws no node map (profs.js has none; no `profs_*map*` shot): the node layer below is ours, its dots
  the Places map's way.

## On the map: the node layer (fix round, 2026-12-13)

Through `WikiMap.addLayer` (notes/wiki.md, "Map layers"). `WikiProf.addLayers()` (from `register()`) adds two layers,
`prof:182` (chip "Herbs", green dots) and `prof:186` (chip "Ore", copper dots); Skinning and Fishing have none (no node
points: creatures and waters). OFF until the player clicks a zone's map on the `@<map>` or `nodes@<map>` page (the map
spec carries `layer`; `WikiMap.show` switches it on after the click's opener succeeds) or the chip in the strip above
the game's map (or, with no room for it there, the "Herbs: on / off" switch in the panel below or beside the map).
Each layer carries `ready = WikiProf.nodesReadable(prof)` (map layer review 2026-12-13): `nodePoints(prof, 0)` answers
nil with no Compendium part installed, and a layer not ready shows no chip and cannot be turned on (asked at each
paint, so a part loaded after Candle still brings it). `addLayers()` answers how many can be read now.

- `WikiProfData.nodePoints(prof, map)`: read for ONE map only, never the whole table: the Compendium part's
  `nodesIn(map)` (the count), `node(obj).kind`, `objectLock` (skill, "~"), and the points from the Quests part's object
  record for that map (`{1413:[[x,y],...]}`, one `find` to the map's segment). Hidden objects and a map the Compendium
  leaves out give none. The Barrens' herbs: about 1 ms.
- `WikiProf.layerMarks(prof, map)`: a mark per place `{ x, y (0..1), tip, link }`; the tooltip (name, "Herbalism
  skill ~ N", "N places in <zone>") and the link (`profession`, id, `nodes@<map>`) shared by a node's places.
- The Barrens: 550 herb places, drawn 300 (thinned evenly), "+250 more" in the strip; 108 ore places, all drawn. A
  capped map's answer kept: about 65 KB.
- Head links (the prototype's `h2(..., 'all recipes ›' / 'every node ›')`): a section's `headLink` (an additive field of
  `Wiki.lua`'s normaliser, drawn by `WikiPage`'s `sectionHead` at the head's right end): "all recipes ›" on Recipes,
  by skill; "every node ›" (creature, water) on What it gathers and By zone (or the zone's list).

## Tests

`tests/lua/wikiprof_test.lua` (316 checks; section 9: which crafts stay, with a stand-in craft the part keeps, hides, cannot answer for, and without the part; section 8 the fix round: the layers, nodePoints with a hidden node, the
marks' tooltip and link, the cap on the busiest map, Show on map switching the layer on, the layers not ready with
the Compendium part taken away and ready again when it is back, the head links drawn and
clicked, and the map panel's bosses against the dungeon page's for all 272 bosses); scenes `compendium-profs`,
`compendium-profession-*`, `wikimap-herbs`, `wikimap-herbs-ore` in `tests/lua/picture_scenes.lua`; toc_mock's M1-045
block.
