# Kobold's Shiny

An addon for WoW Forever: leveling routes and crafting profit from live auction house prices, inside the
game. It reads and plans; it never crafts, buys, posts, cancels or learns anything.

It needs **Kobold DB**, the data addon the Kobold addons share: Shiny takes its recipes and items from three of its
folders, `KoboldDB`, `KoboldDB_Items` and `KoboldDB_Crafts`. Without them, or with copies older than it needs, Shiny
pauses: it says why in chat once you log in, does nothing else, and keeps your saved plans and prices.

It has five parts:

1. **The Kobold window** (`/kobold`): eight pages on a rail at the left.
2. **A Kobold tab inside the auction house**: the scans and what the last one found.
3. **A block inside the profession window**: the selected recipe's figures.
4. **A buy helper on the auction house's buy screen**: open a material's listings and the price list shows each
   price step in green, yellow or red by what a recipe's crafts would earn an hour at that price (green: at
   least the number you set, 10 g an hour to start; yellow: a profit below it; red: none) with the profit an hour
   beside it. Under the Buy button: the recipe it is judged for (its menu also sets the number), the profit for
   the quantity you type and how many to buy. It only reads: you type the quantity and press Buy yourself.
   `/koboldah buy off` hides it all.
5. **Collectors that run by themselves**: what the game shows about recipes, trainers, vendors, vendor values,
   Legacy talents and your own auctions.

Nothing has a price until it was scanned: open the auction house and run a scan first.

## Install

1. On <https://github.com/joemoffett1/Kobold/releases/latest> download `Kobold-Shiny.zip` (or
   `Kobold-Everything.zip`, which also holds Kobold's Candle).
2. Quit the game and unzip it into `World of Warcraft\_forever_\Interface\AddOns\`, so that
   `...\AddOns\KoboldsShiny\KoboldsShiny.toc` and `...\AddOns\KoboldDB_Crafts\KoboldDB_Crafts.toc` exist. The
   `KoboldDB` folders in the download are the data Shiny reads: leave them where they land.
3. Start the game, and check on the character screen under **AddOns** that every `Kobold` line is ticked. To
   update, quit the game, delete every folder in `AddOns` whose name starts with `Kobold`, and unzip the new
   download there: your prices and settings are kept somewhere else and stay.
4. Open the auction house, click the **Kobold** button under it and run **Quick scan**. Then type `/kobold`.

If chat says "Kobold's Shiny is paused", the rest of that line says which Kobold DB folder is missing or too old
(this version needs data version 2026121505 or newer for `KoboldDB` and `KoboldDB_Crafts`, 2026121503 for
`KoboldDB_Items`). Another Kobold addon can put its older copy of Kobold DB over a newer one: copy the folders from
the newest download again, then restart the game.

What to expect on your own character:

- Everything it knows about you it reads itself, while you play: open each of your profession windows once (your
  known recipes and skill), visit the vendors and trainers you use, and scan at the auction house. Until then it
  plans from Kobold DB's recipe and item data.
- Prices are kept per realm and faction, because Horde and Alliance each have their own auction house: a character
  of the other faction scans for itself. Vendor prices are only used when a character of your own faction read them.
  Prices saved by an older version did not say which faction scanned them: the addon gives them to one faction and
  says which in chat. If it picked the wrong one, `/koboldscan faction move` hands them to the other faction
  (`/koboldscan faction` shows who has what; nothing is deleted, and the same command moves them back).
- The game does not need to be in English: your professions, your Legacy talents and the map pins are found by
  the game's own numbers, not by names. What the addon itself writes (zone, trainer and recipe names included)
  is in English. If Settings says a rank was "not read from the game", type your rank there.
- Who sells or teaches what, and where, comes from the shared Kobold DB and can be wrong; what the addon reads in
  game replaces it.

## Coming from Kebold's Shiny

Until 2026-12-13 the addon's name was spelt Kebold's Shiny, in a folder `KeboldsShiny`. To keep your prices, price
history, sales history and settings, do this once, before the first time you log in with the new version:

1. Quit the game.
2. In `World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\`, copy `KeboldsShiny.lua` and name
   the copy `KoboldsShiny.lua` (keep the old file: it is your backup). If a `KoboldsShiny.lua` is already there
   (you logged in once with the new version first), **replace the file already there** with the copy of the old one:
   delete it (or rename it) first, then make the copy. Do not merge the two files or keep the new one: a new file
   that already holds the new version's settings wins, and your old data would not be used. If a character's own
   `SavedVariables` folder has a `KeboldsShiny.lua`, do the same there.
3. Delete the old folder `Interface\AddOns\KeboldsShiny` and install the new `KoboldsShiny` folder (see Install).
   With both installed, both would load; the new one says so in chat. Your data then still moves to the new file,
   but the old `KeboldsShiny.lua` is written again at logout without it, so it stops being a backup.
4. Start the game. The addon moves your data to its new name by itself, once.

If you skip step 2, the new version starts empty: your old prices, price history, sales history and settings are
not shown (they are not deleted: the old file stays untouched on disk). You can still do the steps later, replacing
the new file as step 2 says; whatever the new version gathered in between is then lost. The old slash commands
keep working: `/kebold`, `/keboldscan`, `/keboldshop`, `/keboldsales`, `/keboldde` and `/keboldah` do the same
as their `/kobold...` names (as `/ledger...` still does), and a key bound to open the window stays bound.
(`/keboldcollect` and `/keboldsurvey` are gone, with `/koboldcollect` and `/koboldsurvey`.)

## The window's pages

| page | what it is for |
|---|---|
| **Level** | A route from one skill to another for any of the nine professions, yours or not. **Start this plan** freezes it: after that nothing changes it (not prices, scans or skill-ups) until you press Plan again; your skill only marks progress. **Route settings** sets what your time is worth, the most to pay for one skill point and whether to buy for bad luck. The selected step lists other recipes for its range with **Use instead**, and for a craft that does not always give a point, the count that covers bad luck 9 times in 10. A strip of six figures (points covered, crafts, casting, materials, to learn, after sales), the steps as a table, and beside it the selected step: what to learn first and where, what to buy and what to pay up to, its choices. "Whole route" shows everything the route buys, the parts (buy or make), where each product sells, and the recipes to learn. The window's footer on this page says what is wrong with the plan (prices missing, a skill range with no usable recipe and why) beside the scans. |
| **Craft** | Every recipe of the profession: learn level, source, chance of a point, cost, what it sells for, profit, profit per hour, how many are worth making and the total. A click opens the recipe's details: materials, the three ways of getting its parts, the price steps, a buy list for any number of crafts, and "Add to list". |
| **Disenchant** | Every piece of gear the nine professions make that can be disenchanted: what it disenchants into, what that is worth, the craft's materials, profit and profit per hour, against what a vendor and the auction house pay. A click shows every outcome with its chance. The outcome table is the original game's (marked `~`, not confirmed for Forever) until 20 of your own disenchants of a band are logged. Kobold never disenchants anything itself. |
| **Merchant's Favor** | Two tabs. **Crates**: Waylaid Crates: for each of the 30, the Merchant's Favor it gives, the silver it pays back, the cheapest thing to fill it with and what that costs, the crate's own auction price, what one point of Favor costs, and the total with and without buying the crate. A click shows every option (bought or made), the reward and where to hand it in. A reward that is not known shows `?` and gets no per point figure. Kobold never fills or hands in a crate. **Writs**: the 150 Craftsman's Writs: the item each wants, its rank and reputation (175 / 225 / 300), what the item costs bought or made, the writ's own auction price and what one point of reputation costs, with the Forged Delivery Receipt in the same list. A line above the list says how far the next standing is and what the cheapest way there costs. The Coin Pouch's silver is not known and counts as nothing. |
| **Shopping** | One list of what to buy for the things you added (a route step, a whole route, crafts of a recipe, your favourites, plain items): your bags are taken off, every line says what price to pay up to, parts you make are opened into their materials, and lines can be ticked off. Parts made ahead for later steps are counted once. |
| **Prices** | The scans (this plan, this route, whole profession, materials and parts, everything, disenchant materials, crate materials, favourites, shopping list), what the last scan found, how complete each profession's prices are, and vendor values the game reports differently from the shipped data. |
| **My sales** | Your own auctions: posted, sold, expired and cancelled per item, recent events, and the price history of the scans. |
| **Settings** | Whose plan it is, the numbers the calculations use, the look (Row size, coins, icons, window scale), where Kobold's buttons and figures sit, your choices, and what was read from the game. |

Things that are the same everywhere:

- **The plan** is the profession, the skill range, which recipes may be used and where products sell (the bar at
  the top of Level and Craft). **The route** is the list of steps planned from it.
- **Sells at**: best price (vendor or auction house, whichever pays more; gear counts at vendor value), vendor, or
  not counted. One product can be set on its own with a right-click: Auto, Vendor, Auction house.
- **Materials and parts**: a part is a material another recipe makes. Each can be set to Auto, Buy, Make or Have it
  (you have it already: it costs nothing and is not bought).
- **Skip**: a skipped recipe is never used by a route.
- **Marks**, each with one meaning; the `?` button beside a page's name shows the key: `~` an estimate, `*` your own
  choice, `»` a favourite, `?` not known, `!` (beside Prices on the rail) prices are missing for the plan.
- **Row size** (Settings): compact, normal or roomy lines in every list. The window is at least 1010 wide with
  normal rows, 1050 with roomy ones and 920 with compact ones.
- Right-click a line for its choices; Shift-click links it in chat.

### Plans for somebody else

"Plan for" (first control of the plan bar, and the first card of Settings) switches between **Me** and a
**profile**: a plan for another player, with their faction and Legacy ranks (Working Overtime, Master Chef,
Bartering), no known recipes, no bags, and their own ranges and choices. "Copy plan" on the Level page (or
`/kobold copy`) gives the route as text to hand over. While a profile is shown, the block in the profession window,
the strip above it and the item tooltips still show your own figures: there you craft as yourself.

## At the auction house

A **Kobold** button sits under the auction house window (or above its title bar: Settings). A left-click shows the
Kobold's page inside the auction house: a button for each scan, Stop, the progress, and the items of the running or
last scan with cheapest price, listed, vendor value and how the price compares with the usual one. A click on an
item searches it on the Buy page. A right-click on the button is a menu of the same scans. Keep the auction house
open while a scan runs; closing it stops the scan and keeps what was collected.

The Kobold window opened from there sits beside the auction house when there is room for it on the screen.

## In the profession window

A small block under the selected recipe (or a strip above the window: Settings) shows vendor value, auction house
value, profit and profit per hour, the chance of a point at your skill and how many are worth making, with a Kobold
button and a Scan button for that recipe. Item tooltips get Kobold lines too: the scanned price, a vendor's price,
what making the item costs and earns, and what a recipe item teaches.

## Commands

| command | what it does |
|---|---|
| `/kobold` | opens or closes the window |
| `/kobold bs` (`lw`, `tailoring`, `eng`, `alch`, `ench`, `cook`, `firstaid`, `mining`) | plans that profession |
| `/kobold from <skill or auto>`, `/kobold to <skill or auto>`, `/kobold mine` | the skill range; `mine` goes back to your own skill and cap |
| `/kobold trainer`, `buyable`, `all` | which recipes the route may use: a trainer's only, also recipe items a vendor sells or that are listed, also guessed sources |
| `/kobold sales best`, `vendor`, `off` | Sells at |
| `/kobold cheap`, `/kobold fast` | cheapest or fastest route |
| `/kobold tab level`, `craft`, `disenchant`, `favor`, `crates`, `writs`, `shopping`, `prices`, `sales`, `settings` | opens on that page (`crates` and `writs` are the two tabs of Merchant's Favor) |
| `/kobold print`, `/kobold copy` | the page's lines in chat; the route as text in a box to copy from |
| `/kobold strip pane`, `top`, `off` | the recipe figures at the profession window: under the recipe, above the window, off |
| `/kobold skin plain`, `auto` | plain widgets instead of Blizzard's (then `/reload`) |
| `/kobold ui`, `/kobold ui gallery` | what this client has; every widget in both looks |
| `/koboldscan` | scans the materials and parts of all nine professions (about 460 items, 5 minutes) |
| `/koboldscan bs` | what the plan for that profession could use (about 60 items for Blacksmithing 150 to 225) |
| `/koboldscan bs all` | every material, part, product and recipe item of the profession |
| `/koboldscan route`, `fav`, `shop`, `recipe <spell id>` | the route on the Level page, your favourites, the shopping list, one recipe |
| `/koboldscan de` | the 24 dusts, essences, shards and crystals a disenchant can give (the Disenchant page's prices) |
| `/koboldscan crates` | the 96 things a Waylaid Crate can be filled with and the 30 crates themselves (the Crates page's prices, about 2 minutes) |
| `/koboldscan writs` | the 150 writs, the sealed envelopes, the items they want and those items' materials (the Writs tab's prices) |
| `/koboldscan everything` | every item any recipe makes or uses (about 3,800 items, 42 minutes; materials first) |
| `/koboldscan quick` | Quick scan: the whole auction house in ONE request, a full ladder for every item Kobold knows (about a minute; the game allows it once per 15 minutes). If the server does not answer in 30 seconds it reads gear only |
| `/koboldscan gear` | Gear (quick): one browse of armour and weapons, uncommon and better. Cheapest price and number listed per item, no price steps |
| `/koboldscan mats`, `parts`, `all`, `<item ids>` | the older fixed lists, or just those items |
| `/koboldscan status`, `stop` | progress; end the scan |
| `/koboldscan faction`, `faction move`, `faction swap` | which faction has which saved prices on this realm; hand them (and the sales tracking) to the other faction; exchange the two when both have prices. Saved data only: nothing is deleted or sent to the game |
| `/koboldshop` | the shopping list in chat; `add recipe <spell id> [n]`, `add item <item id> [n]`, `add route [profession]`, `add favs [n]`, `qty <line> <n>`, `remove <line>`, `clear`, `tick <item id>`, `untick <item id>` |
| `/koboldde` | your logged disenchants: how many, per band whether the rates are measured yet, the cast time; `log` the last lines |
| `/koboldsales` | your auctions in chat; `<part of a name>`, `auto on`, `auto off` |
| `/koboldah` | shows or hides the auction house tab's page; `buy on`, `buy off`, `buy floor <n>`, `buy rowph off`, `buy rowx <n>`, `buy where side`, `buy probe` for the buy helper; `follow on`, `follow off`, and `level`, `strata`, `inset`, `reset`, `tabs` to tune where it sits |

## What it collects by itself

Always on and read-only, saved under `KoboldsShinyDB.collect`:

- **Open a profession window**: every recipe of it, learned or not, with its materials, the item made, how many,
  the skill colour and where it goes grey. Kobold takes your known recipes from this.
- **Talk to a trainer**: what is taught, the skill needed and the fee. A trainer read in game replaces what the
  shared data says he teaches (unless the trainer window's filters could not be read, when the list may be
  incomplete and only adds to it).
- **Open a vendor**: every item with its price (your discounts included) and stock. Only prices read by a
  character of the faction being planned for are used.
- **Vendor values**: read for every item a scan or the collector touches; one that differs from the shipped data
  is listed on the Prices page.
- **Legacy talents**: your ranks.
- **Your own auctions** (`Sales.lua`): posted, sold, expired, cancelled. After five finished auctions of an item
  its share sold replaces the AH sales cap for that product.

## The saved file

```
World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\KoboldsShiny.lua
```

The game writes it at `/reload` or on logging out. Kobold itself reads everything from memory, so no reload is
needed after a scan.

Prices are kept per realm and faction (the second faction on a realm is saved as `<realm>/<faction>`), one line an item: `[itemID] = "<day>;<total quantity>;<unit price in copper>:<quantity>,..."`
(up to 40 price steps, cheapest first; `<day>` is days since 2020-01-01 UTC; nothing listed is `"<day>;0;"`).
Nothing about sellers is stored. An item's line is replaced when a scan reaches it, so a scan stopped part-way
keeps the older prices of what it did not reach. Each scan also appends one reading an item a day (30 days) to
`hist`, and writes a `log` with one line an item:

```
2589 timeout 5.0s rows=0 cached=yes key=unknown thr=SR
```

the item, how it ended (`commodity`, `item`, `lastlook`, `timeout`, `noload`), the seconds it took, the rows the
game held, whether the item's data was loaded, what the auction house knew it as, and the throttle events seen.
`noload` means the game could not load the item at all: it does not exist in Forever.

## If a scan only times out

The game only answers a search for an item whose data it has loaded, so the scan loads each item first. If scans
still time out, the scan's `log` in the saved file (see above) says how each item ended and what the game held for
it.

## Licence

GNU General Public License, version 3 or later (`LICENSE`).
