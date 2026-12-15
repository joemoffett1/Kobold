# M1b: rewards and missing facts from Wowhead (session notes, 2026-11-15)

Written by the M1b session. Files owned: `tools/fetch_wowhead_quests.py`, `tools/wowhead_facts.py`, `wowhead/**`,
`tests/py/test_wowhead.py`, `tests/py/samples_wowhead/**`, this file. Nothing else was touched.
Nothing here was seen in game; every number is Wowhead's Forever pages as of 2026-11-15.

## How to run

```
python tools/fetch_wowhead_quests.py --probe      # 4 pages; writes wowhead/probe.json (field names + examples)
python tools/fetch_wowhead_quests.py              # 1 + 146 category lists + 12 level bands, then wowhead/quests.json
python tools/fetch_wowhead_quests.py --pages      # + single pages for snapshot quests with no starter / ender (max 300 a run)
python tools/fetch_wowhead_quests.py --pages --new   # + quests on Wowhead that the snapshot lacks (owner's yes first)
python tools/fetch_wowhead_quests.py --pages --ids 2,7   # single pages for these ids
python tools/fetch_wowhead_quests.py --build      # no browser: rebuild wowhead/quests.json from the cache
python tools/wowhead_facts.py                     # counts + cross-checks (seed CSV, tools/out/shipped.json)
python tests/py/test_wowhead.py                   # offline, 18 tests, one summary line, exit 1 on a failure
```

A visible Edge window opens (Playwright, `channel='msedge'`), about 8 s between pages (varied 0.8x to 1.5x).
Every page is cached (`wowhead/lists/<category2>.<category>.json`, `wowhead/lists/f_<filter>.json`,
`wowhead/quest/<id>.json`); a stopped run resumes and nothing is fetched twice (delete a cache file to refetch).
Single pages: at most 300 a run (`--max` cannot raise it). Facts only: list rows keep the keys in `ROW_KEYS`;
a quest page keeps its `g_quests` entry, the Quick Facts markup (levels, side, start / end links, difficulty,
patch) and the quest ids of its Series / Requires / Unlocks boxes. No description, progress, completion,
comment or user text is saved. `wowhead/` is about 17 MB (the 159 cached lists, 15 MB); only `quests.json` (1.4 MB)
is read by the build, the cache is what makes a re-run free.

**The site's "confirm you are human" page** appeared after 59 list pages at 4 s apart. The script never answers
it: it stops loading, waits up to 10 minutes for a person to pass it in the window, then goes on; if nobody
does, it stops with exit code 2 and keeps the cache. The rerun at 8 s met it again after about 100 more list pages and 28 single pages (quest 91611); nobody
passed it, so the single-page run stopped there.

## U12 answered (2026-11-15): what Wowhead's Forever list rows carry

List page `https://www.wowhead.com/forever/quests` (and every category list): `g_listviews.quests.data`, one row
per quest. **Exact field names seen** (every row carries every key, zeros included):

| Fact | Field | Notes |
|---|---|---|
| level | `level` | quest level; 0 on 31 quests |
| required level | `reqlevel` | |
| side | `side` | 1 Alliance, 2 Horde, 3 page shows "Side: Both" (quest 7181), 0 page shows "Side: None" (quest 93404) |
| XP | `xp` | full XP; 0 on 1,099 quests (not told apart from "no number") |
| money | `money` | copper (quest 7: 25) |
| reward items | `itemrewards` | `[[itemId, count], ...]` |
| choice items | `itemchoices` | `[[itemId, count], ...]` |
| reputation | `reprewards` | `[[factionId, value], ...]` |
| currency | `currencyrewards`, `currencychoicerewards` | `[[currencyId, count]]` (11 quests in the first 1,000) |
| type / tag | `type` | `WH.Wow.Quest.getTypeName`: 1 Elite, 21 Life, 41 PvP, 62 Raid, 81 Dungeon, 82 World Event, 83 Legendary; 0 none |
| category | `category2`, `category` | the URL `quests=<category2>.<category>`; negative = sort |
| class | `reqclass` | class mask, 0 none |
| other | `id`, `name`, `titlereward`, `firstseenpatch`, `icon`, `popularity`, `envChange` | `envChange.status`: new / updated / unchanged / unconfirmed (Forever against original game) |
| start, end | **not in list rows** | quest page only: Quick Facts markup `Start: [url=/forever/npc=197/...]`, `End: ...` (npc / object / item) |
| series | **not in list rows** | quest page only: `table.series` box (the quest's own row is not a link) |

Quest page `https://www.wowhead.com/forever/quest=<id>`: `$.extend(g_quests[<id>], {...})` with the same keys as
a row (zero values left out), plus `WH.markup.printHtml("[ul][li]Level: ..", "infobox-contents-0")` = Quick Facts
(Level, Requires level, Type, Side, Start, End, Sharable, Difficulty `[color=r1..r4]` levels, Added in patch),
and boxes Series / Requires / Unlocks with quest links. The tooltip API (`nether.wowhead.com/forever/tooltip/quest`)
was not needed.

**Lists are cut at 1,000 rows** (`_truncated: 1`, note "6,225 quests found (1,000 displayed)"). The site
**ignores every negative sort category** (all 9 class, 10 profession, 7 holiday categories, Epic, Legendary,
Uncategorized, an old Scarlet Monastery one: 29 in all) and shows the whole list instead, so quests filed only
under "Uncategorized" (398) were unreachable by category. They are reached by **level bands** on the overall
list (`/forever/quests/min-level:10/max-level:12`; level 60 split by `min-req-level` / `max-req-level`; 12
bands, each under 1,000). Filter forms seen working: `min-level`, `max-level`, `min-req-level`,
`max-req-level`, `side:1` (`?filter=minle=..;maxle=..` redirects to the path form). 159 list pages in all.

## Numbers (2026-11-15)

- **Quests seen on Wowhead: 6,225**, exactly the site's own total.
- With reward items or choices **2,409**; money **1,409**; XP **5,126** (1,099 without); reputation **3,628**;
  a type tag **1,434** (dungeon 545, elite 419, raid 304, pvp 164, life 1, world event 1).
- Without a level 31 (all level 0), without a required level 40.
- Sides: A 2,076, H 1,793, both (3) 1,759, none (0) 597. Wowhead status: unchanged 3,954, new 1,530,
  updated 623, unconfirmed 94.
- **Seed CSV** (`seed/data/forever_horde_all.csv`, 3,546 Horde rows): 7 not on Wowhead; disagree on level 19,
  required level 126, XP 58 (56 where the CSV's XP is `classic`, 2 `forever-traces`), name 9; Wowhead has XP
  for 175 rows the CSV lacks.
- **Shipped data** (`tools/out/shipped.json` as of 08:18, already built with an early `quests.json`): 5,535
  quests; **700 on Wowhead only** (reported, not added: PLAN M1b step 5), 10 in the snapshot only.
  After the overlay: XP on 4,778 (trace 3,546, wowhead 1,202, classic 30), **757 without XP**; reward known
  5,248, money 1,190, items or choices 1,986; tag 1,255. No starter in either view 126, no ender 178.
- Overlay disagreements kept for the report (trace / fix / base beat Wowhead): reputation 588 (536 trace,
  48 base, 4 fix; e.g. 8368 trace 100 against Wowhead 150), required level 60 (base), XP 10 (trace), level 4
  (fix). Compared only: side 272, name 50.
- Single pages: 207 snapshot quests have no starter or no ender in either view. **28 fetched** (10 gave a
  starter, 23 an ender, 10 a series) before Wowhead's person check came up again and nobody passed it within
  10 minutes; **179 remain** (`--pages` resumes, no owner's yes needed: under 300). With `--new` (the 700
  Wowhead-only quests) 879 remain: **needs the owner's yes** (over 300; about 15 s a page, so about 3.7 hours,
  three or more days at 300 a run). Several pages show no Start line on Wowhead either (e.g. 7181).

## Contract for make_data.py (`tools/wowhead_facts.py`)

```python
import wowhead_facts as W
facts = W.load()                       # {int quest id: facts} from wowhead/quests.json; {} if absent
notes = W.overlay(q, q['src'], facts.get(q['id']))   # changes q and q['src'] in place
```
- Keys read on the quest: `id`, `name`, `side`, `level`, `minLevel`, `xp`, `xpSrc`, `repReward`, `reward`,
  `starts`, `ends`, `tag`, `series`; origins from `src[<same name>]` (`xp` falls back to `xpSrc`).
- Keys written: `level`, `minLevel`, `xp` (+ `xpSrc = "wowhead"`), `repReward` `[[factionId, value]]`, `reward`
  `{money, items [[id, n]], choices [[id, n]]}`, `starts` / `ends` `{npc, object, item}`, and two keys PLAN 3.4
  does not list: **`tag`** (`"elite" | "dungeon" | "raid" | "pvp" | "world event" | "legendary" | "life"`) and
  **`series`** (ids in order). `src[field] = "wowhead"` for each write.
- Returns `[{id, field, action, have, src, wowhead}]`, action `kept` (Wowhead disagrees, value stays),
  `replaced` (a classic value replaced), `differs` (`name`, `side`: compared only, never written).
- `W.shipped_views(path)` reads `shipped.json` (`{quests: {A: {...}, H: {...}}}`); `W.report()` prints the counts.

## Assumptions not confirmed (all need the owner or the game)

1. **`base` is kept like `trace`**: PLAN 3.4 names `classic` (replace) and `trace` / `fix` / `game` (keep), not
   `base`. `base` is Forever client data, so it is kept and reported. A value with no recorded origin is kept too.
2. A classic value Wowhead **agrees** with gets origin `wowhead` (loses its `~`).
3. **0 is not a fact** for level, required level and XP (Wowhead stores 0 where it has no number). So a quest
   that really gives 0 XP keeps "not known".
4. Starters / enders: Wowhead's Quick Facts may name fewer givers than QuestieDB; Wowhead's ids all found in the
   snapshot's list count as agreement.
5. Side codes 3 ("Both") and 0 ("None") both read as "no faction limit"; what Wowhead means by "None" is not known.
6. `name` and `side` are compared, never written (`side` is derived from the race set in PLAN 3.4).
7. A missing `reward` means not known; Wowhead's row with all zeros writes `{money = 0, items = {}, choices =
   {}}`, i.e. "gives nothing" (Wowhead has a row for that quest).
8. The type names come from the site's own `WH.Wow.Quest.getTypeName` (codes 1, 21, 41, 62, 81, 82, 83).
   Type 1 "Elite": the logic session reads an optional `q.elite`; `tag == "elite"` can feed it.

## For PLAN.md section 7 (dated findings)

- 2026-11-15 (M1b, off-game): U12 answered: Wowhead's Forever quest list rows carry level, required level, side,
  XP, money, reward items, choice items, reputation, type and category (field names in `notes/wowhead.md`);
  start, end and series are only on each quest's page. Lists are cut at 1,000 rows and the site ignores negative
  sort categories, so 146 category lists + 12 level bands (159 page loads) reach all 6,225 quests. The site showed
  a "confirm you are human" page after 59 pages at 4 s apart and again after about 130 at 8 s apart; the fetcher
  waits for a person and never answers it.
- 2026-11-15 (M1b): Wowhead has 6,225 Forever quests, the snapshot 5,535; 700 are on Wowhead only (report only).

## For other sessions

- **Data session**: already calls `overlay` (shipped.json shows `wowhead` origins). Rebuild now that
  `quests.json` is complete (6,225 quests; the build used an earlier, partial file: re-running the overlay on the
  shipped views still replaces 4 classic values). Add `tag` and `series` to PLAN 3.4's shape (planning session),
  and list the 700 Wowhead-only quests in the build report.
- **NOTICE.md** (planning session): name Wowhead (`wowhead.com/forever`) as the source of reward items, money,
  XP gaps, reputation and type tags (PLAN M1b step 6).
- **Logic session**: `tag` can drive the Elite / Dungeon / Raid labels (PLAN 4.4 had them "absent until read").
