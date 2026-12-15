-- tests/lua/where_mock.lua: where objectives are (PLAN.md M8 without pictures, 5c "Where", "Objective pins", "Pane")
-- on the REAL shipped data through the shared stand-in client.   luajit tests/lua/where_mock.lua KoboldsCandle
-- The Objectives rows of Model.questDetail for a kill quest, a collect quest with drops and a vendor, an object quest
-- and a quest with no data; folding and nearest first; /candle quest; a place's pin entry as ONE entry with its spots,
-- on Candle's map rows and the game's world map, saved and reloaded, removed whole; old single-spot pins; everything
-- without NS.Where. (Until 2026-11-18 these were read through the old window's quest pane, PaneQuest.lua, which
-- also drew a Pin on map button on each place and a Web action; both went with it.) Exits non-zero on a failure.
local dir = arg[1] or "KoboldsCandle"
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local realWrite = io.write

local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function files()           -- the .toc's files, in its order, as the game loads them
  local out = {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then out[#out + 1] = line end
  end
  f:close()
  return out
end
local function boot()
  client.load(dir, files())
  client.login()
  return KoboldsCandleNS
end
local function kinds(rows, k)
  local out = {}
  for _, r in ipairs(rows) do if r.kind == k then out[#out + 1] = r end end
  return out
end
-- the rows of the pane's Objectives section
local function section(rows, name)
  local out, on = {}, false
  for _, r in ipairs(rows) do
    if r.head then on = plain(r.left) == name
    elseif on then out[#out + 1] = r end
  end
  return out
end
local function copyEnv(e, extra)
  local o = {}
  for k, v in pairs(e) do o[k] = v end
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end

client.install()
local NS = boot()
-- The rows as the pane read them: Model.questDetail with the folds of this session (QP.unfold); each row's text
-- as `left`, a "tmore" row's click as `action`, a place's pin spec as `pin`; QP.pinSpots(spec) = the pin entry
-- (Where.pinEntry) added, or removed when it is there (what the pane's Pin on map / Unpin did).
local function makeQP()
  local QP = { unfold = {} }
  function QP.rows(id, e)
    local out = {}
    for _, r in ipairs(NS.Model.questDetail(id, e, { unfold = QP.unfold }) or {}) do
      local x = {}
      for k, v in pairs(r) do x[k] = v end
      x.left = tostring(r.text or "") .. (r.mark and (" " .. r.mark) or "")
      if r.kind == "tmore" then
        local key = r.fold
        x.action = function(button) if button ~= "RightButton" then QP.unfold[key] = (QP.unfold[key] ~= true) or nil end end
      end
      out[#out + 1] = x
    end
    return out
  end
  function QP.pinSpots(spec)
    local en = NS.Where.pinEntry(spec.source, spec.map, spec.quest, spec.text)
    return NS.Pins.add(en)
  end
  return QP
end
local W, DB, QP = NS.Where, NS.DB, makeQP()
t.ok(type(W) == "table" and type(NS.Model.questDetail) == "function" and type(NS.Pins) == "table", "Where, the Model and Pins load")
local env = NS.env()
local side = env.side

-- ---- find real quests of each kind (read from the data, not assumed) -----------------------------------------
local kill, collect, object, none, noSource
for _, id in ipairs(DB.questIds()) do
  local q = DB.quest(id, side)
  local ts = q and W.targets(q, side) or {}
  if not collect then
    for _, tg in ipairs(ts) do
      if tg.role == "objective" and tg.kind == "item" then
        local drop, vend = false, false
        for _, s in ipairs(tg.sources) do
          if s.how == "drop" and #s.places > 0 then drop = true end
          if s.how == "vendor" and #s.places > 0 then vend = true end
        end
        if drop and vend and #tg.sources <= 3 then collect = id end
      end
    end
  end
  if not object and #ts == 1 and ts[1].kind == "object" and #ts[1].sources[1].places > 0 then object = id end
  if not none and #q.objectives == 0 and not q.text and #q.needItems == 0 and not q.sourceItem then none = id end
  if not noSource and #ts == 1 and ts[1].role == "objective" and ts[1].kind == "item" and #ts[1].sources == 0 then noSource = id end
end
kill = 788    -- Cutting Teeth: the stand-in troll's first quest; read back below, not assumed
t.ok(collect and object and none and noSource, "real quests of each kind found: collect " .. tostring(collect) .. ", object "
  .. tostring(object) .. ", no data " .. tostring(none) .. ", item without source " .. tostring(noSource))

-- ---- the kill quest -----------------------------------------------------------------------------------------------
local q788 = DB.quest(kill, side)
local t788 = W.targets(q788, side)[1]
t.ok(t788 and t788.kind == "npc" and t788.sources[1].how == "kill", "788 asks to kill an NPC")
local boarPlace = t788 and t788.sources[1].places[1]
t.ok(boarPlace and boarPlace.map == 1411 and boarPlace.spots > 25, "its NPC has more than 25 spots in Durotar ("
  .. tostring(boarPlace and boarPlace.spots) .. ")")
local rows = QP.rows(kill, env)
local obj = section(rows, "Objectives")
local placeRow = kinds(obj, "tplace")[1]
t.ok(placeRow and plain(placeRow.left):find("Durotar: " .. boarPlace.spots .. " known spots", 1, true),
  "the pane: Durotar and the number of known spots: " .. tostring(placeRow and plain(placeRow.left)))
t.ok(placeRow and placeRow.here == true, "the zone you stand in is marked")
t.ok(placeRow and type(placeRow.pin) == "table" and placeRow.pin.map == 1411, "with a pin spec")
t.ok(#kinds(obj, "tsource") == 0, "an NPC objective is its own source: no source line")
local objLine = kinds(obj, "objective")
t.ok(#objLine >= 1 and plain(objLine[#objLine].left):find(t788.name, 1, true), "the objective line names the NPC")
local wantMark = q788.src.objectives == "classic"
t.ok((plain(placeRow.left):find("~", 1, true) ~= nil) == wantMark, "~ follows the objectives' origin (" .. tostring(q788.src.objectives) .. ")")

-- ---- the collect quest: drops and a vendor ----------------------------------------------------------------------
do
  local r = section(QP.rows(collect, env), "Objectives")
  local srcs = kinds(r, "tsource")
  local text = {}
  for _, s in ipairs(srcs) do text[#text + 1] = plain(s.left) end
  local all = table.concat(text, " | ")
  t.ok(all:find("Drops from", 1, true) and all:find("Sold by", 1, true), "collect " .. collect .. ": drops and a vendor: " .. all)
  t.ok(all:find("(level ", 1, true), "a drop shows the mob's level")
  local pl = kinds(r, "tplace")
  t.ok(#pl >= 2 and pl[1].pin, "each source's zones with a pin spec")
  -- the Model's rows are the same, and /candle quest prints them
  local mrows = NS.Model.questDetail(collect, env)
  local mt = {}
  for _, m in ipairs(mrows) do if m.kind == "tsource" then mt[#mt + 1] = m.text end end
  t.eq(#mt, #srcs, "Model.questDetail carries the same source rows")
  client.chat = {}
  client.slash("quest " .. collect)
  t.ok(client.said("Sold by") and client.said("known spot"), "/candle quest prints the sources and spots")
end

-- ---- drop chances in the pane (the original game's figures, shown ~) ---------------------------------------------
do
  local withChance
  for _, id in ipairs(DB.questIds()) do
    local q = DB.quest(id, side)
    for _, tg in ipairs(q and W.targets(q, side) or {}) do
      if not withChance and tg.role == "objective" and tg.kind == "item" and tg.sources[1]
          and tg.sources[1].how == "drop" and tg.sources[1].chance and #tg.sources[1].places > 0 then
        withChance = { id = id, s = tg.sources[1] }
      end
    end
    if withChance then break end
  end
  t.ok(withChance ~= nil, "a real quest whose item drops with a chance")
  if withChance then
    local row
    for _, x in ipairs(kinds(section(QP.rows(withChance.id, env), "Objectives"), "tsource")) do
      if not row and x.how == "drop" and x.source and x.source.chance then row = x end
    end
    local want = row and NS.Model.chanceText(row.source.chance)
    t.ok(row and plain(row.left):find(", ~" .. want, 1, true), "quest " .. withChance.id .. ": the drop line ends with its chance: "
      .. tostring(row and plain(row.left)))
  end
  local C = NS.Model.chanceText
  t.ok(C(35.4) == "35%" and C(9.96) == "10%" and C(4.5) == "4.5%" and C(5) == "5%" and C(0.25) == "0.25%" and C(0.5) == "0.5%"
    and C(100) == "100%" and C(0) == "0%" and C(nil) == nil, "chance text: whole percents from 10, one decimal below, two below 1")
end

-- ---- the object quest, no data, an item without a source --------------------------------------------------------
do
  local r = section(QP.rows(object, env), "Objectives")
  local pl = kinds(r, "tplace")
  t.ok(#pl >= 1 and plain(pl[1].left):find("known spot", 1, true) and pl[1].pin, "object quest " .. object .. ": its places and a pin spec")
  local r2 = section(QP.rows(none, env), "Objectives")
  t.ok(#kinds(r2, "tplace") == 0 and #kinds(r2, "tsource") == 0, "quest " .. none .. " with no data: no place, no source")
  local r3 = section(QP.rows(noSource, env), "Objectives")
  local tn = kinds(r3, "tnone")[1]
  t.ok(tn and plain(tn.left):find("not recorded", 1, true), "an item nobody drops or sells: Where to get it: not recorded")
end

-- ---- folding and nearest first ----------------------------------------------------------------------------------
do
  local many
  for _, id in ipairs(DB.questIds()) do
    local q = DB.quest(id, side)
    for _, tg in ipairs(W.targets(q, side)) do
      if tg.role == "objective" and #tg.sources > 10 then many = many or id end
    end
    if many then break end
  end
  t.ok(many ~= nil, "a quest whose item has more than 10 sources: " .. tostring(many))
  local r = section(QP.rows(many, env), "Objectives")
  local more = kinds(r, "tmore")[1]
  local before = #kinds(r, "tsource")
  t.ok(more and before <= NS.Model.WHERE_SOURCES and plain(more.left):find("more source", 1, true), "folded to the nearest "
    .. NS.Model.WHERE_SOURCES .. " with a 'more' line: " .. tostring(more and plain(more.left)))
  more.action("LeftButton")
  local r2 = section(QP.rows(many, env), "Objectives")
  local after = #kinds(r2, "tsource")
  t.ok(after > before and after <= NS.Model.WHERE_ALL, "a click unfolds (" .. before .. " -> " .. after .. ")")
  local more2 = kinds(r2, "tmore")[1]
  t.ok(more2 and more2.open == true, "and the line folds it again")
  more2.action("LeftButton")
  t.eq(#kinds(section(QP.rows(many, env), "Objectives"), "tsource"), before, "folded again")
  -- nearest first: stand on the map of a source that is not first
  local q = DB.quest(many, side)
  local tg
  for _, x in ipairs(W.targets(q, side)) do if #x.sources > 10 then tg = x break end end
  local far
  for i = NS.Model.WHERE_SOURCES + 1, #tg.sources do
    local s = tg.sources[i]
    if s.places[1] then far = s break end
  end
  local e2 = copyEnv(env, { map = far.places[1].map })
  local r3 = section(QP.rows(many, e2), "Objectives")
  local firstS, firstP
  for _, x in ipairs(r3) do
    if x.kind == "tsource" and not firstS then firstS = x end
    if x.kind == "tplace" and not firstP then firstP = x end
  end
  t.ok(firstS and firstS.source.places[1].map == far.places[1].map, "standing in " .. tostring(far.places[1].zone)
    .. ": a source there comes first (" .. tostring(firstS and plain(firstS.left)) .. ")")
  t.ok(firstP and firstP.here == true, "and its zone first, marked as where you are")
end

-- ---- Pin on map: one entry with its spots ---------------------------------------------------------------------------
local Pins = NS.Pins
Pins.clear()
local n0 = #Pins.list()
QP.pinSpots(placeRow.pin)
local list = Pins.list()
t.eq(#list, n0 + 1, "Pin on map adds ONE pin entry")
local entry = list[#list]
t.ok(entry.kind == "objective" and entry.map == 1411 and entry.quest == kill and entry.key == "n:" .. t788.sources[1].id,
  "of kind objective, on its zone, for its quest and NPC")
t.eq(#(entry.spots or {}), 25, "carrying 25 spots (thinned from " .. boarPlace.spots .. ")")
local own = {}
for _, s in ipairs(W.spots("npc", t788.sources[1].id, 1411)) do own[s.x .. "," .. s.y] = true end
local allOwn = true
for _, s in ipairs(entry.spots or {}) do if not own[s[1] .. "," .. s[2]] then allOwn = false end end
t.ok(allOwn, "every spot is one of the NPC's own")
t.ok(entry.x == entry.spots[1][1] and entry.y == entry.spots[1][2], "x, y = its first spot")
-- the same again through Pins.add: the same entry
local e = W.pinEntry(t788.sources[1], 1411, kill)
t.eq(Pins.add(e), entry.id, "adding it again gives the entry it has")
t.eq(#Pins.list(), n0 + 1, "still one entry")
-- Candle's own map: every spot of the entry
local map = NS.Map.create(client.frame("Frame", nil, _G.UIParent), {})
map:Layout(700, 480)
map:Show(1411)
local pinRows = {}
for _, r in ipairs(map:Rows()) do if r.kind == "pin" then pinRows[#pinRows + 1] = r end end
t.ok(#pinRows == 1 and pinRows[1].spots == 25 and plain(pinRows[1].right):find("25 spots", 1, true),
  "the map's rows: one pin with 25 spots (" .. tostring(pinRows[1] and pinRows[1].right) .. ")")
local pool = map.pools and map.pools.pin
t.ok(pool and pool.used == 25, "the map draws 25 markers (" .. tostring(pool and pool.used) .. ")")
-- a parent map shows them through the zone's rect
local onK = Pins.onMap(1414)
t.ok(#onK == 1 and #onK[1].spots == 25 and onK[1].spots[1][1] ~= entry.spots[1][1], "on Kalimdor: the same entry, spots placed through the rect")
-- the game's world map: one frame per spot
local wm = _G.WorldMapFrame
wm:Show()
client.canvas:SetSize(1000, 667)
rawset(client.canvas, "GetWidth", function() return 1000 end)
rawset(client.canvas, "GetHeight", function() return 667 end)
Pins.worldRefresh()
t.ok(Pins.world.shown == 25 and Pins.world.entries == 1, "the world map overlay draws 25 spots of 1 entry ("
  .. tostring(Pins.world.shown) .. ", " .. tostring(Pins.world.entries) .. ")")
-- /candle pins: one line with its count
client.chat = {}
client.slash("pins")
local lines = 0
for _, l in ipairs(client.chat) do if plain(l):find("Durotar, 25 spots", 1, true) then lines = lines + 1 end end
t.eq(lines, 1, "/candle pins lists it as one line with its count")
t.ok(client.said("1 pin "), "and counts one pin")
-- a vendor pin is of kind source
do
  local r = section(QP.rows(collect, env), "Objectives")
  local vend
  for i, x in ipairs(r) do
    if x.kind == "tsource" and x.how == "vendor" then
      for j = i + 1, #r do if r[j].kind == "tplace" and r[j].pin then vend = r[j] break end end
    end
    if vend then break end
  end
  t.ok(vend ~= nil, "a vendor's zone with a pin spec")
  if vend then
    QP.pinSpots(vend.pin)
    local l2 = Pins.list()
    t.ok(#l2 == n0 + 2 and l2[#l2].kind == "source" and #l2[#l2].spots >= 1, "a vendor's entry is of kind source")
  end
end

-- ---- an old single-spot pin, junk spots, then save and reload --------------------------------------------------------
do
  local S = KoboldsCandleDB.settings
  local who = NS.charKey()
  local saved = S.pins[who]
  saved[#saved + 1] = { id = 50, map = 1411, x = 50, y = 50, kind = "start", text = "Old pin", label = "Z" }
  saved[#saved + 1] = { id = 51, map = 1413, kind = "objective", text = "Junk", spots = { { 200, 5 }, "x", { 10, 10 }, { 20 } } }
  saved[#saved + 1] = { id = 52, map = 1413, kind = "objective", text = "Nothing sound", spots = { { 300, 300 } } }
end
client.reload()
NS = boot()
Pins, W, QP = NS.Pins, NS.Where, makeQP()
local after = Pins.list()
local byId = {}
for _, p in ipairs(after) do byId[p.id] = p end
t.eq(#after, n0 + 4, "after a reload: the two entries, the old pin and the repaired one")
local back = byId[entry.id]
t.ok(back and #back.spots == 25 and back.kind == "objective", "the entry survives the reload with its 25 spots")
local same = back ~= nil
for i, s in ipairs(back and back.spots or {}) do if s[1] ~= entry.spots[i][1] or s[2] ~= entry.spots[i][2] then same = false end end
t.ok(same, "the same spots, in the same order")
local old = byId[50]
t.ok(old and old.spots == nil and Pins.count(old) == 1 and old.x == 50, "an old single-spot pin still loads as one spot")
t.ok(byId[51] and #byId[51].spots == 1 and byId[51].spots[1][1] == 10 and byId[51].x == 10, "bad spots dropped; x, y from the first sound one")
t.ok(byId[52] == nil, "an entry with no sound spot and no x, y is dropped")
-- the single x, y form keeps working
local single = Pins.add({ kind = "start", map = 1411, x = 33, y = 44, text = "Giver" })
t.ok(single and Pins.get(single).spots == nil and Pins.add({ kind = "start", map = 1411, x = 33, y = 44, text = "Giver" }) == single,
  "the single x, y form: added once, the same pin twice")
t.ok(Pins.add({ kind = "objective", map = 1411, spots = { { 500, 1 } } }) == nil, "an entry with no sound spot is refused")
local map2 = NS.Map.create(client.frame("Frame", nil, _G.UIParent), {})
map2:Layout(700, 480)
map2:Show(1411)
local drawn = map2.pools and map2.pools.pin and map2.pools.pin.used
local function spotsOn(m)
  local n = 0
  for _, p in ipairs(Pins.onMap(m)) do n = n + Pins.count(p) end
  return n
end
local want = spotsOn(1411)
t.ok(want >= 27, "pins on Durotar: the entry's 25 spots, the old pin, the new single one (" .. want .. ")")
t.eq(drawn, want, "Candle's map draws every spot of every entry")
-- removing the entry removes every spot
t.ok(Pins.remove(entry.id) == true, "remove the entry")
map2:Refresh()
t.eq(map2.pools.pin.used, want - 25, "all 25 markers gone, the others stay")
local rows2, still = {}, false
for _, r in ipairs(map2:Rows()) do
  if r.kind == "pin" then rows2[#rows2 + 1] = r; if r.id == entry.id then still = true end end
end
t.ok(#rows2 == #Pins.onMap(1411) and not still, "the map's rows no longer list it")
_G.WorldMapFrame:Show()
rawset(client.canvas, "GetWidth", function() return 1000 end)
rawset(client.canvas, "GetHeight", function() return 667 end)
Pins.worldRefresh()
t.eq(Pins.world.shown, want - 25, "the world map shows the other pins only")
-- the cap counts an entry once
Pins.clear()
Pins.add(W.pinEntry(W.targets(DB.quest(kill, side), side)[1].sources[1], 1411, kill))
for i = 1, Pins.CAP - 1 do Pins.add({ kind = "start", map = 1411, x = i % 100, y = math.floor(i / 100) + 1, text = "p" .. i }) end
t.eq(#Pins.list(), Pins.CAP, "100 entries, one of them with 25 spots")
t.ok(Pins.add({ kind = "start", map = 1411, x = 99, y = 99 }) == nil, "the 101st is refused")
Pins.clear()

-- ---- everything without NS.Where -----------------------------------------------------------------------------------
do
  local hadW = NS.Where
  NS.Where = nil
  local okNo, r = pcall(QP.rows, collect, env)
  t.ok(okNo and #kinds(section(r, "Objectives"), "tplace") == 0 and #kinds(section(r, "Objectives"), "objective") >= 1,
    "without NS.Where: the objectives as before, no places, no error")
  local okM, mr = pcall(NS.Model.questDetail, kill, env)
  t.ok(okM and type(mr) == "table", "Model.questDetail without NS.Where")
  NS.Where = hadW
  -- the source has no automation and no arrow
  local h = io.open(dir .. "/Where.lua", "r")
  local src = h:read("*a")
  h:close()
  local bad = {}
  for _, w in ipairs({ "AcceptQuest", "CompleteQuest", "AbandonQuest", "AddQuestWatch", "SetSuperTrackedQuestID",
                       "SetUserWaypoint", "CreateFrame", "C_Map", "goto", "bit%." }) do
    if src:find("%f[%w_]" .. w .. "%f[^%w_]") then bad[#bad + 1] = w end
  end
  t.ok(#bad == 0, "Where.lua makes no game call (" .. table.concat(bad, ", ") .. ")")
end

realWrite(string.format("where_mock: %d checks, %d failed\n", t.n, t.fails))
os.exit(t.fails == 0 and 0 or 1)
