-- Model: zone counts (4.6), hubs on fixed points (M2), zone list, quest rows with every filter, details rows.
-- Run: luajit tests/lua/model_test.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir(), F.LOGIC)
local M, R = NS.Model, NS.Rules
local check, eq = F.check, F.eq
local env = F.env()

-- ---- zone counts: against an independent tally of Rules.state
local function tally(key, e)
  local t = { total = 0, done = 0, open = 0, locked = 0, lost = 0, unknown = 0, active = 0, soon = 0, repeatable = 0, seasonal = 0, never = 0 }
  for _, id in ipairs(NS.DB.zone(key).quests) do
    local q = NS.DB.quest(id, e.side)
    local s = R.state(q, e)
    if s == "never" then t.never = t.never + 1
    elseif NS.Labels.isRepeatable(q) then t.repeatable = t.repeatable + 1
    elseif NS.Labels.isSeasonal(q) then t.seasonal = t.seasonal + 1
    else
      t.total = t.total + 1
      if s == "done" then t.done = t.done + 1 elseif s == "open" then t.open = t.open + 1
      elseif s == "lost" then t.lost = t.lost + 1 elseif s == "unknown" then t.unknown = t.unknown + 1
      elseif s == "locked" then t.locked = t.locked + 1 elseif s == "soon" then t.soon = t.soon + 1; t.locked = t.locked + 1
      else t.active = t.active + 1 end
    end
  end
  return t
end
local c = M.zoneCount("m1411", env)
local t = tally("m1411", env)
for _, k in ipairs({ "total", "done", "open", "locked", "lost", "unknown", "active", "soon", "repeatable", "seasonal", "never" }) do
  eq(c[k], t[k], "zone count " .. k)
end
eq(c.total, c.done + c.open + c.locked + c.lost + c.unknown + c.active, "parts add up to total")
eq(c.repeatable, 4, "repeatable counted apart (138, 142, 143, 144)")
eq(c.seasonal, 1, "seasonal counted apart (139)")
eq(c.lost, 6, "six locked out (109, 111, 112, 114, 115, 182)")
eq(c.done, 4, "four done (102, 103 marked, 110, 212)")
eq(c.never, 3, "never left out of the total (107, 108, 171 for a Troll)")
eq(c.text, c.done .. " / " .. c.total, "counter text")
eq(c.lostText, "6 locked out", "locked out named")
local cA = M.zoneCount("m1426", F.env({ side = "A", race = F.RACE.skyA, class = F.CLASS.paladin }))
local cH = M.zoneCount("m1426", env)
check(cA.never ~= cH.never, "counts differ by faction")
-- cached until env changes
local v = 1
NS.envVersion = function() return v end
M.clearCache()
local c1 = M.zoneCount("m1411", env)
check(M.zoneCount("m1411", env) == c1, "cached")
v = 2
check(M.zoneCount("m1411", env) ~= c1, "recounted after env version moved")
NS.envVersion = nil

-- ---- hubs on fixed points (single link, 6 map units)
local hubs = M.hubs("m1411", "H")
eq(#hubs, 3, "three hubs in the plains")
local byName = {}
for _, h in ipairs(hubs) do byName[h.name] = h end
local camp = byName["near Camp Leader"]
check(camp ~= nil, "camp hub named after the giver with most quests")
eq(#camp.givers, 4, "single link: 1, 2, 6 and 7 (7 joins through 2, 7.3 from 1)")
local hk = {}
for _, g in ipairs(camp.givers) do hk[g.key] = true end
check(hk["n:1"] and hk["n:2"] and hk["n:6"] and hk["n:7"], "camp givers")
eq(hubs[1].name, "near Camp Leader", "busiest hub first")
local far = byName["near Far Hermit"] or byName["near Notice Board"]
check(far ~= nil and #far.givers == 2, "object and npc share a hub")
local fk = {}
for _, g in ipairs(far.givers) do fk[g.key] = true end
check(fk["n:3"] and fk["o:1"], "object key o:1 in the far hub")
check(byName["near Visiting Envoy"] ~= nil, "lone giver is its own hub")
eq(math.floor(camp.x * 100 + 0.5), math.floor((40 + 42 + 41 + 47) / 4 * 100 + 0.5), "hub x is the mean")
eq(#M.hubs("s61", "H"), 0, "a category has no hubs")
eq(#M.hubs("nope", "H"), 0, "unknown zone has no hubs")
-- moving one giver out of reach splits the hub
M.HUB_RANGE = 5
local h5 = M.hubs("m1411", "H")
eq(#h5, 4, "range 5: Camp Edge Guard (5.1 away) stands alone")
M.HUB_RANGE = 6
-- a hub name from the collector (M3) replaces "near ..."
NS.DB.hubName = function(map, x, y) if x > 70 then return "Hermit's Rise" end end
check(M.hubs("m1411", "H")[2].name == "Hermit's Rise" or M.hubs("m1411", "H")[3].name == "Hermit's Rise", "sub-zone name used")
NS.DB.hubName = nil

-- ---- zone list
local zl = M.zoneList(env)
local byKey = {}
for _, z in ipairs(zl) do byKey[z.key] = z end
eq(#zl, 8, "every zone and category listed")
eq(byKey.m1411.group, "West Land", "zone grouped by continent from mapInfo")
eq(byKey.m1426.group, "East Land", "second continent")
eq(byKey.d717.group, "Dungeons", "dungeon group")
eq(byKey.d2717.group, "Raids", "raid group")
do -- a dungeon or raid the data marks group "unconfirmed" (kobold-db seed/instances.txt) goes to its own group
  local zone0 = NS.DB.zone
  NS.DB.zone = function(key, side)
    local z = zone0(key, side)
    if z and (key == "d2717" or key == "d717") then
      local o = {}
      for k, v in pairs(z) do o[k] = v end
      o.group = "unconfirmed"
      return o
    end
    return z
  end
  local by2 = {}
  for _, z in ipairs(M.zoneList(env, { counts = false, ranges = false })) do by2[z.key] = z end
  eq(by2.d717.group, "Unconfirmed dungeons", "unconfirmed dungeon group")
  eq(by2.d2717.group, "Unconfirmed dungeons", "unconfirmed raid: the same group")
  check(M.unconfirmed(NS.DB.zone("d2717")) and not M.unconfirmed(zone0("d2717")), "Model.unconfirmed")
  eq(M.GROUP_ORDER[3], "Unconfirmed dungeons", "the group comes after Raids")
  NS.DB.zone = zone0
end
do -- a battleground (the data's kind, from the client's Map table: P2-040) is neither: a group of its own
  local zone0 = NS.DB.zone
  NS.DB.zone = function(key, side)
    local z = zone0(key, side)
    if z and key == "d717" then
      local o = {}
      for k, v in pairs(z) do o[k] = v end
      o.kind = "battleground"
      return o
    end
    return z
  end
  local by2 = {}
  for _, z in ipairs(M.zoneList(env, { counts = false, ranges = false })) do by2[z.key] = z end
  eq(by2.d717.group, "Battlegrounds", "a battleground has its own group")
  eq(by2.d2717.group, "Raids", "the raid beside it stays under Raids")
  check(not M.unconfirmed(NS.DB.zone("d717")), "a battleground is never an unconfirmed dungeon")
  eq(M.GROUP_ORDER[4], "Battlegrounds", "Battlegrounds come after Unconfirmed dungeons")
  NS.DB.zone = zone0
end
eq(byKey.s61.group, "Classes", "class category")
eq(byKey.s201.group, "Professions", "profession category")
eq(byKey.s22.group, "Seasonal", "seasonal category")
eq(byKey.s25.group, "Other", "pvp category falls in Other")
eq(byKey.m1411.done, c.done, "zone list carries the count")
eq(byKey.m1411.total, c.total, "zone list total")
-- level range: 10th to 90th percentile (nearest rank)
local lv = {}
for _, id in ipairs(NS.DB.zone("m1411").quests) do
  local q = NS.DB.quest(id, "H")
  if q.level > 0 then lv[#lv + 1] = q.level end
end
table.sort(lv)
eq(byKey.m1411.lo, lv[math.ceil(0.1 * #lv)], "10th percentile")
eq(byKey.m1411.hi, lv[math.ceil(0.9 * #lv)], "90th percentile")
eq(M.percentile({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 0.1), 1, "p10 of 1..10")
eq(M.percentile({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 0.9), 9, "p90 of 1..10")
eq(M.percentile({}, 0.5), nil, "empty")
local zl2 = M.zoneList(F.env({ mapInfo = F.NIL }), { counts = false })
eq(zl2[1].done, nil, "counts skipped on request")
local z1411
for _, z in ipairs(zl2) do if z.key == "m1411" then z1411 = z end end
eq(z1411.group, "Other", "no mapInfo: no continent")
eq(z1411.name, "Dusty Plains", "shipped name without mapInfo")
-- names from mapInfo replace the shipped one
local zl3 = M.zoneList(F.env({ mapInfo = function(m) if m == 1411 then return { name = "Live Name" } end end }), { counts = false })
for _, z in ipairs(zl3) do if z.key == "m1411" then eq(z.name, "Live Name", "mapInfo name wins") end end

-- ---- finding zones and where you stand
eq(M.findZone("dusty plains", env), "m1411", "exact name")
eq(M.findZone("Snow", env), "m1426", "prefix")
eq(M.findZone("mine", env), "d717", "substring")
eq(M.findZone("zzz", env), nil, "no match")
eq(M.hereZone(env), "m1411", "env.map is a zone")
eq(M.hereZone(F.env({ map = 1500 })), "m1411", "a cave map walks up to its zone")
eq(M.hereZone(F.env({ map = F.NIL })), nil, "map not known")

-- ---- quest rows
local function rowIds(rows)
  local s = {}
  for _, r in ipairs(rows) do s[r.id] = r end
  return s
end
local rows, info = M.questRows("m1411", env, {})
local all = rowIds(rows)
check(all[101] and all[104] and all[109], "everything shown by default")
check(not all[106], "other faction's quest is not in this zone anyway")
check(all[155] and all[155].section == "startsHere", "starts here, belongs elsewhere")
eq(all[155].belongs, "Snowy Peaks", "belongs to its home zone")
check(all[150] and all[150].section == "startsHere", "dungeon quest given here")
eq(all[138].section, "repeatable", "repeatable section")
eq(all[142].section, "repeatable", "daily in repeatable section")
eq(all[101].section, "main", "main section")
check(info.greyKnown, "grey range known")
-- the sections come in order
local lastSec, order = 0, { main = 1, startsHere = 2, repeatable = 3 }
local okOrder = true
for _, r in ipairs(rows) do
  if order[r.section] < lastSec then okOrder = false end
  lastSec = order[r.section]
end
check(okOrder, "sections in order: main, starts here, repeatable")
-- default sort: hub, then level
local mainRows = {}
for _, r in ipairs(rows) do if r.section == "main" then mainRows[#mainRows + 1] = r end end
local sorted = true
for i = 2, #mainRows do
  local a, b = mainRows[i - 1], mainRows[i]
  local ha, hb = a.hub or "\255", b.hub or "\255"
  if ha > hb or (ha == hb and (a.level or -99) > (b.level or -99)) then sorted = false end
end
check(sorted, "default sort hub then level")
-- cells
local r101 = all[101]
eq(r101.name, "Clear the Camp", "name cell")
eq(r101.level, 5, "level cell"); eq(r101.minLevel, 3, "needs cell")
eq(r101.xp, 200, "xp at level 20 for a level 5 quest worth 400: 50 percent (measured in Forever)")
check(r101.xp == NS.Xp.at(NS.DB.quest(101, "H"), 20), "xp cell is Xp.at")
eq(r101.xpFull, 400, "full xp")
eq(r101.starts, "Camp Leader", "starts at")
eq(r101.hub, "near Camp Leader", "hub cell")
eq(r101.state, "open", "state cell"); eq(r101.colour, "grey", "colour cell")
eq(r101.rewards, "not known yet", "rewards not known")
local r149 = all[149]
eq(r149.rewards, "1g 23s 45c, Boar Tusk x2, +250 Camp Traders", "rewards text")
eq(r149.starts, "Notice Board", "object starter")
eq(all[145].starts, "item: Strange Note", "item starter")
eq(all[145].hub, nil, "item starter has no hub")
check(all[158].marks:find("~", 1, true), "classic origin marked ~")
check(all[147].marks:find("*", 1, true), "own mark *")
check(all[157].marks:find("?", 1, true), "XP not known ?")
check(all[134].marks:find("?", 1, true), "requirements not known ?")
check(all[141].hard == true and all[141].colour == "orange", "141 (level 26, needs 18) at 20: open, orange, hard")
local r141 = M.questRow(NS.DB.quest(141, "H"), F.env({ level = 21 }), "m1411", "main")
check(r141.hard and r141.labels[1].key == "hard", "hard label first")
eq(all[116].stateText, "Soon: level 22 (2 to go)", "state text")
-- filters
local function count(opts) local rr = M.questRows("m1411", env, opts); return #rr, rowIds(rr) end
local _, can = count({ show = "can" })
for id, r in pairs(can) do if r.state ~= "open" then F.check(false, "can take shows only open: " .. id) end end
check(can[101] and not can[102], "can take")
local _, nd = count({ show = "notdone" })
check(nd[101] and not nd[102] and not nd[103], "not done")
local _, dn = count({ show = "done" })
check(dn[102] and dn[103] and not dn[101], "done")
local _, ig = count({ show = "ignored" })
check(ig[147] and not ig[101], "ignored")
local _, hi = count({ hideIgnored = true })
check(not hi[147] and hi[101], "hide ignored")
check(all[147].ignored, "ignored row flagged, still listed by default")
-- my faction switch: an Alliance quest given in the plains
local nOn, on = count({})
local nOff, off = count({ myFaction = false })
check(not on[170], "Alliance-only quest hidden for Horde with My faction on")
local rowsA = M.questRows("m1426", env, {})
local rowsAoff = M.questRows("m1426", env, { myFaction = false })
check(#rowsAoff > #rowsA, "My faction off lists the other faction's quests")
local seenA = rowIds(rowsAoff)
check(seenA[106] and seenA[170], "Alliance quests listed when off")
check(not rowIds(rowsA)[106], "and hidden when on")
-- find
local _, fd = count({ find = "chain" })
check(fd[200] and fd[201] and not fd[101], "find by name")
local _, fg = count({ find = "camp edge" })
check(fg[203], "find by giver name")
-- sorts
local rl = M.questRows("m1411", env, { sort = "level" })
local okL = true
for i = 2, #rl do if rl[i - 1].section == rl[i].section and (rl[i - 1].level or -99) > (rl[i].level or -99) then okL = false end end
check(okL, "sort by level")
local rd = M.questRows("m1411", env, { sort = "name", desc = true })
local okN = true
for i = 2, #rd do if rd[i - 1].section == rd[i].section and rd[i - 1].name:lower() < rd[i].name:lower() then okN = false end end
check(okN, "sort by name, descending")
for _, k in ipairs({ "minLevel", "xp", "rewards", "labels", "starts", "state" }) do
  local ok = pcall(M.questRows, "m1411", env, { sort = k })
  check(ok, "sort by " .. k)
end
-- Alliance view of the shared quest: another starter
local ra = rowIds(M.questRows("m1411", F.env({ side = "A", race = F.RACE.human, class = F.CLASS.paladin }), {}))
check(ra[160] and ra[160].starts == "Deep Delver", "side view: Alliance starter")

-- ---- details rows
local d, dinfo = M.questDetail(118, env)
local kinds = {}
for i, r in ipairs(d) do kinds[#kinds + 1] = r.kind; if type(r.text) ~= "string" then F.check(false, "row " .. i .. " has text") end end
local seq = table.concat(kinds, " ")
check(seq:find("^title labels state level xp xpline head"), "order: title, labels, state, level, xp, xp line, requirements: " .. seq)
local heads = {}
for _, r in ipairs(d) do if r.head then heads[#heads + 1] = r.text end end
eq(table.concat(heads, "|"), "Requirements|Needs first|Opens|Starts and ends|Objectives|Rewards|Data", "section order")
eq(dinfo.state, "locked", "detail state")
local reqs = {}
for _, r in ipairs(d) do if r.kind == "req" then reqs[#reqs + 1] = r end end
check(#reqs >= 3, "requirements listed (level, two prerequisites)")
local fail, tick = false, false
for _, r in ipairs(reqs) do
  if r.ok == false and r.quest == 101 then fail = true end
  if r.ok == true and r.quest == 102 then tick = true end
end
check(fail and tick, "checklist with ticks and crosses, clickable quests")
local d300 = M.questDetail(300, env)
local line
for _, r in ipairs(d300) do if r.kind == "xpline" then line = r.text end end
eq(line, NS.Xp.line(NS.DB.quest(300, "H")), "XP bracket line in the pane")
check(line:find("2,450 to level 35", 1, true) ~= nil, "fixture XP line")
local d204 = M.questDetail(204, F.env({ done = {}, log = {} }))
local steps, chain = {}, nil
for _, r in ipairs(d204) do
  if r.kind == "step" then steps[#steps + 1] = r end
  if r.kind == "chain" then chain = r.text end
end
check(#steps >= 3, "needs first lists the chain")
-- the chain row says the quest page's numbers (Chains.pos, M1-056): 204 is a part of 203 (parent), on no line of its
-- own; 202 is step 3 of the line 200 -> 201 -> 202 -> 205 (its next)
eq(chain, nil, "chain row: a quest on no line has none")
local chain202
for _, r in ipairs(M.questDetail(202, F.env({ done = {}, log = {} }))) do if r.kind == "chain" then chain202 = r.text end end
local p202 = NS.Chains.pos(202, F.env({ done = {}, log = {} }))
eq(chain202, "Chain 3 of 4: " .. tostring(p202 and p202.name), "chain row")
eq(p202 and (p202.index .. "/" .. p202.count), "3/4", "chain row: the page's step and count")
local places = {}
for _, r in ipairs(M.questDetail(101, env)) do if r.kind == "place" then places[#places + 1] = r end end
eq(places[1].text, "Starts at: Camp Leader <Quartermaster>, Dusty Plains 40.0, 60.0", "starts at row")
check(places[1].pin and places[1].map == 1411, "pin data on the row")
eq(places[2].text:sub(1, 8), "Ends at:", "ends at row")
local obj
for _, r in ipairs(M.questDetail(101, env)) do if r.kind == "objective" then obj = obj or r.text end end
eq(obj, "Kill Boar x6", "objective row")
local d136 = M.questDetail(136, env)
for _, r in ipairs(d136) do if r.head and r.text == "Requirements" then eq(r.mark, "~", "new quest without prerequisites: ~ on Requirements") end end
local d221 = M.questDetail(221, env)
local cutWarn = false
for _, r in ipairs(d221) do if r.kind == "warn" and r.text:find("loops", 1, true) then cutWarn = true end end
check(cutWarn, "cut cycle shown in the pane")
local d241 = M.questDetail(241, F.env({ done = {}, log = {} }))
local bw = false
for _, r in ipairs(d241) do if r.kind == "warn" and r.text:find("Breadcrumb", 1, true) then bw = true end end
check(bw, "breadcrumb warning on the destination")
local dataRows = 0
for _, r in ipairs(M.questDetail(158, env)) do if r.kind == "data" and r.mark == "~" then dataRows = dataRows + 1 end end
check(dataRows >= 2, "data origins: classic marked ~")
eq(M.questDetail(99999, env), nil, "unknown quest")
-- every quest in the data gives a detail without error, in both views
local errs = 0
for _, id in ipairs(NS.DB.questIds()) do
  for _, e in ipairs({ env, F.env({ side = "A", race = F.RACE.human }), F.env({ done = F.NIL, log = F.NIL, skill = F.NIL, rep = F.NIL, level = F.NIL }) }) do
    local ok, err = pcall(M.questDetail, id, e)
    if not ok then errs = errs + 1; print("detail " .. id .. ": " .. tostring(err)) end
    local ok2, err2 = pcall(M.questRow, NS.DB.quest(id, e.side), e, "m1411", "main")
    if not ok2 then errs = errs + 1; print("row " .. id .. ": " .. tostring(err2)) end
  end
end
eq(errs, 0, "every quest gives rows in every env")

-- find quests
eq(M.findQuests("101", env)[1], 101, "find by id")
eq(M.findQuests("chain end", env)[1], 202, "find exact name first")
check(#M.findQuests("chain", env) >= 3, "find several")
eq(#M.findQuests("", env), 0, "empty find")
eq(M.money(12345), "1g 23s 45c", "money"); eq(M.money(0), "0c", "money zero"); eq(M.money(500), "5s", "money silver")

-- ---- added for the Zones page (zones session, 2026-11-15): nothing judged or decoded unless asked
M.clearCache(); M.resetHubs()
local e2 = F.env()
eq(M.zoneCountCached("m1411", e2), nil, "zoneCountCached: nil before a count")
local cnt = M.zoneCount("m1411", e2)
check(M.zoneCountCached("m1411", e2) == cnt, "zoneCountCached: the count once worked out")
eq(M.zoneCountCached("m1411", F.env()), nil, "zoneCountCached: per env table")
eq(M.zoneCountCached("m1411", nil), nil, "zoneCountCached: no env, nil")
local a, b, known = M.levelRangeCached("m1411", "H")
check(a == nil and known == nil, "levelRangeCached: nil before the range")
local lo, hi = M.levelRange("m1411", "H")
local a2, b2, known2 = M.levelRangeCached("m1411", "H")
check(known2 == true and a2 == lo and b2 == hi, "levelRangeCached: the range once worked out")
M.levelRange("s22", "H")
local _, _, k3 = M.levelRangeCached("s22", "H")
check(k3 == true, "levelRangeCached: a zone without levels is known too")
M.resetHubs()
local _, _, k4 = M.levelRangeCached("m1411", "H")
check(k4 == nil, "resetHubs clears the ranges")
local zl = M.zoneList(e2, { counts = false, ranges = false })
check(#zl == #NS.DB.zones() and zl[1].lo == nil and zl[1].done == nil, "zoneList without counts and ranges")
local _, _, k5 = M.levelRangeCached("m1411", "H")
check(k5 == nil, "zoneList with ranges = false decodes nothing for ranges")
-- giver and hub filters, starter keys
local r210 = M.questRow(NS.DB.quest(210, "H"), e2, "m1411", "main")
eq(r210.starterKeys[1], "n:2", "starterKeys")
eq(r210.home, "m1411", "home on the row")
local byGiver = M.questRows("m1411", e2, { giver = "n:2" })
local allScout = #byGiver > 0
for _, r in ipairs(byGiver) do
  local hit = false
  for _, k in ipairs(r.starterKeys) do if k == "n:2" then hit = true end end
  allScout = allScout and hit
end
check(allScout, "questRows: giver filter")
local hubKey = r210.hubKey
local byHub = M.questRows("m1411", e2, { hub = hubKey })
local allHub = #byHub > 0
for _, r in ipairs(byHub) do allHub = allHub and r.hubKey == hubKey end
check(allHub, "questRows: hub filter")
check(M.keepRow(r210, NS.DB.quest(210, "H"), e2, { find = "side path" }), "keepRow: find")
check(not M.keepRow(r210, NS.DB.quest(210, "H"), e2, { giver = "n:1" }), "keepRow: another giver")
local srt = { { id = 2, section = "main", level = 5, name = "b" }, { id = 1, section = "main", level = 9, name = "a" } }
M.sortRows(srt, { sort = "level", desc = true })
eq(srt[1].id, 1, "sortRows by level, descending")
srt[1].zoneName, srt[2].zoneName = "Zed", "Alpha"
M.sortRows(srt, { sort = "zone" })
eq(srt[1].id, 2, "sortRows by zone name")
local kind, sid, _, smap, sx, sy = M.starterOf(NS.DB.quest(101, "H"), 1411)
check(kind == "npc" and sid == 1 and smap == 1411 and sx == 40 and sy == 60, "starterOf exposed")
-- the chain row's ~ follows the line's estimate (Chains.pos), not named (2026-11-15: a series-backed name is not an
-- estimate)
local realPos = NS.Chains.pos
local function chainMark(named, estimate)
  NS.Chains.pos = function() return { key = "l200:205", name = "Named", named = named, estimate = estimate, index = 1, count = 3 } end
  local mark
  for _, r in ipairs(M.questDetail(200, e2)) do if r.kind == "chain" then mark = r.mark or false end end
  NS.Chains.pos = realPos
  return mark
end
eq(chainMark(true, false), false, "a named chain that is not an estimate: no ~")
eq(chainMark(true, true), "~", "a named chain that is an estimate: ~")
eq(chainMark(false, false), false, "an unnamed chain: no ~")

-- ---- review LG13: what Model gained with L1 had no check of its own (spotOn, firstSpot, the name index, the tags)
do
  local rec = { spawns = { [1411] = { { -1, -1 }, { 55, 45 } }, [1300] = { { -1, -1 } }, [1500] = { { 12, 101 }, { 20, 30 } } } }
  local x, y = M.spotOn(rec, 1411)
  check(x == 55 and y == 45, "spotOn: the first GOOD spawn on that map ((-1, -1) is not one)")
  check(M.spotOn(rec, 1300) == nil and M.spotOn(rec, 999) == nil and M.spotOn({}, 1411) == nil and M.spotOn(nil, 1411) == nil,
    "spotOn: a map of placeholders only, a map without spawns, no spawns, no record: nil")
  local fm, fx, fy = M.firstSpot(rec)
  check(fm == 1411 and fx == 55 and fy == 45, "firstSpot: the lowest map with a good spawn (1300 has none): " .. tostring(fm))
  check(M.firstSpot({ spawns = { [5] = { { -1, -1 } } } }) == nil, "firstSpot: placeholders only: nil")
  check(M.goodSpot({ 0, 100 }) and not M.goodSpot({ -1, -1 }) and not M.goodSpot({ 50 }) and not M.goodSpot({ 101, 5 }),
    "goodSpot: 0..100 on both axes")

  -- the name index: built a slice at a time by warmNames, the same as built at once
  F.extend(NS.DB, { [964] = { name = "Clear the Camp", level = 20 } })
  M.clearCache()
  local slices = 0
  repeat slices = slices + 1 until M.warmNames("H", 7) or slices > 1000
  local ixA = M.nameIndex("H")
  local n = #NS.DB.questIds()
  eq(slices, math.ceil(n / 7), "warmNames: " .. n .. " quests in slices of 7")
  M.clearCache()
  local ixB = M.nameIndex("H")
  local same = true
  for k, ids in pairs(ixB) do
    local a = ixA[k]
    if not a or #a ~= #ids then same = false else for i = 1, #ids do if a[i] ~= ids[i] then same = false end end end
  end
  for k in pairs(ixA) do if not ixB[k] then same = false end end
  check(same and ixB["clear the camp"] and #ixB["clear the camp"] == 2, "warmNames: the index is the one built at once")
  M.clearCache()
  check(M.warmNames("H", 3) == false and M.taggedName(964, F.env()):find("^Clear the Camp %(") ~= nil
    and M.warmNames("H", 3) == true, "a question during warming finishes the index at once")
  -- tags are kept per faction, race and class: a new env table with the same three answers from the cache
  local calls = 0
  local realDistinct = M.distinct
  M.distinct = function(...) calls = calls + 1 return realDistinct(...) end
  M.questTag(964, F.env())
  local before = calls
  M.questTag(964, F.env({ level = 30, done = {} }))
  eq(calls, before, "questTag: the same faction, race and class: from the cache")
  M.questTag(964, F.env({ race = F.RACE.orc }))
  eq(calls, before + 1, "questTag: another race: worked out again")
  M.distinct = realDistinct

  -- raceClassNever reads the two sets alone
  F.extend(NS.DB, { [966] = { name = "Orc Only", races = { [F.RACE.orc] = true }, classes = { [F.CLASS.mage] = true } } })
  check(M.raceClassNever(NS.DB.quest(966, "H"), F.env()) == true, "raceClassNever: another race")
  check(M.raceClassNever(NS.DB.quest(966, "H"), F.env({ race = F.RACE.orc })) == true, "raceClassNever: right race, another class")
  check(M.raceClassNever(NS.DB.quest(966, "H"), F.env({ race = F.RACE.orc, class = F.CLASS.mage })) == false, "raceClassNever: both right")
  check(M.raceClassNever(NS.DB.quest(966, "H"), F.env({ race = F.NIL, class = F.NIL })) == false, "raceClassNever: neither known")
  check(M.raceClassNever(NS.DB.quest(101, "H"), F.env()) == false, "raceClassNever: no set")
end

F.finish("model_test")
