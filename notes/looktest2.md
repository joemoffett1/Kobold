# The second look test (2026-11-17): `/candle look`

Built after the owner saw the first test (`notes/looktest.md`), did not like its look and chose the second-round
mockups (`notes/ui-mockups-v2.html`, `notes/ui-proposal-v2.md`): both frames in the test, More details on the
same page, no "Where this came from" anywhere in the quest box, the list beside the map as the mockup draws it.

**Nothing here has been seen in game.** `python tools/build.py --test --no-build`: 39 test files, 0 failed
(`tests/lua/look_mock.lua` 210 checks). No new `.toc` file: **`/reload` is enough** once the folder is copied.

## What `/candle look` opens

One window (1100 x 700, resizable 900 x 560 to 1800 x 1300, Escape closes), beside the old one (`/candle`):

- **Top bar**: Map (shown as selected; a click goes back to the list), **Game style | Flat** (the frame switch;
  the choice is saved as `settings.lookFrame`), Close.
- **Left: Candle's own map** of the zone (`NS.Map.create`, the widget of the Zones page, unchanged). Its own
  giver dots are switched off; over its canvas the test draws **one numbered circle per group of givers**
  (`Model.hubs`, the number = that group's quests for the character's side) and, while a quest's box is open, a
  flame at its start and at its end ("Starts", "Ends", or one "Starts, ends"). A click on a circle filters the
  list to that group (again: the whole zone). A right click on the map still goes up to the continent; picking
  another zone there moves the list to it when it has quests for the side. Pins asked for with "Pin on map" are
  drawn by the widget itself, as before.
- **Right, 410 wide: the list** (zone name, "shown of total", chips Everything / Can take / In your log / Done,
  one row per quest: a state icon, the name in gold, "Level N · giver · state", the XP at the character's level),
  **or the picked quest's box** with Back, Set as goal / Remove goal, More details / Fewer details.
- **The quest box = the game's quest page**: parchment; title; "Level N · Available from level M" and the state;
  Objective; Starts at and Turn in (who, where, coordinates, a "Pin on map" / "Remove pin" link); Rewards
  ("Choose one reward:" buttons, "You will receive:" buttons, then XP, money and reputation as small boxes).
  **More details** (saved as `settings.lookMore`) adds underneath: Before this (and the chain step), Opens,
  Requirements (Met / Not met / Not known), XP by your level (the character's bracket marked), Where to find
  (each objective's sources, a drop's chance with `~`, the likeliest first), Labels. **Nothing about where a
  value came from** (a test fails if a box names a data source).
- **Two frames**: "Game style" is the old kit's window (`NS.UI.window`: `ButtonFrameTemplate`, then
  `PortraitFrameTemplate`, then its plain fallback) with the game's red buttons (`UIPanelButtonTemplate` through
  `NS.UI.button`); "Flat" is `Kit.lua`'s panels and buttons. Each is a window of its own
  (`KoboldsCandleLookGame`, `KoboldsCandleLook`); the list, the map and the quest box are the same code in both.

Clicks change only the player's own notes: a goal (`NS.Goals`) and a pin by request (`NS.Pins`). No call acts on
a quest; `tests/lua/noauto_test.lua` passes.

## The game's own parts used, each probed, each with a fallback

Names are from Blizzard's UI source, branch `forever` (read 2026-11-17; `QuestInfo.xml`, `QuestFrameTemplates.xml`,
`SharedUIPanelTemplates.xml`). Whether each exists on the owner's client is what this test finds out; what the
probes found is saved under `KoboldsCandleDB.collect.look.parts` and printed by `/candle look parts`.

| Part | The game's | Probe | Fallback |
|---|---|---|---|
| Title and headings | font object `QuestTitleFont` | the global is a font object | the kit's own title / name style |
| Text | `QuestFont` | same | the kit's body style |
| Small text | `QuestFontNormalSmall` | same | the kit's small style |
| List (Game style) | `GameFontNormal`, `GameFontHighlightSmall` | same | the kit's styles |
| Parchment | atlas `QuestBG-Parchment`, else `QuestDetailsBackgrounds`, stretched over the box | `C_Texture.GetAtlasInfo` | a plain paper colour |
| Ink on it | `GetMaterialTextColors("Parchment")` | the call answers two colours | dark browns of ours |
| Reward buttons | `LargeItemButtonTemplate` with children `Icon`, `Name` (`Count` when there) | created once; children must be tables | an icon and a name on a dark box |
| An item's name, colour, icon | `C_Item.GetItemInfo` (else `GetItemInfo`), `C_Item.GetItemQualityColor` (else `GetItemQualityColor`, `ITEM_QUALITY_COLORS`) | each call tried | Candle's own item name, white |
| Loading an item | `Item:CreateFromItemID(id):ContinueOnItemLoad`, else `C_Item.RequestLoadItemDataByID` + event `GET_ITEM_INFO_RECEIVED` | each tried | the name from Candle's data stays |
| Item tooltip | `GameTooltip:SetItemByID` (only on the game's buttons) | the method exists | none |
| Money | `C_CurrencyInfo.GetCoinTextureString`, else `GetCoinTextureString` | each tried | "5s" as text |
| Window, buttons (Game style) | `ButtonFrameTemplate` / `PortraitFrameTemplate`, `UIPanelButtonTemplate` | the old kit's probe | the old kit's plain window and button |

**Texture files, which cannot be probed (a missing one draws as a green square): look at these three.**
`Interface\GossipFrame\AvailableQuestIcon` (the icon of a "Can take" row), `Interface\Icons\XP_Icon` (in the XP
box), `Interface\Icons\INV_Misc_Book_09` (the Game frame's round picture; the old window already uses it). Our own
art (`Art\dot.tga`, `Art\pin.tga`) loaded in the first test.

Not taken from the game: the other state icons (a "?" in gold for Turn in, in blue for In your log, a grey dot for
Done, a red "x" for a quest that cannot be taken, "~" for not known), because the source read today names no file
for them.

## Files

- `KoboldsCandle/Kit.lua` (+ about 280 lines): `Kit.OBJ` (styles that are a game font object when there),
  `Kit.fontObject`, `Kit.atlasOk`, `Kit.template`, `Kit.paperColours`, `Kit.item` / `Kit.onItem` /
  `Kit.itemArrived`, `Kit.qualityColour`, `Kit.parts`, `cv:Tex`, and `Kit.record` now writes `v = 2` with `parts`.
  The first test's looks, faces and sizes are still there (the Flat frame's own text uses them).
- `KoboldsCandle/LookTest.lua`: rewritten (model: `Look.listRows`, `hubRows`, `boxBlocks`, `spots`, `layout`,
  `lines`; the window in two frames; `/candle look`, `look game | flat`, `look more [on | off]`, `look zone
  <name>`, `look quest <id>`, `look parts`, `look print`, `look help`). The first test's page, sample sheet and
  its `look slate | parchment | candlelight | size | font | fonts | samples` words are gone.
- `tests/lua/look_mock.lua`: rewritten. `tests/lua/toc_mock.lua`: the look words it runs.
- `KoboldsCandle/KoboldsCandle.toc`: one comment line.

Saved: `settings.lookFrame` ("game" | "flat"), `settings.lookMore` (boolean), `settings.lookWin` (as before),
`collect.look` (`v = 2`, `parts`, `frame`, `paper`, `shell`, `itemButtons`, `map`).

## Assumptions (none confirmed on Forever)

1. A font object passed to `FontString:SetFontObject` takes (the first test only proved `SetFont`).
2. `SetAtlas` stretches the parchment over the box without tiling; its natural size is smaller than the box.
3. `LargeItemButtonTemplate` is a Button about 147 x 41 with `Icon` and `Name`; its size is read back, else that
   size is assumed. Two fit side by side in the 354 px text column.
4. The 10th value of `C_Item.GetItemInfo` is the icon (Kobold's Shiny reads the 11th as the vendor value).
5. In the Game frame the bar's buttons sit at 64, -30 from the window's top left (right of the round picture,
   under the title) and the body starts 60 below the top: guesses, as every other size here.
6. Text widths are still the kit's estimate (`Kit.CHAR_EM` 0.55 of the font size); a font object's size is read
   from the object.
7. The map widget's canvas keeps its size in `canvas.kW` / `kH` (it does today); the circles are placed from it.

## Known limits

- The numbered circles are this test's own drawing over the widget; hovering one shows nothing yet, and they are
  not drawn on a continent or the world.
- Only the first giver and the first ender on the zone's map get a flame.
- "+ N more sources" under Where to find is said, not unfolded.
- The Table view, the search box and the Now / Goals tabs of the mockup are not in this test.
- Switching the frame opens the other window at the screen's centre, not where the first one stood.

## What the owner should do in game

1. Copy is done by the planning session; type `/reload`, then `/candle look`.
2. **Screenshot 1**: the window as it opens (Game style: the map with its numbered circles, the list).
3. Click a quest with rewards to choose from (in Westfall: Patrolling Westfall, The Killing Fields).
   **Screenshot 2**: the quest box.
4. Click **More details**. Scroll the box with the wheel. **Screenshot 3**.
5. Click **Flat** in the top bar. **Screenshot 4** (the same quest in the other frame).
6. Say, in words:
   - is the paper the game's parchment or a plain tan colour; do the title and text look like the quest log's?
   - are the rewards the game's item buttons with icons and coloured names, or dark boxes?
   - any green square (the "Can take" icon in the list, the XP box, the round picture)?
   - do the circles sit on the quest givers; does a click on one filter the list; do the two flames sit right?
   - does text run out of its box anywhere; does the box scroll; do Back, Set as goal and Pin on map work?
   - which frame reads better, and any red error text.
7. `/candle look parts` prints what the client had; `/reload` saves it for the planning session to read.
