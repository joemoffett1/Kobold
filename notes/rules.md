# Logic layer: Rules, Xp, Labels, Chains, Model, Chat (notes from the logic session, 2026-11-15)

Status: built, 589 checks pass under LuaJIT (rules 180, xp 168, chains 54, model 142, chat 45). Off-game only.

## What was built

| File | Module | What |
|---|---|---|
| `KoboldsCandle/Rules.lua` | `NS.Rules` | 4.1 state + checklist (`Rules.state(q, env) -> state, reasons`, `Rules.reasons`), 4.3 colour (`Rules.colour(q, env [, state]) -> key, hard`), `Rules.isGrey`, `Rules.greyKnown`, `Rules.stateLine`, race / class sets (`RACES`, `CLASSES`, `raceIndex`, `classIndex`, `inSet`), `questName`, `factionName` |
| `KoboldsCandle/Xp.lua` | `NS.Xp` | 4.2: `Xp.at(q, level) -> xp, estimate, note`, `Xp.brackets(q)`, `Xp.line(q)` (the pane's line), `Xp.text`, `Xp.round`, `Xp.num`; tables `FALLOFF` (percent by level difference), `CONFIRMED`, `MAX_LEVEL` |
| `KoboldsCandle/Labels.lua` | `NS.Labels` | 4.4: `Labels.of(q [, side]) -> { {key, text, tip, estimate} }`, `Labels.text`, `isRepeatable`, `isSeasonal`, `isBuyable`, `sortGroup`, `SORTS` |
| `KoboldsCandle/Chains.lua` | `NS.Chains` | 4.5: `before(id, env)`, `after(id [, side])`, `afterAll`, `of(id [, side])`, `depth`, `goal(id, env)`, `index(side)`, `reset()` |
| `KoboldsCandle/Model.lua` | `NS.Model` | 4.6 `zoneCount(key, env)`, M2 `hubs(key [, side])`, `zoneList(env [, opts])`, `questRows(key, env, opts)`, `questRow`, `questDetail(id, env)`, `findZone`, `hereZone(env)`, `findQuests`, `levelRange`, `money`, `rewardText`, `clearCache`, `resetHubs` |
| `KoboldsCandle/Chat.lua` | `NS.Chat` | `/candle quest <id or name>`, `/candle zone [name]`, `/candle count [zone or all]`, `/candle chain <id or name>`, `/candle find <text>`, through `NS.command` / `NS.print` (guarded; every command runs inside `pcall`) |

The five logic files make no game call and load under LuaJIT with only `KoboldsCandleNS` defined. They read
`NS.DB` and each other only inside functions.

## .toc lines and load order

After `Core.lua` (Chat registers through `NS.command` at load time) and after `DB.lua`; Chat after the logic
files. Game.lua may come before or after: Chat reads `NS.env` only when a command runs.

```
Rules.lua
Xp.lua
Labels.lua
Chains.lua
Model.lua
Chat.lua
```

## Tests

```
luajit tests/lua/rules_test.lua KoboldsCandle
luajit tests/lua/xp_test.lua KoboldsCandle
luajit tests/lua/chains_test.lua KoboldsCandle
luajit tests/lua/model_test.lua KoboldsCandle
luajit tests/lua/chat_mock.lua KoboldsCandle
```

(`luajit` = `%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe`.) Each takes the addon folder, prints one line
`<name>: N checks, F failed`, and exits non-zero on a failure. `tests/lua/fixtures_logic.lua` is the synthetic
`NS.DB` (shapes of PLAN 3.4, made-up names and ids, a Horde / Alliance difference on quest 160) and the shared
harness (`F.check`, `F.eq`, `F.env`, `F.load`).

## Decisions taken where the plan was silent (smallest reading; change any by saying so)

1. **Race and class sets.** `q.races` / `q.classes` are read as `{ [index] = true }`; an array of indices and a
   raw Questie mask number are accepted too. Race index = position in PLAN 2.1's list (Human 1, Orc 2, Dwarf 3,
   Night Elf 4, Undead 5, Tauren 6, Gnome 7, Troll 8, Skyborne Alliance 9, Skyborne Horde 10). Class index = bit
   position + 1 (Warrior 1, Paladin 2, Hunter 3, Rogue 4, Priest 5, Shaman 7, Mage 8, Warlock 9, Druid 11).
   `env.raceIndex` / `env.classIndex`, else `env.race` / `env.class`, are Candle's **index** (Game.lua fills
   all four from `DB.raceSet` / `DB.classSet`; confirmed by the core session 2026-11-15). PLAN 3.3's "race bit"
   is wrong on this point: env never carries a bit. An index Candle does not know reads as not known.
   `Rules.indexOfBit(list, bit)` converts a Questie bit for DB.lua. `DB.raceSet` must return the index of
   `NS.Rules.RACES` / `NS.Rules.CLASSES`.
2. **minLevel nil on an old quest** is listed as "Level needed: not recorded" but does not make the state
   `unknown` (4.1 says only new quests do). On a new quest it does.
3. **Log state "failed"** counts as `active` (the quest is in the log).
4. **Reputation**: `env.rep` known but without that faction = not known (`unknown`), not 0.
5. **Skill**: `env.skill` known but without that skill = 0 (not learned) = fails.
6. **Grey** is `q.level < env.level - env.trivial` when the game gives no per-quest answer; a scaling quest
   (`level -1`) is taken as the player's level (yellow).
7. **Colour of states that are not open**: done dim, ready gold, active white, never / lost / locked / soon red,
   unknown amber. Only `open` gets the difficulty colour; "hard" (5 or more above) is returned as a second value
   and Model puts a "Hard" label first.
8. **XP**: the reduced amount is `ceil(xp * percent / 100)` (cmangos uses `ceilf` after the factor) and then the
   4.2 rounding; the full amount is never rounded. Brackets run to level 59; level 60 gains none. A bracket
   covering one level reads "at N", more than one "from N". Matches the 4.2 fixture line exactly.
9. **Chain depth**: an "any of" group counts as its shallowest alternative; a quest whose `next` names this one
   counts as needed before it; breadcrumbs join the group but do not add depth. `Chains.of` names the group
   after its deepest quest (lowest id on a tie) unless `DB.chainName(id)` or `DB.chainNames[id]` gives one.
10. **`Chains.before`**: the target is not a step; an "any of" group is one step placed after its chosen
   alternative's own needs (only the chosen one's ancestry is expanded); a parent counts as needed first.
   Cut edges touching the steps are returned in `steps.cuts`; a loop the build missed is cut where found and
   returned in `steps.loops` (never hangs).
11. **`Chains.after`** is `q.opens` only; `afterAll` walks `opens` transitively.
12. **Goals**: next step = first step not done; warnings for every exclusive on an unfinished step, every
   breadcrumb of an unfinished step that is not done and not itself on the path, every step (or "any of" group
   with no viable alternative) that is `never` / `lost` / missing (then `reachable = false`, `why` = the first).
13. **Zone count**: `soon` counts as locked (and also in `soon`); `ready` / `active` are counted as `active`,
   inside `total`. `never` is counted in `never`, outside `total`.
14. **Hubs**: givers = npc and object starters of the zone's quests and of its `startsHere` quests, placed by
   their first spawn on the zone's map; item starters and givers not on the map are left out. Hub key
   `h:<first giver key>`, name "near <giver with most quests>", position = mean of its givers; sorted busiest
   first. `DB.hubName(map, x, y)` (M3) replaces the name when it answers.
15. **Zone list groups**: zones by continent = `env.mapInfo(env.mapInfo(map).parent).name`; dungeons, raids;
   categories by `Labels.sortGroup` (class, profession, seasonal); everything else "Other" (PvP categories too,
   the plan's list has no PvP group).
16. **Quest rows**: Show "can" = state `open` only. My faction hides a quest only when `q.side` is set and differs
   from `env.side`. Find matches name, giver, hub and id. Sections main, startsHere, repeatable (repeatable =
   specialFlags 1 or daily / weekly / monthly flags). Marks: `~` classic origin of name / level / minLevel / XP or
   an estimated XP figure; `*` own mark; `?` state unknown or XP not known.
17. **Elite / Group labels** read `q.elite` / `q.groupSize` (or `q.tag = {elite, group}`): not in 3.4; the
   collector or Wowhead layer has to put them there.
18. **Chat** prints at most 40 quest lines a command (`Chat.MAX_LINES`).

## What other sessions must change for this to fit

- **Game.lua (candle-core)**: done the same day: `env.map` (`C_Map.GetBestMapForUnit("player")`) and
  `env.raceIndex` / `env.classIndex`. `Model.hereZone` walks `env.mapInfo(map).parent` from a sub-map up to a
  zone the data has.
- **DB.lua**: `DB.raceSet(gameRaceId)` / `DB.classSet(gameClassId)` (asked for by Game.lua) must return the
  index of `NS.Rules.RACES` / `NS.Rules.CLASSES`, and `q.races` / `q.classes` must use the same indices.
  `q.preAll` may keep QuestieDB's negative ids: Rules and Chains read the absolute id and honour the sign.
  Fields 33, 34 and 36 are single quest ids in QuestieDB (u24); 3.4 calls them lists: both are read.
- **DB.lua (optional, read when present)**: `DB.faction(id) -> name` (reward and requirement text; else
  "faction <id>"), `DB.skillName(id)`, `DB.chainName(id)` or `DB.chainNames`, `DB.hubName(map, x, y)`,
  `DB.sortGroup(sort)` or a category zone's `group` field ("class" | "profession" | "seasonal" | "pvp"), and on
  quests `elite` / `groupSize`.
- **DB.cuts** entries are read as `{from = prerequisite, to = quest}` or positional `{prerequisite, quest}`.
- **Model caches** counts per env table until `NS.envVersion()` moves, and the hub map and chain index until
  `Model.resetHubs()` / `Chains.reset()`; DB.lua should call those two when it lays collector data over the
  shipped data (M3).
- **Performance**: `Chains.index(side)` decodes every quest of a side once, on the first chain question
  (`Labels.of` asks for the chain label, so the first quest row triggers it). In game that is a pass over all
  quests in one frame; if it stutters, DB.lua could ship the edge list, or the page could warm it up over frames.

## Questie and QuestieDB sources: what they say, and what changed (for PLAN 4.1 and section 7)

Read 2026-11-15 by web fetch (`sources/` did not exist yet): QuestieDB `src/meta/questMeta.lua` and
`src/corrections/enum/quests.lua` at `4dbb82440a27856f8dccf57094a5d792cdc7cc9b`, Questie
`Database/QuestieDB.lua` (`QuestieDB.IsDoable`, `IsPreQuestGroupFulfilled`, `IsPreQuestSingleFulfilled`) at
`da56b36c54ca4777c1d4747bdb9c009b37560307`. Ported into `Rules.lua` (credit in its header; NOTICE.md must list
both commits). The helpers IsDoable calls in other files (`HasProfessionAndRankLevel`,
`HasFactionAndReputationLevel`, `HasSpecialization`, `IsSpellKnown`) were not read.

**Fields 33, 34 and 36** (questMeta.lua comments, each a single quest id, type u24):
- 33 `availableUntilCompleted`: "Quest that must remain uncompleted for this quest to stay available."
  IsDoable: completed = not doable. Candle: done = `lost`. **Matches PLAN 4.1.**
- 34 `availableStartingWith`: "Quest that must be active or completed for this quest to become available."
  IsDoable: neither completed nor in the log = not doable. Candle: `locked` until it is done **or in the log**.
  **Correction**: PLAN 4.1's table only says `startingWith` fails; the in-log case passes.
- 36 `disabledByQuest`: "Quest that temporarily disables this quest while active." IsDoable: in the log = not
  doable; completion is not checked. Candle: in the log = `locked`; done = no effect. **Correction**: PLAN 4.1
  puts "a `disabledBy` quest is done" under `lost`; it belongs under `locked` as "a `disabledBy` quest is in the
  log", and done does nothing.

**Other corrections to PLAN 4.1, from IsDoable:**
- `preAll` (preQuestGroup): a prerequisite that is not done still counts as met when one of **its own**
  `exclusive` quests is done (you took the other branch); a negative id in the list skips that substitution.
  And Questie judges `preAll` **only when the quest has no `preAny`** ("mutually exclusive to each other and
  preQuestSingle is more prevalent"): Candle then shows the `preAll` lines as soft (not judged).
- `ranks` (requiredRanks, 35): "Alternative profession rank requirements": **one pair met is enough**, not every
  pair (PLAN 4.1 says "every pair"). A negative value has a rule in Questie's HasProfessionAndRankLevel that was
  not read; Candle judges it `unknown`.
- `breadcrumbs`: IsDoable makes a quest not doable while one of its breadcrumbs is in the log (you get it by
  turning the breadcrumb in). Candle: that case is `locked` ("Turn in X first: it leads here"); otherwise the
  warning only. PLAN 4.1 listed `breadcrumbs` among the fields that never change the state.
- `spec`: judged only when above 0, as Questie does.

**Matches PLAN 4.1:** races, classes (a set that does not hold you = `never`); `preAny` one done; `parent` in
the log; `next` done or in the log = gone; `breadcrumbFor` target done or in the log = gone; `exclusive` done or
in the log = not doable (Candle: done = `lost`, in the log = `locked`); `spell` positive must be known, negative
must not; rep min / max read as PLAN states (Questie's helper not read).

**Not in IsDoable:** level needed and `maxLevel` (Questie checks levels elsewhere); Candle keeps PLAN 4.1's rows.
IsDoable also checks achievements, daily-quest activity, invasion and arena rules: not ported (no data for them).

**Quest sorts** (enum/quests.lua, grouped by the file's own comments), in `Labels.SORTS`:
Classes -395 -372 -263 -262 -261 -162 -161 -141 -82 -81 -61; Professions and skills -398 -377 -373 -371 -324
-304 -264 -201 -182 -181 -121 -101 -24; Holidays and recurring events -404 -402 -378 -376 -375 -374 -370 -369
-366 -364 -41 -22 -21 (Seasonal label); BATTLEGROUNDS -25 (PvP label). Everything else, Forever's NIGHT_ELF
-676, CAMPING -666 and THE_HIGH_ORDER -660 included, is a plain category. questFlags RAID 64, DAILY 4096, WEEKLY
32768, MONTHLY 65536 and specialFlags REPEATABLE 1 agree with PLAN 2.1.

Note from Game.lua (core session): `env.skill` is always nil until U6 is settled, so every skill and rank
requirement shows "not known"; `env.spell` answers true or nil, never false, so "must know spell X" is not known
until the spell is known, and "must not know X" is locked once it is.

## Assumptions not confirmed (for PLAN section 7)

- 2026-11-15: the XP falloff factors and the rounding are the original game's (PLAN 4.2, U8); `ceil` after the
  factor is cmangos's, also unconfirmed for Forever.
- 2026-11-15: level 60 is taken as the level where no XP is gained (`Xp.MAX_LEVEL`), from PLAN 3.3's range.
- 2026-11-15: a reputation the game does not list for a faction is treated as not known.

## Review fixes (L1, 2026-11-19; off-game tests only)

- **The log comes first** (`Rules.state`): a quest in `env.log` is `ready` / `active` before `done` or a hand mark of
  done is looked at. `"failed"` is still `active`; `reasons.failed = true` and `Rules.stateLine` says "Failed".
- **What "done" means for a repeatable quest**: Candle never makes it done itself. A turn-in seen this session
  (`QUEST_TURNED_IN`) adds a quest to the session's done list only when neither the data (`Labels.isRepeatable`) nor
  the game (`C_QuestLog.IsRepeatableQuest`, guarded) calls it repeatable. Whether the game's completed list ever
  holds a repeatable quest is NOT known (the stage 0 probe round, P8, records it): when it does, the game is believed
  and the quest shows done until it is in the log again (the log comes first).
- **Skill** (`env.skill`, `env.skillAll`): `skillAll == false` means the game's list may miss some (a folded header in
  the classic skill list): a skill line not listed is then "not known" (the quest goes to "Might be for you"). True or
  not given: not listed = 0 (as before). The game adapter fills both (Game.lua, `Game.probes.skill` names the call).
- **Reputation**: `repReason` calls `env.repNote(factionId, value)` (pcall) when env has it, so the adapter re-reads a
  reputation only when an answer a requirement uses could change.
- **Names** (review R14): every quest a reason names goes through `Rules.tagged(id, env)` (`Model.taggedName`, looked up
  at call time; Rules loads before Model). While a tag is being worked out (Model.distinct asks Rules again), inner
  calls give the plain name (`Rules.naming()`): no loop, and those texts are never shown. No faction known: both
  factions' names when they differ ("A / H"). A quest the data lacks: "a quest Candle has no data for (quest N)".
- **Missing prerequisites** (R20): a preAll / preAny (all alternatives) / startingWith (all) / parent the data lacks
  carries `missing = true` on its reason; it still locks (the game may have the quest), View says "Needs a quest Candle
  has no data for". `Rules.known(id, side)` answers whether the data has a quest on either side.
- **Model.distinct's hiding** reads the race and class requirements alone (`raceClassNever`, not the state): a tag then
  depends on faction, race and class only and is kept per those (`Model.questTag`), not per env. Since the logic
  review (LG, 2026-11-19) `raceClassNever` tests the two sets itself (`Rules.inSet`) instead of building the whole
  `Rules.reasons` checklist; `Model.distinct(ids, env, { keep = set })` never hides an id of `keep` (View passes the
  quests held or done: LG1).
  Same-named lookups use a name index per side built once (`Model.nameIndex`, dropped by `Model.resetNames`, which
  `Chains.reset` and `Model.clearCache` run); `Model.distinct` asks `Chains.part` (key and step) instead of `Chains.of`.
- **Chains.depth** keeps no memo for a quest on a loop the build did not cut: its depth is worked out from itself each
  time, so it no longer depends on which quest was asked first. Unnamed chains are named after their deepest quest,
  tagged (kept per side and root until `Chains.reset`).

## Logic review fixes (LG, 2026-11-19; off-game tests only, NOT seen in game)

- **A reason's text is made when it is first read** (LG7). Every reason that names another quest (preAll, preAny,
  startingWith, parent, next, breadcrumbFor, exclusive, untilDone, disabledBy, breadcrumbs, suggest) carries a
  metatable whose `__index` makes `r.text` on the first read and keeps it in the table (`rawset`); kind, ok, effect,
  quest(s), need, missing, soft are plain fields as before. `Rules.state` reads no text, so it names nothing and builds
  no name index: the first state of a session went from 102 ms to 0 ms (LuaJIT). The text says what the env said when
  the reasons were made. `Rules.lazyText(r)` (tests) is true while the text is still to be made. A loop over a
  reason with `pairs` does not see `text` until it was read once (nothing in the addon does that).
- **The name index can be built a slice at a time**: `Model.warmNames(side, budget)` adds `budget` quests (200 by
  default) per call and answers true once whole; any question that needs the index before then finishes it at once.
  The whole index is about 85 ms per side off-game; in 300-quest slices, 19 calls of about 5 ms (the first 10 ms).
  Nothing calls it yet: the game adapter (Game.lua) should, once a frame after login, so that the first list does
  not pay it (measured: first Ashenvale list 95 ms cold, 6 ms after warming).
- **`raceClassNever`** tests `q.races` / `q.classes` with `Rules.inSet` (a race or class not known fails nothing, as in
  `Rules.reasons`). After one collector reading (`Model.resetHubs`) a zone's rebuild averages 2.9 ms (5.3 before);
  the worst zone runs `Rules.reasons` about once per quest (224 times for 250 quests) where it ran 954 times.
