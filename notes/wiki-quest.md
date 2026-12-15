# The Compendium's quest page and Quests section (M1-044)

`KoboldsCandle/WikiQuest.lua`, after `WikiDungeon.lua` in the `.toc`. Logic only: no game call (its test greps for
them), no quest action (no Track, Share or Abandon: those stay in Candle's own window, `noauto_test`). Layout frozen to
the prototype `docs/work/kobolds-compendium/prototype/sections/quests.js`. Test: `tests/lua/wikiquest_test.lua`
(expectations from `tools/wikiquest_expect.py`, the prototype's data for 12 quests). Pictures: the
`compendium-quest*` scenes in `tests/lua/picture_scenes.lua`.

## Page kinds

| Kind | id / variant | What |
|---|---|---|
| `quest` | quest id | the quest page |
| `quests` | variant = zone key (`m1422`) or none | the table (the section's own page) |
| `questProgress` | variant `zone` / `chains` | progress by zone; the endgame chains |

## The quest page

`WQ.facts(id, env, {now})` gathers, `WQ.model(f)` draws. Everything comes from Candle's own brain:

- names: `Model.taggedName` (same-named quests told apart) for every quest shown;
- the character's state: `Rules.state` through `Box.env()`; words from `Box.stateWord`;
- the chain: exactly Candle's own quest page's, `Box.chainBlocks(id, env, true, { lists = all open })` (any chain,
  named or not; variants for another race or class left out by `Model.distinct`; a set of alternatives one step).
  Titled by Candle's chain name, else by its last quest (the prototype). Fix round 2026-12-13: it used to show only
  named chains (234 of 511 sampled quests lost theirs); the test compares 500 quests with `Box.chainBlocks`. Since
  M1-056 the chain is the quest's line (`Chains.line`, `notes/goals.md` "Lines"): 5096 is step 1 of 8 as in the
  prototype; `WQ.chain` skips Box's `role` groups and returns the lead-ins as `leads`, which `WQ.chainRows` shows as
  "before" rows (with the open quest's own breadcrumbs); a lead-in's page has no step number. M1-056 fix round:
  Box reads `Chains.shown`, so the Compendium's step numbers are the labels', the list's and the table's
  (`Chains.pos`); the other faction's steps come as greyed, numbered steps (`other`); the chains board keys a line by
  `line.key` and lists it once; a title never names a closed place ("Chain of N quests" then);
- "Getting there": `Box.thereLine` (Travel);
- objectives: the data's objective list; the count from the Compendium part (`C.objectives`, the game's quest record,
  mark G, or EG Link's copy, F). Without the part: no count (never invented);
- quest text: the Text part (`T.quest`), each piece marked by where it is from;
- "Other quests from <giver>": the Compendium part's ready-made list (`C.questsOf`) at once; when the part is absent or
  its lists refused, WikiData's creature facts gathered in slices (the page's only waiting block).

Every quest, creature, item and place linked goes through `Wiki.hidden(kind, id)`. A quest whose own zone is a closed
place (`Model.placeHidden`: only 8181 Confront Yeh'kinya, Zul'Gurub, today) is filed under the zone where it is taken,
its first giver's first spot (`WQ.takenZone`; none known: no zone), in the page, the crumb, the table (Query rows
refiled; a zone's table runs Query once more over `WQ.refiled(side)[zone]`) and the board; a spot inside a closed
place is not named either. A quest left out of Forever opens
as "Not known to be in WoW Forever" and nothing else. The not-in-the-game-yet rule is `Model.notInGameHidden`, applied
by Query, unchanged.

## The table

Query's job (`Query.start`, kept rows) in slices; pickers (Level, Side, Type, State, List) restart it and keep the
list's sort. "Not in the game yet" lists only the marked quests through a copy of the env with `showNotInGame` (the
settings' own switch); the rule itself is not touched. The List picker is offered only WITHOUT the Compendium part
(`KoboldDB.hidden`): the part leaves every marked quest out, so the choice would always be empty. A link column is
coloured as a link only where the row opens something (`WQ.plainUnless`: an area objective, an object giver, a row
with no reward item are plain ink). The side counts in the sub line count the character's side's
records in slices of 400 ids. The rows are let go 30 s after leaving (`WQ.tableLeft`), as WikiCreature's list. Measured
off-game (every quest, Horde): 43.8 MB while shown, 33.3 MB once the rows are let go, of which 32.4 MB is Candle's
shared caches (DB's decoded quest records, Model's and Chains' caches, which Candle's own views use too: `DB.reset`
would make them decode again, not this page's call) and 0.9 MB is left of ours. The test checks the last under 2 MB.

## The character's state: quest events

`WQ.EVENTS` (QUEST_LOG_UPDATE, QUEST_TURNED_IN, QUEST_ACCEPTED, QUEST_REMOVED, PLAYER_LEVEL_UP, as Window.lua) through
Candle's one event frame (`NS.on`). Only while a quest page, the table or the board is the page shown and the window
is open: one `Wiki.refresh` per burst, `WQ.REFRESH_DELAY` (0.5 s) later through `NS.after` (never in the events'
frame, so never inside the login's storm; no timer: no refresh). Shut, the page is only marked (`Wiki.rebuild`) and
judged when shown again. The page reads `NS.envVersion()`: a quest page rebuilds its facts; the table re-judges its
State column alone (`Rules.state` per kept row, `WQ.RESTATE_SLICE` rows a slice, no Query rerun; with the State
picker on, rows no longer in that state go); the board counts again in slices while the last whole count stays shown.
Errors are caught (`NS.caught`); after `WQ.ERR_CAP` (5) the hook switches itself off. Leaving a finished table no
longer throws its rows away before the 30 s.

Differences from the prototype: pickers instead of dropdown chips (the Compendium has no popup yet); no find box and no
Columns menu (columns drop by width instead); with no zone a Zone column instead of zone group rows (WikiList groups
are not sortable).

## The progress board

(M1-050: the Levels column is the prototype's rule, export_db.py's zone levelLow / levelHigh: the 15th to 85th percentile
of the zone's hostile creatures' levels, WikiPlaceData's index, the same range as the place page; "city" when the
creatures give none. It was the quests' 10th to 90th percentile, `Model.levelRange`: Mulgore read "~ 4 to 60". Hillsbrad
Foothills reads 22 to 57 by the rule (Alterac's creatures stand on its map). The quest table's names carry the
prototype's state mark in front, `WQ.stateIcon`: ready the game's "?", in the log the grey "?", to take the "!", another
side's none; the files are the Classic client's GossipFrame icons, ~ until seen in Forever.)

By zone: `Model.zoneList` zones with their quest counts, level range (~), log and ready counts from the character's log,
places from Kobold DB's hubs. The count is Candle's own `Model.zoneCount` (no quest of another side, race or class,
none marked not in the game yet) with the repeatable and seasonal quests Candle counts apart added back, which is the
prototype's figure: the review's three zones differ from Candle's "x / N" by repeatables only (Horde: Western
Plaguelands 54 + 12 = 66, Ashenvale 20 + 4 = 24, Tanaris 55 + 9 = 64; the prototype says 66 and 64). The old count
also took other races' and classes' quests (Orgrimmar 97 for a troll hunter, now 57 to 59). Done is Candle's done figure. Grouped by continent through `Model.zoneList`'s `group`, which asks the game's map info
for the parent map: off-game most zones fall under "Elsewhere"; in game they should sit under their continent
(unconfirmed). Endgame chains: the prototype's pick (`WQ.CHAINS`), each chain once, steps from Candle's chains.
