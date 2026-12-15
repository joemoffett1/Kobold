# Mine session: `/candle mine`, notes, 2026-11-16

Built the mining sweep the survey made possible (U1 and U2 answered yes, PLAN 7): a command that asks the game
about every quest id of the shipped data and saves what it says, the import of those readings, and their overlay
on the data in the game (live) and in the build. **Nothing here has been seen in game**; every test is off-game.
Nothing committed, nothing copied into the game's folder.

## What was built

| File | Change |
|---|---|
| `KoboldsCandle/Mine.lua` (new) | `NS.Mine`: the sweep, `/candle mine`. Game layer, read-only. |
| `KoboldsCandle/KoboldsCandle.toc` | `Mine.lua` after `Survey.lua`: **38 files**; a new file, so the game must be restarted. |
| `KoboldsCandle/DB.lua` | The live overlay also lays `collect.mined[id]` over a quest, under the collector's reading. `pairsOf(text, old)`: an item without a count keeps the shipped count. |
| `KoboldsCandle/Survey.lua` | `PLAYER_LEAVING_WORLD` added to the events it probes (the sweep stops on it). |
| `KoboldsCandle/Collect.lua` | One comment line (it said `/candle mine` was not built). |
| `tools/import_collected.py` | Reads `collect.mined` / `collect.mine` into `collected/mined.json`, writes `collected/mined-report.md`, a second XP-by-level-difference table (`xpFactorsMined`), `overlay_mined`, `mined_view`, `mined_full`, `Shipped.view`. `pairs_of(text, old)`. An objective whose kind is missing keeps its count. |
| `tools/make_data.py` | Lays `collected/mined.json` over the data (after Wowhead, before the collector's readings), origin `game`; a section in `tools/build_report.txt`. |
| `tests/lua/client.lua` | The stand-in grown from the survey's saved file (see below); `client.run(seconds, step)` runs frames (`OnUpdate`). Everything existing kept. |
| `tests/lua/mine_mock.lua` (new) | 17,173 checks. |
| `tests/py/test_mined.py` (new) | 75 checks. |
| `tests/lua/toc_mock.lua` | Load order of `Mine.lua`, `NS.Mine`, a sweep over the real quest list for three seconds (169 checks, 38 files). |

`python tools/build.py --test` at the end: **36 test files passed, 0 failed, 0 skipped** (34 before; `noauto_test`
now reads 38 files). The rebuilt `Data*.lua` are byte for byte what they were (there is no `collected/mined.json`
yet); `tools/build_report.txt` gained the section "The mining sweep's readings".

## The commands

```
/candle mine              start a sweep; while one runs, say how far it is
/candle mine stop         stop it (what was read stays; a later /candle mine goes on with the rest)
/candle mine status       how far it is, or what the last sweep did and how many quests have a reading
/candle mine again        read every quest again, also those that already have a reading
/candle mine rate <n>     quests released a second, a whole number 1 to 50 (saved as settings.mineRate, default 10)
```

Chat lines: one at the start ("mine: reading 5,543 of 5,543 quests, 10 a second: about 9 minutes if the game
answers at once. /candle mine stop stops it."), one at every 10 percent, one at the end ("mine: finished. N read,
M no answer, S seconds. /reload writes the saved file; then send it."), and one that names the first 20 ids that
gave no answer. No window work.

## How a sweep runs

- **Ids**: `NS.DB.questIds()`, ascending. An id is skipped when it has a mined reading of the same client build,
  unless `again`, or unless that reading's XP was not the full amount (its `plv` > its `lv`) and this character
  is lower than that `plv`. Ids an earlier sweep on this build got no answer for are asked **last**, so going on
  after a stop reads new quests first.
- **Pacing**: a frame of ours (`OnUpdate`); `C_Timer.After` every 0.1 s when no frame can be made; neither =
  nothing starts, said in chat. At most `rate` requests in any one second (a sliding one-second window), at most
  5 loads waiting, at most 5 released in one frame, a frame longer than 0.5 s counts as 0.5 s. No loop over the
  ids makes a game call outside this.
- **An answer**: `C_QuestLog.RequestLoadQuestByID(id)`, then `QUEST_DATA_LOAD_RESULT (id, success)`. Success =
  the quest is read at once (the result may arrive inside the request call; handled). `success == false` = no
  answer. No result within 3 s and no title = no answer. No answer is listed (`collect.mine.miss`) and **never
  saved as a reading**.
- **Without a load result** (the event refused, the request call missing or raising, or no result one second
  after the title already answered) a quest whose title answers is still read, but zero, false and empty
  answers are then left out (absent = not read): nothing says the data had arrived. If the result comes later
  in the session, the quest is read again in full.
- **Stops by itself** at `PLAYER_LOGOUT` and `PLAYER_LEAVING_WORLD` (every loading screen), without a chat line;
  the summary is left true. After a `/reload` nothing runs; `/candle mine` goes on with what has no reading.
- At the end of a sweep that read anything, `NS.Chains.reset()` (chain names come from quest titles).
  `DB.quest` shows mined readings at once without any signal (it compares the saved record on every call).

## Saved shapes (for PLAN 3.6)

```lua
collect.mined[id] = {          -- 3.6's names where they overlap; absent = not read, "" = read and empty
  t = title, lv = level, tag = tagID, tagName = "Elite" ("" = the game gave no tag), group = n, type = n,
  obj = "objective text" (the tooltip's wrapped line), objs = { { text, kind, n } }, xp = n, money = n,
  items = "id:n,id:n", choices = "id:n,id:n",      -- an item as "id" alone: named by the game, count not read
  rep = true | false,                              -- C_QuestLog.IsRepeatableQuest
  plv = <level of the character whose xp and money these are>,
  xpAt = "plv:xp,plv:xp",                          -- reward XP other levels of this account read (same build), 6 at most
  side = "A" | "H", build = <client build, a number>, day = <day number>,
}
collect.mine = {               -- the last sweep
  build, day, char = "Name-Realm", plv, total = <ids asked>, read, secs, done = true | false,
  miss = "id,id",              -- every id asked on this build that gave no answer and still has no reading
  samples = { { id, kind = "choice" | "reward", n = <choices>, ni = <reward items>,
                choice = <call>, reward = <call>, choice2 = <call>, reward2 = <call> } },
}
-- <call> = { ok = true, n = <returns>, [1..n] } | { ok = false, err } | { missing = true }, as the survey packs them:
-- GetQuestLogChoiceInfo(1, id) and GetQuestLogRewardInfo(1, id), for the first 3 quests with a choice and the first
-- 3 with a reward item and no choice; choice2 / reward2 = the same calls at the second look, when there was one.
settings.mineRate = 1..50
```

Strings are cleaned as the collector does: titles and texts kept as the game gave them (cut at 2,000), `tagName`
and an objective's kind lose `; , |` and line breaks. Corrupt saved tables heal (odd keys and records dropped,
fields of the wrong type dropped); a `collect` table written by a newer Candle is left alone.

`collected/mined.json`: `{"quests": {id: {"readings": {"<build>|<side>": record}, "xps": {"<build>": {"<plv>":
[xp, day]}}}}, "sweeps": [summary]}`. One reading per build and side, the newest winning field by field; `xp`,
`money`, `plv` travel together and come from the reading whose XP is full, else the lowest character's.
**The character's name is not copied into `collected/`** (the repository is public).

## The rule for using a mined reading (three places, each tested)

The reward XP the game answers is for the asking character (`notes/client-data.md`), so:

- mined `xp` is the quest's FULL XP **only when `plv <= lv`, `lv > 0` and `plv < 60`**; any other mined XP never
  touches `q.xp`. It is kept (with `plv`, and in `xpAt` / `xps`) and feeds a second, separately counted table
  "XP by level difference, from mined readings" (`suggestions.md`, `suggestions.json` key `xpFactorsMined`,
  `mined-report.md`). The turn-in table's counts are not touched.
- mined `money` only when `plv < 60`.
- title, level, tag, group size (above 1), repeatable, objective text, reward items, choices: whenever read.
- a collector reading (`collect.quests[id]`; a turn-in's full XP) beats a mined reading field by field; a mined
  reading beats every other source, origin `game`.

1. `DB.lua` (live): `laid(mined, collector)` then the existing `merge`.
2. `tools/import_collected.py`: `mined_full`, `mined_view`, `overlay_mined`; the report is written with
   `overlay_mined` itself, so it says exactly what the build will do.
3. `tools/make_data.py`: `G.overlay_mined` before `G.overlay_quest`.

## Decisions where the task was silent

- **Repeatable**: 3.4 has no field for it. The game's "repeatable" sets bit 1 of `q.special` (the bit `Labels`
  reads), origin `game`. The game's "not repeatable" clears nothing.
- **"No tag" clears nothing either.** `tagName = ""` is saved (the tag call answered nothing after a successful
  load), but the overlays do not remove a shipped tag for it. Both cases are listed in `mined-report.md` under
  "Read but NOT laid over" for the owner to judge; changing the rule is three small edits.
- **A count is believed only when the item's name came with it** (see "What the survey's file showed"). An item
  without its name gets one more look a second later; after that its id is saved alone and the overlays keep
  the shipped count for that item (1 when the data does not list it). A quest saved that way is asked again by
  the first `/candle mine` of a later session (once a session, so it cannot loop).
- A load that fails is no answer even when the game knows a title (its reward answers could be empty for the
  wrong reason).
- A record with nothing in it (no title, level, text, objectives, tag, XP, money, items) is no answer.
- On the same build a lower character's `xp` / `money` / `plv` are never replaced by a higher character's
  (`/candle mine again` on a level 60 would otherwise throw full XP away); the higher figure goes to `xpAt`.
- A new client build replaces the record whole.
- Scaling quests (level -1) keep their level and XP.
- The saved summary's `miss` is cumulative per build (all ids still without a reading); `total`, `read`,
  `secs` are the last sweep's.
- The objective texts of `objs` are saved as given; nothing reads them yet (the overlays use `obj`).

## What the survey's saved file showed (read on 2026-11-16, read-only, from the game's WTF folder)

These shaped the code and the stand-in; they are observations of one file, not confirmed rules.

- `QUEST_DATA_LOAD_RESULT` came for all 12 quests, 0 s after the request for 6 whose title was already there
  and 0.37 s for the rest.
- `GetQuestLogRewardInfo(1, id)` gave 6 returns: **no name, no texture, 1, 0, nothing, the item id**. Quality
  0 also for green items (17759 Mark of Resolution, 4107 Tiger Hunter Gloves), and the same `1, 0` for a quest
  with no reward item at all. So the count and the quality in that answer look like fillers of an item the
  client had not loaded. `GetQuestLogChoiceInfo(1, id)` gave 8 returns (`3rd = 1, 4th = 0`) for quests without
  choices; none of the 12 had a choice.
- `GetQuestLogRewardXP` gave two equal values. `GetQuestTagInfo` gave `{ tagName, tagID }` (no `isElite`) or
  nothing. `GetSuggestedGroupSize` gave 0 also for the two elite quests. `IsRepeatableQuest` gave false 12 times.
- Objectives of item quests read `"0/15  "`: the item's name was not there yet either.
- Run through the new import as if they were mined (scratch folder, nothing kept): of the 12, title and level
  agree 12 times; **XP of 838 Scholomance: the game 550, shipped 560 (trace), read at level 36 for a level 55
  quest**, so "full" by the rule; money 964 (0 -> 1g 18s 13c) and 969 (90s -> 2g 43s); 969's text "Collect 10
  Frostmaul Shards" where the data has "Collect 4" (classic); 189 Bloodscalp Ears: Wowhead says 8 of item 4598,
  the game's first answer says 1 (a filler or the truth: not known).

## Assumptions not confirmed in game

1. `GetQuestLogChoiceInfo(i, id)` returns the name 1st, the count 3rd and the item id 6th, as
   `GetQuestLogRewardInfo(i, id)` does (the survey only saw empty answers of it). The samples will tell.
2. An item's name arrives within about a second of first being asked for, and then the count beside it is the
   real one. If names never come for quests outside the log, every item list is saved as ids alone (the shipped
   counts stay) and the samples' `choice2` / `reward2` show it.
3. The count in an answer without a name is not reliable (inferred from the fillers above).
4. A quest that loads with `success = true` answers "no tag", "not repeatable", 0 money and no items truthfully.
5. `GetNumQuestLogRewards(id)` / `GetNumQuestLogChoices(id)` count items only (no currency or spell rewards);
   at most 10 are read, a larger count is not read.
6. The load result's two values are `(questID, success)` (the survey handler assumed the same and got true).
7. `PLAYER_LEAVING_WORLD` exists on Forever (if not, the sweep still stops at `PLAYER_LOGOUT`; the survey now
   probes it).
8. How fast the game allows it is not known: default 10 a second, 5 waiting. Whether the server throttles or
   disconnects at 50 is not known; start at the default.
9. Whether the other faction's quests and other classes' quests answer is not known; they would be "no answer".
10. `plv <= lv` means full XP. The one counter-example candidate is quest 838 above.
11. The tooltip's first line with `wrapText = true` is the objective text (true for the 12 surveyed).
12. The game's "repeatable" means what QuestieDB's specialFlags bit 1 means.

## What the owner should do

1. Copy the addon folder again and **restart the game** (new file).
2. `/candle mine`. About 9 minutes at the default rate if the game answers at once; quests with reward items
   take a second longer each. Stay out of loading screens (they stop it; `/candle mine` goes on).
   `/candle mine status` at any time.
3. Tell the builder what the lines said: how many read, how many no answer, the seconds, and whether the game
   lagged, disconnected or printed "action blocked".
4. `/reload`, then send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua`. Expect the file to grow by
   roughly 2 to 3 MB (an estimate: about 5,500 records with their texts).
5. If you have a low character on the same account, `/candle mine` on it afterwards re-reads only the quests the
   first character was too high for (their XP then becomes the full amount).

Then the builder: `python tools/import_collected.py <file>`, read `collected/mined-report.md` (the item samples
first: they settle assumptions 1 to 3; then the "no answer" list for 9; then the XP section for 10), fix what
the samples show, `python tools/build.py --test`.

## Not done

- `PLAN.md`, `CLAUDE.md`, `CHANGELOG.md` were not edited (not this session's). For them: the `.toc` lists **38**
  files (CLAUDE.md says 37); 3.6 gains `collect.mined`, `collect.mine`, `settings.mineRate` (shapes above); 2.3 /
  2.4 could record the reward-call returns; 3.4's origin table: "Candle's collector **or mining sweep**".
- The 1,080 or so ids the client's `QuestV2` table has and Candle does not: the sweep walks `DB.questIds()` only.
- Objective counts (`objs[i][3]`) are saved and imported but not laid over `q.objectives` (QuestieDB's objectives
  have no counts; matching them by position needs a look at real readings first).
- The Settings "Data" card and `/candle collect` do not count mined readings (`/candle mine status` does).
- Pages that cache rows (the Zones table) do not redraw by themselves when a sweep changes a title; any other
  change or reopening the page does.
- `Xp.FALLOFF` is untouched: the mined table will give the factor at every level difference after one sweep.

## For CHANGELOG.md

- Added: `/candle mine` reads every quest from the game itself (title, level, tag, group size, repeatable,
  objective text, reward XP and money, reward and choice items) into the saved file, a few a second, without
  taking or changing anything; `mine stop`, `mine status`, `mine again`, `mine rate <n>`. A sweep can be stopped
  and continued, and a lower character can fill in the full XP a higher one could not be told.
- Added: what a sweep read shows at once in the game as "from the game", under what you saw yourself at a quest
  giver. Reward XP counts only when the character that asked was not above the quest's level.
- Added: `tools/import_collected.py` folds the sweep into `collected/mined.json` and writes
  `collected/mined-report.md`: every title, level, XP, money, reward item, choice and tag where the game
  disagrees with the shipped data, by where the shipped value came from, and XP by level difference measured
  from the sweep. The build lays those readings over the data.
- Changed: the survey also checks the event the sweep stops on.

## For PLAN section 7 (dated)

- 2026-11-16: `/candle mine` built (`Mine.lua`, 38 files in the `.toc`), with the import (`collected/mined.json`,
  `mined-report.md`) and the overlay in `DB.lua` and `make_data.py`. Off-game tests only: 36 test files, 0
  failed (mine_mock 17,173 checks, test_mined 75). **Not seen in game.** Open: the return positions of
  `GetQuestLogChoiceInfo`, whether item names and counts arrive, how fast the game allows a sweep, whether the
  other faction's quests answer.
- 2026-11-16, from the survey's saved file: the reward call answers an unloaded item as `nil, nil, 1, 0, nil, id`
  (quality 0 for green items), so its count is not trusted without a name; quest 838's XP was 550 at level 36
  against a shipped 560 (trace) although the quest is level 55.

## After the first real sweep (2026-11-16, planning session)

The owner ran it: level 36 Horde Paladin, 5,543 asked, 4,996 read, 547 no answer, 615 seconds. Results and what
changed because of them are in PLAN.md section 7 ("First `/candle mine`"). In short:

- Assumptions 1 to 3 above are **confirmed**: reward and choice calls give name 1st, count 3rd, quality 4th, item
  id 6th; the name and the true count arrive on the second look.
- Assumption 4 is **wrong for items, choices, repeatable and group size**: for a quest that is not in the log the
  game lists no choice items (693 quests where the data has some), sometimes no or fewer reward items, never
  "repeatable", never a group above 1. And a scaling quest answers the asking character's own level.
  New rule, in `DB.lua` (`laid`, `listsAll`), `import_collected.overlay_mined` (`keep`, how = "kept") and
  `make_data.py`'s tally: an empty answer removes nothing; items / choices are laid over only when they name
  every shipped item; money 0 never over shipped money; a level equal to the asking character's that differs
  from the shipped one is not laid over. Everything held back is listed under "Read but NOT laid over".
- Assumption 9: the other faction's quests **do** answer. No answer came for other classes' quests (267), many
  raid quests (239) and repeatable ones (297).
- Assumption 10 holds: against the 1,562 trace figures at or above the character's level the game's XP is equal
  or within 10%.
- The falloff is measured and now in `Xp.lua` / PLAN 4.2.
- Tests that assumed "a shipped value never has origin game" (`db_test.lua`, `mine_mock.lua`) now compare with
  the shipped record's own origin: the shipped data itself carries game readings since this sweep.

## After the second sweep (2026-11-17, planning session)

Level 1 Alliance character: 2,798 asked (reduced-XP quests + the ones without an answer), 2,258 read, 540 no
answer, 300 seconds. Details in PLAN.md section 7 ("Second `/candle mine`") and 4.2. What changed in code:

- `Xp.lua`: `q.xp` is the base; `Xp.at` rounds at 100% too, `Xp.full(q)` is the full figure as shown
  (`Model.lua`, `PaneQuest.lua` use it). The shipped figure and the game's differ by rounding for 1,087 quests.
- `import_collected.py`: `xp_round`, `xp_shown`, `xp_fits`, `xp_base` (the Python side of `Xp.lua`: change both
  together), `mined_view` adds `xpsAt`, `scales`, `lvSeen`; `overlay_mined` keeps a base the game's figure is
  rounded from, works a base out from two readings when the game's full figure does not give the reduced one,
  and lays neither level nor XP for a quest that scales; `overlay_quest` keeps the base under a turn-in's XP.
- `DB.lua`: the same for a player's own sweep and turn-ins (`Xp.round(q.xp) == xp` keeps `q.xp`); `m.scales`.
- `Mine.lua`: `lay` sets `scales = true` when characters of different levels were told different levels.
- Assumption 9 again: no answer is about the quest (519 of 540 are level 60: raid sets, class epics,
  repeatables), not about the asking character's class, level or faction.
- Money is not level dependent (2,250 of 2,250 equal at levels 1 and 36).
- Not understood: the level 1 character was told the choice items of 27 Horde quests the level 36 Horde
  character had got none for. Nothing depends on it.
