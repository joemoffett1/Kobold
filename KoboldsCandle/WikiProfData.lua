-- Kobold's Candle: the facts behind the Compendium's profession pages (ticket M1-045, notes/wiki-prof.md). LOGIC ONLY:
-- no game call, no frame. NS.WikiData has no profession facts, so this file reads the Kobold DB parts itself, through
-- their raw tables and readers (KoboldDB_Crafts: recipes, recipe items, trainers and what they teach; KoboldDB_Items:
-- names, qualities, prices; KoboldDB_Quests: who a trainer is and where they stand, a node's name;
-- KoboldDB_Compendium: the gathering nodes, the skill a node needs, what skinning and fishing give). Each value keeps
-- its source mark: "~" the original game's, not seen in WoW Forever; "F" seen in WoW Forever; "C" counted there; "G"
-- the game's own window or tables; "K" worked out by Kobold DB.
--
--   WikiProfData.PROFS                  the twelve professions in the prototype's order: { id, kind ("primary" |
--                                       "secondary"), src ("node" | "creature" | "water" | nil: a crafting one),
--                                       node ("herb" | "ore") }
--   WikiProfData.prof(id) -> one of PROFS | nil;  WikiProfData.name(id) -> its English name (KoboldDB.skillName)
--   WikiProfData.data() -> D            the one state every profession page reads, filled in slices:
--     D.ready, D.progress (0..1), D.missing = { crafts = true, compendium = true } (a part not installed)
--     D.of[id] = { recipes = { rows }, trainers = { rows }, sources = { rows } | nil (no part to read them from) }
--       recipe  { spell, name, item, madeMin, madeMax, enchant, yellow, grey, minRank, mats = { { item, count } },
--                 ri = { recipe item ids } | nil, riRank, trainers (how many teach it), tSkill (the skill a trainer
--                 asks), learnAt, learnFrom ("trainer" | "item" | "client") }   by yellow, then name
--       trainer { npc, recipes, maxSkill, name, title, minLevel, maxLevel, side ("A" | "H" | "AH" | nil), maps = {..} }
--       source  { src, kind ("node" | "creature" | "water"), name, items = { { item, chance, n, mark } },
--                 zones = { { map, count } } most first, points, skill, skillMark ("~"), minLevel, maxLevel }
--   WikiProfData.step() -> busy        one bounded slice of D's work (WikiProf hands it to Wiki.wait)
--   WikiProfData.reset()               let D go (a new one is read when asked again)
--   WikiProfData.item(id) -> { name, quality, sell } | nil      the Items part's first fields, kept (4,000 at most);
--                                       else the Compendium part's seenItem: { name (nil for a material), seen = true }
--   WikiProfData.partDecides() -> true when the data part decides which crafts stay (then its hidden() only)
--   WikiProfData.npc(id) -> { name, title, minLevel, maxLevel, rank, side, maps } | nil   the Quests part's record head
--   WikiProfData.zoneName(map) -> the zone's name | nil (a place the Compendium leaves out: nil)
--   WikiProfData.MARK = { [letter of a drop line] = mark }
--   WikiProfData.nodePoints(prof, map) -> { { object, name, skill, skillMark, count, points = { { x, y } } } } | nil
--                                       a gathering profession's nodes on one map (the map layer; M1-045 fix round)
--   WikiProfData.recipeOf(spell) -> a recipe row | nil     by its spell, once D is ready (M1-189: an item's uses)
--   WikiProfData.showing[who] = fn     -> true while a page of `who` that shows these facts is open
--   WikiProfData.left(after, keep, now)   a page that showed them was left: let D go `keep` seconds later, unless
--                                       one of them is open then or a later leave started the wait again
--
-- Rules the prototype's export used (prototype/sections/profs.js recOf, gathOf; tools/export_db.py): a recipe is left
-- out when its spell, its product or any material is left out of the Compendium (KoboldDB.hidden), and when it is
-- learned only from recipe items that are all left out. Which crafts stay is the data part's decision when it can
-- answer (PD.partDecides); Candle's own "the client has no record of an item" rule is only the fallback. A trainer is a trainer of a profession when it teaches at least
-- one of its recipes (Crafts' teaches: WoW Forever's own lists only). Learn at: the skill the trainer asks, else the
-- recipe item's, else the game client's own field.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local PD = NS.WikiProfData or {}
NS.WikiProfData = PD

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local find, match, gmatch, sub = string.find, string.match, string.gmatch, string.sub
local min, max = math.min, math.max

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function rawOf(part, name)
  local k = KDB()
  local r = k and isTable(k.raw) and k.raw[part] or nil
  local t = isTable(r) and r[name] or nil
  return isTable(t) and t or nil
end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function decode(s)
  local k = KDB()
  if not (k and isFn(k.decode)) or type(s) ~= "string" then return nil end
  local ok, v = pcall(k.decode, s)
  return ok and v or nil
end
local function hidden(kind, id)
  local W = NS.Wiki
  if isTable(W) and isFn(W.hidden) then return W.hidden(kind, id) end
  return false
end
local function head(s, n)
  local WD = NS.WikiData
  if isTable(WD) and isFn(WD.head) then return WD.head(s, n) end
  return {}
end

-- The prototype's professions (profs.js: core.skills, primary first, then by name); src: what a gathering one gathers
local ref = KoboldDB and type(KoboldDB.reference) == "function" and KoboldDB.reference() or {}
PD.PROFS = ref.professions or {}
local profBy, bySource = {}, {}
for _, p in ipairs(PD.PROFS) do
  profBy[p.id] = p
  if p.src and not p.node then bySource[p.src] = p.id end
end
function PD.skillBounds(f, cap)
  local function read(s)
    s = tostring(s or ""):match("^%s*(.-)%s*$")
    if s == "" then return nil end
    if s:match("^%d+$") and tonumber(s) < math.huge then return tonumber(s) end
    return false
  end
  local lo, hi = read(f.min), read(f.max)
  if cap and (lo == false or hi == false or (lo and lo > cap) or (hi and hi > cap)) then
    return nil, nil, "Enter whole skill numbers from 0 to " .. cap .. "."
  end
  if lo == false or hi == false then return nil, nil, "Enter whole skill numbers or leave a field blank." end
  if lo and hi and lo > hi then return nil, nil, "Minimum skill cannot exceed maximum skill." end
  return lo, hi
end

function PD.prof(id) return profBy[tonumber(id) or -1] end
function PD.name(id)
  local k = KDB()
  if k and isFn(k.skillName) then
    local ok, n = pcall(k.skillName, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return nil
end

-- the mark of a drop line's source letter (Compendium.lua C.DROP_SOURCE): e EG Link, l Polestar, d Drop Tables are
-- WoW Forever's (C with a count); c CMaNGOS and q pfQuest the original game's
PD.MARK = { e = "F", l = "F", d = "F", c = "~", q = "~" }

PD.SLICE = { recipes = 40, scan = 300, teach = 12, npc = 40, source = 60 }

---------------------------------------------------------------------------------------------------------------
-- Small readers, kept
---------------------------------------------------------------------------------------------------------------

local itemKept, itemN = {}, 0
function PD.item(id)
  id = tonumber(id)
  if not id then return nil end
  local v = itemKept[id]
  if v ~= nil then return v or nil end
  local t = rawOf("items", "item")
  local s = t and t[id]
  if type(s) == "string" then
    local h = head(s, 12)
    if type(h[1]) == "string" then v = { name = h[1], quality = tonumber(h[3]), sell = tonumber(h[12]),
        class = tonumber(h[4]), subclass = tonumber(h[5]), level = tonumber(h[8]) } end
  end
  if not v then
    -- an item the client has no record of, seen in WoW Forever in a profession window (the Compendium part's
    -- seenItem; mark "F"): its name when the part ships one (a material's is nil: shown as "item <id>", no data yet)
    local C = part("Compendium")
    if C and isFn(C.seenItem) then
      local ok, r = pcall(C.seenItem, id)
      if ok and isTable(r) then
        v = { name = type(r.name) == "string" and r.name ~= "" and r.name or nil, seen = true, nameMark = "F" }
      end
    end
  end
  if itemN > 4000 then itemKept, itemN = {}, 0 end
  itemKept[id], itemN = v or false, itemN + 1
  return v
end

local npcKept = {}
-- maps of a packed npc or object record: the keys of its spawn map ({1431:[[x,y],...],...}), most points first
local function mapsOf(s, need)
  local out, counts = {}, {}
  local a = find(s, "{", 1, true)
  if not a then return out, counts end
  local pos = a
  while true do
    local p1, p2, m = find(s, "[{,](%d+):%[%[", pos)
    if not p1 then break end
    m = tonumber(m)
    local stop = find(s, "]]", p2, true) or #s
    local n, at = 1, p2
    while true do
      local q = find(s, "],[", at, true)
      if not q or q > stop then break end
      n, at = n + 1, q + 3
    end
    if not counts[m] then out[#out + 1] = m end
    counts[m] = (counts[m] or 0) + n
    pos = stop
    if need and #out >= need then break end
  end
  table.sort(out, function(x, y) if counts[x] ~= counts[y] then return counts[x] > counts[y] end return x < y end)
  return out, counts
end
PD.mapsOf = mapsOf

function PD.npc(id)
  id = tonumber(id)
  if not id then return nil end
  local v = npcKept[id]
  if v ~= nil then return v or nil end
  local s = (rawOf("quests", "npcs") or {})[id] or (rawOf("quests", "npcsH") or {})[id]
  if type(s) == "string" then
    local h = head(s, 6)
    if type(h[1]) == "string" then
      v = { name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5], side = h[6], maps = (mapsOf(s)) }
    end
  end
  if not v then
    -- a creature the Quests part lacks: its name from the Compendium part, one place (the part's own)
    local C = part("Compendium")
    if C and isFn(C.creature) then
      local ok, r = pcall(C.creature, id)
      if ok and isTable(r) and r.name then v = { name = r.name, maps = r.map and { r.map } or {}, x = r.x, y = r.y, nameMark = "F" } end
    end
    -- a trainer the Quests part lacks: its level, side and title from the part's serviceInfo (fifth round; Polestar's
    -- npc records, mark "F"), through WikiData's one guarded path
    local WD = NS.WikiData
    local si = v and isTable(WD) and isFn(WD.serviceInfo) and WD.serviceInfo(id) or nil
    if isTable(si) then
      v.title = si.title
      v.minLevel, v.maxLevel = tonumber(si.level_lo), tonumber(si.level_hi or si.level_lo)
      v.side, v.infoMark = si.side, si.mark or "F"
    end
  end
  npcKept[id] = v or false
  return v
end

local zoneKept = {}
function PD.zoneName(map)
  map = tonumber(map)
  if not map then return nil end
  local v = zoneKept[map]
  if v ~= nil then return v or nil end
  local k = KDB()
  if k and isFn(k.zone) and not hidden("place", "m" .. map) then
    local ok, z = pcall(k.zone, "m" .. map)
    if ok and isTable(z) and type(z.name) == "string" then v = z.name end
  end
  zoneKept[map] = v or false
  return v
end

local function objectName(id)
  local s = (rawOf("quests", "objects") or {})[id]
  if type(s) ~= "string" then return nil end
  local h = head(s, 1)
  return type(h[1]) == "string" and h[1] or nil
end

-- a drop line string "2934c60.7,2318c39.3n12" -> { { item, chance, n, mark } }, hidden items left out
local function dropItems(s)
  local out = {}
  if type(s) ~= "string" then return out end
  for e in gmatch(s, "[^,]+") do
    local item, letter, rest = match(e, "^(%d+)(%a)(.*)$")
    item = tonumber(item)
    if item and not hidden("item", item) then
      local ch, n = match(rest, "^([%d%.]*)n?(%d*)")
      n = tonumber(n)
      local mk = PD.MARK[letter] or "F"
      if n and mk == "F" then mk = "C" end
      out[#out + 1] = { item = item, chance = tonumber(ch), n = n, mark = mk }
    end
  end
  table.sort(out, function(a, b)
    local x, y = a.chance or -1, b.chance or -1
    if x ~= y then return x > y end
    return a.item < b.item
  end)
  return out
end
PD.dropItems = dropItems

---------------------------------------------------------------------------------------------------------------
-- The state, in slices
---------------------------------------------------------------------------------------------------------------

local D
local PHASES = { "recipes", "items", "teach", "trainers", "nodes", "nodesIn", "skin", "fish", "finish" }

-- Does the data part answer which crafts stay? The Compendium part is installed and its lists were made from the
-- installed parts (C.listsCurrent() true): the workshop then decided every craft at the source (kobold-db
-- build/left_out.py crafts_out: a left-out craft is not written into the Crafts part; one our collectors saw in WoW
-- Forever is kept even when the client has no record of its items, with its items' names in C.seenItem). Then the
-- part's hidden() is the only rule here. No part, an older reader without listsCurrent, or parts of another build:
-- false, and Candle's own "no record" rule is the fallback.
function PD.partDecides()
  local C = part("Compendium")
  if not (C and isFn(C.listsCurrent)) then return false end
  local ok, cur = pcall(C.listsCurrent)
  return ok and cur == true
end

local function fresh()
  local d = { ready = false, progress = 0, phase = 1, of = {}, missing = {}, cursor = nil, list = nil, pos = 1,
    bySpell = {}, partDecides = PD.partDecides() }
  for _, p in ipairs(PD.PROFS) do d.of[p.id] = { recipes = {}, trainers = {}, sources = p.src and {} or nil, tBy = {} } end
  if not rawOf("crafts", "recipe") then d.missing.crafts = true end
  if not rawOf("compendium", "node") then d.missing.compendium = true end
  return d
end

-- kept while the parts are the same (WikiClassData's way): a state made before the Compendium part loaded (late, on
-- demand) said "missing" for good (the "cached before the part loaded" bug of the wiring round, 2026-12-13)
-- (NS.WikiData.stale / dataOf: the one check of every kept list, fix round of the wiring review)
local made = {}         -- what D was read from (D.of is the professions' own table)
function PD.data()
  local WD = NS.WikiData
  if D and WD.stale(made) then PD.reset() end
  if not D then D = fresh() made = { of = WD.dataOf() } end
  return D
end
function PD.reset() D, npcKept, itemKept, itemN, zoneKept = nil, {}, {}, 0, {} end

-- (M1-189) One rule for letting the facts go, for every kind of page that shows them (the professions' own pages, an
-- item's page with its recipes). Each kind says when a page of its own is open (PD.showing[who]) and calls PD.left
-- when the player leaves one. A leave starts one wait of `keep` seconds; a later leave starts it again and the
-- earlier wait then does nothing; and nothing is let go while a page that shows the facts is open.
-- after(seconds, fn): the caller's timer (nil, or now = true: decided at once). -> true when the facts were let go
PD.showing = PD.showing or {}
local leaves = 0
function PD.left(after, keep, now)
  leaves = leaves + 1
  local mine = leaves
  local function free()
    if mine ~= leaves then return false end
    for _, open in pairs(PD.showing) do
      local ok, yes = pcall(open)
      if ok and yes then return false end
    end
    PD.reset()
    return true
  end
  if now or not isFn(after) then return free() end
  after(keep, free)
  return false
end

-- iterate a raw table a slice at a time: fn(key, value) for up to n entries; true when the table is done
local function walk(d, t, n, fn)
  if not t then return true end
  local k, v = d.cursor, nil
  for _ = 1, n do
    k, v = next(t, k)
    if k == nil then d.cursor = nil return true end
    fn(k, v)
  end
  d.cursor = k
  return false
end

local function nextPhase(d)
  d.phase, d.cursor, d.pos, d.list = d.phase + 1, nil, 1, nil
  d.progress = math.max(d.progress, math.min(0.99, (d.phase - 1) / #PHASES))
end

-- one recipe string of a profession -> its row, or nil (not one of ours, or left out)
local function recipeRow(spell, s)
  local sl = tonumber(match(s, "^%[(%d+),"))
  local of = sl and D.of[sl]
  if not of then return nil end
  local v = decode(s)
  if not isTable(v) then return nil end
  if hidden("spell", spell) then return nil end
  if hidden("craft", spell) then return nil end
  local item = tonumber(v[3])
  if item and hidden("item", item) then return nil end
  -- Which crafts stay is the data part's decision when it can answer (PD.partDecides: the workshop leaves a craft out
  -- at the source, and keeps the ones seen in WoW Forever even when the client has no record of their items: Goblin
  -- "Boom" Box, Speedstone ... the game beats every source). Only when it cannot answer, Candle's own fallback rule:
  -- an item the Items part does not hold is one the client has no record of (Season of Discovery's leftovers in the
  -- client's recipe table), the recipe is left out (review 2026-12-13; only with the Items part installed).
  local known = (not D.partDecides) and rawOf("items", "item") or nil
  if item and known and known[item] == nil then return nil end
  local mats = {}
  for i, m in ipairs(isTable(v[14]) and v[14] or {}) do
    if isTable(m) and tonumber(m[1]) then
      if hidden("item", m[1]) then return nil end
      if known and known[tonumber(m[1])] == nil then return nil end
      mats[i] = { item = m[1], count = tonumber(m[2]) or 1 }
    end
  end
  local sp = (rawOf("crafts", "spell") or {})[spell]
  local name = type(sp) == "string" and head(sp, 1)[1] or nil
  local r = { spell = spell, sl = sl, name = name, item = item, madeMin = tonumber(v[4]), madeMax = tonumber(v[5]),
    enchant = tonumber(v[6]), yellow = tonumber(v[7]), grey = tonumber(v[8]), minRank = tonumber(v[10]), mats = mats,
    trainers = 0 }
  of.recipes[#of.recipes + 1] = r
  D.bySpell[spell] = r
  return r
end

local STEP = {}
STEP.recipes = function(d)
  if d.missing.crafts then return true end
  return walk(d, rawOf("crafts", "recipe"), PD.SLICE.recipes, function(spell, s)
    if type(s) == "string" then recipeRow(spell, s) end
  end)
end
-- recipe items: "[spell,skill_line,skill_rank]"
STEP.items = function(d)
  if d.missing.crafts then return true end
  return walk(d, rawOf("crafts", "recipeItem"), PD.SLICE.scan, function(item, s)
    if type(s) ~= "string" then return end
    local spell, rank = match(s, "^%[(%d+),[^,]*,([^,%]]*)")
    local r = d.bySpell[tonumber(spell)]
    if not r then return end
    if hidden("item", item) then r.closedRI = true return end
    r.ri = r.ri or {}
    r.ri[#r.ri + 1] = item
    rank = tonumber(rank)
    if rank and (not r.riRank or rank < r.riRank) then r.riRank = rank end
  end)
end
-- what each trainer teaches: "[[spell,1'e,skill,level,fee],...]", read with a pattern (no table a line)
STEP.teach = function(d)
  if d.missing.crafts then return true end
  return walk(d, rawOf("crafts", "teaches"), PD.SLICE.teach, function(npc, s)
    if type(s) ~= "string" or hidden("creature", npc) then return end
    for spell, skill in gmatch(s, "%[(%d+),%d+'[^,]*,([^,]*),[^,]*,[^%]]*%]") do
      local r = d.bySpell[tonumber(spell)]
      if r then
        local of = d.of[r.sl]
        local t = of.tBy[npc]
        if not t then t = { npc = npc, recipes = 0 } of.tBy[npc] = t of.trainers[#of.trainers + 1] = t end
        t.recipes = t.recipes + 1
        skill = tonumber(skill)
        if skill then
          if not t.maxSkill or skill > t.maxSkill then t.maxSkill = skill end
          if not r.tSkill or skill < r.tSkill then r.tSkill = skill end
        end
        r.teachers = r.teachers or {}
        r.teachers[#r.teachers + 1] = t
        r.trainers = r.trainers + 1
      end
    end
  end)
end
-- who each trainer is (the Quests part's record head), a slice of them at a time
STEP.trainers = function(d)
  if not d.list then
    d.list = {}
    for _, p in ipairs(PD.PROFS) do for _, t in ipairs(d.of[p.id].trainers) do d.list[#d.list + 1] = t end end
  end
  local stop = min(#d.list, d.pos + PD.SLICE.npc - 1)
  for i = d.pos, stop do
    local t = d.list[i]
    local c = PD.npc(t.npc)
    if c then
      t.name, t.title, t.minLevel, t.maxLevel, t.side, t.maps, t.nameMark = c.name, c.title, c.minLevel, c.maxLevel,
        c.side, c.maps, c.nameMark
      t.infoMark = c.infoMark
    end
  end
  d.pos = stop + 1
  return d.pos > #d.list
end
-- herb and ore nodes (the Compendium part): name, the skill it needs, what it gives
STEP.nodes = function(d)
  if d.missing.compendium then return true end
  local C = part("Compendium")
  return walk(d, rawOf("compendium", "node"), PD.SLICE.source, function(obj)
    if hidden("object", obj) or not (C and isFn(C.node)) then return end
    local ok, n = pcall(C.node, obj)
    if not (ok and isTable(n)) then return end
    for _, p in ipairs(PD.PROFS) do
      if p.node and p.node == n.kind then
        local items = {}
        for _, it in ipairs(isTable(n.items) and n.items or {}) do
          if not hidden("item", it) then items[#items + 1] = { item = it } end
        end
        local lk
        if isFn(C.objectLock) then local okL, l = pcall(C.objectLock, obj) lk = okL and isTable(l) and l or nil end
        local src = { src = obj, kind = "node", name = objectName(obj), items = items, zones = {}, points = 0,
          skill = lk and tonumber(lk.skill), skillMark = lk and (lk.mark or "~") or nil, doubtful = n.doubtful }
        d.of[p.id].sources[#d.of[p.id].sources + 1] = src
        d.nodeBy = d.nodeBy or {}
        d.nodeBy[obj] = src
      end
    end
  end)
end
-- where the nodes stand: the part's nodesIn (map -> "[[object,spawns],...]")
STEP.nodesIn = function(d)
  if d.missing.compendium or not d.nodeBy then return true end
  return walk(d, rawOf("compendium", "nodesIn"), PD.SLICE.source, function(map, s)
    if type(s) ~= "string" or not PD.zoneName(map) then return end
    for obj, n in gmatch(s, "%[(%d+),(%d+)%]") do
      local src = d.nodeBy[tonumber(obj)]
      if src then
        n = tonumber(n) or 0
        src.zones[#src.zones + 1] = { map = map, count = n }
        src.points = src.points + n
      end
    end
  end)
end
-- what skinning gives: the part's dropsBy.s (creature -> its skinning lines)
STEP.skin = function(d)
  if d.missing.compendium then return true end
  local by = rawOf("compendium", "dropsBy")
  local t = by and by.s
  local of = d.of[bySource.creature]
  if not of then return true end
  return walk(d, t, PD.SLICE.source, function(npc, s)
    if hidden("creature", npc) then return end
    local items = dropItems(s)
    if NS.WikiData and NS.WikiData.gatheredDrops then items = NS.WikiData.gatheredDrops(npc, "skin", items) end
    if #items == 0 then return end
    local c = PD.npc(npc)
    local zones = {}
    for i, m in ipairs(c and c.maps or {}) do zones[i] = { map = m } end
    of.sources[#of.sources + 1] = { src = npc, kind = "creature", name = c and c.name, items = items, zones = zones,
      minLevel = c and c.minLevel, maxLevel = c and c.maxLevel }
  end)
end
-- A fishing area is not a UI map. Match its parent by exact zone name
-- and world map, and leave ambiguous or unavailable matches unplaced.
local function fishingZone(d, id)
  local k, places = KDB(), NS.WikiPlaceData
  if not (places and isFn(places.area) and k and isFn(k.zones) and isFn(k.mapLand)) then return end
  local a = places.area(id)
  if a and a.parent then a = places.area(a.parent) end
  if not a or a.parent or not a.map then return end
  if not d.fishingMaps then
    local ok, keys = pcall(k.zones)
    local maps = {}
    for _, key in ipairs(ok and isTable(keys) and keys or {}) do
      local read, z = pcall(k.zone, key)
      if read and isTable(z) and z.kind == "zone" and z.name and z.map and PD.zoneName(z.map) then
        local known, land = pcall(k.mapLand, z.map)
        if known and land then
          local names = maps[land] or {}
          maps[land] = names
          if names[z.name] == nil then names[z.name] = z.map
          elseif names[z.name] ~= z.map then names[z.name] = false end
        end
      end
    end
    d.fishingMaps = maps
  end
  local maps = d.fishingMaps[a.map]
  return maps and maps[a.name]
end

-- what fishing gives: the part's dropsBy.f (a map or area id -> its fishing lines)
STEP.fish = function(d)
  if d.missing.compendium then return true end
  local by = rawOf("compendium", "dropsBy")
  local t = by and by.f
  local of = d.of[bySource.water]
  if not of then return true end
  return walk(d, t, PD.SLICE.source, function(map, s)
    local items = dropItems(s)
    if #items == 0 then return end
    -- the key is a map id on EG Link's lines and an AREA id on CMaNGOS' (300 Misty Reed Strand, not map 300 Razorfen
    -- Downs; review 2026-12-13): a water known from the original game's lines only uses the area record.
    local areaOnly = true
    for _, it in ipairs(items) do if it.mark ~= "~" then areaOnly = false break end end
    if not areaOnly and hidden("place", "m" .. map) then return end
    local zn = (not areaOnly) and PD.zoneName(map) or nil
    local zone = zn and map or areaOnly and fishingZone(d, map)
    of.sources[#of.sources + 1] = { src = map, kind = "water", name = zn, items = items,
      zones = zone and { { map = zone } } or {} }
  end)
end
local function byName(a, b)
  local x, y = a.name or "\255", b.name or "\255"
  if x ~= y then return x < y end
  return (a.spell or a.npc or a.src or 0) < (b.spell or b.npc or b.src or 0)
end
STEP.finish = function(d)
  for _, p in ipairs(PD.PROFS) do
    local of = d.of[p.id]
    local keep = {}
    for _, r in ipairs(of.recipes) do
      -- learned only from recipe items that are all left out: left out (the prototype's recOf)
      if not (r.trainers == 0 and r.closedRI and not r.ri) then
        if r.tSkill then r.learnAt, r.learnFrom = r.tSkill, "trainer"
        elseif r.riRank then r.learnAt, r.learnFrom = r.riRank, "item"
        elseif r.minRank then r.learnAt, r.learnFrom = r.minRank, "client" end
        keep[#keep + 1] = r
      end
    end
    table.sort(keep, function(a, b)
      local x, y = a.yellow or 9999, b.yellow or 9999
      if x ~= y then return x < y end
      return byName(a, b)
    end)
    of.recipes = keep
    of.tBy = nil
    if of.sources then
      for _, s in ipairs(of.sources) do
        table.sort(s.zones, function(a, b)
          if (a.count or 0) ~= (b.count or 0) then return (a.count or 0) > (b.count or 0) end
          return a.map < b.map
        end)
      end
    end
  end
  d.bySpell, d.nodeBy, d.list = nil, nil, nil
  d.ready, d.progress = true, 1
  return true
end

-- one bounded slice -> busy (true while more is to do)
function PD.step()
  local d = PD.data()
  if d.ready then return false end
  local ph = PHASES[d.phase]
  local done = STEP[ph](d)
  d.slices = (d.slices or 0) + 1
  -- a rough share done (about 120 slices in all on the data of 2026-12-13), never 1 before the end
  d.progress = math.max(d.progress, math.min(0.99, d.slices / 120))
  if done then
    if ph == "finish" then return false end
    nextPhase(d)
  end
  return not d.ready
end

---------------------------------------------------------------------------------------------------------------
-- The nodes of one map, for the map layer (M1-045 fix round): read for that map only, never the whole table
---------------------------------------------------------------------------------------------------------------

-- one map's points of a packed object record "{1429:[[43.17,13.68],...],...}" -> { { x, y } (0..100) } | nil
local function pointsOn(s, map)
  local _, b = find(s, "[{,]" .. map .. ":%[%[")
  if not b then return nil end
  local stop = find(s, "]]", b, true) or #s
  local out = {}
  for x, y in gmatch(sub(s, b - 1, stop), "%[([%d%.%-]+),([%d%.%-]+)%]") do
    x, y = tonumber(x), tonumber(y)
    if x and y then out[#out + 1] = { x, y } end
  end
  return out
end
PD.pointsOn = pointsOn

-- Read only the selected zone. A water or a creature with zone evidence
-- alone deliberately supplies no point.
function PD.sourcePoints(source, map)
  local id, record = source.src
  if source.kind == "node" then
    record = (rawOf("quests", "objects") or {})[id]
  elseif source.kind == "creature" then
    record = (rawOf("quests", "npcs") or {})[id] or (rawOf("quests", "npcsH") or {})[id]
    if not record then
      local c = PD.npc(id)
      if c and c.maps[1] == map and c.x and c.y then return { { c.x, c.y } } end
    end
  end
  return type(record) == "string" and pointsOn(record, map) or {}
end

-- a gathering profession's nodes on a map: the Compendium part's nodesIn(map) (its count), the node's kind, its lock
-- (the skill, "~"), its points from the Quests part's object record for that map. Hidden objects and a map the
-- Compendium leaves out give none. -> { { object, name, skill, skillMark, count, points = { { x, y } } } } | nil (no
-- Compendium part)
function PD.nodePoints(profId, map)
  local p = profBy[tonumber(profId) or -1]
  map = tonumber(map)
  if not (p and p.node and map) then return {} end
  local C = part("Compendium")
  if not (C and isFn(C.nodesIn) and isFn(C.node)) then return nil end
  if not PD.zoneName(map) then return {} end
  local ok, rows = pcall(C.nodesIn, map)
  local objs = rawOf("quests", "objects")
  local out = {}
  for _, r in ipairs(ok and isTable(rows) and rows or {}) do
    local obj = isTable(r) and tonumber(r.object) or nil
    if obj and not hidden("object", obj) then
      local okN, n = pcall(C.node, obj)
      if okN and isTable(n) and n.kind == p.node then
        local s = objs and objs[obj]
        local lk
        if isFn(C.objectLock) then local okL, l = pcall(C.objectLock, obj) lk = okL and isTable(l) and l or nil end
        out[#out + 1] = { object = obj, name = objectName(obj), skill = lk and tonumber(lk.skill),
          skillMark = lk and (lk.mark or "~") or nil, count = tonumber(r.spawns),
          points = type(s) == "string" and pointsOn(s, map) or {} }
      end
    end
  end
  return out
end

-- (M1-189) One recipe's row by its spell, for a page that is not a profession's (an item's direct uses). Only once D
-- is ready (nil before: the caller waits on PD.step as the profession pages do). The index is made the first time one
-- is asked for, in one pass over the rows D already holds (2,270 on the data of 2026-12-16: 0.1 ms), and is kept on D,
-- so it goes when D goes.
function PD.recipeOf(spell)
  local d = PD.data()
  if not d.ready then return nil end
  local ix = d.spellIndex
  if not ix then
    ix = {}
    for _, p in ipairs(PD.PROFS) do
      for _, r in ipairs(d.of[p.id].recipes) do ix[r.spell] = r end
    end
    d.spellIndex = ix
  end
  return ix[tonumber(spell) or -1]
end

-- finish at once (tests, off-game tools)
function PD.now()
  local d = PD.data()
  local n = 0
  while PD.step() and n < 100000 do n = n + 1 end
  return d, n
end

return PD
