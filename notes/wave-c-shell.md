# Wave C, SHELL: the top bar and the view host (2026-11-21; off-game only, NOT seen in game)

No new file, nothing added to the `.toc`: **`/reload` is enough** (no restart for this item alone).
Design and details: `notes/window.md` section 17.

## What was built

1. **Top bar** (review U3): flame and title; one chip per registered view in `order` ("Zone" is the built-in first one;
   chips show only when there are two views or more; a `search = true` view's chip only while a search is typed); the
   search box with both ends anchored (nothing placed by an estimated width); "Settings" shown only while
   `NS.Settings.open` exists; "Full screen"; a small "X" chip in place of the wide red "Close" (its tooltip says Escape
   closes too).
2. **View host**: `NS.Window.registerView(spec)` (and `NS.Window.view{ ... }`). The zone view is exactly today's body and
   the default; a fresh open still shows the character's zone, the list, nothing open, no filter (tests kept). Any
   other view takes the whole body; `Win.openQuest(id)` shows the quest box (the same Panel / QuestSheet) in a right-hand
   column beside it, Back returns to the view. A non-empty `state.find` shows the `search = true` view and clearing it
   returns to the view before; without such a view, today's in-list filtering is unchanged.
3. **Status line** (review U5): "N / cap in your log", the character (kept: the line is short), the data's stamp from
   `NS.DB` ("data of 2026-11-21", "quest data missing (KoboldDB_Quests)", "data not whole" when `DB.meta.whole == false`),
   the body; coordinates at the right as before.
4. **Key** (review U4): a "?" chip right of "Marks" shows the key as a popup, one line per entry; the 24 + 8 px it took
   go to the map (they show when the map is height-bound, e.g. full screen; at the default size the map is width-bound).
5. **Zone list** (V7): done / total at each line's right from `NS.Counts.zone` (repainted on `Counts.onChange`), a filter
   box at its top (focused on open; Escape clears, then closes; Enter picks the first zone; focus cleared on hide), jump
   links "Zones · Dungeons · Raids · Unconfirmed". `Win.adoptPopup` and every list lesson kept (child of the catcher,
   rows with their own box, level and HIGHLIGHT texture; the links and the filter box get levels above the list too).
6. **Popup contract**: `NS.Window.popup(frame [, onClose]) -> true` / `popupClose()` / `popupShown()`. The zone list, the
   Marks menu and the key are re-based on it.
7. `/candle view`: "views:" (registered, shown, errors, the quest beside it), "popup:" (open, counts, the settings
   button), the zone list's filter / jumps / counts; `/candle view show <key>` and `/candle look view <key>`.

**The planning session's message (2026-11-21), all done:** `NS.Window.registerView(spec)` is a plain function and the
entry point; `Win.view` is the same table as before (only one `Win.view = ` in the file, with the `__call` metatable);
registrations before the build are kept and applied at build, after the build the chip shows at once (tested);
LEVEL's `/candle level` way (`NS.Window.state:setView("level")` then `Win.toggle(true)`) shows that view (tested with a
stand-in; the open is otherwise fresh); `build` once, `layout` on every size change, `onShow` / `onHide` on choosing /
leaving, `paint` on the window's paints. For FILTERS: `popup` returns true when it takes the frame, calls `onClose`
exactly once whenever the popup goes (click outside, Escape, another popup, a change of view, the window closing,
`popupClose()`), never re-anchors the frame, and touches no mouse-wheel setting of the frame (the catcher takes no wheel).


**The planning session's second message (2026-11-21), which I did:**
1. `openZone(zoneKey, at)` with `at = { x, y, map }` in the data's 0..100: done; with `map` given (or a value above 1)
   the values are read as 0..100; the map is CENTRED on the spot at 2x (`map:SetView(2, x, y)`; CandleMap keeps no
   blank past the edge, so a spot near an edge is as central as it can be); a spot whose `map` is not the zone's map is
   not zoomed (the zone at 1x). No ring is drawn on the spot. It is an ordinary zone pick (same follow rules).
2. `state:setView(key)` then `toggle(true)`: the open shows that view; SEARCH's `state:setFind(text)` before it is kept
   too (the open is otherwise fresh). Tested with stand-ins.
3. A view's `paint` runs on every window paint while it shows, so on every `state.find` change; `onShow` when it
   becomes the shown view, `onHide` when it is left AND when the window closes (also hidden with the interface); it is
   told `onShow` again when the window shows it again.
4. SETTINGS: the button calls `NS.Settings.open()`; a panel given to `NS.Window.popup` closes on Escape before the
   window (the window's own Escape frame closes the popup and shows itself again). If SETTINGS also lists its frame in
   `UISpecialFrames`, the game hides that frame on the same Escape: harmless, the window stays.
5. LANG: the breadcrumb's zone name goes through `NS.Names.zone(zoneKey)` when it answers a string (`Win.crumbName`).
   The zone list's lines still use `Model.zoneList`'s names (its filter folds through `NS.Names.fold`).
6. Orders: nothing in the shell depends on them. The search view (order 90, `search = true`) does get a chip while the
   search box has text (so the player sees where he is); say if it should not.

## Files

- `KoboldsCandle/Window.lua`: everything above.
- `KoboldsCandle/State.lua`: `view`, `viewBack`, `setView`, `opts.searchView`, scope `view` (added to `State.ALL`),
  `pickFind`, `setPickFind`, `setPickOff`; a pick shows the zone view; `fresh()` the zone view.
- `KoboldsCandle/WindowEntry.lua`: `/candle look view <key>`, help text.
- `tests/lua/window_mock.lua`: new block "SHELL" (101 checks). No existing check changed.
- `tests/lua/state_test.lua`: views, search view, filter, jumps (22 checks).
- `tests/lua/picture_scenes.lua`: scenes `shell-bar`, `shell-table`, `shell-zonelist`, `shell-zonelist-dungeons`,
  `shell-zonelist-find`, `shell-key`, inserted before `candle-list`. All reports clean (0 unresolved, 0 not
  implemented, 0 over / outside / zero size).
- `tests/py/test_picture.py` (**not in my list; changed because it pinned the old key strip**, as the brief allows):
  `candle-badges`, `candle-badges-hover`, `candle-corpse` no longer require the key's words and the grey "?" (both were
  only in the key line under the map); those two checks moved to the new scene `shell-key` (the badges window with the
  key popup open). They still check the badges and a yellow "?".
- `notes/window.md` section 17, this note.

## Tests

`python tools/build.py --test`: **45 passed, 0 failed** (window_mock 913 checks, state_test 129, test_picture 619, noauto_test 130).

## Lines for PLAN.md section 7

- **Wave C SHELL: the top bar and the view host** (2026-11-21; off-game only, NOT seen in game; `/reload`). The bar: view
  chips (Zone built in, then each registered view in order; a search view's chip only while searching), the search box
  between them and the buttons, Settings (while `NS.Settings.open` exists), Full screen, a small X. `NS.Window.registerView`
  / `NS.Window.view{}` hosts a view in the body (build once, layout on resize, paint, onShow / onHide); the quest box
  beside a view (`Win.openQuest`), `Win.openZone(key, at)`; a search shows the search view and clearing returns. The
  status line: log count, character, the data's stamp. The key is a "?" popup beside Marks. The zone list: done / total
  per zone, a filter box, jump links Zones · Dungeons · Raids · Unconfirmed. One popup contract
  (`NS.Window.popup` / `popupClose`) for every builder; the zone list, Marks menu and key use it. A fresh open is still
  the zone view. `notes/window.md` 17, `notes/wave-c-shell.md`.

## Lines for CHANGELOG.md (`[Unreleased]`)

- Added: views in Candle's window (`NS.Window.registerView`), chips for them in the top bar, the quest box beside a view,
  `NS.Window.openQuest` / `openZone`, one popup contract (`NS.Window.popup`), `/candle view show <key>`,
  `/candle look view <key>`.
- Added: the zone list shows done / total per zone, has a filter box and jump links to Dungeons, Raids and Unconfirmed.
- Changed: the window's Close is a small X; a Settings button shows when the settings panel exists; the search box fills
  the middle of the bar.
- Changed: the key under the map is a "?" popup beside Marks; the status line starts with the quests in the log and
  says the data's date.

## Assumptions not recorded in PLAN.md

- That the game sizes an EditBox between two horizontal anchors (the bar's search box, the list's filter box) as any
  frame. Both ends anchored, so the search box is very wide in full screen: judge in game.
- `SetFocus` on the filter box when the list opens is safe: the box clears its focus when the list hides (OnHide) and on
  Escape. If the owner finds the keyboard caught (cannot move while the list is open), drop the auto-focus.
- An EditBox with focus takes the game's Escape (OnEscapePressed) before UISpecialFrames: Escape in the filter box
  clears / closes the list, not the window.
- "Data whole" is read from `NS.DB.source` and `NS.DB.meta.built`; KoboldDB gives no "whole" flag today, so the line
  says the build date. A `meta.whole = false` from the data addon would be said.
- `Win.openZone`'s "centred on a place" is a 2x zoom centred on it (1x cannot centre).
- `Win.openQuest` moves the zone to the quest's home quietly in every view (as the search's "Elsewhere" open does), so
  the zone view shows that quest in place when chosen; it also leaves a dungeon's art map, like any quest of another
  zone opened.
- A popup belongs to the view it was opened from: a change of view closes it.

## What the owner should try in game (one `/reload`)

1. `/candle`: the bar reads flame, "Kobold's Candle", the search box, Full screen, a small X (no view chips until
   another builder's view is installed). Click X: the window closes.
2. The status line: "N / 25 in your log" (or your cap), your character, "data of <date>". Screenshot.
3. Click "?" beside Marks: the key opens under it; click elsewhere: it closes; open it again and press Escape: it
   closes, the window stays.
4. Click the zone's name: the zone list. Is the cursor in its filter box? Type "dead": only matching zones. Escape
   clears, Escape again closes. Open it, click "Dungeons": the list jumps to the heading. Do the lines show "done /
   total" at the right (a moment after opening)?
5. With the list open, try to move with the keyboard: if the keys type into the box, say so (the auto-focus goes).
6. Once other wave C views are installed: their chips appear; choose one, open a quest from it (the box at the right),
   Back; type in the search box (the search view shows), clear it (the view before comes back). Close and open: the
   zone view.
7. `/candle view` and send the "views:" and "popup:" lines.

## Needed from files I do not own

- None required. `Panel.lua` was read only: the panel already shows only its box when `state.open` is true, so the
  column beside a view reuses it unchanged.

## What each other builder calls (for the planning session)

| Builder | Call | Signature / meaning |
|---|---|---|
| TABLE, SEARCH, LEVEL | `NS.Window.registerView(spec)` (or `NS.Window.view(spec)`) | `spec = { key, title, order, build(parent) -> frame, layout(frame, w, h), paint(frame, scopes, env), onShow(frame), onHide(frame), search = bool }` -> true / false, why. `build` once (parent = the body), `layout` on every size change, `paint` on each window paint while shown |
| all views | `NS.Window.openQuest(id)` | the quest box beside the view (zone view: today's open) -> true |
| SEARCH, LEVEL | `NS.Window.openZone(zoneKey [, at])` | the zone view at that zone; `at = { x, y, map }` (0..100 with map, else 0..1) centres it at 2x -> true |
| all views | `NS.Window.state:setView(key)`, `state.view`, scope `view` | show a view; `NS.Window.showView(key)` does the same and refuses an unknown key |
| SEARCH | `state.find`, `NS.Window.setFind(text)` | the bar's search text; non-empty shows the `search = true` view |
| FILTERS, TABLE, any popup | `NS.Window.popup(frame [, onClose]) -> ok`, `NS.Window.popupClose([why])`, `NS.Window.popupShown() -> frame, kind` | anchor the frame first; rows: own box, higher level, HIGHLIGHT texture |
| SETTINGS | `NS.Settings.open()` | the bar's Settings button calls it; absent = no button |
| LANG | `NS.Names.fold(text)`, `NS.Names.zone(zoneKey)` | the zone list's filter folds with it; the breadcrumb's zone name |
| (read) | `NS.Window.views()`, `NS.Window.currentView()`, `NS.Window.view.host` | `{ view, column, w, h, frame, err }` |
