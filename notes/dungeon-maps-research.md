# Dungeon maps: where the pictures can come from (research, 2026-11-20)

The owner, after the dungeon probe: "The dungeon journal addon has all the maps for the dungeons. Can we get these
maps here in place of the UC map", then "Lets see if we can source our own artwork. Can you research that now".
Nothing here is built. Three sources: the client's own files in the workshop (checked directly), and two web
research passes (what is in Classic-family clients; licences of outside art). "Confirmed" below means checked in
our own files or quoted from the named page; everything else is marked.

## The short answer

**Most of the art does not need sourcing: it is already in the player's game client.** The Forever client lists
world-map tiles for every original dungeon and raid; it only lacks the table rows that would make the game show
them. Candle can draw them by file path and ship no picture. For the dungeons new in Forever there is a second
client source (the minimap's own tiles), and failing that only two outside routes that a public GPLv3 repo can
use. No original, openly licensed set of vanilla dungeon maps was found anywhere.

## 1. World-map tiles already in the client (confirmed in our files)

`kobold-db/sources/dbc/ManifestInterfaceData.csv` (product `wowf`, build 1.60.1.70938, 134,284 files) lists
`Interface\WorldMap\<Folder>\<Folder><floor>_<1..12>.blp`, twelve 256 px tiles a floor in a 4 x 3 grid whose
visible part is 1002 x 668: the same shape as the zone maps `CandleMap.lua` already draws.

| Folder | Floors | | Folder | Floors |
|---|---|---|---|---|
| Ragefire | 1 | | Maraudon | 1, 2 |
| WailingCaverns | 1 | | TheTempleofAtalhakkar | 1 |
| TheDeadmines | 1, 2 | | BlackrockDepths | 1, 2 |
| ShadowfangKeep | 1 to 7 | | BlackrockSpire | 1 to 7 |
| BlackFathomDeeps | 1, 2, 3 | | DireMaul | 1 to 6 |
| TheStockade | 1 | | Stratholme | 1, 2 |
| Gnomeregan | 1 to 4 | | Scholomance | 1 to 4 |
| RazorfenKraul | 1 | | MoltenCore | 1 |
| ScarletMonastery | 1 to 4 | | OnyxiasLair | 1 |
| RazorfenDowns | 1 | | BlackwingLair | 1 to 4 |
| Uldaman | 1, 2 (and 18) | | AhnQiraj | 1, 2, 3 |
| | | | Naxxramas | 1 to 6 |

- `ZulFarrak`, `ZulGurub`, `RuinsofAhnQiraj` have a folder of 12 files each but not under the floor naming: these
  are the OUTDOOR-style maps (those three are open-air instances). Not looked at further. The dungeon journal's
  own notes say "This client has no Zul'Farrak map".
- The manifest says the client KNOWS these names. It does not prove the pictures are in the owner's install.
  Evidence that they are: ForeverDungeonJournal draws the original dungeons from exactly these paths (its
  comment: "Classic dungeons use the client's own map tiles"), and DungeonPlanner and SimpleDungeonMap do the same
  (the latter on the TBC client). **One probe in game settles it.**
- A locale gap is reported by another addon (Forever Dungeon Routes): "the Russian, Spanish (Mexico) and Italian
  game clients do not have them". Not checked.
- No coordinates come with them: the client has no `UiMapAssignment` row for an instance, so a boss or a quest
  spot can be placed only from positions someone gives (not from world coordinates).

## 2. The minimap's own tiles (web research; not checked by us)

The minimap works inside dungeons, so the client holds top-down tiles for every interior. The DB2 table
`WMOMinimapTexture` gives, per interior model and group, a FileDataID and a block position; assembling them into
one picture needs each group's bounding box, a fixed 90 degree turn and the model's placement.

- **TerrainWorldMap** (MIT, `github.com/Dramacydal/TerrainWorldMap`) does this on WoW Forever and publishes the
  result as data: `Data_Forever/mapdata_wmo_tiles_dungeons.lua` and `..._raids.lua` (FileDataIDs and positions).
  MIT is compatible with GPLv3 with its notice kept.
- On Forever these tiles load only by NUMBER (`SetTexture(fileDataID)`); the path string resolves to nothing.
- Gaps it names: Blackrock Depths has no baked tiles; five of the new dungeons needed a key its tool lacked.
- This is the only client source that could cover Forever's new dungeons.

## 3. Testing that a file is there (web research)

- `C_UIFileAsset.GetFileID(path)`: listed for Forever 1.60.1; nil "if the file path is not known to the client".
  The cleanest test for the world-map tiles.
- `GetFileIDFromPath(path)`: exists on Forever; an unknown path gives a negative, temporary id.
- `Texture:SetTexture` always returns true: useless as a test. A number that does not resolve draws bright green.
- Nothing documents a test for a bare FileDataID.

## 4. Outside art, and what a public GPLv3 repo may ship

| Source | What | Licence of the PICTURES | Ship it? |
|---|---|---|---|
| ForeverDungeonJournal (Exehn) | 24 own map files + fallback copies of Blizzard tiles | no licence file; its art is credited to eintr.net, Santiago Reyes and Blizzard | No. Reading its files at run time when it is installed copies nothing, but depends on its file names |
| Atlas (Dan Gilbert, Atlas Team) | about 99 schematic maps with legends | project is GPL v2 or later; the images are never named; "Many Atlas maps use imagery derived from the game's minimap data"; its page asks reusers to contact the team and credit | Yes on the licence as stated, with a caveat: the underlying art is Blizzard's. Dungeon Maps Forever (GPLv3) already ships them |
| eintr.net walkthrough maps | 29 images, about 20 dungeons, mirrored from a dead site | none stated; author unknown | No |
| Santiago Reyes (sreyesmaps.com) | hand-drawn maps of Forever's NEW dungeons (Blackmaw Hold, Alcaz Prison, ...); no vanilla dungeons | all rights reserved; he has allowed three Forever addons to use them with credit and watermark, each keeping his maps outside its code licence; takes commissions ((address on his site)) | Only with his permission, and then marked "not under the GPL" |
| warcraft.wiki.gg `WorldMap-*.jpg` | Blizzard's own dungeon maps | "copyrighted to Blizzard Entertainment"; personal use / fair use | No |
| Forever Dungeon Routes | bundles Blizzard tiles "copied unchanged from the game files" | excluded from its MIT licence | No |

Licence fit with GPLv3 (FSF, Creative Commons): CC0 and CC BY 4.0 yes; CC BY-SA 4.0 one way into GPLv3; CC BY-NC
and BY-ND no. A picture can also be carved out of the code licence in its own folder, as the MIT addons do for the
Reyes maps; the repository is then not wholly GPLv3.

**Blizzard's rules:** the UI Add-On Development Policy (eight points) says nothing about art. The one statement
about assets is the 2009 one on audio: "it is illegal to distribute copyrighted materials ... without
authorization". The EULA forbids copying and transferring the game's components. Pointing at a file already in the
player's client copies nothing and is what Blizzard's own UI and several published addons do; bundling extracted
tiles is tolerated practice, not licensed. (This reading is ours; no Blizzard sentence blesses or forbids either
for art.)

## 5. Recommendation

1. **Original dungeons and raids: draw the client's own world-map tiles** (section 1). No art shipped, no licence
   question, the widget already draws that shape. Needs: an in-game probe first (do the tiles load, on which
   test), then a table of our own (instance id -> folder, floors, floor names) and a floor picker. Where the
   test says a tile is missing (another locale), fall back to the caption Candle shows today.
2. **Forever's new dungeons: the minimap tiles** (section 2), with TerrainWorldMap's MIT data as the reference
   for the layout, credited in `NOTICE.md`. Larger: a workshop step that turns `WMOMinimapTexture` into a layout
   table. Probe one dungeon in game before building it.
3. **What neither covers** (Blackrock Depths' interior detail, any new dungeon with no tiles): ask Santiago Reyes,
   who already says yes to Forever addons, or leave the caption.
4. Not recommended: copying the journal's files; Atlas's images (possible on paper, but they are derived from
   Blizzard's art and would be the only bundled game-derived pictures in the repo).

Still true whatever the source: the game gives no position, facing or area name inside an instance (probe,
2026-11-20, Ruins of Lordaeron), so these are maps without a "you are here".

## 5b. Probed in game the same evening

`/candle dungeon art`: both file tests exist and know 69 of 69 floors (26 of 26 dungeons and raids, the three
plain-named folders included). The world-map tiles drew by path in a frame of ours ("Maps look good"), and three
minimap tiles of The Deadmines drew by number. So both client sources work on the owner's enUS client; routes 1
and 2 of the recommendation are open. PLAN.md section 7 has the record.

## 6. Not confirmed

- That the world-map tiles are physically in the owner's install (manifest and three addons say so; no probe yet).
- What the `ZulFarrak` / `ZulGurub` / `RuinsofAhnQiraj` folders hold.
- The locale gap (ruRU, esMX, itIT).
- Whether `WMOMinimapTexture` for build 1.60.1.70938 covers the new dungeons (the workshop has not fetched it).
- Whether the Atlas team regards its images as GPL.
- The exact return of the two file tests on Forever.
