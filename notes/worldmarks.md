# Candle on the game's own map window: marks (M1) and the docked panel (D1), 2026-11-19

**M1-055 (2026-12-13):** `/candle map debug` was removed; `WM.debug()` stays for the tests.

**Slice S10 (M1-069, 2026-12-13): the candle button and its menu are gone from the game's map**, with
`/candle map button x y` / `button reset` and the menu's "game" half (Open Candle, the level-up line, Soon, the minimap
button: each is still a Settings row). What is ours on the game's map now: the marks below (on its canvas) and ONE
"Compendium" button at its top left (`WM.wikiButton`, `WM.pressCompendium`, place `WM.BUTTON` 44, -10; `notes/wiki.md`
"The map"). The layer switches live in Candle's window's Marks menu. `worldMap.bx` / `by` are left unread. Where the
sections below describe the candle button, its menu or `map button`, they no longer hold.

**Since the same evening (item MAPS, section 9 below): the docked panel (D1, `WorldPanel.lua`, `/candle panel`) is
retired, and what is drawn on a map is ONE model (`Marks.lua`) that both the game's map and Candle's own map draw.
Sections 1 to 8 are the record of the first build; where they describe the panel, they no longer hold.**

One Opus agent, in its own copy of the tree (`_agents/overlay/world/kebolds-candle`); `notes/overlay-plan.md`
section 8, items M1 and D1. **Off-game tests only. Nothing here has been seen in game.** Three new `.toc` files:
**the game must be restarted** (a `/reload` does not load a new file). Nothing committed, nothing copied to the game.

## 1. What it does

- **Marks on the game's map** (`WorldMarks.lua`): on a zone map Candle knows, its quest givers ("!" in the quest's
  colour, blue for repeatable, the count beside it), the turn-ins of the log's quests ("?" ready, three dots not
  finished) and small coloured dots where the log's quests' objectives are (one colour a quest, from a fixed list of
  eight, by the quest's place in the log; a dark rim). Same art and sizes as Candle's own map (22 px marks). Frames
  of ours, children of the map's canvas, as Pins.lua's flame pins (which stay, drawn above).
- **The candle button** (`WorldMap.lua`; gone with slice S10, see the top): a small flame on the map window's top left (a child of `WorldMapFrame`,
  hung on the canvas's parent so it does not move when the map is dragged). Left click: a menu of ours with a tick per
  layer, "Candle's marks on this map", "Candle's panel", "Open Candle", and three settings of the old settings page
  (Level-up line in chat, Soon: within N levels (click cycles 0, 1, 2, 3, 5, 8, 10), Minimap button). Right click: all
  of Candle's marks off / on.
- **Candle's panel beside the map** (`WorldPanel.lua`): the same list and quest box component Candle's window holds
  (`Panel.lua`), in a frame of ours fixed outside the map window's right edge (2 px gap, 384 wide, the window's
  height). It follows the map shown; on a continent or the world it says "Pick a zone on the map to see its quests".
  It lists In your log (the zone's; back since the owner's first look, 2026-11-19: "We definitely want that"), You
  can take, Might be for you, Not yet (and done with the chip); only "In your log, elsewhere" is left out. A strip at its foot switches the mark layers. Its own state: what it shows is independent
  of Candle's window.

## 2. Files

| File | What |
|---|---|
| `KoboldsCandle/WorldMap.lua` (new) | the adapter (every access to the game's window), settings, hooks, quest-event coalescing, the other-addon line, the candle button and menu (since S10: the Compendium button), `/candle map` |
| `KoboldsCandle/WorldMarks.lua` (new) | the marks and spots: sources, layers, caps, the one pool, hover and click |
| `KoboldsCandle/WorldPanel.lua` (new) | the docked panel: host, follow, room check, foot strip, `/candle panel` |
| `KoboldsCandle/KoboldsCandle.toc` | the three files after `WindowEntry.lua` (comment lines 14 to 16 in the block) |
| `tests/lua/world_stand.lua` (new) | a STRICT stand-in of the map window (survey_map_mock's technique; that file is unchanged) with junk answers on demand |
| `tests/lua/world_mock.lua` (new) | 173 checks (section 5) |
| `tests/lua/toc_mock.lua` | 33 files, the order, `WorldPanel.lua` last, the namespaces, `/candle map ...` and `/candle panel ...` run (291 checks) |
| `tests/lua/picture_scenes.lua` | scenes `world-marks`, `world-panel` |
| `tests/py/test_picture.py` | the two scenes held to the whole layout report, plus what each must show (217 checks) |

Small additions to files I do not own:

| File, line | Addition | Why |
|---|---|---|
| `Panel.lua` 15-16, 25-26, 111, 113, 119, 722 | `opts.hide = { [section key] = true }`; `Panel.items(state, env [, hide])` leaves those sections out; `P:Paint` passes `self.opts.hide` | the docked panel hides "log" and "elsewhere"; Candle's window passes nothing and is unchanged (its ten pictures are pixel-identical) |
| `tests/lua/picture_client.lua` 555 | `SetPassThroughButtons` joins the no-op mouse stand-ins | our giver marks call it; without it the report listed a call the stand-in lacks |
| `tests/lua/map_mock.lua` 80-83 | `IsVisible`, `GetCanvasScale`, `GetScale`, `IsMaximized`, `GetRight` added to its list of READS | map_mock loads the whole `.toc`; the adapter reads these (getters, not changes) |
| `tests/lua/map_mock.lua` 658-659 | the HookScript count on the world map is 4 (Pins' OnShow; WorldMap's OnShow, OnHide, OnSizeChanged), each once | was 1 (Pins alone) |

Not edited: `Pins.lua` (nothing needed moving: the adapter is new code in `WorldMap.lua`, written the way Pins and the
probe reach the map), `State.lua`, `Window.lua`, `WindowEntry.lua`, `Core.lua`, `Skin.lua`, and every file on the
do-not-edit list.

`.toc` order (33 files): ... `Box.lua`, `State.lua`, `QuestSheet.lua`, `Panel.lua`, `Window.lua`, `WindowEntry.lua`,
`WorldMap.lua`, `WorldMarks.lua`, `WorldPanel.lua`.

## 3. What the adapter assumes about the game's window (to check against the probe's answers)

Every call is read with `pcall` (the key) and called with `pcall`; a wrong type or junk value counts as missing.

| Call or field | Used for | Fall back when missing |
|---|---|---|
| `WorldMapFrame` (global) | everything | nothing drawn, no chat line (the map is not loaded yet); hooked when `Blizzard_WorldMap` loads |
| `WorldMapFrame:GetCanvas()` | the parent of every mark | nothing drawn; ONE chat line a session ("Candle cannot put its marks on the game's map (...); /candle map debug says what it found.") |
| canvas `GetWidth` / `GetHeight` | x / 100 * width, y / 100 * height (map units 0 to 100, top left origin) | "not laid out yet": nothing drawn this time, placed on the next show / map / zoom |
| `WorldMapFrame:GetCanvasScale()` | sizes divided by it (22 px stays 22 px on screen); merge distance (24 px / scale / width x 100 map units) | the canvas's own `GetScale()`, else 1 |
| `WorldMapFrame:GetMapID()` | the zone: `"m" .. id` when Candle has that zone | nothing of ours (and the panel's "pick a zone" line) |
| `C_Map.GetMapInfo(id).mapType` | type below 3 (cosmic, world, continent) shows nothing | no type: only Candle's zone record decides |
| `WorldMapFrame:IsVisible()` / `IsShown()` | no work while the map is closed | treated as closed |
| `HookScript("OnShow" / "OnHide" / "OnSizeChanged")` | refresh on show; room re-checked on size | no refresh on that event (debug: `hooks:`) |
| `hooksecurefunc(WorldMapFrame, "OnMapChanged" / "OnCanvasScaleChanged")` | refresh on map change and zoom | recorded "missing"; marks refresh on show and quest events only |
| `WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel(type)` (getters) | `A.levels`: the game's pins have ABSOLUTE levels from 2000, the explored-area layer first and as large as the canvas (it hid our marks on every zone map, 2026-11-19). Spots at the area POI level + 1, givers + 2 to + 41, Pins' flames + 46, the button above every pin type + 20 | above the highest shown child of the canvas that is not ours (`WM.own`), read with `GetChildren` / `IsShown` / `GetFrameLevel`; else the canvas's own level + 50 / 60 / 100 / 150 (the first build's guess). `/candle map debug` line `levels:` says which |
| canvas `GetParent()` | where the candle button hung (since S10: the Compendium button) (the scroll area: does not move with the map) | the window itself |
| `WorldMapFrame:GetRight()`, `GetEffectiveScale()`, `GetWidth()`; `GetScreenWidth()`, `UIParent:GetEffectiveScale()` | room for the panel: right edge + (384 + 2) x scale <= screen width, in pixels; the window covering 98% of the screen counts as full size | anything not answered counts as room (the panel shows) |
| `WorldMapFrame:IsMaximized()` | full size: the panel hides | the covering test above |
| `C_QuestLog.GetNumQuestLogEntries` / `GetInfo(i)` (`GetQuestIDForLogIndex(i)`) | the log's order: colour and priority of spots | quest ids in number order |
| frame `SetPassThroughButtons("RightButton")` (ours) | a giver mark leaves the right button to the map | the mark takes both buttons (debug: `right click passes to the map:`) |
| frame `SetMouseClickEnabled(false)`, `SetMouseMotionEnabled(true)` (ours) | a spot shows its tooltip, takes no click | without the call: `EnableMouse(false)`, no hover on spots |
| `GameTooltip` (`SetOwner`, `ClearLines`, `AddLine`, `Show`, `Hide`) | hover lines, through `Skin.tipShow` as before | Candle's own small tooltip box |
| `C_AddOns.IsAddOnLoaded` / `IsAddOnLoaded` | the other-addon line (folders: Questie, pfQuest, ClassicCodex, QuestHelper, Carbonite) | no line |

`/candle map debug` prints all of it: the calls found, canvas size and scale (and where the scale came from), map id,
type and Candle's zone, window right edge and screen width in pixels, maximized, room for the panel, the hooks, the
marks and spots placed, frames in the pool, refreshes, whether the right button passes, where the button hangs,
another map addon, the last error.

## 4. Decisions and limits

- **Sources**: `View.markers(zone, env, { merge, unsure })` only, for givers and turn-ins; `Where.targets` ->
  `Where.spots(kind, id, map)` -> `Where.thin(..., 25)` per objective for spots. A marker's quests are kept to the
  layers switched on (each quest's layer from its row's mark: take, unsure, notyet, log, done); its mark and count
  then come from the quests kept. Hover words, levels and chain parts come from `View.rows(zone, env, { all = true })`
  (cached by View). Names through the rows (already tagged) or `Model.taggedName`.
- **The done layer draws nothing**: `View.markers` leaves the "Done or not for you" section out, and View.lua is not
  mine. The switch is kept (saved, in the menu and the strip; since S10, in Candle's window's Marks menu only). For it to draw, View needs an `opts.done`.
- **Spots are left out** for a quest whose state is "ready" (all done: hand it in) and for an objective the game
  counts as done. Only `role = "objective"` targets (not the "you will need" items).
- **One pool** of at most 300 frames: a frame is a giver or a spot as each refresh needs (a Button with both the
  mark and the two dot textures). Givers first, then spots: the quest open in Candle's panel on the map (else in
  Candle's window) first, then the log's order.
- **Sizes**: a mark 22 px, its frame 26 px, the count font 11 px, a spot 7 px with a 10 px rim, all divided by the
  canvas scale. The count font is set to 11 / scale every refresh: **a very small font size on a zoomed-in canvas is
  not known to be accepted by the client** (look at the counts at the closest zoom).
- **Merging**: View.markers merges markers closer than 24 px on screen, worked out again at every zoom (rounded to
  0.01 map units, so View's cache has one entry per distinct value).
- **Clicks**: left click on a giver mark: the docked panel, when shown, filters to that giver (one quest: it opens);
  else Candle's window opens at that zone, filtered. Right click: nothing of ours. A filter set from a mark whose
  quests are all "might be for you" is dropped by the State (its `filterIds` asks View.markers without `unsure`) and
  the whole list shows: a State matter, not changed here.
- **Quest events** (`QUEST_LOG_UPDATE`, `QUEST_ACCEPTED`, `QUEST_TURNED_IN`, `QUEST_REMOVED`, `PLAYER_LEVEL_UP`,
  `UPDATE_FACTION`) give one refresh 0.5 s after the first, only while the map is shown. In combat nothing changes:
  our frames are not protected.
- **The menu** closes on a second click on the button (no outside-click catcher, no Escape). Gone with S10.
- **The docked panel's head** still says "N for you now" counting the log's quests (Panel's own count line).
- Saved: `settings.worldMap = { on, take, log, spots, notyet, done, unsure, bx, by }` (bx, by left unread since S10) and `settings.worldPanel`
  (typed readers; junk is dropped and the default used).

## 5. Tests and pictures

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **38 passed, 0 failed** (37 before; new
`world_mock.lua`, 173 checks). `toc_mock` 291 (33 files), `map_mock` 286 (two checks changed, above),
`test_picture` 162 -> 217 (two scenes), `noauto_test` 34 files, every other count unchanged.

`world_mock.lua` pins: the guard itself; no work while the map is closed (load, login, a quest event); the hooks; a
known giver (Gornek, n:3143) at his canvas place at zoom 1, 2 and 4 with 22 px on screen; fewer marks zoomed out
(merged); hover lines (giver, a line a quest with its mark word, the hint; level and chain part; 14 quests -> 12 and
"+2 more"); spots: at most 25 an objective, one colour a quest by log place, the spot's place, the hover with the
game's count ("Cutting Teeth  3 / 12") and without; every layer through `/candle map <layer> on|off`, `map off|on`,
the status and debug lines; six quest events = one refresh after 0.5 s; in combat still refreshed; the map hidden:
no refresh and no panel paint; shown again: no new frame; a continent (nothing, the panel's pick-a-zone line), an
unknown map, another zone (the panel follows) and back; the panel host (a child of the window, TOPLEFT to its
TOPRIGHT + 2, 384 wide); no "In your log" in the docked panel and present in Candle's window, the same row tables in
both; independent states both ways; clicks with the panel shown (filter; one quest opens), off (the window opens at
the zone, filtered), absent; right click ignored; no room (right edge 1700 of 1920: hidden; asked for: the window
instead; the menu's entry: the window), room again, full size, windowed; the button's place, its menu (twelve
entries, ticks, a layer saved and drawn, the strip's chip follows and switches back, soon 3 -> 5, level-up line off,
close), right click all off / on, `map button 30 -40` and `reset` (the button, its menu and these words gone with S10); the caps (17 log quests of Durotar: a busy
objective thinned to 25, exactly 300 frames, a zoom makes 0 new frames); another map addon said once without its
name; junk saved settings read back as defaults and removed; no WorldMapFrame (every command, no error, then the map
loads later and is marked), no GetCanvas (one line, once; debug says so), no scale call and no GameTooltip (scale 1,
Candle's own tooltip), every getter answering junk (strings, nil, 0, -5, "12"): no error; the right button passed
through; without `SetMouseClickEnabled` a spot takes no mouse. After every part: no mutating call on any stand-in
Blizzard frame and their tables unchanged key by key.

Pictures (`python tools/picture.py --all`): the eleven existing scenes are **pixel-identical** to the baseline taken
before the work (`_agents/overlay/world/pictures-baseline`, PIL comparison). New: `world-marks` (the stand-in map
window, Tirisfal Glades for a level 8 Undead with three log quests: 8 giver marks, 75 objective spots in three
colours, the candle button with its menu open) and `world-panel` (the same with Candle's panel outside the right
edge: Tirisfal Glades, You can take 26, the Marks strip). Both reports clean: no unresolved region, no call the
stand-in lacks, no text over its box, nothing outside its parent or the window, nothing of zero size.

## 6. Commands

```
/candle map                         status: on / off and each layer, what was drawn last
/candle map on | off                all of Candle's marks on the game's map
/candle map <layer> on | off        take, log, spots, notyet, done, unsure (also takeable, objectives, turnin)
/candle map button <x> <y> | button reset    gone with slice S10 (the candle button's offset)
/candle map debug                   what the adapter found (section 3)
/candle panel [on | off]            Candle's panel beside the map (no word: the other way)
```

## 7. Lines for the owner's files (not edited here)

PLAN.md section 7:

```
- **Candle on the game's own map window (M1 marks, D1 the docked panel; 2026-11-19; `notes/worldmarks.md`; one Opus
  agent; off-game tests only, NOT seen in game)**: three new `.toc` files (33): `WorldMap.lua` (one adapter for every
  access to the game's map window, all guarded, `/candle map debug` prints what it found; the candle button and its
  menu; `/candle map`), `WorldMarks.lua` (givers, turn-ins and objective spots of the log's quests as frames of ours
  on the map's canvas, from View.markers and Where only; 22 px at every zoom, merged again by on-screen distance; at
  most 25 spots an objective and 300 frames, one pool; layers take / log / spots on, notyet / done / unsure off; done
  draws nothing until View.markers offers done quests), `WorldPanel.lua` (Candle's panel outside the map window's
  right edge, 384 wide, following the map shown, without "In your log"; hidden with no room or at full size, the
  button then opens Candle's window; `/candle panel`). Panel.lua gained `opts.hide`. Nothing of the game's is moved,
  hidden, sized or written to (pinned on a strict stand-in). Restart the game. 38 test files pass.
```

CHANGELOG.md `[Unreleased]`:

```
### Added
- Candle's quest marks on the game's own map: quest givers, turn-ins of your quests and where your quests'
  objectives are (a coloured dot per quest), the same size at every zoom; hover for the quests, click to see them
  in Candle. A candle button on the map chooses what shows (/candle map, /candle map debug).
- Candle's panel beside the game's map (outside its right edge): what the zone offers and the quest box, following
  the map you look at; it steps aside when there is no room or the map is full size (/candle panel).
- Three new files: restart the game.
```

CLAUDE.md: "The `.toc` lists 30 files" (or 26, as it still says) becomes "33 files", and after `WindowEntry.lua`
(...) add "then the game's own map window: `WorldMap.lua` (the adapter, the candle button, `/candle map`),
`WorldMarks.lua`, `WorldPanel.lua` (`/candle panel`; `notes/worldmarks.md`)".

## 8. What the owner should do and look at in game

1. Quit and restart the game (three new files), with the other quest addon still on.
2. Open the map on a zone you have quests in: marks under the right people (yellow "!", "?" for turn-ins) and
   coloured dots where your quests' monsters are; the same size zoomed in and out; marks merge when zoomed out.
   One line in chat says another addon also marks the map.
3. Hover a mark and a dot; left-click a mark (the panel on the right shows that person's quests); right-click a mark:
   the map's own right click should still work (say if it does not).
4. The panel on the right edge: does it sit flush outside the map, fit the screen, follow when you change the map?
   Switch the map to full size: the panel should step aside.
5. The candle button (top left of the map): its menu, a layer switched off and on, "Open Candle". (Gone with S10.)
6. Press the game's own track / share / abandon (then cancel) on a quest, in and out of combat: any "action blocked"?
7. Type `/candle map debug` and send the lines with two screenshots (windowed, zoomed in).

## 9. MAPS: one model, two maps, the tracked rule; the side panel retired (2026-11-19, late evening)

One Opus agent in its own copy (`_agents/own/maps/kebolds-candle`), item MAPS of `notes/own-window-plan.md` 4.2.
Off-game tests only; **nothing of this section is seen in game.** `Marks.lua` is a new `.toc` file and `WorldPanel.lua`
is gone: **the game must be restarted.**

### 9.1 What changed

| File | Change |
|---|---|
| `KoboldsCandle/Marks.lua` (new, logic only, after `View.lua`) | THE model of what a map draws: givers and turn-ins from `View.markers` kept to the layers and the tracked rule, objective spots from `Where`, the cap, the hover lines. No frame, no game call. |
| `KoboldsCandle/WorldMarks.lua` | places `Marks.build`'s model on the game's canvas; frame levels, sizes, pool, hover and click as before. The open quest is Candle's window's while the window is shown; a quest opened or closed there refreshes the game's map (a `State:listen` of ours). |
| `KoboldsCandle/WorldMap.lua` | `WM.LAYERS` = `Marks.LAYERS`; `WM.layer(key, host)` / `WM.layers(host)` (host `"window"` has its own default); the menu painter shared (`WM.newMenu(parent, host)`, `WM.paintMenuOf(menu)`, `WM.menuItems(host)`); the panel's entry, the room check (`A.room`) and the panel's debug line removed; `WM.openMarker` always opens Candle's window; `/candle map debug` gains `maximized:` and `tracked:` lines (`WM.trackLine()`). |
| `KoboldsCandle/Window.lua` | the map draws `Marks.build`'s model: givers as before plus the objective spots (`Win.view.places`; 7 px with a 10 px rim, at the marker canvas's level + 1, under the givers) from ONE pool of frames (a frame is a giver or a spot; the model caps them at 300); hover lines from `Marks` (`Win.giverTip`, `Win.spotTip`); a "Marks" chip at the right end of the breadcrumb opens the layer menu (`Win.marksMenu`); a layer switched anywhere repaints the marks scope only. |
| `KoboldsCandle/WorldPanel.lua` | deleted, with `/candle panel`, its menu entry, its checks and its picture scene. `Panel.lua` is untouched: its `hide` option has no user now. |
| `KoboldsCandle/KoboldsCandle.toc` | `WorldPanel.lua` and its comment line out, `Marks.lua` in after `View.lua` (still 33 files). |
| `CandleMap.lua`, `Pins.lua` | unchanged (nothing needed). |

### 9.2 The tracked rule (both maps, `Marks.shows` / `Marks.build`)

- A held quest's objective spots and its in-progress turn-in mark show only when `env.tracked[id] == true`.
- Its "?" once it is ready to hand in always shows.
- The quest open in Candle's quest box shows its places while open (on the game's map: only while Candle's window is
  shown), and its spots are drawn first (first under the cap).
- Quests that can be taken, not yet, might be: as before (their layers).
- `env.tracked == nil` (not known; Game.lua fills it in another work item): every held quest's places, as before.
- Merging happens in View before the rule: a merged marker whose quests are all left out disappears; one with some
  left out keeps the top kept quest's mark and colour, at the merged marker's place (as the layer filter did before).

### 9.3 Layers on both maps

The same saved switches (`settings.worldMap`); a layer never saved reads as its host's default. **Candle's own map
keeps "Not yet" (padlocks) on by default** (it drew them before it had layers), the game's map keeps it off; a switch
made on either saves it for both. "Candle's marks on the game's map" (`on`) is the game's map only. Candle's window's
menu has the six layers and that switch; the candle button's menu had the layers, its switch, Open Candle and the three
settings (the panel entry gone; the menu gone with S10).

### 9.4 Hover lines

The same rows on both maps from `Marks.giverTip` / `Marks.spotTip` (a row's `tone` is turned into a colour by the
host). Only the giver's last line differs, because a click does something different: the game's map "Click: show in
Candle", Candle's map "Click: list only these." The window's old giver lines ("!  [lv] name", "... and N more") are
replaced by the game's map's ("Can take: [lv] name 2/7", "+N more").

### 9.5 Tests and pictures

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **38 passed, 0 failed**. `world_mock` 220 ->
235 (the panel's checks out; new: a mark click opens the window at the giver / the quest, the window's Marks menu on
the same switch, both hosts' spots, giver and spot hover lines identical, tracked / untracked / ready / open quest /
nothing tracked / not known on both maps, the debug line, the marks scope, the window's cap and one pool of 300),
`window_mock` 351 -> 366 (a marked MAPS block), `toc_mock` 291 (33 files, `Marks.lua` placed, `WorldPanel.lua` and
`/candle panel` gone), `test_picture` 217 -> 236.

Pictures (`python tools/picture.py --all`), all reports clean (0 unresolved, 0 missing calls, 0 over the box, 0 outside,
0 zero size). Against the pictures before the work (PIL): `candle-icons`, `candle-noart-icons`, `candle-two-panels`
identical; the other eight `candle-*` scenes differ ONLY in the box (843, 100)-(894, 126): the new "Marks" chip at the
breadcrumb's right end (their characters hold no quest with spots on the map shown, so no spot appears). `world-marks`
differs in the menu (no "Candle's panel" entry; the scene's screen frame is the window's width now). New:
`candle-places` (Tirisfal Glades, level 8 Undead, 365 and 381 tracked of four held: 25 + 25 spots in two colours, the
"?" of the ready 370 at Executor Zygand, 12 marks) and `candle-places-menu` (the same with the Marks menu open).
`world-panel` is removed.

### 9.6 For the owner in game

Restart the game (one file added, one removed). Then: Candle's window on a zone where you hold quests: the coloured
spots and the turn-in dots of tracked quests only (until Track is built every held quest counts as tracked); the "?"
of a quest ready to hand in always; open an untracked quest: its spots appear while its page is open. The "Marks"
button top right of the map: its menu, a layer off and on (the game's map follows). On the game's map: a click on a
mark opens Candle's window at that person. `/candle map debug`: the `tracked:` line.

## 10. The reviews' fixes (2026-11-19, night)

One Opus agent in its own copy (`_agents/own/fixmap/kebolds-candle`), from `review/game-map.md` (GM1 to GM13) and
`review/waveA-maps-tips.md` (MT1, MT2, MT5, MT6, MT8; the map parts of MT14 to MT16). Off-game tests only; **nothing of
this section is seen in game.** No new `.toc` file: `/reload` is enough.

### 10.1 What changed

| Finding | Change |
|---|---|
| GM1 (high) | `WorldMarks` coalesces: a signal only marks the model dirty (or, for a zoom or size change, the scale) and ONE refresh runs on the next frame (`NS.after(0)`). A zoom re-places the frames already drawn for the new scale on the next frame (no model); the model (the merge by on-screen distance) runs once the scale has been still for `WorldMarks.QUIET` = 0.2 s. `WorldMap.levels()` reads the frame levels once per show (reset on show and hide); the button, the marks, Pins' flames and the probe share it. The probe places its squares once a frame (on the next frame) and again when the change settled. Stand-in counts, old -> new: the map opened (show + map + zoom in one frame) 3 -> 1 refresh; thirty scale steps over thirty frames 30 -> 1 refresh (plus at most one re-placing a frame); ten size changes 10 -> 1; a quest event and two layer switches in one frame 3 -> 1; frame levels read over that sequence 90 -> 1 (one more per new show). `WorldMap.listen` still calls its listeners at once (Candle's window repaints its own marks on "settings" synchronously). |
| GM2 | `SetPassThroughButtons` is never called while `InCombatLockdown()` answers true: frames made in combat wait and get the call on `PLAYER_REGEN_ENABLED` or at the next refresh out of combat. Without `InCombatLockdown` it is called as before, and said. The debug line says what was done: "yes (N frames)", "N frames made in combat wait for its end", "refused on N", "combat not known ...". |
| GM3, GM4, MT2, MT14 | The stand-ins deny by default: `world_stand.lua` and `survey_map_mock.lua` answer any method name not in their list of known getters with a function that records a violation. `CreateFrame(_, _, <stand-in>)` adds the frame to that stand-in's children (GetChildren on the canvas returns Candle's frames). `widgets.lua` gained `GetFrameLevel` (the level set, else the parent's) and `SetScale` / `GetScale`, OFF unless a test sets `KC_WIDGET_LEVELS = true` (only `world_mock` does). New checks read the frames: spot / giver / flame / arrow levels on both maps; frames shown = marks drawn after a layer goes off or the zone changes; Pins' flame and the probe's squares at the flame level and registered as ours; no climbing over our own frames on a second show; the mapType rule; the map already open when hooked; no spots for a ready quest or a finished objective; the open quest first with another quest tracked; the cap. |
| GM5 | Each frame of ours is given the scale 1 / (canvas scale) and placed at x / 100 x width x scale in its own units, as Blizzard's own pins are (`MapCanvasMixin:SetPinPosition`, wow-ui-source; not seen on Forever). Every part (art, dots, padlock, glyph, count and its offset) keeps its size on screen. A frame that refuses `SetScale` falls back to sizes divided by the scale. |
| GM6 / MT6 | `Marks.spotsOf` drops any spot off 0..100 (the data's "place not known" is -1, -1): both maps. `Marks.onMap(x, y)`. |
| GM7 | The candle button's menu hides when the map hides. (Gone with S10, the menu with it.) |
| GM8 | `Marks.build` cuts the givers from the START (the least useful) when over the cap; levels are giver + max(1, 39 - (total - n)): the last 39 (the most useful) each on a level of its own. |
| GM9 | The probe's mouse-call frame is made once and kept. |
| GM10 / MT15 | The `MAX_LEVEL`, `mapType` and scroll area comments say where the fact is from; the header lists what PLAN.md 7 records as seen. |
| GM11 / MT15 | The menus are painted inside `pcall` (`WM.menu`, every row's click, `WM.paintMenuOf`); an error is kept for the debug line ("last error: menu (...)"). |
| GM12, MT16 e | Removed: `WM.resetSaid`, `WM.lastError`, `WM.signals`, `WM.menuItems`, `btn.menuItems`, `btn.flame`, `M.pool`, `M.hideAll`, `M.logQuests`, `M.layerOf`, `M.filtered`, `M.SPOTS`, `M.SPOT_COLOURS`, `M.TIP_QUESTS`, `stats.levels`, `drawn.cw` / `ch`, `Marks.LAYERS[].short`; the saved `settings.worldPanel` is removed when read. Kept on purpose: the `OnSizeChanged` and `OnHide` hooks (a size change re-places, a hide closes the menu; `map_mock` counts them) and the `mapType < 3` rule (now under test). |
| GM13 c, e | Levels once per show (above); `View.objectives` once per quest in `Marks.spotsOf`. |
| MT1 | Verified with checks (the merge had wired it): a Track click in Candle, a shift-click on the row, and a change in the game's own tracker (`QUEST_WATCH_LIST_CHANGED` with `GetQuestWatchType`) each repaint BOTH maps' spots with no refresh by hand. |
| MT5 | `WorldMarks.watchWindow()`: `Window.onShown(fn)` when it exists, else `HookScript` OnShow / OnHide on Candle's window frame (ours). The open quest's places leave the game's map when Candle's window closes and come back when it opens again. |
| MT8 | A mark that lost quests to the layers or the tracked rule names only the people whose quests it still shows (`keys`, `givers`, `name` rebuilt from View.markers unmerged), and its hover ends "+N more of theirs not on the map (layers, tracking)" (`hidden`). |

### 10.2 Not done here (other files)

- GM13 a: `Pins.lua` and the probe still hook `WorldMapFrame` themselves. Moving them onto `WM.listen` breaks
  `map_mock.lua` (it counts Pins' own `HookScript` and fires its own `OnMapChanged` hook synchronously), and the probe's
  own test loads `Survey.lua` without `WorldMap.lua`. Both now read the levels through `WorldMap.levels`.
- GM13 b / MT16 a: the window's marker frames duplicate `WorldMarks`' (`Window.lua`).
- GM13 d: `A.logOrder` walks the log on every refresh; `env` carrying the log's order is `Game.lua`'s.
- MT8, the click: `State.filterIds` lists every quest of the people the mark names (it asks View.markers again by key),
  so a click can still list quests the mark hides; the hover now says how many. `State.filterMarker` keeping the
  mark's `ids` would make the click list exactly the mark's quests (`State.lua`).
- MT14: the mutation "a click on a spot of Candle's map filters by its index" cannot be caught: `Window.lua` sets a
  spot frame's `index` to nil, so the mutant behaves the same (a check that a spot click sets no filter was added).

### 10.3 Tests and pictures

41 test files pass. `world_mock` 279 -> 441 checks, `survey_map_mock` 459 -> 461, `test_picture` 316 -> 334.
Mutations (one line changed, the tests run): 36 tried against the new code, 35 caught; the survivor is the equivalent
one above. The reviewers' surviving mutations, each now caught: GM3 (`SetIgnoreParentScale`, `SetUserPlaced`,
`SetClampedToScreen` on their frames), GM4 a to j, MT2 (spots above givers on both maps, both hide-alls removed), MT14
(the open quest not first, done-objective spots, the cap). Pictures: `world-marks` now shows the marks with the menu
closed; `world-marks-menu` (new) is pixel-identical to the old `world-marks`; the other 18 scenes are pixel-identical
to before.

### 10.4 For the owner in game (`/reload`)

1. Open the map on a zone with marks; zoom in and out with the wheel: the marks keep their size and place during the
   zoom and merge or split once it stops. `/candle map debug`: the `marks:` line counts refreshes and re-placings.
2. Zoom out far and in close: the "in your log" dots, a padlock (the Not yet layer) and a count beside a mark stay the
   same size on screen (they used to grow when zoomed out). **SetScale on our frames is not seen on Forever.**
3. Open the map for the first time in a session during a fight, then leave combat: a right click on a mark still goes
   to the map. During the fight the debug line says "frames made in combat wait for its end".
4. Open a quest in Candle's window, close the window: its places leave the game's map; open it again: they come back.
5. Hover a turn-in person's mark with nothing tracked: the last line before the hint says how many of their quests
   are not shown.

## 11. MARKS2: places that say what they are (2026-11-19, night)

One Opus agent in its own copy (`_agents/own/lookmarks/kebolds-candle`), item MARKS2 of `notes/own-window-plan.md`
4.2b, after the owner looked at the window in game: "The dots are not that descriptive for the quest objectives when
multiple are out. the ... should just be a grey ? like when you cant turn a quest in", and "Cant see dead body on map".
Off-game tests only; **nothing of this section is seen in game.** No new `.toc` file: `/reload` is enough. Six new
`.tga` files in `Art` (if a sign shows as a green square after `/reload`, restart the game once).

### 11.1 What changed

| | Change |
|---|---|
| The grey "?" (`Skin.lua`) | `mark:progress` is the game's turn-in "?" (`questturnin`) **desaturated, drawn grey (`Skin.PROGRESS_GREY`, 0.70) at full strength** whatever the mark's colour key, on the rows, both maps, the key and the icon sheet. A client without `SetDesaturated` or without the atlas, and the glyph mode, draw our own "?" glyph in the same grey. The three dots of ours are gone. A ready quest keeps the yellow "?"; a **trivial (grey) quest ready to hand in is now yellow too** (grey says only "not finished"; the game draws every ready "?" yellow). |
| Badges (`Skin.badge(frame)`) | an objective place is a disc in its quest's colour (`dot.tga`), a dark rim, and a sign for what the player does there, drawn on the host's own pooled frame (no frame of its own): `obj:Set(kind, rgb, size [, mode])`, `obj:Ring(on)`. **17 units with the rim** (`Window.SPOT_PX`, `WorldMarks.SPOT_PX`; the sign 11, two thirds), between the old 7 px dot and a giver mark (22), still on the spot level under every giver. The sign: the game's cursor icon for the action when the client has the atlas (`crosshair_attack_32`, `crosshair_lootall_32`, `crosshair_interact_32`, `crosshair_speak_32`, `crosshair_directions_32`, then the `cursor_*_32` of the same; all listed in the client's atlas table of build 70938, none seen on Forever), else our own (`Art/sign_kill|loot|object|talk|go.tga`, dark on the disc). **The glyph marks mode (`/candle marks glyph`) always draws our signs**: the owner can compare the two with one command. The registry records `spot:<kind>` and `corpse:you` for `/candle look parts` (`Skin.extraKeys`; not on the icon sheet, whose grid is `WindowEntry.lua`'s). |
| Kinds (`Marks.kindOf`) | `spot.kind`: an NPC objective -> kill; an object objective -> object; an item that drops -> loot; an item found in an object -> object; an item sold by someone -> talk (go and talk to the seller); a kill credit -> talk / go when the data's objective text says speak, talk ... / explore, scout, find ... (12 kill credits a side in the shipped data, nearly all without a text: they read as kill). |
| Spread (`Marks.SPREAD` = 2 map units) | a badge is 17 px where a dot was 7, so 25 spawns of one camp drew one blob: within one objective a spot closer than 2 map units to one already kept is left out (after `Where.thin`'s 25). In map units, so both maps draw the same model. Tirisfal's Fields of Grief: 25 -> 6 badges, The Scarlet Crusade 25 -> 5. On a small map (the stand-in game map, 468 px) badges still touch. |
| Colours (`Marks.colourOf(questId, env, zoneKey)`) | colours are handed out in the log's order **to the quests that have places on the map shown** (`model.colours`), so two quests on one map share a colour only past the eight of the palette; the quest open in Candle's box, shown only because it is open, takes the colour after the tracked ones (opening it moves no other quest's colour). `colourOf` answers from the last model built for that zone while the env (table and `NS.envVersion`) is the same, else works it out the same way (no frame, no cap) with what the last build used (spots layer, open quest, log order). It returns `{ r, g, b }` with `.r .g .b` too; nil when the quest has no place drawn there. A quest's spots on both maps share the palette's own colour table. |
| The key (`Window.lua`) | after the marks, the kinds of place on the map (from `model.kinds`), each a 16 unit badge in one quiet colour and its word (kill, loot, use or open, talk to, go to), then up to four quest kinds of the list; the line clips at its end as before. `view.key` names them `place:<kind>`. The in-progress entry is the grey "?". |
| Hover (`Window.lua`, `WorldMarks.lua`) | `state.hover` (scope `hover`, LIST2's `setHover` in `State.lua`) rings that quest's badges (`pin_ring.tga`, gold) and its turn-in mark (a ring under the giver mark that holds it) on Candle's map: `paintHover` shows or hides rings on the frames already placed, no model, no placing, no map layout (`counts.hover`; `view.hovered` = quest, places, marks). A badge entered / left on either map calls `state:setHover(questId)` / `setHover(false)` when `type(st.setHover) == "function"` (`Win.hoverQuest`, `WorldMarks.hover`); without it nothing is called. The game's map draws no rings. |
| The body (`Window.lua`, `WorldMap.lua`) | read only when `UnitIsDeadOrGhost("player")` is true (or cannot be read): `C_DeathInfo.GetCorpseMapPosition(map shown)` (API documentation only), a vector (`GetXY` or x / y, 0..1). Drawn on the marks' canvas at level +230 (above the flags +210 and every mark, under the character's marker +250), 26 units: the game's headstone atlas when found (`Navigation-Tombstone-Icon`, `deathrecap-icon-tombstone`; from the atlas table), else ours (`Art/tomb.tga`, light on a dark disc), with a "Your body" label. Placed by the character marker's own ticker (0.1 s, only while the window is shown) and on `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST`, `CORPSE_IN_RANGE`, `CORPSE_OUT_OF_RANGE`, each registered on its own (a refused one is recorded). Not on the map shown: the character's own zone's map is asked once more; found there, the status line ends "Your body is in <zone>", else "Your body is not on this map". Nothing for a living character. `/candle map debug` gains `body: UnitIsDeadOrGhost: ...; call: ..., last answer: ...; drawn: ...; events: PLAYER_DEAD yes, ...` (`Window.corpseDebug`). |
| Art (`tools/make_art.py`) | writes `sign_kill` (crossed swords), `sign_loot` (a tied sack), `sign_object` (a cog), `sign_talk` (a speech bubble), `sign_go` (a pennant), `tomb` (a headstone), 64 x 64 white masks like `dot.tga`; `tests/py/test_art.py` checks each against the script, centred, clear of the corners, the five different. `tools/picture.py` draws any `Art\sign_*` / `Art\tomb` by its own file (one entry added). |

### 11.2 Tests and pictures

`KOBOLD_DB=... python tools/build.py --test`: **41 passed, 0 failed**. `window_mock` 529 -> 582 (a `==== MARKS2` block
before "no automation": the grey "?" in both modes and without `SetDesaturated`, the trivial ready "?" yellow, rows and
key; every kind rule; badges, signs, size, level under the givers, at most 25 an objective, the spread; the key's kinds;
colours handed out per map, `colourOf` against every badge and with a fresh env, untracking and opening moving no other
colour; hover rings with no model / placing / layout, a badge's enter and leave, no `setHover`; the body alive / dead /
by the ticker / on another map / by the events / its debug line / no call). Existing checks changed because the change
made them wrong: the three-dots checks (art, green, sheet row, glyph) now check the grey "?", and "a spot is 10 units"
now `Window.SPOT_PX`. `world_mock` 456 -> 472 (badges and their signs on the game's map, size at zoom 2, colours equal
to `colourOf` and Candle's map, hover through Window's state, the guard clean); "a spot 10 px" now `SPOT_PX`, and the
three cap scenarios set `Marks.SPREAD = 0` (the spread alone keeps those 17 quests under 300). `test_art` 5 -> 7 runs,
`test_picture` 348 -> 410 (the places scenes count badges and any spot count; four new scenes). Run against the five
files as they were (copied from the other agent's copy): the new checks fail at once or stop where the new call is
missing.

Pictures (`python tools/picture.py --all`, every report 0 on every line). New: `candle-badges` (Tirisfal, five
tracked quests in progress: Rattling the Rattlecages kill, Fields of Grief use or open, The Scarlet Crusade loot, The
Chill of Death loot and talk, A Putrid Task loot; At War With The Scarlet Crusade ready: yellow "?" in its row and at
Brill; the key: take, turn in, in progress, not yet, kill, loot, use or open, talk to, then the quest kinds),
`candle-badges-hover` (the same with "Quests you can take" off, so the turn-in marks stand alone: a grey "?" at
Deathknell, the yellow one at Brill; 381 hovered: its five badges and its turn-in ringed), `candle-corpse` (dead: the
headstone with "Your body" over the badges, under the arrow), `world-badges` (the same badges on the stand-in game
map). Changed: `candle-icons` / `candle-noart-icons` (the "In your log" row is the grey "?"; its status text still
reads "three dots of ours": `WindowEntry.lua`'s), `candle-actions`, `candle-elsewhere`, `candle-foot`,
`candle-objectives` (rows in progress: grey "?"), `candle-places`, `candle-places-menu`, `candle-whole`,
`candle-whole-quest`, `world-marks` (badges, spread, the key's kinds). The rest are pixel-identical.

### 11.3 Not done here (other files)

- `WindowEntry.lua`: the icon sheet's "In your log" status says "three dots of ours" (hard-coded) and its grid has no
  row of the five badges; `Skin.extraKeys()` lists `spot:<kind>` and `corpse:you` for such a row (the sheet is full at
  716 high: five more cells need about 80 more).
- `State.lua` (LIST2): `setHover` itself; the window's checks use a stand-in of it.
- The game's map draws no hover ring (the brief asked for Candle's map); the badge's hover still tells the state.

### 11.4 For the owner in game (`/reload`)

1. Candle's window on a zone with several tracked quests: each place a coloured badge with a sign; does the sign
   read at your size? `/candle marks glyph` switches to our own signs (and the glyph "?"), `/candle marks art` back:
   which signs read better, the game's cursor icons or ours? A green square instead of a sign = the atlas or file is
   missing: send `/candle look parts` with a screenshot.
2. The rows and the map: a quest in progress is a grey "?", one ready a yellow "?". Is the grey clear enough on the
   map's tan?
3. Two quests on one map never share a colour (up to eight); the badges thin out (two map units apart).
4. Hover a badge: its tooltip as before; with the new list, its row lights; hover a row: its badges and its turn-in
   ringed in gold.
5. Die: the headstone and "Your body" on the map; as a ghost on another zone's map the status line says where the
   body is. `/candle map debug`: the `body:` line (does `C_DeathInfo.GetCorpseMapPosition` exist, what it answered,
   which events were accepted).
