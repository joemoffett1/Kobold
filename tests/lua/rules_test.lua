-- Rules.state / reasons / colour, Labels.of: every state row, every relation field, nil env values, both
-- factions, Skyborne. Run: luajit tests/lua/rules_test.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir(), F.LOGIC)
local R, L = NS.Rules, NS.Labels
local check, eq = F.check, F.eq

local function st(id, env)
  local q = NS.DB.quest(id, (env or F.env()).side)
  return (R.state(q, env or F.env()))
end
local function reasonsOf(id, env)
  env = env or F.env()
  local _, r = R.state(NS.DB.quest(id, env.side), env)
  return r
end
local function findReason(rs, kind)
  for _, r in ipairs(rs) do if r.kind == kind then return r end end
end

-- loads with only KoboldsCandleNS
check(type(R.state) == "function" and type(L.of) == "function", "modules load")

-- ---- every row of the state table
eq(st(101), "open", "open: plain quest")
eq(st(102), "done", "done: env.done")
eq(st(103), "done", "done: mark done")
eq(st(104), "ready", "ready: log ready")
eq(st(105), "active", "active: log active")
eq(st(105, F.env({ log = { [105] = "failed" } })), "active", "active: log failed counts as in the log")
eq(st(106), "never", "never: faction")
eq(st(107), "never", "never: class")
eq(st(108), "never", "never: race (Troll vs Orc only)")
eq(st(109), "lost", "lost: exclusive done")
eq(st(111), "lost", "lost: next done")
eq(st(112), "lost", "lost: breadcrumb target in log")
eq(st(113), "locked", "disabledBy in the log: locked (Questie: disables while active)")
eq(st(186), "open", "disabledBy done: no effect")
eq(st(113, F.env({ log = {} })), "open", "disabledBy not in the log")
eq(st(114), "lost", "lost: untilDone done")
eq(st(115), "lost", "lost: maxLevel passed")
eq(st(116), "soon", "soon: only level fails, within 3")
eq(st(117), "locked", "locked: level too far")
eq(st(137), "locked", "locked: level within soon but a prerequisite fails too")
eq(st(116, F.env({ soon = 1 })), "locked", "soon window from env")
eq(st(134), "unknown", "unknown: new, no level needed")
eq(st(135), "unknown", "unknown: new, no giver")
eq(st(136), "open", "new with level and giver: judged normally")
check(reasonsOf(136).noPrereq == true, "new without any prerequisite carries ~ flag")
check(not reasonsOf(101).noPrereq, "old quest has no ~ flag")
eq(st(147), "open", "ignore mark does not change the state")
check(reasonsOf(147).ignored == true, "ignore mark flagged")

-- order: done wins over never
eq(st(106, F.env({ done = { [106] = true } })), "done", "done beats never")
-- never beats lost
eq(st(108, F.env({ done = { [102] = true } })), "never", "never")

-- ---- every relation field
eq(st(118), "locked", "preAll: one missing")
eq(st(118, F.env({ done = { [101] = true, [102] = true } })), "open", "preAll: all done")
local r118 = reasonsOf(118)
local pa = {}
for _, r in ipairs(r118) do if r.kind == "preAll" then pa[r.quest] = r.ok end end
eq(pa[101], false, "preAll reason per quest: 101 missing")
eq(pa[102], true, "preAll reason per quest: 102 ticked")
eq(st(119), "locked", "preAny: none done")
eq(st(121), "open", "preAny: one done")
local rany = findReason(reasonsOf(119), "preAny")
eq(#rany.quests, 2, "preAny lists its alternatives")
eq(st(122), "locked", "startingWith: none done")
eq(st(122, F.env({ done = { [101] = true } })), "open", "startingWith: one done")
eq(st(123), "open", "parent in log")
eq(st(124), "locked", "parent not in log")
eq(st(125), "locked", "skill too low")
eq(st(125, F.env({ skill = { [164] = 150 } })), "open", "skill met")
eq(st(127), "locked", "ranks: no alternative met (164 at 100 < 150, 186 not learned)")
eq(st(127, F.env({ skill = { [186] = 10 } })), "open", "ranks: one alternative is enough")
eq(st(127, F.env({ skill = F.NIL })), "unknown", "ranks: skill unknown")
eq(st(180), "unknown", "ranks: a negative value is not known")
eq(st(181), "open", "preAll: a prerequisite not done counts when its exclusive quest is done (109 <- 110)")
check(findReason(reasonsOf(181), "preAll").via == 110, "preAll via the alternative")
-- 2026-11-17 (notes/rules-check.md): 109's own exclusive 110 is done, so 109 can never be done; with the negative
-- id that alternative does not count, so 182 is gone for good (was "locked").
eq(st(182), "lost", "preAll: a negative id skips the exclusive check, and 109 is closed by 110: lost")
eq(st(182, F.env({ done = {} })), "locked", "preAll negative id, 109 not closed: locked")
eq(findReason(reasonsOf(182), "preAll").quest, 109, "negative id names the quest")
eq(findReason(reasonsOf(182), "preAll").text, "Locked out: needs Choice Left, but you did Choice Right",
  "negative id closed: text")
eq(st(183), "open", "preAny decides: preAll not judged when a one-of list exists")
check(findReason(reasonsOf(183), "preAll").soft == true, "preAll soft beside preAny")
eq(st(184), "locked", "a breadcrumb in the log hides its target")
eq(findReason(reasonsOf(184), "breadcrumbActive").text, "Turn in Active One first: it leads here", "breadcrumb active text")
eq(st(185), "open", "startingWith: in the log is enough")
eq(st(128), "locked", "minRep below")
eq(st(128, F.env({ rep = { [76] = 3000 } })), "open", "minRep at the value")
eq(st(129), "locked", "maxRep: at or above fails")
eq(st(129, F.env({ rep = { [76] = 499 } })), "open", "maxRep: below passes")
eq(st(130), "locked", "spell must be known")
eq(st(131), "open", "negative spell: must not know it")
eq(st(131, F.env({ spell = function() return true end })), "locked", "negative spell known")
eq(st(130, F.env({ spell = function() return true end })), "open", "spell known")
eq(st(132, F.env({ spec = function() return true end })), "open", "spec known")
eq(st(132, F.env({ spec = function() return false end })), "locked", "spec missing")
eq(st(133), "locked", "exclusive only in the log")
eq(st(110, F.env({ done = {}, log = { [109] = "active" } })), "locked", "exclusive other in log")
eq(st(111, F.env({ done = {}, log = { [102] = "active" } })), "lost", "next in log")
eq(st(112, F.env({ done = { [105] = true }, log = {} })), "lost", "breadcrumb target done")
eq(st(112, F.env({ log = {} })), "open", "breadcrumb target neither done nor in log")
-- informational fields never change the state
eq(st(241, F.env({ done = {} })), "open", "breadcrumbs field: informational only")
check(findReason(reasonsOf(241), "breadcrumb").soft == true, "breadcrumbs reason is soft")
local qs = NS.DB.quest(101, "H")
qs.suggest = { 117 }; qs.group = { 102 }; qs.children = { 124 }; qs.needItems = { 3 }; qs.sourceItem = 4
eq(st(101), "open", "suggest / group / children / needItems / sourceItem do not change the state")
check(findReason(reasonsOf(101), "suggest") ~= nil, "suggest shown as a reason")
qs.suggest, qs.group, qs.children, qs.needItems, qs.sourceItem = {}, {}, {}, {}, nil

-- ---- nil env values give unknown, never pass and never fail
eq(st(118, F.env({ done = F.NIL })), "unknown", "done table unknown -> preAll unknown")
eq(st(119, F.env({ done = F.NIL })), "unknown", "done unknown -> preAny unknown")
eq(st(123, F.env({ log = F.NIL })), "unknown", "log unknown -> parent unknown")
eq(st(126, F.env({ skill = F.NIL })), "unknown", "skill table unknown")
eq(st(128, F.env({ rep = F.NIL })), "unknown", "rep table unknown")
eq(st(128, F.env({ rep = {} })), "unknown", "rep for that faction unknown")
eq(st(130, F.env({ spell = F.NIL })), "unknown", "spell fn missing")
eq(st(130, F.env({ spell = function() return nil end })), "unknown", "spell answer nil")
eq(st(130, F.env({ spell = function() error("boom") end })), "unknown", "spell fn error -> unknown")
eq(st(132), "unknown", "spec answer nil")
eq(st(101, F.env({ level = F.NIL })), "unknown", "level unknown")
eq(st(106, F.env({ side = F.NIL, race = F.NIL })), "unknown", "side and race unknown")
eq(st(107, F.env({ class = F.NIL })), "unknown", "class unknown")
eq(st(111, F.env({ done = F.NIL })), "unknown", "next: done unknown")
eq(st(109, F.env({ done = F.NIL, log = {} })), "unknown", "exclusive: done unknown")
eq(st(113, F.env({ log = F.NIL })), "unknown", "disabledBy: log unknown")
-- a definite failure still wins over an unknown
eq(st(118, F.env({ skill = F.NIL })), "locked", "definite fail beats unknown elsewhere")
eq(st(117, F.env({ done = F.NIL })), "locked", "level fail with unknowns elsewhere")
local r126 = reasonsOf(126, F.env({ skill = F.NIL }))
eq(findReason(r126, "skill").ok, nil, "unknown reason has ok = nil")
eq(#r126.unknowns, 1, "one unknown listed")

-- ---- both factions
local ally = F.env({ side = "A", race = F.RACE.dwarf, class = F.CLASS.paladin })
eq(st(106, ally), "open", "Alliance can take the Alliance errand")
eq(st(108, ally), "never", "Alliance cannot take the Orc rite")
eq(st(155, ally), "never", "Alliance cannot take a Horde quest")
eq(st(155), "open", "Horde can")
local qa, qh = NS.DB.quest(160, "A"), NS.DB.quest(160, "H")
eq(qa.minLevel, 11, "Alliance view of a corrected quest")
eq(qh.minLevel, 10, "Horde view unchanged")
eq(st(160, F.env({ level = 10 })), "open", "Horde at 10 takes 160")
eq(st(160, F.env({ level = 10, side = "A", race = F.RACE.human })), "soon", "Alliance at 10 waits a level for 160")
local r106 = reasonsOf(106)
eq(findReason(r106, "side").text, "Alliance only", "faction reason text")
eq(findReason(r106, "race").text, "Not for a Troll", "race reason text")
eq(findReason(reasonsOf(107), "class").text, "Not for a Warrior", "class reason text")
eq(findReason(reasonsOf(108, F.env({ race = F.RACE.undead })), "race").text, "Not for an Undead", "a / an")

-- ---- Skyborne race bits (above 32 bits)
local skyA = F.env({ side = "A", race = F.RACE.skyA })
local skyH = F.env({ side = "H", race = F.RACE.skyH })
eq(R.indexOfBit(R.RACES, F.BIT.skyA), 9, "Skyborne Alliance bit -> index 9")
eq(R.indexOfBit(R.RACES, F.BIT.skyH), 10, "Skyborne Horde bit -> index 10")
eq(R.raceIndex(skyA), 9, "env race index 9")
eq(R.raceIndex(skyH), 10, "env race index 10")
eq(R.raceIndex({ race = 99 }), nil, "an index Candle does not know = not known")
eq(R.raceIndex({ raceIndex = 3, race = 8 }), 3, "raceIndex read first")
eq(st(108, F.env({ race = F.NIL, raceIndex = F.RACE.orc })), "open", "env as Game.lua builds it: raceIndex")
eq(st(170, skyA), "open", "Skyborne Alliance quest for Skyborne Alliance")
eq(st(170, F.env({ side = "A", race = F.RACE.human })), "never", "not for a Human")
eq(st(171, skyH), "open", "Skyborne Horde quest for Skyborne Horde")
eq(st(171, F.env({ side = "H", race = F.RACE.orc })), "never", "not for an Orc")
eq(st(106, skyA), "open", "Alliance set includes Skyborne Alliance")
-- raw mask numbers and arrays are read too
check(R.inSet(4294967296 + 4, 9, R.RACES), "mask: Skyborne A bit set")
check(R.inSet(4294967296 + 4, 3, R.RACES), "mask: Dwarf bit set")
check(not R.inSet(4294967296 + 4, 10, R.RACES), "mask: Skyborne H bit not set")
check(not R.inSet(8589934592, 9, R.RACES), "mask: only Skyborne H")
check(R.inSet({ 2, 8 }, 8, R.RACES), "array set")
check(R.emptySet(0) and R.emptySet(nil) and R.emptySet({}), "empty sets mean no restriction")
eq(R.indexOfBit(R.CLASSES, 1024), 11, "Druid bit -> class id 11")
eq(R.classIndex({ class = 11 }), 11, "env class index")
eq(R.classIndex({ class = 6 }), nil, "class 6 is not a class Candle knows")
eq(R.classIndex({ classIndex = 8 }), 8, "classIndex wins")

-- ---- check against Questie's IsDoable / IsDoableVerbose, field by field (notes/rules-check.md, 2026-11-17)
-- Extra made-up quests, served by a wrapper around the fixture DB (not in questIds, so the label sweep above and
-- the other tests do not see them).
do
  local extra = {}
  local function x(id, t)
    t.id, t.name, t.level, t.minLevel, t.xp = id, t.name or ("Quest " .. id), 10, 8, 500
    t.home = "m1411"
    t.starts = { npc = { 1 }, object = {}, item = {} }
    t.ends = { npc = { 1 }, object = {} }
    for _, k in ipairs({ "preAll", "preAny", "children", "group", "exclusive", "breadcrumbs", "opens", "suggest",
                          "untilDone", "startingWith", "disabledBy", "needItems", "objectives" }) do
      t[k] = t[k] or {}
    end
    t.flags, t.special = t.flags or 0, t.special or 0
    extra[id] = t
  end
  -- a lead-in and its target; a second lead-in to the same target; an Alliance-only lead-in to it
  x(9001, { name = "Lead In", breadcrumbFor = 9002 })
  x(9002, { name = "Lead Target", breadcrumbs = { 9001, 9003, 9004 } })
  x(9003, { name = "Other Lead In", breadcrumbFor = 9002 })
  x(9004, { name = "Ally Lead In", breadcrumbFor = 9002, side = "A", races = { [1] = true } })
  -- a lead-in whose target is locked (needs 101) and one whose target is lost (exclusive 110 done)
  x(9005, { name = "Lead To Locked", breadcrumbFor = 9006 })
  x(9006, { name = "Locked Target", preAll = { 101 }, breadcrumbs = { 9005 } })
  x(9007, { name = "Lead To Lost", breadcrumbFor = 9008 })
  x(9008, { name = "Lost Target", exclusive = { 110 }, breadcrumbs = { 9007 } })
  -- parent: once only, and repeatable
  x(9011, { name = "Parent Once" })
  x(9010, { name = "Child Of Once", parent = 9011 })
  x(9013, { name = "Parent Again", special = 1 })
  x(9012, { name = "Child Of Again", parent = 9013 })
  -- next in chain
  x(9021, { name = "Step One", next = 9022 })
  x(9022, { name = "Step Two" })
  -- "one of" lists whose alternatives are closed by their own exclusive quests (109 <-> 110, 9031 <-> 9032)
  x(9030, { name = "After Left", preAny = { 109 } })
  x(9031, { name = "Branch A", exclusive = { 9032 } })
  x(9032, { name = "Branch B", exclusive = { 9031 } })
  x(9033, { name = "After Either Closed", preAny = { 109, 9031 } })
  x(9034, { name = "After Either Open", preAny = { 109, 101 } })
  -- untilDone: only done counts
  x(9040, { name = "Until Done", untilDone = { 9022 } })
  -- two lead-ins that point at each other (bad data must not recurse)
  x(9050, { name = "Loop A", breadcrumbFor = 9051, breadcrumbs = { 9051 } })
  x(9051, { name = "Loop B", breadcrumbFor = 9050, breadcrumbs = { 9050 } })

  local base = NS.DB.quest
  NS.DB.quest = function(id, side) return extra[id] or base(id, side) end

  local function E(done, log) return F.env({ done = done or {}, log = log or {} }) end
  local function text(id, kind, env) local r = findReason(reasonsOf(id, env), kind); return r and r.text end

  -- breadcrumbFor (27): target done or in the log = lead-in lost; anything else about the target does not count
  eq(st(9001, E()), "open", "lead-in: nothing taken: open")
  eq(st(9002, E()), "open", "target: nothing taken: open")
  eq(text(9001, "breadcrumbFor", E()), "Leads to Lead Target: gone once you take it", "lead-in text")
  eq(st(9001, E(nil, { [9001] = "active" })), "active", "lead-in in the log: active")
  eq(st(9002, E(nil, { [9001] = "active" })), "locked", "lead-in in the log: target locked (Questie: hidden)")
  eq(text(9002, "breadcrumbActive", E(nil, { [9001] = "active" })), "Turn in Lead In first: it leads here",
    "lead-in in the log: target's text")
  eq(st(9002, E(nil, { [9001] = "ready" })), "locked", "lead-in ready to turn in: target still locked")
  eq(st(9001, E(nil, { [9002] = "active" })), "lost", "target in the log: lead-in lost")
  eq(text(9001, "breadcrumbFor", E(nil, { [9002] = "active" })), "Locked out: you took Lead Target",
    "target in the log: 'you took', not 'you did'")
  eq(st(9001, E({ [9002] = true })), "lost", "target done: lead-in lost")
  eq(text(9001, "breadcrumbFor", E({ [9002] = true })), "Locked out: you did Lead Target", "target done: 'you did'")
  eq(st(9001, E(nil, { [9001] = "active", [9002] = "active" })), "active", "both in the log: lead-in active")
  eq(st(9002, E(nil, { [9001] = "active", [9002] = "active" })), "active", "both in the log: target active")
  eq(findReason(reasonsOf(9001, E(nil, { [9001] = "active", [9002] = "active" })), "breadcrumbFor").ok, false,
    "both in the log: the lead-in's checklist still says its target is taken")
  eq(st(9002, E({ [9001] = true })), "open", "lead-in done: target open")
  eq(text(9002, "breadcrumbDone", E({ [9001] = true })), "Lead-in done: Lead In", "lead-in done: ticked line")
  local warned = {}
  for _, r in ipairs(reasonsOf(9002, E({ [9001] = true }))) do if r.kind == "breadcrumb" then warned[r.quest] = true end end
  check(not warned[9001], "lead-in done: no 'take it first' warning for it")
  check(warned[9003], "the other lead-in still warns")
  check(not warned[9004], "a lead-in for the other faction does not warn (it is 'never' for this character)")
  local wa = {}
  for _, r in ipairs(reasonsOf(9002, F.env({ side = "A", race = F.RACE.human, done = {}, log = {} }))) do
    if r.kind == "breadcrumb" then wa[r.quest] = true end
  end
  check(wa[9004], "the Alliance lead-in warns an Alliance character")
  eq(st(9003, E(nil, { [9001] = "active" })), "open", "another lead-in to the same target stays open (Questie: not exclusive)")
  eq(st(9005, E()), "open", "lead-in to a locked target: open")
  eq(st(9006, E()), "locked", "the target itself is locked")
  eq(st(9007, E({ [110] = true })), "open", "lead-in to a lost target: still open (only taken or done counts)")
  eq(st(9008, E({ [110] = true })), "lost", "the target itself is lost")
  eq(st(9001, F.env({ done = {}, log = F.NIL })), "unknown", "lead-in: log not known -> unknown")
  eq(st(9001, F.env({ done = F.NIL, log = {} })), "unknown", "lead-in: done not known -> unknown")
  eq(st(9050, E()), "open", "lead-ins pointing at each other: no endless loop")

  -- parentQuest (25): must be in the log; done and not repeatable = lost
  eq(st(9010, E(nil, { [9011] = "active" })), "open", "parent in the log: open")
  eq(st(9010, E()), "locked", "parent not taken: locked")
  eq(st(9010, E({ [9011] = true })), "lost", "parent done, not repeatable: lost")
  eq(text(9010, "parent", E({ [9011] = true })), "Locked out: Parent Once is done (it had to be in your log)",
    "parent done: text")
  eq(st(9012, E({ [9013] = true })), "locked", "parent done but repeatable: locked")
  eq(st(9010, F.env({ done = {}, log = F.NIL })), "unknown", "parent: log not known -> unknown")

  -- nextQuestInChain (22): done or in the log = lost
  eq(st(9021, E(nil, { [9022] = "active" })), "lost", "next in the log: lost")
  eq(text(9021, "next", E(nil, { [9022] = "active" })), "Locked out: you took Step Two", "next in the log: text")
  eq(text(9021, "next", E({ [9022] = true })), "Locked out: you did Step Two", "next done: text")
  eq(st(9021, E()), "open", "next not taken: open")

  -- preQuestSingle (13): one done; every alternative closed by its own exclusive = lost (IsDoableVerbose case)
  eq(st(9030, E({ [110] = true })), "lost", "one-of with its only alternative closed: lost")
  eq(text(9030, "preAny", E({ [110] = true })), "Locked out: needs Choice Left, but you did Choice Right",
    "one-of closed: text")
  eq(st(9030, E(nil, { [110] = "active" })), "locked", "the alternative's rival only in the log: locked")
  eq(st(9030, E({ [109] = true })), "open", "one-of done: open")
  eq(st(9033, E({ [110] = true, [9032] = true })), "lost", "two alternatives, both closed: lost")
  eq(st(9033, E({ [110] = true })), "locked", "two alternatives, one still open: locked")
  eq(st(9034, E({ [110] = true })), "locked", "an alternative without rivals keeps it locked")
  eq(st(9030, F.env({ done = F.NIL, log = {} })), "unknown", "one-of: done not known -> unknown")

  -- exclusiveTo (16): done = lost, in the log = locked (both ways)
  eq(st(109, E({ [110] = true })), "lost", "exclusive done: lost")
  eq(st(109, E(nil, { [110] = "active" })), "locked", "exclusive in the log: locked")
  eq(st(109, E()), "open", "exclusive neither: open")

  -- availableUntilCompleted (33): only done counts, in the log does not
  eq(st(9040, E(nil, { [9022] = "active" })), "open", "untilDone quest in the log: no effect")
  eq(st(9040, E({ [9022] = true })), "lost", "untilDone quest done: lost")

  -- availableStartingWith (34) and disabledByQuest (36): log cases
  eq(st(122, E(nil, { [101] = "active" })), "open", "startingWith in the log: open")
  eq(st(113, E()), "open", "disabledBy not in the log: open")

  -- preQuestGroup (12) with exclusives: a done rival counts as done (already pinned: 181)
  eq(st(181, E({ [110] = true })), "open", "preAll: rival of the prerequisite done counts")

  NS.DB.quest = base
end

-- ---- colours (4.3)
local function col(id, env)
  env = env or F.env()
  local q = NS.DB.quest(id, env.side)
  return R.colour(q, env)
end
eq(col(102), "dim", "done dim")
eq(col(104), "gold", "ready gold")
eq(col(105), "white", "active white")
eq(col(106), "red", "never red")
eq(col(109), "red", "lost red")
eq(col(116), "red", "soon red")
eq(col(117), "red", "locked red")
eq(col(134), "amber", "unknown amber")
eq(col(101), "grey", "level 5 at 20 with trivial 5: grey")
eq(col(140), "grey", "level 3 grey")
eq(col(101, F.env({ level = 9 })), "green", "level 5 at 9: green")
eq(col(101, F.env({ level = 7 })), "yellow", "level 5 at 7: yellow (within 2)")
eq(col(101, F.env({ level = 3 })), "yellow", "level 5 at 3: yellow (+2)")
eq(col(141, F.env({ level = 23 })), "orange", "3 above: orange")
local c1, hard1 = col(141, F.env({ level = 23 }))
check(not hard1, "3 above: not hard")
local c2, hard2 = col(141, F.env({ level = 21 }))
eq(c2, "orange", "5 above: orange")
check(hard2 == true, "5 above: hard")
eq(col(101, F.env({ trivial = F.NIL })), "green", "no grey range known: never grey")
check(not R.greyKnown(F.env({ trivial = F.NIL })), "greyKnown false without isTrivial or trivial")
-- P2-045 (the owner, 2026-11-22, level 44: "this 37 quest shows grey on candle but green in game"): the line between
-- green and grey is the quest log's own, the character's level less the game's grey range (GetTrivialRange). The
-- game's per-quest "trivial" answer (IsQuestTrivial) is believed only when that range is not known: it said grey for
-- a quest the quest log showed green.
eq(col(141, F.env({ isTrivial = function() return true end, level = 40 })), "grey", "far below: grey by the range, the game agrees")
eq(col(101, F.env({ isTrivial = function() return false end })), "grey", "the range says grey: the game's 'not trivial' does not make it green")
eq(col(101, F.env({ isTrivial = function() return nil end })), "grey", "isTrivial no answer: the range")
eq(col(101, F.env({ trivial = F.NIL, isTrivial = function() return true end })), "grey", "no range known: the game's 'trivial' is believed")
eq(col(101, F.env({ trivial = F.NIL, isTrivial = function() return false end })), "green", "no range known: the game's 'not trivial' is believed")
check(R.greyKnown(F.env({ trivial = F.NIL, isTrivial = function() return false end })), "greyKnown with isTrivial alone")
do
  -- level 44, the game's range 8 (grey: level 35 and below), and a game that calls everything 6 or more levels below
  -- "trivial" (so 37 and 36 are "trivial" to it while the quest log shows them green)
  local asked = 0
  local env44 = F.env({ level = 44, trivial = 8, isTrivial = function(id) asked = asked + 1 return true end })
  local want = { { 34, "grey" }, { 35, "grey" }, { 36, "green" }, { 37, "green" }, { 41, "green" }, { 42, "yellow" },
    { 44, "yellow" }, { 46, "yellow" }, { 47, "orange" }, { 49, "orange" } }
  for _, w in ipairs(want) do
    local c = R.colour({ id = 900000 + w[1], level = w[1] }, env44, "open")
    eq(c, w[2], "level 44: a level " .. w[1] .. " quest is " .. w[2])
    eq(R.isGrey({ id = 900000 + w[1], level = w[1] }, env44), w[2] == "grey", "level 44: isGrey of a level " .. w[1] .. " quest")
  end
  eq(asked, 0, "with the range known the game's per-quest 'trivial' is not asked")
  local _, hard = R.colour({ id = 900049, level = 49 }, env44, "open")
  check(hard == true, "level 44: 49 is 5 above, hard")
  -- the same character with the range of level 36 still held (7): 37 is green all the same
  eq(R.colour({ id = 900037, level = 37 }, F.env({ level = 44, trivial = 7, isTrivial = function() return true end }), "open"),
    "green", "level 44, range 7: 37 is still green")
  -- a scaling quest or one without a level: the range cannot say, the game's answer is used
  eq(R.isGrey({ id = 900001, level = -1 }, F.env({ level = 44, trivial = 8, isTrivial = function() return false end })), false,
    "a scaling quest: the game's answer")
  eq(R.isGrey({ id = 900002 }, F.env({ level = 44, trivial = 8, isTrivial = function() return nil end })), nil,
    "no level and no answer: not known")
end
eq(col(156), "yellow", "scaling quest: yellow")
eq(R.isGrey(NS.DB.quest(141, "H"), F.env({ trivial = F.NIL })), nil, "grey not known")

-- ---- state lines
eq(R.stateLine(NS.DB.quest(109, "H"), F.env()), "Locked out: you did Choice Right", "lost line names the quest")
eq(R.stateLine(NS.DB.quest(116, "H"), F.env()), "Soon: level 22 (2 to go)", "soon line")
eq(R.stateLine(NS.DB.quest(115, "H"), F.env()), "Locked out: only up to level 15", "maxLevel line")

-- ---- labels (4.4)
local function labelKeys(id, side)
  local ks = {}
  for _, l in ipairs(L.of(NS.DB.quest(id, side or "H"), side or "H")) do ks[l.key] = l end
  return ks
end
check(labelKeys(150).dungeon, "Dungeon label")
check(labelKeys(151).raid, "Raid label")
check(labelKeys(148).elite and labelKeys(148).group, "Elite and Group labels")
eq(labelKeys(148).group.text, "Group (3)", "group size in text")
check(labelKeys(107).class and labelKeys(152).class, "Class label from classes and sort")
check(labelKeys(125).profession and labelKeys(153).profession, "Profession label from skill and sort")
check(labelKeys(139).seasonal, "Seasonal label")
check(labelKeys(154).pvp, "PvP label")
check(labelKeys(138).repeatable, "Repeatable")
check(labelKeys(142).daily and labelKeys(143).weekly and labelKeys(144).monthly, "Daily / Weekly / Monthly")
check(labelKeys(201).chain, "Chain label")
-- the quest page's numbers (Chains.pos, M1-056): 201 is step 2 of its line 200 -> 201 (it opens three ways on)
eq(labelKeys(201).chain.text, "Chain 2 of 2", "Chain n of m")
eq(labelKeys(202).chain.text, "Chain 3 of 4", "Chain n of m: 202 on the line 200 -> 201 -> 202 -> 205")
check(labelKeys(112).breadcrumb, "Breadcrumb")
check(labelKeys(109).choice, "Choice")
check(labelKeys(145).item, "Starts from an item")
check(labelKeys(146).buyable and labelKeys(146).buyable.estimate, "Buyable, estimate")
check(not labelKeys(101).buyable, "kill quest not buyable")
check(labelKeys(147).escort and labelKeys(147).escort.estimate, "Escort, estimate")
check(labelKeys(136).new, "New")
check(not labelKeys(140).chain, "no chain label alone")
local all = 0
for _, id in ipairs(NS.DB.questIds()) do
  for _, l in ipairs(L.of(NS.DB.quest(id, "H"), "H")) do
    all = all + 1
    if type(l.tip) ~= "string" or l.tip == "" then F.check(false, "label " .. l.key .. " has a tip") end
  end
end
check(all > 20, "labels produced")
check(L.isRepeatable(NS.DB.quest(142, "H")) and not L.isRepeatable(NS.DB.quest(101, "H")), "isRepeatable")
eq(L.text({ { text = "A" }, { text = "B", estimate = true } }), "A, ~B", "label text")

-- review L1 (2026-11-19)
eq(st(102, F.env({ log = { [102] = "active" } })), "active", "R2: in the log beats done (a repeatable taken again)")
eq(st(103, F.env({ log = { [103] = "ready" } })), "ready", "R2: in the log beats a hand mark of done")
eq(st(102, F.env()), "done", "R2: done and not in the log: done")
eq(R.stateLine(NS.DB.quest(105, "H"), F.env({ log = { [105] = "failed" } })), "Failed", "R18: the failed state line")
eq(R.stateLine(NS.DB.quest(105, "H"), F.env()), "In your log", "R18: not failed: the usual line")
eq(st(126, F.env({ skill = { [186] = 1 }, skillAll = false })), "unknown", "R5: skillAll false: an unlisted skill is not known")
eq(st(126, F.env({ skill = { [186] = 1 } })), "locked", "R5: skillAll not given: an unlisted skill is 0 (as before)")
eq(st(126, F.env({ skill = { [164] = 60 }, skillAll = false })), "open", "R5: a listed skill is judged")
local noted = {}
local envN = F.env()
envN.repNote = function(id, v) noted[#noted + 1] = id .. ":" .. v end
st(128, envN)
eq(noted[1], "76:3000", "R9: Rules tells env.repNote which value a requirement compares to")
eq(R.questName(101, nil), "Clear the Camp", "R14: no side: the name when both factions agree")
check(R.known(101, "H") and not R.known(99999, "H"), "R20: Rules.known")
eq(R.tagged(99999, F.env()), "a quest Candle has no data for (quest 99999)", "R20: a quest the data lacks, named as such")

-- ---- LG7: a reason names other quests only when its text is read (Rules.state builds no name index)
do
  F.extend(NS.DB, {
    [964] = { name = "Clear the Camp", level = 20 },                      -- same name as 101
    [965] = { name = "After A Twin", level = 20, preAll = { 964 }, exclusive = { 101 }, breadcrumbs = { 964 } },
  })
  local M = NS.Model
  NS.Chains.reset(); M.clearCache()
  local asked = 0
  local realSame = M.sameName
  M.sameName = function(...) asked = asked + 1 return realSame(...) end
  local e = F.env({ done = {}, log = {} })
  local s, rs = R.state(NS.DB.quest(965, "H"), e)
  eq(s, "locked", "LG7: the state is judged as before")
  eq(asked, 0, "LG7: Rules.state named no quest (no same-name lookup)")
  local pre = findReason(rs, "preAll")
  check(pre and R.lazyText and R.lazyText(pre) and rawget(pre, "text") == nil, "LG7: the text is not made yet")
  local t1 = pre and pre.text
  check(type(t1) == "string" and t1:find("^Do first: Clear the Camp %(") ~= nil and asked > 0,
    "LG7: read, it names the quest with its tag: " .. tostring(t1))
  check(pre and R.lazyText and not R.lazyText(pre) and rawget(pre, "text") == t1 and pre.text == t1, "LG7: made once, then kept")
  local ex, bc = findReason(rs, "exclusive"), findReason(rs, "breadcrumb")
  check(ex and ex.text:find("^Choice: not with Clear the Camp %(") ~= nil, "LG7: exclusive: " .. tostring(ex and ex.text))
  check(bc and bc.text:find("^Breadcrumb: Clear the Camp %(") ~= nil, "LG7: breadcrumb: " .. tostring(bc and bc.text))
  eq(R.stateLine(NS.DB.quest(965, "H"), e):find("^Do first: Clear the Camp %(") ~= nil, true, "LG7: the state line reads it")
  -- the done / in-the-log wordings are the ones worked out when the reasons were made
  local _, rs2 = R.state(NS.DB.quest(965, "H"), F.env({ done = { [101] = true }, log = {} }))
  check(findReason(rs2, "exclusive").text:find("^Locked out: you did Clear the Camp %(") ~= nil, "LG7: lost: you did")
  M.sameName = realSame
end

F.finish("rules_test")
