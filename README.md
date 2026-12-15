# Kobold

Addons for **WoW Forever**, made to work together. They show and plan; they never play for you.

| Addon | What it does | Open it with |
|---|---|---|
| **Kobold's Candle** | Quests, the map and an in-game wiki in one window | `/candle` |
| **Kobold's Shiny** | Profession leveling routes and crafting profit from live auction house prices | `/kobold` |
| **Kobold DB** | The data behind Candle, in nine folders that load with it | `/kdb` |

This is an early version. If something looks different in game, the game is right.

## Install

1. Click the green **Code** button on this page, then **Download ZIP**, and unzip it.
2. Open the unzipped folder. Copy every folder whose name starts with `Kobold` into
   `World of Warcraft\_forever_\Interface\AddOns\`, so that `...\AddOns\KoboldsCandle\KoboldsCandle.toc` exists.
3. Restart the game. On the character screen, open **AddOns** and check that they are all ticked.

**Updating:** quit the game, delete the old `Kobold` folders from `AddOns`, then copy the new ones in. Your settings
and prices are kept somewhere else and stay.

**Only want one?**

- Only Shiny: copy `KoboldsShiny`. It needs nothing else.
- Only Candle: copy `KoboldsCandle` and every folder that starts with `KoboldDB`.

**Coming from Kebold's Shiny?** Read "Coming from Kebold's Shiny" in [KoboldsShiny/README.md](KoboldsShiny/README.md)
before you log in, so you keep your prices and settings.

## First steps

- **Candle:** type `/candle`. A value marked `~` comes from the original game and has not been seen in Forever yet.
- **Shiny:** open the auction house, click the **Kobold** button under it and run **Quick scan**, then type `/kobold`.
  Nothing has a price before the first scan. The full guide is in [KoboldsShiny/README.md](KoboldsShiny/README.md).

## Your privacy

Kobold DB's collector notes what the game shows you (vendors, trainers, loot, quest text) to correct the data. It stays
on your computer unless you turn the export on and send the file yourself.

## Credits and licence

GNU General Public License, version 3 or later ([LICENSE](LICENSE)). Everything we use from others is credited in
[NOTICE.md](NOTICE.md). Not made or endorsed by Blizzard Entertainment, the Questie team or Wowhead.
