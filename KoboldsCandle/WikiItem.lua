-- Kobold's Candle: the Compendium's item page and the "Items and gear" list (ticket M1-039, notes/wiki-pages.md).
-- LOGIC ONLY: no game call, no frame. It turns what WikiData gathers (NS.WikiData.item, filled in slices) and the
-- Items part's record into the page model Wiki.lua defines; WikiPage.lua draws it, with the game's own tooltip of the
-- item, binding and unit prices on the right (M1-187). Gear Finder owns all comparisons.
--
--   WikiItem.model(facts, record [, opts]) -> page model   (facts: WD.item's table; record: the Items part's
--                                    record, for what WikiData does not carry: classes, set, lock; both may be nil;
--                                    opts.picks: the page's choices, e.g. pool = "open")
--   WikiItem.list() / WikiItem.listStep()   the landing list (every item: name, kind, level, item level), in slices
--   WikiItem.kindOf(class, subclass) -> "Trade Goods, Cloth"   WikiItem.tagOf(class) -> "Trade good" | "Gear" | ...
--   Registered page kinds: "item" (id = the item's id) and "items" (the section's own page: the list).
--
-- What opening a container gives is not in WikiData: composed here from the Compendium part (WI.contents).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WI = NS.WikiItem or {}
NS.WikiItem = WI

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local min, max = math.min, math.max
local concat, byte, find, sub = table.concat, string.byte, string.find, string.sub

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function WDx() return NS.WikiData end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function nd() return W().noData() end

WI.NONE = "none known"          -- an empty block whose data was read
WI.LIMIT = 15
WI.LIST_SLICE = 200
WI.EMPTY = {}
local EMPTY = WI.EMPTY

-- The client's own words for item classes and subclasses (its ItemClass / ItemSubClass tables, as the prototype's
-- export wrote them: docs/work/kobolds-compendium/prototype/data/core.js itemClass, itemSubclass)
WI.CLASS = { [0] = "Consumable", [1] = "Container", [2] = "Weapon", [4] = "Armor", [5] = "Reagent", [6] = "Projectile",
  [7] = "Trade Goods", [9] = "Recipe", [11] = "Quiver", [12] = "Quest", [13] = "Key", [15] = "Miscellaneous" }
WI.SUBCLASS = {
  [0] = { [0] = "Explosives", "Potions", "Elixirs", "Flasks", "Scrolls", "Food & Drink", "Permanent", "Bandages", "Other" },
  [1] = { [0] = "Bag", "Soul Bag", "Herb Bag", "Enchanting Bag", "Engineering Bag", [6] = "Mining Bag",
    [7] = "Leatherworking Bag" },
  [2] = { [0] = "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces", "Polearms",
    "One-Handed Swords", "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [14] = "Miscellaneous",
    [15] = "Daggers", [16] = "Thrown", [17] = "Spears", [18] = "Crossbows", [19] = "Wands", [20] = "Fishing Pole" },
  [4] = { [0] = "Miscellaneous", "Cloth", "Leather", "Mail", "Plate", [6] = "Shields", [7] = "Librams", [8] = "Idols",
    [9] = "Totems" },
  [5] = { [0] = "Reagent" },
  [6] = { [2] = "Arrow", [3] = "Bullet" },
  [7] = { [1] = "Parts", [5] = "Cloth", [6] = "Leather", [7] = "Metal & Stone", [8] = "Cooking", [9] = "Herb",
    [10] = "Elemental", [11] = "Other", [12] = "Enchanting" },
  [9] = { [0] = "Book", "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking", "Alchemy", "First Aid",
    "Enchanting", "Fishing" },
  [11] = { [2] = "Quiver", [3] = "Ammo Pouch" },
  [12] = { [0] = "Quest" },
  [13] = { [0] = "Key", "Lockpick" },
  [15] = { [0] = "Junk", "Reagent", "Pet", "Holiday", "Other", "Mount" },
}
-- the client's inventory types (the prototype's INV)
WI.SLOT = { "Head", "Neck", "Shoulders", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Finger",
  "Trinket", "One-hand", "Off hand", "Ranged", "Back", "Two-hand", "Bag", "Tabard", "Chest", "Main hand", "Off hand",
  "Held in off hand", "Ammunition", "Thrown", "Ranged", "Quiver", "Relic" }
WI.BIND = { [0] = "no", "when picked up", "when equipped", "when used", "quest item", "quest item" }
WI.QUALITY = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact", "Heirloom" }
WI.STANDING = { [3] = "Neutral", [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }
-- the kind tag (the prototype's CATS): class -> the word
WI.TAG = { [0] = "Consumable", [1] = "Container", [5] = "Trade good", [6] = "Ammunition", [7] = "Trade good",
  [9] = "Recipe", [11] = "Container", [12] = "Quest item", [13] = "Key", [15] = "Item" }
WI.QHOW = { reward = "gives it as a reward", choice = "a choice of reward", starts = "this item starts it",
  need = "needs it", objective = "needs it", given = "gives it to you" }
WI.QHOW_ORDER = { reward = 1, choice = 1, starts = 2, need = 3, objective = 3, given = 4 }

function WI.isGear(class) return class == 2 or class == 4 end
function WI.kindOf(class, subclass)
  local c = WI.CLASS[tonumber(class) or -1]
  local s = WI.SUBCLASS[tonumber(class) or -1]
  s = s and s[tonumber(subclass) or -1] or nil
  if c and s and s ~= c then return c .. ", " .. s end
  return c or s
end
function WI.tagOf(class)
  class = tonumber(class)
  if WI.isGear(class) then return "Gear" end
  return WI.TAG[class or -1] or "Item"
end

local function plural(n, one) return W().num(n) .. " " .. one .. (n == 1 and "" or "s") end

---------------------------------------------------------------------------------------------------------------
-- Small readers (each guarded, each kept): a zone of a creature or an object, a vendor's title, an item's head,
-- a recipe's materials. Logic only: they read Kobold DB's tables, never the game.
---------------------------------------------------------------------------------------------------------------

local kept, keptN = {}, 0
local function keep(key, v)
  if keptN > 3000 then kept, keptN = {}, 0 end
  kept[key], keptN = v == nil and false or v, keptN + 1
  return v
end
local function cached(key)
  local v = kept[key]
  if v == false then return true, nil end
  if v ~= nil then return true, v end
  return false
end

local function questsRaw()
  local k = KDB()
  return k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
end
local function zoneName(map, instance)
  local k = KDB()
  if not (k and isFn(k.zone) and (instance or tonumber(map))) then return nil end
  local ok, r = pcall(k.zone, instance or "m" .. tostring(map))
  if instance and ok and NS.Model.placeHidden(instance, r) then return nil end
  return ok and isTable(r) and r.name or nil
end

-- the zone a creature or an object stands in (its first, "and N more"), from the Quests part's packed record
function WI.zoneOf(holder, id)
  if holder == "zone" then return nil end
  local key = "z" .. tostring(holder) .. tostring(id)
  local hit, v = cached(key)
  if hit then return v end
  local raw = questsRaw()
  local s
  if raw and holder == "creature" then s = (isTable(raw.npcs) and raw.npcs[id]) or (isTable(raw.npcsH) and raw.npcsH[id])
  elseif raw and holder == "object" then s = isTable(raw.objects) and raw.objects[id] or nil end
  local out
  if type(s) == "string" then
    local first, n = nil, 0
    for m in s:gmatch("(%d+):%[%[") do n = n + 1 first = first or tonumber(m) end
    local name = first and zoneName(first)
    if name then out = name .. (n > 1 and W().faint(" and " .. (n - 1) .. " more") or "") end
  end
  return keep(key, out)
end

-- a creature's title (the Quests part's record, its second field)
function WI.titleOf(npc)
  local key = "t" .. tostring(npc)
  local hit, v = cached(key)
  if hit then return v end
  local raw = questsRaw()
  local s = raw and ((isTable(raw.npcs) and raw.npcs[npc]) or (isTable(raw.npcsH) and raw.npcsH[npc])) or nil
  local WD = WDx()
  local t
  if type(s) == "string" and WD and isFn(WD.head) then
    local ok, h = pcall(WD.head, s, 2)
    if ok and isTable(h) and type(h[2]) == "string" and h[2] ~= "" then t = h[2] end
  end
  return keep(key, t)
end

-- an item's head without decoding its record: name, quality, class, subclass, slot, item level, required level
local headBuf = {}
function WI.head(id)
  id = tonumber(id)
  if not id then return nil end
  local key = "h" .. id
  local hit, v = cached(key)
  if hit then return v end
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  local s = isTable(t) and t[id] or nil
  local out
  if type(s) == "string" then
    for j = 1, 8 do headBuf[j] = nil end
    local h = WI.fields(s, 8, headBuf)
    if h and type(h[1]) == "string" then
      out = { id = id, name = h[1], quality = h[3], class = h[4], subclass = h[5], slot = h[6], itemLevel = h[7],
        reqLevel = h[8] }
    end
  end
  return keep(key, out)
end
function WI.resetKept() kept, keptN = {}, 0 end

-- a craft's materials (the Crafts part's recipe): { { item, count, name, quality } } or nil
function WI.materials(spell)
  local key = "m" .. tostring(spell)
  local hit, v = cached(key)
  if hit then return v end
  local C = part("Crafts")
  local out
  if C and isFn(C.recipe) then
    local ok, r = pcall(C.recipe, spell)
    if ok and isTable(r) and isTable(r.materials) then
      out = {}
      for i, m in ipairs(r.materials) do
        local h = WI.head(m.item)
        out[i] = { item = m.item, count = m.count, name = h and h.name or ("item " .. tostring(m.item)), quality = h and h.quality }
      end
    end
  end
  return keep(key, out)
end
local function takes(mats)
  if not mats then return nil end
  if #mats == 0 then return "nothing" end
  local t = {}
  for i, m in ipairs(mats) do t[i] = tostring(m.count or 1) .. " " .. m.name end
  return concat(t, ", ")
end

---------------------------------------------------------------------------------------------------------------
-- One line per thing (M1-039 review, must-fix 1): every source line merged to the prototype's one line
---------------------------------------------------------------------------------------------------------------

-- who drops it, chests and containers that hold it, in ONE list (the prototype's "Where it drops": the way is the
-- faint word after the source's name): one line per source and way, the best by Wiki.rankLess
local function dropperKey(r) return tostring(r.how) .. ":" .. tostring(r.holder) .. ":" .. tostring(r.id) end
local joined = setmetatable({}, { __mode = "k" })
function WI.droppers(f)
  local a, b = isTable(f.droppedBy) and f.droppedBy or EMPTY, isTable(f.containedIn) and f.containedIn or EMPTY
  local hit = joined[f]
  if hit and hit.a == #a and hit.b == #b then return hit.rows end
  local all = {}
  for _, r in ipairs(a) do
    -- The compact item preview also consumes these rows, including their sort keys.
    if r.world and r.how == "kill" and WI.isGear(f.class) then
      local copy = {}
      for k, v in pairs(r) do if k ~= "chance" then copy[k] = v end end
      r = copy
    end
    all[#all + 1] = r
  end
  for _, r in ipairs(b) do all[#all + 1] = r end
  local rows = W().mergeLines(all, dropperKey)
  joined[f] = { a = #a, b = #b, rows = rows }
  return rows
end

-- the vendors, one line each: the game's own window first, then WoW Forever's, then the original game's
local SELL_RANK = { G = 1, C = 2, F = 2, ["~"] = 3 }
local oneVendor = setmetatable({}, { __mode = "k" })
function WI.vendors(list)
  if not isTable(list) then return nil end
  local hit = oneVendor[list]
  if hit and hit.n == #list then return hit.rows end
  local best, order = {}, {}
  for _, r in ipairs(list) do
    local b = best[r.npc]
    if not b then best[r.npc] = r order[#order + 1] = r.npc
    elseif (SELL_RANK[r.mark] or 4) < (SELL_RANK[b.mark] or 4) then best[r.npc] = r end
  end
  local out = {}
  for i, k in ipairs(order) do out[i] = best[k] end
  oneVendor[list] = { n = #list, rows = out }
  return out
end

-- the quests, one line each with every way it is tied ("gives it as a reward, needs it"), the prototype's order
local oneQuest = setmetatable({}, { __mode = "k" })
function WI.questLines(list)
  if not isTable(list) then return EMPTY end
  local hit = oneQuest[list]
  if hit and hit.n == #list then return hit.rows end
  local by, order = {}, {}
  for _, r in ipairs(list) do
    local q = by[r.quest]
    if not q then
      q = { quest = r.quest, name = r.name, level = r.level, side = r.side, ways = {}, first = WI.QHOW_ORDER[r.role] or 9 }
      by[r.quest] = q
      order[#order + 1] = q
    end
    local w = WI.QHOW[r.role] or r.role
    local dup = false
    for _, x in ipairs(q.ways) do if x == w then dup = true end end
    if not dup then q.ways[#q.ways + 1] = w end
    q.first = min(q.first, WI.QHOW_ORDER[r.role] or 9)
  end
  table.sort(order, function(x, y)
    if x.first ~= y.first then return x.first < y.first end
    if (x.level or 0) ~= (y.level or 0) then return (x.level or 0) < (y.level or 0) end
    return (x.quest or 0) < (y.quest or 0)
  end)
  for _, q in ipairs(order) do q.how = concat(q.ways, ", ") end
  oneQuest[list] = { n = #list, rows = order }
  return order
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once)
---------------------------------------------------------------------------------------------------------------

-- (M1-204 review) A chest that stands in a dungeon or raid has one name on every page: the dungeon page's
-- ("The Seven's Chest", "Unnamed Chest 2": WikiDungeon.chestLabel), never its object number. nil for any other.
local function chestLabel(id)
  local WG = NS.WikiDungeon
  return isTable(WG) and isFn(WG.chestLabel) and WG.chestLabel(id) or nil
end
-- (M1-232) An object the data has no name for, standing in no dungeon or raid, is never "object 176092" on the
-- item's page. The data holds nothing of it but its number and what it gives, so it is named for what the list
-- already calls its kind: "Unnamed chest or node". When one item has several they are numbered, in the order of
-- their numbers, so no two rows of a page read the same (as a dungeon's "Unnamed Chest 2"). The number is the
-- page's own: the same object can be "2" on one item's page and "1" on another's.
--   WI.nameUnnamed(rows) -> how many such objects the rows hold (the item page's source rows, renamed in place)
WI.UNNAMED_OBJECT = "Unnamed chest or node"
local function bareObject(r)
  return r.holder == "object" and r.id ~= nil and r.name == ("object " .. tostring(r.id))
end
function WI.nameUnnamed(rows)
  local ids, label = {}, {}
  for _, r in ipairs(rows) do
    if bareObject(r) and not label[r.id] then
      label[r.id] = true
      ids[#ids + 1] = r.id
    end
  end
  if #ids == 0 then return 0 end
  table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
  -- ten or more on one page (Stranglekelp has 21): "01" to "21", so the list's name order is the numbers' order
  local digits = "%0" .. #tostring(#ids) .. "d"
  for i, id in ipairs(ids) do
    label[id] = #ids > 1 and (WI.UNNAMED_OBJECT .. " " .. digits:format(i)) or WI.UNNAMED_OBJECT
  end
  for _, r in ipairs(rows) do
    if bareObject(r) then
      local name = label[r.id]
      -- the list's search still finds the row by the number it had, and now by its name too
      if type(r.search) == "string" then r.search = r.search .. " " .. (NS.Names.fold(name) or "") end
      r.name = name
    end
  end
  return #ids
end

local function srcName(r)
  if r.holder == "object" and (r.nameKnown == false or not r.name) then
    local label = chestLabel(r.id)
    if label then return label end
    return WI.UNNAMED_OBJECT                                     -- (M1-232) never "object 176092"
  end
  if r.nameKnown == false then return (r.holder or "source") .. " " .. tostring(r.id) end
  return r.name or ((r.holder or "source") .. " " .. tostring(r.id))
end
local function srcLink(r)
  if r.holder == "creature" and r.nameKnown ~= false then return { kind = "creature", id = r.id } end
  if r.holder == "item" then return { kind = "item", id = r.id, quality = r.quality } end
  if r.holder == "zone" then return { kind = "place", id = r.id } end
  return nil
end
-- the prototype's way words (items.js howWord): a kill has none
WI.HOW = { kill = nil, skin = "skinning", pick = "pickpocket", fish = "fishing", mine = "mining", herb = "herb gathering",
  item = "opened from", object = "chest or node", open = "chest or node" }
local function howWord(r)
  if r.how == "spell" then return r.spellName and r.spellName:lower() or "gathering" end
  return WI.HOW[r.how]
end
local function srcText(r)
  local w = howWord(r)
  return srcName(r) .. (w and ("  " .. W().faint(w)) or "")
end
local function chanceText(r) return W().pct(r.chance) or nd() end
local function levelText(r)
  if r.holder ~= "creature" then return W().faint("none") end
  return W().levels(r.minLevel, r.maxLevel) or nd()
end
local function zoneText(r) return WI.zoneOf(r.holder, r.id) or nd() end

-- a trade good's "Where it drops": Source, Level, Zone, Chance (and the mark in its own column)
WI.DROP_COLUMNS = {
  { key = "name", title = "Source", kind = "link", min = 160, flex = 1, value = srcName, text = srcText },
  { key = "level", title = "Level", kind = "number", width = 64, align = "RIGHT", value = function(r) return r.minLevel end,
    text = levelText },
  { key = "zone", title = "Zone", min = 90, flex = 0.6, drop = 1, value = function(r) return WI.zoneOf(r.holder, r.id) end,
    text = zoneText },
  { key = "chance", title = "Chance", kind = "number", width = 60, align = "RIGHT", value = function(r) return r.chance end,
    text = chanceText },
}

local function vendorName(r) return r.name or ("npc " .. tostring(r.npc)) end
local function vendorText(r)
  local t = WI.titleOf(r.npc)
  local extra = (t and ("  " .. W().faint("<" .. t .. ">")) or "")
    .. ((tonumber(r.stock) or r.limited) and ("  " .. W().faint((tonumber(r.stock) or 0) > 0 and ("Limit " .. r.stock) or "Limited")) or "")
  return vendorName(r) .. extra
end
local function priceText(r)
  if not tonumber(r.price) then return nd() end
  return W().money(r.price) .. (((tonumber(r.buyCount) or 1) > 1) and (" for " .. r.buyCount) or "")
end
-- One row per acquisition. This projection owns no raw rate evidence and never
-- changes a cached reader's rows. Its category lists count subjects, not methods.
local typeNames = { all = "All types", highlights = "Highlights", quest = "Quest items",
  gear = "Gear", recipe = "Recipes", material = "Materials", other = "Other loot",
  junk = "Junk", pool = "Shared gear" }
local typeOrder = { "all", "highlights", "quest", "gear", "material", "recipe", "other", "junk", "pool" }
local methodNames = { sell = "Sale", item = "Open", object = "Chest or node", open = "Open", fish = "Fishing", spell = "Gather" }
local function rate(r)
  if r.how == "sell" then
    local cost = tonumber(r.price) and W().money(r.price) or "Unknown"
    return cost .. ((tonumber(r.buyCount) or 0) > 1 and (" for " .. r.buyCount) or "")
  end
  if r.pool or (r.maps and r.chance == nil) then return "" end
  return W().pct(r.chance) or "Unknown"
end
local function method(r)
  return r.method .. (r.conditions or "")
end
function WI.sourceDetail(r)
  local detail
  if r.how == "sell" then detail = "Base price before discounts " .. rate(r)
  elseif r.pool then detail = "No individual chance"
  elseif r.chance == nil then detail = "Chance unknown"
  else detail = rate(r) .. (r.how == "kill" and " per kill" or " · " .. r.method) end
  return detail .. (r.conditions or "")
end
local function acquisitionLink(r, key)
  if key == "source" and r.npc then return { kind = "creature", id = r.npc } end
  if key == "related" then
    if r.relatedID then return { kind = "quest", id = r.relatedID } end
  elseif r.link then return r.link end
end
local function acquisitionKey(r) return r.key end
local function acquisitionColumns(reverse, sales, zone)
  -- (M1-236) where the last column is a chance (not a price) it is 70 wide (76: "Unknown" needs 48 with its padding)
  -- and the name's least width is 6 more: "Formula: Enchant 2H Weapon - Lesser Spirit" was newly cut at the
  -- smallest window. The two together leave every other column where it was.
  local more = sales and 0 or 6
  local cols = {
    { key = "name", title = reverse and "Source" or "Item", kind = "link", min = (reverse and 85 or 120) + more, flex = 1,
      withIcon = not reverse and function(r) return { item = r.item } end, quality = true },
  }
  if zone then
    cols[#cols+1] = { key = "source", title = "Creature", kind = "link", min = 134, flex = .85 }
  elseif reverse then
    cols[#cols+1] = { key = "level", title = sales and "Lvl / side" or "Level", width = sales and 72 or 55, drop = 2, kind = "number",
      value = function(r) return r.side or r.minLevel end,
      text = function(r) return r.side or W().levels(r.minLevel, r.maxLevel) end }
    cols[#cols+1] = { key = "zone", title = "Zone", min = 76, flex = 0.65, drop = 1 }
    cols[#cols+1] = { key = "coordinates", title = "Location", width = 96, drop = 3 }
  end
  cols[#cols+1] = { key = "method", title = "Method", min = 68, flex = 0.15, text = method }
  if not reverse then
    if not zone then
      cols[#cols+1] = { key = "related", title = "Related quest", kind = "link", min = 95, flex = 0.75, drop = 1 }
    end
    cols[#cols+1] = { key = "type", title = "Type", min = 78, flex = 0.3, drop = 2 }
    cols[#cols+1] = { key = "level", title = "Item lvl", width = 59, kind = "number", drop = 3 }
    cols[#cols+1] = { key = "use", title = "Use lvl", width = 53, kind = "number", drop = 4 }
    if not zone then
      cols[#cols+1] = { key = "stack", title = "Stack", width = 47, kind = "number", drop = 5 }
      cols[#cols+1] = { key = "sell", title = "Sell each", width = 84, kind = "money", drop = 6 }
    end
  end
  cols[#cols+1] = { key = "chance", title = sales and "Rate / price" or "Chance",
    width = sales and 106 or 70, kind = "number", text = rate,
    sort = function(r) return r.price or r.chance end,
    sortGroup = function(r) return r.price and 1 or 0 end }
  return cols
end

local function related(list, env, goals)
  local seen, names, ids = {}, {}, {}
  local function add(id)
    if seen[id] or W().hidden("quest", id, env) then return end
    seen[id] = true
    local name = NS.Model.taggedName(id, env)
    if name then ids[#ids+1], names[#names+1] = id, name end
  end
  for _, o in ipairs(goals or EMPTY) do add(o.quest) end
  for _, q in ipairs(list or EMPTY) do
    if q.role == "objective" or q.role == "need" then add(q.quest) end
  end
  return { names = names, ids = ids, text = concat(names, ", ") }
end

local function addTo(g, r)
  if not g.seen[r.subject] then g.seen[r.subject], g.count = true, g.count + 1 end
  r.belongs[g.key] = true
end

local function byNameAndID(a, b)
  if a.name ~= b.name then return a.name < b.name end
  if a.id ~= b.id then return a.id < b.id end
  return a.key < b.key
end

local function reputation(f)
  if not f.repFaction or W().hidden("faction", f.repFaction) then return end
  local k, name = KDB()
  if k and isFn(k.faction) then
    local ok, n = pcall(k.faction, f.repFaction)
    if ok then name = n end
  end
  local rank = WI.STANDING[tonumber(f.repStanding)]
  return (name or ("faction " .. tostring(f.repFaction))) .. (rank and ", " .. rank or "")
end

-- Keep the spawn map ID as the filter key, including for upper floors.
-- The zone record and painted art belong to the instance as a whole.
-- Match the artwork through floorFit: the order of the database's floors
-- need not be the order of the pictures in the book.
local function sourceFloors(instance)
  local floors = {}
  local d = NS.Dungeon
  local fit = d and d.floorFit and d.floorFit(instance)
  if fit and fit.n > 1 then
    local ok, record = pcall(NS.DB.dungeonFloors, fit.map)
    if ok and record and record.zone == instance then
      for i, f in ipairs(record.floors) do
        if f.ui and fit.candle[i] then floors[f.ui] = fit.candle[i] end
      end
    end
  end
  return floors
end

local function sourceLocations(holder, id, side)
  local loc = { maps = {}, zones = {}, spawns = {}, instances = {} }
  local read = holder == "creature" and NS.DB.npc or holder == "object" and NS.DB.object
  local record
  if read then
    local success, result = pcall(read, id, side)
    if success and isTable(result) then record = result end
  end
  if record then loc.minLevel, loc.maxLevel, loc.side = record.minLevel, record.maxLevel, record.side end
  local instances = NS.Model.dungeonMaps()
  local function area(map, points)
    local instance = instances[map] or (type(map) == "string" and map:match("^d%d+$"))
    local zone = zoneName(map, instance)
    if not zone then return end
    loc.instances[map], loc.maps[map] = instance, zone
    loc.zones[#loc.zones+1] = zone
    if not loc.first or zone < loc.maps[loc.first]
      or (zone == loc.maps[loc.first] and tostring(map) < tostring(loc.first)) then loc.first = map end
    -- Instance coordinates are not necessarily in the painted floor's space.
    if not instance then loc.spawns[map] = points end
  end
  if holder == "zone" then area(id) end
  for map, points in pairs(record and record.spawns or EMPTY) do area(map, points) end
  for areaId in pairs(record and record.unmapped or EMPTY) do area("d" .. areaId) end
  table.sort(loc.zones)
  return loc
end

function WI.sourceAt(row, map)
  local loc = row.location
  if row.map ~= map then row = setmetatable({ map = map }, { __index = row }) end
  row.zone = loc.maps[map] or "Unknown"
  local x, y = NS.Model.spotOn(loc, map)
  row.coordinates = x and string.format("%.2f, %.2f", x, y) or ""
  return row
end

function WI.acquisitions(f, reverse, env, compact, job)
  local wd, wc, d = WDx(), NS.WikiCreature, NS.HubDrops
  local a = { reverse = reverse, pins = {}, filters = {}, methods = {}, compact = compact, count = 0,
    logRevision = d.logRevision }
  local wait = f.wait or EMPTY
  local loading = reverse and (wait.droppedBy or wait.soldBy or wait.quests) or wait.drops
  local s = { title = reverse and "Where to get it" or "Drops", key = "drops", kind = "list", acquisition = a,
    link = acquisitionLink, rowKey = acquisitionKey, rows = {}, loading = loading == true }
  local rows = s.rows
  s.columns = acquisitionColumns(reverse, reverse and #(f.soldBy or EMPTY) > 0, f.zoneItems)
  if f.zoneItems then
    a.zone = true
    s.note = "Quest drops depend on eligibility. A blank chance means the rate is unknown."
    local chance = s.columns[#s.columns]
    chance.width = 62
    chance.text = function(r) return r.chance and rate(r) or "" end
    -- Keep missing rates within their own group, after its measured rates.
    chance.sort = function(r) return r.chance or -1 end
    chance.sortGroup = function(r) return r.priority end
  end
  if loading then return s end
  local missing = reverse and not f.droppedBy or not reverse and not f.drops
  s.empty = missing and "Drop data unavailable." or "No known drops."
  if reverse and missing and #(f.soldBy or EMPTY) > 0 then s.note = "Drop data unavailable." end
  local needed, goals = d.needs(env)
  local requirement = reverse and reputation(f)
  local groups, methods, items, locations, floors = {}, {}, {}, {}, {}
  local function group(key, name)
    local g = groups[key]
    if not g then
      g = { key = key, name = name or typeNames[key], count = 0, seen = {} }
      groups[key] = g
    end
    return g
  end
  local all = group("all", reverse and "All locations" or "All types")
  local cp = wd.readyMade()
  local function itemInfo(item, name)
    local info = items[item]
    if info then return info end
    local links
    if reverse then links = f.quests
    elseif cp and isFn(cp.questsOf) then
      local success, result = pcall(cp.questsOf, "item", item)
      if success and isTable(result) then links = result end
    end
    info = related(links, env, goals[item])
    if not reverse and not (cp and isFn(cp.questsOf)) then
      info.scan = function()
        local nextSlice = wd.itemQuestReader(item, env)
        return function()
          local found = nextSlice()
          if not found then return end
          local result = related(found, env, goals[item])
          info.names, info.ids, info.text, info.scan = result.names, result.ids, result.text, nil
          for _, row in ipairs(rows) do
            if row.item == item then
              row.related, row.relatedID = info.text, info.ids[1]
              row.search = row.search .. " " .. (NS.Names.fold(info.text) or "")
            end
          end
          return true
        end
      end
    end
    if not reverse then
      local it = WI.record(item) or EMPTY
      info.level, info.use, info.stack, info.sell = it.item_level, it.required_level, it.stack, it.sell
    end
    items[item] = info
    for _, goal in ipairs(goals[item] or EMPTY) do
      goal.name, goal.title = name, NS.Model.taggedName(goal.quest, env)
      a.pins[#a.pins+1] = goal
    end
    return info
  end
  local function add(raw, sale)
    local id = reverse and (raw.npc or raw.id) or (f.zoneItems and raw.npc) or f.id
    local holder = reverse and not sale and raw.holder or "creature"
    local how = sale and "sell" or raw.how or "unknown"
    local item = reverse and f.id or raw.item
    local source = holder .. ":" .. id
    local name = raw.name or (reverse and (holder .. " " .. id) or ("Item " .. item))
    if reverse and holder == "object" and (raw.nameKnown == false or not raw.name) then name = chestLabel(id) or name end
    local r = { item = item, holder = holder, id = reverse and id or item, name = name,
      key = item .. ":" .. source .. ":" .. how .. ":" .. tostring(raw.quest) .. ":" ..
        tostring(raw.group) .. ":" .. tostring(raw.difficulty),
      subject = reverse and source or item, belongs = {}, how = how, class = reverse and f.class or raw.class,
      world = raw.world, quality = raw.quality, chance = raw.chance, price = raw.price, buyCount = raw.buyCount,
      minLevel = raw.minLevel, maxLevel = raw.maxLevel, quest = raw.quest, difficulty = raw.difficulty, group = raw.group }
    local info = itemInfo(item, reverse and f.name or name)
    r.related, r.relatedID, r.quests = info.text, info.ids[1], info
    local kind, pool, way = d.classify(r)
    -- Compact filters span both named and shared gear, and include quest
    -- items and junk in Other. The narrower choices below refine those sets.
    if not reverse then addTo(group(kind), r) end
    r.method = methodNames[how] or way or "Unknown"
    if pool then r.pool, r.chance, kind, r.method = true, nil, "pool", "Kill (shared)" end
    local conditions = {}
    if sale then
      if raw.limited or raw.stock then
        conditions[#conditions+1] = tonumber(raw.stock) and ("Stock " .. raw.stock) or "Limited stock"
      end
      if requirement then conditions[#conditions+1] = "Requires " .. requirement end
    end
    if raw.difficulty then conditions[#conditions+1] = tostring(raw.difficulty) end
    if raw.group then conditions[#conditions+1] = tostring(raw.group) end
    if raw.quest and not W().hidden("quest", raw.quest, env) then
      conditions[#conditions+1] = NS.Model.taggedName(raw.quest, env)
    end
    if #conditions > 0 then r.conditions = " · " .. concat(conditions, ", ") end
    local context = ""
    if reverse then
      local loc = not raw.holderGuessed and locations[source]
      if not loc then
        loc = sourceLocations(not raw.holderGuessed and holder, id, env.side)
        for map, instance in pairs(loc.instances) do
          if instance then
            floors[instance] = floors[instance] or sourceFloors(instance)
            loc.floors = loc.floors or {}
            loc.floors[map] = floors[instance][map]
          end
        end
        if not raw.holderGuessed then locations[source] = loc end
      end
      r.maps, r.location, r.map = loc.maps, loc, loc.first
      WI.sourceAt(r, loc.first)
      if sale then
        r.side = ({ A = "Alliance", H = "Horde", AH = "Both" })[loc.side]
      end
      r.locations = concat(loc.zones, ", ")
      r.minLevel, r.maxLevel = r.minLevel or loc.minLevel, r.maxLevel or loc.maxLevel
      for map, zone in pairs(r.maps) do
        local g = group(map, zone)
        g.floor = loc.floors and loc.floors[map]
        addTo(g, r)
      end
      context = r.locations .. " " .. (r.side or "")
      if raw.name and raw.nameKnown ~= false and not raw.holderGuessed then r.link = srcLink(r) end
    else
      r.level, r.use, r.stack, r.sell = info.level, (info.use or 0) > 1 and info.use or nil, info.stack, info.sell
      if raw.name then r.link = { kind = "item", id = item, quality = raw.quality } end
      if not pool and r.class == 12 then kind = "quest"
      elseif not pool and raw.quality == 0 then kind = "junk" end
      r.type = typeNames[kind]
      if not r.belongs[kind] then addTo(group(kind), r) end
      if not needed[item] and (kind == "gear" or kind == "recipe" or kind == "quest") then
        addTo(group("highlights"), r)
      end
      if f.zoneItems then
        r.npc, r.source = id, raw.source
        r.priority = info.ids[1] and 2 or raw.startsQuest and 1 or 0
        local label = r.priority == 2 and "Quest need" or r.priority == 1 and "Quest start"
        if label then
          r.type = label
          addTo(group(label, label .. "s"), r)
        end
        addTo(group(id, raw.source), r)
      end
      context = r.type .. " " .. (r.source or f.name or "") .. (pool and " World drop" or "")
      for _, place in ipairs(f.places or EMPTY) do context = context .. " " .. (place.zone or "") end
    end
    addTo(all, r)
    methods[how] = methodNames[how] or way or "Unknown"
    r.search = NS.Names.fold(concat({ name, context, method(r), info.text, tostring(r.id) }, " "))
    rows[#rows+1] = r
  end
  local function finish()
    if reverse then
      for key, g in pairs(groups) do if key ~= "all" then a.filters[#a.filters+1] = g end end
      table.sort(a.filters, function(x,y)
        if x.name ~= y.name then return x.name < y.name end
        if x.floor ~= y.floor then return (x.floor or 0) < (y.floor or 0) end
        return tostring(x.key) < tostring(y.key)
      end)
      -- Lead with the floor so narrow filters cannot clip the difference.
      for _, g in ipairs(a.filters) do
        if g.floor then g.name = "Floor " .. g.floor .. " · " .. g.name end
      end
      table.insert(a.filters, 1, all)
    else
      for _, key in ipairs(typeOrder) do if groups[key] then a.filters[#a.filters+1] = groups[key] end end
      if f.zoneItems then
        local sources = {}
        for key, g in pairs(groups) do if type(key) == "number" then sources[#sources+1] = g end end
        table.sort(sources, function(x,y) if x.name == y.name then return x.key < y.key end return x.name < y.name end)
        for _, g in ipairs(sources) do a.filters[#a.filters+1] = g end
        for _, key in ipairs({ "Quest start", "Quest need" }) do
          if groups[key] then table.insert(a.filters, 2, groups[key]) end
        end
      end
    end
    for key, name in pairs(methods) do a.methods[#a.methods+1] = { key = key, name = name } end
    table.sort(a.methods, function(x,y) return x.name < y.name end)
    table.insert(a.methods, 1, { key = "all", name = "All methods" })
    table.sort(a.pins, function(x,y) if x.quest == y.quest then return x.item < y.item end return x.quest < y.quest end)
    if reverse then WI.nameUnnamed(rows) end                    -- (M1-232) before the rows are put in name order
    if not f.zoneItems then table.sort(rows, byNameAndID) end
    a.count, a.default = all.count, groups.highlights and "highlights" or "all"
    if f.zoneItems then a.default = "all" end
    a.groups, a.total = groups, #rows
    for _, g in pairs(groups) do g.seen = nil end
    a.summary = plural(a.count, reverse and "source" or "item")
    if a.count ~= #rows then a.summary = a.summary .. " · " .. plural(#rows, "row") end
  end
  if reverse then
    itemInfo(f.id, f.name)
    s.tip = function(r)
      local lines = {}
      if r.locations ~= "" then lines[#lines+1] = r.locations end
      lines[#lines+1] = WI.sourceDetail(r)
      if r.minLevel then lines[#lines+1] = "Level " .. W().levels(r.minLevel, r.maxLevel) end
      return lines
    end
    local sources, vendors, pos = WI.droppers(f), WI.vendors(f.soldBy) or EMPTY, 1
    local function step()
      local last = min(#sources + #vendors, pos + 63)
      for i = pos, last do
        if i <= #sources then add(sources[i]) else add(vendors[i - #sources], true) end
      end
      pos = last + 1
      if pos <= #sources + #vendors then return true end
      finish()
      if job then job.result, job.step = s, nil end
      return false
    end
    if job and #sources + #vendors > 64 then job.step = step return end
    while step() do end
  elseif f.zoneItems then
    -- A single world drop can have hundreds of sources. Bound work by
    -- individual source lines and keep the shelf's rows and filters intact.
    local index, pos = 1, 1
    job.step = function()
      for _ = 1, 96 do
        local i = f.zoneItems[index]
        if not i then
          finish()
          job.result, job.step = s, nil
          return false
        end
        local from = i.from[pos]
        if not from then index, pos = index + 1, 1
        else
          pos = pos + 1
          if from.how ~= "sell" then
            add({ item = i.id, name = i.name, class = i.class, quality = i.quality, world = i.world,
              startsQuest = i.startsQuest, npc = from.npc, source = from.name, how = from.how, chance = from.chance })
          end
        end
      end
      return true
    end
    return
  else
    for _, g in ipairs(wc.dropGroups(f.drops)) do for _, r in ipairs(g.rows) do add(r) end end
    if compact then
      a.compactKey = concat({ compact.kind or "all", compact.query or "", tostring(compact.item),
        tostring(compact.how), tostring(compact.quest), tostring(compact.group), tostring(compact.difficulty) }, "\001")
      -- A compact query includes the method beside the item's name. Preserve
      -- that exact match set until the player starts a new full-page search.
      if compact.query and compact.query ~= "" then
        local ix = d.index(s, needed, wc.DROP_COLUMNS)
        for _, line in ipairs(d.match(ix, compact.query, "all").rows) do line.row.compactMatch = true end
      end
    end
    finish()
  end
  return s
end

-- Decode spawns for long item lists in the same bounded pump as WikiData.
-- Never retain an unfinished job, or its rows, in visit history.
local currentSources
local function bookSources(f, busy)
  local placeholder = { title = "Where to get it", kind = "list", key = "drops", loading = true }
  if busy then return placeholder end
  local job = currentSources
  local visit = W().visit()
  if not job or job.visit ~= visit or job.facts ~= f then
    job = { visit = visit, facts = f }
    currentSources = job
    job.result = WI.acquisitions(f, true, NS.env(), nil, job)
  end
  if job.result then
    local a = job.result.acquisition
    if a.logRevision ~= NS.HubDrops.logRevision then
      local env = NS.env()
      local _, goals = NS.HubDrops.needs(env)
      a.pins, a.logRevision = goals[f.id] or {}, NS.HubDrops.logRevision
      for _, goal in ipairs(a.pins) do goal.name, goal.title = f.name, NS.Model.taggedName(goal.quest, env) end
      table.sort(a.pins, function(x,y) return x.quest < y.quest end)
    end
    return job.result
  end
  W().wait({ step = job.step, cancel = function() if currentSources == job then currentSources = nil end end })
  return placeholder
end

-- "Sold by": Vendor (its title, its stock), Zone, Price (and the mark)
WI.SOLD_COLUMNS = {
  { key = "name", title = "Vendor", kind = "link", min = 160, flex = 1, value = vendorName, text = vendorText },
  { key = "zone", title = "Zone", min = 90, flex = 0.6, drop = 1, value = function(r) return WI.zoneOf("creature", r.npc) end,
    text = function(r) return WI.zoneOf("creature", r.npc) or nd() end },
  { key = "price", title = "Price", kind = "money", width = 80, align = "RIGHT", value = function(r) return r.price end,
    text = priceText },
}

-- "Made and used" (a trade good) and "Used in" (gear): Item, Skill, Takes. A row is a recipe that makes this item
-- (madeBy: its name, "makes 2 to 4") or one that uses it (usedIn: the product)
local function craftName(r)
  if r.item and r.usedFor then return r.name or ("item " .. tostring(r.item)) end
  local n = r.name or W().spellName(r.spell) or ("recipe " .. tostring(r.spell))
  if (tonumber(r.madeMax) or 1) > 1 then
    n = n .. "  " .. W().faint("makes " .. W().levels(r.madeMin, r.madeMax))
  end
  return n
end
WI.CRAFT_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end, text = craftName,
    withIcon = function(r) return r.usedFor and r.item and { item = r.item } or { spell = r.spell } end,
    quality = function(r) return r.usedFor and r.quality or nil end },
  -- the skill to learn it: the Crafts part has the client's own field only (1 for nearly all): a figure only above 1
  { key = "skill", title = "Skill", kind = "number", width = 50, align = "RIGHT",
    value = function(r) return (tonumber(r.minRank) or 0) > 1 and r.minRank or nil end,
    text = function(r) return (tonumber(r.minRank) or 0) > 1 and tostring(r.minRank) or nd() end },
  { key = "takes", title = "Takes", min = 140, flex = 1, value = function(r) return takes(WI.materials(r.spell)) end,
    text = function(r) return takes(WI.materials(r.spell)) or nd() end },
}

-- a quest line: Quest, Level, How (every way it is tied)
local function qInfo(r)
  local WC = NS.WikiCreature
  if isTable(WC) and isFn(WC.questInfo) then return WC.questInfo(r) end
  return EMPTY
end
local function questName(r) return qInfo(r).name or r.name or ("quest " .. tostring(r.quest)) end
WI.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, value = questName },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "how", title = "How", min = 110, flex = 0.6, value = function(r) return r.how end },
}

-- the gear page's "How to get it": Source, Where or what, Chance, price or level (and the mark). Its rows are made
-- per page (WI.howRows): { name, link, what, value, mark, n, item, quality }
WI.HOW_COLUMNS = {
  { key = "name", title = "Source", kind = "link", min = 160, flex = 1, value = function(r) return r.plain end,
    text = function(r) return r.name end,
    withIcon = function(r) return r.item and { item = r.item } or nil end, quality = function(r) return r.quality end },
  { key = "what", title = "Where or what", min = 100, flex = 0.7, drop = 1, value = function(r) return r.what end,
    text = function(r) return r.what or nd() end },
  { key = "value", title = "Chance, price or level", kind = "number", width = 130, align = "RIGHT",
    value = function(r) return r.sortValue end, text = function(r) return r.value or nd() end },
}

-- a container's contents: Item, Chance (and the mark)
WI.CONTENT_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "chance", title = "Chance", kind = "number", width = 60, align = "RIGHT", value = function(r) return r.chance end,
    text = chanceText },
}
-- a world-drop band's items: Item, Level ("below": a potion, food or trade good counted in every band above its own)
WI.POOL_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "level", title = "Level", kind = "number", width = 80, align = "RIGHT", value = function(r) return r.level end,
    text = function(r) return (r.level and tostring(r.level) or nd()) .. (r.upward and ("  " .. W().faint("below")) or "") end },
}
-- the set's pieces
WI.SET_COLUMNS = {
  { key = "name", title = "Piece", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "slot", title = "Slot", min = 70, flex = 0.4, value = function(r) return r.slotName end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT", value = function(r) return r.reqLevel end,
    text = function(r) return (tonumber(r.reqLevel) or 0) > 0 and tostring(r.reqLevel) or "" end },
}
local function itemLink(r) return r.item and { kind = "item", id = r.item, quality = r.quality } or nil end
local function vendorLink(r) return { kind = "creature", id = r.npc } end
local function questLink(r) return { kind = "quest", id = r.quest } end
local function rowLink(r) return r.link end
local function itemOf(r) return r.item end
local function craftLink(r) return r.usedFor and r.item and { kind = "item", id = r.item, quality = r.quality } or nil end

---------------------------------------------------------------------------------------------------------------
-- What opening it gives (a container, a lockbox): the Compendium part's list (its packed string read directly, as
-- WikiData reads a creature's: its dropsBy() call would turn Drop Tables' whole file round) or its world-drop band
-- (the prototype's pool line "World drops for levels 16 to 20"). WikiData has no such field: composed here.
---------------------------------------------------------------------------------------------------------------

function WI.contents(id)
  local key = "c" .. tostring(id)
  local hit, v = cached(key)
  if hit then return v end
  local P = part("Compendium")
  local k = KDB()
  local rc = k and isTable(k.raw) and isTable(k.raw.compendium) and k.raw.compendium or nil
  if not (P and rc) then return keep(key, nil) end
  local out = { rows = {} }
  if isFn(P.pool) then
    local ok, p = pcall(P.pool, "item", id)
    if ok and isTable(p) and tonumber(p.band_lo) then out.pool = p end
  end
  local d = isTable(rc.dropsBy) and rc.dropsBy[(isTable(P.HOW) and P.HOW.item) or "i"] or nil
  local s = isTable(d) and d[id] or nil
  local SRC = isTable(P.DROP_SOURCE) and P.DROP_SOURCE or EMPTY
  local WD = WDx()
  local lines = {}
  if type(s) == "string" then
    for e in s:gmatch("[^,]+") do
      local item, code, chance, tail = e:match("^(%d+)(%a)([%d.]*)(.*)$")
      if item then
        local src = SRC[code]
        local label = src and src[2] or nil
        local n = tonumber(tail:match("^n(%d+)$"))
        local h = WI.head(tonumber(item))
        lines[#lines + 1] = { item = tonumber(item), name = h and h.name or ("item " .. item), quality = h and h.quality,
          chance = tonumber(chance), n = n, label = label, source = src and src[1] or code,
          mark = WD and isFn(WD.markOf) and WD.markOf(label, n) or nil }
      end
    end
  end
  out.rows = W().mergeLines(lines, function(r) return r.item end)
  return keep(key, out)
end

-- a band's items, for the pool's list (the part's bandItems: every world drop decoded once, kept by the part)
function WI.bandRows(lo, hi)
  local key = "b" .. tostring(lo) .. "-" .. tostring(hi)
  local hit, v = cached(key)
  if hit then return v end
  local P = part("Compendium")
  local out
  if P and isFn(P.bandItems) then
    local ok, ids = pcall(P.bandItems, lo, hi)
    if ok and isTable(ids) then
      out = {}
      for i, item in ipairs(ids) do
        local h = WI.head(item)
        local w = isFn(P.worldDrop) and select(2, pcall(P.worldDrop, item)) or nil
        out[i] = { item = item, name = h and h.name or ("item " .. item), quality = h and h.quality,
          level = isTable(w) and w.level or nil, upward = isTable(w) and w.upward == 1 or nil }
      end
    end
  end
  return keep(key, out)
end

---------------------------------------------------------------------------------------------------------------
-- The page model
---------------------------------------------------------------------------------------------------------------

-- known: the data part was read and holds nothing for it ("none known", where "no data yet" says a part is missing)
local function listBlock(title, rows, loading, cols, link, extra)
  local s = { title = title, kind = "list", rows = rows or EMPTY, columns = cols, limit = WI.LIMIT, link = link,
    loading = loading and #(rows or EMPTY) == 0 or nil }
  if extra then for k, v in pairs(extra) do s[k] = v end end
  return s
end

-- where it comes from, in the prototype's words (drop, vendor, quest reward, crafted, container or node, quest item)
function WI.comesFrom(f)
  local w = {}
  local drop, other = false, false
  for _, r in ipairs(isTable(f.droppedBy) and f.droppedBy or EMPTY) do
    if r.how == "kill" or r.how == "skin" or r.how == "pick" then drop = true else other = true end
  end
  if isTable(f.containedIn) and #f.containedIn > 0 then other = true end
  if drop then w[#w + 1] = "drop" end
  if isTable(f.soldBy) and #f.soldBy > 0 then w[#w + 1] = "vendor" end
  if isTable(f.rewardOf) and #f.rewardOf > 0 then w[#w + 1] = "quest reward" end
  if isTable(f.madeBy) and #f.madeBy > 0 then w[#w + 1] = "crafted" end
  if other then w[#w + 1] = "container or node" end
  if isTable(f.neededFor) and #f.neededFor > 0 then w[#w + 1] = "quest item" end
  return w
end

local function busy(f)
  for _ in pairs(isTable(f.wait) and f.wait or EMPTY) do return true end
  return false
end

-- a used-in row of the gear and trade-good pages (the product), marked so the shared columns tell it apart
local usedRows = setmetatable({}, { __mode = "k" })
local function usedOf(list)
  if not isTable(list) then return EMPTY end
  local hit = usedRows[list]
  if hit and hit.n == #list then return hit.rows end
  local out = {}
  for i, r in ipairs(list) do
    out[i] = { usedFor = true, spell = r.spell, item = r.item, name = r.name, quality = r.quality, skill = r.skill,
      skillName = r.skillName, count = r.count }
  end
  usedRows[list] = { n = #list, rows = out }
  return out
end
-- grouped by profession: { { title, rows } } in order of first appearance
local function bySkill(rows, word)
  local G, at = {}, {}
  for _, r in ipairs(rows) do
    local k = r.skillName or (r.skill and ("skill " .. r.skill)) or "a craft"
    local g = at[k]
    if not g then g = { title = word .. " " .. k, rows = {} } at[k] = g G[#G + 1] = g end
    g.rows[#g.rows + 1] = r
  end
  for _, g in ipairs(G) do g.limit = #g.rows end
  return G
end

-- the gear page's "How to get it" groups (items.js gearPage): Made by <profession> (its materials), Drops (12 a page),
-- Sold by, Quests
function WI.howGroups(f, separateSources)
  local G = {}
  for _, m in ipairs(isTable(f.madeBy) and f.madeBy or EMPTY) do
    local rows = {}
    local mats = WI.materials(m.spell)
    for _, x in ipairs(mats or EMPTY) do
      rows[#rows + 1] = { name = x.name, plain = x.name, item = x.item, quality = x.quality, what = "material",
        value = tostring(x.count or 1), sortValue = x.count, link = { kind = "item", id = x.item, quality = x.quality } }
    end
    if not mats then rows[1] = { name = m.name or ("recipe " .. tostring(m.spell)), plain = m.name, what = nil, value = nil } end
    local skill = m.skillName or (m.skill and ("skill " .. m.skill)) or "a craft"
    G[#G + 1] = { title = "Made by " .. skill .. ((tonumber(m.minRank) or 0) > 1 and (" " .. m.minRank) or ""),
      sub = (tonumber(m.madeMax) or 1) > 1 and ("makes " .. W().levels(m.madeMin, m.madeMax)) or nil, rows = rows,
      limit = #rows }
  end
  local D = not separateSources and WI.droppers(f) or EMPTY
  if #D > 0 then
    local rows = {}
    for i, r in ipairs(D) do
      rows[i] = { name = srcText(r), plain = srcName(r), link = srcLink(r), what = WI.zoneOf(r.holder, r.id),
        value = W().pct(r.chance), sortValue = r.chance, mark = r.mark, n = r.n, src = r }
    end
    G[#G + 1] = { title = "Drops", rows = rows, limit = 12 }
  end
  local V = not separateSources and WI.vendors(f.soldBy)
  if V and #V > 0 then
    local rows = {}
    for i, r in ipairs(V) do
      rows[i] = { name = vendorText(r), plain = vendorName(r), link = { kind = "creature", id = r.npc },
        what = WI.zoneOf("creature", r.npc), value = priceText(r), sortValue = r.price, mark = r.mark }
    end
    G[#G + 1] = { title = "Sold by", rows = rows, limit = #rows }
  end
  local Q = WI.questLines(f.quests)
  if #Q > 0 then
    local rows = {}
    for i, q in ipairs(Q) do
      rows[i] = { name = questName(q), plain = questName(q), link = { kind = "quest", id = q.quest }, what = q.how,
        value = q.level and tostring(q.level) or nil, sortValue = q.level }
    end
    G[#G + 1] = { title = "Quests", rows = rows, limit = #rows }
  end
  return G
end

-- The client set's canonical slot list may be a completely different
-- reward path. Keep the item being inspected and its confirmed siblings.
local function setMembers(set, sid, id, data)
  local path = data and data.setPaths and data.setPaths[id]
  local members = {}
  if path then
    for piece, p in pairs(data.setPaths) do
      if p.sid == sid and p.path == path.path then members[#members + 1] = piece end
    end
    table.sort(members)
  else
    members[1] = id
    for _, p in pairs(data and data.setPaths or EMPTY) do
      if p.sid == sid then return members end
    end
    for _, piece in ipairs(isTable(set.items) and set.items or EMPTY) do
      if piece ~= id then members[#members + 1] = piece end
    end
  end
  return members, path and path.path
end

local function setBlocks(S, rec, id)
  local sid = tonumber(rec.set)
  if not sid or sid == 0 then return nil end
  local I = part("Items")
  local set
  if I and isFn(I.set) then local ok, v = pcall(I.set, sid) set = ok and isTable(v) and v or nil end
  if not set then return nil end
  local rows = {}
  local data = NS.CompendiumItemsData
  local members, path = setMembers(set, sid, id, data)
  for _, p in ipairs(members) do
    local h = WI.head(p)
    if h then
      rows[#rows + 1] = { item = p, name = h.name .. (p == id and "  \194\171" or ""), quality = h.quality,
        slotName = WI.SLOT[tonumber(h.slot) or 0], reqLevel = h.reqLevel, itemLevel = h.itemLevel,
        setId = sid, rewardPath = path, slot = h.slot, cur = p == id or nil }
    end
  end
  local order = { [1]=1,[3]=2,[5]=3,[20]=3,[9]=4,[10]=5,[6]=6,[7]=7,[8]=8 }
  table.sort(rows, function(a,b)
    local x,y = order[a.slot] or 9, order[b.slot] or 9
    if x ~= y then return x < y end
    return a.item < b.item
  end)
  S[#S + 1] = listBlock(set.name or ("Set " .. sid), rows, false, WI.SET_COLUMNS, itemLink,
    { itemOf = itemOf, limit = #rows })
  return set
end

-- "What opening it gives": the list, the world-drop band's line, or "no data yet" for a lockbox when the part
-- that has them is not installed; hidden for anything else
local function containsBlocks(S, f, rec, picks)
  local id = f.id
  local c = id and WI.contents(id)
  local lock = rec.lock ~= nil and rec.lock ~= 0
  if not c then
    if lock then S[#S + 1] = listBlock("What opening it gives", nil, false, WI.CONTENT_COLUMNS) end
    return
  end
  if c.pool then
    local p = c.pool
    local band = WI.bandRows(p.band_lo, p.band_hi)
    local open = picks.pool == "open"
    local also = {}
    for _, x in ipairs(isTable(p.specific) and p.specific or EMPTY) do
      local h = WI.head(tonumber(isTable(x) and x[1] or x))
      if h then also[#also + 1] = h.name end
    end
    S[#S + 1] = { title = "What opening it gives", kind = "text",
      text = "World drops for levels " .. p.band_lo .. " to " .. p.band_hi
        .. (band and (" \194\183 " .. W().num(#band) .. " items") or "")
        .. (#also > 0 and ("\nAlso: " .. concat(also, ", ")) or ""),
      more = band and #band > 0 and { text = open and "hide the list" or "show the list", name = "pool",
        key = open and "shut" or "open" } or nil }
    if open and band then
      S[#S + 1] = listBlock(nil, band, false, WI.POOL_COLUMNS, itemLink, { itemOf = itemOf, limit = 50,
        note = "Every world drop of these levels is assumed to drop here; no chances. \"below\": potions, food and trade"
          .. " goods count in every band above their own level.",
        expandText = function(t) return "show all " .. W().num(t) .. " items" end })
    end
  elseif #c.rows > 0 then
    S[#S + 1] = listBlock("What opening it gives", c.rows, false, WI.CONTENT_COLUMNS, itemLink,
      { itemOf = itemOf, limit = 20, expandText = function(t) return "show all " .. W().num(t) .. " items" end })
  end
end

-- M1-100: the optional Items part already chose each value. Keep its rows intact and provenance internal
-- (M1-144). A chance can apply to taking damage or casting a spell, so do not assume every trigger is a hit.
local function procText(row, compact)
  local n = tonumber(row.value)
  if not n or n <= 0 then return nil end
  if row.kind == "chance" and n <= 100 then return n .. "% chance" end
  if row.kind == "ppm" then return "about " .. n .. " a minute" end
  if row.kind == "icd_ms" then
    local time = (n / 1000) .. " s"
    return compact and (time .. " cooldown") or ("at most once every " .. time)
  end
end

-- Rows arrive in spell order, with the cooldown after the rate for the same spell.
local function procEffects(id, tooltip)
  local db = NS.DB
  local rows = id and isTable(db) and isFn(db.procRates) and db.procRates(id)
  if not isTable(rows) or #rows == 0 then return EMPTY end
  local compact = tooltip and rows[1].spell ~= rows[#rows].spell
  local effects = {}
  for _, row in ipairs(rows) do
    -- Hand of Justice's target-dependent chance disagrees with the auxiliary rate.
    -- Leave the chance to the native description, keeping the separate cooldown.
    local text = not (id == 11815 and row.spell == 15600 and row.kind == "chance") and procText(row, compact)
    if text then
      local prev = effects[#effects]
      if prev and prev.spell == row.spell then
        prev.text = prev.text .. ", " .. text
      else
        effects[#effects + 1] = { spell = row.spell, text = text }
      end
    end
  end
  return effects
end

-- No spell-name lookup in a tooltip post call. Keep even a multi-effect item to one short line.
function WI.procTip(id)
  local effects = procEffects(id, true)
  if #effects == 0 then return nil end
  if #effects == 1 then return "Effect: " .. effects[1].text end
  local parts = {}
  for i, e in ipairs(effects) do parts[i] = e.text end
  return "Effects: " .. concat(parts, " / ")
end

-- These are the terms for an unbound copy, not the state of an item in the player's bags.
local trade = { [0] = "Tradeable", "Not tradeable", "Tradeable until equipped",
  "Tradeable until used", "Not tradeable", "Not tradeable" }

local function tradeRows(f)
  local binding, sell = tonumber(f.bonding), tonumber(f.sell)
  local rows = { { "Trading", trade[binding] or "Unknown" } }
  if sell and sell >= 0 and sell % 1 == 0 then
    rows[#rows + 1] = { label = "Vendor sell", copper = sell, value = sell == 0 and "No sell value" or nil }
  end
  if f.id and (binding == 0 or binding == 2 or binding == 3) then
    rows[#rows + 1] = { label = "Auction house", auction = f.id, value = "Unavailable" }
  end
  if (tonumber(f.stack) or 0) > 1 then rows[#rows + 1] = { "Stacks to", f.stack } end
  return rows
end

---------------------------------------------------------------------------------------------------------------
-- M1-189: a material's direct uses (the chosen pictures items-a-material.png and items-a-herb.png). The full page of
-- an item that is not gear only. "Made with" (the recipes that make it, each with its "Ingredients") and "Used in"
-- (the recipes that take it) are groups of the facts column: a row a recipe, the list scrolling inside its group.
-- "Also found in" (the containers that are items) sits under the sources table, which then holds places only. A
-- recipe's teaching item, its profession and the skill it is learned at are WikiProfData's (PD.recipeOf), read in
-- slices the first time a page asks and let go WI.LIST_KEEP seconds after the last item page is left.
---------------------------------------------------------------------------------------------------------------

local function PDx() return NS.WikiProfData end
WI.USES = { cap = 5, alsoCap = 4 }

---------------------------------------------------------------------------------------------------------------
-- M1-192: a gathered material's nodes (the chosen picture items-a-herb.png). The objects among the item's sources
-- whose node record lists it are its own nodes: they leave the sources table for "Where to gather", one row a zone,
-- with the skill the node asks and the count of its distinct recorded places there (two node objects on one spot
-- are one place). A zone known without a place keeps its row and gets no pin. Nothing is read that the sources
-- table did not read already: the places are the objects' own spawn records.
---------------------------------------------------------------------------------------------------------------

-- -> the node record when the object is a herb or ore node that gives the item, the profession's id
local function nodeFor(C, obj, item)
  local ok, n = pcall(C.node, obj)
  if not (ok and isTable(n) and isTable(n.items)) then return nil end
  local PD = PDx()
  local prof
  for _, p in ipairs(PD and PD.PROFS or EMPTY) do if p.node and p.node == n.kind then prof = p.id end end
  if not prof then return nil end
  for _, it in ipairs(n.items) do if it == item then return n, prof end end
  return nil
end

-- the item's node objects that stand somewhere, from its raw source lines: { ids (in order), by = { [id] = { loc,
-- kind, prof, skill } } } | nil
local function itemNodes(f, side)
  local C = part("Compendium")
  if not (C and isFn(C.node) and f.id) then return nil end
  local out, tried = { ids = {}, by = {} }, {}
  for _, list in ipairs({ f.droppedBy or EMPTY, f.containedIn or EMPTY }) do
    for _, r in ipairs(list) do
      if r.holder == "object" and not r.holderGuessed and not tried[r.id] then
        tried[r.id] = true
        local n, prof = nodeFor(C, r.id, f.id)
        if n then
          local loc = sourceLocations("object", r.id, side)
          -- a node with no known zone stays an ordinary source row: there is nothing to list it under
          if loc.first then
            for map, instance in pairs(loc.instances) do
              if instance then
                loc.floors = loc.floors or {}
                loc.floors[map] = sourceFloors(instance)[map]
              end
            end
            local skill
            if isFn(C.objectLock) then
              local okL, lock = pcall(C.objectLock, r.id)
              skill = okL and isTable(lock) and tonumber(lock.skill) or nil
            end
            out.ids[#out.ids + 1] = r.id
            out.by[r.id] = { loc = loc, kind = n.kind, prof = prof, skill = skill }
          end
        end
      end
    end
  end
  return #out.ids > 0 and out or nil
end

-- the zones of the item's nodes: { rows = { { key, map, name, skill ("Herbalism 1"), skillN, count (nil: no place
-- known), points = { { x, y } (0..100), distinct }, source (a row WikiMap.itemSource reads) } } most places first,
-- total, prof, profName, kind ("herb" | "ore"), item, name }
local function gatherOf(f, nodes)
  local PD = PDx()
  local g = { rows = {}, total = 0, item = f.id, name = f.name or ("Item " .. tostring(f.id)) }
  local zones = {}
  for _, id in ipairs(nodes.ids) do
    local nd = nodes.by[id]
    g.prof, g.kind = g.prof or nd.prof, g.kind or nd.kind
    for map, zone in pairs(nd.loc.maps) do
      local z = zones[map]
      if not z then
        z = { key = map, map = map, name = zone, points = {}, seen = {},
          source = { key = "node:" .. tostring(id), map = map, zone = zone, location = nd.loc, maps = nd.loc.maps } }
        zones[map] = z
        g.rows[#g.rows + 1] = z
      end
      if nd.skill and (not z.skillN or nd.skill < z.skillN) then z.skillN = nd.skill end
      z.prof = z.prof or nd.prof
      for _, p in ipairs(nd.loc.spawns[map] or EMPTY) do
        if NS.Model.goodSpot(p) then
          local at = tostring(p[1]) .. ":" .. tostring(p[2])
          if not z.seen[at] then
            z.seen[at] = true
            z.points[#z.points + 1] = p
          end
        end
      end
    end
  end
  g.profName = g.prof and PD and PD.name(g.prof) or nil
  for _, z in ipairs(g.rows) do
    z.seen = nil
    z.count = #z.points > 0 and #z.points or nil
    g.total = g.total + #z.points
    local word = z.prof and PD and PD.name(z.prof) or nil
    z.skill = word and (z.skillN and (word .. " " .. z.skillN) or word) or nil
  end
  table.sort(g.rows, function(a, b)
    if (a.count or -1) ~= (b.count or -1) then return (a.count or -1) > (b.count or -1) end
    if a.name ~= b.name then return a.name < b.name end
    return tostring(a.map) < tostring(b.map)
  end)
  return g
end

-- "Show nodes" / "Hide nodes" on the row whose nodes the map can show; the page says which row that is (g.shown)
local function nodeWords(g)
  return function(r)
    if not r.count then return "" end
    return (g.drives and g.shownMap == r.map and g.shownOn) and "Hide nodes" or "Show nodes"
  end
end
-- A click on a zone: the zone shown again hides or shows its nodes, another zone is shown with its nodes
local function gatherSection(g)
  if g.section then return g.section end
  local words = nodeWords(g)
  g.section = { title = "Where to gather   " .. plural(#g.rows, "zone"), key = "gather", kind = "list", gather = g,
    rows = g.rows, filterHint = "Find zone", empty = "No matching zone.",
    rowKey = function(r) return r.key end,
    columns = {
      { key = "name", title = "Zone", min = 90, flex = 1,
        colour = function(_, palette) return (palette or NS.Skin.C).pgLink end },
      -- (not keyed "skill": the list paints a column of that key as a reward)
      { key = "needs", title = "Skill", width = 112, drop = 2, sort = function(r) return r.skillN end,
        text = function(r) return r.skill or "" end },
      { key = "count", title = "Nodes", width = 58, kind = "number", align = "RIGHT",
        text = function(r) return r.count and W().num(r.count) or "" end },
      { key = "toggle", title = "Map", kind = "link", width = 92, sortable = false, searchable = false, value = words,
        text = words },
    },
    link = function(r)
      local on = true
      if g.drives and g.shownMap == r.map then on = not g.shownOn end
      -- (beside M1-191) a zone that is not the hand-in's takes the map back from the hand-in shown on it
      local turn = g.turnIn
      return { pick = "gatherNodes", key = { map = r.map, on = on },
        with = (isTable(turn) and turn.map ~= r.map) and { turnIn = false } or nil }
    end,
    tip = function(r)
      return { r.name, r.count and (W().num(r.count) .. (r.count == 1 and " recorded location" or " recorded locations"))
        or "Position unknown" }
    end }
  return g.section
end

-- The facts without the containers that are items (M1-189) and without the item's own nodes (M1-192): one wrapper a
-- facts table, alive while a page's sources use it.
-- -> the facts to read the sources from, the container rows left out, the zones of its nodes (gatherOf) | nil
local placesOnly = setmetatable({}, { __mode = "kv" })
function WI.placeFacts(f)
  local held, dropped = isTable(f.containedIn) and f.containedIn or EMPTY, isTable(f.droppedBy) and f.droppedBy or EMPTY
  local hit = placesOnly[f]
  if hit and rawget(hit, "alsoOf") == held and rawget(hit, "alsoN") == #held and rawget(hit, "dropOf") == dropped
      and rawget(hit, "dropN") == #dropped then
    return hit, rawget(hit, "also"), rawget(hit, "gather")
  end
  local env = NS.env and NS.env() or EMPTY
  local nodes = itemNodes(f, env.side)
  local by = nodes and nodes.by or EMPTY
  local kept, moved, drops = {}, {}, nodes and {} or nil
  for _, r in ipairs(held) do
    if r.holder == "item" then moved[#moved + 1] = r
    elseif not (r.holder == "object" and by[r.id]) then kept[#kept + 1] = r end
  end
  for _, r in ipairs(nodes and dropped or EMPTY) do
    if not (r.holder == "object" and by[r.id]) then drops[#drops + 1] = r end
  end
  hit = setmetatable({ containedIn = kept, droppedBy = drops, also = moved, alsoOf = held, alsoN = #held,
    dropOf = dropped, dropN = #dropped, gather = nodes and gatherOf(f, nodes) or nil }, { __index = f })
  placesOnly[f] = hit
  return hit, moved, rawget(hit, "gather")
end

-- "Also found in": one line a container, by name. A chance only where the line has one.
local function containerKey(r) return r.id end
function WI.alsoFound(moved)
  local rows = {}
  for _, r in ipairs(W().mergeLines(moved or EMPTY, containerKey)) do
    local h = WI.head(r.id)
    local q = r.quality or (h and h.quality)
    rows[#rows + 1] = { key = r.id, item = r.id, name = r.name or (h and h.name) or ("Item " .. tostring(r.id)), quality = q,
      icon = { item = r.id }, link = { kind = "item", id = r.id, quality = q }, right = W().pct(r.chance) }
  end
  table.sort(rows, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.item < b.item end)
  return rows
end

-- A table whose every row is a fishing water: "Where to catch", by zone (the chosen picture's columns, without its
-- count of catches).
local function catchTable(s)
  local a = s.acquisition
  if not a or s.catch ~= nil or not s.rows then return end
  s.catch = #s.rows > 0
  for _, r in ipairs(s.rows) do
    if not (r.holder == "zone" and r.how == "fish") then s.catch = false break end
  end
  if not s.catch then return end
  local cols = {}
  for _, c in ipairs(s.columns) do
    if c.key == "name" then
      local zone = {}
      for k, v in pairs(c) do zone[k] = v end
      zone.title = "Zone"
      cols[#cols + 1] = zone
    elseif c.key == "method" or c.key == "chance" then cols[#cols + 1] = c end
  end
  s.title, s.columns, a.hint = "Where to catch", cols, "Find zone"
end

local function lowest(ids)
  local best
  for _, id in ipairs(ids or EMPTY) do if not best or id < best then best = id end end
  return best
end
-- the profession page a recipe without an item to open is found on: its trainers when one teaches it
local function recipePage(r, skill)
  local PD = PDx()
  if r and (r.trainers or 0) > 0 then
    return { kind = "profession", id = r.sl, variant = "teachers@" .. r.spell, tab = "trainers" }
  end
  skill = r and r.sl or skill
  return skill and PD and PD.prof(skill) and { kind = "profession", id = skill, variant = "recipes" } or nil
end
-- One recipe of the item. u: a row of f.usedIn or f.madeBy. -> the line | nil (not listed)
--   "Used in": named by what the recipe makes, which the row opens (the chosen picture items-a-herb.png). A recipe
--     that makes no item (an enchantment): its teaching item when one is known (its name, its page), else the
--     recipe's own name and the profession's page.
--   "Made with" (the page's item is what it makes): the teaching item when one is known (its name, its page), else
--     the recipe's own name and the profession's page.
--   Several teaching items: the one with the lowest id.
-- A recipe WikiProfData leaves out (a hidden spell or product, every teaching item closed) is not listed: its rows
-- are the decision of which recipes a player is shown, here as on the professions' pages.
local function recipeLine(u, made)
  local PD = PDx()
  local r = PD and PD.recipeOf(u.spell) or nil
  if PD and not r then return nil end
  local teach = r and lowest(r.ri)
  local head = teach and WI.head(teach)
  local line = { key = u.spell, spell = u.spell }
  if not made and u.item then
    line.name, line.item, line.quality = u.name or (r and r.name) or ("item " .. tostring(u.item)), u.item, u.quality
  elseif head and head.name then
    line.name, line.item, line.quality = head.name, teach, head.quality
  else
    line.name = (made and r and r.name) or u.name or (r and r.name) or W().spellName(u.spell)
      or ("Recipe " .. tostring(u.spell))
  end
  if line.item then line.icon, line.link = { item = line.item }, { kind = "item", id = line.item, quality = line.quality }
  else line.link = recipePage(r, u.skill) end
  line.skill = (r and PD.name(r.sl)) or u.skillName
  line.rank = r and r.learnAt or nil
  line.sub = line.skill and (line.rank and (line.skill .. " (" .. line.rank .. ")") or line.skill) or nil
  if made then
    local lo, hi = tonumber(u.madeMin), tonumber(u.madeMax)
    if hi and hi > 1 then line.right = "makes " .. ((lo and lo < hi) and (lo .. " to " .. hi) or hi) end
  else
    line.count = tonumber(u.count)
    line.right = line.count and ("\195\151 " .. line.count) or nil
  end
  return line
end
local function byCraft(a, b)
  if (a.skill or "\255") ~= (b.skill or "\255") then return (a.skill or "\255") < (b.skill or "\255") end
  if (a.rank or 9999) ~= (b.rank or 9999) then return (a.rank or 9999) < (b.rank or 9999) end
  if a.name ~= b.name then return a.name < b.name end
  return a.spell < b.spell
end

-- -> { made = { lines }, used = { lines }, mats = { { name (the recipe's), rows } }, loading } | nil (no recipe makes
-- or takes it). Kept a facts table while the same recipes are read: a page is built again on every refresh.
local usesOf = setmetatable({}, { __mode = "k" })
local weakValue = { __mode = "v" }
function WI.directUses(f)
  local made, used = isTable(f.madeBy) and f.madeBy or EMPTY, isTable(f.usedIn) and f.usedIn or EMPTY
  if #made + #used == 0 then return nil end
  local PD = PDx()
  local d = PD and PD.data() or nil
  local hit = usesOf[f]
  if hit and hit.d[1] == d and hit.ready == (d and d.ready) and hit.nM == #made and hit.nU == #used then return hit.out end
  local out = { made = {}, used = {}, mats = {}, loading = d ~= nil and not d.ready }
  if not out.loading then
    for _, u in ipairs(made) do
      local line = recipeLine(u, true)
      local rows = {}
      for i, mat in ipairs(line and WI.materials(u.spell) or EMPTY) do
        rows[i] = { key = mat.item, item = mat.item, name = mat.name, quality = mat.quality, icon = { item = mat.item },
          link = { kind = "item", id = mat.item, quality = mat.quality }, count = tonumber(mat.count),
          right = tonumber(mat.count) and ("\195\151 " .. mat.count) or nil }
      end
      if line then out.made[#out.made + 1] = line end
      if #rows > 0 then out.mats[#out.mats + 1] = { name = line.name, spell = u.spell, rows = rows } end
    end
    for _, u in ipairs(used) do
      local line = recipeLine(u)
      if line then out.used[#out.used + 1] = line end
    end
    table.sort(out.made, byCraft)
    table.sort(out.used, byCraft)
  end
  usesOf[f] = { d = setmetatable({ d }, weakValue), ready = d and d.ready, nM = #made, nU = #used, out = out }
  return out
end

-- the groups of the facts column, after "Trade & value" (the pictures' order). -> true while the recipes are read,
-- true when the page lists recipes (it holds the professions' facts while it is open), how many groups were added
-- (the quests' groups come after them: WI.withQuests)
function WI.directGroups(groups, f)
  local x = WI.directUses(f)
  if not x then return false, false, 0 end
  local at = 2
  local function add(title, slot, rows, recipes, cap)
    local n = #rows
    table.insert(groups, at, { title = title, rows = EMPTY,
      count = (recipes and not x.loading and n > cap) and plural(n, "recipe") or nil,
      lines = { slot = slot, rows = rows, cap = cap, rowH = recipes and 36 or 24, loading = x.loading } })
    at = at + 1
  end
  local cap = WI.USES.cap
  -- (a group whose every recipe is left out has no row and is not drawn; while they are read it says so)
  if #(f.madeBy or EMPTY) > 0 and (x.loading or #x.made > 0) then
    add("Made with", "made", x.made, true, cap)
    for i, mats in ipairs(x.mats) do
      add(#x.mats > 1 and ("Ingredients: " .. mats.name) or "Ingredients", "mats" .. i, mats.rows, false, 8)
    end
  end
  if #(f.usedIn or EMPTY) > 0 and (x.loading or #x.used > 0) then add("Used in", "used", x.used, true, cap) end
  return x.loading, at > 2, at - 2
end

-- the work an item page waits on for its recipes: WikiProfData's slices (WikiProf's own way)
-- usesShown: the item page built last lists recipes. usesHeld: one did since the item pages were last left.
local usesShown, usesHeld = false, false
local function recipesWork()
  local PD = PDx()
  local d = PD.data()
  local w = {}
  w.step = function()
    if w.cancelled or PD.data() ~= d then return false end
    return PD.step()
  end
  w.done = function() return w.cancelled or d.ready end
  w.cancel = function() w.cancelled = true end
  return w
end
-- Leaving the item pages: the professions' facts an item page listed its recipes from are let go WI.LIST_KEEP seconds
-- later by WikiProfData's one rule (PD.left): never while an item page that lists recipes or a professions page is
-- open, and a later leave starts the wait again.
local function usesOpen()
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  return usesShown and c ~= nil and c.kind == "item"
end
function WI.usesLeft(now)
  local PD = PDx()
  if not PD or not isFn(PD.left) then return end
  PD.showing.item = usesOpen
  PD.left(NS.after, WI.LIST_KEEP, now)
end

function WI.model(f, rec, opts)
  f = isTable(f) and f or { why = {}, wait = {} }
  local hasRecord = isTable(rec)   -- the Items part's record: only it can say "any class" (M1-224)
  rec = isTable(rec) and rec or {}
  opts = isTable(opts) and opts or {}
  local picks = isTable(opts.picks) and opts.picks or EMPTY
  local id = f.id
  local wait, why = isTable(f.wait) and f.wait or EMPTY, isTable(f.why) and f.why or EMPTY
  local class, subclass = f.class, f.subclass
  local gear = WI.isGear(class)
  local q = tonumber(f.quality)
  local m = { title = f.name or ("Item " .. tostring(id)), titleItem = id, quality = q, icon = id and { item = id } or nil,
    tag = f.name and WI.tagOf(class) or nil, sections = {}, layout = gear and "gear" or "good" }
  local kind = WI.kindOf(class, subclass)
  local subword = WI.SUBCLASS[tonumber(class) or -1]
  subword = subword and subword[tonumber(subclass) or -1] or nil
  local slot = WI.SLOT[tonumber(f.slot) or 0]
  local classes = isTable(rec.classes) and rec.classes or nil
  local only = nil
  if classes and #classes > 0 and #classes < 9 then
    local R = NS.Rules
    local names = {}
    for _, c in ipairs(classes) do
      local x = isTable(R) and isTable(R.CLASSES) and R.CLASSES[c] or nil
      names[#names + 1] = x and x.name or ("class " .. tostring(c))
    end
    only = concat(names, ", ")
  end
  local from = WI.comesFrom(f)
  local done = not busy(f)
  -- the sub line: quality, kind and slot, level, classes, where it comes from
  if isTable(f.seen) and not class then
    -- seen in WoW Forever in a profession window, no record in the client (the part's seenItem, mark F): what is
    -- known, the name and the craft; the rest of the record "no data yet"
    m.sub = #from > 0 and concat(from, ", ") or nil
    m.lead = "Quality, kind and level: " .. W().noData() .. "."
  elseif f.name then
    local s = { WI.QUALITY[q or -1] or nil }
    s[#s + 1] = ((subword or WI.CLASS[tonumber(class) or -1] or "item"):lower()) .. ((gear and slot) and (", " .. slot:lower()) or "")
    if (tonumber(f.reqLevel) or 0) > 1 then s[#s + 1] = "needs level " .. f.reqLevel end
    if only then s[#s + 1] = only:lower() .. " only" end
    if #from > 0 then s[#s + 1] = concat(from, ", ") elseif done then s[#s + 1] = "no known source" end
    m.sub = concat(s, " \194\183 ")
  else
    m.lead = why.basic == "this item is not in the data" and "This item is not in the data."
      or "Item information is unavailable."
  end
  -- the fact line (only what applies, as the prototype): one line per source counted
  local D = WI.droppers(f)
  local V = WI.vendors(f.soldBy)
  local line = {}
  local full = opts.full and NS.HubDrops ~= nil
  if not full and #D > 0 then line[#line + 1] = { "Drops from", plural(#D, "source") } end
  if not full and V and #V > 0 then line[#line + 1] = { "Sold by", plural(#V, "vendor") } end
  if isTable(f.rewardOf) and #f.rewardOf > 0 then
    local seen, n = {}, 0
    for _, r in ipairs(f.rewardOf) do if not seen[r.quest] then seen[r.quest] = true n = n + 1 end end
    line[#line + 1] = { "Quest reward", plural(n, "quest") }
  end
  -- (M1-189) a material's full page lists its recipes in the facts column, not in the fact line or a block
  local direct = full and not WI.isGear(class)
  if not direct and isTable(f.madeBy) and #f.madeBy > 0 then
    local seen, names = {}, {}
    for _, r in ipairs(f.madeBy) do
      local n = r.skillName or (r.skill and ("skill " .. r.skill))
      if n and not seen[n] then seen[n] = true names[#names + 1] = n end
    end
    line[#line + 1] = { "Made by", #names > 0 and concat(names, ", ") or nil }
  end
  if not direct and isTable(f.usedIn) and #f.usedIn > 0 then line[#line + 1] = { "Used in", plural(#f.usedIn, "recipe") } end
  if #line > 0 then m.facts = { line } end
  local effects = procEffects(id)
  for i, effect in ipairs(effects) do
    local label = #effects == 1 and "Effect" or W().spellName(effect.spell) or ("Effect " .. i)
    m.facts = m.facts or {}
    m.facts[#m.facts + 1] = { { label, effect.text } }
  end

  local S = m.sections
  local gathering = wait.droppedBy or wait.soldBy or wait.madeBy or wait.usedIn or wait.quests
  if full then
    local places, moved, gather
    if direct and not opts.busy then places, moved, gather = WI.placeFacts(f) end
    local src = bookSources(places or f, opts.busy)
    if places and src.acquisition then
      catchTable(src)
      src.acquisition.also = #moved > 0 and { title = "Also found in", rows = WI.alsoFound(moved), cap = WI.USES.alsoCap } or nil
      -- every source it has is a container listed under "Also found in": the page draws no empty sources table
      -- over it (it would say there is no known source right above the known one)
      src.acquisition.alsoOnly = (#moved > 0 and #src.rows == 0 and not src.loading) or nil
      if src.acquisition.alsoOnly then src.empty = nil end
    end
    -- (M1-192) a gathered material: its nodes by zone, above the other sources
    if gather then
      gather.turnIn = nil                                -- (beside M1-191) set again by WI.withQuests at every build
      S[#S + 1] = gatherSection(gather)
    end
    -- (M1-204 review) the source this visit arrived from (a drop row's own creature or chest): WikiPage opens on it
    if src.acquisition then src.acquisition.from = opts.from end
    S[#S+1] = src
  end
  if gear then
    -- Direct sources, uses and set membership.
    local G = WI.howGroups(f, full)
    if #G > 0 then
      S[#S + 1] = { title = "How to get it", kind = "list", columns = WI.HOW_COLUMNS, groups = G, link = rowLink,
        itemOf = function(r) return r.item end,
        expandText = function(t) return "show all " .. W().num(t) .. " sources" end, loading = gathering or nil }
    elseif not full and gathering then
      S[#S + 1] = listBlock("How to get it", nil, true, WI.HOW_COLUMNS)
    elseif not full then
      S[#S + 1] = listBlock("How to get it", nil, false, WI.HOW_COLUMNS, nil,
        { empty = f.name and (nd() .. ". The database holds no drop, vendor, quest or recipe for this item.") or nil })
    end
    if isTable(f.usedIn) and #f.usedIn > 0 then
      S[#S + 1] = { title = "Used in", kind = "list", columns = WI.CRAFT_COLUMNS, groups = bySkill(usedOf(f.usedIn), "Used in"),
        link = craftLink, itemOf = function(r) return r.usedFor and r.item or nil end }
    end
    setBlocks(S, rec, id)
    containsBlocks(S, f, rec, picks)
  else
    -- the trade good's page (items.js goodPage, items_2.png): Where it drops, Sold by, Made and used, Quests,
    -- what opening it gives. Each only when it has lines (Where it drops: when the World part is there)
    if not full and wait.droppedBy and #D == 0 then
      S[#S + 1] = listBlock("Where it drops", nil, true, WI.DROP_COLUMNS)
    elseif not full and #D > 0 then
      S[#S + 1] = listBlock("Where it drops", D, false, WI.DROP_COLUMNS, srcLink,
        { limit = 20, itemOf = function(r) return r.holder == "item" and r.id or nil end,
          expandText = function(t) return "show all " .. W().num(t) .. " sources" end })
    end
    if not full and V and #V > 0 then
      S[#S + 1] = listBlock("Sold by", V, false, WI.SOLD_COLUMNS, vendorLink,
        { limit = 15, expandText = function(t) return "show all " .. W().num(t) .. " vendors" end })
    elseif not full and wait.soldBy then
      S[#S + 1] = listBlock("Sold by", nil, true, WI.SOLD_COLUMNS)
    end
    local G = {}
    if not direct and isTable(f.madeBy) and #f.madeBy > 0 then
      local skills, seen = {}, {}
      for _, r in ipairs(f.madeBy) do
        local n = r.skillName or (r.skill and ("skill " .. r.skill)) or "a craft"
        if not seen[n] then seen[n] = true skills[#skills + 1] = n end
      end
      G[#G + 1] = { title = "Made by " .. concat(skills, ", "), rows = f.madeBy, limit = #f.madeBy }
    end
    for _, g in ipairs(direct and EMPTY or bySkill(usedOf(f.usedIn), "Used in")) do G[#G + 1] = g end
    if #G > 0 then
      S[#S + 1] = { title = "Made and used", kind = "list", columns = WI.CRAFT_COLUMNS, groups = G, link = craftLink,
        itemOf = function(r) return r.usedFor and r.item or nil end }
    elseif not direct and (wait.madeBy or wait.usedIn) then
      S[#S + 1] = listBlock("Made and used", nil, true, WI.CRAFT_COLUMNS)
    end
    local Q = WI.questLines(f.quests)
    if wait.quests and #Q == 0 then
      S[#S + 1] = listBlock("Quests", nil, true, WI.QUEST_COLUMNS)
    elseif #Q > 0 then
      S[#S + 1] = listBlock("Quests", Q, false, WI.QUEST_COLUMNS, questLink,
        { limit = 15,
          expandText = function(t) return "show all " .. W().num(t) .. " quests" end })
    elseif tonumber(class) == 12 then
      S[#S + 1] = { title = "Quests", kind = "facts", facts = { { { "A quest item for", nil } } } }
    end
    containsBlocks(S, f, rec, picks)
  end

  -- The native tooltip and unit prices come first, then direct facts and restrictions.
  local item = { { "Kind", kind } }
  if gear then item[#item + 1] = { "Slot", slot } end
  item[#item + 1] = { "Quality", WI.QUALITY[q or -1] }
  item[#item + 1] = { "Item level", f.itemLevel }
  item[#item + 1] = { "Binds", WI.BIND[tonumber(f.bonding) or -1] }
  -- the carry or equip limit, the prototype's tooltip line after Binds ("Unique-Equipped: Arena Master (1)"); no row
  -- for an item with none or without the Compendium part (items.js: the line only when the item has a limit)
  local WDl = NS.WikiData
  local lim = id and isTable(WDl) and isFn(WDl.itemLimit) and WDl.itemLimit(id) or nil
  if lim then item[#item + 1] = { lim.label, lim.value } end
  if gear and tonumber(f.durability) then
    local d = W().num(f.durability)
    item[#item + 1] = { "Durability", d .. " / " .. d }
  end
  local sid = tonumber(rec.set)
  if sid and sid ~= 0 then
    local I = part("Items")
    local set
    if I and isFn(I.set) then local ok, v = pcall(I.set, sid) set = ok and isTable(v) and v or nil end
    item[#item + 1] = { "Set", set and set.name or nil }
  end
  local t = f.teaches
  if isTable(t) then
    if t.item then
      item[#item + 1] = { label = "Teaches", value = t.itemName or ("item " .. t.item), link = { kind = "item", id = t.item } }
    else
      item[#item + 1] = { "Teaches", t.name or W().spellName(t.spell) or ("spell " .. tostring(t.spell)) }
    end
  end
  -- "any" only where the record says so (no class list; a required level of 0 or 1); a missing record or level is
  -- no data yet, never an invented "any" (M1-224)
  local lv = tonumber(f.reqLevel)
  local who = { { "Class", only and (only .. " only") or ((f.name and hasRecord) and "any" or nil) },
    { "Level", lv and (lv > 1 and (lv .. " and up") or (f.name and "any" or nil)) or nil } }
  -- A missing equip level on an upgrade is not its quest level.
  if sid and sid~=0 and lv==0 then who[2]={"Req","Not listed"} end
  -- a faction the Compendium part leaves out is named nowhere (hidden("faction", id); its items are left out with it)
  local requirement = reputation(f)
  if requirement then who[#who + 1] = { "Reputation", requirement } end
  local caption = class == 4 and subclass == 0 and slot or kind or m.tag or "Item"
  if class == 2 and subclass == 10 and slot == "Two-hand" then caption = "Two-handed staff" end
  m.infobox = { tooltip = id and { item = id, kind = caption, icon = f.icon, variant = opts.variant } or nil,
    groups = { { title = "Trade & value", rows = tradeRows(f) }, { title = "Item", rows = item },
      { title = "Who can use it", rows = who } } }
  if direct and not opts.busy then m.recipesWanted, m.usesShown, m.recipeGroups = WI.directGroups(m.infobox.groups, f) end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The page kinds
---------------------------------------------------------------------------------------------------------------

local function workOf(f)
  return {
    -- busy only while WikiData still holds a job (a page it dropped or reset is never waited on forever: review)
    step = function()
      local WD = WDx()
      if not WD then return false end
      WD.step()
      return not (f.ready or f.cancelled or f.dropped) and (not isFn(WD.busy) or WD.busy() == true)
    end,
    done = function() return f.ready or f.cancelled or f.dropped end,
    cancel = function() local WD = WDx() if WD and isFn(WD.cancel) then WD.cancel(f) end end,
    facts = f,
  }
end

function WI.record(id)
  local I = part("Items")
  if not (I and isFn(I.item)) then return nil end
  local ok, r = pcall(I.item, id)
  return ok and isTable(r) and r or nil
end

function WI.name(id)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  local s = isTable(t) and t[id] or nil
  if type(s) == "string" then
    local n = s:match("^%[%d+'")
    if n then
      local len = tonumber(s:match("^%[(%d+)'"))
      return len and sub(s, #n + 1, #n + len) or nil
    end
  end
  return nil
end

function WI.build(id, variant, ctx)
  id = tonumber(id)
  if id and W().hidden("item", id) then
    return { title = WI.name(id) or ("Item " .. tostring(id)), tag = "Item", lead = W().HIDDEN }
  end
  local WD = WDx()
  if not (WD and isFn(WD.item)) or not id then
    return WI.model({ id = id, why = { basic = "the page facts (WikiData.lua) are not loaded" }, wait = {} }, nil)
  end
  local f = WD.item(id)
  if not f then return WI.model({ id = id, why = { basic = "no id" }, wait = {} }, nil) end
  local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
  if not f.ready then W().wait(workOf(f)) end
  local from = isTable(ctx) and isTable(ctx.bookmark) and isTable(ctx.bookmark.source) and ctx.bookmark.source or nil
  local m = WI.model(f, WI.record(id), { picks = picks, variant = variant, full = ctx and ctx.full, busy = not f.ready,
    from = from })
  -- (M1-189) the recipes' own facts, once the item's are read and its sources are placed (one work a page at a time)
  if m.recipesWanted and not W().work() then W().wait(recipesWork()) end
  if isTable(ctx) and ctx.full then
    usesShown = m.usesShown == true
    if usesShown then
      usesHeld = true
      local PD = PDx()
      if PD and isTable(PD.showing) then PD.showing.item = usesOpen end
    end
  end
  return WI.withQuests(m, f, { picks = picks, full = ctx and ctx.full })
end

---------------------------------------------------------------------------------------------------------------
-- M1-191: an item's quests in the Book's right column (items-a-quest.png; items-brief.md "Quest items").
-- One entry a quest in each group its roles put it in: Required for (an objective, or an item the quest needs),
-- Starts a quest, Provided for (handed over when the quest is taken), Reward from, Reward choice from.
--   WI.questBox(facts, env [, picks]) -> { groups = { { title, entries | rows } }, turnIn = { ... } | nil }
--     an entry: { quest, name (Model.taggedName), link, right ("× 5 ›" | "Level 18"), count, lines = { text },
--                 bodyLines (how many of the first lines are body text: the hand-in's sentence), more,
--                 turn = the hand-in's spot when a zone map can show it }
--   WI.withQuests(model, facts, opts) -> model   the Book's item page: the groups after "Trade & value", no
--     second copy among the sources, and the hand-in the player asked to see handed to the sources' map
-- A quest hidden from this character (Wiki.hidden: not in the game yet, left out of Forever) is in no group, no
-- count and no link; the game beats the mark, as everywhere. A count is the game's record for THIS item
-- (WikiQuest.itemCount), never the record of the objective that shares its place. A quest of the other faction
-- is named with its side, as the search names it. Kept per facts list until the character's state moves.
---------------------------------------------------------------------------------------------------------------

WI.QUEST_GROUPS = {
  { title = "Required for", detail = true, roles = { objective = true, need = true } },
  { title = "Starts a quest", roles = { starts = true } },
  { title = "Provided for", roles = { given = true } },
  { title = "Reward from", roles = { reward = true } },
  { title = "Reward choice from", roles = { choice = true } },
}
WI.TIMES = "\195\151"                                   -- WikiPage.GLYPHS.times: "x" where the font lacks it
WI.OPENS = "\226\128\186"                               -- after a count ("× 5 ›"): the entry opens its quest
WI.TURN_IN_SHOW, WI.TURN_IN_HIDE = "Show turn-in on map \226\128\186", "Hide turn-in on map \226\128\186"
WI.QUESTS_LOADING, WI.QUESTS_MISSING = "gathering...", "Unavailable"
local QUEST_SIDE = { A = "Alliance", H = "Horde" }
local DOT = " \194\183 "

local function questRecord(id, side)
  local D = NS.DB
  if not (isTable(D) and isFn(D.quest)) then return nil end
  local ok, q = pcall(D.quest, id, side)
  if ok and isTable(q) then return q end
  ok, q = pcall(D.quest, id, side == "H" and "A" or "H")
  return ok and isTable(q) and q or nil
end

-- Where a quest is handed in: who takes it, the place in words, and its spot when a zone's map can show it. A spot
-- inside a dungeon is named and never mapped (an instance's coordinates are not its painted floor's).
--
-- (review of M1-191) A quest's record lists the takers of BOTH factions (quest 79358 is the Alliance's; its list
-- holds a Horde taker in Freewind Post and the Alliance's in Arathi). The line is written for ONE side: the
-- character's when the quest is open to it, else the quest's own (the entry then says "Alliance" or "Horde"); with
-- neither known, every taker counts. A creature friendly to the other side only is never the taker named, counted
-- among the "others" or mapped. Of the takers left: the first with a spot, else the first; the rest are a count
-- (", or 1 other"). When the record names no taker for that side at all, the one it has is named WITH its side and
-- is not mapped (three quests of Ketharas for a Horde character).
local function takerSide(p, side)
  local D = NS.DB
  if p.kind ~= "npc" or not (isTable(D) and isFn(D.npc)) then return nil end
  local ok, r = pcall(D.npc, p.id, side)
  local s = ok and isTable(r) and r.side or nil
  return (s == "A" or s == "H") and s or nil            -- both sides, or not on record: nobody is ruled out
end
local function takers(P, q, env)
  local want = (q.side == "A" or q.side == "H") and q.side or ((env.side == "A" or env.side == "H") and env.side) or nil
  if not want then return P end
  local out = {}
  for _, p in ipairs(P) do
    local s = takerSide(p, env.side)
    if s == nil or s == want then out[#out + 1] = p end
  end
  if #out > 0 then return out end
  return P, true
end
local function turnIn(q, env)
  local WQ = NS.WikiQuest
  if not (isTable(WQ) and isFn(WQ.people)) then return nil end
  local ok, all = pcall(WQ.people, q.ends, env, nil, { "npc", "object" })
  if not ok or not isTable(all) or #all == 0 then return nil end
  local P, otherSide = takers(all, q, env)
  local who = P[1]
  for _, p in ipairs(P) do if p.spot then who = p break end end
  if otherSide then otherSide = QUEST_SIDE[takerSide(who, env.side) or ""] end
  local t = { name = who.name, kind = who.kind, id = who.id, others = #P - 1, otherSide = otherSide }
  local s, M, D = who.spot, NS.Model, NS.DB
  if isTable(s) then
    local zone = type(s.zone) == "string" and not s.zone:find("^map %d+$") and s.zone or nil
    local instance = isTable(M) and isFn(M.dungeonMaps) and M.dungeonMaps()[s.map] or nil
    local hub
    if not instance and isTable(D) and isFn(D.hubName) then
      local okH, h = pcall(D.hubName, s.map, s.x, s.y)
      if okH and type(h) == "string" and h ~= "" then hub = h end
    end
    t.place, t.zone = hub or zone, zone
    if zone and not instance and not otherSide and tonumber(s.x) and tonumber(s.y) then t.map, t.x, t.y = s.map, s.x, s.y end
  end
  local text = "Turn in " .. (who.kind == "object" and "at " or "to ") .. tostring(who.name)
  if otherSide then text = text .. " (" .. otherSide .. ")" end
  if t.place then text = text .. " in " .. t.place end
  -- the place is the named taker's own, so the count of the others comes after it
  if t.others > 0 then text = text .. ", or " .. plural(t.others, "other") end
  t.text = text .. "."
  return t
end

local function questEntry(row, item, env, detail)
  local id = row.quest
  local q = questRecord(id, env.side)
  local M, name = NS.Model, nil
  if isTable(M) and isFn(M.taggedName) then
    local ok, n = pcall(M.taggedName, id, env)
    if ok and type(n) == "string" then name = n end
  end
  local e = { quest = id, name = name or row.name or ("quest " .. tostring(id)), link = { kind = "quest", id = id },
    level = q and q.level or row.level }
  local words = {}
  local level = tonumber(e.level)
  if level and level > 0 then words[#words + 1] = "Level " .. level end
  -- the other faction's quest says so (the search's rule: SearchView.questRow)
  local other = q and q.side and q.side ~= (env.side == "H" and "H" or "A") and QUEST_SIDE[q.side] or nil
  if not detail then
    if other then words[#words + 1] = other end
    e.right = #words > 0 and concat(words, DOT) or nil
    return e
  end
  local need = q and tonumber(q.minLevel) or nil
  if need and need > 0 then words[#words + 1] = "Requires level " .. need end
  if other then words[#words + 1] = other end
  local WQ = NS.WikiQuest
  e.count = item and isTable(WQ) and isFn(WQ.itemCount) and WQ.itemCount(id, item) or nil
  e.right = e.count and (WI.TIMES .. " " .. e.count .. " " .. WI.OPENS) or nil
  e.lines = {}
  local t = q and turnIn(q, env) or nil
  if t then
    e.lines[1], e.bodyLines = t.text, 1                  -- the sentence is body text; the levels under it are small
    e.taker = t                                          -- who the sentence names (kind, id, others, otherSide)
    if t.map then
      t.quest, t.title = id, e.name
      e.turn = t
    end
  end
  if #words > 0 then e.lines[#e.lines + 1] = concat(words, DOT) end
  return e
end

local questBoxes = setmetatable({}, { __mode = "k" })
local function questGroups(f, env)
  local list = f.quests
  local ver
  if isFn(NS.envVersion) then
    local ok, v = pcall(NS.envVersion)
    if ok then ver = v end
  end
  local hit = questBoxes[list]
  if hit and ver ~= nil and hit.n == #list and hit.env == env and hit.ver == ver and hit.item == f.id then
    return hit.groups
  end
  local groups, Wk = {}, W()
  for _, def in ipairs(WI.QUEST_GROUPS) do
    local entries, seen = {}, {}
    for _, r in ipairs(list) do
      local id = isTable(r) and tonumber(r.quest) or nil
      if id and def.roles[r.role] and not seen[id] and not Wk.hidden("quest", id, env) then
        seen[id] = true
        entries[#entries + 1] = questEntry(r, f.id, env, def.detail)
      end
    end
    if #entries > 0 then
      table.sort(entries, function(a, b)
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la < lb end
        return a.quest < b.quest
      end)
      groups[#groups + 1] = { title = def.title, entries = entries, rows = EMPTY }
    end
  end
  questBoxes[list] = { n = #list, env = env, ver = ver, item = f.id, groups = groups }
  return groups
end

function WI.questBox(f, env, picks)
  local out = { groups = {} }
  if not isTable(f) then return out end
  env = isTable(env) and env or EMPTY
  if not isTable(f.quests) then
    -- still being read, or no quest data to read: said, never shown as "no quests"
    local waiting = isTable(f.wait) and f.wait.quests
    if waiting or (isTable(f.why) and f.why.quests) then
      out.groups[1] = { title = "Quests", rows = { { "Related quests", waiting and WI.QUESTS_LOADING or WI.QUESTS_MISSING } } }
    end
    return out
  end
  local groups = questGroups(f, env)
  if #groups == 0 and tonumber(f.class) == 12 then
    -- a quest item with no quest on record: a known empty list
    out.groups[1] = { title = "Required for", rows = { { "Quest", WI.NONE } } }
    return out
  end
  local shown = isTable(picks) and tonumber(picks.turnIn) or nil
  for i, g in ipairs(groups) do
    out.groups[i] = g
    for _, e in ipairs(g.entries) do
      local t = e.turn
      if t then
        local on = shown == e.quest and not out.turnIn
        e.more = { text = on and WI.TURN_IN_HIDE or WI.TURN_IN_SHOW, name = "turnIn", key = (not on) and e.quest or false,
          active = on or nil }
        if on then out.turnIn = t end
      end
    end
  end
  return out
end

function WI.withQuests(m, f, opts)
  opts = isTable(opts) and opts or EMPTY
  if not (isTable(m) and isTable(m.infobox) and isTable(m.sections) and isTable(f) and opts.full and NS.HubDrops ~= nil) then
    return m
  end
  local env = opts.env
  if not isTable(env) and isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then env = e end
  end
  local box = WI.questBox(f, env, opts.picks)
  -- the quests are told once, at the right: the sources' column keeps no list of them
  local S = m.sections
  for i = #S, 1, -1 do
    local s = S[i]
    if s.title == "Quests" then
      table.remove(S, i)
    elseif s.title == "How to get it" and isTable(s.groups) then
      for j = #s.groups, 1, -1 do if s.groups[j].title == "Quests" then table.remove(s.groups, j) end end
      if #s.groups == 0 then table.remove(S, i) end
    end
  end
  -- (M1-189) the pictures' order: Trade & value, the recipes' groups (Made with, Ingredients, Used in), the quests
  local after = 1 + (tonumber(m.recipeGroups) or 0)
  for i, g in ipairs(box.groups) do table.insert(m.infobox.groups, after + i, g) end
  -- the sources' list is kept over repaints: the hand-in asked for is set, or cleared, at every build
  -- (M1-192) a gathered material's first table is "Where to gather": it carries the hand-in while it has the map,
  -- the sources' table under it while that one has
  local first = S[1]
  if first and isTable(first.gather) then
    first.gather.turnIn = box.turnIn
    first = S[2]
  end
  local a = first and first.acquisition
  if isTable(a) then a.turnIn = box.turnIn end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every item by name, with its kind, level and item level, read in slices without
-- decoding a record (the packed record's first fields: name, the description skipped, quality, class, subclass,
-- slot, item level, required level)
---------------------------------------------------------------------------------------------------------------

local L = { rows = {}, ready = false }
WI.listState = L

local B_TILDE, B_QUOTE, B_COMMA, B_LBRACK = byte("~"), byte("'"), byte(","), byte("[")
-- the first n fields: numbers kept, the first string kept, other strings skipped (no copy made)
local function fields(s, n, out)
  if byte(s, 1) ~= B_LBRACK then return nil end
  local pos = 2
  for i = 1, n do
    local c = byte(s, pos)
    if c == B_TILDE then
      out[i] = nil
      pos = pos + 1
    else
      local a, b = find(s, "^[%-%d%.eE+]+", pos)
      if not a then return out end
      if byte(s, b + 1) == B_QUOTE then
        local len = tonumber(sub(s, a, b))
        out[i] = (i == 1) and sub(s, b + 2, b + 1 + len) or true
        pos = b + 2 + len
      else
        out[i] = tonumber(sub(s, a, b))
        pos = b + 1
      end
    end
    if byte(s, pos) ~= B_COMMA then return out end
    pos = pos + 1
  end
  return out
end
WI.fields = fields

function WI.resetList()
  L.rows, L.ready, L.cursor, L.missing, L.sorting = {}, false, nil, nil, nil
  L.data, L.items, L.world, L.crafts, L.compendium = nil, nil, nil, nil, nil
end

-- Also check when returning to an already complete directory: optional
-- parts can arrive while a different page is showing.
local function listData()
  local k = KDB()
  local items, world, crafts, compendium = part("Items"), part("World"), part("Crafts"), part("Compendium")
  local data = items and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  if data ~= L.data or items ~= L.items or world ~= L.world or crafts ~= L.crafts or compendium ~= L.compendium then
    WI.resetList()
    L.data, L.items, L.world, L.crafts, L.compendium = data, items, world, crafts, compendium
  end
  return data
end

function WI.listStep()
  local t = listData()
  if L.ready then return false end
  if not isTable(t) then L.ready, L.missing = true, true return false end
  if L.sorting then
    if L.sorting() then return true end
    L.sorting, L.ready = nil, true
    return false
  end
  local buf, wd = {}, WDx()
  for i = 1, WI.LIST_SLICE do
    local id, s = next(t, L.cursor)
    L.cursor = id
    if not id then
      L.sorting = W().sliceSort(L.rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.item < b.item
      end)
      break
    end
    if not W().hidden("item", id) then
      for j = 1, 8 do buf[j] = nil end
      if type(s) == "string" then fields(s, 8, buf) end
      local row = { item = id, name = type(buf[1]) == "string" and buf[1] or "Item " .. id,
        quality = buf[3], class = buf[4], subclass = buf[5], slot = WI.SLOT[buf[6]],
        itemLevel = buf[7], reqLevel = buf[8] }
      if wd and wd.itemAcquisition then
        row.acquisition, row.targetKind, row.targetID = wd.itemAcquisition(id)
      end
      L.rows[#L.rows + 1] = row
    end
  end
  return true
end
function WI.list() return L end

-- The list is let go a while after the player leaves it (should-fix 6: it kept about 7 MB for the session): a page
-- other than the list shown WI.LIST_KEEP seconds after leaving it frees the rows; coming back reads them again.
WI.LIST_KEEP = 30
function WI.listLeft(now)
  local Wk = W()
  local function free()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if c and c.kind == "items" then return end
    WI.resetList()
  end
  if now or not isFn(NS.after) then free() else NS.after(WI.LIST_KEEP, free) end
end
local listShown = false
local function onWiki(why)
  if why ~= "page" then return end
  if currentSources and currentSources.visit ~= W().visit() then currentSources = nil end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and c.kind == "items" or false
  if listShown and not here and (#L.rows > 0 or L.cursor) then WI.listLeft() end
  listShown = here
  -- (M1-189) the item pages were left after one of them listed recipes: one leave, told once
  if usesHeld and not (c and c.kind == "item") then
    usesHeld, usesShown = false, false
    WI.usesLeft()
  end
end

WI.LIST_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 165, flex = 1,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "item", title = "ID", width = 68, align = "RIGHT", drop = 2 },
  { key = "kind", title = "Kind", min = 142, flex = 0.6, value = function(r) return WI.kindOf(r.class, r.subclass) end },
  { key = "slot", title = "Slot", width = 105, drop = 1 },
  { key = "acquisition", title = "Example source", kind = "link", min = 155, flex = 0.9 },
  { key = "reqLevel", title = "Req.", kind = "number", width = 58, align = "RIGHT",
    text = function(r) return r.reqLevel == 0 and "None" or r.reqLevel end },
  { key = "itemLevel", title = "Item level", kind = "number", width = 88, align = "RIGHT" },
}

function WI.listModel()
  local Wk = W()
  local finder = L.data and isFn(L.items.item) and isFn(L.items.itemIds)
    and NS.GearSources and isFn(NS.GearSources.start) and Wk.registered("gear")
  return {
    title = "Items and gear",
    sections = { { kind = "list", key = "items", title = finder and "All items" or nil,
      headLink = finder and { text = "Gear Finder", kind = "gear" } or nil,
      -- The in-place merge can temporarily duplicate a row between slices.
      rows = L.ready and L.rows or EMPTY, columns = WI.LIST_COLUMNS, loading = not L.ready or nil,
      empty = L.missing and "Item information is unavailable." or "No visible items.",
      link = function(r, key)
        if key == "acquisition" then
          if r.targetKind then return { kind = r.targetKind, id = r.targetID } end
          return nil
        end
        return { kind = "item", id = r.item, quality = r.quality }
      end,
      itemOf = function(r) return r.item end } },
  }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("item", { section = "items", title = function(id) return WI.name(tonumber(id)) end,
    build = function(id, variant, ctx) return WI.build(id, variant, ctx) end })
  if not WI.listening and isFn(Wk.listen) then WI.listening = true Wk.listen(onWiki) end
  Wk.register("gear", { section = "items", title = "Gear Finder", build = WI.gearModel })
  Wk.register("items", { build = function()
    listData()
    if not L.ready then Wk.wait({ step = WI.listStep, done = function() return L.ready end }) end
    return WI.listModel()
  end })
  return true
end
WI.register = register


-- Gear Finder (M1-193). The query lives beside the existing item readers so the
-- stand-alone wiki and the hub use exactly the same code. See notes/gear-sources.md.
local G = { SLICE = 4096, MS = 3 }
NS.GearSources = G
G.slots = { "Head", "Neck", "Shoulders", "Back", "Chest", "Wrists", "Hands", "Waist", "Legs", "Feet",
  "Finger", "Trinket", "Main hand", "One-hand", "Two-hand", "Off hand", "Ranged", "Shirt", "Tabard" }

local function slotOf(it)
  if not WI.isGear(it.class) then return end
  local s = it.slot
  if s == 18 or s == 24 or s == 27 then return end
  if s == 23 then return "Off hand" end
  if s == 25 or s == 28 then return "Ranged" end
  return WI.SLOT[s]
end

-- Short labels from ItemSubClass. The inventory type distinguishes the hands.
local weapon = { [0]="Axe", "Axe", "Bow", "Gun", "Mace", "Mace", "Polearm", "Sword", "Sword", "Warglaives",
  "Staff", [13]="Fist Weapon", [15]="Dagger", [16]="Thrown", [17]="Spear", [18]="Crossbow", [19]="Wand",
  [20]="Fishing Pole" }
local armour = { [5]="Cosmetic", [6]="Shield", [7]="Libram", [8]="Idol", [9]="Totem" }
local accessory = { [2]="Necklace", [4]="Shirt", [11]="Ring", [12]="Trinket", [19]="Tabard", [23]="Off-hand item" }
local function typeOf(it)
  if it.class == 2 then return weapon[it.subclass] or "Other" end
  return armour[it.subclass] or accessory[it.slot] or WI.SUBCLASS[4][it.subclass] or "Other"
end

-- Also used by the crafted-only join, which has no source-job record.
G.slotOf,G.typeOf=slotOf,typeOf

-- Client SkillLine and matching proficiency spells. Check the actual race row,
-- not the class page's union of starting skills across all races.
local weaponSkill = { [0]=44, 172, 45, 46, 54, 160, 229, 43, 55, [10]=136, [13]=473, [15]=173,
  [16]=176, [18]=226, [19]=228 }
local armourSkill = { 415, 414, 413, 293, [6]=433 }
local learned = { [44]=196, [172]=197, [45]=264, [46]=266, [54]=198, [160]=199, [229]=200,
  [43]=201, [55]=202, [136]=227, [473]=15590, [173]=1180, [176]=2567, [226]=5011, [228]=5009,
  [413]=8737, [293]=750, [118]=674 }
local relicClass = { [7]=2, [8]=11, [9]=7 }

local function permits(ids, id)
  if ids == nil then return true end
  if not id or not isTable(ids) then return nil end
  for _, v in ipairs(ids) do if v == id then return true end end
  return false
end

local function knows(env, spell)
  if spell and isFn(env.spell) then
    local ok, known = pcall(env.spell, spell)
    if ok and type(known) == "boolean" then return known end
  end
end

local function character(env)
  local class = env.classId or NS.Rules.classIndex(env)
  local ri = NS.Rules.raceIndex(env)
  local race = env.raceId or (ri == 9 and 95 or ri == 10 and 96 or ri)
  local skills, c = {}, part("Compendium")
  local rows = c and isFn(c.classSkills) and c.classSkills() or nil
  local function proficiency(id)
    if not id or not class then return nil end
    local allowed, start, possible
    for _, s in ipairs(rows or EMPTY) do
      if s.skill == id then
        possible = true
        if permits(s.classes, class) then
          local match = permits(s.races, race)
          if match == nil then return nil end
          if match and (not s.min_level or (env.level and env.level >= s.min_level)) then
            allowed = true
            if s.start == 1 then start = true end
          elseif match and not env.level then return nil end
        end
      end
    end
    if possible and not allowed then return false end
    local rank = env.skill and env.skill[id]
    if rank ~= nil then return rank > 0 end
    if start then return true end
    return knows(env, learned[id])
  end
  local function trained(id)
    if not id then return nil end
    if skills[id] == nil then
      local known = proficiency(id)
      if known == nil then skills[id] = "unknown" else skills[id] = known end
    end
    if skills[id] ~= "unknown" then return skills[id] end
  end
  local k = KDB()
  local boundaries = k and isFn(k.reference) and k.reference().boundaries or EMPTY
  return function(it)
    local unknown, failed
    local function need(value, why)
      if value == false then failed = failed or why
      elseif value ~= true then unknown = unknown or why end
    end
    local level = it.required_level
    need(level and (level == 0 or env.level and env.level >= level), "level")
    need(permits(it.classes, class), "class")
    need(permits(it.races, race), "race")
    if it.slot == 28 then
      local only = relicClass[it.subclass]
      need(only and class and class == only, "relic")
    elseif it.class == 2 then
      if it.subclass ~= 20 then need(trained(weaponSkill[it.subclass]), "proficiency") end
      if it.slot == 22 then need(trained(118), "dualWield") end
    elseif it.class == 4 and it.subclass ~= 0 and it.subclass ~= 5 then
      need(trained(armourSkill[it.subclass]), "proficiency")
    end
    if it.skill then
      local have = env.skill and env.skill[it.skill]
      if not have and env.skill and env.skillAll == true then have = 0 end
      need(have and have >= max(1, it.skill_rank or 1), "skill")
    end
    if it.required_spell then need(knows(env, it.required_spell), "spell") end
    if it.rep_faction or it.rep_standing then
      local threshold = it.rep_standing and boundaries[it.rep_standing + 1]
      if threshold and isFn(env.repNote) then pcall(env.repNote, it.rep_faction, threshold) end
      local rep = env.rep and env.rep[it.rep_faction]
      need(threshold and rep and rep >= threshold, "standing")
    end
    if failed then return "no", failed end
    if unknown then return "unknown", unknown end
    return "yes"
  end
end

function G.wear(it, env) return character(env or {})(it) end

local function zoneKey(value)
  if not value or value == "" then return nil end
  local map = tonumber(value)
  if not map then return value end
  return NS.Model.dungeonMaps()[map] or ("m" .. map)
end

function G.quick(p, env)
  local zone = zoneKey(p.zone) or zoneKey(env.map)
  if not zone then return nil, "zone" end
  return { source = "Quest", zone = zone, wearable = true, questLevel = true }
end

local function fold(text)
  return NS.Names.fold(text) or ""
end

local function addZone(cat, z)
  if z and z.name and z.key and not NS.WikiPlaceData.hidden(z.key) then
    cat.zones[z.key] = z.name
    return z.key, z.name
  end
end

local function rewardZone(cat, qid, both)
  local env, Q = cat.env, cat.Q
  local q = Q.quest(qid, env.side)
  if not q or (not both and q.side and q.side ~= "AH" and env.side and q.side ~= env.side) then return end
  if W().hidden("quest", qid, env) then return end
  return q, addZone(cat, NS.Model.dungeonOf(qid, env) or NS.WikiQuest.zoneOf(q, env))
end

local function questSource(cat, qid, role)
  local env = cat.env
  local q, key, zone = rewardZone(cat, qid)
  if not q then return end
  local name = NS.Model.taggedName(qid, env)
  if cat.native then
    return { kind = "Quest", holder = "quest", id = qid, name = name, role = role,
      minLevel = q.minLevel, level = q.level, zone = key, zoneName = zone }
  end
  local giver = {}
  for _, id in ipairs(q.starts and q.starts.npc or EMPTY) do
    if not WDx().hidden("creature", id) then giver[#giver + 1] = WDx().creatureName(id) end
  end
  local npc = concat(giver, ", ")
  local unreleased = NS.Model.notInGameNote(qid, env) ~= nil
  return { kind = "Quest", holder = "quest", id = qid, name = name, role = role, minLevel = q.minLevel,
    level = q.level, zone = key, zoneName = zone, npc = npc, state = unreleased and "unreleased" or NS.Rules.state(q, env),
    unreleased = unreleased, text = fold(name .. " " .. npc .. " Quest " .. (zone or "")) }
end

-- Intern the holder/zone records. An object can appear on dozens of maps,
-- and thousands of items share the same group of chests.
local function locations(cat, how, id, spell)
  local pool = cat.places[spell or how]
  if not pool then pool = {} cat.places[spell or how] = pool end
  if pool[id] then return pool[id] end
  local wd, Q, list = WDx(), cat.Q, {}
  pool[id] = list
  local holder = ({ object = "object", item = "item", fish = "zone" })[how] or "creature"
  if spell then how, holder = wd.gatherOf(spell, id) end
  if holder ~= "zone" and wd.hidden(holder, id) then return list end
  local rec
  if holder == "item" then rec = cat.I.item(id)
  elseif holder == "object" then rec = Q and Q.object(id, cat.env.side)
  elseif holder == "creature" then rec = (Q and Q.npc(id, cat.env.side)) or wd.cp("creature", id) end
  local name = rec and rec.name or (holder .. " " .. id)
  local kind = how == "sell" and "Vendor" or "Drop"
  local used = {}
  local function add(map)
    local z = map and cat.maps[map]
    if map and not z then return end
    local key, zone = addZone(cat, z)
    if used[key or false] then return end
    used[key or false] = true
    local title = holder == "zone" and zone or name
    list[#list + 1] = { kind = kind, holder = holder, id = id, name = title, how = how, spell = spell,
      zone = key, zoneName = zone, text = not cat.native and fold(title .. " " .. kind .. " " .. (zone or "")) }
  end
  if holder == "zone" then add(id) end
  for map in pairs(rec and rec.spawns or EMPTY) do add(map) end
  for area in pairs(rec and rec.unmapped or EMPTY) do add("d" .. area) end
  if rec and rec.map and NS.WikiPlaceData.onLand(rec.map, rec.x, rec.y) then add(rec.map) end
  if #list == 0 then add() end
  if #list > 1 then table.sort(list, function(a,b) return (a.zone or "") < (b.zone or "") end) end
  return list
end

-- Search also covers non-equipment. Index the uncut local sources, not
-- the shelf's current category, quality or rate threshold. Keep each zone
-- distinct until the matching item is known. The shared hub job belongs to
-- the map too, so abandoning a search simply stops advancing it.
function G.searchZone(keys, ctx, allowed)
  local K, C, Q = KDB(), WDx().readyMade(), part("Quests")
  local env, maps, at, hub, row = ctx.env or { side = ctx.side }, {}, 1, nil, 1
  local cat = { env = env, Q = Q, zones = {}, maps = {}, places = {} }
  local items, quests = {}, {}
  local world = part("World") and K.raw and K.raw.world
  local function accepts(kind) return not allowed or allowed[kind] end
  local function offer(id, way)
    if not way then return end
    if not allowed then items[id] = way return end
    local ways = items[id]
    if not ways then ways = { first = way } items[id] = ways end
    ways[way.kind] = ways[way.kind] or way
  end
  for key in pairs(keys) do
    local z = K.zone(key)
    if addZone(cat, z) then
      cat.maps[key] = z
      if z.map then cat.maps[z.map] = z end
    end
  end
  for map, key in pairs(NS.Model.dungeonMaps()) do
    if cat.maps[key] then cat.maps[map] = cat.maps[key] end
  end
  if C and NS.HubZoneJob and (accepts("Vendor") or accepts("Drop") or accepts("Container or gathering")) then
    for map in pairs(cat.maps) do if type(map) == "number" then maps[#maps + 1] = map end end
    table.sort(maps)
  end
  local function step(late)
    local units = 0
    while maps[at] do
      local map = maps[at]
      if not hub or hub.cancelled then hub, row = NS.HubZoneJob.start(map), 1 end
      if not hub.ready then
        hub.step(late)
        -- The shared scan can sort all creature IDs in one step. Leave
        -- space for it, and start the final row sort on a fresh slice.
        if late and (hub.phase == "nodes" or (hub.phase == "scan" and late(2))) then return false end
      else
        local r = hub.all[row]
        if not r then
          at, hub = at + 1, nil
        else
          row = row + 1
          for _, f in ipairs(r.from) do
            local kind = f.how == "sell" and "Vendor" or f.how == "kill" and "Drop" or "Container or gathering"
            if accepts(kind) and not (allowed and items[r.id] and items[r.id][kind]) then
              offer(r.id, { zone = cat.maps[map].name, kind = kind, name = f.name })
              if not allowed then break end
            end
          end
        end
      end
      units = units + 1
      if units >= G.SLICE or ((not hub or not hub.ready or units % 16 == 0) and late and late()) then return false end
    end
    return true
  end
  local function reward(id)
    if quests[id] == nil then
      local _, key, name = rewardZone(cat, id, ctx.both)
      quests[id] = key and keys[key] and { zone = name, kind = "Quest reward", quest = id } or false
    end
    return quests[id]
  end
  -- The shelf indexes creatures. Read only other located holder codes
  -- from World, avoiding a decode and sort of every creature drop list.
  local function other(s)
    if type(s) ~= "string" then return end
    for code, number, target in s:gmatch("([ofx])(%d+)_?(%d*)") do
      local spell = code == "x" and tonumber(number) or nil
      local id = tonumber(spell and target or number)
      if id then
        local how = spell and "spell" or code == "o" and "object" or "fish"
        for _, way in ipairs(locations(cat, how, id, spell)) do
          if keys[way.zone] then
            return { zone = way.zoneName, kind = "Container or gathering", name = way.name }
          end
        end
      end
    end
  end
  local function localReward(id)
    if Q and isFn(Q.quest) then
      if C and isFn(C.questsOf) then
        for _, r in ipairs(C.questsOf("item", id) or EMPTY) do
          if (r.role == "reward" or r.role == "choice") and reward(r.quest) then return quests[r.quest] end
        end
      end
      -- The search index already walked the forward records, including
      -- marked quests absent from the optional reverse lists.
      for _, qid in ipairs(ctx.reward and ctx.reward[id] or EMPTY) do
        if reward(qid) then return quests[qid] end
      end
    end
  end
  local function lookup(id)
    if not allowed and items[id] then return items[id] end
    if accepts("Quest reward") then offer(id, localReward(id)) end
    if not allowed and items[id] then return items[id] end
    if world and accepts("Container or gathering") and not (items[id] and items[id]["Container or gathering"]) then
      offer(id, other(world.drops and world.drops[id]) or other(world.dropsShared and world.dropsShared[id]))
    end
    if allowed and items[id] then return items[id].first, items[id] end
    return items[id]
  end
  return step, lookup
end

local function catalog(env, native)
  local k, w = KDB(), WDx()
  local I, Q, C, D, V = part("Items"), part("Quests"), w.readyMade(), part("World"), part("Crafts")
  local reverse = C and isFn(C.listsCurrent) and isFn(C.questsOf)
  local cat = { env = env, level = env.level, I = I, Q = Q, C = C, D = D, V = V, missing = {}, omitted = { hidden = 0, noSource = 0,
    incomplete = 0, unreleased = 0 }, zones = {}, maps = {}, places = {}, items = {}, types = { [""] = {} },
    visibility = NS.Model.questVisibilityKey(env), native = native }
  local missing = cat.missing
  if not (I and isFn(I.item) and isFn(I.itemIds)) then missing.Items = true return cat end
  if not (Q and isFn(Q.quest) and isFn(Q.questIds)) then missing.Quest = true end
  if not (D and isFn(D.drops)) then missing.Drop = true end
  if not (V and isFn(V.sellers)) then missing.Vendor = true end
  if not reverse then missing.index = true end
  if k.raw and k.raw.world and not k.raw.world.dropsShared then missing.shared = true end
  local extra, quests, qi, id = {}, nil, 0, nil
  local raw = k.raw and k.raw.items and k.raw.items.item
  local ids, at, pending, current = nil, 0, nil, nil
  local wear = character(env)
  local header = {}

  -- Build a small supplement for reward links deliberately absent from the
  -- reverse lists. With an old or absent index scan the forward records once.
  local function rewards(qid)
    local hidden = W().hidden("quest", qid, env)
    if hidden and not NS.Model.notInGameHidden(qid, env) then return end
    local q = Q.quest(qid, env.side)
    if not (q and q.reward) or q.side and q.side ~= "AH" and env.side and q.side ~= env.side then return end
    local function put(rows, role)
      for _, pair in ipairs(rows or EMPTY) do
        local item = pair[1]
        if hidden then
          local it = I.item(item)
          if it and slotOf(it) and not w.hidden("item", item) then
            cat.omitted.unreleased = cat.omitted.unreleased + 1
          end
        else
          extra[item] = extra[item] or {}
          extra[item][#extra[item] + 1] = { quest = qid, role = role }
        end
      end
    end
    put(q.reward.items, "reward")
    put(q.reward.choices, "choice")
  end

  local function begin(it, slot)
    current = { it = it, slot = slot, sources = {} }
    local seen = {}
    local function link(r)
      if (r.role == "choice" or r.role == "reward") and
         (not env.side or not r.side or r.side == "AH" or r.side == env.side) then
        local key = r.quest .. r.role
        if not seen[key] then
          seen[key] = true
          local s = questSource(cat, r.quest, r.role)
          if s then current.sources[#current.sources + 1] = s end
        end
      end
    end
    if reverse and not missing.Quest then
      for _, r in ipairs(C.questsOf("item", it.id) or EMPTY) do link(r) end
    end
    for _, r in ipairs(extra[it.id] or EMPTY) do link(r) end
    pending = { sellers = not missing.Vendor and V.sellers(it.id) or EMPTY,
      drops = not missing.Drop and D.drops(it.id) or EMPTY, i = 0 }
  end

  local function finish()
    local it, a = current.it, current
    local omit = cat.omitted
    if #a.sources == 0 then
      if next(missing) then omit.incomplete = omit.incomplete + 1 else omit.noSource = omit.noSource + 1 end
    end
    -- The native Finder includes legitimate gear with no confirmed source
    -- (including bundle rewards). Legacy source-only searches still omit it.
    if #a.sources > 0 or native then
      a.type = typeOf(it)
      if not native then
        a.wear, a.reason = wear(it)
        -- Keep a zero-count button for a type eliminated by another filter.
        cat.types[a.slot] = cat.types[a.slot] or {}
        cat.types[a.slot][a.type], cat.types[""][a.type] = true, true
        a.text = fold(concat({ it.name or "", it.id, a.slot, WI.SLOT[it.slot], a.type, WI.QUALITY[it.quality] or "" }, " "))
      end
      cat.items[#cat.items + 1] = a
    end
    pending, current = nil, nil
  end

  local function sourceStep()
    pending.i = pending.i + 1
    local i = pending.i
    local vendor = pending.sellers[i]
    local drop = pending.drops[i - #pending.sellers]
    if not (drop or vendor) then return finish() end
    local ways
    if vendor then ways = locations(cat, "sell", vendor.npc)
    else ways = locations(cat, drop.how, drop.id, drop.spell) end
    local dest = current.sources
    for _, way in ipairs(ways) do dest[#dest + 1] = way end
  end

  function cat.unit()
    if not quests then
      for _, key in ipairs(k.zones()) do
        local z = k.zone(key)
        if z.map then cat.maps[z.map] = z end
        if key:match("^d%d+$") then cat.maps[key] = z end
      end
      for map, key in pairs(NS.Model.dungeonMaps()) do cat.maps[map] = k.zone(key) end
      if not raw then ids = I.itemIds() end
      quests = not missing.Quest and (reverse and isFn(Q.notInGameIds) and Q.notInGameIds() or Q.questIds()) or EMPTY
    elseif not cat.names then
      cat.names = missing.Quest or NS.Model.warmNames(env.side, 8)
    elseif qi < #quests then
      qi = qi + 1
      rewards(quests[qi])
    elseif pending then
      sourceStep()
    else
      if raw then id = next(raw, id) else at = at + 1 id = ids[at] end
      if not id then
        cat.ready, cat.places, cat.unit = true, nil, nil
        return
      end
      -- Walk keys directly when packed, avoiding itemIds' synchronous full
      -- sort and the cost of caching tens of thousands of non-gear items.
      local it
      if raw and type(raw[id]) == "string" then
        local count = native and 11 or 4
        for i=1,count do header[i]=nil end
        local h = fields(raw[id], count, header)
        if not h or not WI.isGear(h[4]) then return end
        -- Native rows resolve icons for the visible pool only. Keep just
        -- the listing fields rather than decoding every full item record.
        if native and type(h[1])=="string" then
          it = { id=id, name=h[1], quality=h[3], class=h[4], subclass=h[5],
            slot=h[6], item_level=h[7], required_level=h[8], bonding=h[11] }
        end
      end
      it = it or I.item(id)
      local slot = it and slotOf(it)
      if slot then
        if w.hidden("item", id) then cat.omitted.hidden = cat.omitted.hidden + 1
        else begin(it, slot) end
      end
    end
  end
  return cat
end

-- A stable comparison with nil last in either direction. Merge one element
-- per unit so a full list never ends with a single unbounded table.sort.
local function sortStep(rows, key, ascending)
  local size, start, left, right, mid, last, out = 1, 1, nil, nil, nil, nil, {}
  local function before(a, b)
    local x, y = a[key], b[key]
    if x ~= y then
      if x == nil then return false end
      if y == nil then return true end
      if ascending then return x < y end
      return x > y
    end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end
  return function()
    if size >= #rows then return rows end
    if not left then
      mid, last = min(start + size, #rows + 1), min(start + 2 * size, #rows + 1)
      left, right = start, mid
    end
    if right == last or left < mid and before(rows[left], rows[right]) then
      out[#out + 1] = rows[left]
      left = left + 1
    else
      out[#out + 1] = rows[right]
      right = right + 1
    end
    if left == mid and right == last then
      start, left = last, nil
      if start > #rows then rows, out, size, start = out, {}, size * 2, 1 end
    end
  end
end

local function validBounds(p)
  local lo, hi = tonumber(p.low), tonumber(p.high)
  if (p.low and p.low ~= "" and not lo) or (p.high and p.high ~= "" and not hi)
    or lo and (lo < 0 or lo % 1 ~= 0) or hi and (hi < 0 or hi % 1 ~= 0) or lo and hi and lo > hi then
    return nil, nil, true
  end
  return lo, hi
end

local function count(t, key)
  t[key] = (t[key] or 0) + 1
  t[""] = t[""] + 1
end

local function matchJob(j, cat, p)
  local zone, words = zoneKey(p.zone), {}
  for s in fold(p.query):gmatch("%S+") do words[#words + 1] = s end
  local lo, hi, invalid = validBounds(p)
  local source = p.source ~= "" and p.source or nil
  local quality = tonumber(p.quality)
  local unfiltered = not source and not zone and not p.questLevel and #words == 0
  local function accepts(a)
    local it = a.it
    return (not p.wearable or a.wear == "yes") and (not quality or it.quality == quality)
      and (not lo or it.required_level and it.required_level >= lo)
      and (not hi or it.required_level and it.required_level <= hi)
  end
  local function matches(a, s)
    if source and s.kind ~= source or zone and s.zone ~= zone then return false end
    if p.questLevel and s.kind == "Quest" and not (s.minLevel and cat.env.level and s.minLevel <= cat.env.level) then
      return false
    end
    for _, word in ipairs(words) do
      if not find(a.text, word, 1, true) and not find(s.text, word, 1, true) then return false end
    end
    return true
  end
  local rows, i, pos, ways, sort, hub, localNPC = {}, 0, 0, nil, nil, nil, {}
  local function put(a)
    count(j.slotCounts, a.slot)
    if p.slot and p.slot ~= "" and p.slot ~= a.slot then return end
    count(j.typeCounts, a.type)
    if p.type and p.type ~= "" and p.type ~= a.type then return end
    local it = a.it
    rows[#rows + 1] = { id = it.id, name = it.name or ("Item " .. it.id), slot = a.slot, type = a.type,
      itemLevel = it.item_level, required = it.required_level, quality = it.quality, icon = it.icon,
      wear = a.wear, reason = a.reason, sources = a.sources, ways = ways, first = ways[1] }
  end
  local map = zone and tonumber(zone:match("^m(%d+)$"))
  -- One zone scan covers one outdoor map. For a dungeon, keep sources
  -- across *all* its floors and unmapped areas, including the upper floors.
  local useHub = map and source ~= "Quest" and not NS.Model.dungeonMaps()[map]
  return function()
    if invalid then j.invalid, j.ready = true, true return end
    if not cat.ready then return cat.unit() end
    if useHub and cat.C and isFn(cat.C.listsCurrent) and NS.HubZoneJob then
      if not hub or hub.cancelled then hub = NS.HubZoneJob.start(map) end
      if not hub.ready then hub.step() return "yield" end
      if hub.missing then useHub = nil return end
      local item = hub.all[i + 1]
      if item then
        i = i + 1
        localNPC[item.id] = {}
        for _, f in ipairs(item.from) do localNPC[item.id][f.npc .. f.how] = true end
        return
      end
      useHub, i = nil, 0
    end
    if sort then
      local done = sort()
      if done then j.rows, j.ready = done, true end
      return
    end
    if not ways then
      i = i + 1
      local a = cat.items[i]
      if not a then
        local key = (p.sort == "name" or p.sort == "required") and p.sort or "itemLevel"
        sort = sortStep(rows, key, p.asc)
      elseif accepts(a) then
        if unfiltered then
          ways = a.sources
          put(a)
          ways = nil
        else
          ways, pos = {}, 0
        end
      end
      return
    end
    local a = cat.items[i]
    pos = pos + 1
    local s = a.sources[pos]
    if not s then
      if #ways > 0 then put(a) end
      ways = nil
    elseif hub and not hub.missing and s.holder == "creature" and not s.spell and s.zone == zone
        and not (localNPC[a.it.id] and localNPC[a.it.id][s.id .. s.how]) then
      -- Only the uncut zone list confirms a direct creature on this map.
      return
    elseif matches(a, s) then
      ways[#ways + 1] = s
    elseif s.holder == "creature" and localNPC[a.it.id] and localNPC[a.it.id][s.id .. s.how] and not s.zone then
      local localWay = { kind=s.kind, name=s.name, holder=s.holder, how=s.how, id=s.id, zone=zone,
        zoneName=cat.zones[zone], text=s.text .. " " .. fold(cat.zones[zone]) }
      if matches(a, localWay) then ways[#ways + 1] = localWay end
    end
  end
end

local function currentCatalog(cat, env)
  return cat and cat.env == env and cat.level == env.level and cat.visibility == NS.Model.questVisibilityKey(env)
    and cat.C == WDx().readyMade() and cat.I == part("Items") and cat.V == part("Crafts")
    and cat.D == part("World") and cat.Q == part("Quests")
end

function G.start(picks, env, previous, native)
  env = env or {}
  local cat = previous and previous.catalog
  if not currentCatalog(cat, env) or cat.native ~= native then cat = catalog(env, native) end
  local j = { catalog = cat, missing = cat.missing, omitted = cat.omitted, zones = cat.zones,
    slotCounts = { [""]=0 }, typeCounts = { [""]=0 }, rows = {}, work = 0, ready = cat.missing.Items or false }
  local filter = {}
  for key, value in pairs(picks or EMPTY) do filter[key] = value end
  -- Native controls do their own matching and sorting over the raw sources.
  local step
  if native then
    local indexer = NS.CompendiumItems and NS.CompendiumItems.indexer
    j.ready = j.ready or (cat.ready and (not indexer or cat.finder ~= nil)) or false
    local unit
    step = function()
      if not cat.ready then cat.unit() return end
      if indexer and not cat.finder then
        unit = unit or indexer(cat)
        if unit() then return end
      end
      j.ready = true
    end
  else
    step = matchJob(j, cat, filter)
  end
  local clock = NS.SearchView and NS.SearchView.realClock
  function j.step()
    if j.cancelled or j.ready then return false end
    local start = clock and clock()
    for n = 1, G.SLICE do
      j.work = n
      if step() == "yield" or j.ready then break end
      if start and n % 8 == 0 and (clock() or start) - start >= G.MS then break end
    end
    if j.ready then step = nil end
    return not j.ready
  end
  function j.cancel() j.cancelled, step = true, nil end
  return j
end


-- J uses the ordinary item list for painting, tooltips and navigation. The
-- result set belongs to this visit only. History stores just picks and position.
local function sourceInfo(s, selectedZone)
  local kind = s.kind == "Drop" and howWord(s) or nil
  local text = kind or s.kind
  if s.kind == "Quest" then
    text = "Quest min " .. (s.minLevel or "?")
    if s.unreleased then text = text .. " · Unreleased" end
  end
  if selectedZone then return s.role == "choice" and (text .. " · Choice") or text end
  return text .. " · " .. (s.zoneName or "Unknown zone")
end

local gearColumns = {
  { key = "name", title = "Item", kind = "link", min = 146, flex = 1, quality = true, iconSize = 23,
    withIcon = function(r) return { item = r.id, fallback = r.icon } end },
  { key = "slot", title = "Slot & type", min = 90, flex = 0.40, sortable = false,
    text = function(r)
      if r.type == r.slot or r.type == "Miscellaneous" then return r.slot end
      if r.type == "Off-hand item" then return r.type end
      local slot = r.slot == "One-hand" and "1H" or r.slot == "Two-hand" and "2H" or r.slot
      return slot .. " · " .. r.type
    end },
  { key = "source", title = "How to get it", min = 156, flex = 1, kind = "link", sortable = false,
    text = function(r) return r.first.name end },
  { key = "zone", title = "Source & zone", min = 131, flex = 0.9, sortable = false, drop = 1,
    text = function(r) return sourceInfo(r.first) end },
  { key = "required", title = "Req.", tipTitle = "Required character level", kind = "number", width = 45,
    align = "RIGHT", text = function(r) return r.required == 0 and "None" or r.required or "?" end },
  { key = "itemLevel", title = "iLvl", tipTitle = "Item level", kind = "number", width = 45,
    align = "RIGHT", text = function(r) return r.itemLevel or "?" end },
}

-- The chosen zone already appears above the table. Use that space for
-- quest minimums and choice status, with full place names still on hover.
local zoneGearColumns = {}
for i, column in ipairs(gearColumns) do
  zoneGearColumns[i] = column.key == "zone" and {
    key = "zone", title = "Source", min = 104, flex = 0.55, sortable = false, drop = 1,
    text = function(r) return sourceInfo(r.first, true) end,
  } or column
end

local function gearLink(r, key)
  if key == "source" then
    local s = r.first
    if s.holder == "quest" then return { kind = "quest", id = s.id } end
    if s.holder == "object" then
      if s.zone then return { kind = "place", id = NS.WikiPlaceData.idOf(s.zone) } end
      return nil
    end
    return srcLink(s)
  end
  return { kind = "item", id = r.id, quality = r.quality, questReward = r.first.kind == "Quest" }
end

local function gearTip(r)
  local text = r.wear == "yes" and "Can equip now" or r.wear == "no" and "Cannot equip now" or "Wearability unknown"
  local lines = { text, r.first.name .. " · " .. sourceInfo(r.first) }
  local count = 0
  for _, s in ipairs(r.sources) do
    if s ~= r.first then
      count = count + 1
      if count > 3 then
        lines[#lines + 1] = "Open the item for more sources."
        break
      end
      lines[#lines + 1] = s.name .. " · " .. sourceInfo(s)
    end
  end
  return lines
end

local active, savedCatalog
function WI.gearModel(_, _, ctx)
  local env, picks = NS.WikiQuest.env(), ctx.picks.gear
  local native = NS.Redesign and NS.Redesign.handles({kind="gear"}) or nil
  if not picks then
    ctx.bookmark.defaults = ctx.bookmark.defaults or { slot = "Head", wearable = true }
    picks = ctx.bookmark.defaults
  end
  local j = active and active.job
  if not j or j.cancelled or active.picks ~= picks or active.book ~= ctx.bookmark
      or j.catalog.native ~= native or not currentCatalog(j.catalog, env) then
    if j then j.cancel() end
    j = G.start(picks, env, j or savedCatalog, native)
    savedCatalog = nil
    active = { job = j, picks = picks, book = ctx.bookmark, env = env }
  end
  if not j.ready then
    W().wait({ step = j.step, cancel = j.cancel, oneSlice = true, batch = native })
  end
  local m = j.missing
  if native and j.ready and not m.Items and NS.CompendiumItems and NS.CompendiumItems.prepare then
    local visit = W().visit()
    NS.CompendiumItems.prepare(j, visit and visit.redesign or {})
    if j.search and not j.search.ready then
      W().wait({ step = j.search.step, cancel = j.search.cancel, oneSlice = true, batch = true })
    end
  end
  local partial = m.Quest or m.Drop or m.Vendor or m.shared
  local empty = m.Items and "Item information is unavailable."
    or j.invalid and "Check the minimum and maximum required levels."
    or partial and "No matches in the available sources." or "No matching gear."
  if j.ready then
    for name in pairs(j.catalog.types[picks.slot or ""] or EMPTY) do
      j.typeCounts[name] = j.typeCounts[name] or 0
    end
  end
  return { title = "Gear Finder", bare = true, gear = active, sections = {
    { kind = "list", key = "gear", columns = picks.zone and zoneGearColumns or gearColumns,
      rows = j.rows, loading = not j.ready,
      empty = empty, link = gearLink, tip = gearTip, itemOf = function(r) return r.id end } } }
end

function WI.releaseGear()
  if active then
    local cat = active.job.catalog
    -- Keep one completed source index for Back and repeat visits. G.start
    -- checks character, quest visibility, level and pack identity on reuse.
    savedCatalog = cat.native and cat.ready and {catalog=cat} or nil
    active.job.cancel()
  end
  active = nil
end

if W() and isFn(W().beforeLeave) then
  W().beforeLeave(function(_, kind)
    if kind == "gear" then WI.releaseGear() end
  end)
end

register()
return WI
