# Wave C, LEVEL: hand-back (2026-11-21; off-game only, NOT seen in game)

## What was built

The "At my level" view (`KoboldsCandle/LevelView.lua`, design and rules in `notes/levelview.md`): zones where the
character can do something now, one row a zone with its kind (dungeon / raid / unconfirmed / not a place), its level
range and counts (can take near your level or in all, in log, ready, done / total from `Counts.zone` with a small
bar), grouped by continent, Other, then "Dungeons and raids" last; chips "My level ±3" (default) / "Everything I can
take" and "Hide dungeons" (session state); zones with nothing for you folded into "N more zones have nothing for you
now"; a zone unfolds to six of its quests (ready, held, takeable; `Model.taggedName`), each a click from
`NS.Window.openQuest`; a zone row's click is `NS.Window.openZone`. `Now.atLevel` is stepped 400 pairs a frame
only while shown ("counting ... N%" in the head until whole) and starts again on a change of level, log or done
(events, then `NS.envVersion` and a signature; no poll). `/candle level`, `/candle level print [all]`,
`/candle level status`. Registers through `NS.Window.view{ key = "level", title = "At my level", order = 30, build,
layout, paint, onShow, onHide }` when that is a function; otherwise registers nothing and `/candle level` prints in
chat.

**The order:** most takeable quests within 3 levels first, then the zone's level range (10th to 90th percentile)
closest to the character's level, then most takeable in all, most held, name, key. Level 36 Horde (stand-in, real
data): Desolace, Stranglethorn Vale, Undercity.

## Files

- Added: `KoboldsCandle/LevelView.lua`, `tests/lua/level_mock.lua` (135 checks), `notes/levelview.md`, this note.
- `KoboldsCandle/KoboldsCandle.toc`: `LevelView.lua` added LAST (after `Dungeon.lua`); header line "19. LevelView.lua"
  and "# 40 files.". **A new `.toc` file: the game must be restarted.**
- `tests/lua/toc_mock.lua`: the file count 39 -> 40 (one line). Other builders add files too: the merge sets the count.
- `tests/lua/picture_scenes.lua`: three scenes inserted right after `candle-whole`: `level-36-horde`,
  `level-zone-open`, `level-everything` (a stand-in body, 1060 x 560, through `NS.LevelView.mount`). Reports clean:
  0 unresolved, 0 calls the stand-in lacks, 0 over the box, 0 outside, 0 zero size.

## Tests

`KOBOLD_DB=... python tools/build.py --test`: **46 passed, 0 failed, 0 skipped** (45 before + `level_mock`).
`toc_mock` 343 checks (40 files), `noauto_test` 132, `test_picture` 598.

## Lines for PLAN.md section 7

- **At my level** (`LevelView.lua`, wave C LEVEL, `notes/levelview.md`; off-game only, NOT seen in game; new `.toc`
  file: restart): a view of the window (`NS.Window.view{ key = "level", order = 30 }`) listing the zones with something
  for the character now: can take (within 3 levels, or everything), in log, ready, done / total (`Counts`), the zone's
  kind and level range; grouped by continent, Other, Dungeons and raids last; ordered by quests within 3 levels, then
  the zone's range nearest the level. A zone unfolds to six quests; clicks go through `Win.openZone` /
  `Win.openQuest`. `Now.atLevel` runs 400 pairs a frame while shown; counts again on a level, log or done change.
  `/candle level [print [all] | status]`. Chips are session state. Assumed: the shell's `Win.view` becomes a function;
  continents from `C_Map` parents.

## Lines for CHANGELOG.md (Added)

- "At my level" view: zones with quests you can take near your level (or all), in your log, ready to hand in, and
  done / total, grouped by continent with dungeons and raids last; a zone unfolds to its quests; `/candle level`
  (`print`, `status`).

## Assumptions not recorded in PLAN.md

1. The shell will make `NS.Window.view` a function (or a table with `__call`). Today it is a table of what the paints
   drew (`Win.view.rows` ...), read by tests and scenes: SHELL must rename one of the two. LevelView checks
   `type(Win.view) == "function"` or a `__call` metatable, at load and again at start-up (`NS.onStart`).
2. The shell calls `build(parent)` once, then `layout(frame, w, h)` on every size change, `onShow` / `onHide` when
   the view is chosen or left, and `paint` on the window's paints. LevelView counts only between `onShow` and `onHide`.
3. `NS.Window.state:setView("level")` and `NS.Window.toggle(true)` show the view (for `/candle level`).
4. `C_Timer.After(0, fn)` runs on the next frame (as `Counts` assumes).
5. The game fires `QUEST_LOG_UPDATE` (or `QUEST_REMOVED` / `QUEST_TURNED_IN`) after a hand in, and `PLAYER_LEVEL_UP`
   on a level; `Game.lua`'s handlers run before LevelView's (load order), so the env is fresh a frame later.
6. Quest level within 3 of the character's is what "at my level" means; a scaling quest counts as at any level.
7. Mouse wheel and `SetClipsChildren` on the list frame as in `Panel.lua` (neither seen on Forever for this frame).

## What the owner must try in game (after the merge, with the shell's view host)

1. Install the three folders and **restart the game** (`LevelView.lua` is new in the `.toc`).
2. Open Candle's window and choose "At my level" in the top bar (or type `/candle level`). The head says
   "counting ..." for a moment, then "Level N · M zones with something for you".
3. Check the first rows are the zones you would quest in now; say any zone that is clearly wrong and where it sits.
4. Click a zone's row: the Zone view opens on it. Click its "+": up to six quests show under it; click one: the quest
   box opens.
5. Try "Everything I can take" and "Hide dungeons"; scroll to the end and click "N more zones have nothing for you
   now".
6. Hand in or accept a quest with the view open: the counts change by themselves within a moment.
7. Type `/candle level status` and `/reload`; the lines are saved under `collect.said` ("level status"). Send them,
   with a screenshot (sizes, whether long zone names cut, whether the wheel scrolls).

## Needed from files I do not own

- **SHELL (`Window.lua`)**: `Win.view` is used today as the table of what the paints drew; the contract wants
  `Win.view{...}` as the registration call. One of the two must be renamed (e.g. the record to `Win.drawn`, or the
  call to `Win.addView`); if the call is renamed, `LevelView.register()` needs that one name changed.
- **`notes/picture.md`** scene list: add `level-36-horde`, `level-zone-open`, `level-everything`.
- **`CLAUDE.md`**: the `.toc` file count (39 -> 40 with this file alone) and `LevelView.lua` / `notes/levelview.md`
  in the file list.
