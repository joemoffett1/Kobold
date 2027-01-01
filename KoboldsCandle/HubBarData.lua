-- Kobold's Candle: the hub's top bar, its model (slice S02 of the one-window plan, 2026-12-13; notes/hub-bar.md).
-- LOGIC ONLY: no game call, no frame. The contract is in notes/hub.md, "The top bar's model". NOT SEEN IN GAME.
--
--   HubBarData.model(host) -> { where = "hub" | "page" | "view", canBack, canForward,
--                               crumbs = { { text, zone = key, map = id, menu, open, current } on the hub,
--                                          { text, link = { kind, id, variant }, open, current } on a page },
--                               about = { label, link } (on the hub only), map = { label } (on a page or a view),
--                               hint, box = "wide" | "wiki" | "small" }
--   HubBarData.trail(zoneKey [, env [, host]]) -> the hub's crumbs for a zone: World > continent > zone
--   HubBarData.menu(crumb [, host [, env [, into]]]) -> the crumb's list (S12; its lines' shapes below)
--   HubBarData.mark(list, here [, env]), .narrow(list, typed), .first(list), .count(key), .forget()
--                              the gold line, the narrowing box, Enter, done / total
--
-- What a crumb does (the drawing reads `open`; the last crumb, where you are, is never open):
--   on the hub   OUR map at that level when our map can show it (`zone`: the host's answer, see mapCan; a press
--                calls host.openZone), else that place's Compendium page (`link`: Kalimdor, map 1414, has no map of
--                ours but has its atlas page, place 1414; a press calls Hub.go), else plain text.
--   on a page    Wiki.breadcrumb() as it is: an earlier step with a page kind is a link (Hub.go), the rest text.
--   on a view    (All quests, At my level, Search) one crumb, the view's own name.
-- The coordinator's call of the S02 fix round (2026-12-13; it goes to the owner as a question): no dead crumb where a
-- page exists. notes/hub-bar.md has the counts.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubBarData = NS.HubBarData or {}
NS.HubBarData = HubBarData

local type, ipairs, pcall, tostring, tonumber = type, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function str(x) return type(x) == "string" and x ~= "" end

HubBarData.HINT = "Search for anything: a creature, an item, a quest, a place"
HubBarData.PAGE_HINT = "Search"          -- short prompt for the wiki and compact views
HubBarData.WORLD = "World"
HubBarData.WORLD_MAP = 947               -- the map of the whole world (Azeroth), as WikiPlaceData's WORLD names it
HubBarData.ABOUT = "About this zone"
HubBarData.MAP = "Map"
HubBarData.NO_ZONE = "No zone"
-- the window's views that are neither the map nor a page, by their key (their own titles: TableView, LevelView,
-- SearchView); a view not named here shows its key
HubBarData.VIEW_TITLE = { all = "Quest index", level = "At my level", search = "Search" }

---------------------------------------------------------------------------------------------------------------
-- Readers (each answers nil when the file it asks is not loaded)
---------------------------------------------------------------------------------------------------------------

local function try(fn, ...)
  if not isFn(fn) then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  return nil
end

local function zoneRec(key, env)
  local D = NS.DB
  if not (str(key) and isTable(D)) then return nil end
  local z = try(D.zone, key, isTable(env) and env.side or nil)
  return isTable(z) and z or nil
end

-- the zone's name as the window's own crumb writes it: the client's name (Names.zone), else the data's
local function zoneName(key, env)
  local N = NS.Names
  if isTable(N) then
    local v = try(N.zone, key)
    if str(v) then return v end
  end
  local M = NS.Model
  if isTable(M) then
    local v = try(M.zoneName, key, env)
    if str(v) and v ~= key then return v end
  end
  local z = zoneRec(key, env)
  if z and str(z.name) then return z.name end
  return tostring(key)
end
HubBarData.zoneName = zoneName

local function PD() local P = NS.WikiPlaceData return isTable(P) and P or nil end

-- the continent's map number (1415, 1414) of a zone key, or nil (a zone on neither, or no data). A dungeon, raid or
-- battleground whose own map is on no continent takes the continent of the zone its entrance stands in (Ragefire
-- Chasm: its entrance is on Orgrimmar's map, so Kalimdor).
-- (S12 fix round) A zone takes its continent first from the client's map parent (env.mapInfo), as the old zone list
-- did (Model.zoneList): Darkspear Islands is under Kalimdor there; WikiPlaceData's answer is the fall back.
local function continentOf(key, z, env)
  local P = PD()
  local CN = P and isTable(P.CONT_NAME) and P.CONT_NAME or nil
  if z and type(z.map) == "number" and CN and CN[z.map] then return z.map end
  if z and z.kind == "zone" and type(z.map) == "number" and CN and isTable(env) and isFn(env.mapInfo) then
    local info = try(env.mapInfo, z.map)
    local par = isTable(info) and tonumber(info.parent) or nil
    if par and CN[par] then return par end
  end
  local c = P and try(P.continentOf, key) or nil
  if c == nil and P and z and isTable(z.entrance) and tonumber(z.entrance.map) then
    c = try(P.continentOf, "m" .. tostring(tonumber(z.entrance.map)))
  end
  return tonumber(c)
end

-- Can OUR map show this key? The host's own answer when it gives one (host.canOpenZone), else the very test the
-- window's openZone makes before it shows a map (Window.lua: zoneRec = NS.Panel.zoneRec, a zone record of the data).
local function mapCan(key, host, env)
  if not str(key) then return false end
  if isTable(host) and isFn(host.canOpenZone) then return try(host.canOpenZone, key) == true end
  local P = NS.Panel
  if isTable(P) and isFn(P.zoneRec) then return isTable(try(P.zoneRec, key, env)) end
  return zoneRec(key, env) ~= nil
end
HubBarData.mapCan = mapCan

-- The place page of a map number, when the Compendium has one: the atlas for the world and the two continents
-- (WikiPlaceData.WORLD), else a map WikiPlaceData knows (keyOf), not hidden. -> { kind = "place", id } or nil
local function placeLink(mapId)
  mapId = tonumber(mapId)
  local P, Wk = PD(), NS.Wiki
  if not (mapId and P and isTable(Wk)) then return nil end
  if isFn(Wk.registered) and not try(Wk.registered, "place") then return nil end
  local known = isTable(P.WORLD) and P.WORLD[mapId] == true
  if not known then
    local k = try(P.keyOf, mapId)
    known = str(k) and not try(P.hidden, k)
  end
  if not known then return nil end
  return { kind = "place", id = mapId }
end
HubBarData.placeLink = placeLink

-- the page id of a zone (its map number, else its key: WikiPlaceData's one rule)
local function placeId(key, z)
  local P = PD()
  local id = P and try(P.idOf, key) or nil
  if id ~= nil then return id end
  if z and type(z.map) == "number" then return z.map end
  return key
end

local function hostCall(host, name)
  if not isTable(host) then return nil end
  return try(host[name])
end

local function envOf(host)
  local e = hostCall(host, "env")
  return isTable(e) and e or nil
end

local function stateOf(host)
  if isTable(host) and isTable(host.state) then return host.state end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- The hub's trail: World > continent > zone
---------------------------------------------------------------------------------------------------------------

-- one map step: OUR map at that level when the map can show it (`zone`, host.openZone), else that place's page
-- (`link`, Hub.go: Kalimdor, map 1414, has no map of ours but has its atlas page), else plain text
local function step(text, mapId, key, menu, env, host)
  local c = { text = text, map = mapId, menu = menu, key = key }
  if mapCan(key, host, env) then
    c.zone = key
  else
    c.link = placeLink(mapId)
  end
  c.open = c.zone ~= nil or c.link ~= nil
  return c
end

function HubBarData.trail(key, env, host)
  local out = {}
  local W = HubBarData.WORLD_MAP
  local world = step(HubBarData.WORLD, W, "m" .. W, "world", env, host)
  world.level = "world"
  out[1] = world
  local z = zoneRec(key, env)
  if not str(key) then
    out[2] = { text = HubBarData.NO_ZONE, menu = "zones", level = "zone" }
  elseif key == "m" .. W or (z and z.map == W) then
    -- the world map itself: one crumb
  else
    local c = continentOf(key, z, env)
    if c and (z and z.map == c) then
      -- a continent's own map: World > continent
      out[2] = step(zoneName(key, env), c, key, "continents", env, host)
      out[2].level, out[2].cont = "continent", c
    else
      if c then
        local P = PD()
        local ck = "m" .. c
        local cname = zoneRec(ck, env) and zoneName(ck, env) or (P and isTable(P.CONT_NAME) and P.CONT_NAME[c]) or ("map " .. c)
        local cc = step(cname, c, ck, "continents", env, host)
        cc.level, cc.cont = "continent", c
        out[#out + 1] = cc
      end
      local zc = step(zoneName(key, env), z and z.map or nil, key, "zones", env, host)
      zc.level, zc.cont = "zone", c
      out[#out + 1] = zc
    end
  end
  -- (S12) every crumb knows where the window is: its list's current line is gold
  for _, c in ipairs(out) do c.here = str(key) and key or nil end
  local last = out[#out]
  last.current, last.open = true, false
  return out
end

---------------------------------------------------------------------------------------------------------------
-- A page's trail: Wiki.breadcrumb() as it is, in the crumb's shape
---------------------------------------------------------------------------------------------------------------

-- (S12) A page's crumb that names a place gets the hub's list at its level (the spec's part 6: "an arrow lists the
-- others at that level only where the section gives a list"): the world's atlas (947), a continent (1415, 1414), a
-- zone, a dungeon or raid. A crumb that is no place (a section, a creature) gets no arrow. -> the crumb, changed
local function placeLevel(cr, kind, id, env)
  if kind == "dungeon" and str(id) and zoneRec(id, env) then
    cr.level, cr.menu, cr.key, cr.cont = "zone", "zones", id, continentOf(id, zoneRec(id, env), env)
    return cr
  end
  if kind ~= "place" or id == nil then return cr end
  local n = tonumber(id)
  local P = PD()
  if n == HubBarData.WORLD_MAP then
    cr.level, cr.menu = "world", "world"
  elseif n and P and isTable(P.CONT_NAME) and P.CONT_NAME[n] then
    cr.level, cr.menu, cr.cont = "continent", "continents", n
  else
    local key = P and try(P.keyOf, id) or nil
    local z = str(key) and zoneRec(key, env) or nil
    if z and z.kind ~= "category" then cr.level, cr.menu, cr.key, cr.cont = "zone", "zones", key, continentOf(key, z, env) end
  end
  return cr
end

local function pageTrail(env)
  local Wk = NS.Wiki
  local list = isTable(Wk) and try(Wk.breadcrumb) or nil
  local out = {}
  for _, c in ipairs(isTable(list) and list or {}) do
    if isTable(c) and c.text ~= nil then
      local cr = { text = tostring(c.text), current = c.current == true, page = true }
      if not cr.current and str(c.kind) then cr.link = { kind = c.kind, id = c.id, variant = c.variant, tab = c.tab } end
      cr.open = cr.link ~= nil
      if not cr.current then placeLevel(cr, c.kind, c.id, env) end
      out[#out + 1] = cr
    end
  end
  if #out == 0 then out[1] = { text = Wk and str(Wk.TITLE) and Wk.TITLE or "Compendium", current = true, open = false, page = true } end
  local last = out[#out]
  last.current, last.open, last.link = true, false, nil
  -- where the page is, when it is a place: the current page's own crumb gets its list, and every list's gold line
  local e = isTable(Wk) and try(Wk.current) or nil
  if isTable(e) then placeLevel(last, e.kind, e.id, env) end
  local here = last.key
  for _, c in ipairs(out) do c.here = here end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------

function HubBarData.model(host)
  local Hub = NS.Hub
  local has = isTable(Hub)
  local m = {
    where = has and try(Hub.where) or "hub",
    canBack = has and try(Hub.canBack) == true or false,
    canForward = has and try(Hub.canForward) == true or false,
    crumbs = {},
    hint = HubBarData.HINT,
    box = "wide",
  }
  if m.where ~= "hub" and m.where ~= "page" and m.where ~= "view" then m.where = "hub" end
  if m.where == "page" then
    m.crumbs = pageTrail(envOf(host))
    if has and try(Hub.liveMap, host) then m.map = { label = HubBarData.MAP } end
    m.hint, m.box = HubBarData.PAGE_HINT, "wiki"
  elseif m.where == "view" then
    local key = hostCall(host, "view")
    local st = stateOf(host)
    if not str(key) and st and str(st.view) then key = st.view end
    local title = HubBarData.VIEW_TITLE[key] or (str(key) and key) or "View"
    m.crumbs = { { text = title, current = true, open = false } }
    if has and try(Hub.liveMap, host) then m.map = { label = HubBarData.MAP } end
    m.hint, m.box = HubBarData.PAGE_HINT, "small"
  else
    local env = envOf(host)
    local st = stateOf(host)
    local key = st and st.zone or nil
    m.crumbs = HubBarData.trail(key, env, host)
    m.battleground = hostCall(host, "battleground")
    local z = zoneRec(key, env)
    -- a quest category ("Fishing", "Epic": kind "category") is no place: it has no "About this zone"
    if z and z.kind ~= "category" then
      m.about = { label = HubBarData.ABOUT, link = { kind = "place", id = placeId(key, z) } }
    end
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- (S12) A crumb's list: what its small arrow drops (hub-a-spec.md part 4; the plan's S12; the spec's open point 4)
---------------------------------------------------------------------------------------------------------------
-- HubBarData.menu(crumb [, host [, env [, into]]]) -> list, each line one of
--   { head = true, text [, top = true] }       a heading: top = a continent's (World's list), else a kind's
--   { text, key, kind, zone = key | link = { kind, id }, cur }
--                                              a place: `zone` our map shows it (host.openZone), else `link` its
--                                              Compendium page (Hub.go)
--   { text, kind = "continent", cont, swap = map | "elsewhere", cur }
--                                              a continent: picked, the same list swaps in place to its places
--   { text, back = true }                      "‹ Continents" on top of a swapped list: the continents again
--   { text, about = true, link }               "About Kalimdor", a quiet last line: the continent's own page
-- What each arrow lists (the coordinator's ruling of the S12 fix round, 2026-12-14: SIBLINGS, as the spec's part 4
-- and the plan say; every place our map can show is at most two presses away):
--   a zone ("zones")             the places of its continent: zones, then dungeons, raids, battlegrounds, each under
--                                its heading, the zone gold; a place on no continent: "Elsewhere"'s places
--   a continent ("continents")   the continents and "Elsewhere", the current one gold; one picked swaps the list to its
--                                places (into = its map number, or "elsewhere"); the continent's page is its crumb's
--                                name and the swapped list's "About ..." line
--   World ("world")              everything: each continent a heading with its places under it (each kind a heading
--                                of its own), then "Elsewhere"; the narrowing box finds any place from anywhere
-- On the hub a place shows our map; on a page (crumb.page) it opens that place's page, so a page stays a page.
-- Only what is known to be in Forever: a dungeon or raid goes through the dungeon pages' own rule
-- (WikiDungeon.hiddenPlace: without the Compendium part only the three raids known open; with it, its hidden list),
-- else Model.placeHidden; a battleground through the PvP pages' own (WikiPlace.hiddenPlaceNames: the names the
-- Compendium part leaves out); nothing the data marks "unconfirmed". Quest categories ("Fishing", "Warrior") are no
-- place and are in no list. Names are the client's (Names.zone, through zoneName).
HubBarData.HEADS = { zone = "Zones", dungeon = "Dungeons", raid = "Raids", battleground = "Battlegrounds",
  continent = "Continents", elsewhere = "Elsewhere", back = "\226\128\185 Continents" }
HubBarData.ABOUT_CONT = "About %s"
HubBarData.KIND_ORDER = { "zone", "dungeon", "raid", "battleground" }
HubBarData.NONE = "No place called \"%s\""
HubBarData.FIND_HINT = "Type to narrow the list"

local function hiddenPlace(key, z)
  if isTable(z) and z.kind == "battleground" then        -- the PvP pages' rule: a name the Compendium leaves out
    local WPl = NS.WikiPlace
    local names = isTable(WPl) and try(WPl.hiddenPlaceNames) or nil
    return isTable(names) and str(z.name) and names[z.name] == true or false
  end
  local G = NS.WikiDungeon
  if isTable(G) and isFn(G.hiddenPlace) then
    local ok, h = pcall(G.hiddenPlace, key)
    if ok then return h == true end
  end
  local M = NS.Model
  if isTable(M) and isFn(M.placeHidden) then return try(M.placeHidden, key, z) == true end
  return false
end
HubBarData.hiddenPlace = hiddenPlace

-- the page a place opens: a dungeon or raid its dungeon page (when the Compendium has that kind), else its place page
local function pageOf(key, z)
  local Wk = NS.Wiki
  if (z.kind == "dungeon" or z.kind == "raid") and isTable(Wk) and isFn(Wk.registered) and try(Wk.registered, "dungeon") then
    return { kind = "dungeon", id = key }
  end
  if type(z.map) == "number" then return placeLink(z.map) end
  if isTable(Wk) and isFn(Wk.registered) and try(Wk.registered, "place") and not hiddenPlace(key, z) then
    return { kind = "place", id = placeId(key, z) }
  end
  return nil
end

-- one place's line, or nil when it cannot be opened either way
local function placeLine(key, z, onPage, env, host)
  local l = { text = zoneName(key, env), key = key, kind = z.kind }
  if not onPage and mapCan(key, host, env) then l.zone = key
  else l.link = pageOf(key, z) end
  if not (l.zone or l.link) then return nil end
  return l
end

-- the places the lists hold, read once (the zone records do not change while the game runs): by continent map number,
-- and those on none ("elsewhere"); each { key, z }. Kept per side (a name may differ by faction in the data) and by
-- whether the client's map parents were there to ask.
local placesKept = {}
local function places(env)
  local side = isTable(env) and env.side or false
  local tag = tostring(side or "none") .. ((isTable(env) and isFn(env.mapInfo)) and "|maps" or "")
  local hit = placesKept[tag]
  if hit then return hit end
  local D = NS.DB
  local keys = (isTable(D) and try(D.zones)) or {}
  local P = PD()
  local by, elsewhere = {}, {}
  for _, key in ipairs(isTable(keys) and keys or {}) do
    local z = zoneRec(key, env)
    local kind = z and z.kind
    local isPlace = kind == "zone" or kind == "dungeon" or kind == "raid" or kind == "battleground"
    local atlas = z and type(z.map) == "number" and P and isTable(P.WORLD) and P.WORLD[z.map]
    if isPlace and not atlas and not (z.group == "unconfirmed") and not hiddenPlace(key, z) then
      local c = continentOf(key, z, env)
      local into = c and (by[c] or {}) or elsewhere
      if c then by[c] = into end
      into[#into + 1] = { key = key, z = z }
    end
  end
  hit = { by = by, elsewhere = elsewhere }
  placesKept[tag] = hit
  return hit
end
-- forget what was read (tests: a data part loaded later changes what is hidden)
function HubBarData.forget() placesKept = {} end

-- a group of places as lines: headed by kind (zones, dungeons, raids, battlegrounds), each by name
local function linesOf(group, onPage, env, host, out)
  local byKind = {}
  for _, p in ipairs(group) do
    local l = placeLine(p.key, p.z, onPage, env, host)
    if l then
      local k = p.z.kind
      byKind[k] = byKind[k] or {}
      byKind[k][#byKind[k] + 1] = l
    end
  end
  for _, k in ipairs(HubBarData.KIND_ORDER) do
    local ls = byKind[k]
    if ls and #ls > 0 then
      table.sort(ls, function(a, b) return a.text < b.text end)
      out[#out + 1] = { head = true, text = HubBarData.HEADS[k] }
      for _, l in ipairs(ls) do out[#out + 1] = l end
    end
  end
  return out
end

local function continentList()
  local P = PD()
  return P and isTable(P.CONTINENTS) and P.CONTINENTS or { { map = 1415, name = "Eastern Kingdoms" }, { map = 1414, name = "Kalimdor" } }
end

local function contName(map, env)
  local key = "m" .. tostring(map)
  if zoneRec(key, env) then return zoneName(key, env) end
  for _, c in ipairs(continentList()) do if c.map == map then return c.name end end
  local P = PD()
  return (P and isTable(P.CONT_NAME) and P.CONT_NAME[map]) or ("map " .. tostring(map))
end

-- where the window is, as a continent: its map number, "elsewhere" for a place on none, nil for none
local function hereContinent(here, env)
  if not str(here) then return nil end
  local z = zoneRec(here, env)
  if not z then return nil end
  return continentOf(here, z, env) or "elsewhere"
end

-- the gold line: the place shown (or, for a continent's line, the continent it is on). The bar calls it again when
-- the map follows the character while a list is open (the list stays; only its gold line moves).
function HubBarData.mark(list, here, env)
  local hc = hereContinent(here, env)
  for _, l in ipairs(isTable(list) and list or {}) do
    if l.head or l.back or l.about then l.cur = nil
    elseif l.swap ~= nil then l.cur = hc ~= nil and l.swap == hc
    else l.cur = str(here) and l.key == here or false end
  end
  return list
end

function HubBarData.menu(crumb, host, env, into)
  if not (isTable(crumb) and str(crumb.menu)) then return {} end
  env = env or envOf(host)
  local onPage = crumb.page == true
  local here = crumb.here
  local all = places(env)
  local out = {}
  local level = crumb.level
  if level == nil then                                     -- a crumb made before S12 (a test's own): by its menu word
    level = (crumb.menu == "world" and "world") or (crumb.menu == "continents" and "continent") or "zone"
  end
  local cont = crumb.cont
  if level == "zone" and cont == nil and str(crumb.key) then
    local z = zoneRec(crumb.key, env)
    cont = z and continentOf(crumb.key, z, env) or nil
  end
  if into ~= nil then
    -- a continent picked in the continents' list: its places, "‹ Continents" on top, "About ..." last
    out[1] = { back = true, text = HubBarData.HEADS.back }
    local group = (into == "elsewhere") and all.elsewhere or all.by[tonumber(into) or 0] or {}
    linesOf(group, onPage, env, host, out)
    local link = into ~= "elsewhere" and placeLink(into) or nil
    if link then
      out[#out + 1] = { about = true, text = HubBarData.ABOUT_CONT:format(contName(tonumber(into), env)), link = link }
    end
  elseif level == "world" or (level == "zone" and not str(crumb.key) and not str(here)) then
    for _, c in ipairs(continentList()) do
      local group = all.by[c.map]
      if group and #group > 0 then
        out[#out + 1] = { head = true, top = true, text = contName(c.map, env) }
        linesOf(group, onPage, env, host, out)
      end
    end
    if #all.elsewhere > 0 then
      out[#out + 1] = { head = true, top = true, text = HubBarData.HEADS.elsewhere }
      linesOf(all.elsewhere, onPage, env, host, out)
    end
  elseif level == "continent" then
    for _, c in ipairs(continentList()) do
      if all.by[c.map] and #all.by[c.map] > 0 then
        out[#out + 1] = { text = contName(c.map, env), key = "m" .. c.map, kind = "continent", cont = c.map, swap = c.map }
      end
    end
    if #all.elsewhere > 0 then
      out[#out + 1] = { text = HubBarData.HEADS.elsewhere, kind = "continent", swap = "elsewhere" }
    end
  elseif cont then
    linesOf(all.by[cont] or {}, onPage, env, host, out)
  else
    linesOf(all.elsewhere, onPage, env, host, out)
  end
  return HubBarData.mark(out, here, env)
end

-- folded for matching: the client's own folding (Names.fold, LANG) when there, else lower case
local function fold(s)
  s = tostring(s or "")
  local N = NS.Names
  if isTable(N) and isFn(N.fold) then
    local v = try(N.fold, s)
    if type(v) == "string" then return v end
  end
  return s:lower()
end
HubBarData.fold = fold

-- the list narrowed by what is typed: the places whose name holds it, each heading kept only above one that matches
-- (a continent's heading and its kind's both); "‹ Continents" stays on top of a swapped list
function HubBarData.narrow(list, typed)
  typed = tostring(typed or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if typed == "" then return list end
  local want = fold(typed)
  local out, top, head = {}, nil, nil
  for _, l in ipairs(isTable(list) and list or {}) do
    if l.back then out[#out + 1] = l
    elseif l.head and l.top then top, head = l, nil
    elseif l.head then head = l
    elseif fold(l.text):find(want, 1, true) then
      if top then out[#out + 1] = top top = nil end
      if head then out[#out + 1] = head head = nil end
      out[#out + 1] = l
    end
  end
  if #out == 1 and out[1].back then return {} end
  return out
end

-- the first place of a list that can be picked (Enter in the narrowing box): a place or a continent, never a heading,
-- "‹ Continents" or "About ..."; or nil
function HubBarData.first(list)
  for _, l in ipairs(isTable(list) and list or {}) do
    if not (l.head or l.back or l.about) and (l.zone or l.link or l.swap ~= nil) then return l end
  end
  return nil
end

-- done / total for a place's line: the old zone list's figure (NS.Counts.zone, which counts in bounded slices of its
-- own and keeps what it counted); nil while counting, for a place with no quest, or without Counts
function HubBarData.count(key)
  local Cn = NS.Counts
  if not (str(key) and isTable(Cn) and isFn(Cn.zone)) then return nil end
  local c = try(Cn.zone, key)
  if isTable(c) and type(c.text) == "string" and (tonumber(c.total) or 0) > 0 then return c.text end
  return nil
end
