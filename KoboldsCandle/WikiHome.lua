-- Kobold's Candle: the Compendium's home page (ticket M1-050, notes/wiki-home.md). LOGIC ONLY: no game call, no frame.
-- The prototype's Home A, "picture doors" (the owner's pick, M1-007: docs/work/kobolds-compendium/prototype/
-- compendium.html CATS and homeA; shot tools/shots/home_0.png): nine doors, three by three, each a picture, an icon,
-- the section's name and one line. A door opens its section's landing (Wiki.open(section key)). The search box is the
-- Compendium's own one in the top bar (Compendium.lua); nothing of it is here.
--
-- The one thing the prototype does not have: under each door's line, how many things the section holds, read from
-- the Kobold DB parts in slices (Wiki.wait: WH.SLICE records a step, the page fills in through Wiki.refresh), hidden
-- things not counted (NS.Wiki.hidden); "no data yet" when the part a door reads is not installed. The counts are
-- kept for the session (a few numbers) and counted again when a part registers later.
--
--   WH.DOORS                        the nine doors: { title, line, kind, icon, picture | icons, count }
--   WH.model() -> page model        In Full Book: Browse, selected zone and character, available doors.
--   WH.counts() -> { [door kind] = text | false (no part) }   WH.counting() -> true while slices remain
--   WH.work() -> the Wiki.wait work of the counts (step, done, cancel)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WH = NS.WikiHome or {}
NS.WikiHome = WH

local type, pairs, ipairs, pcall, tostring, tonumber, rawget, next = type, pairs, ipairs, pcall, tostring, tonumber,
  rawget, next

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function kdb() local K = rawget(_G, "KoboldDB") return isTable(K) and K or nil end
local function part(name)
  local K = kdb()
  if not (K and isFn(K.part)) then return nil end
  local ok, p = pcall(K.part, name)
  return ok and isTable(p) and p or nil
end
local function rawOf(section, name)
  local K = kdb()
  local r = K and isTable(K.raw) and K.raw[section] or nil
  r = isTable(r) and r[name] or nil
  return isTable(r) and r or nil
end

WH.SLICE = 2000           -- records a step of the counting looks at
local LS = "Interface\\Glues\\LoadingScreens\\"
local IC = "Interface\\Icons\\"

-- The doors, in the prototype's order and words (CATS). A picture is the game's own loading screen (a door whose
-- subject is one place) or a row or two of the game's icons (gear, professions, classes, factions), as the prototype
-- draws them. `count` names the counter below.
WH.DOORS = {
  { title = "Quests", line = "by zone, level and chain", kind = "quests", count = "quests",
    icon = "Interface\\GossipFrame\\AvailableQuestIcon", picture = LS .. "LoadScreenKalimdor", focus = 0.4 },
  { title = "NPCs and monsters", line = "where they stand, what they drop, sell or teach", kind = "creatures",
    count = "creatures", icon = IC .. "Achievement_Character_Orc_Male", picture = LS .. "LoadScreenBlackrockSpire", focus = 0.35 },
  { title = "Items and gear", line = "weapons, armour, trade goods", kind = "items", count = "items",
    icon = IC .. "INV_Sword_27", icons = { { "INV_Helmet_08", "INV_Shoulder_25", "INV_Chest_Plate16", "INV_Gauntlets_29",
      "INV_Boots_Plate_06" }, { "INV_Sword_39", "INV_Shield_06", "INV_Staff_13", "INV_Jewelry_Ring_15",
      "INV_Jewelry_Necklace_07" } } },
  { title = "Places", line = "zones, towns, flight points", kind = "places", count = "places",
    icon = IC .. "INV_Misc_Spyglass_03", picture = LS .. "LoadScreenEasternKingdom", focus = 0.3 },
  { title = "Professions", line = "crafting, gathering, secondary skills", kind = "profs", count = "profs",
    icon = IC .. "Trade_BlackSmithing", icons = { { "Trade_Alchemy", "Trade_BlackSmithing", "Trade_Engraving",
      "Trade_Engineering", "Trade_LeatherWorking" }, { "Trade_Tailoring", "Trade_Herbalism", "Trade_Mining",
      "INV_Misc_Pelt_Wolf_01" } } },
  { title = "Classes and races", line = "spells, talents, trainers", kind = "classes", count = "classes",
    icon = IC .. "INV_Misc_Book_09", iconSize = 31, icons = { { "ClassIcon_Warrior", "ClassIcon_Paladin", "ClassIcon_Hunter",
      "ClassIcon_Rogue", "ClassIcon_Priest", "ClassIcon_Shaman", "ClassIcon_Mage", "ClassIcon_Warlock", "ClassIcon_Druid" },
      { "Achievement_Character_Human_Male", "Achievement_Character_Dwarf_Male", "Achievement_Character_Nightelf_Male",
      "Achievement_Character_Gnome_Male", "Achievement_Character_Orc_Male", "Achievement_Character_Undead_Male",
      "Achievement_Character_Tauren_Male", "Achievement_Character_Troll_Male" } } },
  { title = "Dungeons and raids", line = "bosses, maps and loot", kind = "dungeons", count = "dungeons",
    icon = IC .. "Achievement_Dungeon_ClassicDungeonMaster", picture = LS .. "LoadScreenScholomance", focus = 0.45 },
  { title = "Reputation", line = "factions, and what each opens", kind = "rep", count = "rep",
    icon = IC .. "INV_Misc_Token_ArgentDawn3", icons = { { "INV_Misc_Token_ArgentDawn3", "Achievement_Reputation_Timbermaw",
      "INV_Misc_Tabard_Forsaken", "INV_Tabard_DarkspearC60" }, { "INV_Misc_Tournaments_banner_Orc",
      "INV_Misc_Tournaments_banner_Tauren", "INV_Misc_Tournaments_banner_Human" } } },
  { title = "PvP", line = "battlegrounds, honor, rewards", kind = "pvp", count = "pvp",
    icon = IC .. "INV_Banner_02", picture = LS .. "LoadScreenWarsongGulch", focus = 0.25 },
}

---------------------------------------------------------------------------------------------------------------
-- The counts, in slices
---------------------------------------------------------------------------------------------------------------

local function hidden(kind, id)
  local Wk = W()
  if isTable(Wk) and isFn(Wk.hidden) then
    local ok, h = pcall(Wk.hidden, kind, id)
    return ok and h == true
  end
  return false
end

local function num(n) local Wk = W() return (isTable(Wk) and isFn(Wk.num)) and Wk.num(n) or tostring(n) end
local function words(n, one, many) return num(n) .. " " .. (n == 1 and one or many) end

-- the counters: each is { tables = fn() -> { { t, kind } } | nil (no part), done = fn(n) -> text } (a table walked
-- key by key, each key asked hidden(kind, key)), { advance = fn() } for the shared creature walk,
-- or { now = fn() -> text | false } (a handful: counted at once).
-- Count directory identities, not display names or repeated rows in different groups.
local function distinct(rows, field, visible, seen)
  seen = seen or {}
  local n = 0
  for _, row in ipairs(rows) do
    local id = row[field]
    if id and not seen[id] and (not visible or visible(row)) then
      n, seen[id] = n + 1, true
    end
  end
  return n
end

local COUNTERS = {
  quests = { tables = function()
      if not part("Quests") then return nil end
      local t = rawOf("quests", "quests")
      return t and { { t, "quest" } } or nil
    end, done = function(n) return words(n, "quest", "quests") end },
  creatures = { tables = function()
      local advance = NS.WikiData.creatureDirectory()
      return advance and { { advance = advance } } or nil
    end, done = function(n) return words(n, "creature", "creatures") end },
  items = { tables = function()
      if not part("Items") then return nil end
      local t = rawOf("items", "item")
      return t and { { t, "item" } } or nil
    end, done = function(n) return words(n, "item", "items") end },
  -- the zones of the two continents, cities included: the Places landing's own lists (WikiPlaceData.contZones)
  places = { now = function()
      local PL = NS.WikiPlaceData
      local n, seen = 0, {}
      local function visible(z) return not PL.hidden(z.key) and not hidden("place", z.id) end
      for _, cmap in ipairs({ 1414, 1415 }) do
        n = n + distinct(PL.contZones(cmap), "id", visible, seen)
      end
      return words(n, "zone", "zones")
    end },
  profs = { now = function()
      local PD = NS.WikiProfData
      local n = isTable(PD) and isTable(PD.PROFS) and distinct(PD.PROFS, "id") or 0
      return n > 0 and words(n, "profession", "professions") or false
    end },
  classes = { now = function()
      local CD = NS.WikiClassData
      if not (isTable(CD) and isFn(CD.classes) and isFn(CD.races)) then return false end
      local okC, c = pcall(CD.classes)
      local okR, r = pcall(CD.races)
      local nc, nr = okC and isTable(c) and distinct(c, "id") or 0, okR and isTable(r) and distinct(r, "id") or 0
      if nc == 0 and nr == 0 then return false end
      return words(nc, "class", "classes") .. ", " .. words(nr, "race", "races")
    end },
  -- the Dungeons and raids landing's own list (WikiDungeon.instances: unconfirmed and closed ones left out)
  dungeons = { now = function()
      local n = distinct(NS.WikiDungeon.instances().list, "key")
      return words(n, "dungeon or raid", "dungeons and raids")
    end },
  rep = { now = function()
      local F = NS.WikiFactionData
      if not F.hasPart() then return false end
      return words(distinct(F.listed(false), "id"), "faction", "factions")
    end },
  -- the battlegrounds known to be in WoW Forever: the PvP section's own list (WikiPvpData.list, the same rule as its
  -- page), the game's other rows of the table left out
  pvp = { now = function()
      local PV = NS.WikiPvpData
      if not (isTable(PV) and isFn(PV.list)) then return false end
      local ok, l = pcall(PV.list)
      if not (ok and isTable(l)) then return false end
      local n = distinct(l, "id", function(b) return not hidden("battleground", b.id) end)
      return words(n, "battleground", "battlegrounds")
    end },
}
WH.COUNTERS = COUNTERS

-- the kept answers: [counter] = text | false (no data); the job walking the big tables
local kept, job = {}, nil
local function partsSig()
  local K = kdb()
  local sig = { tostring(K) }
  for name, data in pairs(K and K.parts or {}) do
    sig[#sig + 1] = name .. tostring(data)
  end
  table.sort(sig)
  return table.concat(sig, ":")
end
local keptSig = nil

local function fresh()
  local sig = partsSig()
  local m = NS.Model
  if m and isFn(m.questVisibilityKey) then sig = sig .. ":" .. m.questVisibilityKey() end
  if keptSig ~= sig then kept, job, keptSig = {}, nil, sig end
end

function WH.counts() fresh() return kept end

-- the job: the small counters at once, then the big tables SLICE records a step
local function newJob()
  local j = { queue = {}, at = 1, n = 0, key = nil, ti = 1 }
  for _, d in ipairs(WH.DOORS) do
    local c = COUNTERS[d.count]
    if c and kept[d.count] == nil then
      if c.now then
        local ok, v = pcall(c.now)
        kept[d.count] = ok and v or false
      else
        local ok, tables = pcall(c.tables)
        if ok and tables then j.queue[#j.queue + 1] = { name = d.count, tables = tables, done = c.done }
        else kept[d.count] = false end
      end
    end
  end
  return j
end

local function stepJob(budget)
  local j = job
  if not j then return false end
  budget = budget or WH.SLICE
  local looked = 0
  while looked < budget do
    local q = j.queue[j.at]
    if not q then return false end
    local tb = q.tables[j.ti]
    if not tb then
      kept[q.name] = q.done(j.n)
      j.at, j.ti, j.n, j.key = j.at + 1, 1, 0, nil
    elseif tb.advance then
      -- Resolving an optional name costs more than testing a packed key.
      -- Use the same smaller steps as the directory for this part.
      if looked >= NS.WikiCreature.LIST_SLICE then return true end
      local id = tb.advance()
      if id == nil then j.ti = j.ti + 1
      else
        looked = looked + 1
        if id then j.n = j.n + 1 end
      end
    else
      local t, kind = tb[1], tb[2]
      local k = j.key
      while looked < budget do
        k = next(t, k)
        if k == nil then break end
        looked = looked + 1
        if not hidden(kind, k) then j.n = j.n + 1 end
      end
      j.key = k
      if k == nil then j.ti = j.ti + 1 end
    end
  end
  return j.queue[j.at] ~= nil
end
WH.step = stepJob

function WH.counting()
  fresh()
  return job ~= nil and job.queue[job.at] ~= nil
end

-- the Wiki.wait work: one slice a step; the page is built again (Wiki.refresh) as each count lands
function WH.work()
  fresh()
  if not job then job = newJob() end
  local w = {}
  w.step = function() return stepJob(WH.SLICE) end
  w.done = function() return not (job and job.queue[job.at]) end
  w.cancel = function() end               -- the counts are kept for the session: leaving keeps what was counted
  return w
end

-- the whole count at once (chat, tests)
function WH.countAll()
  WH.work()
  local guard = 0
  while stepJob(1e9) and guard < 100 do guard = guard + 1 end
  return kept
end
function WH.reset() kept, job, keptSig = {}, nil, nil end

---------------------------------------------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------------------------------------------

-- Only the hub has the new Browse shortcuts. The old window keeps its
-- original nine picture doors, including the unavailable-data flags.
local function available(kind)
  if not W().registered(kind) then return false end
  if kind == "items" then return part("Items") ~= nil end
  if kind == "rep" or kind == "classes" then return part("Compendium") ~= nil end
  return true
end

local function levelKind()
  if W().registered("offers") then return "offers" end
  local win = NS.Window
  if win and isFn(win.showView) and isFn(win.viewDef) and win.viewDef("level") then return "level" end
end

-- Use the selected map, even while the player is browsing somewhere else.
local function selected()
  local h = NS.Hub.host()
  local key = h and h.state and h.state.zone
  local P = NS.WikiPlaceData
  if not (P and W().registered("place") and type(key) == "string" and key ~= "") then return end
  local resolved, z = P.keyOf(key)
  if not resolved or not z or not z.name or P.hidden(key) or hidden("place", key) then return end
  local id = P.idOf(key)
  if hidden("place", id) then return end
  return key, id, z.name, tonumber(z.map)
end

function WH.browse(rows, home)
  local out, map = {}, nil
  local level = levelKind()
  if rows[1] and rows[1].action == "map" then map = rows[1] end
  out[#out + 1] = { depth = 0, key = "home", title = "Home", kind = "home", cur = home }
  if level then
    local current = W().current()
    out[#out + 1] = { depth = 0, key = level, title = "At my level", kind = level,
      id = level == "offers" and selected() or nil, cur = current and current.kind == level }
  end
  -- Keep the order stable across visits. A missing subject takes its children with it.
  local groups = {}
  for _, row in ipairs(rows) do
    local group = groups[row.key] or {}
    groups[row.key] = group
    group[#group + 1] = row
  end
  for _, d in ipairs(WH.DOORS) do
    if available(d.kind) and groups[d.kind] then
      for _, row in ipairs(groups[d.kind]) do out[#out + 1] = row end
    end
  end
  out[#out + 1] = map
  return out
end

function WH.openLevel(zone)
  local kind = levelKind()
  if kind == "offers" then return NS.Hub.go(kind, zone) end
  if kind == "level" then return NS.Window.showView(kind) end
  return false
end

-- Only read an existing offer summary. Counting quests belongs to At my level.
local function details()
  local h = NS.Hub.host()
  local env = h and isFn(h.env) and h.env() or {}
  local key, id, zone, map = selected()
  local rows = {}
  local who = {}
  if env.level then who[#who + 1] = "Level " .. tostring(env.level) end
  if env.raceName then who[#who + 1] = env.raceName end
  if env.className then who[#who + 1] = env.className end
  if #who > 0 then rows[#rows + 1] = { "Character", table.concat(who, " ") } end
  local kind = levelKind()
  if kind then
    rows[#rows + 1] = { "Quests", "At my level", { kind = kind, id = key } }
  end
  if key then
    rows[#rows + 1] = { "Zone", zone, { kind = "place", id = id } }
    local offer = NS.ZoneOffer
    local summary = offer and isFn(offer.cached) and offer.cached(key, env)
    local n = summary and summary.now and summary.now.n
    if type(n) == "number" then rows[#rows + 1] = { "Take now", words(n, "quest", "quests") } end
  end
  if #rows > 0 then
    return { title = "Compendium", groups = { { rows = rows } },
      picture = map and { map = map, zone = zone, label = zone } or nil }
  end
end

function WH.model()
  fresh()
  local Wk = W()
  if not job then job = newJob() end
  local busy = job.queue[job.at] ~= nil
  if busy and isTable(Wk) and isFn(Wk.wait) then Wk.wait(WH.work()) end
  local hub = NS.Hub and NS.Hub.on()
  local doors = {}
  for _, d in ipairs(WH.DOORS) do
    if not hub or available(d.kind) then
      local v = kept[d.count]
      doors[#doors + 1] = { title = d.title, line = d.line, kind = d.kind, icon = d.icon, picture = d.picture, focus = d.focus,
        icons = d.icons, iconSize = d.iconSize, count = type(v) == "string" and v or nil,
        counting = v == nil, nodata = not hub and v == false }
    end
  end
  return { title = hub and "Browse the Compendium" or Wk.TITLE, bare = not hub,
    sub = hub and "Choose a subject or search by name. Tab from an empty search to browse." or nil,
    icon = hub and IC .. "INV_Misc_Spyglass_03" or nil, infobox = hub and details() or nil,
    sections = { { kind = "doors", doors = doors } } }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("home", { title = Wk.TITLE, build = function() return WH.model() end })
  return true
end
WH.register = register
register()

return WH
