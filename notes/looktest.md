# The look test (2026-11-17)

Step 1 of "Order of work" in `notes/ui-proposal.md`: the new kit and ONE real page in it, in a window of its own
beside the old window, so one round of the owner's screenshots settles the look, the fonts and the sizes before
anything else is rebuilt. The owner gave the go-ahead on 2026-11-17.

**Nothing of it has been seen in game.** Off-game: `tests/lua/look_mock.lua` (374 checks) and `toc_mock.lua`; the
whole suite is 39 test files, 0 failed (`python tools/build.py --test --no-build`). Two new files in the `.toc`
(`Kit.lua`, `LookTest.lua`, 40 files now), so **the game must be restarted**, a `/reload` is not enough.

## What was built

| File | What |
|---|---|
| `KoboldsCandle/Kit.lua` | The new kit, `NS.Kit`: three looks as colour tables, the type scale set with `SetFont`, the font probe, text width and wrapped-paragraph height, a canvas (pooled texts, rectangles, art pieces, click areas), a flat button, a segmented switch, the saved probe record. No Blizzard template, frame art or font object unless `SetFont` does not take. |
| `KoboldsCandle/LookTest.lua` | `NS.Look`: the model (`Look.zone`, `listRows`, `pageBlocks`, `sampleBlocks`, `layout`, `lines`), the window (`KoboldsCandleLook`, 1100 x 700, resizable 900 x 560 to 1800 x 1300, Escape closes it) and `/candle look`. |
| `tests/lua/look_mock.lua` | Rows of a zone and of a quest in each of the nine states, the looks, the font probe with `SetFont` working / refusing files / missing / doing nothing, sizes, wrapping, what fits at the smallest window in every size, the window's clicks, wheel and switches, the commands, and the same on the real data. |
| `KoboldsCandle.toc`, `tests/lua/toc_mock.lua` | The two files listed last; load order checks; the look test's words run with every file loaded. |

The old window, its kit (`CandleUI.lua`) and every page are untouched. The look test reads the existing logic
only (`Model.questRows`, `Model.questDetail`, `Rules`, `Labels`, `Xp`, `Chains`); none of it changed. It pins,
marks, tracks and changes nothing (a test searches the two files for those calls).

### The window

- **Left**: the two-line quest list of one zone: the zone the character stands in when it has quests for the
  character's side, else the first zone that has (`/candle look zone <name>` picks another). Line one: level box
  (the number in the difficulty colour of PLAN 4.3), name, state chip. Line two, dim: giver, XP at your level,
  chain step, labels. The chip's words: Can take, In your log, Turn in, Done, Needs level N, Locked, Not for
  you, Locked out, Not known.
- **Right**: the picked quest's page, top to bottom as the proposal lists it: title and id; state and label
  chips; the chain as numbered steps (the quest itself marked), or "Needs first" for a quest in no chain; why it
  cannot be taken (a note with a red bar); four facts (Level, Needs level, XP now, Side); Objectives (the text as
  a wrapped paragraph, then each objective and where it is); XP by level as bars (`Xp.brackets`, your bracket
  marked); Requirements (a green / red / amber square and met / not met / not known); Starts and ends; Rewards;
  Opens; "Where the values came from", folded (a click unfolds). A line that names a quest opens it; Back returns.
- **Switches** (two rows under the top bar): Look (Slate | Parchment | Candlelight), Size (Smaller | Normal |
  Larger), Sample sheet, and Font (every face this client took).
- **Sample sheet** (replaces the page): every face with one sample line, the type scale, every state chip flat
  and with round ends from our own art, the level colours. At 1100 x 700 and Normal size it shows whole, in two
  columns: one screenshot of it per look. At Larger it may say "N more below: make the window taller".
- **Foot**: a flat chip beside a chip drawn from our art (`Art/dot.tga` in three pieces) and the flame
  (`Art/pin.tga`); then what the probes found: the font in use, the four sizes, whether paragraph heights were
  read from the game or estimated.
- Scrolling: the wheel moves the list three rows and the page two blocks. The page draws a block whole or not at
  all, so nothing is cut and nothing depends on clipping.

### Commands

`/candle look` (open or close), `look slate | parchment | candlelight`, `look size smaller | normal | larger`,
`look font <key>`, `look fonts` (what the probe tried and what took, in chat), `look zone [name]`, `look quest
<id>`, `look samples`, `look print` (the list and the page as chat lines), `look help`.

### Saved

`settings.look`, `settings.lookFace`, `settings.lookSize` (through `NS.rdEnum`; a bad value heals),
`settings.lookWin = { w, h }` (through `NS.rdObj` / `NS.rdNum`), and **`collect.look`**: what the font probe
found, written when the window paints: `{ v, day, build, setFont = true|false, look, size, face, wrap = "read" |
"estimate", win = "1100x700", faces = { "key;from;file asked;took|no;file read back;size read back;what SetFont
returned;why not", ... } }`. It sits beside `collect.survey`, not in it, because every `/candle survey` replaces
that table whole. `tools/import_collected.py` reads named keys only, so it ignores this one.

## The looks

`Kit.LOOKS[key] = { name, note, frame = palette, page = palette }`. Slate: dark frame and page. Parchment: paper
frame (dark leather top bar and foot) and paper page. Candlelight: Slate's frame, Parchment's page (the same
tables, so they cannot drift). A palette has 28 colours and 11 chip tones (the nine quest states, `label`,
`accent`). The four cannot-take states share one red chip in every look (PLAN 4.3). **Every colour value is my
choice for this test**, not a decision.

## Fonts: probed, never assumed

Which font files Forever ships is not a recorded fact, so:

1. The file is read from the game's own font objects with `GetFont()`: `GameFontHighlight` ("Game"),
   `ChatFontNormal` ("Chat"), `NumberFontNormal` ("Numbers"), `QuestFont` ("Quest log"), `GameTooltipText`
   ("Tooltip"). The last three objects are not recorded as existing on Forever: a missing one is skipped.
2. Four long-standing file names are tried as guesses and marked `~`: `Fonts\ARIALN.TTF`, `FRIZQT__.TTF`,
   `MORPHEUS.TTF`, `SKURRI.TTF`.
3. Each file is set on a hidden font string with `SetFont(file, 13, "")` and read back with `GetFont()`. It is
   offered only when `SetFont` raised no error, did not return false, and the file read back has the same base
   name. A file is listed once; at most five faces.
4. The face in use is the game's own ("Game") until the Font switch says otherwise. When nothing took, text
   uses the game's font objects (`GameFontNormalLarge`, `GameFontHighlight`, `GameFontHighlightSmall`), the bar
   says so, and Size changes nothing.

No font is bundled (not approved). The type scale is title 20, names 14, body 13, small 12; Smaller is one
less, Larger two more.

## Assumptions (none confirmed on Forever)

1. `FontString:SetFont` exists, takes a path read from `GetFont()`, and `GetFont()` afterwards returns that
   path. If `SetFont` on a missing file leaves the old font and still reads back the asked path, a face that
   does not exist would be offered: the sample sheet's line for it would then look like another face's.
2. A font string created from `GameFontHighlight` stays usable after a failed `SetFont`; `SetFontObject` by
   name restores it (the old kit already calls it by name).
3. `SetShadowOffset(0, 0)` removes the font objects' drop shadow (called on every string).
4. `SetWidth(0)` on a font string means "as wide as its text"; a width with word wrap off cuts the text with
   an ellipsis.
5. `GetStringHeight()` right after `SetWidth` + `SetWordWrap(true)` + `SetText` gives the wrapped height. When
   it gives none, the height is estimated and long paragraphs may overlap the line below or leave a gap. The
   foot says which happened.
6. `Kit.CHAR_EM = 0.55` (a character's average width as a share of the font size) and `Kit.LINE_EM = 1.35`:
   guesses behind every chip width, button width and estimated height. Too small and words overflow their chip
   or button; too large and they sit loose.
7. `SetTexCoord` on `Art/dot.tga` (a disc of radius 26 in 64 x 64) gives the round ends of a chip, and
   `SetVertexColor` tints it. Whether our `.tga` files load at all is still open (the same question as the pins: flames or
   green squares); the foot and the sample sheet show it.
8. The mouse wheel reaches the list and the page although click areas (buttons) lie over them.
9. `SetResizeBounds` or `SetMinResize`, `StartSizing`, `SetToplevel`, `SetClipsChildren`, `SetFrameLevel`:
   each called only when it exists.
10. The sizes of the game's font objects (16 / 12 / 12 / 10) are guesses used only for estimates when `SetFont`
    does not take.

## Known limits

- Requirements show a coloured square and a word, not a tick and a cross: a glyph needs art of our own
  (`tools/make_art.py`), left for the next step so this one adds no binary file.
- The label on a list line says "Chain 3 of 4" (how deep the chain is, `Chains.of`), the page's Chain section
  numbers the steps of `Chains.steps` ("step 4 of 7"); the two can differ when steps stand side by side. Which
  number the redesign shows is a decision for step 3.
- No tooltips, no right-click menus, no Pin on map, no map: this is the list and the page only.
- "+ N more sources" under an objective is said, not unfolded.
- The window is not in the minimap button's menu; `/candle look` only.
- A picture off-game: a throwaway renderer drew the window's geometry as HTML and it was looked at in a browser
  (the three looks, a locked quest, Larger, the sample sheet, 900 x 560). It showed and fixed: a block running
  into "more below", loud link colours in the chain, the sample sheet not fitting one screen. It uses the
  browser's fonts, so it says nothing about how the game renders them.

## What the owner should do in game

1. Restart the game (two new files), log in, type `/candle look`. The old window is still `/candle`.
2. **Screenshot 1**: the window as it opens (Slate, a quest's page). Click another quest or two first if the
   picked one is short.
3. Click **Sample sheet**. **Screenshot 2**. This one shows every font the client took, the four text sizes,
   every chip and the level colours.
4. Click **Parchment**: **screenshot 3** (the sheet), then Sample sheet again to see a quest's page on paper:
   **screenshot 4**. Click **Candlelight**: **screenshot 5**.
5. Try **Size**: Smaller and Larger. Say which reads best; a screenshot only if neither Normal nor Larger is
   right.
6. Try the **Font** switch on a quest's page with a long objective text. Say which face reads best for body
   text (the sample sheet already compares them side by side).
7. Tell me, in words:
   - the foot's two chips: is the second one round at the ends, or green squares? Is there a flame beside it and
     at the window's top left?
   - do long paragraphs sit cleanly above the next line (no overlap, no large gap)? The foot's last line says
     "height read from the game" or "height estimated".
   - do words fit inside their chips and buttons?
   - does the wheel scroll the list and the page; does dragging the top bar move the window and the bottom
     right corner resize it; does Escape close it?
   - any red error text.
8. `/reload` (or log out), then send `WTF/Account/<name>/SavedVariables/KoboldsCandle.lua`: `collect.look` in it
   holds exactly what the font probe found. `/candle look fonts` prints the same in chat.

What the answers decide: the look (question 2 of the proposal), the body face and whether a bundled font is
still wanted (question 3), the text size and so the window size (question 4), and whether rounded art can be
used at all.
