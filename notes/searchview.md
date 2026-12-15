# The Search view (wave C, SEARCH; 2026-11-21; off-game tests only, NOT seen in game)

**M1-055 (2026-12-13):** `/candle find status` was removed ("status" is now searched for like any text); `SV.indexCounts()` and `SV.stats` stay for the tests.

`KoboldsCandle/SearchView.lua`, the last file of the `.toc` (40 files: **the game must be restarted**). The owner,
2026-11-20: "Searching over items and people is very very good and would be quite useful." Plan:
`notes/wave-c-d-plan.md` 2 (default 3), 3 (row SEARCH), 3.1 (contracts). What the old window's search did and lost:
`notes/review-2026-11-19.md` section 3 and R16.

## What it shows

Typing in the window's top bar (`state.find` not empty) shows this view; clearing it goes back (the shell decides
both). The text is searched on the frame after it changed (`SV.DELAY` = 0 since P2-044, 2026-11-22, through
`NS.after`; it was 0.15 s on top of the box's own wait). The wait for the next key is the top bar's box's:
`Panel.FIND_WAIT`, 0.3 s (`notes/window.md`, "Typing").

- A status line: `Search "scarlet" · 86 matches · 17 ms`.
- Four groups in this order: **Quests, People, Items, Zones**. Each a gold head with its count, at most 8 rows
  (`SV.CAP`), then "Show all N" which unfolds the group in place ("Show fewer" folds it). Groups with nothing are
  left out. The list scrolls with the wheel; a thin thumb at the right shows where.
- **A quest**: its mark (`View.mark`: take, turn in, in progress, lock, done ...) and its name in its level colour,
  tagged when it shares its name (`Model.taggedName`); at the right "level 12 · Westfall". Click: the quest box
  beside the view (`NS.Window.openQuest(id)`).
- **A person**: "+ Thrall <Warchief> gives 13, takes 16" (gives / takes / part of), at the right their zone and
  hub ("Tirisfal Glades · Brill", "(place on the map not known)" for a map without a known spot). Click: the Zone
  view on their zone centred on them (`NS.Window.openZone(zoneKey, { x, y, map })`) AND their quests unfold under the
  row; right click folds them open or shut without moving the map. A person with no place opens the home zone of
  their first quest; one with neither only unfolds. The quests under them say "gives · level 54 · Blackrock Depths"
  and each is a click away.
- **An item**: "+ Scarlet Armband needed for 1 quest" ("reward of N", "starts <quest>", "not used by any quest
  recorded"), in its quality colour when the data has one (it has none today: white). Click unfolds: the quests
  that start with it, need it, reward it (each a click away), then where it is got in the quest box's words
  ("Drops from Scarlet Convert (level 3), ~80% · Tirisfal Glades"), 5 at most and "+ N more sources". Hovering
  shows the game's own item tooltip (`QuestSheet.itemTip`, else `GameTooltip:SetOwner` + `SetItemByID`, probed),
  else Candle's own lines.
- **A zone**: "Gnomeregan raid" (zone, dungeon, raid, category, "unconfirmed dungeon" / "unconfirmed raid"), at
  the right "levels 33 to 42 · 3 / 12 done" (done / total from `NS.Counts.zone` once counted, else "8 quests").
  Click: `NS.Window.openZone(zoneKey)`: the quick way to a dungeon.
- Nothing found: "Nothing found for "x"." with a hint to type fewer letters, what the search looks at, that a
  quest's number works. One or two letters: "Type 3 letters or more ..." and no search. Quests of the other
  faction are left out and counted on a last line.
- While the index builds: "Building the index ... 40%", redrawn every slice; the search runs by itself when it is
  ready.

## How it matches

- Folded text: `NS.Names.fold` when LANG's `Names.lua` is there, else lower case, the Latin-1 accents taken off
  (é -> e, ß -> ss, æ -> ae), curly apostrophes as `'`, spaces collapsed (`SV.fold`, `SV.ownFold`).
- Order in each group: exact name, the name starts with it, a word starts with it, inside a word, every word but
  apart ("monastery scarlet"); then people / items with quests before those without; then by name, level, id.
- **Quests** are matched by this file's own walk over every quest's folded name, the client's (`Names.quest`) and
  the data's: `Model.findQuests` (which `Now.search` uses) keeps only the exact names when one is exact, so
  "The Scarlet Crusade" would hide the other quests that contain it. A number typed finds that quest.
- **People and items** come from `Now.search(text, env, { max = 300, myFaction = true })` (the data's English names,
  `DB.find`: a substring match), ranked here on the client's name (`Names.npc` / `Names.item`) and the data's.
  Their quests are Now's reverse index (starts, ends, objective, needed). **Rewards** are not in Now's index: this
  file indexes `q.reward.items` and `q.reward.choices` itself.
- **Zones**: every zone and category by `Names.zone`, else `Model.zoneName` (the client's map name when `env.mapInfo`
  has it), and the data's name.

## The index

Built on first use (the view's `onShow`, or the first search), a slice a frame: `Now.index(side, nil, 400)` until
whole, then this file's own names and rewards, 400 quests a slice (`SV.BUDGET`), through `NS.after(0, ...)`.
About 28 slices for 5,543 quests; in the tests' LuaJIT the whole index takes about 0.15 s and a search about 17 ms
(the game's Lua is slower: `/candle find status` says the time taken in game). A client without a timer builds it
in one go (`SV.stats.oneGo`). Searches are cached per text (16 at most).

## Commands

- `/candle find <text>`: the grouped results in chat (8 a group, "... and N more"). Works with or without the
  window's views; when the index is not built yet it says so and prints when ready.
- `/candle find status`: whether the view is registered with the window, the index (built / building with its
  percentage / not built, quest and reward-item counts, slices, one go), the last search and its time, where names
  come from (`NS.Names` or the data).

## Contracts used (SHELL's and LANG's; stood in by the tests, absent in this tree)

- Registration (corrected by the planning session the same day: `NS.Window.view` is a TABLE today): the spec
  `{ key = "search", title = "Search", order = 90, search = true, build, layout, paint, onShow, onHide }` goes to
  `NS.Window.registerView(spec)`, else to `NS.Window.view(spec)` when `view` is a function or a table with a
  `__call`; at load, and once more from `NS.onStart` if it did not succeed. Neither there = no shell: nothing
  registered, `/candle find` answers in chat. With the shell, `/candle find <text>` puts the text in the top bar
  (`state:setFind`), chooses the view (`state:setView("search")`) and opens the window (`Win.toggle(true)`).
- LANG's `NS.Names` (every call returns name, src): `Names.questTagged` in place of `Model.taggedName`;
  `Names.npc / item / zone` for what is shown; the index takes `Names.folded(kind, id, side)` once per id (items
  with `{ noLoad = true }`); ranks are `Names.matchFolded` (1 exact .. 4 inside), shifted to this file's 0 .. 3 with
  4 = words apart; this file's own fold ranks the same way (the test checks the order does not move when Names
  appears). `Names.onChange(fn(kind, id))` is registered once: a quest's index entry is folded again, the cached
  searches dropped, and the view searched and drawn again once a frame at most, keeping its scroll.
- `paint(frame, scopes, env)` reads `NS.Window.state.find`.
- `NS.Window.openQuest(id)`, else `NS.Window.open(id)`; `NS.Window.openZone(zoneKey [, at])`, else
  `NS.Window.setZone(zoneKey)` (no centring). **`at = { x, y, map }` in the data's 0..100 units** (assumed; SHELL
  may want 0..1: one line to change in `SV.lines`).
- The view's frame is a plain child of the body the shell gives `build`; no frame on `UIParent`, no strata.

## After the review (2026-11-21, `notes/review-wave-c.md` V1, V4 to V7, V9, V10, V13, V17; off-game tests only)

- **No item load asked** (V1): every item name is read with `{ noLoad = true }` (`namesCall`, the index's
  `Names.folded`). A name that arrives later (`Names.onChange`) refolds THAT entry: a quest's index entry, then its
  rank in each kept result (the one shown and the cached ones, at most 16); the same rank: nothing; another rank:
  that group sorted again; it now matches or no longer does: that one cached result dropped, the shown one searched
  again at most once every `SV.RERUN_GAP` (1 s). A person or an item (from the data's English names: membership
  never changes): its name and rank updated in place, never a search. The view is drawn again only when the id is
  among the lines drawn or a group's order moved, once a frame. The cache drops its oldest entry, never all of it.
- **A search is a job** (V5): `SV.start(text, env)`, `job:step()` a frame through `NS.after(0)`; stages quests
  (`SV.QUERY_BUDGET` = 1,500 names a step), one `DB.find`, people, items, zones + the sorts. The lines shown stay
  until it is whole ("searching ..." in the status). `Now.search` is no longer called (its quest walk,
  `Model.findQuests`, was thrown away and made a second `DB.find`): the person / item -> quests index is this file's,
  built in the same walk as the names and rewards, with Now.index's rules. Every row carries its folded name `sk`,
  made once; the comparator folds nothing. Zone names are folded once per side.
- **Lines are lazy** (V10): a line is a small table with its ids; its words (`SV.questRow`, `SV.placeOf`, ...) are
  filled on the first read of a field (metatable), so "Show all 1118" asks for the 20 or so lines drawn.
- **The character changed** (V4): a paint with a new `NS.envVersion()` makes the lines again from the same result
  (marks and states of now); a different side searches again.
- **A person** (V6): a click folds their quests open or shut and the search stays; the gold "map" at the row's right
  (`Skin.link`) opens their zone centred on them (`Win.openZone(zoneKey, { x, y, map })`), which ends the search.
- **The other faction** (V7, V9): `SV.OTHER_SIDE = false`: left out of the quests, of a quest number typed, and of the
  quests under a person or an item; "N quests of the other faction left out" counts the quests matched by name or
  number, once each ("the": 689, was 1,506; "scarlet": 2, was 6).
- A short number (fewer than 3 letters) finds only that quest. A quest's tooltip without a "from" line keeps its
  last line (V13). An index slice that fails ends the build with `onReady(false, err)`: the view says "The search
  index could not be built" and the next text tries again (V17).
- Cost on LuaJIT with the JIT off (`-joff`), the real data: "the" 8 steps, the worst 7 ms (it was one block of
  51 ms); "ore" worst 6 ms; "scarlet" worst 8 ms. The worst step is `DB.find` itself (KoboldDB's one scan of every
  English name; slicing it needs a `find(text, start, budget)` there).

## Not done, known

- **Known limit (non-English clients):** creatures and items are matched on the data's English names only (since
  M1-038 from the search's own list, no longer `DB.find`). A German or French player typing the name their client
  shows finds a creature or an item only when the English name holds the same letters; the client's name only ranks
  them. Quests and zones match both the client's name and the English one. No change planned yet.
- The person / item -> quests rules are copied from `Now.index` (Now.lua is another file's): a change there must be
  followed here (`addRoles`). A `Now.search` option to skip quests would let the view use Now's index again.
- No keyboard navigation of the results.

## M1-038: every creature, item, quest and zone (2026-12-13; off-game tests only, NOT seen in game)

Ticket `docs/work/kobolds-compendium/tickets/M1-038-P.md`; the design is the research
`docs/work/kobolds-compendium/research/search-speed.md` (M1-005). Only `SearchView.lua` changed (no new file, the
`.toc` is the same).

### What is searched

| Group (title) | Kind | From | Today (2026-12-13 data) |
|---|---|---|---|
| Quests | 1 | the quests' walk (as since wave C: the client's name and the data's) | 5,611 |
| Creatures and people | 2 | every NPC of the Quests part (`KoboldDB.raw.quests.npcs`), English names | 7,216 |
| Items | 3 | every item of the Items part (`KoboldDB.raw.items.item`); without that part, the Quests part's quest items | 25,163 |
| Zones | 4 | the core's zones (client name and data name) | 136 |

38,126 names. The research's 41,491 also counted recipes (2,494), objects (1,163) and factions (130): no group asks
for them yet. A part that is not loaded (`KoboldDB.part(name)` nil) is not read: that kind is not searched. The
World part holds no creature names today (only drops); the ~3,000 creatures no quest names come with M1-041's part.
What is left out (the owner's M1-021-D4) is in "Left out" below: today the junk rule only; closed-raid creatures
and loot wait on M1-041.
Quests the data marks not in the game yet are still found, greyed and labelled (P3-051-D2); `SV.HIDE_NOT_IN_GAME =
true` leaves them out by name and counts them ("N quests not in the game yet left out"): the owner's question
M1-038-D1.

### The index

Two parts, built one after the other by `SV.build`, a slice a frame (the "Building the index ... 40%" line counts
both):

- the quests' walk, unchanged (SV.BUDGET = 400 quests a slice). It decodes every quest record (the data addon keeps
  them; most of the 30 MB the test measures after it is those records, shared with every view).
- the **world list**, side-free: flat arrays `nm` (folded name), `nm2` (a zone's second folded name), `kd` (kind),
  `id`, `rk` (small sort key: a creature's level, 10 - an item's quality, a zone's kind order). Read **name first**
  from the packed records (`SV.scalar`: name, then the few fields the sort key needs; no record decoded, no
  description kept). A plain English name is only lower-cased (`SV.foldName`, equal to `Names.fold` for every name of
  the data: the test checks all 32,379); others go through `SV.fold`. SV.WORLD_BUDGET = 1,000 records a slice (1,500 until the junk rule) and at
  most SV.STEP_MS = 4 ms of the game's clock.
- Off-game, LuaJIT interpreter (`jit.off`): the world list 52 ms in 25 slices (about 2 ms each), 3.6 MB. In the game
  (PUC Lua, assumed 3 to 5 times slower, never measured): 0.15 to 0.26 s spread over the slices; memory perhaps 4.5
  to 5.5 MB (number arrays take twice the room in PUC Lua; strings the same).

### The ready-made list (wanted from M1-042)

`SV.adopt(list)` takes a list whole in place of the world list; at first use the search asks
`KoboldDB.part("Search").list()` (a part named `Search` with a reader that has `list()`), else `SV.readyMade`. The
shape:

```lua
{ n = 41491,                      -- how many things
  name = { "flesh eater", ... },  -- folded names (Names.fold of the English name: lower case, accents off,
                                  --   curly apostrophes as ', spaces made one)
  kind = { 2, ... },              -- 1 quest, 2 creature or person, 3 item, 4 zone (more kinds: new numbers, new groups)
  id   = { 3, ... },              -- the game's id; a zone's key ("m1429") for kind 4
  sort = { 25, ... } }            -- a small number, lower first among equal matches: a creature's level, 10 - an
                                  --   item's quality, a zone's kind order (zone 0, dungeon 1, raid 2, battleground 3,
                                  --   category 4), a quest's level
```

Every array exactly `n` long (checked: first and last), and every entry checked once on adopt (review 2026-12-13):
a name that is not text, a kind or sort that is not a number, or no id refuses the list (the world list is then built
here); a kind with no group yet (5 and up) is taken but left out of the results. A ready-made list may hold the quests too (kind 1): the
quests' walk then still runs (it gives who gives and takes what) but its names are not scanned again; a quest's
client-language name is then not searched. Leave out what is not in the game (M1-021-D4). A kind whose part is not
loaded is not listed. Off-game the research measured such a file at 3 ms to load and 1.05 MB (plus 2.5 MB when split
into names); `searchwide_mock.lua` section 4 runs the search on a stand-in list of this shape.

### One keystroke

- A search is a job (`SV.start`, `job:step()` a frame): **scan** (every word of the text tested with a plain `find`
  in every name: SV.SCAN = 8,000 names a step) into one of two reused buffers, then **select** (the matches ranked,
  the other faction's quests counted out, each group's count, its best SV.MAX = 200 kept by a bounded heap: the full
  list is never sorted; SV.SELECT = 1,500 a step), then the first SV.CAP = 8 rows of each group are made (the rest
  only for "Show all" or chat: `SV.rows`). Every step also stops at SV.STEP_MS = 4 ms of the game's clock.
- **Narrowing**: when the text only grew since the last whole scan (same side, no name refolded since), only that
  scan's matches are tested: every letter after the first search is one short step. A shorter text (backspace) is a
  whole scan again (or the cache of 16 results). The test checks narrowed = whole for every letter of "scarlet mo".
- **Decision on short texts: 3 letters, as before, and the scan in slices.** A whole pass over 38,126 names and
  its ranking in one go takes 6.8 to 7.2 ms here, so 20 to 36 ms in the game: more than a frame. Sliced, the worst
  step of any keystroke measured is about 2.1 ms here (x5 = 10.5 ms, inside the 16.7 ms frame); a later letter
  0.0 to 0.8 ms (2.1 ms for "the d", which ranks the ~4,000 names "the" left). A first word shows its results after
  about 6 to 8 frames (about 0.1 s at 60 frames a second); the lines shown before stay until then (no flicker), the
  status says "searching ...". Results are not shown part by part: a partial group would reorder under the pointer.
- **Garbage a keystroke** (the collector stopped, LuaJIT): a narrowed letter 17 to 26 KB, a whole scan 29 KB,
  "the" 63 KB (the naive way of the research: 512 KB). What is left is the result itself: its tables, the best 200
  of each group as numbers, and the 8 rows a group shows (a person's or an item's quest lists). The scan's buffers
  and the heaps are reused, never made again.
- Ranking: exact, the name starts with it, a word starts with it, inside a word, every word apart (`SV.score` /
  `Names.matchFolded`, called without a pcall per name in the select); then people and items a quest of this side
  names first (`o.wn` / `o.wi`, made in the quests' walk), then the sort key, then the name, then the id.

### A click

`NS.Wiki.open(kind, id)` (kinds `SV.WIKI_KIND`: **quest, creature, item, place**, the Compendium's own names,
`notes/wiki.md`; a zone opens as `place` with its map number, `SV.placeId("m1429")` = 1429, the zone's own `map`
when the data gives one; a dungeon `d...` or category `s...` key has no map and goes as its key) when
`NS.Wiki.open` exists **and** `NS.Wiki.registered(kind)` says that kind of page is built (else the window would show
"This page is not built yet." in place of what the click did). A right click on a person or an item always folds
it in place. A failing `Wiki.open` is caught (`NS.caught`) and the click does what it did before. Without the Wiki:
as before (quest beside the view, person and item unfold, zone opens the Zone view). The hover says which.

**A quest result (and a quest under a person or an item) never opens a page** (regression fix 2026-12-13): it opens
the quest box beside the Search view, which stays, as since wave C. Once `WikiQuest.lua` registered the `quest` kind,
the click had left the Search view for the Compendium's quest page (`wavec_mock` section 4 caught it). Only kinds with
no view of Candle's own (people, items) open their page. `SV.WIKI_KIND.quests` stays for the record only.

A zone result (follow-up of the section pages, 2026-12-13; `SV.zonePage(key)`): a dungeon or raid opens its
`dungeon` page (the key `NS.WikiDungeon.keyOf` knows), a battleground its `battleground` page (the key
`NS.WikiPvpData.find` knows; Darkspear Islands, a zone of kind "zone", with the Compendium part's table), any other
zone its `place` page; each only when registered, falling back in that order, then to the Zone view. Factions (the
ready-made list's kind 5), classes, races and professions have no search group (no result to click): not wired.

**The host** (fix round of the wiring review, 2026-12-13): the page above opens only in the Compendium's search.
`NS.Compendium.search(text)` calls `SV.fromCompendium(text)` before `Window.openOn`; `SV.host()` is "compendium" while
the bar still holds that text (trimmed), else "candle" (and the hand-off is forgotten, so typing it back by hand stays
Candle's). In Candle's own Search a zone result opens Candle's Zone view, as before the section pages
(`SV.zoneTarget(key)`: the page in the Compendium's search, nil in Candle's; the hover says which). People and items
open their page in both (M1-038); quests never do.

### Focus

SearchView has no edit box and never calls `SetFocus`, `ClearFocus` or `EnableKeyboard` (the test reads the file);
`searchwide_mock.lua` section 6 types, searches, repaints, unfolds "Show all" and opens results with a focused box
and checks it keeps the keyboard.

### Tests

- `tests/lua/searchwide_mock.lua` (new): the whole addon with the Items and World parts loaded (retries a data file
  that fails to load, 3 times; no exact count pinned): the index in slices, its time and memory; every kind found;
  the top N equal to a full sort's first N ("ore", "the", "kobold"; quests, people, items); ranking and ties on a
  stand-in ready-made list; narrowing equal to a whole scan; step time against the frame (5 times slower); garbage;
  the focus rule; `Wiki.open` (built kind, unbuilt kind, error, absent); a part not installed.
- `tests/lua/search_mock.lua`: updated for the group title "Creatures and people", `res.listed`, `SV.rows`, SV.SCAN.
- Picture: `python tools/picture.py search-wide` ("scarlet" with the Items part: armour and weapons no quest uses).
  The stand-in answers every item quality in white; the game colours them.

### Left out (review 2026-12-13, MUST-FIX; M1-021-D4)

- **The seam:** at index-build time every name is passed to `NS.WikiData.hidden(kind, id)` when that function exists
  (guarded, pcall), kinds `SV.HIDE_KIND` = quest, creature, item, place (a place by `SV.placeId`). A name it answers
  true for is not in the index (quests: their name only; a quest's number typed still finds it, and the quests under
  a person still list it). M1-041 ships the part and its reader with the workshop's lists (closed content and junk);
  nothing else is needed here. A ready-made list (M1-042) is filtered the same way when adopted.
- **Until then, ONE temporary check:** `SV.junkName(name)`, the workshop's junk rule (`kobold-db/build/
  compendium_rules.py` `is_junk`, the one `export_db.py` ships as `junk`) ported line by line. Compared with the
  Python on all 49,796 names of the shipped parts (items, creatures, quests, objects...): 0 differences. Today it
  leaves out 1,763 names (1,716 items, 47 creatures, 0 quests): "TEST Ragnaros Hammer", "Monster - Mace, Thrall's
  Hammer", "Deprecated Elwynn Trout", "PvP Tower Credit Marker". Kept: "Test of Faith", "Old Murk-Eye", "Tari'qa",
  "High Test Eternium Fishing Line", "Unstable Trigger". Remove it (and its one call in `isLeftOut`) once hidden()
  answers. It costs about 1.2 us a name (a quick look for two capitals in a row or a few words first): the world
  list took 52 ms off-game before, about 95 ms now; SV.WORLD_BUDGET lowered to 1,000 records a slice (about 2 to 4 ms).
- **Still found until M1-041 lands: the closed raids' creatures and loot** (Ragnaros 11502, Hakkar 14834,
  Kel'Thuzad 15990, Sulfuras). No closed-content id is written in the addon (the owner's lists are the workshop's).
- `/candle find status` says how many names were left out each way and whether hidden() is there.
- **2026-12-13, M1-053: the part is read.** `NS.WikiData.hidden` now always exists: a guarded pass-through to
  `KoboldDB.hidden` (the Compendium part's reader), false when the part is not installed. With the part
  (`SV.compendiumThere()`, read once per build as `o.cp` / `w.cp`), its junk list replaces `SV.junkName` for creatures
  and items; quests keep the rule (the part lists no junk quest; the workshop tests quests by the same rule on the
  fly). Without the part, the rule above, unchanged. Off-game (`searchwide_mock` section 9, the real part loaded late):
  3,374 names left out by the part's list, 0 by the rule; Ragnaros 11502, Hakkar 14834, Kel'Thuzad 15990 and Lord
  Kazzak 12397 not found; Onyxia 10184 and Confront Yeh'kinya 8181 found. No name the rule calls junk is missed by the
  part's list (checked over every item and creature name). The part appearing (or going) later rebuilds the whole
  index, as hidden() changing did.

### Built again when the data changes (review SHOULD-FIX 3)

`SV.fresh()`, at every search and when the view shows: KoboldDB has no "part loaded" callback, so the index keeps the
count of `KoboldDB.parts` it was built with; a part that registered since (a load-on-demand part, M1-041's) drops the
world list, and hidden() appearing, changing or going drops the whole index. The search then answers "Building the
index ..." and builds it again a slice a frame, as on first use. Never while a build runs.

### Quests "Show all" (review SHOULD-FIX 1)

Quests lists every match again, as before M1-038 ("Show all 1126" for "the"): `SV.MAX_QUESTS` has no cap; the other
groups keep their best SV.MAX = 200 and say "The first 200 of N are listed: type more letters". The quests' order
is a step of its own (`order`, SV.ORDER = 150 quests a step and SV.STEP_MS): a heap sort a step at a time, so "the"
takes about 8 more short steps (0.2 to 0.3 ms each here) and no step grows. The list draws a screenful at a time from
a pool of rows (the view's own; a line's words are made only when drawn), as in wave C: WikiList was not needed.

### Garbage a keystroke (review SHOULD-FIX 4)

The quests a job has counted (the other faction's, by name or number) were a new table each search, 700 entries for
"the": now ONE table reused by every job, marked with the job's number. Before -> after (LuaJIT, collector stopped):
"sca" 29.2 -> 28.8 KB, "scarl" 25.4 -> 25.4, "kobold" 16.7 -> 16.6, "the" 63.8 -> 50.1 KB (and "the" now also lists
all 1,126 quests). What is left is the result itself (the best 200 of each group as numbers, the 8 rows a group
shows), which the cache keeps; row strings were already made only for the rows drawn.

### Not done, known

- The quests' walk is unchanged: 400 quests a slice took 13 to 29 ms here (decoding the records), so perhaps 40 to
  140 ms a slice in the game while the index is first built. Lowering SV.BUDGET or a time cap there is a separate
  change (it is wave C's code, seen working in game).
- Item rows say "not used by any quest recorded" for most items; their Compendium page (M1-039) will say more.
- Creatures and items are found by their English names only (no client-language name for 32,000 ids is read: that
  would be a game call or a saved name per id).

## M1-050: the Compendium's search (groups and filter keys)

Only the Compendium's search changes. That is a text its box handed on (`SV.fromCompendium`, `SV.host() ==
"compendium"`), and `SV.run` passes `{ wide = true }` for it. Candle's own Search view is as it was: four groups and no
key parsed. `search_mock` checks that.

- **Groups.** The groups follow the prototype's order and titles (`SV.HEADS_WIDE`): NPCs and monsters, Items and gear,
  Quests, Places, Dungeons and raids, Battlegrounds, Factions, Classes, Races, Professions.
  - A zone goes by its sort key: dungeon and raid → `dungeons` (9), battleground → `bgs` (10), place → `zones`.
    Quest categories are left out, since they have no page.
  - Factions are the ready-made list's kind 5. Without the list they come from the Compendium part's `factionIds`,
    shown ones only, hidden ones left out.
  - Classes (6), races (7) and professions (8) come from the section data (`WikiClassData`, `WikiProfData`).
    `SV.addExtras` adds them once to the world list, copying the list's own arrays first.
  - A faction, class, race or profession line is a `page` line, and a click opens its page. `SV.HIDE_KIND[5] =
    "faction"`.
- **Filter keys.** These are `SearchKeys.lua` (logic only). The grammar is the prototype's `search.js` parse(),
  followed exactly:
  - Keys and aliases: kind (k, is); zone (z, in); level (lvl, l); armor (armour, ar); dps; sell (price); quality (q,
    rarity); slot (s); type (t, sub); class (c, for); from (source, src); role (r, does); side (friendly, faction);
    rank (elite); measured (m, counted); drops (sells, d, dropsell).
  - Forms: `key:value`; `a,b` means or; `-key:` means not; quotes keep words together; several keys mean and.
  - Numbers: `57`, `50-60`, `>=55`, `<=`. Money takes `1g`, `50s` or `25c`, and a bare number is gold. Two units in
    one number (`1g50s`) are not a number, as in the prototype.
  - A quoted phrase on its own is a name token. Values are canonicalised: exact, then prefix, then inside.
  - Kind values are the prototype's (a recipe is a Recipe, not an Item), plus Class, Race and Profession.
- **Where the filters run.** They are tested in the select stage of the sliced job, cheap ones first (kind first).
  - Each entry's facts are read field by field from the packed records into reused buffers (`SK.readFields`). Most
    are not decoded; `measured` asks the part's `combat` / `casts` (decoded and kept by the part).
  - With a filter, the clock is checked every `SV.CHECK_FILTER` = 32 candidates.
  - A text of keys only searches every name. The cache key carries the filters' meaning.
- **Chips.** A line of chips is drawn first: the key in gold and its words, the prototype's chip text ("Kind is not
  Item or Recipe", "Level 20 to 29"). If nothing matches every key, a note says so.

**Measured** (searchwide_mock, LuaJIT interpreter, the real parts):

- No step of any filtered search took over 5.3 ms. The cap is 8.
- `level:1-80` (every name a candidate, 23,983 found) took 64 steps.
- Twenty filtered searches left 19 KB, so memory stays flat.
- A filtered search makes about 1.3 to 2.1 MB of garbage. That is the number substrings `tonumber(sub())` reads plus
  `DB.quest` records; it is collected, not kept.

**Not like the prototype:**

- The chips are one read-only line, not removable chips inside the box.
- There is no value panel with counts, "only these", By kind / One list, Sort, examples or "How search works". Those
  need popups and an edit box of ours with chips, and the Compendium has no popup yet.
- Objects are not searched: the list has none.
- Recipes stay inside Items and gear and are not a group of their own (`kind:recipe` filters them).
- The results show in Candle's window. Retiring that window is a later ticket.
- Duke Hydraxis 13278 is still in the part's list (`DataSearch.lua`) and not in `DataHidden.lua`, so he is still
  found. The database is the place to fix it.

### Fix round after the review (2026-12-13)

- **Class** matched nothing. A quest's classes come from `DB.quest` as a set (`{ [9] = true }`), read with `ipairs`;
  the item's class list (`[8]`, field `classes`) sat after `races` and `readFields` stopped at the first list. Now
  `readFields` skips a nested value and notes where it starts (`nest`), `SK.listAt` reads the list, quests are read
  with `pairs` (a list or a bit mask too). A list naming all nine classes is no limit, as the prototype's export
  leaves such a list out. `kind:quest class:warlock` 117, `kind:item from:vendor class:mage` 43: the prototype's.
- **Every key** has a case in `searchwide_mock` that must find more than zero and two pinned ids (26 cases, a check
  that every key of `SK.KEYS` has one), plus four ids that must not pass. No check there passes on an empty result.
- **Which bar keeps the filters.** The Compendium's results show in Candle's window, in its Search view, and the
  text is typed into that window's top bar. So the bar is Candle's own; the search is the Compendium's while the bar
  holds the text the Compendium handed on (`SV.host`). Decided: an edit that still holds a filter key (`SK.hasKey`:
  `key:` or a quote) stays the Compendium's search, its new text becomes the handed-on text, and the filters keep
  working, as refining in the prototype's box. Plain words with no key are Candle's own search, exactly as before
  M1-050 (four groups, no key parsed, the other side's quests left out). `typing_mock` checks both.
- **Sides.** The Compendium's search lists both sides' quests, as the prototype does (`side:` picks one); Candle's own
  search still leaves the other side's out and counts them (V9). `kind:quest level:57` is 89 and `"the scarlet"`
  10 on either side, the prototype's numbers. Left from data drift since the prototype's snapshot: Ground to Keep
  92867 is now Horde (the prototype: Alliance), and 7907, 7927, 7928, 7929 and 8181 are listed now and not in the
  prototype's list (so side:both is 1,512 against 1,507).
- **Measured.** "Has health" is a recorded fight with a health value (the prototype's measured bit 1), not any fight:
  56 creatures have fights with no health (Garrick Padfoot 103). `m:health` is 1,060 against the prototype's 978:
  87 creatures the prototype's index does not hold at all (575, 3680, 10161, 14881, 16068, 246748, ...) and 5 it
  counts that have no fight in today's data (258905, 258966, 259867, 260243, 263886). Data, not a rule.
- **A place's levels** are the prototype's zone levels (export_db.py): the 15th to 85th percentile of the minimum
  levels of its hostile creatures, five at least, none for a city, no quest fallback; read from WikiPlaceData's level
  index (`SK.prepare` builds it in slices before the first entry is tested). Candle had read the quests' levels
  (`Model.levelRange`), which gave Dire Maul and Onyxia's Lair a range. The index now also counts a creature standing
  inside an instance with no point (the `unmapped` field, `{16554:[[-1,-1]]}`), as the export does: without it
  Blackmaw Hold had no levels. `kind:dungeon level>=55` is 5, the prototype's.
- **Names.** A creature only the Compendium part names shows that name (`WikiData.creatureName`): Brood of Nozdormu
  15185, not "npc 15185". A creature no data names is not listed.
- **From** is read off the packed strings (the World part's drop lines, the Crafts part's sellers, the part's
  `recipesOf`), nothing decoded. `from:vendor kind:recipe` (888, the prototype's): longest step 11.3 ms (review) /
  8.0 ms (here, before) to 5.0 ms; 230-254 ms in all to 113-127 ms; 26.5 MB of garbage to 1.0 MB.

### Second fix round (2026-12-13, after the second review)

- **The time cap is tested by its rule, not the wall clock.** Every slice and step reads the time through `SV.clock`
  (`SV.realClock` is the game's `debugprofilestop`, else `os.clock`); `searchwide_mock` puts a stand-in clock there
  that moves 0.05 ms per candidate record read (`SearchKeys.test`). A step must stop once 4 ms (`SV.STEP_MS`) is
  spent: at most `SV.CHECK_FILTER` (32) candidates read past it. Six filtered searches: 96 a step at most, 16 past.
  A self-check (the clock never looked at) sees far more than 32 past, so the check can fail. A name scan stops on the stand-in
  clock every `SV.CHECK` names. The four wall-clock checks there (8 ms twice, the world slice's average, the
  keystroke's worst step x5) are printed lines now, never a failure: Windows pauses the program 10 to 25 ms at random.
  wikihome, search and typing had no wall-clock check (their times are printed only).
- **The switch back to plain words is typed** in `typing_mock`: the box keeps the keyboard while the keys are
  backspaced out to "kind", frames past the wait after each; no ClearFocus, no Hide on the box or a frame around it.
  A ClearFocus (and a Hide) added at the switch in a scratch copy fails it.
- **The other side's quests are marked** in the Compendium's results: "Alliance" or "Horde" first on the row's right
  ("Alliance · level 10 · Elwynn Forest"), the prototype's word, its plain colour; part of the same text, so nothing
  is placed by a width. The player's own side and Candle's own search: unchanged.
- **The help line names only the aliases registered.** `Chat.wikiHelp` reads our `SLASH_KOBOLDSCOMPENDIUM1/2`;
  `registerAliases` refreshes `/candle`'s help ("/compendium does the same" when /kc is taken; neither when both are).
- **Judgement calls.** `slashTaken` looks at the name (`SLASH_`) before lowering the value: no string made for the
  other globals (fixed). A taken `/kc` says nothing in chat: the help no longer offers it (fixed by the line above).
  Decided, not changed: `SV.host` forgets the Compendium once plain words with no key run; a key typed after that is
  Candle's own search (which parses no key), because Candle's own bar must keep working as before M1-050 and a key in
  it cannot tell who typed it; Enter in the Compendium's box hands it back. Decided, not changed: a door's line stays
  at two lines; its box runs from the title to the door's foot, so a third line would not show anyway, and the nine
  lines are ours and short; the owner's wide font is an in-game check.
