-- Every Kobold DB part Candle names as optional (ticket M1-033): the .toc's `## OptionalDeps:` names the map, item,
-- crafting, drop and text parts; with ALL of them installed, the whole addon still loads in .toc order on the shared
-- stand-in client, logs in, opens its window and catches no error. The other side (a part absent) is every other
-- test: they load KoboldDB, KoboldDB_Quests and at most KoboldDB_Maps (nomaps_mock: not even that). Here each optional
-- part is also loaded alone over the core, so any one of them may be missing without the others failing to load.
--   luajit tests/lua/parts_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq
local kdb = client.kdb

local files, optional = {}, {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  local o = line:match("^##%s*OptionalDeps:%s*(.-)%s*$")
  if o then for name in o:gmatch("[^,%s]+") do optional[#optional + 1] = name end end
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
eq(table.concat(optional, ", "),
  "KoboldDB_Maps, KoboldDB_Items, KoboldDB_Crafts, KoboldDB_World, KoboldDB_Text, KoboldDB_Compendium",
  "the .toc names the six optional parts (the Compendium part since M1-053)")

-- the part's name in KoboldDB.parts (its reader registers it)
local REG = { KoboldDB_Maps = "Maps", KoboldDB_Items = "Items", KoboldDB_Crafts = "Crafts", KoboldDB_World = "World",
  KoboldDB_Text = "Text", KoboldDB_Compendium = "Compendium" }

local function present(part)
  local f = io.open(kdb.dir .. "/" .. part .. "/" .. part .. ".toc", "r")
  if f then f:close() end
  return f ~= nil
end
for _, part in ipairs(optional) do
  ok(present(part), part .. " is built beside this repo (kobold-db/" .. part .. ")")
end

-- each optional part alone over the core and the quests: it loads and registers, the others stay absent
local saved = kdb.OPTIONAL
for _, part in ipairs(optional) do
  kdb.OPTIONAL = { part }
  local okData, why = kdb.load(true)
  ok(okData, part .. " loads alone over KoboldDB and KoboldDB_Quests: " .. tostring(why))
  local K = _G.KoboldDB
  local others = 0
  for _, p in ipairs(optional) do if p ~= part and K and K.part(REG[p]) then others = others + 1 end end
  ok(K and type(K.part(REG[part])) == "table" and others == 0, part .. " registers " .. REG[part] .. " and nothing else")
end

-- the whole addon over every part
kdb.OPTIONAL = optional
local okData, whyData = kdb.load(true)
if not ok(okData, "every part loads: " .. tostring(whyData)) then
  kdb.OPTIONAL = saved
  t.done("parts_mock")
  return
end
local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order with every part installed: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
ok(NS and NS.DB and NS.DB.source == "KoboldDB", "Candle finds the core and the quests (" .. tostring(NS and NS.DB and NS.DB.source) .. ")")
for _, part in ipairs(optional) do
  ok(type(_G.KoboldDB.part(REG[part])) == "table", REG[part] .. " is registered beside Candle")
end
ok(type(_G.KoboldDB.item(2589)) == "table", "the item part answers for Linen Cloth (2589): its data really loaded")
ok(NS.WikiData.hidden("creature", 11502) == true and NS.WikiData.hidden("creature", 10184) == false,
  "the Compendium part answers through WikiData.hidden: Ragnaros 11502 left out, Onyxia 10184 not")
NS.Window.toggle(true)
client.run(0.2)
ok(NS.Window.frame() ~= nil and NS.Window.frame():IsShown() == true, "the window opens")
NS.Window.toggle(false)
client.run(0.1)
kdb.OPTIONAL = saved

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("parts_mock")
