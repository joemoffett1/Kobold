# The Compendium's reputation pages (ticket M1-047, 2026-12-13; off-game only, NOT seen in game)

Two logic files after `WikiMap.lua` in the `.toc` (a game restart is needed): `WikiFactionData.lua` (`NS.WikiFactionData`,
the facts) and `WikiFaction.lua` (`NS.WikiFaction`, the page models and the kinds). Written to `notes/wiki-pages.md`'s
template; the layout is the frozen prototype's `docs/work/kobolds-compendium/prototype/sections/rep.js` (shots
`rep_0.png`, `rep_1.png`). The older made-up shots (`rep_1_opens.png`, `rep_2*.png`: a standing ladder, "What it
opens", attunement tables) are of a design the frozen code replaced; they are not built.

## Page kinds

| Kind | Id | What |
|---|---|---|
| `rep` | none | the section's page: every faction of the game's reputation list, grouped |
| `repGroup` | a group key | one group's factions (the tree's lines: Horde, Horde Forces, Other Horde factions, Alliance, Alliance Forces, Other Alliance factions, Steamwheedle Cartel, Either side; `oX` = not in the game's list) |
| `faction` | the faction id | one faction |

The list (rep.js `splash()`): the groups in the prototype's order (`FD.GROUPS`: the game's own parents 67, 892, 469, 891,
169, then the rest by side), each a sub-head with its side word; columns Faction, About, Quests, Items, Standing. Standing is
the character's own when the game answers, else where its race starts ("starts Friendly"), "other side" for a start
that cannot rise, blank for a faction outside the game's list with no starting standing. Under it the prototype's note and
"show all N" / "only the game's reputation list" (`Wiki.pick("all")`). A zone picker: All zones / My zone (the factions
with quests in the zone the character stands in).

The faction page (rep.js `page()`): the lead (the game's description; a parent without one: "X groups N factions."), "Not
in the game's reputation list." for such a row, "Factions in it" for a parent, then the tabs in the body: Quests (zone,
level, reputation with its mark; 25 then "show all"), Items (grouped by the standing each needs, lowest first; cost at the
faction's vendor with its mark, what a vendor pays), Vendors (zone, tied by its goods or its title). The first tab is the
prototype's: Quests, else Items, else Vendors (`m.tab`, a small addition to `Wiki.normalise`). Nothing tied: "The data
ties no quests, items or vendors to this faction." and no tabs. The info box: Side, Part of (a link), Starts at, By race
(only when races differ), Standing, Rewards by standing, Reputation a kill ("no data yet": nothing ships it), Faction id.

## Where each fact comes from

| Fact | From |
|---|---|
| factions, description, parent, side, shown, starting standings by race and class | the Compendium part's `faction(id)` (the client's Faction table, mark G) |
| the playable races | the Compendium part's `races()` with classes (10) |
| quests that give reputation, amount, mark | the Quests part's raw records (`repReward`; its origin letter: game G, trace / fix / base F, classic ~, Wowhead W), both sides' records |
| "not in the game yet" quests (left out, counted in the note) | `Quests.notInGame` |
| items that need a standing, their prices | the Items part's raw records (`rep_faction`, `rep_standing`, `buy`, `sell`) |
| vendors tied by goods | the Crafts part's `sellers(item)` of those items; the mark of the best line |
| vendors tied by title | the Quests part's NPC titles ending in Supply Officer / Quartermaster (the prototype's rule), selling something (`sellsBy`) |
| the character's standing | `env.rep[fid]` (Game.lua: `C_Reputation.GetFactionDataByID`, else `GetFactionInfoByID`, read only); worded with the game's scale (`FD.progress`) |

The reverse lists (faction -> quests, items, titled vendors) are one index built in slices (`FD.work`, about 110 slices of
1 to 2 ms, 75 ms in all on LuaJIT here; about 1.7 MB kept), kept while reputation pages are visited and let go
`WikiFaction.LIST_KEEP` = 30 s after the player leaves the section. Leaving mid-build cancels it (a stale work does
nothing); coming back builds anew. Without the Compendium part: the list says the part is missing; a faction page keeps
its name (the core's names), quests, items and vendors, with Side and Starts at "no data yet".

Hidden factions (the part's fourth round, 2026-12-13): the list holds the factions the part marks shown (its
corrected flag, the client's own) and does not hide (`hidden("faction", id)`: Zandalar Tribe 270, Brood of Nozdormu
910); a hidden faction's page is "Not known to be in WoW Forever". Every faction link leaves one out too: quest
rewards, needs and objectives (`WQ.visibleReps`), the quest table's Reputation column, an item's Reputation row, a
vendor's Needs column. No list of Candle's own. `FD.listed` is kept per part table (made again when the part loads
late).

## Different from the prototype

- No standing bar: the list and the info box say the word (and "500 of 12,000" in the box).
- The quests are a list of 25 with "show all", not pages of 25.
- The group sub-heads are not links to the parent faction (a list group's head is text); the tree's group lines are.
- "Rewards by standing" says "see the Items tab" as text, not a link (a link cannot pick a tab).
- The zone tool is All zones / My zone only: a zone dropdown needs a popup, and the Compendium has none yet (hard rule).
- The mark is a column of its own after the number (as the item pages); W marks Wowhead.
- A class quest's zone is its class group's name ("Paladin"), where the prototype said "no data yet".
- (Fixed by M1-050: the Compendium's search lists factions, the ready-made list's kind 5, and a click opens the page.)

## Not known, to check in game

- That `C_Reputation.GetFactionDataByID` / `GetFactionInfoByID` answer the total value (e.g. 13,150 for Honored 4,150)
  on Forever, and what they answer for a faction the character has not met (shown as the game gives it).
- That the icon `Interface\Icons\Achievement_Reputation_01` exists in Forever's client (a blank square if not).

## The Darkmoon Faire (owner's ruling M1-047-D1; Kobold DB's fifth round, 2026-12-13)

The part shows it (`hidden("faction", 909)` false); nothing in Candle hides a faction of its own. It is in the
reputation list and its page opens (Horde and Alliance; tabs Quests, Items, Vendors). Its four deck quests (7907,
7927-7929) are tied to it (150 each) but the data marks them "not in the game yet" (presence L5: a seasonal event), so
the one rule `Model.notInGameHidden` leaves them out of the list and the note counts them ("4 more are marked not in
the game yet"; the setting that shows such quests shows them). Items 0 and Vendors 0: no item needs a standing with it,
and its people (Lhara 14846, Professor Thaddeus Paleo 14847) are titled "Darkmoon Faire ...", not Supply Officer /
Quartermaster, so the prototype's rule ties none; they have their creature pages. Tested in wikifaction_test.

## Tests and pictures

`tests/lua/wikifaction_test.lua` (712 checks): logic only; the kinds and tree; the index in slices (time, memory, longest
slice); 14 real factions against the prototype's `data/factions.js` (80 % of quests, items, vendors; amounts, standings,
starts); the landing, show all, My zone, a group page; the standing from the stand-in game and "no data yet"; without the
part; in the window: loading lines, several pumps, tab and scroll kept, back keeps the tab, cancel on leave, freed after
30 s. Pictures: `python tools/picture.py compendium-rep-list | compendium-faction-page | compendium-faction-items |
compendium-faction-city | compendium-faction-parent | compendium-faction-empty`.
