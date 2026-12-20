-- Kobold's Candle: the Compendium's PvP section (ticket M1-048, notes/wiki-pvp.md). Registers the page kinds "pvp" (the
-- section's own page: the band, Battlegrounds and Rewards tabs) and "battleground" (id = the game's battleground table
-- id, 2 = Warsong Gulch; a zone key "m1460", its ui map 1460 or its instance map 489 open the same page). The facts and
-- the page models are WikiPvpData.lua's (logic only); this file holds the one thing that file may not do: reading the
-- character's own numbers from the game (WikiPvp.read, the env), every call looked up by its literal name, checked
-- with type() and made in pcall. Read only: nothing here changes anything of the game's.
--
--   WikiPvp.read() -> raw   { side, rank, title, progress, hk, hkWeek, dk, honorWeek, standing, marks = { [item] = n },
--                            rankPoints, rep = fn(factionId) -> value } (each nil when the game did not answer); deaths
--                            have no known call: always nil ("no data yet"); rank points are the currency 3468
--   WikiPvp.reader          the function read() uses (tests put a stand-in here); WikiPvp.continentOf(uiMap)
--   WikiPvp.build(kind, id, variant, ctx), WikiPvp.register()

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WPV = NS.WikiPvp or {}
NS.WikiPvp = WPV

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function PD() return NS.WikiPvpData end
local function WDx() return NS.WikiData end

-- one guarded call: the answers, or nothing when the function is missing or raised an error
local function pass(ok, ...) if ok then return ... end return nil end
local function call(fn, ...) if not isFn(fn) then return nil end return pass(pcall(fn, ...)) end
local function n(v) return type(v) == "number" and v or nil end

WPV.RANK_POINTS = 3468   -- the client's CurrencyTypes row "Rank Points" (build 71139)

-- the character's numbers from the game (Classic's PvP calls; none of them seen in Forever yet: in-game-checks.md "PvP")
local function gameRead()
  local raw = { marks = {} }
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then
      raw.side = e.side
      local rep = e.rep
      if isTable(rep) then raw.rep = function(fid) local v = rep[fid] return n(v) end end
    end
  end
  local rankId = n(call(rawget(_G, "UnitPVPRank"), "player"))
  if rankId then
    local name, number = call(rawget(_G, "GetPVPRankInfo"), rankId, "player")
    number = n(number)
    if number == nil then number = rankId >= 5 and (rankId - 4) or 0 end
    raw.rank = number
    if type(name) == "string" and name ~= "" and number > 0 then raw.title = name end
  end
  local p = n(call(rawget(_G, "GetPVPRankProgress")))
  if p and p >= 0 and p <= 1 then raw.progress = p end
  local hk, dk = call(rawget(_G, "GetPVPLifetimeStats"))
  raw.hk, raw.dk = n(hk), n(dk)
  local wk, honor = call(rawget(_G, "GetPVPThisWeekStats"))
  raw.hkWeek, raw.honorWeek = n(wk), n(honor)
  local _, _, _, standing = call(rawget(_G, "GetPVPLastWeekStats"))
  standing = n(standing)
  if standing and standing > 0 then raw.standing = standing end
  -- rank points: Forever's client table names a currency for them (CurrencyTypes 3468 "Rank Points", review M1-048);
  -- whether the game answers is not known (in-game-checks.md)
  local cc = rawget(_G, "C_CurrencyInfo")
  local cur = call(isTable(cc) and cc.GetCurrencyInfo or nil, WPV.RANK_POINTS)
  if isTable(cur) then raw.rankPoints = n(cur.quantity) end
  local ci = rawget(_G, "C_Item")
  local countNew = isTable(ci) and ci.GetItemCount or nil
  local countOld = rawget(_G, "GetItemCount")
  local P = PD()
  for _, id in pairs(isTable(P) and P.MARKS or {}) do
    local c = n(call(countNew, id, true))
    if c == nil then c = n(call(countOld, id, true)) end
    raw.marks[id] = c
  end
  return raw
end
WPV.reader = gameRead

function WPV.read()
  local f = WPV.reader
  if not isFn(f) then return {} end
  local ok, r = pcall(f)
  return (ok and isTable(r)) and r or {}
end

-- the continent of a ui map: its parents through C_Map.GetMapInfo, up to Kalimdor (1414) or the Eastern Kingdoms
-- (1415); nil when the game does not say
function WPV.continentOf(map)
  local cm = rawget(_G, "C_Map")
  local get = isTable(cm) and cm.GetMapInfo or nil
  local P = PD()
  local id = tonumber(map)
  for _ = 1, 6 do
    if not id then return nil end
    if isTable(P) and P.CONTINENT[id] and (id == 1414 or id == 1415) then return P.CONTINENT[id] end
    local info = call(get, id)
    id = isTable(info) and n(info.parentMapID) or nil
    if id == 0 then return nil end
  end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- The work a page waits on (one object a page: Wiki.wait keeps the last)
---------------------------------------------------------------------------------------------------------------

local function workOf(steps, cancel)
  local work = {}
  work.step = function()
    for _, s in ipairs(steps) do
      if not s.done() then
        s.step()
        return true
      end
    end
    return false
  end
  work.done = function()
    for _, s in ipairs(steps) do if not s.done() then return false end end
    return true
  end
  work.cancel = cancel
  return work
end

local function gatherStep(st) return { step = function() PD().gatherStep(st) end, done = function() return st.ready end } end
local function bmStep(st) return { step = function() PD().bmStep(st) end, done = function() return st.ready end } end
local function hereStep(st) return { step = function() PD().hereStep(st) end, done = function() return st.ready end } end

-- the hub's goods need every battleground's factions: the faction set once all are gathered
local function goodsState(L, sts)
  -- Without the battleground faction index, quest gains could point us
  -- at unrelated factions. Do not advertise those as PvP unlocks.
  if not L.withPart then return { ready = true, missing = true, rows = {} } end
  local facs = {}
  for _, b in ipairs(L) do
    local st = sts[b.id]
    if not (st and st.ready) then return nil end
    for _, f in ipairs(st.factions) do facs[f.id] = f end
  end
  return PD().goods(facs)
end

local function hubBuild(variant, ctx)
  local P = PD()
  local L = P.list()
  local me = P.me(WPV.read())
  local sts = {}
  local steps = {}
  for _, b in ipairs(L) do
    local st = P.gather(b)
    sts[b.id] = st
    if not st.ready then steps[#steps + 1] = gatherStep(st) end
  end
  local bm = P.battlemasters()
  if not bm.ready then steps[#steps + 1] = bmStep(bm) end
  local tab = (isTable(ctx) and ctx.tab) or (variant == "rewards" and "rewards" or "bgs")
  local goods
  if tab == "rewards" then
    goods = goodsState(L, sts)
    steps[#steps + 1] = { step = function()
        goods = goods or goodsState(L, sts)
        if goods then P.goodsStep(goods) end
      end,
      done = function() goods = goods or goodsState(L, sts) return goods ~= nil and goods.ready end }
  end
  if #steps > 0 then W().wait(workOf(steps)) end
  -- a card's head names the continent: asked of the game where the data has no entrance (Darkspear Islands)
  local conts = {}
  for _, b in ipairs(L) do if not b.continent then conts[b.id] = WPV.continentOf(b.map) end end
  local m = P.hub(L, { me = me, sts = sts, bm = bm, goods = goods, tab = tab, picks = isTable(ctx) and ctx.picks or nil,
    continents = conts })
  if variant == "rewards" then m.tab = "rewards" end
  return m
end

local function bgBuild(id, variant, ctx)
  local P = PD()
  local Wk = W()
  local b = P.find(id)
  if not b then
    local o = P.other(id)
    if o then return { title = o.name, tag = o.arena and "Arena" or "Battleground", lead = Wk.HIDDEN } end
    if tonumber(id) and Wk.hidden("battleground", tonumber(id)) then
      return { title = "Battleground " .. tostring(id), tag = "Battleground", lead = Wk.HIDDEN }
    end
    return { title = "Not in the database", tag = "Battleground",
      lead = "No battleground or zone with id " .. tostring(id) .. " is in the database." }
  end
  local me = P.me(WPV.read())
  local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or {}
  local st = P.gather(b)
  local hst = P.here(b)
  local bm = P.battlemasters()
  local steps = {}
  if not st.ready then steps[#steps + 1] = gatherStep(st) end
  -- who stands inside its map (a sliced scan; leaving the page stops it, the next visit goes on; freed with the rest)
  if hst and not hst.ready then steps[#steps + 1] = hereStep(hst) end
  if not bm.ready then steps[#steps + 1] = bmStep(bm) end
  -- the picked seller's goods: WikiData's creature facts (its sells, with standing and price)
  local selection = P.selection(st, hst, me, picks)
  local sells, f
  if selection.ready then
    local ven = selection.seller
    local WD = WDx()
    if ven and WD and isFn(WD.creature) then
      f = WD.creature(ven.npc, { side = selection.side ~= "all" and selection.side or me.side or "A" })
      if isTable(f) then
        sells = { rows = P.sellRows(f) or {}, loading = not f.ready, done = f.ready == true,
          missing = isTable(f.why) and f.why.sells ~= nil }
        if not f.ready then
          steps[#steps + 1] = { step = function() WD.step() end,
            done = function() return f.ready or f.cancelled or f.dropped or not (isFn(WD.busy) and WD.busy()) end }
        end
      end
    end
  end
  local cancel = function()
    local WD = WDx()
    if f and WD and isFn(WD.cancel) and not f.ready then WD.cancel(f) end
  end
  -- the gathering itself is never thrown away when a page is left: the next visit goes on from where it stopped
  if #steps > 0 then Wk.wait(workOf(steps, cancel)) end
  return P.page(b, { me = me, st = st, selection = selection, bm = bm, sells = sells, picks = picks,
    tab = isTable(ctx) and ctx.tab or nil,
    continent = (not b.continent) and WPV.continentOf(b.map) or nil })
end

function WPV.build(kind, id, variant, ctx)
  if kind == "pvp" then return hubBuild(variant, ctx) end
  return bgBuild(id, variant, ctx)
end

---------------------------------------------------------------------------------------------------------------
-- Leaving the section: its gathered lists are let go a while later (coming back gathers them again)
---------------------------------------------------------------------------------------------------------------

WPV.KEEP = 30
local shown = false
local function inSection()
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  return c ~= nil and (c.kind == "pvp" or c.kind == "battleground")
end
function WPV.left(now)
  local function free() if not inSection() and isTable(PD()) then PD().free() end end
  if now or not isFn(NS.after) then free() else NS.after(WPV.KEEP, free) end
end
local function onWiki(why)
  if why ~= "page" then return end
  local here = inSection()
  if shown and not here then WPV.left() end
  shown = here
end

---------------------------------------------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------------------------------------------

-- the list the tree's lines were made from (the tree is made when the kinds are registered; a Compendium part that
-- loads later makes another list, WikiPvpData's fresh(): the lines are made again on the next page built, as
-- WikiClass's ensureKids)
local kidsFrom
local function children()
  local kids = { { title = "Battlegrounds", kind = "pvp", variant = "bgs" } }
  local P = PD()
  local ok, L = pcall(P.list)
  kidsFrom = ok and L or nil
  for _, b in ipairs(ok and isTable(L) and L or {}) do kids[#kids + 1] = { title = b.name, kind = "battleground", id = b.id } end
  kids[#kids + 1] = { title = "Rewards", kind = "pvp", variant = "rewards" }
  return kids
end
local function ensureKids()
  local ok, L = pcall(PD().list)
  if ok and L ~= kidsFrom then WPV.register() end
end
WPV.ensureKids = ensureKids

function WPV.register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register) and isTable(PD())) then return false end
  Wk.register("pvp", { section = "pvp", title = "PvP", children = children(),
    build = function(id, variant, ctx) ensureKids() return WPV.build("pvp", id, variant, ctx) end })
  Wk.register("battleground", { section = "pvp",
    title = function(id) local b = PD().find(id) return b and b.name or nil end,
    build = function(id, variant, ctx) ensureKids() return WPV.build("battleground", id, variant, ctx) end })
  if not WPV.listening and isFn(Wk.listen) then WPV.listening = true Wk.listen(onWiki) end
  return true
end
WPV.register()

return WPV
