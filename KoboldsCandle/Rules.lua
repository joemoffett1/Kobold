-- Kobold's Candle: the state of a quest for a character (PLAN.md 4.1) and its colour (4.3).
-- Logic layer: plain Lua 5.1, no game call. Data is read only through NS.DB, inside functions.
--
-- The meaning of each relation field is ported from QuestieDB's src/meta/questMeta.lua (field comments, commit
-- 4dbb82440a27856f8dccf57094a5d792cdc7cc9b) and Questie's own availability check, QuestieDB.IsDoable with
-- IsPreQuestGroupFulfilled / IsPreQuestSingleFulfilled in Database/QuestieDB.lua (commit
-- da56b36c54ca4777c1d4747bdb9c009b37560307). Both projects are GPLv3 and credited in NOTICE.md. Questie answers
-- only "doable or not"; Candle also tells "locked" (can still be met) from "lost" (gone for good), PLAN 4.1.
-- notes/rules.md lists every rule and where Candle differs. Checked again field by field on 2026-11-17 against
-- QuestieDB e1652ce (questMeta.lua) and Questie d0fe921 (IsDoable and IsDoableVerbose): notes/rules-check.md.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Rules = {}
NS.Rules = Rules

local floor = math.floor

-- Candle's own race and class sets (PLAN 3.4: masks are converted at build time to small indices).
-- Race index = position in PLAN 2.1's list; class index = bit position + 1 (the game's class id).
Rules.RACES = {
  { bit = 1, name = "Human", side = "A" },
  { bit = 2, name = "Orc", side = "H" },
  { bit = 4, name = "Dwarf", side = "A" },
  { bit = 8, name = "Night Elf", side = "A" },
  { bit = 16, name = "Undead", side = "H" },
  { bit = 32, name = "Tauren", side = "H" },
  { bit = 64, name = "Gnome", side = "A" },
  { bit = 128, name = "Troll", side = "H" },
  { bit = 4294967296, name = "Skyborne", side = "A" },
  { bit = 8589934592, name = "Skyborne", side = "H" },
}
Rules.CLASSES = {
  [1] = { bit = 1, name = "Warrior" }, [2] = { bit = 2, name = "Paladin" }, [3] = { bit = 4, name = "Hunter" },
  [4] = { bit = 8, name = "Rogue" }, [5] = { bit = 16, name = "Priest" }, [7] = { bit = 64, name = "Shaman" },
  [8] = { bit = 128, name = "Mage" }, [9] = { bit = 256, name = "Warlock" }, [11] = { bit = 1024, name = "Druid" },
}

-- Questie bit -> Candle index (for DB.lua's conversion; env never carries a bit)
function Rules.indexOfBit(list, b)
  for i, r in pairs(list) do if r.bit == b then return i end end
  return nil
end

-- env.raceIndex / env.race hold Candle's index (Game.lua: DB.raceSet(gameRaceId)); nil = not known.
function Rules.raceIndex(env)
  if not env then return nil end
  local v = env.raceIndex
  if type(v) ~= "number" then v = env.race end
  if type(v) == "number" and Rules.RACES[v] then return v end
  return nil
end

function Rules.classIndex(env)
  if not env then return nil end
  local v = env.classIndex
  if type(v) ~= "number" then v = env.class end
  if type(v) == "number" and Rules.CLASSES[v] then return v end
  return nil
end

-- Does a set hold an index? Accepts {[i] = true}, an array of indices, or a raw Questie mask number.
-- nil / empty set / mask 0 means "no restriction" and is answered by the caller.
local function hasBit(mask, b) return floor(mask / b) % 2 == 1 end

function Rules.inSet(set, index, list)
  if type(set) == "number" then
    local r = list[index]
    return r ~= nil and hasBit(set, r.bit)
  end
  if set[index] == true then return true end
  for _, v in ipairs(set) do if v == index then return true end end
  return false
end

local function emptySet(set)
  if set == nil then return true end
  if type(set) == "number" then return set == 0 end
  if type(set) ~= "table" then return true end
  return next(set) == nil
end
Rules.emptySet = emptySet

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
Rules.list = list

-- Name of another quest for "why" lines. With no faction ("A" | "H") the two factions' names are both given when
-- they differ ("Alliance name / Horde name"): the Alliance view alone would be a guess (review R14).
function Rules.questName(id, side)
  local DB = NS.DB
  if side ~= "A" and side ~= "H" then
    local a = DB and DB.quest and DB.quest(id, "A")
    local h = DB and DB.quest and DB.quest(id, "H")
    local an, hn = a and a.name, h and h.name
    if an and hn and an ~= hn then return an .. " / " .. hn end
    return an or hn or ("quest " .. tostring(id))
  end
  local q = DB and DB.quest and DB.quest(id, side)
  return (q and q.name) or ("quest " .. tostring(id))
end

-- Is the quest in the data at all (for this side, or either side)? A prerequisite the data lacks is named as such.
function Rules.known(id, side)
  local DB = NS.DB
  if not (DB and DB.quest) then return true end      -- no data layer: nothing to say
  if DB.quest(id, side == "H" and "H" or "A") then return true end
  return DB.quest(id, side == "H" and "A" or "H") ~= nil
end
Rules.MISSING = "a quest Candle has no data for"

-- A quest's name with the tag that tells it apart from same-named quests (Model.taggedName, looked up at call time:
-- Rules is loaded before Model). The tag lookup can ask Rules.state again (Model.distinct hides race and class
-- variants), so while one is running, inner calls give the plain name: no loop, and the inner text is never shown.
-- No faction known: the plain name of both factions (Rules.questName). A quest the data lacks: Rules.MISSING.
local naming = 0
function Rules.tagged(id, env)
  local side = type(env) == "table" and env.side or nil
  if not Rules.known(id, side) then return Rules.MISSING .. " (quest " .. tostring(id) .. ")" end
  local M = NS.Model
  if naming == 0 and (side == "A" or side == "H") and type(M) == "table" and type(M.taggedName) == "function" then
    naming = naming + 1
    local ok, full = pcall(M.taggedName, id, env)
    naming = naming - 1
    if ok and type(full) == "string" then return full end
  end
  return Rules.questName(id, side)
end
function Rules.naming() return naming > 0 end

local function factionName(id)
  local DB = NS.DB
  if DB and type(DB.faction) == "function" then
    local ok, n = pcall(DB.faction, id)
    if ok and n then return n end
  end
  if DB and type(DB.factions) == "table" and DB.factions[id] then return DB.factions[id] end
  return "faction " .. tostring(id)
end
Rules.factionName = factionName

local function skillName(id)
  local DB = NS.DB
  if DB and type(DB.skillName) == "function" then
    local ok, n = pcall(DB.skillName, id)
    if ok and n then return n end
  end
  return "skill " .. tostring(id)
end
Rules.skillName = skillName

local function anA(word)
  if word:match("^[AEIOUaeiou]") then return "an " .. word end
  return "a " .. word
end

-- env helpers: true / false / nil (= not known)
local function isDone(env, id)
  if type(env.done) ~= "table" then return nil end
  if env.doneSrc == "session" and not env.done[id] then return nil end
  return env.done[id] == true
end
local function inLog(env, id)
  if type(env.log) ~= "table" then return nil end
  return env.log[id] ~= nil
end
local function negate(v) if v == nil then return nil end return not v end
Rules.negate = negate

local function doneOrLog(env, id)
  local d, l = isDone(env, id), inLog(env, id)
  if d or l then return true end
  if d == nil or l == nil then return nil end
  return false
end
Rules.isDone, Rules.inLog = isDone, inLog

local function askFn(fn, id)
  if type(fn) ~= "function" then return nil end
  local ok, r = pcall(fn, id)
  if not ok then return nil end
  if r == true or r == false then return r end
  return nil
end

-- One reason: { kind, ok = true|false|nil, text, quest = id, quests = {ids}, need, have, effect, soft }
--   effect: what a definite failure means: "never" | "lost" | "locked" | "level" (locked, may be "soon").
--   soft = true: shown in the checklist, never changes the state.
local function add(out, r) out[#out + 1] = r; return r end
-- A reason whose text names other quests gets it when it is first read (review LG7): naming a quest goes through
-- Model.taggedName, whose name index is built over the whole data on its first question, and Rules.state never
-- reads a text. `fn` makes the text; it runs once, on the first read of r.text, and the value is then kept in r.
-- The text says what the env said when the reasons were made (fn reads only values worked out then, and env).
local textOf = setmetatable({}, { __mode = "k" })
local LAZY = { __index = function(r, k)
  if k ~= "text" then return nil end
  local fn = textOf[r]
  if not fn then return nil end
  textOf[r] = nil
  local ok, t = pcall(fn)
  if not ok or type(t) ~= "string" then t = "?" end
  rawset(r, "text", t)
  return t
end }
local function addLazy(out, r, fn)
  textOf[r] = fn
  out[#out + 1] = setmetatable(r, LAZY)
  return r
end
function Rules.lazyText(r) return textOf[r] ~= nil end   -- tests: is this reason's text still to be made?
local inner = false   -- true while a lead-in's own state is being asked (one level deep only)

-- Rules.reasons(q, env) -> reasons (the whole checklist, passed ones included)
function Rules.reasons(q, env)
  local out = {}
  local side = env.side
  local qs = q.side
  local function name(id) return Rules.tagged(id, env) end

  -- faction
  if qs == "A" or qs == "H" then
    local who = qs == "A" and "Alliance" or "Horde"
    local ok
    if side == "A" or side == "H" then ok = (side == qs) end
    add(out, { kind = "side", effect = "never", ok = ok, need = qs, have = side,
      text = ok == nil and (who .. " only: your faction is not known") or (who .. " only") })
  end

  -- race
  if not emptySet(q.races) then
    local ri = Rules.raceIndex(env)
    local ok
    if ri then ok = Rules.inSet(q.races, ri, Rules.RACES) end
    local nm = ri and Rules.RACES[ri] and Rules.RACES[ri].name
    local text
    if ok == nil then text = "Race restricted: your race is not known"
    elseif ok then text = "Race: " .. nm
    else text = "Not for " .. anA(nm or "your race") end
    add(out, { kind = "race", effect = "never", ok = ok, need = q.races, have = ri, text = text })
  end

  -- class
  if not emptySet(q.classes) then
    local ci = Rules.classIndex(env)
    local ok
    if ci then ok = Rules.inSet(q.classes, ci, Rules.CLASSES) end
    local nm = ci and Rules.CLASSES[ci] and Rules.CLASSES[ci].name
    local text
    if ok == nil then text = "Class restricted: your class is not known"
    elseif ok then text = "Class: " .. nm
    else text = "Not for " .. anA(nm or "your class") end
    add(out, { kind = "class", effect = "never", ok = ok, need = q.classes, have = ci, text = text })
  end

  -- level needed
  local lv = env.level
  if type(q.minLevel) == "number" and q.minLevel > 0 then
    local ok
    if type(lv) == "number" then ok = lv >= q.minLevel end
    add(out, { kind = "level", effect = "level", ok = ok, need = q.minLevel, have = lv,
      text = ok == nil and ("Level " .. q.minLevel .. ": your level is not known") or ("Level " .. q.minLevel) })
  elseif q.minLevel == nil then
    add(out, { kind = "level", ok = nil, soft = not q.new, text = "Level needed: not recorded" })
  end

  -- most level (lost once passed)
  if type(q.maxLevel) == "number" and q.maxLevel > 0 then
    local ok
    if type(lv) == "number" then ok = lv <= q.maxLevel end
    add(out, { kind = "maxLevel", effect = "lost", ok = ok, need = q.maxLevel, have = lv,
      text = ok == false and ("Locked out: only up to level " .. q.maxLevel) or ("Up to level " .. q.maxLevel) })
  end

  -- preAll (preQuestGroup): every one done. Ported from Questie's IsPreQuestGroupFulfilled: a prerequisite that
  -- is not done still counts when one of ITS exclusive quests is done; a negative id skips that check. Questie
  -- judges the group only when the quest has no "one of" list (preQuestSingle): then these lines are soft.
  -- A prerequisite that is not done and one of whose own exclusive quests IS done can never be done any more
  -- (the other branch was taken). Questie's verbose check (IsDoableVerbose, the one "one of" prerequisite case)
  -- names this; Candle reads it as "gone for good" (effect "lost") wherever the prerequisite cannot be replaced.
  local function closedBy(pid)
    local DB = NS.DB
    local pq = DB and DB.quest and DB.quest(pid, side)
    for _, ex in ipairs(list(pq and pq.exclusive)) do
      if isDone(env, ex) then return ex end
    end
    return nil
  end

  local hasAny = #list(q.preAny) > 0
  for _, raw in ipairs(list(q.preAll)) do
    local id = math.abs(raw)
    local ok = isDone(env, id)
    local via, gone
    if ok == false then
      local ex = closedBy(id)
      if ex and raw > 0 then ok = true; via = ex
      elseif ex then gone = ex end      -- a negative id: the alternative does not count, so it is lost
    end
    addLazy(out, { kind = "preAll", effect = gone and "lost" or "locked", ok = ok, quest = id, via = via,
      soft = hasAny or nil, missing = (not Rules.known(id, side)) or nil }, function()
      local text = (ok == false and "Do first: " or "Done first: ") .. name(id)
      if via then text = text .. " (you did its alternative " .. name(via) .. ")" end
      if gone then text = "Locked out: needs " .. name(id) .. ", but you did " .. name(gone) end
      if hasAny then text = text .. " (not judged: the \"one of\" list decides)" end
      return text
    end)
  end

  -- preAny: at least one done. Every alternative closed by its own exclusive quest = lost.
  local any = list(q.preAny)
  if #any > 0 then
    local ok, unknown = false, false
    local closed, lastBy, missing = 0, nil, 0
    for _, id in ipairs(any) do
      if not Rules.known(id, side) then missing = missing + 1 end
      local d = isDone(env, id)
      if d then ok = true elseif d == nil then unknown = true
      else
        local ex = closedBy(id)
        if ex then closed = closed + 1; lastBy = ex end
      end
    end
    if not ok and unknown then ok = nil end
    local lost = ok == false and closed == #any
    addLazy(out, { kind = "preAny", effect = lost and "lost" or "locked", ok = ok, quests = any, quest = any[1],
      missing = (missing == #any) or nil }, function()
      local names = {}
      for _, id in ipairs(any) do names[#names + 1] = name(id) end
      if lost then
        return (#any == 1 and "Locked out: needs " or "Locked out: needs one of ") .. table.concat(names, " or ")
          .. ", but you did " .. name(lastBy)
      end
      return (ok == false and "Do one of: " or "One of: ") .. table.concat(names, " or ")
    end)
  end

  -- startingWith (availableStartingWith, field 34): "Quest that must be active or completed for this quest to
  -- become available" (questMeta.lua); Questie: not done and not in the log = not available.
  local sw = list(q.startingWith)
  if #sw > 0 then
    local ok, unknown = false, false
    local missing = 0
    for _, id in ipairs(sw) do
      if not Rules.known(id, side) then missing = missing + 1 end
      local d = doneOrLog(env, id)
      if d then ok = true elseif d == nil then unknown = true end
    end
    if not ok and unknown then ok = nil end
    addLazy(out, { kind = "startingWith", effect = "locked", ok = ok, quests = sw, quest = sw[1],
      missing = (missing == #sw) or nil }, function()
      local names = {}
      for _, id in ipairs(sw) do names[#names + 1] = name(id) end
      return (ok == false and "Opens once you have taken: " or "Opened by: ") .. table.concat(names, " or ")
    end)
  end

  -- parent: must be in the log. Questie only says "not doable" while it is not; Candle adds: a parent that is
  -- done and cannot be taken again (not repeatable) can never be in the log again, so this one is lost.
  if type(q.parent) == "number" and q.parent ~= 0 then
    local pid = q.parent
    local ok = inLog(env, pid)
    local effect = "locked"
    if ok == false and isDone(env, pid) then
      local DB = NS.DB
      local pq = DB and DB.quest and DB.quest(pid, side)
      local L = NS.Labels
      local again = pq == nil or (L and type(L.isRepeatable) == "function" and L.isRepeatable(pq))
        or (type(pq.special) == "number" and pq.special % 2 == 1)
      if not again then effect = "lost" end
    end
    addLazy(out, { kind = "parent", effect = effect, ok = ok, quest = pid,
      missing = (not Rules.known(pid, side)) or nil }, function()
      if effect == "lost" then return "Locked out: " .. name(pid) .. " is done (it had to be in your log)" end
      return (ok == false and "Have in your log: " or "In your log: ") .. name(pid)
    end)
  end

  -- "you did X" when X is done, "you took X" when it is only in the log
  local function outText(id)
    return (isDone(env, id) and "Locked out: you did " or "Locked out: you took ") .. name(id)
  end

  -- next in chain: done or in the log = this one is gone
  if type(q.next) == "number" and q.next ~= 0 then
    local ok, nid = negate(doneOrLog(env, q.next)), q.next
    addLazy(out, { kind = "next", effect = "lost", ok = ok, quest = nid }, function()
      return ok == false and outText(nid) or ("Gone once you take " .. name(nid))
    end)
  end

  -- breadcrumb (lead-in): its target done or in the log = this one is gone. Nothing else about the target counts
  -- (a target that is itself locked or lost leaves the lead-in as it is), as in Questie.
  if type(q.breadcrumbFor) == "number" and q.breadcrumbFor ~= 0 then
    local ok, bid = negate(doneOrLog(env, q.breadcrumbFor)), q.breadcrumbFor
    addLazy(out, { kind = "breadcrumbFor", effect = "lost", ok = ok, quest = bid }, function()
      return ok == false and outText(bid) or ("Leads to " .. name(bid) .. ": gone once you take it")
    end)
  end

  -- exclusive: one done = lost; one only in the log = locked (abandon it to take this)
  for _, id in ipairs(list(q.exclusive)) do
    local d, l = isDone(env, id), inLog(env, id)
    if d then
      addLazy(out, { kind = "exclusive", effect = "lost", ok = false, quest = id },
        function() return "Locked out: you did " .. name(id) end)
    elseif l then
      addLazy(out, { kind = "exclusive", effect = "locked", ok = false, quest = id },
        function() return "Not while " .. name(id) .. " is in your log" end)
    else
      local ok = true
      if d == nil or l == nil then ok = nil end
      addLazy(out, { kind = "exclusive", effect = "lost", ok = ok, quest = id },
        function() return "Choice: not with " .. name(id) end)
    end
  end

  -- untilDone (availableUntilCompleted, 33): "Quest that must remain uncompleted for this quest to stay
  -- available"; Questie: completed = not available. Done = gone for good.
  for _, id in ipairs(list(q.untilDone)) do
    local d = isDone(env, id)
    addLazy(out, { kind = "untilDone", effect = "lost", ok = negate(d), quest = id }, function()
      return d and ("Locked out: you did " .. name(id)) or ("Gone once you have done " .. name(id))
    end)
  end

  -- disabledBy (disabledByQuest, 36): "Quest that temporarily disables this quest while active"; Questie: in the
  -- log = not available. Done does not matter. So it locks (until that quest leaves the log), never loses.
  for _, id in ipairs(list(q.disabledBy)) do
    local l = inLog(env, id)
    addLazy(out, { kind = "disabledBy", effect = "locked", ok = negate(l), quest = id }, function()
      return "Not while " .. name(id) .. " is in your log" .. (l and "" or " (it is not)")
    end)
  end

  -- skill
  local function skillReason(kind, pair)
    if type(pair) ~= "table" then return end
    local id, need = pair[1], pair[2] or 0
    if type(id) ~= "number" or id == 0 then return end
    local ok, have
    if type(env.skill) == "table" then
      have = env.skill[id]
      -- env.skillAll == false: the game's list may be incomplete (a folded header), so a skill it lacks is not known
      if have == nil and env.skillAll ~= false then have = 0 end
      if type(have) == "number" then ok = have >= need end
    end
    add(out, { kind = kind, effect = "locked", ok = ok, need = need, have = have, skillId = id,
      text = skillName(id) .. " " .. need .. (ok == nil and ": your skill is not known" or "") })
  end
  skillReason("skill", q.skill)

  -- ranks (requiredRanks, 35): "Alternative profession rank requirements as {{skillId, value}, ...}": one pair
  -- met is enough. Questie's HasProfessionAndRankLevel (not read) also handles negative values ("wrong profession
  -- rank"); Candle does not know that rule, so a negative value is judged "not known".
  local ranks = list(q.ranks)
  if #ranks > 0 then
    local ok, unknown, names = false, false, {}
    for _, pair in ipairs(ranks) do
      local id, need = pair[1], pair[2] or 0
      if type(id) == "number" and id ~= 0 then
        names[#names + 1] = skillName(id) .. " " .. math.abs(need)
        local have = type(env.skill) == "table" and env.skill[id] or nil
        if have == nil and type(env.skill) == "table" and env.skillAll ~= false then have = 0 end
        if need < 0 or type(have) ~= "number" then unknown = true
        elseif have >= need then ok = true end
      end
    end
    if #names > 0 then
      if not ok and unknown then ok = nil end
      add(out, { kind = "ranks", effect = "locked", ok = ok, need = ranks,
        text = "One of: " .. table.concat(names, " or ") .. (ok == nil and " (not known)" or "") })
    end
  end

  -- reputation: min = at least the value, max = below it
  local function repReason(kind, pair)
    if type(pair) ~= "table" then return end
    local id, val = pair[1], pair[2]
    if type(id) ~= "number" or id == 0 or type(val) ~= "number" then return end
    local ok, have
    -- tell the game adapter which values a requirement compares against (it then re-reads a reputation only
    -- when one of these answers changed: review R9)
    if type(env.repNote) == "function" then pcall(env.repNote, id, val) end
    if type(env.rep) == "table" and type(env.rep[id]) == "number" then
      have = env.rep[id]
      if kind == "minRep" then ok = have >= val else ok = have < val end
    end
    local nm = factionName(id)
    local text = kind == "minRep" and ("Reputation with " .. nm .. ": at least " .. val)
      or ("Reputation with " .. nm .. ": below " .. val)
    if ok == nil then text = text .. " (yours is not known)" end
    add(out, { kind = kind, effect = "locked", ok = ok, need = val, have = have, text = text })
  end
  repReason("minRep", q.minRep)
  repReason("maxRep", q.maxRep)

  -- spell: positive = must know it, negative = must not know it
  if type(q.spell) == "number" and q.spell ~= 0 then
    local id = math.abs(q.spell)
    local knows = askFn(env.spell, id)
    local ok
    if knows ~= nil then
      if q.spell > 0 then ok = knows else ok = not knows end
    end
    add(out, { kind = "spell", effect = "locked", ok = ok, need = q.spell,
      text = (q.spell > 0 and "Must know spell " or "Must not know spell ") .. id
        .. (ok == nil and ": not known" or "") })
  end

  -- profession specialization (Questie judges only a value above 0)
  if type(q.spec) == "number" and q.spec > 0 then
    local ok = askFn(env.spec, q.spec)
    add(out, { kind = "spec", effect = "locked", ok = ok, need = q.spec,
      text = "Specialization " .. q.spec .. (ok == nil and ": not known" or "") })
  end

  -- new in Forever without level needed or giver: requirements not known
  if q.new then
    local st = q.starts or {}
    local hasStarter = #list(st.npc) + #list(st.object) + #list(st.item) > 0
    if not hasStarter then
      add(out, { kind = "starter", ok = nil, text = "Who gives it: not recorded" })
    end
  end

  -- breadcrumbs that lead here: Questie hides this quest while one of them is in the log (turn that one in
  -- and this one is offered). In the log = locked; otherwise only a warning.
  -- A lead-in that is done is ticked; one this character can never take or has lost is left out (no warning to
  -- give); otherwise the warning. Its own state is asked one level deep only (inner), so a loop cannot recurse.
  for _, id in ipairs(list(q.breadcrumbs)) do
    if inLog(env, id) then
      addLazy(out, { kind = "breadcrumbActive", effect = "locked", ok = false, quest = id },
        function() return "Turn in " .. name(id) .. " first: it leads here" end)
    elseif isDone(env, id) then
      addLazy(out, { kind = "breadcrumbDone", soft = true, ok = true, quest = id },
        function() return "Lead-in done: " .. name(id) end)
    else
      local bs
      if not inner then
        local DB = NS.DB
        local bq = DB and DB.quest and DB.quest(id, side)
        if bq then
          inner = true
          local fine, s = pcall(Rules.state, bq, env)
          inner = false
          if fine then bs = s end
        end
      end
      if bs ~= "never" and bs ~= "lost" then
        addLazy(out, { kind = "breadcrumb", soft = true, ok = nil, quest = id },
          function() return "Breadcrumb: " .. name(id) .. " leads here (take it first or lose it)" end)
      end
    end
  end
  for _, id in ipairs(list(q.suggest)) do
    addLazy(out, { kind = "suggest", soft = true, ok = nil, quest = id },
      function() return "May need " .. name(id) end)
  end
  return out
end

local function hasPrereqField(q)
  for _, f in ipairs({ "preAll", "preAny", "parent", "startingWith", "exclusive", "breadcrumbFor",
                        "disabledBy", "untilDone" }) do
    local v = q[f]
    if type(v) == "number" and v ~= 0 then return true end
    if type(v) == "table" and #v > 0 then return true end
  end
  return false
end

-- Rules.state(q, env) -> state, reasons
--   reasons carries flags: reasons.ignored (mark "ignore"), reasons.noPrereq (new quest, none recorded: "~"),
--   reasons.fails / reasons.unknowns (the deciding lists), reasons.soonBy (levels to go).
function Rules.state(q, env)
  env = env or {}
  local id = q.id
  local reasons = Rules.reasons(q, env)
  local mark = type(env.mark) == "table" and env.mark[id] or nil
  reasons.ignored = mark == "ignore"
  reasons.noPrereq = (q.new and not hasPrereqField(q)) or nil

  -- the log first (review R2): a quest in the log is in the log whatever else is true (a repeatable quest done
  -- before and taken again, a hand mark of done). "failed" is still in the log: active, flagged (R18).
  local lg = type(env.log) == "table" and env.log[id] or nil
  if lg == "ready" then return "ready", reasons end
  if lg then
    if lg == "failed" then reasons.failed = true end
    return "active", reasons
  end
  -- the game wins (wave C review L4): a done mark counts only while the game's own completed list has not answered
  local gameSays = env.doneSrc == "game" or env.doneSrc == "flag"
  if isDone(env, id) or (mark == "done" and not gameSays) then return "done", reasons end
  if mark == "done" then reasons.markOverruled = true end

  local fails, unknowns = {}, {}
  local never, lost, locked, levelFail = false, false, false, nil
  for _, r in ipairs(reasons) do
    if not r.soft then
      if r.ok == false then
        fails[#fails + 1] = r
        if r.effect == "never" then never = true
        elseif r.effect == "lost" then lost = true
        elseif r.effect == "level" then levelFail = r
        else locked = true end
      elseif r.ok == nil then
        unknowns[#unknowns + 1] = r
      end
    end
  end
  reasons.fails, reasons.unknowns = fails, unknowns

  if never then return "never", reasons end
  if lost then return "lost", reasons end
  if levelFail and not locked then
    local gap = levelFail.need - (levelFail.have or 0)
    reasons.soonBy = gap
    local soon = type(env.soon) == "number" and env.soon or 3
    if gap <= soon then return "soon", reasons end
    return "locked", reasons
  end
  if locked or levelFail then return "locked", reasons end
  if #unknowns > 0 then return "unknown", reasons end
  return "open", reasons
end

local function positive(n)
  if type(n) == "number" and n > 0 and n % 1 == 0 then return n end
end

local function answer(fn, ...)
  if type(fn) == "function" then
    local ok, value = pcall(fn, ...)
    if ok then return value end
  end
end

-- The level number's colour, the level to print and the grey verdict (nil when unknown). A quest's minimum
-- is an eligibility condition only. The log's ID lookup and the level comparison are separate on Forever.
function Rules.difficulty(q, env)
  env = env or {}
  local id = positive(q.id)
  local live = env.mine ~= false
  local key = live and id and answer(env.questDifficulty, id)
  local li = live and id and type(env.logInfo) == "table" and env.logInfo[id]
  if type(li) ~= "table" then li = nil end
  local lv = positive(li and li.difficultyLevel) or (live and id and positive(answer(env.questLevel, id)))
    or positive(li and li.level) or q.level
  if not key and live and positive(lv) then
    local scaling = (li and li.isScaling) or q.level == -1
    key = answer(env.levelDifficulty, lv, scaling)
  end
  if key then return key, lv, key == "grey" end

  -- No native colour. Keep the old approximation for offline characters and the creature tab (which
  -- deliberately supplies no quest lookups). A range beats IsQuestTrivial here only, per P2-045.
  local pl = (live and positive(env.effectiveLevel)) or env.level
  local grey
  if positive(lv) and positive(pl) and type(env.trivial) == "number" then
    grey = lv < pl - env.trivial
  elseif live and id then
    grey = askFn(env.isTrivial, id)
  end
  if grey then return "grey", lv, true end
  local d = positive(pl) and positive(lv) and lv - pl or 0
  return d >= 5 and "red" or d >= 3 and "orange" or d >= -2 and "yellow" or "green", lv, grey
end

function Rules.isGrey(q, env)
  local _, _, grey = Rules.difficulty(q, env)
  return grey
end

-- Does the game tell us what is grey? (else the page footer says it did not report its grey range)
function Rules.greyKnown(env)
  return type(env.questDifficulty) == "function" or type(env.levelDifficulty) == "function"
    or type(env.isTrivial) == "function" or type(env.trivial) == "number"
end

-- Rules.colour(q, env, state) -> status colour key, hard, and for open quests the level and its own colour
--   "dim" done, "gold" ready, "white" active, "red" never/lost/locked/soon, "amber" unknown,
--   open: "grey" | "green" | "yellow" | "orange" (hard = red difficulty, orange with the "hard" label)
function Rules.colour(q, env, state)
  env = env or {}
  state = state or Rules.state(q, env)
  if state == "done" then return "dim" end
  if state == "ready" then return "gold" end
  if state == "active" then return "white" end
  if state == "never" or state == "lost" or state == "locked" or state == "soon" then return "red" end
  if state == "unknown" then return "amber" end
  local key, level = Rules.difficulty(q, env)
  -- Orange + Hard on an offer remains distinct from its red level number.
  return key == "red" and "orange" or key, key == "red", level, key
end

Rules.STATE_TEXT = {
  done = "Done", ready = "Ready to turn in", active = "In your log", never = "Not for you",
  lost = "Locked out", soon = "Soon", locked = "Locked", unknown = "Requirements not known", open = "Can take",
}

-- One line for the state: "Locked out: you did X", "Level 22 (2 to go)", "Can take", ...
function Rules.stateLine(q, env, state, reasons)
  if not state then state, reasons = Rules.state(q, env) end
  if state == "active" and reasons and reasons.failed then return "Failed" end
  if state == "soon" then
    return "Soon: level " .. tostring(q.minLevel) .. " (" .. tostring(reasons.soonBy) .. " to go)"
  end
  if state == "never" or state == "lost" or state == "locked" then
    -- the first failure that decided the state ("lost" names the lock-out, not a level also missing)
    local want = state == "never" and "never" or (state == "lost" and "lost") or nil
    local first
    for _, f in ipairs(reasons.fails or {}) do
      if want == nil or f.effect == want then first = f; break end
    end
    first = first or (reasons.fails and reasons.fails[1])
    if first then return first.text end
  end
  if state == "unknown" then return "Requirements not known" end
  return Rules.STATE_TEXT[state] or state
end
