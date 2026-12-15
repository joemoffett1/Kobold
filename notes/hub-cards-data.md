# "Your quests": the cards' model (slice S05, ticket M1-064)

`KoboldsCandle/HubCardsData.lua`, logic only. The contract is `notes/hub.md` 3.3.5 (its final text is at the foot
of this note, for the merger to paste). Test: `tests/lua/hubcards_test.lua` (made-up quests through the real
`View`, `Panel`, `Model`, `Where`, `State`). Reviewed (`docs/work/kobolds-compendium/research/own-window/review-S05.md`)
and fixed the same night. **The column was seen in game once, 2026-12-14** (the groups as they were then: ready,
to do, one "In your log, elsewhere"). The owner: "having some better organization/clarity on what is finished vs
what isn't would help". **The groups below ("Finished and not, since 2026-12-14") are not seen in game.**

## Levels and kinds (M1-102, 2026-12-15)

- Every card and else row carries `lvText` ("33", "all" for a quest that scales), `minText` ("min 28"), `minLevel`
  (the record's) and `kinds` (`HubShelfData.kindsOf`): the shelf's own words and reading (`HubCardsData.levelsAndKinds`,
  read at run time: HubShelfData loads first). None when the shelf's data is not there.

## Reputation and the hand-in's zone (M1-089, M1-095, 2026-12-15; not seen in game)

- **`HubCardsData.repText(quest | id, env) -> repText, reps, repShort`**: the ONE wording of a quest's reputation for
  every list of quests in the window (the shelf's "You can take" tab calls it too: `HubShelfData` loads before this
  file, so it calls it at run time). One faction: "250 Undercity"; several: the biggest and "+N" ("250 Undercity +2");
  a loss is never hidden (review L2): the biggest gain, then the biggest loss, then the count ("100 Booty Bay, -500
  Bloodsail Buccaneers +1"); only losses: the biggest loss. `repShort` is the amounts alone for a short line ("250 rep
  +2", "100, -500 rep +1"). Wowhead's numbers end in " W" (review L3, the quest page's mark). `reps` is every
  faction's text, biggest first, for the tooltip; nil for none. `HubCardsData.reps(q)` gives the list
  (`{ faction, amount, amountText, name, text }`), `est` and the mark.
- `reputation = true` (the drawing's word "reputation" with no experience) is now read from the factions shown
  (`HubCardsData.repOnly`, review L5): a gain in a faction the Compendium shows, never a loss alone.
- The reader is the quest page's and the Quests table's, not a new one: the record's `repReward`, named by
  `Rules.factionName`, ordered as `Query`'s `row.rep` (amount down, then faction id), less the factions the
  Compendium leaves out (`WikiQuest.visibleReps`), "~" on each when `q.src.repReward` is the original game's
  (`WikiQuest.SRC_MARK`, "classic": not seen in WoW Forever). A loss keeps its minus; thousands get a comma.
- Every card and else row carries `repText` and `reps`. The old `reputation = true` (no experience, reputation
  only) stays; the drawing says the word "reputation" only when there is no `repText`.
- **A ready else row's `handIn`** also has `zone` (the zone of its spot's map; else the row's own zone, View's group of
  the hand-in) and `where`: "Ashenvale, Zoram'gar Outpost", or the zone alone when the place is the zone or there is
  none. A card's `handIn` (this zone's) has neither.
- Test: `hubcards_test.lua`, 190 checks (17 new: one, three and no faction, the order, "~", a loss, the thousands, a
  faction left out, by id, on a card and a row, the zone and the place, none on a card of this zone).

## Finished and not, since 2026-12-14

The model's groups, in this order (only those that hold something):

| key | Title | Holds |
|---|---|---|
| `goals` | Goals | plain rows, as before |
| `ready` | Ready to hand in here | cards |
| `todo` | Still to do here | cards |
| `elseReady` | Ready to hand in, elsewhere | plain rows, `tone = "good"`; each carries `handIn` (who, place, spot) |
| `else` | Still to do, elsewhere | plain rows cut by zone (`zones`); each carries `progress` |

- **`else.zones`**: `{ key, name, zone, n, rows, mixed }`, the zone with the most quests first, then by name, then
  by key (stable). A zone with fewer than `HubCardsData.ZONE_MIN` (2) quests has no heading of its own: those rows
  are gathered last in one block `{ key = "others", name = HubCardsData.OTHER_ZONES ("Other zones"), mixed = true }`
  and each is marked `showZone = true` (the drawing writes the zone on the row). When no zone has a heading of its
  own that block's `name` is nil (no heading at all). ONE zone under the least, beside others, keeps its own heading,
  last (review note 8: "Other zones 1" was a heading over one quest). The order stays most quests first: two blocks
  swap only when a count changes, and the list is redrawn then anyway; by name is one line in the sort if the owner
  prefers it. `ZONE_MIN = 1` gives every zone its own heading. `else.rows`
  is the same rows flat, in the zones' order. The old count `ready` on the group and on a zone is gone (ready rows
  are their own group now).
- **`progress = { done, of }`**: the objectives finished, of all the lines `View.objectives` lists (the game's own
  first: it moves when the game's count does). On a card that is not ready and on a row of `else`; nil when the
  quest has no objective to count and on a ready quest. A card's own list still has no "x of y done" line (the
  owner's earlier word): the figure is for the condensed lines (a folded card, a row elsewhere).
- **The chips count every held quest** (`HubCardsData.CHIP_SCOPE = "all"`): All = held; Done = ready here + ready
  elsewhere; To do = the rest. Done + To do = All, and each chip's number is the sum of the headings it shows. Under
  Done: `ready` and `elseReady`; under To do: `todo` and `else`; goals under All only. **This changes what Done and
  To do count** (until 2026-12-14: this zone's cards only, "All 7 · Done 2 · To do 3"). `CHIP_SCOPE = "here"`
  brings the old counting back (the test keeps both). Empty words under scope all: "Nothing is ready to hand in.",
  "Nothing is left to do."
- `foldGroup` takes `elseReady` too.
- Same-named quests keep their tags in every group (View's list names, `Model.distinct`).

Test: `hubcards_test.lua`, 167 checks (173 since the review: the names asked of `HubShelfData.listNames` for the
column's own quests, a lone small zone).


## Where the rows come from

- `NS.View.rows(state.zone, env, {})`, the default view: section `log` cut by `Panel.logSplit` into "Ready to hand
  in" (cards) and "Still to do here" (cards); section `elsewhere` as plain rows, cut by zone with `Panel.groups`.
- `Panel.logCount(env)` gives `held` and `cap`. **The cap is only what the env reports** (`env.logCap`, read from the
  client at run time by `Game.logCapOf`). No number is written in this file. Without one the line is "7 in your
  log". With the log not read (`env.log` nil, or `env.logKnown == false`: the window showing another character)
  `known = false`, `count = nil` and the column says "Your quest log has not been read yet.", never "empty".
- Never `Panel.items`. `state.find`, `state.folded`, the marker filter and the filter bar are not read: the old
  list's fold of "In your log, elsewhere" (`State.new` starts it folded) cannot empty the hub's group.
- Every held quest has exactly one card or one else row (View's own rule; the test checks the sum against `held`).

## The chips: the picture's reading (until 2026-12-14; now `CHIP_SCOPE = "here"`)

As `hub_0.png` and the spec's part 12: **All = every held quest** (here and elsewhere: the header's number);
**Done = the cards ready here; To do = the cards still to do here**. Done + To do is less than All when quests are
elsewhere ("All 7 · Done 2 · To do 3"). Under Done only "Ready to hand in", under To do only "Still to do here";
"In your log, elsewhere" and the goals show under All only. (The ticket's "the counts add up" line lost to the
picture: the main session's call, review SF1.)

## Decisions taken here (the recommended answers of `M1-078-D1`)

- **"In your log, elsewhere" is open** (two groups since 2026-12-14, above), one plain row a quest, cut by zone
  (`zones`) (line 23). It folds only when
  the player folds it (`foldGroup("else")`).
- **Goals are the first group**, `key = "goals"`, plain rows from `Panel.goalRows` (line 18). Not counted in the
  chips. A held goal is ALSO its card or else row; the two are told apart by `key` (below). With no state, the goals
  are read with a state of the zone alone, so they never turn into "could not read this goal" rows. A goal marked
  "not in the game yet" keeps the label `Panel.goalRow` gives it (`notInGame`): the player chose it by name.
- **The track tick box is data only**: `tracked = true | false` (`Panel.tracked`), `nil` when the game's tracking
  is not known. The click is the drawing's, through `NS.Panel.rowClick`. The model carries no function at all.
- Not here: the card's left edge in the map's colour (line 22) is the drawing's (`Panel.trackColour`).

## Keys

Every card and row has a `key` unique in the model: `"card:<id>"`, `"row:<id>"` (else rows), `"goal:<id>"`. The
drawing keys its frames by it (a held goal of another zone is a goal row and an else row: two keys).

## Cards

- `name`: **View's list name first** (tagged by `Model.distinct` over the whole list, which also tags a held quest
  the data has for the other side's view only; `Model.taggedName` tags only within this side's family), then
  `Model.taggedName`. A quest Candle has no data for keeps the game's name (`unknown = true`). Never cut.
- `mark` "turnin" / "progress"; `colour` the name's (difficulty) colour; `markColour` the "!" / "?" colour
  (`Panel.iconColour`: the game's yellow for a held quest).
- **`xpText`**: the experience ready to draw, "2,800 xp", or "~2,800 xp" when the number is an estimate (`xpEst`,
  not seen in Forever: the hard rule's `~`), from `Panel.xpText`; nil when not known or 0. `xp` (the number) and
  `xpEst` stay. `money` the data's reward in copper, nil when none.
- `chain = { at, of }` from View's chain numbers; `failed = true` for a failed quest; `listed` the zone a quest of
  another zone belongs to when it is shown here.
- `handIn`: who takes it back (the first ender standing on the zone's map, else the first in the data), the
  creature's page as `link` (objects have no page). **Where**: on the map shown when that person stands there
  (`at.zone` = the zone shown); **else their first good spawn on their own map** (`Model.firstSpot`, the reader
  View's spots use): `at = { zone = "m<map>", x, y, map }`, `place` the data's hub there or that zone's name. No
  ender in the data: `handIn = nil`, never "Hand-in place not known". A person with no known spot at all: `who`
  and `link` only. Given on every card; the drawing shows it on ready cards only.
- `objectives`: EVERY line of `View.objectives` (the game's own lines first, so a count moves when the game's
  does; nothing cached), each `{ text, count, have, need, done, place }`. `count` is "14 / 15", "? / 5", "2 in
  bags", or nil when no count is known. `place = { text, at = { zone, x, y, map } }`: the objective's first source
  with a known spot (`Where.targets`), the spot nearest the middle (`Where.thin`), named by the data's hub there,
  else the zone; an item names whom it comes from ("Boar, Dusty Plains"). Places are worked out once per quest and
  side and kept; `HubCardsData.forget()` drops them (nothing calls it yet: the data does not change in a session).
- No "x of y done" line (the owner's word).

## Folds and the chip: where they are kept

In `HubCardsData.lua`'s own locals, for the session: the chip, each card's fold, each group's fold, "Minimize all".
They survive leaving the hub and coming back, and a zone change. **Not a /reload or a new login** (the audit's row
on folds forgotten at login, the plan's B30: S16 moves them into one saved table later).

- `fold(id [, on])` -> `true, folded`; `on = nil` toggles. `foldGroup(key [, on])` the same for a group.
- `foldAll(true)` ("Minimize all") folds every card and forgets the single folds; `foldAll(false)` opens them.
  **It is sticky**: a quest taken after "Minimize all" arrives folded, until "Open all". Groups keep their own
  folds, so the elsewhere rows stay reachable. A card opened by itself after it stays open.
- `allFolded` is true when there is a card and every card shown is folded: the button then reads "Open all".
- A folded group still carries its cards and rows: the drawing hides them.
- Fold entries of quests that left the log are kept for the session (a repeatable quest taken again comes back as
  it was folded). `reset()` forgets the chip and every fold (tests).

## The empty line

`empty` is always set; it is what the column says when `groups` is empty: "Your quest log is empty.", "Your quest
log has not been read yet.", "Nothing here is ready to hand in." (Done), "Nothing is left to do here." (To do). The
words are ours; the owner has not read them.

## "Not in the game yet"

The one rule, `Model.notInGameHidden`, is asked of each row, but a quest in the log is always shown (the rule
itself says so; the file checks `env.log` first, and the test makes the rule answer "hide" to prove it).

## Tests

`hubcards_test.lua`, 130 checks then (167 since 2026-12-14). 19 mutations of the file (the reviewer's nine and ten more: hand-in place, keys,
logKnown, goals with no state, `~`, `listed`, unknown else rows, sticky "Minimize all") each turn it red; the
script is outside the repo (scratchpad `mutate.py`).

## For notes/hub.md 3.3.5

**Since 2026-12-14 the text below is behind the file in these points** (the section above is the truth): the group
titles "Ready to hand in here" and "Still to do, elsewhere"; the new group `elseReady`; `else.zones`' shape and
order, `mixed`, `showZone`; `progress` on cards and else rows; `handIn` on a ready else row; no `ready` count on
`else`; what the chips count (`CHIP_SCOPE`); `foldGroup("elseReady")`.

Replace from the heading `## 3.3.5` to the line before `## 3.3.6`, and change the table row of `HubCardsData.lua`
from `stub` to `built (S05)`.

````
## 3.3.5 The cards' model (`HubCardsData.model(state, env) -> table`)

```
{ title = "Your quests",
  held = 7, cap = 40 | nil,                     cap only as env.logCap reports it; nil when the client does not say
  count = "7 of 40 in your log" | "7 in your log" | "7+ of 40 in your log" | nil,   nil when the log is not read
  known = true | false,                         false: the log was not read (env.log nil, or env.logKnown false:
                                                another character's env)
  partial = true | nil,                         the game says more are held than were read ("+")
  chip = "all" | "done" | "todo",
  chips = { { key = "all", label = "All", n }, { key = "done", label = "Done", n }, { key = "todo", label = "To do", n } },
  allFolded = false,                            true when there is a card and every card shown is folded: "Open all"
  empty = "...",                                what the column says when groups is empty (ours until the owner reads them)
  groups = {                                    only groups that hold something, in this order:
    { key = "goals", title = "Goals", n, folded, rows = { goal row, ... } },          chip "all" only
    { key = "ready", title = "Ready to hand in", n, tone = "good", folded, cards = { card, ... } },
    { key = "todo",  title = "Still to do here", n, folded, cards = { card, ... } },
    { key = "else",  title = "In your log, elsewhere", n, ready, folded, rows = { else row, ... },   chip "all" only
                     zones = { { key, name, zone, n, ready, rows = { else row, ... } }, ... } } } }
                                                rows is the flat list; zones the same rows cut by zone (Panel.groups)
card = { key = "card:<id>", quest, name (View's list name: same-named quests carry their tag), level,
         mark = "turnin" | "progress",                                   Skin.MARK_ATLAS's names, as a shelf row
         colour = "yellow" | "orange" | "blue" | "green" | "grey" | "red",   the name's colour, a Skin.colour key
         markColour,                                                     the "!" / "?" colour (Panel.iconColour)
         done, failed = true | nil, folded, tracked = true | false | nil,   nil: tracking not known, draw no state
         chain = nil | { at, of },
         xp (number) | nil, xpEst = true | nil,
         xpText = nil | "2,800 xp" | "~2,800 xp",                        DRAW THIS: the "~" is already in it when the
                                                                         number is an estimate (not seen in Forever)
         money (copper) | nil,
         listed = nil | "<zone name>",                                   a quest of another zone shown here
         unknown = true | nil,                                           Candle has no data: the game's name only
         handIn = nil | { who, link = nil | { kind = "creature", id }, place = nil | "<hub or zone name>",
                          at = nil | { zone, x, y, map } },              x, y: 0 to 100, as Hub.showOnMap takes them
         objectives = { { text, count = nil | "14 / 15" | "? / 5" | "2 in bags", have, need, done,
                          place = nil | { text, at = nil | { zone, x, y, map } } }, ... } }
else row = { key = "row:<id>", quest, name, zone (the zone's name), zoneKey, level, mark, colour, markColour, done,
             failed, tracked, unknown, xp, xpEst, xpText, money, chain }
goal row = { key = "goal:<id>", quest, name, level, line, zoneKey, mark (any View mark), colour,
             missing = true | nil, notInGame = nil | "<label>" }
             every key is unique in the model: a held goal is a goal row AND its card or else row
HubCardsData.setChip(key) -> ok          HubCardsData.chip() -> key
HubCardsData.fold(questId [, on]) -> ok, folded               on = nil toggles
HubCardsData.foldGroup(key [, on]) -> ok, folded              key "goals" | "ready" | "todo" | "else"
HubCardsData.foldAll(on) -> ok                                on = false opens every card; else folds every card
                                                              (sticky: a quest taken after it arrives folded)
HubCardsData.reset()   forgets the chip and the folds (tests)      HubCardsData.forget()   drops the objective places
```

Rows come from `View.rows(state.zone, env, {})`: "ready" and "todo" are section "log" cut by `Panel.logSplit`,
"else" is section "elsewhere" (`Panel.groups` for `zones`); `held` and `cap` from `Panel.logCount(env)`. Never
`Panel.items`; `state.find`, `state.folded`, the marker filter and the filter bar are not read, so the old list's
fold of "elsewhere" never empties the group. Every held quest is exactly one card or one else row. Goals are the
player's own list (`Panel.goalRows`) and are not counted in the chips.

The chips (the picture's reading, part 12): All = every held quest; Done = the ready cards of this zone; To do =
the cards still to do here. Under Done only "Ready to hand in", under To do only "Still to do here"; "elsewhere"
and the goals only under All.

A click on a card's name is `host.state:openQuest(id)`: the quest page takes the column (3.3.2). The model carries
no function; the card carries no Share or Abandon, and `HubCards.lua` never names `NS.Game`. The track tick box
(D2, line 21) reads `tracked` and calls `NS.Panel.rowClick`. The drawing keys its frames by `key`.

`handIn` names who takes the quest back and where: on the map shown when that person stands there, else their
first spawn on their own map (`at.zone` is then that map's zone). A ready card whose hand-in our data lacks
carries `handIn = nil` and no line at all (never "Hand-in place not known"). `handIn` is given on every card; the
drawing shows it on ready cards only, and lists objectives on the others only. A card has no "x of y done" line of
its own (the owner's word).

The chip and the folds live in `HubCardsData.lua`'s locals for the session: they survive leaving the hub and a
zone change, not a /reload or a new login (ASSUMPTION; S16 saves them). `notes/hub-cards-data.md` has the details.
Not seen in game.
````
