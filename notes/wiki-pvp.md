# The Compendium's PvP section (ticket M1-048, 2026-12-13; off-game only, NOT seen in game)

Two files after `WikiQuest.lua` in the `.toc` (a game restart is needed):

| File | What |
|---|---|
| `KoboldsCandle/WikiPvpData.lua` | `NS.WikiPvpData`, logic only: the battleground list, the facts gathered in slices, the page models |
| `KoboldsCandle/WikiPvp.lua` | `NS.WikiPvp`: registers the page kinds, hands the work to `Wiki.wait`, and reads the character's own PvP numbers from the game (the env: read only, each call by its literal name through `rawget`, `type()`-checked, in `pcall`) |

Layout frozen to `docs/work/kobolds-compendium/prototype/sections/pvp.js` (shots `pvp_0.png`, `pvp_rw.png`, `pvp_1.png`,
`pvp_2.png`). Pictures: `python tools/picture.py compendium-pvp-hub | compendium-pvp-rewards | compendium-pvp-wsg |
compendium-pvp-dsi | compendium-pvp-empty | compendium-pvp-av` (Alterac Valley, next to `pvp_av.png`). Test:
`tests/lua/wikipvp_test.lua` (644 checks).

## Page kinds

- `"pvp"` (no id): the section's own page. Variant `"rewards"` opens it on the Rewards tab (the tree's Rewards line).
- `"battleground"`, id = the game's battleground table id (1 Alterac Valley, 2 Warsong Gulch, 3 Arathi Basin, 1157
  Darkspear Islands). A zone key (`"m1460"`), a ui map (1460) or an instance map (489) open the same page (`PD.find`).
  Without the Compendium part the id is the zone key.
- The tree under PvP: Battlegrounds, the four battlegrounds, Rewards (one level: the tree has no third level, the
  prototype indented the battlegrounds under Battlegrounds).

## Which battlegrounds

A row of the game's battleground table (the Compendium part's `C.battleground`) whose name is a shipped zone not left
out, of instance type 3: Alterac Valley, Arathi Basin, Darkspear Islands, Warsong Gulch (the prototype's four; Darkspear
Islands is a zone of kind "zone" in the core data, found by its name). The table's other rows (Random Battleground,
Random Epic Battleground, Battle for Gilneas, Mak'gora Arena) are one line, "In the game's table, not known to be
open"; their pages say "Not known to be in WoW Forever."; Battle for Blackrock is junk (left out by the part).
Without the part: the zones of kind "battleground" (the three old ones), every table value "no data yet".

## Where each value comes from

| Value | Source |
|---|---|
| levels, players a side, group size, description | the part's battleground table (`C.battleground`) |
| brackets | `C.brackets(instance map)`, the instance from `KoboldDB.mapLand(ui map)` |
| way in, continent | the zone's `entrance` (core); continent from the entrance map's instance (0 / 1); Darkspear Islands has no entrance in the data: its continent is asked of the game (`C_Map.GetMapInfo` parents, in `WikiPvp.continentOf`) |
| quests | the zone's quest lists (both sides), each quest decoded in slices of 30 |
| factions | the quests' `repReward` factions whose parent is Alliance Forces (891) or Horde Forces (892), kept if they reward at least half as many quests as the best (the prototype's rule) |
| people | who gives or ends the quests, and who stands inside the battleground's own map (`PD.here`, below) and sells, trains or gives / ends quests (the prototype's `roles & 7`); "sells" when the part's `sellsBy` has goods for them, "trains" from the npc flags (16), "quests" from the flags (2) or `C.questsOf`. Order (the prototype's): the factions' sellers first (a title naming a battleground faction, "Frostwolf Supply Officer", or goods whose `rep_faction` is one), then quests given, then name. Goods' seller: my side's first, then that order |
| goods | the picked seller's goods: `WikiData.creature(npc).sells` (price, mark, standing), one line a good, by item id (the prototype's sells list: `export_db.py` "order by npc,item") |
| marks | items 20558 / 20559 / 20560 / 274895, used only when the Items part names them "<battleground> Mark of Honor" |
| battlemasters | the part's kind table, field 7 (24 creatures), read in slices of 400 |
| rewards | every item whose `rep_faction` (Items part, field 24) is a battleground faction, scanned in slices of 1,500; "a vendor" when the Crafts part has a seller |
| rank titles | the part's title table, mask ids 8 to 35 (28 names) |
| the band (rank, kills, honour, rank points, marks held, standing) | the game: `UnitPVPRank`, `GetPVPRankInfo`, `GetPVPRankProgress`, `GetPVPLifetimeStats`, `GetPVPThisWeekStats`, `GetPVPLastWeekStats` (4th answer as the standing), `C_CurrencyInfo.GetCurrencyInfo(3468).quantity` (rank points: the client's CurrencyTypes row 3468, added by the review), `C_Item.GetItemCount` / `GetItemCount`; standing with a faction from `NS.env().rep` (Game.lua) |

## Who stands inside a battleground (`PD.here(b)`, `PD.hereStep`; fix round 2026-12-13)

No part holds a creatures-by-map index (the Compendium part's `C.nodesIn` is for gathering nodes only). The raw
records are read in slices with a resumable `next()` (no list of every key is made): the Quests part's
`KoboldDB.raw.quests.npcs` (spawns keyed by ui map: a plain find of `{1459:` or `,1459:`), 1,500 a slice, then the
Compendium part's `raw.compendium.creature` (one map each: `,1459,`). Only a hit is decoded and kept when the record
really stands there and `WikiData.hidden` lets it; at most `PD.LIMIT.here` (400). About 10,250 records, 8 slices,
~1 ms each. The battleground page waits for it (People and Goods show the loading line until both it and the quests
are in); leaving the page stops it (the next visit goes on); `PD.free` (30 s after leaving the section) lets it go.
Alterac Valley: 71 kept, 14 sellers, Grunnda Wolfheart first (as `pvp_av.png`); the three others: none.

Since the part's fourth round (wired 2026-12-13): `PD.here` reads `C.creaturesOn(map)` when it answers a non-empty
list (ids, sliced `PD.SLICE.on` = 40 a step), THEN the scan of every spawn above as a completeness check (`st.how =
"creaturesOn+scan"`; `st.seen` skips what the reader gave). Decided in the fix round of the wiring review: the reader
lacked Gaelden Hammersmith 13216 in Alterac Valley (70 rows against the scan's 71), and the scan is cheap (measured
3 to 4 ms over 7 slices, worst 1 ms, once a visit), so both are kept; the merge holds exactly the union. An empty list
(the old reader's answer for a map it does not know), nil (the new one's), a missing or failing call: the scan alone
(`st.how = "scan"`).

**Fifth round (data 2026121308, 2026-12-13): the merge is dropped.** The final reader holds the name-only creatures'
places (Gaelden Hammersmith 13216 is in `creaturesOn(1459)`), and on all four battlegrounds its list gives exactly the
scan's rows (Alterac Valley 71 = 71, the same ids; Arathi Basin, Warsong Gulch, Darkspear Islands 0 = 0). A non-empty
list is now read alone (`st.how = "creaturesOn"`, about 190 ids in 5 slices instead of ~10,250 records); the test
keeps the scan as the reference and requires the two equal. Empty, nil, missing or failing: the scan, as before.

Carry limits: a reward or goods row's name cell ends with the part's `limitOf(item)` as the prototype's `lim()`:
"Unique-Equipped: Talisman of Battle (1)" (flags & 1) or "Unique: <name> (<qty>)"; nothing without the call.

`fresh()` (`PD.fresh`): every kept list (battlegrounds, battlemasters, goods) is dropped when the Compendium part table
changes; `WikiPvp.ensureKids()` re-registers the tree children when the list changes. Bug 10: Darkspear Islands
searched before the part loaded opened the place page for good; now its battleground page.

## The first gather and Model's name index

`Model.taggedName` needs Model's same-name index whole; the first quest named built it in one slice (~80 ms and
~34 MB here, review M1-048). `PD.gatherStep` now calls `Model.warmNames(side, 250)` a slice at a time first (nothing
to do when Game.lua's warming after login finished it): Alterac Valley's first gather 26 slices, worst ~6 ms and
~1.6 MB (was 4 slices, worst 78 ms and 33.7 MB). Model.lua is unchanged.

## "No data yet" (not in the shipped data)

- How to win, scoring, map places (the "The game" group of the info box): no table holds them.
- Mark costs: the game's cost table is not shipped and which goods carry a cost is not traced.
- Rank rewards: no data.
- Deaths, kills a death: no call for them is known. (Rank points: the client's tables hold a currency "Rank Points",
  3468, read through `C_CurrencyInfo`; and "Renown - PvP Rank", 3473, cap 14, not read: whether Forever's rank lives
  there is for the game to show.)
- The faction's own goods list ("Warsong Outriders: no data yet"): factions with no item tied to their standing.
- Darkspear Islands' entrance: the zone record has none.
- "Unique-Equipped: Talisman of Battle (1)" after a reward: `C.itemLimit` is keyed by the limit, and no item carries
  its limit id: not shown.

## Different from the prototype

- The battleground cards are four `facts` blocks (no new kind), every card line kept: the heading is the name and
  the link to the page (a section's `titleLink`, added to Wiki.lua / WikiPage.lua in the follow-up round 2026-12-13;
  drawn in the heading's font, link ink), then "Battleground  Eastern Kingdoms" (the prototype's "Battleground,
  Eastern Kingdoms" as a fact), then Levels, Players, Way in, Factions, Quests, Standing, Marks, one a line. Factions are plain text
  (a linked fact would take a row each). No card picture or icon (art files, not data).
- The band is three fact lines, no icons or bars.
- People: who stands inside is built (above); the factions' supply officers the prototype added from the faction
  record (which ships no vendors) are only found when they stand inside or give a quest. Gaelden Hammersmith (13216)
  is a Compendium-only creature with no title: not ranked as Stormpike's seller.
- The Both sides / Horde / Alliance picker sits on People (the prototype had it at the page's head); it also filters
  Quests, as the prototype's did. The seller is a picker on Goods (the prototype: a click on "sells").
- Quests show 25, then "show all" (the prototype paged 25 at a time). Rewards: 50, then "show all".
- Quest counts differ from the prototype's snapshot (Alterac Valley 59 against 66: quests the part leaves out).

## Not known, to check in game (in-game-checks.md, "PvP pages (M1-048)")

- Every PvP call of the band: which answer, in which order (Classic's are assumed).
- The thumbnail of a battleground map (the stand-in drew Darkspear Islands but not Warsong Gulch's 1460).
