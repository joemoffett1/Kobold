-- Kobold's Candle: the map widget (PLAN.md M5, 2.6, contract in 5b "Map").
--
--   (opts.onMiss = fn(): a left click on the map that hit no zone of it; the window clears its marker filter)
--   local map = NS.Map.create(parent, { onZone = fn(zoneKey [, battlegroundParent]), onGiver = fn(giverKey, hubKey),
--                                       onLeaveZone = fn(map) before a new map replaces the zone and resets its zoom,
--                                       onPlace = fn(name or nil) for the footer while hovering a zone,
--                                       countText = fn(zoneKey) -> text | nil })
--   map.frame                      the widget's frame (the page anchors it)
--   map:Layout(w, h)               any size from 240 x 160; the map keeps its shape inside it, centred
--   map:Show(zoneKey | uiMapID | nil)   nil = the world; "d<areaId>" / "s<n>" (no map) show an empty state
--   map:Show(art) / map:ShowArt(art)    an ART MAP (2026-11-20): a picture made of 12 tiles given by path or number,
--                                  art = { art = key, name, tiles = { 12 }, w = 1002, h = 668, zoneKey, floor, floors,
--                                  note }; drawn by the same paint as a zone map (zoom, pan, hit rect, layers'
--                                  toPixel, the reset all work), with no zones to click, no givers, no quest pins, no route
--   opts.neighbourArt = true      show nearby outdoor paintings in the main window only
--   opts.why = fn(zoneKey) -> text | nil  asked for a zone with no map: plainer words than "No map for X." (P2-030)
--   opts.art = fn(zoneKey) -> art | nil   asked by every Show of a zone key (picks, Up, history): an answer is drawn
--                                  as that zone's map in place of its own (a dungeon's zone has no map on Forever)
--   map:Current() -> uiMapID, zoneKey | nil   on an art map: nil, the art's zone key (or nil): a caller that needs a
--                                  uiMapID (the character, the body, coordinates, people) finds none and draws nothing
--   map:Art() -> the art shown, or nil
--   map:SetMarkers(on)             quest givers on a zone (on by default)
--   map:Highlight(giverKey | hubKey | nil)
--   map:Refresh()                  read everything again (pins, states, counts) and draw
--   map:Rows() -> rows             what it shows, for tests and /candle print
-- Extras (not in the contract, used by the tests and the giver menu): map:ClickAt(fx, fy, button),
-- map:HoverAt(fx, fy), map:HoverRows(key), map:ShowRoute(giverKey | nil), map:Up().
-- Since S22 (2026-12-13, notes/hub-mapclick.md): map:PassClick(button, via) for a frame of the host's lying over the
-- map to hand on a click that is not its own; map:clickLine() and map:clickReport(names) -> what the last clicks met,
-- printed by /candle view. A left click also opens a zone or continent the game names under the cursor that is not
-- in the list of the map shown (areaAt). None of it seen in game.
--
-- Pure geometry (no frames, no game calls) for the tests: NS.Map.parsePiece, pieceString, unionPieces,
-- layerTiles, pieceTiles, fit, toPixel, hitTest, onParent, giverTone.
--
-- Every client call is probed (type()) and wrapped in pcall. Nothing here accepts, completes, tracks or shares a
-- quest, draws an arrow, writes a field on a Blizzard table or uses a Blizzard pin pool or data provider: this
-- widget is a plain frame of ours with plain textures.
--
-- NOT CONFIRMED IN GAME (notes/mapwidget.md lists all of it): the shapes of the C_Map returns used here, that a
-- file data id from GetMapArtLayerTextures / the reveal table draws through Texture:SetTexture in our own frame.
-- The overlay tile layout follows Blizzard's MapExplorationPinMixin:RefreshOverlays (wow-ui-source, branch forever,
-- read 2026-11-15): tiles of the layer's tileWidth / tileHeight, row by row, the last row and column cropped to a
-- power-of-two file of at least 16 px, isShownByMouseOver pieces kept for hover, isDrawOnTopLayer one sublevel up.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Map = type(NS.Map) == "table" and NS.Map or {}
NS.Map = Map

local ART = "Interface\\AddOns\\KoboldsCandle\\Art\\"
Map.ART = { dot = ART .. "dot", ring = ART .. "pin_ring" }
Map.MIN_W, Map.MIN_H = 240, 160
Map.DEFAULT_LAYER = { w = 1002, h = 668, tileW = 256, tileH = 256 }   -- shape used before any art is known
Map.HEX = {
  dim = "ff808080", gold = "ffffd100", white = "ffffffff", red = "ffff2020", amber = "ffffa040",
  grey = "ff9d9d9d", green = "ff40c040", yellow = "ffffff00", orange = "ffff8040",
}
Map.MAX_ROUTE_POINTS = 400

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

-- ---- client access (probed) -----------------------------------------------------------------------------------------

-- api("C_Map", "GetMapInfo") -> the function, or nil
local function api(ns, name)
  local t = rawget(_G, ns)
  if not isTable(t) then return nil end
  local f = t[name]
  return isFn(f) and f or nil
end
Map.api = api

-- call("C_Map", "GetMapInfo", ...) -> ok, ... (ok false when missing or it raised)
local function call(ns, name, ...)
  local f = api(ns, name)
  if not f then return false end
  return pcall(f, ...)
end

local function hasMapCalls()
  return api("C_Map", "GetMapArtLayers") ~= nil and api("C_Map", "GetMapArtLayerTextures") ~= nil
end
Map.hasMapCalls = hasMapCalls

-- Enum.UIMapType when the client has it; else Blizzard's documented numbers (not recorded in PLAN: unconfirmed).
local function mapTypes()
  local e = isTable(rawget(_G, "Enum")) and isTable(Enum.UIMapType) and Enum.UIMapType or {}
  return { cosmic = tonumber(e.Cosmic) or 0, world = tonumber(e.World) or 1, continent = tonumber(e.Continent) or 2,
           zone = tonumber(e.Zone) or 3 }
end
Map.mapTypes = mapTypes

local infoCache = {}
local function mapInfo(id)
  if type(id) ~= "number" then return nil end
  if infoCache[id] ~= nil then return infoCache[id] or nil end
  local ok, m = call("C_Map", "GetMapInfo", id)
  local out = false
  if ok and isTable(m) then
    out = { id = id, name = type(m.name) == "string" and m.name or nil, type = tonumber(m.mapType),
            parent = tonumber(m.parentMapID) }
  end
  infoCache[id] = out
  return out or nil
end
Map.mapInfo = mapInfo
function Map.resetCache() infoCache = {} end

local function DB() return isTable(NS.DB) and NS.DB or nil end
local function dbZone(key)
  local d = DB()
  if not d or not isFn(d.zone) or type(key) ~= "string" then return nil end
  local ok, z = pcall(d.zone, key)
  return ok and isTable(z) and z or nil
end

local function mapName(id)
  local m = mapInfo(id)
  if m and m.name then return m.name end
  local z = dbZone("m" .. tostring(id))
  if z and type(z.name) == "string" then return z.name end
  return "Map " .. tostring(id)
end

local function env()        -- the character playing
  if not isFn(NS.env) then return nil end
  local ok, e = pcall(NS.env)
  return ok and isTable(e) and e or nil
end

-- ---- pure geometry ----------------------------------------------------------------------------------------------------

-- "w;h;offsetX;offsetY;fileID,fileID,..." -> { w, h, x, y, files = {...}, str } | nil
function Map.parsePiece(s)
  if type(s) ~= "string" then return nil end
  local w, h, x, y, rest = s:match("^(%d+);(%d+);(%-?%d+);(%-?%d+);([%d,]*)$")
  if not w then return nil end
  w, h, x, y = tonumber(w), tonumber(h), tonumber(x), tonumber(y)
  if w <= 0 or h <= 0 then return nil end
  local files = {}
  for f in rest:gmatch("%d+") do files[#files + 1] = tonumber(f) end
  if #files == 0 then return nil end
  return { w = w, h = h, x = x, y = y, files = files, str = s }
end

-- A GetExploredMapTextures entry (textureWidth, textureHeight, offsetX, offsetY, fileDataIDs) -> the string form
function Map.pieceString(e)
  if not isTable(e) then return nil end
  local w, h, x, y = tonumber(e.textureWidth), tonumber(e.textureHeight), tonumber(e.offsetX), tonumber(e.offsetY)
  if not (w and h and x and y) or not isTable(e.fileDataIDs) then return nil end
  local ids = {}
  for _, f in ipairs(e.fileDataIDs) do
    if tonumber(f) then ids[#ids + 1] = string.format("%d", tonumber(f)) end
  end
  if #ids == 0 then return nil end
  return string.format("%d;%d;%d;%d;%s", w, h, x, y, table.concat(ids, ","))
end

-- sources = { { name = "shipped", list = {strings} }, ... } -> { { piece, src }, ... }, counts { [name] = n }
-- The first source to list a piece keeps it; a piece later sources repeat is not drawn twice. Bad strings are
-- skipped.
function Map.unionPieces(sources)
  local out, seen, counts = {}, {}, {}
  for _, s in ipairs(sources or {}) do
    counts[s.name] = counts[s.name] or 0
    for _, str in ipairs(isTable(s.list) and s.list or {}) do
      local p = Map.parsePiece(str)
      if p and not seen[p.str] then
        seen[p.str] = true
        out[#out + 1] = { piece = p, src = s.name }
        counts[s.name] = counts[s.name] + 1
      end
    end
  end
  return out, counts
end

-- The base art of a layer: ceil(w / tileW) columns by ceil(h / tileH) rows of full tiles, textures row by row
-- (Blizzard's detail layer as recalled). Each tile is cut to the layer's edge: { index, col, row, x, y, w, h, u, v }
-- in layer pixels, u / v = the share of the texture shown.
function Map.layerTiles(layer)
  local lw, lh = tonumber(layer and layer.w), tonumber(layer and layer.h)
  local tw, th = tonumber(layer and layer.tileW) or 256, tonumber(layer and layer.tileH) or 256
  if not lw or not lh or lw <= 0 or lh <= 0 or tw <= 0 or th <= 0 then return {}, 0, 0 end
  local cols, rows = math.ceil(lw / tw), math.ceil(lh / th)
  local out = {}
  for r = 1, rows do
    for c = 1, cols do
      local x, y = (c - 1) * tw, (r - 1) * th
      local w, h = math.min(tw, lw - x), math.min(th, lh - y)
      out[#out + 1] = { index = (r - 1) * cols + c, col = c, row = r, x = x, y = y, w = w, h = h, u = w / tw, v = h / th }
    end
  end
  return out, cols, rows
end

local function fileSize(px)        -- the texture file behind a cropped tile: a power of two, at least 16
  local f = 16
  while f < px do f = f * 2 end
  return f
end
Map.fileSize = fileSize

-- One reveal piece's tiles: numWide = ceil(w / tileW), numTall = ceil(h / tileH), file index
-- (row - 1) * numWide + col; a full tile is tileW x tileH; the last column / row shows w % tileW (or a full tile)
-- out of a power-of-two file. -> { { index, file, x, y, w, h, u, v } } in layer pixels.
function Map.pieceTiles(p, tileW, tileH)
  tileW, tileH = tonumber(tileW) or 256, tonumber(tileH) or 256
  if not isTable(p) or tileW <= 0 or tileH <= 0 then return {} end
  local wide, tall = math.ceil(p.w / tileW), math.ceil(p.h / tileH)
  local out = {}
  for r = 1, tall do
    local ph, fh = tileH, tileH
    if r == tall then
      ph = p.h % tileH
      if ph == 0 then ph = tileH end
      fh = fileSize(ph)
    end
    for c = 1, wide do
      local pw, fw = tileW, tileW
      if c == wide then
        pw = p.w % tileW
        if pw == 0 then pw = tileW end
        fw = fileSize(pw)
      end
      local i = (r - 1) * wide + c
      out[#out + 1] = { index = i, file = p.files[i], x = p.x + tileW * (c - 1), y = p.y + tileH * (r - 1),
                        w = pw, h = ph, u = pw / fw, v = ph / fh }
    end
  end
  return out
end

-- The largest box of shape lw : lh inside bw x bh, centred: -> w, h, left, top, scale (box pixels per layer pixel)
function Map.fit(lw, lh, bw, bh)
  if not (lw and lh and bw and bh) or lw <= 0 or lh <= 0 or bw <= 0 or bh <= 0 then return 0, 0, 0, 0, 0 end
  local s = math.min(bw / lw, bh / lh)
  local w, h = lw * s, lh * s
  return w, h, (bw - w) / 2, (bh - h) / 2, s
end

-- A map point in data units (0 to 100) -> pixels from the canvas's top left (y down)
function Map.toPixel(x, y, cw, ch) return (x / 100) * cw, (y / 100) * ch end

-- ---- zoom and pan (MAPWIN, 2026-11-20; notes/window.md 0 and 14) ----------------------------------------------------
-- The view: zoom z (1 = the whole map) and the centre of what shows, cx, cy in 0..1 of the map. The canvas is the
-- fitted box times z, moved so that (cx, cy) sits at the fitted box's centre; the frame clips the rest.
Map.ZOOM_STEPS = { 1, 1.25, 1.6, 2, 2.5, 3.2, 4 }
Map.ZOOM_MAX = 4
Map.ZOOM_TIME = 0.16         -- seconds from the last wheel notch to the exact step
Map.DRAG_PX = 4              -- a press that moves farther than this (units) before its release is a drag, not a click
Map.SLIP_PX = 12             -- ... except on the whole map (1x), where nothing can be dragged: a press that slipped less
                             -- than this is still a click (S22, 2026-12-13; notes/hub-mapclick.md, candidate 4)
Map.DOUBLE_CLICK = 0.35      -- two releases this close (seconds) ...
Map.DOUBLE_PX = 6            -- ... and this near (units) while zoomed: back to the whole map

-- the next step from z: delta > 0 one step in, < 0 one step out. cap (P2-031): the deepest zoom of the map shown;
-- past today's 4 the steps are Terrain.lua's longer list (a map with detailed ground), never beyond the cap
function Map.zoomStep(z, delta, cap)
  z = tonumber(z) or 1
  cap = tonumber(cap)
  local Tn = NS.Terrain
  if cap and cap > Map.ZOOM_MAX and type(Tn) == "table" and type(Tn.zoomStep) == "function" then
    return Tn.zoomStep(z, delta, cap)
  end
  local S = Map.ZOOM_STEPS
  if (tonumber(delta) or 0) > 0 then
    for _, s in ipairs(S) do if s > z + 1e-6 then return s end end
    return S[#S]
  elseif (tonumber(delta) or 0) < 0 then
    for i = #S, 1, -1 do if S[i] < z - 1e-6 then return S[i] end end
    return S[1]
  end
  return z
end

-- a centre that shows no blank past the map's edge at zoom z
function Map.clampCentre(c, z)
  z = math.max(1, tonumber(z) or 1)
  local h = 0.5 / z
  c = tonumber(c) or 0.5
  if c < h then return h end
  if c > 1 - h then return 1 - h end
  return c
end

-- zooming from z to z2 about the map point (fx, fy): that point stays where it is on screen -> cx2, cy2 (clamped)
function Map.zoomAbout(z, cx, cy, z2, fx, fy)
  if type(fx) ~= "number" or type(fy) ~= "number" then return Map.clampCentre(cx, z2), Map.clampCentre(cy, z2) end
  local vx, vy = (fx - cx) * z, (fy - cy) * z           -- the point's offset from the view's centre, in fitted boxes
  return Map.clampCentre(fx - vx / z2, z2), Map.clampCentre(fy - vy / z2, z2)
end

-- the canvas inside the frame for a fitted box (cw0 x ch0 at ox, oy) and a view -> left, top, cw, ch
function Map.viewBox(cw0, ch0, ox, oy, z, cx, cy)
  local cw, ch = cw0 * z, ch0 * z
  return ox + cw0 / 2 - cx * cw, oy + ch0 / 2 - cy * ch, cw, ch
end

-- a map point (0..1) -> pixels in the part shown (0..cw0, 0..ch0 from its top left), or nil outside it
function Map.toView(x, y, cw0, ch0, z, cx, cy)
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local px, py = (x - cx) * cw0 * z + cw0 / 2, (y - cy) * ch0 * z + ch0 / 2
  if px < 0 or py < 0 or px > cw0 or py > ch0 then return nil end
  return px, py
end

-- areas = { { rect = { l, r, t, b } (0 to 1 on this map), ... } } -> the smallest area holding (fx, fy), or nil
function Map.hitTest(fx, fy, areas)
  if type(fx) ~= "number" or type(fy) ~= "number" then return nil end
  local best, bestA
  for _, a in ipairs(areas or {}) do
    local r = a.rect
    if r and fx >= r.l and fx <= r.r and fy >= r.t and fy <= r.b then
      local size = (r.r - r.l) * (r.b - r.t)
      if not best or size < bestA then best, bestA = a, size end
    end
  end
  return best
end

-- A point (0 to 100) on a child map -> the same point (0 to 100) on the parent, given the child's rect on it
function Map.onParent(x, y, rect)
  if not rect then return nil end
  return (rect.l + (x / 100) * (rect.r - rect.l)) * 100, (rect.t + (y / 100) * (rect.b - rect.t)) * 100
end

-- The tone of a giver's marker from its quests' colour keys: ready first, then what can be taken (its colour),
-- then active, not known, locked, done. -> colour key
local TONE_ORDER = { "gold", "orange", "yellow", "green", "grey", "white", "amber", "red", "dim" }
function Map.giverTone(colours)
  local have = {}
  for _, c in ipairs(colours or {}) do have[c] = true end
  for _, c in ipairs(TONE_ORDER) do if have[c] then return c end end
  return "amber"
end

-- ---- what a map shows (the model) ----------------------------------------------------------------------------------

local function rgbOf(key)
  local hex = Map.HEX[key] or Map.HEX.amber
  return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end
Map.rgbOf = rgbOf

local function paint(key, text) return "|c" .. (Map.HEX[key] or Map.HEX.white) .. tostring(text) .. "|r" end

local function savedExplored(id)
  local db = rawget(_G, "KoboldsCandleDB")
  local c = isTable(db) and isTable(db.collect) and db.collect or nil
  local e = c and isTable(c.explored) and c.explored[id]
  return isTable(e) and e or nil
end

-- What the game reveals now: -> strings, { [string] = true } for pieces drawn on top, number of hover pieces left out.
-- A piece with isShownByMouseOver is a highlight Blizzard shows only while the mouse is over its hit rect, not
-- explored ground: it is not drawn. isDrawOnTopLayer: drawn one sublevel higher, as Blizzard does. (The shipped
-- table and the saved recordings carry neither flag.)
local function livePieces(id)
  local ok, list = call("C_MapExplorationInfo", "GetExploredMapTextures", id)
  if not ok or not isTable(list) then return {}, {}, 0 end
  local out, top, hover = {}, {}, 0
  for _, e in ipairs(list) do
    if isTable(e) and e.isShownByMouseOver == true then
      hover = hover + 1
    else
      local s = Map.pieceString(e)
      if s then
        out[#out + 1] = s
        if isTable(e) and e.isDrawOnTopLayer == true then top[s] = true end
      end
    end
  end
  return out, top, hover
end
Map.livePieces = livePieces

-- quest rows of a giver or hub, for the hover and the tests
local function questRows(ids, e)
  local d = DB()
  local Rules = NS.Rules
  local out = {}
  for _, qid in ipairs(ids or {}) do
    local q
    if d and isFn(d.quest) then
      local ok, r = pcall(d.quest, qid, e and e.side)
      if ok and isTable(r) then q = r end
    end
    local name = q and q.name or ("Quest " .. tostring(qid))
    local st, col, text = nil, "amber", "not known"
    if q and e and isTable(Rules) and isFn(Rules.state) then
      local ok, s, reasons = pcall(Rules.state, q, e)
      if ok and s then
        st = s
        if isFn(Rules.colour) then
          local ok2, c = pcall(Rules.colour, q, e, s)
          if ok2 and c then col = c end
        end
        if isFn(Rules.stateLine) then
          local ok3, line = pcall(Rules.stateLine, q, e, s, reasons)
          text = ok3 and line or (isTable(Rules.STATE_TEXT) and Rules.STATE_TEXT[s]) or s
        else
          text = isTable(Rules.STATE_TEXT) and Rules.STATE_TEXT[s] or s
        end
      end
    end
    local lv = q and type(q.level) == "number" and q.level > 0 and ("[" .. q.level .. "] ") or ""
    out[#out + 1] = { quest = qid, name = name, state = st, colour = col, text = tostring(text),
                      line = paint(col, lv .. name) .. "  " .. paint("dim", tostring(text)) }
  end
  return out
end
Map.questRows = questRows

local function buildGivers(m, model)
  model.hubs, model.givers = {}, {}
  if not model.zoneKey or not isTable(NS.Model) or not isFn(NS.Model.hubs) then return end
  local e = env()
  local ok, hubs = pcall(NS.Model.hubs, model.zoneKey, e and e.side, e)
  if not ok or not isTable(hubs) then return end
  for _, h in ipairs(hubs) do
    if type(h.x) == "number" and type(h.y) == "number" then
      local hub = { key = h.key, name = h.name, x = h.x, y = h.y, givers = {}, quests = h.quests }
      model.hubs[#model.hubs + 1] = hub
      for _, g in ipairs(isTable(h.givers) and h.givers or {}) do
        if type(g.x) == "number" and type(g.y) == "number" then
          local rows = questRows(g.quests, e)
          local cols = {}
          for i, r in ipairs(rows) do cols[i] = r.colour end
          local giver = { key = g.key, kind = g.kind, id = g.id, name = g.name, x = g.x, y = g.y, hub = h.key,
                          quests = g.quests or {}, tone = Map.giverTone(cols), rows = rows }
          hub.givers[#hub.givers + 1] = giver
          model.givers[#model.givers + 1] = giver
        end
      end
    end
  end
end

-- the route of one NPC on this map: list of segments, each a list of { x, y }
local function routeOf(key, mapID)
  local id = type(key) == "string" and tonumber(key:match("^n:(%d+)$"))
  local d = DB()
  if not id or not d or not isFn(d.npc) then return nil end
  local ok, n = pcall(d.npc, id)
  if not ok or not isTable(n) or not isTable(n.paths) then return nil end
  local paths = n.paths[mapID]
  if not isTable(paths) or #paths == 0 then return nil end
  local segs, count = {}, 0
  for _, p in ipairs(paths) do
    if isTable(p) then
      local seg = {}
      for _, pt in ipairs(p) do
        if count >= Map.MAX_ROUTE_POINTS then break end
        if isTable(pt) and type(pt[1]) == "number" and type(pt[2]) == "number" then
          seg[#seg + 1] = { pt[1], pt[2] }
          count = count + 1
        end
      end
      if #seg > 0 then segs[#segs + 1] = seg end
    end
  end
  if #segs == 0 then return nil end
  return { key = key, name = n.name, segs = segs, points = count }
end
Map.routeOf = routeOf

-- the world: from where the player stands, up the parents to the last map below the cosmic one; else 947, the
-- client's Azeroth (UiMap table, notes/map.md)
local function worldMap()
  local T = mapTypes()
  local ok, id = call("C_Map", "GetBestMapForUnit", "player")
  id = ok and tonumber(id) or nil
  local guard = 0
  while id and guard < 8 do
    guard = guard + 1
    local m = mapInfo(id)
    if not m then break end
    local p = m.parent and m.parent > 0 and mapInfo(m.parent) or nil
    if not p or p.type == T.cosmic then return id end
    id = m.parent
  end
  return 947
end
Map.worldMap = worldMap

-- an art map: twelve tiles of the art's own, the shape it gives (1002 x 668 for the client's dungeon maps), nothing
-- else drawn on it except personal pins: its places have no coordinates the game knows
Map.ART_TILES = 12
-- the piece textures of ours that were last told a turn (SetRotation): weak keys, nothing written onto a texture
local turnedTex = setmetatable({}, { __mode = "k" })
-- Since P2-030 an art map may instead be a list of pieces (a.pieces = { { file, x, y, w, h, coords, rot, level } }, in
-- the art's own units, x and y a piece's centre from the top left; coords = SetTexCoord's eight numbers; rot = radians
-- for SetRotation or nil; level 0..15 = the draw order): a dungeon put together from the minimap's own pieces.
local function validArt(a)
  if not (isTable(a) and isTable(a.tiles)) then return false end
  if isTable(a.cave) and isTable(a.bounds) then return true end
  if isTable(a.pieces) then return #a.pieces > 0 and (tonumber(a.w) or 0) > 0 and (tonumber(a.h) or 0) > 0 end
  return #a.tiles >= Map.ART_TILES
end
Map.validArt = validArt

local function artModel(m, model)
  local a = m.art
  model.kind, model.art = "map", a
  model.name = type(a.name) == "string" and a.name or (m.zoneKey and dbZone(m.zoneKey) and dbZone(m.zoneKey).name) or ""
  local w, h = tonumber(a.w) or Map.DEFAULT_LAYER.w, tonumber(a.h) or Map.DEFAULT_LAYER.h
  model.layer = { w = w, h = h, tileW = tonumber(a.tileW) or 256, tileH = tonumber(a.tileH) or 256 }
  if a.cave and a.bounds then
    model.tiles = {} -- the cave's minimap pictures use the same crop and turn as on its zone
  elseif isTable(a.pieces) then
    model.tiles, model.rooms = {}, a.pieces
  else
    model.tiles = Map.layerTiles(model.layer)
    for _, t in ipairs(model.tiles) do t.file = a.tiles[t.index] end
  end
  model.pieces, model.pieceCounts, model.hoverOnly, model.revealTiles = {}, {}, 0, {}
  model.children, model.labels, model.hubs, model.givers, model.pins = {}, false, {}, {}, {}
  if isTable(NS.Pins) and isFn(NS.Pins.artKey) and isFn(NS.Pins.onMap) then
    model.pins = NS.Pins.onMap(NS.Pins.artKey(a))
  end
  model.note = type(a.note) == "string" and a.note or nil
  return model
end

-- ---- the detailed ground, caves and painted cave maps (ticket P2-031; notes/terrain.md) ---------------------------------
-- Past a switch point the painted zone map is covered by the game's own minimap pieces of that ground, drawn by
-- file number from the optional data folder KoboldDB_Maps (DB.ground). Zoomed close, a cave's own pictures are
-- drawn over the ground. Without that folder none of this exists: terrainOf answers nil and the map is the map it
-- was. A file number that does not exist draws as a green square and no call can tell (seen in game 2026-11-26,
-- P2-031-D8): only numbers from the data are ever set, and nothing here pretends to detect a missing one.
Map.TERRAIN_DEFAULT = { detail = true, caves = false, painted = true }
-- THE ONE LINE THAT HOLDS THE TURN DIRECTION of a cave's minimap pictures: 1 hands the data's turn to SetRotation
-- as it is (as the probe did on 2026-11-26, where the rooms that joined met door to door); -1 turns the other way.
Map.CAVE_TURN_SENSE = 1
Map.CAVE_WRAP, Map.CAVE_FILTER = "CLAMPTOBLACKADDITIVE", "TRILINEAR"   -- as the mine-pictures probe drew them (D6)
Map.CAVE_DIM = 0.45                 -- how dark the ground under a cave gets when the cave is whole

local function TerrainLogic()
  local t = NS.Terrain
  return isTable(t) and isFn(t.pieces) and t or nil
end

-- the rectangle of a zone's map in world yards, with its ground: a Terrain zone, or nil (no data folder, a continent
-- or the world, a map with no rectangle, a place on neither continent)
local function groundArea(mapID)
  local Tn, d = TerrainLogic(), DB()
  if not (Tn and d and isFn(d.ground) and isFn(d.mapWorld)) or type(mapID) ~= "number" then return nil end
  local ok1, i1, n1, w1 = pcall(d.mapWorld, mapID, 0, 0)
  local ok2, i2, n2, w2 = pcall(d.mapWorld, mapID, 100, 100)
  if not (ok1 and ok2) or type(i1) ~= "number" or i1 ~= i2 then return nil end
  local okG, ground = pcall(d.ground, i1)
  if not okG or not isTable(ground) then return nil end
  local zone = Tn.zone(i1, n1, w1, n2, w2)
  if not zone then return nil end
  zone.map, zone.ground = mapID, ground
  return zone
end

function Map.terrainOf(mapID, mapType)
  if type(mapType) ~= "number" or mapType < mapTypes().zone then return nil end
  return groundArea(mapID)
end

-- Forever UiMap parents (M1-153). Doors can be in different zones. Darkspear
-- has no door and is a quest zone even without the optional PvP data.
local battleground = { [1424] = 1459, [1413] = 1460, [1417] = 1461, [1414] = 2524 }
Map.battleground = battleground
local function canEnter(parent, id, kind, T)
  return kind == T.continent or kind == T.zone or (kind == 6 and battleground[parent] == id)
end

local function childRect(parent, id)
  local ok, l, r, t, b = call("C_Map", "GetMapRectOnMap", id, parent)
  l, r, t, b = tonumber(l), tonumber(r), tonumber(t), tonumber(b)
  if not (ok and l and r and t and b and r > l and b > t) then return nil end
  -- Maps on different ground can return a placeholder or off-map bounds.
  if battleground[parent] == id and (l < 0 or t < 0 or r > 1 or b > 1 or (r - l == 1 and b - t == 1)) then return nil end
  return { l = l, r = r, t = t, b = b }
end

-- There is no polygon for a zone. Approximate joins where two sets of
-- painted pieces meet. Sample the original pieces, never their individual
-- texture tiles. Taper each piece towards its usually transparent corners.
local COLS, ROWS = 90, 60
local function samplePiece(grid, zone, x, y, w, h)
  local cx, cy = (x + w / 2) * COLS, (y + h / 2) * ROWS
  local rx, ry = w * COLS / 2, h * ROWS / 2
  for j = math.max(0, math.ceil(cy - ry)), math.min(ROWS, math.floor(cy + ry)) do
    local dy = (j - cy) / ry
    for i = math.max(0, math.ceil(cx - rx)), math.min(COLS, math.floor(cx + rx)) do
      local dx = (i - cx) / rx
      local weight = 1 - dx * dx - dy * dy
      local key = j * (COLS + 1) + i
      if weight > (grid.weight[key] or 0) then
        grid.zone[key], grid.weight[key] = zone, weight
      end
    end
  end
end

local function borderDots(grid)
  local points, seam = {}, {}
  for j = 1, ROWS - 1 do
    for i = 1, COLS - 1 do
      local key = j * (COLS + 1) + i
      local z, left, up = grid[key], grid[key - 1], grid[key - COLS - 1]
      if z and ((left and z ~= left) or (up and z ~= up)) then
        seam[key] = true
        points[#points + 1] = { x = i, y = j }
      end
    end
  end
  -- Smooth the staircase across a few samples without sampling the client.
  for _, p in ipairs(points) do
    local x, y, n = 0, 0, 0
    for j = p.y - 2, p.y + 2 do
      for i = p.x - 2, p.x + 2 do
        if seam[j * (COLS + 1) + i] then x, y, n = x + i, y + j, n + 1 end
      end
    end
    p.x, p.y = (x / n - 0.5) / COLS, (y / n - 0.5) / ROWS
  end
  return points
end

-- M1-117. The reveal pieces are the zone's own painting with a feathered alpha
-- boundary. Its opaque rectangular parchment would cover other zones. Project
-- just the reveals, below our own, using the exact same rectangles as the marks.
-- The shipped pieces are in the 1002 x 668 reference layer (PLAN 7).
local function neighbourArt(id)
  local marks, layer = NS.Marks, Map.DEFAULT_LAYER
  if not (isTable(marks) and isFn(marks.neighbours) and isFn(marks.toMap) and isTable(NS.DataMaps)) then return end
  local tiles, labels = {}, {}
  local grid = { zone = {}, weight = {} }
  local neighbours = marks.neighbours(id, env())
  if #neighbours == 0 then return end
  for _, row in ipairs(NS.DataMaps[id] or {}) do
    local p = Map.parsePiece(row)
    if p then samplePiece(grid, id, p.x / layer.w, p.y / layer.h, p.w / layer.w, p.h / layer.h) end
  end
  for _, zone in ipairs(neighbours) do
    local l, top = marks.toMap(zone.map, 0, 0, id)
    local r, bottom = marks.toMap(zone.map, 100, 100, id)
    local list = NS.DataMaps[zone.map]
    if l and r and r > l and bottom > top and isTable(list) then
      local sx, sy = (r - l) / (100 * layer.w), (bottom - top) / (100 * layer.h)
      local area, cx, cy = 0, 0, 0
      for _, row in ipairs(list) do
        local p = Map.parsePiece(row)
        if p then samplePiece(grid, zone.map, l / 100 + sx * p.x, top / 100 + sy * p.y, sx * p.w, sy * p.h) end
        for _, t in ipairs(Map.pieceTiles(p, layer.tileW, layer.tileH)) do
          local x, y = l / 100 + sx * t.x, top / 100 + sy * t.y
          local w, h = sx * t.w, sy * t.h
          -- Clip to the canvas once, including the unused tail of each power-of-two file.
          local x0, x1 = math.max(0, x), math.min(1, x + w)
          local y0, y1 = math.max(0, y), math.min(1, y + h)
          if t.file and t.file > 0 and x1 > x0 and y1 > y0 then
            tiles[#tiles + 1] = { file = t.file, l = x0, t = y0, r = x1, b = y1,
              u0 = (x0 - x) / w * t.u, u1 = math.min(t.u, (x1 - x) / w * t.u),
              v0 = (y0 - y) / h * t.v, v1 = math.min(t.v, (y1 - y) / h * t.v) }
            local a = (x1 - x0) * (y1 - y0)
            area, cx, cy = area + a, cx + (x0 + x1) * a, cy + (y0 + y1) * a
          end
        end
      end
      -- Approximate caption anchor only, never a hit area. Ignore tiny slivers.
      if area > 0.005 then
        local mi = mapInfo(zone.map)
        local y = cy / (2 * area)
        -- A narrow slice of the north or south neighbour: keep the caption
        -- towards the edge so it stays away from the host's places.
        if top < 0 and y < 0.1 then y = y / 2 end
        if bottom > 100 and y > 0.9 then y = (1 + y) / 2 end
        labels[#labels + 1] = { name = mi and mi.name or zone.name, x = cx / (2 * area), y = y }
      end
    end
  end
  if #tiles > 0 then return { tiles = tiles, labels = labels, points = borderDots(grid.zone) } end
end

local function buildModel(m)
  local model = { mapID = m.mapID, zoneKey = m.zoneKey, rows = {} }
  if m.art then return artModel(m, model) end
  local T = mapTypes()
  -- a key with no map of its own
  if not m.mapID then
    local z = m.zoneKey and dbZone(m.zoneKey)
    model.kind = "empty"
    model.name = z and z.name or tostring(m.zoneKey or "")
    model.why = "No map for " .. (z and z.name or "this place") .. "."
    -- the host may know why in plainer words (a dungeon whose map pieces are not in the data: opts.why, P2-030)
    if isFn(m.opts.why) and type(m.zoneKey) == "string" then
      local okW, why = pcall(m.opts.why, m.zoneKey)
      if okW and type(why) == "string" and why ~= "" then model.why, model.whyLong = why, true end
    end
    local ent = z and isTable(z.entrance) and tonumber(z.entrance.map) and z.entrance or nil
    if ent and type(ent.x) == "number" and type(ent.y) == "number" then
      model.entrance = { map = tonumber(ent.map), x = ent.x, y = ent.y }
      model.why = model.why .. (model.whyLong and "\n" or " ") .. "Its entrance is in " .. mapName(model.entrance.map) ..
        string.format(" at %.1f, %.1f: click to show it.", ent.x, ent.y)
    end
    return model
  end
  local info = mapInfo(m.mapID)
  model.name = mapName(m.mapID)
  model.type = info and info.type or nil
  model.parent = info and info.parent or nil
  local bg = battleground[m.mapID]
  if bg then model.battleground = { id = bg, name = mapName(bg) } end
  if not hasMapCalls() then
    model.kind, model.why = "empty", "The map is not available in this client."
    return model
  end
  local ok, layers = call("C_Map", "GetMapArtLayers", m.mapID)
  local L = ok and isTable(layers) and isTable(layers[1]) and layers[1] or nil
  local okT, tex = call("C_Map", "GetMapArtLayerTextures", m.mapID, 1)
  if not L or not tonumber(L.layerWidth) or not tonumber(L.layerHeight) or not okT or not isTable(tex) or #tex == 0 then
    model.kind, model.why = "empty", "The game has no picture for " .. model.name .. "."
    return model
  end
  model.kind = "map"
  -- the tile size is the layer's own (base art and pieces alike, as Blizzard's map does); 256 only when it gives none
  local tw, th = tonumber(L.tileWidth), tonumber(L.tileHeight)
  model.layer = { w = tonumber(L.layerWidth), h = tonumber(L.layerHeight), tileW = (tw and tw > 0) and tw or 256,
                  tileH = (th and th > 0) and th or 256 }
  model.tiles = Map.layerTiles(model.layer)
  for _, t in ipairs(model.tiles) do t.file = tex[t.index] end

  -- no fog: the shipped table, then what this account recorded, then what the game reveals now
  local shipped = isTable(NS.DataMaps) and NS.DataMaps[m.mapID] or nil
  local recorded = savedExplored(m.mapID)
  local live, liveTop, hoverOnly = livePieces(m.mapID)
  local pieces, counts = Map.unionPieces({ { name = "shipped", list = shipped }, { name = "recorded", list = recorded },
                                           { name = "live", list = live } })
  model.pieces, model.pieceCounts, model.hoverOnly = pieces, counts, hoverOnly
  model.revealTiles = {}
  for _, pc in ipairs(pieces) do
    local onTop = liveTop[pc.piece.str] == true
    pc.top = onTop or nil
    for _, t in ipairs(Map.pieceTiles(pc.piece, model.layer.tileW, model.layer.tileH)) do
      if t.file then
        t.top = onTop or nil
        model.revealTiles[#model.revealTiles + 1] = t
      end
    end
  end
  if not isTable(shipped) and model.type == T.zone and #pieces == 0 then
    model.note = "Map pieces for " .. model.name .. " are not known yet: parts of it may look unexplored."
  elseif not isTable(shipped) and model.type == T.zone and (counts.recorded or 0) + (counts.live or 0) > 0 then
    model.note = "Drawn from what you have explored: parts of " .. model.name .. " may look unexplored."
  end

  if m.opts.neighbourArt and model.type == T.zone then
    model.neighbourArt = m.model and m.model.mapID == m.mapID and m.model.neighbourArt or neighbourArt(m.mapID)
  end

  -- zones (or continents) to click
  model.children = {}
  -- what the game answered, kept raw for /candle view clicks (S22): how many maps it listed under this one, of
  -- which types, how many were left out for no sound rectangle, and a call that is missing or raised
  local raw = { listed = 0, types = {}, noRect = 0, call = "answered" }
  model.raw = raw
  local okC, kids = call("C_Map", "GetMapChildrenInfo", m.mapID)
  if not api("C_Map", "GetMapChildrenInfo") then raw.call = "GetMapChildrenInfo is missing"
  elseif not okC then raw.call = "GetMapChildrenInfo raised"
  elseif not isTable(kids) then raw.call = "GetMapChildrenInfo gave no list"
  elseif not api("C_Map", "GetMapRectOnMap") then raw.call = "GetMapRectOnMap is missing" end
  if okC and isTable(kids) then
    for _, k in ipairs(kids) do
      raw.listed = raw.listed + 1
      local ty = tostring(isTable(k) and k.mapType)
      raw.types[ty] = (raw.types[ty] or 0) + 1
    end
  end
  if okC and isTable(kids) and api("C_Map", "GetMapRectOnMap") then
    for _, k in ipairs(kids) do
      local cid, ct = isTable(k) and tonumber(k.mapID), isTable(k) and tonumber(k.mapType)
      if cid and cid ~= m.mapID and canEnter(m.mapID, cid, ct, T) then
        local rect = childRect(m.mapID, cid)
        if not rect then
          raw.noRect = raw.noRect + 1
        else
          if cid == bg then model.battleground = nil end
          local key = "m" .. cid
          local count
          if isFn(m.opts.countText) then
            local okN, txt = pcall(m.opts.countText, key)
            if okN and type(txt) == "string" and txt ~= "" then count = txt end
          end
          model.children[#model.children + 1] = { id = cid, key = key, type = ct,
            name = type(k.name) == "string" and k.name or mapName(cid), rect = rect, count = count }
        end
      end
    end
  end
  model.labels = model.type ~= nil and model.type < T.zone   -- names on the world and continents only
  model.terrain = Map.terrainOf(m.mapID, model.type)          -- the detailed ground's rectangle, or nil (P2-031)
  if model.type == T.continent then model.land = groundArea(m.mapID) end

  -- quest givers and pins
  model.hubs, model.givers = {}, {}
  if m.markers and model.zoneKey then buildGivers(m, model) end
  model.pins = {}
  if isTable(NS.Pins) and isFn(NS.Pins.onMap) then
    local okP, list = pcall(NS.Pins.onMap, m.mapID)
    if okP and isTable(list) then model.pins = list end
  end
  if m.route then model.route = routeOf(m.route, m.mapID) end
  if m.spot and m.spot.map == m.mapID then model.spot = m.spot end
  return model
end
Map.buildModel = buildModel

-- ---- the widget ---------------------------------------------------------------------------------------------------------

local proto = {}
proto.__index = proto

local function tex(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  if sub then pcall(t.SetDrawLayer, t, layer or "ARTWORK", sub) end
  return t
end

local function pool(m, name, make)
  m.pools[name] = m.pools[name] or { list = {}, used = 0, make = make }
  return m.pools[name]
end
local function take(m, name, make)
  local p = pool(m, name, make)
  p.used = p.used + 1
  local o = p.list[p.used]
  if not o then
    o = make()
    p.list[p.used] = o
  end
  o:Show()
  o.kOn = true                    -- what cullFrames and moveMarks last gave it (M1-223: they only change what changed)
  return o
end
local function resetPools(m)
  for _, p in pairs(m.pools) do p.used = 0 end
end
local function hideUnused(m)
  for _, p in pairs(m.pools) do
    for i = p.used + 1, #p.list do p.list[i]:Hide() end
  end
end

local function cursorFrac(canvas)
  if not isFn(rawget(_G, "GetCursorPosition")) then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  local okS, s = pcall(canvas.GetEffectiveScale, canvas)
  s = okS and tonumber(s) or 1
  if s <= 0 then s = 1 end
  local okL, l = pcall(canvas.GetLeft, canvas)
  local okT, t = pcall(canvas.GetTop, canvas)
  local w, h = canvas.kW or 0, canvas.kH or 0
  if not okL or not okT or type(l) ~= "number" or type(t) ~= "number" or w <= 0 or h <= 0 then return nil end
  return (x / s - l) / w, (t - y / s) / h
end

-- the cursor in the frame's own units (for a drag: only differences are used) -> x, y (y up), or nil
local function cursorUnits(frame)
  if not isFn(rawget(_G, "GetCursorPosition")) then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  local okS, s = pcall(frame.GetEffectiveScale, frame)
  s = okS and tonumber(s) or 1
  if s <= 0 then s = 1 end
  return x / s, y / s
end

local function now()
  local f = rawget(_G, "GetTime")
  if isFn(f) then
    local ok, t = pcall(f)
    if ok and type(t) == "number" then return t end
  end
  return nil
end

local function setTip(owner, lines)
  if not isTable(rawget(_G, "GameTooltip")) or not lines or #lines == 0 then return end
  pcall(GameTooltip.SetOwner, GameTooltip, owner, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetText, GameTooltip, lines[1], 1, 0.82, 0, 1, true)
  for i = 2, #lines do pcall(GameTooltip.AddLine, GameTooltip, lines[i], 1, 1, 1, true) end
  pcall(GameTooltip.Show, GameTooltip)
end
local function hideTip()
  if isTable(rawget(_G, "GameTooltip")) then pcall(GameTooltip.Hide, GameTooltip) end
end

-- M1-106. The footer belongs to the window, never the tooltip. Thumbnails have no onPlace.
function proto:setPlace(name)
  if name == self.placeName then return end
  self.placeName = name
  if isFn(self.opts.onPlace) then pcall(self.opts.onPlace, name) end
end

function proto:clearPlace()
  self.askModel = nil
  self:setPlace(nil)
end

-- A separate short-lived driver for the optional area index. Stop when this zone is ready,
-- even if it has no points. A late data part can replace the list under a resting cursor.
local function readPlaces(self)
  local P = NS.WikiPlaceData
  P.fresh()
  if P.hasAreas() and not P.areaIndexStep(P.AREA_SLICE) then return false end
  self.places.points = P.cursorPoints(self.mapID, self.model.name)
  self.askModel = nil
  return true
end
function proto:preparePlaces(defer)
  local model, P, WD = self.model, NS.WikiPlaceData, NS.WikiData
  if not isFn(self.opts.onPlace) or not (P and isFn(P.cursorPoints) and WD and isFn(WD.dataOf)) then return end
  local zone = model.kind == "map" and model.mapID and model.type == mapTypes().zone
  if zone and self.places and self.places.map == model.mapID and not WD.stale(self.places) then return end
  self:setPlace(nil)
  self.places = zone and { map = model.mapID, of = WD.dataOf() } or nil
  local function step()
    local ok, done = pcall(readPlaces, self)
    if not ok or done then pcall(self.markLayer.SetScript, self.markLayer, "OnUpdate", nil) end
  end
  pcall(self.markLayer.SetScript, self.markLayer, "OnUpdate", zone and step or nil)
  if zone and not defer then step() end
end

-- The canvas normally supplies the point. When a mark has the mouse, use the window's
-- coordinate reading instead, without ever changing that mark's highlight or tooltip.
function proto:pollHover(fx, fy, covered)
  if covered and (not self.places or (not fx and not self.placeName)) then return end
  if self.places and NS.WikiData.stale(self.places) then self:preparePlaces(true) end
  if self.wheelHeld or (self.press and self.press.moved) or self.glide then return end
  -- S22: never ask the game again for a resting cursor on the same canvas.
  if fx == self.askX and fy == self.askY and self.model == self.askModel and self.canvas.kW == self.askW then return end
  self.askX, self.askY, self.askModel, self.askW = fx, fy, self.model, self.canvas.kW
  self.hoverAsks = (self.hoverAsks or 0) + 1
  self:HoverAt(fx, fy, covered)
end

function Map.create(parent, opts)
  local m = setmetatable({ opts = isTable(opts) and opts or {}, markers = true, pools = {}, w = 360, h = 300,
                           mapID = nil, zoneKey = nil, highlight = nil, route = nil, spot = nil, hover = nil,
                           history = {}, zoom = 1, cx = 0.5, cy = 0.5, press = false, lastUp = false,
                           over = false, views = 0,
                           -- counted work (M1-223): pins dressed, pins regrouped, marks and pins moved
                           work = { dressed = 0, grouped = 0, moved = 0 } }, proto)
  local f = CreateFrame("Frame", nil, parent)
  m.frame = f
  pcall(f.SetClipsChildren, f, true)
  m.back = tex(f, "BACKGROUND", -8)
  m.back:SetColorTexture(0, 0, 0, 0.35)
  m.back:SetAllPoints()

  local c = CreateFrame("Frame", nil, f)
  m.canvas = c
  c.kW, c.kH = 0, 0
  pcall(c.SetClipsChildren, c, true)
  c:EnableMouse(true)
  m.wheelOn = nil                 -- what EnableMouseWheel was last given (syncWheel; review W6)
  m.wheelHeld = false             -- the host holds the wheel (a popup of its own is open): it never zooms then
  -- MAPWIN: the wheel zooms about the cursor; a left press that moves is a drag (pans while zoomed), never a click;
  -- a second release close in time and place while zoomed goes back to the whole map; any other release is a click
  local elapsed = 0
  local function onUpdate(_, dt)
    if m.press then m:dragTo(cursorUnits(f)) end
    elapsed = elapsed + (tonumber(dt) or 0)
    if elapsed < 0.05 then return end
    elapsed = 0
    if not m.over then return end
    m:pollHover(cursorFrac(c))
  end
  m.onUpdate = onUpdate
  -- The map frame drives the glide. The canvas's hover / drag driver can stop when the pointer leaves.
  m.glideTick = function(_, dt) m:advanceZoom(dt) end
  c:SetScript("OnMouseWheel", function(_, delta)
    if not m:wheelWanted() then return end         -- an empty state or a popup open: the map does not zoom (W6)
    local fx, fy = cursorFrac(c)
    m:ZoomAt(fx, fy, delta, true)
  end)
  -- Objective buttons sit over the canvas. Keep one pan driver and one drag threshold for both.
  function m:beginPress(button, spot)
    m:count("down")               -- every press that reached the map, for /candle view (S22)
    if button ~= "LeftButton" then return end
    local x, y = cursorUnits(f)
    m.press = { x = x, y = y, cx = m.cx, cy = m.cy, moved = false, spot = spot }
    if isFn(c.SetScript) then pcall(c.SetScript, c, "OnUpdate", onUpdate) end
  end
  function m:endPress(button, spot)
    local fx, fy = cursorFrac(c)
    local how = m:release(fx, fy, button, spot)
    if not m.over and not m.press and isFn(c.SetScript) then pcall(c.SetScript, c, "OnUpdate", nil) end
    return how
  end
  if isFn(c.SetScript) then
    pcall(c.SetScript, c, "OnMouseDown", function(_, button) m:beginPress(button) end)
    pcall(c.SetScript, c, "OnMouseUp", function(_, button) m:endPress(button) end)
  end
  c:SetScript("OnEnter", function()
    m.over = true
    m:count("enter")              -- the mouse came onto the map, for /candle view (S22)
    m.askModel = nil              -- asked again on every entry
    elapsed = 1
    -- a press whose release never came (the window hidden with the button held, the release over another frame):
    -- entered again without the button down, it is forgotten, so the map does not follow a cursor with no button
    -- held and the next click is a click (review W3)
    if m.press and m:buttonUp() then
      local dragged = m.press.moved
      m:CancelPress("entered without the button")
      if dragged then m:dragEnded() end            -- a drag with no release still ends once (M1-223)
    end
    c:SetScript("OnUpdate", onUpdate)
    onUpdate(c, 0)
  end)
  c:SetScript("OnLeave", function()
    m.over = false
    m.askModel = nil
    if not m.press then c:SetScript("OnUpdate", nil) end   -- a drag keeps its driver until the release
    m:HoverAt(nil)
  end)

  m.hiTex = tex(c, "ARTWORK", 2)
  m.hiTex:Hide()
  m.outline = {}
  for i = 1, 4 do
    local t = tex(c, "OVERLAY", 1)
    t:SetColorTexture(1, 0.82, 0, 0.9)
    t:Hide()
    m.outline[i] = t
  end
  m.spotTex = tex(c, "OVERLAY", 2)
  m.spotTex:Hide()

  m.markLayer = CreateFrame("Frame", nil, c)
  m.markLayer:SetAllPoints(c)
  m.pinLayer = CreateFrame("Frame", nil, c)
  m.pinLayer:SetAllPoints(c)
  local okL, lvl = pcall(c.GetFrameLevel, c)
  lvl = okL and tonumber(lvl) or 1
  pcall(m.markLayer.SetFrameLevel, m.markLayer, lvl + 4)
  pcall(m.pinLayer.SetFrameLevel, m.pinLayer, lvl + 8)

  m.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  m.title:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -4)
  pcall(m.title.SetJustifyH, m.title, "LEFT")
  m.note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  m.note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 6, 4)
  pcall(m.note.SetJustifyH, m.note, "LEFT")
  pcall(m.note.SetWordWrap, m.note, true)
  m.empty = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  m.empty:SetPoint("CENTER", f, "CENTER", 0, 0)
  pcall(m.empty.SetJustifyH, m.empty, "CENTER")
  pcall(m.empty.SetWordWrap, m.empty, true)
  m.empty:Hide()   -- a click on the canvas under an empty state shows a dungeon's entrance (ClickAt)

  -- Up and Clear pins: plain buttons (the window hides both: its breadcrumb goes up a map, /candle pins clear clears)
  m.up = CreateFrame("Button", nil, f)
  m.up:SetScript("OnClick", function() m:Up() end)
  m.clear = CreateFrame("Button", nil, f)
  m.clear:SetScript("OnClick", function() if isTable(NS.Pins) and isFn(NS.Pins.clear) then NS.Pins.clear() end end)
  m.up:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -3)
  m.clear:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 3)
  m.clear:Hide()
  m.legend = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  m.legend:SetPoint("BOTTOMRIGHT", m.clear, "BOTTOMLEFT", -6, 5)
  m.legend:Hide()

  if isTable(NS.Pins) and isFn(NS.Pins.onChange) then
    pcall(NS.Pins.onChange, function() if m.model then m:Refresh() end end)
  end
  -- the detailed ground (P2-031): its textures are made when first needed. The filler is a frame of ours with no
  -- script: it gets an OnUpdate only while pictures wait to be set, and loses it when the last one is. A hidden
  -- map (the window closed) drops every detail picture and the filler's script.
  m.terr = { on = false, queue = { first = 1, last = 0 }, ground = {}, cave = {}, painted = {}, dims = {}, sets = 0 }
  m.filler = CreateFrame("Frame", nil, f)
  m.fillTick = function() m:terrainFill() end
  pcall(f.SetScript, f, "OnHide", function()
    m:CancelZoom()
    m:clearPlace()
    m:neighbourSync(true, false)
    m:terrainOff("hidden")
  end)
  pcall(f.SetScript, f, "OnShow", function()
    -- hidden mid-glide (OnHide stopped it): the marks were only moved, so the map is painted whole (M1-223)
    if m.model and m.movedOnly then m:paint()
    elseif m.model then
      m:neighbourSync(true, not m:detailOn())
      m:terrainSync(true)
    end
  end)
  m.model = false
  return m
end

function proto:Current()
  return self.mapID, self.zoneKey
end

function proto:Art() return self.art or nil end

-- the art the host's provider gives for a zone key, or nil (none, it raised, or not twelve tiles)
local function artOf(m, key)
  if type(key) ~= "string" or not isFn(m.opts.art) then return nil end
  local ok, a = pcall(m.opts.art, key)
  if ok and validArt(a) then return a end
  return nil
end
local function artSig(a)
  return a and (tostring(a.art or a.name) .. ":" .. tostring(a.floor) .. ":" .. tostring(a.tiles[1]) .. ":" .. tostring(a.sense)) or nil
end

function proto:ShowArt(a) return self:Show(a) end

function proto:SetMarkers(on)
  self.markers = on and true or false
  if self.model then self:Refresh() end
end

function proto:Highlight(key)
  self.highlight = type(key) == "string" and key or nil
  if self.model then self:paintMarkers() end
end

-- Show(zoneKey | uiMapID | nil)
function proto:Show(arg, keepHistory)
  self.shows = (self.shows or 0) + 1      -- for /candle view clicks: who showed a map since the last click (S22)
  local id, key, art
  if isTable(arg) then                     -- an art map (a table that is not one: its zone key, else the world)
    if validArt(arg) then art, key = arg, type(arg.zoneKey) == "string" and arg.zoneKey or nil
    else arg = type(arg.zoneKey) == "string" and arg.zoneKey or nil end
  end
  if art then
    -- drawn as given
  elseif arg == nil then
    id = worldMap()
  elseif type(arg) == "number" then
    id = arg
  elseif type(arg) == "string" then
    local n = tonumber(arg:match("^m(%d+)$"))
    if n then id, key = n, arg else key = arg end
    art = artOf(self, key)                 -- the host draws this zone from art of its own: no uiMapID then
    if art then id = nil end
  end
  if id and not key then
    local k = "m" .. id
    if dbZone(k) then key = k end
  end
  local other = self.mapID ~= id or self.zoneKey ~= key or artSig(self.art) ~= artSig(art)
  if not keepHistory and (self.mapID or self.zoneKey or self.art) and other and not (self.art and self.art.cave) then
    if self.zoneKey and isFn(self.opts.onLeaveZone) then pcall(self.opts.onLeaveZone, self) end
    local h = self.history
    h[#h + 1] = { self.mapID, self.zoneKey, self.art }
    if #h > 20 then table.remove(h, 1) end
  end
  if self.mapID ~= id or art then self.route = nil end
  if other then                                           -- another map: the whole of it again (MAPWIN)
    self:CancelZoom()
    self.zoom, self.cx, self.cy, self.press, self.lastUp = 1, 0.5, 0.5, false, false
  end
  if not self.spot or self.spot.map ~= id or art then self.spot = nil end
  self.mapID, self.zoneKey, self.art = id, key, art or nil
  self.hover, self.highlight = nil, nil
  self:Refresh()
  return id, key
end

-- What a right click (or Up) goes to: the parent map; nothing on the top map; else (no map info, or a place
-- without a map) the map shown before, else the world. -> "parent" | "back" | "world" | nil, target
function proto:upTarget()
  if self.art and self.art.cave then return "cave", self.art.returnTo end
  local m = self.model
  local T = mapTypes()
  if m and m.parent and m.parent > 0 then
    local p = mapInfo(m.parent)
    if p and p.type ~= T.cosmic then return "parent", m.parent end
    if p then return nil end
  end
  if self.mapID and mapInfo(self.mapID) then return nil end      -- the top map
  local h = self.history[#self.history]
  if h then return "back", h end
  if self.mapID ~= worldMap() then return "world" end
  return nil
end

function proto:Up()
  local how, target = self:upTarget()
  if how == "cave" then
    self:Show(target.map, true)
    self:SetView(target.zoom, target.cx, target.cy, "map")
    return self.mapID
  end
  if how == "parent" then return self:Show(target) end
  if how == "back" then
    table.remove(self.history)
    return self:Show(target[2] or target[3] or target[1], true)   -- a zone key asks the art provider again
  end
  if how == "world" then return self:Show(nil) end
end

function proto:ShowRoute(key)
  if key == nil then
    self.route = nil
    if self.model then self:Refresh() end
    return true
  end
  if not routeOf(key, self.mapID) then return false end
  self.route = key            -- one NPC at a time: a new route replaces the old one
  self:Refresh()
  return true
end

function proto:Refresh()
  local ok, model = pcall(buildModel, self)
  if not ok then
    model = { kind = "empty", mapID = self.mapID, zoneKey = self.zoneKey, name = "", why = "The map could not be drawn: " .. tostring(model) }
  end
  self.model = model
  self:preparePlaces()
  self:paint()
end

function proto:Layout(w, h)
  w, h = tonumber(w) or self.w, tonumber(h) or self.h
  self.w, self.h = math.max(Map.MIN_W, w), math.max(Map.MIN_H, h)
  self.frame:SetSize(self.w, self.h)
  if self.model then
    self:fitZoom()                    -- a larger box may allow a less deep zoom (the canvas has a widest size)
    self:paint()
  end
end

-- the fitted box (the whole map at 1x) in the frame -> cw, ch, ox, oy, scale, layer
function proto:baseBox()
  local L = (self.model and self.model.layer) or Map.DEFAULT_LAYER
  local cw, ch, ox, oy, s = Map.fit(L.w, L.h, self.w, self.h)
  return cw, ch, ox, oy, s, L
end

-- where the canvas sits in the frame, at the zoom and pan (MAPWIN: the canvas is the fitted box times the zoom;
-- at 1x exactly the fitted box, as before) -> cw, ch, left, top, scale (canvas units per layer pixel), layer
function proto:canvasBox()
  local cw0, ch0, ox, oy, s, L = self:baseBox()
  local z = self.zoom or 1
  if z == 1 then return cw0, ch0, ox, oy, s, L end
  local left, top, cw, ch = Map.viewBox(cw0, ch0, ox, oy, z, self.cx, self.cy)
  return cw, ch, left, top, s * z, L
end

-- What shows: { zoom, cx, cy, x, y, w, h (the part shown, in the frame: the fitted box), left, top, cw, ch (the
-- canvas), vx, vy (the part shown's top left in canvas units) }
function proto:View()
  return self:ViewInto({})
end

-- a map point (0..1) -> pixels in the part shown, or nil outside it
function proto:toView(x, y)
  local w, h = self:baseBox()
  return Map.toView(x, y, w, h, self.zoom, self.cx, self.cy)
end

-- View into a table of the caller's (no new table: the window's per-frame paths reuse one, review W9) -> t
function proto:ViewInto(t)
  local cw0, ch0, ox, oy = self:baseBox()
  local cw, ch, left, top = self:canvasBox()
  t.zoom, t.cx, t.cy, t.x, t.y, t.w, t.h = self.zoom or 1, self.cx or 0.5, self.cy or 0.5, ox, oy, cw0, ch0
  t.left, t.top, t.cw, t.ch, t.vx, t.vy, t.map, t.zone = left, top, cw, ch, ox - left, oy - top, self.mapID, self.zoneKey
  t.drawn = self.model and self.model.kind == "map" or false
  t.art = self.art and self.art.art or nil
  return t
end

-- the part shown in canvas units, as four numbers (no table) -> vx, vy, w, h
function proto:shownBox()
  local cw0, ch0, ox, oy = self:baseBox()
  local _, _, left, top = self:canvasBox()
  return ox - left, oy - top, cw0, ch0
end

-- is a point of the canvas (units from its top left) in the part shown
function proto:canvasShows(px, py)
  if type(px) ~= "number" or type(py) ~= "number" then return false end
  local vx, vy, vw, vh = self:shownBox()
  return px >= vx and px <= vx + vw and py >= vy and py <= vy + vh
end

-- The wheel (review W6): taken only while the map has a picture and the host holds nothing open; else the canvas
-- declines it (EnableMouseWheel(false): the wheel goes to what is under the map). Given to the game only when it changed.
function proto:wheelWanted()
  return self.wheelHeld ~= true and self.model and self.model.kind == "map" and true or false
end
function proto:syncWheel()
  local want = self:wheelWanted()
  if self.wheelOn == want then return want end
  local c = self.canvas
  if isFn(c.EnableMouseWheel) and pcall(c.EnableMouseWheel, c, want) then self.wheelOn = want
  else self.wheelOn, self.wheelWhy = want, "EnableMouseWheel missing or raised" end
  return want
end
-- HoldWheel(true): a popup of the host's is open (the zone picker, the Marks menu); the wheel never zooms the map
function proto:HoldWheel(on)
  if self.wheelHeld ~= (on == true) then self:clearPlace() end
  self.wheelHeld = on == true
  return self:syncWheel()
end

-- The left button is known to be up (IsMouseButtonDown probed behind type() and pcall; review W3). -> true only when
-- the client answered that it is not down; unknown is not "up"
function proto:buttonUp()
  local f = rawget(_G, "IsMouseButtonDown")
  if not isFn(f) then self.buttonProbe = "IsMouseButtonDown missing" return false end
  local ok, down = pcall(f, "LeftButton")
  if not ok then self.buttonProbe = "IsMouseButtonDown raised" return false end
  self.buttonProbe = "IsMouseButtonDown answered " .. tostring(down)
  return down == false or down == nil or down == 0
end

-- A press dropped without a release (no click, no drag end): the window hidden, the canvas entered with no button
function proto:CancelPress(why)
  if not self.press then return false end
  self.press, self.lastUp = false, false
  self.cancels = (self.cancels or 0) + 1
  self.cancelWhy = why or "cancelled"
  if not self.over then pcall(self.canvas.SetScript, self.canvas, "OnUpdate", nil) end
  return true
end

-- Every open is fresh (owner, 2026-11-19): the whole map at 1x, no press, no half double click (review W2). -> true
-- when the view changed
function proto:ClearView()
  self:CancelZoom()
  self:CancelPress("fresh")
  self.lastUp = false
  if self.art and self.art.cave then self:Show(self.art.returnTo.map, true) return true end
  if (self.zoom or 1) == 1 and self.cx == 0.5 and self.cy == 0.5 then return false end
  if self.model and self.model.kind == "map" then return self:ResetView("fresh") end
  self.zoom, self.cx, self.cy = 1, 0.5, 0.5
  return true
end

local function inView(self, fx, fy)
  local h = 0.5 / (self.zoom or 1)
  local w = h
  return type(fx) == "number" and type(fy) == "number" and fx >= 0 and fx <= 1 and fy >= 0 and fy <= 1
    and fx >= self.cx - w and fx <= self.cx + w and fy >= self.cy - h and fy <= self.cy + h
end

-- the map point under the cursor while it is over the part shown -> fx, fy (0..1), or nil
function proto:CursorAt()
  if not (self.model and self.model.kind == "map") then return nil end
  local fx, fy = cursorFrac(self.canvas)
  if not inView(self, fx, fy) then return nil end
  return fx, fy, self.zoom or 1
end

-- the canvas put at the zoom and pan; its mouse area cut to the part shown; frames of ours outside it hidden.
-- noCull: a paint, which places (and then culls) the frames itself
function proto:placeCanvas(noCull)
  if self.placeName then self:clearPlace() end
  local c = self.canvas
  local cw, ch, left, top = self:canvasBox()
  local cw0, ch0, ox, oy = self:baseBox()
  c:ClearAllPoints()
  c:SetPoint("TOPLEFT", self.frame, "TOPLEFT", left, -top)
  c:SetSize(cw, ch)
  c.kW, c.kH = cw, ch
  local l, r = math.max(0, ox - left), math.max(0, left + cw - (ox + cw0))
  local t, b = math.max(0, oy - top), math.max(0, top + ch - (oy + ch0))
  if isFn(c.SetHitRectInsets) then pcall(c.SetHitRectInsets, c, l, r, t, b) end
  local ins = self.insets                       -- one table, filled again (review W9: a new one per drag frame)
  if not isTable(ins) then ins = {} self.insets = ins end
  ins[1], ins[2], ins[3], ins[4] = l, r, t, b
  if not noCull then self:cullFrames() end
  return cw, ch
end

-- a pooled frame shown or hidden, told to the game only when that changed (o.kOn: set by take, which shows it)
local function showOnly(o, on)
  if rawget(o, "kOn") ~= on then
    o:SetShown(on)
    o.kOn = on
  end
end

-- givers and pins (frames of ours that take the mouse) are shown only when their place is in the part shown.
-- M1-223: a frame is told only when it crosses the edge (2,500 pins made 2,500 calls on every drag frame)
local CULLED = { "giver", "pin" }
function proto:cullFrames()
  local n = 0
  local vx, vy, vw, vh = self:shownBox()        -- once, not once per frame (review W9)
  for _, name in ipairs(CULLED) do
    local p = self.pools[name]
    if p then
      for i = 1, p.used do
        local o = p.list[i]
        if type(o.kx) == "number" then
          local on = type(o.ky) == "number" and o.kx >= vx and o.kx <= vx + vw and o.ky >= vy and o.ky <= vy + vh
          showOnly(o, on)
          if not on then n = n + 1 end
        end
      end
    end
  end
  self.culled = n
  return n
end

local function tell(self, how)
  self.views = (self.views or 0) + 1
  if isFn(self.opts.onView) then pcall(self.opts.onView, how, self) end
end

function proto:CancelZoom()
  if not self.glide then return end
  self.glide = nil
  if isFn(self.frame.SetScript) then pcall(self.frame.SetScript, self.frame, "OnUpdate", nil) end
end

-- Ease out from the view actually on screen. Recompute the centre at each size so the cursor's map
-- point stays put, even on a diagonal. The last frame uses the step itself and the normal settled paint.
function proto:advanceZoom(dt)
  local g = self.glide
  if not g or type(dt) ~= "number" or dt <= 0 then return end
  g.elapsed = g.elapsed + dt
  local t = g.elapsed / Map.ZOOM_TIME
  local z = t >= 1 and g.target or g.z + (g.target - g.z) * t * (2 - t)
  local cx, cy = Map.zoomAbout(g.z, g.cx, g.cy, z, g.fx, g.fy)
  self:SetView(z, cx, cy, t >= 1 and "zoom" or "glide")
end

-- SetView(zoom, cx, cy [, how]): the zoom (1 to ZOOM_MAX) and centre, clamped; a new zoom paints again, a pan only
-- moves the canvas. how ("zoom", "pan", "reset" ...) is passed to opts.onView(how, map). -> true when it changed
function proto:SetView(z, cx, cy, how)
  local ending = self.glide and how ~= "glide" and how ~= "pan"
  if ending then self:CancelZoom() end
  if not (self.model and self.model.kind == "map") then return false end
  z = math.max(1, math.min(self:maxZoom(), tonumber(z) or 1))
  if z == 1 then cx, cy = 0.5, 0.5 end
  cx, cy = Map.clampCentre(cx, z), Map.clampCentre(cy, z)
  -- a glide stopped before its settled paint (M1-223: movedOnly) is painted whole by the next view change
  local zoomed = ending or (self.movedOnly and not self.glide) or math.abs(z - (self.zoom or 1)) > 1e-6
  local moved = math.abs(cx - self.cx) > 1e-9 or math.abs(cy - self.cy) > 1e-9
  if not zoomed and not moved then return false end
  if self.glide and how == "pan" then
    -- Carry only the actual (clamped) pan into the remaining glide. The same screen offset at the
    -- glide's starting size is a different fraction of the map.
    local g = self.glide
    g.cx, g.cy = g.cx + (cx - self.cx) * z / g.z, g.cy + (cy - self.cy) * z / g.z
  end
  self.zoom, self.cx, self.cy = z, cx, cy
  if zoomed then
    -- Rebase a held drag at its last processed position. Either frame's OnUpdate may run first.
    local p = self.press
    if p then p.cx, p.cy, p.anchorX, p.anchorY = cx, cy, p.lastX, p.lastY end
    self:paint(how == "glide")
  else
    self:placeCanvas()
    if self.edgeShown then self:neighbourSync(false, true) end
    -- a pan: with detailed ground shown, one range check; pieces are worked out again only when the view crossed
    -- into a new row or column of squares (nothing at all on a map without the detail)
    if self.terr.on then self:terrainSync(false) end
    -- M1-223: while the map is dragged or still gliding the pins are not regrouped; the release (or the glide's
    -- settled paint) does it once
    if self.glide or (self.press and self.press.moved) then self.regroup = true else self:groupPins() end
  end
  tell(self, how or (zoomed and "zoom" or "pan"))
  return true
end

-- The pins regrouped once a drag is over, when a drag frame left them as they were (M1-223). Not while the glide
-- runs: its last frame paints and regroups anyway. -> true when they were regrouped
function proto:settleGroups()
  if not self.regroup or self.glide then return false end
  self:groupPins()
  return true
end

-- A drag is over (let go, or its press dropped while zoomed): the pins regrouped once, then the host told "panEnd",
-- where it regroups its own marks (M1-223)
function proto:dragEnded()
  self:settleGroups()
  if (self.zoom or 1) > 1 then tell(self, "panEnd") end
end

-- One notch about a map point (nil: the centre). Wheel events count steps from the pending destination,
-- but start each glide from the current picture. Direct requests (commands, positioning a page) stay instant.
function proto:ZoomAt(fx, fy, delta, smooth)
  if not (self.model and self.model.kind == "map") then return self.zoom end
  local z = self.zoom or 1
  local g = smooth and self.glide
  local from = g and g.target or z
  -- Once the map has moved, a reversal must head back immediately, even after a long burst.
  -- Opposite notches arriving before the next frame simply cancel each other.
  if g and g.elapsed > 0 and (from - z) * (tonumber(delta) or 0) < 0 then from = z end
  local z2 = Map.zoomStep(from, delta, self:maxZoom())
  if z2 == from then return from end
  if g and g.elapsed == 0 and z2 == z then
    self:CancelZoom()
    return z
  end
  if type(fx) == "number" and (fx < 0 or fx > 1) then fx = nil end
  if type(fy) == "number" and (fy < 0 or fy > 1) then fy = nil end
  if smooth and z2 ~= z and isFn(self.frame.SetScript) then
    local running = self.glide or pcall(self.frame.SetScript, self.frame, "OnUpdate", self.glideTick)
    if running then
      self.glide = { z = z, cx = self.cx, cy = self.cy, target = z2, elapsed = 0, fx = fx or self.cx, fy = fy or self.cy }
      return z2
    end
  end
  local cx, cy = Map.zoomAbout(z, self.cx, self.cy, z2, fx or self.cx, fy or self.cy)
  self:SetView(z2, cx, cy, "zoom")
  return self.zoom
end

function proto:ResetView(how) return self:SetView(1, 0.5, 0.5, how or "reset") end

-- a press moving: past DRAG_PX it is a drag; while zoomed the map follows (x, y: cursor units, y up)
function proto:dragTo(x, y)
  local p = self.press
  if not p or type(x) ~= "number" or type(p.x) ~= "number" then return end
  local dx, dy = x - p.x, y - p.y
  local d2 = dx * dx + dy * dy
  if d2 > (p.far2 or 0) then p.far2 = d2 end      -- the farthest the press got from where it began (release reads it)
  if not p.moved then
    if d2 < Map.DRAG_PX * Map.DRAG_PX then return end
    p.moved = true
    self:clearPlace()
    hideTip()
  end
  if p.lastX == x and p.lastY == y then return end
  p.lastX, p.lastY = x, y
  if (self.zoom or 1) <= 1 then return end
  local cw, ch = self.canvas.kW, self.canvas.kH
  if not cw or cw <= 0 or ch <= 0 then return end
  dx, dy = x - (p.anchorX or p.x), y - (p.anchorY or p.y)
  self:SetView(self.zoom, p.cx - dx / cw, p.cy + dy / ch, "pan")
end

-- All routes, including PassClick from an objective or giver, use the same modifier at release.
function proto:pinClick(button)
  local ctrl = rawget(_G, "IsControlKeyDown")
  if button ~= "LeftButton" or not isFn(ctrl) then return false end
  local ok, down = pcall(ctrl)
  return ok and (down == true or down == 1)
end

-- a button let go over the map: the end of a drag (no click), a double click while zoomed (back to 1x), else a click
local function doRelease(self, fx, fy, button, spot)
  local p = self.press
  local pin = self:pinClick(button)
  -- Even a quick drag can end on a button before OnUpdate gets a turn.
  if button == "LeftButton" and p and (spot or p.spot or pin) then self:dragTo(cursorUnits(self.frame)) end
  -- the press is the LEFT button's: another button let go does not end it (review W5). During a left drag that
  -- other button does nothing; with the left button held still it is its own click (a right click goes up a map,
  -- whose Show drops the press)
  if button ~= "LeftButton" and p then
    if p.moved then return "ignored" end
    p = nil
  else
    self.press = false
  end
  local slip = nil
  if p and p.moved then
    local far = math.sqrt(p.far2 or 0)
    -- On the whole map (1x) nothing can be dragged, so a press that slipped a little is still a click (S22: a click
    -- lost this way did nothing and left no trace). Zoomed in, or moved far, it is a drag as before.
    if (self.zoom or 1) > 1 or far > Map.SLIP_PX then
      self:count("drag")
      if (self.zoom or 1) > 1 then self:dragEnded()
      else self:noteClick(button, fx, fy, nil, string.format("the press moved %.0f units before it was let go: a drag, not a click", far)) end
      self.lastUp = false
      return "drag"
    end
    slip = far
  end
  -- The button owns a stationary press only if it still shows the same spot at release. A drag crossing
  -- the button boundary or a badge recycled during the press must never open a quest or click the map.
  if spot or (p and p.spot) then
    self.lastUp = false
    return (p and p.spot == spot) and "badge" or "ignored"
  end
  if button == "LeftButton" and not pin and (self.zoom or 1) > 1 then
    local t, x, y = now(), cursorUnits(self.frame)
    local last = self.lastUp
    if t and last and t - last.t <= Map.DOUBLE_CLICK and (type(x) ~= "number" or type(last.x) ~= "number"
        or (x - last.x) ^ 2 + (y - last.y) ^ 2 <= Map.DOUBLE_PX * Map.DOUBLE_PX) then
      self.lastUp = false
      self:ResetView("reset")
      return "reset"
    end
    self.lastUp = t and { t = t, x = x, y = y } or false
  else
    self.lastUp = false
  end
  local r = self:ClickAt(fx, fy, button, slip and string.format("the press slipped %.0f units", slip) or nil)
  self:afterClick(button, r)
  return "click", r
end
-- Guarded as clickAt is (S22, review): an error anywhere on the way of a release is counted, logged, saved and said
-- once, and the press is dropped so the next click is a click. -> "click" | "badge" | "drag" | "reset" | "ignored" | "error"
function proto:release(fx, fy, button, spot)
  self:count("up")
  local ok, how, r = pcall(doRelease, self, fx, fy, button, spot)
  if ok then return how, r end
  self.press, self.lastUp = false, false
  self:fault("map release", how, button, fx, fy)
  return "error"
end

-- After a click that changed the map without the host hearing of a zone: a right click (the map above), or a left
-- click into a map Candle has no zone for (a continent from the world map): the host draws its marks and crumbs again.
function proto:afterClick(button, r)
  if button == "RightButton" or (r ~= nil and not self.zoneKey) then tell(self, "map") end
end

-- A click that landed on a frame of ours lying over the map and is not that frame's own (a right click on a quest
-- mark, a modified or right click on an objective badge, a left click on a pin): handed to the map (S22). In the
-- game a frame that takes the mouse is taken to keep every button: KNOWN from the code of another addon written for
-- Forever (its map pins pass the right button on by a call of their own), NOT seen by us. via: what it landed on,
-- for the click log. -> what ClickAt answers
function proto:PassClick(button, via)
  button = button == "RightButton" and "RightButton" or "LeftButton"
  self:count("passed")
  if not isTable(self.canvas) then return nil end
  local ok, r = pcall(function()
    local fx, fy = cursorFrac(self.canvas)
    local got = self:ClickAt(fx, fy, button, "through " .. tostring(via or "a frame over the map"))
    self:afterClick(button, got)
    return got
  end)
  if ok then return r end
  self:fault("map click handed on", r, button)
  return nil
end

-- Gold dots use the canvas clip. They follow a pan without any Lua work.
function proto:neighbourBorder(art, cw, ch)
  local points = art and art.points
  if points == self.edgePoints and self.edgeW == cw and self.edgeH == ch then return end
  self.edgePoints, self.edgeW, self.edgeH = points, cw, ch
  local dots = self.edgeDots or {}
  self.edgeDots = dots
  local n = points and math.min(384, #points) or 0
  for i = 1, n do
    local p = points[1 + math.floor((i - 1) * #points / n)]
    local dot = dots[i]
    if not dot then
      dot = tex(self.canvas, "ARTWORK", 2)
      pcall(dot.SetTexture, dot, Map.ART.dot)
      pcall(dot.SetVertexColor, dot, 1, 0.89, 0.61, 0.94)
      dot:SetSize(3, 3)
      dots[i] = dot
    end
    dot:ClearAllPoints()
    dot:SetPoint("CENTER", self.canvas, "TOPLEFT", p.x * cw, -p.y * ch)
    dot:Show()
  end
  for i = n + 1, #dots do dots[i]:Hide() end
end

-- Each clipped tile has a stable slot on this map. A drag changes only
-- visibility: no map lookups, rebuilding tile lists or rebinding kept files.
function proto:neighbourSync(resize, painted)
  local art = painted and self.model and self.model.neighbourArt
  if art and resize and isFn(self.frame.IsVisible) then
    local ok, visible = pcall(self.frame.IsVisible, self.frame)
    if ok and visible == false then art = nil end
  end
  if not art and not self.edgeShown then return end
  self.edgeShown = art and true or false
  local cw, ch = self.canvas.kW, self.canvas.kH
  local vx, vy, vw, vh = self:shownBox()
  local slots = self.edgeTiles or {}
  self.edgeTiles = slots
  for i = 1, math.max(#slots, art and #art.tiles or 0) do
    local tile, slot = art and art.tiles[i], slots[i]
    if not slot then slot = {} slots[i] = slot end
    if tile and tile.l * cw < vx + vw and tile.r * cw > vx and tile.t * ch < vy + vh and tile.b * ch > vy then
      if not slot.region then slot.region = tex(self.canvas, "BORDER") end
      local x = slot.region
      if resize or tile ~= slot.tile then
        x:ClearAllPoints()
        x:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", tile.l * cw, -tile.t * ch)
        x:SetSize((tile.r - tile.l) * cw, (tile.b - tile.t) * ch)
      end
      if tile ~= slot.tile then
        local ok, set = pcall(x.SetTexture, x, tile.file)
        x:SetShown(ok and set ~= false and pcall(x.SetTexCoord, x, tile.u0, tile.u1, tile.v0, tile.v1))
        slot.tile = tile
      end
    elseif slot.tile then
      slot.region:Hide()
      pcall(slot.region.SetTexture, slot.region, nil)
      slot.tile = nil
    end
  end

  if resize then self:neighbourBorder(art, cw, ch) end
  self:neighbourCaptions(resize)
end

-- Keep the caption near its anchor. Try a small shift if it would sit
-- under a quest marker. If the whole area is busy the markers win.
local offsets = { {0, 0}, {0, -22}, {0, 22}, {-24, 0}, {24, 0} }
local function captionAnchor(a, cw, ch, markers, radius)
  local y = math.max(12, math.min(ch - 12, a.y * ch))
  if not markers then return a.x * cw, y end
  for _, offset in ipairs(offsets) do
    local x, py = a.x * cw + offset[1], y + offset[2]
    if x >= a.half and x + a.half <= cw and py >= 9 and py + 9 <= ch then
      local clear = true
      for _, mark in ipairs(markers) do
        if mark.placed and math.abs(x - mark.px) < a.half + radius and math.abs(py - mark.py) < 8 + radius then
          clear = false
          break
        end
      end
      if clear then return x, py end
    end
  end
end

-- Captions stay fixed to the painting through pans and disappear before the view cuts them.
function proto:neighbourCaptions(resize, markers, radius)
  -- The window owns this pool and updates its entries in place. A refresh
  -- from Pins or a reopen can happen without a fresh marker placement.
  if markers then self.captionMarks, self.captionRadius = markers, radius end
  local art = self.edgeShown and self.model.neighbourArt
  local cw, ch = self.canvas.kW, self.canvas.kH
  local vx, vy, vw, vh = self:shownBox()
  local captions = self.edgeNames or {}
  self.edgeNames = captions
  for i = 1, math.max(#captions, art and #art.labels or 0) do
    local a, f = art and art.labels[i], captions[i]
    if a and cw >= 300 then
      if not f then
        f = self.canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        pcall(f.SetShadowColor, f, 0, 0, 0, 1)
        pcall(f.SetShadowOffset, f, 1, -1)
        captions[i] = f
      end
      if resize or a.half == nil then
        f:SetText(a.name)
        local ok, width = pcall(f.GetStringWidth, f)
        a.half = (ok and tonumber(width) or 0) / 2 + 4
        a.px, a.py = captionAnchor(a, cw, ch, self.captionMarks, self.captionRadius)
        if a.px then
          f:ClearAllPoints()
          f:SetPoint("CENTER", self.canvas, "TOPLEFT", a.px, -a.py)
        end
      end
      local x, y = a.px, a.py
      local shown = x ~= nil and x - a.half >= vx and x + a.half <= vx + vw and y - 9 >= vy and y + 9 <= vy + vh
      if shown then
        for j = 1, i - 1 do
          local b = art.labels[j]
          if b.shown and math.abs(x - b.px) < a.half + b.half and math.abs(y - b.py) < 18 then shown = false end
        end
      end
      if resize or a.shown ~= shown then f:SetShown(shown) end
      a.shown = shown
    elseif f and resize then f:Hide() end
  end
end

-- The marks a glide frame only moves (M1-223): what the last whole paint drew of them stays drawn
local MOVED = { "giver", "hubRing", "pin" }

function proto:paint(gliding)
  local m = self.model
  if not m then return end
  if gliding and m.kind ~= "map" then gliding = false end
  if not gliding then self.movedOnly = false end
  local kept = nil
  if gliding then
    kept = {}
    for _, name in ipairs(MOVED) do kept[name] = self.pools[name] and self.pools[name].used or 0 end
  end
  resetPools(self)
  if kept then for name, n in pairs(kept) do if self.pools[name] then self.pools[name].used = n end end end
  local c = self.canvas
  if m.kind ~= "map" then
    self:CancelZoom()
    self.zoom, self.cx, self.cy = 1, 0.5, 0.5
  end
  local cw, ch, _, _, s = self:canvasBox()
  self:placeCanvas(true)          -- the marks are placed (and culled) below, at this size
  local painted = not self:detailOn()
  self:neighbourSync(true, painted)
  local isEmpty = m.kind ~= "map"
  if not gliding then
    self.title:SetText(m.name or "")
    self.hiTex:Hide()
    for _, t in ipairs(self.outline) do t:Hide() end
    self.spotTex:Hide()
    self.empty:SetShown(isEmpty)
    if isEmpty then
      self.empty:SetText(m.why or "")
      self.empty:SetWidth(math.max(120, self.w - 24))
    end
    self.up:SetShown(self:upTarget() ~= nil)
    self.note:SetText(m.note or "")
    self.note:SetWidth(math.max(100, self.w - 100))
  end

  if not isEmpty then
    -- base art
    for _, t in ipairs(m.tiles) do
      local x = take(self, "tile", function() return tex(c, "BACKGROUND", 0) end)
      x:ClearAllPoints()
      x:SetSize(t.w * s, t.h * s)
      x:SetPoint("TOPLEFT", c, "TOPLEFT", t.x * s, -t.y * s)
      if not gliding then
        pcall(x.SetTexCoord, x, 0, t.u, 0, t.v)
        if t.file then pcall(x.SetTexture, x, t.file) end
      end
    end
    -- a map put together from pieces (a dungeon new in Forever, P2-030): each piece a texture of ours, drawn by its
    -- file number, centred where the data puts it, lower pieces first. A piece the client refuses is counted; with
    -- one refused nothing of the map is drawn and the reason is said instead (no half map, no green squares we know of)
    -- A GROUND piece (r.ground; P3-028-D2, 2026-11-24) is the exception: its file number could be checked against
    -- nothing, so one the client refuses is left out and counted (m.groundBad) and the rest of the map stays.
    if m.rooms then
      local bad, groundBad, made = 0, 0, {}
      for _, r in ipairs(m.rooms) do
        local x = take(self, "room", function() return tex(c, "BACKGROUND", 0) end)
        made[#made + 1] = x
        x:ClearAllPoints()
        -- Ground centres and widths are rounded separately to tenths of a yard.
        -- Extend each edge half a UI unit to cover hairline gaps at any zoom.
        -- Indoor pieces keep their exact sizes and turns.
        local overlap = r.ground and 1 or 0
        x:SetSize(r.w * s + overlap, r.h * s + overlap)
        x:SetPoint("CENTER", c, "TOPLEFT", r.x * s, -r.y * s)
        pcall(x.SetDrawLayer, x, "BACKGROUND", math.max(-8, math.min(7, (tonumber(r.level) or 0) - 8)))
        -- The turn FIRST, the quarter turn (SetTexCoord's eight numbers) LAST (review fix 2026-11-24): on a client
        -- where SetRotation works by rewriting the texture numbers, a turn told after them throws the quarter turn
        -- away, and every piece of a map would sit turned wrong. A piece with no turn gets no turning call at all,
        -- unless this texture was turned for another piece before: then it is put straight once. NOT SEEN IN GAME.
        local q = r.coords
        local okR = true
        if r.rot then
          if isFn(x.SetRotation) then okR = pcall(x.SetRotation, x, r.rot) turnedTex[x] = true else okR = false end
        elseif turnedTex[x] then
          if isFn(x.SetRotation) then okR = pcall(x.SetRotation, x, 0) end
          turnedTex[x] = nil
        end
        local okC = isTable(q) and isFn(x.SetTexCoord) and pcall(x.SetTexCoord, x, q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8])
        local okT, shown = pcall(x.SetTexture, x, r.file)
        if not (okC and okR and okT and shown ~= false) then
          if r.ground then groundBad = groundBad + 1 x:Hide() else bad = bad + 1 end
        end
      end
      m.roomsBad, m.groundBad = bad, groundBad
      if bad > 0 then
        for _, x in ipairs(made) do x:Hide() end
        self.empty:SetShown(true)
        self.empty:SetText(("No map can be drawn for %s: this game client refused %d of its %d map pieces."):format(
          (m.name and m.name ~= "") and m.name or "this dungeon", bad, #m.rooms))
        self.empty:SetWidth(math.max(120, self.w - 24))
      end
    end
    -- the reveal pieces, over the base art, on ARTWORK (one sublevel higher when drawn on top), as Blizzard does.
    -- With the detailed ground shown they are left out (owner, P2-031-D2: zoomed in, everything shows, explored or
    -- not; they would lie over the ground). The painted base stays under the ground pieces: it shows through
    -- where the data has no piece (open sea) and while pieces are still being set.
    for _, t in ipairs(painted and m.revealTiles or {}) do
      local x = t.top and take(self, "revealTop", function() return tex(c, "ARTWORK", 1) end)
        or take(self, "reveal", function() return tex(c, "ARTWORK", 0) end)
      x:ClearAllPoints()
      x:SetSize(t.w * s, t.h * s)
      x:SetPoint("TOPLEFT", c, "TOPLEFT", t.x * s, -t.y * s)
      if not gliding or self.terr.on then  -- reveal tiles return on crossing out of detailed ground
        pcall(x.SetTexCoord, x, 0, t.u, 0, t.v)
        pcall(x.SetTexture, x, t.file)
      end
    end
    -- zone names and counts on the world and continents
    if m.labels and self:baseBox() >= 300 then           -- the map's own width shown, not the zoomed canvas
      for _, a in ipairs(m.children) do
        local fs = take(self, "label", function()
          local f = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
          pcall(f.SetJustifyH, f, "CENTER")
          return f
        end)
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", c, "TOPLEFT", (a.rect.l + a.rect.r) / 2 * cw, -(a.rect.t + a.rect.b) / 2 * ch)
        fs:SetText(a.count and (a.name .. "\n" .. paint("dim", a.count)) or a.name)
      end
    end
    -- a dungeon's entrance, when one was asked for
    if m.spot then
      local px, py = Map.toPixel(m.spot.x, m.spot.y, cw, ch)
      self.spotTex:SetTexture(Map.ART.ring)
      pcall(self.spotTex.SetVertexColor, self.spotTex, 1, 0.82, 0, 1)
      self.spotTex:SetSize(22, 22)
      self.spotTex:ClearAllPoints()
      self.spotTex:SetPoint("CENTER", c, "TOPLEFT", px, -py)
      self.spotTex:Show()
    end
    self:paintCaves(cw, ch, gliding)
    self:paintRoute(cw, ch)
    if gliding then
      self:moveMarks(cw, ch)       -- M1-223: moved, not dressed or regrouped; culled as they move
    else
      self:paintMarkers()
      self:paintPins(cw, ch)
      self:groupPins()
    end
    if self.hover then self:showHover(self.hover) end
    if not gliding and (self.zoom or 1) > 1 then self:cullFrames() end
  end
  hideUnused(self)
  if not gliding then self.terr.sig = self:switchSig() end
  self:terrainSync(true)           -- the detailed ground and caves at this zoom, or all of it put away (P2-031)
  if gliding then return end
  self:paintLegend()
  self:syncWheel()                 -- a map with no picture declines the wheel (review W6)
end

-- ---- the detailed ground: drawing (P2-031) ------------------------------------------------------------------------------

-- obj:name(...) inside pcall, when the object has such a method -> ok
local function tcall(o, name, ...)
  local f = o[name]
  if not isFn(f) then return false end
  return (pcall(f, o, ...))
end

-- one of the three switches: opts.terrain() -> { detail, caves, painted } is the host's; else the defaults
function proto:terrainSwitch(key)
  if isFn(self.opts.terrain) then
    local ok, t = pcall(self.opts.terrain)
    if ok and isTable(t) and type(t[key]) == "boolean" then return t[key] end
  end
  return Map.TERRAIN_DEFAULT[key] == true
end

-- the deepest zoom of the map shown: today's 4, deeper only on a zone with detailed ground and the switch on
function proto:maxZoom()
  local m, Tn = self.model, TerrainLogic()
  local tr = m and m.kind == "map" and m.terrain or nil
  if not (tr and Tn and self:terrainSwitch("detail")) then return Map.ZOOM_MAX end
  return Tn.maxZoom(tr, (self:baseBox()))
end

-- a zoom deeper than the map now allows (the switch turned off, a larger box) comes back to the deepest allowed
function proto:fitZoom()
  local cap = self:maxZoom()
  if self.glide and self.glide.target > cap then self.glide.target = cap end
  if (self.zoom or 1) <= cap + 1e-6 then return false end
  self.zoom = cap
  self.cx, self.cy = Map.clampCentre(self.cx, cap), Map.clampCentre(self.cy, cap)
  return true
end

-- is the detailed ground drawn at this zoom
function proto:detailOn()
  local m, Tn = self.model, TerrainLogic()
  local tr = m and m.kind == "map" and m.terrain or nil
  if not (tr and Tn and self:terrainSwitch("detail")) then return false end
  local cw0, _, _, _, _, L = self:baseBox()
  return Tn.detail(tr, self.zoom or 1, cw0, L.w)
end

-- A switch changed (the host calls this): the zoom is brought back inside what is allowed and the map painted again
function proto:switchSig()
  return (self:terrainSwitch("detail") and "1" or "0") .. (self:terrainSwitch("caves") and "1" or "0")
    .. (self:terrainSwitch("painted") and "1" or "0")
end
function proto:TerrainChanged()
  if not self.model or self:switchSig() == self.terr.sig then return false end
  local fitted = self:fitZoom()
  self:paint()
  if fitted then tell(self, "zoom") end
  return true
end

-- slot's texture of one kind, made when first needed (plain textures of ours on the canvas, under every mark)
local SUB = { ground = 1, dim = 2, cave = 3, painted = 7 }
local function slotTex(self, kind, slot)
  local list = self.terr[kind]
  local t = list[slot]
  if not t then
    t = tex(self.canvas, "BACKGROUND", SUB[kind])
    t:Hide()
    list[slot] = t
  end
  return t
end

local function place(t, c, x, y, w, h)
  tcall(t, "ClearAllPoints")
  tcall(t, "SetPoint", "TOPLEFT", c, "TOPLEFT", x, -y)
  tcall(t, "SetSize", w, h)
end

local function cavePicture(t, p)
  tcall(t, "SetTexture", p.file, Map.CAVE_WRAP, Map.CAVE_WRAP, Map.CAVE_FILTER)
  tcall(t, "SetTexCoord", 0, p.u1, p.v0, 1)
  tcall(t, "SetRotation", Map.CAVE_TURN_SENSE * p.turn)
end

-- M1-118. The outline marks the known extent, not a guessed path through a cave.
local function caveOutline(self, x, y, w, h)
  local function edge(l, top, width, height)
    local t = take(self, "caveEdge", function()
      local line = tex(self.canvas, "ARTWORK", 1)
      tcall(line, "SetColorTexture", 1, 0.78, 0.32, 0.92)
      return line
    end)
    place(t, self.canvas, l, top, width, height)
  end
  edge(x, y, w, 2)
  edge(x, y+h-2, w, 2)
  edge(x, y, 2, h)
  edge(x+w-2, y, 2, h)
end

local function caveInterior(self, art, cw, ch, gliding)
  local Tn, area, zone = TerrainLogic(), art.cave, art.bounds
  if area.issue then
    local x, y, w, h = Tn.boxOn(zone, area.cave)
    caveOutline(self, x*cw, y*ch, w*cw, h*ch)
    return
  end
  local pictures = area.cave.pictures
  for i, p in ipairs(pictures) do
    local t = take(self, "caveRoom", function() return tex(self.canvas, "BACKGROUND") end)
    local x, y, w, h = Tn.picture(zone, p)
    place(t, self.canvas, x*cw, y*ch, w*cw, h*ch)
    if not gliding then
      tcall(t, "SetDrawLayer", "BACKGROUND", Tn.pictureStep(i, #pictures, 16) - 8)
      cavePicture(t, p)
    end
  end
end

function proto:paintCaves(cw, ch, gliding)
  local m, Tn, d = self.model, TerrainLogic(), DB()
  if m.art and m.art.cave and m.art.bounds then return caveInterior(self, m.art, cw, ch, gliding) end
  local zone = m.terrain or m.land
  local z = self.zoom or 1
  m.showCaves = zone and Tn and d and isFn(d.caves) and self:terrainSwitch("detail") and z > 1
  if not m.showCaves then return end
  if not zone.areas then
    local caves = m.land and d.outsideCaves(zone.continent) or d.caves(zone.map)
    zone.caveMaps = m.land and {} or d.caveMaps(zone.map)
    zone.areas, zone.caves = Tn.caveAreas(zone, caves, zone.caveMaps, d.allCaveMaps(), d.caveFlagged)
  end
  -- Wide displays hit the canvas limit before the usual fade. Show outlines by 8x
  -- (or the last step, if earlier), even for the smallest caves. No mouse frame:
  -- normal pins, quest badges, wheel zoom and drag still take precedence.
  local close = z >= math.min(m.land and 2 or 8, self:maxZoom())
  local painted = self:detailOn() and self:terrainSwitch("painted")
  for _, a in ipairs(zone.areas) do
    local alpha = Tn.caveAlpha(zone, z, a.side)
    a.visible = close or alpha > 0
    if a.visible and not (a.floors and #a.floors == 1 and painted and alpha > 0) then
      local r = a.rect
      caveOutline(self, r.l*cw, r.t*ch, (r.r-r.l)*cw, (r.b-r.t)*ch)
    end
  end
end

function proto:nextCaveFloor()
  local a = self.art
  if not (a and a.cave and a.floors > 1) then return false end
  self:Show(TerrainLogic().caveArt(a.cave, a.floor % a.floors + 1, a.returnTo), true)
  tell(self, "map")
  return true
end

-- One waiting picture is set and shown. The calls and their order are the probe's, the only ones seen working on
-- this client (2026-11-26): the file, then the crop, then the turn; the place was given when it was queued.
local function fillOne(self, e)
  local t = e.tex
  if e.kind == "cave" then
    cavePicture(t, e.pic)
  elseif e.kind == "painted" then
    tcall(t, "SetTexture", e.file)
    tcall(t, "SetTexCoord", 0, e.u, 0, e.v)
  else
    tcall(t, "SetTexture", e.file)
    tcall(t, "SetTexCoord", 0, 1, 0, 1)
  end
  tcall(t, "Show")
  self.terr.sets = self.terr.sets + 1
end

-- Up to Terrain.FILL_PER_FRAME waiting pictures are set (64 set in one frame cost one frame of about 60 ms in game,
-- P2-031-D9 and D10). The filler's script runs only while some wait.
function proto:terrainFill()
  local Tn, tr = TerrainLogic(), self.terr
  local q = tr.queue
  local n, cap = 0, Tn and Tn.FILL_PER_FRAME or 12
  while n < cap and q.first <= q.last do
    local e = q[q.first]
    q[q.first] = nil
    q.first = q.first + 1
    if e.pool.keyAt[e.slot] == e.key then      -- still wanted (a fast pan may have moved on)
      fillOne(self, e)
      n = n + 1
    end
  end
  if q.first > q.last then
    q.first, q.last = 1, 0
    if tr.filling then
      tr.filling = false
      tcall(self.filler, "SetScript", "OnUpdate", nil)
    end
  elseif not tr.filling then
    tr.filling = true
    tcall(self.filler, "SetScript", "OnUpdate", self.fillTick)
  end
  return n
end

local function queue(self, e)
  local q = self.terr.queue
  q.last = q.last + 1
  q[q.last] = e
end

-- Everything of the detail put away: textures hidden and emptied (the client may free the pictures), nothing
-- waiting, the filler's script removed. Does nothing when nothing is out.
function proto:terrainOff(why)
  local tr = self.terr
  if not tr.on then return false end
  tr.on, tr.range, tr.why = false, nil, why
  for _, kind in ipairs({ "ground", "cave", "painted" }) do
    for _, t in pairs(tr[kind]) do
      tcall(t, "Hide")
      tcall(t, "SetTexture", nil)
    end
  end
  for _, t in pairs(tr.dims) do tcall(t, "Hide") end
  tr.pools = nil
  tr.queue = { first = 1, last = 0 }
  tr.shown = nil
  if tr.filling then
    tr.filling = false
    tcall(self.filler, "SetScript", "OnUpdate", nil)
  end
  return true
end

-- one kind's wanted list given to its pool: fresh pictures are placed, hidden and queued; with `all` every picture
-- is placed again (the canvas changed size); slots that hold nothing are hidden and emptied
local function syncKind(self, kind, pool, items, all, c, cw, ch)
  local Tn = TerrainLogic()
  local keys = {}
  for i, it in ipairs(items) do keys[i] = it.key end
  local fresh, unused = Tn.assign(pool, keys)
  local isFresh = {}
  for _, k in ipairs(fresh) do isFresh[k] = true end
  for _, it in ipairs(items) do
    local slot = pool.slotOf[it.key]
    if slot then
      local t = slotTex(self, kind, slot)
      if all or isFresh[it.key] then
        place(t, c, it.fx * cw, it.fy * ch, it.fw * cw, it.fh * ch)
        if it.sub then tcall(t, "SetDrawLayer", "BACKGROUND", it.sub) end
        if it.alpha then tcall(t, "SetAlpha", it.alpha) end
      end
      if isFresh[it.key] then
        tcall(t, "Hide")
        it.tex, it.pool, it.slot, it.kind = t, pool, slot, kind
        queue(self, it)
      end
    end
  end
  for _, slot in ipairs(unused) do
    local t = self.terr[kind][slot]
    if t then
      tcall(t, "Hide")
      tcall(t, "SetTexture", nil)
    end
  end
  return #fresh
end

-- The detailed ground, the caves and the painted cave maps for the view. force: after a paint (a zoom step, another
-- map, a new size): everything is placed again. Without it (a pan) the squares on screen are compared with the last
-- ones and nothing more is done while they are the same. -> true when pieces were worked out
function proto:terrainSync(force)
  local Tn, m = TerrainLogic(), self.model
  local zone = m and m.kind == "map" and m.terrain or nil
  if not (Tn and zone and self:detailOn()) then self:terrainOff("not shown") return false end
  local okV, shownNow = pcall(self.frame.IsVisible, self.frame)
  if okV and shownNow == false then self:terrainOff("hidden") return false end
  local tr = self.terr
  local z, cx, cy = self.zoom or 1, self.cx or 0.5, self.cy or 0.5
  local c0, c1, r0, r1 = Tn.squares(zone, z, cx, cy)
  local rg = tr.range
  if not force and tr.on and rg and rg[1] == c0 and rg[2] == c1 and rg[3] == r0 and rg[4] == r1 then return false end
  tr.on = true
  tr.range = rg or {}
  tr.range[1], tr.range[2], tr.range[3], tr.range[4] = c0, c1, r0, r1
  tr.pools = tr.pools or { ground = Tn.newPool(Tn.MAX_PIECES), cave = Tn.newPool(Tn.MAX_CAVE_PICTURES),
                           painted = Tn.newPool(Tn.MAX_PAINTED * Map.ART_TILES) }
  tr.syncs = (tr.syncs or 0) + 1
  local c = self.canvas
  local cw, ch = c.kW, c.kH
  local d = DB()

  -- the ground
  local ground = zone.ground
  local pieces, _, _, _, _, cut = Tn.pieces(zone, z, cx, cy, function(col, row)
    if col < 0 or col > 63 or row < 0 or row > 63 then return nil end
    return ground[col * 64 + row]
  end)
  local set = syncKind(self, "ground", tr.pools.ground, pieces, force, c, cw, ch)

  -- the painted cave maps (the game's own twelve tiles each, the shape of a zone's map, laid on the cave's box)
  local paintedMaps, painted, paintedList = {}, {}, {}
  if self:terrainSwitch("painted") and d and isFn(d.caveMaps) then
    if zone.caveMaps == nil then
      local ok, list = pcall(d.caveMaps, zone.map)
      zone.caveMaps = ok and isTable(list) and list or {}
    end
    paintedMaps = zone.caveMaps
    paintedList = Tn.painted(paintedMaps, zone, z, cx, cy)
    local tiles = Map.layerTiles(Map.DEFAULT_LAYER)
    local lw, lh = Map.DEFAULT_LAYER.w, Map.DEFAULT_LAYER.h
    for _, e in ipairs(paintedList) do
      for _, t in ipairs(tiles) do
        local file = e.map.tiles[t.index]
        if type(file) == "number" then
          painted[#painted + 1] = { key = e.map.map * 16 + t.index, file = file, u = t.u, v = t.v, alpha = e.alpha,
            fx = e.fx + t.x / lw * e.fw, fy = e.fy + t.y / lh * e.fh, fw = t.w / lw * e.fw, fh = t.h / lh * e.fh }
        end
      end
    end
  end
  set = set + syncKind(self, "painted", tr.pools.painted, painted, force, c, cw, ch)

  -- the caves made of minimap pictures (behind their own switch, off until one has been compared in game: D7)
  local caveList, pics, caveCut = {}, {}, 0
  if self:terrainSwitch("caves") and zone.caves then
    caveList, caveCut = Tn.caves(zone.caves, zone, z, cx, cy, paintedMaps)
    for _, e in ipairs(caveList) do
      local n = #e.cave.pictures
      for i, p in ipairs(e.cave.pictures) do
        local fx, fy, fw, fh = Tn.picture(zone, p)
        pics[#pics + 1] = { key = e.cave.id * 1000 + i, pic = p, alpha = e.alpha, fx = fx, fy = fy, fw = fw, fh = fh,
                            sub = SUB.cave + Tn.pictureStep(i, n, SUB.painted - SUB.cave) }
      end
    end
  end
  set = set + syncKind(self, "cave", tr.pools.cave, pics, force, c, cw, ch)

  -- the ground under each cave drawn is dimmed so its layout reads (colour only: no file)
  local nd = 0
  for _, list in ipairs({ paintedList, caveList }) do
    for _, e in ipairs(list) do
      nd = nd + 1
      local t = tr.dims[nd]
      if not t then
        t = tex(c, "BACKGROUND", SUB.dim)
        tcall(t, "SetColorTexture", 0, 0, 0, 1)
        tr.dims[nd] = t
      end
      place(t, c, e.fx * cw, e.fy * ch, e.fw * cw, e.fh * ch)
      tcall(t, "SetAlpha", Map.CAVE_DIM * e.alpha)
      tcall(t, "Show")
    end
  end
  for i = nd + 1, #tr.dims do tcall(tr.dims[i], "Hide") end

  tr.shown = { ground = #pieces, cut = cut, painted = #paintedList, caves = #caveList, cavePictures = #pics,
               caveCut = caveCut, fresh = set }
  self:terrainFill()               -- the first few at once; the rest a few a frame
  return true
end

-- What the detail shows now, for the tests, /candle terrain and the status line -> table | nil (no detail data here)
function proto:TerrainState()
  local m, Tn = self.model, TerrainLogic()
  local zone = m and m.kind == "map" and m.terrain or nil
  if not (zone and Tn) then return nil end
  local cw0, _, _, _, _, L = self:baseBox()
  local tr = self.terr
  local q = tr.queue
  return { on = tr.on, maxZoom = self:maxZoom(), switchZoom = Tn.switchZoom(zone, cw0, L.w), zoom = self.zoom or 1,
           continent = zone.continent, yards = zone.w, shown = tr.shown, waiting = q.last - q.first + 1,
           filling = tr.filling == true, sets = tr.sets, syncs = tr.syncs or 0,
           detail = self:terrainSwitch("detail"), caves = self:terrainSwitch("caves"), painted = self:terrainSwitch("painted") }
end

function proto:paintRoute(cw, ch)
  local r = self.model.route
  if not r then return end
  local c = self.canvas
  for _, seg in ipairs(r.segs) do
    for i = 2, #seg do
      local ax, ay = Map.toPixel(seg[i - 1][1], seg[i - 1][2], cw, ch)
      local bx, by = Map.toPixel(seg[i][1], seg[i][2], cw, ch)
      local line
      if isFn(c.CreateLine) then
        line = take(self, "line", function()
          local ok, l = pcall(c.CreateLine, c, nil, "OVERLAY")
          if ok and isTable(l) then
            pcall(l.SetThickness, l, 2)
            pcall(l.SetColorTexture, l, 1, 0.82, 0, 0.85)
            l.kLine = true
            return l
          end
          local t = tex(c, "OVERLAY", 0)       -- no Line objects: dots along the path
          t:SetColorTexture(1, 0.82, 0, 0.85)
          t.kLine = false
          return t
        end)
      end
      if line and line.kLine == true then
        pcall(line.SetStartPoint, line, "TOPLEFT", c, ax, -ay)
        pcall(line.SetEndPoint, line, "TOPLEFT", c, bx, -by)
      else
        if line then line:Hide() end
        local steps = math.max(1, math.floor(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 6))
        for k = 0, steps - 1 do
          local d = take(self, "routeDot", function()
            local t = tex(c, "OVERLAY", 0)
            t:SetColorTexture(1, 0.82, 0, 0.85)
            return t
          end)
          d:SetSize(2, 2)
          d:ClearAllPoints()
          d:SetPoint("CENTER", c, "TOPLEFT", ax + (bx - ax) * k / steps, -(ay + (by - ay) * k / steps))
        end
      end
    end
  end
end

local function markerSize(w)
  if w < 300 then return 7 end
  if w < 600 then return 9 end
  return 11
end

function proto:giverMenu(g)
  local items = { { title = true, text = g.name } }
  local hasRoute = routeOf(g.key, self.mapID) ~= nil
  if self.route == g.key then
    items[#items + 1] = { text = "Hide route", func = function() self:ShowRoute(nil) end }
  elseif hasRoute then
    items[#items + 1] = { text = "Show route", tip = "Draw where this NPC walks, as one line (one NPC at a time).",
      func = function() self:ShowRoute(g.key) end }
  end
  if isTable(NS.Pins) and isFn(NS.Pins.add) then
    local pinned = isFn(NS.Pins.find) and NS.Pins.find(g.key) or nil
    if pinned then
      items[#items + 1] = { text = "Remove pin", func = function() NS.Pins.remove(pinned) end }
    else
      items[#items + 1] = { text = "Pin on map", func = function()
        NS.Pins.add({ kind = "start", map = self.mapID, x = g.x, y = g.y, text = g.name, key = g.key, quest = g.quests[1] })
      end }
    end
  end
  return items
end

-- Let a drag pan from a widget button. Finish the press before forwarding a click, whichever script fires first.
local function buttonClicks(map, btn, action)
  local blocked = false
  local function finish(_, button)
    if button == "LeftButton" and map.press then blocked = map:endPress(button, btn) ~= "badge" end
  end
  btn:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      blocked = false
      map:beginPress(button, btn)
    end
  end)
  btn:SetScript("OnMouseUp", finish)
  btn:SetScript("OnClick", function(b, button)
    finish(b, button)
    if button == "LeftButton" and blocked then blocked = false return end
    action(b, button)
  end)
end

function proto:paintMarkers()
  local m = self.model
  if not m or m.kind ~= "map" then return end
  local p = pool(self, "giver")
  local q = pool(self, "hubRing")
  p.used, q.used = 0, 0
  local cw, ch = self.canvas.kW, self.canvas.kH
  local size = markerSize((self:baseBox()))       -- the same size on screen at every zoom (MAPWIN)
  local hl = self.highlight
  for _, hub in ipairs(m.hubs) do
    local lit = hl ~= nil and hub.key == hl
    if #hub.givers > 1 or lit then
      local ring = take(self, "hubRing", function() return tex(self.markLayer, "BACKGROUND", 0) end)
      local hx, hy = Map.toPixel(hub.x, hub.y, cw, ch)
      local sz = size * (lit and 4 or 3)
      ring:SetTexture(Map.ART.ring)
      pcall(ring.SetVertexColor, ring, 1, lit and 0.82 or 1, lit and 0 or 1, lit and 1 or 0.45)
      ring:SetSize(sz, sz)
      ring:ClearAllPoints()
      ring:SetPoint("CENTER", self.markLayer, "TOPLEFT", hx, -hy)
      ring.kHubX, ring.kHubY = hub.x, hub.y              -- for a glide frame's move (M1-223)
    end
    for _, g in ipairs(hub.givers) do
      local b = take(self, "giver", function()
        local btn = CreateFrame("Button", nil, self.markLayer)
        btn.dot = tex(btn, "ARTWORK", 0)
        btn.dot:SetAllPoints(btn)
        pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
        btn.giver = false
        buttonClicks(self, btn, function(selfBtn, button) self:clickGiver(selfBtn.giver, button, selfBtn) end)
        btn:SetScript("OnEnter", function(selfBtn) self:hoverGiver(selfBtn.giver, selfBtn) end)
        btn:SetScript("OnLeave", hideTip)
        return btn
      end)
      b.giver = g
      local gx, gy = Map.toPixel(g.x, g.y, cw, ch)
      local lit2 = hl ~= nil and (g.key == hl or g.hub == hl)
      local sz = lit2 and size + 5 or size
      b:SetSize(sz, sz)
      b:ClearAllPoints()
      b:SetPoint("CENTER", self.markLayer, "TOPLEFT", gx, -gy)
      b.kx, b.ky = gx, gy
      b.dot:SetTexture(Map.ART.dot)
      local r, gg, bb = rgbOf(g.tone)
      pcall(b.dot.SetVertexColor, b.dot, r, gg, bb, 1)
    end
  end
  for i = p.used + 1, #p.list do p.list[i]:Hide() end
  for i = q.used + 1, #q.list do q.list[i]:Hide() end
end

-- Every spot of every pin entry (an objective's entry carries up to 25, PLAN 5c; an older pin is its one x, y)
local function spotsOf(pin)
  if isTable(pin.spots) and #pin.spots > 0 then return pin.spots end
  if type(pin.x) == "number" and type(pin.y) == "number" then return { { pin.x, pin.y } } end
  return {}
end
Map.spotsOf = spotsOf
Map.MULTI_SIZE = 0.75        -- a spot of a several-spot entry is drawn this much smaller (guessed)

function proto:pinFocus(id)
  local pool = self.pools.pin
  if not pool then return end
  for i = 1, pool.used do
    local b = pool.list[i]
    if b.pin then NS.Pins.group(b, b.pin, rawget(b, "kOffset"), id and b.pin.id == id) end
  end
end

-- (M1-230, the owner's chosen picture) The pictured pins in view grouped: one subject's nearby spots are ONE badge
-- and small squares, a dotted line from each square to the badge (Marks.grouping: screen units, so a zoom changes
-- the groups). Run by a whole paint and once when a drag or a glide is over, never while the map moves: the lines
-- are each square's own textures and move with it.
function proto:groupPins()
  self.regroup = false
  local pool = self.pools.pin
  if not pool or not NS.Pins or not NS.Pins.group then return end
  local vx, vy, vw, vh = self:shownBox()
  local work = self.work
  local points, at = {}, {}
  for i = 1, pool.used do
    local b = pool.list[i]
    if NS.Pins.SYMBOL[b.pin.kind] and b.kx >= vx and b.kx <= vx + vw and b.ky >= vy and b.ky <= vy + vh then
      at[#at + 1] = b
      points[#points + 1] = { x = b.kx, y = -b.ky, key = b.pin.id }
    end
  end
  if #at == 0 then return end
  -- a grouped subject's badge is a several-spot pin's size (paintPin): its box ends the dotted lines
  local size = math.max(10, math.floor(((self:baseBox()) < 300 and 16 or 20) * Map.MULTI_SIZE + 0.5))
  local out = NS.Marks.grouping(points, { radius = NS.Marks.groupRadius(vw) + 15, halfW = size * 0.85, halfH = size / 2 })
  for i, b in ipairs(at) do
    NS.Pins.group(b, b.pin, out[i] or nil)
    work.grouped = work.grouped + 1
  end
end

-- A glide frame (M1-223): the givers, their rings and the pins drawn by the last paint are only moved to the new
-- size, and shown or hidden at the edge of the part shown. Nothing is dressed, regrouped or made; the glide's last
-- frame is a whole paint. The same rules as paintMarkers, paintPin and cullFrames: a pin's own anchor is Pins.move's.
function proto:moveMarks(cw, ch)
  local work = self.work
  self.movedOnly = true            -- until a whole paint: groups and the marks out of view are as before the glide
  local vx, vy, vw, vh = self:shownBox()
  local cull = (self.zoom or 1) > 1                -- as paint: at 1x every mark shows
  local function on(x, y) return not cull or (x >= vx and x <= vx + vw and y >= vy and y <= vy + vh) end
  local layer = self.markLayer
  local p = self.pools.giver
  for i = 1, p and p.used or 0 do
    local b = p.list[i]
    local g = b.giver
    if isTable(g) then
      local gx, gy = Map.toPixel(g.x, g.y, cw, ch)
      b.kx, b.ky = gx, gy
      local shown = on(gx, gy)
      showOnly(b, shown)
      if shown then
        b:ClearAllPoints()
        b:SetPoint("CENTER", layer, "TOPLEFT", gx, -gy)
        work.moved = work.moved + 1
      end
    end
  end
  local q = self.pools.hubRing
  for i = 1, q and q.used or 0 do
    local r = q.list[i]
    local hx, hy = rawget(r, "kHubX"), rawget(r, "kHubY")
    if type(hx) == "number" and type(hy) == "number" then
      hx, hy = Map.toPixel(hx, hy, cw, ch)
      r:ClearAllPoints()
      r:SetPoint("CENTER", layer, "TOPLEFT", hx, -hy)
    end
  end
  local pins, Pn = self.pools.pin, NS.Pins
  local move = isTable(Pn) and isFn(Pn.move) and Pn.move or nil
  for i = 1, pins and pins.used or 0 do
    local b = pins.list[i]
    local sx, sy = rawget(b, "kSpotX"), rawget(b, "kSpotY")
    if type(sx) == "number" and type(sy) == "number" then
      local px, py = Map.toPixel(sx, sy, cw, ch)
      b.kx, b.ky = px, py
      local shown = on(px, py)
      showOnly(b, shown)
      if shown then
        if move then pcall(move, b, self.pinLayer, px, py)
        else
          b:ClearAllPoints()
          b:SetPoint("CENTER", self.pinLayer, "TOPLEFT", px, -py)
        end
        work.moved = work.moved + 1
      end
    end
  end
end

function proto:paintPins(cw, ch)
  local m = self.model
  for _, pin in ipairs(m.pins or {}) do
    local spots = spotsOf(pin)
    for _, sp in ipairs(spots) do
      if type(sp[1]) == "number" and type(sp[2]) == "number" then self:paintPin(pin, cw, ch, sp[1], sp[2], #spots > 1) end
    end
  end
end

function proto:paintPin(pin, cw, ch, sx, sy, multi)
  do
    local b = take(self, "pin", function()
      local btn = CreateFrame("Button", nil, self.pinLayer)
      pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
      btn.pin = false
      buttonClicks(self, btn, function(selfBtn, button)
        -- Quest pins keep right-click removal. A personal pin leaves both plain clicks to the map.
        if selfBtn.pin and selfBtn.pin.kind == "personal" then
          self:PassClick(button, "a personal pin")
        elseif button == "RightButton" and isTable(NS.Pins) and isFn(NS.Pins.remove) and selfBtn.pin then
          pcall(NS.Pins.remove, selfBtn.pin.id)
        elseif button ~= "RightButton" then
          self:PassClick("LeftButton", "a pin")       -- a left click is not the pin's: the map under it takes it (S22)
        end
      end)
      btn:SetScript("OnEnter", function(selfBtn)
        if selfBtn.pin and isTable(NS.Pins) and isFn(NS.Pins.tip) then setTip(selfBtn, NS.Pins.tip(selfBtn.pin)) end
      end)
      btn:SetScript("OnLeave", hideTip)
      return btn
    end)
    b.pin = pin
    b.kSpotX, b.kSpotY = sx or pin.x, sy or pin.y           -- its spot, for a glide frame's move (M1-223)
    local px, py = Map.toPixel(b.kSpotX, b.kSpotY, cw, ch)
    b.kx, b.ky = px, py
    self.work.dressed = self.work.dressed + 1
    local size = (self:baseBox()) < 300 and 16 or 20     -- the same size on screen at every zoom (MAPWIN)
    if multi then size = math.max(10, math.floor(size * Map.MULTI_SIZE + 0.5)) end
    if isTable(NS.Pins) and isFn(NS.Pins.dress) then
      pcall(NS.Pins.dress, b, pin, size, self.pinLayer, px, py)
    else
      b:SetSize(size, size)
      b:ClearAllPoints()
      b:SetPoint("CENTER", self.pinLayer, "TOPLEFT", px, -py)
    end
  end
end

function proto:paintLegend()
  local m = self.model
  local pins = m and m.kind == "map" and m.pins or {}
  local show = #pins > 0
  self.clear:SetShown(show)
  if not show or self.w < 360 or not isTable(NS.Pins) or not isFn(NS.Pins.legend) then
    self.legend:Hide()
    return
  end
  local kinds = {}
  for _, p in ipairs(pins) do kinds[p.kind] = true end
  local parts = {}
  for _, l in ipairs(NS.Pins.legend()) do
    if kinds[l.kind] then parts[#parts + 1] = "|c" .. l.hex .. "*|r " .. l.text end
  end
  self.legend:SetText(table.concat(parts, "   "))
  self.legend:Show()
end

-- ---- hover and clicks ---------------------------------------------------------------------------------------------------

-- A map the game names under the cursor that is not one of the zones listed for the map shown (S22, 2026-12-13): a
-- neighbour drawn on a zone map, a city on its zone, a zone or battleground the list left out. Never the
-- map shown. Its rectangle when the game gives a sound one (for the outline), else none. Kept for the model's life.
-- NOT seen in game: that the game names such maps on a zone map is KNOWN only from another addon's code for Forever.
-- -> the area, or nil and why it is not opened ("the map shown", "the map above, not opened by a left click",
-- "a map of type N, not a zone or a continent"). The map above is refused (review of S22): a left click never
-- goes up a level, that is the right click's.
local function otherArea(self, m, id, info)
  if id == m.mapID then return nil, "the map shown" end
  if id == m.parent then return nil, "the map above, not opened by a left click" end
  m.others = m.others or {}
  local a = m.others[id]
  if isTable(a) then return a end
  if a ~= nil then return nil, a end
  local T = mapTypes()
  local mi = mapInfo(id)
  local ct = mi and mi.type or tonumber(info.mapType)
  a = "a map of type " .. tostring(ct) .. ", not a zone or a continent"
  if canEnter(m.mapID, id, ct, T) then
    local key = "m" .. id
    a = { id = id, key = key, type = ct, other = true,
          name = (mi and mi.name) or (type(info.name) == "string" and info.name) or mapName(id) }
    a.rect = childRect(m.mapID, id)
    if isFn(self.opts.countText) then
      local okN, txt = pcall(self.opts.countText, key)
      if okN and type(txt) == "string" and txt ~= "" then a.count = txt end
    end
  end
  m.others[id] = a
  if isTable(a) then return a end
  return nil, a
end

-- The zone to open at a point of the map shown, or nil. Also keeps what the game answered for the click log:
-- self.asked = a map id, "nothing", "no call" or "an error" (nil: the game was not asked: a picture of a place, no
-- map, no cursor place); self.askedWhy = why a map it named is not opened, when it is not.
function proto:areaAt(fx, fy)
  local m = self.model
  self.asked, self.askedWhy = nil, nil
  if not m or m.kind ~= "map" or m.art or type(m.mapID) ~= "number" or type(fx) ~= "number" then return nil end
  if m.showCaves and type(fy) == "number" then
    for _, a in ipairs((m.terrain or m.land).areas) do
      local r = a.rect
      if a.visible and fx >= r.l and fx <= r.r and fy >= r.t and fy <= r.b then return a end
    end
  end
  -- the game's own answer first: the child map under the point (its real shape, not the rectangle)
  local has = api("C_Map", "GetMapInfoAtPosition") ~= nil
  local ok, info = call("C_Map", "GetMapInfoAtPosition", m.mapID, fx, fy)
  local id = ok and isTable(info) and tonumber(info.mapID) or nil
  self.asked = id or (not has and "no call") or (not ok and "an error") or "nothing"
  if id then
    for _, a in ipairs(m.children) do if a.id == id then return a end end
    -- another map than the one shown, not in the list: opened too (S22). That the game's own map goes to the map
    -- this call names is KNOWN (Blizzard's map code as recalled), NOT seen on Forever.
    local o, why = otherArea(self, m, id, info)
    if o then return o end
    self.askedWhy = why
  end
  return Map.hitTest(fx, fy, m.children)
end

function proto:showHover(a)
  local c = self.canvas
  local cw, ch = c.kW, c.kH
  self.hiTex:Hide()
  for _, t in ipairs(self.outline) do t:Hide() end
  if not a then return end
  local cx, cy = self.hoverX, self.hoverY                 -- a map with no rectangle on this one (areaAt's "other")
  if a.rect then cx, cy = (a.rect.l + a.rect.r) / 2, (a.rect.t + a.rect.b) / 2 end
  local ok, file, atlas, pctX, pctY, tx, ty, sx, sy = call("C_Map", "GetMapHighlightInfoAtPosition", self.mapID,
    self.hoverX or cx, self.hoverY or cy)
  file, pctX, pctY, tx, ty, sx, sy = tonumber(file), tonumber(pctX), tonumber(pctY), tonumber(tx), tonumber(ty), tonumber(sx), tonumber(sy)
  if not a.cave and ok and file and file > 0 and pctX and pctY and tx and ty and sx and sy and tx > 0 and ty > 0 then
    a.highlight = "texture"
    local t = self.hiTex
    pcall(t.SetTexture, t, file)
    pcall(t.SetTexCoord, t, 0, pctX, 0, pctY)
    pcall(t.SetBlendMode, t, "ADD")
    t:SetSize(tx * cw, ty * ch)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", c, "TOPLEFT", sx * cw, -sy * ch)
    t:Show()
  elseif not a.rect then
    a.highlight = "none"
  else
    a.highlight = "outline"
    local l, r, tp, b = a.rect.l * cw, a.rect.r * cw, a.rect.t * ch, a.rect.b * ch
    local o = self.outline
    o[1]:ClearAllPoints() o[1]:SetPoint("TOPLEFT", c, "TOPLEFT", l, -tp) o[1]:SetSize(r - l, 1)
    o[2]:ClearAllPoints() o[2]:SetPoint("TOPLEFT", c, "TOPLEFT", l, -b) o[2]:SetSize(r - l, 1)
    o[3]:ClearAllPoints() o[3]:SetPoint("TOPLEFT", c, "TOPLEFT", l, -tp) o[3]:SetSize(1, b - tp)
    o[4]:ClearAllPoints() o[4]:SetPoint("TOPLEFT", c, "TOPLEFT", r, -tp) o[4]:SetSize(1, b - tp)
    for _, t in ipairs(o) do t:Show() end
  end
end

function proto:HoverAt(fx, fy, covered)
  if not inView(self, fx, fy) then fx, fy = nil, nil end
  local a = self:areaAt(fx, fy)
  local name
  if not a and fx and self.places and not self.wheelHeld and not (self.press and self.press.moved) and not self.glide then
    name = NS.WikiPlaceData.cursorName(self.places.points, 100 * fx, 100 * fy)
  end
  self:setPlace(name)
  if covered then return end
  self.hoverX, self.hoverY = fx, fy
  local changed = a ~= self.hover
  self.hover = a
  if changed or a then self:showHover(a) end
  if changed then
    if a then
      local lines = { a.name }
      if a.count then lines[#lines + 1] = a.count end
      lines[#lines + 1] = paint("dim", a.issue and "Click to view the outline." or "Click to open. Right click: the map above.")
      setTip(self.canvas, lines)
    else
      hideTip()
    end
  end
  return a
end

-- The last few clicks, for /candle view (M1-036: the owner saw clicks on Candle's map not move to another map, 2026-12-12;
-- off-game a click through the canvas's own scripts enters the zone under it, so the next look in game says what the
-- click met): { b, fx, fy, map, kids (zones to click on the map shown), hit (the zone entered) | why }
-- Since S22 (2026-12-13) each entry also keeps: where = what the click was MADE on (before it changed anything),
-- game = what the game named under the cursor (areaAt's self.asked) and gameWhy = why that map was not opened,
-- note = how the click came ("through a quest mark", "the press slipped 6 units"). Presses, releases, drags, clicks
-- handed on, errors and entries of the mouse are counted beside it (self.clickCounts), so a look in game tells a
-- click that never reached the map from one that reached it and did nothing. /candle view clicks prints it all, ONE
-- CLICK A LINE, the newest first: a saved line is cut at 600 characters (Core.lua), and the whole log on one line
-- lost its newest clicks there (review of S22). clickReport below; notes/hub-mapclick.md.
Map.CLICK_LOG = 6
function proto:count(what)
  local n = self.clickCounts
  if not isTable(n) then n = { down = 0, up = 0, drag = 0, passed = 0, err = 0, enter = 0 } self.clickCounts = n end
  n[what] = (n[what] or 0) + 1
end
-- what the widget shows now, in words: "map 1414", "the picture of d2100", "the place d2100 (no map)"
local function whereNow(self)
  if self.mapID then return "map " .. tostring(self.mapID) end
  if self.art then return "the picture of " .. tostring(self.zoneKey or (isTable(self.art) and self.art.name) or "a place") end
  if self.zoneKey then return "the place " .. tostring(self.zoneKey) .. " (no map)" end
  return "nothing"
end
local function onNow(self)
  local m = self.model
  return { where = whereNow(self), kids = m and isTable(m.children) and #m.children or 0 }
end
function proto:noteClick(button, fx, fy, hit, why, note, on)
  local log = self.clickLog
  if not isTable(log) then log = {} self.clickLog = log end
  if not isTable(on) then on = onNow(self) end
  log[#log + 1] = { b = button, fx = tonumber(fx), fy = tonumber(fy), where = on.where, kids = on.kids or 0, hit = hit, why = why,
    note = note, game = on.game, gameWhy = on.gameWhy, asked = on.asked }
  while #log > Map.CLICK_LOG do table.remove(log, 1) end
  self.showsAtClick = self.shows or 0
end
local function clickText(c)
  local game = ""
  if type(c.game) == "number" then game = "; the game names map " .. c.game .. " there" .. (c.gameWhy and (" (" .. tostring(c.gameWhy) .. ")") or "")
  elseif c.game == "nothing" then game = "; the game names nothing there"
  elseif c.game == "no call" then game = "; the game's call is missing"
  elseif c.game == "an error" then game = "; the game's call raised"
  elseif c.asked == false then game = "; the game not asked" end
  return tostring(c.b == "RightButton" and "right" or "left") .. " on " .. tostring(c.where)
    .. (c.fx and string.format(" at %.2f, %.2f", c.fx, c.fy or 0) or " (no cursor place)") .. " (" .. c.kids .. " zones to click"
    .. game .. (c.note and ("; " .. tostring(c.note)) or "") .. "): "
    .. (c.hit and ("into " .. tostring(c.hit)) or tostring(c.why or "nothing"))
end
-- every kept click on ONE line, the oldest first (the tests; too long for the saved copy once there are several)
function proto:clickLine()
  local log = self.clickLog
  if not isTable(log) or #log == 0 then return "no click on the map yet" end
  local parts = {}
  for _, c in ipairs(log) do parts[#parts + 1] = clickText(c) end
  return table.concat(parts, " | ")
end
-- one line a click, the NEWEST first: "last click: ...", "1 before: ...", "2 before: ..."
function proto:clickLines()
  local log = self.clickLog
  local out = {}
  if not isTable(log) then return out end
  for i = #log, 1, -1 do
    local age = #log - i
    out[#out + 1] = (age == 0 and "last click: " or (age .. " before: ")) .. clickText(log[i])
  end
  return out
end

-- An error on the way of a click (release, a click handed on): counted, logged, saved with Candle's other caught
-- errors and said once in chat (the owner's client shows no Lua errors). Never raises.
function proto:fault(where, err, button, fx, fy)
  pcall(function()
    self:count("err")
    self:noteClick(button, fx, fy, nil, "error: " .. tostring(err), where)
  end)
  if isFn(NS.caught) then pcall(NS.caught, where, err) end
end

function proto:ClickAt(fx, fy, button, note)
  local on = onNow(self)
  self.asked, self.askedWhy = nil, nil
  local ok, r, why, how = pcall(self.clickAt, self, fx, fy, button)
  on.game, on.gameWhy = self.asked, self.askedWhy
  if button ~= "RightButton" and self.asked == nil then on.asked = false end
  if not ok then
    -- an error on the way is no longer swallowed without a trace (S22): counted, logged, saved and said once
    self:count("err")
    self:noteClick(button, fx, fy, nil, "error: " .. tostring(r), note, on)
    if isFn(NS.caught) then pcall(NS.caught, "map click", r) end
    return nil
  end
  local hit = r
  if button == "RightButton" then
    hit = nil
    if why == nil then
      hit = (how == "back" and "the map shown before, " or how == "world" and "the world, " or "the map above, ")
        .. (self.mapID and tostring(self.mapID) or whereNow(self))
    end
  elseif r ~= nil then hit = "map " .. tostring(r) end
  self:noteClick(button, fx, fy, hit, why, note, on)
  return r
end

-- What /candle view clicks prints about the map itself (the host adds what lies over it): a list of lines, each
-- under the 600 characters a saved line keeps. Reads only; every game call guarded, and every part guarded on its
-- own, so one part that fails costs its own line and no other (review of S22). names(frame) -> a word for a frame
-- of the host's, or nil.
function proto:clickReport(names)
  local out = {}
  local function yes(v) return v == nil and "?" or (v and "yes" or "no") end
  local function num(v) return type(v) == "number" and string.format("%.0f", v) or "?" end
  local function part(label, fn)
    local ok, err = pcall(fn)
    if not ok then out[#out + 1] = label .. ": not readable (" .. tostring(err):sub(1, 200) .. ")" end
  end
  local m = self.model
  local c = self.canvas
  -- a method of a frame that may not be ours: the field itself is read inside a guard (a frame can refuse it)
  local function ask(fr, k)
    local okF, fn = pcall(function() return fr[k] end)
    if not (okF and isFn(fn)) then return nil end
    local ok, a, b, d, e = pcall(fn, fr)
    if ok then return a, b, d, e end
    return nil
  end
  local function about(label, fr)
    if not isTable(fr) then return label .. ": none" end
    local l, b, wd, ht = ask(fr, "GetRect")
    return label .. ": shown " .. yes(ask(fr, "IsShown")) .. ", visible " .. yes(ask(fr, "IsVisible")) .. ", mouse " .. yes(ask(fr, "IsMouseEnabled"))
      .. ", strata " .. tostring(ask(fr, "GetFrameStrata")) .. ", level " .. tostring(ask(fr, "GetFrameLevel")) .. ", rect " .. num(l) .. "," .. num(b)
      .. " " .. num(wd) .. "x" .. num(ht)
  end
  part("map clicks", function()
    local n = isTable(self.clickCounts) and self.clickCounts or {}
    local kept = isTable(self.clickLog) and #self.clickLog or 0
    out[#out + 1] = "map clicks: presses " .. (n.down or 0) .. ", releases " .. (n.up or 0) .. ", drags " .. (n.drag or 0)
      .. ", handed on by a mark or pin " .. (n.passed or 0) .. ", errors " .. (n.err or 0) .. ", presses dropped " .. tostring(self.cancels or 0)
      .. ", the mouse came onto the map " .. (n.enter or 0) .. " times, a map was shown " .. ((self.shows or 0) - (self.showsAtClick or 0))
      .. " times since the last click; " .. (kept == 0 and "no click on the map yet" or ("the last " .. kept .. " clicks follow, newest first"))
  end)
  part("the clicks", function() for _, line in ipairs(self:clickLines()) do out[#out + 1] = line end end)
  part("map shown", function()
    local how, target = self:upTarget()
    local to = "nowhere (the top map)"
    if how == "parent" then to = "map " .. tostring(target)
    elseif how == "back" then to = "the map shown before (" .. tostring(isTable(target) and (target[1] or target[2] or "a picture") or "?") .. "), not the map above"
    elseif how == "world" then to = "the world" end
    out[#out + 1] = "map shown: " .. tostring(self.mapID or "none") .. " " .. tostring(m and m.name or "")
      .. " (zone key " .. tostring(self.zoneKey or "none") .. ", kind " .. tostring(m and m.kind or "none")
      .. (m and m.art and ", a picture of a place (a dungeon): a left click opens nothing there" or "")
      .. ", type " .. tostring(m and m.type) .. ", parent " .. tostring(m and m.parent) .. "), zones to click "
      .. tostring(m and isTable(m.children) and #m.children or 0) .. ", zoom " .. string.format("%.2f", self.zoom or 1)
      .. "x; a right click goes to: " .. to
  end)
  -- the game's raw answer behind "zones to click"
  part("the game's list", function()
    local raw = m and m.raw
    if not isTable(raw) then
      out[#out + 1] = "the game's list of maps under this one: not asked (" .. ((m and m.art) and "a picture of a place" or "no map drawn") .. ")"
      return
    end
    local ts = {}
    for ty, n in pairs(raw.types) do ts[#ts + 1] = "type " .. ty .. " x" .. n end
    table.sort(ts)
    local T = mapTypes()
    out[#out + 1] = "the game's list of maps under this one: " .. raw.listed .. " listed (" .. (#ts > 0 and table.concat(ts, ", ") or "none")
      .. "; a zone is type " .. T.zone .. ", a continent " .. T.continent .. "), " .. #m.children .. " kept as zones to click, "
      .. raw.noRect .. " left out for no sound rectangle; " .. tostring(raw.call)
  end)
  -- the game under the cursor, asked now (nothing is changed by asking)
  part("cursor", function()
    local fx, fy = cursorFrac(c)
    local line = "cursor: "
    if type(fx) ~= "number" then
      line = line .. "no place read"
    else
      line = line .. string.format("%.3f, %.3f of the map", fx, fy) .. ((fx < 0 or fx > 1 or fy < 0 or fy > 1) and " (off the map)" or "")
      if m and m.kind == "map" and not m.art and type(m.mapID) == "number" then
        local kept, keptWhy = self.asked, self.askedWhy
        local a = self:areaAt(fx, fy)
        local asked, why = self.asked, self.askedWhy
        self.asked, self.askedWhy = kept, keptWhy
        local named
        if type(asked) == "number" then
          local mi = mapInfo(asked)
          named = "the game names map " .. asked .. " " .. mapName(asked) .. " (type " .. tostring(mi and mi.type) .. ")" .. (why and (", " .. why) or "")
        elseif asked == "nothing" then named = "the game names nothing"
        elseif asked == "no call" then named = "the game's call is missing"
        else named = "the game's call raised" end
        line = line .. "; " .. named .. "; a left click here would open " .. (a and ("map " .. tostring(a.id) .. " " .. tostring(a.name)
          .. (a.other and " (named by the game, not in the list)" or "")) or "nothing")
      else
        line = line .. "; the game not asked (" .. ((m and m.art) and "a picture of a place" or "no map drawn") .. ")"
      end
    end
    out[#out + 1] = line
  end)
  part("map frames", function() out[#out + 1] = "map frames: " .. about("canvas", c) .. "; " .. about("its box", self.frame) end)
  -- what has the mouse now: one frame a line
  part("mouse is over", function()
    local foci
    local gf = rawget(_G, "GetMouseFoci")
    if isFn(gf) then local ok, t = pcall(gf) if ok and isTable(t) then foci = t end end
    if not foci then
      local g1 = rawget(_G, "GetMouseFocus")
      if isFn(g1) then local ok, fr = pcall(g1) if ok and isTable(fr) then foci = { fr } end end
    end
    if not foci then out[#out + 1] = "mouse is over: not readable (no GetMouseFoci / GetMouseFocus)" return end
    local n = 0
    for i, fr in ipairs(foci) do
      if i > 4 then break end
      n = n + 1
      local who = fr == c and "THE MAP (its canvas)" or fr == self.frame and "the map's box" or nil
      if not who and isFn(names) then local ok, v = pcall(names, fr) if ok and type(v) == "string" then who = v end end
      if not who then
        for _, pin in ipairs(isTable(self.pools.pin) and isTable(self.pools.pin.list) and self.pools.pin.list or {}) do
          if pin == fr then
            who = pin.pin and pin.pin.kind == "personal" and "A PERSONAL PIN (Ctrl-left-click to remove)"
              or "A PIN OF THE MAP (its right click removes the pin)"
          end
        end
      end
      who = who or "ANOTHER FRAME"
      local nm = ask(fr, "GetDebugName")
      if type(nm) ~= "string" or nm == "" then nm = ask(fr, "GetName") end
      if type(nm) ~= "string" or nm == "" then nm = nil end
      out[#out + 1] = "mouse is over: " .. about(who .. (nm and (" (" .. nm:sub(1, 80) .. ")") or ""), fr)
    end
    if n == 0 then out[#out + 1] = "mouse is over: nothing of the interface" end
  end)
  return out
end

-- A mark can sit above a personal pin. Hit-test in canvas units so a Ctrl-click handed on by the mark
-- can still remove the pin, even zoomed or projected onto a parent map.
local function personalPin(self, fx, fy)
  local m, pins, canvas = self.model, NS.Pins, self.canvas
  if not m or m.kind ~= "map" or (m.roomsBad or 0) > 0 or not isTable(pins) then return nil, "no map for a pin" end
  if type(fx) ~= "number" or type(fy) ~= "number" or not (fx >= 0 and fx <= 1 and fy >= 0 and fy <= 1)
      or not self:canvasShows(fx * canvas.kW, fy * canvas.kH) then return nil, "no visible pin position" end
  local closest, distance
  for _, p in ipairs(m.pins) do
    if p.kind == "personal" then
      local x, y = Map.toPixel(p.x, p.y, canvas.kW, canvas.kH)
      local d = (x - fx * canvas.kW)^2 + (y - fy * canvas.kH)^2
      if d <= pins.RADIUS^2 and (not distance or d < distance) and self:canvasShows(x, y) then
        closest, distance = p, d
      end
    end
  end
  hideTip()
  if closest then
    pins.remove(closest.id)
    return nil, "removed pin " .. closest.text
  end
  local key, area = m.mapID, m.name
  if m.art then
    key = pins.artKey(m.art)
    if (m.art.floors or 1) > 1 then area = area .. ", floor " .. (m.art.floor or 1) end
  end
  local id, why = pins.add({ kind = "personal", map = key, area = area, x = fx * 100, y = fy * 100 })
  return nil, id and ("pinned " .. pins.get(id).text) or why
end

-- A named link and a canvas hit use the same path. Tell the host which map
-- to restore for a battleground, even on a continent with no quest list.
function proto:enterMap(id)
  local parent = battleground[self.mapID] == id and self.mapID or nil
  hideTip()
  -- Show resets the camera before onZone can bookmark the map being left.
  local from = { mapID = self.mapID, art = self.art, zoom = self.zoom, cx = self.cx, cy = self.cy, parent = parent }
  self:Show(id)
  if self.zoneKey and isFn(self.opts.onZone) then
    self.enteringFrom = from
    pcall(self.opts.onZone, self.zoneKey, parent)
    self.enteringFrom = nil
  end
  return id
end

function proto:clickAt(fx, fy, button)
  local m = self.model
  if button == "RightButton" then
    -- how it goes is asked first: going back to a picture or a place answers no map id (review of S22: the log said
    -- "no map above" after a right click that did move)
    local how = self:upTarget()
    if not how then return nil, "no map above" end
    return self:Up(), nil, how
  end
  if self:pinClick(button) then return personalPin(self, fx, fy) end
  if m and m.kind ~= "map" then
    if m.entrance then
      local e = m.entrance
      self.spot = { map = e.map, x = e.x, y = e.y }     -- kept by Show: it is on the map shown
      self:Show(e.map)
      return e.map
    end
    return nil, "no map drawn (" .. tostring(m.kind) .. ")"
  end
  -- Mouse-transparent marks belong to the host. A release reaches here only after drag and zoom handling.
  if button == "LeftButton" and fx and fy and isFn(self.opts.onEntrance) then
    local opened = self.opts.onEntrance(self, fx, fy)
    if opened then return nil, opened end
  end
  local a = self:areaAt(fx, fy)
  if not a then
    if isFn(self.opts.onMiss) then pcall(self.opts.onMiss) end     -- a click on the map that hit no zone of it
    local why
    if type(fx) ~= "number" then why = "no cursor place"
    elseif m and m.art then why = "a picture of a place has no zone to click"
    elseif m and #(m.children or {}) == 0 then why = "this map has no zone to click"
    else why = "no zone under the cursor" end
    return nil, why
  end
  if a.cave then
    hideTip()
    local back = { map = self.zoneKey or self.mapID, zoom = self.zoom, cx = self.cx, cy = self.cy }
    self:Show(TerrainLogic().caveArt(a, 1, back), true)
    return self.art.art
  end
  return self:enterMap(a.id)
end

-- the quest lines of a giver or a hub
function proto:HoverRows(key)
  local m = self.model
  if not m or not m.givers then return {} end
  local out = {}
  for _, g in ipairs(m.givers) do
    if g.key == key or g.hub == key then
      for _, r in ipairs(g.rows) do out[#out + 1] = r end
    end
  end
  return out
end

function proto:hoverGiver(g, owner)
  if not g then return end
  local lines = { g.name }
  local hubName
  for _, h in ipairs(self.model.hubs or {}) do if h.key == g.hub then hubName = h.name end end
  if hubName and hubName ~= ("near " .. g.name) then lines[#lines + 1] = paint("dim", hubName) end
  local n = 0
  for _, r in ipairs(g.rows) do
    n = n + 1
    if n > 15 then lines[#lines + 1] = paint("dim", (#g.rows - 15) .. " more") break end
    lines[#lines + 1] = r.line
  end
  lines[#lines + 1] = paint("dim", "Click: list these quests.")
  setTip(owner, lines)
end

function proto:clickGiver(g, button, owner)
  if not g then return end
  if self:pinClick(button) then return self:PassClick(button, "a giver") end
  if button == "RightButton" then
    -- the giver's menu (Show route, Pin on map) went with the old kit; its items are still worked out
    self.lastMenu = self:giverMenu(g)
    return
  end
  self:Highlight(g.key)
  if isFn(self.opts.onGiver) then pcall(self.opts.onGiver, g.key, g.hub) end
end

-- ---- rows -----------------------------------------------------------------------------------------------------------

local function fmt(v) return string.format("%.1f", v) end

function proto:Rows()
  local m = self.model
  local out = {}
  if not m then
    out[1] = { kind = "empty", left = "Nothing shown yet." }
    return out
  end
  local a = m.art
  out[#out + 1] = { kind = "map", map = m.mapID, zone = m.zoneKey, art = a and a.art or nil, floor = a and a.floor or nil,
                    left = m.name or "",
                    right = m.mapID and ("map " .. m.mapID) or (a and ("art " .. tostring(a.art) .. ", floor " .. tostring(a.floor or 1)
                      .. " of " .. tostring(a.floors or 1))) or tostring(m.zoneKey or "") }
  if m.kind ~= "map" then
    out[#out + 1] = { kind = "empty", left = m.why or "", entrance = m.entrance }
    return out
  end
  local cw, ch = self.canvas.kW, self.canvas.kH
  out[#out + 1] = { kind = "art", tiles = #m.tiles, w = cw, h = ch, left = a and "Map art (by path)" or "Map art",
                    first = m.tiles[1] and m.tiles[1].file or nil,
                    right = #m.tiles .. " tiles, " .. m.layer.w .. " x " .. m.layer.h .. ", drawn " ..
                      math.floor(cw + 0.5) .. " x " .. math.floor(ch + 0.5) }
  local pc = m.pieceCounts or {}
  out[#out + 1] = { kind = "reveal", pieces = #m.pieces, tiles = #m.revealTiles, counts = pc, hoverOnly = m.hoverOnly,
                    left = "Map pieces",
                    right = string.format("%d (%d shipped, %d recorded, %d seen now)", #m.pieces, pc.shipped or 0,
                      pc.recorded or 0, pc.live or 0) }
  if m.note then out[#out + 1] = { kind = "note", left = m.note } end
  for _, a in ipairs(m.children) do
    out[#out + 1] = { kind = "zone", key = a.key, map = a.id, count = a.count, rect = a.rect, left = a.name,
                      right = a.count or "" }
  end
  for _, h in ipairs(m.hubs) do
    out[#out + 1] = { kind = "hub", key = h.key, x = h.x, y = h.y, givers = #h.givers, left = h.name,
                      right = #h.givers .. (#h.givers == 1 and " giver" or " givers") .. ", " .. fmt(h.x) .. ", " .. fmt(h.y),
                      highlight = self.highlight == h.key or nil }
    for _, g in ipairs(h.givers) do
      out[#out + 1] = { kind = "giver", key = g.key, hub = h.key, x = g.x, y = g.y, tone = g.tone,
                        quests = #g.quests, left = "  " .. g.name,
                        right = #g.quests .. (#g.quests == 1 and " quest" or " quests") .. ", " .. fmt(g.x) .. ", " .. fmt(g.y),
                        highlight = (self.highlight == g.key or self.highlight == h.key) or nil }
    end
  end
  for _, p in ipairs(m.pins or {}) do
    local spots = spotsOf(p)
    out[#out + 1] = { kind = "pin", id = p.id, pinKind = p.kind, x = p.x, y = p.y, left = p.label .. " " .. (p.text or ""),
                      spots = #spots, points = spots,
                      right = #spots > 1 and (p.kind .. ", " .. #spots .. " spots") or (p.kind .. ", " .. fmt(p.x) .. ", " .. fmt(p.y)) }
  end
  if m.route then
    out[#out + 1] = { kind = "route", key = m.route.key, points = m.route.points, left = "Route of " .. tostring(m.route.name),
                      right = m.route.points .. " points" }
  end
  if m.spot then
    out[#out + 1] = { kind = "spot", x = m.spot.x, y = m.spot.y, left = "Entrance", right = fmt(m.spot.x) .. ", " .. fmt(m.spot.y) }
  end
  return out
end

