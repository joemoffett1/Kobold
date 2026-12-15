# The map probe (`/candle survey map`, overlay plan stage 0, work item P0), 2026-11-19

**REMOVED by M1-055 (2026-12-13):** the map probe went with `Survey.lua`; its saved record (`collect.survey.map`) is dropped at load. This note stays as the record.

Built in `_agents/overlay/probe/kebolds-candle`; **nothing seen in game**, off-game tests only. No new `.toc` file:
it is a section of `Survey.lua`, so `/reload` is enough. It only looks (see "What it touches").

```
/candle survey map          arm for this session (or, armed: look again and print what is recorded)
/candle survey map status   what is recorded so far (counts per P1..P9, blocked events in red)
/candle survey map off      hide the test squares and the box, stop listening; the record stays
/candle survey              the usual survey; its summary ends with the same map probe lines and keeps the record
```

Saved under `KoboldsCandleDB.collect.survey.map` (`v = 1`, `at`, `day`, `build`). A `/candle survey` run rewrites
`collect.survey` whole but carries `map` over. Arming in a new session (after a `/reload`) starts a fresh record; the
status of an older one says "recorded in an earlier session".

| Part | When | What is recorded | Cap |
|---|---|---|---|
| P1 frames | arming, the map loading, every new window size (after 0.3 s) | per size (`"1024x768"`, `"1920x1080 full"`): `QuestMapFrame` then `WorldMapFrame`, two levels of children. A frame reached by a string key: path, type, name, width, height, shown, strata, level, number of children, key. A child with no key (from `GetChildren`): path `Parent#i`, type, size only. A key pointing at a frame seen already: `{ path, same }`. A key pointing at a frame that is not a child: one line, `elsewhere = true`, not walked. Our own frames are left out. | 4 sizes; 100 lines for `QuestMapFrame`, 200 in all; 60 unnamed children a frame |
| P2 canvas | arming, then once a show, zoom, map or size change has settled (0.3 s) | which of `GetCanvas`, `GetCanvasScale`, `GetCanvasZoomPercent`, `OnCanvasScaleChanged`, `OnMapChanged`, `GetMapID`, `IsMaximized`, `AddDataProvider` exist; per sample canvas width, height, scale, effective scale, canvas scale, zoom percent, map id, maximized, window width and height | 30 samples |
| P3 marks | map shown, map change, zoom change, size change (at once, and again when settled) | three 14 px orange squares of ours on the canvas: Y at `C_Map.GetPlayerMapPosition(<map shown>, "player")`, C at the centre, K at (10, 10) canvas px; sized 14 / canvas scale so they stay 14 px on screen; level canvas + 100; mouse off. Y is hidden on a map without the character. An empty 200 x 300 box of ours, a child of `WorldMapFrame`, its top left on the window's top right (2 px out). Recorded: times placed, the last placement (map, canvas size, scale, square size, Y's map position and canvas px), a list of placements | 30 placements |
| blocked | while armed | `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`: both values, `InCombatLockdown()` (or "missing"), wall clock, `GetTime`; said at once in chat, in red (first 5). Also how many times combat began (`PLAYER_REGEN_DISABLED`) | 20 |
| P4 | arming (shown map, character's map), each map shown | `C_QuestLog.GetQuestsOnMap(map)`: count, the first entry's keys (`"k=type"`), first 10 quest ids | 10 maps |
| P5 | arming | which of `SetMouseClickEnabled`, `SetMouseMotionEnabled`, `SetPassThroughButtons`, `EnableMouse`, `IsMouseClickEnabled`, `IsMouseMotionEnabled`, `SetPropagateMouseClicks`, `SetPropagateMouseMotion` a frame of ours has (none is called: `SetPassThroughButtons` may be restricted) | |
| P6 | while armed (`PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`) | the first five distinct non-player GUIDs as text with the unit; a player GUID only as the word "Player" (count, 3 entries); `Enum.TooltipDataType` names, `TooltipDataProcessor` and its `AddTooltipPostCall` types | 5 / 3 / 60 names |
| P7 | arming | `Minimap` getters (`GetZoom`, `GetZoomLevels`, sizes, scales), `GetPlayerFacing`, `C_CVar.GetCVar("rotateMinimap")`, `GetCVar("rotateMinimap")`, `UnitPosition("player")`, `C_Map.GetWorldPosFromMapPos(map, <player map position>)` | |
| P8 | arming, map shown, a settled `QUEST_LOG_UPDATE` (1 s) that changed the counts | log walks: entries, quests (both returns of `GetNumQuestLogEntries`), quests walked, headers, folded headers; `GetMaxNumQuestsCanAccept` / `GetMaxNumQuests`; `GetSelectedQuest`; `GetQuestLogQuestText(<its log index>)` lengths only; completed quests the data calls repeatable (count, first 5) | 10 walks |
| P9 | arming | loaded addon names (`C_AddOns` or the old globals), the number installed | 100 names |

## What it touches

On the game's frames only getters (inside `pcall`), `HookScript` (`WorldMapFrame` `OnShow`, `OnSizeChanged`) and
`hooksecurefunc` (`WorldMapFrame.OnMapChanged`, `OnCanvasScaleChanged`), once a session. Its own frames: the three
squares (children of the canvas), the box (child of `WorldMapFrame`), one event frame, one probe frame for P5. The
frame walk reads keys with `pairs()` inside `pcall`, calls nothing while iterating, takes only string keys whose
value is a table with a `GetObjectType` function, guards every call, never walks a frame twice. The events are
registered on arming and unregistered by `off`. No player name or player GUID is saved.

## Tests

`tests/lua/survey_map_mock.lua` (459 checks): strict stand-ins for `WorldMapFrame` (border, scroll container, canvas
with a pin frame three levels down, nav bar, a texture, an unnamed child, a key back to the owner, a key to a frame
elsewhere, a table whose calls raise), `QuestMapFrame` and `Minimap`. Any mutating method called on them outside the
test's own "game" steps is a failure, a key written on them is a failure, and their tables are compared key by key
with a copy taken before the addon loaded. Covers: arming, every P line's shape, placement at three zooms, a map
without the character, windowed and full size, blocked events in and out of combat and the cap, GUIDs and the
"Player" rule, a folded header, status, look again, `/candle survey` keeping the record, off, `/reload`, the
200-line cap, the canvas calls missing, the map loading late, and everything missing (twice, the second time also
without `CreateFrame` and `C_Timer`).

## Assumptions (none seen on Forever)

1. `WorldMapFrame:GetCanvasScale()` is the canvas's zoom scale, so 14 / it is 14 px on screen; without it the
   canvas's own `GetScale()`.
2. `OnMapChanged` and `OnCanvasScaleChanged` are methods on `WorldMapFrame` that the game calls on a map change and
   on every zoom step (a hook needs them to be on the frame); `OnSizeChanged` fires on windowed / full size.
3. `C_Map.GetPlayerMapPosition(map, "player")` answers nil (or 0, 0) on a map the character is not on.
4. `ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN` carry (addon name, function); `PLAYER_TARGET_CHANGED` and
   `UPDATE_MOUSEOVER_UNIT` exist (a refused event is recorded with its error).
5. `GetQuestLogQuestText` takes a log index (it is called without one when no quest is selected).
6. `C_QuestLog.GetQuestsOnMap` entries are tables with `questID`; `C_Map.GetWorldPosFromMapPos` accepts the vector
   `GetPlayerMapPosition` returns.
7. A real frame's table holds its children under string keys (Blizzard's `parentKey`); keys holding frames that are
   not children (back references) are not walked.

---

# Probes by id and the wider quest sweep (work items G1 and G2, game side), 2026-11-17

Agent D of wave 1 (`notes/work-plan.md`). Built in `_agents\D\kebolds-candle`; **nothing here has been seen in
game**, every test is off-game. Nothing committed, nothing copied into the game's folder.

The owner's rule this serves: "When data is from the game its never wrong", so everything the game can be asked
for by id is asked, including what only confirms what Candle already ships.

## Files

| File | Change |
|---|---|
| `KoboldsCandle/Survey.lua` | `/candle survey` also probes items, spells, factions, currencies, NPC names and maps **by id** (one new section, "Probes by id"). 33 more names in `Survey.NAMES`, 3 more events in `Survey.EVENTS`. The survey now ends when the quests AND the probes are done (still at most 10 s). |
| `KoboldsCandle/Mine.lua` | `/candle mine more`: a second sweep over the client's quest ids Candle does not ship, saved apart (`collect.minedMore`, `collect.mineMore`). The first sweep is unchanged; the shared code takes the sweep's kind. `/candle mine status` reports both. |
| `KoboldsCandle/MineIds.lua` | **New, generated** by `tools/make_mine_ids.py`: the 1,712 ids, 6,048 bytes. **A new `.toc` file: the game must be restarted.** |
| `tools/make_mine_ids.py` | New. `python tools/make_mine_ids.py [QuestV2.csv] [--shipped tools/out/shipped.json] [--out KoboldsCandle/MineIds.lua]`. Default CSV `sources/dbc/QuestV2.csv`. Not wired into `tools/build.py` (not mine); run it after the data is rebuilt or the client's tables are fetched again. |
| `tests/lua/survey_mock.lua` | Stand-ins for every probed call (inside the test, not in `client.lua`) and the new checks: 558 -> 927 checks. |
| `tests/lua/mine_mock.lua` | The second sweep: 17,189 -> 17,780 checks. |
| `tests/py/test_mine_ids.py` | New: the generator on a made-up CSV, a snapshot, and the committed `MineIds.lua` against `tools/out/shipped.json`. 15 checks. |

## `/candle survey` now

Everything it did before, plus six probes. Every call is looked up by name, checked with `type()` and run in
`pcall`; a missing call is saved as `{ missing = true }`, an error as `{ ok = false, err }`, returns as
`{ ok = true, n, [1..n] }` (as the survey has always packed them). **None of the calls below is named in
PLAN.md 2.3: they are what is TRIED, not what exists.**

1. **Items by id** (11 on the shipped data; the stand-in gives the same 11): picked by plain criteria from the
   quests in id order: 4 quest rewards, 4 rewards with an id from 200,000 (Forever's own items), 2 objective
   items, 1 reward of a level 60 quest of the other faction ("unseen", so most likely not in the client's cache).
   On the shipped data, for both sides: 6076, 60, 3070, 4604 (rewards), 276695, 287059, 270006, 250947 (new),
   182, 8593 (objectives), 17759 (unseen; for a Horde character the quest is 211, for an Alliance one 105).
   Per item: before any request `C_Item.IsItemDataCachedByID`, `C_Item.GetItemInfo`, `GetItemInfo`; then
   `C_Item.RequestLoadItemDataByID`; then Blizzard's `Item:CreateFromItemID(id)` with `:IsItemDataCached()` and
   `:ContinueOnItemLoad(fn)`; the time of every signal that the data came (`ITEM_DATA_LOAD_RESULT`,
   `GET_ITEM_INFO_RECEIVED`, the `ContinueOnItemLoad` callback, or a look every 0.5 s); once loaded, all of
   `C_Item.IsItemDataCachedByID`, `C_Item.GetItemInfo`, `GetItemInfo`, `C_Item.GetItemInfoInstant`,
   `GetItemInfoInstant`, `C_Item.GetItemNameByID`, `C_Item.GetItemQualityByID`, `C_Item.GetItemIconByID`,
   `C_Item.GetDetailedItemLevelInfo`, `C_Item.GetItemMaxStackSizeByID`, `C_Item.GetItemSpell`,
   `C_TooltipInfo.GetItemByID`, every return kept. An item still not loaded at 10 s is read as it stands
   (`loaded = false`).
2. **Spells by id** (12): the five Legacy talents of PLAN.md 7 (1225451, 1225456, 1225457, 1225459, 1225485), two
   spell ids the data's newest quests name in QuestieDB's `spell` field (sign dropped; 1230656 and 1230643 on the
   shipped data, quests 98287 and 98286; what that field means is not recorded here), then **guesses** from the
   original game (Smelt Copper 2657, Linen Bandage 3275, Minor Healing Potion 2330, Rough Copper Bomb 3923, Rough
   Sharpening Stone 2660, Disenchant 13262) until there are 12 (on the shipped data: the first five). Before:
   `C_Spell.GetSpellInfo`, `GetSpellInfo`, `C_Spell.IsSpellDataCached`; then `C_Spell.RequestLoadSpellData` and
   the `SPELL_DATA_LOAD_RESULT` time; 2 s later all of `C_Spell.GetSpellInfo`, `GetSpellInfo`,
   `C_Spell.GetSpellName`, `C_Spell.GetSpellTexture`, `GetSpellTexture`, `C_Spell.GetSpellCooldown`,
   `GetSpellCooldown`, `C_Spell.GetSpellDescription`, `GetSpellDescription`, `C_Spell.DoesSpellExist`,
   `C_Spell.IsSpellDataCached`, `C_Spell.GetSpellLink`, `GetSpellLink`, `IsSpellKnown`, `IsPlayerSpell`,
   `C_TooltipInfo.GetSpellByID`. Nothing is cast.
3. **Factions by id**: the first 6 factions of the data's reputation rewards (81, 72, 68, 369, 47, 76 on the
   shipped data), `C_Reputation.GetFactionDataByID` and `GetFactionInfoByID`, with our name beside.
   **Currencies**: 3402 (Merchant's Favor, PLAN.md 7), 1792 and 515 (both appear as `currencyrewards` in
   Wowhead's Forever quest list rows under `wowhead/lists`: 187 and 288 rows; what they are is not recorded),
   through `C_CurrencyInfo.GetCurrencyInfo`, `GetCurrencyInfo`, `C_CurrencyInfo.GetCurrencyLink`,
   `C_CurrencyInfo.GetBasicCurrencyInfo`.
4. **An NPC's name by id** (exploratory; nothing relies on it): 6 NPCs (2 quest givers standing on the
   character's map, 2 elsewhere, 1 objective monster, the highest giver id seen; on the shipped data at Undercity
   5204, 7683, 288, 823, 6, 271481). For each, the unit hyperlink `unit:Creature-0-0-0-0-<id>-0000000000` through
   `C_TooltipInfo.GetHyperlink` and through a tooltip of our own (`KoboldsCandleSurveyTip`, `GameTooltipTemplate`,
   `SetHyperlink`, its first left line), at once and again 2 s later.
5. **Maps by id**: every map id the data names (each zone's map and entrance map, and the maps of the reveal
   table `NS.DataMaps`): 86 on the shipped data, asked in steps of 40 through `C_Map.GetMapInfo`; saved as name,
   parent, type and flags beside our name.
6. Three more events are tried: `ITEM_DATA_LOAD_RESULT`, `GET_ITEM_INFO_RECEIVED`, `SPELL_DATA_LOAD_RESULT`
   (the events line of the summary says whether the client accepted them).

The summary gains five lines (items; spells; factions and currencies; NPC names; maps), each in numbers, for
example `items by id: 11 asked (4 reward, 4 new, 2 objective, 1 unseen); 1 already there, 11 loaded (slowest
0.2 s; signals: ITEM_DATA_LOAD_RESULT 10, ...); a name for 11 (10 equal to ours), a sell price (11th value) for
11.` The checklist gains item 4: nothing to look at for these; item 5 is the old "/reload and send the file".
On the shipped data the picks take 0.008 s under LuaJIT (the spell pass walks down from the highest quest id).
Safe to run twice (one handler per event; a late answer after the survey ended changes nothing).

### Saved shape (`collect.survey`, added keys)

```lua
items = { [itemID] = { why = "reward"|"new"|"objective"|"unseen", quest = <quest id that named it>, ours = <name in the data>,
          before = { cached = call, info = call, global = call }, asked = <GetTime() at the request>,
          request = call, mixin = { create = "ok"|"missing"|"no object"|<error>, cached = call, continue = call },
          signals = { [ITEM_DATA_LOAD_RESULT|GET_ITEM_INFO_RECEIVED|ContinueOnItemLoad|poll] = { at = seconds, ok } },
          loaded = true|false, after = seconds, calls = { [call name] = call } } },
itemEvents = { ITEM_DATA_LOAD_RESULT = bool, GET_ITEM_INFO_RECEIVED = bool, SPELL_DATA_LOAD_RESULT = bool },
spells = { [spellID] = { why = "talent"|"quest"|"craft guess", ours, quest, before = { [name] = call }, asked,
           request = call, signal = seconds|false, signalOk, calls = { [name] = call } } },
factions = { [factionID] = { why = "reward", ours, data = call, info = call } },
currencies = { [currencyID] = { why, calls = { [name] = call } } },
npcNames = { [npcID] = { why = "here"|"away"|"monster"|"newest", ours, link, tip = call, tip2 = call,
             own = { lines, left1, err }, own2 = {...} } },
mapIds = { [uiMapID] = { ours, name, parent, type, flags } | { ours, none = true } | { ours, err } | { ours, missing = true } },
mapIdsDone = true, probeError / itemsError / spellsError / factionsError / npcNamesError / mapIdsError = text (only on an error)
```

The survey is rewritten whole by each run (`collect.survey = s`), so no reader is needed for these keys; the
import script's `collect_of` ignores `survey` (it is read by hand from the saved file, as before).

## `/candle mine more`

```
/candle mine more           start (or, while a sweep runs, its status); goes on after a stop
/candle mine more again     read every id again
/candle mine stop | status | rate <n>   shared with the first sweep; status reports both
```

- **The list**: `MineIds.lua` holds the ids of the client's `QuestV2` table (6,626) that Candle does not ship
  (5,543 shipped; 4,914 of them in the table): **1,712 ids** (the work plan's "about 1,080" was an estimate).
  At sweep start any id the data ships by then is left out (it belongs to `/candle mine`).
- **The machinery is the first sweep's**: the same pacing (`settings.mineRate`, default 10 a second, at most 5
  waiting), the same `QUEST_DATA_LOAD_RESULT` answer, 3 s timeout, second look at reward items, stop on logout and
  loading screens, resume, unanswered ids asked last, the same record (`Mine.read`, `Mine.lay`). One sweep runs
  at a time.
- **Saved apart**: `collect.minedMore[id]` (the same record shape as `collect.mined[id]`, notes/mine.md),
  `collect.mineMore` (the same summary shape as `collect.mine`; its `miss` = every id of this build that gave no
  answer and has no reading). Read through `NS.rdObj` and healed field by field as `collect.mined` is. A cap of
  4,000 records (`Mine.MORE_MAX`); when full, a new id that answers is counted ("N answered but not saved") and
  ids that already have a reading are still read again. `DB.lua` does not read `minedMore`: nothing is laid over
  the data in game.
- **An id the game does not answer** is recorded as not answered in `collect.mineMore.miss`, never as a reading.
- **How long**: 1,712 ids at 10 a second = about 3 minutes if the game answers every one; up to about 17 minutes
  if it answers none (each unanswered id holds one of the 5 slots for 3 s). The start line says both. The
  first sweep had 10% unanswered; these ids are likely to have more (test, removed or blacklisted quests).
- Chat: `mine more: reading 1,712 of the 1,712 quest ids the client knows and Candle does not ship, 10 a
  second: about 3 minutes if the game answers every one, up to 17 minutes if it answers none ...`, progress every
  10%, `mine more: finished. N read, M no answer, S seconds.`, the first 20 unanswered ids.
- Status (idle): `mine: no sweep is running. 5,004 quests have a reading ...`, `mine: the last sweep read ...`,
  `mine more: N of the 1,712 client quest ids Candle does not ship have a reading (...)`, `mine more: the last
  one read ...`.

Found while building (from the tables on disk, not the game): **629 shipped quest ids are not in the client's
`QuestV2` table, and the game answered 337 of them** in the two sweeps (16, 117, 254 ...). So `QuestV2` is not
the list of every quest the server knows; it is only the list `/candle mine more` can be given. 292 of the 629
have no reading (and 247 shipped ids that are in the table have none either).

## Objective counts (item 3): what is saved, what an import needs

Saved by both sweeps, unchanged: `collect.mined[id].objs = { { text, kind, n } }` from
`C_QuestLog.GetQuestObjectives(id)`: `text` as the game gave it (`"0/15  "` for an item whose name had not
loaded), `kind` = the game's `type` cleaned (`item`, `monster`, `object`, `reputation`, `event`, `spell`, or
absent), `n` = `numRequired`. `tools/import_collected.py` already copies `objs` into `collected/mined.json`
(`readings["<build>|<side>"].objs`) and counts them in the report; nothing lays them over the data.

Measured on today's `collected/mined.json` (5,004 quests with a reading): 4,480 readings carry `objs`, 6,457
objective lines (item 4,108, monster 1,560, event 329, object 109, reputation 102, spell 2, no kind 247), 6,210
with a count. Against the shipped objectives (`q.objectives`, kind / id / n / text, QuestieDB: no counts except
reputation): of 3,487 shipped quests with objectives, **2,766 have the same number of objectives in the same order
of kinds** once the names are mapped (shipped `npc` and `credit` = game `monster`, `area` = `event`, `rep` =
`reputation`, `item`, `object`, `spell` the same); 196 have the same number but other kinds (mostly shipped
`npc` against game `event` or no kind: 151), 257 a different number, 9 no objectives read. Those 2,766 carry
4,102 counts.

What an import step needs (data side, agent A's / D1's):
1. A position match per quest: lay `n` on `q.objectives[i].n` only when both lists have the same length and every
   kind matches under the map above; otherwise list the quest in the report.
2. **Reputation is different**: the shipped `n` is the standing value (3000 = Friendly); the game's `numRequired`
   was 1 for all 46 matched pairs, and its text names the standings ("Neutral / Friendly Magram Clan Centaur").
   Do not lay a reputation count over; keep the shipped value.
3. A new origin letter per objective (or per quest's `objectives` field, as `src` does today) so the count shows
   as from the game.
4. The game's objective text without a loaded item name (`"0/1  "`) must not replace a shipped text.
5. `collect.minedMore` / `collect.mineMore` are new keys: `collect_of` in `tools/import_collected.py` must read
   them (it reads a fixed list of keys today and drops the rest), into their own file (say
   `collected/minedMore.json`) and their own report section: they are quests Candle does not ship, so the
   question for the owner is whether any should be shipped (the same as Wowhead's 700 Wowhead-only quests).

## What the owner should do

1. Copy the addon folder again and **restart the game** (a new file, `MineIds.lua`).
2. `/candle survey`. It takes about 10 seconds. Send the chat lines, or just go on.
3. `/candle mine more`. Between 3 and 17 minutes at the default rate. Stay out of loading screens (they stop it;
   `/candle mine more` goes on). `/candle mine status` at any time.
4. Say what the chat lines said (how many read, how many no answer, the seconds; any lag, disconnect or "action
   blocked").
5. `/reload`, then send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua`.

What the file will settle: which item / spell / currency / faction calls exist on Forever and what they return
(positions of `C_Item.GetItemInfo`'s values, whether the sell price is there), how long an item takes to load
and which signal comes first, whether an NPC's name can be had by id at all, whether every shipped map id is a
real map with our name, and what the game knows about the 1,712 quest ids.

## Assumptions (none confirmed in game)

1. Every call in the lists above is a guess at a name; any may be missing. The probes record, they do not rely.
2. `ITEM_DATA_LOAD_RESULT` and `GET_ITEM_INFO_RECEIVED` carry `(itemID, success)`; `SPELL_DATA_LOAD_RESULT`
   carries `(spellID, success)`. A different payload only loses the timing (the 0.5 s look still sees the data).
3. `C_Item.GetItemInfo` returns the 11th value as the vendor sell price (the summary counts it so); the full
   returns are saved either way.
4. `Item:CreateFromItemID` / `:ContinueOnItemLoad` behave as on the modern client (PLAN.md 7 records that
   Blizzard's quest page uses them, read from its source, not seen).
5. The unit hyperlink form `unit:Creature-0-0-0-0-<id>-0000000000` is the one to try; a tooltip of our own with
   `GameTooltipTemplate` can be made and fed a hyperlink without taint.
6. The original game's craft spell ids (the guesses) may be other spells, or nothing, on Forever.
7. Currencies 1792 and 515 are real currency ids on Forever (Wowhead lists them as quest rewards).
8. A quest id from `QuestV2` that the game does not answer is "no answer" the same way a shipped one is.
9. The pacing that worked for 5,543 shipped ids (10 a second, 5 waiting) is safe for 1,712 more.

## Not done

- `tools/import_collected.py` does not read `minedMore` / `mineMore` (not mine; see item 5 above).
- `tools/build.py` does not run `make_mine_ids.py` (not mine); `test_mine_ids.py` fails if `MineIds.lua` holds a
  shipped id, so a data rebuild that ships one of them shows up in the tests.
- `tests/lua/toc_mock.lua` does not know `MineIds.lua` (not mine); it loads the `.toc` as listed.
