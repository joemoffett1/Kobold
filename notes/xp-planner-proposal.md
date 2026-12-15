# "I want X XP": a proposal (PLAN.md M10), 2026-11-15

**Parked by the owner on 2026-11-17**: "Lets not work on the I want X xp feature for now. Lets get a good mock up
for the DB/Quest addon first then we can work on that feature later so ill not answer m10 for now." Do not ask
again until the owner brings it up.

For the owner to read and decide on. **Nothing is built.** Every number below comes from the two scripts in
`tools/research/` run on the shipped data (how to re-run them is at the end). Nothing here has been seen in game.

## The recommendation (yes or no)

**Build option B: a pool of quests ranked by XP, grouped by zone, as a third view on the Now page ("XP goal").**
The player types an amount (or presses "To next level" once the game is shown to give the XP bar's numbers),
and Candle lists every quest they can take now that gives full XP, zone by zone, highest XP first, with the
zone's total against what they asked for. Group, dungeon, elite and "hard" quests sit in folded sections. **No
minutes are shown until the player's own readings exist, and no guessed minutes ever.** No order of play, no
"do these 12", no arrow.

Alongside it, one small change to the collector now, so real times can follow later: record, at each turn-in,
the time **shared** with the other quests in the log (one extra field, below).

Why B and not the others:

- The pool is big and concentrated, so ranking by XP inside zones is already useful: at every level from 10 to
  50 there are 38 to 121 quests in it, and **half of its XP sits in 2 to 5 zones**.
- Times do not exist. The collector's timing has **0 readings** (no saved file has been sent; nothing seen in
  game). And a guessed time would decide the order rather than the data: with placeholder minutes by
  objective type, **only 1 to 11 of the top 20 quests by XP stay in the top 20 by XP a minute**.
- Most quests are done once per character, so a player will almost never have 5 timings of the same quest.

## The three numbers that matter most

| | |
|---|---|
| Quests in the recommended pool, levels 10 to 50, both factions, both cases below | **38 to 121** a level |
| Zones that hold half the pool's XP | **2 to 5** |
| Quest timings recorded so far | **0** |

---

## 1. The pool

### Which quests count

A quest is in the pool when **all** of these hold:

1. Candle's own rules say the character can take it now (`Rules.state` = open: every requirement passes).
2. It gives XP at the character's level and Candle knows how much (`Xp.at`).
3. It is not grey. The grey cut is the game's: `C_QuestLog.IsQuestTrivial` / `GetTrivialRange()` (PLAN 4.3).
   Off-game neither answers, so the scripts use the full-XP bracket instead: quest level no more than 5 below
   the character (Xp.lua's rule, PLAN 4.2). In game the real grey cut decides; quests between the full bracket
   and grey would join the pool with reduced XP marked `~` (counted apart below as "reduced").
4. It is not "hard" (5 or more levels above: orange, PLAN 4.3). Those can be taken, so they get their own
   folded section.
5. For the default list: no Dungeon, Raid, Elite, Group or PvP label, and not started only by an item the
   player has to find first. Those go to folded sections.

Repeatable quests count once.

### What "reachable" can mean while travel (M9) is not built

Three readings, all possible today:

| Reading | How Candle knows it | Measured below |
|---|---|---|
| Anywhere in the world | the zone lists (what "At your level" already does) | yes: the main figures |
| Same continent as the character | the zone's map and its parent, from `C_Map.GetMapInfo` (PLAN 2.3, `env.mapInfo`) in game; from the client's own `UiMap` table in the script | yes |
| The zone you stand in | `Model.hereZone` (the "Here" view) | it is one zone of the per-zone table |

Recommended: list every zone, the one you stand in first, then your continent, then the rest. Nothing is hidden
for being far away; the player decides.

### How the measurement was made

Two characters: an Orc Warrior (Horde) and a Human Warrior (Alliance), at levels 10, 20, 30, 40, 50 and 60.
Two cases for each:

- **Nothing done**: a fresh character at that level. Many chains are still locked at their first step.
- **Everything below done**: every quest of a lower level marked done. This removes the quests 1 to 5 levels
  below (they are done), so the pool is smaller, but it opens chains.

A real character sits somewhere between the two. Off-game, skills, reputation and spells are not known, so
profession and reputation quests come out "requirements not known" and are not in the pool (15 to 173 quests,
depending on the case). In game Candle knows them. A Warrior's class quests are in; another class would see a
few different ones.

### The pool (default list: solo, full XP, not hard)

Quests / XP in total / XP of the middle quest / zones with any / **zones holding half the XP**.

**Horde (Orc Warrior)**

| Level | Nothing done | Everything below done |
|---|---|---|
| 10 | 99 quests · 58,305 XP · 630 · 11 zones · **3** | 61 · 40,500 · 740 · 10 · **3** |
| 20 | 76 · 79,255 · 1,150 · 11 · **2** | 59 · 66,230 · 1,400 · 10 · **2** |
| 30 | 57 · 108,000 · 2,100 · 12 · **3** | 38 · 74,440 · 2,450 · 11 · **3** |
| 40 | 114 · 267,325 · 2,750 · 16 · **3** | 75 · 226,400 · 3,150 · 16 · **3** |
| 50 | 113 · 396,350 · 4,400 · 19 · **5** | 70 · 258,210 · 4,700 · 19 · **5** |

**Alliance (Human Warrior)**

| Level | Nothing done | Everything below done |
|---|---|---|
| 10 | 112 · 63,690 · 630 · 15 · **4** | 75 · 49,770 · 680 · 13 · **4** |
| 20 | 113 · 106,475 · 1,050 · 14 · **4** | 74 · 74,900 · 1,250 · 13 · **3** |
| 30 | 70 · 129,745 · 2,000 · 16 · **4** | 58 · 115,370 · 2,225 · 16 · **5** |
| 40 | 121 · 261,850 · 2,750 · 19 · **3** | 70 · 199,745 · 3,150 · 16 · **3** |
| 50 | 108 · 368,170 · 4,200 · 22 · **5** | 64 · 229,240 · 4,700 · 20 · **4** |

**Level 60: there is nothing to plan.** No XP is gained at the cap (Xp.lua, PLAN 4.2), so the view would say so.

The level 30s are the thinnest: 38 to 70 quests.

### What is open but outside the default list (nothing done)

Count / XP at the character's level. "Reduced" = more than 5 levels below (reduced XP by the original game's
falloff, unconfirmed for Forever, U8; how many of them are grey is the game's answer).

| | Level | All open | XP not known | Hard (5+ above) | Reduced | Group, dungeon, elite | Starts from an item |
|---|---|---|---|---|---|---|---|
| Horde | 10 | 383 | 191 | 67 · 44,210 | 17 · 1,785 | 1 · 880 | 8 · 6,475 |
| | 20 | 484 | 194 | 59 · 72,250 | 126 · 15,660 | 22 · 37,015 | 7 · 7,595 |
| | 30 | 609 | 199 | 92 · 157,100 | 233 · 48,755 | 22 · 61,430 | 6 · 10,050 |
| | 40 | 752 | 205 | 79 · 198,015 | 318 · 69,425 | 30 · 104,635 | 6 · 13,350 |
| | 50 | 954 | 218 | 109 · 268,480 | 468 · 147,965 | 38 · 177,505 | 8 · 31,600 |
| Alliance | 10 | 410 | 192 | 74 · 50,145 | 21 · 1,685 | 3 · 2,700 | 8 · 4,460 |
| | 20 | 546 | 193 | 65 · 83,955 | 148 · 21,030 | 20 · 36,920 | 7 · 8,880 |
| | 30 | 692 | 197 | 95 · 163,310 | 290 · 50,455 | 37 · 87,105 | 3 · 6,400 |
| | 40 | 856 | 203 | 91 · 241,860 | 400 · 79,755 | 32 · 111,350 | 9 · 19,490 |
| | 50 | 1,039 | 216 | 111 · 278,930 | 562 · 142,525 | 33 · 149,210 | 9 · 37,050 |

Between 187 and 218 open quests have no XP figure at each level from 10 to 50. 148 of them (Horde) or 144
(Alliance) sit in "No zone recorded" (`s0`), which PLAN 7 describes as mostly the Craftsman's Writs (level 60, level needed 1);
the next are Ahn'Qiraj War (16 to 20) and Fishing (8). They would be counted as "N quests with XP not known",
never added.

### Per zone

Top five zones of the default list, nothing done (quests / XP):

| | Level | Zones |
|---|---|---|
| Horde | 20 | The Barrens 24 / 33,640 · Ashenvale 6 / 12,450 · Stonetalon Mountains 9 / 10,460 · Hillsbrad Foothills 5 / 6,855 · Westfall 3 / 4,150 |
| | 30 | Thousand Needles 16 / 31,910 · Hillsbrad Foothills 6 / 15,750 · Stonetalon Mountains 7 / 13,050 · Desolace 8 / 11,150 · Ashenvale 4 / 10,500 |
| | 40 | Riverglades 24 / 63,715 · Dustwallow Marsh 15 / 41,800 · Desolace 14 / 33,285 · Stranglethorn Vale 14 / 32,945 · Badlands 8 / 23,300 |
| Alliance | 20 | Redridge Mountains 14 / 16,950 · Darkshore 12 / 14,290 · Wetlands 11 / 12,305 · Loch Modan 12 / 11,460 · Westfall 8 / 10,150 |
| | 30 | Wetlands 11 / 20,170 · Thousand Needles 8 / 17,350 · Ashenvale 8 / 15,690 · Hillsbrad Foothills 7 / 15,450 · Desolace 4 / 10,350 |
| | 40 | Riverglades 35 / 79,320 · Stranglethorn Vale 14 / 33,815 · Dustwallow Marsh 12 / 29,675 · Desolace 13 / 26,735 · Badlands 8 / 18,900 |

Riverglades (new in Forever) is the largest zone for both factions at 40. The full lists for every case are in
the script's output.

By continent (default list, nothing done):

| | Level | Kalimdor | Eastern Kingdoms | Not tied to a zone |
|---|---|---|---|---|
| Horde | 20 | 59,010 | 18,540 | 1,705 |
| | 40 | 105,295 | 162,030 | 0 |
| Alliance | 20 | 35,535 | 69,485 | 1,455 |
| | 40 | 81,355 | 180,495 | 0 |

Zephras Isle (new in Forever) is not in the client's `UiMap` table the scripts read, so at level 10 its 4,985
XP is counted apart; in game `C_Map.GetMapInfo` would place it.

### Against the XP a level needs

**Not known.** No table of XP needed per level is in the repo or in PLAN.md, and none will be written from
memory. In game Candle would read the character's current XP and the XP the level needs from the XP bar's own
values. The calls the default XP bar uses are not among the calls PLAN 2.3 records, so the survey must probe
them first (checked with `type()`, wrapped in `pcall`, as every game call). Until then "To next level" stays
greyed out with the reason in its tooltip, and only a typed amount works. The collector could also record the
XP a level needed at each level-up, which over time would give a table measured in Forever.

How good are the XP figures themselves? In the default list, 87% to 100% of the XP comes from QuestieDB's
player traces (what Forever players were seen to receive), the rest from Wowhead's Forever pages. The game's own
turn-ins (the collector) confirm them; none are in yet. (Wowhead supplies almost all the rest; 390 XP at
Alliance 20 is from the original game's data.)

## 2. Time per quest

### What the collector records today

The turn-in line is `time;questId;playerLevel;xp;money;secondsSinceAccept` (PLAN 3.6). So the shape exists.
In plain terms:

- **0 readings exist.** `collected/` is empty: no saved file has been sent. (M10's sentence "by now there is
  real data" does not hold yet.)
- The seconds are filled only when the quest was **accepted and turned in in the same session**. The accept time
  is kept in memory (`Collect.lua`, the `accepted` table), so a `/reload`, a logout or a crash in between leaves
  the field empty.
- It is clock time from accept to turn-in: everything done meanwhile counts, including the other quests in the
  log, travel, a break, a death. With ten quests in the log for an hour, each one reads "60 minutes".

### The one field that would be needed

**Shared seconds**: the time from accept to turn-in, split evenly among the quests that were in the log at each
moment. Carry ten quests for an hour and each gets six minutes. The collector would note the log's size on the
documented events it already listens to (`QUEST_ACCEPTED`, `QUEST_REMOVED`, `QUEST_TURNED_IN`, and
`C_QuestLog.GetNumQuestLogEntries`). Added as a seventh field at the end of the turn-in line, older lines stay
valid; `import_collected.py` would read it (today it reads six fields and does nothing with the seconds).

It is still not "time spent on this quest": travel and breaks are shared out too. It is the most honest single
number the collector can save.

### Estimates with no readings

The data cannot answer "how long". QuestieDB's objectives carry no counts: of 5,636 objectives in the data, 143
have one. The objective text has a number in 1,471 of 4,967 quests ("Kill 10 Mottled Boars"). A guess would have
to come from the objective's kind (kill, collect, use an object, talk) and those numbers, as a stated table the
owner writes, every figure marked `~`.

`tools/research/time_guess.lua` tried one such table of placeholder minutes (made up for the test, not facts)
and compared the top 20 quests by XP with the top 20 by XP a guessed minute:

| | Level | Top 20 kept (guess) | Collecting weighted half | Collecting weighted double |
|---|---|---|---|---|
| Horde, nothing done | 10 | 4 | 8 | 3 |
| | 20 | 10 | 9 | 11 |
| | 30 | 7 | 8 | 7 |
| | 40 | 4 | 6 | 4 |
| | 50 | 8 | 10 | 6 |
| Alliance, nothing done | 10 | 6 | 8 | 4 |
| | 20 | 1 | 3 | 1 |
| | 30 | 4 | 4 | 4 |
| | 40 | 4 | 7 | 3 |
| | 50 | 3 | 5 | 2 |

(The "everything below done" cases kept 4 to 11; all in the script's output.) **The guess, not the data, would
pick the top of the list**, and changing one guessed weight moves up to 5 of the 20. It also favours talk and
delivery quests, because walking is not counted in a guess. That is why the recommendation shows no guessed
minutes.

### Measured medians

PLAN M10 asks for medians where a quest has at least 5 readings. **A quest that is not repeatable is turned in
once per character**, so one player reaches 5 readings of one quest only with 5 characters. In the default
list, repeatable quests are 0 or 1 at levels 10 to 50. So medians per quest will be rare for anyone.

What can work honestly:

- **Medians per kind and level band** from the player's own turn-ins: "your 14 collecting quests between levels
  20 and 29: middle time ~N min (shared)". Five readings in a band come fast (the default list holds 38 to 121
  quests at each measured level, half of them collecting quests: 28 of 57 at Horde 30).
- Per quest only for repeatables and for players with alts (the saved file is account-wide, so all of one
  player's characters count together).
- Always with the count beside it ("from your 6 turn-ins"), always `~`, never mixed with guesses.

For friends: each person's file holds only their own readings, so each sees their own pace or nothing. The
owner's times could be shipped in the data (the import already folds readings into the build), but that would
show one player's pace (class, gear, play style) as everyone's. Recommended: not for now.

## 3. Travel

**Before M9**: no travel time is counted, because nothing knows it. The view only orders zones: the one you stand
in first, then your continent, then the rest, each with its total. A zone line never says "minutes away".

**After M9**: `Travel.route` gives the path in links ("Durotar > Orgrimmar > zeppelin to Grom'gol >
Stranglethorn Vale") and the nearest flight point you know there. The XP view would show that text on each
zone line ("3 links away") and could order zones by links. Still no minutes: no source knows how long a link
takes, and the collector records only which links were walked (`edges`, a count). The new Forever zones join
only from the collector's `edges` or the owner's word (U10), so until then they show "how to get there not
known".

## 4. How it is shown

**Where**: a third view on the Now page beside "Here" and "At your level": **XP goal**. It reuses the same walk
over the zone lists as "At your level" (in slices of 200 quests a frame), with the buckets above.

**What the player does**: types an amount in "XP wanted", or presses "To next level" (greyed out until the XP
bar's numbers are confirmed in game). Nothing else to set; the filters start open as everywhere in Candle.

**The top line** (the figures of the Horde level 30 case, nothing done, with 14,000 as an example amount typed
in): "You asked for 14,000 XP. Open to you now: 108,000 XP in 57 quests, 12 zones." Then, folded:
"With a group: 22 quests, 61,430 XP · Hard: 92 quests · Starts from an item: 6 · XP not known: 199".

**One block per zone**, zones in the order of section 3, each headed "Thousand Needles · 16 quests · 31,910 XP ·
more than you asked" (or "· 40% of what you asked"). Inside, quests highest XP first. Each line:

| Shows | Example |
|---|---|
| Name in its state colour (PLAN 4.3) | Hardened Shells |
| Quest level | 30 |
| XP at your level (`~` when reduced by the unconfirmed falloff) | 2,450 |
| Where it starts: the giver, and the hub once the collector has recorded sub-zone names | Wizzle Brassbolts |
| Short labels | Chain |
| What it opens behind it | opens 2 more · up to ~12,550 XP behind |
| Time, only from the player's own readings | blank today; later e.g. "~N min (your 6 collecting quests, 30-39)" |

(A real line of the Horde level 30 case: the third-highest quest of Thousand Needles, behind A Bump in the Road
2,650 and Rocket Car Parts 2,500, which open nothing.)

A click opens the quest in the details pane, as everywhere. No line is numbered, no running total says "stop
here".

**Chains and prerequisites**: a quest that opens others carries "opens N more · ~X XP behind", the XP of
everything downstream at the character's level, quests already done or never possible left out. It is marked `~`
and worded "up to", because exclusive branches are counted together. In the default list, nothing done, 28 of
57 (Horde 30) and 38 of 70 (Alliance 30) quests open more; the middle one has 7,668 (Horde) and 7,043
(Alliance) XP behind it; the largest at any level is 93,820 (Horde 40). Quests locked behind a prerequisite are not lines of their own; they show in
that figure. At the bottom, one line from the existing level-up count (`Now.opened`): "At level 31: N more
quests open to you".

**Group, dungeon, elite, PvP**: in a folded section "With a group", with their XP, never mixed into the zone
totals. **Hard** quests (5+ levels above): folded section. **Repeatable**: counted once, labelled.

## 5. Three options

| | A. Totals per zone only | **B. Ranked pool by XP (recommended)** | C. Pool with time estimates |
|---|---|---|---|
| What the player sees | "At your level" rows gain the default-list split and "% of what you asked" | A, plus each zone's quests ranked by XP, "opens N more", folded sections | B, plus minutes per quest and XP a minute |
| Cost to build | small: one option on `Now.atLevel`, a box on the page, tests | medium: a new logic function in slices (pool + buckets + "behind"), the view, tests on real data | large: B, plus the collector field, the import of medians, a guess table, mixing rules, tests |
| Needs what does not exist yet | the XP bar probe for "To next level" (typed amounts work without it) | the same | the same, plus timings (0 today), a guess table (none exists), the collector change |
| What could mislead | a zone total looks like "all of this is easy"; quests behind prerequisites are not in it | high XP is not quick XP; "XP behind" counts exclusive branches together (shown "up to") | the guess decides the top of the list (1 to 11 of the top 20 kept); deliveries look fastest because walking is not counted; one player's medians are not another's |

C can come later on top of B, with measured times only, once readings exist.

## 6. What cannot be known off-game (the owner checks in game)

1. **The grey range** (`GetTrivialRange`) and whether `IsQuestTrivial` answers. Decides which lower quests join
   the pool. The survey records it.
2. **The XP falloff above a quest's level** (U8). Decides the reduced figures. The collector's turn-ins measure
   it.
3. **The XP bar's numbers** (current XP and XP needed). Not recorded in PLAN 2.3; the survey must probe them.
4. **Rested XP and any Forever XP bonus**: not recorded anywhere. Whether they change quest XP is unknown; the
   collector's turn-ins (the XP the game reports) will show it.
5. **Times**: none recorded. A session of play with the collector, then `/reload` and the saved file.
6. **Whether the accept and turn-in events carry what the collector expects** on Forever (the survey and the
   first saved file show it).
7. **Profession, reputation and spell requirements**: unknown off-game, read from the game at run time.
8. **How the new zones connect** (U10), for travel.
9. **Whether a quest's XP in the pool matches what the game gives**: check three or four quests from the list
   against the turn-in.

## 7. Questions for the owner

1. **Which option: A, B or C?** Recommended: **B** now; C later with measured times only.
2. **Default list = solo quests at full XP; group, dungeon, elite, hard and item-started quests folded?**
   Recommended: yes.
3. **Include quests below the full-XP bracket that the game does not call grey, with reduced XP marked `~`?**
   Recommended: yes; they sort to the bottom of their zone by XP anyway.
4. **Times: only from the player's own readings (per kind and level band, at least 5), never guessed minutes?**
   Recommended: yes.
5. **Add the collector's "shared seconds" field now, so readings pile up before the view is built?**
   Recommended: yes (a small change to `Collect.lua` and `import_collected.py`).
6. **The target: a typed amount, plus "To next level" once the XP bar is confirmed?** Recommended: yes; "to
   level N" waits for a table measured by the collector at each level-up.
7. **Zone order before M9: where you stand, then your continent, then the rest?** Recommended: yes; after M9 add
   "N links away" as text, never minutes.
8. **"XP behind": the whole chain downstream (marked `~`, "up to"), or only the next step?** Recommended: the
   whole chain.
9. **Inside a zone, sort by XP or by quest level?** Recommended: by XP, with the level shown.
10. **Ship the owner's measured times in the data for friends?** Recommended: no, not for now.

---

## How to re-run the numbers

From the repo root (each takes about a second; they read `KoboldsCandle/Data*.lua` and, for the continents,
`sources/dbc/UiMap.csv`, which a fresh checkout gets with `python tools/make_reveal.py --fetch`; without it the
continent split is skipped):

```
"%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe" tools/research/xp_pool.lua
"%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe" tools/research/time_guess.lua
```

`xp_pool.lua` prints: the states of every listed quest per case; the open quests split into the buckets above;
the default list per zone (zones, zones for half the XP, top five); by continent; by objective kind; "XP behind";
where each XP figure comes from; and the data-wide counts (objectives with counts, numbers in the text, saved
timings), the open quests without XP by zone, and the example lines of section 4. `time_guess.lua` prints the
top-20 comparison. Neither is run by the build, and neither writes a file.
Run on the data built 2026-11-15 (QuestieDB 4dbb824, Questie da56b36); after a data rebuild the figures move.
