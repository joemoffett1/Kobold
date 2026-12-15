# Kobold's Candle

A quest reference for **WoW Forever**: every quest in every zone, what each one needs before you can take it,
what it gives, where its quest givers stand, and which quests this character has already done.

It shows; it never plays for you. Kobold's Candle does not accept, turn in, track or share quests, draws no
arrow and forces no route. You plan your own journey.

## Install

1. Download this repository (Code > Download ZIP) and unpack it, and the Kobold DB data addon beside it (its
   two folders `KoboldDB` and `KoboldDB_Quests`).
2. Copy three folders into your game's `Interface/AddOns/` folder (the one that holds your other addons):
   `KoboldsCandle`, `KoboldDB` and `KoboldDB_Quests`, so that you have
   `Interface/AddOns/KoboldsCandle/KoboldsCandle.toc`, `Interface/AddOns/KoboldDB/KoboldDB.toc` and
   `Interface/AddOns/KoboldDB_Quests/KoboldDB_Quests.toc`.
3. Restart the game (a new addon is only seen after a restart), and make sure all three are ticked in the
   AddOns list on the character screen.

Kobold's Candle keeps its quest data in Kobold DB, a data addon shared by the Kobold addons: Candle does not
load without it. It runs beside other quest addons and needs none of them.

## Use

- `/candle` opens and closes the window.
- `/candle quest <id or name>`, `/candle zone [name]`, `/candle count`, `/candle chain <id or name>` and
  `/candle find <text>` print the same facts in chat.
- Colours follow the game: **red** = you cannot take it (yet), **grey** = it gives no XP worth having.
  Nothing is hidden by default; filters start open.
- Values marked `~` have not been seen in WoW Forever yet (they come from the original game's data and may
  differ). The game always wins: if you see something different in game, that is the right value.

## Where the data comes from

The quest data is a snapshot of [QuestieDB](https://github.com/Questie/QuestieDB)'s WoW Forever data, with
reward facts from [Wowhead](https://www.wowhead.com/forever). WoW Forever is new and its data is still being
filled in, so some quests lack a level, a giver or their requirements; such quests say "requirements not
known" rather than guessing. See `NOTICE.md` for the full credits.

## Licence

GNU General Public License, version 3 or later (`LICENSE`). The scripts that build the data are in the Kobold DB workshop
(`kobold-db`, also GPLv3).
