-- The opt-in table is separate from the private store, even though the game writes both to ONE file.
-- V2 (P3-064): numeric rows only. Never copy names, texts, links, paths or reader descriptors.
local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" or type(C.Store) ~= "table" then return end
local Store = C.Store
local Export = { V = 2 }
C.Export = Export

function Export.isOn()
  local S = Store.saved()
  return S ~= nil and not Store.locked() and S.export == true
end

function Export.setOn(on)
  local S = Store.saved()
  if not S or Store.locked() then return false end
  S.export = on and true or nil
  return true
end

local function fields(line, separator)
  local out = {}
  if type(line) == "string" then
    for part in (line .. separator):gmatch("([^" .. separator .. "]*)" .. separator) do
      out[#out + 1] = part
    end
  end
  return out
end

local function items(line)
  local out = {}
  for part in (line or ""):gmatch("[^,]+") do
    local row = fields(part, ":")
    for i, value in ipairs(row) do row[i] = tonumber(value) or -1 end
    out[#out + 1] = row
  end
  return out
end

-- A trainer's tooltip type 1 identifies a spell. Leave out unidentified services.
local function window(rec, trainer)
  local list, partial = {}, rec.partial
  for _, line in ipairs(rec.list) do
    local f = fields(line, "|")
    if trainer then
      local spell = #f == 9 and f[7]:match("^1:(%d+)$")
      if spell then
        local item = f[9]:match("item:(%d+)")
        list[#list + 1] = { tonumber(spell), tonumber(f[4]) or -1, tonumber(f[5]) or -1,
          tonumber(f[6]) or -1, tonumber(item) or 0 }
      else
        partial = true
      end
    elseif #f == 5 then
      list[#list + 1] = { tonumber(f[1]) or 0, tonumber(f[2]) or -1, tonumber(f[3]) or 0,
        tonumber(f[4]) or -1, tonumber(f[5]) or -1 }
    end
  end
  return list, partial and 1 or 0
end

-- Every row starts with id, last build, last day and last side. A running count can span builds and sides.
function Export.make()
  local S = Store.saved()
  if not S or Store.locked() then return nil end
  local out = { v = Export.V, enabled = Export.isOn(), id = tonumber(S.id), build = Store.build(), made = Store.day(),
    vendor = {}, trainer = {}, sight = {}, craft = {}, loot = {} }
  local function side(c)
    local line = (S.chars or {})[c]
    local letter = type(line) == "string" and line:match("^([AH]);")
    return letter == "A" and 1 or letter == "H" and 2 or 0
  end
  for _, name in ipairs({ "vendor", "trainer" }) do
    local rows = out[name]
    for id, rec in pairs(S.seen[name] or {}) do
      if type(rec) == "table" and type(rec.b) == "number" and type(rec.list) == "table" then
        local list, partial = window(rec, name == "trainer")
        if #list > 0 then
          local row = { tonumber(id) or 0, rec.b, tonumber(rec.d) or 0, side(rec.c) }
          if name == "trainer" then row[5] = partial end
          row[#row + 1] = list
          rows[#rows + 1] = row
        end
      end
    end
  end
  for key, line in pairs(S.seen.loot or {}) do
    local b, d, c, body = Store.tailOf(line)
    local f = fields(body, ";")
    local npc = type(key) == "string" and key:match("^kill:n:(%d+)$")
    local obj = type(key) == "string" and key:match("^open:o:(%d+)$")
    if b and d and (npc or obj) and #f == 4 then
      out.loot[#out.loot + 1] = { tonumber(npc or obj), b, d, side(c), obj and 1 or 0,
        tonumber(f[1]) or -1, tonumber(f[2]) or -1, tonumber(f[3]) or -1, items(f[4]) }
    end
  end
  for id, line in pairs(S.seen.sight or {}) do
    local b, d, c, body = Store.tailOf(line)
    local f = fields(body, ";")
    if b and d and #f == 10 then
      out.sight[#out.sight + 1] = { tonumber(id) or 0, b, d, side(c), tonumber(f[2]) or 0,
        tonumber(f[3]) or 0, tonumber(f[6]) or 0, tonumber(f[10]) or 0 }
    end
  end
  for id, line in pairs(S.seen.craft or {}) do
    local b, d, c, body = Store.tailOf(line)
    local f = fields(body, ";")
    if b and d and #f == 2 then
      out.craft[#out.craft + 1] = { tonumber(id) or 0, b, d, side(c), tonumber(f[1]) or 0, items(f[2]) }
    end
  end
  return out, { vendor = #out.vendor, trainer = #out.trainer, loot = #out.loot, sight = #out.sight, craft = #out.craft }
end

function Export.lines(n)
  return {
    ("%d vendor windows, %d trainer windows, %d loot sources, %d NPC sightings, %d crafts."):format(
      n.vendor, n.trainer, n.loot, n.sight, n.craft),
    "Includes a random contributor number, build, day and faction. No names, dialogue or chat.",
  }
end
