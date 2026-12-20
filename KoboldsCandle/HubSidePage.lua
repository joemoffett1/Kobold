-- Kobold's Candle: compact details beside the map, with a full page link (slice S25, ticket M1-076,
-- 2026-12-14; notes/hub-side-page.md). DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua)
-- does. It fills the slot "sidePage" (NS.Hub.slot{ key = "sidePage", ... }): the window shows that slot in the side
-- rectangle for a supported pick while no quest is open (Window.lua's sideChoice; notes/hub.md
-- "3.3.2 A slot"). Loaded after WikiPage.lua. NOT SEEN IN GAME.
--
-- M1-150: the creature model's role, level and location, then its stock, lessons, quests and loot as applicable.
-- A scrolled column with independent four-row lists. The sidebar has no page limit or tabs. The rest is on the full page.
--
-- ONE reader. The page's model is the full page's own: NS.Wiki.page(entry) builds the registered page kind (for a
-- monster WikiCreature.build, over WikiData's facts) for an entry of OURS that is never put on the history, so the
-- small page and the full one can never disagree, and only what the Compendium shows of Forever shows here (the
-- hidden lists are the model's). The rows' texts are the model's own columns' (NS.WikiList.cell).
-- Data that fills in later: the build hands its work over (Wiki.wait ties it to OUR entry, Wiki.lua's `building`);
-- this file steps that work from its own OnUpdate, in bounded slices (HubSidePage.PUMP, as WikiPage.pump does for the
-- page on the history), and builds the model again as it fills. Hiding stops it; another monster cancels it.
--
-- Presses (no function is named `click`: noauto_test rule 6):
--   "< Back"           previous compact detail, then the cards or the hidden log
--   "Full page >"      NS.Hub.go(kind, id): the page in the same window (notes/hub-wiki-view.md)
--   "Show on map"      NS.WikiMap.show(the page's own picture spec): through NS.Hub.showOnMap; what it cannot show it
--                      says in chat itself (notes/hub-showonmap.md). Without WikiMap.lua: NS.Hub.showOnMap alone
--   a drop row         NS.Hub.go("item", id): the item's full page
--   a quest row        host.state:openQuest(id) with a return to this creature and scroll position
--   search drops        local filter, including world equipment. Escape restores the previous folds and position.
-- Nothing here names the game's actions file, acts on a quest or opens a popup.
--
-- Another kind of page small later (the plan's table: "a monster (or any page)"): add an entry to HubSidePage.KINDS
-- (the page kind, the tag, which of the page's blocks show and which columns) and Hub.sideContent will give that kind the slot.
--
--   HubSidePage.KINDS[rowKind] = { page, tag, blocks, columns, facts } (see KINDS below)
--   HubSidePage.viewOf(frame) -> the view (tests): key, title, sub, tag, sections, items, placed, off, total, cw, ...
--   HubSidePage.pressBack(frame), .pressFull(frame), .pressMap(frame), .pressItem(frame, item)
--   HubSidePage.step(frame) -> busy       one pump of the shown page's work (the frame's OnUpdate calls it)
--   HubSidePage.SIZE, .FONT, .WORDS, .PUMP

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubSidePage = NS.HubSidePage or {}
NS.HubSidePage = HubSidePage

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guard(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok
end

-- Sizes: the mock-up's (compactPage: padding 10 x 14, the drawer 410 wide); maxW: the content's widest on a wide
-- window (the side column can be far wider than 410: notes/hub.md "Very wide"), the rest is left empty at the right
HubSidePage.SIZE = { top = 38, padX = 12, padTop = 8, maxW = 560, scrollW = 3, wheel = 48, btnPadX = 9, btnPadY = 4,
  title = 30, sub = 18, button = 30, head = 30, group = 22, cols = 18, row = 22, visible = 4, line = 21, gap = 5,
  icon = 18, iconGap = 6, dot = 7, bottom = 16 }
-- The faces: the kit's roles at the mock-up's sizes (no role is added); serif = Friz Quadrata, sans = Arial Narrow
HubSidePage.FONT = {
  reward = { "body", 12 },
  title = { "title", 22 }, sub = { "line", 13 }, tag = { "small", 11 }, button = { "chip", 12 }, head = { "title", 16 },
  group = { "small", 11 }, cols = { "small", 10 }, row = { "pgBody", 13 }, cell = { "line", 12 }, line = { "line", 12 },
}
-- Our words (the owner has not read them; handed back with the slice)
HubSidePage.WORDS = {
  back = "< Back", full = "Full page >", map = "Show on map",
  backTip = "Back", fullTip = "Open its whole page in this window", mapTip = "Show it on Candle's map",
  rowTip = "Click: open its page.", questTip = "Click: open this quest at the side.",
}
-- How much of the page's slow work one frame does (WikiPage.PUMP's numbers): at most `steps` slices or `ms`
-- milliseconds by the game's clock, and the model built again at most every `every` seconds and once when done
HubSidePage.PUMP = { ms = 4, steps = 40, every = 0.25 }

-- What a picked row of each kind shows, every word and number the page model's own:
--   blocks    the model's sections, by title, in this order
--   columns   per block, the section's own columns by key (a key the section lacks is left out)
--   facts     a Facts block after the others: the info box's rows of these groups, then the model's fact lines, each
--             label once, in that order (the full page's info box and fact lines, the same words)
HubSidePage.KINDS = {
  spell = {
    page = "spell", tag = "Spell",
    blocks = { "Supported ranks", "Training" },
    columns = { ["Supported ranks"] = { "name", "level" }, Training = { "name", "fee" } },
    facts = { title = "Details", groups = {} },
  },
  creature = {
    page = "creature", tag = "Creature",
    blocks = { "Sells", "Teaches", "Quests", "Drops" },
    columns = { Sells = { "name", "price" }, Teaches = { "name", "fee" },
      Drops = { "name", "chance" }, Quests = { "name", "level", "side" } },
    facts = { title = "Facts", groups = { "About", "Reaction" } },
  },
}

HubSidePage.log = { builds = 0, steps = 0, presses = 0, last = nil }
HubSidePage.made = 0
local function frame(kind, parent)
  HubSidePage.made = HubSidePage.made + 1
  return CreateFrame(kind, nil, parent)
end

local function wiki() return isTable(NS.Wiki) and NS.Wiki or nil end
local function hub() return isTable(NS.Hub) and NS.Hub or nil end

local function font(fs, key)
  local f = HubSidePage.FONT[key]
  Skin().font(fs, f[1], f[2])
end
local function text(parent, key, colour)
  local fs = Skin().text(parent, HubSidePage.FONT[key][1], colour)
  font(fs, key)
  return fs
end
local function rect(parent, c, layer, sub, a) return Skin().rect(parent, c, layer, sub, a) end

local function tip(owner, rows) pcall(Skin().tipShow, owner, rows) end
local function untip() pcall(Skin().tipHide) end

-- the game's clock (debugprofilestop), read once; false off-game
local clock
local function now()
  if clock == nil then
    local f = rawget(_G, "debugprofilestop")
    clock = isFn(f) and f or false
    local WD = NS.WikiData
    if clock and isTable(WD) and isFn(WD.setClock) then pcall(WD.setClock, clock) end
  end
  if not clock then return nil end
  local ok, t = pcall(clock)
  return ok and tonumber(t) or nil
end

---------------------------------------------------------------------------------------------------------------
-- A button drawn around its label (no width is estimated): the label is placed, the button follows it
---------------------------------------------------------------------------------------------------------------

local function newHug(parent, words, onPress, tipText)
  local Z, C = HubSidePage.SIZE, Skin().C
  local b = frame("Button", parent)
  local fs = text(b, "button", C.hubText)
  call(fs, "SetText", words or "")
  call(b, "SetPoint", "TOPLEFT", fs, "TOPLEFT", -Z.btnPadX, Z.btnPadY)
  call(b, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", Z.btnPadX, -Z.btnPadY)
  local bg = rect(b, C.hubPanel, "BACKGROUND")
  call(bg, "SetAllPoints", b)
  local edge = Skin().edge(b, C.hubLine)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if isFn(onPress) then guard("the side page: a button", onPress) end end)
    b:SetScript("OnEnter", function(me)
      Skin().edgeColour(edge, C.hubGold)
      if tipText then tip(me, { { text = tipText } }) end
    end)
    b:SetScript("OnLeave", function() Skin().edgeColour(edge, C.hubLine) untip() end)
  end
  return b, fs
end

---------------------------------------------------------------------------------------------------------------
-- The page's model: the registered page kind built for an entry of ours (never on the history)
---------------------------------------------------------------------------------------------------------------

-- the picked row -> its kind's record, the page kind and the id; nil when nothing of ours is picked
function HubSidePage.pickOf(row)
  if not isTable(row) then return nil end
  local K = HubSidePage.KINDS[row.kind]
  if not K then return nil end
  local link = isTable(row.link) and row.link or nil
  local kind = (link and type(link.kind) == "string" and link.kind) or K.page
  local id = tonumber(link and link.id) or tonumber(row.id) or (link and link.id) or row.id
  if id == nil then return nil end
  return K, kind, id
end

local V = {}
V.__index = V
local views = setmetatable({}, { __mode = "k" })
function HubSidePage.viewOf(f) local v = views[f] or (isTable(f) and getmetatable(f) == V and f) or nil return v and v.view or nil end
local function objOf(f) return views[f] or (isTable(f) and getmetatable(f) == V and f) or nil end
HubSidePage.objOf = objOf

local function fields(t)
  local out = {}
  for k, x in pairs(t or {}) do
    if type(x) == "number" or type(x) == "string" or type(x) == "boolean" then out[k] = x end
  end
  return out
end

function HubSidePage.bookmark(f, values)
  local v = objOf(f)
  if not (v and v.live and v.key) then return end
  local d = v.drops
  local b = { key = v.key, trail = v.trail, off = v.restoreOff or v.off, queries = values(v.queries),
    offsets = values(v.offsets), target = v.target and values(v.target) }
  if d then
    local r = d.target
    b.drops = { query = d.query, kind = d.kind, closed = values(d.closed), offsets = values(d.offsets),
      saved = d.saved, target = r and { item = r.item, how = r.how, quest = r.quest,
        group = r.group, difficulty = r.difficulty } }
  end
  return b
end

-- Keep a bounded stack of small bookmarks on this map visit. Never retain a
-- section, a widget or an array of spawns. An individual map pin is a single point.
function V:remember()
  local b = HubSidePage.bookmark(self, fields)
  local r = self.row
  b.pick = { kind = r.kind, id = r.id, variant = r.variant, name = r.name, boss = r.boss,
    link = r.link and fields(r.link), origin = r.origin and fields(r.origin) }
  local at = r.at
  if at then
    b.zone = at.zone
    if at.points and #at.points == 1 then b.point = fields(at.points[1]) end
  end
  return b
end

local function trailCopy(trail, last)
  local out = {}
  for i = max(1, last - (NS.Wiki.HISTORY_MAX or 50) + 2), last do out[#out+1] = trail[i] end
  return out
end

function V:resume(b, trail)
  local pick = fields(b.pick)
  pick.link, pick.origin = b.pick.link, b.pick.origin
  if b.zone and b.zone == self.host.state.zone then
    if b.point then pick.at = { zone = b.zone, points = { b.point } }
    elseif pick.kind == "creature" and NS.HubShelfData then
      local row = NS.HubShelfData.creatureAt(pick.id, b.zone)
      if row then pick.at = row.at end
    end
  end
  local prev = {}
  for k, x in pairs(b) do prev[k] = x end
  prev.trail = trail
  HubSidePage.restore(self, prev)
  hub().select(pick)
end

-- Only the compact bookmark goes into a map visit. Rebuild a fresh return
-- action when the corresponding quest panel is restored, even across zones.
local questReturns = setmetatable({}, { __mode = "k" })
function HubSidePage.questBookmark(callback) return questReturns[callback] end

function HubSidePage.questReturn(f, b, zone)
  local v = objOf(f)
  if not v then return end
  local function back()
    local H = hub()
    if v.host.state.zone == zone and H.on() and not H.selected() then v:resume(b, b.trail) end
  end
  questReturns[back] = b
  return back
end

function HubSidePage.previous(row, move)
  for _, v in pairs(views) do
    local trail = v.trail
    if v.live and v.row == row and trail and #trail > 0 then
      if move then
        v:resume(trail[#trail], trailCopy(trail, #trail - 1))
        if row.origin then NS.HubSuggest.returnTo(row.origin) end
      end
      return true
    end
  end
  return false
end

function HubSidePage.restore(f, b)
  local v = objOf(f)
  if not v then return end
  v.returning, v.key = b, nil
end

-- the work handed over by the last build of our entry: given up (WikiData stops filling it) unless the history's
-- current page is the same one (the full page, just opened, may share WikiData's facts: they are left to it)
function V:letGo()
  local e = self.entry
  local w = e and e.work
  if not w then return end
  e.work = nil
  local W = wiki()
  local cur = W and isFn(W.current) and W.current() or nil
  if isTable(cur) and cur.kind == e.kind and cur.id == e.id then return end
  if isFn(w.cancel) then guard("the side page: giving up its data", w.cancel) end
end

local function pageAvailable(e)
  local W = wiki()
  return e and W and isFn(W.page) and (not isFn(W.registered) or W.registered(e.kind))
end

-- the model built again for our entry (Wiki.page: the page kind's build; a build that raises is Wiki's broken page)
function V:build()
  local W = wiki()
  if not pageAvailable(self.entry) then
    self.model = self.entry and { title = self.row.name or tostring(self.entry.id), placeholder = true,
      lead = "Creature details are unavailable." } or nil
    return
  end
  self.entry.picks.drops = "all" -- search the complete section, including shared equipment
  local ok, m = pcall(W.page, self.entry)
  if not ok then caught("the side page: its model", m) m = nil end
  self.model = isTable(m) and m or nil
  self.builds = (self.builds or 0) + 1
  HubSidePage.log.builds = HubSidePage.log.builds + 1
end

-- the entry's work while it is not done -> work | nil
function V:work()
  local e = self.entry
  local w = e and e.work
  if not w then return nil end
  if isFn(w.done) then
    local ok, d = pcall(w.done)
    if ok and d then return nil end
  elseif w.finished then
    return nil
  end
  return w
end

---------------------------------------------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------------------------------------------

local function create(parent, host)
  local Z, C, W = HubSidePage.SIZE, Skin().C, HubSidePage.WORDS
  local v = setmetatable({ host = host or {}, w = 410, h = 686, off = 0, total = 0, items = {}, live = false,
    pools = { fs = {}, row = {}, hug = {}, rect = {}, slider = {} }, offsets = {}, filters = {}, queries = {}, hints = {}, used = {}, view = {}, pumpT = 0, gen = 0 }, V)
  local f = frame("Frame", parent)
  v.frame = f
  call(f, "SetAllPoints", parent)
  call(rect(f, C.hubWin, "BACKGROUND"), "SetAllPoints", f)
  local edgeL = rect(f, C.hubGold, "BORDER")          -- the mock-up's drawer: a gold line on its left
  call(edgeL, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(edgeL, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(edgeL, "SetWidth", 1)

  -- Navigation stays in place while the body scrolls.
  local top = frame("Frame", f)
  v.top = top
  call(top, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, 0)
  call(top, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", 0, 0)
  call(top, "SetHeight", Z.top)
  call(top, "EnableMouse", true)
  v.backB, v.backFs = newHug(top, W.back, function() HubSidePage.pressBack(v) end, W.backTip)
  call(v.backFs, "SetPoint", "LEFT", top, "LEFT", Z.padX + Z.btnPadX, 0)
  v.dot = rect(top, C.hubRed, "ARTWORK")
  call(v.dot, "SetSize", Z.dot, Z.dot)
  call(v.dot, "SetPoint", "LEFT", v.backB, "RIGHT", 12, 0)
  v.tagFs = text(top, "tag", C.hubDim)
  call(v.tagFs, "SetPoint", "LEFT", v.dot, "RIGHT", 6, 0)
  v.fullB, v.fullFs = newHug(top, W.full, function() HubSidePage.pressFull(v) end, W.fullTip)
  call(v.fullFs, "SetPoint", "RIGHT", top, "RIGHT", -(Z.padX + Z.btnPadX), 0)
  local rule = rect(top, C.hubLine2, "BORDER")
  call(rule, "SetPoint", "BOTTOMLEFT", top, "BOTTOMLEFT", 0, 0)
  call(rule, "SetPoint", "BOTTOMRIGHT", top, "BOTTOMRIGHT", 0, 0)
  call(rule, "SetHeight", 1)

  -- the body: cut at its edges, scrolled by pixels (the content frame moves); a thin bar at the right shows where
  local body = frame("Frame", f)
  v.body = body
  call(body, "SetPoint", "TOPLEFT", top, "BOTTOMLEFT", 0, 0)
  call(body, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(body, "SetClipsChildren", true)
  call(body, "EnableMouseWheel", true)
  if isFn(body.SetScript) then
    body:SetScript("OnMouseWheel", function(_, d) guard("the side page: the wheel", function() v:Scroll(-(tonumber(d) or 0) * Z.wheel) end) end)
  end
  local content = frame("Frame", body)
  v.content = content
  call(content, "SetPoint", "TOPLEFT", body, "TOPLEFT", 0, 0)
  call(content, "SetSize", 400, 10)
  v.track = rect(body, C.hubWell, "BACKGROUND", 1)
  call(v.track, "SetPoint", "TOPRIGHT", body, "TOPRIGHT", -4, -2)
  call(v.track, "SetPoint", "BOTTOMRIGHT", body, "BOTTOMRIGHT", -4, 2)
  call(v.track, "SetWidth", Z.scrollW)
  v.thumb = rect(body, C.hubLine, "ARTWORK")
  call(v.thumb, "SetWidth", Z.scrollW)

  -- the top line lies over the list for the mouse (a row scrolled under it is not reached)
  local okL, bl = call(body, "GetFrameLevel")
  local L = ((okL and type(bl) == "number") and bl or 0) + 20
  call(top, "SetFrameLevel", L)
  call(v.backB, "SetFrameLevel", L + 1)
  call(v.fullB, "SetFrameLevel", L + 1)

  -- (M1-096) a right-click on the top line or the page's ground: the wiki menu for the monster shown (its full page,
  -- its name to copy); the left button there does nothing, as before. The wiki key reads the same subject.
  local WM = NS.WikiMenu
  if isTable(WM) and isFn(WM.tag) then
    local function subject() return HubSidePage.subjectOf(v) end
    for _, fr in ipairs({ top, body }) do
      WM.tag(fr, subject)
      call(fr, "EnableMouse", true)
      if isFn(fr.SetScript) then
        fr:SetScript("OnMouseUp", function(_, button)
          if button == "RightButton" then guard("the side page: its menu", HubSidePage.menu, v, fr) end
        end)
      end
    end
  end

  -- the page's slow work, stepped while this frame shows (never while hidden: `live` is ours, IsVisible the game's)
  if isFn(f.SetScript) then
    f:SetScript("OnUpdate", function(me, elapsed)
      if not v.live then return end
      if isTable(me) and isFn(me.IsVisible) then
        local okV, vis = pcall(me.IsVisible, me)
        if okV and vis == false then return end
      end
      guard("the side page's data", V.pump, v, elapsed)
    end)
  end
  views[f] = v
  -- (M1-236) the small face taken late: the rows' heights, the wrapped lines and every cut were measured in the fall
  -- back's letters. A page that shows lays ITSELF out again from its model, at the size it was last given (V:redraw
  -- measures afresh each time); its host may never do it.
  if isFn(Skin().onSmallFace) then
    Skin().onSmallFace(function() if v.live and v.entry then v:redraw() end end)
  end
  return v
end

function V:viewH() return max(1, self.h - HubSidePage.SIZE.top) end
-- the content's width: the column less its margins, never wider than SIZE.maxW
function V:contentW()
  local Z = HubSidePage.SIZE
  return max(120, min(Z.maxW, self.w - 2 * Z.padX - Z.scrollW - 4))
end

---------------------------------------------------------------------------------------------------------------
-- Only the items in view get a widget.
---------------------------------------------------------------------------------------------------------------

local function sectionOf(m, title)
  for _, s in ipairs(isTable(m) and m.sections or {}) do if s.title == title then return s end end
  return nil
end

-- the section's own columns, by key, in the kind's order
local function columnsOf(s, keys)
  local out = {}
  for _, k in ipairs(keys or {}) do
    for _, c in ipairs(isTable(s) and s.columns or {}) do
      if c.key == k then
        if k == "price" or (s.title == "Quests" and k == "level") then
          -- Leave space for the quest name or the whole pack price. The full
          -- page keeps its own column.
          local copy = {}
          for name, value in pairs(c) do copy[name] = value end
          if k == "price" then copy.width, copy.title = 118, "Base price" else copy.width = 40 end
          c = copy
        end
        out[#out + 1] = c
        break
      end
    end
  end
  return out
end

local function cellText(c, row)
  local WL = NS.WikiList
  if isTable(WL) and isFn(WL.cell) then
    local ok, t = pcall(WL.cell, c, row)
    if ok and type(t) == "string" then return t end
  end
  return ""
end

-- the value of the info box's row `label` in group `group` (nil when the row is there with no value, or absent)
local function infoValue(m, group, label)
  local ib = isTable(m) and isTable(m.infobox) and m.infobox or nil
  for _, g in ipairs(ib and ib.groups or {}) do
    if g.title == group then
      for _, r in ipairs(g.rows or {}) do if r.label == label then return r.value end end
    end
  end
  return nil
end

local function plainNoData()
  local WP = NS.WikiPage
  return (isTable(WP) and type(WP.NODATA) == "string") and WP.NODATA or "no data yet"
end
local function loadingWords()
  local WP = NS.WikiPage
  return (isTable(WP) and type(WP.LOADING) == "string") and WP.LOADING or "gathering..."
end
local function safe(t)
  local WP = NS.WikiPage
  if isTable(WP) and isFn(WP.safe) then local ok, s = pcall(WP.safe, t) if ok then return s end end
  return t
end

local SEP = " \194\183 "
local function heading(m, pic)
  local level, title = infoValue(m, "About", "Level"), infoValue(m, "About", "Title")
  local sub = level and ("Level " .. level) or nil
  if title then sub = sub and sub .. SEP .. title or title end
  if not pic then return sub, "No local position" end
  local zone, x, y = pic.zone, pic.x, pic.y
  if type(zone) == "string" and zone:match("^m%d+$") then
    zone = NS.Names.zone(zone)
  end
  local loc = {}
  if zone then loc[#loc + 1] = zone end
  if x and y then loc[#loc + 1] = string.format("%.1f, %.1f", x, y) end
  return sub, #loc > 0 and table.concat(loc, SEP) or nil
end

-- Only the applicable services. During the first read the model can be gathering
-- all four sections, even for a creature that has only one of them.
local function blocksOf(m, K)
  local order, loading = {}, false
  for _, title in ipairs(K.blocks) do
    local s = sectionOf(m, title)
    if s and s.loading and #s.rows == 0 then loading = true
    elseif s and (#s.rows > 0 or title == "Drops" or title == "Training") then
      if title == "Teaches" and m.tag == "Trainer" then table.insert(order, 1, s)
      else order[#order + 1] = s end
    end
  end
  return order, loading
end

local function rowDetail(s, r)
  if s.title ~= "Sells" and s.title ~= "Teaches" then return nil end
  local details = {}
  for _, c in ipairs(s.columns) do
    if (c.key == "level" or c.key == "skill") and (tonumber(r[c.key]) or 0) > 0 then
      details[#details + 1] = c.title .. " " .. cellText(c, r)
    elseif c.key == "stock" or c.key == "standing" then
      local value = cellText(c, r)
      if value ~= "" then details[#details + 1] = value end
    end
  end
  return #details > 0 and table.concat(details, SEP) or nil
end

-- Reuse each local edit box while scrolling and repainting. It only takes
-- keyboard input when clicked. Escape clears the filter before giving focus up.
local function filterBox(v, title)
  if v.filters[title] then return v.filters[title] end
  local b = Skin().editBox(v.content, "input", 150, 20)
  if not b then return end
  v.filters[title] = b
  local hint = text(b, "cell", Skin().C.hubDim)
  call(hint, "SetPoint", "LEFT", b, "LEFT", 6, 0)
  local hints = { Sells = "Search stock", Quests = "Search quests", Teaches = "Search lessons",
    Training = "Search trainers", ["Supported ranks"] = "Search ranks" }
  call(hint, "SetText", hints[title])
  local function change(q)
    local saved = title .. ":outer"
    if q == "" then
      v.off, v.offsets[saved] = v.offsets[saved] or v.off, nil
    elseif not v.offsets[saved] then
      v.offsets[saved] = v.off
    end
    v.target = nil
    v.queries[title], v.offsets[title .. ":filter"] = q, 0
    if title == "Quests" then
      for _, it in ipairs(v.items) do
        if it.kind == "group" then v.offsets[it.text .. ":filter"] = 0 end
      end
    end
    guard("the side page: search", V.redraw, v)
  end
  call(b, "SetScript", "OnTextChanged", function(me, user)
    local ok, t = call(me, "GetText")
    if user and ok and type(t) == "string" then change(t) end
  end)
  call(b, "SetScript", "OnEscapePressed", function(me)
    if (v.queries[title] or "") ~= "" then change("") else call(me, "ClearFocus") end
  end)
  call(b, "SetScript", "OnEnterPressed", function(me)
    local pick = v.target and v.target.title == title and v.target.n or nil
    call(me, "ClearFocus")
    for _, it in ipairs(v.items) do
      local chosen = it.kind == "row" and (pick and it.index == pick or (not pick and (not it.list or it.n > it.list.off)))
      if chosen and it.sec.title == title and it.link then
        guard("the side page: open item", HubSidePage.pressItem, v, it)
        break
      end
    end
  end)
  call(b, "SetScript", "OnKeyDown", function(_, key)
    guard("the side page: navigation", V.navigate, v, title, key)
  end)
  call(b, "SetScript", "OnTabPressed", function()
    guard("the side page: change section", V.tab, v, title)
  end)
  v.hints[title] = hint
  return b
end

-- Measure the actual fonts at layout time. Each viewport is the sum of its
-- visible rows, so one stock warning never doubles the height of the whole list.
function V:measureRows()
  local Z, sk = HubSidePage.SIZE, Skin()
  local fs = self.rowMeasure or text(self.content, "row", sk.C.hubText)
  self.rowMeasure = fs
  call(fs, "Hide")
  call(fs, "SetWordWrap", false)
  call(fs, "SetWidth", self:contentW())
  call(fs, "SetText", "Ag")
  font(fs, "row")
  self.rowHeight = max(Z.row, math.ceil(sk.textHeight(fs, "pgBody")) + 4)
  font(fs, "line")
  self.detailHeight = max(16, math.ceil(sk.textHeight(fs, "line")) + 2)
end

function V:items_()
  local Z, W = HubSidePage.SIZE, HubSidePage.WORDS
  local K = self.kindRec
  local m = self.model
  local items, y = {}, Z.padTop
  local view = { sections = {} }
  self:measureRows()
  self.serviceLists = {}
  if self.drops then self.drops.search = nil end
  local function add(it, h)
    it.y, it.h, it.baseY = y, h, y
    items[#items + 1] = it
    y = y + h
  end
  if not (K and isTable(m)) then self.items, self.total = items, y return view end
  add({ kind = "title", text = m.title or "" }, Z.title)
  -- a page with no blocks of ours (not in Forever, broken, a kind nobody registered): its lead line says why
  local hidden = m.placeholder or m.broken or (type(m.lead) == "string" and m.lead == (wiki() and wiki().HIDDEN))
  if hidden then
    if m.lead then add({ kind = "line", text = m.lead, tone = "dim" }, Z.line) end
    view.hidden = true
    self.items, self.total = items, y + Z.bottom
    return view
  end
  -- The full page defaults to its first zone. Keep a local pick on the map where it was found.
  local pic = isTable(m.infobox) and isTable(m.infobox.picture) and m.infobox.picture or nil
  local at = self.row and self.row.at
  local map = at and type(at.zone) == "string" and tonumber(at.zone:match("^m(%d+)$"))
  if map and (not pic or pic.map ~= map) and isTable(NS.HubPicks) and isFn(NS.HubPicks.of) then
    local p = NS.HubPicks.of(self.row, at.zone).points[1]
    if p then pic = { zone = at.zone, map = map, x = p[1], y = p[2], label = self.row.name } end
  end
  if K.page == "spell" then view.sub = m.sub else view.sub, view.location = heading(m, pic) end
  if view.sub then add({ kind = "sub", text = view.sub }, Z.sub) end
  if view.location then add({ kind = "sub", text = view.location }, Z.sub) end
  if pic and (pic.zone or pic.map) then
    y = y + 4
    add({ kind = "button", text = W.map, spec = pic }, Z.button)
    view.map = pic
  end
  if K.page == "spell" then
    local effect = sectionOf(m, "Effect")
    if effect and effect.text then
      add({ kind = "head", text = "Effect" }, Z.head)
      self.measure = self.measure or text(self.content, "line", Skin().C.hubText)
      call(self.measure, "Hide")
      call(self.measure, "SetWordWrap", true)
      call(self.measure, "SetWidth", self:contentW())
      call(self.measure, "SetText", safe(effect.text))
      local ok, h = call(self.measure, "GetStringHeight")
      add({ kind = "effect", text = effect.text }, max(Z.line, (ok and tonumber(h) or 38) + 8))
    end
  end
  local blocks, loading = blocksOf(m, K)
  for _, s in ipairs(blocks) do
    local title = s.title
    local rec = { title = title, rows = 0, groups = {}, lines = {} }
    view.sections[#view.sections + 1] = rec
    y = y + Z.gap
    local rows, query, box = s.rows
    if title == "Sells" or title == "Teaches" or title == "Quests" or (K.page == "spell" and #rows > 0) then
      box = filterBox(self, title)
      query = NS.Names.fold(self.queries[title] or "")
      if query then
        local name, matches = s.columns[1], {}
        for _, r in ipairs(rows) do
          if (NS.Names.fold(cellText(name, r)) or ""):find(query, 1, true) then matches[#matches + 1] = r end
        end
        rows = matches
      end
    end
    local label = box and title ~= "Quests" and (title .. SEP .. #rows) or title
    local head = { kind = "head", text = label, filter = box and title }
    add(head, Z.head)
    if #s.rows == 0 then
      rec.empty = s.empty or plainNoData()
      add({ kind = "line", text = rec.empty, tone = "faint" }, Z.line)
    elseif #rows == 0 then
      local miss = title == "Sells" and "No matching stock." or title == "Quests" and "No matching quests." or "No matching lessons."
      if K.page == "spell" then miss = "No matches." end
      add({ kind = "line", text = miss, tone = "dim" }, Z.line)
    elseif title == "Drops" then
      NS.HubDrops.add(self, add, s, rec, columnsOf(s, K.columns.Drops))
      head.text = title .. SEP .. self.drops.index.count
    else
      local cols = columnsOf(s, K.columns and K.columns[title])
      add({ kind = "cols", cols = cols, inset = (box or K.page == "spell") and #rows > Z.visible and 12 or 0 }, Z.cols)
      local groups = s.groups or { { rows = rows } }
      local details
      if title == "Quests" then
        groups, details = NS.WikiCreature.previewQuests(rows, self.entry.id, NS.env())
      end
      for _, g in ipairs(groups) do
        if g.title then
          add({ kind = "group", text = g.title, sub = g.sub }, Z.group)
          rec.groups[#rec.groups + 1] = g.title .. (g.sub and (" " .. g.sub) or "")
        end
        -- Each open service or quest status has its own viewport. Keep the
        -- complete list and reuse the same four row buttons as the offset moves.
        local count, list = #(g.rows or {})
        if title ~= "Drops" and count > Z.visible then
          local key = query and ((g.title or title) .. ":filter") or g.title or title
          list = { key = key, count = count, off = NS.WikiList.clamp(self.offsets[key], count, Z.visible),
            y = y, entry = self.entry }
          self.serviceLists[title] = list
        end
        for i, r in ipairs(g.rows or {}) do
          local link
          if isFn(s.link) then local okL, l = pcall(s.link, r) if okL and isTable(l) then link = l end end
          local detail = details and details[r] or rowDetail(s, r)
          add({ kind = "row", row = r, cols = cols, link = link, sec = s, n = i, detail = detail,
            entry = self.entry, list = list, index = rec.rows + 1 }, self.rowHeight + ((detail or title == "Teaches") and self.detailHeight or 0))
          rec.rows = rec.rows + 1
          -- the row's texts as drawn, in order (the tests compare them with the full page's own cells)
          local t = { g.title or "" }
          for _, c in ipairs(cols) do t[#t + 1] = cellText(c, r) end
          rec.lines[#rec.lines + 1] = table.concat(t, "|")
        end
        if list then
          y = list.y
          add({ kind = "slider", list = list }, 0)
        end
      end
      if s.loading then rec.loading = true add({ kind = "line", text = loadingWords(), tone = "faint" }, Z.line) end
    end
  end
  if loading then add({ kind = "line", text = loadingWords(), tone = "dim" }, Z.line) end
  -- Facts: the full page's info box rows of the kind's groups, then its fact lines; each label once
  if K.facts then
    local rows, seen = {}, { Level = true, Title = true }
    local function put(label, value)
      if type(label) ~= "string" or label == "" or seen[label] then return end
      seen[label] = true
      if value ~= nil and value ~= "" then rows[#rows + 1] = { label = label, value = tostring(value) } end
    end
    local ib = isTable(m.infobox) and m.infobox or nil
    for _, gname in ipairs(K.facts.groups or {}) do
      for _, g in ipairs(ib and ib.groups or {}) do
        if g.title == gname then for _, r in ipairs(g.rows or {}) do put(r.label, r.value) end end
      end
    end
    for _, line in ipairs(isTable(m.facts) and m.facts or {}) do
      for _, f in ipairs(line) do put(f.label, f.value) end
    end
    if #rows > 0 then
      y = y + Z.gap
      add({ kind = "head", text = K.facts.title }, Z.head)
      for _, r in ipairs(rows) do add({ kind = "fact", label = r.label, value = r.value }, Z.line) end
      view.facts = rows
    end
  end
  if #blocks == 0 and not loading and not view.facts then
    add({ kind = "line", text = plainNoData(), tone = "dim" }, Z.line)
  end
  self.items, self.baseHeight = items, y + Z.bottom
  self:flow()
  return view
end

---------------------------------------------------------------------------------------------------------------
-- Pools: a widget of each kind taken in order for the items in view; the rest hidden
---------------------------------------------------------------------------------------------------------------

function V:take(kind, make)
  local pool = self.pools[kind]
  self.used[kind] = (self.used[kind] or 0) + 1
  local i = self.used[kind]
  local x = pool[i]
  if not x then x = make() pool[i] = x end
  return x
end
-- every pooled thing is a record of ours: { b = button } (its texts are its children), { fs = text }, { t = texture }
function V:hideRest()
  for kind, pool in pairs(self.pools) do
    for i = (self.used[kind] or 0) + 1, #pool do
      local x = pool[i]
      x.item, x.list = nil, nil
      if x.b then call(x.b, "Hide") end
      if x.fs and not x.b then call(x.fs, "Hide") end
      if x.t then call(x.t, "Hide") end
    end
  end
end

-- The column's base positions exclude scrollable service lists. Insert
-- only their current rows. Keep the other sections' offsets independent.
function V:flow()
  local extra, height = 0, 0
  for _, it in ipairs(self.items) do
    if it.kind == "row" and it.list then
      local slot = it.n - it.list.off
      it.inList = slot > 0 and slot <= HubSidePage.SIZE.visible
      if it.inList then
        it.y = it.list.y + extra + height
        height = height + it.h
      end
    else
      it.y = it.baseY + extra
      if it.kind == "slider" then
        it.h = height
        extra, height = extra + height, 0
      end
    end
  end
  self.total = self.baseHeight + extra
end

local function reverseTab()
  local shift = rawget(_G, "IsShiftKeyDown")
  if not isFn(shift) then return false end
  local ok, down = pcall(shift)
  return ok and down
end

function V:tab(title)
  local sections, index = {}, nil
  for _, it in ipairs(self.items) do
    local key = it.filter or (it.kind == "dropSearch" and "Drops")
    if key then
      sections[#sections+1] = { key = key, y = it.y, h = it.h }
      if key == title then index = #sections end
    end
  end
  if not index or #sections < 2 then
    if title ~= "Drops" then self:navigate(title, "DOWN") end
    return
  end
  local nextSection = sections[(index - 1 + (reverseTab() and -1 or 1)) % #sections + 1]
  local k = nextSection.key
  local box = k == "Drops" and self.dropControls.box or self.filters[k]
  self.off = min(nextSection.y, max(self.off, nextSection.y + nextSection.h - self:viewH()))
  self.target = nil
  self:place()
  call(box, "SetFocus")
  if k == "Drops" then
    NS.HubDrops.choose(self.drops)
    if not self.drops.matches or self.drops.matches.count > 0 then NS.HubDrops.navigate(self, "TAB") end
  else self:navigate(k, "FIRST") end
end

-- Only a clicked edit box supplies these keys. Never intercept the game's bindings.
function V:navigate(title, key)
  if not self.live or not self.entry or title == "Drops" then return end
  local rows, first = {}, nil
  for _, it in ipairs(self.items) do
    if it.kind == "row" and it.sec.title == title then
      rows[it.index] = it
      if not first and (not it.list or it.n > it.list.off) then first = it.index end
    end
  end
  if not first then return end
  local n = self.target and self.target.title == title and self.target.n or first
  local visible, jump = HubSidePage.SIZE.visible, 0
  if key == "FIRST" then n = first
  elseif key == "HOME" then n = 1
  elseif key == "END" then n = #rows
  elseif key == "PAGEUP" then jump = -visible
  elseif key == "PAGEDOWN" then jump = visible
  elseif key == "UP" then n = n - 1
  elseif key == "DOWN" then n = n + 1
  else return end
  n = max(1, min(#rows, n + jump))
  local item = rows[n]
  self.target = { title = title, n = n, id = item.link and item.link.id, variant = item.link and item.link.variant }
  local list, y, height = item.list, item.y, item.h
  if list then
    local off = max(item.n - visible, min(list.off + jump, item.n - 1))
    off = NS.WikiList.clamp(off, list.count, visible)
    list.off, self.offsets[list.key] = off, off
    self:flow()
    y = item.y
  end
  -- A row can be above or below the outer viewport as well as inside a long group.
  self.restoreOff = nil
  self.off = min(y, max(self.off, y + height - self:viewH()))
  self:place()
end

function V:scrollList(list, off)
  if not (self.live and list and list.entry == self.entry) then return false end
  local n = NS.WikiList.clamp(off, list.count, HubSidePage.SIZE.visible)
  if n == list.off then return false end
  self.offsets[list.key], list.off, self.target = n, n, nil
  self:flow()
  self:place()
  return true
end

local function wheel(v, list, delta)
  if not (list and v:scrollList(list, list.off - delta)) then
    v:Scroll(-delta * HubSidePage.SIZE.wheel)
  end
end

local function newSlider(v)
  local b = frame("Slider", v.content)
  local C = Skin().C
  local w = { b = b, thumb = rect(b, C.hubGold, "ARTWORK") }
  call(b, "SetOrientation", "VERTICAL")
  call(b, "SetValueStep", 1)
  call(b, "SetObeyStepOnDrag", true)
  call(b, "EnableMouse", true)
  call(b, "EnableMouseWheel", true)
  call(rect(b, C.hubWell, "BACKGROUND"), "SetAllPoints", b)
  call(b, "SetScript", "OnValueChanged", function(_, n)
    if w.list then guard("the side page: section scroll", V.scrollList, v, w.list, floor(n + 0.5)) end
  end)
  call(b, "SetScript", "OnMouseWheel", function(_, d)
    guard("the side page: section wheel", wheel, v, w.list, d)
  end)
  return w
end

function V:paintSlider(it, x, cw)
  local w = self:take("slider", function() return newSlider(self) end)
  local list, visible = it.list, HubSidePage.SIZE.visible
  local y, h = NS.WikiList.thumb(it.h, visible, list.count, list.off)
  w.list = nil -- setting the range can itself trigger OnValueChanged
  call(w.b, "ClearAllPoints")
  call(w.b, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + cw, -it.y)
  call(w.b, "SetSize", 7, it.h)
  call(w.b, "SetMinMaxValues", 0, list.count - visible)
  call(w.b, "SetValue", list.off)
  call(w.thumb, "ClearAllPoints")
  call(w.thumb, "SetPoint", "TOPLEFT", w.b, "TOPLEFT", 0, -y)
  call(w.thumb, "SetSize", 7, h)
  call(w.b, "SetThumbTexture", w.thumb)
  call(w.b, "Show")
  w.list = list
end

-- A row is reused when scrolling and when changing subjects. Only the current entry
-- can supply an item. Both hover and mouse click resolve it through this same path.
local function rowItem(v, it)
  if not (v.live and it and v.entry and it.entry == v.entry) then return end
  if it.dropGroup and (not v.drops or it.sec ~= v.drops.section) then return end
  if it.link then return it.link.kind == "item" and tonumber(it.link.id) or nil end
  if it.sec and isFn(it.sec.itemOf) then
    local ok, id = pcall(it.sec.itemOf, it.row)
    if ok then return tonumber(id) end
  end
end

local function newRow(v)
  local Z, C = HubSidePage.SIZE, Skin().C
  local w = { cells = {} }
  local b = frame("Button", v.content)
  w.b = b
  call(b, "EnableMouse", true)
  call(b, "EnableMouseWheel", true)
  call(b, "SetScript", "OnMouseWheel", function(_, d)
    if w.item and w.item.dropGroup then
      guard("the side page: drops wheel", NS.HubDrops.wheel, v, w.item.dropGroup, d)
    else
      guard("the side page: row wheel", wheel, v, w.item and w.item.list, d)
    end
  end)
  -- (M1-096) the right button too: a right-click on a drop or quest row opens the wiki menu for its item or quest
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  local WM = NS.WikiMenu
  if isTable(WM) and isFn(WM.tag) then WM.tag(b, function() return HubSidePage.subjectOfItem(w.item) end) end
  -- the hover fill is a BACKGROUND texture shown on enter (a texture of the highlight layer would draw over the text in the game)
  w.hover = rect(b, C.hubPanel2, "BACKGROUND")
  call(w.hover, "SetAllPoints", b)
  call(w.hover, "Hide")
  w.rule = rect(b, C.hubLine2, "BORDER")
  call(w.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(w.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(w.rule, "SetHeight", 1)
  w.iconBg = rect(b, C.hubLine2, "ARTWORK")
  call(w.iconBg, "SetSize", Z.icon, Z.icon)
  call(w.iconBg, "SetPoint", "LEFT", b, "LEFT", 0, 0)
  w.icon = b:CreateTexture(nil, "OVERLAY")
  call(w.icon, "SetPoint", "TOPLEFT", w.iconBg, "TOPLEFT", 1, -1)
  call(w.icon, "SetPoint", "BOTTOMRIGHT", w.iconBg, "BOTTOMRIGHT", -1, 1)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" then guard("the side page: a row's menu", HubSidePage.menuItem, v, w.item, b) return end
      if Skin().itemPress(button, rowItem(v, w.item)) then return end
      HubSidePage.pressItem(v, w.item)
    end)
    b:SetScript("OnEnter", function(me) HubSidePage.enterRow(v, w) end)
    b:SetScript("OnLeave", function()
      call(w.hover, "SetShown", w.item and w.item.selected == true)
      untip()
      if v.hovered == w then v.hovered = nil end
    end)
  end
  -- (M1-096) the corner spot on a drop's icon (an item: not on a quest row), the same menu (review L4)
  if isTable(WM) and isFn(WM.spot) then
    w.spot = WM.spot(b, w.iconBg, function()
      local s = HubSidePage.subjectOfItem(w.item)
      return (s and s.kind == "item") and s or nil
    end)
  end
  return w
end

-- the pointer on a row: its fill and its item's tooltip. Said again after a scroll or a repaint (the rows are pooled by
-- place, so the row under a still pointer may now hold another item: WikiList's refreshTip, the same need)
function HubSidePage.enterRow(v, w)
  local C = Skin().C
  v.hovered = w
  call(w.hover, "Show")
  local it = w.item
  if not isTable(it) then return end
  local me = w.b
  local isQuest = isTable(it.link) and it.link.kind == "quest"
  local rows = { { text = w.name or "" } }
  if it.detail then rows[#rows + 1] = { text = it.detail } end
  if it.link then rows[#rows + 1] = { text = isQuest and HubSidePage.WORDS.questTip or HubSidePage.WORDS.rowTip, colour = C.dim } end
  HubSidePage.log.tip = w.name
  local s = it.sec
  if isTable(s) and isFn(s.tip) then
    local okT, more = pcall(s.tip, it.row)
    if okT and isTable(more) then for _, l in ipairs(more) do rows[#rows + 1] = l end end
  end
  if s and isFn(s.spellOf) and NS.WikiPage and isFn(NS.WikiPage.spellTip) then
    local ok, shown = pcall(NS.WikiPage.spellTip, me, s.spellOf(it.row), rows)
    if ok and shown then return end
  end
  local item = rowItem(v, it)
  local QS = NS.QuestSheet
  if tonumber(item) and isTable(QS) and isFn(QS.itemTip) then
    local okQ, drew = pcall(QS.itemTip, me, tonumber(item), rows)
    if okQ and drew then return end
  end
  tip(me, rows)
end

local function cellFs(w, i)
  local fs = w.cells[i]
  if not fs then
    fs = text(w.b, i == 1 and "row" or "cell", Skin().C.hubText)
    w.cells[i] = fs
  end
  return fs
end

local function qualityRgb(row, c)
  if not (isTable(c) and c.quality) then return nil end
  local q = c.quality == true and row.quality or nil
  if isFn(c.quality) then local ok, r = pcall(c.quality, row) q = ok and r or nil end
  q = tonumber(q)
  if not q or q == 1 then return nil end
  local ok, r, g, b = pcall(Skin().qualityColour, q)
  if ok and type(r) == "number" then return { r, g, b } end
  return nil
end

function V:paintRow(w, it, x, y, width)
  local Z, C = HubSidePage.SIZE, Skin().C
  w.item = it
  local b = w.b
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  -- Ask only for visible lessons and accept literal rank subtext, never guess from order.
  if it.sec.title == "Teaches" and not it.rankRead then
    local facts = NS.Wiki.spellFacts(it.row.spell)
    local rank = facts and facts.subtext
    if type(rank) == "string" and rank:match("^Rank %d+$") then
      it.detail = it.detail and rank .. SEP .. it.detail or rank
    end
    it.rankRead = true
  end
  local height = it.h
  local target = self.target
  if not w.focus then w.focus = rect(b, C.hubGold, "BACKGROUND", nil, 0.17) call(w.focus, "SetAllPoints", b) end
  call(w.focus, target and target.title == it.sec.title and target.n == it.index and "Show" or "Hide")
  if it.dropGroup then width = width - 10 end
  call(w.hover, "SetShown", it.selected == true or self.hovered == w)
  call(b, "SetSize", width, height)
  call(b, "Show")
  local cols, row = it.cols, it.row
  if it.detail then
    w.detail = w.detail or text(b, "line", C.hubDim)
    call(w.detail, "ClearAllPoints")
    call(w.detail, "SetPoint", "TOPLEFT", b, "TOPLEFT", 0, -self.rowHeight)
    call(w.detail, "SetWidth", width)
    call(w.detail, "SetJustifyH", "LEFT")
    call(w.detail, "SetWordWrap", false)
    call(w.detail, "SetText", safe(it.detail))
    call(w.detail, "Show")
  elseif w.detail then call(w.detail, "Hide") end
  local first = cols[1]
  local spec
  if first and isFn(first.withIcon) then local ok, s = pcall(first.withIcon, row) spec = ok and s or nil
  elseif first and first.withIcon == true then spec = row.icon end
  local lead = 0
  if spec ~= nil then
    call(w.iconBg, "ClearAllPoints")
    call(w.iconBg, "SetPoint", "LEFT", b, "LEFT", 0, it.detail and (height - self.rowHeight) / 2 or 0)
    call(w.iconBg, "Show")
    local WP = NS.WikiPage
    if isTable(WP) and isFn(WP.paintIcon) then pcall(WP.paintIcon, w.icon, spec) end
    lead = Z.icon + Z.iconGap
  else
    call(w.iconBg, "Hide")
    call(w.icon, "Hide")
  end
  local WL = NS.WikiList
  local boxes = (isTable(WL) and isFn(WL.fit)) and WL.fit(cols, width - lead) or {}
  local shown = 0
  for i, bx in ipairs(boxes) do
    local fs = cellFs(w, i)
    shown = i
    local t = safe(cellText(bx.col, row))
    if i == 1 then w.name = t end
    call(fs, "ClearAllPoints")
    call(fs, "SetPoint", "LEFT", b, "LEFT", lead + bx.x, it.detail and (height - self.rowHeight) / 2 or 0)
    call(fs, "SetWidth", bx.w)
    call(fs, "SetJustifyH", bx.align or "LEFT")
    call(fs, "SetText", t)
    local ink = (i == 1) and (qualityRgb(row, bx.col) or (isTable(it.link) and it.link.kind == "quest" and C.hubBlue) or C.hubText)
      or (bx.col.kind == "money" and C.hubGold) or C.hubDim
    Skin().ink(fs, ink)
    call(fs, "Show")
    it.texts = it.texts or {}
    it.texts[i] = t
  end
  for i = shown + 1, #w.cells do call(w.cells[i], "Hide") end
end

function V:fsAt(key, colour, x, y, width, words, justify, wrap)
  local fs = self:take("fs", function() return { fs = text(self.content, key, colour) } end).fs
  font(fs, key)
  Skin().ink(fs, colour)
  call(fs, "SetWordWrap", wrap == true)
  call(fs, "ClearAllPoints")
  call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(fs, "SetWidth", width)
  call(fs, "SetJustifyH", justify or "LEFT")
  call(fs, "SetText", words or "")
  call(fs, "Show")
  return fs
end

-- the items in view drawn; the content moved to the scroll place
function V:place()
  local Z, C = HubSidePage.SIZE, Skin().C
  local viewH = self:viewH()
  self.off = max(0, min(floor(self.off + 0.5), max(0, self.total - viewH)))
  local off = self.off
  self.used = {}
  local x, cw = Z.padX, self:contentW()
  call(self.content, "ClearAllPoints")
  call(self.content, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", 0, off)
  call(self.content, "SetSize", max(1, self.w - Z.scrollW), max(1, self.total))
  local placed, active = 0, {}
  for _, it in ipairs(self.items) do
    if it.filter then
      local k, b = it.filter, self.filters[it.filter]
      local q = self.queries[k] or ""
      local _, current = call(b, "GetText")
      if current ~= q then call(b, "SetText", q) end
      call(self.hints[k], "SetShown", q == "")
      call(b, "ClearAllPoints")
      call(b, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + cw, -(it.y + 4))
      call(b, "Show")
      active[k] = true
    end
    local y = it.y
    if it.inList ~= false and y + it.h > off and y < off + viewH then
      placed = placed + 1
      if it.kind == "title" then
        self:fsAt("title", C.hubGold, x, it.y + 4, cw, safe(it.text))
      elseif it.kind == "sub" then
        self:fsAt("sub", C.hubDim, x, it.y + 2, cw, safe(it.text))
      elseif it.kind == "effect" then
        self:fsAt("line", C.hubText, x, it.y + 4, cw, safe(it.text), "LEFT", true)
      elseif it.kind == "line" then
        self:fsAt("line", it.tone == "dim" and C.hubDim or C.hubFaint, x, it.y + 4, cw, safe(it.text))
      elseif it.kind == "fact" then
        -- a two-column table: the label column a fixed share of the content, each text cut by the client at its box
        local lw = floor(cw * 0.42)
        self:fsAt("line", C.hubDim, x, it.y + 4, lw - 8, safe(it.label))
        local kind = Skin().factReward[it.label]
        self:fsAt(kind and "reward" or "line", Skin().rewardColour(kind) or C.hubText, x + lw, it.y + 4, cw - lw, safe(it.value))
        local r = self:take("rect", function() return { t = rect(self.content, C.hubLine2, "BORDER") } end)
        call(r.t, "ClearAllPoints")
        call(r.t, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(it.y + it.h - 1))
        call(r.t, "SetSize", cw, 1)
        call(r.t, "Show")
      elseif it.kind == "head" then
        self:fsAt("head", C.hubGold, x, it.y + 8, it.filter and cw - 158 or cw, safe(it.text))
        local r = self:take("rect", function() return { t = rect(self.content, C.hubLine2, "BORDER") } end)
        call(r.t, "ClearAllPoints")
        call(r.t, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(it.y + it.h - 2))
        call(r.t, "SetSize", cw, 1)
        call(r.t, "Show")
      elseif it.kind == "group" then
        local fs = self:fsAt("group", C.hubDim, x, it.y + 6, cw, safe(tostring(it.text):upper()))
        if it.sub then
          -- the count after the group's name: anchored to the name's own right edge, never placed by an estimate
          call(fs, "SetWidth", 0)
          local s2 = self:fsAt("group", C.hubFaint, x, it.y + 6, 0, safe(it.sub))
          call(s2, "ClearAllPoints")
          call(s2, "SetPoint", "LEFT", fs, "RIGHT", 8, 0)
        end
      elseif it.kind == "cols" then
        local WL = NS.WikiList
        local lead = (it.cols[1] and it.cols[1].withIcon) and (Z.icon + Z.iconGap) or 0
        local boxes = (isTable(WL) and isFn(WL.fit)) and WL.fit(it.cols, cw - lead - (it.inset or 0)) or {}
        for _, bx in ipairs(boxes) do
          local t = tostring(bx.col.title or "")
          if t ~= "" then self:fsAt("cols", C.hubFaint, x + lead + bx.x, it.y + 4, bx.w, safe(t:upper()), bx.align) end
        end
      elseif it.kind == "row" then
        local w = self:take("row", function() return newRow(self) end)
        self:paintRow(w, it, x, y, it.list and cw - 12 or cw)
      elseif it.kind == "slider" then
        self:paintSlider(it, x, cw)
      elseif it.kind == "button" then
        local h = self:take("hug", function()
          local o = {}
          o.b, o.fs = newHug(self.content, HubSidePage.WORDS.map, function() HubSidePage.pressMap(self) end, HubSidePage.WORDS.mapTip)
          return o
        end)
        call(h.fs, "ClearAllPoints")
        call(h.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + Z.btnPadX, -(it.y + 6 + Z.btnPadY))
        call(h.fs, "Show")
        call(h.b, "Show")
      end
    end
  end
  for k, b in pairs(self.filters) do
    if not active[k] then call(b, "Hide") end
  end
  self:hideRest()
  NS.HubDrops.place(self)
  -- the thin bar: shown only when there is more than the view holds
  local over = self.total - viewH
  if over > 0 then
    local th = max(24, floor(viewH * viewH / self.total))
    local ty = floor((viewH - th) * off / over)
    call(self.thumb, "ClearAllPoints")
    call(self.thumb, "SetPoint", "TOPRIGHT", self.body, "TOPRIGHT", -4, -ty)
    call(self.thumb, "SetHeight", th)
    call(self.thumb, "Show")
    call(self.track, "Show")
  else
    call(self.thumb, "Hide")
    call(self.track, "Hide")
  end
  self.view.placed, self.view.off, self.view.total, self.view.viewH = placed, off, self.total, viewH
  -- the row under the pointer: its tooltip said again for the item it holds now, or put away when it is not used
  local hw = self.hovered
  if hw then
    local used = false
    for i = 1, self.used.row or 0 do if self.pools.row[i] == hw then used = true end end
    if used then HubSidePage.enterRow(self, hw)
    else call(hw.hover, "Hide") untip() self.hovered = nil HubSidePage.log.tip = nil end
  end
end

function V:ScrollTo(off)
  local o = max(0, min(floor((tonumber(off) or 0) + 0.5), max(0, self.total - self:viewH())))
  if o == self.off then return false end
  self.off, self.restoreOff = o, nil
  self:place()
  return true
end
function V:Scroll(px) return self:ScrollTo(self.off + (tonumber(px) or 0)) end

-- the model laid out into items and placed (the scroll place kept, clamped)
function V:redraw()
  local m = self.model
  local sv = self:items_()
  local v = self.view
  v.key, v.kind, v.id = self.key, self.entry and self.entry.kind, self.entry and self.entry.id
  v.title, v.sub, v.location = m and m.title, sv.sub, sv.location
  v.tag = m and m.tag or (self.kindRec and self.kindRec.tag)
  v.sections, v.map, v.hidden, v.facts, v.notes = sv.sections, sv.map, sv.hidden, sv.facts, sv.notes
  v.items, v.cw, v.w, v.h = self.items, self:contentW(), self.w, self.h
  v.builds, v.ready = self.builds, self:work() == nil
  -- Loading may show just a header. Clamp the remembered position only after
  -- all content arrives, unless a new user scroll has already replaced it.
  if v.ready and self.restoreOff then
    self.off, self.restoreOff = self.restoreOff, nil
    local target = self.target
    if target and target.id then
      local near
      for _, item in ipairs(self.items) do
        if item.kind == "row" and item.sec.title == target.title then
          if item.link and item.link.id == target.id and item.link.variant == target.variant then near = item break end
          if not near or item.index <= target.n then near = item end
        end
      end
      if near then
        target.n = near.index
        local list = near.list
        if list then
          list.off = max(near.n - HubSidePage.SIZE.visible, min(list.off, near.n - 1))
          self.offsets[list.key] = list.off
          self:flow()
        end
      else self.target = nil end
    end
  end
  if self.drops and self.drops.reveal then
    for _, it in ipairs(self.items) do
      if it.selected then
        self.off = min(it.y, max(self.off, it.y + it.h - self:viewH()))
        self.drops.reveal = false
        break
      end
    end
  end
  v.tabs = m and m.tabs and #m.tabs or 0
  call(self.fullB, pageAvailable(self.entry) and isFn(wiki().open) and "Show" or "Hide")
  call(self.tagFs, "SetText", safe((v.tag or ""):upper()))
  self:place()
end

---------------------------------------------------------------------------------------------------------------
-- The slot's parts
---------------------------------------------------------------------------------------------------------------

-- the picked row shown: a new page when another monster was picked (scroll to the top), the same one kept
function V:show(row)
  local K, kind, id = HubSidePage.pickOf(row)
  local key = K and (kind .. ":" .. tostring(id)) or nil
  if key ~= self.key then
    local trail
    if self.entry and self.row and self.key and not self.returning then
      trail = trailCopy(self.trail, self.trail and #self.trail or 0)
      local prev = self:remember()
      prev.trail = nil
      trail[#trail+1] = prev
    end
    self.trail = trail
    self.row = row
    if self.hovered then untip() self.hovered = nil end
    NS.HubDrops.leave(self, true)
    self:letGo()
    for _, b in pairs(self.filters) do call(b, "ClearFocus") end
    self.key, self.kindRec, self.off, self.offsets, self.queries, self.target = key, K, 0, {}, {}, nil
    self.restoreOff = nil
    if self.returning and self.returning.key == key then
      local prev = self.returning
      self.trail, self.restoreOff = prev.trail, prev.off
      self.offsets, self.queries = fields(prev.offsets), fields(prev.queries)
      self.target = prev.target and fields(prev.target)
      local d = prev.drops
      if d then
        self.drops = { query = d.query, kind = d.kind, saved = d.saved, closed = fields(d.closed),
          offsets = fields(d.offsets), target = d.target and fields(d.target) }
      end
    end
    self.returning = nil
    self.entry = key and { kind = kind, id = id, variant = row.variant, picks = {} } or nil
    self.pumpT = 0
    self:build()
  elseif key and not self.entry then
    -- shown again after a hide gave its work up: built afresh, the scroll place kept
    self.restoreOff = self.restoreOff or self.off
    self.entry = { kind = kind, id = id, variant = row.variant, picks = {} }
    self:build()
  elseif key and kind == "spell" and self.entry.variant ~= row.variant then
    self:letGo()
    untip()
    self.entry = { kind = kind, id = id, variant = row.variant, picks = {} }
    self.offsets.Training, self.offsets["Training:filter"], self.queries.Training = nil, nil, nil
    self:build()
  elseif key and not self.model then
    self:build()
  end
  self.row = row
  self:redraw()
end

function V:Layout(w, h)
  w, h = tonumber(w), tonumber(h)
  if w and w > 0 then self.w = w end
  if h and h > 0 then self.h = h end
  if self.live and self.entry then self:redraw() end
end

function V:Paint(scopes, env)
  self.live = true
  local H = hub()
  local row = H and isFn(H.selected) and H.selected() or nil
  self:show(row)
end

function V:Hide()
  self.live = false
  for _, b in pairs(self.filters) do call(b, "ClearFocus") end
  self:letGo()
  self.entry, self.row = nil, nil
  if self.hovered then call(self.hovered.hover, "Hide") self.hovered = nil end
  untip()
  -- the window closed with a monster at the side: the pick is forgotten (the plan's 3.3.1, "What it forgets"), so the
  -- next open shows the cards. Hidden because something else took the side, or a page took the window: kept.
  local H = hub()
  local Win = NS.Window
  local wf = isTable(Win) and isFn(Win.frame) and select(2, pcall(Win.frame)) or nil
  local okS, shown = call(wf, "IsShown")
  if wf and okS and shown == false then
    if H and isFn(H.selected) and HubSidePage.pickOf(H.selected()) and isFn(H.select) then H.select(nil) end
  end
  -- no longer picked ("< back", a quest opened, the window closed): a later pick of it starts at the top
  local K, kind, id = HubSidePage.pickOf(H and isFn(H.selected) and H.selected() or nil)
  if not K or (kind .. ":" .. tostring(id)) ~= self.key then self.key, self.model, self.off = nil, nil, 0 end
  NS.HubDrops.leave(self, not self.key)
end

-- one pump of the page's work: bounded slices, the model built again every PUMP.every seconds and when done
function V:pump(elapsed)
  local w = self:work()
  if not w then return false end
  local entry = self.entry
  local P = HubSidePage.PUMP
  local t0 = now()
  local n, busy = 0, false
  repeat
    local ok, b = pcall(w.step)
    if self.entry ~= entry then return false end
    if not ok then caught("the side page's data", b) w.finished = true busy = false break end
    busy = b and true or false
    if not busy then w.finished = true end
    n = n + 1
    local over = false
    if t0 then local t = now() over = t ~= nil and t - t0 >= P.ms end
  until not busy or n >= P.steps or over
  HubSidePage.log.steps = HubSidePage.log.steps + n
  self.steps = (self.steps or 0) + n
  self.pumpT = (self.pumpT or 0) + (tonumber(elapsed) or 0)
  if not busy or self.pumpT >= P.every then
    self.pumpT = 0
    self:build()
    self:redraw()
  end
  self.view.steps = self.steps
  return busy
end

function HubSidePage.step(f, elapsed)
  local v = objOf(f)
  if not v or not v.live then return false end
  local ok, busy = pcall(V.pump, v, elapsed or 0)
  if not ok then caught("the side page's data", busy) return false end
  return busy
end

---------------------------------------------------------------------------------------------------------------
-- Presses
---------------------------------------------------------------------------------------------------------------

local function said(what)
  HubSidePage.log.presses = HubSidePage.log.presses + 1
  HubSidePage.log.last = what
end

function HubSidePage.pressBack(f)
  local v = objOf(f)
  said("back")
  local H = hub()
  if not (v and v.live and v.entry and H and H.selected() == v.row) then return false end
  if v.entry.kind == "spell" or (v.trail and #v.trail > 0) then return H.back() end
  if H and isFn(H.select) then H.select(nil) end
  return v ~= nil
end

function HubSidePage.pressFull(f)
  local v = objOf(f)
  local e = v and v.entry or nil
  if not v or not v.live or not pageAvailable(e) or not isFn(wiki().open) then return false end
  said("full " .. e.kind .. " " .. tostring(e.id))
  local H = hub()
  if not (H and isFn(H.go) and H.selected() == v.row) then return false end
  local d, chosen = v.drops
  if d and (d.query ~= "" or d.kind ~= "all" or d.target) then
    local r = d.target or {}
    chosen = { kind = d.kind, query = d.query, item = r.item, how = r.how, quest = r.quest,
      group = r.group, difficulty = r.difficulty }
  end
  return H.go(e.kind, e.id, e.variant, nil, chosen)
end

function HubSidePage.pressMap(f)
  local v = objOf(f)
  local pic = v and v.view.map
  if not (v and v.live and v.entry and hub().selected() == v.row and isTable(pic)) then return false end
  said("map " .. tostring(pic.zone or pic.map))
  local WM = NS.WikiMap
  if isTable(WM) and isFn(WM.show) then return WM.show(pic, v.row) end
  local H = hub()
  if not (H and isFn(H.showOnMap)) then return false end
  local okS, why = H.showOnMap({ zone = pic.zone, map = pic.map, x = pic.x, y = pic.y, label = pic.label })
  if not okS and isFn(NS.print) then pcall(NS.print, "Show on map: " .. tostring(why)) end
  return okS
end

-- a row: a quest opens at the side (the host's state), anything else opens its page in the window
function HubSidePage.pressItem(f, it)
  local v = objOf(f)
  if not (v and v.live and v.entry and isTable(it) and it.entry == v.entry and isTable(it.link)) then return false end
  if not hub() or hub().selected() ~= v.row then return false end
  if not it.dropGroup and it.sec and it.index then
    v.target = { title = it.sec.title, n = it.index, id = it.link.id, variant = it.link.variant }
  end
  if it.dropGroup then
    if not v.drops or it.sec ~= v.drops.section then return false end
    NS.HubDrops.choose(v.drops, it.dropGroup, it.n, it.row)
  end
  local l = it.link
  said("row " .. tostring(l.kind) .. " " .. tostring(l.id))
  if l.kind == "spell" and v.entry.kind == "spell" then
    if not NS.WikiClassData.ability(l.id, l.variant) then return false end
    v.row.variant = l.variant
    v:show(v.row)
    return true
  end
  if l.kind == "quest" then
    local st = isTable(v.host) and v.host.state or nil
    local id = tonumber(l.id)
    if not (id and isTable(st) and isFn(st.openQuest)) then return false end
    st:openQuest(id, nil, HubSidePage.questReturn(v, v:remember(), st.zone))
    return true
  end
  local H = hub()
  if not (H and isFn(H.go) and type(l.kind) == "string") then return false end
  if HubSidePage.KINDS[l.kind] and pageAvailable(l) then
    local zone, art = NS.HubPicks.mapNow()
    local localRow = l.kind == "creature" and zone and not art and NS.HubShelfData.creatureAt(l.id, zone)
    H.select(localRow or { kind = l.kind, id = l.id, name = it.row.name, variant = l.variant, link = l })
    return true
  end
  return H.go(l.kind, l.id, l.variant, l.tab)
end

-- (M1-096) the wiki menu: the monster shown (the top line, the page's ground) and a drop or quest row's own item or quest
function HubSidePage.subjectOf(f)
  local v = objOf(f)
  local e = v and v.entry
  local WM = NS.WikiMenu
  if not (e and isTable(WM) and isFn(WM.subject)) then return nil end
  local kind = e.kind == "creature" and "creature" or e.kind
  return WM.subject(kind, e.id, isTable(v.model) and type(v.model.title) == "string" and v.model.title or nil)
end
function HubSidePage.subjectOfItem(it)
  local WM = NS.WikiMenu
  local l = isTable(it) and it.link
  if not (isTable(l) and isTable(WM) and isFn(WM.subject)) then return nil end
  local name = nil
  local s = it.sec
  if isTable(s) and isTable(it.row) then name = it.row.name end
  return WM.subject(l.kind, l.id, type(name) == "string" and name or nil)
end
function HubSidePage.menu(f, anchor)
  local WM = NS.WikiMenu
  local s = HubSidePage.subjectOf(f)
  if not (s and isTable(WM) and isFn(WM.open)) then return false end
  said("menu " .. s.kind .. " " .. tostring(s.id))
  return WM.open(s, anchor) == true
end
function HubSidePage.menuItem(f, it, anchor)
  local v = objOf(f)
  if not (v and v.live and isTable(it) and it.entry == v.entry) then return false end
  local WM = NS.WikiMenu
  local s = HubSidePage.subjectOfItem(it)
  if not (s and isTable(WM) and isFn(WM.open)) then return false end
  said("menu " .. s.kind .. " " .. tostring(s.id))
  return WM.open(s, anchor) == true
end

---------------------------------------------------------------------------------------------------------------
-- The slot (registered at load: that only stores a table; the window builds it only with the hub on)
---------------------------------------------------------------------------------------------------------------

HubSidePage.SLOT = {
  key = "sidePage",
  build = function(parent, host)
    local v = create(parent, host)
    return v.frame
  end,
  layout = function(f, w, h) local v = objOf(f) if v then v:Layout(w, h) end end,
  paint = function(f, scopes, env) local v = objOf(f) if v then v:Paint(scopes, env) end end,
  hide = function(f) local v = objOf(f) if v then v:Hide() end end,
}
do
  local H = hub()
  if H and isFn(H.slot) then H.slot(HubSidePage.SLOT) end
end

--------------------------------------------------------------------------------------------------------------
-- Searchable drops beside the map (M1-149). This is a view of the complete creature section.
-- Keep its item links and resolved rates. World equipment on a kill link belongs to a shared
-- pool. Neither item colour nor the database's "shared" evidence flag identifies that pool.
local D = {}
NS.HubDrops = D

local LIMIT = HubSidePage.SIZE.visible
local order = { "need", "gear", "recipe", "material", "other", "pool" }
local labels = { need = "Quest needs", gear = "Gear", recipe = "Recipes", material = "Materials",
  other = "Other loot", pool = "World equipment", all = "All types", results = "Matches" }
local methods = { kill = "Kill", skin = "Skinning", pick = "Pickpocket", mine = "Mining", herb = "Gather", spell = "Spell" }
local function fold(s) return NS.Names.fold(s) or "" end

function D.needs(env)
  local needed, goals = {}, {}
  for id, status in pairs(env.log or {}) do
    if status ~= "ready" and not NS.Wiki.hidden("quest", id, env) then
      local q = NS.DB.quest(id, env.side)
      for _, o in ipairs(NS.View.objectives(q, env)) do
        if o.item and not o.done then
          needed[o.item] = true
          local list = goals[o.item] or {}
          list[#list+1] = { item = o.item, quest = id, have = o.have, need = o.need }
          goals[o.item] = list
        end
      end
    end
  end
  return needed, goals
end

function D.classify(r)
  local gear = NS.WikiItem.isGear(r.class)
  local pool = gear and r.how == "kill" and r.world
  local kind = gear and "gear" or r.class == 9 and "recipe" or r.class == 7 and "material" or "other"
  return kind, pool, methods[r.how]
end

-- Objective progress can change without changing the set of held quests.
-- A shown table consumes this marker on its next pump.
D.logRevision = 0
if isFn(NS.on) then
  for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    NS.on(event, function() D.logRevision = D.logRevision + 1 end)
  end
end

local function group(key)
  return { key = key, rows = {}, seen = {}, count = 0 }
end

local function append(g, line)
  g.rows[#g.rows+1] = line
  local id = line.row.item
  if not g.seen[id] then g.seen[id], g.count = true, g.count + 1 end
end

function D.index(s, needed, cols)
  local ix = group("all")
  ix.by, ix.groups, ix.types = {}, {}, { "all" }
  local types = {}
  for _, key in ipairs(order) do ix.by[key] = group(key) end
  for _, r in ipairs(s.rows) do
    local kind, pool = D.classify(r)
    local key = needed[r.item] and "need" or pool and "pool" or kind
    local method = pool and "World drop" or methods[r.how] or "Spell"
    local name = NS.WikiList.cell(cols[1], r)
    local rate = not pool and r.chance ~= nil and NS.WikiList.cell(cols[2], r) or ""
    local line = { row = r, kind = kind, method = method, rate = rate,
      search = fold(name .. " " .. method .. " " .. tostring(r.item)) }
    append(ix.by[key], line)
    types[kind] = true
  end
  for _, key in ipairs(order) do
    if types[key] then ix.types[#ix.types+1] = key end
    local g = ix.by[key]
    if g.count > 0 then
      ix.groups[#ix.groups+1] = g
      for _, line in ipairs(g.rows) do append(ix, line) end
    end
  end
  return ix
end

function D.match(ix, query, kind)
  local g, q = group("results"), fold(query)
  for _, line in ipairs(ix.rows) do
    if (not kind or kind == "all" or kind == line.kind) and line.search:find(q, 1, true) then append(g, line) end
  end
  return g
end

local function position(w, v, x, y, width, height)
  call(w, "ClearAllPoints")
  call(w, "SetPoint", "TOPLEFT", v.content, "TOPLEFT", x, -y)
  call(w, "SetSize", width, height)
  call(w, "Show")
end

-- Remember the actual acquisition, not its index. Loading more data or a log change
-- can reorder the list, or move this item to a different group while its page is open.
function D.choose(d, key, pos, row)
  d.focus, d.selected, d.target = key, pos, row
  d.reveal = row ~= nil
  if row then
    local off = d.offsets[key] or 0
    d.closed[key] = false
    d.offsets[key] = math.min(pos-1, math.max(off, pos-LIMIT))
  end
end

local function restore(d, groups)
  local wanted = d.target
  if not wanted then return end
  for _, g in ipairs(groups) do
    for i, line in ipairs(g.rows) do
      local r = line.row
      if r.item == wanted.item and r.how == wanted.how and r.quest == wanted.quest
          and r.group == wanted.group and r.difficulty == wanted.difficulty then
        D.choose(d, g.key, i, r)
        return
      end
    end
  end
  -- A partially populated page may still receive the previous choice.
  d.focus, d.selected = nil, nil
  if not d.section.loading then D.choose(d) end
end

local function filter(v, text, kind)
  local d = v.drops
  if not d then return end
  if d.query == text and kind == d.kind then return end
  if not d.matches then d.saved = v.off end
  -- Return to the field if it scrolled out of view while the player was typing.
  if d.search and (text ~= "" or kind ~= "all") then
    v.off = math.min(v.off, d.search.y)
  end
  D.choose(d)
  d.query, d.kind, d.offsets.results = text, kind, 0
  if text == "" and kind == "all" then v.off = d.saved or 0 end
  d.matches = nil
  v:redraw()
end

function D.scroll(v, key, target)
  local d = v.drops
  if not (v.live and d and d.index and d.heads and d.heads[key]) then return end
  local g = key == "results" and d.matches or d.index.by[key]
  if not g then return end
  local off = math.max(0, math.min(math.floor(target + 0.5), #g.rows - LIMIT))
  if d.offsets[key] == off then return end
  d.offsets[key] = off
  if key == d.focus then D.choose(d) end
  v:redraw()
end

function D.wheel(v, key, delta)
  local d = v.drops
  if not (v.live and d and d.heads and d.heads[key] and d.offsets[key]) then return end
  local off = d.offsets[key]
  D.scroll(v, key, off - delta)
  if off == d.offsets[key] then v:Scroll(-delta * NS.HubSidePage.SIZE.wheel) end
end

function D.navigate(v, key)
  local d = v.drops
  if not (v.live and d and d.search and d.index) then return end
  local groups = d.matches and { d.matches } or d.index.groups
  if #groups == 0 or #groups[1].rows == 0 then
    if key == "TAB" then v:tab("Drops") end
    return
  end
  local index = 0
  for i, g in ipairs(groups) do if g.key == d.focus then index = i break end end
  local tab = key == "TAB"
  if tab then
    local reverse = reverseTab()
    if index > 0 and ((reverse and index == 1) or (not reverse and index == #groups)) then
      for _, it in ipairs(v.items) do if it.filter then return v:tab("Drops") end end
    end
    if reverse then index = index > 1 and index - 1 or #groups
    else index = index % #groups + 1 end
  end
  local g = groups[math.max(1, index)]
  local off, n = d.offsets[g.key] or 0, #g.rows
  local pos = d.selected or (off + 1)
  local dest = { TAB = off + 1, HOME = 1, END = n, DOWN = d.selected and pos + 1 or pos, UP = pos - 1,
    PAGEDOWN = pos + LIMIT, PAGEUP = pos - LIMIT }
  if not dest[key] then return end
  pos = math.max(1, math.min(n, dest[key]))
  D.choose(d, g.key, pos, g.rows[pos].row)
  v:redraw()
end

-- One edit box per side page. Never recycle it with rows or reset its text or focus on a repaint.
local function button(v, handler)
  local sk = NS.Skin
  local b = frame("Button", v.content)
  local fs = sk.text(b, "small", sk.C.hubGold)
  call(sk.rect(b, sk.C.hubPanel2, "BACKGROUND"), "SetAllPoints", b)
  call(fs, "SetPoint", "LEFT", b, "LEFT", 6, 0)
  call(fs, "SetPoint", "RIGHT", b, "RIGHT", -6, 0)
  call(fs, "SetWordWrap", false)
  call(b, "SetScript", "OnClick", handler)
  return b, fs
end

local function makeControls(v)
  local sk = NS.Skin
  local box = sk.editBox(v.content, "input", 100, 24)
  local c = { box = box, groups = {} }
  c.hint = sk.text(box, "input", sk.C.hubFaint)
  call(c.hint, "SetText", "Search drops")
  call(c.hint, "SetPoint", "LEFT", box, "LEFT", 6, 0)
  call(c.hint, "SetPoint", "RIGHT", box, "RIGHT", -4, 0)
  call(box, "SetMaxLetters", 80)
  call(box, "SetScript", "OnMouseDown", function() call(box, "SetFocus") end)
  call(box, "SetScript", "OnTextChanged", function(_, user)
    local ok, t = call(box, "GetText")
    if user == true and ok and v.drops then filter(v, t or "", v.drops.kind) end
  end)
  call(box, "SetScript", "OnKeyDown", function(_, key) guard("the side page: drops keys", D.navigate, v, key) end)
  call(box, "SetScript", "OnEnterPressed", function()
    call(box, "ClearFocus")
    local d = v.drops
    if not d then return end
    local g = d.matches or d.index.by[d.focus]
    local i = d.selected or (d.offsets.results or 0) + 1
    local line = g and g.rows[i]
    if line then
      NS.HubSidePage.pressItem(v, { link = d.section.link(line.row), entry = v.entry, sec = d.section,
        dropGroup = g.key, n = i, row = line.row })
    end
  end)
  local function clear()
    call(box, "ClearFocus")
    filter(v, "", "all")
  end
  call(box, "SetScript", "OnEscapePressed", clear)
  c.clear, c.clearText = button(v, clear)
  call(c.clearText, "SetText", "Clear")
  c.type, c.typeText = button(v, function()
    local d = v.drops
    if not d then return end
    for i, kind in ipairs(d.index.types) do
      if kind == d.kind then filter(v, d.query, d.index.types[i+1] or "all") return end
    end
  end)
  return c
end

-- Each open section scrolls independently. The pooled rows are owned by the side page,
-- so hover, item icons, menus and navigation use the same paths as every other row.
local function makeGroup(v, key)
  local sk = NS.Skin
  local g = {}
  g.button, g.text = button(v, function()
    if key == "results" then return end
    local d = v.drops
    if not (v.live and d and d.heads and d.heads[key]) then return end
    d.closed[key] = not d.closed[key]
    if d.closed[key] and d.focus == key then D.choose(d) end
    v:redraw()
  end)
  call(g.text, "SetJustifyH", "LEFT")
  local bar = frame("Slider", v.content)
  g.bar = bar
  call(bar, "SetOrientation", "VERTICAL")
  call(bar, "SetValueStep", 1)
  call(bar, "SetObeyStepOnDrag", true)
  call(bar, "EnableMouse", true)
  call(bar, "EnableMouseWheel", true)
  call(bar, "SetScript", "OnMouseWheel", function(_, delta) D.wheel(v, key, delta) end)
  call(sk.rect(bar, sk.C.hubLine2, "BACKGROUND"), "SetAllPoints", bar)
  g.thumb = sk.rect(bar, sk.C.hubGold, "ARTWORK")
  -- The slider handles dragging. Paint the visible thumb at a whole-row offset.
  g.hit = sk.rect(bar, sk.C.hubGold, "ARTWORK", nil, 0)
  call(bar, "SetThumbTexture", g.hit)
  call(bar, "SetScript", "OnValueChanged", function(_, value)
    if v.drops and not g.painting then D.scroll(v, key, value) end
  end)
  return g
end

local function columns(cols, line)
  local name = cols[1]
  return {
    { min = 50, flex = 1, text = name.text, value = name.value, withIcon = name.withIcon, quality = name.quality },
    { width = 72, text = function() return line.method end },
    { width = 51, align = "RIGHT", text = function() return line.rate end },   -- (M1-236) 55 before: 4 more for the name
  }
end

function D.add(v, add, s, rec, cols)
  local d = v.drops
  if not d then
    d = { query = "", kind = "all", closed = { pool = true }, offsets = {} }
    v.drops = d
  end
  local ver = NS.envVersion()
  local changed = d.section ~= s or d.version ~= ver
  if changed then
    d.section, d.version = s, ver
    d.index = D.index(s, D.needs(NS.env()), cols)
    d.matches = nil
    -- The full section's original cells for the existing parity checks. Never drawn as a flat list.
    d.lines = {}
    for _, g in ipairs(s.groups or {}) do
      for _, row in ipairs(g.rows) do
        d.lines[#d.lines+1] = table.concat({ g.title, NS.WikiList.cell(cols[1], row), NS.WikiList.cell(cols[2], row) }, "|")
      end
    end
  end
  rec.rows, rec.lines, rec.loading = #s.rows, d.lines, s.loading
  d.search = { kind = "dropSearch" }
  add(d.search, 32)
  d.heads = {}
  local groups = d.index.groups
  if d.query ~= "" or d.kind ~= "all" then
    d.matches = d.matches or D.match(d.index, d.query, d.kind)
    groups = { d.matches }
  end
  if changed then restore(d, groups) end
  local Z = NS.HubSidePage.SIZE
  for _, g in ipairs(groups) do
    local k, n = g.key, #g.rows
    local head = { kind = "dropHead", key = k, count = g.count, n = n }
    add(head, Z.group + 4)
    d.heads[k] = head
    rec.groups[#rec.groups+1] = labels[k]
    if not d.closed[k] then
      local off = math.max(0, math.min(d.offsets[k] or 0, n - LIMIT))
      d.offsets[k] = off
      for i = off + 1, math.min(n, off + LIMIT) do
        local line = g.rows[i]
        local it = { kind = "row", dropGroup = k, row = line.row, link = s.link(line.row), sec = s,
          entry = v.entry, cols = columns(cols, line), n = i, selected = d.focus == k and d.selected == i }
        add(it, v.rowHeight)
      end
    end
    if n == 0 and not s.loading then add({ kind = "line", text = "No matching drops.", tone = "dim" }, Z.line) end
  end
  if s.loading then add({ kind = "line", text = "Gathering drops...", tone = "dim" }, Z.line) end
end

function D.place(v)
  local d, c = v.drops, v.dropControls
  local show = d and d.search
  if show then
    c = c or makeControls(v)
    v.dropControls = c
    local Z, w = NS.HubSidePage.SIZE, v:contentW()
    local x, y = Z.padX, d.search.y + 3
    local active = d.matches ~= nil
    position(c.type, v, x, y, 90, 24)
    call(c.typeText, "SetText", labels[d.kind] .. " >")
    position(c.box, v, x + 94, y, w - 94 - (active and 54 or 0), 24)
    if active then position(c.clear, v, x+w-50, y, 50, 24) else call(c.clear, "Hide") end
    call(c.hint, "SetShown", d.query == "")
    local ok, value = call(c.box, "GetText")
    if not ok or value ~= d.query then call(c.box, "SetText", d.query) end
    for k, h in pairs(d.heads) do
      local g = c.groups[k] or makeGroup(v, k)
      c.groups[k] = g
      local prefix = k == "results" and "" or d.closed[k] and "+  " or "-  "
      call(g.text, "SetText", prefix .. labels[k] .. "  (" .. h.count .. ")")
      position(g.button, v, x, h.y + 2, w, h.h - 4)
      if h.n > LIMIT and not d.closed[k] then
        local ht = v.rowHeight * LIMIT
        g.painting = true
        position(g.bar, v, x + w - 6, h.y + h.h, 6, ht)
        local height = math.max(16, math.floor(ht * LIMIT / h.n))
        call(g.hit, "SetSize", 6, height)
        call(g.thumb, "ClearAllPoints")
        call(g.thumb, "SetSize", 4, height)
        call(g.thumb, "SetPoint", "TOP", g.bar, "TOP", 0, -math.floor((ht - height) * d.offsets[k] / (h.n - LIMIT)))
        call(g.bar, "SetMinMaxValues", 0, h.n - LIMIT)
        call(g.bar, "SetValue", d.offsets[k])
        g.painting = false
      else call(g.bar, "Hide") end
    end
  elseif c then
    call(c.box, "Hide")
    call(c.type, "Hide")
    call(c.clear, "Hide")
  end
  for k, g in pairs(c and c.groups or {}) do
    if not show or not d.heads[k] then call(g.button, "Hide") call(g.bar, "Hide") end
  end
end

function D.leave(v, reset)
  if v.dropControls then call(v.dropControls.box, "ClearFocus") end
  if reset then v.drops = nil end
end
