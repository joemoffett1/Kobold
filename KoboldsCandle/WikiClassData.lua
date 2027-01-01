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
--   CD.talents(cid [, tree]) the original Talent tab rows, retained for old rank links and the legacy view
--   CD.currentTalents(cid [, tree]) live trait entries, grouped under the same three tab headers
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
--   CD.starts(race[, cid])  where it starts: { { name, map, mark = "~" } } (the original game's start positions, CMaNGOS,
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

-- Optional player abilities. The reader owns version and part compatibility, membership
-- and ordering. A header scan never asks the client for a name or touches lessons.
function CD.abilitySource()
  local c, wiki = part("Compendium"), W()
  if wiki and isFn(wiki.registered) and wiki.registered("spell") and ask(c, "abilityVersion") == 1
      and isFn(c.abilities) and isFn(c.ability) then return c end
end

function CD.abilityHeaders()
  local source = CD.abilitySource()
  local iter = ask(source, "abilities")
  if isFn(iter) then
    -- Standalone talents have no trainer line. Keep the header pass cheap and
    -- let a newer DB's own ability win if it starts shipping the same spell.
    local data = isFn(source.talents) and NS.CompendiumSpellData
    local active, seen, index = data and data.active or EMPTY, {}, 0
    local compatible=false
    return function()
      while iter do
        local ok, id, class, name = pcall(iter)
        if not ok then return end
        if not id then iter=nil break end
        if data and data.bySpell and data.bySpell[id] then seen[id]=true end
        if type(id) == "number" and NS.SearchKeys.CLASS[class] and type(name) == "string"
            and name:find("%S") and not hidden("spell", id) then
          -- An empty or malformed reader cannot establish the Spell scope.
          -- Stop probing as soon as a real trainer member has been decoded.
          if not compatible and #active>0 then
            local a=ask(source,"ability",id)
            local m=isTable(a) and isTable(a.members) and a.members[1]
            compatible=isTable(m) and m.id==id and a.class==class and a.id==id
              and (m.subtext==nil or type(m.subtext)=="string")
          end
          return id, class, name
        end
      end
      if not compatible then return end
      while index < #active do
        index=index+1
        local t=active[index]
        if not seen[t.id] and NS.SearchKeys.CLASS[t.class] and not hidden("spell",t.id) then
          return t.id, t.class, t.name
        end
      end
    end
  end
end

function CD.ability(id, variant)
  local source, data = CD.abilitySource(), NS.CompendiumSpellData
  local a = ask(source, "ability", tonumber(id))
  if source and isFn(source.talents) and not a and data and data.bySpell then
    local t=data.bySpell[tonumber(id)]
    local r=t and data.get(t.id)
    if r and r.class_id==t.class and r.base_id==t.id and r.name==t.name then
      -- SpellLevels holds scaling metadata, not the required character
      -- level for a point in a talent tree. Leave the level unassigned.
      a={id=t.id,class=t.class,name=t.name,activeTalent=true,members={{
        id=t.id,subtext=r.rank or "Active talent",talentGate=true,icon=r.icon,
        cast_ms=r.cast_ms,cooldown_ms=r.cooldown_ms,category_cooldown_ms=r.category_cooldown_ms}}}
    end
  end
  if not (isTable(a) and a.id == tonumber(id) and NS.SearchKeys.CLASS[a.class] and type(a.name) == "string"
      and a.name:find("%S") and isTable(a.members) and isTable(a.members[1]) and a.members[1].id == a.id
      and not hidden("spell", a.id)) then return end
  local selected = variant == nil and a.id or tonumber(variant)
  -- Trainer/book IDs remain the navigation keys. Some families begin with
  -- a talent or quest rank that the lesson index does not contain.
  local first = data and data.first and data.first[a.id]
  if first and a.members[1].rank == 2 and not hidden("spell", first) then
    local r = data.get(first)
    if r and r.class_id == a.class and r.name == a.name and r.base_id == a.id then
      local member = { id=first, subtext=r.rank, rank=1, icon=r.icon, level=r.level,
        cast_ms=r.cast_ms, cooldown_ms=r.cooldown_ms, category_cooldown_ms=r.category_cooldown_ms,
        races=a.members[1].races, races_hi=a.members[1].races_hi, talentGate=r.talent_gate==1 }
      -- Mana Tide's spell-level 1 is a placeholder. Acquisition requires
      -- points in Restoration and can vary with the character's progression.
      if first == 16190 then member.level=nil end
      local copy = {}
      for k,v in pairs(a) do copy[k]=v end
      copy.members={member}
      for _,v in ipairs(a.members) do copy.members[#copy.members+1]=v end
      a=copy
      if not variant then selected=first end
    end
  end
  for _, m in ipairs(a.members) do
    if isTable(m) and m.id and m.id == selected and not hidden("spell", selected) then return a, m end
  end
end

-- A trainer records the taught spell ID, while spell pages use the base ID.
-- Match actual members of this class only. Rebuild on a visit so a stale or
-- missing optional reader never leaves behind yesterday's links.
function CD.lessonMembers(cid)
  local members, headers = {}, CD.abilityHeaders()
  if not headers then return members end
  for base, class in headers do
    if class == cid then
      local a = CD.ability(base)
      if a and a.class == cid then
        for _, m in ipairs(a.members) do
          if isTable(m) and type(m.id) == "number" and m.id > 0 and not hidden("spell", m.id)
              and (m.subtext == nil or type(m.subtext) == "string") then
            members[m.id] = { base = base, name = a.name, rank = m.subtext, level = tonumber(m.level),
              castMs = tonumber(m.cast_ms), cooldownMs = tonumber(m.cooldown_ms) }
          end
        end
      end
    end
  end
  return members
end

local ref = KoboldDB and type(KoboldDB.reference) == "function" and KoboldDB.reference() or {}
CD.SKILL = ref.skills or {}
CD.ARMOUR = ref.armour or {}
CD.POWER = ref.power or {}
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

local function talentOrder(a, b)
  if a.order ~= b.order then return a.order < b.order end
  if a.y ~= b.y then return a.y < b.y end
  if a.x ~= b.x then return a.x < b.x end
  return (a.id or 0) < (b.id or 0)
end

local function branch(all, tree)
  if tree == nil then return all end
  local out = {}
  for _, t in ipairs(all) do if t.tree == tonumber(tree) then out[#out + 1] = t end end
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
    sort(all, talentOrder)
    cache.talents[cid] = all
  end
  return branch(all, tree)
end

-- SkillLineXTraitTree names one tree per class, not one per specialization.
-- Its three four-column panels are in TalentTab order. Only read the named
-- class layouts, never the test trees or the unrelated Legacy system.
local traitTree = {
  [1]=1117, [2]=1100, [3]=1091, [4]=1111, [5]=1114, [7]=1082, [8]=1112, [9]=1116, [11]=1089,
}
local origins = { 1020, 5020, 9080 }

local function readTraits(cid)
  local tree = traitTree[cid]
  local tabs = CD.trees(cid)
  if not tree or #tabs ~= 3 then return end
  local records = ask(part("Compendium"), "talents", tree)
  if not isTable(records) then return end
  local all, cells, panels = {}, {}, {}
  for _, t in ipairs(records) do
    if not isTable(t) or t.kind ~= "trait" or not (t.id and t.spell and t.name and t.max_rank) then return end
    local px, py = tonumber(t.pos_x), tonumber(t.pos_y)
    if not px or not py then return end
    local panel = px < 4000 and 1 or px < 8000 and 2 or 3
    local tab = tabs[panel]
    local x = (px - origins[panel]) / 600
    -- Two Warlock cells are ten units above their row on a 600-unit grid.
    local y = math.floor((py - 2130 + 300) / 600)
    if x < 0 or x > 3 or x % 1 ~= 0 or y < 0 or y > 6 or abs(py - 2130 - y * 600) > 10 then return end
    local cell = (panel - 1) * 28 + y * 4 + x
    if cells[cell] then return end
    cells[cell], panels[panel] = true, true
    if not hidden("spell", t.spell) then
      -- A point count is not a list of spell ranks. Rank links from the old
      -- Talent table are still handled by the legacy resolver.
      all[#all + 1] = { id = t.id, name = t.name, tree = tab.id, treeName = tab.name,
        order = tab.order or panel - 1, x = x, y = y, spell = t.spell, spells = { t.spell },
        max_rank = t.max_rank, mark = t.mark, current = true }
    end
  end
  if not (panels[1] and panels[2] and panels[3]) then return end
  sort(all, talentOrder)
  return all
end

local function current(cid)
  if not traitTree[cid] then return end
  fresh()
  cache.current = cache.current or {}
  if cache.current[cid] == nil then cache.current[cid] = readTraits(cid) or false end
  return cache.current[cid]
end

function CD.hasCurrentTalents(cid)
  return not not current(tonumber(cid))
end

function CD.currentTalents(cid, tree)
  cid = tonumber(cid)
  if not cid then return EMPTY end
  local rows = current(cid)
  if rows then return branch(rows, tree) end
  return CD.talents(cid, tree)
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

-- Body armour skill lines, heaviest first. Ignore shields and later training.
function CD.startArmour(cid)
  local skills = CD.skills(cid)
  for _, id in ipairs({293, 413, 414, 415}) do
    for _, s in ipairs(skills) do
      if s.start and s.skill == id then return s.name end
    end
  end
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

-- The trainer panel and the NPC's own lessons share exact rank levels
-- and proficiency links. Mail and Plate are skills, not spell book ranks.
local armourLesson = { [413] = 8737, [293] = 750 }
function CD.trainerMembers(cid)
  local members = CD.lessonMembers(cid)
  for _, skill in ipairs(CD.armour(cid)) do
    local id = armourLesson[skill.skill]
    if id and not members[id] and skill.min_level and not hidden("spell", id) then
      members[id] = { skillsClass = cid, name = skill.name, level = skill.min_level }
    end
  end
  return members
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

-- Only read lessons for a page that is actually open. Crafts.teachers builds
-- a complete reverse index in one call, so use small slices of trainer records.
function CD.abilityTeachers(id)
  fresh()
  local cr = part("Crafts")
  if not cr or not isFn(cr.teaches) then return {}, false end
  local scan = cache.teacherScan
  if not scan or scan.id ~= id or scan.cr ~= cr then
    scan = { id = id, cr = cr, ids = ask(cr, "trainerIds") or {}, at = 1, rows = {} }
    cache.teacherScan = scan
    function scan.step()
      for i = scan.at, math.min(scan.at + 7, #scan.ids) do
        local npc = scan.ids[i]
        local t = ask(cr, "trainer", npc)
        if t and t.kind == "class" and not hidden("creature", npc) then
          for _, lesson in ipairs(ask(cr, "teaches", npc) or EMPTY) do
            if lesson.spell == id then
              local person = CD.npc(npc)
              if person and person.name then
                scan.rows[#scan.rows + 1] = { id = npc, name = person.name, fee = lesson.fee, level = lesson.level }
              end
              break
            end
          end
        end
        scan.at = i + 1
      end
      return scan.at <= #scan.ids
    end
  end
  local busy = scan.at <= #scan.ids
  if busy then W().wait(scan) end
  return scan.rows, busy
end

-- every class's trainers and lessons, read once (about 290 trainers)
local function trainersAll()
  fresh()
  if cache.trainers then return cache.trainers end
  local t = { trainers = {}, lessons = {} }
  cache.trainers = t
  local Cr = part("Crafts")
  if not (Cr and isFn(Cr.trainerIds) and isFn(Cr.trainer) and isFn(Cr.teaches)) then
    t.missing = true
    return t
  end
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

function CD.racials(race, cid)
  local out = {}
  for _, r in ipairs(ask(part("Compendium"), "racials", tonumber(race)) or EMPTY) do
    if isTable(r) and r.spell and not hidden("spell", r.spell)
        and (not cid or not isTable(r.classes) or #r.classes == 0 or has(r.classes, cid)) then
      out[#out + 1] = r
    end
  end
  return out
end

-- the zone whose map holds a world position: of the zones (kind "zone") whose map rectangle holds it, the one where
-- it lies nearest the middle (zone rectangles overlap at their edges)
local function zoneAt(instance, north, west)
  local k = KDB()
  if not (tonumber(instance) and tonumber(north) and tonumber(west)) then return nil end
  if not (k and isFn(k.zones) and isFn(k.worldMap) and isFn(k.zone)) then return nil end
  local best, bestD
  for _, key in ipairs(ask(k, "zones") or EMPTY) do
    if type(key) == "string" and key:sub(1, 1) == "m" then
      local z = ask(k, "zone", key)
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

-- Keep the class associations even when every recorded point lies on one
-- map. A playable class with no start record must not inherit a sibling's.
function CD.starts(race, cid)
  race = tonumber(race)
  if not race then return EMPTY end
  fresh()
  cache.starts = cache.starts or {}
  local by = cache.starts[race]
  if not by then
    by = { all = {} }
    local points = {}
    local function add(rows, start)
      for _, z in ipairs(rows) do
        if z.map == start.map and (z.map or z.area == start.area) then return end
      end
      rows[#rows + 1] = start
    end
    local records = ask(part("Compendium"), "raceStart", race)
    for _, s in ipairs(isTable(records) and records or EMPTY) do
      if isTable(s) and tonumber(s.class) then
        local key = tostring(s.instance) .. ":" .. tostring(s.north) .. ":" .. tostring(s.west)
        if points[key] == nil then points[key] = zoneAt(s.instance, s.north, s.west) or false end
        local z = points[key]
        local start = { name = z and z.name or nil, map = z and z.map or nil, area = s.area, mark = s.mark or "~" }
        local class = tonumber(s.class)
        by[class] = by[class] or {}
        add(by[class], start)
        add(by.all, start)
      end
    end
    cache.starts[race] = by
  end
  if cid == nil then return by.all end
  return by[tonumber(cid)] or EMPTY
end

---------------------------------------------------------------------------------------------------------------
-- Class quests and class items: one scan of the Quests and Items parts, in slices
---------------------------------------------------------------------------------------------------------------
-- A quest or item belongs to the class when explicitly restricted to it.
-- The class gallery also includes the associated unrestricted dungeon series.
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
  local m = NS.Model
  local visibility = m and isFn(m.questVisibilityKey) and m.questVisibilityKey() or nil
  if not cache.scan or cache.scan.visibility ~= visibility then
    cache.scan = newScan()
    cache.scan.visibility = visibility
  end
  return cache.scan
end

local function restrictedClasses(list, nClasses)
  if not isTable(list) then return nil end
  if #list == 0 or #list >= nClasses then return nil end
  return list
end

-- ItemSparse.AllowableClass is open on both original dungeon sets. Each
-- tier 0 set shares four bonus spell IDs with its class-specific upgrade
-- (the unique best match in ItemSetSpell). Its original upgrade shares the
-- upgrade's name. Keep both IDs and all of their variants. This association
-- affects discovery only, never an item's actual class restriction.
local dungeonSeries = {
  -- class, tier 0, original tier 0.5, class-specific tier 0.5
  {1,189,511,1778}, {2,188,516,1673}, {3,186,515,1669},
  {4,184,512,1676}, {5,182,514,1675}, {7,187,519,1679},
  {8,181,517,1671}, {9,183,518,1681}, {11,185,513,1667},
}
local associated, tiers = {}, {}
for _, row in ipairs(dungeonSeries) do
  local cid, base, original, upgrade = row[1], row[2], row[3], row[4]
  associated[base], associated[original] = { cid }, { cid }
  tiers[base] = "Dungeon tier 0"
  tiers[original] = "Dungeon tier 0.5 · Original"
  tiers[upgrade] = "Dungeon tier 0.5 · Quest upgrade"
end
-- Each series has four pieces with recorded recipes for that profession.
-- Individual item sources are still taken from the recipe index.
for _, sid in ipairs({2098,2100,2104,2105}) do tiers[sid] = "Epic · Tailoring" end
for _, sid in ipairs({2102,2103,2106,2107,2108}) do tiers[sid] = "Epic · Blacksmithing" end
for _, sid in ipairs({2099,2101,2109,2110,2111,2112,2113,2114,2115}) do tiers[sid] = "Epic · Leatherworking" end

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
    s.questsMissing = not isTable(q.quests) and not isTable(q.questsH)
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
      local list = ok and isTable(v) and restrictedClasses(v[6], nClasses) or nil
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
        if f == "classes" then ci = i
        elseif f == "set" then s.si = i end
      end
      s.itemsMissing = not ci or not isTable(it.item) or not part("Items")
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
        local list = ok and isTable(v) and (restrictedClasses(v[s.ci], nClasses) or associated[v[s.si]]) or nil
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

-- One item's head for the Items tab, with set id and optional tier label.
function CD.item(id)
  local k = KDB()
  local it = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items or nil
  if not (it and isTable(it.item) and isFn(k.decode)) then return nil end
  local ok, v = pcall(k.decode, it.item[id])
  if not (ok and isTable(v)) then return nil end
  local f = isTable(it.fields) and it.fields.item or EMPTY
  local r, classes = { id = id }, nil
  for i, name in ipairs(f) do
    if name == "name" or name == "quality" or name == "class" or name == "subclass" or name == "item_level"
      or name == "required_level" or name == "icon" then r[name] = v[i]
    elseif name == "set" then r.setId = v[i]
    elseif name == "classes" then classes = v[i] end
  end
  r.tier = tiers[r.setId]
  if associated[r.setId] and not restrictedClasses(classes, #CD.classes()) then r.classSet = true end
  if NS.CompendiumItemIcons and (not r.icon or r.icon == 0 or r.icon == 134400) then
    r.icon = NS.CompendiumItemIcons[id]
  end
  r.itemLevel, r.reqLevel = r.item_level, r.required_level
  return r
end

return CD
