-- All Compendium entry points share Candle's window and its navigation history.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Comp = {}
NS.Compendium = Comp
Comp.log = { searches = 0, maps = 0 }
local function call(o,m,...) return NS.Skin.call(o,m,...) end
local function isTable(x) return type(x)=="table" end
local function isFn(x) return type(x)=="function" end
local function caught(where,err) if NS.caught then NS.caught(where,err) end end
local function view() local V = NS.WikiView return isTable(V) and V or nil end
local function hubOn()
  local H = NS.Hub
  if not (isTable(H) and isFn(H.on)) then return false end
  local ok, on = pcall(H.on)
  if not (ok and on == true) then return false end
  local V = view()
  if not V then return false end
  if V.registered == true then return true end
  if not isFn(V.register) then return false end
  local okR, res = pcall(V.register)
  return okR and res == true
end
Comp.hubOn = hubOn

-- Comp.view with the hub on: the wiki view's, with the crumbs' texts and back / forward as the hub lights them
local function hubView()
  local V = view()
  if not V then return {} end
  if isFn(V.fill) then pcall(V.fill) end
  return isTable(V.view) and V.view or {}
end

setmetatable(Comp, {__index=function(_,key)
  if key=="view" then return hubView() end
  if key=="built" and NS.WikiView then return NS.WikiView.built end
end})
-- A player can still disable the Hub on the map. Opening the book needs its host.
local function ready()
  if not NS.Hub or not NS.Hub.on then return false end
  if not NS.Hub.on() then NS.Hub.set(true) end
  return hubOn()
end
local function windowFrame()
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.frame)) then return nil end
  local ok, f = pcall(Win.frame)
  return ok and f or nil
end

local function hubGo(kind, id, variant, tab)
  local H = NS.Hub
  if not (isTable(H) and isFn(H.go)) then return false end
  local ok, res = pcall(H.go, kind, id, variant, tab)
  if not ok then caught("the Compendium (the hub)", res) return false end
  return res == true
end
function Comp.search(text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return false end
  Comp.log.searches = Comp.log.searches + 1
  Comp.log.last = "search " .. text
  Comp.lastSearch = text

  return Comp.open("search",nil,text)
end
function Comp.map()
  Comp.log.maps=Comp.log.maps+1
  return hubGo("hub")
end
if NS.Wiki and NS.Wiki.listen then
  NS.Wiki.listen(function(why)
    if hubOn() then NS.WikiView.repaint(why) end
  end)
end
local function hubShown()
  local f = windowFrame()
  if f == nil then return false end
  local ok, s = call(f, "IsShown")
  if not (ok and s == true) then return false end
  local H = NS.Hub
  local okW, where = pcall(H.where)
  return okW and where == "page"
end

-- the page the player left: the history's current entry, else the last page before the map's entry (nil: none)
local function lastPage()
  local Wk = NS.Wiki
  if not (isTable(Wk) and isFn(Wk.history)) then return nil end
  local okH, list, pos = pcall(Wk.history)
  if not okH or not isTable(list) then return nil end
  local hub = isTable(NS.Hub) and NS.Hub.KIND or "hub"
  for i = tonumber(pos) or #list, 1, -1 do
    local e = list[i]
    if isTable(e) and e.kind ~= hub then return e end
  end
  return nil
end

-- the hub on: show or hide the one window. Shown, it is on the page the player left (the history's last page, so
-- "Show on map" and then the Compendium button bring that page back), else Home. Hidden: the window closes, only
-- while it shows a page (on the map or another view, "close the Compendium" leaves the window alone).
local function hubToggle(show)
  if show == nil then show = not hubShown() end
  if not show then
    if hubShown() then
      local Win = NS.Window
      if isTable(Win) and isFn(Win.toggle) then pcall(Win.toggle, false) end
    end
    return false
  end
  local e = lastPage()
  if e then hubGo(e.kind, e.id, e.variant, e.tab) else hubGo("home") end
  return hubShown()
end

function Comp.shown() return hubOn() and hubShown() end
function Comp.frame() return windowFrame() end
function Comp.toggle(show)
  if show==false and not hubOn() then return false end
  return ready() and hubToggle(show)
end
function Comp.open(kind,id,variant,tab)
  return ready() and hubGo(kind,id,variant,tab)
end
function Comp.itemArrived()
  if NS.WikiView then return NS.WikiView.itemArrived() end
end
if NS.Skin and NS.Skin.onItem then NS.Skin.onItem(Comp.itemArrived) end
