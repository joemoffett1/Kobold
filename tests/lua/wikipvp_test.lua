-- tests/lua/wikipvp_test.lua: the Compendium's PvP section (WikiPvp.lua, WikiPvpData.lua, ticket M1-048,
-- notes/wiki-pvp.md) through the stand-in client, the whole addon in .toc order with every Kobold DB part loaded.
--   luajit tests/lua/wikipvp_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. WikiPvpData.lua is logic: no game call. WikiPvp.lua reads only, every game name by its literal name.
--   2. The page kinds and the Browse tree's lines (Battlegrounds, the four battlegrounds, Rewards).
--   3. Twelve ids against the prototype's data (prototype/data/pvp.js and the shots pvp_0.png, pvp_1.png, pvp_2.png):
--      the four battlegrounds by their table id, by zone key, ui map and instance map; the table's other rows (not known
--      to be open), a junk row, an id nobody knows. Levels, players a side, brackets, the way in, the factions, the
--      quest count (loose: the prototype's snapshot is older), the people, the info box rows and "no data yet" where the
--      database has nothing (to win, scoring, map places, mark costs, rank rewards).
--   4. The hub: the band (the character's numbers through the env, a stand-in reader), the battlegrounds, the others'
--      line, the marks, the battlemasters, the rewards per side, the rank titles.
--   5. The env: the game's PvP calls read through rawget, type()-checked, in pcall (missing, raising, wrong types).
--   6. Async in the real window: the page opens at once with loading lines, fills in slices, the tab and the scroll
--      kept over the refreshes; leaving cancels (the vendor's WikiData facts), nothing late reaches the next page.
--   7. Without the Compendium part: the zones of kind battleground, nothing raises.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("wikipvp_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
local function code(name)
  local h = assert(io.open(ADDON .. "/" .. name, "r"))
  local c = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  return c
end
do
  local c = code("WikiPvpData.lua")
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_Item", "GetItemCount",
    "GetPVP", "UnitPVPRank", "UnitFactionGroup", "debugprofilestop", "SetScript", "GetFactionInfo", "C_Reputation" }) do
    ok(not c:find(g, 1, true), "WikiPvpData.lua makes no game call (" .. g .. ")")
  end
  ok(not c:find("goto", 1, true) and not c:find("bit%."), "WikiPvpData.lua: no goto, no bit")
  local p = code("WikiPvp.lua")
  for _, g in ipairs({ "CreateFrame", "SetScript", "SetMapID", "Click", "Show%(", "Hide%(", "Set[A-Z]%a*%(" }) do
    ok(not p:find(g), "WikiPvp.lua changes nothing (" .. g .. ")")
  end
  -- every game name it reads is looked up by its literal name
  for _, g in ipairs({ "UnitPVPRank", "GetPVPRankInfo", "GetPVPRankProgress", "GetPVPLifetimeStats", "GetPVPThisWeekStats",
    "GetPVPLastWeekStats", "GetItemCount", "C_Item", "C_Map", "C_CurrencyInfo" }) do
    ok(p:find('rawget%(_G, "' .. g .. '"%)'), "WikiPvp.lua reads " .. g .. " through rawget")
  end
end

-- the addon with every Kobold DB part (a part mid-rebuild: wait and retry)
local files = {}
for line in io.lines(ADDON .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
local ALL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }
client.kdb.OPTIONAL = ALL
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("wikipvp_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp, WD, PD, WPV = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiData, NS.WikiPvpData, NS.WikiPvp
if not ok(type(PD) == "table" and type(WPV) == "table", "WikiPvpData and WikiPvp exist") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end

-- 2. the kinds and the tree ------------------------------------------------------------------------------------------
ok(Wiki.registered("pvp") and Wiki.registered("battleground"), "the two page kinds are registered")
eq(Wiki.registered("battleground").section, "pvp", "a battleground page is in PvP")
do
  local kids = Wiki.registered("pvp").children
  local titles = {}
  for i, c in ipairs(kids) do titles[i] = c.title end
  eq(table.concat(titles, ","), "Battlegrounds,Alterac Valley,Arathi Basin,Darkspear Islands,Warsong Gulch,Rewards",
    "the Browse tree's lines under PvP (the prototype's)")
  eq(kids[#kids].variant, "rewards", "Rewards opens the hub on its tab")
end

-- helpers ------------------------------------------------------------------------------------------------------------
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function colOf(s, key) for _, c in ipairs(s.columns or {}) do if c.key == key then return c end end end
local function secOf(m, title) for _, s in ipairs(m.sections or {}) do if s.title == title then return s end end end
local function boxRow(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then for _, r in ipairs(g.rows) do if r.label == label then return r end end end
  end
end
local function factOf(facts, label)
  for _, l in ipairs(facts or {}) do for _, f in ipairs(l) do
    if (f.label or f[1]) == label then return { label = label, value = f.value or f[2] } end
  end end
  return {}
end
local function finishAll(sts)
  for _ = 1, 2000 do
    local busy = false
    for _, st in pairs(sts) do if PD.gatherStep(st) then busy = true end end
    if not busy then break end
  end
end
local function pageOf(id, me, picks)
  local b = PD.find(id)
  if not b then return nil end
  local st = PD.gather(b)
  finishAll({ st })
  local hst = PD.here(b)
  if hst then while PD.hereStep(hst) do end end
  local bm = PD.battlemasters()
  while PD.bmStep(bm) do end
  return Wiki.normalise(PD.page(b, { me = me, st = st, here = hst, bm = bm, picks = picks })), b, st, hst
end

-- 3. the battlegrounds against the prototype ------------------------------------------------------------------------
-- prototype/data/pvp.js (the game's table) and the shots: name, levels, players, brackets, way in, factions, quests
local EXPECT = {
  { id = 1, name = "Alterac Valley", levels = "51 to 60", players = "10 to 40 a side", brackets = "51 to 60",
    way = "Alterac Mountains (64, 59)", cont = "Eastern Kingdoms", facs = { "Frostwolf Clan", "Stormpike Guard" }, quests = 66,
    map = 1459, inst = 30, mark = 20560 },
  { id = 3, name = "Arathi Basin", levels = "20 to 60", players = "1 to 15 a side",
    brackets = "20 to 29, 30 to 39, 40 to 49, 50 to 59, 60", way = "Arathi Highlands (45, 44)", cont = "Eastern Kingdoms",
    facs = { "The Defilers", "The League of Arathor" }, quests = 40, map = 1461, inst = 529, mark = 20559 },
  { id = 1157, name = "Darkspear Islands", levels = "30 to 60", players = "8 to 15 a side",
    brackets = "30 to 39, 40 to 49, 50 to 59, 60", way = nil, cont = nil,
    facs = { "Darkspear Raiders", "Theramore Expeditionary Force" }, quests = 30, map = 2524, inst = 2997, mark = 274895,
    people = { "Creeg Bothunk", "Alliance Brigadier General", "Horde Warbringer", "Brelinda McFarry", "Nizook Boof" } },
  { id = 2, name = "Warsong Gulch", levels = "10 to 60", players = "1 to 10 a side",
    brackets = "10 to 19, 20 to 29, 30 to 39, 40 to 49, 50 to 59, 60", way = "Ashenvale (62, 85)", cont = "Kalimdor",
    facs = { "Warsong Outriders", "Silverwing Sentinels" }, quests = 32, map = 1460, inst = 489, mark = 20558,
    people = { "Illiyana Moonblaze", "Kelm Hargunth", "Alliance Brigadier General", "Horde Warbringer", "Wizzik Dustfizz" } },
}
PD.reset()
local L = PD.list()
eq(#L, 4, "four battlegrounds known in WoW Forever (the prototype's four)")
-- fix round M1-048: the first gather of a session built Model's whole same-name index in one slice (~80 ms, ~34 MB
-- here); now it is warmed a slice at a time first: no slice over ~8 MB, none much over 8 ms (a loose 25 ms bound:
-- other programs share this machine)
do
  NS.Model.resetNames()
  collectgarbage("collect")
  local st = PD.gather(L[1])
  local worstT, worstM, n = 0, 0, 0
  for _ = 1, 2000 do
    collectgarbage("stop")
    local m0, t0 = collectgarbage("count"), os.clock()
    local busy = PD.gatherStep(st)
    local dt, dm = (os.clock() - t0) * 1000, (collectgarbage("count") - m0) / 1024
    collectgarbage("restart")
    n = n + 1
    worstT, worstM = math.max(worstT, dt), math.max(worstM, dm)
    if not busy then break end
  end
  say(("wikipvp_test: Alterac Valley's first gather: %d slices, worst %.1f ms, worst %.1f MB"):format(n, worstT, worstM))
  ok(st.ready, "the first gather finishes")
  ok((st.warmSlices or 0) > 5, "the same-name index is warmed over several slices (" .. tostring(st.warmSlices) .. ")")
  ok(worstM < 8, ("no gather slice allocates 8 MB or more (worst %.1f MB)"):format(worstM))
  -- the time is the wall clock, printed only (a 25 ms check failed at random on a loaded machine); the slices' size is
  -- held by the counts above: the warming over several slices and no slice allocating 8 MB
  say(("NOTE: wikipvp_test: the worst gather slice %.1f ms (wall clock, information only)"):format(worstT))
  ok(st.quests[1] and st.quests[1].name, "the quests are named once warmed")
end
for i, e in ipairs(EXPECT) do
  local b = L[i]
  local tag = e.name
  ok(b and b.name == e.name and b.bgId == e.id, tag .. ": in the list, by name order, with the table's id")
  if b then
    eq(PD.levels(b), e.levels, tag .. " levels")
    eq(PD.team(b), e.players, tag .. " players")
    eq(PD.brackets(b), e.brackets, tag .. " brackets")
    eq((PD.wayIn(b)), e.way, tag .. " way in")
    eq(b.continent, e.cont, tag .. " continent from its entrance")
    eq(b.map, e.map, tag .. " ui map") eq(b.inst, e.inst, tag .. " instance map") eq(b.mark, e.mark, tag .. " mark")
    local m, _, st = pageOf(e.id, PD.me({ side = "H" }))
    ok(st.ready, tag .. ": gathered")
    local names = {}
    for _, f in ipairs(st.factions) do names[f.name] = true end
    for _, f in ipairs(e.facs) do ok(names[f], tag .. " faction " .. f) end
    eq(#st.factions, 2, tag .. ": two factions")
    ok(math.abs(#st.quests - e.quests) <= math.ceil(e.quests * 0.15), tag .. " quests " .. #st.quests .. " ~ " .. e.quests)
    eq(m.title, e.name, tag .. " page title") eq(m.tag, "Battleground", tag .. " tag")
    ok(m.sub:find("levels " .. e.levels, 1, true) and m.sub:find(#st.quests .. " quests", 1, true), tag .. " sub line: " .. m.sub)
    ok(m.lead:find("^" .. e.name .. " is a battleground in ") and m.lead:find(e.facs[1], 1, true), tag .. " lead")
    -- the blocks in the prototype's order (Goods only with a seller)
    local order = {}
    for _, s in ipairs(m.sections) do if s.title then order[#order + 1] = s.title end end
    local o = table.concat(order, ",")
    ok(o == "People,Goods,Quests" or o == "People,Quests", tag .. " blocks: " .. o)
    local people = secOf(m, "People")
    ok(people.picker and people.picker.name == "side", tag .. ": the side picker on People")
    if e.people then
      local got = {}
      for _, r in ipairs(people.rows) do got[r.name or ""] = r end
      for _, n in ipairs(e.people) do ok(got[n], tag .. " person " .. n) end
    end
    eq(#secOf(m, "Quests").rows, #st.quests, tag .. ": every quest on both sides")
    for _, r in ipairs(secOf(m, "Quests").rows) do ok(not Wiki.hidden("quest", r.quest), tag .. " shows no left-out quest") end
    -- the info box
    eq(boxRow(m, "The record", "Players").value, e.players, tag .. " box players")
    eq(boxRow(m, "The record", "Brackets").value, e.brackets, tag .. " box brackets")
    eq(boxRow(m, "The record", "Zone id").value, tostring(e.map), tag .. " box zone id")
    for _, lbl in ipairs({ "To win", "Scoring", "Map places", "Mark costs" }) do
      eq(boxRow(m, "The game", lbl).value, nil, tag .. " " .. lbl .. ": no data yet")
    end
    local mk = boxRow(m, "The game", "Mark")
    ok(mk.link and mk.link.kind == "item" and mk.link.id == e.mark, tag .. ": the mark links to its item")
    local fr = boxRow(m, "Factions", "Horde")
    ok(fr and fr.link and fr.link.kind == "faction", tag .. ": the Horde faction links to its faction page")
    ok(m.infobox.picture and m.infobox.picture.map == e.map, tag .. ": the map thumbnail of the battleground")
    local bmr = boxRow(m, "Getting in", "Battlemasters")
    ok(bmr and bmr.value == "24 in the cities" and bmr.link and bmr.link.kind == "pvp", tag .. ": 24 battlemasters, a link to the list")
  end
end
-- the same pages by the zone key, the ui map, the instance map
eq(PD.find("m1460").bgId, 2, "Warsong Gulch by its zone key")
eq(PD.find(1460).bgId, 2, "by its ui map")
eq(PD.find(489).bgId, 2, "by its instance map")
eq(PD.find(2524).bgId, 1157, "Darkspear Islands by its ui map")
eq(PD.find("m2524") and PD.find("m2524").bgId, 1157, "and by its zone key (what a search result hands on: SV.zonePage)")
-- bug of the wiring round: the battleground list kept from BEFORE the Compendium part loaded (it loads late, on
-- demand) named Darkspear Islands no battleground, so its search result opened the place page. The list now belongs
-- to the part it was read from (WikiPvpData's fresh()): a part that arrives makes it again, and the tree's lines too.
do
  local K = rawget(_G, "KoboldDB")
  local saved, savedPart = K.Compendium, K.parts and K.parts.Compendium
  local realPart = K.part
  K.Compendium = nil
  if K.parts then K.parts.Compendium = nil end
  K.part = function(name) if name == "Compendium" then return nil end return realPart(name) end
  PD.reset()
  local L0 = PD.list()
  ok(not L0.withPart and PD.find("m2524") == nil, "before the part: Darkspear Islands is no battleground")
  local SV = NS.SearchView
  local k0 = SV.zonePage("m2524")
  ok(k0 ~= "battleground", "before the part: its search result is the place page (" .. tostring(k0) .. ")")
  -- the part arrives (loaded on demand)
  K.Compendium = saved
  if K.parts then K.parts.Compendium = savedPart end
  K.part = realPart
  local k1, id1 = SV.zonePage("m2524")
  eq(k1, "battleground", "once the part loaded: Darkspear Islands' search result opens its battleground page")
  eq(PD.find(id1) and PD.find(id1).bgId, 1157, "... page 1157")
  ok(PD.list().withPart and PD.list() ~= L0, "the list was made again from the part")
  -- the tree's lines follow on the next page built
  Wiki.open("pvp")
  local kids = {}
  for _, c in ipairs(Wiki.registered("pvp").children or {}) do kids[#kids + 1] = c.title end
  ok(table.concat(kids, ","):find("Darkspear Islands", 1, true) ~= nil, "the tree names Darkspear Islands (" .. table.concat(kids, ",") .. ")")
end
-- the side picker: Horde only leaves no Alliance person or quest
do
  local m = pageOf(2, PD.me({ side = "H" }), { side = "H" })
  local bad = 0
  for _, r in ipairs(secOf(m, "People").rows) do if r.side == "A" then bad = bad + 1 end end
  for _, r in ipairs(secOf(m, "Quests").rows) do if r.side == "A" then bad = bad + 1 end end
  eq(bad, 0, "Horde picked: no Alliance person or quest")
  -- the seller: my side's first (Kelm Hargunth for the Horde), the picker offers both
  local g = secOf(m, "Goods")
  ok(g and g.picker and #g.picker.options == 2, "two sellers to pick from")
  ok(g and g.note:find("Kelm Hargunth", 1, true), "the Horde's seller first")
end
-- fix round M1-048: who stands inside a battleground's own map (Alterac Valley: Grunnda Wolfheart, the Frostwolf
-- Supply Officer the prototype lists first, and the other sellers inside), read in slices, capped, freed
do
  PD.reset()
  local b = PD.find(1)
  local hst = PD.here(b)
  local steps = 0
  while PD.hereStep(hst) do steps = steps + 1 end
  ok(steps >= 2, "the map's creatures are read in slices (" .. steps .. ")")
  -- the part's creaturesOn alone when it answers a non-empty list (its fifth round is whole: Gaelden Hammersmith
  -- 13216, whom the fourth round's lacked, is in it; the scan merge of the wiring review's fix round is dropped)
  local Cp = KoboldDB.part("Compendium")
  local on = Cp.creaturesOn(1459)
  local onN = type(on) == "table" and #on or 0
  local onHas = false
  for _, id in ipairs(type(on) == "table" and on or {}) do if id == 13216 then onHas = true end end
  ok(onHas, "the reader alone puts Gaelden Hammersmith 13216 on Alterac Valley")
  eq(hst.how, onN > 0 and "creaturesOn" or "scan", "who stands inside: the reader's list alone (" .. onN .. ")")
  ok(hst.scanned <= onN, "no scan after the reader's list (" .. hst.scanned .. " looked at)")
  local hstSet = {}
  for _, r in ipairs(hst.rows) do hstSet[r.npc] = true end
  -- without the call: the scan of the raw records alone
  local realOn = rawget(Cp, "creaturesOn")
  rawset(Cp, "creaturesOn", nil)
  PD.reset()
  local fb = PD.here(b)
  while PD.hereStep(fb) do end
  eq(fb.how, "scan", "without creaturesOn: the scan")
  ok(fb.scanned > 9000, "the scan looks at every creature record (" .. fb.scanned .. ")")
  local fbSet = {}
  for _, r in ipairs(fb.rows) do fbSet[r.npc] = true end
  ok(fbSet[13218], "the scan finds Grunnda Wolfheart too")
  -- the reader's rows are exactly the scan's (the measure behind dropping the merge): nobody missing, nobody extra
  local missing, extra = {}, {}
  for id in pairs(fbSet) do if not hstSet[id] then missing[#missing + 1] = id end end
  for id in pairs(hstSet) do if not fbSet[id] then extra[#extra + 1] = id end end
  eq(#missing, 0, "the reader's list lacks nobody the scan finds (" .. table.concat(missing, ",") .. ")")
  eq(#extra, 0, "the reader's list adds nobody the scan does not find (" .. table.concat(extra, ",") .. ")")
  ok(hstSet[13216] and fbSet[13216], "Gaelden Hammersmith 13216 is on the page either way")
  -- an empty list (today's answer for a map the reader does not know) and nil (the workshop's fix): the scan
  for _, stand in ipairs({ { "empty", function() return {} end }, { "nil", function() return nil end } }) do
    rawset(Cp, "creaturesOn", stand[2])
    PD.reset()
    local e = PD.here(b)
    while PD.hereStep(e) do end
    eq(e.how, "scan", "creaturesOn answering " .. stand[1] .. ": the scan")
    eq(#e.rows, #fb.rows, "creaturesOn answering " .. stand[1] .. ": the scan's rows")
  end
  rawset(Cp, "creaturesOn", function() error("broken") end)
  PD.reset()
  local br = PD.here(b)
  eq(br.how, "scan", "a failing creaturesOn: the scan")
  rawset(Cp, "creaturesOn", realOn)
  PD.reset()
  hst = PD.here(b)
  while PD.hereStep(hst) do end
  local m = pageOf(1, PD.me({ side = "H" }))
  local people = secOf(m, "People").rows
  local got, sellers, here = {}, 0, 0
  for _, r in ipairs(people) do
    got[r.npc] = r
    if r.sells and r.here then sellers = sellers + 1 end
    if r.here then here = here + 1 end
    ok(not Wiki.hidden("creature", r.npc), "AV person " .. tostring(r.name) .. " not left out")
  end
  ok(got[13218] and got[13218].here, "Grunnda Wolfheart <Frostwolf Supply Officer> stands in Alterac Valley's People")
  eq(people[1] and people[1].npc, 13218, "Grunnda Wolfheart first (the prototype's order: the factions' sellers first)")
  ok(sellers >= 13, "the sellers inside Alterac Valley (" .. sellers .. ", the review counted 13)")
  ok(here >= 40 and here <= PD.LIMIT.here, "who stands inside and sells, trains or gives quests (" .. here .. ")")
  eq(colOf(secOf(m, "People"), "does").value(got[13218]), "sells", "Grunnda Wolfheart: sells")
  local g = secOf(m, "Goods")
  ok(g and g.note:find("^Sold by Grunnda Wolfheart"), "the Horde's first seller: Grunnda Wolfheart (" .. tostring(g and g.note) .. ")")
  ok(g and g.picker and #g.picker.options >= 13, "every seller inside to pick from")
  -- the cap
  local keep = PD.LIMIT.here
  PD.LIMIT.here = 5
  PD.reset()
  local capped = PD.here(b)
  while PD.hereStep(capped) do end
  eq(#capped.rows, 5, "at most PD.LIMIT.here creatures kept")
  PD.LIMIT.here = keep
  -- a hidden creature is never kept
  local realHidden = Wiki.hidden
  Wiki.hidden = function(kind, id) if kind == "creature" and id == 13218 then return true end return realHidden(kind, id) end
  PD.reset()
  local hid = PD.here(b)
  while PD.hereStep(hid) do end
  local seen = false
  for _, r in ipairs(hid.rows) do if r.npc == 13218 then seen = true end end
  ok(not seen, "a creature the data leaves out is not kept")
  Wiki.hidden = realHidden
  -- freed with the section's lists
  PD.reset()
  local before = PD.here(b)
  while PD.hereStep(before) do end
  PD.free()
  ok(PD.here(b) ~= before and not PD.here(b).ready, "PD.free lets the map's creatures go")
  -- Warsong Gulch: nobody stands inside who sells, trains or gives quests: People as before
  local mw = pageOf(2, PD.me({ side = "H" }))
  ok(secOf(mw, "People").rows[1].name ~= nil, "Warsong Gulch's People unchanged")
  -- People waits for the map's creatures: loading until both are read
  local st = PD.gather(b)
  local cold = PD.here(b)
  local mc = PD.page(b, { me = PD.me({ side = "H" }), st = st, here = cold })
  ok(secOf(mc, "People").loading and not secOf(mc, "Goods"), "People loading and no seller picked before the map is read")
end
-- fix round M1-048: the picked seller's goods in the prototype's order (its sells list by item id)
do
  local WC = NS.WikiCreature
  local f = { sells = { { item = 19325 }, { item = 17348 }, { item = 19029, mark = "F" }, { item = 19029 }, { item = 17349 } } }
  local rows = PD.sellRows(f)
  local ids = {}
  for i, r in ipairs(rows) do ids[i] = r.item end
  eq(table.concat(ids, ","), "17348,17349,19029,19325", "goods by item id, one line a good")
  local shared = WC.oneSell(f.sells)
  eq(shared[1].item, 19325, "oneSell's shared answer is not sorted in place")
  -- a real seller through WikiData: ascending item ids
  WD.reset()
  local fx = WD.creature(13218, { side = "H" })
  for _ = 1, 4000 do if fx.ready then break end WD.step() end
  local real = PD.sellRows(fx) or {}
  local asc = #real > 10
  for i = 2, #real do if real[i - 1].item >= real[i].item then asc = false end end
  ok(asc, "Grunnda Wolfheart's " .. #real .. " goods in item order")
end
-- other rows of the game's table, junk, unknown
local function built(kind, id)
  local def = Wiki.registered(kind)
  return Wiki.normalise(def.build(id, nil, {}))
end
eq(built("battleground", 1159).lead, Wiki.HIDDEN, "Battle for Gilneas: not known to be in Forever")
eq(built("battleground", 32).lead, Wiki.HIDDEN, "Random Battleground: not a page")
eq(built("battleground", 1169).tag, "Arena", "Mak'gora Arena: an arena, not known to be open")
eq(built("battleground", 1122).lead, Wiki.HIDDEN, "Battle for Blackrock (junk): hidden")
eq(built("battleground", 999).title, "Not in the database", "an id nobody knows")

-- 4. the hub ---------------------------------------------------------------------------------------------------------
local ME = { side = "H", rank = 6, title = "Stone Guard", progress = 0.38, hk = 1284, hkWeek = 212, dk = 0, honorWeek = 4210,
  standing = 312, marks = { [20558] = 14, [20559] = 6, [20560] = 0 }, rep = function(fid) if fid == 889 then return 4240 end end }
local sts = {}
for _, b in ipairs(L) do sts[b.id] = PD.gather(b) end
finishAll(sts)
local bm = PD.battlemasters()
while PD.bmStep(bm) do end
local facs = {}
for _, st in pairs(sts) do for _, f in ipairs(st.factions) do facs[f.id] = f end end
local goods = PD.goods(facs)
local gSteps = 0
while PD.goodsStep(goods) do gSteps = gSteps + 1 end
ok(gSteps > 10, "the goods scan runs in slices (" .. gSteps .. ")")
local me = PD.me(ME)
local hub = PD.hub(L, { me = me, sts = sts, bm = bm, goods = goods })
eq(hub.title, "PvP", "hub title") eq(hub.tag, "Horde", "hub tag: the character's side")
eq(factOf(hub.facts, "Rank").value, "6 \194\183 Horde", "band: rank")
eq(factOf(hub.facts, "Title").value, "Stone Guard", "band: title")
eq(factOf(hub.facts, "Progress").value, "38% to rank 7", "band: progress")
eq(factOf(hub.facts, "Honorable kills").value, "1,284 \194\183 212 this week", "band: kills")
eq(factOf(hub.facts, "Honor this week").value, "4,210 \194\183 standing 312", "band: honour")
eq(factOf(hub.facts, "Deaths").value, nil, "band: deaths, no call in this client: no data yet")
eq(factOf(hub.facts, "Rank points").value, nil, "band: rank points, no data yet")
eq(factOf(hub.facts, "Kills a death").value, nil, "band: kills a death needs deaths: no data yet")
eq(factOf(hub.facts, "Marks of honor").value, "AV 0, AB 6, WSG 14", "band: the marks the game counted")
do
  local empty = PD.hub(L, { me = PD.me({}), sts = sts })
  local n = 0
  for _, l in ipairs(empty.facts) do for _, f in ipairs(l) do if f[2] ~= nil or f.value ~= nil then n = n + 1 end end end
  eq(n, 0, "no answer from the game: every value of the band is no data yet")
end
local H = Wiki.normalise(hub)
eq(H.tabs[1].label .. H.tabs[1].count, "Battlegrounds4", "tab Battlegrounds 4")
eq(H.tabs[2].label, "Rewards", "tab Rewards")
local bgs = PD.bgsSections(L, { me = me, sts = sts, bm = bm })
-- fix round M1-048: the prototype's cards, one facts block a battleground, every card line kept (no table)
do
  local CARD = { "Levels", "Players", "Way in", "Factions", "Quests", "Standing", "Marks" }
  local cards = {}
  for i = 1, 4 do
    local s = bgs[i]
    ok(s.kind == "facts" and s.card == L[i].id, "card " .. i .. " is a facts block (no new kind): " .. tostring(s.kind))
    eq(s.title, L[i].name, "card " .. i .. "'s title")
    -- the heading is the link to the battleground page (the prototype's card); the name is not said again
    ok(s.titleLink and s.titleLink.kind == "battleground" and s.titleLink.id == L[i].id,
      "card " .. i .. "'s heading links to its battleground page")
    local head = s.facts[1][1]
    eq(head[1], "Battleground", "card " .. i .. "'s sub line: Battleground <continent>")
    ok(head[2] ~= L[i].name and not head.link, "card " .. i .. ": no line repeats the name as a link")
    local N = Wiki.normalise({ title = "x", sections = { s } }).sections[1]
    ok(N.titleLink and N.titleLink.kind == "battleground" and N.titleLink.id == L[i].id,
      "card " .. i .. ": the heading link survives the normaliser")
    for j, lbl in ipairs(CARD) do eq(s.facts[j + 1][1][1], lbl, L[i].name .. " card line " .. j) end
    cards[L[i].name] = s
  end
  ok(bgs[5].kind ~= "list" or bgs[5].columns ~= nil, "no battleground table left")
  local wsg = cards["Warsong Gulch"]
  local function line(c, lbl) return factOf(c.facts, lbl).value end
  eq(line(wsg, "Way in"), "Ashenvale (62, 85)", "WSG card: the way in, whole")
  eq(line(wsg, "Factions"), "Warsong Outriders (Horde), Silverwing Sentinels (Alliance)", "WSG card: the factions, whole, mine first")
  eq(line(wsg, "Standing"), "Friendly, 1,240 of 6,000", "WSG's standing from the character's reputation (prototype: Friendly, 1,240 of 6,000)")
  eq(line(wsg, "Marks"), "14 held", "WSG's marks held")
  eq(line(wsg, "Levels"), "10 to 60", "WSG card: levels") eq(line(wsg, "Players"), "1 to 10 a side", "WSG card: players")
  eq(line(cards["Alterac Valley"], "Way in"), "Alterac Mountains (64, 59)", "AV card: the way in")
  eq(wsg.facts[1][1][2], "Kalimdor", "WSG card's sub line: Battleground  Kalimdor (the prototype's Battleground, Kalimdor)")
  eq(line(cards["Darkspear Islands"], "Marks"), nil, "DSI's marks: the game said nothing: no data yet")
  eq(line(cards["Darkspear Islands"], "Way in"), nil, "DSI's way in: no data yet")
  ok(tonumber(line(wsg, "Quests")), "WSG card: its quest count")
  -- while gathering: the factions and the quests say so
  local cold = PD.bgsSections(L, { me = me, sts = {}, bm = bm })
  eq(factOf(cold[1].facts, "Factions").value, "...", "a card still gathering: factions loading")
  -- drawn: the four cards, every line's text whole, and the head a link button
  WPV.reader = function() return ME end
  ok(Comp.open("pvp"), "the hub opens in the window")
  for _ = 1, 4000 do if not Wiki.work() then break end NS.WikiPage.pump(Comp.built and Comp.built.page, 0.3) end
  local v = Comp.view.page
  local heads, rows = 0, 0
  for _, r in ipairs(v.titleLinks or {}) do if r.kind == "battleground" then heads = heads + 1 end end
  for _, r in ipairs(v.linkRows or {}) do if r.kind == "battleground" then rows = rows + 1 end end
  eq(heads, 4, "four card headings drawn as links to the battleground pages")
  eq(rows, 0, "no card line repeats the name as a link")
  do -- a heading's click opens its battleground page; back returns to the hub
    local t = v.titleLinks and v.titleLinks[2]
    local st = t and NS.WikiPage.linkOf and NS.WikiPage.linkOf[t.button]
    ok(st and st.kind == "battleground" and st.id == t.id, "the heading button's target is its battleground")
    if st then
      t.button:Click()
      local cur = Wiki.current()
      ok(cur and cur.kind == "battleground" and cur.id == t.id, "the heading's click opens the battleground page")
      Wiki.back()
      eq(Wiki.current().kind, "pvp", "back to the hub")
    end
  end
  local wayDrawn = false
  for _, t in ipairs(v.facts or {}) do if t:find("Ashenvale (62, 85)", 1, true) then wayDrawn = true end end
  ok(wayDrawn, "Warsong Gulch's way in drawn whole")
end
eq(bgs[5].facts[1][1][2], "Random Battleground, Random Epic Battleground, Battle for Gilneas, Mak'gora Arena (arena)",
  "the game's other rows, not known to be open (the prototype's line)")
do -- review M1-048: where a battlemaster stands is the same every run (sorted maps, up to two names)
  for _, r in ipairs(bgs[7].rows) do
    local _, commas = tostring(r.zone):gsub(",", "")
    ok(commas <= 1, "battlemaster " .. tostring(r.name) .. ": at most two places (" .. tostring(r.zone) .. ")")
  end
  -- the first place is the lowest spawn map's zone (independent of pairs() order)
  local checked = 0
  for _, r in ipairs(bgs[7].rows) do
    local n = NS.DB.npc(r.npc)
    local low
    if type(n) == "table" and type(n.spawns) == "table" then
      for m in pairs(n.spawns) do if tonumber(m) and (not low or tonumber(m) < low) then low = tonumber(m) end end
    else
      local c = KoboldDB.part("Compendium").creature(r.npc)
      low = type(c) == "table" and tonumber(c.map) or nil
    end
    do
      local z = low and KoboldDB.zone("m" .. low)
      if z and z.name then
        checked = checked + 1
        ok(tostring(r.zone):sub(1, #z.name) == z.name, "battlemaster " .. r.name .. " stands first in " .. z.name .. " (" .. tostring(r.zone) .. ")")
      end
    end
  end
  ok(checked >= 20, "battlemasters' places checked (" .. checked .. ")")
end
eq(bgs[6].title, "Marks of honor", "Marks of honor") eq(#bgs[6].rows, 4, "four marks")
eq(bgs[6].rows[4].item, 20558, "the Warsong Gulch mark's item")
eq(bgs[7].title, "Battlemasters", "Battlemasters") eq(#bgs[7].rows, 24, "24 battlemasters (the prototype's)")
ok(bgs[7].note:find("How to win and scoring", 1, true), "the note says scoring is not in the data")
-- rewards
local function rewardsOf(side)
  local S = PD.rewardsSections(L, { me = me, sts = sts, goods = goods, picks = { rside = side } })
  local groups = {}
  for _, g in ipairs(S[2].groups or {}) do groups[g.title] = g end
  return S, groups
end
do
  local S, G = rewardsOf("H")
  eq(S[1].picker.selected, "H", "rewards: the Horde picked")
  eq(S[1].facts[1][1][1], "Rank rewards", "Rank rewards") eq(S[1].facts[1][1][2], nil, "Rank rewards: no data yet")
  eq(S[1].facts[2][1][1], "Mark costs", "Mark costs") eq(S[1].facts[2][1][2], nil, "Mark costs: no data yet")
  ok(G["The Defilers"] ~= nil, "The Defilers' goods (pvp_rw.png)")
  ok(S[2].more and S[2].more.text:find("^show all"), "50 rewards, then show all")
  local names = {}
  for _, s in ipairs(S[1].facts) do names[s[1][1]] = true end
  ok(names["Warsong Outriders"], "Warsong Outriders: no goods in the database (the prototype's gap line)")
  eq(S[3].title, "Rank titles", "Rank titles")
  ok(S[3].text and S[3].text:find("^Private, Corporal") and S[3].text:find("High Warlord, Knight%-Captain$"), "the 28 rank titles in the table's order")
  local _, n = S[3].text:gsub(",", ",")
  eq(n + 1, 28, "28 titles")
  local S2 = PD.rewardsSections(L, { me = me, sts = sts, goods = goods, picks = { rside = "H", rewards = "all" } })
  local found = {}
  for _, g in ipairs(S2[2].groups) do for _, r in ipairs(g.rows) do found[r.name] = r end end
  ok(found["Darkspear Voodoo Seal"] and found["Darkspear Voodoo Seal"].standing == 4, "Darkspear Voodoo Seal: Friendly (the research's list)")
  ok(found["Darkspear Battle Tabard"] and found["Darkspear Battle Tabard"].standing == 7, "Darkspear Battle Tabard: Exalted")
  for _, r in pairs(found) do ok(not Wiki.hidden("item", r.item), "no left-out reward") break end
  local _, GA = rewardsOf("A")
  ok(GA["Theramore Expeditionary Force"] or GA["The League of Arathor"], "the Alliance's factions on the Alliance side")
  ok(not GA["The Defilers"], "no Horde faction on the Alliance side")
  -- carry limits (the part's limitOf, fourth round): after the name exactly when the part gives the item one
  local col = PD.REWARD_COLUMNS[1]
  local Cp = KoboldDB.part("Compendium")
  local withL, bad = 0, 0
  for _, r in pairs(found) do
    local l = Cp.limitOf(r.item)
    local t = col.text(r)
    if l then
      withL = withL + 1
      local want = ((l.flags or 0) % 2 == 1 and "Unique-Equipped: " or "Unique: ") .. l.name .. " (" .. l.quantity .. ")"
      if t ~= r.name .. "  " .. want then bad = bad + 1 end
    elseif t ~= r.name then bad = bad + 1 end
  end
  eq(bad, 0, "rewards: the limit after the name exactly when the part has one (" .. withL .. " with one)")
  -- a stand-in limit, then none without the call
  local realL = rawget(Cp, "limitOf")
  rawset(Cp, "limitOf", function(id) if id == 19024 then return { name = "Talisman of Battle", quantity = 1, flags = 1 } end end)
  eq(col.text({ item = 19024, name = "Arena Grand Master" }), "Arena Grand Master  Unique-Equipped: Talisman of Battle (1)",
    "rewards: the prototype's words, Unique-Equipped")
  rawset(Cp, "limitOf", function(id) return { name = "Stack", quantity = 5, flags = 0 } end)
  eq(PD.GOODS_COLUMNS[1].text({ item = 1, name = "X" }), "X  Unique: Stack (5)", "goods: Unique with its quantity")
  rawset(Cp, "limitOf", nil)
  eq(col.text({ item = 19024, name = "Arena Grand Master" }), "Arena Grand Master", "without limitOf: the name alone")
  rawset(Cp, "limitOf", realL)
end

-- 5. the env ---------------------------------------------------------------------------------------------------------
do
  local saved = {}
  local names = { "UnitPVPRank", "GetPVPRankInfo", "GetPVPRankProgress", "GetPVPLifetimeStats", "GetPVPThisWeekStats",
    "GetPVPLastWeekStats", "GetItemCount" }
  for _, n in ipairs(names) do saved[n] = rawget(_G, n) end
  local savedItem = rawget(_G, "C_Item")
  local savedCur = rawget(_G, "C_CurrencyInfo")
  _G.C_Item = nil
  _G.C_CurrencyInfo = { GetCurrencyInfo = function(id) if id == 3468 then return { quantity = 21900 } end end }
  _G.UnitPVPRank = function(u) return u == "player" and 10 or 0 end
  _G.GetPVPRankInfo = function(id) return "Stone Guard", id - 4 end
  _G.GetPVPRankProgress = function() return 0.38 end
  _G.GetPVPLifetimeStats = function() return 1284, 3, 6 end
  _G.GetPVPThisWeekStats = function() return 212, 4210 end
  _G.GetPVPLastWeekStats = function() return 100, 0, 999, 312 end
  _G.GetItemCount = function(id) if id == 20558 then return 14 end return 0 end
  WPV.reader = nil
  local r = dofile and nil
  -- the shipped reader is the module's own function: put it back by reloading the file
  local chunk = assert(loadfile(ADDON .. "/WikiPvp.lua"))
  chunk("KoboldsCandle", NS)
  r = WPV.read()
  eq(r.rank, 6, "env: rank 6 (UnitPVPRank 10)") eq(r.title, "Stone Guard", "env: title")
  eq(r.progress, 0.38, "env: progress") eq(r.hk, 1284, "env: lifetime kills") eq(r.dk, 3, "env: dishonorable kills")
  eq(r.hkWeek, 212, "env: kills this week") eq(r.honorWeek, 4210, "env: honour this week") eq(r.standing, 312, "env: standing")
  eq(r.marks[20558], 14, "env: marks held (GetItemCount)")
  eq(r.deaths, nil, "env: no deaths call") eq(r.rankPoints, 21900, "env: rank points (currency 3468)")
  _G.C_CurrencyInfo = { GetCurrencyInfo = function() error("refused") end }
  eq(WPV.read().rankPoints, nil, "env: a currency call that raises gives no rank points")
  _G.C_CurrencyInfo = { GetCurrencyInfo = function() return { quantity = "lots" } end }
  eq(WPV.read().rankPoints, nil, "env: a non-number quantity is not taken")
  _G.GetPVPLifetimeStats = function() error("refused") end
  _G.GetPVPThisWeekStats = function() return "many", {} end
  _G.UnitPVPRank = nil
  r = WPV.read()
  eq(r.hk, nil, "env: a call that raises gives nothing") eq(r.honorWeek, nil, "env: a non-number is not taken")
  eq(r.rank, nil, "env: a missing call gives nothing")
  for _, n in ipairs(names) do _G[n] = saved[n] end
  _G.C_Item = savedItem
  _G.C_CurrencyInfo = savedCur
end

-- 6. in the real window, data in slices ------------------------------------------------------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local n = 0
  for _ = 1, max or 6000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
PD.reset()
WD.reset()
Wiki.reset()
WPV.reader = function() return ME end
ok(Comp.open("battleground", 2), "a battleground page opens in the window")
eq(Comp.view.page.title, "Warsong Gulch", "it opens at once with its name")
ok((Comp.view.page.loading or 0) > 0, "People and Quests show the quiet loading line at open (" .. tostring(Comp.view.page.loading) .. ")")
ok(Wiki.work() ~= nil, "the page has work waiting")
local p = page()
p:ScrollTo(80)
local before = p.scroll
local pumps = pumpAll()
ok(pumps >= 2, "it fills in over several pumps (" .. pumps .. ")")
eq(Wiki.work(), nil, "no work left")
eq(page().scroll, before, "the page's scroll is kept over the refreshes")
eq(Comp.view.page.loading, 0, "no loading line once done")
local secs = {}
for _, r in ipairs(page().view.sections) do if r.title then secs[#secs + 1] = r.title end end
eq(table.concat(secs, ","), "People,Goods,Quests", "the drawn blocks")
-- leaving cancels the seller's WikiData facts; nothing late reaches the next page
PD.reset()
WD.reset()
Wiki.reset()
Comp.open("battleground", 2)
for _ = 1, 400 do
  if not Wiki.work() then break end
  local st = PD.gather(PD.find(2))
  if st.ready then break end
  WP.pump(page(), 0.01)
end
Wiki.rebuild()
Wiki.model()
local w = Wiki.work()
WP.pump(page(), 0.001)
local fA
for _, v in ipairs(PD.vendors(PD.gather(PD.find(2)), "H")) do fA = WD.creature(v.npc, { side = "H" }) break end
local progA = fA and fA.progress
Comp.open("battleground", 1157)
ok(fA and (fA.cancelled or fA.ready), "leaving the page cancels the seller's facts (or they were done)")
pumpAll()
if fA and fA.cancelled then eq(fA.progress, progA, "the cancelled facts were never filled further") end
eq(Comp.view.page.title, "Darkspear Islands", "the next page is shown")
eq(Wiki.current().id, 1157, "and stays the current page")
-- the hub: the Rewards tab is kept over the refreshes
Wiki.reset()
Comp.open("pvp")
Wiki.setTab("rewards")
pumpAll()
eq(Wiki.current().tab, "rewards", "the hub's tab is kept over the refreshes")
local tabs = {}
for _, t in ipairs(Comp.view.page.tabs or {}) do if t.cur then tabs[#tabs + 1] = t.label end end
eq(tabs[1], "Rewards", "Rewards drawn as the chosen tab")
eq(Comp.view.page.loading, 0, "the rewards are in")
ok((Comp.view.page.nodata or 0) >= 2, "Rank rewards and Mark costs drawn as no data yet")
-- the tree: a battleground's line is the current one
Comp.open("battleground", 2)
local tr = Wiki.tree()
local cur
for _, r in ipairs(tr.rows) do if r.cur then cur = r end end
ok(cur and cur.title == "Warsong Gulch" and cur.depth == 1, "the tree marks Warsong Gulch under PvP")
-- leaving the section frees its gathered lists (at once here)
Comp.open("creature", 3715)
WPV.left(true)
ok(PD.battlemasters().ready == false, "left: the gathered lists are let go")

-- 7. without the Compendium part --------------------------------------------------------------------------------------
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
ok(client.kdb.load(true), "Kobold DB reloads without the Compendium part")
client.kdb.OPTIONAL = ALL
PD.reset()
WD.reset()
local L2 = PD.list()
eq(#L2, 3, "without the part: the three zones of kind battleground")
ok(not L2.withPart, "and it knows the part is missing")
local okHub, hm = pcall(PD.hub, L2, { me = PD.me({}) })
ok(okHub, "the hub builds without the part: " .. tostring(hm))
local okPage, pm = pcall(pageOf, "m1460", PD.me({}))
ok(okPage and pm and pm.title == "Warsong Gulch", "Warsong Gulch's page builds without the part")
if okPage and pm then
  eq(boxRow(pm, "The record", "Players").value, nil, "without the part: players no data yet")
  eq(boxRow(pm, "The record", "Brackets").value, nil, "without the part: brackets no data yet")
end
local bm2 = PD.battlemasters()
while PD.bmStep(bm2) do end
ok(bm2.missing, "without the part: battlemasters not known")

eq(#caughtLog, 0, "no error caught (" .. tostring(caughtLog[1]) .. ")")
finish()
