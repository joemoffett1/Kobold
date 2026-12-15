# M4 (Now, Search, counters, alerts): notes from the "now" session, 2026-11-15

**Nothing here has been seen in game.** Every test is off-game, against `tests/lua/client.lua`, on the synthetic
data of `tests/lua/fixtures_logic.lua` and once on the real shipped data.

## What was built

| File | Module | What |
|---|---|---|
| `KoboldsCandle/Now.lua` | `NS.Now` | Logic, no game call, loads under plain LuaJIT. `Now.here(env [, start, budget, acc])` -> `{ zoneKey, can, active, ready, soon, judged }, next`; `Now.atLevel(env [, start, budget, acc, opts])` -> `{ { zoneKey, name, n, minLevel, maxLevel, xp, estimate, xpUnknown, ids } }` sorted by count, `next`; `Now.search(text, env [, opts])` -> `{ quests, npcs, items, zones, hidden, found, pending }`; `Now.index(side [, start, budget])` (person / object / item -> quests, per side); `Now.opened(envBefore, envAfter [, start, budget, acc])` -> `n, next, acc`; `Now.levelEnv(env, level)`; `Now.walk`, `Now.reset`. Also the plain quest lines used when `NS.QuestTable` / `NS.QuestPane` are absent: `Now.plainColumns(opts)`, `Now.plainRows(ids, env, opts)`, `Now.plainDetail(id, env)` (strings and column tables only). |
| `KoboldsCandle/Counts.lua` | `NS.Counts` | PLAN 5b "Counts" exactly: `zone(key [, charKey])`, `continent(uiMapID [, charKey])`, `total([charKey])`, `onChange(fn)`; plus `groups([charKey])` (continents, then Dungeons / Raids / Classes / Professions / Seasonal / Other, for the summary), `lost(zoneKey or nil [, charKey])` (the quests locked out), `progress([charKey])`, `zonesOf`, `step()`, `reset()`, `stats`, `BUDGET = 200`. |
| `KoboldsCandle/Alerts.lua` | `NS.Alerts` | The one alert: on `PLAYER_LEVEL_UP`, "Level 27: 5 more quests open to you (/candle)", worked out over frames, only when above 0 and `settings.levelUpLine` is on. `Alerts.line(level, n)`, `Alerts.levelUp(level)`, `Alerts.last`. |
| `KoboldsCandle/PageNow.lua` | `NS.PageNow` | `NS.page{ key = "now", order = 1 }` (replaces the placeholder). Collection log card (overall line; continents and groups line; locked-out quests named in its tooltip), Here / At your level switch, quest lines through `NS.QuestTable` and the pane through `NS.QuestPane.use` when they exist, else the plain ones. |
| `KoboldsCandle/PageSearch.lua` | `NS.PageSearch` | `NS.page{ key = "search", order = 4 }`. Find box; one table grouped Quests, People (each followed by its quests), Items (each followed by its quests), Zones; `/candle search <text>`. |
| `KoboldsCandle/PageSettings.lua` | `NS.PageSettings` | Two cards through `NS.addSettingsCard`: "Quests" (Soon window 0 to 10 default 3 with `NS.Game.changed()`, My faction default on, Hide ignored default off, Level-up line default on) and "Reset" (`/candle reset` and `/candle reset all yes`, each behind `NS.confirm`). The shell's Look card is kept. |
| `tests/lua/now_mock.lua` | | 251 checks |
| `tests/lua/search_mock.lua` | | 179 checks |
| `tests/lua/counts_mock.lua` | | 275 checks |

## `.toc` lines and order (for the planning session; I did not edit the `.toc`)

Five new files and one test-only change; a new `.toc` file needs the game **restarted**, not `/reload`. In the
planned order of PLAN 5b:

```
Model.lua
Now.lua            <- after Model.lua (logic)
Game.lua
Goals.lua
Counts.lua         <- after Game.lua (and Goals.lua when it lands)
Collect.lua
Survey.lua
Alerts.lua         <- after Survey.lua, before Chat.lua
Chat.lua
CandleUI.lua
CandleShell.lua
...
PaneQuest.lua
PageZones.lua
PageNow.lua        <- after the shell and after QuestTable.lua / PaneQuest.lua (it asks for NS.QuestPane at load)
PageGoals.lua
PageSearch.lua     <- same; registers /candle search at load (Core.lua must be earlier)
PageSettings.lua   <- after the shell (NS.addSettingsCard)
CandleEntry.lua
```

`PageNow.lua` and `PageSearch.lua` decide at load whether the pane comes from `NS.QuestPane.use`, so they must load
after `PaneQuest.lua`. `Counts.lua` must load before `PageNow.lua` (the page registers `NS.Counts.onChange` at load;
without it the page still works but repaints only on its own events).

## Tests

```
luajit tests/lua/now_mock.lua KoboldsCandle      # now_mock: 251 checks, 0 failed
luajit tests/lua/search_mock.lua KoboldsCandle   # search_mock: 179 checks, 0 failed
luajit tests/lua/counts_mock.lua KoboldsCandle   # counts_mock: 275 checks, 0 failed
python tools/build.py --test --no-build          # 25 passed, 0 failed, 0 skipped (2026-11-15, end of this session)
```

(`luajit` = `%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe`.) Each prints one summary line and exits non-zero on a
failure. Each loads the `.toc`'s files plus M4's files that the `.toc` does not list yet, at their planned place,
for its real-data part.

What they pin: Here / At your level / opened against brute force over the fixtures, whole and in slices; the
Here rows (sections Ready to turn in, In your log, Can take, Soon), the At your level rows and their click (with and
without `NS.Zones`), another saved character viewed (no Here, its own figures), the page worked out over frames while
the window shows; search by quest name, quest id, person (starts / ends / objective), item (starts / objective /
needed), zone, dungeon and category, My faction on and off, caps, the index in slices; each zone's count equal to
`Model.zoneCount` (every field), continent and total equal to the sums, nil until whole, at most the budget a frame,
the cache until the env version moves, a zone asked for counted first, the fallbacks with no timer (an OnUpdate
frame) and with neither timer nor frame (counted at once), no `NS.Labels`; the level-up line word for word, on, off,
nothing when 0, nothing on a turn in, a jump of two levels, over frames, without a timer; the Settings cards' rows,
defaults, typed readers clearing nonsense, `NS.Game.changed()` after the Soon window, both resets asking first;
`NS.QuestTable` and `NS.QuestPane` present, failing and absent, `NS.Counts` absent; both pages fit at 920 / 1010 /
1050 in compact / normal / roomy with the pane open and folded (name column at least 140 px, columns inside the
list, controls fit without wrapping).

## How long a full count takes (LuaJIT, the stand-in's Horde troll, real data)

- `NS.Counts`: 121 zones, 5,578 quest lines judged in **28 frames**, at most **200** a frame, **0.16 to 0.18 s**
  in all under LuaJIT. Result for the level 12 troll: 24 / 2,562 done, 2 locked out, 369 repeatable and 3 seasonal
  apart. At 60 frames a second the counters fill in about half a second plus the time the game's Lua takes, which is
  slower than LuaJIT (not measured: needs the game).
- `Now.atLevel` whole: 0.14 s (30 zones for the troll); in slices of 200: 28 slices.
- The search index (every quest of one side): 28 slices of 200; the first search including it 0.15 s.
- Level 13 for the troll: 9 quests open; 0.02 s whole, 28 frames of at most 200.

## Decisions taken where the plan was silent (change any by saying so)

1. **"Locked out" = state `lost`** (a choice made: exclusive done, breadcrumb skipped, level passed). `never` (faction,
   race, class) is outside every figure, as `Model.zoneCount` has it. `NS.Counts.lost()` names them; the summary
   card's tooltip lists up to ten.
2. **`charKey` nil in `NS.Counts` = the character the window shows** (`NS.viewChar()`), which is the one playing when
   nothing else is chosen; every page builds its env that way (PLAN 5b "Characters").
3. A zone asked for (`Counts.zone`) is counted before the rest of the pass, so a line drawn on screen fills first.
4. **At your level** counts a zone's own quests (`home`), state `open`, not grey; repeatable quests and quests far
   above the character (orange "hard") are included, because they can be taken and give XP. When the game gives no
   grey answer, nothing is taken as grey and the footer says so. "Hide ignored" (the setting) also applies here.
5. **Here** lists the zone's own quests and those that start there (`startsHere`); "In your log" is the log quests of
   this zone only. Here is not shown for another character (where they stand is not known); the page shows At your
   level instead and the Here button is disabled with the reason.
6. Here and At your level are worked out in slices of 200 only while the window shows; `/candle print` and anything
   without the window work them out at once.
7. **Search** follows the My faction setting: quests only the other faction can take are left out and one line says
   how many. Caps: 200 quests, 25 people, 25 items (all counted in the section heads). People include objective kind
   `credit`; items include `startsQuest`, `needItems` and `sourceItem`.
8. **The level-up line** counts quests open at the new level that were not open at the level before, for the
   character playing (whichever character the window shows). "The level before" is the level seen at entering the
   world or at the last level-up, else new level - 1. Nothing is worked out while the switch is off.
9. Saved keys (all under `settings`, all through typed readers): `soon` (0 to 10, Game.lua reads it 0 to 60),
   `myFaction`, `hideIgnored`, `levelUpLine`, `nowView` ("here" | "level").
10. The Now page's summary card sits under the row of controls, the page's whole width, above the split (not inside
    the list's half), so it does not shrink when the details pane opens.
11. 43 quests are listed under two zones in the shipped data (below): the counters count them in both, exactly as
    `Model.zoneCount` does, so the overall total (sum over zones) counts them twice.

## Assumptions not confirmed in game

- That `C_Timer.After(0, fn)` runs `fn` on the next frame (so "200 a frame" holds); without it an `OnUpdate` frame of
  ours runs the slices.
- That `PLAYER_LEVEL_UP`'s first value is the new level, and that `PLAYER_ENTERING_WORLD` comes before any level-up.
- That a zone's line counting "counting" for half a second is acceptable (the game's Lua speed is not measured).
- Everything the kit estimates: text widths (`UI.CHAR_W`), button widths, the card's padding.
- The icons the pages use are the shell's placeholders' (`INV_Misc_PocketWatch_01`, `INV_Misc_Spyglass_03`).

## Requests (for other sessions; I worked around each from my files)

- **Planning**: the `.toc` lines above; `CHANGELOG.md` bullets below; PLAN M4 / section 7 entries below.
- **zones** (`PageZones.lua`, `QuestTable.lua`, `PaneQuest.lua`): (1) read `settings.myFaction` (default true) and
  `settings.hideIgnored` (default false) through `NS.rdBool` as the Zones page's starting values for its My faction
  and Hide ignored switches (the Settings card says so); (2) draw each zone line's `done / total` from
  `NS.Counts.zone(key)` ("counting" while nil) and the Collection log line from `NS.Counts.continent` /
  `NS.Counts.total`; (3) `NS.QuestTable.rows(ids, env, opts)` must take ids from any zone and set `row.quest`; my
  pages add section rows (`{ left, section = true }`) and rows with `action` around them; (4) `NS.QuestPane.use(def)`
  is called on a def that already has `detail = true`, `columns`, `rows`, `view`, `build`, `layout`, `paint`: please
  keep those.
- **data2**: (1) 43 quests are in two zones' `quests` lists, e.g. 78124, 78127, 78142, 78143 in both `m1453`
  (Stormwind City) and `m1458`; a quest should have one home. (2) 148 quests in `s0` ("No zone recorded") are
  open for a level 12 Horde troll, many of them Craftsman's Writs at level 60 with level needed 1 (94004, 94214,
  94215: no side, no race set): the same "required level 1" doubt as PLAN section 7's Rocknot's Ale note; they
  dominate At your level for any character.
- **goals** (`Chat.lua`): `/candle find`'s help could mention `/candle search` for the window.

## Dated findings for PLAN section 7

- 2026-11-15, M4 built (now session), off-game tests only (now_mock 251, search_mock 179, counts_mock 275 checks;
  `build.py --test`: 25 passed, 0 failed). **Not seen in game.** A full count of the real data for the stand-in's
  Horde troll: 5,578 quest lines in 28 frames of at most 200, 0.16 s under LuaJIT.
- 2026-11-15: in the shipped data 43 quests sit in two zones (Stormwind City m1453 and m1458), and At your level for
  a level 12 Horde troll is led by "No zone recorded" (148 quests, mostly level 60 Craftsman's Writs with level
  needed 1) and by Stormwind City (41 quests with no race or side, e.g. 78124 Nar'thalas Almanac, level 20, needed
  1). Both are data questions for the data session, not M4 logic.

## Sizes and positions only a look in game can settle

1. Now page: the bar is 106 px (row of controls 26, gap 4, card 76); the card at (0, -30), 74 high, content 38 px with
   the overall line at the top and the continents line 16 px below it. Do the two lines fit inside the card's art?
2. The continents line is cut at the page's width (whole text in the card's tooltip): how much of it shows at 920?
3. Here / At your level buttons (`UI.toggle`, as wide as their text): the pressed look of the one showing.
4. At your level columns (compact widths, the kit scales them): Zone flex from 150, Can take 60, Levels 52, XP 70,
   Done 70; with the pane open at 1010 Done, Levels and XP give way in that order.
5. Plain quest columns (only while `NS.QuestTable` is absent): Quest flex from 150, Zone 100, Level 34, Needs 38,
   XP 50, Rewards 120, Labels 90, Starts at 110, State 100; Rewards, Labels, Starts at, XP, Needs, Zone give way in
   that order.
6. Section head lines (the zone with its count in gold, "Ready to turn in (n)"), the dim "Looking at ..." line while
   a list is worked out.
7. Search: "Find" label and the box 240 wide at the left of the bar; a person's or item's line runs across the whole
   width with its roles dimmed after the name.
8. Settings, Quests card: label "Soon window (levels ahead)" at (0, -6), the stepper at x = 170 or the label's width
   + 10, the three checks at -30, -56, -82; content 106 px. Reset card: the sentence at (0, -4) (cut, no wrap),
   the two buttons at -24, 8 px apart; content 50 px.
9. The level-up line's colour: Core's "Candle" prefix, then plain text.

## For CHANGELOG.md (under [Unreleased], Added)

- Now page: what you can take, have in your log, can turn in and will soon reach in the zone you stand in, every
  zone with quests at your level (by how many, with their level range and XP), and a collection log of done / total
  overall, per continent and per group, with repeatable and seasonal quests apart and locked-out quests named.
- Search page and `/candle search <text>`: quests by name, people and items with the quests they start, end or are
  needed for, and zones; counters that fill in over a few frames (200 quests a frame) so the game never stalls.
- One chat line when you gain a level ("Level 27: 5 more quests open to you"), with a switch in Settings, and new
  Settings cards for the Soon window, My faction, Hide ignored and resetting saved data.

## 2026-11-15, after the wave-2 merge (planning session's request)

- "At your level" now lists real places first (zone kind `zone`, `dungeon`, `raid`, under "Zones, dungeons and
  raids (n)"), then "Not tied to a zone (n)" for categories (kind `category`: `s0` "No zone recorded", class,
  profession, seasonal, PvP), each part sorted by count as before, every line still clickable. `Now.atLevel` still
  returns one list with its old fields, plus `kind` (the zone's) and `category` (true for a category) on each entry.
  Real data, level 13 stand-in Horde troll: the list now opens with Undercity; 22 places, then 9 categories
  ("No zone recorded" among them). Checks: now_mock 276 (was 251), search_mock 179, counts_mock 275;
  `build.py --test --no-build` 30 passed, 0 failed, 0 skipped. The Stormwind City quests are still on the troll's
  list until data2's fix lands (a data change, not M4).
