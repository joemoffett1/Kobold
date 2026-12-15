-- Kobold's Candle: the facts of the Compendium's class and race pages (ticket M1-049, notes/wiki-class.md). LOGIC ONLY:
-- no game call, no frame. It reads Kobold DB's parts through their readers (the Compendium part's game tables, the
-- Crafts part's trainers, the Quests part's quests and creatures, the Items part's items) and answers plain records.
-- WikiClass.lua words them into pages.
--
--   CD.classes()            the game's classes, by id: { id, name, file, power, mark } (the Compendium part's class table)
--   CD.class(id | name)     one of them, or nil (an id or name not in the table: "Not in the database")
--   CD.races()              the playable races of Forever: the Compendium part's race table, which holds the 10 races
--                           with rows in the client's race and class table (a race with no class is left out)
--   CD.race(id)             one of them, or nil (a race that is not playable is not in the table: refused)
--   CD.racesOfClass(cid), CD.classesOfRace(race)
--   CD.trees(cid)           the class's talent trees { id, name, order, icon } (the client's talent tabs), in tab order
--   CD.talents(cid [, tree]) its talents { id, name, tree, spell, spells, max_rank, x, y }, by tree, row, column
--   CD.skills(cid)          its weapon and armour skills { skill, name, kind, start, min_level, mark }, one per skill;
--                           shamans get no Dual Wield: the part does not ship that row (the owner's ruling, M1-052-D1)
--   CD.trainers(cid)        the class's trainers (creature ids, ascending): the Crafts part's class trainers whose title
--                           starts with the class's name (the prototype's export rule), none left out of Forever
--   CD.lessons(cid)         what they teach, one row per spell at the lowest level any of them teaches it:
--                           { spell, level, fee, label, mark } (mark F: seen in WoW Forever, G: the game's window,
--                           ~ the original game's)
--   CD.teaches(npc)         one trainer's lessons { spell, level, fee, label, mark }
--   CD.npc(id)              a creature's { id, name, title, minLevel, maxLevel, side, map, zone } (the Quests part)
--   CD.racials(race)        the race's racial spells { spell, skill, classes }
--   CD.starts(race)         where it starts: { { name, map, mark = "~" } } (the original game's start positions, CMaNGOS,
--                           placed on the zone whose map holds them); {} for a race new in Forever
--   CD.byClass()            the class quests and items scan: { ready, quests = { [cid] = { ids } }, items = { ... },
--                           left = { quests = { [cid] = n }, items = { [cid] = n } } }; CD.byClassStep() one slice
--   CD.armour(cid)          the body armour skills it learns after the start { skill, name, min_level } (skill line ids
--                           293, 413, 414, 415 of CD.skills: never by the client's spell name, which is localized)
--   CD.school(spell)        a spell's school mask, or nil: the Compendium part has no school today (M1-049 review);
--                           read through C.spellSchool(spell) the day the part offers it (notes/wiki-class.md)
--   CD.free()               drops every cached list (the page was left)
--   CD.has()                true when the Compendium part is installed

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local CD = NS.WikiClassData or {}
NS.WikiClassData = CD

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local min, abs = math.min, math.abs
local sort = table.sort

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}

local function part(name)
  local k = KDB()
  if not k then return nil end
  if isFn(k.part) then
    local ok, p = pcall(k.part, name)
    if ok and isTable(p) then return p end
  end
  return isTable(k[name]) and k[name] or nil
end
CD.part = part
local function ask(p, fn, ...)
  if not (p and isFn(p[fn])) then return nil end
  local ok, v = pcall(p[fn], ...)
  if ok then return v end
  return nil
end
local function hidden(kind, id)
  local Wk = W()
  return isTable(Wk) and isFn(Wk.hidden) and Wk.hidden(kind, id) or false
end

function CD.has() return part("Compendium") ~= nil end

-- The client's skill line names of the weapon and armour skills (its SkillLine table, as the prototype's export wrote
-- them: docs/work/kobolds-compendium/prototype/data/classes.js `skills`). The part ships the ids only.
CD.SKILL = { [43] = "Swords", [44] = "Axes", [45] = "Bows", [46] = "Guns", [54] = "Maces", [55] = "Two-Handed Swords",
  [95] = "Defense", [118] = "Dual Wield", [136] = "Staves", [160] = "Two-Handed Maces", [162] = "Unarmed",
  [172] = "Two-Handed Axes", [173] = "Daggers", [176] = "Thrown", [226] = "Crossbows", [228] = "Wands",
  [229] = "Polearms", [293] = "Plate Mail", [413] = "Mail", [414] = "Leather", [415] = "Cloth", [433] = "Shield",
  [473] = "Fist Weapons", [3014] = "Feral Combat" }
-- the body armour skill lines (Plate Mail, Mail, Leather, Cloth: the prototype's "Armour taught"); Shield is not one
CD.ARMOUR = { [293] = true, [413] = true, [414] = true, [415] = true }
CD.POWER = { [0] = "Mana", [1] = "Rage", [3] = "Energy" }
CD.LABEL_MARK = { game = "G", open = "F", ["open-old"] = "~" }

local cache = {}
function CD.free()
  cache = {}
end
-- the cache belongs to the parts it was read from: another Kobold DB (a reload, a part installed later) starts afresh
-- (NS.WikiData.stale / dataOf: the one check of every kept list, fix round of the wiring review)
local function fresh()
  local WD = NS.WikiData
  if WD.stale(cache) then cache = { of = WD.dataOf() } end
end

---------------------------------------------------------------------------------------------------------------
-- Classes and races
---------------------------------------------------------------------------------------------------------------

function CD.classes()
  fresh()
  if cache.classes then return cache.classes end
  local C = part("Compendium")
  local out = {}
  if C then
    for id = 1, 15 do
      local c = ask(C, "class", id)
      if isTable(c) and type(c.name) == "string" then out[#out + 1] = c end
    end
  end
  cache.classes = out
  return out
end

function CD.class(id)
  local n = tonumber(id)
  for _, c in ipairs(CD.classes()) do
    if (n and c.id == n) or (type(id) == "string" and c.name:lower() == id:lower()) then return c end
  end
  return nil
end

function CD.races()
  fresh()
  if cache.races then return cache.races end
  local out = {}
  local list = ask(part("Compendium"), "races") or EMPTY
  for _, r in ipairs(list) do
    if isTable(r) and type(r.name) == "string" and isTable(r.classes) and #r.classes > 0 then out[#out + 1] = r end
  end
  cache.races = out
  return out
end

function CD.race(id)
  id = tonumber(id)
  for _, r in ipairs(CD.races()) do if r.id == id then return r end end
  return nil
end

local function has(list, v) for _, x in ipairs(list or EMPTY) do if x == v then return true end end return false end
function CD.racesOfClass(cid)
  local out = {}
  for _, r in ipairs(CD.races()) do if has(r.classes, tonumber(cid)) then out[#out + 1] = r end end
  return out
end
function CD.classesOfRace(r)
  local out = {}
  if not isTable(r) then return out end
  for _, c in ipairs(CD.classes()) do if has(r.classes, c.id) then out[#out + 1] = c end end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Talents
---------------------------------------------------------------------------------------------------------------

function CD.trees(cid)
  cid = tonumber(cid)
  fresh()
  cache.trees = cache.trees or {}
  if cache.trees[cid] then return cache.trees[cid] end
  local out = {}
  for _, t in ipairs(ask(part("Compendium"), "talentTrees", cid) or EMPTY) do
    if isTable(t) and t.class == cid and (t.kind == nil or t.kind == "tab") then out[#out + 1] = t end
  end
  cache.trees[cid] = out
  return out
end

function CD.talents(cid, tree)
  cid = tonumber(cid)
  fresh()
  cache.talents = cache.talents or {}
  local all = cache.talents[cid]
  if not all then
    all = {}
    local C = part("Compendium")
    for _, t in ipairs(CD.trees(cid)) do
      for _, x in ipairs(ask(C, "talents", t.id) or EMPTY) do
        if isTable(x) and not hidden("spell", x.spell) then
          all[#all + 1] = { id = x.id, name = x.name, tree = t.id, treeName = t.name, order = t.order or 0,
            spell = x.spell or (isTable(x.spells) and x.spells[1]) or nil, spells = x.spells, max_rank = x.max_rank,
            x = tonumber(x.pos_x) or 0, y = tonumber(x.pos_y) or 0, mark = x.mark }
        end
      end
    end
    sort(all, function(a, b)
      if a.order ~= b.order then return a.order < b.order end
      if a.y ~= b.y then return a.y < b.y end
      if a.x ~= b.x then return a.x < b.x end
      return (a.id or 0) < (b.id or 0)
    end)
    cache.talents[cid] = all
  end
  if tree == nil then return all end
  local out = {}
  for _, t in ipairs(all) do if t.tree == tonumber(tree) then out[#out + 1] = t end end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Weapon and armour skills (the game's SkillRaceClassInfo, through the part's classSkills)
---------------------------------------------------------------------------------------------------------------

function CD.skills(cid)
  cid = tonumber(cid)
  fresh()
  cache.skills = cache.skills or {}
  if cache.skills[cid] then return cache.skills[cid] end
  local by, out = {}, {}
  for _, s in ipairs(ask(part("Compendium"), "classSkills", cid) or EMPTY) do
    if isTable(s) and s.skill then
      local hit = has(s.classes, cid) or not isTable(s.classes)
      if hit then
        local cur = by[s.skill]
        local start = (tonumber(s.start) or 0) > 0
        if not cur then
          cur = { skill = s.skill, name = CD.SKILL[s.skill] or (ask(KDB(), "skillName", s.skill)), kind = s.kind,
            start = start, min_level = s.min_level, mark = s.mark }
          by[s.skill] = cur
          out[#out + 1] = cur
        else
          if start then cur.start = true end
          if s.mark ~= "~" then cur.mark = s.mark end
        end
      end
    end
  end
  -- known at the start first, then by name (the prototype's weapons())
  sort(out, function(a, b)
    if a.start ~= b.start then return a.start end
    return (a.name or "") < (b.name or "")
  end)
  cache.skills[cid] = out
  return out
end

-- the body armour a class learns later (by skill line id), lowest level first
function CD.armour(cid)
  local out = {}
  for _, s in ipairs(CD.skills(cid)) do
    if CD.ARMOUR[s.skill] and not s.start then out[#out + 1] = s end
  end
  sort(out, function(a, b)
    local x, y = tonumber(a.min_level) or 999, tonumber(b.min_level) or 999
    if x ~= y then return x < y end
    return a.skill < b.skill
  end)
  return out
end

-- a spell's school mask: the Compendium part's, the day it ships one (spell_detail.school_mask is in the database, in
-- no part yet); nil meanwhile ("no data yet")
function CD.school(spell)
  local v = ask(part("Compendium"), "spellSchool", tonumber(spell))
  return tonumber(v)
end

-- a race's capital (the part's raceCapital(race): an area id, Kobold DB's own list of the eight original races; the
-- Skyborne have none): { area, name, key (Candle's zone key of the city: the zone record of the area's name), id (the
-- place page's id) } or nil (no part, no call, or a race with no line: "no data yet")
function CD.capital(race)
  local C = part("Compendium")
  local area = tonumber(ask(C, "raceCapital", tonumber(race)))
  if not area then return nil end
  local a = ask(C, "area", area)
  local name = isTable(a) and type(a.name) == "string" and a.name or nil
  if not name then return nil end
  local k = KDB()
  local key
  local zones = k and isFn(k.zones) and ask(k, "zones") or nil
  for _, zk in ipairs(isTable(zones) and zones or EMPTY) do
    local z = ask(k, "zone", zk)
    if isTable(z) and z.name == name and (z.kind == "zone" or z.kind == nil) then key = zk break end
  end
  local PD = NS.WikiPlaceData
  local id = key and (isTable(PD) and isFn(PD.idOf) and PD.idOf(key) or key) or nil
  return { area = area, name = name, key = key, id = id }
end

---------------------------------------------------------------------------------------------------------------
-- Creatures (trainers) from the Quests part
---------------------------------------------------------------------------------------------------------------

local function npcHead(id)
  local k = KDB()
  local raw = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
  local s = raw and ((isTable(raw.npcs) and raw.npcs[id]) or (isTable(raw.npcsH) and raw.npcsH[id])) or nil
  local WD = NS.WikiData
  if type(s) == "string" and isTable(WD) and isFn(WD.head) then
    local ok, h = pcall(WD.head, s, 5)
    if ok and isTable(h) then return h, s end
  end
  return EMPTY, s
end

function CD.npc(id)
  id = tonumber(id)
  if not id then return nil end
  fresh()
  cache.npcs = cache.npcs or {}
  local hit = cache.npcs[id]
  if hit ~= nil then return hit or nil end
  local h, s = npcHead(id)
  if not h[1] then
    local c = ask(part("Compendium"), "creature", id)
    if isTable(c) and c.name then
      hit = { id = id, name = c.name, map = c.map, mark = c.mark }
    end
  else
    hit = { id = id, name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4] }
    local r = ask(part("Quests"), "npc", id)
    if isTable(r) then
      hit.side = r.side
      local maps = {}
      for m in pairs(isTable(r.spawns) and r.spawns or EMPTY) do maps[#maps + 1] = m end
      sort(maps)
      hit.map = maps[1]
    elseif type(s) == "string" then
      hit.map = tonumber(s:match(",{(%d+):"))
    end
  end
  if hit and hit.map then
    local z = ask(KDB(), "zone", "m" .. tostring(hit.map))
    hit.zone = isTable(z) and z.name or nil
  end
  cache.npcs[id] = hit or false
  return hit
end

---------------------------------------------------------------------------------------------------------------
-- Trainers and lessons (the Crafts part)
---------------------------------------------------------------------------------------------------------------

local function lessonOf(r)
  return { spell = r.spell, level = r.level, fee = r.fee, label = r.label, mark = CD.LABEL_MARK[r.label] }
end

function CD.teaches(npc)
  npc = tonumber(npc)
  local out = {}
  for _, r in ipairs(ask(part("Crafts"), "teaches", npc) or EMPTY) do
    if isTable(r) and r.spell and not hidden("spell", r.spell) then out[#out + 1] = lessonOf(r) end
  end
  return out
end

-- every class's trainers and lessons, read once (about 290 trainers)
local function trainersAll()
  fresh()
  if cache.trainers then return cache.trainers end
  local t = { trainers = {}, lessons = {} }
  cache.trainers = t
  local Cr = part("Crafts")
  if not Cr then t.missing = true return t end
  local classes = CD.classes()
  local byName = {}
  for _, c in ipairs(classes) do t.trainers[c.id] = {} byName[c.id] = {} end
  for _, n in ipairs(ask(Cr, "trainerIds") or EMPTY) do
    local tr = ask(Cr, "trainer", n)
    if isTable(tr) and tr.kind == "class" and not hidden("creature", n) then
      local title = npcHead(n)[2] or ""
      local cid
      for _, c in ipairs(classes) do
        if title:sub(1, #c.name) == c.name then cid = c.id break end
      end
      if cid then
        local list = t.trainers[cid]
        list[#list + 1] = n
        local by = byName[cid]
        for _, l in ipairs(CD.teaches(n)) do
          local cur = by[l.spell]
          if cur == nil or (l.level or 999) < (cur.level or 999) then by[l.spell] = l end
        end
      end
    end
  end
  for cid, by in pairs(byName) do
    local rows = {}
    for _, l in pairs(by) do rows[#rows + 1] = l end
    sort(rows, function(a, b)
      local x, y = a.level or -1, b.level or -1
      if x ~= y then return x < y end
      return a.spell < b.spell
    end)
    t.lessons[cid] = rows
  end
  return t
end

function CD.trainers(cid)
  local t = trainersAll()
  return t.trainers[tonumber(cid)] or {}
end
function CD.lessons(cid)
  local t = trainersAll()
  return t.lessons[tonumber(cid)] or {}
end
function CD.trainersMissing() return trainersAll().missing == true end

---------------------------------------------------------------------------------------------------------------
-- Races: racial traits, starting zones
---------------------------------------------------------------------------------------------------------------

function CD.racials(race)
  local out = {}
  for _, r in ipairs(ask(part("Compendium"), "racials", tonumber(race)) or EMPTY) do
    if isTable(r) and r.spell and not hidden("spell", r.spell) then out[#out + 1] = r end
  end
  return out
end

-- the zone whose map holds a world position: of the zones (kind "zone") whose map rectangle holds it, the one where
-- it lies nearest the middle (zone rectangles overlap at their edges)
local function zoneAt(instance, north, west)
  local k = KDB()
  if not (k and isFn(k.zones) and isFn(k.worldMap) and isFn(k.zone)) then return nil end
  local best, bestD
  for _, key in ipairs(k.zones()) do
    if type(key) == "string" and key:sub(1, 1) == "m" then
      local z = k.zone(key)
      local okL, _, continent = false, nil, nil
      if isTable(z) and z.map and isFn(k.mapLand) then okL, _, continent = pcall(k.mapLand, z.map) end
      if isTable(z) and z.kind == "zone" and z.map and not (okL and continent == z.map) then
        local ok, x, y = pcall(k.worldMap, z.map, instance, north, west)
        if ok and x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
          local d = abs(x - 50) + abs(y - 50)
          if not bestD or d < bestD then best, bestD = z, d end
        end
      end
    end
  end
  return best
end

function CD.starts(race)
  race = tonumber(race)
  fresh()
  cache.starts = cache.starts or {}
  if cache.starts[race] then return cache.starts[race] end
  local out, seen = {}, {}
  for _, s in ipairs(ask(part("Compendium"), "raceStart", race) or EMPTY) do
    if isTable(s) then
      local z = zoneAt(s.instance, s.north, s.west)
      local key = z and z.key or ("area " .. tostring(s.area))
      if not seen[key] then
        seen[key] = true
        out[#out + 1] = { name = z and z.name or nil, map = z and z.map or nil, area = s.area, mark = s.mark or "~" }
      end
    end
  end
  cache.starts[race] = out
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Class quests and class items: one scan of the Quests and Items parts, in slices
---------------------------------------------------------------------------------------------------------------
-- A quest or item is the class's when its class list names that class and not every class (the prototype's byclass).
-- Quests the data marks "not in the game yet" (Model.notInGameHidden) and anything left out of Forever (Wiki.hidden)
-- are left out and counted.

CD.SLICE = 1500            -- records decoded a slice

local function newScan()
  local s = { ready = false, quests = {}, items = {}, left = { quests = {}, items = {} }, stage = "keys" }
  for _, c in ipairs(CD.classes()) do
    s.quests[c.id], s.items[c.id], s.left.quests[c.id], s.left.items[c.id] = {}, {}, 0, 0
  end
  return s
end

function CD.byClass()
  fresh()
  if not cache.scan then cache.scan = newScan() end
  return cache.scan
end

local function oneClass(list, nClasses)
  if not isTable(list) then return nil end
  local n, only = 0, nil
  for _, c in ipairs(list) do n = n + 1 only = c end
  if n == 0 or n >= nClasses then return nil end
  return list
end

function CD.byClassStep()
  local s = CD.byClass()
  if s.ready then return false end
  local k = KDB()
  if not (k and isFn(k.decode) and isTable(k.raw)) then s.ready, s.missing = true, true return false end
  local nClasses = #CD.classes()
  if nClasses == 0 then s.ready, s.missing = true, true return false end
  if s.stage == "keys" then
    local q = isTable(k.raw.quests) and k.raw.quests or EMPTY
    local keys, seen = {}, {}
    for id in pairs(isTable(q.quests) and q.quests or EMPTY) do keys[#keys + 1] = id seen[id] = true end
    for id in pairs(isTable(q.questsH) and q.questsH or EMPTY) do if not seen[id] then keys[#keys + 1] = id end end
    sort(keys)
    s.keys, s.pos, s.stage = keys, 1, "quests"
    return true
  end
  local env
  if isFn(NS.env) then local ok, e = pcall(NS.env) if ok and isTable(e) then env = e end end
  local M = NS.Model
  if s.stage == "quests" then
    local q = k.raw.quests
    local stop = min(#s.keys, s.pos + CD.SLICE - 1)
    for i = s.pos, stop do
      local id = s.keys[i]
      local str = (isTable(q.quests) and q.quests[id]) or (isTable(q.questsH) and q.questsH[id])
      local ok, v = pcall(k.decode, str)
      local list = ok and isTable(v) and oneClass(v[6], nClasses) or nil
      if list then
        local out = hidden("quest", id)
        if not out and isTable(M) and isFn(M.notInGameHidden) then
          local okH, h = pcall(M.notInGameHidden, id, env)
          out = okH and h == true
        end
        for _, c in ipairs(list) do
          if s.quests[c] then
            if out then s.left.quests[c] = s.left.quests[c] + 1
            else local l = s.quests[c] l[#l + 1] = id end
          end
        end
      end
    end
    s.pos = stop + 1
    if s.pos > #s.keys then
      local it = isTable(k.raw.items) and k.raw.items or EMPTY
      local keys = {}
      for id in pairs(isTable(it.item) and it.item or EMPTY) do keys[#keys + 1] = id end
      sort(keys)
      local ci
      for i, f in ipairs(isTable(it.fields) and isTable(it.fields.item) and it.fields.item or EMPTY) do
        if f == "classes" then ci = i end
      end
      s.keys, s.pos, s.stage, s.ci = keys, 1, "items", ci
    end
    return true
  end
  if s.stage == "items" then
    local it = k.raw.items
    local stop = min(#s.keys, s.pos + CD.SLICE - 1)
    if s.ci then
      for i = s.pos, stop do
        local id = s.keys[i]
        local ok, v = pcall(k.decode, it.item[id])
        local list = ok and isTable(v) and oneClass(v[s.ci], nClasses) or nil
        if list then
          local out = hidden("item", id)
          for _, c in ipairs(list) do
            if s.items[c] then
              if out then s.left.items[c] = s.left.items[c] + 1
              else local l = s.items[c] l[#l + 1] = id end
            end
          end
        end
      end
    end
    s.pos = stop + 1
    if s.pos > #s.keys or not s.ci then
      s.keys, s.pos, s.stage, s.ready = nil, nil, "done", true
      return false
    end
    return true
  end
  s.ready = true
  return false
end

-- one item's head for the Items tab: { id, name, quality, class, subclass, itemLevel, reqLevel } (no record kept)
function CD.item(id)
  local k = KDB()
  local it = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items or nil
  if not (it and isTable(it.item) and isFn(k.decode)) then return nil end
  local ok, v = pcall(k.decode, it.item[id])
  if not (ok and isTable(v)) then return nil end
  local f = isTable(it.fields) and it.fields.item or EMPTY
  local r = { id = id }
  for i, name in ipairs(f) do
    if name == "name" or name == "quality" or name == "class" or name == "subclass" or name == "item_level"
      or name == "required_level" then r[name] = v[i] end
  end
  r.itemLevel, r.reqLevel = r.item_level, r.required_level
  return r
end

return CD
