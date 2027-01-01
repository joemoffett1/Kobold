-- The Compendium occupies the whole page slot inside Candle's window.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WikiView = NS.WikiView or {}
NS.WikiView = WikiView

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function W() return NS.Wiki end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

WikiView.KEY = "wiki"
WikiView.TITLE = "Compendium"
WikiView.ORDER = 500
local size={w=0,h=0}
WikiView.registered = WikiView.registered == true
WikiView.view = WikiView.view or {}
WikiView.log = { builds = 0, paints = 0, repaints = 0, shows = 0, hides = 0, skipped = 0, late = 0, drawn = 0, last = "none yet" }

local b = nil                  -- the built view (frames); WikiView.built
local function hubKind() return isTable(NS.Hub) and NS.Hub.KIND or "hub" end
local function current()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.current)) then return nil end
  local ok, e = pcall(Wk.current)
  return ok and isTable(e) and e or nil
end

local function build(parent)
  local f=CreateFrame("Frame",nil,parent)
  call(f,"SetClipsChildren",true)
  call(K().rect(f,K().MIDNIGHT.hubWin,"BACKGROUND",-8),"SetAllPoints",f)
  local page=NS.CompendiumShell.create(f,NS.Redesign.activate)
  b={frame=f,host=f,page=page,redesign=page}
  WikiView.built,WikiView.page=b,page
  WikiView.log.builds=WikiView.log.builds+1
  call(page.frame,"HookScript","OnUpdate",function(_,elapsed)
    -- Keep the visit's partial index while the window is closed or on the map.
    if W().work() and WikiView.shown() then NS.WikiPage.pump(page,elapsed) end
  end)
  b.glyphFs=K().text(f,"wkCrumb",K().MIDNIGHT.hubText)
  call(b.glyphFs,"SetAlpha",0)
  return f
end
local GLYPH_ROLE = { sep = "wkCrumb", shut = "wkTree", open = "wkTree", dot = "pgFact", times = "pgBoxValue" }
function WikiView.chooseGlyphs()
  local WP = NS.WikiPage
  if not b or WP.glyphsChosen or not b.glyphFs then return false end
  local Sk, fs = K(), b.glyphFs
  WP.chooseGlyphs(function(name, text)
    Sk.font(fs, GLYPH_ROLE[name] or "wkCrumb")
    call(fs, "SetText", text)
    local ok, w = call(fs, "GetStringWidth")
    call(fs, "SetText", "")
    return ok and w or nil
  end)
  return true
end

-- the words the facade hands on as Comp.view: the crumbs' texts, back and forward as the hub lights them
function WikiView.fill()
  local V = WikiView.view
  local Wk, H = W(), NS.Hub
  local texts = {}
  if isTable(Wk) and isFn(Wk.breadcrumb) then
    local ok, list = pcall(Wk.breadcrumb)
    if ok and isTable(list) then for _, c in ipairs(list) do texts[#texts + 1] = c.text end end
  end
  V.crumbs = texts
  if isTable(H) and isFn(H.canBack) then V.back, V.forward = H.canBack() == true, H.canForward() == true
  elseif isTable(Wk) then V.back, V.forward = Wk.canBack() == true, Wk.canForward() == true end
  V.page = b and b.page.view or nil
  return V
end
local function sameTrail(old, new)
  if old==new then return true end
  if not old or not new or #old~=#new then return false end
  for i,c in ipairs(new) do
    local prior=old[i]
    if c.text~=prior.text or c.kind~=prior.kind or c.id~=prior.id
      or c.variant~=prior.variant or c.tab~=prior.tab then return false end
  end
  return true
end
local function render(mode)
  if not b then return false end
  local e = current()
  if e and e.kind == hubKind() then                 -- the map's entry: the hub's listener puts the map up
    WikiView.log.skipped = WikiView.log.skipped + 1
    return false
  end
  WikiView.chooseGlyphs()

  local visit=W().visit()
  b.visit=visit
  if not e then return false end
  local pw,ph=max(1,floor(size.w+.5)),max(1,floor(size.h+.5))
  local started,sample
  if NS.Redesign.beginTiming then started,sample=NS.Redesign.beginTiming(e.kind,visit) end
  -- Even on the same visit, a character update can change the zone,
  -- available packs or offer summary. Reuse the sliced counts.
  if e and e.kind == "home" and (mode == "state" or mode == "page") then W().rebuild() end
  -- The selected stack's shortfall follows the window's bag update.
  if e and mode == "state" and (e.kind == "writs" or e.kind == "crate") then
    local picks = W().picks()
    if picks.tradeTab == "crates" and picks.crate then W().rebuild() end
  end

  local m=W().model()
  local model=m and NS.Redesign.build(e,m,pw,ph)
  if not model then
    model={title="Compendium",empty="This page is unavailable.",rows={{label="Home",action={kind="home"}}}}
  end
  b.page:Layout(pw,ph,true)
  b.page:Show(model)
  -- In-page tabs and local board changes bypass Hub.go. Only redraw the
  -- breadcrumb when its labels or destinations change.
  if visit and (visit.sectionLabel~=model.sectionLabel or not sameTrail(visit.pageTrail,model.pageTrail)) then
    visit.sectionLabel,visit.pageTrail=model.sectionLabel,model.pageTrail
    if NS.HubBar and isFn(NS.HubBar.paint) then NS.HubBar.paint() end
  end
  b.epoch=K().faceEpoch
  b.redesignActive=true
  WikiView.log.drawn=WikiView.log.drawn+1
  WikiView.view.shown = true
  WikiView.fill()
  WikiView.log.paints = WikiView.log.paints + 1
  if started and b.redesignActive then NS.Redesign.endTiming(started,sample,W().work()) end
  WikiView.log.last = tostring(mode) .. " " .. tostring(e and e.kind) .. " " .. tostring(e and e.id)
  return true
end

local function safeRender(mode)
  local ok, res = pcall(render, mode)
  if not ok then caught("the wiki view", res) return false end
  return res
end

-- the window shown, on this view, its frame built
function WikiView.shown()
  if not b then return false end
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.frame)) then return false end
  local okF, f = pcall(Win.frame)
  if not okF or f == nil then return false end
  local okS, on = call(f, "IsShown")
  if not (okS and on == true) then return false end
  local okV, vs = call(b.frame, "IsShown")
  if not (okV and vs == true) then return false end
  if isFn(Win.currentView) then
    local okC, cur = pcall(Win.currentView)
    if okC and isTable(cur) and cur.key ~= WikiView.KEY then return false end
  end
  return true
end

-- Wiki's news, handed on by the Compendium's own listener (the facade): drawn only while this view is shown; a
-- page asked for while the window shows the map is drawn when the hub's listener shows this view.
function WikiView.repaint(why)
  WikiView.log.repaints = WikiView.log.repaints + 1
  if not WikiView.shown() then return false end
  if why == "page" then return safeRender("page") end
  return safeRender(why == "tab" and "tab" or "refresh")
end

local itemPending
function WikiView.itemArrived()
  if not b or not WikiView.shown() then return false end
  local model=b.page.model
  if not model or model==itemPending then return false end
  local function run()
    if itemPending==model then itemPending=nil end
    if b.page.model==model and WikiView.shown() then safeRender("icons") end
  end
  itemPending=model
  if not C_Timer or not C_Timer.After or not pcall(C_Timer.After,.2,run) then run() end
  return true
end
local function layout(frame,w,h,paintingNext)
  size.w,size.h=tonumber(w) or size.w,tonumber(h) or size.h
  if paintingNext then return true end
  return safeRender("layout")
end
local function paint(_,dirty)
  -- A Wiki page change paints the body first. Hub then dirties the bar
  -- and the side panel separately. Neither changes the already drawn body.
  if dirty and dirty.hub and next(dirty)=="hub" and not next(dirty,"hub")
      and b and b.page.model and b.visit==W().visit() and b.epoch==K().faceEpoch
      and b.page.w==floor(size.w+.5) and b.page.h==floor(size.h+.5) then
    WikiView.log.skipped=WikiView.log.skipped+1
    return true
  end
  return safeRender("state")
end
local function onShow() WikiView.log.shows=WikiView.log.shows+1 end
local function onHide()
  WikiView.log.hides=WikiView.log.hides+1
  WikiView.view.shown=false
  if b and b.page then b.page:Hide() end
  pcall(K().tipHide)
end
function WikiView.register()
  if WikiView.registered then return true end
  local Win = NS.Window
  if not (isTable(Win) and Win.view ~= nil) then return false end
  if not (isTable(NS.WikiPage) and isTable(NS.CompendiumShell) and isFn(NS.CompendiumShell.create) and isTable(W())) then return false end
  local ok, res = pcall(Win.view, { key = WikiView.KEY, title = WikiView.TITLE, order = WikiView.ORDER, bar = false,
    build = build, layout = layout, paint = paint, onShow = onShow, onHide = onHide })

  if not ok then caught("Compendium registration",res) return false end
  WikiView.registered=res==true
  return WikiView.registered
end
