-- tests/lua/wikidungeon_test.lua: the Compendium's dungeon and raid pages (WikiDungeon.lua, ticket M1-046,
-- notes/wiki-dungeon.md) through the stand-in client, the whole addon in .toc order with every Kobold DB part.
--   luajit tests/lua/wikidungeon_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. The file is logic: no game call.
--   2. Without the Compendium part: the pages build; lockout and players are "no data yet".
--   3. With the part: 31 open instances (28 dungeons, 3 raids), the closed raids hidden; the id forms ("m306",
--      "d16597", 306, 289) all reach one page.
--   4. 12 real instances against the prototype's data (prototype/data/dungeons.js, the values below taken from it):
--      name, door, quests, bosses in order, floors, lockout; the blocks in the prototype's order; boss links to
--      creature pages (WikiMap.bossNpcs), their loot merged one line per item (WikiCreature's merge).
--   5. The landing: dungeons by level, raids; the columns.
--   6. In the window: the page opens at once, fills in slices (bosses, scan, loot); the floor picker, scroll and
--      "show all" are kept over refreshes; leaving cancels the work and nothing late reaches the next page.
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
  say(("wikidungeon_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only -------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/WikiDungeon.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_Item", "C_Spell",
    "GetItemInfo", "GetSpellInfo", "debugprofilestop", "SetScript", "SetMapID", "GetInstanceInfo" }) do
    ok(not code:find(g, 1, true), "WikiDungeon.lua makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "no goto, no bit")
end

-- the addon with every part but the Compendium part (loaded in section 3)
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("wikidungeon_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
-- the client knows its own dungeon map tiles (as bosslist_mock.lua stands them in)
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp, WD, WG = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiData, NS.WikiDungeon
if not ok(type(WG) == "table", "WikiDungeon exists") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end
ok(Wiki.registered("dungeon") and Wiki.registered("dungeons"), "both page kinds are registered")
eq(Wiki.registered("dungeon").section, "dungeons", "a dungeon page is in Dungeons and raids")

local function titles(m)
  local out, by = {}, {}
  for _, s in ipairs(m.sections or {}) do
    out[#out + 1] = s.title or s.kind
    if s.title then by[s.title] = s end
  end
  return out, by
end
local function factOf(m, label)
  for _, line in ipairs(m.facts or {}) do for _, f in ipairs(line) do if (f.label or f[1]) == label then return f end end end
end
local function infoRow(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then for _, r in ipairs(g.rows) do if r.label == label then return r end end end
  end
end
local function modelOf(key, opts)
  local d = WG.gather(key, { now = true, floor = opts and opts.floor })
  return Wiki.normalise(WG.model(d, opts)), d
end

-- 2. without the Compendium part ---------------------------------------------------------------------------------------
do
  local m = modelOf("m306")
  eq(m.title, "Scholomance", "without the part: Scholomance builds")
  local lock = factOf(m, "Lockout")
  ok(lock and (lock.value == nil or lock.value == ""), "without the part: lockout no data yet")
  ok(m.sub:find("players", 1, true) and m.sub:find("no data yet", 1, true), "without the part: players no data yet (" .. m.sub .. ")")
  -- without the part's hidden list only the three raids known open are shown (review 2026-12-13)
  local raids = {}
  for _, r in ipairs(WG.instances().list) do if r.kind == "raid" then raids[#raids + 1] = r.key end end
  table.sort(raids)
  eq(table.concat(raids, ","), "d16597,d16871,m248", "without the part: only the open raids are listed")
  eq(Wiki.normalise(WG.build("m232")).lead, Wiki.HIDDEN, "without the part: Molten Core is not known to be in Forever")
end

-- 3. with the part -----------------------------------------------------------------------------------------------------
local okP, whyP = client.kdb.part("KoboldDB_Compendium")
if not ok(okP, "the Compendium part loads: " .. tostring(whyP)) then finish() end
WD.reset()
WG.forget()
WG.resetScan()
WG.forgetLand()
WG.register()
local I = WG.instances()
local nD, nR = 0, 0
for _, r in ipairs(I.list) do if r.kind == "raid" then nR = nR + 1 else nD = nD + 1 end end
eq(nD, 28, "28 open dungeons")
eq(nR, 3, "3 open raids")
for _, k in ipairs({ "m248", "d16597", "d16871" }) do ok(I.byKey[k] ~= nil, "open raid " .. k .. " listed") end
for _, k in ipairs({ "m166", "m232", "m233", "m247", "m287", "m320" }) do
  ok(I.byKey[k] == nil, "closed raid " .. k .. " not listed")
  local hm = Wiki.normalise(WG.build(k))
  eq(hm.lead, Wiki.HIDDEN, "closed raid " .. k .. ": the page says not known to be in Forever")
end
eq(WG.keyOf("m306"), "m306", "the key itself")
eq(WG.keyOf(306), "m306", "the zone's map number")
eq(WG.keyOf(289), "m306", "the game's instance id")
eq(WG.keyOf("d16597"), "d16597", "a new raid's key")
eq(WG.keyOf(16597), "d16597", "a new raid's zone number")
eq(WG.keyOf(2981), "d16597", "a new raid's instance id")
eq(WG.keyOf(1422), nil, "a zone that is no dungeon")
local tree = Wiki.registered("dungeons").children
eq(#tree, 32, "the Browse tree: All dungeons and raids and the 31 instances")
eq(tree[1].kind, "dungeons", "the first line is All dungeons and raids")

-- 4. a dozen against the prototype -------------------------------------------------------------------------------------
-- from prototype/data/dungeons.js: entrance [map, x, y], quests, bosses (count, first two), floors with a box, lockout
local EXPECT = {
  { key = "m306", name = "Scholomance", ent = { 1422, 69.7, 73.2 }, quests = 12, bosses = 14, b1 = "Kirtonos", b2 = "Jandice Barov", floors = 4, lock = "No lockout (5 players)", players = 5 },
  { key = "m291", name = "The Deadmines", ent = { 1436, 42.5, 71.7 }, quests = 6, bosses = 8, b1 = "Rhahk'Zor", b2 = "Sneed", floors = 2, lock = "No lockout (5 players)" },
  { key = "m280", name = "Maraudon", ent = { 1443, 29.1, 62.5 }, quests = 13, bosses = 8, b1 = "Noxxion", b2 = "Razorlash", floors = 2 },
  { key = "m242", name = "Blackrock Depths", ent = { 1427, 34.8, 85.3 }, quests = 43, bosses = 22, b1 = "High Interrogator Gerstahn", b2 = "Lord Roccor", floors = 2 },
  { key = "m213", name = "Ragefire Chasm", ent = { 1454, 52.6, 49 }, quests = 6, bosses = 4, b1 = "Oggleflint", b2 = "Taragaman the Hungerer", floors = 1 },
  { key = "m225", name = "The Stockade", ent = { 1453, 52.41, 70.01 }, quests = 6, bosses = 5, b1 = "Targorr the Dread", b2 = "Kam Deepfury", floors = 1 },
  { key = "m253", name = "Blackrock Spire", ent = { 1427, 34.8, 85.3 }, quests = 38, bosses = 15, b1 = "Highlord Omokk", b2 = "Shadow Hunter Vosh'gajin", floors = 6, players = 10 },
  { key = "d16620", name = "Alcaz Prison", ent = { 1445, 75.27, 14.09 }, quests = 15, bosses = 5, b1 = "Overseer Wrex", b2 = "Tidemistress Ca'zass" },
  { key = "d16919", name = "The Hall of Thanes", ent = { 1455, 27.63, 47.83 }, quests = 4, bosses = 4, b1 = "Faldrim Anvilmar", b2 = "Infurnus" },
  { key = "m248", name = "Onyxia's Lair", ent = { 1445, 52.6, 76.8 }, quests = 1, bosses = 1, b1 = "Onyxia", floors = 1, lock = "Weekly lockout (seen in game)", raid = true },
  { key = "d16597", name = "Hyjal Summit", quests = 0, bosses = 13, b1 = "Bandalar, Summit Guardian", b2 = "Old Gloomlurker", lock = "Weekly lockout (seen in game)", raid = true, noArt = true },
  { key = "d16871", name = "The Barrow Deeps", quests = 0, bosses = 5, b1 = "Chillhowl", b2 = "Amethrax", lock = "Weekly lockout (seen in game)", raid = true, noArt = true },
}
local ORDER = { "map", "Bosses", "Drops", "Boss fights", "Monsters", "Quests inside" }
local linkedBosses, bossesSeen, lootBosses = 0, 0, 0
for _, e in ipairs(EXPECT) do
  local tag = e.name .. " (" .. e.key .. ")"
  local m, d = modelOf(e.key)
  eq(m.title, e.name, tag .. ": title")
  eq(m.tag, e.raid and "Raid" or "Dungeon", tag .. ": kind")
  local order = titles(m)
  eq(table.concat(order, ","), table.concat({ e.noArt and "facts" or "map", "Bosses", "Drops", "Boss fights", "Monsters", "Quests inside" }, ","),
    tag .. ": blocks in the prototype's order")
  local _, by = titles(m)
  -- the door
  local z = factOf(m, "Zone")
  if e.ent then
    ok(z and z.link and z.link.kind == "place" and z.link.id == e.ent[1], tag .. ": the door's zone links to its place page")
    eq(factOf(m, "At").value, string.format("%.1f, %.1f", e.ent[2], e.ent[3]), tag .. ": the door's coordinates")
    ok(m.infobox.picture and m.infobox.picture.map == e.ent[1], tag .. ": the info box's map is the door's zone (Show on map)")
  else
    ok(z and (z.value == nil or z.value == ""), tag .. ": no door: no data yet")
    ok(m.infobox.picture == nil, tag .. ": no door map")
  end
  ok(factOf(m, "Key or quest to enter") and factOf(m, "Key or quest to enter").value == nil, tag .. ": keys: no data yet")
  if e.lock then eq(factOf(m, "Lockout").value, e.lock, tag .. ": lockout") end
  if e.players then ok(m.sub:find(e.players .. " players", 1, true), tag .. ": players in the sub line (" .. m.sub .. ")") end
  -- bosses in the game's order, each a creature link where one is known
  local B = by.Bosses
  eq(#B.rows, e.bosses, tag .. ": bosses")
  eq(B.rows[1] and B.rows[1].name, e.b1, tag .. ": first boss")
  if e.b2 then eq(B.rows[2] and B.rows[2].name, e.b2, tag .. ": second boss") end
  for i, r in ipairs(B.rows) do
    eq(r.order, i, tag .. ": boss " .. i .. " numbered in order")
    bossesSeen = bossesSeen + 1
    local l = B.link(r)
    -- every boss opens its boss page (fix round); the creature behind it is found where it can be
    ok(l and l.kind == "dungeon" and l.id == e.key and l.variant == "boss:" .. r.id, tag .. ": " .. r.name .. " links to its boss page")
    if r.npc then linkedBosses = linkedBosses + 1 end
  end
  -- loot: one line per item a boss
  for _, g in ipairs(by.Drops.groups or {}) do
    lootBosses = lootBosses + 1
    local seen, dup = {}, nil
    for _, r in ipairs(g.rows) do if seen[r.item] then dup = r.item end seen[r.item] = true end
    ok(dup == nil, tag .. ": " .. g.title .. ": one line per item (" .. tostring(dup) .. ")")
    ok(#g.rows <= WG.LOOT_LIMIT, tag .. ": " .. g.title .. ": at most " .. WG.LOOT_LIMIT .. " lines before show all")
  end
  ok(by["Boss fights"].note and by["Boss fights"].note:find("no data yet", 1, true), tag .. ": abilities, damage and timings no data yet")
  -- quests (the prototype's count; loose: its snapshot is older)
  local nq = #by["Quests inside"].rows
  ok(math.abs(nq - e.quests) <= math.max(1, e.quests * 0.25), tag .. ": quests inside " .. nq .. " (prototype " .. e.quests .. ")")
  for _, r in ipairs(by["Quests inside"].rows) do
    eq(by["Quests inside"].link(r, "name").kind, "quest", tag .. ": a quest links to its page")
    break
  end
  -- the map
  if e.noArt then
    ok(d.floors == nil, tag .. ": no map art")
  elseif e.floors then
    local mp = m.sections[1]
    ok(mp.kind == "map" and type(mp.map.art) == "table", tag .. ": the floor's picture is an art map")
    local nf = d.floors and d.floors.n or 0
    ok(nf >= e.floors, tag .. ": floors " .. nf .. " (prototype's painted " .. e.floors .. ")")
    if nf > 1 then eq(#mp.picker.options, nf, tag .. ": the floor picker has every floor") end
  end
  -- monsters inside: no boss among them
  for _, r in ipairs(by.Monsters.rows) do
    for _, b in ipairs(B.rows) do ok(r.id ~= b.npc, tag .. ": a boss is not listed as a monster") end
  end
end
ok(linkedBosses * 10 >= bossesSeen * 6, "most bosses link to a creature page (" .. linkedBosses .. " of " .. bossesSeen .. ")")
ok(lootBosses >= 20, "bosses with loot shown (" .. lootBosses .. ")")
do
  -- Scholomance in detail: Darkmaster Gandling, his loot merged by WikiCreature's rule, a floor's marks numbered
  local m, d = modelOf("m306", { all = true })
  local _, by = titles(m)
  local gand
  for _, r in ipairs(by.Bosses.rows) do if r.name == "Darkmaster Gandling" then gand = r end end
  ok(gand and gand.npc == 1853, "Darkmaster Gandling's creature is 1853 (" .. tostring(gand and gand.npc) .. ")")
  local g
  for _, x in ipairs(by.Drops.groups) do if x.title:find("Darkmaster Gandling", 1, true) then g = x end end
  ok(g and #g.rows > WG.LOOT_LIMIT, "Gandling's whole loot shows once picked (" .. tostring(g and #g.rows) .. ")")
  local f = WD.creature(1853, { now = true, side = "A" })
  local groups = NS.WikiCreature.dropGroups(f.drops)
  local kill
  for _, x in ipairs(groups) do if x.how == "kill" then kill = x.rows end end
  eq(g and #g.rows, kill and #kill, "Gandling's lines are WikiCreature's merged kill lines")
  ok(gand.health ~= nil, "Gandling's health measured in Forever (" .. tostring(gand.health) .. ")")
  ok(gand.logged and gand.logged:find("kills of", 1, true), "Gandling's logged fights (" .. tostring(gand.logged) .. ")")
  ok(m.lead:find("Western Plaguelands", 1, true), "the lead names the door's zone")
  ok(d.levels and d.levels.lo >= 55 and d.levels.hi <= 62, "Scholomance levels ~ (" .. tostring(d.levels and d.levels.lo) .. " to " .. tostring(d.levels and d.levels.hi) .. ")")
  local total = 0
  for i = 1, d.floors.n do
    for _, mk in ipairs(d.floors.marks[i]) do ok(type(mk.text) == "number", "a mark carries its boss's number") total = total + 1 end
  end
  ok(total >= 10, "Scholomance's bosses are marked on its floors (" .. total .. ")")
  local m2, d2 = modelOf("m306", { floor = 2 })
  eq(d2.floor, 2, "a picked floor is shown")
  eq(m2.sections[1].picker.selected, "2", "the picker marks it")
  eq(m2.sections[1].map.floor, 2, "and the map draws it")
end

do
  local m, d = modelOf("m306")
  say("sample: " .. m.sub .. " | " .. m.lead)
  local _, by = titles(m)
  for i, r in ipairs(by.Bosses.rows) do if i <= 4 then say(("  %d %s npc=%s lv=%s place=%s hp=%s logged=%s"):format(r.order, r.name, tostring(r.npc), tostring(r.level), tostring(r.place), tostring(r.health), tostring(r.logged))) end end
  say("  monsters " .. #by.Monsters.rows .. ", quests " .. #by["Quests inside"].rows .. ", drops groups " .. #by.Drops.groups .. ", floor " .. tostring(d.floor) .. " of " .. tostring(d.floors and d.floors.n))
end

-- 4b. the fix round (review of 2026-12-13) -----------------------------------------------------------------------------
local WM = NS.WikiMap
local function allBossLinks()
  local n, linked, rows, encs = 0, 0, {}, {}
  for _, rec in ipairs(WG.instances().list) do
    local d = WG.gather(rec.key, {})
    -- resolve only (no facts): the job's first step
    local job = d.job
    job.work.step()
    local d2 = WG.gather(rec.key, { job = job })
    for _, b in ipairs(d2.bosses) do
      n = n + 1
      if b.npc then linked = linked + 1 end
      rows[rec.key .. ":" .. b.name] = b.npc or false
      encs[rec.key .. ":" .. b.name] = type(b.ids) == "table" and b.ids or b.id
    end
  end
  return n, linked, rows, encs
end
-- the prototype's tie (EG Link's npcs, prototype/data/dungeons.js) as a stand-in of KoboldDB.Compendium.bossNpc
local PROTO_TIE = {}
do
  local h = io.open("../docs/work/kobolds-compendium/prototype/data/dungeons.js", "r")
  local s = h and h:read("*a") or ""
  if h then h:close() end
  for enc, npcs in s:gmatch('%[(%d+),"[^"]*",%-?%d+,%d+,%[([%d,]*)%]') do
    local first = tonumber(npcs:match("^(%d+)"))
    if first then PROTO_TIE[tonumber(enc)] = first end
  end
end
ok(next(PROTO_TIE) ~= nil, "the prototype's boss tie is read")
local Cp = KoboldDB.part("Compendium")
local SHIPPED_TIE = Cp.bossNpc         -- the part being rebuilt offers it; the older one has none: both ways hold
do
  -- without the database's tie (taken away here when the part has it): exact names; a creature known to stand only
  -- elsewhere is never taken
  Cp.bossNpc = nil
  WM.npcOf = {}
  local n0, l0, rows0 = allBossLinks()
  say(("wikidungeon_test: bosses with a creature, without bossNpc: %d of %d"):format(l0, n0))
  eq(n0, 272, "272 bosses in the 31 open instances")
  eq(rows0["d16544:Mana Elemental"], false, "City of Dalaran's Mana Elemental is not the world's 240352 (plain text)")
  ok(rows0["m306:Darkmaster Gandling"] == 1853, "Gandling still found by his name")
  -- the rule on made-up candidates: one on the map wins; two elsewhere: none
  eq(WM.standsOn(240352, { 16544, 2959 }, false), "elsewhere", "240352 stands elsewhere (map 1430)")
  -- with a stand-in of the database's tie, asked first
  local asked = 0
  Cp.bossNpc = function(enc) asked = asked + 1 if enc == 3301 then return 14689 end return PROTO_TIE[enc] end
  WM.npcOf = {}
  local n1, l1, rows1 = allBossLinks()
  say(("wikidungeon_test: bosses with a creature, with a bossNpc stand-in (the prototype's tie): %d of %d"):format(l1, n1))
  ok(asked > 0, "bossNpc is asked")
  eq(rows1["d16544:Mana Elemental"], 14689, "with the tie: Mana Elemental is 14689")
  eq(rows1["m306:Kirtonos"], 10506, "with the tie: Kirtonos is 10506 (Kirtonos the Herald)")
  ok(l1 > l0, "the tie links more bosses (" .. l1 .. " > " .. l0 .. ")")
  -- a tie that raises or answers nonsense falls back to the name
  Cp.bossNpc = function() error("broken") end
  eq(WM.bossNpc("Darkmaster Gandling", { 306, 289 }, 2801), 1853, "a raising bossNpc: the name still finds Gandling")
  Cp.bossNpc = function() return "x" end
  eq(WM.bossNpc("Darkmaster Gandling", { 306, 289 }, 2801), 1853, "a nonsense answer: the name")
  -- with the shipped part's own tie (when it has one): every boss it ties is a link to that creature; the others
  -- keep the name fallback's answer; it links at least as many bosses as the names alone
  Cp.bossNpc = SHIPPED_TIE
  WM.npcOf = {}
  if type(SHIPPED_TIE) == "function" then
    local n2, l2, rows2, encs2 = allBossLinks()
    say(("wikidungeon_test: bosses with a creature, with the shipped bossNpc: %d of %d"):format(l2, n2))
    eq(n2, 272, "with the shipped tie: still 272 bosses")
    local tied, agree, kept, keptOk = 0, 0, 0, 0
    for k, npc in pairs(rows2) do
      local t = WM.tiedNpc(encs2[k])
      if t then
        tied = tied + 1
        if npc == t then agree = agree + 1 else say("  tie not taken: " .. k .. " " .. tostring(npc) .. " ~= " .. t) end
      else
        kept = kept + 1
        if npc == rows0[k] then keptOk = keptOk + 1 else say("  untied boss changed: " .. k) end
      end
    end
    ok(tied > 0, "the shipped tie ties some bosses (" .. tied .. ")")
    eq(agree, tied, "every boss the shipped tie names is a link to that creature")
    eq(keptOk, kept, "a boss it does not tie keeps the name's answer (" .. kept .. ")")
    ok(l2 >= l0, "the shipped tie links at least as many bosses as the names (" .. l2 .. " >= " .. l0 .. ")")
    local me = WM.tiedNpc(encs2["d16544:Mana Elemental"])
    eq(rows2["d16544:Mana Elemental"], me or false,
      "City of Dalaran's Mana Elemental: the tie's creature, else plain text (never the world's 240352)")
  else
    say("wikidungeon_test: the shipped Compendium part has no bossNpc: the name fallback alone")
  end
  WM.npcOf = {}
end
do
  -- 3. the boss order: the Compendium part's bossOrder (its fifth round: the client's DungeonEncounter.OrderIndex),
  -- the order the prototype sorts by (prototype/data/dungeons.js, a boss row's third value). Every open instance:
  -- the prototype's OrderIndex never goes down along the page's list, the dungeon page, the boss page's Before / Next
  -- and the map panel agree; Blackfathom Deeps, Gnomeregan and Sunken Temple (which the Maps part's order differed on)
  -- by name.
  local PO = {}
  do
    local h = io.open("../docs/work/kobolds-compendium/prototype/data/dungeons.js", "r")
    local s = h and h:read("*a") or ""
    if h then h:close() end
    for enc, o in s:gmatch('%[(%d+),"[^"]*",(%-?%d+),%d+,%[') do PO[tonumber(enc)] = tonumber(o) end
  end
  ok(next(PO) ~= nil, "the prototype's boss order is read")
  ok(type(Cp.bossOrder) == "function", "the shipped part has bossOrder")
  local down = {}
  for _, rec in ipairs(WG.instances().list) do
    local rows = WG.bossRows(rec.key)
    local last
    for i, r in ipairs(rows) do
      eq(r.order, i, rec.key .. ": boss " .. i .. " numbered in order")
      local o = PO[r.id]          -- the prototype has one row a shipped encounter: the row's own
      if o then
        if last and o < last then down[#down + 1] = rec.key .. ":" .. r.name end
        last = o
      end
    end
  end
  eq(#down, 0, "every open instance's bosses in the prototype's order (" .. table.concat(down, ", ") .. ")")
  -- the prototype's first two (dungeons.js sorted by OrderIndex)
  local WANT = { m221 = "Ghamoo-ra,Lady Sarevess", m226 = "Grubbis,Viscous Fallout", m220 = "Atal'alarion,Festering Rotslime" }
  for _, k in ipairs({ "m221", "m226", "m220" }) do
    local d = WG.gather(k, { now = true })
    local a = {}
    for i, x in ipairs(d.bosses) do a[i] = x.name end
    local got = table.concat(a, ",")
    if WANT[k] then ok(got:sub(1, #WANT[k]) == WANT[k], k .. ": bosses as the prototype (" .. got .. ")") end
    -- the boss page's Before / Next follow the same order
    local r2 = d.bosses[2]
    if r2 then
      local bm = WG.bossModel(k, r2.id, {})
      ok(bm.sub:find("boss 2 of " .. #d.bosses, 1, true) ~= nil, k .. ": " .. r2.name .. " is boss 2 (" .. bm.sub .. ")")
    end
    -- WikiMap's boss list (the summary's data; its panel on the game's map went with slice S10) is in the same order
    local MP = NS.WikiMap
    if type(MP.bossesOf) == "function" then
      local l = MP.bossesOf(k)
      local b = {}
      for i, x in ipairs(l and l.rows or {}) do b[i] = x.name end
      eq(table.concat(b, ","), got, k .. ": WikiMap's boss list has them in the page's order")
    end
  end
  -- without the part's bossOrder: the Maps part's list order, as before
  local realBO = rawget(Cp, "bossOrder")
  rawset(Cp, "bossOrder", nil)
  local l0 = NS.Dungeon.bossList("m221")
  local r0 = WG.bossRows("m221")
  eq(r0[1] and r0[1].name, l0 and l0.rows[1].name, "no bossOrder: the Maps part's order")
  rawset(Cp, "bossOrder", function() error("broken") end)
  r0 = WG.bossRows("m221")
  eq(r0[1] and r0[1].name, l0 and l0.rows[1].name, "a failing bossOrder: the Maps part's order")
  rawset(Cp, "bossOrder", realBO)

  -- 3b. chests (the part's fifth round): a fight whose loot is in a chest (bossChests: The Seven 169243 in Blackrock
  -- Depths, Prince Tortheldrin and King Gordok in Dire Maul) and the chests standing inside (chestsIn), on the dungeon
  -- page's Drops, the boss page's Drops and the Loot page's Chests (the prototype's left column)
  local WDd = NS.WikiData
  ok(type(Cp.bossChests) == "function" and type(Cp.chestsIn) == "function", "the shipped part has bossChests and chestsIn")
  local dB = WG.gather("m242", { now = true })
  local seven
  for _, b in ipairs(dB.bosses) do if b.name == "The Seven" then seven = b end end
  ok(seven and seven.chests and seven.chests[1].id == 169243, "The Seven's loot is in chest 169243")
  local chestRows = WDd.objectDrops(169243) or {}
  ok(#chestRows > 0, "the chest has drops (" .. #chestRows .. ")")
  local have = {}
  for _, r in ipairs(seven and seven.drops or {}) do have[r.item] = true end
  local missing, hiddenIn = 0, 0
  for _, r in ipairs(chestRows) do
    if not have[r.item] then missing = missing + 1 end
    if WDd.hidden("item", r.item) then hiddenIn = hiddenIn + 1 end
  end
  eq(missing, 0, "The Seven's drops on the dungeon page hold the chest's")
  eq(hiddenIn, 0, "no left-out item among the chest's drops")
  local bm7 = WG.bossModel("m242", seven and seven.id or 243, {})
  local drop7
  for _, s in ipairs(bm7.sections) do if s.title == "Drops" then drop7 = s end end
  local chestGroup
  for _, g in ipairs(drop7 and drop7.groups or {}) do if g.rows == chestRows or #g.rows == #chestRows and g.title ~= "When killed" then chestGroup = g end end
  ok(chestGroup ~= nil, "the boss page's Drops has the chest's group (" .. tostring(chestGroup and chestGroup.title) .. ")")
  local lm = WG.lootModel(dB, nil, nil, {})
  local chestBox
  for _, g in ipairs(lm.infobox.groups) do if g.title == "Chests" then chestBox = g end end
  eq(chestBox and #chestBox.rows, #WG.chestsOf(dB), "the Loot page lists every chest inside (" .. tostring(chestBox and #chestBox.rows) .. ")")
  ok(#WG.chestsOf(dB) == #(Cp.chestsIn(230) or {}), "Blackrock Depths: every chest the part stands inside")
  local c1 = chestBox and chestBox.rows[1]
  ok(c1 and c1.link and c1.link.variant and c1.link.variant:match("^loot:o%d+$"), "a chest row opens its own loot")
  eq(WG.variantOf("loot:o165554"), "loot", "the variant loot:o<object> is the Loot page")
  local lc = WG.lootModel(dB, "o165554", nil, {})
  local lcl
  for _, s in ipairs(lc.sections) do if s.kind == "list" then lcl = s end end
  ok(lcl and #lcl.groups == 1 and #lcl.groups[1].rows > 0, "Heart of the Mountain's loot (" .. tostring(lcl and lcl.groups[1] and #lcl.groups[1].rows) .. " rows)")
  ok(lc.sub:find("Heart of the Mountain", 1, true) ~= nil, "the Loot page's sub names the chest (" .. lc.sub .. ")")
  local lp = WG.lootModel(dB, "o160845", nil, {})
  for _, s in ipairs(lp.sections) do if s.kind == "list" then lcl = s end end
  ok(lcl and type(lcl.empty) == "string" and lcl.empty:find("^World drops for levels") ~= nil,
    "Dark Coffer: a level band's world drops, one line (" .. tostring(lcl and lcl.empty) .. ")")
  -- Dire Maul: two fights' chests
  local dM = WG.gather("m234", { now = true })
  local nCh = 0
  for _, b in ipairs(dM.bosses) do if b.chests then nCh = nCh + 1 end end
  eq(nCh, 2, "Dire Maul: Prince Tortheldrin's and King Gordok's loot in their chests")
  -- without the calls: as before (no chest group, Chests "no data yet")
  local rBC, rCI = rawget(Cp, "bossChests"), rawget(Cp, "chestsIn")
  rawset(Cp, "bossChests", nil)
  rawset(Cp, "chestsIn", function() error("broken") end)
  WDd.reset()
  local d0 = WG.gather("m242", { now = true })
  local s0
  for _, b in ipairs(d0.bosses) do if b.name == "The Seven" then s0 = b end end
  ok(s0 and s0.chests == nil, "no bossChests: The Seven's loot is its creatures' alone")
  local l0m = WG.lootModel(d0, nil, nil, {})
  for _, g in ipairs(l0m.infobox.groups) do if g.title == "Chests" then chestBox = g end end
  ok(chestBox and #chestBox.rows == 1 and chestBox.rows[1][2] == nil, "a failing chestsIn: Chests no data yet")
  rawset(Cp, "bossChests", rBC)
  rawset(Cp, "chestsIn", rCI)
  -- 4. Scholomance: the data's own picture set (ScholomanceOLD) carries the marks
  local os = WG.otherSet("m306")
  ok(os and os.folder == "ScholomanceOLD" and #os.floors == 4, "Scholomance: the data's boxes are ScholomanceOLD's 4 floors")
  eq(WG.otherSet("m291"), nil, "The Deadmines draws Candle's own floors")
  local d = WG.gather("m306", { now = true })
  local per = {}
  for i = 1, 4 do per[i] = #(d.floors.marks[i] or {}) end
  ok(per[1] > 0 and per[2] > 0 and per[3] > 0 and per[4] > 0, "Scholomance: marks on painted floors 1 to 4 (" .. table.concat(per, "/") .. ")")
  ok(d.floor <= 4, "Scholomance opens on a painted floor (" .. d.floor .. ")")
  ok(d.art and d.art.tiles and d.art.tiles[1]:find("ScholomanceOLD", 1, true), "the floor's picture is ScholomanceOLD's (" .. tostring(d.art and d.art.tiles[1]) .. ")")
  for _, b in ipairs(d.bosses) do
    ok(b.place and b.place:find("floor %d") ~= nil, "Scholomance " .. b.name .. ": the place names its floors (" .. tostring(b.place) .. ")")
  end
  -- 6. players: the part's maxPlayers(instance) (the client's Map.MaxPlayers; its fourth round), else the lockout's
  local mp = Cp.maxPlayers
  ok(type(mp) == "function", "the part has maxPlayers")
  local m = modelOf("m248")
  local want = mp and mp(249)
  ok(want ~= nil, "the part gives Onyxia's Lair's players (" .. tostring(want) .. ")")
  ok(want and m.sub:find(want .. " players", 1, true), "Onyxia: " .. tostring(want) .. " players in the sub line (" .. m.sub .. ")")
  -- the rule (fix round of the wiring review): a dungeon's Players is its normal-mode lockout row's max_players (the
  -- row the Lockout line words), never the map's cap; a raid's is maxPlayers. Read from the part, not pinned: the
  -- review found 14 dungeons saying 10 (Sunken Temple 20) beside "No lockout (5 players)"
  local bad, nDun = {}, 0
  for _, r in ipairs(WG.instances().list) do
    local L = r.map and Cp.lockouts(r.map) or {}
    local row
    for _, l in ipairs(L) do if (tonumber(l.reset) or 0) == 0 and tonumber(l.max_players) then row = row or tonumber(l.max_players) end end
    local _, got = WG.lockout(r.map)
    local w = (r.kind == "raid" and (mp(r.map) or row)) or row
    if r.kind == "dungeon" then nDun = nDun + 1 end
    if got ~= w then bad[#bad + 1] = r.name .. " " .. tostring(got) .. "/" .. tostring(w) end
    -- one count on the page: the sub line's players is the Lockout line's "(N players)" when it has one
    local pm = modelOf(r.key)
    local lv = factOf(pm, "Lockout") and factOf(pm, "Lockout").value
    local inLock = type(lv) == "string" and tonumber(lv:match("%((%d+) players%)")) or nil
    local inSub = tonumber(pm.sub:match("(%d+) players"))
    if inLock then ok(inSub == inLock, r.name .. ": one player count on the page (sub " .. tostring(inSub) .. ", lockout " .. inLock .. ")") end
  end
  eq(nDun, 28, "28 dungeons checked")
  eq(#bad, 0, "every dungeon's players is its normal-mode row's, a raid's maxPlayers (" .. table.concat(bad, ", ") .. ")")
  -- the final reader (fifth round): maxPlayers is the group size, and the page agrees with it everywhere: 26 dungeons
  -- 5, Blackrock Spire and Krol'dok Stronghold 10, Onyxia's Lair 40, Hyjal Summit and The Barrow Deeps no data yet
  do
    local tally, differ = {}, {}
    for _, r in ipairs(WG.instances().list) do
      local _, p = WG.lockout(r.map, r.kind)
      if p ~= mp(r.map) then differ[#differ + 1] = r.key end
      local k = tostring(p)
      tally[k] = (tally[k] or 0) + 1
    end
    eq(#differ, 0, "the page's players equal the part's maxPlayers (" .. table.concat(differ, ", ") .. ")")
    eq(tally["5"], 26, "26 instances of 5 players")
    eq(tally["10"], 2, "2 of 10 (Blackrock Spire, Krol'dok Stronghold)")
    eq(tally["40"], 1, "Onyxia's Lair 40")
    eq(tally["nil"], 2, "Hyjal Summit and The Barrow Deeps: no data yet")
    for _, k in ipairs({ "d16597", "d16871" }) do
      local hs = modelOf(k).sub
      ok(hs:find("players", 1, true) and hs:find("no data yet", 1, true), k .. ": players no data yet (" .. hs .. ")")
    end
  end
  local _, pD = WG.lockout(36)
  eq(pD, 5, "The Deadmines: 5 players (its normal-mode row; the map's cap is " .. tostring(mp(36)) .. ")")
  local _, pST = WG.lockout(109)
  eq(pST, 5, "Sunken Temple: 5 players (the map's cap is " .. tostring(mp(109)) .. ")")
  -- the corrected reader (maxPlayers giving the group size, or a cap): either way the dungeons follow the row
  Cp.maxPlayers = function(id) return id == 249 and 40 or 99 end
  local _, p99 = WG.lockout(36)
  eq(p99, 5, "a dungeon never takes maxPlayers (a cap of 99 stood in)")
  Cp.maxPlayers = mp
  -- without the call: the lockout's max_players (a dungeon's 5), and Onyxia's raid lockout has none: "no data yet"
  Cp.maxPlayers = nil
  local m0 = modelOf("m248")
  ok(m0.sub:find("players", 1, true) and m0.sub:find("no data yet", 1, true), "no maxPlayers: Onyxia's players no data yet (" .. m0.sub .. ")")
  local _, p5 = WG.lockout(289)
  eq(p5, 5, "no maxPlayers: Scholomance falls back to its lockout's 5")
  Cp.maxPlayers = function() error("broken") end
  local mb = modelOf("m248")
  ok(mb.sub:find("no data yet", 1, true), "a failing maxPlayers is caught: no data yet (" .. mb.sub .. ")")
  Cp.maxPlayers = mp
end
do
  -- 1. the boss page: Darkmaster Gandling (encounter 2801)
  WD.reset()
  local bm = Wiki.normalise(WG.build("m306", "boss:2801", { picks = {} }))
  for _ = 1, 3000 do if WD.busy() then WD.step() else break end end
  bm = Wiki.normalise(WG.build("m306", "boss:2801", { picks = {} }))
  eq(bm.title, "Darkmaster Gandling", "boss page: title")
  eq(bm.tag, "Boss", "boss page: tag")
  ok(bm.sub:find("boss 14 of 14", 1, true), "boss page: sub (" .. tostring(bm.sub) .. ")")
  ok(bm.lead:find("Western Plaguelands", 1, true), "boss page: the lead names the door's zone")
  local order = titles(bm)
  eq(table.concat(order, ","), "map,Abilities,Drops,facts", "boss page: the prototype's blocks in order")
  local mp = bm.sections[1]
  ok(#mp.map.marks >= 1, "boss page: the boss's own mark")
  for _, mk in ipairs(mp.map.marks) do eq(mk.text, 14, "boss page: only its mark, numbered 14") end
  local _, bby = titles(bm)
  local f = WD.creature(1853, { now = true, side = "A" })
  local kill
  for _, x in ipairs(NS.WikiCreature.dropGroups(f.drops)) do if x.how == "kill" then kill = x.rows end end
  local n = 0
  for _, g in ipairs(bby.Drops.groups or {}) do n = n + #g.rows end
  ok(n > 0 and n <= #kill, "boss page: the creature page's Drops block (" .. n .. ")")
  local cr = infoRow(bm, "Boss", "Creature")
  ok(cr and cr.link and cr.link.kind == "creature" and cr.link.id == 1853, "boss page: a link on to the creature page")
  ok(infoRow(bm, "Fight", "Health") and infoRow(bm, "Fight", "Health").value ~= nil, "boss page: health measured")
  local dmg = infoRow(bm, "Fight", "Damage")
  ok(dmg and (dmg.value == nil or dmg.value == ""), "boss page: damage no data yet")
  -- Kirtonos: no creature by his name ("Kirtonos the Herald"); the shipped tie, when the part has one, names 10506.
  -- Both ways: with the tie his Creature row links to it, without it the page still builds with no data yet
  local function kirtonos(label)
    WM.npcOf = {}
    local km = Wiki.normalise(WG.build("m306", "boss:2805", { picks = {} }))
    eq(km.title, "Kirtonos", "boss page of Kirtonos builds (" .. label .. ")")
    local kc = infoRow(km, "Boss", "Creature")
    local t = WM.tiedNpc(2805)
    if t then
      ok(kc and kc.link and kc.link.kind == "creature" and kc.link.id == t, "with the tie: Creature links to " .. t)
    else
      ok(kc and (kc.value == nil or kc.value == ""), "no creature (" .. label .. "): Creature no data yet")
    end
  end
  kirtonos(type(Cp.bossNpc) == "function" and "the shipped tie" or "no tie shipped")
  local keep = Cp.bossNpc
  Cp.bossNpc = nil
  kirtonos("the tie taken away")
  Cp.bossNpc = keep
  WM.npcOf = {}
  eq(Wiki.normalise(WG.build("m306", "boss:99999", { picks = {} })).lead:find("Not in the database", 1, true) ~= nil, true, "an unknown encounter")
end
do
  -- 1. the Loot page: every boss's drops, the filters, one boss, hidden items left out
  WD.reset()
  local function loot(variant, picks)
    local d = WG.gather("m306", { now = true })
    local mob = variant and variant:match("^loot:(.+)$")
    local mf
    if mob and mob:sub(1, 1) == "n" then mf = WD.creature(tonumber(mob:sub(2)), { now = true, side = "A" }) end
    return Wiki.normalise(WG.lootModel(d, mob, mf, picks or {}))
  end
  local lm = loot("loot")
  eq(lm.title, "Scholomance loot", "loot page: title")
  eq(lm.tag, "Loot", "loot page: tag")
  local list
  for _, s in ipairs(lm.sections) do if s.kind == "list" then list = s end end
  ok(list and #list.groups >= 10, "loot page: a group a boss (" .. tostring(list and #list.groups) .. ")")
  local cols = {}
  for _, c in ipairs(list.columns) do cols[#cols + 1] = c.title end
  eq(table.concat(cols, ","), "Item,Slot,Type,Armour,DPS,Chance,", "loot page: the prototype's columns")
  local total, hidden = 0, 0
  for _, g in ipairs(list.groups) do
    for _, r in ipairs(g.rows) do total = total + 1 if WD.hidden("item", r.item) then hidden = hidden + 1 end end
  end
  eq(hidden, 0, "loot page: no hidden item")
  ok(list.note:find("Showing " .. total .. " of " .. total .. " items", 1, true), "loot page: the count (" .. list.note .. ")")
  local feet = loot("loot", { slot = "Feet" })
  local fl
  for _, s in ipairs(feet.sections) do if s.kind == "list" then fl = s end end
  local nf = 0
  for _, g in ipairs(fl.groups) do for _, r in ipairs(g.rows) do nf = nf + 1 eq(r.bucket, "Feet", "slot Feet: only feet") end end
  ok(nf > 0 and nf < total, "slot Feet: some (" .. nf .. ")")
  local plate = loot("loot", { arm = "Plate" })
  for _, s in ipairs(plate.sections) do
    if s.kind == "list" then for _, g in ipairs(s.groups) do for _, r in ipairs(g.rows) do eq(r.arm, "Plate", "armour Plate: only plate") end end end
  end
  local one = loot("loot:b2801")
  for _, s in ipairs(one.sections) do if s.kind == "list" then
    eq(#s.groups, 1, "one boss: one group")
    ok(s.groups[1] and s.groups[1].title:find("Darkmaster Gandling", 1, true), "one boss: Gandling's")
  end end
  eq(one.sub, "What Darkmaster Gandling drops", "one boss: the sub line")
  local pk = {}
  for _, s in ipairs(one.sections) do if s.picker then pk[#pk + 1] = s.picker.name .. "=" .. tostring(s.picker.selected) end end
  eq(table.concat(pk, ","), "arm=all,slot=all,slot=nil", "the pickers: armour, slot in two rows, the second marking nothing")
  local box = lm.infobox.groups[1]
  eq(box.title, "Bosses", "loot page: the box lists the bosses")
  eq(box.rows[1].link.variant, "loot", "the box: All bosses")
  eq(box.rows[2].link.variant, "loot:b2805", "the box: a boss's own drops")
  local mobs = lm.infobox.groups[2]
  ok(mobs.rows[1] and mobs.rows[1].link and mobs.rows[1].link.variant:match("^loot:n%d+$"), "the box: a monster's own drops")
  local tr = mobs.rows[1].link.variant:match("^loot:(n%d+)$")
  local tm = loot("loot:" .. tr)
  ok(tm.sub:find("^What "), "a monster's loot: the sub line (" .. tm.sub .. ")")
end

-- 5. the landing ---------------------------------------------------------------------------------------------------------
WG.scanAll()
WG.forgetLand()
do
  local m = Wiki.normalise(WG.landing())
  eq(m.title, "Dungeons and raids", "landing title")
  eq(m.sub, "28 open dungeons and 3 open raids: levels, where the door is, bosses and quests", "landing sub line")
  local _, by = titles(m)
  eq(#by.Dungeons.rows, 28, "landing: 28 dungeons")
  eq(#by.Raids.rows, 3, "landing: 3 raids")
  local prev = -1
  for _, r in ipairs(by.Dungeons.rows) do
    if r.lo then ok(r.lo >= prev, "dungeons by level (" .. r.name .. ")") prev = r.lo end
  end
  eq(by.Dungeons.rows[1].name, "Ragefire Chasm", "the lowest dungeon first")
  local cols = {}
  for _, c in ipairs(by.Dungeons.columns) do cols[#cols + 1] = c.title end
  eq(table.concat(cols, ","), "Name,Levels,Players,Zone,Door at,Bosses,Quests", "the prototype's columns")
  eq(by.Dungeons.link(by.Dungeons.rows[1]).kind, "dungeon", "a row opens its dungeon page")
  ok(by.Raids.note and by.Raids.note:find("Battlegrounds", 1, true), "the closing note")
  -- 5. the Zone picker (the prototype's All zones / My zone)
  ok(by.Dungeons.picker and by.Dungeons.picker.name == "zone" and #by.Dungeons.picker.options == 2, "landing: the Zone picker")
  eq(by.Dungeons.picker.selected, "all", "landing: All zones at first")
  local mz = Wiki.normalise(WG.landing({ zone = "mine", map = 1427 }))
  local _, mby = titles(mz)
  local names = {}
  for _, r in ipairs(mby.Dungeons.rows) do names[#names + 1] = r.name end
  table.sort(names)
  eq(table.concat(names, ","), "Blackrock Depths,Blackrock Spire", "My zone in Searing Gorge: its two dungeons")
  eq(#mby.Raids.rows, 0, "My zone in Searing Gorge: no raid")
  ok(mby.Raids.empty and mby.Raids.empty:find("Searing Gorge", 1, true), "no raid there: said")
  ok(mby.Raids.note:find("Showing 2 of 31", 1, true), "My zone: the count (" .. mby.Raids.note .. ")")
  eq(mby.Dungeons.picker.selected, "mine", "the picker marks My zone")
end

-- 6. in the window: slices, refresh, cancel --------------------------------------------------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local n = 0
  for i = 1, max or 6000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
WD.reset()
WG.resetScan()
WG.forgetLand()
Wiki.reset()
ok(Comp.open("dungeon", "m306"), "a dungeon page opens in the window")
eq(Comp.view.page.title, "Scholomance", "it opens at once with its name")
ok(Wiki.work() ~= nil, "the page has work waiting")
local job = WG.jobs.m306
ok(job and job.npcs == nil, "the bosses' creatures are not resolved at open")
local p = page()
Wiki.stepWork()
ok(job.npcs ~= nil, "the first slice resolves the bosses' creatures")
Wiki.stepWork()
Wiki.stepWork()
ok(not WG.scanState.done and WG.scanState.pos > 1, "the spawn scan runs in slices")
local pumped0 = WP.pumped or 0
Wiki.pick("floor", "3")
p = page()
p:ScrollTo(200)
local before = p.scroll
pumpAll()
local n = (WP.pumped or 0) - pumped0
ok(n >= 10, "the page fills in over many slices (" .. n .. ")")
eq(Wiki.work(), nil, "no work left")
ok(WG.scanState.done, "the spawn scan is done")
eq(p.scroll, before, "the scroll is kept over the refreshes")
eq(Wiki.picks().floor, "3", "the floor picked is kept")
local cm = Wiki.model()
eq(cm.sections[1].picker.selected, "3", "the model still shows floor 3")
local _, cby = titles(cm)
ok(#cby.Monsters.rows > 0, "the monsters inside landed (" .. #cby.Monsters.rows .. ")")
ok(#cby.Drops.groups > 0, "the bosses' loot landed")
-- leaving cancels; nothing late reaches the next page
WD.reset()
Wiki.reset()
Comp.open("dungeon", "m242")
local jA = WG.jobs.m242
for _ = 1, 400 do if jA.cur and (jA.i or 0) >= 2 and not jA.cur.ready then break end Wiki.stepWork() end
ok(not jA.asked and not jA.work.done(), "the bosses' facts are asked one at a time, still gathering")
local pending = {}
for _, f in pairs(jA.facts or {}) do if not f.ready then pending[#pending + 1] = f end end
eq(#pending, 1, "one boss's facts wait at a time")
Comp.open("creature", 113)
ok(jA.cancelled, "leaving the dungeon page cancels its work")
eq(WG.jobs.m242, nil, "the cancelled job is dropped")
for _, f in ipairs(pending) do ok(f.cancelled, "a waiting boss's facts are cancelled") end
local prog = {}
for i, f in ipairs(pending) do prog[i] = f.progress end
pumpAll()
eq(Wiki.current().kind, "creature", "the creature page stays current")
for i, f in ipairs(pending) do eq(f.progress, prog[i], "a cancelled boss's facts are never filled further") end
Wiki.back()
ok(WG.jobs.m242 and WG.jobs.m242 ~= jA, "coming back gathers anew")
pumpAll()
eq(Comp.view.page.title, "Blackrock Depths", "the dungeon page is shown again")
-- the landing in the window, in slices
WG.resetScan()
WG.forgetLand()
Comp.open("dungeons")
ok(Wiki.work() ~= nil, "the landing waits on the spawn scan")
pumpAll()
eq(Comp.view.page.title, "Dungeons and raids", "the landing is shown")
-- a boss link opens the creature page; a landing row opens the dungeon page
Comp.open("dungeon", "m306")
pumpAll()
local bm = Wiki.model()
local _, bby = titles(bm)
local last = bby.Bosses.rows[#bby.Bosses.rows]
local l = bby.Bosses.link(last)
ok(l ~= nil, "the last boss has a link")
if l then
  WP.openLink(l.kind, l.id, l.variant)
  eq(Wiki.current().variant, "boss:2801", "a boss link opens its boss page")
  local n0 = WP.pumped or 0
  pumpAll()
  eq(Comp.view.page.title, "Darkmaster Gandling", "the boss page is drawn")
  local crumbs = Wiki.breadcrumb()
  eq(crumbs[2] and crumbs[2].text, "Scholomance", "the boss page sits under its dungeon in the path")
  local cr = infoRow(Wiki.model(), "Boss", "Creature")
  WP.openLink(cr.link.kind, cr.link.id)
  eq(Wiki.current().kind, "creature", "and on to the creature page")
end
-- the Loot page in the window: opens at once, fills in slices, keeps its filter over the refreshes
WD.reset()
Wiki.reset()
Comp.open("dungeon", "m306", "loot")
eq(Comp.view.page.title, "Scholomance loot", "the Loot page opens at once")
ok(Wiki.work() ~= nil, "the Loot page waits on the bosses' drops")
Wiki.pick("slot", "Feet")
local lp0 = WP.pumped or 0
pumpAll()
ok((WP.pumped or 0) - lp0 >= 5, "the Loot page fills in over slices (" .. ((WP.pumped or 0) - lp0) .. ")")
eq(Wiki.picks().slot, "Feet", "the slot picked is kept")
local lmod = Wiki.model()
local lsec
for _, s in ipairs(lmod.sections) do if s.kind == "list" then lsec = s end end
ok(lsec and #lsec.groups > 0, "the Loot page's drops landed")
for _, g in ipairs(lsec.groups) do for _, r in ipairs(g.rows) do eq(r.bucket, "Feet", "the filter holds after the refreshes") end end
-- the landing's Zone picker in the window
Comp.open("dungeons")
pumpAll()
Wiki.pick("zone", "mine")
eq(Wiki.model().sections[1].picker.selected, "mine", "the landing's Zone picker picks My zone")

-- memory of the scan
WG.resetScan()
collectgarbage("collect")
local m0 = collectgarbage("count")
local c0 = os.clock()
WG.scanAll()
say(("wikidungeon_test: the spawn scan %.0f ms in all"):format((os.clock() - c0) * 1000))
collectgarbage("collect")
local kept = collectgarbage("count") - m0
say(("wikidungeon_test: the spawn scan keeps %.0f KB"):format(kept))
ok(kept < 2048, "the spawn scan keeps under 2 MB (" .. math.floor(kept) .. " KB)")
WG.onWiki("page")

for _, c in ipairs(caughtLog) do if not c:find("test", 1, true) then ok(false, "no error caught: " .. c) break end end
finish()
