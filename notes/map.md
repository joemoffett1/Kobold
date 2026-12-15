# Map reveal table and pin art (U11, M5 data part)

Session of 2026-11-15. Owns `tools/make_reveal.py`, `tools/make_art.py`, `sources/dbc/**`,
`KoboldsCandle/DataMaps.lua`, `KoboldsCandle/Art/**`, `tests/py/test_reveal.py`, `tests/py/samples_reveal/**`,
this file. No drawing code was written (`CandleMap.lua` is M5's).

## U11: answered

**Source: the Forever client's own tables, from wago.tools.** wago.tools lists WoW Forever as product **`wowf`**
(14 builds, 1.60.1.70753 on 2026-11-02 to **1.60.1.70938** on 2026-11-13, the same build as the `forever` branch
of wow-ui-source). In a visible Edge window (Playwright) every page and the CSV answered HTTP 200; the 403 the
plan met was a plain automated fetch. A table's CSV is
`https://wago.tools/db2/<Table>/csv?build=<build>` (`text/csv`, `Content-Disposition: attachment;
filename="<Table>.<build>.csv"`, no length header); the list of builds per product is
`https://wago.tools/api/builds` (JSON, `{ product: [ {version, created_at, build_config, ...}, ... ] }`, newest
first). Both were read from inside the browser context (`context.request`), after loading the table's page.

Downloaded with the owner's yes (2026-11-15) into `sources/dbc/`, with `VERSION.json` (product, build, date,
rows, bytes, sha256 per table):

| Table | Rows | Bytes | Columns (wago's names, CSV header) |
|---|---|---|---|
| WorldMapOverlay | 1,081 | 60,066 | ID, UiMapArtID, TextureWidth, TextureHeight, OffsetX, OffsetY, HitRectTop, HitRectBottom, HitRectLeft, HitRectRight, PlayerConditionID, Flags, AreaID_0, AreaID_1, AreaID_2, AreaID_3 |
| WorldMapOverlayTile | 1,739 | 42,204 | ID, RowIndex, ColIndex, LayerIndex, FileDataID, WorldMapOverlayID |
| UiMapArt | 144 | 2,104 | ID, HighlightFileDataID, HighlightAtlasID, UiMapArtStyleID |
| UiMapXMapArt | 60 | 1,049 | ID, PhaseID, UiMapArtID, UiMapID |
| UiMap | 60 | 3,097 | Name_lang, ID, ParentUiMapID, Flags, System, Type, BountySetID, BountyDisplayLocation, VisibilityPlayerConditionID, HelpTextPosition, BkgAtlasID, AlternateUiMapGroup, ContentTuningID, AdventureMapTextureKitID, MapArtZoneTextPosition |

Also on the site, not downloaded: `UiMapArtTile` (1,672 rows: ID, RowIndex, ColIndex, LayerIndex, FileDataID,
UiMapArtID), the base map tiles, which the addon reads at run time with `C_Map.GetMapArtLayerTextures`.

Fog addons (task step 2) were not looked into: the client's tables were found, so no addon is needed.

## What was built

- `tools/make_reveal.py`: `--fetch [--build B]` downloads the five tables (visible Edge window; default build =
  newest `wowf`); with no flag it joins `UiMapXMapArt` (UiMapID -> UiMapArtID, phase 0) -> `WorldMapOverlay`
  (pieces of that art, by overlay ID) -> `WorldMapOverlayTile` (layer 0, sorted RowIndex then ColIndex) and writes
  `KoboldsCandle/DataMaps.lua`. `collected/explored.json` fills every map the tables lack (duplicates removed);
  for a map the tables have, recorded pieces the tables lack are only reported. `--explored-only` builds from the
  recordings alone. Prints size, budget share, the five new maps and the anomalies. Exit 2 above the 8 MB budget.
- `KoboldsCandle/DataMaps.lua` (generated, never edit):
  `KoboldsCandleNS.DataMaps = { [uiMapID] = { "w;h;offsetX;offsetY;fileID,fileID,...", ... } }` with a
  `-- <map name>` comment per line, and `KoboldsCandleNS.DataMapsMeta = { source, build, built, maps, pieces,
  recorded = { [uiMapID] = true } }` (`recorded` = maps that came from recordings only, for M5's "quiet note").
  Sets nothing else; creates `KoboldsCandleNS` itself, so its place in the `.toc` does not matter.
- `tools/make_art.py`: `KoboldsCandle/Art/pin.tga` and `pin_ring.tga`, 64 x 64, 32-bit uncompressed TGA (type 2,
  8 alpha bits, bottom-left origin, BGRA), white on transparent, colour white everywhere (no dark fringe when
  filtered), edges anti-aliased by 4 x 4 supersampling. 16,402 bytes each. `--preview <dir>` writes 4x PNGs.
  - `pin`: a candle flame, round body centred at (32, 40) from the top left, radius 16, tip bent right to about
    (39, 4). **The spot it marks is the body's centre**, 8 px (at 64 px size, i.e. 1/8 of the height) below the
    texture's centre: anchor the texture's CENTER that far above the spot. The letter goes on the body.
  - `pin_ring`: a ring centred in the texture, outer radius 30, 5 px wide.
  - Reference without extension: `tex:SetTexture("Interface\\AddOns\\KoboldsCandle\\Art\\pin")` (and
    `...\\Art\\pin_ring`), tint with `tex:SetVertexColor(r, g, b)`. A missing or unreadable texture shows as a
    green square and cannot be detected from Lua; the owner's first screenshot decides (plan's fallback: a tinted
    plain square with the letter).

## Numbers (build 1.60.1.70938)

- `DataMaps.lua`: **19,555 bytes (19.1 KB), 0.23% of the 8 MB data budget**; **45 maps, 572 pieces, 972 tiles**.
- Forever-new maps: **2482 Mount Hyjal 9 pieces, 2521 Zephras Isle 15, 2548 Riverglades 13, 2652 Shen'dralas 7.
  2524 Darkspear Islands is NOT in it**: its UiMap row is type 6 and its art (2034) has no overlays at all in the
  client's table, so either the island is drawn fully revealed by the game or there is nothing to reveal; only a
  recording (`GetExploredMapTextures(2524)`) or the owner's eyes will tell.
- Maps with no pieces (no overlays in the client): 947 Azeroth, 1414 / 1415 / 1463 / 1464 (continents), the six
  capitals 1453 to 1458, 1460 Warsong Gulch, 1461 Arathi Basin, 2524, 2665 (a second "Zephras Isle", parent 0).
  Every other zone has pieces (1459 Alterac Valley has 3).

## Findings for PLAN.md section 7 (2026-11-15)

- U11 answered: wago.tools publishes the Forever client's database tables (product `wowf`, build 1.60.1.70938) and
  serves them to a visible Edge window; `make_reveal.py --fetch` downloads them. Column names as in the table above.
- Forever's map overlays use **new texture file ids** (Durotar's first piece is 8073637; most zones' files are in
  the 7.9 to 8.1 million range): a reveal table from original Classic or Classic Era would have pointed at the
  wrong files for most zones. The client also still holds 39 older UiMapArt ids (1194 to 1273, 501 overlays) that
  no UiMap uses; they are ignored.
- All of UiMapXMapArt is phase 0; all tiles are on layer 0; no overlay has a PlayerConditionID. 563 of the 580
  overlays in use have `Flags` 4 (meaning not known; not used).
- 7 overlays are 0 x 0 with a hit rectangle only (5545 to 5549 Zephras Isle, 5550 Riverglades, 5551 Mulgore): no
  art, left out. **One real gap: overlay 5252, Stranglethorn Vale, 256 x 256 at (483, 8), area 19 (Zul'Gurub),
  has no tile rows**, so that corner may stay fogged unless a recording supplies it. Not checked: wago's "Use
  Hotfixes" switch (the CSV was taken without it; a hotfix may add those tiles).
- Every piece's tile count equals ceil(w / 256) x ceil(h / 256) (pinned by the test).

## Not confirmed (each needs a recording or the owner's eyes)

- That `GetExploredMapTextures` lists `fileDataIDs` row by row, left to right, in the same order as RowIndex /
  ColIndex here. Blizzard's own map lays an explored texture out that way (`MapExplorationPinMixin` in
  wow-ui-source: tiles of 256, `numTexturesWide = ceil(w / 256)`, index `(row * numTexturesWide) + col + 1`, the
  last column / row cropped with texture coordinates). **Recalled from memory, not re-read this session**: the M5
  builder must read that mixin in wow-ui-source's `forever` branch before writing the drawing code.
- That the table's pieces equal what the game returns: `test_game_pieces_in_table` checks it once
  `collected/explored.json` exists (skipped by name until then).
- That the CSV without hotfixes is what the client uses.
- That the pin art loads and looks right in game (TGA with bottom-left origin is the common form; not seen).

## How to run

```
python tools/make_reveal.py                 # rebuild DataMaps.lua from sources/dbc (+ collected/explored.json)
python tools/make_reveal.py --fetch         # newest wowf build first (asks nothing: get the owner's yes before running)
python tools/make_art.py                    # rewrite the two TGAs
python tests/py/test_reveal.py              # 21 tests; 1 skipped by name until collected/explored.json exists
```

The tests use only the standard library; one of them also loads the output under LuaJIT when it is installed.
They do not need `sources/`: without `sources/dbc` the test that compares the shipped file with a fresh join
(`Shipped.test_matches_the_tables`) is skipped by name; the sample tests always run.

## `.toc` lines my files need

```
DataMaps.lua
```
Anywhere in the list (it creates `KoboldsCandleNS` itself). The `.tga` files are not listed in a `.toc`.

## For other sessions / the planning session

- `tools/build.py`: run `python tools/make_reveal.py` (no `--fetch`) in the data step when `sources/dbc` or
  `collected/explored.json` exists; when neither does, keep the committed `DataMaps.lua`. Run `make_art.py` only if
  the TGAs are missing (they are committed). Count `DataMaps.lua` in the 8 MB budget (its name starts with `Data`).
  `test_reveal.py` is found by the `tests/py/test_*.py` discovery.
- `.gitignore` ignores all of `sources/`, so `sources/dbc/` (108 KB, with `VERSION.json`) is not committed and a
  fresh checkout cannot rebuild `DataMaps.lua` without `--fetch`. Owner's choice: un-ignore `sources/dbc/` (small,
  Blizzard's client data as published by wago.tools) or keep fetching. The build of the shipped table is recorded
  in `NS.DataMapsMeta.build` either way.
- `NOTICE.md`: may name wago.tools as where the client's map tables (build 1.60.1.70938) were taken from.
- `KoboldsCandle.toc`: add `DataMaps.lua`.
- `NS.DataMapsMeta` is a second field on `KoboldsCandleNS` beside `NS.DataMaps`; the module contract (3.2) lists
  module names only, so it is recorded here.
- M3's collector: `collect.explored[uiMapID]` in the shape of 3.6 is exactly what `make_reveal.py` reads back
  through `collected/explored.json`; pieces with an empty file id list are ignored by the comparison.
