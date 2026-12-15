# Candle's own window as the quest and map screen: the plan (2026-11-19, evening)

The owner, 2026-11-19, after reading what replacing the game's quest panel would take:

> "I actually think that the zone first approach as long as it shows anything that can touch the zone you are
> viewing is great. Because the in your log but elsewhere section covers most of that. It can be broken down by
> zone too but minimizing only shows just that 1 line. I think track is good to keep. We can use it like blizzard
> uses it to show our areas/quest locations on the map."
>
> "As long as we get all functionality into candle we don't even need to replace the map/quest screen. We can
> just have the map and quest keybinds go to that screen when enabled. That way we don't have to worry about
> breaking up any elements."

**Nothing here is built.** This replaces, in `notes/overlay-plan.md`: the side panel (D1's host), the lines on the
game's rows and page (D2), and the idea of the same day of putting Candle in the game's quest panel slot. It is
the shape of the review's sections 6.1 to 6.3 (`notes/review-2026-11-19.md`), which the owner had set aside in
the morning. Every statement about the client below is from warcraft.wiki.gg or Blizzard's UI source unless it
says "seen": none of the key or track calls has been surveyed on Forever.

## 1. What is decided

| # | Decision | Whose words |
|---|---|---|
| 1 | Candle's own window is the quest and map screen. The game's map window is left whole: nothing of ours in its quest panel, nothing covered, nothing hidden. | owner |
| 2 | The map key and the quest log key open Candle's window **when the player has switched that on**. Off, the keys are the game's. | owner |
| 3 | The list stays zone first. "In your log" holds every held quest that has something to do on the map shown; the rest of the log is "In your log, elsewhere", grouped by zone, and folded it is one line. | owner |
| 4 | Candle has Track. A tracked quest is one whose places Candle shows on the map. | owner |
| 5 | No side panel on the game's map window. | owner, earlier the same day |
| 6 | **Share and Abandon are in Candle**, placed as the game places them on its own quest page: "I think share and abandon should be in similar spots as they would in the quest details part in the normal log. we can definitely include that here." | owner, later the same evening |
| 7 | **With nothing tracked the map shows only the quests that can be taken** (he sent a picture of the game's map with Candle's giver marks and nothing else): "With nothing tracked i'd expect it to look something similar to this where its just the open quests available as you aren't tracking any of your quests you have to do. Tracking should just be if it shows on the map/minimap for the objective areas/markers." | owner, same message |

| 8 | **Track is the game's own tracked state.** "oh yes lets use the games state of tracked. we dont need to follow its rules 100% on how that displays on the map/minimap but we will follow it mostly." | owner, after section 5's comparison |

Defaults taken here, each to be confirmed:
- Candle tracks nothing by itself (the game or another addon may, on accept: that is theirs). The arrow stays
  out. Accept and hand in stay out.
- A quest ready to hand in shows its "?" whether tracked or not; the quest whose page is open shows its places
  while it is open.
- The marks already built on the game's own map (M1, seen working) stay, behind their switch, and follow the
  same tracked rule.

## 2. What already exists

| Piece | State |
|---|---|
| The window: fog-free map, zone navigation, giver marks, the list, the quest box, search, zone picker (`Window.lua`, `CandleMap.lua`, `Panel.lua`, `QuestSheet.lua`, `State.lua`) | built, seen in game |
| "In your log" with quests of other zones that have something to do here (`hereFor`), "In your log, elsewhere" folded to one line by default (`View.lua`, `State.folded`) | built; the `hereFor` rule off-game only |
| Player arrow on Candle's map | built, not seen in game |
| Objective spots and turn-ins as marks, with hover text, pooled, kept the same size at every zoom (`WorldMarks.lua`) | built for the game's canvas only; seen in game |
| Candle's own key (`Bindings.xml`), Escape closes | built |
| Quest cap: `C_QuestLog.GetMaxNumQuestsCanAccept()` = 40 | seen (map probe) |

## 3. What the game's screen does that Candle's window does not

From `notes/feature-inventory.md` parts 3b and 3c, re-read against today's code.

**The quest log**

| Function | Today | Work | Size |
|---|---|---|---|
| Whole log with zone headers | zone's quests + one flat "elsewhere" | "elsewhere" grouped by zone, each group folding | small |
| "19 / 40" | no | in the list's count line | small |
| The quest's own description text | objective sentence only | read it for a log quest; **which call answers is not known** (the probe had no quest selected) | small, after a look |
| Failed, timers, money needed | failed is read, not shown; the others not read | show all three | small |
| Track / stop tracking; shift-click a row | no | section 5 | medium |
| Share, Abandon | no | decided: a row of buttons at the foot of the quest's page, as on the game's own | small each |
| Where the objectives are, on the map | not on Candle's own map | section 4, M1 | medium |
| Quest item button | no | needs a secure button; not planned | - |
| A quest opened from the game's tracker or a chat link | opens the game's window | left to the game (see risks) | - |

**The map**

| Function | Today | Work | Size |
|---|---|---|---|
| Zone, continent, world navigation; map art; level range | has | - | - |
| Fog | fog-free on purpose | stays | - |
| Player arrow | has | look in game | - |
| Party and raid members | no | `C_Map.GetPlayerMapPosition(map, "partyN")`, not surveyed | small |
| Corpse, spirit healers | no | `C_DeathInfo` calls, not surveyed | small |
| Flight masters | recorded, never drawn | draw from the data and the recorded known nodes | medium |
| Towns, dungeon entrances | entrances on an instance's map only | `C_AreaPoiInfo`, not surveyed; the client's `AreaPOI` table (372 rows) is in the workshop | medium |
| Zoom and pan | no | wheel zoom on a zone map, drag to pan | medium to large |
| Full screen | resizable window only | a maximise button | small |
| Coordinates | no (the game has none either) | cursor and character, in the status line | small |
| Which marks show | one chip | the layer menu M1 has on the game's map, in the window | small |
| Battleground flags, vignettes | no | not planned: Candle steps aside there (section 6) | - |
| **Other addons' marks** (RareScanner, ForeverDungeonJournal, the other quest addon) | never: they draw on the game's map only | cannot be built; the game's map stays one key press away | - |

## 4. The work items (as dispatched, 2026-11-19 late evening)

The owner: "If the plans for the next waves are fully built we can dispatch opus. if not please work on the plans
and dispatch opus on them. We can use as many opus agents right now to expedite work. After they are done do
reviewer agents." Items were re-cut so that **no two agents of a wave own the same file**; where one needs
something of another's, section 4.1 is the contract both build to.

Rules for every agent are those of `notes/overlay-plan.md` section 8: work only in the copy of the tree you are
given; touch only the files your item owns (ask in the hand-back note for anything else); never edit `PLAN.md`,
`CHANGELOG.md`, `CLAUDE.md` (hand lines back); no commit, no push, no copy to the game folder, no network fetch;
no `goto`, no `bit`; every game call behind `type()` and `pcall`; nothing written on a Blizzard table, no Blizzard
script replaced, `hooksecurefunc` / `HookScript` only; logic files make no game call; never state a game fact as
known: probe at run time, record what answered, fall back plainly; same-named quests through `Model.taggedName`;
no text placed beside another by an estimated width; patch scripts as files, never shell heredocs holding Lua;
`python tools/build.py --test` with `KOBOLD_DB=../kobold-db`, report the counts; a picture
scene for every visible change (`python tools/picture.py <scene>`, report clean); hand back a note in `notes/`
and the list of every file changed.

### 4.1 Contracts between the items

| Name | Made by | Read by | Meaning |
|---|---|---|---|
| `env.tracked` | QUEST (`Game.lua`) | LIST, MAPS, later MINI | `{ [questId] = true }` for held quests that are tracked; **`nil` = not known**, and every reader then behaves as before this wave (no mark on rows; every log quest's places show) |
| `env.trackSrc` | QUEST | debug lines | `"game"` or `"own"` |
| `NS.Game.track(questId, on) -> ok, why` | QUEST | LIST (shift-click), QUEST's own button | sets or clears tracking; called ONLY from a click handler; a reader calls it only when `type(NS.Game.track) == "function"` |
| `env.logCap` | QUEST | LIST | the most quests the log holds (a number), `nil` when the client does not say |
| `NS.QuestSheet.actions(parent, host) -> bar` | QUEST (`QuestSheet.lua`) | LIST (`Panel.lua`) | the row of buttons at the foot of the quest's page. `bar.frame` is a frame of ours under `parent`; `bar:paint(questId, env, width) -> height`, 0 when there is nothing to show (the frame is then hidden). `host.changed()` is called after an action. `Panel` makes it once when the function exists, fixes `bar.frame` to the bottom of the quest box (it does not scroll), and ends the scrolled sheet above it |
| `NS.toggleWindow()` (exists) | - | KEYS | opens or closes Candle's window |

### 4.2 Wave A (five agents side by side)

> **Built, reviewed and fixed 2026-11-19 (off-game only; nothing seen in game).** It is in the main tree: 41 test
> files pass, 21 pictures clean. What changed after review, and the contracts that grew, are in `PLAN.md`
> section 7 ("Wave A is in the main tree"); what to try in game is `notes/wave-a-in-game.md`.

**KEYS: the map and quest log keys** (section 6). Owns: new `KoboldsCandle/Keys.lua`, the `.toc` (one line;
restart needed), `WindowEntry.lua`, new `tests/lua/keys_mock.lua`, `tests/lua/toc_mock.lua`.
- Settings `keys = { quest = false, map = false }` through the typed readers; `/candle keys
  quest|map|both|off|status`.
- A plain hidden button of ours; an override binding per key of the game's two commands, set only out of combat:
  at login, on `UPDATE_BINDINGS`, when a switch changes, at `PLAYER_REGEN_ENABLED`. Cleared and given back in a
  battleground or arena (the game's map opens there).
- Shift + the same key bound to the game's own command when that combination has no action; `status` says
  whether it was taken.
- `status` prints: which of the calls exist, the keys found for each command, what is set, and why anything is
  not. This is the probe: nothing about these calls is known on Forever.
- Both keys open the window at the character's zone and the same key closes it.
- Done: the stand-in test (set, cleared, combat held back then applied, bindings changed, battleground, a missing
  call each, nothing called on a stand-in Blizzard frame).

**LIST: the log in the list.** Owns: `View.lua`, `Panel.lua`, `State.lua`, `tests/lua/view_test.lua`,
`state_test.lua`, the panel's part of `window_mock.lua`.
- "In your log, elsewhere" as groups by the zone the game lists each quest under (`row.zone` / the home zone's
  name), ready quests first in each; the section is still one line when folded and folded by default; each group
  folds by itself (`state.folded["elsewhere:" .. zoneKey]`); a click on a group's zone name goes to that zone.
- The count line: "19 / 40" from the held quests and `env.logCap` (just the number held when the cap is nil).
- A small mark on tracked rows (`env.tracked`); shift-click on a held quest's row calls `NS.Game.track`.
- The foot of the quest box for `NS.QuestSheet.actions` (4.1), tested with a stand-in bar.
- Done: tests for each; pictures `candle-elsewhere` (unfolded, three zones) and the quest box with a foot.

**QUEST: the quest page complete, and Track, Share, Abandon** (section 5). Owns: `Game.lua`, `Box.lua`,
`QuestSheet.lua`, `Chat.lua`, `tests/lua/game_mock.lua`, `box_test.lua`, `noauto_test.lua`, new
`tests/lua/actions_mock.lua`.
- The quest's own description text for a held quest: every reading call the client has is tried **without
  changing the game's selected quest**; the one that answered is recorded in `Game.probes`. Failed state shown;
  timers; money needed.
- `env.tracked`, `env.trackSrc`, `env.logCap`, `NS.Game.track` (4.1). Tracking reads the game's state and its
  change event; it sets it through the game's own function when the client has one
  (`QuestMapQuestOptions_TrackQuest`, seen in Blizzard's source only), else the `C_QuestLog` calls; **it reads the
  state back, and when nothing changed or the calls are missing it keeps a set of Candle's own per character**.
- `NS.QuestSheet.actions`: Abandon, Share, Track / Stop tracking, in the game's order, only for a held quest.
  Abandon = the game's own "are you sure" (the game's own function when present, else its popup); Candle never
  confirms for the player. Share greyed with the reason (not shareable, not in a party, in combat).
- `noauto_test.lua`: the names these need leave the blanket list and get a stricter check: each appears in
  `Game.lua` only, in one function, and that function is reached only from a click handler. Accept, complete,
  reward, select and super-track stay forbidden everywhere.
- `/candle quest status`: what the client answered for every call above.
- Done: `actions_mock.lua` (each button, each fall back, the read-back, combat, nothing happens without a click).

**MAPS: quest places on Candle's own map; the side panel retired.** Owns: `WorldMarks.lua`, `WorldMap.lua`,
`WorldPanel.lua` (deleted), `Window.lua`, `CandleMap.lua`, `Pins.lua`, the `.toc` (one line removed),
`tests/lua/world_mock.lua`, `world_stand.lua`, the window's part of `window_mock.lua`, `notes/worldmarks.md`.
- One model of what is drawn (givers, turn-ins, objective spots, thinned and capped) and two places to draw it:
  the game's canvas (as today) and Candle's own map in `Window.lua`.
- The tracked rule, on both: a held quest's objective spots and its in-progress turn-in mark show only when
  `env.tracked[id]`; a "?" for a quest ready to hand in always shows; the quest open in the quest box shows its
  places while open; `env.tracked == nil` draws as today.
- The layer menu (the candle button's) also in Candle's window; `/candle map debug` gains the tracked count and
  where it came from.
- `WorldPanel.lua`, `/candle panel`, its menu entry, its test and scene are removed; a click on a mark on the
  game's map opens Candle's window at that giver or quest.
- Done: `world_mock` for both hosts from the same model; scenes `candle-places` (two tracked quests of four) and
  `world-marks` again.

**TIPS: "needed for" in tooltips** (overlay-plan T2; the map probe showed a creature's id is readable on
mouseover and the tooltip processor has the types Unit, Item, Object, Quest). Owns: new `KoboldsCandle/Tips.lua`,
the `.toc` (one line), new `tests/lua/tips_mock.lua`.
- Through `TooltipDataProcessor`, post calls only: on an item "Needed for <quest> 3 / 10" and "Starts <quest>";
  on a mob or object the same when its id can be read from the tooltip's own data or the unit's GUID; nothing
  when it cannot. At most four lines, Candle's colour, held quests first.
- `/candle tips on|off|status`; on by default; `status` names what the client answered.
- Nothing per frame: an index from item / creature / object id to the held quests' objectives, rebuilt when the
  log changes.

### 4.2b The owner's look at the window in game (2026-11-19): list and marks

His notes, with a screenshot of Candle's window on Thousand Needles (eight held quests, all tracked):
"active escort quest path/progress", "Quests to turn in are grouped by turn in location (person/item)", "Update in
progress to show objective", "Quests to pick up are sorts by area then quest giver", "Cant see dead body on map",
and: "The dots are not that descriptive for the quest objectives when multiple are out. the ... should just be a
grey ? like when you cant turn a quest in".

Two agents, no file shared. Contracts between them:

| Name | Made by | Read by | Meaning |
|---|---|---|---|
| `NS.Marks.colourOf(questId, env, zoneKey) -> { r, g, b }` or nil | MARKS2 | LIST2 | the colour that quest's places are drawn in on that zone's map; nil when it has none drawn there. Colours are handed out in order to the quests that have places on the map shown, so quests on one map share a colour only past the palette's size |
| `state:setHover(questId or false)`, field `state.hover`, scope `hover` | LIST2 (`State.lua`) | both | the quest under the mouse, on a row or on a spot. A listener that hears only `hover` must not rebuild rows or the marks model: the panel lights that row, the window rings that quest's places |
| `spot.kind` = "kill", "loot", "object", "talk", "go" | MARKS2 | the legend | what the player does at that place |

**LIST2: the list reads like a quest log.** Owns `View.lua`, `Panel.lua`, `State.lua`, `view_test.lua`,
`state_test.lua`, the list's block of `window_mock.lua`, `notes/view.md`.
- "In your log": quests ready to hand in come first, **grouped by where they are handed in** (the person or the
  object), a small header per place with its count; under it a row no longer repeats "turn in to ...".
- A quest in progress says **what is left to do** on its second line ("0 / 10 Highperch Wyvern Egg", "+2 more"),
  not who takes it.
- "You can take": **by area, then quest giver**: a small header per area (the hub's name), the nearest area first
  when the character is on the map shown; inside, by giver then level; trivial quests last, as now.
- A tracked row's strip takes its places' colour (`Marks.colourOf`); gold when it has none on this map.
- `state:setHover`; a row lit when `state.hover` is its quest.

**MARKS2: places that say what they are.** Owns `Marks.lua`, `WorldMarks.lua`, `Window.lua`, `Skin.lua`, the art,
`world_mock.lua`, the map's block of `window_mock.lua`, `notes/worldmarks.md`.
- The mark for a quest in progress is **a grey "?"**, as the game shows over a person whose quest is not finished
  (rows, both maps, the key under the map). It replaces the three dots.
- An objective place is no longer a bare dot: a small badge in its quest's colour with a sign for its kind
  (kill, loot, use an object, talk, go there), large enough to read, still thinned and capped. The key under the
  map names the kinds. Hovering a row rings that quest's places; hovering a place lights its row.
- **The corpse**: when the character is dead, its body on Candle's map (`C_DeathInfo.GetCorpseMapPosition`, API
  documentation only), with a line in `/candle map debug` saying what the client answered.

**Not in this batch: the escort's path.** The shipped data knows only that a quest is an escort (from its text);
it holds no path. Needs a data step in the workshop first (whether the source data has the escorted person's
route for these quests is not checked yet), then a line on both maps.

### 4.3 The code review on the side

Three Fable readers, read-only, on the main tree while wave A is built: (1) the game's map layer (`WorldMap.lua`,
`WorldMarks.lua`, `Pins.lua`, the map probe in `Survey.lua`), (2) the window's split (`State.lua`, `Panel.lua`,
`QuestSheet.lua`, `Window.lua`, `WindowEntry.lua`), (3) the logic fixes (`View`, `Rules`, `Game`, `Model`, `Box`,
`Where`). The base they compare with is `_agents/overlay/base` (the tree the morning's review read). Findings
that touch a file a wave A agent owns are applied after the merge.

### 4.4 Wave B (after wave A is merged and reviewed; each brief gets its last details then)

- **MINI: minimap marks** (overlay-plan T1; the probe showed the minimap's zoom, the character's world position
  and facing all answer). New `MiniMarks.lua`: giver marks and tracked quests' places within the minimap's
  range, from MAPS's model; at most 5 refreshes a second while moving; no library.
- **PEOPLE: people and places on Candle's map.** New file drawing through MAPS's host: party and raid members,
  corpse, spirit healers, flight masters (from the data and the recorded known nodes), towns and dungeon
  entrances. Each layer probed and left out plainly when the client does not answer.
  **The owner asked for these on 2026-11-20** ("I cant see allies or my dead body on the map so it doesn't
  currently function 100% as the game map"): party and raid members first. The body is already built
  (`Window.corpse`, 4.2b) and did not show for him: its `/candle map debug` line, typed while dead, says what
  the client answered, and is the first thing to read.
- **DUNGEON: the dungeon's map in a dungeon** (owner, 2026-11-20: "I can't see the dungeon map in dungeons").
  Today Candle shows an empty state with the entrance for an instance. Needs first: which instance maps the
  client has (`C_Map.GetBestMapForUnit` inside, the map's art layers), all floors, a floor picker. Probe in a
  dungeon before the brief is written.
- **DUNGEON+: the character's own position on a dungeon map** (owner, same day: "an enhancement", the game does
  not show it). Not known whether the client gives a position inside an instance at all
  (`C_Map.GetPlayerMapPosition`, `UnitPosition`): if both answer nothing there, this cannot be built. One probe
  line inside a dungeon settles it.
- **Added 2026-11-20 at the owner's word ("add those to B"), three gaps in what wave A built:**
  - **WAYBACK: a way to the game's map while the map key is Candle's.** Shift + M is the game's
    `TOGGLEBATTLEFIELDMINIMAP` on his client, so there is none. `Keys.lua`: try the other modifiers in turn (Ctrl,
    Alt) and say which was taken; and a "Game's map" button in Candle's window (whether an addon button may open
    the game's map window in and out of combat is not known: probe, and leave it out plainly if refused).
  - **OBJECTS: tooltip lines for chests, plants and other objects.** The Object post call registers but gives no
    id (0 from the data, 0 from a GUID, 81 not readable over two sessions). `Tips.lua` / `TipIndex.lua`: record
    what an object tooltip does carry (its fields, its first line), then match by the object's NAME against the
    held quests' objects (10 in his index), with the data's names; a name shared by a non-quest object gets the
    line too, which is accepted.
  - **TIPSTAT: why no line was ever added.** 3,624 tooltips over two sessions, 0 lines, 0 errors, with 32 items
    and 76 creatures indexed. The status must say how many ids seen were in the index, how many of those had
    nothing left to do, and the last three ids seen with what the index answered; then the cause is fixed if it
    is one of ours. Same owner as OBJECTS (one agent, both files).
**Dispatched 2026-11-20 (owner: "Yes, dispatch B"): six Opus builders**, each in its own copy under
`WowMerch/_agents/b/<name>/kebolds-candle` (`base` is the tree as it stood and the restore point; `RULES.md` there
holds the rules and the contracts; `merge.py` merges three-way). MAPWIN (`Window.lua`, `CandleMap.lua`,
`State.lua`: zoom, pan, full screen, coordinates, the layer host `Win.mapLayer`, the "Game's map" button, the
dungeon map on open), PEOPLE (new `People.lua`), MINI (new `MiniMarks.lua`), DUNGEON (new `Dungeon.lua`: the
probe and `Dungeon.here()`), WAYBACK (`Keys.lua`, `WorldMap.lua`), TIPS (`Tips.lua`, `TipIndex.lua`: OBJECTS and
TIPSTAT). After them: merge, tests, reviewers, fixes, `notes/wave-b-in-game.md`.

- **ZOOM: wheel zoom, drag to pan, full screen, coordinates** in `CandleMap.lua` and the window's status line.
  Needs a short design first: how marks keep their size, what the wheel does over the list.

The window's own look and depth (overlay-plan V1 to V9) is wave C, and what had no stage is stage D: both in
`notes/wave-c-d-plan.md` (2026-11-20).

## 5. Track

**Decided (decision 8): the game's own tracked state**, the right-hand column below. Tracking decides whether a
held quest's objective places and markers show on the map and the minimap; with nothing tracked only the quests
that can be taken show. How Candle draws a tracked quest is Candle's own choice, close to the game's but not
bound to it.

What follows from it:
- Pressing Track in Candle puts the quest in the game's tracker on screen too, and taking it out there takes its
  places off Candle's map.
- If the game (or another addon) tracks a quest by itself when it is accepted, its places appear on Candle's map
  without a press. Whether Forever does is not known; `/candle map debug` should say how many quests are tracked.
- If the client refuses the call from an addon, or it is missing, T1 falls back to a set of Candle's own (the
  left-hand column) and the button's tooltip says the game's tracker is not changed. T1's first look in game is
  the probe: does the call exist, does it work from a click, in and out of combat, is there a cap.

| | Candle's own (the fall back) | **The game's tracked state (decided)** |
|---|---|---|
| What pressing Track does | adds the quest to a list Candle saves per character | sets the game's own flag for the quest |
| Candle's map and minimap | show that quest's places | the same |
| The game's tracker on screen (the quest list beside the minimap), and the other quest addon's tracker | not changed | the quest appears there; taking it off there takes its places off Candle's map too |
| Things that track by themselves (the game's or another addon's "track on accept", if on) | do not reach Candle: the map stays as he left it | fill Candle's map without a press |
| A cap on tracked quests, if Forever has one | none | the game's |
| Game call needed | none; nothing about it can be refused | `C_QuestLog.AddQuestWatch` / `RemoveQuestWatch`, read with `GetQuestWatchType` and `QUEST_WATCH_LIST_CHANGED` (wiki, listed for 1.60.1, marked "allowed when untainted"; never tried on Forever) |
| The hard rule | Candle changes nothing in the game | the exception written into `CLAUDE.md` |

Not known on Forever, for either: whether the game tracks a quest when it is accepted; whether there is a cap;
which tracker frame the client has; what the game's own map draws for a tracked quest (its own quest spots
answered for 8 quests in Ashenvale in the map probe).

Either way:
- Where: Track / Stop tracking in the row of buttons at the foot of the quest's page, beside Share and Abandon;
  shift-click on a row; a small mark on tracked rows. Only a held quest can be tracked. A quest handed in or
  abandoned leaves the set.
- Tracked: its objective spots in the quest's colour and its turn-in mark while in progress, on Candle's map, on
  the game's map (M1's marks) and on the minimap when those marks are built.
- Not tracked: nothing of it on the map, except its "?" once it is ready to hand in, and its places while its
  page is open.

## 6. The keys

- A plain button of ours, never shown. For each key the player has on the game's "toggle world map" and "toggle
  quest log" commands (`GetBindingKey("TOGGLEWORLDMAP")`, `("TOGGLEQUESTLOG")`), an override binding of ours
  that clicks it: `SetOverrideBindingClick(ourFrame, false, key, buttonName, "map" | "quest")`. The player's own
  saved bindings are not changed; `ClearOverrideBindings(ourFrame)` gives the keys back at once.
- Both keys open the one window fresh: the character's zone, the list, no quest open, no filter (the owner,
  2026-11-19, after his look: "if you close the map and open it back up no matter where you ended you should
  start back in your current zone. It shouldn't auto have a quest open"). The same key closes it.
- Set only out of combat (the call is refused in combat): at login, when bindings change, when a switch
  changes, and again when combat ends. Candle's window is not a protected frame, so it opens and closes in
  combat once the binding is set.
- **Steps aside** where Candle has no map for the place the character is (a battleground, an instance without a
  map): the override is cleared on arrival and set again on leaving, so the key opens the game's map there.
- **The way to the game's map** while the keys are on: Shift with the same key, bound by an override to the
  game's own command, if that combination is free on the player's client; the game's micro button; `/candle keys
  off`. Candle calls nothing of the game's to open its window.
- Writes no field on a Blizzard table, replaces no script, registers nowhere in the game's panel manager.
- Not known on Forever, and what K1's `status` answers: that the four calls exist; the binding names; that an
  override on a key that already has a game command wins; whether EllesmereUI or another addon sets overrides of
  its own on those keys; what the key does in controller mode.

## 7. Risks and questions

| Risk | Way back |
|---|---|
| The override cannot be set, or another addon takes the key back | Candle's own key stays; the switches say why they are off |
| Marks of other addons are not on Candle's map | Shift + key; the per-key switches (quest key on Candle, map key on the game) |
| A quest clicked in the game's tracker, a chat link, the micro button open the game's window | left alone: hiding their window is a call into the game's frames |
| The game refuses tracking from an addon | Candle's own tracked list |
| The player misses zoom, party dots or the corpse before wave 3 | the map key's switch stays off until then; the quest key alone is useful from wave 1 |

For the owner:
1. ~~Share and Abandon in Candle?~~ Yes (decision 6).
2. ~~Track: Candle's own set, or the game's tracked state?~~ The game's (decision 8).
3. ~~With nothing tracked?~~ Only the quests that can be taken (decision 7). Still to confirm: the "?" of a
   quest ready to hand in always shows; the open quest's places show while it is open.
4. The marks on the game's own map stay on, or go off once the keys are Candle's?
