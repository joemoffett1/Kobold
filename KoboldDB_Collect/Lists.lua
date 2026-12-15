-- KoboldDB_Collect/Lists.lua: the lists the collector shows: who has not been read yet (visit lists) and the
-- summary of the store. No game call in this file; it only reads the store and returns rows and lines of text for
-- Collect.lua to print.
--
--   Lists.source(kind, fn)     register who some source says is a "vendor" or "trainer":
--                              fn() -> { { id = <npc id>, name = , map = <uiMapID>, x = , y = , why = "sells 3 recipes" } }
--   Lists.visit(kind)          -> { total, read, left, rows = { those not read yet, by map then name } }
--   Lists.visitLines(mapName)  -> lines of text, one group per zone        mapName(uiMapID) -> its name, or nil
--   Lists.summary()            -> { { key, label, n } }

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then return end
local Store = C.Store
if type(Store) ~= "table" then return end
local Lists = {}
C.Lists = Lists

local sources = { vendor = {}, trainer = {} }

function Lists.source(kind, fn)
  if sources[kind] and type(fn) == "function" then
    local list = sources[kind]
    list[#list + 1] = fn
  end
end

function Lists.forget()
  sources = { vendor = {}, trainer = {} }
end

-- Is this NPC's window read well enough? A trainer list read with a filter off does not count, nor does a
-- reading of an older client build (the copied ones carry no build at all).
local function isRead(kind, id)
  local rec = Store.seen(kind)[id]
  if type(rec) ~= "table" then return false, nil end
  if kind == "trainer" and rec.partial then return false, "only part of the list was read (a filter was off)" end
  local build = Store.build()
  if build and (type(rec.b) ~= "number" or rec.b < build) then
    return false, rec.b and "read on an older game build" or "read by the older collector, not on this build"
  end
  return true, nil
end
Lists.isRead = isRead

local function placeOf(at)
  if type(at) ~= "string" then return nil end
  local map, x, y = at:match("^([^;]*);([^;]*);([^;]*)")
  return tonumber(map), tonumber(x), tonumber(y)
end

---Everyone some source (or an earlier reading of our own) names for this kind, with who is still to visit.
function Lists.visit(kind)
  local out = { total = 0, read = 0, left = 0, rows = {} }
  if not sources[kind] then return out end
  local byId = {}
  for _, fn in ipairs(sources[kind]) do
    local ok, list = pcall(fn)
    if ok and type(list) == "table" then
      for _, r in ipairs(list) do
        if type(r) == "table" and type(r.id) == "number" and not byId[r.id] then
          byId[r.id] = { id = r.id, name = type(r.name) == "string" and r.name or nil, map = tonumber(r.map),
            x = tonumber(r.x), y = tonumber(r.y), why = type(r.why) == "string" and r.why or nil }
        end
      end
    end
  end
  -- our own readings that need reading again are on the list too
  for id, rec in pairs(Store.seen(kind)) do
    if type(id) == "number" and type(rec) == "table" and not byId[id] then
      local map, x, y = placeOf(rec.at)
      byId[id] = { id = id, name = type(rec.name) == "string" and rec.name or nil, map = map, x = x, y = y }
    end
  end
  for id, row in pairs(byId) do
    out.total = out.total + 1
    local done, why = isRead(kind, id)
    if done then
      out.read = out.read + 1
    else
      out.left = out.left + 1
      row.kind = kind
      row.why = why or row.why
      out.rows[#out.rows + 1] = row
    end
  end
  table.sort(out.rows, function(a, b)
    local ma, mb = a.map or 1e9, b.map or 1e9
    if ma ~= mb then return ma < mb end
    local na, nb = a.name or "", b.name or ""
    if na ~= nb then return na < nb end
    return a.id < b.id
  end)
  return out
end

local function plural(n, word)
  return n .. " " .. word .. (n == 1 and "" or "s")
end

---The visit list as text: a count line, then per zone a header and one line per NPC (at most `max` NPCs, 40).
function Lists.visitLines(mapName, max)
  max = max or 40
  local lines = {}
  local v, t = Lists.visit("vendor"), Lists.visit("trainer")
  if v.total + t.total == 0 then
    lines[1] = "Visit list: no vendor or trainer is known yet. It fills once readings or a source list are there."
    return lines
  end
  lines[1] = ("Visit list: %s and %s not read on this game build yet (%d of %d vendors and %d of %d trainers are read)."):format(
    plural(v.left, "vendor"), plural(t.left, "trainer"), v.read, v.total, t.read, t.total)
  local groups, order = {}, {}
  for _, list in ipairs({ t.rows, v.rows }) do
    for _, row in ipairs(list) do
      local key = row.map or 0
      if not groups[key] then
        groups[key] = { trainers = 0, vendors = 0, rows = {} }
        order[#order + 1] = key
      end
      local g = groups[key]
      g.rows[#g.rows + 1] = row
      if row.kind == "trainer" then g.trainers = g.trainers + 1 else g.vendors = g.vendors + 1 end
    end
  end
  table.sort(order, function(a, b)
    if (a == 0) ~= (b == 0) then return b == 0 end   -- "place not known" last
    return a < b
  end)
  local shown = 0
  for _, key in ipairs(order) do
    local g = groups[key]
    local name = key == 0 and "Place not known" or (type(mapName) == "function" and mapName(key)) or ("map " .. key)
    lines[#lines + 1] = ("%s: %s, %s"):format(name, plural(g.trainers, "trainer"), plural(g.vendors, "vendor"))
    for _, row in ipairs(g.rows) do
      if shown >= max then break end
      shown = shown + 1
      local where = (row.x and row.y) and (" at %.1f, %.1f"):format(row.x, row.y) or ""
      lines[#lines + 1] = ("  %s %s%s%s"):format(row.kind, row.name or ("npc " .. row.id), where,
        row.why and (" (" .. row.why .. ")") or "")
    end
  end
  local left = v.left + t.left
  if left > shown then lines[#lines + 1] = ("  ... and %d more."):format(left - shown) end
  return lines
end

local LABELS = {
  { "vendor", "Vendors" }, { "trainer", "Trainers" }, { "npc", "NPCs and objects" }, { "qtext", "Quest texts" },
  { "gossip", "NPC greetings" }, { "page", "Books and plaques" }, { "speech", "NPCs heard speaking" },
  { "loot", "Creatures and chests with loot counted" }, { "sight", "NPCs sighted" }, { "npcname", "NPC names asked by id" },
  { "craft", "Crafts logged" }, { "trail", "Escort walks recorded" },
}

---Counts per store, in a fixed order: { { key, label, n } }.
function Lists.summary()
  local rows = {}
  for _, l in ipairs(LABELS) do rows[#rows + 1] = { key = l[1], label = l[2], n = Store.count(l[1]) } end
  return rows
end
