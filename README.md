# Kobold

Addons for **WoW Forever**, made to work together. They show and plan; they never play for you.

| Addon | What it does | Open it with |
|---|---|---|
| **Kobold's Candle** | Quests, the map and an in-game wiki in one window | `/candle` |
| **Kobold's Shiny** | Profession leveling routes and crafting profit from live auction house prices | `/kobold` |

This is an early version. If something looks different in game, the game is right.

## Install

1. Open **[Releases](https://github.com/joemoffett1/Kobold/releases/latest)** and download one ZIP:

   | Download | You get |
   |---|---|
   | `Kobold-Everything.zip` | Candle and Shiny |
   | `Kobold-Candle.zip` | Candle |
   | `Kobold-Shiny.zip` | Shiny |

2. Quit the game. Unzip the download into `World of Warcraft\_forever_\Interface\AddOns\`, so that
   `...\AddOns\KoboldDB\KoboldDB.toc` exists.
3. Start the game. On the character screen, open **AddOns** and check that every `Kobold` line is ticked.

Each download also holds folders whose names start with `KoboldDB`: the game data the addons read. Leave them where
they land. You never pick them yourself, and two downloads share them.

Do not use the green **Code** button: that is the same files without the sorting. On this page `KoboldsCandle` and
`KoboldsShiny` are the two addons and `Data` is the game data they share; the downloads put each where the game
wants it.

## Update

Quit the game, delete every folder in `AddOns` whose name starts with `Kobold`, then unzip the new download there.
Your settings, prices and quest history are kept somewhere else and stay.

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
