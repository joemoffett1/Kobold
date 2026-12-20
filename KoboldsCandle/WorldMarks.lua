-- Kobold's Candle: quest marks on the game's own map (notes/overlay-plan.md section 8, M1; notes/worldmarks.md).
-- Built 2026-11-19; seen working in game the same day (PLAN.md 7: marks and spots on a zone map, the frame levels).
-- Reworked after the reviews of 2026-11-19 (game-map.md GM1 to GM13, waveA-maps-tips.md; notes/worldmarks.md 10),
-- off-game tests only: nothing of that rework is seen in game.
--
-- Frames of ours, children of the map's canvas (as Pins.lua's flame pins). WHAT is drawn is Marks.lua's model (the
-- same one Candle's own map draws: givers, turn-ins, objective spots, layers, the tracked rule, the cap); this file
-- only places it. Every game call goes through WorldMap.lua's adapter.
--
-- Size on screen: each frame of ours is given the scale 1 / (the canvas scale), so every part of a mark (the art, the
-- dots, the padlock, the glyph, the count and its offset) keeps its size on screen at every zoom; its place is then
-- written in its own units (x / 100 x canvas width x canvas scale), as Blizzard's own map pins do (wow-ui-source,
-- MapCanvasMixin:SetPinPosition; not seen on Forever). A frame that refuses SetScale falls back to sizes divided by
-- the canvas scale (the parts with a minimum size then grow when zoomed out).
--
-- When work happens (review GM1): a signal from the map window (show, map change, quest event, a layer switched, the
-- quest opened or closed in Candle's window) only marks the model dirty; ONE refresh runs on the next frame
-- (NS.after(0)). A zoom or size change re-places the frames already drawn for the new scale on the next frame (no
-- model), and the model runs once the scale has been still for M.QUIET seconds (marks merge again by on-screen
-- distance then). The frame levels are read once per show (WorldMap.levels). Nothing runs per frame and nothing
-- while the map is closed. At most Marks.CAP frames, pooled: a refresh makes no new frame once the pool is large
-- enough. The right button passes through to the map (SetPassThroughButtons), never called in combat (GM2).
--
--   WorldMarks.refresh(why) -> placed (or nil, reason)   (the model, now)      WorldMarks.rescale() (frames only)
--   WorldMarks.stats() -> { work, rescales, created, givers, spots, pool, zone, why, passRight, pass = {...} }
--   WorldMarks.view = { givers = { drawn mark ... }, spots = { drawn spot ... }, zone, scale, size, model }   (tests)
--     view.routes = { { quest, colour, dots, cut, last, size } }: the escort routes drawn (ticket P2-032,
--     notes/escort.md): dots along the walk of the person a quest follows, on one frame of ours over the canvas,
--     in the quest's colour; a dot keeps its size on screen at every zoom. Where the person is is not drawn
--   WorldMarks.giverTip(drawn) / spotTip(drawn) -> tooltip rows    WorldMarks.click(drawn)
--   WorldMarks.hover(id | false)     a badge entered / left: Candle's window's state hears it (setHover, when present)
-- Since MARKS2 (2026-11-19, notes/worldmarks.md 11) an objective spot is a badge (Skin.badge: its quest's colour, a
-- sign for its kind), M.SPOT_PX on screen at every zoom, still on the spot level under the givers.
--   WorldMarks.openQuest()           the quest open in Candle's window while it is shown (its places show)
--   WorldMarks.watchWindow()         follow Candle's window's show / hide (Window.onShown, else a hook on its frame)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local M = type(NS.WorldMarks) == "table" and NS.WorldMarks or {}
NS.WorldMarks = M

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max = math.floor, math.max

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function WMp() return NS.WorldMap end
local function MK() return NS.Marks end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end

M.CAP = NS.Marks.CAP         -- frames in all (givers first)
M.MARK_PX = 22               -- a giver mark's size on screen, as on Candle's own map (Window.SIZE.markPx)
M.SPOT_PX = 17               -- an objective badge on screen with its rim (MARKS2; it was a 7 px dot), as Window.SPOT_PX
M.NUM_PX = 11                -- the count beside a mark (Skin.FACES.num)
M.HINT = "Click: show in Candle"
M.QUIET = 0.2                -- seconds the canvas scale must stay still before the marks merge again

local pool = {}                                     -- ONE pool for givers and spots: never more than M.CAP frames
local info = setmetatable({}, { __mode = "k" })     -- frame -> its parts and what it shows (never written on a frame)
local stats = { work = 0, rescales = 0, created = 0, givers = 0, spots = 0, zone = false, why = false }
local pass = { done = 0, refused = 0, waiting = 0, noCall = 0, unknown = 0 }   -- SetPassThroughButtons, per frame
M.view = { givers = {}, spots = {} }

local function passText()
  if pass.done + pass.refused + pass.waiting + pass.noCall == 0 then return "not tried" end
  if pass.done + pass.refused + pass.waiting == 0 then return "no such call" end
  local t = {}
  if pass.done > 0 then t[#t + 1] = "yes (" .. pass.done .. " frames)" end
  if pass.waiting > 0 then t[#t + 1] = pass.waiting .. " frames made in combat wait for its end" end
  if pass.refused > 0 then t[#t + 1] = "refused on " .. pass.refused .. " frames" end
  if pass.unknown > 0 then t[#t + 1] = "combat not known (InCombatLockdown missing): " .. pass.unknown .. " called anyway" end
  return table.concat(t, ", ")
end

function M.stats()
  return { work = stats.work, rescales = stats.rescales, created = stats.created, givers = stats.givers,
    spots = stats.spots, pool = #pool, zone = stats.zone or nil, why = stats.why or nil, passRight = passText(),
    pass = { done = pass.done, refused = pass.refused, waiting = pass.waiting, noCall = pass.noCall,
      unknown = pass.unknown } }
end

local hideRoutes        -- below: the escort routes' dots

local function hideAll()
  if hideRoutes then hideRoutes() end
  for _, f in ipairs(pool) do call(f, "Hide") if info[f] then info[f].drawn = false end end
  stats.givers, stats.spots = 0, 0
  M.view = { givers = {}, spots = {} }
end

local function tip(owner, rows) pcall(NS.Skin.tipShow, owner, rows) end
local function untip() pcall(NS.Skin.tipHide) end

---------------------------------------------------------------------------------------------------------------
-- The right button passes to the map: SetPassThroughButtons, out of combat only (review GM2)
---------------------------------------------------------------------------------------------------------------

-- true / false, or nil when the client has no InCombatLockdown (the API documentation's name; not seen on Forever)
local function inCombat()
  local fn = rawget(_G, "InCombatLockdown")
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn)
  if not ok then return nil end
  return v == true
end

local passWait = setmetatable({}, { __mode = "k" })   -- frames of ours made in combat, still to be given the call
local function passRight(b)
  local fn = b.SetPassThroughButtons
  if not isFn(fn) then pass.noCall = pass.noCall + 1 return end
  local c = inCombat()
  if c == true then
    if not passWait[b] then passWait[b] = true pass.waiting = pass.waiting + 1 end
    return
  end
  if passWait[b] then passWait[b] = nil pass.waiting = pass.waiting - 1 end
  if c == nil then pass.unknown = pass.unknown + 1 end
  if pcall(fn, b, "RightButton") then pass.done = pass.done + 1 else pass.refused = pass.refused + 1 end
end
-- the frames made in combat get the call once combat is over (PLAYER_REGEN_ENABLED, and at every refresh)
local function passLater()
  if pass.waiting <= 0 or inCombat() == true then return end
  local list = {}
  for b in pairs(passWait) do list[#list + 1] = b end
  for _, b in ipairs(list) do passRight(b) end
end
M.passLater = passLater

---------------------------------------------------------------------------------------------------------------
-- Frames (one pool; a frame is a giver mark or an objective spot as each refresh needs)
---------------------------------------------------------------------------------------------------------------

local function mouse(f, clicks)
  -- a giver takes the left button (the right passes to the map where the client lets it); a spot takes no click,
  -- only the hover (where the client has SetMouseClickEnabled; without it a spot takes no mouse at all)
  call(f, "EnableMouse", true)
  local okC = isFn(f.SetMouseClickEnabled) and pcall(f.SetMouseClickEnabled, f, clicks)
  if not okC and not clicks then call(f, "EnableMouse", false) end
  if okC and isFn(f.SetMouseMotionEnabled) then pcall(f.SetMouseMotionEnabled, f, true) end
end

local function frameAt(i, canvas)
  local f = pool[i]
  if f then return f end
  local ok, b = pcall(CreateFrame, "Button", nil, canvas)
  if not ok or not isTable(b) then return nil end
  stats.created = stats.created + 1
  WMp().own(b)                                       -- ours: not counted when the adapter looks for the game's top child
  local fi = { role = false, drawn = false, scaled = false }
  info[b] = fi
  fi.mark = NS.Skin.mark(b)
  call(fi.mark.frame, "SetPoint", "CENTER", b, "CENTER", 0, 0)
  fi.badge = NS.Skin.badge(b)                        -- an objective place's badge (MARKS2), drawn on the same frame
  fi.badge:Hide()
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  passRight(b)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      if fi.role == "giver" and fi.drawn then M.click(fi.drawn) end
    end)
    b:SetScript("OnEnter", function(me)
      if not fi.drawn then return end
      tip(me, fi.role == "giver" and M.giverTip(fi.drawn) or M.spotTip(fi.drawn))
      if fi.role == "spot" then M.hover(fi.drawn.quest) end
    end)
    b:SetScript("OnLeave", function()
      untip()
      if fi.role == "spot" then M.hover(false) end
    end)
  end
  pool[i] = b
  return b
end

local function asGiver(f)
  local fi = info[f]
  if fi.role == "giver" then return fi end
  fi.role = "giver"
  fi.badge:Hide()
  call(fi.mark.frame, "Show")
  mouse(f, true)
  return fi
end
local function asSpot(f)
  local fi = info[f]
  if fi.role == "spot" then return fi end
  fi.role = "spot"
  call(fi.mark.frame, "Hide")
  fi.badge:Show()
  mouse(f, false)
  return fi
end

-- The frame's own scale 1 / s, so its parts keep their size on screen. -> k: what an offset in canvas units is
-- multiplied by (s when scaled), and what a size on screen is multiplied by (1 when scaled, 1 / s when not)
local function scaleOf(f, s)
  local fi = info[f]
  if fi.noScale then return 1, 1 / s end
  if fi.scaled ~= s then
    local fn = f.SetScale
    local ok = isFn(fn) and pcall(fn, f, 1 / s)
    fi.scaled = ok and s or false
    if not ok then fi.noScale = true end
  end
  if fi.scaled == s then return s, 1 end
  return 1, 1 / s
end

local function putGiver(b, d, canvas, s)
  local fi = info[b]
  local off, sz = scaleOf(b, s)
  call(b, "ClearAllPoints")
  call(b, "SetSize", (M.MARK_PX + 4) * sz, (M.MARK_PX + 4) * sz)
  call(b, "SetPoint", "CENTER", canvas, "TOPLEFT", d.px * off, -d.py * off)
  d.how = fi.mark:Set(d.mark, d.colour, M.MARK_PX * sz)
  fi.mark:SetCount(d.count)
  NS.Skin.font(fi.mark.count, "num", M.NUM_PX * sz)   -- the count keeps its size on screen too
  d.size, d.frameScale = M.MARK_PX * sz, off == s and 1 / s or 1
end
local function putSpot(f, p, canvas, s)
  local fi = info[f]
  local off, sz = scaleOf(f, s)
  local px = M.SPOT_PX * sz
  call(f, "ClearAllPoints")
  call(f, "SetSize", px, px)
  call(f, "SetPoint", "CENTER", canvas, "TOPLEFT", p.px * off, -p.py * off)
  p.how = fi.badge:Set(p.kind, p.colour, px)
  p.at, p.unit = { p.px * off, -p.py * off }, sz      -- where its frame is, in its own units, for the grouping below
  p.size, p.frameScale = px, off == s and 1 / s or 1
end
-- (M1-230, the owner's chosen picture) The spots just placed, grouped as on Candle's own map: the nearby spots of
-- ONE objective are one badge and small plain dots, a dotted line from each dot to its badge (Marks.grouping). The
-- lengths are the frames' own units (screen units when the frames carry the canvas's scale). lv: the frame levels
-- (A.levels): a badge goes one above the small dots and their lines (lv.spot + 1; the givers start at lv.giver + 1),
-- told to a frame only when it changes (a rescale runs every frame of the game's own zoom).
local function groupSpots(spots, lv)
  local points, unit = {}, 1
  for i, p in ipairs(spots) do
    unit = p.unit or unit
    points[i] = { x = p.at and p.at[1] or 0, y = p.at and p.at[2] or 0,
      key = (p.initial and p.at) and MK().groupKey(p.quest, p.objective, p.kind) or nil,
      halfW = p.initial and #p.initial > 1 and NS.Skin.flagBox(M.SPOT_PX, #p.initial) / 2 or nil }
  end
  if #points == 0 then return end
  local fw, fh = NS.Skin.flagBox(M.SPOT_PX)
  local out = MK().grouping(points, { radius = 74, halfW = fw / 2, halfH = fh / 2, scale = unit })
  local low = isTable(lv) and type(lv.spot) == "number" and lv.spot or nil
  for i, p in ipairs(spots) do
    local fi = info[p.frame]
    if fi and fi.badge then
      fi.badge:Group(p.initial, out[i] or nil)
      local want = low and low + (out[i] and 0 or 1)
      if want and fi.spotLv ~= want then call(p.frame, "SetFrameLevel", want) fi.spotLv = want end
    end
  end
end

---------------------------------------------------------------------------------------------------------------
-- Escort routes (ticket P2-032): the dots of Marks.lua's model.routes. One frame of ours, a child of the canvas and
-- covering it, holds the dots as textures; it takes no mouse, so the map and the marks keep theirs. The frame is
-- not scaled, so a place is written in canvas units and a size on screen is divided by the canvas scale.
---------------------------------------------------------------------------------------------------------------

local routeHolder, routeCanvas, routePool = nil, nil, {}
local ROUTE_ART = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"

function hideRoutes()
  for _, t in ipairs(routePool) do call(t.rim, "Hide") call(t.dot, "Hide") end
  if routeHolder then call(routeHolder, "Hide") end
end

-- v: the view being drawn (v.model.routes); lv: the frame levels (nil on a rescale: the level stays). -> dots shown
local function drawRoutes(v, canvas, cw, ch, s, lv)
  local Mk = MK()
  local routes = isTable(v.model) and v.model.routes or nil
  v.routes = {}
  if not (isTable(routes) and #routes > 0 and isFn(Mk.routeDots)) then hideRoutes() return 0 end
  if not routeHolder or routeCanvas ~= canvas then
    local ok, h = pcall(CreateFrame, "Frame", nil, canvas)
    if not ok or not isTable(h) then return 0 end
    stats.created = stats.created + 1
    WMp().own(h)
    call(h, "SetAllPoints", canvas)
    if isFn(h.EnableMouse) then pcall(h.EnableMouse, h, false) end
    routeHolder, routeCanvas, routePool = h, canvas, {}
  end
  if lv then call(routeHolder, "SetFrameLevel", lv.spot) end     -- with the spots: under the givers and the pins
  local size, used = Mk.ROUTE_DOT / s, 0
  for _, r in ipairs(routes) do
    local from = used
    local dots, cut = Mk.routeDots(r, cw, ch, Mk.ROUTE_STEP / s, nil, Mk.ROUTE_DOTS - used)
    local c = isTable(r.colour) and r.colour or NS.Skin.C.gold
    for _, d in ipairs(dots) do
      used = used + 1
      local t = routePool[used]
      if not t then
        t = { rim = routeHolder:CreateTexture(nil, "ARTWORK", nil, 1), dot = routeHolder:CreateTexture(nil, "ARTWORK", nil, 2) }
        call(t.rim, "SetTexture", ROUTE_ART)
        call(t.rim, "SetVertexColor", 0, 0, 0, 0.7)
        call(t.dot, "SetTexture", ROUTE_ART)
        routePool[used] = t
      end
      call(t.dot, "SetVertexColor", c[1], c[2], c[3], 1)
      call(t.rim, "SetSize", size + 2 / s, size + 2 / s)
      call(t.dot, "SetSize", size, size)
      call(t.rim, "ClearAllPoints")
      call(t.dot, "ClearAllPoints")
      call(t.rim, "SetPoint", "CENTER", routeHolder, "TOPLEFT", d[1], -d[2])
      call(t.dot, "SetPoint", "CENTER", routeHolder, "TOPLEFT", d[1], -d[2])
      call(t.rim, "Show")
      call(t.dot, "Show")
    end
    v.routes[#v.routes + 1] = { quest = r.quest, colour = c, dots = used - from, cut = cut, last = r.last,
      first = dots[1], size = size, points = r.points, total = r.total }
  end
  for i = used + 1, #routePool do call(routePool[i].rim, "Hide") call(routePool[i].dot, "Hide") end
  call(routeHolder, "Show")
  return used
end
M.routeFrame = function() return routeHolder, routePool end

---------------------------------------------------------------------------------------------------------------
-- What to draw: Marks.lua's model
---------------------------------------------------------------------------------------------------------------

local function env()
  local P = NS.Panel
  if isTable(P) and isFn(P.env) then return P.env() end
  return {}
end

-- The quest open in Candle's window, while the window is shown: its places show on the game's map too.
function M.openQuest()
  local W = NS.Window
  if not isTable(W) then return nil end
  local st = W.state
  if not (isTable(st) and st.open == true and type(st.sel) == "number") then return nil end
  local f = isFn(W.frame) and W.frame() or nil
  local okS, s = false, nil
  if isTable(f) then okS, s = call(f, "IsShown") end
  if okS and s == true then return st.sel end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- Tooltips and the click (the model's lines; this map's hint and colours)
---------------------------------------------------------------------------------------------------------------

function M.ink(tone)
  local Sk = NS.Skin
  if tone == "dim" then return Sk.C.dim end
  if isTable(tone) then return tone end
  if type(tone) == "string" then return Sk.colour(tone) end
  return nil
end

function M.giverTip(d) return MK().ink(MK().giverTip(d, env(), M.HINT), M.ink) end
function M.spotTip(d) return MK().ink(MK().spotTip(d, env()), M.ink) end

-- A badge entered or left: the quest under the mouse goes to Candle's window's state (State.lua's setHover, another
-- work item's; scope "hover"), so its row lights when the window is open. Nothing without the command.
M.hovers = 0
function M.hover(id)
  local W = NS.Window
  local st = isTable(W) and W.state or nil
  if not (isTable(st) and type(st.setHover) == "function") then return false end
  M.hovers = M.hovers + 1
  return (pcall(st.setHover, st, id or false))
end

function M.click(d)
  local mk = { key = d.key, keys = d.keys, ids = d.ids, name = d.name, givers = d.givers }
  return WMp().openMarker(mk, d.zone)
end

---------------------------------------------------------------------------------------------------------------
-- The refresh (the model) and the re-placing for a new scale (frames only)
---------------------------------------------------------------------------------------------------------------

M.lastErr = false
local scaleSeq, seenSeq = 0, 0       -- scale changes heard / the one the last model run used
local function cannot(why, sayIt)
  hideAll()
  stats.why = why
  if sayIt then
    WMp().sayOnce("Candle cannot put its marks on the game's map (" .. why .. ").")
  end
  return nil, why
end

local function levelsNow(W, wm, canvas)
  if isFn(W.levels) then return W.levels(wm, canvas) end
  return W.adapter.levels(wm, canvas)
end

local function place(why)
  local W = WMp()
  local A = W.adapter
  if not W.on() then hideAll() stats.why = "switched off" return nil, "off" end
  local wm = A.wm()
  if not wm then return cannot("the map window is not there") end
  if not A.shown(wm) then return nil, "hidden" end            -- no work while the map is closed
  stats.work = stats.work + 1
  seenSeq = scaleSeq
  passLater()
  M.watchWindow()
  local canvas = A.canvas(wm)
  if not canvas then return cannot(W.has(wm, "GetCanvas") and "the map has no canvas" or "the map has no GetCanvas", true) end
  if not isFn(CreateFrame) then return cannot("no CreateFrame", true) end
  local cw, ch = A.size(canvas)
  if not cw then return cannot("the canvas is not laid out yet") end
  local e = env()
  local zone, map = A.zoneKey(e)
  if not zone then hideAll() stats.why, stats.zone = tostring(map), false return 0 end
  W.checkOther()
  local s = A.scale(wm, canvas)
  local lv = levelsNow(W, wm, canvas)                -- above the game's explored-area layer, under its group members
  local merge = floor((M.MARK_PX + 2) / s / cw * 100 * 100 + 0.5) / 100   -- map units, rounded (cache keys)
  local open = M.openQuest()
  local model = MK().build(zone, e, { merge = merge, layers = W.layers("game"), map = map, open = open,
    order = A.logOrder(), cap = M.CAP })
  if model.err then M.lastErr = model.err end
  local drawn = { givers = {}, spots = {}, zone = zone, map = map, scale = s, size = M.MARK_PX, merge = merge,
    levels = lv, open = open, model = model }
  local n, total = 0, #model.givers
  for _, mk in ipairs(model.givers) do
    local b = frameAt(n + 1, canvas)
    if not b then break end
    n = n + 1
    local fi = asGiver(b)
    local d = { key = mk.key, keys = mk.keys, x = mk.x, y = mk.y, px = mk.x / 100 * cw, py = mk.y / 100 * ch,
      mark = mk.mark, colour = mk.colour, count = mk.count, ids = mk.ids, name = mk.name, givers = mk.givers,
      hidden = mk.hidden, zone = zone, idx = mk.idx, frame = b, group = mk.group,  -- group: M1-094 (the hover's one line)
      gameMap = true }                                  -- (review L6) the game's map: no shelf there, the neutral words
    putGiver(b, d, canvas, s)
    -- over the spots, under the flame pins; the most useful (last) on top: the last 39 get their own level, any
    -- before them share the lowest (review GM8)
    call(b, "SetFrameLevel", lv.giver + max(1, 39 - (total - n)))
    fi.spotLv = nil                                  -- the frame's level as a spot is no longer what it has
    call(b, "Show")
    fi.drawn = d
    drawn.givers[#drawn.givers + 1] = d
  end
  stats.givers = n
  -- the objective spots of the held quests that show (the model already kept them to the tracked rule and the cap)
  local k = 0
  for _, p0 in ipairs(model.spots) do
    local f = frameAt(n + k + 1, canvas)
    if not f then break end
    local sf = asSpot(f)
    k = k + 1
    local p = { initial = model.initials and model.initials[p0.quest], x = p0.x, y = p0.y, name = p0.name, target = p0.target, quest = p0.quest, count = p0.count,
      colour = p0.colour, objective = p0.objective, kind = p0.kind, px = p0.x / 100 * cw, py = p0.y / 100 * ch,
      frame = f, badge = sf.badge, route = p0.route, recorded = p0.recorded,
      entrance = p0.entrance, seen = p0.seen,        -- a dungeon quest's mark at the door (Marks.spotsOf)
      tid = p0.tid, tkind = p0.tkind }               -- its objective: the hover asks the game's count (Marks.liveCount)
    putSpot(f, p, canvas, s)
    call(f, "Show")                                  -- its level comes with its group (groupSpots, below)
    sf.drawn = p
    drawn.spots[#drawn.spots + 1] = p
  end
  groupSpots(drawn.spots, lv)
  for i = n + k + 1, #pool do call(pool[i], "Hide") if info[pool[i]] then info[pool[i]].drawn = false end end
  stats.spots, stats.zone, stats.why = k, zone, why
  stats.routeDots = drawRoutes(drawn, canvas, cw, ch, s, lv)      -- the escort routes of the quests that show
  M.view = drawn
  return n + k
end

function M.refresh(why)
  local ok, r, r2 = pcall(place, why or "asked")
  if not ok then
    M.lastErr = tostring(r)
    hideAll()
    WMp().sayOnce("Candle's marks on the game's map failed: " .. tostring(r))
    return nil, tostring(r)
  end
  return r, r2
end

-- The canvas scale moved: the frames already drawn are re-placed for it (their scale and their offsets); the model
-- is not run (it runs once the scale is still, M.QUIET).
local function rescale()
  local W = WMp()
  local A = W.adapter
  local v = M.view
  if not W.on() or not v.zone then return nil end
  local wm = A.wm()
  if not wm or not A.shown(wm) then return nil end
  local canvas = A.canvas(wm)
  if not canvas then return nil end
  local cw, ch = A.size(canvas)
  if not cw then return nil end
  stats.rescales = stats.rescales + 1
  local s = A.scale(wm, canvas)
  for _, d in ipairs(v.givers or {}) do
    d.px, d.py = d.x / 100 * cw, d.y / 100 * ch
    if info[d.frame] and info[d.frame].drawn == d then putGiver(d.frame, d, canvas, s) end
  end
  local placed = {}
  for _, p in ipairs(v.spots or {}) do
    p.px, p.py = p.x / 100 * cw, p.y / 100 * ch
    if info[p.frame] and info[p.frame].drawn == p then
      putSpot(p.frame, p, canvas, s)
      placed[#placed + 1] = p
    end
  end
  groupSpots(placed, v.levels)
  if isTable(v.model) then stats.routeDots = drawRoutes(v, canvas, cw, ch, s, nil) end   -- the dots for the new scale
  v.scale = s
  return #(v.givers or {}) + #(v.spots or {})
end
function M.rescale()
  local ok, r = pcall(rescale)
  if not ok then M.lastErr = "rescale: " .. tostring(r) return nil end
  return r
end

---------------------------------------------------------------------------------------------------------------
-- Coalescing (review GM1): what the signals left dirty runs once, on the next frame
---------------------------------------------------------------------------------------------------------------

local dirty = { model = false, scale = false, why = false }
local flushPending, settlePending, settleSeq = false, false, -1
local PRIORITY = { show = 1, map = 2, settings = 3, quest = 4, ["open quest"] = 5 }

local function flush()
  flushPending = false
  if dirty.model then
    local why = dirty.why or "asked"
    dirty.model, dirty.scale, dirty.why = false, false, false
    M.refresh(why)
  elseif dirty.scale then
    dirty.scale = false
    M.rescale()
  end
end
local function soon()
  if flushPending then return end
  flushPending = true
  if not (isFn(NS.after) and NS.after(0, flush)) then flush() end   -- no timer: at once, as before
end
-- the model again once the scale has been still for M.QUIET seconds (a zoom eases over several frames)
local function settle()
  settlePending = false
  if settleSeq ~= scaleSeq then                      -- it moved again meanwhile: wait once more
    settleSeq = scaleSeq
    settlePending = true
    if not (isFn(NS.after) and NS.after(M.QUIET, settle)) then settlePending = false M.refresh("zoom") end
    return
  end
  if seenSeq ~= scaleSeq then M.refresh("zoom") end
end
local function settleLater()
  if settlePending then return end
  settleSeq = scaleSeq
  settlePending = true
  if not (isFn(NS.after) and NS.after(M.QUIET, settle)) then settlePending = false M.refresh("zoom") end
end

function M.mark(why)
  if why == "zoom" or why == "size" then
    scaleSeq = scaleSeq + 1
    dirty.scale = true
    settleLater()
  else
    dirty.model = true
    if not dirty.why or (PRIORITY[why] or 9) < (PRIORITY[dirty.why] or 9) then dirty.why = why end
  end
  soon()
end

WMp().listen(function(why)
  if why == "hide" then                    -- our frames are the canvas's children: they hide with the map
    dirty.model, dirty.scale, dirty.why = false, false, false
    return
  end
  M.mark(why)
end)

-- The quest opened or closed in Candle's window, or the window shown or hidden (review MT5): the open quest's places
-- follow on the game's map (only while it is shown; a refresh does nothing while it is closed).
local lastOpen = false
local function openChanged()
  local now = M.openQuest() or false
  if now == lastOpen then return end
  lastOpen = now
  if WMp().adapter.shown() then M.mark("open quest") end
end
M.openChanged = openChanged

local watched = false
function M.watchWindow()
  if watched then return watched end
  local W = NS.Window
  if not isTable(W) then return false end
  if isFn(W.onShown) then                                  -- the window's own notice (Window.lua), when it has one
    if pcall(W.onShown, function() openChanged() end) then watched = "onShown" return watched end
  end
  local f = isFn(W.frame) and W.frame() or nil             -- else a hook on its frame (a frame of ours)
  if isTable(f) and isFn(f.HookScript) then
    local a = pcall(f.HookScript, f, "OnShow", function() openChanged() end)
    local b = pcall(f.HookScript, f, "OnHide", function() openChanged() end)
    if a and b then watched = "hooks" return watched end
  end
  return false
end

do
  local W = NS.Window
  if isTable(W) and isTable(W.state) and isFn(W.state.listen) then
    W.state:listen(function()
      M.watchWindow()
      openChanged()
    end)
  end
  M.watchWindow()
  if isFn(NS.onStart) then pcall(NS.onStart, function() M.watchWindow() end) end
  if isFn(NS.on) then pcall(NS.on, "PLAYER_REGEN_ENABLED", function() passLater() end) end
end
