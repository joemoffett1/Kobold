# Suggestions as you type (slice S14, ticket M1-073, 2026-12-14)

The small list under the hub's search box while the player types, on the map only (hub-a-spec.md part 5, acceptance
line 58). One file, `KoboldsCandle/HubSuggest.lua` (drawing). **Not seen in game.**

## What it shows

- From `SearchView.MIN` (3) letters, or a quest's number: up to `PER` (3) rows of each kind and `MAX` (12) in all, the
  kinds in the mock-up's order with the Search screen's merge: NPCs and monsters, Items, Quests, Places. Each kind under
  a small capital label with its count (the Search's `found`). The plan names no number: 3 and 12 are ours.
- A row: a 9 px round dot (Skin's `Art\dot.tga`, tinted) in the kind's colour (the mock-up's dot colours: `hubRed`, `hubPurple`, `hubGold`, `hubBlue`),
  the name with the typed letters lit gold (colour codes in the same text), one quiet detail at the right, anchored
  between the name's right edge and the row's right edge (cut there, never placed by an estimated width; the name is
  held to 62 % of the row only when the client's own `GetStringWidth` says it is wider):
  - a creature: "level N · zone" (`SV.placeOf`): two of one name are told apart by level and zone;
  - an item: its name in its quality colour; "needed for 1 quest" (`SV.itemText`) or "item";
  - a quest: `SV.questRow` as it is: the tagged name (`Model.taggedName`), "level N · zone"; a quest "not in the game
    yet" greyed with that label first;
  - a place: "zone / dungeon / raid · levels a to b".
- "N quests of the other faction left out." when the Search left some out (Candle's own Search: the hub's Enter opens
  it, not the Compendium's wide one), then the last line `All results for "..."`.
- No match: one line, `Nothing called "x"`. While the index is built: "Getting the search ready ... N%".
- The list is the box's width, at least 420 (never past the window's right edge), 4 px under the box, at most 430
  high and never past the window's bottom: rows are dropped from the kind that has most (`HubSuggest.fit`); at
  940 x 560 everything fits (376 high).

## How it is fed and how fast

- `NS.HubBar.onText(fn)` (registered at load; only stores the function) hands `(text, userInput)`. Only `userInput ==
  true` with the box holding the keyboard and `Hub.where() == "hub"` opens anything: a sync or a zone pick never does;
  on a page or a view the box only takes Enter.
- The search is SearchView's own job (`SV.start`, its index, its cache, its rules): no second index. One `job:step()`
  (bounded by `SV.STEP_MS`) a frame from the list's OnUpdate, set only while there is work and the list shows. A new
  key drops the old job. The rows of the last finished text stay until the new one is whole (`view.stale`). **The
  job cannot hand out "the first few of each kind" before it ends**: its groups exist only after its "order" stage
  (`res.sel`); getting them earlier needs a change in `SearchView.lua`. In practice the whole job is 1 to 16 frames.
- The index, when not built, is built by `SV.step` a slice a frame from the same OnUpdate (only while the list shows).
  A cold start was one 39 to 42 ms frame (review S14 SF2). Fixed in the S14 fix round, for the Search view too
  (`SV.step`): the ready-made list is made a step at a time by the data addon (`KoboldDB.part("Search").listStep(ms)`,
  new `C.searchListStep` in `kobold-db/KoboldDB_Compendium/Compendium.lua`; `C.searchList()` is unchanged for every
  other caller), `SV.adopt` takes a slice of its own, and the quest walk of `SV.step` has the `SV.STEP_MS` time cap.
  Cold now: about 22 slices. The mock checks this on a FAKE clock (each look at the clock moves it 0.25 ms), so machine
  load cannot fail it: the list made in steps (never whole), each step stopping at its first look past `SV.STEP_MS`,
  adopted in a slice of its own, no frame over 8 fake ms. Wall-clock numbers are NOTE lines only. `SV.adopt`'s hidden filter (38,000 names, 14 to 21 ms at once) is a cursor too (`SV.adoptBegin` / `SV.adoptStep`,
  the clock looked at every `SV.ADOPT_CHECK` names; `SV.adopt(l)` still adopts at once): the world is set only when the
  whole filter has run, so a search made meanwhile answers "building" (the mock hides Hogger and searches mid-adoption).
  Wall clock cold after: 4 ms the longest frame.
- Measured (`hubsuggest_mock.lua`, LuaJIT on the stand-in, real shipped data, every Kobold DB part, typed a letter a
  frame, cache emptied before each): twenty queries; the worst key-to-rows work 17 to 19 ms over 16 frames ("the"),
  the longest single frame of ours 5 to 7 ms. The clock is `os.clock` here (1 ms steps). The game's Lua is slower.

## The keyboard, the popup, Escape

- The list never takes the keyboard: the file has no `SetFocus`, `EnableKeyboard`, key script or `SetFrameStrata`
  (the mock checks the source), never sets the box's text, never clears its focus except on a row pressed (the
  player's act; the last line runs the box's own Enter).
- It is a popup: `NS.Window.popup(frame, onClose, "suggest")`. It closes on a click outside, Enter, the box losing the
  keyboard (a `HookScript` on the box's `OnEditFocusLost`), the window closing, a view change, a zone change (the
  state's `map` / `view` news), `/candle hub off`.
- **The catcher over the box** (review S11 must-fix 4): the catcher is one strata above the window, so no frame level
  keeps the box above it. The window's seam `NS.Window.liftSearchBox(box, on)` (`notes/hub.md` 3.3.3) is called true
  when the list shows, false when it closes; the window's own state says so (`W.view.boxLifted`), and the mock checks
  the box's strata and level go up and come back exactly.
- **A click into the box** with the list closed and 3 letters or more opens it again (spec part 5): a `HookScript` on
  the box's `OnMouseDown` (no focus call: the click gives the box the keyboard). With the list open a click in the box
  is not "outside" (the box is above the catcher). The old way (closed as "outside", `box:IsMouseOver()`, opened again)
  is kept only for a window without the seam.
- **Escape** with the list open closes the list and the box keeps the keyboard, through `HubSuggest.escape()`, which the
  bar's Escape must ask first: the line for the merger below. Without it, the box's own Escape gives the keyboard back
  and the list goes with it (safe, one step instead of two).
- **Up / Down arrows: left out.** `Panel.searchBox` exposes no arrow-key script, and adding one would be a key handler
  of ours on another part's box.

## Lines for the merger (`HubBar.lua`, in `HubBar.build`, after `o.box = o.sb.box`): landed

```lua
  -- Escape with the suggestions open closes them first; the box keeps the keyboard (S14, notes/hub-suggest.md)
  do
    local own = isFn(o.box.GetScript) and o.box:GetScript("OnEscapePressed") or nil
    setScript(o.box, "OnEscapePressed", function(me, ...)
      local S = NS.HubSuggest
      if isTable(S) and isFn(S.escape) then
        local okE, took = pcall(S.escape)
        if okE and took == true then return end
      end
      if isFn(own) then return own(me, ...) end
    end)
  end
```

## A row pressed

A row opens exactly what it showed when the button went down, or nothing (review S14 MF2): `OnMouseDown` keeps the
line's key, `OnClick` acts only if the button still holds that key. The pool is keyed by line (`HubSuggest.keyOf`), so a
row kept through a repaint keeps its button. While a newer text's search runs, the older text's rows stay dimmed
(alpha 0.45) and take no click: they may not match what is typed now, and keeping only the matching ones live would
mean a second match test of ours beside the Search's. The last line stays live.

**Seen in game 2026-12-14: a click on a row did nothing.** Cause found in the code (the client's part assumed, not
confirmed): the list closed on the box's `OnEditFocusLost`, and a press on a row takes the keyboard from the box on the
way DOWN, so the list (and the row) was hidden before the button came up and `OnClick` never fired. Levels and strata
were right (row above list above catcher, same strata). Fix: `HubSuggest.focusLost` keeps the list when the keyboard is
lost while a mouse button is held over it (`IsMouseButtonDown`, `IsMouseOver`); the row's click closes it as it opens
its thing; a press that opens nothing (a label, a dimmed row: the list's ground `OnMouseUp`) closes it then. Enter,
Escape, a click elsewhere close it at once as before. `hubsuggest_mock.lua` now presses as the game does (`gamePress`:
topmost shown mouse-enabled frame by strata then level, focus taken on the down, click only if the frame is still
there on the up); it failed 8 checks on the old hook.

| Row | Does |
|---|---|
| quest | `host.state:openQuest(id)`: the quest beside the map (the hub's own way for a quest row; the Search view does the same) |
| creature, item | `Hub.go("creature" / "item", id)`: its page in the window |
| place | `SV.zonePage(key)` (a dungeon's, a battleground's or a place's page) through `Hub.go`; no page: `host.openZone(key)` |
| All results | the box's own `OnEnterPressed`: Enter |

## Tests and pictures

- `tests/lua/hubsuggest_mock.lua` (113 checks): the hub off (nothing made), the list from 3 letters through the popup,
  groups and counts, the keyboard through typing, frames and repaints, code-set text, a dropped job, outside and box
  clicks, Escape twice, Enter, the last line, each row kind, the closings, no match, Search's own rows and rules (the
  other faction, not in the game yet, two quests of one name, nothing hidden), the speed of twenty queries, hub off.
  Twelve breaks of `HubSuggest.lua` were tried one at a time; each failed it. Fix round: the real seam's state and the
  box's strata and level, a click into the box, a press spanning a repaint, stale rows dead, each count against
  `SV.query`, the note's number against `res.hidden`, row levels, no HIGHLIGHT, the round dot, the detail's anchors, the
  cold frames: twelve more breaks (`HubSuggest.lua`, `SearchView.lua`), each failed it.
- Scenes (`tests/lua/hub_suggest_scenes.lua`, on `Scenes.hubWhole`): `hub-suggest` ("scar"), `hub-suggest-none`,
  `hub-suggest-min` (940 x 560), `hub-suggest-wide-font`. No mock-up picture of the open list exists.

## Not seen in game, to try

Whether a click on another frame clears an edit box's keyboard in this client (if it does, a row pressed could close
the list before its click lands); whether the seam keeps the box clickable; typing fast with the list open.
