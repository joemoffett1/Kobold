# Wave C: the review of the merged tree (2026-11-21)

Four read-only reviewers on the merged and integrated tree (53 test files passing). "C" = confirmed (read fully or
reproduced on the stand-in with the real data), "P" = plausible. No reviewer found an error path in a handler; the
automation rule held (`noauto_test.lua` and `actions_mock.lua` byte-identical to before the wave; no path from the
new chips, the Goals section or a block reaches `Game.track` / `share` / `abandon`).

## F: filters, settings, names (`Filters.lua`, `Settings.lua`, `Names.lua`, `Skin.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| F1 | **high** | C | `Filters.lua` `hideBoxes` (527-529, 557), reached from the 0.3 s flush (204 -> 194): every `paintMenu` hides each edit box and calls `ClearFocus`, and the flush repaints the menu. Type "1" in From, pause over 0.3 s, type the next key: the box lost focus, so the key goes to THE GAME (a digit fires that action bar button; W/A/S/D move the character). Also: clicking To within 0.3 s of typing in From may drop the new box's focus (P). A repaint must never take focus from a box the player is typing in |
| F2 | med | C | `Settings.lua` 777-781 with 538-548: a double click on "Clear..." clears settings without the question being read: the confirming "Clear" appears where the first button was, and the repaint is synchronous in the first click. Put "Keep them" under the cursor, or ignore clicks for a moment after asking |
| F3 | med | C | `Filters.lua` 535 (from 611): the "At least" box of the number filters is capped at 3 digits like the level boxes; no XP of 1,000 or more, money stops at 999 copper |
| F4 | med | P | `Names.lua` 256-262: `onItem` ignores the event's success value: it forgets the entry and tells listeners whenever one was cached; with a listener that searches again, an item the client cannot load is asked again for ever |
| F5 | med | P | `Names.lua` 317-324 (349): the 30-a-second limit covers only `RequestLoadItemDataByID`; `itemNow` calls `C_Item.GetItemInfo` / `GetItemInfo` for every uncached id with no limit, even under `noLoad = true`; on the modern client those calls themselves queue a server query |
| F6 | low | C | `Filters.lua` 358-371, 385: a preset or "Any" clicked within 0.3 s of typing is overridden by the typed value (the row's action does not drop `o.pending`); `onChange` fires twice |
| F7 | low | C | `Filters.lua` 189-196: `setValue` fires `onChange` when nothing changed |
| F8 | low | C | `Filters.lua` 96-103, 388: through `set(spec)` / `opts.values` only: `rep = false` shows as set; `labels = { none = {...} }` ticks "Any"; `chain = true` plus supplied values emits `{ true, "c12" }` |
| F9 | low | C | `Names.lua` 343-365, 240-252: an item first asked with `noLoad` is cached as a miss with neither `asked` nor `retry`, so a later plain `Names.item(id)` never requests the load; `Names.forget("zone", <number>)` misses (keys are strings) |
| F10 | low | C | `Settings.lua` 460-465: the "soon" fallback runs up to 8 `cycleSoon` calls, each invalidating the env and repainting |
| F11 | low | C | `Skin.lua` 215-217 `noteRole`: a new table per `Skin.font` call on every locale |

## V: the views (`TableView.lua`, `SearchView.lua`, `LevelView.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| V1 | **high** | C | `SearchView.lua` 1135-1156 (394-400): `rank()` calls `namesCall("item", id)` without `noLoad`, so a search asks the client to load up to 300 item names; each arrival reaches `SV.namesChanged`, which empties `SV.cache` and runs the whole search again (400 arrivals -> 400 full queries of 20 to 50 ms each). An item the client can never load keeps it going (P). The same path exists for quest names after the index's 5,543 `Names.quest` calls. A name that arrives must refold that one entry and repaint, not search again |
| V2 | **high** | C | `TableView.lua` 1077-1085 (919, 772): any move of `NS.envVersion()` (Track pressed in the quest box beside the table, accept, abandon, hand in, a quest ready, a level, Hide) rejudges all 5,543 quests and loses the scroll place (`off` clamped to the still-empty job's 0), then shows rows in judged order for about 112 frames. Keep the rows shown and their order while the new job runs; swap when it is done; keep `off` and the selection |
| V3 | med | C | `LevelView.lua` 838 (352): a recount empties `W.byZone`, the list refills from the top and the "N more zones" block vanishes meanwhile; `off` 720 became 0. Same remedy as V2 |
| V4 | med | C | `SearchView.lua` 1108-1113, 1045-1047: result rows are never rebuilt when the character changes (a quest abandoned still draws "progress"); retyping the same text returns early |
| V5 | med | C | `SearchView.lua` 351-447: the search is one unsliced block: "scarlet" 20 ms, "ore" 27, "the" 51 on LuaJIT with the JIT off (lower bounds). 22 ms of "the" is `Now.search`, of which `Model.findQuests` is 10 ms whose quest result is thrown away; `sortScored` folds names inside the comparator (a pcall and about 14 gsubs, twice a comparison) |
| V6 | med | C | `SearchView.lua` 808-815: a left click on a person calls `Win.openZone`, which is a zone pick: `State` clears the search and switches to the Zone view, so the unfolded quests are never seen though the tooltip promises them. Left click should unfold; a separate "show on map" control goes to the zone |
| V7 | med | C | `SearchView.lua` 383, 423: "N of the other faction left out" counts the same quests twice plus quests behind matched people and items ("scarlet" 6 for 2, "the" 1,506 for 689); the nothing-found branch calls it "quests" |
| V8 | med | C | `TableView.lua` 943-963 `nameSort`: sorting by Quest does a `Names.quest` and a fold per row then sorts 5,543 rows in one frame (45 ms with names cached; a plain column 12 ms), on every click of the title and at the end of every rejudge while sorted by name |
| V9 | low-med | C | The other faction's quests are treated three ways: All quests shows them dimmed and counts them; Search hides and counts them, but a quest NUMBER typed lists one of the other faction first; At my level leaves them out silently |
| V10 | low | C | `SearchView.lua` 684-689, 963: an unfolded group is rebuilt whole on every click ("Show all 1118" costs 28 ms per click of anything) |
| V11 | low | C | `TableView.lua` 1194: the Columns button stays lit after an outside click or Escape |
| V12 | low | C | `TableView.lua` 1049: the selected row stays highlighted after Back closes the quest box |
| V13 | low | C | `SearchView.lua` 860: `{ name, from or nil, "Click: ..." }` has a hole when there is no `from`; `ipairs` stops and the last line is lost |
| V14 | low | C | `LevelView.lua` 334-343, 448: the recount signature misses reputation, skills and marks other than ignore; mid-walk `W.env` is swapped, so one walk can be judged against two envs |
| V15 | low | C | `LevelView.lua` 556-563, 122: names from the data, not `NS.Names` (the other two views use the client's) |
| V16 | low | C | `TableView.lua` 1294-1307: `/candle table <text>` makes a new parentless frame per use |
| V17 | low | P | `SearchView.lua` 281-288: an error in an index slice leaves the view on "Building the index ..." for ever |

## L: the list, the quest page, the graph (`Panel.lua`, `View.lua`, `QuestSheet.lua`, `Box.lua`, `GraphBox.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| L1 | **high** | C | `Panel.lua` 489 (`Panel.judge`, 362-382): with the filter bar, a row survives only if `keep[r.id] or r.unknown == true`, so a quest IN THE LOG is dropped when the filter does not keep it (level 36 character holding quest 1109, level 33, filter Level 36 to 36: the whole "In your log" section gone). `judgeOne` also drops an id the side's data lacks and an id whose judging raises. A quest in the log is never hidden by a filter |
| L2 | med | C | `Panel.lua` 394-398: the kept-set cache key is spec seq, zone, all, env version and the COUNT of ids: two searches with the same number of hits share one answer. When `Panel.judge` fails it returns nil, nil is cached, and the list shows everything while the head still names the filter |
| L3 | med | C | `GraphBox.lua` 446-462, 495: the whole chain can be dragged only from the 22 px gaps between boxes (the drag's `OnMouseDown` is on the ScrollFrame, every node is a mouse-enabled Button above it) |
| L4 | med | C | `Box.lua` 559-568 with `Rules.lua` 593: "Mark done" is offered during the login grace (`doneSrc == "saved"` is also what the env carries before the client's completed list arrives), and `mark == "done"` then outranks the game for good. Do not offer it until the game has answered or refused; and when the game later says a marked quest is NOT done, the game wins |
| L5 | med-low | C | `GraphBox.lua` 561-569: `place()` always recentres on the open quest; the rebuild key includes `NS.envVersion()`, so any quest event throws the drag position away (and jumps under an active drag) |
| L6 | low | C | `Box.lua` 583-597, `QuestSheet.lua` 1228-1240: "Mark done" on a hidden quest overwrites `ignore`; "Not done" then leaves it unhidden |
| L7 | low | C | `QuestSheet.lua` 242-268: a block that calls `changed()` from its own paint re-arms the repaint every frame for ever (no block does today) |
| L8 | low | C | `Box.lua` 587 against `View.lua` 1470: the Hide chip's tooltip says the quest shows again "on the maps" with "Show done and not for you"; `markersOf` never takes section "other" |
| L9 | low | C | `Panel.lua` 435-457, 472-474: a goal whose quest is not in this side's data is missing from the Goals section without a word; one raising goal removes the whole section; `goalLine` can leave "Level N · " with a trailing separator |
| L10 | low | C | `GraphBox.lua` 723: the repaint key reads `env.char`; the field is `env.key` |
| L11 | low | P | `GraphBox.lua` 546-552, 185: the "nothing before or after" line has one line of height and may wrap over the next section |
| L12 | low | P | `Panel.lua` 368: `Panel.judge` replaces Query's private `job.queue` / `job.pos`; if Query changes, the judge quietly runs over every quest |
| L13 | low | C | `View.lua` 1030-1042: with the character on the map shown, areas go nearest first, so the first row is the nearest area's closest quest, not necessarily the closest overall (the notes state the off-map case) |
| L14 | low | C | `Panel.lua` 1124-1161: text measuring allocates per row per placement (every wheel notch) |

## S: the shell (`Window.lua`, `State.lua`, `WindowEntry.lua`)

| # | Sev | | Finding |
|---|---|---|---|
| S1 | **high** | C | `Window.lua` 214-220, 3180-3188, `State.lua` 180: `/candle table` and `/candle find <text>` open the ZONE view when the window was last closed in that view: closing leaves `st.view`, the next `setView` with the same key is a no-op, `pendingView` stays false and `toggle(true)` runs `fresh()` |
| S2 | med | C | `Window.lua` 3180, 2996: a "keep" open (`/candle look quest N`, a quest place clicked on the minimap, any `openQuest` with the window closed) shows the view left at the last close; a giver mark opened with no zone applies its filter under a non-zone view and nothing visible happens |
| S3 | med | C | `Panel.searchBox`'s 0.15 s timer (`Panel.lua` 763-776) can commit after the window closed; the listener (`Window.lua` 217-218) then records a pending Search view, so the next open is not fresh |
| S4 | med | C | `Window.lua` 1545-1549 with 1627: Enter in the zone list's filter box with nothing typed picks the first zone of the list. Related, by design: while the list is open every key, movement and the map key included, goes into the box (the box is focused on open): do NOT focus it on open; a click in it focuses |
| S5 | med-low | C/P | `Window.lua` 1463: `Win.popup` does not require the window to be shown: with it closed the catcher is left over the game and swallows the next click, and Escape does nothing |
| S6 | low | C | `onClose` not always exactly once: `Win.popup` with the frame already open replaces `onClose` (1465-1469); an `onClose` that opens another popup overwrites `popupCur` and that popup is never closed (1471-1475); the same while the window hides (833-843) brings it back on the next open; a frame hidden by its owner without `popupClose` leaves the catcher up (1442-1459). `popupClose()` takes no frame, so a caller closing "its" popup after another replaced it closes the other |
| S7 | low | C | `State.lua` 181: `setView` clears `viewBack`: All quests, type a search, click "All quests", click "Search", clear the text: lands on Zone |
| S8 | low | C | `Window.lua` 2733-2749: a view whose `build` fails uses its three tries within the first paints; `cur.err` is never cleared |
| S9 | low | C | `Window.lua` 1842-1850: the character ticker (position, facing, corpse, coordinates, 10 a second) keeps running while another view covers the map |
| S10 | low | P | `Window.lua` 829-840, 3214-3231: with the interface hidden (Alt+Z) a game event shows a non-zone view again and calls its `onShow` |

## Also to settle while fixing (the planning session's calls)

- **The other faction's quests, one rule for the three views (V9):** left out by default, a visible "Side" filter /
  chip brings them in; counts say how many are left out; a quest NUMBER typed in Search follows the same rule.
  (Proposed to the owner 2026-11-21; he has not answered: build it so the default is one constant.)
- **All quests shows a chip for every Query filter (about 17, two rows).** Default set: level, zone, state, labels,
  only chains, side; the rest under a "More filters" chip.
- **Graph nodes in the quest column are about 65 wide** and long names are cut at three lines: prefer one step each
  way with wider nodes when two steps would make nodes narrower than about 90.
