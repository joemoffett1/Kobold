# The third look test (2026-11-17): `/candle look`

Built after the owner saw the second test (`notes/looktest2.md`, screenshots `_agents/shots/13` to `16`): "a decent
start", the right-hand side should be "more game styled but still very readable"; the chain's other quests in the
box; the yellow "!" and yellow names kept; same-named quests must not show "in weird ways"; the list broken down by
quest giver inside a hub; the quest type and objectives on each row, cut with "..." and whole on hover.

**Nothing here has been seen in game.** `python tools/build.py --test`: **38 test files, 0 failed** (37 before plus
the new `tests/lua/names_test.lua`, 41 checks; `tests/lua/look_mock.lua` 360 checks, was 210; `noauto_test` passes).
No new `.toc` file and no new file the game loads: **`/reload` is enough** once the folder is copied.

## Files changed

| File | What |
|---|---|
| `KoboldsCandle/Model.lua` | Additions only (nothing existing changed): `Model.distinct`, `Model.sameName`, `Model.questTag`, `Model.taggedName`, `Model.objectiveSummary`, `Model.raceClassNever`, `Model.nameKey`, `Model.enderName`, `Model.DISTINCT_ORDER`, `Model.OBJ_LABEL`, `Model.TYPE_KEYS`, `Model.SEP`. Pure logic, no game call. |
| `KoboldsCandle/LookTest.lua` | Rewritten list (groups, givers, line two, tooltip, tags, left-out variants), quest box (state as icon and words, Pin buttons, Quest chain, rewards, Requirements vs Keep in mind, tags), map bands, numbered circles. |
| `KoboldsCandle/Kit.lua` | `Kit.tipShow` / `Kit.tipHide` / `Kit.tipRows` (our lines on `GameTooltip`, else a box of ours), `cv:Hit(..., tip)`, `Kit.markAtlas` + `Kit.MARK_ATLAS` (tick / cross probe), style `qnum` (`NumberFontNormal`), a fix in `Kit.style` (below), `Kit.record` writes `v = 3` with `tooltip` and `mark` lines. |
| `tests/lua/look_mock.lua` | Rewritten for all of the above. |
| `tests/lua/names_test.lua` | New: tagging on made-up quests of every kind, and measured on the real data. |

## The list (right side, when no quest is open)

- **Groups in the order of the map's circles.** Each circle now shows the group's **number** (1, 2, 3 ... in
  `Model.hubs`' order, counting only groups with a quest in the list), not its quest count; the list's group header
  shows the **same number** in the same circle, the group's name and its quest count ("14 quests"). A click on a
  header or a circle shows only that group (again: the whole zone). A group without a place name of the game's is
  named "near <the giver with most quests in the list>" (`Model.hubs` counted both factions, so its name could be a
  giver this character never meets: Stonetalon's first group read "near Gaxim Rustfizzle", now "near Ziz Fizziks").
- **Givers**: inside a group with more than one giver, a sub-header per giver (name and its coordinates on the
  zone's map), the giver with most quests first. A group with one giver has no sub-header.
- **"No giver on this map"** is the last group (item starters, givers elsewhere, none recorded); its quests are
  always under giver sub-headers, with the giver's map and spot ("Seereth Stonebreak, The Barrens (35.3, 27.9)").
- Inside a giver: by level, then by the quest's step in its chain, then id (so "Test of Lore" parts read 1, 2, 3).
- **A row**: the state icon (the game's yellow "!" for Can take), the name in the game's yellow (red for one that
  cannot be taken, grey when done, as before), the tag of a same-named quest in grey after it, the XP at the
  character's level top right; line two = **the type and objectives** (`Model.objectiveSummary`: "Collect: Super
  Reaper 6000 Blueprints", "Kill: Bloodfury Harpy, Bloodfury Ambusher, Bloodfury...", "Elite · Collect: ...",
  "Deliver: Maggran's Reserve Letter to Grish Longrunner", "Talk to: Kadrak"), "Level 21" at its right. The type
  words are Dungeon, Raid, Elite, Group (n), PvP, Daily, Weekly, Monthly, Repeatable when the quest has them. The
  giver's name is no longer on the row. Line two is cut with "..." at the column's width (the kit's width estimate,
  `Look.cut`; the game also cuts a string that is too long). **Hover** a row: a tooltip with the name and tag,
  level and state, every objective with its count ("Collect: Rough Stone x10"), and the giver. Our own lines on
  `GameTooltip` (`SetOwner`, `ClearLines`, `AddLine`, `Show` only, each probed); without them a small box of ours.
- A variant for another race or class is left out when a same-named one this character can take is listed; the
  list ends with one line: "N quests of the same name for another race or class are not listed."

## Same-named quests (`Model.distinct`)

Each quest whose name another quest of the list shares gets a short tag, from the first of these that tells the
group apart, added only inside the members still alike: its **part in a chain** ("part 2 of 3": same-named members
of one chain numbered by depth), its **race** ("Undead"; "any race" for the unrestricted one), its **class**,
**"choice"** (an exclusive alternative always says so), **"repeatable" / "once"**, its **giver** ("from
Mor'rogal"), the giver's **spot** ("at 41.2, 77.0", for same-named objects), its **ender** ("to Kum'isha"), **what
it asks for** ("for Silk Cloth"), its **level**, and only last its **id** ("id 9121"). A member told apart only by
having no value gets its own first value. The tag is the same wherever the quest is named
(`Model.questTag`: its whole family by name in the data for the side, through `DB.find`): list rows, the box's
title, Quest chain steps, Before this, Opens, Requirements, Keep in mind, the state line.

Measured on the real data (`tests/lua/names_test.lua`, a level 36 character of each faction: Horde Undead Paladin,
Alliance Human Warrior), every zone's quests plus the quests that start there:

| View | Shared names | Quests | Variants left out | Tags that need the id | Names among them | Still alike |
|---|---|---|---|---|---|---|
| Horde, zones | 295 | 991 | 12 | 27 | 4 | **0** |
| Alliance, zones | 332 | 1,125 | 50 | 30 | 7 | **0** |
| Horde, chains (759 groups) | 218 | | | 0 | | **0** |
| Alliance, chains (760 groups) | 240 | | | 0 | | **0** |

(The planning session's 222 names / 756 quests counted home quests only; this counts the zone's list, which adds
quests that start in the zone.) No two quests of a zone or of a chain read alike after tagging. The id is still
needed for: A Sealed Crate (crates with no recorded objective), To Serve Kum'isha (two records alike but for the
reward), An Earnest Proposition (Forever's new copies have no class recorded), End of the Dark Horde (same giver and
ender in the data, the text names two people), and, Alliance only, Your First Horse, Divine Grace and Confounding
Flash. Pinned: at most 30 such tags per side. The owner's case reads "Seeping Corruption (part 1 of 3)", "(part 2
of 3)", "(part 3 of 3)" in every place of the box.

## The quest box (the game's quest page)

- **State**: no chip. A small icon (the same as the list's) and plain words in the page's ink ("Can take",
  "Locked: Level 45", "Locked out: you did X").
- **Pin on map**: the game's small red button (`UIPanelButtonTemplate` through the old kit) in Game style, the
  kit's button in Flat; "Remove pin" once pinned. Pooled on the page, beside the giver's and the ender's lines.
- **Quest chain**, in the first view, after Turn in: the chain's name when it has a hand-given one (`~` as
  before), "Step 2 of 3", then every step in order with its state icon and its tagged name; the open quest in the
  title colour with "(this quest)"; a click on any other step opens it. A "one of" step reads "One of: A or B".
  Longer than 7 steps: the six around the open one, "... N earlier steps" / "... N more steps", a click unfolds
  (then "Show fewer steps"). Steps for another race or class are left out, said once. A quest in no chain has no
  section.
- **Rewards**: item buttons as before; then the XP icon with the figure in the game's number font
  (`NumberFontNormal`, white when its flags carry OUTLINE, else the ink); money through the game's coin string,
  on the same line; reputation as a plain line ("Reputation: +100 Ratchet"). The dark flat boxes are gone.
- **Every section header in `QuestTitleFont`.** "Before this" was in the body font because of a pooled string:
  one the kit had given a font with `SetFont` (a reward pill) kept it after `SetFontObject`. `Kit.style` now also
  sets the object's own file and size on the string. That this was the cause is an inference from the screenshot.
- **More details** (same page): Before this (tagged), Opens (tagged), **Requirements** (only real requirements:
  the game's tick and cross when the client has those atlases, else the words Met / Not met / Not known / Not
  judged; a line whose reason has `ok = true` always reads Met), **Keep in mind** (notes, not requirements: "Gone
  once you take X", "Leads to X", "Choice: not with X", "Gone once you have done X", "Not while X is in your log
  (it is not)", "Lead-in done: X", breadcrumb warnings, players' suggestions `~`; once such a line FAILS it is a
  requirement "Not met"), XP by your level, Where to find, Labels. No data-source text anywhere.

## The map's bands

The map keeps its shape, so the space above and below it was bare black. Now (a canvas over the widget's frame,
under its Up and Clear pins buttons): the **top band** has the zone's name in `QuestTitleFont` gold and "12 / 41
done · levels 18 to 27" (`Model.zoneCount`, `Model.levelRange`; on another map the band names that map only), and
hides the widget's own small title while it is drawn; the **bottom band** has a key: a numbered circle "Quest
givers: the number is the group's in the list", the orange flame "Starts", the blue flame "Ends" (it leaves the
right side free when the widget shows its pins legend). A band under 26 px (top) or 22 px (bottom) is not drawn.

## The game's parts used (new probes in this test, each with a fallback)

| Part | Probe | Fallback |
|---|---|---|
| Tick and cross | atlases tried with `C_Texture.GetAtlasInfo`: check `common-icon-checkmark`, `Tracker-Check`, `ui-questtracker-tracker-check`, `checkmark-minimal`, `UI-LFG-ReadyMark`, `auctionhouse-icon-checkmark`; cross `common-icon-redx`, `UI-LFG-DeclineMark`, `communities-icon-redx`, `Radial_Wheel_Icon_Close` | the words Met / Not met / Not known |
| Number font | font object `NumberFontNormal` (its flags read) | the kit's body style, in the ink |
| Tooltip | `GameTooltip` with `SetOwner`, `AddLine`, `Show` (`ClearLines` when there) | a dark box of ours |

Recorded under `collect.look` (`v = 3`): every atlas tried (`atlas;<name>;found|missing`), `mark;check;<atlas or
none (words)>`, `mark;cross;...`, `font;NumberFontNormal;...`, `tooltip;lines;GameTooltip | ours ...`.
`/candle look parts` probes and prints them.

**Texture files added: none.** Used as before: `Interface\GossipFrame\AvailableQuestIcon`, `Interface\Icons\XP_Icon`
(both seen drawn), `Interface\Icons\INV_Misc_Book_09`, our `Art\dot.tga` and `Art\pin.tga`. Atlases are drawn only
when `GetAtlasInfo` found them, so no new green square is possible.

## Assumptions (none confirmed on Forever)

1. The atlas names tried for the tick and cross are from other clients; possibly none exists on Forever (then words).
2. `NumberFontNormal` exists and carries an outline (white on parchment); not in the list of parts seen in game.
3. Adding our lines to `GameTooltip` with `AddLine` after `SetOwner` / `ClearLines` shows them (no `SetText` first).
4. The "Before this" font fix: that `SetFont` after `SetFontObject` makes the object's face stick.
5. The width estimate (`Kit.CHAR_EM` 0.55) decides where line two is cut; the game may cut a little earlier or later.
6. The map widget's `canvasBox()` gives the letterbox bands' sizes; the band canvas sits above the widget's own
   regions and below its Up / Clear pins buttons (their frame level is raised by 6).
7. Grouping and tagging cost: 40 to 80 ms per zone list in LuaJIT on the largest zones (The Barrens 239 rows,
   Orgrimmar 220), cached until the character, filter or size changes; the game's Lua is perhaps 2 to 3 times slower.

## Known limits

- "+ N more sources" under Where to find is still said, not unfolded.
- Tags in the list are worked out among the zone's own quests; elsewhere among the whole family of the name, so a
  quest can read plain in its zone's list and carry a tag in another quest's box (never the other way round).
- The hover tooltip shows on the whole row (it does not wait for a cut line).
- Switching the frame still opens the other window at the screen's centre.

## What the owner should do in game

1. `/reload`, then `/candle look` (Game style).
2. **Screenshot 1**: the window as it opens: the map's bands (zone, done / total, levels; the key), the numbered
   circles, the list's group headers with the same numbers, giver sub-headers, line two of each row.
3. Hover a row whose line two ends in "...". **Screenshot 2** with the tooltip.
4. Click a quest that is part of a chain (in Stonetalon: Super Reaper 6000; a long one: any class or Test of Lore
   chain). **Screenshot 3**: the box (state words, Pin on map buttons, Quest chain, rewards with the XP icon and
   coins).
5. Click **More details**, scroll. **Screenshot 4**: Before this, Opens, Requirements (tick and cross or words),
   Keep in mind. Is every header in the same title font?
6. Click a step of the chain, and a "... N more steps" line if one shows.
7. Click **Flat**. **Screenshot 5**.
8. `/candle look parts`, then `/reload` (saves `collect.look`) for the planning session to read.
9. Say: is the right side game-styled and readable now; do the numbers on the circles match the list; any
   same-named quest that still reads ambiguous; does line two cut sensibly; any green square or red error text.

## Lines for the planning session

### PLAN.md, section 7

- **Third look test built (2026-11-17; `notes/looktest3.md`)**, after the owner's verdict on the second ("a
  decent start"). The list beside the map is grouped by the map's circles, which now show the group's NUMBER (the
  list's group header shows the same), then by quest giver where a group has several, then "No giver on this map";
  each row's second line is the quest's type and objectives (`Model.objectiveSummary`), cut with "..." and whole in
  a hover tooltip (our lines on `GameTooltip`). Same-named quests carry a tag everywhere (`Model.distinct` /
  `Model.questTag`: chain part, race, class, choice, repeatable, giver, giver's spot, ender, what it asks for,
  level, id last); a variant for another race or class is left out when one for the character is listed (said
  once). Measured: Horde 295 shared names / 991 quests in zone lists, Alliance 332 / 1,125; after tagging 0 alike
  in any zone or chain; 27 / 30 tags still need the id (4 / 7 names). The quest box: state as icon and words (no
  chip), Pin on map as the game's small button, a Quest chain section in the first view (folded beyond 7 steps),
  XP icon with the figure in `NumberFontNormal`, coins, reputation as a line, every header in `QuestTitleFont`,
  Requirements apart from "Keep in mind" notes (no "Not judged" for a reason with `ok = true`). The map's
  letterbox bands carry the zone, done / total and levels, and a key. New probes: tick / cross atlases (ten names
  tried), `NumberFontNormal`, the tooltip; saved under `collect.look` (`v = 3`). No new `.toc` file: `/reload` is
  enough. 38 test files pass (`names_test.lua` new, 41 checks; `look_mock.lua` 360). **Nothing seen in game.**

### CHANGELOG.md, under [Unreleased]

- Added: the third look test (`/candle look`): the list grouped by the map's numbered circles and by quest giver,
  each row with its type and objectives (cut with "..." and whole on hover), the quest's chain in the quest box,
  the map's top and bottom bands (zone, done / total, levels; a key).
- Added: `Model.distinct`, `Model.questTag`, `Model.taggedName`, `Model.sameName`, `Model.objectiveSummary`:
  same-named quests told apart by a short tag; variants for another race or class left out of lists.
- Changed: the look test's quest box: state as an icon and words, Pin on map as a button, XP and money with the
  game's icons and number font, reputation as a line, requirements apart from notes.
- Fixed: "Before this" in the body font (a pooled string kept a font set with `SetFont`); "Met Gone once you take
  X" and "Not judged Lead-in done" in Requirements.
- Docs: `notes/looktest3.md`; `tests/lua/names_test.lua`.

### CLAUDE.md

Replace "`notes/looktest2.md` is the second in-game test" with "`notes/looktest3.md` is the third in-game test
(`notes/looktest2.md` the second)", and add after the module list: "Same-named quests are named with
`Model.taggedName(id, env)` wherever a quest is shown (`Model.distinct` for a list); never print a bare quest name
next to another of the same name."
