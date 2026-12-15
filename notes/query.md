# Q1: the query logic for the Table view (agent B, 2026-11-17)

Pure logic, no window, no game call, nothing saved: `KoboldsCandle/Query.lua` (`NS.Query`). Tests:
`tests/lua/query_test.lua` (made-up quests, 961 checks) and `tests/lua/query_mock.lua` (real data through the
stand-in client, 30 checks, counts pinned, timing printed). Not seen in game: there is nothing to see until U3 builds
the window on it.

## API as built

```lua
Query.filters() -> { def, ... }            -- key, title, kind ("set"|"range"|"number"|"text"|"flag"), from, value, tip
Query.filter(key) -> def | nil             -- nil for an unknown key, and for "consider" without a Consider module
Query.values(key, env) -> { {value, text [, group]} } | nil   -- fixed choices: state, side, labels, consider, zone
Query.labels() -> { {key, text, group} }   -- every label key (type labels, then objective kinds; group "objective")
Query.columns() -> { def, ... }            -- key, title, align, default, sortable, cell(row), sort(row), tip(row)?
Query.column(key) -> def | nil             Query.defaultColumns() -> { keys }
Query.start(spec, env [, opts]) -> job     -- opts.keep = true: not replaced by a later start; opts.ids = { id, ... }: the queue is those ids
  job:step([budget]) -> done               -- at most budget (Query.BUDGET = 50) quests; the sort is its own step
  job:rows() -> rows | nil                 -- in order, once done (nil while running or when cancelled)
  job:ids() -> ids | nil                   job:progress() -> judged, total
  job:sort(key, desc)                      -- re-sorts what was found, judges nothing again
  job:cancel()                             job:values(key) -> { {value, text, n} } the found rows carry, commonest first
  job.notes, job.errors = { {id, error} }, job.stats = { steps, judged, most }, job.columns (known keys only)
Query.run(spec, env) -> rows, job          -- the whole job at once (tests, chat)
Query.sortRows(rows, sort) -> rows         Query.row(q, env) -> row      Query.unseen(q [, all]) -> bool
Query.describe(spec [, env]) -> text, parts   -- "Zone: Westfall · Level 10 to 18 · Can take"; parts = { {key, text} }
Query.strict = false                       -- true: unknown filter / column / sort keys raise (the tests set it)
```

`spec = { filters = { [key] = value }, sort = { key = <column key>, desc = bool }, columns = { keys } }`. A filter
whose value is nil, an empty list or blank text is off. Unknown keys are left out with a line in `job.notes` (an
error with `Query.strict`). `columns` is only checked and echoed as `job.columns` (default: the ten below).

Replacement: a new `Query.start` makes the job started before it answer `step()` with `true` at once, doing nothing
and keeping no rows, so a window that forgets to stop the old one pays nothing. Nothing in Query schedules itself
(no timer: the window calls `step` from its own OnUpdate or `NS.after`).

A row is `Model.questRow(q, env, q.home, "main")` (state, colour, hard, XP now / full, labels with "Hard", giver,
hub of its own zone, marks, ...) plus: `q`, `zoneKey`, `zoneName`, `sortName`, `giverKeys` ("n:", "o:", "i:"),
`labelKeys`, `typeText` (objective kinds), `otherText` (the other labels), `rewardKnown`, `money` (nil = not
known, 0 = none), `items`, `choices`, `rep = { {faction, amount, name} }` (largest first), `chain` (`Chains.pos`: the quest page's line numbers, M1-056 fix round), `group` (`Chains.of`: the Chain filter),
`endsIn`, `endsInName`, `opens` (count), `chance` / `chanceKnown` / `chanceItems`, `unseen`, `sideKey`.

## Filters

Checked cheapest first: on the record alone, then those needing `Rules.state`, then those needing the whole row
(the row is built only for quests that passed the first two).

| key | kind | value | matches |
|---|---|---|---|
| zone | set | key or list; `startsHere = true` | `q.home`; with startsHere also the zone's `startsHere` list (that faction's view) |
| level | range | `{min, max}` or a number | `q.level`; a scaling quest (-1) counts at `env.level` |
| needs | range | same | `q.minLevel`; not recorded never matches |
| xpNow | number | n, or `{min, level}` | `Xp.at(q, level or env.level) >= n`; no level = nothing known |
| xpFull | number | n | `Xp.full(q) >= n` |
| state | set | state keys | `Rules.state` (9 states, `Query.STATES`) |
| ignored | flag | true / false | the player's "ignore" mark: only / hidden |
| labels | set | keys; `match = "any"` (default) or `"all"`; `none = {keys}` | `row.labelKeys` (every label of `Labels.of`, "Hard", the objective kinds, Escort, Ends in, Returns) |
| side | set | "A", "H", "both" | `q.side` (nil = both) |
| giver | set | "n:id", "o:id", "i:id" | any starter |
| hub | set | hub keys of `Model.hubs` | `row.hubKey` (the hub in the quest's own zone) |
| rewardItem | set | item ids | fixed or choice |
| money | number | copper | known money `>= n` (a reward not known never matches) |
| rep | set | faction ids, `min = n`; `true` = any | `repReward` with a non-zero amount (a loss counts unless `min` is set) |
| chain | set | chain keys "c<root>"; true / false | `Chains.of(id).key`; in any / no chain. The filter means the GROUP: every chain that leads into another (prerequisites, `next`, breadcrumbs, direction ignored), so its rows can sit on several lines, each with its own "N of M" in the Chain column (M1-056). Its words say "Chain group: <name>" and claim no step count; the name goes through the one title rule (`Chains.title`: none names a closed place) |
| unseen | flag | true / false; "all" or `{on, all = true}` | a `~` value: name, level, level needed, XP (the table's own `~`); `all` = any field |
| consider | set | kinds | only when `NS.Consider.forQuest` exists: any row of `Consider.forQuest(id, env)` with that `kind`; kinds from `Consider.KINDS` when given, else the proposal's seven |
| text | text | plain text | name, objective text, each objective's text (any case); a number also finds the id |

`Query.values` gives the choices for state, side, labels, consider (only with the module) and zone
(`Model.zoneList` names and groups). Giver, hub, reward item, reputation and chain have no fixed list: the window
searches (`DB.find`, `Chains.find`, `Model.hubs`) or offers `job:values(key)`, the values in the current result.

## Columns

Default on (the mockup v2 table): Quest, Level, Needs, XP, Money, Reward, Reputation, Giver, Type, State.
Off: Full XP, Hub, Zone, Labels, Chain, Ends in, Opens, Drop chance, Side, Id. Every column sorts.

| key | cell | sort key |
|---|---|---|
| name | name + marks (`~ * ?`) | lower name |
| level | 12, "scales", ? | level (-1 for scaling) |
| needs | 10 or ? | minLevel |
| xpNow | "~1,950", "-" at 60, ? | XP now |
| xpFull | 2,450 or ? | full XP |
| money | "1g 50s", "-" none, ? not known | copper |
| reward | "1 of 3 + 1 item", "-", ? (tip: the item names) | item names, choices first |
| rep | "+250 Stormwind (+1)" (tip: all) | largest amount |
| giver | starter name ("item: X" for an item) | lower name |
| hub, zone, endsIn | names | lower name |
| type | objective kinds ("Collect, ~Escort") | lower text |
| labels | the other labels (tip: each label's own tip) | lower text |
| chain | "3 of 7" from `Chains.pos`, the numbers of the quest page (tip: the chain's name, `~` when original-game) | the chain's plain name (`sortName`, no tag), then its line key, then step |
| state | "Can take" (tip: the state line) | `Model.STATE_ORDER` |
| opens | count or "-" | count |
| chance | "~35%" (" ?" after it when some item objective has no figure) | percent |
| side, id | Alliance / Horde / Both factions; id | key; id |

"-" = none, "?" = not known. Order is total: the sort key (nil last in both directions), then level, lower name, id.
Drop chance = for each item objective, the best chance among its droppers; the worst of those over the objectives.

## Counts on the real data (pinned in `query_mock.lua`)

Alliance human, level 13, nothing done; the stand-in's Horde troll, level 12.

| query | count |
|---|---|
| Westfall (m1436), Alliance view | 52 (= the zone's own list) |
| Westfall, Can take, level 13 | 17 (= Rules.state over every quest) |
| the same without repeatable and seasonal | 16 (= `Model.zoneCount(...).open`) |
| Westfall, Collect | 23 |
| Durotar, Can take, the stand-in troll | 19 |
| reputation with Stormwind (72) | 450 (= a plain scan of repReward) |
| any reputation | 3,343 |
| text "boar" | 43 (DB.find's name matches are all among them) |
| in a chain (Alliance) | 4,181 |
| not yet seen in Forever (the table's `~`) | 556 (any field: 4,201) |

The counts move when the data is rebuilt; update `PIN` from the test's output.

**Since P2-055 (2026-11-29)** a job leaves out the quests hidden as "not in the game yet"
(`Model.notInGameHidden`; `job.stats.notInGame` counts them; `env.showNotInGame = true` brings them back). The
counts above are with them shown (`PIN_ALL` in the test). With them hidden, the default: reputation with
Stormwind 442, any reputation 2,901, "boar" 42, in a chain 3,764, not yet seen 98, no filter 5,032 of 5,644.
`notes/not-in-game.md`.

## Timing (LuaJIT on the owner's machine, os.clock, 5,543 quests, 50 a step)

| pass | total | worst step |
|---|---|---|
| first, nothing decoded or cached | 472 ms | 28 ms (chain index, hubs, decoding) |
| every quest a row, sorted by XP | 304 ms (0.055 ms a quest) | 9 ms; the sort step 10 ms |
| zone filter | 6 ms | 1 ms |
| state filter (Can take) | 38 ms | 2 ms |
| text filter | 12 ms | 1 ms |

With the JIT off (`luajit -joff`, closer to the game's interpreter) a whole row is 0.032 ms. Before the chain memo
a whole pass took 1,139 ms: `Chains.of` re-sorts its group on every call and `Labels.of` calls it for every quest
(365 ms of the pass alone). Inside a step `NS.Chains.of` is swapped for a memo per chain group (same values; the
tests compare every row against the real call) and put back after the step. Since the M1-056 fix round the column's
numbers come from `Chains.pos`, cached by quest id (`notes/goals.md` "Lines"); the memo still serves the filter's groups. The budget of 50 assumes the game's
Lua is two to three times slower than the LuaJIT interpreter: about 5 ms a frame with no filter at all, a whole
pass in about 110 frames. **Not measured in game.**

## Assumptions and choices to confirm

- Default columns are the mockup v2's ten; the first proposal said Quest, Level, XP, State, Giver, Hub, Chain.
- "Not yet seen in Forever" follows the table's own `~` (name, level, level needed, XP); "any field" is an option.
- A scaling quest (level -1) passes a level range when the range holds the character's level.
- A reputation loss counts as "gives reputation with" unless a minimum is set.
- Labels default to "any of", not "all of".
- The zone filter matches `q.home`; quests that only start in the zone need `startsHere = true`.
- "Consider" kinds are the proposal's seven unless `NS.Consider.KINDS` says otherwise; the filter calls
  `Consider.forQuest(id, env)` and reads each row's `kind` (agent C's contract, not seen yet).
- The game's speed against LuaJIT is a guess (see Timing).

## What the Table view (U3) will need that is not here

- A list of factions for the reputation filter with no result yet: `DB` has the names (`DB.faction`) but no list of
  ids; `job:values("rep")` gives the factions of the current result.
- A hub picker across zones: hub keys are per zone (`Model.hubs(zone)`); the window offers them for the zones of
  the zone filter.
- The first step after login is the costly one (28 ms here): the window could start the job a few frames after
  opening, or warm `Chains.index` first.
- `Chains.of` could cache per group itself (one change in `Chains.lua`, not mine): then the memo here can go.
- Colour per row is `row.colour` (from `Rules.colour`); marks are in the name cell's text.
