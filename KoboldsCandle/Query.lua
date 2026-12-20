-- Kobold's Candle: the query behind the Table view (work item Q1, notes/query.md). Logic layer: plain Lua 5.1,
-- no game call, no frame, nothing saved. Every quest is judged by the existing rules (Rules.state, Labels.of,
-- Xp.at, Chains.of, Model.questRow); this file only filters, sorts and words the result.
--
--   Query.filters() -> { def, ... }        every filter: key, title, kind ("set"|"range"|"number"|"text"|"flag"),
--                                          from (where a set's values come from), value (the shape it takes), tip
--   Query.values(key, env) -> { {value, text [, group]} } | nil   the choices of a set filter whose values are fixed
--                                          or come from the zone list; nil for the ones found by searching
--   Query.columns() -> { def, ... }        key, title, align ("left"|"right"), default (on at first), sortable,
--                                          cell(row) -> text, sort(row) -> number | string | nil, tip(row) -> lines | nil
--   Query.column(key) / Query.filter(key)  one definition, or nil
--   Query.start(spec, env [, opts]) -> job judges at most Query.BUDGET quests a step:
--       job:step([budget]) -> done          call once a frame until it answers true (the sort is a step of its own)
--       job:rows() -> rows | nil            in sort order once done; job:ids() -> ids
--       job:sort(key, desc)                 re-sorts the rows already found, judges nothing again
--       job:cancel()                        stops it; a cancelled or replaced job answers step() at once, no work
--       job:progress() -> judged, total     job:values(key) -> the values the found rows carry, with counts
--       job.notes (unknown keys and the like, in words), job.errors (quests a rule failed on), job.stats
--     A new Query.start replaces the job started before it (opts.keep = true leaves that one running).
--     opts.ids = { questId, ... }: judges only those, in that order (Panel.judge's list); else every quest id.
--   Query.run(spec, env) -> rows, job      the whole job in one go (tests, chat)
--   Query.sortRows(rows, sort) -> rows     the same total order on any list of rows built here
--   Query.row(q, env) -> row               one row, as the job builds it     Query.defaultColumns() -> keys
--   Query.labels() -> { {key, text, group} } every label key a quest can carry Query.unseen(q [, all]) -> bool
--   While a step runs, NS.Chains.of answers from a memo per chain group (same values; put back after the step).
--   Query.describe(spec [, env]) -> text, parts   "Zone: Westfall · Level 10 to 18 · Can take"; parts = { {key, text} }
--
-- spec = { filters = { [key] = value }, sort = { key = <column key>, desc = true|false }, columns = { keys } }
-- A filter whose value is nil, false (set kinds), an empty list or an empty text is off. Unknown filter, column or
-- sort keys are ignored with a note in job.notes (Query.strict = true makes them an error: the tests set it).
-- A row is Model.questRow(q, env, q.home, "main") plus the fields listed at `augment` below.
-- Order: the sort column (nil values last whatever the direction), then level, name, id: always total.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Query = {}
NS.Query = Query

-- Quests judged per step. Measured on the real data (5,543 quests, notes/query.md): a whole row costs about
-- 0.03 ms under the LuaJIT interpreter and 0.05 ms with its JIT once the data is decoded; the game's Lua 5.1 is
-- assumed two to three times slower than the LuaJIT interpreter (not measured in game). 50 a step keeps a frame
-- near 5 ms in the worst case (no filter at all) and a whole pass about 110 frames; quests a cheap filter drops cost
-- far less. The window may pass its own budget to job:step(budget).
Query.BUDGET = 50
Query.strict = false

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, huge, lower, find, format = math.floor, math.huge, string.lower, string.find, string.format
local SEP = " \194\183 "   -- " · ", as Xp.SEP

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function DB() return NS.DB end
local function sideOf(env) return (env and env.side == "H") and "H" or "A" end
local function num(n) return NS.Xp and NS.Xp.num(n) or tostring(n) end
local function threshold(kind, n)
  return NS.Skin and NS.Skin.rewardText and NS.Skin.rewardText(kind, num(n)) or num(n)
end

local function npcName(id, side)
  local d = DB(); local r = d and type(d.npc) == "function" and d.npc(id, side)
  return (r and r.name) or ("npc " .. tostring(id))
end
local function objectName(id, side)
  local d = DB(); local r = d and type(d.object) == "function" and d.object(id, side)
  return (r and r.name) or ("object " .. tostring(id))
end
local function itemName(id, side)
  local d = DB(); local r = d and type(d.item) == "function" and d.item(id, side)
  return (r and r.name) or ("item " .. tostring(id))
end
local function giverName(key, side)
  local kind, id = tostring(key):match("^(%a):(%-?%d+)$")
  id = tonumber(id)
  if kind == "n" then return npcName(id, side) end
  if kind == "o" then return objectName(id, side) end
  if kind == "i" then return itemName(id, side) end
  return tostring(key)
end
local function zoneName(key, env)
  if NS.Model and type(NS.Model.zoneName) == "function" then return NS.Model.zoneName(key, env) end
  return tostring(key)
end
local function money(c)
  if NS.Model and type(NS.Model.money) == "function" then return NS.Model.money(c) end
  return tostring(c) .. "c"
end
local function joinNames(names, word)
  if #names <= 1 then return names[1] or "" end
  if #names <= 3 then
    return table.concat(names, ", ", 1, #names - 1) .. " " .. word .. " " .. names[#names]
  end
  return names[1] .. ", " .. names[2] .. " " .. word .. " " .. (#names - 2) .. " more"
end

-- ---------------------------------------------------------------- the label keys (in the order Labels.of gives them)
-- Mirrors Labels.of (and the "hard" label Model.questRow puts first). tests/lua/query_mock.lua fails when the real
-- data carries a label key this list lacks. The objective kinds are read from Labels.OBJECTIVE at call time.
local TYPE_LABELS = {
  { key = "hard", text = "Hard" }, { key = "dungeon", text = "Dungeon" }, { key = "raid", text = "Raid" },
  { key = "elite", text = "Elite" }, { key = "group", text = "Group" }, { key = "class", text = "Class" },
  { key = "profession", text = "Profession" }, { key = "seasonal", text = "Seasonal" },
  { key = "event", text = "World event" }, { key = "pvp", text = "PvP" }, { key = "daily", text = "Daily" },
  { key = "weekly", text = "Weekly" }, { key = "monthly", text = "Monthly" }, { key = "repeatable", text = "Repeatable" },
  { key = "chain", text = "Chain" }, { key = "breadcrumb", text = "Breadcrumb" }, { key = "choice", text = "Choice" },
  { key = "item", text = "Starts from an item" }, { key = "buyable", text = "Buyable" }, { key = "new", text = "New" },
  { key = "elsewhere", text = "Ends in another zone" }, { key = "returns", text = "Returns" },
  { key = "escort", text = "Escort", group = "objective" },
}
-- Query.labels() -> { {key, text, group} }: every label key a quest can carry, type labels then objective kinds
function Query.labels()
  local out = {}
  for _, l in ipairs(TYPE_LABELS) do out[#out + 1] = { key = l.key, text = l.text, group = l.group } end
  local L = NS.Labels
  for _, o in ipairs(L and type(L.OBJECTIVE) == "table" and L.OBJECTIVE or {}) do
    out[#out + 1] = { key = o.key, text = o.text, group = "objective" }
  end
  return out
end
local function labelText(key)
  for _, l in ipairs(Query.labels()) do if l.key == key then return l.text end end
  return tostring(key)
end

Query.STATES = { "open", "soon", "unknown", "locked", "lost", "never", "active", "ready", "done" }
Query.SIDES = { { value = "A", text = "Alliance" }, { value = "H", text = "Horde" }, { value = "both", text = "Both factions" } }
local SIDE_TEXT = { A = "Alliance", H = "Horde", both = "Both factions" }

-- The kinds of "Quests to consider" (notes/quests-to-consider.md). NS.Consider.KINDS wins when the module has it.
local CONSIDER_KINDS = {
  { value = "before", text = "Needs a quest from another zone first" },
  { value = "bring", text = "Picked up in another zone" },
  { value = "spot", text = "Done at the same spot as others" },
  { value = "back", text = "Sends you back to the same place" },
  { value = "crumb", text = "Lead-in from another zone" },
  { value = "leaves", text = "Turned in outside the zone" },
  { value = "note", text = "A note" },
}
local function consider()
  local C = NS.Consider
  if type(C) == "table" and type(C.forQuest) == "function" then return C end
  return nil
end
local function considerKinds()
  local C = consider()
  local k = C and C.KINDS
  if type(k) == "table" and #k > 0 then
    local out = {}
    for _, v in ipairs(k) do
      if type(v) == "string" then out[#out + 1] = { value = v, text = v }
      elseif type(v) == "table" and (v.key or v.value) then
        out[#out + 1] = { value = v.key or v.value, text = v.text or v.key or v.value }
      end
    end
    if #out > 0 then return out end
  end
  return CONSIDER_KINDS
end
local function considerText(kind)
  for _, k in ipairs(considerKinds()) do if k.value == kind then return k.text end end
  return tostring(kind)
end

local function stateText(s)
  local R = NS.Rules
  return (R and R.STATE_TEXT and R.STATE_TEXT[s]) or tostring(s)
end

-- ---------------------------------------------------------------- value shapes
-- set: a value or a list -> { set = {[v] = true}, list = {...} } (nil when empty). Extra named fields are kept.
local function asSet(v)
  if v == nil or v == false then return nil end
  local out = { set = {}, list = {} }
  local items = type(v) == "table" and v or { v }
  for _, x in ipairs(items) do
    if not out.set[x] then out.set[x] = true; out.list[#out.list + 1] = x end
  end
  if type(v) == "table" then for k, x in pairs(v) do if type(k) ~= "number" then out[k] = x end end end
  if #out.list == 0 then return nil end
  return out
end
-- range: { min, max } | { min = , max = } | a number (exactly that) -> { min, max } (nil when both are nil)
local function asRange(v)
  if type(v) == "number" then return { min = v, max = v } end
  if type(v) ~= "table" then return nil end
  local lo, hi = tonumber(v.min or v[1]), tonumber(v.max or v[2])
  if not lo and not hi then return nil end
  if lo and hi and lo > hi then lo, hi = hi, lo end
  return { min = lo, max = hi }
end
local function inRange(r, x)
  if type(x) ~= "number" then return false end
  if r.min and x < r.min then return false end
  if r.max and x > r.max then return false end
  return true
end
local function rangeText(r)
  if r.min and r.max then
    if r.min == r.max then return tostring(r.min) end
    return r.min .. " to " .. r.max
  end
  if r.min then return r.min .. " and up" end
  return "up to " .. r.max
end
local function asFlag(v) if v == true or v == false then return { on = v } end return nil end

-- ---------------------------------------------------------------- the filters
-- Each: key, title, kind, from, value (the shape, in words), tip; norm(value, env) -> compiled | nil (off);
-- stage = "q" (the record alone), "state" (Rules.state known) or "row" (the whole row); test(c, q, x) -> bool,
-- where x is { env, side, state, reasons } at "q"/"state" and the row at "row"; describe(c, env, spec) -> text.
local FILTERS = {}
local BYKEY = {}
local function def(d) FILTERS[#FILTERS + 1] = d; BYKEY[d.key] = d end

def({ key = "zone", title = "Zone", kind = "set", from = "zones",
  value = 'zone key or list of keys ("m1436"); startsHere = true also takes the quests that start there',
  tip = "The zone a quest belongs to (one, several; none chosen = all).",
  norm = function(v, env)
    local c = asSet(v)
    if not c then return nil end
    c.starts = {}
    if c.startsHere == true then
      local d = DB()
      for _, key in ipairs(c.list) do
        local z = d and type(d.zone) == "function" and d.zone(key, env and env.side) or nil
        for _, id in ipairs(list(z and z.startsHere)) do c.starts[id] = true end
      end
    end
    return c
  end,
  stage = "q",
  test = function(c, q) return c.set[q.home] == true or c.starts[q.id] == true end,
  describe = function(c, env)
    local names = {}
    for _, k in ipairs(c.list) do names[#names + 1] = zoneName(k, env) end
    return (#names > 1 and "Zones: " or "Zone: ") .. joinNames(names, "or")
      .. (c.startsHere == true and " (and quests that start there)" or "")
  end })

def({ key = "level", title = "Level", kind = "range", from = nil, value = "{ min, max } or one level",
  tip = "The quest's own level. A quest that scales counts at your level.",
  norm = function(v) return asRange(v) end, stage = "q",
  test = function(c, q, x)
    local lv = q.level
    if lv == -1 then lv = x.env.level end
    return inRange(c, lv)
  end,
  describe = function(c) return "Level " .. rangeText(c) end })

def({ key = "needs", title = "Level needed", kind = "range", value = "{ min, max } or one level",
  tip = "The level needed to take it. A quest whose level needed is not recorded never matches.",
  norm = function(v) return asRange(v) end, stage = "q",
  test = function(c, q) return inRange(c, q.minLevel) end,
  describe = function(c) return "Needs level " .. rangeText(c) end })

def({ key = "xpNow", title = "XP at your level, at least", kind = "number",
  value = "a number, or { min = n, level = n } for another level",
  tip = "The XP it gives at your level (or the level given), as the game rounds it.",
  norm = function(v)
    if type(v) == "number" then return { min = v } end
    if type(v) == "table" and tonumber(v.min or v[1]) then return { min = tonumber(v.min or v[1]), level = tonumber(v.level) } end
    return nil
  end, stage = "q",
  test = function(c, q, x)
    local xp = NS.Xp.at(q, c.level or x.env.level)
    return type(xp) == "number" and xp >= c.min
  end,
  describe = function(c) return "XP at least " .. threshold("xp", c.min) .. (c.level and (" at level " .. c.level) or "") end })

def({ key = "xpFull", title = "Full XP, at least", kind = "number", value = "a number",
  tip = "The full XP (before the falloff for higher levels).",
  norm = function(v) if type(v) == "number" then return { min = v } end return nil end, stage = "q",
  test = function(c, q)
    local xp = NS.Xp.full(q)
    return type(xp) == "number" and xp >= c.min
  end,
  describe = function(c) return "Full XP at least " .. threshold("xp", c.min) end })

def({ key = "state", title = "State", kind = "set", from = "states", value = 'state key or list ("open", "soon", ...)',
  tip = "Can take, soon, locked, locked out, done, in your log... as the quest box says.",
  norm = function(v) return asSet(v) end, stage = "state",
  test = function(c, q, x) return c.set[x.state] == true end,
  describe = function(c)
    local names = {}
    for _, s in ipairs(c.list) do names[#names + 1] = stateText(s) end
    return joinNames(names, "or")
  end })

def({ key = "ignored", title = "Ignored", kind = "flag", value = "true = only quests you ignore, false = hide them",
  tip = "Your own \"ignore\" mark.",
  norm = function(v) return asFlag(v) end, stage = "q",
  test = function(c, q, x)
    local m = type(x.env.mark) == "table" and x.env.mark[q.id] == "ignore"
    return (m == true) == c.on
  end,
  describe = function(c) return c.on and "Ignored only" or "Not ignored" end })

def({ key = "labels", title = "Labels", kind = "set", from = "labels",
  value = 'label key or list; match = "any" (default) | "all"; none = { keys } that must be absent',
  tip = "Type labels and objective types (Kill, Collect, ...), Ends in another zone, Returns.",
  norm = function(v)
    local c = asSet(v)
    local none = asSet(type(v) == "table" and v.none or nil)
    if not c and not none then return nil end
    c = c or { set = {}, list = {} }
    c.all = c.match == "all"
    c.noneSet = none and none.set or {}
    c.noneList = none and none.list or {}
    return c
  end, stage = "row",
  test = function(c, q, row)
    local has = row.labelKeys
    for k in pairs(c.noneSet) do if has[k] then return false end end
    if #c.list == 0 then return true end
    if c.all then
      for _, k in ipairs(c.list) do if not has[k] then return false end end
      return true
    end
    for _, k in ipairs(c.list) do if has[k] then return true end end
    return false
  end,
  describe = function(c)
    local parts = {}
    if #c.list > 0 then
      local names = {}
      for _, k in ipairs(c.list) do names[#names + 1] = labelText(k) end
      parts[#parts + 1] = joinNames(names, c.all and "and" or "or")
    end
    for _, k in ipairs(c.noneList) do parts[#parts + 1] = "not " .. labelText(k) end
    return table.concat(parts, ", ")
  end })

def({ key = "side", title = "Side", kind = "set", from = "sides", value = '"A", "H", "both" or a list',
  tip = "Which faction the quest is for; \"both\" = no faction recorded.",
  norm = function(v) return asSet(v) end, stage = "q",
  test = function(c, q) return c.set[q.side or "both"] == true end,
  describe = function(c)
    local names = {}
    for _, s in ipairs(c.list) do names[#names + 1] = SIDE_TEXT[s] or tostring(s) end
    return "Side: " .. joinNames(names, "or")
  end })

def({ key = "giver", title = "Giver", kind = "set", from = "search: npcs, objects, items",
  value = 'giver key or list: "n:<npc id>", "o:<object id>", "i:<item id>" (a quest started by an item)',
  tip = "Who or what starts the quest.",
  norm = function(v) return asSet(v) end, stage = "q",
  test = function(c, q)
    local st = q.starts or {}
    for _, id in ipairs(list(st.npc)) do if c.set["n:" .. id] then return true end end
    for _, id in ipairs(list(st.object)) do if c.set["o:" .. id] then return true end end
    for _, id in ipairs(list(st.item)) do if c.set["i:" .. id] then return true end end
    return false
  end,
  describe = function(c, env)
    local names = {}
    for _, k in ipairs(c.list) do names[#names + 1] = giverName(k, sideOf(env)) end
    return "Giver: " .. joinNames(names, "or")
  end })

-- a hub's name from its key: the zones of the spec's zone filter first, else "near" its first giver
local function hubName(key, env, spec)
  local M = NS.Model
  local zones = spec and spec.filters and spec.filters.zone
  if M and type(M.hubs) == "function" and zones then
    for _, z in ipairs(type(zones) == "table" and zones or { zones }) do
      local ok, hubs = pcall(M.hubs, z, env and env.side)
      for _, h in ipairs(ok and hubs or {}) do if h.key == key then return h.name end end
    end
  end
  local g = tostring(key):match("^h:(.+)$")
  if g then return "near " .. giverName(g, sideOf(env)) end
  return tostring(key)
end

def({ key = "hub", title = "Hub", kind = "set", from = "Model.hubs of a zone",
  value = 'hub key or list ("h:n:<npc id>", as Model.hubs gives them)',
  tip = "A group of givers standing together in the quest's own zone.",
  norm = function(v) return asSet(v) end, stage = "row",
  test = function(c, q, row) return row.hubKey ~= nil and c.set[row.hubKey] == true end,
  describe = function(c, env, spec)
    local names = {}
    for _, k in ipairs(c.list) do names[#names + 1] = hubName(k, env, spec) end
    return "Hub: " .. joinNames(names, "or")
  end })

def({ key = "rewardItem", title = "Reward item", kind = "set", from = "search: items",
  value = "item id or list of ids", tip = "An item it gives, fixed or one to choose.",
  norm = function(v) return asSet(v) end, stage = "q",
  test = function(c, q)
    local r = q.reward
    if type(r) ~= "table" then return false end
    for _, it in ipairs(list(r.items)) do if c.set[it[1]] then return true end end
    for _, it in ipairs(list(r.choices)) do if c.set[it[1]] then return true end end
    return false
  end,
  describe = function(c, env)
    local names = {}
    for _, id in ipairs(c.list) do names[#names + 1] = itemName(id, sideOf(env)) end
    return "Reward: " .. joinNames(names, "or")
  end })

def({ key = "money", title = "Money, at least", kind = "number", value = "copper (10000 = 1g)",
  tip = "The money it gives. A quest whose reward is not known yet never matches.",
  norm = function(v) if type(v) == "number" then return { min = v } end return nil end, stage = "q",
  test = function(c, q)
    local r = q.reward
    local m = type(r) == "table" and (r.money or 0) or nil
    return type(m) == "number" and m >= c.min
  end,
  describe = function(c) return "Money at least " .. money(c.min) end })

def({ key = "rep", title = "Reputation", kind = "set", from = "factions (job:values(\"rep\") or DB.faction)",
  value = "faction id or list; min = n (at least that much); true = any reputation at all",
  tip = "Reputation it gives with a faction.",
  norm = function(v)
    if v == true then return { any = true, set = {}, list = {} } end
    local c = asSet(v)
    if not c then return nil end
    c.min = tonumber(c.min)
    return c
  end, stage = "q",
  test = function(c, q)
    for _, rr in ipairs(list(q.repReward)) do
      if type(rr) == "table" and rr[1] then
        local amt = rr[2] or 0
        if (c.any or c.set[rr[1]]) and amt ~= 0 and (not c.min or amt >= c.min) then return true end
      end
    end
    return false
  end,
  describe = function(c)
    if c.any then return "Gives reputation" end
    local names = {}
    for _, f in ipairs(c.list) do names[#names + 1] = NS.Rules and NS.Rules.factionName(f) or tostring(f) end
    return "Reputation: " .. joinNames(names, "or") .. (c.min and (", at least " .. threshold("rep", c.min)) or "")
  end })

def({ key = "chain", title = "Chain", kind = "set", from = "Chains (Chains.of(id).key, Chains.find)",
  value = 'chain key or list ("c<root id>"); true = in any chain; false = in none',
  -- the GROUP of chains that touch (Chains.of), not one line: a group can hold several lines, so its rows carry
  -- different "N of M" (second review of M1-056); the words say "chain group" and claim no step count
  tip = "The chain group a quest belongs to: chains that lead into each other, each with its own steps.",
  norm = function(v)
    if v == true or v == false then return { flag = v, set = {}, list = {} } end
    return asSet(v)
  end, stage = "q",
  test = function(c, q, x)
    local ch = NS.Chains and NS.Chains.of(q.id, x.side)
    if c.flag ~= nil then return (ch ~= nil) == c.flag end
    return ch ~= nil and c.set[ch.key] == true
  end,
  describe = function(c, env)
    if c.flag == true then return "In a chain" end
    if c.flag == false then return "Not in a chain" end
    local names = {}
    for _, k in ipairs(c.list) do
      local root = tonumber(tostring(k):match("^c(%-?%d+)$"))
      local ch = root and NS.Chains and NS.Chains.of(root, sideOf(env))
      names[#names + 1] = ch and ch.name or tostring(k)
    end
    return "Chain group: " .. joinNames(names, "or")
  end })

-- "not yet seen in Forever": a value whose origin is the original game (PLAN 3.4, origin "classic", the ~).
-- By default the values the table marks ~ (Model.questRow: name, level, level needed, XP), 556 quests on the data
-- of 2026-11-17; `all = true` looks at every field, which holds for 4,201 of 5,543 (mostly home, starts and ends,
-- which no column marks), so it is the option, not the default.
Query.UNSEEN_FIELDS = { "name", "level", "minLevel", "xp" }
local function unseen(q, all)
  if q.xpSrc == "classic" then return true end
  local src = type(q.src) == "table" and q.src or {}
  if all then
    for _, o in pairs(src) do if o == "classic" then return true end end
    return false
  end
  for _, f in ipairs(Query.UNSEEN_FIELDS) do if src[f] == "classic" then return true end end
  return false
end
Query.unseen = unseen   -- (q [, all]) -> bool

def({ key = "unseen", title = "Not yet seen in Forever", kind = "flag",
  value = 'true = only quests with an original-game value (name, level, level needed, XP), false = hide them; '
    .. '"all" / { all = true } = an original-game value in any field of the record',
  tip = "A value of the quest comes from the original game and has not been seen in Forever.",
  norm = function(v)
    if v == "all" then return { on = true, all = true } end
    if type(v) == "table" and (v.on == true or v.on == false or v.on == nil) and v.all ~= nil then
      return { on = v.on ~= false, all = v.all == true }
    end
    return asFlag(v)
  end, stage = "q",
  test = function(c, q) return unseen(q, c.all) == c.on end,
  describe = function(c)
    local t = c.on and "Not yet seen in Forever" or "Without original-game values"
    return t .. (c.all and ", any field" or "")
  end })

def({ key = "consider", title = "Quests to consider", kind = "set", from = "consider kinds", optional = true,
  value = 'kind or list ("bring", "spot", ...)', tip = "Advice from the \"Quests to consider\" table.",
  norm = function(v) return asSet(v) end, stage = "q",
  test = function(c, q, x)
    local C = consider()
    if not C then return true end
    local ok, rows = pcall(C.forQuest, q.id, x.env)
    if not ok or type(rows) ~= "table" then return false end
    for _, r in ipairs(rows) do if type(r) == "table" and c.set[r.kind] then return true end end
    return false
  end,
  describe = function(c)
    local names = {}
    for _, k in ipairs(c.list) do names[#names + 1] = considerText(k) end
    return "To consider: " .. joinNames(names, "or")
  end })

def({ key = "text", title = "Text", kind = "text", value = "plain text (any case)",
  tip = "Found in the quest's name or objective text; a number also finds the quest's id.",
  norm = function(v)
    if type(v) ~= "string" then return nil end
    local t = v:gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return nil end
    return { text = v, needle = lower(t), id = tonumber(t) }
  end, stage = "q",
  test = function(c, q)
    if c.id and q.id == c.id then return true end
    if type(q.name) == "string" and find(lower(q.name), c.needle, 1, true) then return true end
    if type(q.text) == "string" and find(lower(q.text), c.needle, 1, true) then return true end
    for _, o in ipairs(list(q.objectives)) do
      if type(o) == "table" and type(o.text) == "string" and find(lower(o.text), c.needle, 1, true) then return true end
    end
    return false
  end,
  describe = function(c) return 'Text: "' .. c.text .. '"' end })

local function available(d) return not d.optional or consider() ~= nil end

function Query.filters()
  local out = {}
  for _, d in ipairs(FILTERS) do if available(d) then out[#out + 1] = d end end
  return out
end
function Query.filter(key)
  local d = BYKEY[key]
  if d and available(d) then return d end
  return nil
end

-- The choices of a set filter, for a dropdown. nil for the ones found by searching (giver, hub, rewardItem, rep,
-- chain): use DB.find / Chains.find, or job:values(key) for what the current result carries.
function Query.values(key, env)
  if key == "state" then
    local out = {}
    for _, s in ipairs(Query.STATES) do out[#out + 1] = { value = s, text = stateText(s) } end
    return out
  elseif key == "side" then
    local out = {}
    for _, s in ipairs(Query.SIDES) do out[#out + 1] = { value = s.value, text = s.text } end
    return out
  elseif key == "labels" then
    local out = {}
    for _, l in ipairs(Query.labels()) do out[#out + 1] = { value = l.key, text = l.text, group = l.group } end
    return out
  elseif key == "consider" then
    if not consider() then return nil end
    local out = {}
    for _, k in ipairs(considerKinds()) do out[#out + 1] = { value = k.value, text = k.text } end
    return out
  elseif key == "zone" then
    local out = {}
    local M = NS.Model
    if M and type(M.zoneList) == "function" then
      for _, z in ipairs(M.zoneList(env or {}, { counts = false, ranges = false })) do
        out[#out + 1] = { value = z.key, text = z.name, group = z.group }
      end
    end
    return out
  end
  return nil
end

-- ---------------------------------------------------------------- the row
local function chanceOf(q, side)
  -- per item objective the best drop chance among its droppers; the worst of those over the objectives
  local d = DB()
  local worst, known, items = nil, 0, 0
  for _, o in ipairs(list(q.objectives)) do
    if type(o) == "table" and o.kind == "item" then
      items = items + 1
      local it = d and type(d.item) == "function" and d.item(o.id, side) or nil
      local best
      local chances = it and (d.questChances and d.questChances(it) or it.chance)
      for _, v in pairs(type(chances) == "table" and chances or {}) do
        if type(v) == "number" and (not best or v > best) then best = v end
      end
      if best then
        known = known + 1
        if not worst or best < worst then worst = best end
      end
    end
  end
  return worst, known, items
end

-- Model.questRow plus:
--   q (the record), zoneKey, zoneName, sortName (lower case), giverKeys ("n:"/"o:"/"i:"), labelKeys {[key] = true},
--   typeText (objective kinds), otherText (the other labels), rewardKnown, money (nil = not known), items, choices,
--   rep = { {faction, amount, name} }, chain (Chains.pos or nil: the line's step), group (Chains.of or nil: the chain
--   group, the "chain" filter's), endsIn, endsInName, opens (count),
--   chance / chanceKnown / chanceItems (drop chance of the worst item objective), unseen, sideKey ("A"|"H"|"both")
local function augment(row, q, env, side)
  row.q = q
  row.zoneKey = q.home
  row.zoneName = q.home and zoneName(q.home, env) or nil
  row.sortName = lower(row.name or "")
  local gk = {}
  local st = q.starts or {}
  for _, id in ipairs(list(st.npc)) do gk[#gk + 1] = "n:" .. id end
  for _, id in ipairs(list(st.object)) do gk[#gk + 1] = "o:" .. id end
  for _, id in ipairs(list(st.item)) do gk[#gk + 1] = "i:" .. id end
  row.giverKeys = gk
  local keys, typ, other = {}, {}, {}
  for _, l in ipairs(row.labels or {}) do
    keys[l.key] = true
    local t = l.text
    if l.group == "objective" then typ[#typ + 1] = t else other[#other + 1] = t end
  end
  row.labelKeys, row.typeText, row.otherText = keys, table.concat(typ, ", "), table.concat(other, ", ")
  local r = q.reward
  row.rewardKnown = type(r) == "table"
  row.money = row.rewardKnown and (r.money or 0) or nil
  row.items = row.rewardKnown and list(r.items) or {}
  row.choices = row.rewardKnown and list(r.choices) or {}
  local rep = {}
  for _, rr in ipairs(list(q.repReward)) do
    if type(rr) == "table" and rr[1] and tonumber(rr[2]) then
      rep[#rep + 1] = { faction = rr[1], amount = tonumber(rr[2]), name = NS.Rules.factionName(rr[1]) }
    end
  end
  table.sort(rep, function(a, b)
    if a.amount ~= b.amount then return a.amount > b.amount end
    return a.faction < b.faction
  end)
  row.rep = rep
  -- chain: the quest's step on its line, the quest page's numbers (Chains.pos, kept per quest: thousands of rows);
  -- group: the chain group it is in (Chains.of), what the "chain" filter and its values mean (M1-056)
  row.chain = NS.Chains and type(NS.Chains.pos) == "function" and NS.Chains.pos(q.id, env) or nil
  row.group = NS.Chains and NS.Chains.of(q.id, side) or nil
  row.endsIn = type(q.endsIn) == "number" and q.endsIn or nil
  if row.endsIn then
    local d = DB()
    local z = d and type(d.zone) == "function" and d.zone("m" .. row.endsIn) or nil
    if z then row.endsInName = zoneName("m" .. row.endsIn, env)
    elseif type(env.mapInfo) == "function" then
      local ok, info = pcall(env.mapInfo, row.endsIn)
      row.endsInName = ok and type(info) == "table" and info.name or ("map " .. row.endsIn)
    else
      row.endsInName = "map " .. row.endsIn
    end
  end
  row.opens = #list(q.opens)
  row.chance, row.chanceKnown, row.chanceItems = chanceOf(q, side)
  row.unseen = unseen(q)            -- diagnostic only (Query.UNSEEN_FIELDS)
  row.sideKey = q.side or "both"
  return row
end

-- One row for a quest record, as the job builds it (exposed for other lists of quests).
function Query.row(q, env)
  env = env or {}
  local row = NS.Model.questRow(q, env, q.home, "main")
  return augment(row, q, env, sideOf(env))
end

-- ---------------------------------------------------------------- the columns
local COLUMNS = {}
local COLKEY = {}
local function col(d)
  d.sortable = d.sortable ~= false
  d.align = d.align or "left"
  COLUMNS[#COLUMNS + 1] = d; COLKEY[d.key] = d
end
local NONE, UNKNOWN = "-", "?"

local function rewardCount(row)
  local parts = {}
  if #row.choices > 0 then parts[#parts + 1] = "1 of " .. #row.choices end
  if #row.items > 0 then parts[#parts + 1] = #row.items .. (#row.items == 1 and " item" or " items") end
  return table.concat(parts, " + ")
end
local function itemLines(row, side)
  local out = {}
  local function name(it) return itemName(it[1], side) .. (((it[2] or 1) > 1) and (" x" .. it[2]) or "") end
  if #row.choices > 0 then
    out[#out + 1] = "Choose one:"
    for _, it in ipairs(row.choices) do out[#out + 1] = "  " .. name(it) end
  end
  if #row.items > 0 then
    out[#out + 1] = "You will receive:"
    for _, it in ipairs(row.items) do out[#out + 1] = "  " .. name(it) end
  end
  return out
end
local function repText(e) return (e.amount >= 0 and "+" or "") .. e.amount .. " " .. e.name end

col({ key = "name", title = "Quest", default = true,
  cell = function(r) return r.name .. ((r.marks and r.marks ~= "") and (" " .. r.marks) or "") end,
  sort = function(r) return r.sortName end,
  tip = function(r) return { r.name, "Quest " .. r.id } end })
col({ key = "level", title = "Level", align = "right", default = true,
  cell = function(r)
    if r.level == -1 then return "scales" end
    return r.level and tostring(r.level) or UNKNOWN
  end,
  sort = function(r) return r.level end })
col({ key = "needs", title = "Needs", align = "right", default = true,
  cell = function(r) return r.minLevel and tostring(r.minLevel) or UNKNOWN end,
  sort = function(r) return r.minLevel end })
col({ key = "xpNow", title = "XP", align = "right", default = true,
  cell = function(r)
    if r.xpNote == "max" then return NONE end
    if r.xp == nil then return UNKNOWN end
    return num(r.xp)
  end,
  sort = function(r) return r.xp end,
  tip = function(r) return { "XP at your level", NS.Xp.line(r.q) } end })
col({ key = "xpFull", title = "Full XP", align = "right", default = false,
  cell = function(r) return r.xpFull and num(r.xpFull) or UNKNOWN end,
  sort = function(r) return r.xpFull end })
col({ key = "money", title = "Money", align = "right", default = true,
  cell = function(r)
    if r.money == nil then return UNKNOWN end
    if r.money == 0 then return NONE end
    return money(r.money)
  end,
  sort = function(r) return r.money end })
col({ key = "reward", title = "Reward", default = true,
  cell = function(r)
    if not r.rewardKnown then return UNKNOWN end
    local t = rewardCount(r)
    return t ~= "" and t or NONE
  end,
  -- the item names, choices first: sorting groups quests that give the same items
  sort = function(r)
    if not r.rewardKnown then return nil end
    local names = {}
    for _, it in ipairs(r.choices) do names[#names + 1] = lower(itemName(it[1])) end
    for _, it in ipairs(r.items) do names[#names + 1] = lower(itemName(it[1])) end
    return table.concat(names, "\1")
  end,
  tip = function(r) local t = itemLines(r); return #t > 0 and t or nil end })
col({ key = "rep", title = "Reputation", default = true,
  cell = function(r)
    if #r.rep == 0 then return NONE end
    return repText(r.rep[1]) .. (#r.rep > 1 and (" (+" .. (#r.rep - 1) .. ")") or "")
  end,
  sort = function(r) return r.rep[1] and r.rep[1].amount or nil end,
  tip = function(r)
    if #r.rep == 0 then return nil end
    local t = {}
    for _, e in ipairs(r.rep) do t[#t + 1] = repText(e) end
    return t
  end })
col({ key = "giver", title = "Giver", default = true,
  cell = function(r) return r.starts or UNKNOWN end,
  sort = function(r) return r.starts and lower(r.starts) or nil end })
col({ key = "hub", title = "Hub", default = false,
  cell = function(r) return r.hub or NONE end,
  sort = function(r) return r.hub and lower(r.hub) or nil end })
col({ key = "zone", title = "Zone", default = false,
  cell = function(r) return r.zoneName or UNKNOWN end,
  sort = function(r) return r.zoneName and lower(r.zoneName) or nil end })
col({ key = "type", title = "Type", default = true,
  cell = function(r) return r.typeText ~= "" and r.typeText or NONE end,
  sort = function(r) return r.typeText ~= "" and lower(r.typeText) or nil end })
col({ key = "labels", title = "Labels", default = false,
  cell = function(r) return r.otherText ~= "" and r.otherText or NONE end,
  sort = function(r) return r.otherText ~= "" and lower(r.otherText) or nil end,
  tip = function(r)
    local t = {}
    for _, l in ipairs(r.labels or {}) do t[#t + 1] = l.text .. ": " .. (l.tip or "") end
    return #t > 0 and t or nil
  end })
col({ key = "chain", title = "Chain", default = false,
  cell = function(r) return r.chain and (r.chain.index .. " of " .. r.chain.count) or NONE end,
  -- by chain name, then the line, then the step: a chain's quests sit together in order. sortName is the plain name
  -- (no tag: Chains.pos works the tagged one out only when read, M1-056's second review: sorting asked it of every row)
  sort = function(r)
    local c = r.chain
    return c and (lower(c.sortName or c.name or "") .. "\1" .. tostring(c.key) .. "\1" .. format("%04d", c.index)) or nil
  end,
  tip = function(r) return r.chain and { r.chain.name } or nil end })
col({ key = "state", title = "State", default = true,
  cell = function(r) return stateText(r.state) end,
  sort = function(r) return NS.Model.STATE_ORDER[r.state] or 99 end,
  tip = function(r) return { r.stateText } end })
col({ key = "endsIn", title = "Ends in", default = false,
  cell = function(r) return r.endsInName or NONE end,
  sort = function(r) return r.endsInName and lower(r.endsInName) or nil end })
col({ key = "opens", title = "Opens", align = "right", default = false,
  cell = function(r) return r.opens > 0 and tostring(r.opens) or NONE end,
  sort = function(r) return r.opens end })
col({ key = "chance", title = "Drop chance", align = "right", default = false,
  cell = function(r)
    if not r.chance then return r.chanceItems > 0 and UNKNOWN or NONE end
    local t = NS.Model.chanceText(r.chance) or UNKNOWN
    return t .. (r.chanceKnown < r.chanceItems and " ?" or "")
  end,
  sort = function(r) return r.chance end,
  tip = function(r)
    if r.chanceItems == 0 then return nil end
    return { "The likeliest drop of the hardest item to find.",
      r.chanceKnown .. " of " .. r.chanceItems .. " items to collect have a drop chance recorded." }
  end })
col({ key = "side", title = "Side", default = false,
  cell = function(r) return SIDE_TEXT[r.sideKey] end,
  sort = function(r) return r.sideKey end })
col({ key = "id", title = "Id", align = "right", default = false,
  cell = function(r) return tostring(r.id) end,
  sort = function(r) return r.id end })

function Query.columns() local out = {} for i, c in ipairs(COLUMNS) do out[i] = c end return out end
function Query.column(key) return COLKEY[key] end
-- The column keys on at first, in order.
function Query.defaultColumns()
  local out = {}
  for _, c in ipairs(COLUMNS) do if c.default then out[#out + 1] = c.key end end
  return out
end

-- ---------------------------------------------------------------- ordering
local function before(va, vb, desc)
  -- -> true (a first), false (b first), nil (equal); nil values last whatever the direction
  if va == vb then return nil end
  if va == nil then return false end
  if vb == nil then return true end
  local ta, tb = type(va), type(vb)
  if ta ~= tb then return ta < tb end     -- never mixed in one column; a fixed order all the same
  if desc then return va > vb end
  return va < vb
end
local function sortRows(rows, sort)
  sort = type(sort) == "table" and sort or {}
  local c = COLKEY[sort.key]
  local desc = sort.desc == true
  for _, r in ipairs(rows) do
    local ok, v = true, nil
    if c then ok, v = pcall(c.sort, r) end
    r._sk = ok and v or nil
  end
  table.sort(rows, function(a, b)
    local o = before(a._sk, b._sk, desc)
    if o ~= nil then return o end
    o = before(a.level, b.level, false)
    if o ~= nil then return o end
    o = before(a.sortName, b.sortName, false)
    if o ~= nil then return o end
    return a.id < b.id
  end)
  return rows
end
function Query.sortRows(rows, sort) return sortRows(rows, sort) end

-- ---------------------------------------------------------------- compiling a spec
local function complain(notes, text)
  if Query.strict then error("Query: " .. text, 3) end
  notes[#notes + 1] = text
end

local STAGE_ORDER = { q = 1, state = 2, row = 3 }
local function compile(spec, env)
  spec = type(spec) == "table" and spec or {}
  local notes, tests = {}, {}
  for key, v in pairs(type(spec.filters) == "table" and spec.filters or {}) do
    local d = BYKEY[key]
    if not d then complain(notes, "unknown filter \"" .. tostring(key) .. "\" left out")
    elseif not available(d) then notes[#notes + 1] = "filter \"" .. key .. "\" left out: its data is not loaded"
    else
      local ok, c = pcall(d.norm, v, env)
      if not ok then complain(notes, "filter \"" .. key .. "\": " .. tostring(c))
      elseif c ~= nil then tests[#tests + 1] = { d = d, c = c } end
    end
  end
  -- cheap tests first, then the ones that need the state, then the ones that need the row; a fixed order within
  local pos = {}
  for i, d in ipairs(FILTERS) do pos[d] = i end
  table.sort(tests, function(a, b)
    local sa, sb = STAGE_ORDER[a.d.stage], STAGE_ORDER[b.d.stage]
    if sa ~= sb then return sa < sb end
    return pos[a.d] < pos[b.d]
  end)
  local sort = type(spec.sort) == "table" and spec.sort or nil
  if sort and sort.key ~= nil and not COLKEY[sort.key] then
    complain(notes, "unknown sort column \"" .. tostring(sort.key) .. "\": sorted by level")
    sort = nil
  end
  local cols = {}
  for _, k in ipairs(type(spec.columns) == "table" and spec.columns or Query.defaultColumns()) do
    if COLKEY[k] then cols[#cols + 1] = k else complain(notes, "unknown column \"" .. tostring(k) .. "\" left out") end
  end
  return tests, sort, cols, notes
end

-- ---------------------------------------------------------------- the job
local Job = {}
Job.__index = Job
local current = nil

local function judgeOne(job, id)
  local env, side = job.env, job.side
  local d = DB()
  local q = d.quest(id, side)
  if not q then return end
  local x = job.x
  x.env, x.side, x.state, x.reasons = env, side, nil, nil
  local i, tests = 1, job.tests
  while i <= #tests and tests[i].d.stage == "q" do
    if not tests[i].d.test(tests[i].c, q, x) then return end
    i = i + 1
  end
  if i <= #tests and tests[i].d.stage == "state" then
    x.state, x.reasons = NS.Rules.state(q, env)
    while i <= #tests and tests[i].d.stage == "state" do
      if not tests[i].d.test(tests[i].c, q, x) then return end
      i = i + 1
    end
  end
  local row = augment(NS.Model.questRow(q, env, q.home, "main"), q, env, side)
  while i <= #tests do
    if not tests[i].d.test(tests[i].c, q, row) then return end
    i = i + 1
  end
  job.found[#job.found + 1] = row
end

-- Chains.of(id, side) is the same for every quest of one group but the step index, and it re-sorts the group on
-- every call (about 0.07 ms a quest on the real data; the row's group and the chain filter call it; the numbers
-- shown come from Chains.pos, which keeps its own answers). While a job's step runs, NS.Chains.of
-- answers from a memo per group root (Chains.index), with the index from Chains.depth: the same values Chains.of
-- gives. It is put back after the step, also when a quest fails. Other sides, or no index, go to the real one.
local function chainMemo(job)
  local C = NS.Chains
  if type(C) ~= "table" or type(C.of) ~= "function" or type(C.index) ~= "function" or type(C.depth) ~= "function" then
    return nil
  end
  local real, side = C.of, job.env.side
  local okI, ix = pcall(C.index, side)
  if not okI or type(ix) ~= "table" or type(ix.comp) ~= "table" then return nil end
  job.chainGroups = job.chainGroups or {}
  local groups = job.chainGroups
  return function(id, s)
    if type(s) == "table" then s = s.side end
    if s ~= side then return real(id, s) end
    local root = ix.comp[id]
    if not root then return nil end
    local g = groups[root]
    if g == nil then
      local c = real(id, s)
      groups[root] = c or false
      return c
    end
    if g == false then return nil end
    local out = {}
    for k, v in pairs(g) do out[k] = v end
    out.index = C.depth(id, side)
    return out
  end, real
end

-- -> done (true once the rows are sorted, or the job was cancelled or replaced)
function Job:step(budget)
  if self.done then return true end
  if self.cancelled or (not self.keep and current ~= self) then
    self.cancelled, self.done, self.found = true, true, {}
    return true
  end
  budget = budget or Query.BUDGET
  local S = self.stats
  S.steps = S.steps + 1
  if self.pos > #self.queue then
    sortRows(self.found, self.order)      -- the sort is a step of its own
    self.done = true
    return true
  end
  local n = 0
  local memo, real = chainMemo(self)
  if memo then NS.Chains.of = memo end
  while n < budget and self.pos <= #self.queue do
    local id = self.queue[self.pos]
    self.pos = self.pos + 1
    n = n + 1
    -- a quest hidden as "not in the game yet" (Model.notInGameHidden, ticket P2-055) is in no result; the settings'
    -- switch (env.showNotInGame) brings them back, and a quest in the log or handed in is never hidden
    local M = NS.Model
    if M and type(M.notInGameHidden) == "function" and M.notInGameHidden(id, self.env) then
      S.notInGame = (S.notInGame or 0) + 1
    else
      local ok, e = pcall(judgeOne, self, id)
      if not ok then self.errors[#self.errors + 1] = { id = id, error = tostring(e) } end
    end
  end
  if memo and NS.Chains.of == memo then NS.Chains.of = real end
  S.judged = S.judged + n
  if n > S.most then S.most = n end
  return false
end

function Job:rows() if self.done and not self.cancelled then return self.found end return nil end
function Job:ids()
  local rows = self:rows()
  if not rows then return nil end
  local out = {}
  for i, r in ipairs(rows) do out[i] = r.id end
  return out
end
function Job:progress() return self.pos - 1, #self.queue end
function Job:cancel() self.cancelled, self.done, self.found = true, true, {} end
function Job:sort(key, desc)
  if key ~= nil and not COLKEY[key] then complain(self.notes, "unknown sort column \"" .. tostring(key) .. "\"") return self.found end
  self.order = { key = key, desc = desc == true }
  if self.done and not self.cancelled then sortRows(self.found, self.order) end
  return self.found
end
-- The values the found rows carry for one filter, most common first: { {value, text, n} }
function Job:values(key)
  local count, text, order = {}, {}, {}
  local function add(v, t)
    if v == nil then return end
    if not count[v] then count[v] = 0; text[v] = t; order[#order + 1] = v end
    count[v] = count[v] + 1
  end
  for _, r in ipairs(self.found or {}) do
    if key == "zone" then add(r.zoneKey, r.zoneName)
    elseif key == "giver" then for _, k in ipairs(r.giverKeys) do add(k, giverName(k, self.side)) end
    elseif key == "hub" then add(r.hubKey, r.hub)
    elseif key == "rewardItem" then
      for _, it in ipairs(r.choices) do add(it[1], itemName(it[1], self.side)) end
      for _, it in ipairs(r.items) do add(it[1], itemName(it[1], self.side)) end
    elseif key == "rep" then for _, e in ipairs(r.rep) do add(e.faction, e.name) end
    elseif key == "chain" then if r.group then add(r.group.key, r.group.name) end
    elseif key == "state" then add(r.state, stateText(r.state))
    elseif key == "side" then add(r.sideKey, SIDE_TEXT[r.sideKey])
    elseif key == "labels" then for k in pairs(r.labelKeys) do add(k, labelText(k)) end
    end
  end
  local out = {}
  for _, v in ipairs(order) do out[#out + 1] = { value = v, text = text[v], n = count[v] } end
  table.sort(out, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return tostring(a.text) < tostring(b.text)
  end)
  return out
end

-- Query.start(spec, env [, opts]) -> job. opts.keep = true: does not replace the job started before it; opts.ids:
-- the queue is those quest ids.
function Query.start(spec, env, opts)
  env = type(env) == "table" and env or {}
  opts = type(opts) == "table" and opts or {}
  local tests, sort, cols, notes = compile(spec, env)
  local d = DB()
  -- opts.ids: the queue is those quest ids, in that order (a list judging its own rows); else every quest id
  local queue
  if type(opts.ids) == "table" then
    queue = {}
    for _, id in ipairs(opts.ids) do if type(id) == "number" then queue[#queue + 1] = id end end
  else
    queue = d and type(d.questIds) == "function" and d.questIds() or {}
  end
  local job = setmetatable({
    spec = spec, env = env, side = sideOf(env), tests = tests, order = sort, columns = cols, notes = notes,
    queue = queue, pos = 1, found = {}, errors = {},
    x = {}, done = false, cancelled = false, keep = opts.keep == true,
    stats = { steps = 0, judged = 0, most = 0 },
  }, Job)
  if not job.keep then current = job end
  return job
end

function Query.run(spec, env)
  local job = Query.start(spec, env, { keep = true })
  while not job:step(huge) do end
  return job:rows(), job
end

-- ---------------------------------------------------------------- words
function Query.describe(spec, env)
  spec = type(spec) == "table" and spec or {}
  local f = type(spec.filters) == "table" and spec.filters or {}
  local parts, texts = {}, {}
  for _, d in ipairs(FILTERS) do
    local v = f[d.key]
    if v ~= nil and available(d) then
      local ok, c = pcall(d.norm, v, env)
      if ok and c ~= nil then
        local ok2, t = pcall(d.describe, c, env, spec)
        if ok2 and type(t) == "string" and t ~= "" then
          parts[#parts + 1] = { key = d.key, text = t }
          texts[#texts + 1] = t
        end
      end
    end
  end
  if #texts == 0 then return "Every quest", parts end
  return table.concat(texts, SEP), parts
end

return Query
