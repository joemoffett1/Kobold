-- Wave C end to end (written at the merge, 2026-11-21): the whole addon loaded in .toc order on the shared stand-in
-- client, with NO stand-in of any wave C contract. The real pieces must meet: the three views (All quests, Search,
-- At my level) registered with the real shell and each shown and painted; a search text shows the Search view and
-- clearing it returns; a row click in All quests and in Search opens the quest box beside the view; the "Needs and
-- opens" block on a real quest page; the filter bar in the list's head and in the table, a chip's menu through the
-- real popup, closed by popupClose; the settings panel through the real popup, its Row size row showing and setting
-- Panel.rowSize(), the level-up row there (Alerts.set); "Hide this quest" on the quest page takes the quest out of
-- the list; and NS.caught recorded nothing during all of it.
--   luajit tests/lua/wavec_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
_G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W = NS.Window
local st = W.state

-- every error a click or a paint caught (NS.caught saves them under collect.said["(errors)"])
local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function press(b, button)
  local fn = type(b) == "table" and b.GetScript and b:GetScript("OnClick")
  if type(fn) ~= "function" then return false end
  fn(b, button or "LeftButton")
  return true
end
local function rowsOf(items) local o = {} for _, it in ipairs(items or {}) do if it.kind == "row" then o[#o + 1] = it.row end end return o end

-- ============================================================ 1. the views are registered with the real shell
ok(type(W.registerView) == "function" and getmetatable(W.view) and getmetatable(W.view).__call ~= nil,
  "the shell's real host: NS.Window.registerView and a callable NS.Window.view")
eq(NS.TableView.registered, true, "All quests registered with the real shell")
eq(NS.SearchView.registered, true, "Search registered with the real shell")
eq(NS.LevelView.registered, true, "At my level registered with the real shell")
local keys = {}
for _, v in ipairs(W.views()) do keys[#keys + 1] = v.key end
eq(table.concat(keys, ","), "zone,all,level,search", "the views in order: the zone first, then All quests, At my level, Search")
eq(W.searchViewKey(), "search", "the Search view is the one a typed search shows")

W.toggle(true)
ok(W.frame():IsShown() == true, "the window opens")
local b = W.built()
eq(table.concat(W.view.bar.views, ","), "zone,all,level", "the bar has Zone, All quests, At my level (Search only while searching)")
eq(W.view.bar.settings, true, "the bar has the settings button (NS.Settings.open is real)")

-- ============================================================ 2. each view shown and painted
for _, key in ipairs({ "all", "level", "search" }) do
  eq(W.showView(key), true, "showView(" .. key .. ")")
  W.paint()
  client.run(0.5)
  eq(W.currentView().key, key, key .. ": the current view")
  ok(W.view.host and W.view.host.view == key and W.view.host.frame == true and W.view.host.err == nil,
    key .. ": the host holds its frame, no error (" .. tostring(W.view.host and W.view.host.err) .. ")")
  ok(b.mapArea.shown == false, key .. ": the map is hidden under it")
  local info
  for _, v in ipairs(W.views()) do if v.key == key then info = v end end
  ok(info and info.built == true and info.err == nil, key .. ": built, no error (" .. tostring(info and info.err) .. ")")
end
-- At my level counts while shown; after a few seconds of frames it is whole and draws zone rows
client.run(8)
W.showView("level")
client.run(8)
ok(NS.LevelView.walk.done == true, "At my level: the walk finished while shown")
local zoneRows = 0
for _, it in ipairs(NS.LevelView.view.items or {}) do if it.kind == "zone" then zoneRows = zoneRows + 1 end end
ok(zoneRows > 0, "At my level: zone rows drawn (" .. zoneRows .. ")")
W.showView("zone")
ok(b.mapArea.shown == true, "back to the zone view: the map shows")

-- ============================================================ 3. All quests: the table, its filter bar, a row's click
W.showView("all")
local TV = NS.TableView
local tv = TV.last
ok(type(tv) == "table" and tv.shown == true, "All quests: the table instance is shown")
tv:finish()
ok(#(tv.view.rows or {}) > 10, "All quests: rows drawn (" .. #(tv.view.rows or {}) .. ")")
ok(type(tv.filters) == "table" and type(tv.filters.frame) == "table", "All quests: the real filter bar (Filters.create) in the table")
ok(tv.view.note == nil, "All quests: no 'filters not loaded' note")
-- the bar's chips: the default six, the rest of Query's filters behind "More filters" (in Query.filters() order)
eq(table.concat(tv.filters.keys(), ","), "level,zone,state,labels,chain,side", "All quests: the bar's chips are the default six")
do
  local want = {}
  local base = { level = true, zone = true, state = true, labels = true, chain = true, side = true }
  for _, d in ipairs(NS.Query.filters()) do if not base[d.key] then want[#want + 1] = d.key end end
  ok(#want > 0 and type(tv.filters.moreKeys) == "function", "All quests: Query has filters beyond the six")
  eq(table.concat(tv.filters.moreKeys and tv.filters.moreKeys() or {}, ","), table.concat(want, ","),
    "All quests: every other filter is behind More filters, in Query's order")
  ok(type(tv.filters.moreChip) == "function" and tv.filters.moreChip() ~= nil, "All quests: the More filters chip is drawn")
  -- a saved filter on a "more" key (the table hands the bar its saved spec) shows that chip by itself
  local before = tv.filters.spec()
  tv.filters.set({ filters = { unseen = true } })
  ok(table.concat(tv.filters.keys(), ","):find("unseen", 1, true) ~= nil, "All quests: a spec setting a More filter shows its chip")
  tv.filters.set(before)
end
-- a chip's menu through the real popup, closed by popupClose
local fb = tv.filters
local chip = fb.chip and fb.chip("state")
ok(chip and press(chip.b), "the table's State chip has its OnClick")
eq(fb.menuKey(), "state", "the State menu is open")
local pf, kind = W.popupShown()
ok(pf ~= nil and kind == "view", "it is the window's popup (" .. tostring(kind) .. ")")
ok(b.catcher:IsShown() == true, "the catcher is shown under it")
W.popupClose()
eq(fb.menuKey(), nil, "popupClose closes the menu (its onClose ran)")
ok(W.popupShown() == nil and b.catcher:IsShown() ~= true, "no popup, the catcher hidden")
-- a row's click: the quest box beside the view
local row = tv.rowPool[2]
local rid = tv.view.rows[2] and tv.view.rows[2].id
ok(row and rid and press(row.b), "a table row has its OnClick")
ok(st.open == true and st.sel == rid, "the row's quest is open (" .. tostring(st.sel) .. ", wanted " .. tostring(rid) .. ")")
ok(st.view == "all" and W.view.host.column == true and b.side.shown == true, "beside All quests: the view stays, the quest column shows")
W.back()
ok(st.open == false and st.view == "all", "Back: All quests over the whole body again")

-- ============================================================ 4. Search: typing shows it, clearing returns
W.setFind("scarlet")
eq(st.view, "search", "a search text shows the Search view")
ok(table.concat(W.view.bar.views, ","):find("search", 1, true) ~= nil, "the bar has the Search chip while searching")
client.run(10)
W.paint()
client.run(1)
local SV = NS.SearchView
local qRow
for _, r in ipairs(SV.frames and SV.frames.rows or {}) do if r.line and r.line.kind == "quest" and r.b.shown ~= false then qRow = r break end end
ok(qRow ~= nil, "Search: a quest line drawn for \"scarlet\"")
-- the case the 2026-12-13 regression hid behind: the Compendium's quest page kind IS registered here, and a quest
-- line must still open beside Search (a view of Candle's own), never that page
ok(NS.Wiki and NS.Wiki.registered and NS.Wiki.registered("quest") and true or false, "the Compendium's quest page is registered (the click below must not use it)")
if qRow then
  local qid = qRow.line.quest
  ok(press(qRow.b), "the quest line has its OnClick")
  ok(st.open == true and st.sel == qid, "the line's quest is open (" .. tostring(st.sel) .. ", wanted " .. tostring(qid) .. ")")
  ok(st.view == "search" and W.view.host.column == true, "beside Search: the view stays, the quest column shows")
  W.back()
end
W.setFind("")
eq(st.view, "all", "the search cleared: back to the view before (All quests)")
W.showView("zone")

-- ============================================================ 5. the list's filter bar; the quest page's graph block
local P = W.panel()
ok(type(P.filters) == "table" and (P.view.head.bar or 0) > 0, "the list's head holds the real filter bar (" .. tostring(P.view.head.bar) .. ")")
local lchip = P.filters.chip and P.filters.chip("state")
ok(lchip and press(lchip.b) and P.filters.menuKey() == "state", "the list's State chip opens its menu")
ok(W.popupShown() ~= nil, "through the real popup")
W.popupClose()
eq(P.filters.menuKey(), nil, "popupClose closes it")

local names = {}
for _, bl in ipairs(NS.QuestSheet.blockList()) do names[#names + 1] = bl.name .. ":" .. bl.order end
ok(table.concat(names, ","):find("graph:45", 1, true) ~= nil, "GraphBox's block is registered with order 45 (" .. table.concat(names, ",") .. ")")
eq(NS.GraphBox.registered, true, "GraphBox says it is on the quest page")
W.open(840)          -- Conscript of the Horde: in the log, with quests before and after it
local v = P.view
local gb
for _, x in ipairs(v.blocks or {}) do if x.name == "graph" then gb = x end end
ok(gb ~= nil and not gb.error, "the graph block is on the real quest page (" .. tostring(gb and gb.error) .. ")")
ok(gb and gb.h > NS.QuestSheet.EXT_HEAD, "and drew a picture under its head (" .. tostring(gb and gb.h) .. ")")
local seq = {}
for _, l in ipairs(v.layout or {}) do seq[#seq + 1] = l.kind == "block" and ("[" .. l.name .. "]") or tostring(l.text or l.kind) end
local sj = table.concat(seq, ",")
local gAt, cAt, tAt = sj:find("[graph]", 1, true), sj:find("Quest chain", 1, true), sj:find("Turn in", 1, true)
ok(gAt and (not tAt or tAt < gAt) and (not cAt or gAt < cAt), "the block lies after Turn in, before Quest chain (" .. sj .. ")")
W.back()

-- ============================================================ 6. the settings panel through the real popup
ok(press(b.setB), "the bar's settings button has its OnClick")
ok(NS.Settings.shown() == true, "it opens the settings panel")
local sp, skind = W.popupShown()
ok(sp == NS.Settings.frames().frame and skind == "view", "through the real popup")
eq(NS.Settings.view.popup, true, "the panel says it is the shell's popup")
local function rowOf(key)
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == key then return r end end end
end
local rr = rowOf("list.rows")
ok(rr and rr.shown == true, "the Row size row shows (Panel.rowSize / setRowSize are real)")
eq(rr and rr.value, NS.Panel.rowSize(), "it shows Panel.rowSize()")
ok(NS.Settings.change("list.rows", "roomy"), "Row size: roomy")
eq(NS.Panel.rowSize(), "roomy", "Panel.rowSize() follows")
ok(NS.Settings.change("list.rows", "normal") and NS.Panel.rowSize() == "normal", "and back to normal")
local lu = rowOf("list.levelup")
ok(lu and lu.shown == true, "the level-up row shows (Alerts.set is real)")
ok(NS.Settings.change("list.levelup", false) and NS.Alerts.on() == false, "off through Alerts.set: Alerts.on() reads false")
ok(NS.Settings.change("list.levelup", true) and NS.Alerts.on() == true, "and on again")
W.popupClose()
ok(NS.Settings.shown() ~= true, "popupClose closes the panel")
ok(W.frame():IsShown() == true, "the window stays")

-- ============================================================ 6b. a late close closes only its own popup
-- (popupClose(frame)): another popup current, the first owner closing "its" popup leaves the other open
W.showView("all")
local tvp = NS.TableView.last
local fbp = tvp.filters
-- the column picker, then a chip menu: the picker's late close leaves the menu
tvp:pickerShow(true)
ok(tvp.picker ~= nil and select(1, W.popupShown()) == tvp.picker, "the column picker is the popup")
ok(press(fbp.chip("state").b) and fbp.menuKey() == "state", "the State menu replaces it")
tvp:pickerShow(false)
eq(fbp.menuKey(), "state", "the picker's late close leaves the State menu open")
ok(W.popupShown() ~= nil, "and the window's popup is still up")
-- the State menu, then the settings panel: the menu's late close leaves the panel
ok(press(b.setB) and NS.Settings.shown() == true, "the settings panel replaces the menu")
fbp.close()
ok(NS.Settings.shown() == true and select(1, W.popupShown()) == NS.Settings.frames().frame, "the menu's late close leaves the settings panel")
-- the settings panel, then a chip menu: the panel's late close leaves the menu
ok(press(fbp.chip("state").b) and fbp.menuKey() == "state", "a chip menu replaces the settings panel")
NS.Settings.close()
eq(fbp.menuKey(), "state", "the panel's late close leaves the State menu open")
W.popupClose()
ok(W.popupShown() == nil and fbp.menuKey() == nil, "popupClose() with no frame still closes whatever is up")
W.showView("zone")

-- ============================================================ 7. Hide this quest takes it out of the list
local pick
for _, r in ipairs(rowsOf(W.view.items)) do if r.mark and r.mark.mark == "take" and not pick then pick = r.id end end
ok(pick ~= nil, "a quest you can take in the list (" .. tostring(pick) .. ")")
W.open(pick)
local hide
for _, c in ipairs((v.controls or {}).items or {}) do if c.key == "hide" then hide = c end end
ok(hide and press(hide.button), "Hide this quest has its OnClick")
W.back()
local still = false
for _, r in ipairs(rowsOf(W.view.items)) do if r.id == pick then still = true end end
ok(not still, "the hidden quest is no longer in the list")
W.open(pick)
for _, c in ipairs((v.controls or {}).items or {}) do if c.key == "hide" then hide = c end end
press(hide.button)          -- shown again: the mark taken off
W.back()
local back = false
for _, r in ipairs(rowsOf(W.view.items)) do if r.id == pick then back = true end end
ok(back, "Show this quest again: back in the list")

-- ============================================================ 8. nothing was caught
W.toggle(false)
client.run(1)
local errs = caughtLines()
ok(#errs == 0, "NS.caught recorded nothing (" .. #errs .. ": " .. tostring(errs[1]) .. ")")

t.done("wavec_mock")
