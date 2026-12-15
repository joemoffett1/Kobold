# UI redesign, second round (2026-11-17)

**Status: answered (owner, 2026-11-17).** More details is good and stays on the same page; **"Where this came
from" is not shown anywhere in the quest box** ("more back end stuff that the user wouldnt need to see"); both
frames are built into the next test; the list beside the map is as the mockup draws it. The second in-game test
is being built from this (`notes/looktest2.md`). Still open: question 5. This replaces
the "Look" part of `notes/ui-proposal.md`; its layout part (Map, Table and Both as views of one window) stands.

Mockups: `notes/ui-mockups-v2.html`, published privately at https://claude.ai/artifact/KVRa24vZACXBkxF3nSwTS3.
Westfall's quests, givers, positions, rewards and drop chances in it are from Candle's data; the character, the
quest states, the item icons and colours, and the terrain are stand-ins.

## What the owner saw (look test, `/candle look`, four screenshots)

"I dont really like this look very much. It might look better with the map but the artifacts you gave me looked
a bit better. I would actually prefer if the quest detail box looked a little more in line with the quests from
the dungeon journal addon where it mirrors similar style to the standard quest box. We can have the more
granular details in a detailed view if we want but also the table view would have all these values. Lets go back
to the drawing board here. Can start from scratch on the UI if needed."

He sent two references: a Dungeon Journal addon's quest view and the game's own quest log page. Both have a
parchment page, a decorative title, short headed sections (Objective, Starts at, Turn in, Description, Rewards),
reward items as buttons with an icon and a coloured name, and XP and money as small boxes.

## What the look test proved on Forever (facts, from the screenshots)

- `FontString:SetFont` works and reads back: four faces took (the game's `Fonts\FRIZQT__.TTF` from
  `GameFontHighlight`, `Fonts\ARIALN.TTF` from `ChatFontNormal`, and the two guessed file names shown as
  Morpheus and Skurri), at every size tried (11 to 22).
- A wrapped paragraph's height is read from the game ("paragraphs: height read from the game").
- Our own art loads: the round-ended chips and the flame drew; no green square.
- Flat panels, tints and bars from `SetColorTexture` draw as designed; the segmented switches and the list work.
- Not answered yet: wheel, drag, resize and Escape; the saved `collect.look` has not been read.

## Why it fell short of the first mockups

- The mockups had a map filling the window; the test had none.
- A browser draws thin, even type; the game's Friz Quadrata at 11 to 13 px is wide and heavy, so the same
  layout reads denser.
- Chips, stat boxes and bars are the furniture of a web tool. Next to the game's own windows they look foreign,
  and the quest page lost what makes a quest page recognisable.

## The new direction

1. **The quest box is the game's quest page.** Parchment, the game's quest title and quest text fonts, sections
   in this order: title, level and "available from level N" and the state, Objective, Starts at, Turn in,
   Rewards ("Choose one reward" item buttons, "You will receive", then XP, money and reputation boxes). Nothing
   else on the first view.
2. **More details** opens the rest under it on the same page: what comes before and what it opens, requirements
   as met / not met, XP by your level, where to find each objective with its drop chance, labels, where the
   values came from. The table view carries every one of these as a column.
3. **The window around it** comes in two candidates in the mockup: "Game style" (dark frame, gold titles, the
   game's red buttons, as the Dungeon Journal reference) and "Flat" (the earlier Slate frame). The quest box is
   the same in both.
4. **The map is there from the first build**, with one numbered circle per group of givers; picking a quest
   shows its start and end on it.
5. **The list** is the game's style too: one icon for the state, the name in gold, a quiet second line.

## How it would be built (so the next test matches the mockup)

- The parchment, the quest fonts and the reward buttons should be the game's own, not a drawing of them. Which
  font objects, textures and templates the Forever client has for its quest page is **not recorded yet**: read
  Blizzard's UI source for the `forever` branch first (as PLAN 2.3 did), then probe each at run time with a
  plain fallback. A texture that is missing shows as a green square, so the first in-game look decides.
- Item icons and item colours come from the game by item id; an item the client has not loaded yet shows its
  name alone until it arrives.
- `Kit.lua`'s canvas, font probe and paragraph measuring stay; its colour tables, chips and bars go.
  `LookTest.lua` is replaced by the next test.
- The next test is one window with the map, the list and the quest box, both frames switchable, so one round of
  screenshots settles the frame.

## Questions for the owner

1. **Is the quest box right?** Anything missing from the first view, or anything that should move behind More
   details? (The game's own Description text is not in the data: only what the game shows the player's own
   character is ever saved, so the box has Objective but no Description unless the quest has been seen.)
2. **Frame: Game style or Flat**, or build both into the next test and decide from screenshots? Recommended:
   both in the test.
3. **More details on the same page (as drawn), or as a second page with a Back button?** Recommended: same page.
4. **The list beside the map: one line with a state icon (as drawn), or the two-line rows of the look test?**
5. Still open from round one: which view the window opens on (suggested Map), the table's filters, window size
   (1100 x 700), dropping the old window once the new one is whole.
