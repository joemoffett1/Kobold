# TIPS: "Needed for" in the game's tooltips (wave A, 2026-11-19)

**M1-055 (2026-12-13):** `/candle tips status` and its saved copy (`collect.survey.tips`, dropped at load) were removed; `/candle tips` alone says on or off; `Tips.status()` stays for the tests.

Item TIPS of `notes/own-window-plan.md` 4.2 (overlay-plan T2). Built off-game only; **nothing of it has been seen in
game**. A new file in the `.toc` (two here): the game must be restarted, not just reloaded.

## 1. Files changed or added

- new `KoboldsCandle/TipIndex.lua` (logic, no game call): `TipIndex.build(env)` (item / creature / object id ->
  the held quests' objectives that need it, including creatures that drop and objects that hold a needed item),
  `TipIndex.lines(index, kind, id, env, objectivesOf [, max])`, `TipIndex.starts(index, itemId, env)`,
  `TipIndex.guidId(guid)`.
- new `KoboldsCandle/Tips.lua` (game layer): three `TooltipDataProcessor.AddTooltipPostCall` calls (Item, Unit,
  Object), reading the id, adding lines with `tooltip:AddLine` only; `/candle tips on|off|status`; settings
  `settings.tips.on` (typed reader, on by default); the status is also saved as `collect.survey.tips`.
- `KoboldsCandle/KoboldsCandle.toc`: `TipIndex.lua` and `Tips.lua` after `Chat.lua`, and the header line
  "5b. TipIndex.lua, Tips.lua ...". Nothing else changed. The `.toc` now lists 35 files.
- new `tests/lua/tips_mock.lua` (174 checks; 271 after the review fixes, section 7).
- `tests/lua/toc_mock.lua`: the count 33 -> 35; load order checks (View, Model before TipIndex; Game, TipIndex,
  Core before Tips); `NS.TipIndex` and `NS.Tips` set; `/candle tips status|off|on|` run; the help lists
  `/candle tips`.
- `tests/lua/client.lua`, `widgets.lua`: **not changed**. The test sets its own stand-ins after `client.install()`:
  `TooltipDataProcessor`, `Enum.TooltipDataType` (made-up values Item 0, Unit 2, Object 33, Quest 23), a strict
  tooltip, `C_Item.GetItemCount` (bags), `UnitGUID` for "mouseover" and other unit tokens, and the events
  `BAG_UPDATE_DELAYED` / `UNIT_QUEST_LOG_CHANGED` added to `client.events`.

## 2. Tests

`KOBOLD_DB=../kobold-db python tools/build.py --test`: **39 passed, 0 failed** (baseline 38;
`tips_mock` added: 174 checks; `toc_mock` 35 files, 309 checks).

`tips_mock` covers: an item needed (count from the game's objective line; from the bags when the game gives none),
two same-named held quests told apart, a quest ready to hand in and a finished objective left out; Starts (open,
"(not yet)" for a locked one, nothing for a done or held one); needed + Starts in that order; the four-line cap
("and 3 more"); a mob that is an objective, a mob whose objective is finished, a mob that drops a needed item; an
object objective and an object that holds a needed item; ids from the data, from the data's hyperlink, from
`GetItem`, from the data's GUID, from `GetUnit`'s unit, from `UnitGUID("mouseover")`; no id readable, a player, a
pet, a short GUID, a vehicle; a forbidden tooltip; off / on (saved, a bad saved value healed); the index built once
per log change (ten tooltips, a log update that changes nothing, progress and bag changes move the counts but not
the index, a quest taken builds it once); errors inside (AddLine failing, the index failing) swallowed, one chat
line per distinct error; status lines and the saved status; the client without `TooltipDataProcessor`, without the
Enum, with one type refused, without a quest log, a held quest the data lacks; no call on any stand-in tooltip but
`AddLine` and getters, no key written on it or on `TooltipDataProcessor`, and the source names none of `SetScript`,
`ClearLines`, `SetText`, `Show(`, `Hide(`, `SetOwner`, `hooksecurefunc`, `HookScript`, `SetPoint`, `AddDoubleLine`.

Since the review fixes (section 7) `tips_mock` has 271 checks and the suite is 41 files, all passing.

## 3. Lines for CHANGELOG.md (under `## [Unreleased]`, Added)

- Tooltip lines (`Tips.lua`, `TipIndex.lua`; new files, restart the game): on an item a held quest still needs,
  "Needed for <quest> 3 / 10"; on an item that starts a quest you can take, "Starts <quest>" ("(not yet)" when it is
  for later); on a creature or object that is an objective, or drops / holds a needed item, "Needed for <quest>:
  drops <item> 2 / 5". At most four lines, in Candle's colour, through the game's tooltip processor (lines added,
  nothing else touched). `/candle tips on|off|status`; on by default. Off-game tests only.
- (review fixes, Fixed) Tooltip lines go only on the game's own tooltips (GameTooltip, ItemRefTooltip, the comparison
  tooltips), never on another addon's hidden scan tooltip or Candle's survey tooltip; the unit under the mouse is used
  only for the main tooltip about that unit. One tooltip gets the lines once per showing. A held quest the game gives
  no objective lines for says its need ("Needed for X: 8"), not "? / 8". The quest log is read 0.2 s after its
  events, never inside the game's tooltip call.

## 4. Lines for PLAN.md section 7

- **Tooltip lines, TIPS of wave A (built 2026-11-19, off-game tests only, NOT seen in game; two new `.toc` files,
  restart needed)**. `TipIndex.lua` (logic) builds, once per `NS.envVersion()`, an index from item / creature /
  object id to the held quests' objectives (an item objective also indexes the creatures that drop it and the
  objects that hold it, from the data's `drops` / `objects`); `Tips.lua` registers post calls for
  `Enum.TooltipDataType.Item`, `.Unit`, `.Object` and adds at most four lines with `AddLine`: "Needed for <quest>
  3 / 10" (counts from `View.objectives`, kept per quest until `QUEST_LOG_UPDATE`, `BAG_UPDATE_DELAYED` or
  `UNIT_QUEST_LOG_CHANGED`), "...: drops <item> 2 / 5", "...: contains <item> ...", then "Starts <quest>" (from
  the item's `startsQuest`, when `View.mark` says take or lock; "(not yet)" for lock). A quest ready to hand in and a
  finished objective give no line. Ids: item `data.id` > `data.hyperlink` > `tooltip:GetItem()`; unit `data.guid` >
  `UnitGUID(<GetUnit's unit>)` > `UnitGUID("mouseover")`; the id's place in the GUID (sixth field) and the Vehicle /
  GameObject kinds are taken from the API documentation (PLAN 7 records only the NPC id inside a Creature GUID);
  object `data.id` > a GameObject GUID in `data.guid`. `/candle tips on|off|status`, `settings.tips.on` (default
  on); status saved as `collect.survey.tips`.
  **Review fixes the same day (waveA-maps-tips MT3, MT4, MT11, MT12, MT13, MT15)**: lines only on `GameTooltip`,
  `ItemRefTooltip`, `ShoppingTooltip1/2`, `ItemRefShoppingTooltip1/2`, each compared by identity with its global at
  every call (any other tooltip is counted, "other tooltips seen N", and given nothing); the mouseover fall back
  only on `GameTooltip` and only when its own unit is not given or is the mouseover (`UnitIsUnit`); once per
  showing (a weak-keyed table of ours: where Candle's first line went, read back with `NumLines` and
  `<name>TextLeft<n>:GetText`); a count neither the game nor the bags gave reads "Needed for X: 8" / "...: drops Y
  (8)"; the env, the index and every held quest's counts are read by `Tips.refresh`, 0.2 s after the first of a
  burst of ten events (coalesced), never in a tooltip call (0 game calls in it). `tests/lua/tips_mock.lua` 271
  checks; 41 test files pass.
  This takes back default 6 of section 8 ("No lines are added to NPC or item tooltips"): the owner's plan of
  2026-11-19 asks for them (overlay-plan T2, own-window-plan 4.2).

## 5. What the owner must do and look at in game (every client assumption)

Restart the game (two new files), then hover things and type `/candle tips status`; send the status lines (also in
the saved file under `collect.survey.tips`) and a screenshot of one item and one mob tooltip with Candle's lines.

1. **The post calls are accepted**: status should say "Item registered; Unit registered; Object registered". The
   survey saw the processor and the type names exist; it never registered a post call.
2. **Lines added in a post call show, and the tooltip grows to fit them.** Candle calls only `AddLine`, never
   `Show`; Blizzard's documentation has the post call run before the tooltip is laid out, never seen on Forever.
   If the lines are cut off or missing, say so.
2b. **Which tooltips**: status "tooltips: the main one N, link N, comparison N, other tooltips seen N". Hover an
   item in the bags, click an item link in chat, and shift-hover an item to compare: the first three should move;
   "other" counts tooltips Candle gives nothing (other addons' scan tooltips are the expected ones). If a link
   tooltip or a comparison tooltip shows no Candle line, its name on Forever differs from `ItemRefTooltip` /
   `ShoppingTooltip1/2` (`Tips.TOOLTIPS`).
2c. **Once per showing**: a recipe in the bags (its tooltip also shows the item it makes) and an item the game
   refreshes while shown: Candle's lines must show once. Status "lines already there N" counts the post calls
   refused. The check reads `GameTooltip:NumLines()` and `GameTooltipTextLeft<n>:GetText()` (getters; neither
   recorded on Forever). Known effect: a second thing on the SAME showing without a clear (the made item under a
   recipe) gets no Candle line of its own.
2d. **Counts after a kill or a loot**: the counts are read 0.2 s after `QUEST_LOG_UPDATE` / `BAG_UPDATE_DELAYED` /
   `UNIT_QUEST_LOG_CHANGED`; a tooltip the game does not redraw after that keeps the count it had until it is shown
   again. Say if a mob's tooltip lags behind the quest log.
3. **The item id**: status "item ids read: from the data N" should be non-zero after hovering a few items (else the
   link or `GetItem` path is the one used, or none).
4. **The creature id**: hover a mob a held quest needs; status "from the data's GUID" or "from mouseover" non-zero,
   "last GUID kind Creature". The probe saw a creature GUID on mouseover; whether `data.guid` is filled is not known.
   "mouseover not used N": unit tooltips without an id that were not the main tooltip about the mouseover unit
   (`UnitIsUnit` is used for that, from the API documentation, not recorded on Forever).
5. **Objects** (chests, plants, quest objects): whether their tooltip passes through the Object type at all, and
   whether `data.id` is the object's id. Status "object ids read" tells which; if all are "not readable", object
   lines cannot work on Forever this way.
6. **The counts match the game's own** ("3 / 10" against the quest log), including an item collected while the
   tooltip was not shown (the counts are re-read on `QUEST_LOG_UPDATE` and `BAG_UPDATE_DELAYED`; whether Forever
   sends `BAG_UPDATE_DELAYED` is in the status's event list).
7. **"Starts"** on a quest-starting item in the bags (from the data's `startsQuest`, the original game's).
8. **The other quest addon** adds its own lines too: Candle's will show beside them, in Candle's colour; Candle never
   touches or hides them. Comparison (shopping) tooltips may also get the lines.
9. **No "action blocked" / taint** message while hovering in or out of combat.
10. Item-count call: `C_Item.GetItemCount` / `GetItemCount` (Game.lua's) is used for bag counts only when the game
    gives no objective line; not recorded as existing on Forever.

## 6. Needed from files I do not own

Nothing is required. Notes for the merge:
- `.toc`: KEYS adds a line and MAPS removes `WorldPanel.lua`; my two lines sit after `Chat.lua`, away from both.
  The `toc_mock.lua` count (35 here) must be adjusted for the others' lines when merged (33 + 2 + KEYS's 1 - MAPS's 1).
- `CLAUDE.md`'s file list ("The `.toc` lists 33 files ...") should name `TipIndex.lua` and `Tips.lua` with the
  collectors (`Chat`, then `TipIndex`, `Tips`), and `PLAN.md` section 8 default 6 should be struck (see 4).
- Review MT16 (shared code), not done here: (b) building the index from `Where.targets` would also index vendors
  and `needItems` (new lines: an owner decision) and reads every source's places at each refresh; (c) one
  `View.objectiveOf(objs, kind, id)` for `Marks.countOf` and `TipIndex.countOf` needs `View.lua` and `Marks.lua`
  (`TipIndex.countOf` is exposed meanwhile); (d) `lookup` / `gcall` / `mcall` in `Tips.lua` copy `WorldMap.lua`'s:
  one shared helper in `Core.lua` would serve both.
- If QUEST's item adds `env.tracked`, nothing here depends on it: tooltip lines show for every held quest,
  tracked or not (a choice to confirm with the owner).

## 8. Wave B (2026-11-20): the zero, and objects by name

The game answered (two sessions): post calls registered; 2,780 + 97 item ids from the data; 20 + 10 creature ids from
the data's GUID; object ids 0 from the data, 0 from a GUID (42 + 39 not readable); index 36 quests, 32 items, 76
creatures, 10 objects; 3,624 tooltips, **0 lines added**, 0 errors.

**No bug found that explains the zero.** The whole path (post call -> `whichTip` -> reader -> `addLines` -> index /
env -> `TipIndex.lines` -> `countOf` -> `AddLine`) was read and run on the REAL data (`tests/lua/tips_real_mock.lua`,
new: 25 real Horde quests held, every item and creature of the index gives a line, every needed object by name).
Checked: index and lookup keys are both numbers (`tonumber`); the item counters move only after `whichTip` and
`Tips.on()` passed, so `GameTooltip` is accepted; a refresh runs on the events and at `/candle tips status` (827
refreshes), so `index` / `envNow` are set; `View.objectives`' kinds agree with `TipIndex`'s (`kill`, `collect`,
`useobject`), and a game line that cannot be paired still gives the line without a count. What is left, each now
counted by the status: (1) none of the 32 items / 76 creatures was hovered (20 + 10 creatures were read in all; most
unit tooltips were players); (2) the held quests read as "ready" (`C_QuestLog.ReadyForTurnIn` / `IsComplete` true),
which hides every line; (3) the game's objective lines paired and finished; (4) Forever's ids differ from the data's.

**The status now adds** (`Tips.diagnosis`): held quests by the game's state (active / ready / failed); per kind the ids
looked up, how many were in the index, with lines, nothing left (ready, done); the early returns (no index yet, no
character data, nothing for that id, already there); the GUID kinds seen (at most 8, then "other"); the last five ids
of each kind with their data name and what the index answered; five ids of each kind that give a line now, with names
and the line ("try these"); objects by name: names in the index, looked up, no first line, matched, with lines; and
for the last three object tooltips without an id, the first line (and where it came from) and the data's keys with
their types (at most 12). All fixed counters and rings (5 / 3 slots, overwritten).

**Objects by name**: no id from the data or a GUID -> the first line, `data.lines[1].leftText` (API documentation, not
seen on Forever) else `<name>TextLeft1:GetText()`, folded (`TipIndex.fold`: colour codes and `|T..|t` out, lower case,
spaces trimmed and collapsed) and looked up in `index.objectNames` (built with the index from the data's object names,
`NS.DB.object`). Every object of that name gives its lines, each line once. **Accepted**: an object no quest needs
that shares the name (two chests both called "Battered Chest") gets the line too. Items and creatures are never matched
by name. No client call gives an object's own name by id, so only the data's names are used. Not seen: whether the
first line of an object tooltip is its name on Forever (the probe will show it).

Tests: `tips_mock` 351 checks (sections 19, 20 new), `tips_real_mock` 14 checks; suite 42 passed.

## 9. Review fixes of wave B (2026-11-20, `notes/review-wave-b.md` K8 to K11; off-game tests only)

| id | what was done | check (`tips_mock` section 21; each fails without the fix, tried by mutation) |
|---|---|---|
| K8 | The object probe walks the data's keys (`keysOf`) only when the tooltip's first line (and where it came from) differs from the newest probe kept; the same object hovered again only adds to that probe's `again` ("N more like it" in the status). `Tips.stats.probeWalks` counts the walks. The distinct error texts said once in chat are capped at `Tips.SAID_MAX` = 20; later new ones are counted (`stats.unsaid`, status "errors N (M not said in chat: more than 20 kinds)"). | ten tooltips of one object: one walk, one probe, status "9 more like it"; another name and back: three walks; 25 distinct errors: 20 chat lines, 5 unsaid, the tooltip after works. |
| K9 | `Tips.refresh` remembers that it found no env (`noEnv`); a tooltip then counts "no character data" (reason `noenv`), and only before any refresh "no index yet". | `NS.env` stood in as nil: noEnv 1, noIndex 0, status and the last item's reason; data back: the line; after a reset: no index yet again. |
| K10 | `TipIndex.fold`: an escaped bar `||` is kept as one `|` of text (it no longer eats a following `r`); `|cnNAME:` colour starts, `|A..|a` atlas escapes and `|H..|h<text>|h` link wrappers (the visible text kept) are taken out, besides `|cAARRGGBB`, `|r`, `|T..|t`; non-breaking spaces (C2 A0) become spaces before runs of spaces are made one. | a table of 14 cases plus nil and a number; an object whose first line has a named colour and a non-breaking space is matched. |
| K11 | "Already there" when the line text cannot be read: the line count must match AND the lines must be for the same thing (`item:9002`, `object:"Tusk Pile"`) AND, when the data gave a first line both times (`data.lines[1].leftText`, a table read, no new call), the same first line. Else it is another tooltip with the same count and gets Candle's lines; the same thing again uncleared still gets none. The tooltip's owner was not used: `GetOwner` would be a new call in the handler. | an unnamed tooltip refilled with another item to the same count: its lines; the same item again: none; no data lines and another id: its line; the same id with another data first line: the line. |

## 7. Review fixes (2026-11-19, `review/waveA-maps-tips.md`)

| id | what was done | check (each fails without the fix: tried by mutation) |
|---|---|---|
| MT3 | `Tips.TOOLTIPS` (GameTooltip main; ItemRefTooltip link; ShoppingTooltip1/2, ItemRefShoppingTooltip1/2 comparison), compared by `rawequal` with the global at each call; any other tooltip is counted and given nothing. The mouseover fall back only on GameTooltip, and only when GetUnit gave no unit, "mouseover", or a unit `UnitIsUnit` calls the mouseover. | tips_mock 14: a scan tooltip (with and without a global), `KoboldsCandleSurveyTip`, a tooltip named GameTooltip that is not the global; link and comparison tooltips get lines; mouseover refused on the link tooltip, another addon's and the main tooltip about another unit. Mutations "any tooltip", "by name", "mouseover on any tooltip", "mouseover for any unit": caught. |
| MT4 | The checks can fail now. | The reviewer's eight survivors re-run on this tree: mouseover asked first; Starts memo kept across rebuilds; counts not re-read when the index is kept (the new shape of "objMemo not cleared"); `UNIT_QUEST_LOG_CHANGED` removed; ready rule removed (703 is ready while the game still counts 1 / 2); count paired by id without the kind (quest 731: kill 9111 and item 9111); drops lines before direct ones; a non-number `data.id`: **all eight caught**. |
| MT11 | `TipIndex.countOf` gives no text for View's source "data"; the line says the need: "Needed for X: 8", "...: drops Y (8)". | tips_mock 16 (quest 730, two crafted lists); mutation caught. |
| MT12 | A weak-keyed table of ours, `[tooltip] = { at, k, first, n }`; a later post call adds nothing while line `at` still reads Candle's first line (`NumLines` + `<name>TextLeft<at>:GetText`), or, when the text cannot be read, while `NumLines` equals what it was after adding. Nothing written on the tooltip; no `HookScript` (whether `OnTooltipCleared` exists on Forever is not known, and a clear hook that never fires would hide the lines for good). A tooltip without `NumLines` cannot be checked and gets the lines each time. | tips_mock 17 (twice, cleared, other lines before and after, refilled, unnamed, no NumLines); mutations "no guard" and "count only": caught. |
| MT13 | `Tips.refresh` reads the env, rebuilds the index when the env version moved, and reads every held quest's counts (`index.held`); `Tips.request` runs it 0.2 s after the first of `Tips.EVENTS` (ten events), once per burst, at once when there is no timer. The tooltip call is lookups and lines: no `NS.env`, `NS.envVersion`, `View.objectives` or game call (the "Starts" memo still asks `View.mark` once per item per index: logic over the env). Between an event and its refresh the previous counts show. | tips_mock 18 (0 calls in the first tooltip after the event and after the refresh; 15 events = 1 refresh; the index built at the refresh; before any refresh the tooltip asks for one and reads nothing); the reviewer's `run/t8.lua` on this tree: 0 calls. Mutations "refresh in the tooltip", "no coalescing", "counts read lazily": caught. |
| MT15 | `TipIndex.lua` and `Tips.lua` headers say what PLAN 7 records (the NPC id inside a Creature GUID) and that the sixth field, Vehicle and GameObject are taken from the API documentation. | wording only |
| MT16 | not done here: see section 6. | |
