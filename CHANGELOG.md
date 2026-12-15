# Changelog

What changed in each build, newest first.

## [Unreleased]

- Quest levels stay on the one-line rows longer than rewards; long card titles wrap again; dungeon and raid icons follow the game's own tag (from the review).

- Quest cards and rows at the right show the quest's level (and lowest level on cards), and elite, PvP, dungeon and raid quests carry a small icon there and on the quest tab (asked for in game 2026-12-15; not seen in game yet; the icons' art is assumed).

- A picked seller or trainer shows as a gold ring above the map's marks; a tab's search box lets go of the keyboard after any click elsewhere, in combat, when the character moves, or after 8 seconds idle (from the review). `/candle hub find` prints what the boxes' keyboard guards have seen.

- Each tab under the map has its own small search box; typing narrows that tab only, its count shows matches/all, and the top search is untouched (asked for in game 2026-12-14; not seen in game yet).
- On the Professions and Items tabs a seller's, dropper's or trainer's name is a link: a press marks that person on the map, moving to their zone if needed (asked for in game 2026-12-15; not seen in game yet).
- The Books group no longer takes in a mage trainer's quest; after showing a book, "Back to <zone>" returns the map; the map's mark and badge count a folded group as one row (from the review).

- Crowded quests fold into one row on the shelf: the books as "Books N of 38 handed in" with the three nearest always listed, and cloth hand-ins, corrupted flowers, writs and the like as one folding row each; the map shows one mark for a folded group (the design the owner picked 2026-12-15; not seen in game yet).
- Quest lists: quests that can never open go under Never, a row names both its level and its earlier quest, and the levels fit the wider font (from the review; not seen in game yet).

- Quest rows that run short of room now give up the money first, then the faction's name, then the experience, and keep where to hand in; a reputation loss is always shown.

- Right-click a monster or an item in the window (or an item's small "i" spot) for its wiki page or to copy its name; a new key, unset at first, opens the page of what is under the mouse (asked for in game 2026-12-14; not seen in game yet; needs a full game restart).

- The quest tab under the map shows each quest's level and lowest level in two narrow columns right after its name, and the reputation it gives (asked for in game 2026-12-14; not seen in game yet).
- "You can take" has four lists behind small chips: Can take, Not yet (with the reason on each row), Never (the other faction's quests last, foldable in one press) and Done N of M (asked for in game 2026-12-14; not seen in game yet).

- Quest cards and rows show the reputation a quest gives beside experience and money (asked for in game 2026-12-14; not seen in game yet).
- Quests ready to hand in elsewhere show the zone and the place in it on one tidy line (asked for in game 2026-12-14; not seen in game yet).

- Shift-clicking an item or recipe row with chat open should now put its link in chat on Forever; it opened the item's page instead (seen failing in game 2026-12-14; the cause is assumed and the fix is not seen in game yet). `/candle hub link` prints what the last shift-click did.

- Dungeon quests show a dungeon icon and the dungeon's name, and they get their own "In a dungeon" heading. On the map, their objective is marked at the dungeon's entrance (asked for in game 2026-12-14; not seen in game yet).

- Map hover counts now follow your kills without reopening the map (seen wrong in game 2026-12-14: 0 / 8 on the map against 6 / 8 on the card; the fix is not seen in game yet).

- While you move, Candle's window now fades further, but your arrow and your quests' marks stay bright (switch in Settings > Look; the first fade was seen in game 2026-12-14, this version not yet).

- Candle's map now also shows, a little dimmed, the quest marks and objectives of the zones next door where they appear on the zone's picture; switch it off with Marks → Neighbouring zones (not seen in game yet).

- Candle's window now turns see-through while your character moves (40% by default), so you can see where you are going; it is solid again when you stop or point at it. `/candle fade on | off | 10..90`, or Settings > Look (not seen in game yet).

- `/candle hub suggest` prints one line about the search suggestions' state, for when a click on one does nothing.

- Monsters under the map are now picture tiles: each monster's figure (or an icon of its kind), its level in colour, how many there are, and a yellow badge when one of your quests needs it. `/candle hub figures off` switches the figures to icons (not seen in game yet).

- The Professions tab no longer counts or lists recipes that drop anywhere in the world (the Items tab's rule); one quiet line says how many were left out. Its number on the tab is the same whether the tab is open or not.
- The Professions tab under the map is now a row of all twelve profession icons with how much each has here; click one to see its trainers, and the recipes sold or dropped here or what to gather, in green when you can use it and red when your skill is too low (not seen in game yet).

- The Items tab under the map now lists every real item you can get in the zone: icon, quality colour, who sells or drops it, price or chance. Kind chips filter it, clutter is tucked behind "left out" chips, the game's tooltip shows on hover, and shift-click puts the item's link in chat (not seen in game yet).

- Clicking a search suggestion in the one window now opens it. Before, the list closed the moment the mouse went down, so the click never arrived (seen in game 2026-12-14; the cause is suspected, not confirmed, until seen working in game).

- The one window shows much more at a time: smaller rows under the map (nine at the usual size, none cut in
  half) and smaller quest cards. Quests elsewhere are split into "ready to hand in" (green, with where to hand
  in) and "still to do" by zone with progress such as 2/5, and every quest line has a small track box. (Owner,
  seen in game 2026-12-14: rows too tall, finished and unfinished hard to tell apart, tracking a pain.)

- Monsters and NPCs follow your side. A capital's own people (auctioneers, bankers, innkeepers, guards) are no
  longer listed as monsters; the other side's people are counted under NPCs ("+218 Horde people, attackable"), not
  listed among the monsters; a creature the data gives no side is only guessed from its capital, a service, a
  guard's name or its kills (marked "~"), else left out and counted. The creature page uses the same rule.
- The one window opens larger and its map fills its column with no dark bands. The legend, the coordinates, the
  map notes and the Marks, Zoom and Full screen buttons moved to one line under the map, so nothing lies on the
  map but marks. The top bar is slimmer. (Owner, seen in game 2026-12-14: the map was too small and the buttons
  lay on it.)

- Monsters now lists only what your side can fight. A capital's own people are NPCs, the other side's people are
  listed after the monsters with their side, and guards, townsfolk and critters are counted in one line instead
  of listed. Seen in game 2026-12-14: Undercity showed 116 "monsters" that were its own townsfolk.

- New `/candle hub on|off`: tries the new one-window layout (top bar, our map, a shelf of tabs under it, your quests at the side, Compendium pages in the same window). Not finished and off by default; off is the window as before. Off-game only, NOT seen in game.
- The new window's top bar: home flame, back and forward, clickable World › continent › zone, a search box that searches when you press Enter, About this zone / Map, Settings and close (M1-061).
- Under the map, a shelf of eight tabs lists what is in the zone: quests you can take, quests you have, monsters, NPCs, items, gathering, professions, places, each with its count. A click opens a quest or a monster at the side, or its page; clicking a quest giver's mark narrows the quest tabs to that giver; the shelf folds (M1-062, M1-063).
- The Items tab lists what the zone's own creatures drop, each vendor as one row, and world drops as one line; the Professions tab lists the zone's trainers, recipes sold and herb and ore nodes. Both are worked out a little at a time so the game never stalls (M1-067).
- "Your quests" at the side lists every quest in your log as a card: finished ones under "Ready to hand in" with where to hand in, the rest under "Still to do here" with every objective, its count, bar and place, experience and money; other zones' quests as open rows by zone. Fold one card, a group, or everything; long names wrap instead of being cut (M1-064, M1-065).
- With the new layout on, Compendium pages open inside Candle's window with the Browse list at the left; Map and Back move between the map and the page, and the page keeps its scroll place. `/candle wiki` brings back the page you left (M1-066).
- On the new layout's map: Marks opens the marks menu, Zoom goes to 2x and back, Full screen sits beside them, a legend (take, hard for you, repeatable, hand in) at the bottom left and the coordinates at the bottom right. None of it takes the map's clicks or hides a mark (M1-068).
- The game's own map is plain again: our strip, panel, border, boss squares, Herbs/Ore dots and the candle button with its menu are gone. One "Compendium" button stays at its top left: with the new layout on it opens Candle's window on top at the map shown; with it off, the Compendium as before. `/candle map button` is gone (M1-069).
- Zone pages no longer list two closed raids under Places (Zul'Gurub in Stranglethorn Vale, Ruins of Ahn'Qiraj in Silithus).
- The chat copy box opens above Candle's window in every state.
- New layout (still off by default): Escape closes an open menu first, then the window, and leaves the game's map open. Closing tidies the search box, the tooltips and every part (M1-084).
- The new map window (`/candle hub on`): the map's buttons and legend sit on the map, the close cross is smoother, the quest table's columns match the design, and quests that give only reputation say so (M1-070).
- Typing in the new layout's search box now shows a short list of matches under it (creatures, items, quests, places, with a count for each); click one to open it, or press Enter for the full search (M1-073).
- With the new layout on, a quest you click opens Candle's own quest page beside the map in the dark look, with "< Your quests" to go back; Track, Share and Abandon stay at its foot (M1-074).
- With the new layout on, clicking a monster on the Monsters tab shows it beside the map: its name, level and place, what it drops and its quests, with Show on map, Open full page and back (M1-076).
- With the new layout on, pick a monster on the Monsters tab, or a herb or ore on the Gathering tab, and its places show as dots on the map. A line over the table says what is shown, with "show all" to clear it. "Show on map" on a gathering profession's page draws its nodes the same way (M1-072).
- With the new layout on, the small arrow beside World, the continent or the zone opens a list of places (quest counts beside each, a box to narrow it); pick one to go there (M1-071).
- With the new layout on, a dungeon's bosses are the first tab under the map, numbered like their marks, in place of the box over the map; picking one lights its mark, turns the map to its floor and shows it at the side (M1-077).
- The map's Marks menu now also switches party and raid members, spirit healers, flight masters, and towns and dungeon entrances; it and the Settings panel always show the same (M1-075).
- If Candle cannot put its pins on the game's world map, it no longer sets the game's own map pin by itself. One chat line says the pins are on Candle's map, and `/candle pins world on` tries again (M1-085).

- The Compendium's Map button, its Map line and the small map on every page now open Candle's own map at the place, with a red square around the spot until you change zone or close the window. They no longer open the game's map, so there is no second map. The Compendium button in Candle's top bar brings the page back. A place Candle has no map for says so in chat (M1-059). Off-game only, NOT seen in game.
- Candle's map: a right click on a quest mark goes out a map like anywhere else on the map, a click that slips a few pixels still counts, and a neighbouring zone or a city the game shows on a zone map can be clicked (M1-058). Off-game only, NOT seen in game; why a click on the map did nothing in game on 2026-12-12 is not established.
- `/candle view clicks` prints what the last six clicks on the map met, one click a line, so one look in game can tell why a click did nothing (`/candle view` alone prints its words and the same lines) (M1-058).
- Groundwork for the one window: thirteen new files (the hub's logic and empty placeholders). Nothing you see changes; the new layout stays off. Needs a full game restart, not /reload (M1-057).

- Removed data collecting nothing used (the client survey, the terrain probe, zone moves, the escort walk recorder, `/candle collect`, the dungeon probe, the icon sheet, the status words); the old saved parts are cleaned at load (M1-055; the owner's ruling M1-055-D1: "remove the 17"). The readings the database learns from and the character record stay. Restart the game: two files are gone from the list. Off-game only, NOT seen in game.
- The name is now spelt Kobold (Kobold's Candle, folder `KoboldsCandle`, and the Kobold DB folders it needs); it was spelt Kebold until 2026-12-13. Saved data is carried over: the old table moves to the new name at the first load (M1-054). Off-game only, NOT seen in game.
- The picture tool's `--saved` reads a saved file from before the rename too (`KeboldsCandleDB`; the new name first when both are in it); it used to show no data for one, silently (M1-054).

- The Compendium's search now marks the other side's quests "Alliance" or "Horde", and `/candle help` only offers `/compendium` and `/kc` when they are really Candle's (M1-050, second review). Off-game only, NOT seen in game.
- Chain numbers no longer slow the All quests table after every quest you take or hand in; The Tome of Valor and Lord Grayson Shadowbreaker show their chain again; `/candle chain` lists the same steps as the quest page; no chain name, filter or copy text names a raid not in the game (M1-056, second review). Off-game only, NOT seen in game.
- The Compendium's search: Class now finds quests and items, From is much faster, the Compendium lists both sides' quests, refining a search in the bar keeps its filters, creatures show their names, the NPCs door's line is no longer cut, and `/compendium` and `/kc` never take another addon's command (M1-050, after its review). Off-game only, NOT seen in game.
- Quest chains show one number everywhere: Scarlet Diversions is step 1 of 8 on its page, label, list badge, Chain column and `/candle chain`; the other faction's steps are shown greyed and numbered; chains in the closed raids no longer name the raid, and chains whose quests are all not in the game are hidden (M1-056, after its review). Off-game only, NOT seen in game.
- The Compendium opens on a home page of nine picture doors, each showing how many things its section holds (M1-050). Its search also lists factions, classes, races, professions, dungeons and raids and battlegrounds, and takes filters like `kind:item zone:"Western Plaguelands" level:20-30`. `/candle wiki` opens the home page; `/candle wiki <words>` searches; `/compendium` and `/kc` do the same. The quest board's level ranges follow the zone's monsters, and the quest table shows the game's quest marks. Off-game only, NOT seen in game; restart needed (two new files).
- Quest chains on the quest page and in the Compendium now follow the quest's own line: Scarlet Diversions is step 1 of 8 (it was 4 of 26); quests that only lead into a chain are shown as optional lead-ins, and a chain that branches off links to the other chain instead of joining it (M1-056). Off-game only, NOT seen in game.
- Dungeon pages list bosses in the game's own order; chest loot shows for The Seven, King Gordok and Prince Tortheldrin, and the Loot page lists a dungeon's chests. Trainers and items the game has no record of now show their level, faction, title or name (marked F: seen in Forever). The Darkmoon Faire is in the reputation list (owner, 2026-12-13: it is in Forever). Off-game only, NOT seen in game.
- Compendium, after the review of its newer data: dungeon pages show one player count, the group's (5; 10 for Blackrock Spire and Krol'dok Stronghold), not the map's cap; Candle's own Search opens zones in its Zone view again; a battleground's people include everyone found (Gaelden Hammersmith in Alterac Valley); a town's Side says "neither" where it is neither; Goldshire shows its people.
- A quest found by searching in Candle's window opens beside the search again, not on its Compendium page (a slip of the same day, caught by the end-to-end test before it reached the game).
- Profession pages list every recipe the database keeps, including ones your character knows whose items the game has no record of; an item with no name yet shows as "item <number>".
- The Compendium reads the newer Compendium data: raids and dungeons show how many players they take (Onyxia's Lair: 40); zones and places show their side and area level, and towns like Goldshire are pages of their own; fishing waters show their real names; spells show their school and races their capital; items show "Unique" and "Unique-Equipped"; factions not in Forever are left out everywhere; a creature's type carries a mark saying where it comes from. Fixed: Darkspear Islands found by search could open its zone page instead of its battleground page. Off-game only, NOT seen in game.
- Map layers: the Herbs and Ore buttons no longer show without the Compendium data; the switches never overlap and are always reachable (when there is no room above the map they sit in the panel); a layer with no switch showing turns off when the map closes.
- Compendium: a battleground card's name is now the link to its page (no repeated name); a class page's Trainers, Class quests and Class items open their tab; a dungeon, raid or battleground found by search opens its own page.
- Compendium quest pages: with the Compendium data part installed, a quest marked "not in the game yet" that is in your log no longer shows as "Not known to be in WoW Forever".
- Herbs and ore show on the game's map as dots: click a zone's map on a gathering page, or the Herbs / Ore button above the map (off until you switch it on; at most 300 dots a map, "+N more" in the strip). Profession pages gain the "all recipes" and "every node" links. The boss list beside the game's map now finds each boss's creature the same way the dungeon pages do. Off-game only, NOT seen in game.
- Compendium places, second round: cities and small zones show a level range worked out from their quests; dungeon floors and unnamed maps open a page; the atlas has Zones by level, a zone panel and hover marks; town services are grouped by service; "Under Attack" and off-map name-only creatures are left out. Off-game only, NOT seen in game.
- Compendium quest pages, second round: they now show every chain Candle knows, keep the quest state up to date as you take and hand in quests, count zones the way Candle does (repeatable quests included), and file Confront Yeh'kinya under Tanaris. Off-game only, NOT seen in game.
- Dungeon pages, second round: each boss now has its own page (abilities, drops, health, its place on the map), each dungeon a Loot page with slot and armour filters, the list a Zone picker; Scholomance's floors show their boss marks; a boss is linked to a creature only when the match is sure (City of Dalaran's Mana Elemental no longer opens a same-named creature elsewhere). Off-game only, NOT seen in game.
- Compendium class pages, second round: races in the info box link to their pages; same-named class quests are told apart ("The Symbol of Life (Dwarf)" and "(Human)"); "no data yet" fits its columns; armour taught no longer depends on the game's language; a talent the game does not know still gets a tooltip. Off-game only, NOT seen in game.
- PvP pages, after their review: battlegrounds shown as cards again with every line; Alterac Valley's People now lists who stands inside (Grunnda Wolfheart first); a seller's goods in item order; the first visit no longer stalls a frame; your rank points are read from the game's own currency. Off-game only, NOT seen in game.
- Profession pages, after their review: 245 recipes whose product or a material the game does not know (Season of Discovery leftovers among them) are no longer listed; two fishing waters no longer carry a dungeon's name.
- Dungeon and raid pages, after their review: without the Compendium data part the six closed raids are no longer listed; the note on what "~" means for drops is right; the "Boss fights" note no longer says abilities have no data.
- Place pages, after their review: a flight's destination now opens its town (Crossroads), and the atlas's dungeon count no longer includes battlegrounds.
- Class pages, after their review: class quests with no zone now show their quest log category (e.g. Paladin).
- Quest pages, after their review: they no longer say "not in the game yet" for a quest in your log or one you handed in.
- The Compendium has class and race pages (M1-049): a page per class with its talents and their text, its spells with
  the game's own text, trainers, class quests and class items, and a page per playable race with its classes and
  racial traits. Off-game tests and pictures only, NOT seen in game; a game restart is needed (new files).
- Kobold's Compendium: place pages. Places lists Eastern Kingdoms and Kalimdor with their zones by level and their
  towns; a zone page has its places, quests, creatures, people and gathering nodes, its flight points and dungeon
  doors, and the map; a town page shows who stands there, its services, the quests given there and the flights from
  it with the measured times (M1-043).
- The Compendium has quest pages (M1-044): each quest with its level, side, giver and turn-in, rewards and choices
  with their items, XP, money, reputation, objectives with how many, where it is taken and done, getting there, its
  chain, its text and the giver's other quests; a quest table with level, side, type and state filters; progress by
  zone and the endgame chains. No Track, Share or Abandon here. Off-game only, NOT seen in game; restart needed (new
  file).
- The Compendium has profession pages (M1-045): a Professions page with your professions and all twelve, and a page
  for each: recipes by skill, the materials most used, trainers by zone; for gathering what it gathers and where, the
  nodes of a zone with its map; every recipe with the skill to learn it and where it is learned; every node, creature
  or water. Nodes are listed, not yet marked on the map.
- The Compendium has dungeon and raid pages (M1-046): a list of the 28 open dungeons and 3 open raids by level, and a
  page for each: where its door is, players, levels, lockout, the floor map with the bosses numbered on it, the
  bosses in order (each opens its creature page), each boss's drops, the monsters and quests inside. Closed raids do
  not appear; boss abilities and dungeon keys say "no data yet".
- The Compendium has PvP pages (M1-048): the PvP page shows your rank, kills, honor and marks read from the game,
  the four battlegrounds known in WoW Forever (Alterac Valley, Arathi Basin, Darkspear Islands, Warsong Gulch) with
  their levels, team size, way in, factions and your standing, the marks of honor, the 24 battlemasters, and a Rewards
  tab with each faction's goods by side and the 28 rank titles. A battleground's page has the game's description, who
  gives its quests and who sells, the picked seller's goods with prices, its quests, and a box with its brackets, map,
  mark, entrance and factions. Scoring, mark costs, rank rewards, deaths and rank points say "no data yet". Off-game
  tests and pictures only, NOT seen in game; a game restart is needed (new files).
- The Compendium has Reputation pages (M1-047): the list of factions grouped as the game groups them (Horde, Horde
  Forces, the other Horde factions, Alliance ..., Steamwheedle Cartel, Either side; "show all" adds the rest), with
  how many quests and items each has and your standing, or where your race starts; and a page per faction with the
  game's description, Quests (zone, level, reputation each gives), Items (grouped by the standing they need, their
  price and what a vendor pays) and Vendors tabs, and an info box with its side, where each race starts and your own
  standing read from the game. Off-game tests and pictures only, NOT seen in game; a game restart is needed (new files).
- Compendium creature and item pages now follow the approved design: one Drops block with small heads (When killed,
  Skinning, Pickpocket), each item once with its best-known chance, 15 lines then "show all"; empty Quests, Sells and
  Teaches blocks are hidden; gear has its own layout (How to get it, Used in, its set, other pieces of the same slot,
  durability) and a lockbox shows what opening it gives. The 3D figure hides when scrolled out of view and is cleared
  on leaving the page; a tooltip the game never sends stops being retried; the big lists are sorted bit by bit and
  freed half a minute after you leave them.
- The test command `/candle wiki probe` is gone, with its test folder (KoboldsCandle_ProbeLoD: delete it from the
  game's AddOns folder too). Its answers are recorded; the answers it saved are cleared from the saved file at the next
  login. `/candle wiki` still opens the Compendium. A game restart is needed (a file left the addon).
- The Compendium's panel on the game's map no longer lies over the action bars: where there is no room below the map
  it goes beside it (right of it, or left when the quest log is open), else it becomes a one-line strip with a More
  button that opens the place's page, else only More shows in the strip above the map. The panel itself no longer
  takes clicks; only its links and buttons do.
- On a dungeon's map the bosses link to their creature pages (the boss links opened an empty page before); a boss
  whose creature is not known is plain text. Bosses are numbered in the game's order, in the list and on their marks.
  On a dungeon's second floor the panel lists the whole dungeon's bosses, that floor's first, instead of "no boss
  list", and the marks are that floor's. Off-game tests and pictures only, NOT seen in game.
- With the Compendium data part installed, an item's "Dropped by", "Contained in" and "Sold by" lists no longer name
  creatures that are not in WoW Forever (Mageroyal listed Zul'Gurub's and Ahn'Qiraj's creatures), a creature's drops
  and goods leave such items out, and a craft that needs a left-out material is no longer listed (review of M1-053).
- Candle now reads the new Compendium data part (KoboldDB_Compendium) when it is installed (M1-053). Search and the
  pages leave out what is not known to be in WoW Forever: Ragnaros, Hakkar, Kel'Thuzad and Lord Kazzak are no longer
  found; Onyxia and Confront Yeh'kinya still are; the part's own junk list replaces Candle's temporary one for
  creatures and items. Creature facts are ready for the pages: type (where the game's table has one), which side it is
  friendly to (corrected), the nearest named place, the levels, health, melee and mana measured in WoW Forever, XP a
  kill gave, the spells it casts with their school and cast time, boss fights seen, and the original game's armour,
  resistances and respawn (marked as not seen in Forever). Items get armour, DPS and durability. Creatures the quest
  data lacked now have their names ("creature 123" rows are named). Skinning, mining and other gathering rows use the
  part's own table of what each spell is done on instead of a guess (two of the guess's answers were wrong). The big
  drop, vendor, quest and recipe lists come ready-made, so opening a page is about 7 times faster. Without the part,
  everything works as before. Off-game tests only, NOT seen in game; a game restart is needed (new folder).
- The zone list (the zone picker, At my level, the All quests zone filter, search) no longer offers the raids that
  are closed in WoW Forever: Ahn'Qiraj, Blackwing Lair, Molten Core, Naxxramas, Ruins of Ahn'Qiraj and Zul'Gurub.
  Under Raids only Onyxia's Lair, Hyjal Summit and The Barrow Deeps remain; every dungeon stays. This needs the new
  Compendium data part installed; without it nothing is hidden. Confront Yeh'kinya, the one quest of those raids
  that is in the game, is still listed in Tanaris, where it starts. A jump link at the top of the picker whose group
  is empty ("Unconfirmed") is no longer drawn at all, instead of greyed. Off-game tests and pictures only.
- The Compendium has real creature and item pages (M1-039). A creature's page shows what it drops (with the
  chance, where the number comes from, and what a vendor pays), skinning and pickpocketing, its quests (starts, ends,
  objective of, which side), what it sells and teaches, where it stands, its dialogue, and a box with its figure, its
  zone's map, how each side sees it and what it does. An item's page shows the game's own tooltip of the item, who
  drops it and how often, what it is gathered or opened from, who sells it, what makes it and what it is used in, and
  its quests. "NPCs and monsters" and "Items and gear" now list every name. Search results and links open the pages.
  Pages open at once and fill in as the data is read; a page not known to be in WoW Forever says so and nothing else.
  New files, so restart the game. Off-game tests and pictures only, NOT seen in game.
  Fixed in its review: a beast the database wrongly listed as friendly to both sides (Stonetusk Boar) is a monster
  again once the Compendium data part is installed; no empty "spell nil" line under Abilities; a quest's side is the
  quest's own (it said "both" for most) and same-named quests carry their tag; a chance of 10% or more is a whole
  number as in the prototype ("35%"); a dungeon creature no longer shows "-1.0, -1.0" as its coordinates; a skill of
  0 on a trainer's list says "none"; a page whose data stops coming no longer keeps working every frame.
- The Compendium's map (M1-036): the game's own map now has the Compendium around it. A strip above the map window
  shows "Kobold's Compendium", where you are (Azeroth > Kalimdor > The Barrens, each a link) and Compendium and Search
  buttons; a parchment panel below it (or beside it when only there is room) lists the zone's quests, flight points,
  dungeons and places, or a dungeon's bosses with their floors, and follows the map as you click around. Boss marks
  sit on a dungeon's map; hover for the boss, click for its page. Nothing of the game's map is covered or changed;
  with the map maximized there is no room, so only the Compendium button shows.
- The Compendium's Map button now opens the game's map (with the above), not Candle's own window.
- The Compendium's map, after its review: a dungeon or raid not known to be in WoW Forever gets no boss list and no
  boss marks, and is left out of a zone's dungeon list. If its drawing fails five times it switches itself off for the
  session and says so once (the game's map is untouched). Zooming the map no longer re-reads the zone's lists each step.
  "Show on map" never turns the game's map during a fight, even when the map was already open. The probe's
  `/candle wiki probe map2` is withdrawn: copying the game's map window would pull the game's own quest log into it.
- "Show on map" (clicking a page's small map) now also turns the game's map to that place, with your OK (out of
  combat only; if the game ever says "Interface action failed because of an addon", it will be switched off again).
- A page's info box shows a small map of the place with a mark and the coordinates; clicking it opens the game's map
  and says the place. Turning the game's map to the place waits for your OK.
- The wiki probe can no longer leave a map running that errors every frame: the first error hides it and stops its
  scripts. New one-off trial `/candle wiki probe map2` (a second map from the game's map template, 20 seconds).
- `/candle view` lists the last clicks on Candle's own map and what each met (for "a click does not change maps").

- Caught up with the shared database's refresh of 2026-12-11 to 12-13: the list of quest ids to ask the game about
  (`MineIds.lua`) was made again, so it no longer names ten quests the data now ships. The tests' pinned numbers
  follow the new data (Hyjal Summit and The Barrow Deeps are raids now, no "Unconfirmed dungeons" group, the six
  closed raids have no boss list or floors, new quest counts); no other addon code changed.

- Kobold's Compendium window, after its review: the Browse list on the left scrolls with the mouse wheel when it is
  longer than the window (a section with many lines, a small window), and the page you are on stays in view. Pages
  can now have tabs (a class's Overview, Spells, Talents; a faction's Quests, Items, Vendors), each with its count;
  the tab you chose is kept when you go back to the page. Rows can carry a small icon (an item's, a spell's, a
  class's; a blank square when the game has none), item names and item page titles take their quality colour
  (darkened to read on the parchment), and a row of small buttons above a block picks one choice (a dungeon's
  floors). A link that names a version of a page (Horde side, heroic) now opens that version. The Compendium now
  sits above the game's map (its pins could show through before), and Escape closes the Compendium first, leaving
  the map open; a second Escape closes the map. The arrows and dots (› « » ·) become > << >> - if your font does
  not draw them. Not seen in game yet.
- Compendium page facts (not drawn yet): skinning counted by WoW Forever players now shows on a creature's page, in
  its own Skinning block (Stonetusk Boar: Light Leather 34.72 % of 72 corpses), and likewise pickpocketing, mining and
  herb gathering from a corpse. On an item's page every source is named from the right list (Longsnout no longer shows
  as "Abercrombie's Crate"), and a creature not in the data shows as "creature 123" instead of a blank. A page asked
  for again jumps the queue, a closed page can be stopped, a damaged data file gives "could not be read" instead of an
  error, and the first drop index of a session no longer has one slow 7 ms slice.
- Search finds everything the database holds, not only what quests touch: every creature and person (about 7,200),
  every item (about 25,000, armour and weapons included, in their quality colours), every quest (about 5,600) and
  every zone, grouped as Quests, Creatures and people, Items and Zones, each with its count and "Show all". Exact
  names come first, then names that start with what you typed, then a word that starts with it, then the rest;
  within that, people and items that quests use first, then by level or quality. Typing more letters only looks
  through what the last search found, so each letter after the third is quick. A click on a result opens its
  Compendium page once that kind of page is built; until then it does what it did before (a quest opens beside the
  list, a person or an item unfolds). The search list is built a little at a time the first time you search. Quests
  that are not in the game yet are still found, greyed (question M1-038-D1 asks whether to leave them out). Not seen
  in game yet.
- Search, after its review: test and leftover names (about 1,760: "TEST Ragnaros Hammer", "Monster - Mace, Thrall's
  Hammer", "Deprecated Elwynn Trout", "PvP Tower Credit Marker") are no longer found; real names that look alike
  ("Test of Faith", "Old Murk-Eye") still are. The closed raids' bosses and loot (Ragnaros, Hakkar, Kel'Thuzad) are
  still found until the Compendium's list of what is not in WoW Forever ships; the search will leave them out as
  soon as it is installed, without a change here. "Show all" under Quests lists every quest found again (all 1,126
  for "the"), as it did before the search was widened; the other groups list their best 200 and say so. A data part
  that loads after the search was first used is now searched from the next search on (it used to need /reload).
  A zone in the results opens as a Compendium place page by its map number, once that page is built.
- Kobold's Compendium has a window now (a first frame, no real pages yet): a "Compendium" button beside Candle's
  candle button on the game's map, another in Candle's own window's top bar, and `/candle wiki` open it. One window
  in the parchment look of the HTML prototype: a top bar with back and forward, the path of pages (each step can be
  clicked), a search box (Enter hands the words to Candle's search), Map (Candle's map window for now) and close; the
  Browse list of sections at the left, which folds into a thin strip; the page at the right. Every section opens a
  page that says it is not built yet; the pages come with the next tickets. Escape closes it. Needs a game restart
  (three new files). Not seen in game yet.
- The Compendium's window after its review: it shrinks to fit a small screen instead of hanging off the edge; a long
  linked name on a page is cut at its column instead of running into the box beside it; a page whose facts arrive
  bit by bit can be redrawn as they come without jumping back to the top or folding its lists. Not seen in game yet.
- What the coming Compendium's pages will list (`WikiData.lua`, not shown anywhere yet): for a creature, its levels,
  rank, where it stands, what it drops (with the rate and where each rate is from: counted in WoW Forever, seen in
  WoW Forever, or the original game's), what it sells, what it teaches, its quests and its dialogue; for an item, who
  drops it, what holds it, who sells it, which crafts make or use it, what it teaches and its quests. The lists the
  data does not keep ready ("what does this creature drop") are gathered a little at a time, never more than about
  2 ms of work at once off-game, so opening a page should not freeze the game. Needs a game restart (a new file).
  Review fix: a quest that is the same for both sides was marked "Alliance only" on these lists (every quest without
  a separate Horde record, so nearly all of them); now only a link that one side alone has is marked with that side.
  Not seen in game yet.
- The list for the coming Compendium (`WikiList.lua`, not shown anywhere yet): columns of text, numbers, money,
  links and icons, sorted by a click on a column's title, a scroll bar and the mouse wheel, a text too long for its
  column shown whole on hover, a line when there is nothing to list, a "1 to 50 of 2,319" line, and the short form a
  page uses ("show all 108 drops"). It keeps the same few row frames however long the list is (10,000 rows tested).
  Needs a game restart (a new file). Not seen in game yet.
- The Compendium's list after its review: scrolling it now leaves almost no memory for the game to clear up (about
  0.2 KB a step instead of 17 KB, measured off-game), so dragging the scroll bar should not cause small pauses. A
  tooltip now follows the row under the pointer when the wheel scrolls the list, instead of describing the row that
  was there before. A column title too long for its column is cut with "..." and shown whole on hover, instead of
  running into the next title. Not seen in game yet.
- A test command for the coming Compendium, `/candle wiki probe` (throwaway, look only): it asks the game whether a
  data part can load only when first needed, whether links in a line of text can be clicked, whether the game's own
  map can be shown inside a window of ours, how much memory the Kobold DB parts take, how long building "what does
  this creature drop" takes, whether tooltips and creature pictures work for things far away, and how fast a search
  over 41,500 names is. It saves the answers; `/candle wiki probe show` prints them. Steps in `notes/wiki-probe.md`.
- The wiki probe after its review: question 1 now uses a small throwaway folder, `probe/KoboldsCandle_ProbeLoD`, that
  the owner copies in by hand, instead of editing a Kobold DB part's `.toc`; the map in the test box now records every
  click and wheel turn on it; a second `map move` typed while one runs no longer loses the first one's record, and
  running the probe again keeps the move test's record. Not seen in game yet.
  Needs a game restart (a new file). Not seen in game yet.
- The wiki probe's test box now also tries our own marks and a dungeon's floors on its second map (never on the
  game's own map window): three gold squares through the game's own pin system and three blue plain squares (does
  each show, stay put when you zoom and drag, take a hover and a click, go away on another map), and Maraudon's two
  floors shown one after the other, with the game's floor list if it works there. New Pins and Floors buttons (each
  also runs once by itself), and a saved list of yes / no answers. Not seen in game yet.
- Candle now asks the game to load the item, crafting, drop and text parts of Kobold DB (`KoboldDB_Items`,
  `KoboldDB_Crafts`, `KoboldDB_World`, `KoboldDB_Text`) before itself when they are installed, for the coming
  Wiki view. They are optional: Candle loads as before without any of them. One command in the kobold-db
  workshop, `python build/install_parts.py --go`, now copies every built part and Candle into the game's AddOns
  folder (without `--go` it only shows what would change and each folder's size). Needs a game restart.
  Not seen in game yet.
- Quests that are not in the game yet are hidden. The raids' armour hand-ins, the Ahn'Qiraj war effort, the
  legendary weapons and the like (612 quests today, by the data's own mark) no longer show on the map, the
  minimap, the zone lists, At my level, the All quests table or in any count. Search still finds them, greyed,
  with "not in the game yet" beside them, and the quest's own page says so with the reason. Settings, "The list",
  has a new switch, "Show quests that are not in the game yet" (off at first), that brings them back everywhere.
  A quest in your log, or one you have handed in, is always shown. When a patch opens content and the data is
  refreshed, the quests come back by themselves. Needs the newest `KoboldDB_Quests` folder; `/reload` is enough.
  Not seen in game yet.
- Boss marks: the newer boss data places the bosses of Blackmaw Hold (7) and Alcaz Prison (5), so those two
  dungeons now show boss marks like the other new dungeons (44 marks in eight dungeons). Only The Shaper's Terrace
  still has the line that nobody has recorded where its bosses stand. No code changed for this: the test and the
  picture that expected no places in those two were brought up to date.
- Quest marks inside dungeons. In the 26 original dungeons and raids Candle now marks, on the dungeon's own map
  and on the right floor, where a quest's giver or hand-in person stands (when they stand inside) and where the
  targets of the quests in your log are, in the same colours and with the same Marks menu and tracking rule as
  outdoors. Every such place comes from the original game's data and says so when you point at it: it has not
  been seen in WoW Forever. A creature that stands in more than 8 places inside gets no marks; the quest's page
  names it instead. In the dungeons new in Forever a boss that one of your quests asks for says "Wanted for" and
  the quest's name when you point at it. Needs the newest `KoboldDB_Maps` folder and a game restart. Not seen in
  game yet.
- A second way to see Blackrock Spire and Scholomance. After their painted floors the Floor button now offers
  "Whole dungeon, from the minimap": the same dungeon put together from the minimap's own pieces, with every
  placed boss marked on it (11 and 12). Scholomance's bosses, which cannot be put on its painted pictures, now
  say "on the minimap view" in the boss list, and clicking one turns the map there. The painted floors still
  open first and are unchanged. Wailing Caverns does not have this view yet. Not seen in game yet.
- Boss marks in the original dungeons and raids. The 26 old dungeons and raids now show a ring on their painted
  maps for each boss with a known place, on the boss's own floor: 165 bosses on a certain floor, 41 more whose
  floor is not certain (a fainter ring on each floor it could be on). The boss list says each boss's floor, and
  clicking a boss there turns the map to its floor and lights its ring. Pointing at a ring says where the place
  comes from: other players (not confirmed by us) or the original game's data (not seen in WoW Forever). The 12
  placed bosses of Scholomance are listed as "not on this map" until it is known which of the game's two
  Scholomance pictures is the right one. Needs the newest `KoboldDB_Maps` folder and a game restart. Not seen in
  game yet.
- White blocks on a new dungeon's map (seen on City of Dalaran) can be taken off. Hold the mouse over the block
  and type `/candle dungeon hide`: the piece on top goes away and the map is drawn again. `/candle dungeon piece`
  only names the pieces under the mouse; `/candle dungeon show <number>` or `/candle dungeon show all` puts pieces
  back. What you hide stays hidden after `/reload`. The blocks are the game's own pictures that are white, so
  Candle cannot find them by itself; not seen in game yet.
- The first boss marks. Six of the dungeons new in Forever (City of Dalaran, The Drowned City, Excavation Site:
  Wetlands, Ruins of Lordaeron, Krol'dok Stronghold, The Hall of Thanes) now show a mark on their map for each
  boss somebody has a place for, 32 in all. The mark is a pale hollow ring with a dot, unlike the filled marks of
  places Candle is sure of. Pointing at one names the boss and says that other players met it here and that we
  have not confirmed it; it also says when the boss was seen in one fight only, or that it walks. Pointing at a
  name in the boss list lights its mark, and pointing at a mark lights its name. A boss with no place is greyed
  in the list with "(not placed)". The Marks menu has a new switch, "Dungeon bosses", and the "?" key explains
  the ring. Blackmaw Hold, Alcaz Prison and The Shaper's Terrace keep their list and the line that nobody has
  recorded where their bosses stand. The places are from Efficient Games (EG Link), credited in `NOTICE.md` and
  in each mark's hover. There is still no mark for where you are. `/reload` is enough if the `KoboldDB_Maps`
  folder with the boss places is already installed. Not seen in game yet.
- A dungeon's or raid's map now has a list of its bosses beside it: a small box at the map's left edge, under the
  floor button, with the game's own boss names in the game's own order. It shows for every dungeon and raid the
  game names bosses for (43 of them), whether its map is painted, made of minimap pieces or missing. While nobody
  has recorded where a dungeon's bosses stand, the list ends with a line saying so; no boss is marked on the map
  yet. In a small window a long list (Blackrock Depths has 21) shows the names that fit and counts the rest: a
  bigger window shows them all. The list never covers the floor and zoom buttons or the words at the map's foot,
  and clicks go through it to the map. It needs the optional folder `KoboldDB_Maps` with its new boss file
  (**restart the game** after copying that folder in); without it Candle is as before. Not seen in game yet.
- The quest page now shows a small picture of the quest giver, at the right of the page's head under the title.
  It appears about a second after you open a quest, and only when the game has that person loaded, which in
  practice means a giver in the zone you are in; for anyone else the page looks exactly as it did, with no empty
  box. A quest given by an object or an item has no picture, and neither has a page whose head has no free room
  beside it (a long "Not yet" reason, for example): no text is ever moved to make room. Settings, Look: "A
  picture of the quest giver" turns it off. The figure itself has not been seen on the page in game yet.
  A changed file only: `/reload` is enough.
- `/candle survey faces`, the test boxes that showed whether the game can draw a person for Candle, is removed:
  it gave its answer on 2026-11-26.
- Candle's map now zooms much deeper and shows the real ground. Zoom into a zone (from 2x in the usual window)
  and the painted map is replaced by the game's own minimap pictures of that ground, which are far sharper. The
  wheel then goes past 4x, down to a view about 150 yards across (32x in Durotar, 20x in Elwynn Forest). Zoomed
  in, all the ground shows, explored or not; far out the painted map is as before. Dragging still stops at the
  zone's edge. Marks, pins and your arrow stay on the same spot of the ground. Continents and the world are as
  before. It needs the optional folder `KoboldDB_Maps`; without it the map is exactly the map it was. No picture
  is shipped: Candle holds only a list of which of the game's own pictures goes where. Not seen in game yet.
  **A new file (`Terrain.lua`): restart the game.**
- Zoom close to a cave the game painted a map of (Skull Rock, Fargodeep Mine and 37 more) and that painted map
  appears on the cave's place. Where a cave has two floors, only the first is shown for now. Not seen in game yet.
- Two new rows in the Marks menu: "Detailed terrain" (on) turns the sharp ground on and off; "Caves" (off) draws
  the 248 caves the game painted no map of, from minimap pictures. "Caves" is off because one cave tried in game
  only partly joined; it stays off until one has been compared in a cave you can walk. `/candle terrain` says
  what the map is drawing; `/candle terrain painted off` hides the painted cave maps.
- The map sets new ground pictures a few at a time (12 a frame) and keeps the ones still on screen while you drag,
  instead of setting them all at once, which cost one slow frame in the test of 2026-11-26.
- The test command `/candle terrain probe` is more honest. `missing` no longer reports a rounding difference as a
  way to spot a missing picture. `zoom` and `drag` now keep the pictures that stay on screen and count the new
  ones that come in while you drag, with the frame times right after; before, they set every picture again on
  every move.
- Credit added in `NOTICE.md`: where each ground square and cave picture goes is from OpenMap's data tables.

- A low level (grey) quest you already have now has a yellow icon: a yellow "!" while it is in your log and a
  yellow "?" under Completed when it is ready to hand in. Its name stays grey. A grey "!" is now only on a low
  level quest you have not taken. The same in the All quests table, on the quest page and in "Needs and opens".
  The map is as before: a grey "?" there still means "in your log, not finished". Not seen in game yet.
- The 18 "Ashenvale Mission" quests no longer turn up in a search. They come from another version of the game
  and are held back, like the "Duskwood Mission" ones, until one is seen offered in game. The data holds 5,644
  quests (5,662 before).
- The new dungeons' maps now show the ground too. Ruins of Lordaeron and Excavation Site: Wetlands, which had no
  map, get one made of their ground squares (9 and 39), and City of Dalaran, Blackmaw Hold, The Drowned City, The
  Shaper's Terrace and Krol'dok Stronghold get the ground under their buildings and caves. Nothing could check
  these 146 ground pieces off-game: a green or empty square on one of these maps is a wrong piece to report. A
  wrong ground square is left out and the rest of the map still shows. `/candle dungeon status` says how many
  ground pieces a map has. Not seen in game yet.

### Fixed (2026-11-24, after the wave 2 review; off-game tests only, not seen in game; `/reload` is enough, no new file)
- `/candle dungeon turn` now really redraws the dungeon map. Before, it said it had turned the pieces and the
  picture stayed as it was, even after picking the dungeon again (P2-030).
- The pieces of a new dungeon's map are now told their small turn first and their quarter turn last. On some game
  clients the old order throws the quarter turn away, which would have drawn every piece turned wrong. Whether
  Forever is such a client is not known: The Hall of Thanes is the map to look at first (P2-030).
- One map piece the game refuses no longer makes all seven new dungeons say "this game client did not take a map
  piece by its file number" until `/reload`. Only the dungeon that piece belongs to says so (P2-030).
- Flight masters on Candle's map no longer believe an old saved list of "known flight points". Only a list read
  from an open flight map by the new rule counts, for this character and for your other characters of the same
  side. An old list could show the other faction's flight masters as "you know this flight point" (P2-035).
- The Escort label on the quest page now names the switch its path hangs on: "... if "Where your quests'
  objectives are" is on in the Marks menu". With that switch off no path is drawn, and the label used to say it
  was (P2-032, and the recorded paths of P2-047).
- Tests made stronger, nothing a player sees: the escort test now looks at the dots on both maps; the battleground
  changes have a test; a test loads Candle without the `KoboldDB_Maps` folder; the tests that compare with Kobold
  DB's list fail instead of quietly passing when that list is missing; the count of quests that can only be told
  apart by their id is held at today's numbers (Horde 47, Alliance 52).
- Housekeeping: a broken leftover test copy (`tests/lua/_wm_dbg.lua`) is out of the repo, and the full Windows path
  of the workspace is gone from 18 notes and scripts (`../kobold-db` instead). `CLAUDE.md` still has one.

### Added (2026-11-24; off-game tests only, not seen in game; `/reload` is enough, no new file)
- Candle can now learn the path of an escort quest the original game's data does not know (P2-047), which is all
  14 escort quests new in Forever and 8 old ones. While you do such a quest, Candle notes where you stand every few
  seconds (only when you have moved about 5 yards), from the moment you accept it until the game says it is done.
  It only looks. If the quest fails, is abandoned, or you log out in the middle, nothing is kept. What is saved is
  positions and numbers only: no character name and no realm. `/candle collect` shows a line "Escort walks
  recorded". After that saved file is imported in the workshop and the data folder is rebuilt, the quest draws
  its dotted path like the others, and the hover of the badge at its end says "The path was recorded in Forever:
  one player's own walk, so it is rough." instead of calling it the original game's. A path from the original
  game is never replaced by a recorded one. Nothing changes on the map until a first walk has been recorded and
  imported.

### Added (2026-11-22; off-game tests only, not seen in game; needs the new data folder `KoboldDB_Maps` installed beside the other three and the game restarted)
- Maps for the dungeons new in Forever (P2-030). The game has no map picture for them, so picking one in the zone
  list showed nothing. Candle now puts the map together from the minimap's own pieces that are already in your
  game, laid out with TerrainWorldMap's data (MIT, credited). Seven of the nine get a map: The Hall of Thanes and
  Alcaz Prison whole; Blackmaw Hold, The Drowned City, The Shaper's Terrace, Krol'dok Stronghold and City of
  Dalaran show their buildings and caves only, without the ground between them. Ruins of Lordaeron and Excavation
  Site: Wetlands are outdoor places with no such pieces and say so in plain words. As on the other dungeon maps
  there is no "you are here" inside. If the game refuses the pieces, the map says so instead of drawing squares.
  If pieces sit crooked against their neighbours, `/candle dungeon turn` turns them the other way. Without the
  `KoboldDB_Maps` folder everything is as before.

### Fixed (2026-11-22; off-game tests only, not seen in game; needs the rebuilt Kobold DB folders installed and `/reload`)
- The zone list's dungeons, raids and battlegrounds (P2-040). Each dungeon and raid is now listed once: Dire Maul
  was listed four times, Blackrock Depths twice, and the Sunken Temple a second time as The Temple of
  Atal'Hakkar. Gnomeregan is under Dungeons and Molten Core under Raids. Alterac Valley, Arathi Basin and Warsong
  Gulch have a heading of their own, Battlegrounds (after Unconfirmed dungeons, with its own jump link), and
  their quests are labelled PvP instead of Dungeon or Raid. What is a dungeon, a raid or a battleground now comes
  from the game's own map table instead of from how the quests were tagged.
- Gnomeregan, Uldaman, Zul'Farrak and Razorfen Kraul now list their own quests (22, 29, 12 and 6). 66 of them had
  been filed under the zone outside the door (Dun Morogh, Badlands, Tanaris, The Barrens); a quest whose giver
  stands in that zone is still listed there as starting there. No quest was lost: 5,662 before and after.
- The Deeprun Tram is no longer listed as a dungeon (the game does not call it one); it is under Other.
  "Onyxias Lair" is spelled "Onyxia's Lair".

### Added (2026-11-22; off-game tests only, not seen in game; needs the rebuilt Kobold DB folders installed and the game restarted: one new data file)
- Escort quest paths (P2-032): an escort quest now shows the path the escorted person walks, as a dotted line in
  the quest's colour on Candle's map and on the game's map, with a badge where the walk ends. It shows while the
  quest is tracked, and while the quest is open in Candle's quest box even before you take it. 39 quests have a
  path: 31 of the 39 original escort quests and 8 more quests where someone walks the same way. The paths are
  the original game's (from the CMaNGOS classic-db, credited in NOTICE.md); none has been compared with a walk in
  WoW Forever yet, and the badge's hover says so. The 14 escort quests new in Forever and 8 original ones have no
  path: the map draws nothing for them and the Escort label on the quest page says "No path is known for this
  one". Where the escorted person is on the path is not shown: an addon cannot read that.

### Added (2026-11-22; off-game tests only, not seen in game; needs the rebuilt Kobold DB folders installed and the game restarted: one new file)
- "Getting there" (P2-035): a quest's page now says in words how to reach it, under "Starts at" (or under "Turn in"
  once the quest is in your log), for example "Getting there: fly from Undercity, Tirisfal to The Sepulcher,
  Silverpine Forest, then walk north, about 900 yards." A person unfolded in the search shows the same line. It
  names only flight points your character knows, says to walk when no flight gets you closer, and draws nothing:
  no arrow, no line on the map. Until you have opened a flight map at a flight master it says to do that once.
- Which flight points you know is now read only from the flight map's own marks at a flight master. The old way
  counted every flight point on the continent, the other faction's included, so what was saved before is not
  used and is replaced the next time you open a flight map.

### Changed (2026-11-22; off-game tests only, not seen in game; needs the rebuilt Kobold DB folders installed, then `/reload`)
- The record-by-record test now compares with what Kobold DB ships today instead of a frozen copy from before the
  data moved (owner, P3-018-D2), so it no longer fails after every data change. Tests only.
- Named quest chains ("Onyxia's Lair attunement" and the 20 others) no longer show "~" after the name (owner,
  P3-016-D6). The names stay. This comes with the rebuilt Kobold DB; nothing in Candle's own code changed.
- 119 more quests show once the rebuilt Kobold DB is installed (P3-035): the real quests the second sweep
  (`/candle mine more`) found and nobody listed, such as "An Epic Ride" and "Swift as the Wind". 12 of them have a
  giver so far and 11 can be shown on a map; the other 107 are found by search and sit under "No zone recorded"
  until their givers are read. Quests of this group that share a name ("Just Compensation" 18 times) are told
  apart by their id for now. Nothing in Candle's own code changed: the list of ids for `/candle mine more` was
  made again (1,712 ids to 1,593), and one test's limit was raised from 30 to 85 to fit the same-named quests.

### Added (2026-11-22; off-game tests only, not seen in game; one new file: restart the game)
- `/candle terrain probe`: a look-only test for the zoomable map with caves (P2-031, step 1). It draws test
  pictures from the game's own files in a box in the middle of the screen, so you can say whether ground pieces
  and cave pictures draw, how deep the map could zoom, and whether dragging 64 pieces stutters. It changes nothing
  in the game and saves what it read for the next step. What to type and what good and bad look like:
  `notes/terrain-in-game.md`. Three of its lines need numbers sent to you first.

### Fixed (2026-11-22; off-game tests only, not seen in game; `/reload`)
- Quest text no longer shows "$N" where the game writes your character's name (P2-046). Five quests in today's
  data carry that marker (Prison Break In, Order Must Be Restored, The Ancient Leaf, Into The Maw of Madness, The
  Calling). The quest page now also fills in the game's markers for class, race, a line break and a word that
  depends on your character's sex. The stored data and the search are unchanged.

### Fixed (2026-11-22, review of wave 1; workshop scripts, tests and notes only: nothing a player sees)
- `/candle survey faces` no longer says "3 boxes in the middle of the screen" when it could make none, or "nothing
  is targeted" when it could not read your target. The id list for `/candle mine more` is now built against the
  live quest list, not a frozen copy (the file came out the same). The two workshop scripts say in one sentence
  what is missing when the Kobold DB folder is not there. The faces test now fails when any of its guards is
  taken out. The model survey's date in the notes is corrected to 2026-11-17.

### Fixed (2026-11-22; off-game tests only, not seen in game; `/reload`)
- Typing in a search box no longer loses letters or stutters (P2-044). The top search box could put an older text
  back over what you had typed since, and it searched and redrew the window at almost every letter; it now searches
  once, 0.3 seconds after you stop, and never rewrites what you are typing. The zone list's "Type to narrow the
  list" box no longer redraws the list inside every key press.
- A quest the game's quest log shows green no longer shows grey in Candle (P2-045; Coolant Heads Prevail, level 37,
  at level 44). Grey is now decided by the quest's level against your level and the game's grey range, in the list,
  the "Low level" group, the search and "At my level". Candle no longer believes the game's per-quest "trivial"
  answer first, which called that quest grey.

### Changed (2026-11-22; off-game tests only, not seen in game; `/reload`)
- The quest list beside the map (P2-043): quests in your log that are not finished are one stack, lowest level
  first, with no person headings. Quests ready to hand in have their own section, "Completed", grouped by the person
  you hand them in to. A quest's ! or ? is yellow whatever its difficulty and the name keeps the difficulty colour.
  "In your log", "Completed" and "You can take" now show - when open and + when folded, like the other headings.

### Added (2026-11-21; off-game tests only, not seen in game; `/reload`)
- `/candle survey faces`: a look-only test for "a picture of the person on the quest page". It shows a row of
  numbered boxes for 15 seconds (you, your target, and quest givers from the data) and you say which ones show a
  figure. Nothing is on the quest page yet: the two earlier tests loaded no model (`notes/faces.md`).

### Added (wave B, 2026-11-20; off-game tests only, not seen in game; three new files: restart the game)
- Candle's map zooms with the mouse wheel (up to 4x, about the cursor) and pans by dragging; a double click or the
  "Zoom, reset" chip goes back to the whole map. A "Full screen" button. The cursor's and your coordinates in the
  status line. `/candle view` says what the window and the map are doing.
- Party and raid members on Candle's map, class coloured, with their names; spirit healers while you are dead;
  flight masters (the ones you know brighter); towns and dungeon entrances. `/candle people status | on | off |
  <layer> on|off | names auto|on|off`. (`People.lua`)
- Quest marks on the minimap: quest givers, turn-ins and the places of your tracked quests near you; the quest
  open in Candle keeps its nearest place on the minimap's edge. `/candle mini on | off | status`, `/candle mini
  radius <yards>` and `/candle mini indoors auto|in|out` if the marks sit too far in or out. (`MiniMarks.lua`)
- Inside a dungeon whose map the game gives, Candle's window shows it, with a floor chip; when the game gives no
  position there, the map says which named area you are in. `/candle dungeon` (with `status`, `watch on|off`) is a
  look-only probe of what the game answers inside a dungeon. (`Dungeon.lua`)
- A way to the game's own map while the map key opens Candle: when Shift + the key is in use, Candle sets Ctrl,
  Alt, Ctrl + Shift or Alt + Shift, the first free one, and says which; and a "Game's map" chip beside "Marks"
  (not in combat).
- Chests, plants and other objects get "Needed for" tooltip lines by name (the game gives no object id).
  `/candle tips status` says why no line was added and names things to hover.

- The original dungeons' and raids' own maps in Candle's window, drawn from the game client's files (nothing is
  shipped). Inside one, the window opens on its map with a floor chip and "back to <zone>"; pick a dungeon in the
  zone list to see its map from anywhere. Inside a dungeon the game has no map for, Candle says so.
  `/candle dungeon art` (with `show <name> [floor]`, `mini`, `hide`) asks the client which map tiles it has.

- Zone list: the five dungeons new in Forever (Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Drowned City,
  The Shaper's Terrace) with their quests, and a group "Unconfirmed dungeons" after Raids for fourteen instances
  in the client's table that nobody has confirmed are live; their header says "unconfirmed".

### Fixed
- **Wave C, found by the review before anyone played it** (2026-11-21; off-game tests only, not seen in game):
  - Typing in a filter box, pausing, then typing again sent the next key to the game (a digit pressed an action
    button, W/A/S/D moved you). A box you are typing in now keeps the keyboard until you click elsewhere, press
    Enter or Escape, or the menu closes. The number filters take more than three digits (XP, money).
  - The zone list's filter box took every key the moment the list opened; now only a click in it does, and Enter
    with nothing typed no longer picks the first zone.
  - A double click on "Clear..." in the settings cleared them before the question could be read: "Keep them" now
    appears where "Clear..." was, and clicks are ignored for a moment after asking.
  - A filter in the list could hide a quest in your log; your log is always shown now, and the list says so.
  - "Mark done" was offered in the first seconds after login, before the game said which quests you have done; and
    a quest you had marked done stayed done when the game later said it was not. The game wins now: the quest page
    says so and offers "Clear my mark".
  - A search asked the game to load hundreds of item names and searched again after each one arrived; a search is
    now spread over frames and never asks for item names.
  - All quests lost its place and showed rows half-judged whenever you tracked, took or handed in a quest; it now
    keeps the rows, their order and your place until the new count is whole. At my level does the same.
  - `/candle table` and `/candle find` could open on the Zone view; a closed window now always opens fresh, on
    exactly what you asked for.
  - A popup (a menu, the column picker, the settings) left open when another one opened could close the newer one;
    the window's catcher could be left over the game when a popup was asked for while the window was closed.
  - The graph's whole chain could be dragged only between the boxes, and jumped back to the open quest at every
    quest event.
- A click on a name in the zone list (and in the Marks menu) did nothing: the click went to the frame behind the
  list. Names now light up under the mouse and pick the zone.
- An error behind a click is now said once in chat and saved, instead of being lost.

- Flight masters from the shared data addon on Candle's map: a zone shows its flight points before any flight map
  has been opened (the data addon now ships the client's 101 flight points).

### Fixed (wave B)
- A key press that reached Candle with an unexpected button name did nothing and the key was never given back.
- `/candle reset` now gives the map and quest log keys back at once (after combat if in combat).
- `/candle keys status` keeps the last press across a `/reload` and tells "no press reached Candle" from "a press
  arrived but the window did not change".
- A `/candle survey` run no longer drops the dungeon, keys and tooltip records.

### Changed
- Workshop only, nothing in the addon: `tools/consider.py` (and its test) now reads the live quest records in the
  kobold-db workshop instead of Candle's old frozen copy, and `tools/make_mine_ids.py` reads the client's quest
  table from there too. Same output as before for today's data.
- **Wave C** (2026-11-21; off-game tests only, not seen in game):
  - The zone list reads like a quest log: one line per quest (name, what is left or who gives it, level, XP), with
    compact and roomy sizes in the settings; "You can take" starts with quests near your level, quests far above
    you after them, low-level ones folded at the end; the chain badge has a chain sign and says "step 1 of 2".
  - The window's top bar: Zone, All quests and At my level, the search box in the middle, Settings, Full screen and
    a small X in place of the wide Close. The key under the map is a "?" beside Marks. The status line starts with
    the quests in your log and says the date of the quest data.
  - Typing in the search box opens the Search view (quests, people, items, zones) instead of narrowing the list;
    clearing it goes back to the view you were in.
  - The other faction's quests are left out of Search, All quests and At my level by default, and each says how
    many it left out; in All quests the Side chip brings them back.
  - A long quest chain on the quest page opens at the step in front of you, two steps each side ("Show all N
    steps"). "Pin on map" is a small button like the page's others.
- A quest ready to hand in shows a yellow "?" whatever its level (grey while not finished, blue for a
  repeatable one); the quest's name keeps its level colour.
- Your body on Candle's map uses the game's own corpse picture at the game's size (24).

### Added
- **Wave C: views, search, filters and settings in Candle's window** (2026-11-21; off-game tests only, not seen in
  game; seven new files: restart the game):
  - "All quests": every quest in one table, sorted by any column, with a column picker and the filter bar (level,
    zone, state, labels, chain, side; the rest under "More filters"); a click opens the quest beside it.
    `/candle table`.
  - The Search view: quests, people, items and zones that match, eight of each with "Show all"; a person's quests
    unfold under them and a small "map" opens their zone on them; an item lists the quests that need or reward it
    and where it is got; a zone (dungeons and raids too) opens its map. `/candle find <text>`, `/candle find status`.
  - "At my level": the zones with something for you now, grouped by continent with dungeons and raids last, each
    unfolding to its quests. `/candle level` (`print`, `status`).
  - The filter bar, in the zone list's head and in All quests: chips with menus, an x on each, Clear all.
  - A Goals section at the top of the zone list, saying what is still in each goal's way.
  - On a quest's page, under its title: "Set as goal", "Hide this quest", and "Mark done" for a quest the game
    cannot tell Candle about. They change only Candle's own saved data.
  - "Needs and opens" on the quest page: what a quest needs and what it opens, as a small picture; a click opens a
    quest; "Show the whole chain" can be dragged sideways. `/candle graph <quest id>`, `/candle graph status`.
  - The settings panel (the Settings button, or `/candle settings`): the keys, tooltip lines, which marks show on
    each map, people and places, the minimap marks and button, row size, the "soon" distance, the level-up line,
    marks as art or glyphs, the data's date and Clear settings.
  - The zone list shows done / total per zone, has a filter box at its top and jumps to Dungeons, Raids and
    Unconfirmed.
  - Quest, item and zone names in your client's language where the game has them; on a Russian, Korean or Chinese
    client Candle's text uses the game's own fonts (not seen; the English client is unchanged). `/candle lang`.
  - `/candle view show <view>` and `/candle look view <view>`.
- Every `/candle` command's chat lines are saved (`collect.said`, the newest 40 commands, each replaced when
  typed again), so a status or debug answer can be read from the saved file after a `/reload`.
- **Candle's own window as the quest and map screen (wave A of `notes/own-window-plan.md`, 2026-11-19; off-game
  tests only, not seen in game; four new files and one removed: restart the game).**
  - The map key and the quest log key can open Candle's window: `/candle keys quest | map | both | off`, off by
    default. Your saved bindings are untouched and off gives the keys back at once. After switching on, press the
    key once to confirm it; `/candle keys status` shows confirmed or not yet, what each key does now, and what
    waits for combat to end. Shift + the key opens the game's own window when that combination is free. If a
    press does not open or close the window, Candle gives the keys back by itself and says why. Keys are set only
    out of combat and given back in battlegrounds and arenas. (`Keys.lua`)
  - Track / Stop tracking, Share and Abandon for a quest you hold, in a row at the foot of the quest's page.
    Track uses the game's own tracked state and reads it back; when the game does not take it Candle says so, and
    it keeps a list of its own only when the client has no call for it. Share is greyed with its reason. Abandon
    only ever shows the game's own "are you sure" (the "items will be destroyed" one when the quest has items),
    after reading back that the game selected and marked the quest named; anything that cannot be checked is
    refused with "use the game's own quest log for this". Shift-click a held quest's row to track it.
  - The quest page of a held quest shows the quest's own description, "This quest has failed.", the time left on
    a timed quest and "Requires <money>", each only when the client answers.
  - "In your log, elsewhere" is grouped by the zone your quest log files each quest under, ready quests first;
    each zone folds by itself and its name goes to that zone's map; the section is still one line when folded.
    The list's head shows how full your log is ("19 / 40 in your log"). Tracked quests have a gold strip.
  - Candle's own map shows where your tracked quests' objectives are and their turn-ins, exactly as the marks on
    the game's map, with the same hover text. With nothing tracked only quests you can take show; a quest ready
    to hand in always shows its "?"; the quest open in Candle shows its places while it is open. A "Marks" button
    on the map chooses what shows. (`Marks.lua`, one model for both maps)
  - Tooltip lines on the game's own tooltips: "Needed for <quest> 3 / 10" on an item, a creature or an object a
    held quest still needs (also "drops <item>" / "contains <item>"), and "Starts <quest>" on an item that starts
    a quest. At most four lines, once per showing. `/candle tips on|off|status`, on by default. (`Tips.lua`,
    `TipIndex.lua`)
  - `/candle quest status`, `/candle keys status`, `/candle tips status`, and a `tracked:` line in `/candle map
    debug`: what the client answered for every call these features use.
- The quest box says where each unfinished objective is got, right under it ("Found in Xavian Waterfall ·
  Ashenvale", "Drops from ... ~10% · The Barrens (+2 more)"); hovering an item objective shows the game's own item
  tooltip with every source under it.
- `/candle map debug` has a line for the panel beside the map (what it lists, how far it is scrolled).
- Quest marks on the game's own map: quest givers, turn-ins for your log, and where your quests' objectives are,
  with a candle button on the map to choose what shows (`/candle map`, `/candle map debug`). Three new files:
  restart the game.
- Candle's list and quest box as a panel on the outer right edge of the game's map window, following the map
  shown (`/candle panel`).
- `/candle survey map`, `map status`, `map off`: a look-only probe of the game's map window and quest log (its
  parts, the map's zoom, three test squares and a box, blocked-action events, the quest log walk), saved under
  `collect.survey.map`.
- A section "Might be for you" for quests whose requirements Candle cannot check (profession skill, reputation,
  specialization, no giver recorded); they left "You can take" and are off the map. Profession skill is read from
  the game when it answers.
- Quests in your log that Candle has no data for are listed, with the game's own objectives.
- Your character on Candle's map: an arrow where you stand, turned the way you face, as on the game's world map;
  it follows you while the window is open, and shows on a continent map too.
- `/candle minimap on | off`.
- The quest box lists each objective on its own line with how many you have ("3 / 10", ticked when done), from
  your quest log, else your bags for items you have not been asked for yet; the row's tooltip shows the same.
- The rebuilt window (`/candle look`): the zone's map with the game's quest marks per quest giver, the zone's
  quests as cards with kind symbols and chain parts, one count, search across zones, the quest box on parchment
  (`Skin.lua`, `Window.lua`, `notes/window.md`). The game must be restarted (two new files).
- `/candle icons`: every picture the window may use, found or missing; `/candle marks art | glyph`.
- Picture scenes candle-list, candle-quest, candle-marker, candle-icons, candle-glyph, candle-noart,
  candle-noart-icons; `tests/lua/window_mock.lua` (172 checks).
- `View.lua`: the logic under the rebuilt window: each quest's mark (take, turn in, in progress, locked) and
  colour (the game's difficulty colours, blue for repeatable, red only when your level is too low), kind symbols,
  chain part, the zone list's sections and one map marker per quest giver (`notes/view.md`;
  `tests/lua/view_test.lua`, 80 checks, both factions on the real data).
- Picture tool: `python tools/picture.py <scene>` draws a Candle window off-game as a PNG (a stand-in client
  with real geometry, `tests/lua/picture_client.lua`; scenes in `tests/lua/picture_scenes.lua`;
  `notes/picture.md`), with a layout report; `--under` overlays a real screenshot. Test
  `tests/py/test_picture.py`.
- The third look test (`/candle look`): the list grouped by the map's numbered circles and by quest giver, each
  row with its type and objectives (cut with "..." and whole on hover), the quest's chain in the quest box, the
  map's top and bottom bands (zone, done / total, levels; a key).
- Same-named quests are told apart by a short tag (chain part, race, class, choice, giver ...) wherever a quest
  is named, and variants for another race or class are left out of lists (`Model.distinct`, `Model.questTag`,
  `Model.taggedName`, `Model.sameName`, `Model.objectiveSummary`).
- Quest data snapshot from QuestieDB (commit 4dbb824): 5,535 quests, 6,996 NPCs, 1,026 objects, 3,826 items and
  121 zones and categories in 4.5 MB, with a view for each faction and, per value, where it came from.
- Reward items, money, reputation, missing XP and type tags (elite, dungeon, raid, PvP) from Wowhead's Forever
  quest lists.
- The quest rules: whether a character can take a quest and why not, XP at every level bracket, type labels,
  chains (what a quest needs first, what it opens), zone counters and quest-giver hubs.
- Chat commands: `/candle quest`, `/candle zone`, `/candle count`, `/candle chain`, `/candle find`.
- The window: a rail of pages (Now, Zones, Goals, Search, Settings, placeholders for now), a details split, a
  minimap button and a key binding.
- `/candle survey`: records what the Forever client can tell an addon about quests, maps, flight paths and models.
- A fog-free map table built from the Forever client's own map tables (45 maps), and Candle's pin art.
- Build and test runner (`tools/build.py`), GPLv3 licence, NOTICE and README.
- The Zones page: every zone, dungeon and category with its done / total and level range, grouped by continent,
  and a table of the zone's quests (level, level needed, XP at your level, rewards, labels, where they start,
  state) with Show, My faction, Hide ignored and Find; quests by hub, "starts here" and repeatable sections.
- The quest details pane: what a quest needs (each requirement answered, the quests before it, all clickable),
  XP at every level, what it opens, where it starts and ends with Pin on map, objectives, rewards, its chain,
  and where every value came from; Mark done, Ignore and Set as goal. A quest looks the same in every list, with
  a right-click menu to mark, ignore, set as a goal or pin its giver.
- Candle's own map: world, continents and zones drawn fully explored from the game's own map pieces; click a
  zone to open it (right click goes up), each zone shows its done / total, quest givers as dots grouped by hub
  with their quests on hover, and one NPC's walking route on request.
- Map pins: "Pin on map" puts a candle-flame pin with a letter, coloured by kind, on Candle's map and (a
  setting, on by default) on the game's world map; at most 100 a character; `/candle pins`, `/candle pins
  clear`; plain square pins as a fallback.
- The Now page: what you can take, have in your log, can turn in and will soon reach where you stand, every
  zone with quests at your level, and a collection log of done / total overall, per continent and per group.
- The Search page and `/candle search <text>`: quests, people and items with the quests they start, end or are
  needed for, and zones. Counters fill in over a few frames so the game never stalls.
- One chat line when you gain a level ("Level 27: 5 more quests open to you"), with a switch in Settings, and
  Settings cards for the Soon window, My faction, Hide ignored, map pins, collected data and resetting.
- The Goals page: pin quests as goals and see each one's next step, what is left, what it would lock you out
  of and why it may be out of reach; every chain of three or more quests by zone with its progress and a
  checklist that shows what each step opens. 21 named chains (attunements, keys, class quests, legendaries, the
  new zones' story lines), names marked `~`. `/candle goal`, `/candle goals`, `/candle copy <chain or quest>`.
- A quiet collector that records what your game shows about quests (givers and where they stand, rewards, XP
  at turn-in, which quests a giver offers), explored map pieces, zone crossings on foot and flight points;
  `/candle collect` and a Data card in Settings. A player's own readings show at once.
- `tools/import_collected.py` folds saved files into `collected/` and writes suggestions (prerequisites, XP by
  level difference, giver positions, hub names, unknown quests) for review; the build lays the hard facts over
  the data as "game".
- Reward and choice item names (2,862 of 2,882), so rewards no longer read as item numbers.
- The Web page: a quest's neighbourhood (two steps each way) or a whole chain drawn as a web, left to right in
  the order the quests are done, boxes in the colours the lists use, one junction where "one of these" meet,
  exclusive choices marked. Drag, zoom, Fit, Expand one level at a time, at most 150 quests with a note. A click
  opens the quest in the details. `/candle web <quest id or name>`, `/candle web chain <quest or chain>`;
  "Show as a web" on a chain on the Goals page and a Web button on a quest's chain line.
- Where a quest's objectives are: under each objective, the NPC or object itself, or for an item the mobs it
  drops from (with their level), its vendors and the objects it is found in; each with its zones and the number
  of known spots, the zone you stand in first, folded when there are many. "Place not known" or "not recorded"
  when the data has nothing (about a quarter of objectives today).
- Pin on map for an objective: one pin with up to 25 of its spots, spread over the area, on Candle's map and the
  game's world map; Unpin or Remove pin takes all of them away. `/candle pins` lists it as one line.
- `/candle mine` reads every quest from the game itself (title, level, tag, group size, repeatable, objective
  text, reward XP and money, reward and choice items) into the saved file, a few a second, without taking or
  changing anything; `mine stop`, `mine status`, `mine again`, `mine rate <n>`. A sweep can be stopped and
  continued, and a lower character can fill in the full XP a higher one could not be told.
- What a sweep read shows at once in the game as "from the game", under what you saw yourself at a quest giver.
  Reward XP counts only when the character that asked was not above the quest's level.
- `tools/import_collected.py` folds the sweep into `collected/mined.json` and writes `collected/mined-report.md`:
  every title, level, XP, money, reward item, choice and tag where the game disagrees with the shipped data, and
  XP by level difference measured from the sweep. The build lays those readings over the data.
- The game's own readings from the first survey and two characters' play are in the data (7 quests, giver
  positions, hub names).
- `/candle survey` also asks the game about items, spells, factions, currencies, NPC names and every map by id,
  and says in numbers what came back.
- `/candle mine more` reads the 1,712 quest ids the game client lists and Candle does not ship, a few a second,
  saved apart from the shipped quests' readings; `/candle mine status` reports both sweeps.
- `tools/make_mine_ids.py` writes that id list (`KoboldsCandle/MineIds.lua`) from the client's `QuestV2` table.
- Quests to consider, the derivation: exceptions per zone (a quest done in another hub's area, a prerequisite
  from another zone, a quest that sends you back after a far turn-in, a lead-in that is lost), worked out from
  where objectives' spawn points cluster; the hand-written add / drop table; the logic that keeps only the rows
  that still matter to a character. Not shown in the addon yet.
- Query logic for the coming Table view (`Query.lua`): filter every quest by zone, level, level needed, XP,
  state, labels, side, giver, hub, reward item, money, reputation, chain, not yet seen in Forever, quests to
  consider and text; sort by any of 20 columns; worked out a few quests a frame so the game never stalls.
- `/candle look`: a test window in the new look beside the old one: one zone's quests as two-line rows and the
  picked quest's page, with switches for three looks (Slate, Parchment, Candlelight), the text size and the
  fonts the game has, and a sample sheet. It changes nothing in the game or the old window.
- Drop chances: under an item objective each monster shows its chance (`Drops from Riverpaw Outrunner (level
  9-10), ~40%`), the likeliest first. The figures are the original game's (through QuestieDB), marked `~`, for
  10,140 of 17,282 item and monster pairs.
- New labels: what a quest asks for (Kill, Collect, Use an object, Explore or event, Reach a standing, Cast a
  spell, Deliver, Talk to), "Ends in <zone>" when it is turned in in another zone than it starts in, and
  "Returns" when a later quest of its chain brings you back to where it starts.
- `tools/fetch_dbc.py` downloads the Forever client's own tables from wago.tools (58 on disk: quests, items,
  spells and recipes, zones, flight paths, factions) for the builds to read.
- A tick box on every quest in your log, at the right end of the row's second line: click it to track or stop
  tracking the quest without opening it. Filled means tracked. Its tooltip says what a press does, and the row's
  tooltip now mentions it beside the shift-click. Not seen in game.

### Changed
- The quest list reads like a quest log: quests ready to hand in are grouped under who takes them; a quest in
  progress says what is left ("4 / 8 Kill Screeching Harpy +1 more"); "You can take" is grouped by area, nearest
  first when you stand on the map shown, low-level quests last.
- On the maps a person who takes a quest you have not finished is a grey "?" (it replaces the three dots); a ready
  quest is the yellow "?". In the list and the quest page a held quest that is not finished is a "!".
- The quest box shows a set of quests as a list: a short label ("1. One of these 40 quests"), then one line per
  quest with its mark, its name and under it who gives it and where; the list folds after eight ("Show all 40");
  each line lights up under the mouse and opens the quest on a click. The same for Before this, Opens,
  Requirements and Keep in mind.
- Objective places are badges in their quest's colour with a sign for what you do there (kill, loot, use or open,
  talk to, go to), on both maps; the key under Candle's map names the kinds shown. A tracked row's strip takes that
  colour; hovering a row rings its places, hovering a place lights its row.
- Your body is marked on Candle's map when you are dead (`/candle map debug` has a `body:` line).
- Opening Candle's window always starts fresh: your current zone, the list, no quest open, no quest giver
  filter, no search. Only `/candle look quest | zone` and a click on a mark on the game's map keep what they
  asked for. Both keys open it the same way.
- A click on Candle's map that is not on a quest giver shows every quest again (the same as "show all").
- A quest in your log that the game files under another zone is listed under "In your log" on a map where it is
  handed in or has an unfinished objective (The Warsong Reports on Ashenvale), with "listed under <zone>".
- A scrolled list shows rows cut at its edge instead of leaving them out, and its scroll bar is wider.
- Candle's panel beside the game's map lists the zone's quests in your log first (it left them out).
- The window follows you to a new zone unless you picked one since the last zone change; scrolling, typing and
  reopening no longer redraw the map; the search waits for you to stop typing and looks in other zones from three
  letters. Picking a zone clears the search; Escape closes the zone picker before the window.
- The window's right column is a panel other frames can hold (`State.lua`, `QuestSheet.lua`, `Panel.lua`,
  `WindowEntry.lua`: four new files, restart the game).
- Every quest giver and ender gets its own map marker; same-named quests are told apart in lock reasons, chain
  names, chat and goal lines.
- The window is the only window: `/candle` opens it (`/candle look` too), as do the key binding, the addon
  compartment entry and the minimap button. Restart the game (a new file, `Box.lua`).
- The window's search also matches who or what starts a quest ("painted hide" finds Terrors From the Deep).
- A quest in your log that is not finished is marked with three dots; "?" now means only "ready to turn in".
- The quest box's objective lines start at the left edge (count, tick, name).
- The "not yet" mark is Candle's own padlock in the quest's colour (the game's tinted padlock was unreadable in
  game); "in your log, not finished" is the "?" at half strength (the game's in-progress picture was a row of
  dots). `/candle icons` shows the two game pictures that are no longer used, marked as such.
- The third look test moved to `/candle look3`.
- The look test's quest box: the state is an icon and words, Pin on map is a button, XP and money use the game's
  icons and number font, reputation is a plain line, requirements are kept apart from notes ("Keep in mind").
- The quest data moved into the shared database addon Kobold DB: install the folders `KoboldDB` and
  `KoboldDB_Quests` beside `KoboldsCandle` (its `.toc` now names them as dependencies). Nothing in the data
  changed: every record is the same as before.
- The data build (dump, Wowhead's facts, the game's readings, chain names, the map reveal table) and its inputs
  moved to the kobold-db workshop; `tools/build.py` now runs the tests and finds the data addon (`KOBOLD_DB`).
- XP above a quest's level now follows what Forever really gives: full up to 5 levels above, 80% at 6, 60% at 7
  and 50% from 8 levels above on (the original game's 40, 20 and 10% steps are gone). Measured from the game's
  own answers for 2,173 quests; these figures no longer carry `~`.
- The first full sweep of the game is in the data: 280 XP figures (dungeon quests give 1.5 to 2.4 times what
  Wowhead listed), money for 604 quests, 386 objective texts, 23 titles and 7 tags (Upper Blackrock Spire's quests
  are dungeon quests) now come from the game itself.
- `/candle look` is now the second look test: Candle's map with a numbered circle per group of quest givers, the
  zone's quest list beside it, and the picked quest drawn as the game's own quest page (parchment, the game's
  quest fonts, reward items as buttons) with More details underneath. Two frames to compare, Game style and
  Flat. The first test's looks, sizes and sample sheet are gone.
- A quest's XP is kept as the base figure the game works from and shown rounded the way the game rounds it, in
  full and above the quest's level (The People's Militia: 900 in full, 460 at half). Measured from a second sweep
  by a level 1 character; the data now reproduces all 6,647 XP readings of both sweeps exactly.
- The second sweep is in the data: full XP comes from the game for 4,474 of 4,821 quests; 101 more Wowhead
  figures corrected (The Defias Brotherhood gives 6,200, not 2,600).
- A quest whose level follows the character asking (Battle of Warsong Gulch) keeps its shipped level and XP.
- A sweep's empty answer removes nothing: the game lists no choice rewards for a quest you are not on, so reward
  and choice items are only added or confirmed, never taken away.
- The survey also checks the event the sweep stops on.
- Quest data refreshed from QuestieDB 1.1.2 (commit e1652ce, 16 November): 5,543 quests, 7,011 NPCs, 1,028
  objects and 6,538 items, with newer giver positions, quest fixes and XP figures.
- Raid and Dungeon labels and zone kinds follow Wowhead's quest tags (Zul'Gurub and Ahn'Qiraj are raids), and
  quests get Elite, PvP and World event labels from the same tags.

### Removed
- Candle's panel beside the game's map (`WorldPanel.lua`, `/candle panel`): the owner did not want a side panel.
  A click on a Candle mark on the game's map opens Candle's own window at that quest giver.
- The old window and its pages (Now, Zones, Goals, Web, Search, Settings), the quest pane and its buttons (Mark
  done, Ignore, Set as goal, Web, Pin on map for objective spots), the Character dropdown, and the look tests
  (`/candle look3`). Commands removed: tab, print, window, size, skin, ui, search, web, look3.
- `KoboldsCandle/Data*.lua`, the data scripts in `tools/`, `collected/`, `wowhead/`, `seed/` (now in kobold-db).

### Docs
- `notes/own-window-plan.md`: Candle's own window as the quest and map screen, opened by the map and quest log
  keys when switched on, with Track (decided the evening of 2026-11-19, nothing built). The side panel on the
  game's map window is to be retired. The hard rule in `CLAUDE.md` now allows share, abandon and track from a
  button the player presses (nothing by itself; accept, hand in and the arrow stay out).
- `notes/overlay-plan.md`: Candle on the game's own map window, in stages (decided 2026-11-19, nothing built).
- `notes/review-2026-11-19.md` (code review, what is missing against the game's quest log and map and against
  Questie, a critique of the window, a proposal in four tiers) and `notes/feature-inventory.md`.
- `notes/looktest3.md`; `tests/lua/names_test.lua`.
- Proposals for the owner: `notes/kobold-db-proposal.md` (one shared database for every Kobold addon) and
  `notes/quests-to-consider.md` (per-zone advice rows).

### Fixed
- **From the code reviews of 2026-11-19** (six reviews, 87 findings; `_agents/own/review/`; off-game tests only):
  - A quest in your log is never hidden as another race's or class's variant, so the log count matches the rows.
  - A log quest of another zone leaves this zone's "In your log" as soon as its objective here is finished.
  - Objective lines are matched to the game's by name, longest first and whole words ("Boar" no longer takes
    "Wild Boar"'s count).
  - A spawn the data marks (-1, -1) is "place not known": never a known spot, never a dot on either map;
    "(+N more)" under an objective counts every other zone.
  - Candle's marks on the game's map refresh once a frame for all the map's signals; a zoom re-places them and
    merges once it stops (it was a full redraw on every frame of the zoom). Every part of a mark keeps its size
    at every zoom. The right button's pass-through is never asked for in combat. Over the cap the least useful
    marks are dropped.
  - The zone picker drew every zone name on one line in the off-game pictures; each line has its own place.
  - A window build that failed half way stayed on screen; it is hidden, said once, and tried again up to 3 times.
  - A quest opened just before the window is shown is kept; crossing a zone border no longer closes the quest
    you are reading; picking the zone shown brings its map back from the continent.
  - Dragging the minimap button put it at a wrong angle.
  - Typing in the search no longer rebuilds the map's marks.
  - The first quest state of a session no longer builds the whole name index at once (102 ms off-game); profession
    skill answering 0 for every line is not believed alone.
- Candle's marks on the game's map showed in cities only: on a zone map they were drawn under the game's explored
  area. They, the goal flames and the candle button now take their drawing level from the game's own pin levels.
- The candle button on the game's map sat under other addons' buttons at the map's top left corner; it is now
  beside them and above the map's pins.
- A quest in your log shows as in your log even when done before (repeatables) or marked done; a failed quest
  says Failed; quests under a folded header in the game's log stay in Candle's.
- An empty completed list right after login no longer shows done quests as takeable.
- Walking, reputation gains and searching no longer rebuild the lists; a giver whose first place was "not known"
  no longer loses its real place.
- The player arrow kept still after the interface was hidden and shown; an error was printed on every repaint; on
  a client whose language lacks Candle's fonts the text falls back to the client's own.
- Look test: "Before this" in the body font; "Met Gone once you take X" and "Not judged Lead-in done" shown
  under Requirements.
- A quest whose parent quest is finished, or whose every possible prerequisite was closed by the other choice,
  now shows "Locked out" instead of "Locked".
- "Locked out: you took X" when X is in your log (it said "you did").
- A lead-in quest you already did, or one your character cannot take, no longer warns "take it first or lose it"
  on the quest it leads to.
- A locked-out quest's line names the lock-out, not a level it also misses.
- The data build stopped with the complete Wowhead file; it now builds (3 more NPCs, 7 more quest givers).
- The 43 library quests are listed and counted once per faction (Stormwind for the Alliance, Undercity for the
  Horde), not in both capitals.
