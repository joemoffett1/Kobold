**REMOVED on 2026-12-13** (`WikiProbe.lua`, its `.toc` line, the `wiki probe` words of `/candle wiki`, its test `tests/lua/wiki_probe_mock.lua` and the throwaway folder `probe/KoboldsCandle_ProbeLoD`): it had answered (the owner ran it 2026-12-13, below), its test canvas put a broken frame in the owner's game, and its gated "map move" moved the game's own map window, which the hard rules forbid and the owner never approved. Its saved answers (`collect.wikiProbe`, 23 KB of the owner's 3.8 MB file) are dropped at the next load (`Core.lua`). This note stays as the record. A copy of the removed files is in `WowMerch/_agents/removed-wikiprobe-2026-12-13`. M1-055 checked the same day: nothing in the addon reads or writes `collect.wikiProbe`; the drop at load is now one entry of `NS.DEAD_KEYS` in `Core.lua`.

# The wiki probe (`/candle wiki probe`, ticket M1-032), 2026-12-12

Short version: one throwaway, look-only command that asks the game client seven questions the Compendium is built
on, saves the answers, and prints a short summary. Built and tested off-game only; **not run in game yet**. Stage 0 of
`docs/work/kobolds-compendium/research/in-game-prototype-plan.md` (in the WowMerch folder). Code:
`KoboldsCandle/WikiProbe.lua` (after the pattern of `TerrainProbe.lua`); test: `tests/lua/wiki_probe_mock.lua`.

```
/candle wiki probe            run it (out of combat): quick answers saved, the test box opens
/candle wiki probe show       print the saved answers (also after a /reload)
/candle wiki probe off        close the test box (so does its Close button)
/candle wiki probe pins       our pins on the box's map again (its Pins button)
/candle wiki probe floors     a dungeon's floors on the box's map (its Floors button)
/candle wiki probe map move   ONLY after you have said yes to it (question 3c below)
```

Saved under `KoboldsCandleDB.collect.wikiProbe` (the newest run), in
`WTF/Account/<account>/SavedVariables/KoboldsCandle.lua`. A `/candle survey` run leaves it alone. No player name or
GUID is saved. Every game call is checked with `type()` and run in `pcall`: a missing call is saved as
`{ missing = true }` or the word "absent", an error as `{ ok = false, err }`.

## The owner's steps

1. Install every Kobold DB folder (`KoboldDB`, `_Quests`, `_Maps`, `_Items`, `_Crafts`, `_Text`, `_World`,
   `_Collect`) and the new Candle: in `kobold-db`, `python build/install_parts.py --go` with the game closed. (Candle
   has a new file: the game must be restarted, step 3.)
2. For question 1: copy the folder `kobolds-candle/probe/KoboldsCandle_ProbeLoD` (two tiny files, a throwaway
   marked `LoadOnDemand`, nothing depends on it) into the game's `Interface/AddOns` folder, beside the others. Do not
   edit any Kobold DB `.toc`. Without the folder, question 1 says "untested". Delete the folder after the test.
3. **Restart the game** (steps 1 and 2 add files). Log in, stand somewhere quiet, out of combat. Type
   `/candle wiki probe`. **The game freezes for a few seconds** (on purpose: question 5 builds the whole drop index
   in one go; off-game that build takes about 0.5 s and 140 MB in LuaJIT, the game's Lua is slower) and its memory
   jumps for a while.
4. In the box that opens: **click the gold link** (chat says "the link click arrived" when it works). Look at the three
   pictures at the left. On the map at the right: **click a zone, right-click to go out, the mouse wheel, drag the
   map.** A second after the box opens, three gold squares (labelled AP, AC, AK) and three blue ones (BP, BC, BK) appear
   on the map, and two seconds after it opens the map shows Maraudon floor 1, then floor 2, then your zone again
   (3 s each). **Hover and click one gold and one blue square** (chat says "pin a ... click arrived" / "pin b ...").
5. **Press Pins** (the squares are put back on the zone shown), zoom and drag once more; **press Floors** and watch the
   map for 6 s (is a floor list shown at its top left?). Then press **Close**: chat prints the summary, with a line
   "answers: ...".
6. *Only if you said yes to 3c:* open the game's map (M), type `/candle wiki probe map move`, click a zone and
   right-click in it during the 20 seconds; it goes back by itself.
7. Type `/reload` (this writes the file). Send `C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\<account>\SavedVariables\KoboldsCandle.lua`
   (not the `.bak` beside it), and say what you saw on the map in the box (the squares, the dungeon floors, the floor
   list, the player arrow, flight points, zone names on hover) and in the three pictures.

`/candle wiki probe pins` and `/candle wiki probe floors` do what the two buttons do.

## The questions

| # | Question | How it is answered | Build on yes | Build on no |
|---|---|---|---|---|
| 1 | Does `C_AddOns.LoadAddOn` load a part marked `LoadOnDemand`? | For the throwaway folder `KoboldsCandle_ProbeLoD` (step 2), then each Kobold DB part: loaded, marked on demand, installed. The first one marked on demand and not loaded (the throwaway when it is there) is loaded and timed, and `tried.fileRan` says whether its file really ran (`debugprofilestop`, memory before and after). Also counts the client's own addons marked on demand (is the mechanism there at all). **No Kobold DB part ships marked on demand today**, so the test needs step 2 above; otherwise the answer is "untested". (Marking `KoboldDB_Text` instead would not answer it: Candle names it under `OptionalDeps`, so the game may load it at login anyway.) | Big parts (Text, World) load the first time the wiki needs them | Everything loads at login (about 25 MB is fine) |
| 2 | Do `\|H...\|h` links in a FontString fire `OnHyperlinkClick`? | The box's frame has `SetHyperlinksEnabled(true)` and an `OnHyperlinkClick` script; its line holds a `kc:creature:6784` link and an `item:2589` link. Each click is saved (link, text, button). | Wiki pages are text with clickable names | Links become rows or buttons |
| 3a | What does the game's map offer? (read only) | `WorldMapFrame`: protected or not, parent, size, the ScrollContainer, which of 21 map calls exist (`SetMapID`, `NavigateToParentMap`, `AcquirePin`, `AddDataProvider`, ...), its data providers named by the global mixin each was made from, its pin pools and active pins. `C_XMLUtil.GetTemplateInfo` for 9 templates (`MapCanvasFrameTemplate`, `WorldMapFrameTemplate`, floor and nav bar templates, pin templates). Every global `*DataProviderMixin`. `C_Map` floors of the current map. | (feeds 3b / 3c) | |
| 3b | Can a second map canvas be made from the game's template, with the game's data providers, and does it do what the base map does? | In the box: a frame of ours made from `MapCanvasFrameTemplate` (else `WorldMapFrameTemplate`), `SetMapID(the character's map)`, then `AddDataProvider` for exploration, highlight, area labels, group members (the player arrow), map links, flight points, dungeon entrances (each that exists). Every 0.25 s while the box is open: the canvas's map id (a click into a zone or out shows as a new id), its zoom scale, its pins per template. No click handler that acts is added: the probe records what the template does by itself; a hook on our own canvas logs each press (button, the map id and scale after it) and each wheel turn, so "a click arrived and did nothing" is told from "no click was made"; each press also saves the map it came from and whether it went into a child map (`into`) or out to the parent (`out`, by `C_Map.GetMapInfo().parentMapID`). The providers: the ones the template registers by itself (`canvas.defaultProviders`), then the list above plus every mixin name read off the real `WorldMapFrame.dataProviders` (3a), each "added" / "absent" / "refused: ..." / "the template has it already". | The Compendium embeds its own canvas of the game's map; our pins go on it through `AcquirePin` / data providers | 3c, else the fallback of M1-036: the game's map window with our frame and pins, pages beside it |
| 3d | Do our own pins work on the second map? (Pins button; once by itself 1 s after open) | Three spots on the zone shown: the character (`C_Map.GetPlayerMapPosition`, else 0.3, 0.7), the centre, a corner (0.1, 0.1). **(a) gold, the game's pin API** (what `WorldMarks.lua` does NOT use: it puts plain frames on `WorldMapFrame:GetCanvas()`): a data provider of ours (`CreateFromMixins(MapCanvasDataProviderMixin)`, else a plain table) added with `AddDataProvider`; its `RefreshAllData` calls `AcquirePin("KoboldsCandleProbePinTemplate", spot)`. The probe ships no XML, so that template does not exist: AcquirePin is handed a pool of ours under that name in our canvas's `pinPools` (our frame), whose frames take `MapCanvasPinMixin` and our `OnAcquired` / `OnMouseEnter` / `OnClick`. Saved: template, mixin, the provider's calls (`OnAdded`, `RefreshAllData`, `OnMapChanged`, ...), pins acquired. **(b) blue, plain frames**: children of the scroll child (`GetCanvas()`), anchored at `x * width, -y * height`, frame level from the pin level manager (`PIN_FRAME_LEVEL_AREA_POI`) else the parent's + 50, size kept at 16 px on zoom (the place is the anchor's). For every pin: shown, its screen centre turned back into map units every 0.25 s (`drift`, the largest distance; `scales` / `pans`: how many zoom levels and drags it was sampled at), mouse-overs, clicks. On a map change: (a) `hiddenOnZoneChange` (did the provider take them away), `backOnReturn`; (b) `stayedShownByThemselves` (plain frames do; the probe hides them). | The Compendium's pins go in through a data provider of ours with an XML pin template | Plain frames on the scroll child (as `WorldMarks.lua`), hidden by our own map check |
| 3e | Does the second map show a dungeon's floors? (Floors button; once by itself 2 s after open) | Maraudon's floor maps from the shipped `KoboldDB_Maps` (`KoboldDB.raw.maps.dungeonFloors[349]`: 280 and 281, from a later game version's table, ~), else Scholomance, Blackrock Depths, else 280 / 281. `C_Map.GetMapGroupID` and `GetMapGroupMembersInfo` (map, name, height of each floor), `GetMapInfo`, `GetMapArtLayers`. `SetMapID(floor 1)`: the id the canvas keeps, its active detail tiles; 3 s later `SetMapID(floor 2)` by script; 3 s later back to the zone it showed. The floor list: whether our canvas has overlay frames (`overlayFrames`), how many the real map has (read only), and a frame of ours made from `WorldMapFloorNavigationFrameTemplate` on our canvas, `Refresh()` after each floor, shown or not. | The game's floor list on our map | Draw our own floor buttons from `GetMapGroupMembersInfo` |
| 3c | Can the game's own map window be put inside our window and still take clicks? | **Gated: it breaks the hard rule "on the game's frames only read, create children, hook" and needs the owner's yes before he runs it.** Refused in combat, with the map closed, or when `WorldMapFrame` is protected. Saves its parent, every anchor, scale, strata and level; `SetParent` to a frame of ours, anchors it inside, records map changes for 20 s; puts everything back after 20 s, at once when combat starts or the map is closed, or with `/candle wiki probe map back`. Then `/reload` (moving a game frame can taint it until a reload). | The Compendium holds the game's own map window | 3b, else the fallback |
| 4 | Memory and login time with every part installed | `collectgarbage("count")`; `UpdateAddOnMemoryUsage` then `GetAddOnMemoryUsage` per Kobold DB part, Candle and Shiny; the finest clock (and memory) when Candle's file ran, at `PLAYER_LOGIN` and at `PLAYER_ENTERING_WORLD`. The parts load before Candle, so their own load time is not measurable from here; question 1's timed load is the per-part figure. | | Trim per the P3-034 table |
| 5 | Time to build "drops by creature" from the World part, in one go and in 5 ms slices | One go: `W.reset()`, then `W.dropsFrom("kill", 6784)` timed (its first call builds the whole index), memory added. Slices: our own walk over the same two tables with `W.drops(item)` per item, 5 ms a slice, one slice a frame (`C_Timer.After(0)`): slices, worst slice, work and wall time, creatures. `W.reset()` after each. "part not installed" without `KoboldDB_World`. | Build it in the game, sliced | Precompute it in the workshop |
| 6 | Tooltips and pictures for things far away | `GameTooltip:SetSpellByID(133)` (lines, first line), `C_TooltipInfo.GetSpellByID(133)`, `GetItemByID(2589)`, `GetHyperlink("item:2589")`. Three `PlayerModel` boxes: `SetDisplayInfo(5585)` and `SetCreature(7380)` (one creature of the client's own Creature table, its display id from the same row), `SetCreature(6784)` (far, drew nothing in the faces probe); `GetModelFileID()` 1.5 s later. | Spell tooltips and pictures on wiki pages | Type icon instead of a picture; plain spell text |
| 7 | Does typing one letter over 41,500 names stutter? | 41,500 made-up names (built and timed apart), then one plain `string.find` pass for "a", "ar" and "mor", each timed, with its hit count. | Search on every letter | Wait for 3 letters, as Candle does |

## The yes / no answers (`wikiProbe.answers`)

Saved every 0.25 s while the box is open and at Close (`P.answers`), for a later agent:
`enterZoneByClick` (a left press went into a child map), `rightClickOut` (a right press went to the parent),
`zoom` (the canvas scale changed), `ourPins` (a and b: shown, in place across zoom / pan), `ourPinsHidOnZoneChange`,
`pinClicks`, `floors` (both floors taken, group id, floor list), `playerArrow`, `flightPoints`, `dungeonEntrances`
(the most active pins seen in `GroupMembersPinTemplate` / `FlightPointPinTemplate` / `DungeonEntrancePinTemplate`: a
pin there is not proof it is drawn, the owner's eyes confirm). "not tried" = the owner did not do it.

## What it changes (and does not)

- Default run: only frames of ours (the box, three model boxes, the canvas, six pin squares, the floor list made from
  the game's template). On our canvas (a frame of ours) it adds a data provider of ours and puts a pool of ours in its
  `pinPools`; it changes the canvas's map for the floors test and puts it back. On the game's frames it reads; it calls
  `GameTooltip:SetOwner / SetSpellByID / Hide` as every tooltip of Candle's does. It may load one Kobold DB part
  (question 1) and builds then drops the World part's caches (question 5). Nothing in combat. After Close nothing
  keeps running (the slices and the poll stop at the next tick).
- `map move` (3c) only: `SetParent`, `ClearAllPoints`, `SetPoint` on `WorldMapFrame`, then every saved anchor back.
- The test checks that the default run calls no changing method on the stand-in `WorldMapFrame`, and that the move
  test puts parent and anchor back in all three ways (combat, 20 s, map closed).

## Not known (assumed, to be seen)

- That `MapCanvasFrameTemplate` exists on Forever under that name (retail's); `WorldMapFrameTemplate` is a guess.
- That a canvas from the template navigates on click by itself; if the trail shows no new map id after clicks, the
  build adds the click handlers itself (`AddCanvasClickHandler`, `NavigateToCursor`, `NavigateToParentMap`).
- That the data providers work outside `WorldMapFrame` (some may expect its own fields); each refusal is saved.
- That Forever's `MapCanvasMixin:AcquirePin` takes a pool already in `pinPools` and calls the pin's
  `IsMouseClickEnabled`, `OnAcquired`, `OnMouseEnter`, `OnClick` as retail does; if it refuses, `a.err` says why.
- That the floor list template's mixin works with our canvas as its parent (it reads `GetParent():GetMapID()` in
  retail); it uses the game's dropdown code, so a `/reload` after the test is wise (step 7 does it).
- Maraudon's floor ids 280 / 281 come from a later game version's table (`~`); `GetMapGroupID` says whether Forever has them.
- Whether an optional dependency marked on demand is loaded at login anyway (question 1 records "marked on demand
  but loaded" when it is).
- `/candle wiki` is registered by `Chat.lua`; a later file that registers its own "wiki" word would replace it (Chat
  passes any word other than "probe" to `NS.Wiki.command` when that exists).

## When the answers are in

Read the saved record back into this note (a section "The answers"), tick the ticket's "Seen in game" line, and
remove `WikiProbe.lua`, its `.toc` line, `Chat.wiki`, the test and `probe/KoboldsCandle_ProbeLoD` (and the owner's copy of it), as was done for the faces probe.
**Not removed yet (M1-036, 2026-12-13):** it was kept for one more trial, `/candle wiki probe map2`, which the review
withdrew (below). Nothing is left to ask of it: it can be removed as above.

## Seen in game 2026-12-13 (the owner's run, client build 71346)

Read from the owner's saved file (`collect.wikiProbe`, run at 1797134719, closed by the Close button). It holds no
player name. Each line: the question, the answer, the evidence in the saved record.

| # | Question | Answer | Evidence (saved key: value) |
|---|---|---|---|
| 1 | Does `LoadAddOn` load a part marked LoadOnDemand? | **Yes**, 4.06 ms, the file ran | `q1.answer: "yes"`; `q1.tried: { part = "KoboldsCandle_ProbeLoD", ms = 4.06, fileRan = true, loadedAfter = true }`; `q1.api.loadAddOn: "C_AddOns.LoadAddOn"`; the client marks 11 of its 70 addons on demand |
| 2a | Do `\|H` links in a font string fire `OnHyperlinkEnter`? | **Yes** (3 enters) | `box.entered: 3`, `box.enteredLink: "item:2589"` |
| 2b | ... and `OnHyperlinkClick`? | **Not tried** (no click recorded) | `box.clicks: {}` (the script was set: `box.hyper.click.ok = true`) |
| 3a | The game's map | Not protected, parent UIParent, 1004 x 689, map 1454 (Orgrimmar) while closed; 39 data providers (35 named by mixin: AreaLabel, DungeonEntrance, FlightPoint, GroupMembers, MapExploration, MapHighlight, MapLink, Quest, ...); every one of the 21 calls asked for exists (SetMapID, NavigateToParentMap, NavigateToCursor, AddCanvasClickHandler, AddOverlayFrame, AcquirePin, AddDataProvider, ...); 55 global `*DataProviderMixin` (retail-era ones too: DelveEntrance, DragonridingRace, Garrison: a modern-engine client); `C_Map` present | `map.protected: false`, `map.parent: "UIParent"`, `map.size: 1004, 689`, `map.dataProviders.n: 39`, `map.has.*: true`, `map.providerMixinCount: 55`, `map.cMap.present: true`, `map.cMap.best: 1454`, `map.cMap.parent: 1414` |
| 3a | Templates | `MapCanvasFrameTemplate` and `WorldMapFrameTemplate` both exist (Frame, 1004 x 689); `WorldMapFloorNavigationFrameTemplate` exists (a DropdownButton, 120 x 25); `WorldMapNavBarTemplate` 300 x 34; `MapCanvasFrameScrollContainerTemplate` a ScrollFrame | `map.templates` |
| 3b | A second map from `MapCanvasFrameTemplate` | **Made but unusable.** It has no ScrollContainer: `SetMapID` raises at Blizzard_MapCanvas.lua:65 (the id is stored before the error, so `GetMapID` answers it); every `AddDataProvider` (35 asked) refused at line 192 (`dataProviders` nil). **It raised an error on every frame while shown**: the owner saw "a large number of errors", a blank map, and had to `/reload`. `WorldMapFrameTemplate` was NOT tried (the first template answered `SetMapID`) | `box.canvas.template: "MapCanvasFrameTemplate"`, `box.canvas.setMapID.err: "...Blizzard_MapCanvas.lua:65: attempt to index field 'ScrollContainer' (a nil value)"`, `box.canvas.tried[1].scrollContainer: false`, `providers.*: "refused: ...:192: ... 'dataProviders' (a nil value)"`, `box.canvas.hooks.on: "canvas"` |
| 3b | Clicks, wheel, zoom on it | **Not tried** (nothing could be clicked on a blank map) | `box.canvas.clicks: {}`, `wheel: 0`, `scales: {}`; answers `enterZoneByClick / rightClickOut / zoom: "not tried"` |
| 3d (a) | Our pins through the game's pin API | **No**: our canvas had no `pinPools`, and a pin template needs XML (the probe ships none) | `box.pins.a.answer: "absent: the canvas's pinPools (no pool of ours can be given)"`, `a.template: "absent: no XML pin template of ours"` |
| 3d (b) | Plain frames of ours | Placed 3 of 3, drift 0 over 65 samples, hidden on a map change and back on return **by us**. **But they sat on our own broken canvas frame itself** (`parent: "the canvas itself"`: no scroll child), which never moved: no zoom or pan happened (`scales: 0`; `pans: 1` is the first sample, not a drag). So this says nothing about the game's canvas. **Plain frames of ours on the game's own canvas** are what `WorldMarks.lua` does, and those were seen working in game on 2026-11-19 (PLAN.md 7; notes/worldmarks.md) | `box.pins.b.parent: "the canvas itself"`, `b.placed: 3`, `b.pins.*.drift: 0`, `samples: 65`, `scales: 0`, `pans: 1`, `b.stayedShownByThemselves: true`, `b.hiddenOnZoneChange: "by us ..."` |
| 3e | Dungeon floors | **Maraudon's floor ids 280 / 281 are not maps on Forever**: `C_Map.GetMapGroupID(280)` answered nothing, `GetMapInfo(280)` answered nothing, no art layers. The game's floor list did not show on our (broken) canvas | `box.floors.groupID: nil` ("group nil"), `mapInfo: "no answer"`, `artLayers: "not answered"`, `members: "no group id"`, `nav.answer: "no floor list ..."`; the game's own map has 11 overlay frames (`nav.onGameMap: 11`) |
| 3c | The game's map moved into our frame | Not run (the owner was not asked) | no `move` record |
| 4 | Memory | Lua 840,176 KB in all; the 8 Kobold DB parts 92,169 KB (Quests 50,634, Collect 18,529, KoboldDB 7,133, Items 6,416, Text 3,945, World 3,375, Crafts 1,805, Maps 332); Candle 67,571 KB, Shiny 19,173 KB; 6,067 ms from Candle's file to the world | `q4.*` |
| 5 | "Drops by creature" | One go: **1,121 ms and 196,894 KB** (4,860 creatures, 251,613 lines). Sliced: 159 slices of 5 ms, worst 12.4 ms, 921 ms of work over 3,035 ms | `q5.oneGoMs: 1120.78`, `oneGoKB: 196894`, `sliced: { slices = 159, worstMs = 12.41, ... }` |
| 6 | Tooltips, pictures | `GameTooltip:SetSpellByID(133)` works (5 lines, "Fireball"); `C_TooltipInfo` present (spell 3 lines; an item not cached answers "Retrieving item information"); `PlayerModel` `SetDisplayInfo(5585)` and `SetCreature(7380)` give a model file (123162); `SetCreature(6784)` (far) gives none | `q6.*`, `box.models[1..3].file` |
| 7 | One letter over 41,500 names | **3.05 ms** ("a", 26,751 hits); "ar" 3.07 ms, "mor" 2.86 ms; building the names 33.8 ms | `q7.*` |

What it means:

- **Speed**: the game's Lua is about as fast as LuaJIT off-game here (41,500 names in 3 ms; the drop index in 1.1 s).
  The old "3 to 5 times slower" assumption is wrong for this client. **Memory, not time, is the cost**: the drop
  index in one go takes 197 MB.
- **The Compendium's map is the game's own map window with ours attached** (M1-036, the orchestrator's design call):
  a second canvas from the game's template does not work without XML (and a broken one errs every frame), our pins
  need no pin API (plain frames on the game's canvas are proven by `WorldMarks.lua`), and the game's window does
  everything the base map does by definition.
- **No dungeon map in the game's map window on Forever** (as far as 280 / 281 say): the dungeon floors and their boss
  list stay on Candle's own drawing of the dungeon (CandleMap, Dungeon.lua), as before.
- Links: hover works; set `WikiPage.LINKS = "inline"` only after a click is seen (step 2b).
- Load on demand works: a big part (Text, World) may load the first time the Compendium needs it.

## The second trial: `/candle wiki probe map2` (M1-036, 2026-12-13; NOT run in game; WITHDRAWN by the review)

**Withdrawn the same day (`P.MAP2_WITHDRAWN = true`; the command says so and makes nothing).** Blizzard's
`WorldMapMixin:OnLoad` (wow-ui-source, live branch, read 2026-12-13) runs inside `CreateFrame`, before any guard of
ours, and calls `AttachQuestLog`, which re-parents the game's own `QuestMapFrame` into the new frame; its `OnShow` /
`OnHide` fire `EventRegistry` "WorldMapOnShow" / "WorldMapOnHide", call `C_Map.CloseWorldMapInteraction` and touch the
global movement fader. A copy of the game's map window changes the game's frames; no guard of ours can undo that. The
guard below stays tested (the test switches the trial back on).

One guarded trial for a later login, after the first run's errors:

- **Safety, every canvas**: the probe's canvases are OUR frames. The first error any of them raises (a `SetMapID`,
  an `AddDataProvider`, or the template's own `OnUpdate` / `OnShow` / `OnSizeChanged` scripts, which the probe
  wraps) hides it and clears those scripts on it at once (`P.kill(frame, why)`): no code path leaves a frame that
  errors every frame. The default run's `MapCanvasFrameTemplate` canvas gets the same guard.
- `/candle wiki probe map2` (out of combat): makes a second map from **`WorldMapFrameTemplate`** (never tried) inside
  the probe's box (parented to our box, never to the game's map), `SetMapID(the character's map)`, and records for
  20 seconds: map ids after each click (left: into a child map, right: out), wheel turns and the zoom scale, the
  floor list frame (`WorldMapFloorNavigationFrameTemplate`) shown or not. One error and it is killed and hidden at
  once (`map2.killed = why`). Saved under `collect.wikiProbe.map2`. `/candle wiki probe map2 off` (or Close) ends it.
- The owner's steps are in `docs/work/kobolds-compendium/in-game-checks.md` under "The map (M1-036)".
