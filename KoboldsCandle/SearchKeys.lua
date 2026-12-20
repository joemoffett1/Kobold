-- Kobold's Candle: the Compendium search's filter keys (ticket M1-050, notes/searchview.md "M1-050: filter keys").
-- LOGIC ONLY: no game call, no frame. Shared by the map and book. Local list filters stay independent.
--
-- The grammar is the prototype's (docs/work/kobolds-compendium/prototype/sections/search.js, parse()), followed
-- exactly: plain words look in names, in any order; a key and a colon takes values (`zone:"western plaguelands"`);
-- two values on one key mean "or" (`kind:item,recipe`); several keys mean "and"; a minus means "not"
-- (`-kind:quest`); Level, Armor, DPS and Sells for take a number, a range or a comparison (`level:57`,
-- `level:50-60`, `level>=55`, `armor>=300`, `dps:20-30`, `sell>=1g`; money takes g, s, c, a bare number is gold);
-- quotes keep words together, and a quoted phrase on its own is a name search ("the scarlet").
--
--   SK.KEYS                         the keys (the prototype's KEYS: k, label, al = spellings, num, money, hint)
--   SK.parse(text) -> { toks, text } toks: { k, neg, v = { values } } | { k, neg, num = true, op, a, b } |
--                                   { k = "name", neg, v = { phrase } }; text: the plain words left for the name scan
--   SK.canon(k, value) -> value     the value as the data spells it (exact, then starts with, then inside)
--   SK.compile(toks, ctx) -> F | nil   nil when there is no token. F.sig: one text per meaning (the cache key)
--   SK.test(F, kind, id, rk, f) -> true when the entry passes every token (kind 1 quest .. 8 profession, the
--                                   search list's id, its sort key, f its folded name)
--   SK.chipText(tok) -> label, words   how a chip reads ("Zone", "is Western Plaguelands"; "Level", "20 to 30")
--   SK.kindName(kind, id, rk) -> "Creature" | "Item" | "Recipe" | "Quest" | "Place" | "Dungeon" | "Raid" | ...
-- ctx = { side = "A" | "H", fold = fn(text) -> folded, npcRoles = { [npc] = roles }, reward = { [item] = quests } }
--
-- The facts each key reads (Kobold DB's packed records are read field by field into reused buffers: nothing decoded,
-- item acquisitions are kept for the filtered rows):
--   kind    the search list's kind; an item of class 9 is a Recipe; a zone by its kind (Place, Dungeon, Raid,
--           Battleground); Faction, Class, Race, Profession (the Compendium's own kinds)
--   zone    a quest's zone; where a creature stands (the Quests part's spawns, else the Compendium part's map); a
--           place itself, a dungeon its entrance's zone too. Items use verified acquisition locations.
--   level   a quest's level; a creature's listed levels; an item's required level (above 0); a place's levels
--           (the prototype's: its hostile creatures' 15th to 85th percentile, WikiPlaceData's level index)
--   armor / dps   the Compendium part's itemNumbers (worked out by the workshop, not seen in Forever)
--   sell    the Items part's sell price      quality / slot / type   the Items part's record (type: a creature's
--           kind from the Compendium part: beast, humanoid ...)
--   class   the classes an item or a quest is limited to (none when every class may: a list of all nine)
--   from    Drop / Vendor / Quest reward / Crafted / Container or gathering / Quest item (the World, Crafts and
--           Compendium parts' packed strings, read in place, and the quests' rewards)
--   role    a creature's flags (quest giver, vendor, flight master, trainer, innkeeper, banker, repairs), who gives a
--           quest, battlemaster (the Compendium part)
--   side    a quest's side (Both when either may take it); a creature's or a faction's side when the data has one
--   rank    elite, rare elite, boss, rare      measured   counted in WoW Forever: has health, has casts
--   drops   the creatures that drop or sell the item named (KoboldDB.drops, KoboldDB.sellers)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local SK = NS.SearchKeys or {}
NS.SearchKeys = SK

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local byte, find, sub, lower, floor = string.byte, string.find, string.sub, string.lower, math.floor

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function kdb() local K = rawget(_G, "KoboldDB") return isTable(K) and K or nil end
local function part(name)
  local K = kdb()
  if not (K and isFn(K.part)) then return nil end
  local ok, p = pcall(K.part, name)
  return ok and isTable(p) and p or nil
end
local function lc(s) return lower(tostring(s or "")) end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

---------------------------------------------------------------------------------------------------------------
-- The keys and their values (the prototype's KEYS, KSYN, QUAL, SLOT, FROM, FLAG, RANKW, SIDEW)
---------------------------------------------------------------------------------------------------------------

SK.KEYS = {
  { k = "kind", label = "Kind", al = { "kind", "k", "is" }, hint = "creature, item, recipe, quest, place, dungeon, raid, battleground, faction, class, race, profession" },
  { k = "zone", label = "Zone", al = { "zone", "z", "in" }, hint = "where it stands, the quest takes place or the item is obtained" },
  { k = "level", label = "Level", al = { "level", "lvl", "l" }, num = true, hint = "a number, a range or a comparison; for items, the level needed" },
  { k = "armor", label = "Armor", al = { "armor", "armour", "ar" }, num = true, hint = "an item's armour" },
  { k = "dps", label = "DPS", al = { "dps" }, num = true, hint = "a weapon's damage per second" },
  { k = "sell", label = "Sells for", al = { "sell", "price" }, num = true, money = true, hint = "what a vendor pays for the item; a bare number is gold" },
  { k = "quality", label = "Quality", al = { "quality", "q", "rarity" }, hint = "poor, common, uncommon, rare, epic" },
  { k = "slot", label = "Slot", al = { "slot", "s" }, hint = "the gear slot it goes in" },
  { k = "type", label = "Type", al = { "type", "t", "sub" }, hint = "cloth, sword, potions; for a recipe, its profession; for a creature, beast, humanoid, undead (where known)" },
  { k = "class", label = "Class", al = { "class", "c", "for" }, hint = "class abilities and class-specific items and quests" },
  { k = "source", label = "From", al = { "from", "source", "src" }, hint = "how an item is got" },
  { k = "role", label = "Role", al = { "role", "r", "does" }, hint = "vendor, trainer, quest giver, flight master, battlemaster" },
  { k = "side", label = "Side", al = { "side", "friendly", "faction" }, hint = "who it is friendly to; for a quest, who can take it" },
  { k = "rank", label = "Rank", al = { "rank", "elite" }, hint = "elite, rare, rare elite, boss" },
  { k = "measured", label = "Measured", al = { "measured", "m", "counted" }, hint = "creatures with health or spell data" },
  { k = "drops", label = "Drops", al = { "drops", "sells", "d", "dropsell" }, drops = true, hint = "creatures and vendors that give this item" },
}
local KBY, KEYOF = {}, {}
for _, K in ipairs(SK.KEYS) do
  KEYOF[K.k] = K
  for _, a in ipairs(K.al) do KBY[a] = K end
end
SK.KBY, SK.KEYOF = KBY, KEYOF

SK.KINDS = { "Creature", "Gear", "Item", "Recipe", "Quest", "Place", "Dungeon", "Raid", "Battleground", "Faction", "Class",
  "Race", "Profession" }
SK.KSYN = { monster = "Creature", monsters = "Creature", mob = "Creature", npc = "Creature", npcs = "Creature",
  creature = "Creature", creatures = "Creature", person = "Creature", item = "Item", items = "Item", gear = "Gear",
  recipe = "Recipe", recipes = "Recipe", pattern = "Recipe", formula = "Recipe", plans = "Recipe", schematic = "Recipe",
  quest = "Quest", quests = "Quest", place = "Place", places = "Place", zone = "Place", zones = "Place", city = "Place",
  dungeon = "Dungeon", dungeons = "Dungeon", instance = "Dungeon", raid = "Raid", raids = "Raid",
  battleground = "Battleground", bg = "Battleground", pvp = "Battleground", faction = "Faction", factions = "Faction",
  reputation = "Faction", rep = "Faction",
  -- the Compendium's own kinds (classes, races, professions have pages since M1-045 / M1-049)
  class = "Class", classes = "Class", race = "Race", races = "Race", profession = "Profession",
  spell = "Spell", spells = "Spell", professions = "Profession", prof = "Profession", profs = "Profession" }
-- The map shares its groups with full results. Its one selector narrows them before the result caps.
-- Items includes recipes. Gear needs a known character slot.
SK.SCOPES = {
  { label = "All types" },
  { label = "Gear", key = "Gear", kinds = { "Gear" } },
  { label = "Items", key = "Item", kinds = { "Item", "Recipe" } },
  { label = "NPCs", key = "NPC", kinds = { "NPC" } },
  { label = "Monsters", key = "Monster", kinds = { "Monster" } },
  { label = "Quests", key = "Quest", kinds = { "Quest" } },
  { label = "Places", key = "Place", kinds = { "Place" } },
  { label = "Dungeons", key = "Dungeon", kinds = { "Dungeon" } },
  { label = "Raids", key = "Raid", kinds = { "Raid" } },
  { label = "Battlegrounds", key = "Battleground", kinds = { "Battleground" } },
  { label = "Factions", key = "Faction", kinds = { "Faction" } },
  { label = "Classes", key = "Class", kinds = { "Class" } },
  { label = "Races", key = "Race", kinds = { "Race" } },
  { label = "Professions", key = "Profession", kinds = { "Profession" } },
  { label = "Spells", key = "Spell", kinds = { "Spell" } },
}
-- The combined creature heading drills into both halves. Keep the menu itself to the specific kinds.
local both = { label = "Creatures", key = "Creature", kinds = { "Creature" } }
function SK.scope(key)
  if key == "Instances" then return { label = "Instances", key = key, kinds = { "Dungeon", "Raid" } } end
  if key == both.key then return both end
  for _, s in ipairs(SK.SCOPES) do if s.key == key then return s end end
end
-- What the menus narrow a search to, in the menus' own words (M1-197: a search that found nothing names them):
-- "Items · Teldrassil · Level 51-60"; "" when nothing narrows it. filters = { zone, level } (the results' menus).
function SK.narrowText(scopeKey, filters)
  local parts = {}
  local s = scopeKey and SK.scope(scopeKey) or nil
  if s then parts[#parts + 1] = s.label end
  if isTable(filters) then
    if filters.zone then parts[#parts + 1] = tostring(filters.zone) end
    if filters.level then parts[#parts + 1] = "Level " .. tostring(filters.level) end
  end
  return table.concat(parts, " \194\183 ")
end

SK.QUAL = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact" }
SK.SLOT = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs",
  [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Trinket", [13] = "One hand", [14] = "Shield",
  [15] = "Ranged", [16] = "Back", [17] = "Two hand", [18] = "Bag", [19] = "Tabard", [20] = "Chest", [21] = "Main hand",
  [22] = "Off hand", [23] = "Held in off hand", [24] = "Ammo", [25] = "Thrown", [26] = "Ranged", [28] = "Relic" }
SK.FROM = { "Drop", "Vendor", "Quest reward", "Crafted", "Container or gathering", "Quest item" }
SK.FLAG = { { 2, "Quest giver" }, { 4, "Vendor" }, { 8, "Flight master" }, { 16, "Trainer" }, { 128, "Innkeeper" },
  { 256, "Banker" }, { 16384, "Repairs" } }
SK.ROLES = { "Quest giver", "Vendor", "Flight master", "Trainer", "Innkeeper", "Banker", "Repairs", "Battlemaster" }
SK.RANK = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }
SK.SIDES = { "Alliance", "Horde", "Both" }
SK.MEASURED = { "Has health", "Has casts" }
SK.CLASS = { [1] = "Warrior", [2] = "Paladin", [3] = "Hunter", [4] = "Rogue", [5] = "Priest", [7] = "Shaman",
  [8] = "Mage", [9] = "Warlock", [11] = "Druid" }
-- creature kinds the client's CreatureType table names (the Compendium part's `kind.type` is one of them)
SK.CREATURE_TYPES = { "Beast", "Critter", "Demon", "Dragonkin", "Elemental", "Giant", "Humanoid", "Mechanical",
  "Not specified", "Totem", "Undead" }
local ZONE_KIND = { [0] = "Place", [1] = "Dungeon", [2] = "Raid", [3] = "Battleground", [4] = "Category" }

-- the item subclass words (WikiItem's copy of the client's ItemSubClass table)
local function subclassName(class, subclass)
  local WI = NS.WikiItem
  local t = isTable(WI) and isTable(WI.SUBCLASS) and WI.SUBCLASS[class] or nil
  return t and t[subclass] or nil
end

-- every value a key can hold (canon and the chip's spelling); zones and types are read once from the data
local valuesOf = {}
local function zoneValues()
  local out, seen = {}, {}
  local K = kdb()
  local keys = K and isFn(K.zones) and select(2, pcall(K.zones)) or nil
  for _, key in ipairs(isTable(keys) and keys or {}) do
    local ok, z = pcall(K.zone, key)
    if ok and isTable(z) and z.kind ~= "category" and type(z.name) == "string" and not seen[z.name]
      and not (NS.WikiPlaceData and NS.WikiPlaceData.hidden and NS.WikiPlaceData.hidden(key)) then
      seen[z.name] = true
      out[#out + 1] = z.name
    end
  end
  table.sort(out)
  return out
end
local function typeValues()
  local out, seen = {}, {}
  local WI = NS.WikiItem
  for _, t in pairs(isTable(WI) and isTable(WI.SUBCLASS) and WI.SUBCLASS or {}) do
    for _, n in pairs(t) do if not seen[n] then seen[n] = true out[#out + 1] = n end end
  end
  for _, n in ipairs(SK.CREATURE_TYPES) do if not seen[n] then seen[n] = true out[#out + 1] = n end end
  table.sort(out)
  return out
end
local function listOf(t)
  local out = {}
  for _, v in pairs(t) do out[#out + 1] = v end
  table.sort(out)
  return out
end
function SK.values(k)
  if k == "kind" and SK.scopeAvailable("Spell") then
    local kinds = {}
    for i, kind in ipairs(SK.KINDS) do kinds[i] = kind end
    kinds[#kinds + 1] = "Spell"
    return kinds
  end
  if valuesOf[k] then return valuesOf[k] end
  local v
  if k == "kind" then v = SK.KINDS
  elseif k == "zone" then v = zoneValues()
  elseif k == "quality" then v = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact" }
  elseif k == "slot" then v = listOf(SK.SLOT)
  elseif k == "type" then v = typeValues()
  elseif k == "class" then v = listOf(SK.CLASS)
  elseif k == "source" then v = SK.FROM
  elseif k == "role" then v = SK.ROLES
  elseif k == "side" then v = SK.SIDES
  elseif k == "rank" then v = { "Elite", "Rare elite", "Boss", "Rare" }
  elseif k == "measured" then v = SK.MEASURED
  else v = {} end
  -- the zone list waits for the data (an empty answer is not kept)
  if #v > 0 then valuesOf[k] = v end
  return v
end
function SK.forget() valuesOf = {} end

-- the prototype's canon(): the value as the data spells it: case-free exact, then a value that starts with it, then
-- one that holds it; else as typed (it then matches nothing, and the chip says so)
function SK.canon(k, v)
  local x = lc(trim(v))
  if x == "" then return v end
  if k == "kind" and SK.KSYN[x] then return SK.KSYN[x] end
  local vals = SK.values(k)
  for _, a in ipairs(vals) do if lc(a) == x then return a end end
  for _, a in ipairs(vals) do if find(lc(a), x, 1, true) == 1 then return a end end
  for _, a in ipairs(vals) do if find(lc(a), x, 1, true) then return a end end
  return trim(v)
end

---------------------------------------------------------------------------------------------------------------
-- Parsing (the prototype's parse(), line for line)
---------------------------------------------------------------------------------------------------------------

-- Only translate whole unquoted phrases. No fuzzy slot or zone guesses.
function SK.gearPhrase(text)
  local first, tail = lc(text):match("^(%a+)%s+(.+)$")
  if not first then return end
  if first == "gear" then
    local match
    for _, zone in ipairs(SK.values("zone")) do
      local name = lc(zone)
      if tail == name or tail == name:gsub("^the ", "") then
        if match then return end
        match = zone
      end
    end
    if match then return 'kind:gear zone:"' .. match .. '"' end
  else
    if tail == "cloak" then tail = "back" end
    for _, quality in ipairs(SK.values("quality")) do
      if lc(quality) == first then
        for _, slot in ipairs(SK.values("slot")) do
          if lc(slot) == tail then return 'kind:gear quality:' .. quality .. ' slot:"' .. slot .. '"' end
        end
      end
    end
  end
end

-- A bare price means gold. A numeric key must be a number.
local function pnum(K, s)
  local n, unit = tostring(s or ""):match("^(%d+%.?%d*)([gscGSC]?)$")
  if not n then n, unit = tostring(s or ""):match("^(%.%d+)([gscGSC]?)$") end
  local x = tonumber(n)
  if not x then return nil end
  unit = lc(unit)
  if K.money then return floor(x * (({ g = 10000, s = 100, c = 1 })[unit ~= "" and unit or "g"]) + 0.5) end
  if unit ~= "" then return nil end
  return x
end
SK.pnum = pnum

function SK.parse(str)
  str = tostring(str or "")
  local out, rest = {}, {}
  local i, n = 1, #str
  local function skip() while i <= n and find(sub(str, i, i), "^%s") do i = i + 1 end end
  -- one value: "quoted words" or a bare word up to a space or a comma
  local function word()
    local c = sub(str, i, i)
    if c == '"' or c == "'" then
      local j = find(str, c, i + 1, true) or (n + 1)
      local w = sub(str, i + 1, j - 1)
      i = math.min(n + 1, j + 1)
      return w
    end
    local a, b = find(str, "^[^%s,]*", i)
    local w = sub(str, a, b)
    i = b + 1
    return w
  end
  while true do
    skip()
    if i > n then break end
    local start, before = i, #out
    local neg, name, stop = str:match("^(%-?)([%w_]+)()", i)
    local K = name and KBY[lc(name)] or nil
    local op
    if K then
      local rest3 = sub(str, stop, stop + 1)
      if sub(rest3, 1, 2) == ">=" or sub(rest3, 1, 2) == "<=" then op = sub(rest3, 1, 2)
      elseif sub(rest3, 1, 1) == ":" or sub(rest3, 1, 1) == "=" then op = sub(rest3, 1, 1) end
      if not op then K = nil end
    end
    if K then
      i = stop + #op
      local isNeg = neg == "-"
      if K.num then
        local a, b = find(str, "^%S*", i)
        local val = sub(str, a, b)
        i = b + 1
        local r1, r2 = val:match("^([%d%.]+[gscGSC]?)%s*%-%s*([%d%.]+[gscGSC]?)$")
        local g1, g2 = val:match("^([<>]?=?)([%d%.]+[gscGSC]?)$")
        if r1 then
          local x, y = pnum(K, r1), pnum(K, r2)
          if x and y then out[#out + 1] = { k = K.k, neg = isNeg, num = true, op = "-", a = math.min(x, y), b = math.max(x, y) } end
        elseif g2 and (g1 == "" or g1 == ">=" or g1 == "<=") then
          local x = pnum(K, g2)
          local o2 = op == ":" and (g1 ~= "" and g1 or "=") or op
          if x then out[#out + 1] = { k = K.k, neg = isNeg, num = true, op = o2, a = x, b = 0 } end
        end
      else
        local vs = { word() }
        while sub(str, i, i) == "," do i = i + 1 vs[#vs + 1] = word() end
        local kept = {}
        for _, v in ipairs(vs) do
          if v ~= "" then kept[#kept + 1] = K.drops and trim(v) or SK.canon(K.k, v) end
        end
        if #kept > 0 then out[#out + 1] = { k = K.k, neg = isNeg, v = kept } end
      end
    elseif sub(str, i, i) == '"' then
      local q = word()
      if q ~= "" then out[#out + 1] = { k = "name", v = { q } } end
    else
      local a, b = find(str, "^%S+", i)
      rest[#rest + 1] = sub(str, a, b)
      i = b + 1
    end
    if #out > before then out[#out].first, out[#out].last = start, i - 1 end
  end
  return { toks = out, text = table.concat(rest, " ") }
end

-- does the text hold a key at all (cheap: the search keeps its old path for plain words)
function SK.hasKey(str)
  str = tostring(str or "")
  for name in str:gmatch("([%w_]+)[:<>=]") do
    if KBY[lc(name)] then return true end
  end
  return find(str, '"', 1, true) ~= nil
end

---------------------------------------------------------------------------------------------------------------
-- How a chip reads (the prototype's chipText)
---------------------------------------------------------------------------------------------------------------

local function moneyText(c)
  local W = NS.Wiki
  if isTable(W) and isFn(W.money) then return W.money(c) end
  return tostring(c) .. "c"
end
local function numText(k, x)
  if k == "sell" then return moneyText(x) end
  if k == "dps" then return tostring(floor(x * 10 + 0.5) / 10) end
  local W = NS.Wiki
  if isTable(W) and isFn(W.num) then return W.num(x) end
  return tostring(x)
end
function SK.chipText(t)
  if not isTable(t) then return "", "" end
  if t.k == "name" then return "Name", (t.neg and "does not have " or "has ") .. "\"" .. tostring(t.v[1]) .. "\"" end
  local K = KEYOF[t.k]
  if not K then return tostring(t.k), "" end
  if K.num then
    local a, b = numText(t.k, t.a), numText(t.k, t.b or 0)
    local words = t.op == ">=" and (a .. " or more") or t.op == "<=" and (a .. " or less") or t.op == "-" and (a .. " to " .. b) or a
    return K.label, (t.neg and "not " or "") .. words
  end
  return K.label, (t.neg and "is not " or "") .. table.concat(t.v, " or ")
end

---------------------------------------------------------------------------------------------------------------
-- The facts of one entry, read from the packed records into reused buffers
---------------------------------------------------------------------------------------------------------------

local B_TILDE, B_LBRACK, B_LBRACE, B_COMMA, B_QUOTE = byte("~"), byte("["), byte("{"), byte(","), byte("'")
local B_RBRACK, B_RBRACE = byte("]"), byte("}")
-- past one nested value "[...]" / "{...}" starting at pos (texts inside skipped by their length) -> the position after
-- it, or nil when the record is broken
local function skipNested(s, pos)
  local depth = 0
  while true do
    local c = byte(s, pos)
    if c == nil then return nil end
    if c == B_LBRACK or c == B_LBRACE then
      depth = depth + 1
      pos = pos + 1
    elseif c == B_RBRACK or c == B_RBRACE then
      depth = depth - 1
      pos = pos + 1
      if depth == 0 then return pos end
    else
      local a, b = find(s, "^[%-%d%.eE+]+", pos)
      if a and byte(s, b + 1) == B_QUOTE then
        pos = b + 2 + (tonumber(sub(s, a, b)) or 0)
      elseif a then
        pos = b + 1
      else
        pos = pos + 1                           -- "~", ",", ":"
      end
    end
  end
end
-- the first `upto` top-level fields of "[a,b,...]" into buf (numbers as numbers; a text as true unless keepText);
-- a nested value (a list, a map) is skipped and left nil; when `nest` is given, nest[j] = where field j's nested
-- value starts (SK.listAt reads a list of numbers from there). -> how many fields were read
local function readFields(s, upto, buf, keepText, nest)
  for j = 1, upto do buf[j] = nil end
  if nest then for j = 1, upto do nest[j] = nil end end
  if type(s) ~= "string" or byte(s, 1) ~= B_LBRACK then return 0 end
  local pos, got = 2, 0
  for j = 1, upto do
    local c = byte(s, pos)
    if c == B_TILDE then
      pos = pos + 1
    elseif c == nil then
      return got
    elseif c == B_LBRACK or c == B_LBRACE then
      if nest then nest[j] = pos end
      pos = skipNested(s, pos)
      if not pos then return got end
    else
      local a, b = find(s, "^[%-%d%.eE+]+", pos)
      if not a then return got end
      if byte(s, b + 1) == B_QUOTE then
        local len = tonumber(sub(s, a, b)) or 0
        buf[j] = keepText and sub(s, b + 2, b + 1 + len) or true
        pos = b + 2 + len
      else
        buf[j] = tonumber(sub(s, a, b))
        pos = b + 1
      end
    end
    got = j
    if byte(s, pos) ~= B_COMMA then return got end
    pos = pos + 1
  end
  return got
end
SK.readFields = readFields

-- the numbers of a flat list "[8,9]" starting at pos into out (reused) -> how many
local function listAt(s, pos, out)
  for j = #out, 1, -1 do out[j] = nil end
  if type(s) ~= "string" or not pos or byte(s, pos) ~= B_LBRACK then return 0 end
  local n = 0
  pos = pos + 1
  while true do
    local a, b = find(s, "^[%-%d%.]+", pos)
    if not a then return n end
    n = n + 1
    out[n] = tonumber(sub(s, a, b))
    pos = b + 1
    if byte(s, pos) ~= B_COMMA then return n end
    pos = pos + 1
  end
end
SK.listAt = listAt

local function rawOf(section, name)
  local K = kdb()
  local r = K and isTable(K.raw) and K.raw[section] or nil
  r = isTable(r) and r[name] or nil
  return isTable(r) and r or nil
end
local function fieldIndex(section, tbl, fname)
  local f = rawOf(section, "fields")
  f = isTable(f) and f[tbl] or nil
  if not isTable(f) then return nil end
  for i, n in ipairs(f) do if n == fname then return i end end
  return nil
end

-- the current entry and what has been read of it (one table, reused; reset per entry)
local E = { buf = {}, nest = {}, ids = {}, zones = {}, list = {} }
local IDX = nil            -- the Items part's field places, read once per data (SK.forget resets)
local function itemIdx()
  if IDX and IDX.at == rawOf("items", "item") then return IDX end
  IDX = { at = rawOf("items", "item") }
  for _, f in ipairs({ "quality", "class", "subclass", "slot", "required_level", "sell", "classes" }) do
    IDX[f] = fieldIndex("items", "item", f)
  end
  local m = 0
  for _, v in pairs(IDX) do if type(v) == "number" and v > m then m = v end end
  IDX.max = m
  return IDX
end

-- The quest index still supplies item names without the optional equipment records.
-- Check at menu time so a part registered after the window opened is picked up.
function SK.scopeAvailable(key)
  if key == "Class" or key == "Race" or key == "Faction" or key == "Profession"
      or key == "Dungeon" or key == "Raid" or key == "Battleground" then
    local S = NS.SearchView
    return S and S.hasType and S.hasType(key) or false
  end
  if key == "Spell" then
    local cd = NS.WikiClassData
    local headers = cd and cd.abilityHeaders and cd.abilityHeaders()
    if headers then
      for id in headers do if cd.ability(id) then return true end end
    end
    return false
  end
  if key ~= "Gear" then return true end
  local items = part("Items") and itemIdx()
  return items and items.at and items.slot ~= nil or false
end

-- the packed tables the From key reads (looked up once per data: a part loaded or rebuilt is seen by identity)
local SRC = { drops = {} }
local function sourceTables()
  local d1, d2 = rawOf("world", "drops"), rawOf("world", "dropsShared")
  local sl, ro = rawOf("crafts", "sellers"), rawOf("compendium", "recipesOf")
  if SRC.at1 ~= d1 or SRC.at2 ~= d2 or SRC.sl ~= sl or SRC.roRaw ~= ro then
    SRC.at1, SRC.at2, SRC.sl, SRC.roRaw = d1, d2, sl, ro
    SRC.drops[1], SRC.drops[2], SRC.sellers = d1, d2, sl
    -- the part's recipesOf answers only while its lists match the installed parts (C.listsCurrent)
    local C = part("Compendium")
    local cur = true
    if C and isFn(C.listsCurrent) then
      local okL, v = pcall(C.listsCurrent)
      cur = okL and v == true
    end
    SRC.recipesOf = cur and ro or nil
  end
  return SRC
end

local function begin(kind, id, rk, ctx)
  E.kind, E.id, E.rk, E.ctx = kind, id, rk, ctx
  E.item, E.npc, E.quest, E.zone, E.ckind = nil, nil, nil, nil, nil
  E.localWays, E.preferred = nil, nil
end

local function itemHead()
  if E.item ~= nil then return E.item or nil end
  local t = rawOf("items", "item")
  local s = t and t[E.id] or nil
  local I = itemIdx()
  if type(s) ~= "string" or not I.max or I.max == 0 then E.item = false return nil end
  local buf, nest = E.buf, E.nest
  readFields(s, I.max, buf, false, nest)
  local h = E.ih or {}
  E.ih = h
  h.quality, h.class, h.subclass = I.quality and buf[I.quality], I.class and buf[I.class], I.subclass and buf[I.subclass]
  h.slot, h.req, h.sell = I.slot and buf[I.slot], I.required_level and buf[I.required_level], I.sell and buf[I.sell]
  -- the classes the item is limited to: a list of class ids ("[8]"), read when the class key asks (h.s, h.cpos)
  h.s, h.cpos = s, I.classes and nest[I.classes] or nil
  E.item = h
  return h
end

-- a creature's packed record (the Quests part): name, title, minLevel, maxLevel, rank, side, flags
local function npcString(id)
  local t = rawOf("quests", "npcs")
  local s = t and t[id] or nil
  if not s then
    local h = rawOf("quests", "npcsH")
    s = h and h[id] or nil
  end
  return s
end
local function npcHead()
  if E.npc ~= nil then return E.npc or nil end
  local s = npcString(E.id)
  local h = E.nh or {}
  E.nh = h
  if type(s) ~= "string" then
    -- a creature only the Compendium part names (no levels here): its levels from the part's kind record
    local kt = rawOf("compendium", "kind")
    local ks = kt and kt[E.id] or nil
    local lo = fieldIndex("compendium", "kind", "lv_lo")
    local hi = fieldIndex("compendium", "kind", "lv_hi")
    if type(ks) == "string" and lo and hi then
      readFields(ks, math.max(lo, hi), E.buf)
      h.lo, h.hi = tonumber(E.buf[lo]), tonumber(E.buf[hi])
    else
      h.lo, h.hi = nil, nil
    end
    h.rank, h.side, h.flags, h.s = nil, nil, nil, nil
    E.npc = h
    return h
  end
  local buf = E.buf
  readFields(s, 7, buf, true)
  h.lo, h.hi, h.rank = tonumber(buf[3]), tonumber(buf[4]), tonumber(buf[5])
  h.side = type(buf[6]) == "string" and buf[6] or nil
  h.flags = tonumber(buf[7])
  h.s = s
  E.npc = h
  return h
end

local function questRec()
  if E.quest ~= nil then return E.quest or nil end
  local D = NS.DB
  local q = isTable(D) and isFn(D.quest) and D.quest(E.id, E.ctx and E.ctx.side) or nil
  E.quest = isTable(q) and q or false
  return E.quest or nil
end

local function zoneRec()
  if E.zone ~= nil then return E.zone or nil end
  local D = NS.DB
  local z = isTable(D) and isFn(D.zone) and D.zone(E.id) or nil
  if not isTable(z) then
    local K = kdb()
    local ok, r = false, nil
    if K and isFn(K.zone) then ok, r = pcall(K.zone, E.id) end
    z = ok and isTable(r) and r or nil
  end
  E.zone = z or false
  return z
end

-- the Compendium part's packed `kind` record of a creature: type (field 1), battlemaster
local function creatureKindField(fname)
  local kt = rawOf("compendium", "kind")
  local ks = kt and kt[E.id] or nil
  local i = fieldIndex("compendium", "kind", fname)
  if type(ks) ~= "string" or not i then return nil end
  readFields(ks, i, E.buf, true)
  return E.buf[i]
end

function SK.kindName(kind, id, rk)
  if kind == 1 then return "Quest" end
  if kind == 2 then return "Creature" end
  if kind == 3 then
    begin(3, id, rk, E.ctx)
    local h = itemHead()
    return (h and h.class == 9) and "Recipe" or "Item"
  end
  if kind == 4 then return ZONE_KIND[tonumber(rk) or 0] or "Place" end
  if kind == 5 then return "Faction" end
  if kind == 6 then return "Class" end
  if kind == 7 then return "Race" end
  if kind == 8 then return "Profession" end
  if kind == 11 then return "Spell" end
  return nil
end

-- the side words: A -> Alliance, H -> Horde, AH / B / both -> Both
local function sideWord(s)
  if s == nil then return nil end
  if s == "A" or s == 1 or s == "Alliance" then return "Alliance" end
  if s == "H" or s == 2 or s == "Horde" then return "Horde" end
  if s == "AH" or s == "HA" or s == "B" or s == "both" or s == 3 then return "Both" end
  return nil
end
SK.sideWord = sideWord

---------------------------------------------------------------------------------------------------------------
-- Compiling and testing
---------------------------------------------------------------------------------------------------------------

-- zone values -> map numbers and zone keys (a quest's zone and a creature's spawns are map numbers)
local function zoneSets(values)
  local nums, keys, names = {}, {}, {}
  local K = kdb()
  local allKeys = K and isFn(K.zones) and select(2, pcall(K.zones)) or nil
  local want = {}
  for _, v in ipairs(values) do want[lc(v)] = true names[v] = true end
  for _, key in ipairs(isTable(allKeys) and allKeys or {}) do
    local ok, z = pcall(K.zone, key)
    if ok and isTable(z) and type(z.name) == "string" and want[lc(z.name)] then
      keys[key] = true
      if tonumber(z.map) then nums[tonumber(z.map)] = true end
      local m = type(key) == "string" and tonumber(key:match("^m(%d+)$")) or nil
      if m then nums[m] = true end
    end
  end
  return nums, keys
end

-- the item named after drops: -> the set of creatures that drop or sell it (kill, skin, pick; vendors)
local function dropSet(values, ctx)
  local set, items = {}, {}
  local find1 = ctx and ctx.itemByName
  for _, v in ipairs(values) do
    local id = tonumber(v) or (isFn(find1) and find1(v)) or nil
    if id then
      items[#items + 1] = id
      local K = kdb()
      if K and isFn(K.drops) then
        local ok, l = pcall(K.drops, id)
        for _, r in ipairs(ok and isTable(l) and l or {}) do
          if isTable(r) and (r.how == "kill" or r.how == "skin" or r.how == "pick") and tonumber(r.id) then set[tonumber(r.id)] = true end
        end
      end
      if K and isFn(K.sellers) then
        local ok, l = pcall(K.sellers, id)
        for _, r in ipairs(ok and isTable(l) and l or {}) do
          if isTable(r) and tonumber(r.npc) then set[tonumber(r.npc)] = true end
        end
      end
    end
  end
  return set, items
end

-- which kinds a token can ever match (a test that cannot pass for a kind skips it: cheap rejects first)
local ONLY = { armor = { [3] = true }, dps = { [3] = true }, sell = { [3] = true }, quality = { [3] = true },
  slot = { [3] = true }, source = { [3] = true }, rank = { [2] = true }, measured = { [2] = true }, role = { [2] = true },
  drops = { [2] = true }, type = { [2] = true, [3] = true }, class = { [1] = true, [3] = true, [11] = true },
  zone = { [1] = true, [2] = true, [3] = true, [4] = true }, level = { [1] = true, [2] = true, [3] = true, [4] = true, [11] = true },
  side = { [1] = true, [2] = true, [5] = true } }
SK.ONLY = ONLY

function SK.compile(toks, ctx)
  if not isTable(toks) or #toks == 0 then return nil end
  local F = { toks = {}, ctx = ctx or {}, sig = {} }
  local fold = (ctx and ctx.fold) or lc
  for i, t in ipairs(toks) do
    local p = { k = t.k, neg = t.neg == true }
    if t.k == "name" then
      p.w = fold(t.v[1] or "")
    elseif t.num then
      p.num, p.op, p.a, p.b = true, t.op, t.a, t.b
      if t.k == "level" then F.levels = true end
    elseif t.k == "drops" then
      p.set, p.items = dropSet(t.v, ctx)
    else
      p.o = {}
      for _, v in ipairs(t.v) do p.o[v] = true end
      if t.k == "zone" then
        p.nums, p.keys = zoneSets(t.v)
        F.zones = true
      end
      if t.k == "kind" then
        p.kinds = {}
        for _, v in ipairs(t.v) do
          if v == "Quest" then p.kinds[1] = true
          elseif v == "Creature" or v == "NPC" or v == "Monster" then p.kinds[2] = true
          elseif v == "Item" or v == "Recipe" or v == "Gear" then p.kinds[3] = true
          elseif v == "Place" or v == "Dungeon" or v == "Raid" or v == "Battleground" then p.kinds[4] = true
          elseif v == "Faction" then p.kinds[5] = true
          elseif v == "Class" then p.kinds[6] = true
          elseif v == "Race" then p.kinds[7] = true
          elseif v == "Profession" then p.kinds[8] = true
          elseif v == "Spell" then p.kinds[11] = true end
        end
      end
    end
    F.toks[i] = p
    local label, words = SK.chipText(t)
    F.sig[i] = label .. "=" .. words
  end
  -- the cheapest first: kind, then one-value keys, then the ones that read records (drops, measured, from)
  local cost = { kind = 0, name = 1, rank = 2, level = 2, side = 2, quality = 2, slot = 2, sell = 2, type = 3, class = 3,
    zone = 3, role = 3, armor = 4, dps = 4, measured = 5, source = 6, drops = 1 }
  local ordered = {}
  for i, p in ipairs(F.toks) do ordered[i] = { p = p, c = cost[p.k] or 5, i = i } end
  table.sort(ordered, function(a, b) if a.c ~= b.c then return a.c < b.c end return a.i < b.i end)
  for i, x in ipairs(ordered) do F.toks[i] = x.p end
  -- Intersect positive bounds first. Two ranks (or two ends of a
  -- creature range) must not each satisfy half of a single request.
  if F.levels then
    local lo, hi = 0, math.huge
    for _, p in ipairs(F.toks) do
      if p.k == "level" and not p.neg then
        if p.op ~= "<=" then lo = math.max(lo, p.a) end
        if p.op ~= ">=" then hi = math.min(hi, p.op == "-" and p.b or p.a) end
      end
    end
    for _, p in ipairs(F.toks) do
      if p.k == "level" and not p.neg then p.op, p.a, p.b = "-", lo, hi end
    end
  end
  if F.zones then
    for _, p in ipairs(F.toks) do
      if p.k == "kind" and not p.neg and not p.kinds[3] then F.zones = false end
    end
    if F.zones then
      F.ctx.acquired = {}
      for _, p in ipairs(F.toks) do
        if p.k == "zone" and not p.neg then
          if not F.keys then
            F.keys = {}
            for key in pairs(p.keys) do F.keys[key] = true end
          else
            for key in pairs(F.keys) do if not p.keys[key] then F.keys[key] = nil end end
          end
        end
      end
      -- Keep each clause intact. A positive zone scopes every source
      -- alternative and exclusion to actual ways of getting the item.
      if F.keys then
        local positive
        for _, p in ipairs(F.toks) do
          if p.k == "source" then
            F.sources = F.sources or {}
            for kind in pairs(p.o) do F.sources[kind] = true end
            if not p.neg then positive = true end
          end
        end
        -- Exclusions on their own still need a local acquisition to show.
        if F.sources and not positive then
          for _, kind in ipairs(SK.FROM) do F.sources[kind] = true end
        end
      end
    end
  end
  F.sig = table.concat(F.sig, "\1")
  return F
end

local function inList(o, a) for j = 1, #a do if o[a[j]] then return true end end return false end

local function numMatch(p, lo, hi)
  if lo == nil then return false end
  if hi == nil then hi = lo end
  local a, b = p.a, p.b
  if p.op == ">=" then return hi >= a end
  if p.op == "<=" then return lo <= a end
  if p.op == "-" then return a <= b and hi >= a and lo <= b end
  return lo <= a and hi >= a
end

-- the values of one key for the current entry, into E.list (reused) -> the list
local function valuesFor(k)
  local L = E.list
  for j = #L, 1, -1 do L[j] = nil end
  local kind = E.kind
  if k == "quality" or k == "slot" or (k == "type" and kind == 3) or (k == "class" and kind == 3) then
    local h = itemHead()
    if not h then return L end
    if k == "quality" then L[1] = SK.QUAL[h.quality or -1]
    elseif k == "slot" then L[1] = SK.SLOT[h.slot or -1]
    elseif k == "type" then
      local n = subclassName(h.class, h.subclass)
      if n and n ~= "NewItem" then L[1] = n end
    elseif h.cpos then
      -- the Items part's class list (the prototype's cls(): every class id it names)
      local ids = E.ids
      for j = 1, listAt(h.s, h.cpos, ids) do
        local nm = SK.CLASS[ids[j]]
        if nm then L[#L + 1] = nm end
      end
    end
  elseif k == "type" and kind == 2 then
    local t = creatureKindField("type")
    if type(t) == "string" then L[1] = t end
  elseif k == "class" and kind == 11 then
    L[1] = SK.CLASS[E.rk]
  elseif k == "class" and kind == 1 then
    -- a quest's classes: DB.lua gives a set ({ [9] = true }); a list or a Questie bit mask read too
    local q = questRec()
    local cs = q and q.classes
    if type(cs) == "number" and cs > 0 then
      for cid, name in pairs(SK.CLASS) do
        local R = NS.Rules and NS.Rules.CLASSES and NS.Rules.CLASSES[cid]
        if R and floor(cs / R.bit) % 2 == 1 then L[#L + 1] = name end
      end
    elseif isTable(cs) then
      for a, b in pairs(cs) do
        local cid = (b == true) and a or b
        local nm = SK.CLASS[tonumber(cid) or -1]
        if nm then L[#L + 1] = nm end
      end
    end
  elseif k == "side" then
    if kind == 1 then
      local q = questRec()
      L[1] = q and (sideWord(q.side) or "Both") or nil
    elseif kind == 2 then
      local h = npcHead()
      L[1] = h and sideWord(h.side) or nil
    elseif kind == 5 then
      local C = part("Compendium")
      local ok, f = false, nil
      if C and isFn(C.faction) then ok, f = pcall(C.faction, E.id) end
      L[1] = ok and isTable(f) and sideWord(f.side) or nil
    end
  elseif k == "rank" then
    local h = npcHead()
    L[1] = h and SK.RANK[h.rank or -1] or nil
  elseif k == "role" then
    local h = npcHead()
    local fl = h and h.flags or 0
    for _, f in ipairs(SK.FLAG) do if floor(fl / f[1]) % 2 == 1 then L[#L + 1] = f[2] end end
    local roles = E.ctx and E.ctx.npcRoles and E.ctx.npcRoles[E.id]
    if isTable(roles) and isTable(roles.starts) and #roles.starts > 0 then
      local has = false
      for _, v in ipairs(L) do if v == "Quest giver" then has = true end end
      if not has then L[#L + 1] = "Quest giver" end
    end
    local bm = creatureKindField("battlemaster")
    if bm and bm ~= 0 then L[#L + 1] = "Battlemaster" end
  elseif k == "measured" then
    local C = part("Compendium")
    if C then
      -- "Has health": a recorded fight that measured the health (the prototype's export, measured bit 1: a combat
      -- row with a health value; a fight with melee numbers only is not one)
      local ok, c = pcall(C.combat, E.id)
      local hp = false
      for _, r in ipairs(ok and isTable(c) and c or {}) do
        local h = isTable(r) and r.health
        if (type(h) == "number" and h > 0) or (isTable(h) and #h > 0 and (tonumber(h[1]) or 0) > 0) then hp = true break end
      end
      if hp then L[#L + 1] = "Has health" end
      local ok2, s = pcall(C.casts, E.id)
      if ok2 and isTable(s) and #s > 0 then L[#L + 1] = "Has casts" end
    end
  elseif k == "source" then
    -- read off the packed strings, nothing decoded (review M1-050: decoding every drop list made 26 MB of garbage
    -- and an 11 ms step): the same answers as KoboldDB.drops / sellers and the part's recipesOf
    local S = sourceTables()
    local id = E.id
    local drop, other = false, false
    for j = 1, 2 do
      local s = S.drops[j] and S.drops[j][id]
      if type(s) == "string" then
        -- a line is "<how><id>..."; how k = a kill, anything else (a container, an object, skinning, a pocket,
        -- fishing, a spell) is "Container or gathering"
        if find(s, "^k%d") or find(s, ",k%d") then drop = true end
        if find(s, "^[^k]") or find(s, ",[^k]") then other = true end
      end
    end
    if drop then L[#L + 1] = "Drop" end
    if other then L[#L + 1] = "Container or gathering" end
    local sl = S.sellers and S.sellers[id]
    if type(sl) == "string" and find(sl, "^%[%[") then L[#L + 1] = "Vendor" end
    local rw = E.ctx and E.ctx.reward and E.ctx.reward[id]
    if isTable(rw) and #rw > 0 then L[#L + 1] = "Quest reward" end
    local ro = S.recipesOf and S.recipesOf[id]
    if type(ro) == "string" and find(ro, "^%[%[[%-%d]") then L[#L + 1] = "Crafted" end
    local h = itemHead()
    if h and h.class == 12 then L[#L + 1] = "Quest item" end
  end
  -- every class named (the Items part lists all nine for an item anyone may use): no limit, as the prototype's
  -- export leaves such a list out
  if k == "class" and #L >= 9 then
    for j = #L, 1, -1 do L[j] = nil end
  end
  return L
end

-- zone: does the entry stand in one of the token's zones?
local function zoneMatch(p)
  local kind = E.kind
  if kind == 1 then
    local q = questRec()
    if not q then return false end
    if q.zone ~= nil and p.nums[tonumber(q.zone) or -1] then return true end
    return q.home ~= nil and p.keys[q.home] == true
  elseif kind == 2 then
    local h = npcHead()
    local s = h and h.s
    if type(s) == "string" then
      for m in s:gmatch("(%d+):%[") do if p.nums[tonumber(m)] then return true end end
      return false
    end
    local C = part("Compendium")
    if C and isFn(C.creature) then
      local ok, c = pcall(C.creature, E.id)
      return ok and isTable(c) and p.nums[tonumber(c.map) or -1] == true or false
    end
    return false
  elseif kind == 3 then
    if not p.lookup then return false end
    local source, ways = p.lookup(E.id)
    if source and not p.neg then E.ctx.acquired[E.id], E.localWays = source, ways end
    return source ~= nil
  elseif kind == 4 then
    if p.keys[E.id] then return true end
    local z = zoneRec()
    local ent = z and isTable(z.entrance) and tonumber(z.entrance.map) or nil
    return ent ~= nil and p.nums[ent] == true
  end
  return false
end

local function levelOf()
  local kind = E.kind
  if kind == 1 then
    local q = questRec()
    local lv = q and tonumber(q.level)
    return lv, lv
  elseif kind == 2 then
    local h = npcHead()
    if h and h.lo then return h.lo, h.hi or h.lo end
    return nil
  elseif kind == 3 then
    local h = itemHead()
    local r = h and tonumber(h.req)
    if r and r > 0 then return r, r end
    return nil
  elseif kind == 4 then
    -- the prototype's zone levels (export_db.py, core.zones levelLow / levelHigh): the 15th to 85th percentile of the
    -- minimum levels of the zone's hostile creatures, five at least, none for a city; no quest fallback. Read from
    -- WikiPlaceData's level index (SK.prepare builds it first); a zone it gives no range has no level
    local PD = NS.WikiPlaceData
    if isTable(PD) and isFn(PD.levelIndex) then
      local okI, LI = pcall(PD.levelIndex)
      if okI and isTable(LI) and (LI.ready or LI.creatures) then
        local z = zoneRec()
        if z and isTable(PD.CITIES) and PD.CITIES[z.name] then return nil end
        local l = LI.byMap and LI.byMap[tonumber(sub(tostring(E.id), 2)) or -1]
        local n = l and #l or 0
        if n < 5 then return nil end
        return l[floor(n * 0.15) + 1], l[math.min(n, floor(n * 0.85) + 1)]
      end
    end
    local M = NS.Model
    if isTable(M) and isFn(M.levelRange) then
      local ok, a, b = pcall(M.levelRange, E.id, E.ctx and E.ctx.side)
      if ok and tonumber(a) then return tonumber(a), tonumber(b) or tonumber(a) end
    end
  end
  return nil
end

local function itemNumbers()
  local C = part("Compendium")
  if not (C and isFn(C.itemNumbers)) then return nil end
  local ok, r = pcall(C.itemNumbers, E.id)
  return ok and isTable(r) and r or nil
end

local function isGear()
  local h = part("Items") and itemHead()
  local slot = h and h.slot
  return slot ~= nil and SK.SLOT[slot] ~= nil and slot ~= 18 and slot ~= 24 -- bags and ammo
end

-- Use the same side and reaction as the Monsters tab. People of the other side,
-- display mounts and unclassified creatures stay accessible through NPCs.
local function isMonster()
  local PD = NS.WikiPlaceData
  local r = PD and isFn(PD.rowFor) and PD.rowFor(E.id)
  if r and isFn(PD.standing) then
    return not r.critter and PD.standing(r, E.ctx.side) == "foe"
  end
  -- Without the optional Compendium only a known creature record can establish hostility.
  local h = npcHead()
  return h and h.s and not h.side
end

local function testOne(p, f)
  local kind = E.kind
  local m
  if p.k == "name" then
    m = type(f) == "string" and find(f, p.w, 1, true) ~= nil
  elseif p.k == "kind" then
    m = p.kinds[kind] == true
    if m and kind == 2 and not p.o.Creature then
      m = p.o[isMonster() and "Monster" or "NPC"] == true
    elseif m and (kind == 3 or kind == 4) then
      m = (kind == 3 and p.o.Gear and isGear()) or p.o[SK.kindName(kind, E.id, E.rk)] == true
    end
  elseif ONLY[p.k] and not ONLY[p.k][kind] then
    m = false
  elseif p.num then
    if p.k == "level" and kind == 11 then
      local a = NS.WikiClassData.ability(E.id)
      m = false
      for _, member in ipairs(a and a.members or {}) do
        local lv = member.level
        if lv and lv > 0 and numMatch(p, lv, lv) then m = true break end
      end
    elseif p.k == "level" then
      local lo, hi = levelOf()
      m = lo ~= nil and lo > 0 and numMatch(p, lo, hi)
    elseif p.k == "sell" then
      local h = itemHead()
      local s = h and tonumber(h.sell)
      m = s ~= nil and s > 0 and numMatch(p, s, s)
    else
      local r = itemNumbers()
      local v = r and tonumber(p.k == "armor" and r.armor or r.dps)
      m = v ~= nil and v > 0 and numMatch(p, v, v)
    end
  elseif p.k == "drops" then
    m = p.set[E.id] == true
  elseif p.k == "zone" then
    m = zoneMatch(p)
  elseif p.k == "source" and E.localWays then
    -- Repeated clauses may match different local ways. Choose a stable
    -- example from a positive clause regardless of the order typed.
    m = false
    for i, kind in ipairs(SK.FROM) do
      if p.o[kind] and E.localWays[kind] then
        m = true
        if not p.neg and (not E.preferred or i < E.preferred) then
          E.ctx.acquired[E.id], E.preferred = E.localWays[kind], i
        end
        break
      end
    end
  else
    m = inList(p.o, valuesFor(p.k))
  end
  if p.neg then return not m end
  return m
end

-- Before the first entry is tested: a Level key needs the places' level index (WikiPlaceData, built in slices). One
-- slice after another until `late()` says the step's time is up. -> true when nothing is left to prepare
function SK.prepare(F, late)
  if not isTable(F) then return true end
  if F.zones and NS.GearSources then
    for _, p in ipairs(F.toks) do
      if p.k == "zone" and not p.ready then
        if not p.step then
          p.step, p.lookup = NS.GearSources.searchZone(p.neg and p.keys or F.keys, F.ctx, not p.neg and F.sources)
        end
        if not p.step(late) then return false end
        p.ready, p.step = true, nil
      end
    end
  end
  if not F.levels then return true end
  local PD = NS.WikiPlaceData
  if not (isTable(PD) and isFn(PD.levelIndex)) then return true end
  local okI, LI = pcall(PD.levelIndex)
  if not (okI and isTable(LI)) then return true end
  while not (LI.ready or LI.creatures) do
    local okS, more = pcall(LI.step)
    if not okS or not more then break end
    if isFn(late) and late() then return LI.ready or LI.creatures or false end
  end
  return true
end

-- -> true when the entry passes every token
function SK.test(F, kind, id, rk, f)
  if not F then return true end
  begin(kind, id, rk, F.ctx)
  local toks = F.toks
  for j = 1, #toks do
    if not testOne(toks[j], f) then return false end
  end
  return true
end

return SK
