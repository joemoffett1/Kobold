# The hub's shelf under the map (slice S04, ticket M1-063, 2026-12-13; fix round after review-S04)

`KoboldsCandle/HubShelf.lua` draws the strip of tabs under the map and the one list below it, from
`NS.HubShelfData.model(state, env, NS.Hub.tab())` (the contract: `notes/hub.md`, 3.3.4). Picture to compare with:
`docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png`, the shelf at 81, 537, 788 x 262.
**Seen in game once, 2026-12-14** (the look of the mock-up's sizes: rows 36, Friz 17): the owner liked the colours and
the look and found the rows too tall ("I'd like to see a lot more at a time"). **The denser sizes below ("The sizes
since 2026-12-14") are not seen in game.**

## The sizes since 2026-12-14 (the owner's first look)

| | Before | Now |
|---|---|---|
| a row (`HubShelf.SIZE.row`) | 36 | 22 |
| the table's head (`SIZE.head`) | 25 | 20 |
| the tab strip (`SIZE.tabs`) | 37 | 28 |
| the quest's name (`ROLE.name`) | `title`, Friz 17 | `body`, Friz 13 |
| the tab face (`TAB_SIZE`) | 14 | 13 |
| the quest mark, the chain box (`SIZE.mark`, `SIZE.chip`, new) | 18, 16 | 15, 15 |
| the "Showing" band (`SHOW_H`), the note line (`NOTE_H`) | 24, 18 | 20, 16 |
| rows at 735 x 245 | 5 and a part | 8 whole |
| rows at 735 x 200 | 3 and a part | 6 whole |

- **Whole rows only.** The list no longer asks for `partial`: what is left under the last whole row is bottom
  padding, with the "Showing" band up too (5 rows at 180 high, 8 at 246).
- **The window reads these sizes**: `NS.HubShelf.SIZE.tabs` / `.head` / `.row`, at every call (`notes/hub.md`).
  Keep the three names.
- **The quest tabs' widths** (`HubShelf.QUEST_COLS`, for the tabs in `HubShelf.QUEST_TABS`: take and have): the name
  needs less at 13 than at 17, so From and Where got room. At 738 wide: Quest 199, From 122, Where 123 (232, 134, 102
  with the model's own widths); at 978: 307, 170, 207. Every other tab keeps the model's widths (the Items, Monsters
  and Professions tabs are being thought over: nothing of theirs was tuned).
- **The tag after a name** (`WikiList`'s column `tail`): hung from the name's own right edge, 5 after it; a name too
  long is cut before it, but **keeps a readable least** (review SF2, 2026-12-14: at the smallest window two names
  were cut to "Ar..." beside a whole tag): when the cell cannot hold the name's first `WL.SIZE.tailNameMin` (12)
  letters, by the client's measure, beside the tag, the tag gives way first. Its short form (what the column's
  `tail(row, {})` answers: the model's `tag` instead of `tagFull`) while every other row of that name is still told
  apart, by a different short tag or by another column shown; then no tag in the cell at all (it is whole in the
  row's tooltip), only while another column shown tells the rows of that name apart. Else the whole tag stays and
  the name is what is cut ("never a bare quest name next to another of the same name"). Judged afresh for each row
  set and each set of dropped columns. `rowPool[i].tailShown[ci]` says what is drawn (the tag's text, or false).
  The shelf also drops the chain mark BEFORE From now (`HubShelf.DROP`, chain 5.5): at the smallest window (the
  shelf 528 wide) From stays, so the tag is the short one, "Argent Dawn Commission" keeps 119 of its 139, and the
  two of that name are told apart by who gives them. In a PICTURE a name that fits has no box of ours, the browser draws it wider
  than the stand-in measured and the tag, placed by that measure, lands on the name's last letters
  ("Argent Dawn Commission(choice)"): an artefact of the picture. In the game the tag follows the name's real edge;
  it is on the in-game list.
- **An icon at a row's start** (for a later builder): `WikiList` has it. A column of kind `"icon"` with
  `icon = function(row) -> texture` draws a 16 px texture before the cell's text (`WL.SIZE.icon`, in any look);
  with `mark = true` it draws Skin's quest mark instead, at `opts.markSize`. The shelf uses the second for the
  quest tabs' first column and the first nowhere yet.


## How it works

- **The slot.** `HubShelf.lua` registers slot `shelf` at load (`build`, `layout`, `paint`, `hide`). No frame is made
  before the window calls `build`. With the hub off the window never asks for it.
- **The tabs.** One button per tab, with ONE font string: the label, a space and the count ("You can take 7"). When
  `n` is nil (still counting) it is the label alone. The face is the `button` role (Arial Narrow) at 14, the
  mock-up's size (13 since 2026-12-14; `HubShelf.TAB_SIZE`). The width is `Skin.textWidth` (the client's
  `GetStringWidth`) plus 11 a side. Tabs start 10 in. (First cut: a tab that would run under the fold arrow started
  a new line; since S11 the strip is ONE line, `notes/hub.md`.) The chosen tab is `hubGold` with a 2 px gold line, the others
  `hubDim`. The band is `hubShade` with a `hubLine2` rule.
- **The list.** One `WikiList` per tab (and per set of column keys), made the first time that tab shows, in the
  look `"hub"`: rows 22, head 20 (36 and 25 until 2026-12-14), no footer, a `hubLine2` rule under each row, whole
  rows only (nine at 262 high; the mock-up's five and a half until 2026-12-14). Each list is a fixed pool of row frames
  however many rows it holds, and keeps its own scroll place. A repaint calls `SetRows` (which starts at the top)
  and then scrolls back to where it was (clamped). Only a new zone starts it at the top.
- **Hover.** The hub look's hover is a solid `hubPanel2`. The game draws HIGHLIGHT textures above a frame's text, so
  a solid HIGHLIGHT would hide the row's text, chain box and outline (review MF1). In the hub look a row's hover is
  a BACKGROUND fill (one sublevel over the stripe, under the picked fill) that the row's OnEnter shows and its
  OnLeave hides; the column heads have no hover (they sort nothing). The two older looks keep their see-through
  HIGHLIGHT. Scene `hub-shelf-hover` draws it.
- **The columns.** They are the model's, with the model's widths (`HubShelfData.COLUMNS`); the drawer imposes
  none but on the two quest tabs (`HubShelf.QUEST_COLS`, above). A narrow shelf gives the name its room and cuts From with "...", as the mock-up does. Each column is wrapped
  in a copy of ours that reads every field from the model's column of the latest paint (the model's tables are
  never written: mob and npc are `WikiPlace`'s own). The copy adds the look:
  - titles in capitals and `sortable = false`;
  - the name in `body` (Friz 13; `title`, Friz 17, until 2026-12-14), coloured `Skin.colour(row.colour)`, else `hubText`;
  - the other cells in `pgBody` (Arial Narrow 13);
  - `prof` and `level`: `hubRed` for `tone = "red"` (the Professions tab's "you cannot", on the Profession cell as
    in the mock-up, and on the level); the recipe's name keeps its colour;
  - xp in `hubXp`, its text exactly as the data writes it ("6,200 xp", "~ 6,200 xp"): nothing is added;
  - money and sell in `hubGold`;
  - where, type, what, friendly and next in `hubDim`;
  - a word that is not a value ("no data yet", "reputation", "no sale") in `hubDim`. A page's own "no data yet"
    comes with a colour escape made for the parchment (`Wiki.noData`); the escape is left out and the word drawn
    in `hubDim`. No dedicated token was needed;
  - the `mark` column is Skin's quest mark (`mark = true`), with no text.

  When a model column names no `drop`, `HubShelf.DROP` gives one. A narrow shelf then drops Where, the chain mark
  and From (in that order since 2026-12-14) before anything would scroll sideways.
- **The Items tab.** The zone job's cut, drops first, then one row a vendor (`vendor = true`, kind `creature`). A
  vendor row is drawn as an item row: its name opens the creature's page, Kind is its title, Comes from "sells N
  things", Sells for empty. The `~` marks live in the data's text.
- **The note.** A tab's `note` ("+465 world drops") is one quiet line (`pgNote`, `hubDim`) at the foot of the list;
  the list gives it 16 px. No note, no line.
- **Ready, wait, empty.** A model with `ready = false` shows its `wait` line as the list's one line under its head.
  An empty tab shows its `empty` sentence the same way. Neither is ever a blank box. The words are the model's.
  `HubShelf.WAIT` and `HubShelf.EMPTY` are used only when the model gives none.
- **Waiting work.** While any tab says `ready = false`, the shelf's OnUpdate calls `HubShelfData.step()` once a
  frame. It repaints when `HubShelfData.waiting()` changes (a piece of work is done: a tab's rows or count arrived)
  and once when nothing waits any more; never once a slice, and at most once a frame. With the real data and no
  click, every tab's count shows within about 90 frames (The Barrens: 89; Orgrimmar 69; Durotar 57) for 6 repaints
  a zone. `hide()` stops the work. A data with no `waiting()` falls back to a repaint every `HubShelf.TICK`.
- **The picked row.** This is `WikiList`'s `opts.picked`, asked on every paint. A quest row is picked when its quest
  is open at the side (`state.open` and `state.sel`). Any other row is picked when it is `Hub.selected()` (the same
  table, or the same kind and id). The fill (`hubPanel2`) and the 1 px gold outline are real textures.
- **Folding (plan item B11).** The mock-up has no fold. A small arrow of three bars of ours (no game texture) sits
  at the right end of the strip, dim, gold under the mouse: down while the shelf is open, up while it is folded. Its
  click is `HubShelf.setShut(not shut)`. Folded, the tab strip alone shows (28 high); a tab's click unfolds it. Laid out with no room for a head and one row, the
  shelf is its strip alone too. `HubShelf.shut()`, `HubShelf.onShut(fn)`.

  For the window's builder (`Window.lua`): `shelfShut = NS.HubShelf.shut()` in the `Hub.rects` opts, and a re-layout
  on `NS.HubShelf.onShut(fn)`. Since the review of 2026-12-14 (Must fix 1) `Hub.rects` gives a folded shelf its tab
  strip ALONE (28 high) at every size, never an empty box: the map takes the height that frees up to what the side
  column's least lets it have, and what it cannot use is in no box (`rest`, the window's own ground under the strip:
  185 at 1440 x 966, 119 at 1200 x 740). The shelf draws only its strip then; a box taller than the strip still gets
  the strip at its top.

## Bodies: a tab that draws its own body (2026-12-14)

The owner picked designs that are not tables for three tabs (Items, Monsters, Professions). Each registers a BODY
at load, in a plain table that needs no load order; the shelf shows it INSTEAD of the table while that tab is
picked. A tab with no body is the table, exactly as before.

```lua
NS.HubShelfBodies = NS.HubShelfBodies or {}
NS.HubShelfBodies[tabKey] = {             -- tabKey: a tab's key ("item", "mob", "prof")
  build  = function(parent, host) return frame end,
  layout = function(frame, w, h) end,
  paint  = function(frame, ctx) end,
  hide   = function(frame) end,
  count  = function(ctx) return n end,    -- optional
  busy   = function(ctx) return bool end, -- optional
}
```

| | When the shelf calls it | What it gets |
|---|---|---|
| `build` | once, the first time its tab shows (never before) | `parent`: the shelf's body box, a frame of the shelf's own; `host`: the window's host. Returns its frame. An entry needs `build` and `paint` to be a body |
| `layout` | when the box changed (a resize, the "Showing" band coming or going) | the shelf has already put the frame at the box's top left and sized it `w x h`; that is ALL the body gets: everything under the tab strip, less the band (`HubShelf.SHOW_H`, 20) while something is picked. The band stays the shelf's |
| `paint` | on every repaint of the shelf (a zone change, the zone job's news, a pick, `Hub.dirty("shelf")`), after a layout, after the shelf unfolds or the window opens again; and once a FRAME while `busy` | `ctx = { zone = the model's zone, env, host }`: ONE table the shelf refills before each call (read it, do not keep it) |
| `hide` | another tab shows, the shelf folds (or has no room: under one row's height), the window closes. Once per showing; the shelf hides the frame itself too | |
| `count` | on every repaint, for the tab's label, shown or not, built or not | a number is the label's count; nil leaves the data's own count (no empty label) |
| `busy` | after each paint of the SHOWN body | true: the shelf's own `OnUpdate` paints the body once a frame (as it steps its own reading once a frame; no second ticker). So do one slice of work a paint and redraw only what changed. The whole shelf repaints only when `count` changes (the label follows) and once when `busy` turns false. A hidden body is never painted |

- **A body that raises** in any of the six is dropped for the session: said once (`NS.caught`: "the tab "item" under
  the map (its own drawing, paint); its table is shown instead"), its frame put away, and its tab shows the table
  from then on, in that same paint.
- **A press**: `NS.HubShelf.pickFromBody(frame, row [, part])` (`frame`: what `build` returned; `part`: `"row"`,
  the default, or `"name"`) is the table row's own path by the BODY'S tab, whichever tab shows: a row of the `mob`
  tab is picked (an open quest closed, `Hub.select(row)`: its dots on the map, its page at the side); a quest row
  opens the quest; any other opens its page through `row.link = { kind, id, variant, tab }` (`Hub.go`). A row is
  shaped as the tab's table rows are (`kind`, `id`, `name`, `link`). Returns true when it did something; false for
  a frame that is no body's. `NS.HubShelf.isPickedInBody(frame, row)` says whether that row is the one picked (the
  look a table row has then).
- `NS.HubShelf.bodyOf(tabKey)` is the registered body or nil. `HubShelf.view(frame)` says `body` (the tab key shown
  as a body, or nil), `bodyShown`, `bodyFrame`, `bodyBox = { y, w, h }`, and counts `bodyBuilds`, `bodyLayouts`,
  `bodyPaints`, `bodyHides`, `bodyTicks`.
- The data still reads the table's rows for a tab that has a body (`HubShelfData.model`); that can go once the
  three bodies are in (not this file's).
- A whole-addon test that presses one of those tabs and reads the TABLE sets `NS.HubShelfBodies = {}` after the
  load, as `hubshelf_mock.lua` does.
- Checked in `hubshelf_mock.lua` ("Bodies", stand-in bodies that log each call); 16 breaks of the seam, each seen
  red on a scratch copy: built again, no pcall, no layout on a new box, no paint on a repaint, no hide, the count
  ignored, busy ignored, a press by the shown tab, the band not under the box, a failed body tried again, an entry
  without build taken, a folded shelf showing it, the whole shelf repainted each busy frame, no hide on close, the
  table left showing under it.

## What a click does (the plan's 3.3.2)

| Row | Press |
|---|---|
| a quest (any tab) | `host.state:openQuest(id)` |
| a monster (tab `mob`) | `host.state:back()` when a quest is open, then `Hub.select(row)` |
| a gathering line (tab `gath`) | the row: `Hub.select(row)`; its name: `Hub.go(link)` |
| an NPC, an item, a vendor, a profession line (a node and a trainer too), a place (and a boss) | `Hub.go(link.kind, link.id, link.variant, link.tab)` |

Only the left button acts. Nothing here names `NS.Game`, and no function is called `click`. `HubShelf.log` says the
last press in words.

## What `WikiList.lua` gained (new options only; a list that names none draws as before)

| Option | What |
|---|---|
| `opts.headH` | the head's height (else 20); `SetHeader` honours it |
| `opts.picked(row) -> bool` | the picked row's fill and outline, made the first time a row is picked; `view.rows[i].picked` |
| `opts.partial = true` | a list of a given height also draws the part row its body has room for (clipped); the scroll still ends with the last row whole (the shelf no longer asks for it) |
| `opts.markSize`, `opts.chipH` | (2026-12-14) the quest mark's size in an icon cell and the chain box's height for that list (else 18 and 16, as before) |
| column `tail`, squeezed | (2026-12-14, review SF2) the name keeps its first `WL.SIZE.tailNameMin` letters: the tail's short form (`tail(row, {})`), then no tail, while the rows of that text are still told apart; see "The tag after a name". A list whose tail has no shorter form, with room for the least, draws as before. `WL.firstLetters(s, n)` |
| `opts.rowRule = true` | a 1 px rule under each row (the look's `rowRule`) |
| `opts.look = "hub"` | the hub's colours (`WL.LOOKS.hub`); its hover is a BACKGROUND fill (`WL.HOVER_FILL`); the two older looks got `chip`, `pick` and `pickEdge` keys, which nothing old reads |
| column `role` | the font role of the cell's text (else `line`) |
| column `mark` | on an icon column: Skin's quest mark from `row.mark` and `row.colour` (or what the function answers); the cell has no text |
| column kind `"chip"` | `{ at, of }` drawn "1/5", centred in a thin box that hugs the measured text |

Checked: `wikilist_test.lua` unchanged and green; the `wiki*`, `shell-*` and `compendium-*` scenes drawn with this
file and with the file as it was before S04 (see the fix round's hand-back for the count).

## Tests and pictures

- `tests/lua/hubshelf_mock.lua` (the whole addon, a made-up model shaped as 3.3.4, a stand-in host; colours, faces
  and texture layers recorded by the stand-in). 38 deliberate breaks of the code were all caught.
- `tests/lua/hub_shelf_scenes.lua`:
  - `hub-shelf-take` (lay it over `hub_0.png`: `python tools/picture.py hub-shelf-take --under
    ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png`)
  - `hub-shelf-hover` (the second row under the mouse, the fifth open at the side)
  - `hub-shelf-items` (vendor rows, "no sale", the note)
  - `hub-shelf-prof` (red lines, "no data yet")
  - `hub-shelf-folded`
  - `hub-shelf-monsters-400`, `hub-shelf-narrow` (530 wide), `hub-shelf-waiting`, `hub-shelf-empty`,
    `hub-shelf-wide-font` (every text measured 50% wider)
  - (2026-12-14) `hub-shelf-735x245`, `hub-shelf-735x200` (the owner's box and a shorter one: 8 and 6 whole rows),
    `hub-shelf-tags`, `hub-shelf-tags-978`, `hub-shelf-tags-wide-font` (two quests of one name, a long name cut
    before its tag, a long place; the report counts the cells the game cuts with "..." there, by design)
  - (review round, 2026-12-14) `hub-shelf-tags-min`: the smallest window's shelf, 528 x 180, on the same rows
- The picture's Friz measure (`tests/lua/picture_client.lua`, `PC.TEXT.em.FRIZQT = 0.50`) was measured against the
  picture's browser over the 324 Friz texts of the hub pictures: drawn / estimated is 1.08 at the middle and runs
  from 0.91 to 1.24 by the letters. One number (0.54) centres it and still leaves half the texts under; an honest
  picture needs widths per letter. Left as it is; the script is outside the repo (scratchpad `em_measure.py`).

## Differs from the mock-up, on purpose or not yet settled

- The fold arrow is not in the mock-up (plan item B11).
- The `showing` line is drawn by S13 (`notes/hub-picks.md`).
- The hover can only be judged in game.

## The quest-status chips, levels and Rep (M1-087, M1-089, M1-090..092; 2026-12-15)

- **Levels** (fix round 2026-12-15): two FIXED, untitled columns of the drawing right after the name on the quest
  tabs (`HubShelf.LEVEL_COLS` lv 30, min 46; the model's columns unchanged): "36" in the row's colour (the difficulty
  colour), "min 30" dim, both in the cells' small plain face. Never placed by a text's measure: a wider font gets the
  game's ellipsis at worst; the tooltip says "Level 36, lowest level 30". The tag stays the name's tail (anchored LEFT
  to the name's RIGHT). In the pictures a tag can still touch the name's last letter: the stand-in's estimate of the
  name face is narrower than the browser's font (not so in game, where the anchor is the name's real edge).
- **Tooltip**: first line the row's name (`opts.tipHead`, new in WikiList: a cut cell that repeats it is left out),
  then the levels, the why, every reputation line (`HubShelf.tipOf`).
- **Chips** (`HubShelf.placeChips`): a 20-unit band under the strip on the take tab (`CHIPS_H`, chips 16 high, text 12,
  `CHIP`), "Can take 13 · Not yet 34 · Never 36 · Done 6 of 56"; the chosen one gold with a gold underline. Short
  words ("Take 13") when the long ones do not fit. In the Never list the fold sits at the band's right end
  ("Alliance quests 31: hide" / "...: show"). The band is drawn only when the shelf has room for the head and one
  row under it; it costs no row at 246 (8 rows) or 200; one at 180. Pressing a chip shows that list in the same
  columns' place (the list's signature carries the view); a row's press opens its quest page and shows its giver
  (the shelf's quest-row click, unchanged). `HubShelf.pressChip(frame, key | "theirs")` for tests.
- **Why chips, not tabs**: three more tabs push Places, Professions (and at 528 Monsters on) under "More"
  (pictures `hub-shelf-statustabs-*`); the chips keep the strip as it was and read as one control about quests.
- QUEST_COLS: name 165, from 90, where 86, rep 74 (flex 0.15), why 150, note 80; XP 62, Gold 54.
- Scenes (`tests/lua/hub_shelf_scenes.lua`, real shelf on the shipped data, stand-in level 36 Undead Paladin, six
  quests marked done in a made-up record): `hub-shelf-status-<arathi|uc>-<take|notyet|never|done>[-small]`,
  `hub-shelf-statustabs-<arathi|uc>[-small]`, `hub-shelf-status-arathi-never-folded`, `hub-shelf-status-uc-take-wide-font`,
  `hub-shelf-status-arathi-never-small-wide-font`. In the pictures a tail can touch the name's last letter: the
  picture's browser font is not the stand-in's estimate (the tags show the same).

## Kind symbols (M1-102, 2026-12-15; not seen in game)

- `HubShelfData.kindsOf(id, q, env)` is the ONE reading of a quest's kinds for every list of quests (the shelf's quest
  tabs and "Your quests"). Raid and dungeon follow what the game calls the quest (the coordinator's call for the owner,
  fix round 2026-12-15): the record's tag "dungeon" / "raid" or a dungeon / raid zone it is filed under (Labels), even
  when `Model.dungeonOf` does not place it ("Dungeon quest"); when `Model.dungeonOf` places it, its instance names the
  kind and the tooltip ("Dungeon quest: The Deadmines"). Labels' raid from questFlags 64 alone is NOT taken ("The
  Battle for Arathi Basin!" carries flags 72). PvP, elite and group from the labels. Each `{ key, tip, why }`, the
  symbol's kind first; cached per record and side. The heading "In a dungeon" and the map placement keep the narrow
  rule (`Model.dungeonOf` only).
- Group is dead today: the data has no group size, so no quest gets it; elite comes only from the tag. No quest of the
  data has two kinds (the tooltip lists them all if one ever does).
- `dungeonFields(row, env, q)` sets `row.kinds` and `row.kindKey` (the first kind's symbol), which the name column's
  `lead` already draws (WikiList's lead, 2026-12-14). `HubShelf.tipOf` says each kind and who says so after the levels.
- The data (shipped, per side): "The Battle for Arathi Basin!" (8105, 8120, ...) has `tag = "pvp"`, read in game
  (`src.tag = "game"`), home Arathi Basin (m1461, a battleground). Counted by `kindsOf` over the 5,030 quests of a
  side shown (not-in-game ones hidden), after the fix round: dungeon 508, elite 294, PvP 171, raid 24, group 0. The
  level words of the tooltip come from `HubShelfData.levelTipWords` ("Level: all" for a quest that scales, the
  word the row draws, `SCALES`), for the shelf and the cards alike.

