# Candle on the game's own map window: the plan (2026-11-19)

Decided by the owner on 2026-11-19, after `notes/review-2026-11-19.md`: "Yes lets plan for an overlay. this also
is good with our approach of making the ah tool an upgrade to the base UI for kebold shiny. upgrading what is
already there is great. We can definitely add a new view as well for anything else."

This replaces sections 6.1 to 6.3 of the review (Candle's own window taking over the keys). **Nothing here is
built.** Every statement about the game's map window is unconfirmed on Forever unless it names where it was
seen; stage 0 is the round that finds out.

> **2026-11-19, later the same day: the owner does not want the side panel** ("I basically want to replace the
> base quest panel"). Default 1 of section 7, D1's place on the outer right edge and D2 are out; the probe has been
> run and read. Both are recorded at the end of `PLAN.md` section 7. Sections 3, 4 (stage 2) and 8 (D1 to D3)
> below are as written before that.
>
> **2026-11-19, evening: superseded for the panel and the keys by `notes/own-window-plan.md`.** The owner: "as
> long as we get all functionality into candle we don't even need to replace the map/quest screen. we can just
> have the map and quest keybinds go to that screen when enabled." Candle's own window is the quest and map
> screen, the keys go to it when switched on, Candle gets Track. Of this document, what still stands: the marks
> on the game's map (stage 1, built), stage 3 (minimap, tooltips) and stage 4 (V1 to V9). Principle 1 ("takes
> over no key"), principle 3 for Track, stage 2 and D1 to D3 do not.

## 1. The principle

Upgrade what the game already has; add a view of our own only for what the game cannot hold.

1. The game's map window stays the map and the quest log. Its keys, its buttons, its party dots, corpse, flight
   masters, zoom and fog are the game's. Candle takes over no key and hides, moves or covers no Blizzard control.
2. Candle adds to that window in three ways only:
   - **marks on the map** (frames of ours on the map's canvas);
   - **small marks and lines on the game's own rows and pages** (children of theirs, no mouse, as Kobold's
     Shiny marks the auction house's own rows);
   - **a panel of ours fixed to the outside edge** of the map window, never over it.
3. Acting on a quest stays the game's: its own track, share and abandon. **The hard rule stays as written.**
4. What cannot live there goes in Candle's own window (`/candle`), which stays and becomes "the other view".
5. On Blizzard's frames: look only. No field written on their tables, no script replaced, `hooksecurefunc` and
   `HookScript` only, nothing of theirs called to change state. The tests record every mutating method on the
   stand-in Blizzard frames and require none called (as `buy_mock.lua` does in Kobold's Shiny).

The lesson carried over from Shiny's buy helper (owner, 2026-11-15): a frame that covers the game's page behind
a switch read as "rough"; marks on the game's own rows and lines in its own page read as "a lot better".

## 2. What is known today

| Fact | Where from |
|---|---|
| The quest log is `QuestMapFrame` inside `WorldMapFrame`; no classic `QuestLogFrame` | PLAN 2.3 (survey) |
| `WorldMapFrame.GetCanvas` and `AddDataProvider` exist | PLAN (survey) |
| The game's map and quest log worked with Candle loaded and its hook installed | owner, PLAN section 7 (U9); no mark was ever placed |
| Another quest addon's marks show on the game's map on this client | owner, same entry |
| `Pins.lua` already places plain frames on the canvas, sized by the canvas width, re-placed on `OnShow` and `OnMapChanged`, with the map's own waypoint as the fall back | code; never seen in game |
| `TooltipDataProcessor`, `C_Map.SetUserWaypoint` exist | PLAN 2.3 (survey) |
| A quest giver's id is read from `UnitGUID("npc")` | the collector's saved offers (`n:259988`) |
| `View.markers(zone, env, {merge})` gives one marker per hub with mark, colour, count and quest ids | code, tested |
| `Where.spots(kind, id, map)` and `Where.thin(spots, max)` give an objective's places | code, tested; unused since 2026-11-18 |

Not known, each decided by stage 0: the names and sizes of the map window's parts; how the canvas scales when
zoomed; whether a click on a mark of ours can leave the map's own clicks alone; whether the game's own quest
buttons stay clean with our frames there, in and out of combat; what the game draws on the map by itself; what
another addon that reskins the interface (the owner has EllesmereUI) does to the window.

## 3. Where each thing goes

| Surface | What Candle puts there | Stage |
|---|---|---|
| **Map canvas** | Quest givers ("!" in the quest's colour, blue for repeatable), turn-ins for the log ("?" ready, three dots not finished), where the objectives of log quests are (spots in one colour per quest), the flame pins that exist today. "Not yet" padlocks and done quests are off unless switched on. | 1 |
| **A candle button on the map window** | A menu: which marks show (takeable, my log, objectives, not yet), open Candle's panel, open Candle's window. | 1 |
| **Hover on a mark** | The game's tooltip: the giver and their quests with mark, level and chain part; on an objective spot the target, the quest and the count ("Meadowsbrook Farmhand · A Message in Blood 0 / 12"). | 1 |
| **Click on a giver mark** | Opens that giver's quests in Candle's panel (until stage 2: in Candle's window). | 1 / 2 |
| **Panel on the window's outer right edge** | The list and quest box that are the right column of Candle's window today, following the map the game shows: You can take, Not yet and why, the quest box with chain, requirements, rewards, where to find. | 2 |
| **The game's own log rows** | The chain part ("2/7") at the row's end; nothing else. | 2, if the rows can be reached |
| **The game's own quest page** | Two or three lines under its text: "Step 2 of 7 in <chain> · next: <quest>", "Opens 3 quests", and "More in Candle". | 2, if the page can be reached |
| **Minimap** | The same giver and objective marks near the character. | 3 |
| **Tooltips of mobs, objects, items** | "Needed for <quest> 3 / 10"; "Starts <quest>". | 3 |
| **Candle's own window** | Browsing any zone without fog, quests at your level across zones, filters over everything, search over people and items, chains, goals. | stays; grows in stage 4 |

## 4. The stages

A stage is a piece of work that is finished, tested off-game, installed and looked at in game before the next
begins. Each is built by an Opus agent from a brief; the planning session merges notes and asks before any
install or commit.

### Stage 0: look before building (small; needs the owner in game once)

An addition to the survey, `/candle survey map`. It changes nothing in the game.

| # | It records | It decides |
|---|---|---|
| P1 | The parts of `WorldMapFrame` and `QuestMapFrame`: each child's key, type, size, shown or not, strata and level, two levels deep. Windowed against full size. | where the button and the panel attach; whether rows and the quest page can be reached |
| P2 | The canvas: size, scale, the calls it has (`GetCanvasScale`, `OnCanvasScaleChanged`, `OnMapChanged`, `GetMapID`), at each zoom the owner tries | how marks are placed and kept the same size |
| P3 | Three test marks: one **at the character's own place** (it must sit under the game's own arrow at every zoom), one at the zone's centre, one in a corner; and an empty box fixed to the window's right edge | that placement is right; that nothing is blocked |
| P4 | `C_QuestLog.GetQuestsOnMap(map)`; a count of what the game itself marks | what not to draw twice |
| P5 | Which mouse calls a frame has (`SetMouseClickEnabled`, `SetMouseMotionEnabled`, `SetPassThroughButtons`) | click on a mark without eating the map's right click |
| P6 | `UnitGUID("mouseover")` and `("target")` as text, the tooltip processor's types | whether stage 3's tooltips can know the mob |
| P7 | The minimap's zoom and size calls, `C_Map.GetWorldPosFromMapPos`, `GetPlayerFacing`, the rotate setting | whether stage 3's minimap marks can be placed |
| P8 | The log walk with a header folded and unfolded; the quest cap; whether a repeatable handed in is in the completed list; `GetQuestLogQuestText` | review findings R2, R3 and the quest text |
| P9 | The names of the loaded addons | what else is drawing on the map |

What the owner does: `/reload`, `/candle survey map`, open the map, zoom in and out, switch between windowed and
full size, press the game's own track and share on a quest and open abandon then cancel, once out of combat and
once in combat; two screenshots; say whether "action blocked" ever came; `/reload`.

If P3 shows a mark off its place or anything blocked, the plan changes before stage 1, not after.

### Stage 1: quest marks on the game's map (large)

The player opens the game's map and sees what Candle knows.

- A new file for the marks on the game's map (givers, turn-ins, objective spots), pooled frames, built on what
  `Pins.lua` does today; `View.markers` and `Where.spots` are the only sources. Marks keep their size at every
  zoom and are merged again by distance on screen when the zoom changes. A cap on frames (300), spots thinned
  per objective (25).
- The candle button and its menu; the choices saved; `/candle map on|off|takeable|log|objectives|notyet`.
- Hover and click as in section 3. Motion only where a click is not ours.
- Zone maps only at first; a continent map shows nothing of ours.
- The review's fixes that decide what a mark says: R2 (repeatable taken again), R3 (folded headers), R4 (a log
  quest the data lacks), R5 (quests Candle cannot judge get their own grey "?" and are off the map by default;
  profession skill read from the game), R6 (late completed list), R12 (every giver and ender, not the first),
  R18 (failed), R19 (place not known), R9 (lists no longer dropped on every reputation gain).
- Cheap fixes to Candle's own window on the way: R1 (follow the character), R10 (errors once), R11 (the arrow
  after hide and show), R22 (the left-over test text).
- Tests: a stand-in map window (canvas, scale, map id, zoom) in `tests/lua/world_mock.lua`: placement, pooling,
  size kept, merge on zoom, the frame cap, hover lines, nothing mutating called on the stand-in's frames, no key
  added to their tables; a picture scene `world-marks`. A test for each review fix.

Seen in game means: marks under the right people at three zooms; a hover; a click; the game's own quest buttons
still work in and out of combat.

### Stage 2: Candle's panel on the map window (large)

- The window's right column (list, search, quest box) becomes one component that two hosts can hold: Candle's
  own window, and the outer right edge of the game's map window. On the game's window it follows the map the
  game shows. When the screen has no room beside the map, or the map is full size, the candle button opens
  Candle's window instead.
- The quest's own text for a log quest, when the game gives it (P8).
- The chain part on the game's own log rows and the lines on its quest page, only if P1 shows they can be
  reached; otherwise left out and said so.
- The refactor the review asked for, because this stage moves that code anyway: the window's state as its own
  module, painting in scopes (map, list, box), the quest sheet as its own file. With it R7, R8 (search waits and
  filters cached rows), R17, R21, R14 (tagged names in reasons).
- A small settings card in the panel: the mark switches, the "soon" distance, the level-up line, the minimap
  button.
- Tests: the component in both hosts from the same rows; `window_mock` and the pictures unchanged for Candle's
  own window; a scene `world-panel`.

### Stage 3: out in the world (medium, two builds)

- Minimap marks: our own placement (no library): givers and objective spots within the minimap's range, turned
  with the minimap when it rotates. Depends on P7.
- Tooltips: on an item "needed for"; on a mob or object when P6 shows the id can be read. Depends on P6.
- Not planned: a tracker of ours (the game's stays), sounds, chat links, nameplate marks. Listed in
  `notes/feature-inventory.md`; the owner picks if any is wanted.

### Stage 4: Candle's own window as the other view (open ended)

Quests at your level across zones (`Now.atLevel`), a filter panel (`Query`), search over people and items
(`Now.search`), what a quest needs and opens as a picture (`Graph`), goals and "Ignore" from the quest box,
done / total in the zone picker (`Counts`), the window's own list (one-line rows, order by nearness and level,
XP), other languages (font fall back, names). The review's section 5 is the list for its look.

## 5. What happens to what exists

| Today | Becomes |
|---|---|
| `Window.lua` (2,241 lines) | Candle's own window; its right column leaves as the shared panel in stage 2 |
| `Pins.lua`'s world-map part | the base of stage 1's marks; the flame pins stay |
| `CandleMap.lua` | the fog-free map of Candle's own window; its unused giver and route parts deleted in stage 2 |
| `View.lua`, `Rules.lua`, `Box.lua`, `Where.lua` | the one source for every surface |
| `Query`, `Graph`, `Counts`, `Now`'s pages (dead today) | wired in stage 4 or deleted then |
| The player arrow of 2026-11-19 | stays on Candle's own map; the game's map has its own |
| The hard rules in `CLAUDE.md` | unchanged; one line added: `UISpecialFrames` is the allowed exception (R23) |

## 6. Risks, and the way back for each

| Risk | Way back |
|---|---|
| Our frames on the canvas make the game's quest buttons "action blocked" | stage 0 finds it before anything is built; then marks go on a frame of ours laid over the map's area (not a child of the canvas), or stay in Candle's own window |
| Marks drift when zooming or in full size | P2 and P3; if not solvable, marks at the default zoom only |
| The window's parts have other names or another addon moves them | every anchor is probed at run time and has a plain fall back (the button on the canvas corner; the panel as Candle's window) |
| Two addons draw quest marks | Candle says once that another addon also marks the map, and `/candle map off` exists; Candle never touches the other addon |
| No room beside the map on a small screen | the button opens Candle's window |
| Hundreds of frames on a busy zone | pool, cap, thinning, nothing per frame: placement on open, map change, zoom and quest events only |

## 7. Defaults chosen here (say if any is wrong)

1. The panel is fixed outside the right edge of the map window, not laid over the game's quest panel.
2. "Not yet" and done quests are off on the map until switched on.
3. ~~Quests in your log are not listed again in Candle's panel on the game's window.~~ Reversed by the owner on
   the first look, 2026-11-19 ("I dont see in progress quests on the candle window. We definitely want that"): the
   zone's log quests are the panel's first section; the log's quests of other zones stay with the game's list.
4. Candle is built and tried with the owner's other quest addon still on; marks will show twice until one is
   switched off.
5. Minimap and tooltips wait for stage 3.

## 8. The work items (2026-11-19, second pass)

> **Status, 2026-11-19:** P0, L1, W1, M1 and D1 are built and installed; the owner's first look (Orgrimmar) is in
> PLAN.md section 7 ("First look at the overlay in game"): marks land in the right places, the panel sits right,
> marks were hidden on zone maps (fixed off-game, frame levels), the probe has not been run yet. D2, D3, stage 3 and stage 4 wait as written. Follow-ups found while
> building are at the end of PLAN.md's wave 2 entry.

The owner: "Are all the stages fully planned out? If not can you plan out the stages as well as they can be and
then get opus agents to work on them". They were not: only stage 0 was. Each item below is written so a fresh
agent can take it. **Built now**: wave 1 (P0, L1, W1, side by side, each in its own copy of the tree) and wave 2
(M1, D1, after wave 1 is merged). **Held until the owner has looked in game**: everything marked "waits", because
it stands on a fact stage 0 has to find, or on a look only the game can give.

Rules for every agent: read `CLAUDE.md` first; work only in the copy of the tree you are given; touch only the
files your item owns; never edit `PLAN.md`, `CHANGELOG.md`, `CLAUDE.md` (hand lines back); no commit, no push, no
copy to the game folder, no network fetch; no `goto`, no `bit`; every game call behind `type()` and `pcall`;
nothing written on a Blizzard table, no Blizzard script replaced, `hooksecurefunc` / `HookScript` only; logic files
make no game call; never state a game fact as known: probe at run time, fall back plainly; same-named quests
through `Model.taggedName`; write patch scripts as files, never as shell heredocs holding Lua or backslashes; run
`python tools/build.py --test` with `KOBOLD_DB` set to `../kobold-db` and report the counts;
hand back a note in `notes/` and the list of every file changed.

### Stage 0

**P0. The look-only round** (`/candle survey map`). Owns `Survey.lua`, its tests, `notes/probes.md`.
- Records P1 to P9 of section 4 under `collect.survey.map` (`v = 1`, day, build), each list capped.
- P1: `WorldMapFrame` and `QuestMapFrame`, two levels of children: key, object type, name, width, height, shown,
  strata, level; at most 200 lines; again when the window's size changes (windowed against full size).
- P2: canvas width, height, scale, effective scale, map id, and which of `GetCanvasScale`, `GetCanvasZoomPercent`,
  `OnCanvasScaleChanged`, `OnMapChanged`, `GetMapID`, `IsMaximized` exist; a sample at every map or zoom change,
  at most 30.
- P3: three test marks, children of the canvas, 14 px orange squares with a letter: Y at the character's own
  place, C at the centre, K at (10, 10); an empty labelled box 200 x 300 fixed to the window's outer right edge.
  Re-placed on show, map change and zoom change. This session only; `/candle survey map off` hides them.
- The events `ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN` are listened for and every one is recorded with
  its two values and whether the character was in combat: the direct evidence for or against taint.
- P4 `C_QuestLog.GetQuestsOnMap(map)`: count and the keys of its first entry. P5: which mouse calls a frame of
  ours has. P6: the first five non-player GUIDs seen on target and mouseover (a player's GUID is recorded as the
  word "Player" only), the tooltip processor's type names. P7: minimap calls and their answers. P8: the log walk
  (entries, quests, headers folded), the quest cap, `GetQuestLogQuestText` on the selected quest (length only),
  whether the completed list holds any quest the data calls repeatable. P9: names of loaded addons.
- Chat tells the owner what to do (section 4, stage 0) and that nothing was changed.
- Done: a stand-in map window in the test; every recorded line pinned; the test records every mutating method
  on the stand-in's Blizzard frames and none is called other than `HookScript`; no key added to their tables.

### Stage 1

**L1. What a mark says** (the review's logic fixes). Owns `Rules.lua`, `View.lua`, `Game.lua`, `Model.lua`,
`Chains.lua`, `Labels.lua`, `Box.lua`, `Chat.lua`, `Goals.lua`, their tests, `notes/view.md`, `notes/rules.md`.
Existing fields keep their meaning; new facts are new fields.
- R2: a quest in the log is "active" or "ready" whatever else is true (done before, marked done). A turn-in this
  session does not make a repeatable quest "done".
- R18: the log value "failed" gives `failed = true` on the mark and "Failed" in the state line.
- R3: the log walk no longer loses folded quests: ids seen in the log are remembered and, when a walk lacks one,
  kept if the game still says the character is on it (guarded); `env.logPartial` when fewer were walked than held.
- R4: a log quest the data lacks gets a row (`unknown = true`, name and level from the game through `env`),
  counted in `info.unknownLog`; its box says Candle has no data for it and shows the game's objectives.
- R5: a quest whose requirements cannot be judged is no longer under "You can take": section `unsure` ("Might be
  for you"), `mark.unsure = true`, the reason in words ("Needs Leatherworking 150: not checked"); off the map
  unless asked (`View.markers` option `unsure`). Profession skill is read from the game: each call that might
  answer is tried, guarded, and which one answered is recorded; none answering leaves it "not known".
- R6: an empty completed list at login is not "nothing done" while a saved list exists; read again at 3, 10 and
  30 s.
- R9, R8, R7 (logic side): the lists are not dropped for a map change or a reputation gain that changes no
  requirement's answer; a search filters the cached rows instead of building them again; no cache entry per
  search text; `View.count(zone, env)` for the window; same-named lookups from an index built once, not a scan per
  name.
- R12: every giver and every ender on the zone's map gets a marker; `row.giver` stays, `row.givers` lists all.
- R13: objective lines are paired with the data by kind and name; by position only when the kinds agree line for
  line; otherwise the game's own text and numbers alone.
- R14: tagged names in every lock reason, unnamed chain names, chat and goal lines.
- R19: each spawn tested for "place not known"; no hub at (-1, -1). R20: the right words for an exclusive quest in
  the log; "After taking" names up to three; a prerequisite the data lacks reads "needs a quest Candle has no
  data for". R22: the left-over test text in `Box.lua`.
- Done: a test for each line above (the review's list of unpinned decisions); the zone lists of ten zones
  compared before and after, every difference explained in the hand-back.

**W1. Candle's own window, made ready to share** (fixes and the split). Owns `Window.lua`, `Skin.lua`, the new
files it makes, the `.toc`, `tests/lua/window_mock.lua`, `toc_mock.lua`, the picture scenes, `notes/window.md`.
- The split: the window's state and the commands that change it as one module with "what changed" signals; the
  list, search and quest box column as a component that any parent frame can hold (`Panel`), with the quest sheet
  painter inside it or beside it; painting in scopes (map, list, box) with dirty flags.
- R1: the window follows the character to a new zone unless the player picked a zone since the last zone change.
- R7: a wheel notch repaints its own pane only; the map is laid out once a paint and only when the map changed;
  resizing repaints at most 20 times a second and once fully at the end. R8: the search waits 0.15 s; other zones
  are searched from three letters. R10: an error is printed once per distinct message. R11: the arrow's ticker
  restarts on show. R17: picking a zone clears the search and the marker filter; a marker filter is the giver,
  not a frozen list of ids. R21: reputation changes repaint (coalesced); the zone picker closes on an outside
  click and on Escape before the window does. R24: a failed build is not run again; pooled textures are cleared.
  R15: a face that cannot be set falls back to the client's own font file.
- Dead code named by the review in these files is removed.
- Draws what L1 adds if it is there: any section by its own title, `mark.unsure` at about half strength,
  `unknown` rows, "Failed".
- Done: the ten `candle-*` pictures are pixel for pixel what they were before the split; a test for each line
  above; the component is built twice in one test under two different parents and both paint.

**M1. Marks on the game's map** (wave 2). Owns a new `WorldMarks.lua`, `tests/lua/world_mock.lua`, a picture
scene, `notes/worldmarks.md`; reads `Pins.lua` (may move its world-map part into shared helpers).
- Layers and their defaults: takeable (on), my log's turn-ins (on), objective spots of log quests (on), not yet
  (off), done (off), might be for you (off). Saved; `/candle map on | off | <layer> on | off`.
- Sources: `View.markers` and `Where.spots` / `Where.thin` only. One colour per quest for its spots (a fixed
  list of eight, by position in the log). At most 25 spots an objective, 300 frames in all, pooled.
- Placement through one small adapter (canvas, size, scale, map id, the change hooks), every part probed at run
  time; marks keep their size on screen at every zoom; merged again by on-screen distance when the zoom changes.
  If the adapter cannot place, nothing is drawn and one chat line says so.
- Hover: the game's tooltip (giver and up to 12 quests with mark, level, chain part; on a spot the target, the
  quest and the count). Left click on a giver mark opens it in Candle (the docked panel when it exists, else the
  window). Right click is left to the map where the client allows it.
- A candle button on the map window with the layer menu (its place: probed, with `/candle map button x y`).
- Zone maps only. Placement work on show, map change, zoom change and coalesced quest events; nothing per frame.
- Says once when another addon that marks the map is loaded; never touches it.
- Done: the stand-in map window test (placement at three zooms, pooling, the cap, merge, hover lines, click,
  every layer switch, nothing mutating called on the stand-in's frames, no key added to them); a picture.

### Stage 2

**D1. Candle's panel on the map window** (wave 2). Owns a new `WorldPanel.lua`, its test and scene, and the lines
in `Window.lua` / `Panel` that let a second host exist.
- W1's component as a child of the game's map window, fixed to its outer right edge, the window's height, 384
  wide; follows the map the game shows (zone maps; a continent shows a short "pick a zone" line).
- Shows what the zone offers (You can take, Might be for you, Not yet); the log's quests are the game's list next
  to it; a log quest opens in it from its mark.
- Hidden, and the candle button opens Candle's window instead, when the screen has no room right of the map or
  the map is full size (probed). Its open / closed state is saved.
- A settings card at the foot: the mark layers, the "soon" distance, the level-up line, the minimap button.
- Done: the component in both hosts from the same rows; the stand-in test; a picture.

**D2. Lines on the game's own rows and quest page.** *Waits* for P1 (which parts can be reached).
The chain part at the end of each of the game's log rows; under the game's quest text "Step 2 of 7 in <chain> ·
next: <quest>", "Opens 3 quests", "More in Candle". Children of the game's frames, no mouse except the last line.

**D3. The quest's own text** in Candle's quest box for a log quest. *Waits* for P8.

### Stage 3 (waits for stage 1 seen in game, and for P6, P7)

**T1. Minimap marks.** A new `MiniMarks.lua`: giver and objective marks within the minimap's range from the
character's world position, turned when the minimap rotates, clamped to the rim for the open quest only; the
same layers as M1; refreshed at most 5 times a second while the character moves; no library.

**T2. Tooltips.** A new `Tips.lua` through `TooltipDataProcessor`: on an item "Needed for <quest> 3 / 10" and
"Starts <quest>"; on a mob or object the same when its id can be read (P6), else nothing. Lines in Candle's
colour, at most four.

**T3. Not planned:** a tracker, sounds, chat links, nameplate marks (`notes/feature-inventory.md` has each).

### Stage 4 (waits for the owner's look at stages 1 and 2; each is its own small build)

| Item | What | From |
|---|---|---|
| V1 | The window's list: one-line rows grouped by giver, ordered by nearness then by closeness to the character's level, XP at the right, the key's entries as filters | review U6 to U10 |
| V2 | "At my level": zones with quests for the character now, with counts | `Now.atLevel` |
| V3 | Search over people and items | `Now.search` |
| V4 | Filters over every zone | `Query` |
| V5 | Goals and Ignore from the quest box; a goals section | `Goals`, saved marks |
| V6 | What a quest needs and opens, as a picture in the box | `Graph` |
| V7 | Done / total in the zone picker | `Counts` |
| V8 | Other languages: names from the client where it has them; search in the client's language | review R15, R16 |
| V9 | The top bar, status line and markers of Candle's own map | review U3 to U5, U11 to U14 |
