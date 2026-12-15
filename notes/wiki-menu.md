# The wiki menu, the corner spot and the wiki key (M1-096, 2026-12-15; off-game only)

The owner: a right-click on a monster or a person opens its wiki page; a key (unset at first) for the same; a small spot
in the corner of an item to open its page; "Copy name" there too.

## Files

- `KoboldsCandle/WikiMenu.lua` (new; `.toc` line after `WikiView.lua`, the 89th file): the one menu `NS.WikiMenu`,
  the copy box, the corner spot, the tags the key reads, the key's resolver. Drawing file (it makes frames), every game
  call behind `type()` and `pcall`.
- Right-click wired in `HubTabMonsters.lua` (tiles), `HubTabItems.lua` (rows, + the spot), `HubTabProfs.lua` (rows,
  + the spot on recipes), `HubSidePage.lua` (the monster's top line and ground; its drop and quest rows).
- `Keys.lua` + `Bindings.xml`: the key (`notes/keys.md`, "The wiki key"). `Skin.lua`: `Skin.resolve("wiki:spot")`,
  the spot's letter "i" (`Skin.WIKI_GLYPH`).
- Tests: `tests/lua/wikimenu_mock.lua` (new), a section 3d in `typing_mock.lua`. Pictures:
  `tests/lua/hub_wikimenu_scenes.lua` (`wikimenu-monster`, `-item`, `-copy`, `-spot`, `-nopage`).

## How it works

- A subject is `{ kind = creature | npc | item | object | quest, id, name }` (`WM.subject`). `WM.subjectOfRow(tabKey,
  row)` turns any shelf row into one (a creature row on the NPC tab, or with `vendor`/`prof`/`profId`, is a person;
  a recipe is its item; a herb or ore node is an object; a place is nothing).
- `WM.open(subject, anchor)`: the menu, through `NS.Window.popup(frame, onClose, "wikiMenu")`: a child of the window's
  catcher, each row its own Button a level above with a HIGHLIGHT texture; a click outside or Escape closes it. It
  opens at the pointer (`GetCursorPosition`), else hanging from the pressed control. **When the window is not shown
  `NS.Window.popup` refuses**; the menu is only opened from controls inside the shown window, so this never happens
  in play (a refusal is counted in `WM.log.refused`). The key does not use the menu: it opens the page directly.
- "Open wiki page": `NS.Hub.go(kind, id)` (hub on: the page in the window, Back returns; hub off: the Compendium).
  A person opens the creature page. No page in our data (an object, a creature the data lacks): the row is greyed with
  "no page for this"; Copy name still works.
- "Copy name": a small box, the name in an edit box, selected. **The addon cannot write the clipboard**; the player
  presses the game's copy key (Ctrl+C), the box says so. **This box is the one exception to "a box takes the keyboard
  only when clicked"**: it takes it because the player's own press on "Copy name" asked for it (typing_mock section 3d
  checks: the menu opening takes nothing; read only, a key typed puts the name back; a repaint keeps it). Escape,
  Enter, a click outside, the window closing give the keyboard back (`ClearFocus` in its `onClose`).
- The corner spot: `WM.spot(row, icon, subjectFn)`, a 9 px box of ours (gold "i") hung out of the icon's bottom
  right corner, 5 px right (short of the name) and 2 px down (inside the row): 4 x 7 px of it on the icon, about 9%, shown while the pointer is on the row
  (`HookScript` on our row). It takes ONE thing: a plain left click on itself, the menu. Any other click on it (shift:
  the chat link, ctrl, alt, the right button) is passed to the row's own OnClick, as if the spot were not there; the
  row's hover fill and tooltip stay while the pointer is on it (review M2). On Items rows, Professions recipe rows and
  the side page's drop rows.
- The menu at the pointer is kept on the screen by our own clamp (`WM.clampXY`: pulled left off the right edge, up off
  the bottom) as well as the game's `SetClampedToScreen`.
- **In a fight**: the key still opens the page (plain frames of ours, `Hub.go` as `/candle`; nothing protected on
  the path: assumed safe, checklist 12). A copy box open when a fight starts (`PLAYER_REGEN_DISABLED`) closes and gives
  the keyboard back, so the action keys work.
- **A player is never stored or printed**: a player's or a pet's GUID gives no subject (a pet's name is its owner's
  text); the probes keep only "Player (not kept)" (`WM.guidProbe`). Tested (wikimenu_mock section 8).
- `WM.tag(frame, fn)`: our frames that carry a subject for the key (tiles, item and profession rows, the side page).

## Left out, and why

- **Map marks**: a right-click on a quest mark is already passed to the map (`Window.lua`, "the map above"), and on a
  pin it removes the pin. Left out so nothing changes there.
- **The shelf's other tables** (NPCs, Gathering ... rows drawn by `WikiList` in `HubShelf.lua`): not my file; the
  lines are in the hand-back. Until they land, a right-click there does what it did (nothing).
- The quest page's item lines (`QuestSheet.lua`, `P:hitOf`): a right-click on a line with an item (a reward, an item to collect) opens the menu for that item; other lines: nothing. Left click unchanged. No corner spot there: the lines are invisible click areas over the text, with no icon of their own.
- Not fixed from the review (docs/work/kobolds-compendium/research/own-window/review-wiki-menu.md): L6 (a creature
  under another id: no fallback by name; checklist 14), L8 (with no `GetCursorPosition` the copy box hangs from the
  pressed control, which a repaint may reuse; the game has `GetCursorPosition`, so only the off-game path).
- The game's own frames: never touched (no spot on bags or the game's quest log).

## Probes (what shows when the game refuses)

- `WM.probes.cursor`: "GetCursorPosition" | "GetCursorPosition answered no position" | "no GetCursorPosition" (the
  menu then hangs from the pressed control).
- `WM.probes.focus`: `GetMouseFoci` | `GetMouseFocus` | none (neither is recorded in PLAN.md for Forever: without them
  the key cannot see our frames and falls back to the tooltip and the mouseover unit).
- `WM.probes.tipItem`, `tipUnit`, `mouseover`, `under` ("ours" | "tooltip item" | "tooltip unit" | "mouseover" |
  "nothing"): what the key read.
- Bindings.xml without a `.toc` line: read by the game as Kobold's Shiny's is (notes/ui.md); **assumed**, checklist.

## Seen in game: nothing yet. Checklist (one action, one result)

1. Right-click a tile on the Monsters tab: a small menu at the pointer, "Open wiki page" and "Copy name".
2. Press "Open wiki page": that monster's page in the window; Back returns to the map.
3. Right-click a tile, press "Copy name": a box with the name selected; Ctrl+C, then paste in chat: the name.
4. With the copy box open press W: the character does not move; press Escape: the box closes, W moves again.
5. Hover an Items tab row: a small gold "i" in the icon's corner; click it: the same menu for that item.
6. Right-click a herb on the Professions tab: "Open wiki page" greyed, "no page for this".
7. Key Bindings, AddOns: "Kobold's Candle" lists "Open wiki page for what is under the mouse", no key set.
8. Bind it, hover a creature in the world, press it: that creature's page opens.
9. Hover an item in your bags, press it: that item's page opens.
10. Press it over empty ground: one chat line "Nothing under the mouse that Candle has a page for."
11. Left-click a Monsters tile: it still picks the monster (its places on the map), no menu.
12. In a fight, press the wiki key over a creature: its page opens, no "Interface action failed".
13. Open the copy box, then start a fight: the box closes and your action keys work.
14. Press the wiki key over a creature Candle has a page for under another id: says "Candle has no page for ..." (no
    fallback by name: tell us which creature).
15. Drag the window from the side page's empty ground: the window still moves (the ground now takes a right-click).
16. Shift-click the small "i" on an Items row with the chat box open: the item's link goes into the chat box.
17. Key Bindings: the header "Kobold's Candle" shows (assumed, as is `category="ADDONS"` on this client).
