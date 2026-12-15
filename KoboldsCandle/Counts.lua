-- Kobold's Candle: the collection log counters (PLAN.md 3.5, 4.6, M4 "Collection log", 5b "Counts").
-- done / total per zone, per continent and overall, judged a slice at a time: at most Counts.BUDGET (200) quests a
-- frame, then the next frame goes on. A figure is nil ("counting") until it is whole. Everything is cached until
-- NS.envVersion() moves; each character viewed has its own cache.
--
--   NS.Counts.zone(zoneKey [, charKey]) -> count | nil     the table Model.zoneCount gives, the same figures
--   NS.Counts.continent(uiMapID [, charKey]) -> count | nil the zones whose map's parent is that map, summed
--   NS.Counts.total([charKey]) -> count | nil              every zone and category, summed
--   NS.Counts.groups([charKey]) -> { { key, name, kind = "continent"|"group", map, count | nil } }   for a summary
--   NS.Counts.lost(zoneKey | nil [, charKey]) -> ids       the quests locked out (state lost), one zone or all
--   NS.Counts.progress([charKey]) -> zones counted, zones  NS.Counts.onChange(fn)   fn(keysDone, whole)
--   NS.Counts.step() runs one slice now (tests)            NS.Counts.stats  frames, most judged in one, ...
--
-- charKey: "Name-Realm" of a saved character; nil = the character the window shows (NS.viewChar()), which is the
-- one playing when nothing else is chosen. A count table: { total, done, open, active, locked, soon, lost, unknown,
-- never, repeatable, seasonal, text = "done / total", lostText = "N locked out" | nil }. Repeatable and seasonal
-- quests are counted apart, never in total; "locked out" is the state lost (a choice made: an exclusive quest done,
-- a breadcrumb skipped, a level passed), never the faction, race or class (state never, outside every figure).
-- Game layer: reads NS.env / NS.envVersion / NS.after; logic from NS.Rules, NS.Labels, NS.DB.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Counts = {}
NS.Counts = Counts

Counts.BUDGET = 200
Counts.FIELDS = { "total", "done", "open", "active", "locked", "soon", "lost", "unknown", "never", "repeatable", "seasonal" }
-- frames: slices run; most: the most quests judged in one; judged: quests judged in all; passes: whole passes
Counts.stats = { frames = 0, most = 0, judged = 0, passes = 0 }

local type, ipairs, pairs, pcall, tostring = type, ipairs, pairs, pcall, tostring

local function list(t)
  if type(t) == "table" then return t end
  return {}
end
local function DB() return NS.DB end
local function Z(key, side) local d = DB(); return d and type(d.zone) == "function" and d.zone(key, side) or nil end

local ver = false          -- NS.envVersion() the caches belong to
local chars = {}           -- [ck] = state
local active = false       -- the ck asked for last: its pass runs first
local scheduled = false
local listeners = {}

local function version()
  if type(NS.envVersion) == "function" then
    local ok, v = pcall(NS.envVersion)
    if ok then return v end
  end
  return 0
end

local function ckOf(charKey)
  if charKey == nil and type(NS.viewChar) == "function" then
    local ok, v = pcall(NS.viewChar)
    if ok then charKey = v end
  end
  if type(charKey) ~= "string" or charKey == "" then return "" end
  return charKey
end

local function envFor(ck)
  if type(NS.env) ~= "function" then return {} end
  local ok, e = pcall(NS.env, ck ~= "" and ck or nil)
  if ok and type(e) == "table" then return e end
  return nil
end

local function zoneKeys()
  local d = DB()
  return d and type(d.zones) == "function" and d.zones() or {}
end

local function newCount()
  local c = {}
  for _, f in ipairs(Counts.FIELDS) do c[f] = 0 end
  return c
end
local function finish(c)
  c.text = c.done .. " / " .. c.total
  c.lostText = c.lost > 0 and (c.lost .. " locked out") or nil
  return c
end

-- one quest into a count, exactly as Model.zoneCount does (a test pins the two equal)
local function judgeInto(c, q, env, lostIds)
  local ok, st = pcall(NS.Rules.state, q, env)
  if not ok then st = "unknown" end
  local L = NS.Labels
  if st == "never" then c.never = c.never + 1
  elseif L and L.isRepeatable(q) then c.repeatable = c.repeatable + 1
  elseif L and L.isSeasonal(q) then c.seasonal = c.seasonal + 1
  else
    c.total = c.total + 1
    if st == "done" then c.done = c.done + 1
    elseif st == "open" then c.open = c.open + 1
    elseif st == "ready" or st == "active" then c.active = c.active + 1
    elseif st == "soon" then c.soon = c.soon + 1; c.locked = c.locked + 1
    elseif st == "locked" then c.locked = c.locked + 1
    elseif st == "lost" then c.lost = c.lost + 1; lostIds[#lostIds + 1] = q.id
    else c.unknown = c.unknown + 1 end
  end
end

local function sync()
  local v = version()
  if v ~= ver then
    ver = v
    chars = {}
  end
end

local function state(ck)
  sync()
  local st = chars[ck]
  if not st then
    st = { ck = ck, env = envFor(ck), zones = {}, lost = {}, order = zoneKeys(), pos = 1, cur = false,
           want = {}, complete = false, sum = false, counted = 0 }
    chars[ck] = st
  end
  return st
end

-- ---------------------------------------------------------------- the pass
local function nextZone(st)
  while #st.want > 0 do
    local key = table.remove(st.want, 1)
    if not st.zones[key] and Z(key) then return key end
  end
  while st.pos <= #st.order do
    local key = st.order[st.pos]
    st.pos = st.pos + 1
    if not st.zones[key] then return key end
  end
  return nil
end

-- Judges up to `budget` quests of one character's pass. -> keys of the zones finished in this slice
local function slice(st, budget)
  local env = st.env
  local judged, finished = 0, {}
  if not env then return finished, 0 end
  local d = DB()
  while judged < budget do
    local cur = st.cur
    if not cur then
      local key = nextZone(st)
      if not key then
        st.complete = true
        break
      end
      local z = Z(key, env.side)
      cur = { key = key, ids = list(z and z.quests), i = 1, c = newCount(), lost = {} }
      st.cur = cur
    end
    while cur.i <= #cur.ids and judged < budget do
      local q = d and d.quest(cur.ids[cur.i], env.side)
      -- a quest not in the game yet is in no figure, as in Model.zoneCount (P2-055)
      local M = NS.Model
      if q and M and type(M.notInGameHidden) == "function" and M.notInGameHidden(q.id, env) then
        cur.c.notInGame = (cur.c.notInGame or 0) + 1
      elseif q then judgeInto(cur.c, q, env, cur.lost) end
      cur.i = cur.i + 1
      judged = judged + 1
    end
    if cur.i > #cur.ids then
      st.zones[cur.key] = finish(cur.c)
      st.lost[cur.key] = cur.lost
      st.counted = st.counted + 1
      st.cur = false
      finished[#finished + 1] = cur.key
    end
  end
  if not st.complete and not st.cur and st.pos > #st.order and #st.want == 0 then st.complete = true end
  return finished, judged
end

local function pending()
  local st = chars[active]
  if st and not st.complete then return st end
  for _, s in pairs(chars) do if not s.complete then return s end end
  return nil
end

local function tell(keys, whole)
  for _, fn in ipairs(listeners) do pcall(fn, keys, whole) end
end

local schedule
-- One frame's slice. Public so tests (and a client with no timer) can drive it.
function Counts.step()
  scheduled = false
  sync()
  local st = pending()
  if not st then return false end
  local was = st.complete
  local keys, judged = slice(st, Counts.BUDGET)
  local S = Counts.stats
  S.frames = S.frames + 1
  S.judged = S.judged + judged
  if judged > S.most then S.most = judged end
  if st.complete and not was then S.passes = S.passes + 1 end
  if #keys > 0 or st.complete then tell(keys, st.complete) end
  if pending() then schedule() end
  return true
end

local driver = false
local draining = false
function schedule()
  if scheduled then return end
  scheduled = true
  if type(NS.after) == "function" and NS.after(0, Counts.step) then return end
  -- no timer: a frame of ours runs one slice on its next OnUpdate
  if driver == false and type(CreateFrame) == "function" then
    local ok, f = pcall(CreateFrame, "Frame")
    driver = ok and type(f) == "table" and f or nil
  end
  if driver then
    driver:SetScript("OnUpdate", function(self)
      self:SetScript("OnUpdate", nil)
      Counts.step()
    end)
    return
  end
  -- nothing can wait for a frame: count it all now (the loop below runs the slices; no nesting)
  if draining then return end
  draining = true
  for _ = 1, 100000 do
    scheduled = false
    if not Counts.step() or not pending() then break end
  end
  draining = false
  scheduled = false
end
Counts.schedule = schedule

local function start(ck)
  active = ck
  if pending() then schedule() end
end

-- ---------------------------------------------------------------- what pages read
function Counts.zone(zoneKey, charKey)
  local ck = ckOf(charKey)
  local st = state(ck)
  local c = st.zones[zoneKey]
  if c then return c end
  if not Z(zoneKey) then return nil end
  local seen = false
  for _, k in ipairs(st.want) do if k == zoneKey then seen = true end end
  if not seen and not (st.cur and st.cur.key == zoneKey) then st.want[#st.want + 1] = zoneKey end
  st.complete = false
  start(ck)
  return nil
end

local function sum(keys, zones)
  local c = newCount()
  for _, key in ipairs(keys) do
    local z = zones[key]
    if not z then return nil end
    for _, f in ipairs(Counts.FIELDS) do c[f] = c[f] + (z[f] or 0) end
  end
  return finish(c)
end

function Counts.total(charKey)
  local ck = ckOf(charKey)
  local st = state(ck)
  if st.complete then
    st.sum = st.sum or sum(st.order, st.zones)
    if st.sum then return st.sum end
  end
  start(ck)
  return nil
end

-- the continent of a zone: the parent of its map (zones only, as Model.zoneList groups them)
local function parentOf(key, env)
  local z = Z(key)
  if not (z and z.kind == "zone" and z.map and env and type(env.mapInfo) == "function") then return nil end
  local ok, info = pcall(env.mapInfo, z.map)
  if ok and type(info) == "table" and type(info.parent) == "number" then return info.parent end
  return nil
end

function Counts.zonesOf(uiMapID, charKey)
  local st = state(ckOf(charKey))
  local keys = {}
  for _, key in ipairs(st.order) do
    if parentOf(key, st.env) == uiMapID then keys[#keys + 1] = key end
  end
  return keys
end

function Counts.continent(uiMapID, charKey)
  local ck = ckOf(charKey)
  local st = state(ck)
  local keys = Counts.zonesOf(uiMapID, ck)
  if #keys == 0 then return nil end
  local c = sum(keys, st.zones)
  if c then return c end
  for _, key in ipairs(keys) do
    if not st.zones[key] then st.want[#st.want + 1] = key end
  end
  st.complete = false
  start(ck)
  return nil
end

local GROUP_OF_KIND = { dungeon = "Dungeons", raid = "Raids", battleground = "Battlegrounds" }
local GROUP_OF_SORT = { class = "Classes", profession = "Professions", seasonal = "Seasonal" }
local GROUP_ORDER = { "Dungeons", "Raids", "Unconfirmed dungeons", "Battlegrounds", "Classes", "Professions", "Seasonal",
  "Other" }

-- Continents (by name), then Dungeons, Raids, Unconfirmed dungeons (a dungeon or raid the data marks group =
-- "unconfirmed", raids included), Battlegrounds, Classes, Professions, Seasonal, Other: the groups of the Zones
-- list, each with its count (nil while counting). Groups without a zone are left out, and so is a dungeon or raid
-- not known in Forever (Model.placeHidden).
function Counts.groups(charKey)
  local ck = ckOf(charKey)
  local st = state(ck)
  local env = st.env or {}
  local conts, contOrder, groups = {}, {}, {}
  local M = NS.Model
  local hidden = M and type(M.placeHidden) == "function" and M.placeHidden or nil
  for _, key in ipairs(st.order) do
    local z = Z(key)
    local parent = parentOf(key, env)
    if hidden and hidden(key, z) then
      -- a dungeon or raid not known in Forever: in no group (Model.placeHidden, 2026-12-13)
    elseif parent then
      if not conts[parent] then
        local name = "map " .. parent
        local ok, info = pcall(env.mapInfo, parent)
        if ok and type(info) == "table" and info.name then name = info.name end
        conts[parent] = { key = "c" .. parent, name = name, kind = "continent", map = parent, keys = {} }
        contOrder[#contOrder + 1] = conts[parent]
      end
      table.insert(conts[parent].keys, key)
    else
      local g = "Other"
      if z and GROUP_OF_KIND[z.kind] and z.group == "unconfirmed" then g = "Unconfirmed dungeons"
      elseif z and GROUP_OF_KIND[z.kind] then g = GROUP_OF_KIND[z.kind]
      elseif z and z.kind == "category" then
        local n = tonumber(key:match("^s(%d+)$"))
        local sg = z.group or (NS.Labels and n and NS.Labels.sortGroup(-n))
        g = GROUP_OF_SORT[sg] or "Other"
      end
      groups[g] = groups[g] or { key = g, name = g, kind = "group", keys = {} }
      table.insert(groups[g].keys, key)
    end
  end
  table.sort(contOrder, function(a, b) return a.name < b.name end)
  local out = {}
  for _, c in ipairs(contOrder) do out[#out + 1] = c end
  for _, g in ipairs(GROUP_ORDER) do if groups[g] then out[#out + 1] = groups[g] end end
  local missing = false
  for _, g in ipairs(out) do
    g.count = sum(g.keys, st.zones)
    if not g.count then missing = true end
  end
  if missing then start(ck) end
  return out
end

function Counts.lost(zoneKey, charKey)
  local st = state(ckOf(charKey))
  if zoneKey then return st.lost[zoneKey] or {} end
  local out = {}
  for _, key in ipairs(st.order) do
    for _, id in ipairs(st.lost[key] or {}) do out[#out + 1] = id end
  end
  return out
end

function Counts.progress(charKey)
  local st = state(ckOf(charKey))
  return st.counted, #st.order
end

function Counts.onChange(fn)
  if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- Forget every cache (the data changed under it, M3's overlay; tests).
function Counts.reset()
  chars, ver, scheduled = {}, false, false
end

return Counts
