# One window: the old views removed (2026-11-18)

The owner, after using the rebuilt window in game: "Can you completely remove the old view and make the candle look
view the new standard view Its actually at a point now where I like it". Done off-game; **nothing here has been seen
in game**. `Box.lua` is a new `.toc` file: **the game must be restarted** (a `/reload` is not enough). A copy of
`KoboldsCandle/` and `tests/` as they were just before is at `WowMerch/_agents/before-old-view-removal`.

## 1. Files

Deleted from `KoboldsCandle/` and the `.toc` (13): `CandleUI.lua` (the old kit, `NS.UI`), `CandleShell.lua` (the old
window, pages, rail, Character dropdown), `QuestTable.lua`, `PaneQuest.lua`, `PageZones.lua`, `PageNow.lua`,
`PageGoals.lua`, `PageWeb.lua`, `PageSearch.lua`, `PageSettings.lua`, `CandleEntry.lua`, `Kit.lua`, `LookTest.lua`.

Added:
- `KoboldsCandle/Box.lua` (`NS.Box`): the quest box's content logic moved unchanged from `LookTest.lua`
  (`env`, `zone`, `zoneName`, `stateWord`, `tagged`, `tagText`, `spots`, `chainBlocks`, `boxBlocks`, `NOTE_KINDS`,
  `WORD`, `ICON` and their helpers). Logic only: it reads DB / Model / Rules / Chains / Xp and the character's env
  (`NS.env`); no client call. One change: `Box.env` no longer asks `NS.viewChar` (the old Character dropdown).
- `tests/lua/box_test.lua` (101 checks): the box checks of the old `look_mock.lua`, moved with the code (each state,
  the page's order, rewards, the chain folded and unfolded, same-named tags, requirements against "Keep in mind",
  More details, spots; the real data: every quest of the start zone builds its box, 788, 2, 102, 3569).
- `notes/standard-window.md` (this file).

Changed:
- `Skin.lua`: took over from `Kit.lua` what the window used: `Skin.template` (template probe), `Skin.item` /
  `Skin.onItem` / `Skin.itemArrived` (item name, quality, icon, load request), `Skin.qualityColour`,
  `Skin.markAtlas` (tick / cross atlases), `Skin.tipShow` / `Skin.tipHide` (our lines on `GameTooltip`, else a small
  box of ours, now built of font strings in our narrow face), and `Skin.record` now writes `collect.look` itself
  (`v = 4`: every probe line, templates, items, marks, tooltip, day, build; Kit's font-face and palette probes are
  gone with it). Nothing of the look test's looks, sizes, palettes or canvases came over.
- `Window.lua`: reads `NS.Box` and `Skin` instead of `NS.Look` / `NS.Kit`; defines `NS.toggleWindow` (so `/candle`
  alone opens it), `KoboldsCandle_Toggle` (Bindings.xml), `KoboldsCandle_OnCompartmentClick` (the `.toc`'s
  AddonCompartmentFunc) and the binding labels; the minimap button moved here from `CandleEntry.lua` (left click
  opens / closes, drag moves it; settings `minimap.angle` / `minimap.hide` as before, read through `rdObj` /
  `rdNum` / `rdBool`); `/candle minimap on|off` is new (the button's on / off switch lived on the Settings page);
  `/candle look3` is gone; the look help names `/candle` alone.
- `CandleMap.lua`: no `NS.UI`: the Up and Clear pins buttons are plain buttons (the window hides both), the
  tooltip anchors right of its owner, a pin's right click removes it (its menu is gone), a giver's right click only
  works out the menu's items (`map.lastMenu`; nothing pops up), the hover line no longer says "Right click: more";
  the map is drawn for the character playing (no `NS.viewChar`).
- `Pins.lua`: no `NS.UI` (the small panel's Clear pins is a plain button); the Settings card is gone and
  `/candle pins` says the two settings (`world on|off`, `art candle|plain`) and their state; the "at most 100
  pins" and world-map messages go to chat (no notice bar any more).
- `Chat.lua`: the copy window is our plain frame with its own background and Escape (it borrowed the old kit's
  window); `/candle find`'s help points to `/candle look find`.
- `Collect.lua`: the Data card is no longer put on a Settings page (`Collect.dataCard` and `Collect.summary` stay;
  `/candle collect` prints the same summary).
- `KoboldsCandle.toc`: 26 files; comment block rewritten: data, DB, Core, logic, Game and the collectors, Skin, the
  map and pins, Box, Window.
- Tests adapted: `toc_mock` (26 files and the order; every removed file absent from the `.toc` and the folder;
  `NS.UI` ... `NS.shellCommands` nil; `/candle`, the key binding and the compartment open and close the window;
  removed words answer "unknown command"; the help lists what exists), `window_mock` (no look3; `/candle` alone),
  `goals_mock` (the Goals page's checks cut; the Goals logic and the chat words kept), `now_mock` (the Now page's
  and the Settings cards' checks cut; Now's logic, the level-up line, the real data kept), `map_mock` (the giver
  menu's items through `map.lastMenu`; the Map pins card replaced by `/candle pins world`), `where_mock` (reads
  `Model.questDetail`'s Objectives rows directly instead of the pane; the pane's button and Web checks cut),
  `collect_mock` (the Data card through `Collect.dataCard`; the "real shell" section cut), `picture_scenes.lua`
  (look scenes removed), `test_picture.py`, `notes/picture.md` (scene list).
- Deleted tests: `shell_mock`, `pane_mock`, `zones_mock`, `web_mock`, `search_mock`, `ui_test`, `look_mock`, and the
  helper `fixtures_zones.lua` (only `zones_mock` and `where_mock` used it).
- Untouched in behaviour: `DB`, `Core`, `Rules`, `Xp`, `Labels`, `Chains`, `Graph`, `Model`, `Where`, `Now`, `Query`,
  `View`, `Game`, `Goals`, `Counts`, `Survey`, `Mine`, `MineIds`, `Alerts`. (`Core.lua` needed no change: `/candle`
  calls `NS.toggleWindow`, which `Window.lua` now defines. `Now.lua` keeps two comments naming the old table and
  pane; `Counts.lua` keeps its guarded `NS.viewChar` branch, which now always falls back to the character playing.)

## 2. What a player could do before and can no longer do anywhere

- **The Now page**: "Here" (this zone's quests by state) and "At your level" (zones with quests at your level,
  with counts, levels, XP and done / total), and its summary counters. (`/candle zone` and `/candle count` in chat
  remain; the window shows one zone at a time.)
- **The Zones page**: the zone table with sortable columns (zone, levels, done / total ...), and the quest table with
  its filters (Everything / Can take / In your log / Done) and columns. The window has one zone's list with
  "Show done and not for you" and a zone picker.
- **The Goals page**: My goals and the Chains view (every chain with its progress, the checklist, copy the
  selected goal). Goals themselves stay: `/candle goal`, `/candle goal remove`, `/candle goals`, `/candle copy`.
  Setting a goal from the window is not possible (the old pane's "Set as goal" button).
- **The Web page** (`/candle web`): the graph of what comes before and after a quest.
- **The Search page** (`/candle search`): one search over quests, people and items with a result list in a window.
  Left: the window's search box (quests and quest givers, in the zone, then "Elsewhere") and `/candle find` in chat.
- **The quest pane's buttons**: "Mark done", "Ignore" / "Stop ignoring", "Set as goal", "Web". Marks already saved
  are still read (an ignored quest stays ignored), but nothing in game sets or clears them now.
- **"Pin on map" for where an objective is** (the pane put a Pin on map button on each zone under "Where to find",
  pinning up to 25 spots of a mob, object or vendor). The window pins only the quest's start and end. The logic is
  still there (`Model.questDetail`'s place rows carry the pin spec, `Where.pinEntry`, `Pins.add`), so it can come
  back as a button in the box.
- **"+ N more sources"** under Where to find unfolded in the pane; the window lists the first few only.
- **The Character dropdown**: showing another saved character's quests (`NS.viewChar`). The window shows the
  character playing.
- **The Settings page**: "Look" (Blizzard look / plain look, row size, minimap button), "Quests" (only my faction,
  hide ignored, how many levels ahead count as "soon", the level-up line in chat), "Reset", "Map pins", "Data".
  Kept another way: the minimap button (`/candle minimap on|off`), the pins' settings (`/candle pins world|art`),
  reset (`/candle reset`), the collector's summary (`/candle collect`). **Not settable any more**: the "soon"
  distance (levels ahead that count as soon, default 3, still used by the logic) and the level-up line in chat
  (default on, still used): each keeps its saved value. "Only my faction" and "hide ignored" were read by the old
  pages alone, so they have no effect now (the window follows View.lua's own rules for both).
- **Commands that drove the old window**: `/candle tab <page>`, `/candle print` (the page as text), `/candle window`,
  `/candle size`, `/candle skin`, `/candle ui [gallery]`, `/candle search`, `/candle web`, `/candle look3`.
- **The minimap button's right-click menu** of the old pages ("Hide this button" is now `/candle minimap off`).
- **The map's giver dots** and their right-click menu (Show route, Pin on map for a giver), the map's own Up and
  Clear pins buttons, and a pin's right-click menu (a right click now removes the pin straight away). The window
  draws its own markers; the breadcrumb goes up a map; `/candle pins clear` clears.
- **The look tests**: `/candle look3` (Game style / Flat frames, the numbered hub circles, the bands, the font-face
  switch).

## 3. Commands and entry points

Kept: `/candle` (open / close the window), `/candle look` (the same, and `look zone|quest|find|more|parts|print`),
`/candle icons`, `/candle marks art|glyph`, `/candle minimap on|off` (new), `/candle pins [clear | world on|off |
art candle|plain]`, `/candle quest`, `/candle zone`, `/candle count`, `/candle chain`, `/candle find`, `/candle copy`,
`/candle goal`, `/candle goals`, `/candle collect`, `/candle survey`, `/candle mine`, `/candle reset`, `/candle help`.

Removed: `/candle tab`, `/candle print`, `/candle window`, `/candle size`, `/candle skin`, `/candle ui`,
`/candle search`, `/candle web`, `/candle look3`.

Entry points kept: `/candle`; the key binding (`Bindings.xml`, `KoboldsCandle_Toggle`); the addon compartment
(`KoboldsCandle_OnCompartmentClick`); the minimap button (left click; drag). Removed: the minimap button's
right-click page menu.

## 4. Tests, scenes, pictures

- Test files: 41 before, **35 after** (7 deleted, `box_test.lua` added). Checks (the summary lines' counts added up):
  about 76,016 before, **74,030 after** (`ui_test` printed no count). `python tools/build.py --test`:
  **`tests: 35 passed, 0 failed, 0 skipped`**. `toc_mock` 239, `window_mock` 191, `box_test` 101, `goals_mock` 394,
  `now_mock` 86, `map_mock` 286, `where_mock` 62, `collect_mock` 10,024, `test_picture` 144.
- Scenes, every report clean (0 unresolved, 0 calls the stand-in lacks, 0 over the box, 0 outside, 0 zero size):
  candle-list 59 text / 156 rect / 36 texture; candle-quest 53 / 89 / 33; candle-marker 60 / 156 / 36; candle-icons
  110 / 75 / 206; candle-glyph 80 / 156 / 15; candle-noart 82 / 166 / 13; candle-noart-icons 149 / 182 / 159;
  candle-objectives 56 / 77 / 48; candle-bags 55 / 93 / 33.
- Pictures before and after, compared pixel by pixel: `candle-list`, `candle-icons`, `candle-noart-icons` are
  identical; the others differ only in the search box's hint (a 85 x 15 px area): those PNGs had been drawn before
  the hint became "Search quests or quest givers". The move changed nothing that is drawn.

## 5. Lines of Lua in `KoboldsCandle/`

29,710 before, **18,573 after** (`wc -l *.lua`; `Consider.lua`, which is not in the `.toc`, counted in both).

## 6. Not resolved cleanly, and not confirmed on Forever

- The quest marks (done / ignore), the "soon" distance and the level-up line can no longer be changed in game
  (section 2); saved values are still read.
- `Collect.dataCard` and `Pins.panel` are kept but nothing draws them now.
- The template stand-ins of the picture tool that only the look test used are kept (a general library).
- The chat copy window is now our plain frame (a dark background, no title bar art or close button: Escape closes
  it). NOT seen in game.
- The minimap button is the same art as before (`INV_Misc_Candle_03`, `MiniMap-TrackingBorder`), never seen on
  Forever.
- Escape closes the copy window through `UISpecialFrames` (assumed, as for the window).

## 7. What the owner should do in game

1. Copy `KoboldsCandle` (with `KoboldDB` and `KoboldDB_Quests`) and **restart the game** (`Box.lua` is new).
2. Type `/candle`: the window opens (as `/candle look` did). Type it again: it closes.
3. The key binding (Key Bindings, AddOns, "Open or close Candle"), the addon compartment entry and the minimap
   button each open it.
4. Open a quest (the box is unchanged), `/candle icons`, `/candle help` (the list of words).
5. Say: anything missed from the old window (section 2 is the list).
