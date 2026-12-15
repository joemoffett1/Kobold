# A quest beside the map (slice S15, ticket M1-074, 2026-12-14)

The quest's page in the hub's right column. Built to the open decision M1-074-D1's recommended answer: Candle's own
finished quest page (`QuestSheet.lua`), in the hub's dark look, not the mock-up's sketch (`questSide()`). The
contract is `notes/hub.md` 3.3.2; the window's side choice is `notes/hub-seams.md`. **Not seen in game.**

## What it draws

All in `KoboldsCandle/Panel.lua`, the part headed "The quest's page beside the map". When the window's hub layout is
applied (`Panel.hubLook()`: `NS.Window.hubShown()`, else `NS.Hub.on()`) the panel's quest box is drawn this way:

- A top line 40 high, a rule under it: the chip "< Your quests" at the left (`st:back()`: the cards again) and the
  chip "More details" / "Fewer details" at the right (`st:toggleMore()`). Beside another view (All quests, At my
  level, Search) the left chip reads "< Close". The chips are anchored to the column's two edges, never to a width.
- Candle's page as it is: the title (wraps; a same-named quest carries its tag, `Box.lua` through
  `Model.taggedName`), Set as goal / Hide this quest / Mark done, the state line, the objectives, the description,
  Starts at / Turn in with "Pin on map", "Getting there", "Needs and opens", the chain, rewards, and with More
  details the rest (Requirements, Keep in mind ...). The giver's picture where the page leaves room (QuestSheet's own
  rule; the picture tool cannot draw it).
- At most `Panel.HUB.read` (620) wide, from the column's left margin (14): 382 at the mock-up's 410, 598 at
  1900 x 1000, 620 in a 1569 wide column at 3400 x 1300. Left, not centred: in a wide column a centred page reads as
  a card floating mid-column; at the left it reads as a page beside the map (`hub-a-quest-3400`).
- It scrolls inside the column (the wheel, 48 a notch, a thin thumb at the column's right), never past its end.
- At the foot, for a quest held: `QuestSheet.actions`' Abandon / Share / Track bar, the very same bar, placed at the
  reading width with a rule over it. A quest not held has no foot.
- The ground is `hubWin`, the cards' own ground.

### How the dark look is had

- The page has its own painter (`QuestSheet.create` on frames of its own, made the first time the hub look is
  wanted), given a palette: `host.palette`, `Panel.hubPalette()`, the hub's colours under the page's names (`ink` ->
  `hubText`, `inkTitle` -> `hubGold`, `inkDim` -> `hubDim`, `inkRule` -> `hubLine2`, `link` -> `hubBlue`, `inkWarn`
  -> `hubRed`, `inkOk` -> `hubGreen`, `inkBad` -> `hubRed`), every other name read through to `Skin.C`. The painter
  keeps it as `self.C` and its colour reads take `self.C or Skin().C` (QuestSheet's only change for this, fix round
  2026-12-14). `Skin.C` is never written; the old window's painter has no palette and reads `Skin.C` as before.
- A block another file registered on the page (`QuestSheet.block`: "Needs and opens", `GraphBox.lua`) reads
  `Skin.C`, so it keeps its parchment inks; after the paint each such block's frame gets a card of a dimmed paper
  under it (`Panel.hubCard`, `Panel.HUB_CARD` = `#c2ae86`, about 85 % of the paper over the ground). GraphBox's inks
  on it (WCAG contrast): `ink` 7.3:1, `link` 4.9:1, `inkDim` 3.2:1. GraphBox's own light node boxes stay as it draws them.
- The page beside the map folds blocks its own way: `QuestSheet.folded` (one table) holds the hub's folds while the
  hub look is on and the old window's while it is off (`Panel.hubFoldSwap`, at the switch; the same table, its keys
  exchanged). "Needs and opens" starts folded beside the map (`Panel.HUB_FOLD`); the player's click unfolds it as
  anywhere; the old window's fold is never touched by the hub.

## Behaviour

- Opens from a row of the shelf's quest tabs, a card's name, a quest mark on the map (`Win.filterMarker` with one
  quest), and any other `st:openQuest`. The window shows the panel in the side rectangle (S01a's choice) and clears a
  picked monster (`Hub.select(nil)`).
- The map does not move for a row of this zone. A card's row under "In your log, elsewhere" opens at its own zone:
  that is `HubCards.lua`'s recorded choice (as `Panel.rowClick` does in the old list), not this slice's.
- The shelf outlines the open quest's row (`HubShelf.isPicked`, S04).
- Opening and closing a quest is not a step of the history: Back and Forward in the top bar do not change
  (`notes/hub.md`, "One history").
- "< Your quests" brings the cards back at the scroll place they had (HubCards keeps its own offset).
- Escape follows the window's one order (`notes/hub-open-close.md`): with a quest open beside the map it closes the
  window; the next open is fresh, on the cards.
- Switched off with a page open: the old box again (Back, More details, the parchment, the foot where it was), and
  on again the hub's page.

## Rules kept

- No automation: Track, Share and Abandon are only the bar's own buttons (`QuestSheet.lua` `A:click`); this part
  names no game action and calls no click by name. `noauto_test.lua` and `actions_mock.lua` are unchanged.
- With the hub off nothing of this is made or run: `P:hubSync` answers at once, and the old box reaches the hub's
  code only behind `self.hubMode` (`P:paintBox`, `P:scrollSheet`). The rest of `Panel.lua` is unchanged
  (`Panel.searchBox`'s "enter" mode too).

## Tests and pictures

- `tests/lua/hubquest_mock.lua` (92 checks): the hub off untouched; a shelf row, a card and a map mark; the top
  line, the old chrome hidden, the page's own painter and palette, the inks, `Skin.C` behind a write guard during
  every hub paint (never written), the reading width at 410, 1900 and 3400, the foot and each of its three buttons,
  More details, the wheel, the pick cleared, the history, the shelf's outline, the cards' scroll place, a block of
  another file in its own ink on the dimmed card, a block that raises, the painter's own paint raising half way
  (Skin.C, the blocks' paints, the next paint), the hub's folds kept apart from the old window's, the old page's
  colours after hub use, the cards' track box agreeing with the bar, the switch off and on, Escape, the source
  guards. The breaks of `Panel.lua` were tried one at a time; each failed it.
- Scenes (`tests/lua/hub_quest_scenes.lua`): `hub-a-quest` (and `hub-a-quest-vs-mockup` with `hub_0.png` under it),
  `hub-a-quest-min`, `hub-a-quest-1900`, `hub-a-quest-3400`, `hub-a-quest-long` (four objectives, More details, scrolled),
  `hub-a-quest-done`, `hub-a-quest-take` (no foot), `hub-a-quest-graph` ("Needs and opens" unfolded),
  `hub-a-quest-wide-font`.

## Left, and differs from the mock-up

- The mock-up's sketch (a big title in the quest's colour, a box of three figures, "QUEST · in your log" beside the
  back button) is not drawn: D1's recommendation. The title is in the hub's gold.
- The giver's picture's edge is made inside the paint (`P:pictureFrame`, `C.inkRule`), so it takes the palette's
  `inkRule` (`hubLine2`) beside the map; its tint behind the figure is a literal (`{ 0.16, 0.12, 0.08 }`).
- The rewards' XP icon is the texture `Interface\Icons\XP_Icon` (QuestSheet's rewards). It shows as an empty
  square in the pictures because the picture tool draws every `Interface\Icons\` file as a plain dark square
  (`tools/picture.py`, `icon`); PLAN.md records it drawn in game. Not a missing texture.
- Our words, not read by the owner: "< Your quests", "< Close", "More details", "Fewer details".
