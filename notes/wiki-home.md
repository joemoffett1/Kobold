# The Compendium's home page (M1-050)

`KoboldsCandle/WikiHome.lua` is logic only. It registers the page kind `home`, replacing Wiki.lua's one-line
placeholder (`Wiki.HOME`). The page is the prototype's Home A, "picture doors", the owner's pick (M1-007):
`docs/work/kobolds-compendium/prototype/compendium.html` CATS and homeA, shot `tools/shots/home_0.png`. Picture scene:
`compendium-home`. Test: `tests/lua/wikihome_test.lua`.

## The doors

`WH.DOORS` holds the nine doors in the prototype's order and words. Each door has:

- a title and its line;
- the section key, the landing it opens (`Wiki.open(kind, 0)`);
- an icon (the badge);
- a picture. That is either a loading screen of the game (`Interface\Glues\LoadingScreens\...`, with `focus` saying
  where the crop sits), or rows of the game's icons as the prototype's mosaics.

The texture paths are the Classic client's. They are ~ until seen in Forever, and a missing file leaves the dark
ground.

The page model is `{ bare = true, sections = { { kind = "doors", doors } } }`. These additive pieces draw it:

- `Wiki.lua` has the `doors` section kind and `m.bare`.
- `WikiPage.lua` has `P:doors` and the bare header. A bare page hides the header, which stays one pixel high as the
  body's anchor.

Each door is drawn as:

- a picture filling it;
- a dark band over its foot holding the badge, the title in light ink and the line;
- the count on a small dark chip at the top right corner, anchored to the text;
- one button over the whole door that opens the landing.

## The counts (not in the prototype)

The owner's session asked for counts on the doors. The prototype has none, so they are an addition.

- **Big tables.** Quests, creatures and items are counted in slices through `Wiki.wait`, `WH.SLICE` = 2,000 records a
  step. Hidden things are left out (`Wiki.hidden`). The Compendium part's creatures are counted only when the Quests
  part does not hold them.
- **The rest.** These are read at once from the sections' own lists, so they agree with the landings:
  - Places: the two continents' zones (`WikiPlaceData.contZones`).
  - Dungeons and raids: `WikiDungeon.instances().list`, unconfirmed and closed left out.
  - Reputation: shown factions with a place on the list.
  - PvP: `WikiPvpData.list()`, the ones known in Forever.
  - Professions and Classes and races: the section data.
- **A missing part.** A door whose part is not installed says "no data yet".
- **Kept.** The answers are kept for the session and counted again when a part registers later (`KoboldDB.parts`
  grows). `WH.reset()` clears them.

Measured: 20 steps, the worst 3 to 4 ms (os.clock).

## Not like the prototype

- The top bar is the Compendium's own: brand, back and forward, crumbs, search box, Map, close. It is not one big
  centred search box, and the Browse tree stays at the left.
- The counts are an addition.
- The pictures are the game's loading screens and icons, not the prototype's art files (scene_kal.jpg ...). Classes
  and races shows class icons and race portraits as the prototype does.

## Slash commands

- `/candle wiki` opens the Compendium on the home page. If it is shown on another page, it goes home. If it is shown on
  the home page, it closes.
- `/candle wiki <words>` searches as the box does, filter keys included.
- `/compendium` and `/kc` are the same command (`Chat.registerAliases`). They are registered at PLAYER_LOGIN, when
  every addon that is not load-on-demand has set its globals. Each is registered only when neither another addon's
  `SLASH_*` global (`Chat.slashTaken` reads them all, case-free, ours left out) nor the game's `hash_SlashCmdList`
  holds it; one another addon claimed is left to it, never overwritten. (Before the fix round
  the check ran at load and read only `hash_SlashCmdList`, which the game fills as commands are first typed: it
  always said free.) An addon loaded on demand after login is not seen: then the game runs whichever it finds
  first. No addon of ours uses `/kc`, and the game's Classic slash list has none. `wikihome_test` checks it.

## The doors' lines

Each door's line wraps as the prototype's does (white-space normal): the font string is a box from under the title to
the door's foot (two anchors), word wrap at that width, two lines at most. The badge and title sit `WP.DOORS.foot`
= 28 above the foot so a second line has room (review: "sell or teach" lost "teach" in the picture; the owner's wider
font would cut more). No width is estimated.
