# The wiki pages as a view of Candle's window (slice S07, ticket M1-066, 2026-12-13)

**Not seen in game.** Built and tested off-game only.

With the hub on (`NS.Hub.on()`), every way into a wiki page (`/candle wiki`, a link on a page, a search result,
Home's doors, the Compendium button) shows the page inside Candle's window, on its view `"wiki"`, with the Browse
tree at its left. The Compendium's own frame (`Compendium.lua`'s `build()`) never shows. With the hub off nothing
changes: the old frame, its tests and its 89 `compendium-*` scenes are as before.

## Files

| File | What |
|---|---|
| `KoboldsCandle/WikiView.lua` | the view: the tree (lifted from `Compendium.lua`), the page (`WikiPage.create`), `register()` |
| `KoboldsCandle/Compendium.lua` | the facade: the first lines of each public function answer for the window when the hub is on |
| `tests/lua/wikiview_mock.lua` | the hub off and on, the whole addon in `.toc` order |
| `tests/lua/hub_wiki_scenes.lua` | `hub-page-creature`, `-item`, `-zone`, `-home`, `-tree-shut`, `-back` |
| `tests/lua/wiki_test.lua` | one block more: with the hub off the facade answers the old frame |

## How it hangs together

- `WikiView.register()` is called by `Hub.lua` only (from `Hub.set(true)`, its starter, and before it first shows
  the view). Never at load. It registers `NS.Window.view{ key = "wiki", title = "Compendium", order = 500,
  bar = false, build, layout, paint, onShow, onHide }` and answers true; asked again it answers true and does nothing.
- **It listens to nothing.** Two things move it:
  - the window: `layout` on a size change, `paint` on State's news (cheap when nothing changed: the page is
    drawn again only when `Wiki.model()` is another table);
  - the Compendium's own listener on Wiki's news, which with the hub on calls `WikiView.repaint(why)` and nothing
    else (it never shows the old frame, never switches the view). A page-to-page move keeps the view key, so the
    window repaints nothing by itself: this is what draws it.
- `Hub.lua`'s one listener switches the view (map or page). `onHide` pushes nothing on the history.
- **Scroll.** Only the page drawn last keeps its scroll: drawn again as the same history entry (kind, id, variant,
  tab), it keeps its scroll and its lists' state (`WikiPage:Show(m, true)`): data filled in, Back from the map, "Show
  on map" then Back. Any other page, Back to an older page included, starts at the top, as in the old frame (there is
  no scroll kept per history entry).
- An item's data that arrives while the view is hidden is not lost: the next render lays the page out once
  (`WikiView.log.late`).
- The map's entry (`"hub"`) is never drawn as a page (no empty "Map" page).
- The tree: 200 wide, "Map" its first line (`Wiki.SECTIONS`; its click is `Comp.map()`, the hub's map), shut to a
  26 strip; Home and the map have none (`WikiView.NO_TREE`). The shut state is `Wiki.treeShut()`, shared with the
  old frame.
- The page's machinery runs as before: its `OnUpdate` pump (its frame is inside the view's, so it pauses while the
  view is hidden), the wheel, links (`Wiki.open`, followed by the hub's listener), the small map
  (`WikiMap.thumb`), the item tooltip card (`Comp.itemArrived` -> `WikiView.itemArrived`).

## The facade (hub on)

| Name | Answers |
|---|---|
| `Comp.open(...)` | `Hub.go(...)` |
| `Comp.toggle(true)` | the page the player left (the history's last page that is not the map), else Home |
| `Comp.toggle(false)` | closes the window, only while it shows a page |
| `Comp.shown()` | window shown and `Hub.where() == "page"` |
| `Comp.frame()` | `NS.Window.frame()` (the plan's 3.3.6) |
| `Comp.built` | `WikiView.built` (`.page` is `WikiView.page`) |
| `Comp.view` | `WikiView.view`, its `crumbs`, `back`, `forward` filled at each read |
| `Comp.search(text)` | the window's search view; nothing is closed |
| `Comp.map()` | `Hub.go("hub")`; nothing steps aside |
| `Comp.paint`, `scrollTree`, `treeVisible`, `chooseGlyphs`, `itemArrived` | the view's |
| `Comp.hideOld()` (new) | hides the old frame if it was open when the hub went on; called at every way in |

`Comp.view` and `Comp.built` are answered through the table's `__index`, never stored, so the old frame's own code
(which writes into `Comp.view`) is untouched. The facade counts the hub as on only once the wiki view is registered
with the window (`Comp.hubOn()`); a view the window refused leaves the old frame working. With the hub on,
`Comp.onKey` passes every key on (its Escape would close Candle's window) and `Comp.keys` gives the old frame no
keyboard (Escape in the window is S01b's).

## The switch (`Hub.set`)

- On: the wiki view is registered and an old frame left open is hidden at once (`Comp.hideOld`).
- Off: Window.lua's own listener on "where" (`Win.applyHub`) moves a built window off a `bar = false` view to the
  map, open or closed. `Hub.set(false)` then calls `Hub.leaveWiki()`, a net that moves a window still shown on the
  wiki view to its map through `showView`; with Window.lua's line in place it does nothing. A closed window is never
  opened by it.

## Known, left to others

- `/candle wiki` (`Chat.wiki`, not this slice's file) still opens Home (M1-050's rule); Back returns. The
  Compendium button (`Comp.toggle(true)`) brings back the page left; the line handed to the merger makes
  `/candle wiki` do the same with the hub on.
- `tests/lua/wikimap_mock.lua` checks the two-windows world of slice S23 (until S07): four checks need the lines
  handed to the merger.
