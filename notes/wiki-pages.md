# The Compendium's section pages (ticket M1-039, 2026-12-12; off-game only, NOT seen in game)

`WikiCreature.lua` and `WikiItem.lua` (after `Compendium.lua` in the `.toc`, logic only) are the first two real page
kinds. They are the template for the seven later section tickets (places, professions, classes, reputation,
dungeons, PvP, quests). The frame and its seams are in `notes/wiki.md`, the page facts in `notes/wikidata.md`.

## How a section's page kind is written

One logic file per section, `Wiki<Section>.lua`, no game call (the test greps for them):

1. **A builder** `X.model(facts, extra) -> page model`: plain data in Wiki.lua's shape. It takes what a data layer
   gathered (for creatures and items: `NS.WikiData`) and only words it. Keep it a pure function: the tests call it
   with WikiData's facts built at once (`opts.now`).
2. **The layout is the prototype's** (`docs/work/kobolds-compendium/prototype/sections/<section>.js`, the shots in
   `prototype/tools/shots/`): the same blocks, in the same order, with the same words and marks. Read the JS for the
   exact words (the lead, the fact lines, the info box rows) rather than the picture.
3. **Every block is drawn, empty or not.** An empty list shows one line: `gathering...` while it is being read
   (`loading = true`), `none known` when the data part was read and holds nothing (`s.empty = X.NONE`), `no data
   yet` when a part is missing (the default). WikiData's `facts.why[block]` says which.
4. **Columns are module constants** (made once: a repaint makes no new table), with `text`/`value`/`sort` functions,
   `withIcon`, `quality`, and a `source` column (`kind = "source"`) for the mark (C, F, G, ~).
5. **Links** go through the section's `link(row) -> { kind, id }`; an item row also sets `itemOf(row)` so the
   game's own item tooltip shows on hover; `tip(row)` adds lines (e.g. "Counted 120 times in WoW Forever.").
6. **Slices**: the build asks the data layer every time (it caches), and if it is not ready hands its work over:
   `Wiki.wait({ step, done, cancel })`. WikiPage's pump steps it a few ms a frame and repaints with `Wiki.refresh`
   (scroll, sort and "show all" are kept). Leaving the page cancels it. A section's own page (its list) does the
   same with its own `listStep`.
7. **Hidden**: first line of the build: `if Wiki.hidden(kind, id) then return { title, lead = Wiki.HIDDEN } end`.
8. **Register** at load: `Wiki.register(kind, { section = "<tree key>", title = fn(id), build })` and the section's
   own page `Wiki.register("<tree key>", { build })`. Search results open the kind once it is registered
   (`SearchView.wikiOpen`).
9. **Tests**: `tests/lua/wikipages_test.lua` is the pattern: 12 real ids of different kinds against the prototype's
   data (`tools/wikipages_expect.py` writes `tests/lua/wikipages_expect.lua`; compare loosely, 80 %, the prototype's
   snapshot is older), the blocks in order, the async path in the real window, hidden, memory. Picture scenes:
   `compendium-<kind>-page` (full) and `-empty`, looked at next to the prototype's shots.

## What the two pages show (and where they differ from the prototype)

Rewritten 2026-12-13 after the review of M1-039 (the "## Review" of the ticket): the pages follow the frozen prototype
(`creatures.js`, `items.js`) block for block.

Creature: lead, the fact lines (measured Health/Mana/Melee/XP; the original game's Armour/Resistances/Respawn "~"),
Abilities, ONE Drops block, Quests, Sells, Teaches, Where it stands, Dialogue; info box: the figure (a PlayerModel),
the map of the first zone, Reaction per side, About, Where, Does.
- Hide rules (the prototype's): a "monster" (hostile and serving nobody, or rare / boss, or with drops) always has
  Abilities, Drops and the measured fact line, "no data yet" when empty; anyone else shows them only with data. Quests,
  Sells, Teaches are hidden when empty. Where it stands always shows. Dialogue only with text.
- Drops: one block, a sub-head a way (When killed, Skinning, Pickpocket; Mining, Herb gathering, Gathered with a spell
  are ours: the prototype had no such lines), one line per item and way, the first 15 lines across the groups, the cut
  group's sub-head "15 of 101", then "show all N drops" / "show fewer" (a choice of the page, `Wiki.pick("drops",
  "all")`, kept over refreshes).
- The merge (`Wiki.mergeLines`, `Wiki.rankLess`, the prototype's export `rank_drop`): a line counted in Forever (n)
  wins, then the label "open", then the highest chance. Its chance and mark are the line's. Chances round as the
  prototype (`Wiki.pct`: 10 and up whole, 1 to 10 one decimal, below 1 two decimals, below 0.005 two digits).
- Quests: grouped Starts / Ends / Part of the objective, columns Quest, Level, Side. Sells: one line per good (the
  better mark wins), "Needs" column only when a good needs a standing.
- The measured numbers come from WikiData only (`WikiCreature.extra(facts)` reshapes WD.creatureFacts' fields; the page
  reads no part of its own: review of M1-053).

Item, two layouts:
- Gear (weapon, armour): How to get it (grouped: Made by <profession> with its materials, Drops 12 a page, Sold by,
  Quests), Used in (by profession), the set (its pieces; bonuses "no data yet"), What opening it gives, Other <slot>
  pieces, level lo to lv (the prototype's rule: required level in [lv-3, lv], item level at most its own + 10, the 12
  of the highest item level, the page's own piece marked; scanned in slices of 1,500 records).
- Anything else: Where it drops (one list: kills, skinning, pockets, gathering, containers and chests; the way a faint
  word after the source; columns Source, Level, Zone, Chance), Sold by (Vendor and title, Zone, Price), Made and used
  (grouped: Made by, Used in <profession>), Quests (one line per quest, every way joined), What opening it gives.
  Each hidden when empty, as the prototype.
- What opening it gives: a container's own list (the Compendium part's packed `dropsBy.i` string, read directly as
  WikiData reads a creature's) or a lockbox's world-drop band (`pool`: "World drops for levels 16 to 20 · 273 items",
  "show the list" opens the band's items). WikiData has no such field: composed in WikiItem.lua (`WI.contents`,
  `WI.bandRows`). Without the part a lockbox says "no data yet".
- Info box: the game's tooltip card (Retrieving... tried `WikiPage.TIP_TRIES` = 8 times, then "The game did not send
  this item's tooltip."), Item (Kind, Slot, Quality, Item level, Binds, Durability on gear, Stacks to, Set), Who can
  use it, Worth (Disenchants into: gear of uncommon and up only).
- Durability: the prototype drew it in its own tooltip card ("Durability 80 / 80" with the count); our card is the
  game's tooltip, so WikiData's counted durability is a row of the Item group (gear only), "80 / 80 C 12".

Still different, on purpose or for now:
- The mark is a column of its own after the number (the prototype wrote "35% F" and "~ 0.75%" in one cell).
- In a grouped table the column head sits under the first group's sub-head (the prototype put the head first).
- A creature's figure is a band above the map; it is hidden while any of it is scrolled out of the body (a model frame
  is not clipped by the scroll frame) and cleared when another page is shown.
- Gear: no recipe line ("Pattern: ... teaches the recipe"), no "Comes from" column in Other pieces, no "all chest
  pieces" link, the Made by sub-head has no skill rank; set bonuses "no data yet".
- Lockbox: the pool line has no "N seen in Forever" and its list no "Seen in Forever" column; no zone filter.
- Droppers the Quests part lacks (named from the Compendium part) have no level or zone ("no data yet").
- Kobold DB's sides differ from the prototype's snapshot for some creatures (Stonetusk Boar). A data question.
- Sibling lists can hold pieces the prototype's index left out (Robe of Unseen Whispers in the Robe's list).
- The page still reads a few Kobold DB tables WikiData does not carry (item records, the set, a container's list, the
  band, the sibling scan, a vendor's title and a holder's zone): candidates for WikiData later.

## Memory and time (LuaJIT, off-game)

A creature page of 187 drops: about 40 ms and 0.2 MB made (WikiData reads per id; no drop index is built). The two
section lists (every creature, every item) read in slices and sorted in slices (`Wiki.sliceSort`, a bottom-up merge
sort of about 4,000 moves a step; it was one `table.sort` in one frame): about 4 MB and 3.5 MB (7 to 8 MB together,
`wikipages_test` section 7). They are let go `LIST_KEEP` = 30 s after the player leaves the list (a `Wiki.listen`
listener; coming back reads them again); the test measures 7.8 MB kept while shown and back to below the start after
leaving. (A LuaJIT note for such tests: compiled traces hold tables they saw; `jit.flush()` before measuring.)
