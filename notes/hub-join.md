# The join: the first whole picture of the one window (slice S11, ticket M1-070, 2026-12-14)

Every hub part of wave 1 and S01b together in Candle's own window, with the real shipped data, hub on, laid beside
the mock-up `docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png`. **Not seen in game.** The contract is
`notes/hub.md` (brought up to date by this slice).

## Pictures (`tests/lua/hub_whole_scenes.lua`, `tools/out/pictures/`)

A made-up level 57 Horde Undead Paladin (the picture tool's stand-in name) in Western Plaguelands, six quests held
(Return to the Bulwark and The Wildlife Suffers Too ready; Scarlet Diversions, Skeletal Fragments, Unfinished
Business; Demon Dogs in Eastern Plaguelands). Kobold DB's parts loaded. Screen 1360 x 880 at scale 1, window at 80, 60.
Nothing is read from a saved file.

| Scene | Shows |
|---|---|
| `hub-a` | the whole window at the mock-up's size, `Hub.FIT` "whole" |
| `hub-a-vs-mockup.png` | `hub-a` over `hub_0.png` at half opacity (`--under ... --opacity 0.5 --out`) |
| `hub-a-min` | 940 x 560: tabs wrap to two lines, two rows of the shelf show |
| `hub-a-1900` | 1900 x 1000: the legend and the buttons stand as columns in the bands; the side column 626 wide |
| `hub-a-empty` | Moonglade: one quest to take, "None of your quests is in this zone.", the six as rows elsewhere |
| `hub-a-city` | Orgrimmar: 34 to take, the map's own note at its foot, the legend above it |
| `hub-a-open-quest` | Scarlet Diversions open at the side: today's quest page (the old parchment page with Back / More details; S15 dresses it) |
| `hub-a-monsters` | the Monsters tab, its first row picked (gold outline); the side still shows the cards (S25 is a stub) |
| `hub-a-page` | "About this zone": Western Plaguelands' page in the same window, the tree's first line "Map", "Map" in the bar |
| `hub-a-wide-font` | every text measured 50% wider: nothing overlaps; the tabs wrap; card titles take more lines |

Every report: 0 unresolved, 0 calls the stand-in lacks, 0 outside, 0 errors caught. "Text over its box" counts are
the shelf's cells cut with "..." by their column (by design) and, in `-wide-font`, the measured-wider texts.

## Every difference from `hub_0.png` (hub-a beside it)

The sample rows differ (the mock-up's data is typed). Fonts: the picture draws stand-in faces in boxes the stand-in
measured, so a word can look tighter than it will in game ("Hand in to" + its link, the arrow after the last crumb):
the gaps are 4 and 10 px from the text's own measured width in the code, and the game measures the real text.

| # | Element | Mock-up | Ours | Verdict |
|---|---|---|---|---|
| 1 | Bar, left | flame, crumbs | flame, Back, Forward, crumbs | intended (hub.md "One history": Back / Forward chips) |
| 2 | Bar, right | About this zone, Close | About this zone, Settings, Close | intended (Settings chip, D2's batch) |
| 3 | Close's cross | thin smooth X | was a dotted 1 px stair, read as blotchy | FAULT, fixed: each step has a soft square (`HubBar.CROSS_SOFT`) |
| 4 | Crumb arrows | an arrow after each crumb | the same; in the picture the last one looks tight | intended; tightness is the picture's face (10 px in code) |
| 5 | Search box | 520 to 1090 | 532 to 1063 | intended (Back / Forward / Settings take the room) |
| 6 | Map art | Western Plaguelands' painted map | the stand-in's flat tiles | picture only |
| 7 | Map fit | fills the box, cut above and below | the whole zone, dark bands of 76 at each side | intended (`Hub.FIT` "whole", the owner's open decision D5) |
| 8 | Marks / Zoom | top right of the box | top right of the PICTURE, plus Full screen | intended (Full screen, S09); place: FAULT fixed (below) |
| 9 | Legend | bottom left, on the map | straddled the band and the map's edge | FAULT, fixed: on the picture's corner (`HubMapTools`) |
| 10 | Coordinates | none | "You 43.0, 69.0" at the bottom right of the picture | intended (S09, the window's coordinates) |
| 11 | Map marks | game art "!" "?" | the same marks; also green / grey for low quests | intended (the game's difficulty colours first, hub.md colours) |
| 12 | Shelf tab counts | eight counts | only two arrived when the work was done by another reader | FAULT, fixed: one repaint when the waiting ends (`HubShelf`) |
| 13 | Fold arrow | none | a small arrow at the strip's right end | intended (plan item B11) |
| 14 | Shelf columns | Quest ~240, From ~156, Where ~130, XP 72, Gold 60 | Quest ~295, From and Where under 110, XP and Gold 84 | FAULT, fixed: widths to the mock-up's (`HubShelfData`) |
| 15 | Where column | the place ("The Bulwark") | "near Fallen Skyborne" beside From "Fallen Skyborne" | FAULT, fixed: no Where that repeats its From |
| 16 | Shelf scroll bar | none shown | a thin bar at the right | intended (WikiList's own; the rest scrolls) |
| 17 | Monsters columns | Name, Level, ..., Worth | Name, Level, Friendly to, Spawns here | intended (WikiPlace's own; no "Worth": owner 2026-12-11) |
| 18 | Your quests title | "7 of 40 in your log" after it | the same, a little smaller | intended (Arial Narrow 12) |
| 19 | Card names | one line | were "The Wildlife Suffers Too (part 2 of 2)" on two lines, tagged against the zone's hidden quests | FAULT, fixed in the fix round (review MF1): tagged within the column's own list; one line |
| 20 | Chain chip beside a tagged name | "3/5" | was "2/3" beside "(part 2 of 2)" | FAULT, fixed with 19: no card in `hub-a` carries a tag now |
| 21 | Track box | none | a small tick box on each card | intended (`HubCards.TRACK_BOX`, D2) |
| 22 | Reward line | "6,200 xp · 1g 20s"; "reputation" for a quest with no XP | the same; "reputation" was never drawn on a card | FAULT, fixed: the card's `reputation` field (`HubCardsData`) |
| 23 | "Hand in to" + link | a space between | 4 px in code; tight in the picture | intended (picture face) |
| 24 | Objective place line | "Andorhal, north wall" | a sub-zone where the data has one, else the zone's name | FAULT, left: the data names no closer place for most objectives |
| 25 | Text sizes | browser sans 13 to 14 | Arial Narrow 12 to 13, Friz 17 for names | intended (the game's faces; compare places, not letters) |
| 26 | Side column foot | nothing | the window's resize grip | intended (the window's own) |

The spec's acceptance lines 1 to 55, ticked on `hub-a` (and `hub-a-empty` for 54): all hold but 8 (the city crumb's
arrow is there in code, hidden in the picture by the face), 13 (the bands: D5), 17 (also green / grey, the game's
colours), 19 (three buttons), 26 (the fold arrow). Behaviour lines: 57 is S15's (today the old quest page, "Back"
not "< Your quests"), 58 is S14's (a stub), 59 and 60 hold.

## What a click does today, end to end (hub on)

| Press | Today |
|---|---|
| A quest row (You can take, Quests you have) | `state:openQuest`: the quest's page takes the side column (Candle's old parchment page, its Abandon / Share / Track foot); the row is outlined gold; the map and shelf stay. Back on the page (or Escape order) closes it |
| A monster row | `Hub.select`: the row outlined gold; **nothing else**: the side keeps the cards (`HubSidePage.lua` is a stub, S25) and no point is drawn on the map (`HubPicks.lua` is a stub, S13) |
| An NPC, item, profession or place row | its wiki page in the same window (`Hub.go`); Back returns to the map |
| A gathering row / its name | the pick (nothing drawn yet, S13) / its page |
| A card's name, an "elsewhere" row | its quest at the side, as a quest row |
| A card's hand-in link, an objective's place | our map at that place (`Hub.showOnMap`) |
| A card's track box | `Panel.rowClick` (track / stop tracking, the only game action, on a click) |
| A crumb | our map at that level when we have one, else its page: from Durotar "Kalimdor" opens Kalimdor's page. The crumbs' small arrows do nothing (S12). So the zone changes today only by a click on the map, "Show on map" and the window's own ways |
| About this zone | the zone's page in the same window; "Map" in the bar and Back return |
| The search box | typing commits nothing; Enter shows the search view (no suggestion list: `HubSuggest.lua` is a stub, S14) |

The three stubs draw nothing and leave nothing broken where they will go: no holder label shows (their slots are
not registered, and the side rectangle falls back to the cards).

## The join's numbers (`tests/lua/hubjoin_mock.lua`, LuaJIT on the stand-in; the game's Lua is slower)

- First full paint, cold: The Barrens, the open's own frame about 50 ms (the window's first build included), every
  count after 87 more frames, the worst of those 5 to 6 ms. Orgrimmar: about 37 ms, 68 frames, worst 3 ms.
- One zone change: bar 1, shelf 1, side 1, map tools 1 at once; then the shelf alone 6 times over about 90 frames as
  the counts arrive. Never twice in one frame.
- One objective's progress: bar 1, shelf 1, side 1, map tools 1 (the log's news carries the map scope; once each).
- Closed: nothing paints (a zone change, an objective, a tab change).
- A page move (map to page, page to map) painted the bar twice in one frame: FAULT, fixed in `Hub.lua`
  (`Hub.followPainted`).

## Fixes made here (S11)

| File | What |
|---|---|
| `HubBar.lua` | Close's cross: a soft square under each step (`HubBar.CROSS_SOFT`, `rec.softMarks`), painted with the label |
| `HubMapTools.lua` | the one-line Marks / Zoom / Full screen and the legend stand on the map PICTURE's corners (past a band too narrow for the column); the coordinates with the buttons; `o.inL`, `o.inR` |
| `HubShelf.lua` | waiting that ends with work done by another reader: one repaint (once until the shelf works again) |
| `HubShelfData.lua` | `givesRep` exported; the quest tabs' widths to the mock-up's; a take row's Where never "near <its own From>" (`NEAR`) |
| `HubCardsData.lua` | `reputation = true` on a card or row with no experience but reputation (the shelf's reading) |
| `HubCards.lua` | its comment: the field now exists |
| `Hub.lua` | `tell(why, painted)`: no slot marked again when the window just switched its view while shown (`Hub.followPainted`) |
| tests | `hubjoin_mock.lua` (new), `hub_whole_scenes.lua` (new), `hubbar_mock.lua` (the soft squares), `hubmaptools_mock.lua` (the picture's corners), `hub_test.lua` (a page move that switches the view marks nothing) |
| notes | `hub.md` (the one contract again), `hub-seams.md`, `hub-bar.md`, `hub-map-tools.md` |

## Left (not this slice's, or the owner's)

- Row 20 (the chain chip beside a "(part n of m)" tag) and row 24 (objective places that fall back to the zone's
  name): wording and data, for the owner.
- The bar repaints on an objective's progress (the map scope); harmless, once.
- `hub-a-quest` is S15's scene; `hub-a-open-quest` here shows today's page only.

## Fix round (review `docs/work/kobolds-compendium/research/own-window/review-S11.md`, 2026-12-14)

- MF1: a quest's name is tagged within its own list (`HubShelfData.listNames`): quest-tab tags over every zone 40 -> 13.
- MF2: the take tab drops a tag's "from <giver>" its From column shows; the base name is cut, the tag never (WikiList
  `tail`). Pictures `hub-a-same-names`, `-min`, `-wide`. In the pictures the base can look cut early and the tag
  tight: the picture tool's serif face is wider than its own measure (review note 3); in game the client measures.
- MF3: a zone change clears the pick (Window.lua's state listener). MF4: `NS.Window.liftSearchBox(box, on)`.
  MF5: the map's history entry carries its zone; a player's zone change is a step (`Hub.zoneStep`).
- SF1: a take row with no Where gets the nearest named hub ("near The Bulwark"). SF2: the tab strip is one line
  (gaps narrow, then "More"). SF4: the join test covers more ways and every way an error is kept. SF5: a pick
  cleared inside the state listener paints each part once. SF3 (legend over the marks): NOT changed: S09's review
  (S2) ruled the marks stay above the legend so they keep their hover and click; reversing a reviewed fix is the
  owner's call. SF6 (a dungeon's first open painted twice): not reproduced by `hubjoin_mock` (Ragefire Chasm, opened
  on and picked, the first time: once each).
