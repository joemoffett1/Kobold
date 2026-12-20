-- Kobold's Candle: what the game's tooltips say about a held quest (notes/own-window-plan.md 4.2 TIPS, overlay-plan T2;
-- notes/tips.md). Logic layer: plain Lua 5.1, no game call, no frame, nothing saved. Tips.lua is the game side.
-- Built 2026-11-19, off-game tests only, NOTHING here seen in game.
--
--   TipIndex.build(env) -> index    from the held quests (env.log) and the data, once per change of the log:
--     index.item[itemId], index.npc[npcId], index.object[objectId] = { entry, ... } with
--     entry = { quest, target = the objective's id, objKind = "collect" | "kill" | "useobject", via = item id | nil }
--       item:   the quest has an item objective for it
--       npc:    a kill (or kill credit) objective, or (via) the creature drops an item objective of the quest
--       object: a "use" objective, or (via) the object holds an item objective of the quest
--     index.quests (held quests read), index.ids (distinct ids held), index.held = { questId, ... } (the held quests
--     with at least one entry: Tips.lua reads their counts ahead), index.starts = {} (memo of TipIndex.starts)
--   TipIndex.lines(index, kind, id, env, objectivesOf [, max]) -> { "Needed for <quest> 3 / 10", ... }
--     kind "item" | "npc" | "object". objectivesOf(questId) -> View.objectives' list for that quest (Tips.lua reads
--     them on the log's events, never inside a tooltip). A quest ready to hand in, and an objective View calls done,
--     give no line. The count: the game's line or the bags ("3 / 10"); when neither gave one (View's source "data")
--     only the need is said ("Needed for <quest>: 8", "...: drops <item> (8)"), never "? / 8" (review MT11); an
--     objective that cannot be paired gives the line without a count. Held quests first (direct objectives before
--     "drops" lines, then by name), then, for an item, "Starts <quest>". At most `max` lines (default 4); with more,
--     the last says "and N more".
--     Its second return (wave B) is info = { entries, ready, done, starts }: why an id in the index gave no line.
--   TipIndex.linesByName(index, text, env, objectivesOf [, max]) -> lines, info, ids   an OBJECT by its tooltip's first
--     line (the client gives no object id, PLAN 7): TipIndex.fold(text) against index.objectNames (the data's names of
--     the objects in the index). Any object of that name matches, a chest no quest needs that shares the name too.
--     Never used for items or creatures (they have ids).
--   TipIndex.fold(s), TipIndex.nameOf(kind, id, env), TipIndex.samples(index, kind, n, env, objectivesOf): the status
--   TipIndex.starts(index, itemId, env) -> quest id, state | nil   the quest an item starts when the character has
--     not done it, does not hold it and could take it now or later (take / unsure / later)
--   TipIndex.guidId(guid) -> "npc" | "object", id | nil   PLAN.md 7 (the map probe) records only that a creature's
--     GUID reads like "Creature-0-...-11901-..." with the NPC id in it. The rest is TAKEN AS the API documentation
--     (wiki) describes it, not seen on Forever: the id is the sixth dash-separated field; "Vehicle" GUIDs are
--     creatures too and "GameObject" GUIDs objects; any other kind (Player, Pet, ...) gives nothing.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local TI = {}
NS.TipIndex = TI

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local sort = table.sort

TI.MAX = 4

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function rec(kind, id, side)
  local d = NS.DB
  local fn = type(d) == "table" and d[kind] or nil
  if type(fn) ~= "function" then return nil end
  local ok, r = pcall(fn, id, side)
  return ok and type(r) == "table" and r or nil
end

local OBJ_KIND = { npc = "kill", credit = "kill", item = "collect", object = "useobject" }

function TI.build(env)
  local idx = { item = {}, npc = {}, object = {}, quests = 0, ids = 0, held = {}, starts = {}, names = {},
    objectNames = {} }
  env = type(env) == "table" and env or {}
  if type(env.log) ~= "table" then return idx end
  local seen, heldSeen = {}, {}
  local function put(kind, id, e)
    id = tonumber(id)
    if not id then return end
    if not heldSeen[e.quest] then
      heldSeen[e.quest] = true
      idx.held[#idx.held + 1] = e.quest
    end
    local t = idx[kind]
    local l = t[id]
    if not l then
      l = {}
      t[id] = l
      idx.ids = idx.ids + 1
    end
    local key = e.quest .. ":" .. e.objKind .. ":" .. e.target .. ":" .. tostring(e.via)
    if seen[kind .. id .. "|" .. key] then return end
    seen[kind .. id .. "|" .. key] = true
    l[#l + 1] = e
  end
  local qids = {}
  for qid in pairs(env.log) do if type(qid) == "number" then qids[#qids + 1] = qid end end
  sort(qids)
  for _, qid in ipairs(qids) do
    local q = rec("quest", qid, env.side)
    if q then
      idx.quests = idx.quests + 1
      for _, o in ipairs(list(q.objectives)) do
        local oid = type(o) == "table" and tonumber(o.id) or nil
        local ok = oid and OBJ_KIND[o.kind]
        if ok then
          local e = { quest = qid, target = oid, objKind = ok }
          if o.kind == "item" then
            put("item", oid, e)
            local it = rec("item", oid, env.side)
            if it then
              for _, n in ipairs(list(it.drops)) do put("npc", n, { quest = qid, target = oid, objKind = ok, via = oid }) end
              for _, b in ipairs(list(it.objects)) do put("object", b, { quest = qid, target = oid, objKind = ok, via = oid }) end
            end
          elseif o.kind == "object" then
            put("object", oid, e)
          else
            put("npc", oid, e)
          end
        end
      end
    end
  end
  -- objects by name (wave B): the client gives no object id in a tooltip (PLAN 7, 2026-11-20), so Tips.lua matches
  -- the tooltip's first line against these names. Folded (TI.fold); a name two objects share lists both.
  for oid in pairs(idx.object) do
    local r = rec("object", oid, env.side)
    local key = r and TI.fold(r.name)
    if key then
      local l = idx.objectNames[key]
      if not l then l = {} idx.objectNames[key] = l end
      l[#l + 1] = oid
    end
  end
  for _, l in pairs(idx.objectNames) do sort(l) end
  return idx
end

-- A name folded for comparing: an escaped bar ("||") kept as one "|" of text; colour starts ("|cAARRGGBB" and the
-- named "|cnNAME:"), "|r", texture ("|T..|t") and atlas ("|A..|a") escapes out; a link ("|H..|h<text>|h") reduced to
-- its visible text; non-breaking spaces (UTF-8 C2 A0) made spaces; lower case, spaces at the ends dropped and runs of
-- spaces made one (review K10). nil for anything that is not a non-empty string.
local BAR = "\1"      -- stands for an escaped bar while the escapes are taken out (never in a name)
function TI.fold(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("||", BAR)
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  s = s:gsub("\194\160", " ")
  s = s:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  s = s:gsub(BAR, "|")
  if s == "" then return nil end
  return s
end

local function questName(idx, id, env)
  local n = idx.names[id]
  if n then return n end
  local M = NS.Model
  if type(M) == "table" and type(M.taggedName) == "function" then
    local ok, s = pcall(M.taggedName, id, env)
    if ok and type(s) == "string" then n = s end
  end
  if not n then
    local li = type(env.logInfo) == "table" and env.logInfo[id] or nil
    n = (type(li) == "table" and type(li.name) == "string" and li.name) or ("quest " .. tostring(id))
  end
  idx.names[id] = n
  return n
end
TI.questName = questName

local function itemName(id, env)
  local it = rec("item", id, env.side)
  return (it and type(it.name) == "string" and it.name) or ("item " .. tostring(id))
end

-- The count for one entry from View.objectives' list (paired there by kind and id, review R13): text ("3 / 10"),
-- done, need. A line whose count comes from the data alone (source "data": the game gave no objective line and the
-- bags said nothing) has no text, only its need (review MT11: never "? / 8"). No line of that kind and id (the
-- game's lines could not be paired with the data): nil, false.
local function countOf(objs, e)
  if type(objs) ~= "table" then return nil, false end
  for _, o in ipairs(objs) do
    if type(o) == "table" and o.id == e.target and o.kind == e.objKind then
      if o.done == true then return nil, true end
      if o.source == "data" then
        local need = tonumber(o.need)
        return nil, false, (need and need > 0) and need or nil
      end
      return type(o.text) == "string" and o.text or nil, false
    end
  end
  return nil, false
end
TI.countOf = countOf

-- A tooltip only needs eligibility. Building a full View.mark here would read difficulty from the client.
local starterState = { open = "take", unknown = "unsure", locked = "later", soon = "later" }
function TI.starts(idx, itemId, env)
  if type(idx) ~= "table" then return nil end
  local hit = idx.starts[itemId]
  if hit ~= nil then
    if hit == false then return nil end
    return hit.id, hit.state
  end
  idx.starts[itemId] = false
  env = type(env) == "table" and env or {}
  local it = rec("item", itemId, env.side)
  if not it then return nil end
  local R = NS.Rules
  for _, qid in ipairs(list(it.startsQuest)) do
    qid = tonumber(qid)
    local q = qid and rec("quest", qid, env.side)
    if q and type(R) == "table" and type(R.state) == "function" then
      local ok, state = pcall(R.state, q, env)
      if ok and starterState[state] then
        idx.starts[itemId] = { id = qid, state = starterState[state] }
        return qid, idx.starts[itemId].state
      end
    end
  end
  return nil
end

-- The held quests' candidate lines for one id, added to `cand`; `info` counts what was found (wave B, the status):
-- entries = index entries for the id, ready = left out as ready to hand in, done = left out as an objective done.
local function candidates(idx, kind, id, env, objectivesOf, cand, info, seenText)
  local held = type(idx[kind]) == "table" and idx[kind][id] or nil
  for _, e in ipairs(held or {}) do
    info.entries = info.entries + 1
    if type(env.log) == "table" and env.log[e.quest] == "ready" then
      info.ready = info.ready + 1
    else
      local objs = nil
      if type(objectivesOf) == "function" then
        local ok, r = pcall(objectivesOf, e.quest)
        if ok then objs = r end
      end
      local text, done, need = countOf(objs, e)
      if done then
        info.done = info.done + 1
      else
        local name = questName(idx, e.quest, env)
        local what = ""
        if e.via then
          what = (kind == "npc" and ": drops " or ": contains ") .. itemName(e.via, env)
        end
        local count = ""
        if text then count = " " .. text
        elseif need then count = e.via and (" (" .. need .. ")") or (": " .. need) end
        local line = "Needed for " .. name .. what .. count
        if not seenText[line] then
          seenText[line] = true
          cand[#cand + 1] = { name = name, via = e.via and 1 or 0, quest = e.quest, text = line }
        end
      end
    end
  end
end

local function finish(cand, max)
  local out = {}
  if #cand <= max then
    for i, c in ipairs(cand) do out[i] = c.text end
  else
    for i = 1, max - 1 do out[i] = cand[i].text end
    out[max] = "and " .. (#cand - max + 1) .. " more"
  end
  return out
end

local function byQuest(a, b)
  if a.via ~= b.via then return a.via < b.via end
  if a.name ~= b.name then return a.name < b.name end
  return a.quest < b.quest
end

-- -> lines, info   info = { entries, ready, done, starts = quest id | nil } says why there are no lines (wave B)
function TI.lines(idx, kind, id, env, objectivesOf, max)
  local info = { entries = 0, ready = 0, done = 0 }
  if type(idx) ~= "table" then return {}, info end
  env = type(env) == "table" and env or {}
  max = tonumber(max) or TI.MAX
  id = tonumber(id)
  if not id then return {}, info end
  local cand = {}
  candidates(idx, kind, id, env, objectivesOf, cand, info, {})
  sort(cand, byQuest)
  if kind == "item" then
    local qid, state = TI.starts(idx, id, env)
    if qid then
      info.starts = qid
      cand[#cand + 1] = { text = "Starts " .. questName(idx, qid, env) .. (state == "later" and " (not yet)" or "") }
    end
  end
  return finish(cand, max), info
end

-- An object by the name its tooltip shows (wave B: the client gives no object id). -> lines, info, ids
-- `text` is folded (TI.fold) and looked up in index.objectNames; every object of that name gives its lines, once each.
-- Only for objects: items and creatures have ids and are never matched by name.
function TI.linesByName(idx, text, env, objectivesOf, max)
  local info = { entries = 0, ready = 0, done = 0 }
  if type(idx) ~= "table" or type(idx.objectNames) ~= "table" then return {}, info, nil end
  local key = TI.fold(text)
  local ids = key and idx.objectNames[key] or nil
  if not ids then return {}, info, nil end
  env = type(env) == "table" and env or {}
  max = tonumber(max) or TI.MAX
  local cand, seenText = {}, {}
  for _, oid in ipairs(ids) do candidates(idx, "object", oid, env, objectivesOf, cand, info, seenText) end
  sort(cand, byQuest)
  return finish(cand, max), info, ids
end

-- The data's name of an item / creature / object (for the status), or nil.
function TI.nameOf(kind, id, env)
  env = type(env) == "table" and env or {}
  local r = rec(kind == "npc" and "npc" or kind, id, env.side)
  return r and type(r.name) == "string" and r.name or nil
end

-- Up to n ids of the index of one kind that would give a line now (lowest id first), each with the first quest it
-- names: { { id, quest }, ... }. For the status: ids the owner can hover on purpose.
function TI.samples(idx, kind, n, env, objectivesOf)
  local out = {}
  if type(idx) ~= "table" or type(idx[kind]) ~= "table" then return out end
  local ids = {}
  for id in pairs(idx[kind]) do ids[#ids + 1] = id end
  sort(ids)
  for _, id in ipairs(ids) do
    if #out >= (n or 5) then break end
    local lines = TI.lines(idx, kind, id, env, objectivesOf, 99)
    if #lines > 0 then out[#out + 1] = { id = id, line = lines[1] } end
  end
  return out
end

function TI.guidId(guid)
  if type(guid) ~= "string" then return nil end
  local f = {}
  for part in (guid .. "-"):gmatch("([^%-]*)%-") do f[#f + 1] = part end
  local kind = f[1]
  local id = tonumber(f[6])
  if not id or id <= 0 then return nil end
  if kind == "Creature" or kind == "Vehicle" then return "npc", id end
  if kind == "GameObject" then return "object", id end
  return nil
end
