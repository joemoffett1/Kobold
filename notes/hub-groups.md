# Crowded quests folded into one row (M1-094, 2026-12-15)

The owner's pick: "B books, A rest" (prototype pictures `docs/work/kobolds-compendium/prototype/tools/shots/groups_*.png`).

## Files

- `HubGroups.lua` (logic only, no game call): what a group is, the fold of a list's rows, the books' places and order,
  the counts, the open/folded state (session only), the map mark's group. Loads after `WikiHome.lua`, before `Hub.lua`
  (the merger adds the `.toc` line).
- `HubShelfData.lua`: `foldQuestGroups` (called in `model` before the chips): the quest lists' rows folded, the take
  tab's and the chips' counts by `HubGroups.count`.
- `HubShelf.lua`: the M1-094 section (`paintGroupRow`, `groupCols`, `pressGroupRow`, `groupTip`, `groupsHere`,
  `bagCount`, `menuRow`).
- `WikiList.lua`: `opts.wide(row) -> painter`: a row drawn across its whole width by its owner (the cells hidden).
- `Marks.lua`: `Marks.groupOf`, the giver mark's `group`, `giverTip`'s one line. `WorldMarks.lua` copies `group`.

## What a group is

1. The hand list `HubGroups.LIST` (each entry says why): the books (the four librarians' quests whose one objective is
   an item lying in the world, and the milestones whose own text says "hand in N books"), cloth hand-ins, corrupted
   flowers, Craftsman's Writs, A Sealed Crate, fishing, librams, battleground calls.
   **A giver is matched by NPC id (`giverIds`), never by name** (review H1, 2026-12-15: Jennea Cannon is a librarian
   AND the mage trainer, so "Mirror Lake" (1861) was a book on both sides). The books also need the data's `new`
   (the Forever library quests). `hubgroups_test` section 9 audits every group on both sides, every class: no member
   outside its entry's stated rule. Rule 2's key is `rep:n<npc id>` (its title still the giver's name).
2. Data: repeatable quests of one giver ("<giver> (repeatable)").
A group folds only with `MIN` (4) or more rows in one list. Groups fold on every quest list (take, Not yet, Never,
Done); the books are design B on "You can take" only, design A elsewhere.

## Counts: one source

Tab and chip numbers count a folded group as ONE row (what the list shows). Done's "N of M" stays a count of quests.
The books' "7 of 38 handed in" is the game's record (env.done) over the zone's whole view, whatever the list.
The shelf PUBLISHES what it folded on "You can take" (`HubGroups.publish(zone, groups)`, from `foldQuestGroups`), and
the map reads only that (`HubGroups.markOf(ids, env, zone)`; review M1/M2): a giver mark names a group only when the
shelf shows it folded on that zone, with the shelf's own number; its badge counts the group as one row
(`mk.count - mine + 1`). `HubGroups.gen()` moves on a new publication and on an open/fold, and the shelf then has the
window's marks built again on the next frame (`HubShelf.marksAgain`; review M3: the hover follows an opened group).
The game's own map (`WorldMarks.lua`, `d.gameMap`) says "Books: 31 quests" with no word of a shelf.

## Books

Nearest first from where the character stands (env.spot, read in `HubShelf.groupsHere`), yards only then and only on
the same world (`DB.mapWorld`); without it, ordered from the librarian's spot and no yards. This continent first, then
the other. Folded: the three nearest always under the head; opened: every book, the continent captions, milestones.
A book's line: the map to its zone and spot (`Hub.showOnMap`, then `Hub.select` with `at`), a refusal said in chat.
**The way back** (review H2): after a book's "show" the shelf keeps the books' zone (`o.pin`, read through a stand-in
state in `modelOf`) while the map shows the book's; a "Back to <zone>" chip in the chips band, left of the tab's
search box (`HubShelf.back`), takes the map back with one press. Any other move of the map (the player's own, the
character walking) ends the keep. Only the player's press moves anything. Picture: `hub-groups-uc-books-back`
(-small). The design picture had it on the map's crumb row; that row is `Hub.lua`'s, not this ticket's.
The head says "Friend of the Library ready (10)" once enough are handed in (review L3).

## Departures from the pictures

- "All on the map" is not built: HubPicks draws only on the zone shown, and a continent has no zone key.
- The map mark is the giver mark the map always drew (the librarians stand together); no new glyph (Skin's registry
  is not this ticket's). Its hover says the group in one line.
- Bag counts ("you have 48") show only when `env.itemCount` answers a number (not known on Forever).
- In the pictures a design A head's summary may touch its title: the stand-in estimates the title's width; in game the
  summary hangs from the title's real right edge (`hubshelf_mock` holds the anchor: progress and summary LEFT to the
  title's RIGHT, recorded in `rec.pins`).
- The map's group mark is still the giver mark (one mark per librarian spot); Owen Thadd and Oran Snakewrithe's marks
  are not joined (review M2's second half: Marks' merge distance is not this ticket's). MiniMarks keeps the shelf words.
