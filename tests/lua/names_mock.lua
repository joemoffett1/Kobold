-- Names.lua (names in the client's language, the fold, the match) and Skin.lua's font block (wave C, LANG;
-- notes/names.md) against the shared stand-in client and the real shipped data.
-- Pins: on enUS (and deDE, and no locale) Skin.font makes EXACTLY the calls the font block made before wave C (a copy
-- of that code below is the reference) and reads no game font object; on ruRU / koKR / zhCN / zhTW each role takes the
-- file of its game font object at the role's size, symbol roles keep Candle's face, the fall backs go globals, then
-- the client's font, then ours; Names gives the client's name when a call answers it now, else the data's, with the
-- source; a second paint makes no game call; item loads are asked once and the cache drops on the arrival event;
-- the fold and the match, table driven, a Russian and a German name among them; /candle lang runs.
-- Every client value here is made up (Russian names included); none is a Forever reading.
--   luajit tests/lua/names_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local FILES = { "DB.lua", "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Graph.lua", "Model.lua",
  "Where.lua", "Now.lua", "Query.lua", "View.lua", "Marks.lua", "Game.lua", "Goals.lua", "Counts.lua", "Collect.lua",
  "TipIndex.lua", "Names.lua", "Skin.lua" }

local G = _G
client.install()
for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do client.events[e] = true end
client.load(dir, FILES)
client.login()
local NS = G.KoboldsCandleNS
local N, Skin = NS.Names, NS.Skin
ok(type(N) == "table" and type(Skin) == "table", "Names and Skin are loaded")

-- ============================================================== fonts
-- A font string that records every call made on it; mode "ok" | "refuse" (SetFont answers false) | "raise" | "nofont"
-- (SetFont answers nothing and GetFont nil afterwards).
local function fontString(mode, log)
  local fs = { f = nil }
  function fs.SetFont(self, file, size, flags)
    log[#log + 1] = ("SetFont %s %s %s"):format(tostring(file), tostring(size), tostring(flags))
    if mode == "raise" then error("no such font") end
    if mode == "refuse" then return false end
    if mode == "nofont" then return nil end
    self.f, self.s, self.fl = file, size, flags
    return true
  end
  function fs.GetFont(self)
    log[#log + 1] = "GetFont"
    return self.f, self.s, self.fl
  end
  return fs
end

-- game font objects and globals the client may define; reads are counted
local objReads = 0
local function fontObject(file)
  return { GetFont = function() objReads = objReads + 1 return file, 12, "" end }
end
local OBJECTS = { "GameFontNormal", "GameFontHighlight", "SystemFont_Shadow_Med1", "GameFontNormalLarge", "QuestTitleFont",
  "QuestFont", "ChatFontNormal" }
local localeCalls = 0
local function world(locale, objs, std, unit)
  for _, n in ipairs(OBJECTS) do G[n] = nil end
  for n, f in pairs(objs or {}) do G[n] = fontObject(f) end
  G.STANDARD_TEXT_FONT, G.UNIT_NAME_FONT = std, unit
  if locale == false then G.GetLocale = nil
  else G.GetLocale = function() localeCalls = localeCalls + 1 return locale end end
  objReads, localeCalls = 0, 0
  Skin.reset()
end

-- The font block as it was before wave C (Skin.lua, 2026-11-20), state of its own: the reference for enUS.
local function oldBlock()
  local FB = { "GameFontNormal", "GameFontHighlight", "SystemFont_Shadow_Med1" }
  local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true, ptBR = true,
    ptPT = true }
  local clientFont, latin = nil, nil
  local function cf()
    if clientFont ~= nil then return clientFont or nil end
    clientFont = false
    local s = rawget(G, "STANDARD_TEXT_FONT")
    if type(s) == "string" and s ~= "" then clientFont = s return s end
    for _, name in ipairs(FB) do
      local o = rawget(G, name)
      if type(o) == "table" and type(o.GetFont) == "function" then
        local okF, file = pcall(o.GetFont, o)
        if okF and type(file) == "string" and file ~= "" then clientFont = file return file end
      end
    end
    return nil
  end
  local function setFont(fs, file, sz, flags)
    local okS, ret = pcall(fs.SetFont, fs, file, sz, flags)
    if not okS or ret == false then return false end
    if type(fs.GetFont) == "function" then
      local okG, got = pcall(fs.GetFont, fs)
      if okG and got == nil then return false end
    end
    return true
  end
  local function isLatin()
    if latin ~= nil then return latin end
    latin = true
    local fn = rawget(G, "GetLocale")
    local loc
    if type(fn) == "function" then
      local okL, v = pcall(fn)
      if okL and type(v) == "string" and v ~= "" then loc = v end
    end
    if loc and not LATIN[loc] then latin = false end
    return latin
  end
  return function(fs, role, size)
    local f = Skin.FACES[role] or Skin.FACES.body
    local file, sz, flags = f[1], size or f[2], f[3] or ""
    if type(fs) ~= "table" or type(fs.SetFont) ~= "function" then return false end
    if not isLatin() then
      local own = cf()
      if own and setFont(fs, own, sz, flags) then return true end
    end
    local took = setFont(fs, file, sz, flags)
    if not took then
      local other = cf()
      if other and other ~= file then setFont(fs, other, sz, flags) end
    end
    return took
  end
end

local CYR = "Fonts\\FRIZQT___CYR.TTF"
local ROLES = {}
for _, r in ipairs(Skin.FONT_ROLES) do ROLES[#ROLES + 1] = r end
ROLES[#ROLES + 1] = "no such role"
eq(#Skin.FONT_ROLES, 24, "the status lists every role of Skin.FACES")
do
  local n = 0
  for _ in pairs(Skin.FACES) do n = n + 1 end
  eq(n, #Skin.FONT_ROLES, "Skin.FACES has exactly the listed roles")
end

-- enUS, deDE and no locale: the same calls as before, for every role, size and kind of font string
for _, loc in ipairs({ "enUS", "deDE", false }) do
  for _, objs in ipairs({ {}, { GameFontNormal = CYR, ChatFontNormal = CYR } }) do
    for _, std in ipairs({ false, "Fonts\\ARIALN.TTF" }) do
      for _, mode in ipairs({ "ok", "refuse", "raise", "nofont" }) do
        local label = ("%s, %s objects, std %s, %s"):format(tostring(loc), next(objs) and "with" or "no",
          tostring(std), mode)
        local same, firstBad = true, nil
        world(loc, objs, std or nil, nil)
        local old = oldBlock()
        local newReads = 0
        for _, role in ipairs(ROLES) do
          for _, size in ipairs({ false, 9 }) do
            local a, b = {}, {}
            local ra = old(fontString(mode, a), role, size or nil)
            local mid = objReads
            local rb = Skin.font(fontString(mode, b), role, size or nil)
            newReads = newReads + (objReads - mid)
            if ra ~= rb or table.concat(a, "|") ~= table.concat(b, "|") then
              same = false
              firstBad = firstBad or (role .. ": " .. table.concat(a, "|") .. " vs " .. table.concat(b, "|"))
            end
          end
        end
        ok(same, label .. ": the same calls as before wave C (" .. tostring(firstBad) .. ")")
        if mode == "ok" then eq(newReads, 0, label .. ": no game font object read") end
      end
    end
  end
end
-- GetLocale once, whatever is drawn
world("enUS", {}, nil, nil)
for _, role in ipairs(ROLES) do Skin.font(fontString("ok", {}), role) end
eq(localeCalls, 1, "enUS: GetLocale is read once")
do
  local log = {}
  local fs = fontString("ok", log)
  Skin.font(fs, "title")
  eq(fs.f, "Fonts\\FRIZQT__.TTF", "enUS: title keeps Friz Quadrata")
  eq(fs.s, 17, "at 17")
end

-- the script locales: each role takes its object's file at the role's size and flags
local OBJ_FILE = { GameFontNormalLarge = "L.TTF", GameFontNormal = "N.TTF", GameFontHighlight = "H.TTF",
  QuestTitleFont = "QT.TTF", QuestFont = "Q.TTF", ChatFontNormal = "C.TTF" }
for _, loc in ipairs({ "ruRU", "koKR", "zhCN", "zhTW" }) do
  world(loc, OBJ_FILE, "STD.TTF", "UNIT.TTF")
  for _, role in ipairs(Skin.FONT_ROLES) do
    local fs = fontString("ok", {})
    Skin.font(fs, role)
    local face = Skin.FACES[role]
    local want
    if Skin.SYMBOL_ROLES[role] then want = face[1]
    elseif Skin.FALLBACK_FONT_OBJECTS_FOR[role] then want = OBJ_FILE[Skin.FALLBACK_FONT_OBJECTS_FOR[role]]
    else want = "UNIT.TTF" end
    eq(fs.f, want, loc .. ": " .. role .. "'s file")
    eq(fs.s, face[2], loc .. ": " .. role .. " keeps its size")
    eq(fs.fl, face[3] or "", loc .. ": " .. role .. " keeps its flags")
  end
  local fs = fontString("ok", {})
  Skin.font(fs, "line", 9)
  ok(fs.f == "C.TTF" and fs.s == 9, loc .. ": a size given is kept")
  eq(objReads, 6, loc .. ": each object read once (" .. objReads .. ")")
  local lines = Skin.fontStatus()
  ok(lines[1]:find(loc, 1, true) and lines[1]:find(Skin.SCRIPT_LOCALES[loc], 1, true), loc .. ": the status names the locale and script")
  eq(#lines, 1 + #Skin.FONT_ROLES, loc .. ": one status line per role")
  ok(lines[2]:find("GameFontNormalLarge:GetFont()", 1, true) ~= nil, loc .. ": the status says which object (" .. lines[2] .. ")")
end
-- fall backs: no object -> STANDARD_TEXT_FONT; name -> UNIT_NAME_FONT; nothing -> the old object list -> our face
world("ruRU", {}, "STD.TTF", "UNIT.TTF")
do
  local a, b = fontString("ok", {}), fontString("ok", {})
  Skin.font(a, "body"); Skin.font(b, "name")
  eq(a.f, "STD.TTF", "ruRU, no object: STANDARD_TEXT_FONT")
  eq(b.f, "UNIT.TTF", "ruRU, name: UNIT_NAME_FONT")
end
world("ruRU", {}, nil, "UNIT.TTF")
do
  local a = fontString("ok", {})
  Skin.font(a, "body")
  eq(a.f, "UNIT.TTF", "ruRU, no object, no STANDARD_TEXT_FONT: UNIT_NAME_FONT")
end
world("ruRU", { SystemFont_Shadow_Med1 = "SYS.TTF" }, nil, nil)
do
  local a = fontString("ok", {})
  Skin.font(a, "body")
  eq(a.f, "SYS.TTF", "ruRU, only an old fall back object: its file")
end
world("ruRU", {}, nil, nil)
do
  local a = fontString("ok", {})
  ok(Skin.font(a, "body") == true and a.f == "Fonts\\FRIZQT__.TTF", "ruRU, the client gives nothing: Candle's face")
  local b = fontString("refuse", {})
  ok(Skin.font(b, "body") == false, "a refused face still answers false")
  local lines = Skin.fontStatus()
  ok(lines[5]:find("body", 1, true) ~= nil, "status lists body")
end
world("ruRU", { ChatFontNormal = "C.TTF" }, nil, nil)
do  -- the object's file refused by SetFont: the face is tried next (as before)
  local log = {}
  local fs = fontString("refuse", log)
  Skin.font(fs, "line")
  ok(log[1] == "SetFont C.TTF 12 " and log[2] == "SetFont Fonts\\ARIALN.TTF 12 ", "refused object file, then the face (" .. table.concat(log, "|") .. ")")
end
-- the status on enUS names Candle's faces; every role has a line
world("enUS", OBJ_FILE, "STD.TTF", nil)
do
  Skin.font(fontString("ok", {}), "title")
  local lines = Skin.fontStatus()
  ok(lines[1]:find("enUS", 1, true) and lines[1]:find("Candle's own faces", 1, true), "enUS status: Candle's own faces")
  ok(lines[2]:find("title: Fonts\\FRIZQT__.TTF 17", 1, true) ~= nil, "enUS status: title drawn (" .. lines[2] .. ")")
  ok(lines[3]:find("not drawn yet", 1, true) ~= nil, "enUS status: zone not drawn yet")
  eq(objReads, 0, "enUS status reads no object")
end
world(false, {}, nil, nil)
ok(Skin.fontStatus()[1]:find("not read", 1, true) ~= nil, "no locale: the status says so")
world("enUS", {}, nil, nil)

-- ============================================================== names
local S = client.state
local items = {}        -- id -> name the client has loaded
local loadAsked = {}
local calls = { name = 0, info = 0, load = 0, title = 0, map = 0 }
G.C_Item = {
  GetItemNameByID = function(id) calls.name = calls.name + 1 return items[id] end,
  GetItemInfo = function(id) calls.info = calls.info + 1 return items[id] end,
  RequestLoadItemDataByID = function(id) calls.load = calls.load + 1 loadAsked[id] = (loadAsked[id] or 0) + 1 end,
}
local title0 = G.C_QuestLog.GetTitleForQuestID
G.C_QuestLog.GetTitleForQuestID = function(id) calls.title = calls.title + 1 return title0(id) end
local map0 = G.C_Map.GetMapInfo
G.C_Map.GetMapInfo = function(id) calls.map = calls.map + 1 return map0(id) end
local function total() return calls.name + calls.info + calls.load + calls.title + calls.map end
local clock = 100
G.GetTime = function() return clock end

-- enUS: the client's names equal the data's
N.reset()
items[2589] = "Linen Cloth"
local n, src = N.item(2589)
ok(n == "Linen Cloth" and src == "data", "enUS item: the data's name, source data (" .. tostring(n) .. ", " .. tostring(src) .. ")")
n, src = N.quest(788, "H")
ok(n == "Cutting Teeth" and src == "data", "enUS quest: data (" .. tostring(n) .. ", " .. tostring(src) .. ")")
n, src = N.zone("m1411")
ok(n == "Durotar" and src == "data", "enUS zone: data (" .. tostring(src) .. ")")
n, src = N.npc(3143)
ok(n == "Gornek" and src == "data", "npc: the data's")
n, src = N.object(1617)
ok(n == "Silverleaf" and src == "data", "object: the data's")
local a1, a2 = N.both("item", 2589)
ok(a1 == "Linen Cloth" and a2 == nil, "both: one name when they agree")
ok(N.item(nil) == nil and N.quest("x") == nil and N.zone(nil) == nil, "bad ids: nil")
ok(N.quest(99999999) == nil, "a quest nobody knows: nil")

-- a paint: every quest of a zone, its givers' items and the zone, twice; the second pass makes no game call
do
  local ids = {}
  local qids = NS.DB.questIds()
  for i = 1, 300 do ids[i] = qids[i] end
  local itemIds = { 2589, 2592, 4306, 2770, 2771, 2772, 765, 2447 }
  local function paint()
    for _, id in ipairs(ids) do N.quest(id, "H") end
    for _, id in ipairs(itemIds) do N.item(id) end
    for _, z in ipairs({ "m1411", "m1413", "m1454", "m1429" }) do N.zone(z) end
  end
  paint()
  local first = total()
  paint()
  eq(total(), first, "enUS: a second paint makes no game call (" .. (total() - first) .. ")")
  ok(first <= 300 + 8 * 3 + 4, "the first paint asks each id at most once per call (" .. first .. ")")
  eq(calls.load, 7, "items the client has not loaded are asked to load once each")
  paint()
  eq(calls.load, 7, "and never asked again")
end

-- ruRU: the client's names
N.reset()
S.quests[788].title = "Острые зубы"
S.maps[1411].name = "Дуротар"
items[2589] = "Льняная ткань"
items[2592] = nil
n, src = N.item(2589)
ok(n == "Льняная ткань" and src == "client", "ruRU item: the client's name, source client")
a1, a2 = N.both("item", 2589)
ok(a1 == "Льняная ткань" and a2 == "Linen Cloth", "both: the client's and the data's")
n, src = N.quest(788, "H")
ok(n == "Острые зубы" and src == "client", "ruRU quest: the client's title")
n, src = N.zone("m1411")
-- Game.mapInfo caches map names for the session (it named Durotar before): the zone keeps the first answer
ok(n == "Durotar" or n == "Дуротар", "zone: Game.mapInfo's cached answer (" .. tostring(n) .. ")")
ok(select(1, N.questTagged(788, { side = "H" })):find("Острые зубы", 1, true) == 1, "questTagged uses the client's title")

-- an item the client loads later: the data's name, one load, then the client's on the arrival event
local told = {}
N.onChange(function(kind, id) told[#told + 1] = kind .. ":" .. id end)
local before = calls.load
n, src = N.item(2592)
ok(n == "Wool Cloth" and src == "data", "not loaded: the data's name meanwhile (" .. tostring(n) .. ")")
eq(calls.load, before + 1, "and the client is asked to load it")
local c0 = total()
N.item(2592)
eq(total(), c0, "asked again before it arrived: no call")
items[2592] = "Шерстяная ткань"
client.fire("GET_ITEM_INFO_RECEIVED", 2592, true)
eq(told[#told], "item:2592", "the arrival is told to listeners")
n, src = N.item(2592)
ok(n == "Шерстяная ткань" and src == "client", "after the event: the client's name")
client.fire("GET_ITEM_INFO_RECEIVED", 4242, true)
ok(told[#told] ~= "item:4242", "an item nobody asked for is not told")
-- noLoad
before = calls.load
n = N.item(2593, { noLoad = true })
eq(calls.load, before, "noLoad: never asked to load")
-- the load budget
clock = clock + 1
before = calls.load
for id = 50001, 50040 do N.item(id) end
eq(calls.load - before, N.LOAD_PER_SECOND, "at most LOAD_PER_SECOND loads a second")
eq(N.stats().loads.skipped, 10, "the rest put off")
clock = clock + 1.5
for id = 50001, 50040 do N.item(id) end
eq(calls.load - before, 40, "a second later the rest are asked")

-- review F5: the budget covers EVERY call that can start a query (the reads too, not only the load request)
clock = clock + 1
do
  local r0 = calls.name + calls.info
  for id = 51001, 51040 do N.item(id) end
  eq(calls.name + calls.info - r0, 2 * N.LOAD_PER_SECOND, "F5: the reads of ids not loaded stay inside the budget (30 ids, 2 reads each)")
end
-- review F5: noLoad makes no call that can start a query (no cache check on this client: the data's name)
do
  clock = clock + 2
  local t0 = total()
  local nm, sr = N.item(2594, { noLoad = true })
  eq(total(), t0, "F5: noLoad without a cache check: no game call at all")
  ok(nm == "Red Linen Shirt" or sr == "data" or nm == nil, "noLoad: the data's name (" .. tostring(nm) .. ")")
  N.item(2594, { noLoad = true })
  eq(total(), t0, "noLoad again: still no call")
  -- review F9: an id first seen with noLoad is still asked by a later plain call
  local l0 = calls.load
  N.item(2594)
  eq(calls.load, l0 + 1, "F9: a plain call after noLoad asks the load")
  -- a client with the cache check: noLoad reads the name only when the client says the item is loaded
  local checks = 0
  G.C_Item.IsItemDataCachedByID = function(id) checks = checks + 1 return items[id] ~= nil end
  items[2595] = "Тест"
  local t1 = calls.name + calls.info
  nm, sr = N.item(2595, { noLoad = true })
  ok(nm == "Тест" and sr == "client", "noLoad with the cache check: a loaded item gives the client's name")
  ok(calls.name + calls.info >= t1 + 1 and calls.load == l0 + 1, "read from the cache, no load asked")
  local t2 = calls.name + calls.info + calls.load
  N.item(2596, { noLoad = true })
  eq(calls.name + calls.info + calls.load, t2, "noLoad, the check says not loaded: no read, no load")
  eq(checks, 2, "one cache check per id")
  G.C_Item.IsItemDataCachedByID = nil
end
-- review F4: a load that FAILED marks the id; nothing more is asked and nobody is told
do
  local l0 = calls.load
  local nT = #told
  local nm = N.item(4306)
  eq(calls.load, l0 + 1, "F4: item 4306 not loaded: asked once")
  client.fire("ITEM_DATA_LOAD_RESULT", 4306, false)
  eq(#told, nT, "F4: a failed load is not told")
  eq(N.item(4306), nm, "F4: the data's name stays")
  N.forget("item", 4306)
  local t0 = total()
  eq(N.item(4306), nm, "and after forget, still the data's name")
  eq(total(), t0, "F4: an item the client cannot load is not asked again this session")
  client.fire("GET_ITEM_INFO_RECEIVED", 4306, false)
  eq(#told, nT, "a second failure: still nobody told")
  eq(N.stats().loads.cannot, 1, "counted once as not loadable")
  -- told only when the name changed: the same arrival five times for 2592 (named before) tells nobody
  local n2 = 0
  for _, t in ipairs(told) do if t == "item:2592" then n2 = n2 + 1 end end
  for _ = 1, 5 do client.fire("GET_ITEM_INFO_RECEIVED", 2592, true) end
  local n3 = 0
  for _, t in ipairs(told) do if t == "item:2592" then n3 = n3 + 1 end end
  eq(n3, n2, "an arrival with the same name tells nobody (no storm for one id)")
  -- the success value unknown (nil): read again, told once when the name really changed
  N.item(2770)
  items[2770] = "Медная руда"
  client.fire("ITEM_DATA_LOAD_RESULT", 2770)
  client.fire("GET_ITEM_INFO_RECEIVED", 2770, true)
  local n4 = 0
  for _, t in ipairs(told) do if t == "item:2770" then n4 = n4 + 1 end end
  eq(n4, 1, "two arrival events for one changed name: told once")
  eq(N.item(2770), "Медная руда", "and the new name is answered")
end
-- review F9: forget takes a number or a string for every kind
do
  N.zone(12345)
  ok(N.forget("zone", 12345) == true, "F9: forget(\"zone\", <number>) finds the entry")
  N.item(2589)
  ok(N.forget("item", "2589") == true, "forget(\"item\", <string>) too")
end
-- a quest's data arriving drops its name
S.quests[789] = nil
n, src = N.quest(789, "A")
eq(src, "data", "quest 789: no client title yet")
S.quests[789] = { title = "Сила крови" }
client.fire("QUEST_DATA_LOAD_RESULT", 789, true)
n, src = N.quest(789, "A")
ok(n == "Сила крови" and src == "client", "after QUEST_DATA_LOAD_RESULT: the client's title")
eq(told[#told], "quest:789", "and told")
-- an NPC the game showed: the collector's saved name
NS.saved().collect.npcs["n:3143"] = "Горнек;1411;0.42;0.69;Долина Испытаний"
N.forget("npc", 3143)
n, src = N.npc(3143)
ok(n == "Горнек" and src == "client", "npc seen in game: its saved name")
NS.saved().collect.npcs["o:1617"] = "Сребролист;1411;0.5;0.5;"
N.forget("object")
n, src = N.object(1617)
ok(n == "Сребролист" and src == "client", "object seen in game: its saved name")
eq(N.stats().events["Collect.onChange"], true, "Names listens to the collector")
eq(N.stats().events.GET_ITEM_INFO_RECEIVED, true, "and to GET_ITEM_INFO_RECEIVED")
-- the client lacks every call: the data's names, no error
do
  local saveI, saveQ, saveM = G.C_Item, G.C_QuestLog, G.C_Map
  G.C_Item, G.C_QuestLog = nil, nil
  N.reset()
  n, src = N.item(2589)
  ok(n == "Linen Cloth" and src == "data", "no C_Item: the data's name")
  n, src = N.quest(788, "H")
  ok(n == "Cutting Teeth" and src == "data", "no C_QuestLog: the data's title")
  G.C_Item, G.C_QuestLog, G.C_Map = saveI, saveQ, saveM
end

-- ============================================================== the fold
local TI = NS.TipIndex
local FOLD = {
  { "Linen Cloth", "linen cloth" },
  { "  Kill   the  Boar  ", "kill the boar" },
  { "|cffffd100Gornek|r", "gornek" },
  { "|cnNORMAL_FONT_COLOR:Thrall|r", "thrall" },
  { "|Hitem:2589::|h[Linen Cloth]|h", "[linen cloth]" },
  { "A || B", "a | b" },
  { "|TInterface\\Icons\\X:0|tCandle", "candle" },
  { "Non\194\160breaking", "non breaking" },
  { "Größe Über Straße", "grosse uber strasse" },
  { "Hügel ÄÖÜ äöü", "hugel aou aou" },
  { "Œuvre Élan Ça", "oeuvre elan ca" },
  { "Дуротар", "дуротар" },
  { "ЁЛКА ёлка", "елка елка" },
  { "ЩИТ Ѐ", "щит ѐ" },
  { "Kobold\226\128\153s", "kobold's" },
  { "듀로타", "듀로타" },
  { "杜隆塔尔", "杜隆塔尔" },
  { "", nil }, { "   ", nil },
}
for _, c in ipairs(FOLD) do eq(N.fold(c[1]), c[2], "fold " .. c[1]) end
eq(N.fold(nil), nil, "fold of nil")
eq(N.fold(12), nil, "fold of a number")
-- agrees with TipIndex.fold on ASCII
for _, s in ipairs({ "Linen Cloth", "  Kill   the  Boar  ", "|cffffd100Gornek|r", "|Hitem:2589::|h[Linen Cloth]|h",
  "A || B", "|TInterface\\Icons\\X:0|tCandle", "Non\194\160breaking", "|cnNORMAL_FONT_COLOR:Thrall|r", "MiXeD 123 !?" }) do
  eq(N.fold(s), TI.fold(s), "agrees with TipIndex.fold: " .. s)
end
eq(N.fold(N.fold("Größe Дуротар")), N.fold("Größe Дуротар"), "the fold is idempotent")

-- ============================================================== the match
local R = N.RANK
local MATCH = {
  { "boar", "Boar", R.exact },
  { "kill", "Kill the Boar", R.start },
  { "boar", "Kill the Boar", R.word },
  { "oar", "Kill the Boar", R.inside },
  { "wolf", "Kill the Boar", nil },
  { "", "Kill", nil },
  { "  ", "Kill", nil },
  { "дур", "Дуротар", R.start },
  { "ТАР", "Дуротар", R.inside },
  { "долина", "Долина Испытаний", R.start },
  { "испыт", "Долина Испытаний", R.word },
  { "елка", "Ёлка", R.exact },
  { "ёл", "Ёлка в лесу", R.start },
  { "uber", "Hügel über dem See", R.word },
  { "strasse", "Hauptstraße", R.inside },
  { "STRASSE", "Straße", R.exact },
  { "s", "Kobold's", R.word },
  { "gornek", "|cffffd100Gornek|r", R.exact },
  { "cloth", "Linen-Cloth", R.word },
  { "boar", "boarboar boar", R.start },
  { "oar", "xoar oar", R.word },
}
for _, c in ipairs(MATCH) do eq(N.match(c[1], c[2]), c[3], "match " .. c[1] .. " in " .. c[2]) end
eq(N.match(nil, "x"), nil, "match nil")
-- matchAny over both names (R16: a search matches the client's or the data's)
N.reset()
items[2589] = "Льняная ткань"
local r, which = N.matchAny("linen", "item", 2589)
ok(r == R.start and which == "data", "matchAny: the data's English name (" .. tostring(r) .. ", " .. tostring(which) .. ")")
r, which = N.matchAny("ткань", "item", 2589)
ok(r == R.word and which == "client", "matchAny: the client's name (" .. tostring(r) .. ", " .. tostring(which) .. ")")
ok(N.matchAny("wool", "item", 2589) == nil, "matchAny: neither")
local f1, f2 = N.folded("item", 2589)
ok(f1 == "льняная ткань" and f2 == "linen cloth", "folded: both names folded")

-- ============================================================== review F11: Skin.font keeps no table per call
do
  local fs = { SetFont = function() return true end, GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
  for _ = 1, 10 do Skin.font(fs, "body") end
  collectgarbage("collect")
  collectgarbage("stop")
  local k0 = collectgarbage("count")
  for _ = 1, 5000 do Skin.font(fs, "body") end
  local grown = collectgarbage("count") - k0
  collectgarbage("restart")
  ok(grown < 100, "F11: 5,000 Skin.font calls allocate under 100 KB (" .. string.format("%.1f", grown) .. " KB; with a table per call it was about 780)")
end

-- ============================================================== /candle lang: removed by M1-055
client.chat = {}
local ran, err = pcall(client.slash, "lang")
ok(ran, "/candle lang (gone) raises nothing: " .. tostring(err))
ok(client.said("locale: enUS") == nil, "/candle lang prints no status any more")
ok(Skin.fontStatus()[1] ~= nil and type(G.KoboldsCandleNS.Names.stats()) == "table", "the readers behind it stay (the tests use them)")
client.chat = {}
pcall(client.slash, "help")
ok(client.said("/candle lang") == nil, "the help no longer lists /candle lang")
local said = G.KoboldsCandleDB.collect.said
ok(not (type(said) == "table" and type(said.lang) == "table"), "nothing saved under collect.said.lang")

t.done("names_mock")
