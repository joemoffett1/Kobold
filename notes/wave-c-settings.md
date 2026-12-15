# Wave C, builder SETTINGS: hand-back (2026-11-21; off-game tests only, NOT seen in game)

## What was built

One settings panel (review U19), `KoboldsCandle/Settings.lua`: `NS.Settings.open()` / `close()` / `toggle()` /
`shown()` (contract 3.1: the shell's settings button calls `open` when it exists) and `/candle settings` (toggle;
`open`, `close`, `status`). Eight sections (Keys, Tooltips, Candle's map, The game's map, Minimap, The list, Look,
Data); 31 rows in all, 29 shown in this tree (Row size and the level-up line wait for their owner calls). It owns no setting and writes no saved key: each row reads its owner's
value at every paint and writes through the owner's own setter or command function; a row whose owner call is absent
is not drawn and `/candle settings status` names the call it waits for. Design and rules: `notes/settings.md`.

- Sits through `NS.Window.popup(frame, onClose)` when SHELL's contract exists (Close then calls
  `NS.Window.popupClose()`); without it (this tree) a plain child of Candle's window, no strata of its own, frame
  level window + 500, a Close button, its name in `UISpecialFrames` for Escape. A shell whose `popup` answers false
  gets the same fall back.
- 560 wide, as tall as its content up to the window's height less 40; scrolls by the wheel with a bar of rects.
- Rows: own Button box, background, edge, HIGHLIGHT-layer highlight, level above the content's; label anchored to
  the control's left edge (no estimated width); a switch = 16 px box, tick of ten 2 px rects, "On" / "Off", the whole
  row its click; a choice = kit chips, one on; an action = kit buttons. Greyed rows show their reason in orange and
  take no change; an owner's refusal shows on the row until a change works. Clicks in `pcall` + `NS.caught`.
- A change repaints its section only (full layout when the rows shown there changed). Repaints also on
  `PLAYER_REGEN_DISABLED` / `_ENABLED`, `UPDATE_BINDINGS` (+0.4 s), `WorldMap.listen("settings")`, `People.listen`,
  `NS.onReset`.
- The reset row asks first ("Clear settings and window layout? Characters, goals and collected readings are kept.",
  Keep them / Clear), then `NS.slash("reset")`; closing the panel forgets the question.

## Every row

| Section | Label | Owner file | Reads | Sets |
|---|---|---|---|---|
| Keys | The quest log key opens Candle | Keys.lua | `Keys.settings()` (1st value); line from `Keys.view.confirmed.quest`, `Keys.wayBack("quest")`; grey from `Keys.inCombat()`, `Keys.cannot()` | `Keys.set("quest", on)` |
| Keys | The map key opens Candle | Keys.lua | `Keys.settings()` (2nd value); line from `Keys.view.confirmed.map`, `Keys.wayBack("map")`; grey as above | `Keys.set("map", on)` |
| Tooltips | "Needed for" lines on the game's tooltips | Tips.lua | `Tips.on()` | `Tips.set(on)` |
| Candle's map | Quests you can take | WorldMap.lua | `WorldMap.layer("take", "window")` | `WorldMap.set("take", on)` |
| Candle's map | Turn-ins of your quests | WorldMap.lua | `WorldMap.layer("log", "window")` | `WorldMap.set("log", on)` |
| Candle's map | Where your quests' objectives are | WorldMap.lua | `WorldMap.layer("spots", "window")` | `WorldMap.set("spots", on)` |
| Candle's map | Not yet (padlocks) | WorldMap.lua | `WorldMap.layer("notyet", "window")` | `WorldMap.set("notyet", on)` |
| Candle's map | Done | WorldMap.lua | `WorldMap.layer("done", "window")` | `WorldMap.set("done", on)` |
| Candle's map | Might be for you | WorldMap.lua | `WorldMap.layer("unsure", "window")` | `WorldMap.set("unsure", on)` |
| Candle's map | People and places | People.lua | `People.on()` | `People.setOn(on)` |
| Candle's map | Party and raid members | People.lua | `People.layer("group")` | `People.setLayer("group", on)` |
| Candle's map | Spirit healers (while dead) | People.lua | `People.layer("graves")` | `People.setLayer("graves", on)` |
| Candle's map | Flight masters | People.lua | `People.layer("flight")` | `People.setLayer("flight", on)` |
| Candle's map | Towns and dungeon entrances | People.lua | `People.layer("places")` | `People.setLayer("places", on)` |
| Candle's map | Names beside group members (Auto / On / Off) | People.lua | `People.names()` | `People.setNames(v)` when it exists, else the owner's command `/candle people names <v>` (through `NS.slash`; prints its one chat line) |
| The game's map | Candle's marks on the game's map | WorldMap.lua | `WorldMap.on()` | `WorldMap.set("on", on)` |
| The game's map | the same six layers | WorldMap.lua | `WorldMap.layer(key, "game")` | `WorldMap.set(key, on)` |
| Minimap | Quest marks around the minimap | MiniMarks.lua | `MiniMarks.on()` | `MiniMarks.set(on)` |
| Minimap | Mark size on the minimap (10 / 12 / 14 / 16 / 20) | MiniMarks.lua | `MiniMarks.size()` when it exists, else `settings.miniMarks.size` read only, as MiniMarks reads it (6 to 40, else `MiniMarks.MARK_PX`) | `MiniMarks.setSize(px)` when it exists, else `MiniMarks.command("size <px>")` (prints its one chat line) |
| Minimap | The minimap button | WindowEntry.lua | `Window.minimapShown()` when it exists, else `settings.minimap.hide` read only, as WindowEntry reads it | `Window.setMinimap(on)` |
| The list | Row size (Compact / Normal / Roomy) | Panel.lua (LIST) | `Panel.rowSize()` (or `Panel.getRowSize()`) | `Panel.setRowSize(v)` (absent in this tree: not shown) |
| The list | "Soon": levels ahead (0 / 1 / 2 / 3 / 5 / 8 / 10, `WorldMap.SOON_STEPS`) | WorldMap.lua | `WorldMap.soon()` | `WorldMap.setSoon(n)` once it exists, else `WorldMap.cycleSoon()` called until the value is reached (at most one round of the steps) |
| The list | Level-up line in chat | Alerts.lua | `Alerts.on()` | `Alerts.set(on)` (does not exist today: not shown) |
| Look | Quest marks drawn as (The game's art / Glyphs) | Skin.lua | `Skin.marksMode()` | `Skin.setMarksMode(k)`, then `Window.paint()` when the window is shown (what `/candle marks` does, without its chat line) |
| Data | The quest data was built | DB.lua | `DB.meta.built`; line `DB.meta.questiedb`, `DB.meta.questie` (8 characters) | read only |
| Data | Settings and window layout: Clear... | Core.lua | (an action) | asks, then `NS.slash("reset")` (`/candle reset`) |

## Files

- Added: `KoboldsCandle/Settings.lua`, `tests/lua/settings_mock.lua`, `notes/settings.md`, this note.
- `KoboldsCandle/KoboldsCandle.toc`: `Settings.lua` added as the last line; header "#  19. Settings.lua ..." and
  "# 40 files." (was 39). **A new `.toc` file: the game must be restarted.**
- `tests/lua/toc_mock.lua`: `#files == 40` (was 39), and `before("Dungeon.lua", "Settings.lua")` with "the .toc lists
  Settings.lua". (Other builders add files too: the merge resolves the count.)
- `tests/lua/picture_scenes.lua`: four scenes inserted at the end, before the command-line block: `settings-panel`
  (the whole panel at its top over a 1100 x 660 window), `settings-foot` (scrolled to the foot), `settings-combat`
  (the map key on, then combat: both Keys rows greyed with the reason), `settings-reset` (the question and its two
  buttons). They stand in the key binding calls (the picture's client has none).

## Tests

`KOBOLD_DB=... python tools/build.py --test`: **46 passed, 0 failed** (45 before + `settings_mock`, 190 checks).
`toc_mock` 345 checks, `noauto_test` 42 files 132 checks, `test_picture` 605 checks, all clean. The four scenes'
reports: 0 unresolved, 0 calls not implemented, 0 text over its box, 0 outside parent or window, 0 zero size.

## Lines for PLAN.md section 7

### The settings panel (wave C, SETTINGS; 2026-11-21; off-game tests only, NOT seen in game; new .toc file: restart)
- `Settings.lua` (last in the `.toc`, 40 files), `notes/settings.md`: one panel opened from the window
  (`NS.Settings.open`, the shell's settings button; `/candle settings [open|close|status]`). Eight sections: Keys
  (the two switches, confirmed / not yet, the key that opens the game's window, greyed in combat), Tooltips,
  Candle's map (the six mark layers, people and places with their four layers and the names), the game's map (its
  master switch and the layers), Minimap (marks, mark size, the button), the list (row size, "soon", the level-up
  line), Look (art / glyphs), Data (the build stamp, Clear settings that asks first). No setting of its own: each row
  reads its owner's value at every paint and writes through the owner's own setter or command; a row whose owner
  call is absent is not drawn (`status` says which). Through `NS.Window.popup` when the shell offers it, else a
  plain child of the window with Close and Escape (`UISpecialFrames`). `tests/lua/settings_mock.lua` (190 checks);
  scenes `settings-panel`, `settings-foot`, `settings-combat`, `settings-reset`.
- Assumed, not seen: that `PLAYER_REGEN_DISABLED` / `_ENABLED` reach the panel promptly enough for the Keys rows'
  grey (Keys already relies on them); that a frame level 500 above the window's is above everything the window
  draws (marks go up to +250 over the map's level) and within the client's limit.

## Lines for CHANGELOG.md (`## [Unreleased]`)

- Added: a settings panel in Candle's window (`/candle settings`): the quest log and map keys, the tooltip lines,
  which marks show on Candle's map and on the game's map, people and places, the minimap marks and button, the
  "soon" distance, marks as art or glyphs, the data's build date and Clear settings. Each switch is the one its own
  part of Candle already had; nothing new is saved.

## Assumptions not recorded in PLAN.md

1. Escape in the fall back (no `NS.Window.popup`): the game hides every shown frame named in `UISpecialFrames`, so
   Escape closes the panel and the window together. With SHELL's popup the shell decides.
2. Names beside group members and the minimap mark size have no setter function today: the panel calls the owner's
   own command (`/candle people names <v>`, `/candle mini size <px>`), which prints its one confirming chat line and
   is recorded under `collect.said` like any typed command.
3. The minimap mark size and the minimap button have no reader function: the panel reads the owner's saved value
   the way the owner reads it, without writing (the old WorldMap menu does the same for the button).
4. "Soon" goes through `WorldMap.cycleSoon()` repeated until the value is reached (up to 7 calls, each signalling
   "settings" and `Game.changed`); a direct setter would be one call.
5. The Keys rows are greyed in combat by the panel itself (`Keys.inCombat()`), with the panel's own sentence;
   `Keys.set` in combat would hold the change until combat ends instead.
6. The chip values offered for the mark size (10 to 20 px) and "soon" (`WorldMap.SOON_STEPS`) are a choice of mine.

## Needed from files I do not own

1. **Alerts.lua** (for the level-up row; it is not shown until this exists):
   `function Alerts.set(on) settings().levelUpLine = on == true end` (the `settings()` local at the top of the file;
   `WorldMap.lua`'s menu writes the same key directly today and could call it).
2. **SHELL** (`Window.lua`): the settings button calls `NS.Settings.open()` (absent: no button), and
   `NS.Window.popup(frame, onClose)` / `NS.Window.popupClose()` as RULES.md states; the panel is already written to them.
3. **LIST** (`Panel.lua`): a reader `Panel.rowSize()` (or `getRowSize()`) beside `Panel.setRowSize(v)`, values
   `"compact" | "normal" | "roomy"`; without the reader the row is not shown.
4. Optional, to drop the chat lines and the saved-value reads of assumptions 2 and 3: `People.setNames(v)` in
   People.lua (what its command's `names` branch does: `S().names = v; dirty("group"); signal("names")`);
   `MiniMarks.size()` and `MiniMarks.setSize(px)` in MiniMarks.lua (the command's `size` branch);
   `Window.minimapShown()` in WindowEntry.lua (`not hide` from `minimapSettings()`); `WorldMap.setSoon(n)`.
   The panel uses each as soon as it exists.

## What the owner tries in game (after a restart: a new file)

1. Open Candle, then type `/candle settings`: the panel opens over the window. (Once SHELL's button is in, click it.)
   Screenshot it.
2. Scroll with the mouse wheel to the foot and back: the bar at the right follows.
3. Click "Tooltips": the box ticks off; hover an item a quest needs: no "Needed for" line; click again.
4. Switch "The map key opens Candle" on: the line says "Not confirmed yet" and "The game's map opens with: ...";
   press M: Candle opens; open the panel again: "Confirmed". Switch it off.
5. In a fight, open the panel: both Keys rows grey with "In combat ...". After the fight they come back.
6. Switch "Done" under Candle's map: the done marks show on Candle's map and on the game's map.
7. Pick "Glyphs" under Look: the window's marks become ! and ?; pick "The game's art" back.
8. Pick mark size 20 under Minimap: the minimap marks grow (a chat line confirms). Pick 14 back.
9. Click "Clear..." under Data: the question shows; click "Keep them". Press Escape: the panel closes.
10. `/candle settings status`, then `/reload` and send the saved file (`collect.said["settings status"]`), with
    anything that looked wrong.
