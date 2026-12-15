-- The wiki pages as a view of Candle's window (slice S07 of the one-window plan, ticket M1-066, 2026-12-13;
-- notes/hub-wiki-view.md), the whole addon in .toc order on the shared stand-in client. With the hub OFF: no "wiki"
-- view is registered and the Compendium's own frame opens as today. With the hub ON: a page opens in Candle's window
-- on the "wiki" view (registered late, with bar = false); the facade answers (Comp.open, Comp.shown, Comp.frame,
-- Comp.built.page, Comp.view with its crumbs, back and forward); a link clicked on a page shows the next page; the
-- tree's first line is "Map", it folds to its strip and Home has none; page, map ("Map" in the tree), Back returns to
-- the page at the same scroll place; closing the window, opening it fresh and showing another view add nothing to the
-- history; a page whose data fills in later repaints in the window (the page's own pump); an item's late arrival lays
-- the page out again; the old Compendium frame never shows; the hub off again: the old frame as before.
-- The seam `bar = false` of Win.addView is S01a's (being built beside this slice): until the two are merged this
-- test records what the view registered with and does not count chips (the real check is S11's).
--   luajit tests/lua/wikiview_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local demo = dofile(here .. "wiki_demo.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

client.install(client.defaultState())
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local Win, Wiki, Hub, Comp, WV = NS.Window, NS.Wiki, NS.Hub, NS.Compendium, NS.WikiView
demo.register(NS)

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function viewKeys()
  local keys = {}
  for _, v in ipairs(Win.views()) do keys[#keys + 1] = tostring(v.key) end
  return table.concat(keys, ",")
end
local function histLen() local h = Wiki.history() return #h end
local function winShown() local f = Win.frame() return f ~= nil and f:IsShown() == true end
local function oldShown() local f = rawget(_G, "KoboldsCompendiumWindow") return f ~= nil and f:IsShown() == true end

-- the stand-in for S01a's seam: what each view was registered with (the field is kept whether or not the real
-- Win.addView honours it yet)
local defs = {}
local realAdd = Win.addView
Win.addView = function(def)
  if type(def) == "table" and type(def.key) == "string" then defs[def.key] = { bar = def.bar, title = def.title } end
  return realAdd(def)
end

-- ============================================================ 1. the hub off: today's Compendium, no new view
local keysOff = viewKeys()
eq(Hub.on(), false, "the hub is off by default")
ok(not ("," .. keysOff .. ","):find(",wiki,", 1, true), "hub off: no \"wiki\" view is registered (" .. keysOff .. ")")
eq(WV.registered, false, "hub off: the wiki view is not registered")
eq(WV.STUB, nil, "WikiView.lua is filled (no STUB)")
ok(Comp.open("demo", 1), "hub off: Comp.open answers true")
ok(oldShown() and Comp.frame() == rawget(_G, "KoboldsCompendiumWindow"), "hub off: the Compendium's own frame opens")
ok(Comp.frame() ~= Win.frame(), "hub off: Comp.frame() is not Candle's window")
ok(Comp.built and Comp.built.page ~= nil and Comp.built.page ~= WV.page, "hub off: Comp.built.page is the old frame's page")
eq(Comp.view.page and Comp.view.page.title, "Scarlet Spellbinder", "hub off: Comp.view is the old frame's")
eq(viewKeys(), keysOff, "hub off: opening a page registers no view")
-- the old frame is left open: the hub going on must put it away (review of S00, S12)

-- ============================================================ 2. the hub on: the view registered late, once
-- (2026-12-14) the hub's window is larger when nobody resized it (Hub.defaultSize), and a page then fits without a
-- scroll bar: this test's window is the size it was written for, saved as a player's own resize would save it
do
  local st = type(NS.settings) == "function" and NS.settings() or nil
  if type(st) == "table" then
    st.candleWin = type(st.candleWin) == "table" and st.candleWin or {}
    st.candleWin.w, st.candleWin.h = 1200, 740
  end
end
ok(Hub.set(true) == true and Hub.on(), "the hub switched on")
eq(WV.registered, true, "Hub.set(true) registered the wiki view")
eq(WV.register(), true, "register() asked again answers true")
local n = 0
for _, v in ipairs(Win.views()) do if v.key == "wiki" then n = n + 1 end end
eq(n, 1, "the window lists the wiki view once")
ok(defs.wiki and defs.wiki.bar == false, "the view is registered with bar = false (S01a's seam: no chip in the old bar)")
eq(defs.wiki and defs.wiki.title, "Compendium", "its title")

-- ============================================================ 3. a page opens in Candle's window
Wiki.reset()
local went = Comp.open("demo", 1)
eq(went, true, "hub on: Comp.open answers true")
ok(winShown(), "Candle's window is shown")
eq(Win.currentView().key, "wiki", "on the wiki view")
ok(not oldShown(), "the old Compendium frame is not shown (it was open when the hub went on: it stepped aside)")
eq(Comp.shown(), true, "Comp.shown(): the window shows a page")
ok(Comp.frame() ~= nil and Comp.frame() == Win.frame(), "Comp.frame() is Candle's window")
ok(WV.page ~= nil and Comp.built.page == WV.page, "Comp.built.page is the wiki view's page")
eq(Comp.view.page and Comp.view.page.title, "Scarlet Spellbinder", "Comp.view.page: the page drawn in the window")
eq(table.concat(Comp.view.crumbs or {}, " > "), "NPCs and monsters > Monsters > Scarlet Spellbinder", "Comp.view.crumbs")
eq(Comp.view.back, false, "Comp.view.back: nothing behind the first page")
eq(Hub.where(), "page", "Hub.where() says page")
-- the page's frame lies inside Candle's window, and the view's frame is shown (the stand-in has no IsVisible, and
-- its frames start hidden where the game's start shown: only the frames the code shows are counted)
local function inside(f, top)
  local guard = 0
  while f and guard < 50 do
    if f == top then return true end
    f, guard = f.parent, guard + 1
  end
  return false
end
ok(inside(WV.built.page.frame, Win.frame()), "the page's frame lies inside Candle's window")
ok(WV.built.frame:IsShown() and inside(WV.built.frame, Win.frame()), "the view's frame is shown in the window")

-- the tree: 200 wide, "Map" its first line, the page's own line current
local tv = Comp.view.tree or {}
eq(tv[1] and tv[1].title, "Map", "the tree's first line is Map")
local curLine
for _, r in ipairs(tv) do if r.cur then curLine = r end end
eq(curLine and curLine.title, "Scarlet Spellbinder", "the page's own line is the current one")
ok(WV.built.tree:IsShown() and not WV.built.strip:IsShown(), "the tree is shown, the strip hidden")
eq(WV.built.tree.width, WV.SIZE.tree, "the tree is 200 wide")
local fullW = WV.page.w
-- the tree folds to its strip: the page takes the width
Wiki.setTreeShut(true)
ok(Comp.view.shut == true and not WV.built.tree:IsShown() and WV.built.strip:IsShown(), "folded: the strip shows, the tree hides")
eq(WV.built.strip.width, WV.SIZE.shut, "the strip is 26 wide")
eq(WV.page.w, fullW + WV.SIZE.tree - WV.SIZE.shut, "folded: the page is 174 wider")
WV.built.strip:Click()
ok(Comp.view.shut == false and WV.built.tree:IsShown(), "a click on the strip opens the tree again")
eq(WV.page.w, fullW, "and the page is as wide as before")

-- ============================================================ 4. a link on the page (Wiki.open alone) shows the next page
local linkBtn, want
for _, lr in ipairs(Comp.view.page.linkRows or {}) do
  if lr.button and not linkBtn then linkBtn = lr.button end
end
ok(linkBtn ~= nil, "the page has a link")
local before = histLen()
if linkBtn then linkBtn:Click() end
local cur = Wiki.current()
ok(cur and cur.kind ~= "demo", "a click on the link moves the history (" .. tostring(cur and cur.kind) .. ")")
eq(histLen(), before + 1, "one entry pushed")
eq(Win.currentView().key, "wiki", "the window stays on the wiki view")
ok(Comp.view.page and Comp.view.page.title ~= "Scarlet Spellbinder", "the next page is drawn (" .. tostring(Comp.view.page and Comp.view.page.title) .. ")")
eq(Comp.view.back, true, "back is lit")
ok(Hub.back(), "Hub.back()")
eq(Wiki.current().kind, "demo", "Back: the first page again")
eq(Comp.view.page.title, "Scarlet Spellbinder", "and it is drawn")
eq(Comp.view.forward, true, "forward is lit")
-- the item page (a second demo page) through Comp.open
eq(Comp.open("demo", 2), true, "Comp.open of another page")
eq(Comp.view.page.title, "Alterac Swiss", "the item page is drawn in the window")
Hub.back()

-- ============================================================ 5. page, map, Back: the same page at the same scroll place
local pg = WV.page
pg:Scroll(180)
local scrolled = pg.scroll
ok(scrolled > 0, "the page scrolled (" .. tostring(scrolled) .. ")")
before = histLen()
local mapLine
for i, r in ipairs(Comp.view.tree or {}) do if r.action == "map" then mapLine = WV.built.rows[i] end end
ok(mapLine ~= nil, "the tree's Map line has a button")
if mapLine then mapLine.b:Click() end
eq(Win.currentView().key, "zone", "the tree's Map line: the window shows the map")
eq(Wiki.current().kind, "hub", "the map is an entry of the history")
local hl, hp = Wiki.history()
ok(hp >= 2 and hl[hp - 1].kind == "demo" and hl[hp - 1].id == 1, "the page is the entry just before the map's")
eq(Hub.where(), "hub", "Hub.where() says hub")
eq(Comp.shown(), false, "Comp.shown() is false on the map")
ok(not WV.built.frame:IsShown(), "the wiki view's frame is hidden under the map")
ok(not oldShown(), "the old frame did not open on the map's news (no empty \"Map\" page over the map)")
eq(Comp.view.page.title, "Scarlet Spellbinder", "the page left is not redrawn as the map's placeholder")
ok(Hub.back(), "Back from the map")
eq(Win.currentView().key, "wiki", "Back: the window shows the page again")
eq(Wiki.current().kind, "demo", "the history's current entry is the page")
eq(WV.page.scroll, scrolled, "at the same scroll place")
eq(Comp.view.page.title, "Scarlet Spellbinder", "the same page")

-- "Show on map" from a page: the window at the place, then Back
local zone = Win.state.zone
local okShow = Hub.showOnMap({ zone = zone, label = "here" })
eq(okShow, true, "Hub.showOnMap from a page")
eq(Win.currentView().key, "zone", "the map shows")
Hub.back()
eq(Win.currentView().key, "wiki", "Back returns to the page")
eq(WV.page.scroll, scrolled, "still at the same scroll place")

-- ============================================================ 6. nothing pushed by closing, opening fresh, another view
before = histLen()
local curBefore = Wiki.current()
Win.toggle(false)
ok(not winShown(), "the window closes")
eq(histLen(), before, "closing the window pushes nothing")
eq(WV.view.shown, false, "the view knows it is hidden")
Win.toggle()
ok(winShown(), "the window opens fresh")
eq(histLen(), before, "opening it pushes nothing")
Win.showView("all")
eq(Win.currentView().key, "all", "another view")
eq(histLen(), before, "showing another view pushes nothing")
eq(Comp.shown(), false, "Comp.shown() is false on another view")
-- the Compendium button (Comp.toggle(true)): the page left, not Home
eq(Comp.toggle(true), true, "Comp.toggle(true) shows a page")
local c2 = Wiki.current()
ok(c2.kind == curBefore.kind and c2.id == curBefore.id, "on the page the player left (" .. tostring(c2.kind) .. " " .. tostring(c2.id) .. ")")
eq(Win.currentView().key, "wiki", "the wiki view")
-- Comp.toggle(false) closes the window while it shows a page
local beforeClose = histLen()
eq(Comp.toggle(false), false, "Comp.toggle(false)")
ok(not winShown(), "the window closed")
eq(histLen(), beforeClose, "closing pushed nothing")

-- ============================================================ 7. Home has no tree
eq(Comp.open("home"), true, "Comp.open(\"home\")")
eq(Win.currentView().key, "wiki", "Home in the window")
ok(Comp.view.noTree == true and not WV.built.tree:IsShown() and not WV.built.strip:IsShown(), "Home: no tree, no strip")
local homeW = WV.page.w
Comp.open("demo", 1)
ok(WV.built.tree:IsShown(), "a page again: the tree is back")
eq(WV.page.w, homeW - WV.SIZE.tree, "and the page is 200 narrower than Home")

-- ============================================================ 8. a page that fills in later repaints in the window
local slow = { left = 3 }
Wiki.register("slowView", { section = "creatures", build = function()
  Wiki.wait({ step = function() slow.left = slow.left - 1 return slow.left > 0 end,
              done = function() return slow.left <= 0 end })
  return { title = "Slow page", lead = slow.left > 0 and ("Still reading (" .. slow.left .. " left).") or "All read." }
end })
eq(Comp.open("slowView"), true, "a slow page opens")
ok(tostring(Comp.view.page.lead):find("Still reading", 1, true) ~= nil, "it starts with its waiting line")
client.run(1.5)
eq(Comp.view.page.lead, "All read.", "the page's own pump filled it in, in the window")
-- an item's data arriving late: the page laid out again a moment later
Comp.open("demo", 2)
local v1 = WV.page.view
Comp.itemArrived()
client.run(0.5)
ok(WV.page.view ~= v1, "an item arrived: the page was laid out again")

-- ============================================================ 9. the hub off again: the old frame, as today
ok(Hub.set(false) == false and not Hub.on(), "the hub switched off")
Win.toggle(false)
Wiki.reset()
ok(Comp.open("demo", 1), "hub off: Comp.open")
ok(oldShown() and Comp.frame() ~= Win.frame(), "hub off: the Compendium's own frame again")
ok(Comp.built.page ~= WV.page, "hub off: Comp.built is the old frame's")
Comp.toggle(false)
ok(not oldShown(), "hub off: Comp.toggle(false) closes it")
-- the window's old bar, with the view registered and the hub off again: no chip for it (S01a's seam, when merged)
local seam
for _, v in ipairs(Win.views()) do if v.key == "wiki" then seam = v.bar end end
if seam ~= nil then
  eq(seam, false, "the window keeps the view's bar = false (S01a's seam)")
  Win.toggle(true)
  Win.paint()
  local chips = table.concat(Win.view.bar and Win.view.bar.views or {}, ",")
  ok(not ("," .. chips .. ","):find(",wiki,", 1, true), "hub off after it was on: the old bar has no chip for the wiki view (" .. chips .. ")")
  Win.toggle(false)
else
  io.write("note: Win.addView keeps no bar field yet (S01a's seam not merged): the chip check is S11's\n")
end

-- ============================================================ 10. the switch both ways (review of S07, MF1, MF2, SF1, SF2, SF4)
local oldFrame = rawget(_G, "KoboldsCompendiumWindow")
-- on, the old frame open, the window closed: the old frame is put away by the switch itself
Win.toggle(false)
Wiki.reset()
Comp.open("demo", 1)
ok(oldShown(), "hub off: the old frame is open")
Hub.set(true)
ok(not oldShown(), "Hub.set(true): the old frame is hidden at once (window closed)")
ok(not winShown(), "Hub.set(true) opens no window")
-- on, the old frame open, the window open on the map
Hub.set(false)
Comp.open("demo", 1)
Win.toggle(true)
Win.showView("zone")
ok(oldShown() and winShown(), "hub off: the old frame and the window both open")
Hub.set(true)
ok(not oldShown(), "Hub.set(true): the old frame is hidden at once (window open)")
ok(winShown() and Win.currentView().key == "zone", "the window stays open on its map")
-- the old frame's Escape with the hub on never acts (it would close Candle's window)
Comp.open("demo", 1)
ok(winShown() and Win.currentView().key == "wiki", "a page in the window")
eq(Comp.onKey(oldFrame, "ESCAPE"), false, "the old frame's Escape with the hub on: passed on")
ok(winShown() and Win.currentView().key == "wiki", "the window still shows the page")
eq(Comp.keys(), false, "the old frame takes no keyboard with the hub on")
-- off with a page showing: the window goes to its map and stays open
Hub.set(false)
ok(winShown(), "Hub.set(false) on a page: the window stays open")
eq(Win.currentView().key, "zone", "Hub.set(false) on a page: the window shows its map")
Comp.open("demo", 2)
ok(oldShown() and Win.currentView().key ~= "wiki", "hub off: a page opens in the old frame, none beside it in the window")
Comp.toggle(false)
-- off with the map showing: nothing moves
Hub.set(true)
Win.showView("zone")
Hub.set(false)
ok(winShown() and Win.currentView().key == "zone", "Hub.set(false) on the map: the window stays on its map")
-- off with a page showing and the window closed: it stays closed, and opens on no wiki view
Hub.set(true)
Comp.open("demo", 1)
Win.toggle(false)
Hub.set(false)
ok(not winShown(), "Hub.set(false) with the window closed: it stays closed")
Win.toggle(true)
ok(winShown() and Win.currentView().key ~= "wiki", "opened again: not on the wiki view (" .. tostring(Win.currentView().key) .. ")")
-- off with the map showing and the window closed
Hub.set(true)
Win.showView("zone")
Win.toggle(false)
Hub.set(false)
ok(not winShown(), "Hub.set(false), window closed on the map: it stays closed")

-- the ways in with the hub on: /candle wiki, a search result, the Compendium chip, a shelf row
Hub.set(true)
Win.toggle(false)
local NSChat = NS.Chat
if type(NSChat) == "table" and type(NSChat.wiki) == "function" then
  NSChat.wiki("")
  ok(winShown() and Win.currentView().key == "wiki" and not oldShown(), "/candle wiki: a page in the window, no old frame")
end
Win.showView("search")
Wiki.open("demo", 2)
ok(Win.currentView().key == "wiki" and Comp.view.page.title == "Alterac Swiss" and not oldShown(), "a search result: the page in the window")
Win.showView("all")
eq(Comp.toggle(true), true, "the Compendium chip (Comp.toggle(true)) with the hub on")
ok(Win.currentView().key == "wiki" and not oldShown(), "the chip: the page in the window")
Win.showView("zone")
Hub.go("demo", 1)
ok(Win.currentView().key == "wiki" and Comp.view.page.title == "Scarlet Spellbinder" and not oldShown(), "a shelf row (Hub.go): the page in the window")
-- the paints a link click costs
local p0, d0 = WV.log.paints, WV.log.drawn
local lb
for _, lr in ipairs(Comp.view.page.linkRows or {}) do if lr.button and not lb then lb = lr.button end end
if lb then lb:Click() end
local spent = WV.log.paints - p0
eq(WV.log.drawn - d0, 1, "a link click draws the page once")
ok(spent >= 1 and spent <= 3, "a link click paints the view at most three times: its news, the window's paints (" .. spent .. ")")
Hub.back()
-- an item arriving while the view is hidden: laid out at the next show
Comp.open("demo", 2)
Win.showView("all")
local late0 = WV.log.late
Comp.itemArrived()
eq(WV.log.late, late0, "an item arriving with the view hidden: nothing now")
Comp.toggle(true)
eq(WV.log.late, late0 + 1, "the next show laid the page out once")
Comp.toggle(true)
eq(WV.log.late, late0 + 1, "and only once")

-- the window refusing the view (SF1): the Compendium keeps the old frame
Win.toggle(false)
local realReg, realFlag = WV.register, WV.registered
WV.registered = false
WV.register = function() return false end
eq(Comp.hubOn(), false, "the view refused: the Compendium does not count the hub as on")
Comp.open("demo", 1)
ok(oldShown(), "the view refused: a page opens in the old frame")
Comp.toggle(false)
WV.register, WV.registered = realReg, realFlag
eq(Comp.hubOn(), true, "the view registered: the hub counts again")
Hub.set(false)
Win.toggle(false)

client.run(0.5)
local errs = caughtLines()
ok(#errs == 0, "NS.caught recorded nothing (" .. #errs .. ": " .. tostring(errs[1]) .. ")")
t.done("wikiview_mock")
