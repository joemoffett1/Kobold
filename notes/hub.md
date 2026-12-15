# The hub: contracts (slice S00; brought to the plan's Revision 2 on 2026-12-13; to the built parts by S11 on 2026-12-14)

The hub is the new layout of Candle's one window: a top bar, our map at the left with a shelf of tabs under it,
"Your quests" at the right, the wiki pages as one more view of the same window. The plan is
`docs/work/kobolds-compendium/research/own-window/build-plan.md`; **its Revision 2, section 3.3, is the
specification**, and this note is its copy for builders plus what `Hub.lua` adds (marked "added" or ASSUMPTION).
The stubs' headers point here: this is the one copy of the row fields, the column keys and the models.

**Not seen in game.** Nothing in this note has been tried in the game. Every number is the mock-up's or ours.

**Off by default.** `settings.hub` is not set, so `NS.Hub.on()` is false and the window, the Compendium frame and
every test behave as before. Each drawing file registers its slot at load (`Hub.slot`, hub on or off); the window
builds and paints a slot only while the hub is on, so with the hub off no slot is built, no wiki view is registered
(`WikiView.register()` runs only from the hub's switch) and no hub map layer is drawn.

## The files (the last 13 of the `.toc`, in this order)

| File | Kind | Filled by | Today |
|---|---|---|---|
| `Hub.lua` | logic | S00 (then the merger's; S11's fix) | built |
| `HubBarData.lua` | logic | S02 | built |
| `HubShelfData.lua` | logic | S03 (S26: the boss tab) | built |
| `HubZoneJob.lua` | logic | S08 | built |
| `HubCardsData.lua` | logic | S05 | built |
| `HubBar.lua` (S02, S12), `HubShelf.lua` (S04), `HubCards.lua` (S06), `HubMapTools.lua` (S09) | drawing | their slices | built (S12 gives the crumbs' arrows their lists) |
| `HubPicks.lua` (S13), `HubSuggest.lua` (S14), `HubSidePage.lua` (S25) | drawing | wave 2 | built 2026-12-14: `notes/hub-picks.md`, `notes/hub-suggest.md`, `notes/hub-side-page.md` |
| `WikiView.lua` | drawing | S07 | built |

**A stub says so:** each stub's table carries `STUB = true`. The slice that fills a file removes that line.
`tests/lua/hub_test.lua` checks a stub's empty answers only while `STUB` is set, and the contract's names always.
A new file in the `.toc` needs the game restarted, not `/reload`.

## 3.3.1 `NS.Hub` (`Hub.lua`, logic only, no game call)

```
Hub.on() -> bool                 settings.hub == true (NS.settings())
Hub.set(bool) -> bool            saves it (anything but true is false); on true calls NS.WikiView.register()
                                 (3.3.6); tells "where". It works at run time: the window re-applies strata,
                                 bars and holders on that news (S01a).
Hub.start()                      (added) run by Core's starter list, NS.onStart: with the hub on from the last
                                 session, calls NS.WikiView.register(). No game event is asked for.

Hub.SIZE = { w = 1200, h = 740, bar = 38, strip = 28, side = 410, rows = 6, rowsWant = 9, mapKeep = 580,
             mapMin = 220, leftMin = 528 }
                                 (2026-12-14, after the owner saw the hub in game; ten numbers, no other)
                                 w, h: the mock-up's window, where the picture scenes sit; NOT the default size.
                                 bar: the top bar (was 52). strip: the one line under the map (slot mapTools).
                                 side: the side column's least. rows: the least rows of the open shelf.
                                 rowsWant: the rows the shelf has in a window tall enough. mapKeep: the map's
                                 height those extra rows never take. mapMin: the map's least height.
                                 leftMin: the map's column's least width.
                                 GONE: shelf, tabs, head, row, shelfMin, sideMax. The shelf's heights are
                                 NS.HubShelf.SIZE.tabs / .head / .row, read at every call (never copied).
Hub.SHELF_FALLBACK = { tabs = 28, head = 20, row = 22 }      only where HubShelf.lua is not loaded (the logic test)
Hub.shelfMin([opts]) -> n        the open shelf's least height: tabs + head + SIZE.rows * row (180 today)
Hub.shelfWant([opts]) -> n       its height in a window tall enough: with SIZE.rowsWant rows (246 today)
Hub.DEFAULT = { w = 1440, map = 652, share = 0.88 }       no height is written down
Hub.defaultSize(screenW, screenH, minW, minH) -> w, h
                                 the size of a window nobody resized: 1440 wide, and as tall as the bar, a map
                                 652 high (978 x 652), the strip and a shelf of nine rows need: 1440 x 966 with
                                 the shelf's sizes of today (worked out from NS.HubShelf.SIZE at the call). Never
                                 more than 88% of the screen either way, never under the window's least. A screen
                                 that cannot be read: that size uncut.
Hub.EDGE = 1                     (added) the window's own border; the mock-up's boxes lie inside it (1198 x 738)
Hub.MAP_RATIO = 3 / 2            a zone map's width over height when the caller names no other
Hub.FIT = "whole"                (added) "whole" | "tall" | "fill". Since 2026-12-14 the map's column has the
                                 picture's own shape, so all three give the same boxes (below).

Hub.rects(w, h [, opts]) -> { bar, map, tools, shelf, side, shelfShut, fit, spare, rows, rest }
                                 each rectangle from the window's top left, y downwards, readable both ways:
                                 r.x, r.y, r.w, r.h and r[1] .. r[4].
                                 tools: the strip under the map (slot mapTools). rows: the whole rows the open
                                 shelf has room for (0 when shut). spare: what the side column has over its least.
                                 opts.shelfShut = true   the shelf folded: its box is its tab strip ALONE, the
                                                         map takes the height it can use and THE COLUMNS MOVE;
                                                         height the map cannot use is in no box: `rest` (the
                                                         window's own ground under the tab strip; 0 when open)
                                 opts.fit                "whole" | "tall" | "fill" (else Hub.FIT)
                                 opts.ratio              the map's own width over height (else 3 / 2)
                                 opts.shelf              { tabs, head, row } (else NS.HubShelf.SIZE)
                                 shelfShut and fit in the answer say what was used.

Hub.mapFit(w, h [, ratio [, how]]) -> rectangle
                                 the map's picture in a box of w x h, from the box's own top left.
                                 ratio = the map's own width over height; 3 / 2 is only the default. S01a passes
                                 what our map says. how (else Hub.FIT): "fill" = the box filled, the picture
                                 larger than the box and cut (x or y negative); anything else = the WHOLE picture
                                 inside the box, centred, the rest dark bands.

Hub.slot(def) -> true | false, why      registers one of the five parts (3.3.2). The same key again replaces it.
Hub.slots() -> { bar =, shelf =, side =, sidePage =, mapTools = }      a copy; a key nobody registered is nil
Hub.SLOTS = { "bar", "shelf", "side", "sidePage", "mapTools" }

Hub.host([t]) -> host | nil      Window.lua hands these in at build (S01a); logic never reaches the window any
                                 other way. A table sets it, false forgets it, nothing only asks:
                                 { state = st, env = fn() -> env, view = fn() -> key, showView = fn(key),
                                   openZone = fn(zoneKey, at), show = fn(), shown = fn() -> bool, dirty = fn(slotKey) }
                                 There is no "close" in it on purpose. A drawing file closes the window with
                                 NS.Window.toggle(false) and toggles full screen with NS.Window.setFull().

Hub.go(kind, id, variant, tab) -> ok
                                 THE one way to move. kind "hub" (or none) = the map. Anything else = a wiki page
                                 (Wiki.open). Shows the window. ok = the window shows it. False: the kind is no
                                 string, Wiki refused it, or the window did not take the view (it refused it, or
                                 there is no window). In the last case THE HISTORY HAS MOVED all the same (nothing
                                 is rolled back), listeners are told, and Hub.log.last ends ": the window did not
                                 show it".
Hub.back() / Hub.forward() -> true when it moved          Hub.canBack() / Hub.canForward()
Hub.where() -> "hub" | "page" | "view"
                                 "hub" when host.view() == "zone"; "page" when it is "wiki"; else "view"
                                 (All quests, At my level, Search. Settings is a popup, not a view).
                                 With no window to ask, the history's current entry says.

Hub.showOnMap(spec) -> ok, why
    spec = { zone = "m1422",      the zone key (required)
             map  = 1422,         the map number (optional; passed on so the place is checked against that map)
             x = 43.5, y = 69.2,  optional, 0 to 100, the data's units
             floor = nil | n, label = nil | "Sorrow Hill" }
    Hub on:  ok = host.openZone(spec.zone, { x = spec.x, y = spec.y, map = spec.map }); if ok then Hub.go("hub").
    Hub off: the same host.openZone call alone.
    Not ok (no map of ours for that place): returns false, "no map of ours for <label>". The CALLER says it in chat.
    No game call.

Hub.select(row) / Hub.selected() the shelf row the player picked (3.3.4's row). nil clears. Tells "pick".
Hub.tab() / Hub.setTab(key)      the shelf's chosen tab, kept for the session; "take" first. Tells "tab" when it
                                 changed. setTab takes any string (the model falls back to "take" for one it
                                 does not know).
Hub.listen(fn)                   fn(why): "where" | "pick" | "tab". A failing listener is caught (NS.caught).
                                 Any file may listen, a file that is no slot too (S13's map layer listens for
                                 "pick"); a SLOT needs no listener to repaint (host.dirty reaches it).
                                 On its own news Hub.lua also calls host.dirty, AFTER the listeners (the window
                                 re-applies its layout in its listener, then its slots are marked):
                                   "where" -> bar, side     "pick" -> shelf, side, mapTools     "tab" -> shelf
                                 EXCEPT (S11) when the move switched the view of a window shown before and after
                                 (map <-> page): host.showView has then painted every part it shows, so the first
                                 round of that "where" marks nothing (Hub.followPainted says so). Before, the bar was
                                 painted twice in one frame on every such move. A host's showView that switches the
                                 view of a shown window MUST paint what it shows (the real window does).
Hub.followPainted                (added, S11) true when the last follow of the history was such a switch
Hub.zoneStep(key [, from]) -> ok (added, S11 fix round) the player moved the map to another zone: one "hub" entry
                                 with that zone is put on the history (see "One history"); the window's state
                                 listener calls it, nothing else need
Hub.DIRTY                        (added) that table: { where = { "bar", "side" }, pick = { "shelf", "side",
                                 "mapTools" }, tab = { "shelf" } }. "side" is the side rectangle, whichever of the
                                 three things it holds (3.3.2).
Hub.reset()                      (added) forgets the pick and the tab (tests)
Hub.log = { goes, shows, last }  (added) what happened last, in words (a status command may print it)
```

The caller of `Hub.showOnMap` resolves the zone first: `local id, key = WikiMap.resolve(spec)` (TWO values, not a
table). `Win.openZone(key, at)` answers false when we have no zone record for the key. `<label>` in the refusal is
`spec.label`, else `spec.name` (the zone's own name, which `WikiMap.target` hands in), else the zone key, else
"that place". `spec.floor` is not acted on (the Floor button in the strip under the map chooses it).

**News a listener raises.** A listener that moves the hub from inside its news (it calls `Hub.go`, `Hub.setTab`...)
does not re-enter: its news is told once the round it was raised in is over, at most `Hub.TELL_ROUNDS` (8) rounds,
then one caught line and the news stops. `host.dirty` that raises is caught and the other slots are still told.

### The layout arithmetic (2026-12-14: the map as large as the window allows, nothing of ours on it)

The owner, in game, 2026-12-14: "the map itself is smaller ... We do have some extra space on the sides here";
"Having buttons on top of the map as well is an issue ... we need to find a way to make the map a little bigger".

Top to bottom at the left: the map, the strip of one line (`tools`), the shelf. At the right: the side column.

- **Nine rows when the window is tall enough, six the floor** (the owner on the rows, 2026-12-14: "I'd like to see
  a lot more at a time"). The shelf has nine rows (28 + 20 + 9 x 22 = 246 at `NS.HubShelf.SIZE` today) and the map
  the height the bar (38), the strip (28) and those rows leave, while that leaves the map `mapKeep` (580) or more:
  a window about 900 high and up. Under that the map keeps 580 and the SHELF gives its rows, down to six (180); under
  that again (about 828 high) the shelf keeps its six rows and the map gets smaller. As a window grows TALLER,
  neither the map nor the shelf ever shrinks. As it grows WIDER the map never shrinks, but the shelf can: where the
  side column's least was stopping the map, more width lets the map take height the shelf had over its wanted rows
  (940 x 640: 220, seven rows; 950 x 640: 213; 1000 x 640: 180, six rows). It never goes under the rows the rule gives it.
- **The map's column is exactly as wide as the whole picture is at that height**: no dark band. The width that is
  left is the side column's (`spare` says how much over 410). A builder of the side column must not count on a width.
- **The side column never gets less than 410.** When that stops the map (a tall, narrow window), the map is as tall
  as the picture is at that width and the spare height is the shelf's (more rows).
- **The one case with a band:** a picture narrower than `leftMin` (528: what the smallest window leaves beside the
  side column, so the shelf and the strip are never narrower than before). The column keeps 528 and the whole
  picture is centred in it. That is a window under about 600 high, or a map much taller than wide.
- **The open shelf's box ends at the window's inner bottom edge** (`shelf.y + shelf.h == h - 1`), as the side
  column does: nothing is cut by the window.
- **Shut shelf: its tab strip alone, never an empty box** (review of 2026-12-14, Must fix 1). The shelf's box is
  28 high (its tab strip) at every size and sits right under the strip. The map takes the height that frees, up to
  what the side column's least (410) lets it have. Height the map cannot use is in NO box: the answer's `rest`, the
  window's own ground under the tab strip (nothing is drawn there; `shelf.y + shelf.h + rest == h - 1`). `rest` is 0
  where the window is wide enough for the map to take all the height (1900 x 1000: map 1356 x 904).

| Window, shelf folded | Map (open) | Tab strip | Ground under it (`rest`) |
|---|---|---|---|
| 1440 x 966 (the default) | 1028 x 685 (978 x 652) | 28 | 185 |
| 1200 x 740 | 788 x 525 (738 x 492) | 28 | 119 |
| 940 x 560 | 528 x 352 (468 x 312) | 28 | 112 |
| 1900 x 1000 | 1356 x 904 (1029 x 686) | 28 | 0 |

| Window | Map | Strip | Shelf | Side |
|---|---|---|---|---|
| 1440 x 966 (the default on a large screen) | 978 x 652 | 978 x 28 | 978 x 246, 9 rows | 460 x 926 |
| 1440 x 900 | 879 x 586 | 879 x 28 | 879 x 246, 9 rows | 559 x 860 |
| 1440 x 860 | 870 x 580 | 870 x 28 | 870 x 212, 7 rows | 568 x 820 |
| 1200 x 740 (the mock-up's; the old default) | 738 x 492 | 738 x 28 | 738 x 180, 6 rows | 460 x 700 |
| 940 x 560 (the smallest) | 468 x 312 in a box of 528 (30 dark each side) | 528 x 28 | 528 x 180, 6 rows | 410 x 520 |
| 1500 x 1300 (tall and narrow) | 1088 x 725 | 1088 x 28 | 1088 x 507, 20 rows | 410 x 1260 |
| 3440 x 1440 | 1689 x 1126 | 1689 x 28 | 1689 x 246, 9 rows | 1749 x 1400 |
| 2108 x 1168 (full screen on 2140 x 1200) | 1281 x 854 | 1281 x 28 | 1281 x 246, 9 rows | 825 x 1128 |

**The side column has no cap.** It is what the map's column leaves: 460 at the default and at 1200 x 740, 410 at the
smallest. A cap (400, say) would not give a larger map: wherever the side is over 410 it is the HEIGHT that stops
the map (the shelf's rows), and a wider column for the same height would only be a dark band beside the picture.

Before 2026-12-14, at 1200 x 740: the picture 636 x 424 in a box of 788 (a band of 76 each side), bar 52, shelf 262.

**The window's size** (`Window.lua`, `Win.sizeBounds`). The saved table `candleWin` gets `w`, `h` ONLY when the
player lets go of the resize corner; moving the window saves `x`, `y` alone. So: no `w`, `h` saved = nobody resized
it = the hub's default (`Hub.defaultSize`); a size that was dragged is kept, cut to the screen when larger. A
player who dragged the corner to exactly 1200 x 740 keeps that. A saved place that would put the larger window
partly off the screen is moved onto it when shown (the saved place is not rewritten). The hub off: 1100 x 660 as
before, nothing changed. Full screen: unchanged.

### The three fits (history)

`Hub.FIT`, `opts.fit` and `Hub.mapFit`'s `how` stay, and "fill" still means "the box filled, the picture cut", but
the box now has the picture's shape, so the three differ only where a box cannot (the band case above). The owner's
question D5 (how the map sits) is answered by what he said in game: the whole zone, as large as the window allows.

## One history, one listener

It is `Wiki.lua`'s stack. The map is an entry in it, the page kind `"hub"` **with the zone's key as its id**
(`Wiki.open("hub", "m1422")`), registered by `Hub.lua` with
`Wiki.register("hub", { section = "map", title = "Map", build = function() return { title = "Map" } end })`.
`Wiki.lua` is not edited. The kind is registered with the hub off too; then it is a harmless one-line page nobody
links to. **The map is one entry PER ZONE STEP (S11 fix round, review MF5; the plan's "ONE entry, whatever zone it
shows" is withdrawn):** Back after a zone change returns to the zone before.

```
A "hub" entry is pushed (Hub.zoneStep, called by Window.lua's state listener) when, with the hub on and the map
shown, the zone changes by the PLAYER: State's setZone "pick" (a crumb, the zone list, Win.openZone, "Show on
map"), "map" (a click on the map) or "open" (a quest opened in another zone): `st.zoneHow`, a field State.lua now
keeps. NOT when the map follows the character ("follow"), and not while Hub.lua itself follows an entry.
Hub.go("hub") with no id means the map as it is now: id = the zone shown.
Hub.go(page) from the map pushes "hub" + the zone shown first, unless the current entry says just that (the map
followed the character since: Back from the page returns to where the map was, not where it once was).
Following a "hub" entry (Back, Forward, the listener) puts the map on its zone first (st:setZone(id, "pick")),
which is no step of its own. An entry with no id (older code) shows the map as it is.
```

```
ONE listener, in Hub.lua (S00), active only while Hub.on():
  on Wiki's news "page":  kind "hub"  -> host.showView("zone")
                          any other   -> host.showView("wiki")
WikiView.lua only paints. Window.lua only offers host.showView.
The history gets a "hub" entry only from Hub.go("hub"), Hub.showOnMap, and Hub.go(page) when it leaves the map
(the window shown on its zone view and the current entry not "hub": the map is pushed first, so Back from that
page returns to the map). Nothing is pushed when the window closes or when another view shows. WikiView's
onHide pushes nothing.
Back on a "view": host.showView of the history's current entry ("zone" for kind "hub", else "wiki").
  It does not move the history. st:back() is not used: it only closes the open quest.
```

- Forward is dark on a "view".
- Out of step (the window was put on the map over a page that is still the current entry, as M closing and M
  opening fresh does): Back shows that page again and the history does not move. A row pressed there instead
  pushes the map first, then the page.
- A link on a page calls `Wiki.open` itself, not `Hub.go`: that is why the listener exists. It asks
  `host.showView` whether the window is shown or not (today's `Win.showView` opens a closed window on the view),
  so a `Wiki.open` from a timer would open the window by itself; every caller today is a click.
- **With the hub off** `Hub.go("hub")` is the window's zone view shown (false when the window refuses), nothing put
  on the history; `Hub.go(page)` is `NS.Compendium.open` (else `Wiki.open`); Back and Forward are Wiki's own; the
  listener does nothing; no `host.dirty` on Wiki's news.
- **Before a host is handed in** (S01a does that) `Hub.lua` looks three calls up on `NS.Window`: `openZone`,
  `showView`, `toggle(true)` for show; and the view from `NS.Window.state.view`. This is what lets "Show on map"
  (S23) work in wave 0. Once a host is handed in, only the host is used.
- **What the hub remembers** when you leave it and come back: the chosen tab, the chip, which cards and groups are
  folded. **What it forgets:** the quest or monster open at the side, the search text, an open menu.
- **When the pick is cleared** (S11 fix round, review MF3; S25 and S13 build on this sentence): `Hub.selected()`
  becomes nil (`Hub.select(nil)`, so "pick" is told) when, with the hub's layout applied, a quest is opened at the
  side, or the zone the window's state shows changes FROM ONE KNOWN ZONE TO ANOTHER (the first news after the
  window is built only records the zone: no clear, no history step; review S25 MF2) (any way: a crumb, the map, the zone list, "Show on map", Back
  to another zone, the map following the character); nothing else clears it (a tab change, the log's news, a page
  and Back to the same zone keep it). Window.lua's state listener does it; the slots it marks are painted once, with
  the state's own news, in the same paint (a pick cleared never paints a part twice in one frame).
- Three things the mock-up does not draw: Back and Forward stay as two small chips left of the crumbs
  (ASSUMPTION); the zone changes by a click on the map (S22) and by the crumbs' small arrows (S12); **every model
  carries an `empty` line** and every drawing slice has an `-empty` scene and hands its words back.
- One top bar, one height: 38 everywhere (52 until 2026-12-14; `Hub.SIZE.bar`, and `HubBar.SIZE.h` says the same).

## 3.3.2 A slot

```
NS.Hub.slot{
  key    = "bar" | "shelf" | "side" | "sidePage" | "mapTools",
  build  = function(parent, host) return frame end,    once; parent is the window's holder for that rectangle
  layout = function(frame, w, h) end,                   on every size change
  paint  = function(frame, scopes, env) end,            scopes is State's set (nil = everything)
  hide   = function(frame) end,                         optional
}
```

`Hub.slot` refuses a table without one of the five keys or without `build` (`false, why`); what is not a function
among the others is left out.

Which scopes repaint which slot (State's names, `State.lua`):

| Slot | Repaints on State's scopes | And on the hub's own news (through `host.dirty`) |
|---|---|---|
| bar | `chrome`, `view`, `find`, `map` (the zone changed: the crumbs) | `where` |
| shelf | `map`, `list`, `box` (the open quest's row is outlined) | `pick`, `tab` |
| side, sidePage | `list`, `box` | `where`, `pick` |
| mapTools | `chrome`, `marks` | `pick` |

A slot does not add a `Hub.listen` of its own to repaint: `host.dirty` already reaches it.

`hide` is called when the window hides, and when the slot's rectangle is given to something else (the side column
to a quest's page; every hub slot but the bar to a wiki page).

**What the side rectangle holds** (S01a decides, in this order; one thing at a time):

1. the quest's page, when a quest is open (`st.open`): `Panel` in its box-only form, as `Win.paintOtherView` does today;
2. slot `sidePage`, when `Hub.selected()` is a row of kind `creature` and that slot is registered (S25);
3. else slot `side` (the cards).

Opening a quest clears the pick: S01a calls `NS.Hub.select(nil)` when the state opens a quest. Picking a monster
closes an open quest: S04's press on a monster row is `host.state:back()` (it only closes the quest) and then
`Hub.select(row)`. So S25 fills its slot and needs no line in `Window.lua`. The rectangle is `Hub.rects().side`
(410 at the mock-up's size, far wider on a very wide window); S01a sets the width from the rectangle in hub mode.

What a row click does:

| Row | Click | Stays on the hub? |
|---|---|---|
| a quest (both quest tabs), a card's name | `host.state:openQuest(id)`: the quest at the side; the row outlined gold | yes |
| a monster | `Hub.select(row)`: the monster at the side (S25), its places on the map (S13) | yes |
| an NPC, a place | `Hub.go(row.link...)`: its wiki page | no |
| an item, a profession line | ASSUMPTION (the spec's open point 9): its wiki page | no |
| a gathering line | ASSUMPTION: first its nodes on our map (`Hub.select`); its NAME is the link to the page | yes |
| a map mark | what a mark does in Candle's window today (tooltip, click opens the quest at the side) | yes |

Name no function `click` (rule 6 of `tests/lua/noauto_test.lua`): call a row's handler `onRow`, `pick`, `press`.

## 3.3.3 The top bar's model (`HubBarData.model(host) -> table`)

```
{ where = "hub" | "page" | "view",
  canBack = true, canForward = false,
  crumbs = {                                   the last one is where you are
    { text = "World",              link = { kind = "places" } },
    { text = "Eastern Kingdoms",   link = { kind = "place", id = 1415 }, menu = "continents" },
    { text = "Western Plaguelands", zone = "m1422",                       menu = "zones" },
  },
  about = { label = "About this zone", link = { kind = "place", id = 1422 } },   on the hub only
  map   = { label = "Map" },                                                      on a page only
  hint  = "Search for anything: a creature, an item, a quest, a place",
}
HubBarData.menu(crumb) -> { { text, zone = key | link = {...}, cur = bool } }      the sibling list (S12)
```

On a page the crumbs are `Wiki.breadcrumb()` unchanged. On the hub they come from the zone's map parents
(`WikiMap.crumbs(id)`). A crumb whose place we cannot open is drawn as plain text, not a link.

**The crumbs' small arrows.** S02 draws a small arrow after each crumb that has `menu`. It does nothing until S12
gives it a list.

**The search box on the hub commits on Enter only** (typing must not take the map away):

```
NS.Panel.searchBox(parent, host.state, { name = "KoboldsCandleHubSearch", commit = "enter", hint = model.hint, width = ... })
    opts.commit = "enter": typing commits nothing (no timer; the typed text waits in the box object's .pending);
    Enter commits what the box holds. In Panel.lua since 2026-12-13; without the option the box is unchanged
    (tests/lua/hubsearch_mock.lua). opts.name exists already: the hub's box needs its own.
NS.HubBar.onText(fn)     fn(text, userInput) on every change of the box's text (S14 listens; nothing else does).
                         userInput is the game's OnTextChanged second argument: true only for the player's own
                         keys. HubBar.sync() and the state's search text change the box too (userInput false):
                         a suggestions list must not open on those.
NS.Window.liftSearchBox(box, on) -> lifted   (S11 fix round, review MF4; Window.lua) box = the bar's edit box
                         (HubBar.built().box); on = true while a popup of the box's own is open (S14's list), false
                         when it closes. The catcher and every popup are one strata above the window, so no frame
                         level can keep a child of the window above them: on puts the box at the popups' strata
                         (Win.strataNow()'s second), Win.LIFT_LEVEL (10) above the catcher's level (its popups are
                         at + 4), so the player keeps typing with the list open and a click in the box is not
                         "outside". Win.restrata lifts it again when the strata changes (the game's map shown or
                         hidden). off puts back the strata and level the box had before, exactly. One box at a
                         time; the window's closing puts a lifted box back. (HubSuggest.LIFT = "liftSearchBox".)
Escape in the box        with S14's list open closes the list, the box keeps the keyboard and its text; a second
                         Escape is the box's own (the keyboard back to the game). HubBar.build wraps the box's
                         OnEscapePressed to ask NS.HubSuggest.escape() first (S14's line, added by S11's fix round).
                         The window's Escape order (notes/hub-open-close.md) is unchanged: the box answers first.
NS.HubBar.sync()         writes the state's search text into the box. S01b calls it from the window's OnHide,
                         as the old box's sync() is called there today.
```

Left to right: flame (Home), Back, Forward, crumbs, the search box, then "About this zone" on the hub or "Map" on
a page, then Close. On the hub the search box takes all the spare width; on a page it is 230 wide at the right.
The addon's name is not in the bar. ASSUMPTION: a small Settings chip sits left of Close (in D2's batch).

Built (S02, `notes/hub-bar.md`): the model above with its crumbs, `about`, `map` and `hint`; `HubBar.onText` and
`HubBar.sync`. On the hub a crumb is our map at that level when the map can show it (`zone`), else that place's page
(`link`: from Durotar, "Kalimdor" opens its page in the window). Built 2026-12-14 (S12, `notes/hub-bar.md`, its S12
section): a crumb's small arrow opens a list of places (`HubBar.menuPress`), a pick changes the zone the whole
window shows (a history step through `Hub.zoneStep`). A menu line is `{ head = true, text }` or carries
`key, kind, cur, zone | link`; crumbs carry `level, cont, key, here, page`; the popup's kind is "crumbs". Calls:
`HubBar.menuOpen / menuClose / menuShown / menuPick / menuScroll / menuPlace / menuFollow / menuFrame / menuBox /
menuRows / menuThumb / menuView / menuLog`, `HubBarData.narrow / first / count / forget`.

```
HubBarData.trail(key, env, host) -> crumbs   the crumbs of a zone key (on the hub): World, the continent, the zone, each
                                             { text, zone = key | link = { kind, id }, map, menu, open, current }
HubBarData.mapCan(key, host, env) -> bool   our map can show that zone key (host.canOpenZone when the host gives
                                             it, else a zone record of ours): the crumb is then `zone`, else `link`
HubBar.menuPress(crumb, arrowButton)         S12's: a crumb's small arrow takes the mouse only while HubBar.menuPress
                                             exists when the bar is built or painted (EnableMouse is set then, the
                                             review read only the build's line); its click reads HubBar.menuPress at
                                             the click. S12 adds it to HubBar.lua itself.
```

## 3.3.4 The shelf's model (`HubShelfData.model(state, env, tabKey) -> table`)

```
{ zone = "m1422", map = 1422,
  tab  = "take",
  tabs = {                                     a list the data gives (HubShelfData.TABS): an outdoor zone has
                                               these eight, in this order; S26 adds a Bosses tab for a dungeon.
                                               The drawing draws any number on ONE line (below).
    { key = "take",  label = "You can take",    n = 14,  ready = true },
    { key = "have",  label = "Quests you have", n = 7,   ready = true },
    { key = "mob",   label = "Monsters",        n = nil, ready = false },   n = nil while still counting
    { key = "npc",   label = "NPCs" ... }, { key = "item", label = "Items" ... }, { key = "gath", label = "Gathering" ... },
    { key = "prof",  label = "Professions" ... }, { key = "place", label = "Places" ... },
  },
  columns = { ... },                           WikiList columns for this tab (WikiList.lua's column shape)
  rows    = { row, ... },
  ready   = true,
  wait    = nil | "Reading this zone's creatures...",
  empty   = "Nothing to take in this zone.",
  note    = nil | "+250 more than the map can show",
  showing = nil | { label = "Mulgris Deepriver" },     a giver's mark was clicked on the map (below)
}
row = { id = 12345, kind = "quest" | "creature" | "item" | "node" | "recipe" | "place",
        link = { kind = "quest", id = 12345 },       the page a click on the name opens (WikiPage's link shape)
        at   = nil | { zone = "m1422", points = { { x, y }, ... } },   what "pick this row" shows on the map
        tone = nil | "red",                           Professions: not owned, or skill too low
        ... the tab's own column fields, below ... }
`kind` "creature" is also a Professions row for a trainer and an Items row for a vendor (`vendor = true`, the zone
job's). A quest row's `xpText` is the XP cell ready to draw ("1,234 xp", "~ 1,234 xp", "reputation", ""). An NPC
row's `where` is the quest hub at its first spawn. Monsters are in level then name order, NPCs in name order. A
take row's `where` is its hub's name; an unnamed hub ("near <its main giver>") on that giver's own row gives way to
the giver's own place name, else nothing (S11).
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
HubShelfData.givesRep(q) -> bool   (S11) the quest record gives reputation (a gain): the reading behind "reputation";
                                   HubCardsData uses it for the cards' `reputation` field
HubShelfData.NEAR = "near "        (S11) an unnamed hub's name (Model.hubs); a take row's Where never repeats its From
```

While a dungeon is on the map, the model may begin with a ninth tab, `{ key = "boss", label = "Bosses" }` (S26).

**The row fields and the column keys** (S03 and S08 fill them; S04 draws them; neither waits for the other):

```
A column is a WikiList column: { key, title, kind, width | min, flex, align, sortable = false }.
The drawing reads a cell through WikiList.cell(column, row), plus these agreed row fields:
  row.name    the first text
  row.mark    nil | "take" | "turnin" | "progress"            Skin's mark names (Skin.MARK_ATLAS; quest tabs)
  row.colour  nil | "yellow" | "orange" | "blue" | "green" | "grey" | "red"    a Skin.colour key; tints mark and name
  row.chain   nil | { at = 1, of = 5 }                        drawn as the boxed "1/5"
Column keys, in order:
  take   mark, name, chain, level, from, where, xp, money
  have   mark, name, chain, level, needs, next, xp, money
  mob    WPl.CREATURE_COLUMNS as they are (WikiPlace.lua)
  npc    WPl.PEOPLE_COLUMNS as they are. No "For you" column.
  item   name, type, source, sell
  gath   name, type, needs, where
  prof   prof, what, name, level, owned, from
  place  name, type, what
  boss   name, where, quests            (S26)
Column kinds, by key:
  mark "icon" (from row.mark and row.colour)      name "link"
  chain "chip" (row.chain = { at, of }; a NEW kind S04 adds to WikiList.lua)
  level, xp "number"      money, sell "money"      every other key "text"
xp and money are numbers (money and sell in copper). Text that may be cut is cut by the column's width, never by
the model. sortable = false on every hub column in the first build (the mock-up sorts nothing).
```

`mob` and `npc` hand out `WikiPlace`'s OWN two column tables (the same tables, which sort by default): S03 copies
them before it sets `sortable = false` on them.

Column titles (the mock-up's): take "(mark), Quest, Chain, Level, From, Where, XP, Gold"; have "(mark), Quest,
Chain, Level, Still needs, Where next, XP, Gold"; item "Item, Kind, Comes from, Sells for"; gath "What, Kind,
Needs, Where"; prof "Profession, What is here, Name, Level, Owned, From"; place "Place, Kind, What is there".
"Worth a kill" and "Worth" are left out (the owner, 2026-12-11: nothing farming related now).

**Where each tab's rows come from:**

| Tab | Rows come from | Ready today? |
|---|---|---|
| take | `View.rows`, section `take` (below) | yes |
| have | `View.rows`, section `log`, ready first; objectives from `Box.lua` | yes |
| mob | `PD.scan(map)` (`WikiPlaceData.lua`) | yes, in slices |
| npc | `PD.scan`, `WPl.roleWords` | yes, in slices |
| item | no reader per zone exists: `HubZoneJob` (S08). "Sells for" is the vendor price | no |
| gath | `WPl.gatherGroups(map)` (Herbs, Ore, Fishing). "Needs" only where the data has a skill | yes |
| prof | no reader per zone exists: `HubZoneJob` (S08) | no |
| place | `WPl.partsRows`, `PD.doors(map)`, `PD.towns`, `PD.flights` | yes |

```
Rows come from NS.View.rows(state.zone, env, {}): the sections by key
  log, elsewhere, take, unsure, notyet, other (View.SECTIONS: six).
take  = section "take".                    have = section "log" (ready first: Panel.logSplit).
cards: ready / todo from section "log" split by Panel.logSplit; "else" from section "elsewhere",
       grouped with Panel.groups. held and cap from Panel.logCount(env).
Never Panel.items: it is the old list's display list (folds, search text, filters).
The hub ignores state.find, state.folded and the filter bar.
```

**The one filter the shelf honours: a giver's mark clicked on the map.** That sets the state's marker filter
(`state.filter`; `state:filterIds(env)` answers the quests). While it is set, the take and have tabs keep only
those quests and the model carries `showing = { label = "<the giver's name>" }`; S13 draws it as the line
"Showing: ... · show all" over the table, and "show all" is `host.state:filterMarker(nil)`. Until S13 the filter
still narrows the rows; it clears when the zone changes, as today.

Two rules: **a quest's name is tagged against the other quests of ITS LIST only** (S11 fix round, review MF1; the
CLAUDE.md rule's "`Model.distinct` for a list"): `HubShelfData.listNames(ids, env [, from])` over the ids a list
shows (the take tab, the have tab, and the cards with the "elsewhere" rows of the side column, each on its own), so
a quest alone with its name in its list is bare, and two of one name in one list are never both bare. A quest row
and a card carry `name` (base and tag, "Locked Away (once)"), `base` ("Locked Away"), `tag` ("once" | nil) and, on
the shelf, `tagFull`. On the take tab the tag drops its "from <giver>" part when the From column shows that giver
(`from`), unless nothing else would be left of the tag; `tagFull` keeps it for a shelf that dropped the From column.
Rows the eye reads alike (name and From) get the whole tag, then the quest's number. The shelf's rows for mob, npc,
gath and place are the same rows the zone's wiki page lists (`WPl.zoneModel`), so the shelf and the page can never
disagree.

The quest name's cell (S11 fix round, review MF2): the base name is cut by the game when it must be, the tag after it
NEVER (WikiList's new column field `tail = fn(row, dropped)`: a second font string anchored to the text's measured
edge, the client's measure of both). A take row's Where is its hub's name; "near <its own giver>" gives way to the
giver's own place, then to the nearest NAMED hub of the zone ("near The Bulwark", review SF1), else nothing.

The tab strip (S11 fix round, review SF2) is ONE line, always: the gaps narrow from `HubShelf.SIZE.padX` (11) to
`padMin` (5); what still does not fit goes behind a "More" button at the strip's right end (a popup through
`NS.Window.popup`, kind "shelfMore", one box a tab: `HubShelf.pressMore(frame)`); the chosen tab is always on the
strip. `HubShelf.view(frame).tabs[i].shown` / `.behindMore`, `.more = { x, w, n }`, `.pad`.

A tab reads "You can take 7" (name, a space, the number of rows). Rows are 22 high, the header 20 (`HubShelf.SIZE`).

Built (S03, 2026-12-13, not seen in game): take, have, mob, npc, gath, place from the readers above, Items and
Professions from `HubZoneJob` once its job is ready (`wait` "Working out this zone's items..." until then). Every
tab's `n` is filled by `step()` after the shown tab is ready; `n = nil` only while that work runs. The take tab
follows `Model.notInGameHidden` alone, as the map's marks do. A zone the Compendium hides: every tab empty,
`empty = "Not known to be in WoW Forever."`. `note` (Items) is the zone job's line under the list ("+465 world
drops"), or "Items: no data yet" / "Recipes: no data yet" when the job could not read them. Places lists no place
the Compendium leaves out (`WikiPlace.partsRows`) and one row a name. Details: `notes/hub-shelf-data.md`.
The quest tabs' widths (S11, to the mock-up's at 788): Quest 180 (flex 1.5), Chain 46, Level 50, From 110 (0.7) or
Still needs 110 (0.7), Where 90 (0.5) or Where next 90 (0.5), XP 72, Gold 64.

**The zone job** (`HubZoneJob.lua`, S08; every field at the file's head and in `notes/hub-zone-job.md`):
`HubZoneJob.start(map) -> job { map, ready, done, total, items, all, note, cut, profs, missing, step() -> more, cancel() }`.
It keeps two zones; a second start for the same zone answers the kept job, finished or not; a third zone forgets the
oldest (an unfinished one is cancelled: `step()` false, `ready` false; call `start` again). `done` / `total` are
creatures read of the zone's creatures. `missing` is nil, or why items and recipes could not be read (the Compendium
part absent or of another build): the job is then ready with trainers and nodes only. Read the lists when `ready`.
`HubZoneJob.apply(job, env)` sets `tone`, `owned` and `have` on the prof rows in place (call it once the job is ready
and again when the env changes). A step stops after `SLICE_MS` by SearchView's clock (`SV.realClock`) unless
`HubZoneJob.setClock(fn | false)` says otherwise; nobody has to hand a clock in.
`all`, every item row: { id, kind = "item", link = { kind = "item", id }, name, type, source, sell, noSale, mark,
  quality, count, droppers, sellers, best, world, zones, chance, chanceMark, from = { { npc, name, how, chance, mark } } }
  sell in copper; nil with noSale = true when the game buys it for nothing (draw "no sale"). mark is "~" when every
  line behind the row is the original game's, and source then writes "~ " before each such part ("drops from 31
  creatures here; ~ sold by 2 vendors here"). chance only when one creature drops it.
`items` = `HubZoneJob.cut(job, HubZoneJob.CUT)`, `note` its one line under the list. Cuts: "all", "A", "B", "C", "D"
  (notes/hub-zone-job.md); the owner chooses; "D" today: the drops of this zone (common or better, no world drop,
  5 % or more), then one row a vendor, note "+465 world drops". A vendor row: { id = npc, kind = "creature",
  vendor = true, link = { kind = "creature", id = npc }, name, type (its title, else "Vendor"), source ("sells 81
  things"), goods, mark, sell = nil }: drawn as an item row (the name opens the creature's page, "Sells for" empty).
`profs`, the shelf's "prof" rows, one of three kinds:
  recipe  { id = recipe item, kind = "recipe", link = { kind = "item", id }, prof, profId, what = "Recipe sold" |
            "Recipe that drops", name, level, levelText, spell, mark, from, count, owned, tone, have }
  node    { id = object, kind = "node", link = { kind = "profession", id = profId, variant = "nodes@<map>" }, prof,
            profId, what = "Herb node" | "Ore node", name, level, levelMark, levelText ("~ 150"), count, from, tone, have }
  trainer { id = npc, kind = "creature", link = { kind = "creature", id }, prof, profId, what = "Trainer", name,
            level = nil, recipes, upTo, from (its nearest named place; nil when none is known: "no data yet"), tone, have }
  The level column draws levelText (never the bare number: the "~" lives there). A recipe line's from carries "~ "
  when its mark is "~". owned: true "Yes", false "No", nil "no data yet" on a recipe line and empty on the others (no
  env tells it today). tone "red": the profession lacking (every line, trainers too) or its skill under level
  (recipe and node lines). have: the character's skill in that profession (nil when the env does not say).
Stub: never ready, 0 of 0, both lists empty, step() false.

## 3.3.5 The cards' model (`HubCardsData.model(state, env) -> table`)

```
{ title = "Your quests",
  held = 7, cap = 40 | nil,                     cap only as env.logCap reports it; nil when the client does not say
  count = "7 of 40 in your log" | "7 in your log" | "7+ of 40 in your log" | nil,   nil when the log is not read
  known = true | false,                         false: the log was not read (env.log nil, or env.logKnown false:
                                                another character's env)
  partial = true | nil,                         the game says more are held than were read ("+")
  chip = "all" | "done" | "todo",
  chips = { { key = "all", label = "All", n }, { key = "done", label = "Done", n }, { key = "todo", label = "To do", n } },
  allFolded = false,                            true when there is a card and every card shown is folded: "Open all"
  empty = "...",                                what the column says when groups is empty (ours until the owner reads them)
  groups = {                                    only groups that hold something, in this order:
    { key = "goals", title = "Goals", n, folded, rows = { goal row, ... } },          chip "all" only
    { key = "ready", title = "Ready to hand in", n, tone = "good", folded, cards = { card, ... } },
    { key = "todo",  title = "Still to do here", n, folded, cards = { card, ... } },
    { key = "else",  title = "In your log, elsewhere", n, ready, folded, rows = { else row, ... },   chip "all" only
                     zones = { { key, name, zone, n, ready, rows = { else row, ... } }, ... } } } }
                                                rows is the flat list; zones the same rows cut by zone (Panel.groups)
card = { key = "card:<id>", quest, name (View's list name: same-named quests carry their tag), level,
         mark = "turnin" | "progress",                                   Skin.MARK_ATLAS's names, as a shelf row
         colour = "yellow" | "orange" | "blue" | "green" | "grey" | "red",   the name's colour, a Skin.colour key
         markColour,                                                     the "!" / "?" colour (Panel.iconColour)
         done, failed = true | nil, folded, tracked = true | false | nil,   nil: tracking not known, draw no state
         chain = nil | { at, of },
         xp (number) | nil, xpEst = true | nil,
         xpText = nil | "2,800 xp" | "~2,800 xp",                        DRAW THIS: the "~" is already in it when the
                                                                         number is an estimate (not seen in Forever)
         money (copper) | nil,
         reputation = true | nil,                                        (S11) no experience but reputation: the
                                                                         shelf's reading (HubShelfData.givesRep);
                                                                         HubCards writes "reputation" (dim) there
         listed = nil | "<zone name>",                                   a quest of another zone shown here
         unknown = true | nil,                                           Candle has no data: the game's name only
         handIn = nil | { who, link = nil | { kind = "creature", id }, place = nil | "<hub or zone name>",
                          at = nil | { zone, x, y, map } },              x, y: 0 to 100, as Hub.showOnMap takes them
         objectives = { { text, count = nil | "14 / 15" | "? / 5" | "2 in bags", have, need, done,
                          place = nil | { text, at = nil | { zone, x, y, map } } }, ... } }
else row = { key = "row:<id>", quest, name, zone (the zone's name), zoneKey, level, mark, colour, markColour, done,
             failed, tracked, unknown, xp, xpEst, xpText, money, chain, reputation }
goal row = { key = "goal:<id>", quest, name, level, line, zoneKey, mark (any View mark), colour,
             missing = true | nil, notInGame = nil | "<label>" }
             every key is unique in the model: a held goal is a goal row AND its card or else row
HubCardsData.setChip(key) -> ok          HubCardsData.chip() -> key
HubCardsData.fold(questId [, on]) -> ok, folded               on = nil toggles
HubCardsData.foldGroup(key [, on]) -> ok, folded              key "goals" | "ready" | "todo" | "else"
HubCardsData.foldAll(on) -> ok                                on = false opens every card; else folds every card
                                                              (sticky: a quest taken after it arrives folded)
HubCardsData.reset()   forgets the chip and the folds (tests)      HubCardsData.forget()   drops the objective places
```

Rows come from `View.rows(state.zone, env, {})`: "ready" and "todo" are section "log" cut by `Panel.logSplit`,
"else" is section "elsewhere" (`Panel.groups` for `zones`); `held` and `cap` from `Panel.logCount(env)`. Never
`Panel.items`; `state.find`, `state.folded`, the marker filter and the filter bar are not read, so the old list's
fold of "elsewhere" never empties the group. Every held quest is exactly one card or one else row. Goals are the
player's own list (`Panel.goalRows`) and are not counted in the chips.

The chips (the picture's reading, part 12): All = every held quest; Done = the ready cards of this zone; To do =
the cards still to do here. Under Done only "Ready to hand in", under To do only "Still to do here"; "elsewhere"
and the goals only under All.

A click on a card's name is `host.state:openQuest(id)`: the quest page takes the column (3.3.2). The model carries
no function; the card carries no Share or Abandon, and `HubCards.lua` never names `NS.Game`. The track tick box
(D2, line 21) reads `tracked` and calls `NS.Panel.rowClick`. The drawing keys its frames by `key`.

`handIn` names who takes the quest back and where: on the map shown when that person stands there, else their
first spawn on their own map (`at.zone` is then that map's zone). A ready card whose hand-in our data lacks
carries `handIn = nil` and no line at all (never "Hand-in place not known"). `handIn` is given on every card; the
drawing shows it on ready cards only, and lists objectives on the others only. A card has no "x of y done" line of
its own (the owner's word).

The chip and the folds live in `HubCardsData.lua`'s locals for the session: they survive leaving the hub and a
zone change, not a /reload or a new login (ASSUMPTION; S16 saves them). `notes/hub-cards-data.md` has the details.
Not seen in game.

## 3.3.6 The wiki view (`WikiView.lua`) and the facade

```
NS.WikiView.register() -> true    registers the view, once (a second call does nothing and answers true):
                                    NS.Window.view{ key = "wiki", title = "Compendium", bar = false,
                                                    build, layout, paint, onShow, onHide }
NS.WikiView.registered            (added) true after that
NS.WikiView.page                  the WikiPage component
NS.WikiView.view                  { shown, page, tree, treeShown, treeFirst, treeVisible, treeMax, shut, noTree,
                                    crumbs, back, forward }  what the last paint drew
NS.WikiView.built                 the view's frames
NS.WikiView.repaint(why)          Wiki's news while the view shows: the page and tree drawn again (called by the
                                    Compendium's own listener; WikiView.lua listens to nothing) -> true when it drew
NS.WikiView.shown(), .itemArrived(), .scrollTree(rows), .treeVisible(), .chooseGlyphs()

WikiView.lua does NOT call NS.Window.view at load. It registers the view the first time Hub.on() is true:
Hub.lua calls NS.WikiView.register() from Hub.set(true), from a starter (NS.onStart) when the setting is on,
and again just before it shows the wiki view, until register() has answered true once.
With the hub off, Win.views() and the old bar are exactly as today.
```

`register()` MUST answer true once the view is in: `Hub.lua` asks again on every page move until it does. `bar =
false` is a seam of S01a's (`Win.addView` gives such a view no chip, hub on or off). `WikiView.lua` only paints;
its `onHide` pushes nothing on the history. Built (S07, `notes/hub-wiki-view.md`): `register()` answers true and
`Hub.go(page)` shows the page in the window (`tests/lua/hubjoin_mock.lua`: "About this zone", a crumb's page, Back).

`Compendium.lua`, when `Hub.on()` (S07): `Comp.open` = `Hub.go`; `Comp.toggle(show)` shows or hides the one window;
`Comp.shown()` = window shown and `Hub.where() == "page"`; `Comp.frame()` = `NS.Window.frame()`; `Comp.built.page`
= `NS.WikiView.page`; `Comp.view` = `NS.WikiView.view` (S07 also fills `.crumbs`, `.back = Hub.canBack()`,
`.forward = Hub.canForward()`); `Comp.search(text)` = the window's search view with that text; `Comp.map()` =
`Hub.go("hub")`; `Comp.onKey`, `Comp.keys` unchanged in meaning; `Comp.itemArrived` and the Compendium's own
listener on Wiki's news repaint `NS.WikiView.page`.

Settled by S07 and S01a (the review's S12): with the hub on the Compendium's own listener only calls
`WikiView.repaint` (the old frame never opens; `Comp.hideOld` puts one left open away); a page-to-page move is drawn
by that repaint; `Hub.set(false)` on a page moves the window to its map (`Win.applyHub`, with `Hub.leaveWiki` as a
net); the map's entry is never drawn as a page, and "Map" is the tree's first line (`Comp.map()`).

## 3.3.7 The window's seams (S01a, then S01b)

The details are `notes/hub-seams.md` (S01a: the layout) and `notes/hub-open-close.md` (S01b: opening, closing,
Escape, the keyboard). What the parts and the hub may count on, in `Window.lua` (`NS.Window` = `Win`):

```
Win.hubOn() / Win.hubShown()         the switch / the layout applied now (a closed window applies it at its next open)
Win.applyHub([o])                    the layout applied or undone at once; run on the hub's "where" news
Win.hubCommand(word)                 /candle hub on | off  (it lives in WindowEntry.lua)
Win.hubRects(w, h)                   Hub.rects with our map's own shape (Win.mapRatio); Win.view.hubRects the last
Win.SLOT_SCOPES                      State's scopes that repaint each slot (3.3.2's table)
Win.slotDirty(key)                   the host's dirty: the slot marked and, when shown, painted at once ("side" marks
                                     side and sidePage); closed, only marked (the next open paints it)
Win.hideSlots(why)                   every holder hidden, every slot's hide called: from the window's OnHide (S01b)
Win.hubHolder(key)                   a slot's holder frame         Win.sideHolds() -> "panel" | "sidePage" | "side" | false
Win.restrata(o [, force])            HIGH with the game's map closed, DIALOG while it is shown behind ours (popups and
Win.strataNow()                      the catcher one step above); run on open, on the game's map shown / hidden, on
                                     the layout applied
Win.marksMenu(show [, anchor [, onClose [, up]]])   the Marks menu hung from the caller's button (S09's);
                                     up = true: it opens UPWARD (its bottom right on the button's top right)
Win.sizeBounds() -> w, h, minW, minH, maxW, maxH     the window's default and limits (hub on: Hub.defaultSize, the
                                     screen as the most; hub off: as before)
Win.floorTip() -> rows               the Floor button's tooltip        Win.view.floor = { floor, of, label } | nil
Win.placeCoords()                    the coordinates' text, in Win.view.coords.text (the status line is hidden)
Win.mapFoot() -> { note, key, noteShown, keyShown, noteText, keyText, marksLevel, canvasLevel, hub } | nil
                                     the map's own foot texts. With the hub on they are children of a frame that is
                                     never shown (built().hub.quiet): they draw nowhere, and the strip says their
                                     words (noteText, keyText). The old Zoom and Floor chips over the map are hidden.
Win.openZone(key [, at]) -> ok       our map on that zone (opens a closed window); closes the window's own popups first
Win.popup(frame [, onClose]), Win.popupClose(frame), Win.popupShown()   the one popup way
Win.toggle([show]), Win.setFull([on]), Win.frame(), Win.built(), Win.currentView(), Win.showView(key)
Win.escape(how)                      the Escape order (S01b): an edit box answers it itself, then a popup, then the window
Win.onKey(frame, key), Win.takeKeys([o]), Win.keyLog
                                     the key frame: a small child of the window, shown (keyboard taken, every key
                                     passed on first) only while the game's map is shown behind ours, out of combat,
                                     after SetPropagateKeyboardInput(true) ran without an error; only Escape is kept
Win.TAKE_KEYS = true                 false switches the key frame off (Escape then closes ours and the game's map)
Win.liftSearchBox(box, on), Win.LIFT_LEVEL   the search box over the catcher (3.3.3)
The state listener                   clears the pick (see "When the pick is cleared") and calls Hub.zoneStep on the
                                     player's zone change; while it does, Win.slotDirty only marks: one paint after
Win.hubLines()                       /candle view's hub lines (/candle view hub)
```

The window's `OnHide` (the closing list, S01b) calls `Win.hideSlots("closed")`, `NS.HubBar.sync()`,
`NS.WikiPage.tipHide()` and hides the key frame. While the window is closed no hub part paints
(`tests/lua/hubjoin_mock.lua` counts it) and no hub `OnUpdate` does work.

## What the built parts expose (beyond their slot)

```
HubBar      built() -> its parts; view (what the last paint drew: where, back, forward, about, map, crumbs, paints);
            pressCrumb(c); action(m); onText(fn); sync(); menuPress (nil until S12); SIZE, CROSS_SOFT, SEP, NAME
HubShelf    press(frame, row [, part]); pressTab(frame, key); view(frame) (tabs, list, tab, ready, message,
            repaints, frames); shut() / setShut(on) / onShut(fn); foldButton(frame); isPicked(o, row); WAIT, EMPTY, DROP
HubCards    create(parent, host [, opts]) -> view; viewOf(frame); rewardText(e); xpWords(e); money(c); num(n);
            countText(held, cap); WORDS, SIZE, TRACK_BOX (the track tick box, D2)
HubMapTools foot(); notes(); parts(root) (its o.how = { legend, coords, note, measured }: what the strip shows);
            pressMarks / pressZoom / pressFull / pressFloor (o); refresh(o); setCoords, setNotes; LEGEND, NOTE_MIN
            (GONE with the strip, 2026-12-14: bands, INSET, o.inL / o.inR, the lifts)
HubShelfData, HubCardsData, HubZoneJob, HubBarData: above (3.3.3 to 3.3.5)
```

## Who calls whom

| Caller | Calls | When |
|---|---|---|
| `Core.lua`'s starter list | `Hub.start` | once, after every file, the saved table there |
| `Window.lua` (S01a) | `Hub.host{...}`, `Hub.slots()`, `Hub.rects`, `Hub.mapFit`, `Hub.listen`, `Hub.select(nil)` on a quest opened; each slot's `build`, `layout`, `paint`, `hide` | at build; on a size change; on State's scopes and on `dirty` |
| `WindowEntry.lua` (S01a) | `Hub.set` | `/candle hub on / off` |
| `Hub.lua` | `host.showView`, `host.openZone`, `host.show`, `host.shown`, `host.view`, `host.dirty`; `Wiki.open / back / forward / current`; `NS.WikiView.register`; with the hub off `NS.Compendium.open` | on a move; on its own news |
| a slot's drawing file | `Hub.slot{...}` at load; `Hub.go`, `Hub.back`, `Hub.forward`, `Hub.select`, `Hub.setTab`, `Hub.showOnMap`; `host.state:openQuest`; its own `...Data.model` | on a click; in `paint` |
| `WikiMap.lua` (S23) | `Hub.showOnMap{ zone, map, x, y, label }` | "Show on map" |
| `Compendium.lua` (S07) | `Hub.go`, `Hub.where`, `Hub.canBack`, `Hub.canForward` | the facade, hub on |
| a link on a page (`WikiPage`) | `Wiki.open` (not `Hub.go`) | the one listener follows it |

## The colours (`Skin.lua`, the base palette only)

`Skin.C.hub*` are the roles of the spec's part 15. Thirteen are the Compendium frame's own tables under a hub name
(`hubWin`, `hubBar`, `hubPanel`, `hubPanel2`, `hubLine`, `hubLine2`, `hubGold`, `hubTitle`, `hubText`, `hubDim`,
`hubFaint`, `hubFrame`, `hubWell`); the rest are new: `hubYellow`, `hubOrange`, `hubBlue`, `hubGreen`, `hubRed`,
`hubPurple`, `hubXp`, `hubQ1`, `hubQ2`, `hubShade`, `hubAccent`, `hubOnAccent`, `hubChip`, `hubZebra`, `hubCard`,
`hubTrack`, `hubLegend`, `hubLegendText`. The see-through ones have their alpha in `Skin.HUB_ALPHA` under the same
name. A quest row's own colour is `Skin.colour(row.colour)` (the game's difficulty colours first), not these.
No font role is added.

## Picture scenes

A hub slice puts its scenes in its own file, `tests/lua/hub_<key>_scenes.lua`. The fifteen keys
(`Scenes.HUB_FILES`): `bar` (S02, then S12), `cards` (S06), `dungeon` (S26), `mapclick` (S22), `maptools` (S09),
`marksmenu` (S24), `picks` (S13), `quest` (S15), `seam` (S01a, S01b), `shelf` (S04), `showonmap` (S23),
`sidepage` (S25), `suggest` (S14), `whole` (S11: `hub-a` and its kin, `notes/hub-join.md`), `wiki` (S07).

`tests/lua/picture_scenes.lua` ends with `Scenes.loadHub()`, which runs every such file of its folder that exists,
in name order (the folder's listing, and the fixed list where a listing cannot be had). A file is a chunk called
with the `Scenes` table; it either calls `Scenes.add(name, what, fn)` itself or returns a function that is then
called with `Scenes`. A missing file is nothing.

**A broken file fails the picture test.** A file that does not compile or raises, and a scene name used twice (the
first stays), each cost a line on stderr, an entry in `Scenes.hubErrors`, and a scene of its own,
`hub-scenes-error-<n>`, that fails when it is run. `tests/py/test_picture.py` runs every listed scene, so it goes
red; `tests/lua/hub_test.lua` also requires the real folder to have no error and no scene name twice.

**Every hub scene sets its own screen before it boots:** `o.screen = Scenes.HUB_SCREEN` (1360 x 880 at scale 1: the
mock-up picture's size, one unit a pixel). `hub_0.png` has the window at 80, 60 (`Scenes.HUB_AT`).

The helpers a scene file may use: `Scenes.boot`, `Scenes.character`, `Scenes.openWindow`, `Scenes.wholeBoot`,
`Scenes.wikiBox` (a centred box in the old palette), `Scenes.openCompendium`, `Scenes.realPage`, and
`Scenes.hubBox(NS, key [, name])`: a stand-alone box for `key` = "bar" | "map" | "shelf" | "side", placed where
that part sits in `hub_0.png` and painted `Skin.C.hubWin`; it answers the box and its rectangle. The boxes are
`Hub.rects(1200, 740)` moved by 80, 60, so they lie inside the window's 1 px border: bar at 81, 61 and 1198 wide,
map 738 x 492 at 81, 99, shelf 738 x 180 at 81, 619, side 460 x 700 at 819, 99 (since 2026-12-14; before: map at
81, 113, shelf at 81, 537, side at 869, 113).

## Tests

- `tests/lua/hub_test.lua` (no client, no frame): the rectangles at every size, the three fits, the five slots, the
  host, the history and its journeys, the window refusing, `host.dirty`, a listener that moves the hub, the hub
  off, "Show on map", the late wiki view and what `Hub.lua` registers at load, the pick and the tab, the stubs and
  their contract names and column kinds, the colour tokens, the scene loader.
- `tests/lua/toc_mock.lua`: the 13 files' order, each sets its table at load, the hub off, no "wiki" view; and the
  journey with the whole addon and the real window: on, a page, the map, Back, off.
- `tests/lua/hubsearch_mock.lua`: `Panel.searchBox` with `commit = "enter"`, and the box without it unchanged.
- Each part's own: `hubbar_mock`, `hubbar_test`, `hubshelf_mock`, `hubshelf_test`, `hubcards_mock`, `hubcards_test`,
  `hubzonejob_test`, `hubmaptools_mock`, `hubseam_mock`, `hubopen_mock`, `wikiview_mock` (their notes: `hub-*.md`).
- `tests/lua/hubjoin_mock.lua` (S11): every part joined with the real data, hub on: open, the crumbs, the counts
  with no click, each tab, a row and a card pressed, a crumb, a zone change (the shelf's rows the new zone's) and an
  objective's progress counted per part (never twice in one frame, never while closed), the pick cleared by a zone
  change and a card press, Back walking the zones, the search box lifted over the catcher, "About this zone" and
  Back, a link page to page, "Show on map", a dungeon (opened on and picked), the game's map behind ours, Escape, a
  search, off and on again; no error kept anywhere (NS.caught, a slot's record, the window's paint error, a chat
  line); the time to the first full paint on The Barrens and Orgrimmar. `notes/hub-join.md`. (The ticket calls it
  `hub_whole_mock.lua`; the coordinator's brief named it `hubjoin_mock.lua`.)

## Additions to the plan's contract, and assumptions

- Added by S00: `Hub.start`, `Hub.reset`, `Hub.EDGE`, `Hub.FIT`, `Hub.DIRTY`, `Hub.SLOTS`, `Hub.TELL_ROUNDS`,
  `Hub.log`, `Hub.NO_MAP`, `Hub.host(false)`, `rects`' `fit`, `ratio` and `spare`, `mapFit`'s `how`, `STUB`,
  `HubShelfData.KEYS` / `.columns`, `HubCardsData.EMPTY`, the `NS.Window` fall back before a host exists,
  `Scenes.HUB_SCREEN`, `Scenes.HUB_AT`, `Scenes.hubBox`.
- Added 2026-12-14 (the map made larger): `Hub.SIZE.strip` / `.rows` / `.rowsWant` / `.mapKeep` / `.leftMin`,
  `Hub.SHELF_FALLBACK`, `Hub.shelfMin`, `Hub.shelfWant`, `Hub.DEFAULT` (`w`, `map`, `share`), `Hub.defaultSize`, `rects`' `tools` and `rows` and `opts.shelf`; in the window
  `Win.sizeBounds`, `Win.floorTip`, `Win.view.floor.label`, `Win.marksMenu`'s `up`, `Win.mapFoot`'s `noteText` /
  `keyText`, `built().hub.quiet`. Removed: `Hub.SIZE.shelf` / `.tabs` / `.head` / `.row` / `.shelfMin` / `.sideMax`.
- ASSUMPTION: a tall window gives the spare height to the shelf; a wide one gives the spare width to the side
  column (both above). The owner has seen neither.
- ASSUMPTION: 88% of the screen and 1440 x 966 as the default; nine rows wanted, six the least, the map's 580 kept.
  Not seen in game.
- ASSUMPTION: `Hub.go` does not roll the history back when the window refuses the view; it answers false.
- ASSUMPTION: the listener asks `host.showView` whether the window is shown or not.
- `shelfShut`: `rects` honours the flag; folded, the columns move (the map grows) and the shelf is its tab strip
  with the window's plain ground under it where the map cannot use the height: the owner has not seen it.
- "hub" already means a quest giver's cluster elsewhere in Candle (`Model.lua`, `Filters.lua`, `CandleMap.lua`):
  not this hub.
