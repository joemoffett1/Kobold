# Kobold's Compendium: the frame (ticket M1-035, 2026-12-13)

Off-game tests and pictures only, NOT seen in game. Three new files in the `.toc` after `WikiList.lua` (a game
restart is needed):

| File | What |
|---|---|
| `KoboldsCandle/Wiki.lua` | `NS.Wiki`: logic only. The page stack, the registry of page kinds, the breadcrumb, the side tree's model, the page model's normaliser |
| `KoboldsCandle/WikiPage.lua` | `NS.WikiPage`: draws one page model on parchment. The link seam and the map seam |
| `KoboldsCandle/Compendium.lua` | `NS.Compendium`: the window. Top bar, Browse tree, the page host; the search and Map seams |

The ways in: the one "Compendium" button on the game's map (`WorldMap.lua`, `WM.wikiButton`; with the hub on it opens
Candle's window at the map shown, see "The map"), a
"Compendium" button in Candle's own window's bar (`Window.lua`, left of Full screen), and `/candle wiki` (`Chat.lua`;
the throwaway probe behind `/candle wiki probe`, M1-032, was removed on 2026-12-13: `notes/wiki-probe.md`).

## Why its own frame, not a view in Candle's window

Candle's window is the quest and map screen: its bar holds the view chips, its body the map and the list, and its
state (`State.lua`) is about zones and quests. The Compendium has another bar (crumbs, back / forward, Map), a tree and
no map. As a view it would sit under Candle's bar and title. So it is its own frame, built Window.lua's way: the kit of
`Skin.lua`, its name (`KoboldsCompendiumWindow`) in `UISpecialFrames` (Escape's fallback, below), moved by its bar, its
place saved (`settings.wikiWin` through the typed readers), every game call behind `type()` and `pcall`.

## Strata and Escape (review of M1-035, 2026-12-13)

- **Strata DIALOG, always** (`Compendium.STRATA`). The game's map window is HIGH and its pins sit at frame levels 2000+
  in HIGH, so a window of ours in HIGH can lose to a pin however it is raised; a higher strata always draws above. Not
  only when opened over the map: one rule, the same from every way in. DIALOG rather than FULLSCREEN so the game's own
  "are you sure" popups (DIALOG, toplevel) still come above it. A popup of the Compendium's own needs its catcher in
  FULLSCREEN.
- **Escape closes the Compendium first.** `UISpecialFrames` closes every listed window at once (the map and this). So
  at each open, out of combat, the window takes the keyboard (`EnableKeyboard`) with every key passed on
  (`SetPropagateKeyboardInput(true)`); its `OnKeyDown` (`Compendium.onKey`) stops Escape (not passed on) and closes the
  Compendium alone; a second Escape reaches the game and closes the map. In combat nothing is touched (passing keys on
  may be refused there): the keyboard stays off at an open in combat, and Escape goes to the game, which closes both
  (the name in `UISpecialFrames`). If the passing on raises an error the keyboard stays off (a key that stopped at the
  window would stop the character). No Blizzard frame is touched.
- Unsure until seen in game: that a keyboard frame of ours gets Escape before the game's binding; that
  `SetPropagateKeyboardInput` out of combat is never refused on Forever (a refusal that does not raise an error would
  leave keys stopping at the window while it is open: watch for W/A/S/D not moving the character with it open).

**It has no popup yet.** `NS.Window.popup` serves Candle's window only (it refuses while that window is not shown).
The first popup of the Compendium (a zone picker, a menu) needs a full-screen catcher of its own, made the same way
(`Win.adoptPopup` is the pattern), or `Win.popup` widened to take a host. That is the hard rule; do not skip it.

## Adding a page kind (what a later ticket does)

The worked pattern, with slices, hidden pages, empty blocks and tests: `notes/wiki-pages.md` (M1-039).

```lua
NS.Wiki.register("creature", {
  section = "creatures",                                   -- the side tree's section (Wiki.SECTIONS keys)
  title = function(id) return name end,                    -- optional: the title before the page is built
  crumbs = function(id) return { { "Monsters", "creatureList" } } end,   -- between the section and the page
  build = function(id, variant) return model end,          -- the page model below; runs once per visit
  children = { { title = "Monsters", kind = "creatureList" } },          -- optional lines under the section
})
NS.Wiki.open("creature", 1853)                             -- from a link, a search result, a list row
```

A section's own page is the kind of its key with no id (`Wiki.open("creatures")`): register kind `"creatures"` to
build the section's splash. A kind nobody registered opens the placeholder ("This page is not built yet."). A build
that raises opens "This page could not be drawn." (the error is kept on `model.broken` and said through `NS.caught`).
Logic files stay logic: a `build` reads the data (DB.lua, KoboldDB parts) and returns plain data; it draws nothing.

### The page model (plain data; `Wiki.normalise` makes any model safe to draw)

```lua
{ title = "Scarlet Spellbinder", tag = "Monster", sub = "Level 57 to 58 · Western Plaguelands",
  quality = nil,                              -- an item's quality: the title in its colour (WikiPage.qualityInk)
  icon = { item = 2589 },                     -- the title's icon (see Icons)
  lead = "Scarlet Spellbinder is a level 57 to 58 creature found in Western Plaguelands.",
  facts = {                                   -- lines of facts; a flat list of facts is one line
    { { "Armour", "~ 1,742" }, { "Respawn", "~ 315 s" } },
    { { label = "Zone", value = "Western Plaguelands", link = { kind = "place", id = 1422 } } },
  },
  sections = {
    { title = "Abilities", kind = "empty" },                         -- "no data yet"
    { title = "Drops", kind = "list", columns = {...}, rows = {...}, -- WikiList's columns and rows
      limit = 15, expandText = fn(total), empty = "...", link = fn(row, key) -> { kind, id } },
  Added 2026-12-13 (review of M1-039): a list section may carry `groups = { { title, sub, rows, limit } }` (one table
  under small heads, the column head once, columns not sortable; empty groups dropped; `rows` = all the groups' rows)
  and `more = { text, name, key }` (a link under the block that calls `Wiki.pick(name, key)`, e.g. "show all 108
  drops"). A page's lists are kept per section title (and group), so a block appearing above another does not hand
  it its sort or "show all". Helpers: `Wiki.mergeLines`, `Wiki.rankLess`, `Wiki.sliceSort`, `Wiki.faint`.
    { title = "Notes", kind = "text", text = "..." },
    { title = "Facts", kind = "facts", facts = { ...lines... } },
    { kind = "map", map = { zone = "Scholomance", floor = "2", x = 61.2, y = 44.8 }, height = 200,   -- the map seam
      picker = { name = "floor", label = "Floor", options = { "1", "2", "3", "4" } } },               -- any section
  },
  tabs = {                                    -- optional; the page's own sections stay above the bar
    { key = "quests", label = "Quests", count = 115, sections = { ... } },     -- sections may be fn() -> { ... }
    { key = "items", label = "Items", count = 23, sections = { ... } },
  },
  tabsAt = "body",                            -- "body" (under the lead and facts, rep_1.png) | "head" (classes_1.png)
  infobox = { title = nil, picture = { zone = "Western Plaguelands", x = 55.4, y = 34.3 },
    portrait = "Interface\\Icons\\...",     -- optional: a big icon square (a boss's)
    groups = { { title = "About", rows = { { "Level", "57 to 58" }, { "Seen in Forever", nil },
      { label = "Zone", value = "Western Plaguelands", link = { kind = "place", id = 1422 } } } } } },
  notes = { "~ the original game's number, not yet seen in WoW Forever." },   -- the footnote
}
```

- **Tabs**: the chosen tab is kept on the page's history entry (`Wiki.setTab(key)`, a tab's click; `Wiki.open(kind,
  id, variant, tab)` opens on one): back / forward and `Wiki.refresh` keep it. `build(id, variant, ctx)` gets
  `ctx.tab`; returning every tab's sections is fine (only the chosen one is drawn; a function is called only for it).
- **Links** carry `{ kind, id, variant, quality }` everywhere (facts, info box, list `link = fn(row) -> { kind, id,
  variant }`, crumbs `{ text, kind, id, variant }`, tree lines `{ title, kind, id, variant }`); a click opens
  `Wiki.open(kind, id, variant)`. A pooled link opens its current target. Added 2026-12-13 (follow-up round): a link
  may carry `tab` (`Wiki.linkOf` keeps it; the click opens `Wiki.open(kind, id, variant, tab)`: on the page shown it
  only picks the tab, no page pushed; the class page's info box). A section may carry `titleLink = { kind, id,
  variant }`: its heading's own title is the link (heading font, link ink; `view.titleLinks`; the PvP cards).
- **Icons**: a texture path or file id, `{ item = id }` (Skin.item: the icon once the client has the item; Skin.onItem
  repaints the page when it arrives), `{ spell = id }` (C_Spell.GetSpellTexture, GetSpellTexture, GetSpellInfo),
  `{ key = "class:8" }` / `"skill:164"` (Skin.resolve), `{ atlas = name }` (only when Skin.atlasOk). A fact with an
  `icon` gets a row of its own (label, icon, value); an info box row draws it before the value; `m.icon` sits before the
  title. Every lookup is guarded: none found leaves a blank square. In a list: a column with `withIcon = fn(row) -> icon`
  (or `true`: `row.icon`) gets a narrow icon column in front (files only: WikiList sets textures, not atlases).
- **Quality**: `m.quality` colours the title, `link.quality` a link, a list column's `quality = fn(row) -> q` (or
  `true`: `row.quality`) its text. The colour is Skin.qualityColour darkened (x 0.55) to read on the paper; common (1)
  is the page's ink. Assumed readable, not checked against the owner's eye.
- **Picker**: `picker = { name, label, options = { { key, label } } | { "1", "2" }, selected, onPick }` on any section,
  drawn above its block. Without `onPick` the choice is `Wiki.pick(name, key)`: kept on the history entry, handed to
  `build` as `ctx.picks[name]`, the page built again in place (as `Wiki.refresh`: scroll and lists kept).
- **Glyphs**: › « » · may be missing from the owner's replaced font. At the first paint the window measures each in
  the face it is drawn in (`WikiPage.chooseGlyphs`, once); one whose width is not above 0 becomes > << >> -. Every
  text the page draws goes through `WikiPage.safe` (data texts carry the middle dot too). Lists (WikiList) do not:
  their texts are drawn as given. Assumed: the game draws a missing letter with no width.
- **A value that is nil or ""** draws as "no data yet" in ONE style (`WikiPage.nodata()`, faint ink; the game's
  three fonts have no italic). Never write "no data yet" yourself; leave the value empty.
- Numbers may be given as numbers; they become text. Source marks (`~`, `F`, `n 120`) are part of the value text
  for now, and explained in `notes`.
- A list section is a `WikiList` in its `parchment` look, embedded (`limit` rows, then "show all N"); a repaint keeps
  its sort and its "show all" for the visit (by the list's place on the page). The wheel over a list with nothing to
  scroll scrolls the page.
- **Data that fills in later** (WikiData's slices): build the page with what is ready (a block still gathering is a
  `text` section saying so, or a list with `empty = "Gathering..."`), and when a slice lands call `NS.Wiki.refresh()`.
  The page's model is built again and the whole page repainted in place: its scroll, each list's sort and "show all"
  stay, the search box's keyboard is not touched, and a closed window is not opened. There is no per-block repaint;
  the page's regions are pooled, so a repaint is cheap. Call it at most once a frame (coalesce slices).

## The seams the probe (M1-032) and the map ticket (M1-036) decide

- **Links** (`WikiPage.LINKS = "rows"`): `WikiPage.link(parent, text, kind, id [, role])` makes each link its own
  clickable text (a button around a font string). A fact with a link leaves its fact line and gets a row of its own
  ("Zone  Western Plaguelands"); an info box value with a link is the link. If the probe shows that `|H` links in a
  font string can be clicked on Forever, set `LINKS = "inline"`: `WikiPage.linkText` then answers the coded text, the
  fact lines carry links inline, and `WikiPage.onLink(frame)` enables the frame's hyperlinks (that last part is
  written but untested in game).
- **The map** in the info box: `WikiPage.mapSlot(frame, spec)` draws the placeholder panel (the zone's name, the
  coordinates), then (M1-036) `WikiMap.thumb` lays a small map over it: a `CandleMap` of the place, its canvas taking
  no mouse, one mark at `x, y`, the name and coordinates on a band at its foot, and a button over it whose click is
  "Show on map". The call shape is unchanged: `spec = { zone (a name or a key "m<id>"), map (a map id, optional),
  label, floor, x, y (0..100) }`; it returns `{ zone, at, floor, name }` as before, plus `map` and `thumb = true` when
  a thumbnail was drawn. A spec whose place has no map id keeps the placeholder alone.
- **Search** (`Compendium.search(text)`): Enter in the top bar's box hands the text to Candle's search view
  (`NS.Window.openOn{ view = searchViewKey(), find }`) and closes the Compendium. A search result that calls
  `NS.Wiki.open` shows the Compendium again (it listens to Wiki).
- **Map** (`Compendium.map()`, the Map button and the tree's Map line): Candle's own window on its map since slice
  S23 (2026-12-13; notes/hub-showonmap.md), not the game's map. The game's map shows nothing of the Compendium's
  since slice S10 but one "Compendium" button ("The map" below).

## The map (ticket M1-036, 2026-12-13; slices S23 and S10 of the one-window plan; off-game only, NOT seen in game)

**The game's map is plain again** (slice S10, 2026-12-13). M1-036 hung the Compendium's map on the game's own map
window (the owner's rulings M1-006-D1 and D2): a strip above it (the title, the crumbs, the Compendium and Search
chips, the Herbs and Ore chips), a parchment panel under or beside it (the zone's quests, flight points, dungeons,
places; a dungeon's boss list), a border round it, numbered boss squares on a dungeon's canvas, and Herbs and Ore dots
(M1-045's map layers). The owner saw it all on 2026-12-13 and said "I still have 2 different maps" and "Yes lets go
back to our own window." All of it is gone: `WikiMap.attach`, `paint`, `soon`, `layout`, `geometry`, `under`, `more`,
the map layers (`addLayer`, `removeLayer`, `layerChanged`, `setLayer`, `layerOn`, `layerInfo`, `layerKeys`,
`layerResult`, `offUnreached`, `LAYER_CAP`), the error cap (`enabled`, `errors`, `ERR_CAP`), `SIZE`, `BARS`, `STRATA`,
`ui`, `markInfo`, `debugLine` and the hook on WorldMap.lua's `WM.listen`. The candle button and its menu went the same
day (WorldMap.lua, notes/worldmarks.md). What is left on the game's map of ours: **one "Compendium" button**
(`WM.wikiButton`, at the map's top left, its own place: `WM.BUTTON` 44, -10) and the quest marks (`WorldMarks.lua`)
and pins (`Pins.lua`), which wait for the owner's ruling (M1-080-D1).

- **The Compendium button's click** (`WM.pressCompendium`, the recommended answer of M1-069-D1): with the hub on
  (`NS.Hub.on()`), Candle's window on top at the map the game's map shows: `NS.Hub.showOnMap{ zone = "m" .. id,
  map = id }`, the id only read (`WM.adapter.mapId`); a map we have no zone record of (a continent, Deadwind Pass)
  answers false and `NS.Hub.go("hub")` opens the hub where it was. With the hub off: `NS.Compendium.toggle()`, as
  before. It closes nothing and changes nothing of the game's: the game's map stays open under our window. Nothing
  opens by itself when the game opens its map. Its tooltip says which of the two a click does. With the hub on,
  an old Compendium frame left open from before the hub went on is hidden (`NS.Compendium.hideOld`), and the click
  reaches none of the game's ways to show, hide or toggle its map (`noauto_test` rule 9: inside `WorldMap.lua` those
  names live only in `WM.openGame` and `WM.openWays`; `world_mock` records them around the clicks).
- **What WikiMap.lua still is**: the look-ups the pages and the hub use, `WikiMap.crumbs`, `kindOf`, `dungeonOf`,
  `bossesOf`, `bossNpcs`, `bossNpc`, `dungeonMaps`, `bossCreatures`, `resolve`, `target`; `WikiMap.summary(id, env)`
  as plain data (the panel's model; kept for the hub's shelf, the plan's 5.1): a zone's quest count, flight points,
  dungeons and raids whose door is on it and up to 12 places; a dungeon's or raid's WHOLE boss list, numbered in the
  game's order, the shown floor's bosses first when the floor is known (`WikiMap.dungeonOf`: the map's own zone key,
  else a member of its floor group, else a dungeon of the map's exact name), each boss a link to its **creature**
  page through the ONE resolver the dungeon pages use (`WikiMap.bossCreatures`; all 272 bosses of the 31 open
  instances resolve the same, wikiprof_test); a dungeon `Model.placeHidden` calls closed gets no boss list ("Not
  known to be in WoW Forever"); a continent: "pick a zone".
- **Show on map** (`WikiMap.show(spec)`; the small map's click; slice S23, notes/hub-showonmap.md): Candle's own
  window on the place's zone, zoomed about the spot, the spot marked by a square on our map (a layer of the window's
  layer host, `WikiMap.SPOT`). The hub when its file is loaded (`NS.Hub.showOnMap`), else `NS.Window.openZone`. A
  place with no map of ours is said in chat ("Show on map: ..."); the Compendium stays open. The hub off, the
Compendium (a window of its own) steps aside; the hub on, an old frame left open steps aside (`WikiMap.hideOld`). No game call: the game's
  map is never opened or turned (`SetMapID` and the Navigate calls are in no file: `tests/lua/noauto_test.lua` rule
  9; the owner's yes to turning it, M1-036-D1, is unused). It takes the spec alone since S10 (the second argument, a
  test's own opener that also switched a Herbs layer on, is gone). `spec.layer` (a gathering profession's nodes) is
  not acted on: the Herbs and Ore dots get their home on our own map in slice S13; until then they are drawn nowhere,
  and the profession page's map note says so (`WikiProf.mapNote`; the dots' data stays: `WikiProf.layerMarks`).
- **The small map** in a page's info box (`WikiMap.thumb`, `WikiPage.mapSlot`): unchanged; its tooltip names
  Candle's map.
- **The saved settings**: the strip, the panel and the layers saved nothing (the layers' on / off was kept for the
  session only). The candle button's place, `worldMap.bx` / `by` (`/candle map button x y`, gone), is left unread:
  `NS.DEAD_KEYS` drops top-level keys only.
- Tests: `tests/lua/wikimap_mock.lua` (the strict stand-in of the map window: no mutating call, the tables
  unchanged; nothing of WikiMap's on the game's map, one frame of ours on the window, nothing on the canvas with the
  marks off, on a zone, a dungeon and a zoom; the summary as data: the zone, the continent, the dungeon's creature
  links and floors, floor 2, a floor known only by name, the raid with no art, a closed dungeon; the thumbnail; Show
  on map every way; the Map button). `tests/lua/world_mock.lua`: the Compendium button's place, level and two clicks
  (hub on, hub off), the Marks menu in Candle's window. Picture: `python tools/picture.py gamemap-plain`.

## Rules kept

- The search box never takes the keyboard on open or on a repaint; Enter and Escape give it back; closing the window
  gives it back (`tests/lua/wiki_test.lua` counts every SetFocus: only the player's clicks).
- No text placed beside another by an estimated width: the kind tag, the crumbs, the linked fact's value and the
  group's hairline are anchored to the other text's edge; a long title is cut by the client's own measure.
- No Blizzard frame changed: the Compendium button on the game's map is a frame of ours, a child of its window.

## Tests and pictures

- `tests/lua/wiki_test.lua` (319 checks; the review's fixes: tree scroll, tabs, variants, icons, quality, picker,
  strata, Escape, glyphs, and no error caught but the tests' own): the stack, the registry, the breadcrumb, the placeholder, a broken page,
  the normaliser, the tree, the window (open, Escape, close, back / forward, crumbs, tree clicks, the strip), the page
  drawn (fact lines, "no data yet" counted, link rows, the list's show all kept over a repaint, the info box), the
  seams, the search box's keyboard rule, `/candle wiki` (the probe's words gone, its saved answers dropped), both buttons.
- `tests/lua/wiki_demo.lua`: the demo kind `"demo"` (tests and pictures only): id 1 a creature (`creatures_1.png`), 2 an
  item (`items_1.png`), 3 a class with tabs in the header (`classes_1.png`), 4 a faction with tabs in the body
  (`rep_1.png`), 5 a boss with the floor picker and a portrait (`dungeons_2.png`).
- Pictures: `python tools/picture.py compendium-demo | compendium-tree-shut | compendium-placeholder | compendium-item
  | compendium-class | compendium-faction | compendium-boss | compendium-tree-long`. The stand-in estimates Friz
  Quadrata narrower than the browser draws it, so in the pictures a kind tag can touch its title and a two-line lead
  can show one line; in game both are the client's own measure.

## Not known, to check in game

- That `SetRotation` turns the section headings' small square into a diamond (the picture tool draws it square).
- That a font string's `GetStringHeight` gives the wrapped height at once after `SetWidth` / `SetText` (the page
  stacks its blocks by it; without an answer it estimates lines).
- That the window (strata DIALOG, toplevel, raised on open) shows above the game's map and its pins.
- That Escape with the map open closes the Compendium only (see Strata and Escape).
- The wheel over the Browse tree (a row's button takes no wheel, so it reaches the tree's band: the usual way, unseen).
- Spell icons from `{ spell = id }` (which of the three calls answers on Forever) and item icons arriving late.
- The look with the owner's wider replacement font: the crumbs, the tag after the title and the tree's names.
