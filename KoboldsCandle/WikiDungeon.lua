-- Kobold's Candle: the Compendium's dungeon and raid pages (ticket M1-046, notes/wiki-dungeon.md). LOGIC ONLY: no game
-- call, no frame. Overview first (M1-202, prototype/places-brief.md).
-- WikiPage draws the model. The Map tab keeps floor, zoom and encounter.
-- The page kind "dungeon". Its id is the dungeon's ZONE KEY, the key Candle's zones, Model.placeHidden, SearchView and
-- WikiMap's links already use: "m306" (an original dungeon: "m" .. its zone's map number) or "d16597" (a dungeon new
-- in Forever: "d" .. its zone number). WikiDungeon.keyOf(id) also takes a number (the zone's map number 306, the
-- zone number 16597, or the game's instance id 289) and answers the key; the page is always opened by its key.
--
--   WikiDungeon.instances() -> { list = { rec }, byKey }   every open dungeon and raid (closed ones are left out:
--                                Model.placeHidden), rec = { key, name, kind, zoneNo, map (instance id), entrance }
--   WikiDungeon.keyOf(id) -> zone key | nil
--   WikiDungeon.gather(key, opts) -> d   what the page shows, plain data (opts.now: everything at once; tests)
--   WikiDungeon.model(d, opts) -> page model       the builder (pure)
--   WikiDungeon.landing(opts) -> page model         the section's own page (every open dungeon and raid)
--   WikiDungeon.scanStep()  one slice of the spawn scan (which creatures stand in each dungeon; their levels)
--   Registered page kinds: "dungeon" (id = zone key) and "dungeons" (the section's own page).
--
-- The variants (fix round 2026-12-13): "boss:<encounter>" the boss page (WDg.bossModel), "loot", "loot:b<encounter>",
-- "loot:n<creature>", "loot:o<object>" (a chest inside: the part's chestsIn) the Loot page (WDg.lootModel).
-- notes/wiki-dungeon.md.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WDg = NS.WikiDungeon or {}
NS.WikiDungeon = WDg

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, min = math.floor, math.min
local format, concat = string.format, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function WDx() return NS.WikiData end
local function WCx() return NS.WikiCreature end
local function Dun() return NS.Dungeon end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local DOT = " \194\183 "
local function try(fn, ...)
  if not isFn(fn) then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
  return nil
end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local p = try(k.part, name)
  return isTable(p) and p or nil
end
local function dbCall(name, ...)
  local D = NS.DB
  if not (isTable(D) and isFn(D[name])) then return nil end
  return try(D[name], ...)
end
local function dunCall(name, ...)
  local D = Dun()
  if not (isTable(D) and isFn(D[name])) then return nil end
  return try(D[name], ...)
end
local function nd() return W().noData() end

WDg.KIND, WDg.SECTION = "dungeon", "dungeons"
WDg.RANK = { [0] = "normal", [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }
WDg.SCAN_SLICE = 400          -- creature records looked at a slice by the spawn scan
WDg.LIST_KEEP = 30            -- seconds the spawn scan is kept after the player leaves the section
WDg.MAP_H = 230
WDg.FALLBACK_LABEL = "minimap"
WDg.LAND_NOTE = "Levels reflect the monsters inside. Battlegrounds are under PvP."
WDg.MAP_NOTE = "Squares mark bosses. A faint square means the boss could be on more than one floor."
WDg.FIGHT_NOTE = "Open an encounter to see its abilities."
  .. " Damage and timings: "
WDg.TRASH_NOTE = "Places: how many spawn points each has inside."
-- the original dungeons in the game's level order (Dungeon.ART's own order); the rest by name, raids last
local function plural(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end
local function bossWord(n) return n .. (n == 1 and " boss" or " bosses") end

---------------------------------------------------------------------------------------------------------------
-- The open dungeons and raids (read once: about 40 zone records, their boss lists and lockouts)
---------------------------------------------------------------------------------------------------------------

local inst
-- the raids known open (owner, 2026-12-12): without the Compendium part (its hidden list) no other raid is shown
WDg.OPEN_RAIDS = { m248 = true, d16597 = true, d16871 = true }
local function hiddenPlace(key)
  if not part("Compendium") and type(key) == "string" and not WDg.OPEN_RAIDS[key] then
    local z = dbCall("zone", key)
    if isTable(z) and z.kind == "raid" then return true end
  end
  local M = NS.Model
  if isTable(M) and isFn(M.placeHidden) then return try(M.placeHidden, key) == true end
  return W().hidden("place", key)
end
WDg.hiddenPlace = hiddenPlace

function WDg.instances()
  -- kept while the parts are the same (WikiClassData's fresh()): the list made before the Compendium part loaded hid
  -- by the open-raid rule alone and never asked its hidden list (wiring round, 2026-12-13)
  local of, maps = WDx().dataOf(), part("Maps")
  if inst and inst.of == of and inst.maps == maps then return inst end
  local list, by = {}, {}
  local keys = dbCall("zones")
  for _, k in ipairs(isTable(keys) and keys or EMPTY) do
    local z = dbCall("zone", k)
    if isTable(z) and (z.kind == "dungeon" or z.kind == "raid") and z.group ~= "unconfirmed" and type(k) == "string"
      and not hiddenPlace(k) then
      local a = dunCall("artEntry", k)
      local b = dbCall("dungeonBosses", k)
      local map = (isTable(a) and a.id) or (isTable(b) and tonumber(b.map)) or nil
      if not map then local t = dbCall("dungeonTiles", k) map = isTable(t) and tonumber(t.map) or nil end
      local e = isTable(z.entrance) and z.entrance or nil
      local name = type(z.name) == "string" and z.name ~= "" and z.name
      local rec = { key = k, name = name or (z.kind == "raid" and "Unnamed raid" or "Unnamed dungeon"),
        kind = z.kind, zoneNo = tonumber(k:match("^[md](%d+)$")),
        map = map, entrance = (e and tonumber(e.map)) and { map = tonumber(e.map), x = tonumber(e.x), y = tonumber(e.y) } or nil }
      local rank = 999
      for i, ae in ipairs(isTable(Dun()) and Dun().ART or EMPTY) do if isTable(a) and ae == a then rank = i end end
      rec.order = (z.kind == "raid" and 2000 or 0) + rank
      list[#list + 1] = rec
      by[k] = rec
    end
  end
  table.sort(list, function(x, y)
    if x.order ~= y.order then return x.order < y.order end
    return x.name < y.name
  end)
  inst = { list = list, byKey = by, of = of, maps = maps }
  return inst
end
local chestLabels
function WDg.forget() inst, chestLabels = nil, nil end

function WDg.keyOf(id)
  local I = WDg.instances()
  if type(id) == "string" then
    if I.byKey[id] then return id end
    id = tonumber(id)
  end
  if type(id) ~= "number" then return nil end
  if I.byKey["m" .. id] then return "m" .. id end
  if I.byKey["d" .. id] then return "d" .. id end
  for _, r in ipairs(I.list) do if r.map == id then return r.key end end
  return nil
end

-- a zone's name by its map number (the door's zone): Candle's zone record "m<map>"
local function zoneName(map)
  local z = map and dbCall("zone", "m" .. tostring(map)) or nil
  return isTable(z) and type(z.name) == "string" and z.name or nil
end
WDg.zoneName = zoneName

-- the lockout and the players (the Compendium part's lockouts: the owner's ruling M1-052-D1, raids weekly and seen by
-- him in game, dungeons none) -> text | nil, players | nil
-- The text (M1-203, the picked pictures' "Lockout  Weekly" and "Lockout  None"): a word per row, from the row's own
-- reset alone: none "None", seven days "Weekly", one day "Daily", another count "Every N days". A row that resets
-- with no count of days says nothing, and with no word at all the page says "no data yet": never a guess. No mark of
-- where a row came from is read. The Group line beside it has the players, so the word carries no count of its own.
-- Players (fix round of the wiring review, 2026-12-13): a dungeon's normal-mode lockout row (reset 0) first; the
-- part's maxPlayers only for a raid (Onyxia's Lair 40); else any row's max_players; else nil ("no data yet"). kind: "dungeon" | "raid"
-- (looked up by map when not given). Since the part's fifth round maxPlayers IS the group size (a dungeon's
-- normal-mode row, a raid's Map.MaxPlayers; nil for Hyjal Summit and The Barrow Deeps): on 2026121308 both ways give
-- the same for all 31 open instances (26 dungeons 5, Blackrock Spire and Krol'dok Stronghold 10, Onyxia's Lair 40,
-- Hyjal Summit and The Barrow Deeps no data yet), so the row stays first and an older part's cap is never shown.
local function resetWord(l)
  if (tonumber(l.reset) or 0) == 0 then return "None" end
  local days = tonumber(l.reset_days)
  if not days or days <= 0 then return nil end
  if days == 7 then return "Weekly" end
  if days == 1 then return "Daily" end
  return "Every " .. days .. " days"
end
function WDg.lockout(map, kind)
  local C = part("Compendium")
  if not kind and map then
    for _, r in ipairs(WDg.instances().list) do if r.map == map then kind = r.kind break end end
  end
  local L = (C and isFn(C.lockouts) and map) and try(C.lockouts, map) or nil
  local normal
  for _, l in ipairs(isTable(L) and L or EMPTY) do
    if isTable(l) and (tonumber(l.reset) or 0) == 0 and tonumber(l.max_players) and not normal then normal = tonumber(l.max_players) end
  end
  local mp = (kind == "raid" and C and isFn(C.maxPlayers) and map) and tonumber((try(C.maxPlayers, map))) or nil
  local players = normal or mp
  if not isTable(L) or #L == 0 then return nil, players end
  local out, said = {}, {}
  for _, l in ipairs(L) do
    if isTable(l) then
      players = players or tonumber(l.max_players)
      local word = resetWord(l)
      if word and not said[word] then said[word] = true out[#out + 1] = word end
    end
  end
  return #out > 0 and concat(out, "; ") or nil, players
end

-- Apply the same Settings, log and completion exceptions to directory counts and overview links.
function WDg.questIds(key, env)
  local z = dbCall("zone", key)
  local out = {}
  env = env or try(NS.env)
  for _, id in ipairs(isTable(z) and isTable(z.quests) and z.quests or EMPTY) do
    if not W().hidden("quest", id, env) then out[#out + 1] = id end
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The spawn scan: which creatures stand in each dungeon (the Quests part's spawn points on the dungeon's zone number),
-- read in slices, kept while the player is in this section. The level range is the prototype's rule (export_db.py:
-- hostile, normal or elite, level 2 to 62, at least 5 creatures; the 15th and 85th in a hundred), marked "~".
---------------------------------------------------------------------------------------------------------------

local SC = { done = false, pos = 1 }
WDg.scanState = SC
function WDg.resetScan() SC.done, SC.pos, SC.keys, SC.want, SC.on, SC.levels, SC.missing, SC.of = false, 1, nil, nil, nil, nil, nil, nil end
WDg.resetScan()
-- the scan read hidden() and the instance list as they were: kept while the data is the same (NS.WikiData.stale, the
-- one check; fix round of the wiring review: it survived the part's arrival)
local function scanFresh()
  if SC.of ~= nil and WDx().stale(SC) then WDg.resetScan() end
end
WDg.scanFresh = scanFresh

local function levelsOf(rows)
  local lv = {}
  for _, r in ipairs(rows) do
    local l = tonumber(r.minLevel)
    if not r.side and l and l > 1 and l < 63 and (tonumber(r.rank) or 0) <= 1 then lv[#lv + 1] = l end
  end
  if #lv < 5 then return nil end
  table.sort(lv)
  local n = #lv
  return { lo = lv[floor(n * 0.15) + 1], hi = lv[min(n, floor(n * 0.85) + 1)] }
end

function WDg.scanStep()
  scanFresh()
  if SC.done then return false end
  local k = KDB()
  local raw = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
  local WD = WDx()
  if not raw or not isTable(raw.npcs) or not (WD and isFn(WD.head)) then
    SC.done, SC.missing, SC.on, SC.levels = true, true, {}, {}
    return false
  end
  if not SC.keys then
    local keys, seen = {}, {}
    for id in pairs(raw.npcs) do keys[#keys + 1] = id seen[id] = true end
    for id in pairs(isTable(raw.npcsH) and raw.npcsH or EMPTY) do if not seen[id] then keys[#keys + 1] = id end end
    SC.keys, SC.want, SC.on, SC.of = keys, {}, {}, WD.dataOf()
    for _, r in ipairs(WDg.instances().list) do if r.zoneNo then SC.want[tostring(r.zoneNo)] = r.zoneNo end end
    return true
  end
  local keys = SC.keys
  local stop = min(#keys, SC.pos + WDg.SCAN_SLICE - 1)
  for i = SC.pos, stop do
    local id = keys[i]
    local s = raw.npcs[id] or (isTable(raw.npcsH) and raw.npcsH[id])
    local a = type(s) == "string" and s:find(",{", 1, true) or nil       -- the spawns: the first table of the record
    local block = a and s:match("^%b{}", a + 1) or nil
    if block then
      local h
      for m, pts in block:gmatch("(%d+):(%b[])") do
        local zn = SC.want[m]
        if zn then
          h = h or WD.head(s, 6)
          if type(h[1]) == "string" and not W().hidden("creature", id) then
            local n = select(2, pts:gsub("%[%-?[%d%.]+,", ""))
            local l = SC.on[zn] or {}
            l[#l + 1] = { id = id, name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5],
              side = h[6], points = n }
            SC.on[zn] = l
          end
        end
      end
    end
  end
  SC.pos = stop + 1
  if SC.pos > #keys then
    SC.keys = nil
    SC.levels = {}
    for zn, rows in pairs(SC.on) do
      table.sort(rows, function(x, y) if x.points ~= y.points then return x.points > y.points end return x.id < y.id end)
      SC.levels[zn] = levelsOf(rows)
    end
    SC.done = true
    return false
  end
  return true
end
function WDg.scanAll() while WDg.scanStep() do end end

---------------------------------------------------------------------------------------------------------------
-- A page visit's work: the bosses' creatures (WikiMap.bossNpcs: one name scan), the spawn scan, then each boss
-- creature's facts (WikiData: drops, measured health). Kept per key while the page is shown; leaving cancels it.
---------------------------------------------------------------------------------------------------------------

local jobs = {}
WDg.jobs = jobs

-- in the fights' order when the Compendium part gives it (its bossOrder, fifth round: the client's
-- DungeonEncounter.OrderIndex, as the prototype sorts), else the Maps part's list order; numbered again either way
local function bossRows(key)
  local l = dunCall("bossList", key)
  local rows = isTable(l) and isTable(l.rows) and l.rows or {}
  local WD = WDx()
  if isTable(WD) and isFn(WD.orderBosses) then try(WD.orderBosses, rows) end
  return rows
end
WDg.bossRows = bossRows

-- A chest the data has no name for is never "object 169243" on screen (M1-204): a boss's own chest carries the boss's
-- name ("The Seven's Chest", written as the data writes "The Prince's Chest"); any other is "Unnamed Chest"
-- (WDg.chestsOf numbers them when a dungeon has several)
local UNNAMED = "Unnamed Chest"
local function chestName(id, name, boss)
  if type(name) == "string" and name ~= "" and name ~= ("object " .. tostring(id)) then return name end
  return type(boss) == "string" and (boss .. "'s Chest") or UNNAMED
end
WDg.chestName = chestName

-- The chest a boss row's loot is in (the Compendium part's bossChests, fifth round), through WikiData: chests
-- ({ { id, name } }), rows (their drops, left-out items out) | nil when the fight's loot is its creature's
function WDg.bossChestDrops(r)
  local WD = WDx()
  if not (isTable(r) and isTable(WD) and isFn(WD.bossChests) and isFn(WD.objectDrops)) then return nil end
  local chests, rows, seen = {}, {}, {}
  for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do
    for _, o in ipairs(try(WD.bossChests, e) or EMPTY) do
      if tonumber(o) and not seen[o] and not W().hidden("object", o) then
        seen[o] = true
        local contents = try(WD.objectDrops, o) or EMPTY
        chests[#chests + 1] = { id = o, name = chestName(o, try(WD.objectName, o), r.name), rows = contents }
        for _, d in ipairs(contents) do rows[#rows + 1] = d end
      end
    end
  end
  if #chests == 0 then return nil end
  return chests, rows
end
-- a boss's kill drops and its chest's in one list, one line per item (the kill line kept), highest chance first
function WDg.withChest(kill, chest)
  if not (isTable(chest) and #chest > 0) then return kill end
  local out, have = {}, {}
  for _, x in ipairs(isTable(kill) and kill or EMPTY) do out[#out + 1] = x have[x.item] = true end
  for _, x in ipairs(chest) do
    if x.item and not have[x.item] then out[#out + 1] = x have[x.item] = true end
  end
  local S = isTable(WDx()) and WDx().sorts
  if isTable(S) and isFn(S.byChance) then pcall(table.sort, out, S.byChance) end
  return out
end

-- Encounter titles sometimes differ from creature names. These IDs are only
-- fallbacks for a missing link, never replacements for the database's own
-- record. Keep the original encounter number and name for navigation.
local encounterMembers = {
  -- Alternate spelling of the same Blackfathom fight on another difficulty.
  [2914] = { 6243 }, -- Gelihast
  -- These combat-log names differ from the encounter names. Verified by
  -- the matching fight positions and kill counts across two builds each.
  [3355] = { 250660 }, -- The Butcher: The Baron
  [3495] = { 261316 }, -- Infurnus: Magmatus
  -- Krol'dok: same instance, matching kill counts and builds.
  [3451] = { 258968 }, -- Overlord Mugg
  [3453] = { 259281 }, -- War Handler Ashka
  -- Four Deathless opponents recorded together in The Drowned City.
  [3478] = { 260202, 268476, 268477, 268478 },
  -- Time-Lost Battalion, build 71427. Both recorded fight positions match
  -- Vaelorian. Basaltus and Astraea were the only other level 63 attackers
  -- within 90 yards, with 14 and 12 spawns, two deaths each in two kills.
  [3339] = { 250081, 250080, 261790 },
  -- Hyjal: client creature names and titles, quest objectives 93314 and 99602.
  [3340] = { 257638, 250071 }, -- Sylvestris Dusksong and Stormwraith
  [3341] = { 249787 }, -- Anara Chillwind, Priestess of the Eclipse
  [3345] = { 250075 }, -- Gharalis the Abyssal
  [3346] = { 250077 }, -- Kathris
  [3349] = { 250079 }, -- Valdrus Blackthorne, The Wild King
}
local encounterHelpers = { [2742] = 642, [2747] = 636 }
local function helperOf(id)
  local helper = encounterHelpers[id]
  if helper and not W().hidden("creature", helper) then return helper end
end
WDg.encounterQuest = { [1084] = 7509 }

-- The guide also includes a small set of measured actors missing from the
-- creature directory. These can have names and casts but no creature page.
local memberNames = {
  [250071] = "Stormwraith", [249787] = "Anara Chillwind", [250075] = "Gharalis the Abyssal",
}
local function supplementalName(npc)
  local data = NS.CompendiumStopsData
  return memberNames[npc] or (data and data.names and data.names[npc])
end

local function combatOf(npc, extra)
  if extra and extra.combat and #extra.combat > 0 then return extra end
  local data = NS.CompendiumStopsData
  local v = data and data.vitals and data.vitals[npc]
  if not v then return extra end
  return { combat = { { level = v[1], health = { v[2], v[3] } } } }
end

function WDg.melee(npc, measured)
  if measured and measured.melee then return measured.melee end
  local data = NS.CompendiumStopsData
  local range = data and data.melee and data.melee[npc]
  if not range then return end
  local text = W().num(range[1])
  if range[2] and range[2] ~= range[1] then text = text .. " to " .. W().num(range[2]) end
  return text .. " a hit"
end

-- One roster for guide, loot, objectives and individual boss pages. Helpers
-- (e.g. Sneed's Shredder) can cast in a fight but do not own its loot.
function WDg.membersOf(row, primary)
  local ids, seen, C = {}, {}, part("Compendium")
  local function add(id)
    id = tonumber(id)
    if not id or seen[id] or W().hidden("creature", id) then return end
    ids[#ids+1], seen[id] = id, true
  end
  add(primary or row.npc)
  if C then
    local tied
    for _, enc in ipairs(row.ids or { row.id }) do
      local npc = try(C.bossNpc, enc)
      if npc then
        tied = true
        add(npc)
        local members = try(C.bossNpcs, enc)
        if isTable(members) and members[1] == npc then
          for _, id in ipairs(members) do add(id) end
        end
      end
    end
    local known = encounterMembers[row.id]
    if not tied and known and (#ids == 0 or ids[1] == known[1]) then
      for _, id in ipairs(known) do add(id) end
    end
  end
  return ids
end

local function resolveNpcs(job)
  local rec = job.rec
  local names, encs, matched = {}, {}, {}
  job.members = {}
  for _, r in ipairs(job.bosses) do
    local ids = WDg.membersOf(r)
    job.members[r.id] = ids
    if ids[1] then
      matched[r.name] = ids[1]
    else
      names[#names + 1] = r.name
      encs[r.name] = isTable(r.ids) and r.ids or r.id
    end
  end
  job.npcs = matched
  -- No full creature-name scan when every encounter has a verified ID.
  if #names == 0 then return end
  local maps = {}
  if rec.zoneNo then maps[#maps + 1] = rec.zoneNo end
  if rec.map and rec.map ~= rec.zoneNo then maps[#maps + 1] = rec.map end
  -- the dungeon's floors are maps of its own (Blackrock Depths' 243, Dire Maul's 235 to 240): the data's painted
  -- floors carry their map ids; the door's map is a lesser match (WikiMap.bossNpcs)
  local fr = rec.map and dbCall("dungeonFloors", rec.map) or nil
  local seen = {}
  for _, m in ipairs(maps) do seen[m] = true end
  for _, f in ipairs(isTable(fr) and isTable(fr.floors) and fr.floors or EMPTY) do
    local u = isTable(f) and tonumber(f.ui) or nil
    if u and not seen[u] then seen[u] = true maps[#maps + 1] = u end
  end
  maps.door = rec.entrance and rec.entrance.map or nil
  local WM = NS.WikiMap
  local got = (#names > 0 and isTable(WM) and isFn(WM.bossNpcs)) and try(WM.bossNpcs, names, maps, encs) or nil
  for _, r in ipairs(job.bosses) do
    local npc = isTable(got) and got[r.name]
    if npc and not matched[r.name] and not W().hidden("creature", npc) then
      matched[r.name], job.members[r.id][1] = npc, npc
    end
  end
end

-- the bosses' facts one creature at a time (WikiData keeps at most WD.PENDING pages waiting and drops the oldest)
local function askNext(job, now)
  local WD = WDx()
  job.facts = job.facts or {}
  if not (WD and isFn(WD.creature)) then job.asked = true return end
  if not job.order then
    job.order, job.i = {}, 0
    local seen = {}
    for _, r in ipairs(job.bosses) do
      for _, npc in ipairs(job.members[r.id]) do
        if not seen[npc] then seen[npc] = true job.order[#job.order + 1] = npc end
      end
    end
  end
  job.i = job.i + 1
  local npc = job.order[job.i]
  if not npc then job.asked, job.cur = true, nil return end
  local side = isTable(WCx()) and isFn(WCx().side) and WCx().side() or "A"
  job.cur = WD.creature(npc, { side = side, now = now })
  job.facts[npc] = job.cur
end
local function askFacts(job, now) while not job.asked do askNext(job, now) end end

local function factsReady(job)
  for _, f in pairs(job.facts or EMPTY) do
    if isTable(f) and not (f.ready or f.cancelled or f.dropped) then return false end
  end
  return true
end

local dropTable
local function jobDone(job)
  return job.cancelled or (job.npcs ~= nil and SC.done and job.asked and factsReady(job) and (not job.overview or job.drops ~= nil))
end

local function newJob(rec)
  local job = { rec = rec, bosses = bossRows(rec.key) }
  job.work = {
    sharedAcrossTabs = true,
    step = function()
      if job.cancelled then return false end
      if not job.npcs then resolveNpcs(job) return true end
      if not SC.done then WDg.scanStep() return true end
      local cur = job.cur
      if cur and not (cur.ready or cur.cancelled or cur.dropped) then
        local WD = WDx()
        if WD and isFn(WD.step) then WD.step() end
        return true
      end
      if not job.asked then askNext(job) return true end
      if not factsReady(job) then return true end
      if job.overview and not job.drops then
        job.read = job.read or dropTable(WDg.gather(rec.key, { job = job }))
        job.drops = job.read()
        if not job.drops then return true end
        job.read = nil
      end
      return false
    end,
    done = function() return jobDone(job) end,
    cancel = function()
      job.cancelled = true
      if jobs[rec.key] == job then jobs[rec.key] = nil end
      local WD = WDx()
      for _, f in pairs(job.facts or EMPTY) do if WD and isFn(WD.cancel) then pcall(WD.cancel, f) end end
    end,
  }
  return job
end
WDg.newJob = newJob

---------------------------------------------------------------------------------------------------------------
-- Gathering: what the page shows, as plain data (the builder words it)
---------------------------------------------------------------------------------------------------------------

-- the prototype's floor words: "floor 2", "floor 1, 2, 3 or 4"
local function floorList(fs)
  if #fs == 1 then return "floor " .. fs[1] end
  local head = {}
  for i = 1, #fs - 1 do head[i] = tostring(fs[i]) end
  return "floor " .. concat(head, ", ") .. " or " .. fs[#fs]
end
-- os: the other picture set the page draws (WDg.otherSet), whose floors carry the boss's place
local function placeText(r, os)
  local b = isTable(r.boss) and r.boss or EMPTY
  local p = isTable(b.floorPlace) and b.floorPlace or (isTable(b.place) and b.place or nil)
  local text = r.note or ((r.placed or p) and "on map" or nil)
  if os and isTable(b.floorPlace) and isTable(b.floorPlace.floors) then
    local fs = {}
    for _, n in ipairs(b.floorPlace.floors) do
      for i, f in ipairs(os.floors) do if f.n == n then fs[#fs + 1] = i end end
    end
    table.sort(fs)
    if #fs > 0 then text = floorList(fs) end
  end
  return text
end
WDg.placeText = placeText

local function loggedText(encounter)
  local C = part("Compendium")
  local e = (C and isFn(C.encounter) and encounter) and try(C.encounter, encounter) or nil
  if not isTable(e) or not tonumber(e.pulls) then return nil end
  local pulls = W().num(e.pulls) .. " pulls"
  return tonumber(e.kills) and (W().num(e.kills) .. " kills of " .. pulls) or pulls
end

-- The painted floors of ANOTHER picture set (M1-046 fix round). The data (KoboldDB_Maps' dungeonFloors) gives each
-- painted floor's box by its picture folder; Candle's art (Dungeon.ART) draws one folder. When none of Candle's
-- floors has a box in the data and the data's boxes are of another folder of the same dungeon, the page draws
-- the data's own set, with its marks. -> { folder, name, art, map, entry,
-- floors = { { n = the data's floor index, floor = the folder's floor number } } } | nil
function WDg.otherSet(key)
  local D = Dun()
  local a = dunCall("artEntry", key)
  if not (isTable(a) and isTable(D) and isFn(D.artPath)) then return nil end
  local fit = dunCall("floorFit", key)
  if isTable(fit) and isTable(fit.data) and next(fit.data) ~= nil then return nil end   -- Candle's own floors fit
  local rec = dbCall("dungeonFloors", a.id)
  if not (isTable(rec) and isTable(rec.floors)) then return nil end
  local folder, list = nil, {}
  for n, f in ipairs(rec.floors) do
    if isTable(f) and f.other and type(f.art) == "string" and f.art ~= a.folder and tonumber(f.floor)
      and tonumber(f.w) and tonumber(f.h) then
      folder = folder or f.art
      if f.art == folder then list[#list + 1] = { n = n, floor = tonumber(f.floor) } end
    end
  end
  if #list == 0 then return nil end
  local ent = { folder = folder, name = a.name, key = a.key }
  -- the client must know the set's pictures (the same file test as Candle's own floors)
  if isFn(D.artFloorKnown) and try(D.artFloorKnown, ent, list[1].floor) ~= true then return nil end
  return { folder = folder, name = a.name, art = a.key, map = a.id, entry = ent, floors = list }
end

local function otherArt(os, i, zoneKey)
  local f = os.floors[i]
  if not f then return nil end
  local D = Dun()
  local tiles = {}
  for k = 1, 12 do tiles[k] = D.artPath(os.entry, f.floor, k) end
  return { art = os.art, name = os.name, zoneKey = zoneKey, floor = i, floors = #os.floors, painted = #os.floors,
    file = f.floor, tiles = tiles, w = D.ART_W, h = D.ART_H, other = os.folder }
end

-- the floors: Candle's painted floors (and the minimap view when the data has one), or one map of minimap pieces for
-- a dungeon new in Forever; per floor the boss marks. -> { info, n, options, marks = { [i] = list } } | nil (no art)
local function floorsOf(key, orderOf)
  local info = dunCall("artFor", key)
  if not isTable(info) then return nil end
  local n = tonumber(info.floors) or 1
  local fl = { info = info, n = n, marks = {}, sure = {} }
  local function add(i, list)
    local out, sure = {}, 0
    for _, mk in ipairs(isTable(list) and list or EMPTY) do
      local no = orderOf[mk.id]
      if not no then for _, e in ipairs(isTable(mk.ids) and mk.ids or EMPTY) do no = no or orderOf[e] end end
      out[#out + 1] = { x = mk.x, y = mk.y, text = no or "?", unsure = mk.floorUnsure == true, name = mk.name, id = mk.id }
      if not mk.floorUnsure then sure = sure + 1 end
    end
    fl.marks[i], fl.sure[i] = out, sure
  end
  local os = WDg.otherSet(key)
  if os then
    -- the data's own picture set, then Candle's minimap view when it has one
    fl.other = os
    fl.n = #os.floors + (info.fallback and 1 or 0)
    for i, f in ipairs(os.floors) do
      local spots = dbCall("dungeonBossFloorSpots", os.map, f.n)
      local list = {}
      for _, s in ipairs(isTable(spots) and spots or EMPTY) do
        local b = isTable(s) and s.boss or nil
        local x, y = tonumber(s.x), tonumber(s.y)
        if isTable(b) and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
          list[#list + 1] = { id = b.id, ids = b.ids, name = b.name, x = x, y = y, floorUnsure = s.unsure == true }
        end
      end
      add(i, list)
    end
    if info.fallback then
      local fb = dunCall("fallbackBossMarks", key)
      add(fl.n, isTable(fb) and fb.marks or nil)
    end
    return fl
  end
  if tostring(info.key):match("^t%d+$") then
    local bm = dunCall("bossMarks", key)
    add(1, isTable(bm) and bm.marks or nil)
  else
    for i = 1, n do
      if info.fallback and i == n then
        local fb = dunCall("fallbackBossMarks", key)
        add(i, isTable(fb) and fb.marks or nil)
      else
        local fm = dunCall("floorBossMarks", key, i)
        add(i, isTable(fm) and fm.marks or nil)
      end
    end
  end
  return fl
end

-- d = { key, rec, name, kind, entrance = { map, x, y, zone }, lockout, players, levels = { lo, hi } | nil,
--   levelsWait, bosses = { { order, name, id, npc, level, place, health, logged, drops (rows), dropsWait } },
--   bossesWait, floors = floorsOf | nil, floor = the shown one, trash = rows | nil, trashWait, quests = ids }
function WDg.gather(key, opts)
  opts = isTable(opts) and opts or {}
  local rec = WDg.instances().byKey[key]
  if not rec then return nil end
  scanFresh()
  local job = opts.job
  if not job then
    job = newJob(rec)
    if opts.now then
      resolveNpcs(job)
      WDg.scanAll()
      askFacts(job, true)
    end
  end
  local d = { key = key, rec = rec, name = rec.name, kind = rec.kind, job = job }
  if rec.entrance then
    d.entrance = { map = rec.entrance.map, x = rec.entrance.x, y = rec.entrance.y, zone = zoneName(rec.entrance.map) }
  end
  d.lockout, d.players = WDg.lockout(rec.map, rec.kind)
  if SC.done then d.levels = rec.zoneNo and SC.levels and SC.levels[rec.zoneNo] or nil else d.levelsWait = true end
  -- the bosses in the game's order
  local orderOf = {}
  local npcSet = {}
  d.bosses = {}
  local os = WDg.otherSet(key)
  for _, r in ipairs(job.bosses) do
    local npc = job.npcs and job.npcs[r.name] or nil
    local b = { order = r.order, name = r.name, id = r.id, npc = npc, place = placeText(r, os), logged = loggedText(r.id),
      key = key, ids = r.ids, helper = helperOf(r.id),
      members = (job.members and job.members[r.id]) or { npc } }
    for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do orderOf[e] = r.order end
    if npc then
      local rr = dbCall("npc", npc)
      if isTable(rr) then
        b.level = W().levels(rr.minLevel, rr.maxLevel)
        b.minLevel, b.maxLevel = tonumber(rr.minLevel) or tonumber(rr.maxLevel), tonumber(rr.maxLevel) or tonumber(rr.minLevel)
      end
      local WC = WCx()
      local byItem = {}
      for _, member in ipairs(b.members) do
        npcSet[member] = true
        local f = job.facts and job.facts[member]
        if isTable(f) and WC then
          for _, g in ipairs(WC.dropGroups(f.drops)) do
            if g.how == "kill" then
              if #b.members == 1 then b.drops = g.rows
              else
                -- The guide lists each item once. Show the best recorded
                -- chance with its actual holder, never a sum. The encounter
                -- and All drops keep the other sources for the same item.
                b.drops, b.holders = b.drops or {}, b.holders or {}
                for _, row in ipairs(g.rows) do
                  local at = byItem[row.item] or (#b.drops+1)
                  local current = b.drops[at]
                  if not current or (row.chance or -1) > (current.chance or -1) then
                    byItem[row.item], b.drops[at], b.holders[row] = at, row, member
                  end
                end
              end
            end
          end
          if member == npc then
            local x = combatOf(npc, WC.extra(f))
            local me = WC.measured(x)
            b.health, b.melee = me.healthBox or me.health, WDg.melee(npc, me)
            local combat = x and x.combat
            local level = combat and #combat == 1 and tonumber(combat[1].level)
            if not b.level and level and level > 0 then
              b.minLevel, b.maxLevel, b.level = level, level, tostring(level)
            end
          end
          if not (f.ready or f.cancelled or f.dropped) then b.dropsWait = true end
        elseif not job.asked then b.dropsWait = true end
      end
    end
    -- a fight whose loot is in a chest (the part's bossChests: The Seven, King Gordok, Prince Tortheldrin): the
    -- chest's drops are the boss's too (the prototype's bossDrops gives a boss's loot in one list)
    local chests, chestRows = WDg.bossChestDrops(r)
    if chests then
      b.chests = chests
      b.drops = WDg.withChest(b.drops, chestRows)
    end
    d.bosses[#d.bosses + 1] = b
  end
  d.bossesWait = job.npcs == nil
  -- the map
  d.floors = floorsOf(key, orderOf)
  if d.floors then
    -- M1-203: the one painted floor a boss's mark stands on (the minimap view is not a floor), for a boss whose
    -- place has no words of its own: the Bosses table then says "1" where the Map tab says "Floor 1"
    local fl = d.floors
    for _, b in ipairs(d.bosses) do
      local on, count = nil, 0
      b.floors = {}
      for n = 1, fl.n do
        if not (fl.info.fallback and n == fl.n) then
          for _, mk in ipairs(fl.marks[n] or EMPTY) do
            if mk.text == b.order then
              on, count, b.floors[n] = n, count + 1, true
              break
            end
          end
        end
      end
      b.floorNo = count == 1 and on or nil
    end
    local pick = tonumber(opts.floor)
    -- The Guide starts on encounter one. Subsequent floor choices, including
    -- an explicit selection restored with Back, always take precedence.
    if not pick and opts.guide and d.bosses[1] then pick = d.bosses[1].floorNo end
    if not (pick and pick == floor(pick) and pick >= 1 and pick <= d.floors.n) then
      -- the prototype's rule over its painted floors (the most sure marks, then the most marks); the minimap view
      -- (not in the prototype) only when no painted floor has a mark
      local last = d.floors.n
      if d.floors.info.fallback and last > 1 then
        for i = 1, last - 1 do if #(d.floors.marks[i] or EMPTY) > 0 then last = last - 1 break end end
      end
      pick = 1
      for i = 2, last do
        local a, b = d.floors.sure[i] or 0, d.floors.sure[pick] or 0
        if a > b or (a == b and #(d.floors.marks[i] or EMPTY) > #(d.floors.marks[pick] or EMPTY)) then pick = i end
      end
    end
    d.floor = pick
    local os = d.floors.other
    if os and pick <= #os.floors then d.art = otherArt(os, pick, key)
    elseif os then d.art = dunCall("artMap", d.floors.info.key, (tonumber(d.floors.info.floors) or pick), key)
    else d.art = dunCall("artMap", d.floors.info.key, pick, key) end
  end
  -- monsters inside (not a boss's creature)
  if SC.done then
    d.trash = {}
    for _, r in ipairs(rec.zoneNo and SC.on and SC.on[rec.zoneNo] or EMPTY) do
      if not npcSet[r.id] then d.trash[#d.trash + 1] = r end
    end
  else d.trashWait = true end
  d.quests = WDg.questIds(key)
  if opts.now then
    local read = dropTable(d)
    repeat job.drops = read() until job.drops
  end
  return d
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once)
---------------------------------------------------------------------------------------------------------------

local function lv(r) return r.level or nd() end
WDg.BOSS_COL = {
  no = { key = "order", title = "No.", kind = "number", width = 36, align = "RIGHT" },
  boss = { key = "name", title = "Boss", kind = "link", min = 150, flex = 1 },   -- every boss opens its boss page
  level = { key = "level", title = "Level", kind = "number", width = 70, align = "RIGHT", text = lv },
  place = { key = "place", title = "Place", min = 110, flex = 0.6, text = function(r) return r.place or nd() end },
}
local BC = WDg.BOSS_COL
WDg.BOSS_COLUMNS = { BC.no, BC.boss, BC.level, BC.place }
WDg.BOSS_COLUMNS_BARE = { BC.no, BC.boss }
WDg.FIGHT_COLUMNS = { BC.no, BC.boss,
  { key = "health", title = "Health", min = 110, flex = 0.5, align = "RIGHT", text = function(r) return r.health or nd() end },
  { key = "logged", title = "Logged", min = 120, flex = 0.5, text = function(r) return r.logged or nd() end },
}
WDg.TRASH_COLUMNS = {
  { key = "name", title = "Monster", kind = "link", min = 160, flex = 1 },
  { key = "level", title = "Level", kind = "number", width = 70, align = "RIGHT", value = function(r) return r.minLevel end,
    text = function(r) return W().levels(r.minLevel, r.maxLevel) or nd() end },
  { key = "rank", title = "Rank", width = 70, text = function(r) return WDg.RANK[tonumber(r.rank) or 0] or nd() end },
  { key = "points", title = "Places", kind = "number", width = 56, align = "RIGHT" },
}
WDg.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 118, flex = 1.4 },
  { key = "level", title = "Level", kind = "number", width = 48 },
  { key = "minimum", title = "Min", kind = "number", width = 38 },
  { key = "from", title = "Starts with", kind = "link", min = 96, flex = 1 },
  { key = "startZone", title = "Start zone", kind = "link", min = 86, flex = .8 },
  { key = "turn", title = "Turn in to", kind = "link", min = 96, flex = 1, drop = 1 },
  { key = "side", title = "Side / limit", width = 83, drop = 2 },
}
WDg.LAND_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 156, flex = 1 },
  { key = "type", title = "Type", width = 68 },
  { key = "levels", title = "Levels", width = 62, align = "RIGHT", value = function(r) return r.lo end,
    text = function(r) return r.levelText or "" end },
  { key = "players", title = "Players", kind = "number", width = 60, align = "RIGHT" },
  { key = "zone", title = "Zone", min = 118, flex = 0.8 },
  { key = "door", title = "Door at", width = 76, drop = 1 },
  { key = "bosses", title = "Bosses", kind = "number", width = 56, align = "RIGHT" },
  { key = "quests", title = "Quests", kind = "number", width = 56, align = "RIGHT" },
}
-- a boss row opens its boss page (a variant of the dungeon page keyed by the encounter; the prototype's dungeons:2)
local function bossLink(r) return r.key and r.id and { kind = "dungeon", id = r.key, variant = "boss:" .. r.id } or nil end
WDg.bossLink = bossLink
local function creatureLink(r) return { kind = "creature", id = r.id } end
local function questLink(r, key)
  if key == "from" then return r.fromLink end
  if key == "turn" then return r.turnLink end
  if key == "startZone" then return r.startMap and { kind = "place", id = r.startMap } end
  return { kind = "quest", id = r.quest }
end
local function itemLink(r) return { kind = "item", id = r.item } end
-- (M1-204 review) A drop row's item link carries the row's own source (source = { holder, id, how }), so the item
-- page opens its "Where to get it" list on that creature or chest (Wiki.from; WikiPage's dropRows). A row whose
-- holder is not known for sure (a chest's line merged into a boss's list) carries none.
local function sourcedLink(item, holder, id, how)
  local l = { kind = "item", id = item }
  if (holder == "creature" or holder == "object") and tonumber(id) and (holder == "object" or how ~= "object") then
    l.source = { holder = holder, id = tonumber(id), how = how or "kill" }
  end
  return l
end
local function itemOf(r) return r.item end
-- (M1-232) The source one of a boss's own drop rows stands for: the boss's creature, or the chest of the fight that
-- holds the row (The Seven's Chest). The Bosses row's featured drop and the Map tab's drops list open the item on
-- it, as the Drops table does. A boss with no creature known carries none (the item opens on its first source).
local function bossSource(b, row)
  local holder, id = "creature", (b.holders and b.holders[row]) or b.npc
  for _, c in ipairs(isTable(b.chests) and b.chests or EMPTY) do
    for _, x in ipairs(isTable(c.rows) and c.rows or EMPTY) do
      if x == row then holder, id = "object", c.id end
    end
  end
  return sourcedLink(row.item, holder, id, row.how or "kill")
end
WDg.bossSource = bossSource

-- The home quest and both endpoints have independent identities. Even
-- same-named givers at the entrance and exit may be different creatures.
local function questLimit(q)
  local rules = NS.Rules
  local labels = { NS.WikiQuest.sideWord(q.side) }
  local function add(set, names)
    if not set or rules.emptySet(set) then return end
    local selected, missing = {}, false
    for id, v in pairs(names) do
      if not q.side or not v.side or q.side == v.side then
        if rules.inSet(set, id, names) then selected[#selected+1] = v.name else missing = true end
      end
    end
    -- A complete faction mask is already described by the side label.
    if missing and #selected > 0 then
      table.sort(selected)
      labels[#labels+1] = concat(selected, ", ")
    end
  end
  add(q.classes, rules.CLASSES)
  add(q.races, rules.RACES)
  -- M1-203: a quest for both sides that only some classes or races can take says who can ("Paladin, Warrior"); the
  -- word "Both" before it said nothing and pushed the rest out of the column
  if #labels > 1 and q.side ~= "A" and q.side ~= "H" then table.remove(labels, 1) end
  return concat(labels, DOT)
end
local function questRows(ids)
  local out, wq, env = {}, NS.WikiQuest, NS.env()
  for _, id in ipairs(ids) do
    local q = dbCall("quest", id, env.side) or EMPTY
    local giver = wq.people(q.starts, env)[1] or EMPTY
    local turn = wq.people(q.ends, env)[1] or EMPTY
    local spot = giver.spot or EMPTY
    out[#out + 1] = { quest = id, level = q.level, name = wq.questName(id, env), minimum = q.minLevel,
      from = giver.name, fromLink = giver.link, startZone = spot.zone, startMap = spot.map,
      turn = turn.name, turnLink = turn.link, side = questLimit(q) }
  end
  table.sort(out, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  return out
end

-- The side of the quest an item starts ("A" | "H"), nil when it starts none or one for both (M1-203: Onyxia drops two
-- items named Head of Onyxia, 18422 for the Horde's quest 7490 and 18423 for the Alliance's 7495)
local function startSide(item)
  local it = item and dbCall("item", item) or nil
  local qid = isTable(it) and tonumber(it.startsQuest) or nil
  local q = qid and dbCall("quest", qid) or nil
  local s = isTable(q) and q.side or nil
  return (s == "A" or s == "H") and s or nil
end
WDg.startSide = startSide
local function sideName(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or nil) end
-- Two different items of one name in one list each carry the side of the quest they start, so a row never reads
-- the same as its neighbour: "Head of Onyxia · Horde". -> { [item] = "Horde" | "Alliance" } (only the twins)
local function twinSides(rows)
  local first, twins = {}, nil
  for _, r in ipairs(rows) do
    local name = r.name
    if name and r.item then
      if first[name] == nil then first[name] = r.item
      elseif first[name] ~= r.item then twins = twins or {} twins[name] = true end
    end
  end
  if not twins then return EMPTY end
  local out = {}
  for _, r in ipairs(rows) do
    if r.item and twins[r.name] and out[r.item] == nil then out[r.item] = sideName(startSide(r.item)) or false end
  end
  return out
end
WDg.twinSides = twinSides

-- A source keeps its own ID and method even when another creature or a
-- chest carries the same item. Use the existing acquisition table for its
-- search, filters, item tooltip, chat link, selection and scrolling.
local function lootLink(key, source)
  return { kind = "dungeon", id = key, variant = "loot:" .. source }
end
local function chestBand(id)
  local wd = WDx()
  local pool = wd and try(wd.cp, "pool", "object", id)
  if isTable(pool) and tonumber(pool.band_lo) then return pool end
end
local function overviewDropLink(r, col)
  if col == "sourceName" then
    -- The separate Loot pages only show kills and individual chest contents.
    -- Retain this exact row for other methods and level-band chests.
    if r.how ~= "kill" and (r.how ~= "object" or r.chestBand) then
      return { dropSource = r.sourceKey }
    end
    return lootLink(r.zoneKey, r.sourceKey)
  end
  if col == "related" then return r.questID and { kind = "quest", id = r.questID } end
  return sourcedLink(r.item, r.sourceKey:sub(1, 1) == "o" and "object" or "creature", r.holder, r.how)
end
-- The Chance cell is blank when the chance is not on record, and for a shared world drop, which has no chance of
-- its own (the brief: "Leave disputed or unknown chances blank"; places-a-drops.png). The note under the table says
-- what a blank means, for both cases. Never a guess.
local function chance(r) return W().pct(r.chance) or "" end
local CHANCE_NOTE = "Quest drops depend on eligibility. A blank chance is not known, or the drop is shared and has no chance of its own."
-- Use the instance's visible objectives before any quest started by an item.
-- The Loot tab and the overview use the same order and wording.
local function questOfItem(id, home, env, cp)
  local qid, priority
  for _, q in ipairs(cp and try(cp.questsOf, "item", id) or EMPTY) do
    if (q.role == "objective" or q.role == "need") and home and home[q.quest] then
      qid, priority = q.quest, 1
      break
    end
  end
  if not qid then
    local it = dbCall("item", id)
    local start = it and it.startsQuest
    if start and not W().hidden("quest", start, env) then qid, priority = start, 2 end
  end
  local name = qid and NS.WikiQuest.questName(qid, env)
  return qid, priority or 3, name and ((priority == 1 and "Needs · " or "Starts · ") .. name)
end
function WDg.questOfItem(id, home, env)
  return questOfItem(id, home, env, WDx().readyMade())
end

function dropTable(d)
  -- heads: the table's headings in its own order, by a row's priority (places-a-drops.png; WikiPage's dropRows
  -- puts one over each run of rows while the table is not sorted by a column)
  local a = { instance = true, default = "all", methods = { { key = "all", name = "All methods" } },
    filters = {}, groups = {}, total = 0, heads = { "Quest needs", "Starts a quest", "Other drops" } }
  local s = { title = "Drops", kind = "list", key = "drops", rows = {}, acquisition = a,
    headLink = { text = "Browse loot", kind = "dungeon", id = d.key, variant = "loot" },
    link = overviewDropLink, itemOf = itemOf, rowKey = function(r) return r.key end,
    columns = {
      { key = "name", title = "Item", kind = "link", min = 110, flex = 1, quality = true },
      { key = "sourceName", title = "Source", kind = "link", min = 95, flex = .8 },
      { key = "chance", title = "Chance", kind = "number", width = 62, text = chance },
      { key = "method", title = "Method", width = 78, drop = 3 },
      { key = "kind", title = "Kind", width = 84, drop = 1 },
      { key = "itemLevel", title = "Item lvl", kind = "number", width = 58, drop = 2 },
      { key = "reqLevel", title = "Min", kind = "number", width = 40, drop = 4 },
      { key = "related", title = "Quest", kind = "link", min = 146, flex = 1, drop = 5 },
    } }
  local wd, wi = WDx(), NS.WikiItem
  local cp, env = wd.readyMade(), NS.env()
  local sources, seen, info, methods, home = {}, {}, {}, {}, {}
  for _, id in ipairs(d.quests) do home[id] = true end
  -- label: the source's line at the left, where a boss carries its number in the fights' order so that it reads as
  -- a boss beside the creatures and chests (M1-204); the rows' Source column keeps the plain name
  local function source(key, name, id, rows, label, alias)
    local chest = key:sub(1,1) == "o"
    -- The same boss can appear solo and in a multi-enemy encounter. Its
    -- physical loot source is still one creature, not two independent rolls.
    local identity = (chest and "o" or "n") .. id
    if seen[identity] then return end
    if chest then name = chestName(id, name) end
    seen[identity] = true
    sources[#sources+1] = { key = key, name = name, label = label or name, search = alias and (name .. " " .. alias) or name,
      id = id, rows = rows,
      order = #sources + 1, chestBand = chest and chestBand(id) ~= nil }
  end
  local solo = {}
  for _, b in ipairs(d.bosses) do
    if #b.members == 1 then solo[b.npc] = true end
  end
  for _, b in ipairs(d.bosses) do
    for _, member in ipairs(b.members) do
      local f = d.job.facts[member]
      local group = #b.members > 1
      if f and (not group or not solo[member]) then
        local actor = f.name or supplementalName(member)
        local name = group and actor or b.name
        -- The source column uses a member's name for group fights. Both
        -- names should find the item, including The Butcher / The Baron.
        local alias = actor and actor ~= b.name and (group and b.name or actor) or nil
        source("b" .. b.id, name, member, f.drops or EMPTY, b.order and (b.order .. ". " .. b.name) or nil, alias)
      end
    end
    for _, c in ipairs(b.chests or EMPTY) do source("o" .. c.id, c.name, c.id, c.rows) end
  end
  for _, c in ipairs(WDg.chestsOf(d)) do source("o" .. c.id, c.name, c.id) end
  if cp and cp.dropsBy then
    for _, r in ipairs(d.trash or EMPTY) do source("n" .. r.id, r.name, r.id) end
  end
  local function read(src)
    if src.rows then return src.rows end
    if src.key:sub(1,1) == "o" then return wd.objectDrops(src.id) or EMPTY end
    local rows = {}
    for _, h in ipairs(NS.HubZoneJob.HOWS) do
      local list = try(cp.dropsBy, h.how, src.id) or EMPTY
      if h.how ~= "kill" then list = wd.gatheredDrops(src.id, h.how, list) end
      for _, r in ipairs(list) do
        if r.item and not W().hidden("item", r.item) then
          local row = { item = r.item, how = h.how, n = r.n, label = r.label, source = r.source, chance = r.chance }
          wd.resolveDrop(r.item, src.id, row, r)
          rows[#rows+1] = row
        end
      end
    end
    return rows
  end
  local function itemInfo(id)
    if info[id] then return info[id] end
    local h = wi.head(id) or EMPTY
    local qid, priority, related = questOfItem(id, home, env, cp)
    local item = { head = h, quest = qid, priority = priority, related = related,
      pool = wi.isGear(h.class) and cp and try(cp.worldDrop, id) ~= nil }
    info[id] = item
    return item
  end
  local SOURCE_RANK = { b = 3, o = 4, n = 5 }   -- bosses, then chests, then the other creatures
  local function filter(key, name, src)
    local g = a.groups[key]
    if not g then
      g = { key = key, name = name, count = 0 }
      if src then g.rank, g.order = SOURCE_RANK[key:sub(1,1)] or 5, key:sub(1,1) == "b" and src.order or nil end
      a.groups[key] = g
      a.filters[#a.filters+1] = g
    end
    g.count = g.count + 1
  end
  local names = { kill = "Kill", skin = "Skin", pick = "Pickpocket", object = "Chest" }
  local function add(src, r)
    local it = itemInfo(r.item)
    local h, how = it.head, r.how
    local pool = how == "kill" and (it.pool or r.world and wi.isGear(r.class))
    -- every row's chance is already DB.dropRate's: creatures' through WikiData.resolveDrop, chests' through
    -- WikiData.objectDrops (M1-224: the same chance on the boss page, the Loot page and Featured)
    local rate = r.chance
    local method = names[how] or how
    local kind = wi.CLASS[h.class] or "Other"
    local row = { item = r.item, name = r.name or h.name or ("Item " .. r.item), quality = h.quality,
      holder = src.id, sourceKey = src.key, sourceName = src.name, zoneKey = d.key, chestBand = src.chestBand,
      how = how, method = pool and "Shared" or method, chance = not pool and rate or nil,
      key = concat({ src.key, src.id, how, r.item, tostring(r.quest), tostring(r.group), tostring(r.difficulty) }, ":"),
      kind = kind, itemLevel = h.itemLevel, reqLevel = (h.reqLevel or 0) > 1 and h.reqLevel or nil, related = it.related, questID = it.quest,
      priority = it.priority, belongs = { all = true, [kind] = true, [src.key] = true } }
    row.search = NS.Names.fold(concat({row.name, src.search, kind, method, it.related or "", r.item}, " "))
    if not methods[how] then
      methods[how] = true
      a.methods[#a.methods+1] = { key = how, name = method }
    end
    filter("all", "All drops")
    filter(kind, kind)
    filter(src.key, src.label, src)
    s.rows[#s.rows+1] = row
  end
  local function rank(g) return g.key == "all" and 1 or g.rank or 2 end
  local i, j, rows, sortRows = 1, 1
  return function()
    local budget = 64
    while sources[i] and budget > 0 do
      local src = sources[i]
      if not rows then
        rows = W().mergeLines(read(src), function(r) return r.how .. ":" .. r.item end)
        budget = budget - 8
      end
      while rows[j] and budget > 0 do add(src, rows[j]) j, budget = j+1, budget-1 end
      if not rows[j] then i, j, rows = i+1, 1, nil end
    end
    if sources[i] then return nil end
    sortRows = sortRows or W().sliceSort(s.rows, function(x,y)
      if x.priority ~= y.priority then return x.priority < y.priority end
      if x.chance ~= y.chance then return (x.chance or -1) > (y.chance or -1) end
      if x.name ~= y.name then return x.name < y.name end
      return x.key < y.key
    end)
    if sortRows() then return nil end
    table.sort(a.filters, function(x,y)
      if rank(x) ~= rank(y) then return rank(x) < rank(y) end
      if x.order and y.order and x.order ~= y.order then return x.order < y.order end
      if x.name ~= y.name then return x.name < y.name end
      return x.key < y.key
    end)
    a.total = #s.rows
    -- M1-203: two different items of one name (Onyxia's two heads) say which side's quest each starts
    local sides = twinSides(s.rows)
    for _, row in ipairs(s.rows) do
      local word = sides[row.item]
      if word and not row.twin then
        row.twin = word
        row.name = row.name .. DOT .. word
        row.search = row.search .. " " .. NS.Names.fold(word)
      end
    end
    s.note = CHANCE_NOTE
    if not cp then s.note = "Only available boss drops are shown." end
    if #s.rows == 0 then s.note = nil end
    return s
  end
end

local function overviewBoss(r, col)
  if col == "featured" then
    if not r.item then return nil end
    local l = itemLink(r)
    l.source = r.featuredFrom                       -- (M1-232) the item opens on this boss (Wiki.from)
    return l
  end
  if col == "count" then return lootLink(r.key, "b" .. r.id) end
  return bossLink(r)
end
-- A boss row's featured drop (M1-203). The pick is one full ordering that never asks where a row stands in the list,
-- so the same boss features the same item however its drops arrive (round 2 of the review):
--   1. the higher shown chance (a chance not on record is below every one that is)
--   2. a row that starts a quest this character can take
--   3. the higher item quality
--   4. gear (a weapon or an armour piece) before anything else
--   5. the lower item id
-- Never featured: a shared world drop; of two different items of one name (WDg.twinSides: Onyxia's heads) the other
-- side's; and with no side known, either of them (one side's item is not shown as everyone's).
local function startsFor(item, side)
  local it = item and dbCall("item", item) or nil
  local qid = isTable(it) and tonumber(it.startsQuest) or nil
  if not qid then return false end
  local q = dbCall("quest", qid)
  local s = isTable(q) and q.side or nil
  if s == "A" or s == "H" then return s == side end
  return true
end
local function isGear(class)
  local wi = NS.WikiItem
  if isTable(wi) and isFn(wi.isGear) then return wi.isGear(class) == true end
  return class == 2 or class == 4
end
-- -> true when row a is featured before row b; `starts` remembers each item's answer to rule 2
local function featuredFirst(a, b, side, starts)
  local ca, cb = tonumber(a.chance) or -1, tonumber(b.chance) or -1
  if ca ~= cb then return ca > cb end
  local function st(r)
    local v = starts[r.item]
    if v == nil then v = startsFor(r.item, side) starts[r.item] = v end
    return v
  end
  local sa, sb = st(a), st(b)
  if sa ~= sb then return sa end
  local qa, qb = tonumber(a.quality) or -1, tonumber(b.quality) or -1
  if qa ~= qb then return qa > qb end
  local ga, gb = isGear(a.class), isGear(b.class)
  if ga ~= gb then return ga end
  return (tonumber(a.item) or math.huge) < (tonumber(b.item) or math.huge)
end
local function feature(b, side)
  b.item, b.featured, b.quality, b.chance, b.count = nil, nil, nil, nil, nil
  b.featuredFrom = nil
  b.floor = b.place and (b.place:match("^floor (.+)") or b.place:match("^floors (.+)") or b.place)
  if b.floorNo and b.place == "on map" then b.floor = tostring(b.floorNo) end
  if not b.drops or b.dropsWait then return end
  b.count = #b.drops
  local mine = sideName(side)
  local twins = twinSides(b.drops)
  local starts, best = {}, nil
  for _, row in ipairs(b.drops) do
    local twin = twins[row.item]
    if row.item and not row.world and not (twin and twin ~= mine) then
      if not best or featuredFirst(row, best, side, starts) then best = row end
    end
  end
  if best then
    b.item, b.featured, b.quality = best.item, best.name or ("Item " .. best.item), best.quality
    b.chance = best.chance
    b.featuredFrom = bossSource(b, best).source     -- (M1-232) the boss, or the fight's chest, the row is from
  end
end
WDg.feature = feature
local featuredCols = {
  { key = "name", title = "Boss", kind = "link", min = 120, flex = 1 },
  { key = "floor", title = "Floor", width = 68 },
  { key = "level", title = "Level", width = 50 },
  { key = "featured", title = "Featured drop", kind = "link", min = 110, flex = 1.2, quality = true },
  { key = "chance", title = "Chance", kind = "number", width = 60, text = chance },
  { key = "count", title = "Drops", kind = "link", width = 50 },
}

local function levelText(lvls) return lvls and W().levels(lvls.lo, lvls.hi) or nil end
local function xy(e) return (e and e.x and e.y) and format("%.1f, %.1f", e.x, e.y) or nil end

-- Keep the whole encounter index available. An encounter already on this
-- floor stays here. Otherwise prefer a certain painted floor to a fallback.
function WDg.mapSections(d, picks)
  local fl, door = d.floors, d.entrance
  local choice = picks.mapChoice or {}
  local outside = choice.door and door
  local rows = {}
  for i, b in ipairs(d.bosses) do
    local best, rank, unsure
    for n = 1, fl and fl.n or 0 do
      for _, mk in ipairs(fl.marks[n] or EMPTY) do
        if mk.text == b.order then
          local priority = n == d.floor and 4 or (fl.info.fallback and n == fl.n and 1 or (mk.unsure and 2 or 3))
          if not rank or rank < priority then best, rank, unsure = n, priority, mk.unsure end
        end
      end
    end
    local floorName = best and ((fl.info.fallback and best == fl.n) and "Minimap" or ("Floor " .. best))
    rows[i] = { id = b.id or b.name, name = b.name, number = b.order, boss = b, link = bossLink(b),
      floor = best, where = floorName and (floorName .. (unsure and "?" or "")) or b.place or "Unknown" }
  end
  local spec = outside and { map = door.map, zone = door.zone, label = "Entrance", x = door.x, y = door.y }
    or { zone = d.key, label = d.name, floor = d.floor, art = d.art, marks = fl and fl.marks[d.floor] }
  if outside and not NS.WikiMap.validPoint(spec.x, spec.y, 100) then spec.x, spec.y = nil, nil end
  local sections, selected = NS.WikiMap.embed(spec, rows, picks, "Bosses")
  -- The embedded map omits the overview's Monsters section. Keep its
  -- already-scanned rows for the same guide and Trash controls on this tab.
  spec.embed.monsters = d.trash
  local options = {}
  if door then options[1] = { key = "door", label = "Show entrance" } end
  -- M1-224: with no floor to pick (no art) the inside is still a choice, so the picker marks the view shown (it marked
  -- "Show entrance": tostring(nil) matched no option and the first one was taken)
  local noFloor = not (fl and d.floor)
  if outside or noFloor then options[#options+1] = { key = "inside", label = "Inside" } end
  for i = 1, fl and fl.n or 0 do
    local label = fl.info.fallback and i == fl.n and "Minimap" or ("Floor " .. i)
    options[#options+1] = { key = tostring(i), label = label }
  end
  sections[1].picker = { name = "floor", selected = outside and "door" or (noFloor and "inside" or tostring(d.floor)),
    options = options, onPick = function(k)
      if NS.Wiki.visit() ~= spec.embed.visit then return end
      local floor = tonumber(k) or d.floor
      W().pick("mapChoice", { door = k == "door", floor = floor,
        id = floor == d.floor and (selected and selected.id or choice.id) or nil })
    end }
  if selected then
    local b, wc = selected.boss, WCx()
    sections[#sections+1] = { kind = "list", title = b.name .. " drops", key = "bossDrops:" .. selected.id,
      -- (M1-232) a row opens its item on the boss picked here, not on the item's first source
      columns = wc and wc.DROP_COLUMNS or {}, rows = b.drops or {}, link = function(r) return bossSource(b, r) end,
      itemOf = itemOf,
      loading = b.dropsWait, headLink = selected.link and { text = "Inspect boss", kind = "dungeon", id = d.key,
        variant = "boss:" .. selected.id } }
  elseif outside then
    sections[#sections+1] = { kind = "list", title = "Bosses", columns = WDg.BOSS_COLUMNS, rows = d.bosses, link = bossLink }
  end
  return sections
end

-- M1-203 (places-brief.md "Raids"): a raid's bosses have a level of their own, said apart from the range of the
-- creatures around them: the one level, or the lowest to the highest of the bosses whose level is known -> text | nil
local function bossLevels(d)
  local lo, hi
  for _, b in ipairs(d.bosses) do
    local a, z = tonumber(b.minLevel), tonumber(b.maxLevel)
    if a and a > 0 and (not lo or a < lo) then lo = a end
    if z and z > 0 and (not hi or z > hi) then hi = z end
  end
  return W().levels(lo, hi)
end
WDg.bossLevels = bossLevels

-- M1-203: a raid's rewards that start a quest (DB.item(id).startsQuest of what its bosses drop), one row an item:
-- the quest, the side it is for, who takes it and where. They are not the raid's own quests, so they are a list of
-- their own and the Quests count stays the home quests'. Onyxia's two heads are two rows: 18422 starts the Horde's
-- 7490 (Thrall, Orgrimmar), 18423 the Alliance's 7495 (Highlord Bolvar Fordragon, Stormwind City). A quest the
-- player's Settings hide is left out. -> the section | nil (none)
local START_COL = {
  quest = { key = "questName", title = "Quest", kind = "link", min = 150, flex = 1.3 },
  reward = { key = "name", title = "Reward", kind = "link", min = 110, flex = 1, quality = true, drop = 2 },
  side = { key = "side", title = "Side", width = 64 },
  turn = { key = "turn", title = "Turn in to", kind = "link", min = 110, flex = 1, drop = 1,
    text = function(r) return r.turn or nd() end },
  zone = { key = "zone", title = "In", kind = "link", min = 96, flex = 0.8, text = function(r) return r.zone or nd() end },
}
WDg.START_COLUMNS = { START_COL.quest, START_COL.side, START_COL.turn, START_COL.zone }
WDg.START_COLUMNS_MIXED = { START_COL.quest, START_COL.reward, START_COL.side, START_COL.turn, START_COL.zone }
local function startLink(r, col)
  if col == "name" then return { kind = "item", id = r.item } end
  if col == "turn" then return r.turnLink end
  if col == "zone" then return r.map and { kind = "place", id = r.map } or nil end
  return { kind = "quest", id = r.quest }
end
function WDg.startRows(d)
  local out, seen, wq = {}, {}, NS.WikiQuest
  local env = try(NS.env) or EMPTY
  if not isTable(wq) then return out end
  for _, b in ipairs(isTable(d) and d.bosses or EMPTY) do
    for _, r in ipairs(isTable(b.drops) and b.drops or EMPTY) do
      if r.item and not seen[r.item] then
        seen[r.item] = true
        local it = dbCall("item", r.item)
        local qid = isTable(it) and tonumber(it.startsQuest) or nil
        local q = qid and not W().hidden("quest", qid, env) and dbCall("quest", qid) or nil
        if isTable(q) then
          q = dbCall("quest", qid, q.side) or q               -- as its own side sees it
          local turn = (try(wq.people, q.ends, env) or EMPTY)[1] or EMPTY
          local spot = turn.spot or EMPTY
          out[#out + 1] = { item = r.item, name = r.name or ("Item " .. r.item), quality = r.quality, quest = qid,
            questName = try(wq.questName, qid, env) or q.name or ("Quest " .. qid), side = wq.sideWord(q.side),
            turn = turn.name, turnLink = turn.link, zone = spot.zone, map = spot.map, boss = b.name, encounter = b.id }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.questName ~= b.questName then return a.questName < b.questName end
    return a.item < b.item
  end)
  return out
end
local function startSection(d)
  local rows = WDg.startRows(d)
  if #rows == 0 then return nil end
  local one = rows[1].name
  for _, r in ipairs(rows) do if r.name ~= one then one = nil break end end
  return { title = one and (one .. " starts a quest") or "Rewards that start a quest",
    key = "starts", kind = "list", rows = rows, columns = one and WDg.START_COLUMNS or WDg.START_COLUMNS_MIXED,
    link = startLink, rowKey = function(r) return r.item end }
end

function WDg.model(d, picks)
  if not isTable(d) then return { title = "Dungeon", lead = "Not in the database: " .. nd() .. "." } end
  local raid = d.kind == "raid"
  local kindWord = raid and "Raid" or "Dungeon"
  local m = { title = d.name, tag = kindWord }
  local nB = #d.bosses
  local lvT = levelText(d.levels)
  local bossLv = raid and bossLevels(d) or nil
  local bossLabel = (bossLv and bossLv:find(" to ", 1, true)) and "Boss levels" or "Boss level"
  local EZ = d.entrance and d.entrance.zone or nil
  local env = try(NS.env) or EMPTY
  local side = (env.side == "H" or env.side == "A") and env.side or nil

  -- the sub line: what the data has, then what it lacks in one "no data yet" (the prototype's)
  local sub, gap = {}, {}
  sub[#sub + 1] = EZ or nil
  if d.players then sub[#sub + 1] = d.players .. " players" else gap[#gap + 1] = "players" end
  if lvT then sub[#sub + 1] = "levels " .. lvT
  elseif not bossLv and not d.levelsWait and not (raid and d.bossesWait) then gap[#gap + 1] = "levels" end
  if nB > 0 then sub[#sub + 1] = bossWord(nB) else gap[#gap + 1] = "bosses" end
  if bossLv then sub[#sub + 1] = bossLabel:lower() .. " " .. bossLv end
  if #gap > 0 then
    local gw = #gap > 1 and (concat(gap, ", ", 1, #gap - 1) .. " and " .. gap[#gap]) or gap[1]
    sub[#sub + 1] = gw .. " " .. nd()
  end
  m.sub = concat(sub, DOT)

  local bosses = { title = "Bosses", kind = "list", rows = d.bosses, columns = featuredCols, link = overviewBoss,
    headLink = { text = "Browse loot", kind = "dungeon", id = d.key, variant = "loot" },
    rowKey = function(r) return r.id end, loading = d.bossesWait and nB == 0,
    tip = function(r) return r.place and { r.place } end }
  local hasDetails
  for _, b in ipairs(d.bosses) do
    feature(b, side)
    if b.level or b.floor or b.item then hasDetails = true end
  end
  if not hasDetails and not d.bossesWait then
    bosses.columns = WDg.BOSS_COLUMNS_BARE
    bosses.note = "Levels, positions and loot are unknown."
  end
  local fights = { title = "Boss fights", kind = "list", rows = d.bosses, columns = WDg.FIGHT_COLUMNS,
    link = bossLink, note = nB > 0 and (WDg.FIGHT_NOTE .. nd() .. ".") or nil }
  local quests = { title = "Quests inside", kind = "list", rows = questRows(d.quests), columns = WDg.QUEST_COLUMNS,
    link = questLink }
  local visit = W().visit()
  local function chooseFloor(key)
    if W().visit() ~= visit then return end
    local last = picks and picks.mapChoice or EMPTY
    local selected = tonumber(key) or d.floor
    W().pick("mapChoice", { door = key == "door", floor = selected, id = selected == last.floor and last.id or nil })
  end
  local travel = { kind = "facts" }
  local options = {}
  if d.entrance then options[1] = { key = "door", label = "Show entrance" } end
  if d.art then
    local label = d.floors.info.fallback and d.floor == d.floors.n and "Minimap" or ("Floor " .. d.floor)
    options[#options+1] = { key = "inside", label = label }
  end
  if #options > 0 then
    travel.picker = { name = "travel", label = EZ and (EZ .. (xy(d.entrance) and DOT .. xy(d.entrance) or "")),
      noDefault = true, options = options, onPick = function(key)
        if W().visit() ~= visit then return end
        chooseFloor(key)
        W().setTab("map")
      end }
  end
  local drops = d.job and d.job.drops or { title = "Drops", key = "drops", kind = "list", loading = true }
  -- a raid's rewards that start a quest, under its own quests (the picked picture's "Head of Onyxia starts a quest")
  local starts = raid and startSection(d) or nil
  local S = { bosses, quests }
  if starts then S[#S + 1] = starts end
  S[#S + 1], S[#S + 2] = travel, drops
  -- the map with its floor picker
  if d.floors and d.art then
    local fl = d.floors
    local options
    if fl.n > 1 then
      options = {}
      for i = 1, fl.n do
        local c = #(fl.marks[i] or EMPTY)
        local lab = (fl.info.fallback and i == fl.n) and WDg.FALLBACK_LABEL or tostring(i)
        options[i] = { key = tostring(i), label = (c > 0 and nB > 1) and (lab .. DOT .. c) or lab }
      end
    end
    S[#S + 1] = { kind = "map", height = WDg.MAP_H,
      map = { art = d.art, zone = d.key, label = d.name, floor = fl.n > 1 and d.floor or nil, marks = fl.marks[d.floor], preview = "floor" },
      picker = options and { name = "floor", label = "Floor", options = options, selected = tostring(d.floor), onPick = chooseFloor } or nil,
      note = WDg.MAP_NOTE }
  else
    S[#S + 1] = { kind = "facts", facts = { { { "Map", nil } } } }
  end

  local monsters = { title = "Monsters", kind = "list", rows = d.trash or EMPTY, columns = WDg.TRASH_COLUMNS,
    link = creatureLink, loading = d.trashWait, note = (d.trash and #d.trash > 0) and WDg.TRASH_NOTE or nil }
  local chests = { title = "Chests", kind = "list", rows = WDg.chestsOf(d),
    columns = { { key = "name", title = "Chest", kind = "link", min = 140, flex = 1 } },
    link = function(r) return lootLink(d.key, "o" .. r.id) end }
  S[#S+1], S[#S+2] = monsters, chests
  local door = {
    d.entrance and { label = "Zone", value = EZ or ("map " .. d.entrance.map), link = { kind = "place", id = d.entrance.map } }
      or { "Zone", nil },
    { "At", xy(d.entrance) },
    { "Entry quest / key", "Unknown" },
  }
  local pd = NS.WikiPlaceData
  for _, town in ipairs(d.entrance and pd and pd.towns(d.entrance.map) or EMPTY) do
    local name = town.name
    if #town.fps > 0 then
      door[#door+1] = { label = "Flight", value = name, link = { kind = "place", id = d.entrance.map, variant = name } }
    end
  end
  -- M1-203: a raid says its bosses' level by that name, and the creatures' range only when it has one; a dungeon
  -- keeps the range's line (the picked pictures: "Boss level 63" for Onyxia's Lair, "Creature levels 17-19" for the
  -- Deadmines)
  local facts = { { "Group", d.players and (d.players .. " players") } }
  if raid then
    facts[#facts + 1] = { bossLabel, bossLv or (d.bossesWait and "..." or nil) }
    if lvT then facts[#facts + 1] = { "Creature levels", lvT } end
  else
    facts[#facts + 1] = { "Creature levels", lvT or (d.levelsWait and "..." or nil) }
  end
  facts[#facts + 1] = { "Lockout", d.lockout }
  m.infobox = {
    picture = d.entrance and { zone = EZ or ("m" .. d.entrance.map), map = d.entrance.map, x = d.entrance.x,
      y = d.entrance.y, preview = "door", label = EZ or "Entrance" } or nil,
    groups = {
      { title = kindWord, rows = facts },
      { title = "Getting there", rows = door },
    },
  }
  m.tabsAt = "head"
  m.tabs = {
    { key = "overview", label = "Overview", sections = S },
    { key = "map", label = "Map", sections = function() return WDg.mapSections(d, picks or EMPTY) end },
    { key = "bosses", label = "Bosses", count = nB, sections = { bosses, fights } },
    -- the count is the quests inside alone: what a reward starts is handed in elsewhere
    { key = "quests", label = "Quests", count = #d.quests, sections = starts and { quests, starts } or { quests } },
    { key = "drops", label = "Drops", sections = { drops, monsters, chests } },
  }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The variants of the dungeon page (M1-046 fix round): "boss:<encounter>" the boss page (the prototype's
-- dungeons:2, dungeons_2.png), "loot" / "loot:b<encounter>" / "loot:n<creature>" the Loot page (dungeons:3,
-- dungeons_3.png)
---------------------------------------------------------------------------------------------------------------

function WDg.variantOf(v)
  if type(v) ~= "string" then return nil end
  local enc, npc = v:match("^boss:(%d+):(%d+)$")
  if enc then return "boss", tonumber(enc), tonumber(npc) end
  enc = v:match("^boss:(%d+)$")
  if enc then return "boss", tonumber(enc) end
  if v == "loot" then return "loot", nil end
  local mob = v:match("^loot:([bno]%d+)$")      -- "o<object>": a chest standing inside (the part's chestsIn)
  if mob then return "loot", mob end
  return nil
end
local variantOf = WDg.variantOf

-- the boss row of an encounter number in a dungeon's list -> row, its place, the list
local function bossOf(key, enc)
  local rows = bossRows(key)
  for i, r in ipairs(rows) do
    if r.id == enc then return r, i, rows end
    for _, e in ipairs(isTable(r.ids) and r.ids or EMPTY) do if e == enc then return r, i, rows end end
  end
  return nil, nil, rows
end
WDg.bossOf = bossOf

-- the art of floor i of a floorsOf answer (the data's other picture set, Candle's floors, the minimap view)
local function artOf(fl, i, key)
  local os = fl.other
  if os and i <= #os.floors then return otherArt(os, i, key) end
  if os then return dunCall("artMap", fl.info.key, tonumber(fl.info.floors) or i, key) end
  return dunCall("artMap", fl.info.key, i, key)
end

local function orderOfRows(rows)
  local o = {}
  for _, x in ipairs(rows) do for _, e in ipairs(isTable(x.ids) and x.ids or { x.id }) do o[e] = x.order end end
  return o
end

-- The encounter is the route. A creature suffix is an explicit inspection
-- of one member of that encounter. Helpers can cast without owning boss loot.
-- Evidence and spell IDs: M2-023, prototype/encounters-evidence.md. The
-- suggestions are ours. Neither timers nor damage are inferred from kills.
local guides = {
  [2741] = { "Stun", "Stay in healing range. Cover the tank if Slam leaves them unable to act.",
    "Keep a heal ready for Rhahk'Zor's Slam." },
  [2742] = { "Fear and disarm", "Clear room for fleeing allies. Pick up Sneed when he ejects and call for cover if disarmed.",
    "Save an ability you can use while disarmed. The Shredder casts Terrify.",
    caveat = "The ejection trigger is unknown." },
  [3676] = { "Possible armor loss", "Check the first floor for Miner Johnson. Keep a clear path behind the group.",
    "Watch the tank's armor and leave room to stop a retreat.",
    caveat = "Unverified — Johnson may flee or use Pierce Armor." },
  [2743] = { "Fire and slow", "Stay within healing range before engaging Gilnid. Molten Metal can slow your retreat.",
    "Watch players affected by Molten Metal. They may need help getting clear." },
  [2744] = { "Cleave and poison", "Give the tank room for Cleave. Check the harpooned player for poison.",
    "Avoid standing nearest to Greenskin's target. Watch for Poisoned Harpoon." },
  [2745] = { "Stuns and Thrash", "Keep the tank healthy before a stun. Watch for extra attacks from Thrash.",
    "Smite can stun with both Slam and Stomp. Keep a heal ready." },
  [2746] = { "Acid and healing", "Stay out of Acid Splash if you can attack from range. Keep pressure on Cookie as he heals.",
    "Watch for Cookie's Cooking. It can undo your progress." },
  [2747] = { "Stealthed allies", "Keep Blackguards off the healer. Leave the tank on VanCleef and watch for extra attacks.",
    "Watch for extra attacks. Assign a guard to catch Blackguards.",
    caveat = "The number of Blackguards and the summon trigger are unknown." },
  [1084] = { "Fire breath", "For Quel'Serrar, agree with the tank where the breath will cross the blade. Move clear once it is down.",
    "Check your faction before following a Head of Onyxia quest. The encounter guide has the blade steps.",
    caveat = "Unverified — If Onyxia takes flight, move clear of a deep breath." },
}

local effects = {
  [6304] = { "Rhahk'Zor Slam", "Stuns the target." },
  [6713] = { "Disarm", "Prevents weapon use." },
  [7399] = { "Terrify", "Makes the target flee." },
  [3603] = { "Distracting Pain", "Slows spellcasting." },
  [5141] = { "Eject Sneed", "Brings Sneed into the fight." },
  [5213] = { "Molten Metal", "Burns and slows movement and attacks." },
  [5532] = { "Cleave", "Also hits the target's nearest ally." },
  [5208] = { "Poisoned Harpoon", "Leaves a poison on the target." },
  [6432] = { "Smite Stomp", "Can stun players." },
  [6435] = { "Smite Slam", "Stuns the target." },
  [3391] = { "Thrash", "Grants extra attacks." },
  [5174] = { "Cookie's Cooking", "Restores Cookie's health." },
  [6306] = { "Acid Splash", "Hurts nearby enemies." },
  [5200] = { "VanCleef's Allies", "Summons Defias Blackguards." },
  [1785] = { "Stealth", "Conceals and slows the caster." },
  [6408] = { "Faded", "Conceals the caster." },
}

local function actorList(r, primary)
  local seen, actors = {}, {}
  local function add(id, helper)
    if not tonumber(id) or seen[id] or W().hidden("creature", id) then return end
    seen[id] = true
    local name = try(WDx() and WDx().creatureName, id) or supplementalName(id)
    actors[#actors + 1] = { id = id, name = name or (id == primary and r.name) or ("Creature " .. id), helper = helper }
  end
  for _, id in ipairs(WDg.membersOf(r, primary)) do add(id) end
  add(helperOf(r.id), true)
  return actors
end

local function castsOf(id)
  local C, craft, list = part("Compendium"), part("Crafts"), {}
  local rows = C and try(C.casts, id)
  if not rows or #rows == 0 then
    local data = NS.CompendiumStopsData
    rows = data and data.spells and data.spells[id]
  end
  for _, row in ipairs(rows or EMPTY) do
    local sp = row.spell or row[1]
    if sp and not W().hidden("spell", sp) then
      local effect = effects[sp]
      local data = not effect and craft and try(craft.spell, sp)
      local fallback = NS.CompendiumBossCasts and NS.CompendiumBossCasts[sp]
      local name = effect and effect[1] or (data and data.name) or W().spellName(sp)
      if not name or name == "Spell " .. sp then name = fallback and fallback[1] or "Spell " .. sp end
      list[#list + 1] = { spell = sp, actor = id, name = name, school = row.school or row[2], castIcon = fallback and fallback[2],
        cast_ms = row.cast_ms or row[3], effect = effect and effect[2] or (fallback and fallback[5]) }
    end
  end
  return list
end

-- The native spell page verifies both caster and spell against the same source.
WDg.castsOf = castsOf

-- Search the encounter names immediately. Index ability and gear names in
-- small batches, never one full creature page per result.
local indexed = {}
local function searchWords(r)
  local C, WI = part("Compendium"), NS.WikiItem
  local words = { r.name, r.instance, r.hint }
  local function gear(how, id)
    if not (C and WI) then return end
    for _, drop in ipairs(try(C.dropsBy, how, id) or EMPTY) do
      if not W().hidden("item", drop.item) then
        local h = try(WI.head, drop.item)
        if h then words[#words + 1] = h.name end
      end
    end
  end
  for _, a in ipairs(actorList(r, r.npc)) do
    words[#words + 1] = a.name
    for _, cast in ipairs(castsOf(a.id)) do words[#words + 1] = cast.name end
    if not a.helper then gear("kill", a.id) end
  end
  for _, enc in ipairs(r.ids or { r.id }) do
    for _, chest in ipairs(C and try(C.bossChests, enc) or EMPTY) do
      if not W().hidden("object", chest) then gear("object", chest) end
    end
  end
  return concat(words, "\001")
end

local function roster(key, selected, book, job)
  local records = WDg.instances()
  if indexed.of ~= records then indexed = { of = records } end
  local current = records.byKey[book.scope] or records.byKey[key]
  local all = book.scope == "all"
  book.scope = all and "all" or current.key
  local rail = { book = book, rows = {}, selected = selected, scope = {}, floors = {}, all = all }
  local floorSet, pending = {}, {}
  for _, rec in ipairs(records.list) do
    rail.scope[#rail.scope + 1] = { value = rec.key, text = rec.name }
    if all or rec == current then
      local rows = rec.key == key and job.bosses or bossRows(rec.key)
      for _, row in ipairs(rows) do
        local fs = row.floors or (row.placed and not row.offMap and { 1 } or {})
        local here = not book.floor
        for _, f in ipairs(fs) do
          floorSet[f] = true
          if f == book.floor then here = true end
        end
        if here then
          local g = guides[row.id]
          local r = { key = rec.key, instance = rec.name, id = row.id, ids = row.ids, order = row.order,
            name = row.name, hint = g and g[1], floor = #fs == 1 and tostring(fs[1]) or (#fs > 1 and "?" or "-"),
            npc = rec.key == key and job.npcs[row.name] or WDg.membersOf(row)[1] }
          r.words = indexed[r.id]
          if not r.words then pending[#pending + 1] = r end
          rail.rows[#rail.rows + 1] = r
        end
      end
    end
  end
  for f in pairs(floorSet) do rail.floors[#rail.floors + 1] = { value = f, text = "Floor " .. f } end
  table.sort(rail.floors, function(a, b) return a.value < b.value end)
  if #pending > 0 then
    rail.work = {
      done = function() return #pending == 0 end,
      step = function()
        for _ = 1, min(5, #pending) do
          local r = table.remove(pending)
          indexed[r.id] = searchWords(r)
        end
        return #pending > 0
      end,
    }
  end
  return rail
end

local function mechanics(actors, selected, individual, key, enc, npc, guide)
  local picker = { name = "actor", selected = selected, options = { { key = "all", label = "All enemies" } } }
  local groups, anyEffects = {}, false
  for _, a in ipairs(actors) do
    picker.options[#picker.options + 1] = { key = a.id, label = a.name }
    if not selected or selected == a.id then
      local rows = castsOf(a.id)
      if #rows > 0 then
        groups[#groups + 1] = { title = not selected and #actors > 1 and a.name or nil, rows = rows }
        for _, ability in ipairs(rows) do if ability.effect then anyEffects = true end end
      end
    end
  end
  local cols = WCx().CAST_COLUMNS
  local effect = { key = "effect", title = "Effect", min = 170, flex = 1.5, text = function(r) return r.effect or "Unknown" end }
  local nav = { kind = "dungeon", id = key, variant = "boss:" .. enc }
  if individual then nav.text = "Encounter guide"
  elseif npc then nav.text, nav.variant = "Open boss", nav.variant .. ":" .. npc
  else nav = nil end
  local note = #groups > 0 and "Casts recorded in earlier fights." or nil
  if guide and guide.caveat then note = (note and note .. " " or "") .. guide.caveat end
  return { title = "Abilities", kind = "list", headLink = nav, groups = groups, empty = "No recorded casts.",
    columns = { cols[1], anyEffects and effect or cols[2] }, note = note,
    picker = not individual and #actors > 1 and picker or nil }
end

local function relatedQuests(r, members, drops, helper)
  local ids, seen, C = {}, {}, part("Compendium")
  local function add(id)
    if id and not seen[id] and dbCall("quest", id) and not W().hidden("quest", id) then
      seen[id], ids[#ids + 1] = true, id
    end
  end
  if WDg.encounterQuest[r.id] then add(WDg.encounterQuest[r.id]) end
  if C then
    for _, npc in ipairs(members) do
      for _, q in ipairs(try(C.questsOf, "npc", npc) or EMPTY) do
        if q.role == "objective" then add(q.quest) end
      end
    end
    local function fromItem(item, class)
      for _, q in ipairs(try(C.questsOf, "item", item) or EMPTY) do
        if q.role == "starts" or (q.role == "objective" and (class == 12 or item == 3637)) then add(q.quest) end
      end
    end
    for _, g in ipairs(drops and drops.groups or EMPTY) do
      for _, d in ipairs(g.rows) do fromItem(d.item, d.class) end
    end
    -- Helpers own their own loot. A quest such as Underground Assault
    -- still belongs to the encounter when the Shredder carries its item.
    if helper then
      for _, drop in ipairs(try(C.dropsBy, "kill", helper) or EMPTY) do
        if drop.item and not W().hidden("item", drop.item) then
          local h = try(NS.WikiItem and NS.WikiItem.head, drop.item)
          fromItem(drop.item, h and h.class)
        end
      end
    end
  end
  if #ids > 0 then return { title = "Related quests", kind = "list", rows = questRows(ids), columns = WCx().QUEST_COLUMNS, link = questLink } end
end

-- Keep the holder and method on the display row without editing the shared
-- creature facts. In particular a shared equipment pool has no personal rate.
local function encounterDrops(dr, npc, name)
  local WI = NS.WikiItem
  local groups = {}
  -- two different items of one name say which side's quest each starts (WDg.twinSides: Onyxia's two heads)
  local heads, named = {}, {}
  for _, g in ipairs(dr.groups) do
    for _, d in ipairs(g.rows) do
      local h = WI and try(WI.head, d.item) or EMPTY
      heads[d] = h
      named[#named + 1] = { item = d.item, name = d.name or h.name or ("Item " .. d.item) }
    end
  end
  local sides = twinSides(named)
  for _, g in ipairs(dr.groups) do
    local rows = {}
    for _, d in ipairs(g.rows) do
      local h = heads[d] or EMPTY
      local cls = h.class or d.class
      local pooled = d.world and d.how == "kill" and WI and WI.isGear(cls)
      local label = d.name or h.name or ("Item " .. d.item)
      if sides[d.item] then label = label .. DOT .. sides[d.item] end
      rows[#rows + 1] = {
        item = d.item, name = label, quality = d.quality or h.quality,
        how = d.how, holder = g.chest or g.npc or npc, holderKind = g.chest and "object" or "creature",
        sourceName = pooled and "World drop" or (g.chest and g.title or g.name or name),
        chance = not pooled and d.chance or nil, kind = WI and WI.CLASS[cls],
        itemLevel = h.itemLevel, reqLevel = h.reqLevel,
        quest = d.quest, difficulty = d.difficulty, group = d.group,
      }
    end
    groups[#groups + 1] = { title = g.title, sub = g.sub, rows = rows }
  end
  dr.groups = groups
  dr.note = CHANCE_NOTE
  dr.link = function(r) return sourcedLink(r.item, r.holderKind, r.holder, r.how) end
  dr.columns = { WCx().DROP_COLUMNS[1],
    { key = "sourceName", title = "Source", min = 104, flex = 0.48 },
    { key = "chance", title = "Chance", width = 68, align = "RIGHT", text = chance },
    { key = "kind", title = "Kind", width = 94, drop = 1 },
    { key = "itemLevel", title = "Item level", width = 70, drop = 2, align = "RIGHT" },
    { key = "reqLevel", title = "Min", width = 44, drop = 3, align = "RIGHT" } }
end

local both
function WDg.bossModel(key, enc, picks, individual, book)
  picks = isTable(picks) and picks or EMPTY
  local rec = WDg.instances().byKey[key]
  local r, i, rows = bossOf(key, enc)
  if not (rec and r) then return { title = "Boss", tag = "Boss", lead = "Not in the database: " .. nd() .. "." } end
  local nB = #rows
  local job = { rec = rec, bosses = rows }
  resolveNpcs(job)
  local npc = job.npcs[r.name]
  local actors = actorList(r, npc)
  local selected, inspected
  for _, a in ipairs(actors) do
    if a.id == (individual or picks.actor) then
      selected = a.id
      if not a.helper then npc, inspected = a.id, a end
    end
  end
  if individual and not inspected then return { title = r.name, tag = "Boss", lead = W().HIDDEN } end
  local rail = roster(key, r.id, book or {}, job)
  rail.actors, rail.npc, rail.individual = actors, npc, individual
  local work = rail.work
  local WD, WC = WDx(), WCx()
  local f, x
  local members = inspected and { inspected.id } or job.members[r.id]
  local collected = {}
  if npc and isTable(WD) and isFn(WD.creature) and isTable(WC) then
    local side = isFn(WC.side) and WC.side() or "A"
    for _, member in ipairs(members) do
      local facts = WD.creature(member, { side = side })
      if member == npc then f = facts end
      if facts then
        collected[#collected + 1] = facts
        if not facts.ready then
          -- One pending member per refresh. Opening The Seven directly must
          -- never queue seven pages and evict the oldest unfinished creature.
          work = work and both(WC.workOf(facts), work) or WC.workOf(facts)
          break
        end
      end
    end
    x = combatOf(npc, isTable(f) and WC.extra(f) or nil)
  end
  if work then W().wait(work) end
  local nr = npc and dbCall("npc", npc) or nil
  local level = isTable(nr) and W().levels(nr.minLevel, nr.maxLevel) or nil
  if not level and f then level = W().levels(f.minLevel, f.maxLevel) end
  if not level and x and x.combat and #x.combat == 1 and (tonumber(x.combat[1].level) or 0) > 0 then
    level = tostring(x.combat[1].level)
  end
  local EZ = rec.entrance and zoneName(rec.entrance.map) or nil
  local kindWord = rec.kind == "raid" and "Raid" or "Dungeon"
  local os = WDg.otherSet(key)
  local guide = guides[r.id]
  local m = { title = individual and inspected.name or r.name, tag = individual and "Boss" or "Encounter", sections = {}, encounter = rail }
  m.sub = rec.name .. DOT .. "boss " .. i .. " of " .. nB .. (level and (DOT .. "level " .. level) or "")
  m.lead = guide and guide[individual and 3 or 2] or r.name .. " is boss " .. i .. " of " .. nB .. " in " .. rec.name
    .. (EZ and (", a " .. kindWord:lower() .. " in " .. EZ) or "") .. "."
  local S = m.sections
  -- the map: the floors its place is on, its mark alone (the prototype's bossPage)
  local fl = floorsOf(key, orderOfRows(rows))
  if fl then
    local own = {}
    for k = 1, fl.n do
      local mine = {}
      for _, mk in ipairs(fl.marks[k] or EMPTY) do if mk.id == r.id then mine[#mine + 1] = mk end end
      if #mine > 0 then own[#own + 1] = { i = k, marks = mine } end
    end
    if #own > 0 then
      local pick = own[1]
      for _, o in ipairs(own) do if tostring(o.i) == tostring(picks.floor) then pick = o end end
      local art = artOf(fl, pick.i, key)
      if art then
        local options
        if #own > 1 then
          options = {}
          for k, o in ipairs(own) do
            options[k] = { key = tostring(o.i), label = (fl.info.fallback and o.i == fl.n) and WDg.FALLBACK_LABEL or tostring(o.i) }
          end
        end
        S[#S + 1] = { kind = "map", height = WDg.MAP_H,
          map = { art = art, zone = key, label = rec.name, floor = fl.n > 1 and pick.i or nil, marks = pick.marks },
          picker = options and { name = "floor", label = "Floor", options = options, selected = tostring(pick.i) } or nil,
          note = WDg.MAP_NOTE }
      end
    end
  end
  local quest = WDg.encounterQuest[r.id]
  if not individual and r.id == 1084 and dbCall("quest", quest) and not W().hidden("quest", quest) then
    S[#S + 1] = { kind = "text", title = "Forging Quel'Serrar", headLink = { text = "Open quest", kind = "quest", id = quest },
      text = "1. Place the Unfired Ancient Blade in the path of Onyxia's fire breath.\n2. Collect the Heated Ancient Blade before it cools.\n3. Defeat Onyxia and drive the heated blade into her corpse." }
  end
  S[#S + 1] = mechanics(actors, selected, individual, key, enc, npc, guide)
  local dr
  for _, facts in ipairs(collected) do
    local groups, total = WC.dropGroups(facts.drops)
    if total > 0 then
      dr = dr or { title = "Drops", kind = "list", groups = {}, columns = WC.DROP_COLUMNS, total = 0,
        itemOf = itemOf, link = itemLink }
      dr.total = dr.total + total
      for _, g in ipairs(groups) do
        local who = #members > 1 and (facts.name or supplementalName(facts.id))
        dr.groups[#dr.groups+1] = { title = who and (who .. DOT .. g.title) or g.title, sub = g.sub,
          rows = g.rows, npc = facts.id, name = who or nil }
      end
    end
  end
  -- a fight whose loot is in a chest (the part's bossChests): the chest's drops are a group of the boss's Drops,
  -- headed by the chest's name, after the creature's own (left-out items out)
  local chests, chestRows = WDg.bossChestDrops(r)
  if chests and #chestRows > 0 then
    dr = dr or { title = "Drops", kind = "list", link = itemLink, itemOf = itemOf }
    local groups = {}
    for _, g in ipairs(dr.groups or EMPTY) do groups[#groups + 1] = g end
    for _, c in ipairs(chests) do
      groups[#groups + 1] = { title = c.name, sub = plural(#c.rows, "item"), rows = c.rows, chest = c.id }
    end
    dr.groups, dr.total, dr.loading = groups, (dr.total or 0) + #chestRows, nil
  end
  local quests = relatedQuests(r, members, dr, not individual and helperOf(r.id))
  if not individual and quests then S[#S + 1] = quests end
  if dr then
    dr.headLink = { kind = "dungeon", id = key, variant = "loot:b" .. enc, text = "Instance drops" }
    encounterDrops(dr, npc, f and f.name or r.name)
  end
  S[#S + 1] = dr or { title = "Drops", kind = (f and not f.ready) and "text" or "empty",
    text = (f and not f.ready) and "Gathering..." or nil }
  if individual and quests then S[#S + 1] = quests end
  -- The recorded creature facts and the encounter totals are distinct.
  local me = (isTable(WC) and x) and WC.measured(x) or EMPTY
  local directoryName = npc and try(WD and WD.creatureName, npc)
  local cname = directoryName or supplementalName(npc) or (isTable(f) and f.name) or (npc and r.name)
  m.infobox = {
    groups = {
      { title = "Boss", rows = {
        { label = kindWord, value = rec.name, link = { kind = "dungeon", id = key } },
        { "Order", i .. " of " .. nB },
        npc and { label = "Creature", value = cname, link = directoryName and { kind = "creature", id = npc } or nil }
          or { "Creature", nil },
        { "Level", level },
        { "Rank", isTable(nr) and WDg.RANK[tonumber(nr.rank) or 0] or nil },
        { "Place", placeText(r, os) },
        { "Logged", loggedText(enc) },
        { label = "Loot", value = "All drops", link = { kind = "dungeon", id = key, variant = "loot" } } } },
      { title = "Fight", rows = { { "Health", me.healthBox or me.health }, { "Damage", WDg.melee(npc, me) }, { "Timings", nil } } },
    },
  }
  return m
end

-- The Loot page: every boss's kill drops (the dungeon's job: one boss's facts at a time, the page filled as each
-- lands), or one boss's, or one monster's; the prototype's slot and armour filters; hidden items left out.
WDg.SLOTS = { "Head", "Shoulders", "Chest", "Wrists", "Hands", "Waist", "Legs", "Feet", "Back", "Jewellery", "Weapon", "Other" }
WDg.ARMOURS = { "Cloth", "Leather", "Mail", "Plate" }
-- the prototype's inventory slot words (dungeons.js SLOTN)
WDg.SLOT_WORD = { "Head", "Neck", "Shoulders", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Finger",
  "Trinket", "One hand", "Off hand", "Ranged", "Back", "Two hand", "Bag", "Tabard", "Chest", "Main hand", "Off hand",
  "Held in the off hand", "Ammunition", "Thrown", "Ranged", nil, "Relic" }
WDg.MOB_LIMIT = 30           -- monsters the Loot page's box names
local function bucket(slot)
  local n = WDg.SLOT_WORD[tonumber(slot) or -1]
  if not n then return "Other" end
  if n == "Neck" or n == "Finger" or n == "Trinket" then return "Jewellery" end
  if n ~= "Hands" and (n:find("hand", 1, true) or n == "Ranged" or n == "Thrown" or n == "Relic") then return "Weapon" end
  if n == "Shirt" or n == "Tabard" or n == "Bag" or n == "Ammunition" then return "Other" end
  return n
end
WDg.bucket = bucket

local lootKept = setmetatable({}, { __mode = "k" })
-- a drop line with its slot, type, armour class, armour and DPS (a row of its own over the shared line)
local function lootRow(r)
  local hit = lootKept[r]
  if hit then return hit end
  local WI = NS.WikiItem
  local h = isTable(WI) and isFn(WI.head) and try(WI.head, r.item) or nil
  local slot, cls, sub = isTable(h) and tonumber(h.slot), isTable(h) and tonumber(h.class), isTable(h) and tonumber(h.subclass)
  local typeWord
  if isTable(WI) and cls then
    local s = isTable(WI.SUBCLASS) and WI.SUBCLASS[cls] or nil
    typeWord = (s and s[sub or -1]) or (isTable(WI.CLASS) and WI.CLASS[cls]) or nil
  end
  local C = part("Compendium")
  local nums = (C and isFn(C.itemNumbers)) and try(C.itemNumbers, r.item) or nil
  local armour = isTable(nums) and tonumber(nums.armor) or nil
  local dps = isTable(nums) and tonumber(nums.dps) or nil
  local row = setmetatable({ slotWord = WDg.SLOT_WORD[slot or -1], bucket = bucket(slot),
    arm = cls == 4 and WDg.ARMOURS[sub or -1] or nil, typeWord = typeWord,
    armour = (armour and armour > 0) and armour or nil, dps = (dps and dps > 0) and dps or nil,
    quality = r.quality == nil and isTable(h) and h.quality or nil }, { __index = r })
  lootKept[r] = row
  return row
end
WDg.lootRow = lootRow

WDg.LOOT_COLUMNS = {}
local function lootCols()
  if #WDg.LOOT_COLUMNS == 0 and isTable(WCx()) then
    local DC, L = WCx().DROP_COLUMNS, WDg.LOOT_COLUMNS
    L[1] = DC[1]
    L[2] = { key = "slotWord", title = "Slot", min = 64, flex = 0.3, text = function(r) return r.slotWord or "" end }
    L[3] = { key = "typeWord", title = "Type", min = 80, flex = 0.4, text = function(r) return r.typeWord or "" end }
    L[4] = { key = "armour", title = "Armour", kind = "number", width = 56, align = "RIGHT",
      text = function(r) return r.armour and W().num(r.armour) or "" end }
    L[5] = { key = "dps", title = "DPS", kind = "number", width = 48, align = "RIGHT",
      text = function(r) return r.dps and format("%.1f", r.dps) or "" end }
    L[6], L[7] = DC[2], DC[3]
  end
  return WDg.LOOT_COLUMNS
end

-- A boss's own chests by object, each with the name the page shows (the part's bossChests through WikiData; no
-- drops are read)
local function ownChests(key)
  local WD, own = WDx(), {}
  if not (key and isTable(WD) and isFn(WD.bossChests)) then return own end
  for _, r in ipairs(bossRows(key)) do
    for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do
      for _, o in ipairs(try(WD.bossChests, e) or EMPTY) do
        if tonumber(o) and own[o] == nil then own[o] = chestName(o, try(WD.objectName, o), r.name) end
      end
    end
  end
  return own
end
-- The chests with loot standing in a dungeon (the Compendium part's chestsIn, fifth round, through WikiData), named,
-- by name then id (the prototype's chestsOf); one the data has no name for is its boss's ("The Seven's Chest") or
-- "Unnamed Chest", numbered by object id when the dungeon has several (M1-204); a left-out one is not listed.
-- {} without the part
function WDg.chestsOf(d)
  local WD = WDx()
  local map = isTable(d) and isTable(d.rec) and d.rec.map or nil
  if not (map and isTable(WD) and isFn(WD.chestsIn)) then return {} end
  -- a boss's own chest keeps the name its boss gave it; the others the data does not name are told apart by number
  local own = ownChests(d.key or d.rec.key)
  local out, bare = {}, {}
  for _, o in ipairs(try(WD.chestsIn, map) or EMPTY) do
    if tonumber(o) and not W().hidden("object", o) then
      local row = { id = o, name = own[o] or chestName(o, try(WD.objectName, o)) }
      if row.name == UNNAMED then bare[#bare + 1] = row end
      out[#out + 1] = row
    end
  end
  if #bare > 1 then
    table.sort(bare, function(a, b) return a.id < b.id end)
    for i, row in ipairs(bare) do row.name = UNNAMED .. " " .. i end
  end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  return out
end

-- The name every page shows for a chest that stands in a dungeon or raid (M1-204 review: the item page's "Where to
-- get it" says "The Seven's Chest" too, never "object 169243"). nil for an object that stands in none.
function WDg.chestLabel(object)
  object = tonumber(object)
  if not object then return nil end
  if not chestLabels then
    chestLabels = {}
    for _, rec in ipairs(WDg.instances().list) do
      for _, c in ipairs(WDg.chestsOf({ rec = rec, key = rec.key })) do
        if chestLabels[c.id] == nil then chestLabels[c.id] = c.name end
      end
    end
  end
  return chestLabels[object]
end

-- d: WDg.gather's; mob: nil (every boss), "b<encounter>", "n<creature>", "o<object>"; mobFacts: that monster's facts
function WDg.lootModel(d, mob, mobFacts, picks)
  picks = isTable(picks) and picks or EMPTY
  if not isTable(d) then return WDg.model(nil) end
  local slot, arm = picks.slot or "all", picks.arm or "all"
  local function ok(lr) return (slot == "all" or lr.bucket == slot) and (arm == "all" or lr.arm == arm) end
  local G, shown, all, waiting, cnt = {}, 0, 0, false, {}
  local srcOf = {}
  local function add(id, title, rows, holder, hid, boss)
    local kept, n = {}, 0
    for _, r in ipairs(rows) do
      if r.item and not W().hidden("item", r.item) then
        n = n + 1
        local lr = lootRow(r)
        if boss then srcOf[lr] = bossSource(boss, r).source
        elseif holder then srcOf[lr] = sourcedLink(r.item, holder, hid, r.how or "kill").source end
        if ok(lr) then kept[#kept + 1] = lr end
      end
    end
    cnt[id], all, shown = n, all + n, shown + #kept
    if #kept > 0 then
      G[#G + 1] = { title = title, sub = (#kept < n) and (#kept .. " of " .. plural(n, "item")) or plural(n, "item"),
        key = id, name = boss and boss.name or title, encounter = boss and boss.id, rows = kept,
        npc = holder == "creature" and hid or nil, chest = holder == "object" and hid or nil }
    end
  end
  local mobName
  for _, b in ipairs(d.bosses) do
    local id = "b" .. b.id
    if not mob or mob == id then
      if mob then mobName = b.name end
      if b.dropsWait then waiting = true end
      if isTable(b.drops) then add(id, b.order .. ". " .. b.name, b.drops, "creature", b.npc, b) end
    elseif isTable(b.drops) then
      local n = 0
      for _, r in ipairs(b.drops) do if r.item and not W().hidden("item", r.item) then n = n + 1 end end
      cnt[id] = n
    end
  end
  -- the chests standing inside (the part's chestsIn, by name as the prototype's chestsOf): loaded only when picked
  local chests = WDg.chestsOf(d)
  local poolLine
  if mob and mob:sub(1, 1) == "o" then
    local o = tonumber(mob:sub(2))
    for _, c in ipairs(chests) do
      if c.id == o then
        mobName = c.name
        local WD = WDx()
        local rows = (isTable(WD) and isFn(WD.objectDrops)) and try(WD.objectDrops, o) or nil
        local pool = chestBand(o)
        if pool then
          -- a chest whose list is a level band's world drops: the one line (the prototype's longDrops)
          poolLine = "World drops for levels " .. pool.band_lo .. " to " .. pool.band_hi
        elseif isTable(rows) then add(mob, c.name, rows, "object", o) end
      end
    end
  end
  if mob and mob:sub(1, 1) == "n" then
    local npc = tonumber(mob:sub(2))
    local nr = npc and dbCall("npc", npc) or nil
    mobName = isTable(nr) and nr.name or ("creature " .. tostring(npc))
    if isTable(mobFacts) then
      if not mobFacts.ready then waiting = true end
      local WC = WCx()
      for _, g in ipairs(WC and WC.dropGroups(mobFacts.drops) or EMPTY) do
        if g.how == "kill" then add(mob, mobName, g.rows, "creature", npc) end
      end
    end
  end
  local m = { title = d.name .. " loot", tag = "Loot", sections = {}, questHome = {} }
  for _, id in ipairs(d.quests or EMPTY) do m.questHome[id] = true end
  m.sub = mobName and ("What " .. mobName .. " drops")
    or "What each boss drops. Pick a monster at the right for its own drops."
  m.facts = { { { label = d.kind == "raid" and "Raid" or "Dungeon", value = d.name, link = { kind = "dungeon", id = d.key } } } }
  local S = m.sections
  local armOpts = { { key = "all", label = "All armour" } }
  for _, a in ipairs(WDg.ARMOURS) do armOpts[#armOpts + 1] = { key = a, label = a } end
  S[#S + 1] = { kind = "facts", facts = {}, picker = { name = "arm", options = armOpts, selected = arm } }
  -- the slots in two rows (one row does not fit the page's column); the second row marks nothing when the slot
  -- picked is in the first (the picker's noDefault)
  local row1, row2 = { { key = "all", label = "All" } }, {}
  for k, s in ipairs(WDg.SLOTS) do
    if k <= 6 then row1[#row1 + 1] = { key = s, label = s } else row2[#row2 + 1] = { key = s, label = s } end
  end
  S[#S + 1] = { kind = "facts", facts = {}, picker = { name = "slot", label = "Slot", options = row1, selected = slot, noDefault = true } }
  S[#S + 1] = { kind = "facts", facts = {}, picker = { name = "slot", options = row2, selected = slot, noDefault = true } }
  local more = waiting and " so far" or ""
  S[#S + 1] = { kind = "list", columns = lootCols(), groups = G, itemOf = itemOf,
    link = function(r) local l = itemLink(r) l.source = srcOf[r] return l end,
    loading = (waiting and #G == 0) or nil,
    empty = (not waiting and #G == 0) and (poolLine or ((slot ~= "all" or arm ~= "all") and "Nothing here matches." or nd())) or nil,
    note = "Showing " .. W().num(shown) .. " of " .. W().num(all) .. " items" .. more .. "." }
  -- the box: every boss and the monsters inside, each a link to its own drops (the prototype's left column)
  local B = { { label = "All", value = "All bosses", link = { kind = "dungeon", id = d.key, variant = "loot" } } }
  for _, b in ipairs(d.bosses) do
    local c = cnt["b" .. b.id]
    B[#B + 1] = { label = tostring(b.order), value = b.name .. (c and (DOT .. c) or ""),
      link = { kind = "dungeon", id = d.key, variant = "loot:b" .. b.id } }
  end
  local M = {}
  for k, t in ipairs(d.trash or EMPTY) do
    if k > WDg.MOB_LIMIT then
      M[#M + 1] = { "More", plural(#d.trash - WDg.MOB_LIMIT, "monster") .. ": " .. "on the dungeon page" }
      break
    end
    -- (a row with an empty label is not drawn: Wiki.normalise's factOf)
    M[#M + 1] = { label = W().levels(t.minLevel, t.maxLevel) or "Monster", value = t.name,
      link = { kind = "dungeon", id = d.key, variant = "loot:n" .. t.id } }
  end
  if #M == 0 then M[1] = { "Monsters", d.trashWait and "..." or nil } end
  local CH = {}
  for _, c in ipairs(chests) do
    local n = cnt["o" .. c.id]
    CH[#CH + 1] = { label = "Chest", value = c.name .. (n and (DOT .. n) or ""),
      link = { kind = "dungeon", id = d.key, variant = "loot:o" .. c.id } }
  end
  if #CH == 0 then CH[1] = { "Chests", nil } end
  m.infobox = { groups = {
    { title = "Bosses", rows = B },
    { title = "Monsters", rows = M },
    { title = "Chests", rows = CH },
  } }
  return m
end

-- two works as one: the first, then the second
function both(a, b)
  return {
    step = function()
      if not a.done() then a.step() return true end
      if not b.done() then return b.step() end
      return false
    end,
    done = function() return a.done() and b.done() end,
    cancel = function() pcall(a.cancel) pcall(b.cancel) end,
  }
end

function WDg.build(id, variant, ctx)
  if type(id) == "string" and hiddenPlace(id) then
    local z = dbCall("zone", id)
    return { title = isTable(z) and z.name or tostring(id), tag = "Dungeon", lead = W().HIDDEN }
  end
  local key = WDg.keyOf(id)
  if not key then return WDg.model(nil) end
  local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
  local vk, arg, member = variantOf(variant)
  if vk == "boss" then return WDg.bossModel(key, arg, picks, member, ctx and ctx.bookmark) end
  local rec = WDg.instances().byKey[key]
  local job = jobs[key]
  local visibility = NS.Model.questVisibilityKey()
  if job and (job.rec ~= rec or job.visibility ~= visibility or job.items ~= part("Items")
      or job.world ~= part("World")) then job.work.cancel() end
  if not job or job.cancelled then
    job = newJob(rec)
    jobs[key], job.visibility = job, visibility
    job.items, job.world = part("Items"), part("World")
  end
  if vk == "loot" then
    local mobF
    local npc = type(arg) == "string" and arg:sub(1, 1) == "n" and tonumber(arg:sub(2)) or nil
    local WD, WC = WDx(), WCx()
    if npc and not W().hidden("creature", npc) and isTable(WD) and isFn(WD.creature) and isTable(WC) then
      mobF = WD.creature(npc, { side = WC.side() })
    end
    if isTable(mobF) and not mobF.ready then
      W().wait(jobDone(job) and WC.workOf(mobF) or both(job.work, WC.workOf(mobF)))
    elseif not jobDone(job) then W().wait(job.work) end
    return WDg.lootModel(WDg.gather(key, { job = job }), arg, mobF, picks)
  end
  job.overview = true
  if not jobDone(job) then W().wait(job.work) end
  local mapFloor = picks.mapChoice and picks.mapChoice.floor
  return WDg.model(WDg.gather(key, { job = job, floor = mapFloor or picks.floor, guide = true }), picks)
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every open dungeon and raid (dungeons_0.png)
---------------------------------------------------------------------------------------------------------------

local landKept
function WDg.landRows()
  local I = WDg.instances()
  scanFresh()
  local env = try(NS.env)
  local visibility = NS.Model.questVisibilityKey(env)
  if landKept and landKept.instances == I and landKept.scan == SC.done and landKept.visibility == visibility then
    return landKept.D, landKept.R
  end
  local D, R = {}, {}
  for _, r in ipairs(I.list) do
    local b = bossRows(r.key)
    local lvls = SC.done and r.zoneNo and SC.levels and SC.levels[r.zoneNo] or nil
    local _, players = WDg.lockout(r.map, r.kind)
    local row = { key = r.key, name = r.name, type = r.kind == "raid" and "Raid" or "Dungeon",
      lo = lvls and lvls.lo or nil,
      levelText = levelText(lvls) or (not SC.done and "..." or nil), players = players,
      zone = r.entrance and zoneName(r.entrance.map) or nil, door = xy(r.entrance), bosses = #b > 0 and #b or nil,
      quests = #WDg.questIds(r.key, env) }
    if r.kind == "raid" then R[#R + 1] = row else D[#D + 1] = row end
  end
  local function byLevel(a, b)
    if a.lo == nil and b.lo == nil then return a.name < b.name end
    if a.lo == nil then return false end
    if b.lo == nil then return true end
    if a.lo ~= b.lo then return a.lo < b.lo end
    return a.name < b.name
  end
  table.sort(D, byLevel)
  table.sort(R, byLevel)
  landKept = { scan = SC.done, D = D, R = R, instances = I, visibility = visibility }
  return D, R
end
function WDg.forgetLand() landKept = nil end

local function landLink(r) return { kind = "dungeon", id = r.key } end
-- the player's zone (NS.env().map, the game's map id), for the Zone picker's "My zone"
function WDg.myMap()
  if not isFn(NS.env) then return nil end
  local ok, e = pcall(NS.env)
  return ok and isTable(e) and tonumber(e.map) or nil
end
-- Every view uses the same list. Tabs give each group its own query, sort, selection and scroll in Wiki history.
function WDg.landing(opts)
  opts = isTable(opts) and opts or EMPTY
  local D, R = WDg.landRows()
  local mine = opts.zone == "mine"
  local map = mine and (opts.map or WDg.myMap()) or nil
  local where = map and zoneName(map)
  if mine then
    -- UI map ids include upper floors. Never compare an outdoor map with an instance id.
    local by = WDg.instances().byKey
    local key = map and part("Maps") and NS.WikiPlaceData and try(NS.WikiPlaceData.dungeonOf, map)
    where = where or (by[key] and by[key].name) or "your zone"
    local function nearby(rows)
      local out = {}
      for _, r in ipairs(rows) do
        local e = by[r.key].entrance
        if map and (r.key == key or r.key == "m" .. map or (e and e.map == map)) then
          out[#out + 1] = r
        end
      end
      return out
    end
    D, R = nearby(D), nearby(R)
  end
  local all = {}
  for _, rows in ipairs({D, R}) do for _, r in ipairs(rows) do all[#all + 1] = r end end
  local picker = { name = "zone", label = "Zone", selected = mine and "mine" or "all",
    options = { { "all", "All zones" }, { "mine", "My zone" } } }
  local function tab(key, label, rows)
    local empty = mine and ("No matches in " .. where .. ". Choose All zones to see other destinations.")
      or "No destinations available."
    return { key = key, label = label, count = #rows, sections = {
      { kind = "list", key = "destinations", rows = rows, columns = WDg.LAND_COLUMNS, link = landLink,
        picker = picker, empty = empty },
    } }
  end
  return { title = "Dungeons and raids", sub = WDg.LAND_NOTE, tabsAt = "head",
    tabs = { tab("all", "All", all), tab("dungeons", "Dungeons", D), tab("raids", "Raids", R) } }
end

-- the scan is let go a while after the player leaves the section (it is small, but nothing is kept for the session)
local inSection = false
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c ~= nil and (c.kind == "dungeon" or c.kind == "dungeons")
  if inSection and not here then
    local function free()
      local cc = Wk.current()
      if cc and (cc.kind == "dungeon" or cc.kind == "dungeons") then return end
      WDg.resetScan()
      indexed = {}
      landKept = nil
    end
    if isFn(NS.after) then NS.after(WDg.LIST_KEEP, free) else free() end
  end
  inSection = here
end
WDg.onWiki = onWiki

-- the Browse tree's lines: "All dungeons and raids", then every open dungeon (the game's level order), raids last
function WDg.children()
  local out = { { title = "All dungeons and raids", kind = "dungeons" } }
  for _, r in ipairs(WDg.instances().list) do
    out[#out + 1] = { title = r.name .. (r.kind == "raid" and " (raid)" or ""), kind = "dungeon", id = r.key }
  end
  return out
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("dungeon", { section = "dungeons",
    title = function(id, variant)
      local k = WDg.keyOf(id)
      local r = k and WDg.instances().byKey[k]
      if not r then return nil end
      local vk, arg = variantOf(variant)
      if vk == "loot" then return r.name .. " loot" end
      if vk == "boss" then local b = bossOf(k, arg) return b and b.name or nil end
      return r.name
    end,
    -- the boss and Loot pages sit under their dungeon (the prototype's path)
    crumbs = function(id, variant)
      if not variantOf(variant) then return nil end
      local k = WDg.keyOf(id)
      local r = k and WDg.instances().byKey[k]
      return r and { { r.name, "dungeon", k } } or nil
    end,
    build = function(id, variant, ctx) return WDg.build(id, variant, ctx) end })
  Wk.register("dungeons", { children = WDg.children(), build = function(id, variant, ctx)
    scanFresh()
    if not SC.done then Wk.wait({ step = WDg.scanStep, done = function() return SC.done end }) end
    local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
    return WDg.landing({ zone = picks.zone })
  end })
  if not WDg.listening and isFn(Wk.listen) then WDg.listening = true Wk.listen(onWiki) end
  return true
end
WDg.register = register
register()

return WDg
