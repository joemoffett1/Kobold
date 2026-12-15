# The Professions tab under the map, design A (2026-12-14)

`KoboldsCandle/HubTabProfsData.lua` (logic, no game call) and `KoboldsCandle/HubTabProfs.lua` (drawing). A BODY of
the shelf (`notes/hub-shelf.md` "Bodies"): `NS.HubShelfBodies.prof`. The owner picked design A ("Im cool with A for
all for now"); target pictures `docs/work/kobolds-compendium/prototype/tools/shots/shelf_professions_A_city.png` and
`_wild.png`. **Not seen in game.**

## What it shows

- **A row of the twelve** (WikiProfData.PROFS regrouped as the profession pages group them: Alchemy, Blacksmithing,
  Enchanting, Engineering, Leatherworking, Tailoring, Herbalism, Mining, Skinning, Cooking, First Aid, Fishing). Each
  cell: the number of things here above, the icon (`Skin.resolve("skill:<id>")`, the file ids `Skin.SKILL_FILE`
  PLAN.md 7 records; no new registry entry), the name under it. The player's own are ringed in gold and named with
  their skill ("Alchemy 212"); when the client's measure says the name does not fit the cell, the short name
  ("Smithing", "Leather") with the skill, then the short name alone. Nothing here: "-" and the icon at 35 % alpha,
  desaturated. The open one is lit (a `hubPanel2` fill and a 2 px gold line under it).
- **What a number counts**: the profession's trainers here + its distinct recipes sold or dropped here (a recipe sold
  by three vendors is ONE row, "Vendor A +2"; one sold AND dropped is one row) + its kinds of herb or ore (objects of
  one name are one row: The Barrens' two Peacebloom objects, 73 and 26 places, are one row of 99). The tab's label is
  the twelve added (`count`). Skinning and Fishing have no gathering lines in the zone job (no data): only trainers.
- **World drops are not "here"** (coordinator's ruling after the review of 2026-12-14, SP1): a recipe whose job item
  row says world, that a creature here drops and no vendor here sells (`D.worldDrop`, the Items tab's own
  `HubTabItemsData.outOf` "world" rule) is neither listed nor counted. The open profession's head says "13 world-drop
  recipes not listed" (first in the recipes' head; when nothing is left: in the one calm line). Numbers with the
  shipped data (things here / of them recipes / world drops left out; the Items tab's Recipes): Undercity 51 / 32 / 0
  (32), Western Plaguelands 34 / 27 / 98 (21), The Barrens 355 / 339 / 114 (333), Orgrimmar 57 / 37 / 21 (37). The
  difference left (6 in Western Plaguelands and The Barrens) is the drops under 5 %, which the Items tab puts in its
  "Rare drops" box and this tab lists (owner's call, SP1); `hubtabprofs_test` pins that it is only those.
- **ONE number on the label** (the review saw 133 on another tab, 132 once picked: the shelf's own count, the job's
  line count `#job.profs`, showed until this tab had been opened). `count(ctx)` now takes the zone's group shown or
  not (`D.open(zone, true)`: the job only if `HubZoneJob.peek` keeps one; nothing started), and `D.count` works the
  number out WHOLE the first time it is asked once the job is done. While the job runs both counts are nil.
- **Under the row, two columns** sharing the width (`D.columns`: the left a third, 180 to 300 wide; 288 + 611 at 900,
  236 + 501 at 738). An empty column gives all its width to the other, and its sentence ("No Herbalism trainer in
  Western Plaguelands.") goes quietly at the right of the other column's head. Neither: one calm line across ("Nothing
  for Fishing in Western Plaguelands."). Heads "TRAINERS HERE n", "RECIPES SOLD OR DROPPED HERE n" (narrow: "RECIPES
  HERE"), "TO GATHER HERE n"; while the player's own profession is open, the right head's quiet right part is the
  colours' key "green: you can use it now, red: your skill (130) is too low".
  - a trainer: name (Friz 13), rank title small (`WikiProfData.npc(id).title`, cut by its box, whole in the tooltip),
    "teaches to 200" at the right (green when above the player's skill, "to 140, below you" faint when not).
  - a recipe: the item's icon, the name in its quality's colour, "needs 35" in green / red by the player's skill, the
    price (copper from the Items part; a drop's rate in `hubDim`, its "~" kept), who sells or drops it ("+N" for the
    others; dropped from the column under 560 wide, the price under 380: both are in the tooltip). Ordered by the skill
    needed, then name.
  - a herb or ore: its item's icon, name, "65 spots" small, "needs ~ 220" toned (the "~" kept), an "on map" press.
- **Which is open with no click**: one of the player's professions with something here: the one they gather with
  here first (a herb or ore of theirs grows here: outdoors), else the one with the most here (a city). A player with no
  profession, or before the game has told the skills: the first profession in the row's order with something here.
  The player's pick is kept for the session over zone changes.
- **Tones** (`D.needTone`, `D.teaches`): skills not told (no `env.skill`) -> no ring, nothing green or red ("plain");
  `env.skillAll == false` and the profession not listed -> not known (plain); listed as 0 / not the player's -> dim.

## Presses

| Press | What |
|---|---|
| an icon | `HubTabProfsData.pick(id)`; the shelf repainted through `host.dirty("shelf")` |
| a trainer row | as a Monsters row: an open quest closed (`host.state:back()`), then `Hub.select(row)`: his dot on our map (HubPicks), his page small at the side (HubSidePage, the window's `sideChoice` for a creature). The row's `at` is the job's, else `WikiProfData.pointsOn` of his Quests-part record |
| a recipe row | hover: `QuestSheet.itemTip` (the game's item tooltip, our lines under it: every seller with the price, every dropper with its rate and mark); click: `HubShelf.pickFromBody(frame, row)` (its link: the item's page); shift-click with the chat box open: its link in that box (probe below), no page |
| a herb's row or "on map" | `Hub.select(row)` (`kind = "node"`, `type = "Herb"/"Ore"`, `at` = every object's points): that herb's dots, the same layer and the same path as a Gathering tab row. `HubPicks.showLayer` takes only a WHOLE profession's layer ("prof:182": every herb node of the zone), not one herb, so it is not used here |
| the wheel | each column by itself, `D.SIZE.wheel` (3) whole rows a notch, clamped (`D.scrollTo`) |

## Probes (game calls only in `HubTabProfs.lua`, behind `type()` and `pcall`; noauto_test passes without a new line)

- **The chat link**: through the ONE helper `NS.Game.chatLink` (Game.lua, the Items tab's too), asked on every left
  click of a recipe row (no Shift check of the tab's own since M1-086: the helper reads the game's link modifier,
  `IsModifiedClick("CHATLINK")` else `IsShiftKeyDown`), an active box (`ChatFrameUtil.GetActiveWindow` else
  `ChatEdit_GetActiveWindow`), the game's own link, the insert (`ChatFrameUtil.InsertLink` else `ChatEdit_InsertLink`;
  which set Forever has is assumed, not seen in game). Success: the game's `true`, or the box's text grew with the
  link. Anything else: the press is a plain click (the item's page). `notes/hub-tab-items.md` "Probes" has the rest. `HubTabProfs.probes.link` says why. The mock checks a plain
  click with the box open (no link) and a `false` / nil answer (the page), each seen red.
- **"You know it"**: no env has `recipeKnown`. `HubTabProfs.known(spell, env)` asks `env.recipeKnown` first, then
  `IsPlayerSpell(spell)`, then `IsSpellKnown(spell)`, with no window open. ONLY a true answer is believed ("you know
  it", faint); anything else shows "needs N". Whether either call answers for a profession's recipe on Forever is not
  known; `HubTabProfs.probes.known` names the call that answered true.

## Work, counted (no clock)

The zone job (`HubZoneJob.start`) is shared with the shelf's own reading; `D.work` steps it only when nobody stepped it
since (`job.steps`). Once the job is done, the count is worked out in ONE piece (grouping the job lines, looking up
each recipe's item row, taking the world drops out: each line and item row read at most once, as the job's own cut
reads every item row in its last step): 451 rows in Undercity, 514 in Western Plaguelands, 879 in Orgrimmar, 1,677 in
The Barrens (477 lines + up to 1,356 item rows). Then slices of 30 rows of the OPEN profession (the one sort of its
rows in the first). One `D.work` a paint; the shelf paints a busy body once a frame. The most rows one detail slice
touched is 30 (The Barrens); The Barrens' first open settles in 99 works (the job's own steps included). Rows drawn a
paint: at most both columns' whole rows (6 + 6 at 900 x 218, 3 + 3 at 738 x 152).

## Contract

```
HubTabProfsData: twelve(), prof(id), open(zone [, noStart]) -> g | nil, why, peek(zone), work(g) -> more, what,
  busy(g), count(g), worldDrop(recipeRow), worldWords(n),
  pick(id|nil), picked(), reset(), rank(env, id) -> rank|nil, told, first(g, env) -> id, why, model(g, env [, opts]),
  need(row, rank, known) -> text, tone, teaches(row, rank) -> text, tone, tip(row, rank) -> lines, countWords(cell),
  needTone(rank, level), money(copper), SIZE, columns(w, leftHas, rightHas) -> lw, rw, rowsFit(h), scrollTo(top, n, fit, d),
  SLICE { lines = 150, index = 400, detail = 30 }, WORDS
HubTabProfs: build, layout, paint, hide, count, busy (= NS.HubShelfBodies.prof), objOf(frame), view(frame),
  pressCell(frame, i), pressRow(frame, "left"|"right", i [, part]), enterCell, enterRow, wheel(frame, col, delta),
  chatLink(itemId) -> ok, why, known(spell, env), shiftDown(), probes, log, made, FONT, TONE, WORDS, SLACK, MIN_SUB
```

## Tests and pictures

- `tests/lua/hubtabprofs_test.lua` (plain tables, then the shipped data in four zones), `tests/lua/hubtabprofs_mock.lua`
  (the whole addon, the real window and shelf, the hub on and off).
- `tests/lua/hub_tabprofs_scenes.lua`: `hub-tabprofs-city`, `-city-small`, `-wild`, `-wild-small`, `-none`, `-unknown`,
  `-nothing`, `-reading`, `-barrens`, `-wide-font`, `-wide-font-small`. The picture tool draws a file-id icon as a
  letter badge and the stand-in's item quality colour is white: both differ in game. Cut rank titles ("Journeyman
  ...") are by design, as in the prototype.

## A person's name: on the map (M1-097, 2026-12-15)

A trainer's name and the seller (else dropper) named at a recipe row's end are a small box of their own
(`HubShelf.personBox`, a level above the row) in the link blue the cards use for places, lighter under the mouse,
tooltip "Click: show on the map". A press is `HubShelf.pickFromBody(frame, person, "person")`: the map goes to the
person's zone when it shows another (`Hub.showOnMap`), then the person is picked (`Hub.select`: HubPicks' dot,
"Showing: <name>", the creature's page at the side). The row keeps its own click (item page), shift-click (link) and
right-click (wiki menu). The place: `HubShelf.person(npc, name, zone)`: the Quests part's spawns (this zone first,
else the lowest map number that is a zone), else the Compendium part's one point (vendors such as Gishah). No place:
the name stays plain. At the small window the seller column is given up (the tooltip names them): nothing to press.
Picture: `hub-pick-person-gishah` (Undercity, Tailoring, "Gishah" on Pattern: Phoenix Bindings pressed; window
1560 x 820): one place is drawn as a gold ring ABOVE the quest marks (`notes/hub-picks.md`). The seller column shows
from a recipe column of 560 px (`showWho`); at the default window it is given up and only the trainers are pressable.
A right-click on a name opens the row's wiki menu, a shift-click links the row's item (review M1): the box acts only on
a plain left click.
