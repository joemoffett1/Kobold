-- One general price per item for professions, one buyout ladder per actual roll for disenchanting.
-- The same item and suffix can have different unique IDs, enchants, link levels or bonus order.
-- None of those make a second roll. Only a named Forever bonus or a legacy suffix does.
local V, lookup = {}, KoboldsShinyGearData or { names = {}, gear = {} }
KoboldsShinyVariants = V

function V.random(id) return lookup.gear[id] ~= nil end

local function fromLink(id, link)
  if type(link) ~= "string" then return end
  local text = link:match("item:([%d:%-]+)")
  if not text or tonumber(text:match("^(%d+)")) ~= id then return end
  local n, suffix, last, bonus = 0, 0, 13
  for field in (text .. ":"):gmatch("([^:]*):") do
    n = n + 1
    if n == 7 then suffix = tonumber(field) or 0
    elseif n == 13 then last = 13 + math.min(64, tonumber(field) or 0)
    elseif n > 13 and lookup.names[tonumber(field)] then bonus = tonumber(field) break end
    if n >= last then break end
  end
  return bonus or suffix, link:match("|h%[([^%]]+)%]|h"), link
end

local function clientName(key)
  if not key or not C_AuctionHouse or not C_AuctionHouse.GetItemKeyInfo then return end
  local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
  if ok and type(info) == "table" then return info.itemName end
end

local function clean(name, base)
  if type(name) ~= "string" or name == "" or name == base then return end
  if name:find("|", 1, true) then
    name = name:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  end
  if name ~= "" and name ~= base then return name end
end

-- The auction key, bonus ID and the client's description ID are different
-- namespaces. Resolve a name against *this* item's allowed bonuses only.
local function byName(id, label, base)
  local map = lookup.gear[id]
  if type(map) ~= "table" or not base or not label then return end
  if label:sub(1, #base + 1) ~= base .. " " then return end
  return map[label:sub(#base + 2)]
end

local function byNumber(id, n)
  local desc = lookup.names[n] or (lookup.descriptions and lookup.descriptions[n])
  if not desc then return end
  local map = lookup.gear[id]
  if type(map) == "table" then return map[desc] end
  return lookup.names[n] and n
end

-- Returns a stable key and a complete display name when available. The base item name
-- comes from the same item catalog used for valuing uncached gear.
function V.identify(id, link, name, itemKey)
  local suffix, label, valid = fromLink(id, link)
  local query = itemKey and tonumber(itemKey.itemSuffix) or 0
  if (suffix or 0) == 0 and query == 0 and not V.random(id) and not (label or name) then return end
  local N = KoboldsShinyNS
  local base = N and N.deGearName and N.deGearName(id)
  label = clean(label, base) or clean(name, base)
  if not label and (query ~= 0 or V.random(id)) then label = clean(clientName(itemKey), base) end
  local linked, named = byNumber(id, suffix), byName(id, label, base)
  -- A truncated or refreshed link can disagree with its bracketed name.
  -- Do not send that listing to a named buyout group.
  if linked and named and linked ~= named then return "?", nil, nil end
  local bonus = linked or named or byNumber(id, query)
  if bonus then
    if base and not named then label = base .. " " .. lookup.names[bonus] end
    return tostring(bonus), label, valid
  end
  if suffix and suffix ~= 0 then return tostring(suffix), label, valid end
  if query ~= 0 then return tostring(query), label, valid end
  if label and base and label:sub(1, #base + 1) == base .. " " then return "name:" .. label, label, valid end
  if V.random(id) then return "?", nil, nil end
end

-- Keep only extra ladders for actual variants. A nil group means regular unsuffixed gear.
function V.add(groups, key, name, link, price, count, minimum, query)
  if not key then return groups end
  if not groups then groups = {} end
  local g = groups[key]
  if not g then
    g = { name = name, link = link, tiers = {}, count = 0 }
    groups[key] = g
  end
  g.link, g.name = g.link or link, g.name or name
  if query and query ~= 0 then g.query = tostring(query) end
  g.count = g.count + count
  if minimum then
    g.low = math.min(g.low or price, price)
  else
    g.tiers[price] = (g.tiers[price] or 0) + count
  end
  return groups
end

function V.search(groups, itemKey, result)
  if not itemKey or not itemKey.itemID then return groups end
  local actual = result.itemKey or itemKey
  local key, label, link = V.identify(itemKey.itemID, result.itemLink, result.itemName, actual)
  return V.add(groups, key, label, link, math.ceil(result.buyoutAmount), result.quantity, false, tonumber(actual.itemSuffix))
end

-- A scan may see a roll on only some copies of an unfamiliar item. Keep the remainder
-- visibly unresolved. Never assign another copy's suffix or its lowest price to it.
function V.save(house, id, groups, day, encode, tiers, total, lowest)
  if not groups then
    if house.deVariants then house.deVariants[id] = nil end
    return
  end
  local saved, seen = {}, 0
  local rest = {}
  for price, count in pairs(tiers or {}) do rest[price] = count end
  for key, g in pairs(groups) do
    seen = seen + g.count
    for price, count in pairs(g.tiers) do rest[price] = (rest[price] or 0) - count end
  end
  for price, count in pairs(rest) do
    if count > 0 then V.add(groups, "?", nil, nil, price, count) end
  end
  if total and seen < total and lowest then V.add(groups, "?", nil, nil, lowest, total - seen, true) end
  for key, g in pairs(groups) do
    local old = house.deVariants and house.deVariants[id] and house.deVariants[id][key]
    local text
    if g.low then
      text = string.format("%d;%d;%d:1", day, g.count, g.low)
      -- A matching browse confirms the same roll, even when another suffix
      -- vanished. Never copy the full base-item ladder into a single suffix.
      local was = old and not old.minimum and key ~= "?" and KoboldsShinyEngine.parseLadder(old.price)
      if was and was.day == day and was.total == g.count and was.tiers[1] and was.tiers[1][1] == g.low then
        text, g.low = old.price, nil
      end
    else
      text = encode(day, g.tiers)
    end
    saved[key] = { price = text, name = g.name or (old and old.name), link = g.link or (old and old.link),
      query = g.query or (old and old.query), minimum = g.low and true or nil }
  end
  house.deVariants = house.deVariants or {}
  house.deVariants[id] = saved
end

function V.label(id, key, row)
  if row and row.name then return row.name end
  local name = KoboldsShinyNS.itemName(id)
  if not key then return name end
  if key == "?" then return name .. " (suffix unknown)" end
  return name .. " " .. (lookup.names[tonumber(key)] or ("(suffix " .. key .. ")"))
end

function V.prices(house, id)
  local rows = house and house.deVariants and house.deVariants[id]
  if rows and next(rows) and house.items and house.items[id] then return rows end
end

-- Older Gear only scans used the description ID as the table key. Display
-- the item's own bonus, but keep the original key for the server query.
-- Do not change saved prices, combine aliases or assume a minimum is a tier.
function V.marketPrices(house,id)
  local rows = V.prices(house,id)
  local family = lookup.gear[id]
  if not rows or type(family)~="table" or not lookup.descriptions then return rows end
  local aliases,base
  for key,row in pairs(rows) do
    local desc = row.minimum and not row.query and lookup.descriptions[tonumber(key)]
    local bonus = desc and family[desc]
    if bonus and not rows[tostring(bonus)] then
      base = base or KoboldsShinyNS.deGearName(id)
      local suffix = " "..desc
      local match = not row.name or (base and row.name==base..suffix)
        or (not base and type(row.name)=="string" and #row.name>#suffix and row.name:sub(-#suffix)==suffix)
      if match and (not row.link or V.identify(id,row.link,row.name)==tostring(bonus)) then
        aliases = aliases or {}
        aliases[bonus] = aliases[bonus] and true or key -- true means more than one candidate
      end
    end
  end
  if not aliases then return rows end
  local out = {}
  for key,row in pairs(rows) do out[key]=row end
  for bonus,key in pairs(aliases) do
    if key~=true then
      local r=rows[key]
      out[key]=nil
      out[tostring(bonus)]={price=r.price,name=r.name,link=r.link,minimum=true,query=key}
    end
  end
  return out
end

-- The AH can finish loading an item key after the last browse page.
-- Re-key only that row. Never combine or duplicate the two price ladders.
function V.resolve(house,id)
  local rows = V.prices(house,id)
  if not rows then return end
  local moves = {}
  for key,row in pairs(rows) do
    local query = tonumber(row.query)
    if query and not row.name and key ~= "?" then
      local gear = KoboldsShinyNS.deGearInfo(id)
      if not gear then return end
      local k = {itemID=id, itemLevel=gear.ilvl, itemSuffix=query, battlePetSpeciesID=0}
      local roll,name = V.identify(id,row.link,nil,k)
      if name and roll and roll ~= "?" then moves[key]={roll,name} end
    end
  end
  local changed = false
  for key,pair in pairs(moves) do
    local new = pair[1]
    if new == key or not rows[new] then
      local row = rows[key]
      rows[key],row.name = nil,pair[2]
      rows[new],changed = row,true
    end
  end
  return changed
end

-- A complete Buy result for one item key replaces only that suffix, including a sellout.
-- Rebuild the ordinary item price from today's siblings, never multiplying a browse minimum.
-- Older, unresolved rolls cannot safely be added to a newly identified roll.
function V.replaceRoll(house, id, suffix, groups, day, encode)
  local key, merged, map, total, partial = tostring(suffix), {}, {}, 0, false
  local canonical = tostring(byNumber(id, suffix) or suffix)
  for k, old in pairs(V.prices(house, id) or {}) do
    if k ~= key and k ~= canonical and k ~= "?" and old.query ~= key and not (groups and groups[k]) then
      local reading = KoboldsShinyEngine.parseLadder(old.price)
      if reading and reading.day == day then merged[k] = old end
    end
  end
  for k, g in pairs(groups or {}) do
    merged[k] = { price = encode(day, g.tiers), name = g.name, link = g.link, query = key }
  end
  for _, roll in pairs(merged) do
    local reading = KoboldsShinyEngine.parseLadder(roll.price)
    total = total + reading.total
    partial = partial or roll.minimum
    for _, t in ipairs(reading.tiers) do map[t[1]] = (map[t[1]] or 0) + t[2] end
  end
  house.deVariants = house.deVariants or {}
  house.deVariants[id] = next(merged) and merged or nil
  local text, count, low = encode(day, map)
  if count ~= total then text = day .. ";" .. total .. ";" .. text:match("^[^;]*;[^;]*;(.*)$") end
  return text, total, low, partial
end
