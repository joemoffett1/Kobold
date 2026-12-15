-- Tips.lua / TipIndex.lua on the REAL shipped data (wave B, 2026-11-20): two sessions in game added no line over
-- 3,624 tooltips. This loads the whole .toc as the game would, holds 25 real Horde quests with item, kill and object
-- objectives (the game's objective lines made from the data, nothing collected yet), and requires every item and
-- creature id of the index to give a line, every object to give one by its name, and the status to say so.
-- needs: kobold-db
--   luajit tests/lua/tips_real_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.install()
_G.Enum = _G.Enum or {}
_G.Enum.TooltipDataType = { Item = 0, Unit = 2, Object = 33, Quest = 23 }
local posts = {}
_G.TooltipDataProcessor = { AddTooltipPostCall = function(typ, fn) posts[typ] = posts[typ] or {} table.insert(posts[typ], fn) end }
client.load(dir, files)
local NS = _G.KoboldsCandleNS
local DB = NS.DB
ok(type(DB) == "table" and type(DB.questIds) == "function", "the real data is loaded")

-- 25 Horde quests, the first by id whose first objective is an item, a creature or an object, with a few of each
local GAME_TYPE = { item = "item", npc = "monster", object = "object" }
local picked, per = {}, { item = 0, npc = 0, object = 0 }
for _, id in ipairs(DB.questIds()) do
  local q = DB.quest(id, "H")
  local o1 = q and type(q.objectives) == "table" and q.objectives[1] or nil
  local k = type(o1) == "table" and o1.kind or nil
  if k and GAME_TYPE[k] and per[k] < 10 and #picked < 25 then
    per[k] = per[k] + 1
    picked[#picked + 1] = q
  end
end
ok(#picked == 25 and per.object > 0, "25 real quests picked (" .. per.item .. " item, " .. per.npc .. " kill, " .. per.object .. " object)")
S.log = {}
for _, q in ipairs(picked) do
  S.log[#S.log + 1] = { id = q.id, title = q.name, level = tonumber(q.level) or 10 }
  local objs = {}
  for _, o in ipairs(q.objectives) do
    local rec = (o.kind == "item" and DB.item(o.id)) or (o.kind == "npc" and DB.npc(o.id)) or (o.kind == "object" and DB.object(o.id)) or nil
    local nm = rec and rec.name or "Something"
    local n = tonumber(o.n) or 1
    local text = o.kind == "npc" and (nm .. " slain: 0/" .. n) or (nm .. ": 0/" .. n)
    objs[#objs + 1] = { text = text, type = GAME_TYPE[o.kind] or "event", numFulfilled = 0, numRequired = n, finished = false }
  end
  S.quests[q.id] = { title = q.name, level = tonumber(q.level) or 10, objectives = objs }
end
client.login()
client.tick(1)

local Tips, TI = NS.Tips, NS.TipIndex
eq(Tips.reg.Item, "registered", "the item post call registered")
local idx = Tips.index()
ok(type(idx) == "table" and idx.quests == 25, "the index holds the 25 quests (" .. tostring(idx and idx.quests) .. ")")

local mt = { __index = function(_, k)
  if k == "AddLine" then return function(self, x) self.lines[#self.lines + 1] = x end end
  if k == "NumLines" then return function(self) return #self.lines end end
  if k == "GetName" then return function() return "GameTooltip" end end
  return function() end
end }
local function show(typ, data)
  local tip = setmetatable({ lines = {} }, mt)
  rawset(_G, "GameTooltip", tip)
  for _, fn in ipairs(posts[typ] or {}) do fn(tip, data) end
  return tip.lines
end

local nItems, hitItems, nNpcs, hitNpcs = 0, 0, 0, 0
for id in pairs(idx.item) do
  nItems = nItems + 1
  local lines = show(0, { type = 0, id = id })
  if #lines > 0 then hitItems = hitItems + 1 end
end
for id in pairs(idx.npc) do
  nNpcs = nNpcs + 1
  if #show(2, { type = 2, guid = client.guid("Creature", id) }) > 0 then hitNpcs = hitNpcs + 1 end
end
ok(nItems > 5, "the index has items (" .. nItems .. ")")
eq(hitItems, nItems, "every item of the index gives a line on the real data")
ok(nNpcs > 5, "the index has creatures (" .. nNpcs .. ")")
eq(hitNpcs, nNpcs, "every creature of the index gives a line on the real data")
local nNames, hitNames = 0, 0
for _, ids in pairs(idx.objectNames) do
  nNames = nNames + 1
  local nm = DB.object(ids[1]).name
  if #show(33, { type = 33, lines = { { leftText = nm } } }) > 0 then hitNames = hitNames + 1 end
end
ok(nNames > 0, "the index has objects by name (" .. nNames .. ")")
eq(hitNames, nNames, "every needed object gives a line by its name on the real data")

-- the status lines (the word /candle tips status was removed by M1-055; Tips.status stays)
local all = table.concat(_G.KoboldsCandleNS.Tips.status(), "\n")
ok(all:find("held quests: 25 (25 active", 1, true) ~= nil, "status: the held quests by state")
ok(all:find("try these items: %d+ %a") ~= nil, "status: real items to hover, with names")
ok(all:find("try these creatures: %d+ %a") ~= nil, "status: real creatures to hover, with names")
ok(all:find("nothing left 0 [ready 0, done 0]", 1, true) ~= nil, "status: nothing finished")
t.done("tips_real_mock")
