-- View.lua: what the rebuilt window shows (mark, colour, kinds, chain part, the list's sections, map markers).
-- Part 1: made-up quests (tests/lua/fixtures_logic.lua), one per rule. Part 2: the real data (Kobold DB) for a
-- level 36 Horde Undead Paladin and a level 36 Alliance Human Warrior, every zone; measured totals printed and
-- pinned with loose bounds.
--   luajit tests/lua/view_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")

local pass, fail = 0, 0
local VERBOSE = os.getenv("VIEW_VERBOSE")
local function check(cond, name)
  if VERBOSE and tostring(name):find(VERBOSE, 1, true) then io.stdout:write("  " .. tostring(name) .. "\n") end
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end

local FILES = { "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View" }

-- ---------------------------------------------------------------- part 1: made-up quests
do
  local NS = F.load(dir, FILES)
  local V, M = NS.View, NS.Model
  F.extend(NS.DB, {
    [900] = { name = "Far Too Big", level = 26, minLevel = 18 },             -- 6 above a level 20: the game's red
    [901] = { name = "Again Today", level = 20, special = 1 },                -- repeatable
    [902] = { name = "Level Wall", level = 30, minLevel = 28 },              -- level alone, 8 to go
    [903] = { name = "After The Camp", level = 19, preAll = { 101 } },       -- an earlier quest alone
    [904] = { name = "Both Walls", level = 24, minLevel = 22, preAll = { 101 } },
    [905] = { name = "Repeat After", level = 20, special = 1, preAll = { 101 } },
    [906] = { name = "Repeat Wall", level = 30, minLevel = 30, special = 1 },
    [907] = { name = "Two Classes", classes = { [1] = true, [9] = true } },
    [908] = { name = "Everything At Once", home = "d717", elite = true, groupSize = 5, classes = { [1] = true },
              skill = { 164, 1 }, sort = F.SORT.pvp, starts = { npc = { 3 }, object = {}, item = {} } },
    [909] = { name = "Close Behind", level = 22, minLevel = 21 },            -- 1 to go: soon
    [910] = { name = "Group Only", groupSize = 3 },
    [911] = { name = "Fair Fight", level = 21 },                             -- yellow
    [912] = { name = "Easy Pickings", level = 16 },                          -- green (trivial 5 at level 20: grey below 15)
    [913] = { name = "Long Ago", level = 12 },                               -- grey
  })
  NS.Chains.reset(); M.clearCache(); M.resetHubs()
  local env = F.env()
  local function ok(cond, n) return check(cond, "made-up: " .. n) end
  local function mk(id) return V.mark(NS.DB.quest(id, "H"), env) end
  local function show(m) return tostring(m.state) .. "/" .. tostring(m.mark) .. "/" .. tostring(m.colour) .. "/" .. tostring(m.diff) end

  local m = mk(900)
  ok(m.mark == "take" and m.colour == "orange" and m.diff == "orange" and m.hard == true and m.section == "take",
    "the game's red, can take: orange with hard (" .. show(m) .. ")")
  m = mk(141)
  ok(m.mark == "take" and m.colour == "orange" and m.hard == true, "Big Brute (fixture): orange, hard")
  m = mk(911); ok(m.colour == "yellow" and m.hard == nil, "within 2 levels: yellow (" .. show(m) .. ")")
  m = mk(912); ok(m.colour == "green", "below, not grey: green (" .. show(m) .. ")")
  m = mk(913); ok(m.colour == "grey" and m.diff == "grey", "below the grey range: grey (" .. show(m) .. ")")
  m = mk(901)
  ok(m.mark == "take" and m.colour == "blue" and m.diff == "yellow", "repeatable: blue, diff kept (" .. show(m) .. ")")
  m = mk(902)
  ok(m.mark == "lock" and m.colour == "red" and m.need == 28 and m.why == "Needs level 28" and m.section == "notyet",
    "level alone: lock, red, need 28 (" .. show(m) .. ", " .. tostring(m.why) .. ")")
  m = mk(909)
  ok(m.state == "soon" and m.mark == "lock" and m.colour == "red" and m.need == 21, "soon: a red lock too, need 21")
  m = mk(903)
  ok(m.mark == "lock" and m.colour == "yellow" and m.need == nil and m.why == "After: Clear the Camp",
    "an earlier quest alone: the difficulty colour, why After (" .. show(m) .. ", " .. tostring(m.why) .. ")")
  m = mk(904)
  ok(m.mark == "lock" and m.colour == "red" and m.need == 22 and m.why == "Needs level 22",
    "level and an earlier quest: red, need, the level named first (" .. tostring(m.why) .. ")")
  m = mk(905); ok(m.mark == "lock" and m.colour == "blue" and m.need == nil, "repeatable behind an earlier quest: blue lock")
  m = mk(906); ok(m.mark == "lock" and m.colour == "red" and m.need == 30, "repeatable behind a level: red beats blue")
  m = mk(104); ok(m.mark == "turnin" and m.section == "log" and m.state == "ready", "ready: turnin, log")
  m = mk(105); ok(m.mark == "progress" and m.section == "log", "active: progress, log")
  m = mk(134); ok(m.state == "unknown" and m.mark == "take" and m.unsure == true and m.section == "unsure",
    "unknown: the take mark, unsure, its own section (review R5)")
  m = mk(102); ok(m.mark == "done" and m.section == "other", "done: other")
  m = mk(103); ok(m.mark == "done" and m.section == "other", "marked done by hand: other")
  m = mk(107); ok(m.mark == "never" and m.section == "other", "another class: never, other")
  m = mk(109); ok(m.state == "lost" and m.mark == "never" and m.section == "other", "locked out: never, other")
  m = mk(125); ok(m.mark == "lock" and (m.why == "Needs Blacksmithing 150" or m.why == "Needs skill 164 150"), "skill: " .. tostring(m.why))
  m = mk(128); ok(m.mark == "lock" and m.why == "Needs Camp Traders 3000", "reputation: " .. tostring(m.why))
  m = mk(124); ok(m.mark == "lock" and m.why == "Take first: Clear the Camp", "parent: " .. tostring(m.why))
  m = mk(122); ok(m.mark == "lock" and m.why == "After taking: Clear the Camp", "startingWith: " .. tostring(m.why))
  m = mk(184); ok(m.mark == "lock" and m.why == "Turn in first: Active One", "lead-in in the log: " .. tostring(m.why))
  m = mk(119); ok(m.mark == "lock" and m.why == "After: Clear the Camp", "one of: " .. tostring(m.why))
  m = mk(147); ok(m.ignored == true, "an ignore mark is carried")
  -- "Hide this quest" (SHEET, wave C): a hidden quest to take is under "Done or not for you"; one held stays in the log
  ok(m.mark == "take" and m.section == "other", "a hidden quest you could take: section other (" .. show(m) .. ", " .. tostring(m.section) .. ")")
  do
    local e2 = {}
    for k, v in pairs(env) do e2[k] = v end
    e2.log = { [147] = "active" }
    local mh = V.mark(NS.DB.quest(147, "H"), e2)
    ok(mh.ignored == true and mh.section == "log", "a hidden quest in the log stays in the log (" .. tostring(mh.section) .. ")")
  end
  local rk = function(id) return mk(id).rank end
  ok(rk(104) > rk(911) and rk(911) == rk(912) and rk(911) > rk(901) and rk(901) > rk(913) and rk(913) > rk(105)
     and rk(105) > rk(903) and rk(903) > rk(102) and rk(102) > rk(107) and rk(909) > rk(902),
    "rank: turnin > take o/y/g > blue > grey > progress > lock > done > never")

  -- kinds
  local function keys(ks) local t = {} for _, k in ipairs(ks) do t[#t + 1] = k.key end return table.concat(t, ",") end
  local k = V.kinds(NS.DB.quest(908, "H"), env)
  ok(keys(k) == "dungeon,elite,pvp,class,profession", "every kind, most telling first (" .. keys(k) .. ")")
  ok(#k == 5, "all five are returned: the two-symbol cap is the UI's")
  ok(k[2].group == 5 and k[2].key == "elite", "elite and group are one symbol, the group size kept")
  ok(k[4].class == 1 and k[4].classes and #k[4].classes == 1 and k[4].text == "Warrior", "class: the class index and name")
  ok(k[5].skill == 164, "profession: the skill line id (" .. tostring(k[5].skill) .. ")")
  k = V.kinds(NS.DB.quest(907, "H"), env)
  ok(keys(k) == "class" and k[1].classes[1] == 1 and k[1].classes[2] == 9 and k[1].class == 1, "two classes: sorted, the character's own drawn")
  k = V.kinds(NS.DB.quest(152, "H"), env)
  ok(k[1].key == "class" and k[1].class == 9, "another class only: the first (Warlock)")
  k = V.kinds(NS.DB.quest(153, "H"), env)
  ok(k[1].key == "profession" and k[1].skill == 202, "profession from q.skill: 202")
  k = V.kinds(NS.DB.quest(910, "H"), env); ok(keys(k) == "group", "group alone: " .. keys(k))
  k = V.kinds(NS.DB.quest(151, "H"), env); ok(k[1].key == "raid", "raid first: " .. keys(k))
  k = V.kinds(NS.DB.quest(101, "H"), env); ok(#k == 0, "a plain quest has no kind")
  local c = V.chain(NS.DB.quest(201, "H"), env)
  -- the quest page's numbers (Chains.pos, M1-056): 201 is step 2 of its line 200 -> 201 (it opens three ways)
  local c0 = NS.Chains.pos(201, env)
  ok(c and c0 and c.index == c0.index and c.count == c0.count and c.text == c0.index .. "/" .. c0.count and c.text == "2/2",
    "chain part: " .. tostring(c and c.text))
  ok(V.chain(NS.DB.quest(913, "H"), env) == nil, "no chain: nil")

  -- the list for the fixture's zone
  local envL = F.env({ log = { [104] = "ready", [105] = "active", [300] = "active", [301] = "active", [302] = "active" } })
  local sections, info = V.rows("m1411", envL)
  local byKey, total = {}, 0
  for _, s in ipairs(sections) do byKey[s.key] = s; total = total + #s.rows end
  ok(byKey.log and byKey.log.rows[1].id == 104 and byKey.log.rows[2].id == 105, "log: ready first, then in progress")
  ok(byKey.log.rows[1].line:find("turn in to Camp Leader", 1, true) ~= nil, "a log row: turn in to (" .. byKey.log.rows[1].line .. ")")
  ok(byKey.elsewhere and #byKey.elsewhere.rows == 1 and byKey.elsewhere.rows[1].id == 301 and byKey.elsewhere.title == "In your log, elsewhere",
    "a log quest of another zone with nothing to do on this map: elsewhere")
  -- the owner, 2026-11-19: in-progress quests belong in the list of the map shown. A quest the game files under
  -- another zone is this zone's "In your log" when its turn-in stands here (300) or an open objective is here (302)
  local r300, r302 = byKey.log.rows[3], byKey.log.rows[4]
  ok(#byKey.log.rows == 4 and r300 and r300.id == 300 and r300.here == "turnin" and r300.away == "Snowy Peaks"
    and r300.line:find("listed under Snowy Peaks", 1, true) ~= nil,
    "another zone's log quest handed in on this map: In your log, with the zone it is listed under (" .. tostring(r300 and r300.line) .. ")")
  ok(r302 and r302.id == 302 and r302.here == "objective" and r302.away == "Snowy Peaks",
    "another zone's log quest with an open objective on this map: In your log")
  ok(info.log == 4 and info.awayHere == 2 and info.total == V.count("m1411", F.env({})).total,
    "the two count as in your log (for you now), not as quests of the zone")
  do
    local envR = F.env({ log = { [302] = "ready", [301] = "active" } })
    local secR, infoR = V.rows("m1411", envR)
    local e = {}
    for _, s in ipairs(secR) do if s.key == "elsewhere" then e = s.rows end end
    ok(#e == 2 and infoR.awayHere == 0, "ready to hand in elsewhere: its objective no longer brings it here")
    local envD = F.env({ log = { [302] = "active" }, objectives = function(id)
      if id == 302 then return { { text = "Boar slain: 3/3", type = "monster", have = 3, need = 3, finished = true } } end
    end })
    local _, infoD = V.rows("m1411", envD)
    ok(infoD.awayHere == 0 and infoD.elsewhere == 1, "its one objective finished: nothing left to do on this map")
    local mk = V.markers("m1411", envL)
    local on300 = false
    for _, m in ipairs(mk) do for _, id in ipairs(m.ids) do if id == 300 then on300 = true end end end
    ok(on300, "its turn-in still has its marker on this map")
  end
  ok(byKey.other == nil, "the default view has no other section")
  ok(byKey.take and byKey.notyet, "take and not yet are there")
  local seenGrey = false
  for _, r in ipairs(byKey.take.rows) do
    if r.mark.diff == "grey" then seenGrey = true elseif seenGrey then seenGrey = "bad" end
  end
  ok(seenGrey ~= "bad", "take: grey ones last")
  local lastNeed = 0
  local orderOk = true
  for _, r in ipairs(byKey.notyet.rows) do
    local n = r.mark.need or 0
    if n < lastNeed then orderOk = false end
    lastNeed = n
  end
  ok(orderOk, "not yet: by the level needed")
  local lockRow
  for _, r in ipairs(byKey.notyet.rows) do if r.id == 118 then lockRow = r end end
  ok(lockRow and lockRow.line:find("After: Clear the Camp", 1, true), "a lock's line ends with why: " .. tostring(lockRow and lockRow.line))
  ok(info.shown == total and info.elsewhere == 1 and info.other > 0, "info counts (shown " .. info.shown .. ", other " .. info.other .. ")")
  local all, infoA = V.rows("m1411", envL, { all = true })
  local n, seen, dup = 0, {}, 0
  for _, s in ipairs(all) do
    for _, r in ipairs(s.rows) do
      if s.key ~= "elsewhere" and not r.away then n = n + 1 end
      if seen[r.id] then dup = dup + 1 end
      seen[r.id] = true
    end
  end
  ok(dup == 0 and n + infoA.hiddenVariants == infoA.total, "all: every quest of the zone in exactly one section ("
    .. n .. " + " .. infoA.hiddenVariants .. " hidden = " .. infoA.total .. ")")
  ok(all[#all].key == "other" and all[#all].rows[#all[#all].rows].mark.mark == "done", "other: done last")
  local f = V.rows("m1411", envL, { find = "chain" })
  local fn = 0
  for _, s in ipairs(f) do for _, r in ipairs(s.rows) do fn = fn + 1; ok(r.name:lower():find("chain", 1, true), "find: " .. r.name) end end
  ok(fn >= 2, "find narrows by name (" .. fn .. ")")
  -- ... and by who or what starts the quest (the owner looked for a quest under its starter's name)
  local gname, gid
  for _, s in ipairs(sections) do for _, r in ipairs(s.rows) do
    if not gname and r.giver and type(r.giver.name) == "string" and #r.giver.name > 3
       and not r.name:lower():find(r.giver.name:lower(), 1, true) then gname, gid = r.giver.name, r.id end
  end end
  ok(gname ~= nil, "a row with a giver's name to look for")
  if gname then
    local g, hit, bad = V.rows("m1411", envL, { find = gname:upper() }), false, 0
    for _, s in ipairs(g) do for _, r in ipairs(s.rows) do
      if r.id == gid then hit = true end
      local inName = r.name:lower():find(gname:lower(), 1, true)
      local inGiver = r.giver and r.giver.name and r.giver.name:lower():find(gname:lower(), 1, true)
      if not inName and not inGiver then bad = bad + 1 end
    end end
    ok(hit and bad == 0, "find also matches the starter's name, whatever the case (" .. gname .. ")")
  end
  ok(select(1, V.rows("m1411", envL)) == sections, "cached until reset")
  V.reset()
  ok(select(1, V.rows("m1411", envL)) ~= sections, "View.reset drops the cache")
  local s2 = V.rows("m1411", envL)
  M.resetHubs()
  ok(select(1, V.rows("m1411", envL)) ~= s2, "Model.resetHubs drops it too")

  -- markers
  local mk0 = V.markers("m1411", envL)
  local cnt, okXY = 0, true
  for i, mm in ipairs(mk0) do
    cnt = cnt + mm.count
    if not (mm.x >= 0 and mm.x <= 100 and mm.y >= 0 and mm.y <= 100 and mm.count >= 1 and #mm.ids == mm.count) then okXY = false end
    if i > 1 and mk0[i - 1].rank > mm.rank then okXY = false end
  end
  ok(okXY and #mk0 >= 3, "markers: x, y in range, counts, least useful first (" .. #mk0 .. ")")
  local leader
  for _, mm in ipairs(mk0) do if mm.key == "n:1" then leader = mm end end
  ok(leader and leader.mark == "turnin" and leader.count >= 2, "Camp Leader: the turn-in decides the mark")
  local mk5 = V.markers("m1411", envL, { merge = 5 })
  local cnt5 = 0
  for _, mm in ipairs(mk5) do cnt5 = cnt5 + mm.count end
  ok(cnt5 == cnt and #mk5 < #mk0, "merge at 5 keeps the quest count (" .. cnt .. ") and lowers the markers (" .. #mk0 .. " -> " .. #mk5 .. ")")
  local camp
  for _, mm in ipairs(mk5) do if #mm.givers >= 3 then camp = mm end end
  ok(camp and camp.key == "n:1" and camp.mark == "turnin", "the camp's givers merged at the most useful one's spot")
end

-- ---------------------------------------------------------------- part 1b: objectives, one line each (View.objectives)
do
  local NS = F.load(dir, FILES)
  local V = NS.View
  F.extend(NS.DB, {
    [950] = { name = "Tusks And Wolves", objectives = { { kind = "item", id = 4, n = 10 }, { kind = "npc", id = 3, n = 5 } } },
    [951] = { name = "Uncounted Tusks", objectives = { { kind = "item", id = 4 } } },
    [952] = { name = "Count Nothing", objectives = { { kind = "npc", id = 3 }, { kind = "area", text = "the old mill" } } },
  })
  local function ok(cond, n) return check(cond, "objectives: " .. n) end
  local function q(id) return NS.DB.quest(id, "H") end
  local function line(o) return tostring(o.text) .. " " .. o.name .. " [" .. tostring(o.source) .. (o.done and ", done" or "") .. "]" end
  -- data only: the need from the data, 0 so far (not taken yet), the item's name alone, "Kill <name>" for a creature
  local env = F.env()
  local o = V.objectives(q(950), env)
  ok(#o == 2 and o[1].name == "Boar Tusk" and o[1].text == "0 / 10" and o[1].source == "data" and o[1].done == false,
    "data only, item: " .. line(o[1]))
  ok(o[2].kind == "kill" and o[2].name:find("^Kill ") and o[2].text == "0 / 5", "data only, creature: " .. line(o[2]))
  -- bags: an item objective of a quest not in the log counts what you carry, capped at the need
  env = F.env()
  env.itemCount = function(id) if id == 4 then return 14 end return 0 end
  o = V.objectives(q(950), env)
  ok(o[1].text == "10 / 10" and o[1].have == 10 and o[1].source == "bags" and o[1].done == true, "bags, capped: " .. line(o[1]))
  ok(o[2].source == "data" and o[2].text == "0 / 5", "a creature is not counted from the bags: " .. line(o[2]))
  env.itemCount = function() return 3 end
  o = V.objectives(q(951), env)
  ok(o[1].text == "3 in bags" and o[1].need == nil and o[1].done == false, "bags with no need known: " .. line(o[1]))
  env.itemCount = function() return 0 end
  o = V.objectives(q(951), env)
  ok(o[1].text == nil and o[1].name == "Boar Tusk", "no count known and none carried: the name alone (" .. line(o[1]) .. ")")
  -- no count anywhere
  o = V.objectives(q(952), F.env())
  ok(#o == 2 and o[1].text == nil and o[2].text == nil and o[2].name:find("old mill", 1, true), "no count: names alone ("
    .. line(o[1]) .. "; " .. line(o[2]) .. ")")
  -- log progress from the game, matched by position (the data's names, the game's numbers)
  env = F.env()
  env.log[950] = "active"
  env.itemCount = function() return 99 end
  env.objectives = function(id)
    if id == 950 then return { { text = "3/10 Boar Tusk", type = "item", need = 10, have = 3, finished = false },
      { text = "5/5 Wolf slain", type = "monster", need = 5, have = 5, finished = true } } end
  end
  o = V.objectives(q(950), env)
  ok(o[1].text == "3 / 10" and o[1].source == "log" and o[1].name == "Boar Tusk" and o[1].done == false, "log: " .. line(o[1]))
  ok(o[2].text == "5 / 5" and o[2].done == true and o[2].name:find("^Kill "), "log, finished: " .. line(o[2]))
  -- the game's need for a quest not in the log, have unknown: 0 so far; an item still counted from the bags
  env = F.env()
  env.itemCount = function() return 2 end
  env.objectives = function() return { { text = "0/10  ", type = "item", need = 10 }, { text = "0/5", type = "monster", need = 5 } } end
  o = V.objectives(q(950), env)
  ok(o[1].text == "2 / 10" and o[1].source == "bags" and o[2].text == "0 / 5" and o[2].source == "game",
    "not in the log: the game's need, the bags' count (" .. line(o[1]) .. "; " .. line(o[2]) .. ")")
  -- a position mismatch: the game's lines as they are, the count stripped from their text
  env = F.env()
  env.log[952] = "active"
  env.objectives = function() return { { text = "2/8 Old Mill Crates", type = "object", need = 8, have = 2 },
    { text = "Mill searched: 0/1", type = "event", need = 1, have = 0 }, { text = "4/4  ", type = "item", need = 4, have = 4, finished = true } } end
  o = V.objectives(q(952), env)
  ok(#o == 3 and o[1].kind == "game" and o[1].name == "Old Mill Crates" and o[1].text == "2 / 8", "mismatch: " .. line(o[1]))
  ok(o[2].name == "Mill searched" and o[2].text == "0 / 1", "a count at the end of the text is stripped: " .. line(o[2]))
  ok(o[3].text == "4 / 4" and o[3].done == true and o[3].name ~= "", "a text that is only a count gets the data's name or a word: " .. line(o[3]))
  -- in the log with no number from the game: "?"
  env = F.env()
  env.log[950] = "active"
  env.objectives = function() return { { text = "", type = "item", need = 10 }, { text = "", type = "monster", need = 5 } } end
  o = V.objectives(q(950), env)
  ok(o[2].text == "? / 5" and o[2].done == false, "in the log, no number from the game: ? (" .. line(o[2]) .. ")")
  -- a failing env call is no error
  env = F.env()
  env.objectives = function() error("no") end
  env.itemCount = function() error("no") end
  local good, res = pcall(V.objectives, q(950), env)
  ok(good and #res == 2 and res[1].source == "data", "env calls that raise errors fall back to the data")
end

-- ---------------------------------------------------------------- part 3: the review's logic fixes (L1, 2026-11-19)
do
  local NS = F.load(dir, FILES)
  local V, M, R = NS.View, NS.Model, NS.Rules
  local function ok(cond, n) return check(cond, "L1: " .. n) end
  NS.DB.refreshHubs = function() M.resetHubs() end      -- as DB.lua's: only hub names changed
  -- an NPC with two spawns on the map, the first "place not known" (-1, -1); an object giver beside it
  local realNpc = NS.DB.npc
  NS.DB.npc = function(id)
    if id == 50 then
      return { id = 50, name = "Late Spot", spawns = { [1411] = { { -1, -1 }, { 55, 45 } } }, paths = {} }
    end
    if id == 51 then return { id = 51, name = "Nowhere Known", spawns = { [1411] = { { -1, -1 } } }, paths = {} } end
    return realNpc(id)
  end
  F.extend(NS.DB, {
    [960] = { name = "Two Givers", level = 20, starts = { npc = { 3, 2 }, object = {}, item = {} } },     -- 80,20 and 42,61
    [961] = { name = "Late Spot Task", level = 20, starts = { npc = { 51, 50 }, object = {}, item = {} } },
    [962] = { name = "Opened By Many", level = 20, startingWith = { 101, 120, 136, 211 } },
    [963] = { name = "Needs Ghost", level = 20, preAll = { 99999 } },
    [964] = { name = "Clear the Camp", level = 20 },                     -- same name as 101
    [965] = { name = "After A Twin", level = 20, preAll = { 964 } },
    [966] = { name = "Kinds Differ", level = 20, objectives = { { kind = "npc", id = 8, n = 6 }, { kind = "item", id = 4, n = 3 } } },
    [967] = { name = "Again Repeat", level = 20, special = 1 },
    [968] = { name = "Fork Part", level = 20 },                            -- same name as 204, the chain's deepest
  })
  -- the made-up quests of this part are filed under the fixture's zone
  local realZone = NS.DB.zone
  local zoneMemo = {}
  NS.DB.zone = function(key, side)
    local z = realZone(key, side)
    if key ~= "m1411" or not z then return z end
    if not zoneMemo[z] then
      local c = {}
      for k, v in pairs(z) do c[k] = v end
      c.quests = {}
      for _, id in ipairs(z.quests) do c.quests[#c.quests + 1] = id end
      for _, id in ipairs({ 960, 961, 962, 963, 964, 965 }) do c.quests[#c.quests + 1] = id end
      zoneMemo[z] = c
    end
    return zoneMemo[z]
  end
  NS.Chains.reset(); M.clearCache(); M.resetHubs()

  -- R2: the log beats done and a hand mark
  local env = F.env({ log = { [102] = "active", [103] = "ready", [104] = "ready", [105] = "active" } })
  ok(R.state(NS.DB.quest(102, "H"), env) == "active", "R2: done before and in the log again: active")
  ok(R.state(NS.DB.quest(103, "H"), env) == "ready", "R2: marked done by hand and in the log: ready")
  local m = V.mark(NS.DB.quest(102, "H"), env)
  ok(m.mark == "progress" and m.section == "log", "R2: its mark is in progress, in the log")
  -- R18: failed
  env = F.env({ log = { [105] = "failed" } })
  local st, rs = R.state(NS.DB.quest(105, "H"), env)
  m = V.mark(NS.DB.quest(105, "H"), env)
  ok(st == "active" and rs.failed == true and m.failed == true and m.mark == "progress", "R18: failed: active, failed = true")
  ok(R.stateLine(NS.DB.quest(105, "H"), env) == "Failed", "R18: the state line says Failed")
  ok(V.mark(NS.DB.quest(104, "H"), F.env()).failed == nil, "R18: not failed: no flag")

  -- R5: the "Might be for you" section
  local keys = {}
  for i, s in ipairs(V.SECTIONS) do keys[#keys + 1] = s.key end
  ok(table.concat(keys, ",") == "log,elsewhere,take,unsure,notyet,other", "R5: unsure after take, before not yet: " .. table.concat(keys, ","))
  local title
  for _, s in ipairs(V.SECTIONS) do if s.key == "unsure" then title = s.title end end
  ok(title == "Might be for you", "R5: its title")
  env = F.env({ skill = F.NIL })
  m = V.mark(NS.DB.quest(126, "H"), env)
  ok(m.unsure == true and m.section == "unsure" and (m.why == "Needs skill 164 50: not checked" or m.why == "Needs Blacksmithing 50: not checked"),
    "R5: a skill not known: " .. tostring(m.why))
  m = V.mark(NS.DB.quest(135, "H"), F.env())
  ok(m.section == "unsure" and m.why == "Who gives it: not recorded", "R5: no giver recorded: " .. tostring(m.why))
  m = V.mark(NS.DB.quest(132, "H"), F.env())
  ok(m.section == "unsure" and m.why == "Needs a specialization: not checked", "R5: specialization: " .. tostring(m.why))
  m = V.mark(NS.DB.quest(128, "H"), F.env({ rep = {} }))
  ok(m.section == "unsure" and m.why == "Needs Camp Traders 3000: not checked", "R5: reputation not known: " .. tostring(m.why))
  -- skillAll = false: a skill the game's list lacks is not known (a folded header); true / nil: 0
  ok(R.state(NS.DB.quest(126, "H"), F.env({ skill = { [186] = 10 }, skillAll = false })) == "unknown", "R5: skillAll false: missing = not known")
  ok(R.state(NS.DB.quest(126, "H"), F.env({ skill = { [186] = 10 }, skillAll = true })) == "locked", "R5: skillAll true: missing = 0")
  ok(R.state(NS.DB.quest(127, "H"), F.env({ skill = { [186] = 10 }, skillAll = false })) == "open", "R5: ranks: one met is enough")
  local secs, info = V.rows("m1411", F.env())
  local un
  for _, s in ipairs(secs) do if s.key == "unsure" then un = s end end
  ok(un and un.title == "Might be for you" and #un.rows == info.unsure and info.unsure >= 3, "R5: the section and info.unsure ("
    .. tostring(info.unsure) .. ")")
  local lineOk = true
  for _, r in ipairs(un and un.rows or {}) do if not (r.mark.why and r.line:find(r.mark.why, 1, true)) then lineOk = false end end
  ok(lineOk, "R5: an unsure row's line ends with why")
  local function markerIds(list)
    local t = {}
    for _, mm in ipairs(list) do for _, id in ipairs(mm.ids) do t[id] = true end end
    return t
  end
  local plain, withU = markerIds(V.markers("m1411", F.env())), markerIds(V.markers("m1411", F.env(), { unsure = true }))
  local leaks, adds = 0, 0
  for _, r in ipairs(un and un.rows or {}) do
    if plain[r.id] then leaks = leaks + 1 end
    if withU[r.id] then adds = adds + 1 end
  end
  ok(leaks == 0 and adds >= 1, "R5: unsure quests off the map unless asked (" .. leaks .. " shown, " .. adds .. " with opts.unsure)")
  ok(info.take == #((function() for _, s in ipairs(secs) do if s.key == "take" then return s.rows end end return {} end)()),
    "R5: info.take counts take alone")

  -- R4: a log quest the data lacks
  env = F.env({ log = { [104] = "ready", [70001] = "active", [70002] = "failed" } })
  env.logInfo = { [70001] = { name = "A Game Quest", level = 19, header = "Dusty Plains" },
                  [70002] = { name = "Far Away Quest", level = 30, header = "Elsewhere Land" } }
  secs, info = V.rows("m1411", env)
  local u1, u2, u1sec, u2sec
  for _, s in ipairs(secs) do for _, r in ipairs(s.rows) do
    if r.id == 70001 then u1, u1sec = r, s.key end
    if r.id == 70002 then u2, u2sec = r, s.key end
  end end
  ok(u1 and u1.unknown == true and u1.name == "A Game Quest" and u1.level == 19 and u1sec == "log" and u1.mark.mark == "progress"
    and u1.mark.unknown == true, "R4: an unknown log quest: a row, the game's name and level, this zone's log by its header")
  ok(u2 and u2sec == "elsewhere" and u2.mark.failed == true, "R4: under another header: elsewhere; failed flagged")
  ok(info.unknownLog == 2, "R4: info.unknownLog (" .. tostring(info.unknownLog) .. ")")
  ok(u1 and u1.line:find("Candle has no data", 1, true) and #u1.kinds == 0 and u1.chain == nil and u1.giver == nil,
    "R4: its line says Candle has no data: " .. tostring(u1 and u1.line))

  -- R8: a search filters the cached rows; results as before; View.count
  env = F.env()
  local full = V.rows("m1411", env, { all = true })
  local function idsOf(sections)
    local t = {}
    for _, s in ipairs(sections) do for _, r in ipairs(s.rows) do t[#t + 1] = s.key .. ":" .. r.id end end
    return table.concat(t, ",")
  end
  local function oldFind(sections, needle, all)
    local t = {}
    for _, s in ipairs(sections) do
      if all or s.key ~= "other" then
        for _, r in ipairs(s.rows) do
          if r.name:lower():find(needle, 1, true) or (r.giver and type(r.giver.name) == "string" and r.giver.name:lower():find(needle, 1, true)) then
            t[#t + 1] = s.key .. ":" .. r.id
          end
        end
      end
    end
    return table.concat(t, ",")
  end
  local same = true
  for _, needle in ipairs({ "camp", "CHAIN", "e", "leader", "zzz", "Clear the" }) do
    for _, all in ipairs({ false, true }) do
      local got, gi = V.rows("m1411", env, { find = needle, all = all })
      local n = 0
      for _, s in ipairs(got) do n = n + #s.rows end
      if idsOf(got) ~= oldFind(full, needle:lower(), all) or gi.shown ~= n then same = false end
    end
  end
  ok(same, "R8: every search gives the rows the old build gave, same order, shown counted")
  local a1 = V.rows("m1411", env, { find = "camp" })
  ok(V.rows("m1411", env, { find = "camp" }) == a1, "R8: the same search again: the kept answer")
  local b1 = V.rows("m1411", env, { find = "chain" })
  ok(b1 ~= a1 and V.rows("m1411", env, { find = "camp" }) ~= a1, "R8: one slot only (no entry per search text)")
  local cnt = V.count("m1411", env)
  local _, infoD = V.rows("m1411", env)
  ok(cnt == infoD and cnt.total == select(2, V.rows("m1411", env, { all = true })).total, "R8: View.count is the build's info")

  -- R12: every giver; R19: a later good spawn
  env = F.env()
  local row960, row961
  for _, s in ipairs(V.rows("m1411", env)) do for _, r in ipairs(s.rows) do
    if r.id == 960 then row960 = r end
    if r.id == 961 then row961 = r end
  end end
  ok(row960 and row960.giver.key == "n:3" and #row960.givers == 2 and row960.givers[2].key == "n:2" and row960.givers[2].x == 42,
    "R12: row.giver the first, row.givers both")
  local at = {}
  for _, mm in ipairs(V.markers("m1411", env)) do for _, id in ipairs(mm.ids) do if id == 960 then at[#at + 1] = mm.key end end end
  table.sort(at)
  ok(#at == 2 and at[1] == "n:2" and at[2] == "n:3", "R12: the quest at both givers' markers (" .. table.concat(at, ",") .. ")")
  local merged = 0
  for _, mm in ipairs(V.markers("m1411", env, { merge = 100 })) do
    local seen = {}
    for _, id in ipairs(mm.ids) do if seen[id] then merged = -1000 end seen[id] = true end
    merged = merged + #mm.ids
  end
  ok(merged > 0, "R12: merged into one, a quest is listed once")
  ok(row961 and row961.giver.key == "n:50" and row961.giver.x == 55 and row961.giver.y == 45,
    "R19: the giver whose first spawn is (-1, -1) keeps its later spot")
  ok(M.spotOn(NS.DB.npc(51), 1411) == nil and select(1, M.spotOn(NS.DB.npc(50), 1411)) == 55, "R19: Model.spotOn tests every spawn")
  local hubBad = 0
  for _, h in ipairs(M.hubs("m1411", "H")) do if h.x < 0 or h.y < 0 then hubBad = hubBad + 1 end end
  ok(hubBad == 0, "R19: no hub at (-1, -1)")

  -- R20: the words
  env = F.env()
  m = V.mark(NS.DB.quest(133, "H"), env)
  ok(m.why == "Not while in your log: Active One", "R20: exclusive in the log: " .. tostring(m.why))
  m = V.mark(NS.DB.quest(962, "H"), F.env({ done = {}, log = {} }))
  ok(m.why == "After taking: Clear the Camp (" .. (M.questTag(101, F.env()) or "") .. ") or Alt Route or New Plain (+1 more)"
     or (m.why and m.why:find("^After taking: .- or .- or .- %(%+1 more%)$") ~= nil), "R20: up to three named: " .. tostring(m.why))
  m = V.mark(NS.DB.quest(963, "H"), env)
  ok(m.why == "Needs a quest Candle has no data for", "R20: a prerequisite the data lacks: " .. tostring(m.why))
  local _, r963 = R.state(NS.DB.quest(963, "H"), env)
  ok(r963[1] and r963.fails[1].missing == true and r963.fails[1].text:find("a quest Candle has no data for", 1, true),
    "R20: Rules says so too: " .. tostring(r963.fails[1] and r963.fails[1].text))

  -- R14: tagged names in Rules' lines, no side = both names
  local _, r965 = R.state(NS.DB.quest(965, "H"), F.env())
  local t965 = r965.fails[1] and r965.fails[1].text or ""
  ok(t965:find("Clear the Camp (", 1, true) ~= nil, "R14: a lock reason names a same-named quest with its tag: " .. t965)
  ok(R.tagged(965, F.env()) == "After A Twin", "R14: a unique name has no tag")
  ok(R.questName(160, nil) == "Shared Task", "R14: no side, both factions name it alike: the name")
  do                                    -- the faction views name it differently (review LG12): both names, Alliance first
    local base = NS.DB.quest
    NS.DB.quest = function(id, side)
      local qq = base(id, side)
      if id == 160 and side == "A" and qq then
        local c = {}
        for k, v in pairs(qq) do c[k] = v end
        c.name = "Shared Task Of The Alliance"
        return c
      end
      return qq
    end
    ok(R.questName(160, nil) == "Shared Task Of The Alliance / Shared Task", "R14: no side, two names: \"A / H\" ("
      .. tostring(R.questName(160, nil)) .. ")")
    ok(R.questName(160, "H") == "Shared Task" and R.questName(160, "A") == "Shared Task Of The Alliance",
      "R14: with a side, that side's name alone")
    NS.DB.quest = base
  end
  ok(R.tagged(99999, F.env()):find("no data for", 1, true) ~= nil, "R14: a quest the data lacks is said so")
  local ch = NS.Chains.of(201, "H")
  ok(ch and ch.name:find("^Fork Part %(") ~= nil, "R14: an unnamed chain is named after its deepest quest, tagged: " .. tostring(ch and ch.name))
  local g = NS.Chains.goal(204, F.env())
  ok(g.steps[#g.steps].name:find("^Fork Part %(") ~= nil, "R14: a goal's steps are tagged: " .. tostring(g.steps[#g.steps].name))

  -- R7: same-named lookups through the index, no search of the data per name
  local finds = 0
  local realFind = NS.DB.find
  NS.DB.find = function(...) finds = finds + 1 return realFind(...) end
  M.clearCache(); M.resetNames()
  local fam = M.sameName(101, F.env())
  local tn = M.taggedName(964, F.env())
  ok(finds == 0 and #fam == 2 and fam[1] == 101 and fam[2] == 964, "R7: Model.sameName from the index (" .. finds .. " searches)")
  ok(tn:find("^Clear the Camp %(") ~= nil, "R7: tagged: " .. tn)
  NS.DB.find = realFind

  -- R9 (View): a hub name reading leaves the lists; a quest record reading drops them
  env = F.env()
  local before = V.rows("m1411", env)
  local resets = V.resets
  if NS.DB.refreshHubs then NS.DB.refreshHubs() end
  ok(V.rows("m1411", env) == before, "R9: DB.refreshHubs (hub names) keeps the lists")
  M.resetHubs()
  ok(V.rows("m1411", env) ~= before and V.resets == resets + 1, "R9: Model.resetHubs (a record changed) drops them")

  -- R13: objectives by kind and name
  env = F.env({ log = { [966] = "active" } })
  env.objectives = function() return {
    { text = "Boar Tusk: 2/3", type = "item", need = 3, have = 2 }, { text = "Boar slain: 4/6", type = "monster", need = 6, have = 4 } } end
  local o = V.objectives(NS.DB.quest(966, "H"), env)
  ok(#o == 2 and o[1].kind == "collect" and o[1].name == "Boar Tusk" and o[1].text == "2 / 3" and o[1].item == 4
     and o[2].kind == "kill" and o[2].text == "4 / 6", "R13: the game's order differs: paired by kind and name ("
     .. tostring(o[1].name) .. " " .. tostring(o[1].text) .. "; " .. tostring(o[2].name) .. " " .. tostring(o[2].text) .. ")")
  env.objectives = function() return {
    { text = "Something else: 0/3", type = "object", need = 3, have = 0 }, { text = "Boar slain: 4/6", type = "monster", need = 6, have = 4 } } end
  env.itemCount = function() return 9 end
  o = V.objectives(NS.DB.quest(966, "H"), env)
  ok(o[1].kind == "game" and o[1].item == nil and o[1].text == "0 / 3" and o[2].kind == "kill" and o[2].text == "4 / 6",
    "R13: no match: the game's words and numbers alone, no bag count from a line paired by place")

  -- chain depth does not depend on which quest is asked first (the uncut loop 230 <-> 231)
  NS.Chains.useBaked(false)
  NS.Chains.reset()
  local d230a, d231a = NS.Chains.depth(230, "H"), NS.Chains.depth(231, "H")
  NS.Chains.reset()
  local d231b, d230b = NS.Chains.depth(231, "H"), NS.Chains.depth(230, "H")
  ok(d230a == d230b and d231a == d231b, "chain depth in a loop the same whichever is asked first (" .. d230a .. "/" .. d231a
    .. " and " .. d230b .. "/" .. d231b .. ")")
  NS.Chains.useBaked(true)
  NS.DB.npc = realNpc
end

-- ---------------------------------------------------------------- part 4: "In your log, elsewhere" by zone (LIST, 2026-11-19)
do
  local NS = F.load(dir, FILES)
  local V = NS.View
  local away = { npc = { 4 }, object = {} }        -- handed in on Snowy Peaks' map: nothing to do on Dusty Plains'
  F.extend(NS.DB, {
    [950] = { name = "Peak Walk", level = 31, home = "m1426", starts = { npc = { 4 } }, ends = away },
    [951] = { name = "Peak Return", level = 25, home = "m1426", starts = { npc = { 4 } }, ends = away },
    [952] = { name = "Mine Errand", level = 22, home = "d717", starts = { npc = { 4 } }, ends = away },
    [953] = { name = "Filed Oddly", level = 12, home = "d717", starts = { npc = { 4 } }, ends = away },
    [954] = { name = "Pact Errand", level = 20, home = "s61", starts = { npc = { 4 } }, ends = away },
    [955] = { name = "Back To Camp", level = 20, home = "m1426", starts = { npc = { 4 } } },   -- handed in here
  })
  NS.Chains.reset(); NS.Model.clearCache(); NS.Model.resetHubs()
  local function ok(cond, n) return check(cond, "elsewhere by zone: " .. n) end
  local env = F.env({ log = { [950] = "active", [951] = "ready", [952] = "active", [953] = "active", [954] = "active",
    [955] = "active", [70010] = "active", [70011] = "active" } })
  env.logInfo = {
    [953] = { header = "Snowy Peaks" },                  -- the game files a d717 quest under Snowy Peaks: it wins
    [954] = { header = "Mystery Header" },               -- a header that names no zone: its own group, no zone
    [70010] = { name = "Lost Quest", level = 18 },       -- the data lacks it and no header: the last group
    [70011] = { name = "Mine Rumour", level = 21, header = "old mine" },   -- a header matched whatever the case
  }
  local secs = V.rows("m1411", env)
  local el, log
  for _, s in ipairs(secs) do if s.key == "elsewhere" then el = s elseif s.key == "log" then log = s end end
  local function ids(rows) local t = {} for _, r in ipairs(rows or {}) do t[#t + 1] = r.id end return table.concat(t, ",") end
  ok(el and el.groups and #el.groups == 4, "four groups (" .. tostring(el and el.groups and #el.groups) .. ")")
  local g = el and el.groups or {}
  local names = {}
  for i, gr in ipairs(g) do names[i] = gr.name end
  ok(table.concat(names, "|") == "Mystery Header|Old Mine|Snowy Peaks|Zone not known",
    "groups by zone, a zone named by Candle's name whatever the header's case (LK10), alphabetical, zone not known last ("
    .. table.concat(names, "|") .. ")")
  ok(g[1] and g[1].zone == nil and g[1].key == "h:mystery header" and ids(g[1].rows) == "954", "a header naming no zone: no zone to go to")
  ok(g[2] and g[2].zone == "d717" and g[2].key == "d717" and ids(g[2].rows) == "70011,952",
    "a header matched to a zone by name (the data's own quest and one the data lacks): " .. ids(g[2] and g[2].rows))
  ok(g[3] and g[3].zone == "m1426" and ids(g[3].rows) == "951,953,950" and g[3].ready == 1,
    "ready to hand in first in its group, then by level (" .. ids(g[3] and g[3].rows) .. ")")
  ok(g[4] and g[4].key == V.NO_ZONE and g[4].zone == nil and ids(g[4].rows) == "70010", "a quest whose zone is not known: the last group")
  ok(ids(el and el.rows) == "954,70011,952,951,953,950,70010", "the section's rows in group order (" .. ids(el and el.rows) .. ")")
  local r955 = nil
  for _, r in ipairs(log and log.rows or {}) do if r.id == 955 then r955 = r end end
  ok(r955 and r955.away == "Snowy Peaks" and r955.group == nil, "the hereFor rule unchanged: handed in here, so In your log")
  -- no header at all: the home zone's name
  local env2 = F.env({ log = { [950] = "active", [952] = "ready" } })
  local s2 = V.rows("m1411", env2)
  local e2
  for _, s in ipairs(s2) do if s.key == "elsewhere" then e2 = s end end
  local g2 = e2 and e2.groups or {}
  ok(#g2 == 2 and g2[1].name == "Old Mine" and g2[1].zone == "d717" and g2[2].name == "Snowy Peaks" and g2[2].zone == "m1426",
    "without the game's headers: the home zone's name and key")
  -- search: the groups are of the rows found
  local s3 = V.rows("m1411", env, { find = "peak" })
  local e3
  for _, s in ipairs(s3) do if s.key == "elsewhere" then e3 = s end end
  ok(e3 and #e3.groups == 1 and e3.groups[1].zone == "m1426" and ids(e3.rows) == "951,950", "a search keeps the groups of what it found")
  -- View.groups on a filtered list (the panel's marker filter)
  local cut = V.groups({ el.rows[1], el.rows[4], el.rows[6] })
  ok(#cut == 2 and cut[1].name == "Mystery Header" and #cut[2].rows == 2, "View.groups cuts any list of elsewhere rows")
  ok(#V.groups(nil) == 0, "View.groups(nil): none")
end

-- ---------------------------------------------------------------- part 5: the logic review's fixes (LG / LK, 2026-11-19)
do
  local NS = F.load(dir, FILES)
  local V, M, R = NS.View, NS.Model, NS.Rules
  local function ok(cond, n) return check(cond, "review 2: " .. n) end
  F.extend(NS.DB, {
    [970] = { name = "Twin Rite", level = 20, races = { [F.RACE.orc] = true } },
    [971] = { name = "Twin Rite", level = 20, races = { [F.RACE.troll] = true } },
    [972] = { name = "Same Kind Twice", level = 20, objectives = { { kind = "npc", id = 8, n = 5 }, { kind = "npc", id = 9, n = 10 } } },
    [973] = { name = "Boars Of Every Kind", level = 20, objectives = { { kind = "npc", id = 8, n = 6 }, { kind = "npc", id = 10, n = 4 },
      { kind = "item", id = 4, n = 3 } } },
    [974] = { name = "Hound Or Boar", level = 20, objectives = { { kind = "npc", id = 8, n = 5 }, { kind = "npc", id = 11, n = 2 } } },
    [975] = { name = "Alliance View Only", level = 20, home = "m1426", starts = { npc = { 4 } }, ends = { npc = { 4 }, object = {} } },
    [976] = { name = "Arctic Errand", level = 25, home = "m1426", starts = { npc = { 4 } }, ends = { npc = { 4 }, object = {} } },
    [977] = { name = "Deep Errand", level = 25, home = "d718", starts = { npc = { 4 } }, ends = { npc = { 4 }, object = {} } },
  })
  local realNpc = NS.DB.npc
  NS.DB.npc = function(id)
    if id == 10 then return { id = 10, name = "Wild Boar", spawns = { [1411] = { { 33, 33 } } }, paths = {} } end
    if id == 11 then return { id = 11, name = "Boarhound", spawns = { [1411] = { { 34, 34 } } }, paths = {} } end
    return realNpc(id)
  end
  -- 975 exists in the Alliance view only (the Horde view of the data has no record)
  local qBase = NS.DB.quest
  NS.DB.quest = function(id, side)
    if id == 975 and side ~= "A" then return nil end
    return qBase(id, side)
  end
  -- a second zone named "Old Mine" (the real data has Dire Maul four times, Blackrock Depths twice)
  local zBase, zsBase = NS.DB.zone, NS.DB.zones
  local d718 = { key = "d718", name = "Old Mine", kind = "dungeon", quests = { 977 }, startsHere = {} }
  local zoneMemo = {}
  NS.DB.zone = function(key, side)
    if key == "d718" then return d718 end
    local z = zBase(key, side)
    if key ~= "m1411" or not z then return z end
    if not zoneMemo[z] then
      local c = {}
      for k, v in pairs(z) do c[k] = v end
      c.quests = {}
      for _, id in ipairs(z.quests) do c.quests[#c.quests + 1] = id end
      for _, id in ipairs({ 970, 971 }) do c.quests[#c.quests + 1] = id end
      zoneMemo[z] = c
    end
    return zoneMemo[z]
  end
  NS.DB.zones = function()
    local t = zsBase()
    t[#t + 1] = "d718"
    table.sort(t)
    return t
  end
  NS.Chains.reset(); M.clearCache(); M.resetHubs()
  local function where(env, id, opts)
    local found, n = nil, 0
    for _, s in ipairs(V.rows("m1411", env, opts or { all = true })) do
      for _, r in ipairs(s.rows) do if r.id == id then found = s.key; n = n + 1 end end
    end
    return found, n
  end

  -- LG1: a held quest is never hidden as a race or class variant (a Troll holds the Orc's Twin Rite)
  local env = F.env({ log = { [970] = "active" } })
  local sec, n = where(env, 970)
  local _, info = V.rows("m1411", env)
  ok(sec == "log" and n == 1 and info.hiddenVariants == 0, "LG1: a held variant of another race has its row ("
    .. tostring(sec) .. ", hidden " .. info.hiddenVariants .. ")")
  local r970, r971
  for _, s in ipairs(V.rows("m1411", env, { all = true })) do for _, r in ipairs(s.rows) do
    if r.id == 970 then r970 = r elseif r.id == 971 then r971 = r end
  end end
  ok(r970 and r971 and r970.name ~= r971.name and r970.name:find("^Twin Rite %(") and r971.name:find("^Twin Rite %("),
    "LG1: both variants named apart (" .. tostring(r970 and r970.name) .. " / " .. tostring(r971 and r971.name) .. ")")
  sec = where(F.env({ log = {} }), 970)
  local _, infoN = V.rows("m1411", F.env({ log = {} }))
  ok(sec == nil and infoN.hiddenVariants == 1, "LG1: not held: still hidden (the variant rule itself unchanged)")
  sec = where(F.env({ log = {}, done = { [970] = true } }), 970)
  ok(sec == "other", "LG1: a done variant of another race: under Done (" .. tostring(sec) .. ")")
  -- a held quest the data has for the Alliance view only: listed with that view's record, once
  env = F.env({ log = { [975] = "active" } })
  sec, n = where(env, 975)
  ok(sec == "elsewhere" and n == 1, "LG1: a held quest known to the other faction's view only has its row (" .. tostring(sec) .. ")")
  -- every held quest exactly once, the count of held rows = the log's count
  env = F.env({ log = { [970] = "active", [975] = "active", [104] = "ready", [105] = "active", [301] = "active",
    [302] = "active", [70030] = "active" } })
  local held, dup, seen = 0, 0, {}
  for _, s in ipairs(V.rows("m1411", env)) do for _, r in ipairs(s.rows) do
    if env.log[r.id] ~= nil then held = held + 1; if seen[r.id] then dup = dup + 1 end; seen[r.id] = true end
  end end
  local logN = 0
  for _ in pairs(env.log) do logN = logN + 1 end
  ok(held == logN and dup == 0, "LG1: the held rows of the default view = the log's count (" .. held .. " / " .. logN .. ")")
  ok(M.raceClassNever(NS.DB.quest(970, "H"), F.env()) == true and M.raceClassNever(NS.DB.quest(971, "H"), F.env()) == false
    and M.raceClassNever(NS.DB.quest(970, "H"), F.env({ race = F.NIL })) == false,
    "raceClassNever: the race and class sets alone (a race not known fails nothing)")
  local calls = 0
  local realReasons = R.reasons
  R.reasons = function(...) calls = calls + 1 return realReasons(...) end
  M.distinct({ 970, 971, 101, 964 }, F.env())
  R.reasons = realReasons
  ok(calls == 0, "Model.distinct no longer builds Rules.reasons to read two sets (" .. calls .. " calls)")

  -- LG2: the hereFor answer follows objective progress on the same env (no new env version)
  local prog = { have = 0, fin = false }
  env = F.env({ log = { [302] = "active" }, objectives = function(id)
    if id == 302 then return { { text = "Boar slain: " .. prog.have .. "/3", type = "monster", have = prog.have, need = 3, finished = prog.fin } } end
  end })
  local _, i1 = V.rows("m1411", env)
  local b1 = V.builds or 0
  V.rows("m1411", env); V.markers("m1411", env); V.count("m1411", env)
  ok(i1.awayHere == 1 and V.builds == b1, "LG2: open objective here: In your log; asking again builds nothing")
  prog.have, prog.fin = 3, true
  local _, i2 = V.rows("m1411", env)
  ok(i2.awayHere == 0 and i2.elsewhere == 1 and (V.builds or 0) == b1 + 1,
    "LG2: the objective finished, same env: elsewhere at once (awayHere " .. i2.awayHere .. ", builds +" .. ((V.builds or 0) - b1) .. ")")
  prog.have, prog.fin = 1, false
  local _, i3 = V.rows("m1411", env)
  ok(i3.awayHere == 1, "LG2: and back when it is open again")
  -- an item objective follows the bags the same way
  F.extend(NS.DB, { [978] = { name = "Tusk Run", level = 20, home = "m1426", starts = { npc = { 4 } },
    ends = { npc = { 4 }, object = {} }, objectives = { { kind = "item", id = 4, n = 3 } } } })
  local bag = 0
  env = F.env({ log = { [978] = "active" }, itemCount = function(id) if id == 4 then return bag end return 0 end })
  local _, j1 = V.rows("m1411", env)
  bag = 5
  local _, j2 = V.rows("m1411", env)
  ok(j1.awayHere == 1 and j2.awayHere == 0, "LG2: three tusks in the bags: nothing left to do here (" .. j1.awayHere .. " -> " .. j2.awayHere .. ")")

  -- LG3: lines paired by name, longest first, whole words, each used once
  env = F.env({ log = { [972] = "active" } })
  env.objectives = function() return {
    { text = "Deep Delver slain: 7/10", type = "monster", need = 10, have = 7 },
    { text = "Boar slain: 1/5", type = "monster", need = 5, have = 1 } } end
  local o = V.objectives(NS.DB.quest(972, "H"), env)
  ok(o[1].id == 9 and o[1].text == "7 / 10" and o[2].id == 8 and o[2].text == "1 / 5",
    "LG3: same kinds in another order: by name (" .. tostring(o[1].name) .. " " .. tostring(o[1].text) .. "; "
    .. tostring(o[2].name) .. " " .. tostring(o[2].text) .. ")")
  env = F.env({ log = { [973] = "active" } })
  env.objectives = function() return {
    { text = "Boar Tusk: 1/3", type = "item", need = 3, have = 1 },
    { text = "Wild Boar slain: 2/4", type = "monster", need = 4, have = 2 },
    { text = "Boar slain: 0/6", type = "monster", need = 6, have = 0 } } end
  o = V.objectives(NS.DB.quest(973, "H"), env)
  ok(o[1].item == 4 and o[2].id == 10 and o[2].text == "2 / 4" and o[3].id == 8 and o[3].text == "0 / 6",
    "LG3: a name inside a longer name takes its own line (" .. tostring(o[2].name) .. " " .. tostring(o[2].text) .. "; "
    .. tostring(o[3].name) .. " " .. tostring(o[3].text) .. ")")
  env.objectives = function() return {
    { text = "Boars slain: 4/6", type = "monster", need = 6, have = 4 },
    { text = "Wild Boar slain: 1/4", type = "monster", need = 4, have = 1 },
    { text = "Boar Tusk: 0/3", type = "item", need = 3, have = 0 } } end
  o = V.objectives(NS.DB.quest(973, "H"), env)
  ok(o[1].id == 8 and o[1].text == "4 / 6" and o[2].id == 10 and o[3].item == 4, "LG3: a plural still names it")
  env = F.env({ log = { [974] = "active" } })
  env.objectives = function() return {
    { text = "Boarhound slain: 1/2", type = "monster", need = 2, have = 1 },
    { text = "Boar slain: 3/5", type = "monster", need = 5, have = 3 } } end
  o = V.objectives(NS.DB.quest(974, "H"), env)
  ok(o[1].id == 11 and o[1].text == "1 / 2" and o[2].id == 8 and o[2].text == "3 / 5",
    "LG3: \"Boar\" is not a word of \"Boarhound\"")
  -- no name in the game's text at all (renamed in Forever): by place, as before
  env.objectives = function() return {
    { text = "Thing A: 1/5", type = "monster", need = 5, have = 1 }, { text = "Thing B: 0/2", type = "monster", need = 2, have = 0 } } end
  o = V.objectives(NS.DB.quest(974, "H"), env)
  ok(o[1].id == 8 and o[1].text == "1 / 5" and o[2].id == 11 and o[1].matched == nil, "LG3: no name matched: by place")

  -- LG4: the merge distance is rounded and a zone keeps a bounded number of marker answers
  env = F.env()
  local m1 = V.markers("m1411", env, { merge = 2.5 })
  ok(V.markers("m1411", env, { merge = 2.5004 }) == m1, "LG4: 2.5 and 2.5004 share one answer")
  for i = 1, (V.MARK_SLOTS or 8) + 1 do V.markers("m1411", env, { merge = 3 + i }) end
  local m2 = V.markers("m1411", env, { merge = 2.5 })
  ok(m2 ~= m1 and #m2 == #m1, "LG4: past " .. tostring(V.MARK_SLOTS) .. " distances the kept answers are dropped and made again")
  collectgarbage(); collectgarbage()
  local k0 = collectgarbage("count")
  for i = 1, 2000 do V.markers("m1411", env, { merge = 2 + i / 7 }) end
  collectgarbage(); collectgarbage()
  ok(collectgarbage("count") - k0 < 500, string.format("LG4: 2,000 distinct distances keep little (%.0f KB)", collectgarbage("count") - k0))

  -- LK9: a held quest the game files under the zone shown is in this zone's log, never in a group named after it
  env = F.env({ log = { [301] = "active" } })
  env.logInfo = { [301] = { header = "Dusty Plains" } }
  local secs = V.rows("m1411", env)
  local r301, s301, selfGroup = nil, nil, false
  for _, s in ipairs(secs) do
    for _, r in ipairs(s.rows) do if r.id == 301 then r301, s301 = r, s.key end end
    for _, g in ipairs(s.groups or {}) do if g.zone == "m1411" then selfGroup = true end end
  end
  ok(s301 == "log" and r301.here == "header" and r301.away == "Snowy Peaks" and r301.group == nil and not selfGroup,
    "LK9: filed under this zone by the game: In your log (" .. tostring(s301) .. ", " .. tostring(r301 and r301.here) .. ")")

  -- LK10: one group per zone, named by the zone, whatever the header calls it
  env = F.env({ log = { [301] = "active", [976] = "active", [977] = "active" } })
  env.mapInfo = function(m) if m == 1426 then return { name = "Arctic Peaks" } end if m == 1411 then return { name = "Dusty Plains" } end end
  env.logInfo = { [301] = { header = "Arctic Peaks" } }         -- the client's name of the map; 976 has no header
  local el
  for _, s in ipairs(V.rows("m1411", env)) do if s.key == "elsewhere" then el = s end end
  local gn = {}
  for _, g in ipairs(el and el.groups or {}) do gn[#gn + 1] = g.name .. "(" .. #g.rows .. ")" end
  ok(table.concat(gn, ",") == "Old Mine(1),Snowy Peaks(2)", "LK10: a zone's quests in one group, by its Candle name ("
    .. table.concat(gn, ",") .. ")")
  -- LK11 (d): the home zone first, then the first zone of that name
  env = F.env({ log = { [977] = "active", [976] = "active" } })
  env.logInfo = { [977] = { header = "Old Mine" }, [976] = { header = "Old Mine" } }
  local g977, g976
  for _, s in ipairs(V.rows("m1411", env)) do for _, r in ipairs(s.rows) do
    if r.id == 977 then g977 = r.zone elseif r.id == 976 then g976 = r.zone end
  end end
  ok(g977 == "d718" and g976 == "d717", "LK11: a header naming two zones: the quest's home first (" .. tostring(g977)
    .. "), else the first zone of that name (" .. tostring(g976) .. ")")

  NS.DB.npc, NS.DB.quest, NS.DB.zone, NS.DB.zones = realNpc, qBase, zBase, zsBase
end

-- ---------------------------------------------------------------- part 6: the list read like a quest log (LIST2, 2026-11-19)
-- notes/own-window-plan.md 4.2b, notes/view.md 11: ready quests by where they are handed in, what is left to do of a
-- quest in progress, "You can take" by area. Each check fails without the change (the functions and fields are new).
do
  local NS = F.load(dir, FILES)
  local V, M = NS.View, NS.Model
  local function ok(cond, n) return check(cond, "LIST2: " .. n) end
  F.extend(NS.DB, {
    [980] = { name = "Cook's Stew", level = 12, ends = { npc = { 6 }, object = {} } },
    [981] = { name = "Leader's Word", level = 11 },                                        -- ender npc 1 (Camp Leader)
    [982] = { name = "Cook's Second Pot", level = 15, ends = { npc = { 6 }, object = {} } },
    [983] = { name = "Board Notice", level = 13, ends = { npc = {}, object = { 1 } } },     -- an object takes it
    [984] = { name = "Two Takers", level = 14, ends = { npc = { 4, 2 }, object = {} } },    -- Mountain Smith (off the map), Camp Scout
    [985] = { name = "Boar Work", level = 14, objectives = { { kind = "npc", id = 8, n = 6 }, { kind = "item", id = 4, n = 3 } } },
    [986] = { name = "Quiet Errand", level = 14 },                                         -- no objective at all
  })
  local zBase = NS.DB.zone
  local memo = {}
  NS.DB.zone = function(key, side)
    local z = zBase(key, side)
    if key ~= "m1411" or not z then return z end
    if not memo[z] then
      local c = {}
      for k, v in pairs(z) do c[k] = v end
      c.quests = {}
      for _, id in ipairs(z.quests) do c.quests[#c.quests + 1] = id end
      for id = 980, 986 do c.quests[#c.quests + 1] = id end
      memo[z] = c
    end
    return memo[z]
  end
  -- a sub-zone name read at an NPC later renames a hub (DB.refreshHubs; View wraps it on its first list)
  local renameHermit = false
  NS.DB.hubName = function(map, x, y) if renameHermit and map == 1411 and x > 70 then return "Hermit's Rise" end return nil end
  NS.DB.refreshHubs = function() M.resetHubs() end
  NS.Chains.reset(); M.clearCache(); M.resetHubs()
  local function ids(rows) local t = {} for _, r in ipairs(rows or {}) do t[#t + 1] = r.id end return table.concat(t, ",") end

  -- 1. ready to hand in, grouped by where
  local env = F.env({ log = { [104] = "ready", [105] = "active", [980] = "ready", [981] = "ready", [982] = "ready",
    [983] = "ready", [984] = "ready", [985] = "active", [986] = "active" } })
  local log
  for _, s in ipairs(V.rows("m1411", env)) do if s.key == "log" then log = s end end
  local segs = V.logGroups(log and log.rows)
  local shape = {}
  for _, g in ipairs(segs) do shape[#shape + 1] = (g.kind == "place" and g.name or "-") .. "(" .. ids(g.rows) .. ")" end
  ok(table.concat(shape, " ") == "Camp Cook(980,982) Camp Leader(981,104) Camp Scout(984) Notice Board(983) -(105,985,986)"
    or table.concat(shape, " ") == "Camp Cook(980,982) Camp Leader(104,981) Camp Scout(984) Notice Board(983) -(105,985,986)",
    "ready first, one segment per place by name, each by level; then in progress (" .. table.concat(shape, " ") .. ")")
  local r984
  for _, r in ipairs(log.rows) do if r.id == 984 then r984 = r end end
  ok(r984 and r984.place and r984.place.key == "n:2" and r984.place.name == "Camp Scout",
    "two who take it: under the first on the map shown (" .. tostring(r984 and r984.place and r984.place.name) .. ")")
  ok(segs[1].key == "n:6" and type(segs[1].x) == "number" and segs[4].key == "o:1",
    "a place's key is its person or object, with its spot")
  ok(r984.lv == "Level 14" and r984.line:find("turn in to Camp Scout", 1, true) ~= nil,
    "row.lv is the level alone; row.line unchanged for other readers (" .. r984.line .. ")")
  local one = V.logGroups({ r984 })
  ok(#one == 1 and one[1].kind == "place" and #one[1].rows == 1, "one quest at a place still has its segment")
  local un = V.logGroups({ { id = 1, mark = { mark = "turnin" } }, { id = 2, mark = { mark = "turnin" } } })
  ok(#un == 1 and un[1].key == V.NO_PLACE and un[1].name == V.NO_PLACE_NAME and #un[1].rows == 2,
    "no hand-in place known: one segment of its own (" .. tostring(un[1] and un[1].name) .. ")")
  ok(#V.logGroups(nil) == 0, "logGroups(nil): none")
  -- a quest the game files under another zone: listed under it, kept apart from the turn-in words (row.listed)
  local env3 = F.env({ log = { [300] = "ready" } })
  local r300
  for _, s in ipairs(V.rows("m1411", env3)) do for _, r in ipairs(s.rows) do if r.id == 300 then r300 = r end end end
  ok(r300 and r300.listed == "Snowy Peaks" and r300.place and r300.place.name == "Camp Leader",
    "a quest of another zone handed in here: row.listed = its zone (" .. tostring(r300 and r300.listed) .. ")")

  -- 2. what is left to do
  local q985 = NS.DB.quest(985, "H")
  local lines = nil
  local envT = F.env({ log = { [985] = "active" }, objectives = function(id) if id == 985 then return lines end end })
  lines = { { text = "Boar slain: 0/6", type = "monster", need = 6, have = 0 }, { text = "Boar Tusk: 1/3", type = "item", need = 3, have = 1 } }
  local t, n = V.todo(q985, envT)
  ok(t == "0 / 6 Kill Boar +1 more" and n == 2, "two left: the first with its count, \"+1 more\" (" .. tostring(t) .. ")")
  lines = { { text = "Boar slain: 6/6", type = "monster", need = 6, have = 6, finished = true }, { text = "Boar Tusk: 1/3", type = "item", need = 3, have = 1 } }
  t, n = V.todo(q985, envT)
  ok(t == "1 / 3 Boar Tusk" and n == 1, "one left: no \"more\" (" .. tostring(t) .. ")")
  lines = { { text = "Boar slain: 6/6", type = "monster", need = 6, have = 6, finished = true }, { text = "Boar Tusk: 3/3", type = "item", need = 3, have = 3, finished = true } }
  t, n = V.todo(q985, envT)
  ok(t == nil and n == 0, "all done: nil (who takes it is what is left)")
  lines = { { text = "Find the hidden cache", type = "event", finished = false } }
  t = V.todo(q985, envT)
  ok(t == "Find the hidden cache", "a game line without a count: its own words (" .. tostring(t) .. ")")
  lines = nil
  t, n = V.todo(q985, envT)
  ok(t == "Kill Boar +1 more" and n == 2, "no game lines: the data's first objective without a count (" .. tostring(t) .. ")")
  envT.itemCount = function(id) if id == 4 then return 9 end return 0 end
  t = V.todo(q985, envT)
  ok(t == "Kill Boar", "no game lines, the tusks in the bags: that one is not left (" .. tostring(t) .. ")")
  ok(V.todo(NS.DB.quest(986, "H"), envT) == nil, "no objective at all: nil")
  t = V.todo({ id = 987, objectives = { { kind = "item", id = 4, n = 3 } } }, F.env({ log = { [987] = "active" } }))
  ok(t == "Collect Boar Tusk", "no game lines, an item first: with its verb, not the item alone (" .. tostring(t) .. ")")
  ok(V.todo(nil, envT) == nil, "no quest: nil")

  -- 3. "You can take" by area
  local envA = F.env({ log = {}, level = 10 })          -- level 10: most of the camp's quests are not grey
  local take
  for _, s in ipairs(V.rows("m1411", envA)) do if s.key == "take" then take = s end end
  local hubs = M.hubs("m1411", "H")
  local hubName = {}
  for _, h in ipairs(hubs) do hubName[h.key] = h.name end
  local areas = V.areas(take.rows, "m1411", envA)
  local names, flat, bad = {}, {}, 0
  for i, a in ipairs(areas) do
    names[i] = a.name .. "(" .. #a.rows .. ")"
    for _, r in ipairs(a.rows) do
      flat[#flat + 1] = r.id
      if a.key == V.LOW_AREA then if r.mark.diff ~= "grey" then bad = bad + 1 end
      elseif a.key == V.HIGH_AREA then if V.band(r) ~= 1 then bad = bad + 1 end
      elseif a.key == V.OUT_AREA then if (r.area and hubName[r.area]) or V.band(r) ~= 0 then bad = bad + 1 end
      elseif r.area ~= a.key or V.band(r) ~= 0 then bad = bad + 1 end
    end
  end
  ok(#areas >= 3 and bad == 0, "every row under its giver's area, 5+ above under Well above your level, the grey ones "
    .. "under Low level (" .. table.concat(names, ", ") .. ")")
  -- inside each segment the rows keep the section's order (LIST3: band, then closeness to the character's level)
  local at, inOrder = {}, true
  for i, r in ipairs(take.rows) do at[r.id] = i end
  for _, a in ipairs(areas) do
    for i = 2, #a.rows do if at[a.rows[i].id] < at[a.rows[i - 1].id] then inOrder = false end end
  end
  ok(inOrder and #flat == #take.rows, "the rows keep the section's order inside each area (every row once)")
  ok(areas[#areas].key == V.LOW_AREA and areas[#areas].name == "Low level", "the grey quests last, under \"Low level\"")
  local outA, outAt, highAt
  for i, a in ipairs(areas) do
    if a.key == V.OUT_AREA then outA, outAt = a, i elseif a.key == V.HIGH_AREA then highAt = i end
  end
  ok(highAt == #areas - 1 and areas[highAt].name == "Well above your level",
    "the quests 5+ above you after every area, before Low level")
  ok(outA and outA.name == "Elsewhere in Dusty Plains" and outAt == #areas - 2 and ids(outA.rows):find("145", 1, true),
    "givers outside every hub (the note that starts 145): \"Elsewhere in Dusty Plains\", after the hubs")
  ok(areas[1].name == hubName[areas[1].key] and areas[1].key == hubs[1].key, "no position: the data's order, the hub's own name ("
    .. areas[1].name .. ")")
  -- the character at the Far Hermit's (80, 20): that area first
  local hermit
  for _, h in ipairs(hubs) do for _, g in ipairs(h.givers) do if g.key == "n:3" then hermit = h end end end
  local near = V.areas(take.rows, "m1411", envA, { x = 79, y = 21 })
  ok(hermit and near[1].key == hermit.key and near[1].dist and near[1].dist < 2 and near[#near].key == V.LOW_AREA,
    "standing by the Far Hermit: his area first, Low level still last (" .. tostring(near[1].name) .. ")")
  local near2 = V.areas(take.rows, "m1411", envA, { 79, 21 })
  ok(near2[1].key == near[1].key, "at = { x, y } as an array is read the same")
  -- review L13, the on-map case: areas go nearest first (by distance alone), and the list's first row is the NEAREST
  -- area's closest quest, which need not be the closest quest overall
  local byDist, lastD = true, -1
  for _, a in ipairs(near) do
    if a.key ~= V.OUT_AREA and a.key ~= V.HIGH_AREA and a.key ~= V.LOW_AREA then
      local d = a.dist or math.huge
      if d < lastD then byDist = false end
      lastD = d
    end
  end
  local firstOfNear
  for _, r in ipairs(take.rows) do if r.area == near[1].key and V.band(r) == 0 then firstOfNear = r break end end
  ok(byDist and firstOfNear and near[1].rows[1].id == firstOfNear.id, "L13: on the map, areas by distance; the first row is "
    .. "the nearest area's closest quest (" .. tostring(near[1].rows[1] and near[1].rows[1].id) .. ")")
  -- a hub renamed (DB.refreshHubs: a sub-zone read at an NPC): the lists stay, the area's name follows
  local resets0, sec0 = V.resets, V.rows("m1411", envA)
  renameHermit = true
  NS.DB.refreshHubs()
  local renamed = V.areas(take.rows, "m1411", envA, { x = 79, y = 21 })
  ok(renamed[1].name == "Hermit's Rise" and V.resets == resets0 and V.rows("m1411", envA) == sec0,
    "a hub named again: the lists kept, View.areas says the new name (" .. tostring(renamed[1].name) .. ")")
  -- two hubs one sub-zone names alike are one area (Undercity has two "The Apothecarium")
  NS.DB.hubName = function(map, x, y) if map == 1411 then return "The Camp" end return nil end
  NS.DB.refreshHubs()
  local one = V.areas(take.rows, "m1411", envA)
  local nm = {}
  for i, a in ipairs(one) do nm[i] = a.name end
  ok(#one == 4 and one[1].name == "The Camp"
    and #one[1].rows == #take.rows - #outA.rows - #areas[#areas].rows - #areas[#areas - 1].rows,
    "hubs of one name: one area holding all their quests (" .. table.concat(nm, ", ") .. ")")
  NS.DB.zone = zBase
end

-- ---------------------------------------------------------------- part 2: the real data
do
  local function ok(cond, n) return check(cond, "real: " .. n) end
  KoboldsCandleNS = {}
  local NS = KoboldsCandleNS
  local loaded, why = dofile(here .. "kdb.lua").load()
  ok(loaded, "the data addon loads: " .. tostring(why))
  if loaded then
    for _, f in ipairs({ "DB", "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View" }) do dofile(dir .. "/" .. f .. ".lua") end
    local DB, V = NS.DB, NS.View
    local clock = os.clock
    local PASSES = 4
    -- nothing done, empty log; trivial = 9 is a made-up grey range for the test (the game's own is read at run time)
    local ENVS = {
      H = { side = "H", race = 5, class = 2, level = 36, done = {}, log = {}, trivial = 9 },
      A = { side = "A", race = 1, class = 1, level = 36, done = {}, log = {}, trivial = 9 },
    }
    local report = {}
    for _, side in ipairs({ "H", "A" }) do
      local env = ENVS[side]
      local sec = { log = 0, take = 0, unsure = 0, notyet = 0, other = 0, elsewhere = 0 }
      local zones, errs, lost, alike, badM, cons = 0, 0, 0, 0, 0, 0
      local nM, nM2, hidden, slow, slowKey = 0, 0, 0, 0, nil
      local judgedTake, badHub = 0, 0
      -- the work of a zone COUNTED, not timed (a wall clock check fails at random on a loaded machine): the quest
      -- records read (DB.quest) by the four calls, at most PASSES passes over every quest of the data (about 2 today;
      -- a pass over the zone's list for each of its quests reads 7 or more); the wall clock is printed only
      local realQuest = DB.quest
      local reads, mostPer, mostPerKey, mostReads = 0, 0, nil, 0
      local function countingQuest(...) reads = reads + 1 return realQuest(...) end
      local nAll = #DB.questIds()
      for _, key in ipairs(DB.zones()) do
        zones = zones + 1
        local t0 = clock()
        reads = 0
        DB.quest = countingQuest
        local okR, sections, info = pcall(V.rows, key, env, { all = true })
        local okD = pcall(V.rows, key, env)
        local okM, mk = pcall(V.markers, key, env)
        local okM2, mk2 = pcall(V.markers, key, env, { merge = 2.5 })
        DB.quest = realQuest
        local ms = (clock() - t0) * 1000
        if ms > slow then slow, slowKey = ms, key end
        local per = reads / nAll
        if per > mostPer then mostPer, mostPerKey, mostReads = per, key, reads end
        if not (okR and okD and okM and okM2) then
          errs = errs + 1
          if errs <= 3 then io.stdout:write("  error in " .. key .. ": " .. tostring(not okR and sections or (not okM and mk) or mk2) .. "\n") end
        else
          local n, names = 0, {}
          for _, s in ipairs(sections) do
            sec[s.key] = sec[s.key] + #s.rows
            if s.key == "take" then
              for _, r in ipairs(s.rows) do
                local q = DB.quest(r.id, side)
                if q and ((type(q.skill) == "table" and (q.skill[1] or 0) ~= 0) or (type(q.spec) == "number" and q.spec > 0)) then
                  judgedTake = judgedTake + 1
                end
              end
            end
            for _, r in ipairs(s.rows) do
              if s.key ~= "elsewhere" and not r.away then n = n + 1 end
              local k = r.name:lower()
              if names[k] then alike = alike + 1 end
              names[k] = true
            end
          end
          hidden = hidden + info.hiddenVariants
          if n + info.hiddenVariants ~= info.total then lost = lost + 1 end
          -- every quest on the map once more is still there after merging (a quest with two givers is at both
          -- before, and once where they merged: review R12), so the distinct quests are compared
          local c1, c2 = {}, {}
          for _, m in ipairs(mk) do
            for _, id in ipairs(m.ids) do c1[id] = true end
            if not (type(m.x) == "number" and m.x >= 0 and m.x <= 100 and m.y >= 0 and m.y <= 100 and m.count >= 1) then badM = badM + 1 end
          end
          for _, m in ipairs(mk2) do for _, id in ipairs(m.ids) do c2[id] = true end end
          local same = true
          for id in pairs(c1) do if not c2[id] then same = false end end
          for id in pairs(c2) do if not c1[id] then same = false end end
          if not same then cons = cons + 1 end
          nM, nM2 = nM + #mk, nM2 + #mk2
          for _, h in ipairs(NS.Model.hubs(key, side)) do if h.x < 0 or h.y < 0 then badHub = badHub + 1 end end
        end
      end
      report[#report + 1] = string.format("%s: %d zones; rows log %d, take %d, notyet %d, other %d (all = true), elsewhere %d; "
        .. "%d hidden variants; markers %d, merged at 2.5: %d; slowest zone %s %.0f ms (rows all + default + markers x2, first time); unsure %d",
        side, zones, sec.log, sec.take, sec.notyet, sec.other, sec.elsewhere, hidden, nM, nM2, tostring(slowKey), slow, sec.unsure)
      ok(errs == 0, side .. ": View.rows and View.markers run in every zone (" .. errs .. " errors)")
      ok(lost == 0, side .. ": every quest of every zone lands in exactly one section (" .. lost .. " zones off)")
      ok(alike == 0, side .. ": no two rows of a zone read alike (" .. alike .. ")")
      ok(badM == 0, side .. ": every marker has x, y in 0..100 and a count (" .. badM .. ")")
      ok(cons == 0, side .. ": merged markers keep the quest count (" .. cons .. " zones off)")
      -- "other" was above 1,000 until ticket P2-055: the quests not in the game yet (612 on 2026-11-29, most of
      -- them rows of "other") are no longer listed; 799 and 831 are left
      ok(sec.take > 500 and sec.notyet > 500 and sec.other > 700, side .. ": the sections fill (take " .. sec.take
        .. ", notyet " .. sec.notyet .. ", other " .. sec.other .. ")")
      ok(nM > 500 and nM2 < nM and nM2 > nM / 3, side .. ": markers, and merging lowers them (" .. nM .. " -> " .. nM2 .. ")")
      io.stdout:write(("  NOTE %s: the most quest records read for a zone: %d, %.2f passes over the %d quests (%s); slowest zone %.0f ms (wall clock, information only)\n")
        :format(side, mostReads, mostPer, nAll, tostring(mostPerKey), slow))
      ok(mostReads > 0 and mostPer <= PASSES, side .. ": no zone's rows and markers read the quest records more than "
        .. PASSES .. " times over (the most " .. string.format("%.2f", mostPer) .. ", " .. tostring(mostPerKey) .. "; counted)")
      -- the env the game builds today has no skill: nothing needing a profession or a specialization is "can take"
      ok(judgedTake == 0 and sec.unsure > 30, side .. ": no profession or specialization quest under You can take with "
        .. "skill not known (" .. judgedTake .. "); might be for you " .. sec.unsure)
      ok(badHub == 0, side .. ": no hub at (-1, -1) in any zone (" .. badHub .. ")")
    end
    -- a character with quests in the log: the elsewhere section
    local envH = { side = "H", race = 5, class = 2, level = 36, done = {}, log = {}, trivial = 9 }
    local z1 = DB.zone("m1458", "H")      -- any zone: two quests of another zone are put in the log
    local ids = DB.questIds()
    local inZ = {}
    for _, l in ipairs({ z1 and z1.quests or {}, z1 and z1.startsHere or {} }) do for _, id in ipairs(l) do inZ[id] = true end end
    local put = 0
    for _, id in ipairs(ids) do
      if not inZ[id] and put < 2 then envH.log[id] = put == 0 and "ready" or "active"; put = put + 1 end
    end
    local secs = V.rows("m1458", envH)
    local el
    for _, s in ipairs(secs) do if s.key == "elsewhere" then el = s end end
    ok(el and #el.rows == 2, "log quests of other zones are listed under elsewhere")
    local gs = el and el.groups or {}
    local grouped, named = 0, true
    for _, gr in ipairs(gs) do
      grouped = grouped + #gr.rows
      if type(gr.name) ~= "string" or gr.name == "" then named = false end
      if gr.rows[2] and gr.rows[2].mark.mark == "turnin" and gr.rows[1].mark.mark ~= "turnin" then named = false end
    end
    ok(grouped == 2 and named, "real data: every elsewhere row in a named zone group, ready first (" .. #gs .. " groups)")

    -- LG1, fuzz: five characters, each with 25 log quests (race and class variants of the zones it sees among them)
    -- and about a third of the data done; every quest in the log has exactly one row, under "In your log" or
    -- "In your log, elsewhere", in every zone looked at (the homes of its log quests and 12 others)
    local M = NS.Model
    math.randomseed(20261119)
    local CHARS = {
      { side = "H", race = 2, class = 8, level = 26 }, { side = "H", race = 5, class = 2, level = 36 },
      { side = "H", race = 8, class = 7, level = 45 }, { side = "A", race = 1, class = 1, level = 36 },
      { side = "A", race = 4, class = 11, level = 20 },
    }
    local allZones = DB.zones()
    local badHeld, checkedZones, heldRows, variantsHeld = 0, 0, 0, 0
    local t0 = clock()
    for _, ch in ipairs(CHARS) do
      local env = { side = ch.side, race = ch.race, class = ch.class, level = ch.level, done = {}, log = {}, trivial = 9 }
      local pool, variants = {}, {}
      for _, id in ipairs(ids) do
        local q = DB.quest(id, ch.side)
        if q and not (q.side and q.side ~= ch.side) then
          pool[#pool + 1] = id
          if M.raceClassNever(q, env) and #M.sameName(id, env) > 1 then variants[#variants + 1] = id end
        end
      end
      for _, id in ipairs(pool) do if math.random() < 0.3 then env.done[id] = true end end
      local zs, zset = {}, {}
      local function addZone(k) if k and not zset[k] and DB.zone(k, ch.side) then zset[k] = true; zs[#zs + 1] = k end end
      local n = 0
      while n < 25 do
        local id = (n < 6 and #variants > 0) and variants[math.random(#variants)] or pool[math.random(#pool)]
        if env.log[id] == nil then
          env.log[id] = math.random() < 0.3 and "ready" or "active"
          env.done[id] = nil
          n = n + 1
          addZone(DB.quest(id, ch.side).home)
        end
      end
      for _, id in ipairs(variants) do if env.log[id] then variantsHeld = variantsHeld + 1 end end
      for _ = 1, 12 do addZone(allZones[math.random(#allZones)]) end
      for _, key in ipairs(zs) do
        checkedZones = checkedZones + 1
        local count = {}
        for _, s in ipairs(V.rows(key, env, { all = true })) do
          for _, r in ipairs(s.rows) do
            if env.log[r.id] ~= nil then
              count[r.id] = (count[r.id] or 0) + 1
              heldRows = heldRows + 1
              if s.key ~= "log" and s.key ~= "elsewhere" then badHeld = badHeld + 1 end
            end
          end
        end
        for id in pairs(env.log) do if count[id] ~= 1 then badHeld = badHeld + 1 end end
      end
    end
    ok(badHeld == 0 and variantsHeld >= 10, string.format("LG1 fuzz: every log quest once, in a log section, in %d zones "
      .. "of five characters (%d held rows, %d held race / class variants, %d off; %.0f ms)", checkedZones, heldRows,
      variantsHeld, badHeld, (clock() - t0) * 1000))

    -- LG3: every quest whose objectives hold a name inside another name (whole words): the game's lines given in the
    -- reverse order, each named as the game writes it, are paired with their own objective
    local KIND_TYPE = { kill = "monster", collect = "item", useobject = "object", explore = "event", escort = "event",
      standing = "reputation", cast = "spell" }
    local function rawOf(o)
      local lab = M.OBJ_LABEL[o.kind]
      if o.kind ~= "collect" and lab and o.name:sub(1, #lab + 1) == lab .. " " then return o.name:sub(#lab + 2) end
      return o.name
    end
    local function word(text, name)
      local s = 1
      while true do
        local a, b = text:find(name, s, true)
        if not a then return false end
        if not text:sub(a - 1, a - 1):find("%w") and not text:sub(b + 1, b + 1):find("%w") then return true end
        s = a + 1
      end
    end
    local pairsN, quests, wrong = 0, 0, 0
    local envO = { side = "H", race = 5, class = 2, level = 36, done = {}, log = {}, trivial = 9 }
    for _, id in ipairs(ids) do
      local q = DB.quest(id, "H")
      if q and #q.objectives >= 2 then
        local data = V.objectives(q, { side = "H" })
        local raws, dupName, here = {}, false, 0
        for j, o in ipairs(data) do
          raws[j] = rawOf(o):lower()
          for k = 1, j - 1 do if raws[k] == raws[j] then dupName = true end end
        end
        for j = 1, #raws do for k = 1, #raws do
          if j ~= k and word(raws[k], raws[j]) then here = here + 1 end
        end end
        if here > 0 and not dupName then
          quests, pairsN = quests + 1, pairsN + here
          local game = {}
          for j = #data, 1, -1 do
            local o = data[j]
            local raw = rawOf(o)
            game[#game + 1] = { text = (o.kind == "kill" and (raw .. " slain: 0/") or (raw .. ": 0/")) .. tostring(o.need or 1),
              type = KIND_TYPE[o.kind], need = o.need or 1, have = 0, want = j }
          end
          envO.log = { [id] = "active" }
          envO.objectives = function() return game end
          local got = V.objectives(q, envO)
          for i, g in ipairs(game) do
            local d = data[g.want]
            if not (got[i] and got[i].id == d.id and got[i].item == d.item and got[i].kind == d.kind) then wrong = wrong + 1 end
          end
        end
      end
    end
    ok(wrong == 0 and pairsN >= 100, string.format("LG3: %d name-in-name pairs in %d quests of the real data, lines "
      .. "reversed: %d mispaired", pairsN, quests, wrong))
    for _, line in ipairs(report) do io.stdout:write("  " .. line .. "\n") end
  end
end

-- ---------------------------------------------------------------- part 7: "You can take" by closeness (LIST3, wave C)
-- Review U7: a level 36 character's Undercity list opened with eight level 60 quests (hubs were ordered by place, not
-- by the player). The order is now (notes/view.md 12): for you (not grey, not 5+ above), by closeness of level, cut
-- by area; then "Well above your level"; then "Low level" (folded in the panel).
do
  local function ok(cond, n) return check(cond, "LIST3: " .. n) end
  KoboldsCandleNS = {}
  local NS = KoboldsCandleNS
  local loaded = dofile(here .. "kdb.lua").load()
  if loaded then
    for _, f in ipairs({ "DB", "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View" }) do dofile(dir .. "/" .. f .. ".lua") end
    local V = NS.View
    local env = { side = "H", race = 5, class = 2, level = 36, done = {}, log = {}, trivial = 9 }
    local take
    for _, s in ipairs(V.rows("m1458", env)) do if s.key == "take" then take = s end end
    ok(take and #take.rows >= 30, "Undercity has quests to take at 36 (" .. tostring(take and #take.rows) .. ")")
    local r1 = take.rows[1]
    ok(r1 and V.band(r1) == 0 and math.abs(r1.level - 36) <= 2, "the first quest to take is near level 36, not 60 ("
      .. tostring(r1 and r1.name) .. ", level " .. tostring(r1 and r1.level) .. ")")
    local sixties, before, bandOk, closeOk, lastB, lastC = 0, 0, true, true, -1, -1
    local firstHigh
    for i, r in ipairs(take.rows) do
      local b, c = V.band(r), V.closeness(r, env)
      if b < lastB then bandOk = false end
      if b == lastB and b == 0 and c < lastC then closeOk = false end
      if b ~= lastB then lastC = -1 end
      lastB, lastC = b, c
      if r.level == 60 then sixties = sixties + 1 end
      if b == 1 and not firstHigh then firstHigh = i end
      if b == 0 then before = i end
    end
    ok(sixties >= 8, "the level 60 quests are still listed (" .. sixties .. ")")
    ok(bandOk and firstHigh and before < firstHigh, "every quest for you before the first quest 5+ above (last for you at "
      .. tostring(before) .. ", first above at " .. tostring(firstHigh) .. ")")
    ok(closeOk, "for you: by closeness to level 36, nearest first")
    -- by area, no position: the area with the closest quest first; with the character in the Magic Quarter: nearest
    local areas = V.areas(take.rows, "m1458", env)
    local names = {}
    for i, a in ipairs(areas) do names[i] = a.name .. "(" .. #a.rows .. ")" end
    local nAreas = #areas
    ok(areas[nAreas].key == V.LOW_AREA and areas[nAreas - 1].key == V.HIGH_AREA, "Well above your level, then Low level, last ("
      .. table.concat(names, ", ") .. ")")
    ok(areas[1].rows[1] == r1, "no position: the area holding the closest quest first (" .. areas[1].name .. ")")
    local high, lvOk = areas[nAreas - 1], true
    for i = 2, #high.rows do if (high.rows[i].level or 0) < (high.rows[i - 1].level or 0) then lvOk = false end end
    ok(lvOk and high.rows[1].level < 60 and high.rows[#high.rows].level == 60, "well above: lowest level first, the 60s last ("
      .. tostring(high.rows[1].name) .. ")")
    local near = V.areas(take.rows, "m1458", env, { x = 66, y = 38 })
    local dOk = true
    for i = 2, #near do
      local a, b = near[i - 1], near[i]
      if a.dist and b.dist and b.dist < a.dist then dOk = false end
    end
    ok(dOk and near[1].dist and near[#near].key == V.LOW_AREA, "standing in the Magic Quarter: the nearest area first ("
      .. near[1].name .. ")")
    local inNear = 0
    for _, a in ipairs(near) do if a.key ~= V.HIGH_AREA and a.key ~= V.LOW_AREA then for _, r in ipairs(a.rows) do if V.band(r) ~= 0 then inNear = inNear + 1 end end end end
    ok(inNear == 0, "no quest 5+ above you or grey inside an area")
    -- XP and its estimate on the row
    local steal
    for _, r in ipairs(take.rows) do if r.id == 1164 then steal = r end end
    ok(steal and steal.xp == 2800 and steal.xpEst == nil, "a row's XP at your level (To Steal From Thieves: " .. tostring(steal and steal.xp) .. ")")
    -- the search matches through LANG's NS.Names when it is there (a stand-in: a client name for one quest)
    local function found(text)
      for _, s in ipairs(V.rows("m1458", env, { find = text })) do for _, r in ipairs(s.rows) do if r.id == 1164 then return true end end end
      return false
    end
    ok(not found("voleurs"), "without NS.Names: the data's name only")
    local folds = 0
    NS.Names = {
      fold = function(t) return (t:lower()) end,
      folded = function(kind, id) folds = folds + 1 if kind == "quest" and id == 1164 then return "voler les voleurs", "to steal from thieves" end return nil end,
      matchFolded = function(n, f) return f:find(n, 1, true) end,
    }
    -- (a new text: View keeps the last search's answer)
    ok(found("les voleurs") and found("from thieves"), "with NS.Names: the client's name matches, the data's too")
    local f0 = folds
    found("vol")
    ok(folds == f0, "a quest's folded names are asked once, not per keystroke")
    NS.Names = nil
    -- band and closeness on made rows
    ok(V.band({ mark = { diff = "grey" } }) == 2 and V.band({ mark = { diff = "orange", hard = true } }) == 1
      and V.band({ mark = { diff = "blue" } }) == 0 and V.band({}) == 0, "View.band: grey 2, 5+ above 1, the rest 0")
    ok(V.closeness({ level = 40 }, env) == 4 and V.closeness({ level = 30 }, env) == 6 and V.closeness({ level = -1 }, env) == 0
      and V.closeness({ level = 40 }, {}) == 40 and V.closeness({}, env) == 999,
      "View.closeness: levels away; a scaling quest 0; no character level = the level; unknown last")
  end
end

-- ---------------------------------------------------------------- P2-045: green and grey at level 44
-- The owner, 2026-11-22, level 44: a level 37 quest in his log (Coolant Heads Prevail) was grey in Candle and green in
-- the game's quest log. The row's colour (its name), a held quest's colour and the "Low level" group all follow the
-- same line, the level rule, whatever the game's per-quest "trivial" call says.
do
  local NS = F.load(dir, FILES)
  local V = NS.View
  F.extend(NS.DB, {
    [935] = { name = "Thirty Five", level = 35, minLevel = 30 },
    [936] = { name = "Thirty Six", level = 36, minLevel = 30 },
    [937] = { name = "Coolant Heads Prevail", level = 37, minLevel = 35 },
    [947] = { name = "Forty Seven", level = 47, minLevel = 40 },
  })
  local liar = function() return true end          -- a game that calls every quest "trivial"
  local env44 = F.env({ level = 44, trivial = 8, isTrivial = liar, log = { [937] = "active", [936] = "ready" } })
  local function q(id) return NS.DB.quest(id, "H") end
  local held = V.mark(q(937), env44)
  check(held.mark == "progress" and held.section == "log", "level 44: the level 37 quest is in the log, not finished")
  check(held.colour == "green" and held.diff == "green", "level 44: its colour (the name's) is green (" .. tostring(held.colour) .. ")")
  local ready = V.mark(q(936), env44)
  check(ready.mark == "turnin" and ready.colour == "green", "level 44: a ready level 36 quest is green (" .. tostring(ready.colour) .. ")")
  local low = V.mark(q(935), env44)
  check(low.mark == "take" and low.colour == "grey", "level 44: a level 35 quest to take is grey (" .. tostring(low.colour) .. ")")
  check(V.band({ mark = low }) == 2, "level 44: level 35 goes to the Low level group")
  local envT = F.env({ level = 44, trivial = 8, isTrivial = liar })
  local take37, take36 = V.mark(q(937), envT), V.mark(q(936), envT)
  check(take37.mark == "take" and take37.colour == "green" and V.band({ mark = take37 }) == 0,
    "level 44: a level 37 quest to take is green and not in the Low level group")
  check(take36.colour == "green" and V.band({ mark = take36 }) == 0, "level 44: level 36 too (the line is below 36)")
  check(V.mark(q(947), envT).colour == "orange", "level 44: level 47 is orange")
end

io.stdout:write(string.format("view_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
