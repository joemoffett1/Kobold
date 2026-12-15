-- Kobold's Candle: the Compendium's item page and the "Items and gear" list (ticket M1-039, notes/wiki-pages.md).
-- LOGIC ONLY: no game call, no frame. It turns what WikiData gathers (NS.WikiData.item, filled in slices) and the
-- Items part's record into the page model Wiki.lua defines; WikiPage.lua draws it, with the game's own tooltip of the
-- item at the top of the info box (infobox.tooltip). The layout is the HTML prototype's (docs/work/kobolds-compendium/
-- prototype/sections/items.js, tools/shots/items_1.png and items_2.png), frozen by the owner.
--
--   WikiItem.model(facts, record [, opts]) -> page model   (facts: WD.item's table; record: the Items part's
--                                    record, for what WikiData does not carry: classes, set, lock; both may be nil;
--                                    opts.picks: the page's choices, e.g. pool = "open")
--   WikiItem.list() / WikiItem.listStep()   the landing list (every item: name, kind, level, item level), in slices
--   WikiItem.kindOf(class, subclass) -> "Trade Goods, Cloth"   WikiItem.tagOf(class) -> "Trade good" | "Gear" | ...
--   Registered page kinds: "item" (id = the item's id) and "items" (the section's own page: the list).
--
-- Two layouts, the prototype's (items.js gearPage and goodPage; review of M1-039):
--   gear (weapon, armour): the lead, the fact line, How to get it (grouped: Made by <profession> with its materials,
--     Drops 12 a page, Sold by, Quests), Used in (by profession), the set (its pieces; bonuses "no data yet"), What
--     opening it gives, Other <slot> pieces (the 12 of the highest item level near its level, found in slices)
--   anything else: the lead, the fact line, Where it drops (ONE list: kills, skinning, pockets, gathering, chests and
--     containers, the way a faint word after the source; one line per source and way), Sold by, Made and used
--     (grouped: Made by, Used in <profession>), Quests (one line per quest, every way it is tied), What opening it
--     gives (a container's list, or a lockbox's world-drop band: "World drops for levels 16 to 20", show the list)
--   A block with nothing is hidden (Where it drops, Sold by, Made and used, Quests, What opening it gives), as the
--   prototype; How to get it says "no data yet"; a block WikiData is still gathering says so quietly.
--   The info box: the game's tooltip, Item (and Set), Who can use it, Worth (Disenchants into: gear of uncommon and up).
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
WI.LIST_SLICE = 1000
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
WI.BIND = { [0] = "no", "when picked up", "when equipped", "when used", "quest item" }
WI.QUALITY = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact", "Heirloom" }
WI.STANDING = { [3] = "Neutral", [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }
-- the kind tag (the prototype's CATS): class -> the word
WI.TAG = { [0] = "Consumable", [1] = "Container", [5] = "Trade good", [6] = "Ammunition", [7] = "Trade good",
  [9] = "Recipe", [11] = "Container", [12] = "Quest item", [13] = "Key", [15] = "Item" }
WI.QHOW = { reward = "gives it as a reward", choice = "a choice of reward", starts = "this item starts it",
  need = "needs it", objective = "needs it", given = "gives it to you" }
WI.QHOW_ORDER = { reward = 1, choice = 1, starts = 2, need = 3, objective = 3, given = 4 }
WI.MARKS_NOTE = "~ the original game's number, not yet seen in WoW Forever \194\183 C counted in WoW Forever by players"
  .. " \194\183 F seen in WoW Forever \194\183 G read in WoW Forever from the game's own window"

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

local function format1(v) return (string.format("%.1f", v)) end
WI.format1 = format1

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
local function zoneName(map)
  local k = KDB()
  if not (k and isFn(k.zone) and tonumber(map)) then return nil end
  local ok, r = pcall(k.zone, "m" .. tostring(map))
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
  for _, r in ipairs(a) do all[#all + 1] = r end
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

local function countTip(r)
  if tonumber(r.n) then return { { text = "Counted " .. W().num(r.n) .. " times in WoW Forever.", colour = { 0.7, 0.7, 0.7 } } } end
  return nil
end
local function srcName(r)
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
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
}

local function vendorName(r) return r.name or ("npc " .. tostring(r.npc)) end
local function vendorText(r)
  local t = WI.titleOf(r.npc)
  local extra = (t and ("  " .. W().faint("<" .. t .. ">")) or "")
    .. ((tonumber(r.stock) or r.limited) and ("  " .. W().faint((tonumber(r.stock) and (r.stock .. " ") or "") .. "in stock")) or "")
  return vendorName(r) .. extra
end
local function priceText(r)
  if not tonumber(r.price) then return nd() end
  return W().money(r.price) .. (((tonumber(r.buyCount) or 1) > 1) and (" for " .. r.buyCount) or "")
end
-- "Sold by": Vendor (its title, its stock), Zone, Price (and the mark)
WI.SOLD_COLUMNS = {
  { key = "name", title = "Vendor", kind = "link", min = 160, flex = 1, value = vendorName, text = vendorText },
  { key = "zone", title = "Zone", min = 90, flex = 0.6, drop = 1, value = function(r) return WI.zoneOf("creature", r.npc) end,
    text = function(r) return WI.zoneOf("creature", r.npc) or nd() end },
  { key = "price", title = "Price", kind = "money", width = 80, align = "RIGHT", value = function(r) return r.price end,
    text = priceText },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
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
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
}

-- a container's contents: Item, Chance (and the mark)
WI.CONTENT_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "chance", title = "Chance", kind = "number", width = 60, align = "RIGHT", value = function(r) return r.chance end,
    text = chanceText },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
}
-- a world-drop band's items: Item, Level ("below": a potion, food or trade good counted in every band above its own)
WI.POOL_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "level", title = "Level", kind = "number", width = 80, align = "RIGHT", value = function(r) return r.level end,
    text = function(r) return (r.level and tostring(r.level) or nd()) .. (r.upward and ("  " .. W().faint("below")) or "") end },
}
-- the set's pieces and the other pieces of a slot
WI.SET_COLUMNS = {
  { key = "name", title = "Piece", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "slot", title = "Slot", min = 70, flex = 0.4, value = function(r) return r.slotName end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT", value = function(r) return r.reqLevel end,
    text = function(r) return (tonumber(r.reqLevel) or 0) > 0 and tostring(r.reqLevel) or "" end },
}
WI.SIBLING_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    text = function(r) return r.name .. (r.kindWord and ("  " .. W().faint(r.kindWord)) or "") .. (r.cur and "  \194\171" or "") end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "reqLevel", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return (tonumber(r.reqLevel) or 0) > 0 and tostring(r.reqLevel) or W().faint("any") end },
  { key = "itemLevel", title = "Item level", kind = "number", width = 70, align = "RIGHT" },
  { key = "tip", title = "Armour or DPS", kind = "number", width = 100, align = "RIGHT", value = function(r) return r.dps or r.armor end,
    text = function(r)
      if r.class == 2 and r.dps then return format1(r.dps) .. " " .. W().faint("DPS") end
      if r.armor then return W().num(r.armor) .. " " .. W().faint("armour") end
      if r.dps then return format1(r.dps) .. " " .. W().faint("DPS") end
      return W().faint("none")
    end },
}
WI.SIBLING_COLUMNS_BARE = { WI.SIBLING_COLUMNS[1], WI.SIBLING_COLUMNS[2], WI.SIBLING_COLUMNS[3] }

local function itemLink(r) return r.item and { kind = "item", id = r.item, quality = r.quality } or nil end
local function vendorLink(r) return { kind = "creature", id = r.npc } end
local function questLink(r) return { kind = "quest", id = r.quest } end
local function rowLink(r) return r.link end
local function itemOf(r) return r.item end
local function craftLink(r) return r.usedFor and r.item and { kind = "item", id = r.item, quality = r.quality } or nil end

---------------------------------------------------------------------------------------------------------------
-- The other pieces of a slot (the gear page's last block): the items worn in the same slot, needing the level of
-- this one or up to 3 below, item level at most 10 above it; the 12 of the highest item level. Found by a look at
-- every item's head in slices (no record decoded), kept per slot and level.
---------------------------------------------------------------------------------------------------------------

-- the prototype's slot groups (items.js SLOTS): [inventory type] = { key, label }
WI.SLOT_GROUP = {}
for _, s in ipairs({ { "head", "Head", { 1 } }, { "neck", "Neck", { 2 } }, { "shoulder", "Shoulders", { 3 } },
  { "back", "Back", { 16 } }, { "chest", "Chest", { 5, 20 } }, { "wrist", "Wrists", { 9 } }, { "hands", "Hands", { 10 } },
  { "waist", "Waist", { 6 } }, { "legs", "Legs", { 7 } }, { "feet", "Feet", { 8 } }, { "finger", "Finger", { 11 } },
  { "trinket", "Trinket", { 12 } }, { "main", "Main hand", { 13, 17, 21 } }, { "off", "Off hand", { 14, 22, 23 } },
  { "ranged", "Ranged", { 15, 25, 26, 28 } } }) do
  for _, t in ipairs(s[3]) do WI.SLOT_GROUP[t] = { key = s[1], label = s[2] } end
end
WI.SIBLINGS = 12
WI.SIBLING_SLICE = 1500
local sibKept, sibOrder = {}, {}

function WI.siblingKey(h)
  local g = WI.SLOT_GROUP[tonumber(h.slot) or -1]
  if not g then return nil end
  return g.key .. ":" .. tostring(h.reqLevel or 0) .. ":" .. tostring(h.itemLevel or 0), g
end

-- -> the state { ready, rows, total, lo, hi, group } for this item (a scan begun, stepped by WI.siblingStep)
function WI.siblings(id)
  local h = WI.head(id)
  if not h then return nil end
  local key, g = WI.siblingKey(h)
  if not key then return nil end
  local st = sibKept[key]
  if st then return st end
  local lv = tonumber(h.reqLevel) or 0
  st = { key = key, group = g, lv = lv, lo = max(0, lv - 3), il = tonumber(h.itemLevel) or 0, pos = 1, found = {},
    ready = false, total = 0 }
  sibKept[key] = st
  sibOrder[#sibOrder + 1] = key
  if #sibOrder > 8 then sibKept[table.remove(sibOrder, 1)] = nil end
  return st
end

local sibBuf = {}
function WI.siblingStep(st)
  if not st or st.ready then return false end
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  if not isTable(t) then st.ready, st.missing = true, true return false end
  if not st.keys then
    local keys = {}
    for id in pairs(t) do keys[#keys + 1] = id end
    st.keys = keys
    return true
  end
  local keys, found = st.keys, st.found
  local stop = min(#keys, st.pos + WI.SIBLING_SLICE - 1)
  for i = st.pos, stop do
    local id = keys[i]
    local s = t[id]
    if type(s) == "string" then
      for j = 1, 8 do sibBuf[j] = nil end
      local h = WI.fields(s, 8, sibBuf)
      local class = h and h[4]
      if (class == 2 or class == 4) and type(h[1]) == "string" then
        local g = WI.SLOT_GROUP[tonumber(h[6]) or -1]
        local rl, il = tonumber(h[8]) or 0, tonumber(h[7]) or 0
        if g and g.key == st.group.key and rl >= st.lo and rl <= st.lv and il <= st.il + 10 then
          found[#found + 1] = { item = id, name = h[1], quality = h[3], class = class, subclass = h[5], slot = h[6],
            itemLevel = il, reqLevel = rl }
        end
      end
    end
  end
  st.pos = stop + 1
  if st.pos <= #keys then return true end
  -- the end: left-out items go, the highest item level first, then quality, then name; 12 kept
  local good = {}
  for _, r in ipairs(found) do if not W().hidden("item", r.item) then good[#good + 1] = r end end
  table.sort(good, function(a, b)
    if a.itemLevel ~= b.itemLevel then return a.itemLevel > b.itemLevel end
    if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.item < b.item
  end)
  local rows = {}
  for i = 1, min(WI.SIBLINGS, #good) do rows[i] = good[i] end
  st.rows, st.total, st.ready, st.keys, st.found = rows, #good, true, nil, nil
  return false
end
function WI.resetSiblings() sibKept, sibOrder = {}, {} end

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
function WI.howGroups(f)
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
  local D = WI.droppers(f)
  if #D > 0 then
    local rows = {}
    for i, r in ipairs(D) do
      rows[i] = { name = srcText(r), plain = srcName(r), link = srcLink(r), what = WI.zoneOf(r.holder, r.id),
        value = W().pct(r.chance), sortValue = r.chance, mark = r.mark, n = r.n, src = r }
    end
    G[#G + 1] = { title = "Drops", rows = rows, limit = 12 }
  end
  local V = WI.vendors(f.soldBy)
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

-- the set: its name, its pieces (this one marked), the bonuses ("no data yet": no part ships them)
local function setBlocks(S, rec, id)
  local sid = tonumber(rec.set)
  if not sid or sid == 0 then return nil end
  local I = part("Items")
  local set
  if I and isFn(I.set) then local ok, v = pcall(I.set, sid) set = ok and isTable(v) and v or nil end
  if not set then return nil end
  local rows = {}
  for _, p in ipairs(isTable(set.items) and set.items or EMPTY) do
    local h = WI.head(p)
    if h then
      rows[#rows + 1] = { item = p, name = h.name .. (p == id and "  \194\171" or ""), quality = h.quality,
        slotName = WI.SLOT[tonumber(h.slot) or 0], reqLevel = h.reqLevel, cur = p == id or nil }
    end
  end
  S[#S + 1] = listBlock(set.name or ("Set " .. sid), rows, false, WI.SET_COLUMNS, itemLink,
    { itemOf = itemOf, limit = #rows, note = "Set bonuses: " .. nd() .. "." })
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
      { itemOf = itemOf, tip = countTip, limit = 20, expandText = function(t) return "show all " .. W().num(t) .. " items" end })
  end
end

function WI.model(f, rec, opts)
  f = isTable(f) and f or { why = {}, wait = {} }
  rec = isTable(rec) and rec or {}
  opts = isTable(opts) and opts or {}
  local picks = isTable(opts.picks) and opts.picks or EMPTY
  local id = f.id
  local wait, why = isTable(f.wait) and f.wait or EMPTY, isTable(f.why) and f.why or EMPTY
  local class, subclass = f.class, f.subclass
  local gear = WI.isGear(class)
  local q = tonumber(f.quality)
  local m = { title = f.name or ("Item " .. tostring(id)), quality = q, icon = id and { item = id } or nil,
    tag = f.name and WI.tagOf(class) or nil, sections = {}, notes = { WI.MARKS_NOTE }, layout = gear and "gear" or "good" }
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
    local mk = f.seen.mark or "F"
    local s = { "seen in WoW Forever " .. mk }
    if #from > 0 then s[#s + 1] = concat(from, ", ") end
    m.sub = concat(s, " \194\183 ")
    m.lead = (f.name or ("Item " .. tostring(id))) .. " was seen in WoW Forever in a profession window " .. mk
      .. "; the game's own record of it (quality, kind, level) is " .. W().noData() .. "."
      .. (#from > 0 and (" It comes as: " .. concat(from, ", ") .. ".") or "")
  elseif f.name then
    local s = { WI.QUALITY[q or -1] or nil }
    s[#s + 1] = ((subword or WI.CLASS[tonumber(class) or -1] or "item"):lower()) .. ((gear and slot) and (", " .. slot:lower()) or "")
    if (tonumber(f.reqLevel) or 0) > 1 then s[#s + 1] = "needs level " .. f.reqLevel end
    if only then s[#s + 1] = only:lower() .. " only" end
    if #from > 0 then s[#s + 1] = concat(from, ", ") elseif done then s[#s + 1] = "no known source" end
    m.sub = concat(s, " \194\183 ")
    -- the lead, from the data alone
    local qw = WI.QUALITY[q or -1]
    local a = (qw and qw:match("^[AEIOUaeiou]")) and "an" or "a"
    local kw = { ((WI.CLASS[tonumber(class) or -1]) or "item"):lower() }
    if subword and subword:lower() ~= kw[1] then kw[#kw + 1] = subword:lower() end
    if gear and slot then kw[#kw + 1] = slot:lower() end
    local lead = f.name .. " is " .. a .. " " .. (qw and (qw:lower() .. " ") or "") .. "item (" .. concat(kw, ", ") .. ")"
      .. (tonumber(f.itemLevel) and (" of item level " .. f.itemLevel) or "")
      .. ((tonumber(f.reqLevel) or 0) > 1 and (", " .. (gear and "worn" or "used") .. " from level " .. f.reqLevel) or "") .. "."
    if #from > 0 then lead = lead .. " It comes as: " .. concat(from, ", ") .. "."
    elseif done then lead = lead .. " The database holds no source for it." end
    m.lead = lead
  else
    m.lead = "Item " .. tostring(id) .. ": " .. tostring(why.basic or "not in the data") .. "."
  end
  -- the fact line (only what applies, as the prototype): one line per source counted
  local D = WI.droppers(f)
  local V = WI.vendors(f.soldBy)
  local line = {}
  if #D > 0 then line[#line + 1] = { "Drops from", plural(#D, "source") } end
  if V and #V > 0 then line[#line + 1] = { "Sold by", plural(#V, "vendor") } end
  if isTable(f.rewardOf) and #f.rewardOf > 0 then
    local seen, n = {}, 0
    for _, r in ipairs(f.rewardOf) do if not seen[r.quest] then seen[r.quest] = true n = n + 1 end end
    line[#line + 1] = { "Quest reward", plural(n, "quest") }
  end
  if isTable(f.madeBy) and #f.madeBy > 0 then
    local seen, names = {}, {}
    for _, r in ipairs(f.madeBy) do
      local n = r.skillName or (r.skill and ("skill " .. r.skill))
      if n and not seen[n] then seen[n] = true names[#names + 1] = n end
    end
    line[#line + 1] = { "Made by", #names > 0 and concat(names, ", ") or nil }
  end
  if isTable(f.usedIn) and #f.usedIn > 0 then line[#line + 1] = { "Used in", plural(#f.usedIn, "recipe") } end
  if (tonumber(f.stack) or 0) > 1 then line[#line + 1] = { "Stacks to", tostring(f.stack) } end
  if #line > 0 then m.facts = { line } end

  local S = m.sections
  local gathering = wait.droppedBy or wait.soldBy or wait.madeBy or wait.usedIn or wait.quests
  if gear then
    -- the gear page (items.js gearPage, items_1.png): How to get it, Used in, the set, what opening it gives, the
    -- other pieces of its slot
    local G = WI.howGroups(f)
    if #G > 0 then
      S[#S + 1] = { title = "How to get it", kind = "list", columns = WI.HOW_COLUMNS, groups = G, link = rowLink,
        itemOf = function(r) return r.item end, tip = function(r) return r.src and countTip(r.src) or nil end,
        expandText = function(t) return "show all " .. W().num(t) .. " sources" end, loading = gathering or nil }
    elseif gathering then
      S[#S + 1] = listBlock("How to get it", nil, true, WI.HOW_COLUMNS)
    else
      S[#S + 1] = listBlock("How to get it", nil, false, WI.HOW_COLUMNS, nil,
        { empty = f.name and (nd() .. ". The database holds no drop, vendor, quest or recipe for this item.") or nil })
    end
    if isTable(f.usedIn) and #f.usedIn > 0 then
      S[#S + 1] = { title = "Used in", kind = "list", columns = WI.CRAFT_COLUMNS, groups = bySkill(usedOf(f.usedIn), "Used in"),
        link = craftLink, itemOf = function(r) return r.usedFor and r.item or nil end }
    end
    setBlocks(S, rec, id)
    containsBlocks(S, f, rec, picks)
    -- the other pieces of its slot
    local st = id and WI.siblings(id)
    if st then
      local lvw = st.lo == st.lv and tostring(st.lv) or (st.lo .. " to " .. st.lv)
      local title = "Other " .. st.group.label:lower() .. " pieces, level " .. lvw
      if not st.ready then
        S[#S + 1] = listBlock(title, nil, true, WI.SIBLING_COLUMNS)
      else
        local rows, here, tip = {}, false, false
        local P = part("Compendium")
        for i, r in ipairs(st.rows or EMPTY) do
          local x = { item = r.item, name = r.name, quality = r.quality, class = r.class, reqLevel = r.reqLevel,
            itemLevel = r.itemLevel, cur = r.item == id or nil }
          local sw = WI.SUBCLASS[r.class] and WI.SUBCLASS[r.class][tonumber(r.subclass) or -1]
          x.kindWord = sw and sw:lower() or nil
          if P and isFn(P.itemNumbers) then
            local ok, nums = pcall(P.itemNumbers, r.item)
            if ok and isTable(nums) then x.armor, x.dps = nums.armor, nums.dps if nums.armor or nums.dps then tip = true end end
          end
          if x.cur then here = true end
          rows[i] = x
        end
        if not here and f.name then
          local sw = subword and subword:lower() or nil
          rows[#rows + 1] = { item = id, name = f.name, quality = q, class = class, reqLevel = f.reqLevel,
            itemLevel = f.itemLevel, cur = true, kindWord = sw, armor = f.armor, dps = f.dps }
          if f.armor or f.dps then tip = true end
        end
        S[#S + 1] = listBlock(title, rows, false, tip and WI.SIBLING_COLUMNS or WI.SIBLING_COLUMNS_BARE, itemLink,
          { itemOf = itemOf, limit = #rows, note = "The " .. #(st.rows or EMPTY) .. " of " .. W().num(st.total)
            .. " with the highest item level." .. (tip and " Armour and DPS are worked out by the workshop, not seen in WoW Forever." or "") })
      end
    end
  else
    -- the trade good's page (items.js goodPage, items_2.png): Where it drops, Sold by, Made and used, Quests,
    -- what opening it gives. Each only when it has lines (Where it drops: when the World part is there)
    if wait.droppedBy and #D == 0 then
      S[#S + 1] = listBlock("Where it drops", nil, true, WI.DROP_COLUMNS)
    elseif #D > 0 then
      S[#S + 1] = listBlock("Where it drops", D, false, WI.DROP_COLUMNS, srcLink,
        { tip = countTip, limit = 20, itemOf = function(r) return r.holder == "item" and r.id or nil end,
          expandText = function(t) return "show all " .. W().num(t) .. " sources" end })
    end
    if V and #V > 0 then
      S[#S + 1] = listBlock("Sold by", V, false, WI.SOLD_COLUMNS, vendorLink,
        { limit = 15, expandText = function(t) return "show all " .. W().num(t) .. " vendors" end })
    elseif wait.soldBy then
      S[#S + 1] = listBlock("Sold by", nil, true, WI.SOLD_COLUMNS)
    end
    local G = {}
    if isTable(f.madeBy) and #f.madeBy > 0 then
      local skills, seen = {}, {}
      for _, r in ipairs(f.madeBy) do
        local n = r.skillName or (r.skill and ("skill " .. r.skill)) or "a craft"
        if not seen[n] then seen[n] = true skills[#skills + 1] = n end
      end
      G[#G + 1] = { title = "Made by " .. concat(skills, ", "), rows = f.madeBy, limit = #f.madeBy }
    end
    for _, g in ipairs(bySkill(usedOf(f.usedIn), "Used in")) do G[#G + 1] = g end
    if #G > 0 then
      S[#S + 1] = { title = "Made and used", kind = "list", columns = WI.CRAFT_COLUMNS, groups = G, link = craftLink,
        itemOf = function(r) return r.usedFor and r.item or nil end }
    elseif wait.madeBy or wait.usedIn then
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

  -- the info box: the game's own tooltip, then Item, Who can use it, Worth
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
  -- durability: the prototype's tooltip card line "Durability 65 / 65" with its count; our card is the game's own
  -- tooltip, so the counted number goes here (WikiData's durability, EG Link's players; review of M1-053)
  if gear and tonumber(f.durability) then
    local d = W().num(f.durability)
    local n = tonumber(f.durabilityPlayers)
    item[#item + 1] = { "Durability", d .. " / " .. d .. " " .. (f.durabilityMark or "C") .. (n and (" " .. W().num(n)) or "") }
  end
  if (tonumber(f.stack) or 0) > 1 then item[#item + 1] = { "Stacks to", f.stack } end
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
  local who = { { "Class", only and (only .. " only") or (f.name and "any" or nil) },
    { "Level", (tonumber(f.reqLevel) or 0) > 1 and (f.reqLevel .. " and up") or (f.name and "any" or nil) } }
  -- a faction the Compendium part leaves out is named nowhere (hidden("faction", id); its items are left out with it)
  if f.repFaction and not W().hidden("faction", f.repFaction) then
    local k = KDB()
    local fname
    if k and isFn(k.faction) then local ok, n = pcall(k.faction, f.repFaction) fname = ok and n or nil end
    who[#who + 1] = { "Reputation", (fname or ("faction " .. tostring(f.repFaction))) .. ", "
      .. (WI.STANDING[tonumber(f.repStanding) or -1] or ("standing " .. tostring(f.repStanding))) }
  end
  local worth = { { "A vendor pays", tonumber(f.sell) and (f.sell > 0 and W().money(f.sell) or "nothing") or nil } }
  if V and #V > 0 then worth[#worth + 1] = { "Vendors sell it for", tonumber(f.buy) and W().money(f.buy) or nil } end
  -- the prototype's: a row only for gear of uncommon quality and up (no disenchanting data ships yet)
  if gear and (q or 0) >= 2 then worth[#worth + 1] = { "Disenchants into", nil } end
  worth[#worth + 1] = { "Item id", id }
  m.infobox = { tooltip = id and { item = id } or nil,
    groups = { { title = "Item", rows = item }, { title = "Who can use it", rows = who }, { title = "Worth", rows = worth } } }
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
  -- a piece of gear also waits on the other pieces of its slot (a look at every item's head, in slices)
  local st = WI.isGear(f.class) and WI.siblings(id) or nil
  if not f.ready or (st and not st.ready) then
    local w = workOf(f)
    if st and not st.ready then
      local wdStep, wdDone = w.step, w.done
      w.step = function()
        if not wdDone() then return wdStep() or not st.ready end
        WI.siblingStep(st)
        return not st.ready
      end
      w.done = function() return (wdDone() or f.cancelled) and st.ready end
    end
    W().wait(w)
  end
  return WI.model(f, WI.record(id), { picks = picks })
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every item by name, with its kind, level and item level, read in slices without
-- decoding a record (the packed record's first fields: name, the description skipped, quality, class, subclass,
-- slot, item level, required level)
---------------------------------------------------------------------------------------------------------------

local L = { rows = {}, ready = false, pos = 1, keys = nil }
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

function WI.listStep()
  if L.ready then return false end
  -- the last part: the sort, in slices (Wiki.sliceSort; should-fix 6 of the review: it was one frame)
  if L.sorting then
    if L.sorting() then return true end
    L.sorting, L.ready = nil, true
    return false
  end
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  if not isTable(t) then L.ready, L.missing = true, true return false end
  if not L.keys then
    local keys = {}
    for id in pairs(t) do keys[#keys + 1] = id end      -- the table's own order: the rows are sorted by name at the end
    L.keys = keys
    return true
  end
  local keys = L.keys
  local buf = {}
  local stop = min(#keys, L.pos + WI.LIST_SLICE - 1)
  for i = L.pos, stop do
    local id = keys[i]
    local s = t[id]
    if type(s) == "string" and not W().hidden("item", id) then
      for j = 1, 8 do buf[j] = nil end
      local h = fields(s, 8, buf)
      if h and type(h[1]) == "string" then
        L.rows[#L.rows + 1] = { item = id, name = h[1], quality = h[3], class = h[4], subclass = h[5],
          itemLevel = h[7], reqLevel = h[8] }
      end
    end
  end
  L.pos = stop + 1
  if L.pos > #keys then
    L.keys = nil
    L.sorting = W().sliceSort(L.rows, function(a, b)
      if a.name ~= b.name then return a.name < b.name end
      return a.item < b.item
    end)
  end
  return true
end
function WI.list() return L end
function WI.resetList() L.rows, L.ready, L.pos, L.keys, L.missing, L.sorting = {}, false, 1, nil, nil, nil end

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
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and c.kind == "items" or false
  if listShown and not here and (#L.rows > 0 or L.keys) then WI.listLeft() end
  listShown = here
end

WI.LIST_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 170, flex = 1,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "kind", title = "Kind", min = 100, flex = 0.6, drop = 1, value = function(r) return WI.kindOf(r.class, r.subclass) end },
  { key = "reqLevel", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return (tonumber(r.reqLevel) or 0) > 1 and tostring(r.reqLevel) or "any" end },
  { key = "itemLevel", title = "Item level", kind = "number", width = 70, align = "RIGHT" },
}

function WI.listModel()
  local n = #L.rows
  return {
    title = "Items and gear",
    sub = "Every item \194\183 " .. W().num(n) .. " items" .. (L.ready and "" or " so far"),
    sections = { { kind = "list", rows = L.rows, columns = WI.LIST_COLUMNS, limit = 50,
      loading = (not L.ready and n == 0) or nil,
      link = function(r) return { kind = "item", id = r.item, quality = r.quality } end,
      itemOf = function(r) return r.item end,
      note = L.missing and "Kobold DB's item data (KoboldDB_Items) is not installed." or (L.ready and "Sorted by name; a click on a title sorts by it. Filters come later." or "Reading the list..."),
      expandText = function(t) return "show all " .. W().num(t) end } },
  }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("item", { section = "items", title = function(id) return WI.name(tonumber(id)) end,
    build = function(id, variant, ctx) return WI.build(id, variant, ctx) end })
  if not WI.listening and isFn(Wk.listen) then WI.listening = true Wk.listen(onWiki) end
  Wk.register("items", { build = function()
    if not L.ready then Wk.wait({ step = WI.listStep, done = function() return L.ready end }) end
    return WI.listModel()
  end })
  return true
end
WI.register = register
register()

return WI
