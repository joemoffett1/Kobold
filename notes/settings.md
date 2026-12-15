# The settings panel (wave C, SETTINGS; built 2026-11-21, off-game tests only, NOT seen in game)

**M1-055 (2026-12-13):** `/candle settings status` was removed; `Set.statusLines()` stays for the tests. Every setting stays.

`KoboldsCandle/Settings.lua`, last in the `.toc` (a new file: **the game must be restarted**). Review U19 said no
setting was reachable from the window; the old Settings page went with the first window on 2026-11-18
(`notes/standard-window.md`). This panel brings every switch back in one place, without owning any of them.

## Rules it keeps

- **No setting of its own, no saved key of its own.** Each row reads its value from the file that owns the setting,
  every time the panel paints, and a change goes through that file's own setter or command function. A row whose
  owner, reader or setter is absent is not drawn; `/candle settings status` lists it with the call it waits for.
- **Where it sits.** Through `NS.Window.popup(frame, onClose)` when the shell offers it (contract of RULES.md: a child
  of the window's full-screen catcher; a click outside or Escape closes it; Close calls `NS.Window.popupClose(frame)`, which closes only the panel, never a popup opened after it).
  Without it: a plain child of Candle's window, no strata of its own, frame level window + 500, with a Close button;
  its name `KoboldsCandleSettings` is in `UISpecialFrames`, so Escape closes it (and, as the game hides every shown
  frame of that list, the window too). Never a frame with a strata of its own (PLAN.md 7, 2026-11-21).
- **Size.** 560 wide (the window less 40 when narrower), as tall as its content up to the window's height less 40;
  taller content scrolls with the mouse wheel (60 a step), a bar of rects at the right shows where.
- **Rows.** Each row is its own Button: background, 1 px edge, a highlight texture in the HIGHLIGHT layer, a frame
  level above the content's. Label at the top left, its right edge anchored to the control's left (no estimated
  width); the quiet line under it across the row. A switch is a 16 px box with a tick of ten 2 px squares (no art)
  and "On" / "Off" beside it, and the whole row is its click; a choice is the kit's chips, right to left, one "on"; an
  action is the kit's buttons. A greyed row (its reason in orange on the quiet line) takes no change. An owner's
  refusal shows on the row until a change works. Every click goes through `pcall` and `NS.caught`.
- **Repaint.** A change repaints its own section (`view.lastPaint`); when the rows shown in it changed, everything is
  laid out again. The panel also repaints on the combat events (Keys), on `UPDATE_BINDINGS` (0.4 s later), on
  `WorldMap.listen("settings")` and `People.listen`, and after `/candle reset` (`NS.onReset`).

## The rows

| Section | Row | Owner | Reads | Sets |
|---|---|---|---|---|
| Keys | The quest log key opens Candle | Keys.lua | `Keys.settings()` (1st); line: `Keys.view.confirmed.quest`, `Keys.wayBack("quest")` | `Keys.set("quest", on)` |
| Keys | The map key opens Candle | Keys.lua | `Keys.settings()` (2nd); line: `Keys.view.confirmed.map`, `Keys.wayBack("map")` | `Keys.set("map", on)` |
| Tooltips | "Needed for" lines on the game's tooltips | Tips.lua | `Tips.on()` | `Tips.set(on)` |
| Candle's map | Quests you can take / Turn-ins of your quests / Where your quests' objectives are / Not yet (padlocks) / Done / Might be for you | WorldMap.lua | `WorldMap.layer(key, "window")` | `WorldMap.set(key, on)` (saved once for both maps) |
| Candle's map | People and places | People.lua | `People.on()` | `People.setOn(on)` |
| Candle's map | Party and raid members / Spirit healers / Flight masters / Towns and dungeon entrances | People.lua | `People.layer(key)` | `People.setLayer(key, on)` |
| Candle's map | Names beside group members (Auto / On / Off) | People.lua | `People.names()` | `People.setNames(v)` if it exists, else `/candle people names <v>` (one chat line) |
| The game's map | Candle's marks on the game's map | WorldMap.lua | `WorldMap.on()` | `WorldMap.set("on", on)` |
| The game's map | the six layers again | WorldMap.lua | `WorldMap.layer(key, "game")` | `WorldMap.set(key, on)` |
| Minimap | Quest marks around the minimap | MiniMarks.lua | `MiniMarks.on()` | `MiniMarks.set(on)` |
| Minimap | Mark size on the minimap (10 / 12 / 14 / 16 / 20) | MiniMarks.lua | `MiniMarks.size()` if it exists, else `settings.miniMarks.size` read as MiniMarks reads it (6 to 40, else 14) | `MiniMarks.setSize(px)` if it exists, else `/candle mini size <px>` (one chat line) |
| Minimap | The minimap button | WindowEntry.lua | `Window.minimapShown()` if it exists, else `settings.minimap.hide` read as WindowEntry reads it | `Window.setMinimap(on)` |
| The list | Row size (Compact / Normal / Roomy) | Panel.lua (LIST) | `Panel.rowSize()` (or `getRowSize`) | `Panel.setRowSize(v)`; **absent in this tree: not shown** |
| The list | Show quests that are not in the game yet (switch, off at first; P2-055) | WorldMap.lua | `WorldMap.showNotInGame()` | `WorldMap.setShowNotInGame(on)`; its line gives the number from `DB.notInGameMeta()`; `notes/not-in-game.md` |
| The list | "Soon": levels ahead (0 / 1 / 2 / 3 / 5 / 8 / 10) | WorldMap.lua | `WorldMap.soon()` | `WorldMap.setSoon(n)` (since the finishing pass: exactly n, one "settings" signal and one `Game.changed`, so the panel and the window repaint once; review F10); without it, `WorldMap.cycleSoon()` called until it reaches the value (at most one round), the panel repainting once at the end |
| The list | Level-up line in chat | Alerts.lua | `Alerts.on()` | `Alerts.set(on)`; **does not exist today: not shown** |
| Look | See-through while you move (Off / 15 / 25 / 40 / 55 / 70 %, and a strength set by `/candle fade <n>` as its own chip; 2026-12-14) | Window.lua | `Window.fadeSetting()` | `Window.setFade(on, strength)`; `notes/window.md` "The fade" |
| Look | Keep marks bright while see-through (switch, on at first; greyed while the fade is off) | Window.lua | `Window.fadeSetting()` (3rd) | `Window.setFade(nil, nil, on)`; `notes/window.md` "Kept bright while see-through" |
| Look | Quest marks drawn as (The game's art / Glyphs) | Skin.lua | `Skin.marksMode()` | `Skin.setMarksMode(k)`, then `Window.paint()` when the window is shown (as `/candle marks` does) |
| Look | A picture of the quest giver | QuestSheet.lua | `QuestSheet.pictureOn()` | `QuestSheet.setPicture(on)` (saved as `settings.giverPicture`, on when not saved; every quest page paints again; P2-037, `notes/faces.md`) |
| Data | The quest data was built | DB.lua | `DB.meta.built` (line: `meta.questiedb`, `meta.questie`, first 8 characters) | read only |
| Data | Settings and window layout: Clear... | Core.lua | (an action) | asks first ("Clear settings and window layout? Characters, goals and collected readings are kept.", Keep them / Clear), then `NS.slash("reset")`. Review F2: the buttons are laid right to left from the first, so **Keep them** is the very button and place "Clear..." was (under the cursor) and Clear is to its left; clicks on the row are ignored for `Settings.ASK_GUARD` (0.4 s, `GetTime`) after asking, so a double click on Clear... clears nothing |

Greyed: the Keys rows in combat (`Keys.inCombat()`, "In combat: the keys can be changed when the fight is over.")
and on a client without the binding calls (`Keys.cannot()`); the game's map's layers while its marks are off; the
four people layers while People and places is off.

## Commands and calls

`/candle settings` (toggle), `open`, `close`, `status` (every row, its value, the owner calls; the rows not shown and
why; where the panel sits). `NS.Settings.open / close / toggle / shown / model / change / paint / scroll /
statusLines / frames`, `NS.Settings.view`.

## Tests and pictures

`tests/lua/settings_mock.lua` (195 checks; F2 and F10 pinned): every row against its owner (spies on the setters), the hidden rows and
their stand-ins, Keys in combat and without binding calls, an owner's refusal, the reset that asks, the scroll, the
popup contract stood in and the fall back, an owner absent and one that raises, the status. Scenes
`settings-panel`, `settings-foot`, `settings-combat`, `settings-reset` (`python tools/picture.py <scene>`).
