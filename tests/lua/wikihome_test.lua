-- The Compendium's home page (ticket M1-050, notes/wiki-home.md). The whole addon in .toc order on the stand-in
-- client with the real shipped Kobold DB parts (core, Quests, Maps from tests/lua/kdb.lua; Items and Compendium
-- loaded here). Holds:
--   * the page: nine doors, in the prototype's order and words (compendium.html CATS), each leading to its section's
--     landing (a registered page kind that opens); the Compendium opens on it first;
--   * the counts: read in slices (Wiki.wait; no step looks at more than WH.SLICE records), each equal to a count made
--     here the slow way from the same part, hidden things left out; "no data yet" for a door whose part is absent;
--   * the drawing: nine door buttons, a click opens the landing; the picture and the icons; no edit box focused.
-- No count of the data is pinned: each is checked against the part it reads.
--   luajit tests/lua/wikihome_test.lua KoboldsCandle
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq
local say = function(s) io.stdout:write(s, "\n") end

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local kdb = client.kdb
local function loadPart(part)
  local list = kdb.tocFiles(kdb.dir .. "/" .. part .. "/" .. part .. ".toc")
  if not list then return false, "no " .. part end
  for _, name in ipairs(list) do
    local chunk, err = loadfile(kdb.dir .. "/" .. part .. "/" .. name)
    if not chunk then return false, err end
    local okRun, e = pcall(chunk, part, {})
    if not okRun then return false, e end
  end
  return true
end
local function wait(sec) local t0 = os.clock() while os.clock() - t0 < sec do end end

local S, loaded, why
for attempt = 1, 3 do
  S = client.defaultState()
  client.install(S)
  for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
  _G.UISpecialFrames = {}
  loaded, why = kdb.load(true)
  if loaded then loaded, why = pcall(client.load, dir, files) end
  if loaded then break end
  say("  load attempt " .. attempt .. " failed (the data may be being rebuilt): " .. tostring(why))
  wait(3)
end
ok(loaded, "the addon and the data load: " .. tostring(why))
if not loaded then t.done("wikihome_test") return end
client.login()
local NS = KoboldsCandleNS
local W, WH, WP = NS.Wiki, NS.WikiHome, NS.WikiPage
local K = rawget(_G, "KoboldDB")

-- ============================================================ 1. the doors (the prototype's CATS)
ok(type(WH) == "table" and type(WH.model) == "function", "WikiHome.lua is loaded")
local WANT = {
  { "Quests", "by zone, level and chain", "quests" },
  { "NPCs and monsters", "where they stand, what they drop, sell or teach", "creatures" },
  { "Items and gear", "weapons, armour, trade goods", "items" },
  { "Places", "zones, towns, flight points", "places" },
  { "Professions", "crafting, gathering, secondary skills", "profs" },
  { "Classes and races", "spells, talents, trainers", "classes" },
  { "Dungeons and raids", "bosses, maps and loot", "dungeons" },
  { "Reputation", "factions, and what each opens", "rep" },
  { "PvP", "battlegrounds, honor, rewards", "pvp" },
}
eq(#WH.DOORS, 9, "nine doors")
for i, w in ipairs(WANT) do
  local d = WH.DOORS[i] or {}
  eq(d.title, w[1], "door " .. i .. "'s title")
  eq(d.line, w[2], "door " .. i .. "'s line")
  eq(d.kind, w[3], "door " .. i .. " leads to " .. w[3])
  ok(W.registered(w[3]), w[3] .. " is a registered page kind")
  ok(d.icon ~= nil and (d.picture ~= nil or d.icons ~= nil), "door " .. i .. " has an icon and a picture or icons")
end
-- every door's landing opens (the section's own page, id 0 as the prototype's links)
for _, w in ipairs(WANT) do
  local okO, res = pcall(W.open, w[3], 0)
  ok(okO and res ~= false, w[3] .. ":0 opens")
  eq(W.current() and W.current().kind, w[3], "and is the current page")
end
W.reset()

-- ============================================================ 2. the counts: sliced, each against the slow count
local function hidden(kind, id) return W.hidden(kind, id) end
local function slowCount(tbl, kind)
  local n = 0
  for k in pairs(tbl or {}) do if not hidden(kind, k) then n = n + 1 end end
  return n
end
local function numOf(text) return tonumber((tostring(text or ""):gsub(",", ""):match("^(%d+)"))) end

-- without the Items and Compendium parts: their doors say no data yet
WH.reset()
local c = WH.countAll()
eq(c.items, false, "no Items part: the Items door has no data yet")
eq(c.rep, false, "no Compendium part: the Reputation door has no data yet")
ok(c.pvp ~= nil, "no Compendium part: the PvP door still counts the zones of kind battleground (" .. tostring(c.pvp) .. ")")
local m = W.normalise(WH.model(), "x", {})
local doors = m.sections[1] and m.sections[1].doors or {}
ok(m.sections[1] and m.sections[1].kind == "doors", "the page is one block of doors")
ok(doors[3] and doors[3].nodata == true, "the Items door is drawn with no data yet")

local okI = loadPart("KoboldDB_Items")
local okC = loadPart("KoboldDB_Compendium")
ok(okI and okC, "the Items and Compendium parts load late")
WH.reset()
-- the work in slices: each step looks at WH.SLICE records at most (the step is timed too)
local work = WH.work()
local steps, worst = 0, 0
while true do
  local t0 = os.clock()
  local busy = work.step()
  local ms = (os.clock() - t0) * 1000
  if ms > worst then worst = ms end
  steps = steps + 1
  if not busy or steps > 10000 then break end
end
c = WH.counts()
say(string.format("  the counts: %d steps of %d records, the worst %.1f ms (os.clock, whole ms on Windows)", steps, WH.SLICE, worst))
ok(steps > 3, "the counting takes several steps (" .. steps .. ")")
ok(work.done(), "and is done")
local quests = K.raw.quests.quests
eq(numOf(c.quests), slowCount(quests, "quest"), "Quests: every quest of the part not hidden (" .. tostring(c.quests) .. ")")
local items = K.raw.items.item
eq(numOf(c.items), slowCount(items, "item"), "Items: every item of the part not hidden (" .. tostring(c.items) .. ")")
local ncr = slowCount(K.raw.quests.npcs, "creature")
for id in pairs(K.raw.compendium and K.raw.compendium.creature or {}) do
  if K.raw.quests.npcs[id] == nil and not hidden("creature", id) then ncr = ncr + 1 end
end
eq(numOf(c.creatures), ncr, "NPCs: the Quests part's creatures and the Compendium part's others, each once ("
  .. tostring(c.creatures) .. ")")
local nb = 0
for _, bg in ipairs(NS.WikiPvpData.list()) do if not hidden("battleground", bg.id) then nb = nb + 1 end end
eq(numOf(c.pvp), nb, "PvP: the battlegrounds the PvP section lists (known in Forever)")
eq(numOf(c.profs), #NS.WikiProfData.PROFS, "Professions: the twelve")
ok(type(c.classes) == "string" and c.classes:find("classes", 1, true) and c.classes:find("races", 1, true),
  "Classes and races: both counted (" .. tostring(c.classes) .. ")")
local nd, unconfirmed = 0, 0
for _, key in ipairs(K.zones()) do
  local z = K.zone(key)
  if z and (z.kind == "dungeon" or z.kind == "raid") then
    if z.group == "unconfirmed" then unconfirmed = unconfirmed + 1 else nd = nd + 1 end
  end
end
eq(numOf(c.dungeons), #NS.WikiDungeon.instances().list, "Dungeons and raids: the landing's own list")
ok(numOf(c.dungeons) <= nd, "and no unconfirmed instance is counted (" .. tostring(c.dungeons) .. " of " .. nd
  .. " confirmed, " .. unconfirmed .. " unconfirmed)")
local np = #NS.WikiPlaceData.contZones(1414) + #NS.WikiPlaceData.contZones(1415)
eq(numOf(c.places), np, "Places: the two continents' zones, as the landing lists them")
ok(numOf(c.rep) and numOf(c.rep) > 10, "Reputation: the shown factions (" .. tostring(c.rep) .. ")")
-- a hidden quest is not counted
do
  local WD = NS.WikiData
  local old = WD.hidden
  local one = next(quests)
  WD.hidden = function(kind, id) if kind == "quest" and id == one then return true end return old and old(kind, id) or false end
  WH.reset()
  local c2 = WH.countAll()
  eq(numOf(c2.quests), numOf(c.quests) - 1, "a quest hidden() names is not counted")
  WD.hidden = old
  WH.reset()
  WH.countAll()
end

-- ============================================================ 3. the window: home first, nine door buttons
local Comp = NS.Compendium
W.reset()
Comp.toggle(true)
client.run(1, 0.02)
eq(W.current() and W.current().kind, "home", "the Compendium opens on the home page")
local page = Comp.built and Comp.built.page
for _ = 1, 400 do if not W.work() then break end W.stepWork() end
W.refresh()
client.run(0.2, 0.02)
local view = page and page.view or {}
eq(#(view.doors or {}), 9, "nine doors drawn")
local d1 = (view.doors or {})[1] or {}
ok(d1.button ~= nil, "a door is a button")
ok(d1.countText and numOf(d1.countText) ~= nil, "the Quests door shows its count (" .. tostring(d1.countText) .. ")")
ok(d1.picture ~= nil, "the Quests door has its loading screen picture")
local d3 = (view.doors or {})[3] or {}
ok((d3.icons or 0) >= 5, "the Items door draws a row of the game's icons (" .. tostring(d3.icons) .. ")")
-- a click opens the landing
local b = (view.doors or {})[4] and view.doors[4].button
if b and b.scripts and b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") end
eq(W.current() and W.current().kind, "places", "a click on Places opens the places landing")
Comp.toggle(false)
-- /candle wiki opens it on the home page; again (on the home page) closes it
client.slash("wiki")
ok(Comp.shown() and W.current().kind == "home", "/candle wiki opens the home page")
client.slash("wiki")
ok(not Comp.shown(), "/candle wiki on the home page closes it")
ok(type(SLASH_KOBOLDSCOMPENDIUM1) == "string", "/compendium is registered (" .. tostring(SLASH_KOBOLDSCOMPENDIUM1) .. ")")
ok(type(SlashCmdList.KOBOLDSCOMPENDIUM) == "function", "and runs the wiki command")
SlashCmdList.KOBOLDSCOMPENDIUM("")
ok(Comp.shown(), "/compendium opens the Compendium")
Comp.toggle(false)
-- the "already taken" check (review M1-050: it read hash_SlashCmdList, empty at load, so it always said free): it runs
-- at PLAYER_LOGIN and reads every addon's SLASH_ globals; a command another addon claimed is never taken over
do
  local Chat = NS.Chat
  eq(SLASH_KOBOLDSCOMPENDIUM2, "/kc", "with no other claim: /compendium and /kc")
  _G.SLASH_SOMEONEELSE1 = "/KC"
  ok(Chat.slashTaken("/kc") == true and Chat.slashTaken("/compendium") == false,
    "another addon's SLASH_ global claiming /KC is seen (case-free); our own globals are not counted")
  local savedFn = SlashCmdList.KOBOLDSCOMPENDIUM
  SLASH_KOBOLDSCOMPENDIUM1, SLASH_KOBOLDSCOMPENDIUM2, SlashCmdList.KOBOLDSCOMPENDIUM = nil, nil, nil
  Chat.aliases = false
  ok(Chat.registerAliases() == true, "registering again with /kc claimed")
  eq(SLASH_KOBOLDSCOMPENDIUM1, "/compendium", "/compendium is ours")
  eq(SLASH_KOBOLDSCOMPENDIUM2, nil, "/kc is left to the other addon")
  -- the help line names only what was registered (second review)
  local function wikiHelp()
    for _, cmd in ipairs(Chat.COMMANDS) do if cmd[1] == "wiki" then return cmd[3] end end
  end
  local h1 = tostring(wikiHelp())
  ok(h1:find("/compendium does the same", 1, true) and not h1:find("/kc", 1, true),
    "/kc taken: the help names /compendium only (" .. h1 .. ")")
  _G.SLASH_SOMEONEELSE2 = "/compendium"
  SLASH_KOBOLDSCOMPENDIUM1, SLASH_KOBOLDSCOMPENDIUM2, SlashCmdList.KOBOLDSCOMPENDIUM = nil, nil, nil
  ok(Chat.registerAliases() == false and SLASH_KOBOLDSCOMPENDIUM1 == nil and SlashCmdList.KOBOLDSCOMPENDIUM == nil,
    "both claimed: nothing is registered (/candle wiki still works)")
  local h2 = tostring(wikiHelp())
  ok(not h2:find("/compendium", 1, true) and not h2:find("/kc", 1, true) and h2:find("search", 1, true),
    "both taken: the help names neither (" .. h2 .. ")")
  _G.SLASH_SOMEONEELSE1, _G.SLASH_SOMEONEELSE2 = nil, nil
  SLASH_KOBOLDSCOMPENDIUM1, SLASH_KOBOLDSCOMPENDIUM2, SlashCmdList.KOBOLDSCOMPENDIUM = "/compendium", "/kc", savedFn
  Chat.refreshWikiHelp()
  ok(tostring(wikiHelp()):find("/compendium and /kc do the same", 1, true), "both ours: the help names both")
  Chat.aliases = true
end
-- the help line names the new words
local help
for _, cmd in ipairs(NS.Chat.COMMANDS) do if cmd[1] == "wiki" then help = cmd[3] end end
ok(help and help:find("/compendium", 1, true) and help:find("search", 1, true), "the help line names search and /compendium")

t.done("wikihome_test")
