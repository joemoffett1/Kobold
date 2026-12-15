# "Your quests": the cards column (slice S06, ticket M1-065)

`KoboldsCandle/HubCards.lua`, drawing. It fills the hub's slot `side` (`notes/hub.md` 3.3.2) and draws
`NS.HubCardsData.model(state, env)` (3.3.5 as `notes/hub-cards-data.md` "For notes/hub.md 3.3.5" gives it). Tests:
`tests/lua/hubcards_mock.lua`. Scenes: `tests/lua/hub_cards_scenes.lua`. Review: `review-S06.md` (fixed the same
day). **Seen in game once, 2026-12-14** (the mock-up's sizes): the owner liked the condensed view, the colours and
the look, found the faces too big and the rows too tall, and asked for finished and unfinished to be clearer and
for a track box on every condensed row. **Everything under "Denser, since 2026-12-14" is not seen in game.**

## Levels and kind symbols (M1-102, 2026-12-15; not seen in game)

- The owner in game, 2026-12-15: "The quests level still isn't present as well as min level on right hand side. Also
  would like for it to show elite and pvp quest icons".
- **An open card**: right after its title, "33 · min 28" (`HubCards.levelText`: the level in the quest's difficulty
  colour, " · min 28" dim, `FONT.lv` line 11), the shelf's own words carried by the model (`lvText`, `minText`). The
  title is never cut (fix round, 2026-12-15): when the title and the levels fit on one line (the client's measures),
  the title has no width of ours and `w.lv` hangs LEFT on its RIGHT (`SIZE.lvGap` 5); short of room " · min 28" goes
  first (it stays in the tooltip); still short, the title wraps in the room the level leaves (`plan.lvWrap`) and the
  level hangs TOPLEFT on its TOPRIGHT, at the first line's right end. A card with no level wraps as before. A folded card says its levels first among its line's words.
- **A one-line row**: the level alone after the name (`ln.lv`, no width; anchored to the name's or tag's right edge;
  a cut name ends against it). The plan keeps a slot as wide as the client measures "60" (or the level's words). The
  owner asked for the level by name, so it outlasts what the quest gives (fix round, 2026-12-15): short of room a row
  gives up the money, the faction's name ("250 rep"), the experience, the reputation, then the level, the place last.
  At 460 a ready row keeps its name, level, "Zone, Place" and experience (the plain face).
- **Kind symbols**: the model's `kinds` (`HubShelfData.kindsOf`, the shelf's reading, `notes/hub-shelf.md`); the first
  one's symbol before the name, where the dungeon symbol stood (`HubCards.kindKey`, `Skin.kind`, 14 px). Order: raid,
  dungeon (what the game calls the quest: its tag or its zone, `notes/hub-shelf.md`), PvP, elite, group. The tooltip (`HubCards.levelKindTip`,
  in `lineTip` and `cardTip`): "Level 33, lowest level 28", then each kind ("PvP quest", "Dungeon quest: Scarlet
  Monastery") and the quest page's sentence of who says so (the game, or Wowhead's Forever page).
- **ASSUMED art, none seen in game** (Skin.KIND_ATLAS): `questlog-questtypeicon-pvp`, `-raid`, `-dungeon`, `-group`,
  `nameplates-icon-elite-gold`. Missing on the client (or refused by SetAtlas), the symbol is Skin's letter badge (P, R, D, G, E). The
  pictures show the atlases as the stand-in has them, not the badge.
- Pictures: `hub-cards-kinds-380`, `-460`, each `-wide-font` (Scenes.HUB_CARDS_KINDS, the fake model's `levels = true`).

## Reputation; the rows elsewhere on one line (M1-089, M1-095, 2026-12-15; not seen in game)

- **Reputation** (`HubCards.gives`): after the experience and the money, the model's `repText` ("250 Undercity",
  "~250 Undercity +2", "150 Booty Bay, -25 Bloodsail Buccaneers": a loss is never hidden behind "+N"; Wowhead's
  numbers end in " W" as on the quest page), in the text colour, on a card's reward line, a folded card's line and
  every row. Every faction is in the name's tooltip, one line each ("250 Undercity reputation"): `HubCards.cardTip`
  for an open card, `HubCards.lineTip` for a line.
- **What a short line gives up, in order** (review M1, 2026-12-15; `HubCards.givesFor`): the money, then the faction's
  name (the model's `repShort`, "250 rep +2", "150, -25 rep"), then the experience; a row's place is cut only after
  those, and never inside its zone's name (`SIZE.placeMin` 60 at least). A ready row's place (where to hand it in)
  then outlasts the reputation's amount too; a row still to do loses its place before that. A card's reward line
  (anchored, one line, ending before its track box) gives way the same: money, faction's name, experience
  (`plan.rewardDrop`); the game's "..." cuts what is still too long. All of it is in the tooltip.
- **A row of "Ready to hand in, elsewhere" and of "Still to do, elsewhere" is ONE line** (`V:planCut`, `V:paintCut`;
  goals and folded cards keep the three ways below). The mark out at the left margin (`SIZE.cutMarkX` after the
  strip), the kind symbol, the name; then `ln.place` (a ready quest: the model's `handIn.where`, "Ashenvale,
  Zoram'gar Outpost"; one still to do: its dungeon, or its zone under "Other zones"), `ln.rest` (" · " first, then
  Failed, how far, then what it gives: `HubCards.lineParts`), DONE and the track box at the right margin.
- **Every text stands against its neighbour, and only a cut text gets a width** (review M5, L1): `rest` hangs on DONE
  (or the box's room), `place` on the rest's left, the name's right edge on the place's left less `SIZE.cutGap` (a
  cut same-named quest: its tag there, the base name against the tag). A text drawn whole has no width at all, so the
  game sizes it and no rounding of ours cuts it. The name keeps `HubCards.NAME_SHARE` (0.28) of the room at least
  (70 px at 380, 90 at 460, pinned in the test) and takes all the room the place and the rest leave.
- `plan.info` is still the line's words whole (place first); what is drawn is `plan.place` / `plan.rest`; `plan.nameW`
  is the plan's reading of the anchored name's width (the test holds them within a pixel).
- Numbers (the stand-in's measure, 380 / 460 wide): a ready row "Ashenvale, Zoram'gar Outpost · 250 rep" at 380, and
  "· 220 xp · 250 Undercity" at 460; the row "Into the Scarlet Monastery" gives up its words at 460 (money), 424
  (faction's name), 388 (experience), 320 (place cut); with the wide face at 636, 584, 528, 428.
- A folded card keeps its fold arrow at the left, so its mark stays after the arrow (no longer where a row's is).
- Pictures: `hub-cards-rep-380`, `hub-cards-rep-460`, each `-wide-font`, drawn with `fit` (`notes/picture.md`): the
  PNG draws each one-line text as wide as the stand-in measured it, so what the picture cuts is what the layout cut.
  Their "text over its box" lines are names and places cut by design.

- A folded card keeps its fold arrow at the left, so its mark stays after the arrow (no longer where a row's is).
- Pictures: `hub-cards-rep-380`, `hub-cards-rep-460`, each `-wide-font`; their "text over its box" lines are the
  names and places the game cuts by design (the stand-in counts a cut as over its box), as in `hub-cards-log*`.

## Denser, since 2026-12-14

| | Before | Now |
|---|---|---|
| a card with three objectives | 157 | 87 |
| a card's title | Friz 17 | Friz 14 |
| a row elsewhere, a folded card | 22, 34 | 19, 19 |
| the header | 72 | 58 |
| 380 x 600, one open card: quests elsewhere whole in view | 13 (no headings) | 16, with two group headings and the zone headings |
| the same after "Minimize all" | 19 | 20 lines + headings (the list is 561 tall in 542) |

- **An objective's place is on the objective's own line**, after the words (anchored to the words' right edge,
  `SIZE.placeGap` 10; the words keep their own width; a second anchor ends the place at the count's column, so the
  game's own "..." is the last resort), when words + gap + place fit that line by the client's measure. Else under
  the words, whole, as before (a long place is not cut and not sent to a tooltip). `plan.objs[i].same`.
- **One condensed line** (`V:planLine`, `V:newLine`, `V:paintLine`) for a row elsewhere, a goal and a FOLDED card
  (which adds the fold arrow): mark, name (a link; it wraps, never cut), and from the right edge the track box, the
  DONE chip of a ready quest, the words (`HubCards.lineInfo`): "Failed" first, then where a ready quest is handed in
  (the hand-in's place, else its zone) or how far an unfinished one is ("2/5", brighter once something is done),
  the zone only on a row of the "Other zones" block, then xp and money. A ready line has the green band and edge.
  The chain mark is not on a condensed line. The name's tooltip (`HubCards.lineTip`) says it in words ("2 of 5
  objectives finished", "Hand in to ...", the zone, the reward).
- **A name too long for its line** takes the shortest of three ways, each height the client's measure: wrapped
  beside the words; the words without the reward (`plan.short`; the reward is in the tooltip), most often one line;
  or the name on the whole width with the words on a line of their own under it (`plan.under`), only when the words
  fit that line.
- **The track box is on every condensed line** (the owner: "it just needs to be there or else tracking and
  untracking becomes a pain"): the same control as the card's (`V:newTrackBox`, the file's ONE call of
  `NS.Panel.rowClick`, inside its OnClick), 12 square at the line's right end; filled when the game tracks the quest
  (the model's `tracked`, read on every paint), tooltip `Panel.trackTip` ("Track" / "Stop tracking"). The box takes
  its own clicks; the name's press opens the quest and tracks nothing. A quest that cannot be tracked (not held, a
  goal) has no box; the room is kept on every quest's line so the words stand in one column. Pooled with the rows.
- **Groups** as the model's (`notes/hub-cards-data.md`): "Ready to hand in, elsewhere" in green, "Still to do,
  elsewhere" under zone headings (item kind `zone`, pool `zone`: the zone in gold, its count after it, a hairline;
  a zone's rows stay together in the multi-column flow). The hairline starts after the count and stands
  `SIZE.zoneRule` (5) above the texts' foot, on whole pixels (review note 10: hung from the count's centre it stood
  on a half pixel and only some were drawn).
- **Checked since the review** (`hubcards_mock.lua`): a line's box pressed after its frame was given another quest
  (a short column scrolled, folded, regrouped by the chips: every press tracks the quest its line shows then); a row
  half under the header or the foot has no live box and no live name; the press repaints the column itself; the
  press asks `Panel.canTrack` (a hidden box's script does nothing).
- **Widgets** (tests and scenes): a row is a line (`w.f, band, strip, mark, nameB, name, trackB, trackOn, doneFs,
  doneBg, info`); a card is `w.f` holding `w.open` (every part of the open card; `w.nameB`, `w.objs` as before) and
  `w.line` (the folded card's line: `w.line.foldB`, `.nameB`, `.trackB`...). A folded card's hidden objective rows
  hold no objective (no stale press).


## What it draws

- Header (58 high; 72 until 2026-12-14; does not scroll): "Your quests", the model's count line against the title's right edge (under
  the title, the header a line taller, when title + count + "Minimize all" do not fit the width by the client's
  measure), "Minimize all" / "Open all" at the right (hidden with no card), the chips All / Done / To do (each
  against the one before; counts and filtering are the model's).
- The list: group headings (small capitals, a drawn arrow, the count; "Ready to hand in" green), cards, plain rows
  (goals: their `line`, `notInGame` first in red; elsewhere: zone, xp, money), and lines of ours for the empty states.
- A card: 4 px left edge (gold; green when ready; the quest's map colour, `Panel.trackColour`, when tracked), fold
  arrow, mark, the name (difficulty colour; wraps, never cut; with levels, see "Levels and kind symbols"), the chain mark "3/5" and DONE at the right, the reward
  line as ONE string (the model's `xpText`, with its own "~"; "Failed" in red first on a failed quest; "reputation"
  when the model says so: no such field yet), the track box at that line's right end, then either "Hand in to" +
  one link (ready cards) or every objective: a box or a tick (pictures, no mouse), the words (wrap; a finished one
  struck when it is one line, faint alone when longer), the place after them on the same line when it fits, else
  under them (a link), the count in ONE
  right-aligned column (as wide as the widest count of the list) and, for a need over 1, the bar against that
  column, so bars line up card to card. With no reward line (no experience, no money) there is no empty line: the
  track box joins the title line's right end.
- Marks (the owner's correction of MARKS2, PLAN.md 7 l. 2631-2637: the grey "?" is the map's): held, not finished
  = "!" (`take`), ready = "?" (`turnin`), both in the model's `markColour` (yellow whatever the difficulty, P2-043;
  the mock-up's "!" is yellow on its orange quests too). The NAME keeps the difficulty colour.

## Rules kept

- No action: a name opens the quest (`host.state:openQuest`; an elsewhere row with its `zoneKey`, as
  `Panel.rowClick`); a place or a hand-in is `NS.Hub.showOnMap` (said in chat when refused); a hand-in with no spot
  opens its page (`Hub.go`). The track box is `NS.Panel.rowClick(state, row, env, true)` inside its OnClick (one
  line, guarded), the one caller `noauto_test.lua` allows. The file never names `NS.Game`.
- Track box switch: `HubCards.TRACK_BOX = true` (the recommended answer of the open decision M1-078-D1). `false`
  removes it everywhere; picture `hub-cards-no-track`.
- The header over the list (review S06 MF2): the header's frame level is the list's + 20 and it takes the mouse
  over its whole box; a control of the list takes the mouse only while it lies wholly in view (`V:mouseFor`), so a
  card half under the header or the column's foot has no live control, whether or not Forever lets a clipped frame
  take the mouse (not known).
- Text beside text: every neighbour is anchored to the other's edge. Widths and heights that must be known are the
  client's own measure (`GetStringWidth`, `GetStringHeight` on a hidden font string of the same face), cached by
  (face, text, width): a repaint measures only what changed. After a card is painted its shown texts are read back;
  one taller than planned is learned and the list planned again once. A client answering nothing gets a generous
  estimate (0.6 em a letter, word by word, one line more), said once in chat. ASSUMPTION, not seen in game: a
  hidden font string measures as a shown one.
- Pools keyed by the model's unique `key` ("card:<id>", "row:<id>", "goal:<id>"; a repeat gets `#n`): an item
  still in view keeps its widget. A card keeps its own pool of objective rows. The list scrolls by pixels (wheel
  48 a notch; a thumb whose per-frame reading runs only while held) inside a clipping frame.
- A fold keeps the card on screen where it was; "Minimize all" keeps the first heading in view where it was.
- A press uses the host's env of now, not the last paint's.

## Wide columns

`Hub.rects().side` can be far wider than 410. Past twice `SIZE.colMin` (360) the cards flow into columns, each
card going to the shortest column of its group: 410 one column, 900 two of 429, 1349 three. Headings span the
width. Picture `hub-cards-wide`.

## Words of ours (the owner has not read them)

"Your quest log is empty." with "Quests you can take are on the map and in \"You can take\"." under it; "None of
your quests is in this zone." (under All only; under Done / To do the model's own `empty`); "Every group is
folded: press a heading to open it."; "Failed"; "reputation". The log not read: the model's own line only.

## Differs from the mock-up on purpose

- The track box on each card (D1, switchable), titles wrap instead of "..." (with levels too: " · min N" goes before the title wraps), the elsewhere rows open the quest at
  their zone (the mock-up's do nothing), two columns or more on a wide window.

## Scenes

`hub-cards`, `hub-cards-no-track`, `hub-cards-wide-font` (every text 1.5 x wider), `hub-cards-folded`,
`hub-cards-empty`, `hub-cards-empty-zone`, `hub-cards-empty-folded`, `hub-cards-long` (goals, a failed card, a card
with no reward), `hub-cards-wide`, `hub-cards-forty`; since 2026-12-14 the right column at 380 x 600 with one open card of three
objectives over twenty quests elsewhere (five ready, fifteen not, six zones, four boxes ticked): `hub-cards-log`,
`hub-cards-log-end` (scrolled to the foot), `hub-cards-log-folded` (after "Minimize all"), `hub-cards-log-wide-font`,
`hub-cards-log-done` (the chip Done). Made-up cards (`Scenes.hubCardsFake`, shaped as the real
model); the mock test reuses them. Text in the PNG is drawn by the browser in faces wider than the stand-in
measured, so text placed at another's end looks touching and a wrapped title can show a line short; the review
ruled these artefacts. Positions are what to judge.
