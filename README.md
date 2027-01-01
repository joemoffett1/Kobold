# Kobold

Addons for **WoW Forever**, made to work together. They show and plan; they never play for you.

## Download

**[Candle](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Candle.zip)** (quests, map, Compendium, Dungeon Pointer and Loot Tracker) · **[Shiny](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Shiny.zip)** (professions, auction prices) · **[Everything](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Everything.zip)** (both)

> **Do not use the green Code button.** Its "Download ZIP" gives you `Kobold-main.zip`, which is this page's source and will not load in the game. Use one of the three links above. How to install is [below](#install).

| Addon | What it does | Open it with |
|---|---|---|
| **Kobold's Candle** | Quests, the map and an in-game wiki in one window | `/candle` |
| **Kobold's Shiny** | Profession leveling routes and crafting profit from live auction house prices | `/kobold` |

This is an early version. If something looks different in game, the game is right.

## What they are

**Kobold's Candle** is one window for questing. The map and quest log keys open it.

- **The map** shows who gives a quest, where to hand it in and where its objectives are.
- **Your quests** sit beside the map, sorted by what is ready to hand in, what is left to do here and what is elsewhere.
- **The zone you are in** is listed under the map: every quest you can take, its monsters, people, items, gathering spots and places.
- **Dungeon Pointer** estimates your position on supported dungeon maps. Use `/candlepointer` to check its status or `/candlepointer off` to hide it.
- **Loot Tracker** records runs, personal loot, kills and optional supply costs. Click **Loot** in Candle or type `/kloot` for the log. Left-click the minimap candle for the compact tracker. Shiny or Auctionator can supply prices.
- **Search** finds a quest, creature, item or place by name.
- **The Compendium** (`/candle wiki`) is a wiki inside the game: quests, creatures, items and gear, professions, classes and races, dungeons and raids, reputation and PvP.

![Candle's window: the zone map with quest marks, your quests beside it and the zone's quests below](Screenshots/candle-quests-and-map.png)

*Candle's main window: the map, your quests, and every quest of the zone.*

![The Compendium's home page: a world map with zone levels, the zone you are in and the eight sections](Screenshots/compendium-home.png)

*The Compendium's home page.*

![A class page: the Shaman's spells by tree, with ranks, costs and damage for the chosen spell](Screenshots/compendium-class.png)

*A class page: spells by tree, with every rank and what it does at your level.*

![The gear finder: filters by slot, armour, weapon, quality and source above a list of matching items](Screenshots/compendium-gear-finder.png)

*The gear finder.*

The pictures are drawn by Candle's own code with a test character.

**Kobold's Shiny** is a profession tool that works from your own auction house scans.

- **Level** plans the cheapest route from one skill to another for any profession.
- **Craft** shows what each recipe costs to make, what it sells for and the profit.
- **Shopping** turns a plan into one list of what to buy and the most to pay.
- It also covers disenchanting, Waylaid Crates, Craftsman's Writs and a history of your own sales.

Neither addon acts for you. Candle never accepts or hands in a quest, and Shiny never buys, posts or crafts.

## Install

**Only want Candle?** Download [Kobold-Candle.zip](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Candle.zip). It includes all eight shared data folders. If you downloaded Everything instead, **skip the `KoboldsShiny` folder**. Keep `KoboldsCandle`, `KoboldsCandleZF` (Dungeon Pointer), `KoboldsLoot` (Loot Tracker) and every folder starting with `KoboldDB`. All three Candle folders go directly in `AddOns`. If Shiny is already installed, disable it on the character selection screen.

| Download | Includes |
|---|---|
| [Candle](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Candle.zip) | Quests, maps, the Compendium, Dungeon Pointer and Loot Tracker |
| [Everything](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Everything.zip) | Candle with both extras, plus Shiny |
| [Shiny](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Shiny.zip) | Professions and auction tools |

1. Quit WoW. Download one of the three ZIPs above. `Kobold-main.zip` from the green Code button is not one of them and will not work.
2. Extract the addon folders directly into `World of Warcraft\_forever_\Interface\AddOns\`. Check that `AddOns\KoboldDB\KoboldDB.toc` exists with no extra wrapper folder.
3. Start WoW. At character selection, enable your chosen addons and the included KoboldDB folders.

### Game tooltips

Both addons add lines to the game's tooltips by default. Each has its own switch.

- **Shiny** adds auction prices, crafting costs and recipe information to item tooltips. In Shiny settings turn off **Tooltip lines** to hide them.
- **Candle** adds quest progress and item effects. Use `/candle tips off` or clear **Quests and item effects in tooltips** under Settings → Tooltips. Use `/candle tips on` to restore them.

### Open the Compendium

Type `/candle` for the main map and quest window. Type **`/candle wiki`** to open the Compendium or **`/candle wiki frostbolt`** to search. The redesigned Compendium is the only layout. Opening it turns the Hub back on if you previously disabled it.

Quiet now shows chain markers. Quest names and level numbers start in **By level** colours. You can change both in Settings → Your quests. Spell calculations are estimates. When reporting a difference, include the spell rank, character level, bonuses and a screenshot of the game tooltip.

## Update

Quit WoW and back up your existing addon folders. Move the old copies of the folders included in your new ZIP out of AddOns, then install the new copies together. Leave your `WTF` folder alone so your settings, prices and quest history stay intact.

## Coming from Kebold's Shiny

Until 2026-12-13 Shiny's name was spelt Kebold's Shiny. To keep your prices, sales history and settings, do this once,
before you log in with the new version:

1. Quit the game.
2. In `World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\`, copy `KeboldsShiny.lua` and name the
   copy `KoboldsShiny.lua`. Keep the old file: it is your backup.
3. Delete the old folder `Interface\AddOns\KeboldsShiny`.
4. Install as above and start the game. Shiny moves your data to its new name by itself.

If you skip step 2, Shiny starts empty; your old file stays untouched and you can still do the steps later. More
in [KoboldsShiny/README.md](KoboldsShiny/README.md).

## First steps

- **Candle:** type `/candle`. One window opens with the map, your quests and the wiki. A value marked `~` comes from
  the original game and has not been seen in Forever yet.
- **Shiny:** open the auction house, click the **Kobold** button under it and run **Quick scan**, then type `/kobold`.
  Nothing has a price before the first scan. The full guide is in [KoboldsShiny/README.md](KoboldsShiny/README.md).

## Your privacy

Nothing leaves your computer. Candle keeps a note of the quests the game shows you, and Shiny of the prices you scan
and what your profession windows list, in their own saved files, so they can show them to you again.

Loot Tracker saves your history per character. Dungeon Pointer saves local diagnostic logs. Use `/candlepointer log off` to stop logging.

## Credits and licence

GNU General Public License, version 3 or later ([LICENSE](LICENSE)). Everything we use from others is credited in
[NOTICE.md](NOTICE.md). Not made or endorsed by Blizzard Entertainment, the Questie team or Wowhead.
