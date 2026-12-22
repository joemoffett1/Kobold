# Kobold

Addons for **WoW Forever**, made to work together. They show and plan; they never play for you.

| Addon | What it does | Open it with |
|---|---|---|
| **Kobold's Candle** | Quests, the map and an in-game wiki in one window | `/candle` |
| **Kobold's Shiny** | Profession leveling routes and crafting profit from live auction house prices | `/kobold` |

This is an early version. If something looks different in game, the game is right.

## Install

**Only want Candle?** Download [Kobold-Candle.zip](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Candle.zip). It includes all eight shared data folders. If you downloaded Everything instead, **skip the `KoboldsShiny` folder**. Keep `KoboldsCandle` and every folder starting with `KoboldDB`. If Shiny is already installed, disable it on the character selection screen.

| Download | Includes |
|---|---|
| [Candle](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Candle.zip) | Quests, maps and the Compendium |
| [Everything](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Everything.zip) | Candle and Shiny |
| [Shiny](https://github.com/joemoffett1/Kobold/releases/latest/download/Kobold-Shiny.zip) | Professions and auction tools |

1. Quit WoW. Download one ZIP from [Releases](https://github.com/joemoffett1/Kobold/releases/latest). The green Code download has a different folder layout.
2. Extract the addon folders directly into `World of Warcraft\_forever_\Interface\AddOns\`. Check that `AddOns\KoboldDB\KoboldDB.toc` exists with no extra wrapper folder.
3. Start WoW. At character selection, enable your chosen addons and the included KoboldDB folders.

### Game tooltips

Both addons add lines to the game's tooltips by default. Each has its own switch.

- **Shiny** adds auction prices, crafting costs and recipe information to item tooltips. In Shiny settings turn off **Tooltip lines** to hide them.
- **Candle** adds quest progress and item effects. Use `/candle tips off` or clear **Quests and item effects in tooltips** under Settings → Tooltips. Use `/candle tips on` to restore them.

### Try the new Compendium

Type `/candle` for the main map and quest window. If you previously disabled the Hub, run `/candle hub on`. Run **`/candle redesign on`** to try the new Compendium. Use `/candle redesign off` to return to the previous layout.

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

## Credits and licence

GNU General Public License, version 3 or later ([LICENSE](LICENSE)). Everything we use from others is credited in
[NOTICE.md](NOTICE.md). Not made or endorsed by Blizzard Entertainment, the Questie team or Wowhead.
