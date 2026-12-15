# The Monsters tab under the map: design A, picture tiles (2026-12-14)

`KoboldsCandle/HubTabMonstersData.lua` (logic, no game call) and `KoboldsCandle/HubTabMonsters.lua` (drawing): the
Monsters tab's own body in the shelf (`notes/hub-shelf.md` "Bodies"). Target: the owner's pick,
`docs/work/kobolds-compendium/prototype/tools/shots/shelf_monsters_A_wild.png` and `..._city.png`. **Not seen in game.**

## What it shows

- **The bar** (22 high): three chips at the left, "Your quests first" (default) / "By level" / "By kind" (the order
  is kept for the session); at the right one line of key: a sample badge "0/2", "your quest needs it · gold edge
  elite · silver edge rare" (the short words when the long ones do not fit by the client's measure; neither: the words
  alone, cut by the game). By kind: the kinds and their counts instead ("Undead 31 · Humanoid 28 · Beast 8").
- **The tiles**: about 122 x 60 at 900 x 218 (7 x 3 = 21 shown), 116 x 59 at 738 x 152 (6 x 2 = 12); with the
  shelf's "Showing" band up (20 less) still 3 rows at 900 (tiles 52 tall). Whole rows only; the wheel scrolls a row a
  notch; a thin thumb at the right edge when there are more rows. Each tile: the picture (the FIGURE or the kind
  icon), the level range top left in the game's difficulty colour for the character (`Rules.colour` with the
  creature's highest level: grey / green / yellow / orange, red for 5 or more above), "×45" top right (its spawn
  points on this map, the page's "Spawns here"), a yellow badge "4/15" bottom left when a held quest needs it (the
  player's own count; green once that objective is done or the quest is ready to hand in; the mark "!" alone when no
  count could be read, never "?/8"), ELITE / RARE ELITE / BOSS (gold edge) or RARE (silver edge, `hubQ1`) bottom
  right, the name on a strip (held at both sides: the game cuts it with "...", whole in the tooltip).
- **Order**: Your quests first = open needs, then finished needs, then the rest; each by level, then name. By level:
  lowest first, no level last. By kind: ONE flow (no heading tiles: at 738 x 152 a heading would cost a monster's
  place), the kinds in `KIND_ORDER` (Humanoid, Beast, Undead, Demon, ...), "Other" last.
- **The foot line** (small, dim, under the last row when scrolled to the end; whole in its tooltip): a place with
  fewer monsters than one row says "Nothing else to fight in Undercity. Its 141 people are under NPCs."; then the
  counts the list leaves out, in the shelf data's words (`THEIRS_NOTE`, `UNKNOWN_NOTE`, `FOLK_NOTE`), then the model's
  `note`.
- **Wait / empty**: the model's `wait` ("Reading this zone's creatures...") or `empty` line in the tiles' place;
  "Sorting by kind..." while By kind reads the kinds.
- **A click** on a tile = a click on a monster row: `NS.HubShelf.pickFromBody(frame, row)` (its places on the map,
  its page at the side). The picked tile (`HubShelf.isPickedInBody`) is lit: a double gold edge, a lighter name
  strip, its name in gold. Hover: a gold edge (no HIGHLIGHT texture). Only the left button acts.
- **The tooltip**: the name; "Level 55-56 elite" in its colour; "Kind: Undead" (with "~" when the data's kind is
  the original game's, the family for a beast or demon); "45 places on this map"; one line per held quest ("Needed
  for X: 4/15", "...: drops <item> (8)", "Done for X ..." in green); the guess line for a `row.guess` monster; the
  figure's state when there is none ("No figure: the game has not loaded this monster...", or figures off); "Click:
  show on the map".

## Where each thing comes from

| | From |
|---|---|
| the monsters | `NS.HubShelfData.model(host.state, env, "mob")` rows, as they are (the shelf's side rule) |
| the kind | `WikiData.cp("kind", id)` (the Compendium part's `C.kind`), read once per creature and session; only for the tiles shown, all rows only for By kind (40 a frame) |
| the kind icon | `Skin.resolve("creature:<Type>[/<Family>]")`, `Skin.CREATURE_ICON` / `CREATURE_FAMILY_ICON`, `CREATURE_NEUTRAL` (the question mark) for none |
| the badge | `TipIndex.build(env)` (the tooltips' index: kill objectives and creatures dropping an item objective) and `View.objectives` (the cards' counts); built again only when the log holds other quests |
| level colour | `Rules.colour` (its `hard` = red) and `Skin.colour` |

## The figures

Seen in game 2026-11-26 (`notes/faces.md`): a model frame of ours draws; `SetCreature(npc)` draws a creature the
game has loaded and nothing otherwise; `GetModelFileID()` one second later tells the two apart. NOT known: many model
frames at once. So:

- a `PlayerModel` frame only for a VISIBLE tile, made the first time that tile needs one, and only for the first 21
  tile places (`T.SIZE.figMax`, the default size's tiles, review SM2): a larger window shows more tiles, the ones past
  the 21st keep their kind icon. The frames are reused on scroll and resize (counted in `hubtabmonsters_mock`: The
  Barrens wheeled through at 1800 x 520, 45 tiles, then 738 x 152: 21 frames in all);
- ONE `SetCreature` a frame (`T.SIZE.perFrame`); the calls are the quest page's (`ClearModel`, `Show`,
  `SetCreature`, a second later `GetModelFileID`); a frame is also cleared when its tile changes creature or has no
  figure, so a pooled frame never shows a leftover creature;
- the kind icons' 32 file names are not in PLAN.md: after setting one, the texture is read back (`GetTexture`, then
  `GetTextureFileID`, under pcall); nil, "" or 0 from every answer = the neutral icon for that kind for the session
  (`T.setIcon`, `T.badIcons`). Whether Forever answers nil for a missing file is NOT known;
- the answer per creature is kept for the session: "drawn" (shown at once next time, no second check), "absent" (not
  asked again while the body shows; asked once more the next time the tab is shown, as a creature met since may now
  be loaded: a deliberate departure from "kept for the session", so a walk up to a monster can bring its figure);
- a tile shows its kind icon until its figure is known to have drawn; once drawn, a repaint never puts the icon back;
- the model frame is SHOWN during the one-second wait (as the probe's and the quest page's were): a loaded figure may
  appear over the icon for up to a second before the icon goes;
- the work is the body frame's own `OnUpdate`, set only while an ask is pending and cleared when none is and on
  `hide` (a hidden frame's OnUpdate does not run). Not the shelf's `busy`: that would re-read the model and the
  quests' counts every frame;
- `/candle hub figures on | off` (`settings.hubFigures`, on when not saved): off = no model frame is ever made, every
  tile its icon; turning it off hides the made ones.
- A client that makes no model frame, or whose `SetCreature` raises, or has no `GetTime`: every tile keeps its icon.

The camera is the model frame's default (nothing called): how a figure is framed in a 120 x 42 box is not known.

## Contract

```
NS.HubShelfBodies.mob = { build, layout, paint, hide }      (no count: the data's own; no busy)
HubTabMonsters.figuresOn() / setFigures(on) / figuresCommand(rest) / figure(id) / forgetFigures()
HubTabMonsters.pump(frame) / press(frame, i) / scroll(frame, rows) / setOrder(frame, key) / view(frame) / slots(frame)
HubTabMonsters.clock (GetTime), .stats { models, sets, checks, mostAsks, modelReads, paints, kindReads }
HubTabMonstersData.layout(w, h), window(n, L, first, note), order(), setOrder(k), reset(), kindOf(id), kindStep(rows),
  kindsReady(rows), forgetKinds(), needs(env, rows), countText(o), levelText(r), levelColour(r, env), tiles(rows,
  env, order, needs), tilesFor(model, env), kindLine(info), tip(tile), foot(model, list, L, env), forget(), stats,
  SIZE, ORDERS, ORDER_LABEL, KIND_ORDER, KIND_SLICE (40), RANK
```

Tile: `{ key = "mob:<id>", id, row (the shelf's row), name, lo, hi, level, colour, count, countText, need = nil |
{ text | nil, done, open, quests = { { quest, name, text, have, need, done, via } } }, rank = nil | { word, edge, say },
kind (By kind), guess }`.

## Numbers (off-game, the shipped data of 2026-12-14, Horde)

Undercity 2 monsters; Western Plaguelands 73 (kinds Humanoid 28, Beast 8, Undead 31, Elemental 3, Other 3); The
Barrens 154 (the worst: By kind reads its kinds in 4 frames of at most 40). A paint reads the kinds of the shown tiles
only (at most 21), one model call, and builds nothing when nothing changed. Figures: one ask a frame; 21 tiles take
21 frames plus the one-second check.

## Tests and pictures

- `tests/lua/hubtabmonsters_test.lua` (logic, plain tables and the shipped data), `tests/lua/hubtabmonsters_mock.lua`
  (the drawing on the stand-in client, inside the REAL shelf). 14 deliberate breaks, all caught.
- `tests/lua/hub_tabmonsters_scenes.lua`: `hub-tabmonsters-wild` (half the figures "loaded"), `-wild-small`,
  `-nofigure`, `-city`, `-city-small`, `-bykind`, `-picked`, `-end`, `-wide-font`, `-empty` (Darnassus for the
  Horde), `-reading`. A figure cannot be drawn off-game: a drawn one is a labelled stand-in ("figure (in game)").
  The icons are the picture tool's dark squares.

## Differs from the prototype

- No small kill mark inside the badge (text only). The picture ground is flat (`hubPanel`), not the prototype's
  radial gradient. The silver edge is `hubQ1` (#9d9d9d), not the prototype's #b9c2cc (no new colour).
- By kind has no headings (the kinds are on the key line).
