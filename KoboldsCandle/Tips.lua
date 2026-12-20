-- Kobold's Candle: "Needed for <quest> 3 / 10" in the game's own tooltips (notes/own-window-plan.md 4.2 TIPS,
-- overlay-plan T2; notes/tips.md). Game layer. Built 2026-11-19, off-game tests only, NOTHING here seen in game.
--
-- Through TooltipDataProcessor.AddTooltipPostCall only (PLAN.md 2.3: the processor exists on Forever; the map probe,
-- PLAN.md 7: Enum.TooltipDataType has Unit, Item, Object, Quest). One post call each for Item, Unit and Object; each
-- only ADDS lines (tooltip:AddLine). No Blizzard script is replaced, nothing is written on a Blizzard table, no
-- line the tooltip already has is touched, the other quest addon's lines included.
--
-- Which tooltips (review MT3): only the ones a player is looking at, named here and compared by identity with the
-- global of that name at each call: GameTooltip (the main one), ItemRefTooltip (a clicked link), and the comparison
-- tooltips ShoppingTooltip1/2 and ItemRefShoppingTooltip1/2. Any other tooltip the processor hands over (another
-- addon's hidden scan tooltip, Candle's own KoboldsCandleSurveyTip, an embedded tooltip) gets nothing and is counted
-- ("other tooltips" in the status). Which of these names exist on Forever is not known: a name that is not there
-- simply never matches.
--
-- Which id a tooltip is about (the data's shapes are from the API documentation only, each read guardedly):
--   Item    data.id (a number above 0), else an "item:<id>" in data.hyperlink, else tooltip:GetItem()'s link
--   Unit    the GUID in data.guid, else UnitGUID of tooltip:GetUnit()'s unit, else, ONLY on GameTooltip and only when
--           its own unit is not given or is the mouseover unit, UnitGUID("mouseover"). The creature id is read from
--           the GUID by TipIndex.guidId (PLAN.md 7 records the NPC id inside a creature GUID; the field it sits in is
--           taken from the API documentation). A player, a pet or no GUID: nothing added.
--   Object  data.id, else a GameObject GUID in data.guid; else (wave B: the game answered 0 and 0 on 2026-11-20) BY
--           NAME: the tooltip's first line (data.lines[1].leftText, else <name>TextLeft1) folded and looked up among the
--           names of the objects the held quests need (TipIndex.linesByName). An object no quest needs that has the
--           same name gets the line too (accepted). Items and creatures are never matched by name.
--
-- The status (wave B) says why nothing was added: per kind, the ids looked up, how many were in the index and how
-- many of those had nothing left to do; the early returns by reason; the GUID kinds; the last five ids of each kind
-- with what the index answered; five ids of each kind that give a line now (to hover on purpose); and, for the last
-- three object tooltips without an id, their first line and the keys of their data (the keys are walked only for a
-- tooltip whose first line differs from the newest one kept; a repeat is counted on it, review K8). All in fixed
-- counters and rings. "No character data" (the last refresh found no env) and "no index yet" (no refresh has run)
-- are counted apart (review K9).
--
-- Nothing heavy inside the game's tooltip call (review MT13): the env, the index (TipIndex.build) and every held
-- quest's counts (View.objectives) are read in Tips.refresh, run 0.2 s after the log's, the bags' and the
-- character's events (coalesced: one refresh for a burst), never by a tooltip. A tooltip is a table lookup and its
-- lines; between an event and its refresh it shows the counts of the refresh before.
--
-- Once per showing (review MT12): a weak-keyed table of ours remembers, per tooltip, where Candle's first line went
-- and what it said; a second post call on the same tooltip adds nothing while that line is still there (read back
-- with the getters NumLines and <name>TextLeft<n>:GetText; when the text cannot be read, by NumLines together with
-- what the lines were for and the data's own first line, review K11). Nothing is written on the
-- tooltip. A tooltip without NumLines cannot be checked and gets the lines each time.
-- An error inside a post call never reaches the tooltip: everything runs in pcall, one chat line per distinct error
-- (at most Tips.SAID_MAX distinct texts are kept; later new ones are only counted, review K8).
--
--   /candle tips on | off              (settings.tips.on, ON by default)
--   Tips.status() -> what the tooltips did, in lines (read by the tests; /candle tips status went 2026-12-13)
--   Tips.refresh() -> reads the env, the index and the counts now (the events call it through Tips.request)
--   Tips.stats = { builds, refreshes, added, again, errors, tips = {main, ref, compare, other},
--                  item = {data, link, getItem, none}, unit = {...}, object = {...} }
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Tips = {}
NS.Tips = Tips

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

-- Candle's colour (the chat prefix's, Core.lua)
Tips.COLOUR = { 1, 0.722, 0.302 }

local function lookup(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if not isTable(t) then return nil end
    t = t[part]
  end
  return t
end
local function pass(ok, ...) if ok then return ... end return nil end
local function gcall(path, ...)
  local fn = lookup(path)
  if not isFn(fn) then return nil end
  return pass(pcall(fn, ...))
end
-- o:m(...) when o has that method; the returns, or nothing
local function mcall(o, m, ...)
  if not isTable(o) then return nil end
  local f = o[m]
  if not isFn(f) then return nil end
  return pass(pcall(f, o, ...))
end

---------------------------------------------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------------------------------------------

local mem = {}
local function settings()
  local s
  if isFn(NS.settings) then
    local ok, t = pcall(NS.settings)
    if ok and isTable(t) then s = t end
  end
  s = s or mem
  if isFn(NS.rdObj) then return NS.rdObj(s, "tips") end
  if not isTable(s.tips) then s.tips = {} end
  return s.tips
end
function Tips.on()
  local t = settings()
  if isFn(NS.rdBool) then return NS.rdBool(t, "on", true) == true end
  return t.on ~= false
end
function Tips.set(on) settings().on = on and true or false end

---------------------------------------------------------------------------------------------------------------
-- State and what the client answered
---------------------------------------------------------------------------------------------------------------

-- Wave B (the zero lines of 2026-11-20): per kind, of the ids a tooltip was about, how many were in the index, gave
-- lines, or had nothing left to do (ready to hand in / objective done); why addLines gave nothing (no index yet, no
-- env, no lines, already there); the last RECENT ids of each kind with that answer (fixed slots, overwritten: no
-- growth); and for the last OBJ_PROBES object tooltips the keys of the tooltip data and its first line.
-- SAID_MAX (review K8): at most this many distinct error texts are kept to be said once in chat; later new ones are
-- only counted (stats.unsaid).
Tips.RECENT, Tips.OBJ_PROBES, Tips.PROBE_KEYS, Tips.SAID_MAX = 5, 3, 12, 20
local function ring() return { at = 0, n = 0 } end
local function newStats()
  return { builds = 0, refreshes = 0, added = 0, again = 0, errors = 0, calls = 0, unsaid = 0, probeWalks = 0,
    tips = { main = 0, ref = 0, compare = 0, other = 0 },
    item = { data = 0, link = 0, getItem = 0, none = 0 },
    unit = { data = 0, getUnit = 0, mouseover = 0, none = 0, notCreature = 0, notMouseover = 0 },
    object = { data = 0, guid = 0, none = 0 },
    seen = { item = { n = 0, inIndex = 0, lines = 0, nothing = 0, ready = 0, done = 0 },
      npc = { n = 0, inIndex = 0, lines = 0, nothing = 0, ready = 0, done = 0 },
      object = { n = 0, inIndex = 0, lines = 0, nothing = 0, ready = 0, done = 0 } },
    early = { noIndex = 0, noEnv = 0, noLines = 0 },
    byName = { tried = 0, noText = 0, matched = 0, lines = 0 },
    kinds = {},                 -- [GUID kind] = count, at most 8 kinds (then "other")
    recent = { item = ring(), npc = ring(), object = ring() },
    objProbe = ring() }
end
Tips.stats = newStats()
Tips.reg = {}               -- [type name] = "registered" | "missing" | "refused: <error>"
Tips.lastGuidKind = nil     -- the first field of the last GUID read ("Creature", "Player", ...)
Tips.events = {}            -- [event] = true (accepted) | false
Tips.DELAY = 0.2            -- seconds from the first event of a burst to the refresh
local index, indexVer = nil, nil
local envNow = nil          -- the env of the last refresh (a tooltip reads it, never NS.env)
local objMemo = {}          -- [questId] = View.objectives' list | false, read by the last refresh
local said, saidN = {}, 0   -- error texts printed this session (at most Tips.SAID_MAX), and how many
local noEnv = false         -- the last refresh ran and found no character data (review K9: "no character data")
local pending = false       -- a refresh is waiting for its timer
-- [tooltip] = { at, k, first, n, key, top }: Candle's lines on it (MT12); key = what they were for ("item:9002"),
-- top = the data's own first line at the time (review K11)
local added = setmetatable({}, { __mode = "k" })

local function envVersion()
  if isFn(NS.envVersion) then
    local ok, v = pcall(NS.envVersion)
    if ok and v ~= nil then return v end
  end
  return 0
end
local function curEnv()
  if not isFn(NS.env) then return nil end
  local ok, e = pcall(NS.env)
  return ok and isTable(e) and e or nil
end

local function readObjectives(qid, env)
  local q = isTable(NS.DB) and isFn(NS.DB.quest) and NS.DB.quest(qid, env.side) or nil
  local V = NS.View
  if q and isTable(V) and isFn(V.objectives) then
    local ok, o = pcall(V.objectives, q, env)
    if ok and isTable(o) then return o end
  end
  return false
end

-- Reads the env, the index (rebuilt only when the env version moved) and every held quest's counts. Called from the
-- events (Tips.request), from Tips.status and from the tests; never from a tooltip.
function Tips.refresh()
  pending = false
  local v = envVersion()
  local env = curEnv()
  envNow = env
  noEnv = not env
  if not env then
    index, indexVer, objMemo = nil, nil, {}
    return nil
  end
  if not index or indexVer ~= v then
    local TI = NS.TipIndex
    index = (isTable(TI) and isFn(TI.build)) and TI.build(env) or nil
    indexVer = v
    Tips.stats.builds = Tips.stats.builds + 1
  end
  local memo = {}
  for _, qid in ipairs(isTable(index) and isTable(index.held) and index.held or {}) do
    memo[qid] = readObjectives(qid, env)
  end
  objMemo = memo
  Tips.stats.refreshes = Tips.stats.refreshes + 1
  return index
end

local function reportError(err)
  Tips.stats.errors = Tips.stats.errors + 1
  local text = tostring(err)
  Tips.lastError = text
  if said[text] then return end
  if saidN >= Tips.SAID_MAX then Tips.stats.unsaid = Tips.stats.unsaid + 1 return end
  said[text] = true
  saidN = saidN + 1
  if isFn(NS.print) then
    pcall(NS.print, "tooltip lines: an error (" .. text .. "); the tooltip is shown without Candle's lines."
      .. " /candle tips off turns them off.")
  end
end

local function runRefresh()
  local ok, err = pcall(Tips.refresh)
  if not ok then pending = false reportError(err) end
end
-- One refresh for a burst of events: Tips.DELAY seconds after the first; at once when the client has no timer.
function Tips.request()
  if pending then return end
  pending = true
  local ok = isFn(NS.after) and NS.after(Tips.DELAY, runRefresh)
  if not ok then runRefresh() end
end

-- The index of the last refresh (one is made first when none has run yet; not for tooltips).
function Tips.index()
  if not index then Tips.refresh() end
  return index
end
function Tips.forgetCounts() objMemo = {} end

-- the counts of the last refresh; a quest it did not read gives none (no game call from a tooltip)
local function objectivesOf(qid)
  local hit = objMemo[qid]
  return hit or nil
end

-- The item effect does not depend on a quest refresh. Reserve one of the four lines when a rate is known.
local function linesForId(kind, id)
  local WI, TI = NS.WikiItem, NS.TipIndex
  local effect = kind == "item" and isTable(WI) and isFn(WI.procTip) and WI.procTip(id)
  if not index or not envNow or not isTable(TI) then return effect and { effect } or nil end
  local lines, info = TI.lines(index, kind, id, envNow, objectivesOf, effect and TI.MAX - 1 or nil)
  if effect then lines[#lines + 1] = effect end
  return lines, info
end

-- the lines for one id, nothing added to any tooltip (tests and the status)
function Tips.linesFor(kind, id)
  if not index then Tips.refresh() end
  local lines, info = linesForId(kind, id)
  return lines or {}, info
end

---------------------------------------------------------------------------------------------------------------
-- Which tooltip, and which id it is about
---------------------------------------------------------------------------------------------------------------

Tips.TOOLTIPS = { { "GameTooltip", "main" }, { "ItemRefTooltip", "ref" }, { "ShoppingTooltip1", "compare" },
  { "ShoppingTooltip2", "compare" }, { "ItemRefShoppingTooltip1", "compare" }, { "ItemRefShoppingTooltip2", "compare" } }

-- "main" | "ref" | "compare" for one of the game's tooltips named above (by identity), nil for any other
local function whichTip(tooltip)
  for _, t in ipairs(Tips.TOOLTIPS) do
    local g = lookup(t[1])
    if g ~= nil and rawequal(g, tooltip) then return t[2] end
  end
  return nil
end

local function itemIdOf(tooltip, data)
  local s = Tips.stats.item
  if isTable(data) and type(data.id) == "number" and data.id > 0 then s.data = s.data + 1 return data.id end
  local link = isTable(data) and (type(data.hyperlink) == "string" and data.hyperlink or nil) or nil
  local id = link and tonumber(link:match("item:(%d+)"))
  if id then s.link = s.link + 1 return id end
  local _, l2 = mcall(tooltip, "GetItem")
  id = type(l2) == "string" and tonumber(l2:match("item:(%d+)")) or nil
  if id then s.getItem = s.getItem + 1 return id end
  s.none = s.none + 1
  return nil
end

local function guidKind(g)
  local k = type(g) == "string" and g:match("^(%a+)") or nil
  if k then
    Tips.lastGuidKind = k
    local kinds = Tips.stats.kinds
    if kinds[k] == nil then
      local n = 0
      for _ in pairs(kinds) do n = n + 1 end
      if n >= 8 then k = "other" end
    end
    kinds[k] = (kinds[k] or 0) + 1
  end
  return k
end

-- one slot of a fixed ring (overwritten, never grown)
local function slotOf(r, cap)
  r.at = r.at % cap + 1
  if r.n < cap then r.n = r.n + 1 end
  local s = r[r.at]
  if not s then s = {} r[r.at] = s end
  return s
end
local function remember(kind, key, why, n, info)
  local r = Tips.stats.recent[kind]
  if not r then return end
  local s = slotOf(r, Tips.RECENT)
  s.key, s.why, s.n = key, why, n or 0
  s.entries, s.ready, s.done = info and info.entries or 0, info and info.ready or 0, info and info.done or 0
end

-- The first line of an object's tooltip: the data's own (data.lines[1].leftText, from the API documentation), else
-- the tooltip's first text line (<name>TextLeft1, a getter). -> text, where it came from
local function firstLine(tooltip, data)
  local L = isTable(data) and data.lines or nil
  local l1 = isTable(L) and L[1] or nil
  if isTable(l1) and type(l1.leftText) == "string" and l1.leftText ~= "" then return l1.leftText, "data.lines" end
  local name = mcall(tooltip, "GetName")
  if type(name) == "string" and name ~= "" then
    local t = mcall(lookup(name .. "TextLeft1"), "GetText")
    if type(t) == "string" and t ~= "" then return t, "tooltip" end
  end
  return nil, nil
end

-- what an object tooltip's data carries: "key(type)" for up to PROBE_KEYS keys, sorted (looked at no further than 40)
local function keysOf(data)
  if not isTable(data) then return type(data) end
  local ks, seen = {}, 0
  for k, v in pairs(data) do
    seen = seen + 1
    if seen > 40 then break end
    ks[#ks + 1] = tostring(k) .. "(" .. type(v) .. ")"
  end
  table.sort(ks)
  local more = #ks > Tips.PROBE_KEYS and (#ks - Tips.PROBE_KEYS) or 0
  while #ks > Tips.PROBE_KEYS do ks[#ks] = nil end
  if #ks == 0 then return "empty" end
  return table.concat(ks, ", ") .. (more > 0 and (" and " .. more .. " more") or "")
end

local function unitIdOf(tooltip, data, which)
  local s = Tips.stats.unit
  local TI = NS.TipIndex
  local guid, from = nil, nil
  if isTable(data) and type(data.guid) == "string" and data.guid ~= "" then guid, from = data.guid, "data" end
  local unit = nil
  if not guid then
    local _, u = mcall(tooltip, "GetUnit")
    if type(u) == "string" and u ~= "" then unit = u end
    if unit then
      local g = gcall("UnitGUID", unit)
      if type(g) == "string" and g ~= "" then guid, from = g, "getUnit" end
    end
  end
  if not guid then
    -- the unit under the mouse only for the game's main tooltip, and only when its own unit is not given or is the
    -- mouseover unit (MT3)
    local mine = which == "main"
      and (unit == nil or unit == "mouseover" or gcall("UnitIsUnit", unit, "mouseover") == true)
    if not mine then s.notMouseover = s.notMouseover + 1 return nil end
    local g = gcall("UnitGUID", "mouseover")
    if type(g) == "string" and g ~= "" then guid, from = g, "mouseover" end
  end
  if not guid then s.none = s.none + 1 return nil end
  guidKind(guid)
  local kind, id = TI.guidId(guid)
  if kind ~= "npc" then s.notCreature = s.notCreature + 1 return nil end
  s[from] = s[from] + 1
  return id
end

-- -> id, or nil and the tooltip's first line (an object is then matched by name, wave B). The probe records, for the
-- last few object tooltips without an id, the data's keys and that first line.
local function objectIdOf(tooltip, data)
  local s = Tips.stats.object
  if isTable(data) and type(data.id) == "number" and data.id > 0 then s.data = s.data + 1 return data.id end
  if isTable(data) and type(data.guid) == "string" then
    guidKind(data.guid)
    local kind, id = NS.TipIndex.guidId(data.guid)
    if kind == "object" then s.guid = s.guid + 1 return id end
  end
  s.none = s.none + 1
  local text, src = firstLine(tooltip, data)
  -- the data's keys are walked (keysOf) only for a probe that is kept: one whose first line differs from the newest
  -- probe's (review K8). The same object hovered again only counts on the newest probe.
  local r = Tips.stats.objProbe
  local last = r.n > 0 and r[r.at] or nil
  if last and last.first == text and last.src == src then
    last.again = last.again + 1
    last.result = "not looked up"
    Tips.lastProbe = last
    return nil, text
  end
  local p = slotOf(r, Tips.OBJ_PROBES)
  p.keys, p.first, p.src, p.result, p.again = keysOf(data), text, src, "not looked up", 0
  Tips.stats.probeWalks = Tips.stats.probeWalks + 1
  Tips.lastProbe = p
  return nil, text
end

---------------------------------------------------------------------------------------------------------------
-- The post calls
---------------------------------------------------------------------------------------------------------------

-- Getters only: the number of lines, and the text of line i (<name>TextLeft<i>, the game's naming; not seen on
-- Forever: when it cannot be read the check falls back to the line count).
local function numLines(tooltip)
  local n = mcall(tooltip, "NumLines")
  return type(n) == "number" and n or nil
end
local function lineText(tooltip, i)
  local name = mcall(tooltip, "GetName")
  if type(name) ~= "string" or name == "" then return nil end
  local t = mcall(lookup(name .. "TextLeft" .. i), "GetText")
  return type(t) == "string" and t or nil
end

-- The data's own first line (data.lines[1].leftText, API documentation; a table read, no call), or nil.
local function dataTop(data)
  local L = isTable(data) and data.lines or nil
  local l1 = isTable(L) and L[1] or nil
  return isTable(l1) and type(l1.leftText) == "string" and l1.leftText or nil
end

-- true when Candle's lines from an earlier post call are still on this tooltip (it was not cleared since, MT12).
-- `key` (what the lines would be for) and `top` (the data's first line) are this call's. When the line text cannot be
-- read back, the line count alone is not enough (review K11): it must also be the same thing (key) and, when the
-- data gave a first line both times, the same first line; else it is another tooltip with the same count.
local function alreadyThere(tooltip, key, top)
  local rec = added[tooltip]
  if not rec then return false end
  local n = numLines(tooltip)
  if not n or n < rec.at + rec.k - 1 then return false end
  local t = lineText(tooltip, rec.at)
  if t ~= nil then return t == rec.first end
  if n ~= rec.n or key ~= rec.key then return false end
  if top ~= nil and rec.top ~= nil and top ~= rec.top then return false end
  return true
end

-- -> what happened, for the object probe: "noindex" | "noenv" | "out" | "ready" | "done" | "nothing" | "again" |
-- "lines" | "noname" | "nomatch". An object without an id is looked up by `name` (its tooltip's first line); `top`
-- is the data's first line (the "already there" check).
local function addLines(tooltip, kind, id, name, top)
  local st = Tips.stats
  local key = id
  if not id then
    if kind ~= "object" then return "noid" end
    st.byName.tried = st.byName.tried + 1
    if not name then st.byName.noText = st.byName.noText + 1 return "noname" end
    key = "\"" .. name .. "\""
  end
  local TI = NS.TipIndex
  if not isTable(TI) then return "noindex" end
  local lines, info, ids
  if id then lines, info = linesForId(kind, id) end
  if not lines and (not index or not envNow) then
    -- no refresh has run yet, or the last one found no character data (review K9: told apart by `noEnv`): one is
    -- asked for, nothing is read here
    local why = noEnv and "noenv" or "noindex"
    if why == "noenv" then st.early.noEnv = st.early.noEnv + 1 else st.early.noIndex = st.early.noIndex + 1 end
    remember(kind, key, why)
    Tips.request()
    return why
  end
  if not id then
    lines, info, ids = TI.linesByName(index, name, envNow, objectivesOf)
    if ids then st.byName.matched = st.byName.matched + 1 end
  end
  info = isTable(info) and info or { entries = 0, ready = 0, done = 0 }
  local seen = st.seen[kind]
  seen.n = seen.n + 1
  if info.entries > 0 then seen.inIndex = seen.inIndex + 1 end
  if #lines == 0 then
    st.early.noLines = st.early.noLines + 1
    local why = "out"
    if not id and not ids then
      why = "nomatch"
    elseif info.entries > 0 then
      seen.nothing = seen.nothing + 1
      if info.ready > 0 then seen.ready = seen.ready + 1 end
      if info.done > 0 then seen.done = seen.done + 1 end
      why = (info.ready == info.entries and "ready") or (info.done == info.entries and "done") or "nothing"
    end
    remember(kind, key, why, 0, info)
    return why
  end
  local what = kind .. ":" .. tostring(key)
  if alreadyThere(tooltip, what, top) then
    st.again = st.again + 1
    remember(kind, key, "again", #lines, info)
    return "again"
  end
  seen.lines = seen.lines + 1
  if not id then st.byName.lines = st.byName.lines + 1 end
  remember(kind, key, "lines", #lines, info)
  local before = numLines(tooltip)
  local c = Tips.COLOUR
  for _, text in ipairs(lines) do
    local ok, err = pcall(tooltip.AddLine, tooltip, text, c[1], c[2], c[3], true)
    if not ok then added[tooltip] = nil error(err, 0) end
    Tips.stats.added = Tips.stats.added + 1
  end
  added[tooltip] = before and { at = before + 1, k = #lines, first = lines[1], n = numLines(tooltip), key = what,
    top = top } or nil
  return "lines"
end

local READERS = { Item = { "item", itemIdOf }, Unit = { "npc", unitIdOf }, Object = { "object", objectIdOf } }

-- The post call for one tooltip type: never raises; adds nothing when off, when the tooltip is not one of the game's
-- named in Tips.TOOLTIPS, when it is forbidden, or when the id cannot be read.
function Tips.handle(typeName, tooltip, data)
  Tips.stats.calls = Tips.stats.calls + 1
  local ok, err = pcall(function()
    if not Tips.on() then return end
    if not isTable(tooltip) then return end
    local which = whichTip(tooltip)
    if not which then Tips.stats.tips.other = Tips.stats.tips.other + 1 return end
    Tips.stats.tips[which] = Tips.stats.tips[which] + 1
    if not isFn(tooltip.AddLine) then return end
    if mcall(tooltip, "IsForbidden") == true then return end
    local r = READERS[typeName]
    if not r then return end
    Tips.lastProbe = nil
    local id, name = r[2](tooltip, data, which)
    local got = addLines(tooltip, r[1], id, name, dataTop(data))
    if typeName == "Object" and not id and Tips.lastProbe then Tips.lastProbe.result = got end
  end)
  if not ok then reportError(err) end
end

-- Registers the three post calls once; Tips.reg says what the client answered.
local registered = false
function Tips.register()
  if registered then return Tips.reg end
  registered = true
  local proc = lookup("TooltipDataProcessor")
  local add = isTable(proc) and proc.AddTooltipPostCall or nil
  local enum = lookup("Enum.TooltipDataType")
  for _, name in ipairs({ "Item", "Unit", "Object" }) do
    local v = isTable(enum) and enum[name] or nil
    if not isFn(add) then
      Tips.reg[name] = "missing (no TooltipDataProcessor.AddTooltipPostCall)"
    elseif v == nil then
      Tips.reg[name] = "missing (no Enum.TooltipDataType." .. name .. ")"
    else
      local ok, err = pcall(add, v, function(tooltip, data) Tips.handle(name, tooltip, data) end)
      Tips.reg[name] = ok and "registered" or ("refused: " .. tostring(err))
    end
  end
  return Tips.reg
end

---------------------------------------------------------------------------------------------------------------
-- /candle tips
---------------------------------------------------------------------------------------------------------------

function Tips.status()
  local s = Tips.stats
  local out = {}
  out[#out + 1] = "tooltip lines: " .. (Tips.on() and "on" or "off") .. "."
  local reg = {}
  for _, name in ipairs({ "Item", "Unit", "Object" }) do reg[#reg + 1] = name .. " " .. tostring(Tips.reg[name] or "not tried") end
  out[#out + 1] = "post calls: " .. table.concat(reg, "; ") .. "."
  out[#out + 1] = ("item ids read: from the data %d, from its link %d, from GetItem %d, not readable %d.")
    :format(s.item.data, s.item.link, s.item.getItem, s.item.none)
  out[#out + 1] = ("creature ids read: from the data's GUID %d, from GetUnit %d, from mouseover %d; no GUID %d, not a creature %d;"
    .. " last GUID kind %s."):format(s.unit.data, s.unit.getUnit, s.unit.mouseover, s.unit.none, s.unit.notCreature,
    tostring(Tips.lastGuidKind or "none seen"))
  out[#out + 1] = ("object ids read: from the data %d, from a GUID %d, not readable %d."):format(s.object.data, s.object.guid,
    s.object.none)
  out[#out + 1] = ("tooltips: the main one %d, link %d, comparison %d, other tooltips seen %d (given nothing);"
    .. " mouseover not used %d; lines already there %d."):format(s.tips.main, s.tips.ref, s.tips.compare, s.tips.other,
    s.unit.notMouseover, s.again)
  local idx = Tips.refresh()
  local n = { item = 0, npc = 0, object = 0 }
  for k in pairs(n) do for _ in pairs(isTable(idx) and idx[k] or {}) do n[k] = n[k] + 1 end end
  out[#out + 1] = ("index: %d held quests, %d items, %d creatures, %d objects; built %d time(s), refreshed %d.")
    :format(isTable(idx) and idx.quests or 0, n.item, n.npc, n.object, s.builds, s.refreshes)
  local ev = {}
  for e, v in pairs(Tips.events) do ev[#ev + 1] = e .. (v and "" or " (refused)") end
  table.sort(ev)
  out[#out + 1] = ("tooltips seen %d, lines added %d, errors %d%s%s; events: %s."):format(s.calls, s.added, s.errors,
    s.unsaid > 0 and (" (" .. s.unsaid .. " not said in chat: more than " .. Tips.SAID_MAX .. " kinds)") or "",
    Tips.lastError and (" (last: " .. Tips.lastError .. ")") or "", #ev > 0 and table.concat(ev, ", ") or "none")
  for _, l in ipairs(Tips.diagnosis(idx)) do out[#out + 1] = l end
  return out
end

-- Wave B: the lines that settle why no line was added (appended to the status).
local WHY = { noindex = "no index yet", noenv = "no character data yet", out = "not in the index",
  ready = "in the index, its quest is ready to hand in", done = "in the index, the objective is done",
  nothing = "in the index, ready or done", again = "lines already on that tooltip", nomatch = "no needed object has that name",
  noname = "no first line read", noid = "no id" }
local KIND_WORD = { item = "items", npc = "creatures", object = "objects" }

local function describe(kind, slot)
  local key = slot.key
  local text = (tostring(key):gsub("|", "||"))
  if type(key) == "number" then
    local nm = isTable(NS.TipIndex) and NS.TipIndex.nameOf(kind, key, envNow) or nil
    if nm then text = text .. " " .. nm end
  end
  local why = slot.why == "lines" and (slot.n .. " line" .. (slot.n == 1 and "" or "s")) or (WHY[slot.why] or tostring(slot.why))
  return text .. ": " .. why
end

function Tips.diagnosis(idx)
  local s = Tips.stats
  local out = {}
  -- the held quests by the game's state: a quest "ready" gives no line (TipIndex.lines)
  local states, total = { active = 0, ready = 0, failed = 0 }, 0
  local log = isTable(envNow) and envNow.log or nil
  for _, v in pairs(isTable(log) and log or {}) do
    total = total + 1
    states[v] = (states[v] or 0) + 1
  end
  out[#out + 1] = ("held quests: %d (%d active, %d ready to hand in, %d failed); a ready quest gives no line.")
    :format(total, states.active or 0, states.ready or 0, states.failed or 0)
  local parts = {}
  for _, kind in ipairs({ "item", "npc", "object" }) do
    local v = s.seen[kind]
    parts[#parts + 1] = ("%s %d (in the index %d: with lines %d, nothing left %d [ready %d, done %d])"):format(
      KIND_WORD[kind], v.n, v.inIndex, v.lines, v.nothing, v.ready, v.done)
  end
  out[#out + 1] = "ids looked up: " .. table.concat(parts, "; ") .. "."
  out[#out + 1] = ("no line because: no index yet %d, no character data %d, nothing for that id %d, already there %d.")
    :format(s.early.noIndex, s.early.noEnv, s.early.noLines, s.again)
  local kinds = {}
  for k, n in pairs(s.kinds) do kinds[#kinds + 1] = k .. " " .. n end
  table.sort(kinds)
  out[#out + 1] = "GUID kinds seen: " .. (#kinds > 0 and table.concat(kinds, ", ") or "none") .. "."
  for _, kind in ipairs({ "item", "npc", "object" }) do
    local r = s.recent[kind]
    local l = {}
    for i = 0, r.n - 1 do
      local at = (r.at - 1 - i) % Tips.RECENT + 1
      if r[at] then l[#l + 1] = describe(kind, r[at]) end
    end
    out[#out + 1] = "last " .. KIND_WORD[kind] .. ": " .. (#l > 0 and table.concat(l, "; ") or "none") .. "."
  end
  -- ids to hover on purpose: ones that give a line now
  local TI = NS.TipIndex
  for _, kind in ipairs({ "item", "npc", "object" }) do
    local l = {}
    if isTable(TI) and isTable(idx) and envNow then
      for _, smp in ipairs(TI.samples(idx, kind, 5, envNow, objectivesOf)) do
        l[#l + 1] = smp.id .. " " .. tostring(TI.nameOf(kind, smp.id, envNow) or "(no name)") .. " (" .. smp.line .. ")"
      end
    end
    out[#out + 1] = "try these " .. KIND_WORD[kind] .. ": " .. (#l > 0 and table.concat(l, "; ") or "none with a line now") .. "."
  end
  local b = s.byName
  local names = 0
  for _ in pairs(isTable(idx) and isTable(idx.objectNames) and idx.objectNames or {}) do names = names + 1 end
  out[#out + 1] = ("objects by name: %d names in the index; looked up %d, no first line %d, matched %d, with lines %d.")
    :format(names, b.tried, b.noText, b.matched, b.lines)
  local p = s.objProbe
  for i = 0, p.n - 1 do
    local at = (p.at - 1 - i) % Tips.OBJ_PROBES + 1
    local e = p[at]
    if e then
      out[#out + 1] = ("object tooltip %d: first line %s%s; %s; data keys: %s%s."):format(i + 1,
        e.first and ("\"" .. e.first:gsub("|", "||") .. "\"") or "none", e.src and (" (from " .. e.src .. ")") or "",
        WHY[e.result] or (e.result == "lines" and "lines added") or tostring(e.result), tostring(e.keys),
        (tonumber(e.again) or 0) > 0 and ("; " .. e.again .. " more like it") or "")
    end
  end
  return out
end

function Tips.command(rest)
  rest = (type(rest) == "string" and rest or ""):lower():match("^%s*(.-)%s*$")
  local say = isFn(NS.print) and NS.print or function() end
  if rest == "on" or rest == "off" then
    Tips.set(rest == "on")
    say("tooltip lines (quests and item effects): " .. rest .. ".")
    return
  end
  if rest == "" then
    -- the switch only (the status lines, /candle tips status, and their saved copy went on 2026-12-13, M1-055)
    say("tooltip lines (quests and item effects): " .. (Tips.on() and "on" or "off") .. ". /candle tips on | off.")
    return
  end
  say("/candle tips: on | off.")
end

if isFn(NS.command) then
  NS.command("tips", function(rest) Tips.command(rest) end,
    "tips [on|off]: quests and item effects in the game's tooltips")
end

-- The counts change with the log's progress and the bags; the index with the log, the level, skills, reputation
-- (Starts). Each of these events asks for one coalesced refresh (Tips.request); a tooltip never reads them itself.
Tips.EVENTS = { "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED", "UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED",
  "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }
if isFn(NS.on) then
  for _, e in ipairs(Tips.EVENTS) do
    local ok, accepted = pcall(NS.on, e, function() Tips.request() end)
    Tips.events[e] = ok and accepted == true
  end
end
if isFn(NS.onStart) then pcall(NS.onStart, function() Tips.register() Tips.request() end) end

-- tests: start again with nothing counted
function Tips.resetForTests()
  Tips.stats = newStats()
  index, indexVer, objMemo, said, saidN, envNow, pending, noEnv = nil, nil, {}, {}, 0, nil, false, false
  added = setmetatable({}, { __mode = "k" })
  Tips.lastError, Tips.lastGuidKind, Tips.lastProbe = nil, nil, nil
end
