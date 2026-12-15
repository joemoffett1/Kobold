-- A monster beside the map (slice S25, ticket M1-076, 2026-12-14; notes/hub-side-page.md): HubSidePage.lua in the
-- whole addon on the shared stand-in client, the real data, the real window, the hub on. A Monsters row pressed shows
-- THAT monster small in the side column (another row, another monster); its blocks are the full creature page's own
-- model (the same reader); its slow data fills in by its own pump without moving the history and stops when hidden;
-- "Open full page", a drop row, a quest row, "Show on map", "show all N drops", "< back", the window closed, a zone
-- change; the scroll place kept on a repaint; a wide column; a page not in Forever; the hub off builds nothing.
-- NOT seen in game.
--   luajit tests/lua/hubsidepage_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HS, HSD, SP, Wiki, WD, WC = NS.Window, NS.Hub, NS.HubShelf, NS.HubShelfData, NS.HubSidePage, NS.Wiki,
  NS.WikiData, NS.WikiCreature
local st = W.state
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function spView() local f = slotFrame("sidePage") return f and SP.viewOf(f) end
local function spObj() local f = slotFrame("sidePage") return f and SP.objOf(f) end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function histLen() local h, p = Wiki.history() return #h .. "@" .. tostring(p) end
local function section(v, title) for _, s in ipairs(v and v.sections or {}) do if s.title == title then return s end end end

-- ============================================================ the file is filled; nothing made at load
ok(SP.STUB == nil, "HubSidePage.lua is no stub any more (STUB removed)")
ok(H.slots().sidePage ~= nil and H.slots().sidePage.key == "sidePage", "it registers the slot sidePage at load")
eq(SP.made, 0, "at load: not one frame of the side page is made")

-- ============================================================ a FRESH window (review S25, MF2: Window.lua's)
-- the hub on, the window opened for the first time, a monster picked, "Open full page", Back: the monster is still at
-- the side and the history is one page longer. Red while Window.lua counts the first news after the open as a zone
-- change (its zoneSeen starting false); that fix is the window's, not this slice's.
do
  S.map = 1411
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.slash("hub on")
  client.slash("")
  frames(0.1)
  H.select({ kind = "creature", id = 3715, link = { kind = "creature", id = 3715 } })
  frames(0.1)
  local h0 = #Wiki.history()
  local f = slotFrame("sidePage")
  ok(f and SP.pressFull(f), "a fresh window: Open full page pressed")
  frames(0.1)
  H.back()
  frames(0.1)
  local p = H.selected()
  ok(p and p.id == 3715 and W.sideHolds() == "sidePage", "a fresh window: Open full page, then Back: the monster still at the side (pick "
    .. tostring(p and p.id) .. ", side holds " .. tostring(W.sideHolds()) .. ")")
  -- Hub.go puts the map on an empty history first (notes/hub.md), then the page: two steps, and no third (a false
  -- zone move would add one)
  local hist = Wiki.history()
  eq(#hist, h0 + 2, "a fresh window: the history holds the map and the full page, no false map step")
  ok(hist[h0 + 2] and hist[h0 + 2].kind == "creature" and hist[h0 + 2].id == 3715, "a fresh window: the last step is the creature's page")
  W.toggle(false)
  frames(0.1)
  client.slash("hub off")
end

-- ============================================================ the hub off: nothing of ours shows or works
do
  local made, builds = SP.made, SP.log.builds
  client.slash("")                                -- the window, hub off
  frames(0.2)
  H.select({ kind = "creature", id = 3715, link = { kind = "creature", id = 3715 } })
  frames(0.2)
  eq(SP.made, made, "the hub off: not one frame of the side page made, even with a monster picked")
  eq(SP.log.builds, builds, "the hub off: no page model built")
  local f = slotFrame("sidePage")
  local okS, shown = pcall(function() return f and f:IsShown() end)
  ok(not (okS and shown == true), "the hub off: the side page not shown")
  H.select(nil)
  client.slash("")
end

-- ============================================================ hub on, a Monsters row pressed
client.slash("hub on")
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
client.slash("")
for _ = 1, 600 do if not HSD.step() then break end end
frames(0.2)
ok(W.hubShown() and H.where() == "hub", "the hub shows")

local function pressMob(i)
  HS.pressTab(slotFrame("shelf"), "mob")
  frames(0.05)
  local v = shelfView()
  -- (Bodies, 2026-12-14) the Monsters tab is its own body (tiles, HubTabMonsters.lua): the i-th tile's own click
  if not (v.body == "mob" and v.bodyShown and v.bodyFrame) then return nil end
  local s = (NS.HubTabMonsters.slots(v.bodyFrame) or {})[i]
  if not (s and s.shown and s.tile and s.tile.row and s.b.scripts.OnClick) then return nil end
  s.b.scripts.OnClick(s.b, "LeftButton")
  frames(0.05)
  return s.tile.row
end

local hist0 = histLen()
local r1 = pressMob(1)
ok(r1 and r1.kind == "creature", "the Monsters tab's first tile is a creature (" .. tostring(r1 and r1.name) .. ")")
eq(W.sideHolds(), "sidePage", "a monster pressed: the side column holds the side page (Window.lua's own choice, no line added)")
local v1 = spView()
ok(v1 and v1.key == "creature:" .. tostring(r1.id) and v1.title == r1.name, "the side page shows THAT monster: "
  .. tostring(v1 and v1.title) .. " (" .. tostring(v1 and v1.key) .. ")")
eq(v1 and v1.tabs, 0, "no tabs on the side page")
local r2 = pressMob(2)
local v2 = spView()
ok(r2 and r2.id ~= r1.id and v2.title == r2.name and v2.key == "creature:" .. tostring(r2.id),
  "another row: another monster (" .. tostring(v2.title) .. "), not always the same one")
eq(histLen(), hist0, "picking monsters moves no history")

-- The full page's own lines of a block, in order: group|cell|cell... over the section's columns of these keys (the
-- test's own list, not the file's: a column dropped there is caught)
local WANT = { Drops = { "name", "chance", "mark" }, Quests = { "name", "level", "side" } }
local function fullLines(m, title)
  local s
  for _, x in ipairs(m.sections) do if x.title == title then s = x end end
  if not s then return nil end
  local cols = {}
  for _, k in ipairs(WANT[title]) do for _, c in ipairs(s.columns or {}) do if c.key == k then cols[#cols + 1] = c end end end
  local out = {}
  for _, g in ipairs(s.groups or { { rows = s.rows } }) do
    for _, r in ipairs(g.rows or {}) do
      local t = { g.title or "" }
      for _, c in ipairs(cols) do t[#t + 1] = NS.WikiList.cell(c, r) end
      out[#out + 1] = table.concat(t, "|")
    end
  end
  return out, #cols
end
local function infoVal(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then for _, r in ipairs(g.rows) do if r.label == label then return r.value end end end
  end
end
-- the side page against the full page's model for the same creature: every line, the notes, the facts, the words of a
-- block left out. -> the number of lines compared
local function sameAsFull(id, picks)
  local v = spView()
  local m = Wiki.page({ kind = "creature", id = id, picks = picks or {} })
  local n = 0
  for _, title in ipairs({ "Drops", "Quests" }) do
    local want, ncols = fullLines(m, title)
    local got = section(v, title)
    if want then
      eq(ncols, 3, title .. ": the full page has the three columns compared")
      local diff
      for i = 1, math.max(#want, #got.lines) do if want[i] ~= got.lines[i] then diff = diff or i end end
      ok(diff == nil, ("creature %d %s: every line as the full page's, in order (%d lines; first difference at %s: %s / %s)"):format(
        id, title, #want, tostring(diff), tostring(diff and got.lines[diff]), tostring(diff and want[diff])))
      n = n + #want
    else
      -- left out by the model: the full page's own word, from its info box's "Does" row
      local w = infoVal(m, "Does", title)
      local expect = (w == "...") and "gathering..." or ((w == nil or w == "") and "no data yet" or w)
      eq(got.none, expect, "creature " .. id .. " " .. title .. " left out by the model: the full page's word")
    end
  end
  -- the rows drawn now carry those texts (what paintRow put in the row's boxes)
  for _, it in ipairs(v.items) do
    if it.kind == "row" and it.texts then
      local want = {}
      for _, k in ipairs(WANT[it.sec.title]) do for _, c in ipairs(it.sec.columns) do if c.key == k then want[#want + 1] = NS.WikiList.cell(c, it.row) end end end
      if table.concat(it.texts, "|") ~= table.concat(want, "|") then
        ok(false, "a drawn row's texts: " .. table.concat(it.texts, "|") .. " / " .. table.concat(want, "|"))
        break
      end
    end
  end
  -- the marks explained: the model's own notes
  ok(m.notes[1] ~= nil and v.notes and v.notes[1] == m.notes[1], "creature " .. id .. ": the marks explained by the model's own note ("
    .. tostring(v.notes and v.notes[1]) .. ")")
  local noteAt, parts = nil, {}
  for i, it in ipairs(v.items) do if it.kind == "note" then noteAt = noteAt or i parts[#parts + 1] = it.text end end
  eq(table.concat(parts, " \194\183 "), m.notes[1], "creature " .. id .. ": the note's lines are its own words, one mark a line ("
    .. #parts .. " lines)")
  -- the facts: the info box's About and Reaction rows and the fact lines, the same words
  local facts = {}
  for _, r in ipairs(v.facts or {}) do facts[r.label] = r.value end
  for _, g in ipairs({ "About", "Reaction" }) do
    for _, gg in ipairs(m.infobox and m.infobox.groups or {}) do
      if gg.title == g then
        for _, r in ipairs(gg.rows) do
          local want = (r.value == nil or r.value == "") and "no data yet" or tostring(r.value)
          if facts[r.label] ~= want then ok(false, "creature " .. id .. " fact " .. r.label .. ": " .. tostring(facts[r.label]) .. " / " .. want) end
        end
      end
    end
  end
  ok(facts.Level ~= nil and facts.Horde ~= nil and facts.Armour ~= nil, "creature " .. id .. ": Facts holds Level, Horde and Armour (Level "
    .. tostring(facts.Level) .. ", Armour " .. tostring(facts.Armour) .. ")")
  return n, noteAt
end

-- the blocks are the full page's own: the same reader, the same rows
do
  for _ = 1, 600 do frames(1 / 60) if spView().ready then break end end
  local v = spView()
  ok(v.ready, "its data filled in by its own pump (" .. tostring(v.steps) .. " slices)")
  local m = Wiki.page({ kind = "creature", id = r2.id, picks = {} })
  local sd, sq = section(v, "Drops"), section(v, "Quests")
  ok(sd and sq, "the two blocks show: Drops and Quests")
  sameAsFull(r2.id)
  eq(v.sub, m.sub, "the level and place line is the page's own (" .. tostring(v.sub) .. ")")
  ok(v.tag == "Creature", "the top line's tag")
  eq(histLen(), hist0, "the page filled in without becoming the page you are on: no history moved (" .. histLen() .. ")")
  ok(Wiki.current() == nil or Wiki.current().kind ~= "creature", "the history's current entry is not the monster")
end

-- ============================================================ a monster with many drops: the slices measured
local function pickId(id)
  H.select({ kind = "creature", id = id, link = { kind = "creature", id = id } })
  frames(1 / 60)
end
local measures = {}
for _, id in ipairs({ 3715, 1 }) do
  WD.reset()
  local o = spObj()
  o.steps, o.builds = 0, 0
  local c0 = os.clock()
  H.select({ kind = "creature", id = id, link = { kind = "creature", id = id } })
  -- the work COUNTED a frame (a wall clock check failed at random on a loaded machine): at most PUMP.steps slices of
  -- WikiData (each bounded by WD.SLICE's counts: wikidata_test) and at most one model build a frame; the wall clock
  -- is printed only
  local n, worst, mostSteps, mostBuilds = 0, 0, 0, 0
  while not spView().ready and n < 3000 do
    local s0, b0 = SP.log.steps, SP.log.builds
    local c1 = os.clock()
    frames(1 / 60)
    local ms = (os.clock() - c1) * 1000
    if ms > worst then worst = ms end
    mostSteps = math.max(mostSteps, SP.log.steps - s0)
    mostBuilds = math.max(mostBuilds, SP.log.builds - b0)
    n = n + 1
  end
  local v = spView()
  local sd = section(v, "Drops")
  ok(v.ready and v.key == "creature:" .. id, "creature " .. id .. ": filled in after " .. n .. " frames")
  measures[#measures + 1] = ("creature %d (%s): %d frames, %d slices, %d model builds, %.0f ms in all, the worst frame %.1f ms (wall clock, information only), %d drops lines shown, %s"):format(
    id, tostring(v.title), n, o.steps or 0, o.builds or 0, (os.clock() - c0) * 1000, worst, sd and sd.rows or 0, tostring(sd and sd.more))
  ok(mostSteps <= SP.PUMP.steps and mostBuilds <= 1, ("creature %d: at most %d slices a frame (PUMP.steps %d) and %d model"
    .. " build a frame (counted)"):format(id, mostSteps, SP.PUMP.steps, mostBuilds))
  -- the same page again with a pump of 3 slices a frame, so the bound binds: the page is filled over several frames,
  -- never more than 3 slices in one
  do
    WD.reset()
    local keep = SP.PUMP.steps
    SP.PUMP.steps = 3
    local o2 = spObj()
    H.select(nil) frames(1 / 60)
    H.select({ kind = "creature", id = id, link = { kind = "creature", id = id } })
    local n2, most2, total2 = 0, 0, 0
    while not spView().ready and n2 < 3000 do
      local s0 = SP.log.steps
      frames(1 / 60)
      most2 = math.max(most2, SP.log.steps - s0)
      total2 = total2 + (SP.log.steps - s0)
      n2 = n2 + 1
    end
    SP.PUMP.steps = keep
    measures[#measures + 1] = ("creature %d with PUMP.steps 3: %d slices over %d frames, at most %d in one"):format(id, total2, n2, most2)
    ok(spView().ready and most2 <= 3 and n2 >= math.ceil(total2 / 3) and (total2 <= 3 or n2 >= 2),
      ("creature %d with PUMP.steps 3: %d slices over %d frames, at most %d in one (counted)"):format(id, total2, n2, most2))
  end
end
for _, m in ipairs(measures) do io.write("NOTE: " .. m .. "\n") end

-- hiding stops the stepping: a fresh pick, one frame, then away; no slice after
do
  WD.reset()
  local keep = SP.PUMP.steps
  SP.PUMP.steps = 1                               -- one slice a frame, so it cannot finish in the frames below
  pickId(3715)
  local o = spObj()
  frames(1 / 60)
  ok(not spView().ready, "creature 3715 read afresh is still filling after one frame")
  H.select(nil)
  frames(1 / 60)
  local s0 = SP.log.steps
  frames(0.5)
  eq(SP.log.steps, s0, "hidden (the pick cleared): not one slice more")
  ok(o.live == false, "hidden: its pump is off")
  eq(W.sideHolds(), "side", "the cards are back")
  SP.PUMP.steps = keep
end

-- ============================================================ "show all N drops"; the scroll kept on a repaint
do
  pickId(3715)
  for _ = 1, 3000 do frames(1 / 60) if spView().ready then break end end
  local v = spView()
  local sd = section(v, "Drops")
  ok(sd.more and sd.more:find("show all", 1, true), "many drops: the page's own \"" .. tostring(sd.more) .. "\"")
  local before = sd.rows
  local more
  for _, it in ipairs(v.items) do if it.kind == "more" then more = it.more end end
  ok(SP.pressMore(slotFrame("sidePage"), more), "show all pressed")
  local sd2 = section(spView(), "Drops")
  ok(sd2.rows > before, "every drop line now (" .. before .. " -> " .. sd2.rows .. ")")
  -- every one of the 187 lines as the full page's with "show all", in order; the marks' note right under Drops
  local n, noteAt = sameAsFull(3715, { drops = "all" })
  ok(n >= 187, "creature 3715: " .. n .. " lines compared with the full page's")
  local items = spView().items
  local lastDrop, nextHead = 0, nil
  for i, it in ipairs(items) do
    if it.kind == "row" and it.sec and it.sec.title == "Drops" then lastDrop = i end
  end
  for i = lastDrop + 1, #items do if items[i].kind == "head" then nextHead = nextHead or i end end
  ok(noteAt and noteAt > lastDrop and (nextHead == nil or noteAt < nextHead),
    "the marks' note sits under the Drops block, as the mock-up has it (item " .. tostring(noteAt) .. ", drops end at " .. lastDrop .. ")")
  -- the pointer on a row, then the wheel: the tooltip follows the item now under the pointer (review SF4)
  local o0 = spObj()
  o0:ScrollTo(0)
  local w
  for _, x in ipairs(o0.pools.row or {}) do if x.item and x.item.kind == "row" then w = w or x end end
  w.b.scripts.OnEnter(w.b)
  local t1 = SP.log.tip
  ok(t1 ~= nil and t1 == w.name, "a row hovered: its tooltip names it (" .. tostring(t1) .. ")")
  o0:Scroll(SP.SIZE.row * 20)
  ok(SP.log.tip == w.name and SP.log.tip ~= t1, "the wheel under a still pointer: the tooltip names the item now under it ("
    .. tostring(t1) .. " -> " .. tostring(SP.log.tip) .. ")")
  w.b.scripts.OnLeave(w.b)
  ok(o0.hovered == nil, "the pointer left: nothing hovered")
  eq(histLen(), hist0, "the choice is kept on the side page's own entry: no history moved")
  local o = spObj()
  o:Scroll(600)
  local off = spView().off
  ok(off > 0, "scrolled (" .. off .. " of " .. spView().total .. "; " .. spView().placed .. " items placed, not all " .. #spView().items .. ")")
  ok(spView().placed < #spView().items, "only the items in view get a widget")
  W.paint()
  NS.Window.slotDirty("side")
  frames(0.1)
  eq(spView().off, off, "the scroll place kept over a repaint")
  -- a wide column: the content stops at its widest
  local f = slotFrame("sidePage")
  H.slots().sidePage.layout(f, 1349, 686)
  eq(spView().cw, SP.SIZE.maxW, "a column 1349 wide: the content is " .. SP.SIZE.maxW .. " at most")
  H.slots().sidePage.layout(f, 410, 686)
  eq(spView().cw, 410 - 2 * SP.SIZE.padX - SP.SIZE.scrollW - 4, "at 410: the column less its margins")
end

-- ============================================================ the presses
local function firstRow(kind)
  for _, it in ipairs(spView().items) do if it.kind == "row" and it.link and it.link.kind == kind then return it end end
end
do
  -- Open full page: the page in the same window, the history moved once; Back returns to the map, the monster at the side
  pickId(3715)
  for _ = 1, 3000 do frames(1 / 60) if spView().ready then break end end
  ok(SP.pressFull(slotFrame("sidePage")), "Open full page pressed")
  frames(0.1)
  local cur = Wiki.current()
  ok(cur and cur.kind == "creature" and cur.id == 3715 and W.currentView().key == "wiki",
    "Open full page: the creature's page in the window (" .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. ")")
  H.back()
  frames(0.1)
  ok(H.where() == "hub" and W.sideHolds() == "sidePage" and spView().key == "creature:3715",
    "Back: the map, the monster still at the side")
  -- a drop row: the item's page
  local drop = firstRow("item")
  ok(drop ~= nil, "a drop row with an item link")
  SP.pressItem(slotFrame("sidePage"), drop)
  frames(0.1)
  cur = Wiki.current()
  ok(cur and cur.kind == "item" and cur.id == drop.link.id and W.currentView().key == "wiki", "a drop row opens the item's page (" .. tostring(cur and cur.id) .. ")")
  H.back()
  frames(0.1)
  ok(H.where() == "hub", "Back to the map")
end
do
  -- a quest row: the quest at the side (the host's state), the pick cleared by the window
  local q
  for _, id in ipairs({ 3715, 1, 3101, 3183 }) do
    pickId(id)
    for _ = 1, 3000 do frames(1 / 60) if spView().ready then break end end
    q = firstRow("quest")
    if q then break end
  end
  ok(q ~= nil, "a monster with a quest row (" .. tostring(spView().title) .. ")")
  if q then
    local n = sameAsFull(spView().id)
    ok(#section(spView(), "Quests").lines > 0, "creature " .. tostring(spView().id) .. ": its quest lines compared too (" .. n .. " lines)")
    local h = histLen()
    SP.pressItem(slotFrame("sidePage"), q)
    frames(0.1)
    ok(st.open == true and st.sel == q.link.id and W.sideHolds() == "panel" and H.selected() == nil,
      "a quest row: the quest at the side (" .. tostring(st.sel) .. "), the pick cleared")
    eq(histLen(), h, "a quest row moves no history")
    st:back()
    frames(0.1)
  end
end
do
  -- "< back": the cards again at their scroll place, the pick cleared
  local cards = SP and slotFrame("side") and NS.HubCards.viewOf(slotFrame("side"))
  cards:Scroll(120)
  local coff = cards.off
  pickId(3715)
  ok(W.sideHolds() == "sidePage", "picked again")
  SP.pressBack(slotFrame("sidePage"))
  frames(0.05)
  ok(H.selected() == nil and W.sideHolds() == "side", "< back: the pick cleared, the cards shown")
  eq(cards.off, coff, "the cards at their scroll place (" .. tostring(coff) .. ")")
  ok(spObj().live == false, "the side page's pump is off")
end
do
  -- Show on map: through the hub's showOnMap (WikiMap.show), our map at the monster's zone
  pickId(3715)
  for _ = 1, 3000 do frames(1 / 60) if spView().ready then break end end
  local pic = spView().map
  ok(type(pic) == "table", "Show on map is offered (" .. tostring(pic and pic.zone) .. ")")
  local shows = H.log.shows
  local went = SP.pressMap(slotFrame("sidePage"))
  frames(0.1)
  ok(H.log.shows == shows + 1, "Show on map went through Hub.showOnMap (" .. tostring(H.log.last) .. "; " .. tostring(went) .. ")")
  ok(H.where() == "hub", "still on the hub")
  -- a monster of the zone shown (Durotar, which the stand-in draws): the press marks its spot on our map (review SF3)
  W.openZone("m1411")
  frames(0.1)
  H.select(r1)
  for _ = 1, 3000 do frames(1 / 60) if spView().ready then break end end
  local pic1 = spView().map
  SP.pressMap(slotFrame("sidePage"))
  frames(0.1)
  local at, drawn = NS.WikiMap.spot()
  ok(at ~= nil and drawn == true, "Show on map for a monster of the zone shown: its spot drawn on our map ("
    .. tostring(pic1 and pic1.zone) .. "; " .. tostring(NS.WikiMap.log.showLast) .. ")")
end
do
  -- a zone change with the monster open: the pick goes (review S11 must-fix 3, Window.lua's; a stand-in until it lands)
  pickId(3715)
  ok(W.sideHolds() == "sidePage", "a monster at the side")
  local o = spObj()
  W.openZone("m1413")
  frames(0.1)
  local cleared = H.selected() == nil
  if not cleared then
    io.write("NOTE: the window did not clear the pick on a zone change: the stand-in clears it (S11's must-fix 3 not landed)\n")
    H.select(nil)
    frames(0.1)
  end
  ok(W.sideHolds() == "side" and o.live == false, "a zone change: the monster goes, the cards are back, the pump off"
    .. (cleared and "" or " (the clearing stood in)"))
end
do
  -- the window closed with a monster at the side: the pick is forgotten; the next open shows the cards
  pickId(3715)
  W.toggle(false)
  frames(0.1)
  ok(H.selected() == nil, "the window closed: the monster is forgotten")
  local s0 = SP.log.steps
  frames(0.3)
  eq(SP.log.steps, s0, "closed: no slice")
  client.slash("")
  frames(0.1)
  ok(W.sideHolds() == "side", "opened again: the cards")
end
do
  -- a page the Compendium leaves out of Forever: its title and the one line, no blocks
  local real = Wiki.hidden
  Wiki.hidden = function(kind, id) if kind == "creature" and id == 3715 then return true end return real(kind, id) end
  pickId(4)
  pickId(3715)
  local v = spView()
  ok(v.hidden == true and #v.sections == 0 and v.map == nil, "not known to be in Forever: no drops, no quests, no Show on map")
  Wiki.hidden = real
  H.select(nil)
  frames(0.05)
end

-- nothing here names the game's actions
do
  local f = io.open(dir .. "/HubSidePage.lua", "r")
  local text = f:read("*a")
  f:close()
  ok(not text:find("NS%.Game") and not text:find("[%.:]click%(") and not text:find("HIGHLIGHT"), "HubSidePage.lua names no NS.Game, no click(, no HIGHLIGHT texture")
end
eq(#caughtLines(), 0, "no error caught (" .. table.concat(caughtLines(), " | ") .. ")")
t.done("hubsidepage_mock")
