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
-- Mining, Herb gathering, Gathered with a spell; one line per item and way; 15 lines, then "show all N drops"; "no data
-- yet" for a monster with none, hidden for anyone else), Quests (grouped Starts / Ends / Part of the objective; hidden
-- when none), Sells and Teaches (hidden when none), Where it stands (always), Dialogue (ours, only with text); the info
-- box (the figure, the map of its first zone, Reaction, About, Where, Does); the footnote of marks. A block WikiData is
-- still gathering says so quietly.
--   opts.all: the Drops block shows every line (the page's choice "drops" = "all", Wiki.pick)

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

WC.MARKS_NOTE = "~ the original game's number, not yet seen in WoW Forever \194\183 C counted in WoW Forever by players"
  .. " \194\183 F seen in WoW Forever \194\183 G read in WoW Forever from the game's own window"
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

local function mark(m, text)
  if text == nil then return nil end
  if m == "~" then return "~ " .. text end
  if m and m ~= "" then return text .. " " .. m end
  return text
end
WC.mark = mark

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
-- The measured numbers (the prototype's measured(id)): health, mana, melee, XP, each with its mark and count
---------------------------------------------------------------------------------------------------------------

local function counted(text, n)
  if text == nil then return nil end
  if tonumber(n) then return text .. " C " .. W().num(n) end
  return text .. " C"
end

function WC.measured(x)
  local o = {}
  if not isTable(x) then return o end
  local rows = {}
  for _, r in ipairs(listOf(x.combat)) do
    if isTable(r) and (tonumber(r.level) or 0) > 0 and isTable(r.health) and #r.health > 0 then rows[#rows + 1] = r end
  end
  table.sort(rows, function(a, b) return a.level < b.level end)
  if #rows > 0 then
    local hn, parts = 0, {}
    for _, r in ipairs(rows) do
      hn = hn + (tonumber(r.health_seen) or 0)
      local lo, hi = math.huge, 0
      for _, v in ipairs(r.health) do v = tonumber(v) or 0 lo, hi = min(lo, v), max(hi, v) end
      parts[#parts + 1] = { r.level, lo, hi }
    end
    local function one(p) return range(p[2], p[3]) end
    local text
    if #parts == 1 then text = one(parts[1])
    else text = one(parts[1]) .. " at " .. parts[1][1] .. " to " .. one(parts[#parts]) .. " at " .. parts[#parts][1] end
    o.health = counted(text, hn)
    local top = parts[#parts]
    o.healthBox = counted(one(top) .. (#parts > 1 and (" at " .. top[1]) or ""), hn)
    local sn = 0
    for _, r in ipairs(rows) do sn = sn + (tonumber(r.spawns) or 0) end
    o.levelN = sn
  end
  local lo, hi, mn = math.huge, 0, 0
  for _, r in ipairs(listOf(x.combat)) do
    if isTable(r) and tonumber(r.melee_low) and tonumber(r.melee_high) then
      lo, hi = min(lo, r.melee_low), max(hi, r.melee_high)
      mn = mn + (tonumber(r.melee_hits) or 0)
    end
  end
  if hi > 0 then o.melee = counted(range(lo, hi) .. " a hit", mn) end
  local s0 = listOf(x.seen)[1]
  if isTable(s0) then
    o.seen = s0
    local mv = isTable(s0.power) and isTable(s0.power.mana) and s0.power.mana or nil
    if mv and #mv > 0 then
      local a, b = math.huge, 0
      for _, v in ipairs(mv) do v = tonumber(v) or 0 a, b = min(a, v), max(b, v) end
      o.mana = counted(range(a, b), s0.spawns)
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
      o.xp = counted(W().num(best.xp) .. " for a level " .. tostring(best.character_level) .. " player"
        .. (best.creature_level ~= best.character_level and (", it at " .. tostring(best.creature_level)) or ""), best.kills)
    end
  end
  return o
end

-- the original game's armour, resistances and respawn (marked "~")
function WC.original(x)
  local og = isTable(x) and listOf(x.original)[1] or nil
  if not isTable(og) then return nil end
  local o = {}
  if tonumber(og.armor) then o.armor = "~ " .. W().num(og.armor) end
  local res = {}
  for _, p in ipairs({ { "holy", "res_holy" }, { "fire", "res_fire" }, { "nature", "res_nature" }, { "frost", "res_frost" },
    { "shadow", "res_shadow" }, { "arcane", "res_arcane" } }) do
    if (tonumber(og[p[2]]) or 0) ~= 0 then res[#res + 1] = og[p[2]] .. " " .. p[1] end
  end
  o.resist = "~ " .. (#res > 0 and concat(res, ", ") or "none")
  if tonumber(og.respawn_min) then
    o.respawn = "~ " .. ((og.respawn_min == og.respawn_max or not og.respawn_max) and secs(og.respawn_min)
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

local function itemName(r) return r.name or ("item " .. tostring(r.item)) end
local function chanceText(r) return W().pct(r.chance) or nd() end
local function countTip(r)
  if tonumber(r.n) then return { { text = "Counted " .. W().num(r.n) .. " times in WoW Forever.", colour = { 0.7, 0.7, 0.7 } } } end
  return nil
end

WC.DROP_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 170, flex = 1, text = itemName, value = itemName,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "chance", title = "Chance", kind = "number", width = 60, align = "RIGHT", text = chanceText,
    value = function(r) return r.chance end },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
  { key = "word", title = "", min = 64, flex = 0.3, drop = 1, value = function(r) return W().rarity(r.chance) end },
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
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "price", title = "Price", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.price end,
    text = function(r)
      if not tonumber(r.price) then return nd() end
      local m = W().money(r.price)
      if (tonumber(r.buyCount) or 1) > 1 then m = m .. " for " .. r.buyCount end
      return m
    end },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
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

local function spellName(r) return r.name or W().spellName(r.spell) or ("spell " .. tostring(r.spell)) end
WC.TEACH_COLUMNS = {
  { key = "name", title = "Spell", min = 160, flex = 1, text = spellName, value = spellName,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or "none" end },
  { key = "skill", title = "Skill", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return (tonumber(r.skill) or 0) > 0 and tostring(r.skill) or "none" end },   -- the prototype's: 0 is "none"
  { key = "fee", title = "Fee", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.fee end,
    text = function(r) return tonumber(r.fee) and W().money(r.fee) or nd() end },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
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

-- The drops in the prototype's shape (M1-039 review, must-fix 1 and 2): one line per item and way (Wiki.mergeLines:
-- a counted WoW Forever line first, then any WoW Forever line, then the highest chance; the winner's rate and mark
-- are shown, its hover says its count), a group a way. -> groups { { how, title, rows } } (empty ones left out), and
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
  local from = isTable(d.from) and d.from or {}
  local out = {}
  local old = function(which) return from[which] == "old" and "~ " or "" end
  for _, p in ipairs(isTable(d.pages) and d.pages or {}) do
    local t = fill(p)
    if t and t ~= "" then out[#out + 1] = old("pages") .. "\"" .. t .. "\"" end
  end
  for _, o in ipairs(isTable(d.options) and d.options or {}) do
    local t = fill(isTable(o) and o.text or o)
    if t and t ~= "" then out[#out + 1] = old("options") .. "Option: " .. t end
  end
  for _, s in ipairs(isTable(d.says) and d.says or {}) do
    if isTable(s) then
      local t = fill(s.text)
      if t and t ~= "" then
        if s.kind == "emote" then out[#out + 1] = old("says") .. "Emote: " .. t:gsub("%%s", name or "It")
        else out[#out + 1] = old("says") .. (SAYS[s.kind] or "Says") .. ": \"" .. t .. "\"" end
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
      -- the type with its mark when it is the original game's ("a level 2 beast ~"; the part's fourth round)
      what = kind:lower() .. ((x.kind.type_mark == "~") and " ~" or "")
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

function WC.model(f, x, opts)
  f = isTable(f) and f or { why = {}, wait = {} }
  x = isTable(x) and x or {}
  opts = isTable(opts) and opts or {}
  local id = f.id
  local wait, why = isTable(f.wait) and f.wait or EMPTY, isTable(f.why) and f.why or EMPTY
  local name = f.name or ("Creature " .. tostring(id))
  local m = { title = name, tag = f.name and WC.tag(f) or nil, sections = {}, notes = { WC.MARKS_NOTE } }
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
  -- the fact lines (the prototype: the measured line only for a monster or with numbers; the original game's with it,
  -- or alone when there is a record)
  if not (monsterish or me.health or me.melee or me.mana or me.xp) then
    m.facts = WC.original(x) and { m.facts[2] } or nil
  end

  -- Abilities: which spells it was seen casting in Forever (the Compendium part); only for a monster or with casts
  local casts = listOf(x.casts)
  if #casts > 0 then
    S[#S + 1] = listBlock("Abilities", casts, false, WC.CAST_COLUMNS, nil,
      { note = "Which spells it was seen casting in WoW Forever. No damage, timing or how often yet." })
  elseif monsterish then
    S[#S + 1] = listBlock("Abilities", nil, false, WC.CAST_COLUMNS)
  end

  -- Drops: ONE block (the prototype's), one line per item and way, a sub-head a way (When killed, Skinning,
  -- Pickpocket; then Mining, Herb gathering, Gathered with a spell, which the prototype had no line of), the first 15
  -- lines of them all, then "show all N drops" (N counts them all; a choice of the page: Wiki.pick("drops", "all"))
  if wait.drops and nd == 0 then
    S[#S + 1] = listBlock("Drops", nil, true, WC.DROP_COLUMNS)
  elseif nd > 0 then
    local all = opts.all == true
    local G, shown = {}, 0
    for _, g in ipairs(groups) do
      local rows = g.rows
      local cut = rows
      if not all then
        local room = max(0, WC.LIMIT - shown)
        if room < #rows then
          cut = {}
          for i = 1, room do cut[i] = rows[i] end
        end
      end
      shown = shown + #cut
      if #cut > 0 then
        G[#G + 1] = { title = g.title, sub = #cut < #rows and (#cut .. " of " .. W().num(#rows)) or nil, rows = cut }
      end
    end
    local more
    if not all and nd > shown then more = { text = "show all " .. W().num(nd) .. " drops", name = "drops", key = "all" }
    elseif all and nd > WC.LIMIT then more = { text = "show fewer", name = "drops", key = "few" } end
    S[#S + 1] = { title = "Drops", kind = "list", columns = WC.DROP_COLUMNS, groups = G, more = more, link = itemLink,
      itemOf = itemOf, tip = countTip, loading = wait.drops or nil, total = nd }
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
  local s0 = WC.measured(x).seen
  local seen = s0 and ("yes" .. (tonumber(s0.spawns) and (" C " .. W().num(s0.spawns)) or " C")) or nil
  local qs, qe = countRoles(f)
  local near = isTable(x.near) and x.near.name or nil
  local kindType = isTable(x.kind) and x.kind.type or nil
  local function react(s)
    local r, _, guess = WC.reaction(f, x, s)
    return r and guess and (r .. " ~") or r
  end
  local about = {}
  if f.title then about[#about + 1] = { "Title", f.title } end
  about[#about + 1] = { "Level", lv and (lv .. ((tonumber(f.rank) == 1 or tonumber(f.rank) == 2) and " elite" or "")
    .. (f.serviceMark and (" " .. f.serviceMark) or "")) or nil }       -- serviceInfo's (the Compendium part): mark F
  -- with its mark: "~" the original game's, F seen in Forever, G the game's tables (WikiData.kindMark)
  if kindType then
    local km = x.kind.type_mark
    about[#about + 1] = { "Kind", kindType .. (km and (" " .. km) or "") }
  end           -- the prototype leaves both out when not known
  about[#about + 1] = { "Rank", f.rankName }
  if me.healthBox then about[#about + 1] = { "Health", me.healthBox } end
  about[#about + 1] = { "Seen in Forever", seen }
  m.infobox = {
    model = (f.name and id) and { creature = id } or nil,
    -- the map seam (WikiPage.mapSlot, M1-036's thumbnail): the first zone, the spawn nearest the middle of them all
    picture = p0 and { zone = p0.zone or ("m" .. tostring(p0.map)), map = p0.map, x = mid and mid[1], y = mid and mid[2],
      label = (p0.zone or ("map " .. tostring(p0.map))) .. " \194\183 " .. ((p0.count == 1 and mid)
        and format("%.1f, %.1f", mid[1], mid[2]) or (W().num(p0.count) .. (p0.count == 1 and " place" or " places"))) } or nil,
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
        { "Drops", (wait.drops and nd == 0) and "..." or (isTable(f.drops) and (nd > 0 and plural(nd, "item") or "nothing known") or nil) } } },
    },
  }
  return m
end

---------------------------------------------------------------------------------------------------------------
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

-- the name before the page is built (the crumb, the tree line): the record's first field, no decode
function WC.name(id)
  local k = KDB()
  local raw = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
  local s = raw and ((isTable(raw.npcs) and raw.npcs[id]) or (isTable(raw.npcsH) and raw.npcsH[id])) or nil
  local WD = WDx()
  if type(s) == "string" and WD and isFn(WD.head) then
    local ok, h = pcall(WD.head, s, 1)
    if ok and isTable(h) and type(h[1]) == "string" then return h[1] end
  end
  return nil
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
  if not f.ready then W().wait(workOf(f)) end
  local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
  return WC.model(f, WC.extra(f), { all = picks.drops == "all" })
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every creature by name, with its level and first zone, read in slices
---------------------------------------------------------------------------------------------------------------

local L = { rows = {}, ready = false, pos = 1, keys = nil, zones = {} }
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

function WC.listStep()
  if L.ready then return false end
  -- the last part: the sort, in slices (Wiki.sliceSort; should-fix 6 of the review: it was one frame)
  if L.sorting then
    if L.sorting() then return true end
    L.sorting, L.ready = nil, true
    return false
  end
  local k = KDB()
  local raw = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
  if not raw or not isTable(raw.npcs) then L.ready, L.missing = true, true return false end
  if not L.keys then
    -- the ids in the table's own order (the rows are sorted by name at the end: no sort of the ids)
    local keys, seen = {}, {}
    for id in pairs(raw.npcs) do keys[#keys + 1] = id seen[id] = true end
    for id in pairs(isTable(raw.npcsH) and raw.npcsH or EMPTY) do if not seen[id] then keys[#keys + 1] = id end end
    L.keys = keys
    return true
  end
  local WD = WDx()
  local head = WD and WD.head
  local keys = L.keys
  local stop = min(#keys, L.pos + WC.LIST_SLICE - 1)
  for i = L.pos, stop do
    local id = keys[i]
    local s = raw.npcs[id] or (isTable(raw.npcsH) and raw.npcsH[id])
    if type(s) == "string" and isFn(head) and not W().hidden("creature", id) then
      local h = head(s, 5)
      if type(h[1]) == "string" then
        local map = tonumber(s:match(",{(%d+):"))
        L.rows[#L.rows + 1] = { id = id, name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5],
          map = map, zone = map and zoneOfMap(map) or nil }
      end
    end
  end
  L.pos = stop + 1
  if L.pos > #keys then
    L.keys = nil
    L.sorting = W().sliceSort(L.rows, function(a, b)
      if a.name ~= b.name then return a.name < b.name end
      return a.id < b.id
    end)
  end
  return true
end
function WC.list() return L end
function WC.resetList() L.rows, L.ready, L.pos, L.keys, L.zones, L.missing, L.sorting = {}, false, 1, nil, {}, nil, nil end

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
  if listShown and not here and (#L.rows > 0 or L.keys) then WC.listLeft() end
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
}

function WC.listModel()
  local ready = L.ready
  local n = #L.rows
  return {
    title = "NPCs and monsters",
    sub = "Every zone \194\183 " .. W().num(n) .. " monsters and people" .. (ready and "" or " so far"),
    sections = { { kind = "list", rows = L.rows, columns = WC.LIST_COLUMNS, limit = 50,
      loading = (not ready and n == 0) or nil,
      link = function(r) return { kind = "creature", id = r.id } end,
      note = L.missing and "Kobold DB's quest data is not loaded." or (ready and "Sorted by name; a click on a title sorts by it. Filters come later." or "Reading the list..."),
      expandText = function(t) return "show all " .. W().num(t) end } },
  }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("creature", { section = "creatures", title = function(id) return WC.name(tonumber(id)) end,
    build = function(id, variant, ctx) return WC.build(id, variant, ctx) end })
  if not WC.listening and isFn(Wk.listen) then WC.listening = true Wk.listen(onWiki) end
  Wk.register("creatures", { build = function()
    if not L.ready then Wk.wait({ step = WC.listStep, done = function() return L.ready end }) end
    return WC.listModel()
  end })
  return true
end
WC.register = register
register()

return WC
