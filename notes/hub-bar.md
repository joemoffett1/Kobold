# The hub's top bar (slice S02, ticket M1-061, 2026-12-13; fix round the same day)

The bar across the top of the one window, as the mock-up's `hub_0.png` (its top 52 px). Two files:
`KoboldsCandle/HubBarData.lua` (logic: the model) and `KoboldsCandle/HubBar.lua` (drawing: the slot `bar`). The
contract is `notes/hub.md` 3.3.3; this note says how it is built and where it differs. The review is
`docs/work/kobolds-compendium/research/own-window/review-S02.md` (in the WowMerch folder).

**Not seen in game.** Nothing here has been tried in the game.

## What it shows, left to right

| Part | On the map | On a page | On a view (All quests, At my level, Search) |
|---|---|---|---|
| Flame | Home: `Hub.go("home")` | same | same |
| Back, Forward (`<` `>`) | lit exactly as `Hub.canBack()` / `Hub.canForward()`; a dark one does nothing | same | same |
| Crumbs | World > continent > zone, a small arrow after each | `Wiki.breadcrumb()` as it is | the view's name |
| Search box | a magnifier; all the spare width, "Search for anything: ..." | 230 wide, "Search" | 230 wide, "Search" |
| Button | "About this zone": `Hub.go("place", <zone's id>)`; none with no zone or on a quest category | "Map": `Hub.go("hub")` | "Map" |
| Settings chip | `NS.Settings.open()` | same | same |
| Close (a thin cross) | the box's keyboard back to the game, then `NS.Window.toggle(false)` | same | same |

The addon's name is not in the bar. One height everywhere, 52 (the plan's ASSUMPTION). With no "About this zone" the
box reaches Settings (no gap where the button would be).

## The model (`HubBarData.model(host)`)

`{ where, canBack, canForward, crumbs, about | nil, map | nil, hint, box = "wide" | "small" }`. Each crumb:
`{ text, open, current, menu, zone | link, map }` on the map, `{ text, open, current, link = { kind, id, variant } }`
on a page. `open` = it can be pressed; the last crumb (`current`) never can. `HubBarData.trail(zoneKey, env, host)`
gives the map's crumbs alone. `HubBarData.menu(crumb)` answers `{}` until S12.

**A crumb on the map** (the coordinator's call in the fix round; it goes to the owner as a question):
1. OUR map at that level when our map can show it: `zone`, pressed with `host.openZone(zone)`. "Can show" is the
   host's answer (`host.canOpenZone(key)` when the host gives one; today's window gives none, so it is the very test
   `Win.openZone` makes first: `NS.Panel.zoneRec`, a zone record). World is `m947`, Eastern Kingdoms `m1415`.
2. Else that place's Compendium page: `link = { kind = "place", id = <map> }`, pressed with `Hub.go`. A page exists
   when the Wiki has place pages and the map is the atlas (`WikiPlaceData.WORLD`: 947, 1415, 1414) or a map
   `WikiPlaceData.keyOf` knows and does not hide. **Kalimdor (1414) has no map of ours, so it opens place 1414.**
3. Else plain text.

Dead crumbs over the shipped data (122 zone records, every crumb before the last): **26 before** (23 Kalimdor zones,
3 dungeons), **0 after** (`hubbar_test` counts them). A dungeon, raid or battleground whose map is on no continent
takes its entrance's continent (Ragefire Chasm > Kalimdor): 29 more trails show their continent; 2 (Hyjal Summit,
The Barrow Deeps) and 3 world-level zones still read "World > name". A quest category ("Fishing", kind `category`)
gets no "About this zone".

The continent comes from `WikiPlaceData.continentOf`, the names from `Names.zone`, else `Model.zoneName`. World has a
menu (`"world"`) too, so every crumb gets its arrow (the spec's acceptance line 8).

## The drawing (`HubBar.lua`)

- The slot is registered at load (`Hub.slot{ key = "bar", ... }`); it is inert until the window builds it with the
  hub on.
- **The search box** is `NS.Panel.searchBox(f, host.state, { name = "KoboldsCandleHubSearch", commit = "enter" })`:
  typing commits nothing, Enter opens the Search view, Escape gives the keys back. Nothing in this file calls a
  focus function except `hide` and Close (both the player's act of closing). A paint never sets the box's text, hides
  it or re-parents it; it may re-anchor it and change its width. `HubBar.onText(fn)` hooks the box's `OnTextChanged`
  (fn(text, userTyped)); `HubBar.sync()` writes the state's text only while the box does not have the keyboard.
- **`Panel.searchBox`, the "enter" box only** (the fix round; the old box is unchanged, its tests green):
  - a "find" signal that is not its own (a zone picked by a crumb or on the map) leaves the box alone while it has
    the keyboard (`HasFocus`), before `o.sync()`, so `o.pending` lives;
  - Enter commits what the box shows, typed or not; when that is the search already made and the Search view is not
    shown, it shows it (`State.searchView`, `state:setView`). So Search, "Map", Enter opens Search again.
- **The look** (against `hub_0.png`), all from textures of ours: the magnifier is `Art\pin_ring.tga` (13 px) and a
  handle of three 2 px squares, 10 px into the box; the typed text and the empty text start at a fixed inset of 32
  (`SetTextInsets`, a number, no width estimated). The crumbs are 14 px: the parents Arial Narrow, where you are Friz
  Quadrata (the heavier face), through `Skin.font(fs, role, 14)`. The flame is `pin.tga` cropped to its drop, 18 x 24
  in the flame colour, with a 9 x 12 heart in gold. Close is a 30 px box with a thin cross of 1 px squares (9 a
  diagonal, on whole pixels; the kit has no cross glyph), each step with a softer square under it
  (`HubBar.CROSS_SOFT`, S11: the bare stair read as dotted beside the mock-up's smooth line). The arrow is 8 px after its text.
- **No text is placed by an estimated width.** Each crumb is anchored to the right edge of the piece before it; the
  crumbs lie in a clipping frame whose right edge is anchored to the search box's left. The only arithmetic
  (`HubBar.arrange`) is the box's width and how short each crumb is cut, from the client's own measure
  (`Skin.textWidth`; its off-game estimate is scaled to 14 px). On the map the box takes what the trail leaves, never
  under 220; too long a trail is cut: the last crumb keeps up to half the room, the others share the rest.
- **The small arrow** is a triangle of three rects. It takes no mouse and has no tooltip until S12 sets
  `NS.HubBar.menuPress(crumb, arrow)`; each paint switches its mouse on when that is set.
- `HubBar.view` (tests): `where, back, forward, about, map, hint, crumbs, room, boxW, crumbsW, natural, fixed, paints`.

## The crumbs' lists (slice S12, ticket M1-071, 2026-12-14; its fix round the same day, review-S12.md)

A press on a crumb's small arrow drops a list under that crumb; a press on a line goes there. With a click on the map
(S22) this is the hub's second way to change zone; it replaces the old window's zone picker (`Window.lua`, the
`pickFindBox` / `paintPicker` part, left as it is: it shows only with the hub off). **Not seen in game.**

**What each arrow lists** (`HubBarData.menu(crumb [, host [, env [, into]]])`). The coordinator's ruling of the fix
round: the arrows list SIBLINGS, as the spec's part 4 and the plan say, and every place our map can show is at most two
presses away from any zone (review S12, MF2: before it, a Kalimdor zone could not be put on the map from Eastern
Kingdoms). Each arrow's tooltip says what it lists (`HubBar.MENU_TIPS`).

| Arrow | Tooltip | Lines | Gold |
|---|---|---|---|
| A zone | "The places of this continent" | its continent's "Zones", "Dungeons", "Raids", "Battlegrounds", each by name (Eastern Kingdoms: 26 zones, 17 dungeons, 2 battlegrounds, 48 lines); a place on no continent: "Elsewhere"'s places | the place shown |
| A continent | "The continents" | Eastern Kingdoms, Kalimdor, Elsewhere, each with a "›": pressed, the SAME list swaps in place to that continent's places, "‹ Continents" on top (swaps back), a quiet "About Kalimdor" last (its page) | the continent of the place shown |
| World | "Every place, by continent" | everything: each continent a heading (Eastern Kingdoms, Kalimdor, Elsewhere), its kinds' headings under it (97 lines); the narrowing box finds any place from anywhere ("bar": The Barrens) | the place shown |
| "No zone" | | World's list | none |

From Western Plaguelands, The Barrens on the map: the continent's arrow, Kalimdor, The Barrens (or World's arrow,
type "bar", Enter). The continent's own page stays its crumb's name (as before) and the swapped list's "About ..." line.

A line is `{ text, key, kind, zone = key | link, cur }`; a heading `{ head = true, text [, top = true] }` (top: a
continent's, in World's list); a continent `{ text, kind = "continent", cont, swap = map | "elsewhere", cur }`; the way
back `{ text, back = true }`; the page `{ text, about = true, link }`. On the map a place is our map (`zone`, pressed
with `host.openZone`: the window's "pick", so one step on the history, review S11 MF5: zone A, pick B, Back is A,
Forward is B). A dungeon or raid shows its map in our window, as the old picker did. The gold place pressed closes the
list and asks nothing of the map (no step, no re-zoom); a gold continent pressed swaps like any other (review SF2).

- **Only what is in Forever**: a dungeon or raid goes through the dungeon pages' own rule, `WikiDungeon.hiddenPlace`
  (without the Compendium part only the three raids known open; with it, its hidden list), else
  `Model.placeHidden`; a battleground through the PvP pages' own, `WikiPlace.hiddenPlaceNames()` (a name the
  Compendium part leaves out; no list of ours, review N4); nothing the data marks `unconfirmed`; no atlas map (947,
  1415, 1414) as a line. 28 dungeons and the 3 open raids in all (`hubbar_test`). The places are read once per side
  (`HubBarData.forget()` drops them).
- **Which continent**: a zone's is the client's map parent first (`env.mapInfo(map).parent`, the old picker's own
  source, `Model.zoneList`), then WikiPlaceData's. So Darkspear Islands is under Kalimdor, as in the old picker (the
  stand-in gives 2524 the parent 1414; PLAN.md records none: an in-game check). A dungeon, raid or battleground on no
  continent's map takes its entrance's (Ragefire Chasm: Kalimdor). Hyjal Summit and The Barrow Deeps are "Elsewhere",
  each kind under its own heading (review N5).
- **On a wiki page** (spec part 6: "an arrow lists the others at that level only where the section gives a list"):
  a crumb that names a place (the atlas 947, a continent, a zone, the place or dungeon page shown) gets the same list,
  each place that place's PAGE (`{ kind = "place", id = map }`, a dungeon `{ kind = "dungeon", id = key }`), so a page
  stays a page. A crumb that is no place (the section, a creature) gets no arrow.
- **Names** are the client's (`Names.zone` through `zoneName`), sorted by them (bytes, as the old picker).
- **The counts** are the old list's done / total (`HubBarData.count(key)` = `NS.Counts.zone(key).text` when its total is
  over 0), asked only for the lines drawn; Counts counts in its own bounded slices (200 quests a frame) and keeps
  them; the list repaints its lines when Counts says a drawn line's zone is done (`Counts.onChange`, registered
  when the list is first built). A place with no quest this character can count has no count (also while counting).

**The drawing** (`HubBar.lua`, `HubBar.menu*`):

- A popup through `NS.Window.popup(frame, onClose, "crumbs")`: one popup at a time, so the suggestions under the search
  box (S14) and a crumb's list are never open together (each opening closes the other through the window). A click
  outside (the catcher, which lies over the bar too, so the same arrow pressed again is that click; in the game a
  press on ANOTHER arrow only closes the open list, a second press opens the new one) or Escape (the window's order:
  a focused box first, then the popup) closes it; so do Back, another view, the window closing and `/candle hub off`.
- **The zone changing while a list is open** (`HubBar.menuFollow`, on every bar paint; review S12, MF1): the player's
  own change (a pick, a map click, Back: the state's `zoneHow` is not "follow") closes it; the map following the
  CHARACTER (`zoneHow` "follow") never does: the list stays, the narrowing box keeps the keyboard and its letters,
  only the gold line moves (`HubBarData.mark`). The old picker stayed open on a follow too.
- 300 wide (`HubBar.MENU.w`; the mock-up's `.crmenu` is 200 at least), its left edge at its crumb's text's left (the
  client's `GetLeft`, in the window's units), never past the window's right edge, under the bar; as tall as its lines
  (a narrowed list shrinks, its top staying: review SF3), at most what the window's height holds, the rest scrolled by
  the wheel (three lines a notch) with a plain thumb on a faint track (no mouse: only the wheel scrolls). At 940 x 560
  the 48 lines show 20 at a time. A long list opens scrolled so the gold line is in view. A heading never sits alone
  at the foot with its places out of view: that row stays empty (review SF4).
- Each line is a button of its own, two levels above the list's frame; its hover is a BACKGROUND fill shown on enter
  (no HIGHLIGHT), the shelf's hover tone (`hubPanel2`) on the shelf's ground (`hubWin`), so the window has one hover
  (review SF6); a heading takes no mouse. The count is its own right-anchored font string (a continent: "›"); the
  name ends at the count's own left edge (no width estimated). The pool holds only the lines shown.
- **The narrowing box** (the old picker's filter box): auto focus off, the keyboard only when the player clicks it,
  never when the list opens (a search box that has the keyboard keeps it). Typing narrows the lines at once (names
  that hold the text, any case, `Names.fold`; a heading only above a match, a continent's and a kind's both; "‹
  Continents" stays on top); the repaint touches the lines and the height only. Escape with text clears it (the
  keyboard stays); with none it gives the keyboard back and closes the list. Enter gives the keyboard back and picks
  the first place (or continent) listed. A continent pressed (a click on a line) gives the keyboard back and empties
  the box. The list closing (any way) gives the keyboard back. Every list opens with an empty box.
- Built on the first press with the window there: with the hub off nothing of it exists.
- Measured (stand-in, LuaJIT): World's list, the longest (97 lines, 28 drawn at 740 high), opens cold in 1 to 4 ms
  (its places read and its lines drawn); the counts come later in Counts' slices.

`HubBar.menuView` (tests, scenes): `shown, crumb, menu, x, y, w, h, lines, total, all, rows, off, typed, scroll, none,
into`; `HubBar.menuLog`: `opened, closed, picks, moved, swaps, follows, narrowed, paints, refused, last`.

**Found in `Window.lua` (not this slice's file)**: the window's state listener records the zone at its first news, and
a window just opened has had none, so the first zone pick after the window opens makes no history step (Back stays
dark). `hubbar_mock` sends one news first; whether the game paints a news on open is not established.

## What a player can no longer reach from the bar

The old zone picker (hub off) offered these; the crumbs' lists do not. Where each is reached now (review S12, ruling
(c)). This goes to the owner as ONE question; nothing is built for it.

| The old picker's | Reached now |
|---|---|
| Classes (9 quest categories) | the Compendium's class pages; the Search (a category is a place result) |
| Professions (9) | the Compendium's profession pages; the Search |
| Seasonal (Darkmoon Faire, Lunar Festival) | the Search; the zone column of the All quests table |
| "Other" categories (Ahn'Qiraj War, Camping, Epic, Invasion, Legendary, Night Elf, Reputation, Special, "No zone recorded") | the Search and the All quests table only |
| The atlas maps as lines (Azeroth, Eastern Kingdoms) | the World and continent crumbs' names |
| The jump links (Zones, Dungeons, Raids, Unconfirmed, Battlegrounds) | the narrowing box (the plan, hand-over rows 19 to 21); unconfirmed places are in no list |

## Not done, on purpose

- The flame does not clear the search text (the spec's part 3): the box is the player's.
- The Settings chip reads "Settings" (no gear: no glyph of ours).
- "About this zone" is 13 px narrow (the mock-up's is 14 px and about 25 px wider).
- Suggestions under the box are S14 (`HubBar.onText`).

## For the merger (S01b)

- The window's OnHide must call `Win.hideSlots` (so `HubBar.hide` clears the focus) and `HubBar.sync`.
- The real-window checks the review asks (with the hub on and `Window.lua`): opening by `/candle`, the map key and
  the button gives no box the keyboard; a crumb or a map click while typing; Enter after Map; Close while typing.
  `hubbar_mock` has them with a stand-in host; with the real window they are S01b's (`Window.lua` is in its own fix
  round).
- In game: whether the client draws "..." in a cut crumb, and whether `SetClipsChildren` exists (in-game checklist).

## Tests and pictures

- `tests/lua/hubbar_test.lua`: the model on the map, Kalimdor (a page link), the host's answer, no map and no page,
  Ragefire's continent, a quest category, the dead-crumb count over the shipped data, a continent, the world, no
  zone, a page, the three views; Back and Forward against `Hub.canBack()` / `canForward()` through a journey.
- `tests/lua/hubbar_mock.lua`: `typing_mock.lua`'s checks on this box ("find" included), a crumb and a map pick while
  typing, Search > Map > Enter and Back > Enter, Close while typing, the look's parts, Kalimdor's press opening
  place 1414, the arrow's mouse, Back, Back, Forward; five long crumbs at 1198, 940 and 3400 (the whole trail with
  its separators and arrows within its room); no zone: the box at Settings. Its section 5 (S12) runs the lists in the
  real window, the game's EditBox auto focus honoured: the popup rule, one list at a time, the narrowing box, a follow
  while typing, the continents' swap to a Kalimdor zone and Back, the gold place pressed, scrolling, the edges, a
  page's lists. `hubbar_test` 1b: every list's lines, the two-presses reach over every place our map shows, the
  hidden rules, Darkspear Islands' continent, narrowing.
- Scenes (`tests/lua/hub_bar_scenes.lua`): `hub-bar-map`, `hub-bar-page`, `hub-bar-long`, `hub-bar-kalimdor`,
  `hub-bar-least` (940 wide), `hub-bar-view`, `hub-bar-wide-font`, `hub-bar-long-wide-font`; S12's over the whole
  window: `hub-bar-menu` (the zone's list), `hub-bar-menu-continents`, `hub-bar-menu-continent-swap` (Kalimdor's places
  from Western Plaguelands), `hub-bar-menu-world`, `hub-bar-menu-min` (940 x 560), `hub-bar-menu-narrowed` ("we"),
  `hub-bar-menu-wide-font` (no mock-up picture of an open list exists: hub-a-spec.md part 4). Overlays:
  `hub-bar-map-vs-mockup`, `hub-bar-kalimdor-vs-mockup` (over `hub_0.png`), `hub-bar-page-vs-mockup` (over
  `creatures_1.png`):
  `python tools/picture.py hub-bar-map --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png --opacity 0.5`.
  On purpose against the mock-up: Back, Forward and Settings are ours; the page's bar is 52 high, not 40. In the
  pictures an arrow or a separator touches the text before it: the browser draws wider letters than the stand-in
  measured (`notes/picture.md`), not the code.
