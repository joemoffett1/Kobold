-- The join of the one window (slice S11, ticket M1-070, 2026-12-14; notes/hub-join.md): the whole addon in .toc
-- order on the shared stand-in client, the real data, the real window, the real Hub.lua and every hub part, hub on,
-- nothing stood in. End to end: open; the bar's crumbs name the zone; the shelf's eight counts arrive with no click;
-- each tab paints; a row press and a card press open the quest at the side; a crumb press changes the zone and the
-- bar, the shelf and the cards all follow; how often each part paints for one zone change and for one objective's
-- progress (never twice in one frame, never while hidden); "About this zone" opens the zone's page in the same
-- window and Back returns to the map; a search from the bar; /candle hub off puts everything back and on again
-- works; no error caught through all of it. Measured: the time to the first full paint on The Barrens and on
-- Orgrimmar, and the worst single frame. NOT seen in game.
--   luajit tests/lua/hubjoin_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.defaultState()
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
client.install(S)
_G.UISpecialFrames = {}
_G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end

-- the edit boxes as the game's where it matters (hubopen_mock.lua's stand-in, cut down): who has the keyboard
local focused = nil
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  if kind == "EditBox" then
    fr.text = ""
    fr.SetText = function(self, s)
      s = tostring(s or "")
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end
    fr.GetText = function(self) return self.text end
    fr.SetFocus = function(self)
      if focused == self then return end
      local old = focused
      focused = self
      if old and old.scripts and old.scripts.OnEditFocusLost then old.scripts.OnEditFocusLost(old) end
      if self.scripts and self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    fr.ClearFocus = function(self)
      if focused ~= self then return end
      focused = nil
      if self.scripts and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end
    fr.HasFocus = function(self) return focused == self end
    local hide = fr.Hide
    fr.Hide = function(self) if focused == self then self:ClearFocus() end return hide(self) end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HB, HS, HSD, HC, Wiki = NS.Window, NS.Hub, NS.HubBar, NS.HubShelf, NS.HubShelfData, NS.HubCards, NS.Wiki
local st = W.state
local kdb = client.kdb
kdb.load(true)                                   -- every part of Kobold DB the hub reads (creatures, items, places)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end

-- every error caught by the addon (NS.caught's saved list) and every paint of a slot, with its frame's clock
local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
-- what the window says in chat when a part fails (Panel.sayOnce: "the hub's <slot> could not be ...")
local saidLines = {}
do
  local realSay = NS.Panel.sayOnce
  NS.Panel.sayOnce = function(text, ...)
    if tostring(text):find("could not be", 1, true) then saidLines[#saidLines + 1] = tostring(text) end
    return realSay(text, ...)
  end
end
local paints = {}                                -- { key, at, shown } in order
local KEYS = { "bar", "shelf", "side", "sidePage", "mapTools" }
for _, k in ipairs(KEYS) do
  local d = H.slots()[k]
  if d and type(d.paint) == "function" then
    local real = d.paint
    H.slot({ key = k, build = d.build, layout = d.layout, hide = d.hide,
      paint = function(f, scopes, env)
        local wf = W.frame()
        paints[#paints + 1] = { key = k, at = client.now, shown = wf ~= nil and wf.shown == true }
        return real(f, scopes, env)
      end })
  end
end
local function mark() return #paints end
local function count(from)                       -- slot -> paints since mark `from`
  local n = {}
  for i = from + 1, #paints do local k = paints[i].key n[k] = (n[k] or 0) + 1 end
  return n
end
local function twice(from)                       -- a slot painted twice at one clock reading (one frame) -> text
  local seen = {}
  for i = from + 1, #paints do
    local p = paints[i]
    local id = p.key .. "@" .. string.format("%.4f", p.at)
    if seen[id] then return id end
    seen[id] = true
  end
  return nil
end
local function hiddenPaints(from)
  local n = 0
  for i = from + 1, #paints do if not paints[i].shown then n = n + 1 end end
  return n
end
local function says(n) local t2 = {} for _, k in ipairs(KEYS) do if n[k] then t2[#t2 + 1] = k .. " " .. n[k] end end return table.concat(t2, ", ") end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function winShown() local f = W.frame() return f ~= nil and f.shown == true end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function cardsView() local f = slotFrame("side") return f and HC.viewOf(f) end
-- (Bodies, 2026-12-14) the Items, Monsters and Professions tabs draw their own body instead of the table
-- (notes/hub-shelf.md "Bodies"): what that body drew -> things drawn (rows, tiles), its message
local BODY_VIEW = {
  item = function(f) local b = NS.HubTabItems.view(f) or {} return #(b.rows or {}), b.message end,
  mob = function(f) local b = NS.HubTabMonsters.view(f) or {} return b.shown or 0, b.message end,
  prof = function(f)
    local b = NS.HubTabProfs.view(f) or {}
    local n = 0
    for _, c in pairs(b.cols or {}) do n = n + #(c.rows or {}) end
    return n + #(b.cells or {}), b.message
  end,
}
local function bodyDrawn(v)
  local fn = v and v.body and BODY_VIEW[v.body]
  if not (fn and v.bodyShown and v.bodyFrame and v.bodyFrame.shown) then return nil end
  return fn(v.bodyFrame)
end
-- every tab drawn with its count. The tabs are a list the data gives (HubShelfData.TABS): an outdoor zone has these
-- eight; a dungeon may have more (S26's Bosses tab). Every zone this test counts is outdoors.
local OUTDOOR_TABS = 8
local function counted(v)
  if not (v and type(v.tabs) == "table" and #v.tabs == OUTDOOR_TABS) then return false end
  for _, tb in ipairs(v.tabs) do if not tostring(tb.text):match(" %d+$") then return false end end
  return true
end
local function tabTexts(v) local o = {} for _, tb in ipairs(v and v.tabs or {}) do o[#o + 1] = tb.text end return table.concat(o, " | ") end
local function crumbTexts() local o = {} for _, c in ipairs(HB.view.crumbs or {}) do o[#o + 1] = c.text end return table.concat(o, " > ") end

-- ============================================================ open, hub on
ok(H.on() == false, "the hub is off by default")
client.slash("hub on")
ok(H.on() == true, "/candle hub on")

-- ============================================================ a fresh window: the first news is no zone change
-- (review S25 must-fix 2): fresh window, a monster picked, its full page, Back: the pick is still there and the
-- history has no false map step. The same after the window is closed and opened again, and after hub off / on.
local function freshPick(label)
  for _ = 1, 400 do if not HSD.step() then break end end
  H.setTab("mob")
  for _ = 1, 400 do if not HSD.step() then break end end
  frames(0.1)
  local m = HSD.model(st, NS.env(), "mob")
  local row = m.rows and m.rows[1]
  H.select(row)
  frames(0.1)
  local zone = st.zone
  local before = Wiki.current()
  local _, p0h = Wiki.history()
  H.go("creature", row and row.id)              -- what "Open full page" does
  for _ = 1, 200 do if not Wiki.work() then break end end
  frames(0.1)
  H.back()
  frames(0.1)
  local after = Wiki.current()
  ok(row ~= nil and H.selected() == row and st.zone == zone and W.currentView().key == "zone",
    label .. ": a monster picked, its full page, Back: the pick is still there (" .. tostring(H.selected() and H.selected().name) .. ")")
  ok(after and after.kind == "hub" and (after.id == nil or after.id == zone) and not (before and before.kind == "hub" and before.id ~= zone),
    label .. ": no false map step (" .. tostring(before and before.id) .. " -> " .. tostring(after and after.id) .. ")")
  -- the history from before the pick: only this zone's map entry (at most one) and the page were added
  local added = {}
  local h1 = Wiki.history()
  for k = p0h + 1, #h1 do
    local e = h1[k]
    if not ((e.kind == "hub" and (e.id == zone or e.id == nil)) or (e.kind == "creature" and e.id == (row and row.id))) then
      added[#added + 1] = tostring(e.kind) .. " " .. tostring(e.id)
    end
  end
  ok(#added == 0 and #h1 - p0h <= 2, label .. ": nothing else put on the history (" .. table.concat(added, ", ") .. "; "
    .. (#h1 - p0h) .. " added)")
  H.select(nil)
  H.setTab("take")
  frames(0.1)
end
-- the first zone pick after the window opens is a step (no state news sent before it): Back returns, Forward again
local HBD = NS.HubBarData
local function crumbLine(key)
  local cr = HB.view.crumbs or {}
  for i = #cr, 1, -1 do
    local c = cr[i]
    if c.menu then
      for _, l in ipairs(HBD.menu(c, H.host()) or {}) do if l.zone == key then return l end end
    end
  end
  return nil
end
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
client.slash("")
frames(0.3)
do
  local a = st.zone
  local l = crumbLine("m1413")
  if ok(l ~= nil and a == "m1411", "a crumb list names The Barrens (" .. tostring(a) .. ")") then
    HB.menuPick(l)                                -- the very first thing after the open
    frames(0.1)
    ok(st.zone == "m1413", "the crumb list's pick shows The Barrens")
    H.back()
    frames(0.1)
    ok(st.zone == a and W.currentView().key == "zone", "the first pick after the open: Back returns to Durotar (" .. tostring(st.zone) .. ")")
    H.forward()
    frames(0.1)
    ok(st.zone == "m1413", "and Forward to The Barrens (" .. tostring(st.zone) .. ")")
  end
  -- the same by a click on the map, first thing after the window opens again
  client.slash("")
  W.openZone("m1411")
  frames(0.3)
  st:setZone("m1413", "map")                     -- what a click on the map's zone does (Window.lua)
  frames(0.1)
  H.back()
  frames(0.1)
  ok(st.zone == "m1411", "the first map click after the open: Back returns (" .. tostring(st.zone) .. ")")
  W.openZone("m1411")
  frames(0.1)
end
freshPick("a fresh window")
client.slash("")                                 -- closed
frames(0.1)
client.slash("")                                 -- opened again on the same zone
frames(0.3)
freshPick("opened again")
client.slash("hub off")
frames(0.1)
client.slash("hub on")
frames(0.3)
if not winShown() then client.slash("") frames(0.3) end
freshPick("hub off and on")
client.slash("")
frames(0.1)

-- ============================================================ the time to the first full paint, the worst frame
local function timed(mapId, label)
  client.slash("")                              -- closed
  if winShown() then client.slash("") end
  S.map = mapId
  client.fire("ZONE_CHANGED_NEW_AREA")
  HSD.forget("m" .. mapId)
  frames(0.2)
  local worst, n = 0, 0
  local c0 = os.clock()
  client.slash("")
  local firstMs = (os.clock() - c0) * 1000
  while not counted(shelfView()) and n < 900 do
    local c1 = os.clock()
    frames(1 / 60)
    local ms = (os.clock() - c1) * 1000
    if ms > worst then worst = ms end
    n = n + 1
  end
  local total = (os.clock() - c0) * 1000
  ok(counted(shelfView()) and st.zone == "m" .. mapId, label .. ": every count in " .. n .. " frames")
  return ("%s: the open's own frame %.0f ms, every count after %d more frames (%.0f ms in all), the worst of those %.1f ms (LuaJIT on the stand-in; the game's Lua is slower)")
    :format(label, firstMs, n, total, worst)
end
-- cold: the first two zones this session (nothing of theirs read before)
local tB = timed(1413, "The Barrens")
local tO = timed(1454, "Orgrimmar")
client.slash("")
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
frames(0.2)
local p0 = mark()
local t0 = os.clock()
client.slash("")
ok(winShown() and W.hubShown() and W.currentView().key == "zone" and H.where() == "hub", "/candle opens the hub on the map")
ok(focused == nil, "no edit box takes the keyboard on open")
ok(HB.view.crumbs and #HB.view.crumbs >= 2 and HB.view.crumbs[#HB.view.crumbs].text == "Durotar",
  "the bar's crumbs name the zone (" .. crumbTexts() .. ")")
local n0 = count(p0)
ok((n0.bar or 0) >= 1 and (n0.shelf or 0) >= 1 and (n0.side or 0) >= 1 and (n0.mapTools or 0) >= 1,
  "the open paints every part (" .. says(n0) .. ")")

-- the eight counts, with no click: only frames
local f0 = 0
while not counted(shelfView()) and f0 < 600 do frames(1 / 60) f0 = f0 + 1 end
ok(counted(shelfView()), "the shelf's eight counts arrive with no click, in " .. f0 .. " frames (" .. tabTexts(shelfView()) .. ")")
ok(twice(p0) == nil, "nothing painted twice in one frame while the counts came (" .. tostring(twice(p0)) .. ")")

-- the counts arrive though another reader did the work (S11's join fix in HubShelf: one repaint when the waiting
-- ends with no work of the shelf's own)
do
  local v = shelfView()
  HSD.forget(st.zone)
  W.paint()
  local before = v.repaints or 0
  while HSD.step() do end                       -- the work done by someone else, as the zone's page would
  frames(0.1)
  ok(counted(v) and (v.repaints or 0) == before + 1, "work done elsewhere: one repaint shows the counts ("
    .. before .. " -> " .. tostring(v.repaints) .. "; " .. tabTexts(v) .. ")")
end

-- each tab paints (take, the first, last: a press on the tab shown changes nothing)
local order = {}
for i = 2, #HSD.TABS do order[#order + 1] = HSD.TABS[i] end
order[#order + 1] = HSD.TABS[1]
for _, key in ipairs(order) do
  local pm = mark()
  HS.pressTab(slotFrame("shelf"), key)
  frames(0.05)
  local v = shelfView()
  if BODY_VIEW[key] then
    -- a tab with its own body: the body, not the table, is what shows, and it drew this zone's things
    local n, msg = bodyDrawn(v)
    ok(v.tab == key and v.body == key and v.list == nil and (count(pm).shelf or 0) >= 1 and n ~= nil
      and (n > 0 or (type(msg) == "string" and msg ~= "")),
      "the " .. key .. " tab paints its own body (" .. tostring(n) .. " drawn" .. (msg and (", \"" .. msg .. "\"") or "") .. ")")
  else
    local L = v.list
    local rows = L and L.view and L.view.rows or {}
    ok(v.tab == key and (count(pm).shelf or 0) >= 1 and (#rows > 0 or (type(v.message) == "string" and v.message ~= "")),
      "the " .. key .. " tab paints (" .. #rows .. " rows" .. (v.message and (", \"" .. v.message .. "\"") or "") .. ")")
  end
end

-- a row press: the take tab's first quest at the side
HS.pressTab(slotFrame("shelf"), "take")
frames(0.05)
do
  local v = shelfView()
  local row = v.list.rowPool[1] and v.list.rowPool[1].row
  ok(row and row.kind == "quest", "the take tab's first row is a quest (" .. tostring(row and row.name) .. ")")
  local hist0 = #(Wiki.history())
  local rb = v.list.rowPool[1].b
  rb.scripts.OnClick(rb, "LeftButton")
  frames(0.05)
  ok(st.open == true and st.sel == row.id and W.sideHolds() == "panel" and H.where() == "hub",
    "a row press: the quest at the side (" .. tostring(st.sel) .. ", side holds " .. tostring(W.sideHolds()) .. "), still the map")
  eq(#(Wiki.history()), hist0, "a row press moves no history")
  st:back()
  frames(0.05)
  ok(st.open ~= true and W.sideHolds() == "side", "the quest closed: the cards again")
end

-- a card press: the card's name opens its quest at the side
do
  local v = cardsView()
  local card
  for _, it in ipairs(v.items or {}) do if it.kind == "card" then card = it break end end
  ok(card ~= nil, "Your quests shows a card (" .. tostring(card and card.card.name) .. ")")
  local wdg
  for _, pool in pairs(v.pools) do for _, x in ipairs(pool) do if x.item == card then wdg = x end end end
  ok(wdg and wdg.nameB and wdg.nameB.scripts.OnClick, "the card's name is a button")
  wdg.nameB.scripts.OnClick(wdg.nameB, "LeftButton")
  frames(0.05)
  ok(st.open == true and st.sel == card.card.quest and W.sideHolds() == "panel",
    "a card press: its quest at the side (" .. tostring(st.sel) .. ")")
  st:back()
  frames(0.05)
end

-- a monster row: Hub.select; the side keeps the cards until S25 registers sidePage
do
  HS.pressTab(slotFrame("shelf"), "mob")
  frames(0.05)
  local v = shelfView()
  -- (Bodies) the Monsters tab is its tiles: the first tile's own click, as a player's
  local slots = v.body == "mob" and v.bodyFrame and NS.HubTabMonsters.slots(v.bodyFrame) or {}
  local s = slots[1]
  if s and s.shown and s.tile and s.b and s.b.scripts.OnClick then
    s.b.scripts.OnClick(s.b, "LeftButton")
    frames(0.05)
    local sel = H.selected()
    ok(sel and sel.kind == "creature" and sel.id == s.tile.id, "a monster tile press picks it (" .. tostring(sel and sel.name) .. ")")
    eq(W.sideHolds(), H.slots().sidePage and "sidePage" or "side", "the side: the monster's slot when registered, else the cards (S25 is a stub today)")
    H.select(nil)
  else
    ok(false, "the Monsters tab has a row")
  end
  HS.pressTab(slotFrame("shelf"), "take")
  frames(0.05)
end

-- ============================================================ a crumb press; a zone change
-- On the hub a crumb is our map at that level when we have one, else that place's page (HubBarData.trail): from
-- Durotar, "Kalimdor" is its page, in the same window. The zone's own change by the crumbs is S12's small arrows.
do
  local o = HB.built()
  local piece
  for _, p in ipairs(o.pieces) do if p.crumb and p.crumb.text == "Kalimdor" then piece = p end end
  ok(piece and piece.crumb.open and piece.crumb.link, "the Kalimdor crumb is a link (" .. crumbTexts() .. ")")
  local pm = mark()
  piece.b.scripts.OnClick(piece.b, "LeftButton")
  for _ = 1, 400 do if not Wiki.work() then break end end
  frames(0.1)
  local cur = Wiki.current()
  ok(W.currentView().key == "wiki" and cur and cur.kind == "place", "the crumb opens Kalimdor's page in the window ("
    .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. "; bar: " .. crumbTexts() .. ")")
  ok(twice(pm) == nil, "a crumb press: nothing painted twice in one frame (" .. tostring(twice(pm)) .. ": " .. says(count(pm)) .. ")")
  H.back()
  frames(0.1)
  ok(W.currentView().key == "zone" and st.zone == "m1411", "Back: the map of Durotar")
end
do
  local pm = mark()
  local cardsBefore = cardsView().model
  W.openZone("m1413")                            -- the map's own way (a click on it, "Show on map")
  local n = count(pm)
  ok(st.zone == "m1413", "the zone changes (" .. tostring(st.zone) .. ")")
  ok(HB.view.crumbs[#HB.view.crumbs].text == "The Barrens", "the bar follows (" .. crumbTexts() .. ")")
  ok(cardsView().model ~= cardsBefore, "the cards follow (a new model)")
  ok((n.bar or 0) == 1 and (n.shelf or 0) == 1 and (n.side or 0) == 1 and (n.mapTools or 0) <= 1,
    "one zone change: each part painted once at once (" .. says(n) .. ")")
  local pm2 = mark()
  local f1 = 0
  while not counted(shelfView()) and f1 < 600 do frames(1 / 60) f1 = f1 + 1 end
  local n2 = count(pm2)
  ok(counted(shelfView()), "the new zone's counts arrive (" .. f1 .. " frames, " .. tabTexts(shelfView()) .. ")")
  ok((n2.bar or 0) == 0 and (n2.side or 0) == 0, "while the counts come only the shelf paints (" .. says(n2) .. ")")
  ok(twice(pm) == nil, "nothing painted twice in one frame (" .. tostring(twice(pm)) .. ")")
  NS.joinZonePaints = says(n) .. "; then shelf " .. tostring(n2.shelf or 0) .. " over " .. f1 .. " frames"
  -- the shelf's rows are the new zone's (not only a paint count): every quest to take is given in The Barrens
  local L = shelfView().list
  local wrong = 0
  local sm = HSD.model(st, NS.env(), "take")
  for _, r in ipairs(sm.rows or {}) do if r.at and r.at.zone and r.at.zone ~= "m1413" then wrong = wrong + 1 end end
  ok(L and #(L.rows or {}) > 0 and sm.zone ~= "m1411" and wrong == 0, "the shelf's rows are The Barrens' ("
    .. tostring(sm.zone) .. ", " .. #(L and L.rows or {}) .. " rows, " .. wrong .. " placed elsewhere)")
  W.openZone("m1411")
  frames(0.5)
end

-- ============================================================ the pick and a zone change (S11 review MF3)
-- the pick is cleared when the zone changes, and when a quest is opened; nothing else clears it
do
  H.setTab("mob")
  for _ = 1, 400 do if not HSD.step() then break end end
  frames(0.1)
  local m = HSD.model(st, NS.env(), "mob")
  local row = m.rows and m.rows[1]
  H.select(row)
  frames(0.1)
  ok(row ~= nil and H.selected() == row, "a monster of Durotar picked (" .. tostring(row and row.name) .. ")")
  client.fire("QUEST_LOG_UPDATE")
  frames(0.2)
  ok(H.selected() == row, "the log's news leaves the pick")
  local pm = mark()
  W.openZone("m1413")
  frames(0.1)
  ok(H.selected() == nil, "a zone change clears the pick (" .. tostring(H.selected() and H.selected().name) .. ")")
  ok(twice(pm) == nil, "a zone change with a pick: nothing painted twice in one frame (" .. tostring(twice(pm)) .. ")")
  W.openZone("m1411")
  frames(0.1)
  -- a card pressed with a monster picked (review SF5): the quest opens, the pick goes, each part paints once
  for _ = 1, 400 do if not HSD.step() then break end end
  m = HSD.model(st, NS.env(), "mob")
  H.select(m.rows and m.rows[1])
  frames(0.1)
  local cv = cardsView()
  local wdg
  for _, pool in pairs(cv and cv.pools or {}) do
    for _, x in ipairs(pool) do if x.item and x.item.kind == "card" and x.nameB and x.shown ~= false then wdg = wdg or x end end
  end
  if ok(wdg ~= nil, "a card to press") then
    local pm2 = mark()
    wdg.nameB.scripts.OnClick(wdg.nameB, "LeftButton")
    frames(0.05)
    ok(st.open == true and H.selected() == nil, "a card press with a pick: the quest opens, the pick goes")
    ok(twice(pm2) == nil, "a card press with a pick: nothing painted twice in one frame (" .. tostring(twice(pm2))
      .. ": " .. says(count(pm2)) .. ")")
    st:back()
    frames(0.1)
  end
  H.setTab("take")
  frames(0.1)
end

-- ============================================================ Back walks the zones (S11 review MF5)
-- zone A, a crumb to zone B, a page, Back, Back: zone A's map
do
  W.openZone("m1422")                            -- Western Plaguelands: its "Eastern Kingdoms" crumb is our map
  frames(0.1)
  local o = HB.built()
  local piece
  for _, p in ipairs(o.pieces) do if p.crumb and p.crumb.text == "Eastern Kingdoms" then piece = p end end
  if ok(piece and piece.crumb.zone, "the Eastern Kingdoms crumb is our map (" .. crumbTexts() .. ")") then
    piece.b.scripts.OnClick(piece.b, "LeftButton")
    frames(0.1)
    local b = st.zone
    ok(b ~= "m1422" and W.currentView().key == "zone", "the crumb shows the continent's map (" .. tostring(b) .. ")")
    H.go("place", 1422)
    for _ = 1, 400 do if not Wiki.work() then break end end
    frames(0.1)
    ok(W.currentView().key == "wiki", "a page")
    H.back()
    frames(0.1)
    ok(W.currentView().key == "zone" and st.zone == b, "Back: the continent's map (" .. tostring(st.zone) .. ")")
    H.back()
    frames(0.1)
    ok(W.currentView().key == "zone" and st.zone == "m1422", "Back again: Western Plaguelands' map ("
      .. tostring(st.zone) .. ")")
    H.forward()
    frames(0.1)
    ok(W.currentView().key == "zone" and st.zone == b, "Forward: the continent again (" .. tostring(st.zone) .. ")")
  end
  -- a click on the map (State's "map") is a step too
  W.openZone("m1411")
  frames(0.1)
  st:setZone("m1413", "map")
  frames(0.1)
  H.back()
  frames(0.1)
  ok(st.zone == "m1411", "a zone picked on the map: Back returns (" .. tostring(st.zone) .. ")")
  -- the map following the character is no step
  local before = Wiki.current()
  st:setZone("m1413", "follow")
  frames(0.1)
  local after = Wiki.current()
  ok(before and after and before.id == after.id, "the map following the character adds no step ("
    .. tostring(before and before.id) .. " -> " .. tostring(after and after.id) .. ")")
  W.openZone("m1411")
  frames(0.2)
end

-- ============================================================ one objective's progress
do
  frames(0.5)
  local pm = mark()
  S.quests[840] = S.quests[840] or { title = "Conscript of the Horde", level = 10 }
  S.quests[840].objectives = { { text = "1/5 Kul Tiras Sailor slain", type = "monster", finished = false, numFulfilled = 1, numRequired = 5 } }
  client.fire("QUEST_LOG_UPDATE")
  client.fire("UNIT_QUEST_LOG_CHANGED", "player")
  frames(0.5)
  local n = count(pm)
  ok((n.side or 0) >= 1 and (n.side or 0) <= 2 and (n.bar or 0) <= 1, "one objective's progress: the cards repaint (" .. says(n) .. ")")
  ok(twice(pm) == nil, "nothing painted twice in one frame (" .. tostring(twice(pm)) .. ")")
  NS.joinObjPaints = says(n)
end

-- ============================================================ nothing paints while hidden
do
  client.slash("")
  ok(not winShown(), "/candle closes it")
  local pm = mark()
  S.quests[840].objectives[1].numFulfilled = 2
  client.fire("QUEST_LOG_UPDATE")
  st:setZone("m1413", "pick")                   -- the player walks into another zone (State's command)
  H.setTab("mob")
  frames(1.0)
  ok(not winShown(), "still closed")
  eq(#paints - pm, 0, "closed: nothing paints (zone, objective, tab: " .. says(count(pm)) .. ")")
  H.setTab("take")
  st:setZone("m1411", "pick")
end

-- ============================================================ About this zone, Back
client.slash("")
frames(0.2)
do
  local o = HB.built()
  ok(HB.view.about ~= nil, "the bar offers \"About this zone\"")
  local zoneWas = st.zone
  o.about.b.scripts.OnClick(o.about.b, "LeftButton")
  for _ = 1, 400 do if not Wiki.work() then break end end
  frames(0.2)
  local cur = Wiki.current()
  ok(winShown() and W.currentView().key == "wiki" and H.where() == "page" and cur and cur.kind == "place",
    "About this zone: the zone's page in the same window (" .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. ")")
  local old = rawget(_G, "KoboldsCompendiumWindow")
  ok(not (old and old.shown), "the old Compendium frame stays shut")
  H.back()
  frames(0.2)
  ok(W.currentView().key == "zone" and H.where() == "hub" and st.zone == zoneWas, "Back: the map again, the same zone (" .. tostring(st.zone) .. ")")
end

-- ============================================================ a search from the bar
do
  local box = HB.built().box
  ok(focused == nil, "no box has the keyboard before the click")
  box:SetFocus()
  box.text = "Thrall"
  box.scripts.OnTextChanged(box, true)
  frames(0.6)
  eq(W.currentView().key, "zone", "typing alone keeps the map (Enter commits)")
  box.scripts.OnEnterPressed(box)
  frames(0.2)
  ok(st.find == "Thrall" and W.currentView().key == "search" and H.where() == "view",
    "Enter: the search view with that text (" .. tostring(st.find) .. ", " .. tostring(W.currentView().key) .. ")")
  box:ClearFocus()
  H.go("hub")
  frames(0.2)
  ok(W.currentView().key == "zone", "the map again")
end

io.write("NOTE: " .. tB .. "\n")
io.write("NOTE: " .. tO .. "\n")
io.write("NOTE: zone change: " .. tostring(NS.joinZonePaints) .. "; objective: " .. tostring(NS.joinObjPaints) .. "\n")

-- ============================================================ the take tab's Where never repeats its From
-- (an unnamed hub is "near <its main giver>": on that giver's own row it said "From: X, Where: near X", S11)
do
  local bad, seen = {}, 0
  for _, k in ipairs({ "m1411", "m1413", "m1454", "m1422", "m1423" }) do
    for _, r in ipairs(HSD.model({ zone = k }, NS.env(), "take").rows or {}) do
      seen = seen + 1
      if r.from and r.where == HSD.NEAR .. r.from then bad[#bad + 1] = r.name end
    end
    HSD.forget(k)
  end
  ok(seen > 20 and #bad == 0, "no take row's Where repeats its From (" .. seen .. " rows; " .. table.concat(bad, ", ") .. ")")
end

-- ============================================================ a quest that gives reputation and no experience
-- the cards say "reputation" where the experience would be, by the shelf's own reading (HubShelfData.givesRep)
do
  local repId, repZone
  for _, k in ipairs(KoboldDB.zones()) do
    local z = KoboldDB.zone(k)
    if z and z.kind == "zone" and z.map then
      for _, r in ipairs(HSD.model({ zone = k }, NS.env(), "take").rows or {}) do
        if (r.xp or 0) <= 0 and r.xpText == HSD.REPUTATION then repId, repZone = r.id, k break end
      end
      HSD.forget(k)
    end
    if repId then break end
  end
  ok(repId ~= nil, "the data has a quest to take with reputation and no experience (" .. tostring(repId) .. ")")
  if repId then
    local q = NS.DB.quest(repId, "H") or NS.DB.quest(repId, "A")
    S.log[#S.log + 1] = { header = true, title = "Elsewhere" }
    S.log[#S.log + 1] = { id = repId, title = q and q.name or "a quest", level = q and q.level or 1 }
    client.fire("QUEST_LOG_UPDATE")
    frames(0.3)
    local m = NS.HubCardsData.model(st, NS.env())
    local hit
    for _, g in ipairs(m.groups or {}) do
      for _, c in ipairs(g.cards or g.rows or {}) do if c.quest == repId then hit = c end end
    end
    ok(hit and hit.reputation == true, "its card (or row) carries reputation = true (" .. tostring(hit and hit.xpText) .. ")")
    -- (M1-089) the model now names the reputation (repText, "250 Orgrimmar"); HubCards writes that, and the bare word
    -- "reputation" only when the model has no repText
    ok(hit and type(hit.repText) == "string" and hit.repText ~= "", "the model names that quest's reputation (repText)")
    local said = hit and (type(hit.repText) == "string" and hit.repText or HC.WORDS.reputation)
    ok(hit and HC.rewardText(hit):find(said, 1, true) ~= nil, "and HubCards writes its reputation for it (" .. tostring(hit and HC.rewardText(hit)) .. ")")
    local other
    for _, g in ipairs(m.groups or {}) do for _, c in ipairs(g.cards or g.rows or {}) do if c.quest == 840 then other = c end end end
    ok(other and other.reputation == nil, "a quest with experience has no reputation word")
    table.remove(S.log) table.remove(S.log)
    client.fire("QUEST_LOG_UPDATE")
    frames(0.3)
  end
end

-- ============================================================ the search box over the catcher (S11 review MF4)
do
  local box = HB.built().box
  local catcher = W.built().catcher
  -- the test client keeps a strata (SetFrameStrata) but answers no Get; a level it does not keep: both given here
  for _, f in ipairs({ box, catcher }) do
    rawset(f, "_lvl", f == catcher and 1 or 7)
    if rawget(f, "strata") == nil then rawset(f, "strata", "HIGH") end
    rawset(f, "GetFrameStrata", function(self) return rawget(self, "strata") end)
    rawset(f, "GetFrameLevel", function(self) return rawget(self, "_lvl") end)
    rawset(f, "SetFrameLevel", function(self, l) rawset(self, "_lvl", l) end)
  end
  local s0, l0 = box:GetFrameStrata(), box:GetFrameLevel()
  ok(W.liftSearchBox(box, true) == true, "the box is lifted")
  local _, pop = W.strataNow()
  ok(box:GetFrameStrata() == pop and box:GetFrameLevel() > catcher:GetFrameLevel() + 4,
    "lifted: the popups' strata (" .. tostring(box:GetFrameStrata()) .. "), above the catcher's popups (level "
    .. tostring(box:GetFrameLevel()) .. ")")
  -- the game's map shown behind ours: the strata steps up, and the lifted box with it
  local WM = NS.WorldMap
  local A = WM and WM.adapter
  local realShown = A and A.shown
  if ok(A ~= nil, "the game's map's adapter") then
    A.shown = function() return true end
    W.restrata(nil, true)
    local _, pop2 = W.strataNow()
    ok(pop2 ~= pop and box:GetFrameStrata() == pop2 and catcher:GetFrameStrata() == pop2,
      "the game's map shown: the box follows the catcher up (" .. tostring(box:GetFrameStrata()) .. ")")
    A.shown = realShown
    W.restrata(nil, true)
    ok(box:GetFrameStrata() == pop, "and down again (" .. tostring(box:GetFrameStrata()) .. ")")
  end
  W.liftSearchBox(box, false)
  ok(box:GetFrameStrata() == s0 and box:GetFrameLevel() == l0, "off: the strata and level it had, exactly ("
    .. tostring(box:GetFrameStrata()) .. " " .. tostring(box:GetFrameLevel()) .. ")")
  W.liftSearchBox(box, true)
  W.toggle(false)
  ok(box:GetFrameStrata() == s0 and box:GetFrameLevel() == l0, "the window's closing puts a lifted box back")
  W.toggle(true)
  frames(0.2)
end

-- ============================================================ hub off puts everything back; on again works
do
  if not winShown() then client.slash("") end
  client.slash("hub off")
  frames(0.2)
  ok(H.on() == false and not W.hubShown(), "/candle hub off: the old layout")
  local hidden = true
  for _, k in ipairs(KEYS) do local h = W.hubHolder(k) if h and h.shown then hidden = false end end
  ok(hidden, "hub off: no hub holder shows")
  local pm = mark()
  client.fire("QUEST_LOG_UPDATE")
  W.openZone("m1411")
  frames(0.5)
  eq(#paints - pm, 0, "hub off: no hub part paints")
  client.slash("hub on")
  frames(0.2)
  ok(H.on() and W.hubShown() and winShown() and W.currentView().key == "zone", "/candle hub on again: the hub")
  local f2 = 0
  while not counted(shelfView()) and f2 < 600 do frames(1 / 60) f2 = f2 + 1 end
  ok(counted(shelfView()) and HB.view.crumbs[#HB.view.crumbs].text == "Durotar", "and it works (" .. crumbTexts() .. "; " .. tabTexts(shelfView()) .. ")")
end

-- ============================================================ more ways through (S11 review SF4)
do
  frames(0.2)
  -- a link on a page: page to page, then Back twice to the map
  H.go("place", 1411)
  for _ = 1, 400 do if not Wiki.work() then break end end
  frames(0.1)
  local pm = mark()
  Wiki.open("place", 1413)                       -- what a link on a page calls
  for _ = 1, 400 do if not Wiki.work() then break end end
  frames(0.1)
  local cur = Wiki.current()
  ok(W.currentView().key == "wiki" and cur and cur.id == 1413, "a link on a page: the next page in the window")
  ok(twice(pm) == nil, "page to page: nothing painted twice in one frame (" .. tostring(twice(pm)) .. ")")
  H.back()
  frames(0.1)
  cur = Wiki.current()
  ok(W.currentView().key == "wiki" and cur and cur.id == 1411, "Back: the page before")
  H.back()
  frames(0.1)
  ok(W.currentView().key == "zone" and st.zone == "m1411", "Back again: the map (" .. tostring(st.zone) .. ")")
  -- "Show on map" from a page
  H.go("place", 1413)
  frames(0.1)
  ok(H.showOnMap({ zone = "m1413", x = 50, y = 50, label = "The Barrens" }) == true and W.currentView().key == "zone"
    and st.zone == "m1413", "Show on map from a page: our map at that place")
  W.openZone("m1411")
  frames(0.1)
  -- the window opened on a dungeon, the first time (closed, then the dungeon asked for: review SF6)
  W.toggle(false)
  frames(0.1)
  local pm3 = mark()
  W.openZone("m213")                             -- opens the closed window on Ragefire Chasm
  frames(0.2)
  ok(winShown() and st.zone == "m213", "the window opened on a dungeon (" .. tostring(st.zone) .. ")")
  ok(twice(pm3) == nil, "opened on a dungeon the first time: nothing painted twice in one frame (" .. tostring(twice(pm3))
    .. ": " .. says(count(pm3)) .. ")")
  W.openZone("m1411")
  frames(0.2)
  -- a dungeon picked with the window open
  local pm2 = mark()
  ok(W.openZone("m213") == true and st.zone == "m213", "Ragefire Chasm on our map")
  frames(0.2)
  ok(twice(pm2) == nil, "a dungeon's first open: nothing painted twice in one frame (" .. tostring(twice(pm2)) .. ": "
    .. says(count(pm2)) .. ")")
  ok(HB.view.crumbs[#HB.view.crumbs].text ~= "Durotar", "the bar follows into the dungeon (" .. crumbTexts() .. ")")
  W.openZone("m1411")
  frames(0.2)
  -- the two maps: the game's map shown behind ours, then hidden: the window raised and lowered, the parts still there
  local A = NS.WorldMap and NS.WorldMap.adapter
  if A then
    local real = A.shown
    A.shown = function() return true end
    W.restrata(nil, true)
    frames(0.1)
    ok(W.hubRaised() and winShown() and HB.view.crumbs[#HB.view.crumbs].text == "Durotar", "the game's map behind ours: raised, the hub as it was")
    A.shown = real
    W.restrata(nil, true)
    frames(0.1)
    ok(not W.hubRaised(), "the game's map gone: the old strata")
  end
  -- Escape on the map closes the window (the plan's order); opened again, the hub
  W.escape("stand-in")
  frames(0.1)
  ok(not winShown(), "Escape closes the window")
  W.toggle(true)
  frames(0.3)
  ok(winShown() and W.currentView().key == "zone", "opened again: the map")
end

-- every way a part's error is kept: NS.caught, the slot's own record, the window's paint error, a chat line
do
  local slotErr = {}
  local b = W.built()
  for k, r in pairs(b and b.hub and b.hub.slots or {}) do if r.err then slotErr[#slotErr + 1] = k .. ": " .. tostring(r.err) end end
  eq(#slotErr, 0, "no slot kept an error (" .. table.concat(slotErr, " / ") .. ")")
  eq(W.view.error, nil, "the window's paint kept no error")
  eq(#saidLines, 0, "no part said in chat that it could not be built, laid out or drawn (" .. table.concat(saidLines, " / ") .. ")")
end
eq(#caughtLines(), 0, "no error caught through all of it (" .. table.concat(caughtLines(), " / ") .. ")")
t.done("hubjoin_mock")
