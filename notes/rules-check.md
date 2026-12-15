# Rules check: Candle's relation fields against the source they came from (agent G, 2026-11-17)

Off-game only. Nothing here was seen in the game. Questie's code is evidence of what its authors found, not proof
of what Forever does: every rule below that is not in PLAN.md section 7 as seen in game is **not confirmed**.

## Sources read

- Questie `Database/QuestieDB.lua` at **d0fe921** (`sources/Questie`, the commit NOTICE.md and PLAN 7 record):
  `QuestieDB.IsDoable` (lines 695-960), `QuestieDB.IsDoableVerbose` (967-~1400, the "why" version Questie's
  authors keep in step with IsDoable), `IsPreQuestGroupFulfilled` (643), `IsPreQuestSingleFulfilled` (678),
  `IsExclusiveQuestInQuestLogOrComplete` (628). `Rules.lua`'s header named da56b36, the commit read by web fetch
  on 2026-11-15; PLAN 7 records that IsDoable did not change between the two.
- QuestieDB `src/meta/questMeta.lua` at **e1652ce** (field comments).
- **Not in the checkout**: `AvailableQuests.lua` (Questie's comment says it "checks child quests differently and
  before IsDoable", `QuestieDB.activeChildQuests`), `QuestieProfessions` (skill / ranks / specialization),
  `QuestieReputation`, `DailyQuests`, `QuestieCompat.IsSpellKnown`. Their rules were not read and are not filled
  in from memory.

In Questie, "done" = `Questie.db.char.complete[id]`, "in the log" = `ActiveQuests.GetAll()[id]` (any log state).
Candle: `env.done[id] == true`, `env.log[id] ~= nil` ("active", "ready" or "failed").

## Questie's rule per field, as its code applies it

IsDoable returns false at the first check that fails, in this order: quest done; blacklists (auto, manual); races;
preQuestSingle; classes; reputation; requiredSkill; requiredRanks; preQuestGroup **only when there is no
preQuestSingle**; parentQuest; nextQuestInChain; exclusiveTo; specialization; requiredSpell; achievements;
breadcrumbForQuestId; breadcrumbs; disabledByQuest; daily rules; availableUntilCompleted; availableStartingWith;
invasion; arena. Levels are not in IsDoable (they are in IsDoableVerbose and elsewhere).

| Field | Questie (file, function) | Done | In the log |
|---|---|---|---|
| 12 preQuestGroup (`preAll`) | IsPreQuestGroupFulfilled | every id done; an id not done still counts when one of **its own** exclusiveTo is done; a negative id skips that substitution | not considered |
| 13 preQuestSingle (`preAny`) | IsPreQuestSingleFulfilled; IsDoableVerbose adds: when the list has ONE id, not done, and one of that id's exclusiveTo is done (or in the log), the reason is "exclusive quest completed" (or "in quest log") | one done | not considered |
| 12 vs 13 | IsDoable judges the group only without a single list ("mutually exclusive ... single is more prevalent"); **IsDoableVerbose judges both** | | |
| 14 childQuests (`children`) | not read by IsDoable | | |
| 15 inGroupWith (`group`) | not read by IsDoable | | |
| 16 exclusiveTo (`exclusive`) | IsDoable | one done = not doable | one in the log = not doable |
| 22 nextQuestInChain (`next`) | IsDoable; questMeta: "Quest that makes this quest unavailable once active or completed" | not doable | not doable |
| 25 parentQuest (`parent`) | IsDoable; questMeta: "must be active" | not doable unless in the log | in the log = passes |
| 27 breadcrumbForQuestId (`breadcrumbFor`) | IsDoable, "Check if this quest is a breadcrumb" | target done = not doable | target in the log = not doable. Another lead-in to the same target in the log: **deliberately not checked** (commented out: "Breadcrumbs to the same quest are not always exclusive to eachother") |
| 28 breadcrumbs | IsDoable, "Check if this quest has active breadcrumbs" | a lead-in done: no effect | a lead-in in the log = the target is not doable |
| 33 availableUntilCompleted (`untilDone`) | IsDoable | done = not doable | no effect |
| 34 availableStartingWith (`startingWith`) | IsDoable | done passes | in the log passes |
| 36 disabledByQuest (`disabledBy`) | IsDoable | no effect | in the log = not doable |

Nothing in IsDoable looks at whether a lead-in's target is itself locked or lost, or at the lead-in's own state when
judging the target.

## Comparison with `Rules.state` and the decision on each difference

Candle shows every quest and says why it cannot be taken; it splits Questie's "not doable" into `locked` (can
still be met) and `lost` (gone for good). The owner's definition of a lead-in is respected: lost once the quest it
leads to is taken or done, and nothing else (a lead-in to a zone already finished still leads to its quest).

| Field | Candle before | Same as Questie? | Decision |
|---|---|---|---|
| breadcrumbFor | target done or in the log = `lost` | yes | kept. Text fixed: a target only in the log said "you did X"; now "you took X". A lead-in to a locked or lost target stays open (both sources and the owner's definition) |
| breadcrumbs, lead-in in the log | target `locked`, "Turn in X first: it leads here" | yes | kept |
| breadcrumbs, otherwise | soft warning "take it first or lose it" for **every** lead-in | Questie: no effect | warning was wrong in two cases, fixed: a lead-in already **done** said "take it first or lose it" (now a ticked line "Lead-in done: X"); a lead-in this character can **never** take or has **lost** (the other faction's, another class's) still warned (now left out, as `Chains.warnings` already did) |
| breadcrumbs, other lead-in in the log | another lead-in to the same target stays open | yes | kept |
| next | done or in the log = `lost` | yes | kept; text "you took" for the log case |
| exclusive | done = `lost`, in the log = `locked` | yes | kept |
| parent | not in the log = `locked` | yes for "not doable" | **changed**: parent done and not repeatable = `lost` ("Locked out: X is done (it had to be in your log)"), because it can never be in the log again; a repeatable parent (or one not in the data) stays `locked` |
| preAll | all done; rival-of-prerequisite substitution; negative id skips it; soft when `preAny` exists | yes (follows IsDoable) | **changed**: a negative id whose quest is closed by its own rival = `lost` (it can never be done and nothing replaces it). The IsDoable / IsDoableVerbose split on judging both lists is moot: **0 of 5,543 quests** carry both fields in either faction view; Candle keeps IsDoable's reading |
| preAny | one done, else `locked` | yes | **changed**: when every alternative is not done and closed by one of its own rivals (done) = `lost` ("Locked out: needs X, but you did Y"). Questie's verbose check does this for a list of one; Candle applies it to any list where every alternative is closed. A rival only in the log leaves it `locked` |
| startingWith | done or in the log | yes | kept |
| untilDone | done = `lost`, log no effect | yes | kept |
| disabledBy | in the log = `locked`, done no effect | yes | kept |
| children, group | never change the state | yes (IsDoable does not read them) | kept |

Also fixed: `Rules.stateLine` for a `lost` (or `never`) quest showed the first failure of any kind, so a lost quest
that also missed its level read "Level 40"; it now names the first failure of the deciding kind.

Not changed, and why: breadcrumbs while the lead-in is in the log stay `locked` (Questie hides the target then;
whether the game itself refuses it is not known); a lead-in in the log whose target is done or taken is still
shown `active` (state of a quest in the log wins, PLAN 4.1), and its checklist says its target is taken.

## What changed in `Rules.lua`

- `closedBy(prereq)`: a prerequisite's own rival that is done.
- `preAll`: negative id closed -> effect `lost`, text "Locked out: needs X, but you did Y".
- `preAny`: every alternative closed -> effect `lost`, same text pattern.
- `parent`: done and not repeatable (`Labels.isRepeatable`, else specialFlags 1) -> `lost`.
- `next`, `breadcrumbFor`: "Locked out: you took X" when X is only in the log.
- `breadcrumbs`: done lead-in = `breadcrumbDone` (soft, ticked, "Lead-in done: X"); a lead-in whose own state is
  `never` or `lost` adds no reason; its state is asked one level deep only (a module-local guard), so lead-ins
  that point at each other cannot recurse.
- `stateLine`: first failure of the deciding effect.
- Header: both commits of this check. Contract unchanged: pure logic, no game call; unknown env values still give
  `unknown`.

New reason kind `breadcrumbDone` (soft, `ok = true`): `Model.questDetail` lists it with the requirements as a
ticked line (only `breadcrumb` goes to the warnings). No other module reads it.

## Effect on the real data (the two stand-in characters of `tests/lua/real_mock.lua`)

| Character | States changed | Lines changed (state line or lead-in warnings) |
|---|---|---|
| Horde troll, level 12, 24 quests done | 1: `locked -> lost` | 117 |
| Alliance human, level 30, nothing done | 0 | 88 |

Horde counts: locked 2,432 -> 2,431, lost 2 -> 3; everything else unchanged. Alliance unchanged. The stand-ins
have done few quests, so few states can move; how many quests the new `lost` paths can reach at all (Horde view):
228 quests whose every "one of" alternative has rivals, 31 with a non-repeatable parent (2 more with a repeatable
one), 2 with a negative `preAll` id.

Ten examples:
1. 795 Seal of the Earth (Horde): `locked -> lost`, "Locked out: Broken Alliances is done (it had to be in your
   log)" (parent 793 is in the stand-in's done list).
2. 782 (Horde, already lost): state line "Level 40" -> "Locked out: you did Broken Alliances".
3. 364 (Horde, open): the warning for lead-in 363 is gone (363 is `never` for a troll).
4. 788 Cutting Teeth (Horde, done): the warning for lead-in 4641 is gone (4641 is lost once 788 is done).
5. 1473 (Horde, never): the warning for lead-in 1478 is gone.
6. 1524 (Horde, never): four warnings gone (1522, 1523, 2983, 2984).
7. 1796 (both views, never): four warnings gone (4736-4739).
8. 1708 (Alliance, locked "Do one of: Furen's Armor"): the warning for lead-in 1704 is gone (not for a human warrior).
9. 1646 (Alliance, never): three warnings gone (2997, 2999, 3000).
10. 5, 11, 33, 95, 148, 261 (Alliance quests seen by the Horde troll, never): one warning each gone.
Of the 117 Horde line changes, 79 are on the other faction's quests; of the 88 Alliance ones, 57.

Data notes seen on the way: 1 quest per view has a `breadcrumbFor` whose target does not list it in `breadcrumbs`
(Candle's rules read both fields separately, so nothing breaks).

## Tests

- `tests/lua/rules_test.lua`: 180 -> **236 checks, 0 failed**. New block "check against Questie's IsDoable", on
  made-up quests 9001-9051 served by a wrapper: lead-in in the log, target in the log, target done, both in the
  log, lead-in ready, lead-in done, another lead-in in the log, the other faction's lead-in, lead-in to a locked
  and to a lost target, unknown log / done, a loop of lead-ins; parent in the log / not / done once / done
  repeatable / unknown; next in the log and done (texts); "one of" with one or two alternatives closed, one open,
  a rival only in the log, unknown; exclusive done / log / neither; untilDone in the log vs done; startingWith in
  the log; disabledBy out of the log; preAll rival substitution. Quest 182's test changed `locked` -> `lost`.
- `python tools/build.py --test --no-build`: **35 passed, 2 failed, 2 skipped** (the two that need `sources/`).
  The 2 failures are fixture counts in files this agent does not own, both caused by fixture quest 182 (in zone
  m1411) now being `lost`. With the lines below changed (checked on copies): model_test 164 checks 0 failed,
  chat_mock 45 checks 0 failed.
- `tests/lua/real_mock.lua` does **not** pin state counts (it prints them); no line of it must change. It passes
  (40 checks).

### Lines that must change in files this agent does not own

`tests/lua/model_test.lua`:
```
line 37:  eq(c.lost, 5, "five locked out (109, 111, 112, 114, 115)")
      ->  eq(c.lost, 6, "six locked out (109, 111, 112, 114, 115, 182)")
line 41:  eq(c.lostText, "5 locked out", "locked out named")
      ->  eq(c.lostText, "6 locked out", "locked out named")
```
`tests/lua/chat_mock.lua`:
```
line 84:  check(c:find("5 locked out", 1, true), "count names the locked out ones")
      ->  check(c:find("6 locked out", 1, true), "count names the locked out ones")
```

## Assumptions (none confirmed in game)

- Questie's rules are its authors' findings, not the game's: in particular that a target is hidden while its
  lead-in is in the log, and that a lead-in is gone once its target is taken (also the owner's definition).
- A parent quest that is done and not repeatable can never be in the log again, so its child is lost.
- A prerequisite closed by its own rival can never be done (the rival lock-out is permanent once done), so a quest
  that needs it with no substitute is lost. Questie's verbose check states this for a "one of" list of one only.
- A lead-in that is `never` or `lost` for this character needs no warning on its target.

## Lines for the planning session

**PLAN.md 4.1**, `lost` row, append: "; a `parent` quest is done and not repeatable; every `preAny` alternative
(or a negative-id `preAll` prerequisite) is closed because one of its own `exclusive` quests is done".
After the `untilDone` / `startingWith` / `disabledBy` paragraph, add: "Checked field by field against Questie's
`IsDoable` and `IsDoableVerbose` at d0fe921 on 2026-11-17 (`notes/rules-check.md`): every relation field agrees.
A lead-in (`breadcrumbFor`) is lost once its target is in the log or done, and only then; its target is `locked`
while the lead-in is in the log; a lead-in that is done, or `never` / `lost` for the character, gives the target no
warning. No quest in the data carries both `preAll` and `preAny`."
In "Fields that never change the state", `breadcrumbs` -> "`breadcrumbs` (a warning on the destination quest,
4.5, except that a lead-in in the log locks it)".

**PLAN.md section 7**, new bullet: "**Rules checked against Questie's own rule** (2026-11-17, agent G, off-game,
`notes/rules-check.md`): IsDoable / IsDoableVerbose at d0fe921 read field by field; Candle agreed on every relation
field. Changed: a quest whose parent is done (not repeatable), or whose every 'one of' alternative is closed by
that alternative's own exclusive quest, is now `lost` instead of `locked`; 'you took X' when X is only in the log;
a lead-in already done, or one the character can never take, no longer warns 'take it first or lose it'; a lost
quest's state line names the lock-out, not a missing level. Stand-ins: Horde 1 state changed (795 Seal of the
Earth locked -> lost), 117 lines; Alliance 0 and 88. rules_test 236 checks. Not confirmed in game: that the target
is refused while its lead-in is in the log; that a done parent's child is gone."

**CHANGELOG.md**, under `## [Unreleased]`:
- Fixed: a quest whose parent quest is finished, or whose every possible prerequisite was closed by the other
  choice, now shows "Locked out" instead of "Locked".
- Fixed: "Locked out: you took X" when X is in your log (it said "you did").
- Fixed: a lead-in quest you already did, or one your character cannot take, no longer warns "take it first or
  lose it" on the quest it leads to.
- Fixed: a locked-out quest's line names the lock-out, not a level it also misses.

**CLAUDE.md**: none needed (no new command, file or rule for builders). Optionally, under Build and test:
"`notes/rules-check.md` is the field-by-field check of `Rules.lua` against Questie's `IsDoable`; re-check it when
the Questie commit moves."
