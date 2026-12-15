-- Kobold's Candle: the Compendium's profession pages (ticket M1-045, notes/wiki-prof.md). LOGIC ONLY: no game call, no
-- frame. It words what WikiProfData.lua reads (filled in slices) into the page model Wiki.lua defines; WikiPage.lua
-- draws it. The layout is the HTML prototype's (docs/work/kobolds-compendium/prototype/sections/profs.js, the shots
-- tools/shots/profs_0.png .. profs_4.png), frozen by the owner: the same blocks in the same order with the same words.
--
--   Registered page kinds:
--     "profs"        the section's own page (the prototype's splash): Your professions, All professions (Crafting,
--                    Gathering, Secondary)
--     "profession"   id = the skill line (171 Alchemy, 182 Herbalism ...). variant:
--                      nil          the profession page: a crafting one (Recipes, by skill; Materials; Trainers) or a
--                                   gathering one (What it gathers; By zone; Trainers), the info box "Profession"
--                      "@<map>"     the same with a zone picked (the prototype's zone tool): the trainers there, and
--                                   for gathering the nodes there with the zone's map (its click: Show on map)
--                      "recipes"    every recipe (the prototype's variant 3): Learn / Yellow / Grey, Makes, Materials,
--                                   Learned from; the "Learned from" picker (All, Trainer, Recipe item, Not known)
--                      "nodes", "nodes@<map>"   every node, creature or water of a gathering profession (variant 4)
--   WikiProf.splash(D, env), WikiProf.page(D, id, zone, env), WikiProf.recipes(D, id, from),
--   WikiProf.nodes(D, id, zone, env) -> page model      the builders (D: WikiProfData.data(), ready or not)
--   WikiProf.variant(v) -> base ("" | "recipes" | "nodes"), zone (map id | nil)
--   WikiProf.learnText(row) -> the "Learned from" words of a recipe (read when the row is drawn)
--   WikiProf.LIST_KEEP = 30    seconds after leaving the professions pages before their facts are let go
--
-- Hide rules (the prototype's): every block is drawn; one the data cannot fill says "no data yet" (the part that would
-- fill it is not installed), "none known" when it was read and holds nothing. Nothing here crafts, buys or learns.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local PF = NS.WikiProf or {}
NS.WikiProf = PF

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local min, max = math.min, math.max
local concat = table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function PDx() return NS.WikiProfData end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function nd() return W().noData() end
local function num(n) return W().num(n) or tostring(n) end
local EMPTY = {}
local DOT = " \194\183 "

PF.NONE = "none known"
PF.LIST_KEEP = 30
PF.LIMIT = 15
PF.TOP = 12
PF.MARKS_NOTE = "~ the original game's number, not yet seen in WoW Forever" .. DOT .. "C counted in WoW Forever by players"
  .. DOT .. "F seen in WoW Forever (no count)"
PF.COUNTS_NOTE = "Counts are what the database holds today; a recipe or trainer it does not know is not counted, nor a test or retired recipe."
PF.SKILL_NOTE = "Skill: the skill a node needs, as the original game set it (~: its lock, CMaNGOS, and the game client's lock table)."
PF.WORDS = { node = { "node", "nodes" }, creature = { "creature", "creatures" }, water = { "water", "waters" } }
PF.SRCS = { { key = "all", label = "All" }, { key = "trainer", label = "Trainer" }, { key = "item", label = "Recipe item" },
  { key = "none", label = "Not known" } }
PF.LFROM = { trainer = "the trainer asks", item = "the recipe item asks", client = "the game client's own field" }
-- the skill colours (orange: learn; yellow; grey), darkened to read on the parchment
PF.INK = { learn = { 0.78, 0.36, 0.04 }, yellow = { 0.58, 0.48, 0.0 }, grey = { 0.42, 0.42, 0.42 } }
PF.SIDE = { H = "Horde", A = "Alliance", AH = "Both" }
PF.STANDING = { [3] = "Neutral", [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }

local function plural(n, one, many) return num(n) .. " " .. (n == 1 and one or (many or (one .. "s"))) end
local function cap(s) return s:sub(1, 1):upper() .. s:sub(2) end
local function more(n) return W().faint("and " .. num(n) .. " more") end

local function envOf()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return nil
end

function PF.variant(v)
  if type(v) ~= "string" then return "", nil end
  local base, z = v:match("^(%a*)@?(%d*)$")
  return base or "", tonumber(z)
end
local function variantOf(base, zone)
  local v = (base or "") .. (zone and ("@" .. zone) or "")
  return v ~= "" and v or nil
end

local function nameOf(id) local PD = PDx() return (PD and PD.name(id)) or ("Profession " .. tostring(id)) end
local function iconOf(id) return { key = "skill:" .. tostring(id) } end
local function iconFile(id)
  local Sk = NS.Skin
  return isTable(Sk) and isTable(Sk.SKILL_FILE) and Sk.SKILL_FILE[id] or nil
end
local function isGather(p) return p and p.src ~= nil end
local function typeWord(p) return p.kind .. ", " .. (isGather(p) and "gathering" or "crafting") end
local function words(p) return PF.WORDS[p.src or "node"] end

-- the head links' arrow (WikiPage.safe gives its plain form when the font lacks it)
PF.SEP = " \226\128\186"

---------------------------------------------------------------------------------------------------------------
-- The node marks of a zone (M1-045 fix round, notes/wiki-prof.md "On the map"). They were a layer of dots on the GAME's
-- map, "prof:182" Herbs and "prof:186" Ore, with chips in a strip above it; that drawing came off the game's map with
-- slice S10 of the one-window plan (2026-12-13). Their new home is Candle's own map (slice S13), which is not built
-- yet: until then the dots are drawn nowhere. What stays is the data for it: the layer's key a page's map hands to
-- "Show on map" (spec.layer), and each place as a mark (PF.layerMarks): x, y, the tooltip (the node's name, the skill
-- it needs, "~": the original game's lock, its places in the zone) and the link (the profession's nodes in that zone).
---------------------------------------------------------------------------------------------------------------
PF.LAYER_LABEL = { [182] = "Herbs", [186] = "Ore" }
PF.NODE_INK = { [182] = { 0.40, 0.86, 0.32 }, [186] = { 0.95, 0.62, 0.26 } }
function PF.layerOf(p) return (isTable(p) and p.node) and ("prof:" .. tostring(p.id)) or nil end
-- the note under a gathering profession's zone map: what a click does. Candle's map draws the nodes as dots
-- (slice S13, HubPicks.showLayer), with the new layout on.
function PF.mapNote(p)
  if not (isTable(p) and p.node) then return nil end
  local word = p.node == "herb" and "herb" or "ore"
  -- the dots are drawn only by the new layout's picked layer: promise them only when it is on and built
  local H, P = NS.Hub, NS.HubPicks
  local dots = false
  if isTable(H) and type(H.on) == "function" and isTable(P) and type(P.showLayer) == "function" then
    local okH, on = pcall(H.on)
    dots = okH and on == true
  end
  if dots then
    return "Click the map: Candle's map opens on this zone with every " .. word .. " node listed here as dots (at most 300; the rest are counted)."
  end
  return "Click the map: Candle's map opens on this zone. The " .. word .. " nodes listed here are not drawn on it yet."
end
-- the marks of a profession on a map: { x, y (0..1), tip, link }; one tip and one link shared by a node's places
function PF.layerMarks(id, map)
  local PD = PDx()
  local nodes = PD and PD.nodePoints(id, map) or nil
  local out = {}
  if not nodes then return out end
  local zn = PD.zoneName(map) or ("map " .. tostring(map))
  local prof = nameOf(id)
  for _, n in ipairs(nodes) do
    local count = n.count or #n.points
    local tip = { { text = n.name or "an unnamed node" },
      { text = prof .. " skill " .. (n.skill and ((n.skillMark == "~" and "~ " or "") .. n.skill) or "no data yet") },
      { text = plural(count, "place") .. " in " .. zn } }
    local link = { kind = "profession", id = id, variant = "nodes@" .. tostring(map) }
    for _, pt in ipairs(n.points) do out[#out + 1] = { x = pt[1] / 100, y = pt[2] / 100, tip = tip, link = link } end
  end
  return out
end
-- -> can a profession's nodes be read now (map layer review 2026-12-13): nodePoints answers nil with no Compendium
-- part installed (a map it knows nothing of, 0, gives {} when the part is there). Asked each time, so a part that
-- loads after Candle (a picture scene does that) still counts.
function PF.nodesReadable(pid)
  local PD = PDx()
  if not (isTable(PD) and isFn(PD.nodePoints)) then return false end
  local ok, r = pcall(PD.nodePoints, pid, 0)
  return ok and r ~= nil
end

local function itemName(id)
  local it = PDx().item(id)
  return it and it.name or ("item " .. tostring(id))
end
-- the same for a cell: an item with no name yet (one the client has no record of that the data part keeps: a craft
-- seen in WoW Forever) is "item <id>" in the "no data yet" style, never a blank
local function itemShown(id)
  local it = PDx().item(id)
  -- a name from the part's seenItem (seen in WoW Forever, the client has no record): with its mark F, as the page
  -- model marks a source
  if it and it.name then return it.name .. (it.nameMark and (" " .. it.nameMark) or "") end
  return W().noData("item " .. tostring(id))
end
PF.itemShown = itemShown
local function itemQuality(id) local it = PDx().item(id) return it and it.quality or nil end

-- "The Barrens, Durotar, Mulgore and 10 more" (zones the Compendium shows only)
local function zoneList(maps, n)
  local names = {}
  for _, z in ipairs(maps or EMPTY) do
    local m = isTable(z) and z.map or z
    local nm = PDx().zoneName(m)
    if nm then names[#names + 1] = nm end
  end
  if #names == 0 then return nil end
  n = n or 3
  local out = concat(names, ", ", 1, min(n, #names))
  if #names > n then out = out .. " " .. more(#names - n) end
  return out
end
local function firstZone(maps)
  for _, z in ipairs(maps or EMPTY) do
    local m = isTable(z) and z.map or z
    if PDx().zoneName(m) then return m end
  end
  return nil
end
local function has(maps, zone)
  for _, z in ipairs(maps or EMPTY) do if (isTable(z) and z.map or z) == zone then return true end end
  return false
end

local function chanceWord(d)
  local p = W().pct(d.chance)
  if not p then return nil end
  if d.mark == "~" then return "~ " .. p end
  return p .. (d.mark and (" " .. d.mark) or "")
end
-- "Peacebloom, Root Sample and 2 more" (with the chance and its mark where known)
local function gives(items, n)
  if not items or #items == 0 then return nil end
  n = n or 4
  local out = {}
  for i = 1, min(n, #items) do
    local d = items[i]
    local c = chanceWord(d)
    out[i] = itemName(d.item) .. (c and (" " .. c) or "")
  end
  local s = concat(out, ", ")
  if #items > n then s = s .. " " .. more(#items - n) end
  return s
end
PF.gives = gives

---------------------------------------------------------------------------------------------------------------
-- What each profession's page works out from the data (once per D, kept on it)
---------------------------------------------------------------------------------------------------------------

local function derived(D, id)
  D.derived = D.derived or {}
  local x = D.derived[id]
  if x then return x end
  x = {}
  local of = D.of[id] or EMPTY
  local R = of.recipes or EMPTY
  local made, nm, byT, byI = {}, 0, 0, 0
  for _, r in ipairs(R) do
    if r.item and not made[r.item] then made[r.item] = true nm = nm + 1 end
    if r.trainers > 0 then byT = byT + 1 end
    if r.ri then byI = byI + 1 end
  end
  x.made, x.byT, x.byI = nm, byT, byI
  -- recipes in bands of the skill at which they turn yellow (the prototype's B)
  x.bands = {}
  for _, b in ipairs({ { 0, 74 }, { 75, 149 }, { 150, 224 }, { 225, 299 }, { 300, 999 } }) do
    local row = { lo = b[1], hi = b[2], n = 0, t = 0, i = 0, first = {} }
    for _, r in ipairs(R) do
      if r.yellow and r.yellow >= b[1] and r.yellow <= b[2] then
        row.n = row.n + 1
        if r.trainers > 0 then row.t = row.t + 1 end
        if r.ri then row.i = row.i + 1 end
        if #row.first < 3 then row.first[#row.first + 1] = r.name or ("spell " .. r.spell) end
      end
    end
    if row.n > 0 then x.bands[#x.bands + 1] = row end
  end
  -- the materials most recipes use
  local M, ML = {}, {}
  for _, r in ipairs(R) do
    for _, m in ipairs(r.mats or EMPTY) do
      local o = M[m.item]
      if not o then o = { item = m.item, n = 0, total = 0 } M[m.item] = o ML[#ML + 1] = o end
      o.n, o.total = o.n + 1, o.total + (m.count or 1)
    end
  end
  table.sort(ML, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return itemName(a.item) < itemName(b.item)
  end)
  x.mats, x.matsN = {}, #ML
  for i = 1, min(10, #ML) do x.mats[i] = ML[i] end
  -- gathering: the items its sources give (how many sources, where), the zones (how many sources, which items)
  if of.sources then
    local I, IL, Z, ZL = {}, {}, {}, {}
    local lo, hi
    for _, s in ipairs(of.sources) do
      if s.skill then lo, hi = min(lo or s.skill, s.skill), max(hi or s.skill, s.skill) end
      for _, d in ipairs(s.items) do
        local o = I[d.item]
        if not o then o = { item = d.item, n = 0, z = {}, zl = {} } I[d.item] = o IL[#IL + 1] = o end
        o.n = o.n + 1
        for _, z in ipairs(s.zones) do
          if not o.z[z.map] then o.z[z.map] = 0 o.zl[#o.zl + 1] = z.map end
          o.z[z.map] = o.z[z.map] + 1
        end
      end
      for _, z in ipairs(s.zones) do
        if PDx().zoneName(z.map) then
          local o = Z[z.map]
          if not o then o = { map = z.map, n = 0, items = {}, il = {} } Z[z.map] = o ZL[#ZL + 1] = o end
          o.n = o.n + 1
          for _, d in ipairs(s.items) do
            if not o.items[d.item] then o.items[d.item] = true o.il[#o.il + 1] = { item = d.item } end
          end
        end
      end
    end
    for _, o in ipairs(IL) do table.sort(o.zl, function(a, b) if o.z[a] ~= o.z[b] then return o.z[a] > o.z[b] end return a < b end) end
    table.sort(IL, function(a, b) if a.n ~= b.n then return a.n > b.n end return itemName(a.item) < itemName(b.item) end)
    table.sort(ZL, function(a, b)
      if a.n ~= b.n then return a.n > b.n end
      return (PDx().zoneName(a.map) or "") < (PDx().zoneName(b.map) or "")
    end)
    x.items, x.zones = IL, ZL
    x.skillLo, x.skillHi = lo, hi
    -- every source, named first by name, the unnamed last by what they give (the prototype's sort)
    local F = {}
    for i, s in ipairs(of.sources) do F[i] = s end
    local function key(s) return s.name or ("\255" .. (s.items[1] and itemName(s.items[1].item) or "")) end
    table.sort(F, function(a, b)
      local ka, kb = key(a), key(b)
      if ka ~= kb then return ka < kb end
      return a.src < b.src
    end)
    x.sorted = F
  end
  D.derived[id] = x
  return x
end
PF.derived = derived

---------------------------------------------------------------------------------------------------------------
-- Columns (made once)
---------------------------------------------------------------------------------------------------------------

local function itemLink(r) return { kind = "item", id = r.item, quality = itemQuality(r.item) } end
local function placeLink(map) return map and { kind = "place", id = map } or nil end

PF.YOURS_COLUMNS = {
  { key = "name", title = "Profession", kind = "link", min = 140, flex = 1, withIcon = function(r) return iconFile(r.id) end },
  { key = "skill", title = "Skill", min = 90, flex = 0.5, value = function(r)
      if r.rank == nil then return nd() end
      return r.rank > 0 and ("skill " .. r.rank) or "not learned"
    end },
}
PF.DOOR_COLUMNS = {
  { key = "name", title = "Profession", kind = "link", min = 130, flex = 0.6, withIcon = function(r) return iconFile(r.id) end },
  { key = "line1", title = "In the database", min = 170, flex = 1 },
  { key = "line2", title = "", min = 120, flex = 0.6, drop = 1 },
  { key = "mine", title = "", min = 90, flex = 0.4, drop = 2 },
}
PF.BAND_COLUMNS = {
  { key = "at", title = "Yellow at", width = 80, value = function(r) return r.hi == 999 and (r.lo .. " and up") or (r.lo .. " to " .. r.hi) end,
    sort = function(r) return r.lo end },
  { key = "n", title = "Recipes", kind = "number", width = 62, align = "RIGHT" },
  { key = "t", title = "Trainer", kind = "number", width = 62, align = "RIGHT" },
  { key = "i", title = "Recipe item", kind = "number", width = 80, align = "RIGHT" },
  { key = "first", title = "First recipes", min = 200, flex = 1, sortable = false, value = function(r)
      local s = concat(r.first, ", ")
      if r.n > #r.first then s = s .. " " .. more(r.n - #r.first) end
      return s
    end },
}
PF.MAT_COLUMNS = {
  { key = "name", title = "Material", kind = "link", min = 170, flex = 1, value = function(r) return itemShown(r.item) end,
    sort = function(r) return itemName(r.item) end,
    withIcon = function(r) return { item = r.item } end, quality = function(r) return itemQuality(r.item) end },
  { key = "n", title = "Recipes", kind = "number", width = 62, align = "RIGHT" },
  { key = "total", title = "Needed in all", kind = "number", width = 90, align = "RIGHT" },
  { key = "sell", title = "A vendor pays", kind = "money", width = 90, align = "RIGHT",
    value = function(r) local it = PDx().item(r.item) return it and it.sell end,
    text = function(r)
      local it = PDx().item(r.item)
      if not (it and it.sell) then return nd() end
      if it.sell == 0 then return "nothing" end
      return W().money(it.sell)
    end },
}
PF.TRAINER_COLUMNS = {
  { key = "name", title = "Trainer", kind = "link", min = 150, flex = 1, value = function(r)
      local n = r.name or ("creature " .. tostring(r.npc))
      if r.title then n = n .. " " .. W().faint("<" .. r.title .. ">") end
      return n
    end, sort = function(r) return r.name end },
  { key = "where", title = "Where", kind = "link", min = 120, flex = 0.8, drop = 2,
    value = function(r) return zoneList(r.maps, 2) or nd() end, sort = function(r) return zoneList(r.maps, 1) end },
  { key = "level", title = "Level", kind = "number", width = 60, align = "RIGHT", drop = 3,
    value = function(r)
      local l = W().levels(r.minLevel, r.maxLevel)
      if l and r.infoMark then return l .. " " .. r.infoMark end      -- from the part's serviceInfo (mark F)
      return l or nd()
    end, sort = function(r) return r.minLevel end },
  { key = "side", title = "Faction", width = 64, drop = 1, value = function(r)
      -- the part's serviceInfo (fifth round) gives a side for 40 trainers the Quests part lacks (mark F); none: both
      -- sides' trainer or not known, so no data yet
      if r.infoMark then return r.side and ((PF.SIDE[r.side] or tostring(r.side)) .. " " .. r.infoMark) or nd() end
      if r.nameMark or not r.name then return nd() end      -- no record of its side (named by the Compendium part only)
      return PF.SIDE[r.side] or "hostile"
    end },
  { key = "recipes", title = "Recipes", kind = "number", width = 62, align = "RIGHT" },
  { key = "maxSkill", title = "Up to skill", kind = "number", width = 76, align = "RIGHT",
    text = function(r) return r.maxSkill and tostring(r.maxSkill) or nd() end, value = function(r) return r.maxSkill end },
}
local function trainerLink(r, key)
  if key == "where" then return placeLink(firstZone(r.maps)) end
  return { kind = "creature", id = r.npc }
end

-- what a gathering profession gathers: { item, n, zl }
local function gatherCols(W2)
  return {
    { key = "name", title = "Item", kind = "link", min = 150, flex = 0.8, value = function(r) return itemName(r.item) end,
      withIcon = function(r) return { item = r.item } end, quality = function(r) return itemQuality(r.item) end },
    { key = "n", title = cap(W2), kind = "number", width = 70, align = "RIGHT" },
    { key = "zones", title = "Found in", kind = "link", min = 180, flex = 1, sortable = false,
      value = function(r) return zoneList(r.zl, 3) or nd() end },
  }
end
local function zoneCols(W2)
  return {
    { key = "zone", title = "Zone", kind = "link", min = 140, flex = 0.7, value = function(r) return PDx().zoneName(r.map) end },
    { key = "n", title = cap(W2), kind = "number", width = 70, align = "RIGHT" },
    { key = "items", title = "Items", min = 180, flex = 1, sortable = false, value = function(r) return gives(r.il, 4) or nd() end },
  }
end
local function sourceName(s)
  if s.name then return s.name end
  if s.kind == "node" then return W().faint("unnamed node") end
  if s.kind == "water" then
    -- a fishing water is an area id: its name from the Compendium part's area(id) (fourth round), guarded; the id
    -- only while that call is missing (an old part)
    local C = part("Compendium")
    if C and isFn(C.area) then
      local ok, a = pcall(C.area, s.src)
      if ok and isTable(a) and type(a.name) == "string" and a.name ~= "" then return a.name end
    end
    return "area " .. tostring(s.src)
  end
  return "creature " .. tostring(s.src)
end
-- a gathering profession's sources in one zone: Node, Gives
local function hereCols(W1)
  return {
    { key = "name", title = cap(W1), kind = "link", min = 150, flex = 0.6, value = sourceName },
    { key = "gives", title = "Gives", kind = "link", min = 200, flex = 1, sortable = false,
      value = function(r) return gives(r.items, 4) or nd() end },
  }
end
local GATHER_COLS, ZONE_COLS, HERE_COLS = {}, {}, {}
for k, w in pairs(PF.WORDS) do
  GATHER_COLS[k], ZONE_COLS[k], HERE_COLS[k] = gatherCols(w[2]), zoneCols(w[2]), hereCols(w[1])
end

-- every source of a gathering profession (the prototype's variant 4): per kind
local function skillText(r)
  if not r.skill then return nd() end
  if r.skillMark == "~" then return "~ " .. r.skill end
  return tostring(r.skill) .. (r.skillMark and (" " .. r.skillMark) or "")
end
PF.NODE_COLUMNS = {
  { key = "name", title = "Node", kind = "link", min = 130, flex = 0.6, value = sourceName,
    sort = function(r) return r.name or "\255" end },
  { key = "skill", title = "Skill", kind = "number", width = 56, align = "RIGHT", text = skillText, value = function(r) return r.skill end },
  { key = "zones", title = "Found in", kind = "link", min = 150, flex = 0.8, drop = 2, sortable = false,
    value = function(r) return zoneList(r.zones, 2) or nd() end },
  { key = "gives", title = "Gives", kind = "link", min = 150, flex = 0.9, sortable = false, value = function(r) return gives(r.items, 4) or nd() end },
  { key = "points", title = "Places", kind = "number", width = 72, align = "RIGHT", drop = 1,
    text = function(r) return (r.points or 0) > 0 and num(r.points) or nd() end, value = function(r) return r.points end },
}
PF.CREATURE_COLUMNS = {
  { key = "name", title = "Creature", kind = "link", min = 140, flex = 0.6, value = sourceName,
    sort = function(r) return r.name or "\255" end },
  { key = "level", title = "Level", kind = "number", width = 60, align = "RIGHT",
    value = function(r) return W().levels(r.minLevel, r.maxLevel) or nd() end, sort = function(r) return r.minLevel end },
  { key = "zones", title = "Found in", kind = "link", min = 150, flex = 0.8, drop = 1, sortable = false,
    value = function(r) return zoneList(r.zones, 2) or nd() end },
  { key = "gives", title = "Gives", kind = "link", min = 150, flex = 1, sortable = false, value = function(r) return gives(r.items, 4) or nd() end },
}
PF.WATER_COLUMNS = {
  { key = "name", title = "Water", kind = "link", min = 140, flex = 0.6, value = sourceName },
  { key = "zones", title = "Found in", kind = "link", min = 130, flex = 0.6, drop = 1, sortable = false,
    value = function(r) return zoneList(r.zones, 2) or nd() end },
  { key = "gives", title = "Gives", kind = "link", min = 180, flex = 1, sortable = false, value = function(r) return gives(r.items, 4) or nd() end },
}
local SOURCE_COLS = { node = PF.NODE_COLUMNS, creature = PF.CREATURE_COLUMNS, water = PF.WATER_COLUMNS }
local function sourceLink(r, key)
  if key == "zones" then return placeLink(firstZone(r.zones)) end
  if key == "gives" then return r.items[1] and itemLink(r.items[1]) or nil end
  if r.kind == "creature" then return { kind = "creature", id = r.src } end
  if r.kind == "water" then return placeLink(firstZone(r.zones)) end
  return r.items[1] and itemLink(r.items[1]) or nil
end

---------------------------------------------------------------------------------------------------------------
-- The recipes page's columns
---------------------------------------------------------------------------------------------------------------

local function skillNum(v) return v and tostring(v) or nil end
-- the game's $ codes in an enchantment's name ("Armor +$k1"): a "?" (the prototype's: never filled in)
PF.TOKEN_NOTE = "Numbers shown as ? are not filled in yet."
function PF.untoken(t)
  if type(t) ~= "string" then return t, false end
  local out, n = t:gsub("%$[%a]*%d*", "?")
  return out, n > 0
end
local function makes(r)
  if r.item then
    -- an item with no record anywhere: "item <id>" in the no-data style (a kept craft is never shown blank)
    local s = itemShown(r.item)
    if (r.madeMax or 1) > 1 then
      s = s .. " " .. W().faint("x " .. ((r.madeMin == r.madeMax or not r.madeMin) and r.madeMax or (r.madeMin .. " to " .. r.madeMax)))
    end
    return s
  end
  if r.enchant then
    local I = part("Items")
    if I and isFn(I.enchant) then
      local ok, e = pcall(I.enchant, r.enchant)
      if ok and isTable(e) and type(e.name) == "string" and e.name ~= "" then return (PF.untoken(e.name)) end
    end
  end
  return nil
end
local function matsText(r)
  if not r.mats or #r.mats == 0 then return nil end
  local out = {}
  for i, m in ipairs(r.mats) do out[i] = (m.count or 1) .. " " .. itemShown(m.item) end
  return concat(out, ", ")
end

-- where a recipe item comes from (Crafts' sellers, the World part's drop lines, the Compendium part's quests)
local SELL_MARK = { game = "G", open = "F", ["open-old"] = "~" }
local function questName(q)
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local ok, n = pcall(M.taggedName, q, envOf())
    if ok and type(n) == "string" then return n end
  end
  return "quest " .. tostring(q)
end
local function dropCount(item)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.world) and k.raw.world.drops or nil
  local s = isTable(t) and t[item] or nil
  if type(s) ~= "string" or s == "" then return 0, nil end
  local n, at = 1, 1
  while true do
    local q = string.find(s, ",", at, true)
    if not q then break end
    n, at = n + 1, q + 1
  end
  return n, s
end
local function whereFrom(item)
  local w = {}
  local C = part("Crafts")
  local sold = C and isFn(C.sellers) and select(2, pcall(C.sellers, item)) or nil
  if isTable(sold) and #sold > 0 then
    local v = sold[1]
    local c = PDx().npc(v.npc)
    local mk = SELL_MARK[v.label]
    local s = "sold by " .. (c and c.name or ("creature " .. tostring(v.npc)))
    if mk == "~" then s = "~ " .. s elseif mk then s = s .. " " .. mk end
    if #sold > 1 then s = s .. " " .. more(#sold - 1) end
    -- a standing the recipe item asks for (the Items part's record)
    local I = part("Items")
    local rec = I and isFn(I.item) and select(2, pcall(I.item, item)) or nil
    if isTable(rec) and tonumber(rec.rep_faction) then
      local k = KDB()
      local fname = k and isFn(k.faction) and select(2, pcall(k.faction, rec.rep_faction)) or nil
      s = s .. " (" .. (PF.STANDING[tonumber(rec.rep_standing)] or "a standing") .. " with "
        .. (type(fname) == "string" and fname or ("faction " .. tostring(rec.rep_faction))) .. ")"
    end
    w[#w + 1] = s
  end
  local n = dropCount(item)
  if n > 1 then w[#w + 1] = "drops from " .. num(n) .. " sources"
  elseif n == 1 then w[#w + 1] = "drops from 1 source" end
  local CP = part("Compendium")
  local qs = CP and isFn(CP.questsOf) and select(2, pcall(CP.questsOf, "item", item)) or nil
  if isTable(qs) then
    local got = {}
    for _, q in ipairs(qs) do if q.role == "reward" or q.role == "choice" then got[#got + 1] = q.quest end end
    if #got > 0 then w[#w + 1] = "quest " .. questName(got[1]) .. (#got > 1 and (" " .. more(#got - 1)) or "") end
  end
  return #w > 0 and concat(w, "; ") or nil
end
local learnKept = setmetatable({}, { __mode = "k" })
function PF.learnText(r)
  local hit = learnKept[r]
  if hit then return hit end
  local out = {}
  if r.trainers > 0 then out[#out + 1] = "Trainer" .. DOT .. plural(r.trainers, "trainer") end
  for i, item in ipairs(r.ri or EMPTY) do
    if i > 2 then break end
    local it = PDx().item(item)
    out[#out + 1] = (it and it.name or ("recipe item " .. tostring(item))) .. DOT .. (whereFrom(item) or nd())
  end
  hit = #out > 0 and concat(out, " / ") or nd()
  learnKept[r] = hit
  return hit
end

PF.RECIPE_COLUMNS = {
  { key = "name", title = "Recipe", min = 150, flex = 0.8, value = function(r) return r.name or ("spell " .. tostring(r.spell)) end },
  { key = "learn", title = "Learn", kind = "number", width = 48, align = "RIGHT", value = function(r) return r.learnAt end,
    text = function(r) return skillNum(r.learnAt) or nd() end, colour = function() return PF.INK.learn end },
  { key = "yellow", title = "Yellow", kind = "number", width = 52, align = "RIGHT", value = function(r) return r.yellow end,
    text = function(r) return skillNum(r.yellow) or nd() end, colour = function() return PF.INK.yellow end },
  { key = "grey", title = "Grey", kind = "number", width = 46, align = "RIGHT", value = function(r) return r.grey end,
    text = function(r) return skillNum(r.grey) or nd() end, colour = function() return PF.INK.grey end },
  { key = "makes", title = "Makes", kind = "link", min = 130, flex = 0.8, value = function(r) return makes(r) or nd() end,
    quality = function(r) return r.item and itemQuality(r.item) or nil end },
  { key = "mats", title = "Materials", min = 140, flex = 0.8, drop = 2, sortable = false, value = function(r) return matsText(r) or nd() end },
  { key = "from", title = "Learned from", kind = "link", min = 170, flex = 1, drop = 1, sortable = false, value = PF.learnText },
}
local function recipeLink(r, key)
  if key == "from" and r.ri and r.ri[1] then return { kind = "item", id = r.ri[1] } end
  if r.item then return { kind = "item", id = r.item } end
  return nil
end
local function recipeTip(r)
  local lines = {}
  if r.learnFrom then lines[#lines + 1] = { text = "Learn: " .. PF.LFROM[r.learnFrom] .. ".", colour = { 0.7, 0.7, 0.7 } } end
  return lines
end

---------------------------------------------------------------------------------------------------------------
-- Blocks
---------------------------------------------------------------------------------------------------------------

local function loadingList(title, cols, extra)
  local s = { title = title, kind = "list", rows = EMPTY, columns = cols, loading = true }
  if extra then for k, v in pairs(extra) do s[k] = v end end
  return s
end
local function list(title, rows, cols, link, extra, known)
  local s = { title = title, kind = "list", rows = rows or EMPTY, columns = cols, limit = PF.LIMIT, link = link }
  if extra then for k, v in pairs(extra) do s[k] = v end end
  if known and #s.rows == 0 then s.empty = PF.NONE end
  return s
end

-- the zone tool (the prototype's: All zones / My zone; a zone picked from a row shows its name)
local function zonePicker(id, base, zone, env)
  local mine = env and tonumber(env.map) or nil
  if mine and not PDx().zoneName(mine) then mine = nil end
  local opts = { { key = "all", label = "All zones" } }
  if mine then opts[#opts + 1] = { key = "mine", label = "My zone" } end
  if zone and zone ~= mine then opts[#opts + 1] = { key = "z", label = PDx().zoneName(zone) or ("map " .. zone) } end
  local sel = (not zone and "all") or (zone == mine and "mine") or "z"
  return { name = "zone", label = "Zone", options = opts, selected = sel, onPick = function(key)
    local Wk = W()
    if key == "all" then Wk.open("profession", id, variantOf(base, nil))
    elseif key == "mine" and mine then Wk.open("profession", id, variantOf(base, mine)) end
  end }
end

local function trainerBlock(D, id, zone, picker)
  if D.missing.crafts then return list("Trainers", nil, PF.TRAINER_COLUMNS, trainerLink, { picker = picker }) end
  if not D.ready then return loadingList("Trainers", PF.TRAINER_COLUMNS, { picker = picker }) end
  local T = D.of[id].trainers
  local rows = {}
  for _, t in ipairs(T) do if not zone or has(t.maps, zone) then rows[#rows + 1] = t end end
  table.sort(rows, function(a, b)
    if a.recipes ~= b.recipes then return a.recipes > b.recipes end
    if (a.maxSkill or 0) ~= (b.maxSkill or 0) then return (a.maxSkill or 0) > (b.maxSkill or 0) end
    return (a.name or "") < (b.name or "")
  end)
  local s = list("Trainers", rows, PF.TRAINER_COLUMNS, trainerLink, { picker = picker, limit = 20 }, true)
  if #rows > 0 then
    s.note = "Showing " .. #rows .. " of " .. #T .. " trainers" .. (zone and (" in " .. (PDx().zoneName(zone) or "")) or "")
      .. ". Recipes: how many of this profession's recipes the trainer teaches. Up to skill: the highest skill any of them asks."
  elseif zone then
    s.empty = "No trainer found in " .. (PDx().zoneName(zone) or "this zone") .. "."
  end
  return s
end

local function lead(p, D)
  return nameOf(p.id) .. " is a " .. p.kind .. " " .. (isGather(p) and "gathering" or "crafting") .. " profession."
end

---------------------------------------------------------------------------------------------------------------
-- The page models
---------------------------------------------------------------------------------------------------------------

-- the counts a profession's door shows (the prototype's pfacts)
local function doorFacts(D, p)
  local of = D.of[p.id]
  local a = {}
  if D.missing.crafts and not isGather(p) then return { nd() } end
  if isGather(p) then
    local x = derived(D, p.id)
    local w = words(p)
    if of.sources then
      a[#a + 1] = plural(#of.sources, w[1], w[2]) .. " in the data"
      a[#a + 1] = plural(#(x.items or EMPTY), "item") .. " gathered"
    end
  end
  if D.missing.crafts then return #a > 0 and a or { nd() } end
  if #of.recipes > 0 or not isGather(p) then a[#a + 1] = plural(#of.recipes, "recipe") end
  a[#a + 1] = plural(#of.trainers, "trainer")
  return a
end

function PF.splash(D, env)
  local PD = PDx()
  local m = { title = "Professions", sections = {} }
  local prim, sec = 0, 0
  for _, p in ipairs(PD.PROFS) do if p.kind == "primary" then prim = prim + 1 else sec = sec + 1 end end
  m.sub = prim .. " primary professions, " .. sec .. " secondary"
  local all = 0
  if D.ready then for _, p in ipairs(PD.PROFS) do all = all + #D.of[p.id].recipes end end
  m.lead = "The professions in the database, with " .. (D.ready and num(all) or "...")
    .. " recipes and what the gathering professions pick, mine, skin and fish."
  -- Your professions: the character's own skill (Game.lua's reading; nil when the game did not say)
  local skill = env and isTable(env.skill) and env.skill or nil
  local yours = {}
  if skill then
    for _, p in ipairs(PD.PROFS) do
      local rank = tonumber(skill[p.id])
      if p.kind == "primary" and rank and rank > 0 then yours[#yours + 1] = { id = p.id, name = nameOf(p.id), rank = rank } end
    end
    for _, p in ipairs(PD.PROFS) do
      if p.kind ~= "primary" then
        local rank = tonumber(skill[p.id])
        if rank == nil and env.skillAll ~= false then rank = 0 end
        yours[#yours + 1] = { id = p.id, name = nameOf(p.id), rank = rank }
      end
    end
  end
  local profLink = function(r) return { kind = "profession", id = r.id } end
  m.sections[1] = list("Your professions", yours, PF.YOURS_COLUMNS, profLink, { limit = 12 })
  -- All professions: Crafting, Gathering, Secondary
  if not D.ready then
    m.sections[2] = loadingList("All professions", PF.DOOR_COLUMNS)
  else
    local G = { { title = "Crafting", rows = {} }, { title = "Gathering", rows = {} }, { title = "Secondary", rows = {} } }
    for _, p in ipairs(PD.PROFS) do
      local f = doorFacts(D, p)
      local rank = skill and tonumber(skill[p.id]) or nil
      local row = { id = p.id, name = nameOf(p.id), line1 = concat(f, DOT, 1, min(2, #f)),
        line2 = #f > 2 and concat(f, DOT, 3) or "", mine = (rank and rank > 0) and ("learned" .. DOT .. rank) or "" }
      local g = p.kind ~= "primary" and G[3] or (isGather(p) and G[2] or G[1])
      g.rows[#g.rows + 1] = row
    end
    for _, g in ipairs(G) do g.limit = #g.rows end
    m.sections[2] = { title = "All professions", kind = "list", columns = PF.DOOR_COLUMNS, groups = G, link = profLink,
      note = PF.COUNTS_NOTE }
  end
  return m
end

local function header(m, p, D)
  m.tag, m.icon = "Profession", iconOf(p.id)
end

function PF.page(D, id, zone, env)
  local PD = PDx()
  local p = PD.prof(id)
  if not p then
    return { title = "Not in the database", lead = "Profession " .. tostring(id) .. " is not in the database." }
  end
  local name = nameOf(id)
  local m = { title = name, tag = "Profession", icon = iconOf(id), sections = {}, notes = { PF.MARKS_NOTE } }
  local of = D.of[id]
  local tp = typeWord(p)
  local recLink = { kind = "profession", id = id, variant = "recipes" }
  local nodesLink = { kind = "profession", id = id, variant = "nodes" }
  local S = m.sections
  if not isGather(p) then
    m.sub = tp:gsub(", ", DOT) .. (D.ready and (DOT .. plural(#of.recipes, "recipe")) or "")
    m.lead = lead(p, D)
    if D.ready and not D.missing.crafts then
      local x = derived(D, id)
      m.lead = m.lead .. " The database holds " .. plural(#of.recipes, "recipe") .. " for it: " .. num(x.byT)
        .. " taught by trainers, " .. num(x.byI) .. " learned from a recipe item."
      m.facts = { { { "Type", tp }, { "Recipes", num(#of.recipes) }, { "Items made", num(x.made) }, { "Trainers", num(#of.trainers) } } }
      local band = list("Recipes, by skill", x.bands, PF.BAND_COLUMNS, function() return recLink end,
        { note = "Yellow at: the skill at which a recipe turns yellow, from the game client. The skill to learn each one is on the recipes page (a row opens it).", limit = 5 }, true)
      S[#S + 1] = band
      S[#S + 1] = list("Materials", x.mats, PF.MAT_COLUMNS, itemLink, { limit = 10, itemOf = function(r) return r.item end,
        note = #x.mats > 0 and ("The " .. #x.mats .. " of " .. x.matsN .. " materials that the most recipes use. Needed in all: one of each recipe, added up. A vendor pays: for one, from the item table.") or nil }, true)
    elseif D.missing.crafts then
      m.facts = { { { "Type", tp }, { "Recipes", nil }, { "Items made", nil }, { "Trainers", nil } } }
      S[#S + 1] = list("Recipes, by skill", nil, PF.BAND_COLUMNS)
      S[#S + 1] = list("Materials", nil, PF.MAT_COLUMNS)
    else
      m.facts = { { { "Type", tp } } }
      S[#S + 1] = loadingList("Recipes, by skill", PF.BAND_COLUMNS)
      S[#S + 1] = loadingList("Materials", PF.MAT_COLUMNS)
    end
    -- the prototype's head link on Recipes, by skill: "all recipes ›" (profs.js h2(..., 'all recipes &rsaquo;', profs:3))
    S[1].headLink = { text = "all recipes" .. PF.SEP, kind = "profession", id = id, variant = "recipes" }
    S[#S + 1] = trainerBlock(D, id, zone, zonePicker(id, "", zone, env))
    local x = D.ready and not D.missing.crafts and derived(D, id) or nil
    local rd = D.ready and not D.missing.crafts
    m.infobox = { groups = { { title = "Profession", rows = {
      { "Type", tp },
      { label = "Recipes", value = rd and num(#of.recipes) or nil, link = rd and recLink or nil },
      { "From trainers", x and num(x.byT) or nil }, { "From recipe items", x and num(x.byI) or nil },
      { "Items made", x and num(x.made) or nil }, { "Trainers", rd and num(#of.trainers) or nil },
      { "Skill line", tostring(id) } } } } }
    return m
  end
  -- a gathering profession
  local w = words(p)
  local W1, W2 = cap(w[1]), cap(w[2])
  local x = (D.ready and of.sources) and derived(D, id) or nil
  local srcMissing = D.missing.compendium
  m.sub = tp:gsub(", ", DOT) .. ((D.ready and of.sources and not srcMissing) and (DOT .. plural(#of.sources, w[1], w[2])) or "")
  m.lead = lead(p, D)
  if x and not srcMissing then
    m.lead = m.lead .. " The database holds what " .. plural(#of.sources, w[1], w[2]) .. " give, " .. plural(#x.items, "item")
      .. " in all" .. (#of.recipes > 0 and (", and " .. plural(#of.recipes, "recipe")) or "") .. "."
  end
  local line = { { "Type", tp }, { W2, (x and not srcMissing) and num(#of.sources) or nil },
    { "Items", (x and not srcMissing) and num(#x.items) or nil }, { "Trainers", (D.ready and not D.missing.crafts) and num(#of.trainers) or nil } }
  m.facts = { line }
  if D.ready and #of.recipes > 0 then
    m.facts[2] = { { label = "Recipes", value = num(#of.recipes), link = recLink } }
  end
  -- What it gathers
  if not D.ready then
    S[#S + 1] = loadingList("What it gathers", GATHER_COLS[p.src])
  else
    local rows = {}
    for i = 1, min(PF.TOP, #(x and x.items or EMPTY)) do rows[i] = x.items[i] end
    S[#S + 1] = list("What it gathers", (not srcMissing) and rows or nil, GATHER_COLS[p.src], function(r, key)
        if key == "zones" then return placeLink(r.zl[1]) end
        return itemLink(r)
      end, { limit = PF.TOP, itemOf = function(r) return r.item end,
        note = (#rows > 0) and ("The " .. #rows .. " of " .. #x.items .. " items that the most " .. w[2] .. " give.") or nil },
      not srcMissing)
  end
  -- By zone, or the zone picked: its sources and its map
  local picker = zonePicker(id, "", zone, env)
  if not D.ready then
    S[#S + 1] = loadingList(zone and (name .. " in " .. (PD.zoneName(zone) or "")) or "By zone", ZONE_COLS[p.src], { picker = picker })
  elseif zone then
    local here = {}
    for _, s in ipairs(x and x.sorted or EMPTY) do if has(s.zones, zone) then here[#here + 1] = s end end
    local zn = PD.zoneName(zone) or ("map " .. zone)
    local s = list(name .. " in " .. zn, (not srcMissing) and here or nil, HERE_COLS[p.src], sourceLink,
      { picker = picker, note = #here > PF.LIMIT and ("Showing " .. PF.LIMIT .. " of " .. #here .. ". Every one is on the every " .. w[1] .. " page.") or nil },
      not srcMissing)
    if #here == 0 and not srcMissing then s.empty = "No " .. w[1] .. " found in " .. zn .. "." end
    S[#S + 1] = s
    -- the zone's map: a click on it is "Show on map" (WikiMap.show through WikiPage.mapSlot's thumbnail); for herbs
    -- and ore it carries the profession's node layer key, which our own map acts on from slice S13
    S[#S + 1] = { kind = "map", map = { zone = zn, map = zone, label = zn .. DOT .. plural(#here, w[1], w[2]),
      layer = PF.layerOf(p) }, height = 180, note = PF.mapNote(p) or PF.MARKS_NOTE }
  else
    local rows = {}
    for i = 1, min(PF.TOP, #(x and x.zones or EMPTY)) do rows[i] = x.zones[i] end
    S[#S + 1] = list("By zone", (not srcMissing) and rows or nil, ZONE_COLS[p.src], function(r, key)
        if key == "zone" then return placeLink(r.map) end
        return { kind = "profession", id = id, variant = variantOf("", r.map) }
      end, { picker = picker, limit = PF.TOP,
        note = (#rows > 0) and ("The " .. #rows .. " of " .. #x.zones .. " zones with the most " .. w[2] .. ". A row opens its own list; the zone's name its page.") or nil },
      not srcMissing)
  end
  -- the prototype's head links on What it gathers and By zone (or the zone's list): "every node ›" (profs:4)
  for _, s in ipairs(S) do
    if s.kind == "list" then s.headLink = { text = "every " .. w[1] .. PF.SEP, kind = "profession", id = id, variant = "nodes" } end
  end
  S[#S + 1] = trainerBlock(D, id, zone, nil)
  local skillTo
  if x and x.skillLo then skillTo = "~ " .. (x.skillLo == x.skillHi and x.skillLo or (x.skillLo .. " to " .. x.skillHi)) end
  m.infobox = { groups = { { title = "Profession", rows = {
    { "Type", tp },
    { label = W2, value = (x and not srcMissing) and num(#of.sources) or nil, link = (x and not srcMissing) and nodesLink or nil },
    { "Items", (x and not srcMissing) and num(#x.items) or nil },
    { label = "Recipes", value = D.ready and num(#of.recipes) or nil, link = (D.ready and #of.recipes > 0) and recLink or nil },
    { "Trainers", (D.ready and not D.missing.crafts) and num(#of.trainers) or nil },
    { "Skill to gather", skillTo },
    { "Skill line", tostring(id) } } } } }
  return m
end

-- the recipes rows a filter keeps (kept on D per profession and filter: a repaint makes no new list)
local function filtered(D, id, from)
  local x = derived(D, id)
  x.byFrom = x.byFrom or {}
  local hit = x.byFrom[from]
  if hit then return hit end
  local out = {}
  for _, r in ipairs(D.of[id].recipes) do
    local t, i = r.trainers > 0, r.ri ~= nil
    if from == "all" or (from == "trainer" and t) or (from == "item" and i) or (from == "none" and not t and not i) then
      out[#out + 1] = r
    end
  end
  x.byFrom[from] = out
  return out
end

function PF.recipes(D, id, from)
  local PD = PDx()
  local p = PD.prof(id)
  if not p then return { title = "Not in the database", lead = "Profession " .. tostring(id) .. " is not in the database." } end
  local name = nameOf(id)
  from = from or "all"
  local m = { title = name .. " recipes", tag = "Recipes", icon = iconOf(id), sections = {}, notes = { PF.MARKS_NOTE } }
  local picker = { name = "from", label = "Learned from", options = PF.SRCS, selected = from }
  if D.missing.crafts then
    m.sub = "recipes in the database, by the skill they turn yellow"
    m.sections[1] = list(nil, nil, PF.RECIPE_COLUMNS, recipeLink, { picker = picker })
    return m
  end
  if not D.ready then
    m.sub = "recipes in the database, by the skill they turn yellow"
    m.sections[1] = loadingList(nil, PF.RECIPE_COLUMNS, { picker = picker })
    return m
  end
  local all = D.of[id].recipes
  m.sub = plural(#all, "recipe") .. " in the database, by the skill they turn yellow"
  local rows = filtered(D, id, from)
  local s = list(nil, rows, PF.RECIPE_COLUMNS, recipeLink, { picker = picker, limit = 50, tip = recipeTip,
    itemOf = function(r) return r.item end,
    expandText = function(t) return "show all " .. num(t) .. " recipes" end,
    note = "Sorted by the skill at which a recipe turns yellow. Learn: the skill the trainer asks, else the recipe item's, else the game client's own field. Yellow and grey are the game client's. Makes: the item, or for a recipe that makes none, the enchantment's name (numbers shown as ? are not filled in yet). Vendor marks: G read in the game's own window" .. DOT .. PF.MARKS_NOTE .. "." })
  if #rows == 0 then s.empty = "No recipe matches." end
  m.sections[1] = s
  return m
end

function PF.nodes(D, id, zone, env)
  local PD = PDx()
  local p = PD.prof(id)
  if not p then return { title = "Not in the database", lead = "Profession " .. tostring(id) .. " is not in the database." } end
  local name = nameOf(id)
  if not isGather(p) then
    return { title = name, tag = "Profession", icon = iconOf(id), lead = name .. " gathers nothing in the database.",
      facts = { { { label = "Its recipes", value = "Recipes", link = { kind = "profession", id = id, variant = "recipes" } } } } }
  end
  local w = words(p)
  local W1 = cap(w[1])
  local m = { title = "Every " .. w[1], tag = name, icon = iconOf(id), sections = {}, notes = { PF.MARKS_NOTE } }
  local picker = zonePicker(id, "nodes", zone, env)
  local cols = SOURCE_COLS[p.src]
  if D.missing.compendium or not D.ready then
    m.sub = w[2] .. " in the database, and what each gives"
    m.sections[1] = D.ready and list(nil, nil, cols, sourceLink, { picker = picker }) or loadingList(nil, cols, { picker = picker })
    return m
  end
  local x = derived(D, id)
  m.sub = plural(#D.of[id].sources, w[1], w[2]) .. " in the database, and what each gives"
  local rows = x.sorted
  if zone then
    rows = {}
    for _, s in ipairs(x.sorted) do if has(s.zones, zone) then rows[#rows + 1] = s end end
  end
  local zn = zone and (PD.zoneName(zone) or ("map " .. zone)) or nil
  local s = list(nil, rows, cols, sourceLink, { picker = picker, limit = 50,
    expandText = function(t) return "show all " .. num(t) .. " " .. w[2] end,
    note = (zone and ("Showing the " .. w[2] .. " in " .. zn .. ". ") or "")
      .. (p.src == "node" and "The same node list as Places. An unnamed node is one no table names; it shows what it gives. " or "")
      .. "Chances: " .. PF.MARKS_NOTE .. "." .. (p.src == "node" and (" " .. PF.SKILL_NOTE) or "") }, true)
  if zone and #rows == 0 then s.empty = "No " .. w[1] .. " found in " .. zn .. "." end
  m.sections[1] = s
  if zone then
    m.sections[2] = { kind = "map", map = { zone = zn, map = zone, label = zn .. DOT .. plural(#rows, w[1], w[2]),
      layer = PF.layerOf(p) }, height = 180, note = PF.mapNote(p) }
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The page kinds
---------------------------------------------------------------------------------------------------------------

-- the work a page waits on: WikiProfData's slices. Leaving the page cancels it (its steps stop); the facts read so far
-- stay for the next professions page, and are let go PF.LIST_KEEP seconds after the player leaves these pages.
local function workOf(D)
  local w = {}
  w.step = function()
    if w.cancelled then return false end
    local PD = PDx()
    if PD.data() ~= D then return false end        -- D was let go: a new page reads a new one
    return PD.step()
  end
  w.done = function() return w.cancelled or D.ready end
  w.cancel = function() w.cancelled = true end
  w.facts = D
  return w
end
PF.workOf = workOf

local function data()
  local PD = PDx()
  local D = PD.data()
  if not D.ready then W().wait(workOf(D)) end
  return D
end

function PF.build(id, variant, ctx)
  local base, zone = PF.variant(variant)
  id = tonumber(id)
  local D = data()
  local env = envOf()
  if base == "recipes" then
    local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
    return PF.recipes(D, id, picks.from)
  elseif base == "nodes" then
    return PF.nodes(D, id, zone, env)
  end
  return PF.page(D, id, zone, env)
end

function PF.title(id, variant)
  local base = PF.variant(variant)
  local PD = PDx()
  local p = PD and PD.prof(id)
  if not p then return nil end
  local name = nameOf(p.id)
  if base == "recipes" then return name .. " recipes" end
  if base == "nodes" and p.src then return "Every " .. PF.WORDS[p.src][1] end
  return name
end

-- the facts are let go a while after the player leaves the professions pages (WikiCreature's list rule)
local ours = { profs = true, profession = true }
local shown = false
function PF.left(now)
  local function free()
    local Wk = W()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if c and ours[c.kind] then return end
    local PD = PDx()
    if PD then PD.reset() end
  end
  if now or not isFn(NS.after) then free() else NS.after(PF.LIST_KEEP, free) end
end
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and ours[c.kind] or false
  if shown and not here then PF.left() end
  shown = here and true or false
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) or not isTable(PDx()) then return false end
  local kids = {}
  for _, p in ipairs(PDx().PROFS) do kids[#kids + 1] = { title = nameOf(p.id), kind = "profession", id = p.id } end
  Wk.register("profession", { section = "profs", title = PF.title,
    crumbs = function(id, variant)
      local base, zone = PF.variant(variant)
      if base == "" then return nil end
      return { { nameOf(tonumber(id) or 0), "profession", tonumber(id) } }
    end,
    build = function(id, variant, ctx) return PF.build(id, variant, ctx) end,
    children = kids })
  Wk.register("profs", { build = function() return PF.splash(data(), envOf()) end })
  if not PF.listening and isFn(Wk.listen) then PF.listening = true Wk.listen(onWiki) end
  return true
end
PF.register = register
register()

return PF
