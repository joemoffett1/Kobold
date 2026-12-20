-- Kobold's Candle: the picked shelf row shown on our map (slice S13 of the one-window plan, ticket M1-072,
-- 2026-12-14; notes/hub-picks.md). DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua)
-- does. The contract is notes/hub.md: ONE map layer, NS.Window.mapLayer{ key = "hubPick", ... }, drawing the places of
-- NS.Hub.selected() (the row's `at` = { zone, points = { { x, y } (0..100) } }); it hears NS.Hub.listen's "pick".
-- This is the new home of the Herbs and Ore dots, which drew on the game's map until slice S10 took them off it.
-- NOT SEEN IN GAME.
--
--   HubPicks.KEY, LEVEL, DOT, DISC        the layer's key ("hubPick"); its level over the marks' frame (-1: UNDER the
--                                         quest marks); a dot's rim and disc in pixels (the mock-up's .dot: 9 with a
--                                         1 px dark edge)
--   HubPicks.cap() -> n                   the most places drawn: Marks.CAP (300), the quest marks' own cap
--   HubPicks.of(row, zone) -> summary | nil
--       summary = { label, ink (a Skin.C key), total (places of that thing on that zone's map), drawn (at most cap()),
--                   words ("41 places" | "300 of 1,240 places" | "not on this map" | "no place known"), more (total -
--                   drawn), points = { { x, y } (0..100) } (the ones drawn, spread evenly over all), zone }
--       pure: no game call. Worked out once per row and zone (kept in a weak table), never with the hub off or for
--       a zone the window does not show (its callers are the layer's place and the shelf's paint).
--   HubPicks.summary(zone) -> HubPicks.of(NS.Hub.selected(), zone)
--   HubPicks.note(zone) -> nil | "+940 more places than the map can show"   (the shelf's model's `note`, a line
--                                         the merger adds to HubShelfData.model; HubShelf says the same in its
--                                         "Showing: ..." line without it)
--   HubPicks.showLayer(spec) -> ok, why   "Show on map" handed a page's spec.layer ("prof:182" Herbs, "prof:186" Ore):
--                                         every such node of spec.zone becomes the pick (a row of its own, kind
--                                         "layer"), so the map draws them and the shelf's line names them. The hub
--                                         off: nothing (false, "the hub is off").
--   HubPicks.register() -> ok, why        the layer registered with the window (once; done at the first pick with
--                                         the hub on, never at load: with the hub off no frame of this file exists)
--   HubPicks.build / place / hide         the layer host's callbacks
--   HubPicks.view                         what the last place drew: { zone, label, total, drawn, onMap, ms, shown }
--   HubPicks.log                          { places, hides, registered, last, heard }
--
-- Rules kept: the dots are textures on the layer's holder, which takes no mouse (Window.lua): they never take a map
-- click and the quest marks above them keep their hover and click. No tooltip: the layer host gives none cheaply
-- (People.lua's hover reads the cursor 5 times a second; not worth it here). The dots keep their size at every zoom,
-- as the marks do, and are placed again on every map paint, zoom, pan and full screen by the host. Only the zone the
-- map shows: a row's points are its own map's (the shelf's rows are this zone's; the pick is cleared on a zone change).
-- What is not in WoW Forever never gets here: the points come from the same readers the pages use (the zone page's
-- creature scan, WikiProfData.nodePoints), which leave hidden things out.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubPicks = NS.HubPicks or {}
NS.HubPicks = HubPicks

local type, pairs, ipairs, pcall, tostring, tonumber, setmetatable = type, pairs, ipairs, pcall, tostring, tonumber, setmetatable
local floor, min = math.floor, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

HubPicks.KEY = "hubPick"
HubPicks.LEVEL = -1             -- under the quest marks (theirs are +1 .. +201), and under People's towns and flights (0)
HubPicks.DOT, HubPicks.DISC = 9, 7
HubPicks.ART = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"   -- our round dot (People.lua's, Skin.lua's)
HubPicks.RIM = { 0.06, 0.05, 0.04, 0.95 }                         -- the dark edge (the mock-up's #2a0d0a, darker)
-- the kind's colour, a Skin.C key: a monster red (the mock-up's .dot), herbs green and ore orange (the colours the
-- Herbs and Ore dots had on the game's map: WikiProf's NODE_INK, the hub's own tokens), anything else blue
HubPicks.INK = { creature = "hubRed", herb = "hubGreen", ore = "hubOrange", other = "hubBlue" }
HubPicks.LAYER_WORDS = { [182] = "Every herb node", [186] = "Every ore node" }
HubPicks.LAYER_KIND = { [182] = "herb", [186] = "ore" }

-- (review of M1-097 H1, 2026-12-15) ONE place (a person: a seller, a trainer; any pick of one point) is drawn on a
-- second layer ABOVE the quest marks, as a gold ring with a dark outline round the dot, so it is found at a glance where
-- a quest giver stands on the same spot. Nothing larger: the ring is RING px (the dot inside it); the layer's holder
-- takes no mouse, so the marks under it keep their hover and click. Many places (a monster's spawns, herb nodes) stay
-- dots under the marks.
HubPicks.TOP_KEY, HubPicks.TOP_LEVEL = "hubPickTop", 210   -- over the quest marks (+1 .. +201)
HubPicks.RING, HubPicks.RING_EDGE = 18, 22
HubPicks.RING_ART = "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga"
HubPicks.view = { shown = false, drawn = 0 }
HubPicks.top = { shown = false }
HubPicks.log = { places = 0, hides = 0, registered = false, last = nil, heard = 0 }

function HubPicks.cap()
  local M = NS.Marks
  return isTable(M) and tonumber(M.CAP) or 300
end

local function hub() return isTable(NS.Hub) and NS.Hub or nil end
local function hubOn()
  local H = hub()
  if not (H and isFn(H.on)) then return false end
  local ok, on = pcall(H.on)
  return ok and on == true
end

local function num(n)
  local s = tostring(n)
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end
local function plural(n, one, many) return num(n) .. " " .. (n == 1 and one or many) end

-- the kind of a picked row: "creature" | "herb" | "ore" | "other"
local function kindOf(row)
  if row.kind == "creature" then return "creature" end
  if row.kind == "layer" then return row.inkKind or "other" end
  if row.kind == "node" then
    if row.type == "Herb" then return "herb" end
    if row.type == "Ore" then return "ore" end
  end
  return "other"
end

---------------------------------------------------------------------------------------------------------------
-- What a pick shows (pure, kept per row and zone)
---------------------------------------------------------------------------------------------------------------

local kept = setmetatable({}, { __mode = "k" })   -- row -> { zone = summary }

-- a boss row of the Bosses tab (S26): its place is the dungeon's own numbered mark (Dungeon.lua lights it), not dots
local function isBoss(row)
  return row.encounter ~= nil or (type(row.id) == "string" and row.id:match("^boss:") ~= nil)
end
local function bossNumber(row, zone)
  local Dg = NS.Dungeon
  if isTable(Dg) and isFn(Dg.bossNumbers) and row.encounter ~= nil then
    local ok, nums = pcall(Dg.bossNumbers, row.zone or zone)
    if ok and isTable(nums) and nums[row.encounter] then return nums[row.encounter] end
  end
  return tonumber(row.order)
end

-- Picks survive manual floor changes. Name the destination from the boss list,
-- independent of the floor currently in view.
local function bossDestination(row, zone)
  local Dg = NS.Dungeon
  if not (isTable(Dg) and isFn(Dg.bossList)) or row.encounter == nil then return false end
  local ok, list = pcall(Dg.bossList, row.zone or zone)
  if not (ok and isTable(list) and isTable(list.rows)) then return false end
  local enc = tonumber(row.encounter)
  for _, r in ipairs(list.rows) do
    local hit = tonumber(r.id) == enc
    if not hit and isTable(r.ids) then
      for _, e in ipairs(r.ids) do if tonumber(e) == enc then hit = true break end end
    end
    if hit and r.placed then
      if r.offMap then return r.onFallback and Dg.BOSS_ON_FALLBACK end
      return r.note and ("on " .. r.note) or "on the map"
    end
  end
  return false
end

-- zone: the zone key of the map SHOWN (nil: a map with no zone record, a continent); art: the map is a dungeon's own
-- art (no uiMapID units: nothing can be placed on it)
local function work(row, zone, art)
  local at = isTable(row.at) and row.at or nil
  local s = { label = tostring(row.name or row.label or "this"), ink = HubPicks.INK[kindOf(row)] or HubPicks.INK.other,
    total = 0, drawn = 0, more = 0, points = {}, zone = zone }
  if isBoss(row) then
    -- the dungeon marks it itself (a ring with its number): the line names that mark, with no dot of ours and no count
    -- of places; a boss the dungeon has no ring for (not placed, off the map, no data) has no place known
    local destination = bossDestination(row, zone)
    local n = destination and bossNumber(row, zone)
    s.ink, s.boss = nil, true
    s.words = n and ("mark " .. tostring(n) .. " " .. destination) or "no place known"
    return s
  end
  if not (at and isTable(at.points)) then
    s.words = "no place known"
    return s
  end
  -- a dungeon's own map (its art, no map units): the layer cannot place a point on it, whatever the zone; its floors
  -- are not looked at (review S13 SF1)
  if art and (zone == nil or at.zone == nil or at.zone == zone) then
    s.words = "not drawn on the dungeon's own map"
    return s
  end
  -- only the map of the row's own zone: a continent (no zone key) or another zone draws none of it (review S13 MF1)
  if art or type(zone) ~= "string" or at.zone ~= zone then
    s.words = "not on this map"
    return s
  end
  -- the places that can be drawn: 0..100 on both axes (the data's "place not known" (-1, -1) is not a place)
  local valid = {}
  for _, p in ipairs(at.points) do
    local x, y = isTable(p) and tonumber(p[1]), isTable(p) and tonumber(p[2])
    if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then valid[#valid + 1] = p end
  end
  local n, cap = #valid, HubPicks.cap()
  s.total = n
  if n <= cap then
    s.points, s.drawn = valid, n
  else
    -- more than the map can show: cap of them, spread evenly over all (every k-th), so the drawn ones still show
    -- where the thing is; the rest are said in words, never silently dropped
    local pts = {}
    for k = 1, cap do pts[k] = valid[floor((k - 1) * n / cap) + 1] end
    s.points, s.drawn = pts, cap
  end
  s.more = n - s.drawn
  if n == 0 then s.words = "no place known"
  elseif s.more > 0 then s.words = num(s.drawn) .. " of " .. plural(n, "place", "places")
  else s.words = plural(n, "place", "places") end
  return s
end

function HubPicks.of(row, zone, art)
  if not isTable(row) then return nil end
  local k = kept[row]
  if not k then k = {} kept[row] = k end
  local key = (type(zone) == "string" and zone or "(no zone)") .. (art and "|art" or "")
  local s = k[key]
  if not s then s = work(row, zone, art) k[key] = s end
  return s
end

-- Keep the pinned sample independent of transient preview dots and tab changes.
-- Pins already stores a bounded set of coordinates per character, one letter per subject.
function HubPicks.pinSpec(row)
  if not isTable(row) or not isTable(row.at) or isBoss(row) then return end
  local zone, id = row.at.zone, tonumber(row.id)
  local map = type(zone) == "string" and tonumber(zone:match("^m(%d+)$"))
  local kind = row.type == "Fishing" and "fish" or kindOf(row)
  if not (map and id and NS.Pins.SYMBOL[kind]) then return end
  local s = HubPicks.of(row, zone)
  if s.drawn == 0 then return end
  local spots, count = {}, min(NS.Pins.SPOTS, s.drawn)
  for i = 1, count do spots[i] = s.points[1 + floor((i - 1) * s.drawn / count)] end
  return { kind = kind, text = s.label, map = map, key = (kind == "creature" and "n:" or "o:") .. id,
    spots = spots, total = s.total }
end

function HubPicks.pinSelected()
  local H = hub()
  local spec = hubOn() and HubPicks.pinSpec(H.selected())
  if not spec then return end
  local id = NS.Pins.add(spec)
  if id then H.select(nil) end
  return id
end

function HubPicks.summary(zone, art)
  local H = hub()
  if not (H and isFn(H.selected)) then return nil end
  return HubPicks.of(H.selected(), zone, art)
end

-- the map the window shows now: its zone key (nil on a continent) and whether it is a dungeon's art; when the map is
-- not shown (another view, closed), the zone given (the state's) and no art
function HubPicks.mapNow(zone)
  local W = NS.Window
  if isTable(W) and isFn(W.layerCtx) then
    local ok, ctx = pcall(W.layerCtx)
    if ok and isTable(ctx) then return ctx.zoneKey, ctx.art and true or false end
  end
  return zone, false
end

-- what the shelf's line says: the pick as the map SHOWN gives it (review S13 MF1: the continent, a dungeon's art)
function HubPicks.lineOf(zone)
  local z, art = HubPicks.mapNow(zone)
  return HubPicks.summary(z, art)
end

function HubPicks.note(zone)
  if not hubOn() then return nil end
  local s = HubPicks.lineOf(zone)
  if not (s and s.more > 0) then return nil end
  return "+" .. num(s.more) .. " more " .. (s.more == 1 and "place" or "places") .. " than the map can show"
end

---------------------------------------------------------------------------------------------------------------
-- "Show on map" with a page's layer (a gathering profession's nodes in a zone)
---------------------------------------------------------------------------------------------------------------

function HubPicks.showLayer(spec)
  if not hubOn() then return false, "the hub is off" end
  if not (isTable(spec) and type(spec.layer) == "string") then return false, "no layer" end
  local pid = tonumber(spec.layer:match("^prof:(%d+)$"))
  if not (pid and HubPicks.LAYER_WORDS[pid]) then return false, "not a layer of ours: " .. spec.layer end
  local zone = type(spec.zone) == "string" and spec.zone or nil
  local map = tonumber(spec.map) or (zone and tonumber(zone:match("^m(%d+)$")))
  if not (zone and map) then return false, "no map" end
  local PD = NS.WikiProfData
  if not (isTable(PD) and isFn(PD.nodePoints)) then return false, "no node reader" end
  local ok, nodes = pcall(PD.nodePoints, pid, map)
  if not ok then caught("Show on map (the nodes)", nodes) return false, "the node reader raised an error" end
  if not isTable(nodes) then return false, "no data yet" end
  local pts = {}
  for _, n in ipairs(nodes) do
    for _, p in ipairs(isTable(n) and isTable(n.points) and n.points or {}) do pts[#pts + 1] = p end
  end
  local row = { kind = "layer", id = spec.layer .. "@" .. zone, layer = spec.layer, name = HubPicks.LAYER_WORDS[pid],
    inkKind = HubPicks.LAYER_KIND[pid], nodes = #nodes, at = { zone = zone, points = pts },
    link = { kind = "profession", id = pid, variant = "nodes@" .. tostring(map) } }
  local H = hub()
  if not (H and isFn(H.select)) then return false, "no hub" end
  H.select(row)
  HubPicks.log.last = "layer " .. spec.layer .. " on " .. zone .. ": " .. #pts .. " places"
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The layer
---------------------------------------------------------------------------------------------------------------

local lineFollows
local pool = {}            -- { rim, disc, ink } a dot, made on the holder as needed (at most cap())
local holderOf = nil

local function dot(holder, i)
  local d = pool[i]
  if d and holderOf == holder then return d end
  if holderOf ~= holder then pool, holderOf = {}, holder end
  if not isFn(holder.CreateTexture) then return nil end
  local okR, rim = pcall(holder.CreateTexture, holder, nil, "ARTWORK", nil, 0)
  local okD, disc = pcall(holder.CreateTexture, holder, nil, "ARTWORK", nil, 1)
  if not (okR and okD and isTable(rim) and isTable(disc)) then return nil end
  call(rim, "SetTexture", HubPicks.ART)
  call(rim, "SetSize", HubPicks.DOT, HubPicks.DOT)
  local R = HubPicks.RIM
  call(rim, "SetVertexColor", R[1], R[2], R[3], R[4])
  call(disc, "SetTexture", HubPicks.ART)
  call(disc, "SetSize", HubPicks.DISC, HubPicks.DISC)
  call(disc, "SetPoint", "CENTER", rim, "CENTER", 0, 0)       -- once: only the rim is moved after
  d = { rim = rim, disc = disc, ink = nil }
  pool[i] = d
  return d
end

local function hideFrom(i)
  for j = i, #pool do
    local d = pool[j]
    if d.shown ~= false then call(d.rim, "Hide") call(d.disc, "Hide") d.shown = false end
  end
end

local function clock()
  local f = rawget(_G, "debugprofilestop")
  if isFn(f) then local ok, v = pcall(f) if ok and type(v) == "number" then return v end end
  if isTable(os) and isFn(os.clock) then return os.clock() * 1000 end
  return nil
end

function HubPicks.build(holder) pool, holderOf = {}, holder end

function HubPicks.hide()
  HubPicks.log.hides = HubPicks.log.hides + 1
  HubPicks.view.shown = false
end

-- The shelf's line reads the map shown; the map can change without news the shelf hears (a right click up to the
-- continent, a dungeon's floor). When the map under the same pick changes, the shelf is asked to paint again, on the
-- next frame (never inside the map's own paint).
local lineAt = { sel = nil, key = nil }
function lineFollows(sel, ctx)
  local key = tostring(ctx.zoneKey) .. (ctx.art and "|art" or "")
  if sel ~= lineAt.sel then lineAt.sel, lineAt.key = sel, key return end     -- a new pick: its own news painted the shelf
  if sel == nil or key == lineAt.key then return end                          -- no pick: no line to follow the map
  lineAt.key = key
  local function ask()
    local H = hub()
    local host = H and isFn(H.host) and H.host() or nil
    if isTable(host) and isFn(host.dirty) then
      local ok, err = pcall(host.dirty, "shelf")
      if not ok then caught("the picks' line", err) end
    end
  end
  HubPicks.log.lineAsks = (HubPicks.log.lineAsks or 0) + 1
  if not (isFn(NS.after) and NS.after(0, ask)) then ask() end
end

-- -> how many dots are drawn
function HubPicks.place(holder, ctx)
  local t0 = clock()
  HubPicks.log.places = HubPicks.log.places + 1
  local v = HubPicks.view
  local s = nil
  local H = hub()
  local sel = H and isFn(H.selected) and H.selected() or nil
  if hubOn() and isTable(ctx) and isFn(ctx.toPixel) then
    s = HubPicks.summary(ctx.zoneKey, ctx.art and true or false)
    lineFollows(sel, ctx)
  end
  if not s or s.drawn == 0 then
    hideFrom(1)
    v.zone, v.label, v.total, v.drawn, v.onMap, v.shown = ctx and ctx.zoneKey, s and s.label, s and s.total or 0, 0, 0, false
    return 0
  end
  if s.drawn == 1 then
    -- one place: drawn by the layer above the marks (HubPicks.placeTop), none of it here
    hideFrom(1)
    local okP, px, py = pcall(ctx.toPixel, s.points[1][1] / 100, s.points[1][2] / 100)
    local on = (okP and type(px) == "number" and type(py) == "number") and 1 or 0
    v.zone, v.label, v.total, v.drawn, v.onMap, v.shown, v.ink, v.ring = ctx.zoneKey, s.label, s.total, 1, on, true, s.ink, true
    return 1
  end
  v.ring = false
  local C = isTable(NS.Skin) and NS.Skin.C or {}
  local ink = C[s.ink] or { 1, 0.3, 0.25 }
  local n, onMap = 0, 0
  for _, p in ipairs(s.points) do
    local ok, px, py = pcall(ctx.toPixel, p[1] / 100, p[2] / 100)
    n = n + 1
    local d = dot(holder, n)
    if not d then n = n - 1 break end
    if ok and type(px) == "number" and type(py) == "number" then
      onMap = onMap + 1
      call(d.rim, "ClearAllPoints")
      call(d.rim, "SetPoint", "CENTER", holder, "TOPLEFT", px, -py)
      if d.ink ~= s.ink then call(d.disc, "SetVertexColor", ink[1], ink[2], ink[3], 1) d.ink = s.ink end
      if d.shown ~= true then call(d.rim, "Show") call(d.disc, "Show") d.shown = true end
    elseif d.shown ~= false then
      call(d.rim, "Hide") call(d.disc, "Hide") d.shown = false     -- outside what the map shows (zoomed in)
    end
  end
  hideFrom(n + 1)
  local t1 = clock()
  v.zone, v.label, v.total, v.drawn, v.onMap, v.shown = ctx.zoneKey, s.label, s.total, n, onMap, true
  v.ms = (t0 and t1) and (t1 - t0) or nil
  v.ink = s.ink
  return n
end

-- the layer above the marks: one place's ring (the dark outline, the gold ring, the dot in it), made once on its holder
local topHolder, topParts = nil, nil
local function topMade(holder)
  if topParts and topHolder == holder then return topParts end
  topHolder, topParts = holder, nil
  if not isFn(holder.CreateTexture) then return nil end
  local function tex(sub)
    local ok, t = pcall(holder.CreateTexture, holder, nil, "OVERLAY", nil, sub)
    return ok and isTable(t) and t or nil
  end
  local edge, ring, rim, disc = tex(0), tex(1), tex(2), tex(3)
  if not (edge and ring and rim and disc) then return nil end
  local R, C = HubPicks.RIM, isTable(NS.Skin) and NS.Skin.C or {}
  local gold = C.hubGold or { 0.95, 0.75, 0.25 }
  call(edge, "SetTexture", HubPicks.RING_ART)
  call(edge, "SetSize", HubPicks.RING_EDGE, HubPicks.RING_EDGE)
  call(edge, "SetVertexColor", R[1], R[2], R[3], R[4])
  call(ring, "SetTexture", HubPicks.RING_ART)
  call(ring, "SetSize", HubPicks.RING, HubPicks.RING)
  call(ring, "SetVertexColor", gold[1], gold[2], gold[3], 1)
  call(ring, "SetPoint", "CENTER", edge, "CENTER", 0, 0)
  call(rim, "SetTexture", HubPicks.ART)
  call(rim, "SetSize", HubPicks.DOT, HubPicks.DOT)
  call(rim, "SetVertexColor", R[1], R[2], R[3], R[4])
  call(rim, "SetPoint", "CENTER", edge, "CENTER", 0, 0)
  call(disc, "SetTexture", HubPicks.ART)
  call(disc, "SetSize", HubPicks.DISC, HubPicks.DISC)
  call(disc, "SetPoint", "CENTER", edge, "CENTER", 0, 0)
  topParts = { edge = edge, ring = ring, rim = rim, disc = disc, all = { edge, ring, rim, disc } }
  return topParts
end
local function topShow(on)
  if not topParts then return end
  for _, t in ipairs(topParts.all) do call(t, on and "Show" or "Hide") end
  HubPicks.top.shown = on
end

function HubPicks.buildTop(holder) topHolder, topParts = holder, nil end
function HubPicks.hideTop() HubPicks.top.shown = false end
-- -> 1 when the ring is drawn, else 0
function HubPicks.placeTop(holder, ctx)
  local T = HubPicks.top
  local s = nil
  if hubOn() and isTable(ctx) and isFn(ctx.toPixel) then s = HubPicks.summary(ctx.zoneKey, ctx.art and true or false) end
  if not (s and s.drawn == 1) then topShow(false) T.x, T.y = nil, nil return 0 end
  local p = topMade(holder)
  if not p then return 0 end
  local ok, px, py = pcall(ctx.toPixel, s.points[1][1] / 100, s.points[1][2] / 100)
  if not (ok and type(px) == "number" and type(py) == "number") then topShow(false) T.x, T.y = nil, nil return 0 end
  local C = isTable(NS.Skin) and NS.Skin.C or {}
  local ink = C[s.ink] or { 1, 0.3, 0.25 }
  call(p.edge, "ClearAllPoints")
  call(p.edge, "SetPoint", "CENTER", holder, "TOPLEFT", px, -py)
  call(p.disc, "SetVertexColor", ink[1], ink[2], ink[3], 1)
  topShow(true)
  T.x, T.y, T.label, T.size = px, py, s.label, HubPicks.RING_EDGE
  return 1
end
function HubPicks.topParts() return topParts end

-- (tests) the dot textures made so far
function HubPicks.dots() return pool end

local registered = false
-- (review S13 SF4) the window's close path clears the pick, one owner for every kind (Window.lua, review of S25 SF2):
-- nothing of ours listens to the close
function HubPicks.register()
  if registered then return true end
  local W = NS.Window
  if not (isTable(W) and isFn(W.mapLayer)) then return false, "no NS.Window.mapLayer" end
  local ok, res, why = pcall(W.mapLayer, { key = HubPicks.KEY, level = HubPicks.LEVEL, build = HubPicks.build,
    place = HubPicks.place, hide = HubPicks.hide })
  if not (ok and res) then
    if not ok then caught("the picks' map layer", res) end
    return false, ok and why or "raised"
  end
  local okT, resT = pcall(W.mapLayer, { key = HubPicks.TOP_KEY, level = HubPicks.TOP_LEVEL, build = HubPicks.buildTop,
    place = HubPicks.placeTop, hide = HubPicks.hideTop })
  if not (okT and resT) and not okT then caught("the picks' ring layer", resT) end
  registered = true
  HubPicks.log.registered = true
  return true
end
function HubPicks.registered() return registered end

-- the hub's "pick" news: the layer placed again (coalesced by the host: one placing on the next frame). With the hub
-- off nothing happens; the first pick with the hub on registers the layer.
function HubPicks.heard(why)
  if why ~= "pick" or not hubOn() then return end
  HubPicks.log.heard = HubPicks.log.heard + 1
  local H = hub()
  local sel = H and isFn(H.selected) and H.selected() or nil
  if not registered then
    if sel == nil then return end
    if not HubPicks.register() then return end
  end
  local W = NS.Window
  if isTable(W) and isFn(W.layerDirty) then pcall(W.layerDirty, HubPicks.KEY) pcall(W.layerDirty, HubPicks.TOP_KEY) end
end

-- at load: a listener only (a function stored in Hub.lua's list); no frame, no layer, nothing ticking
if isTable(NS.Hub) and isFn(NS.Hub.listen) then
  NS.Hub.listen(function(why) HubPicks.heard(why) end)
end
