-- Chat: the five commands registered through NS.command and printing Model rows through NS.print, against
-- stand-ins for Core.lua (NS.command, NS.print) and Game.lua (NS.env). Also: loading without Core.
-- Run: luajit tests/lua/chat_mock.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local dir = F.dir()
local check, eq = F.check, F.eq

-- 1. Chat.lua loads with nothing else defined and registers nothing
KoboldsCandleNS = nil
local savedPrint = print
local printed = {}
print = function(s) printed[#printed + 1] = s end
local chunk = assert(loadfile(dir .. "/Chat.lua"))
local okLoad = pcall(chunk)
print = savedPrint
check(okLoad, "Chat.lua loads with no Core")
check(KoboldsCandleNS.Chat.registered == false, "nothing registered without NS.command")

-- 2. with stand-ins
local NS = F.load(dir, F.LOGIC)
local cmds, lines = {}, {}
NS.command = function(word, fn, help) cmds[word] = { fn = fn, help = help } end
NS.print = function(text) lines[#lines + 1] = text end
local env = F.env()
NS.env = function() return env end
assert(loadfile(dir .. "/Chat.lua"))()
check(NS.Chat.registered == true, "registered with NS.command")
for _, w in ipairs({ "quest", "zone", "count", "chain", "find" }) do
  check(cmds[w] and type(cmds[w].fn) == "function" and type(cmds[w].help) == "string", "/candle " .. w .. " registered")
end

local function run(word, arg)
  lines = {}
  cmds[word].fn(arg)
  return lines
end
local function has(ls, text)
  for _, l in ipairs(ls) do if l:find(text, 1, true) then return true end end
  return false
end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function joined(ls) local t = {} for _, l in ipairs(ls) do t[#t + 1] = plain(l) end return table.concat(t, "\n") end

-- /candle quest
local q = run("quest", "118")
check(has(q, "Quest 118") or has(q, "Needs Both"), "quest by id prints the title")
local qt = joined(q)
check(qt:find("Requirements", 1, true) and qt:find("Needs first", 1, true) and qt:find("Rewards", 1, true), "quest prints the pane's sections")
check(qt:find("x Do first: Clear the Camp", 1, true), "failed requirement crossed")
check(qt:find("+ Done first: Done Before", 1, true), "passed requirement ticked")
local q2 = joined(run("quest", "claw fixture"))
check(q2:find("2,450 to level 35", 1, true), "quest by name with the XP line")
check(has(run("quest", "zzzz"), "No quest matches"), "no match")
check(has(run("quest", ""), "Give a quest id"), "empty argument")
local several = joined(run("quest", "chain"))
check(several:find("quests match", 1, true), "several matches listed")

-- /candle zone: default from env.map (the line cap raised so every section prints)
NS.Chat.MAX_LINES = 500
local z = joined(run("zone", ""))
check(z:find("Dusty Plains:", 1, true), "zone defaults to where you stand")
check(z:find("Clear the Camp", 1, true), "zone lists quests")
check(z:find("Starts here, belongs elsewhere:", 1, true), "starts-here section")
check(z:find("Repeatable:", 1, true), "repeatable section")
local zs = joined(run("zone", "snowy"))
check(zs:find("Snowy Peaks:", 1, true), "zone by name")
env = F.env({ map = F.NIL })
check(has(run("zone", ""), "Where you stand is not known"), "zone without a map")
env = F.env({ map = 1500 })
check(joined(run("zone", "")):find("Dusty Plains:", 1, true), "zone from a sub-map")
env = F.env({ trivial = F.NIL })
check(has(run("zone", "dusty"), "did not report its grey range"), "grey range footer")
env = F.env()
check(has(run("zone", "nowhere"), "No zone matches"), "zone not found")
NS.Chat.MAX_LINES = 5
check(has(run("zone", "dusty"), "more."), "long zone cut at the line cap")
NS.Chat.MAX_LINES = 500

-- /candle count
local c = joined(run("count", ""))
local cnt = NS.Model.zoneCount("m1411", env)
check(c:find("Dusty Plains: " .. cnt.text, 1, true), "count for where you stand")
check(c:find("6 locked out", 1, true), "count names the locked out ones")
check(c:find("repeatable", 1, true), "count names repeatables")
local ca = joined(run("count", "all"))
check(ca:find("All zones:", 1, true), "count all")
check(ca:find("Snowy Peaks", 1, true), "count all lists zones")

-- /candle chain
local ch = joined(run("chain", "203"))
-- the quest page's numbers (Chains.pos, M1-056): 203's line is 211 -> one of {210, 201} -> 203
check(ch:find("this is step 3 of 3", 1, true), "chain step n of m")
check(ch:find("One of:", 1, true), "chain shows the any-of group")
check(ch:find("Opens: Fork Part", 1, true), "chain shows what it opens")
local cg = joined(run("chain", "240"))
check(cg:find("locks out Goal Rival", 1, true), "chain prints goal warnings")
check(joined(run("chain", "140")):find("not part of a chain", 1, true), "lone quest")

-- /candle find
local f = joined(run("find", "camp"))
check(f:find("quests,", 1, true) and f:find("Person: Camp Leader <Quartermaster>", 1, true), "find quests and people")
check(f:find("Clear the Camp", 1, true), "find lists the quest row")
check(joined(run("find", "tusk")):find("Item: Boar Tusk", 1, true), "find items")
check(has(run("find", " "), "Give some text"), "find needs text")

-- no env yet, and errors stay inside the command
NS.env = function() return nil end
check(has(run("zone", ""), "has not been read yet"), "no env: says so")
NS.env = function() error("not ready") end
check(has(run("count", ""), "has not been read yet"), "env error: says so")
NS.env = function() return env end
local oldZone = NS.Model.zoneCount
NS.Model.zoneCount = function() error("boom") end
check(has(run("count", ""), "that command failed"), "an error is caught and printed")
NS.Model.zoneCount = oldZone
local oldDB = NS.DB
NS.DB = nil
check(has(run("quest", "101"), "quest data is not loaded"), "no DB: says so")
NS.DB = oldDB

-- /candle quest track game (the QUEST item): Chat prints Game's lines, names no call itself. /candle quest status
-- was removed by M1-055: "status" is now only a name to look for.
do
  local hadGame = NS.Game
  local resets, asked = 0, 0
  NS.Game = { questStatus = function() asked = asked + 1 return { "tracked: 2 quests, from the game (stand-in)" } end,
    trackReset = function() resets = resets + 1 return true end }
  local st = joined(run("quest", "status"))
  check(asked == 0 and not st:find("tracked: 2 quests", 1, true), "quest status is no longer a word (M1-055)")
  check(has(run("quest", "track game"), "follows the game's tracked quests again") and resets == 1, "quest track game: Game.trackReset")
  NS.Game.trackReset = function() return false, "This client has no call that reads the game's tracked quests (stand-in)." end
  local tg = joined(run("quest", "track game"))
  check(tg:find("no call that reads", 1, true) and not tg:find("follows the game's", 1, true),
    "QA12: quest track game refused: Game's reason, never \"follows the game's\"")
  NS.Game.trackReset = function() error("boom") end
  check(has(run("quest", "track game"), "did not work"), "quest track game: an error is caught")
  NS.Game = hadGame
  check(has(run("quest", "118"), "Needs Both") or has(run("quest", "118"), "Quest 118"), "a quest by id still works")
  check(not cmds.quest.help:find("quest status", 1, true), "the help no longer names quest status")
end

-- no NS.print: falls back to print
NS.print = nil
local got = {}
print = function(s) got[#got + 1] = s end
cmds.count.fn("")
print = savedPrint
check(#got > 0, "falls back to print without NS.print")

F.finish("chat_mock")
