-- Kobold's Candle: "Quests to consider" for one character (work item C1, notes/consider.md). Pure logic: no game
-- call, nothing read from another module at load.
--
--   Consider.setData(t)           the table tools/consider.py writes (tools/out/consider.json), shape:
--       { quests = { A = { [id] = { name, level, minLevel, side, classes = {ids} | nil, races = {ids} | nil } }, H = ... },
--         A = { [zoneKey] = { row, ... } }, H = { ... } }
--     a row = { id, kind = "also" | "before" | "back" | "crumb" | "note", zone, quests = {ids}, other = {ids},
--               level, origin = "derived" | "owner", text (note only), place = { map, x, y, r },
--               hub = { name, who, x, y } (also), from = { zone, name, who } | { map, x, y, who } (also, crumb),
--               froms = { { zone, name } } and any = true|false (before), ender = { ... far | zone, name, who } (back) }
--     Ids may be numbers or strings (JSON keys); both are read. Without setData the packed NS.DataConsider is read.
--   Consider.rows(zoneKey, env) -> { shown row, ... }   the rows of one zone that still matter to this character
--   Consider.forQuest(questId, env) -> { shown row, ... }   every row (any zone) that names the quest
--     a shown row = { id, kind, zone, text, quests = {ids named, in the order of the text}, subject = id,
--                     dim = true | nil, level, place, origin, row = <the data row> }
--
-- What filters a row (env as PLAN 3.3; a nil value means "not known" and never hides anything):
--   every kind: the subject quest is done (env.done, or mark "done"), or cannot be taken (side, class, race)
--   also:   the exception is in the log; every quest of the area is done or cannot be taken
--   before: the prerequisite is done (with several "any of" prerequisites: one of them)
--   back:   the first quest is done (the player has been sent back already) or the second is
--   crumb:  the destination is in the log, or the lead-in is done or in the log
-- Dimmed, not hidden (PLAN 4.3): the subject is grey (level below env.level - env.trivial, only when the game gave
-- its grey range) or needs more than env.soon (3) levels above the character.
-- The words state a fact and the player decides: no row says what to do next.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Consider = {}
NS.Consider = Consider

local type, pairs, ipairs, tostring, tonumber, floor = type, pairs, ipairs, tostring, tonumber, math.floor
local format, concat = string.format, table.concat

local DATA
function Consider.setData(t) DATA = t; Consider.reset() end
local function data()
  if type(DATA) == "table" then return DATA end
  if type(NS.DataConsider) == "table" then return NS.DataConsider end
  return nil
end

local index                                  -- side -> questId -> { {zone, i} }
function Consider.reset() index = nil end

local function get(t, id)
  if type(t) ~= "table" or id == nil then return nil end
  local v = t[id]
  if v == nil then v = t[tostring(id)] end
  if v == nil and type(id) == "string" then v = t[tonumber(id)] end
  return v
end

local function sideOf(env)
  local s = type(env) == "table" and env.side or nil
  if s == "A" or s == "H" then return s end
  return "A"                                 -- DB.quest(id) with no side gives the Alliance view (PLAN 3.4)
end

local function fact(side, id)
  local d = data()
  return d and get(get(d.quests, side), id) or nil
end

local function has(list, v)
  if type(list) ~= "table" or v == nil then return nil end
  for _, x in ipairs(list) do if x == v then return true end end
  for k, x in pairs(list) do if x == true and (k == v or tonumber(k) == v) then return true end end
  return false
end

local function done(env, id)
  if type(env) ~= "table" then return false end
  local d, m = env.done, env.mark
  if type(d) == "table" and (get(d, id) == true) then return true end
  if type(m) == "table" and get(m, id) == "done" then return true end
  return false
end

local function inLog(env, id)
  local l = type(env) == "table" and env.log or nil
  return type(l) == "table" and get(l, id) ~= nil or false
end

-- false only when it definitely cannot be taken; an unknown env value never hides a row
local function takeable(env, side, id)
  local f = fact(side, id)
  if not f then return true end
  if f.side and f.side ~= side then return false end
  local ci = type(env) == "table" and (env.classIndex or env.class) or nil
  if type(f.classes) == "table" and #f.classes > 0 and type(ci) == "number" and not has(f.classes, ci) then
    return false
  end
  local ri = type(env) == "table" and (env.raceIndex or env.race) or nil
  if type(f.races) == "table" and #f.races > 0 and type(ri) == "number" and not has(f.races, ri) then
    return false
  end
  return true
end

local function name(side, id)
  local f = fact(side, id)
  return (f and f.name) or ("quest " .. tostring(id))
end

local function coords(p)
  if type(p) ~= "table" or type(p.x) ~= "number" then return nil end
  return format("(%d, %d)", floor(p.x + 0.5), floor(p.y + 0.5))
end

local function pickedUp(f)
  if type(f) ~= "table" then return "picked up elsewhere" end
  if f.name then return "picked up in " .. f.name .. (f.who and (" from " .. f.who) or "") end
  local c = coords(f)
  if f.who and c then return "from " .. f.who .. " " .. c end
  if f.who then return "from " .. f.who end
  return "giver not placed"
end

-- the words of one row; returns text, ids named (in the order of the text)
function Consider.words(row, side)
  side = side or "A"
  local k = row.kind
  local q = row.quests or {}
  local o = row.other or {}
  local n = function(id) return name(side, id) end
  if k == "also" then
    local hub = row.hub or {}
    local list = {}
    for _, id in ipairs(o) do list[#list + 1] = n(id) end
    local at = coords(row.place)
    return format("%s (%s) is done where %d quest%s from near %s %s: %s.", n(q[1]), pickedUp(row.from), #o,
      #o == 1 and "" or "s", hub.who or "another giver", at and ("are " .. at) or "are",
      concat(list, ", ")), { q[1], unpack(o) }
  elseif k == "before" then
    local parts = {}
    for i, id in ipairs(o) do
      local fr = row.froms and row.froms[i] or row.from
      parts[#parts + 1] = n(id) .. (fr and fr.name and (" (" .. fr.name .. ")") or "")
    end
    local need = #parts > 1 and ("one of " .. concat(parts, ", ")) or parts[1] or "a quest"
    return format("%s needs %s first: a quest from another zone, not a lead-in.", n(q[1]), need),
      { q[1], unpack(o) }
  elseif k == "back" then
    local e = row.ender or {}
    local where
    if e.far then where = format("%d map units away", e.far) .. (e.who and (" (" .. e.who .. ")") or "")
    elseif e.name then where = "in " .. e.name .. (e.who and (" (" .. e.who .. ")") or "")
    else where = "elsewhere" end
    local at = coords(row.place)
    return format("%s and %s are done at the same place%s; %s is turned in %s, and %s needs it first.",
      n(q[1]), n(q[2]), at and (" " .. at) or "", n(q[1]), where, n(q[2])), { q[1], q[2] }
  elseif k == "crumb" then
    local f = row.from or {}
    return format("%s (%s) leads to %s here, and is lost once %s is taken.", n(o[1]),
      f.name and ("in " .. f.name) or "elsewhere", n(q[1]), n(q[1])), { o[1], q[1] }
  end
  local ids = { q[1] }
  for _, id in ipairs(o) do ids[#ids + 1] = id end
  return row.text or "", ids
end

local function dimmed(env, side, id, level)
  if type(env) ~= "table" or type(env.level) ~= "number" then return nil end
  local f = fact(side, id) or {}
  local lv = f.level or level
  if type(lv) == "number" and lv > 0 and type(env.trivial) == "number" and lv < env.level - env.trivial then
    return true
  end
  local need = f.minLevel or lv
  if type(need) == "number" and need > env.level + (type(env.soon) == "number" and env.soon or 3) then
    return true
  end
  return nil
end

local function allGone(env, side, ids)
  for _, id in ipairs(ids or {}) do
    if not done(env, id) and takeable(env, side, id) then return false end
  end
  return true
end

-- does the row still matter? (the filters at the top of the file)
function Consider.matters(row, env, side)
  side = side or sideOf(env)
  local q, o = row.quests or {}, row.other or {}
  local s = q[1]
  if s == nil then return false end
  if done(env, s) or not takeable(env, side, s) then return false end
  local k = row.kind
  if k == "also" then
    if inLog(env, s) then return false end
    if allGone(env, side, o) then return false end
  elseif k == "before" then
    if #o == 0 then return false end
    for _, id in ipairs(o) do if done(env, id) then return false end end
    if allGone(env, side, o) then return false end
  elseif k == "back" then
    if q[2] == nil or done(env, q[2]) or not takeable(env, side, q[2]) then return false end
  elseif k == "crumb" then
    local b = o[1]
    if inLog(env, s) then return false end
    if b == nil or done(env, b) or inLog(env, b) or not takeable(env, side, b) then return false end
  end
  return true
end

local function shown(row, env, side)
  local text, ids = Consider.words(row, side)
  return { id = row.id, kind = row.kind, zone = row.zone, text = text, quests = ids, subject = (row.quests or {})[1],
           dim = dimmed(env, side, (row.quests or {})[1], row.level), level = row.level, place = row.place,
           origin = row.origin, row = row }
end

function Consider.rows(zoneKey, env)
  local d = data()
  local side = sideOf(env)
  local list = d and get(get(d, side), zoneKey)
  local out = {}
  if type(list) ~= "table" then return out end
  for _, row in ipairs(list) do
    if Consider.matters(row, env, side) then out[#out + 1] = shown(row, env, side) end
  end
  return out
end

local function buildIndex(side)
  index = index or {}
  if index[side] then return index[side] end
  local ix = {}
  local d = data()
  local per = d and get(d, side)
  if type(per) == "table" then
    local zones = {}
    for z in pairs(per) do zones[#zones + 1] = z end
    table.sort(zones)
    for _, z in ipairs(zones) do
      for i, row in ipairs(per[z]) do
        local seen = {}
        local function add(id)
          local key = tonumber(id)
          if key and not seen[key] then
            seen[key] = true
            ix[key] = ix[key] or {}
            ix[key][#ix[key] + 1] = row
          end
        end
        for _, id in ipairs(row.quests or {}) do add(id) end
        for _, id in ipairs(row.other or {}) do add(id) end
      end
    end
  end
  index[side] = ix
  return ix
end

function Consider.forQuest(questId, env)
  local side = sideOf(env)
  local out = {}
  local list = buildIndex(side)[tonumber(questId)]
  if not list then return out end
  for _, row in ipairs(list) do
    if Consider.matters(row, env, side) then out[#out + 1] = shown(row, env, side) end
  end
  return out
end

