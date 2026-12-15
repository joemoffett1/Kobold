-- The Professions tab of the shelf under the map, design A (2026-12-14; notes/hub-tab-profs.md): HubTabProfs.lua and
-- HubTabProfsData.lua in the whole addon on the shared stand-in client, the real data, the REAL window and shelf
-- (HubShelf.lua's "Bodies" seam), the hub on. The character's skills come through the game's own calls as the
-- stand-in answers them (GetProfessions: Alchemy 212, Herbalism 245, Cooking 130, First Aid 225).
--   the hub off: nothing of the tab is made; at load only the body's table is stored
--   the tab shown: the body instead of the table; twelve cells, the numbers, the ring, the open one; the tab's label
--     is the body's count; one slice a paint while busy, and rows drawn are bounded by what shows
--   an icon pressed: that profession; the pick kept over a zone change; nothing there: one line
--   the wheel: whole rows, each column on its own, clamped
--   a trainer pressed: picked (his dot, his page at the side); a herb's "on map": its places picked on the map
--   a recipe: hover = the game's item tooltip; click = its page; shift-click with the chat box open = its link in the
--     box (no page); refused (no box open, no link) = the page
--   the body hidden on another tab; the hub off again builds nothing more
-- NOT seen in game.
--   luajit tests/lua/hubtabprofs_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
local has = {}
for _, f in ipairs(files) do has[f] = true end
for _, f in ipairs({ "HubTabProfsData.lua", "HubTabProfs.lua" }) do if not has[f] then files[#files + 1] = f end end

_G.KC_WIDGET_LEVELS = true     -- (M1-097) frame levels answered: a person's box a level above its row
local S = client.defaultState()
client.install(S)
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
-- the character's professions, as the game's own calls answer them (Game.lua's second source)
local PROFS = { [1] = { 212, 171 }, [2] = { 245, 182 }, [5] = { 130, 185 }, [6] = { 225, 129 } }
_G.GetProfessions = function() return 1, 2, nil, nil, 5, 6 end
_G.GetProfessionInfo = function(i) local p = PROFS[i] if p then return "x", 0, p[1], 300, 0, 0, p[2] end end
-- the chat box and the link (recorded); shift. The ASSUMED Forever layout (M1-086; assumed, not seen in game; `/candle
-- hub link` tells): the box calls in ChatFrameUtil, no ChatEdit_* globals. hubtabitems_mock runs every other layout.
local shift, box, inserted = false, nil, {}
local rebound = false                       -- the game's link modifier set to something other than Shift
_G.IsShiftKeyDown = function() return shift end
_G.IsModifiedClick = function(what) return what == "CHATLINK" and not rebound and shift or false end
local answer = true                         -- what the game's ChatFrameUtil.InsertLink answers (true: it took the link)
_G.ChatFrameUtil = { GetActiveWindow = function() return box end, GetLastActiveWindow = function() return box end,
  InsertLink = function(link) inserted[#inserted + 1] = link return answer end }
_G.ChatEdit_GetActiveWindow, _G.ChatEdit_InsertLink = nil, nil
local realGII = _G.GetItemInfo
_G.GetItemInfo = function(id)
  if type(realGII) == "function" then
    local r = { realGII(id) }
    if r[1] then r[2] = "|cffffffff|Hitem:" .. tostring(id) .. "::::::::|h[" .. tostring(r[1]) .. "]|h|r" return unpack(r) end
  end
  return "Item " .. tostring(id), "|cffffffff|Hitem:" .. tostring(id) .. "::::::::|h[Item " .. tostring(id) .. "]|h|r", 1
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order (and ours): " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HS, P, D, Wiki = NS.Window, NS.Hub, NS.HubShelf, NS.HubTabProfs, NS.HubTabProfsData, NS.Wiki
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end
NS.HubZoneJob.setClock(false)

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function body() local v = shelfView() return v and v.bodyFrame end
local function pv() local b = body() return b and P.view(b) end
local function settle()
  for _ = 1, 400 do
    frames(1 / 60)
    local v = shelfView()
    if v and v.body == "prof" and not P.busy({ zone = W.state.zone }) then break end
  end
  frames(0.05)
end
local function tabLabel(key)
  for _, tb in ipairs(shelfView().tabs or {}) do if tb.key == key then return tb.text end end
end

-- ============================================================ at load: only the body's table
ok(type(NS.HubShelfBodies) == "table" and type(NS.HubShelfBodies.prof) == "table", "the body is registered at load")
eq(P.made, 0, "at load: not one frame made")

-- ============================================================ the hub off: nothing of ours
do
  S.map = 1454
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.slash("")
  H.setTab("prof")
  frames(0.3)
  eq(P.made, 0, "the hub off, the Professions tab chosen: not one frame of the tab made")
  eq(P.log.paints, 0, "the hub off: never painted")
  W.toggle(false)
  frames(0.1)
end

-- ============================================================ the hub on, Orgrimmar (a city)
client.slash("hub on")
S.map = 1454
client.fire("ZONE_CHANGED_NEW_AREA")
client.slash("")
H.setTab("prof")
frames(0.1)
local v = shelfView()
ok(v and v.body == "prof" and v.bodyShown, "the Professions tab shows our body instead of the table (" .. tostring(v and v.body) .. ")")
local paints0, slices0 = P.log.paints, P.log.slices
settle()
local view = pv()
ok(view ~= nil, "the body's view")
eq(#view.cells, 12, "twelve icons")
eq(view.state, "ready", "Orgrimmar read")
local env = NS.env()
ok(type(env.skill) == "table" and env.skill[171] == 212, "the env has the stand-in's skills (Alchemy 212)")
local byId, sum = {}, 0
for _, c in ipairs(view.cells) do byId[c.id] = c sum = sum + (c.n or 0) end
ok(byId[171].ring and byId[182].ring and byId[185].ring and byId[129].ring, "the player's four professions ringed")
ok(not byId[164].ring, "Blacksmithing not ringed")
eq(byId[171].label, "Alchemy 212", "a ringed icon's name shows the skill")
-- a city: the player's profession with the most here (Orgrimmar: Alchemy, before Cooking), worked out from the cells
local most, mostN = nil, -1
for _, c in ipairs(view.cells) do if c.ring and (c.n or 0) > mostN then most, mostN = c.id, c.n end end
eq(view.open, most, "a city: the player's profession with the most here open with no click")
ok(byId[most].lit, "the open one is lit")
local g = D.peek(W.state.zone)
eq(sum, D.count(g), "the numbers add to the tab's count")
ok(tostring(tabLabel("prof")):find(tostring(D.count(g)), 1, true), "the tab's label carries the body's count: " .. tostring(tabLabel("prof")))
-- counted in the logic's own tally (g.works: every call of D.work, a job step or a slice of ours)
ok((g.works or 0) <= P.log.paints, "at most one piece of the tab's work a paint, every paint so far (" .. tostring(g.works)
  .. " works, " .. P.log.paints .. " paints)")
local fit = view.fit
ok(fit >= 1, "whole rows fit: " .. tostring(fit))
ok(#view.cols.right.rows <= fit and #view.cols.left.rows <= fit, "no more rows drawn than fit")
eq(#caughtLines(), 0, "nothing caught: " .. tostring(caughtLines()[1]))

-- ============================================================ an icon: that profession
local cellOf = {}
for i, c in ipairs(view.cells) do cellOf[c.id] = i end
P.pressCell(body(), cellOf[171])
frames(0.05)
settle()
view = pv()
eq(view.open, 171, "Alchemy pressed: Alchemy shows")
eq(D.picked(), 171, "the pick kept")
local nTrain = view.cols.left.n
ok(nTrain >= 1, "Orgrimmar's Alchemy trainers listed (" .. tostring(nTrain) .. ")")
local drawsBefore = P.log.rowsDrawn

-- ============================================================ a trainer pressed: picked (dot and side page)
do
  local o = P.objOf(body())
  local r = o.colL.rows[1]
  ok(r and r.data and r.data.kind == "creature", "the first left row is a trainer")
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  local p = H.selected()
  ok(p and p.kind == "creature" and p.id == r.data.id, "a trainer pressed: he is picked")
  eq(W.sideHolds(), "sidePage", "his page at the side")
  ok(HS.isPickedInBody(body(), r.data), "his row looks picked")
  H.select(nil)
  frames(0.05)
end

-- ============================================================ (M1-097) a person's name: on the map
do
  local o = P.objOf(body())
  -- the trainer's name: its own box, in the link blue, a level above the row
  local rt = o.colL.rows[1]
  local tb = rt and rt.personBox
  ok(tb and tb.shown and tb.b.shown, "a trainer's name is a small box of its own (" .. tostring(rt and rt.data and rt.data.name) .. ")")
  local Sk = NS.Skin
  eq(tb and tb.ink, "hubBlue", "in the link blue the cards use for places")
  local lvRow = rt and rt.b.GetFrameLevel and rt.b:GetFrameLevel() or 0
  local lvBox = tb and tb.b.GetFrameLevel and tb.b:GetFrameLevel() or 0
  ok(lvBox > lvRow, "a level above the row (" .. tostring(lvBox) .. " over " .. tostring(lvRow) .. ")")
  ok(tb and tb.fs.text == rt.data.name, "it reads the trainer's name")
  ok(tb and tb.over == rt.name, "the row's own name string keeps the layout, unseen under it (no second name drawn)")
  -- hover: lighter, and the tooltip says what a press does
  local said = nil
  local realTip = Sk.tipShow
  Sk.tipShow = function(_, rows) said = rows return "ours" end
  tb.b.scripts.OnEnter(tb.b)
  Sk.tipShow = realTip
  ok(said and said[2] and said[2].text == "Click: show on the map", "its tooltip: \"Click: show on the map\"")
  eq(tb.ink, "hubText", "under the mouse: lighter")
  tb.b.scripts.OnLeave(tb.b)
  eq(tb.ink, "hubBlue", "and blue again after")
  -- a press: picked on the map (the same path a monster takes: HubPicks draws it)
  H.select(nil)
  local zone0 = W.state.zone
  tb.b.scripts.OnClick(tb.b, "LeftButton")
  frames(0.1)
  local p = H.selected()
  ok(p and p.kind == "creature" and p.id == rt.data.id and p.at and p.at.zone == zone0, "a trainer's name pressed: he is picked on this map")
  local sm = NS.HubPicks.of(p, zone0)
  ok(sm and sm.drawn >= 1, "his dot drawn (" .. tostring(sm and sm.words) .. ")")
  H.select(nil)
  frames(0.05)
  -- a recipe whose seller or dropper has a place: its name is the box; one with none: plain
  local withP, plainOk = nil, true
  for _, r in ipairs(o.colR.rows) do
    if r.data and r.data.kind == "recipe" and r.b.shown then
      if r.person then withP = withP or r
      elseif r.personBox and r.personBox.shown then plainOk = false end
    end
  end
  ok(withP ~= nil, "a recipe row names a person with a place: " .. tostring(withP and withP.data.who))
  ok(plainOk, "a recipe row whose person has no place: no box")
  if withP then
    local bx = withP.personBox
    ok(bx.shown and bx.fs.text == withP.data.who, "the seller's name is the box (" .. tostring(bx.fs.text) .. ")")
    ok(bx.over == withP.who, "the row's own string unseen under it")
    local w1, room = bx.w or 0, bx.room or 0
    ok(w1 > 0 and room >= 90 and w1 <= room, ("as wide as the name, never past the seller column's room (%.1f of %.1f)"):format(w1, room))
    HS.showPerson(bx, withP.who, "A Made-up Seller With A Very Long Name Indeed", "Made-up", 40)
    ok(bx.w == 40, "a name longer than its room: cut at the room (" .. tostring(bx.w) .. ")")
    HS.showPerson(bx, withP.who, withP.data.who, withP.person.name, room)
    local h0 = #Wiki.history()
    local pid = withP.person.id
    local pz = withP.person.at.zone
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    frames(0.1)
    local pk = H.selected()
    ok(pk and pk.id == pid, "the seller's name pressed: picked (" .. tostring(pid) .. " in " .. tostring(pz) .. ")")
    eq(W.state.zone, pz, "the map shows the seller's zone")
    eq(#Wiki.history(), h0, "no item page opened by the name")
    -- (review M1) a right-click on the name: the row's wiki menu; a shift-click with the chat box open: the row's link
    if pz ~= zone0 then W.setZone(zone0) settle() end
    H.select(nil)
    local WM = NS.WikiMenu
    local realOpen = WM.openForRow
    local menuFor = nil
    WM.openForRow = function(tab, row) menuFor = row return true end
    bx.b.scripts.OnClick(bx.b, "RightButton")
    WM.openForRow = realOpen
    ok(menuFor == withP.data, "a right-click on the name: the row's wiki menu (" .. tostring(menuFor and menuFor.name) .. ")")
    ok(H.selected() == nil, "and nobody picked")
    local n0 = #inserted
    shift, box = true, {}
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    frames(0.05)
    eq(#inserted, n0 + 1, "a shift-click on the name with the chat box open: the row's link put in the box")
    ok(inserted[#inserted] and inserted[#inserted]:find("|Hitem:" .. withP.data.id, 1, true), "the recipe's own link")
    ok(H.selected() == nil, "and nobody picked")
    shift, box = false, nil
    while #inserted > 0 do table.remove(inserted) end
    if pz ~= zone0 then
      W.setZone(zone0)
      settle()
    end
    H.select(nil)
    frames(0.05)
  end
  -- a seller in ANOTHER zone: the map goes there first, then he is picked
  local far = HS.person(4577, "Millie Gregorian", zone0)    -- Undercity's tailoring supplier
  ok(far and far.at.zone == "m1458", "a person of another zone: his row's place is his own zone's")
  local o2 = P.objOf(body())
  local rr = o2.colR.rows[1]
  rr.person = far
  local moved0 = HS.personLog.moved
  P.pressPerson(body(), "right", 1)
  frames(0.1)
  eq(W.state.zone, "m1458", "the map goes to his zone")
  ok(H.selected() and H.selected().id == 4577, "and he is picked there")
  eq(HS.personLog.moved, moved0 + 1, "one move, the press's own")
  ok(HS.person(99999999, "Nobody", zone0) == nil, "a person the data has no place for: no row")
  H.select(nil)
  W.setZone(zone0)
  settle()
end

-- ============================================================ a recipe: tooltip, page, link
do
  local o = P.objOf(body())
  local r = o.colR.rows[1]
  ok(r and r.data and r.data.kind == "recipe", "the first right row is a recipe (" .. tostring(r and r.data and r.data.name) .. ")")
  -- a stand-in GameTooltip (the shared client has none): what the hover asks of it is recorded
  local setItem, lines = 0, {}
  local realT = rawget(_G, "GameTooltip")
  _G.GameTooltip = { SetOwner = function() end, SetItemByID = function(_, id) setItem = id end,
    AddLine = function(_, text) lines[#lines + 1] = text end, Show = function() end, Hide = function() end,
    ClearLines = function() end }
  r.b.scripts.OnEnter(r.b)
  eq(setItem, r.data.id, "hover: the game's own item tooltip of that recipe")
  ok(table.concat(lines, "|"):find("Sold here by", 1, true) or table.concat(lines, "|"):find("Drops here from", 1, true),
    "our lines under it name who sells or drops it: " .. table.concat(lines, "|"))
  r.b.scripts.OnLeave(r.b)
  _G.GameTooltip = realT
  -- shift-click with the chat box open: its link, no page
  local h0 = #Wiki.history()
  shift, box = true, {}
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.05)
  eq(#inserted, 1, "shift-click with the chat box open: one link put in the box")
  ok(inserted[1] and inserted[1]:find("|Hitem:" .. r.data.id, 1, true), "the game's own link of that item")
  eq(#Wiki.history(), h0, "the link put in: no page opened")
  -- shift-click with no box open: the page
  box = nil
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  eq(#inserted, 1, "no chat box open: no link")
  local cur = Wiki.current and Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == r.data.id, "no chat box open: the item's page (" .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. ")")
  ok(P.probes.link == "no chat box open", "the probe says why: " .. tostring(P.probes.link))
  -- (review P5) a PLAIN click with the chat box open: the page, no link (Game.chatLink's contract: shift held now)
  H.back()
  frames(0.1)
  shift, box = false, {}
  local n0 = #inserted
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  eq(#inserted, n0, "a plain click with the chat box open: no link put in")
  cur = Wiki.current and Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == r.data.id, "a plain click with the chat box open: the item's page")
  -- (review P10) the game answers false: not believed; the press is a plain click (the page)
  H.back()
  frames(0.1)
  shift, box, answer = true, {}, false
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  eq(#inserted, n0 + 1, "the game asked once")
  cur = Wiki.current and Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == r.data.id, "ChatFrameUtil.InsertLink answered false: not believed, the item's page opens")
  ok(P.probes.link ~= "the game took the link", "the probe does not say the game took it: " .. tostring(P.probes.link))
  -- and an answer that is not true (nil) is not believed either
  H.back()
  frames(0.1)
  answer = nil
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  cur = Wiki.current and Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == r.data.id, "ChatFrameUtil.InsertLink answered nothing (box text unreadable): the item's page opens")
  -- (M1-086 review M4) the tab follows the game's link modifier through the helper, as the Items tab: no Shift check
  -- of its own. IsShiftKeyDown missing, the link modifier held: linked; Shift held but the modifier rebound: the page.
  H.back()
  frames(0.1)
  answer = true
  local realShift = _G.IsShiftKeyDown
  _G.IsShiftKeyDown = nil
  shift, box = true, {}
  local n1 = #inserted
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.05)
  eq(#inserted, n1 + 1, "no IsShiftKeyDown, the game's link modifier held: the link (no Shift check of the tab's own)")
  ok(NS.Game.chatLinkDebug():find("item " .. r.data.id, 1, true), "the read-out sees the Professions tab's shift-click")
  _G.IsShiftKeyDown = realShift
  rebound = true
  r.b.scripts.OnClick(r.b, "LeftButton")
  frames(0.1)
  eq(#inserted, n1 + 1, "Shift held, the link modifier rebound: no link")
  cur = Wiki.current and Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == r.data.id, "Shift held, the link modifier rebound: the item's page")
  rebound = false
  shift, box, answer = false, nil, true
  H.back()
  frames(0.1)
end

-- ============================================================ (review P3) "you know it" only on a TRUE answer
do
  local realIPS, realISK = rawget(_G, "IsPlayerSpell"), rawget(_G, "IsSpellKnown")
  local said
  _G.IsSpellKnown = nil
  for _, v in ipairs({ 1, "yes", {}, false }) do
    said = v
    _G.IsPlayerSpell = function() return said end
    eq(P.known(2329, {}), nil, "IsPlayerSpell answering " .. tostring(v) .. " (not true): not known")
  end
  _G.IsPlayerSpell = function() return true end
  eq(P.known(2329, {}), true, "IsPlayerSpell answering true: known")
  _G.IsPlayerSpell = nil
  _G.IsSpellKnown = function() return 1 end
  eq(P.known(2329, {}), nil, "IsSpellKnown answering 1: not known")
  eq(P.known(2329, { recipeKnown = function() return "yes" end }), nil, "env.recipeKnown answering \"yes\": not known")
  eq(P.known(2329, { recipeKnown = function() return true end }), true, "env.recipeKnown answering true: known")
  -- through the row: a recipe row's need is "needs N", never "you know it", on such an answer
  _G.IsSpellKnown = function() return 1 end
  HS.paint(slotFrame("shelf"))
  local any = false
  for _, rr in ipairs(pv().cols.right.rows or {}) do if rr.need == "you know it" then any = true end end
  ok(not any, "a row with an answer that is not true: no \"you know it\"")
  _G.IsSpellKnown = function() return true end
  HS.paint(slotFrame("shelf"))
  any = false
  for _, rr in ipairs(pv().cols.right.rows or {}) do if rr.need == "you know it" then any = true end end
  ok(any, "the same rows with a true answer: \"you know it\" (the check above can see it)")
  _G.IsPlayerSpell, _G.IsSpellKnown = realIPS, realISK
  HS.paint(slotFrame("shelf"))
end

-- ============================================================ The Barrens (wild): the pick kept; the wheel; a herb
W.setZone("m1413")
frames(0.1)
H.setTab("prof")
eq(W.state.zone, "m1413", "the window shows The Barrens")
settle()
view = pv()
eq(view.open, 171, "the pick kept over a zone change: Alchemy in The Barrens")
D.pick(nil)
HS.paint(slotFrame("shelf"))
settle()
view = pv()
eq(view.open, 182, "no pick, outdoors: Herbalism (gathered with here) open with no click")
do
  local o = P.objOf(body())
  local col = o.colR
  local n = view.cols.right.n
  ok(n > fit, "more herbs than fit (" .. n .. " for " .. fit .. ")")
  local first = view.cols.right.rows[1].name
  P.wheel(body(), "right", 1)
  local v2 = pv()
  eq(v2.cols.right.top, math.min(D.SIZE.wheel, n - fit), "the wheel: whole rows down")
  ok(v2.cols.right.rows[1].name ~= first or n - fit == 0, "other rows show")
  P.wheel(body(), "right", 100)
  eq(pv().cols.right.top, n - fit, "never past the last whole page")
  P.wheel(body(), "right", -100)
  eq(pv().cols.right.top, 0, "back to the top")
  -- the herb's "on map": its places picked
  local r = col.rows[1]
  local s = NS.Skin.state[r.chip]
  ok(s ~= nil and r.chip:IsShown(), "a herb row has its \"on map\"")
  r.chip.scripts.OnClick(r.chip, "LeftButton")
  frames(0.1)
  local p = H.selected()
  ok(p and p.kind == "node" and p.type == "Herb" and p.at and #p.at.points > 0, "on map: that herb's places picked ("
    .. tostring(p and p.name) .. ", " .. tostring(p and p.at and #p.at.points) .. " places)")
  ok(NS.HubPicks.view and (NS.HubPicks.view.drawn or 0) > 0, "its dots drawn on our map (" .. tostring(NS.HubPicks.view.drawn) .. ")")
  H.select(nil)
end
-- a profession with nothing here: Fishing
P.pressCell(body(), cellOf[356])
settle()
view = pv()
ok(view.message and view.message:find("Nothing for Fishing", 1, true), "nothing here: one calm line (" .. tostring(view.message) .. ")")

-- ============================================================ cost: rows drawn per paint
do
  local d0, p0 = P.log.rowsDrawn, P.log.paints
  P.pressCell(body(), cellOf[165])
  settle()
  for _ = 1, 10 do HS.paint(slotFrame("shelf")) end
  local per = (P.log.rowsDrawn - d0) / math.max(1, P.log.paints - p0)
  ok(per <= 2 * fit, ("rows drawn a paint at most both columns' whole rows (%.1f a paint, %d fit)"):format(per, fit))
end

-- ============================================================ (review 2026-12-14) ONE number on the tab's label
-- Western Plaguelands, never opened on this tab: the Items tab shown while the zone's job runs; the Professions label is the
-- body's count from the first moment it shows a number, and the same once the tab is picked
do
  H.setTab("item")                       -- first: the Professions body must never see this zone
  frames(0.05)
  local paintsW = P.log.paints
  W.setZone("m1422")
  frames(0.1)
  local job
  for _ = 1, 3000 do
    frames(1 / 60)
    job = NS.HubZoneJob.peek(1422)
    if job and job.ready then break end
  end
  frames(0.1)
  ok(job and job.ready, "Western Plaguelands' job done with the Items tab shown")
  eq(P.log.paints, paintsW, "the Professions body was never painted in Western Plaguelands")
  local before = tabLabel("prof")
  local n = D.count(D.open("m1422", true))
  ok(type(n) == "number", "the body's count once the job is done, the tab never shown: " .. tostring(n))
  eq(before, "Professions " .. tostring(n), "another tab shown: the Professions label is the body's count")
  ok(n ~= #(job.profs or {}), ("the job's line count (%d) is another number than the body's (%d): the check can see a mix-up"):format(#(job.profs or {}), n))
  H.setTab("prof")
  settle()
  eq(tabLabel("prof"), before, "the tab picked: the same label")
  local seen = {}
  for _ = 1, 30 do frames(1 / 60) seen[tabLabel("prof")] = true end
  local k = 0
  for _ in pairs(seen) do k = k + 1 end
  eq(k, 1, "one label while it is shown")
  -- the world drops left out: said in the recipes' head, never a row
  local best, bestN = nil, 0
  local gW = D.peek("m1422")
  for id, b in pairs(gW.by) do if (b.world or 0) > bestN and b.n > 0 then best, bestN = id, b.world end end
  ok(best ~= nil, "Western Plaguelands has a profession with world drops left out (" .. tostring(bestN) .. ")")
  local ci
  for i, c in ipairs(pv().cells) do if c.id == best then ci = i end end
  P.pressCell(body(), ci)
  settle()
  local vv = pv()
  local note = (vv.cols.right.note or "") .. "|" .. (vv.cols.left.note or "") .. "|" .. tostring(vv.message)
  ok(note:find(tostring(bestN) .. " world-drop recipe", 1, true), "the head says \"" .. bestN .. " world-drop recipes not listed\": " .. note)
end

-- ============================================================ another tab hides it; the hub off builds nothing more
local hides = P.log.hides
H.setTab("mob")
frames(0.1)
ok(P.log.hides > hides, "another tab: the body is hidden")
local made = P.made
client.slash("hub off")
H.setTab("prof")
frames(0.3)
eq(P.made, made, "the hub off: nothing more made")
eq(#caughtLines(), 0, "nothing caught at the end: " .. tostring(caughtLines()[1]))

t.done("hubtabprofs_mock")
