# The Items tab under the map, design A (2026-12-14)

`KoboldsCandle/HubTabItemsData.lua` (logic, no game call) and `KoboldsCandle/HubTabItems.lua` (drawing) make the
shelf's Items tab its own body (`notes/hub-shelf.md` "Bodies"). The owner picked design A
(`docs/work/kobolds-compendium/prototype/tools/shots/shelf_items_A_city.png`, `_wild.png`). **Not seen in game.**

The owner, 2026-12-14: "It should represent the actual item thats available. You should easily be able to see the
item its icon and the tooltip. A shift click with chat open linking the item would be great if possible. ... It
wouldn't too useful if the items shown are clutter. Might be useful to have item categories".

## What a player sees

- **Chips** with counts: All, then Quest items, Recipes, Trade goods, Food and drink, Potions and scrolls, Bags and
  ammo, Gear, Books, Other; a kind with nothing here is not shown (Books shows only once class books are listed). Short
  words when the full ones do not fit the line (Quest, Food, Potions, Bags); on two lines when even those do not.
- **Rows**, 22 tall, one REAL item each (never a vendor): the icon; the name in its quality's colour, and for a name
  another row of the zone has, a tag at the name column's end ("(level 45)", "(Priest)", "(Eleanor Rusk)"); its kind (shelf
  800 wide or more); a SOLD / DROP / SKIN / PICK box and who sells or drops it here, "+N" for the other sources; the
  price (gold), or the chance (gold from 25%, "not known" when nobody counted it, the `~` kept); what a vendor pays
  ("pays 2g") or a stack's price ("for 5") on a wide shelf.
- **Foot**: the hint ("Mouse over: the game's own tooltip · Click: its page · Shift-click with chat open: link in
  chat"), then "left out:" and the five groups off until pressed, each with its count (World drops the fifth). The
  counts are never cut: the hint gives way first (full, short, the groups' short words, then no hint).
- **World drops pressed**: each world drop listed with a DROP box saying "world drop, level 48" (the Compendium
  part's level; "and up" when the data says it drops from that level up), the chance from this zone's likeliest
  creature, "+N" the others here; its tooltip ends "A world drop, level 48".
- Still reading: the waiting line, no chips. Nothing here: one sentence. A zone not known to be in Forever: its line.
- Hover: the game's own item tooltip (`QuestSheet.itemTip`: `SetItemByID`), with every source here under it (8 then
  "and N more here"), the vendor's price, what a vendor pays, what `~` means. Click: the item's page (through
  `HubShelf.pickFromBody`: `Hub.go("item", id)`; the side column shows only a monster's page today). Shift-click with
  the chat box open: the item's link into it (`NS.Game.chatLink`, below). The wheel scrolls whole rows; a thin place
  marker at the right.
- Differs from the picture: no "For your quests" chip nor "your quest 4/15" tag (joining the quest log to the rows is
  new work, not in this brief); the hint does not say "at the side" (not true for an item).

## The rules (`HubTabItemsData.lua`)

Category (`T.catOf`, from the row's class, subclass and quest flag): quest = bonding 4, or starts a quest, or class 12
that no vendor here sells (review SI1: the Argent Dawn's six Mantle of the Dawn and Hallowed Brazier, class 12 bonding 1,
sold by Argent Quartermaster Lightspark, were "Quest"; they are "Other" now, kind word "Item"; 7 rows of the four
zones changed, all in Western Plaguelands);
recipe = class 9 but subclass 0; book = class 9 subclass 0; trade = class 7, 5, or 15/1; food = 0/5; potion = 0/1,2,3,4,7;
bag = class 1, 11, 6; gear = 2, 4; other = the rest.

Left out (`T.outOf`, the first that fits; every row is in one group only):
1. **world** a world drop no vendor here sells: its own box, "World drops N" (review MF2; it was dropped without a
   trace before). One a vendor here sells is listed as sold. (The job's own note, `+N world drops`, also counts those.)
2. **junk** quality 0;
3. **books** a class book a vendor here sells and nothing here drops;
4. **vgear** white or grey weapons and armour a vendor here sells and nothing here drops, tools kept (Weapon 14
   Miscellaneous, 20 Fishing Pole);
5. **rare** no vendor here sells it and its best drop here is under 5% or of no known rate.

Order inside the list (`T.less`): the chips' order, then the best quality first, then what drops here before what is
only sold, the likelier first, then the name, then the id. The source named (`T.sourceOf`): the likeliest drop when it
is 5% or more (or nothing sells it), else the first vendor by name.

Same-named rows (review SI2; `T.add` groups them by name as they come, `T.tagGroup` tags a group the first time one
of its rows is shown): the tag is made of what differs inside the group, in this order, one more until every tag is
its own: the level it needs, the classes it is for (the Items part's record), its slot, its item level, who it comes
from; the item's id when nothing differs. Tagged rows: Undercity 2, Orgrimmar 30, The Barrens 92, Western Plaguelands 0.

Counts on the shipped data (`hubtabitems_test`, 2026-12-14, after the fix round):

| Zone | Rows | Shown | Kinds | Left out | World |
|---|---|---|---|---|---|
| Undercity | 531 | 184 | quest 2, recipe 32, trade 74, food 23, potion 10, bag 21, gear 9, other 13 | vendor gear 264, books 59, rare 2, world 21, junk 1 | 21 |
| Orgrimmar | 838 | 447 | quest 2, recipe 37, trade 72, food 43, bag 19, gear 232, other 42 | vendor gear 244, books 59, rare 1, world 85, junk 2 | 85 |
| The Barrens | 1356 | 736 | quest 70, recipe 333, trade 93, food 40, potion 12, bag 10, gear 147, other 31 | vendor gear 71, rare 81, world 431, junk 37 | 431 |
| Western Plaguelands | 381 | 91 | quest 21, recipe 21, trade 21, food 14, gear 3, other 11 | rare 57, world 223, junk 10 | 223 |

Worth the owner's eye (the review's numbers, owner's calls, not done here):
- Orgrimmar's 232 Gear: 159 from Lady Palanseer plus Sergeant Ba'sha's and others' PvP rank gear (sold, so shown).
  A "PvP rank gear" box would bring All from 447 to about 215 (review SI5).
- The Barrens' 333 Recipes come from several of Forever's own vendors (marked `'f`): Pawani 81, Jim'bek 67, Gor'mak 64,
  Beneris 40, Apothecary Durelle 28 and others. (This note said "nearly all Beneris" until the review: wrong.)
- Seasonal vendors (about 94 shown rows: fireworks, Winter Veil paper, Love Token, Hallow's End treats) are listed
  all year. The data carries no event flag on a vendor (Kobold DB has `C.sites` for the Darkmoon Faire's people only),
  and a list kept here would be a game fact not recorded, so no "Seasonal" box was added: it needs the flag in
  Kobold DB first (review SI3).
- Class 0 subclass 8 ("other consumable": Combat Healing Potion, Freshly-Squeezed Lemonade, the Darkspear rations)
  stays "Other": the item record says nothing of its use, and a guess by name is not made (review SI1, second part).
- Undercity's "rare" group holds two developer test items, "Scroll: CWAL" and "Scroll: LOWER PING WHOMEVER"
  (211785, 211787): for Kobold DB's hidden list.

## The choice

`T.setChip(key)`, `T.toggle(group [, on])`, `T.reset()`: kept in the file's locals for the session (no saved place
for hub choices exists; the cards' chip is kept the same way). A chosen kind the zone lacks falls back to All.

## The contract

- `NS.HubShelfBodies.item = { build, layout, paint, hide, count, busy }` (registered at load; nothing made before build).
- `count(ctx)`: `T.count(HubZoneJob.peek(map))`, All's number with the groups pressed on; nil while the job runs.
- `busy(ctx)`: the zone's kept job is not ready. The job is stepped by the shelf's own data (`HubShelfData`), as before.
- Logic: `T.begin / add / step` (inside the job's steps), `T.model(job, opts)`, `T.show(row)`, `T.tip(row)`,
  `T.zoneOf(zone)`, `T.viewKey()`, `T.visits`. Drawing: `HubTabItems.view(frame)` (what was drawn),
  `HubTabItems.record(frame)`, `HubTabItems.scroll(frame, rows)`, `HubTabItems.chipWidth`, `HubTabItems.chat`.

## Probes (each an in-game check)

- Icon: `Skin.item(id)` (the item page's call: `C_Item.GetItemInfo` / `GetItemInfo`, then `C_Item.GetItemIconByID`;
  an item not loaded is asked once). Until the game has it: a square in its quality's colour; `Skin.onItem` repaints
  the row when it arrives, only while the tab shows and the row is in view.
- Shift-click (review MF1, 2026-12-14; fixed by M1-086, 2026-12-15): ONE helper for both tabs, `NS.Game.chatLink(itemId)`
  in `Game.lua`, beside track / share / abandon. It needs the chat-link modifier (`IsModifiedClick("CHATLINK")`, the
  game's own rule, else `IsShiftKeyDown`) and an active box (`ChatFrameUtil.GetActiveWindow`, else the old
  `ChatEdit_GetActiveWindow`), takes the game's own link (`C_Item.GetItemInfo`'s second value) and calls
  `ChatFrameUtil.InsertLink(link)` (else the old `ChatEdit_InsertLink`) in one local holder (`insertLink`). Success is
  that call's own `true`, or (it answered nil or raised) the active box's text grew and now holds this item's link: a
  read-only check through the box's `GetNumLetters` / `GetText` (lengths and the item id only; the text is never kept,
  stored or printed), so a link that went in never also opens the page. A box whose text cannot be read gives no
  evidence: the page. False, an error before inserting or anything missing: the click opens the item's page. Both
  tabs ask the helper on every left click (it reads the modifier; the Professions tab's own Shift check is gone,
  review M4). Called only
  from `HubTabItems.pressRow` and the Professions tab's `P.chatLink` (from `P.pressRow`): `noauto_test` rule 10 (both
  inserts STRICT; the game's calls that OPEN chat, `OpenChat` / `ChatFrame_OpenChat` / `LinkItem` /
  `TryInsertChatLink`, forbidden); `actions_mock` holds Shift and an open box through its whole sweep and requires
  nothing inserted. `HubTabItems.chat` / `Game.probes.chatLink` say what the last try found;
  `NS.Game.chatLinkDebug()` gives one line about the last click with the link modifier (modifier, active box, last box,
  item info, the insert's answer, "text grew: yes / no / not readable", plain clicks since and how the modifier read
  on them, which box calls exist, the `loadDeprecationFallbacks` CVar); a plain click never overwrites it. Errors are
  cut to 80 characters. An item the game has not loaded: its
  load is asked (`C_Item.RequestLoadItemDataByID`, a read), this press opens the page, the next shift-click links it
  (no delayed insert: a press is answered at once). A shut chat box is never opened. This is outside the hard rule as
  written: the owner's word goes into `CLAUDE.md` (not edited by a builder).
- Why it failed in game (M1-086): ASSUMED, NOT SEEN IN GAME; `/candle hub link` tells. The assumption: Forever's
  client keeps the chat box calls in a table `ChatFrameUtil` and has the old `ChatEdit_*` globals only when the CVar
  `loadDeprecationFallbacks` is on (read outside `PLAN.md`; Forever is recorded lacking other old globals of that kind,
  `GetItemInfo` and the spell functions, PLAN 7). If so, the old helper, which asked only for `ChatEdit_*`, opened the
  page on every shift-click. The fix does not depend on it: the tests run every layout (new, old, both, neither) and
  every answer of the insert. Other causes the read-out would show: the modifier read false at click time
  ("modifier ...=false", "plain clicks since"), no active box ("active box none"), the item not loaded ("item info no
  link"), the insert's answer ("insert ...", "text grew: yes / no / not readable").
- Quality colours: `Skin.qualityColour` (the game's).

## Numbers

Rows visible: 8 at 900 x 218, 5 at 738 x 152. Frames: a fixed pool (rows in view, chips, groups); wheeling through
all 184 Undercity rows makes none. The work: the job hands the tab 120 rows a step at most; ordering 9 steps in The
Barrens (world drops are ordered too now), 233 rows at most a step; a chip press looks at that kind's rows once (kept
per view, 8 views a zone). A same-named group is tagged once, when one of its rows is first shown.

## Tests and pictures

- `tests/lua/hubtabitems_test.lua` (logic on plain rows, then the four zones through the job).
- `tests/lua/hubtabitems_mock.lua` (the body in the REAL shelf on the shipped data: busy, label, chips, rows, sizes,
  frames, icons, tooltip, presses, shift-click, groups, hidden).
- `tests/lua/hubzonejob_test.lua` part 11 (the new fields; the part made in the job's steps; profession lines unchanged).
- Scenes (`tests/lua/hub_tabitems_scenes.lua`, the real shelf, shipped data): `hub-tabitems-city`, `-city-small`,
  `-wild`, `-wild-small`, `-recipes`, `-world` (World drops pressed), `-same-names` (Orgrimmar's tags), `-wide-font`,
  `-wide-font-900`, `-reading`, `-empty`. The stand-in estimates text widths from an em table while it draws the real
  face, so a box's last digit can look clipped in a picture ("Rare drops (under 5%) 57"); in game the box is sized by
  `GetStringWidth`. The tests check the boxes use placeChip's own width and end inside the body. The picture's stand-in draws
  every icon as a plain square; the scenes answer quality colours from `Skin.QUALITY` (the stand-in answers white).

## A person's name: on the map (M1-097, 2026-12-15)

The seller or dropper a row names (its source, after SOLD / DROP / SKIN) is a pressable box the same way as the
Professions tab's (`notes/hub-tab-profs.md`, same section; one path: `HubShelf.person` / `pickFromBody(.., "person")`).
A world drop ("world drop, level 40") names nobody; an object's source neither.
