# The picture tool: a Candle window as a PNG, off-game

Built 2026-11-18, after the third look test: three rounds of the window did not converge on the mockup
(`notes/ui-mockups-v2.html`) because the off-game tests read what rows say, never what the window looks like.
This tool draws any Candle window the stand-in client can open, so a build can be compared with the mockup (and
with the owner's screenshots) before it goes into the game.

## Use

```
python tools/picture.py candle-list                    # tools/out/pictures/candle-list.png, .html, .json + the layout report
python tools/picture.py --all                          # every scene
python tools/picture.py --list                         # the scenes
python tools/picture.py candle-quest --no-png          # JSON, HTML and report only (no browser)
python tools/picture.py candle-list --size 1920x1080 --scale 1 --win 1300x800
python tools/picture.py candle-list --saved ../_agents/saved/KeboldsCandle-look2.lua --at 26,4 \
    --under <a screenshot of the window> --out tools/out/pictures/candle-list-vs-game.png
```

- `--size WxH`: the screen in pixels; `--scale S`: the UI scale (UIParent is size / scale units). The defaults,
  1417 x 874 at 1.2, are the owner's screenshot of look test 3 (`_agents/shots/17.webp`); the scale was worked out
  from that picture (the map's 676 units cover about 812 pixels, the list's 410 about 491), **not read from the
  game**.
- `--win WxH`: the window's saved size (`settings.lookWin`), in UI units.
- `--saved FILE`: a `SavedVariables/KoboldsCandle.lua` of the game. Its `KoboldsCandleDB` is in place before the
  addon loads, the character is the saved file's own and its completed quests are the saved list's: settings, hub names
  and other readings then come from the file.
- `--at X,Y`: the window's top left at that screen pixel, as a drag in game would put it (the addon centres it).
- `--under IMAGE [--opacity 0.5]`: a real screenshot of the same size beneath the picture, drawn at that opacity:
  the quickest way to see where the two differ.
- The PNG needs Playwright and the Edge already installed (`channel="msedge"`). Without them the HTML is still
  written; open it in a browser. Hovering an element shows the frame path that made it, the texture's name and
  the font.

The **layout report** is printed for every scene and is as useful as the picture:
unresolved regions (cannot be placed: no anchor, anchored to something not placed), calls the stand-in does not
implement (counted, never swallowed), text over its box (by the stand-in's width estimate), regions outside
their parent frame or outside the window (unclipped), zero-size regions with content, the templates used and
whether each has a stand-in, and globals read that the stand-in lacks (names starting with a capital).

`python tests/py/test_picture.py` (in `python tools/build.py --test`) checks the geometry on frames with known
answers and that every scene gives a display list with no unresolved region, a sane number of items and no
script error. It needs no browser.

## How it works

1. `tests/lua/picture_client.lua` installs `tests/lua/client.lua`'s world (quest log, maps, events, timers ...)
   and replaces its UI part with regions that are laid out: `CreateFrame` (every frame type the game has, a
   template applied from `PC.TEMPLATES`), textures, font strings, `UIParent`, `GameTooltip`, `WorldMapFrame`, font
   objects, `C_Texture.GetAtlasInfo`, item, coin and portrait helpers. Anchors are resolved as the game does
   (one point and a size, two opposite points, `SetAllPoints`, relative to the parent, another region or a name,
   with relativePoint and offsets), with effective scale, visibility through the parent chain, strata, frame
   levels, draw layers and sublevels, clipping (`SetClipsChildren`, scroll frames) and alpha. `GetLeft` /
   `GetWidth` / `GetStringWidth` / `GetStringHeight` answer from that layout, so code that measures itself gets
   real numbers. Frame state lives outside the frame tables, so a field the addon reads raw (`frame.width`) is
   nil as in the game.
2. `tests/lua/picture_scenes.lua` boots a character (Horde Undead Paladin, level 36, in Undercity: the owner's),
   loads every `.toc` file and the data addon as `tests/lua/client.lua` does, runs the scene, lets 1 s of timers
   run and every visible `OnUpdate` fire once, and writes the display list: one item per visible texture or text
   in draw order, `{ kind = rect | texture | text, x, y, w, h (screen pixels, top left origin), rgba, texture,
   texcoord, text, font, size, flags, justifyH, justifyV, wrap, clip, owner, ... }`.
3. `tools/picture.py` writes one absolutely positioned element per item and screenshots the page.

## Adding a scene

In `tests/lua/picture_scenes.lua`:

```lua
Scenes.add("my-scene", "what it shows", function(pc, o)
  local NS = Scenes.boot(pc, o)              -- the default character, every .toc file, logged in
  pc.client.slash("look")                    -- whatever opens the window (a slash command or an NS call)
  o.window = NS.Window.frame()               -- optional: lets --at move it
end)
```

`Scenes.boot(pc, o, function(state) ... end)` changes the character before login (`state` is
`tests/lua/client.lua`'s: `player`, `map`, `completed`, `log`, `maps` ...). The scene shows in `--list`, in
`--all` and in the test at once. A template the new window uses that has no stand-in is reported
("template:<name>" under calls not implemented): add a shaped stand-in to `PC.TEMPLATES` and a colour for its
parts to `STANDINS` in `tools/picture.py`.

## What is a stand-in (none of it is a Forever fact)

- **Font objects** (`PC.FONT_OBJECTS`): the retail defaults as commonly known: `GameFontNormal` /
  `GameFontHighlight` FRIZQT 12, the `Small` ones 10, `Large` 16, `QuestFont` FRIZQT 13, `QuestTitleFont`
  MORPHEUS 18, `NumberFontNormal` ARIALN 14 outline; gold, white and grey for Normal, Highlight and Disable,
  dark brown for the quest fonts. PLAN.md records only that these objects exist on Forever, not their values.
  The owner's client appears to replace the general font objects with a wide sans face; the tool does not
  imitate that.
- **Text width** (`PC.TEXT`): an average character width of 0.50 x size for FRIZQT, 0.42 ARIALN, 0.52 MORPHEUS,
  0.48 otherwise; capitals x1.3, m and w x1.45, thin letters x0.5; a line is 1.2 x size high. Never measured.
- **Letter shapes**: the mockup's faces stand for the game's: Friz Quadrata -> Marcellus, Arial Narrow ->
  Archivo Narrow, Morpheus (and Skurri) -> Metamorphous, from Google Fonts with local fallbacks (offline the
  picture uses Georgia / Arial Narrow). The browser draws the text with those faces inside boxes the stand-in
  measured, so a word can look a little wider or narrower than its box: **positions are what the picture is
  for**, not letter shapes.
- **Honest widths, `PC.TEXT.fit`** (2026-12-15, the review of M1-095): a scene that sets it (the hub cards' `draw(...,
  { fit = true })`) has each one-line text drawn exactly as wide as the stand-in measured it (`nat` in the JSON;
  `tools/picture.py` spaces the letters after the page and its fonts load, `white-space:pre` keeps a leading space).
  The PNG then cuts with "..." only what the layout cut, and a text the layout keeps whole is never cut by the page's
  whole-pixel rounding. Letters look spaced or squeezed; widths are right. Scenes without it are drawn as before.
- **Templates** (`PC.TEMPLATES`): ButtonFrameTemplate (portrait 62 at -5, 7; title bar 21; Inset from 4, -60 to
  -6, 26; close button 24 at the top right), PortraitFrameTemplate, BasicFrameTemplate(WithInset),
  InsetFrameTemplate, UIPanelButtonTemplate (22 high, a `Text` in GameFontNormal), UIPanelCloseButton,
  UICheckButtonTemplate, InputBoxTemplate, SearchBoxTemplate, PanelTabButtonTemplate, LargeItemButtonTemplate
  (147 x 41, icon 39), BackdropTemplate, TooltipBackdropTemplate, scroll bar, sliders, WowStyle1DropdownTemplate.
  Sizes are guesses shaped like Blizzard's.
- **Art** (`STANDINS` in `tools/picture.py`, one table): the game's textures cannot be read off-game, so each is a
  flat colour chosen by its name: parchment `QuestBG-Parchment` about `#dcc79d`, map art (file data ids) a tan
  `#b9a16a` with faint tile edges, an item or spell icon a dark square with a thin border (round for a
  portrait), `AvailableQuestIcon` a yellow "!", coins as small discs, template parts as the frame's browns and
  reds. Candle's own art (`KoboldsCandle/Art/*.tga`) is the real picture, used as a mask tinted by the
  texture's vertex colour, with its texcoords. A name with no stand-in is hatched grey. The texture's name is in
  each element's `title`.
- **Atlases** answered by `C_Texture.GetAtlasInfo`: only `QuestBG-Parchment` (seen on Forever, PLAN.md 7).
- **Items**: names from Candle's own data, icon 134400, quality 1; coins through a stand-in
  `GetCoinTextureString`; `GetMaterialTextColors` answers stand-in colours.

## Limits

- No mouse: hover tints, tooltips and highlight layers are not drawn (HIGHLIGHT layers are skipped). A scene
  can call a frame's scripts to get a state.
- Frame levels are kept simply (a child is its parent's level + 1 unless set); within one strata and level,
  frames draw in creation order.
- A parentless frame is taken as scaled like UIParent.
- Text is never cut by the stand-in except where the box is fixed and too small (then it is reported, and the
  browser cuts it with "..." by the stand-in face's real width).
- The map shows no zone art and no revealed pieces beyond what the data addon's reveal table gives; the stand-in
  client explores only Durotar, so for a zone the table lacks the map widget writes "Map pieces ... not known yet" where the
  game drew the whole map.
- Anything the owner's client does differently (its replaced fonts, another UI addon's skin) is not imitated.

## Scenes (since 2026-11-18, notes/standard-window.md)

`candle-list`, `candle-quest`, `candle-marker`, `candle-icons`, `candle-glyph`, `candle-noart`, `candle-noart-icons`,
`candle-objectives`, `candle-bags`: the window (`/candle`, `KoboldsCandle/Window.lua`). The look test's scenes
(`look-undercity`, `look-quest`, `look-flat`) were removed with `LookTest.lua`; the template stand-ins they used
(ButtonFrameTemplate and the rest) are kept as a general library of the tool.

Wave C (2026-11-21), each builder's own, named after the builder: `shell-bar`, `shell-table`, `shell-zonelist`,
`shell-zonelist-dungeons`, `shell-zonelist-find`, `shell-key`; `list-normal`, `list-compact`, `list-roomy`,
`list-goals`, `list-filter`; `filters-bar`, `filters-wrapped`, `filters-set-menu`, `filters-range-menu`;
`table-default`, `table-level-desc`, `table-filters`, `table-picker` (on the stand-in shell `tests/lua/table_shell.lua`);
`search-groups`, `search-many`, `search-group-open`, `search-person`, `search-nothing`; `level-36-horde`,
`level-zone-open`, `level-everything`; `sheet-controls`, `sheet-nomark`, `sheet-goal-hidden`, `sheet-block`,
`sheet-chain39`; `graph-needs-and-opens`, `graph-nothing`, `graph-whole-chain`, `graph-narrow`; `settings-panel`,
`settings-foot`, `settings-combat`, `settings-reset`. And the merge's, the real pieces together in Candle's own
window with no stand-in shell: `wavec-quest-graph` (the quest page with "Needs and opens" open), `wavec-all-quests`,
`wavec-search`, `wavec-level`, `wavec-settings`. The finishing pass's, for what the fixes changed visibly:
`wavec-search-person-map` (a person row's gold "map" link, Thrall unfolded), `wavec-all-quests-chips` (All quests
as it starts: the Side chip set, "More filters"), `wavec-list-log-shown` (the list's bar at Level 50 to 60 with two
quests held: "Your log is always shown."), `wavec-sheet-overruled` (a done mark the game's list overrules: the line
above the chips and "Clear my mark"; in the PNG that line is cut at its end because the browser's face is wider than
the stand-in's estimate: the game measures the real text).

Since the merge every scene's `Scenes.boot` sets `GraphBox.LINES = "rects"` (the stand-in has no `CreateLine`), and
`candle-quest` / `candle-bags` show the graph block folded: in the 384 wide quest column a long quest name in a graph
node is cut at three lines by the font string (`SetMaxLines`, GraphBox's design), which the report counts as text
over its box, and those two scenes are held to the whole report. Two reports carry such a by-design cut:
`wavec-quest-graph` (two graph node names) and `table-filters` (a name cut in the table's name column; it was so in
the TABLE builder's own tree).

## Checked against the game (2026-11-18, look test 3, before it was removed)

`look-undercity` with the owner's look-2 saved file, the window moved to (26, 4) and drawn at half opacity over
`_agents/shots/17.webp` (`tools/out/pictures/look-undercity-vs-game.png`): the 16 numbered circles land on the
game's circles, the title bar, the three buttons, the Up button, the zone band, the map box, the key band, the
list's header, chips, group header, giver line, rows and the status line line up within about 2 to 4 pixels.
Differences: text width (the owner's wide replacement face against Marcellus: the game's "Owen Thadd" runs into
"(73.4, 33.0)", the stand-in's does not, as the addon places the second text by its own width estimate); the
first group's name ("Magic Quarter" in game, "near Owen Thadd" here: the hub name comes from a reading newer
than the saved file used); 13 against 12 done (the saved file is a day older); map art and the portrait icon are
stand-ins.

The Compendium (M1-035, `notes/wiki.md`): `compendium-demo` (the demo page of `tests/lua/wiki_demo.lua`, made-up,
shaped like the prototype's `creatures_1.png`), `compendium-tree-shut` (the Browse tree folded into its strip),
`compendium-placeholder` (a section with no page built yet). Each report: 0 unresolved, 0 calls the stand-in lacks,
0 text over its box, 0 outside, 0 zero size. The section headings' small diamond draws as a square here (the stand-in
does not draw `SetRotation`).
