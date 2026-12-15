# "Quests to consider": a proposal (2026-11-17)

**Status: DECIDED (owner, 2026-11-17), with one change: rows are exceptions only, there is no "about 8 a
zone" default (see "Decided by the owner" below, which overrides "Weight" and question 3). Nothing is built; it
is built with the zone panel of the new UI and reads the shared database's tables.** The numbers come from
`tools/research/consider_numbers.py` run on the shipped data (5,543 quests); nothing here has been seen in game.

The owner, 2026-11-16: "there are a lot of cases where you show up for a quest and kill a bunch of things have to
backtrack turn in the quest and get another quest to go back there or you forgot a quest in another zone first. So
some sort of way for the system to know which quests should be taken into account when talking about this zone.
Maybe just a Quests to consider field (possibly needs a whole table of its own) ... you should get these 3 quests
before doing them as they are all done at the same spot. or you should get this quest before coming here as its not
a breadcrumb its a prereq." And: quests and "starts here" lists do not belong in the zone record.

## Decided by the owner (2026-11-17)

Recommended on every question except the third: "I wouldn't want a default for this I'd want this to be
exceptions. so say a quest hub has a lot of do x here stuff and then theres another quest giver in another
location that also gives quests in that area you'd want to put that quest as a quest to consider before starting
to complete the others."

So a row is not "the heaviest advice about this zone". A row exists only when a quest is an **exception**:

- **An area** is where one hub's quests are done: two or more quests of the same hub (givers within 6 map
  units) with objectives within 5 map units of each other. The hub with the most quests there owns the area.
- **The exception** is a quest done in that area that is picked up anywhere else: another giver in the zone, or
  another zone. It must be within 5 levels of the area's quests and not a follow-up of them. The row reads
  "Before the Saldeans' quests in the fields: Poor Old Blanchy, from Verna Furlbrow (60, 19), is done there too."
- The other kinds that are exceptions by nature stay: `before` (a prerequisite in another zone that is not a
  lead-in), `back` (sent to the same place again after a turn-in far away), `crumb` (a lead-in elsewhere that is
  lost). `leaves` stays a label only.
- **Every exception is shown; there is no count setting and no weight.** What decides whether a row exists is
  how sure the places are (enough spawn points, tight enough), plus the hand-written file to add or silence.

Measured with that rule (`python tools/research/consider_numbers.py --exceptions`): **127 exceptions in 28
zones for the Alliance, 141 in 25 for the Horde, a median of 4 a zone** (42 of them picked up in another zone),
against about 30 rows a zone under the first rules. Westfall gets six: Poor Old Blanchy and the first People's
Militia are done where three of the Saldean farm's quests are; Collecting Memories and Oh Brother... (picked up
in Stormwind) and Destruction in Deadmines are done where Red Silk Bandanas and the third People's Militia are;
Bewitchments and Glamours (Stormwind) at Moonbrook. The Barrens gets 24 for the Horde, too many: 11 of them hang
on one "area" of 13 Crossroads quests, which is the middle-of-all-spawn-points problem below, not real. The
build must use each objective's nearest cluster of spawn points before this ships.

## The recommendation (as first written; "Decided by the owner" above wins where they differ)

**A table of its own, `consider`, built by the data build and reviewed by hand at the top.** One row is one
piece of advice about one zone: a kind, the quests it is about, the place, and a weight. The build derives rows
from the quest relations and the spawn points; a short hand-written file adds, corrects and silences rows. The
addon shows the heaviest few per zone, minus what the character has already done, and never tells the player what
to do next: each row states a fact ("these four are done at the same camp") and the player decides.

It is a reference, in keeping with the addon: no order of play, no route, no arrow.

## The table

```
consider row = {
  id        = "m1413:spot:3",          -- zone key : kind : number, stable between builds while the quests are the same
  zone      = "m1413",                 -- the zone the advice is about (where the player would read it)
  kind      = "before" | "bring" | "spot" | "back" | "crumb" | "leaves" | "note",
  quests    = { ids },                 -- the quests it is about, in the order they are named
  other     = { ids } | nil,           -- the quests on the other end (the prerequisite, the lead-in, the follow-up)
  place     = { map, x, y, r } | nil,  -- where it happens, when it is about a spot
  from      = <zone key> | nil,        -- the other zone, when it is about one
  weight    = 0..100,                  -- how much it is worth showing (below)
  origin    = "derived" | "owner" | "game",
  text      = "..." | nil,             -- only for a hand-written note; derived rows are worded by the addon
  side      = "A" | "H" | nil,
}
```

Indexes built with it, so no zone record carries quest lists: `zone -> rows`, `quest -> rows` (a quest's own page
can then say "done at the same spot as ..."), and the two the owner asked to move out of the zone record:
`zone -> its quests` and `zone -> quests that start here but belong elsewhere`.

## The kinds

| Kind | The fact it states | Derived from | Rows today (all zones) |
|---|---|---|---|
| `before` | "X here needs Y from <zone> first" (a prerequisite, not a lead-in) | `preAll` / `preAny` / `parent` whose quest belongs to another zone | 270 |
| `bring` | "X is picked up in <zone> and done here" | giver on another map, objectives on this one | 429 |
| `spot` | "these are done at the same place: take them all before you go" | objectives within 5 map units, different chains, none needing another | 324 groups |
| `back` | "after X you are sent to the same place again for Y" | Y needs X, same place, X is turned in at least 15 map units away | 37 |
| `crumb` | "Y in <zone> leads to X here and is lost once X is taken" | `breadcrumbs`, lead-in starts on another map | 57 |
| `leaves` | "X is turned in outside this zone" | ender on another map | 620 |
| `note` | free text | the hand-written file only | 0 |

Per zone (51 zones with a map): the median zone would get 3 `before`, 8 `bring`, 7 `spot` groups, 10 `leaves`;
`back` and `crumb` are rare. That is about 30 rows a zone before any weighting, which is too many to read.

## What the first measurement showed (why it needs weights and a review)

Run as plain rules, the result is noisy, which is the owner's worry confirmed:

- **Places are known for 44% of quests only** (2,475): an objective counts when its NPC, object or drop source
  has spawn points. Talk-to and deliver quests have no objective place and are judged by giver and ender alone.
- **"Same spot" by the middle of all spawn points is too coarse.** In the Barrens it chained 37 quests into one
  group: mobs that roam the whole zone have their middle near the Crossroads. Westfall came out sensible (6
  quests around the fields, 5 around the Deadmines entrance, 3 at Moonbrook). The rule must use the nearest
  cluster of spawn points, not the middle, and stop a group at about 12 map units across.
- **Some rows are true and useless**: "Journey to Sentinel Hill needs Welcome to Azeroth (Stormwind)" (a
  character-creation quest); dungeon quests naming themselves across the dungeon and its zone.
- **Some are wrong at the source**: a few item objectives name a drop source in a zone the quest never visits.
- **Real hits, as hoped**: the Barrens' "Harpy Raiders, then Harpy Lieutenants, then Serena Bloodfeather" (the
  turn-in is 20 map units from the harpies each time); "Lost in Battle, then Her Name Is Olgra"; "The Crone of
  the Kraul needs Lonebrow's Journal (Thousand Needles)"; five Stormwind quests that are done in Westfall.

## Weight (what gets shown)

`weight` is worked out at build time from plain parts, so the owner can see why a row ranks where it does:

- the walk saved: distance between the place and where it is picked up or turned in (another zone counts as far);
- how many quests the row covers, and their XP at the zone's level;
- how sure the places are (how many spawn points, how tight);
- minus: the other quest is a class, profession, seasonal or dungeon quest; the levels are more than 8 apart; the
  row repeats what a chain line already says.

The addon shows rows above a threshold (a setting: Few / Normal / All) and never more than about 8 a zone by
default, with "N more" to open the rest.

## The hand-written part

`tools/consider_notes.py` (a third allowed hand-written list, after chain names and travel links), keyed by quest
ids, resolved at build time; the build fails on an id that no longer exists:

- `add`: a row the rules cannot find (kind `note`, or any kind with its quests named);
- `drop`: silence one derived row, or one quest in every row;
- `weight`: raise or lower one row.

Every hand-written row is origin `owner`. Later the collector can add origin `game` rows: it already records
which quests a giver offers and when, so "accepted these together, turned in together" is measurable.

## Where it shows

- **A zone's page**: a "To consider" block above the quest list: rows in words, each quest clickable, a count
  badge on the zone. Rows about quests the character has done or cannot take (side, class) are gone; a `before`
  row whose prerequisite is done is gone.
- **A quest's page**: "Done at the same spot as ...", "Picked up in <zone>", "You come back here for ...".
- **The Now page**, "Here": the rows of the zone the character stands in.
- **The query table**: `consider kind` as a filter, so "quests done here but picked up elsewhere" is one query.

## What it will not do

Tell an order of play, mark a "best" set, or draw anything between places. Rows that would only be true for one
way of playing (which of two branches to take) are not derived.

## Cost

A build script with tests on synthetic zones and on the real data (the counts above become a test that fails
when a rule change doubles a kind), about 120 KB of data at 30 rows a zone, a pure-logic file that filters rows
for a character, and three places in the UI. It fits inside the UI redesign's quest page and zone panel; it
should be built after the look test settles how a block of text reads.

## Questions for the owner

1. **A table of its own with derived rows plus a hand-written file?** Recommended: yes.
2. **Which kinds first?** Recommended: `spot`, `bring`, `before` and `back` (the four the owner named);
   `crumb` rides along because it is cheap; `leaves` only as the label already agreed ("Ends in another zone"),
   not as rows.
3. **How many by default: about 8 a zone, with Few / Normal / All?** Recommended: yes.
4. **Class, profession, dungeon and seasonal quests: left out of rows unless the character is that class or has
   that profession?** Recommended: yes; dungeon quests get one row per dungeon ("7 quests for the Deadmines are
   picked up in Westfall, Stormwind and Darkshire").
5. **Should a row ever depend on the character's level** (hide rows about quests far below or above)?
   Recommended: yes, dimmed rather than hidden, as the quest lists do.
6. **Will the owner review a zone or two** (Westfall and the Barrens are printed by the script) and say which
   rows are useful? That review sets the weights better than any rule.
