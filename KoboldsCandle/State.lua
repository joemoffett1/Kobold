-- Kobold's Candle: what a Candle view shows, and every command that changes it (notes/window.md section 11). Logic
-- only: no frame, no game call; loadable and testable on its own. Split out of Window.lua on 2026-11-19 (W1, the
-- review's seam 1): the window and the panel (Panel.lua) read these fields and repaint what a command says changed.
--
--   State.new([opts]) -> s          opts = { save = fn(zoneKey) (the window saves its zone), zoneOk = fn(key) -> bool,
--                                     more = fn() -> bool, setMore = fn(bool), artFor = fn(zoneKey) -> art | nil }
--                                     each optional
--   s:listen(fn)                    fn(scopes, s) after every command; scopes is a set of what changed:
--                                     map      the zone shown (the map's zone and everything on it)
--                                     marks    what is drawn on the map (ring, start / end flames)
--                                     list     the list must be built again (head, sections, rows)
--                                     listPlace  the built list placed again (scroll, Back)
--                                     box      the quest box built again;  boxScroll  only its content moved
--                                     chrome   the breadcrumb and the status;  picker  the zone picker
--                                     find     the search text changed by a command (a search box shows it)
--                                     hover    the quest under the mouse changed (LIST2): a listener that hears only
--                                              this lights a row or rings places; it builds and lays out nothing
--   s:setZone(key [, how])          how: "pick" (default: the player chose it; clears the search and the marker
--                                     filter), "map" (a click on the map: as pick), "open" (a quest of another zone
--                                     was opened: the search is kept so Back returns to the results), "follow" (the
--                                     window followed the character: the search is kept, nothing is "picked")
--   s:start(key)                    the first zone, set without a signal (the caller paints everything anyway)
--   s:openQuest(id [, zone, onBack]), s:back(), s:setFind(text), s:setAll(bool), s:filterMarker(marker | nil),
--   s:toggleFold(key), s:toggleGroup(groupKey) (an "elsewhere" zone group: fold key State.groupFold(groupKey)),
--   s:groupFolded(groupKey), s:toggleChain(), s:toggleMore(), s:isMore(), s:scrollList(delta, step), s:scrollBox(delta, step),
--   s:togglePicker(), s:closePicker(), s:scrollPicker(delta, step)
--   s:fresh()                       the window opened again: no quest open, no marker filter, no search, nothing picked
--   s:zoneEvent()                   the character entered a new zone: the next follow may move the view
--   s:follow(here, hasQuests [, force])  moves to `here` unless the player picked a zone since the last zone event
--                                     or a quest box is open (force: all the same)
--   s:setHover(id | false, matches) the quest under the mouse, on a list row or on a map spot (notes/own-window-plan.md
--                                     4.2b); signals only "hover", and only when it changed
--   s:filterIds(env)                the marker filter's quest ids: the mark's own when it carried them, else worked out
--                                     again from its giver keys (nil: none)
--
--   s:setInstance(t | nil)          the dungeon's map shown in place of the zone's (MAPWIN, 2026-11-20): t as
--                                     NS.Dungeon.here() gives it; nil / false: none. Left by any zone change but a follow
--   s:setFloor([i])                 the dungeon's next floor (or floor i, wrapping); s:instanceMap() -> its uiMapID | nil
--   s:setInstance{ art = key, name, floors = n, zoneKey, back }   an ART instance (2026-11-20): inside a dungeon whose
--                                     own map tiles the client has (Dungeon.artHere); no uiMapID (instanceMap() nil)
--   s:artNow() -> { art, name, n, floor, zoneKey, back, inside } | nil   the art map the view shows: the art
--                                     instance's, else the zone's own (opts.artFor(zoneKey) -> { key, name, floors })
--   s:artFloor(key [, n])           the floor last chosen for that art this session (setFloor on an art map), else 1
--
-- Views (wave C SHELL, 2026-11-21; notes/window.md 17): which view the window's body shows. "zone" (the map and the
-- list) is the built-in one and what a fresh open shows.
--   s:setView(key)                  shows that view (scopes view, chrome); the same key again: nil
--   s.view                          the view's key; s.viewBack: the view a search left (see setFind)
--   opts.searchView = fn() -> key | nil   the host's view registered with search = true: a non-empty search (setFind)
--                                     shows it and remembers the view before; clearing the search goes back to that
--                                     one. Without it the search filters the zone's list as before.
--   A zone picked (setZone "pick" / "map") shows the zone view; so does a mark's filter (filterMarker, review S2).
--   The search view chosen by setView remembers the view it was chosen from (review S7).
--   opts.asked = fn(kind, a, b)   told of every command that asks for something, before it runs (see ask() below)
--   s:setPickFind(text), s:setPickOff(n)  the zone list's filter box and a jump to a heading (scope picker)
--
-- Fields (read freely, written only by the commands): zone, sel, open, all, find, filter (false | { key, keys, name, ids }),
-- filterName, folded, listOff, boxOff, chainAll, picker, pickOff, pickFind, picked, hover (false | a quest id), view,
-- viewBack (false | a key),
-- instance (false | { map, name, floors = { { map, name } }, floor } | { art, name, n, floors = {}, floor, zoneKey, back }).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local State = {}
NS.State = State

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local max = math.max

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

-- opts.asked(kind, a, b): told of every command that asks for something to be shown, BEFORE the command runs and
-- even when it changes nothing (the same view again): "view" key, "quest" id zone, "zone" key (a pick or a map
-- click), "marker" marker, "find" text. The window uses it to know what a closed window was asked to open on
-- (review S1 to S3; Window.lua, Win.openOn).
local function ask(s, kind, a, b)
  local o = rawget(s, "_opts")
  if isFn(o.asked) then pcall(o.asked, kind, a, b) end
end

local P = {}
P.__index = P

function State.new(opts)
  local s = setmetatable({ zone = false, sel = false, open = false, all = false, find = "", filter = false,
    filterName = false, folded = { elsewhere = true }, listOff = 0, boxOff = 0, chainAll = false, picker = false,
    pickOff = 0, picked = false, moreOn = false, hover = false, instance = false, view = "zone", viewBack = false,
    pickFind = "" }, P)
  rawset(s, "_opts", isTable(opts) and opts or {})
  rawset(s, "_fns", {})
  return s
end

local function set(...)
  local t = {}
  for i = 1, select("#", ...) do t[select(i, ...)] = true end
  return t
end
State.scopes = set
State.ALL = { "map", "marks", "list", "listPlace", "box", "chrome", "picker", "view" }
function State.all() return set(unpack(State.ALL)) end

function P:listen(fn) if isFn(fn) then local f = rawget(self, "_fns") f[#f + 1] = fn end end
function P:emit(scopes)
  if not self.open then self.onQuestBack = nil end
  for _, fn in ipairs(rawget(self, "_fns")) do pcall(fn, scopes, self) end
  return scopes
end

local function trim(text)
  if type(text) ~= "string" then return "" end
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end
State.trim = trim

-- The fields a new zone resets (also used by start).
local function zoneFields(s, key)
  s.zone, s.sel, s.open, s.filter, s.filterName = key, false, false, false, false
  s.listOff, s.boxOff, s.picker = 0, 0, false
end

function P:start(key)
  if type(key) ~= "string" then return end
  zoneFields(self, key)
end

-- The zone change itself, without a signal: -> the scopes it changed
local function zoneTo(s, key, how)
  local before = rawget(s, "_opts").beforeZone
  if before and s.zone ~= key and how ~= "follow" then before() end
  zoneFields(s, key)
  s.zoneHow = how                                  -- (S11) how the zone last changed: the hub's history steps on a pick
  if how ~= "follow" then s.instance = false end   -- a zone chosen: the dungeon's map is left (MAPWIN)
  local sc = set("map", "marks", "list", "box", "chrome", "picker")
  if how == "pick" or how == "map" then
    -- the search box is told on every pick, not only when the state's search was not empty: a search still waiting
    -- for the next key (Panel.searchBox, 0.15 s) is not in the state yet and must be dropped too (review WN8)
    s.find, sc.find = "", true
    s.picked = true
    -- a zone chosen is shown in the zone view (wave C SHELL)
    if s.view ~= "zone" then s.view, sc.view = "zone", true end
    s.viewBack = false
  elseif how == "open" then
    s.picked = true
  end
  local o = rawget(s, "_opts")
  if isFn(o.save) then pcall(o.save, key) end
  return sc
end

-- Restore the map fields in one signal. A history move is a pick, never a
-- new follow or a replay of an old quest callback.
function P:resumeMap(b, onBack)
  local opt = rawget(self, "_opts")
  if not (b.zone and (not opt.zoneOk or opt.zoneOk(b.zone))) then return false end
  local same = self.zone == b.zone and self.sel == b.sel and self.open == b.open
  local sc = zoneTo(self, b.zone, "pick")
  self.sel, self.open, self.boxOff, self.chainAll = b.sel, b.open, b.boxOff, b.chainAll
  self.filter, self.filterName = b.filter, b.filterName
  if b.open and isFn(onBack) then self.onQuestBack = onBack
  elseif not same or onBack == false then self.onQuestBack = nil end
  if b.art then
    self._artFloors = self._artFloors or {}
    self._artFloors[b.art] = b.floor
  end
  if b.instance then self.instance = b.instance end
  sc.resumeMap = true
  self:emit(sc)
  return true
end

function P:setZone(key, how)
  if type(key) ~= "string" then return nil end
  how = how or "pick"
  if how == "pick" or how == "map" then ask(self, "zone", key) end
  return self:emit(zoneTo(self, key, how))
end

function P:openQuest(id, zone, onBack)
  if type(id) ~= "number" then return nil end
  ask(self, "quest", id, zone)
  local o = rawget(self, "_opts")
  local sc
  if zone and zone ~= self.zone and (not isFn(o.zoneOk) or o.zoneOk(zone)) then
    sc = zoneTo(self, zone, "open")     -- quiet: the one signal below says everything
  end
  if id ~= self.sel then self.chainAll = false end
  self.sel, self.open, self.boxOff = id, true, 0
  self.onQuestBack = isFn(onBack) and onBack or nil
  -- an explicit open is a pick: the window's next follow (Window.toggle(true)) must not move the view off the quest
  -- (review WN2: "/candle look quest 784" with the window closed opened the zone list); a zone event ends it
  self.picked = true
  sc = sc or set("marks", "box")
  sc.box, sc.marks = true, true
  return self:emit(sc)
end

-- A fresh view, for a window opened again (owner, 2026-11-19, after his first look at wave A: "if you close the map
-- and open it back up no matter where you ended you should start back in your current zone. It shouldn't auto have a
-- quest open. It often opens to a drilled down quest giver"): no quest open, no marker filter, no search, the list at
-- its top, the picker shut, nothing picked, so the follow that comes next goes to the character. The zone itself is
-- left to that follow.
function P:fresh()
  self.sel, self.open, self.filter, self.filterName = false, false, false, false
  self.find, self.listOff, self.boxOff, self.chainAll, self.picker, self.pickOff = "", 0, 0, false, false, 0
  self.picked = false
  self.pickFind = ""
  local sc = set("list", "listPlace", "box", "marks", "find", "picker", "chrome")
  if self.instance then self.instance, sc.map = false, true end   -- the host asks NS.Dungeon again (MAPWIN)
  -- a fresh open is the zone view (owner, 2026-11-19; wave C keeps it): any other view is left
  if self.view ~= "zone" then self.view, sc.view, sc.map = "zone", true, true end
  self.viewBack = false
  return self:emit(sc)
end

-- the view a search shows (the host's view registered with search = true), or nil
local function searchView(s)
  local o = rawget(s, "_opts")
  if not isFn(o.searchView) then return nil end
  local ok, k = pcall(o.searchView)
  if ok and type(k) == "string" and k ~= "" then return k end
  return nil
end
State.searchView = searchView

-- Views (wave C SHELL): which view the body shows. -> the scopes, or nil when it is the view shown.
-- The search view chosen by hand remembers the view it was chosen from, as a typed search does, so clearing the
-- search goes back there (review S7: All quests, a search, "All quests", "Search", the text cleared: All quests,
-- not Zone); any other view forgets it.
function P:setView(key)
  if type(key) ~= "string" or key == "" then return nil end
  ask(self, "view", key)
  if key == self.view then return nil end
  local sv = searchView(self)
  if sv and key == sv then self.viewBack = self.view else self.viewBack = false end
  self.view = key
  return self:emit(set("view", "chrome"))
end

-- The zone list's filter box (wave C SHELL): the text it narrows the list by; the list goes back to its top
function P:setPickFind(text)
  local clean = trim(text)
  if clean == self.pickFind then return nil end
  self.pickFind, self.pickOff = clean, 0
  return self:emit(set("picker"))
end

-- the zone list scrolled to an offset (a jump link to a heading); the host clamps it when it paints
function P:setPickOff(n)
  n = max(0, tonumber(n) or 0)
  if n == self.pickOff then return nil end
  self.pickOff = n
  return self:emit(set("picker"))
end

-- The dungeon's map (MAPWIN, 2026-11-20): t = { map = uiMapID, name, floors = { { map, name } }, floor = index } as
-- NS.Dungeon.here() gives it, or nil / false (none). The zone stays as it was; the host shows t's map in place of the
-- zone's while it is set. A zone picked, a map clicked or a quest of another zone opened leaves it (zoneTo); a follow
-- keeps it. Signals map, marks, chrome only when it changed. -> the scopes, or nil
-- An art instance (2026-11-20, the client's own dungeon map tiles; notes/dungeon.md): t = { art = key, name, floors =
-- n (a count), zoneKey, back = the zone to go back to }; its floor is the one last chosen for that dungeon this
-- session (artFloor), else 1. instanceMap() is nil for it (no uiMapID).
local function copyArt(s, t)
  local n = math.max(1, math.floor(tonumber(t.floors) or 1))
  return { art = t.art, name = type(t.name) == "string" and t.name or nil, n = n, floors = {},
    floor = s:artFloor(t.art, n), zoneKey = type(t.zoneKey) == "string" and t.zoneKey or nil,
    back = type(t.back) == "string" and t.back or nil }
end
local function copyInstance(t, s)
  if isTable(t) and type(t.art) == "string" and t.art ~= "" and s then return copyArt(s, t) end
  if not isTable(t) or type(t.map) ~= "number" then return false end
  local floors = {}
  for _, f in ipairs(isTable(t.floors) and t.floors or {}) do
    if isTable(f) and type(f.map) == "number" then floors[#floors + 1] = { map = f.map, name = type(f.name) == "string" and f.name or nil } end
  end
  local i = tonumber(t.floor) or 1
  if #floors > 0 then i = math.max(1, math.min(#floors, math.floor(i))) else i = 1 end
  return { map = t.map, name = type(t.name) == "string" and t.name or nil, floors = floors, floor = i }
end
function P:setInstance(t)
  local new, old = copyInstance(t, self), self.instance
  local same = (new == false and old == false) or (isTable(new) and isTable(old) and new.map == old.map
    and new.art == old.art and new.floor == old.floor and #new.floors == #old.floors and new.zoneKey == old.zoneKey)
  if same then
    if isTable(new) and new.art and new.back and not old.back then old.back = new.back end
    return nil
  end
  self.instance = new
  return self:emit(set("map", "marks", "chrome"))
end

-- The floor last chosen for an art dungeon this session (not saved; the game cannot say which floor the character is
-- on, so 1 first), within 1..n when n is given
function P:artFloor(key, n)
  local f = rawget(self, "_artFloors")
  local i = type(key) == "string" and f and tonumber(f[key]) or 1
  if n and (i < 1 or i > n) then i = 1 end
  return i
end

-- The art map the view shows, or nil: the art instance's (inside), else the zone's own art when the host's
-- opts.artFor(zoneKey) gives one (a dungeon picked from anywhere). -> { art = key, name, n, floor, zoneKey, inside }
function P:artNow()
  local ins = self.instance
  if isTable(ins) and ins.art then
    return { art = ins.art, name = ins.name, n = ins.n, floor = ins.floor, zoneKey = ins.zoneKey, back = ins.back, inside = true }
  end
  if isTable(ins) then return nil end                 -- a game map of a dungeon is shown
  local o = rawget(self, "_opts")
  if not isFn(o.artFor) or type(self.zone) ~= "string" then return nil end
  local ok, a = pcall(o.artFor, self.zone)
  if not ok or not isTable(a) or type(a.key) ~= "string" then return nil end
  local n = math.max(1, math.floor(tonumber(a.floors) or 1))
  return { art = a.key, name = a.name, n = n, floor = self:artFloor(a.key, n), zoneKey = self.zone, inside = false }
end

-- the next floor (i = nil), or floor i (wraps) -> the scopes, or nil without a dungeon of two floors or more. An art
-- map's floor is remembered for that dungeon for the session.
function P:setFloor(i)
  local ins = self.instance
  if not (isTable(ins) and ins.map) then
    local a = self:artNow()
    if not a or a.n < 2 then return nil end
    local want = tonumber(i) or (a.floor + 1)
    want = ((math.floor(want) - 1) % a.n) + 1
    if want == a.floor then return nil end
    local f = rawget(self, "_artFloors")
    if not f then f = {} rawset(self, "_artFloors", f) end
    f[a.art] = want
    if isTable(ins) and ins.art == a.art then ins.floor = want end
    return self:emit(set("map", "marks", "chrome"))
  end
  if #ins.floors < 2 then return nil end
  local n = #ins.floors
  local want = tonumber(i) or (ins.floor + 1)
  want = ((math.floor(want) - 1) % n) + 1
  if want == ins.floor then return nil end
  ins.floor = want
  return self:emit(set("map", "marks", "chrome"))
end

-- the uiMapID the dungeon's map shows now (its floor's, else its own), or nil
function P:instanceMap()
  local ins = self.instance
  if not isTable(ins) then return nil end
  local f = ins.floors[ins.floor]
  return (isTable(f) and f.map) or ins.map
end

function P:back()
  local returnTo = self.open and self.onQuestBack
  self.onQuestBack = nil
  self.open = false
  if returnTo then returnTo() end
  return self:emit(set("box", "listPlace", "marks"))
end

function P:setFind(text)
  local clean = trim(text)
  ask(self, "find", clean)
  -- the map's marks change only when an open quest or a marker filter goes (its ring and flags): typing alone never
  -- repaints them (review MT9: every key rebuilt the whole marks model)
  local marks = self.open == true or self.filter ~= false
  self.find = clean
  self.listOff, self.open, self.filter, self.filterName = 0, false, false, false
  local sc = set("list", "box", "find")
  if marks then sc.marks = true end
  -- wave C SHELL: a search shows the view registered for it (when the host has one); cleared, the view before
  local sv = searchView(self)
  if sv and clean ~= "" and self.view ~= sv then
    self.viewBack = self.view
    self.view, sc.view, sc.chrome = sv, true, true
  elseif clean == "" and self.view == sv and sv then
    self.view, sc.view, sc.chrome = self.viewBack or "zone", true, true
    self.viewBack = false
  end
  return self:emit(sc)
end

function P:setAll(v)
  self.all, self.listOff = v == true, 0
  return self:emit(set("list"))
end

-- marker: a marker as View.markers gives it ({ key, keys, ids, name, givers }), nil = show all. The filter keeps the
-- giver keys, and the mark's own quest ids when it carries them (review MT8: a mark that shows only some of a
-- person's quests, the layers or the tracked rule having hidden the rest, lists exactly those). A mark without ids
-- has its quests worked out again from the keys at every list build (filterIds).
function P:filterMarker(mk, back)
  local sc = set("list", "box", "marks")
  if not isTable(mk) then
    local old = back and self.filter and self.filter.before
    if old then
      if old.zone and old.zone ~= self.zone then sc = zoneTo(self, old.zone, "map") end
      self.sel, self.open, self.boxOff, self.chainAll = old.sel, old.open, old.boxOff, old.chainAll
      self.onQuestBack, sc.giverBack = old.onQuestBack, true
    end
    self.filter, self.filterName = false, false
  else
    ask(self, "marker", mk)
    -- a mark's quests are listed in the zone view (review S2: under another view the filter did nothing visible)
    if self.view ~= "zone" then self.view, self.viewBack, sc.view, sc.chrome = "zone", false, true, true end
    local keys = {}
    for _, k in ipairs(isTable(mk.keys) and mk.keys or { mk.key }) do keys[#keys + 1] = k end
    local n = #(mk.givers or {})
    local name = (mk.name or "one place") .. (n > 1 and (" and " .. (n - 1) .. (n == 2 and " other" or " others")) or "")
    local own = nil
    for _, id in ipairs(isTable(mk.ids) and mk.ids or {}) do own = own or {}; own[id] = true end
    -- Consecutive grouped marks are one detour. Keep the original quest selection for Back.
    local before
    if #(mk.ids or {}) > 1 then
      before = self.filter and self.filter.before or { zone = self.zone, sel = self.sel, open = self.open,
        boxOff = self.boxOff, chainAll = self.chainAll, onQuestBack = self.onQuestBack }
    end
    -- Crossing a border and choosing the giver is one command. Until we emit, the shelf
    -- still has the original tab, its scroll and the map pick to remember for Back.
    if mk.near and type(mk.near.zone) == "string" and mk.near.zone ~= self.zone then
      sc = zoneTo(self, mk.near.zone, "map")
    end
    self.filter = { key = mk.key, keys = keys, name = name, ids = own, mark = mk.mark, before = before }
    self.filterName = name
    self.open = false
    if #(mk.ids or {}) == 1 then self.sel, self.open, self.boxOff, self.chainAll = mk.ids[1], true, 0, false end
  end
  self.listOff = 0
  return self:emit(sc)
end

-- The filter's quest ids: the mark's own when it carried them (MT8), else every quest of the zone's (unmerged)
-- markers whose giver key the filter holds. Either way the keys are checked against the map first. A merged
-- marker's ids are its givers' ids put together, so this is the set the clicked marker listed. nil = no filter;
-- a filter none of whose givers is on the map any more is dropped.
function P:filterIds(env)
  local f = self.filter
  if not isTable(f) then return nil end
  local V = NS.View
  if not (isTable(V) and isFn(V.markers)) or not self.zone then return {} end
  -- The clicked layer can include uncertain offers. Verify their giver keys too, but keep
  -- only the mark's own IDs. Key-only legacy filters retain the default layer.
  local ok, list = pcall(V.markers, self.zone, env, f.ids and { unsure = true } or nil)
  if not ok or not isTable(list) then return {} end
  local want = {}
  for _, k in ipairs(f.keys or {}) do want[k] = true end
  local ids, hit = {}, false
  for _, mk in ipairs(list) do
    local match = want[mk.key] == true
    if not match then for _, k in ipairs(mk.keys or {}) do if want[k] then match = true end end end
    if match then
      hit = true
      for _, id in ipairs(mk.ids or {}) do ids[id] = true end
    end
  end
  if not hit then self.filter, self.filterName = false, false return nil end
  if isTable(f.ids) then                         -- the mark's own quests (MT8); a quest gone since drops out of the rows
    local own = {}
    for id in pairs(f.ids) do own[id] = true end
    return own
  end
  return ids
end

-- The quest under the mouse (LIST2): a row's OnEnter / OnLeave, or a spot on a map. Its own scope, nothing else:
-- the list is not built nor placed again, the marks model is not built again. Not one of State.ALL (a full paint
-- lights from the field anyway). -> the scopes, or nil when nothing changed.
-- A map badge may stand for several quests. Keep the original primary id for the list and map rings.
function P:setHover(id, matches)
  local v = type(id) == "number" and id or false
  matches = v and isTable(matches) and matches or nil
  if v == self.hover and matches == self.hoverMatches then return nil end
  self.hover, self.hoverMatches = v, matches
  return self:emit(set("hover"))
end

function P:toggleFold(key)
  if not key or key == "find" then return nil end
  self.folded[key] = not (self.folded[key] == true)
  return self:emit(set("list"))
end

-- "In your log, elsewhere" by zone (LIST, 2026-11-19): each zone group folds by itself under the fold key
-- "elsewhere:" .. its group key (View.groups: a zone key, "h:<header>" or View.NO_ZONE). Groups start unfolded; the
-- section itself still starts folded (folded.elsewhere). Only the list is built again (View's rows are cached).
function State.groupFold(groupKey) return "elsewhere:" .. tostring(groupKey) end
function P:toggleGroup(groupKey)
  if groupKey == nil then return nil end
  return self:toggleFold(State.groupFold(groupKey))
end
function P:groupFolded(groupKey) return self.folded[State.groupFold(groupKey)] == true end

function P:toggleChain()
  self.chainAll = not self.chainAll
  return self:emit(set("box"))
end

-- "More details": the host's saved setting when it gave one (the window's candleMore), else this state's own.
function P:isMore()
  local o = rawget(self, "_opts")
  if isFn(o.more) then return o.more() == true end
  return self.moreOn == true
end

function P:toggleMore()
  local o = rawget(self, "_opts")
  local now = self:isMore()
  if isFn(o.setMore) then o.setMore(not now) else self.moreOn = not now end
  self.boxOff = 0
  return self:emit(set("box"))
end

function P:scrollList(d, step)
  self.listOff = max(0, self.listOff - (tonumber(d) or 0) * (tonumber(step) or 50))
  return self:emit(set("listPlace"))
end

function P:scrollBox(d, step)
  self.boxOff = max(0, self.boxOff - (tonumber(d) or 0) * (tonumber(step) or 48))
  return self:emit(set("boxScroll"))
end

function P:togglePicker()
  self.picker = not self.picker
  self.pickOff = 0
  if self.picker then self.pickFind = "" end      -- the filter box opens empty
  return self:emit(set("picker"))
end

function P:closePicker()
  if not self.picker then return nil end
  self.picker = false
  return self:emit(set("picker"))
end

function P:scrollPicker(d, step)
  self.pickOff = max(0, self.pickOff - (tonumber(d) or 0) * (tonumber(step) or 66))
  return self:emit(set("picker"))
end

-- Following the character (review R1): a zone change event forgets the player's pick; follow moves the view to the
-- zone the character is in when it has quests, unless the player has picked a zone since.
-- An open quest box is never closed by a follow: opening a quest is the player choosing what to look at (review
-- WN2, WN7: a zone border crossed while reading a quest replaced it with the new zone's list). force = true (the map
-- and quest log keys, Window.openHere) goes to the character's zone all the same.
function P:zoneEvent() self.picked = false end

function P:follow(here, hasQuests, force)
  if (self.picked or self.open) and not force then return nil end
  if type(here) ~= "string" or here == self.zone then return nil end
  if isFn(hasQuests) and not hasQuests(here) then return nil end
  return self:setZone(here, "follow")
end

---------------------------------------------------------------------------------------------------------------
-- The fade while the character moves (owner 2026-12-14: "a fade while you are moving in game with the map open so
-- that you can see where your character is going"; notes/window.md "The fade"). Logic only: what alpha the window
-- wants for a state, eased over time. The window (Window.lua, Win.fadeTick) reads the game and sets the alpha.
--
--   State.fade.new() -> f            f.alpha (1 at first), f.still (seconds stopped), f.low (the last target)
--   State.fade.step(f, dt, s) -> alpha, changed
--     s = { on = bool, strength = 10..90 (percent of full), moving = true | false | nil (nil: not known),
--           busy = bool (the mouse over the window, a popup open, a box of ours typing, a drag or resize) }
--     off, not known or busy: 1 at once. Moving: towards strength / 100 over TIME seconds. Stopped: held where it
--     is for HOLD seconds (no flicker when the speed toggles), then back to 1 over TIME seconds.
--   State.fade.read(saved) -> on, strength, marks   the saved table { on, strength, marks } read with its defaults
--                                               (on, 25, marks kept bright)
--   State.fade.word(text) -> what, value        "on" / "off" -> "on", bool; "10".."90" -> "strength", n;
--                                               "marks on" / "marks off" -> "marks", bool;
--                                               anything else -> nil, why
--   State.fade.mouseBusy(f, dt, x, y, over, held) -> bool   the mouse counts as "using the window" only while it is
--     over it AND (it moved in the last MOUSE_HOLD seconds, or a button is held); a resting cursor does not stop the
--     fade (owner's ruling on review-fade MF1, 2026-12-14). x, y: the cursor now (nil: the game gave none, then over
--     alone counts, the first rule). f.mouseX, f.mouseY, f.mouseSince keep the last reading.
---------------------------------------------------------------------------------------------------------------
--   State.fade.lit(class, alpha, low) -> the strength of a kept-bright part now (owner in game, 2026-12-14: "a few
--     elements on the map highlighted as well as your character cursor ... a poe map style view"): class YOU (the
--     character's arrow), HOT (the held quests' places and hand-ins, a picked row's dots) or MID (other marks:
--     givers, the neighbours' marks, people and places); eased with the window: 1 while the window is at full, the
--     class's strength (never under the ground, low) once the window is at low.
local Fade = { DEFAULT = 25, MIN = 10, MAX = 90, TIME = 0.2, HOLD = 0.35, MOUSE_HOLD = 1.5,
  YOU = 1, HOT = 0.9, MID = 0.6 }
State.fade = Fade

function Fade.new() return { alpha = 1, still = 0, low = 1, mouseSince = math.huge } end

function Fade.lit(cls, alpha, low)
  local s = tonumber(cls) or 1
  low = tonumber(low) or 1
  alpha = tonumber(alpha) or 1
  if s < low then s = low end
  if low >= 1 then return 1 end
  local done = (1 - alpha) / (1 - low)
  if done < 0 then done = 0 elseif done > 1 then done = 1 end
  return 1 - (1 - s) * done
end

function Fade.mouseBusy(f, dt, x, y, over, held)
  dt = tonumber(dt) or 0
  if dt < 0 then dt = 0 end
  if type(x) ~= "number" or type(y) ~= "number" then
    f.mouseX, f.mouseY, f.mouseSince = nil, nil, math.huge
    return over == true
  end
  if f.mouseX ~= nil and (f.mouseX ~= x or f.mouseY ~= y) then f.mouseSince = 0
  else f.mouseSince = (f.mouseSince or math.huge) + dt end
  f.mouseX, f.mouseY = x, y
  if over ~= true then return false end
  return held == true or f.mouseSince < Fade.MOUSE_HOLD
end

function Fade.read(t)
  local on, n, marks = true, Fade.DEFAULT, true
  if isTable(t) then
    if type(t.on) == "boolean" then on = t.on end
    if type(t.marks) == "boolean" then marks = t.marks end
    local v = tonumber(t.strength)
    if v and v == v and v >= Fade.MIN and v <= Fade.MAX then n = math.floor(v + 0.5) end
  end
  return on, n, marks
end

function Fade.word(text)
  local s = tostring(text or ""):lower():match("^%s*(.-)%s*$")
  if s == "on" or s == "off" then return "on", s == "on" end
  local m = s:match("^marks%s+(%a+)$")
  if m == "on" or m == "off" then return "marks", m == "on" end
  local n = tonumber((s:gsub("%%$", "")))
  if n and n == n and n >= Fade.MIN and n <= Fade.MAX then return "strength", math.floor(n + 0.5) end
  return nil, "fade on | off | " .. Fade.MIN .. " to " .. Fade.MAX .. " (percent of full while you move) | marks on | off"
end

function Fade.step(f, dt, s)
  dt = tonumber(dt) or 0
  if dt < 0 then dt = 0 end
  local was = f.alpha
  s = isTable(s) and s or {}
  local strength = tonumber(s.strength) or Fade.DEFAULT
  if strength < Fade.MIN then strength = Fade.MIN elseif strength > Fade.MAX then strength = Fade.MAX end
  local low = strength / 100
  if s.on ~= true or s.moving == nil or s.busy == true then
    f.alpha, f.still, f.low = 1, Fade.HOLD, 1
    return f.alpha, f.alpha ~= was
  end
  local target
  if s.moving == true then
    f.still, f.low = 0, low
    target = low
  else
    f.still = f.still + dt
    target = f.still >= Fade.HOLD and 1 or f.alpha        -- held where it is for a moment, then back
  end
  local rate = (1 - low) / Fade.TIME                       -- full to low in TIME seconds, and back
  local a = f.alpha
  if a < target then a = math.min(target, a + rate * dt)
  elseif a > target then a = math.max(target, a - rate * dt) end
  if a > 0.999 then a = 1 end
  f.alpha = a
  return a, a ~= was
end
