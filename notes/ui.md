# UI kit and window shell (M2's shell part): notes

Written 2026-11-15 by the session that built the kit copy and the shell. **Nothing here has been seen in game**;
every size and position is a guess until the owner's screenshots (list at the end).

## What was built

| File | What |
|---|---|
| `KoboldsCandle/CandleUI.lua` | Kobold's Shiny's kit (`LedgerUI.lua`), copied and renamed. Global `KoboldsCandleUI`, also `NS.UI`. Settings (skin, Row size, `coins`, `icons`) are read through `NS.settings()` when it exists and answers a table, else straight from `KoboldsCandleDB.settings`. `UI.report()` saves under `KoboldsCandleDB.ui` and now reports `WorldMapFrame`, `WorldMapFrame.GetCanvas`, `QuestMapFrame`, `QuestFrame` instead of the auction house and profession windows. Named frames: `KoboldsCandleMenu`, `KoboldsCandlePopupEsc`, `KoboldsCandleTab<n>`, `KoboldsCandleGallery`. Every widget and both skins kept; no string says Shiny, Ledger or /kobold (tested). |
| `KoboldsCandle/CandleShell.lua` | The window (`KoboldsCandleFrame`), head band, rail, page registry, split with a details pane, footer, notice bar, confirm (`KoboldsCandleConfirm`), Character dropdown, five placeholder pages (`now`, `zones`, `goals`, `search`, `settings`), the Settings page's card stack with a "Look" card (Row size, Minimap button), slash words. |
| `KoboldsCandle/CandleEntry.lua` | Minimap button (`KoboldsCandleMinimapButton`, left click toggles, right click lists the pages, drag moves it, `settings.minimap = { angle, hide }`), `KoboldsCandle_OnCompartmentClick`, `KoboldsCandle_Toggle`, the binding labels. |
| `KoboldsCandle/Bindings.xml` | Binding `KOBOLDSCANDLE_TOGGLE` (header `KOBOLDSCANDLE`, category ADDONS) calling `KoboldsCandle_Toggle()`. |
| `tests/lua/ui_test.lua` | The kit's test, ported by rename, plus a Candle block (namespace, `NS.settings()` used / failing / nonsense, report place, no old names). |
| `tests/lua/shell_mock.lua` | The shell and entry in three stand-in clients, without Core at load, with the real `Core.lua`, and a source check. |
| `tests/lua/widgets.lua` | Unchanged (it was already the copy). |

## `.toc` lines (for the planning session; I did not edit the `.toc`)

```
## IconTexture: Interface\Icons\INV_Misc_Candle_03
## AddonCompartmentFunc: KoboldsCandle_OnCompartmentClick
```
Load order, after `Core.lua`, `Game.lua` and the logic files:
```
CandleUI.lua
CandleShell.lua
<page files: PageZones.lua, PaneQuest.lua, ...>   (they call NS.page / NS.addSettingsCard, so after the shell)
CandleEntry.lua                                   (last: its menu lists every page)
```
`Bindings.xml` is not listed in the `.toc`: the game reads a file of that name in the addon folder by itself
(that is how Kobold's Shiny ships it). Both new files need a game restart, not only `/reload`.

## Tests

```
luajit tests/lua/ui_test.lua KoboldsCandle       # "all ui checks passed" (four modes: no templates, templates without
                                                 #  children, with children, with children + plain skin; 878 checks)
luajit tests/lua/shell_mock.lua KoboldsCandle    # "shell_mock: all 296 checks passed"
```
(`luajit` = `%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe`.) Both take the addon folder, exit non-zero on a
failure and print one summary line, so `tools/build.py --test` can discover them. Neither loads
`tests/lua/client.lua`. `shell_mock.lua` has a section that loads the real `Core.lua` when it exists (it did by the
end: `/candle`, `/candle tab goals`, `/candle print`, `/candle size compact` all reach the shell) and prints
`skipped: with Core.lua` when it does not.

What `shell_mock.lua` pins, in each of the three clients: pages register in rail order and a key registered again
replaces the page (old frame hidden, rail label follows, no second button); the rail switches pages (frame shown,
others hidden, `onHide`, selection mark); every placeholder shows an empty state naming its milestone, and the
footer says the same; the details pane opens on a click, folds on a second click on the same line, switches on
another line, stays open on a right click or Shift-click, folds with the Details switch; the smallest width is 920 /
1010 / 1050 for compact / normal / roomy (bounds given to the frame, a narrower window widened); `/candle print`
returns the showing page's rows (also with the window closed) and writes them in chat; `/candle tab`; the
Character dropdown is hidden without `NS.charList`, lists characters, saves the choice, calls `NS.onViewChar`, is
hidden again when the list fails; notice in the bar / in chat; confirm Yes / Cancel; a page whose rows fail shows
the error as a line; binding, compartment, minimap button made at login, hidden and remembered; nonsense saved
values read as defaults; nothing errors with every template missing; no string in the shell or entry says
Shiny / Ledger / /kobold; neither names a quest automation call (3.8's list) nor uses `goto` or `bit`.

## The shell's interface (what other files use)

- `NS.page{ key, title, icon, order, group, tip, bars, detail, columns, empty, rows, view, build, layout, paint,
  footer, footTip, marks, onSort, selected, onClick, onShow, onHide, detailRows, detailColumns, detailBuild,
  detailLayout, detailPaint }`. The comment block above `NS.page` in `CandleShell.lua` gives each field. Additions
  to the brief's list: `group` (2 = under the rule, Settings), `tip`, `bars`, `footTip`, `onClick`, `view`, and the
  `detail*` fields that fill the pane (PaneQuest can use `detailRows` for a table the shell makes, or
  `detailBuild` / `detailLayout` / `detailPaint` to draw its own into `page.split.right`).
- Without `onClick`, a page with `detail = true` selects by `row.key` (`page.selKey`) and marks the selected line.
  With its own `onClick`, the page calls `NS.detailClick(same, button)` before selecting (true = folded, stop).
- `row.action(button)` runs before anything else; `row.menu` (items or a function) opens on a right click;
  `row.tip` lines are the line's tooltip; `row.aside = true` keeps a row in the model and out of the table.
- `NS.showPage(key)`, `NS.toggleWindow([show])` (also `NS.toggle`), `NS.refresh()`, `NS.layout()`, `NS.repaint()`,
  `NS.frame()`, `NS.pageOf(key)`, `NS.pages()` (keys in rail order), `NS.currentPage()`, `NS.pageRows([key])`,
  `NS.printPage([limit])`, `NS.rowText(row)`.
- `NS.notice(text, kind, alsoChat)`, `NS.confirm(text, yesText, onYes)`, `NS.footButton(page, { label, onClick,
  tip, why, when })` (call it from the page's `build`; the window exists then).
- `NS.viewChar()` -> "Name-Realm" or nil (the character playing), `NS.setViewChar(key)`.
- `NS.addSettingsCard{ key, title, order, build(card), layout(card, w) -> content height, rows() }`.
- `NS.setDensity(v)`, `NS.minW()`, `NS.WIN` (all sizes), `NS.MARKS`, `NS.marksKey(page)`, `NS.shellSettings()`.
- Entry: `NS.minimapButton()`, `NS.setMinimap(on)`, `NS.entryMenu()`, `NS.ICON`.
- Slash words registered through `NS.command`: `tab <page>`, `print`, `window`, `size compact|normal|roomy`,
  `skin plain|auto`, `ui [gallery]`. A bare `/candle` is Core's and calls `NS.toggleWindow`. Registered at load
  when `NS.command` exists, else at `PLAYER_LOGIN`.
- Saved keys under `settings`: `tab`, `density`, `skin`, `detailOff`, `viewChar`, `win = { x, y, w, h, scale }`,
  `minimap = { angle, hide }` (the kit also reads `coins`, `icons`). Each is made sound on every read of the
  shell's `settings()`.

## What another session must change for this to fit

- **Planning session**: the `.toc` lines above.
- **Game.lua** (or whoever owns characters): define `NS.charList()` -> a list of "Name-Realm" keys, or of
  `{ key =, text = }`, for the Character dropdown (it stays hidden until then). The pages then build their
  `env` with `NS.env(NS.viewChar())` (`NS.env(nil)` = the character playing). Optional: `NS.onViewChar(key)` is
  called when the choice changes, before the page is built again (drop caches there).
- **PageZones.lua / PaneQuest.lua**: register `NS.page{ key = "zones", order = 2, detail = true, ... }`; it replaces
  the placeholder. The quest pane goes in through the `detail*` fields above.
- **The M4 Settings work**: add cards with `NS.addSettingsCard` rather than replacing the `settings` page, or the
  Look card (Row size, minimap button) is lost.
- **Nobody else should register** the words `tab`, `print`, `window`, `size`, `skin`, `ui`.

## Decisions taken where the brief was silent (smallest sensible reading)

- The window opens on **Zones** the first time (PLAN.md 1: the centre of the addon).
- The shell keeps **its own typed readers** for its keys. They match Core's `rdNum` / `rdEnum` / `rdObj` in what
  they accept, but store the default back (Core's clear a bad value to nil and return the default).
- Smallest widths 920 / 1010 / 1050 and every other size are **Kobold's**, not measured for Candle's pages. The
  Zones table must be checked to fit at these (PLAN.md M2's tests) when it lands; raise them if it does not.
- The Character dropdown shows whenever `NS.charList()` gives at least one valid entry; "This character" is always
  the first choice and a key equal to `NS.charKey()` counts as it.
- The placeholders' empty states name the milestone ("Coming with M2" etc.), as PLAN.md M2 says.
- Settings already has the Minimap button check beside Row size (the brief named Row size only; the button is
  this session's file, so its switch is too).
- A page added after the window exists rebuilds the rail (the old rail is hidden, not freed: harmless, rare).

## Assumptions not confirmed (all need a look in game)

- Icon files: `INV_Misc_Candle_03` (the minimap button and the `.toc` icon; the original game's Holy Candle icon,
  from memory), the placeholders' `INV_Misc_PocketWatch_01`, `INV_Misc_Map_01`, `INV_Misc_Note_01`,
  `INV_Misc_Spyglass_03`, `INV_Misc_Gear_01`. A missing file draws as a green square; Lua cannot tell. The known
  good fallback is `INV_Misc_Book_09` (draws on Forever in Kobold's Shiny).
- That the addon compartment exists on Forever and calls `AddonCompartmentFunc` (Kobold's Shiny uses it; whether
  it was ever seen working there is not recorded in this repo).
- That `Bindings.xml` is picked up without a `.toc` line (true for Kobold's Shiny on the same client).
- Everything the kit assumed for Kobold's Shiny (template children, `MenuUtil`, text width estimate `UI.CHAR_W`).

## Dated findings for PLAN.md section 7

- 2026-11-15: the UI kit was copied from Kobold's Shiny into `CandleUI.lua` (GPLv3 in Candle) and the shell, entry
  and binding were written (`CandleShell.lua`, `CandleEntry.lua`, `Bindings.xml`). Off-game tests only: the kit's
  own test in four modes and `shell_mock.lua` (296 checks, three stand-in clients, with and without Core.lua).
  **Not seen in game.** The window opens on five placeholder pages; Settings has Row size and the minimap switch.

## Sizes and positions only a look in game can settle

Window and head band
1. The window: 1060 x 640 by default, at least 920 / 1010 / 1050 wide (compact / normal / roomy) and 480 high,
   at most 1600 x 1200; strata HIGH; does the resize grip (16 x 16 at the bottom right, three drawn steps) sit
   inside the frame art?
2. The body inset: `top = 58`, `bottom = 28`, `left = 146` (rail + gap), `right = 8`.
3. The page's name at (66, -32) from the top left (12 without a portrait), in GameFontNormalLarge; the "?" marks
   button 22 wide, 8 px after the name.
4. The Character dropdown at the top right (-12, -30): caption "Character" + a box 110 to 220 wide. Does it clash
   with the close button or the title text?
5. The notice bar: 22 high, its right edge at -12 (or left of the Character dropdown), at most 430 and at least
   160 wide, never over the page's name (worked out from the estimated text width).
6. The round portrait: does `SetPortraitToAsset` show the page's icon?

Rail and pages
7. The rail: 132 wide at (6, -62); button height and the rule before Settings (kit `NAV_H`, `NAV_RULE`); the gold
   edge and the quest log highlight texture on hover.
8. A page's box: 8 px padding; a control row 26 px; 6 px between the controls and the list.
9. The Details switch at the right end of the last control row: its pressed look on the native button.
10. The split: details pane 390 wide (folds by itself under 300), the list keeps at least 420, 14 px gap with the
    fold button (12 x 44) on the divider.
11. The empty state: 340 x 150, centred in the list, 40 px icon, body text 320 wide: does the longest placeholder
    sentence fit without running into the button area?

Footer
12. The footer line at (14, 9), its tooltip strip 20 high; footer buttons from (-26, 3) leftwards, 6 px apart.

Settings
13. The Look card: Row size dropdown at (0, -2), the Minimap button check at (0, -30), content 54 high; card
    padding 8 / 12 / 14 by Row size.

Other windows
14. The confirm box: 360 x 130 at (0, 80) from the centre, strata DIALOG; Yes 110, Cancel 84.
15. The minimap button: 31 x 31, icon 20 x 20 at (7, -5), tracking border 53 x 53, at angle 215 on a radius of
    the minimap's half width + 6 (76 when the minimap reports no width); MEDIUM strata, level 8.
16. Text widths are estimated (`UI.CHAR_W`: 5.5 / 6.5 / 8.5 px a character): button widths, the Character box,
    the notice's width all follow it. A label cut short or a button too wide means the estimate is off.
