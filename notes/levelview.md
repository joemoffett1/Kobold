# At my level (`KoboldsCandle/LevelView.lua`, wave C, LEVEL; 2026-11-21; off-game only, NOT seen in game)

**M1-055 (2026-12-13):** `/candle level status` was removed; `LV.statusLines()` stays for the tests.

Where there is something for this character to do now. It brings back the old Now page's "At your level" list
(`notes/standard-window.md` 2) as a view of Candle's window. It only shows: a click opens a zone or a quest in
Candle's window; nothing here accepts, tracks, shares or hands in anything.

## What it shows

- A head: "At my level", then "Level 36 · 22 zones with something for you" ("counting ... 41%" while the walk runs;
  "· N dungeons hidden" with the chip on). Chips: **My level ±3** (default) / **Everything I can take**, and
  **Hide dungeons**. Column heads: Zone, Near you (Can take on Everything), In log, Ready, Done.
- One row a zone: a fold sign, the zone's name, then dim its kind when it is not a plain zone ("Dungeon", "Raid",
  "unconfirmed dungeon" / "unconfirmed raid" from `Model.unconfirmed`, "not a place" for a category such as a class
  or an event) and its level range ("levels 33 to 42": `Model.levelRange`, the 10th to 90th percentile of the zone's
  quest levels); then the counts: quests you can take (near your level, or all on Everything), quests held whose
  home is that zone, of those ready to hand in, done / total (`Counts.zone`; "-" while counting) and a small bar of
  done / total drawn with the kit's rects.
- Groups: continents (by the game's map parent, `Model.zoneList`'s group), then **Other** (categories, and zones the
  game gives no continent: Forever's new ones on the stand-in), then **Dungeons and raids** last (dungeons, raids,
  battlegrounds as the data files them, and the unconfirmed ones).
- A zone unfolds in place (the fold sign) to at most six of the quests it counted: ready first, then the rest of
  the log, then the ones you can take (near ones only on My level), each nearest your level first; "[36] Name" in
  the quest's colour (`Rules.colour`), names through `Model.taggedName`, the state at the right (ready / in log /
  can take). More than six: "and N more: show the zone".
- Zones with nothing to take (on the chip in use) and nothing in the log are left out; the last line "N more zones
  have nothing for you now" unfolds them (dim rows, no fold sign), ordered by the same rule.
- Clicks: a zone row -> `NS.Window.openZone(zoneKey)`; a quest line -> `NS.Window.openQuest(id)`; "and N more" ->
  the zone. Without those contracts: `NS.Window.setZone` / `NS.Window.open` after `toggle(true)`. Every click of
  ours goes through pcall and `NS.caught`. The list scrolls with the wheel (a thin bar of ours, clips its rows).

## The order (pinned by `tests/lua/level_mock.lua` for a level 36 Horde character)

1. Takeable quests within 3 levels of the character's ("near"), most first. Takeable = `Now.atLevel`'s rule:
   state open, not grey (`Rules.isGrey`; when the game gives no grey answer nothing is grey), not hidden by the
   player (mark "ignore"). Near = |quest level − character level| ≤ 3; a scaling quest (level below 0) is near;
   a level of 0 or none is not.
2. The zone's level range closest to the character's level: 0 when the level is inside it, else the levels to its
   nearer end.
3. Takeable quests in all, most first. 4. Quests in the log there, most first. 5. Name. 6. Zone key.

The same rule orders "Everything I can take" (so the zones at your level still come first there). Groups come in
the order of their best zone, except Other and then Dungeons and raids, always last. For the stand-in level 36
Undead with the real data: Desolace (17 near, 2 held, 1 ready) first, then Stranglethorn Vale (12), Undercity (11);
Kalimdor is the first group.

## How it is worked out

- `Now.atLevel(env, start, budget, acc, { hideIgnored = true })` is stepped 400 (zone, quest) pairs a frame
  (`LevelView.BUDGET`; 5,543 pairs: 14 frames), through `NS.after(0)`, else an OnUpdate of a frame of ours, else
  all at once. **Only while the view is shown**; hidden half way it stops and goes on when shown. Rows fill in as
  each slice lands (from the partial `acc.byZone`); the "N more zones" line waits for the whole walk.
- It counts again when the character's level, log or done set changes (also its side and the number of hidden
  quests): the game's events `PLAYER_LEVEL_UP`, `QUEST_LOG_UPDATE`, `QUEST_ACCEPTED`, `QUEST_TURNED_IN`,
  `QUEST_REMOVED`, `PLAYER_ENTERING_WORLD` ask for a check a frame later; the check compares `NS.envVersion()` and
  then a signature of those fields, so a `QUEST_LOG_UPDATE` that changed nothing counts nothing. While hidden an
  event only marks the view out of date; the next show counts again. No poll.
- done / total is `Counts.zone(key)` for the rows drawn (it queues those zones first); `Counts.onChange` repaints.
- `/candle level`: shows the view when the shell hosts it (`NS.Window.state:setView("level")`), else prints the
  rows in chat; `/candle level print [all]` always prints; `/candle level status`: registered or why not, the
  walk (pairs, slices, most a slice, ms of work, start to end, which run and why), rows / left out / groups, what
  `Counts` had ready for the rows, how a click goes places, the timer and any refused event.

## After the review (2026-11-21, `notes/review-wave-c.md` V3, V9, V14, V15; off-game tests only)

- **A recount keeps what is shown** (V3): the last whole walk and its env are held (`W.held`) until the new walk is
  whole: the rows, their order, the "N more zones" line and the scroll place stay; the head says "(updating ...)".
- **The signature** (V14) adds every mark (not only "ignore"), reputation, skills and the done ids' sum. A check
  mid-walk that changes no quest keeps the walk's env (`W.envNext`, taken when the walk is whole).
- **Names** (V15): quest lines through `NS.Names.questTagged`, zone names through `NS.Names.zone`, when Names is there.
- **The other faction** (V9): `LV.OTHER_SIDE = false`: left out of what can be taken (they are "never" for this
  character anyway) and the head says "the other faction's quests left out".

## Choices made

- **The chips are session state, not saved.** Nothing else in the window keeps a per-view filter yet, and the
  owner has not said he wants them kept; a typed reader is a one-line change (`rdEnum` / `rdBool` on
  `settings().level`) once he does.
- "In log" counts every held quest of the zone, ready ones included; "Ready" is the part ready to hand in. A held
  quest's zone is its home (`q.home`); a held quest the data does not know is counted in the status only.
- Categories (class, profession, events, "No zone recorded") are listed under Other, before Dungeons and raids:
  they are not places, but their quests can be taken now.
- Hidden quests (mark "ignore") are left out of what can be taken.

## Not known, to see in game

- The shell's view host does not exist in this copy: `NS.Window.view` is today a TABLE (what the paints drew, with
  an `__index` metatable), so `LevelView.register()` finds no function and registers nothing (status says why).
  When SHELL makes it a function (or a callable table), it registers at load or at start-up.
- Sizes (row 24, group 26, quest line 20, columns 56 / 66, bar 54 x 6, head 82) are guesses; the owner's wider
  font may cut long zone names before the counts (they are anchored to the count column, so they cut, never run
  over).
- Continents come from `C_Map` parents; Forever's new zones (Riverglades, Zephras Isle, Shen'dralas) fall under
  Other in the stand-in because it knows no parent for them.
- The stand-in answers no grey quests, so the pictures list low zones on "Everything I can take" that the game would
  call grey.
