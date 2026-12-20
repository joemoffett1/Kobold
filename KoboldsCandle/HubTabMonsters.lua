-- Kobold's Candle: the Monsters tab of the hub's shelf, design A "picture tiles" (the owner's pick of 2026-12-14;
-- docs/work/kobolds-compendium/prototype/tools/shots/shelf_monsters_A_*.png). DRAWING: the tab's own body under the
-- map (notes/hub-shelf.md "Bodies"); the logic is HubTabMonstersData.lua. notes/hub-tab-monsters.md. NOT SEEN IN GAME.
--
--   a bar: four sort chips at the left (quests, level, kind and gold per kill), a one-line key at the right
--   a grid of tiles, whole rows only, scrolled by the wheel a row a notch: the monster's FIGURE (a model frame of ours,
--     only when the game has that creature loaded) or the ICON OF ITS KIND; its level range top left in the game's
--     difficulty colour for the character, "x45" (its places on this map) top right, a yellow badge "4/15" when a held
--     quest needs it (green once that objective is done), ELITE / RARE with a gold / silver edge, its name on a strip
--   one small line at the foot: what is not listed, as counts
-- A click on a tile is a click on a monster row (NS.HubShelf.pickFromBody: its places on the map, its page at the
-- side); the picked tile is lit (NS.HubShelf.isPickedInBody).
--
-- The figures (notes/faces.md: seen in game 2026-11-26, a model frame of ours draws; SetCreature(npc) draws a creature
-- the game has loaded and nothing otherwise; GetModelFileID() one second later tells the two apart). NOT known: many
-- model frames at once. So: a model frame only for a VISIBLE tile, made the first time that tile needs one (never
-- more than the tiles shown), ONE SetCreature a frame, the answer per creature kept; a tile shows its kind icon until
-- its figure is known to have drawn. The work is done by this body's own frame's OnUpdate, set only while asks are
-- pending and cleared when none are (a hidden frame's OnUpdate does not run; hide() clears it too). Not the shelf's
-- `busy`: that would re-read the shelf's model and the quests' counts every frame for a one-line check.
-- /candle hub figures on | off (WindowEntry.lua): off = no model frame is ever made; every tile shows its kind icon.
--
--   HubTabMonsters.build / layout / paint / hide      the body (registered as NS.HubShelfBodies.mob at load)
--   HubTabMonsters.figuresOn() / setFigures(on)       the switch (settings.hubFigures, on when not saved)
--   HubTabMonsters.figuresCommand(rest) -> text       the slash word's answer
--   HubTabMonsters.pump(frame)                        one frame of the figures' work (the OnUpdate; tests)
--   HubTabMonsters.press(frame, i) / scroll(frame, d) / setOrder(frame, key)   what the mouse does (tests, scenes)
--   HubTabMonsters.view(frame)                        what is drawn, for tests and pictures
--   HubTabMonsters.stats                              work counted: models made, SetCreature calls, checks, the
--                                                     most asks in one frame, model reads, kind reads per paint
--   HubTabMonsters.figure(id) -> "drawn" | "absent" | nil      what is known of a creature's figure
--   HubTabMonsters.clock                              the clock (GetTime); tests replace it

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local T = NS.HubTabMonsters or {}
NS.HubTabMonsters = T

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function D() return NS.HubTabMonstersData end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guard(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok
end

-- name: the name strip's height; icon: the kind icon's side; wait: seconds between SetCreature and the question;
-- perFrame: SetCreature calls a frame; chipPadX / chipPadY: a chip's room around its label; gap: between chips
-- figMax (review SM2): the most model frames ever made, the default size's 21 tiles, whatever the window's size (many
-- model frames at once is NOT known): the tiles past it in a larger window keep their kind icon.
T.SIZE = { name = 16, icon = 30, wait = 1, perFrame = 1, figMax = 21, chipPadX = 6, chipPadY = 3, chipGap = 5, markGap = 4, markW = 5, keyPad = 8,
  thumb = 2 }
T.WAIT_KIND = "Sorting by kind..."
T.WAIT_GOLD = "Estimating gold per kill..."
T.NO_FIGURE = "No figure: the game has not loaded this monster (its kind's icon instead)."
T.FIGURES_OFF = "Figures are off (/candle hub figures on)."
T.KEY_LONG = { "your quest needs it", "gold edge", "elite", "silver edge", "rare" }
T.KEY_SHORT = { "your quest", "gold", "elite", "silver", "rare" }
T.stats = { models = 0, sets = 0, checks = 0, mostAsks = 0, modelReads = 0, paints = 0, kindReads = 0 }

---------------------------------------------------------------------------------------------------------------
-- The switch and what is known of each creature's figure (for the session)
---------------------------------------------------------------------------------------------------------------

local figs = {}                 -- npc id -> "drawn" | "absent" (absent: asked again the next time the body shows)
local memFigures = nil          -- the switch with no saved settings
local bodies = setmetatable({}, { __mode = "k" })   -- frame -> o

function T.figure(id) return figs[id] end
function T.forgetFigures() figs = {} end

local function settings()
  if not isFn(NS.settings) then return nil end
  local ok, s = pcall(NS.settings)
  return ok and isTable(s) and s or nil
end
function T.figuresOn()
  local s = settings()
  if s then
    if type(s.hubFigures) == "boolean" then return s.hubFigures end
    return true
  end
  if memFigures ~= nil then return memFigures end
  return true
end

T.clock = function()
  local fn = rawget(_G, "GetTime")
  if not isFn(fn) then return nil end
  local ok, t = pcall(fn)
  return (ok and type(t) == "number") and t or nil
end

---------------------------------------------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------------------------------------------

local function frame(kind, parent)
  local ok, f = pcall(CreateFrame, kind, nil, parent)
  if ok and isTable(f) then return f end
  return nil
end
local function rect(parent, c, layer, sub, a) return Skin().rect(parent, c, layer, sub, a) end

local function hexOf(c)
  return ("%02x%02x%02x"):format(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end
local function paintText(word, c) return "|cff" .. hexOf(c) .. word .. "|r" end

-- The colour of a tooltip line's key (HubTabMonstersData.tip): the hub's tokens; a level colour key by Skin.colour
local function tipColour(key)
  local C = Skin().C
  local map = { title = C.hubTitle, text = C.hubText, dim = C.hubDim, need = C.hubYellow, done = C.hubGreen }
  if map[key] then return map[key] end
  if type(key) == "string" and Skin().QCOLOUR[key] then return Skin().colour(key) end
  return C.hubText
end

-- a chip: its label placed, the chip drawn around it (no width estimated)
local function chip(o, parent, key, text)
  local Sk, C, Z = Skin(), Skin().C, T.SIZE
  local b = frame("Button", parent)
  local fs = Sk.text(b, "chip")
  call(fs, "SetText", text)
  call(b, "SetPoint", "TOPLEFT", fs, "TOPLEFT", -Z.chipPadX, Z.chipPadY)
  call(b, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", Z.chipPadX, -Z.chipPadY)
  local bg = rect(b, C.hubChip, "BACKGROUND")
  call(bg, "SetAllPoints", b)
  local edge = Sk.edge(b, C.hubLine)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      guard("the Monsters tab: a sort chip", T.setOrder, o.frame, key)
    end)
  end
  local c = { key = key, b = b, fs = fs, room = 0 }
  -- the sort triangle of the chosen chip: three rects of ours after its words (M1-236: it was the sign U+25B2 /
  -- U+25BC written into the label, which the small face has no letter for)
  c.arrow = {}
  for i = 1, 3 do
    c.arrow[i] = rect(b, C.hubOnAccent, "ARTWORK")
    call(c.arrow[i], "Hide")
  end
  function c.paint(on)
    Sk.fill(bg, on and C.hubAccent or C.hubChip)
    Sk.edgeColour(edge, on and C.hubAccent or C.hubLine)
    Sk.ink(fs, on and C.hubOnAccent or C.hubDim)
    c.on = on
  end
  c.paint(false)
  return c
end

-- a small filled label drawn around its text (the quest badge, the rank word)
local function pill(parent, role, fill, fillA)
  local Sk = Skin()
  local f = frame("Frame", parent)
  local fs = Sk.text(f, role)
  local bg = rect(f, fill, "BACKGROUND", nil, fillA)
  call(bg, "SetPoint", "TOPLEFT", fs, "TOPLEFT", -3, 1)
  call(bg, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", 3, -1)
  return { f = f, fs = fs, bg = bg }
end

---------------------------------------------------------------------------------------------------------------
-- A tile (pooled: one per place in the grid, never more than the tiles shown)
---------------------------------------------------------------------------------------------------------------

local function newTile(o, i)
  local Sk, C, Z = Skin(), Skin().C, T.SIZE
  local b = frame("Button", o.grid)
  local s = { i = i, b = b }
  s.bg = rect(b, C.hubCard, "BACKGROUND")
  call(s.bg, "SetAllPoints", b)
  -- the picture: its ground, the kind icon (with a dark rim and a faint ring, so the icon reads as chosen, not
  -- missing), and the model frame above it
  s.pic = frame("Frame", b)
  call(s.pic, "SetPoint", "TOPLEFT", b, "TOPLEFT", 1, -1)
  call(s.pic, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -1, -1)
  s.picBg = rect(s.pic, C.hubPanel, "BACKGROUND")
  call(s.picBg, "SetAllPoints", s.pic)
  s.kind = Sk.kind(s.pic)
  call(s.kind.frame, "SetPoint", "CENTER", s.pic, "CENTER", 0, 0)
  s.rim = Sk.edge(s.kind.frame, C.hubTrack, "OVERLAY")
  s.ring = frame("Frame", s.pic)
  call(s.ring, "SetPoint", "TOPLEFT", s.kind.frame, "TOPLEFT", -2, 2)
  call(s.ring, "SetPoint", "BOTTOMRIGHT", s.kind.frame, "BOTTOMRIGHT", 2, -2)
  Sk.edge(s.ring, C.hubLine2, "BORDER")
  -- what stands over the picture and the figure: a frame of its own, levelled above the model frame
  s.over = frame("Frame", b)
  call(s.over, "SetAllPoints", b)
  call(s.over, "EnableMouse", false)
  s.level = Sk.text(s.over, "num", C.hubText)
  call(s.level, "SetPoint", "TOPLEFT", s.pic, "TOPLEFT", 3, -2)
  s.count = Sk.text(s.over, "num", C.hubLegendText)
  call(s.count, "SetPoint", "TOPRIGHT", s.pic, "TOPRIGHT", -3, -2)
  call(s.count, "SetJustifyH", "RIGHT")
  s.gold = pill(s.over, "badge", C.hubLegend, Sk.HUB_ALPHA.hubLegend)
  Sk.ink(s.gold.fs, C.hubGold)
  call(s.gold.fs, "SetPoint", "TOP", s.pic, "TOP", 0, -2)
  s.badge = pill(s.over, "badge", C.hubYellow)
  call(s.badge.fs, "SetPoint", "BOTTOMLEFT", s.pic, "BOTTOMLEFT", 5, 3)
  s.rank = pill(s.over, "badge", C.hubLegend, Sk.HUB_ALPHA.hubLegend)
  call(s.rank.fs, "SetPoint", "BOTTOMRIGHT", s.pic, "BOTTOMRIGHT", -5, 3)
  s.strip = rect(s.over, C.hubCard, "BACKGROUND")
  call(s.strip, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
  call(s.strip, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  call(s.strip, "SetHeight", Z.name)
  s.rule = rect(s.over, C.hubLine2, "BORDER")
  call(s.rule, "SetPoint", "BOTTOMLEFT", s.strip, "TOPLEFT", 0, 0)
  call(s.rule, "SetPoint", "BOTTOMRIGHT", s.strip, "TOPRIGHT", 0, 0)
  call(s.rule, "SetHeight", 1)
  -- the name: anchored on both sides of its strip, the game cuts it with its ellipsis (whole in the tooltip)
  s.name = Sk.text(s.over, "line", C.hubText)
  call(s.name, "SetPoint", "LEFT", s.strip, "LEFT", 3, 0)
  call(s.name, "SetPoint", "RIGHT", s.strip, "RIGHT", -3, 0)
  call(s.name, "SetJustifyH", "CENTER")
  -- the edge (elite gold, rare silver, hover and pick gold) and the pick's second, inner edge
  s.edge = Sk.edge(s.over, C.hubLine2, "OVERLAY")
  s.inner = frame("Frame", s.over)
  call(s.inner, "SetPoint", "TOPLEFT", s.over, "TOPLEFT", 1, -1)
  call(s.inner, "SetPoint", "BOTTOMRIGHT", s.over, "BOTTOMRIGHT", -1, 1)
  Sk.edge(s.inner, C.hubGold, "OVERLAY")
  call(s.inner, "Hide")
  -- frame levels: the picture, the model frame two above it, the texts over both
  local okL, lv = call(b, "GetFrameLevel")
  lv = (okL and type(lv) == "number") and lv or 1
  s.lv = lv
  call(s.pic, "SetFrameLevel", lv + 1)
  call(s.kind.frame, "SetFrameLevel", lv + 2)
  call(s.over, "SetFrameLevel", lv + 4)
  call(s.inner, "SetFrameLevel", lv + 5)
  call(b, "EnableMouse", true)
  call(b, "EnableMouseWheel", true)
  -- (M1-096) the right button too: a right-click opens the wiki menu (Open wiki page, Copy name); the left one is unchanged
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  local WM = NS.WikiMenu
  if isTable(WM) and isFn(WM.tag) then WM.tag(b, function() return T.subjectOf(o, s) end) end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" then guard("the Monsters tab: a tile's menu", T.menu, o.frame, s.i) return end
      if button ~= nil and button ~= "LeftButton" then return end
      guard("the Monsters tab: a tile", T.press, o.frame, s.i)
    end)
    b:SetScript("OnEnter", function() guard("the Monsters tab: a tile's tooltip", T.enter, o, s) end)
    b:SetScript("OnLeave", function() guard("the Monsters tab: a tile's tooltip", T.leave, o, s) end)
    b:SetScript("OnMouseWheel", function(_, d) guard("the Monsters tab: the wheel", T.scroll, o.frame, -(tonumber(d) or 0)) end)
  end
  call(b, "Hide")
  return s
end

-- the tile's edge and fill for its rank, the mouse and the pick
local function paintEdge(o, s)
  local Sk, C = Skin(), Skin().C
  local t = s.tile
  local c = C.hubLine2
  if t and t.rank then c = t.rank.edge == "silver" and C.hubQ1 or C.hubGold end
  if s.hover or s.picked then c = C.hubGold end
  Sk.edgeColour(s.edge, c)
  call(s.inner, s.picked and "Show" or "Hide")
  Sk.fill(s.strip, s.picked and C.hubPanel2 or C.hubCard)
  Sk.ink(s.name, s.picked and C.hubGold or C.hubText)
end

-- the kind icon: the creature's family, else its type, else the neutral one (Skin's "creature:" keys)
local function kindKey(id)
  local d = D()
  local k = d and d.kindOf(id) or nil
  return k and ("creature:" .. k.key) or "creature:none", k
end

-- (review SM1) The kind icons are the original game's file names, NOT in PLAN.md. After a file is set, the texture is
-- read back (GetTextureFileID, else GetTexture, under pcall); an answer of nil, "" or 0 means the client took no file:
-- that key falls back to the neutral icon for the session. NOT KNOWN: whether Forever answers nil for a missing file
-- (a client may keep the path it was given and draw a green square all the same): the names stay on the checklist.
local badIcon = {}
T.badIcons = badIcon
local function iconTook(tex)
  if not isTable(tex) then return true end
  local answered = false
  for _, m in ipairs({ "GetTexture", "GetTextureFileID" }) do
    if isFn(tex[m]) then
      local ok, v = pcall(tex[m], tex)
      if ok then
        answered = true
        if v ~= nil and v ~= "" and v ~= 0 and v ~= false then return true end
      end
    end
  end
  return not answered                                    -- no answer at all: nothing to judge by, the icon stays
end
function T.setIcon(s, key, size)
  if badIcon[key] then key = "creature:none" end
  local how = s.kind:Set(key, size)
  if key ~= "creature:none" and type(how) == "string" and how:find("^file:") and not iconTook(s.kind.tex) then
    badIcon[key] = true
    key = "creature:none"
    s.kind:Set(key, size)
  end
  return key
end

---------------------------------------------------------------------------------------------------------------
-- The figures
---------------------------------------------------------------------------------------------------------------

local function showIcon(s, on)
  call(s.kind.frame, on and "Show" or "Hide")
  call(s.ring, on and "Show" or "Hide")
end

local function modelOff(s)
  if s.model then
    call(s.model, "ClearModel")      -- (fix round) a pooled frame keeps no creature: none can show on its next Show
    call(s.model, "Hide")
  end
  s.fig, s.askedAt = nil, nil
end

local function figuresWork(o)
  for _, s in ipairs(o.slots) do
    if s.shown and s.want ~= nil and s.i <= T.SIZE.figMax and (s.fig == nil or s.fig == "asked") then return true end
  end
  return false
end

local function startPump(o)
  if o.pumping or not isFn(o.frame.SetScript) then return end
  o.pumping = true
  o.frame:SetScript("OnUpdate", function()
    local ok, err = pcall(T.pump, o.frame)
    if not ok then
      caught("the Monsters tab's figures", err)
      o.pumping = false
      call(o.frame, "SetScript", "OnUpdate", nil)
    end
  end)
end
local function stopPump(o)
  if not o.pumping then return end
  o.pumping = false
  call(o.frame, "SetScript", "OnUpdate", nil)
end

-- the model frame of a slot, made the first time it is wanted; nil when the client makes none (kept, not retried)
local function modelOf(o, s)
  if s.model or s.noModel then return s.model end
  if not T.figuresOn() then return nil end
  if s.i > T.SIZE.figMax then return nil end
  local f = frame("PlayerModel", s.pic)
  if not f then s.noModel, o.why = true, "this client makes no model frame" return nil end
  T.stats.models = T.stats.models + 1
  call(f, "SetPoint", "TOPLEFT", s.pic, "TOPLEFT", 1, -1)
  call(f, "SetPoint", "BOTTOMRIGHT", s.pic, "BOTTOMRIGHT", -1, 1)
  call(f, "EnableMouse", false)
  call(f, "SetFrameLevel", s.lv + 3)
  call(f, "Hide")
  s.model = f
  return f
end

-- One frame of the figures' work: the asks a second old are answered, then at most SIZE.perFrame new asks.
function T.pump(frameArg)
  local o = bodies[frameArg]
  if not o then return end
  local now = T.clock()
  if now == nil then o.why = "this client has no clock" stopPump(o) return end
  if not T.figuresOn() then stopPump(o) return end
  local Z = T.SIZE
  for _, s in ipairs(o.slots) do
    if s.fig == "asked" and s.askedAt and now - s.askedAt >= Z.wait then
      T.stats.checks = T.stats.checks + 1
      local file = nil
      if s.model and isFn(s.model.GetModelFileID) then
        local ok, v = pcall(s.model.GetModelFileID, s.model)
        if ok and type(v) == "number" and v > 0 then file = v end
      end
      if file then
        figs[s.want] = "drawn"
        s.fig = "shown"
        showIcon(s, false)
      else
        figs[s.want] = "absent"
        modelOff(s)
        s.fig = "absent"
        showIcon(s, true)
      end
    end
  end
  local asks = 0
  for _, s in ipairs(o.slots) do
    if asks >= Z.perFrame then break end
    if s.shown and s.want ~= nil and s.fig == nil and figs[s.want] ~= "absent" and s.i <= Z.figMax then
      local m = modelOf(o, s)
      if not m then s.fig = "absent" showIcon(s, true) break end
      asks = asks + 1
      T.stats.sets = T.stats.sets + 1
      call(m, "ClearModel")
      call(m, "Show")
      local set = isFn(m.SetCreature) and pcall(m.SetCreature, m, s.want)
      if not set then
        o.why = "this client's model frame took no creature"
        figs[s.want] = "absent"
        modelOff(s)
        s.fig = "absent"
      elseif figs[s.want] == "drawn" then
        s.fig = "shown"                                  -- drawn before: shown at once, no second check
        showIcon(s, false)
      else
        s.fig, s.askedAt = "asked", now
      end
    end
  end
  if asks > T.stats.mostAsks then T.stats.mostAsks = asks end
  if not figuresWork(o) then stopPump(o) end
end

-- a slot shows another creature (or none): its figure goes; the new one is asked for by the pump
local function assignFigure(o, s, id)
  if s.want == id and s.fig ~= nil then return end
  if s.want ~= id or s.fig == "asked" then
    modelOff(s)
    showIcon(s, true)
  end
  s.want = id
  if id == nil or not T.figuresOn() then return end
  if figs[id] == "absent" then s.fig = "absent" return end
  s.fig = nil
  startPump(o)
end

function T.setFigures(on)
  on = on == true
  local s = settings()
  if s then s.hubFigures = on else memFigures = on end
  for _, o in pairs(bodies) do
    for _, sl in ipairs(o.slots) do
      if sl.model then call(sl.model, "ClearModel") end
      modelOff(sl)
      showIcon(sl, true)
      local id = sl.want
      sl.want = nil
      if on and sl.shown then assignFigure(o, sl, id) end
    end
    if not on and not (o.gold and o.gold.pos) then stopPump(o) end
  end
  return on
end

function T.figuresCommand(rest)
  local v = (type(rest) == "string" and rest or ""):lower():match("^%s*(%a*)")
  if v == "on" or v == "off" then T.setFigures(v == "on") end
  local made = T.stats.models
  return "hub figures: " .. (T.figuresOn() and "on" or "off") .. " (/candle hub figures on | off; monster figures on the "
    .. "Monsters tab under the map; " .. made .. " model frame" .. (made == 1 and "" or "s") .. " made this session)."
end

---------------------------------------------------------------------------------------------------------------
-- The body
---------------------------------------------------------------------------------------------------------------

function T.build(parent, host)
  local Sk, C = Skin(), Skin().C
  local f = frame("Frame", parent)
  local o = { frame = f, host = host, slots = {}, first = 0, view = {}, chips = {} }
  bodies[f] = o
  call(f, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
  -- the bar
  o.bar = frame("Frame", f)
  call(o.bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(o.bar, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", 0, 0)
  local d = D()
  call(o.bar, "SetHeight", d.SIZE.bar)
  local prev = nil
  for _, key in ipairs(d.ORDERS) do
    local c = chip(o, o.bar, key, d.ORDER_LABEL[key])
    if prev then call(c.fs, "SetPoint", "LEFT", prev.fs, "RIGHT", T.SIZE.chipPadX * 2 + T.SIZE.chipGap, 0)
    else call(c.fs, "SetPoint", "LEFT", o.bar, "LEFT", d.SIZE.padX + T.SIZE.chipPadX, 0) end
    o.chips[#o.chips + 1] = c
    prev = c
  end
  o.keyFs = Sk.text(o.bar, "small", C.hubDim)
  call(o.keyFs, "SetJustifyH", "RIGHT")
  o.sample = pill(o.bar, "badge", C.hubYellow)
  Sk.ink(o.sample.fs, C.hubOnAccent)
  call(o.sample.fs, "SetText", "0/2")
  -- the grid: the tiles' parent, the wheel
  o.grid = frame("Frame", f)
  call(o.grid, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -d.SIZE.bar)
  call(o.grid, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(o.grid, "EnableMouseWheel", true)
  if isFn(o.grid.SetScript) then
    o.grid:SetScript("OnMouseWheel", function(_, dd) guard("the Monsters tab: the wheel", T.scroll, f, -(tonumber(dd) or 0)) end)
  end
  -- the one line under the tiles (or the wait / empty line in their place): whole in its tooltip when cut
  o.noteBox = frame("Frame", o.grid)
  o.noteFs = Sk.text(o.noteBox, "small", C.hubDim)
  call(o.noteFs, "SetAllPoints", o.noteBox)
  call(o.noteBox, "EnableMouse", true)
  if isFn(o.noteBox.SetScript) then
    o.noteBox:SetScript("OnEnter", function()
      if o.view.note then pcall(Sk.tipShow, o.noteBox, { { text = o.view.note, colour = C.hubText } }) end
    end)
    o.noteBox:SetScript("OnLeave", function() pcall(Sk.tipHide) end)
  end
  call(o.noteBox, "Hide")
  -- a thin thumb at the right edge when there are more rows than shown
  o.thumb = rect(o.grid, C.hubLine, "ARTWORK")
  call(o.thumb, "Hide")
  o.L = d.layout(900, 218)
  call(f, "Show")
  return f
end

-- the key at the right of the bar: By kind's kinds, else the legend (a sample badge, gold elite, silver rare); the
-- long words when they fit by the client's measure, the short ones, else the words alone cut by the game
local function placeKey(o, info)
  local Sk, C, d, Z = Skin(), Skin().C, D(), T.SIZE
  local right = o.L.w - d.SIZE.padX - (o.findW or 0)   -- (M1-088) the shelf's search box at the bar's right end
  local chipsEnd = d.SIZE.padX
  for i, c in ipairs(o.chips) do
    chipsEnd = chipsEnd + Sk.textWidth(c.fs, "chip") + Z.chipPadX * 2 + (i > 1 and Z.chipGap or 0) + (c.room or 0)
  end
  local room = right - chipsEnd - Z.keyPad
  call(o.keyFs, "ClearAllPoints")
  call(o.sample.f, "Hide")
  call(o.sample.bg, "Hide")
  call(o.sample.fs, "Hide")
  local kinds = d.order() == "kind" and d.kindLine(info) or nil
  if kinds then
    call(o.keyFs, "SetPoint", "LEFT", o.bar, "LEFT", chipsEnd + Z.keyPad, 0)
    call(o.keyFs, "SetPoint", "RIGHT", o.bar, "RIGHT", -d.SIZE.padX - (o.findW or 0), 0)
    call(o.keyFs, "SetText", kinds)
    o.view.key = kinds
    return
  end
  local sampleW = Sk.textWidth(o.sample.fs, "badge") + 6 + 12
  local chosen, w = nil, 0
  for _, words in ipairs({ T.KEY_LONG, T.KEY_SHORT }) do
    local text = words[1] .. " \194\183 " .. paintText(words[2], C.hubGold) .. " " .. words[3] .. " \194\183 "
      .. paintText(words[4], C.hubQ1) .. " " .. words[5]
    call(o.keyFs, "SetText", text)
    w = Sk.textWidth(o.keyFs, "small")
    if w + sampleW <= room then chosen = text break end
  end
  if chosen then
    call(o.keyFs, "SetPoint", "RIGHT", o.bar, "RIGHT", -d.SIZE.padX - (o.findW or 0), 0)
    call(o.sample.fs, "ClearAllPoints")
    call(o.sample.fs, "SetPoint", "RIGHT", o.bar, "RIGHT", -d.SIZE.padX - (o.findW or 0) - w - 14, 0)
    call(o.sample.f, "Show")
    call(o.sample.bg, "Show")
    call(o.sample.fs, "Show")
  else
    -- no room for the whole short key: the words alone, cut by the game at the chips' end
    call(o.keyFs, "SetPoint", "LEFT", o.bar, "LEFT", chipsEnd + Z.keyPad, 0)
    call(o.keyFs, "SetPoint", "RIGHT", o.bar, "RIGHT", -d.SIZE.padX - (o.findW or 0), 0)
  end
  local _, t = call(o.keyFs, "GetText")
  o.view.key, o.view.keySample = t, chosen ~= nil
end

local function message(o, text)
  call(o.noteBox, "ClearAllPoints")
  call(o.noteBox, "SetPoint", "TOPLEFT", o.grid, "TOPLEFT", D().SIZE.padX + 2, -(D().SIZE.top + 2))
  call(o.noteBox, "SetPoint", "TOPRIGHT", o.grid, "TOPRIGHT", -D().SIZE.padX, -(D().SIZE.top + 2))
  call(o.noteBox, "SetHeight", D().SIZE.note)
  call(o.noteFs, "SetText", text)
  call(o.noteBox, "Show")
  o.view.message, o.view.note = text, text
end

local function hideTiles(o, from)
  for i = from, #o.slots do
    local s = o.slots[i]
    if s.shown then
      s.shown, s.tile = false, nil
      assignFigure(o, s, nil)
      call(s.b, "Hide")
    end
  end
end

-- The tiles from o.first, the note and the thumb. Price visible tiles unless sorted by gold.
local function place(o)
  local d, Sk, C, Z = D(), Skin(), Skin().C, T.SIZE
  local L = o.L
  local v = o.view
  v.tiles, v.message, v.note = {}, nil, nil
  call(o.noteBox, "Hide")
  call(o.thumb, "Hide")
  v.desc = d.descending()
  v.mark = v.desc and NS.WikiList.SORT_MARK.desc or NS.WikiList.SORT_MARK.asc
  local before = nil
  for _, c in ipairs(o.chips) do
    local on = c.key == d.order()
    local label = on and v.desc and c.key == "quest" and "Your quests last" or d.ORDER_LABEL[c.key]
    call(c.fs, "SetText", label)
    c.paint(on)
    -- the chosen chip is longer by its triangle's room; every chip stands against the one before it (anchors)
    c.room = on and (Z.markGap + Z.markW) or 0
    call(c.fs, "ClearAllPoints")
    if before then call(c.fs, "SetPoint", "LEFT", before.fs, "RIGHT", Z.chipPadX * 2 + Z.chipGap + before.room, 0)
    else call(c.fs, "SetPoint", "LEFT", o.bar, "LEFT", d.SIZE.padX + Z.chipPadX, 0) end
    call(c.b, "ClearAllPoints")
    call(c.b, "SetPoint", "TOPLEFT", c.fs, "TOPLEFT", -Z.chipPadX, Z.chipPadY)
    call(c.b, "SetPoint", "BOTTOMRIGHT", c.fs, "BOTTOMRIGHT", Z.chipPadX + c.room, -Z.chipPadY)
    for i, t in ipairs(c.arrow) do
      call(t, "ClearAllPoints")
      if on then
        -- 5, 3, 1 long from the top: it points down (the order reversed); 1, 3, 5: up
        local wd = v.desc and (Z.markW - 2 * (i - 1)) or (2 * i - 1)
        call(t, "SetSize", wd, 1)
        call(t, "SetPoint", "TOPLEFT", c.fs, "RIGHT", Z.markGap + (Z.markW - wd) / 2, 2 - i)
        call(t, "Show")
      else
        call(t, "Hide")
      end
    end
    before = c
  end
  placeKey(o, o.info)
  if o.wait then message(o, o.wait) hideTiles(o, 1) return end
  local list = o.list or {}
  if #list == 0 then message(o, o.empty or "") hideTiles(o, 1) return end
  local W = d.window(#list, L, o.first, o.foot)
  o.first, o.win = W.first, W
  v.first, v.rows, v.totalRows, v.cols = W.first, W.shownRows, W.totalRows, L.cols
  local n = 0
  local kinds0 = d.stats.kindReads
  local quotes = not o.gold and {} or nil
  for r = 0, W.shownRows - 1 do
    for c = 0, L.cols - 1 do
      local t = list[(W.first + r) * L.cols + c + 1]
      if t then
        n = n + 1
        local s = o.slots[n]
        if not s then s = newTile(o, n) o.slots[n] = s end
        s.tile, s.shown = t, true
        call(s.b, "ClearAllPoints")
        call(s.b, "SetPoint", "TOPLEFT", o.grid, "TOPLEFT", L.x0 + c * L.stepX, -(d.SIZE.top + r * L.stepY))
        call(s.b, "SetSize", L.tileW, L.tileH)
        call(s.pic, "SetHeight", max(8, L.tileH - Z.name - 2))
        local isz = min(Z.icon, max(12, L.tileH - Z.name - 14))
        local key = kindKey(t.id)
        key = T.setIcon(s, key, isz)
        call(s.level, "SetText", t.level or "")
        Sk.ink(s.level, t.colour and Sk.colour(t.colour) or C.hubText)
        call(s.count, "SetText", t.countText or "")
        local estimate = d.goldText(t, quotes)
        call(s.gold.fs, "SetText", estimate)
        call(s.gold.f, estimate ~= "" and "Show" or "Hide")
        if t.need then
          call(s.badge.fs, "SetText", t.need.text or "!")
          Sk.fill(s.badge.bg, t.need.done and C.hubGreen or C.hubYellow)
          Sk.ink(s.badge.fs, C.hubOnAccent)
          call(s.badge.f, "Show") call(s.badge.bg, "Show") call(s.badge.fs, "Show")
        else
          call(s.badge.f, "Hide") call(s.badge.bg, "Hide") call(s.badge.fs, "Hide")
        end
        if t.rank then
          call(s.rank.fs, "SetText", t.rank.word)
          Sk.ink(s.rank.fs, t.rank.edge == "silver" and C.hubQ1 or C.hubGold)
          call(s.rank.f, "Show") call(s.rank.bg, "Show") call(s.rank.fs, "Show")
        else
          call(s.rank.f, "Hide") call(s.rank.bg, "Hide") call(s.rank.fs, "Hide")
        end
        call(s.name, "SetText", t.name)
        local HS = NS.HubShelf
        s.picked = isTable(HS) and isFn(HS.isPickedInBody) and HS.isPickedInBody(o.frame, t.row) == true or false
        paintEdge(o, s)
        call(s.b, "Show")
        assignFigure(o, s, t.id)
        if s.fig ~= "shown" then showIcon(s, true) end
        v.tiles[n] = { key = t.key, id = t.id, name = t.name, level = t.level, colour = t.colour, count = t.countText, gold = estimate,
          badge = t.need and (t.need.text or "!") or nil, done = t.need and t.need.done or nil,
          rank = t.rank and t.rank.word or nil, picked = s.picked, icon = key, slot = n }
      end
    end
  end
  hideTiles(o, n + 1)
  T.stats.kindReads = d.stats.kindReads - kinds0
  -- the foot line, under the last row when the list is scrolled to its end
  if o.foot and W.noteRow then
    call(o.noteBox, "ClearAllPoints")
    call(o.noteBox, "SetPoint", "TOPLEFT", o.grid, "TOPLEFT", d.SIZE.padX + 2, -(d.SIZE.top + W.noteRow * L.stepY + 1))
    call(o.noteBox, "SetPoint", "TOPRIGHT", o.grid, "TOPRIGHT", -d.SIZE.padX, -(d.SIZE.top + W.noteRow * L.stepY + 1))
    call(o.noteBox, "SetHeight", d.SIZE.note)
    call(o.noteFs, "SetText", o.foot)
    call(o.noteBox, "Show")
    v.note = o.foot
  end
  -- the thumb: where the shown rows stand among all of them
  if W.totalRows > L.rows and L.rows > 0 then
    local gh = L.gridH - d.SIZE.top
    local all = W.maxFirst + L.rows
    local th = max(10, floor(gh * L.rows / all))
    local y = floor((gh - th) * (W.maxFirst > 0 and W.first / W.maxFirst or 0))
    call(o.thumb, "ClearAllPoints")
    call(o.thumb, "SetPoint", "TOPRIGHT", o.grid, "TOPRIGHT", -2, -(d.SIZE.top + y))
    call(o.thumb, "SetSize", T.SIZE.thumb, th)
    call(o.thumb, "Show")
    v.thumb = { y = y, h = th }
  else
    v.thumb = nil
  end
  v.shown = n
end

function T.layout(f, w, h)
  local o = bodies[f]
  if not o then return end
  o.L = D().layout(w, h)
  if o.painted then place(o) end
end

-- (M1-236) the small face taken late: the bar's key (its long or short words, by measure) and the chips were placed
-- with the fall back's widths. Every body that was painted places ITSELF again, with the tiles it last drew: its
-- host may never paint it again. Once for the file, over its bodies.
do
  local Sk = Skin()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function()
      for _, o in pairs(bodies) do if o.painted then place(o) end end
    end)
  end
end

-- the shelf's model for the Monsters tab (the rows as they are: notes/hub-shelf-data.md), read with the shelf's state
local function readModel(o, ctx)
  local H = NS.HubShelfData
  local host = isTable(ctx) and isTable(ctx.host) and ctx.host or o.host
  if not (isTable(H) and isFn(H.model)) then return nil end
  T.stats.modelReads = T.stats.modelReads + 1
  -- (M1-226) the shelf's repaint hands over the model it just built for this tab: not built a second time
  if isTable(ctx) and isTable(ctx.model) and ctx.model.tab == "mob" then return ctx.model end
  local ok, m = pcall(H.model, isTable(host) and host.state or nil, isTable(ctx) and ctx.env or nil, "mob")
  if not ok then caught("the Monsters tab (the shelf's model)", m) return nil end
  return isTable(m) and m or nil
end

-- the tiles of the last model read, in the chosen order; By kind waits (a slice a frame) for the kinds not read yet
local function rebuild(o)
  local d = D()
  local m = o.model
  o.wait, o.empty, o.list, o.info, o.foot = nil, nil, nil, nil, nil
  if not m then
    o.empty = (NS.HubShelfData and NS.HubShelfData.EMPTY and NS.HubShelfData.EMPTY.noZone) or ""
    return
  end
  if m.ready == false then o.wait = m.wait or "" return end
  local rows = isTable(m.rows) and m.rows or {}
  o.found = nil
  if o.find then
    -- (M1-088) the tab's own search: by name, and by kind (beast, undead...) once the kinds are read. The kinds not read
    -- yet are read a slice a frame by the same pump as By kind's, without a wait: the names' matches show at once
    local H = NS.HubShelfData
    local ready = d.kindsReady(rows)
    local out, n, of = H.narrow(rows, o.find, T.findTest(ready), "body:mob", ready and "kinds" or "names")
    o.found = { n = n, of = of }
    T.lastFound = o.found
    if not ready then o.findRows = rows startPump(o) else o.findRows = nil end
    m = setmetatable({ rows = out }, { __index = m })
    rows = out
  else
    o.findRows = nil
  end
  if d.order() == "kind" and not d.kindsReady(rows) then
    o.wait = T.WAIT_KIND
    o.kindRows = rows
    startPump(o)
    return
  end
  o.kindRows = nil
  o.list, o.info = d.tilesFor(m, o.env)
  if d.order() == "gold" then
    if not o.gold or o.gold.list ~= o.list then o.gold = { list = o.list, pos = 1, quotes = {} } end
    if o.gold.pos then o.wait = T.WAIT_GOLD startPump(o) end
  else
    o.gold = nil
  end
  o.empty = m.empty
  if o.found and o.found.n == 0 then o.empty = "" end   -- the shelf's own "nothing matches" line stands there
  o.foot = d.foot(m, o.list, o.L, o.env)
end

function T.paint(f, ctx)
  local o = bodies[f]
  if not o then return end
  T.stats.paints = T.stats.paints + 1
  local m = readModel(o, ctx)
  local zone = m and m.zone or (isTable(ctx) and ctx.zone) or nil
  if zone ~= o.zone then o.first = 0 end
  o.zone, o.model, o.env = zone, m, isTable(ctx) and isTable(ctx.env) and ctx.env or {}
  -- (M1-088) the shelf's search for this tab, and the room its box takes at the bar's right end
  o.find = isTable(ctx) and type(ctx.find) == "string" and ctx.find or nil
  o.findW = isTable(ctx) and tonumber(ctx.findW) or 0
  if not o.find then T.lastFound = nil end
  if not o.shownOnce then
    -- shown anew (first time, or after hide): a creature whose figure was not there is asked again, once
    o.shownOnce = true
    for id, st in pairs(figs) do if st == "absent" then figs[id] = nil end end
  end
  rebuild(o)
  o.painted = true
  place(o)
end

function T.hide(f)
  local o = bodies[f]
  if not o then return end
  stopPump(o)
  o.shownOnce, o.gold = false, nil
  for _, s in ipairs(o.slots) do
    -- an ask not answered yet is dropped (asked again when shown); a figure shown stays known as drawn
    if s.fig == "asked" then modelOff(s) showIcon(s, true) end
  end
  pcall(Skin().tipHide)
end

-- the kinds By kind still needs, a slice a frame, from the same OnUpdate as the figures; then the tiles
local basePump = T.pump
T.pump = function(frameArg)
  local o = bodies[frameArg]
  if o and o.findRows and not o.kindRows then
    -- (M1-088) the kinds a search still waits for, a slice a frame; when all are read the tiles are built again and the
    -- shelf is told once (its tab's count follows)
    local d = D()
    if d.kindStep(o.findRows) == false then
      o.findRows = nil
      rebuild(o)
      place(o)
      local HS = NS.HubShelf
      if isTable(HS) and isFn(HS.bodyChanged) then pcall(HS.bodyChanged, o.frame) end
    end
    if o.findRows or (o.gold and o.gold.pos) then return end
    if not figuresWork(o) then stopPump(o) return end
  end
  if o and o.kindRows then
    local d = D()
    if d.kindStep(o.kindRows) == false then
      o.kindRows = nil
      rebuild(o)
      place(o)
    end
    if o.kindRows then return end
    if not figuresWork(o) then stopPump(o) return end
  end
  if o and o.gold and o.gold.pos then
    if D().goldStep(o.gold, D().descending()) then return end
    if o.wait == T.WAIT_GOLD then o.wait = nil place(o) end
  end
  return basePump(frameArg)
end

---------------------------------------------------------------------------------------------------------------
-- What the mouse does
---------------------------------------------------------------------------------------------------------------

function T.setOrder(f, key)
  local o = bodies[f]
  if not o then return false end
  local d = D()
  local desc = key == "gold"
  if key == d.order() then desc = not d.descending() end
  if not d.setOrder(key, desc) then return false end
  NS.HubShelf.dropEvery("a monster sort")
  o.first = 0
  rebuild(o)
  place(o)
  return true
end

function T.scroll(f, rowsBy)
  local o = bodies[f]
  if not (o and o.win) then return false end
  local was = o.first
  o.first = max(0, min(o.win.maxFirst, o.first + (tonumber(rowsBy) or 0)))
  if o.first == was then return false end
  place(o)
  return true
end

-- a press on the tile in place i: the monster row's own path (picked: its places on the map, its page at the side)
function T.press(f, i)
  local o = bodies[f]
  local s = o and o.slots[i]
  if not (s and s.shown and s.tile) then return false end
  local HS = NS.HubShelf
  if not (isTable(HS) and isFn(HS.pickFromBody)) then return false end
  return HS.pickFromBody(o.frame, s.tile.row) == true
end

-- (M1-096) the tile's subject for the wiki menu and the wiki key: its monster, while the tile shows one
function T.subjectOf(o, s)
  local WM = NS.WikiMenu
  if not (isTable(WM) and isFn(WM.subjectOfRow) and s and s.shown and s.tile) then return nil end
  return WM.subjectOfRow("mob", s.tile.row)
end
-- a right-click on the tile in place i: the wiki menu at the mouse (nothing picked, nothing moved)
function T.menu(f, i)
  local o = bodies[f]
  local s = o and o.slots[i]
  local WM = NS.WikiMenu
  local subj = o and T.subjectOf(o, s)
  if not (subj and isTable(WM) and isFn(WM.open)) then return false end
  return WM.open(subj, s.b) == true
end

function T.enter(o, s)
  s.hover = true
  paintEdge(o, s)
  local d = D()
  local rows = s.tile and d.tip(s.tile) or nil
  if not rows then return end
  local out = {}
  for _, r in ipairs(rows) do out[#out + 1] = { text = r.text, colour = tipColour(r.colour) } end
  -- the figure's state, before the last line ("Click: show on the map")
  local st = (not T.figuresOn()) and T.FIGURES_OFF or (s.fig == "absent" and T.NO_FIGURE or nil)
  if st then table.insert(out, #out, { text = st, colour = Skin().C.hubDim }) end
  -- (M1-096) what the right button does, under "Click: show on the map"
  local WM = NS.WikiMenu
  if isTable(WM) and isTable(WM.WORDS) and WM.WORDS.rightHint then out[#out + 1] = { text = WM.WORDS.rightHint, colour = Skin().C.hubDim } end
  o.view.tip = out
  pcall(Skin().tipShow, s.b, out)
end
function T.leave(o, s)
  s.hover = false
  paintEdge(o, s)
  pcall(Skin().tipHide)
end

function T.view(f)
  local o = bodies[f]
  if not o then return nil end
  local v = o.view
  v.order, v.pumping, v.slots, v.L = D().order(), o.pumping == true, #o.slots, o.L
  v.figs = {}
  for i, s in ipairs(o.slots) do v.figs[i] = s.shown and { id = s.want, fig = s.fig, model = s.model ~= nil } or nil end
  return v
end
function T.slots(f) local o = bodies[f] return o and o.slots or nil end
-- the sort chips, in order: each { key, b (its box), fs (its words), arrow (three rects), room } (tests and scenes)
function T.chips(f) local o = bodies[f] return o and o.chips or nil end

---------------------------------------------------------------------------------------------------------------
-- The registration (a plain table; the shelf reads it when the Monsters tab shows)
---------------------------------------------------------------------------------------------------------------

NS.HubShelfBodies = NS.HubShelfBodies or {}
-- (M1-088) the search's test: the name, and the kind's words when the kind was read (kindsRead: all of them are)
function T.findTest(kindsRead)
  local H, d = NS.HubShelfData, D()
  return function(r, needle)
    if not isTable(r) then return false end
    if H.holds(needle, r.name) then return true end
    if r.id ~= nil and d.kindKnown(r.id) then
      local k = d.kindOf(r.id)
      if k and (H.holds(needle, k.type) or H.holds(needle, k.family)) then return true end
    end
    return false
  end
end
-- (M1-088) the shelf's count while a search is on: matches of all (the last paint's); nil: the model's count stands
function T.count(ctx)
  if not (isTable(ctx) and type(ctx.find) == "string") then return nil end
  local f = T.lastFound
  if not f then return nil end
  return f.n, f.of
end
-- (M1-088) where the shelf puts its search box: the bar (y, h) and where the tiles start, from the body's top
function T.findSpot()
  local d = D()
  return 0, d.SIZE.bar, d.SIZE.bar + d.SIZE.top
end

NS.HubShelfBodies.mob = { build = T.build, layout = T.layout, paint = T.paint, hide = T.hide, count = T.count,
  findSpot = T.findSpot }

return T
