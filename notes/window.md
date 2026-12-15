# The rebuilt window (2026-11-18): `/candle look`

**M1-055 (2026-12-13):** removed: the icon sheet (`/candle icons`), `/candle look parts`, the saved look record (`collect.look`, written by `Skin.record`, dropped at load) and the status lines `/candle view` printed (`/candle view` alone now gives the usage; `Win.statusLines()` stays for the tests).

## 0. MAPWIN (wave B, 2026-11-20): zoom, pan, full screen, coordinates, layers, the game's map, dungeon maps

Section 14 at the end has what was built and the tests. The design, written before the code:

- **Zoom** (`CandleMap.lua`, `map.zoom` with the view's centre `map.cx`, `map.cy` in 0..1 of the map): the mouse
  wheel over the map steps through `Map.ZOOM_STEPS` = 1, 1.25, 1.6, 2, 2.5, 3.2, 4 (1 = the whole map, 4 at most),
  about the cursor: the map point under the cursor stays under it. Only a map with a picture zooms (not an empty
  state). The canvas grows (zoom x the fitted size) and moves inside the map frame, which clips it; its hit rect is
  cut (`SetHitRectInsets`) to the part that shows, so the wheel over the list scrolls the list as before and a click
  beside the map never lands on the hidden part. The centre is kept so that no blank shows past the map's edge.
- **Pan**: a left press that moves more than `Map.DRAG_PX` (4 units) before its release is a drag: while zoomed the map
  follows the cursor; at 1x it does nothing. A drag is never a click. A press that does not move is a click as today.
- **Back to 1x**: a double click on the map while zoomed (two releases within `Map.DOUBLE_CLICK` = 0.35 s and 6 units:
  the first is still a click, the second only resets), or the "Zoom 2x, reset" chip at the map's top right (shown only
  while zoomed). Changing zone (or any other map) resets the zoom, as does the zone picker.
- **What keeps its size**: every mark, badge, ring, flag, the character's arrow, the body, the window's layers: they are
  sized in units and placed at `toPixel` of the zoomed canvas, never scaled. Marks whose centre is outside the part
  shown are hidden (so they take no mouse there); a pan only shows / hides frames already placed.
- **What is recomputed when**: a zoom step re-places the frames already placed from the kept marks model (no
  `Marks.build`); the merging of marks that are close on screen is worked out again (`Marks.build` with the new merge
  distance) once the zoom has been still for `Window.ZOOM_QUIET` = 0.2 s, as `WorldMarks.lua` does for the game's map.
  A pan builds nothing and places nothing again.
- **Full screen**: "Full screen" in the bar (left of Close) fills the screen less `Window.FULL_MARGIN` (16) on each
  side; the button then reads "Restore", which goes back to the size and place saved before (`settings.candleWin.w /
  h / x / y` stay untouched while full; `candleWin.full` through `rdBool`). While full the window is not moved or sized
  by hand (the corner is hidden). The full size is worked out again at every open.
- **Coordinates** in the status line, right aligned, anchored at the line's right end (the character text ends at its
  left edge): "Cursor 45.2, 61.8   You 44.0, 60.1" (0 to 100, one decimal), the cursor's while it is over the part of
  the map shown, the character's while it stands on the map shown; read by the character's ticker (0.1 s).
- **Layers**: `NS.Window.mapLayer{ key, level, build, place, hide }` and `NS.Window.layerDirty(key)` as RULES.md's
  contract table says; the holder covers the part of the map shown (it does not grow with the zoom: a layer's frames
  keep their size), `ctx.toPixel(x, y)` (0..1) answers pixels in the holder at the zoom and pan, nil outside it.
- **The game's map**: a "Game's map" chip left of "Marks" in the breadcrumb, shown only when `NS.WorldMap.openGame`
  exists; a refusal's `why` shows in its tooltip.
- **Dungeon**: on a fresh open and on the follow after a zone change, `NS.Dungeon.here()` (when it exists and answers a
  table) puts that instance map on Candle's map (`state.instance`, `State:setInstance`), with a "Floor" chip cycling
  the floors when there is more than one; the breadcrumb's "back to <zone>" or any zone pick leaves it.
  On Forever `here()` never answers (PLAN 7): since the evening of 2026-11-20 the window draws the original
  dungeons' **own map tiles from the client's files** instead (section 16).
- `/candle window` prints the window, zoom, coordinates, layers, the game's map button and the dungeon probe.

A full rebuild after three look tests that did not converge on `notes/ui-mockups-v2.html`. New files, new visuals;
logic reused by calling it (View.lua, LookTest.lua's `Look.boxBlocks` / `Look.chainBlocks` / `Look.spots` /
`Look.env` / `Look.zone`, Model). **Nothing here has been seen in game.** Two new `.toc` files: **the game must be
restarted**, a `/reload` is not enough.

## 1. What was built

| File | What |
|---|---|
| `KoboldsCandle/Skin.lua` (new) | `NS.Skin`: colour tokens (`Skin.C`, the mockup's values), `Skin.FACES` (role -> font FILE and size: one table), `Skin.font` / `Skin.text` (SetFont by file, never a game font object), flat rects and 1 px edges, the red button and the chip (both drawn around their label: the label is placed, the button hugs it, no width estimated), `Skin.colour` (the game's `QuestDifficultyColors` when present, else ours), the icon registry and resolver (`Skin.resolve`, `Skin.mark`, `Skin.kind`, `Skin.registry`), the marks setting (`settings.candleMarks`, art / glyph), the probe list and `Skin.record` (collect.look, v = 4). |
| `KoboldsCandle/Window.lua` (new) | `NS.Window`: the window, the zone picker, the icon sheet, the commands. |
| `KoboldsCandle/KoboldsCandle.toc` | `Skin.lua`, `Window.lua` after `LookTest.lua` (38 files). |
| `tests/lua/window_mock.lua` (new) | 172 checks, below. |
| `tests/lua/toc_mock.lua` | 38 files pinned, Skin/Window order, `/candle look3 ...` for the old test, `/candle look ...`, `icons`, `marks` for the new one (265 checks). |
| `tests/lua/look_mock.lua` | **Two lines** outside the brief's list: its real-data part typed `/candle look`, which now opens the new window, so it types `/candle look3` (360 checks, unchanged otherwise). |
| `tests/lua/picture_scenes.lua` | Scenes `candle-list`, `candle-quest`, `candle-marker`, `candle-icons`, `candle-glyph`, `candle-noart`, `candle-noart-icons`; the look scenes now type `look3`. |
| `tests/lua/picture_client.lua` | `PC.CANDLE_ATLASES`: the 25 atlases of PLAN 7 the window probes (a scene removes them for the fallbacks). |
| `tools/picture.py` | Stand-in drawings for those atlases (a "!" / "?" glyph tinted by vertex colour, honouring `desat`; a padlock; symbols for dungeon, raid, PvP, group, elite; class and profession icons by atlas or file id), items at alpha 0 not drawn, console output that cannot fail on a character. |
| `tests/py/test_picture.py` | The seven scenes, each held to the whole report: no call the stand-in lacks, no text over its box, nothing outside the window or its parent, nothing of zero size, our text only in FRIZQT / ARIALN / MORPHEUS (140 checks). |

**The `/candle look` re-route** needed no change to Core.lua or LookTest.lua: Core keeps commands in a table by word,
and Window.lua (loaded after LookTest.lua) registers `look` again (replacing it) and `look3` (calling
`Look.command`). Also new: `/candle icons`, `/candle marks art|glyph`, `/candle look zone|quest|find|more|parts|print`.

### Layout (UI units)

Default 1100 x 660, min 940 x 560, resizable from the corner, movable by the bar, Escape closes, place and size
saved (`settings.candleWin = { w, h, x, y }` through `rdObj` / `rdNum`), last zone (`candleZone`, `rdStr`),
More details (`candleMore`, `rdBool`). Our own frame: panel `#2b2520`, gold 1 px edge `#7a6236`, darker bar.

1. **Bar, 46 high**: our flame (`Art\pin.tga` tinted), "Kobold's Candle" in Friz 17 gold; at the right a search box
   ("Search quests", narrow 13) and Close (red button of ours). No Map / Table / Now / Goals.
2. **Breadcrumb, 26 high, over the map only**: continent (click: up one map) › **zone** (click: the zone picker, a
   scrolling list of `Model.zoneList` grouped by `group`, continents first) · levels a to b. While the map shows
   another map the line reads "<that map> › back to <zone>".
3. **Map**: `NS.Map.create`, its giver dots, title, Up and Clear pins hidden (Up / Clear by hooking their OnShow:
   they are Candle's own frames); sized to the layer's shape, top-aligned under the breadcrumb, centred. Markers from
   `View.markers(zone, env, { merge = (22 + 2) px in map units })` on a canvas over the widget, least useful first:
   the mark icon at 22, a count anchored to its lower right; hover lists the givers and up to 12 quests (mark, level,
   tagged name); click = the list shows only that marker's quests ("Showing: <giver> and N others" + "show all"),
   one quest = its box opens. The open quest's start and end: flames with "Starts" / "Ends" from `Look.spots`.
   Under the map **one key line** of the marks (and up to four kind symbols) in use.
4. **List, 384 wide**: zone name Friz 18 gold, ONE count right-aligned ("62 for you now · 175 in the zone" =
   `info.log + info.take`, `info.total`), the chip "Show done and not for you". Sections in View's order, header in
   narrow 12 caps with its count and a rule; "In your log, elsewhere" starts folded (+ / -), per session. Rows are
   cards (fill `#3a2d1c`, edge `#4a3d2b`, hover lighter, selected `#5a431f`), 46 high, 4 apart, pooled, only whole
   visible ones drawn: mark 20 at the left (a lock's level under the padlock, red), the tagged name in Friz 15 in the
   row's colour with a fixed left edge and its right edge at the kind / chain cluster (the game cuts it), up to two
   kind icons 16, the chain part in a gold-edged box; line two narrow 12 dim (`row.line`). Tooltip: tagged name,
   level, the mark in words, each kind's text, chain name and part, objectives. Wheel scroll, a 3 px bar of ours.
   Search narrows through `opts.find`; nothing in the zone -> `Model.findQuests` under "Elsewhere" (60 at most);
   opening one moves the map to its zone.
5. **Quest box** in place of the list: Back and More details (red), the parchment sheet (`QuestBG-Parchment` when
   found, else `#dcc79d`), title Morpheus 20, tag, level line, the mark icon with its words, headers Morpheus 15,
   body Friz 13 dark ink, places on their own line under the name with "Pin on map" as a link, the chain's steps with
   each step's mark (click opens), rewards as the look test's item buttons (`LargeItemButtonTemplate` when found,
   else ours), XP icon and coins, Requirements with the tick / cross atlas (else +, x, ?). More details unfolds on
   the same sheet. Wheel scroll.
6. **Status line, 22**: "<name>, level 36 Undead Paladin". Nothing else.

Faces (`Skin.FACES`): Friz `Fonts\FRIZQT__.TTF` title 17, zone 18, names 15, body 13; narrow `Fonts\ARIALN.TTF`
line two 12, headers 12, counts 12, status 12, buttons 13; `Fonts\MORPHEUS.TTF` sheet title 20, headers 15. No game
font object anywhere in Skin.lua or Window.lua (the test greps). No text is placed by an estimated width: every
"text after text" is anchored to the other text's edge, every text that may be long has two anchors (or a width
from our own layout numbers) and is cut by the game. Heights of wrapped paragraphs on the sheet are read with
`GetStringHeight`, with a line estimate only when the client gives none (stacking only).

### Not built, or changed from the brief

- A lock's level is **under** the padlock, not beside it: beside it, the name's left edge would move by the
  number's width (estimating it is forbidden), and a fixed name column keeps rows aligned.
- The quest's places ("Starts at", "Turn in") put the place on its own line under the name (the mockup had them on
  one line: that needs a width estimate or a cut).
- Steps and the state line on the sheet wrap instead of being cut, so nothing is lost.
- Rows partly scrolled out of the list are drawn cut at the list's edge where the client has `SetClipsChildren`
  (since 2026-11-19; whole rows only until then, which left a blank band and no sign that the list was scrolled:
  the owner's Ashenvale screenshot). Without the call: whole rows only, as before.
- The zone picker has no search of its own (the window's search box finds quests, not zones).
- "Remember per session" for the folded section: kept in memory, not saved.
- Markers that merge take View's merge (single link at the marker's width); a click on a merged marker lists all its
  givers' quests.

## 2. The pictures (`tools/out/pictures/`, compared with `mock_v2_list.png` / `mock_v2_map.png`)

Every candle scene's report: **0 unresolved, 0 calls the stand-in lacks, 0 text over its box, 0 outside the parent,
0 outside the window, 0 zero size.**

| Scene | Items | Compared with the mockup |
|---|---|---|
| `candle-list` | 59 text, 124 rect, 44 texture | Same design: one warm frame with a gold edge, one 46 bar, breadcrumb, map under it, list of brown cards with a gold zone name and one count, a chip, a quiet status line. Differences by intent: no Map / Table / Now / Goals buttons, marks and chain boxes instead of XP and "Done" words. Differences not by intent: at the default 1100 x 660 the map is width-bound (714 x 476), so about 55 units of dark space stay under it with the key line at its top; the mockup's map reached the status line. |
| `candle-quest` | 53 text, 45 rect, 44 texture | Back / More details red buttons over the parchment, Morpheus title and headers, places, Pin on map links, the chain with each step's mark, Rewards below (scrolls). The map shows the flame with "Starts, ends". The mockup's "Can take" chip is an icon with words here (decided 2026-11-17). |
| `candle-marker` | 60 text, 124 rect, 44 texture | The largest marker clicked (Oran Snakewrithe, 46 quests): "Showing: Oran Snakewrithe and 1 other · show all", a gold halo under the marker. No mockup equivalent. |
| `candle-glyph` | 80 text, 124 rect, 23 texture | The same with "!" / "?" glyphs of ours; padlocks stay the atlas. |
| `candle-noart` | 82 text, 166 rect, 13 texture | Every fallback: glyphs, our drawn padlock, D / E letter badges in the key. Reads the same at a glance. |
| `candle-icons` / `candle-noart-icons` | 114 / 153 text | Marks in six colours as art and as glyph at 22, plus 16 and 32; 26 kind, class and profession cells at 16, 20, 32 with name and found / missing / file id. |

The stand-in draws the game's atlases as shapes of its own (a glyph tinted by vertex colour, a drawn padlock, symbols);
**what the game's pictures look like at row size is not known until the owner's screenshot.**

## 3. Tests

`python tools/build.py --test`: `tests: 41 passed, 0 failed, 0 skipped` (toc_mock 265, test_picture 140, noauto 39 files). `tests/lua/window_mock.lua`: 172 checks (art
found; every atlas missing; glyphs; no SetDesaturated; QuestDifficultyColors present and absent; smallest window;
search in the zone, nothing and elsewhere; marker filter and single-quest marker; folded elsewhere; quest box,
chain steps, More details, Back; the chip; icon sheet 34 entries; the saved record v = 4; `/candle look3`; no
automation call, no `goto` / `bit`, no game font object in the two files).

## 4. Assumptions not confirmed on Forever (one screenshot each)

1. The atlases `questnormal`, `questturnin`, `quest-in-progress-icon-yellow`, `quest-repeatable-available`,
   `quest-repeatable-turnin`, `questlog-questtypeicon-lock` / `-dungeon` / `-raid` / `-pvp` / `-group`,
   `QuestSharing-Padlock`, `nameplates-icon-elite-gold`, `classicon-<class>`: in the client's table, never drawn by
   us. `/candle icons` shows each found or missing.
2. `SetDesaturated(true)` then `SetVertexColor` makes the yellow art read as green, orange, grey, blue, red (the
   desaturated art may come out dark). `/candle icons`, the art block.
3. `SetTexture(<file id>)` for class and profession icons (an error falls back to a letter; a wrong id would be a
   green square that cannot be detected). `/candle icons`, the class and profession cells.
4. `QuestDifficultyColors` (trivial, standard, difficult, verydifficult) exists: recorded under `colours;difficulty`
   in `/candle look parts`; without it our grey / green / yellow / orange are used.
5. The font files take at these sizes (PLAN records the files, not the sizes); `Fonts\FRIZQT__.TTF` with "OUTLINE"
   for glyphs.
6. Sizes: bar 46, breadcrumb 26, list 384, rows 46, marker 22, kind 16, sheet padding 16, the zone picker 300 x 380.
7. `C_CurrencyInfo.GetCoinTextureString`, `LargeItemButtonTemplate` with `Icon` / `Name`, `GameTooltip:SetItemByID`
   (as the look test used them).
8. Hooking OnShow of the map widget's own Up / Clear pins buttons keeps them hidden (they are Candle's frames).
9. The Escape key closes the window through `UISpecialFrames` (name `KoboldsCandleWindow`).

## 5. What the owner should do in game

1. Copy `KoboldsCandle` to the AddOns folder (with `KoboldDB`, `KoboldDB_Quests`) and **restart the game** (two new
   files).
2. `/candle look`. **Screenshot 1**: the window as it opens.
3. Hover a row and a map marker. **Screenshot 2** (row tooltip) and **3** (marker tooltip).
4. Click a marker with several quests. **Screenshot 4**: the list filtered.
5. Click a quest of a chain, then More details and scroll. **Screenshots 5 and 6**.
6. Type part of a quest name of another zone in the search box. **Screenshot 7**.
7. `/candle icons`. **Screenshot 8** (the whole sheet): which art exists, do the tinted marks read well.
8. `/candle marks glyph`, then `/candle look`: **screenshot 9**; `/candle marks art` to go back.
9. `/candle look parts`, then `/reload` (saves `collect.look`, v = 4) for the planning session.
10. Say: does it read like the mockup; any green square; any red error text; any cut name that should not be.

## 6. Lines for the owner's files (not edited here)

PLAN.md section 7:

```
- **The window rebuilt (2026-11-18; `notes/window.md`; one Opus agent; off-game tests only, NOT seen in game)**:
  `/candle look` is a new window (`Skin.lua`, `Window.lua`, two new `.toc` files: restart the game); the third
  look test is `/candle look3`. Our own warm frame (`#2b2520`, gold edge), a 46 bar (flame, title, search, Close),
  a breadcrumb over the map (continent up one map, zone opens a zone picker, levels), the map with one marker per
  giver from `View.markers` (the game's "!" / "?" / in-progress / padlock art tinted by `SetDesaturated` +
  `SetVertexColor`, glyphs of ours with `/candle marks glyph` or when an atlas is missing, a count, a click filters
  the list), one key line, the list as cards from `View.rows` (one count, "Show done and not for you", "In your log,
  elsewhere" folded, two kind icons and the chain part per row, search with "Elsewhere"), the quest box on the
  parchment from `Look.boxBlocks`, one status line. Faces by file (Friz, Arial Narrow, Morpheus); no game font
  object, no text placed by an estimated width. `/candle icons` shows every probed picture at 16 / 20 / 32 found
  or missing and every mark in six colours as art and glyph; probes saved under `collect.look` (`v = 4`). Pictured
  off-game in seven scenes, each with a clean layout report. 41 test files pass (`window_mock.lua` new, 172 checks).
```

CHANGELOG.md `[Unreleased]`:

```
### Added
- The rebuilt window (`/candle look`): the zone's map with the game's quest marks per quest giver, the zone's quests
  as cards with kind symbols and chain parts, one count, search across zones, the quest box on parchment
  (`Skin.lua`, `Window.lua`, notes/window.md). The game must be restarted (two new files).
- `/candle icons`: every picture the window may use, found or missing; `/candle marks art | glyph`.
- Picture scenes candle-list, candle-quest, candle-marker, candle-icons, candle-glyph, candle-noart,
  candle-noart-icons; `tests/lua/window_mock.lua` (172 checks).
### Changed
- The third look test moved to `/candle look3`.
```

CLAUDE.md: "The `.toc` lists 35 files" becomes "The `.toc` lists 38 files"; after "the look test's `Kit.lua` and
`LookTest.lua`, `notes/looktest3.md`" add "(now `/candle look3`), and the rebuilt window's `Skin.lua` and
`Window.lua` (`/candle look`, `/candle icons`, `notes/window.md`)".

## 7. Follow-up (2026-11-18, after the owner saw the window in game)

Seen in game (build 70959): `/candle look` opens; map, markers, counts, list, search and the quest box draw; Morpheus,
Friz and Arial Narrow all take; the tinted "!" art reads well. The owner: "I really like the direction of this one."
Two marks did not work: the padlock art tinted by desaturate + colour is a dark blob, and
`quest-in-progress-icon-yellow` is a row of tiny dots. (After the hand-back the coordinator moved the "Starts" /
"Ends" label ABOVE its flame; kept.) Changed files only, **no new `.toc` file: `/reload` is enough.**

- **Padlock**: mark "lock" is always OUR drawn padlock in the mark's colour (map, rows, key, chain steps, the box),
  in art and glyph mode. The game's padlock is mark "lockArt", drawn only on the icon sheet ("Game padlock: not used").
- **In progress**: the "?" art (`questturnin`) at 50% alpha, tinted like the others (yellow untinted); glyph mode the
  "?" glyph at 50%. The dots art is mark "progressDots", on the icon sheet only ("Game in-progress: not used"). The
  key line and the sheet draw through the same `Skin.mark`, so they show what the map and rows show.
- **Objectives, one line each** (`View.objectives`, notes/view.md): in the quest box, under the Objective sentence, a
  tick (`common-icon-checkmark`, else a small green corner of ours) for a finished one, the count right-aligned in a
  fixed 58-unit column ("3 / 10", "2 in bags"), the name from the column's right edge (wraps; never placed by a text
  width), finished lines in dim ink. The row's hover tooltip has the same lines in place of the summary.
- **Env** (`Game.lua`, current character only): `env.objectives(id)` = `C_QuestLog.GetQuestObjectives` copied to
  plain tables `{ text, type, need, have, finished }`; `env.itemCount(id)` = `C_Item.GetItemCount`, else the global
  `GetItemCount`; which answered is kept in `NS.Game.probes` (`objectives`, `itemCount`) and saved with the skin's
  probes (`env;itemCount;...` in `/candle look parts`).
- **Refresh**: the window also repaints on `BAG_UPDATE_DELAYED` (through `NS.on`, coalesced 0.3 s, like the others).
- **Icon sheet**: 6 art rows (take, turn in, in progress = "?" at 50%, not yet = ours, then the two unused game
  pictures) and 4 glyph rows; window 1000 x 716.
- Scenes `candle-objectives` (1164 in the log: 3 / 10, 6 / 6 ticked, 1 / 4) and `candle-bags` (736 not in the log,
  two of its three items in the bags: 1 / 1 ticked twice, 0 / 1). The picture client answers `C_Item.GetItemCount`
  from `state.bags` (`state.noItemCount = true` removes it).

Scene reports (all clean: 0 unresolved, 0 missing calls, 0 over the box, 0 outside, 0 zero size):
candle-list 59 text / 156 rect / 36 texture; candle-quest 53 / 89 / 33; candle-marker 60 / 156 / 36; candle-icons
118 / 75 / 118; candle-glyph 80 / 156 / 15; candle-noart 82 / 166 / 13; candle-noart-icons 165 / 182 / 63;
candle-objectives 56 / 77 / 38; candle-bags 55 / 93 / 33. In candle-bags the browser's stand-in face for Morpheus is
wider than the stand-in's estimate, so the title shows cut at "...and the"; the layout gives it the room the estimate
says (in game the client measures). The stand-in cannot show the dots art: on the sheet it draws a hollow "?".

Tests: `tests: 41 passed, 0 failed, 0 skipped`; `view_test` 95 (15 new objective checks), `window_mock` 189 (17
new), `test_picture` 168.

Assumptions added (not confirmed on Forever): `C_Item.GetItemCount` or `GetItemCount` exists (PLAN records neither;
without them there is no bags count); `numFulfilled` / `finished` of `GetQuestObjectives` are filled for a quest in the
log (a quest not in the log counts 0 of its need until taken); the game's objective list is in the data's order when
both have as many entries (matched by position); `BAG_UPDATE_DELAYED` exists; the "?" art at 50% reads as "not
finished"; our padlock at 16 to 22 px reads as a padlock.

## 8. Later the same evening (planning session; installed; `/reload` is enough)

The owner, after seeing section 7 in game: "Can the Objectives be pushed to the left too" and "Id also like for in
progress to be ... instead of ? unless they can be turned in". This replaces what section 7 says about both:

- **In progress** is three dots of ours (`Skin.lua`: `drawnDots` / `layoutDots`, `Art/dot.tga` three times with a
  dark rim, in the mark's colour), in art AND glyph mode, everywhere a mark is drawn. "?" (`questturnin`) is only
  "ready to turn in". The icon sheet's in-progress rows say "three dots of ours"; the game's dots art is still
  shown as not used.
- **Objective lines** start at the sheet's left edge: the count, a tick's place (kept only when a line of that
  quest is finished), the name. The count column is as wide as the widest count measured by the game
  (`GetStringWidth` after `SetText`), `Win.OBJ_COUNT_W` (58) when it gives none.
- Not seen in game: the dots at marker and row size; the left-aligned lines. `window_mock.lua`: 191 checks.

## 9. The standard window (2026-11-18)

This window is now the only one: `/candle` opens it (`/candle look` too); the old window and the look tests are
removed, `/candle look3` is gone, the box's content logic moved from `LookTest.lua` to `Box.lua` and the parts of
`Kit.lua` the window used into `Skin.lua`. Details, the list of what was lost, and the tests: `notes/standard-window.md`.

## 10. Your character on the map (2026-11-19)

The owner: "I want to make it where your character shows on the map like the real map." Off-game tests only, NOT
seen in game. No new `.toc` file: `/reload` is enough.

- **Position**: `Win.playerOn(map)` asks `C_Map.GetPlayerMapPosition(map, "player")` for the map the widget is
  SHOWING (`map:Current()`), with Collect.lua's guards (`GetXY()` or `x` / `y`; outside 0..1 or 0, 0 = none). No
  position (another continent, an instance, the call missing or failing) = no marker, no error.
- **Facing**: `GetPlayerFacing()` (NOT recorded in PLAN.md: probed, pcall'd); nil = drawn upright. Turned with
  `SetRotation` when the texture has it.
- **Art** (`Skin.player`, `Skin.resolve("player:you")`): atlas `minimaparrow`, then `ui-hud-minimap-arrow-player`,
  then the file `Interface\Minimap\MinimapArrow` (cannot be probed; `Skin.playerFile = false` skips it), then a gold
  dot of ours with a dark rim (never turned). 24 units, on a frame of ours at the marker canvas's level + 250 (above
  the quest markers, which go up to + 201, and the start / end flames), mouse off.
- **Updating**: an `OnUpdate` on a frame of ours, gated to 0.1 s, set when the window opens and cleared when it
  closes (and on its OnHide). A placing changes only the marker's anchor and rotation; every paint (zone picker,
  continent, search result, the events that already repaint) places it at once. Not added: a "you" entry on the
  key line (the sheet has it), coordinates in the status line.
- `/candle icons` has "You (your character)" at 16 / 20 / 32. `/candle look parts` records `player;rotation`,
  `player;facing`, `player;position` and the arrow atlases.
- It never points at a quest, an objective or a pin: it shows where the character stands and faces. `noauto_test`
  needed no change.
- Picture tool: the stand-in answers `GetPlayerFacing` (`state.facing`, default 0.8; `state.noFacing`), can drop the
  position call (`state.noPosition`), knows the two arrow atlases, and draws a texture's `SetRotation` (the element's
  title says the angle). Scene `candle-player` (facing west). `window_mock` 217 checks (26 new), `test_picture` 162.

## 11. The window made ready to share (W1, 2026-11-19, `notes/overlay-plan.md` section 8)

One Opus agent, in its own copy of the tree; off-game tests only, NOT seen in game. **Four new `.toc` files: the game
must be restarted.** The ten `candle-*` pictures are pixel for pixel what they were before (PIL comparison against
`_agents/overlay/pictures-before`); every scene's report is clean.

### 11.1 The split (the review's seams, 2.4)

| File | Lines | What |
|---|---|---|
| `State.lua` (new) | 244 | `NS.State`: what a view shows (`zone, sel, open, all, find, filter, folded, listOff, boxOff, chainAll, picker, pickOff, picked, moreOn`) and every command that changes it; each command signals the set of scopes it changed. No frame, no game call; `tests/lua/state_test.lua` loads it with no client at all. |
| `QuestSheet.lua` (new) | 494 | `NS.QuestSheet`: the quest box's blocks drawn on a content frame (pools, every block kind, objective lines, item buttons, coin text, `markWords`). |
| `Panel.lua` (new) | 740 | `NS.Panel`: the right column as a component (head, list of cards, quest box on parchment, an optional search box of its own), `Panel.items` (the list without frames), `Panel.searchBox`, `Panel.questTip`. |
| `Window.lua` | 2,241 -> 1,120 | the frame, top bar, breadcrumb, zone picker, map, markers, ring, start / end flames, key line, player arrow, status line, painting in scopes. |
| `WindowEntry.lua` (new) | 355 | the ways in, moved unchanged: `/candle look ...`, `/candle icons` (the icon sheet), `/candle marks`, `/candle minimap`, the key binding and compartment globals, `NS.toggleWindow`. |
| `Skin.lua` | | `Skin.link` (the clickable text, moved from Window), the font fallback (R15), dead helpers removed. |

`.toc` order (30 files): ... `Box.lua`, `State.lua`, `QuestSheet.lua`, `Panel.lua`, `Window.lua`, `WindowEntry.lua`.
Every public name kept: `NS.Window` (`toggle, frame, built, setZone, open, back, setFind, setAll, filterMarker, state,
view, paint, paints, later, env, startZone, lines, command, marksCommand, icons, iconFrame, iconEntries, playerOn,
playerFacing, placeYou, youTicking, youPlaced, youTicks, questTip, objectives, minimapButton, setMinimap, more,
setMore, SIZE, MARK_WORD, SHEET_WORD, KEY_WORD, KEY_COLOUR`), `NS.toggleWindow`, `KoboldsCandle_Toggle`,
`KoboldsCandle_OnCompartmentClick`, the binding globals. New: `Win.panel()`, `Win.counts()`, `Win.hasQuests`,
`Win.sayOnce`. `Win.view` keeps what the window drew and answers the rest from the panel's view (`__index`), so every
existing `W.view.*` read works. Removed: `Win.markWords` (used inside only; `QuestSheet.markWords`),
`Win.paintObjectives` / `Win.OBJ_*` (the sheet painter's now).

### 11.2 The component (for D1)

| Need | How |
|---|---|
| create | `local p = NS.Panel.create(parent, { state = NS.State.new(), search = true })`: its frames are children of `parent`, nothing else is touched. A second panel is a second call with its own state; two panels share nothing unless handed the same state. |
| place | the HOST anchors `p.frame` (e.g. `p.frame:SetAllPoints(parent)`) and tells it its size: `p:Layout(384, h)`. The panel never reads its own size from the game. Call `Layout` again (then `p:Paint({ listPlace = true, boxPlace = true })`) when the host's size changes. |
| give it a zone | `p.state:setZone("m1411", how)`: `how` = "pick" (default; clears the search and the filter), "map", "open", "follow" (keeps the search, no pick). |
| open a quest | `p.state:openQuest(id [, zone])`; Back is the panel's own button (`state:back()`). |
| filter by a marker | `p.state:filterMarker(marker)` with a marker as `View.markers` gives it (`key`, `keys`, `ids`, `name`, `givers`); `nil` shows all. |
| painting | without `driven = true` the panel listens to its state and repaints the scopes each command names. With `driven = true` the host listens (`state:listen(fn)`) and calls `p:Paint(scopes, env)` (the window does, so a command is one paint for map and panel together). |
| env | `opts.env` (a function), default `Box.env`, else `NS.env`. |
| what it drew | `p.view` (items, info, head, rows, heads, box, boxMark, steps, objectives, open); `p.counts` (listBuild, listPlace, boxBuild, boxPaint); `p:Items()` for a host's key line. |
| not in it | no map, no markers, no top bar, no zone picker, no status line; it references no window frame. |

### 11.3 Painting in scopes (R7)

A command's scopes are marked dirty; one paint does only those: `map` (map laid out only when its zone or size
changed, markers, key), `marks` (markers, ring, flames), `list` (built again), `listPlace` (placed again: scroll,
Back, size), `box` (`Box.boxBlocks` asked again), `boxPlace` (cached blocks laid out again: size), `boxScroll` (the
content moved only), `chrome` (breadcrumb, status), `picker`. Events are painted together 0.3 s after the first.
The map is never laid out twice in a paint: on the first open it is sized before its one `Show`, and `Layout` runs
only when the target size differs from the map's (CandleMap.lua needed no change).

Measured on the stand-in (`window_mock` pins the bold ones; map paints counted on the widget itself):

| Change | Before: map paints / View.rows calls / boxBlocks | After |
|---|---|---|
| first open | 3 / 3 / 0 | **1** / 3 / 0 |
| a wheel notch on the list | 2 / 1 / 0 | **0** / 0 / 0 (the list placed once, not built) |
| typing one letter | 2 / 1 / 0 | **0** / 1 / 0 (after 0.15 s) |
| opening a quest | 2 / 1 / 1 | 0 / 0 / 1 |
| a wheel notch on the box | 2 / 1 / 1 | **0 / 0 / 0** (one box paint: the content moved) |
| five notches on the box | 10 / 5 / 5 | 0 / 0 / 0 |
| 20 size changes in 0.5 s | 40 / 37 / 0 (a full paint each) | 10 / 10 / 0 (**at most one paint per 0.05 s**, no list built) |
| letting go of the corner | 2 / 1 / 0 | 0 / 1 / 0 (**one full paint**) |
| close and open again | 2 / 1 / 1 | 0 / 1 / 0 |

(View.rows calls include cached ones: `View.markers` asks for the rows it is built from.)

### 11.4 The fixes

- **R1** follow the character: `ZONE_CHANGED_NEW_AREA` forgets the player's pick (`state:zoneEvent()`); a moment
  later, and on every open, the window moves to `Model.hereZone(env)` when that zone has quests, unless the player
  picked a zone since (picker, map click, `Win.setZone`, `/candle look zone`, a quest opened from another zone).
  Pinned: closed and walked to the Barrens -> opens on the Barrens; open and walked back -> follows 0.3 s later; a
  pick holds across close / open until the next zone change.
- **R7** above. **R8** (window side): the search box waits 0.15 s after the last key (`C_Timer.NewTimer`, else
  `C_Timer.After` with a token, else at once), Enter searches at once; other zones are searched from three letters
  (under three: "Nothing called "zq" here. Other zones are searched from 3 letters."). Pinned: three keys 0.05 s
  apart = one list build; no `C_Timer` = at once; Enter.
- **R10** a failing paint prints once per distinct message a session (`Win.sayOnce`); the next good paint clears
  `view.error`. Pinned.
- **R11** the window's `OnShow` restarts the arrow's ticker (the interface hidden and shown fires `OnHide` /
  `OnShow` on it). Pinned.
- **R15** `Skin.font`: a face refused (SetFont false or raising, or `GetFont` empty afterwards) is set again from
  the client's own file at the same size: `STANDARD_TEXT_FONT`, else the file `GameFontNormal` /
  `GameFontHighlight` / `SystemFont_Shadow_Med1` READ back with `GetFont` (never assigned to our text). The probe
  says "refused, the client's font used"; `font;fallback;...` is in `collect.look`. window_mock's "no game font
  object" rule now allows those names only on the `Skin.FALLBACK_FONT_OBJECTS` line. Pinned (three cases).
- **R17** a zone pick clears the search (and the box's text) and the marker filter; a quest opened from search
  results keeps the search, so Back returns to the results; the filter keeps the marker's giver keys and its name,
  and the ids are worked out again at every list build (`state:filterIds`: every quest of the zone's unmerged
  markers of those givers, which is what the merged marker listed); a filter whose givers left the map is dropped;
  a search clears the filter. Pinned.
- **R21** `UPDATE_FACTION` repaints (coalesced with the other events: a burst = one paint). The zone picker closes
  on a click outside it (a full-screen catcher of ours, DIALOG strata, level 1, under the picker at level 5) and on
  Escape before the window: `UISpecialFrames` now holds `KoboldsCandleWindowEscape`, an empty frame of ours shown
  with the window; hidden by Escape it closes the picker and shows itself again, or closes the window; hidden with
  the whole interface (Alt+Z) it is still "shown" and does nothing. Pinned.
- **R24** a build that fails is not tried again (one try, one line); a pooled sheet texture is cleared
  (`SetTexture(nil)`) before reuse. Pinned.
- `hasQuests` uses `View.count(zone, env)` when it exists (a number or `{ total }`), else the "show all" total as
  before. Pinned with a stand-in `View.count`.
- **Dead code removed**: `Skin.FILES`, the exports `Skin.hex`, `Skin.classToken`, `Skin.tipRows`, `Skin.isOn`,
  `Skin.label`, `Skin.setTip`, `Skin.setEnabled`, `Skin.note` (with its never-filled "seen" probes),
  `Skin.itemArrived`; the buttons' unused tip / enabled state; `Win.markWords`; the `(atlas and "" or "")` no-op;
  the comments naming the look test's `Kit.lua`. `Win.built` stays: the tests read the map and the arrow through it.
- **What L1 adds, drawn when it is there** (pinned with hand-made rows): a section the panel does not know under its
  own `title`; `mark.unsure` at half alpha with `mark.why` after line two; `row.unknown` drawn from its own name and
  level ("Level 12 · not in Candle's data") and its box opens however short; `mark.failed` = "Failed" first in line
  two. `View.mark` already sets `unsure` for a quest in state "unknown": such rows are drawn at half strength from
  now on (none is in a picture scene's visible rows; Undercity has two, Goblin and Gnome Engineering).

### 11.5 Tests and pictures

`python tools/build.py --test`: **36 passed, 0 failed** (35 before; new `state_test.lua`, 43 checks). `window_mock`
217 -> 349, `toc_mock` 239 -> 260 (30 files, the new order), `noauto_test` 31 files, `test_picture` 162 -> 181.
New scene `candle-two-panels`: the panel built twice under two parents side by side, each with its own state and
search box (Undercity's list; Tirisfal Glades with A Putrid Task open), Candle's window never built; clean report.

### 11.6 Assumptions not recorded in PLAN.md (each needs the game)

1. `UISpecialFrames` + `CloseSpecialWindows` hide a shown listed frame on Escape and do not hide one hidden only
   through its parent; a frame shown again inside (or just after) its own `OnHide` stays shown.
2. `FontString:GetFont()` answers nil after a refused `SetFont`; `STANDARD_TEXT_FONT` exists and names a file the
   client's language can draw.
3. `C_Timer.NewTimer` returns an object with `Cancel` (else `C_Timer.After` is used).
4. A Button at DIALOG strata, level 1, over `UIParent` takes a click above the window (HIGH) and below the picker
   (DIALOG, level 5), and the game delivers `OnSizeChanged` while the corner is dragged.

### 11.7 What the owner should look at in game

Restart the game (four new files). Then: `/candle` opens on the zone you stand in; close it, walk into the next
zone, open it: the new zone. Scroll the list and the quest box: smooth, no flicker of the map. Drag the corner: the
window follows the mouse without stutter. Type in the search: the list changes a moment after you stop. Open the
zone picker: a click anywhere else closes it; Escape closes the picker first, a second Escape the window. Alt+Z
twice: the arrow still moves. Any red error text, or a font that looks wrong.

### 11.8 Lines for the owner's files (not edited here)

PLAN.md section 7:

```
- **The window made ready to share (W1, 2026-11-19; `notes/window.md` 11; one Opus agent; off-game tests only, NOT
  seen in game)**: Window.lua split into `State.lua` (the view's state and its commands, logic only), `QuestSheet.lua`
  (the quest box painter), `Panel.lua` (the list and quest box as a component any frame can hold, with its own
  search box when asked) and `WindowEntry.lua` (commands, icon sheet, minimap, binding); four new `.toc` files
  (30): restart the game. Painting in scopes: a wheel notch, typing or reopening lays the map out 0 times (was 2),
  a first open once (was 3), resizing at most 20 paints a second. Fixes R1 (follows the character unless a zone
  was picked since the last zone change), R8 (search waits 0.15 s; other zones from 3 letters), R10, R11, R15
  (client font fallback), R17, R21 (reputation repaints; the zone picker closes on an outside click and on Escape
  before the window; UISpecialFrames holds `KoboldsCandleWindowEscape`), R24. The ten pictures unchanged pixel for
  pixel; scene `candle-two-panels`. 36 test files pass.
```

CHANGELOG.md `[Unreleased]`:

```
### Changed
- The window follows you to a new zone unless you picked one since the last zone change; scrolling, typing and
  reopening no longer redraw the map; resizing draws at most 20 times a second; the search waits for you to stop
  typing and looks in other zones from three letters (notes/window.md 11).
- Picking a zone clears the search and the marker filter; Back after opening a search result returns to the results.
- The zone picker closes on a click outside it, and Escape closes it before the window.
- The window's right column is now a panel that other frames can hold (State.lua, QuestSheet.lua, Panel.lua,
  WindowEntry.lua: four new files, restart the game).
### Fixed
- The player arrow kept still after the interface was hidden and shown; a reputation change did not repaint; an
  error was printed on every repaint; a failed build was retried on every open; a reused picture on the quest sheet
  could show the previous one; on a client whose language lacks Candle's fonts the text falls back to the client's.
```

CLAUDE.md: "The `.toc` lists 26 files" becomes "The `.toc` lists 30 files", and "`Box.lua` (the quest box's content,
logic only), `Window.lua` (...)" becomes "`Box.lua` (the quest box's content, logic only), `State.lua` (what a view
shows and its commands), `QuestSheet.lua`, `Panel.lua` (the list and quest box column as a component), `Window.lua`
(the frame and map), `WindowEntry.lua` (`/candle`, `/candle look`; `/candle icons`, `/candle marks art|glyph`,
`/candle minimap`; ...)". Also (R23): the hard rule on Blizzard tables gains "the one exception: our frames' names in
`UISpecialFrames` (`KoboldsCandleWindowEscape`, `KoboldsCandleIcons`, `KoboldsCandleCopy`)".

## 12. Review fixes (2026-11-19, the window review WN, LIST / KEYS LK, MAPS / TIPS MT)

One Opus agent in its own copy (`_agents/own/fixwindow`); off-game tests only, NOT seen in game. No new `.toc` file:
`/reload` is enough. Files: `Window.lua`, `WindowEntry.lua`, `Panel.lua`, `State.lua`, `QuestSheet.lua` (outside
`Sheet.actions`), `tests/lua/window_mock.lua`, `tests/lua/state_test.lua`, one scene in `tests/lua/picture_scenes.lua`.

### 12.1 What changed

- **WN1** the zone picker's lines are laid out one by one: `TOPLEFT` and `TOPRIGHT` at the line's own top and a
  height of their own (`Win.SIZE.pickLine` 22, `pickW` 300, `pickH` 380); only whole lines are drawn; `view.pickLines`
  says what was drawn. Scene `candle-picker` (clean report; 17 of 129 lines, Eastern Kingdoms at the top).
- **WN2** confirmed fixed with the reviewer's own scenario (closed on Durotar, the character in the Barrens,
  `/candle look quest 784`: 784 opens). It now holds by two rules: `openQuest` is a pick (the merge), and WN7.
- **WN7** a follow never moves off an open quest box (`State:follow(here, has, force)` returns nil while `open`); the
  zone event still forgets the pick, so after Back the next zone change follows. The keys (`Win.openHere`) force the
  follow, as before (LK13 left to the owner).
- **WN3** a build that fails half way: the frame is hidden right after `CreateFrame` and the failure branch hides
  what was made (frame, catcher, picker, Escape frame: `build(o)` fills the caller's table). A later open tries again,
  `Win.BUILD_TRIES` (3) times in all; each distinct failure is said once, then one line that it gave up. A try after a
  failure makes its frames without the names the failed try took (`freeName`), and takes over the Escape frame by
  name (it has no children), listed in `UISpecialFrames` once. The icon sheet has the same guard. Known: after a
  failed try the icon sheet's frame has no name, so Escape does not close it (its Close button does).
- **WN4** the minimap drag reads both of `Minimap:GetCenter()` (through `pcall`, after a `type()` check) and
  `GetCursorPosition` through `pcall`.
- **WN5** a pick of the zone shown (picker line, `Win.setZone`) sets `w.mapZone = false`, so the map comes back from
  the continent; the event path still keeps the continent view.
- **WN6** `QuestSheet.markOf(q, env, icon)`: without data the block's own state (`log` -> in progress, `turnin` ->
  turn in, `take`, `done`), for the box's mark and for chain steps.
- **WN8** every "pick" / "map" `setZone` signals `find`, so a search waiting for the next key is dropped.
- **WN9** a panel that paints itself paints through `pcall`, keeps `view.error`, and says it once
  (`Panel.sayOnce`, now also the window's `Win.sayOnce`).
- **WN10 / MT16 e** `opts.hide` is gone (its only host was the panel on the game's map window); the search looks in
  other zones when the list kept no row (a marker filter included), not by View's count.
- **WN11** an item cut by the list's edge gets `SetHitRectInsets` for its hidden part (rows, group headers and their
  zone link, section heads). Assumed: the client has `SetHitRectInsets` on a Button (the picture stand-in knows it).
- **WN12** tests: frames made shown in the WN3 test; picker, minimap drag and WN2 checks; `BAG_UPDATE_DELAYED`
  through `boot{ events = ... }`; `counts.boxLayout` (the box laid out again for a new size; `boxPaint` no longer
  needs the -1 / +1); `ok(other ~= nil)` in the R1 block.
- **WN13** `Win.SIZE` keeps only the window's sizes; `Win.setFind` relies on the `find` signal; `openQuest` changes
  zone through a quiet `zoneTo` (no listener swap); `P:more()` gone; `Win.toggle(true)` on an open window only
  follows (one paint for `/candle look find x`). (c) the helpers repeated in five files stay: one home would be
  `Skin.lua`, not mine.
- **LK4** `Win.lines` prints a group as `   - The Barrens (2 · 1 ready)` and skips kinds it does not know.
- **LK5** a shift-click says what `Game.track` answered (a refusal, the switch to Candle's own list) and "that did not
  work: ..." when it raised. **LK14 b**: it calls `Game.track(id)` (flips the game's fresh state). **LK14 a**:
  `openHere(true)` goes back to the list before the show: one paint.
- **MT7** the Marks menu shares the picker's catcher (a click outside closes it), Escape closes it before the
  window, one popup at a time, and every close goes through `Win.marksMenu(false)` (the chip never left on).
  `Win.marksMenuShown()`.
- **MT9** `setFind` signals `marks` only when it closes a quest or drops a filter; the marks model is kept on (env
  version, zone, map, merge distance, layers, open quest) and the frames are not placed again when the model, the
  canvas size and the ring are unchanged (`counts.model`, `counts.placed`). `Win.paint()` (everything) and
  `Win.forgetMarks()` drop the kept model. The log order is read only when the model is built.
- **MT10** the Starts / Ends flags are on a frame of their own, `Win.FLAG_LEVEL` (210) over the marks' canvas:
  above every mark (+1 .. +201), under the character's marker (+250). Pictures `candle-quest`, `candle-bags`,
  `candle-whole-quest` change by a few pixels where a flag overlaps a mark (the flag is now on top).
- **MT14** (window part) checks: a spot frame takes no click and filters nothing; a giver's does.
- **Contract** `Win.onShown(fn)`: `fn(true)` after the window is shown (toggle, `/candle`, `Win.openHere`), `fn(false)`
  after it is closed (toggle, Close, Escape); told once per change, nothing for the interface hidden with Alt+Z.

### 12.2 Not done here

- MT16 a / d (the spot frame code shared with `WorldMarks.lua`, `Marks.MARK_WORD`): other files. LK13: the owner's.
- The picker lists two zones named "Blackrock Depths" (two zone records of one name); not told apart.

### 12.3 Assumptions (each needs the game)

1. `SetHitRectInsets` on our Buttons cuts their click area as on the original client.
2. The game shows a frame when it is created (why the build hides at once).
3. The env version moves whenever the log, the tracked set or anything the marks read changes (the kept model rests
   on it; `NS.envVersion` in `Game.lua`).

## 13. A list of quests is a list (CHAIN2, 2026-11-19)

The owner, on the box of a quest that is one of about forty alternative first steps of a chain (the Undercity library
quests of Owen Thadd and Oran Snakewrithe, second step Research Access): "1. One of: Baxtan: On Destructive Magics or
Nar'thalas Almanac or ... or Necromancy 101 (this quest)" was one wrapped paragraph filling the page; "lists like this
are a little cluttered. can they be bulleted/labeled better and easy to see as an item with a hover state and saying
where its from". One Opus agent in its own copy (`_agents/own/lookchain`); off-game tests only, NOT seen in game. No
new `.toc` file: `/reload` is enough. Files: `Box.lua`, `QuestSheet.lua` (outside `Sheet.actions`),
`tests/lua/box_test.lua`, one block of `tests/lua/window_mock.lua`, two scenes in `tests/lua/picture_scenes.lua`.

### 13.1 What changed

- **Box** (logic): wherever the box named two or more quests in one sentence, it now gives a short label (the block
  that held the sentence) and one `qitem` block per quest (`Box.questItems`): the quest's state and icon (the marks
  the chain steps use), its tagged name (`Model.taggedName`), and `from` = where it is from (`Box.fromText`): the
  giver and the zone ("Owen Thadd · Undercity"), a second giver after ", or " ("..., or Scrolls · Darkshore"), more
  as "(+N more)", "from the item X (drops from Y)" for an item that starts it, "giver not known" when the data has
  none. Order: the open quest (marked as this quest), in your log, can take, not yet, done, not for you; by name
  inside each (`Box.LIST_RANK`). Past `Box.LIST_FOLD` (8) items the rest are `hidden` and a `qfold` block follows
  ("Show all 40"); nine or fewer are all shown, no fold line. The places:
  - Quest chain: a step that is a set of alternatives is a `group` block ("1. One of these 40 quests", where a
    step's name goes, no mark) and its items (list `chain:<step>`). The chain's own fold (`chainAll`) does not
    unfold a list.
  - Before this: "1. One of these 40 quests" and items (`before:<n>`); a loop cut names its two quests as items.
  - Opens: two or more quests as items (`opens`); one stays a line.
  - Requirements: a reason naming several quests (preAny "Do one of", startingWith "Opened by" / "Opens once you
    have taken") keeps its check mark and becomes a label (`Box.listLabel`: "Do one of these 40 quests", words after
    the names kept) with items (`req:<n>`).
  - Keep in mind: two or more "Choice: not with X" become "Choice: not with any of these N quests" and items.
  - The first view's state line: a locked quest whose reason names several quests says "Locked: Do one of 40
    quests" instead of every name (the list is under More details). Nothing else in the first view grew.
  - Sentences naming one quest are left as they were.
- **QuestSheet** (painter): a `qitem` is drawn from its indent: the mark (14 px), the name (wraps inside the item),
  and under it, anchored to the name's bottom (no width estimated), the where-from text, small and dim. The whole
  item is one pooled Button of ours (`P:qiOf`) with its own highlight texture (`C.inkRule` at `Sheet.LIST_HL` 0.32):
  shown on enter, hidden on leave, nothing painted. A click opens the quest (`host.open`, as a step's click); the
  open quest's own item is not lit and not a link. The tooltip is the list row's (`Panel.questTip`, through
  `pcall`, its "Shift-click to track" line left out because a click here only opens), then "From: ..." and "Click
  to open this quest" (`Sheet.questTipLines`; Candle's own two lines when the panel is not there).
  - The fold state is the sheet's view state: `host.view.lists = { quest, open = { [list key] = true } }`, kept for
    the open quest only (another quest folds them again). "Show all N" / "Show fewer" flips it and calls
    `host.changed()` (Panel: one box rebuild, the scroll kept), else the sheet repaints its last blocks. Box can
    also unfold a list itself (`opts.lists`), unused by the panel.
  - `view.qitems` (quest, list, here, text, from, mark, y, h, button, hl, click, hidden), `view.qfolds`, `view.lit`
    are what tests and pictures read.

### 13.2 Choices

- Two lines per item (name, then where from): the only way not to place one text beside another by width; a long
  name wraps in its item. About 46 px an item; folded at eight (the picture: the chain's heading, eight items,
  "Show all 40" and step 2 fit the box's height at the default size).
- One fold state per list, not the chain's `chainAll`: unfolding the list under Before this must not unfold the same
  forty under Quest chain above it and push the page.
- An object that starts the quest is named like a giver ("Scrolls · Darkshore"): the data's object name.

### 13.3 Pictures

`candle-oneof` (Necromancy 101 open, More details on, scrolled to the chain: "1. One of these 40 quests", Necromancy
101 (this quest) first, seven more by name, "Show all 40", "2. Research Access") and `candle-oneof-all` (unfolded,
scrolled into the items, one item lit as under the mouse). Both reports clean. The other 21 pictures are unchanged
(same pixels before and after). In the stand-in, a name right at the wrap width can be measured as one line and drawn
as two, so its last word is cut in the picture (A Ludite's Guide ... "Pet"); the game measures the real text.

### 13.4 To look at in game

1. The library quests (Necromancy 101 or any of Owen Thadd's): the list, the marks, the where-from line, the hover
   strength on the parchment, the tooltip, a click, Show all 40 / Show fewer.
2. Research Access with More details: the same list three times (Quest chain, Before this, Requirements), each
   folded on its own.
3. Whether the where-from line reads well for an object starter ("or Scrolls · Darkshore").

### 13.5 Not done here

- `Model.questDetail` (not this item's file) still builds a "One of: A or B" step row; the box does not draw it.
- Panel passes the box only `{ chainAll }`; the lists' fold lives in the sheet's view table instead. If the panel
  should keep it across a reopen, `Panel.paintBox` can pass `lists = view.lists.open` to `Box.boxBlocks`.

## 14. MAPWIN: what was built (wave B, 2026-11-20; off-game only, NOT seen in game; `/reload`)

The design is section 0 at the top. The hand-back with files, tests, assumptions and the steps for the owner is
`notes/wave-b-mapwin.md`. In short: `CandleMap.lua` owns the view (zoom, centre, wheel, drag, double click, the
canvas's cut mouse area, `opts.onView`); `Window.lua` re-places marks from the kept model on a zoom step, merges again
after `ZOOM_QUIET`, hides marks off the part shown, hosts the layers (`mapLayer`, `layerDirty`), full screen,
coordinates, the Game's map chip, the dungeon's map and its floor chip, and `/candle view`; `State.lua` holds the
dungeon (`instance`, `setInstance`, `setFloor`, `instanceMap`). `Win.view` gains `zoom`, `merge`, `culled`, `coords`,
`full`, `floor`, and `shown` / `px` / `py` on each marker and place.

## 15. Review fixes W1 to W10 (wave B review, 2026-11-20; `notes/review-wave-b.md`; off-game only, NOT seen in game; `/reload`)

Each finding first got a check that failed for the reason given (window_mock block "review W", map_mock section 3b),
then the fix. No new file.

- **W1** (right click up undone): `Win.onView("map")` no longer clears `w.mapZone`, so the next event's paint does
  not `Show` the zone again; the map above (or above a dungeon's map) stays until a zone is picked, "back to" is
  clicked or a follow moves the view.
- **W2** (zoom survives close / open): every open of a closed window calls `map:ClearView()` (1x, centre, no press,
  no half double click; `onView("fresh")`) and sets the merge zoom to 1, with or without `keep`, and from
  `Win.openHere`. A show of a window already shown changes nothing.
- **W3** (a press without its release): the window's OnHide calls `map:CancelPress("window hidden")`; the canvas's
  OnEnter drops a press when `IsMouseButtonDown("LeftButton")` (behind type() / pcall) answers not down. A missing
  or raising probe is not taken as "up". `map.cancels`, `cancelWhy`, `buttonProbe` in `/candle view` ("mouse:").
- **W4** (old dungeon kept): an open with `keep` and the follow after a zone event ask `NS.Dungeon.here()` again
  whenever a dungeon's map is held, even with a quest open; a nil answer drops it.
- **W5**: `map:release` ends the press only for the left button; another button during a left drag does nothing,
  with the left button held still it is its own click.
- **W6**: `map:syncWheel()` gives `EnableMouseWheel(false)` to the canvas on a map with no picture and while the
  window holds it (`map:HoldWheel(on)`, from `syncCatcher`: the zone picker or the Marks menu open; let go on
  hide); the handler also checks `wheelWanted()`. Whether a frame that declines the wheel lets it reach the frame
  under it on Forever is not known (the game's documented behaviour; not seen).
- **W7**: "Cursor x, y" needs the mouse focus (`GetMouseFoci`, else `GetMouseFocus`) to be the map's frame or one of
  its descendants (canvas, marks, a layer's frames), and no popup open; neither call: from the cursor alone as
  before (`coords.focus` = "not probed").
- **W8**: a holder's level is the marks' frame level read at every placing + the layer's level, set when it changed
  (`relevel`), also when a key is registered again with another level.
- **W9**: a pan frame works the view out once (`map:ViewInto` into one table of the window's), passes it to
  `noteView` and `placeLayers`; the layers get ONE ctx table and one `toPixel`, filled again (a layer copies what it
  keeps); `L.last`, `map.insets` and `Win.view.zoom` are filled in place; `cullFrames` reads the shown box once.
- **W10**: `statusLines` writes " at x, y" only when both are numbers; `statusCommand` runs it under pcall and says
  an error instead of printing nothing.

## 16. The dungeons' own map tiles (2026-11-20 evening; off-game only, NOT seen in game; `/reload`, no new file)

After the art probe ("Maps look good", PLAN 7): the client holds the world-map tiles of the 26 original dungeons and
raids (`Interface\WorldMap\<Folder>\<Folder><floor>_<1..12>`), the game shows none of them. Candle now draws them in
its window. No picture is shipped. The whole design is in `notes/dungeon.md` ("The dungeons' own map tiles").

- **CandleMap.lua: an art map is a map.** `map:Show(art)` / `map:ShowArt(art)` with `art = { art = key, name, tiles =
  { 12 paths or numbers }, w = 1002, h = 668, zoneKey, floor, floors, note }`, and `opts.art = fn(zoneKey) -> art`, asked
  by every Show of a zone key (a pick, Up, the history): an answer is drawn in place of that zone's own map. The
  model is built by `artModel` (12 tiles cut by `Map.layerTiles` exactly as a zone's base art, no reveal pieces, no
  zones, no givers, no pins, no route, no entrance ring) and painted by the same `paint`, so zoom, pan, the cut hit
  rect, `toView` (the layers' `toPixel`), full screen, `ClearView` and the reset work unchanged.
  **`map:Current()` on an art map answers `nil, zoneKey`** (the art's zone key, or nil): the one decision for every
  caller. In Window.lua (the only caller of `Current()`): `onZoneMap` is false, so no marks and no open quest's flags;
  `placeYou` and `placeCorpse` find no uiMapID and hide; `placeCoords` shows no coordinates on an art map (not even the
  cursor's: the game has no coordinates there); `layerCtx` gives `mapID = nil`, the zone key and `ctx.art` (the art
  table): People's four layers read nothing without a uiMapID ("no map shown"), the dungeon caption reads `ctx.art`.
  `map:Art()` answers the art shown; `View()` / `ViewInto` carry `art` (its key); `Rows()` names it ("art deadmines,
  floor 2 of 2"). A provider that raises, or a table without 12 tiles, is not an art map.
- **State.lua**: `setInstance{ art = key, name, floors = n, zoneKey, back }` (an art instance, no uiMapID:
  `instanceMap()` nil); `artNow()` = the art instance's, else the zone's own (`opts.artFor(zoneKey)`, the window's
  `Win.artInfo`); `setFloor()` on an art map cycles its floors and remembers the floor per dungeon for the session
  (`artFloor(key)`, not saved).
- **Window.lua**: `mapWant()` asks `st:artNow()` after the game's dungeon map and passes the art table to `Show`
  (want key `a:<key>:<floor>:<zone>`, so a floor change shows again at 1x). `applyInstance()`: `here()` first, then
  `NS.Dungeon.artHere()`: inside an art dungeon the state holds the art instance, the list moves to the dungeon's zone
  as a follow (nothing picked) and `back` keeps the zone shown before. The breadcrumb reads "<dungeon> › back to
  <zone>"; its click leaves the art and picks that zone. The zone link on a picked dungeon's art opens the picker
  (`Win.artOfZone`). The floor chip reads "Floor 2 of 4" (no floor names: none are recorded); its tooltip adds "The
  game cannot say which floor you are on". Seen from outside, the art carries a quiet note "Entrance: <zone> x, y"
  (the zone record's entrance; no click: an art map has no zones). `/candle view` names the map in use and why.
- Leaving the instance (zone event, `IsInInstance` false): the follow goes to the character's zone and
  `applyInstance` drops the art instance (W4 as before). Known and left: leaving with a quest box open keeps the
  dungeon's zone (the follow never closes an open quest, WN7), so its map stays that zone's art, without a caption.
- Tests: `window_mock` block "art" (41 checks), `map_mock` section 3c, `state_test` "art", `dungeon_mock` (the ids
  against Map.csv, the zone keys against the data). Pictures: `dungeon-art-inside`, `dungeon-art-picked`,
  `dungeon-noart` (the picture tool draws a tile by path as hatching: it has no copy of the client's files).

## 17. SHELL (wave C, 2026-11-21): the top bar, views, the popup, the key, the zone list (off-game only, NOT seen in game; `/reload`, no new file)

The hand-back is `notes/wave-c-shell.md`. The window hosts views; the zone view (the map and the list) is the built-in
one and what a fresh open shows.

- **Top bar** (review U3): flame, title, one chip per view in `order` (shown only when two or more views exist; a view
  registered with `search = true` has its chip only while a search is typed), the search box with BOTH ends anchored
  (after the last chip or the title, up to Settings or Full screen: no width estimated, so it fills the middle),
  "Settings" (only while `NS.Settings.open` exists), "Full screen", a small "X" chip in place of the wide red Close.
- **Views**: `NS.Window.registerView(spec)` (the entry point; `NS.Window.view{ ... }` calls it: `Win.view` stays the
  table of what was drawn, with a `__call`). `spec = { key, title, order, build(parent) -> frame, layout(frame, w, h),
  paint(frame, scopes, env), onShow(frame), onHide(frame), search = bool }`. `build` is called once, at the view's first
  show, with the window's body as parent (three tries if it raises; a note takes its place and `/candle view` names the
  error); `layout` whenever its size changes (the body's size, less the quest column while a quest is open); `paint` on
  every paint of the window while it shows, with the scopes that changed (`view` = everything after a switch);
  `onShow` / `onHide` when it is chosen or left. Registered before the build: kept and applied; after: its chip at
  once. `State`: `setView(key)`, `view`, `viewBack`, scope `view` (in `State.ALL`); a non-empty `setFind` shows the
  search view and remembers the one before, cleared goes back; a zone picked shows the zone view; `fresh()` the zone
  view. A view chosen while the window is closed (`state:setView(k)` then `Win.toggle(true)`) is what that open shows.
- **The quest box beside a view**: `Win.openQuest(id)` = `state:openQuest(id, home)` (the zone moves to the quest's home
  quietly); in another view the same Panel shows only its box in the right-hand column (384), the view is laid out
  narrower; Back hides the column. `Win.openZone(key [, at])`: the zone view at that zone as a pick, `at = {x, y, map}`
  (0..100 with map, else 0..1) centred at 2x; a spot of another map is not zoomed. A view is told `onHide` when the
  window closes and `onShow` when it shows it again. The breadcrumb's zone name goes through `NS.Names.zone`.
- **Popups**: `Win.popup(frame [, onClose]) -> true`, `Win.popupClose([why])`, `Win.popupShown() -> frame, kind`. One at a
  time; the frame becomes a child of the catcher (`adoptPopup`; not re-anchored); a click outside, Escape, another popup,
  a change of view, the window closing or `popupClose` hide it and call `onClose(why)` once. The zone list, the Marks
  menu and the key are popups of this kind (their own closings stay state-driven).
- **The key** (review U4): the "?" chip right of Marks; the key is a popup of one line per entry (`Win.keyPopup`).
  The map's area no longer loses `keyH` (24) + its gap: it shows only when the map is height-bound (full screen).
- **Status line** (review U5): "2 / 40 in your log · Name, level 36 Undead Paladin · data of 2026-11-21 · the body",
  coordinates at the right as before. The data line is `NS.DB`'s: `source` ("KoboldDB only" = "quest data missing"),
  `meta.whole == false` = "data not whole", else `meta.built`.
- **Zone list** (review V7): a filter box at its top (since section 18 NOT focused on open: a click in it focuses;
  Escape clears it, then closes the list; Enter picks the first zone listed, with nothing typed it does nothing;
  focus cleared when the list hides), jump links Zones · Dungeons · Raids · Unconfirmed (a link
  to a heading the narrowed list lacks is dimmed and takes no click), done / total at each line's right from
  `NS.Counts.zone` (repainted when `Counts.onChange` fires), the name anchored to the count's left.
- `/candle view` adds "views:" and "popup:" lines and the zone list's filter / jumps; `/candle view show <key>`,
  `/candle look view <key>`.

## 18. Review fixes S1 to S10 (wave C review, 2026-11-21; `notes/review-wave-c.md`; off-game only, NOT seen in game; `/reload`, no new file)

Test: `tests/lua/shellfix_mock.lua` (the whole addon in `.toc` order, no stand-ins; 78 checks), `tests/lua/state_test.lua`.

- **What a closed window opens on (S1 to S3): one rule, `Win.openOn`.** Every open of a closed window starts from a
  FRESH state: the character's zone, the Zone view, the list, nothing open, no marker filter, no search, the whole map
  at 1x. An open that asks for something shows exactly that on top of the fresh state:
  `NS.Window.openOn{ view, find, quest = id | { id, zone }, zone, at, marker }` (applied in the order zone, find,
  marker, quest, view; `at` zooms after the show). `showView`, `openQuest`, `openZone` and `/candle look quest | zone |
  find | view` call it when the window is closed. The old way stays: a command given to the state while the window is
  closed is an "ask" (State's new `opts.asked(kind, a, b)`, told before the command runs, the same view again
  included: that was S1), and `Win.toggle(true [, keep])` opens on the asks since the close (`state:setView(k)` then
  `toggle(true)` for `/candle table`, `/candle level`, `/candle find`; `state:openQuest` / `setZone(pick)` then
  `toggle(true, true)` for the marks on the game's map and the minimap). A search text alone is not an ask (the
  search box's late timer, S3); the box's pending search is also dropped when the window closes. `Win.toggle()` (no
  argument: `/candle`, the minimap button, the binding, the compartment) and `Win.openHere` (the keys) are plain:
  fresh, asks forgotten. **`keep` keeps nothing by itself any more** (it kept the view and the quest left at the
  close: S2). A mark's filter (`filterMarker`) shows the Zone view (S2). `pendingView` / `pendingFind` are gone.
  `/candle view` has an "opens:" line (fresh / asked, the last, asks while closed).
- **S4**: the zone list's filter box no longer takes the keyboard when the list opens; a click in it does
  (`OnMouseDown` -> `SetFocus`); Enter with nothing typed (or only spaces) does nothing but give the keyboard back.
- **S5, S6: the popup contract** (comment above `Win.popup`): `Win.popup(frame [, onClose [, kind]])` -> `true` |
  `true, "queued"` | `false, why`; refused while the window is not shown. The same frame again: the new `onClose`
  replaces the old, which is called once ("replaced"). A popup asked for while an `onClose` runs is queued and opened
  when the outermost closing is done (and closed at once if another popup was being opened; refused and told
  "window hidden" if the window went meanwhile). `popupClose([frame] [, why])`: with a frame, only when it is the
  current popup. A popup's frame has its `OnHide` hooked (`HookScript`, once): hidden by its owner, it is closed as a
  popup ("hidden by its owner"), so the catcher goes; an `OnHide` while it is still `IsShown` (its parent hidden)
  is ignored. `onClose` is called exactly once per popup shown. The zone list and the Marks menu close through
  `popupClose(frame)` (they set `popupCur` by hand before).
- **S7**: `setView(searchView)` remembers the view it was chosen from, as a typed search does.
- **S8**: a view's build is tried once per showing (only from `switchView`), `VIEW_TRIES` showings in all; a new build
  function on re-registration gets its own tries; an error is cleared by a later paint that goes through (an `onShow`
  error is kept for the paint of that showing); a failed layout is tried again at the next paint.
- **S9**: the character's ticker runs only while the Zone view shows (`Win.youTicking` gates itself; `switchView`
  calls it; `Win.view.ticking`).
- **S10**: `paint()` does nothing while the window is shown but not visible (`IsVisible() == false`: the interface
  hidden); what changed stays marked and the window's `OnShow` paints it (`Win.paintsHeld` counts the skips).

## Typing (P2-044, 2026-11-22; off-game tests only, NOT seen in game)

The owner: "There is a pretty bad delay on typing in the search functions and it causes it to delete what you are
typing." What was found and what holds now (`tests/lua/typing_mock.lua` types into every box with the real data):

- **The text in a box is the player's.** The top search box (`Panel.searchBox`) searched the text of the key that
  started its wait, then its `sync` wrote the state's text back whenever the box held something else: a wait ending
  with newer letters already in the box put the older text back over them. Now the wait ends by searching what the
  box holds then, and the "find" signal of the box's own search never writes the box. Only a command writes it (a
  zone picked, `/candle find`, the window opened fresh or closed), which also drops a search still waiting (WN8).
- **One search per pause.** `Panel.FIND_WAIT` is 0.3 s (was 0.15: a key every 0.2 s, an ordinary pace, searched and
  painted the window at every letter). `SV.DELAY` is 0 (was a second 0.15 s), so results come 0.3 s after the last
  key as before. Enter searches at once.
- **The zone list's box** (`Win.pickFindBox`) narrowed the list and painted the window inside every key press. It
  now narrows `Win.PICK_WAIT` (0.1 s) after the last key, by what the box holds then; Enter and Escape act at once;
  a paint writes the box only when the list opens, or when the box has neither the keyboard nor a key waiting.
- The filter bar's boxes (`Filters.lua`) already had both rules (review F1, `Filters.TYPE_WAIT` 0.3 s); the copy
  window of `/candle` (`Chat.lua`) is read-only on purpose. There is no other edit box.
- Not known off-game: what the game's own order of a key, its `OnTextChanged` and a timer is, and what a paint costs
  with the game's real frames. `/candle find status` says the time a search took in game.

## The fade (2026-12-14, the owner after using the one window; off-game only, NOT seen in game; `/reload`, no new file)

The owner: "a fade while you are moving in game with the map open so that you can see where your character is going".
While the window is shown (hub on or off, any view, full screen too) and the character moves, the window eases to
the set strength (default 25 % of full since the owner saw it, 2026-12-14; 40 % before) in 0.2 s; stopped for 0.35 s (the hold: no flicker when the speed toggles),
it eases back to full in 0.2 s. At full at once while the player is using the window:

- **the mouse**, only while it is over the window AND has moved in the last `State.fade.MOUSE_HOLD` (1.5) seconds, or a
  button is held over it (the owner's ruling on review-fade MF1: a resting cursor does not stop the fade, so with the
  cursor parked on the map the window fades; a nudge brings it back at once, and it stays 1.5 s after the last nudge).
  The cursor is compared between ticks (`GetCursorPosition`); a client without it falls back to "over the window"
  alone;
- a popup of ours open (the shared catcher shown), a box of ours with the keyboard, the window dragged or resized
  (`o.held`).

A faded window still covers what is under it: the world shows through, but a click there lands on the window (assumed:
alpha does not change what takes the mouse; to check in game).

- **Where**: the logic is `NS.State.fade` at the end of `State.lua` (`new`, `step`, `mouseBusy`, `read`, `word`,
  `MOUSE_HOLD`; no game call). The window side is `Window.lua` after the character's ticker: `Win.fadeTick`,
  `Win.fadeMoving`, `Win.fadeBusy`, `Win.fadeTicking`, `Win.fadeSetting`, `Win.setFade`, `Win.fadeAlpha`,
  `Win.fadeLog`. It rides the character's ticker's driver (`w.youDriver`): its `OnUpdate` is set while either wants
  it (the fade under every view, the character's marker under the map view only), taken off when the window hides.
  The fade's reset is the first thing the window's `OnHide` does.
- **Cost a frame** while the window is open: the saved setting read; `UnitOnTaxi` and `GetUnitSpeed`; the cursor
  read. Standing still at full, that is all. Moving or not at full, also the busy checks: `IsMouseOver`,
  `IsMouseButtonDown` (only with the mouse over), the catcher's `IsShown`, `GetCurrentKeyBoardFocus` and a parent walk
  of up to 40 steps, `HubBar.built` and two `HasFocus`. No table is made a frame (one input table is reused). A
  `SetAlpha` only when the alpha changed.
- **Only our frame**: `SetAlpha` on `Win.frame()`, never on a game frame or the catcher (`fade_mock` checks the
  catcher, the Escape frame, `WorldMapFrame` and `UIParent`). No `EnableMouse`, no repaint, no Show / Hide, so no box
  loses the keyboard. ASSUMED, to check in game: the popups and their catcher (children of `UIParent`) stay solid;
  the window's children, those with a strata of their own included, fade with it; the picture models (the Monsters
  tab, the quest giver on the quest page, the wiki pages: `PlayerModel`) fade with it too.
- **Moving, probed each tick**: `UnitOnTaxi("player")` true (PLAN.md 2.3 lists it as assumed); else
  `GetUnitSpeed("player")` a number > 0 (PLAN.md records that it answers, in a dungeon); else the character's
  position on the map shown (`Win.playerOn`) changing between two readings 0.1 s apart; else not known: full, nothing
  said. `/candle fade` alone says which reader answered.
- **Busy, probed** (none of these calls is in PLAN.md): `IsMouseOver` on the window, `GetCursorPosition`,
  `IsMouseButtonDown`; `GetCurrentKeyBoardFocus()` under the window or the catcher, else `HasFocus` on the top bar's
  box and the panel's search box.
- **The setting**: `settings.fade = { on, strength, marks }` (account wide), on, 25 and marks kept bright when not saved. `/candle fade on | off |
  10..90`; the Settings panel's Look row "See-through while you move" (Off / 15 / 25 / 40 / 55 / 70 %, and the
  value set by the slash word as its own chip). `Win.setFade` keeps a strength out of range or not a number.
- **Tests**: `tests/lua/fade_mock.lua` (the logic on plain tables; the real window hub off and hub on, on the stand-in
  client's clock: moving, the hold, the mouse resting / nudged / held / without a cursor call, a popup, typing with and
  without `GetCurrentKeyBoardFocus`, a drag, another view, closed, the setting, the taxi, no frame but ours alpha'd;
  no speed call; a raising one; the settings row). The fade's logic checks are there, not in `state_test.lua`.
  Pictures: `hub-fade`, `hub-fade-even`, `hub-fade-full`, `hub-fade-60` (`tests/lua/hub_fade_scenes.lua`; the cursor
  rests, so they show what the game should show).


### Kept bright while see-through (owner in game 2026-12-14: "a little stronger" and "a poe map style view")

Seen in game the same day (Alterac Mountains, hub on): the even fade at 40 % worked. Since then the ground is 25 %
(`State.fade.DEFAULT`) and, with the switch on (`settings.fade.marks`, on at first; `/candle fade marks on | off`; the
Look row "Keep marks bright while see-through"), the marks stay bright: the arrow (and the body) at `YOU` (1), the
held quests' hand-ins (`turnin` / `progress` marks), the objective spots (tracked held quests', and the open quest's
when it is not held), the open quest's flags and the picked row's
dots (the `hubPick` layer) at `HOT` (0.9), every other mark (givers to take, padlocks, the neighbours' marks) and
layer (people and places, the dungeon's) at `MID` (0.6); never under the ground (`State.fade.lit`), eased with the
window. The rest (map art, bar, strip, shelf, side column, the Monsters tab's figures, the giver's picture) is at
the ground.

- **How**: the window keeps its own alpha; the marks' frame (`w.marks`) and each layer's holder are told to ignore
  their parents' alpha (`SetIgnoreParentAlpha`, PROBED, not in PLAN.md) and take their class; a pooled mark's class
  is put on its picture's frame (`p.mark.frame`) or, for a spot, on its button with the placing's own alpha kept
  as the base. A mark placed or reused while faded takes its class at once (`Win.fadeMark`, called by the placing);
  a holder made while faded too (`Win.makeHolder` calls `Win.fadeHolder`).
- **Stuck-proof**: everything given a flag or an alpha is recorded (`Win.fadeLift.ignored`, `.dimmed` with the alpha
  to give back); the window back at full (a stop, the mouse, a popup, the closing, the setting or the switch off)
  walks them all. `fade_mock` snapshots every frame before the fade and requires each one as it was after a nudge, a
  close, a stop, the setting off and the hub switched off.
- **Without `SetIgnoreParentAlpha`**: the even fade (the whole window alike), nothing else touched;
  `/candle fade` says which (`marks: SetIgnoreParentAlpha` or `marks: even (...)`).
- **Pictures**: `hub-fade` (kept bright), `hub-fade-even` (the switch off), `hub-fade-full`, `hub-fade-60`. The
  picture tool now draws a faded texture or text whole at the element's opacity (`tools/picture.py`) and honours
  `SetIgnoreParentAlpha` (`tests/lua/picture_client.lua`). Each region is faded on its own, as the game does, so
  stacked backgrounds read stronger than the ground number.
- ASSUMED, to check in game: that `SetIgnoreParentAlpha` exists on Forever and lifts the marks; that the picture models
  fade with the window.

Review 2 fixes (2026-12-14): a spot placed again mid-fade takes its class again (the placing's own alpha had kept it
at 1); a giver across the border is dimmed on its button, so its ring and its glyph go together (MID x its own
`NEAR_ALPHA`, as the neighbours' spots); the escort route dots, the selection ring and the giver hover ring stay at
full (they are inside the marks' frame and not classed). Without `SetIgnoreParentAlpha` the Look switch is greyed
("Not available in this client") and `/candle fade` says `marks: even (the client lacks SetIgnoreParentAlpha)`; the
fallback that fades the parts beside the marks' chain (review-fade-2 SF4) is built only if the owner sees "even".
`fade_mock` also runs neighbours_mock's Alterac state (the neighbours' spots and givers, Hillsbrad's own spots, away
and back mid-fade) and checks the flags, that only the marks' frame and the holders ever ignore their parents, and
no EnableMouse on the lifted frames.
