-- Kobold's Candle: the "At my level" view (wave C, LEVEL; notes/levelview.md). Where there is something for this
-- character to do NOW: one row a zone with what can be taken there, what is in the log there, what is ready to hand
-- in there and done / total, grouped by continent with "Dungeons and raids" last. It only shows: a click opens the
-- zone or a quest in Candle's own window; nothing here accepts, tracks or hands in anything.
--
--   NS.LevelView.register() -> ok, why   NS.Window.view{ key = "level", ... } when the shell has it (wave C contract)
--   NS.LevelView.mount(parent, w, h)     the view in any frame of ours (the picture scenes, the tests); -> frame
--   NS.LevelView.model(env, byZone [, opts, counting]) -> model   the rows as data (logic only, no game call)
--   NS.LevelView.lines([opts]) -> { text }   the rows as chat lines (/candle level without the shell)
--   NS.LevelView.statusLines() -> { text }   the view's state (read by the tests; /candle level status went 2026-12-13)
--   NS.LevelView.session                 the chips: { mode = "near" | "all", hideDungeons, showMore, open = {} }
--   NS.LevelView.walk                    the slices of Now.atLevel: { byZone, nxt, done, frames, ms, runs, ... }
--   NS.LevelView.view                    what the last paint drew (the tests read it): head, status, items
--
-- The work: Now.atLevel(env, start, budget, acc) is stepped LevelView.BUDGET (zone, quest) pairs a frame, only while
-- the view is shown, rows filling in as they come; the head says "counting ..." until the walk is whole. It starts
-- again when the character's level, log or done set changes (the game's events, then NS.envVersion and a signature
-- of those three: never a poll). done / total is Counts.zone's, a dash until counted (Counts.onChange repaints).
-- Every game call is behind type() and pcall; every click of ours is caught (NS.caught).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local LV = NS.LevelView or {}
NS.LevelView = LV

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end

LV.KEY = "level"
LV.TITLE = "At my level"
LV.ORDER = 30
LV.NEAR = 3              -- "My level +-3": a quest whose level is within this many of the character's
LV.BUDGET = 400          -- (zone, quest) pairs of Now.atLevel judged a frame (5,543 pairs: about 14 frames)
LV.SHOW = 6              -- quests listed under an unfolded zone
LV.SIZE = { pad = 14, headH = 82, colH = 18, rowH = 24, groupH = 26, questH = 20, moreH = 26, barW = 54, barH = 6,
  numW = 56, doneW = 66, gap = 6, scrollW = 5, indent = 26, wheel = 3 }
LV.GROUP_OTHER = "Other"
LV.GROUP_DUNGEONS = "Dungeons and raids"
LV.PM = "\194\177"       -- the plus-minus sign
-- The other faction's quests (review V9, one rule in the three views): false = left out, and the head says so. They
-- are never "open" for this character (Rules gives them "never"), so true only stops the view's own check.
LV.OTHER_SIDE = false

-- the chips: session state (not saved; notes/levelview.md says why)
LV.session = LV.session or { mode = "near", hideDungeons = false, showMore = false, open = {} }
local S = LV.session

local function C() return NS.Skin.C end
local function hexOf(c)
  return string.format("%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end
local function ink(c, text) return "|cff" .. hexOf(c) .. text .. "|r" end

local function DB() return NS.DB end
local function Q(id, side) local d = DB(); return d and isFn(d.quest) and d.quest(id, side) or nil end
local function Z(key, side) local d = DB(); return d and isFn(d.zone) and d.zone(key, side) or nil end

local function stateOf(q, env)
  local ok, st = pcall(NS.Rules.state, q, env)
  if ok then return st end
  return "unknown"
end

local function envNow()
  if not isFn(NS.env) then return {} end
  local ok, e = pcall(NS.env)
  return ok and isTable(e) and e or {}
end
local function envVersion()
  if not isFn(NS.envVersion) then return nil end
  local ok, v = pcall(NS.envVersion)
  return ok and v or nil
end

-- milliseconds, for the status line only
local function clock()
  local f = rawget(_G, "debugprofilestop")
  if isFn(f) then local ok, v = pcall(f) if ok and type(v) == "number" then return v end end
  local O = rawget(_G, "os")
  if isTable(O) and isFn(O.clock) then local ok, v = pcall(O.clock) if ok and type(v) == "number" then return v * 1000 end end
  f = rawget(_G, "GetTime")
  if isFn(f) then local ok, v = pcall(f) if ok and type(v) == "number" then return v * 1000 end end
  return 0
end

---------------------------------------------------------------------------------------------------------------
-- The zones' facts (cached per env version): group, kind word
---------------------------------------------------------------------------------------------------------------

local zcache = { ver = false, map = false, order = false }
local function zoneFacts(env)
  local v = envVersion()
  if zcache.map and zcache.ver == v and v ~= nil then return zcache.map, zcache.order end
  local map, order = {}, {}
  local M = NS.Model
  local rows = {}
  if M and isFn(M.zoneList) then
    local ok, r = pcall(M.zoneList, env, { counts = false, ranges = false })
    if ok and isTable(r) then rows = r end
  end
  for _, r in ipairs(rows) do
    local z = Z(r.key)
    local kind = z and z.kind or r.kind or "zone"
    local unconf = M and isFn(M.unconfirmed) and M.unconfirmed(z) or false
    local dungeonish = kind == "dungeon" or kind == "raid"
    local group
    if dungeonish then group = LV.GROUP_DUNGEONS
    elseif kind == "category" or r.group == nil or r.group == "Other" or r.group == "Classes"
        or r.group == "Professions" or r.group == "Seasonal" then group = LV.GROUP_OTHER
    else group = r.group end
    local word
    if unconf then word = kind == "raid" and "unconfirmed raid" or "unconfirmed dungeon"
    elseif kind == "dungeon" then word = "Dungeon"
    elseif kind == "raid" then word = "Raid"
    elseif kind == "battleground" then word = "Battleground"
    elseif kind == "category" then word = "not a place" end
    -- the client's zone name (NS.Names, review V15), else the list's
    local name = r.name or tostring(r.key)
    local N = NS.Names
    if isTable(N) and isFn(N.zone) then
      local okN, n = pcall(N.zone, r.key)
      if okN and type(n) == "string" and n ~= "" then name = n end
    end
    map[r.key] = { key = r.key, name = name, kind = kind, word = word, group = group,
      dungeonish = dungeonish, unconfirmed = unconf, category = kind == "category" }
    order[#order + 1] = r.key
  end
  zcache.ver, zcache.map, zcache.order = v, map, order
  return map, order
end
LV.zoneFacts = zoneFacts

local function rangeOf(key, side, row)
  local M = NS.Model
  if M and isFn(M.levelRange) then
    local ok, lo, hi = pcall(M.levelRange, key, side)
    if ok and type(lo) == "number" and type(hi) == "number" then return lo, hi end
  end
  if row and type(row.minLevel) == "number" then return row.minLevel, row.maxLevel end
  return nil
end

-- how far the character's level is from a zone's range: 0 inside it
local function distance(L, lo, hi)
  if type(L) ~= "number" or type(lo) ~= "number" or type(hi) ~= "number" then return 999 end
  if L < lo then return lo - L end
  if L > hi then return L - hi end
  return 0
end
LV.distance = distance

local function isNear(q, L) return NS.Now.isNear(q, L, LV.NEAR) end
LV.isNear = isNear

---------------------------------------------------------------------------------------------------------------
-- The model (logic only): rows, their order, the groups, the flat list a paint draws
---------------------------------------------------------------------------------------------------------------

-- The ORDER (notes/levelview.md, pinned by tests/lua/level_mock.lua):
--   1. takeable quests within LV.NEAR levels of the character's, most first ("near")
--   2. the zone's level range (Model.levelRange, its quests' 10th to 90th percentile) closest to the character's
--      level first: 0 when the level is inside it, else the levels to its nearer end
--   3. takeable quests in all, most first; 4. quests in the log there, most first; 5. name; 6. zone key
local function before(a, b)
  if a.near ~= b.near then return a.near > b.near end
  if a.dist ~= b.dist then return a.dist < b.dist end
  if a.take ~= b.take then return a.take > b.take end
  if a.log ~= b.log then return a.log > b.log end
  if a.name ~= b.name then return a.name < b.name end
  return a.key < b.key
end
LV.before = before

-- the quests listed under an unfolded zone: ready first, then the rest of the log, then the ones that can be taken
-- (near ones only in "My level"), each nearest the character's level first
local function questList(row, env, mode)
  local L = env.level
  local side = env.side
  local out, seen = {}, {}
  local function add(ids, state)
    local tmp = {}
    for _, id in ipairs(ids) do if not seen[id] then tmp[#tmp + 1] = id end end
    table.sort(tmp, function(a, b)
      local qa, qb = Q(a, side), Q(b, side)
      local la, lb = qa and qa.level or 0, qb and qb.level or 0
      local da = type(L) == "number" and (la < 0 and 0 or abs(la - L)) or 0
      local db = type(L) == "number" and (lb < 0 and 0 or abs(lb - L)) or 0
      if da ~= db then return da < db end
      if la ~= lb then return la < lb end
      return a < b
    end)
    for _, id in ipairs(tmp) do seen[id] = true; out[#out + 1] = { id = id, state = state } end
  end
  add(row.readyIds, "ready")
  add(row.logIds, "active")
  add(mode == "all" and row.takeIds or row.nearIds, "open")
  return out
end
LV.questList = questList

-- LV.model(env, byZone [, opts, counting]) -> {
--   rows = { ranked zone rows shown }, hidden = { zone rows with nothing for you now }, dungeonsHidden = n,
--   groups = { { name, rows } }, items = { flat list a paint draws }, near = n quests, take = n, counting }
-- byZone: Now.atLevel's rows (or its partial acc.byZone) keyed by zone key. A row: { key, name, word, group, lo, hi,
-- dist, take, near, log, ready, takeIds, nearIds, logIds, readyIds, has, dungeonish }.
function LV.model(env, byZone, opts, counting)
  env = env or {}
  byZone = byZone or {}
  opts = opts or S
  local mode = opts.mode == "all" and "all" or "near"
  local L = type(env.level) == "number" and env.level or nil
  local side = env.side
  local facts, order = zoneFacts(env)
  -- held quests by their zone (q.home)
  local held, noHome = {}, 0
  for id in pairs(isTable(env.log) and env.log or {}) do
    local q = Q(id, side)
    local key = q and q.home
    if key and facts[key] then
      local h = held[key]
      if not h then h = { log = {}, ready = {} }; held[key] = h end
      h.log[#h.log + 1] = id
      if stateOf(q, env) == "ready" then h.ready[#h.ready + 1] = id end
    else
      noHome = noHome + 1
    end
  end
  local rows, hidden, dHidden = {}, {}, 0
  local nearN, takeN, otherN = 0, 0, 0
  for _, key in ipairs(order) do
    local f = facts[key]
    local r = byZone[key]
    local h = held[key]
    local takeIds = r and r.ids or {}
    if not LV.OTHER_SIDE and #takeIds > 0 and (side == "A" or side == "H") then
      local mine = {}
      for _, id in ipairs(takeIds) do
        local q = Q(id, side)
        if q and q.side and q.side ~= side then otherN = otherN + 1 else mine[#mine + 1] = id end
      end
      takeIds = mine
    end
    local nearIds = {}
    for _, id in ipairs(takeIds) do if isNear(Q(id, side), L) then nearIds[#nearIds + 1] = id end end
    local logIds, readyIds = h and h.log or {}, h and h.ready or {}
    local readySet = {}
    for _, id in ipairs(readyIds) do readySet[id] = true end
    local notReady = {}
    for _, id in ipairs(logIds) do if not readySet[id] then notReady[#notReady + 1] = id end end
    local row = { key = key, name = f.name, word = f.word, group = f.group, dungeonish = f.dungeonish,
      category = f.category, unconfirmed = f.unconfirmed, take = #takeIds, near = #nearIds, log = #logIds,
      ready = #readyIds, takeIds = takeIds, nearIds = nearIds, logIds = notReady, readyIds = readyIds }
    row.shownTake = mode == "all" and row.take or row.near
    row.has = row.shownTake > 0 or row.log > 0
    if row.has or (r ~= nil) then row.lo, row.hi = rangeOf(key, side, r) end
    row.dist = 999
    if opts.hideDungeons and f.dungeonish then
      if row.has then dHidden = dHidden + 1 end
    elseif row.has then
      row.dist = distance(L, row.lo, row.hi)
      rows[#rows + 1] = row
      nearN, takeN = nearN + row.near, takeN + row.take
    else
      hidden[#hidden + 1] = row
    end
  end
  table.sort(rows, before)
  for i, row in ipairs(rows) do row.rank = i end
  -- groups: continents in the order of their best zone, then Other, then Dungeons and raids
  local groups, byName = {}, {}
  for _, row in ipairs(rows) do
    local g = byName[row.group]
    if not g then g = { name = row.group, rows = {} }; byName[row.group] = g; groups[#groups + 1] = g end
    g.rows[#g.rows + 1] = row
  end
  local function gRank(g)
    if g.name == LV.GROUP_DUNGEONS then return 3 end
    if g.name == LV.GROUP_OTHER then return 2 end
    return 1
  end
  local firstRank = {}
  for i, g in ipairs(groups) do firstRank[g] = i end
  table.sort(groups, function(a, b)
    local ra, rb = gRank(a), gRank(b)
    if ra ~= rb then return ra < rb end
    return firstRank[a] < firstRank[b]
  end)
  -- the flat list
  local items = {}
  for _, g in ipairs(groups) do
    items[#items + 1] = { kind = "group", name = g.name, n = #g.rows }
    for _, row in ipairs(g.rows) do
      items[#items + 1] = { kind = "zone", row = row }
      if opts.open and opts.open[row.key] then
        local qs = questList(row, env, mode)
        for i = 1, min(LV.SHOW, #qs) do
          items[#items + 1] = { kind = "quest", id = qs[i].id, state = qs[i].state, zone = row.key }
        end
        if #qs > LV.SHOW then items[#items + 1] = { kind = "qmore", zone = row.key, n = #qs - LV.SHOW } end
      end
    end
  end
  if not counting then
    if #rows == 0 then
      items[#items + 1] = { kind = "empty", text = L and (mode == "near"
        and ("Nothing to take within " .. LV.NEAR .. " levels of yours. \"Everything I can take\" lists the rest.")
        or "Nothing you can take now.") or "Your level is not known yet." }
    end
    if #hidden > 0 then
      items[#items + 1] = { kind = "more", n = #hidden, open = opts.showMore == true }
      if opts.showMore then
        for _, row in ipairs(hidden) do
          if not row.lo then row.lo, row.hi = rangeOf(row.key, side) end
          row.dist = distance(L, row.lo, row.hi)
        end
        table.sort(hidden, before)
        for _, row in ipairs(hidden) do items[#items + 1] = { kind = "zone", row = row, quiet = true } end
      end
    end
  end
  return { rows = rows, hidden = hidden, dungeonsHidden = dHidden, groups = groups, items = items, near = nearN,
    take = takeN, counting = counting == true, mode = mode, level = L, noHome = noHome, otherLeft = otherN }
end

---------------------------------------------------------------------------------------------------------------
-- The walk: Now.atLevel a slice a frame while shown
---------------------------------------------------------------------------------------------------------------

LV.walk = LV.walk or {}
local W = LV.walk
W.byZone, W.acc, W.nxt, W.done, W.started = {}, nil, 1, false, false
W.env, W.sig, W.ver, W.waiting, W.shown, W.stale = false, false, false, false, false, true
W.frames, W.ms, W.judged, W.pairs, W.runs, W.most, W.why, W.timer = 0, 0, 0, 0, 0, 0, "", "not yet"

-- What decides what can be taken: level, side, the log's quest ids, the done set, every mark (not only "ignore"),
-- reputation and skills (review V14: those three were missing). A table's own values are read one level deep.
local function flat(t)
  if not isTable(t) then return tostring(t) end
  local parts = {}
  for k, v in pairs(t) do
    local s
    if isTable(v) then
      local sub = {}
      for k2, v2 in pairs(v) do
        local tv = type(v2)
        if tv == "number" or tv == "string" or tv == "boolean" then sub[#sub + 1] = tostring(k2) .. "=" .. tostring(v2) end
      end
      table.sort(sub)
      s = "{" .. table.concat(sub, ",") .. "}"
    else
      s = tostring(v)
    end
    parts[#parts + 1] = tostring(k) .. "=" .. s
  end
  table.sort(parts)
  return table.concat(parts, ";")
end
local function sigOf(env)
  local ids = {}
  for id in pairs(isTable(env.log) and env.log or {}) do ids[#ids + 1] = tonumber(id) or 0 end
  table.sort(ids)
  local dn, dsum = 0, 0
  for id in pairs(isTable(env.done) and env.done or {}) do dn = dn + 1; dsum = (dsum + (tonumber(id) or 0)) % 2147483647 end
  return tostring(env.level) .. "|" .. tostring(env.side) .. "|" .. table.concat(ids, ",") .. "|" .. dn .. ":" .. dsum
    .. "|" .. flat(env.mark) .. "|" .. flat(env.rep) .. "|" .. flat(env.skill)
    .. "|" .. tostring(env.showNotInGame == true)     -- the "not in the game yet" switch (P2-055): a new walk
end
LV.sigOf = sigOf

local redraw   -- defined with the drawing
local schedule

-- A recount keeps the rows shown (W.held: the last whole walk and its env) until the new walk is whole (review V3):
-- the list does not refill from the top, the "N more zones" line stays, the scroll place is kept.
function LV.restart(why)
  local env = envNow()
  if W.done and W.started and next(W.byZone or {}) ~= nil then W.held = { byZone = W.byZone, env = W.env } end
  W.envNext = nil
  W.env, W.sig, W.ver = env, sigOf(env), envVersion()
  W.byZone, W.acc, W.nxt, W.done, W.started = {}, nil, 1, false, true
  W.frames, W.ms, W.judged, W.most, W.stale = 0, 0, 0, 0, false
  W.runs = W.runs + 1
  W.why = why or "asked"
  W.t0 = clock()
  local zq = NS.Now and isFn(NS.Now.zoneQuests) and NS.Now.zoneQuests(env.side) or {}
  W.pairs = #zq
  if W.shown then schedule() end
end

-- One slice. -> true when the walk is whole
function LV.step(budget)
  if W.done then return true end
  if not W.started then LV.restart("first look") end
  local Now = NS.Now
  if not (Now and isFn(Now.atLevel)) then W.done = true; W.why = "Now.atLevel missing"; return true end
  local before0 = W.acc and W.acc.judged or 0
  local t = clock()
  local ok, res, nxt = pcall(Now.atLevel, W.env, W.nxt, budget or LV.BUDGET, W.acc, { hideIgnored = true })
  W.ms = W.ms + (clock() - t)
  W.frames = W.frames + 1
  if not ok then
    W.done, W.why = true, "Now.atLevel failed: " .. tostring(res)
    if isFn(NS.caught) then NS.caught("At my level's count", res) end
    return true
  end
  if nxt then
    W.acc, W.nxt = res, nxt
    W.byZone = res.byZone or {}
    local j = (res.judged or 0) - before0
    if j > W.most then W.most = j end
    W.judged = res.judged or 0
    return false
  end
  local by = {}
  for _, row in ipairs(res) do by[row.zoneKey] = row end
  local j = (res.judged or 0) - before0
  if j > W.most then W.most = j end
  W.judged = res.judged or 0
  W.byZone, W.acc, W.nxt, W.done = by, nil, nil, true
  W.held = nil
  if W.envNext then W.env, W.envNext = W.envNext, nil end     -- a state moved mid-walk: the env of now from here
  W.wall = clock() - (W.t0 or clock())
  return true
end

local driver = false
local function tick()
  W.waiting = false
  if not W.shown then return end
  LV.step(LV.BUDGET)
  redraw()
  if not W.done then schedule() end
end
LV.tick = tick

function schedule()
  if W.waiting or W.done then return end
  W.waiting = true
  if isFn(NS.after) and NS.after(0, tick) then W.timer = "C_Timer" return end
  if driver == false and isFn(CreateFrame) then
    local ok, f = pcall(CreateFrame, "Frame")
    driver = ok and isTable(f) and f or nil
  end
  if driver and isFn(driver.SetScript) then
    W.timer = "a frame of ours"
    driver:SetScript("OnUpdate", function(self)
      self:SetScript("OnUpdate", nil)
      tick()
    end)
    return
  end
  -- nothing can wait for a frame: the whole walk now
  W.timer = "none: counted at once"
  W.waiting = false
  for _ = 1, 100000 do if LV.step(LV.BUDGET) then break end end
  redraw()
end
LV.schedule = schedule

-- The whole walk now (chat, status): no frame waits
function LV.computeNow()
  if not W.started or W.stale then LV.restart("asked in chat") end
  for _ = 1, 100000 do if LV.step(LV.BUDGET) then break end end
end

-- Did the character change in a way that matters? Called a frame after the game's events and on every paint.
function LV.check()
  local v = envVersion()
  if W.started and v ~= nil and v == W.ver then return false end
  local env = envNow()
  local s = sigOf(env)
  W.ver = v
  if not W.started or s ~= W.sig then
    if W.shown then LV.restart(W.started and "level, log or done changed" or "first look")
    else W.stale = true end
    return true
  end
  -- the same quests; a state (ready) may have moved: repaint only. Mid-walk the walk keeps its env (review V14:
  -- one walk judged against two envs) and the new one is taken when it is whole.
  if W.done or not W.started then W.env = env else W.envNext = env end
  return false
end

local checking = false
local function soon()
  if not W.shown then W.stale = W.stale or W.started; return end
  if checking then return end
  checking = true
  local function run()
    checking = false
    if LV.check() then redraw() elseif W.shown then redraw() end
  end
  if not (isFn(NS.after) and NS.after(0, run)) then run() end
end
LV.soon = soon

LV.EVENTS = { "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
  "PLAYER_ENTERING_WORLD" }
LV.heard = {}
if isFn(NS.on) then
  for _, e in ipairs(LV.EVENTS) do
    LV.heard[e] = NS.on(e, function()
      -- QUEST_LOG_UPDATE comes often: while hidden only a flag is set (the check runs on the next show)
      if W.shown then soon() elseif W.started then W.stale = true end
    end)
  end
end
if NS.Counts and isFn(NS.Counts.onChange) then
  NS.Counts.onChange(function() if W.shown then redraw() end end)
end

---------------------------------------------------------------------------------------------------------------
-- Going places: the shell's contract, else the window's own calls
---------------------------------------------------------------------------------------------------------------

LV.went = {}
local function caught(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and isFn(NS.caught) then NS.caught(where, err) end
  return ok, err
end

function LV.openZone(key)
  local Win = NS.Window
  LV.went[#LV.went + 1] = "zone " .. tostring(key)
  if isTable(Win) and isFn(Win.openZone) then return Win.openZone(key) end
  if isTable(Win) and isFn(Win.setZone) then
    if isFn(Win.toggle) then Win.toggle(true) end
    return Win.setZone(key)
  end
  NS.print("the window cannot open " .. tostring(key) .. " here.")
end

function LV.openQuest(id)
  local Win = NS.Window
  LV.went[#LV.went + 1] = "quest " .. tostring(id)
  if isTable(Win) and isFn(Win.openQuest) then return Win.openQuest(id) end
  if isTable(Win) and isFn(Win.open) then
    if isFn(Win.toggle) then Win.toggle(true) end
    return Win.open(id)
  end
  NS.print("the window cannot open quest " .. tostring(id) .. " here.")
end

function LV.toggleOpen(key)
  if not key then return end
  S.open[key] = not S.open[key] or nil
  redraw()
end

function LV.setMode(mode)
  S.mode = mode == "all" and "all" or "near"
  redraw()
end
function LV.setHideDungeons(on) S.hideDungeons = on == true; redraw() end
function LV.setShowMore(on) S.showMore = on == true; redraw() end

---------------------------------------------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------------------------------------------

local function rangeText(row)
  if type(row.lo) ~= "number" then return nil end
  if row.lo == row.hi then return "level " .. row.lo end
  return "levels " .. row.lo .. " to " .. row.hi
end
LV.rangeText = rangeText

function LV.nameLine(row)
  local parts = {}
  if row.word then parts[#parts + 1] = row.word end
  local rt = rangeText(row)
  if rt then parts[#parts + 1] = rt end
  return row.name, #parts > 0 and table.concat(parts, " \194\183 ") or nil
end

function LV.doneText(key)
  local Counts = NS.Counts
  if not (Counts and isFn(Counts.zone)) then return nil end
  local ok, c = pcall(Counts.zone, key)
  if ok and isTable(c) then return c end
  return nil
end

local STATE_WORD = { ready = "ready", active = "in log", open = "can take" }
LV.STATE_WORD = STATE_WORD

function LV.questName(id, env)
  local M = NS.Model
  local q = Q(id, env and env.side)
  local name = (q and q.name) or ("quest " .. tostring(id))
  local N = NS.Names
  local done = false
  if isTable(N) and isFn(N.questTagged) then           -- the client's title (review V15), tagged as Model's
    local ok, t = pcall(N.questTagged, id, env)
    if ok and type(t) == "string" and t ~= "" then name, done = t, true end
  end
  if not done and M and isFn(M.taggedName) then
    local ok, t = pcall(M.taggedName, id, env)
    if ok and type(t) == "string" then name = t end
  end
  local lv = q and q.level
  local prefix = type(lv) == "number" and (lv < 0 and "[any] " or ("[" .. lv .. "] ")) or ""
  return prefix .. name, q
end

local function qColour(q, env, state)
  local R = NS.Rules
  if not (q and R and isFn(R.colour)) then return C().text end
  local ok, key = pcall(R.colour, q, env, state)
  if not ok then return C().text end
  if key == "gold" then return C().gold end
  if key == "white" then return C().text end
  if key == "dim" then return C().dim end
  local okC, r, g, b = pcall(NS.Skin.colour, key)
  if okC and type(r) == "number" then return { r, g, b } end
  if okC and isTable(r) then return r end
  return C().text
end

-- the head's second line
function LV.headLine(m)
  local env = W.env or {}
  local bits = {}
  if type(env.level) == "number" then bits[#bits + 1] = "Level " .. env.level end
  if not W.done and W.held then
    local n = m and #m.rows or 0
    bits[#bits + 1] = (n == 1 and "1 zone with something for you" or (n .. " zones with something for you"))
      .. " (updating ...)"
  elseif not W.done then
    local pct = W.pairs > 0 and floor(100 * min(1, (W.nxt or 1) / W.pairs)) or 0
    bits[#bits + 1] = "counting ... " .. pct .. "%"
  else
    local n = m and #m.rows or 0
    bits[#bits + 1] = n == 1 and "1 zone with something for you" or (n .. " zones with something for you")
    if m and m.dungeonsHidden > 0 then bits[#bits + 1] = m.dungeonsHidden .. " dungeons hidden" end
  end
  if not LV.OTHER_SIDE then bits[#bits + 1] = "the other faction's quests left out" end
  return table.concat(bits, " \194\183 ")
end

---------------------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------------------

LV.view = LV.view or {}
local V = LV.view
local o = false    -- the built view: frames of ours, kept in this table (never on a frame)

local function safeClick(where, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok and isFn(NS.caught) then NS.caught(where, err) end
  end
end

local function rowFrame(list)
  local K, c = NS.Skin, C()
  local b = CreateFrame("Button", nil, list)
  local r = { b = b }
  r.bg = K.rect(b, c.card, "BACKGROUND")
  call(r.bg, "SetAllPoints", b)
  r.hl = K.rect(b, c.cardHover, "HIGHLIGHT")
  call(r.hl, "SetAllPoints", b)
  r.rule = K.rect(b, c.line, "BORDER")
  call(r.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(r.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(r.rule, "SetHeight", 1)
  r.fold, r.foldFs = K.link(b, "line", c.gold, function() LV.toggleOpen(r.item and r.item.row and r.item.row.key) end)
  r.name = K.text(b, "line", c.text)
  r.cols = {}
  local Z = LV.SIZE
  r.track = K.rect(b, c.track, "ARTWORK")
  r.fill = K.rect(b, c.gold, "ARTWORK", 1)
  call(r.track, "SetSize", Z.barW, Z.barH)
  call(r.track, "SetPoint", "RIGHT", b, "RIGHT", -8, 0)
  call(r.fill, "SetPoint", "LEFT", r.track, "LEFT", 0, 0)
  call(r.fill, "SetHeight", Z.barH)
  local widths = { Z.doneW, Z.numW, Z.numW, Z.numW }    -- done, ready, log, take (right to left)
  local prev, prevPoint = r.track, "LEFT"
  for i, wd in ipairs(widths) do
    local fs = K.text(b, i == 1 and "count" or "count", c.text)
    call(fs, "SetJustifyH", "RIGHT")
    call(fs, "SetWidth", wd)
    call(fs, "SetPoint", "RIGHT", prev, prevPoint, -Z.gap, 0)
    r.cols[i] = fs
    prev, prevPoint = fs, "LEFT"
  end
  if isFn(b.SetScript) then
    call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", safeClick("At my level: a row's click", function(_, button) LV.rowClick(r, button) end))
    b:SetScript("OnEnter", safeClick("At my level: a row's tooltip", function() LV.rowTip(r) end))
    b:SetScript("OnLeave", function() pcall(NS.Skin.tipHide) end)
  end
  return r
end

function LV.rowClick(r, button)
  local it = r.item
  if not it then return end
  if it.kind == "zone" then return LV.openZone(it.row.key) end
  if it.kind == "quest" then return LV.openQuest(it.id) end
  if it.kind == "qmore" then return LV.openZone(it.zone) end
  if it.kind == "more" then return LV.setShowMore(not S.showMore) end
end

function LV.rowTip(r)
  local it = r.item
  if not it then return end
  local lines
  if it.kind == "zone" then
    local row = it.row
    lines = { row.name }
    if row.word then lines[#lines + 1] = row.word end
    local rt = rangeText(row)
    if rt then lines[#lines + 1] = "Most of its quests: " .. rt end
    lines[#lines + 1] = "You can take " .. row.near .. " within " .. LV.NEAR .. " levels of yours, " .. row.take .. " in all"
    lines[#lines + 1] = "In your log there: " .. row.log .. ", ready to hand in: " .. row.ready
    local c = LV.doneText(row.key)
    lines[#lines + 1] = c and ("Done: " .. c.done .. " of " .. c.total) or "Done: still counting"
    lines[#lines + 1] = "Click: show this zone." .. ((row.has and not it.quiet) and " + or -: its quests here." or "")
  elseif it.kind == "quest" then
    lines = { (LV.questName(it.id, W.env or {})), STATE_WORD[it.state] or "", "Click: open this quest." }
  elseif it.kind == "qmore" then
    lines = { it.n .. " more", "Click: show the zone with all of them." }
  end
  if lines then pcall(NS.Skin.tipShow, r.b, lines) end
end

local function hideCols(r) for _, fs in ipairs(r.cols) do call(fs, "Hide") end end

local function paintRow(r, it, y, w, env)
  local K, c, Z = NS.Skin, C(), LV.SIZE
  local b = r.b
  r.item = it
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", o.list, "TOPLEFT", 0, -y)
  call(b, "SetWidth", w)
  call(b, "Show")
  call(r.name, "ClearAllPoints")
  call(r.foldFs, "ClearAllPoints")
  call(r.fold, "Hide")
  call(r.track, "Hide"); call(r.fill, "Hide")
  hideCols(r)
  call(r.rule, "Show")
  local rec = { kind = it.kind }
  if it.kind == "group" then
    call(b, "SetHeight", Z.groupH)
    K.fill(r.bg, c.bar)
    K.font(r.name, "head")
    K.ink(r.name, c.gold)
    call(r.name, "SetPoint", "LEFT", b, "LEFT", 10, 0)
    call(r.name, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    local t = it.name .. "  " .. ink(c.dim, it.n == 1 and "1 zone" or (it.n .. " zones"))
    call(r.name, "SetText", t)
    rec.text = it.name
    rec.n = it.n
    return Z.groupH, rec
  end
  K.font(r.name, "line")
  if it.kind == "zone" then
    local row = it.row
    call(b, "SetHeight", Z.rowH)
    K.fill(r.bg, it.quiet and c.panel or c.card)
    -- the fold sign, only for a zone that has quests to list
    if row.has and not it.quiet then
      call(r.foldFs, "SetPoint", "LEFT", b, "LEFT", 10, 0)
      call(r.foldFs, "SetText", S.open[row.key] and "-" or "+")
      call(r.fold, "Show")
    end
    call(r.name, "SetPoint", "LEFT", b, "LEFT", Z.indent, 0)
    call(r.name, "SetPoint", "RIGHT", r.cols[4], "LEFT", -8, 0)
    local name, extra = LV.nameLine(row)
    K.ink(r.name, it.quiet and c.dim or c.text)
    call(r.name, "SetText", name .. (extra and ("  " .. ink(c.dim, extra)) or ""))
    local function num(fs, n, quietOn)
      call(fs, "SetText", tostring(n))
      K.ink(fs, (n == 0 or quietOn) and c.faint or c.text)
      call(fs, "Show")
    end
    num(r.cols[4], row.shownTake, it.quiet)
    num(r.cols[3], row.log, it.quiet)
    num(r.cols[2], row.ready, it.quiet)
    if row.ready > 0 and not it.quiet then K.ink(r.cols[2], c.gold) end
    local cnt = LV.doneText(row.key)
    local dfs = r.cols[1]
    call(dfs, "Show")
    call(r.track, "Show")
    if cnt then
      call(dfs, "SetText", cnt.done .. " / " .. cnt.total)
      K.ink(dfs, c.dim)
      if cnt.total > 0 and cnt.done > 0 then
        call(r.fill, "SetWidth", max(1, floor(Z.barW * min(1, cnt.done / cnt.total))))
        call(r.fill, "Show")
      end
    else
      call(dfs, "SetText", "-")
      K.ink(dfs, c.faint)
    end
    rec.key, rec.text, rec.extra, rec.take, rec.log, rec.ready = row.key, name, extra, row.shownTake, row.log, row.ready
    rec.done = cnt and (cnt.done .. " / " .. cnt.total) or "-"
    rec.fold = (row.has and not it.quiet) and (S.open[row.key] and "-" or "+") or nil
    rec.quiet = it.quiet == true
    rec.rank = row.rank
    return Z.rowH, rec
  end
  call(r.rule, "Hide")
  if it.kind == "quest" then
    call(b, "SetHeight", Z.questH)
    K.fill(r.bg, c.panel)
    local text, q = LV.questName(it.id, env)
    call(r.name, "SetPoint", "LEFT", b, "LEFT", Z.indent + 16, 0)
    call(r.name, "SetPoint", "RIGHT", r.cols[2], "LEFT", -8, 0)
    K.ink(r.name, qColour(q, env, it.state))
    call(r.name, "SetText", text)
    local sfs = r.cols[1]
    call(sfs, "SetText", STATE_WORD[it.state] or "")
    K.ink(sfs, it.state == "ready" and c.gold or c.dim)
    call(sfs, "Show")
    rec.id, rec.text, rec.state = it.id, text, it.state
    return Z.questH, rec
  end
  if it.kind == "qmore" then
    call(b, "SetHeight", Z.questH)
    K.fill(r.bg, c.panel)
    call(r.name, "SetPoint", "LEFT", b, "LEFT", Z.indent + 16, 0)
    call(r.name, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    K.ink(r.name, c.gold)
    local t = "and " .. it.n .. " more: show the zone"
    call(r.name, "SetText", t)
    rec.text, rec.zone = t, it.zone
    return Z.questH, rec
  end
  if it.kind == "more" then
    call(b, "SetHeight", Z.moreH)
    K.fill(r.bg, c.bar)
    call(r.name, "SetPoint", "LEFT", b, "LEFT", 10, 0)
    call(r.name, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    K.ink(r.name, c.gold)
    local t = (it.open and "- " or "+ ") .. (it.n == 1 and "1 more zone has nothing for you now"
      or (it.n .. " more zones have nothing for you now"))
    call(r.name, "SetText", t)
    rec.text, rec.n, rec.open = t, it.n, it.open
    return Z.moreH, rec
  end
  -- empty
  call(b, "SetHeight", Z.moreH)
  K.fill(r.bg, c.panel)
  call(r.name, "SetPoint", "LEFT", b, "LEFT", 10, 0)
  call(r.name, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
  K.ink(r.name, c.dim)
  call(r.name, "SetText", it.text or "")
  rec.text = it.text
  return Z.moreH, rec
end

local function itemH(it)
  local Z = LV.SIZE
  if it.kind == "group" then return Z.groupH end
  if it.kind == "zone" then return Z.rowH end
  if it.kind == "quest" or it.kind == "qmore" then return Z.questH end
  return Z.moreH
end

function redraw()
  if not o then return end
  local by, env0, counting = W.byZone, W.env, not W.done
  if not W.done and W.held then by, env0, counting = W.held.byZone, W.held.env, false end   -- the rows shown before
  local m = LV.model(env0 or envNow(), by, S, counting)
  V.model = m
  V.head = LV.TITLE
  V.status = LV.headLine(m)
  call(o.sub, "SetText", V.status)
  NS.Skin.setOn(o.chipNear, S.mode == "near")
  NS.Skin.setOn(o.chipAll, S.mode == "all")
  NS.Skin.setOn(o.chipDung, S.hideDungeons == true)
  call(o.colTake, "SetText", S.mode == "all" and "Can take" or "Near you")
  local w = (o.w or 600) - LV.SIZE.scrollW - 4
  local listH = o.listH or 300
  local total = 0
  for _, it in ipairs(m.items) do total = total + itemH(it) end
  local maxOff = max(0, total - listH)
  o.off = max(0, min(o.off or 0, maxOff))
  local y, n, drawn = 0, 0, {}
  local env = env0 or {}
  for _, it in ipairs(m.items) do
    local h = itemH(it)
    if y + h > o.off and y < o.off + listH then
      n = n + 1
      local r = o.pool[n]
      if not r then r = rowFrame(o.list); o.pool[n] = r end
      local _, rec = paintRow(r, it, y - o.off, w, env)
      rec.top = y - o.off
      drawn[#drawn + 1] = rec
    end
    y = y + h
  end
  for i = n + 1, #o.pool do call(o.pool[i].b, "Hide"); o.pool[i].item = nil end
  V.items, V.total, V.off, V.maxOff = drawn, total, o.off, maxOff
  V.all = m.items
  if total > listH then
    local th = max(24, floor(listH * listH / total))
    local ty = floor((listH - th) * o.off / max(1, maxOff))
    call(o.track, "Show"); call(o.thumb, "Show")
    call(o.thumb, "ClearAllPoints")
    call(o.thumb, "SetPoint", "TOPRIGHT", o.list, "TOPRIGHT", 0, -ty)
    call(o.thumb, "SetSize", LV.SIZE.scrollW, max(8, th))
  else
    call(o.track, "Hide"); call(o.thumb, "Hide")
  end
  LV.paints = (LV.paints or 0) + 1
end
LV.redraw = function() redraw() end

function LV.scroll(delta)
  if not o then return end
  o.off = (o.off or 0) - (tonumber(delta) or 0) * LV.SIZE.rowH * LV.SIZE.wheel
  redraw()
end

-- build(parent) -> frame: the view's frame, a plain child of the parent (the shell's body)
function LV.build(parent)
  local K, c, Z = NS.Skin, C(), LV.SIZE
  local f = CreateFrame("Frame", nil, parent)
  o = { frame = f, pool = {}, off = 0 }
  LV.built = o
  local bg = K.rect(f, c.panel, "BACKGROUND")
  call(bg, "SetAllPoints", f)
  o.title = K.text(f, "zone", c.gold)
  call(o.title, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.pad, -12)
  call(o.title, "SetText", LV.TITLE)
  o.sub = K.text(f, "status", c.dim)
  call(o.sub, "SetPoint", "LEFT", o.title, "RIGHT", 14, 0)
  call(o.sub, "SetPoint", "RIGHT", f, "TOPRIGHT", -Z.pad, -21)
  o.chipNear = K.chip(f, "My level " .. LV.PM .. LV.NEAR, function() LV.setMode("near") end)
  K.place(o.chipNear, "TOPLEFT", f, "TOPLEFT", Z.pad, -40)
  o.chipAll = K.chip(f, "Everything I can take", function() LV.setMode("all") end)
  K.place(o.chipAll, "LEFT", o.chipNear, "RIGHT", 6, 0)
  o.chipDung = K.chip(f, "Hide dungeons", function() LV.setHideDungeons(not S.hideDungeons) end)
  K.place(o.chipDung, "LEFT", o.chipAll, "RIGHT", 14, 0)
  -- the column heads, in the same boxes as the rows' figures (anchored right to left from the bar)
  o.colBar = K.text(f, "small", c.dim)
  call(o.colBar, "SetJustifyH", "RIGHT")
  call(o.colBar, "SetWidth", Z.barW)
  call(o.colBar, "SetPoint", "BOTTOMRIGHT", f, "TOPRIGHT", -(Z.scrollW + 4 + 8), -(Z.headH - 3))
  call(o.colBar, "SetText", " ")
  local heads = { { "colDone", "Done", Z.doneW }, { "colReady", "Ready", Z.numW }, { "colLog", "In log", Z.numW },
    { "colTake", "Near you", Z.numW } }
  local prev = o.colBar
  for _, h in ipairs(heads) do
    local fs = K.text(f, "small", c.dim)
    call(fs, "SetJustifyH", "RIGHT")
    call(fs, "SetWidth", h[3])
    call(fs, "SetPoint", "BOTTOMRIGHT", prev, "BOTTOMLEFT", -Z.gap, 0)
    call(fs, "SetText", h[2])
    o[h[1]] = fs
    prev = fs
  end
  o.colZone = K.text(f, "small", c.dim)
  call(o.colZone, "SetPoint", "BOTTOMLEFT", f, "TOPLEFT", Z.indent, -(Z.headH - 3))
  call(o.colZone, "SetText", "Zone")
  local list = CreateFrame("Frame", nil, f)
  o.list = list
  call(list, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -Z.headH)
  call(list, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  o.clips = (isFn(list.SetClipsChildren) and pcall(list.SetClipsChildren, list, true)) == true
  call(list, "EnableMouseWheel", true)
  if isFn(list.SetScript) then
    list:SetScript("OnMouseWheel", safeClick("At my level: the wheel", function(_, d) LV.scroll(d) end))
  end
  o.track = K.rect(list, c.track, "BACKGROUND", 1)
  call(o.track, "SetPoint", "TOPRIGHT", list, "TOPRIGHT", 0, 0)
  call(o.track, "SetPoint", "BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
  call(o.track, "SetWidth", Z.scrollW)
  o.thumb = K.rect(list, c.scroll, "ARTWORK", 1)
  return f
end

function LV.layout(frame, w, h)
  if not o then return end
  w, h = tonumber(w) or 600, tonumber(h) or 400
  o.w, o.h = w, h
  o.listH = max(40, h - LV.SIZE.headH)
  call(frame or o.frame, "SetSize", w, h)
  redraw()
end

function LV.paint()
  if not o then return end
  if LV.check() then end
  redraw()
end

function LV.onShow()
  W.shown = true
  if not W.started or W.stale then LV.restart(W.started and "shown again after a change" or "first look")
  else
    LV.check()
    if not W.done then schedule() end
  end
  redraw()
end

function LV.onHide()
  W.shown = false
  pcall(NS.Skin.tipHide)
end

-- The view in a frame of ours (no shell): built, laid out and shown. -> frame
function LV.mount(parent, w, h)
  local f = LV.build(parent)
  call(f, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
  LV.layout(f, w, h)
  LV.onShow()
  return f
end

---------------------------------------------------------------------------------------------------------------
-- Registering with the shell (wave C contract: NS.Window.view{ ... })
---------------------------------------------------------------------------------------------------------------

local function callable(v)
  if isFn(v) then return true end
  local mt = isTable(v) and getmetatable(v)
  return isTable(mt) and isFn(rawget(mt, "__call"))
end

LV.registered, LV.registerWhy = false, "not tried"
function LV.register()
  if LV.registered then return true end
  local Win = NS.Window
  if not (isTable(Win) and callable(Win.view)) then
    LV.registerWhy = "the window has no view host (NS.Window.view is not a function)"
    return false, LV.registerWhy
  end
  local ok, err = pcall(Win.view, { key = LV.KEY, title = LV.TITLE, order = LV.ORDER,
    build = function(parent) return LV.build(parent) end,
    layout = function(frame, w, h) return LV.layout(frame, w, h) end,
    paint = function(frame, scopes, env) return LV.paint(frame, scopes, env) end,
    onShow = function() return LV.onShow() end,
    onHide = function() return LV.onHide() end })
  if not ok then
    LV.registerWhy = "NS.Window.view refused it: " .. tostring(err)
    return false, LV.registerWhy
  end
  LV.registered, LV.registerWhy = true, "registered with the window"
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Chat: /candle level, /candle level print [all]
---------------------------------------------------------------------------------------------------------------

LV.CHAT_ROWS = 20
function LV.lines(opts)
  LV.computeNow()
  opts = opts or { mode = S.mode, hideDungeons = S.hideDungeons }
  local env = W.env or {}
  local m = LV.model(env, W.byZone, { mode = opts.mode, hideDungeons = opts.hideDungeons, open = {} }, false)
  local out = { "At my level" .. (type(env.level) == "number" and (" (level " .. env.level .. ")") or "") .. ": "
    .. #m.rows .. " zones, " .. (m.mode == "all" and "everything you can take" or ("quests within " .. LV.NEAR .. " levels")) }
  local shown = 0
  for _, g in ipairs(m.groups) do
    if shown >= LV.CHAT_ROWS then break end
    out[#out + 1] = g.name .. ":"
    for _, row in ipairs(g.rows) do
      if shown >= LV.CHAT_ROWS then break end
      shown = shown + 1
      local _, extra = LV.nameLine(row)
      local c = LV.doneText(row.key)
      out[#out + 1] = "  " .. row.name .. (extra and (" (" .. extra .. ")") or "") .. ": can take " .. row.shownTake
        .. ", in log " .. row.log .. ", ready " .. row.ready .. ", done " .. (c and (c.done .. " / " .. c.total) or "-")
    end
  end
  if #m.rows > shown then out[#out + 1] = "... and " .. (#m.rows - shown) .. " more zones" end
  out[#out + 1] = #m.hidden .. " more zones have nothing for you now."
  return out
end

function LV.statusLines()
  local out = {}
  out[#out + 1] = "At my level: " .. tostring(LV.registerWhy) .. (W.shown and "; shown" or "; not shown")
  if not W.started then
    out[#out + 1] = "count: not started (it starts when the view is shown, or with /candle level print)"
  elseif W.done then
    out[#out + 1] = string.format("count: whole, %d pairs judged in %d slices of at most %d (budget %d), %.1f ms of work, %.1f ms from start to end, run %d (%s)",
      W.judged, W.frames, W.most, LV.BUDGET, W.ms, W.wall or 0, W.runs, W.why)
  else
    out[#out + 1] = string.format("count: counting, pair %d of %d after %d slices, %.1f ms so far (%s)",
      W.nxt or 0, W.pairs, W.frames, W.ms, W.why)
  end
  if W.stale then out[#out + 1] = "count: the character changed while hidden; it starts again on the next show" end
  local m = LV.model(W.env or envNow(), W.byZone, S, not W.done)
  out[#out + 1] = "rows: " .. #m.rows .. " zones (" .. (S.mode == "all" and "everything I can take" or ("my level " .. LV.PM .. LV.NEAR))
    .. (S.hideDungeons and ", dungeons hidden: " .. m.dungeonsHidden or "") .. "), " .. #m.hidden .. " with nothing for you now, "
    .. #m.groups .. " groups; held quests with no zone in the data: " .. m.noHome
  local Counts = NS.Counts
  if Counts and isFn(Counts.progress) then
    local okP, a, b = pcall(Counts.progress)
    local ready, waiting = 0, 0
    for _, row in ipairs(m.rows) do
      local st = Counts.zone and select(2, pcall(Counts.zone, row.key))
      if isTable(st) then ready = ready + 1 else waiting = waiting + 1 end
    end
    out[#out + 1] = "Counts: " .. (okP and (tostring(a) .. " of " .. tostring(b) .. " zones counted") or "progress not readable")
      .. "; of the rows: " .. ready .. " with done / total, " .. waiting .. " still counting"
  else
    out[#out + 1] = "Counts: not loaded (done / total shows a dash)"
  end
  local Win = NS.Window
  out[#out + 1] = "going places: zone by " .. ((isTable(Win) and isFn(Win.openZone)) and "NS.Window.openZone"
    or ((isTable(Win) and isFn(Win.setZone)) and "NS.Window.setZone (no openZone)" or "nothing"))
    .. ", quest by " .. ((isTable(Win) and isFn(Win.openQuest)) and "NS.Window.openQuest"
    or ((isTable(Win) and isFn(Win.open)) and "NS.Window.open (no openQuest)" or "nothing"))
  local refused = {}
  for _, e in ipairs(LV.EVENTS) do if LV.heard[e] == false then refused[#refused + 1] = e end end
  out[#out + 1] = "timer: " .. tostring(W.timer) .. "; events: " .. (#refused == 0 and "all heard" or ("refused " .. table.concat(refused, ", ")))
  return out
end

local function command(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" and LV.registered then
    local Win = NS.Window
    local st = isTable(Win) and Win.state
    if isTable(st) and isFn(st.setView) then
      if isFn(Win.toggle) then Win.toggle(true) end
      st:setView(LV.KEY)
      return
    end
  end
  local opts = { mode = S.mode, hideDungeons = S.hideDungeons }
  if rest == "print all" or rest == "all" then opts.mode = "all" end
  for _, l in ipairs(LV.lines(opts)) do NS.print(l) end
end
LV.command = command

if isFn(NS.command) then
  NS.command("level", command, "zones with something for you now (level print [all])")
end

LV.register()
if isFn(NS.onStart) then NS.onStart(function() LV.register() end) end

-- The Book uses the page's scroll frame for the zones and WikiList's own
-- scroll and keyboard controls inside each open zone. No change to the map.
local metrics = { "range", "now", "level", "earlier", "other" }
local labels = { name = "Zone", range = "In range", now = "Take now", level = "More levels",
  earlier = "Earlier quests", other = "Other", money = "Coin now" }
local groupNames = { zone = "World zones", dungeon = "Dungeons and raids",
  battleground = "Battlegrounds", category = "Other groups" }
local scopes = { "All zones", "World & other", "Dungeons" }
local function amount(set, cash)
  if not set then return "?" end
  local n = cash and set.money or set.xp
  local unknown = (cash and set.moneyUnknown or set.xpUnknown) > 0
  if n == 0 and unknown then return "?" end
  local text = cash and NS.WikiList.money(n) or NS.WikiList.num(n)
  return text .. (unknown and "+" or "") .. (cash and "" or " XP")
end

local function filterZones(book, state)
  local grouped, total = {}, { n = 0, both = 0 }
  local fold = NS.Names and NS.Names.fold or string.lower
  local query = fold(state.query or "") or ""
  for _, k in ipairs(metrics) do
    if k == "now" or (book and book.low) then
      total[k] = { n = 0, xp = 0, xpUnknown = 0, money = 0, moneyUnknown = 0 }
    end
  end
  for _, z in ipairs(book and book.zones or {}) do
    if (state.scope == 1 or (state.scope == 3) == (z.group == "dungeon"))
        and (fold(z.name) or ""):find(query, 1, true) then
      local group = grouped[z.group] or {}
      grouped[z.group], group[#group + 1] = group, z
      total.n, total.both = total.n + 1, total.both + z.both
      for _, key in ipairs(metrics) do
        for k, n in pairs(total[key] or {}) do total[key][k] = n + (z[key][k] or 0) end
      end
    end
  end
  local function value(z)
    if state.sort == "name" then return z.name end
    if state.sort == "money" then return z.now.money end
    return z[state.sort] and z[state.sort].xp or 0
  end
  local rows = {}
  for _, k in ipairs({ "zone", "dungeon", "battleground", "category" }) do
    local group = grouped[k] or {}
    table.sort(group, function(a, b)
      local x, y = value(a), value(b)
      if x ~= y then return (x > y) == state.desc end
      if a.name ~= b.name then return a.name < b.name end
      return a.key < b.key
    end)
    for _, z in ipairs(group) do rows[#rows + 1] = z end
  end
  return total, rows, grouped
end

local function position(widget, parent, x, y, w, h)
  call(widget, "ClearAllPoints")
  call(widget, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -y)
  call(widget, "SetSize", w, h)
  call(widget, "Show")
end

local function button(parent, fn, title)
  local b = CreateFrame("Button", nil, parent)
  local K, c = NS.Skin, NS.Skin.MIDNIGHT
  call(K.rect(b, c.pgLink, "HIGHLIGHT", nil, .16), "SetAllPoints", b)
  call(b, "SetScript", "OnClick", safeClick("At my level", fn))
  if title then
    K.edge(b, c.hubLine)
    local fs = K.text(b, "small", c.hubGold)
    call(fs, "SetPoint", "CENTER", b, "CENTER", 0, 0)
    call(fs, "SetText", title)
    return b, fs
  end
  return b
end

local function preferred(z)
  for _, k in ipairs({ "now", "level", "earlier", "other" }) do
    if z[k] and z[k].n > 0 then return k end
  end
  return "now"
end

local function makeHeader(page)
  local K, c = NS.Skin, NS.Skin.MIDNIGHT
  local frame = CreateFrame("Frame", nil, page.head)
  call(frame, "SetAllPoints", page.head)
  local ui = { frame = frame, totalCells = {} }
  ui.band, ui.title = K.text(frame, "small", c.hubText), K.text(frame, "small", c.pgLink)
  ui.rule = K.rect(frame, c.hubLine2)
  ui.bg = K.rect(frame, c.hubPanel2)
  local function update(reset)
    page:savePlace()
    if reset then
      page.scroll, page.pendingScroll, ui.state.selected, ui.state.column = 0, nil, nil, nil
    end
    page:Layout()
  end
  ui.update = update
  ui.strip = NS.WikiList.headingStrip(frame, function()
    local state, k = ui.state, ui.strip.sortKey
    if state.sort ~= k then state.desc = k ~= "name" else state.desc = not state.desc end
    state.sort = k
    update(true)
  end)
  ui.strip.pal = NS.WikiList.palette("hub", true)
  ui.collapse = button(frame, function() ui.state.open = {} update(true) end, "Collapse all")
  ui.scope, ui.scopeText = button(frame, function()
    ui.state.scope = ui.state.scope % #scopes + 1
    update(true)
  end, scopes[1])
  local box = K.editBox(frame, "input", 155, 22, c)
  ui.find = box
  ui.hint = K.text(box, "small", c.hubDim)
  call(ui.hint, "SetPoint", "LEFT", box, "LEFT", 5, 0)
  call(ui.hint, "SetText", "Filter zones")
  call(box, "SetMaxLetters", 64)
  call(box, "SetScript", "OnTextChanged", safeClick("Filtering zones", function(_, user)
    if not user then return end
    local ok, text = call(box, "GetText")
    if ok then ui.state.query = text update(true) end
  end))
  call(box, "SetScript", "OnEscapePressed", function() call(box, "ClearFocus") end)
  call(box, "SetScript", "OnEditFocusLost", function() ui.typing = false end)
  call(box, "SetScript", "OnEditFocusGained", function() ui.typing = true end)
  call(box, "SetScript", "OnHide", function() if ui.typing then call(box, "ClearFocus") end end)
  local function reveal(key)
    local rec = ui.byKey[key]
    if not rec then return end
    if rec.y < page.scroll then page:ScrollTo(rec.y)
    elseif rec.bottom > page.scroll + page.h - page.headH then
      page:ScrollTo(min(rec.y, rec.bottom - page.h + page.headH))
    end
  end
  function ui.toggle(z, key)
    local s = ui.state
    if key == "name" then key = not s.open[z.key] and preferred(z) or nil end
    if key and key ~= "money" and not z[key] then return end
    if key == s.open[z.key] then key = nil end
    s.selected, s.open[z.key] = z.key, key
    update()
    reveal(z.key)
  end
  local move = safeClick("Choosing a zone", function(_, key)
    local rows, state = ui.rows, ui.state
    local current = ui.byKey[state.selected]
    local i = current and current.index or 0
    if key == "END" then i = #rows
    elseif key == "HOME" then i = 1
    elseif key == "DOWN" then i = i + 1
    elseif key == "UP" then i = i - 1
    elseif key == "PAGEDOWN" then i = i + ui.pageSize
    elseif key == "PAGEUP" then i = i - ui.pageSize
    else return end
    local z = rows[max(1, min(i, #rows))]
    if z then state.selected = z.key update() reveal(z.key) end
  end)
  call(box, "SetScript", "OnArrowPressed", move)
  call(box, "SetScript", "OnKeyDown", function(me, k)
    if k ~= "UP" and k ~= "DOWN" then move(me, k) end
  end)
  -- Tab cycles the metrics for the highlighted zone. Enter opens that
  -- column. Leave ordinary cursor keys to the text field.
  call(box, "SetScript", "OnTabPressed", safeClick("Choosing a column", function()
    local state = ui.state
    if not ui.rows[1] then return end
    state.selected = state.selected or ui.rows[1].key
    repeat
      state.column = (state.column or 1) % #ui.columns + 1
      local k = ui.columns[state.column].key
    until k == "name" or k == "money" or ui.total[k]
    update()
    reveal(state.selected)
  end))
  call(box, "SetScript", "OnEnterPressed", safeClick("Opening a zone", function()
    local sel = ui.byKey[ui.state.selected]
    local z = sel and sel.zone or ui.rows[1]
    if z then ui.toggle(z, ui.columns[ui.state.column or 1].key) end
  end))
  page.pools.offer, page.pools.offerToggle, ui.pool = {}, {}, {}
  ui.summary = CreateFrame("Frame", nil, frame)
  call(ui.summary, "SetPoint", "TOPLEFT", frame, "TOPLEFT", 0, -77)
  return ui
end

local function cell(parent, column, z, active, narrow, rec)
  local K, c = NS.Skin, NS.Skin.MIDNIGHT
  local key, width = column.key, column.w
  local x = column.x
  local total = not z.key
  local rowH = narrow and 35 or 22
  local fs, xp = rec.first, rec.second
  if not fs then
    fs, xp = K.text(parent, "line"), K.text(parent, "small")
    rec.first, rec.second = fs, xp
    rec.bg = K.rect(parent, c.hubGold, "BORDER", nil, .16)
    rec.divider = K.rect(parent, c.hubLine2, "BORDER", nil, .65)
  end
  if key ~= "name" then position(rec.divider, parent, x, 0, 1, rowH) else call(rec.divider, "Hide") end
  local label, value
  if key == "name" then
    if total then
      label = z.n .. " groups shown"
      if z.both > 0 then value = z.both .. " need both" end
    else label = (active and "-  " or "+  ") .. z.name end
  elseif key == "money" then label = amount(z.now, true)
  elseif z[key] then label, value = z[key].n, amount(z[key])
  else label = "?" end
  local split = value and narrow
  local colour = (active or key == "money" or (total and key == "name")) and c.hubGold
    or key == "name" and c.pgLink or key == "now" and c.hubGreen or c.hubText
  K.ink(fs, colour)
  call(fs, "SetJustifyH", key == "money" and "RIGHT" or "LEFT")
  call(fs, "SetText", tostring(label))
  position(fs, parent, x + 4, 0, width - 8, split and 17 or rowH)
  if value then
    K.ink(xp, (total or active or key == "now") and colour or c.hubDim)
    call(xp, "SetText", value)
    call(xp, "SetJustifyH", narrow and "LEFT" or "RIGHT")
    local pad = narrow and 4 or key == "name" and 108 or 30
    position(xp, parent, x + pad, split and 17 or 0, max(1, width - pad - 5), split and 17 or rowH)
  else call(xp, "Hide") end
  if active then position(rec.bg, parent, x, 0, width, rowH) else call(rec.bg, "Hide") end
end

function LV.offerHeader(page, model)
  local ui = page.offers or makeHeader(page)
  page.offers, page.view.offers = ui, ui
  local state, book = model.state, model.book
  if ui.book ~= book or not ui.sections then ui.book, ui.sections = book, {} end
  ui.state = state
  ui.total, ui.rows, ui.groups = filterZones(book, state)
  if state.initial and book then
    local z = book.byZone[state.initial]
    if z then state.selected, state.open[z.key], ui.initial = z.key, preferred(z), z.key end
    state.initial = nil
  end
  local w = page.w - NS.WikiPage.SIZE.scrollW - 8
  local narrow = w < 1010
  ui.narrow, ui.rowH = narrow, narrow and 35 or 22
  call(ui.frame, "Show")
  call(ui.summary, "SetSize", w + 4, ui.rowH)
  position(ui.find, ui.frame, w - 333, 15, 132, 23)
  if not ui.typing then call(ui.find, "SetText", state.query or "") end
  call(ui.hint, (state.query or "") == "" and "Show" or "Hide")
  position(ui.scope, ui.frame, w - 196, 15, 100, 23)
  call(ui.scopeText, "SetText", scopes[state.scope])
  position(ui.collapse, ui.frame, w - 91, 15, 95, 23)
  position(ui.band, ui.frame, 147, 8, 176, 19)
  position(ui.title, ui.frame, 147, 27, max(1, w - 486), 19)
  local band = book and book.low and ("In range · Levels " .. book.low .. "-" .. book.high) or "Range unconfirmed"
  call(ui.band, "SetText", model.pending and "Counting quests..." or band)
  local z = book and book.byZone[state.selected]
  local detail = z and (z.name .. " · " .. (z.range and z.range.n .. " of " .. z.now.n .. " in range" or z.now.n .. " now"))
  call(ui.title, "SetText", detail or "Take now includes all levels")
  ui.columns = {}
  local money = narrow and 109 or 125
  local each = floor((w - money - (narrow and 145 or 204)) / 5)
  local x = 4
  for _, key in ipairs({ "name", "range", "now", "level", "earlier", "other", "money" }) do
    local width = key == "name" and w - money - each * 5 or (key == "money" and money or each)
    local title = labels[key]
    local tip = key == "money" and "Coin now includes every known payout from Take now" or
      (labels[key] .. (key == "name" and "" or " · Sort by XP"))
    local col = { key = key, title = title, x = x, w = width, tipTitle = tip, align = key == "money" and "RIGHT" or "LEFT" }
    ui.columns[#ui.columns + 1], x = col, x + width
    ui.totalCells[key] = ui.totalCells[key] or {}
    cell(ui.summary, col, ui.total, false, narrow, ui.totalCells[key])
  end
  position(ui.rule, ui.frame, 4, 53, w, 1)
  position(ui.bg, ui.frame, 4, 77, w, ui.rowH)
  ui.strip.sortKey, ui.strip.desc = state.sort, state.desc
  ui.strip:Layout(ui.columns, 54, 23)
  return 79 + ui.rowH
end

local function makeZone(page, ui)
  local K, c = NS.Skin, NS.Skin.MIDNIGHT
  local frame = CreateFrame("Frame", nil, page.content)
  local rec = { frame = frame, cells = {}, buttons = {} }
  rec.bg = K.rect(frame, c.hubPanel)
  call(rec.bg, "SetAllPoints", frame)
  for _, col in ipairs(ui.columns) do
    local key = col.key
    local b = button(frame, function() ui.toggle(rec.zone, key) end)
    call(b, "SetScript", "OnEnter", safeClick("Zone totals", function()
      local z = rec.zone
      local text = labels[key]
      if key == "money" then text = "All offers · " .. amount(z.now, true)
      elseif key == "name" then text = "Expand or collapse this zone"
      elseif z[key] then text = text .. " · " .. z[key].n .. " quests · " .. amount(z[key])
      else text = "Next level's range is unconfirmed." end
      K.tipShow(b, { z.name, text })
    end))
    call(b, "SetScript", "OnLeave", K.tipHide)
    rec.buttons[key], rec.cells[key] = b, {}
  end
  return rec
end

local function foldedList(page, ui, model, z, key, y)
  local state = ui.state
  local outside = key == "earlier" and state.outside[z.key]
  local section = ui.sections[z.key]
  if not section or section.metric ~= key or section.outside ~= outside then
    section = NS.WikiQuest.offerList(model.book, z, key, outside)
    section.metric, section.outside = key, outside
    ui.sections[z.key] = section
  end
  local set = key == "money" and z.now or z[key]
  local text = labels[key] .. " · " .. set.n .. " quests · " .. amount(set)
  if key == "earlier" then text = text .. (outside and " · Outside steps only" or " · Most quests opened first")
  elseif key == "level" then text = text .. " · " .. z.both .. " also need quests"
  elseif key ~= "other" then
    local n = section.counts
    text = text .. " · " .. n.localStart .. " local · " .. n.away .. " elsewhere · " .. n.unmapped .. " unmapped"
  end
  local c = NS.Skin.MIDNIGHT
  local title = page:fs("line", c.hubGold)
  position(title, page.content, 16, y + 3, page.w - 160, 19)
  call(title, "SetText", text)
  if key == "earlier" then
    local btn = page:take("offerToggle", function()
      local toggle
      toggle = button(page.content, function()
        local k = ui.toggleZones[toggle]
        ui.state.outside[k] = not ui.state.outside[k]
        ui.update()
      end, "Outside steps")
      return toggle
    end)
    ui.toggleZones[btn] = z.key
    position(btn, page.content, page.w - 131, y + 1, 104, 20)
  end
  local bottom, list = page:list(section, 15, y + 25, page.w - 30, 9)
  page.view.lists[#page.view.lists + 1] = list
  return bottom + 4
end

function LV.offerRows(page, model)
  local ui, c = page.offers, NS.Skin.MIDNIGHT
  local state, w = ui.state, page.w - NS.WikiPage.SIZE.scrollW
  local y, group = 0
  ui.byKey, ui.toggleZones = {}, {}
  ui.pageSize = max(1, floor((page.h - page.headH) / ui.rowH))
  if model.pending then page.view.loading = 1 end
  for i, z in ipairs(ui.rows) do
    if z.group ~= group then
      group = z.group
      local line = page:rect(c.hubWin, 1)
      position(line, page.content, 4, y, w - 8, 23)
      local title = page:fs("line", c.hubGold)
      position(title, page.content, 10, y + 4, w - 18, 18)
      call(title, "SetText", groupNames[group] .. "   " .. #ui.groups[group])
      y = y + 23
    end
    local frame, idx = page:take("offer", function()
      local rec = makeZone(page, ui)
      ui.pool[#ui.pool + 1] = rec
      return rec.frame
    end)
    local rec, k = ui.pool[idx], state.open[z.key]
    if k and k ~= "money" and not z[k] then k, state.open[z.key] = nil, nil end
    ui.byKey[z.key], rec.zone, rec.y, rec.index = rec, z, y, i
    if ui.initial == z.key then page.scroll, ui.initial = max(0, y - 3 * ui.rowH - 23), nil end
    position(frame, page.content, 0, y, w, ui.rowH)
    NS.Skin.fill(rec.bg, state.selected == z.key and c.hubPanel2 or (i % 2 == 0 and c.hubPanel or c.pgPaper))
    if rec.focus then call(rec.focus, "Hide") end
    for index, col in ipairs(ui.columns) do
      local focused = state.selected == z.key and state.column == index
      local active = k == col.key or (col.key == "name" and k)
      position(rec.buttons[col.key], frame, col.x, 0, col.w, ui.rowH)
      cell(frame, col, z, active, ui.narrow, rec.cells[col.key])
      if focused then
        rec.focus = rec.focus or NS.Skin.rect(frame, c.hubGold, "OVERLAY")
        position(rec.focus, frame, col.x, ui.rowH - 2, col.w, 2)
      end
    end
    y = y + ui.rowH
    if k then y = foldedList(page, ui, model, z, k, y) end
    rec.bottom = y
  end
  local note = page:fs("small", c.hubDim)
  position(note, page.content, 10, y + 5, w - 16, 19)
  call(note, "SetText", #ui.rows > 0 and "Take now and Coin now include all levels. Requirements can overlap.   + partial total   ? unknown"
    or (model.pending and "Checking offers and requirements..." or "No zones match."))
  return y + 22
end

return LV
