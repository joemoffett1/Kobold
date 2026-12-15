# The shelf's data, six tabs (+ the zone job's two): `HubShelfData.lua` (slice S03, ticket M1-062)

The models behind the tabs under the map. The contract is `notes/hub.md` "3.3.4 The shelf's model"; this note
says how the file meets it and what it adds. Logic only, no game call. **Not seen in game.**
Test: `tests/lua/hubshelf_test.lua` (needs kobold-db). Review and fix round: `docs/work/kobolds-compendium/research/
own-window/review-S03.md` (in the top folder).

## Where each tab's rows come from

| Tab | Rows | Same as |
|---|---|---|
| take | `View.rows(zone, env, {})` section `take`, as it is | View's list and the map's marks (`View.markers`, the same build) |
| have | section `log`, ready ones first (`Panel.logSplit`; a copy of its rule when `Panel.lua` is not loaded) | View's list |
| mob, npc | `WikiPlaceData.scan(map)` rows, split for `env.side` by `WikiPlaceData.split` (see "Monsters and NPCs by side") | the zone page's Creatures tab / its People tab less the ones with no role |
| gath | `WikiPlace.gatherGroups(map)`; node places from `WikiProfData.nodePoints` | the page's Gathering tab |
| place | `WikiPlace.partsRows(map, id, key)`, then `WikiPlaceData.doors(map)` | the page's Places tab and its Dungeons box |
| item | the zone job's `items` (its cut: drops here, one row a vendor) and `note` | `HubZoneJob` (S08) |
| prof | the zone job's `profs`, `HubZoneJob.apply(job, env)` once ready | the job |

Not in the game yet: the shelf follows the one rule, `Model.notInGameHidden` (inside `View.rows`, honouring
`env.showNotInGame`), and adds no filter of its own, so the take tab and the map's marks agree in both states (the
review's fix: the extra `Wiki.hidden("quest")` filter is gone).

Never `Panel.items`: the shelf ignores the old list's search text, folds and filter bar. It honours the marker filter
only: `state.filter` set, `state:filterIds(env)` -> the take and have rows keep those quests,
`showing = { label = state.filterName }` (the giver, "and N others" when the mark merged several), and the empty
line names the giver. A zone the Compendium hides (`WikiPlaceData.hidden`, `Wiki.hidden("place")`): every tab
empty, "Not known to be in WoW Forever.".

Closed raids (review MF2): `WikiPlace.partsRows` itself now drops an area or town row named after a place the
Compendium leaves out, or inside one (`WikiPlace.hiddenPlaceNames()`: the names of the zone records its hidden lists
hide, less a name an open record also carries; no name written by hand). Audit over the 79 zone maps with a map
(81 records less the two world maps): 1,031 Places rows scanned, 2 dropped (Stranglethorn Vale: Zul'Gurub; Silithus:
Ruins of Ahn'Qiraj); 32 doors, 321 towns and 982 sub-areas scanned, none other named a left-out place. The open
raids (Onyxia's Lair, Hyjal Summit, The Barrow Deeps) stay.

## Row fields (beyond 3.3.4's)

- quest rows: `xpText`, ready to draw: "1,234 xp", "~ 1,234 xp" (an estimate), "reputation" (no XP, a reputation
  gain in `repReward`), else "" (the XP column's `text` answers it; the drawer adds nothing). `xpEst`, `ready`
  (have), `quest` (the record). `name` is `Model.taggedName`; if two rows of one list still read alike, View's own
  list name is used, then the quest's number. `from` = the giver's name, `where` = its hub's name (`Model.hubs`, else
  `DB.hubName` at the spot). `needs` (have) = `View.todo` (read on every model); ready = "done, hand in"
  (`HAND_IN`). `next` = the first open objective's place (`Box.objectiveWhere`, "~" kept); ready = the hand-in person
  and hub. `at` = the giver (take) or the hand-in person (have, ready) when on this map.
- creature rows: copies of the scan's rows (the page's are never written to), plus `kind`, `link`, `at` (every
  spawn point on the map). Sorted once a side's split is made: monsters by level (`minLevel`; none last) then name,
  the other side's people after them by name, NPCs by name. Rows with a role carry `where`: the quest hub at the first
  spawn (`DB.hubName`). Fields from WikiPlaceData (every scan row): `role`, `does`, `critter`, `reactSide`, `react`,
  `sideGuess`, `sideHow`; the shelf's own: `theirs`, `guess`, `sideUnknown`.
- gath rows: `type` Herb / Ore / Fishing, `needs` "Herbalism ~ 150" (the lock's own mark), `where` "12 spots in this
  zone" (the data has no area per node), the fishing line's name is what the water gives. Link: the profession's
  nodes page.
- place rows: `type` "Town, Horde" / "Place" / "Dungeon, levels ~ 30 to 40" (the range only once the level index is
  whole), `what` "area level 20, flight point, quest hub" / "door at 45, 32". One row a name: an area of a door's
  name is merged into the door's row ("door at x, y; area level N, ...": Onyxia's Lair, Maraudon); two areas of one
  name are one row (Moonglade, Winterspring).
- item rows: the job's (`mark` "~" when only the original game records the source); a folded vendor is
  `kind = "creature"`, `vendor = true`, `source` "sells 81 things", no price (Sells for "", not "no sale").
- columns: no `drop` order is named (the drawer has its own `HubShelf.DROP`). The take and have tabs give the
  quest's name the room (min 200, flex 1.6) and cut From / Where / Still needs / Where next first. mob is a copy of
  `WikiPlace.CREATURE_COLUMNS`, npc of `PEOPLE_COLUMNS` plus "Where" (`where`), all `sortable = false`; no "For
  you" (M1-062-D1, its default). Text functions: quest level ("scales" below 0), XP (`xpText`), prof level =
  `levelText`, owned Yes / No / "no data yet", sell = price, "no sale", or "" (a vendor row, an unknown price).

The spec's Monster columns the data cannot give: **Kind** (beast, humanoid ...: `C.kind(npc)` exists in the
Compendium part but the zone's scan does not read it; reading it per creature is a new read on the scan, the page's
file), **Where** (no place name per spawn: only points, and `DB.hubName` names quest hubs, which monsters seldom
stand at), **Quests** (no reverse index creature -> quests in the scan; `View` builds objectives per quest, not per
creature). **How many** is the page's "Spawns here". Friendly to is the page's and stays.

## Work, a slice at a time

- `model` works out the shown tab: quest counts always (one `View.rows` call); gath and place at once when shown;
  mob / npc and item / prof leave their work to `step()`. Every model call sets the shown zone and tab.
- `step()` works for the shown zone only, one slice a call: first the shown tab's own work (the creature scan, or the
  zone job), then the other tabs' counts in this order: gathering (one slice), places (three: the zone's area in
  WikiPlaceData's area index, its towns and doors, the rows), the creature scan, the zone job. Every tab's `n` is
  filled by `step()` after the shown tab is ready; `n = nil` only while that work runs (or for Items and
  Professions when no zone job is loaded).
- A zone or tab no longer shown is never stepped again; what it read is kept with its zone (2 zones, `KEEP`) and goes
  on from there when shown again.
- mob / npc: one `scan.step()` (`PD.SLICE` = 600 records) or a copy of `HubShelfData.SLICE` = 250 rows a call.
- item / prof: the job's own `step()` once a call (it takes its clock itself).
- `step() -> more, did`: true, true after every slice, the last one too; false, false when nothing is left. So the
  drawing's pump (repaint when `more` turns false after a true) repaints once the rows and counts are there.
- A slice that raises is reported (`NS.caught`) and its work is dropped: the tab reads as done (a failed zone job:
  Items and Professions "no data yet", count 0).
- `forget(zone)` (nil = all) drops ours; the page's scan and the job are their owners'.

Measured off-game (os.clock, 1 ms resolution, the shipped data of 2026-12-13, every zone from cold): longest step
5 ms (creatures, gathering, places); worst zone The Barrens, 376 creatures (244 monsters, 132 NPCs), about 20 steps
for all its tabs. WikiPlaceData's area index is one pass over the part's areas the first time in a session (8 to 15
ms, WikiPlaceData's loop, alone in its own slice). The zone job's Barrens through the shelf: about 75 steps, longest
4 to 5 ms, 146 rows (98 drops + 48 vendors, "+465 world drops"). The first quest model of The Barrens costs about
4 ms of ours on top of `View.rows`' own build (about 240 ms cold, which the window's list and marks pay anyway).

## For notes/hub.md 3.3.4

Replace the code block's last four lines (from `HubShelfData.TABS = ...` to `HubShelfData.KEYS, ...`) with:

```
HubShelfData.TABS = { "take", "have", "mob", "npc", "item", "gath", "prof", "place" }
HubShelfData.LABELS[key]           the tab's words ("You can take" ...)
HubShelfData.step() -> more, did   one slice of work for the shown zone (the last model call's): the shown tab's own
                                   first, then the other tabs' counts (gathering, places, the creature scan, the zone
                                   job). The drawing calls it from its OnUpdate. more is true after every slice done,
                                   the last one too; the call after the last answers false, false. did: this call did
                                   a slice. The drawing repaints when more turns false after a true. Work of a zone
                                   or tab no longer shown is not done.
HubShelfData.waiting() -> nil | { zone, key }   the next slice (key "creatures" | "job" | "gath" | "areas" |
                                   "towns" | "place"; tests)
HubShelfData.forget([zone])        drop what is kept for a zone (nil: all); the page's scan and the zone job are
                                   their owners'
HubShelfData.KEYS, HubShelfData.columns(tabKey)   the column keys per tab; a tab's columns (mob: a copy of
                                   WikiPlace's CREATURE_COLUMNS; npc: PEOPLE_COLUMNS and "where"; sortable = false;
                                   no drop order: the drawer's HubShelf.DROP)
HubShelfData.WAIT[tab | "itemWork" | "profWork"], HubShelfData.EMPTY[tab | "takeOf" | "haveOf" | "noZone" |
                                   "hidden" | "noGather"]   the wait and empty lines (ours, not seen in game)
HubShelfData.NO_DATA = "no data yet", NO_SALE = "no sale", HAND_IN = "done, hand in", REPUTATION = "reputation"
```

Add after "`row = { id, kind = ...`": `kind` "creature" is also a Professions row for a trainer and an Items row for
a vendor (`vendor = true`, the zone job's). A quest row's `xpText` is the XP cell ready to draw ("1,234 xp",
"~ 1,234 xp", "reputation", ""). An NPC row's `where` is the quest hub at its first spawn. Monsters are in level
then name order, NPCs in name order.

Replace the paragraph "Stub today: the eight tabs ..." with:

> Built (S03, 2026-12-13, not seen in game): take, have, mob, npc, gath, place from the readers above, Items and
> Professions from `HubZoneJob` once its job is ready (`wait` "Working out this zone's items..." until then). Every
> tab's `n` is filled by `step()` after the shown tab is ready; `n = nil` only while that work runs. The take tab
> follows `Model.notInGameHidden` alone, as the map's marks do. A zone the Compendium hides: every tab empty,
> `empty = "Not known to be in WoW Forever."`. `note` (Items) is the zone job's line under the list ("+465 world
> drops"), or "Items: no data yet" / "Recipes: no data yet" when the job could not read them. Places lists no place
> the Compendium leaves out (`WikiPlace.partsRows`) and one row a name. Details: `notes/hub-shelf-data.md`.


## Monsters and NPCs by side (2026-12-14, after the owner's Undercity report and its review)

Seen in game by the owner (Horde, Undercity, hub on): "Monsters 116 · NPCs 113", the monsters nearly all the city's
own people. Cause: 114 of the 116 were creatures the Quests part lacks (named by the Compendium part, `nameOnly`)
with no side in the data (Compendium `kind.side` empty, no sighting; over the whole part 2,873 of its 2,930 such
creatures, 1,538 with no kind record at all), and the old rule (`person` = the data gives a side) made every one a
monster, for either side. The first fix guessed too much (review: `docs/work/kobolds-compendium/research/own-window/
review-monsters.md`, about 91 wrong names in a sample of 1,880); the fix round follows the coordinator's rulings:
"a wrong name is worse than a missing one". The rule is `WikiPlaceData.standing(row, side)` (notes/wiki-place.md,
"Who is to whom"):

- **mob**: what the player's side can attack here (`standing` "foe": hostile in the data, the side fix, a sighting by
  THIS side below neutral, or "~" a kill list / kill XP on a creature with no side away from a town), by level then
  name. A guessed row is a copy with **`row.guess = true`**.
- **the other side's people are not listed** (ruling 6): counted in the NPCs tab's note, "+N Alliance people,
  attackable, not listed" (`HubShelfData.THEIRS_NOTE`), the rows kept in `creatureSplit(...).theirsRows` (copies,
  `row.theirs = true`). The note sits on the NPCs tab because the Monsters tab's note is HubPicks' line
  (`hubpicks_mock` reads it whole).
- **npc**: friendly to the player's side or both AND doing something (`row.role`: one of the service flags, a
  battlemaster, or `row.does`: sells, trains, gives or takes quests, or a name that says the service); the ones the
  data gives no side that do something carry **`row.sideUnknown = true`** (Friendly to "no data yet").
- left out, counted in **`m.note`** (npc tab): "+N guards, townsfolk, critters and others not listed" (friendly, no
  role; critters, pets, totems; mounts on show), "+N with no data yet, not listed" (no side, no guess, no role, no
  kill evidence). **`m.counts = { folk, unknown, theirs }`** on the mob and npc models.
- side nil (not known yet): a creature of either side counts as friendly, none as theirs.
- The split is made by the model once the copy is whole, one per side, kept (`cw.sides`); `cw.all` is the copy.
  `HubShelfData.creatureSplit(cw, side)`, `FOLK_NOTE`, `UNKNOWN_NOTE`, `THEIRS_NOTE`, `SIDE_NAME`.

Monsters / NPCs / left out / no data yet / the other side's people (counted, not listed), off-game, data of
2026-12-14:

| Place | Horde | Alliance | before (either side) |
|---|---|---|---|
| Undercity | 2 / 141 / 86 / 0 / 0 | 2 / 4 / 5 / 0 / 218 | 116 / 113 |
| Orgrimmar | 1 / 183 / 75 / 0 / 0 | 1 / 15 / 12 / 0 / 231 | 109 / 150 |
| Stormwind City | 1 / 3 / 5 / 0 / 307 | 1 / 206 / 109 / 0 / 0 | 151 / 165 |
| Darnassus | 0 / 6 / 9 / 0 / 141 | 0 / 107 / 49 / 0 / 0 | 74 / 82 |
| The Barrens | 154 / 118 / 11 / 64 / 29 | 154 / 48 / 25 / 64 / 85 | 244 / 132 |
| Tanaris | 77 / 48 / 1 / 20 / 1 | 77 / 48 / 0 / 21 / 1 | |
| Westfall | 77 / 3 / 12 / 16 / 31 | 77 / 27 / 19 / 16 / 0 | 115 / 24 |
| Hillsbrad Foothills | 46 / 42 / 6 / 24 / 53 | 46 / 42 / 31 / 24 / 28 | 76 / 95 |

Not seen in game. Known gaps (a missing name, never a wrong one): a creature the Compendium part names has no title
and no flags, so a banker or stable master whose name does not say it (Undercity's Mortimer Montague, Anya Maulray;
QuestieDB has them as "Stable Master", flags 8193) is left out; reported for Kobold DB.

## The Bosses tab (S26, ticket M1-077, 2026-12-14)

- A ninth tab, key `boss` ("Bosses"), **first** in `m.tabs`, only when the zone is an open dungeon or raid
  (`WikiDungeon.instances().byKey`: closed raids and unconfirmed dungeons are not there) with a boss list. No list:
  no tab (not an empty one; `EMPTY.boss` stays as a safety). `HubShelfData.TABS` stays the eight outdoor tabs.
- Rows: `HubShelfData.bossRows(zone, env)`, computed in `model` (one read per zone and side, no step): one per row of
  `WikiDungeon.bossRows`, id/key `"boss:<encounter>"`, `kind` "creature" with `link = { kind = "creature", id = npc }`
  when `WikiMap.bossCreatures` finds its creature, else `kind` "boss" and the boss page as the link. Columns `name`
  ("3. Miner Johnson": number and name in one text), `where` (the dungeon page's Place words, `~` kept; "no data yet"
  when the data has none), `quests` (names when at most `BOSS_NAMES` = 2, else "N quests"; quests "not in the game
  yet" and hidden ones left out). `colour` grey for a boss the list dims.
- The tab shown: entering a dungeon shows Bosses whatever the hub's tab was; the player's own press there
  (`HubShelfData.chose(key)`, called by HubShelf's tab press) is honoured; leaving with Bosses chosen gives back the
  outdoor tab the player had. A reader asking for a tab other than the hub's gets that tab. `resetTabs()` for tests.
- The picked places' note (`NS.HubPicks.note(zone)`, its 300-dot cap) is joined to `m.note`.
- (review S26) A boss row with no one creature: `kind` "boss", `noCreature = true`, `link = { kind = "dungeon",
  id = zone, variant = "boss:<encounter>" }` (the boss page); its Place cell ends with `BOSS_PAGE` (" \194\183 its page").
  The Bosses tab's `m.note` is `BOSS_NOTE`, what ~ and F mean in the dungeon page's words (`WikiDungeon.MARKS_NOTE`).

## Quest status: levels, Rep, Not yet, Never, Done (M1-087, M1-089 shelf half, M1-090..092; 2026-12-15)

- **Levels after the name** (M1-087): the Level column is gone from both quest tabs. `row.lvText` ("33", "scales" for
  a level the data gives as below 0) and `row.minText` ("min 28") come from `HubShelfData.levelWords(row)` (the record's
  `level` and `minLevel`); `levelFields(row, q)` sets them on every quest row (take, have, and the three status lists).
- **Rep** (M1-089, the take list only): `row.rep = HubShelfData.repOf(q, env)` -> `{ text, lines, n }`. `text` is the
  cards' one wording, `NS.HubCardsData.repText(q, env)` ("250 Undercity +2", the `~` kept), read at run time
  (HubCardsData.lua loads after this file); `lines` are "Reputation: <each faction's words>" from the same reader
  (WikiQuest.visibleReps). Column key `rep`, title "Rep".
- **The status lists**, keys `notyet` ("Can't take yet"), `never` ("Can never take"), `done` ("Done"). Columns:
  notyet / never `mark,name,why,from,where`; done `mark,name,chain,note,from,where` ("repeatable" in Note for a quest
  `Labels.isRepeatable` calls one).
  - Not yet = View.rows(zone, env, {all=true})'s `notyet` section exactly; why = View.mark's own words ("Needs level
    14", "After: <quest>", "Needs <skill> N", "Needs <faction> N"). Sorted by the level it opens at (max(minLevel,
    the character's level)), level-only reasons first, then level, then id.
  - Never = View's `other` rows marked never, plus a scan of the zone's quests (DB.zone without a side: both
    factions') that no View row holds, not `Model.notInGameHidden`, whose `Rules.state` is never or lost; why =
    `Rules.stateLine` ("Alliance only", "Not for a Hunter", "Locked out: only up to level 29"). The other faction's
    (`row.theirs`) last, counted, folded in one press (`m.fold = { label = "Alliance quests", n, folded }`).
  - Done = View's `other` rows marked done (the game's record, env.done); "N of M" where M = the zone's quests this
    character can ever take (in a View row, not never, not elsewhere). A new env (a hand-in) rebuilds the work.
  - No quest in two lists: the take/have rows are View's; the scan reads only ids in no View row.
  - Same-named quests: `distinctNames` per list (the list's own rows), as the take list.
- **Work**: `statusWork` (kept per zone, rebuilt when View's all-view or the env changes); `statusNext` slices:
  "scan" QSLICE (30) ids a step, then each shown list QSLICE rows a step, then one step names, tags and sorts. The
  shown list first; the Never scan runs in the background after the shown tab's own work (order: scan, gath, areas,
  towns, place, creatures). Measured on the shipped data (stand-in Horde level 12 Hunter): Arathi m1417 everything in
  68 steps, Undercity m1458 in 76; a status list 1 to 4 steps.
- **One control** (`HubShelfData.STATUS_AS = "chips"`, the choice): `m.views` on the take tab = four chips
  `{ key = take|notyet|never|done, label, short, n, of, on, ready }`; `questView()` / `setQuestView(key)`,
  `theirsFolded()` / `setTheirsFolded(on)` (session only). `"tabs"` puts three tabs after "Quests you have" instead
  (drawn only for the comparison pictures). `shownStatus(tab)` says which list a tab shows.
- Unsure ("Might be for you") quests are under Can take since the review's fix round (M3, 2026-12-15): Rules calls
  them "unknown", so as far as Candle knows they can be taken; View's why ("... not checked") is in the tooltip.
- Fix round of `research/own-window/review-quest-status.md` (2026-12-15): a Not yet quest whose earlier quest is
  closed for good (the other faction's, never or lost, or closed through its own chain; `HubShelfData.doomOf`, a
  visited set) is under Never with "Needs X, which is the other faction's"; a Not yet quest waiting on the level and
  something else says both ("Level 45, after: X"), and the sort's tie-break reads Rules' fails; a row whose After
  names its own base name carries the whole data's chain tag (`Model.taggedName`, as the After text does); a quest the
  game says is done but the data gives to another race, class or faction is under Done; the scaling level reads "all";
  the level columns' widths are the client's measure (`HubShelf.levelWidths`).
