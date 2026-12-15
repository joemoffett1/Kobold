# Opening, closing and Escape in the one window (slice S01b, ticket M1-084, 2026-12-13)

The second half of the window's seams (the build plan's 3.3.7, the rows marked S01b). The first half is
`notes/hub-seams.md`; the parts' contract is `notes/hub.md`. **Not seen in game**: nothing here has been tried in the
game. With the hub off (`/candle hub off`, the default) nothing below runs: the window never takes the keyboard and
Escape closes it through the stand-in frame, as before.

## You can always move (the rule, review S01b MF1)

Whatever the window does, W A S D, the action bar and chat must reach the game. So:

- **The keyboard is taken only while the game's own map is shown behind our window** (the coordinator's call on
  review SF2). That is the one case the old way cannot serve: the game closes every `UISpecialFrames` frame and its
  own map in one press (the plan's R2). In every other state the window takes no keyboard and Escape works as the old
  window's does.
- **It is a small key frame of ours** (a child of the window), not the window. Its keyboard is switched on once, when
  it is made (out of combat), and never again: `EnableKeyboard` is never called in a fight (review SF1). Taking and
  giving the keyboard is showing and hiding that frame, which is never a protected call.
- **It is shown only after `SetPropagateKeyboardInput(true)` ran without an error**, out of combat. No pass-on call,
  one that errors, or a fight: not shown (the fail-safe on open).
- **The key path** (`Win.onKey`): (1) every key is passed on first, before anything is decided; (2) a key that is not
  Escape stops there; (3) Escape is kept only out of combat, with no game "are you sure" box shown (review SF3:
  `StaticPopup1` to `4` read, behind `type()` and `pcall`), and only when `Win.escape` (under `pcall`) closed
  something of ours; then the key frame hides in the same press. So it is never shown with keys kept, and nothing is
  left for a later frame to undo. After a popup the keyboard is taken again a moment later the same safe way; if that
  never runs, the keyboard simply stays with the game.
- **A fight starting** (`PLAYER_REGEN_DISABLED`) hides the key frame at once; in a fight it is never shown. **A fight
  ending** (`PLAYER_REGEN_ENABLED`) takes it again when it is wanted.
- **`Win.TAKE_KEYS = false`** (one line at the top of the block) switches the key frame off altogether. What is lost:
  with the game's map open behind ours, Escape then closes ours AND the game's map together, as with the hub off.

## The Escape order (hub on)

One order, `Win.escape(how)` in `Window.lua`, whichever way Escape came (the stand-in frame, or the key frame):

1. **An edit box of ours that has the keyboard** (the top bar's search box, the zone list's filter box) answers Escape
   itself: its own `OnEscapePressed` gives the keys back to the game. The window stays.
2. **An open popup** (the popup open through `Win.popup`: a filter menu, the settings panel, a column picker; the
   Marks menu; the zone list) closes. The window stays.
3. **The window closes.** On a wiki page and with a quest open at the side too (the plan's order; Back is the bar's).

How it comes: the game's map closed (or in a fight): the game hides the stand-in frame `KoboldsCandleWindowEscape`,
whose `OnHide` runs `Win.escape` (under `pcall`) and shows itself again when only a popup closed. The game's map
shown behind ours, out of combat: the key frame keeps the press and the game's map stays open. A game "are you sure"
box shown: Escape is the game's.

## What an open shows

| Way in | Shows |
|---|---|
| `/candle`, the minimap button, the key binding, the compartment (`Win.toggle()`) | the hub, fresh: the map at your zone |
| The map key and the quest log key, with `/candle keys` on (`Keys.open` -> `Win.openHere`) | the hub, fresh: the map at your zone |
| The "Compendium" button on the game's map (`WM.pressCompendium`, S10's) | our map at the map the game's map shows, raised over it |
| A link, a search result, `Comp.open` (`Hub.go(page)`) | that page |

A fresh open pushes nothing on the history. When the window was closed on a page, the next M opens the map and Back
is lit: Back shows the page left (the history's current entry), as the plan's 3.3.1 says ("out of step").

No box takes the keyboard on any open (the hard rule; `hubopen_mock.lua` checks each way in).

## The closing list (the window's `OnHide`, closed, not only hidden with the interface)

As before: tooltips, map layers told, the popup, the view's `onHide`, the Marks menu, the zone list, the catcher, a
held press dropped, the detailed ground, the wheel, the character's ticker, the stand-in frame, the asks, the old
search box's `sync()`. Added with the hub's layout applied:

- `Win.hideSlots("closed")`: every holder hidden and every slot's `hide` called. The top bar's `hide` gives the search
  box's keyboard back (the player closed the window); the shelf's stops its reading; the map tools' stops its ticker.
- `NS.HubBar.sync()`: the top bar's box shows the state's search text again (after the focus went).
- `NS.WikiPage.tipHide()`: the game's spell tooltip a page showed (the view's own `onHide` hides only ours).
- The key frame hidden (the keyboard back to the game).

The slots come back at the next open's paint (`paintSlot` shows, lays out and paints a slot told it was hidden).

## Nothing of the hub runs while the window is closed

- News while closed only mark: `Win.slotDirty`, the zone change (`later`), the shelf folded, a game's map shown or
  hidden (only the strata is set on the hidden frame).
- **The census, hub on, window closed** (stand-in, `hubopen_mock.lua`): 3 frames of ours have an `OnUpdate` set, all
  inside the window, so none is visible and, in the game, none runs: the shelf's (it returns at once: `hide` cleared
  its waiting work), a list's scroll thumb (`WikiList.lua`; work only while dragged) and the wiki page's data pump
  (`WikiPage.lua`, which now also returns when its frame is not visible: the merger's line). No `OnUpdate` on a visible frame: the hub's share is zero. The map tools' ticker is taken off by
  its `hide`. The stand-in runs `OnUpdate` on hidden frames too; even there the shelf reads nothing while closed.
- Outside the hub, with the window closed, nothing of the window ticks: the character's ticker stops on hide. Other
  files' drivers (People, Dungeon, Mine, MiniMarks, Counts, Alerts) set an `OnUpdate` only while they work; none was
  set in the census.

## Strata (the rule of `Win.restrata`, unchanged; tested in every order)

HIGH with the game's map closed, DIALOG while it is shown; popups and their catcher one step above in both. Opened
first and then the game's map: up. The game's map first, then ours (Compendium button or M): up at once. The game's map
closed while ours stays: down. Escape over the game's map closes only ours. The key frame follows the same news: taken when the
game's map shows behind the open window, given back when it hides.

## `/candle view`

With the hub on (or switched on and not yet applied) it adds four lines (the keys line says whether the key frame holds the keyboard, its counts, and Escapes left to a game box) after the map's clicks, and `/candle view hub`
prints them alone: the switch, the layout and the strata; the boxes (bar, map, shelf, side, the fit); what the side
holds, the quest or the pick, where the hub is, each slot's state; the keyboard and Escape's counts (`Win.keyLog`).
With the hub off it prints exactly what it did.

## Tests

`tests/lua/hubopen_mock.lua` (420 checks): the hub off untouched; every way in; every state (map, quest's page,
popup, typing, page, full screen) x every way out (Close, Escape at each step, the key, `/candle`), with and without
the game's map behind, each followed by the tidy list and an unchanged history; no key but Escape kept; "you can
always move": the reviewer's probe (a fight the frame after Escape closed a popup), the same with no fight event, no
timer, `Win.escape` failing or closing nothing, keys left kept by a fault, a fight starting idle / typing / with a
popup, opened in a fight, a fight ending, Alt+Z, the pass-on call absent or failing (and a key frame made without
it), a game box shown, `Win.TAKE_KEYS` off; the switch flipped open; a zone change; the old Compendium's Escape; the
census; the strata orders and a popup at each strata state; the top bar on the real window (review S02 SF3);
`/candle view`. Twenty breaks of `Window.lua` were tried one at a time (fix round); each failed the test.

## Left

- In a fight, with the game's map behind ours, Escape closes both (the old way): the key frame is never shown then.
- While the player types in our search box in a fight, letters go to the box (he clicked it); Escape gives it back.
- Escape on a page closes the window, not "back to the map": the plan's order. One line in `Win.escape` if the owner
  wants a step back first.
