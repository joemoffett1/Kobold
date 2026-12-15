-- The carry-over of saved data from the old spelling (KeboldsCandleDB, until 2026-12-13) to KoboldsCandleDB, run at
-- ADDON_LOADED by Core.lua's start() (NS.carryOver; ticket M1-054), against the stand-in client.
--   luajit tests/lua/moved_mock.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = arg[1] or (here .. "../../KoboldsCandle")
local t = client.checker()

local function boot(new, old)
  client.install()
  KoboldsCandleDB = new
  KeboldsCandleDB = old
  client.load(dir, { "Core.lua" })
  return KoboldsCandleNS
end
local function said() return client.said("both the old name") ~= nil end

-- 1. old only: moved into the new name, old cleared, the shapes ensured around the old data
local NS = boot(nil, { v = 1, goals = { ["Me-R"] = { 10, 11 } }, settings = { size = 3 } })
t.ok(NS.loaded == true and NS.failed == false, "old only: started cleanly")
t.ok(type(KoboldsCandleDB) == "table" and KoboldsCandleDB.goals["Me-R"][2] == 11, "old only: the goals moved")
t.eq(KoboldsCandleDB.settings.size, 3, "old only: the settings moved")
t.ok(type(KoboldsCandleDB.collect) == "table", "old only: the shapes ensured")
t.ok(KeboldsCandleDB == nil, "old only: old cleared")
t.ok(not said(), "old only: nothing said")
-- the next login: the game wrote the new name only
local keep = KoboldsCandleDB
NS = boot(keep, nil)
t.ok(KoboldsCandleDB == keep and KoboldsCandleDB.goals["Me-R"][1] == 10, "old only: the next login finds it and does nothing")

-- 2. new only: untouched
NS = boot({ v = 1, settings = { size = 5 } }, nil)
t.eq(KoboldsCandleDB.settings.size, 5, "new only: kept")
t.ok(KeboldsCandleDB == nil and not said(), "new only: nothing else")

-- 3. both hold data: the new kept, the old untouched, said once
local old = { v = 1, settings = { size = 1 } }
NS = boot({ v = 1, settings = { size = 2 } }, old)
t.eq(KoboldsCandleDB.settings.size, 2, "both: the new one is used")
t.ok(KeboldsCandleDB == old and old.settings.size == 1, "both: the old one untouched")
t.ok(said(), "both: said in chat")
local n = 0
for _, line in ipairs(client.chat or {}) do if tostring(line):find("both the old name", 1, true) then n = n + 1 end end
t.ok(n <= 1, "both: said once")

-- 4. new made before the load with only shapes (NS.saved() before ADDON_LOADED) + old full: moved into it
client.install()
KoboldsCandleDB, KeboldsCandleDB = nil, { v = 1, goals = { ["A-B"] = { 7 } } }
client.load(dir, { "Core.lua" }, "SomeOtherAddon")         -- Core.lua loaded, its own ADDON_LOADED not yet fired
NS = KoboldsCandleNS
local early = NS.saved()                                   -- a table with only shapes, made before the load
t.ok(NS.loaded ~= true and type(early) == "table" and type(early.collect) == "table", "an early table with shapes")
client.fire("ADDON_LOADED", "KoboldsCandle")
t.ok(NS.loaded == true and NS.failed == false, "new empty shapes + old full: started cleanly")
t.ok(type(KoboldsCandleDB) == "table" and KoboldsCandleDB.goals["A-B"] and KoboldsCandleDB.goals["A-B"][1] == 7,
  "new empty shapes + old full: the old data is there")
t.ok(KeboldsCandleDB == nil, "new empty shapes + old full: old cleared")
t.ok(KoboldsCandleDB == early, "new empty shapes + old full: the same table object kept")
t.ok(type(KoboldsCandleDB.collect.quests) == "table", "new empty shapes + old full: shapes ensured again")
t.ok(not said(), "new empty shapes + old full: nothing said")

-- 5. neither: a fresh table, nothing said
NS = boot(nil, nil)
t.ok(type(KoboldsCandleDB) == "table" and KeboldsCandleDB == nil and not said(), "neither: fresh start, nothing said")

-- the function alone, the cases the boot cannot make
local env = { KeboldsCandleDB = { a = 1 }, KoboldsCandleDB = setmetatable({}, { __newindex = function() error("no") end }) }
t.eq(NS.carryOver(env), "failed", "a failed move is reported")
t.ok(env.KeboldsCandleDB and env.KeboldsCandleDB.a == 1, "a failed move keeps the old")
env = { KeboldsCandleDB = { v = 1, collect = {} } }
t.eq(NS.carryOver(env), "nothing", "an old table with shapes only is nothing to move")

-- the .toc declares both names
local fh = assert(io.open(dir .. "/KoboldsCandle.toc", "rb"))
local toc = fh:read("*a"); fh:close()
t.ok(toc:find("## SavedVariables: KoboldsCandleDB, KeboldsCandleDB", 1, true) ~= nil, ".toc declares both names")

t.done("moved_mock")
