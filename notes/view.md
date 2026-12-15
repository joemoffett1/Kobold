# View.lua: the logic under the rebuilt window (2026-11-18, first of two builders)

Off-game tests only. Nothing here has been seen in game. `KoboldsCandle/View.lua` is a logic file (plain Lua 5.1,
no game call, no `goto`, no `bit`), loaded after `Query.lua` and before `Game.lua`. It judges nothing itself: state
from `Rules.state`, the difficulty colour from `Rules.colour(q, env, "open")` (its thresholds: 3+ above orange,
`hard` at 5+, within 2 yellow, grey through `Rules.isGrey`, else green), kinds from `Labels.of`, chain parts from
`Chains.of`, names from `Model.distinct` / `Model.taggedName`, giver order from `Model.hubs`. No change to
`Rules.lua` or `Model.lua` was needed.

## 1. The API as built

```lua
View.MARKS   = { "turnin", "take", "progress", "lock" }    -- and "done", "never" outside the default view
View.COLOURS = { "grey", "green", "yellow", "orange", "blue", "red" }
View.SECTIONS = { {key, title}, ... }                       -- extra: the five sections in list order
View.KIND_ORDER = { "raid", "dungeon", "elite", "group", "pvp", "class", "profession" }   -- extra
View.SKILLS = { 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 129 }            -- extra (PLAN 7)

View.mark(q, env [, state, reasons]) -> {
  state, mark, colour, diff, hard, need, why, unsure, section, rank,
  ignored = true | nil,                 -- extra: the player's "ignore" mark
}
View.kinds(q, env) -> { { key, text, tip, class, classes, skill, group }, ... }   -- group: extra, see below
View.chain(q, env) -> { index, count, name, key, text = "2/7" } | nil              -- key, text: extra
View.rows(zoneKey, env [, opts]) -> sections, info
  sections = { { key, title, rows = { row, ... } }, ... }   -- empty sections left out
  row = { id, name, tag, level, mark, kinds, chain, giver, line, xp, section }
  info = { shown, total, log, take, notyet, other, elsewhere, hiddenVariants, otherFaction }   -- otherFaction: extra
View.markers(zoneKey, env [, opts]) -> { { key, x, y, name, mark, colour, need, count, ids, givers,
                                           keys = { giver keys merged }, rank }, ... }        -- keys, rank: extra
View.reset()
```

Mark: done -> `done`; never and lost -> `never` (state keeps `lost`); ready -> `turnin`; active -> `progress`;
locked and soon -> `lock`; unknown and open -> `take` (`unsure = true` for unknown). Sections: `log` (turnin,
progress), `take`, `notyet` (lock), `other` (done, never).

Colour: a lock with a failing level reason is `red` (with `need`); else a repeatable quest (`Labels.isRepeatable`)
is `blue`; else `diff`. So a repeatable quest behind a level is red, behind an earlier quest blue. `hard` is set
whenever the quest is 5+ levels above, in any state.

`why` (locks only): a failing level always first ("Needs level 22"); else the first definite failure in
`Rules.reasons`' order: "After: X" (preAll; preAny names the first alternative not done), "After taking: X"
(startingWith), "Take first: X" (parent), "Not with: X" (exclusive in the log), "Not while: X" (disabledBy),
"Turn in first: X" (a lead-in in the log), "Needs Blacksmithing 150" (skill; ranks: first pair), "Needs <faction>
3000" / "Needs <faction> below 500" (reputation, the raw value: no standing names, PLAN records none), "Needs a
spell" / "Must not know a spell", "Needs a specialization"; else Rules' own text. X is the quest's name as its own
row in the same list reads (its `Model.distinct` tag), else `Model.taggedName`.

`rank`: turnin 50; take 40 (orange / yellow / green), 37 blue, 34 grey, minus 1 when unsure; progress 20; lock 10
(11 when `soon`); done 1; never 0.

## 2. Deviations from the brief, and why

- **Elite and group are one symbol**: when a quest is elite and has a group size, one `elite` entry carries
  `group = n` and both tooltips; `group` appears only without elite (the owner's proposal said "elite / group").
- **`lost` gives mark `never`**: the contract's mark list has no `lost`; the state still says `lost`.
- **Section order**: log, elsewhere, take, notyet, other (elsewhere right after the log, so every quest in the log
  is together). The contract lists elsewhere fourth; the UI should iterate the array.
- **`info` counts** `log` / `take` / `notyet` / `other` / `elsewhere` are the zone's quests per section whatever
  `opts.all` and `opts.find` say (so the UI can say "12 done or not for you"); `shown` is the rows returned.
  `total` = the zone's quests (`quests` + `startsHere`, deduplicated) in this side's view, **other-faction quests
  left out** (as `Model.questRows` and `names_test` do; counted in `info.otherFaction`) unless in the log.
  `total = rows outside elsewhere (with all) + hiddenVariants`.
- **Not yet order**: by `need` ascending with no-need rows (0) first, then level, then id. Locks behind an earlier
  quest come before level walls.
- **Spots at -1, -1 are not spots**: the data has 42 (Horde) / 46 (Alliance) givers whose first spawn on an
  instance map is (-1, -1) ("somewhere here"). A row's giver keeps its name but has no x, y, so no marker.
- **`why` is not cut to 30 characters**: quest names run longer; the window cuts by the font, not by a count.
- **Markers**: one per giver key, at row.giver's spot: the first starter standing on the zone's map (take,
  notyet), the first ender standing on it (log and elsewhere rows). A quest with two givers on the map is at the
  first only, so counts are conserved by a merge. Merge: single link at distance `< d`; the merged marker takes
  the key and spot of the one whose best quest ranks highest (ties: earlier in list order), `givers` lists every
  name once, `ids` are re-sorted by rank. Returned least useful first (rank, then count, then key).
- **`kinds` class with no class set**: a class category quest gets its class from the category's name matched to
  `Rules.CLASSES`; a profession category quest gets its skill by matching the category's name to
  `DB.skillName` of `View.SKILLS`. `text` is the class's or skill's name.
- **Toc comment line**: "4. Rules.lua .. Now.lua" became "4. Rules.lua .. View.lua" besides the new line.

## 3. Cache and speed

Cached per env table and `NS.envVersion()` (as Model), and per zone + `all` + `find` (rows) or merge distance
(markers). The tables returned are shared: do not change them. `View.reset()` drops everything; View wraps
`Model.clearCache` and `Model.resetHubs` once at load so either also resets View (DB.refresh / refreshHubs call
`resetHubs`). An env table changed in place needs `View.reset()`. Since the logic review (section 10) a zone's
build is also keyed on objective progress (`openHere`), the merge distance is rounded to 0.01 and a zone keeps at
most `View.MARK_SLOTS` (8) marker answers.

While a list is built, `NS.Chains.of` answers from a memo per chain group (Query.lua's trick; same values, put
back after, also on an error), and a lock's "why" takes names from the list itself. Before these two the slowest
zone took 270 to 440 ms off-game: `Chains.of` re-sorts a whole group per call (about 1 ms in the Camping category)
and `Model.taggedName` costs about 3 ms a call on a cold cache (it searches the whole data by name).

Measured (LuaJIT, off-game; all 121 zones): Horde rows built once all data is decoded 321 ms in all, slowest
zone 30 ms; after `Model.clearCache` 922 ms, slowest 84 ms. The game's Lua is assumed 2 to 3 times slower (not
measured). A pass over all zones should still be spread over frames.

## 4. Tests: `tests/lua/view_test.lua` (80 checks)

Made-up quests for every state x colour rule, every `why` kind, kinds order (all returned), chain part, the
fixture zone's sections, sort order, find, cache resets, markers and merge. Real data, every zone, a level 36
Horde Undead Paladin and a level 36 Alliance Human Warrior, nothing done, empty log, a made-up grey range of 9:

| | Horde | Alliance |
|---|---|---|
| take | 904 | 1,042 |
| not yet | 2,733 | 2,946 |
| other (all = true) | 1,203 | 1,185 |
| hidden variants | 12 | 50 |
| markers | 1,071 | 1,273 |
| merged at 2.5 | 532 | 648 |
| slowest zone, first time (decode included; rows x2 + markers x2) | 78 ms | 130 ms |

Pinned: no errors, every quest in exactly one section, no two rows of a zone alike, markers in 0..100 with a
count, merging conserves the count, take > 500, not yet > 500, other > 1,000, markers > 500 and merged between
a third and all of them, slowest zone < 1 s. `python tools/build.py --test`: `tests: 40 passed, 0 failed, 0
skipped`.

## 5. Not confirmed, and what looked wrong

- Assumed: the owner's "repeatable is blue" also covers a repeatable turn-in and a repeatable quest that is grey
  for the character (blue wins over grey); a level lock beats blue.
- Assumed: `hard` on any quest 5+ above; the UI decides where it matters.
- Assumed: the default view's "elsewhere" lists every log quest of another zone, in every zone.
- Since 2026-11-19 (the owner's Ashenvale look): a log quest of another zone is in THIS zone's `log` section when
  its turn-in stands on this map or an objective not finished yet is found on it (`hereFor`: "turnin" |
  "objective"; never by an objective once the quest is ready). The row has `away` (the name of the zone the game
  lists it under, or true), `here`, and its line ends "listed under <zone>"; `info.awayHere` counts them. They
  count in `info.log`, not in `info.total`, so `total = rows outside elsewhere without `away` (with all) +
  hiddenVariants`. Needs `Where.lua` loaded; without it only the turn-in test applies.
- `Model.hubs` also uses the (-1, -1) spawns, so instance maps get hubs at (-1, -1) (not fixed).
- `Rules.reasons` keeps no faction id on a reputation reason (View reads the name back from its text) and no
  skill id on a skill reason (View uses the text). Works; fragile if Rules' wording changes.
- `Model.taggedName` on a cold cache is about 3 ms a quest (DB.find by name over the whole data); any page that
  names many quests outside a list will feel it after every env change.
- `Chains.of` re-sorts the whole group on every call (Query.lua and now View.lua memo around it).

## 6. Lines for the owner's files (not edited here)

PLAN.md section 7:

```
- **View.lua, the logic under the rebuilt window** (2026-11-18; `notes/view.md`; one Opus agent, first of two;
  off-game tests only, NOT seen in game): `View.mark` (mark take / turnin / progress / lock, done / never outside
  the default view; colour = the game's difficulty colour, the game's red shown orange with `hard`, blue for
  repeatable, red only for a lock whose failing reason is level, with `need`; `why` in a few words),
  `View.kinds` (raid, dungeon, elite or group, PvP, class with the class index, profession with the skill line,
  all returned), `View.chain` ("2/7"), `View.rows` (sections In your log, In your log elsewhere, You can take,
  Not yet, and with `all` Done or not for you) and `View.markers` (one per giver, the most useful quest's mark
  and colour, a count, optional single-link merge). Real data, level 36, all 121 zones: Horde take 904, not yet
  2,733, other 1,203, 1,071 markers (532 merged at 2.5); Alliance 1,042 / 2,946 / 1,185, 1,273 (648); slowest
  zone 30 ms once the data is decoded. Spots at (-1, -1) in instance maps are not shown. 40 test files pass.
```

CHANGELOG.md `[Unreleased]`:

```
### Added
- `View.lua`: the logic under the rebuilt window: each quest's mark (take, turn in, in progress, locked) and
  colour (the game's difficulty colours, blue for repeatable, red only when your level is too low), kind symbols,
  chain part, the zone list's sections and one map marker per quest giver (notes/view.md).
- `tests/lua/view_test.lua` (80 checks, both factions on the real data).
```

CLAUDE.md: "The `.toc` lists 35 files" becomes "The `.toc` lists 36 files", and the parenthesis can add
"`View.lua` (the rebuilt window's logic, `notes/view.md`)".

## 7. `View.objectives` (2026-11-18, follow-up)

`View.objectives(q, env) -> { { kind, id, item, name, need, have, done, text, source }, ... }`, not cached (bags and
progress change). `kind` is `Model.OBJ_LABEL`'s key (kill, collect, useobject, explore, standing, cast, escort; "game"
for a game line the data does not match); `name` is the item's name alone for collect, else "<label> <name>" in
`Model.OBJ_LABEL`'s words ("Kill Bloodfury Harpy"). Numbers, best first: `env.objectives(id)` (the game's list;
matched to the data by position when the counts of entries agree, else used as is, its text without the "n/m"
count); for an item with no `have`, `env.itemCount(item)` capped at `need` (source "bags"; with no need known the
text is "N in bags"); else the data's `n` (source "data"). A quest not in the log with an unknown `have` counts 0;
one in the log writes "? / n". `done` = have >= need, or the game said finished. Both env calls are optional and
pcall'd; `Game.lua` provides them for the current character (`notes/window.md` 7). Note: the shipped data has no `n`
for most objectives (QuestieDB lists what, not how many), so counts come from the game in practice.
`tests/lua/view_test.lua` part 1b: 15 checks (data only, bags capped, bags without need, no count, log progress,
finished, game need with bags, position mismatch, count stripped at either end, "?" in the log, failing env calls).

## 8. The review's logic fixes (L1, 2026-11-19; off-game tests only, NOT seen in game)

Everything the window read before keeps its name, shape and meaning; what is new is new fields.

- **Sections**: `View.SECTIONS` gained `{ key = "unsure", title = "Might be for you" }` between `take` and `notyet`.
  A quest whose state is `unknown` (Rules: a requirement Candle cannot judge) is no longer under "You can take":
  `mark.mark` is still `take`, `mark.unsure = true`, `mark.section = "unsure"`, `mark.why` = the first requirement not
  judged in words ("Needs Leatherworking 150: not checked", "Needs Warsong Outriders 3000: not checked", "Who gives it:
  not recorded", "Level needed: not recorded", "Needs a specialization: not checked"). Its row's `line` ends with it.
  `info.unsure` counts them; `info.take` no longer does. `View.markers` leaves them out unless `opts.unsure = true`.
- **Log first** (R2): a quest in the log is `ready` / `active` whatever else holds (done before, a hand mark of done).
- **Failed** (R18): `mark.failed = true` when the log says "failed" (the state stays `active`).
- **Log quests the data lacks** (R4): a row with `unknown = true`, `mark.unknown = true`, the game's name and level
  from `env.logInfo[id]` ("Quest <id>" / "Level ?" without them), no kinds, no chain, no giver, `line` "Level N ·
  Candle has no data for this quest"; under this zone's "In your log" when the game files it under this zone's name
  (its log header = the zone's name in Candle or `env.mapInfo`), else "In your log, elsewhere". Counted in
  `info.unknownLog` (and in `info.total` when in this zone, so `total = rows outside elsewhere (all) + hidden`).
- **Every giver and ender** (R12): `row.givers` / `row.enders` = every NPC and object of `q.starts` / `q.ends` in the
  data's order (items last among givers), each `{ key, kind, id, name [, x, y, map] }`, x and y only when it stands on
  the zone's map. `row.giver` is unchanged in meaning (the first on the map, else the first, else an item). A marker
  entry is made at every giver (take, unsure, not yet) or ender (log, elsewhere) on the map: a quest with two givers
  is at both. Merged markers list a quest once, so a merged count can be lower than the sum of its parts.
- **Spots** (R19): every spawn is tested (`Model.spotOn(rec, map)`, `Model.firstSpot(rec)`): a giver whose first spawn
  is (-1, -1) keeps a later good one; `Model.hubs` makes no hub at (-1, -1) (19 a faction before).
- **Search** (R8): the zone is built once per env version with every section (`full|zone`); the default and the `all`
  view are kept; `opts.find` filters those rows on every call (same rows, same order as before, pinned), one slot keeps
  the last search's answer. `View.count(zone, env)` -> the default view's `info` (no second build).
- **Why words** (R20): an exclusive quest in the log "Not while in your log: X"; "After taking: A or B or C (+N more)";
  a prerequisite the data lacks "Needs a quest Candle has no data for" (Rules' reason carries `missing = true`).
- **Objectives** (R13): by position only when the game gives as many lines as the data and each line's kind agrees
  (`monster` = kill, `item` = collect, `object` = use, `event` / `log` = explore or escort, `reputation`, `spell`);
  otherwise each game line is paired with an unused data line of the same kind whose name is inside the game's text
  (`matched = "name"`); a game line with no match keeps the game's own words and numbers (kind `game`, no item id, so no
  bag count).
- **Cache drops** (R9): `View.resets` counts them. `DB.refreshHubs` (only a hub's sub-zone name changed) no longer drops
  the lists (wrapped on the first list asked for); `DB.refresh` (a quest record changed) and `Model.clearCache` do.

Real data, level 36, all 121 zones (view_test part 2): Horde take 904 -> 832 and 72 might be for you; Alliance 1,042
-> 959 and 83; markers 1,071 -> 1,063 and 1,273 -> 1,262 (unsure givers off the map, extra givers on it). No profession
or specialization quest is under "You can take" while skill is not known. 152 checks.

## 9. The log in the list (LIST, 2026-11-19, wave A; `notes/own-window-plan.md` 4.2; off-game tests only, NOT seen in game)

Files: `View.lua`, `State.lua`, `Panel.lua` (logic and the list); tests `view_test.lua` part 4, `state_test.lua`, the
new LIST block of `window_mock.lua`; scenes `candle-elsewhere`, `candle-foot`. `/reload` is enough (no new file).

**"In your log, elsewhere" by zone.** Each elsewhere row gains `group` (key), `groupName` and `zone` (a Candle zone
key, or nil):
- the group is the zone the GAME lists the quest under: `env.logInfo[id].header` (the log walk's header). It is
  matched to a zone key by name, the quest's home zone first (Candle's name and the client's name of its map), then
  every zone of `DB.zones()` (an index built once per env version). A header that names no zone keeps its own
  words, key `"h:" .. header:lower()`, and has no zone to go to.
- no header: the home zone (`q.home`, its Candle name). Neither (a quest the data lacks, read without a header):
  the last group, `View.NO_ZONE` ("?"), named `View.NO_ZONE_NAME` ("Zone not known").
- order: groups by name (case ignored), the zone not known last; in a group ready to hand in first, then level, id.
- `View.groups(rows) -> { { key, name, zone, rows, ready } }` cuts any list of elsewhere rows where the group
  changes (the panel calls it on the rows left after a marker filter); the elsewhere section from `View.rows` also
  carries `groups`. The `hereFor` rule is unchanged: a quest with something to do on the map shown is in "In your
  log" with `away` and gets no group.

**State.** `State.groupFold(key) = "elsewhere:" .. key`, `s:toggleGroup(key)` (scope `list`: View's rows are
cached, so a fold is a cheap rebuild of the panel's items), `s:groupFolded(key)`. Groups start unfolded; the section
still starts folded (`folded.elsewhere = true`).

**Panel.**
- Items gain `kind = "group"` (`key, name, zone, n, ready, folded`, 24 high). The section folded is still ONE line;
  unfolded, each group has a header: a fold sign, the zone's name, the count ("2 · 1 ready"), a rule. Two click
  targets: the header folds the group; the name is a `Skin.link` of its own on top (child of the header) and calls
  `state:setZone(zone, "pick")`. A group with no zone has a plain name (the link takes no mouse). The name and count
  are anchored to each other, never placed by width. `panel.view.groups` = the drawn group headers.
- A search or a marker filter ignores the folds of the section and of the groups (as the section did before).
- The log count: `Panel.logCount(env)` -> "19 / 40 in your log" (`env.log` entries, `env.logCap`), "19 in your
  log" without a cap (or a cap <= 0), "19+" when `env.logPartial`, nil when the log is not known. Drawn on the
  chip's line, right-aligned, its left edge anchored 20 past the chip's label (a wider font cuts it rather than
  running over the chip). `view.head.log`; `view.head.count` ("N for you now · M in the zone") is unchanged.
- Tracked: `Panel.tracked(r, env)` = true / false for a held quest (`env.log[id] ~= nil`), nil when `env.tracked`
  is nil; a 3 px gold strip down the card's left edge, `drawn.tracked`; the tooltip says "Tracked: its places show
  on the map" and "Shift-click to track / to stop tracking" when `NS.Game.track` exists. The strip is set on every
  placement (a wheel notch follows `env.tracked` without building the list).
- Shift-click (`Panel.rowClick`): with `IsShiftKeyDown()` (guarded) true, on a held quest, and
  `type(NS.Game.track) == "function"`: `NS.Game.track(id, not tracked)` through pcall, then scopes `listPlace` and
  `marks`; the quest is not opened. Any other click (no shift, no `IsShiftKeyDown`, no `NS.Game.track`, a quest
  not held) opens the quest as before.
- The foot (contract 4.1): when `NS.QuestSheet.actions` is a function, `Panel.create` calls it once with
  (`boxHost`, `host = { changed, state, panel }`); `host.changed()` emits `box`, `list`, `marks`. `bar.frame` is
  anchored BOTTOMLEFT / BOTTOMRIGHT of the box at 9 px (as the sheet's sides), hidden until painted. Every box paint
  (a quest opened, the box rebuilt, a new size) calls `bar:paint(questId, env, width)` with the sheet's width
  (`panel.w - 19`) BEFORE the sheet is laid out; a height > 0 shows the frame at that height and moves the sheet's
  bottom up by height + 6; 0 (or an error) hides it and the sheet reaches the bottom as before. A wheel notch on the
  box does not repaint the foot. A bar that fails to build is left out (`panel.footErr`). `panel.view.foot = { h, id }`.

Assumed, not seen on Forever: that a log header names the zone as Candle or the client's map does (otherwise the
group keeps the header's words and has no zone link); that `IsShiftKeyDown` exists; that a click on a child Button
of a Button reaches the child only.

## 10. The logic review's fixes (LG / LK, 2026-11-19; off-game tests only, NOT seen in game)

Files: `View.lua`, `Model.lua`, `Rules.lua`, `Where.lua`, `Box.lua`, `Skin.lua`; tests in `view_test` (part 5 and
part 2), `rules_test`, `model_test`, `box_test`, `where_test`. `/reload` is enough (no new file).

- **A held quest always has a row** (LG1). `build` passes the quests in the log or done to `Model.distinct` as
  `opts.keep`: never hidden as a race or class variant (the data's race set can be wrong, or Forever opened the quest).
  Both variants are then tagged among themselves. A held quest the data has for the other faction's view only is
  listed with that view's record; a held id with no record either side is an "unknown" row (also when a zone lists
  it). So the held rows across "In your log" and "In your log, elsewhere" are exactly `env.log`'s entries, which is
  what the panel's "19 / 40 in your log" counts. Pinned on the real data: five characters, 25 log quests each (33
  race / class variants among them), 144 zones: every log quest once, in a log section.
- **hereFor follows progress** (LG2). Objective progress and bag counts do not move the env version. A zone's list is
  now held in one slot per zone and env version: `candidatesOf` (once: the log quests of other zones, not ready, whose
  turn-in is not on this map, with an objective whose NPC or object source has a place on this map, a (-1, -1) place
  included) and `openHere` (on EVERY `View.rows` / `View.count` / `View.markers` call: `View.objectives` for those few
  candidates). Its answer is the build's key: a change builds the zone again (`View.builds` counts builds) and drops the
  views and markers of the old build. Cost on a cached call: 0.007 ms a zone with 25 log quests of which 64
  (zone, quest) pairs are candidates (was 0.001 ms); building every zone got faster (703 -> 527 ms, 25 log quests),
  because the per-quest `Where.spots` walk is gone (`hereFor` reads `Where.targets`' places).
- **Objective lines are paired by name first** (LG3, `pairLines`, exported as `View.pairLines`): the data's names
  longest first, each to the first game line not taken whose kind agrees (or is not known) and whose text holds the
  name as whole words (a plural "s" / "es" counts, "Boar" is not in "Boarhound"); then the lines left, by place among
  themselves, when the counts agree and both kinds are known and agree. `matched = "name"` on a pair made by name.
  Pinned on the real data: 167 name-in-name pairs in 166 quests, lines given in reverse order: 0 mispaired (308 with
  the old pairing). Assumed: the game writes the objective's name in its line (when it does not, place decides).
- **Markers** (LG4): the merge distance is rounded to 0.01 map units; a zone keeps at most `View.MARK_SLOTS` (8)
  answers, then drops them all. 2,000 distinct distances: 11.5 MB kept before, under 0.5 MB now.
- **(-1, -1)** (LG5, `Where.lua`): never a spot. `Where.spots` leaves it out; a place's `spots` counts good spots only,
  so a map whose spawns are all placeholders is a place with `spots = 0` (the map is known, the place on it is not;
  34,436 such places over every quest's targets, both factions, counting repeats). `Model`'s "Where to find" rows say "<zone>: place not known" for it and carry no pin. Quest 387
  no longer claims "The Stockade: 1 known spot".
- **"(+N more)"** (LG6, `Box.objectiveWhere`): every other place to get it, one per source and zone (a source with no
  place counts once), counted from the target's own lists. Blood of Heroes "(+1 more)" -> "(+2 more)"; Wool Cloth in
  the `candle-quest` picture "(+29 more)" -> "(+44 more)".
- **Groups** (LK9, LK10): a log quest of another zone that the game files under the zone SHOWN goes to this zone's
  "In your log" (`row.here = "header"`, `row.away` = its home zone's name, `info.logHeader`), as an unknown quest under
  this zone's header already did; no elsewhere group is ever this zone. A group that is a zone is always named by the
  zone's Candle name (the header's own words only for an `h:` group), so one key has one name and one run.
- **The header comment** says what is true now: `DB.refreshHubs` keeps the lists; `Game.lua` moves `env.map` in place
  by design and nothing here reads it.
- **Fonts** (LG11, `Skin.lua`): outside the Latin-letter locales (`Skin.LATIN_LOCALES`: enUS, enGB, deDE, frFR, esES,
  esMX, itIT, ptBR, ptPT) every face starts from the client's own font file (`STANDARD_TEXT_FONT`, else a game font
  object's file read back) at the role's size; our file only when the client gives none. `GetLocale` is read once,
  guarded; no answer = Latin. `Skin.parts.locale` and the probe line `font;locale;...` say what was read. **Only the
  game can show** whether Forever's ruRU / koKR / zhCN / zhTW clients answer `GetLocale` so, which file their
  `STANDARD_TEXT_FONT` names, and whether that file has the letters; the owner's client is English (unchanged).
- Not done here (other files): Game.lua should warm the name index (`Model.warmNames`) after login (notes/rules.md);
  `Model.resetHubs` still drops every tag on each collector reading (only the read quest's name family can change; it
  would need `DB.refresh` to pass the id).

## 11. The list read like a quest log (LIST2, 2026-11-19; `notes/own-window-plan.md` 4.2b; off-game tests only, NOT seen in game)

The owner looked at the window on Thousand Needles (eight quests held, four ready): every second line read "Level 29 ·
turn in to Elu", finished or not, and "You can take" was one flat list. His notes: "Quests to turn in are grouped by
turn in location (person/item)", "Update in progress to show objective", "Quests to pick up are sorts by area then
quest giver". Files: `View.lua`, `Panel.lua`, `State.lua`; tests `view_test.lua` part 6, `state_test.lua`, the LIST2
block of `window_mock.lua`; scene `candle-log`. `/reload` is enough (no new file).

**Rows gain fields** (View; `row.line` is unchanged, for every other reader): `row.lv` (the level part alone),
`row.place` (a held quest: where it is handed in, the first ender standing on the map shown, else the first in the
data; `{ key, kind, id, name [, x, y, map] }`), `row.listed` (the zone a log quest of another zone is listed under,
when it is in this zone's "In your log" because of its turn-in or an objective here), `row.area` (a quest to take or
"might be for you": `Model.hubs`' key of its giver's hub, nil outside every hub). `View.objectives` lines the game gave
carry `game = true`.

**"In your log"**: ready to hand in first, by place (places on the map shown first, then the rest, each by name; no
place last), each place's quests by level, then id; then in progress by level, id. `View.logGroups(rows)` cuts any of
its rows into `{ kind = "place", key, name, x, y, rows }` runs (key `View.NO_PLACE` / name "Hand-in place not known"
when the data names nobody) and `{ kind = "rows", rows }` for the rest. A quest with two takers goes under the first
on the map; one quest at a place still gets its header.

**Since P2-043 (2026-11-22, the owner looking at the list in Badlands; off-game tests only, NOT seen in game)** the
list (`Panel.items`) draws View's "log" section as two. **"In your log"**: the quests not finished, one stack, no
sub-heading, lowest level first, then by name (`Panel.logSplit`). **"Completed"** right under it (key
`Panel.DONE_KEY` = "ready", its own fold key): the quests ready to hand in, cut by `View.logGroups` under the person
or object they are handed in to (`row.place`), as the ready rows were before. View's sections, counts and
`View.logGroups` are unchanged. A row's "!" or "?" is the game's yellow whatever the difficulty and the name keeps the
difficulty colour (`Panel.iconColour`); kept as they are: a repeatable quest's blue, a low level quest's grey "!",
the padlock and the other marks. Only the list's rows: the map's marks, the All quests table, the Search view and the
quest page still colour their marks as before. **Since P2-043-D1 (the owner, 2026-11-24: "Yellow once you have
it: a grey quest in your log gets a yellow !, and a yellow ? when ready to hand in; grey icons are left only on low
level quests you have not taken")** a low level quest the character HAS has a yellow icon too; grey stays on a low
level quest that is not taken. The one rule for it is `Skin.heldColour(mark, colourKey)` (grey + "progress" or
"turnin" -> yellow, everything else unchanged), asked by `Panel.iconColour` and by the three other places that draw
a held quest's "!" beside its name: the All quests table (`TableView.lua`), the quest page (`QuestSheet.lua`, three
places) and "Needs and opens" (`GraphBox.lua`). Those three still give a green or orange quest's icon the name's
colour, as before: only the grey case moved. A ready quest's "?" was already yellow everywhere (`MarkProto:Set`).
Not changed, and why: the map, the game's map and the minimap draw a grey "!" only for a quest that is not taken
(a held quest's giver is not a "!" there), and their grey "?" means "in your log, not finished" at the person who
takes it (the owner's own ruling of 2026-11-19); the Search view passes "progress" straight to the mark, so a held
unfinished quest shows that same grey "?" there, whatever its level: left as it is. Picture scene
`list-low-level-held`. Every heading that folds starts with "- " (open) or "+ " (folded);
before, only Goals and "In your log, elsewhere" did. Test: `tests/lua/loglist_mock.lua`.

**What is left to do**: `View.todo(q, env) -> text, open`: the first objective not done, with the game's count
("4 / 8 Kill Screeching Harpy", "3 / 6 Salty Scorpid Venom"), "+N more" when N more are open. Without game lines, the
data's first objective without a count ("Kill Boar"; an item with its verb, "Collect Alien Egg", because the item
alone read like a second title in the picture). nil when nothing is left or no objective is known: the row then
keeps its own line ("turn in to ..."). Never cached.

**"You can take" by area**: `View.areas(rows, zoneKey, env [, at])` -> `{ kind = "area", key, name, rows, dist }`: the
section's order is unchanged (hub, giver, level, chain step, grey last); it is cut by `row.area`. Hubs of one name are
one area (Undercity has two "The Apothecarium"). Givers outside every hub: "Elsewhere in <zone>" (`View.OUT_AREA`),
after the hubs. The grey quests keep their place at the section's end, under one header "Low level"
(`View.LOW_AREA`). With `at = { x, y }` (map units) the areas nearest the character come first (distance to the
area's nearest giver), else the data's order (`Model.hubs`: most quests first). Area names are read from `Model.hubs`
once per env version and per `View.hubGen`, which moves when `DB.refreshHubs` renames a hub (the lists are kept, as
before; only the names are read again).

**State**: `state.hover` (false | a quest id), `s:setHover(id | false)`: signals ONLY the scope `hover`, and nothing
when the value does not change; not in `State.ALL`; no other command touches it.

**Panel**:
- `Panel.items` gives the new headers as `kind = "group"` with `sub = "place" | "area"`, `folded = false` (so
  `/candle look print` lists them as "   - Elu (1)"); rows under a place header carry `under = "place"`. A row item
  carries `base`, its second line from `Panel.rowLine(r, env, under)`: in progress, "Level N · <todo> [· listed under
  Z]"; under a place header, "Level N [· listed under Z]"; else `row.line`. `Panel.lineOf(r [, base])` adds Failed /
  why as before and reads the last build's line for a row (a weak table), so the text print says what the card says.
- The todo is read once per list build (scope `list`: a quest event, a zone, a search, a fold); a wheel notch, the
  tracked strip and hover read nothing (pinned: 0 objective reads on a notch, one per row in progress per build).
  The window already rebuilds the list on QUEST_LOG_UPDATE and BAG_UPDATE_DELAYED (`Win.later`), so the line follows
  progress without the env version moving.
- Area order: `Panel.playerAt(zoneKey, env)` (`C_Map.GetPlayerMapPosition(zone map, "player")`, guarded; 0 to 1 only,
  as `Win.playerOn`) once per list build: the order follows the character when the list is built again, never while
  walking.
- **Choice**: a marker filter drops the area headers (the filter line already names the place, and its quests are
  one giver's); a search keeps them. Place headers are always drawn (they carry the name).
- The new headers do not fold, take no mouse (the wheel reaches the list), have no fold sign, their name in the
  cards' text colour, the count anchored to the name. Drawn ones are `view.subs` (`view.groups` stays the zone groups).
- Tracked strip: `Panel.trackColour(r, env, zoneKey)` -> `NS.Marks.colourOf(id, env, zoneKey)` when it exists and
  gives `{ r, g, b }` (or `{ r =, g =, b = }`), else gold; read on every placement (as the strip is), through pcall.
  `drawn.trackColour`, `drawn.trackFrom` ("marks" / "gold").
- Hover: a row's OnEnter calls `state:setHover(id)`, OnLeave `setHover(false)` when it is still that quest. A card is lit
  (`C.cardHover`) when the mouse is on it or `state.hover` is its quest. A paint whose scopes are only `hover` lights the
  drawn cards and returns: no build, no placing, no box (`counts.hover`; `view.lit`, `view.hover`).
- The row's tooltip gains "Turn in to <place>" for a ready quest (the card no longer says it).

**Tests**: `view_test` part 6 (26 checks), `state_test` +8, `window_mock` LIST2 block (36 checks, real Durotar
quests with stand-in objective lines; a Marks.colourOf stand-in). Each was run against mutations (the original
three files; place headers off; todo off; areas off; the strip always gold; setHover with list scopes; hover never
lighting): every mutation fails at least one LIST2 check. Two existing checks changed: the LIST block's `itemsOf`
skips `sub` headers, and WN11 scrolls on by 10 until a row (not an area header) is cut at the top.

**Pictures**: `candle-log` (new, clean): set in Undercity, not Thousand Needles, because `tests/py/test_picture.py`
wants every `candle-*` scene to show Undercity; screen 1417 x 1100 and the window 880 high (its own `candleWin`) so the
log and two areas show without scrolling. Changed (the list only, area headers and progress lines): candle-list,
candle-glyph, candle-noart, candle-player, candle-picker, candle-places, candle-places-menu, candle-elsewhere,
candle-whole, candle-two-panels. Unchanged: the quest box scenes, candle-marker (a filter), world-*.

**Assumed, not seen on Forever**: that a quest's objective lines come back in the log's order (the first open one is
"the" next); that "Collect" reads right for an item objective; that `C_Map.GetPlayerMapPosition` answers nil (or out
of 0..1) for a zone the character is not in; that two hubs named alike are one place.

## 12. The zone list as a quest log reads (LIST3, wave C, 2026-11-21; off-game tests only, NOT seen in game)

The owner: "the list view is very important ... something people can use to reference easily"; review U6 to U10.
Files: `Panel.lua`, `View.lua`; tests `view_test.lua` (LIST3 part 7, part 6 adjusted, the hidden-quest checks in part
1), `window_mock.lua` block "LIST3" (between LIST2 and MAPS); scenes `list-normal`, `list-compact`, `list-roomy`,
`list-goals`, `list-filter` (after `candle-log`). `/reload` is enough (no new file).

**Row sizes** (`settings.rowSize`, read through `NS.rdEnum`, default `"normal"`; `Panel.rowSize()` answers exactly
`"compact" | "normal" | "roomy"`, `Panel.setRowSize(size)` saves it and has every panel build its list again, an
unknown size is refused). `Panel.ROW`: compact 20 high + 1, mark 14, the name in the `line` face; normal 26 + 2, mark
16, the name in `body` (FRIZQT 13); roomy 46 + 4: the two-line card of before, unchanged but for the chain badge.
- **One line** (compact, normal): the mark; the name in its level colour; the second half in dim, anchored to the
  name's right edge and ending at the right side (`Panel.halfOf`: the row's line without its level part: in progress
  what is left to do, to take the giver (and a lock's reason), ready under its hand-in place's header nothing); from
  the right edge: the track box (held quests), the XP at your level (`Panel.xpText`: "2,800 xp", "~" for an estimate:
  `row.xpEst`, a falloff not measured or original-game XP), the level (`Panel.levelText`; "" for a quest that scales),
  the chain badge, two kind symbols. XP and level are boxes of stated width (`XP_W` 54, `LV_W` 22) for the named face
  ARIALN 12, right aligned.
- **Nothing placed by an estimated width**: the name takes its measured width (`GetUnboundedStringWidth`, else
  `GetStringWidth`; `Panel.measure`), at most what the second half (measured) leaves and at least `NAME_SHARE` (0.62)
  of the room; the room is the row width less the right side's stated sizes and measured chain text. A text past its
  room is shortened with "..." by its own measure (`Panel.fitText`, whole UTF-8 letters), as the game would cut it,
  so the picture report sees no overflow. Without a measure (the tests' plain stand-in) nothing is cut by us.
- Under an area header "near <giver>" the rows do not repeat that giver (U6: "eight cards in a row say ... Oran
  Snakewrithe").
- `drawn` (view.rows) gains `size`, `half`, `lv`, `xp`, `chainWords`, `goal`, `fit`, `nameCut`, `halfCut`; `drawn.line`
  is still the full line (the text print and LIST2's checks read it).

**"You can take" order** (U7; `View.band(row)`, `View.closeness(row, env)`):
1. band: for you (not grey and not `hard`) 0, well above you (`hard`: 5+ levels above) 1, low level (grey) 2;
2. closeness: |quest level - character level| (a quest that scales counts 0; no character level: the level itself;
   level not known last);
3. level; 4. the giver's hub and place (Model.hubs), the giver; 5. chain step; 6. id.
`View.areas` then cuts band 0 by area (hub; hubs of one name are one; "Elsewhere in <zone>" last of them); rows
inside keep the order above. The areas' order has two cases (review L13):
- **the character stands on the map shown**: areas nearest the character first (distance to the area's nearest giver)
  and by that alone, so the list's first row is the NEAREST area's closest quest to the character's level, which need
  not be the closest quest overall (a quest one level off in the next area comes after the nearest area's 3-off one);
  pinned in `view_test.lua` part 3 (standing by the Far Hermit);
- **off the map** (or no position): the area holding the quest closest to the character's level first, so the first
  row IS the closest quest overall; then the data's order. Then **"Well above your level"** (`View.HIGH_AREA`,
lowest level first), then **"Low level"** (`View.LOW_AREA`), which the panel draws **folded** (fold key
`Panel.LOW_FOLD` = "take:lowOpen": open only while it is true; a search shows it open; its header has a fold sign and
takes the click). "Might be for you" sorts the same way. The map's markers keep the old order by place
(`full.placed`, `sortByPlace`): which giver a merged marker is named after did not change.
Pinned on the real data (view_test part 7): a level 36 Horde character in Undercity, nothing done: the first quest
to take is To Steal From Thieves (36); every quest for you comes before the first 5+ above; the 60s are last of
"Well above your level". Before, the section opened with Owen Thadd's ten level 60 books (data order) or the Argent
Outfitter's 43 and 60s (standing in the Magic Quarter).

**Goals** (`Panel.goalRows`, `Panel.goalLine`): when `NS.Goals.list()` has ids, a section "Goals" (key `goals`, folds,
"- GOALS 2") first in the list, while no search or marker filter narrows it; a row per goal (View-shaped, `goal` =
`NS.Goals.summary(id, env)`), its second half: "Done", the reason it cannot be reached, "Step 2 of 3: <next>" (with
"(or N more)"), what is left of it in the log, "Ready to turn in", a lock's reason, "You can take it now", "locks out
X"; a goal of another zone starts "in <zone>" and a click opens the quest there (`elsewhere`, `zone`). The panel listens
to `NS.Goals.onChange` too.

**Chain badge** (U10): a chain sign of ours (two links of 1 px rules, `p.chainSign`, no art file) left of "1/2" on
the plate; the row's tooltip says "Chain <name>: step 1 of 2" (`Panel.chainWords`), and gives the XP at your level.

**Filter slot**: when `NS.Filters.create` exists, the head holds its bar (keys `labels`, `state`, `level`, `chain`)
under the chip's line, laid out by `bar.Layout(w)` in every head paint and placed by the height it returns; its
`onChange(spec)` sets the state's spec (`Panel.setSpec`; kept per state, not saved) and the list keeps the rows Query
keeps: `Panel.judge` runs `Query.start(spec, env, { keep = true, ids })`, whose queue is the list's ids (Query's
`opts.ids`, since the finishing pass), cached per env, env version, zone, all, spec and the ids
themselves (review L2: the count of ids was in the key, so two searches with as many hits shared an answer). Held
quests the data lacks stay. Nothing kept: "Nothing here matches the filter: <Query.describe>". Without `NS.Filters` the head
is as before; a bar that raises is left out (`panel.filterErr`).
Review fixes (2026-11-21, `notes/review-wave-c.md`):
- **L1: a quest in the log is never hidden by the filter.** The sections "In your log" and "In your log, elsewhere"
  (`Panel.UNFILTERED`) are not judged at all; the head says "Your log is always shown." under the bar while a filter
  is set and the log has rows. (A hidden mark never took a log quest out of the log sections: `View.mark` keeps
  section "log" for an ignored quest.) The judge keeps what it could not judge: a quest whose judging raised (Query's
  `job.errors`) and a quest the side's data lacks. Pinned: a level 36 character holding 1109 (level 33), filter
  Level 36 to 36: "In your log" keeps 1109. The map's marker filter (a giver clicked) still narrows every section.
- **L2:** a failed judge is not cached; the list then shows every quest and the head says "The filter could not be
  applied: every quest is shown (<why>)." (`view.head.specNote`).
- **L9:** a goal whose quest this side's data lacks is a row that says "Not in Candle's data for your side"
  (`Panel.goalMissing`, the other side's name when it has one); a goal that raises is its own row ("Candle could not
  read this goal"), never the end of the section; an empty goal line leaves no trailing " · ".
- **L12 (finishing pass):** `Query.start` takes `opts.ids` as its queue and `Panel.judge` passes the list's ids; the
  line that replaced `job.queue` / `job.pos` is gone. window_mock LIST3 checks the queue is the ids given.
- **L14:** the row's text measures (`Panel.measure`) and cuts (`Panel.fitText`) are cached per font (file, size,
  flags), the font string's width, the text and the room (`Panel.measures`; emptied by `Panel.setRowSize` and past
  `Panel.MEASURE_MAX` entries; a new font is a new key): a wheel notch measures only the rows it brings into view.

**Also**: `View.mark`: a quest with the `ignore` mark ("Hide this quest", SHEET) goes to section `other` unless it is in
the log. The search matches through LANG's `NS.Names` when it is there (`folded` once per quest, kept on the row;
`fold` once per text; `matchFolded`). `Panel.lineOf` no longer repeats an unsure quest's reason View's line already
ends with.

**Assumed, not seen**: that `GetUnboundedStringWidth` / `GetStringWidth` answer on Forever for our font strings (without
them the game cuts the name where its anchors end: the second half may then overlap nothing, but a long name is not
capped); that `SetWidth(0)` frees a font string's width; that "near <name>" hubs name their giver; the row heights and
column widths (the first look in game decides them).
