-- Kobold's Candle: the rows the chat commands and the pages share (PLAN.md 4.6, M2). Plain values, no UI,
-- no game call. Every function takes the character's env (PLAN 3.3).
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Model = {}
NS.Model = Model

local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function DB() return NS.DB end
local function Q(id, side) local d = DB(); return d and d.quest and d.quest(id, side) or nil end
-- side: that faction's view of the zone (a quest filed under one capital per faction is listed once)
local function Z(key, side) local d = DB(); return d and d.zone and d.zone(key, side) or nil end

Model.HUB_RANGE = 6           -- map units (0 to 100) between two givers of one hub

-- ---------------------------------------------------------------- caching (until env changes)
local cache = setmetatable({}, { __mode = "k" })
function Model.clearCache()
  cache = setmetatable({}, { __mode = "k" })
  if Model.resetNames then Model.resetNames() end
  if Model.forgetDungeons then Model.forgetDungeons() end
end
-- A value already worked out for this env (and env version), or nil: never computes (the pages' counting pass).
local function peek(env, kind, key)
  local ver = type(NS.envVersion) == "function" and NS.envVersion() or 0
  local c = cache[env]
  if not c or c.ver ~= ver or not c[kind] then return nil end
  return c[kind][key]
end
local function cached(env, kind, key, fn)
  local ver = type(NS.envVersion) == "function" and NS.envVersion() or 0
  local c = cache[env]
  if not c or c.ver ~= ver then c = { ver = ver }; cache[env] = c end
  c[kind] = c[kind] or {}
  local v = c[kind][key]
  if v == nil then v = fn(); c[kind][key] = v end
  return v
end

-- ---------------------------------------------------------------- formatting
function Model.money(c, plain)
  if type(c) ~= "number" then return nil end
  if not plain and c > 0 and NS.Skin and NS.Skin.coins then return NS.Skin.coins(c) end
  local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if k > 0 or #t == 0 then t[#t + 1] = k .. "c" end
  return table.concat(t, " ")
end

local function coord(v) return string.format("%.1f", v) end

-- ---------------------------------------------------------------- spots
-- The data writes (-1, -1) for "somewhere on this map, place not known" (seen in instance maps). A spot is a pair of
-- numbers in 0..100; every spawn is tested, so a giver whose first spawn is unknown keeps a later good one (R19).
local function goodSpot(p)
  return type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number"
    and p[1] >= 0 and p[1] <= 100 and p[2] >= 0 and p[2] <= 100
end
Model.goodSpot = goodSpot
-- Model.spotOn(rec, map) -> x, y of the record's first good spawn on that uiMapID, or nil
function Model.spotOn(rec, map)
  local sp = type(rec) == "table" and type(rec.spawns) == "table" and map and rec.spawns[map]
  if type(sp) ~= "table" then return nil end
  for _, p in ipairs(sp) do if goodSpot(p) then return p[1], p[2] end end
  return nil
end
-- Model.firstSpot(rec) -> map, x, y: the lowest map id with a good spawn, or nil
function Model.firstSpot(rec)
  local sp = type(rec) == "table" and type(rec.spawns) == "table" and rec.spawns or nil
  if not sp then return nil end
  local bm, bx, by
  for m, _ in pairs(sp) do
    if not bm or m < bm then
      local x, y = Model.spotOn(rec, m)
      if x then bm, bx, by = m, x, y end
    end
  end
  return bm, bx, by
end

local function zoneName(key, env)
  local z = Z(key)
  if not z then return tostring(key) end
  if z.map and env and type(env.mapInfo) == "function" then
    local ok, info = pcall(env.mapInfo, z.map)
    if ok and type(info) == "table" and info.name then return info.name end
  end
  return z.name or tostring(key)
end
Model.zoneName = zoneName

local function mapName(map, env)
  if not map then return nil end
  local z = Z("m" .. map)
  if z then return zoneName("m" .. map, env) end
  if env and type(env.mapInfo) == "function" then
    local ok, info = pcall(env.mapInfo, map)
    if ok and type(info) == "table" and info.name then return info.name end
  end
  return "map " .. map
end

local function itemName(id)
  local d = DB()
  local it = d and d.item and d.item(id)
  return (it and it.name) or ("item " .. id)
end

-- ---------------------------------------------------------------- not in the game yet (ticket P2-055)
-- The data's build marks the quests that are not in WoW Forever today (DB.notInGame: "certain" or "likely"; both are
-- treated the same, the owner's ruling P3-051-D2). A marked quest is hidden from the map, the zone lists, the level
-- view and their counts; a search still finds it, greyed, with Model.NOT_IN_GAME; the settings' switch
-- (env.showNotInGame) shows marked quests everywhere. The game beats the mark: a quest in the character's log, or
-- one the character handed in, is never hidden.
--   Model.notInGame(id) -> "certain" | "likely" | nil, why     the data's mark alone
--   Model.notInGameHidden(id, env) -> true | false             the ONE rule every list, count and map asks
--   Model.notInGameNote(id, env) -> text | nil                 the label for a marked quest the game does not vouch for
Model.NOT_IN_GAME = "not in the game yet"
function Model.notInGame(id)
  local d = DB()
  if not d or type(d.notInGame) ~= "function" then return nil end
  local ok, level, why = pcall(d.notInGame, id)
  if not ok or (level ~= "certain" and level ~= "likely") then return nil end
  return level, why
end
-- does the game itself show the quest to this character: in the log, or handed in
local function gameHas(id, env)
  if type(env) ~= "table" then return false end
  if type(env.log) == "table" and env.log[id] ~= nil then return true end
  if type(env.done) == "table" then
    local ok, v = pcall(function() return env.done[id] end)
    if ok and v == true then return true end
  end
  return false
end
function Model.notInGameHidden(id, env)
  id = tonumber(id)
  if not id or (type(env) == "table" and env.showNotInGame == true) then return false end
  if not Model.notInGame(id) then return false end
  return not gameHas(id, env)
end
-- Only the workshop's closed quests with a presence mark can be restored. A junk
-- record (even a marked one) and unrelated exclusions are never candidates.
function Model.questExcluded(id, hidden, reason)
  return hidden and not (reason == "closed" and Model.notInGame(id)) or false
end

-- The game can update a completion table in place. Check only marked ids and
-- avoid probing every quest through the lazy game completion reader.
function Model.questVisibilityKey(env)
  env = env or (type(NS.env) == "function" and NS.env()) or {}
  local d = NS.DB
  local ids = d and type(d.notInGameIds) == "function" and d.notInGameIds() or {}
  local key = { tostring(env.showNotInGame == true), tostring(env.side), tostring(env.done) }
  local done = type(env.done) == "table" and env.done
  local log = type(env.log) == "table" and env.log
  for _, id in ipairs(ids) do
    if (log and log[id] ~= nil) or (done and rawget(done, id) == true) then key[#key + 1] = id end
  end
  return table.concat(key, "/"), env.showNotInGame == true or #key > 3 or env.doneSrc == "flag"
end

function Model.notInGameNote(id, env)
  id = tonumber(id)
  if not id or not Model.notInGame(id) or gameHas(id, env) then return nil end
  return Model.NOT_IN_GAME
end

-- ---------------------------------------------------------------- quest helpers
local function isRepeatable(q) return NS.Labels and NS.Labels.isRepeatable(q) or false end
local function isSeasonal(q) return NS.Labels and NS.Labels.isSeasonal(q) or false end

local function judge(q, env)
  local st, reasons = NS.Rules.state(q, env)
  return st, reasons
end

-- First starter that stands somewhere: kind, id, record, map, x, y
local function starterOf(q, onMap)
  local d = DB()
  local st = q.starts or {}
  local firstAny
  for _, kind in ipairs({ "npc", "object" }) do
    for _, id in ipairs(list(st[kind])) do
      local rec = d and d[kind] and d[kind](id)
      if rec then
        local ox, oy = Model.spotOn(rec, onMap)
        if onMap and ox then
          return kind, id, rec, onMap, ox, oy
        end
        if not firstAny then
          -- deterministic: lowest map id with a good spot (else the lowest map id, no spot)
          local m, x, y = Model.firstSpot(rec)
          if not m then
            for mm in pairs(rec.spawns or {}) do if not m or mm < m then m = mm end end
          end
          firstAny = { kind, id, rec, m, x, y }
        end
      end
    end
  end
  if firstAny then return firstAny[1], firstAny[2], firstAny[3], firstAny[4], firstAny[5], firstAny[6] end
  for _, id in ipairs(list(st.item)) do
    local rec = d and d.item and d.item(id)
    return "item", id, rec
  end
  return nil
end
Model.starterOf = starterOf   -- (q [, uiMapID]) -> kind, id, record, map, x, y

function Model.rewardText(q, plain)
  local parts = {}
  local r = q.reward
  if type(r) == "table" then
    if type(r.money) == "number" and r.money > 0 then parts[#parts + 1] = Model.money(r.money, plain) end
    for _, it in ipairs(list(r.items)) do
      parts[#parts + 1] = itemName(it[1]) .. ((it[2] or 1) > 1 and (" x" .. it[2]) or "")
    end
    local ch = list(r.choices)
    if #ch > 0 then
      local names = {}
      for _, it in ipairs(ch) do names[#names + 1] = itemName(it[1]) .. ((it[2] or 1) > 1 and (" x" .. it[2]) or "") end
      parts[#parts + 1] = "choice of " .. table.concat(names, " / ")
    end
  end
  for _, rr in ipairs(list(q.repReward)) do
    if type(rr) == "table" and rr[1] and tonumber(rr[2]) then
      local v = tonumber(rr[2])
      local text = (v >= 0 and "+" or "") .. v .. " " .. NS.Rules.factionName(rr[1])
      parts[#parts + 1] = not plain and NS.Skin and NS.Skin.rewardText
        and NS.Skin.rewardText(v < 0 and "loss" or "rep", text) or text
    end
  end
  if #parts == 0 then return "not known yet", true end
  return table.concat(parts, ", "), false
end

-- ---------------------------------------------------------------- 4.6 counting a zone
-- Model.zoneCount(zoneKey, env) -> { total, done, open, active, locked, soon, lost, unknown, never,
--                                    repeatable, seasonal, text = "done / total", lostText }
function Model.zoneCount(zoneKey, env)
  env = env or {}
  return cached(env, "count", zoneKey, function()
    local c = { total = 0, done = 0, open = 0, active = 0, locked = 0, soon = 0, lost = 0, unknown = 0,
                never = 0, repeatable = 0, seasonal = 0 }
    local z = Z(zoneKey, env.side)
    for _, id in ipairs(z and list(z.quests) or {}) do
      local q = Q(id, env.side)
      if q and Model.notInGameHidden(id, env) then
        c.notInGame = (c.notInGame or 0) + 1          -- not in the game yet: in no figure of the count
      elseif q then
        local st = judge(q, env)
        if st == "never" then c.never = c.never + 1
        elseif isRepeatable(q) then c.repeatable = c.repeatable + 1
        elseif isSeasonal(q) then c.seasonal = c.seasonal + 1
        else
          c.total = c.total + 1
          if st == "done" then c.done = c.done + 1
          elseif st == "open" then c.open = c.open + 1
          elseif st == "ready" or st == "active" then c.active = c.active + 1
          elseif st == "soon" then c.soon = c.soon + 1; c.locked = c.locked + 1
          elseif st == "locked" then c.locked = c.locked + 1
          elseif st == "lost" then c.lost = c.lost + 1
          else c.unknown = c.unknown + 1 end
        end
      end
    end
    c.text = c.done .. " / " .. c.total
    if c.lost > 0 then c.lostText = c.lost .. " locked out" end
    return c
  end)
end

-- The count when it was already worked out for this env, else nil (nothing is judged).
function Model.zoneCountCached(zoneKey, env)
  if type(env) ~= "table" then return nil end
  return peek(env, "count", zoneKey)
end

-- ---------------------------------------------------------------- hubs (M2)
-- Model.hubs(zoneKey) -> { {key, name, x, y, givers = { {key, kind, id, name, x, y, quests = {ids}} }, quests}, ... }
--   Givers standing on the zone's map, grouped single-link: two givers within HUB_RANGE map units of each other
--   (first spawn on this map) share a hub. Item starters and givers with no spawn here are left out.
--   Optional `side` limits the quests counted to that faction's view.
--   Optional `env` (ticket P2-055): the quests hidden as "not in the game yet" for that character are left out, so a
--   giver with only such quests is no giver and makes no hub.
function Model.hubs(zoneKey, side, env)
  local z = Z(zoneKey, side)
  if not z or not z.map then return {} end
  local d = DB()
  local map = z.map
  local givers, byKey = {}, {}
  local ids = {}
  for _, id in ipairs(list(z.quests)) do ids[#ids + 1] = id end
  for _, id in ipairs(list(z.startsHere)) do ids[#ids + 1] = id end
  for _, qid in ipairs(ids) do
    local q = Q(qid, side)
    if q and q.starts and not (env and Model.notInGameHidden(qid, env)) then
      for _, kind in ipairs({ "npc", "object" }) do
        for _, gid in ipairs(list(q.starts[kind])) do
          local key = (kind == "npc" and "n:" or "o:") .. gid
          local g = byKey[key]
          if not g then
            local rec = d and d[kind] and d[kind](gid)
            local gx, gy = Model.spotOn(rec, map)       -- no hub at (-1, -1): R19
            if gx then
              g = { key = key, kind = kind, id = gid, name = rec.name or key, x = gx, y = gy, quests = {} }
              byKey[key] = g
              givers[#givers + 1] = g
            else
              byKey[key] = false
            end
          end
          if g then
            local seen = false
            for _, x in ipairs(g.quests) do if x == qid then seen = true end end
            if not seen then g.quests[#g.quests + 1] = qid end
          end
        end
      end
    end
  end
  table.sort(givers, function(a, b) if a.kind ~= b.kind then return a.kind == "npc" end return a.id < b.id end)

  -- single link: union-find over pairs within range
  local parent = {}
  for i = 1, #givers do parent[i] = i end
  local function find(i) while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end return i end
  local r2 = Model.HUB_RANGE * Model.HUB_RANGE
  for i = 1, #givers do
    for j = i + 1, #givers do
      local dx, dy = givers[i].x - givers[j].x, givers[i].y - givers[j].y
      if dx * dx + dy * dy <= r2 then
        local a, b = find(i), find(j)
        if a ~= b then if a < b then parent[b] = a else parent[a] = b end end
      end
    end
  end
  local groups, order = {}, {}
  for i, g in ipairs(givers) do
    local r = find(i)
    if not groups[r] then groups[r] = {}; order[#order + 1] = r end
    table.insert(groups[r], g)
  end
  local hubs = {}
  for _, r in ipairs(order) do
    local gs = groups[r]
    local sx, sy, top, nq = 0, 0, nil, 0
    for _, g in ipairs(gs) do
      sx, sy = sx + g.x, sy + g.y
      nq = nq + #g.quests
      if not top or #g.quests > #top.quests then top = g end
    end
    local hub = { key = "h:" .. gs[1].key, name = "near " .. top.name, x = sx / #gs, y = sy / #gs,
                  givers = gs, quests = nq }
    if d and type(d.hubName) == "function" then        -- collector's sub-zone text (M3), when DB has it
      local ok, n = pcall(d.hubName, map, hub.x, hub.y)
      if ok and n then hub.name = n; hub.named = true end
    end
    hubs[#hubs + 1] = hub
  end
  table.sort(hubs, function(a, b) if a.quests ~= b.quests then return a.quests > b.quests end return a.key < b.key end)
  for _, h in ipairs(hubs) do
    for _, g in ipairs(h.givers) do g.hub = h.key end
  end
  return hubs
end

-- giver key -> hub, for one zone (cached per side)
local hubCache = {}
local function hubOfGiver(zoneKey, side)
  local k = zoneKey .. "|" .. tostring(side)
  if hubCache[k] then return hubCache[k] end
  local m = {}
  for _, h in ipairs(Model.hubs(zoneKey, side)) do
    for _, g in ipairs(h.givers) do m[g.key] = h end
  end
  hubCache[k] = m
  return m
end
local rangeCache = {}
function Model.resetHubs() hubCache = {}; rangeCache = {}; if Model.resetTags then Model.resetTags() end end

-- ---------------------------------------------------------------- zone list
-- The kind is the data's (kobold-db: the client's own Map.InstanceType of the instance, P2-040): a battleground is
-- neither a dungeon nor a raid and has a group of its own.
local GROUP_OF_KIND = { dungeon = "Dungeons", raid = "Raids", battleground = "Battlegrounds" }
local GROUP_OF_SORT = { class = "Classes", profession = "Professions", seasonal = "Seasonal" }
-- A dungeon or raid the data marks group = "unconfirmed" (in the client's instance table, not confirmed live on
-- Forever: kobold-db's seed/instances.txt, the owner 2026-11-21) is listed in this one group, raids included.
Model.UNCONFIRMED = "Unconfirmed dungeons"
Model.GROUP_ORDER = { "Dungeons", "Raids", "Unconfirmed dungeons", "Battlegrounds", "Classes", "Professions", "Seasonal",
  "Other" }

-- true for a dungeon or raid zone record the data marks unconfirmed
function Model.unconfirmed(z)
  return type(z) == "table" and (z.kind == "dungeon" or z.kind == "raid") and z.group == "unconfirmed"
end

-- Model.placeHidden(key [, z]) -> true for a dungeon or raid the data does not know to be in WoW Forever (owner,
-- 2026-12-13: only the raids and dungeons known to be in Forever are listed). The ONE rule every zone list asks (the
-- picker, Counts.groups, At my level, the All quests zone filter, findZone, Query.find's zones). The source is the
-- Compendium part's left-out list: NS.WikiData.hidden when present, else KoboldDB.hidden, kind "place", asked with
-- the zone KEY ("m233", "d16597"): the part keeps zone keys apart from instance map ids (Zul'Gurub is "m233" or
-- instance 309; 233 alone is a uiMapID it does not list). Without the part (KoboldDB_Compendium not installed)
-- nothing is hidden. A zone that is no dungeon or raid is never hidden here.
local function hiddenReader()
  local WD = NS.WikiData
  if type(WD) == "table" and type(WD.hidden) == "function" then return WD.hidden end
  local K = KoboldDB
  if type(K) == "table" and type(K.hidden) == "function" then return K.hidden end
  return nil
end
function Model.placeHidden(key, z)
  if type(key) ~= "string" then return false end
  z = z or Z(key)
  if type(z) ~= "table" or (z.kind ~= "dungeon" and z.kind ~= "raid") then return false end
  local h = hiddenReader()
  if not h then return false end
  local ok, hid = pcall(h, "place", key)
  return ok and hid == true
end

-- ---------------------------------------------------------------- the dungeon a quest is done in (2026-12-14)
-- The owner in game, 2026-12-14, on "The Grave Knight" (Tarren Mill): "The grave knight quest is a quest in city of
-- dalaran which is a new dungeon. The game doesn't know where that is and this also isn't showing as a dungeon quest
-- like it should." THE ONE RULE every place that shows a quest asks (the cards, the shelf, the quest page, the map's
-- objective spots). notes/dungeon-quests.md (Candle) has the counts and the answer key.
--
--   Model.dungeonOf(questId [, env]) -> nil | { key, name, kind = "dungeon" | "raid", map, how,
--                                               entrance = nil | { zone = "m<map>", map, x, y, name, seen } }
--     key   the instance's zone key ("d16544")        name  the instance's name (Model.zoneName)
--     map   the instance's own uiMapID, nil for one with no map of its own (every dungeon new in Forever)
--     how   "<which instance>+<what is done inside>": the instance is named by "zone" (the quest is filed under it)
--           or "tag" (tagged dungeon / raid, its targets inside one instance); what is done inside is "target" (an
--           objective's creature, object or item source stands inside), "boss" (the data ties it to one of the
--           instance's bosses) "giver" (no objective has a known place, and its hand-in stands inside, or its giver with an
--           objective of no place: an escort), or "area" (filed under it and tagged, an objective of kind "area" and no
--           objective with a place)
--     entrance   where the door is on an outdoor map: Model.SEEN_ENTRANCES first (the owner's readings in game:
--           seen = the date), else the data's zone record (seen = nil: QuestieDB's place, not seen in Forever)
--
-- Inside = on the instance's own map, on any of its floors' maps (Kobold DB's painted floors: Dire Maul 235 to 240,
-- Blackrock Depths 242 / 243, ...), or in its area with no map place.
--
-- Guess less (fix round of the review, 2026-12-14: about 1 in 6 of the first rule's badges were wrong): a quest is a
-- dungeon quest only when something it makes the player DO is inside. Filed under an instance and tagged is not
-- enough: "Tinkmaster Overspark" (a walk to Ironforge) is filed under Gnomeregan. Left unmarked on purpose:
--   * no objective with a place inside, no boss tie, and no giver / hand-in inside (the talk-only hand-ins outside);
--   * every objective's place outside, handed in inside (The Love Potion: gathered outdoors);
--   * the outer caves: the data cannot tell the open cave before the portal from the instance, so only a target the
--     data puts inside marks it (Agmond's Fate's urns stand on Badlands: unmarked);
--   * filed elsewhere and tagged, with a target both inside and outside, or in two instances (the tag names no one);
--   * untagged and filed under the instance, unless every objective with a place stands inside it;
--   * anything of an instance the data does not know to be in Forever (Model.placeHidden, the "unconfirmed" group).
-- Logic only: no game call.
--
-- Model.SEEN_ENTRANCES: entrances THE OWNER READ IN GAME, until Kobold DB carries them. What the owner saw in game
-- beats every source, so an entry here replaces the data's entrance for that instance. Empty as shipped. One line an
-- instance, by its zone key: map = the outdoor zone's uiMapID (the zone the coordinates were read on), x, y as the
-- game's map shows them (0 to 100), seen = the day it was read. Example (NOT a reading):
--   ["d16544"] = { map = 1416, x = 8.5, y = 59.2, seen = "2026-12-15" },   -- City of Dalaran, Alterac Mountains
Model.SEEN_ENTRANCES = {
}

local dungeonMemo = {}          -- ["<side>:<id>"] = facts | false (the shipped data does not change in a session)
local instIndex = nil           -- { maps = { [uiMapID] = key }, areas = { [areaId] = key }, zones = { [key] = z } }
function Model.forgetDungeons() dungeonMemo, instIndex = {}, nil end

local function openInstance(key, z)
  if type(z) ~= "table" or (z.kind ~= "dungeon" and z.kind ~= "raid") then return false end
  if Model.unconfirmed(z) then return false end
  return not Model.placeHidden(key, z)
end

local function instances()
  if instIndex then return instIndex end
  local d = DB()
  local idx = { maps = {}, areas = {}, zones = {} }
  local okK, keys = pcall(function() return d and d.zones and d.zones() or {} end)
  for _, key in ipairs(okK and type(keys) == "table" and keys or {}) do
    local z = Z(key)
    if type(z) == "table" and (z.kind == "dungeon" or z.kind == "raid") then
      idx.zones[key] = z
      if type(z.map) == "number" then idx.maps[z.map] = key end
      local area = tonumber(tostring(key):match("^d(%d+)$"))
      if area then idx.areas[area] = key end
    end
  end
  -- the floors' maps (the Maps part's painted floors: Dire Maul 235 to 240, Blackrock Depths 242 / 243, ...): inside
  if d and type(d.dungeonFloorMaps) == "function" and type(d.dungeonFloors) == "function" then
    local okI, ids = pcall(d.dungeonFloorMaps)
    for _, inst in ipairs(okI and type(ids) == "table" and ids or {}) do
      local okF, r = pcall(d.dungeonFloors, inst)
      local key = okF and type(r) == "table" and r.zone or nil
      if key and idx.zones[key] then
        for _, f in ipairs(list(r.floors)) do
          local ui = type(f) == "table" and tonumber(f.ui) or nil
          if ui and idx.maps[ui] == nil then idx.maps[ui] = key end
        end
      end
    end
  end
  instIndex = idx
  return idx
end
Model.dungeonMaps = function() return instances().maps end     -- [uiMapID] = instance key (tests, notes)

-- Where one record (npc or object) stands: the set of instance keys it stands in, and whether it stands anywhere
-- else. A spawn's map or an unmapped area that is an instance counts for that instance; any other place is outside.
local function standsIn(rec, idx, into)
  if type(rec) ~= "table" then return false, false end
  local known, outside = false, false
  for m in pairs(type(rec.spawns) == "table" and rec.spawns or {}) do
    known = true
    local k = idx.maps[m]
    if k then into[k] = true else outside = true end
  end
  for a in pairs(type(rec.unmapped) == "table" and rec.unmapped or {}) do
    known = true
    local k = idx.areas[tonumber(a)]
    if k then into[k] = true else outside = true end
  end
  return known, outside
end

-- Where the objectives stand: { any = an objective has a known place, inside = { [key] = true } (some objective's
-- place in that instance), only = the ONE instance every placed objective stands only in (nil when one stands
-- outside, or in two), outside = some placed objective stands outside }
local function targetsOf(q, idx)
  local d = DB()
  local t = { any = false, inside = {}, only = nil, outside = false }
  if not d then return t end
  local mixed = false
  for _, o in ipairs(list(q.objectives)) do
    if type(o) == "table" then
      local recs = {}
      if (o.kind == "npc" or o.kind == "credit") and d.npc then recs[1] = d.npc(o.id)
      elseif o.kind == "object" and d.object then recs[1] = d.object(o.id)
      elseif o.kind == "item" and d.item then
        local it = d.item(o.id)
        for _, n in ipairs(type(it) == "table" and list(it.drops) or {}) do recs[#recs + 1] = d.npc and d.npc(n) or nil end
        for _, n in ipairs(type(it) == "table" and list(it.objects) or {}) do recs[#recs + 1] = d.object and d.object(n) or nil end
      end
      local ins, known, out = {}, false, false
      for _, r in ipairs(recs) do
        local k, o2 = standsIn(r, idx, ins)
        if k then known = true end
        if o2 then out = true end
      end
      if known then
        t.any = true
        if out then t.outside = true end
        for k in pairs(ins) do
          t.inside[k] = true
          if t.only and t.only ~= k then mixed = true end
          t.only = t.only or k
        end
      end
    end
  end
  if mixed or t.outside then t.only = nil end
  return t
end

-- Does the hand-in (npc or object) stand inside the instance `key`; with `giver`, the giver too? A quest with no
-- objective at all asks the hand-in only: for a quest held, the giver is behind the player ("The Bearer of Bad News"
-- is given inside Blackrock Depths and handed in at Orgrimmar). A quest whose objectives have no place (an escort, an
-- event, an area) asks the giver too: the event starts where the giver stands ("A Fine Mess", Kernobee in Gnomeregan)
local function peopleInside(q, idx, key, giver)
  local d = DB()
  if not d then return false end
  for _, side in ipairs(giver and { q.ends, q.starts } or { q.ends }) do
    if type(side) == "table" then
      for _, n in ipairs(list(side.npc)) do
        local ins = {}
        standsIn(d.npc and d.npc(n), idx, ins)
        if ins[key] then return true end
      end
      for _, n in ipairs(list(side.object)) do
        local ins = {}
        standsIn(d.object and d.object(n), idx, ins)
        if ins[key] then return true end
      end
    end
  end
  return false
end

local function bossTie(id, key)
  local d = DB()
  if not (d and type(d.dungeonQuestBosses) == "function") then return false end
  local ok, t = pcall(d.dungeonQuestBosses, key)
  return ok and type(t) == "table" and t[id] ~= nil
end

-- what is done inside the instance `key`, by the rule's order: "target" | "boss" | "giver" | nil. strict: every
-- placed objective must stand only inside it (an untagged quest, or one filed elsewhere)
local function doneInside(id, q, idx, key, tg, strict)
  if strict then
    if tg.only == key then return "target" end
  elseif tg.inside[key] then
    return "target"
  end
  if bossTie(id, key) then return "boss" end
  if not tg.any and peopleInside(q, idx, key, #list(q.objectives) > 0) then return "giver" end
  -- filed under the instance AND tagged (not strict), its objectives without a place, one of them a place to reach
  -- or an event there (kind "area": "Investigate the disappearance ... in the Ruins of Lordaeron")
  if not strict and not tg.any then
    for _, o in ipairs(list(q.objectives)) do if type(o) == "table" and o.kind == "area" then return "area" end end
  end
  return nil
end

-- the reason a quest is left unmarked, for the counts (notes/dungeon-quests.md): nil when it is marked
Model.DUNGEON_SKIP = {
  closed = "of an instance not known in Forever",
  nothingInside = "filed under an instance, nothing of it done inside",
  untaggedMixed = "filed under an instance, untagged, a target outside",
  tagOnly = "tagged, no one instance named",
}

local function dungeonFacts(id, side)
  local q = Q(id, side)
  if type(q) ~= "table" then q = Q(id, side == "H" and "A" or "H") end
  if type(q) ~= "table" then return false end
  local idx = instances()
  local tag = type(q.tag) == "string" and q.tag:lower() or nil
  local tagged = tag == "dungeon" or tag == "raid"
  local home = type(q.home) == "string" and q.home or nil
  local hz = home and idx.zones[home] or nil
  -- An ordinary outdoor quest cannot be classified as an instance quest.
  -- Avoid decoding every source of its objective items during zone searches.
  if not (hz or tagged) then return false end
  local tg = targetsOf(q, idx)
  if hz then
    if not openInstance(home, hz) then return false, "closed" end
    local w = doneInside(id, q, idx, home, tg, not tagged)
    if w then return { key = home, how = "zone+" .. w } end
    return false, tagged and "nothingInside" or "untaggedMixed"
  end
  if tagged then
    local k = tg.only
    if k and openInstance(k, idx.zones[k]) then return { key = k, how = "tag+target" } end
    -- no objective with a place: a giver or hand-in inside ONE open instance
    if not tg.any then
      local found = nil
      for key, z in pairs(idx.zones) do
        if openInstance(key, z) and peopleInside(q, idx, key, #list(q.objectives) > 0) then
          if found then return false, "tagOnly" end
          found = key
        end
      end
      if found then return { key = found, how = "tag+giver" } end
    end
    return false, "tagOnly"
  end
  return false
end

-- Model.dungeonWhy(id [, env]) -> the reason key of Model.DUNGEON_SKIP a quest is left unmarked, or nil (marked, or
-- no instance signal at all). For the counts and the notes, not for drawing.
function Model.dungeonWhy(id, env)
  local ok, r, why = pcall(dungeonFacts, tonumber(id), type(env) == "table" and env.side or nil)
  if ok and not r then return why end
  return nil
end

function Model.dungeonOf(id, env)
  id = tonumber(id)
  if not id then return nil end
  local side = type(env) == "table" and env.side or nil
  local mk = tostring(side) .. ":" .. id
  local f = dungeonMemo[mk]
  if f == nil then
    local ok, r = pcall(dungeonFacts, id, side)
    f = ok and r or false
    dungeonMemo[mk] = f
  end
  if not f then return nil end
  local z = instances().zones[f.key]
  if type(z) ~= "table" then return nil end
  local out = { key = f.key, name = Model.zoneName(f.key, env), kind = z.kind == "raid" and "raid" or "dungeon",
    map = type(z.map) == "number" and z.map or nil, how = f.how }
  local seen = Model.SEEN_ENTRANCES[f.key]
  local e = type(seen) == "table" and seen or z.entrance
  local em, ex, ey = type(e) == "table" and tonumber(e.map), type(e) == "table" and tonumber(e.x), type(e) == "table" and tonumber(e.y)
  if em and ex and ey and ex >= 0 and ex <= 100 and ey >= 0 and ey <= 100 then
    out.entrance = { zone = "m" .. em, map = em, x = ex, y = ey, name = Model.zoneName("m" .. em, env),
      seen = (e == seen) and (seen.seen or true) or nil }
  end
  return out
end

-- The words the cards, the shelf and the quest page say (one place, so they agree):
--   Model.dungeonWords(d) -> "City of Dalaran (dungeon)" | "Onyxia's Lair (raid)"
--   Model.entranceWords(d) -> "Entrance: Alterac Mountains 8.5, 59.2" | nil (no entrance known)
Model.DUNGEON_WORD = { dungeon = "dungeon", raid = "raid" }
Model.NO_ENTRANCE = "Its entrance is not in the data yet."
function Model.dungeonWords(d)
  if type(d) ~= "table" then return nil end
  return tostring(d.name) .. " (" .. (Model.DUNGEON_WORD[d.kind] or "dungeon") .. ")"
end
-- The entrance record retains the origin of its coordinates.
function Model.entranceWords(d)
  local e = type(d) == "table" and d.entrance or nil
  if type(e) ~= "table" then return nil end
  return "Entrance: " .. tostring(e.name) .. " " .. coord(e.x) .. ", " .. coord(e.y)
end

local function percentile(sorted, p)
  local n = #sorted
  if n == 0 then return nil end
  local i = ceil(p * n)
  if i < 1 then i = 1 end
  if i > n then i = n end
  return sorted[i]
end
Model.percentile = percentile

function Model.levelRange(zoneKey, side)
  local ck = tostring(zoneKey) .. "|" .. tostring(side)
  local hit = rangeCache[ck]
  if hit then return hit[1], hit[2] end
  local z = Z(zoneKey, side)
  local lv = {}
  for _, id in ipairs(z and list(z.quests) or {}) do
    local q = Q(id, side)
    if q and type(q.level) == "number" and q.level > 0 then lv[#lv + 1] = q.level end
  end
  table.sort(lv)
  local lo, hi = percentile(lv, 0.1), percentile(lv, 0.9)
  rangeCache[ck] = { lo, hi }
  return lo, hi
end
-- The range when it was already worked out (lo, hi, true), else nil (nothing is decoded).
function Model.levelRangeCached(zoneKey, side)
  local hit = rangeCache[tostring(zoneKey) .. "|" .. tostring(side)]
  if hit then return hit[1], hit[2], true end
  return nil
end

-- Model.zoneList(env [, opts]) -> rows { key, name, kind, map, group, done, total, lo, hi, count }
--   No row for a dungeon or raid not known in Forever (Model.placeHidden; none hidden without the Compendium part).
--   group: the continent's name for a zone (env.mapInfo(map).parent), else Dungeons / Raids / Unconfirmed
--   dungeons / Battlegrounds / Classes / Professions / Seasonal / Other. opts.counts = false skips the counts (pages count when a line is drawn);
--   opts.ranges = false skips the level ranges too (they decode every quest of every zone: pages fill them later).
function Model.zoneList(env, opts)
  env = env or {}
  opts = opts or {}
  local d = DB()
  local rows = {}
  for _, key in ipairs(d and d.zones and d.zones() or {}) do
    local z = Z(key)
    if z and not Model.placeHidden(key, z) then
      local row = { key = key, name = zoneName(key, env), kind = z.kind, map = z.map }
      if z.kind == "category" then
        local g = NS.Labels and NS.Labels.sortGroup(-(tonumber(key:match("^s(%d+)$")) or 0))
        row.group = GROUP_OF_SORT[g] or "Other"
      elseif Model.unconfirmed(z) then
        row.group = Model.UNCONFIRMED
      elseif GROUP_OF_KIND[z.kind] then
        row.group = GROUP_OF_KIND[z.kind]
      else
        row.group = "Other"
        if z.map and type(env.mapInfo) == "function" then
          local ok, info = pcall(env.mapInfo, z.map)
          if ok and type(info) == "table" and info.parent then
            local ok2, pinfo = pcall(env.mapInfo, info.parent)
            row.group = (ok2 and type(pinfo) == "table" and pinfo.name) or ("map " .. info.parent)
            row.continent = info.parent   -- the continent's uiMapID (NS.Counts.continent takes it)
          end
        end
      end
      if opts.ranges ~= false then row.lo, row.hi = Model.levelRange(key, env.side) end
      if opts.counts ~= false then
        local c = Model.zoneCount(key, env)
        row.done, row.total, row.count = c.done, c.total, c
      end
      rows[#rows + 1] = row
    end
  end
  -- A zone whose map is an ancestor of another listed zone's map is a continent or the world (the data lists
  -- Eastern Kingdoms m1415 and Azeroth m947 as zones): it goes under Other, not under its own parent's name.
  local parents = {}
  if type(env.mapInfo) == "function" then
    for _, row in ipairs(rows) do
      local m, guard = row.continent, 0
      while type(m) == "number" and not parents[m] and guard < 6 do
        parents[m] = true
        local ok, info = pcall(env.mapInfo, m)
        m = ok and type(info) == "table" and info.parent or nil
        guard = guard + 1
      end
    end
  end
  for _, row in ipairs(rows) do
    if row.map and parents[row.map] and row.continent then row.group, row.continent = "Other", nil end
  end
  return rows
end

-- Find a zone by name: exact (case-insensitive), then prefix, then substring. -> key or nil, candidates
function Model.findZone(text, env)
  if type(text) ~= "string" or text == "" then return nil end
  local d = DB()
  local t = text:lower()
  local exact, pre, sub = nil, {}, {}
  for _, key in ipairs(d and d.zones and d.zones() or {}) do
    local n = Model.placeHidden(key) and "" or zoneName(key, env):lower()
    if n == "" then -- a dungeon or raid not known in Forever is never found (Model.placeHidden)
    elseif n == t or key:lower() == t then exact = exact or key
    elseif n:sub(1, #t) == t then pre[#pre + 1] = key
    elseif n:find(t, 1, true) then sub[#sub + 1] = key end
  end
  if exact then return exact, { exact } end
  if #pre == 1 then return pre[1], pre end
  if #pre > 1 then return nil, pre end
  if #sub == 1 then return sub[1], sub end
  return nil, sub
end

-- The zone the character stands in: env.map (uiMapID) -> its zone key, walking up env.mapInfo parents.
function Model.hereZone(env)
  env = env or {}
  local map = env.map
  local guard = 0
  while type(map) == "number" and guard < 8 do
    if Z("m" .. map) then return "m" .. map end
    if type(env.mapInfo) ~= "function" then break end
    local ok, info = pcall(env.mapInfo, map)
    if not ok or type(info) ~= "table" then break end
    map = info.parent
    guard = guard + 1
  end
  return nil
end

-- ---------------------------------------------------------------- quest rows (M2 zone table)
Model.SHOW = { all = true, can = true, notdone = true, done = true, ignored = true }

local STATE_ORDER = { ready = 1, active = 2, open = 3, soon = 4, unknown = 5, locked = 6, lost = 7, never = 8, done = 9 }
Model.STATE_ORDER = STATE_ORDER

-- One row for one quest. section: "main" | "startsHere" | "repeatable"
function Model.questRow(q, env, zoneKey, section)
  local st, reasons = judge(q, env)
  local colour, hard = NS.Rules.colour(q, env, st)
  local xp, xpEst, xpNote = NS.Xp.at(q, env.level)
  local labels = NS.Labels.of(q, env.side, env)
  if hard then
    table.insert(labels, 1, { key = "hard", text = "Hard", tip = "You can take it, but its level is red.", estimate = false })
  end
  local kind, gid, rec, gmap, gx, gy = starterOf(q, zoneKey and Z(zoneKey) and Z(zoneKey).map)
  local hub
  if kind == "npc" or kind == "object" then
    local hk = (kind == "npc" and "n:" or "o:") .. gid
    hub = zoneKey and hubOfGiver(zoneKey, env.side)[hk] or nil
  end
  local rewards, rewardsUnknown = Model.rewardText(q)
  local marks = {}
  local mark = type(env.mark) == "table" and env.mark[q.id] or nil
  if mark then marks[#marks + 1] = "*" end
  if st == "unknown" or (xp == nil and xpNote ~= "max") then marks[#marks + 1] = "?" end
  local starterKeys = {}
  for _, k in ipairs({ "npc", "object" }) do
    for _, sid in ipairs(list(q.starts and q.starts[k])) do starterKeys[#starterKeys + 1] = (k == "npc" and "n:" or "o:") .. sid end
  end
  local starts
  if kind == "item" then starts = "item: " .. ((rec and rec.name) or ("item " .. gid))
  elseif rec then starts = rec.name or "?" end
  return {
    id = q.id, name = q.name or ("quest " .. q.id), level = q.level, minLevel = q.minLevel,
    xp = xp, xpEst = xpEst, xpFull = NS.Xp.full(q), xpNote = xpNote,
    rewards = rewards, rewardsUnknown = rewardsUnknown,
    rewardSort = rewards:find("|[ATc]") and Model.rewardText(q, true) or nil,
    labels = labels, labelText = NS.Labels.text(labels),
    starts = starts, startKind = kind, startId = gid, starterKeys = starterKeys, home = q.home,
    hub = hub and hub.name or nil, hubKey = hub and hub.key or nil,
    state = st, stateText = NS.Rules.stateLine(q, env, st, reasons),
    colour = colour, hard = hard or false,
    marks = table.concat(marks), ignored = reasons.ignored, mark = mark,
    section = section, side = q.side,
  }
end

local function keep(row, q, env, opts)
  if opts.giver then
    local hit = false
    for _, k in ipairs(row.starterKeys or {}) do if k == opts.giver then hit = true end end
    if not hit then return false end
  end
  if opts.hub and row.hubKey ~= opts.hub then return false end
  local show = opts.show or "all"
  if show == "can" and row.state ~= "open" then return false end
  if show == "notdone" and row.state == "done" then return false end
  if show == "done" and row.state ~= "done" then return false end
  if show == "ignored" and not row.ignored then return false end
  if opts.myFaction ~= false and q.side and env.side and q.side ~= env.side then return false end
  if opts.hideIgnored and row.ignored and show ~= "ignored" then return false end
  if type(opts.find) == "string" and opts.find ~= "" then
    local t = opts.find:lower()
    local hay = (row.name .. " " .. (row.starts or "") .. " " .. (row.hub or "") .. " " .. row.id):lower()
    if not hay:find(t, 1, true) then return false end
  end
  return true
end

Model.keepRow = keep   -- (row, q, env, opts) -> bool: the filters of questRows, for other lists of quests

local SORTS = {
  name = function(r) return r.name:lower() end,
  level = function(r) return r.level or -99 end,
  minLevel = function(r) return r.minLevel or -99 end,
  xp = function(r) return r.xp or -1 end,
  rewards = function(r) return r.rewardsUnknown and "\255" or (r.rewardSort or r.rewards):lower() end,
  labels = function(r) return r.labelText:lower() end,
  starts = function(r) return (r.starts or "\255"):lower() end,
  state = function(r) return STATE_ORDER[r.state] or 99 end,
  zone = function(r) return (r.zoneName or tostring(r.home or "")):lower() end,
}
local SECTION_ORDER = { main = 1, startsHere = 2, repeatable = 3 }

-- Model.questRows(zoneKey, env, opts) -> rows, info
--   opts: show = "all"|"can"|"notdone"|"done"|"ignored" (default all), myFaction (default true),
--         hideIgnored (default false), find = text, sort = "hub"|"name"|"level"|"minLevel"|"xp"|"rewards"|
--         "labels"|"starts"|"state" (default hub, then level), desc = true,
--         giver = "n:3143" | "o:123" (only quests that giver starts), hub = hub key (only quests of that hub)
--   info: { shown, total, greyKnown, sections = { main = n, startsHere = n, repeatable = n } }
function Model.questRows(zoneKey, env, opts)
  env = env or {}
  opts = opts or {}
  local z = Z(zoneKey, env.side)
  local rows, total = {}, 0
  local function take(id, section)
    local q = Q(id, env.side)
    if not q or Model.notInGameHidden(id, env) then return end
    total = total + 1
    local sec = section
    if sec == "main" and isRepeatable(q) then sec = "repeatable" end
    local row = Model.questRow(q, env, zoneKey, sec)
    if sec == "startsHere" then row.belongs = zoneName(q.home, env); row.belongsKey = q.home end
    if keep(row, q, env, opts) then rows[#rows + 1] = row end
  end
  for _, id in ipairs(z and list(z.quests) or {}) do take(id, "main") end
  for _, id in ipairs(z and list(z.startsHere) or {}) do take(id, "startsHere") end

  Model.sortRows(rows, opts)
  local secs = { main = 0, startsHere = 0, repeatable = 0 }
  for _, r in ipairs(rows) do secs[r.section] = (secs[r.section] or 0) + 1 end
  return rows, { shown = #rows, total = total, greyKnown = NS.Rules.greyKnown(env), sections = secs }
end

-- Model.sortRows(rows, opts): sections first (main, startsHere, repeatable), then opts.sort / opts.desc, else hub
-- then level; the id breaks ties. Rows without a section sort as one section.
function Model.sortRows(rows, opts)
  opts = opts or {}
  local key = SORTS[opts.sort]
  table.sort(rows, function(a, b)
    local sa, sb = SECTION_ORDER[a.section] or 9, SECTION_ORDER[b.section] or 9
    if sa ~= sb then return sa < sb end
    if key then
      local va, vb = key(a), key(b)
      if va ~= vb then if opts.desc then return va > vb end return va < vb end
    else
      local ha, hb = a.hub or "\255", b.hub or "\255"
      if ha ~= hb then return ha < hb end
      local la, lb = a.level or -99, b.level or -99
      if la ~= lb then return la < lb end
    end
    return a.id < b.id
  end)
  return rows
end

-- ---------------------------------------------------------------- the details pane (M2)
local function placeRows(out, kind, label, ref, env)
  local d = DB()
  local kinds = kind == "starts" and { "npc", "object", "item" } or { "npc", "object" }
  local any = false
  for _, k in ipairs(kinds) do
    for _, id in ipairs(list(ref and ref[k])) do
      any = true
      local rec = d and d[k] and d[k](id)
      local name = (rec and rec.name) or (k .. " " .. id)
      if k == "item" then
        local text = label .. ": item " .. name
        local srcs = rec and Model.dropNames(rec, 3) or {}
        if #srcs > 0 then text = text .. " (drops from " .. table.concat(srcs, ", ") .. ")" end
        out[#out + 1] = { kind = "place", text = text, item = id, role = kind }
      else
        local title = rec and rec.title and (" <" .. rec.title .. ">") or ""
        local where, n = nil, 0
        local maps = {}
        for m in pairs(rec and rec.spawns or {}) do maps[#maps + 1] = m end
        table.sort(maps)
        local m = maps[1]
        local pt = m and rec.spawns[m][1]
        for _, mm in ipairs(maps) do n = n + #rec.spawns[mm] end
        if pt then
          where = mapName(m, env) .. " " .. coord(pt[1]) .. ", " .. coord(pt[2])
          if n > 1 then where = where .. " (" .. n .. " spots)" end
        else
          where = "place not known"
        end
        out[#out + 1] = { kind = "place", text = label .. ": " .. name .. title .. ", " .. where,
          npc = k == "npc" and id or nil, object = k == "object" and id or nil, map = m,
          x = pt and pt[1], y = pt and pt[2], role = kind, pin = pt ~= nil }
      end
    end
  end
  if not any then out[#out + 1] = { kind = "place", text = label .. ": not known", role = kind, unknown = true } end
end

-- ---------------------------------------------------------------- where objectives are (M8, NS.Where)
Model.WHERE_SOURCES = 3       -- sources shown per objective while folded
Model.WHERE_PLACES = 2        -- zones shown per source while folded
Model.WHERE_ALL = 30          -- sources shown when unfolded (some items drop from hundreds of mobs)

local HOW_TEXT = { drop = "Drops from", vendor = "Sold by", object = "Found in", credit = "Counts for it:",
  kill = "Kill", use = "Use" }
Model.HOW_TEXT = HOW_TEXT

local function levelText(s)
  local lo, hi = tonumber(s.level), tonumber(s.levelMax)
  if not lo or lo <= 0 then return "" end
  if hi and hi > lo then return " (level " .. lo .. "-" .. hi .. ")" end
  return " (level " .. lo .. ")"
end
Model.levelText = levelText

-- Use the same precision as the item and creature pages, including very small positive rates.
local function chanceText(v)
  v = tonumber(v)
  if not v or v < 0 then return nil end
  if NS.Wiki and NS.Wiki.pct then return NS.Wiki.pct(v) end
  local t
  if v >= 9.95 then t = string.format("%d", math.floor(v + 0.5))
  elseif v >= 0.95 then t = string.format("%.1f", v)
  else t = string.format("%.2f", v) end
  if t:find(".", 1, true) then t = t:gsub("0+$", ""):gsub("%.$", "") end
  return t .. "%"
end
Model.chanceText = chanceText
Model.CHANCE_FROM = {
  server = "a reconstruction of the original game's server data (through QuestieDB)",
  observed = "Wowhead's loot statistics of the original game (through QuestieDB)",
  fix = "a figure corrected by hand in QuestieDB",
}

-- The first `max` droppers of an item as names, the likeliest first: "Riverpaw Gnoll 35%"
local function dropNames(rec, max)
  local d = DB()
  local out = {}
  local W = type(NS.Where) == "table" and type(NS.Where.drops) == "function" and NS.Where or nil
  local drops = W and W.drops(rec) or {}
  if not W then for _, n in ipairs(list(rec and rec.drops)) do drops[#drops + 1] = { id = n } end end
  for _, x in ipairs(drops) do
    local nr = d and d.npc and d.npc(x.id)
    local c = chanceText(x.chance)
    out[#out + 1] = (nr and nr.name or ("npc " .. x.id)) .. (c and (" " .. c) or "")
    if #out >= max then break end
  end
  return out, #drops
end
Model.dropNames = dropNames

local function placeName(p, env)
  if p.zoneKey then return zoneName(p.zoneKey, env) end
  return mapName(p.map, env) or p.zone or "?"
end

-- Reorders a target's sources and places for the character: where they stand first (env.map, up its parents to a
-- zone of the data), then Where's own order (the quest's home zone, then most spots). Returns copies.
local function nearFirst(t, here)
  local srcs = {}
  for i, s in ipairs(t.sources) do
    -- the place where they stand first, the rest in Where's order
    local places, hit = {}, false
    for _, p in ipairs(s.places) do if here and p.map == here then hit = true; places[1] = p end end
    for _, p in ipairs(s.places) do if not (hit and p == places[1]) then places[#places + 1] = p end end
    local c = {}
    for k, v in pairs(s) do c[k] = v end
    c.places, c.here, c.order = places, hit, i
    srcs[#srcs + 1] = c
  end
  table.sort(srcs, function(a, b)
    if a.here ~= b.here then return a.here end
    return a.order < b.order
  end)
  return srcs
end

-- Rows for one target of NS.Where.targets under its objective line. opts.unfold[key] = true shows everything.
local function targetRows(out, q, t, env, opts, mark, here)
  local key = tostring(q.id) .. ":" .. (t.role == "objective" and ("o" .. tostring(t.objective)) or (t.role .. t.id))
  local open = type(opts.unfold) == "table" and opts.unfold[key] == true
  local srcs = nearFirst(t, here)
  local self = t.kind ~= "item"           -- an NPC or object objective is its own source: its places go right under it
  if #srcs == 0 then
    if t.role == "given" then return end      -- the giver hands it over: nothing to look for
    out[#out + 1] = { kind = "tnone", text = "  Where to get it: not recorded", target = t, objective = t.objective,
      role = t.role, mark = mark }
    return
  end
  local maxS = open and Model.WHERE_ALL or Model.WHERE_SOURCES
  local hidS, hidP = 0, 0
  for i, s in ipairs(srcs) do
    if i > maxS then
      hidS = hidS + 1
    else
      local indent = "  "
      if not self or s.how == "credit" then
        local chance = s.how == "drop" and chanceText(s.chance) or nil
        local who = "  " .. (s.through and (s.through .. ": ") or "") .. HOW_TEXT[s.how] .. " " .. s.name .. levelText(s)
        out[#out + 1] = { kind = "tsource", who = who, text = who .. (chance and (", " .. chance) or ""),
          how = s.how, chance = chance and s.chance or nil,
          source = s, target = t, objective = t.objective, role = t.role, mark = mark, npc = s.kind == "npc" and s.id or nil,
          object = s.kind == "object" and s.id or nil, fold = key }
        indent = "    "
      end
      if #s.places == 0 then
        out[#out + 1] = { kind = "tplace", text = indent .. (s.unmapped and s.unmapped > 0
            and (s.unmapped .. (s.unmapped == 1 and " spot" or " spots") .. " in an area with no map")
            or "place not known"),
          source = s, target = t, objective = t.objective, role = t.role, unknown = true, mark = mark, fold = key }
      end
      local maxP = open and #s.places or Model.WHERE_PLACES
      for j, p in ipairs(s.places) do
        if j > maxP then
          hidP = hidP + 1
        else
          local where = placeName(p, env)
          -- a map whose spawns are all (-1, -1) is known, the place on it is not (review LG5): no pin to put
          local known = type(p.spots) == "number" and p.spots > 0
          out[#out + 1] = { kind = "tplace", text = indent .. where .. ": "
              .. (known and (p.spots .. (p.spots == 1 and " known spot" or " known spots")) or "place not known"),
            place = p, source = s, target = t, objective = t.objective, role = t.role, mark = mark, here = here == p.map or nil,
            zoneName = where, fold = key, noSpot = (not known) or nil,
            pin = known and { source = s, map = p.map, quest = q.id, text = s.name, spots = p.spots, zone = where } or nil }
        end
      end
    end
  end
  if hidS > 0 or hidP > 0 or open then
    local parts = {}
    if hidS > 0 then parts[#parts + 1] = hidS .. (hidS == 1 and " more source" or " more sources") end
    if hidP > 0 then parts[#parts + 1] = hidP .. (hidP == 1 and " more zone" or " more zones") end
    local text
    if not open then text = "  + " .. table.concat(parts, ", ") .. " (click to show)"
    elseif hidS > 0 then text = "  " .. hidS .. " more not listed: the nearest are shown first (click to fold)"
    else text = "  Fold the list (click)" end
    out[#out + 1] = { kind = "tmore", text = text, fold = key, open = open, hidden = hidS + hidP, target = t,
      objective = t.objective, role = t.role }
  end
end

-- How many targets of this quest have a known spot: placed, total
function Model.whereCount(targets)
  local placed, all = 0, 0
  for _, t in ipairs(targets or {}) do
    all = all + 1
    local any = false
    for _, s in ipairs(t.sources) do for _, p in ipairs(s.places) do if p.spots > 0 then any = true end end end
    if any then placed = placed + 1 end
  end
  return placed, all
end

local ORIGIN_TEXT = {
  game = "your game", fix = "a QuestieDB correction", trace = "players' traces", wowhead = "Wowhead (Forever)",
  base = "Forever's client data", classic = "the original game (~)",
}
Model.ORIGIN_TEXT = ORIGIN_TEXT

-- Model.questDetail(id, env) -> rows, info   (nil when the quest is not in the data)
--   rows in the order M2 lists: title, labels, state, level, xp, requirements (head, reasons, suggestions),
--   needs first, opens, starts at, ends at, objectives, rewards, chain, data.
--   Row: { kind, text, quest = id (clickable), ok = true|false|nil, head = true, mark }
--   opts (optional): { unfold = { [key] = true } } shows every source of a folded objective (rows "tmore" carry key)
--   Under each objective with a target (NS.Where, when loaded): "tsource" (how and who), "tplace" (zone and the
--   number of known spots; row.pin = what "Pin on map" pins), "tnone" (nothing recorded), "tmore" (folded).
function Model.questDetail(id, env, opts)
  env = env or {}
  opts = type(opts) == "table" and opts or {}
  local q = Q(id, env.side)
  if not q then return nil end
  local side = env.side
  local R, X = NS.Rules, NS.Xp
  local out = {}
  local function add(r) out[#out + 1] = r; return r end
  local st, reasons = R.state(q, env)
  local colour, hard, level, levelColour = R.colour(q, env, st)
  if not levelColour then levelColour, level = R.difficulty(q, env) end

  add({ kind = "title", text = q.name or ("quest " .. id), quest = id, colour = colour, state = st })
  local labels = NS.Labels.of(q, side, env)
  if hard then table.insert(labels, 1, { key = "hard", text = "Hard", tip = "You can take it, but its level is red." }) end
  if #labels > 0 then add({ kind = "labels", text = NS.Labels.text(labels), labels = labels }) end
  local stText = R.stateLine(q, env, st, reasons)
  if reasons.ignored then stText = stText .. " (ignored)" end
  add({ kind = "state", text = stText, state = st, colour = colour })

  local lvText
  if type(level) == "number" and level < 0 then lvText = "Level: scales with you"
  else lvText = "Level " .. tostring(level or "?") end
  lvText = lvText .. ", needs level " .. (q.minLevel and tostring(q.minLevel) or "? (not recorded)")
  if q.maxLevel then lvText = lvText .. ", up to level " .. q.maxLevel end
  local src = q.src or {}
  local lvMark = (src.level == "classic" or src.minLevel == "classic") and "~" or nil
  add({ kind = "level", text = lvText, mark = lvMark, colour = levelColour })

  local xpNow = X.text(q, env.level)
  add({ kind = "xp", text = "XP: " .. xpNow .. (type(env.level) == "number" and (" at your level (" .. env.level .. ")") or ""),
        mark = q.xpSrc == "classic" and "~" or nil })
  add({ kind = "xpline", text = X.line(q) })

  add({ kind = "head", head = true, text = "Requirements", mark = reasons.noPrereq and "~" or nil,
        tip = reasons.noPrereq and "no prerequisite has been recorded for this quest yet" or nil })
  local anyReq = false
  for _, r in ipairs(reasons) do
    if r.kind ~= "suggest" and r.kind ~= "breadcrumb" then
      anyReq = true
      add({ kind = "req", text = r.text, ok = r.ok, quest = r.quest, quests = r.quests, soft = r.soft, req = r.kind })
    end
  end
  if not anyReq then add({ kind = "req", text = "None recorded", ok = true }) end
  for _, r in ipairs(reasons) do
    if r.kind == "breadcrumb" then add({ kind = "warn", text = r.text, quest = r.quest }) end
  end
  for _, r in ipairs(reasons) do
    if r.kind == "suggest" then add({ kind = "suggest", text = r.text, quest = r.quest, ok = nil }) end
  end

  add({ kind = "head", head = true, text = "Needs first" })
  local steps = NS.Chains.before(id, env)
  if #steps == 0 then add({ kind = "step", text = "Nothing" }) end
  for i, s in ipairs(steps) do
    if s.any then
      local names = {}
      for _, a in ipairs(s.any) do names[#names + 1] = a.name .. " (" .. (R.STATE_TEXT[a.state] or a.state) .. ")" end
      add({ kind = "step", text = i .. ". One of: " .. table.concat(names, " or "), quest = s.id, state = s.state, any = s.any })
    else
      add({ kind = "step", text = i .. ". " .. s.name .. " (" .. (R.STATE_TEXT[s.state] or tostring(s.state)) .. ")",
            quest = s.id, state = s.state })
    end
  end
  for _, c in ipairs(steps.cuts or {}) do
    add({ kind = "warn", text = "The data loops between " .. R.questName(c.from, side) .. " and "
          .. R.questName(c.to, side) .. ": one link was cut", quest = c.from })
  end

  add({ kind = "head", head = true, text = "Opens" })
  local after = NS.Chains.after(id, side)
  if #after == 0 then add({ kind = "opens", text = "Nothing recorded" }) end
  for _, a in ipairs(after) do add({ kind = "opens", text = R.questName(a, side), quest = a }) end

  add({ kind = "head", head = true, text = "Starts and ends" })
  placeRows(out, "starts", "Starts at", q.starts, env)
  placeRows(out, "ends", "Ends at", q.ends, env)

  add({ kind = "head", head = true, text = "Objectives" })
  if q.text then add({ kind = "objective", text = q.text }) end
  local d = DB()
  -- where each objective is (M8): NS.Where's targets, nearest zone first
  local W = type(NS.Where) == "table" and type(NS.Where.targets) == "function" and NS.Where or nil
  local byObj, extras = {}, {}
  local wantMark, needMark
  local hereKey = Model.hereZone(env)
  local here = hereKey and tonumber(hereKey:match("^m(%d+)$")) or nil
  if W then
    local okW, ts = pcall(W.targets, q, side)
    if okW and type(ts) == "table" then
      for _, t in ipairs(ts) do
        if t.role == "objective" then byObj[t.objective] = t else extras[#extras + 1] = t end
      end
    end
    wantMark = src.objectives == "classic" and "~" or nil
    needMark = (src.needItems == "classic" or src.sourceItem == "classic") and "~" or nil
  end
  for oi, o in ipairs(list(q.objectives)) do
    local what
    if o.text then what = o.text
    elseif o.kind == "npc" then local r = d.npc and d.npc(o.id); what = "Kill " .. ((r and r.name) or ("npc " .. o.id))
    elseif o.kind == "object" then local r = d.object and d.object(o.id); what = "Use " .. ((r and r.name) or ("object " .. o.id))
    elseif o.kind == "item" then what = itemName(o.id)
    elseif o.kind == "rep" then what = "Reputation with " .. R.factionName(o.id)
    else what = (o.kind or "objective") .. " " .. tostring(o.id) end
    add({ kind = "objective", text = what .. ((o.n and o.n > 1) and (" x" .. o.n) or ""), objective = o, index = oi,
          mark = byObj[oi] and wantMark or nil })
    if byObj[oi] then targetRows(out, q, byObj[oi], env, opts, wantMark, here) end
  end
  if not q.text and #list(q.objectives) == 0 then add({ kind = "objective", text = "Not recorded" }) end
  if #list(q.needItems) > 0 or q.sourceItem then
    local names = {}
    for _, it in ipairs(list(q.needItems)) do names[#names + 1] = itemName(it) end
    if q.sourceItem then names[#names + 1] = itemName(q.sourceItem) .. " (given to you)" end
    add({ kind = "objective", text = "You will need: " .. table.concat(names, ", "), needs = true })
    for _, t in ipairs(extras) do
      if #t.sources > 0 and (#extras > 1 or t.role == "given") then
        add({ kind = "tsub", text = "  " .. t.name .. (t.role == "given" and " (given to you)" or ""), target = t, role = t.role,
              item = t.id, mark = needMark })
      end
      targetRows(out, q, t, env, opts, needMark, here)
    end
  end
  if #list(q.group) > 0 then
    local names = {}
    for _, g in ipairs(list(q.group)) do names[#names + 1] = R.questName(g, side) end
    add({ kind = "objective", text = "Done together with: " .. table.concat(names, ", ") })
  end
  if #list(q.children) > 0 then
    for _, c in ipairs(list(q.children)) do add({ kind = "child", text = "Part: " .. R.questName(c, side), quest = c }) end
  end

  add({ kind = "head", head = true, text = "Rewards" })
  add({ kind = "reward", text = "XP: " .. (X.known(q) and X.num(X.full(q)) or "not known"), mark = q.xpSrc == "classic" and "~" or nil })
  local rw, unknown = Model.rewardText(q)
  add({ kind = "reward", text = unknown and "Money and items: not read yet" or rw, unknown = unknown })

  -- the quest's step on its line, as the quest page numbers it (Chains.pos, M1-056)
  local c = type(NS.Chains.pos) == "function" and NS.Chains.pos(id, env) or nil
  if c then
    add({ kind = "chain", text = "Chain " .. c.index .. " of " .. c.count .. ": " .. c.name, chain = c.key,
          mark = c.estimate and "~" or nil })   -- ~ only for a name that is original-game knowledge
  end

  add({ kind = "head", head = true, text = "Data" })
  local fields = {}
  for f in pairs(src) do fields[#fields + 1] = f end
  table.sort(fields)
  for _, f in ipairs(fields) do
    add({ kind = "data", text = f .. ": " .. (ORIGIN_TEXT[src[f]] or tostring(src[f])), mark = src[f] == "classic" and "~" or nil,
          field = f, origin = src[f] })
  end
  if q.xpSrc then add({ kind = "data", text = "xp: " .. (ORIGIN_TEXT[q.xpSrc] or q.xpSrc), field = "xp", origin = q.xpSrc }) end
  add({ kind = "data", text = "~ = from the original game or a guess, not yet seen in Forever" })

  return out, { state = st, colour = colour, hard = hard or false, reasons = reasons,
                level = level, levelColour = levelColour,
                actions = { "done", "ignore", "goal" } }
end

-- Find quests by id or name: exact name first. -> ids
function Model.findQuests(text, env)
  local d = DB()
  local n = tonumber(text)
  if n and Q(n, env and env.side) then return { n } end
  if not d or type(d.find) ~= "function" or type(text) ~= "string" or text == "" then return {} end
  local res = d.find(text) or {}
  local ids = list(res.quests)
  local t = text:lower()
  local exact = {}
  for _, id in ipairs(ids) do
    local q = Q(id, env and env.side)
    if q and q.name and q.name:lower() == t then exact[#exact + 1] = id end
  end
  if #exact > 0 then return exact end
  return ids
end

-- ================================================================================================================
-- Same-named quests (third look test, 2026-11-17; notes/looktest3.md). Many quests share a name: steps of one chain,
-- race and class variants, exclusive choices, the same errand from other givers, repeatable sets. A short tag tells
-- them apart wherever a quest is named. Logic only: no game call.
-- ================================================================================================================

-- The order in which a tag is looked for: the first dimensions that tell the group apart are used; the id is last.
Model.DISTINCT_ORDER = { "part", "race", "class", "choice", "repeat", "giver", "place", "ender", "asks", "level" }

local function nameKey(name)
  return (tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
end
Model.nameKey = nameKey

-- The names of a race or class set; nil for no restriction, and (races) for every race of one faction and no
-- other, which is a faction quest rather than a race variant.
local function setNames(set, LIST, races)
  local R = NS.Rules
  if set == nil or not R or R.emptySet(set) then return nil end
  local idx = {}
  for i in pairs(LIST) do idx[#idx + 1] = i end
  table.sort(idx)
  local names, seen, n, sides, allOf = {}, {}, 0, {}, {}
  for _, i in ipairs(idx) do
    local e = LIST[i]
    if e.side then allOf[e.side] = (allOf[e.side] or 0) + 1 end
    if R.inSet(set, i, LIST) then
      n = n + 1
      if e.side then sides[e.side] = (sides[e.side] or 0) + 1 end
      if not seen[e.name] then seen[e.name] = true; names[#names + 1] = e.name end
    end
  end
  if n == 0 then return nil end
  if races then
    for s, c in pairs(sides) do
      if c == n and c == allOf[s] then return nil end
    end
  end
  if #names > 3 then return #names .. (races and " races" or " classes") end
  return table.concat(names, ", ")
end

local function giverText(q)
  local d = DB()
  local st = q.starts or {}
  for _, k in ipairs({ "npc", "object" }) do
    for _, id in ipairs(list(st[k])) do
      local r = d and d[k] and d[k](id)
      if r and r.name then return "from " .. r.name end
    end
  end
  for _, id in ipairs(list(st.item)) do
    local r = d and d.item and d.item(id)
    return "from " .. ((r and r.name) or ("item " .. id))
  end
  return nil
end
-- Where the first giver stands: "at 41.2, 77.0" (same-named givers, such as the objects of one kind, stand apart)
local function placeText(q)
  local d = DB()
  local st = q.starts or {}
  for _, k in ipairs({ "npc", "object" }) do
    for _, id in ipairs(list(st[k])) do
      local r = d and d[k] and d[k](id)
      if r and type(r.spawns) == "table" then
        local m, x, y = Model.firstSpot(r)
        if m then return "at " .. coord(x) .. ", " .. coord(y) end
      end
    end
  end
  return nil
end

local function enderName(q)
  local d = DB()
  local en = q.ends or {}
  for _, k in ipairs({ "npc", "object" }) do
    for _, id in ipairs(list(en[k])) do
      local r = d and d[k] and d[k](id)
      if r and r.name then return r.name end
    end
  end
  return nil
end
Model.enderName = enderName

-- What the quest asks for, in a few words: "for Silk Cloth", "for Silk Cloth, Mageweave Cloth"
local function asksText(q)
  local d = DB()
  local names, seen = {}, {}
  for _, o in ipairs(list(q.objectives)) do
    if type(o) == "table" then
      local n
      if o.kind == "item" then n = itemName(o.id)
      elseif o.kind == "npc" then local r = d and d.npc and d.npc(o.id); n = r and r.name
      elseif o.kind == "object" then local r = d and d.object and d.object(o.id); n = r and r.name
      else n = o.text end
      if n and not seen[n] and #names < 3 then seen[n] = true; names[#names + 1] = n end
    end
  end
  if #names == 0 then return nil end
  return "for " .. table.concat(names, ", ")
end

-- The values of each dimension for one group: v[dim][id] = text | nil
local function groupValues(members, qs, side)
  local v = {}
  for _, dim in ipairs(Model.DISTINCT_ORDER) do v[dim] = {} end
  -- part: same-named members of one chain, numbered by their depth in it
  local C = NS.Chains
  if C and (type(C.part) == "function" or type(C.of) == "function") then
    local byChain, keys = {}, {}
    for _, id in ipairs(members) do
      local ok, key, index
      if type(C.part) == "function" then ok, key, index = pcall(C.part, id, side)
      else
        local c
        ok, c = pcall(C.of, id, side)
        if ok and type(c) == "table" then key, index = c.key, c.index end
      end
      if ok and key then
        if not byChain[key] then byChain[key] = {}; keys[#keys + 1] = key end
        table.insert(byChain[key], { id = id, depth = tonumber(index) or 0 })
      end
    end
    for _, key in ipairs(keys) do
      local ms = byChain[key]
      if #ms >= 2 then
        local depths, seen = {}, {}
        for _, m in ipairs(ms) do if not seen[m.depth] then seen[m.depth] = true; depths[#depths + 1] = m.depth end end
        table.sort(depths)
        if #depths >= 2 then
          local rank = {}
          for i, dd in ipairs(depths) do rank[dd] = i end
          for _, m in ipairs(ms) do v.part[m.id] = "part " .. rank[m.depth] .. " of " .. #depths end
        end
      end
    end
  end
  local inGroup = {}
  for _, id in ipairs(members) do inGroup[id] = true end
  local R, L = NS.Rules, NS.Labels
  for _, id in ipairs(members) do
    local q = qs[id]
    if R then
      v.race[id] = setNames(q.races, R.RACES, true)
      v.class[id] = setNames(q.classes, R.CLASSES, false)
    end
    for _, ex in ipairs(list(q.exclusive)) do if inGroup[ex] then v.choice[id] = "choice" end end
    if L and type(L.isRepeatable) == "function" and L.isRepeatable(q) then v["repeat"][id] = "repeatable" end
    v.giver[id] = giverText(q)
    v.place[id] = placeText(q)
    local en = enderName(q)
    v.ender[id] = en and ("to " .. en) or nil
    if type(q.level) == "number" then v.level[id] = q.level < 0 and "scales" or ("level " .. q.level) end
    v.asks[id] = asksText(q)
  end
  return v
end

-- What a member without a value of a dimension that tells the group apart is called (nil: nothing)
local NONE = { race = "any race", class = "any class", ["repeat"] = "once" }

local function tagGroup(members, qs, side, info)
  local v = groupValues(members, qs, side)
  local parts = {}
  for _, id in ipairs(members) do parts[id] = {} end
  local function composite(id) return table.concat(parts[id], ", ") end
  -- Members alike so far form a cluster; a dimension is added only inside a cluster where it differs, so a
  -- quest already told apart gets no longer tag.
  local function clusters()
    local by, order = {}, {}
    for _, id in ipairs(members) do
      local t = composite(id)
      if not by[t] then by[t] = {}; order[#order + 1] = t end
      table.insert(by[t], id)
    end
    local open = {}
    for _, t in ipairs(order) do if #by[t] > 1 then open[#open + 1] = by[t] end end
    return open
  end
  for _, dim in ipairs(Model.DISTINCT_ORDER) do
    local open = clusters()
    if #open == 0 then break end
    local vals, usedHere = v[dim], false
    for _, cl in ipairs(open) do
      local first, varies = nil, false
      for i, id in ipairs(cl) do
        local x = vals[id] or ""
        if i == 1 then first = x elseif x ~= first then varies = true end
      end
      if varies then
        usedHere = true
        for _, id in ipairs(cl) do
          local x = vals[id] or NONE[dim]
          if x then table.insert(parts[id], x) end
        end
      end
    end
    if usedHere then info.used[dim] = (info.used[dim] or 0) + 1 end
  end
  -- a member told apart only by having no value (another is "part 1 of 2", this one is in no chain): its own first
  -- value of the order, when no other member has the same
  local empties = 0
  for _, id in ipairs(members) do if composite(id) == "" then empties = empties + 1 end end
  for _, id in ipairs(members) do
    if empties == 1 and composite(id) == "" then
      for _, dim in ipairs(Model.DISTINCT_ORDER) do
        local x = v[dim][id]
        if x then
          local clash = false
          for _, o in ipairs(members) do if o ~= id and composite(o) == x then clash = true end end
          if not clash then table.insert(parts[id], x) end
          break
        end
      end
    end
  end
  -- an exclusive alternative always says so ("choice"), also when the word alone does not tell the group apart
  for _, id in ipairs(members) do
    if v.choice[id] then
      local has = false
      for _, x in ipairs(parts[id]) do if x == "choice" then has = true end end
      if not has then table.insert(parts[id], 1, "choice") end
    end
  end
  -- last: the id, only for a member still without a tag or alike another
  local count, out = {}, {}
  for _, id in ipairs(members) do local t = composite(id); count[t] = (count[t] or 0) + 1 end
  for _, id in ipairs(members) do
    local t = composite(id)
    if t == "" or count[t] > 1 then
      table.insert(parts[id], "id " .. id)
      info.viaId = info.viaId + 1
      info.idIds[#info.idIds + 1] = id
    end
    out[id] = composite(id)
  end
  return out
end

-- A variant this character can never take for its race or class (not its faction: lists already keep to it).
-- Read from the race and class requirements alone (not the whole state), so a tag depends on the faction, race and
-- class only and can be kept across env versions (review R7). It does not look at the log: a quest the data gives to
-- another race can still be in the log (a wrong race set, or Forever opened it), so a list keeps those itself
-- (Model.distinct's opts.keep, review LG1).
-- The two set tests are read straight from the record (the review's main simplification: it used to build the whole
-- Rules.reasons checklist, naming every related quest, to read these two lines). Same answer as the race and class
-- lines of Rules.reasons: a set that is empty limits nobody, a race or class not known fails nothing.
local function raceClassNever(q, env)
  local R = NS.Rules
  if not R or type(env) ~= "table" or type(q) ~= "table" then return false end
  if not R.emptySet(q.races) then
    local ri = R.raceIndex(env)
    if ri and not R.inSet(q.races, ri, R.RACES) then return true end
  end
  if not R.emptySet(q.classes) then
    local ci = R.classIndex(env)
    if ci and not R.inSet(q.classes, ci, R.CLASSES) then return true end
  end
  return false
end
Model.raceClassNever = raceClassNever

-- Model.distinct(ids, env [, opts]) -> tags, info
--   tags[id] = "part 2 of 3" | "Undead" | "choice, from Mor'rogal" | ... for every id whose name another id of the
--   list shares (nil for a name that is unique in the list). Dimensions in Model.DISTINCT_ORDER, the id only last.
--   opts.hide (default true): a race or class variant this character can never take is hidden when a same-named
--   variant it can take is in the list (info.hidden[id] = true, info.hiddenN); the rest are then tagged among
--   themselves. A hidden one is still tagged (against its whole group), so a page that names it can tell it apart.
--   opts.keep = { [id] = true }: never hidden whatever its race or class says (a list passes the quests the character
--   holds or has done: review LG1, the data's race set can be wrong and the game's log is the truth).
--   info = { groups = names shared, shared = quests in them, hidden, hiddenN, viaId = tags that needed the id,
--            idIds, used = { [dim] = groups that used it }, ambiguous = groups whose tags still collide (always 0) }
function Model.distinct(ids, env, opts)
  env = type(env) == "table" and env or {}
  opts = type(opts) == "table" and opts or {}
  local side = env.side
  local qs, groups, order, seen = {}, {}, {}, {}
  for _, id in ipairs(list(ids)) do
    if type(id) == "number" and not seen[id] then
      seen[id] = true
      local q = Q(id, side)
      if q then
        qs[id] = q
        local k = nameKey(q.name or ("quest " .. id))
        if not groups[k] then groups[k] = {}; order[#order + 1] = k end
        table.insert(groups[k], id)
      end
    end
  end
  local info = { groups = 0, shared = 0, hidden = {}, hiddenN = 0, viaId = 0, idIds = {}, used = {}, ambiguous = 0 }
  local tags = {}
  for _, k in ipairs(order) do
    local g = groups[k]
    if #g >= 2 then
      table.sort(g)
      info.groups, info.shared = info.groups + 1, info.shared + #g
      local visible, hidden = g, {}
      if opts.hide ~= false then
        local can, cant = {}, {}
        local keep = type(opts.keep) == "table" and opts.keep or nil
        for _, id in ipairs(g) do
          if not (keep and keep[id]) and raceClassNever(qs[id], env) then cant[#cant + 1] = id else can[#can + 1] = id end
        end
        if #can > 0 and #cant > 0 then
          visible, hidden = can, cant
          for _, id in ipairs(cant) do info.hidden[id] = true; info.hiddenN = info.hiddenN + 1 end
        end
      end
      if #visible >= 2 then
        for id, t in pairs(tagGroup(visible, qs, side, info)) do tags[id] = t end
      end
      if #hidden > 0 then
        local all = tagGroup(g, qs, side, { used = {}, viaId = 0, idIds = {} })
        for _, id in ipairs(hidden) do tags[id] = all[id] end
      end
      if #visible >= 2 then
        local seenT = {}
        for _, id in ipairs(visible) do
          local t = tags[id] or ""
          if t == "" or seenT[t] then info.ambiguous = info.ambiguous + 1 break end
          seenT[t] = true
        end
      end
    end
  end
  return tags, info
end

-- Every quest of this side's view with exactly this quest's name (the whole data, through DB.find), lowest id
-- first; quests locked to the other faction are left out. Cached until env changes.
-- The name index (review R7): name key -> ids, per side, over every quest of the data, built once on the first
-- question and kept until the data changes (Model.resetNames, run by Chains.reset, which DB.refresh calls when a
-- quest's title changed, and by Model.clearCache). Without DB.questIds the old search through DB.find is used.
local nameIndex = {}
local sameCache = {}         -- [side] = { [name key] = ids }: Model.sameName
local tagCache = {}          -- [side|race|class] = { [id] = tag | false }: what Model.questTag answered
local warming = {}           -- [side] = { ids, at, ix }: an index being built a slice at a time (Model.warmNames)
function Model.resetNames() nameIndex = {}; tagCache = {}; sameCache = {}; warming = {} end
Model.resetTags = function() tagCache = {} end
-- Adds up to `budget` quests (all when nil) to the index being built for side k; true once it is whole.
local function growNames(k, budget, expired)
  if nameIndex[k] ~= nil then return true end
  local w = warming[k]
  if not w then
    local d = DB()
    if not d or type(d.questIds) ~= "function" then nameIndex[k] = false return true end
    local okI, ids = pcall(d.questIds)
    if not okI or type(ids) ~= "table" then nameIndex[k] = false return true end
    w = { ids = ids, at = 0, ix = {} }
    warming[k] = w
  end
  local ids, ix = w.ids, w.ix
  local readName = rawget(DB(),"questIndexName")
  local last = budget and math.min(#ids, w.at + budget) or #ids
  for i = w.at + 1, last do
    local x = ids[i]
    local title
    if readName then title = readName(x,k)
    else local o = Q(x,k); title = o and o.name end
    if title then
      local nk = nameKey(title)
      local l = ix[nk]
      if not l then l = {}; ix[nk] = l end
      l[#l + 1] = x
    end
    -- Poll between batches. Always advance, even if preparing the id list used the entire slice.
    if expired and i < last and (i - w.at) % 8 == 0 and expired() then
      w.at = i
      return false
    end
  end
  w.at = last
  if last < #ids then return false end
  nameIndex[k] = ix
  warming[k] = nil
  return true
end
local function namesOf(side)
  local k = side == "H" and "H" or "A"
  growNames(k, nil)
  return nameIndex[k] or nil
end
Model.nameIndex = namesOf
-- Model.warmNames(side, budget [, expired]) -> true when the index is whole.
-- Read only packed titles where available. A caller with a timer (the game adapter,
-- after login) can call it once a frame with a budget of a few hundred quests. Nothing has to call it: the first
-- question that needs the index finishes it at once. Logic only, no game call.
function Model.warmNames(side, budget, expired)
  return growNames(side == "H" and "H" or "A", tonumber(budget) or 200, expired)
end

local function sameCached(side, key, fn)
  local k = side == "H" and "H" or (side == "A" and "A" or "-")
  local t = sameCache[k]
  if not t then t = {}; sameCache[k] = t end
  local v = t[key]
  if v == nil then v = fn(); t[key] = v end
  return v
end
function Model.sameName(id, env)
  env = type(env) == "table" and env or {}
  local q = Q(id, env.side)
  if not q or not q.name then return { id } end
  local key = nameKey(q.name)
  local fam = sameCached(env.side, key, function()
    local out = {}
    local ix = namesOf(env.side)
    local cand
    if ix then
      cand = ix[key] or {}
    else
      local d = DB()
      local ok, found = false, nil
      if d and type(d.find) == "function" then ok, found = pcall(d.find, q.name) end
      cand = list(ok and found and found.quests)
    end
    for _, x in ipairs(cand) do
      local o = Q(x, env.side)
      if o and nameKey(o.name) == key and not (o.side and env.side and o.side ~= env.side) then out[#out + 1] = x end
    end
    table.sort(out)
    return out
  end)
  for _, x in ipairs(fam) do if x == id then return fam end end
  local copy = { id }
  for _, x in ipairs(fam) do copy[#copy + 1] = x end
  table.sort(copy)
  return copy
end

-- Model.questTag(id, env) -> tag | nil: what tells this quest apart from every other quest of the same name in the
-- data (Model.distinct over Model.sameName, variants hidden as in a list): the same text wherever it is named.
--   Kept per faction, race and class (all a tag depends on) until the data changes, not per env table.
function Model.questTag(id, env)
  env = type(env) == "table" and env or {}
  if type(id) ~= "number" then return nil end
  local R = NS.Rules
  local sig = tostring(env.side) .. "|" .. tostring(R and R.raceIndex(env)) .. "|" .. tostring(R and R.classIndex(env))
  local tc = tagCache[sig]
  if not tc then tc = {}; tagCache[sig] = tc end
  local t = tc[id]
  if t == nil then
    local fam = Model.sameName(id, env)
    if #fam < 2 then t = false
    else
      local tags = Model.distinct(fam, env)
      t = tags[id] or false
    end
    tc[id] = t
  end
  return t or nil
end

-- -> "Seeping Corruption (part 2 of 3)", the plain name, the tag (nil when the name is unique)
function Model.taggedName(id, env)
  local q = Q(id, type(env) == "table" and env.side or nil)
  local name = (q and q.name) or ("quest " .. tostring(id))
  local t = Model.questTag(id, env)
  return t and (name .. " (" .. t .. ")") or name, name, t
end

-- ---------------------------------------------------------------- a quest's type and objectives in a few words
-- Model.objectiveSummary(q [, env]) -> { text = "Kill: A, B · Collect: C", parts = { { key, label, names } },
--   tip = { one line per objective, with its count }, types = { "Elite", ... }, kinds = n }
--   Kinds in the order the objectives come. A quest with no recorded objective is "Deliver: <item> to <ender>" or
--   "Talk to: <ender>". The quest's type tags (Dungeon, Raid, Elite, Group, PvP, Daily, Weekly, Repeatable) lead.
Model.OBJ_LABEL = { kill = "Kill", collect = "Collect", useobject = "Use", explore = "Explore", standing = "Reach",
  cast = "Cast", deliver = "Deliver", talk = "Talk to", escort = "Escort" }
local KIND_OF = { npc = "kill", credit = "kill", item = "collect", object = "useobject", area = "explore",
  rep = "standing", spell = "cast" }
Model.TYPE_KEYS = { dungeon = true, raid = true, elite = true, group = true, pvp = true, daily = true, weekly = true,
  monthly = true, repeatable = true }
Model.SEP = " \194\183 "

function Model.objectiveSummary(q, env)
  local d = DB()
  local R = NS.Rules
  local byKey, order, tip = {}, {}, {}
  local function put(key, name, line)
    if not byKey[key] then
      byKey[key] = { label = Model.OBJ_LABEL[key] or key, names = {}, seen = {} }
      order[#order + 1] = key
    end
    local e = byKey[key]
    if name and not e.seen[name] then e.seen[name] = true; e.names[#e.names + 1] = name end
    tip[#tip + 1] = line
  end
  for _, o in ipairs(list(q.objectives)) do
    if type(o) == "table" then
      local key = KIND_OF[o.kind] or "explore"
      local name
      if o.kind == "npc" then local r = d and d.npc and d.npc(o.id); name = (r and r.name) or o.text
      elseif o.kind == "item" then name = itemName(o.id)
      elseif o.kind == "object" then local r = d and d.object and d.object(o.id); name = (r and r.name) or o.text
      elseif o.kind == "rep" then name = R and R.factionName(o.id) or o.text
      elseif o.kind == "credit" then
        name = o.text
        if not name and o.id then local r = d and d.npc and d.npc(o.id); name = r and r.name end
      else name = o.text end
      if key == "explore" and type(o.text) == "string" and o.text:lower():find("escort", 1, true) then key = "escort" end
      name = name or (key == "cast" and "a spell" or "a place")
      local n = tonumber(o.n)
      put(key, name, (Model.OBJ_LABEL[key] or key) .. ": " .. name .. ((n and n > 1) and (" x" .. n) or ""))
    end
  end
  if #order == 0 then
    local ender = enderName(q)
    if type(q.sourceItem) == "number" and q.sourceItem ~= 0 then
      local what = itemName(q.sourceItem) .. (ender and (" to " .. ender) or "")
      put("deliver", what, "Deliver: " .. what)
    else
      local who = ender or "whoever it ends with"
      put("talk", who, "Talk to: " .. who)
    end
  end
  local types = {}
  if NS.Labels then
    local ok, ls = pcall(NS.Labels.of, q, env and env.side)
    for _, l in ipairs(ok and type(ls) == "table" and ls or {}) do
      if Model.TYPE_KEYS[l.key] then types[#types + 1] = l.text end
    end
  end
  local segs, parts = {}, {}
  for _, k in ipairs(order) do
    local e = byKey[k]
    parts[#parts + 1] = { key = k, label = e.label, names = e.names }
    segs[#segs + 1] = e.label .. ": " .. table.concat(e.names, ", ")
  end
  local text = table.concat(segs, Model.SEP)
  if #types > 0 then
    text = table.concat(types, ", ") .. Model.SEP .. text
    table.insert(tip, 1, table.concat(types, ", "))
  end
  return { text = text, parts = parts, tip = tip, types = types, kinds = #order }
end

-- ---------------------------------------------------------------- the player's own marks (SHEET, wave C, 2026-11-21)
-- Saved per character as KoboldsCandleDB.chars[charKey].mark = { [questId] = "done" | "ignore" } (PLAN 3.6), the
-- table Game.lua reads into env.mark. Only Candle's own saved data changes: nothing here reaches the game. The page's
-- "Hide this quest" is "ignore", "Mark done" is "done"; one quest holds one mark at most (a new one replaces the old).
-- The caller names the character (env.key of the character playing): Model asks the game nothing.
--   Model.MARK_VALUES                        { done = true, ignore = true }
--   Model.markOf(id, env) -> "done" | "ignore" | nil      the mark env carries
--   Model.setMark(id, value, charKey) -> ok, why          value "done" | "ignore"; nil clears
--   Model.clearMark(id, charKey) -> ok, why
--   Model.onMarkChange(fn)                    fn(id, value, charKey) after every change (repaint the list and the maps)
Model.MARK_VALUES = { done = true, ignore = true }
local markFns = {}

function Model.onMarkChange(fn)
  if type(fn) == "function" then markFns[#markFns + 1] = fn end
end

function Model.markOf(id, env)
  local m = type(env) == "table" and type(env.mark) == "table" and env.mark[tonumber(id)] or nil
  return Model.MARK_VALUES[m] and m or nil
end

-- The game wins (review L4): a "done" mark on a quest the game's own completed list (env.doneSrc "game", or "flag"
-- quest by quest) says is NOT done is overruled. -> true | false. A quest in the log is the log's, not the mark's.
--   Model.markOverruled(id, env) -> true | false
--   Model.gameWins(id, env) -> env, or a copy of env without that one overruled mark (for working out one quest's state)
function Model.markOverruled(id, env)
  id = tonumber(id)
  if not id or Model.markOf(id, env) ~= "done" then return false end
  if env.doneSrc ~= "game" and env.doneSrc ~= "flag" then return false end
  if type(env.done) ~= "table" then return false end
  if type(env.log) == "table" and env.log[id] ~= nil then return false end
  local ok, v = pcall(function() return env.done[id] end)
  return ok and v ~= true
end
function Model.gameWins(id, env)
  if not Model.markOverruled(id, env) then return env end
  local e = {}
  for k, v in pairs(env) do e[k] = v end
  local m = {}
  for k, v in pairs(env.mark) do if k ~= tonumber(id) then m[k] = v end end
  e.mark = m
  return e
end

-- The character's saved mark table through Core's typed readers (each made a table when it is not one); nil when
-- the saved root cannot be read.
local function savedMarks(charKey)
  if type(NS.saved) ~= "function" or type(NS.rdObj) ~= "function" then return nil end
  local ok, db = pcall(NS.saved)
  if not ok or type(db) ~= "table" then return nil end
  local chars = NS.rdObj(db, "chars")
  local c = NS.rdObj(chars, charKey)
  local mark = NS.rdObj(c, "mark")
  for k, v in pairs(mark) do
    if type(k) ~= "number" or not Model.MARK_VALUES[v] then mark[k] = nil end   -- as Game.lua reads it
  end
  return mark
end

function Model.setMark(id, value, charKey)
  id = tonumber(id)
  if not id or id <= 0 or id ~= floor(id) then return false, "not a quest id" end
  if value ~= nil and not Model.MARK_VALUES[value] then return false, "not a mark: " .. tostring(value) end
  if type(charKey) ~= "string" or charKey == "" then return false, "your character has not been read yet" end
  local mark = savedMarks(charKey)
  if not mark then return false, "the saved data cannot be read" end
  if mark[id] == value then return true end
  mark[id] = value
  -- a new env (Game.changed bumps its version), so every cache keyed on NS.envVersion() is built again
  local G = NS.Game
  if type(G) == "table" and type(G.changed) == "function" then pcall(G.changed) end
  for _, fn in ipairs(markFns) do pcall(fn, id, value, charKey) end
  return true
end

function Model.clearMark(id, charKey) return Model.setMark(id, nil, charKey) end
