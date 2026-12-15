-- Chains: before ordering with an "any of" group, after / afterAll, of (index, count, name), cut and uncut
-- cycles, goal warnings. Run: luajit tests/lua/chains_test.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir(), F.LOGIC)
local C = NS.Chains
local check, eq = F.check, F.eq

local function ids(steps)
  local t = {}
  for _, s in ipairs(steps) do t[#t + 1] = s.any and ("any:" .. s.id) or tostring(s.id) end
  return table.concat(t, ",")
end

-- a plain line: 202 needs 201 needs 200
local env = F.env({ done = {}, log = {} })
eq(ids(C.before(202, env)), "200,201", "before: plain chain in order")
eq(ids(C.before(200, env)), "", "before: root has nothing")
eq(C.before(202, env)[1].state, "open", "steps carry their state")
eq(C.before(202, F.env({ done = { [200] = true }, log = {} }))[1].state, "done", "done step kept with its state")

-- any of: 203 needs one of {210, 201}. 201 needs 200 (2 missing incl. itself), 210 needs 211 (2 missing): tie ->
-- data order (210 first)
local s203 = C.before(203, env)
eq(ids(s203), "211,any:210", "any of: tie keeps data order, its own needs first")
eq(#s203[2].any, 2, "group lists both alternatives")
eq(s203[2].any[1].id, 210, "first alternative 210")
-- one alternative cheaper: 200 done -> 201 needs 1 step, 210 needs 2
local s203b = C.before(203, F.env({ done = { [200] = true }, log = {} }))
eq(ids(s203b), "200,any:201", "any of: fewest missing steps first")
eq(s203b[2].any[1].missing, 1, "missing count of the chosen alternative")
eq(s203b[2].any[2].missing, 2, "missing count of the other")
-- one alternative done: it goes first and the group is done
local s213 = C.before(213, F.env({ done = { [212] = true }, log = {} }))
eq(s213[#s213].any[1].id, 212, "any of: the done alternative first")
eq(s213[#s213].state, "done", "group with a done alternative is done")
-- parent counts as needed first: 204's parent 203
local s204 = C.before(204, env)
eq(s204[#s204].id, 203, "parent is the last step before a child")

-- after / afterAll
local a200 = C.after(200, "H")
eq(table.concat(a200, ","), "201", "after: direct opens")
local all = C.afterAll(200, "H")
local seen = {}
for _, x in ipairs(all) do seen[x] = true end
check(seen[201] and seen[202] and seen[203] and seen[204], "afterAll reaches downstream through opens")
check(not seen[200], "afterAll leaves out the start")
eq(#C.after(140, "H"), 0, "after: nothing")

-- of: connected group, depth index, count, name
local c = C.of(201, "H")
check(c ~= nil, "201 is in a chain")
eq(c.index, 2, "201 is step 2")
eq(c.count, 4, "chain 4 deep (200, 201, 202/203, 204/205)")
eq(C.of(200, "H").index, 1, "root is step 1")
eq(C.of(204, "H").index, 4, "child of 203 is step 4")
eq(C.of(205, "H").index, 4, "205 follows 202 through next")
eq(c.key, C.of(211, "H").key, "the any-of alternative joins the same group")
check(c.name == "Fork Part" or c.name == "After End", "named after the deepest quest")
eq(c.name, "Fork Part", "deepest tie -> lowest id (204)")
eq(C.of(140, "H"), nil, "a lone quest is not a chain")
eq(C.of(213, "H").index, 2, "any of: counts its shallowest alternative (212, depth 1)")
-- hand-given names
NS.DB.chainNames = { [204] = "The Fork" }
C.reset()
eq(C.of(201, "H").name, "The Fork", "hand-given name wins")
check(C.of(201, "H").named, "named flag")
NS.DB.chainNames = nil
C.reset()

-- cut cycle: the build cut 220 -> 221; before(221) reports it, before(220) still lists 221
local b221 = C.before(221, env)
eq(#b221, 0, "cut cycle: 221 has nothing before it now")
eq(#b221.cuts, 1, "cut cycle: the cut edge is reported")
eq(b221.cuts[1].from, 220, "cut from")
eq(ids(C.before(220, env)), "221", "the kept direction still works")
-- an uncut loop does not hang and is reported
local b230 = C.before(230, env)
check(#b230.loops >= 1, "uncut loop reported")
eq(ids(b230), "231", "uncut loop: one step, no hang")
check(C.of(230, "H") ~= nil and C.depth(231, "H") >= 1, "depth survives a loop")

-- goals
local g = C.goal(240, F.env({ done = {}, log = {} }))
eq(g.total, 2, "goal: step + goal")
eq(g.done, 0, "goal: nothing done")
eq(g.next.id, 241, "goal: next step")
check(g.reachable, "goal reachable")
local kinds = {}
for _, w in ipairs(g.warnings) do kinds[w.kind] = w end
check(kinds.exclusive ~= nil, "goal warns about an exclusive choice on the path")
eq(kinds.exclusive.quest, 242, "exclusive names the rival")
check(kinds.breadcrumb ~= nil, "goal warns about a breadcrumb that will be lost")
eq(kinds.breadcrumb.text, "Do Goal Breadcrumb before Goal Step or lose it", "breadcrumb warning text")
local gb = C.goal(240, F.env({ done = { [243] = true }, log = {} }))
local nb = 0
for _, w in ipairs(gb.warnings) do if w.kind == "breadcrumb" then nb = nb + 1 end end
eq(nb, 0, "breadcrumb done: no warning")
local gl = C.goal(240, F.env({ done = { [242] = true }, log = {} }))
check(not gl.reachable, "rival done: goal unreachable")
check(gl.why and gl.why:find("Goal Step", 1, true), "why names the lost step")
local gn = C.goal(250, F.env({ done = {}, log = {} }))
check(not gn.reachable, "never step: unreachable")
check(gn.warnings[1].kind == "never", "never warning")
local gd = C.goal(202, F.env({ done = { [200] = true, [201] = true }, log = {} }))
eq(gd.done, 2, "goal counts done steps"); eq(gd.next.id, 202, "goal itself next")
local gloop = C.goal(230, env)
local hasLoop = false
for _, w in ipairs(gloop.warnings) do if w.kind == "loop" then hasLoop = true end end
check(hasLoop, "goal reports a loop")

-- side views: chain index built per side
check(C.index("A") ~= C.index("H"), "index per side")

-- M6 additions: steps, warnings, list, text on the shared fixture (goals_mock.lua tests the rest)
local env2 = F.env({ done = { [200] = true }, log = {}, mark = {} })
local st = C.steps(202, env2)
check(st ~= nil, "steps of the chain 202 belongs to")
eq(st.key, C.of(202, "H").key, "steps and of() share the chain key")
eq(st[1].id, 200, "steps start at the root")
eq(st[1].state, "done", "a done step keeps its state")
eq(st.done, 1, "one step done (200)")
eq(st.next.id, 211, "next: the first step in order that can be taken (211, depth 1)")
check(st.n == #st, "n is the number of steps")
local seen201 = false
for _, s in ipairs(st) do if s.id == 201 and not s.any then seen201 = true end end
check(seen201, "201 is needed by 202 on its own, so it stays a single step")
eq(table.concat(st[1].opens, ","), "201", "forward view: 200 opens 201")
eq(C.steps("c" .. C.rootOf(202, "H"), env2).root, C.rootOf(202, "H"), "a chain key gives the same chain")
eq(C.zoneOf(C.rootOf(202, "H"), "H"), "m1411", "the chain's zone")
-- warnings of a quest, from its own point of view
local w241 = C.warnings(241, env)
local wk = {}
for _, x in ipairs(w241) do wk[x.kind] = x end
eq(wk.exclusive and wk.exclusive.text, "Taking this locks out Goal Rival", "warnings: exclusive")
eq(wk.breadcrumb and wk.breadcrumb.text, "Do Goal Breadcrumb first or lose it", "warnings: breadcrumb")
eq(C.warnings(243, env)[1].kind, "leadsTo", "warnings: a breadcrumb leads to its target")
eq(#C.warnings(102, env), 0, "warnings: a done quest has none")
-- the list, judged at once
local lst = C.list(nil, env, { sync = true })
check(#lst >= 1, "chains of 3 or more listed (" .. #lst .. ")")
for _, e in ipairs(lst) do check(e.n >= 3, "every unnamed chain listed has 3 or more steps: " .. e.name) end
local again, pend = C.list(nil, env)
eq(#again, #lst, "the list is kept")
eq(pend, false, "nothing pending")
-- copy text
local tx = C.text(202, env2)
eq(tx[1], st.name, "text starts with the chain's name")
check(tx[3]:find("^1%. %[x%] Chain Start %(Done%)$") ~= nil, "text: a done step ticked (" .. tostring(tx[3]) .. ")")
eq(C.find("c" .. C.rootOf(202, "H"), "H"), "c" .. C.rootOf(202, "H"), "find a chain by its key")

F.finish("chains_test")
