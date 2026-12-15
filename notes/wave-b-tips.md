# Wave B, builder TIPS: why no "Needed for" line, and objects by name (2026-11-20)

Built off-game only; nothing here seen in game. No new `.toc` file: `/reload` is enough.

## Did I find a bug that explains the zero?

**No.** I read the whole path from the post call to `AddLine` and ran it on the real shipped data with 25 real Horde
quests held: every item and creature id in the index gives a line (`tests/lua/tips_real_mock.lua`, new). What I checked:
- `index` / `envNow` are set: a refresh runs on the events (827 in game) and at `/candle tips status`. A tooltip
  before the first refresh asks for one; that path cannot last.
- Index keys and looked-up ids are both numbers (`tonumber` on both sides).
- `GameTooltip` is accepted: the item counters (2,780) move only after the tooltip check and `Tips.on()` passed.
- `View.objectives` returns lines for held quests; its kinds agree with TipIndex's; an unpaired game line still gives
  the line (without a count). Only "ready" or a paired, finished objective drops a line.

What can still explain it (the status now counts each): no needed item or mob was hovered (only 30 creature tooltips
were read in two sessions, most unit tooltips were players); the held quests read as ready (`ReadyForTurnIn` /
`IsComplete` true would hide every line); the objectives read as finished; Forever's ids differ from the data's.

## What I built

1. `/candle tips status` gains these lines (`Tips.diagnosis`): held quests by state (active / ready / failed); per kind the
   ids looked up, in the index, with lines, nothing left (ready, done); the early returns (no index yet, no character
   data, nothing for that id, already there); GUID kinds seen (capped at 8); the last five ids of each kind with their
   name and what the index answered; five ids of each kind that give a line now, with names ("try these ..."); objects
   by name counts; the last three object tooltips without an id: first line, where it came from, the data's keys and
   their types (capped at 12). Fixed counters and rings: no growth per tooltip.
2. Objects by name: no id -> the tooltip's first line (`data.lines[1].leftText`, else `<name>TextLeft1:GetText()`), folded
   (colour codes, case, spaces) against the names of the objects the held quests need (`index.objectNames`, from
   `NS.DB.object`). A non-quest object sharing the name gets the line too: accepted. Never by name for items or
   creatures.
3. Kept: at most four lines, once per showing, Candle's colour, `on|off|status`, never raising, nothing per frame, no
   game call in a tooltip (section 18 of `tips_mock` still requires 0).

## Files

- `KoboldsCandle/TipIndex.lua`: `TI.lines` returns a second value `info = { entries, ready, done, starts }`;
  `TI.linesByName`, `TI.fold`, `TI.nameOf`, `TI.samples`; `index.objectNames`. Lines themselves unchanged.
- `KoboldsCandle/Tips.lua`: the counters and rings, `firstLine`, `keysOf`, the object reader's name fall back,
  `addLines` returns why, `Tips.diagnosis` appended to `Tips.status`.
- `tests/lua/tips_mock.lua`: data for quest 732 (ready only), item 9010, objects 9204 / 9205; sections 19 (the status)
  and 20 (objects by name); 271 -> 351 checks. The section 11 check "index: 17 held quests" is now 18 (quest 732).
- new `tests/lua/tips_real_mock.lua` (`needs: kobold-db`, 14 checks).
- `notes/tips.md` section 8; this note. `.toc`, `toc_mock`, `noauto_test`: not changed.

Tests: `KOBOLD_DB=... python tools/build.py --test`: **42 passed, 0 failed** (was 41; the new file).

## Lines for PLAN.md section 7 (under "Wave A, the four status commands in game", after the Tooltips bullets)

- **Tooltips, wave B (2026-11-20, off-game only)**: no bug found that explains the zero; the path was run on the real
  data (`tests/lua/tips_real_mock.lua`: every indexed item and creature of 25 real quests gives a line). The status
  now says, per kind, how many ids seen were in the index and how many of those had nothing left (ready / done), why
  `addLines` gave nothing, the GUID kinds, the last five ids of each kind with the index's answer, five ids of each kind
  to hover on purpose, and the held quests by state. Objects are matched by the tooltip's first line (folded) against
  the names of the objects the held quests need; a same-named object nobody needs gets the line too (accepted). Not
  seen: whether an object tooltip's first line is its name (the status prints the last three, with the data's keys).

## Lines for CHANGELOG.md (under `## [Unreleased]`)

- Added: `/candle tips status` says why no tooltip line was added: the ids seen that were in the index, the ones with
  nothing left to do, the held quests ready to hand in, the last ids of each kind with the answer, and ids to hover.
- Added: chests, plants and other objects get "Needed for" lines by name (the game gives no object id); an object of
  the same name that no quest needs gets the line too.

## Assumptions not recorded in PLAN.md

- An object tooltip's data has `lines[1].leftText`, or its first `GameTooltipTextLeft1` text is the object's name.
- The data's English object names are what the client shows (a non-English client will not match).
- A GUID's first field is its kind (already assumed in wave A).

## What the owner must try in game (`/reload`, no restart)

1. Type `/candle tips status`. Read "held quests: N (A active, R ready ...)". If nearly all are ready, that is the
   zero (send the line).
2. Read the "try these items:" line: it names up to five item ids and names a held quest still needs. Hover one of
   them in your bags (or link it in chat and hover the link). Look for the orange "Needed for ..." line.
3. Read "try these creatures:" and hover one of those mobs in the world.
4. Read "try these objects:" and hover one of those objects (chest, plant, box) in the world.
5. Type `/candle tips status` again and send the lines from "held quests" down, above all "ids looked up",
   "no line because", "last items", "last creatures", "last objects", "objects by name" and the "object tooltip 1..3"
   lines (they are also saved under `collect.said` and `collect.survey.tips` after a `/reload`).
6. If a hovered item from step 2 still shows no line, "last items" says why for that exact id (not in the index /
   ready / done / already there).

## Needed from files I do not own

Nothing.
