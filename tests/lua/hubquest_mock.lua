-- A quest beside the map (slice S15, ticket M1-074, 2026-12-14; notes/hub-quest-side.md): the whole addon in .toc
-- order on the shared stand-in client, the real data and the real window. With the hub off the quest box is exactly
-- as before (nothing of the hub's look is made). With it on, a quest opened from a shelf row, a card's name or a map
-- mark shows Candle's own quest page in the right column in the hub's dark look: "< Your quests" on top (back to the
-- cards at the same place), "More details" at its right, the page at most Panel.HUB.read wide from the left margin, scrolling
-- inside the column, Abandon / Share / Track at its foot and reached only by their own buttons. Opening clears a
-- picked monster, moves neither the map nor the history; the shelf outlines the row; switching the hub off and on
-- with the page open swaps the look both ways. NOT seen in game.
--   luajit tests/lua/hubquest_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
_G.GetScreenWidth = function() return 3600 end
_G.GetScreenHeight = function() return 1400 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
local CF = _G.CreateFrame
_G.CreateFrame = function(...)
  local f = CF(...)
  local show, hide = f.Show, f.Hide
  f.Show = function(self) self.vis = true return show(self) end
  f.Hide = function(self) self.vis = false return hide(self) end
  return f
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HS, HC, Wiki, Panel, Sheet, K = NS.Window, NS.Hub, NS.HubShelf, NS.HubCards, NS.Wiki, NS.Panel, NS.QuestSheet, NS.Skin
local st = W.state
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end

-- every game action the page could reach, recorded and never done (the bar's own clicks are the only way in)
local acts = {}
local realTrack = NS.Game.track                    -- the stand-in client's tracking, for the track box's check only
for _, k in ipairs({ "track", "share", "abandon" }) do
  NS.Game[k] = function(id) acts[#acts + 1] = k .. " " .. tostring(id) return true end
end
-- the colour each font string was last given (the stand-in's SetTextColor does nothing)
local colours = setmetatable({}, { __mode = "k" })
local realCall = K.call
K.call = function(o, m, ...)
  if m == "SetTextColor" and type(o) == "table" then colours[o] = { ... } end
  return realCall(o, m, ...)
end
local fills = setmetatable({}, { __mode = "k" })  -- a texture made by Skin.rect -> its colour (the stand-in keeps none)
local realRect = K.rect
K.rect = function(parent, c, ...)
  local tx = realRect(parent, c, ...)
  if type(tx) == "table" then fills[tx] = c end
  return tx
end
local function same(c, d) return type(c) == "table" and type(d) == "table" and c[1] == d[1] and c[2] == d[2] and c[3] == d[3] end
local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function winShown() local f = W.frame() return f ~= nil and f.shown == true end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function cardsView() local f = slotFrame("side") return f and HC.viewOf(f) end
local function press(b) if b and b.scripts and b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") return true end return false end
-- shown as the game would: a frame is visible unless it (or a parent) was hidden; the stand-in's frames start with
-- shown = false, so a frame's own Show / Hide are recorded (vis) from the CreateFrame wrapper above
local function shown(f)
  local x = f
  while type(x) == "table" do
    local v = x.vis
    if v == false or (v == nil and x.shown == false) then return false end
    if x == W.frame() then return x.shown == true end
    x = x.parent
  end
  return false
end
local INK = {}
for _, k in ipairs({ "ink", "inkTitle", "inkDim", "inkRule", "link" }) do INK[k] = K.C[k] end
local REAL_C = K.C
local SKIN_C = {}                                   -- every name of Skin.C as loaded (the same tables)
for k, v in pairs(REAL_C) do SKIN_C[k] = v end
local function inkKept()
  for k, v in pairs(SKIN_C) do if REAL_C[k] ~= v then return false, k end end
  for k in pairs(REAL_C) do if SKIN_C[k] == nil then return false, k end end
  return true
end
-- Skin.C behind a write guard for the length of every paint of the hub's page: a write is recorded (and done)
local cWrites, hubPaints = {}, 0
local function guardPanel(p)
  local own = getmetatable(p).__index.hubPaintBox
  p.hubPaintBox = function(self, ...)
    hubPaints = hubPaints + 1
    K.C = setmetatable({}, { __index = REAL_C, __newindex = function(_, k, v)
      cWrites[#cWrites + 1] = tostring(k)
      rawset(REAL_C, k, v)
    end })
    local r = { pcall(own, self, ...) }
    K.C = REAL_C
    if not r[1] then error(r[2], 0) end
    return unpack(r, 2)
  end
end

-- ============================================================ the hub off: the box as before, nothing of the hub made
local pn = W.panel and W.panel()
client.slash("")
frames(0.2)
ok(winShown() and not W.hubShown(), "/candle opens today's window, the hub off")
pn = W.panel()
guardPanel(pn)
st:openQuest(840)
frames(0.1)
ok(pn.view.open == 840 and pn.hubMode ~= true and pn.hub == nil and pn.counts.hubSwitch == nil and pn.view.hub == nil,
  "hub off: the quest box is the old one and nothing of the hub's look was made")
ok(shown(pn.backBtn) and shown(pn.moreBtn) and shown(pn.sheet), "hub off: Back, More details and the parchment as before")
ok(Panel.hubFold == nil and Sheet.folded.graph == nil, "hub off: \"Needs and opens\" is left as the player has it")
local oldTitle, oldPara = nil, nil                  -- the old page's colours, to be the same after the hub was used
local function oldColours()
  local tf, pf = nil, nil
  local paraText = nil
  for _, b in ipairs(pn.view.box or {}) do if b.kind == "para" and type(b.text) == "string" and b.text ~= "" then paraText = b.text break end end
  for i = 1, pn.painter.n.fs do
    local fs = pn.painter.fs[i]
    local tx = tostring(fs.text or "")
    if not tf and pn.view.box[1] and tx == pn.view.box[1].text then tf = fs end
    if not pf and paraText and tx == paraText then pf = fs end
  end
  return tf and colours[tf], pf and colours[pf]
end
oldTitle, oldPara = oldColours()
ok(same(oldTitle, K.C.inkTitle) and same(oldPara, K.C.ink), "hub off: the old page's title and text in the parchment ink")
local sheetsOff = 0
for _ in pairs(Sheet.sheets) do sheetsOff = sheetsOff + 1 end
st:back()
client.slash("")
frames(0.1)

-- ============================================================ the hub on: a shelf row opens the quest at the side
client.slash("hub on")
client.slash("")
frames(0.3)
for _ = 1, 600 do if not NS.HubShelfData.step() then break end end
frames(0.2)
ok(winShown() and W.hubShown() and W.sideHolds() == "side", "hub on: the cards hold the side column")
local hist0, back0, zone0 = #(Wiki.history()), H.canBack(), st.zone
HS.pressTab(slotFrame("shelf"), "take")
frames(0.05)
local takeId
do
  local v = shelfView()
  local p = v and v.list and v.list.rowPool[1]
  takeId = p and p.row and p.row.id
  ok(p and p.row and p.row.kind == "quest", "the take tab's first row is a quest (" .. tostring(p and p.row and p.row.name) .. ")")
  press(p and p.b)
  frames(0.05)
end
local HB = pn.hub
ok(st.open == true and st.sel == takeId and W.sideHolds() == "panel" and pn.hubMode == true and type(HB) == "table",
  "a shelf row: its quest in the right column, in the hub's look (side holds " .. tostring(W.sideHolds()) .. ")")
eq(pn.view.hub and pn.view.hub.back, "< Your quests", "the top line reads \"< Your quests\"")
eq(pn.view.hub and pn.view.hub.more, "More details", "and \"More details\" at its right")
ok(shown(HB.frame) and shown(HB.back) and shown(HB.more) and shown(HB.sheet) and not shown(pn.backBtn) and not shown(pn.moreBtn)
  and not shown(pn.sheet), "the old chrome (Back, More details, the parchment) hidden; the hub's top line and page shown")
ok(type(pn.view.box) == "table" and pn.view.box[1] and pn.view.box[1].kind == "title", "Candle's own page: its blocks start with the title")
ok(HB.painter ~= pn.painter, "the page is painted by a painter of its own (the old one's frames keep the parchment ink)")
local sheetsOn = 0
for _ in pairs(Sheet.sheets) do sheetsOn = sheetsOn + 1 end
eq(sheetsOn, sheetsOff + 1, "one painter more, made the first time the hub's look was wanted")
eq(st.zone, zone0, "the map did not move")
eq(H.where(), "hub", "still the hub")
eq(#(Wiki.history()), hist0, "opening a quest is not a step of the history")
eq(H.canBack(), back0, "Back in the bar is as it was")
do
  local v = shelfView()
  local rows = v and v.list and v.list.view and v.list.view.rows or {}
  local lit = nil
  for _, r in ipairs(rows) do if r.picked then lit = lit or r end end
  local first = v.list.rowPool[1].row
  ok(lit ~= nil and first and first.id == takeId and rows[1] and rows[1].picked == true,
    "the shelf outlines the row that is open (row " .. tostring(lit and lit.index) .. ")")
end
local side = W.view.hubRects.side
eq(pn.view.hub.colW, side.w, "the page is laid out at the side rectangle's width (" .. side.w .. ")")
eq(pn.view.hub.readW, math.min(side.w - 2 * Panel.HUB.padX, Panel.HUB.read), "the reading width at 410: the column less its margins")
eq(pn.view.hub.x0, Panel.HUB.padX, "and the page starts at the margin")
eq(pn.view.foot and pn.view.foot.h, 0, "a quest you can take: no foot (Abandon, Share, Track are for a quest held)")
ok(not shown(pn.foot.frame), "the foot bar hidden")
eq(Sheet.folded.graph, true, "\"Needs and opens\" folded the first time a page is shown beside the map")
-- the hub's ink, and the parchment ink back in Skin.C after the paint
do
  local title, para = nil, nil
  local paraText = nil
  for _, b in ipairs(pn.view.box) do if b.kind == "para" and type(b.text) == "string" and b.text ~= "" then paraText = b.text break end end
  for i = 1, HB.painter.n.fs do
    local fs = HB.painter.fs[i]
    local tx = tostring(fs.text or "")
    if not title and pn.view.box[1] and tx == pn.view.box[1].text then title = fs end
    if not para and paraText and tx == paraText then para = fs end
  end
  ok(title and same(colours[title], K.C.hubGold), "the title in the hub's gold (" .. tostring(title and title.text) .. ")")
  ok(para and same(colours[para], K.C.hubText), "the page's text in the hub's text colour")
  local kept, which = inkKept()
  ok(kept, "Skin.C as loaded after the paint (" .. tostring(which) .. ")")
  ok(K.C.inkWarn == nil and K.C.inkOk == nil and K.C.inkBad == nil, "names Skin.C does not have are not added")
  ok(hubPaints > 0 and #cWrites == 0, "Skin.C never written during " .. hubPaints .. " paints of the hub's page ("
    .. table.concat(cWrites, ", ") .. ")")
  ok(HB.painter.C ~= nil and HB.painter.C.ink == K.C.hubText and HB.painter.C.paper == K.C.paper and pn.painter.C == nil,
    "the hub's painter reads its own palette (the hub's colours, the rest Skin.C's); the old one reads Skin.C")
end

-- ============================================================ "< Your quests": the cards again, at the same place
do
  local v = cardsView()
  local hist1 = #(Wiki.history())
  press(HB.back)
  frames(0.05)
  ok(st.open ~= true and W.sideHolds() == "side", "\"< Your quests\" closes the quest: the cards again")
  eq(#(Wiki.history()), hist1, "... and moves no history")
  -- the cards scrolled, a quest opened and closed: the list where it was
  local tw = KoboldsCandleDB.settings.candleWin       -- a short window, so the cards' list can scroll
  -- (2026-12-14) even the least window's side column now holds this log's cards whole (the map's column is cut to
  -- its picture and the top bar is slimmer, so the side is wider and taller; the cards are denser): the cards' slot
  -- is laid out no taller than 220 for this block, through its own layout, so there is something to scroll
  local sideDef = H.slots().side
  local realLayout = sideDef.layout
  sideDef.layout = function(fr, lw, lh) return realLayout(fr, lw, math.min(lh, 220)) end
  tw.w, tw.h = 940, 560
  W.applyPlace()
  W.paint()
  frames(0.05)
  v = cardsView()
  v:ScrollTo(60)
  local off = v.off
  ok(off > 0, "the cards scrolled down first (" .. tostring(off) .. " of " .. tostring(v.total) .. ")")
  local c = v.items and nil
  for _, it in ipairs(v.items or {}) do if it.kind == "card" then c = c or it end end
  local wdg
  for _, pool in pairs(v.pools or {}) do for _, x in ipairs(pool) do if x.item == c then wdg = x end end end
  ok(wdg and wdg.nameB, "a card's name to press (" .. tostring(c and c.card.name) .. ")")
  press(wdg and wdg.nameB)
  frames(0.05)
  ok(st.open == true and st.sel == (c and c.card.quest) and W.sideHolds() == "panel", "a card's name: its quest beside the map")
  press(HB.back)
  frames(0.05)
  eq(cardsView().off, off, "back to the cards at the same scroll place (" .. tostring(off) .. ")")
  sideDef.layout = realLayout
  tw.w, tw.h = 1200, 740
  W.applyPlace()
  W.paint()
  frames(0.05)
end

-- ============================================================ a held quest: the foot, its buttons, More details, scrolling
st:openQuest(840)
frames(0.05)
do
  local hv = pn.view.hub
  ok(hv.foot > 0 and shown(pn.foot.frame), "a quest held: Abandon, Share and Track at the foot (" .. tostring(hv.foot) .. " high)")
  local pts = pn.foot.frame.points or {}
  ok(#pts == 2 and pts[1][1] == "BOTTOMLEFT" and pts[1][2] == pn.boxHost and pts[1][4] == hv.x0
    and pts[2][1] == "BOTTOMRIGHT" and pts[2][4] == -(hv.colW - hv.x0 - hv.readW), "the foot spans the reading width")
  eq(#acts, 0, "opening, closing and painting did nothing to a quest")
  for _, k in ipairs({ "track", "share", "abandon" }) do
    acts = {}
    local b = pn.foot.btn[k]
    press(b)
    ok(#acts == 1 and acts[1] == k .. " 840", k .. ": its own button on the page beside the map reaches the game once (" .. table.concat(acts, ", ") .. ")")
  end
  acts = {}
  frames(0.05)
  -- More details
  press(HB.more)
  frames(0.05)
  ok(st:isMore() and pn.view.hub.more == "Fewer details", "\"More details\" shows more; its chip reads \"Fewer details\"")
  -- the wheel over the page scrolls it inside the column, never past its end
  local max0 = pn.view.boxMax
  ok(max0 and max0 > 0, "with more details the page is taller than the column (" .. tostring(pn.view.hub.total) .. " in " .. tostring(pn.view.hub.sheetH) .. ")")
  HB.sheet.scripts.OnMouseWheel(HB.sheet, -1)
  frames(0.02)
  eq(st.boxOff, math.min(Panel.HUB.wheel, max0), "a wheel notch scrolls the page one step")
  local p = HB.content.point
  ok(p and p[1] == "TOPLEFT" and p[2] == HB.sheet and p[4] == pn.view.hub.x0 and p[5] == -(Panel.HUB.padTop - st.boxOff),
    "the page moved up inside the column (" .. tostring(p and p[5]) .. ")")
  for _ = 1, 80 do HB.sheet.scripts.OnMouseWheel(HB.sheet, -1) end
  frames(0.02)
  eq(st.boxOff, pn.view.boxMax, "never past the page's end")
  ok(shown(HB.thumb), "a scroll thumb shows")
  press(HB.more)
  frames(0.05)
  ok(not st:isMore() and pn.view.hub.more == "More details", "pressed again: fewer details")
  eq(#acts, 0, "More details and scrolling did nothing to a quest")
end

-- ============================================================ a map mark, a picked monster cleared, the wide column
do
  st:back()
  frames(0.05)
  local idx, id
  for i, mk in ipairs(W.view.markers or {}) do
    if type(mk.ids) == "table" and #mk.ids == 1 then idx, id = i, mk.ids[1] break end
  end
  ok(idx ~= nil, "a mark on the map with one quest (" .. tostring(id) .. ")")
  W.filterMarker(idx)
  frames(0.05)
  ok(st.open == true and st.sel == id and W.sideHolds() == "panel" and pn.view.hub ~= nil,
    "a quest mark on the map opens its quest beside the map, in the hub's look")
  st:filterMarker(nil)
  frames(0.05)
  H.select({ kind = "creature", id = 3098, name = "Mottled Boar", key = "creature:3098" })
  frames(0.05)
  st:openQuest(840)
  frames(0.05)
  ok(H.selected() == nil and W.sideHolds() == "panel", "opening a quest clears a picked monster")
end
do
  local t2 = KoboldsCandleDB.settings.candleWin
  t2.w, t2.h = 1900, 1000
  W.applyPlace()
  W.paint()
  frames(0.05)
  local hv = pn.view.hub
  local sw = W.view.hubRects.side.w
  eq(hv.colW, sw, "at 1900 the page follows the side rectangle (" .. sw .. ")")
  eq(hv.readW, math.min(sw - 2 * Panel.HUB.padX, Panel.HUB.read), "the reading width (" .. hv.readW .. ")")
  t2.w, t2.h = 3400, 1300
  W.applyPlace()
  W.paint()
  frames(0.05)
  hv = pn.view.hub
  sw = W.view.hubRects.side.w
  ok(sw > 1000 and hv.readW == Panel.HUB.read and hv.x0 == Panel.HUB.padX,
    "at 3400 the column is " .. sw .. " wide and the page stays " .. hv.readW .. " wide, from the left margin (" .. hv.x0 .. ")")
  local bp = K.state[HB.back].fs.point
  local mp = K.state[HB.more].fs.point
  ok(bp and bp[1] == "TOPLEFT" and bp[2] == pn.boxHost and mp and mp[1] == "TOPRIGHT" and mp[2] == pn.boxHost,
    "the two chips of the top line are anchored to the column's two edges, never to an estimated width")
  t2.w, t2.h = 1200, 740
  W.applyPlace()
  W.paint()
  frames(0.05)
end

-- ============================================================ blocks of other files: their own ink, on paper; a raise
do
  local seen, card, probe = nil, nil, nil
  Sheet.folded.s15probe = nil
  Sheet.block("s15probe", { order = 55, title = "Probe", paint = function(parent)
    seen = K.C.ink
    probe = parent
    return 20
  end })
  st:emit(NS.State.scopes("box"))
  frames(0.05)
  for tx, c in pairs(fills) do if tx.parent == probe and c == Panel.HUB_CARD then card = tx end end
  ok(seen == INK.ink, "a block of another file paints in the parchment ink it was made for")
  ok(card and fills[card] == Panel.HUB_CARD and card.shown ~= false, "... on a card of a dimmed paper")
  ok((inkKept()) and #cWrites == 0, "Skin.C untouched by the page")
  Sheet.block("s15probe", nil)
  local boom = function() error("s15 boom") end
  Sheet.block("s15boom", { order = 55, title = "Boom", paint = boom })
  st:emit(NS.State.scopes("box"))
  frames(0.05)
  ok((inkKept()) and Sheet.registry.s15boom and Sheet.registry.s15boom.paint == boom,
    "a block that raises: Skin.C and the block's own paint as they were")
  ok(pn.view.hub and pn.view.box and pn.view.box[1].kind == "title", "and the page is still drawn")
  Sheet.block("s15boom", nil)
  Sheet.blockErr.s15boom = nil
  local lines = caughtLines()
  ok(#lines >= 1 and tostring(lines[#lines]):find("s15 boom", 1, true), "the raise was kept and said once, as QuestSheet does")
  table.remove(lines)
  -- the hub painter's own paint raises half way (its 6th font string): Skin.C as loaded, every block's own paint,
  -- and the next paint draws the page
  local own = {}
  for name, spec in pairs(Sheet.registry) do own[name] = spec.paint end
  local n6, before = 0, #caughtLines()
  HB.painter.fsOf = function(self, ...)
    n6 = n6 + 1
    if n6 == 6 then error("s15 fsOf") end
    return getmetatable(self).__index.fsOf(self, ...)
  end
  st:emit(NS.State.scopes("box"))
  frames(0.05)
  HB.painter.fsOf = nil
  ok(n6 >= 6, "the hub painter's own paint raised half way (" .. n6 .. " font strings asked)")
  local kept, which = inkKept()
  ok(kept and #cWrites == 0, "after the raise Skin.C is as loaded (" .. tostring(which) .. ")")
  ok(K.C.inkWarn == nil and K.C.inkOk == nil and K.C.inkBad == nil, "after the raise no hub name is left in Skin.C")
  local same6 = true
  for name, spec in pairs(Sheet.registry) do if own[name] ~= spec.paint then same6 = false end end
  ok(same6, "after the raise every block's paint is its own")
  local said = caughtLines()
  for i = #said, before + 1, -1 do if tostring(said[i]):find("s15 fsOf", 1, true) then table.remove(said, i) end end
  st:emit(NS.State.scopes("box"))
  frames(0.05)
  local drew = false
  for i = 1, HB.painter.n.fs do if HB.painter.fs[i].text == pn.view.box[1].text then drew = true end end
  ok(drew and pn.view.hub ~= nil, "the next paint draws the page again (" .. tostring(pn.view.box[1].text) .. ")")
  -- the player unfolds "Needs and opens": it stays unfolded (folded only once a session)
  Sheet.folded.graph = nil
  st:back()
  frames(0.02)
  st:openQuest(840)
  frames(0.05)
  eq(Sheet.folded.graph, nil, "unfolded by the player, \"Needs and opens\" stays unfolded beside the map")
end

-- ============================================================ the hub switched off and on with the page open
do
  ok(st.open == true and pn.hubMode == true, "a quest open beside the map")
  Sheet.folded.graph = true                         -- the player folds "Needs and opens" beside the map
  client.slash("hub off")
  frames(0.1)
  ok(not W.hubShown() and pn.hubMode == false and pn.view.hub == nil, "hub off with the page open: the old look again")
  ok(shown(pn.backBtn) and shown(pn.moreBtn) and shown(pn.sheet) and not shown(HB.frame) and HB.ground.shown == false,
    "Back, More details and the parchment back; the hub's line and page hidden")
  local pts = pn.foot.frame.points or {}
  ok(#pts == 2 and pts[1][1] == "BOTTOMLEFT" and pts[1][4] == 9 and pts[1][5] == 9 and pts[2][1] == "BOTTOMRIGHT"
    and pts[2][4] == -9 and pts[2][5] == 9, "the foot back where the old box puts it")
  ok(pn.view.box and pn.view.box[1].kind == "title" and pn.view.open == 840, "the old box shows the same quest")
  eq(Sheet.folded.graph, nil, "the old window's \"Needs and opens\" as the player left it there: the hub's folds did not reach it")
  local folded0 = false
  for _, e in ipairs(pn.view.blocks or {}) do if e.name == "graph" and e.folded then folded0 = true end end
  ok(not folded0, "the old page draws it unfolded")
  local t1, p1 = oldColours()
  ok(same(t1, oldTitle) and same(p1, oldPara), "the old page's colours after the hub was used: the parchment ink as before")
  client.slash("hub on")
  frames(0.1)
  ok(W.hubShown() and pn.hubMode == true and pn.view.hub and not shown(pn.backBtn) and shown(HB.frame),
    "hub on again: the page beside the map in the hub's look")
  eq(Sheet.folded.graph, true, "beside the map \"Needs and opens\" folded again, as the player left it there")
end

-- ============================================================ the cards' track box and the bar agree
do
  NS.Game.track = realTrack
  local function cardTracked()
    local v = cardsView()
    for _, it in ipairs(v and v.items or {}) do
      if it.kind == "card" and it.card and it.card.quest == 840 then return v:tracked(it.card), true end
    end
    return nil, false
  end
  st:openQuest(840)
  frames(0.05)
  local on0 = pn.foot.st.track.on == true
  press(pn.foot.btn.track)
  frames(0.1)
  local on1 = pn.foot.st.track.on == true
  ok(on1 ~= on0 and pn.foot.st.track.label == (on1 and "Stop tracking" or "Track"),
    "Track pressed beside the map: the bar reads " .. tostring(pn.foot.st.track.label))
  press(HB.back)
  frames(0.1)
  local c1, found = cardTracked()
  ok(found and c1 == on1, "\"< Your quests\": the quest's card shows the same tracked state as the bar (" .. tostring(c1) .. ")")
  st:openQuest(840)
  frames(0.05)
  press(pn.foot.btn.track)
  frames(0.1)
  press(HB.back)
  frames(0.1)
  local c2 = cardTracked()
  ok(c2 == on0 and (pn.foot.st.track.on == true) == on0, "pressed again and back: the card and the bar agree once more (" .. tostring(c2) .. ")")
  NS.Game.track = function(id) acts[#acts + 1] = "track " .. tostring(id) return true end
  st:openQuest(840)
  frames(0.05)
end

-- ============================================================ Escape, and the window opened again
do
  ok(st.open == true, "a quest open beside the map")
  local how = W.escape("test")
  frames(0.05)
  ok(how == "window" and not winShown(), "Escape closes the window, as the window's order says (notes/hub-open-close.md)")
  client.slash("")
  frames(0.1)
  ok(winShown() and st.open ~= true and W.sideHolds() == "side", "opened again: fresh, the cards in the side column")
end

-- ============================================================ the source: no action, no click name, the hub-off guard
do
  local fh = assert(io.open(dir .. "/Panel.lua", "r"))
  local text = fh:read("*a")
  fh:close()
  local a = text:find("-- The quest's page beside the map (the one window, slice S15", 1, true)
  local b = text:find("function P:lightRows()", 1, true)
  local part = a and b and text:sub(a, b - 1) or ""
  ok(#part > 1000, "the hub's part of Panel.lua found (" .. #part .. " bytes)")
  ok(not part:find("NS%.Game") and not part:find("Game%."), "it names no game action")
  ok(not part:find("[%.:]click%(") and not part:find("rowClick%("), "it calls no click by name (noauto rule 6)")
  local hooks = 0
  for _ in text:gmatch("if self%.hubMode then return self:hub%a+%(") do hooks = hooks + 1 end
  eq(hooks, 2, "the old box reaches the hub's code only behind self.hubMode (paintBox, scrollSheet)")
end

eq(#caughtLines(), 0, "no error caught (" .. tostring(caughtLines()[1]) .. ")")
t.done("hubquest_mock")
