# UI redesign: proposal (2026-11-16)

**Status (2026-11-17): the owner confirmed all three views; the look test was built and he saw it in game and
did not like the look. The "Look" section below is superseded by `notes/ui-proposal-v2.md` (the quest box
follows the game's own quest page); the layout section stands. Build nothing further before his answers there.**

The owner loaded the first build in game on 2026-11-16: "an ok start but I really don't like the UI direction.
Using the style from kebolds shiny ui is a bit clunky and hard to read a lot of text which is needed for a quest db
addon. I want a more modern style with a nice visual map as well (can have a map and a table view)."

Clickable mockups of everything below: `notes/ui-mockups.html` (published privately at
https://claude.ai/artifact/LWy52c2oHBw6mzbynqrzXA). Westfall's quests, givers and positions in it are from
Candle's data; the character, quest states and other zones' counts are invented; the terrain is a placeholder.

## Why the first build reads badly (from the code)

- Window 1060 x 640 (`WIN` in `CandleShell.lua`): rail 132, zone column / map about 146, details pane 390. The
  quest table gets the rest and carries eight columns (`QuestTable.lua`).
- Every text uses the game's font objects (`GameFontHighlightSmall`, `GameFontHighlight`) in 20 / 24 / 28 px rows.
- The details pane is a `UI.table`: objectives, requirements and rewards are table lines, not paragraphs.
- The map is one view of the Zones page's side column, not a page of its own.
- The frame is Blizzard's (`ButtonFrameTemplate`, `UIPanelButtonTemplate`, `InsetFrameTemplate`).

## Two separate choices

### Layout

| | A. Atlas (recommended) | B. Journal | C. Workbench |
|---|---|---|---|
| Shape | Map fills the window, a 384 px panel on the right: the zone's quests, or the picked quest's page. Map / Table / Chains switch in the top bar; the table replaces the map, the panel stays. | Three columns: zones with progress bars (200), quest list (330), reading page (the rest). Map view puts the map in the middle. | Map top left, table under it, quest page on the right, all linked. |
| For | The map is the centre; same shape as the game's map with its quest log; no rail. | Widest reading page; closest to what exists; works where a zone has no map. | Map and table at once. |
| Against | Narrow reading panel (a Widen button takes it to 560); leans on the map drawing in game (U4). | Map is a second view; the zone column always costs 200. | Three small areas; needs about 1280 x 800 or it is cramped again. |

First recommendation: A, with a Widen button on the quest page.

**Owner's reply, 2026-11-16**: "I do like all 3 to be honest. For the Journal view I'd like to see it be more
table view like with queryable values. Could we support all 3 views or would this be scope creep in any way?"

**Answer, and the plan unless he says otherwise: all three, as views of ONE window.** A switch in the top bar:
Map (Atlas) | Table (Journal) | Both (Workbench) | Chains (the Web page). They are arrangements of the same four
parts, each built once: the map widget, the quest table, the quest list (two-line rows), the quest page.

- **Map view**: map + 384 px panel (list, or the picked quest's page; Widen to 560).
- **Table view** (the Journal, re-cut as he asked): a query bar over a full-width table; the quest's page opens
  450 px wide on the right when a row is picked. No zone column: the zone is one of the filters. Filters: zone
  (one, several, all), level range, needs level, XP at least, state, type labels, side, giver, reward (item,
  money, reputation by faction), chain, "not yet seen in Forever", text. Every column sorts; a column picker.
  The model is new pure logic (`Model.query(filters, env)` or similar, tested off-game) over what `Rules`,
  `Labels` and `Model.questRow` already give; filtering all 5,535 quests is spread over frames as `Counts` is.
- **Both view**: map over table with a draggable divider, quest page on the right. Built last so it can be cut;
  only comfortable from about 1280 x 800.

Not scope creep as long as the parts are shared: the extra cost is the query bar, the divider, and one more
round of the owner's screenshots per view. It would be creep as three separately designed windows. **Kept out
for now**: saved queries, a typed query language, exporting results.

The rail goes: Atlas / Now / Goals are tabs in the top bar, Search is a box that is always there, Settings a
gear.

### Look

- **Slate (recommended)**: flat warm-dark panels, thin lines, one candle-amber accent.
- **Parchment**: paper surfaces with dark ink, dark leather top bar.
- **Candlelight**: Slate frame and lists, paper only for the quest's page.

All three drop Blizzard's frame art, red buttons and gold headings. They differ only in a colour table, so the
look can be chosen late or shipped as a setting.

## Rules for every option

- A type scale of our own (title 20, names 14, body 13 to 14, small print 12) set with `SetFont`, not the game's
  font objects. Body text in a plain face: the plainest font the game ships, or one bundled open-licence font
  (needs the owner's yes: a new file; credit in `NOTICE.md`).
- Two-line quest rows: level box, name, state chip; under the name, dim: giver, XP, chain step, labels.
- State is a word in a coloured chip (Can take, In your log, Turn in, Locked, Needs level N, Done). Colours keep
  the meanings of PLAN 4.3 (red = cannot take, grey = no XP). `~` stays the mark for "not seen in Forever".
- The quest page top to bottom: title, state, labels; chain as numbered steps; why it is locked; four facts
  (level, needs level, XP now, side); objectives as a wrapped paragraph; XP by level as bars (`Xp.brackets`);
  requirements as ticks and crosses; starts / ends with Pin on map; rewards; opens; sources folded at the bottom.
  All from `Model.questDetail`, which does not change.
- Lines of text at most about 70 characters (520 px), whatever the panel's width.
- Table view: Quest, Level, XP, State, Giver, Hub, Chain by default, a column picker for the rest, 28 px rows.
- No side scrolling; the window starts 1100 x 700 and stays resizable.

## The map

- Fills the Atlas; drag to move, wheel to zoom, a breadcrumb (World > continent > zone) in place of Up.
- One numbered circle per hub (`Model.hubs`), which opens into its givers on zoom or click.
- Linked both ways: a circle filters the list to its hub; a picked quest shows its start and end as candle pins
  and fades the rest. No line between them, no arrow.
- The legend and the chip bar are the same filter.
- Hover cards in the new type (quests, levels, states of a hub).
- On a continent: each zone's done / total and a tint for how well its level range fits the character.
- The player's position, when `C_Map.GetPlayerMapPosition` answers.
- Art: the game's own, fully explored, as `CandleMap.lua` draws it now, edges slightly darkened. Pins on the
  game's world map stay by request only (owner's decision, unchanged).

## What is and is not known to work in the client

| Wanted | How | Known on Forever? |
|---|---|---|
| Flat panels, lines, tints | `SetColorTexture` (the kit's plain skin already uses it) | Ask the owner what drew |
| Rounded corners, chips, soft shadow | Our own stretched art from `tools/make_art.py` | Depends on our art loading (flame pins vs green squares) |
| Font and size per text | `FontString:SetFont(file, size)` | Not confirmed; fall back to the font object |
| Wrapped paragraphs | Word wrap + reading the string's height | Not confirmed; relaxes the kit rule "nothing reads a size back from the game" for the quest page only |
| Map zoom and drag | Scaled frame inside `SetClipsChildren` (the Web page does this) | Not confirmed |
| The map art without fog | As built | **U4, not confirmed** |
| Blur, real shadows | Not available to addons | Designed without |

## What changes in the code

Stays as it is (about 8,800 lines and their tests): the data files, `DB`, `Core`, `Rules`, `Xp`, `Labels`,
`Chains`, `Graph`, `Model`, `Where`, `Now`, `Game`, `Goals`, `Counts`, `Collect`, `Survey`, `Alerts`, `Chat`.
Pages keep handing the window row tables; tests keep reading rows.

Re-dressed (about 10,900 lines): `CandleUI.lua` (a new kit: panel, text scale, chip, row, button, field, segmented
switch, scroll area, table; the Blizzard-template paths removed), `CandleShell.lua` (top bar in place of the rail,
side panel in place of the split), `CandleMap.lua` (zoom, hub circles, selection; its geometry and fog code
stay), `QuestTable.lua`, `PaneQuest.lua`, the `Page*.lua` views, `Pins.lua`'s panel and legend.

## Order of work

1. **Look test** (one session): the new kit plus one real page in it (quest list and quest page of one zone),
   beside the old window. One screenshot from the owner settles fonts, sizes and colours.
2. **Frame and map**: top bar, breadcrumb, search box, side panel; map zoom, hub circles, linked selection.
3. **Table and quest page**: the query table (filters, sort, column picker); the full quest page.
4. **The rest**: Now, Goals, Chains (the web), Search results, Settings; the old kit removed.
5. **Both view**: map over table, divider, linked selection. Last; can be cut.

Steps 2 to 5 can run as parallel sessions with file ownership (as 5b and 5c). Each step needs the owner's look in
game before the next: off-game tests cannot see pixels.

## Questions for the owner

1. Views: all three as views of one window, built Map, Table, Both? Which does the window open on? (Suggested:
   Map.) Are the query fields listed above the right ones; is any missing?
2. Look: Slate, Parchment or Candlelight? (Recommended: Slate; the others possible later as a setting.)
3. May one open-licence font be bundled? (Otherwise the plainest font the game ships.)
4. Window 1100 x 700 to start? (Workbench would need about 1280 x 800.)
5. What did the first build do in game: did Candle's map draw the zone art, were pins flames or green squares,
   any error text?
6. Drop the old look entirely rather than keep two? (Recommended: drop.)
