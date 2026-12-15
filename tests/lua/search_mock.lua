-- The Search view (KoboldsCandle/SearchView.lua, wave C SEARCH, notes/searchview.md) against the shared stand-in
-- client and the real shipped data, as a Horde character. The shell's view host (NS.Window.view, openQuest,
-- openZone: SHELL's contract, not in this tree yet) is stood in before the file loads.
-- Pins: folding and the match order; the index in slices (never more than SV.BUDGET quests a slice, Now.index
-- with a budget, "building the index" until whole, the search run again when ready); the four groups and their
-- order; "Show all"; a quest, person, item and zone line's click; a person and an item unfolded; the item's game
-- tooltip; nothing found; too few letters; the debounce; a click's error caught; without the shell: /candle find.
--   luajit tests/lua/search_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local out = function(text) io.stdout:write(text, "\n") end   -- the stand-in takes over print

local t = { n = 0, fails = 0 }
local function ok(cond, name)
  t.n = t.n + 1
  if not cond then t.fails = t.fails + 1; out("FAIL: " .. tostring(name)) end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function tocFiles()
  local files = {}
  for line in io.lines(dir .. "/KoboldsCandle.toc") do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  return files
end
local all = tocFiles()
local listed = false
for _, f in ipairs(all) do if f == "SearchView.lua" then listed = true end end
ok(listed, "the .toc lists SearchView.lua")

-- ============================================================ 1. load with a stand-in shell
-- Every file loads in .toc order; just before SearchView.lua the real shell's view host is replaced by a stand-in
-- that records, and the real NS.Names is taken away (sections 2 to 4 are the search without the client's names;
-- section 4 stands Names in; wavec_mock.lua runs the real ones together).
local S = client.install()
S.player.side = "Horde"
local views, opened = {}, {}
client.loadAround(dir, all, "SearchView.lua", function(NS0)
  local W0 = NS0.Window
  W0.registerView = function(def) views[#views + 1] = def end    -- SHELL's plain function (Window.view is a table)
  W0.openQuest = function(id) opened[#opened + 1] = "quest " .. tostring(id) end
  W0.openZone = function(key, at) opened[#opened + 1] = "zone " .. tostring(key) .. (at and (" at " .. tostring(at.x) .. "," .. tostring(at.y)) or "") end
  NS0.Names = nil
end)
client.login()
local NS = KoboldsCandleNS
local W = NS.Window
local SV = NS.SearchView
ok(type(SV) == "table", "SearchView loads")
eq(#views, 1, "one view registered with the shell")
local def = views[1] or {}
eq(def.key, "search", "its key"); eq(def.title, "Search", "its title"); eq(def.order, 90, "its order")
ok(def.search == true, "it is the view a typed search shows")
for _, k in ipairs({ "build", "layout", "paint", "onShow", "onHide" }) do ok(type(def[k]) == "function", "the view has " .. k) end
ok(SV.registered == true, "SV.registered")

local env = NS.env()
eq(env.side, "H", "the character is Horde")

-- ============================================================ 2. folding and the order of matches
eq(SV.fold("Th\195\169 D\195\169fias   Brotherhood"), "the defias brotherhood", "accents and spaces folded")
eq(SV.fold("Mag\226\128\153har"), "mag'har", "a curly apostrophe folds to '")
eq(SV.fold("\195\134ther \195\159"), "aether ss", "two-letter folds")
eq(SV.score("scarlet monastery", "scarlet monastery"), 0, "exact")
eq(SV.score("scarlet monastery", "scar"), 1, "the name starts with it")
eq(SV.score("into the scarlet monastery", "scar"), 2, "a word starts with it")
eq(SV.score("nightscarlet", "scar"), 3, "inside a word")
eq(SV.score("the scarlet monastery", "monastery scarlet"), 4, "every word, apart")
eq(SV.score("the scarlet monastery", "zebra"), nil, "no match")

-- ============================================================ 3. the index in slices
local queue = {}
local realAfter = NS.after
NS.after = function(_, fn) queue[#queue + 1] = fn return true end
local function frame() local now = queue; queue = {}; for _, fn in ipairs(now) do fn() end return #now end
local budgets, nowCalls = {}, 0
local realIndex = NS.Now.index
NS.Now.index = function(side, start, budget) nowCalls = nowCalls + 1; budgets[#budgets + 1] = budget return realIndex(side, start, budget) end
NS.Now.reset(); SV.reset()
ok(not SV.ready("H"), "the index is not built before first use")
local res0 = SV.query("scarlet", env)
ok(res0.building == true, "a search before the index is whole says it is building")
local readyCalls = 0
SV.build("H", function() readyCalls = readyCalls + 1 end)
ok(not SV.ready("H"), "one slice is not the whole index")
local frames = 0
while #queue > 0 and frames < 1000 do frame(); frames = frames + 1 end
local ids = #NS.Now.allIds()
ok(SV.ready("H"), "the index is whole after the slices")
eq(readyCalls, 1, "onReady ran once")
ok(frames >= math.floor(ids / SV.BUDGET) - 1, "built over many frames (" .. frames .. " for " .. ids .. " quests)")
ok(SV.stats.most > 0 and SV.stats.most <= SV.BUDGET, "never more than SV.BUDGET quests a slice (" .. SV.stats.most .. ")")
eq(nowCalls, 0, "Now.index is not used: the search keeps its own person / item index in the same walk (V5)")
NS.Now.index = realIndex
NS.after = realAfter

-- ============================================================ 4. the search
local res = SV.query("scarlet", env)
ok(not res.building and not res.short, "scarlet is searched")
for _, g in ipairs({ "quests", "people", "items", "zones" }) do
  ok(#res[g] <= SV.CAP, g .. ": only the first " .. SV.CAP .. " rows are made by the search (" .. #res[g] .. ")")
  SV.rows(res, g)                                   -- the rest of the listed rows, as "Show all" makes them
  eq(#res[g], res.listed[g], g .. ": every listed row made on asking")
end
for _, g in ipairs({ "quests", "people", "items", "zones" }) do
  ok(res.found[g] > 0, "scarlet finds " .. g .. " (" .. res.found[g] .. ")")
  local last = -2
  local sorted = true
  for _, r in ipairs(res[g]) do if r.score < last then sorted = false end last = r.score end
  ok(sorted, g .. " are in match order")
end
local zoneWords = {}
for _, z in ipairs(res.zones) do zoneWords[z.name] = SV.zoneRow(z, env).word end
eq(zoneWords["Scarlet Monastery"], "dungeon", "Scarlet Monastery is a dungeon")
-- the 14 unconfirmed instances' zones left the data with M1-040 (2026-12-13): checked only while the data has it
if zoneWords["Scarlet Enclave"] ~= nil then
  eq(zoneWords["Scarlet Enclave"], "unconfirmed raid", "Scarlet Enclave is an unconfirmed raid")
end
ok(res.hidden > 0, "quests of the other faction are left out and counted (" .. res.hidden .. ")")
for _, r in ipairs(res.quests) do
  local q = NS.DB.quest(r.id, "H")
  if q.side and q.side ~= "H" then ok(false, "an Alliance quest listed: " .. r.id) break end
end
local ex = SV.query("The Scarlet Crusade", env)
ok(ex.quests[1] and ex.quests[1].score == 0, "an exact name comes first")
ok(#ex.quests > 1, "an exact name does not hide the others that contain it (" .. #ex.quests .. ")")
local byId = SV.query("354", env)
eq(byId.quests[1] and byId.quests[1].id, 354, "a quest id typed finds that quest")
ok(SV.query("sc", env).short == true, "two letters: no search")
ok(SV.query("  s ", env).short == true, "one letter: no search")
local none = SV.query("zqxjvw", env)
eq(SV.total(none), 0, "nonsense finds nothing")
local acc = SV.query("sc\195\162rlet", env)       -- the Defias quests are the Alliance's: a Horde name
ok(acc.found.quests > 0, "an accented text finds the plain names (" .. acc.found.quests .. ")")
local apart = SV.query("monastery scarlet", env)
local hitSM = false
for _, z in ipairs(apart.zones) do if z.name == "Scarlet Monastery" then hitSM = z.score == 4 end end
ok(hitSM, "the words of a text apart still find the zone")

-- the people: roles and places
local p1 = res.people[1]
ok(p1 and p1.name ~= nil and type(p1.quests) == "table", "a person has a name and quests")
local someGiver
local thr = SV.query("thrall", env)
for _, p in ipairs(SV.rows(thr, "people")) do if #p.starts > 0 then someGiver = p break end end
ok(someGiver ~= nil, "Thrall is found and gives quests")
if someGiver then
  ok(SV.roleText(someGiver):find("^gives %d+") ~= nil, "a giver's role says gives N (" .. SV.roleText(someGiver) .. ")")
  local pl = SV.placeOf(someGiver.id, env)
  ok(pl.zoneKey ~= nil and pl.x ~= nil, "Thrall has a zone and a spot (" .. tostring(pl.text) .. ")")
end
eq(SV.roleText({ starts = { 1, 2, 3 }, ends = { 4, 5 }, objective = {} }), "gives 3, takes 2", "the role words")

-- the items: needed, reward, starts, sources
local someNeeded
for _, it in ipairs(res.items) do if #it.needed > 0 then someNeeded = it break end end
ok(someNeeded ~= nil, "a scarlet item is needed for a quest")
if someNeeded then
  ok(SV.itemText(someNeeded, env):find("^needed for %d+ quest") ~= nil, "needed for N quests: " .. SV.itemText(someNeeded, env))
end
local reward
for _, it in ipairs(res.items) do if #it.reward > 0 then reward = it break end end
ok(reward ~= nil and SV.itemText(reward, env):find("reward of %d") ~= nil, "a reward item says reward of N")
local src = SV.itemSources(res.items[1].id, env)
ok(#src > 0 and src[1]:find("^Drops from ") ~= nil, "an item's sources in the box's words (" .. tostring(src[1]) .. ")")
eq(SV.itemText({ needed = {}, reward = {}, starts = {} }, env), "not used by any quest recorded", "an item no quest uses")

-- the client's names (LANG's Names.lua, stood in with its contract: name, src; folded; matchFolded 1..4; onChange)
local function idsOf(r, g) local o = {} for i, x in ipairs(SV.rows(r, g)) do o[i] = tostring(x.id or x.key) end return table.concat(o, ",") end
local orderBefore = {}
for _, w in ipairs({ "scarlet", "the scarlet crusade", "thrall", "monastery scarlet" }) do
  local r = SV.query(w, env)
  orderBefore[w] = idsOf(r, "quests") .. "|" .. idsOf(r, "people") .. "|" .. idsOf(r, "items") .. "|" .. idsOf(r, "zones")
end
local client354, changeFns = nil, {}
local function lfold(s) return SV.ownFold(s) end
local function dataName(kind, id, side)
  local rec = NS.DB[kind] and NS.DB[kind](id, side)
  return rec and rec.name
end
NS.Names = {
  fold = lfold,
  matchFolded = function(n, f)
    if type(f) ~= "string" or n == "" then return nil end
    if f == n then return 1 end
    local a = f:find(n, 1, true)
    if a == 1 then return 2 end
    while a do
      if f:sub(a - 1, a - 1):match("[%s%-%(%[\"'/:,%.]") then return 3 end
      a = f:find(n, a + 1, true)
    end
    return f:find(n, 1, true) and 4 or nil
  end,
  quest = function(id) if id == 354 and client354 then return client354, "client" end return nil end,
  questTagged = function(id, e) if id == 354 and client354 then return client354, client354, nil end return NS.Model.taggedName(id, e) end,
  folded = function(kind, id, side)
    local d = dataName(kind, id, type(side) == "table" and side.side or side)
    local c = (kind == "quest" and id == 354) and client354 or nil
    local f1 = lfold(c or d or "")
    local f2 = c and lfold(d or "") or nil
    return f1, f2
  end,
  onChange = function(fn) changeFns[#changeFns + 1] = fn end,
}
SV.reset()
SV.build("H")
client.tick(1)
ok(SV.hookNames() and #changeFns == 1, "Names.onChange is registered once")
SV.hookNames()
eq(#changeFns, 1, "and only once")
local same = true
for w, was in pairs(orderBefore) do
  local r = SV.query(w, env)
  local now = idsOf(r, "quests") .. "|" .. idsOf(r, "people") .. "|" .. idsOf(r, "items") .. "|" .. idsOf(r, "zones")
  if now ~= was then same = false out("  order moved for " .. w .. "\n    " .. was .. "\n    " .. now) end
end
ok(same, "with Names present the results come in the same order as without")
eq(#SV.query("morts dans", env).quests, 0, "before the client gives the name, it is not found")
client354 = "Morts dans la famille"
for _, fn in ipairs(changeFns) do fn("quest", 354) end
local fr = SV.query("morts dans", env)
eq(fr.quests[1] and fr.quests[1].id, 354, "a client name that arrives later is searched (Names.onChange)")
local en = SV.query("deaths in the family", env)
eq(en.quests[1] and en.quests[1].id, 354, "and still by the data's name")
eq(SV.questName(354, env), "Morts dans la famille", "the quest is shown by Names.questTagged")
NS.Names = nil
SV.namesHooked = false
SV.reset()
SV.build("H")
client.tick(1)

-- chat lines
local cl = SV.chatLines(res, env)
ok(cl[1]:find("^Search \"scarlet\": %d+ quests, %d+ creatures and people, %d+ items, %d+ zones?") ~= nil, "the chat head line: " .. cl[1])
local heads = {}
for _, l in ipairs(cl) do local h = l:match("^(%a[%a ]*) %(%d+%):$") if h then heads[#heads + 1] = h end end
eq(table.concat(heads, ","), "Quests,Creatures and people,Items,Zones", "the chat groups in order")

-- ============================================================ 5. the view drawn
local parent = CreateFrame("Frame", nil, UIParent)
local f = def.build(parent)
ok(type(f) == "table", "build gives a frame")
def.layout(f, 640, 480)
def.onShow()
local V = SV.view
local queries = 0
local realStart = SV.start
SV.start = function(...) queries = queries + 1 return realStart(...) end
local st = W.state
-- P2-044: the view no longer waits by itself (SV.DELAY = 0; the top bar's box waits Panel.FIND_WAIT for the next
-- key). Texts that change within one frame still make one search, of the last one.
st:setFind("sca"); def.paint(f, { find = true }, env)
st:setFind("scar"); def.paint(f, { find = true }, env)
st:setFind("scarlet"); def.paint(f, { find = true }, env)
eq(queries, 0, "no search inside the change of the text")
client.tick(0.2)
eq(queries, 1, "one search, of the last text, on the next frame")
SV.start = realStart
eq(V.res and V.res.text, "scarlet", "the view searched the box's text")
local function linesOf(kind)
  local o = {}
  for _, l in ipairs(V.lines) do if l.kind == kind then o[#o + 1] = l end end
  return o
end
local hs = {}
for _, l in ipairs(linesOf("head")) do hs[#hs + 1] = l.text .. " " .. l.right end
ok(#hs == 4, "four group heads: " .. table.concat(hs, ", "))
ok(hs[1] and hs[1]:find("^Quests %d") and hs[2]:find("^Creatures and people %d") and hs[3]:find("^Items %d") and hs[4]:find("^Zones %d"),
  "in the order Quests, Creatures and people, Items, Zones")
eq(#linesOf("person"), SV.CAP, "at most " .. SV.CAP .. " people before Show all")
local more
for _, l in ipairs(linesOf("more")) do if l.group == "people" then more = l end end
ok(more and more.text == "Show all " .. V.res.listed.people, "Show all N under the people (" .. tostring(more and more.text) .. ")")
ok(V.status:find("^Search \"scarlet\"") ~= nil, "the status line: " .. V.status)
ok((V.drawn or 0) > 0 and (V.drawn or 0) < #V.lines, "only the lines that fit are drawn (" .. tostring(V.drawn) .. " of " .. #V.lines .. ")")

SV.activate(more, "LeftButton")
eq(#linesOf("person"), #V.res.people, "Show all unfolds the people in place")
ok(V.height > 480, "the lines are taller than the view: it scrolls")
SV.scrollTo(200)
eq(V.offset, 200, "scrolled")
f.scripts.OnMouseWheel(f, 1)
ok(V.offset < 200, "the wheel scrolls up")
SV.scrollTo(1e9)
ok(V.offset == V.height - V.listH, "scrolling stops at the end")
SV.scrollTo(0)

-- a page kind registered in the Compendium (the section pages, 2026-12-13) opens that page; else today's click
local function built(kind) return NS.Wiki and NS.Wiki.registered and NS.Wiki.registered(kind) and true or false end
local q1 = linesOf("quest")[1]
SV.activate(q1, "LeftButton")
-- a quest has a view of Candle's own: the quest box beside Search, even with the Compendium's quest page registered
-- (regression 2026-12-13, wavec_mock: the click left the Search view for the quest page)
eq(opened[#opened], "quest " .. q1.quest, "a quest line opens that quest beside the view (quest page "
  .. (built("quest") and "registered" or "not registered") .. ")")
eq(V.lastAction, "quest " .. q1.quest, "a quest line never opens the Compendium's quest page")
ok(q1.mark ~= nil and q1.colour ~= nil, "a quest line has a mark and a level colour")
ok(q1.right:find("^level %d+ \194\183 ") ~= nil, "a quest line says level and zone: " .. q1.right)

local per
for _, l in ipairs(linesOf("person")) do if l.zone and l.at then per = l break end end
ok(per ~= nil, "a person with a place")
if per then
  local nOpened = #opened
  SV.activate(per, "LeftButton")
  eq(#opened, nOpened, "a left click on a person goes nowhere (V6): the search stays")
  -- with the creature page built (M1-039) a left click opens it; a right click folds their quests in place
  if NS.Wiki and NS.Wiki.registered and NS.Wiki.registered("creature") then
    eq(V.lastAction, "page creature " .. tostring(per.npc), "a left click on a person opens their Compendium page")
    SV.activate(per, "RightButton")
  end
  SV.activate(per, "LeftButton", "map")
  ok(opened[#opened]:find("^zone " .. per.zone .. " at %d") ~= nil, "their map link opens their zone centred on them: " .. opened[#opened])
  -- the drawn row's own map link
  local pr
  for _, l in ipairs(V.lines) do if l.kind == "person" and l.key == per.key then SV.scrollTo(l.y) end end
  for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "person" and r.line.key == per.key then pr = r end end
  ok(pr and pr.map and pr.map.shown ~= false, "the person's row shows a map link")
  if pr then
    local nz = #opened
    pr.map.scripts.OnClick(pr.map, "LeftButton")
    eq(#opened, nz + 1, "clicking the row's map link opens the zone")
  end
  SV.scrollTo(0)
  local subs = {}
  for _, l in ipairs(V.lines) do if l.kind == "sub" and l.owner == per.key then subs[#subs + 1] = l end end
  ok(#subs > 0, "the person's quests are listed under them (" .. #subs .. ")")
  if subs[1] then
    ok(subs[1].right:find("^%a+ \194\183 level") ~= nil, "each says gives / takes / objective: " .. subs[1].right)
    SV.activate(subs[1], "LeftButton")
    eq(opened[#opened], "quest " .. subs[1].quest, "a quest under a person opens it beside the view (never its page)")
  end
  local again
  for _, l in ipairs(V.lines) do if l.key == per.key and l.kind == "person" then again = l end end
  SV.activate(again, "RightButton")
  local left = 0
  for _, l in ipairs(V.lines) do if l.kind == "sub" and l.owner == per.key then left = left + 1 end end
  eq(left, 0, "a right click folds the person shut")
end

local it1
for _, l in ipairs(linesOf("item")) do if l.count > 0 then it1 = l break end end
SV.activate(it1, (NS.Wiki and NS.Wiki.registered and NS.Wiki.registered("item")) and "RightButton" or "LeftButton")
local itemSubs, srcs = 0, 0
for _, l in ipairs(V.lines) do
  if l.kind == "sub" and l.owner == it1.key then itemSubs = itemSubs + 1 end
  if l.kind == "source" then srcs = srcs + 1 end
end
ok(itemSubs > 0 and srcs > 0, "an item unfolds its quests and where it is got (" .. itemSubs .. ", " .. srcs .. ")")

local zl
for _, l in ipairs(linesOf("zone")) do if l.text == "Scarlet Monastery" then zl = l end end
ok(zl and zl.detail == "dungeon", "the zone line says dungeon")
-- the host (fix round of the wiring review): in Candle's own search a zone line opens Candle's Zone view, as it always
-- did, whatever pages the Compendium has; only the Compendium's search (its box handed this text on) opens a page
SV.fromCompendium(nil)
eq(SV.host(), "candle", "a text typed in Candle's own bar: Candle's own search")
local nOpened = #opened
SV.activate(zl, "LeftButton")
eq(#opened, nOpened + 1, "Candle's own search: the zone line calls the Zone view")
eq(opened[#opened], "zone " .. tostring(zl and zl.zone), "Candle's own search: a zone line opens Candle's Zone view")
eq(V.lastAction, "zone " .. tostring(zl and zl.zone), "Candle's own search: no Compendium page")
eq(SV.zoneTarget(zl and zl.zone), nil, "Candle's own search: the hover names no page")
-- the Compendium's search: its box's text, the same the bar now holds
SV.fromCompendium("  " .. st.find .. " ")
eq(SV.host(), "compendium", "the Compendium's box handed on the bar's text: the Compendium's search")
SV.activate(zl, "LeftButton")
if built("dungeon") and NS.WikiDungeon.keyOf(zl and zl.zone) then
  -- a dungeon's zone line opens its dungeon page (not its place page, not the map)
  eq(V.lastAction, "page dungeon " .. tostring(NS.WikiDungeon.keyOf(zl.zone)), "a dungeon's zone line opens its dungeon page")
elseif built("place") then
  eq(V.lastAction, "page place " .. tostring(zl and SV.placeId(zl.zone)), "a zone line opens its place page")
else
  eq(opened[#opened], "zone " .. tostring(zl and zl.zone), "a zone line opens that zone")
end
do -- each kind falls back when its page is not built: dungeon -> place -> the map (today's click)
  local realReg = NS.Wiki and NS.Wiki.registered
  if realReg then
    NS.Wiki.registered = function(kind) if kind == "dungeon" or kind == "battleground" then return nil end return realReg(kind) end
    local k, id = SV.zonePage(zl.zone)
    eq(k and (k .. " " .. tostring(id)), realReg("place") and ("place " .. tostring(SV.placeId(zl.zone))) or nil,
      "no dungeon page: Scarlet Monastery is its place page")
    NS.Wiki.registered = function() return nil end
    eq(SV.zonePage(zl.zone), nil, "no page at all: no page kind")
    SV.activate(zl, "LeftButton")
    eq(opened[#opened], "zone " .. tostring(zl.zone), "no page at all: a zone line opens that zone (today's click)")
    NS.Wiki.registered = realReg
  end
  -- the battlegrounds: a zone of kind battleground opens its battleground page (without the Compendium part the
  -- list is the zones of kind battleground)
  if built("battleground") and NS.WikiPvpData then
    local wsg
    for key in pairs({ m1460 = true }) do if NS.WikiPvpData.find(key) then wsg = key end end
    local k, id = SV.zonePage(wsg)
    eq(k and (k .. " " .. tostring(id)), "battleground m1460", "Warsong Gulch's zone opens its battleground page")
  end
end
ok(built("dungeon") or built("place"), "the Compendium's pages are registered here (the host check above meant something)")
do -- the player types another text in Candle's own bar: the search is Candle's again, and stays so
  local was = st.find
  st.find = was .. " mon"
  eq(SV.host(), "candle", "another text in the bar: Candle's own search")
  st.find = was
  eq(SV.host(), "candle", "the Compendium's text typed back by hand: still Candle's (the hand-off was forgotten)")
  local n0 = #opened
  SV.activate(zl, "LeftButton")
  eq(#opened == n0 + 1 and opened[#opened], "zone " .. tostring(zl.zone), "... and its zone line opens the Zone view")
end

-- the item's tooltip: the game's own, by SetItemByID
local tipCalls = {}
rawset(_G, "GameTooltip", { SetOwner = function() tipCalls[#tipCalls + 1] = "owner" end,
  SetItemByID = function(_, id) tipCalls[#tipCalls + 1] = "item " .. id end, AddLine = function() end,
  Show = function() end, Hide = function() tipCalls[#tipCalls + 1] = "hide" end, ClearLines = function() end })
SV.scrollTo(0)
local itemRow
for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "item" then itemRow = r break end end
if not itemRow then
  for _, l in ipairs(V.lines) do if l.kind == "item" then SV.scrollTo(l.y) break end end
  for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "item" then itemRow = r break end end
end
ok(itemRow ~= nil, "an item row is drawn")
if itemRow then
  itemRow.b.scripts.OnEnter(itemRow.b)
  local hit = false
  for _, c in ipairs(tipCalls) do if c == "item " .. itemRow.line.item then hit = true end end
  ok(hit, "hovering an item shows the game's item tooltip")
  itemRow.b.scripts.OnLeave(itemRow.b)
  eq(tipCalls[#tipCalls], "hide", "leaving it hides the tooltip")
  -- the row's mouse
  ok(itemRow.hl ~= nil, "a row has a highlight")
end
rawset(_G, "GameTooltip", nil)

-- a click's error is caught and said, never lost
local caught = {}
local realCaught = NS.caught
NS.caught = function(where, err) caught[#caught + 1] = tostring(where) end
W.openQuest = function() error("boom") end
SV.scrollTo(0)
local qRow
for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "quest" then qRow = r break end end
ok(qRow ~= nil, "a quest row is drawn at the top")
if qRow then
  local realWiki = NS.Wiki
  NS.Wiki = nil                      -- today's path (no Compendium): the quest opens beside the view, and fails here
  local okClick = pcall(qRow.b.scripts.OnClick, qRow.b, "LeftButton")
  NS.Wiki = realWiki
  ok(okClick and #caught == 1, "a failing click is caught (" .. tostring(caught[1]) .. ")")
end
NS.caught = realCaught
W.openQuest = function(id) opened[#opened + 1] = "quest " .. tostring(id) end

-- nothing found, too short, empty
st:setFind("zqxjvw"); def.paint(f, {}, env); client.tick(0.2)
ok(V.lines[1] and V.lines[1].kind == "note" and V.lines[1].text:find("Nothing found for \"zqxjvw\"") ~= nil, "nothing found says what was searched")
ok(V.lines[2] and V.lines[2].text:find("fewer letters") ~= nil, "and suggests fewer letters")
st:setFind("sc"); def.paint(f, {}, env); client.tick(0.2)
ok(V.lines[1] and V.lines[1].text:find("^Type 3 letters") ~= nil, "two letters: a hint to type more")
st:setFind(""); def.paint(f, {}, env); client.tick(0.2)
eq(#V.lines, 0, "an empty text: no lines")

-- building: the note with progress, then the results by themselves (frames under the test's control)
NS.Now.reset(); SV.reset()
NS.after = function(_, fn) queue[#queue + 1] = fn return true end
st:setFind("thrall"); def.paint(f, {}, env)
frame()                                   -- the debounce's run: the index is not there
ok(V.lines[1] and V.lines[1].building == true and V.lines[1].text:find("^Building the index %.%.%. %d+%%") ~= nil,
  "while the index builds the view says so: " .. tostring(V.lines[1] and V.lines[1].text))
local p0 = V.progress
for _ = 1, 5 do frame() end
ok((V.progress or 0) > (p0 or 0) and V.lines[1].building == true, "the progress grows a slice at a time ("
  .. tostring(p0) .. " -> " .. tostring(V.progress) .. "): " .. tostring(V.lines[1].text))
local guard = 0
while #queue > 0 and guard < 1000 do frame(); guard = guard + 1 end
ok(V.res and not V.res.building and SV.total(V.res) > 0, "the search runs again when the index is ready")
NS.after = realAfter
def.onHide()

-- the frames: nothing on UIParent, no strata
ok(f.parent == parent, "the view's frame is a child of the body it is given")

-- ============================================================ 5b. the review's findings (V1, V4, V5, V7, V9, V10, V13, V17)
-- V5 (M1-038): a search is a job: no step looks at more than SV.SCAN names; no DB.find (the search's own list)
do
  local j0, f0 = SV.stats.jobs, SV.stats.finds
  SV.cache = {}
  local job = SV.start("the", env)
  local steps = 0
  while not job:step() and steps < 100 do steps = steps + 1 end
  local c = SV.indexCounts("H")
  local names = c.quests + c.creatures + c.items + c.zones
  ok(steps + 1 >= 2 + math.floor(names / SV.SCAN), "\"the\" is searched over several steps (" .. (steps + 1) .. " for " .. names .. " names)")
  ok(SV.stats.mostScores <= SV.SCAN, "no step looks at more than " .. SV.SCAN .. " names (" .. SV.stats.mostScores .. ")")
  eq(SV.stats.jobs - j0, 1, "one job")
  eq(SV.stats.finds - f0, 0, "no DB.find: every name is in the search's own list")
  -- the comparator folds nothing: every row carries its key
  local noKey = 0
  for _, g in ipairs({ "quests", "people", "items", "zones" }) do for _, r in ipairs(job.res[g]) do if r.sk == nil then noKey = noKey + 1 end end end
  eq(noKey, 0, "every row has its sort key made once")
  -- V7: the other faction's quests counted once each, by name only
  local want = 0
  for _, id in ipairs(NS.Now.allIds()) do
    local q = NS.DB.quest(id, "H")
    if q and q.side and q.side ~= "H" then
      local f = SV.fold(NS.Names and NS.Names.quest and NS.Names.quest(id, "H") or q.name)
      if SV.score(f, "the", { "the" }) or SV.score(SV.fold(q.name), "the", { "the" }) then want = want + 1 end
    end
  end
  eq(job.res.hidden, want, "\"the\": the quests of the other faction left out, each once, by name (V7)")
  local sc = SV.query("scarlet", env)
  local seenHid = 0
  for _, id in ipairs(NS.Now.allIds()) do
    local q = NS.DB.quest(id, "H")
    if q and q.side and q.side ~= "H" and SV.score(SV.fold(q.name), "scarlet", { "scarlet" }) then seenHid = seenHid + 1 end
  end
  eq(sc.hidden, seenHid, "\"scarlet\": the count is of quests matched by name (" .. sc.hidden .. ")")
  local lastNote = SV.lines(sc, env, {})
  ok(lastNote[#lastNote].text:find("^%d+ quests? of the other faction left out%.$") ~= nil, "the line says quests: " .. lastNote[#lastNote].text)
end
-- V9: a quest NUMBER of the other faction is left out the same way
do
  local alli
  for _, id in ipairs(NS.Now.allIds()) do
    local q = NS.DB.quest(id, "H")
    if q and q.side == "A" then alli = id break end
  end
  ok(alli ~= nil, "an Alliance quest in the data (" .. tostring(alli) .. ")")
  local r = SV.query(tostring(alli), env)
  eq(#r.quests, 0, "its number typed by a Horde character lists nothing")
  eq(r.hidden, 1, "and counts it as left out")
  local ls = SV.lines(r, env, {})
  local said = false
  for _, l in ipairs(ls) do if (l.text or ""):find("1 quest of the other faction left out", 1, true) then said = true end end
  ok(said, "the view says so")
  SV.OTHER_SIDE = true
  SV.cache = {}
  local r2 = SV.query(tostring(alli), env)
  eq(r2.quests[1] and r2.quests[1].id, alli, "SV.OTHER_SIDE = true: listed (one constant)")
  SV.OTHER_SIDE = false
  SV.cache = {}
end
-- V10: "Show all" builds only the lines drawn
do
  st:setFind("the"); def.paint(f, {}, env); client.tick(0.5)
  local rowsCalls = 0
  local realRow = SV.questRow
  SV.questRow = function(...) rowsCalls = rowsCalls + 1 return realRow(...) end
  local moreQ
  for _, l in ipairs(V.lines) do if l.kind == "more" and l.group == "quests" then moreQ = l end end
  ok(moreQ ~= nil and V.res.found.quests > 200 and V.res.listed.quests == V.res.found.quests, "\"the\" has many quests ("
    .. V.res.found.quests .. ", all " .. V.res.listed.quests .. " listed, as before M1-038)")
  SV.activate(moreQ, "LeftButton")
  local qLines = 0
  for _, l in ipairs(V.lines) do if rawget(l, "kind") == "quest" then qLines = qLines + 1 end end
  eq(qLines, #V.res.quests, "Show all: a line per quest")
  ok(rowsCalls <= (V.drawn or 0) + 2, "but only the lines drawn ask for their words (" .. rowsCalls .. " for " .. tostring(V.drawn) .. " drawn; it was " .. qLines .. ")")
  SV.questRow = realRow
end
-- V4: the character changed: the lines are made again, no search
do
  st:setFind("scarlet"); def.paint(f, {}, env); client.tick(0.5)
  local j0 = SV.stats.jobs
  local lines0 = V.lines
  local realV = NS.envVersion
  NS.envVersion = function() return (realV and realV() or 0) + 777 end
  def.paint(f, {}, env)
  ok(V.lines ~= lines0, "a new env version: the lines are made again (marks and states of now)")
  eq(SV.stats.jobs, j0, "and nothing is searched again")
  local lines1 = V.lines
  def.paint(f, {}, env)
  ok(V.lines == lines1, "the same version: nothing made again")
  NS.envVersion = realV
end
-- V13: a quest's tooltip with no "from" line keeps its last line
do
  local got
  local realTip, realBox = NS.Skin.tipShow, NS.Box
  NS.Skin.tipShow = function(_, lines) got = lines end
  NS.Box = setmetatable({ fromText = function() return nil end }, { __index = realBox })
  SV.scrollTo(0)
  local qr
  for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "quest" then qr = r break end end
  if qr then qr.b.scripts.OnEnter(qr.b) end
  local click = "Click: open the quest"   -- a quest opens beside the view, never its page (2026-12-13)
  ok(got and #got == 2 and got[2] == click, "no hole in the tooltip's lines (" .. tostring(got and #got) .. ", " .. click .. ")")
  NS.Skin.tipShow, NS.Box = realTip, realBox
end
-- V1: names that arrive later: no load asked, no search run again, one paint a frame
do
  local loads, itemOpts, changeFn = 0, {}, nil
  local itemNames = {}
  NS.Names = {
    fold = SV.ownFold,
    item = function(id, o) itemOpts[#itemOpts + 1] = (type(o) == "table" and o.noLoad) and "noLoad" or "load"
      if not (type(o) == "table" and o.noLoad) then loads = loads + 1 end
      return itemNames[id] or (NS.DB.item(id) or {}).name, "data" end,
    npc = function(id) return (NS.DB.npc(id) or {}).name, "data" end,
    folded = function(kind, id, side)
      if kind == "item" and not (type(side) == "table" and side.noLoad) then loads = loads + 1 end
      local s = type(side) == "table" and side.side or side
      local d = NS.DB[kind] and NS.DB[kind](id, s)
      local c = (kind == "item" or kind == "quest") and itemNames[(kind == "quest" and "q" or "") .. id] or nil
      if kind == "item" then c = itemNames[id] end
      return SV.ownFold(c or (d and d.name) or ""), c and SV.ownFold(d and d.name or "") or nil
    end,
    onChange = function(fn) changeFn = fn end,
  }
  SV.namesHooked = false
  SV.hookNames()
  ok(changeFn ~= nil, "Names.onChange listened to")
  SV.cache = {}
  st:setFind("ore"); def.paint(f, {}, env); client.tick(0.5)
  ok(V.res.found.items > 50, "\"ore\" finds many items (" .. V.res.found.items .. ")")
  eq(loads, 0, "a search asks the client to load no item (" .. #itemOpts .. " item names read, all noLoad)")
  local j0, f0, p0 = SV.stats.jobs, SV.stats.finds, SV.stats.namePaints or 0
  -- 400 arrivals: the items of the result and others
  local ids = {}
  for _, it in ipairs(V.res.items) do ids[#ids + 1] = it.id end
  for i = 1, 400 do changeFn("item", ids[(i % #ids) + 1] or (100000 + i)) end
  client.tick(0.5)
  eq(SV.stats.jobs - j0, 0, "400 names arriving: no search run again")
  eq(SV.stats.finds - f0, 0, "and no DB.find")
  ok((SV.stats.namePaints or 0) - p0 <= 1, "at most one paint for them (" .. ((SV.stats.namePaints or 0) - p0) .. ")")
  -- a drawn item's client name arrives: that line shows it, still no search
  SV.scrollTo(0)
  local il
  for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "item" then il = r.line break end end
  if not il then for _, l in ipairs(V.lines) do if l.kind == "item" then SV.scrollTo(l.y) break end end
    for _, r in ipairs(SV.frames.rows) do if r.line and r.line.kind == "item" then il = r.line break end end end
  ok(il ~= nil, "an item line drawn")
  if il then
    itemNames[il.item] = "Erz von Kobold"
    changeFn("item", il.item)
    client.tick(0.1)
    local shown = false
    for _, r in ipairs(SV.frames.rows) do if r.line and r.line.item == il.item and r.line.text == "Erz von Kobold" then shown = true end end
    ok(shown, "the client's name reaches the line drawn")
    eq(SV.stats.jobs - j0, 0, "still no search")
  end
  -- quest arrivals that change nothing: no search again; one that makes a quest match: once, not once each
  local qids = NS.Now.allIds()
  for i = 1, 400 do changeFn("quest", qids[i]) end
  client.tick(0.1)
  eq(SV.stats.jobs - j0, 0, "400 quest names that change no match: no search again")
  -- quest 354's client name arrives and now matches "ore": the result shown is searched again ONCE, not per arrival
  local r0 = SV.stats.reruns
  itemNames["q354"] = "Ore of the family"
  for _ = 1, 10 do changeFn("quest", 354) end
  client.tick(0.5)
  eq(SV.stats.reruns - r0, 1, "a quest that now matches: one search again for ten arrivals")
  local has354 = false
  for _, r in ipairs(SV.rows(V.res, "quests")) do if r.id == 354 then has354 = true end end
  ok(has354, "and it is listed")
  for _ = 1, 3 do changeFn("quest", 354) end
  client.tick(0.1)
  eq(SV.stats.reruns - r0, 1, "the same name again: nothing more")
  NS.Names = nil
  SV.namesHooked = false
end
-- V17: an index that fails says so, never "Building the index ..." for ever
do
  local realStep = SV.step
  SV.reset()
  SV.step = function() error("stand-in index failure") end
  local realCaught = NS.caught
  NS.caught = function() end
  st:setFind("thrall"); def.paint(f, {}, env); client.tick(0.5)
  ok(V.res and V.res.failed == true, "the view knows the index failed")
  ok(V.lines[1] and V.lines[1].text:find("could not be built", 1, true) ~= nil, "and says so: " .. tostring(V.lines[1] and V.lines[1].text))
  SV.step = realStep
  NS.caught = realCaught
  st:setFind("thrall2"); def.paint(f, {}, env); client.tick(2)
  ok(V.res and not V.res.failed and not V.res.building, "the next text tries again and searches")
  st:setFind(""); def.paint(f, {}, env); client.tick(0.2)
end

-- ============================================================ 6. without the shell's views: /candle find
client.reload()
local S2 = client.install()
S2.player.side = "Horde"
client.loadAround(dir, all, "SearchView.lua", client.noViewHost)   -- the real shell's view host taken away first
client.login()
local NS2 = KoboldsCandleNS
ok(NS2.SearchView.registered == false, "no view registered when the window has none")
client.chat = {}
client.slash("find scarlet")
client.tick(1)
local said = table.concat(client.chat, "\n")
ok(said:find("Search \"scarlet\"") ~= nil, "/candle find prints the results")
ok(said:find("Quests %(%d+%):") and said:find("Creatures and people %(%d+%):") and said:find("Items %(%d+%):") and said:find("Zones %(%d+%):"),
  "in four groups")
-- /candle find status was removed by M1-055: "status" is now only a text to search for; the numbers it printed stay
local SVs = NS2.SearchView
ok((SVs.indexCounts("H").quests or 0) > 0, "the index sizes (read through SV.indexCounts)")
ok(SVs.stats.last == "scarlet" and type(SVs.stats.lastMs) == "number", "the last query and its time (SV.stats)")
client.chat = {}
client.slash("find status")
client.tick(1)
said = table.concat(client.chat, "\n")
ok(said:find("Search \"status\"") ~= nil and said:find("not registered") == nil, "/candle find status searches for \"status\" (M1-055)")
client.chat = {}
client.slash("find zqxjvw")
ok(table.concat(client.chat, "\n"):find("Nothing found for \"zqxjvw\"") ~= nil, "/candle find: nothing found")

-- the shell's view table made callable (the other way SHELL may offer): registered through its __call
local W2 = NS2.Window
local got = {}
local realView = W2.view
W2.view = setmetatable({}, { __call = function(_, spec) got[#got + 1] = spec end })
ok(NS2.SearchView.register() == true and got[1] and got[1].key == "search", "a callable view table registers the view")
-- /candle find with the shell: the text into the top bar, the Search view chosen, the window opened
local calls = {}
local st2 = W2.state
local realSetView, realToggle = rawget(st2, "setView"), W2.toggle
st2.setView = function(_, key) calls[#calls + 1] = "view " .. tostring(key) end
W2.toggle = function(show) calls[#calls + 1] = "toggle " .. tostring(show) end
client.slash("find thrall")
eq(st2.find, "thrall", "/candle find puts the text in the top bar")
eq(table.concat(calls, ", "), "view search, toggle true", "and shows the Search view in the window")
st2.setView, W2.toggle, W2.view = realSetView, realToggle, realView

-- M1-050: Candle's own Search view is unchanged by the Compendium's filter keys and groups. A text with keys is
-- searched as plain words there (no key parsed, no chips line, its four groups and heads); the same text from the
-- Compendium's host is filtered.
do
  SV.cache = {}
  local own = SV.query("kind:quest scarlet", env)
  ok(own.filter == nil and own.toks == nil, "Candle's own search parses no key")
  eq(SV.total(own), 0, "\"kind:quest scarlet\" is plain words there (no name holds \"kind:quest\")")
  local heads = {}
  for _, l in ipairs(SV.lines(SV.query("scarlet", env), env, {})) do
    if l.kind == "head" then heads[#heads + 1] = tostring(l.key or l.title or l.text) end
    ok(l.kind ~= "chips" and l.kind ~= "page", "no chips nor page line in Candle's own view (" .. tostring(l.kind) .. ")")
  end
  local plain = SV.query("scarlet", env)
  ok(plain.found.factions == nil and plain.found.dungeons == nil, "Candle's own search has its four groups only")
  SV.cache = {}
  local wide = SV.query("kind:quest scarlet", env, { wide = true })
  ok(wide.filter ~= nil and (wide.found.quests or 0) > 0 and (wide.found.people or 0) == 0,
    "the Compendium's search filters: quests only (" .. tostring(wide.found.quests) .. ")")
  -- (the Compendium's search lists both sides' quests, as the prototype; Candle's own leaves the other side's out and
  -- counts them: M1-050 fix round)
  ok(plain.hidden > 0, "Candle's own search leaves the other side's \"scarlet\" quests out (" .. plain.hidden .. ")")
  eq(wide.found.quests, plain.found.quests + plain.hidden,
    "kind:quest keeps exactly the quests the plain words find, both sides")
end

out(string.format("search_mock: %d checks, %d failed", t.n, t.fails))
if t.fails > 0 then os.exit(1) end
