-- Loads the addon exactly as the game would: every file of KoboldsCandle.toc, in its order, against the shared
-- stand-in client, then logs in and runs the commands a player types first. Owned by the planning session.
--   luajit tests/lua/toc_mock.lua KoboldsCandle
local dir = arg[1] or "KoboldsCandle"
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed = 0, 0
local say = function(text) io.stdout:write(text, string.char(10)) end   -- the stand-in takes over print
local function ok(cond, what)
  checks = checks + 1
  if not cond then failed = failed + 1; say("FAIL: " .. what) end
end

-- the .toc's file lines
local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()
ok(#files >= 3, "the .toc lists files")

-- every listed file exists (a missing one is an error in game)
for _, name in ipairs(files) do
  local h = io.open(dir .. "/" .. name, "r")
  ok(h ~= nil, "listed file exists: " .. name)
  if h then h:close() end
end

-- Core before anything that registers a command at load; the kit before the shell; the entry last of the three
local at = {}
for i, name in ipairs(files) do at[name] = i end
local function before(a, b)
  if at[a] and at[b] then ok(at[a] < at[b], a .. " loads before " .. b) end
end
before("DB.lua", "Core.lua"); before("Core.lua", "Chat.lua"); before("Core.lua", "Game.lua")
before("Model.lua", "Chat.lua")
-- the logic, then the game layer and the collectors (PLAN 5b, 5c)
before("Model.lua", "Now.lua"); before("Game.lua", "Goals.lua"); before("Game.lua", "Counts.lua")
before("Game.lua", "Collect.lua"); before("Core.lua", "Alerts.lua")
before("DataChains.lua", "Chains.lua")
before("Chains.lua", "Graph.lua"); before("Graph.lua", "Game.lua"); before("Model.lua", "Where.lua")
before("Where.lua", "Game.lua"); before("View.lua", "Game.lua")
-- the mining sweep (2026-11-16): after the collector, whose saved table it shares
before("Core.lua", "Mine.lua"); before("DB.lua", "Mine.lua"); before("Collect.lua", "Mine.lua")
ok(at["Mine.lua"] ~= nil, "the .toc lists Mine.lua")
-- the window (one since 2026-11-18, notes/standard-window.md): skin, map and pins, the box's logic, the window last
before("Chat.lua", "Skin.lua"); before("Skin.lua", "CandleMap.lua"); before("CandleMap.lua", "Pins.lua")
before("Pins.lua", "Box.lua"); before("Box.lua", "Window.lua"); before("View.lua", "Window.lua")
-- the window split (W1, 2026-11-19): the state, the quest sheet, the panel, then the window and its ways in
before("Box.lua", "State.lua"); before("State.lua", "QuestSheet.lua"); before("QuestSheet.lua", "Panel.lua")
before("Panel.lua", "Window.lua"); before("Window.lua", "WindowEntry.lua")
for _, name in ipairs({ "Skin.lua", "CandleMap.lua", "Pins.lua", "Box.lua", "State.lua", "QuestSheet.lua", "Panel.lua",
  "Window.lua", "WindowEntry.lua" }) do
  ok(at[name] ~= nil, "the .toc lists " .. name)
end
-- the game's own map window (M1 / D1, 2026-11-19): the adapter and button, the marks, the docked panel, after the window
before("WindowEntry.lua", "WorldMap.lua"); before("WorldMap.lua", "WorldMarks.lua")
before("Pins.lua", "WorldMarks.lua"); before("Where.lua", "WorldMarks.lua")
for _, name in ipairs({ "WorldMap.lua", "WorldMarks.lua" }) do ok(at[name] ~= nil, "the .toc lists " .. name) end
-- MAPS (2026-11-19): one model of the marks for both maps (Marks.lua, logic, after View and Where, before both hosts);
-- the side panel on the game's map (WorldPanel.lua) retired
before("View.lua", "Marks.lua"); before("Where.lua", "Marks.lua"); before("Marks.lua", "Window.lua"); before("Marks.lua", "WorldMap.lua")
ok(at["Marks.lua"] ~= nil, "the .toc lists Marks.lua")
ok(at["WorldPanel.lua"] == nil, "the side panel's WorldPanel.lua is not listed")
do
  local h = io.open(dir .. "/WorldPanel.lua", "r")
  ok(h == nil, "and not in the folder: WorldPanel.lua")
  if h then h:close() end
end
for _, gone in ipairs({ "CandleUI.lua", "CandleShell.lua", "QuestTable.lua", "PaneQuest.lua", "PageZones.lua", "PageNow.lua",
  "PageGoals.lua", "PageWeb.lua", "PageSearch.lua", "PageSettings.lua", "CandleEntry.lua", "Kit.lua", "LookTest.lua" }) do
  ok(at[gone] == nil, "the old view's " .. gone .. " is not listed")
  local h = io.open(dir .. "/" .. gone, "r")
  ok(h == nil, "and not in the folder: " .. gone)
  if h then h:close() end
end
-- the map and quest log keys (KEYS, 2026-11-19): after Core and the collectors, before the drawing
ok(at["Keys.lua"] ~= nil, "the .toc lists Keys.lua")
before("Core.lua", "Keys.lua"); before("Chat.lua", "Keys.lua"); before("Keys.lua", "Skin.lua")
-- the tooltip lines (TIPS, 2026-11-19): the index after the logic it reads, the post calls after the game layer
before("View.lua", "TipIndex.lua"); before("Model.lua", "TipIndex.lua"); before("Game.lua", "Tips.lua")
before("TipIndex.lua", "Tips.lua"); before("Core.lua", "Tips.lua")
for _, name in ipairs({ "TipIndex.lua", "Tips.lua" }) do ok(at[name] ~= nil, "the .toc lists " .. name) end
-- 57 on 2026-12-13 once the wiki probe (WikiProbe.lua, M1-032) was removed (notes/wiki-probe.md); 69 the same day with
-- the seven Compendium sections' twelve files (M1-043 to M1-049); 71 with SearchKeys.lua and WikiHome.lua (M1-050);
-- 69 once the survey (Survey.lua) and the terrain probe (TerrainProbe.lua) were removed (M1-055); 82 with the hub's
-- thirteen files (the one window, slice S00, 2026-12-13; notes/hub.md)
-- 88 with the three shelf tabs that draw their own body (HubTab*.lua, 2026-12-14)
-- 89 with WikiMenu.lua, the right-click menu and the wiki key (M1-096, 2026-12-15)
-- 90 with HubGroups.lua, the crowded quest groups (M1-094, 2026-12-15), before Hub.lua
ok(#files == 90, "the .toc lists 90 files (" .. #files .. ")")
-- the hub's nineteen files, the last of the list in this order: all after the window they are parts of; the logic
-- (Hub.lua first: the others read it; it registers the map's page kind with Wiki.lua at load) before the drawing;
-- the two that hold a wiki page after WikiPage.lua. The six of the three shelf tabs that draw their own body
-- (2026-12-14, notes/hub-shelf.md "Bodies") stand between HubBar.lua and HubShelf.lua, each data file before its tab
local HUB_FILES = { "Hub.lua", "HubBarData.lua", "HubShelfData.lua", "HubZoneJob.lua", "HubCardsData.lua", "HubBar.lua",
  "HubTabItemsData.lua", "HubTabItems.lua", "HubTabMonstersData.lua", "HubTabMonsters.lua", "HubTabProfsData.lua",
  "HubTabProfs.lua",
  "HubShelf.lua", "HubCards.lua", "HubMapTools.lua", "HubPicks.lua", "HubSuggest.lua", "HubSidePage.lua", "WikiView.lua",
  "WikiMenu.lua" } -- the right-click menu and the wiki key, last (M1-096, 2026-12-15; notes/wiki-menu.md)
for i, name in ipairs(HUB_FILES) do
  ok(at[name] ~= nil, "the .toc lists " .. name)
  ok(at[name] == #files - #HUB_FILES + i, name .. " is file " .. (#files - #HUB_FILES + i) .. " of the .toc (" .. tostring(at[name]) .. ")")
  before("Window.lua", name); before("WikiHome.lua", name)
  if name ~= "Hub.lua" then before("Hub.lua", name) end
end
before("Wiki.lua", "Hub.lua"); before("State.lua", "Hub.lua"); before("WikiMap.lua", "Hub.lua")
before("WikiPage.lua", "WikiView.lua"); before("WikiPage.lua", "HubSidePage.lua")
before("HubBarData.lua", "HubBar.lua"); before("HubShelfData.lua", "HubShelf.lua"); before("HubCardsData.lua", "HubCards.lua")
before("HubZoneJob.lua", "HubShelf.lua"); before("WikiList.lua", "HubShelf.lua"); before("Skin.lua", "HubBar.lua")
for _, p in ipairs({ { "HubTabItemsData.lua", "HubTabItems.lua" }, { "HubTabMonstersData.lua", "HubTabMonsters.lua" },
  { "HubTabProfsData.lua", "HubTabProfs.lua" } }) do
  before(p[1], p[2]); before(p[2], "HubShelf.lua"); before("HubShelfData.lua", p[1]); before("HubZoneJob.lua", p[1])
  before("Skin.lua", p[2])
end
for _, gone in ipairs({ "Survey.lua", "TerrainProbe.lua" }) do
  ok(at[gone] == nil, "the .toc no longer lists " .. gone .. " (M1-055)")
  local h = io.open(dir .. "/" .. gone, "r")
  ok(h == nil, "and not in the folder: " .. gone)
  if h then h:close() end
end
before("SearchKeys.lua", "SearchView.lua"); before("Wiki.lua", "WikiHome.lua"); before("WikiProf.lua", "WikiHome.lua")
before("WikiClassData.lua", "WikiHome.lua")
do -- the count said in three places agrees: the .toc's header comment and CLAUDE.md's sentence
  local said
  for line in io.lines(dir .. "/KoboldsCandle.toc") do said = said or tonumber(line:match("^# (%d+) files")) end
  ok(said == #files, "the .toc's header says " .. tostring(said) .. " files (" .. #files .. " listed)")
  local h = io.open(dir .. "/../CLAUDE.md", "r")
  local md = h and h:read("*a") or ""
  if h then h:close() end
  local n = tonumber(md:match("The `%.toc` lists (%d+) files"))
  ok(n == #files, "CLAUDE.md says the .toc lists " .. tostring(n) .. " files (" .. #files .. " listed)")
  local seen, dup = {}, {}
  for _, name in ipairs(files) do if seen[name] then dup[#dup + 1] = name end seen[name] = true end
  ok(#dup == 0, "no file listed twice (" .. table.concat(dup, ", ") .. ")")
end
-- the Compendium's sections (M1-043 to M1-049): each data companion before its page; all after the frame and the
-- creature and item pages (notes/wiki.md)
for _, p in ipairs({ { "WikiFactionData.lua", "WikiFaction.lua" }, { "WikiDungeon.lua" }, { "WikiQuest.lua" },
  { "WikiPvpData.lua", "WikiPvp.lua" }, { "WikiPlaceData.lua", "WikiPlace.lua" }, { "WikiClassData.lua", "WikiClass.lua" },
  { "WikiProfData.lua", "WikiProf.lua" } }) do
  for _, name in ipairs(p) do
    ok(at[name] ~= nil, "the .toc lists " .. name)
    before("Compendium.lua", name); before("WikiItem.lua", name)
  end
  if p[2] then before(p[1], p[2]) end
end
ok(at["WikiProbe.lua"] == nil, "the .toc no longer lists the removed wiki probe")
-- the Compendium's map (M1-036): after the map window's adapter, the dungeon lists, the map widget and the Compendium
before("WorldMap.lua", "WikiMap.lua"); before("Dungeon.lua", "WikiMap.lua"); before("CandleMap.lua", "WikiMap.lua")
before("Compendium.lua", "WikiMap.lua"); ok(at["WikiMap.lua"] ~= nil, "the .toc lists WikiMap.lua")
-- the Compendium's page facts (M1-037): logic only, before the Compendium's pages that will ask it
before("WikiList.lua", "WikiData.lua"); before("WikiData.lua", "Wiki.lua"); ok(at["WikiData.lua"] ~= nil, "the .toc lists WikiData.lua")
-- the Compendium's list widget (M1-034): after the kit it draws with
before("Skin.lua", "WikiList.lua"); ok(at["WikiList.lua"] ~= nil, "the .toc lists WikiList.lua")
-- the Compendium (M1-035): its logic, the page drawing (needs WikiList), the window (needs both)
before("WikiList.lua", "Wiki.lua"); before("Wiki.lua", "WikiPage.lua"); before("WikiPage.lua", "Compendium.lua")
ok(at["Compendium.lua"] ~= nil, "the .toc lists Compendium.lua")
-- the detailed map's arithmetic (P2-031 step 3): logic, before the map widget that draws from it
before("Terrain.lua", "CandleMap.lua"); before("DB.lua", "Terrain.lua"); ok(at["Terrain.lua"] ~= nil, "the .toc lists Terrain.lua")
-- "Getting there" (P2-035): logic, after the data reader, before the env and the pages that ask it
before("DB.lua", "Travel.lua"); before("Travel.lua", "Game.lua"); before("Travel.lua", "Box.lua"); before("Travel.lua", "SearchView.lua")
ok(at["Travel.lua"] ~= nil, "the .toc lists Travel.lua")
before("Skin.lua", "Filters.lua"); before("Query.lua", "Filters.lua"); ok(at["Filters.lua"] ~= nil, "the .toc lists Filters.lua")
-- All quests (wave C, TABLE): after the window and the panel it registers with and reads
before("Window.lua", "TableView.lua"); before("Query.lua", "TableView.lua"); before("Panel.lua", "TableView.lua")
ok(at["TableView.lua"] ~= nil, "the .toc lists TableView.lua")
-- the Search view (wave C, SEARCH): after the window it registers with, and after Now / Where / Box it reads
before("Window.lua", "SearchView.lua"); before("Now.lua", "SearchView.lua"); ok(at["SearchView.lua"] ~= nil, "the .toc lists SearchView.lua")
-- names in the client's language (wave C, LANG): after the game layer and the collector, before every view
before("Game.lua", "Names.lua"); before("Collect.lua", "Names.lua"); before("Names.lua", "Skin.lua")
before("Names.lua", "Panel.lua"); before("Names.lua", "Window.lua"); ok(at["Names.lua"] ~= nil, "the .toc lists Names.lua")
before("WorldMarks.lua", "MiniMarks.lua"); ok(at["MiniMarks.lua"] ~= nil, "the .toc lists MiniMarks.lua")
before("Window.lua", "People.lua"); before("Skin.lua", "People.lua"); ok(at["People.lua"] ~= nil, "the .toc lists People.lua")
-- the dungeon probe and map (wave B, DUNGEON): after the window, whose map layers it registers with
before("Window.lua", "Dungeon.lua"); ok(at["Dungeon.lua"] ~= nil, "the .toc lists Dungeon.lua")
-- the settings panel (wave C, SETTINGS): after every file whose switches it shows
before("Dungeon.lua", "Settings.lua"); ok(at["Settings.lua"] ~= nil, "the .toc lists Settings.lua")
-- the wave A merge: Window and WorldMap listen to Game.onTrack at load (the tracked change repaints both maps' marks)
before("Game.lua", "Window.lua"); before("Game.lua", "WorldMap.lua")
-- the header comment names every file the .toc lists (the logic files between Rules.lua and View.lua as a range)
do
  local head = {}
  for line in io.lines(dir .. "/KoboldsCandle.toc") do if line:match("^#") then head[#head + 1] = line end end
  local text = table.concat(head, "\n")
  local missing = {}
  for _, name in ipairs(files) do
    local inRange = at["Rules.lua"] and at["View.lua"] and at[name] >= at["Rules.lua"] and at[name] <= at["View.lua"]
    local base = name:gsub("%.lua$", "")
    if not inRange and not text:find("%f[%w]" .. base .. "%f[^%w]") then missing[#missing + 1] = name end
  end
  ok(#missing == 0, "the .toc's header comment names every file (" .. table.concat(missing, ", ") .. ")")
  ok(not text:find("\n# Marks.lua", 1, true), "no file is described outside the numbered list")
end

-- Kobold DB step 1 (2026-11-17): the data is the shared database addon, two folders the game loads first because
-- the .toc names them (## Dependencies). Each folder's .toc lists files that exist; the quest part depends on the
-- core; loading follows that order: KoboldDB, KoboldDB_Quests, then Candle (client.load does it, tests/lua/kdb.lua).
local kdb = client.kdb
local deps = select(2, kdb.tocFiles(dir .. "/KoboldsCandle.toc")) or {}
ok(table.concat(deps, ",") == "KoboldDB,KoboldDB_Quests", "the .toc depends on KoboldDB and KoboldDB_Quests (" .. table.concat(deps, ",") .. ")")
for _, name in ipairs(files) do ok(not kdb.MOVED[name], "the .toc no longer lists the moved data file " .. name) end
local order = {}
for _, part in ipairs(deps) do
  local pfiles, pdeps = kdb.tocFiles(kdb.dir .. "/" .. part .. "/" .. part .. ".toc")
  ok(pfiles ~= nil, part .. ".toc exists in " .. kdb.dir)
  for _, d in ipairs(pdeps or {}) do ok(order[d] ~= nil, part .. " loads after its dependency " .. d) end
  order[part] = #order + 1
  for _, name in ipairs(pfiles or {}) do
    local h = io.open(kdb.dir .. "/" .. part .. "/" .. name, "r")
    ok(h ~= nil, part .. ": listed file exists: " .. name)
    if h then h:close() end
  end
end

client.install()
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.KoboldDB = nil
local loaded, err = pcall(client.load, dir, files)
ok(loaded and type(_G.KoboldDB) == "table" and _G.KoboldDB.api == 1 and _G.KoboldDB.part("Quests") ~= nil,
  "the data addon loaded first (KoboldDB api " .. tostring(_G.KoboldDB and _G.KoboldDB.api) .. ", Quests part)")
ok(loaded, "every file loads in .toc order: " .. tostring(err))
local logged, err2 = pcall(client.login)
ok(logged, "login runs: " .. tostring(err2))

local NS = _G.KoboldsCandleNS
ok(type(NS) == "table", "the namespace exists")
ok(NS.DB and NS.DB.source == "KoboldDB" and #NS.DB.questIds() > 5000, "DB.lua reads the data addon (" .. tostring(NS.DB and NS.DB.source) .. ")")
ok(type(NS.DataChains) == "table" and type(NS.DataMaps) == "table", "NS.DataChains and NS.DataMaps are handed on by DB.lua")
for _, m in ipairs({ "Rules", "Xp", "Labels", "Chains", "Model", "Game", "View", "Skin", "Box", "State", "QuestSheet", "Panel",
  "Window", "WorldMap", "WorldMarks", "Marks", "Keys", "TipIndex", "Tips" }) do
  ok(type(NS[m]) == "table", "NS." .. m .. " is set")
end
for _, m in ipairs({ "UI", "Kit", "Look", "QuestTable", "QuestPane", "Zones", "Web", "PageNow", "GoalsPage", "PageSearch",
  "PageSettings", "WIN", "shellCommands" }) do
  ok(NS[m] == nil, "NS." .. m .. " (the old view) is gone")
end
ok(NS.WorldPanel == nil, "NS.WorldPanel (the retired side panel) is gone")
ok(type(NS.command) == "function" and type(NS.env) == "function", "Core and Game provide their contract")

-- what a player types first; none may raise
for _, words in ipairs({ "", "", "help", "count", "zone" }) do
  local ran, e = pcall(client.slash, words)
  ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
end
local ticked, e3 = pcall(client.tick, 12)
ok(ticked, "timers run: " .. tostring(e3))

-- the second wave's modules, when their files are listed
for file, name in pairs({ ["Now.lua"] = "Now", ["Counts.lua"] = "Counts", ["Goals.lua"] = "Goals",
  ["Collect.lua"] = "Collect", ["CandleMap.lua"] = "Map", ["Pins.lua"] = "Pins", ["DataChains.lua"] = "DataChains",
  ["Graph.lua"] = "Graph", ["Where.lua"] = "Where", ["Mine.lua"] = "Mine" }) do
  if at[file] then ok(type(NS[name]) == "table", "NS." .. name .. " is set by " .. file) end
end

-- /candle alone opens and closes the window (the old window's pages went on 2026-11-18)
local ranW = pcall(client.slash, "")
ok(ranW, "/candle opens the window")
for _, words in ipairs({ "goals", "goal 788", "goal remove 788", "pins", "find boar", "chain 788",
  "copy 788", "quest 788", "minimap off", "minimap on", "minimap", "look find boar", "keys", "keys both",
  "keys off", "keys quest", "keys quest off" }) do
  local ran, e = pcall(client.slash, words)
  ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
end
-- the mining sweep: its words run, a sweep over the whole shipped list starts, moves on frames and stops; the
-- collector's table then holds readings and DB still answers
if at["Mine.lua"] then
  for _, words in ipairs({ "mine status", "mine rate 50", "mine" }) do
    local ran, e = pcall(client.slash, words)
    ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
  end
  ok(NS.Mine.running() == true, "a sweep is running over the shipped quest list")
  local swept, e6 = pcall(client.run, 3)
  ok(swept, "three seconds of frames with a sweep running: " .. tostring(e6))
  local ran, e7 = pcall(client.slash, "mine stop")
  ok(ran and NS.Mine.running() == false, "/candle mine stop stops it: " .. tostring(e7))
  local c = _G.KoboldsCandleDB.collect
  local n = 0
  for _ in pairs(type(c.mined) == "table" and c.mined or {}) do n = n + 1 end
  ok(type(c.mine) == "table" and c.mine.read == n and c.mine.done == false, "the summary counts what was read (" .. n .. ")")
  ok(n >= 1 and n <= 150, "at most 50 a second were read in three seconds (" .. n .. ")")
  local ranQ, q = pcall(NS.DB.quest, 788, "H")
  ok(ranQ and type(q) == "table", "DB.quest still answers with mined readings saved")
  pcall(client.slash, "mine rate 10")
end
-- the window: /candle and /candle look open it, the marks switch answers; the old words are gone
do
  ok(type(NS.Skin) == "table" and type(NS.Window) == "table", "NS.Skin and NS.Window are set")
  local wf = NS.Window.frame()
  ok(type(wf) == "table" and wf:IsShown() == true, "/candle opened the window")
  pcall(client.slash, "")
  ok(wf:IsShown() ~= true, "/candle closes it again")
  for _, words in ipairs({ "look", "look zone", "look quest 788", "look more on", "look more off", "look print",
    "look help", "marks glyph", "marks art", "marks", "look" }) do
    local ran, e = pcall(client.slash, words)
    ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
  end
  ok(wf:IsShown() ~= true, "the window is closed again after /candle look twice")
  ok(_G.KoboldsCandleDB.collect.look == nil, "no look record is saved (collect.look removed by M1-055)")
  -- the other ways in: the key binding and the addon compartment call the same toggle
  ok(type(_G.KoboldsCandle_Toggle) == "function" and type(_G.KoboldsCandle_OnCompartmentClick) == "function",
    "the key binding's and the compartment's functions exist")
  _G.KoboldsCandle_Toggle()
  ok(wf:IsShown() == true, "the key binding opens the window")
  _G.KoboldsCandle_OnCompartmentClick()
  ok(wf:IsShown() ~= true, "the compartment click closes it")
  -- removed words answer "unknown command", and the help lists only what exists
  for _, gone in ipairs({ "look3", "tab", "window", "size", "skin", "ui", "search", "web", "print",
    "collect", "survey", "icons", "lang" }) do
    client.chat = {}
    pcall(client.slash, gone)
    ok(client.said("unknown command") ~= nil, "/candle " .. gone .. " is gone")
  end
  client.chat = {}
  pcall(client.slash, "help")
  local help = table.concat(client.chat, "\n")
  for _, want in ipairs({ "/candle - open or close the window", "/candle look", "/candle marks", "/candle pins",
    "/candle mine", "/candle quest", "/candle minimap", "/candle keys" }) do
    ok(help:find(want, 1, true) ~= nil, "the help lists " .. want)
  end
  for _, gone in ipairs({ "/candle icons", "/candle collect", "/candle survey", "/candle lang", "terrain probe" }) do
    ok(help:find(gone, 1, true) == nil, "the help no longer lists " .. gone .. " (M1-055)")
  end
  -- (the removed word is "tab" alone: /candle table, wave C TABLE, is a word of its own)
  ok(not help:find("look3", 1, true) and not help:find("/candle tab%f[^%w]"), "the help does not list removed words")
  -- the game's own map window (M1 / D1): its words run on the shared stand-in's map window
  for _, words in ipairs({ "map", "map spots off", "map spots on", "map off", "map on", "map button 20 -20",
    "map button reset" }) do
    local ran, e = pcall(client.slash, words)
    ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
  end
  ok(help:find("/candle map", 1, true) ~= nil and help:find("/candle panel", 1, true) == nil,
    "the help lists /candle map, and no longer /candle panel (the side panel is retired)")
  -- the tooltip lines (TIPS): the words run and the help lists them
  for _, words in ipairs({ "tips off", "tips on", "tips" }) do
    local ran, e = pcall(client.slash, words)
    ok(ran, "/candle " .. words .. " runs: " .. tostring(e))
  end
  ok(help:find("/candle tips", 1, true) ~= nil, "the help lists /candle tips")
end
-- nothing the addon said was an error it caught and printed (Core prints "could not start", pages print their error)
if type(client.chat) == "table" then
  local lines = client.chat
  local bad = 0
  for _, line in ipairs(type(lines) == "table" and lines or {}) do
    local text = tostring(line)
    if text:find("could not start", 1, true) or text:find("attempt to", 1, true) or text:find("stack traceback", 1, true) then
      bad = bad + 1
      if bad <= 5 then say("  said: " .. text) end
    end
  end
  ok(bad == 0, "no caught error was printed in chat (" .. bad .. ")")
end

-- a reload keeps the saved table and loads again
local again, e4 = pcall(function() client.reload(); client.load(dir, files); client.login() end)
ok(again, "a reload loads again: " .. tostring(e4))
ok(type(_G.KoboldsCandleDB) == "table", "the saved table survives a reload")

-- the reputation pages (M1-047): the facts before the page kind, both after the frame (Wiki.lua) and the item page
ok(at["WikiFactionData.lua"] ~= nil and at["WikiFaction.lua"] ~= nil, "the .toc lists WikiFactionData.lua and WikiFaction.lua")
before("Wiki.lua", "WikiFactionData.lua"); before("WikiFactionData.lua", "WikiFaction.lua"); before("WikiItem.lua", "WikiFaction.lua")
ok(type(_G.KoboldsCandleNS.WikiFaction) == "table" and _G.KoboldsCandleNS.Wiki.registered("faction") ~= nil,
  "the faction page kind is registered at load")

-- the class and race pages (M1-049): the facts before the page kinds, both after the frame and the item page (the
-- Items tab words an item's kind with WikiItem's tables)
ok(at["WikiClassData.lua"] ~= nil and at["WikiClass.lua"] ~= nil, "the .toc lists WikiClassData.lua and WikiClass.lua")
before("Wiki.lua", "WikiClassData.lua"); before("WikiClassData.lua", "WikiClass.lua"); before("WikiItem.lua", "WikiClass.lua")
ok(type(_G.KoboldsCandleNS.WikiClass) == "table" and _G.KoboldsCandleNS.Wiki.registered("class") ~= nil
  and _G.KoboldsCandleNS.Wiki.registered("race") ~= nil and _G.KoboldsCandleNS.Wiki.registered("classes") ~= nil,
  "the class, race and Classes and races page kinds are registered at load")

-- the profession pages (M1-045): the facts before the page kinds, both after the frame and the item page
ok(at["WikiProfData.lua"] ~= nil and at["WikiProf.lua"] ~= nil, "the .toc lists WikiProfData.lua and WikiProf.lua")
before("Wiki.lua", "WikiProfData.lua"); before("WikiProfData.lua", "WikiProf.lua"); before("WikiItem.lua", "WikiProf.lua")
ok(type(_G.KoboldsCandleNS.WikiProf) == "table" and _G.KoboldsCandleNS.Wiki.registered("profession") ~= nil
  and _G.KoboldsCandleNS.Wiki.registered("profs") ~= nil, "the profession and Professions page kinds are registered at load")

-- the hub (the one window, slice S00): every one of its thirteen files sets its table at load, the map's page kind
-- is in Wiki's registry, and the hub is OFF until someone switches it on (nothing a player sees changes)
do
  local N = _G.KoboldsCandleNS
  for _, m in ipairs({ "Hub", "HubBarData", "HubShelfData", "HubZoneJob", "HubCardsData", "HubBar", "HubShelf", "HubCards",
    "HubMapTools", "HubPicks", "HubSuggest", "HubSidePage", "WikiView" }) do
    ok(type(N[m]) == "table", "NS." .. m .. " is set at load")
  end
  ok(type(N.Hub) == "table" and N.Wiki.registered("hub") ~= nil, "the map's page kind (hub) is registered at load")
  ok(type(N.Hub) == "table" and N.Hub.on() == false, "the hub is off by default")
  local cur = N.Wiki.current()
  ok(cur == nil or cur.kind ~= "hub", "nothing put the map on the Compendium's history while the hub is off")
  -- the wiki view registers late (the one-window plan's review, MF2): with the hub off the window's views are today's
  if type(N.Window) == "table" and type(N.Window.views) == "function" then
    local keys = {}
    for _, v in ipairs(N.Window.views()) do keys[#keys + 1] = tostring(v.key) end
    local list = "," .. table.concat(keys, ",") .. ","
    ok(not list:find(",wiki,", 1, true), "no \"wiki\" view is registered with the window while the hub is off (" .. table.concat(keys, ",") .. ")")
  end
  ok(type(N.WikiView) == "table" and type(N.WikiView.register) == "function", "NS.WikiView.register is there for Hub.lua to ask")
  -- the shelf's mob and npc tabs use the zone page's own column lists (MF6)
  if type(N.HubShelfData) == "table" and N.HubShelfData.STUB and type(N.WikiPlace) == "table" then
    ok(N.HubShelfData.model(nil, nil, "mob").columns == N.WikiPlace.CREATURE_COLUMNS
      and N.HubShelfData.model(nil, nil, "npc").columns == N.WikiPlace.PEOPLE_COLUMNS,
      "the shelf's mob and npc columns are WikiPlace's own lists")
  end
  -- the journey with the whole addon and the real window: the switch on, a page, the map, Back, the switch off.
  -- Nothing raises, nothing caught is said in chat, and while WikiView.lua is a stub (it registers no view) the
  -- window refuses the wiki view: its views are the same after as before, and Hub.go to a page answers false.
  if type(N.Window) == "table" and type(N.Window.views) == "function" and type(N.Hub) == "table" then
    local function viewKeys()
      local keys = {}
      for _, v in ipairs(N.Window.views()) do keys[#keys + 1] = tostring(v.key) end
      return table.concat(keys, ",")
    end
    local stub = type(N.WikiView) == "table" and N.WikiView.STUB == true
    local keysBefore = viewKeys()
    client.chat = {}
    N.Wiki.reset()
    local ran, why = pcall(function()
      ok(N.Hub.set(true) == true and N.Hub.on() == true and N.settings().hub == true, "the hub switched on: settings.hub is true")
      local went = N.Hub.go("creature", 1)
      local cur = N.Wiki.current()
      ok(cur ~= nil and cur.kind == "creature", "Hub.go to a page moves the one history")
      if stub then
        ok(went == false and N.Window.state.view ~= "wiki", "the wiki view is a stub: the window refuses it and Hub.go answers false")
        ok(viewKeys() == keysBefore, "the hub on with the stub: the window's views are the same as before")
        ok(N.Hub.back() == false, "Back to that page: refused the same way")
      else
        ok(went == true and N.Window.state.view == "wiki", "the window shows the wiki view")
      end
      ok(N.Hub.go("hub") == true and N.Window.state.view == "zone" and N.Wiki.current().kind == "hub", "Hub.go(\"hub\"): the window shows its map, the map is an entry of the history")
      ok(N.Hub.where() == "hub" and N.Hub.canBack() == true, "on the map with a page behind: Back is lit")
      N.Hub.back()
      ok(N.Wiki.current().kind == "creature", "Back moves the history to the page")
      ok(N.Hub.set(false) == false and N.Hub.on() == false and N.settings().hub == false, "the hub switched off again")
      if stub then ok(viewKeys() == keysBefore, "after the switch went on and off: the window's views are the same as before (" .. viewKeys() .. ")") end
      ok(N.Hub.go("hub") == true and N.Wiki.current().kind == "creature", "the hub off: Hub.go(\"hub\") shows the window's map and leaves the history alone")
    end)
    ok(ran, "the hub's journey runs with the whole addon: " .. tostring(why))
    N.Wiki.reset()
    if type(N.Window.toggle) == "function" then pcall(N.Window.toggle, false) end
    local bad = 0
    for _, line in ipairs(client.chat) do
      local text = tostring(line)
      if text:find("attempt to", 1, true) or text:find("stack traceback", 1, true) or text:find("the hub", 1, true) then bad = bad + 1 say("  said: " .. text) end
    end
    ok(bad == 0, "the hub's journey said no caught error in chat (" .. bad .. ")")
  end
end

say(("toc_mock: %d files, %d checks, %d failed"):format(#files, checks, failed))
os.exit(failed == 0 and 0 or 1)
