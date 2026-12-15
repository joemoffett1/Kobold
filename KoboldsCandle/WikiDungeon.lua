-- Kobold's Candle: the Compendium's dungeon and raid pages (ticket M1-046, notes/wiki-dungeon.md). LOGIC ONLY: no game
-- call, no frame. The layout is the HTML prototype's (docs/work/kobolds-compendium/prototype/sections/dungeons.js,
-- tools/shots/dungeons_0.png and dungeons_1.png), frozen by the owner: the same blocks in the same order with the same
-- words and source marks. WikiPage.lua draws the model; the floor's picture is Candle's own (NS.Dungeon.artMap, drawn
-- by CandleMap in WikiMap.thumb); a click on it is "Show on map" (the game's map, WikiMap.show).
--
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
-- Blocks, in the prototype's order (dungeons.js page()): the sub line, the Door line (Zone, At, Key or quest to enter,
-- Lockout; then the Loot link), the map with its floor picker and numbered boss marks, Bosses (No., Boss, Level, Place:
-- each boss a link to its BOSS page, the variant "boss:<encounter>"; its creature found by WikiMap.bossNpcs), Drops
-- (each boss's kill drops, one line per item: WikiCreature's merge),
-- Boss fights (Health, Logged; abilities, damage and timings "no data yet": owner, M1-019-D2), Monsters inside, Quests
-- inside. The info box: the door's zone map (its click: "Show on map") and the dungeon's facts.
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
WDg.LOOT_LIMIT = 5            -- lines a boss's drops show before "show all N drops"
WDg.LIST_KEEP = 30            -- seconds the spawn scan is kept after the player leaves the section
WDg.MAP_H = 230
WDg.FALLBACK_LABEL = "minimap"
WDg.MARKS_NOTE = "~ not seen in WoW Forever: the original game's number (drops), worked out by Kobold DB (levels)"
  .. " \194\183 F a WoW Forever source without a count"
  .. " \194\183 C counted in WoW Forever by players"
WDg.LAND_NOTE = "Levels are worked out from the monsters inside ~. Raids: the three seen open in WoW Forever on"
  .. " 2026-12-12; every other raid stays out until it is known to be open. Battlegrounds are under PvP."
WDg.MAP_NOTE = "Numbered squares: the bosses; a faint one: its floor is not sure. Places are where the boss was logged."
WDg.NO_CREATURE_NOTE = "A boss with no creature in the data shows \"no data yet\" for its level and loot."
WDg.FIGHT_NOTE = "Health measured in WoW Forever; Logged: fights EG Link's players logged. Abilities: on each boss's creature page."
  .. " Damage and timings: "
WDg.TRASH_NOTE = "Places: how many spawn points each has inside."
WDg.DROPS_NOTE = "What each boss's creature drops when killed; its page has the rest."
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
  local of = WDx().dataOf()
  if WDx().stale(inst) then inst = nil end
  if inst then return inst end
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
      local rec = { key = k, name = tostring(z.name or k), kind = z.kind, zoneNo = tonumber(k:match("^[md](%d+)$")),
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
  inst = { list = list, byKey = by, of = of }
  return inst
end
function WDg.forget() inst = nil end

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
-- Players (fix round of the wiring review, 2026-12-13): a dungeon's normal-mode lockout row (reset 0) first, the same
-- row the Lockout line words "No lockout (5 players)", so the page never shows two counts; the part's maxPlayers only
-- for a raid (Onyxia's Lair 40); else any row's max_players; else nil ("no data yet"). kind: "dungeon" | "raid"
-- (looked up by map when not given). Since the part's fifth round maxPlayers IS the group size (a dungeon's
-- normal-mode row, a raid's Map.MaxPlayers; nil for Hyjal Summit and The Barrow Deeps): on 2026121308 both ways give
-- the same for all 31 open instances (26 dungeons 5, Blackrock Spire and Krol'dok Stronghold 10, Onyxia's Lair 40,
-- Hyjal Summit and The Barrow Deeps no data yet), so the row stays first and an older part's cap is never shown.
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
  local out = {}
  for _, l in ipairs(L) do
    if isTable(l) then
      players = players or tonumber(l.max_players)
      if l.seen == "owner" then out[#out + 1] = "Weekly lockout (seen in game)"
      elseif (tonumber(l.reset) or 0) == 0 then
        -- the lockout row's own size, as the prototype words it (dungeons.js: l[1])
        out[#out + 1] = "No lockout" .. (tonumber(l.max_players) and (" (" .. l.max_players .. " players)") or "")
      elseif tonumber(l.reset_days) then out[#out + 1] = "Resets every " .. l.reset_days .. " days"
      else out[#out + 1] = "Resets, " .. nd() end
    end
  end
  return #out > 0 and concat(out, "; ") or nil, players
end

-- the quests filed under the dungeon's zone (not "not in the game yet", not left out)
function WDg.questIds(key)
  local z = dbCall("zone", key)
  local out = {}
  for _, id in ipairs(isTable(z) and isTable(z.quests) and z.quests or EMPTY) do
    local ng = dbCall("notInGame", id)
    if not ng and not W().hidden("quest", id) then out[#out + 1] = id end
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
        chests[#chests + 1] = { id = o, name = try(WD.objectName, o) or ("object " .. o) }
        for _, d in ipairs(try(WD.objectDrops, o) or EMPTY) do rows[#rows + 1] = d end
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

local function resolveNpcs(job)
  local rec = job.rec
  local names, encs = {}, {}
  for _, r in ipairs(job.bosses) do
    names[#names + 1] = r.name
    encs[r.name] = isTable(r.ids) and r.ids or r.id
  end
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
  job.npcs = isTable(got) and got or {}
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
      local npc = job.npcs[r.name]
      if npc and not seen[npc] then seen[npc] = true job.order[#job.order + 1] = npc end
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

local function jobDone(job)
  return job.cancelled or (job.npcs ~= nil and SC.done and job.asked and factsReady(job))
end

local function newJob(rec)
  local job = { rec = rec, bosses = bossRows(rec.key) }
  job.work = {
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
      return not factsReady(job)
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
  local text = r.note or ((r.placed or p) and "logged" or nil)
  if os and isTable(b.floorPlace) and isTable(b.floorPlace.floors) then
    local fs = {}
    for _, n in ipairs(b.floorPlace.floors) do
      for i, f in ipairs(os.floors) do if f.n == n then fs[#fs + 1] = i end end
    end
    table.sort(fs)
    if #fs > 0 then text = floorList(fs) end
  end
  if text == nil or text == "not placed" then return text end
  local mk = p and (p.source == "eg-link" and "F" or (p.source and "~" or nil)) or nil
  local WC = WCx()
  return (mk and WC and WC.mark) and WC.mark(mk, text) or text
end

local function loggedText(encounter)
  local C = part("Compendium")
  local e = (C and isFn(C.encounter) and encounter) and try(C.encounter, encounter) or nil
  if not isTable(e) or not tonumber(e.pulls) then return nil end
  return W().num(e.kills or 0) .. " kills of " .. W().num(e.pulls) .. " pulls " .. tostring(e.mark or "C")
end

-- The painted floors of ANOTHER picture set (M1-046 fix round). The data (KoboldDB_Maps' dungeonFloors) gives each
-- painted floor's box by its picture folder; Candle's art (Dungeon.ART) draws one folder. When none of Candle's
-- floors has a box in the data and the data's boxes are of another folder of the same dungeon (Scholomance: Candle
-- draws the newer "Scholomance" set, which the data marks unfit; every box and every boss place is on
-- "ScholomanceOLD"), the page draws the data's own set, with its marks. -> { folder, name, art, map, entry,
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
      key = key }
    for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do orderOf[e] = r.order end
    if npc then
      npcSet[npc] = true
      local rr = dbCall("npc", npc)
      if isTable(rr) then b.level = W().levels(rr.minLevel, rr.maxLevel) end
      local f = job.facts and job.facts[npc] or nil
      if isTable(f) then
        local WC = WCx()
        if WC then
          local groups = WC.dropGroups(f.drops)
          for _, g in ipairs(groups) do if g.how == "kill" then b.drops = g.rows end end
          local me = WC.measured(WC.extra(f))
          b.health = me.healthBox or me.health
        end
        if not f.ready and not f.cancelled then b.dropsWait = true end
      elseif not job.asked then b.dropsWait = true end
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
    local pick = tonumber(opts.floor)
    if not (pick and pick >= 1 and pick <= d.floors.n) then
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
WDg.BOSS_COLUMNS_NOLEVEL = { BC.no, BC.boss, BC.place }
WDg.BOSS_COLUMNS_NOPLACE = { BC.no, BC.boss, BC.level }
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
local function giverName(r)
  if r.giverName then return r.giverName end
  return r.giver and ("creature " .. tostring(r.giver)) or nd()
end
WDg.QUEST_COLUMNS = {}
WDg.LAND_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 150, flex = 1 },
  { key = "levels", title = "Levels", width = 80, align = "RIGHT", value = function(r) return r.lo end,
    text = function(r) return r.levelText or nd() end },
  { key = "players", title = "Players", kind = "number", width = 56, align = "RIGHT",
    text = function(r) return r.players and tostring(r.players) or nd() end },
  { key = "zone", title = "Zone", min = 110, flex = 0.6, text = function(r) return r.zone or nd() end },
  { key = "door", title = "Door at", width = 80, text = function(r) return r.door or nd() end },
  { key = "bosses", title = "Bosses", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.bosses and tostring(r.bosses) or nd() end },
  { key = "quests", title = "Quests", kind = "number", width = 50, align = "RIGHT" },
}
local function questCols()
  if #WDg.QUEST_COLUMNS == 0 and isTable(WCx()) then
    local QC = WCx().QUEST_COLUMNS
    WDg.QUEST_COLUMNS[1], WDg.QUEST_COLUMNS[2], WDg.QUEST_COLUMNS[3] = QC[1], QC[2], QC[3]
    WDg.QUEST_COLUMNS[4] = { key = "from", title = "From", kind = "link", min = 110, flex = 0.6, text = giverName,
      value = giverName }
  end
  return WDg.QUEST_COLUMNS
end

-- a boss row opens its boss page (a variant of the dungeon page keyed by the encounter; the prototype's dungeons:2)
local function bossLink(r) return r.key and r.id and { kind = "dungeon", id = r.key, variant = "boss:" .. r.id } or nil end
WDg.bossLink = bossLink
local function creatureLink(r) return { kind = "creature", id = r.id } end
local function questLink(r, key)
  if key == "from" then return r.giver and { kind = "creature", id = r.giver } or nil end
  return { kind = "quest", id = r.quest }
end
local function itemLink(r) return { kind = "item", id = r.item } end
local function itemOf(r) return r.item end

-- the quests inside: { quest, level, giver, giverName } (one read per quest, kept per id list)
local questKept = setmetatable({}, { __mode = "k" })
local function questRows(ids)
  local hit = questKept[ids]
  if hit then return hit end
  local out = {}
  for _, id in ipairs(ids) do
    local q = dbCall("quest", id)
    local giver = isTable(q) and isTable(q.starts) and isTable(q.starts.npc) and q.starts.npc[1] or nil
    local g = giver and dbCall("npc", giver) or nil
    out[#out + 1] = { quest = id, level = isTable(q) and q.level or nil, giver = giver,
      giverName = isTable(g) and g.name or nil }
  end
  table.sort(out, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  questKept[ids] = out
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The page model
---------------------------------------------------------------------------------------------------------------

local function levelText(lvls) return lvls and ("~ " .. W().levels(lvls.lo, lvls.hi)) or nil end
local function xy(e) return (e and e.x and e.y) and format("%.1f, %.1f", e.x, e.y) or nil end

function WDg.model(d, opts)
  opts = isTable(opts) and opts or {}
  if not isTable(d) then return { title = "Dungeon", lead = "Not in the database: " .. nd() .. "." } end
  local kindWord = d.kind == "raid" and "Raid" or "Dungeon"
  local m = { title = d.name, tag = kindWord, sections = {}, notes = { WDg.MARKS_NOTE } }
  local nB = #d.bosses
  local lvT = levelText(d.levels)
  local EZ = d.entrance and d.entrance.zone or nil

  -- the sub line: what the data has, then what it lacks in one "no data yet" (the prototype's)
  local sub, gap = {}, {}
  sub[#sub + 1] = EZ or nil
  if d.players then sub[#sub + 1] = d.players .. " players" else gap[#gap + 1] = "players" end
  if lvT then sub[#sub + 1] = "levels " .. lvT elseif not d.levelsWait then gap[#gap + 1] = "levels" end
  if nB > 0 then sub[#sub + 1] = bossWord(nB) else gap[#gap + 1] = "bosses" end
  if #gap > 0 then
    local gw = #gap > 1 and (concat(gap, ", ", 1, #gap - 1) .. " and " .. gap[#gap]) or gap[1]
    sub[#sub + 1] = gw .. " " .. nd()
  end
  m.sub = concat(sub, DOT)

  -- the lead (the prototype's dungeon page has none: composed from the same facts)
  local lead = d.name .. " is a " .. kindWord:lower()
  if d.players then lead = lead .. " for " .. d.players .. " players" end
  if lvT then lead = lead .. ", levels " .. lvT end
  if EZ then lead = lead .. "; its door is in " .. EZ .. (xy(d.entrance) and (" at " .. xy(d.entrance)) or "") end
  lead = lead .. "."
  if nB > 0 then lead = lead .. " " .. bossWord(nB) .. " in the game's order." end
  m.lead = lead

  -- the Door line: Zone, At, Key or quest to enter (no data: the database has no dungeon keys), Lockout
  m.facts = { {
    d.entrance and { label = "Zone", value = EZ or ("map " .. d.entrance.map), link = { kind = "place", id = d.entrance.map } }
      or { "Zone", nil },
    { "At", xy(d.entrance) },
    { "Key or quest to enter", nil },
    { "Lockout", d.lockout },
  }, {
    -- the prototype's "Loot" button: the dungeon's Loot page
    { label = "Loot", value = "All " .. d.name .. " loot", link = { kind = "dungeon", id = d.key, variant = "loot" } },
  } }

  local S = m.sections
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
      map = { art = d.art, zone = d.key, label = d.name, floor = fl.n > 1 and d.floor or nil, marks = fl.marks[d.floor] },
      picker = options and { name = "floor", label = "Floor", options = options, selected = tostring(d.floor) } or nil,
      note = WDg.MAP_NOTE }
  else
    S[#S + 1] = { kind = "facts", facts = { { { "Map", nil } } } }
  end

  -- Bosses: a column the data leaves empty for every boss is left out, with one line under the table
  local anyLv, anyPl, noNpc = false, false, false
  for _, b in ipairs(d.bosses) do
    if b.level then anyLv = true end
    if b.place then anyPl = true end
    if not b.npc then noNpc = true end
  end
  local cols = (anyLv and anyPl) and WDg.BOSS_COLUMNS or (anyLv and WDg.BOSS_COLUMNS_NOPLACE)
    or (anyPl and WDg.BOSS_COLUMNS_NOLEVEL) or WDg.BOSS_COLUMNS_BARE
  local bnote
  if nB > 0 and not d.bossesWait and (not anyLv or not anyPl) then
    bnote = ((not anyLv and not anyPl) and "Levels and places" or (not anyLv and "Levels" or "Places"))
      .. " of these bosses: " .. nd() .. "."
  end
  if nB > 0 and not d.bossesWait and anyLv and noNpc then bnote = WDg.NO_CREATURE_NOTE end
  S[#S + 1] = { title = "Bosses", kind = "list", rows = d.bosses, columns = cols, limit = math.max(nB, 1), link = bossLink,
    loading = (d.bossesWait and nB == 0) or nil, note = bnote }

  -- Drops: each boss's kill drops, a group a boss (one line per item: WikiCreature's merge), 5 lines each, then all
  local all = opts.all == true
  local G, total, cutAny, waiting = {}, 0, false, false
  for _, b in ipairs(d.bosses) do
    if b.dropsWait then waiting = true end
    local rows = b.drops
    if isTable(rows) and #rows > 0 then
      total = total + #rows
      local cut = rows
      if not all and #rows > WDg.LOOT_LIMIT then
        cut = {}
        for i = 1, WDg.LOOT_LIMIT do cut[i] = rows[i] end
        cutAny = true
      end
      G[#G + 1] = { title = b.order .. ". " .. b.name, sub = (#cut < #rows) and (#cut .. " of " .. W().num(#rows)) or plural(#rows, "item"),
        rows = cut }
    end
  end
  local more
  if cutAny then more = { text = "show all " .. W().num(total) .. " drops", name = "loot", key = "all" }
  elseif all and total > 0 then more = { text = "show fewer", name = "loot", key = "few" } end
  local WC = WCx()
  S[#S + 1] = { title = "Drops", kind = "list", columns = WC and WC.DROP_COLUMNS or {}, groups = G, more = more,
    link = itemLink, itemOf = itemOf, loading = (waiting and #G == 0) or nil, total = total,
    note = #G > 0 and WDg.DROPS_NOTE or nil }

  -- Boss fights: health measured in Forever and the logged fights; abilities, damage and timings: none shipped yet
  S[#S + 1] = { title = "Boss fights", kind = "list", rows = d.bosses, columns = WDg.FIGHT_COLUMNS, limit = math.max(nB, 1),
    link = bossLink, note = nB > 0 and (WDg.FIGHT_NOTE .. nd() .. ".") or nil }

  -- Monsters inside
  S[#S + 1] = { title = "Monsters", kind = "list", rows = d.trash or EMPTY, columns = WDg.TRASH_COLUMNS, limit = 15,
    link = creatureLink, loading = d.trashWait or nil, note = (d.trash and #d.trash > 0) and WDg.TRASH_NOTE or nil,
    expandText = function(t) return "show all " .. W().num(t) .. " monsters" end }

  -- Quests inside
  local QR = questRows(d.quests)
  S[#S + 1] = { title = "Quests inside", kind = "list", rows = QR, columns = questCols(), limit = 15, link = questLink }

  -- the info box: the door's zone map (a click: Show on map) and the facts
  m.infobox = {
    picture = d.entrance and { zone = EZ or ("m" .. d.entrance.map), map = d.entrance.map, x = d.entrance.x,
      y = d.entrance.y, label = (EZ or ("map " .. d.entrance.map)) .. DOT .. "door" } or nil,
    groups = {
      { title = kindWord, rows = {
        { "Players", d.players and tostring(d.players) or nil },
        { "Levels", lvT or (d.levelsWait and "..." or nil) },
        { "Bosses", nB > 0 and tostring(nB) or nil },
        { "Quests", #QR > 0 and tostring(#QR) or nil },
        { "Lockout", d.lockout } } },
      { title = "Door", rows = {
        d.entrance and { label = "Zone", value = EZ or ("map " .. d.entrance.map), link = { kind = "place", id = d.entrance.map } }
          or { "Zone", nil },
        { "At", xy(d.entrance) },
        { "Key or quest to enter", nil } } },
    },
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
  local enc = v:match("^boss:(%d+)$")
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

-- The boss page. Its blocks are the creature page's own (WikiCreature.model's Abilities and Drops over WikiData's
-- facts of the boss's creature, found by the one resolver WikiMap.bossNpcs), the boss's place on its own floors with
-- its mark alone, and the boss's and the fight's facts in the info box. A boss with no creature known keeps its page:
-- its abilities and drops are "no data yet".
function WDg.bossModel(key, enc, picks)
  picks = isTable(picks) and picks or EMPTY
  local rec = WDg.instances().byKey[key]
  local r, i, rows = bossOf(key, enc)
  if not (rec and r) then return { title = "Boss", tag = "Boss", lead = "Not in the database: " .. nd() .. "." } end
  local nB = #rows
  local job = { rec = rec, bosses = rows }
  resolveNpcs(job)
  local npc = job.npcs[r.name]
  local WD, WC = WDx(), WCx()
  local f, x
  if npc and isTable(WD) and isFn(WD.creature) and isTable(WC) then
    f = WD.creature(npc, { side = isFn(WC.side) and WC.side() or "A" })
    if isTable(f) and not f.ready then W().wait(WC.workOf(f)) end
    x = isTable(f) and WC.extra(f) or nil
  end
  local cm = (isTable(f) and isTable(WC)) and WC.model(f, x, { all = picks.drops == "all" }) or nil
  local nr = npc and dbCall("npc", npc) or nil
  local level = isTable(nr) and W().levels(nr.minLevel, nr.maxLevel) or nil
  local EZ = rec.entrance and zoneName(rec.entrance.map) or nil
  local kindWord = rec.kind == "raid" and "Raid" or "Dungeon"
  local os = WDg.otherSet(key)
  local m = { title = r.name, tag = "Boss", sections = {}, notes = { WDg.MARKS_NOTE } }
  m.sub = rec.name .. DOT .. "boss " .. i .. " of " .. nB .. (level and (DOT .. "level " .. level) or "")
  m.lead = r.name .. " is boss " .. i .. " of " .. nB .. " in " .. rec.name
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
  -- Abilities and Drops: the creature page's own blocks
  local ab, dr
  for _, s in ipairs(cm and cm.sections or EMPTY) do
    if s.title == "Abilities" then ab = s elseif s.title == "Drops" then dr = s end
  end
  S[#S + 1] = ab or { title = "Abilities", kind = "empty" }
  -- a fight whose loot is in a chest (the part's bossChests): the chest's drops are a group of the boss's Drops,
  -- headed by the chest's name, after the creature's own (left-out items out)
  local chests, chestRows = WDg.bossChestDrops(r)
  if chests and #chestRows > 0 then
    local names = {}
    for k, c in ipairs(chests) do names[k] = c.name or ("object " .. c.id) end
    local G = {}
    for _, g in ipairs(dr and dr.kind == "list" and dr.groups or EMPTY) do G[#G + 1] = g end
    G[#G + 1] = { title = concat(names, ", "), sub = plural(#chestRows, "item"), rows = chestRows }
    local base = (dr and dr.kind == "list") and dr or { title = "Drops", kind = "list", link = itemLink, itemOf = itemOf,
      columns = isTable(WC) and WC.DROP_COLUMNS or {} }
    local nd2 = {}
    for k2, v2 in pairs(base) do nd2[k2] = v2 end
    nd2.groups, nd2.rows = G, nil
    nd2.total = (tonumber(base.total) or 0) + #chestRows
    nd2.loading = nil
    dr = nd2
  end
  S[#S + 1] = dr or { title = "Drops", kind = (f and not f.ready) and "text" or "empty",
    text = (f and not f.ready) and "Gathering..." or nil }
  -- the way on: the bosses before and after, the dungeon's loot of this boss
  local nav = {}
  local pv, nx = rows[i - 1], rows[i + 1]
  if pv then nav[#nav + 1] = { label = "Before", value = (i - 1) .. ". " .. pv.name, link = bossLink({ key = key, id = pv.id }) } end
  if nx then nav[#nav + 1] = { label = "Next", value = (i + 1) .. ". " .. nx.name, link = bossLink({ key = key, id = nx.id }) } end
  nav[#nav + 1] = { label = "Loot", value = "All " .. rec.name .. " loot",
    link = { kind = "dungeon", id = key, variant = "loot:b" .. r.id } }
  S[#S + 1] = { kind = "facts", facts = { nav } }
  -- the info box: the creature's picture, the boss, the fight
  local me = (isTable(WC) and x) and WC.measured(x) or EMPTY
  local cname = isTable(nr) and nr.name or (isTable(f) and f.name) or nil
  m.infobox = {
    model = npc and { creature = npc } or nil,
    groups = {
      { title = "Boss", rows = {
        { label = kindWord, value = rec.name, link = { kind = "dungeon", id = key } },
        { "Order", i .. " of " .. nB },
        npc and { label = "Creature", value = cname or ("creature " .. npc), link = { kind = "creature", id = npc } }
          or { "Creature", nil },
        { "Level", level },
        { "Rank", isTable(nr) and WDg.RANK[tonumber(nr.rank) or 0] or nil },
        { "Place", placeText(r, os) },
        { "Logged", loggedText(r.id) } } },
      { title = "Fight", rows = { { "Health", me.healthBox or me.health }, { "Damage", nil }, { "Timings", nil } } },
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
WDg.LOOT_NOTE = "Armour and DPS are worked out by the workshop from the game's tables, not seen in WoW Forever."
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

-- The chests with loot standing in a dungeon (the Compendium part's chestsIn, fifth round, through WikiData), named,
-- by name then id (the prototype's chestsOf); one the Quests part has no name for is "object <id>" (the prototype's
-- words); a left-out one is not listed. {} without the part
function WDg.chestsOf(d)
  local WD = WDx()
  local map = isTable(d) and isTable(d.rec) and d.rec.map or nil
  if not (map and isTable(WD) and isFn(WD.chestsIn)) then return {} end
  local out = {}
  for _, o in ipairs(try(WD.chestsIn, map) or EMPTY) do
    if tonumber(o) and not W().hidden("object", o) then
      out[#out + 1] = { id = o, name = try(WD.objectName, o) or ("object " .. o) }
    end
  end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  return out
end

-- d: WDg.gather's; mob: nil (every boss), "b<encounter>", "n<creature>", "o<object>"; mobFacts: that monster's facts
function WDg.lootModel(d, mob, mobFacts, picks)
  picks = isTable(picks) and picks or EMPTY
  if not isTable(d) then return WDg.model(nil) end
  local slot, arm = picks.slot or "all", picks.arm or "all"
  local function ok(lr) return (slot == "all" or lr.bucket == slot) and (arm == "all" or lr.arm == arm) end
  local G, shown, all, waiting, cnt = {}, 0, 0, false, {}
  local function add(id, title, rows)
    local kept, n = {}, 0
    for _, r in ipairs(rows) do
      if r.item and not W().hidden("item", r.item) then
        n = n + 1
        local lr = lootRow(r)
        if ok(lr) then kept[#kept + 1] = lr end
      end
    end
    cnt[id], all, shown = n, all + n, shown + #kept
    if #kept > 0 then
      G[#G + 1] = { title = title, sub = (#kept < n) and (#kept .. " of " .. plural(n, "item")) or plural(n, "item"), rows = kept }
    end
  end
  local mobName
  for _, b in ipairs(d.bosses) do
    local id = "b" .. b.id
    if not mob or mob == id then
      if mob then mobName = b.name end
      if b.dropsWait then waiting = true end
      if isTable(b.drops) then add(id, b.order .. ". " .. b.name, b.drops) end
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
        local pool = (isTable(WD) and isFn(WD.cp)) and try(WD.cp, "pool", "object", o) or nil
        if isTable(pool) and tonumber(pool.band_lo) then
          -- a chest whose list is a level band's world drops: the one line (the prototype's longDrops)
          poolLine = "World drops for levels " .. pool.band_lo .. " to " .. pool.band_hi
        elseif isTable(rows) then add(mob, c.name, rows) end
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
        if g.how == "kill" then add(mob, mobName, g.rows) end
      end
    end
  end
  local m = { title = d.name .. " loot", tag = "Loot", sections = {}, notes = { WDg.MARKS_NOTE } }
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
  S[#S + 1] = { kind = "list", columns = lootCols(), groups = G, link = itemLink, itemOf = itemOf,
    loading = (waiting and #G == 0) or nil,
    empty = (not waiting and #G == 0) and (poolLine or ((slot ~= "all" or arm ~= "all") and "Nothing here matches." or nd())) or nil,
    note = "Showing " .. W().num(shown) .. " of " .. W().num(all) .. " items" .. more .. ". " .. WDg.LOOT_NOTE }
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
    M[#M + 1] = { label = W().levels(t.minLevel, t.maxLevel) or "", value = t.name,
      link = { kind = "dungeon", id = d.key, variant = "loot:n" .. t.id } }
  end
  if #M == 0 then M[1] = { "Monsters", d.trashWait and "..." or nil } end
  local CH = {}
  for _, c in ipairs(chests) do
    local n = cnt["o" .. c.id]
    CH[#CH + 1] = { label = "", value = c.name .. (n and (DOT .. n) or ""),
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
local function both(a, b)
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
  local vk, arg = variantOf(variant)
  if vk == "boss" then return WDg.bossModel(key, arg, picks) end
  local rec = WDg.instances().byKey[key]
  local job = jobs[key]
  if not job or job.cancelled then job = newJob(rec) jobs[key] = job end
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
  if not jobDone(job) then W().wait(job.work) end
  return WDg.model(WDg.gather(key, { job = job, floor = picks.floor }), { all = picks.loot == "all" })
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every open dungeon and raid (dungeons_0.png)
---------------------------------------------------------------------------------------------------------------

local landKept
function WDg.landRows()
  local I = WDg.instances()
  scanFresh()
  if landKept and landKept.scan == SC.done and not WDx().stale(landKept) then return landKept.D, landKept.R end
  local D, R = {}, {}
  for _, r in ipairs(I.list) do
    local b = bossRows(r.key)
    local lvls = SC.done and r.zoneNo and SC.levels and SC.levels[r.zoneNo] or nil
    local _, players = WDg.lockout(r.map, r.kind)
    local row = { key = r.key, name = r.name, lo = lvls and lvls.lo or nil,
      levelText = levelText(lvls) or (not SC.done and "..." or nil), players = players,
      zone = r.entrance and zoneName(r.entrance.map) or nil, door = xy(r.entrance), bosses = #b > 0 and #b or nil,
      quests = #WDg.questIds(r.key) }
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
  landKept = { scan = SC.done, D = D, R = R, of = WDx().dataOf() }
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
-- opts.zone: "all" | "mine" (the Zone picker: the prototype's zoneSel, All zones / My zone); opts.map: the player's
-- map (tests). "My zone" keeps the instances whose door is on that map, or that are that map.
function WDg.landing(opts)
  opts = isTable(opts) and opts or EMPTY
  local D0, R0 = WDg.landRows()
  local mine = opts.zone == "mine" and (opts.map or WDg.myMap()) or nil
  local D, R = D0, R0
  local zname
  if opts.zone == "mine" then
    zname = mine and zoneName(mine) or nil
    local function keep(list)
      local out = {}
      for _, r in ipairs(list) do
        local e = WDg.instances().byKey[r.key]
        if mine and e and ((e.entrance and e.entrance.map == mine) or r.key == "m" .. mine) then out[#out + 1] = r end
      end
      return out
    end
    D, R = keep(D0), keep(R0)
  end
  local nAll, nShown = #D0 + #R0, #D + #R
  local picker = { name = "zone", label = "Zone", options = { { key = "all", label = "All zones" }, { key = "mine", label = "My zone" } },
    selected = opts.zone == "mine" and "mine" or "all" }
  local where = zname or "your zone"
  return {
    title = "Dungeons and raids",
    sub = #D0 .. " open dungeons and " .. #R0 .. " open raids: levels, where the door is, bosses and quests",
    sections = {
      { title = "Dungeons", kind = "list", rows = D, columns = WDg.LAND_COLUMNS, limit = math.max(#D, 1), link = landLink,
        picker = picker, empty = (#D == 0 and opts.zone == "mine") and ("No open dungeon has its door in " .. where .. ".") or nil },
      { title = "Raids", kind = "list", rows = R, columns = WDg.LAND_COLUMNS, limit = math.max(#R, 1), link = landLink,
        empty = (#R == 0 and opts.zone == "mine") and ("No open raid has its door in " .. where .. ".") or nil,
        note = "Showing " .. nShown .. " of " .. nAll .. (opts.zone == "mine" and (" in " .. where .. ". Pick All zones to see every one.") or ".")
          .. " " .. WDg.LAND_NOTE },
    },
  }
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
