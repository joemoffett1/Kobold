-- M6: chains and goals. Named chains (DataChains), a chain's checklist with an "any of" step and the forward view,
-- warnings (exclusive, breadcrumb), goals that cannot be reached (wrong faction, a lost step), Goals add / remove /
-- reload / cap / another character read-only, the Goals page's rows in each view and its checklist pane, /candle
-- copy / goal / goals, every optional module missing, and once on the REAL data (every named chain resolves for both
-- sides, Chains.list over every zone, a deep chain's goal, baked groups equal to the live index).
--   luajit tests/lua/goals_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")
local client = dofile(here .. "client.lua")

local out = io.stdout
local function say(s) out:write(s, string.char(10)) end
local n, fails = 0, 0
local function ok(cond, name)
  n = n + 1
  if not cond then fails = fails + 1; say("FAIL: " .. tostring(name)) end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function has(lines, text)
  for _, l in ipairs(lines) do if plain(l):find(text, 1, true) then return true end end
  return false
end

-- extra quests for this test only (F.extend keeps the shared fixture as it is)
local ALLY = { [1] = true, [3] = true, [4] = true, [7] = true, [9] = true }
local EXTRA = {
  [600] = { name = "Fork Root", level = 12 },
  [601] = { name = "Fork Left", level = 13, preAll = { 600 } },
  [602] = { name = "Fork Right", level = 13, preAll = { 600 } },
  [603] = { name = "Fork Meet", level = 14, preAny = { 601, 602 } },
  [604] = { name = "Fork Finale", level = 15, preAll = { 603 }, exclusive = { 606 }, breadcrumbs = { 605 } },
  [605] = { name = "Fork Herald", level = 12, breadcrumbFor = 604 },
  [606] = { name = "Fork Rival", level = 15, preAll = { 603 }, exclusive = { 604 } },
  [610] = { name = "Ally Road One", side = "A", races = ALLY, home = "m1426" },
  [611] = { name = "Ally Road Two", side = "A", races = ALLY, home = "m1426", preAll = { 610 } },
  [612] = { name = "Ally Road Three", side = "A", races = ALLY, home = "m1426", preAll = { 611 } },
  [620] = { name = "Short Pair One" },
  [621] = { name = "Short Pair Two", preAll = { 620 } },
  [630] = { name = "Snow Walk One", home = "m1426" },
  [631] = { name = "Snow Walk Two", home = "m1426", preAll = { 630 } },
  [632] = { name = "Snow Walk Three", home = "m1426", preAll = { 631 } },
}
local DATACHAINS = {
  v = 1,
  named = {
    { key = "fork", name = "The Fork Road", kind = "story", estimate = true, series = false, A = { 604 }, H = { 604 } },
    { key = "ally", name = "Alliance Road", kind = "class", estimate = true, series = false, A = { 612 }, H = {} },
    { key = "pair", name = "Series Pair", kind = "story", estimate = false, series = true, A = { 621 }, H = { 621 } },
  },
}

local LJ_FILES = { "Rules", "Xp", "Labels", "Chains", "Model" }
local function logic(withChains)
  local NS = F.load(F.dir(), LJ_FILES)
  F.extend(NS.DB, EXTRA)
  if withChains ~= false then NS.DataChains = DATACHAINS end
  NS.Chains.reset()
  return NS
end

-- =============================================================================================== 1. the logic
do
  local NS = logic()
  local C = NS.Chains
  local env = F.env({ done = {}, log = {}, mark = {} })

  -- named chains and ~
  local c = C.of(600, "H")
  eq(c and c.name, "The Fork Road", "a named chain resolves from DataChains")
  ok(c and c.estimate == true, "a hand-given name is an estimate (~)")
  eq(c and c.nameKey, "fork", "the name's key")
  local p = C.of(620, "H")
  eq(p and p.name, "Series Pair", "a series-backed name")
  ok(p and p.estimate == false, "a series-backed name is not ~")
  eq(C.of(630, "H").name, "Snow Walk Three", "an unnamed chain: its deepest quest")
  ok(C.of(630, "H").estimate == false, "an unnamed chain is not ~")
  eq(C.rootOf("n:fork", "H"), 600, "a named key resolves to its group")
  eq(C.rootOf("fork", "H"), 600, "a bare named key too")
  eq(C.rootOf("n:ally", "H"), nil, "a name without an anchor on this side does not resolve")
  eq(C.rootOf("n:ally", "A"), 610, "... and does on the other")
  eq(C.find("the fork road", "H"), "n:fork", "find a named chain by name")
  eq(C.find("Fork", "H"), "n:fork", "find by part of the name")
  eq(C.find("nothing like it", "H"), nil, "find: nothing")
  local named = C.named("H")
  eq(#named, 2, "named chains with an anchor on the Horde side")
  eq(named[1].key, "fork", "named in DataChains order")

  -- the checklist: order, an "any of" step, the forward view
  local st = C.steps("n:fork", env)
  ok(st ~= nil, "steps of a named chain")
  eq(#st, 6, "6 steps (two alternatives are one step)")
  local order = {}
  for _, s in ipairs(st) do order[#order + 1] = s.any and ("any:" .. s.id) or tostring(s.id) end
  eq(table.concat(order, ","), "600,605,any:601,603,604,606", "steps in order: depth, then id")
  eq(#st[3].any, 2, "the any-of step lists both alternatives")
  eq(st[3].state, "locked", "any-of step state: its best alternative's")
  eq(table.concat(st[1].opens, ","), "601,602", "forward view: finishing the root opens both branches")
  eq(table.concat(st[3].opens, ","), "603", "forward view of the any-of step")
  eq(table.concat(st[4].opens, ","), "604,606", "forward view: the choice")
  eq(#st[6].opens, 0, "the last step opens nothing")
  eq(st.n, 6, "n")
  eq(st.done, 0, "done")
  eq(st.next.id, 600, "next: the first step that can be taken")
  eq(st.name, "The Fork Road", "steps carry the chain's name")
  ok(st.estimate, "and its ~")
  eq(st.zone, "m1411", "listed under the zone most of its quests share")
  local st2 = C.steps("n:fork", F.env({ done = { [600] = true, [602] = true }, log = {}, mark = {} }))
  eq(st2[3].any[1].id, 602, "a done alternative goes first")
  eq(st2[3].state, "done", "an any-of step with a done alternative is done")
  eq(st2.done, 2, "two steps done")
  eq(st2.next.id, 605, "next: the breadcrumb, which comes first")
  ok(st2.started, "started")
  -- a pair needed elsewhere is not collapsed: 201 is needed by 202 in the shared fixture
  local s203 = C.steps(203, env)
  local anyStep = false
  for _, s in ipairs(s203) do if s.any then anyStep = true end end
  ok(not anyStep, "alternatives that another quest needs on its own stay single steps")
  eq(C.steps("c999999", env), nil, "an unknown chain key gives nil")
  eq(C.steps(140, env), nil, "a quest in no chain gives nil")

  -- warnings
  local w = C.warnings(604, env)
  local kinds = {}
  for _, x in ipairs(w) do kinds[x.kind] = x end
  ok(kinds.exclusive and kinds.exclusive.text == "Taking this locks out Fork Rival", "exclusive warning text")
  eq(kinds.exclusive and kinds.exclusive.level, "warn", "exclusive is a warning")
  eq(kinds.exclusive and kinds.exclusive.quest, 606, "exclusive names the rival")
  ok(kinds.breadcrumb and kinds.breadcrumb.text == "Do Fork Herald first or lose it", "breadcrumb warning text")
  eq(kinds.breadcrumb and kinds.breadcrumb.quest, 605, "breadcrumb names the breadcrumb")
  local wb = C.warnings(605, env)
  ok(wb[1] and wb[1].kind == "leadsTo" and wb[1].level == "info", "a breadcrumb itself: an info line")
  eq(wb[1] and wb[1].text, "Leads to Fork Finale: lost once you take Fork Finale", "leads-to text")
  eq(#C.warnings(604, F.env({ done = { [604] = true }, log = {}, mark = {} })), 0, "a done quest has no warnings")
  local w2 = C.warnings(604, F.env({ done = { [605] = true }, log = {}, mark = {} }))
  local bc = 0
  for _, x in ipairs(w2) do if x.kind == "breadcrumb" then bc = bc + 1 end end
  eq(bc, 0, "breadcrumb done: no breadcrumb warning")
  local w3 = C.warnings(604, F.env({ done = {}, log = { [606] = "active" }, mark = {} }))
  local ex = 0
  for _, x in ipairs(w3) do if x.kind == "exclusive" then ex = ex + 1 end end
  eq(ex, 0, "a rival in the log: no 'locks out' (the quest is locked already)")
  eq(#C.warnings(999999, env), 0, "no quest: no warnings")
  local pl = C.paneLines(604, env)
  ok(has({ pl[1].text, pl[2].text }, "Taking this locks out Fork Rival"), "pane lines carry the warnings")
  eq(pl[#pl].text, "Part of The Fork Road ~ (4 of 4)", "pane line: part of the chain (n of m) with ~")
  eq(#C.paneLines(140, env), 0, "a lone quest with no warning: no pane lines")

  -- goals that cannot be reached
  local gn = C.goal(610, env)
  ok(not gn.reachable, "goal of the other faction: unreachable")
  ok(gn.why and gn.why:find("Cannot be taken", 1, true), "why: cannot be taken (" .. tostring(gn.why) .. ")")
  local gl = C.goal(604, F.env({ done = { [606] = true }, log = {}, mark = {} }))
  ok(not gl.reachable, "goal behind a lost step: unreachable")
  ok(gl.why and gl.why:find("Locked out: Fork Finale", 1, true), "why names the lost step (" .. tostring(gl.why) .. ")")
  local g = C.goal(604, env)
  ok(g.reachable, "goal reachable")
  eq(g.next.id, 600, "goal's next step")
  for _, x in ipairs(g.warnings) do ok(x.level == "warn" or x.level == "info", "goal warnings carry a level") end

  -- the list: named first, by zone, filters, slices
  local fresh = F.env({ done = {}, log = {}, mark = {} })
  local list0, pending0 = C.list(nil, fresh)
  ok(pending0 == true, "nothing judged yet: pending")
  eq(#list0, 0, "nothing listed before a slice")
  local judged, total = C.listProgress(fresh)
  eq(judged, 0, "progress starts at 0")
  ok(total >= 4, "groups to judge (" .. total .. ")")
  local nextAt = C.listSlice(fresh, 1, 2)
  eq(nextAt, 3, "a slice of 2 stops at 3")
  local part = C.list(nil, fresh)
  ok(#part >= 1 and part[1].name == "The Fork Road", "after one slice the named chain is listed first")
  local slices = 1
  while C.listSlice(fresh, nil, 2) do slices = slices + 1 end
  local list, pending = C.list(nil, fresh)
  ok(pending == false, "all judged: not pending")
  eq(list[1].name, "The Fork Road", "named chain first")
  ok(list[1].estimate, "with its ~")
  local names = {}
  for _, e in ipairs(list) do names[e.name] = e end
  ok(names["Series Pair"] ~= nil, "a named chain of 2 is listed")
  ok(names["Alliance Road"] == nil, "the other faction's chain is not listed")
  ok(names["Snow Walk Three"] ~= nil, "an unnamed chain of 3 is listed")
  ok(names["Short Pair Two"] == nil, "an unnamed pair is not listed (Series Pair is that group, named)")
  eq(names["Snow Walk Three"].zone, "m1426", "the chain's zone")
  eq(names["Snow Walk Three"].zoneName, "Snowy Peaks", "zone name from the map info")
  eq(names["The Fork Road"].done .. "/" .. names["The Fork Road"].n, "0/6", "progress done / n")
  local lastNamed, firstRest = 0, nil
  for i, e in ipairs(list) do if e.named then lastNamed = i elseif not firstRest then firstRest = i end end
  ok(firstRest == nil or lastNamed < firstRest, "every named chain before the others")
  for i = (firstRest or 1) + 1, #list do
    ok(list[i - 1].named or list[i - 1].zoneName <= list[i].zoneName, "unnamed chains by zone name")
  end
  local snow = C.list("m1426", fresh)
  eq(#snow, 1, "zone filter: one chain under Snowy Peaks")
  eq(snow[1].name, "Snow Walk Three", "zone filter: the right one")
  local aenv = F.env({ side = "A", race = F.RACE.human, done = {}, log = {}, mark = {} })
  local alist = C.list(nil, aenv, { sync = true })
  local anames = {}
  for _, e in ipairs(alist) do anames[e.name] = true end
  ok(anames["Alliance Road"], "the Alliance list has the Alliance chain")
  local zones = C.zones(fresh)
  ok(#zones >= 2, "zones with chains (" .. #zones .. ")")
  -- the cache follows NS.envVersion
  local ver = 1
  NS.envVersion = function() return ver end
  local l1 = C.list(nil, fresh, { sync = true })
  fresh.done[600] = true
  eq(C.list(nil, fresh)[1].done, l1[1].done, "cached while the version stands")
  ver = 2
  local l2 = C.list(nil, fresh, { sync = true })
  eq(l2[1].done, 1, "judged again when the version moves")
  NS.envVersion = nil

  -- copy text
  local lines = C.text("n:fork", env)
  eq(lines[1], "The Fork Road ~", "text: name with ~")
  ok(lines[2]:find("Dusty Plains - 0 / 6 done - next: Fork Root", 1, true), "text: zone, progress, next (" .. lines[2] .. ")")
  ok(has(lines, "3. [ ] One of: Fork Left or Fork Right (Locked)"), "text: the any-of step")
  ok(has(lines, "opens: Fork Finale, Fork Rival"), "text: the forward view")
  ok(has(lines, "! Fork Finale: Taking this locks out Fork Rival"), "text: warnings")
  ok(has(lines, "original-game knowledge"), "text: says what ~ means")
  for _, l in ipairs(lines) do ok(not l:find("|c", 1, true), "text has no colour codes") end
  local lt = C.text(140, env)
  ok(lt[1]:find("not part of a chain", 1, true), "text of a lone quest")
  ok(C.text(999999, env)[1]:find("Not a chain or quest", 1, true), "text of nothing")

  -- without DataChains: no names, nothing breaks
  local NS2 = logic(false)
  eq(NS2.Chains.of(600, "H").name, "Fork Finale", "no DataChains: the deepest quest names the chain")
  ok(NS2.Chains.of(600, "H").estimate == false, "no DataChains: no ~")
  eq(#NS2.Chains.named("H"), 0, "no DataChains: no named chains")
  ok(#NS2.Chains.list(nil, F.env({ done = {}, log = {} }), { sync = true }) >= 2, "no DataChains: chains still listed")
  -- baked groups whose stamp does not match are not used
  NS2.DataChains = { v = 1, stamp = { built = "1999-01-01" }, groups = { A = "m1|1:1,2:2", H = "m1|1:1,2:2" }, named = {} }
  NS2.Chains.reset()
  ok(not NS2.Chains.bakedValid(), "a stamp from another build is not trusted")
  eq(NS2.Chains.of(600, "H").count, 4, "the live index is used instead")
end

-- =============================================================================================== 2. with the client: Goals and chat (the Goals page went with the old window, 2026-11-18)
local function boot(opts)
  opts = opts or {}
  client.install()
  local files = { "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Goals.lua", "Chat.lua" }
  if opts.noGoals then table.remove(files, 7) end
  client.load(dir, files)
  local NS = KoboldsCandleNS
  NS.DB = F.extend(F.makeDB(), EXTRA)
  if opts.chains ~= false then NS.DataChains = DATACHAINS end
  NS.Chains.reset()
  local env = F.env({ done = {}, log = {}, mark = {} })
  NS.env = function(key) if key then return opts.other end return env end
  client.login()
  return NS, env
end

do
  local NS, env = boot()
  local G = NS.Goals
  local me = NS.charKey()
  ok(type(me) == "string", "the stand-in character has a key (" .. tostring(me) .. ")")
  local changes = 0
  G.onChange(function() changes = changes + 1 end)
  eq(#G.list(), 0, "no goals at first")
  ok(G.add(604), "add a goal")
  ok(G.has(604), "has it")
  eq(changes, 1, "onChange after add")
  local okA, whyA = G.add(604)
  ok(not okA and whyA == "already a goal", "adding twice says so")
  local okB, whyB = G.add(999999)
  ok(not okB and tostring(whyB):find("not in the data", 1, true), "a quest not in the data is refused")
  ok(not G.add("x"), "not an id")
  ok(G.add(250), "add a second goal")
  eq(table.concat(G.list(), ","), "604,250", "kept in the order pinned")
  eq(KoboldsCandleDB.goals[me][1], 604, "saved as KoboldsCandleDB.goals[charKey]")
  ok(G.remove(250), "remove")
  ok(not G.has(250), "removed")
  local okR, whyR = G.remove(250)
  ok(not okR and whyR == "not a goal", "removing a non-goal says so")
  eq(changes, 3, "onChange after remove")
  -- summary
  local s = G.summary(604, env)
  eq(s.done .. "/" .. s.total, "0/4", "summary counts (3 steps + the goal; the breadcrumb is not needed)")
  eq(s.next.id, 600, "summary next step")
  eq(s.left, 4, "steps left")
  eq(s.locks[1], "Fork Rival", "summary: what the path locks out")
  ok(s.reachable, "summary reachable")
  local s250 = G.summary(250, env)
  ok(not s250.reachable and s250.why:find("Cannot be taken", 1, true), "summary of an unreachable goal says why")
  -- reload keeps them
  client.reload()
  client.load(dir, { "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Goals.lua" })
  NS = KoboldsCandleNS
  NS.DB = F.extend(F.makeDB(), EXTRA)
  client.login()
  G = NS.Goals
  eq(table.concat(G.list(), ","), "604", "goals survive a reload")
  -- the cap
  local ids = NS.DB.questIds()
  local added = 1
  for _, id in ipairs(ids) do
    if added >= G.MAX then break end
    if G.add(id) then added = added + 1 end
  end
  eq(#G.list(), G.MAX, "filled to the cap (" .. G.MAX .. ")")
  local okC, whyC = G.add(632)
  ok(not okC and tostring(whyC):find(tostring(G.MAX), 1, true), "over the cap: refused and the cap named (" .. tostring(whyC) .. ")")
  -- a damaged saved list is made sound
  KoboldsCandleDB.goals[me] = { 604, "x", -3, 604, 2.5, 600, {} }
  eq(table.concat(G.list(), ","), "604,600", "bad entries and repeats dropped")
  eq(#KoboldsCandleDB.goals[me], 2, "and written back cleaned")
  KoboldsCandleDB.goals[me] = "nonsense"
  eq(#G.list(), 0, "a list that is not a table reads as none")
  -- another character: shown, not changed
  KoboldsCandleDB.goals["Other-Realm"] = { 202, 240 }
  KoboldsCandleDB.goals[me] = { 604 }
  eq(table.concat(G.list("Other-Realm"), ","), "202,240", "another character's goals are read")
  ok(G.has(240, "Other-Realm"), "has() for another character")
  ok(not G.canEdit("Other-Realm"), "another character's goals cannot be edited")
  ok(G.canEdit(nil) and G.canEdit(me), "the character playing can")
  G.remove(240)
  eq(#G.list("Other-Realm"), 2, "remove() never touches another character's list")
  -- no character yet
  local key = NS.charKey
  NS.charKey = function() return nil end
  local okN, whyN = G.add(600)
  ok(not okN and tostring(whyN):find("not been read", 1, true), "no character: refused")
  NS.charKey = key
end

-- chat: /candle goal, goals, goal remove, copy
do
  local NS = boot()
  client.chat = {}
  client.slash("goals")
  ok(client.said("No goals yet"), "/candle goals with none")
  client.slash("goal Fork Finale")
  ok(client.said("Goal set:"), "/candle goal <name> sets it")
  ok(client.said("Taking Fork Finale locks out Fork Rival"), "and prints its warnings")
  ok(NS.Goals.has(604), "the goal is saved")
  client.slash("goal 250")
  client.chat = {}
  client.slash("goals")
  ok(client.said("Your goals (2 of at most 50)"), "/candle goals lists them with the cap")
  ok(client.said("cannot be reached"), "an unreachable goal says so")
  client.slash("goal remove fork finale")
  ok(not NS.Goals.has(604), "/candle goal remove <name>")
  ok(client.said("Goal removed: Fork Finale"), "and says so")
  client.slash("goal remove 250")
  ok(not NS.Goals.has(250), "/candle goal remove <id>")
  client.chat = {}
  client.slash("goal 999999")
  ok(client.said("No quest matches"), "an unknown quest")
  client.chat = {}
  client.slash("copy the fork road")
  local cf = NS.Chat.copyFrame()
  ok(cf and cf.shown, "/candle copy <chain name> opens the copy window")
  ok(cf and cf.edit.text:find("1. [ ] Fork Root (Can take)", 1, true), "with the chain's steps")
  ok(client.said("Press Ctrl+C"), "and says how to copy")
  client.slash("copy 631")
  ok(cf.edit.text:find("Snow Walk Three", 1, true), "/candle copy <quest id>: its chain")
  client.slash("copy Old Grey")
  ok(cf.edit.text:find("not part of a chain", 1, true), "/candle copy of a lone quest")
  client.chat = {}
  client.slash("copy zzzz")
  ok(client.said("No chain or quest matches"), "/candle copy of nothing")
  client.slash("copy")
  ok(client.said("Give a chain's name"), "/candle copy without a word")
end

-- =============================================================================================== 2b. the player's own marks (SHEET, wave C)
-- Model.setMark / clearMark / markOf / onMarkChange: KoboldsCandleDB.chars[key].mark through Core's typed readers,
-- a new env (NS.Game.changed) and the signal after each change; Rules then reads the mark as before.
do
  local NS, env = boot()
  local M = NS.Model
  local me = NS.charKey()
  local bumps, heard = 0, {}
  NS.Game = { changed = function() bumps = bumps + 1 end }
  M.onMarkChange(function(id, value, key) heard[#heard + 1] = tostring(id) .. "=" .. tostring(value) .. "@" .. tostring(key) end)
  ok(M.setMark(600, "ignore", me), "setMark ignore")
  eq(KoboldsCandleDB.chars[me].mark[600], "ignore", "saved as chars[key].mark[id]")
  eq(bumps, 1, "a new env asked for (Game.changed)")
  eq(heard[1], "600=ignore@" .. me, "onMarkChange: id, value, character")
  ok(M.setMark(600, "ignore", me) and bumps == 1 and #heard == 1, "the same mark again: nothing changes, no signal")
  ok(M.setMark(600, "done", me), "a new mark replaces the old")
  eq(KoboldsCandleDB.chars[me].mark[600], "done", "one mark a quest")
  ok(M.clearMark(600, me), "clearMark")
  ok(KoboldsCandleDB.chars[me].mark[600] == nil and #heard == 3 and heard[3] == "600=nil@" .. me, "cleared, said once")
  local okB, whyB = M.setMark(600, "bogus", me)
  ok(not okB and tostring(whyB):find("not a mark", 1, true), "a value that is not a mark is refused")
  ok(not M.setMark("x", "done", me) and not M.setMark(-3, "done", me) and not M.setMark(2.5, "done", me), "not a quest id: refused")
  local okK, whyK = M.setMark(600, "done", nil)
  ok(not okK and tostring(whyK):find("not been read", 1, true), "no character: refused")
  -- a damaged saved table is made sound by the typed readers
  KoboldsCandleDB.chars[me] = "nonsense"
  ok(M.setMark(601, "done", me) and type(KoboldsCandleDB.chars[me]) == "table" and KoboldsCandleDB.chars[me].mark[601] == "done",
    "a character entry that is not a table is made one")
  KoboldsCandleDB.chars[me].mark = { [601] = "done", [602] = "bogus", x = "ignore" }
  ok(M.setMark(603, "ignore", me), "a mark table with bad entries")
  local m = KoboldsCandleDB.chars[me].mark
  ok(m[601] == "done" and m[603] == "ignore" and m[602] == nil and m.x == nil, "bad entries dropped as Game.lua drops them")
  -- markOf and the rules read the mark through env
  env.mark = m
  eq(M.markOf(601, env), "done", "markOf")
  ok(M.markOf(999, env) == nil and M.markOf(601, {}) == nil, "markOf: none")
  eq(NS.Rules.state(NS.DB.quest(601, "H"), env), "done", "a quest marked done is done for the rules")
  local _, reasons = NS.Rules.state(NS.DB.quest(603, "H"), env)
  ok(reasons.ignored == true, "a hidden quest is flagged ignored for the rules")
  -- another character's marks: set through its own key, never the character playing's
  ok(M.setMark(604, "ignore", "Other-Realm") and KoboldsCandleDB.chars["Other-Realm"].mark[604] == "ignore"
    and KoboldsCandleDB.chars[me].mark[604] == nil, "the key given is the character changed")
  -- without Game.lua: still saved, no error
  NS.Game = nil
  ok(M.setMark(605, "done", me) and KoboldsCandleDB.chars[me].mark[605] == "done", "without Game.lua: saved")
  -- a listener that raises does not stop the change or the next listener
  local second = 0
  M.onMarkChange(function() error("boom") end)
  M.onMarkChange(function() second = second + 1 end)
  ok(M.setMark(606, "done", me) and second == 1, "a listener that raises: the change stands, the next listener heard it")
end

-- =============================================================================================== 3. modules missing
do
  -- Goals alone
  KoboldsCandleNS, KoboldsCandleDB = nil, nil
  local good = pcall(dofile, dir .. "/Goals.lua")
  ok(good, "Goals.lua loads alone")
  local G = KoboldsCandleNS.Goals
  eq(#G.list(), 0, "no character: empty list")
  ok(not G.add(1), "no character: add refused")
  eq(G.summary(1, {}), nil, "no Chains: no summary")
  -- Chains with no DB
  KoboldsCandleNS = nil
  dofile(dir .. "/Chains.lua")
  local C = KoboldsCandleNS.Chains
  local l, p = C.list(nil, { side = "H" }, { sync = true })
  eq(#l, 0, "Chains.list with no data: empty")
  ok(p == false, "and not pending")
  eq(C.steps(1, {}), nil, "Chains.steps with no data")
  eq(#C.warnings(1, {}), 0, "Chains.warnings with no data")
  -- chat without Goals.lua: the goal commands say so instead of failing
  local NS = boot({ noGoals = true })
  client.chat = {}
  client.slash("goals")
  ok(#client.chat >= 1, "/candle goals without Goals.lua answers (" .. tostring(client.chat[1]) .. ")")
end

-- =============================================================================================== 4. the real data
do
  local files, seen = {}, {}
  local f = io.open(dir .. "/KoboldsCandle.toc", "r")
  if f then
    for line in f:lines() do
      line = line:gsub("\r", "")
      if line ~= "" and not line:match("^#") then files[#files + 1] = line; seen[line] = true end
    end
    f:close()
  end
  local function exists(name)
    local h = io.open(dir .. "/" .. name, "r")
    if h then h:close() return true end
    return false
  end
  if not seen["DB.lua"] or not (exists("DataQuests.lua") or client.kdb.exists()) then
    say("  real data: skipped (no DB.lua in the .toc / no data addon)")
  else
    -- DataChains before DB.lua, Goals after Game.lua, when the .toc does not list them yet
    local list = {}
    for _, name in ipairs(files) do
      if name == "DB.lua" and not seen["DataChains.lua"] and exists("DataChains.lua") then list[#list + 1] = "DataChains.lua" end
      list[#list + 1] = name
      if name == "Game.lua" and not seen["Goals.lua"] then list[#list + 1] = "Goals.lua" end
    end
    client.install()
    client.load(dir, list)
    client.login()
    local NS = KoboldsCandleNS
    local C, DB = NS.Chains, NS.DB
    local horde = NS.env()
    ok(horde and horde.side == "H", "the stand-in's Horde troll")
    local alliance = {}
    for k, v in pairs(horde) do alliance[k] = v end
    alliance.side, alliance.race, alliance.raceIndex = "A", DB.raceSet(1), DB.raceSet(1)
    alliance.level, alliance.done, alliance.log, alliance.mark = 30, {}, {}, {}
    ok(type(NS.DataChains) == "table" and #NS.DataChains.named > 0, "DataChains.lua is loaded")
    ok(C.bakedValid(), "the baked groups match this data build")
    -- every named chain resolves for both sides
    local count = 0
    for _, e in ipairs(NS.DataChains.named) do
      for _, side in ipairs({ "A", "H" }) do
        for _, id in ipairs(e[side] or {}) do
          count = count + 1
          local q = DB.quest(id, side)
          ok(q ~= nil, e.key .. " [" .. side .. "]: anchor " .. id .. " is in the data")
          local c = C.of(id, side)
          if C.hiddenPlaceIn(e.name) then
            -- a hand-given name naming a place not known in Forever: the one title rule (Chains.title, M1-056)
            ok(c and c.renamed and not C.hiddenPlaceIn(c.name), e.key .. " [" .. side .. "]: titled without the closed place: " .. tostring(c and c.name))
          else
            ok(c and c.name == e.name, e.key .. " [" .. side .. "]: Chains.of names it " .. tostring(c and c.name))
            ok(c and c.estimate == e.estimate, e.key .. " [" .. side .. "]: its ~ follows the data")
          end
          ok(C.rootOf("n:" .. e.key, side) == (c and tonumber(c.key:sub(2))), e.key .. " [" .. side .. "]: key resolves")
        end
      end
    end
    ok(count >= 20, "named anchors checked (" .. count .. ")")
    -- baked groups equal the live index, both sides
    local ids = DB.questIds()
    local t0 = os.clock()
    C.reset(); C.index("H"); C.index("A")
    local tBaked = os.clock() - t0
    local baked = {}
    for _, side in ipairs({ "A", "H" }) do
      baked[side] = {}
      for _, id in ipairs(ids) do
        local c = C.of(id, side)
        baked[side][id] = c and (c.key .. ":" .. c.index .. ":" .. c.count .. ":" .. c.name) or "-"
      end
    end
    C.useBaked(false)
    if DB.reset then DB.reset() end
    t0 = os.clock()
    C.index("H"); C.index("A")
    local tLive = os.clock() - t0
    local diff = 0
    for _, side in ipairs({ "A", "H" }) do
      for _, id in ipairs(ids) do
        local c = C.of(id, side)
        local s = c and (c.key .. ":" .. c.index .. ":" .. c.count .. ":" .. c.name) or "-"
        if s ~= baked[side][id] then diff = diff + 1 end
      end
    end
    eq(diff, 0, "baked groups give the same chain, step and name as the live index for every quest, both sides")
    C.useBaked(true)
    if DB.reset then DB.reset() end
    -- Chains.list over every zone, in slices, for the troll
    t0 = os.clock()
    local slices = 0
    while C.listSlice(horde, nil, 25) do slices = slices + 1 end
    local tList = os.clock() - t0
    local all, pending = C.list(nil, horde)
    ok(pending == false and #all > 200, "every chain judged for the troll (" .. #all .. " listed, " .. slices + 1 .. " slices)")
    local bad = 0
    for _, key in ipairs(DB.zones()) do
      local fine, l = pcall(C.list, key, horde)
      if not fine or type(l) ~= "table" then bad = bad + 1 end
    end
    eq(bad, 0, "Chains.list for every zone without an error")
    local namedListed = 0
    for _, e in ipairs(all) do if e.named then namedListed = namedListed + 1 end end
    ok(namedListed >= 10, "named chains listed for the Horde (" .. namedListed .. ")")
    ok(pcall(C.list, nil, alliance, { sync = true }), "the Alliance list too")
    -- a deep chain's last quest as a goal
    local deep, deepN = nil, 0
    for _, e in ipairs(all) do if e.n > deepN then deep, deepN = e, e.n end end
    local st = C.steps(deep.key, horde)
    local last = st[#st]
    local g = C.goal(last.id, horde)
    ok(g.next ~= nil, "goal on the deepest chain's last quest (" .. last.name .. ", " .. g.total .. " steps) has a next step: " .. tostring(g.next and g.next.name))
    local rg = C.goal(NS.DataChains.named[1].H[1], horde)
    ok(rg.total > 2 and rg.next ~= nil, "goal on a named chain's anchor has steps and a next step")
    local okT, lines = pcall(C.text, "n:onyxia", horde)
    ok(okT and #lines > 5, "copy text of a named chain on the real data")
    say(string.format("  real data: baked index %.3f s, live index %.3f s (both sides); list of %d chains in %d slices %.2f s",
      tBaked, tLive, #all, slices + 1, tList))
  end
end

say(string.format("goals_mock: %d checks, %d failed", n, fails))
os.exit(fails == 0 and 0 or 1)
