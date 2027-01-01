-- Kobold's Shiny: disenchanting (what a piece of gear disenchants into, what that is worth, a log of your own
-- disenchants, and the Disenchant page that compares crafting gear to disenchant with selling it)
--
-- It only WATCHES and COUNTS. It never casts Disenchant, never uses, buys or posts anything: the log listens to
-- the game's events and reads the loot window, the scan only looks prices up.
--
-- ---- the outcome tables ---------------------------------------------------------------------------------------------
-- Base ranges are estimates from the original game, with a single-crystal fallback for Forever.
-- Every figure that comes from them is an estimate and is shown with "~". The log replaces them band by band:
-- once a band (quality + armour or weapon + item level band) has MIN_CASTS of your own disenchants, the rates seen
-- are used instead (est = false).
-- "1-2" averages 1.5 (every count equally likely). Exclude known exceptions and unsupported levels.
-- The manual Salvager scenario uses the base ranges for greens to avoid adding a bonus to measured drops.
--
-- ---- API ------------------------------------------------------------------------------------------------------------
-- NS.deOutcome(itemID) -> nil (not disenchantable, or the item's data is not loaded yet: it is asked for), or
--     { quality = 2|3|4, ilvl, kind = "armor"|"weapon", est = true|false, band = "2:armor:26", n = casts logged in
--       the band, lines = { { item, chance = 0..1, min, max, avg = average quantity }, ... } }   most likely first
-- NS.deValue(itemID [, ctx]) -> value, known, detail
--     value   what one disenchant gives on average, in copper: sum of chance * average quantity * the material's
--             sale value (the engine's AH sale: cheapest listing not below vendor value, less the cut, with at least
--             minListed listed: ctx.saleEach). nil when the item has no outcome.
--     known   false when any outcome material has no price (value then sums only the priced ones)
--     detail  { o = the outcome, lines = { { item, chance, min, max, avg, each = copper for one | nil, value }, ... } }
--     NOT applied (step 1): no sales cap on disenchant materials, however many you would put up.
-- NS.deFor(ctx, recipe) -> value of one product, seconds one disenchant takes: what the engine's env.deValue gets
--     (nil unless every outcome material has a price).
-- NS.deCast() -> seconds of one Disenchant cast: the one seen in game (cast start to success), else 3.0 (assumed).
-- NS.deScanIDs() -> every material a disenchant can give (the tables', plus anything the log has seen).
-- NS.deRows() -> the Disenchant page's rows, title.      NS.deDetail(recipeID) -> the pane's rows.
-- NS.deStatus() -> the page's one status line.           NS.deEvent(event, ...) -> the log's handler (tests).
--
-- ---- saved (account-wide) -----------------------------------------------------------------------------------------
-- KoboldsShinyDB.de = {
--   log = { "day;itemID;quality;ilvl;kind;lootItem:qty,lootItem:qty", ... },   newest last, 500 kept. A disenchant
--         whose item could not be told has empty fields 2 to 5 and counts for no band.
--   bands = { [band key] = { n = casts, got = { [itemID] = { casts it dropped in, total quantity, least, most } } } },
--   cast = seconds a Disenchant cast took the last time it was seen,
-- }
-- Settings: S.deProf (the page's profession, nil = all), S.deMine, S.dePriced, S.deSort (column 1..9), S.deDesc;
-- S.sellPick[item] = "de"; S.opts.deGear = true (Count gear at disenchant value).
--
-- ---- the log: which signals (Blizzard's API documentation, warcraft.wiki.gg; NONE seen on Forever yet) -----------
-- cast      UNIT_SPELLCAST_START and UNIT_SPELLCAST_SUCCEEDED of the player for spell 13262 (or any spell with the
--           same name as 13262, should Forever have renumbered it); START to SUCCEEDED is the cast time.
-- item      the last bag item a spell was put on, noted by post-hooks (hooksecurefunc, nothing replaced) on
--           C_Container.UseContainerItem / PickupContainerItem (and the old globals when they exist) and on
--           SpellTargetItem / UseItemByName; or the target name of UNIT_SPELLCAST_SENT, when it names an item.
--           When none of these says which item it was, the loot is logged without an item.
-- loot      LOOT_READY / LOOT_OPENED within a few seconds of the cast: GetNumLootItems, GetLootSlotLink,
--           GetLootSlotInfo (the quantity is its third value).
--
--   /koboldde            a summary: casts logged, the bands and whether each is measured, the cast time
--   /koboldde log        the last lines of the log

local NS = KoboldsShinyNS
if type(NS) ~= "table" then return end
local UI = KoboldsShinyUI
local E = NS.E
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local DIM, RED, GOLD, GREEN = NS.DIM, NS.RED, NS.GOLD, NS.GREEN
local money, itemName, settings, try = NS.money, NS.itemName, NS.settings, NS.try

local SPELL = 13262        -- Disenchant
local MIN_CASTS = 20       -- logged disenchants a band needs before its own rates replace the table
local MAX_LOG = 500
local CAST_DEFAULT = 3.0   -- seconds, until a cast was seen (assumed)
local LOOT_WINDOW = 4      -- seconds after the cast in which a loot window counts as its loot
local TOUCH_WINDOW = 2     -- seconds before the cast starts in which a bag item counts as its target
local DAY_ZERO = NS.DAY_ZERO or 1577836800

-- ---- the tables (the original game's, UNCONFIRMED for Forever) ------------------------------------------------------
-- Green armour by item level: { from, to, dust, essence, shard }, each { item, chance, least, most }.
-- Green weapons: the same items and the same shard chance, with the dust's and the essence's chances swapped.
local GREEN_BANDS = {
  { 5, 15, { 10940, 0.80, 1, 2 }, { 10938, 0.20, 1, 2 } },                              -- Strange Dust, Lesser Magic Essence
  { 16, 20, { 10940, 0.75, 2, 3 }, { 10939, 0.20, 1, 2 }, { 10978, 0.05, 1, 1 } },      -- Strange Dust, Greater Magic Essence, Small Glimmering Shard
  { 21, 25, { 10940, 0.75, 4, 6 }, { 10998, 0.15, 1, 2 }, { 10978, 0.10, 1, 1 } },      -- Strange Dust, Lesser Astral Essence, Small Glimmering Shard
  { 26, 30, { 11083, 0.75, 1, 2 }, { 11082, 0.20, 1, 2 }, { 11084, 0.05, 1, 1 } },      -- Soul Dust, Greater Astral Essence, Large Glimmering Shard
  { 31, 35, { 11083, 0.75, 2, 5 }, { 11134, 0.20, 1, 2 }, { 11138, 0.05, 1, 1 } },      -- Soul Dust, Lesser Mystic Essence, Small Glowing Shard
  { 36, 40, { 11137, 0.75, 1, 2 }, { 11135, 0.20, 1, 2 }, { 11139, 0.05, 1, 1 } },      -- Vision Dust, Greater Mystic Essence, Large Glowing Shard
  { 41, 45, { 11137, 0.75, 2, 5 }, { 11174, 0.20, 1, 2 }, { 11177, 0.05, 1, 1 } },      -- Vision Dust, Lesser Nether Essence, Small Radiant Shard
  { 46, 50, { 11176, 0.75, 1, 2 }, { 11175, 0.20, 1, 2 }, { 11178, 0.05, 1, 1 } },      -- Dream Dust, Greater Nether Essence, Large Radiant Shard
  { 51, 55, { 11176, 0.75, 2, 5 }, { 16202, 0.20, 1, 2 }, { 14343, 0.05, 1, 1 } },      -- Dream Dust, Lesser Eternal Essence, Small Brilliant Shard
  { 56, 60, { 16204, 0.75, 1, 2 }, { 16203, 0.20, 1, 2 }, { 14344, 0.05, 1, 1 } },      -- Illusion Dust, Greater Eternal Essence, Large Brilliant Shard
  { 61, 65, { 16204, 0.75, 2, 5 }, { 16203, 0.20, 2, 3 }, { 14344, 0.05, 1, 1 } },      -- Illusion Dust, Greater Eternal Essence, Large Brilliant Shard
}
-- Seen in game (the owner's own log, 2026-12-24): green WEAPONS of these two bands give Greater Magic Essence
-- where the original game gave an Astral essence. Dire Wand (item level 26) 4 casts of 5, Hefty Battlehammer
-- (25) 1 of 1, each 1 or 2. No green armour of these bands has given an essence yet, so armour keeps the table.
-- [band's first item level] = { item, least, most }
local WEAPON_ESSENCE = {
  [21] = { 10939, 1, 2 },
  [26] = { 10939, 1, 2 },
}
-- Blue, armour and weapons alike: always one shard. { from, to, item, least, most }
local BLUE_BANDS = {
  { 1, 25, 10978, 1, 1 }, { 26, 30, 11084, 1, 1 }, { 31, 35, 11138, 1, 1 }, { 36, 40, 11139, 1, 1 },
  { 41, 45, 11177, 1, 1 }, { 46, 50, 11178, 1, 1 }, { 51, 55, 14343, 1, 1 }, { 56, 999, 14344, 1, 1 },
}
-- Forever players report singles even at 61 (including Ironfeather Leggings). Budget
-- one until measured. Keep the two keys distinct so prior log samples still apply.
local EPIC_BANDS = {
  { 40, 45, 11177, 2, 4 }, { 46, 50, 11178, 2, 4 }, { 51, 55, 14343, 2, 4 }, { 56, 60, 20725, 1, 1 }, { 61, 999, 20725, 1, 1 },
}
-- Every material of the tables, in the order they are scanned (checked against the names in Data.lua, 2026-11-11):
-- dusts, essences (lesser, greater), shards (small, large), Nexus Crystal.
local MATS = { 10940, 11083, 11137, 11176, 16204,
  10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203,
  10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725 }
NS.DE_MATS = MATS
NS.DE_MIN_CASTS = MIN_CASTS
local dustOrEssence = {}
for _, band in ipairs(GREEN_BANDS) do
  dustOrEssence[band[3][1]], dustOrEssence[band[4][1]] = true, true
end

local function line(item, chance, lo, hi)
  return { item = item, chance = chance, min = lo, max = hi, avg = (lo + hi) / 2 }
end

-- The band an item falls in and the table's lines for it: key ("2:armor:26"), lines; nil when the tables have none.
local function bandOf(q, kind, ilvl)
  if type(q) ~= "number" or type(ilvl) ~= "number" or (kind ~= "armor" and kind ~= "weapon") then return nil end
  if q == 2 then
    for _, b in ipairs(GREEN_BANDS) do
      if ilvl >= b[1] and ilvl <= b[2] then
        local dust, ess, shard = b[3], b[4], b[5]
        local dc, ec = dust[2], ess[2]
        if kind == "weapon" then
          dc, ec = ec, dc   -- weapons: mostly essence
          local seen = WEAPON_ESSENCE[b[1]]
          if seen then ess = { seen[1], ess[2], seen[2], seen[3] } end
        end
        local lines = { line(dust[1], dc, dust[3], dust[4]), line(ess[1], ec, ess[3], ess[4]) }
        if shard then lines[3] = line(shard[1], shard[2], shard[3], shard[4]) end
        table.sort(lines, function(a, c) return a.chance > c.chance end)
        return "2:" .. kind .. ":" .. b[1], lines
      end
    end
    return nil
  end
  local list = q == 3 and BLUE_BANDS or (q == 4 and EPIC_BANDS or nil)
  for _, b in ipairs(list or {}) do
    if ilvl >= b[1] and ilvl <= b[2] then
      return q .. ":" .. kind .. ":" .. b[1], { line(b[3], 1, b[4], b[5]) }
    end
  end
  return nil
end
NS.deBandOf = bandOf

-- ---- saved ----------------------------------------------------------------------------------------------------------

local rev = 0   -- goes up when the log gains a cast: outcomes and the page's list are worked out again

local function store()
  if type(KoboldsShinyDB) ~= "table" then KoboldsShinyDB = {} end
  local d = KoboldsShinyDB.de
  if type(d) ~= "table" then
    d = {}
    KoboldsShinyDB.de = d
  end
  if type(d.log) ~= "table" then d.log = {} end
  if type(d.bands) ~= "table" then d.bands = {} end
  return d
end

local function now()
  return try(GetTime) or 0
end

function NS.deCast()
  local d = type(KoboldsShinyDB) == "table" and KoboldsShinyDB.de or nil
  local c = type(d) == "table" and tonumber(d.cast) or nil
  if c and c > 0 then return c, true end
  return CAST_DEFAULT, false
end

-- ---- what an item is --------------------------------------------------------------------------------------------------
-- Quality, item level and class are the game's own (C_Item.GetItemInfo: 3rd, 4th and 12th value; class 2 weapon,
-- 4 armour). They never change, so an answer is kept; an item whose data is not loaded yet is asked for once.
local static, asked, staticRev = {}, {}, 0

local function itemStatic(id)
  if type(id) ~= "number" or id <= 0 or NS.noDisenchant[id] then return nil end
  local s = static[id]
  if s ~= nil then return s or nil end
  local CI = C_Item
  if type(CI) ~= "table" or type(CI.GetItemInfo) ~= "function" then return nil end
  local ok, name, _, q, ilvl, _, _, _, _, _, _, _, classID = pcall(CI.GetItemInfo, id)
  if not ok or name == nil or type(q) ~= "number" or type(classID) ~= "number" or type(ilvl) ~= "number" then
    if not asked[id] then
      asked[id] = true
      if type(CI.RequestLoadItemDataByID) == "function" then pcall(CI.RequestLoadItemDataByID, id) end
    end
    return nil
  end
  local kind = classID == 2 and "weapon" or (classID == 4 and "armor" or nil)
  if kind and q >= 2 and q <= 4 and type(ilvl) == "number" then
    s = { q = q, ilvl = ilvl, kind = kind, name = name }
  else
    s = false
  end
  static[id] = s
  staticRev = staticRev + 1
  return s or nil
end

-- A whole-house scan also sees world drops. Prefer live item facts. On a cold cache use the
-- shared catalog so we needn't request every item in the auction house from the server.
local catalog, catalogGear = nil, {}
function NS.deGearInfo(id)
  if type(id) ~= "number" or id <= 0 or NS.noDisenchant[id] then return nil end
  if static[id] ~= nil then return static[id] or nil end
  local CI = C_Item
  if CI and not CI.IsItemDataCachedByID then
    local s = itemStatic(id)
    if static[id] ~= nil then return s end
  elseif CI and CI.IsItemDataCachedByID then
    local ok, ready = pcall(CI.IsItemDataCachedByID, id)
    if ok and ready then
      local s = itemStatic(id)
      if static[id] ~= nil then return s end
    end
  end
  if catalogGear[id] ~= nil then return catalogGear[id] or nil end
  if not catalog and KoboldDB and KoboldDB.part then catalog = KoboldDB.part("Items") end
  local row = catalog and catalog.item(id)
  if row then
    local kind = row.class == 2 and "weapon" or (row.class == 4 and "armor" or nil)
    local info = kind and row.quality and row.quality >= 2 and row.quality <= 4 and row.item_level
      and { q = row.quality, ilvl = row.item_level, kind = kind, name = row.name } or false
    catalogGear[id] = info
    return info or nil
  end
  local info = itemStatic(id)
  return info, static[id] == nil
end

-- Also available to Shopping and Find in AH while the client's name cache warms up.
function NS.deGearName(id)
  local s = static[id] or catalogGear[id]
  if s then return s.name end
  if not catalog and KoboldDB and KoboldDB.part then catalog = KoboldDB.part("Items") end
  local row = catalog and catalog.item(id)
  return row and row.name
end

function NS.deCanPrice(id)
  local s, pending = NS.deGearInfo(id)
  return s ~= nil and bandOf(s.q, s.kind, s.ilvl) ~= nil, pending
end

function NS.deForget()   -- for tests: what the game said about items is asked again
  static, asked = {}, {}
  catalogGear = {}
  staticRev = staticRev + 1
  rev = rev + 1
end

-- ---- outcomes ---------------------------------------------------------------------------------------------------------

local outCache = {}   -- [band key] = { rev, lines, est, n }

-- The rates of a band: the log's once it has MIN_CASTS casts, else the table's.
local function bandLines(key, tableLines)
  local c = outCache[key]
  if c and c.rev == rev then return c.lines, c.est, c.n end
  local b = store().bands[key]
  local n = type(b) == "table" and tonumber(b.n) or 0
  local lines, est = tableLines, true
  if n >= MIN_CASTS and type(b.got) == "table" then
    lines, est = {}, false
    for item, g in pairs(b.got) do
      local casts, qty = tonumber(g[1]) or 0, tonumber(g[2]) or 0
      if type(item) == "number" and casts > 0 then
        lines[#lines + 1] = { item = item, chance = casts / n, min = tonumber(g[3]) or 1, max = tonumber(g[4]) or 1, avg = qty / casts }
      end
    end
    table.sort(lines, function(a, c2)
      if a.chance ~= c2.chance then return a.chance > c2.chance end
      return a.item < c2.item
    end)
    if #lines == 0 then lines, est = tableLines, true end
  end
  outCache[key] = { rev = rev, lines = lines, est = est, n = n }
  return lines, est, n
end

function NS.deAuctionRevision() return rev, staticRev end

function NS.deOutcome(itemID, auction)
  local s = NS.deGearInfo(itemID)
  if not s then return nil end
  local key, tableLines = bandOf(s.q, s.kind, s.ilvl)
  if not key then return nil end
  -- Ironfeather Leggings in Forever. Results from other epics in this band
  -- must not override what the player confirmed for this specific item.
  if itemID == 252486 and s.q == 4 then
    return { quality = s.q, ilvl = s.ilvl, kind = s.kind, band = key, est = true,
      fixed = true, n = 0, lines = { line(20725, 1, 1, 1) } }
  end
  -- This optional scenario is applied only to fresh base ranges. Never adjust recorded drops.
  local boosted = auction and auction.salvager or (not auction and settings().deSalvager)
  if boosted and s.q == 2 then
    for _, l in ipairs(tableLines) do
      if dustOrEssence[l.item] then
        l.max, l.avg = l.max + 1, l.avg + 0.5
      end
    end
    return { quality = s.q, ilvl = s.ilvl, kind = s.kind, band = key, est = true, boosted = true, n = 0, lines = tableLines }
  end
  local lines, est, n = bandLines(key, tableLines)
  return { quality = s.q, ilvl = s.ilvl, kind = s.kind, band = key, est = est, n = n, lines = lines }
end

-- ---- value --------------------------------------------------------------------------------------------------------

-- The vendor value of a material when the game has said it (the scans read it), else 0: the floor under an
-- AH price, as for a product.
local function gameSell(item)
  local g = type(KoboldsShinyDB) == "table" and KoboldsShinyDB.sell or nil
  local v = type(g) == "table" and tonumber(g[item]) or nil
  return (v and v > 0) and v or 0
end

local function anyCtx()
  local c = NS.state("Enchanting")
  return c and c.ctx or nil
end

-- What one unit of a disenchant material sells for: the engine's AH sale (ctx.saleEach), or its vendor value
-- when that is more or when too few are listed. nil when it was never scanned (or nothing counts).
local function matEach(ctx, item)
  local fl = gameSell(item)
  local net, ahp, listed = ctx.saleEach(item, fl)
  if fl > 0 and listed ~= nil and (net == nil or fl > net) then return fl, "vendor", ahp, listed end
  return net, net and "AH" or nil, ahp, listed
end

function NS.deValue(itemID, ctx, auction)
  local o = NS.deOutcome(itemID, auction)
  if not o then return nil, false, nil end
  ctx = ctx or anyCtx()
  if not (ctx and ctx.saleEach) then return 0, false, { o = o, lines = {} } end
  local total, known, lines = 0, true, {}
  for i, l in ipairs(o.lines) do
    local each, how, ahp, listed = matEach(ctx, l.item)
    local v = each and l.chance * l.avg * each or nil
    if v then total = total + v else known = false end
    lines[i] = { item = l.item, chance = l.chance, min = l.min, max = l.max, avg = l.avg, each = each, how = how, ahp = ahp, listed = listed, value = v }
  end
  return total, known, { o = o, lines = lines }
end

-- For the engine (env.deValue in Ledger.lua): the product's disenchant value and the seconds a disenchant takes
-- (the cast and the gap between casts), only when every outcome material has a price.
function NS.deFor(ctx, r)
  if not (r and r.made and r.made > 0) then return nil end
  local v, known = NS.deValue(r.made, ctx)
  if v == nil or not known then return nil end
  return v, (NS.deCast()) + (ctx.opts.gap or 0)
end

function NS.deScanIDs()
  local ids, seen = {}, {}
  for _, id in ipairs(MATS) do
    seen[id] = true
    ids[#ids + 1] = id
  end
  local extra = {}   -- a material Forever gives that the tables do not know
  local d = type(KoboldsShinyDB) == "table" and KoboldsShinyDB.de or nil
  for _, b in pairs(type(d) == "table" and type(d.bands) == "table" and d.bands or {}) do
    for item in pairs(type(b) == "table" and type(b.got) == "table" and b.got or {}) do
      if type(item) == "number" and not seen[item] then
        seen[item] = true
        extra[#extra + 1] = item
      end
    end
  end
  table.sort(extra)
  for _, id in ipairs(extra) do ids[#ids + 1] = id end
  return ids
end

-- ---- the log: watching your own disenchants ---------------------------------------------------------------------------

local pend = { start = false, target = false, done = false, item0 = false, cast = false, item = false, itemAt = 0, src = false, name = false, nameAt = 0,
  empty = false }   -- empty: a loot window came up for this cast with no item in it yet
local byName   -- lower-case name -> item id, for the things recipes make

local function spellName(id)
  local n
  if type(C_Spell) == "table" then n = try(C_Spell.GetSpellName, id) end
  if type(n) ~= "string" and type(GetSpellInfo) == "function" then n = try(GetSpellInfo, id) end
  return type(n) == "string" and n or nil
end

local function isDisenchant(spellID)
  if spellID == SPELL then return true end
  if type(spellID) ~= "number" then return false end
  local a, b = spellName(spellID), spellName(SPELL) or "Disenchant"
  return a ~= nil and a == b
end

local function idOfName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local id = tonumber(name:match("item:(%d+)"))   -- a link
  if id then return id end
  if type(C_Item) == "table" then
    local got = try(C_Item.GetItemInfoInstant, name)
    if type(got) == "number" and got > 0 then return got end
  end
  if not byName then
    byName = {}
    for _, r in ipairs(NS.data().recipes) do
      if r.made > 0 and r.name and not byName[r.name:lower()] then byName[r.name:lower()] = r.made end
    end
  end
  return byName[name:lower()]
end

-- A bag item something was just done to (a spell put on it, among other things): remembered for a moment.
local function touch(item, src)
  if type(item) == "number" and item > 0 then
    pend.item, pend.itemAt, pend.src = item, now(), src
  end
end

local function touchSlot(bag, slot, src)
  local C = C_Container
  local id
  if type(C) == "table" then id = try(C.GetContainerItemID, bag, slot) end
  if type(id) ~= "number" and type(GetContainerItemID) == "function" then id = try(GetContainerItemID, bag, slot) end
  touch(id, src)
end

local function recentTouch(window)
  if pend.item and now() - pend.itemAt <= window then return pend.item, pend.src end
  if pend.name and now() - pend.nameAt <= window then
    local id = idOfName(pend.name)
    if id then return id, "sent" end
  end
  return nil
end

-- One disenchant and what it gave: item = the id or nil, loot = { { id, qty }, ... }.
local function record(item, loot)
  local d = store()
  local s = item and itemStatic(item) or nil
  local parts, sum, order = {}, {}, {}
  for _, l in ipairs(loot) do
    if not sum[l[1]] then order[#order + 1] = l[1] end
    sum[l[1]] = (sum[l[1]] or 0) + l[2]
  end
  for _, id in ipairs(order) do parts[#parts + 1] = id .. ":" .. sum[id] end
  local day = floor(((try(time) or 0) - DAY_ZERO) / 86400)
  d.log[#d.log + 1] = table.concat({ day, item or "", s and s.q or "", s and s.ilvl or "", s and s.kind or "", table.concat(parts, ",") }, ";")
  while #d.log > MAX_LOG do table.remove(d.log, 1) end
  local key = s and bandOf(s.q, s.kind, s.ilvl) or nil
  if key then
    local b = d.bands[key]
    if type(b) ~= "table" then
      b = { n = 0, got = {} }
      d.bands[key] = b
    end
    if type(b.got) ~= "table" then b.got = {} end
    b.n = (tonumber(b.n) or 0) + 1
    for _, id in ipairs(order) do
      local g = b.got[id]
      if type(g) ~= "table" then
        g = { 0, 0, sum[id], sum[id] }
        b.got[id] = g
      end
      g[1], g[2] = (tonumber(g[1]) or 0) + 1, (tonumber(g[2]) or 0) + sum[id]
      g[3], g[4] = min(tonumber(g[3]) or sum[id], sum[id]), max(tonumber(g[4]) or sum[id], sum[id])
    end
  end
  rev = rev + 1
  if NS.bump then NS.bump() end   -- values that came from the table may now come from the log
  if NS.refreshSoon then pcall(NS.refreshSoon, 1) end
  return key
end

local function readLoot()
  local n = type(GetNumLootItems) == "function" and try(GetNumLootItems) or 0
  local loot = {}
  for slot = 1, tonumber(n) or 0 do
    local link = type(GetLootSlotLink) == "function" and try(GetLootSlotLink, slot) or nil
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
    local qty = 1
    if type(GetLootSlotInfo) == "function" then
      local _, _, q = try(GetLootSlotInfo, slot)
      if type(q) == "number" and q > 0 then qty = q end
    end
    if id then loot[#loot + 1] = { id, qty } end
  end
  return loot
end

local function onEvent(event, a1, a2, a3, a4)
  if event == "UNIT_SPELLCAST_SENT" then            -- unit, target name, cast id, spell id
    if a1 == "player" and isDisenchant(a4) and type(a2) == "string" and a2 ~= "" then
      pend.name, pend.nameAt = a2, now()
    end
  elseif event == "UNIT_SPELLCAST_START" then       -- unit, cast id, spell id
    if a1 == "player" and isDisenchant(a3) then
      pend.start = now()
      local item = recentTouch(TOUCH_WINDOW)
      pend.target = item or false
    end
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
    if a1 == "player" and isDisenchant(a3) and pend.start then
      pend.start, pend.target = false, false
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if a1 == "player" and isDisenchant(a3) then
      local t = now()
      if pend.start then
        local took = t - pend.start
        if took >= 0.5 and took <= 30 then
          took = floor(took * 10 + 0.5) / 10
          local d = store()
          if d.cast ~= took then
            d.cast = took
            if NS.bump then NS.bump() end
          end
          pend.cast = took
        end
      end
      local item = pend.target or recentTouch(TOUCH_WINDOW + 6) or false   -- no START seen: a bag item touched just before
      pend.done, pend.item0, pend.empty = t, item, false
      pend.start, pend.target = false, false
    end
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    if pend.done and now() - pend.done <= LOOT_WINDOW then
      local loot = readLoot()
      if #loot == 0 then
        -- LOOT_READY can come before the window is filled: LOOT_OPENED of the same window follows. The cast stays
        -- waiting only until that window closes (LOOT_CLOSED below), so another window is never taken for it.
        pend.empty = true
        return
      end
      local item = pend.item0 or nil
      pend.done, pend.item0, pend.empty = false, false, false
      record(item, loot)
    elseif pend.done then   -- too long after the cast: not counted
      pend.done, pend.item0, pend.empty = false, false, false
    end
  elseif event == "LOOT_CLOSED" then
    -- the window that came up for the cast closed without showing an item: the cast is not waited for any longer
    if pend.done and pend.empty then
      pend.done, pend.item0, pend.empty = false, false, false
    end
  end
end

-- Never lets a mistake here reach the game.
function NS.deEvent(event, ...)
  pcall(onEvent, event, ...)
end

do
  local watcher = CreateFrame("Frame")
  watcher:SetScript("OnEvent", function(_, event, ...) NS.deEvent(event, ...) end)
  for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do
    pcall(watcher.RegisterEvent, watcher, event)
  end
  -- Which bag item a spell was put on: post-hooks only, on functions that exist; nothing is replaced or called.
  if type(hooksecurefunc) == "function" then
    local C = C_Container
    if type(C) == "table" then
      for _, name in ipairs({ "UseContainerItem", "PickupContainerItem" }) do
        if type(C[name]) == "function" then
          pcall(hooksecurefunc, C, name, function(bag, slot) pcall(touchSlot, bag, slot, name) end)
        end
      end
    end
    for _, name in ipairs({ "UseContainerItem", "PickupContainerItem" }) do
      if type(_G[name]) == "function" then
        pcall(hooksecurefunc, name, function(bag, slot) pcall(touchSlot, bag, slot, name) end)
      end
    end
    for _, name in ipairs({ "SpellTargetItem", "UseItemByName" }) do
      if type(_G[name]) == "function" then
        pcall(hooksecurefunc, name, function(what)
          pcall(function() touch(idOfName(what), name) end)
        end)
      end
    end
  end
  -- item data that arrived: the Disenchant page lists more recipes
  local loader = CreateFrame("Frame")
  loader:SetScript("OnEvent", function(_, _, id, success)
    if success ~= false and id and (asked[id] or catalogGear[id] ~= nil) and static[id] == nil then
      itemStatic(id)
      if static[id] ~= nil and NS.bump then NS.bump() end
    end
    local page = NS.currentPage and NS.currentPage() or nil
    if page and page.key == "disenchant" and NS.refreshSoon then pcall(NS.refreshSoon, 1) end
  end)
  pcall(loader.RegisterEvent, loader, "GET_ITEM_INFO_RECEIVED")
end

-- ---- /koboldde ----------------------------------------------------------------------------------------------------------

local function say(msg)
  if type(NS.say) == "function" then NS.say(msg) else print(msg) end
end

-- "2:armor:26" -> "green armor 26+"
local QUALITY = { [2] = "green", [3] = "blue", [4] = "epic" }
local function bandText(key)
  local q, kind, lo = tostring(key):match("^(%d):(%a+):(%d+)$")
  if not q then return tostring(key) end
  return (QUALITY[tonumber(q)] or q) .. " " .. kind .. " from item level " .. lo
end
NS.deBandText = bandText

function NS.deSummary()
  local d = store()
  local keys, casts, measured = {}, 0, 0
  for key, b in pairs(d.bands) do
    if type(b) == "table" then
      keys[#keys + 1] = key
      casts = casts + (tonumber(b.n) or 0)
      if (tonumber(b.n) or 0) >= MIN_CASTS then measured = measured + 1 end
    end
  end
  table.sort(keys)
  local cast, seen = NS.deCast()
  return { logged = #d.log, casts = casts, bands = keys, measured = measured, cast = cast, castSeen = seen }
end

SLASH_KOBOLDSSHINYDE1 = "/koboldde"
SLASH_KOBOLDSSHINYDE2 = "/ledgerde"   -- the name before the addon was renamed
SLASH_KOBOLDSSHINYDE3 = "/keboldde"   -- the old spelling of the name (until 2026-12-13)
SlashCmdList["KOBOLDSSHINYDE"] = function(msg)
  local cmd = string.lower((msg or ""):match("^%s*(.-)%s*$"))
  local d = store()
  if cmd == "log" then
    local n = #d.log
    if n == 0 then
      say("No disenchant logged yet. The log fills by itself when you disenchant something.")
      return
    end
    say("The last " .. min(15, n) .. " of " .. n .. " disenchants (day;item;quality;item level;kind;what it gave):")
    for i = max(1, n - 14), n do print(d.log[i]) end
  elseif cmd == "" then
    local s = NS.deSummary()
    say(string.format("Disenchants logged: %d (%d with a known item). Disenchant cast: %.1f s%s.", s.logged, s.casts, s.cast, s.castSeen and ", seen in game" or ", assumed until one is seen"))
    if #s.bands == 0 then
      say("No band has a disenchant yet: every outcome is the original game's table (~), not confirmed for Forever.")
    end
    for _, key in ipairs(s.bands) do
      local b = d.bands[key]
      local n = tonumber(b.n) or 0
      local parts = {}
      for item, g in pairs(type(b.got) == "table" and b.got or {}) do
        parts[#parts + 1] = string.format("%s %.0f%% x%.1f", itemName(item), 100 * (tonumber(g[1]) or 0) / max(1, n), (tonumber(g[2]) or 0) / max(1, tonumber(g[1]) or 1))
      end
      table.sort(parts)
      say("  " .. bandText(key) .. ": " .. n .. " casts, " .. (n >= MIN_CASTS and "measured" or ("the table is used until " .. MIN_CASTS)) .. ". " .. table.concat(parts, ", "))
    end
  else
    say("Usage: /koboldde [log]. It only watches your own disenchants; /koboldscan de reads the materials' prices.")
  end
end

-- ---- the scan -------------------------------------------------------------------------------------------------------

local SCAN_TIP = "Every dust, essence, shard and crystal a disenchant can give: the prices the Disenchant page values gear with."
if type(NS.scanPresetAdd) == "function" and not NS.dePresetAdded then
  NS.dePresetAdded = true
  if type(NS.SCAN_NAME) == "table" and not NS.SCAN_NAME.de then NS.SCAN_NAME.de = "Disenchant materials" end
  NS.scanPresetAdd(function()
    return { key = "de", word = "de", count = #NS.deScanIDs(), tip = SCAN_TIP }
  end)
end

-- ---- the Disenchant page: the model ---------------------------------------------------------------------------------------
-- Every gear recipe of the nine professions whose product has an outcome, with what disenchanting one craft's
-- product gives against what it costs to make. The cost and the cast time are the Craft page's figures
-- (NS.figures: the parts approach that earns the most per hour), taken from each profession's shared context.
--
-- Rows: { cols = { Recipe, Profession, Disenchants into, Value, Materials, Profit, Per hour, Vendor, AH }, item,
--   recipe, deRecipe = recipe id, action (a click selects it), menu = true (right click: the usual menu, with Sells
--   at), sellStep, value / known / cost / profit / ph / vend / ah (numbers or nil), est, band, best = "de" |
--   "vendor" | "ah" (the outlet that pays most), prof, tip }; or one row with `empty` (shown as the empty state).

local HEADS = { "Recipe", "Profession", "Disenchants into", "Value", "Materials", "Profit", "Per hour", "Vendor", "AH" }
local SHORT = { Alchemy = "Alchemy", Blacksmithing = "Smithing", Cooking = "Cooking", Enchanting = "Enchanting", Engineering = "Engineering",
  ["First Aid"] = "First Aid", Leatherworking = "Leather", Mining = "Mining", Tailoring = "Tailoring" }
local ICON = "Interface\\Icons\\INV_Enchant_Disenchant"
local search = ""
local selID = nil          -- the recipe whose outcomes the pane shows
local listCache = nil      -- { key, list }
local lastStatus = ""
local lastCounts = { shown = 0, all = 0, measured = 0, est = 0, loading = 0 }
local page

local function signed(v)
  if v == nil then return DIM .. "-|r" end
  if v >= 0 then return GREEN .. "+" .. money(v) .. "|r" end
  return RED .. "-" .. money(-v) .. "|r"
end

local function secsText(v)
  if v == nil then return "?" end
  if v >= 90 then return string.format("%.1f min", v / 60) end
  return string.format("%.1fs", v)
end

local function pct(x)
  local p = 100 * x
  if p > 0 and p < 1 then return "<1%" end
  return string.format("%.0f%%", p)
end

local function qtyText(l)
  if l.min == l.max then return tostring(l.min) end
  return l.min .. "-" .. l.max
end

local function anyMatPriced()
  local items = NS.realmItems()
  for _, id in ipairs(NS.deScanIDs()) do
    local L = E.parseLadder(items[id])
    if L and #L.tiers > 0 then return true end
  end
  return false
end

-- One recipe's figures for the page: nil when its product has no outcome (or its data is not loaded yet).
local function entryOf(c, r)
  local o = NS.deOutcome(r.made)
  if not o then return nil end
  local ctx = c.ctx
  local f = NS.figures(c, r)
  local x = f.x
  local dv, dknown, dd = NS.deValue(r.made, ctx)
  local e = { r = r, prof = r.prof, o = o, dd = dd, f = f, mk = f.mk, can = f.known and true or false, est = o.est, known = dknown }
  e.value = dv and dv * f.mk or nil
  e.cost = x.cost
  local dsecs = f.mk * ((NS.deCast()) + (ctx.opts.gap or 0))
  local craft = x.secs and (x.secs - (x.way == "DE" and (x.dsecs or 0) or 0)) or nil   -- the craft alone
  e.craftSecs, e.deSecs = craft, dsecs
  e.secs = craft and (craft + dsecs) or nil
  if dknown and e.value and e.cost then
    e.profit = e.value - e.cost
    e.ph = (e.secs and e.secs > 0) and e.profit / e.secs * 3600 or nil
  end
  e.vend = r.sell and r.sell * f.mk or nil
  local net, ahp, listed = ctx.saleEach(r.made, r.sell)
  e.ah, e.ahp, e.listed = net and net * f.mk or nil, ahp, listed
  local best, top = nil, nil
  for _, pair in ipairs({ { "de", dknown and e.value or nil }, { "vendor", e.vend }, { "ah", e.ah } }) do
    if pair[2] and (top == nil or pair[2] > top) then best, top = pair[1], pair[2] end
  end
  e.best = best
  e.into = o.lines[1] and itemName(o.lines[1].item) or ""
  return e
end

-- Every gear recipe with an outcome, of all nine professions; kept until a price, a plan or the log changes.
local function allEntries()
  local d = NS.data()
  local states, sig = {}, {}
  for _, prof in ipairs(d.profs) do
    local c = NS.state(prof)
    states[prof] = c
    sig[#sig + 1] = c.sig
  end
  local plans = table.concat(sig, "#")
  local function keyNow() return rev .. "#" .. staticRev .. "#" .. (NS.version and NS.version() or 0) .. "#" .. plans end
  if listCache and listCache.key == keyNow() then return listCache.list, listCache.gear, listCache.loading end
  local list, gear, loading = {}, 0, 0
  local function include(r)
    if not NS.noDisenchant[r.made] then
      local shape, pending = NS.deGearInfo(r.made)
      local e = shape and entryOf(states[r.prof] or NS.state(r.prof), r)
      if e then list[#list + 1] = e end
      if pending then loading = loading + 1 end
      if r.gear or shape then gear = gear + 1 end
    end
  end
  for _, r in ipairs(NS.catalog().gear) do include(r) end
  for _, r in ipairs(NS.observedBills()) do include(r) end
  -- the key is taken after the list was built: reading the items' data for it moved staticRev
  listCache = { key = keyNow(), list = list, gear = gear, loading = loading }
  return list, gear, loading
end

local SORT = {
  function(e) return e.r.name end,
  function(e) return e.prof end,
  function(e) return e.into end,
  function(e) return e.value end,
  function(e) return e.cost end,
  function(e) return e.profit end,
  function(e) return e.ph end,
  function(e) return e.vend end,
  function(e) return e.ah end,
}

function NS.deSortBy(k)
  local S = settings()
  if (S.deSort or 6) == k then S.deDesc = not (S.deDesc ~= false) else S.deSort, S.deDesc = k, k >= 4 end   -- numbers start high to low
  if NS.resetScroll then NS.resetScroll() end
  NS.refresh()
end

function NS.deSelect(recipeID)
  selID = recipeID
  if page and type(page.pane) == "table" and type(page.pane.list) == "table" then page.pane.list.offset = 0 end
  NS.refresh()
end
function NS.deSelected() return selID end

function NS.deFind(text)   -- the Find box (also for tests)
  search = tostring(text or "")
end

function NS.deStatus() return lastStatus end
function NS.deCounts() return lastCounts end

local function resetFilters()
  local S = settings()
  S.deProf, S.deMine, S.dePriced = nil, nil, nil
  search = ""
  if page and type(page.eFind) == "table" then pcall(page.eFind.SetText, page.eFind, "") end
  if NS.resetScroll then NS.resetScroll() end
  NS.refresh()
end

function NS.deRows()
  local S = settings()
  local SCAN = NS.scanLabel and NS.scanLabel("de") or "Scan disenchant materials"
  -- the quick scan (the whole auction house in one request), when the scanner has it
  local QUICK = (type(KoboldsShinyScan_HasQuick) == "function" and NS.scanLabel) and NS.scanLabel("quick") or nil
  local all, gear, loading = allEntries()
  local cast, castSeen = NS.deCast()
  local castNote = string.format("disenchant cast %.1f s%s", cast, castSeen and "" or " (assumed)")
  lastCounts = { shown = 0, all = #all, measured = 0, est = 0, loading = loading }

  if #all == 0 and not anyMatPriced() then
    lastStatus = DIM .. "No disenchant material has a price yet: " .. SCAN .. " at the auction house.|r"
    return { { left = "No disenchant prices yet. " .. SCAN .. " at the auction house (a few seconds).",
      empty = { icon = ICON, title = "No disenchant prices yet",
        text = "What a disenchant is worth comes from the auction house prices of dusts, essences, shards and crystals. " .. SCAN .. " reads all "
          .. #NS.deScanIDs() .. " of them (a few seconds, at the auction house)."
          .. (QUICK and (" " .. QUICK .. " reads them too, with the gear itself.") or ""),
        button = SCAN, onClick = function() NS.scanButton("de") end,
        button2 = QUICK, onClick2 = QUICK and function() NS.scanButton("quick") end or nil } } }, "Disenchant"
  end
  if #all == 0 then
    lastStatus = DIM .. (loading > 0 and (loading .. " items are still being loaded by the game.") or "No gear recipe has a disenchant outcome.") .. "|r"
    return { { left = loading > 0 and "The game is still loading the items the recipes make. They appear here as they arrive."
        or "No gear recipe has a disenchant outcome.",
      empty = { icon = ICON, title = loading > 0 and "Loading items" or "Nothing to disenchant",
        text = loading > 0 and ("Quality and item level come from the game, which loads them when asked: " .. loading .. " of " .. gear .. " gear items are on their way. The list fills by itself.")
          or "None of the gear the recipes make is green, blue or epic armour or a weapon the tables cover." } } }, "Disenchant"
  end

  local needle = search:lower()
  local list = {}
  for _, e in ipairs(all) do
    local keep = true
    if S.deProf and e.prof ~= S.deProf then keep = false end
    if keep and S.deMine and not e.can then keep = false end
    if keep and S.dePriced and e.profit == nil then keep = false end
    if keep and needle ~= "" and not (NS.recipeMatches(e.r, needle) or e.into:lower():find(needle, 1, true)) then keep = false end
    if keep then list[#list + 1] = e end
  end
  if #list == 0 then
    local why = {}
    if needle ~= "" then why[#why + 1] = "Find: " .. search end
    if S.deProf then why[#why + 1] = S.deProf end
    if S.deMine then why[#why + 1] = "Only ones I can make" end
    if S.dePriced then why[#why + 1] = "Only priced" end
    lastStatus = DIM .. "0 of " .. #all .. " recipes shown.|r"
    return { { left = "No recipe matches (" .. table.concat(why, ", ") .. ").",
      empty = { icon = "Interface\\Icons\\INV_Misc_Spyglass_02", title = "No recipe matches",
        text = "No gear recipe fits " .. table.concat(why, ", ") .. "." .. (S.deMine and " Only ones I can make lists recipes this character knows: open the profession's window once so Kobold has read them." or ""),
        button = "Show all", onClick = resetFilters } } }, "Disenchant"
  end

  local key, desc = SORT[S.deSort or 6] or SORT[6], S.deDesc ~= false
  table.sort(list, function(a, b)
    local va, vb = key(a), key(b)
    if va == nil or vb == nil then
      if va == nil and vb == nil then return a.r.i < b.r.i end
      return vb == nil   -- recipes without a value go last, whichever way the column is sorted
    end
    if va == vb then return a.r.i < b.r.i end
    if desc then return va > vb end
    return va < vb
  end)

  local out = {}
  local measuredBands, estBands = {}, {}
  for _, e in ipairs(list) do
    local r, o = e.r, e.o
    if o.est then estBands[o.band] = true else measuredBands[o.band] = true end
    if o.est then lastCounts.est = lastCounts.est + 1 else lastCounts.measured = lastCounts.measured + 1 end
    local pick = S.sellPick[r.made]
    local c = NS.state(e.prof)
    local way = e.f.x.way
    local note = ""
    if r.reference and not e.can then
      note = GOLD .. "  Unverified|r"
    elseif pick == "de" then
      note = GOLD .. "  disenchant*|r"
    elseif way == "DE" then
      note = DIM .. "  disenchant|r"
    end
    local first = o.lines[1]
    local into = first and ((o.est and "~ " or "") .. itemName(first.item) .. ((first.chance < 0.995) and (DIM .. " " .. pct(first.chance) .. "|r") or "")) or (DIM .. "-|r")
    local value
    if e.known then
      value = (o.est and "~" or "") .. money(e.value)
    elseif e.value and e.value > 0 then
      value = money(e.value) .. DIM .. "?|r"   -- an outcome's material has no price: the rest of it
    else
      value = DIM .. "no price|r"
    end
    local function outlet(v, which)
      if not v then return DIM .. "-|r" end
      return (e.best == which and GREEN or "") .. money(v) .. (e.best == which and "|r" or "")
    end
    local tip = {}
    do
      local parts = {}
      for _, l in ipairs(e.dd.lines) do
        parts[#parts + 1] = pct(l.chance) .. " " .. qtyText(l) .. "x " .. itemName(l.item) .. (l.each and (" (" .. NS.plain(money(l.each)) .. " each)") or " (no price)")
      end
      tip[#tip + 1] = r.prof .. " · Spell " .. r.id .. " · Item " .. r.made
      if r.reference and not e.can then tip[#tip + 1] = GOLD .. "Unverified recipe. Profit requires a confirmed learned spell.|r" end
      tip[#tip + 1] = "Disenchants into: " .. table.concat(parts, ", ") .. "."
      if o.boosted then
        tip[#tip + 1] = GOLD .. "Arcane Salvager estimate · +0.5 dust or essence on average. Shards are unchanged.|r"
      elseif o.fixed then
        tip[#tip + 1] = "One Nexus Crystal per pair of Ironfeather Leggings."
      elseif o.est then
        local base = first.item == 20725 and "one Nexus Crystal per piece" or bandText(o.band)
        tip[#tip + 1] = DIM .. "~ Estimate for " .. base .. ". Logged " .. o.n .. " of " .. MIN_CASTS .. " disenchants in this band.|r"
      else
        tip[#tip + 1] = DIM .. "Measured from " .. o.n .. " of your own disenchants of " .. bandText(o.band) .. ".|r"
      end
      if not e.known then tip[#tip + 1] = RED .. "A material it can give has no scanned price|r: " .. SCAN .. "." end
      tip[#tip + 1] = "Materials " .. (e.cost and money(e.cost) or "not priced") .. (e.f.mode == "buy" and ", parts bought" or (e.f.mode == "craft" and ", parts made" or ""))
        .. ". Time: " .. secsText(e.craftSecs) .. " to craft, " .. secsText(e.deSecs) .. " to disenchant."
      if e.best and e.best ~= "de" then
        tip[#tip + 1] = "It pays more " .. (e.best == "ah" and "at the auction house" or "at a vendor") .. " (in green)."
      end
      tip[#tip + 1] = e.can and "You know this recipe." or (c.st.seen and "You do not know this recipe." or "Not one of this character's professions (or its window was never opened).")
      tip[#tip + 1] = "Click for the outcomes one by one."
      tip[#tip + 1] = GOLD .. "Right-click for choices|r: Sells at (Disenchant counts it that way in routes and on the Craft page), the recipe's details, scan, search, link."
    end
    out[#out + 1] = { cols = {
        NS.COLOUR[c.ctx.colour(r, e.f.at)] .. r.name .. "|r" .. note,
        SHORT[e.prof] or e.prof,
        into, value,
        e.cost and money(e.cost) or (DIM .. "no price|r"),
        signed(e.profit), e.ph and signed(e.ph) or (DIM .. "-|r"),
        outlet(e.vend, "vendor"), outlet(e.ah, "ah"),
      }, item = r.made, recipe = r.id, deRecipe = r.id, prof = e.prof, menu = true, tip = tip,
      action = function(button)   -- a click on the open recipe closes the pane (NS.detailClick)
        if not NS.detailClick(selID == r.id, button) then NS.deSelect(r.id) end
      end,
      sellStep = S.sales ~= "off" and r.made or nil,
      value = e.value, known = e.known, cost = e.cost, profit = e.profit, ph = e.ph, vend = e.vend, ah = e.ah,
      est = o.est, boosted = o.boosted, band = o.band, best = e.best, can = e.can, reference = r.reference }
  end
  lastCounts.shown = #list
  local nm, ne = 0, 0
  for _ in pairs(measuredBands) do nm = nm + 1 end
  for _ in pairs(estBands) do ne = ne + 1 end
  lastStatus = string.format("%d of %d gear recipes shown. Outcomes: %d measured, %d estimates (~) in %d bands · %s.%s",
    #list, #all, lastCounts.measured, lastCounts.est, nm + ne, castNote, loading > 0 and ("  " .. loading .. " gear items not loaded by the game (yet).") or "")
  return out, "Disenchant"
end

-- ---- the pane: one recipe's outcomes ------------------------------------------------------------------------------
-- Rows: an outcome line is { cols = { material, chance, quantity, each, value }, item, deLine = the line's numbers };
-- everything else is { left, right } with key = "value" | "craft" | "note" | "mats" | "time" | "profit" | "ph" |
-- "vendor" | "ah" | "sellsAt" (that one carries sellItem and choice: a click opens the Sells at menu).
function NS.deDetail(recipeID)
  local S = settings()
  local r = NS.catalogRecipe(recipeID)
  if not r then return {} end
  local c = NS.state(r.prof)
  local e = entryOf(c, r)
  if not e then
    return { { left = DIM .. "The game has not loaded this item yet, or it cannot be disenchanted.|r", key = "note" } }
  end
  local o, out = e.o, {}
  local function add(row)
    out[#out + 1] = row
    return row
  end
  add({ cols = { GOLD .. "Material|r", DIM .. "Odds|r", DIM .. "Qty|r", DIM .. "Each|r", DIM .. "Value|r" }, heading = true, band = true })
  for _, l in ipairs(e.dd.lines) do
    add({ cols = { NS.itemText(l.item), pct(l.chance), qtyText(l), l.each and money(l.each) or (RED .. "?|r"), l.value and money(l.value) or (DIM .. "-|r") },
      item = l.item, deLine = l,
      tip = { pct(l.chance) .. " of disenchants give " .. qtyText(l) .. " (" .. string.format("%.2f", l.avg) .. " on average).",
        l.each and ("One sells for " .. money(l.each) .. (l.how == "vendor" and " at a vendor." or (" at the auction house after the cut (listed from " .. money(l.ahp or 0) .. ", " .. (l.listed or 0) .. " listed).")))
          or ((l.listed and "Too few are listed to count a price." or "Not scanned yet: ") .. (l.listed and "" or ((NS.scanLabel and NS.scanLabel("de") or "Scan disenchant materials") .. "."))),
        "Click at the auction house to search for it." } })
  end
  add({ key = "value", left = "Expected value of one", right = e.known and ((o.est and "~" or "") .. money(e.value / e.mk)) or ((e.value and e.value > 0) and (money(e.value / e.mk) .. DIM .. "?|r") or (RED .. "no price|r")),
    tip = { "The sum of chance x average quantity x what one sells for.", "No sales cap is applied: Kobold does not know how fast these materials sell." } })
  if e.mk ~= 1 then add({ key = "craft", left = "One craft makes " .. e.mk, right = e.value and money(e.value) or (DIM .. "-|r") }) end
  if o.boosted then
    add({ key = "note", left = GOLD .. "Arcane Salvager estimate|r", wide = true, est = true })
    add({ key = "note", left = DIM .. "Base rolls +0.5 dust or essence on average.|r", wide = true, est = true,
      tip = { "Manual estimate", "The rate is unverified. Uses base ranges instead of adjusting recorded drops. Shards and crystals keep their normal yields." } })
  elseif o.fixed then
    add({ key = "note", left = DIM .. "One Nexus Crystal per pair of Ironfeather Leggings.|r", est = true, wide = true })
  elseif o.est then
    local basis = o.lines[1].item == 20725 and "one Nexus Crystal per piece" or ("the original game's table for " .. bandText(o.band))
    add({ key = "note", left = DIM .. "~ Estimate: " .. basis .. ".|r", est = true })
    add({ key = "note", left = DIM .. "Not confirmed for Forever. " .. o.n .. " of " .. MIN_CASTS .. " of your own disenchants logged.|r", est = true,
      tip = { "Once " .. MIN_CASTS .. " of your own disenchants of this band are logged, the rates they gave are used instead of the table. /koboldde shows the log." } })
  else
    add({ key = "note", left = DIM .. "Measured: " .. o.n .. " of your own disenchants of " .. bandText(o.band) .. ".|r", est = false,
      tip = { "The rates your own disenchants gave, in place of the original game's table. /koboldde shows the log." } })
  end

  add({ left = "" })
  add({ left = GOLD .. "Crafting it to disenchant|r", band = true })
  if r.reference and not e.can then
    add({ left = GOLD .. "Unverified recipe · spell " .. r.id .. "|r", wide = true,
      tip = { "Open your profession to confirm you learned this exact recipe. Only confirmed bills can show a profit." } })
  end
  add({ key = "mats", left = "Materials" .. (e.f.mode == "buy" and (DIM .. "  parts bought|r") or (e.f.mode == "craft" and (DIM .. "  parts made|r") or "")),
    right = e.cost and money(e.cost) or (RED .. "no price|r"),
    tip = { "What one craft's materials cost, the way the Craft page gets the parts (the one that earns the most per hour, unless you chose)." } })
  add({ key = "time", left = "Time", right = secsText(e.craftSecs) .. " + " .. secsText(e.deSecs) .. " disenchant",
    tip = { "The craft with the parts you make for it, then the disenchant cast" .. (select(2, NS.deCast()) and " (as seen in game)" or " (3.0 s assumed until one is seen)") .. " and the gap between casts." } })
  add({ key = "profit", left = "Profit disenchanted", right = signed(e.profit) })
  add({ key = "ph", left = "Per hour", right = e.ph and signed(e.ph) or (DIM .. "-|r") })

  add({ left = "" })
  add({ left = GOLD .. "Selling it instead|r", band = true })
  add({ key = "vendor", left = "Vendor", right = e.vend and (money(e.vend) .. ((e.cost) and ("  " .. signed(e.vend - e.cost)) or "")) or (DIM .. "unknown|r") })
  add({ key = "ah", left = "Auction house", right = e.ah and (money(e.ah) .. (e.cost and ("  " .. signed(e.ah - e.cost)) or ""))
    or (DIM .. (e.listed and ((e.ahp and "too few listed") or (e.listed > 0 and "only under vendor value" or "none listed")) or "not scanned") .. "|r"),
    tip = { "The cheapest listing not below vendor value, after the cut" .. (e.listed and (", " .. e.listed .. " listed.") or ".") } })
  if S.sales ~= "off" then
    local pick = S.sellPick[r.made]
    local x = e.f.x
    local text = pick and (NS.SELL_TEXT[pick] .. (((pick == "de" and x.way ~= "DE") or (pick == "ah" and x.way ~= "AH")) and (RED .. " n/a|r") or ""))
      or ("Auto: " .. (NS.wayLong(x.way) or "not counted"))
    add({ key = "sellsAt", left = "Sells at", right = (pick and GOLD or "") .. text .. (pick and "*|r" or ""), sellItem = r.made, choice = true,
      tip = { "Where the plans count this product as sold: routes, the Craft page and the profession window follow it.",
        "Disenchant: it counts at the expected value above and the disenchant cast is added to the craft's time.",
        GOLD .. "Click or right-click for choices.|r" } })
  end
  add({ left = "" })
  add({ key = "note", left = DIM .. "Kobold only counts: it never disenchants anything.|r" })
  return out
end

-- ---- the Disenchant page --------------------------------------------------------------------------------------------
-- Registered under "disenchant", between Craft and Shopping. One row of controls (Profession, Only ones I can
-- make, Only priced, Find, Scan disenchant materials), the list, and the pane of the selected recipe in the
-- split's right side. Sizes (all guesses until seen in game):
local DE = {
  profW = 120, mineW = 140, pricedW = 100, findW = 100, scanW = 168, quickW = 80,   -- the bar's controls
  paneHead = 54, paneFoot = 30, showW = 96, scanRecipeW = 84,
}
NS.DE = DE

-- Recipe, Profit and Per hour always stay. With the pane open the list is narrow and the others give way, the
-- highest drop number first. All nine fit the smallest window in every Row size once the pane is folded.
local COLUMNS = {
  { key = "name", title = HEADS[1], flex = 1, min = 116, sortable = true,
    tip = { "Recipe", "Gear the professions make that can be disenchanted, in its skill colour. disenchant after the name: it is counted as disenchanted (a gold * marks your own choice)." } },
  { key = "prof", title = HEADS[2], width = 56, sortable = true, drop = 6 },
  { key = "into", title = HEADS[3], width = 94, sortable = true, drop = 2,
    tip = { "Disenchants into", "The most likely outcome and its chance. ~ marks an estimate. Unmarked rates use your logged disenchants." } },
  { key = "value", title = HEADS[4], width = 60, align = "RIGHT", sortable = true, drop = 1,
    tip = { "Value", "What disenchanting one craft's product gives on average: chance x quantity x what the material sells for at the auction house, after the cut.", "~ an estimate. ? a material has no scanned price." } },
  { key = "cost", title = HEADS[5], width = 62, align = "RIGHT", sortable = true, drop = 3, tip = { "Materials", "What one craft's materials cost, as on the Craft page." } },
  { key = "profit", title = HEADS[6], width = 66, align = "RIGHT", sortable = true, tip = { "Profit", "Value less materials: what one craft earns when its product is disenchanted." } },
  { key = "ph", title = HEADS[7], width = 68, align = "RIGHT", sortable = true, tip = { "Per hour", "Profit for an hour of crafting and disenchanting: the craft's casts and one disenchant cast for each product." } },
  { key = "vend", title = HEADS[8], width = 56, align = "RIGHT", sortable = true, drop = 4, tip = { "Vendor", "What a vendor pays for one craft's product. Green: more than disenchanting it." } },
  { key = "ah", title = HEADS[9], width = 56, align = "RIGHT", sortable = true, drop = 5,
    tip = { "AH", "What one craft's product sells for at the auction house after the cut (the cheapest listing not below vendor value, with enough listed). Green: more than disenchanting it." } },
}
NS.DE_COLUMNS = COLUMNS

local PANE_COLS = {
  { key = "name", flex = 1, min = 84 },
  { key = "chance", width = 36, align = "RIGHT" },
  { key = "qty", width = 30, align = "RIGHT", drop = 2 },
  { key = "each", width = 54, align = "RIGHT", drop = 1 },
  { key = "value", width = 58, align = "RIGHT" },
}
NS.DE_PANE_COLUMNS = PANE_COLS

local function buildPane(host)
  local p = CreateFrame("Frame", "KoboldsShinyDisenchantPane", host)
  p:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
  p:SetSize(NS.WIN.detail, 300)
  p.head = UI.rule(p, 0.19, 0.15, 0.108, 1)
  p.summary, p.metrics = UI.inspectorSummary(p)
  p.caption = UI.singleLine(p, "dim")
  p.large, p.expanded = false, false
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.name = UI.text(p, "section")
  p.name:SetJustifyH("LEFT")
  p.name:SetWordWrap(false)
  p.sub = UI.text(p, "body")
  p.sub:SetJustifyH("LEFT")
  p.sub:SetWordWrap(false)
  p.list = UI.table(p, PANE_COLS, { header = false,
    onClick = function(b, button) NS.rowClick(b, button) end, onEnter = function(b) NS.rowEnter(b) end, onLeave = function(b) NS.rowLeave(b) end,
    empty = { icon = ICON, title = "No recipe selected", text = "Click a recipe in the list and what it disenchants into shows here: every outcome with its chance, its quantity and what it is worth." } })
  p.bRecipe = UI.button(p, "Show recipe", DE.showW, function()
    local r = NS.catalogRecipe(selID)
    if r and NS.openPanel then NS.openPanel(r.id) end   -- the page's onDetail sends it to the Craft page
  end, { "Show recipe", "The recipe's own details on the Craft page: materials, parts, where it sells, a buy list." })
  UI.primary(p.bRecipe)
  p.bScan = NS.scanControl(UI.button(p, "Scan recipe", DE.scanRecipeW, function()
    if selID then NS.scanRecipe(selID) end
  end, { "Scan recipe", "Reads fresh auction house prices for what this recipe makes and everything needed to make it (a few seconds). The disenchant materials have their own scan above the list." }))
  p.rows, p.w, p.h, p.shownID = {}, NS.WIN.detail, 300, false
  function p:Layout(w, h)
    self.w, self.h = w, h
    self:SetSize(w, h)
    local big = self.large and w >= 382 and h >= 400
    self.expanded = big
    local pad, top, foot = big and 6 or 0, big and 112 or DE.paneHead, big and 36 or DE.paneFoot
    UI.box(self.head, self, 1, 1, w - 2, big and 59 or 50)
    UI.box(self.icon, self, big and 9 or 4, big and 11 or 17, big and 38 or 32, big and 38 or 32)
    self.name:SetFontObject(big and "GameFontNormalLarge" or "GameFontNormal")
    if big then self.summary:Layout(pad, 63, w - 2 * pad) end
    UI.box(self.list, self, pad, top)
    self.list:SetRowSize(nil)
    self.list:Layout(w - 2 * pad, max(40, h - top - foot))
    local bw = big and floor((w - 2 * pad - 8) / 2) or DE.showW
    local y, bh = big and h - 30 or h - 25, big and 24 or 22
    UI.box(self.bRecipe, self, pad + 2, y, bw, bh)
    UI.box(self.bScan, self, pad + bw + (big and 8 or 5), y, big and bw or DE.scanRecipeW, bh)
  end
  function p:Fill(rows, r)
    self.rows, self.shownID = rows, r and r.id or false
    local tex = (r and not UI.plain() and settings().icons ~= false) and UI.iconOf({ item = r.made, recipe = r.id }) or nil
    if tex then
      self.icon:SetTexture(tex)
      self.icon:Show()
    else
      self.icon:Hide()
    end
    local big = self.expanded
    local tx = big and (tex and 55 or 10) or (tex and 42 or 4)
    UI.box(self.caption, self, big and tx or 4, big and 3 or 1, self.w - (big and tx or 4) - 8, 15)
    UI.box(self.name, self, tx, big and 18 or 16, self.w - tx - 8, big and 21 or 17)
    UI.box(self.sub, self, tx, big and 39 or 34, self.w - tx - 8, 16)
    self.summary:Hide()
    self.caption:SetText("Disenchanting")
    if r then
      local o = NS.deOutcome(r.made)
      if o and o.boosted then self.caption:SetText(GOLD .. "Arcane Salvager estimate|r") end
      if big and o then
        self.summary:Show()
        local figures = {}
        for _, row in ipairs(rows) do if row.key then figures[row.key] = row end end
        local labels = { "Materials", "Profit each", "Per hour" }
        for i, key in ipairs({ "mats", "profit", "ph" }) do
          local c, row = self.metrics[i], figures[key]
          c:Set(c.cw, UI.INSPECTOR_METRICS_H, labels[i], row and row.right, row and row.tip)
        end
      end
      self.name:SetText(NS.itemText(r.made, r.name))
      self.sub:SetText(r.prof .. (o and (" \194\183 " .. (QUALITY[o.quality] or "") .. " " .. o.kind .. ", item level " .. o.ilvl) or ""))
      self.bRecipe:Show()
      self.bScan:Show()
    else
      self.name:SetText("")
      self.sub:SetText("")
      self.bRecipe:Hide()
      self.bScan:Hide()
    end
    self.list:SetRows(rows)
  end
  return p
end

page = NS.page({ key = "disenchant", title = "Disenchant", order = 2.5, icon = ICON,
  tip = { "Disenchant", "Compare gear buyouts with expected material proceeds, or switch to Crafting to value gear you can make." },
  bars = 2, detail = true, columns = COLUMNS, marks = { "~", "*", "?" },
  empty = { icon = ICON, title = "Nothing to disenchant", text = "No gear recipe has a disenchant outcome." },
  barKey = function() return settings().deSource or "auction" end,
  rows = function(pg)
    local a = NS.auction
    local market = a and a.active()
    local cols = market and a.planColumns or COLUMNS
    if pg and pg.table and pg.table.columns ~= cols then pg.table:SetColumns(cols) end
    if market then return a.rows(pg) end
    return NS.deRows()
  end,
  view = function(pg,rows)
    if NS.auction and NS.auction.active() then return NS.auction.view(pg,rows) end
  end,
  onSort = function(_, _, k)
    if NS.auction and NS.auction.active() then NS.auction.sort(k) else NS.deSortBy(k) end
  end,
  selected = function(row)
    if row.auction then return NS.auction.selected(row) end
    return row.deRecipe ~= nil and row.deRecipe == selID
  end,
  -- the split's right side is this page's own pane; a recipe's or an item's own details open on their own pages
  detailMine = function() return true end,
  onDetail = function(_, kind, id)
    local S = settings()
    if kind == "recipe" then
      local r = NS.catalogRecipe(id)
      if r and NS.data().byProf[r.prof] then S.prof = r.prof end
      if r and r.reference then S.show = "catalog" end
      S.tab = "recipes"
    else
      S.tab = "sales"
    end
  end,
  footer = function() return NS.auction and NS.auction.active() and NS.auction.status() or lastStatus end,
  build = function(pg)
    local at, bar = pg.at, pg.bar
    local function crafting() return not NS.auction or not NS.auction.active() end
    if NS.auction then
      NS.auction.build(pg)
      at = at.sub(crafting)
    end
    pg.dProf = at.put(UI.choice(bar, "Profession", function()
      local list = { "All professions" }
      for _, p in ipairs(NS.data().profs) do list[#list + 1] = p end
      return list
    end, function()
      return settings().deProf or "All professions"
    end, function()
      local now_ = settings().deProf
      local items = { { title = true, text = "Profession" } }
      items[#items + 1] = { radio = true, checked = now_ == nil, text = "All professions", func = function()
        settings().deProf = nil
        NS.resetScroll()
        NS.refresh()
      end }
      for _, p in ipairs(NS.data().profs) do
        items[#items + 1] = { radio = true, checked = now_ == p, text = p, func = function()
          settings().deProf = p
          NS.resetScroll()
          NS.refresh()
        end }
      end
      return items
    end, { "Profession", "Gear of all nine professions in one list, or of one." }), 8)
    pg.cMine = at.put(UI.check(bar, "Only ones I can make", function() return settings().deMine and true or false end, function(v)
      settings().deMine = v and true or nil
      NS.resetScroll()
      NS.refresh()
    end, { "Only ones I can make", "Only recipes this character knows (as read when the profession's window was last open)." }), 8)
    pg.cPriced = at.put(UI.check(bar, "Only priced", function() return settings().dePriced and true or false end, function(v)
      settings().dePriced = v and true or nil
      NS.resetScroll()
      NS.refresh()
    end, { "Only priced", "Hides recipes without a profit figure: a material of the craft, or one the disenchant can give, has no price." }), 8)
    pg.eFind = at.right(UI.search(bar, DE.findW, function(self)
      local t = self:GetText() or ""
      if t ~= search then
        search = t
        NS.resetScroll()
        NS.refresh()
      end
    end), 6)
    pg.eFind:SetMaxLetters(30)
    -- the footer's right side: this page's scan, and Quick scan beside it
    local label = NS.scanLabel and NS.scanLabel("de") or "Scan disenchant materials"
    pg.bScan = NS.footButton(pg, { label = label, onClick = function() NS.scanButton("de") end,
      tip = { label, SCAN_TIP, "It only looks prices up: nothing is bought." } })
    if type(KoboldsShinyScan_HasQuick) == "function" then
      local quick = NS.scanLabel("quick")
      pg.bQuick = NS.footButton(pg, { label = quick, when = crafting, onClick = function() NS.scanButton("quick") end, why = NS.quickWhy,
        tip = { quick, "The whole auction house in one request: the gear on this page and the materials a disenchant gives, among everything else Kobold knows.",
          "The game allows it once per 15 minutes; when the server does not answer it reads gear only.", "It only looks prices up: nothing is bought." } })
    end
    pg.pane = buildPane(pg.split.right)
  end,
  layout = function(pg)
    local s = pg.split
    pg.pane.large = pg.immersive
    if pg.market and NS.auction.active() then
      pg.market.plan:Layout(s.leftW,s.h)
      if s.rightW>0 then pg.market.pane:Layout(s.rightW,s.h) end
      return
    end
    if type(pg.pane) == "table" and type(s) == "table" and s.rightW > 0 then pg.pane:Layout(s.rightW, s.h) end
  end,
  paint = function(pg)
    if pg.market then
      NS.auction.paint(pg)
      if NS.auction.active() then return end
    end
    local S = settings()
    pg.dProf:Refresh()
    pg.cMine:Refresh()
    pg.cPriced:Refresh()
    pg.table:SetSort(S.deSort or 6, S.deDesc ~= false)
    local s = pg.split
    if type(s) == "table" and s.rightW > 0 then
      local r = NS.catalogRecipe(selID)
      pg.pane:Layout(s.rightW, s.h)
      pg.pane:Fill(r and NS.deDetail(r.id) or {}, r)
      pg.pane:Show()
    else
      pg.pane:Hide()
    end
  end })
if type(NS.PAGE_ALIAS) == "table" then NS.PAGE_ALIAS.de = "disenchant" end

function NS.dePane() return page.pane end   -- for tests
