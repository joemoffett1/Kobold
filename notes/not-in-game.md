# Quests that are not in the game yet (P2-055, 2026-11-29; NOT seen in game)

The owner's ruling ([P3-051-D2](../../docs/work/kobold-db/tickets/P3-051-D2.md)): "Hidden from the map, the zone
lists and the level view; still found by search, greyed, with the label 'not in the game yet'; one switch in the
options shows them everywhere. This covers both the 464 certain and the 145 likely ones."

## The mark

It is the data addon's, not Candle's: `KoboldDB_Quests/DataPresence.lua`, worked out by every build of kobold-db
(ticket P3-053, `kobold-db/notes/quest-presence.md`). On 2026-11-29: 612 of 5,644 quests, 462 certain (the game
server does not describe the quest) and 150 likely (it belongs to a raid, event or chain that is closed). Nothing
is taken out of the data: when a patch opens something and the data is rebuilt, the quests come back by themselves.

`DB.notInGame(id)` -> `"certain"` | `"likely"` | nil, the reason in plain words, its code. `DB.notInGameMeta()` ->
`{ certain, likely, build, source }` or nil. An older data addon without the file (or without the reader) answers
nil for every quest, and Candle then behaves as it did before this ticket.

## The one rule (`Model.lua`)

```lua
Model.notInGame(id) -> level, why            -- the data's mark alone
Model.notInGameHidden(id, env) -> bool       -- asked by every list, count and map
Model.notInGameNote(id, env) -> "not in the game yet" | nil   -- the label, for search and the quest page
```

Hidden = marked, and the switch is off (`env.showNotInGame ~= true`), and the game does not vouch for the quest.
**The game beats the mark:** a quest in the character's log (`env.log`) or handed in (`env.done`) is never hidden
and never labelled. Certain and likely are treated the same.

## Where it is asked

| Place | File | What happens to a hidden quest |
|---|---|---|
| The zone list, and every quest mark on Candle's map, the game's map, the minimap and a dungeon's map | `View.lua` `build` (the rows `View.rows`, `View.markers`, `Marks.build` and `Marks.rowIndex` are made from) | no row, so no mark; `info.notInGame` counts them |
| done / total of a zone (zone list, level view) | `Model.zoneCount`, `Counts.lua` | in no figure; `count.notInGame` says how many |
| The level view | `Now.atLevel` (and `Now.here`) | not counted, not listed |
| The level-up line "N more quests open to you" | `Now.opened` | not counted |
| The All quests table and every filter built on it | `Query.lua` `Job:step` | no row; `job.stats.notInGame` |
| Givers and areas of a zone | `Model.hubs(zone, side, env)` | a giver with only such quests is no giver |
| `/candle zone` | `Model.questRows` | no row |
| Search (`/candle find`, the Search view) | `SearchView.lua` `SV.questRow` | **found**: colour grey, `right` starts with the label, `notInGame` set; the hover says "Not in the game yet: hidden from the map and the lists." |
| "Elsewhere" under the zone list's own search | `Panel.lua` `otherRow` | found, grey, the label first on its second line |
| The quest's page | `Box.boxBlocks` | a line under the level line: "Not in the game yet: <the reason>." |

## The switch

Settings, section "The list": **"Show quests that are not in the game yet"**, off at first. Its line says how many
quests the data marks. Saved as `settings.showNotInGame`; owned by `WorldMap.lua` (`WM.showNotInGame()`,
`WM.setShowNotInGame(on)`, beside `soon`), carried by the env (`env.showNotInGame`, `Game.lua`), so a change makes
a new env and every list, count and map is worked out again. With the switch on nothing is hidden; search and the
quest page keep the label.

## Numbers (the test's level 60 Horde character, 2026-11-29)

| | switch off | switch on |
|---|---|---|
| rows in all zone lists | 4,138 | 4,931 |
| zones with a quest of their own | 99 | 115 |
| quest marks on all maps (unmerged) | 1,003 | 1,076 |
| the level view: quests, zones | 474 in 38 | 584 in 48 |
| the All quests table | 5,032 | 5,644 |

Sixteen zone entries have no quest left with the switch off (Naxxramas, Zul'Gurub, Molten Core, Ahn'Qiraj and the
like). They stay in the zone picker, with "0 / 0": their maps and boss lists are still worth opening.

## Choices made here, not by the owner

- The **All quests table** hides them too (the ruling names the map, the zone lists and the level view, and says
  the switch shows them "everywhere"; search is the one place it says they are still found).
- The level-up line does not count them.
- With the switch on, search and the quest page still say "not in the game yet".
- A quest the player marked done by hand in Candle (not the game's own list) is not treated as handed in.

## Not done

- The quest page's "Needs and opens" graph and chain lists still name a marked quest like any other.
- The table and the lists do not say "N hidden" on screen; only the settings line gives the number.
- Nothing was seen in game.

Tests: `tests/lua/notingame_mock.lua` (102 checks, one section per acceptance line). Pictures:
`python tools/picture.py sheet-notingame | search-notingame | settings-notingame`.

## Dungeons and raids not known in Forever (2026-12-13)

The owner: only the raids and dungeons known to be in WoW Forever are shown; the open raids are Onyxia's Lair, Hyjal
Summit and The Barrow Deeps. The one rule is `Model.placeHidden(key)` (Model.lua): a zone record of kind dungeon or
raid is left out when the Compendium part's left-out list names it, asked as `NS.WikiData.hidden("place", key)` when
that pass-through exists, else `KoboldDB.hidden("place", key)`. The id is the zone KEY ("m233", "d16597"): the part
lists zone keys apart from instance map ids (Zul'Gurub is "m233" or instance 309; 233 alone is a uiMapID it does not
list). With the snapshot of 2026-12-13b it hides m166 Naxxramas, m232 Molten Core, m233 Zul'Gurub, m247 Ruins of
Ahn'Qiraj, m287 Blackwing Lair, m320 Ahn'Qiraj; no 5-player dungeon. **Without the part (KoboldDB_Compendium not
installed, the owner's game until his next install) nothing is hidden** and the list has 9 raids.

Asked by: `Model.zoneList` (so the picker, At my level, the All quests zone filter, Box, Chat), `Model.findZone`,
`Counts.groups`, `Now.search`'s zones; the search view asks the part itself (`SearchView.lua` isLeftOut, by key).
The section "Sixteen zone entries ... stay in the zone picker" above no longer holds for these six when the part is
installed.

Confront Yeh'kinya 8181 is in the game but filed under Zul'Gurub: it stays in Tanaris's list (m1446) under "starts
here", its row saying it belongs to Zul'Gurub; it is found by search and in the All quests table. At my level lists
quests by their home zone, so it is not there (recorded, no rule made).

A jump link of the picker whose group has no zone at all (Unconfirmed since 2026-12-13) is not drawn; one the typed
filter emptied stays, greyed. Tests: `zonelist_data_test.lua` sections 5 and 6, `counts_mock.lua`, `window_mock.lua`
(SHELL), picture `shell-zonelist-raids`.
