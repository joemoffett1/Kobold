-- Kobold's Candle: the Compendium's creature page and the "NPCs and monsters" list (ticket M1-039,
-- notes/wiki-pages.md). LOGIC ONLY: no game call, no frame. It turns what WikiData gathers (NS.WikiData.creature,
-- filled in slices) into the page model Wiki.lua defines; WikiPage.lua draws it. The layout is the HTML prototype's
-- (docs/work/kobolds-compendium/prototype/sections/creatures.js, tools/shots/creatures_1.png .. _3.png), frozen by
-- the owner: the same blocks in the same order with the same words and source marks.
--
--   WikiCreature.model(facts, extra [, opts]) -> page model     the builder (facts: WD.creature's table; extra:
--                                    WikiCreature.extra(facts), its measured numbers; both may be nil)
--   WikiCreature.extra(facts) -> { original, kind, near, casts, combat, seen, xp }: WikiData's fields (WD.creatureFacts,
--                                    from the Compendium part) in the blocks' shape; the page reads no part itself
--                                    (M1-041's part) when it is installed, each nil when not known
--   WikiCreature.list()   -> the landing list's state { rows, ready, total }; WikiCreature.listStep() one slice
--   WikiCreature.side()   -> "A" | "H": the side the page is built for (the character's, NS.env; else "A")
--   Registered page kinds: "creature" (id = the creature's id) and "creatures" (the section's own page: the list).
--
-- Blocks, in the prototype's order and on its terms (creatures.js page(); review of M1-039): the lead, the fact lines
-- (Health, mana, melee and XP: a monster or with numbers; Armour, Resistances, Respawn: with it, or alone with a
-- record), Abilities (a monster, or casts), Drops (ONE block, a sub-head a way: When killed, Skinning, Pickpocket, then
-- Mining, Herb gathering, Gathered with a spell; one line per item and way; "no data
-- yet" for a monster with none, hidden for anyone else), Quests (grouped Starts / Ends / Part of the objective; hidden
-- when none), Sells and Teaches (hidden when none), Where it stands (always), Dialogue (ours, only with text); the info
-- box (the figure, the map of its first zone, Reaction, About, Where, Does); the footnote of marks. A block WikiData is
-- still gathering says so quietly.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WC = NS.WikiCreature or {}
NS.WikiCreature = WC

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local floor, max, min = math.floor, math.max, math.min
local format, concat = string.format, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function WDx() return NS.WikiData end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function nd() return W().noData() end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

WC.NONE = "none known"          -- an empty block whose data was read
WC.LIMIT = 15                 -- rows a list shows before "show all N" (the prototype's 15)
WC.LIST_SLICE = 400           -- records read a slice by the landing list

WC.RANK_WORD = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }
WC.SCHOOL = { { 1, "Physical" }, { 2, "Holy" }, { 4, "Fire" }, { 8, "Nature" }, { 16, "Frost" }, { 32, "Shadow" },
  { 64, "Arcane" } }
WC.BANNER = { H = "Interface\\Icons\\INV_BannerPVP_01", A = "Interface\\Icons\\INV_BannerPVP_02" }

function WC.side()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) and (e.side == "H" or e.side == "A") then return e.side end
  end
  return "A"
end

---------------------------------------------------------------------------------------------------------------
-- The numbers measured in WoW Forever and the original game's: WikiData's facts (WD.creatureFacts fills them from the
-- Compendium part), put in the shape the blocks below read. The page reads no part itself (review of M1-053: one
-- reader). WikiCreature.extra(facts) -> { original, kind, near, casts, combat, seen, xp } (each nil when not known)
---------------------------------------------------------------------------------------------------------------

local function rowsOf(list, fn)
  if not isTable(list) or #list == 0 then return nil end
  local out = {}
  for i, r in ipairs(list) do out[i] = isTable(r) and fn(r) or {} end
  return out
end

local extraKept = setmetatable({}, { __mode = "k" })     -- per facts table: a repaint makes no new one
function WC.extra(f)
  if not isTable(f) then return {} end
  local hit = extraKept[f]
  if hit and hit.n == (f.combat and #f.combat or 0) + (f.casts and #f.casts or 0) then return hit end
  local x = { n = (f.combat and #f.combat or 0) + (f.casts and #f.casts or 0) }
  local o = f.original
  if isTable(o) then
    local r = isTable(o.resist) and o.resist or EMPTY
    x.original = { armor = o.armor, res_holy = r.holy, res_fire = r.fire, res_nature = r.nature, res_frost = r.frost,
      res_shadow = r.shadow, res_arcane = r.arcane, respawn_min = o.respawnMin, respawn_max = o.respawnMax }
  end
  if f.type or f.reactSeen then
    local rs = isTable(f.reactSeen) and f.reactSeen or EMPTY
    x.kind = { type = f.type, family = f.family, react_side = rs.side, react = rs.react, type_mark = f.typeMark }
  end
  if isTable(f.nearest) and f.nearest.name then x.near = f.nearest end
  x.casts = rowsOf(f.casts, function(c)
    return { spell = c.spell, name = c.name, school = c.school, cast_ms = c.castMs, starts = c.starts,
      successes = c.successes, kills = c.kills, per_kill = c.perKill, mark = c.mark }
  end)
  x.combat = rowsOf(f.combat, function(c)
    return { level = c.level, spawns = c.spawns, health = c.health, health_seen = c.healthSeen, melee_low = c.meleeLow,
      melee_high = c.meleeHigh, melee_hits = c.meleeHits, mark = c.mark }
  end)
  if isTable(f.seen) then
    x.seen = { spawns = f.seen.spawns, players = f.seen.players, deaths = f.seen.deaths, mark = f.seen.mark,
      power = isTable(f.mana) and { mana = f.mana } or nil }
  end
  x.xp = rowsOf(f.xp, function(r)
    return { character_level = r.characterLevel, creature_level = r.creatureLevel, xp = r.xp, kills = r.kills, mark = r.mark }
  end)
  extraKept[f] = x
  return x
end
function WC.resetExtra() extraKept = setmetatable({}, { __mode = "k" }) end

-- a record or a list of records -> a list
local function listOf(v)
  if not isTable(v) then return {} end
  if v[1] ~= nil then return v end
  if next(v) == nil then return {} end      -- the part answers {} for "none" (casts, combat): no row (review of M1-039)
  return { v }
end

---------------------------------------------------------------------------------------------------------------
-- Small words
---------------------------------------------------------------------------------------------------------------


local function school(m)
  m = tonumber(m)
  if not m then return nil end
  local out = {}
  for _, s in ipairs(WC.SCHOOL) do
    if floor(m / s[1]) % 2 == 1 then out[#out + 1] = s[2] end
  end
  return #out > 0 and concat(out, " and ") or nil
end
WC.school = school

local function castTime(ms)
  ms = tonumber(ms)
  if not ms then return nil end
  if ms <= 0 then return "instant" end
  return (format("%.1f", ms / 1000):gsub("%.0$", "")) .. " sec"
end

local function secs(n)
  n = tonumber(n)
  if not n then return nil end
  if n >= 86400 and n % 86400 == 0 then return (n / 86400) .. " d" end
  if n >= 3600 and n % 3600 == 0 then return (n / 3600) .. " h" end
  if n >= 60 and n % 60 == 0 then return (n / 60) .. " min" end
  return n .. " s"
end
WC.secs = secs

local function range(lo, hi)
  if lo == nil then return nil end
  if hi == nil or hi == lo then return W().num(lo) end
  return W().num(lo) .. " to " .. W().num(hi)
end

-- the reaction one side has to it: "friendly" | "neutral" | "not friendly" | nil (not known). A sighting of that
-- side in Forever (the part's kind: react_side, react = UnitReaction 1..8) beats the listed side (the Quests part's
-- side: "A", "H", "AH", nil = hostile to both).
-- the side it is friendly to: the Compendium part's fix first (WikiData's sideFixed / friendlyTo: the Quests part's
-- "both sides" was wrong for attackable beasts, e.g. Stonetusk Boar), else the Quests part's side (review of M1-039)
-- A creature the Compendium part names with no side: the lists' row (WikiPlaceData.rowFor) and its guess, "~" (its
-- capital, a service, a guard's name, its kills: WikiPlaceData's rule, review SF5)
local function noDataSide(f)
  return isTable(f) and f.fromCompendium == true and not f.sideFixed and f.friendlyTo == nil and f.side == nil
end
function WC.guessRow(f)
  if not noDataSide(f) then return nil end
  local P = NS.WikiPlaceData
  return (isTable(P) and isFn(P.rowFor)) and P.rowFor(f.id) or nil
end
-- -> "A" | "H" | "AH" | nil (hostile to both, or not known: WC.sideUnknown), and true for a guess
function WC.sideOf(f)
  if not isTable(f) then return nil end
  if f.sideFixed then return nil end
  if f.friendlyTo ~= nil then return f.friendlyTo end
  if f.side ~= nil then return f.side end
  local r = WC.guessRow(f)
  local P = NS.WikiPlaceData
  if r and isTable(P) and isFn(P.sideOfRow) then
    local s, guess = P.sideOfRow(r)
    if s and s ~= "none" then return s, guess end
  end
  return nil
end

-- a creature the Quests part lacks (named by the Compendium part only) whose side no source gives: not known, so it
-- is never called a monster or "not friendly" for that alone (owner, 2026-12-14: Undercity's own people listed as
-- monsters; WikiPlaceData.standing is the lists' rule)
function WC.killList(f)
  for _, r in ipairs(isTable(f) and isTable(f.drops) and f.drops or EMPTY) do
    if isTable(r) and r.how == "kill" then return true end
  end
  return false
end
function WC.sideUnknown(f)
  if not noDataSide(f) then return false end
  local r = WC.guessRow(f)
  local P = NS.WikiPlaceData
  return not (r and isTable(P) and isFn(P.sideOfRow) and P.sideOfRow(r) ~= nil)
end

function WC.reaction(f, x, s)
  local k = x and x.kind
  if isTable(k) and tostring(k.react_side or "") == s and tonumber(k.react) then
    local u = tonumber(k.react)
    return u < 4 and "not friendly" or (u == 4 and "neutral" or "friendly"), true
  end
  if not (f and f.name) then return nil end
  if WC.sideUnknown(f) then return nil end
  local side, guess = WC.sideOf(f)
  if side == "AH" or side == s then return "friendly", false, guess end
  return "not friendly", false, guess
end

---------------------------------------------------------------------------------------------------------------
-- The measured numbers (the prototype's measured(id)): health, mana, melee, XP, with their actual ranges
---------------------------------------------------------------------------------------------------------------


function WC.measured(x)
  local o = {}
  if not isTable(x) then return o end
  local rows = {}
  for _, r in ipairs(listOf(x.combat)) do
    if isTable(r) and (tonumber(r.level) or 0) > 0 and isTable(r.health) and #r.health > 0 then rows[#rows + 1] = r end
  end
  table.sort(rows, function(a, b) return a.level < b.level end)
  if #rows > 0 then
    local parts = {}
    for _, r in ipairs(rows) do
      local lo, hi = math.huge, 0
      for _, v in ipairs(r.health) do v = tonumber(v) or 0 lo, hi = min(lo, v), max(hi, v) end
      parts[#parts + 1] = { r.level, lo, hi }
    end
    local function one(p) return range(p[2], p[3]) end
    local text
    if #parts == 1 then text = one(parts[1])
    else text = one(parts[1]) .. " at " .. parts[1][1] .. " to " .. one(parts[#parts]) .. " at " .. parts[#parts][1] end
    o.health = text
    local top = parts[#parts]
    o.healthBox = one(top) .. (#parts > 1 and (" at " .. top[1]) or "")
    local sn = 0
    for _, r in ipairs(rows) do sn = sn + (tonumber(r.spawns) or 0) end
    o.levelN = sn
  end
  local lo, hi = math.huge, 0
  for _, r in ipairs(listOf(x.combat)) do
    if isTable(r) and tonumber(r.melee_low) and tonumber(r.melee_high) then
      lo, hi = min(lo, r.melee_low), max(hi, r.melee_high)
    end
  end
  if hi > 0 then o.melee = range(lo, hi) .. " a hit" end
  local s0 = listOf(x.seen)[1]
  if isTable(s0) then
    o.seen = s0
    local mv = isTable(s0.power) and isTable(s0.power.mana) and s0.power.mana or nil
    if mv and #mv > 0 then
      local a, b = math.huge, 0
      for _, v in ipairs(mv) do v = tonumber(v) or 0 a, b = min(a, v), max(b, v) end
      o.mana = range(a, b)
    end
  end
  local xp = listOf(x.xp)
  if #xp > 0 then
    local best
    for _, r in ipairs(xp) do
      if isTable(r) then
        local same = r.character_level == r.creature_level
        local bs = best and best.character_level == best.creature_level
        if not best or (same and not bs) or (same == bs and (tonumber(r.kills) or 0) > (tonumber(best.kills) or 0)) then best = r end
      end
    end
    if best and tonumber(best.xp) then
      o.xp = W().num(best.xp) .. " for a level " .. tostring(best.character_level) .. " player"
        .. (best.creature_level ~= best.character_level and (", it at " .. tostring(best.creature_level)) or "")
    end
  end
  return o
end

-- the original game's armour, resistances and respawn (marked "~")
function WC.original(x)
  local og = isTable(x) and listOf(x.original)[1] or nil
  if not isTable(og) then return nil end
  local o = {}
  if tonumber(og.armor) then o.armor = W().num(og.armor) end
  local res = {}
  for _, p in ipairs({ { "holy", "res_holy" }, { "fire", "res_fire" }, { "nature", "res_nature" }, { "frost", "res_frost" },
    { "shadow", "res_shadow" }, { "arcane", "res_arcane" } }) do
    if (tonumber(og[p[2]]) or 0) ~= 0 then res[#res + 1] = og[p[2]] .. " " .. p[1] end
  end
  o.resist = (#res > 0 and concat(res, ", ") or "none")
  if tonumber(og.respawn_min) then
    o.respawn = ((og.respawn_min == og.respawn_max or not og.respawn_max) and secs(og.respawn_min)
      or (secs(og.respawn_min) .. " to " .. secs(og.respawn_max)))
  end
  return o
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once: a repaint makes no new column)
---------------------------------------------------------------------------------------------------------------

local sellKept, sellN = {}, 0
-- what a vendor pays for an item (the Items part's record, one read per item, kept): copper, 0 (cannot be sold), nil
function WC.sellOf(item)
  item = tonumber(item)
  if not item then return nil end
  local v = sellKept[item]
  if v ~= nil then return v or nil end
  local I = part("Items")
  local it
  if I and isFn(I.item) then
    local ok, r = pcall(I.item, item)
    it = ok and isTable(r) and r or nil
  end
  v = it and tonumber(it.sell) or false
  if sellN > 4000 then sellKept, sellN = {}, 0 end
  sellKept[item], sellN = v, sellN + 1
  return v or nil
end

-- M1-128. A kill's expected value in copper, before rounding. Page rows have already
-- passed DB.dropRate. Lists use the same resolver on the Compendium's kill-only rows.
-- The current packs have neither mean corpse coin nor mean units per drop. Keep those
-- optional inputs distinct from n (sample size) and the item's maximum stack size.
local function amount(n)
  if not n then return nil end
  return n > 0 and n < 1 and "<1c" or W().money(n)
end

local function nonnegative(n)
  return type(n) == "number" and n >= 0 and n < math.huge
end

-- Prices are per item. Reuse a quote within one paint or sort only.
local function unitPrice(it, id, quotes)
  if it.quality and it.quality > 0 and (it.bonding == 0 or it.bonding == 2 or it.bonding == 3)
      and NS.Game and NS.Game.auctionPrice then
    local hit = quotes and quotes[id]
    if not hit then
      hit = { NS.Game.auctionPrice(id) }
      if quotes then quotes[id] = hit end
    end
    if hit[1] then return hit[1] * .95, true, hit[2] end
  end
  if nonnegative(it.sell) then return it.sell end
end

local function exampleText(example)
  return example.name .. " (" .. W().pct(example.chance) .. ")  " .. amount(example.price) .. " each"
end

function WC.killValue(id, drops, coin, quotes)
  local pageRows = drops ~= nil
  drops = drops or WDx().cp("dropsBy", "kill", id)
  local v = { skipped = 0 }
  local complete = drops ~= nil and nonnegative(coin)
  local ordinary, rare = coin, nil
  local oldest, unknownAge, missingUnits, missingRare, priced
  for _, r in ipairs(drops or EMPTY) do
    if (r.how == "kill" or (not pageRows and not r.how)) and not WDx().hidden("item", r.item) then
      local chance = r.chance
      -- Recheck supplied rates against the same evidence threshold. A blank on
      -- the page can represent a conflict. Never fill it from an older estimate.
      if not pageRows or chance ~= nil then chance = NS.DB.dropRate(r.item, id, "kill", r) end
      local it = NS.WikiItem.record(r.item)
      -- Quest-only items are outside the estimate. A verified zero rate or zero
      -- value contributes nothing regardless of quantity. Missing is never zero.
      if chance ~= 0 and not (it and (it.class == 12 or it.bonding == 4)) then
        local valid = nonnegative(chance) and chance <= 100
        local isRare = valid and chance < 1
        local price, auction, age
        if it and valid then price, auction, age = unitPrice(it, r.item, quotes) end
        if auction then
          if age then oldest = max(oldest or 0, age) else unknownAge = true end
        end
        if price then
          priced = true
          local key = isRare and "rareExample" or "example"
          -- Shared gear has no individual percentage to show in an example.
          if not (r.world and NS.WikiItem.isGear(it.class)) and (not v[key] or price > v[key].price) then
            v[key] = { name = it.name or ("Item " .. r.item), price = price, chance = chance }
          end
        end
        if not price or (price > 0 and not (nonnegative(r.units) and r.units > 0)) then
          if price then missingUnits = true else v.skipped = v.skipped + 1 end
          if isRare then missingRare = true else complete = false end
        elseif price > 0 then
          local share = price * r.units * chance / 100
          if isRare then rare = (rare or 0) + share
          elseif complete then ordinary = ordinary + share end
        end
      end
    end
  end
  if complete then v.base = ordinary end
  if not missingRare then v.rare = rare end
  v.text = amount(v.base) or "Unknown"
  v.prices = "Vendor value only"
  if oldest or unknownAge then
    v.prices = "Auction prices after 5% cut"
    if oldest then
      local age = oldest == 0 and "today" or oldest .. (oldest == 1 and " day ago" or " days ago")
      v.prices = v.prices .. ". Oldest dated price from " .. age
    end
    if unknownAge then v.prices = v.prices .. (oldest and ". Other ages unknown" or ". Age unknown") end
  end
  local tip = { "Gold per kill estimate  " .. v.text }
  if not nonnegative(coin) then tip[#tip + 1] = "Coin unknown." end
  if missingUnits then tip[#tip + 1] = "Some drop quantities are unknown." end
  if not drops or v.skipped > 0 then tip[#tip + 1] = "Some drop rates or prices are unknown." end
  if priced then tip[#tip + 1] = v.prices end
  if v.example then tip[#tip + 1] = exampleText(v.example) end
  if v.rareExample then
    tip[#tip + 1] = "Rare drops under 1% are separate."
    tip[#tip + 1] = exampleText(v.rareExample)
    if v.rare then tip[#tip + 1] = "Extra from rare drops  +" .. amount(v.rare) .. " per kill" end
  end
  v.tip = tip
  return v
end

WC.GOLD_COLUMN = { key = "goldPerKill", title = "Gold/kill", kind = "money", width = 98, align = "RIGHT",
  -- Price only painted rows. The zone's Monsters tab sorts in slices.
  searchable = false, sortable = false, value = function(r) return WC.killValue(r.id).base end,
  text = function(r) return WC.killValue(r.id).text end }

local function itemName(r) return r.name or ("item " .. tostring(r.item)) end
local function chanceText(r) return W().pct(r.chance) or nd() end

WC.DROP_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 170, flex = 1, text = itemName, value = itemName,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "chance", title = "Chance", kind = "number", width = 60, align = "RIGHT", text = chanceText,
    value = function(r) return r.chance end },
  { key = "word", title = "Rarity", min = 64, flex = 0.3, drop = 1, value = function(r) return W().rarity(r.chance) end },
  { key = "sell", title = "Sells for", kind = "money", width = 70, align = "RIGHT",
    value = function(r) return WC.sellOf(r.item) end,
    text = function(r)
      local v = WC.sellOf(r.item)
      if v == 0 then return "cannot be sold" end
      return v and W().money(v) or nd()
    end },
}

local function sideWord(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or "both") end
WC.ROLE = { starts = "starts", ends = "ends", objective = "objective of" }
WC.ROLE_ORDER = { starts = 1, ends = 2, objective = 3 }
-- A quest row's name and side, read once per row (review of M1-039): the name through Model.taggedName (CLAUDE.md:
-- same-named quests are never printed bare), the side from the quest's own record (DB.quest: "A" | "H" | nil = both).
-- WikiData's row side says which faction's copy of the record it came from, not who may take the quest.
local qInfo = setmetatable({}, { __mode = "k" })
local function questInfo(r)
  local hit = qInfo[r]
  if hit then return hit end
  hit = {}
  local id = tonumber(r.quest)
  local env
  if isFn(NS.env) then local ok, e = pcall(NS.env) if ok and isTable(e) then env = e end end
  local M, D = NS.Model, NS.DB
  if id and isTable(M) and isFn(M.taggedName) then
    local ok, n = pcall(M.taggedName, id, env)
    if ok and type(n) == "string" and n ~= ("quest " .. tostring(id)) then hit.name = n end
  end
  if id and isTable(D) and isFn(D.quest) then
    local ok, q = pcall(D.quest, id, env and env.side)
    if ok and isTable(q) then hit.side, hit.read = q.side, true end
  end
  qInfo[r] = hit
  return hit
end
WC.questInfo = questInfo
local function questName(r) return questInfo(r).name or r.name or ("quest " .. tostring(r.quest)) end
local function questSide(r)
  local i = questInfo(r)
  if i.read then return sideWord(i.side) end
  return sideWord(r.side)
end
-- the prototype's: Quest, Level, Side; the role is the group's sub-head (Starts, Ends, Part of the objective)
WC.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, text = questName, value = questName },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "side", title = "Side", width = 64, value = questSide },
}

local function stockText(r)
  if r.limited or tonumber(r.stock) then return "limited" .. (tonumber(r.stock) and (", " .. r.stock) or "") end
  return "no limit"
end
WC.STANDING = { [3] = "Neutral", [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }
WC.SELL_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, text = itemName, value = itemName,
    withIcon = function(r)
      local wi = NS.WikiItem
      local item = wi and wi.record and wi.record(r.item)
      return { item = r.item, fallback = item and item.icon }
    end, quality = true },
  { key = "price", title = "Price", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.price end,
    text = function(r)
      if not tonumber(r.price) then return nd() end
      local m = W().money(r.price)
      if (tonumber(r.buyCount) or 1) > 1 then m = m .. " for " .. r.buyCount end
      return m
    end },
  { key = "stock", title = "Stock", width = 72, value = stockText },
}
-- with the standing a good needs, only when one of the goods needs one (the prototype has no such column)
WC.SELL_COLUMNS_REP = {}
for i, c in ipairs(WC.SELL_COLUMNS) do WC.SELL_COLUMNS_REP[i] = c end
WC.SELL_COLUMNS_REP[#WC.SELL_COLUMNS_REP + 1] = { key = "standing", title = "Needs", min = 70, flex = 0.4, drop = 1,
  value = function(r)
    -- a faction the Compendium part leaves out is named nowhere (its goods are left out with it)
    if not r.faction or W().hidden("faction", r.faction) then return nil end
    return (r.factionName or ("faction " .. tostring(r.faction))) .. ", " .. (WC.STANDING[r.standing] or tostring(r.standing or "")) end }

-- Profile rows keep the sale unit separate from inventory stacks and resale.
-- The compact page continues to use the original "price for N" columns.
local function goodsType(head, name)
  local WI = NS.WikiItem
  if not (WI and head) then return end
  local class, sub = head.class, head.subclass
  if class == 9 then return "Recipes" end
  if class == 7 and sub == 9 then return "Herbs" end
  if class == 7 and sub == 11 and name:match(" Vial$") then return "Vials" end
  local kind = (WI.SUBCLASS[class] or EMPTY)[sub] or WI.CLASS[class]
  return kind == "Reagent" and "Reagents" or kind
end

local function priceEach(n)
  if n % 1 == 0 then return W().money(n) end
  return format("%.2fc", n)
end

local function limit(r)
  if (tonumber(r.stock) or 0) > 0 then return r.stock end
end

local stockColumns = {
  WC.SELL_COLUMNS[1],
  { key = "goodsType", title = "Type", min = 94, flex = .42, drop = 2 },
  { key = "itemLevel", title = "Item level", kind = "number", width = 71, drop = 5 },
  { key = "reqLevel", title = "Use level", kind = "number", width = 67, drop = 4 },
  { key = "stack", title = "Stack", kind = "number", width = 49, drop = 6 },
  { key = "sell", title = "Sell each", kind = "money", width = 90, drop = 3 },
  { key = "stock", title = "Limit", width = 54, align = "RIGHT", sort = limit,
    text = function(r) return limit(r) or (r.limited and "Limited" or "") end },
  { key = "pack", title = "Pack", kind = "number", width = 47 },
  { key = "price", title = "Pack price", kind = "money", width = 106,
    text = function(r) return nonnegative(r.price) and W().money(r.price) or "Unknown" end },
  { key = "unit", title = "Buy each", kind = "money", width = 106, format = priceEach },
}

local function stockList(s, values)
  local types, seen, matches = {}, {}, {}
  local fold = NS.Names and NS.Names.fold or string.lower
  local q = fold(values.goods or "") or ""
  local total = #s.rows
  for _, sale in ipairs(s.rows) do
    local head = NS.WikiItem and NS.WikiItem.head(sale.item)
    local name = itemName(sale)
    local kind = goodsType(head, name)
    if kind and not seen[kind] then
      types[#types + 1] = { key = kind, label = kind }
      seen[kind] = true
    end
    local pack = tonumber(sale.buyCount)
    local availability = values.availability
    if (not values.goodsType or values.goodsType == "" or values.goodsType == kind)
        and (not availability or availability == ""
          or availability == "limited" and (sale.limited or limit(sale))
          or availability == "packs" and pack and pack > 1)
        and (q == "" or (fold(name .. " " .. (kind or "")) or ""):find(q, 1, true)) then
      local row = {}
      for k, v in pairs(sale) do row[k] = v end
      row.goodsType = kind
      if head then
        row.itemLevel = head.itemLevel
        if (head.reqLevel or 0) > 0 then row.reqLevel = head.reqLevel end
      end
      if pack and pack > 0 then
        row.pack = pack
        if nonnegative(row.price) then row.unit = row.price / pack end
      end
      matches[#matches + 1] = row
    end
  end
  table.sort(types, function(a, b) return a.label < b.label end)
  table.insert(types, 1, { key = "", label = "All types" })
  local cols = {}
  for i, col in ipairs(stockColumns) do cols[i] = col end
  if s.columns == WC.SELL_COLUMNS_REP then
    cols[#cols + 1] = WC.SELL_COLUMNS_REP[#WC.SELL_COLUMNS_REP]
  end
  s.rows, s.columns, s.empty = matches, cols, "No matching goods."
  s.note = "List prices before discounts. Limits show maximum stock. Current stock may vary."
  s.toolbar = { values = values, status = #matches .. " / " .. total,
    controls = {
      { kind = "choice", key = "goodsType", width = 125, options = types },
      { kind = "choice", key = "availability", width = 105, options = {
        { key = "", label = "All stock" }, { key = "limited", label = "Limited" }, { key = "packs", label = "Packs" } } },
      { kind = "edit", key = "goods", hint = "Find item or type", width = 172 },
      { kind = "button", key = "reset", label = "Reset" },
    },
    change = function(key, value)
      local nextValues = {}
      if key ~= "reset" then
        for k, v in pairs(values) do nextValues[k] = v end
        nextValues[key] = value
      end
      W().pick("stock", nextValues)
    end }
end

local function spellName(r) return r.name or W().spellName(r.spell) or ("spell " .. tostring(r.spell)) end
WC.TEACH_COLUMNS = {
  { key = "name", title = "Lesson", min = 165, flex = 1, text = spellName, value = spellName,
    withIcon = function(r) return r.product and { item = r.product } or { spell = r.spell } end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or "—" end },
  { key = "skill", title = "Skill", kind = "number", width = 60, align = "RIGHT",
    text = function(r) return r.skill == 0 and "Starter" or tostring(r.skill or "—") end },
  { key = "fee", title = "Fee", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.fee end,
    text = function(r) return tonumber(r.fee) and W().money(r.fee) or "—" end },
}

WC.CAST_COLUMNS = {
  { key = "name", title = "Spell", min = 160, flex = 1, text = spellName, value = spellName,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "school", title = "School", min = 70, flex = 0.4, value = function(r) return school(r.school) end,
    text = function(r) return school(r.school) or nd() end },
  { key = "cast", title = "Cast", width = 64, align = "RIGHT", value = function(r) return tonumber(r.cast_ms) end,
    text = function(r) return castTime(r.cast_ms) or nd() end },
}

WC.PLACE_COLUMNS = {
  { key = "zone", title = "Zone", kind = "link", min = 150, flex = 1, value = function(r) return r.zone or ("map " .. tostring(r.map)) end },
  { key = "count", title = "Places", kind = "number", width = 56, align = "RIGHT" },
  { key = "at", title = "Coordinates", width = 120, value = function(r)
      local p = r.points and r.points[1]
      if not p or (tonumber(p[1]) or -1) < 0 or (tonumber(p[2]) or -1) < 0 then return nil end   -- -1: none (a dungeon)
      return format("%.1f, %.1f", p[1], p[2]) .. (#r.points > 1 and " and more" or "")
    end },
}

local function itemLink(r) return { kind = "item", id = r.item } end
local function questLink(r) return { kind = "quest", id = r.quest } end
local function placeLink(r) return { kind = "place", id = r.map } end
local function itemOf(r) return r.item end

---------------------------------------------------------------------------------------------------------------
-- The quests in the prototype's order (starts, ends, objective of; each by level): a sorted copy made once a page
-- ---------------------------------------------------------------------------------------------------------------

local questSorted = setmetatable({}, { __mode = "k" })
local function questRows(list)
  if not isTable(list) then return {} end
  local hit = questSorted[list]
  if hit and hit.n == #list then return hit.rows end
  local rows = {}
  for i, r in ipairs(list) do rows[i] = r end
  table.sort(rows, function(a, b)
    local x, y = WC.ROLE_ORDER[a.role] or 9, WC.ROLE_ORDER[b.role] or 9
    if x ~= y then return x < y end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return (a.quest or 0) < (b.quest or 0)
  end)
  questSorted[list] = { n = #list, rows = rows }
  return rows
end
WC.questRows = questRows

-- The drops in the prototype's shape: one line per item, method and conditions (Wiki.mergeLines),
-- a group a way. -> groups { { how, title, rows } } (empty ones left out), and
-- the number of lines in them all.
WC.DROP_GROUPS = { { how = "kill", title = "When killed" }, { how = "skin", title = "Skinning" },
  { how = "pick", title = "Pickpocket" }, { how = "mine", title = "Mining" }, { how = "herb", title = "Herb gathering" },
  { how = "spell", title = "Gathered with a spell" } }
local GROUP_OF = {}
for _, g in ipairs(WC.DROP_GROUPS) do GROUP_OF[g.how] = g.how end
local function dropKey(r) return (GROUP_OF[r.how] or "spell") .. ":" .. tostring(r.item) end
local grouped = setmetatable({}, { __mode = "k" })
function WC.dropGroups(drops)
  if not isTable(drops) or #drops == 0 then return {}, 0 end
  local hit = grouped[drops]
  if hit and hit.n == #drops then return hit.groups, hit.total end
  local one = W().mergeLines(drops, dropKey)
  local at = {}
  for _, g in ipairs(WC.DROP_GROUPS) do at[g.how] = { how = g.how, title = g.title, rows = {} } end
  for _, r in ipairs(one) do
    local g = at[GROUP_OF[r.how] or "spell"]
    g.rows[#g.rows + 1] = r
  end
  local groups, total = {}, 0
  for _, g in ipairs(WC.DROP_GROUPS) do
    if #at[g.how].rows > 0 then groups[#groups + 1] = at[g.how] total = total + #at[g.how].rows end
  end
  grouped[drops] = { n = #drops, groups = groups, total = total }
  return groups, total
end

-- the quests grouped as the prototype's: Starts, Ends, Part of the objective (sub-head: "3 quests"), each by level
WC.QUEST_GROUPS = { { role = "starts", title = "Starts" }, { role = "ends", title = "Ends" },
  { role = "objective", title = "Part of the objective" } }
function WC.questGroups(list)
  local rows = WC.questRows(list)
  local by = {}
  for _, r in ipairs(rows) do
    local l = by[r.role]
    if not l then l = {} by[r.role] = l end
    l[#l + 1] = r
  end
  local out = {}
  for _, g in ipairs(WC.QUEST_GROUPS) do
    local l = by[g.role]
    if l then out[#out + 1] = { title = g.title, sub = #l .. " quest" .. (#l == 1 and "" or "s"), rows = l, limit = #l } end
  end
  return out
end

-- Join one quest’s roles for the sidebar and the book without changing the cached rows.
-- Only the selected NPC's hand-ins belong at the top. The log and Rules decide the
-- state, including unknown and failed. An objective by itself is never an offer.
local QUEST_ORDER = { "Ready to hand in", "In progress", "Available", "Requirements", "Hand-ins",
  "Part of the objective", "Hand in elsewhere", "Failed", "Unavailable", "Completed" }

local function previewQuest(r, roles, npc, env)
  local q = NS.DB and NS.DB.quest(r.quest, env.side)
  local state, reasons
  if q and NS.Rules then state, reasons = NS.Rules.state(q, env) end
  if state == "ready" then
    for _, id in ipairs(roles.ends and q.ends and q.ends.npc or EMPTY) do
      if id == npc then return "Ready to hand in" end
    end
    return "Hand in elsewhere"
  elseif state == "active" then
    if reasons.failed then return "Failed" end
    -- A generated credit creature is an implementation detail. Its name can
    -- otherwise leak through the fallback objective in View.todo.
    for _, o in ipairs(q.objectives or EMPTY) do
      if o.kind == "credit" or (o.kind == "npc" and W().hidden("creature", o.id)) then return "In progress" end
    end
    return "In progress", NS.View and NS.View.todo(q, env)
  elseif state == "done" then return "Completed"
  elseif not roles.starts then return roles.ends and "Hand-ins" or "Part of the objective"
  elseif state == "open" then
    return "Available", q.minLevel and ("Minimum level " .. q.minLevel)
  end
  local excluded
  for _, fail in ipairs(reasons and reasons.fails or EMPTY) do
    if fail.quest and W().hidden("quest", fail.quest, env) then excluded = true end
    for _, id in ipairs(fail.quests or EMPTY) do
      if W().hidden("quest", id, env) then excluded = true end
    end
  end
  local why = not excluded and state and NS.Rules.stateLine(q, env, state, reasons) or "Requirements not known"
  return (state == "never" or state == "lost") and "Unavailable" or "Requirements", why
end

function WC.previewQuests(rows, npc, env)
  local byId, order, byStatus, details = {}, {}, {}, {}
  for _, r in ipairs(rows) do
    local roles = byId[r.quest]
    if not roles then
      roles = {}
      byId[r.quest] = roles
      order[#order + 1] = r
    end
    roles[r.role] = true
  end
  for _, r in ipairs(order) do
    local status, detail = previewQuest(r, byId[r.quest], npc, env or EMPTY)
    local group = byStatus[status] or { title = status, rows = {} }
    group.rows[#group.rows + 1] = r
    byStatus[status], details[r] = group, detail
  end
  local groups = {}
  for _, title in ipairs(QUEST_ORDER) do
    if byStatus[title] then groups[#groups + 1] = byStatus[title] end
  end
  return groups, details, byId
end

local QUEST_ROLES = {
  { key = "all", label = "All roles" }, { key = "starts", label = "Starts" },
  { key = "ends", label = "Turn-ins" }, { key = "both", label = "Both" },
  { key = "objective", label = "Objectives" }, { key = "item", label = "Quest items" },
  { key = "available", label = "Available" }, { key = "ready", label = "Ready here" },
}
local PROFILE_QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 145, flex = 1 },
  { key = "role", title = "Role", min = 72, flex = .15 },
  { key = "status", title = "Status", min = 95, flex = .4 },
  { key = "objective", title = "Objective", min = 128, flex = .85, drop = 1 },
  { key = "requires", title = "Requires", min = 108, flex = .65, drop = 3 },
  { key = "xp", title = "XP", width = 55, kind = "number", drop = 4,
    text = function(r) if r.xp then return W().num(r.xp) .. (r.baseXP and " base" or "") end end },
  { key = "money", title = "Coin", width = 69, kind = "money", drop = 5,
    text = function(r) if r.money then return (r.money < 0 and "-" or "") .. W().money(math.abs(r.money)) end end },
  { key = "minLevel", title = "Min.", width = 44, kind = "number", drop = 2 },
  { key = "level", title = "Level", width = 48, kind = "number" },
}

-- Keep the reverse index shared with Drops. Only quest items belong here:
-- an incidental herb or common cloth is still searchable on the Drops tab.
function WC.questTab(rows, drops, npc, env, filters)
  local Q, fold = NS.WikiQuest, NS.Names.fold
  local input, items, seen = {}, {}, {}
  for _, r in ipairs(rows or EMPTY) do
    if not W().hidden("quest", r.quest, env) then input[#input + 1] = r end
  end
  for _, d in ipairs(drops or EMPTY) do
    if d.class == 12 and d.quests and not seen[d.item] and not W().hidden("item", d.item) then
      seen[d.item] = true
      for _, id in ipairs(d.quests.ids or EMPTY) do
        if not W().hidden("quest", id, env) then
          local l = items[id] or {}
          l[#l + 1], items[id] = d, l
          input[#input + 1] = { quest = id, role = "item" }
        end
      end
    end
  end
  local groups, details, byId = WC.previewQuests(input, npc, env)
  -- The global name index may still be warming up, or omit other-side quests.
  local ids = {}
  for id in pairs(byId) do ids[#ids + 1] = id end
  local tags = NS.Model.distinct(ids, env, { hide = false })
  local s = { key = "Quests", kind = "list", profile = true, columns = PROFILE_QUEST_COLUMNS,
    link = questLink, rows = {}, total = 0, empty = "No matching quests.", env = env,
    logRevision = NS.HubDrops and NS.HubDrops.logRevision }
  filters = filters or EMPTY
  local role, query = filters.role or "all", fold(filters.query or "") or ""
  for _, group in ipairs(groups) do
    for _, source in ipairs(group.rows) do
      s.total = s.total + 1
      local id, status = source.quest, group.title
      local a = byId[id]
      a.both, a.available, a.ready = a.starts and a.ends, status == "Available", status == "Ready to hand in"
      if role == "all" or a[role] then
        local names = {}
        if a.starts or a.ends then names[1] = a.both and "Both" or (a.starts and "Starts" or "Turn-in") end
        if a.objective then names[#names + 1] = "Objective" end
        if a.item then names[#names + 1] = "Quest item" end
        local r = Q.npcRow(id, env, items[id], tags)
        r.status, r.detail, r.roles, r.role = status, details[source], a, concat(names, ", ")
        local text = r.name .. " " .. r.role .. " " .. status .. " " .. (r.objective or "") .. " " .. (r.requires or "")
        if a.both then text = text .. " starts turn-in" end
        if query == "" or (fold(text) or ""):find(query, 1, true) then s.rows[#s.rows + 1] = r end
      end
    end
  end
  s.toolbar = { controls = {
    { kind = "choice", key = "role", options = QUEST_ROLES, width = 128 },
    { kind = "edit", key = "query", hint = "Find quests", width = 216 },
    { kind = "button", key = "reset", label = "Reset" },
  }, values = { role = role, query = filters.query }, status = #s.rows .. " / " .. s.total,
    change = function(key, value)
      local updated = { role = role, query = filters.query }
      updated[key] = value
      W().pick("npcQuests", key ~= "reset" and updated or nil)
    end }
  s.tip = function(r)
    local lines = { r.name, r.status }
    if r.detail then lines[#lines + 1] = r.detail end
    if r.objective then lines[#lines + 1] = r.objective end
    return lines
  end
  return s
end

-- one line per good (a vendor's goods from several sources): the game's own window first, then WoW Forever's, then
-- the original game's
local SELL_RANK = { G = 1, C = 2, F = 2, ["~"] = 3 }
function WC.oneSell(list)
  if not isTable(list) then return list end
  local best, order = {}, {}
  local hit = grouped[list]
  if hit and hit.n == #list then return hit.rows end
  for _, r in ipairs(list) do
    local b = best[r.item]
    if not b then best[r.item] = r order[#order + 1] = r.item
    elseif (SELL_RANK[r.mark] or 4) < (SELL_RANK[b.mark] or 4) then best[r.item] = r end
  end
  local out = {}
  for i, k in ipairs(order) do out[i] = best[k] end
  grouped[list] = { n = #list, rows = out }
  return out
end

-- the middle spawn point of a place (the one nearest the middle of them all stands for the lot)
local function middle(points)
  if not isTable(points) or #points == 0 then return nil end
  local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
  local good = {}
  for _, p in ipairs(points) do
    -- a point of -1, -1 is the data's "no coordinates" (a creature inside a dungeon): not a place (review of M1-039)
    if (tonumber(p[1]) or -1) >= 0 and (tonumber(p[2]) or -1) >= 0 then
      good[#good + 1] = p
      x0, x1, y0, y1 = min(x0, p[1]), max(x1, p[1]), min(y0, p[2]), max(y1, p[2])
    end
  end
  local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
  local best, bd
  for _, p in ipairs(good) do
    local d = (p[1] - cx) ^ 2 + (p[2] - cy) ^ 2
    if not bd or d < bd then best, bd = p, d end
  end
  return best
end
WC.middle = middle

---------------------------------------------------------------------------------------------------------------
-- Dialogue: the Text part's record in a few lines (the original game's lines marked "~")
---------------------------------------------------------------------------------------------------------------

local SAYS = { say = "Says", yell = "Yells", whisper = "Whispers", emote = "Emote" }
function WC.dialogue(d, name)
  if not isTable(d) then return nil end
  local T = part("Text")
  local who
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then who = { name = e.name, class = e.className, race = e.raceName, sex = e.sex } end
  end
  local function fill(t)
    if type(t) ~= "string" then return nil end
    if T and isFn(T.fill) then
      local ok, v = pcall(T.fill, t, who or {})
      if ok and type(v) == "string" then t = v end
    end
    return (t:gsub("\r", ""))
  end
  local out = {}
  for _, p in ipairs(isTable(d.pages) and d.pages or {}) do
    local t = fill(p)
    if t and t ~= "" then out[#out + 1] = "\"" .. t .. "\"" end
  end
  for _, o in ipairs(isTable(d.options) and d.options or {}) do
    local t = fill(isTable(o) and o.text or o)
    if t and t ~= "" then out[#out + 1] = "Option: " .. t end
  end
  for _, s in ipairs(isTable(d.says) and d.says or {}) do
    if isTable(s) then
      local t = fill(s.text)
      if t and t ~= "" then
        if s.kind == "emote" then out[#out + 1] = "Emote: " .. t:gsub("%%s", name or "It")
        else out[#out + 1] = (SAYS[s.kind] or "Says") .. ": \"" .. t .. "\"" end
      end
    end
  end
  if #out == 0 then return nil end
  return concat(out, "\n\n")
end

---------------------------------------------------------------------------------------------------------------
-- The page model
---------------------------------------------------------------------------------------------------------------


-- a list block: rows (nil: none known), loading while WikiData gathers it
-- known: the data part was read and holds nothing for it ("none known", where "no data yet" says a part is missing)
local function listBlock(title, rows, loading, cols, link, extra, known)
  local s = { title = title, kind = "list", rows = rows or EMPTY, columns = cols, limit = WC.LIMIT, link = link,
    loading = loading and #(rows or EMPTY) == 0 or nil }
  if extra then for k, v in pairs(extra) do s[k] = v end end
  if known and not s.loading and #s.rows == 0 then s.empty = WC.NONE end
  return s
end

-- the kind tag (the prototype's: its main role)
function WC.tag(f)
  local rank = tonumber(f.rank) or 0
  if rank >= 2 and WC.RANK_WORD[rank] then return WC.RANK_WORD[rank] end
  if f.trainer or (isTable(f.teaches) and #f.teaches > 0) then return "Trainer" end
  if isTable(f.sells) and #f.sells > 0 then return "Vendor" end
  for _, q in ipairs(isTable(f.quests) and f.quests or EMPTY) do
    if q.role == "starts" or q.role == "ends" then return "Quest giver" end
  end
  -- no side known and no guess (the lists leave it out): a creature, not a monster (a kill list alone is not enough
  -- where the lists say so: a person at a town)
  if WC.sideUnknown(f) then return "Creature" end
  if not WC.sideOf(f) then return rank == 1 and "Elite" or "Monster" end
  return "Person"
end

local function countRoles(f)
  local s, e = 0, 0
  for _, q in ipairs(isTable(f.quests) and f.quests or EMPTY) do
    if q.role == "starts" then s = s + 1 elseif q.role == "ends" then e = e + 1 end
  end
  return s, e
end
local function plural(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end

function WC.lead(f, x)
  if not f.name then return nil end
  local zones = {}
  for i, p in ipairs(isTable(f.places) and f.places or EMPTY) do
    if p.zone then zones[#zones + 1] = p.zone end
    if i >= 5 then break end
  end
  local zs = #zones > 0 and (concat(zones, ", ", 1, min(3, #zones)) .. (#zones > 3 and (" and " .. (#zones - 3) .. " more zones") or "")) or nil
  local lv = W().levels(f.minLevel, f.maxLevel)
  local rank = tonumber(f.rank) or 0
  local kind = isTable(x) and isTable(x.kind) and x.kind.type or nil
  local monster = not WC.sideOf(f)
  local s = f.name .. (f.title and (", " .. f.title .. ",") or "")
  if lv then
    local what
    if rank >= 2 then what = WC.RANK_WORD[rank]:lower()
    elseif type(kind) == "string" and kind ~= "Humanoid" then
      what = kind:lower()
    else what = monster and "creature" or "person" end
    s = s .. " is a level " .. lv .. (rank == 1 and " elite" or "") .. " " .. what
      .. (zs and ((monster and " found in " or " who stands in ") .. zs) or "") .. "."
  else
    s = s .. " is known by name only" .. (zs and ("; it stands in " .. zs) or "") .. "."
  end
  if not (isTable(f.wait) and f.wait.quests) then
    local qs, qe = countRoles(f)
    if qs > 0 and qe > 0 then s = s .. " Starts " .. plural(qs, "quest") .. " and ends " .. plural(qe, "quest") .. "."
    elseif qs > 0 then s = s .. " Starts " .. plural(qs, "quest") .. "."
    elseif qe > 0 then s = s .. " Ends " .. plural(qe, "quest") .. "." end
  end
  return s
end

-- "Does": a count once its block is gathered ("..." while it is; "no data yet" when its part is not installed)
local function doesCount(f, block, list, one, none)
  if isTable(f.wait) and f.wait[block] then return "..." end
  if not isTable(list) then return nil end
  if #list == 0 then return none end
  return plural(#list, one)
end

-- Filter at presentation time so changing Settings affects the shared page
-- and its preview without changing the cached quest roles.
local function visibleQuests(f)
  local M = NS.Model
  if not (isTable(f.quests) and M and isFn(M.notInGameHidden)) then return f end
  local env = isFn(NS.env) and NS.env() or nil
  local visible = {}
  for _, r in ipairs(f.quests) do
    if not M.notInGameHidden(r.quest, env) then visible[#visible + 1] = r end
  end
  if #visible == #f.quests then return f end
  local copy = {}
  for k, v in pairs(f) do copy[k] = v end
  copy.quests = visible
  return copy
end

function WC.model(f, x, opts)
  f = isTable(f) and visibleQuests(f) or { why = {}, wait = {} }
  x = isTable(x) and x or {}
  local id = f.id
  local wait, why = isTable(f.wait) and f.wait or EMPTY, isTable(f.why) and f.why or EMPTY
  local name = f.name or ("Creature " .. tostring(id))
  local m = { title = name, tag = f.name and WC.tag(f) or nil, sections = {} }
  local lv = W().levels(f.minLevel, f.maxLevel)
  local zones = {}
  for _, p in ipairs(isTable(f.places) and f.places or EMPTY) do if p.zone then zones[#zones + 1] = p.zone end end
  local sub = {}
  if lv then sub[#sub + 1] = "Level " .. lv end
  if f.title then sub[#sub + 1] = f.title end
  if #zones > 0 then sub[#sub + 1] = concat(zones, ", ", 1, min(2, #zones)) end
  m.sub = #sub > 0 and concat(sub, " \194\183 ") or nil
  m.lead = WC.lead(f, x) or (why.basic and ("Creature " .. tostring(id) .. ": " .. why.basic .. ".")) or nil

  -- the fact lines: the numbers measured in Forever (one calm line when there are none), the original game's
  local me = WC.measured(x)
  if me.health or me.melee or me.mana or me.xp then
    m.facts = { { { "Health", me.health }, { "Mana", me.mana }, { "Melee", me.melee }, { "XP", me.xp } } }
  else
    m.facts = { { { "Health, mana, melee and XP", nil } } }
  end
  local og = WC.original(x) or {}
  m.facts[#m.facts + 1] = { { "Armour", og.armor }, { "Resistances", og.resist }, { "Respawn", og.respawn } }

  local S = m.sections
  local groups, nd = WC.dropGroups(f.drops)
  local vendor = isTable(f.sells) and #f.sells > 0
  local trainer = f.trainer ~= nil or (isTable(f.teaches) and #f.teaches > 0)
  local rank = tonumber(f.rank) or 0
  -- the prototype's "monsterish": a known creature friendly to nobody that serves nobody, a rare or a boss, or
  -- anything with drops: it gets Abilities, Drops and the combat facts even when they are empty
  -- (a creature whose side no source gives is not monsterish for that alone: WC.sideUnknown)
  local monsterish = (f.name and not WC.sideOf(f) and not WC.sideUnknown(f) and not vendor and not trainer) or rank >= 2
    or nd > 0
  m.monsterish = monsterish and true or false
  if monsterish and not wait.drops then
    local v = WC.killValue(id, f.drops, f.meanCoin)
    local line = { { label = "Gold per kill estimate", value = v.text, tip = v.tip } }
    m.facts[#m.facts + 1] = line
  end
  -- the fact lines (the prototype: the measured line only for a monster or with numbers; the original game's with it,
  -- or alone when there is a record)
  if not (monsterish or me.health or me.melee or me.mana or me.xp) then
    m.facts = WC.original(x) and { m.facts[2] } or nil
  end

  -- Abilities: which spells it was seen casting in Forever (the Compendium part); only for a monster or with casts
  local casts = listOf(x.casts)
  if #casts > 0 then
    S[#S + 1] = listBlock("Abilities", casts, false, WC.CAST_COLUMNS, nil,
      { note = "Damage, timing and frequency are unavailable." })
  elseif monsterish then
    S[#S + 1] = listBlock("Abilities", nil, false, WC.CAST_COLUMNS)
  end

  -- The compact reader keeps method groups. A book visit merges those groups into one list.
  local itemCount = nd
  if opts and opts.full and (monsterish or wait.drops) and NS.HubDrops then
    local s = NS.WikiItem.acquisitions(f, false, NS.env(), opts.picks and opts.picks.compactDrops)
    itemCount = s.acquisition.count
    table.insert(S, 1, s)
  elseif wait.drops and nd == 0 then
    S[#S + 1] = listBlock("Drops", nil, true, WC.DROP_COLUMNS)
  elseif nd > 0 then
    S[#S + 1] = { title = "Drops", kind = "list", columns = WC.DROP_COLUMNS, groups = groups, link = itemLink,
      itemOf = itemOf, loading = wait.drops or nil, total = nd }
  elseif monsterish then
    S[#S + 1] = listBlock("Drops", nil, false, WC.DROP_COLUMNS)    -- "no data yet" (the prototype's)
  end

  -- Quests it starts, ends or is part of the objective of: only when there are some (the prototype's), grouped
  if wait.quests then
    if f.name then S[#S + 1] = listBlock("Quests", nil, true, WC.QUEST_COLUMNS) end
  else
    local QG = WC.questGroups(f.quests)
    if #QG > 0 then
      S[#S + 1] = { title = "Quests", kind = "list", columns = WC.QUEST_COLUMNS, groups = QG, link = questLink }
    end
  end

  -- what it sells and teaches: only when there are some (the prototype's)
  if isTable(f.sells) and #f.sells > 0 then
    local rep = false
    for _, r in ipairs(f.sells) do if r.faction then rep = true break end end
    S[#S + 1] = listBlock("Sells", WC.oneSell(f.sells), false, rep and WC.SELL_COLUMNS_REP or WC.SELL_COLUMNS, itemLink,
      { itemOf = itemOf, note = "List prices, before any reputation discount.",
        expandText = function(t) return "show all " .. W().num(t) .. " items" end })
  elseif wait.sells and f.name then
    S[#S + 1] = listBlock("Sells", nil, true, WC.SELL_COLUMNS)
  end
  if isTable(f.teaches) and #f.teaches > 0 then
    S[#S + 1] = listBlock("Teaches", f.teaches, false, WC.TEACH_COLUMNS, nil,
      { expandText = function(t) return "show all " .. W().num(t) .. " spells" end })
  elseif wait.teaches and f.name then
    S[#S + 1] = listBlock("Teaches", nil, true, WC.TEACH_COLUMNS)
  end

  -- where it stands: every zone's places (the prototype's table; the map of the first zone is the info box's picture);
  -- always shown, "no data yet" when none
  local places = isTable(f.places) and f.places or nil
  local p0 = places and places[1]
  local mid = p0 and middle(p0.points)
  S[#S + 1] = listBlock("Where it stands", places, false, WC.PLACE_COLUMNS, placeLink)

  -- Dialogue (not in the prototype's page; kept, shown only when there is some)
  local talk = WC.dialogue(f.dialogue, f.name)
  if talk then S[#S + 1] = { title = "Dialogue", kind = "text", text = talk } end

  -- the info box
  local qs, qe = countRoles(f)
  local near = isTable(x.near) and x.near.name or nil
  local kindType = isTable(x.kind) and x.kind.type or nil
  local function react(s)
    return (WC.reaction(f, x, s))
  end
  local about = {}
  if f.title then about[#about + 1] = { "Title", f.title } end
  about[#about + 1] = { "Level", lv and (lv .. ((tonumber(f.rank) == 1 or tonumber(f.rank) == 2) and " elite" or "")) or nil }
  if kindType then about[#about + 1] = { "Kind", kindType } end
  about[#about + 1] = { "Rank", f.rankName }
  if me.healthBox then about[#about + 1] = { "Health", me.healthBox } end
  m.infobox = {
    model = (f.name and id) and { creature = id } or nil,
    -- the map seam (WikiPage.mapSlot, M1-036's thumbnail): the first zone, the spawn nearest the middle of them all
    picture = p0 and { zone = p0.zone or ("m" .. tostring(p0.map)), map = p0.map, x = mid and mid[1], y = mid and mid[2],
      label = (p0.zone or ("map " .. tostring(p0.map))) .. " \194\183 " .. ((p0.count == 1 and mid)
        and format("%.1f, %.1f", mid[1], mid[2]) or ((W().num(p0.count) or "Unknown") .. (p0.count == 1 and " place" or " places"))) } or nil,
    groups = {
      { title = "Reaction", rows = { { label = "Horde", value = react("H"), icon = WC.BANNER.H },
        { label = "Alliance", value = react("A"), icon = WC.BANNER.A } } },
      { title = "About", rows = about },
      { title = "Where", rows = {
        p0 and { label = "Zone", value = p0.zone or ("map " .. tostring(p0.map)), link = { kind = "place", id = p0.map } }
          or { "Zone", nil },
        { "Near", near },
        { "Coordinates", mid and format("%.1f, %.1f", mid[1], mid[2]) or nil } } },
      { title = "Does", rows = {
        { "Quests", wait.quests and "..." or (isTable(f.quests) and ((qs > 0 or qe > 0) and ("starts " .. qs .. ", ends " .. qe) or "none") or nil) },
        { "Sells", doesCount(f, "sells", f.sells, "item", "nothing") },
        { "Teaches", doesCount(f, "teaches", f.teaches, "spell", "nothing") },
        { "Drops", wait.drops and "..." or (isTable(f.drops) and (nd > 0 and plural(itemCount, "item") or "nothing known") or nil) } } },
    },
  }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The full page projects one role at a time from the same sections used by
-- the compact reader. Keep the rows and links of the original model intact.
local POINT_COLUMNS = {
  { key = "zone", title = "Zone", min = 130, flex = 1 },
  { key = "at", title = "Coordinates", width = 132 },
  { key = "count", title = "Locations", kind = "number", width = 84, align = "RIGHT" },
}
local function locations(places)
  local rows = {}
  local WM = NS.WikiMap
  for _, place in ipairs(places or EMPTY) do
    local map = tonumber(place.map)
    if map and map > 0 then
      local zone = place.zone or ("Map " .. map)
      local marks = {}
      local function add(x, y)
        local id = map .. ":" .. tostring(x) .. ":" .. tostring(y)
        if x then marks[#marks + 1] = { x = x / 100, y = y / 100, id = id } end
        rows[#rows + 1] = { id = id, map = map, zone = zone, x = x, y = y, marks = marks,
          at = x and format("%.2f, %.2f", x, y) or "Unknown" }
      end
      local start = #rows + 1
      for _, pt in ipairs(place.points or EMPTY) do
        if WM and WM.validPoint and WM.validPoint(pt[1], pt[2], 100) then add(pt[1], pt[2]) end
      end
      if #marks == 0 then add() end
      for i = start, #rows do rows[i].count = #marks end
    end
  end
  return rows
end

local function roleRows(s)
  local r = {}
  for k, v in pairs(s) do r[k] = v end
  r.key, r.title, r.groups, r.profile = s.key or s.title, nil, nil, true
  if s.title == "Drops" and not s.acquisition then
    r.rowKey = dropKey
    r.columns = { s.columns[1], { key = "how", title = "Method", min = 82, flex = .4, value = function(row)
      for _, g in ipairs(WC.DROP_GROUPS) do if g.how == row.how then return g.title end end
      return "Gathering"
    end } }
    for i = 2, #s.columns do r.columns[#r.columns + 1] = s.columns[i] end
  elseif s.title == "Teaches" or s.title == "Abilities" then
    r.spellOf = function(row) return row.spell end
    r.rowKey = r.spellOf
    r.link = function(row)
      local CD = NS.WikiClassData
      if row.spell and CD and CD.ability and CD.ability(row.spell) then
        return { kind = "spell", id = row.spell }
      end
    end
  end
  return r
end

-- Resolve only this teacher's lessons. A rank belongs to its taught spell,
-- while the spell page is addressed by the base ability and a variant.
local function lessonMembers(f)
  local cd = NS.WikiClassData
  if not (cd and f.trainer and f.trainer.kind == "class") then return EMPTY end
  if cd.classes and cd.trainerMembers and f.title then
    for _, class in ipairs(cd.classes()) do
      if f.title:sub(1, #class.name) == class.name then
        return cd.trainerMembers(class.id)
      end
    end
  end
  -- Portal trainers have no class in the title. Accept only directly
  -- decodable abilities, never a guessed page for an arbitrary lesson ID.
  local members = {}
  if cd.ability then
    for _, lesson in ipairs(f.teaches or EMPTY) do
      local a, m = cd.ability(lesson.spell, lesson.spell)
      if a and m then members[m.id] = { base = a.id, name = a.name, rank = m.subtext, level = m.level } end
    end
  end
  return members
end

local function lessonRow(r, crafts, member)
  local wi = NS.WikiItem
  local facts = W().spellFacts(r.spell) or EMPTY
  local function rankOf(s) return type(s) == "string" and s:match("^Rank %d+$") end
  local rank = rankOf(facts.subtext) or (member and rankOf(member.rank))
  local name = facts.name or r.name or (member and member.name) or spellName(r)
  if rank then name = name .. " · " .. rank end
  local row = { spell = r.spell, name = name, fee = r.fee, level = r.level or (member and member.level), skill = r.skill,
    description = facts.text, base = member and member.base, skillsClass = member and member.skillsClass }
  if crafts and isFn(crafts.recipe) then
    local ok, recipe = pcall(crafts.recipe, r.spell)
    if ok and isTable(recipe) then
      row.yellow, row.grey = recipe.yellow, recipe.grey
      if recipe.item and not W().hidden("item", recipe.item) then
        local h = wi.head(recipe.item) or EMPTY
        row.product, row.productName, row.quality = recipe.item, h.name, h.quality
        row.itemLevel, row.useLevel = h.itemLevel, h.reqLevel and h.reqLevel > 0 and h.reqLevel or nil
      end
      row.materials = wi.materials(r.spell)
      local words = {}
      for i, mat in ipairs(row.materials or EMPTY) do
        words[i] = (mat.count and mat.count .. " × " or "") .. mat.name
      end
      row.ingredients = concat(words, ", ")
    end
  end
  return row
end

local function lessonList(s, f, filters)
  local pd, fold = NS.WikiProfData, NS.Names.fold
  local lo, hi, issue = pd.skillBounds(filters, 300)
  local q, rows, crafts = fold(filters.q), {}, part("Crafts")
  local members = lessonMembers(f)
  local recipe, level = false, false
  for _, lesson in ipairs(s.rows) do
    if lesson.skillLine then recipe = true end
    local member = members[lesson.spell]
    if lesson.level or (member and member.level) then level = true end
    local skill = lesson.skill
    if not issue and (not lo or skill and skill >= lo) and (not hi or skill and skill <= hi) then
      local row = lessonRow(lesson, crafts, member)
      local text = q and fold(row.name .. " " .. (row.ingredients or "") .. " " .. (row.productName or ""))
      if not q or (text and text:find(q, 1, true)) then
        rows[#rows + 1] = row
      end
    end
  end
  local cols = WC.TEACH_COLUMNS
  s.columns = { cols[1] }
  if recipe then
    s.columns[2] = { key = "ingredients", title = "Materials", min = 115, flex = 1.45, drop = 1 }
    s.columns[3] = { key = "yellow", title = "Yellow", width = 56, kind = "number", drop = 3 }
    s.columns[4] = { key = "grey", title = "Grey", width = 46, kind = "number", drop = 3 }
    s.columns[5] = { key = "useLevel", title = "Use level", width = 72, kind = "number", drop = 2 }
  end
  if level then s.columns[#s.columns + 1] = cols[2] end
  s.columns[#s.columns + 1] = cols[3]
  s.columns[#s.columns + 1] = cols[4]
  s.note = recipe and "Both skill limits are inclusive. Skill 0 is Starter. Yellow and grey mark difficulty changes. Use level applies to the product."
    or "Both skill limits are inclusive. Level is the character level needed to learn a lesson."
  s.empty = issue or "No matching lessons."
  s.toolbar = { controls = {
      { kind = "edit", key = "min", hint = "Min skill", width = 72 },
      { kind = "edit", key = "max", hint = "Max skill", width = 72 },
      { kind = "edit", key = "q", hint = "Find lessons or materials", width = 200 },
      { kind = "button", key = "reset", label = "Reset", width = 56 },
    }, values = filters, status = plural(#rows, "lesson"),
    change = function(field, value)
      local nextValues = {}
      if field ~= "reset" then
        for k, v in pairs(filters) do nextValues[k] = v end
        nextValues[field] = value
      end
      W().pick("lessons", nextValues)
    end }
  s.rows = rows
  s.link = function(row)
    if row.base then return { kind = "spell", id = row.base, variant = tostring(row.spell) } end
    if row.skillsClass then return { kind = "class", id = row.skillsClass, tab = "skills" } end
    if row.product then return { kind = "item", id = row.product, quality = row.quality } end
  end
end

-- Called after normalisation so a grouped section already has all its rows.
function WC.profile(m, data, ctx)
  local f, x, state = data.facts, data.extra, ctx.bookmark
  local p = { id = f.id, state = state, stats = {}, roles = {}, tabs = {}, points = locations(f.places) }
  m.profile = p
  local preferred = tonumber(tostring(data.incoming):match("^m?(%d+)$"))
  for i, row in ipairs(p.points) do
    if row.id == state.point then p.point = i break end
    if not p.point and row.map == preferred then p.point = i end
  end
  p.point = p.point or 1
  local detail = { { kind = "facts", facts = m.facts } }
  for _, s in ipairs(m.sections) do
    local pinned = s.acquisition and #(s.acquisition.pins or EMPTY) > 0
    if s.kind == "list" and (#s.rows > 0 or pinned) and s.title ~= "Where it stands" then
      p.roles[s.title] = roleRows(s)
    elseif s.kind == "text" then detail[#detail + 1] = s end
  end
  local quests = WC.questTab(p.roles.Quests and p.roles.Quests.rows,
    p.roles.Drops and p.roles.Drops.rows, f.id, NS.WikiQuest.env(), ctx.picks.npcQuests)
  p.roles.Quests = quests.total > 0 and quests or nil
  if #p.points > 0 then
    p.roles.Locations = { kind = "list", key = "Locations", columns = POINT_COLUMNS, rows = p.points,
      profile = true, link = placeLink }
  end
  local starts, ends = countRoles(f)
  local function tab(key, count)
    if p.roles[key] or key == "Details" then
      p.tabs[#p.tabs + 1] = { key = key, label = key, count = count }
    end
  end
  local order = starts + ends > 0 and { "Teaches", "Sells", "Quests", "Drops", "Abilities", "Locations" }
    or { "Teaches", "Sells", "Drops", "Quests", "Abilities", "Locations" }
  for _, key in ipairs(order) do
    local s = p.roles[key]
    if s then
      local count = s.acquisition and s.acquisition.count or (key == "Quests" and s.total) or #s.rows
      if key == "Locations" then
        count = 0
        for _, row in ipairs(s.rows) do if row.x then count = count + 1 end end
      end
      tab(key, count)
    end
  end
  local reaction = m.infobox.groups[1].rows
  detail[#detail + 1] = { title = "Reaction", kind = "facts", facts = { reaction } }
  if f.nearest and f.nearest.name then
    detail[#detail + 1] = { kind = "text", text = "Near " .. f.nearest.name }
  end
  tab("Details")
  local wanted = ctx.tab or state.role or (ctx.picks.compactDrops and "Drops")
  if not f.ready and ((wanted and not p.roles[wanted] and wanted ~= "Details")
      or (not wanted and not next(p.roles))) then
    p.loading = true
  end
  p.key = (p.roles[wanted] or wanted == "Details") and wanted or p.tabs[1].key
  for _, t in ipairs(p.tabs) do t.cur = t.key == p.key end
  p.sections = p.loading and { { kind = "loading" } } or (p.roles[p.key] and { p.roles[p.key] } or detail)
  m.tab = p.key

  local side, kind = WC.sideOf(f), x.kind or EMPTY
  p.person = side ~= nil or p.roles.Teaches ~= nil or p.roles.Sells ~= nil or starts + ends > 0
  local level = W().levels(f.minLevel, f.maxLevel)
  p.role = f.title or (kind.type and kind.family and (kind.type .. " · " .. kind.family)) or m.tag
  local info = {}
  if level then info[#info + 1] = "Level " .. level end
  if side then info[#info + 1] = sideWord(side) end
  if f.rankName and f.rankName ~= p.role then info[#info + 1] = f.rankName end
  if kind.type and not p.role:find(kind.type, 1, true) then info[#info + 1] = kind.type end
  p.line = concat(info, " · ")
  local function stat(label, value, tip)
    if value then p.stats[#p.stats + 1] = { label = label, value = value, tip = tip } end
  end
  local og, me = WC.original(x) or EMPTY, WC.measured(x)
  if p.roles.Teaches or p.roles.Sells or starts + ends > 0 then
    if p.roles.Teaches then
      local lessons = p.roles.Teaches
      local profession
      for _, row in ipairs(lessons.rows) do
        if row.skillLine then
          if profession and profession ~= row.skillLine then profession = nil break end
          profession = row.skillLine
        end
      end
      if profession then stat("Profession", NS.WikiProfData.name(profession)) end
      stat("Lessons", #lessons.rows)
      if p.key == "Teaches" then lessonList(lessons, f, ctx.picks.lessons or EMPTY) end
    end
    if p.roles.Sells then
      local limited, packs = 0, 0
      for _, r in ipairs(p.roles.Sells.rows) do
        if r.limited or (tonumber(r.stock) or 0) > 0 then limited = limited + 1 end
        if (tonumber(r.buyCount) or 1) > 1 then packs = packs + 1 end
      end
      stat("Goods", #p.roles.Sells.rows)
      if limited > 0 then stat("Limited stock", limited) end
      if packs > 0 then stat("Sold in packs", packs) end
    end
    if starts > 0 then stat("Starts", plural(starts, "quest")) end
    if ends > 0 then stat("Turn-ins", plural(ends, "quest")) end
    if starts + ends > 0 then
      local lo, hi
      for _, row in ipairs(f.quests or EMPTY) do
        if row.level and row.level > 0 then lo, hi = min(lo or row.level, row.level), max(hi or row.level, row.level) end
      end
      if lo then stat("Quest levels", W().levels(lo, hi)) end
    end
    stat("Armor", og.armor)
  else
    local best, melee
    for _, row in ipairs(x.combat or EMPTY) do
      if row.level and row.health and #row.health > 0 and (not best or (row.spawns or 0) > (best.spawns or 0)) then best = row end
      if row.level and row.melee_low and row.melee_high and (not melee or (row.melee_hits or 0) > (melee.melee_hits or 0)) then
        melee = row
      end
    end
    if best then
      stat("Health at " .. best.level, WC.measured({ combat = { best } }).health)
      if best.melee_low and best.melee_high then melee = best end
    else stat("Health", me.healthBox) end
    if melee then stat("Melee at " .. melee.level, range(melee.melee_low, melee.melee_high))
    else stat("Melee", me.melee) end
    stat("Armor", og.armor)
    if p.roles.Abilities then
      local cast = p.roles.Abilities.rows[1]
      local name = cast.name or W().spellName(cast.spell)
      if name then stat("Ability", name) else stat("Abilities", #p.roles.Abilities.rows) end
    end
    stat("Respawn", og.respawn)
    for _, line in ipairs(m.facts) do
      for _, cell in ipairs(line) do
        if cell.label == "Gold per kill estimate" then stat("Gold per kill", cell.value, cell.tip) end
      end
    end
  end
  -- Tab and header counts always describe the complete stock.
  if p.key == "Sells" and not p.loading then stockList(p.roles.Sells, ctx.picks.stock or EMPTY) end
end

-- The zone picker only runs while requested. The map scan belongs to
-- WikiPlaceData and can resume on a later visit. Never keep rows in history.
function WC.localIndex(map, person)
  local PD = NS.WikiPlaceData
  local scan = PD and PD.scan and PD.whoSplit and PD.scan(map)
  if not scan then return end
  local C = part("Compendium")
  local fold = NS.Names and NS.Names.fold or string.lower
  local rows, i = nil, 1
  local index = { rows = {} }
  function index.step()
    if scan.cancelled then return false end
    if not scan.ready and scan.step() then return true end
    if not rows then
      local people, monsters = PD.whoSplit(scan.rows, WC.side())
      rows = person and people or monsters
    end
    for _ = 1, 48 do
      local r = rows[i]
      if not r then index.ready = true return false end
      local kind
      if C and isFn(C.kind) then
        local ok, k = pcall(C.kind, r.id)
        if ok and isTable(k) then kind = k end
      end
      if not W().hidden("creature", r.id) then
        local rank = WC.RANK_WORD[r.rank] or (r.rank == 0 and "Normal" or "")
        local family = kind and kind.family or ""
        local words = concat({r.name, r.title or "", family, rank}, " ")
        index.rows[#index.rows + 1] = { id = r.id, name = r.name, words = fold(words),
          family = family, rank = rank, level = W().levels(r.minLevel, r.maxLevel),
          low = r.minLevel, high = r.maxLevel or r.minLevel }
      end
      i = i + 1
    end
    return true
  end
  function index.matches(query)
    local result = {}
    local q = fold(query or "") or ""
    local level = tonumber(q:match("^%d+$"))
    for _, r in ipairs(index.rows) do
      if (level and r.low and level >= r.low and level <= r.high) or (not level and r.words:find(q, 1, true)) then
        result[#result + 1] = r
      end
    end
    return result
  end
  return index
end

-- The page kinds
---------------------------------------------------------------------------------------------------------------

-- the work a page waits on: WikiData's slices for these facts (the page opened last is WikiData's front job)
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
WC.workOf = workOf

-- The breadcrumb can name a seller or trainer even without a quest record.
function WC.name(id)
  local WD = WDx()
  return WD and WD.creatureName(id)
end

function WC.build(id, variant, ctx)
  id = tonumber(id)
  if id and W().hidden("creature", id) then
    return { title = WC.name(id) or ("Creature " .. tostring(id)), tag = "Creature", lead = W().HIDDEN }
  end
  local WD = WDx()
  if not (WD and isFn(WD.creature)) or not id then
    return WC.model({ id = id, why = { basic = "the page facts (WikiData.lua) are not loaded" }, wait = {} }, nil)
  end
  local f = WD.creature(id, { side = WC.side() })
  if not f then return WC.model({ id = id, why = { basic = "no id" }, wait = {} }, nil) end
  if not f.ready then
    local work = workOf(f)
    work.sharedAcrossTabs = true -- switching service or filtering the same person keeps the pending facts
    W().wait(work)
  end
  local x = WC.extra(f)
  local m = WC.model(f, x, ctx)
  if f.name and ctx and ctx.full and ctx.bookmark and NS.Hub and NS.Hub.on and NS.Hub.on() then
    m.profile = { facts = visibleQuests(f), extra = x, incoming = variant or ctx.bookmark.fromZone }
    if f.ready and NS.CompendiumPeople and NS.CompendiumPeople.prepare then
      NS.CompendiumPeople.prepare(m.profile, ctx)
    end
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every creature by name, with its level and first zone, read in slices
---------------------------------------------------------------------------------------------------------------

local L = { rows = {}, ready = false, zones = {} }
WC.listState = L

local function zoneOfMap(map)
  local z = L.zones[map]
  if z ~= nil then return z or nil end
  local k = KDB()
  local name
  if k and isFn(k.zone) then
    local ok, r = pcall(k.zone, "m" .. tostring(map))
    if ok and isTable(r) then name = r.name end
  end
  L.zones[map] = name or false
  return name
end

function WC.list() return L end
function WC.resetList()
  L.rows, L.zones, L.ready = {}, {}, false
  L.advance, L.sorting, L.missing, L.of, L.side = nil, nil, nil, nil, nil
end

local function freshList()
  local WD = WDx()
  if L.of and (not WD or WD.stale(L) or L.side ~= WC.side()) then WC.resetList() end
end

function WC.listStep()
  freshList()
  local WD = WDx()
  if L.ready then return false end
  if L.sorting then
    if L.sorting() then return true end
    L.sorting, L.ready = nil, true
    return false
  end
  if not WD then L.ready, L.missing = true, true return false end
  if not L.advance then
    L.side, L.of = WC.side(), WD.dataOf()
    L.advance = WD.creatureDirectory(L.side)
    if not L.advance then L.ready, L.missing = true, true return false end
  end
  for i = 1, WC.LIST_SLICE do
    local row = L.advance()
    if row == nil then
      L.advance = nil
      L.sorting = W().sliceSort(L.rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
      end)
      break
    end
    if row then
      row.zone = row.map and zoneOfMap(row.map) or nil
      L.rows[#L.rows + 1] = row
    end
  end
  return true
end

-- The list is let go a while after the player leaves it (should-fix 6: it kept about 4 MB for the session): a page
-- other than the list shown WC.LIST_KEEP seconds after leaving it frees the rows; coming back reads them again.
WC.LIST_KEEP = 30
function WC.listLeft(now)
  local Wk = W()
  local function free()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if c and c.kind == "creatures" then return end
    WC.resetList()
  end
  if now or not isFn(NS.after) then free() else NS.after(WC.LIST_KEEP, free) end
end
local listShown = false
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and c.kind == "creatures" or false
  if listShown and not here and (#L.rows > 0 or L.advance) then WC.listLeft() end
  listShown = here
end

WC.LIST_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 170, flex = 1 },
  { key = "title", title = "What it is", min = 90, flex = 0.6, drop = 2, value = function(r) return r.title end },
  { key = "level", title = "Level", kind = "number", width = 70, align = "RIGHT",
    value = function(r) return r.minLevel end,
    text = function(r) local l = W().levels(r.minLevel, r.maxLevel) return l or nd() end },
  { key = "zone", title = "Where", min = 110, flex = 0.7, text = function(r) return r.zone or nd() end,
    value = function(r) return r.zone end },
  WC.GOLD_COLUMN,
}

function WC.listModel()
  local ready = L.ready
  local n = #L.rows
  return {
    title = "NPCs and monsters",
    sub = "Every zone \194\183 " .. W().num(n) .. " monsters and people" .. (ready and "" or " so far"),
    sections = { { kind = "list", rows = L.rows, columns = WC.LIST_COLUMNS,
      tip = function(r) return WC.killValue(r.id).tip end,
      loading = not ready or nil,
      link = function(r) return { kind = "creature", id = r.id } end,
      note = L.missing and "Creature information is unavailable." or (ready and "Use Monsters to sort a zone by gold per kill." or "Reading the list...") } },
  }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("creature", { section = "creatures", title = function(id) return WC.name(tonumber(id)) end,
    build = function(id, variant, ctx) return WC.build(id, variant, ctx) end })
  if not WC.listening and isFn(Wk.listen) then WC.listening = true Wk.listen(onWiki) end
  Wk.register("creatures", { build = function()
    freshList()
    if not L.ready then Wk.wait({ step = WC.listStep, done = function() return L.ready end }) end
    if L.ready and NS.CompendiumCreatures then NS.CompendiumCreatures.prepare() end
    return WC.listModel()
  end })
  return true
end
WC.register = register
register()

return WC
