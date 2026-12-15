# The one window's skeleton (slice S01a, ticket M1-060, 2026-12-13)

The seams of `KoboldsCandle/Window.lua` that the hub's parts plug into: the build plan's 3.3.7, the rows marked
S01a (`docs/work/kobolds-compendium/research/own-window/build-plan.md`). The contract of the parts themselves is
`notes/hub.md`. **Not seen in game**: nothing here has been tried in the game.

## The switch

`/candle hub on | off` (`WindowEntry.lua`, `Win.hubCommand`) calls `NS.Hub.set`. Off is the default and today's
window, frame for frame. The switch works with the window open: `Hub.set` tells "where", the window's listener
(handed in at the build with the host, `hearHub`) calls `Win.applyHub()`, which applies or undoes everything below
at once; no `/reload`. Switched while the window is closed, the next open applies it (`showWindow`).
`Win.hubShown()` is the layout applied now; `Win.hubOn()` the switch.

## What changes with the hub on

| Seam | Hub on | Hub off |
|---|---|---|
| Strata | the OLD strata (window HIGH, catcher and popups DIALOG) at all times EXCEPT while the game's own map window is shown: then the window `Win.STRATA` = DIALOG, the catcher and every popup `Win.POPUP_STRATA` = FULLSCREEN, so the window draws over the game's map (M1-069-D1, risk R1). `Win.restrata` decides, reading WorldMap.lua's `adapter.shown` behind type() and pcall; it runs when our window opens, when the game's map shows or hides (WorldMap.lua's `WM.listen` "show" / "hide", from its own HookScript: no new hook) and when the layout is applied. `Win.strataNow()` answers both; `adoptPopup` reads it, and the zone list, the key, the Marks menu and the popup open are adopted again on a change, so popups stay above the window in both states (review S01a MF2). Popups open are closed when the switch flips | `Win.OLD_STRATA` HIGH, `Win.OLD_POPUP_STRATA` DIALOG, as before |
| Resize corner | `Win.GRIP_OVER` (50) above the holders' base (the side column reaches the window's bottom right) | the window's level + 20, as before |
| Shelf folded | `Hub.rects` gets `shelfShut = HubShelf.shut()` (`Win.shelfShut`); `HubShelf.onShut` lays the hub out again at once: only the tab line, the map's box takes the room | (no shelf) |
| A zone of another shape | `paintNow` cuts the rectangles again in the same paint when the map's shape changed after the new zone showed (review S01a SF1) | (no rectangles) |
| `Win.openZone` | closes the window's own popups first (the popup open, the Marks menu, the zone list) | the same |
| Switched off on a `bar = false` view (the wiki's page) | back on the zone view | |
| Old bar, crumb line, status line | hidden (the frames `bar`, `crumb`, `statusBar`). Their contents are still painted (tests and `/candle view` read them) | shown |
| Old chips over the map | Marks, "?" and "Game's map" go with the crumb line; Zoom is kept hidden (`paintMapUi`); Full screen goes with the bar. The `mapUi` frame stays: the Floor chip and the boss list are its children | as before |
| Body | cut by `NS.Hub.rects(w, h, { ratio = our map's shape })`, `Win.hubRects`; the rectangles are put on the frames only when the size, the fit or the shape changed (`placeHub`) | anchored between the old bar and status line |
| Holders | `bar` (a child of the window, over its top; it takes the mouse and its empty band moves the window: the top bar's own frame takes none), the map's box (`mapArea` itself), `shelf`, `side` and `sidePage` (children of the body; they take the mouse and the wheel on their empty parts, so with fit C nothing reaches the map under them), `mapTools` (covers the map's box, takes no mouse). Made once, the first time the hub is on (`buildHub`). The holders that may lie over the map are at the map's chips' level + `Win.HUB_LEVEL` | hidden; each slot's `hide` called |
| Labels | a holder whose slot nobody registered says what goes there (`Win.HUB_LABEL`) | |
| Map | in its box as `NS.Hub.mapFit(box.w, box.h, ratio, rects.fit)` says, with our map's own shape (the layer of what it shows, `Win.mapRatio`). `mapUi` covers the part of the picture that shows | under the crumb line, centred, as before |
| Side rectangle | ONE of: the quest's page (`Panel`, laid out at `rects.side.w`) while a quest is open; slot `sidePage` while `Hub.selected()` is a row of kind `creature` and that slot is registered; else slot `side`. `Win.sideHolds()` says which. The panel is painted whatever the side holds (its model is the marker filter's and the tests'), shown only while it holds it | the panel, 384 wide |
| A quest opened | clears the shelf's pick (`Hub.select(nil)`, in the state's listener) | nothing |
| Other views | every hub slot but the bar gives its rectangle to the view (`hide` called); a quest beside a view is `rects.side.w` wide | as before |
| Views with `bar = false` | no chip in the old bar, hub on or off; `Win.views()` lists them with `bar = false` | the same |
| Marks menu | `Win.marksMenu(show [, anchor [, onClose]])`: hung from `anchor` when given (re-anchored only when it changes); the button's "on" look is its owner's, and `onClose(why)` is ours (an addition: the owner of the button learns when a click outside closed it) | from the old chip |
| Coordinates | `Win.placeCoords` keeps running; the text is in `NS.Window.view.coords.text` (the status line is hidden) | in the status line |
| Size | default `Hub.SIZE` 1200 x 740 when nothing is saved; no cap but the screen's size | default 1100 x 660, at most 1900 x 1300 |

### Slots

`paintSlot` builds a registered slot once into its holder (`build(holder, Hub.host())`; the frame is set to fill the
holder unless the build answered the holder itself), lays it out when its rectangle's size changed, and paints it
with State's scopes when one of its scopes (`Win.SLOT_SCOPES`, the plan's 3.3.2) changed, or with `nil` (everything)
when it was just shown, rebuilt or marked by the host's `dirty`. A slot registered anew replaces the old frame. A
build that fails is tried again on later paints, `Win.VIEW_TRIES` times, and said once.

`Win.slotDirty(key)` is the host's `dirty`: "side" marks both side slots. `Win.hideSlots(why)` hides every slot
and calls its `hide`: the window's OnHide calls it (S01b).

### One saved size (risk R23)

Both layouts read and write `settings.candleWin`. A saved width or height is read within `Win.HUB_KEEP` (8000), so
neither layout throws away a size the other allows. The hub off uses today's default for a value over its old cap
(1900 x 1300) without deleting it, so switching back on gives it back. The hub on cuts a saved size to the screen.
With nothing saved, switching on gives 1200 x 740 and off gives 1100 x 660 again.

## Very wide windows

`Hub.rects` gives the spare width of a wide window to the side column (`rects.spare`, an ASSUMPTION of S00's the
owner has not seen). At 3400 x 1300: map box 1829 x 984, its picture 1476 x 984 with a band of 176 at each side
(19%, the mock-up's own share), shelf 1829 x 262, side column 1569 wide (spare 1009). Picture `hub-seams-wide`.

## Pictures (`tests/lua/hub_seam_scenes.lua`)

Every scene sets `Scenes.HUB_SCREEN` (1360 x 880 at scale 1, the mock-up's own) and puts the window at 80, 60 by
the saved place, so `--under docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png` lays the mock-up under
it. The character and map are `candle-whole`'s (Tirisfal Glades, five quests held). Parts other slices have
registered by the time a scene runs are drawn in their holders; the rest are labelled.

| Scene | Shows |
|---|---|
| `hub-seams` | the hub at the mock-up's size, `Hub.FIT` |
| `hub-seams-fit-a`, `-fit-b`, `-fit-c` | M1-060-D1's three answers, drawn in ONE run with the same parts: the whole zone with bands of 76; the map's box as tall as the map (shelf 170); the box filled, 19% of the zone cut. The scene (not the addon) draws the zone's edge in red and a grid labelled 10 to 90 across and down on the stand-in map, and a caption under the window says what each costs. **C: at 1x the cut part cannot be dragged into view today; only zooming in reaches it** |
| `hub-seams-shut` | the shelf folded to its tab line: the map's box takes the room |
| `hub-seams-min` | 940 x 560 |
| `hub-seams-full` | full screen on the 1360 x 880 screen |
| `hub-seams-wide` | 3400 x 1300 on a 3480 x 1380 screen |
| `hub-seams-quest` | a quest's page in the side column |

## Known and left

- **The game's "are you sure" for Abandon may open under our window, and nothing names or checks it** (review
  S01a, Must fix 2). Abandon goes through the game's `StaticPopup_Show`; the game's StaticPopup frames are at
  DIALOG, so whether the box draws above ours and gets the click depends on frame levels and raising inside one
  strata. PLAN.md establishes nothing about this. The same goes for every other game box that uses StaticPopup:
  Release Spirit on death, party invites, "delete item". If the box is hidden, the hard rule's "abandon (through the
  game's own 'are you sure')" fails in the worst way: the player can't see what they are confirming. **Built
  fallback:** with the hub on, the window stays HIGH (below those boxes) except while the game's map is shown; only
  then is it DIALOG. Left: a box opened while the game's map is shown and our window over it. If that is ever seen
  hidden, the next step is to refuse the quest page's Abandon with the hub on while raised. Until the checklist
  line has been seen, the hub must not become the default.
- Option C ("fill"): the picture is laid out larger than its box and the box cuts it. CandleMap does not drag at 1x
  (its own rule, `Map.SLIP_PX`), so the cut part is reached by zooming in and dragging, not by a drag at 1x. A drag
  at 1x is a change in `CandleMap.lua`, only if the owner picks C.
- With C the map's frame reaches under the bar and the shelf; their holders are above it in level and take the
  mouse and the wheel, so the question whether a clipped child takes the mouse outside its clip no longer matters
  there. Not seen in game.
- "Game's map", Marks and "?" sat on the crumb line and go with it; nobody owns the "Game's map" chip in the hub yet
  (review S01a SF4): its new home is S02's top bar or S09's tools, to be named by the coordinator.
- `hub-seams-wide` (3400 x 1300) is far from the mock-up: the side column is 46% of the width, mostly empty. That is
  `Hub.rects`' rule (S00), a question for the owner, not an answer.
- `Win.onView` notes the zoom before the slots paint (`paintMapUi` first). `paintNow` already did so before slot
  `mapTools` paints, so on the stand-in the old order showed no lag; the order is kept as a guard.
- UI scales 0.64 and 1.0 are not tested off-game (the stand-in has no UI scale); the cap is the UIParent's size in
  its own units, as the review's Note 10 read.
- Escape, what an open shows, the closing list and the status command's hub lines: `notes/hub-open-close.md` (S01b).
- The chat copy box (`Chat.lua`, DIALOG) is not a popup of the window; it can be under our window while the window
  is raised over the game's map. Not changed here (not this slice's file): the merger raises it to
  `FULLSCREEN_DIALOG`, or to the step above `Win.strataNow()`'s window strata.
- Settings' and the table's column picker are popups (`Win.popup`): they rise with the catcher.
- `Win.paintBosses` (S26's in wave 2) still runs in the hub; its band arithmetic reads `Win.view.map.x`, which is the
  picture's place in its box.
