# "Needs and opens": the quest box's picture (wave C, GRAPH; `KoboldsCandle/GraphBox.lua`)

Built 2026-11-21, off-game only, NOT seen in game. What a quest needs and what it opens, drawn as a small picture
on the quest page: the quest in the middle, what it needs to the left, what it opens to the right. It replaces, in
the quest box, what the removed Web page showed (`notes/standard-window.md`). It only draws: a click on a node
opens that quest in Candle's own box.

## How it is reached

- **The block.** At load, `GraphBox.register()` calls `NS.QuestSheet.block("graph", { order = 45, title = "Needs
  and opens", paint = GraphBox.paint })` (order 45 since the wave C merge: after "Turn in" 40, before "Quest chain" 50) (the contract of `notes/wave-c-d-plan.md` 3.1, made by SHEET). When
  `QuestSheet.block` is absent nothing is registered and `/candle graph status` says so.
- **`/candle graph <quest id>`**: the neighbourhood as text, always there: "Needs all of", "Needs one of", "Comes
  after", "Opens", "Cannot be done with", how many quests two steps each way and in the whole chain.
- **`/candle graph status`**: whether the block is on the page, how lines are drawn (CreateLine or rects, and why),
  the last picture (quest, mode, steps, nodes, edges and segments, junctions, labels, size, what was cut), pool sizes,
  paints (built and placed / skipped because nothing changed), how the chain link repainted.
- **`/candle graph lines auto | rects`**: CreateLine when the client has it (default), or always the kit's rects.

## The painter's contract (as built)

`GraphBox.paint(parent, id, env, w) -> height`. `parent` is SHEET's frame for the block, at the block's top left;
GraphBox draws from its top left, `w` wide, and returns the height it used. The block's title is SHEET's to draw.
GraphBox keeps one set of pooled frames per `parent` (weak keys): a repaint with the same quest, width, mode,
`NS.envVersion()`, side and character places nothing (`stats.skipped`). Another quest always opens on its
neighbourhood (never on the whole chain).

## The picture

- **Two steps each way** (`Graph.around(id, env, 2)`), laid out by `Graph.layout` with the node width worked out
  from the block's width: `(w - pads - gaps) / layers`, at most 150. When that is under 90 (`SIZE.minW`; 50 until
  the wave C review) the picture is **one step each way** with wider nodes and the line under it says "+N more
  before" (left) and "+N more after" (right), counted from the two-step layout's layers against the quest's (a quest
  in the quest's own layer counts as after). In the standard quest box (327 wide) that is one step each way, three
  columns of about 100, the wide kind: a long name has the node's whole width beside its mark (two steps would be five
  columns of about 55 with names cut at three lines under a corner mark). Two steps show from about 500 wide.
- **Two node styles**: from 90 wide, the mark at the left and two lines of name beside it; narrower, a smaller mark
  in the top corner and up to three lines under it. Node heights follow the game's own line height
  (`GetStringHeight` of three lines in the names' face, read once; 14 when the game gives none:
  `GraphBox.metrics`). Names are `Model.taggedName`, cut by the font string itself (SetMaxLines).
- **Marks and colours**: the list's mark (`QuestSheet.markOf`, i.e. `View.mark`, drawn with `Skin.mark`; "in
  progress" drawn as the take mark, as the list does) and a 3 px bar in the state's colour (`Skin.colour`). The open
  quest is the dark card with a gold name.
- **Lines**: the layout's orthogonal edges, 1 px, as rects of the kit or `CreateLine` lines (probed once with
  `type()` and `pcall`). "all" and "next" in ink, "any" in the link red, "parent" dim ink, breadcrumbs and loops light.
- **"all of" / "one of"**: a quest with two or more "all" lines coming in has a small "all of" above its node
  (ink); a layout junction (two or more "one of" alternatives shown) has a red dot where the lines meet and "one of"
  above the quest (red). Rows get more room (17 instead of 8) when any label is drawn.
- **Hover**: `Panel.questTip`'s lines (read only, without the list's shift-click line), then "Click to open this
  quest" or "This quest". **Click**: `NS.Window.openQuest(id)` when it exists, else `NS.Window.open(id)`; the open
  quest's own node does nothing. Errors go to `NS.caught`.
- **Show the whole chain** (only for a quest in a chain): `Graph.chain` laid out with nodes 112 wide (wider when
  the block allows), in a ScrollFrame as wide as the block, scrolled so the open quest is in view; dragging moves it
  sideways ("drag sideways to see the rest"); "Back to this quest" returns. The drag starts from a press anywhere on
  the picture, nodes included (review L3: the nodes are Buttons above the ScrollFrame, so only the gaps took it); a
  press that moved more than `SIZE.dragSlop` (4) is a drag and the node's click after it opens nothing, a still press
  is the click. A rebuild for the character's state (`NS.envVersion`) keeps the scroll position; it recentres only
  when the open quest or the mode changed, and a drag under way goes on (review L5). The drag's OnUpdate exists only between
  the press and the release (and is removed when the frame hides). After the link's click the page is asked to
  lay out again: `QuestSheet.changed()` when SHEET offers it, else the window's `state:emit(State.scopes("box"))`,
  else the block alone is repainted in place.
- **Nothing before or after**: one line, "Nothing needs to be done before this quest, and it opens nothing.", as
  high as it wraps to (`GetStringHeight` + 4, at least `SIZE.line`; review L11). A quest not in the data: "Candle's
  data does not have this quest."
- The repaint key's character is `env.key` (review L10: it read `env.char`, no field of the env).

## Assumed, not seen in game

- That `CreateLine` exists on Forever's frames and draws a 1 px line with `SetStartPoint("TOPLEFT", canvas, x, -y)`
  / `SetEndPoint` / `SetThickness(1)` / `SetColorTexture`; the status says what answered.
- That a ScrollFrame nested in the quest sheet clips the chain, and that `GetCursorPosition` / `GetEffectiveScale`
  give the drag's distance in UI units.
- That a node Button inside the picture gets the click and hover with the page's scroll frames around it (the zone
  list's popups did not, but they were children of the window with a strata of their own; these have none).
- The sizes (node widths, heights, gaps, the label room) are off-game guesses; the first look in game decides them.

## Tests and pictures

`tests/lua/graphbox_mock.lua` (112 checks): registration with a stood-in `QuestSheet.block` and without it, the text
command, the plan (two steps at 520, one step of wide nodes with +1 / +3 at 327 and of tall nodes at 240, a drag
from a node and a still click, the scroll kept over an env version and under a drag, env.key, the wrapped empty line, centred at 900, "all of" on Bandarion Keep, "one
of" dots on Agamand Heirlooms, the 11-quest chain of The Dead Fields scrolling, the two Fields of Grief named apart),
the painter (pools, nothing placed on a same repaint, leftovers hidden, clicks through `openQuest` / `open`, a
failing click caught, hover lines, the chain link and its three repaint paths, the drag, CreateLine and rects, the
status). Picture scenes `graph-needs-and-opens`, `graph-nothing`, `graph-whole-chain`, `graph-narrow` (after
`candle-whole-quest` in `tests/lua/picture_scenes.lua`) stand SHEET's block in by painting each registered block
after the sheet's own blocks, under a "head" with its rule.
