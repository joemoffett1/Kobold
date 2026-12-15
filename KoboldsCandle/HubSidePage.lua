-- Kobold's Candle: a monster shown small in the hub's right column, with "Open full page" (slice S25, ticket M1-076,
-- 2026-12-14; notes/hub-side-page.md). DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua)
-- does. It fills the slot "sidePage" (NS.Hub.slot{ key = "sidePage", ... }): the window shows that slot in the side
-- rectangle while NS.Hub.selected() is a creature's row and no quest is open (Window.lua's sideChoice; notes/hub.md
-- "3.3.2 A slot"). No line in Window.lua. Loaded after WikiPage.lua. NOT SEEN IN GAME.
--
-- What it shows (hub-a-spec.md part 14, the mock-up's compactPage(), without its "worth a kill" line: farming is on
-- hold): a top line "< back", the kind's small capital tag, "Open full page" at the right; the name, the level and
-- the place; "Show on map"; the page's Drops (the marks' note under it) and Quests blocks; Facts (the full page's info
-- box rows About and Reaction, then its fact lines). No tabs: the rest is on the full page.
--
-- ONE reader. The page's model is the full page's own: NS.Wiki.page(entry) builds the registered page kind (for a
-- monster WikiCreature.build, over WikiData's facts) for an entry of OURS that is never put on the history, so the
-- small page and the full one can never disagree, and only what the Compendium shows of Forever shows here (the
-- hidden lists, the "~" marks are the model's). The rows' texts are the model's own columns' (NS.WikiList.cell).
-- Data that fills in later: the build hands its work over (Wiki.wait ties it to OUR entry, Wiki.lua's `building`);
-- this file steps that work from its own OnUpdate, in bounded slices (HubSidePage.PUMP, as WikiPage.pump does for the
-- page on the history), and builds the model again as it fills. Hiding stops it; another monster cancels it.
--
-- Presses (no function is named `click`: noauto_test rule 6):
--   "< back"           NS.Hub.select(nil): the cards again, at their scroll place (the cards keep their own)
--   "Open full page"   NS.Hub.go(kind, id): the page in the same window (notes/hub-wiki-view.md)
--   "Show on map"      NS.WikiMap.show(the page's own picture spec): through NS.Hub.showOnMap; what it cannot show it
--                      says in chat itself (notes/hub-showonmap.md). Without WikiMap.lua: NS.Hub.showOnMap alone
--   a drop row         NS.Hub.go("item", id): the item's full page
--   a quest row        host.state:openQuest(id): the quest at the side (it clears the pick: Window.lua)
--   "show all N drops" the page's own choice ("drops" = "all"), kept on OUR entry: the model built again in place
-- Nothing here names the game's actions file, acts on a quest or opens a popup.
--
-- Another kind of page small later (the plan's table: "a monster (or any page)"): add an entry to HubSidePage.KINDS
-- (the page kind, the tag, which of the page's blocks show and which columns) and let Window.lua's sideChoice give the
-- slot that row kind (today it asks `p.kind == "creature"`). Nothing else here names a creature.
--
--   HubSidePage.KINDS[rowKind] = { page, tag, blocks, columns, noneFrom, notesAt, facts } (see KINDS below)
--   HubSidePage.viewOf(frame) -> the view (tests): key, title, sub, tag, sections, items, placed, off, total, cw, ...
--   HubSidePage.pressBack(frame), .pressFull(frame), .pressMap(frame), .pressItem(frame, item), .pressMore(frame, more)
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
HubSidePage.SIZE = { top = 44, padX = 14, padTop = 12, maxW = 560, scrollW = 3, wheel = 48, btnPadX = 9, btnPadY = 4,
  title = 32, sub = 20, button = 34, head = 32, group = 22, cols = 18, row = 24, more = 22, line = 22, gap = 8,
  icon = 18, iconGap = 6, dot = 7, bottom = 16 }
-- The faces: the kit's roles at the mock-up's sizes (no role is added); serif = Friz Quadrata, sans = Arial Narrow
HubSidePage.FONT = {
  title = { "title", 22 }, sub = { "line", 13 }, tag = { "small", 11 }, button = { "chip", 12 }, head = { "title", 16 },
  group = { "small", 11 }, cols = { "small", 10 }, row = { "pgBody", 13 }, cell = { "line", 12 }, line = { "line", 12 },
}
-- Our words (the owner has not read them; handed back with the slice)
HubSidePage.WORDS = {
  back = "< back", full = "Open full page", map = "Show on map",
  backTip = "Back to Your quests", fullTip = "Open its whole page in this window", mapTip = "Show it on Candle's map",
  rowTip = "Click: open its page.", questTip = "Click: open this quest at the side.",
}
-- How much of the page's slow work one frame does (WikiPage.PUMP's numbers): at most `steps` slices or `ms`
-- milliseconds by the game's clock, and the model built again at most every `every` seconds and once when done
HubSidePage.PUMP = { ms = 4, steps = 40, every = 0.25 }

-- What a picked row of each kind shows, every word and number the page model's own:
--   blocks    the model's sections, by title, in this order
--   columns   per block, the section's own columns by key (a key the section lacks is left out)
--   noneFrom  a block the model leaves out is said with the info box's row of the same label in this group (the
--             full page's own word for it: WikiCreature's "Does" says "none" / "nothing known" when the data was read
--             and holds nothing, "..." while it is read, nothing when it is not known: then "no data yet")
--   notesAt   the model's notes (what the marks ~ F C G mean) drawn under this block when it has rows, else at the foot
--   facts     a Facts block after the others: the info box's rows of these groups, then the model's fact lines, each
--             label once, in that order (the full page's info box and fact lines, the same words and marks)
HubSidePage.KINDS = {
  creature = {
    page = "creature", tag = "Creature",
    blocks = { "Drops", "Quests" },
    columns = { Drops = { "name", "chance", "mark" }, Quests = { "name", "level", "side" } },
    noneFrom = "Does",
    notesAt = "Drops",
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

-- the model built again for our entry (Wiki.page: the page kind's build; a build that raises is Wiki's broken page)
function V:build()
  local W = wiki()
  if not (W and isFn(W.page) and self.entry) then self.model = nil return end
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
    pools = { fs = {}, row = {}, hug = {}, rect = {}, more = {} }, used = {}, view = {}, pumpT = 0, gen = 0 }, V)
  local f = frame("Frame", parent)
  v.frame = f
  call(f, "SetAllPoints", parent)
  call(rect(f, C.hubWin, "BACKGROUND"), "SetAllPoints", f)
  local edgeL = rect(f, C.hubGold, "BORDER")          -- the mock-up's drawer: a gold line on its left
  call(edgeL, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(edgeL, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(edgeL, "SetWidth", 1)

  -- the top line: "< back", the kind's tag (a small red square and capital letters), "Open full page" at the right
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
  return v
end

function V:viewH() return max(1, self.h - HubSidePage.SIZE.top) end
-- the content's width: the column less its margins, never wider than SIZE.maxW
function V:contentW()
  local Z = HubSidePage.SIZE
  return max(120, min(Z.maxW, self.w - 2 * Z.padX - Z.scrollW - 4))
end

---------------------------------------------------------------------------------------------------------------
-- The items: the page cut into lines of known heights (one text only is measured, by the client: the notes, wrapped;
-- every other line is one line, cut by the
-- client at its width); only the items in view get a widget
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
      if c.key == k then out[#out + 1] = c break end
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

function V:items_()
  local Z, W = HubSidePage.SIZE, HubSidePage.WORDS
  local K = self.kindRec
  local m = self.model
  local items, y = {}, Z.padTop
  local view = { sections = {} }
  local function add(it, h)
    it.y, it.h = y, h
    items[#items + 1] = it
    y = y + h
  end
  if not (K and isTable(m)) then self.items, self.total = items, y return view end
  add({ kind = "title", text = m.title or "" }, Z.title)
  if m.sub then add({ kind = "sub", text = m.sub }, Z.sub) end
  -- a page with no blocks of ours (not in Forever, broken, a kind nobody registered): its lead line says why
  local blocks = 0
  for _, title in ipairs(K.blocks) do if sectionOf(m, title) then blocks = blocks + 1 end end
  local hidden = m.placeholder or m.broken or (blocks == 0 and type(m.lead) == "string" and m.lead == (wiki() and wiki().HIDDEN))
  if hidden then
    if m.lead then add({ kind = "line", text = m.lead, tone = "dim" }, Z.line) end
    view.hidden = true
    self.items, self.total = items, y + Z.bottom
    return view
  end
  -- "Show on map": the page's own picture (the first zone, its middle spawn), the same spec its small map clicks
  local pic = isTable(m.infobox) and isTable(m.infobox.picture) and m.infobox.picture or nil
  if pic and (pic.zone or pic.map) then
    y = y + 4
    add({ kind = "button", text = W.map, spec = pic }, Z.button)
    view.map = pic
  end
  -- the model's notes (what the marks mean): wrapped at the content's width, their height the client's measure
  local notes = isTable(m.notes) and m.notes or {}
  local notesDone = #notes == 0
  local function addNotes()
    if notesDone then return end
    notesDone = true
    view.notes = {}
    y = y + 4
    -- one mark a line: the note's own words, cut only at its own separators (" \194\183 "), each part wrapped if
    -- it must be
    for _, n in ipairs(notes) do
      view.notes[#view.notes + 1] = n
      local s0 = 1
      while true do
        local a, b = string.find(n, " \194\183 ", s0, true)
        local part = a and string.sub(n, s0, a - 1) or string.sub(n, s0)
        if part ~= "" then add({ kind = "note", text = part, note = n }, self:noteH(part)) end
        if not a then break end
        s0 = b + 1
      end
    end
  end
  for _, title in ipairs(K.blocks) do
    local s = sectionOf(m, title)
    local rec = { title = title, rows = 0, groups = {}, lines = {} }
    view.sections[#view.sections + 1] = rec
    y = y + Z.gap
    add({ kind = "head", text = title }, Z.head)
    if not s then
      -- the model left the block out: the full page's own word for it, from its info box (see KINDS.noneFrom)
      local word = K.noneFrom and infoValue(m, K.noneFrom, title) or nil
      if word == "..." then rec.loading = true word = loadingWords()
      elseif type(word) ~= "string" or word == "" then word = plainNoData() end
      rec.none = word
      add({ kind = "line", text = word, tone = "faint" }, Z.line)
    elseif s.loading and #(s.rows or {}) == 0 then
      rec.loading = true
      add({ kind = "line", text = loadingWords(), tone = "faint" }, Z.line)
    elseif #(s.rows or {}) == 0 then
      rec.empty = s.empty or plainNoData()
      add({ kind = "line", text = rec.empty, tone = "faint" }, Z.line)
    else
      local cols = columnsOf(s, K.columns and K.columns[title])
      add({ kind = "cols", cols = cols }, Z.cols)
      local groups = s.groups or { { rows = s.rows } }
      for _, g in ipairs(groups) do
        if g.title then
          add({ kind = "group", text = g.title, sub = g.sub }, Z.group)
          rec.groups[#rec.groups + 1] = g.title .. (g.sub and (" " .. g.sub) or "")
        end
        for i, r in ipairs(g.rows or {}) do
          local link
          if isFn(s.link) then local okL, l = pcall(s.link, r) if okL and isTable(l) then link = l end end
          add({ kind = "row", row = r, cols = cols, link = link, sec = s, n = i }, Z.row)
          rec.rows = rec.rows + 1
          -- the row's texts as drawn, in order (the tests compare them with the full page's own cells)
          local t = { g.title or "" }
          for _, c in ipairs(cols) do t[#t + 1] = cellText(c, r) end
          rec.lines[#rec.lines + 1] = table.concat(t, "|")
        end
      end
      if s.loading then rec.loading = true add({ kind = "line", text = loadingWords(), tone = "faint" }, Z.line) end
    end
    if s and s.more then
      rec.more = s.more.text
      add({ kind = "more", text = s.more.text, more = s.more }, Z.more)
    end
    if title == K.notesAt and rec.rows > 0 then addNotes() end
  end
  -- Facts: the full page's info box rows of the kind's groups, then its fact lines; each label once
  if K.facts then
    local rows, seen = {}, {}
    local function put(label, value)
      if type(label) ~= "string" or label == "" or seen[label] then return end
      seen[label] = true
      local v = value
      if v == nil or v == "" then v = plainNoData() else v = tostring(v) end
      rows[#rows + 1] = { label = label, value = v }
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
  addNotes()
  self.items, self.total = items, y + Z.bottom
  return view
end

-- a note's height: the client's own measure of the wrapped text at the content's width (a hidden meter text)
function V:noteH(words)
  local Z = HubSidePage.SIZE
  if not self.meter then
    self.meter = text(self.content, "line", Skin().C.hubFaint)
    call(self.meter, "Hide")
  end
  local fs = self.meter
  font(fs, "line")
  call(fs, "SetWordWrap", true)
  call(fs, "SetWidth", self:contentW())
  call(fs, "SetText", safe(words))
  local WP = NS.WikiPage
  local h
  if isTable(WP) and isFn(WP.heightOf) then local ok, got = pcall(WP.heightOf, fs, HubSidePage.FONT.line[1], self:contentW()) h = ok and tonumber(got) end
  return floor((h or (Z.line - 6)) + 6)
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
      if x.b then call(x.b, "Hide") end
      if x.fs and not x.b then call(x.fs, "Hide") end
      if x.t then call(x.t, "Hide") end
    end
  end
end

local function newRow(v)
  local Z, C = HubSidePage.SIZE, Skin().C
  local w = { cells = {} }
  local b = frame("Button", v.content)
  w.b = b
  call(b, "EnableMouse", true)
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
      HubSidePage.pressItem(v, w.item)
    end)
    b:SetScript("OnEnter", function(me) HubSidePage.enterRow(v, w) end)
    b:SetScript("OnLeave", function()
      call(w.hover, "Hide")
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
  local rows = { { text = w.name or "" }, { text = isQuest and HubSidePage.WORDS.questTip or HubSidePage.WORDS.rowTip, colour = C.dim } }
  HubSidePage.log.tip = w.name
  local s = it.sec
  if isTable(s) and isFn(s.tip) then
    local okT, more = pcall(s.tip, it.row)
    if okT and isTable(more) then for _, l in ipairs(more) do rows[#rows + 1] = l end end
  end
  local item = isTable(s) and isFn(s.itemOf) and select(2, pcall(s.itemOf, it.row)) or nil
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
  call(b, "SetSize", width, it.h)
  call(b, "Show")
  local cols, row = it.cols, it.row
  local first = cols[1]
  local spec
  if first and isFn(first.withIcon) then local ok, s = pcall(first.withIcon, row) spec = ok and s or nil
  elseif first and first.withIcon == true then spec = row.icon end
  local lead = 0
  if spec ~= nil then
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
    call(fs, "SetPoint", "LEFT", b, "LEFT", lead + bx.x, 0)
    call(fs, "SetWidth", bx.w)
    call(fs, "SetJustifyH", bx.align or "LEFT")
    call(fs, "SetText", t)
    local ink = (i == 1) and (qualityRgb(row, bx.col) or (isTable(it.link) and it.link.kind == "quest" and C.hubBlue) or C.hubText)
      or (bx.col.kind == "source" and C.hubFaint) or C.hubDim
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
  local placed = 0
  for _, it in ipairs(self.items) do
    if it.y + it.h > off and it.y < off + viewH then
      placed = placed + 1
      if it.kind == "title" then
        self:fsAt("title", C.hubGold, x, it.y + 4, cw, safe(it.text))
      elseif it.kind == "sub" then
        self:fsAt("sub", C.hubDim, x, it.y + 2, cw, safe(it.text))
      elseif it.kind == "line" then
        self:fsAt("line", it.tone == "dim" and C.hubDim or C.hubFaint, x, it.y + 4, cw, safe(it.text))
      elseif it.kind == "note" then
        self:fsAt("line", C.hubFaint, x, it.y + 2, cw, safe(it.text), "LEFT", true)
      elseif it.kind == "fact" then
        -- a two-column table: the label column a fixed share of the content, each text cut by the client at its box
        local lw = floor(cw * 0.42)
        self:fsAt("line", C.hubDim, x, it.y + 4, lw - 8, safe(it.label))
        self:fsAt("line", C.hubText, x + lw, it.y + 4, cw - lw, safe(it.value))
        local r = self:take("rect", function() return { t = rect(self.content, C.hubLine2, "BORDER") } end)
        call(r.t, "ClearAllPoints")
        call(r.t, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(it.y + it.h - 1))
        call(r.t, "SetSize", cw, 1)
        call(r.t, "Show")
      elseif it.kind == "head" then
        self:fsAt("head", C.hubGold, x, it.y + 8, cw, safe(it.text))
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
        local boxes = (isTable(WL) and isFn(WL.fit)) and WL.fit(it.cols, cw - lead) or {}
        for _, bx in ipairs(boxes) do
          local t = tostring(bx.col.title or "")
          if t ~= "" then self:fsAt("cols", C.hubFaint, x + lead + bx.x, it.y + 4, bx.w, safe(t:upper()), bx.align) end
        end
      elseif it.kind == "row" then
        local w = self:take("row", function() return newRow(self) end)
        self:paintRow(w, it, x, it.y, cw)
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
      elseif it.kind == "more" then
        local o = self:take("more", function()
          local m = {}
          m.b, m.fs = Skin().link(self.content, HubSidePage.FONT.line[1], C.hubBlue, function() HubSidePage.pressMore(self, m.more) end)
          font(m.fs, "line")
          return m
        end)
        o.more = it.more
        call(o.fs, "ClearAllPoints")
        call(o.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(it.y + 5))
        call(o.fs, "SetText", safe(it.text))
        call(o.fs, "Show")
        call(o.b, "Show")
      end
    end
  end
  self:hideRest()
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
  self.off = o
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
  v.title, v.sub = m and m.title, m and m.sub
  v.tag = self.kindRec and self.kindRec.tag or nil
  v.sections, v.map, v.hidden, v.facts, v.notes = sv.sections, sv.map, sv.hidden, sv.facts, sv.notes
  v.items, v.cw, v.w, v.h = self.items, self:contentW(), self.w, self.h
  v.builds, v.ready = self.builds, self:work() == nil
  v.tabs = m and m.tabs and #m.tabs or 0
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
    self:letGo()
    self.key, self.kindRec, self.off = key, K, 0
    self.entry = key and { kind = kind, id = id, picks = {} } or nil
    self.pumpT = 0
    self:build()
  elseif key and not self.entry then
    -- shown again after a hide gave its work up: built afresh, the scroll place kept
    self.entry = { kind = kind, id = id, picks = {} }
    self:build()
  elseif key and not self.model then
    self:build()
  end
  self:redraw()
end

function V:Layout(w, h)
  w, h = tonumber(w), tonumber(h)
  if w and w > 0 then self.w = w end
  if h and h > 0 then self.h = h end
  if self.key then self:redraw() end
end

function V:Paint(scopes, env)
  self.live = true
  if scopes ~= nil and self.key then
    -- State's list or box scope: the quests' names may change; the model is the page's, read again
    self:redraw()
    return
  end
  local H = hub()
  local row = H and isFn(H.selected) and H.selected() or nil
  self:show(row)
end

function V:Hide()
  self.live = false
  self:letGo()
  self.entry = nil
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
end

-- one pump of the page's work: bounded slices, the model built again every PUMP.every seconds and when done
function V:pump(elapsed)
  local w = self:work()
  if not w then return false end
  local P = HubSidePage.PUMP
  local t0 = now()
  local n, busy = 0, false
  repeat
    local ok, b = pcall(w.step)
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
  if H and isFn(H.select) then H.select(nil) end
  return v ~= nil
end

function HubSidePage.pressFull(f)
  local v = objOf(f)
  local e = v and v.entry or nil
  if not e then return false end
  said("full " .. e.kind .. " " .. tostring(e.id))
  local H = hub()
  if not (H and isFn(H.go)) then return false end
  return H.go(e.kind, e.id)
end

function HubSidePage.pressMap(f)
  local v = objOf(f)
  local m = v and v.model
  local pic = isTable(m) and isTable(m.infobox) and m.infobox.picture or nil
  if not isTable(pic) then return false end
  said("map " .. tostring(pic.zone or pic.map))
  local WM = NS.WikiMap
  if isTable(WM) and isFn(WM.show) then return WM.show(pic) end
  local H = hub()
  if not (H and isFn(H.showOnMap)) then return false end
  local okS, why = H.showOnMap({ zone = pic.zone, map = pic.map, x = pic.x, y = pic.y, label = pic.label })
  if not okS and isFn(NS.print) then pcall(NS.print, "Show on map: " .. tostring(why)) end
  return okS
end

-- a row: a quest opens at the side (the host's state), anything else opens its page in the window
function HubSidePage.pressItem(f, it)
  local v = objOf(f)
  if not (v and isTable(it) and isTable(it.link)) then return false end
  local l = it.link
  said("row " .. tostring(l.kind) .. " " .. tostring(l.id))
  if l.kind == "quest" then
    local st = isTable(v.host) and v.host.state or nil
    local id = tonumber(l.id)
    if not (id and isTable(st) and isFn(st.openQuest)) then return false end
    st:openQuest(id)
    return true
  end
  local H = hub()
  if not (H and isFn(H.go) and type(l.kind) == "string") then return false end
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
  local WM = NS.WikiMenu
  local s = HubSidePage.subjectOfItem(it)
  if not (s and isTable(WM) and isFn(WM.open)) then return false end
  said("menu " .. s.kind .. " " .. tostring(s.id))
  return WM.open(s, anchor) == true
end

-- "show all N drops" / "show fewer": the page's own choice, kept on OUR entry (Wiki.pick acts on the history's)
function HubSidePage.pressMore(f, more)
  local v = objOf(f)
  if not (v and v.entry and isTable(more) and more.name ~= nil) then return false end
  said("more " .. tostring(more.name) .. "=" .. tostring(more.key))
  v.entry.picks = v.entry.picks or {}
  v.entry.picks[more.name] = more.key
  v:build()
  v:redraw()
  return true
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
