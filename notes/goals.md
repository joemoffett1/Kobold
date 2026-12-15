# M6 goals session: chains and goals (2026-11-15)

Files owned and written: `KoboldsCandle/Chains.lua` (extended), `Goals.lua` (new), `PageGoals.lua` (new),
`Chat.lua` (three commands and the copy window), `tools/chain_names.py` (new), the generated
`KoboldsCandle/DataChains.lua`, `tests/lua/goals_mock.lua` (new), `tests/lua/chains_test.lua` (additions),
`tests/lua/fixtures_logic.lua` (one function added at the end, nothing changed), `tests/py/test_chain_names.py`
(new), this file. `Rules.lua` and `Xp.lua` needed no change. Nothing committed. **Nothing seen in game.**

## What was built

| Part | What |
|---|---|
| `tools/chain_names.py` | The hand-written list of named chains (PLAN 4.5): each a name plus the **name** of the quest(s) it ends with, per side where the factions differ. Resolved against the built data; a name it cannot find or cannot tell apart is an error naming the chain, and nothing is written (exit 1). Also bakes every chain group with each quest's depth, faction limit and the group's zone, per side, stamped with the data build. Writes `KoboldsCandle/DataChains.lua` and `tools/out/chain_names.txt` (the report). `--check` resolves and reports only; `--data <shipped.json>` reads another file. |
| `DataChains.lua` | `NS.DataChains = { v, stamp = { built, questiedb, quests, questsH }, named = { { key, name, kind, estimate, series, A = {ids}, H = {ids} } }, groups = { A = "<zone>|<id>:<depth>[a|h],...;...", H = ... } }`. 77 KB (all `Data*.lua` 4.62 MB, 55% of the budget). |
| `Chains.lua` | Every existing function and return shape kept. Added: `Chains.of` returns also `estimate`, `nameKey`, `kind`; the baked index (`Chains.bakedValid()`, `Chains.useBaked(on)`); `Chains.rootOf(key, side)`, `Chains.zoneOf(root, side)`, `Chains.steps(key, env)`, `Chains.listSlice(env, start, budget)`, `Chains.listProgress(env)`, `Chains.list(zoneKey, env [, opts])`, `Chains.zones(env)`, `Chains.named(side)`, `Chains.namedFor(side)`, `Chains.find(text, side)`, `Chains.warnings(id, env)`, `Chains.paneLines(id, env)`, `Chains.text(key, env)`, helpers `stepIds`, `stepText`, `stateWord`, `zoneLabel`, `STATE_RANK`. Goal warnings now carry `level` ("warn"; "info" for a loop). |
| `Goals.lua` | `NS.Goals.has(id [, charKey])`, `add(id) -> ok, why`, `remove(id) -> ok, why`, `list([charKey]) -> ids`, `onChange(fn)` (fn(charKey)), `canEdit(charKey)`, `me()`, `summary(id, env)`, `summaries(env [, charKey])`, `MAX = 50`. Saved as `KoboldsCandleDB.goals["Name-Realm"] = { ids }` through `NS.rdObj` / `NS.rdArr`. |
| `PageGoals.lua` | `NS.page{ key = "goals", order = 3, ... }` (replaces the placeholder), module `NS.GoalsPage`. Bar: My goals, Chains, Zone, Find (+ the shell's Details). Left: the list of the view. Right: the checklist of the goal or chain picked. Footer: count and cap (goals) or count and counting progress (chains); a "Copy as text" footer button while something is picked. Registers its pane section through `NS.QuestPane.section` (at load, or at `NS.onStart`, or on first show). |
| `Chat.lua` | `/candle copy <chain or quest>`, `/candle goal <id or name>`, `/candle goal remove <id or name>`, `/candle goals` (`/candle goal` alone = `goals`). `Chat.copyWindow(title, lines)`: frame `KoboldsCandleCopy` (kit window, plain fallback), a multi-line read-only edit box with the text selected, "press Ctrl+C, then Escape". Without a frame the lines go to chat. `/candle chain` shows `~` after a hand-given name. |

Nothing tracks, accepts or shares a quest; `noauto_test.lua` passes (34 files, 347 checks). The copy window does
**not** put itself in `UISpecialFrames` (a Blizzard list, PLAN 3.8): Escape works while the edit box has focus.

### The checklist (`Chains.steps`)

Members of the group, minus quests locked to the other faction and ids not in the data, ordered by depth then id.
The alternatives of a "one of" requirement are **one step** only when nothing else in the chain needs any of them
on its own and no alternative belongs to another "one of" set (otherwise each stays a single step: showing 201 as
"one of" would hide that 202 needs exactly 201). An "any of" step's state is its best alternative's (a done one
first). The forward view (`step.opens`) is `q.opens` plus `q.next`, the other faction's quests left out.
`next` = the first step not done that can be taken now (ready / active / open), else the first not done that is
not never / lost, else the first not done. `blocked` = every step left is never / lost.

### The list (`Chains.list`)

Named chains first (DataChains order), then every chain with **3 or more steps this side may take**, sorted by
zone name then chain name; a named chain is listed with 1 or more such steps. A chain is listed under ONE zone:
the home most of its quests (this side may take) share; on a tie the deepest quest's home, else the lowest key.
Judged in slices (`Chains.listSlice`, the page uses 10 groups a frame via `NS.after(0, ...)`), kept per side until
`NS.envVersion()` moves or another env table is passed. `Chains.list(zoneKey, env)` judges that zone's chains at
once (a zone has few), so the Zone filter never waits.

## .toc lines and order

```
DataChains.lua      after the other Data*.lua (before DB.lua is fine; it is read only inside functions)
Goals.lua           after Game.lua (planned order: ... Game.lua, Goals.lua, Counts.lua ...)
PageGoals.lua       after PageNow.lua, before PageSearch.lua (planned order); it needs CandleShell.lua before it
```
All three are new files: the game must be restarted. Chat.lua and Chains.lua are already listed.

## `tools/build.py` (for the planning session)

Run `python tools/chain_names.py` **right after the `data` step** (`make_data.py`), and stop the build when it exits
non-zero (as `step()` does). It reads the committed `KoboldsCandle/Data*.lua` through `DB.lua` with LuaJIT (exactly
what ships; falls back to `tools/out/shipped.json`) and `wowhead/quests.json`; it needs no `sources/`, so it can
also run when the build skips the dump (0.5 s). When `make_data.py` writes new data and `chain_names.py` does not
run, the stamp no longer matches `DB.meta` and Chains.lua falls back to the live index (correct, about 0.1 s slower
on the first chain question).

## Named chains shipped (21 since the follow-up below; 19 at first)

Every name is `~` (original-game knowledge or Candle's own zone label): Wowhead's `series` reaches only 10 quests in
the data today (28 quest pages fetched), none of them an anchor. The report in `tools/out/chain_names.txt` lists
them; quests counted per side (A / H):

| Key | Name | Kind | Quests A / H | Ends with |
|---|---|---|---|---|
| onyxia | Onyxia's Lair attunement | attunement | 19 / 17 | A Drakefire Amulet (6502), H Blood of the Black Dragon Champion (6602) |
| naxxramas | Naxxramas attunement | attunement | 94 / 94 | The Dread Citadel - Naxxramas x3 (9121, 9122, 9123); the group also holds the Naxxramas armour quests |
| aq-gates | The Scepter of the Shifting Sands | attunement | 32 / 32 | Bang a Gong! (8743) |
| ubrs-key | Upper Blackrock Spire key | key | 2 / 2 | Seal of Ascension (4743) |
| scholo-key | Scholomance key | key | 48 / 48 | The Key to Scholomance (A 5505, H 5511) |
| shadowforge-key | Shadowforge Key | key | 2 / 2 | Dark Iron Legacy (3802) |
| celebras | The Scepter of Celebras | key | 2 / 2 | The Scepter of Celebras (7046) |
| dreadsteed | Warlock: Dreadsteed | class | 12 / 12 | Dreadsteed of Xoroth (7631) |
| charger | Paladin: Charger | class | 14 / - | Again Into the Great Ossuary (7666, Paladin category) |
| whirlwind | Warrior: Whirlwind Weapon | class | 7 / 7 | Whirlwind Weapon (1792) |
| bear-form | Druid: Bear Form | class | 7 / 7 | Body and Heart (A 6001, H 6002) |
| aquatic-form | Druid: Aquatic Form | class | 4 / 4 | Aquatic Form (A 5061, H 31) |
| call-of-earth | Shaman: Call of Earth | class | 4 / 11 | A 94375 (new), H 1518 and 1521 |
| call-of-fire | Shaman: Call of Fire | class | 5 / 14 | A 94468 (new), H 1527 |
| call-of-water | Shaman: Call of Water | class | 10 / 14 | A 94505 (new), H 96 and 1103 |
| thunderfury | Thunderfury, Blessed Blade of the Windseeker | legendary | 3 / 3 | Rise, Thunderfury! (7787) |
| atiesh | Atiesh, Greatstaff of the Guardian | legendary | 6 / 6 | Atiesh, Greatstaff of the Guardian x4 (9257, 9269, 9270, 9271: one per class) |
| zephras | Zephras Isle story line | story | 59 / - | The Magical City of Dalaran (94946) |
| riverglades | Riverglades story line | story | - / 39 | Bloodmaster's Ring (95063) |
| hyjal-summit | Mount Hyjal story line | story | 19 / 19 | To the Summit of Eternity (A 91688, H 95248) |
| shendralas | Shen'dralas story line | story | 17 / 17 | Not on Squealing Terms (93606) |

(A "-" = no anchor on that side, so the chain has no name there. A group counts every quest linked to it,
both factions' included; the list and checklist show only what the side may take.)

**Left out** (and why): Molten Core attunement and Blackwing Lair attunement (Attunement to the Core, Blackhand's
Command: in the data, linked to no other quest, so not a chain); Hunter Rhok'delar and Priest Benediction (no quest
of those lines found by name); Hunter Training the Beast (one quest per race with the same name, in separate
groups); Camping (the biggest group, 167 quests: 101 in the Camping category joined to Mulgore's Rites of the
Earthmother; its deepest quest is a Mulgore one, so a name would mislead: owner to decide); the other Forever-new
lines (named after their deepest quest by the plain rule).

## Tests and check counts

```
luajit tests/lua/goals_mock.lua KoboldsCandle      # 423 checks
luajit tests/lua/chains_test.lua KoboldsCandle     # 80 checks (54 before)
python tests/py/test_chain_names.py                # 79 checks
python tools/chain_names.py --check                # the real list against the shipped data
```
Unchanged and passing: `rules_test` 180, `xp_test` 168, `chat_mock` 45, `noauto_test` 347.
`python tools/build.py --test --no-build`: **30 test files, 0 failed, 0 skipped** (I did not run the full build:
it rewrites the `Data*.lua` files the data2 session owns while it works).

`goals_mock.lua` covers: named chains resolve and show `~` (and a series-backed one does not); a chain's checklist
in order with an "any of" step; the forward view; warnings for an exclusive and a breadcrumb (and none when done,
when the rival is in the log, for a done quest); goals unreachable for the wrong faction and behind a lost step,
each saying why; the list (named first, by zone, the other faction's chain left out, an unnamed pair left out, zone
filter, slices, the cache following `NS.envVersion`); copy text; Goals add / remove / twice / not in the data /
reload / cap of 50 / damaged saved list cleaned / another character read-only / no character yet; the page's rows
in each view, the checklists, a step click with and without `NS.QuestPane`, `NS.QuestTable`'s menu on steps, the
pane section, Zone and Find, footer, copy window, the window drawing the page with no error; another character's
goals shown read-only; `/candle goal`, `goal remove` (by name and id), `goals`, `copy` (chain name, quest id, lone
quest, nothing, no word); PageGoals, Goals and Chains each loaded alone, the page without Goals.lua and without
DataChains; and on the **real data**: every named anchor resolves for both sides with the right name and `~`, the
baked groups give the same chain key, step, depth and name as the live index for every quest of both sides
(0 differences), `Chains.list` over every zone for the troll, the Alliance list, the deepest chain's last quest as
a goal has a next step, the Chains view's rows, copy text of a named chain.

## Timings (LuaJIT, this machine)

- `Chains.index`: **0.003 s** a side from the baked groups against **0.096 s** live (decoding every quest of the side;
  0.21 s for both). So the first chain question no longer decodes 5,535 quests (notes/rules.md "Performance").
- `Chains.list` for every zone, cold (decodes each chain quest once and judges it): **0.08 to 0.15 s**, 465 groups,
  288 chains listed for the Horde troll (19 slices of 25; the page uses slices of 10 = 47 frames). About 0.3 ms a
  group. The game's Lua is slower than LuaJIT; the slices are there so it never stalls a frame.
- `tools/chain_names.py`: 0.5 s.

## Decisions taken where the plan was silent

1. **Named chain = the whole connected group of its anchor**, as `Chains.of` names groups. A group holds whatever
   the data links to it (Naxxramas's attunement group holds its 90 armour quests).
2. Anchors may carry `side`, `level`, `minLevel`, `zone` (home name), `new`, `needs` (name of a prerequisite),
   `last` (opens nothing, no next) and `count` (every match meant, exactly N). These are the only ways a repeated
   name is told apart; all anchors of a side must lie in one group, else the build fails.
3. Forever-new story lines are named after their zone ("Zephras Isle story line"), one per new zone, on its longest
   line; the name is Candle's, so `~`.
4. Baked groups are trusted only while `DB.meta` (built, questiedb, counts.quests, counts.questsH) equals the stamp.
5. `Chains.list` lists a chain under one zone; the Zone filter matches that zone only (a chain crossing zones shows
   under the one most of its quests are in). The other faction's chains are not listed (no "My faction" switch on
   this page); a chain is listed when it has 3 or more steps the side may take (named: 1 or more).
6. Progress `done / n` counts steps (an "any of" step is one), not quests.
7. Goals cap: **50 a character**; the 51st is refused with the cap named. Damaged entries (not whole positive
   numbers, repeats) are dropped and the cleaned list written back on read.
8. A goal's steps are `Chains.goal`'s (what it needs, then itself): a breadcrumb is not a step there, only a warning.
9. `Chains.warnings` (from the quest's own point of view): exclusive not done and not in the log; breadcrumb not
   done, not lost, not never; and an **info** line "Leads to X: lost once you take X" on a breadcrumb itself.
   A done quest has none.
10. Clicking a step opens `NS.QuestPane.show(id)` (which, on this page without the quest pane, goes to Zones);
    without `NS.QuestPane` the Goals pane shows the quest's lines itself (`QuestPane.rows`, else
    `Model.questDetail`) with "< Back to the checklist".
11. Saved page settings: `settings.goalsPage = { view = "goals" | "chains", zone = "all" | zone key }`; Find is this
    session only.

## Assumptions not confirmed in game

- Every chain name (original-game knowledge or Candle's zone label), shown `~`.
- That the game's Lua handles a 37 KB string literal per side in `DataChains.lua` (Lua 5.1 has no limit on
  string constants; not loaded in game yet).
- That `UIPanelScrollFrameTemplate` exists on Forever (plain ScrollFrame fallback) and that a multi-line EditBox
  in it selects with `HighlightText` and copies with Ctrl+C.
- That 10 groups a frame keeps the frame time unnoticeable in the game's Lua.
- That the copy window's Escape (edit box `OnEscapePressed`) is enough without `UISpecialFrames`.

## Requests for other sessions

- **Planning**: the `.toc` lines and the `build.py` step above. CHANGELOG bullets below.
- **zones (PaneQuest.lua / Model.lua)**: the pane already shows "Chain n of m: <name>" from
  `Model.questDetail`, and its breadcrumb line ("Breadcrumb: X leads here (take it first or lose it)"); my section
  adds "Part of <chain> (n of m)" and "Do X first or lose it" as the brief asked, so the pane says both twice.
  Either drop the pane's own chain row and breadcrumb warn row, or tell me to drop mine. Also `Model.questDetail`
  marks the chain `~` when `c.named`; use `c.estimate` (new field) so a series-backed name loses its `~`.
  A click on the pane's chain row could call `NS.GoalsPage.showChain(row.chain)` (opens its checklist).
- **data2**: when `make_data.py` changes `DB.meta`, run `tools/chain_names.py` after it (or the baked index is
  ignored until it is).

## Dated findings for PLAN section 7

- 2026-11-15 (M6, off-game): named chains, goals, the Goals page and `/candle copy | goal | goals` built and tested
  off-game (goals_mock 423, chains_test 80, test_chain_names 79 checks). 19 named chains ship (3 attunements,
  4 keys, 8 class lines, 4 Forever-new story lines), all `~`: Wowhead's quest `series` covers 10 quests in the
  data (28 quest pages fetched), none an anchor. Molten Core and Blackwing Lair attunements are single quests in
  the data (no chain). 465 chain groups of 3 or more quests per side, 288 listed for a Horde character.
- 2026-11-15: baking the chain groups into `DataChains.lua` makes the first chain question 0.003 s instead of
  0.1 s a side under LuaJIT; the live index gives the same result for every quest of both sides.

## Sizes and positions only a look in game can settle

1. Goals list columns: Name (flex, at least 150), Zone 104 (gives way third), Done 52, Next step 140 (second),
   State 92 (first). Do they fit beside the 390 px pane at 920 / 1010 / 1050?
2. The bar: My goals and Chains toggles (4 and 12 px apart), the Zone choice (12 px after; its box sized for
   "Stranglethorn Vale"), Find 130 px, then the shell's Details at the right: one row at the smallest window?
3. The pressed look of the My goals / Chains toggles.
4. Section heads in the Chains list as `band` rows (gold text): readable, and not mistaken for chains?
5. The amber " !" after a goal's name (goal with an exclusive or breadcrumb warning).
6. The checklist pane: state words in the 110 px right column ("Requirements not known" may be cut).
7. Indented "opens:" and "!" lines (six spaces) under steps: visible as belonging to the step above?
8. "Copy as text", "Set ... as goal", "Remove goal", "Show its chain" as gold text lines in the pane, not buttons:
   clear enough that they are clickable?
9. The footer's "Copy as text" button (shown while a goal or chain is picked).
10. The copy window: 480 x 340 at (0, 60) from the centre, strata DIALOG, title at the kit window's place, hint at
    (14, -28), scroll area from (14, -48) to (-32, 14), edit box 430 x 280, font ChatFontNormal.
11. The "Counting chains: n of m looked at ..." line while the slices run (about 47 frames).

## CHANGELOG bullets (for `[Unreleased]`)

- Added: the Goals page: pin quests as goals and see each one's next step, what is left, what it would lock you
  out of and why it may be out of reach; every quest chain of three or more quests by zone with its progress and a
  step-by-step checklist that shows what each step opens. 19 named chains (attunements, keys, class quests, the
  new zones' story lines), names marked `~`.
- Added: `/candle goal <quest>`, `/candle goal remove <quest>`, `/candle goals`, and `/candle copy <chain or
  quest>`, which opens the chain as text to copy with Ctrl+C.
- Added: quest details warn "Taking this locks out X" and "Do X first or lose it", and say which chain a quest is
  part of.

## Follow-up, 2026-11-15 (planning session's three requests after the wave-2 merge)

- The pane section (`NS.QuestPane.section`) now gives only "Taking this locks out X" and the info line "Leads to X:
  lost once you take X", under the head "Choices"; "Part of <chain> (n of m)" and "Do X first or lose it" are left
  to the pane's own rows. `Chains.warnings` / `Chains.paneLines` still return all of them (the Goals page uses
  them). `NS.GoalsPage.showChain(key [, env])` (key = "c<root>", a named key or a quest id) switches to Chains,
  selects the chain, unfolds the details pane and shows the Goals page: the checklist is in the pane.
- `/candle find`'s help line points to `/candle search <text>` for the window.
- Two named chains of a fifth kind, `legendary`: Thunderfury (3 quests) and Atiesh (6; its last quest exists 4
  times, one per class, anchored with `count = 4`). Both `~`. Camping stays unnamed. 21 named chains now.
- `DataChains.lua` regenerated (77,610 bytes, stamp = current data: 5,535 quests, 69 Horde records). Checks:
  goals_mock 472, chains_test 80, chat_mock 45, test_chain_names 83; `python tools/build.py --test --no-build`:
  30 test files, 0 failed, 0 skipped.

## Lines: the chain a quest page shows (M1-056, 2026-12-13)

A group (above) joins every quest that touches another through preAll, preAny, parent, next or breadcrumbFor,
direction ignored. Fine for the chains list; wrong for "step x of n": Scarlet Diversions (5096) was step 4 of 26
(lead-ins 5093/5094/5095, the key line, the cauldron line 5228.., Alas, Andorhal 105). The quest pages now use
`Chains.line(id, env)`:

- **Back**: `Chains.prevOf(x, side, vside)`: of x's preAll then preAny, not a lead-in of x, in the data: the one whose
  `next` names x first, then one the side may take, then the first listed (the prototype's `pre[0]`). With no
  prerequisite at all, a quest whose `next` names x (not a breadcrumb; viewable first, lowest id).
- **Forward**: `next`, unless the quest is a lead-in of it (`breadcrumbFor` = next), else the one quest opened that
  needs it (`nextRaw`). **Symmetric** (fix round): `nextOf(x)` is that quest only when its `prevOf` is x, so walking
  from any step of a line gives the same line and every step one number. Each quest once.
- **Alternatives**: a step whose next quest needs one of several (preAny, two or more, this step among them) is that
  set ("One of these N quests"), seen the same from either of them or from the next quest. Second fix round: a
  step's same-named quests whose `next` names the next step, with the same step before (`nextTwins`: race or class
  variants the data links by `next` only), join that set: 1794 The Tome of Valor (dwarf) with 1793 (human), step 1
  of 8; 7670 with 7638, step 1 of 6. A quest with nothing before it that is such a variant walks from the next step.
- **Fork starts** (second fix round, the rule written down): a quest with no `next` that opens two ways or more (20
  Blackrock Menace opens 19 and 115) has no line of its own and is step 1 on each way's page. That is the approved
  prototype's rule (`compendium.html` `chain`: 20 has no chain, 19's is 20, 19), checked over every Horde quest: 54
  such quests, none the prototype gives a chain of its own.
- **Lead-ins**: the breadcrumbs of the first step and of the open quest: `line.leads`, a `group` block with
  `role = "lead"` and items in list `chain:lead`, never steps. A lead-in with nothing before it shows the line it
  leads to (`line.lead`, no step number; the head says "N steps").
- **Other chains met here**: `line.opens` / `line.needs` (off the line), `role = "opens"` / `"needs"` groups after
  the steps on Candle's page. The Compendium page keeps its "Handing this in also opens" note. GraphBox is unchanged.
- **Side**: drawn for the open quest's own side when it has one; the other faction's quests stay as steps,
  `{ id, other = true }` (`line.others`), drawn greyed (state "never") and numbered (34 pages today).
- **Key**: `line.key` = `"l" .. lowest id of step 1 .. ":" .. last step`, the same from every quest of the line; the
  chains board lists a line once.
- **Name**: a named chain anchored on a quest of the line. A name naming a closed place (`Chains.placeClosed`:
  `Model.placeHidden` with the Compendium part, else a dungeon or raid 90% or more of whose quests the data marks
  not in the game, `Chains.CLOSED_SHARE`, with `Chains.CLOSED_MIN` 5 quests or more, never one of
  `Chains.OPEN_PLACES` (the owner's ruling: Onyxia's Lair, Hyjal Summit, The Barrow Deeps, open whatever the data or
  the part say). An ASSUMPTION (PLAN.md 7): Naxxramas, Ahn'Qiraj, Zul'Gurub, Molten Core today; Blackwing Lair 2/2
  and Ruins of Ahn'Qiraj 1/1 are too few to judge) gives way to the first quest not marked not in the game, and to
  "Chain of N quests" when that name names one too (`line.renamed` = the place). 9122: "Chain of 4 quests", with and
  without the part. A line whose every quest is marked not in the game is none. Unnamed lines have no head text.
- **One title rule** (second fix round): `Chains.title(name, steps, n, side, env, hidden)` is the rule above, used
  wherever a chain is named: `Chains.line` (the pages), `Chains.pos` (labels, badge, Chain column, `/candle chain`,
  the pane line), `Chains.of` (a group: the Chain filter's words, the chains list, `Chains.text`, `/candle copy`) and
  `Chains.named`. `Chains.find` no longer matches a name naming a closed place (its key still does).
- A line of one quest is no chain on the pages (its lead-ins are its "Keep in mind" notes).
- **One number everywhere** (fix round): `Chains.shown(id, env)` is the page's view of the line (Model.distinct
  run on it; only "one of" alternatives are dropped when hidden, single steps never, so the count never shifts):
  Box's chain block and the Compendium (`WQ.chain`) read it. `Chains.pos(id, env)` -> `{ index, count, key, name,
  sortName, named, estimate }` (nil for a lead-in) is the same numbers for one quest, cached by quest id under a key
  of side, race, class and the not-in-game switch (`Chains.posKey`; `Chains.POS_MAX` 8,000 in `POS_BUCKETS` 4, the
  oldest bucket dropped; cleared by `Chains.reset`): Labels, the detail row, `View.chain` (the list badge, tips), the
  All quests Chain column and `/candle chain` read it.
- **Cost** (second fix round; the review measured 812 ms and ~17 MB cold, 607 ms again after every quest-log change,
  because the env version was in the key). Now: no quest log, done set or version in the key; the log reaches a line
  only through a quest marked not in the game that the game shows, so an answer keeps its line's marked quests and
  whether each was hidden and is worked out again only when one changed. `prevOf` / `nextRaw` / `hiddenPlaceIn` are
  kept per quest or name; a line's steps (`lineShape`) are kept per its last quest and shared by every quest whose
  walk ends there (the walk is symmetric; a walk that loops, or a shape that does not hold the quest's start where
  its walk says, is worked out alone). `Chains.pos` skips Model.distinct (hidden variants never change a number) and
  works an unnamed line's tagged name out when first read (`sortName`, the plain name, is what the Chain column sorts
  by). `closedByData` reads the quests on the side being walked (the other side's records cost 130 ms to decode).
  Measured with the JIT off over the 3,600 Horde quests of the test data (steps of 50 rows, `Query.BUDGET`): cold
  fill 464 ms / 96.6 MB allocated (worst step 127 ms) -> 52 ms / 12.9 MB (4.7 MB kept, worst step 6 ms); a quest
  turned in 353 ms / 66.3 MB -> 1 ms / 0.2 MB (nothing worked out again); the Chain column's sort keys 3 ms.
- **`/candle chain`** (second fix round): on a line it prints the quest page's blocks (`Box.chainBlocks`: the steps
  numbered as the page numbers them, "<- this quest", the other faction's steps marked, the "one of" sets and the
  lead-ins with their quests, "Also opens / needs"); it listed `Chains.goal`'s steps (206 said "step 4 of 4" over 7
  steps; 496 quests differed). A quest on no line still lists what it needs.
- `Chains.of` / `steps` / `list` stay groups where a group is meant: the chains list, the All quests Chain FILTER
  (`row.group`), GraphBox, goals, and Model.distinct's "part N of M" name tag. Kobold DB's `chain_names.py` bakes
  groups only; lines are worked out at run time.
- Whole-set check against the prototype (`tools/chain_expect.py`, stride 1): 3,065 of 3,973 equal, every other with
  a known reason (`notes`: PLAN.md 7, M1-056 fix round).
- Tests: `tests/lua/chainline_test.lua` (5096 is 1 of 8, lead-ins, the cauldron line, every line linked by the data,
  the 500-quest agreement of both pages, the prototype's chains from `tools/chain_expect.py`, the hidden-place
  rename). `box_test.lua`'s fixture chains now name their `next` (the data's lines do). Fix round: one number on
  every surface, symmetry over all quests, keys, other-faction steps, titles with and without the part, and a made
  set of quests for each walk rule with an instruction budget against loops (260 checks). Second fix round (298):
  reset drops the kept answers, a log change works nothing out again, a hidden line shows once a quest of it is in
  the log, 1794 / 7670, `/candle chain` = the page on 504 quests, fork starts as the prototype, the title rule on
  groups, the filter's words, `/candle copy`, the chains list and the named list, the closed-place minimum and the
  owner's open raids.
