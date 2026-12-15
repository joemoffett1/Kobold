# A tab's own search box on the shelf (M1-088, 2026-12-15)

The owner in game: "Search bar is needed for monsters tab as well as any tab it would be useful. Not connected to the
main search bar". NOT SEEN IN GAME.

## What the player sees

A small box (130 x 16, a magnifier, dim "Search this tab", an "x" while it holds text) at the right end of the strip
the tab already has. It costs no row:

| Tab | Where the box sits | What a search matches |
|---|---|---|
| You can take (and its chips Not yet / Never / Done) | the status chips band, right end (the Never fold moves left of it) | the quest's name (its tag too), the giver |
| Quests you have | the column head, right end | the name, what comes next |
| Monsters (body) | its own bar, right end (the key gives way) | the name; the kind (beast, undead...) once read |
| NPCs | the column head | the name, what they do ("quest giver", "vendor") |
| Items (body) | the chips line's right end; when the chips would need a second line, the foot line's left in the hint's place | the item's name, every source's name (drop, vendor) |
| Professions (body) | the columns' head, right end (the right column's note gives way) | a line's name, a trainer's title, a recipe's "who has it" |
| Places | the column head | the name, the kind of place |
| Gathering, Bosses | no box: a zone has a handful of each, all in view | |

A column title the box would cover is not drawn (WikiList `opts.headClear`); a left-aligned title with 40 px left is
drawn narrower instead. Reagents (a recipe's materials) are NOT searched: the Professions tab does not read them, and
reading them would be new work per key.

Typing narrows only that tab's list: the rows already built for the tab (nothing read again). The count says
"matches/all": on the tab's label ("Monsters 19/73"), or on the chip shown for the take tab's status lists ("Can take
18/61"; the take tab's own label keeps its count). With a search on, no quest group is folded: every matching quest is
its own line, one inside a group too (so "of" counts each quest: 61 where the folded list showed 58 rows). The
Professions number is the open profession's lines. Nothing left: "Nothing here matches "x"." and a gold "clear" in the
list's first row.

## The rules

- **Each tab its own text, kept for the session.** A zone change KEEPS every tab's text (the same search in the next
  zone); the window closing keeps it too. One press of "x" (or "clear") empties it. Escape keeps the text.
- **Not the bar's search.** `HubShelf.finds[tab]` is the only state; nothing of HubBar, HubSuggest, Window's or the
  host's `find` is read or written.
- **The keyboard** (typing_mock 3e, hubtabsearch_mock): `SetAutoFocus(false)`; the box takes the keyboard only when
  clicked. Escape, Enter, the "x" give it back; so do every press of the shelf's own (a tab, a row, a chip, More, the
  fold, show all), the shelf hidden (`HubShelf.hide`), the box's own OnHide, and a click anywhere else (the client's
  `GLOBAL_MOUSE_DOWN`, registered only while the box holds the keyboard: a probe, see below). A box that is not visible
  refuses the keyboard in OnEditFocusGained, so a hidden box can never swallow keys.
- **Without the event** (review H2, 2026-12-15; the event may never come): each frame the box holds the keyboard the
  shelf's OnUpdate gives it back when a mouse button is down with the pointer off the box (`IsMouseButtonDown`),
  in combat (`InCombatLockdown`), when the character moves (`IsPlayerMoving`, where the client has it), or after
  `HubShelf.FIND_IDLE` = 8 seconds without a key (counted from frame ticks). A mouse-down on the map's canvas, the
  cards, the bar, the side, the map tools (our frames) and the game world (`WorldFrame`) is hooked too (HookScript,
  made the first time the box takes the keyboard). `findLog.mouseSeen` counts the events that ARRIVED;
  `HubShelf.findReport()` is the line `/candle hub find` prints.
- **Professions** narrows the profession open; its box says "Search this profession" (`HubShelf.FIND_HINTS`).
- **Typing never costs the box its keyboard.** A key only stores the text and sets `o.findDue`; the shelf's own
  OnUpdate repaints once on the next frame (every key of a frame is one repaint). That repaint never rebuilds, hides,
  re-anchors or writes the box: it is moved only when its spot (x, y) changes and its text written only when the TAB
  changes (it then has no keyboard). Counted in `HubShelf.findLog` (keys, repaints, anchors, writes, drops, refused).
- **Cost.** `HubShelfData.narrow(rows, text, test, memoKey, sig)`: one pass over the tab's built rows, each text folded
  once (`Names.fold`, memo of 4000 strings), the test is the main search's `Names.matchFolded`; the result is kept per
  list while the rows table, its length, the text and sig are the same (a repaint with no new key looks at no row).
  Monsters: the kinds not read yet are read KIND_SLICE (40) a frame by the tab's own pump, without a wait line; the
  names' matches show at once and the shelf is repainted once when the kinds are all read (`HubShelf.bodyChanged`).

## The seams

- `HubShelfData.model(state, env, tab, find)`: `find[tab]` narrows the shown table; `m.found = { n, of, text }`, on
  the tab (`tabs[i].found`) or the chip shown (`views[i].found`).
- Bodies: `ctx.find` (the text, nil when none), `ctx.findW` (the px the box takes at the strip's right end);
  `count(ctx)` returns `n, of` while `ctx.find` is on; optional `findSpot(frame) -> y, h, listY [, x]` (from the body's
  top: the strip the box sits in, where its list starts, an x of its own).

## Probes (in-game checklist lines)

- `GLOBAL_MOUSE_DOWN`: `/candle hub find` says whether it was asked for, how many arrived ("never seen" when none),
  how many hooks were made and why the keyboard was last given back. Without it, the guards above still work.
- `IsMouseButtonDown`, `IsPlayerMoving`: assumed present in the client (checked with type(); absent: that guard does
  nothing).
- The box's own font (`Skin.font(box, "small", 11)`) and the magnifier art (`HubBar.GLASS`) as on the bar.

In game:
1. Monsters tab, click the search box, type "scarlet" standing still: only Scarlet tiles, the tab says "Monsters n/73".
2. Click on the map (away from the box), then press W: the character walks, no "w" in the box.
3. Click the box, press Escape, press W: the character walks; the box still says "scarlet".
4. Change zone: the Monsters box still says "scarlet"; press its "x" once: the box is empty, every monster back.
5. You can take tab, type "the": the Can take chip says "n/m"; Never chip pressed: Never says "n/m" too.
6. Type "zzqx": "Nothing here matches "zzqx". clear"; press clear: the list is whole.
7. Close the window while typing in the box, then press W: the character walks.
8. Type in the Monsters box, click the 3D world (not the window), press W: the character walks; then `/candle hub find`
   says whether GLOBAL_MOUSE_DOWN ever arrived.
9. Type in the box and leave it alone for 8 seconds, then press W: the character walks.
10. Escape once in the box: the window stays (the box answers Escape; a second Escape closes the window).
