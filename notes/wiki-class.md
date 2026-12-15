# Compendium: class and race pages (M1-049)

`WikiClassData.lua` (logic, reads Kobold DB) and `WikiClass.lua` (logic, the page models) after `WikiPlace.lua` in
the `.toc`. Page kinds: `classes` (the landing, variant `races` for the Races view), `class` (id = class id),
`race` (id = race id). The layout follows the prototype's `classes.js`.

## Where the data comes from

- Classes, races, talent trees, talents, class skills, racials, race starts: `KoboldDB.part("Compendium")`.
  Only the 9 classes (1-5, 7-9, 11) and 10 races (1-8, 95, 96) in that part exist; anything else is
  "Not in the database".
- Trainers and lessons: the Crafts part (`trainer` of kind "class", `teaches(npc)`). A lesson's mark comes from its
  label (game G, open F, open-old ~). A trainer belongs to the class its Quests-part title begins with. Since Kobold
  DB's fifth round (the Quests part carries QuestieDB's trainers) the counts grew: Warrior 32, Paladin 13, Hunter 33,
  Rogue 25, Priest 30, Shaman 14, Mage 25, Warlock 21, Druid 20 (the prototype's 20, 9, 21, 18, 22, 10, 19, 9, 14).
  The test reads them from the parts by that rule and holds those numbers as a floor. The 25 class trainers the
  Quests part lacks (the part's `serviceInfo` names their title: mostly the original game's placeless "World ...
  Trainer" stand-ins, and a few unused ones such as Murak Winterborn 373) are left off the class pages on purpose;
  their creature pages show serviceInfo's level, side and title (mark F).
- Class quests (field 6 of a quest) and class items (field `classes` of an item): one scan in slices
  (`CD.byClassStep`, `CD.SLICE` 1500), run through `Wiki.wait`. Quests and items hidden in Forever are left out and
  counted in the note.
- Starting zone: the race start's world point, the zone (not a continent) it lies in, marked `~`.
- Spell names, cast, cost, range, cooldown and text come from the game at draw time (`Wiki.spellFacts`, painter
  `WikiPage.spellFacts`). School: the part's `spellSchool(spell)` (shipped in its fourth round, 2026-12-13), through
  `CD.school`, worded as the prototype (Physical, Holy, Fire, Nature, Frost, Shadow, Arcane; "Fire and Frost"); a
  spell it does not list, or an old part, says "no data yet". Capital (race info box): the part's `raceCapital(race)`
  (an area id) through `CD.capital`, linked to the place page of the zone of that name (Undead: Undercity); a race
  with none (the custom races) or an old part: "no data yet".
- Armour taught: the class's body armour skill lines learnt after the start (`CD.armour`: skill ids 293 Plate Mail,
  413 Mail, 414 Leather, 415 Cloth of the part's classSkills, at its `min_level`), never by the client's spell name.
- Weapon skill names: the `CD.SKILL` table (the client's SkillLine names, as the prototype). Shamans have no Dual
  Wield (owner's ruling; the part ships no such row and the test holds it).

## Seams added to the shared files

- `Wiki.lua`: section kind `grid` (cells x, y, icon, badge, spell, link, cur, tip); a list keeps `spellOf`;
  `Wiki.spellFacts(id)`.
- `WikiPage.lua`: `P:grid` (pooled buttons, `WP.GRID`), `WP.spellTip` / `WP.tipHide` (the game's tooltip: SetOwner,
  SetSpellByID; hidden on leave), `WP.spellFacts`; a list row link may be `{ pick = name, key = k }`; header tabs
  are anchored on the previous tab's baseline (they stepped down when a tab had no count).
- `WikiList.lua`: `opts.spellOf` shows the game's spell tooltip on a row.

## Memory

Caches are per Kobold DB (`fresh()` starts afresh when the part changes) and freed 30 s after leaving the section.
The scan keeps under 100 KB. Tests: `tests/lua/wikiclass_test.lua` (against `tests/lua/wikiclass_expect.lua`, made by
`tools/wikiclass_expect.py` from the prototype's data). Scenes: `compendium-classes`, `-races`, `-class-*`,
`-race-page`, `-race-bad`.

## Not like the prototype

- No starting reputations block: the prototype's race page has none.
- Weapons: "at the start: ...; later: ..." instead of bold for the starting skills.
- Talent tree names are the game's table: no `~`.
- Class items are about 75-90 % of the prototype's counts: Kobold DB's Items part now leaves out items not in Forever.

## Review fixes (2026-12-13)

- Info box Races: a row each, each a link to the race page (an info box row holds one link; WikiQuest's "Also needs"
  rows say their label again the same way). Prototype: one line of inline links.
- Info box Trainers, Class quests, Class items link to the page's own tab (`WCl.tabLinks()` feature test; plain text
  without the seam). The seam, made in the follow-up round 2026-12-13 (tests in wiki_test 3b and wikiclass_test: the
  click picks the tab in place, no page pushed; refresh, back and forward keep it): `Wiki.lua` `linkOf` keeps `tab = l.tab`; `WikiPage.lua` `WP.link` keeps
  `st.tab` and its click calls `WP.openLink(st.kind, st.id, st.variant, st.tab)`, which passes `tab` on to
  `Wiki.open(kind, id, variant, tab)` (on the page shown that switches the tab in place); `P:infobox` hands `l.tab`
  to `self:linkOf`. The model already gives `link = { kind = "class", id = cid, tab = "trainers" | "quests" | "items" }`.
- Same-named class quests: `Model.taggedName` first; where names in the list still collide (it tags against the
  character's side only), `WCl.distinctNames` tags the group by `Model.distinct` over the list's ids, every side, none
  hidden ("The Symbol of Life (Dwarf)" / "(Human)"). No two rows of any class page read alike (test).
- Columns whose cell can say "no data yet" (Level, Levels, School, Cast, Range, Cooldown) are `WCl.ND_W` = 70 wide,
  the other pages' Level width; WikiList has no fit-to-content and there is no short form of the words.
- A talent the client does not name (its game tooltip would be empty): the grid cell and the list row ask for no game
  tooltip and show our own line, "<name>, <n> ranks" from the part (`WCl.talentTip`; hover only, hidden on leave).
