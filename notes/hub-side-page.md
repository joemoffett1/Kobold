# A monster beside the map (slice S25, ticket M1-076, 2026-12-14)

`KoboldsCandle/HubSidePage.lua` fills the hub's slot `sidePage`. **Not seen in game**: nothing here has been tried in
the game. With the hub off nothing of it is made (the slot is only registered at load; `hubsidepage_mock` counts 0
frames with a monster picked and the hub off).

## What a player sees

A press on a row of the shelf's Monsters tab opens that monster small in the right column, in place of "Your
quests" (hub-a-spec.md part 14, the mock-up's `compactPage()`):

- a top line: "< back", a small red square and the tag "CREATURE", "Open full page" at the right;
- the name (gold), the level and the place (the page's own sub line);
- "Show on map";
- **Drops** (grouped as the full page: When killed, Skinning ...; 15 lines, then "show all N drops"). Each row: the
  item's icon and name in its quality's colour, the chance and its mark. Under it, as the mock-up has it, the model's
  own note on the marks (`WikiCreature.MARKS_NOTE`, the full page's footnote), one mark a line: the note's own words
  cut only at its own " · " separators (one long wrapped line was cut short in the picture tool). With no drop rows
  the note goes to the foot of the page.
- **Quests** (Starts, Ends, Part of the objective): name, level, side.
- **Facts** (review S25 SF1): the full page's info box rows About (Title, Level, Kind with its mark, Rank, Health,
  Seen in Forever) and Reaction (Horde, Alliance), then its fact lines (Health, Mana, Melee, XP, or the one line
  "Health, mana, melee and XP"; Armour, Resistances, Respawn), each label once, the model's words and marks; an
  empty value reads "no data yet", as the full page's `WikiPage.val`. A two-column table (the label column 42% of the
  content). The mock-up's "You have killed" has no source and is not drawn.

**The words for an empty block follow the full page** (review S25 SF5):
- the model gives the block with no rows: its own `empty` word. For Drops of a monster that is "no data yet"
  (`WikiCreature.model`'s `listBlock("Drops", nil ...)`), drawn even when the data was read and is empty: the full
  page does the same.
- the model leaves the block out (the full page shows no block): the word is the full page's info box row of the same
  name in its "Does" group (`KINDS.creature.noneFrom`): "none" (Quests read, none) / "nothing known" (Drops read,
  none), "..." while read (drawn "gathering..."), nothing when not known (drawn "no data yet").

Left out on purpose: the mock-up's "worth a kill" line (no data source; farming is on hold) and tabs. Everything else
is on the full page.

## How (the seams)

| Thing | Where |
|---|---|
| Which rectangle | `Window.lua`'s `sideChoice` already gives the side rectangle to slot `sidePage` while `Hub.selected()` is a row of kind `creature` and the slot is registered (checked in the code 2026-12-14: `sideChoice`, `paintSide`, `makeHolder(o, "sidePage")`). **No line was added to `Window.lua`** |
| The model | `NS.Wiki.page(entry)` with an entry of OURS (`{ kind = "creature", id, picks }`), never pushed on the history: the registered page kind's own build (`WikiCreature.build` over `WikiData`). The small page and the full one cannot disagree; hidden creatures show their title and "Not known to be in WoW Forever." alone |
| The rows' texts | the section's own columns (`WikiCreature.DROP_COLUMNS`, `QUEST_COLUMNS`) through `WikiList.cell`; which columns: `HubSidePage.KINDS.creature.columns` (Drops: name, chance, mark; Quests: name, level, side) |
| Slow data | the build's `Wiki.wait` ties its work to our entry (Wiki's `building`); our frame's `OnUpdate` steps it (`HubSidePage.PUMP`: 40 slices or 4 ms a frame, the model rebuilt every 0.25 s and when done), only while `live` (set by paint, cleared by hide). Hidden: the work is given up (`WikiData.cancel`) unless the history's current page is the same creature (the full page just opened shares WikiData's facts) |
| "< back" | `Hub.select(nil)`: the window shows the cards; they keep their own scroll place |
| "Open full page" | `Hub.go(kind, id)`: the page in the same window; Back returns to the map with the monster still at the side |
| "Show on map" | `WikiMap.show(the page's own picture spec)`: goes through `Hub.showOnMap`, marks the spot, says in chat what it cannot show. Checked off-game for a monster of the zone shown (Durotar): the red square IS drawn on our map with the hub on (`WikiMap.spot()` drawn). For a monster whose first zone is another zone the map moves there and the window then clears the pick, so the side page goes (the monster is not this zone's) |
| A drop row | `Hub.go("item", id)` |
| A quest row | `host.state:openQuest(id)` (the quest at the side; the window clears the pick) |
| "show all N drops" | the page's own choice (`drops = all`), kept on our entry's `picks` (Wiki.pick acts on the history's entry) |
| The window closed | our `hide` sees the window not shown and calls `Hub.select(nil)`: the next open shows the cards (the plan's "What it forgets"). Hidden for another reason (a page took the window, a quest the side): the pick is kept. **Two paths miss it** (review S25 SF2): the window closed from the full page (our slot was already hidden, so its `hide` does not run) and `/candle hub off` then on. The right owner is `Window.lua` (close and hub off: clear the pick); handed to the merger, not built here |
| A zone change | the window clears the pick (review S11 must-fix 3, landed in `Window.lua`). The side page follows any `Hub.select(nil)`: hidden, pump off, cards back. `hubsidepage_mock` keeps a stand-in clearing that prints a NOTE if it is ever needed again |
| The pointer on a row and the wheel | the rows are pooled by place, so after a scroll or a repaint the row under a still pointer may hold another item: `place()` says its tooltip again for the item it holds now (`HubSidePage.enterRow`), or puts fill and tip away when the row is no longer used (review S25 SF4; WikiList's `refreshTip`, the same need) |
| Scroll | pixels, the content frame moved inside a clipping frame; only items in view get a widget (pooled); the place is kept over a repaint, reset when another monster is picked |
| Width | the content is the column less its margins, at most `SIZE.maxW` (560): on a 1349 wide column the rest is empty at the right |
| Text beside text | none placed by an estimate: the tag is anchored to "< back"'s edge, a group's count to its name's edge; rows are WikiList.fit columns, each cut by the client |

## Another kind of page small later

Add an entry to `HubSidePage.KINDS` keyed by the shelf row's `kind` (`page`, `tag`, `blocks` = the page's section
titles to show, `columns` per block, `noneFrom` = the info box group naming a left-out block, `notesAt`, `facts` =
the info box groups for the Facts block), and widen `Window.lua`'s `sideChoice` from
`p.kind == "creature"` to "a kind `HubSidePage.KINDS` has". Nothing else in the file names a creature.

## Measured (LuaJIT on the stand-in; the game's Lua is slower)

`hubsidepage_mock`, WikiData reset first: creature 3715 (Wrathtail Sea Witch, 187 drop lines): filled in 1 frame,
11 slices, 2 model builds, about 5 ms in all, the worst frame 4 ms; 15 lines shown, then "show all 187 drops"
(5,092 px of content when all are shown, the note and Facts included; about 30 widgets placed at a time). Creature 1: ready at once (0 slices).

## Tests and pictures

- `tests/lua/hubsidepage_mock.lua` (92 checks): a FRESH window (pick, Open full page, Back: the monster still at the
  side, the history holding the map and the page only: review S25 MF2, Window.lua's fix); hub off builds nothing; a
  row shows THAT monster, another row another; every Drops and Quests line compared with the full page's model
  (group, name, chance, mark / name, level, side, in order) for a Monsters row, all 187 lines of 3715 and a creature
  with quests, and the drawn rows' texts; the marks' note (the model's words, under Drops); the Facts against the info
  box; the words of a left-out block; the tooltip after the wheel; the worst filling frame under 50 ms; no history moved while it fills; the slices measured;
  hiding stops them; show all; scroll kept on a repaint; the widest content; Open full page and Back; a drop row; a
  quest row; "< back" with the cards' scroll place; Show on map through the hub; a zone change; the window closed;
  a page not in Forever; no `NS.Game`, no `click(`, no highlight-layer texture; no error caught. Twenty breaks tried
  over two rounds, each failed it.
- `tests/lua/hub_sidepage_scenes.lua`: `hub-a-monster`, `hub-a-monster-min`, `hub-a-monster-none`,
  `hub-a-monster-many` (show all, scrolled), `hub-a-monster-wide-font`.

## To check in game

- Click a monster on the shelf's Monsters tab: it shows at the side, its places on the map (S13).
- "< back" returns to Your quests where you had scrolled.
- "Open full page", then Back: the map, the monster still at the side.
- A drop row opens the item's page; a quest row opens the quest at the side.
- "Show on map" for a monster of the zone shown: a red square at its middle spawn. For one of another zone: the map
  moves there and the monster leaves the side (the pick is cleared by the zone change).
- The note under Drops: four lines, ~ C F G, each readable; the Facts table under Quests.
- Hover a drop row and turn the wheel: the tooltip follows the row now under the pointer.
- The item icons show (the stand-in draws blank squares).
