# A picture of the person on the quest page (FACES, ticket P2-037)

**M1-055 (2026-12-13):** the old faces test's saved record (`collect.survey.faces`) is dropped at load with the rest of `collect.survey`; the picture on the quest page stays.

Short version: **built on 2026-11-27, after the probe's answer of 2026-11-26.** The quest page shows the quest
giver in a small box at the right of its head when the game has that person loaded, and nothing when it has
not. The probe is removed. The figure on the quest page itself has not been seen in game yet. Sections 1 to 5
below are the history that led here (written 2026-11-21, before the probe ran).

## 0. The answer, and what is built

### What the owner saw (2026-11-26, Orgrimmar, a quest giver targeted; decision P2-037-D1)

| Box | Call | Seen | Model file at 1 s and at 4 s (the saved record) |
|---|---|---|---|
| 1. you | `SetUnit("player")` | a figure | 959310 |
| 2. your target | `SetUnit("target")` | a figure | 917116 |
| 3. your target, by its number 3144 | `SetCreature(3144)` | a figure | 917116 |
| 4. a giver from the data in this zone (10880) | `SetCreature(10880)` | a figure | 917116 |
| 5. a giver from the data in another zone (6784) | `SetCreature(6784)` | empty | nothing |

So: a model frame of ours draws on Forever; `SetCreature(npc id)` draws a person the game has loaded and nothing
for one it has not; and **`GetModelFileID()` one second after the call tells the two apart** (a number for every
box that drew, nothing for the one that stayed empty). `SetCreature` itself answers nothing either way. The
record is `collect.survey.faces` in the game's saved file; a full `/candle survey` keeps it. Not explained: the
first survey (2026-11-16) once got a file number and the owner saw an empty box, in a box shown for 5 seconds.

### What is built (`QuestSheet.lua`, the section "The giver's picture"; `tests/lua/giver_picture_mock.lua`)

- **Whose picture.** The first giver the page names under "Starts at", when that giver is a person
  (`Box.lua` puts the person's number on the block: `npc`). An object or an item that gives the quest: none.
  The person the quest is handed in to gets none (PLAN.md M8 names the giver only).
- **Where and how big.** `QuestSheet.PIC`: 64 wide, 72 tall, its right edge on the page's right edge, its top
  directly under the title (and the "(part 1 of 5)" line when there is one). There it stands beside the chips,
  the level line and the state line, whose right side is empty on most pages.
- **No text moves, ever.** The page is laid out exactly as without the picture. Every line that stands beside
  the picture's place reports how far right it reaches by the game's own measure (`GetStringWidth`, the chips'
  own widths); the picture is asked for only when all of them end at least 8 left of it. A line that could not
  be measured, another file's block or the objective lines in that place mean no picture. So a page with a long
  "Not yet: ..." reason or three wide chips has no picture; a long title does not matter.
- **The calls, the probe's in the probe's order.** `CreateFrame("PlayerModel", nil, <the page's content frame>)`
  once per page, `SetSize`, `EnableMouse(false)`, a tint and a 1 px edge as textures of the frame (hidden). Per
  giver: `ClearAllPoints`, `SetPoint`, `ClearModel`, `Show`, `SetCreature(npc id)`, and 1 second later
  `GetModelFileID()`. A number: the tint and edge are shown ("shown"). Nothing: the frame is hidden ("absent")
  and the page is as it was. Each model call is checked with `type()` and made through `pcall`. Different from
  the probe: the parent is the page (the probe's was `UIParent`), no strata is set, the box is 64 x 72 (150 x
  150), and the tint is lighter.
- **Nothing runs.** One `C_Timer.After` per ask, through `NS.after`; it carries the ask's number and does nothing
  when the giver has changed, the page was hidden (the content frame's `OnHide`: the window closed, Back to the
  list) or scrolled past the picture. No `OnUpdate`, no event. A repaint of the same giver asks nothing again.
- **Scrolling.** `Panel.scrollSheet` tells the page how far it is scrolled (`sheet:scrolled`); past the picture's
  top the picture is taken off, back above it it is asked for again (a second's wait). This is because it is not
  known whether a model frame is cut at the page's edge the way text is.
- **A giver with no model stays without one** until the page is opened again (another quest and back, or the
  window closed and opened): walking into the giver's zone with the page open does not bring the picture.
- **The switch.** `QuestSheet.pictureOn()` / `setPicture(on)`, saved as `settings.giverPicture`, on when nothing
  is saved; the row "A picture of the quest giver" under Look in the settings panel.
- **What the page records** (for tests and `tools/picture.py`): `view.picture = { state = "none" | "asked" |
  "shown" | "absent", npc, why, box, file, x, y, w, h }`. Scene `candle-giver` draws the box; no figure can be
  drawn off-game.
- **The probe is removed**: `Survey.facesCommand`, its helpers, `Survey.FACE_METHODS`, and
  `tests/lua/survey_faces_mock.lua`. `/candle survey faces` now says so in one line.

### Not seen in game

- The figure on the quest page (the probe's boxes were children of the screen, 150 x 150, in the DIALOG strata).
- How the figure is framed in a 64 x 72 box (whole body, small). The camera calls exist on the frame
  (`SetPortraitZoom`, `SetCamDistanceScale`, `SetPosition`, `SetFacing`: recorded by the probe) and none has been
  called; a closer view is a later step once he has seen this one.
- Whether the figure can be seen for a moment before its box (the frame is shown for the wait, as in the probe).
- That `GetStringWidth` of a wrapped line answers the unwrapped width (either way a wrapped line counts as too wide).

---

History, as written on 2026-11-21: **not built. The two recorded answers say the model frame took the call and
loaded nothing.** A new look-only probe, `/candle survey faces`, asks the one question still open: does any way of
filling a model frame draw a person on this client.

## 1. What the survey recorded

Two surveys asked question U3 (PLAN.md 2.4: "does a `PlayerModel` frame draw an NPC the character has never
met?"). Each put two 200 x 200 `PlayerModel` boxes on screen for 5 seconds and called `SetCreature(npcId)` on a
quest giver from the data: one standing in another zone (left), one in the character's zone (right).

| | Survey of 2026-11-16 (build 70938) | Survey of 2026-11-17 (17:43 local, build 70959): **the two answers nobody had read** |
|---|---|---|
| Where it is | `notes/client-data.md` section 2, PLAN.md section 7 | `collect.survey.models` in the game's saved file, `WTF/Account/<account>/SavedVariables/KoboldsCandle.lua`, read on 2026-11-21 (the `.bak` beside it holds the same) |
| The frame | `PlayerModel` and `ModelScene` can be created; the model has `SetCreature`, `SetDisplayInfo`, `SetUnit`, `GetModelFileID` | the same (`frames.PlayerModel = "ok"`, `ModelScene = "ok"`, all four methods `"function"`) |
| Giver in another zone | `SetCreature` ran without error; no model file id | Calvin Montague (6784): `created = true`, `setCreature = { ok = true, n = 0 }`, `fileID = { ok = true, n = 1 }` with no value |
| Giver in this zone | `SetCreature` ran without error; model file id 997378 | Apothecary Zinge (5204): the same three lines, again no value |
| What the owner saw | a box and nothing in it | not recorded |

How to read the second column: `setCreature = { ok, n = 0 }` means the call raised no error and returned nothing.
`fileID = { ok, n = 1 }` with no first value means `GetModelFileID()`, asked one second later, answered `nil`:
**no model was loaded in either box**, the giver in the same zone included (the first survey had got a file id
there, and the owner still saw an empty box).

## 2. What that means

- `SetCreature(npcId)` on a person from our data does not give a picture on Forever as tried: twice no error,
  three times of four no model, and the one time a file id came back nothing was drawn.
- It is **not** known whether a model frame of ours draws anything at all. Every try so far used `SetCreature`
  on a person the character was not looking at. `SetUnit` and `SetDisplayInfo` exist and were never called.
- So the answer to "does the game allow it" is **not yet, and not ruled out**. Nothing was built on the quest
  page: a box that stays empty for every quest giver is worse than no box.

## 3. The probe that settles it: `/candle survey faces`

Look-only, in `Survey.lua` (a changed file: `/reload` is enough). It shows a row of 150 x 150 boxes of our own
in the middle of the screen for 15 seconds, each numbered in its caption and filled a different way:

| Box | Call | What it tells |
|---|---|---|
| you | `SetUnit("player")` | whether a model frame of ours draws anything at all |
| your target (only with something targeted) | `SetUnit("target")` | whether a person in front of the character can be drawn |
| your target, by its number (only when the target is an NPC) | `SetCreature(id from the target's GUID)` | whether `SetCreature` works for a person the game has just shown |
| the giver in this zone, the giver in another zone (from the data) | `SetCreature(npcId)` | the first surveys' test again, beside boxes that may work |

After 4.5 seconds chat prints the model file each box reports. Saved under `collect.survey.faces`: the target's
kind and NPC number (a player's GUID is never kept, only the word "Player"), what each call answered, the model
file id at 1 and at 4 seconds, and whether 15 method names exist on the frame (`Survey.FACE_METHODS`: the camera
and position calls a later build would need; only their existence is recorded, none is called). A full
`/candle survey` afterwards keeps the record. Test: `tests/lua/survey_faces_mock.lua` (36 checks).

**What the owner does:** stand next to a quest giver, target them, type `/candle survey faces`, and say which
numbers show a figure and which stay empty. That is the whole answer; the saved file is only needed if the
answer is odd.

## 4. What each answer leads to

| He sees | Then |
|---|---|
| No box shows anything, "you" included | Model frames of ours do not draw on Forever. FACES is closed as not possible; the probe is removed. |
| "you" and "your target" show, every `SetCreature` box stays empty | A picture only of a person the character is looking at. The quest page could show the giver only while the player stands at them, which is when the game's own quest window already shows them: probably not worth building. His call. |
| "your target, by its number" shows, the data givers stay empty | `SetCreature` works for people the game has seen this session. A picture that appears for givers met lately and stays out otherwise (PLAN.md M8: "the plain text kept when no model appears"). Buildable, small. |
| A data giver shows | Buildable for every quest giver: a model box at the head of the quest page (`QuestSheet.lua`), hidden when no model file comes back within a second. |

The remaining untried route, `SetDisplayInfo(displayId)`, needs each person's display id, which the shipped data
does not hold (it would be a data step in `kobold-db` from the client's creature tables). It is only worth
probing if `SetUnit` draws and `SetCreature` does not.

## 5. Assumptions (none seen in game)

- That `UnitGUID("target")` answers a GUID of the shape `Creature-0-...-<npc id>-...`. PLAN.md section 7 records
  that shape for mouseover; for the target it is assumed. When it does not, the probe shows the boxes that need
  no target.
- That `SetUnit` takes a unit word as in the original game. It is called inside `pcall`; an error is saved.
- The probe is throwaway: remove `Survey.facesCommand`, its helpers and its test once the answer is in.
