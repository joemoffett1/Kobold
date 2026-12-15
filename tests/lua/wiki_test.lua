-- The Compendium's frame (ticket M1-035, notes/wiki.md) through the stand-in client, the whole addon in .toc order:
-- the page stack (open, back, forward, the same page not pushed twice, forward dropped by a new page, the cap), the
-- registry and its checks, the breadcrumb, the placeholder and a page whose build fails, the model's normalising, the
-- side tree (sections, the shown section open with its lines and the page's own line, folding, the strip), the window
-- (built on first open, Escape through UISpecialFrames, close, back / forward buttons, the crumbs clickable), the page
-- drawn (fact lines, "no data yet" in one style, linked facts on rows of their own, the list's "show all", the info
-- box), the two seams (links, the map slot), the search box's keyboard rule, /candle wiki (the probe's words gone),
-- and the two "Compendium" buttons (the game's map, Candle's own bar).
--   luajit tests/lua/wiki_test.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local demo = dofile(here .. "wiki_demo.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 40 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say("wiki_test: " .. checks .. " checks, " .. failed .. " failed")
  os.exit(failed == 0 and 0 or 1)
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

client.install()
_G.UISpecialFrames = {}
-- the game's keyboard focus (filters_mock's stand-in): one edit box at a time; SetFocus counted
local focus = { box = nil, setFocus = 0 }
local function dropFocus(eb)
  if focus.box ~= eb then return end
  focus.box = nil
  local fn = eb.scripts.OnEditFocusLost
  if fn then fn(eb) end
end
local CF = _G.CreateFrame
-- the keyboard of a frame (the game's: EnableKeyboard, SetPropagateKeyboardInput read back); KEYS.refuse = true: the
-- client does not keep the passing on (as a refused call in combat would)
local KEYS = { refuse = false }
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  fr.EnableKeyboard = function(self, v) self.keyboard = v and true or false end
  fr.SetPropagateKeyboardInput = function(self, v)
    if KEYS.refuse then error("SetPropagateKeyboardInput refused") end
    self.propagate = v and true or false
  end
  if kind == "EditBox" then
    fr.SetFocus = function(self)
      focus.setFocus = focus.setFocus + 1
      if focus.box == self then return end
      if focus.box then dropFocus(focus.box) end
      focus.box = self
      local fn = self.scripts.OnEditFocusGained
      if fn then fn(self) end
    end
    fr.ClearFocus = function(self) dropFocus(self) end
    fr.HasFocus = function(self) return focus.box == self end
    local hide = fr.Hide
    fr.Hide = function(self) dropFocus(self) return hide(self) end
  end
  return fr
end
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp = NS.Wiki, NS.WikiPage, NS.Compendium
-- every error the addon catches is kept here (some are expected: the tests' failing builds and clicks)
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, err) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(err) return real(where, err) end
end
if not ok(type(Wiki) == "table" and type(WP) == "table" and type(Comp) == "table", "Wiki, WikiPage and Compendium exist") then finish() end

-- ---- Wiki.lua is logic only ---------------------------------------------------------------------------------------
do
  local h = assert(io.open(dir .. "/Wiki.lua", "r"))
  local src = h:read("*a")
  h:close()
  local code = src:gsub("%-%-[^\n]*", "")
  for _, name in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "UISpecialFrames" }) do
    ok(not code:find(name, 1, true), "Wiki.lua makes no game call (" .. name .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%.") , "Wiki.lua: no goto, no bit")
end

-- ---- the registry -------------------------------------------------------------------------------------------------
ok(not Wiki.register(nil, { build = function() end }), "register: a kind is a string")
ok(not Wiki.register("x", {}), "register: build is needed")
ok(Wiki.registered("home") ~= nil, "the home page is registered")
ok(demo.register(NS), "the demo kind registers")
ok(Wiki.registered("demo").section == "creatures", "the demo kind is in NPCs and monsters")

-- ---- the stack ----------------------------------------------------------------------------------------------------
Wiki.reset()
eq(Wiki.current(), nil, "a fresh stack has no page")
eq(Wiki.breadcrumb()[1].text, "Kobold's Compendium", "a fresh breadcrumb is the book's name")
ok(Wiki.open("demo", 1), "open demo 1")
ok(Wiki.open("demo", 2), "open demo 2")
ok(Wiki.open("demo", 2), "open demo 2 again")
local hist, pos = Wiki.history()
eq(#hist, 2, "the same page is not pushed twice")
eq(pos, 2, "the place is the last page")
ok(Wiki.canBack() and not Wiki.canForward(), "back yes, forward no")
ok(Wiki.back(), "back moves")
eq(Wiki.current().id, 1, "back: demo 1")
ok(not Wiki.back(), "back at the first page does nothing")
ok(Wiki.canForward(), "forward possible")
ok(Wiki.forward(), "forward moves")
eq(Wiki.current().id, 2, "forward: demo 2")
ok(not Wiki.forward(), "forward at the end does nothing")
Wiki.back()
Wiki.open("creatures")
hist, pos = Wiki.history()
eq(#hist, 2, "a new page drops what was forward")
eq(hist[2].kind, "creatures", "and stands at the new page")
ok(not Wiki.canForward(), "nothing forward after a new page")
for i = 1, 70 do Wiki.open("demo", 100 + i) end
hist, pos = Wiki.history()
eq(#hist, Wiki.HISTORY_MAX, "the history is capped")
eq(hist[1].id, 100 + 70 - Wiki.HISTORY_MAX + 1, "the oldest pages go first")
eq(pos, Wiki.HISTORY_MAX, "the place is still the newest page")
ok(not Wiki.open(nil), "open needs a kind")

-- ---- the breadcrumb, the placeholder, a broken page ------------------------------------------------------------------
Wiki.reset()
Wiki.open("demo", 1)
local bc = Wiki.breadcrumb()
eq(#bc, 3, "demo crumbs: section, Monsters, the page")
eq(bc[1].text, "NPCs and monsters", "crumb 1 is the section")
eq(bc[1].kind, "creatures", "crumb 1 opens the section")
eq(bc[2].text, "Monsters", "crumb 2 is the def's")
eq(bc[3].text, "Scarlet Spellbinder", "the last crumb is the page's title")
ok(bc[3].current and not bc[1].current, "only the last crumb is the current one")
-- every section has a page kind since M1-046: the dungeons' is taken away here to stand for an unbuilt one
Wiki.unregister("dungeons")
Wiki.open("dungeons")
bc = Wiki.breadcrumb()
eq(#bc, 1, "a section's page: one crumb")
eq(bc[1].text, "Dungeons and raids", "its name")
local m = Wiki.model()
ok(m.placeholder, "an unbuilt section opens the placeholder")
eq(m.lead, Wiki.PLACEHOLDER, "the placeholder's one plain line")
eq(m.title, "Dungeons and raids", "the placeholder's title is the section's")
eq(#m.sections, 0, "the placeholder has nothing else")
if NS.WikiDungeon then NS.WikiDungeon.register() end
Wiki.open("nothing-like-this", 7)
ok(Wiki.model().placeholder, "an unknown kind opens the placeholder")
Wiki.register("boom", { build = function() error("kaboom") end })
local caughtBefore = 0
Wiki.open("boom", 1)
m = Wiki.model()
eq(m.lead, Wiki.BROKEN, "a build that fails: the broken page")
ok(tostring(m.broken):find("kaboom", 1, true), "the error is kept on the model")
Wiki.unregister("boom")

-- normalise: the shapes later tickets may hand in
local n = Wiki.normalise({ title = 12, facts = { { "Level", 5 }, { label = "Kind", value = "Beast" } },
  sections = { { kind = "weird", title = "X", text = "t" }, { kind = "list" }, "junk" },
  infobox = { groups = { { rows = { { "A", nil }, { label = "B", value = "b", link = { "item", 3 } } } } } }, notes = "one note" })
eq(n.title, "12", "normalise: a number title becomes text")
eq(#n.facts, 1, "normalise: a flat fact list is one line")
eq(#n.facts[1], 2, "normalise: both facts kept")
eq(n.facts[1][1].value, "5", "normalise: a number value becomes text")
eq(n.sections[1].kind, "text", "normalise: an unknown section kind is text")
eq(#n.sections, 2, "normalise: a section that is not a table goes")
eq(#n.sections[2].rows, 0, "normalise: a list with no rows has an empty list")
eq(n.infobox.groups[1].rows[2].link.kind, "item", "normalise: a positional link")
eq(n.infobox.groups[1].rows[1].value, nil, "normalise: an empty value stays empty (drawn as no data yet)")
eq(n.notes[1], "one note", "normalise: a note string becomes a list")

-- ---- the tree -----------------------------------------------------------------------------------------------------
Wiki.reset()
Wiki.open("demo", 1)
local t = Wiki.tree()
local titles = {}
for _, r in ipairs(t.rows) do if r.depth == 0 then titles[#titles + 1] = r.title end end
eq(table.concat(titles, "|"), "Map|Quests|NPCs and monsters|Items and gear|Places|Professions|Classes and races|Reputation|Dungeons and raids|PvP",
  "the prototype's sections in order")
eq(t.rows[1].action, "map", "Map is the map seam, not a page")
local npc, under, cur = nil, {}, nil
for i, r in ipairs(t.rows) do
  if r.depth == 0 and r.key == "creatures" then npc = r end
  if r.depth == 1 then under[#under + 1] = r.title end
  if r.cur then cur = r end
end
ok(npc and npc.open and npc.hasKids, "the shown page's section is open")
eq(table.concat(under, "|"), "Everything|Monsters|Rares and bosses|Scarlet Spellbinder", "its lines, then the page's own")
ok(cur and cur.title == "Scarlet Spellbinder" and cur.depth == 1, "the page's line is the current one")
Wiki.toggleSection("creatures")
t = Wiki.tree()
local depth1 = 0
for _, r in ipairs(t.rows) do if r.depth == 1 then depth1 = depth1 + 1 end end
eq(depth1, 0, "folded: no lines under it")
Wiki.toggleSection("creatures")
eq(#Wiki.tree().rows, 14, "unfolded again: 10 sections and 4 lines")
ok(not Wiki.treeShut(), "the tree starts open")
Wiki.toggleTree()
ok(Wiki.tree().shut, "toggleTree shuts it")
Wiki.toggleTree()
-- Quests is built since M1-044 (WikiQuest.lua): taken out of the registry for this check, then put back
local questsDef, questDef, progressDef = Wiki.registered("quests"), Wiki.registered("quest"), Wiki.registered("questProgress")
for _, k in ipairs({ "quests", "quest", "questProgress" }) do Wiki.unregister(k) end
Wiki.open("quests")
t = Wiki.tree()
ok(t.rows[2].cur and not t.rows[2].hasKids, "an unbuilt section's own page is current; it has no lines")
if questsDef then Wiki.register("quests", questsDef) end
if questDef then Wiki.register("quest", questDef) end
if progressDef then Wiki.register("questProgress", progressDef) end

-- ---- the window ---------------------------------------------------------------------------------------------------
Wiki.reset()
ok(Comp.frame() == nil, "nothing is built before the first open")
ok(Comp.toggle(true), "toggle(true) opens")
local fr = Comp.frame()
ok(fr and fr:IsShown(), "the window is shown")
eq(fr:GetName(), "KoboldsCompendiumWindow", "its frame name")
local listed = false
for _, n2 in ipairs(_G.UISpecialFrames) do if n2 == "KoboldsCompendiumWindow" then listed = true end end
ok(listed, "Escape closes it: its name is in UISpecialFrames")
eq(Wiki.current().kind, "home", "a fresh window opens on the home page")
eq(Comp.view.page.title, "Kobold's Compendium", "the home page's title is drawn")
eq(focus.setFocus, 0, "opening never gives the search box the keyboard")

-- Escape: the game hides a frame named in UISpecialFrames
local closedBefore = Comp.log.closed
fr:Hide()
ok(not Comp.shown(), "Escape (the game's Hide) closes it")
eq(Comp.log.closed, closedBefore + 1, "the close is counted")
ok(Comp.toggle(true) and Comp.shown(), "it opens again")
eq(Wiki.current().kind, "home", "reopened on the page it showed")
ok(not Comp.toggle(false), "toggle(false) closes")
ok(not Comp.shown(), "closed")
Comp.toggle()
ok(Comp.shown(), "toggle() opens a closed window")

-- a page: the demo
Comp.open("demo", 1)
local v = Comp.view
eq(table.concat(v.crumbs, " > "), "NPCs and monsters > Monsters > Scarlet Spellbinder", "the window's crumbs")
ok(v.back and not v.forward, "back lit, forward dim")
local pv = v.page
eq(pv.title, "Scarlet Spellbinder", "page title")
eq(pv.tag, "Monster", "kind tag")
eq(pv.sub, "Level 57 to 58 \194\183 Western Plaguelands", "sub line")
ok(pv.lead and pv.lead:find("level 57 to 58"), "lead")
eq(#pv.facts, 2, "two fact lines drawn as text (the third is a link row)")
ok(pv.facts[1]:find(WP.NODATA, 1, true), "an empty fact value reads no data yet")
ok(pv.facts[2]:find("1,742", 1, true) and pv.facts[2]:find("Respawn", 1, true), "the second fact line")
local dotG = WP.glyph("dot")
ok(select(2, pv.facts[2]:gsub(dotG:gsub("%p", "%%%0"), "")) == 2, "two gilt dots between three facts")
eq(WP.nodata(), WP.nodata(), "no data yet is one fixed text")
ok(pv.facts[1]:find(WP.nodata(), 1, true), "the fact line uses the one style")
eq(pv.nodata, 4, "no data yet: a fact, the empty section, two info box rows")
local mainLinks, boxLinks = 0, 0
for _, lr in ipairs(pv.linkRows) do if lr.where == "box" then boxLinks = boxLinks + 1 else mainLinks = mainLinks + 1 end end
eq(mainLinks, 1, "the linked fact is its own row (the link seam's row form)")
eq(boxLinks, 1, "the info box's linked value is a link")
eq(#pv.sections, 3, "three sections")
eq(pv.sections[1].kind, "empty", "Abilities: empty")
eq(pv.sections[2].kind, "list", "Drops: a list")
local list = pv.sections[2].list
ok(list and #list.view.rows == 15, "the list shows 15 rows (" .. tostring(list and #list.view.rows) .. ")")
eq(list and list.view.expander, "show all 108 drops", "then show all 108")
ok(pv.box and pv.box.picture and pv.box.picture.zone == "Western Plaguelands", "the info box's picture slot")
eq(pv.box.picture.at, "55.4, 34.3", "the map slot's placeholder shows the coordinates")
eq(#pv.box.groups, 4, "four info box groups")
eq(pv.box.rows, 11, "eleven info box rows")
eq(#pv.notes, 2, "the footnote's two lines")
ok(pv.contentH > 0 and pv.maxScroll > 0, "the page is longer than the window: it scrolls (" .. tostring(pv.contentH) .. ")")
local pageObj = Comp.built.page
pageObj:Scroll(40)
eq(pageObj.view.scroll, 40, "the page scrolls")
pageObj:Scroll(100000)
eq(pageObj.view.scroll, pageObj.view.maxScroll, "and stops at the end")

-- the list's "show all" grows the page, and a repaint keeps it open
local before = pageObj.contentH
list:Expand(true)
ok(pageObj.contentH > before, "show all: the page grows (" .. before .. " to " .. tostring(pageObj.contentH) .. ")")
Comp.paint()
ok(list.open, "a repaint keeps the list open")

-- a link: its own button, a click opens its page
local linkBtn
for _, lr in ipairs(Comp.view.page.linkRows) do if lr.button then linkBtn = lr.button end end
ok(linkBtn ~= nil, "the link row has a button")
if linkBtn then linkBtn:Click() end
eq(Wiki.current().kind, "place", "a click on the link opens its page")
eq(Wiki.current().id, 1422, "with its id")
if Wiki.registered("place") then   -- the place pages (M1-043, WikiPlace.lua) are built: the page is drawn
  eq(Comp.view.page.title, "Western Plaguelands", "the place page is drawn")
  -- the drawn placeholder still checked: the kind taken away for a moment (review of M1-043)
  Wiki.unregister("place")
  Comp.paint()
  ok(Comp.view.page.lead == Wiki.PLACEHOLDER, "a page nobody built: the placeholder is drawn")
  eq(#Comp.view.page.sections, 0, "and nothing else")
  NS.WikiPlace.register()
  Comp.paint()
else
  ok(Comp.view.page.lead == Wiki.PLACEHOLDER, "a page nobody built: the placeholder is drawn")
  eq(#Comp.view.page.sections, 0, "and nothing else")
end

-- back and forward through the bar's buttons
Comp.built.back:Click()
eq(Wiki.current().kind, "demo", "the back button")
ok(Comp.view.forward, "forward lit after back")
Comp.built.fwd:Click()
eq(Wiki.current().kind, "place", "the forward button")
Comp.built.back:Click()
-- the list's link cell opens the row's page
local onCell = list.opts.onCell
onCell(list.rows[1], "name")
eq(Wiki.current().id, 2, "a click on a drop opens its page")
eq(Comp.view.page.title, "Alterac Swiss", "drawn")
eq(#Comp.view.page.sections, 0, "the short page has no sections")
-- the crumbs are clickable: the first goes to the section
Wiki.back()
local first = Comp.built.crumbLinks[1]
ok(first and first.kind == "creatures", "the first crumb is a link to the section")
if first then first.b:Click() end
eq(Wiki.current().kind, "creatures", "a crumb click opens the section")
eq(Comp.view.page.title, "NPCs and monsters", "the section's own page: its list (M1-039)")

-- the tree in the window
local rowsDrawn = Comp.view.tree
eq(#rowsDrawn, 13, "the tree: 10 sections and the section's 3 lines")
Wiki.setTreeShut(true)
ok(Comp.view.shut and Comp.built.strip:IsShown() and not Comp.built.tree:IsShown(), "shut: the strip shows, the tree hides")
Comp.built.strip:Click()
ok(not Comp.view.shut and Comp.built.tree:IsShown(), "a click on the strip opens the tree")
-- a click on a tree row opens its page; the Map row is the map seam
local quests = Comp.built.rows[2]
quests.b:Click()
eq(Wiki.current().kind, "quests", "a section's row opens its page")
local mapsBefore = Comp.log.maps
local toggled = 0
local realToggle = rawget(_G, "ToggleWorldMap")
_G.ToggleWorldMap = function() toggled = toggled + 1 if WorldMapFrame and WorldMapFrame.Show then WorldMapFrame:Show() end end
-- slice S23 (2026-12-13): the Map line opens Candle's OWN window on its map, never the game's map
local function candleShown() local f = NS.Window.frame() return f ~= nil and f:IsShown() == true end
ok(not candleShown(), "(Candle's window is closed before the Map line is pressed)")
Comp.built.rows[1].b:Click()
eq(Comp.log.maps, mapsBefore + 1, "the Map row is the map seam")
eq(toggled, 0, "the Map row does not open the game's map")
ok(not (WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown()), "the game's map is not shown")
ok(candleShown(), "the Map row opens Candle's own window")
eq(NS.Window.currentView().key, "zone", "on its map")
ok(not Comp.shown(), "the map seam leaves the Compendium for Candle's map (two windows until the hub's flip)")
-- the bar's Map button does the same
NS.Window.toggle(false)
Comp.toggle(true)
Comp.built.mapB:Click()
ok(candleShown() and not Comp.shown() and toggled == 0, "the Map button: Candle's window, the Compendium aside, the game's map not asked")
eq(Comp.log.maps, mapsBefore + 2, "counted as a second map seam")
NS.Window.toggle(false)
_G.ToggleWorldMap = realToggle

-- ---- the search box: the keyboard rule ------------------------------------------------------------------------------
Comp.toggle(true)
local box = Comp.built.search
ok(box ~= nil, "the search box exists")
eq(focus.setFocus, 0, "no open gave it the keyboard")
ok(Comp.built.hint:IsShown(), "the hint shows while empty")
box:SetFocus()                       -- the player clicks it
ok(box:HasFocus(), "a click gives it the keyboard")
ok(not Comp.built.hint:IsShown(), "the hint goes while it has the keyboard")
box.text = "Runecloth"
Wiki.open("demo", 1)                 -- a repaint while typing
ok(box:HasFocus(), "a repaint leaves the keyboard with the box")
eq(box.text, "Runecloth", "and its text")
box.scripts.OnEscapePressed(box)
ok(not box:HasFocus(), "Escape gives the keyboard back")
box:SetFocus()
local asked
local realOpenOn = NS.Window.openOn
NS.Window.openOn = function(spec) asked = spec return true end
box.scripts.OnEnterPressed(box)
NS.Window.openOn = realOpenOn
ok(not box:HasFocus(), "Enter gives the keyboard back")
ok(asked and asked.find == "Runecloth", "Enter hands the text to Candle's search")
eq(asked and asked.view, NS.Window.searchViewKey(), "on Candle's search view")
if NS.SearchView and NS.SearchView.fromCompendium then
  -- the search view learns its host: this text is the Compendium's (a zone result opens the Compendium's page)
  eq(NS.SearchView.compendiumText, "Runecloth", "the search view knows the Compendium's box handed the text on")
end
eq(Comp.log.searches, 1, "one search counted")
ok(not Comp.shown(), "the search seam leaves the window for Candle's")
Comp.toggle(true)
box:SetFocus()
fr:Hide()
ok(not box:HasFocus(), "closing the window gives the keyboard back to the game")
eq(focus.setFocus, 3, "only the player's three clicks ever focused it")

-- ---- the seams ----------------------------------------------------------------------------------------------------
eq(WP.LINKS, "rows", "links are rows until the probe says otherwise")
eq(WP.linkText("Thrall", "creature", 4949), nil, "the inline form answers nothing today")
WP.LINKS = "inline"
local inl = WP.linkText("Thrall", "creature", 4949)
ok(inl and inl:find("|Hkcwiki:creature:4949|h", 1, true), "the inline form codes a link of ours")
local txt, linked = WP.factText({ { label = "Leader", value = "Thrall", link = { kind = "creature", id = 4949 } } })
ok(#linked == 0 and txt:find("|Hkcwiki", 1, true), "inline: the fact line carries the link itself")
WP.LINKS = "rows"
txt, linked = WP.factText({ { label = "Leader", value = "Thrall", link = { kind = "creature", id = 4949 } }, { label = "Level", value = "63" } })
ok(#linked == 1 and not txt:find("Thrall", 1, true), "rows: the linked fact leaves the line for a row of its own")
local slotFrame = CreateFrame("Frame", nil, UIParent)
local sp = WP.mapSlot(slotFrame, { zone = "Durotar", x = 45.2, y = 12.3 })
ok(sp.zone == "Durotar" and sp.at == "45.2, 12.3", "the map slot: zone and coordinates")
sp = WP.mapSlot(slotFrame, { zone = "Durotar" })
eq(sp.at, "the map comes later", "the map slot without coordinates")

-- ---- /candle wiki ---------------------------------------------------------------------------------------------------
if Comp.shown() then Comp.toggle(false) end
client.slash("wiki")
ok(Comp.shown(), "/candle wiki opens the Compendium")
client.slash("wiki")
ok(not Comp.shown(), "/candle wiki again closes it")
-- the wiki probe was removed 2026-12-13: "wiki probe" reaches nothing of it and does not open the Compendium
ok(NS.WikiProbe == nil, "the removed wiki probe is not loaded")
client.slash("wiki probe show")
ok(not Comp.shown(), "/candle wiki probe ... does not open the Compendium")
-- its saved answers are dropped from the saved file the first time it is read (Core.lua's ensure)
do
  local keep = KoboldsCandleDB
  KoboldsCandleDB = { collect = { wikiProbe = { v = 1, q1 = { answer = "yes" } }, said = {} } }
  NS.saved()
  ok(KoboldsCandleDB.collect.wikiProbe == nil, "a saved file with the probe's answers: dropped when read")
  ok(type(KoboldsCandleDB.collect.said) == "table", "and the rest of collect is kept")
  KoboldsCandleDB = keep
  NS.saved()
end

-- ---- the two buttons ------------------------------------------------------------------------------------------------
client.slash("look")
local Win = NS.Window
ok(Win.view.bar and Win.view.bar.compendium, "Candle's bar shows the Compendium button")
-- the button is found by its label among the frames made (the window's build table is its own)
local barBtn
for _, fr2 in ipairs(client.frames) do
  local st = NS.Skin.state[fr2]
  if st and st.fs and st.fs.text == "Compendium" and fr2.parent ~= _G.WorldMapFrame then barBtn = fr2 end
end
ok(barBtn ~= nil and barBtn:IsShown(), "the bar's Compendium button is shown")
if barBtn then barBtn:Click() end
ok(Comp.shown(), "a click on it opens the Compendium")
Comp.toggle(false)
Win.toggle(false)
local WM = NS.WorldMap
WM.wikiButton()
local mapBtn = WM.btn.wiki
ok(mapBtn and mapBtn.parent == _G.WorldMapFrame, "the Compendium button is a child of the map window (ours)")
eq(NS.Skin.state[mapBtn] and NS.Skin.state[mapBtn].fs.text, "Compendium", "labelled Compendium")
if mapBtn then mapBtn:Click() end
ok(Comp.shown(), "a click on the map's button opens the Compendium")
if mapBtn then mapBtn:Click() end
ok(not Comp.shown(), "and a second click closes it")

-- ---- Wiki.refresh: a page whose data fills in later (review of M1-035) ---------------------------------------------
do
  local slow = { rows = {}, words = "Gathering the drops (0 of 3 slices)." }
  local function bigRows(n)
    local out = {}
    for i = 1, n do out[i] = { name = "Item " .. i, chance = 100 - i } end
    return out
  end
  ok(Wiki.register("slow", { section = "creatures", build = function()
    return { title = "Slow page", lead = "A page whose drops come in slices.",
      sections = { { title = "Drops", kind = "list", limit = 5, rows = slow.rows,
                     columns = { { key = "name", title = "Item", flex = 1 }, { key = "chance", title = "Chance", width = 60 } } },
                   { title = "State", kind = "text", text = slow.words },
                   { title = "More", kind = "text", text = string.rep("A long line of text to make the page scroll. ", 120) } } }
  end }), "a slow kind registers")
  ok(not Wiki.refresh() or Wiki.current() ~= nil, "refresh answers")
  Comp.toggle(false)
  Wiki.open("slow")
  ok(Comp.shown(), "opening a page shows the window")
  Comp.toggle(false)
  slow.words = "still gathering"
  Wiki.refresh()
  ok(not Comp.shown(), "a refresh never opens the window")
  Comp.toggle(true)
  local pg = Comp.built.page
  local lst = pg.view.lists[1]
  eq(lst and #lst.view.rows, 0, "the list starts empty")
  -- the data fills in while the player has scrolled, sorted and opened the list, and is typing in the search box
  for i, r in ipairs(bigRows(12)) do slow.rows[i] = r end
  slow.words = "Gathered."
  Wiki.refresh()
  lst = pg.view.lists[1]
  eq(lst and #lst.view.rows, 5, "after the refresh: the list shows its first 5 of 12")
  eq(lst and lst.view.expander, "show all 12", "and offers the rest")
  local stateText
  for _, s in ipairs(pg.view.sections) do if s.title == "State" then stateText = s.text end end
  eq(stateText, "Gathered.", "a text block filled in")
  lst:Sort("chance", false)
  lst:Expand(true)
  pg:Scroll(60)
  local scrolled = pg.view.scroll
  ok(scrolled > 0, "the page is scrolled")
  local box2 = Comp.built.search
  box2:SetFocus()
  local focusBefore = focus.setFocus
  slow.rows[13] = { name = "Item 13", chance = 0.5 }
  Wiki.refresh()
  lst = pg.view.lists[1]
  eq(pg.view.scroll, scrolled, "a refresh keeps the page's scroll")
  ok(lst and lst.open, "and the list's show all")
  eq(lst and lst.sortKey, "chance", "and its sort")
  eq(lst and #lst.src, 13, "and takes the new rows")
  ok(box2:HasFocus(), "a refresh leaves the keyboard with the search box")
  eq(focus.setFocus, focusBefore, "and never gives it")
  box2:ClearFocus()
  -- another page, then back: afresh (no scroll, the list folded and unsorted)
  Wiki.open("demo", 2)
  Wiki.back()
  lst = pg.view.lists[1]
  eq(pg.view.scroll, 0, "a page visited again starts at the top")
  ok(lst and not lst.open and lst.sortKey == nil, "and its list starts afresh")
  Wiki.unregister("slow")
end

-- ---- a long linked value stays in its column (review of M1-035) -----------------------------------------------------
do
  ok(Wiki.register("longlink", { section = "places", build = function()
    return { title = "Long link",
      facts = { { { label = "Zone", value = string.rep("Stranglethorn ", 30), link = { kind = "place", id = 33 } } } },
      infobox = { groups = { { title = "Where", rows = { { label = "Zone", value = string.rep("Stranglethorn ", 12),
        link = { kind = "place", id = 33 } } } } } } }
  end }), "a long-link kind registers")
  Comp.open("longlink")
  local pg = Comp.built.page
  -- the stand-in's font strings have no measure: give the page's texts one (6 px a letter), then paint again
  local function measured(fs) fs.GetStringWidth = function(self) return #(self.text or "") * 6 end end
  for _, x in ipairs(pg.pools.link) do measured(x.fs) end
  for _, x in ipairs(pg.pools.fs) do measured(x) end
  Comp.paint()
  local mainW, boxW = pg.view.mainW, WP.SIZE.boxW
  local factLink, boxLink
  for _, x in ipairs(pg.pools.link) do
    if x.fs:IsShown() and x.fs.text and #x.fs.text > 300 then factLink = x end
    if x.fs:IsShown() and x.fs.text and #x.fs.text > 100 and #x.fs.text < 200 then boxLink = x end
  end
  local fw = factLink and factLink.fs:GetWidth() or 0
  ok(fw > 0 and fw + 4 * 6 + 6 <= mainW, "a long linked fact is held inside the main column (" .. fw .. ", " .. mainW .. ")")
  local bw = boxLink and boxLink.fs:GetWidth() or 0
  ok(bw > 0 and bw < boxW, "a long linked info box value is held inside the box (" .. bw .. ")")
  Wiki.unregister("longlink")
  Comp.toggle(false)
end

-- ==== the review's should-fix items (2026-12-13): tree scroll, tabs, icons, quality, picker, variants, strata, Escape,
-- glyphs =================================================================================================================

-- ---- 1. the Browse tree scrolls -------------------------------------------------------------------------------------
do
  local kids = {}
  for i = 1, 40 do kids[i] = { title = "Line " .. i, kind = "longLine", id = i } end
  ok(Wiki.register("longLine", { section = "items", title = function(id) return "Line " .. tostring(id) end,
    build = function(id) return { title = "Line " .. tostring(id), lead = "A line of a long section." } end,
    children = kids }), "a section with 40 lines registers")
  Comp.open("longLine", 38)
  local v = Comp.view
  local vis = Comp.treeVisible()
  ok(#v.tree == 50, "the tree's model has every row (10 sections and 40 lines): " .. #v.tree)
  ok(vis < #v.tree, "the window shows fewer rows than that (" .. vis .. ")")
  eq(v.treeShown, vis, "only the rows that fit are shown")
  local curRow
  for i, r in ipairs(v.tree) do if r.cur then curRow = i end end
  ok(curRow and v.tree[curRow].shown, "the page's own line (Line 38) is in view")
  ok(v.treeFirst > 0, "the tree was scrolled to it (first " .. v.treeFirst .. ")")
  ok(Comp.built.treeThumb:IsShown(), "the tree's scroll bar shows")
  -- the wheel over the tree
  local wheel = Comp.built.treeBody.scripts.OnMouseWheel
  ok(wheel ~= nil, "the tree's band takes the wheel")
  wheel(Comp.built.treeBody, 1)                 -- up a notch: 3 rows
  local first = Comp.view.treeFirst
  wheel(Comp.built.treeBody, 1)
  eq(Comp.view.treeFirst, math.max(0, first - Comp.SIZE.wheelRows), "the wheel scrolls the tree by 3 rows")
  for _ = 1, 30 do wheel(Comp.built.treeBody, 1) end
  eq(Comp.view.treeFirst, 0, "and stops at the top")
  ok(Comp.view.tree[1].shown and not Comp.view.tree[#Comp.view.tree].shown, "the first row shown, the last hidden")
  for _ = 1, 30 do wheel(Comp.built.treeBody, -1) end
  eq(Comp.view.treeFirst, Comp.view.treeMax, "and stops at the end")
  ok(Comp.view.tree[#Comp.view.tree].shown, "the last row shown at the end")
  -- a hidden row takes no click: the row buttons shown are the rows in view
  local rowsShown = 0
  for _, r in ipairs(Comp.built.rows) do if r.b:IsShown() then rowsShown = rowsShown + 1 end end
  eq(rowsShown, vis, "the row buttons shown are the rows in view")
  for _ = 1, 30 do wheel(Comp.built.treeBody, 1) end
  Wiki.open("longLine", 40)
  local cur2
  for _, r in ipairs(Comp.view.tree) do if r.cur then cur2 = r end end
  ok(cur2 and cur2.shown, "a page opened from elsewhere brings its line into view")
  Wiki.toggleSection("items")
  eq(Comp.view.treeMax, 0, "folded: nothing to scroll")
  eq(Comp.view.treeFirst, 0, "and the tree is at its top")
  Wiki.unregister("longLine")
  Comp.toggle(false)
end

-- ---- 2a. tabs -----------------------------------------------------------------------------------------------------
do
  Wiki.reset()
  Comp.open("demo", 3)
  local pv = Comp.view.page
  eq(#pv.tabs, 4, "the class page draws 4 tabs")
  eq(pv.tabs[1].label, "Overview", "the first tab")
  ok(pv.tabs[1].cur and not pv.tabs[2].cur, "the first tab is chosen by default")
  eq(pv.tabs[2].count, "40", "a tab's count")
  eq(pv.headH, WP.SIZE.headH + WP.SIZE.tabH, "tabs in the header: the header grows by a tab bar")
  eq(#pv.sections, 2, "the Overview tab's two sections (built by its function)")
  eq(Wiki.model().tab, "overview", "the model says which tab")
  pv.tabs[2].button:Click()
  eq(Wiki.current().tab, "spells", "a tab's click sets the tab on the history entry")
  pv = Comp.view.page
  ok(pv.tabs[2].cur, "the Spells tab is drawn chosen")
  eq(#pv.sections, 1, "and its one section")
  Wiki.refresh()
  eq(Wiki.current().tab, "spells", "a refresh keeps the tab")
  ok(Comp.view.page.tabs[2].cur, "and draws it")
  Wiki.open("demo", 1)
  Wiki.back()
  eq(Wiki.current().tab, "spells", "back returns to the page on its tab")
  ok(Comp.view.page.tabs[2].cur, "drawn so")
  local h = Wiki.history()
  eq(h[1].tab, "spells", "the history entry keeps the tab")
  Comp.view.page.tabs[4].button:Click()
  eq(#Comp.view.page.sections, 0, "a tab with no sections: nothing under the bar")
  eq(#Comp.view.page.tabs, 4, "but the bar still shows")
  Wiki.open("demo", 3, nil, "talents")
  eq(Wiki.current().tab, "talents", "Wiki.open with a tab: the same page, that tab")
  eq(#Wiki.history(), 2, "the same page is not pushed again")
  -- tabs in the body (the faction page)
  Comp.open("demo", 4)
  pv = Comp.view.page
  eq(pv.headH, WP.SIZE.headH, "tabs in the body: the header keeps its height")
  eq(#pv.tabs, 3, "the faction page's 3 tabs")
  eq(pv.tabs[1].label .. " " .. pv.tabs[1].count, "Quests 115", "label and count")
  local n = Wiki.normalise({ title = "T", tabs = { { "a", "A" }, { key = "b", label = "B", count = 2 }, "junk" },
    sections = { { title = "top", kind = "text", text = "x" } } }, nil, { tab = "zzz" })
  eq(#n.tabs, 2, "normalise: two tabs kept, junk dropped")
  eq(n.tab, "a", "normalise: an unknown chosen tab falls back to the first")
  eq(n.tabFrom, 2, "normalise: the page's own section stays above the bar")
  eq(n.tabs[2].count, "2", "normalise: a count becomes text")
end

-- ---- 3. links carry their variant ------------------------------------------------------------------------------------
do
  Comp.open("demo", 4)
  local lst = Comp.view.page.lists[1]
  lst.opts.onCell(lst.rows[1], "name")
  eq(Wiki.current().variant, "horde", "a list link carries its variant")
  Comp.open("demo", 2)
  local btn
  for _, lr in ipairs(Comp.view.page.linkRows) do if lr.variant == "elite" then btn = lr.button end end
  ok(btn ~= nil, "a fact link row keeps its variant")
  if btn then btn:Click() end
  eq(Wiki.current().id, 1, "the fact link opens its page")
  eq(Wiki.current().variant, "elite", "with its variant")
  local h, pos = Wiki.history()
  eq(h[pos].variant, "elite", "the history entry keeps it")
  -- a pooled link given another target opens the NEW target (before the review it kept the first one's)
  Comp.open("demo", 5)
  local boxBtn
  for _, x in ipairs(Comp.built.page.pools.link) do
    local st = WP.linkOf[x.b]
    if st and st.variant == "heroic" and x.b:IsShown() then boxBtn = x.b end
  end
  ok(boxBtn ~= nil, "the info box's link with a variant")
  if boxBtn then boxBtn:Click() end
  eq(Wiki.current().variant, "heroic", "a pooled link opens its current target with its variant")
  Comp.open("demo", 5)
  local bc = Wiki.breadcrumb()
  eq(bc[2].variant, "heroic", "a crumb keeps its variant")
  local crumb
  for _, c in ipairs(Comp.built.crumbLinks) do if c.variant == "heroic" and c.b:IsShown() then crumb = c end end
  ok(crumb ~= nil, "the drawn crumb has it")
  if crumb then crumb.b:Click() end
  eq(Wiki.current().variant, "heroic", "a crumb click opens with its variant")
  Wiki.register("varKids", { section = "pvp", build = function() return { title = "V" } end,
    children = { { title = "Horde side", kind = "varKids", id = 1, variant = "horde" } } })
  Wiki.open("pvp")
  local row
  for _, r in ipairs(Wiki.tree().rows) do if r.title == "Horde side" then row = r end end
  eq(row and row.variant, "horde", "a tree line keeps its variant")
  Wiki.unregister("varKids")
  WP.LINKS = "inline"
  local code = WP.linkText("Thrall", "creature", 4949, "horde")
  ok(code:find("|Hkcwiki:creature:4949:horde|h", 1, true), "inline: the variant is in the link")
  local k, i, v = WP.parseLink("kcwiki:creature:4949:horde")
  ok(k == "creature" and i == 4949 and v == "horde", "inline: kind, id and variant read back")
  k, i, v = WP.parseLink("kcwiki:creatures:")
  ok(k == "creatures" and i == nil and v == nil, "inline: a section's page with no id")
  WP.LINKS = "rows"
  eq(Wiki.linkOf({ "item", 3, "x" }).variant, "x", "a positional link's third value is its variant")
end

-- ---- 3b. a link to the page's own tab (the class page's Trainers / Class quests / Class items) and a heading that
-- is a link (the PvP cards); additive seams, notes/wiki-class.md and notes/wiki-pvp.md -----------------------------
do
  Wiki.reset()
  eq(Wiki.linkOf({ kind = "tabPage", id = 1, tab = "b" }).tab, "b", "Wiki.linkOf keeps a link's tab")
  eq(Wiki.linkOf({ kind = "tabPage", id = 1 }).tab, nil, "and none when not given")
  Wiki.register("tabPage", { section = "classes", build = function(id, _, ctx)
    return { title = "Tab page " .. tostring(id), tabsAt = "head",
      tabs = { { key = "a", label = "A", sections = { { title = "In A", kind = "text", text = "a" } } },
        { key = "b", label = "B", sections = { { title = "In B", kind = "text", text = "b" } } } },
      sections = { { title = "Card", titleLink = { kind = "tabPage", id = 2 }, kind = "text", text = "x" } },
      infobox = { groups = { { title = "About", rows = {
        { label = "Go to B", value = "12", link = { kind = "tabPage", id = id, tab = "b" } },
        { label = "Plain", value = "7" } } } } } }
  end })
  Comp.open("tabPage", 1)
  local pv = Comp.view.page
  local boxRow
  for _, lr in ipairs(pv.linkRows) do if lr.where == "box" and lr.tab == "b" then boxRow = lr end end
  ok(boxRow and boxRow.button, "the info box row with a tab is a link button")
  eq(Wiki.current().tab, nil, "the page opens on its first tab")
  ok(pv.tabs[1].cur, "drawn on A")
  if boxRow then boxRow.button:Click() end
  eq(Wiki.current().id, 1, "the click stays on the same page")
  eq(Wiki.current().tab, "b", "and picks its tab")
  eq(#Wiki.history(), 1, "no page pushed")
  ok(Comp.view.page.tabs[2].cur, "the B tab is drawn chosen")
  Wiki.refresh()
  eq(Wiki.current().tab, "b", "a refresh keeps the tab")
  ok(Comp.view.page.tabs[2].cur, "and draws it")
  -- the heading link: its click opens page 2 (a history step); back returns to page 1 on tab B; forward again
  local tl = Comp.view.page.titleLinks and Comp.view.page.titleLinks[1]
  ok(tl and tl.kind == "tabPage" and tl.id == 2 and tl.text == "Card", "the heading is drawn as a link")
  if tl then tl.button:Click() end
  eq(Wiki.current().id, 2, "the heading's click opens its page")
  eq(Wiki.current().tab, nil, "on its first tab")
  ok(Wiki.back(), "back")
  eq(Wiki.current().id .. ":" .. tostring(Wiki.current().tab), "1:b", "back returns to page 1 on the tab the link picked")
  ok(Comp.view.page.tabs[2].cur, "drawn so")
  ok(Wiki.forward(), "forward")
  eq(Wiki.current().id, 2, "forward to page 2")
  Wiki.back()
  -- the pooled info box link keeps no stale tab: a page whose row has no tab opens the page, not a tab
  local st = boxRow and WP.linkOf[boxRow.button]
  eq(st and st.tab, "b", "the drawn link's target has the tab")
  for _, x in ipairs(Comp.built.page.pools.link) do
    if x.b == boxRow.button then
      WP.retarget(x.b, x.fs, "x", "tabPage", 3)
      eq(WP.linkOf[x.b].tab, nil, "retargeted without a tab: none kept")
    end
  end
  local n = Wiki.normalise({ title = "T", sections = { { kind = "text", text = "x", titleLink = { kind = "a" } } } })
  eq(n.sections[1].titleLink, nil, "a heading link with no heading is dropped")
  Wiki.unregister("tabPage")
  Comp.toggle(false)
end

-- ---- 2b, 2c. icons and quality --------------------------------------------------------------------------------------
do
  local fileOf = function(spec) local r = WP.icon(spec) return r and (r.file or r.atlas) end
  eq(fileOf("Interface\\Icons\\X"), "Interface\\Icons\\X", "an icon path is itself")
  eq(fileOf(134400), 134400, "a file id is itself")
  eq(fileOf(nil), nil, "no icon: nil")
  eq(fileOf({ spell = 1 }), nil, "a spell the client gives no texture for: nil (a blank square)")
  _G.GetSpellTexture = function(id) return id == 133 and 135812 or nil end
  eq(fileOf({ spell = 133 }), 135812, "a spell's texture from the client")
  _G.GetSpellTexture = function() error("refused") end
  eq(fileOf({ spell = 133 }), nil, "a spell lookup that fails: nil, no error")
  _G.GetSpellTexture = nil
  local realItem = NS.Skin.item
  NS.Skin.item = function(id) return { icon = id == 7 and 133784 or nil } end
  eq(fileOf({ item = 7 }), 133784, "an item's icon through Skin.item")
  eq(fileOf({ item = 8 }), nil, "an item without one: nil")
  NS.Skin.item = function() error("boom") end
  eq(fileOf({ item = 7 }), nil, "an item lookup that fails: nil, no error")
  -- drawn with lookups that fail: blank squares, no error
  Comp.open("demo", 2)
  local pv = Comp.view.page
  ok(pv.titleIcon ~= nil and not pv.titleIcon.found, "a title icon that cannot be found: a blank square")
  NS.Skin.item = realItem
  ok(fileOf({ key = "class:8" }) ~= nil, "a class key through Skin.resolve")
  eq(fileOf({ atlas = "no-such-atlas" }), nil, "an atlas the client lacks: nil")
  Comp.paint()
  pv = Comp.view.page
  eq(#pv.icons, 2, "the two facts with icons each draw one")
  local q2 = WP.qualityInk(2)
  local tc = pv.titleColour
  ok(tc and math.abs(tc[1] - q2[1]) < 1e-6 and math.abs(tc[2] - q2[2]) < 1e-6, "the title in its quality's colour")
  local _, qg = NS.Skin.qualityColour(2)
  ok(math.abs(q2[2] - qg * 0.55) < 1e-6, "quality ink: the game's colour darkened for the paper")
  eq(WP.qualityInk(1), NS.Skin.C.pgText, "common quality: the page's ink")
  eq(WP.qualityInk(nil), nil, "no quality: none")
  local qLink
  for _, lr in ipairs(pv.linkRows) do if lr.quality == 3 then qLink = lr end end
  ok(qLink ~= nil, "a link with a quality")
  eq(WP.linkInk(nil), NS.Skin.C.pgLink, "a link with no quality: the link ink")
  eq(WP.linkInk(3)[3], WP.qualityInk(3)[3], "an item link's ink is its quality's")
  Comp.open("demo", 1)
  local lst = Comp.view.page.lists[1]
  local cols = lst.cols
  eq(cols[1].kind, "icon", "a list column with withIcon gets an icon column in front")
  eq(cols[2].key, "name", "then the column itself")
  ok(cols[2].withIcon == nil and type(cols[2].colour) == "function", "its quality made a colour")
  eq(cols[2].colour({ q = 2 })[2], WP.qualityInk(2)[2], "the row's quality colour")
  local want = WP.icon({ item = 1 })
  eq(cols[1].icon({ id = 1 }), want and want.file or nil, "the row's icon from its item")
  local bad = WP.columns({ { key = "n", withIcon = function() error("x") end } })
  eq(bad[1].icon({}), nil, "an icon function that fails: a blank square")
  eq(WP.columns({ { key = "n" } })[1].key, "n", "columns with neither are left as they are")
  Comp.open("demo", 4)
  eq(#Comp.view.page.icons, 0, "the faction page's own regions draw no icon squares (its list holds them)")
  ok(Comp.view.page.titleIcon ~= nil, "its title has one")
  Comp.open("demo", 5)
  pv = Comp.view.page
  ok(pv.box.portrait ~= nil and pv.box.portrait.size == WP.SIZE.portrait, "the boss's portrait in the info box")
  Comp.open("demo", 3)
  local boxIcons = 0
  for _, ic in ipairs(Comp.view.page.icons) do if ic.size == WP.SIZE.icon then boxIcons = boxIcons + 1 end end
  eq(boxIcons, 1, "an info box row with an icon")
end

-- ---- 2d. the picker -------------------------------------------------------------------------------------------------
do
  Comp.open("demo", 5)
  local pv = Comp.view.page
  eq(#pv.pickers, 1, "the boss page has a floor picker")
  local pk = pv.pickers[1]
  eq(#pk.options, 4, "four floors")
  eq(pk.selected, "1", "the first floor by default")
  ok(pk.options[1].on and not pk.options[2].on, "drawn so")
  eq(pv.maps[1].floor, "1", "the map block shows floor 1")
  local pg = Comp.built.page
  pg:Scroll(30)
  local sc = pg.view.scroll
  pk.options[3].button:Click()
  eq(Wiki.picks().floor, "3", "a click keeps the choice on the page's history entry")
  pv = Comp.view.page
  eq(pv.pickers[1].selected, "3", "the picker shows floor 3")
  eq(pv.maps[1].floor, "3", "and the map block too (the page was built with ctx.picks)")
  eq(pv.scroll, sc, "the page keeps its scroll")
  Wiki.open("demo", 1)
  Wiki.back()
  eq(Comp.view.page.pickers[1].selected, "3", "back returns to the floor chosen")
  local got
  Wiki.register("pk", { section = "dungeons", build = function()
    return { title = "P", sections = { { title = "Floors", kind = "text", text = "x",
      picker = { label = "Floor", options = { { key = 1, label = "Upper" }, { key = 2, label = "Lower" } }, selected = 2,
        onPick = function(k) got = k end } } } }
  end })
  Comp.open("pk")
  local p2 = Comp.view.page.pickers[1]
  eq(p2.selected, 2, "an explicit selected")
  p2.options[1].button:Click()
  eq(got, 1, "onPick is called with the choice")
  Wiki.register("pk", { section = "dungeons", build = function()
    return { title = "P", sections = { { kind = "text", text = "x",
      picker = { options = { "a", "b" }, onPick = function() error("bad pick") end } } } }
  end })
  Wiki.refresh()
  Comp.view.page.pickers[1].options[2].button:Click()
  ok(Comp.shown(), "an onPick that fails is caught")
  eq(Wiki.normalise({ sections = { { kind = "text", picker = { options = {} } } } }).sections[1].picker, nil,
    "a picker with no option is none")
  Wiki.unregister("pk")
end

-- ---- 4. strata and Escape -------------------------------------------------------------------------------------------
do
  Comp.toggle(true)
  local f2 = Comp.frame()
  eq(f2.strata, "DIALOG", "the Compendium is strata DIALOG (above the game's map, HIGH)")
  ok(Comp.view.keys and f2.keyboard == true and f2.propagate == true, "open: it takes the keyboard, every key passed on")
  local key = f2.scripts.OnKeyDown
  ok(key ~= nil, "its own key handler")
  key(f2, "W")
  ok(Comp.shown() and f2.propagate == true, "another key: passed on to the game, the window stays")
  _G.WorldMapFrame:Show()
  key(f2, "ESCAPE")
  ok(not Comp.shown(), "Escape closes the Compendium")
  ok(f2.propagate == false, "and is not passed on (the game's map stays open)")
  ok(_G.WorldMapFrame:IsShown(), "the game's map is still shown")
  _G.WorldMapFrame:Hide()
  Comp.toggle(true)
  _G.InCombatLockdown = function() return true end
  key(f2, "ESCAPE")
  ok(Comp.shown(), "in combat the handler leaves Escape to the game")
  Comp.toggle(false)
  Comp.toggle(true)
  ok(f2.keyboard == false and not Comp.view.keys, "opened in combat: the keyboard stays off")
  _G.InCombatLockdown = nil
  Comp.toggle(false)
  KEYS.refuse = true
  f2.propagate = nil
  Comp.toggle(true)
  ok(f2.keyboard == false, "passing on refused: the keyboard stays off")
  KEYS.refuse = false
  Comp.toggle(false)
  local listed = false
  for _, n2 in ipairs(_G.UISpecialFrames) do if n2 == "KoboldsCompendiumWindow" then listed = true end end
  ok(listed, "its name stays in UISpecialFrames (the fallback)")
end

-- ---- 5. the glyphs ---------------------------------------------------------------------------------------------------
do
  ok(WP.glyphsChosen, "the glyphs were chosen at the first paint")
  eq(WP.glyph("sep"), ">", "the stand-in measures nothing: the plain crumb arrow")
  eq(WP.glyph("dot"), "-", "and the plain dot")
  eq(Comp.built.shutFs.text, "<<", "the tree's fold mark in its plain form")
  local crumbSep = Comp.built.crumbSeps[1]
  eq(crumbSep and crumbSep.text, ">", "the crumbs' arrow")
  eq(WP.safe("a \194\183 b"), "a - b", "a text from the data: the dot swapped")
  WP.glyphsChosen, WP.glyphs = false, {}
  WP.chooseGlyphs(function() return 6 end)
  eq(WP.glyph("sep"), "\226\128\186", "a font that draws the arrow keeps it")
  eq(WP.safe("a \194\183 b"), "a \194\183 b", "and the dot")
  WP.glyphsChosen, WP.glyphs = false, {}
  WP.chooseGlyphs(function(name) if name == "dot" then return 0 end return 7 end)
  eq(WP.glyph("dot"), "-", "a glyph the font does not draw (width 0): the plain form")
  eq(WP.glyph("shut"), "\194\171", "while the others are kept")
  WP.glyphsChosen, WP.glyphs = false, {}
  WP.chooseGlyphs(function() error("no font") end)
  eq(WP.glyph("open"), ">>", "a measure that fails: the plain form")
  WP.glyphsChosen, WP.glyphs = false, {}
  WP.chooseGlyphs(function() return 6 end)
  WP.chooseGlyphs(function() return 0 end)
  eq(WP.glyph("open"), "\194\187", "chosen once: a second measure changes nothing")
end

-- the one window's facade (slice S07, notes/hub-wiki-view.md): with the hub OFF, as every check above ran, the
-- Compendium's names answer for its own frame and no wiki view was registered with Candle's window
do
  ok(NS.Hub == nil or NS.Hub.on() == false, "(the hub is off in this test)")
  ok(NS.WikiView == nil or NS.WikiView.registered ~= true, "hub off: no wiki view registered with Candle's window")
  local keys = {}
  for _, v in ipairs(NS.Window.views()) do keys[#keys + 1] = v.key end
  ok(not ("," .. table.concat(keys, ",") .. ","):find(",wiki,", 1, true), "hub off: the window's views have no \"wiki\" (" .. table.concat(keys, ",") .. ")")
  Comp.toggle(true)
  ok(Comp.frame() ~= nil and Comp.frame() == rawget(_G, Comp.NAME) and Comp.frame() ~= NS.Window.frame(), "hub off: Comp.frame() is the Compendium's own frame")
  ok(Comp.built ~= nil and Comp.built.frame == Comp.frame(), "hub off: Comp.built is that frame's parts")
  ok(NS.WikiView == nil or NS.WikiView.page == nil or Comp.built.page ~= NS.WikiView.page, "hub off: Comp.built.page is not the wiki view's")
  Comp.toggle(false)
end

-- nothing failed unseen: only the errors the tests made on purpose were caught
do
  local expected = { "kaboom", "bad pick" }
  local other = {}
  for _, e in ipairs(caughtLog) do
    local known = false
    for _, w in ipairs(expected) do if e:find(w, 1, true) then known = true end end
    if not known then other[#other + 1] = e end
  end
  ok(#other == 0, "no error caught but the tests' own: " .. table.concat(other, " | "))
end

finish()
