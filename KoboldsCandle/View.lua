-- Kobold's Candle: what the rebuilt window shows for one character (PLAN.md section 7, 2026-11-18: the game's
-- colours, symbols for the rest). Logic layer: plain Lua 5.1, no game call, no frame, nothing saved. Every quest is
-- judged by the existing rules (Rules.state, Rules.colour's difficulty thresholds, Labels.of, Chains.of,
-- Model.distinct / Model.taggedName, Model.hubs); this file only maps them to a mark, a colour, kind symbols, the
-- list's sections and the map's markers. notes/view.md has the contract and the decisions taken.
--
--   View.MARKS / View.COLOURS                 the values a mark and a colour can take
--   View.mark(q, env [, state, reasons])      -> one quest for this character (mark, colour, diff, hard, need, why ...)
--   View.kinds(q, env)                        -> kind symbols, most telling first (ALL of them; the UI draws two)
--   View.chain(q, env)                        -> { index, count, name, key, text = "2/7" } | nil
--   View.objectives(q, env)                   -> one line per objective with how many you have (never cached)
--   View.rows(zoneKey, env [, opts])          -> sections, info      (opts.all, opts.find)
--   View.count(zoneKey, env)                  -> info alone (the counts), from the same cached build
--   View.groups(rows)                         -> the elsewhere rows cut into zone groups (notes/view.md 9)
--   View.logGroups(rows)                      -> "In your log" cut by where the ready quests are handed in (view.md 11)
--   View.areas(rows, zoneKey, env [, at])     -> "You can take" cut by area (Model.hubs), nearest first when `at`;
--                                                then "Well above your level", then "Low level" (LIST3, view.md 12)
--   View.band(row), View.closeness(row, env)  -> the order of "You can take": 0 for you / 1 well above / 2 grey, and
--                                                how far the quest's level is from the character's
--   View.todo(q, env)                         -> what is left to do of a quest in progress, in a few words (never cached)
--   View.markers(zoneKey, env [, opts])       -> map markers, least useful first (opts.merge = map units,
--                                                opts.unsure = true adds the "Might be for you" quests)
--   View.reset()                              drop every cached list (also run by Model.clearCache / resetHubs)
--
-- Results are cached per env table and NS.envVersion() (as Model does), per zone and options; the tables returned
-- are shared: a caller must not change them. The cache is dropped by View.reset(), which runs whenever
-- Model.clearCache() or Model.resetHubs() runs (DB.refresh calls the latter; DB.refreshHubs, which changes only hub
-- names, leaves the lists alone). Objective progress and bag counts do not move the env version: the one answer of
-- a list that reads them (a log quest of another zone with an objective still open on this map, review LG2) is
-- checked again on every call, and the zone is built again when it changed. Game.lua moves env.map in place by
-- design: nothing here reads it. Any other change made to an env table in place needs View.reset().
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local View = {}
NS.View = View

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local sort, concat = table.sort, table.concat

View.MARKS = { "turnin", "take", "progress", "lock" }       -- and "done", "never" for rows outside the default view
View.COLOURS = { "grey", "green", "yellow", "orange", "blue", "red" }

-- Section keys and titles, in the order the list shows them.
View.SECTIONS = {
  { key = "log", title = "In your log" },
  { key = "elsewhere", title = "In your log, elsewhere" },
  { key = "take", title = "You can take" },
  { key = "unsure", title = "Might be for you" },       -- requirements Candle cannot judge (review R5)
  { key = "notyet", title = "Not yet" },
  { key = "other", title = "Done or not for you" },
}
local TITLE = {}
for _, s in ipairs(View.SECTIONS) do TITLE[s.key] = s.title end

-- Kind symbols, most telling first.
View.KIND_ORDER = { "raid", "dungeon", "elite", "group", "pvp", "class", "profession" }

-- The skill lines quests ask for (PLAN.md section 7, "The game's own icons for the symbols"): a profession
-- category is matched to one of these by the skill's name.
View.SKILLS = { 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 129 }

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function DB() return NS.DB end
local function Q(id, side) local d = DB(); return d and d.quest and d.quest(id, side) or nil end
local function Z(key, side) local d = DB(); return d and d.zone and d.zone(key, side) or nil end

-- ---------------------------------------------------------------- cache
local cache = setmetatable({}, { __mode = "k" })
function View.reset() cache = setmetatable({}, { __mode = "k" }) end

local function envVersion()
  if type(NS.envVersion) == "function" then
    local ok, v = pcall(NS.envVersion)
    if ok and v ~= nil then return v end
  end
  return 0
end

local wireDB      -- below
local function cached(env, key, fn)
  wireDB()
  local ver = envVersion()
  local c = cache[env]
  if not c or c.ver ~= ver then c = { ver = ver }; cache[env] = c end
  local v = c[key]
  if v == nil then v = fn(); c[key] = v end
  return v
end

-- Model's resets drop this cache too (wrapped once; Model's own behaviour is unchanged). Each drop means "something
-- a list depends on changed" (review R9): a quest record (DB.refresh -> Model.resetHubs), the data (clearCache).
-- DB.refreshHubs changes only the hub names (a sub-zone text read at an NPC), which no row or marker carries: while
-- it runs, Model.resetHubs leaves this cache alone. View.resets counts the drops (tests).
View.resets = 0
View.hubGen = 0                      -- moves when only hub names changed (DB.refreshHubs): View.areas names them again
local hubNamesOnly = false
do
  local M = NS.Model
  if type(M) == "table" and not M.viewWired then
    for _, name in ipairs({ "clearCache", "resetHubs" }) do
      local orig = M[name]
      if type(orig) == "function" then
        M[name] = function(...)
          if not (hubNamesOnly and name == "resetHubs") then View.resets = View.resets + 1; View.reset()
          else View.hubGen = View.hubGen + 1 end           -- only the area names (View.areas) are read again
          return orig(...)
        end
      end
    end
    M.viewWired = true
  end
end
-- DB.refreshHubs is wrapped on the first list asked for (DB.lua is loaded first in the game; a test may set NS.DB
-- after loading View).
local wiredDB = nil
wireDB = function()
  local D = NS.DB
  if type(D) ~= "table" or D == wiredDB then return end
  wiredDB = D
  local orig = D.refreshHubs
  if type(orig) ~= "function" then return end
  D.refreshHubs = function(...)
    hubNamesOnly = true
    local ok, r = pcall(orig, ...)
    hubNamesOnly = false
    if not ok then error(r, 0) end
    return r
  end
end

-- ---------------------------------------------------------------- names
-- While a list is built: the names its rows carry ({ [id] = "Name (tag)" }), so a lock's "why" names an earlier
-- quest exactly as its own row in the same list does (and skips Model.taggedName's search of the whole data).
local listNames = nil

local function taggedName(id, env)
  if listNames and listNames[id] then return listNames[id] end
  local M = NS.Model
  if M and type(M.taggedName) == "function" then
    local ok, n = pcall(M.taggedName, id, env)
    if ok and type(n) == "string" then return n end
  end
  local R = NS.Rules
  return R and R.questName(id, env and env.side) or ("quest " .. tostring(id))
end

local function isRepeatable(q)
  local L = NS.Labels
  return L and type(L.isRepeatable) == "function" and L.isRepeatable(q) or false
end

-- ---------------------------------------------------------------- one quest
-- The first thing in the way, in a few words. `fails` is Rules.state's reasons.fails (definite failures, in the
-- order Rules.reasons lists them); a failing level always comes first.
local MISSING_WHY = "Needs a quest Candle has no data for"

local function whyOf(fails, env)
  local R = NS.Rules
  local level
  for _, r in ipairs(fails) do if r.kind == "level" then level = r end end
  if level then return "Needs level " .. tostring(level.need) end
  local r = fails[1]
  if not r then return nil end
  local k = r.kind
  -- a prerequisite the data lacks (review R20): said so, not named as an ordinary lock
  if r.missing and (k == "preAll" or k == "preAny" or k == "startingWith" or k == "parent") then return MISSING_WHY end
  if k == "preAll" then return "After: " .. taggedName(r.quest, env) end
  if k == "preAny" then
    local first
    for _, id in ipairs(list(r.quests)) do
      if not (type(env.done) == "table" and env.done[id]) then first = id; break end
    end
    return "After: " .. taggedName(first or r.quest, env)
  end
  if k == "startingWith" then
    -- up to three of the quests that open it (any one is enough), "(+N more)" past that (review R20)
    local names, ids = {}, list(r.quests)
    if #ids == 0 then ids = { r.quest } end
    for i = 1, math.min(3, #ids) do names[#names + 1] = taggedName(ids[i], env) end
    local more = #ids > 3 and (" (+" .. (#ids - 3) .. " more)") or ""
    return "After taking: " .. concat(names, " or ") .. more
  end
  if k == "parent" then return "Take first: " .. taggedName(r.quest, env) end
  -- an exclusive quest under "Not yet" is always the in-the-log case (done is "lost"): it must leave the log (R20)
  if k == "exclusive" then return "Not while in your log: " .. taggedName(r.quest, env) end
  if k == "disabledBy" then return "Not while: " .. taggedName(r.quest, env) end
  if k == "breadcrumbActive" then return "Turn in first: " .. taggedName(r.quest, env) end
  if k == "skill" then return "Needs " .. tostring(r.text) end      -- Rules' text: "<skill name> <value>"
  if k == "ranks" then
    for _, pair in ipairs(list(r.need)) do
      if type(pair) == "table" and type(pair[1]) == "number" and (pair[2] or 0) > 0 then
        return "Needs " .. (R and R.skillName(pair[1]) or ("skill " .. pair[1])) .. " " .. pair[2]
      end
    end
    return r.text
  end
  if k == "minRep" or k == "maxRep" then
    local fac = r.text and r.text:match("^Reputation with (.-): ") or "a faction"
    if k == "minRep" then return "Needs " .. fac .. " " .. tostring(r.need) end
    return "Needs " .. fac .. " below " .. tostring(r.need)
  end
  if k == "spell" then
    return (type(r.need) == "number" and r.need < 0) and "Must not know a spell" or "Needs a spell"
  end
  if k == "spec" then return "Needs a specialization" end
  return r.text
end

-- Why a quest is "Might be for you": the first requirement Candle cannot judge, in a few words (review R5).
local function unsureOf(unknowns, env)
  local R = NS.Rules
  local r = unknowns and unknowns[1]
  if not r then return nil end
  local k = r.kind
  if k == "skill" and type(r.need) == "number" then
    local nm = (R and r.skillId and R.skillName(r.skillId)) or "a profession"
    return "Needs " .. nm .. " " .. r.need .. ": not checked"
  end
  if k == "ranks" then
    for _, pair in ipairs(list(r.need)) do
      if type(pair) == "table" and type(pair[1]) == "number" then
        return "Needs " .. (R and R.skillName(pair[1]) or ("skill " .. pair[1])) .. " " .. math.abs(pair[2] or 0)
          .. ": not checked"
      end
    end
  end
  if k == "minRep" or k == "maxRep" then
    local fac = r.text and r.text:match("^Reputation with (.-): ") or "a faction"
    return "Needs " .. fac .. (k == "maxRep" and " below " or " ") .. tostring(r.need) .. ": not checked"
  end
  if k == "spell" then
    return ((type(r.need) == "number" and r.need < 0) and "Must not know a spell" or "Needs a spell") .. ": not checked"
  end
  if k == "spec" then return "Needs a specialization: not checked" end
  if k == "starter" then return "Who gives it: not recorded" end
  if k == "level" then return "Level needed: not recorded" end
  if (k == "preAll" or k == "preAny" or k == "startingWith" or k == "parent") and r.quest then
    return "After: " .. taggedName(r.quest, env) .. ": not checked"
  end
  return r.text
end

local RANK = { turnin = 50, take = 40, progress = 20, lock = 10, done = 1, never = 0 }

-- View.mark(q, env [, state, reasons]) -> the quest's mark, colour and section (contract in notes/view.md)
function View.mark(q, env, state, reasons)
  env = type(env) == "table" and env or {}
  local R = NS.Rules
  if not state or not reasons then state, reasons = R.state(q, env) end
  local diff, hard, level, levelColour = R.colour(q, env, "open")
  local out = { state = state, diff = diff, hard = hard and true or nil, level = level, levelColour = levelColour }
  local rep = isRepeatable(q)

  if state == "done" then out.mark, out.section = "done", "other"
  elseif state == "never" or state == "lost" then out.mark, out.section = "never", "other"
  elseif state == "ready" then out.mark, out.section = "turnin", "log"
  elseif state == "active" then out.mark, out.section = "progress", "log"
  elseif state == "locked" or state == "soon" then out.mark, out.section = "lock", "notyet"
  else
    out.mark, out.section = "take", "take"                   -- open; unknown: the take mark, unsure, own section
    if state == "unknown" then
      out.unsure, out.section = true, "unsure"
      out.why = unsureOf(reasons and reasons.unknowns, env)
    end
  end
  if reasons and reasons.failed then out.failed = true end   -- the log says "failed" (review R18)

  out.colour = rep and "blue" or diff
  if out.mark == "lock" then
    local fails = reasons and reasons.fails or {}
    for _, r in ipairs(fails) do
      if r.kind == "level" and r.ok == false then out.need = r.need end
    end
    if out.need then out.colour = "red" end
    out.why = whyOf(fails, env)
  end
  if reasons and reasons.ignored then out.ignored = true end
  -- "Hide this quest" (SHEET, wave C): a hidden quest leaves the list and the map unless "Show done and not for you"
  -- is on; one in the log stays in the log
  if out.ignored and out.section ~= "log" then out.section = "other" end

  -- rank: turnin > take (orange / yellow / green > blue > grey) > progress > lock
  local rank = RANK[out.mark] or 0
  if out.mark == "take" then
    if out.colour == "blue" then rank = rank - 3
    elseif out.colour == "grey" then rank = rank - 6 end
    if out.unsure then rank = rank - 1 end
  elseif out.mark == "lock" then
    if state == "soon" then rank = rank + 1 end
  end
  out.rank = rank
  return out
end

-- ---------------------------------------------------------------- kinds
local function classesOf(q)
  local R = NS.Rules
  local out = {}
  local set = q.classes
  if set == nil or R.emptySet(set) then return out end
  for i in pairs(R.CLASSES) do
    if R.inSet(set, i, R.CLASSES) then out[#out + 1] = i end
  end
  sort(out)
  return out
end

local function categoryName(q)
  if type(q.sort) ~= "number" or q.sort >= 0 then return nil end
  local z = Z("s" .. (-q.sort))
  return z and type(z.name) == "string" and z.name or nil
end

local function skillOf(q)
  if type(q.skill) == "table" and type(q.skill[1]) == "number" and q.skill[1] ~= 0 then return q.skill[1] end
  for _, pair in ipairs(list(q.ranks)) do
    if type(pair) == "table" and type(pair[1]) == "number" and pair[1] ~= 0 then return pair[1] end
  end
  local cat = categoryName(q)
  local d = DB()
  if cat and d and type(d.skillName) == "function" then
    local key = cat:lower()
    for _, id in ipairs(View.SKILLS) do
      local ok, n = pcall(d.skillName, id)
      if ok and type(n) == "string" and n:lower() == key then return id end
    end
  end
  return nil
end

-- View.kinds(q, env) -> { { key, text, tip, class, classes, skill, group }, ... }
--   Elite and group are one symbol: "elite" when the quest is elite (its `group` = the group size when there is
--   one), else "group".
function View.kinds(q, env)
  env = type(env) == "table" and env or {}
  local L, R = NS.Labels, NS.Rules
  local got = {}
  local ok, labels = pcall(L.of, q, env.side)
  for _, l in ipairs(ok and type(labels) == "table" and labels or {}) do
    if not got[l.key] then got[l.key] = l end
  end
  local out = {}
  for _, key in ipairs(View.KIND_ORDER) do
    local l = got[key]
    if l and not (key == "group" and got.elite) then
      local k = { key = key, text = l.text, tip = l.tip }
      if key == "elite" and got.group then
        k.group = tonumber((got.group.text or ""):match("(%d+)"))
        k.tip = l.tip .. " " .. got.group.tip
      end
      if key == "class" then
        local cs = classesOf(q)
        if #cs == 0 then
          local cat = categoryName(q)
          for i, c in pairs(R.CLASSES) do
            if cat and c.name:lower() == cat:lower() then cs[1] = i end
          end
        end
        if #cs > 0 then
          k.classes = cs
          local mine = R.classIndex(env)
          k.class = cs[1]
          for _, c in ipairs(cs) do if c == mine then k.class = c end end
          local names = {}
          for _, c in ipairs(cs) do names[#names + 1] = R.CLASSES[c].name end
          k.text = R.CLASSES[k.class].name
          k.tip = l.tip .. " For: " .. concat(names, ", ") .. "."
        end
      elseif key == "profession" then
        k.skill = skillOf(q)
        if k.skill then
          local d = DB()
          local okN, n = false, nil
          if d and type(d.skillName) == "function" then okN, n = pcall(d.skillName, k.skill) end
          if okN and type(n) == "string" then k.text = n end
        end
      end
      out[#out + 1] = k
    end
  end
  return out
end

-- View.chain(q, env) -> { index, count, name, key, text = "2/7" } | nil: the quest's step on its line, the numbers its
-- quest page shows (Chains.pos, kept per quest id: the list asks it for every row on every paint; M1-056)
function View.chain(q, env)
  local C = NS.Chains
  if not C or type(C.pos) ~= "function" then return nil end
  local ok, c = pcall(C.pos, q.id, type(env) == "table" and env or nil)
  if not ok or type(c) ~= "table" then return nil end
  return { index = c.index, count = c.count, name = c.name, key = c.key, text = tostring(c.index) .. "/" .. tostring(c.count) }
end

-- ---------------------------------------------------------------- objectives, one line each
-- View.objectives(q, env [, isMarker]) -> { { kind, id, name, need, have, done, text = "3 / 10" | nil, source }, ... }
--   kind: Model.OBJ_LABEL's keys (kill, collect, useobject, explore, standing, cast, escort) or "game" for a line the
--   game gave that the data does not match. name: the item's name alone for "collect", else "<label> <name>" in
--   Model.OBJ_LABEL's words ("Kill Bloodfury Harpy", "Use ...", "Reach ..."). Numbers, best first:
--     1. env.objectives(id): the game's own list { { text, type, need, have, finished } } (C_QuestLog.GetQuestObjectives,
--        which answers for quests not in the log too: PLAN.md 7). Paired with the data's lines by name first (pairLines:
--        longest name first, whole words, each line once), the rest by place when the counts agree; a game line left
--        over is used as it is (its text without the "n/m" count).
--        `have` counts only when it is a number.
--     2. an item objective with no `have` yet: env.itemCount(item) = in the bags, capped at `need` (source "bags").
--     3. `need` from the data's n (source "data"); no n and nothing from the game: no count, the name alone
--        (an item in the bags with no `need` known reads "2 in bags").
--   game = true on a line the game gave (LIST2: View.todo writes a count only from those).
--   A quest not in the log whose `have` is still unknown counts 0 of `need` (nothing is done before it is taken);
--   one in the log with an unknown `have` writes "? / n". done = have >= need, or the game said finished.
--   Not cached: bag counts and log progress change between paints.
local OBJ_KIND = { npc = "kill", credit = "kill", item = "collect", object = "useobject", area = "explore",
  rep = "standing", spell = "cast" }
local GAME_KIND = { monster = "kill", item = "collect", object = "useobject", event = "explore", reputation = "standing",
  log = "explore", spell = "cast" }

local function objName(o)
  local d = DB()
  if o.kind == "npc" then local r = d and d.npc and d.npc(o.id) return (r and r.name) or o.text end
  if o.kind == "item" then local r = d and d.item and d.item(o.id) return (r and r.name) or o.text or (o.id and ("item " .. o.id)) end
  if o.kind == "object" then local r = d and d.object and d.object(o.id) return (r and r.name) or o.text end
  if o.kind == "rep" then local R = NS.Rules return (R and R.factionName and R.factionName(o.id)) or o.text end
  if o.kind == "credit" then
    if o.text then return o.text end
    local r = o.id and d and d.npc and d.npc(o.id)
    return r and r.name or nil
  end
  return o.text
end

local function labelled(kind, name)
  if kind == "collect" or kind == "game" then return name end
  local M = NS.Model
  local lab = M and M.OBJ_LABEL and M.OBJ_LABEL[kind]
  return lab and (lab .. " " .. name) or name
end

local function stripCount(t)
  t = tostring(t or "")
  t = t:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return t
end

-- Does `text` (lower case) hold `name` (lower case) as whole words? A plural "s" / "es" after it still counts
-- ("Boar" in "Boars slain"), a letter or digit on either side does not ("Boar" is not in "Wild Boarhound").
local function hasWord(text, name)
  local at = 1
  while true do
    local s, e = text:find(name, at, true)
    if not s then return false end
    local before = s > 1 and text:sub(s - 1, s - 1) or ""
    local after = text:sub(e + 1)
    if not before:find("^%w") and (after == "" or after:find("^%W") or after:find("^e?s$") or after:find("^e?s%W")) then
      return true
    end
    at = s + 1
  end
end

local function fam(k) if k == "escort" then return "explore" end return k end

-- The game's lines paired with the data's (review R13, LG3) -> { [game index] = data index, byName = { [i] = true } }
--   1. by name: the data's names longest first ("Wild Boar" before "Boar"), each to the first game line not yet
--      taken whose kind agrees (or is not known) and whose text holds the name as whole words; a line is used once.
--   2. the lines no name matched, by place among themselves: when the game gives as many lines as the data, the
--      game lines left and the data lines left are paired in order, each pair only when both kinds are known and
--      agree. Whatever is left keeps the game's own words.
local function pairLines(game, data)
  local byName, usedD = {}, {}
  local pairOf = { byName = byName }
  local texts = {}
  for i, g in ipairs(game) do texts[i] = tostring(g.text or ""):lower() end
  local order = {}
  for j, d in ipairs(data) do
    if type(d.raw) == "string" and d.raw ~= "" then order[#order + 1] = j end
  end
  sort(order, function(a, b)
    local la, lb = #data[a].raw, #data[b].raw
    if la ~= lb then return la > lb end
    return a < b
  end)
  for _, j in ipairs(order) do
    local d = data[j]
    local nm = d.raw:lower()
    for i, g in ipairs(game) do
      local gk = GAME_KIND[g.type]
      if not pairOf[i] and (not gk or fam(gk) == fam(d.kind)) and hasWord(texts[i], nm) then
        pairOf[i], byName[i], usedD[j] = j, true, true
        break
      end
    end
  end
  if #game == #data then
    local gl, dl = {}, {}
    for i = 1, #game do if not pairOf[i] then gl[#gl + 1] = i end end
    for j = 1, #data do if not usedD[j] then dl[#dl + 1] = j end end
    for k, i in ipairs(gl) do
      local j = dl[k]
      local gk = GAME_KIND[game[i].type]
      if j and gk and fam(gk) == fam(data[j].kind) then pairOf[i], usedD[j] = j, true end
    end
  end
  return pairOf
end
View.pairLines = pairLines

function View.objectives(q, env, isMarker)
  env = type(env) == "table" and env or {}
  if type(q) ~= "table" then return {} end
  local inLog = type(env.log) == "table" and env.log[q.id] ~= nil
  local data = {}
  for j, o in ipairs(list(q.objectives)) do
    if type(o) == "table" then
      local kind = OBJ_KIND[o.kind] or "explore"
      if kind == "explore" and type(o.text) == "string" and o.text:lower():find("escort", 1, true) then kind = "escort" end
      if kind == "kill" and type(isMarker) == "function" and isMarker(o, env) then
        -- Keep its position for pairing, never the hidden creature id. If
        -- the game answers, its own event sentence wins even on a match.
        data[#data + 1] = { kind = kind, marker = true, raw = o.text, need = tonumber(o.n) }
      else
        local name = objName(o) or (kind == "cast" and "a spell" or "a place")
        data[#data + 1] = { kind = kind, id = o.id, item = o.kind == "item" and o.id or nil, name = labelled(kind, name),
          raw = name, need = tonumber(o.n), index = j }
      end
    end
  end
  local game = {}
  if type(env.objectives) == "function" then
    local ok, g = pcall(env.objectives, q.id)
    if ok and type(g) == "table" then
      for _, e in ipairs(g) do if type(e) == "table" then game[#game + 1] = e end end
    end
  end
  local out = {}
  if #game > 0 then
    local pairOf = pairLines(game, data)
    for i, g in ipairs(game) do
      local kind = GAME_KIND[g.type] or "game"
      local match = pairOf[i]
      -- Field Guide links need stronger evidence than a position in the list.
      if isMarker and match and data[match].kind == "kill" and not pairOf.byName[i] then match = nil end
      if match and not data[match].marker then
        local d = data[match]
        out[i] = { kind = d.kind, id = d.id, item = d.item, name = d.name, need = tonumber(g.need) or d.need,
          have = type(g.have) == "number" and g.have or nil, finished = g.finished == true,
          source = inLog and "log" or "game", matched = pairOf.byName[i] and "name" or nil, game = true }
      else
        local name = stripCount(g.text)
        if name == "" then name = (match and data[match].raw) or "Objective" end
        out[i] = { kind = "game", gameKind = kind, name = name, need = tonumber(g.need),
          have = type(g.have) == "number" and g.have or nil, finished = g.finished == true,
          source = inLog and "log" or "game", game = true }
      end
      if isMarker then
        local name = stripCount(g.text)
        if name ~= "" then out[i].name = name end
        out[i].gameType = g.type
        out[i].index = match and data[match].index
      end
    end
  else
    for _, d in ipairs(data) do
      if not d.marker then
        out[#out+1] = { kind = d.kind, id = d.id, item = d.item, name = d.name, need = d.need, source = "data" }
      elseif type(d.raw) == "string" and d.raw:find("%S") then
        out[#out+1] = { kind = "game", name = d.raw, need = d.need, source = "data" }
      end
    end
  end
  for _, o in ipairs(out) do
    if o.have == nil and o.item and type(env.itemCount) == "function" then
      local ok, n = pcall(env.itemCount, o.item)
      if ok and type(n) == "number" then
        o.have = (o.need and n > o.need) and o.need or n
        o.source = "bags"
      end
    end
    if o.need and o.need > 0 then
      local have = o.have
      if have == nil and not inLog then have = 0 end
      o.text = (have ~= nil and tostring(have) or "?") .. " / " .. o.need
      o.done = (have ~= nil and have >= o.need) or o.finished == true
    elseif o.source == "bags" and o.have and o.have > 0 then
      o.text = o.have .. " in bags"          -- how many is not known: what you carry is still worth saying
      o.done = false
    else
      o.done = o.finished == true and inLog
    end
    o.finished = nil
  end
  return out
end

-- ---------------------------------------------------------------- the list
-- Who starts (refs = q.starts) or ends (q.ends) a quest: every NPC and object of the data, in the data's order; one
-- standing on the zone's map carries its spot (the first good spawn there: the data writes -1, -1 for "somewhere on
-- this map, place not known", seen in instance maps, and every spawn is tested, review R19). Items (starters only)
-- come last. -> list, the one row.giver names (the first on the map, else the first in the data, else an item).
local function spotOn(rec, zmap)
  local M = NS.Model
  if M and type(M.spotOn) == "function" then return M.spotOn(rec, zmap) end
  local pts = zmap and type(rec.spawns) == "table" and rec.spawns[zmap]
  local p = pts and pts[1]
  if p and type(p[1]) == "number" and type(p[2]) == "number" and p[1] >= 0 and p[1] <= 100 and p[2] >= 0 and p[2] <= 100 then
    return p[1], p[2]
  end
  return nil
end

local function peopleOf(refs, zmap, items)
  local d = DB()
  local out = {}
  if type(refs) ~= "table" then return out, nil end
  local onMap, first
  for _, kind in ipairs({ "npc", "object" }) do
    for _, id in ipairs(list(refs[kind])) do
      local rec = d and d[kind] and d[kind](id)
      if rec then
        local key = (kind == "npc" and "n:" or "o:") .. id
        local x, y = spotOn(rec, zmap)
        local p = { key = key, kind = kind, id = id, name = rec.name or key }
        if x then p.x, p.y, p.map = x, y, zmap end
        out[#out + 1] = p
        if x and not onMap then onMap = p end
        first = first or p
      end
    end
  end
  local itemP
  for _, id in ipairs(list(refs.item)) do
    local rec = d and d.item and d.item(id)
    local p = { key = "i:" .. id, kind = "item", id = id, name = (rec and rec.name) or ("item " .. id) }
    out[#out + 1] = p
    itemP = itemP or p
  end
  local one = onMap or first or (items and itemP) or nil
  return out, one
end

-- row.giver keeps its old shape: { key, kind, id, name [, x, y, map] }, a copy (the lists hold their own).
local function copyPerson(p)
  if not p then return nil end
  return { key = p.key, kind = p.kind, id = p.id, name = p.name, x = p.x, y = p.y, map = p.map }
end

local SEP = " \194\183 "

local function levelText(level)
  if type(level) ~= "number" then return "Level ?" end
  if level < 0 then return "Scales" end
  return "Level " .. level
end

local function rowOf(q, env, zmap, tag, section)
  local m = View.mark(q, env)
  local inLog = m.section == "log"
  local givers, giver1 = peopleOf(q.starts, zmap, true)
  local enders, ender1 = peopleOf(q.ends, zmap, false)
  local giver = copyPerson(inLog and ender1 or giver1)
  local lv = levelText(m.level)
  local line = lv
  if inLog then
    if giver then line = line .. SEP .. "turn in to " .. giver.name end
  else
    if giver then line = line .. SEP .. giver.name end
    if (m.mark == "lock" or m.unsure) and m.why then line = line .. SEP .. m.why end
  end
  local X = NS.Xp
  local xp, xpEst
  if X and type(X.at) == "function" then
    local ok, v, est = pcall(X.at, q, env.level)
    if ok then xp, xpEst = v, (est == true or q.xpSrc == "classic") or nil end
  end
  local name = q.name or ("quest " .. q.id)
  return {
    id = q.id, name = tag and (name .. " (" .. tag .. ")") or name, tag = tag, level = m.level,
    mark = m, kinds = View.kinds(q, env), chain = View.chain(q, env), giver = giver, line = line, xp = xp,
    xpEst = xpEst,                          -- LIST3: the XP is an estimate (a falloff not measured, or original-game XP)
    section = section or m.section,
    givers = givers, enders = enders,       -- every starter / ender (review R12); those on the zone's map have x, y
    lv = lv,                                -- the level part of line alone (LIST2: line two is made of parts)
    place = inLog and copyPerson(ender1) or nil,   -- where a held quest is handed in (the first ender on the map)
  }
end

-- A quest in the character's log that the data lacks (review R4): its name and level from the game (env.logInfo,
-- filled by the log walk), no kinds, no chain, no giver. In this zone's "In your log" when the game's log files it
-- under this zone's name (its header), else under "In your log, elsewhere".
local function unknownRow(id, env, zoneNames)
  local R = NS.Rules
  local v = env.log[id]
  local li = type(env.logInfo) == "table" and type(env.logInfo[id]) == "table" and env.logInfo[id] or {}
  local name = type(li.name) == "string" and li.name ~= "" and li.name or ("Quest " .. tostring(id))
  local level = type(li.level) == "number" and li.level > 0 and li.level or nil
  local ready = v == "ready"
  local fake = { id = id, level = level }
  local diff, hard, levelColour = "yellow", nil, nil
  if R then
    local ok, c, h, lv, key = pcall(R.colour, fake, env, "open")
    if ok and c then diff, hard, level, levelColour = c, h and true or nil, lv or level, key end
  end
  local here = type(li.header) == "string" and zoneNames[li.header:lower()] == true
  local section = here and "log" or "elsewhere"
  local m = { state = ready and "ready" or "active", mark = ready and "turnin" or "progress", colour = diff, diff = diff,
    hard = hard, level = level, levelColour = levelColour, section = "log", rank = RANK[ready and "turnin" or "progress"], unknown = true,
    failed = v == "failed" or nil }
  return {
    id = id, name = name, level = level, mark = m, kinds = {}, chain = nil, giver = nil,
    line = (level and ("Level " .. level) or "Level ?") .. SEP .. "Candle has no data for this quest",
    lv = level and ("Level " .. level) or "Level ?",
    section = section, unknown = true, givers = {}, enders = {},
  }
end

local function lvOf(r, env)
  local l = r.level
  if type(l) ~= "number" then return 999 end
  if l < 0 then return type(env.level) == "number" and env.level or 0 end
  return l
end

-- "In your log": ready to hand in first, by where (View.logGroups: the places standing on the map shown first, then
-- the others, each by name; a place not known last), then in progress; each by level, then id (LIST2)
local function placeRank(r)
  local p = r.place
  if not p then return 2, "", "" end
  return (type(p.x) == "number" and 0 or 1), tostring(p.name):lower(), tostring(p.key)
end
local function sortLog(rows, env)
  sort(rows, function(a, b)
    local ra, rb = a.mark.mark == "turnin" and 0 or 1, b.mark.mark == "turnin" and 0 or 1
    if ra ~= rb then return ra < rb end
    if ra == 0 then
      local oa, na, ka = placeRank(a)
      local ob, nb, kb = placeRank(b)
      if oa ~= ob then return oa < ob end
      if na ~= nb then return na < nb end
      if ka ~= kb then return ka < kb end
    end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    return a.id < b.id
  end)
end

-- "You can take" (LIST3, review U7: a level 36 character's Undercity list opened with eight level 60 quests):
--   1. the band: for you, then well above you (red difficulty, `hard`), then low level (grey);
--   2. how close the quest's level is to the character's (a quest that scales counts as at your level; without a
--      character level, the level itself, so the lowest first);
--   3. the level; 4. the giver's hub and place in it (Model.hubs), the giver; 5. the chain step; 6. the id.
-- View.areas then cuts the "for you" band by area (keeping this order inside each), and puts the other two bands
-- after every area. View.band(row) and View.closeness(row, env) say the first two.
function View.band(r)
  local m = type(r) == "table" and type(r.mark) == "table" and r.mark or {}
  if m.diff == "grey" then return 2 end
  if m.hard == true then return 1 end
  return 0
end
local band = View.band
function View.closeness(r, env)
  local l = lvOf(r, env)
  local me = type(env) == "table" and type(env.level) == "number" and env.level or nil
  if not me or l == 999 then return l end
  local d = l - me
  return d < 0 and -d or d
end
local closeness = View.closeness
-- the order before LIST3 (grey last, the giver's hub and place, the giver, level, chain step, id): the map's markers
local function sortByPlace(rows, env, place)
  local BIG = 1e9
  local function key(r)
    local g = r.giver and place[r.giver.key]
    return g and g[1] or BIG, g and g[2] or BIG, r.giver and r.giver.key or "\255"
  end
  sort(rows, function(a, b)
    local ga, gb = a.mark.diff == "grey" and 1 or 0, b.mark.diff == "grey" and 1 or 0
    if ga ~= gb then return ga < gb end
    local ha, ia, ka = key(a)
    local hb, ib, kb = key(b)
    if ha ~= hb then return ha < hb end
    if ia ~= ib then return ia < ib end
    if ka ~= kb then return ka < kb end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    local ca, cb = a.chain and a.chain.index or 0, b.chain and b.chain.index or 0
    if ca ~= cb then return ca < cb end
    return a.id < b.id
  end)
end
local function sortTake(rows, env, place)
  local BIG = 1e9
  local function key(r)
    local g = r.giver and place[r.giver.key]
    return g and g[1] or BIG, g and g[2] or BIG, r.giver and r.giver.key or "\255"
  end
  sort(rows, function(a, b)
    local ga, gb = band(a), band(b)
    if ga ~= gb then return ga < gb end
    local da, db = closeness(a, env), closeness(b, env)
    if da ~= db then return da < db end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    local ha, ia, ka = key(a)
    local hb, ib, kb = key(b)
    if ha ~= hb then return ha < hb end
    if ia ~= ib then return ia < ib end
    if ka ~= kb then return ka < kb end
    local ca, cb = a.chain and a.chain.index or 0, b.chain and b.chain.index or 0
    if ca ~= cb then return ca < cb end
    return a.id < b.id
  end)
end

local function sortNotYet(rows, env)
  sort(rows, function(a, b)
    local na, nb = a.mark.need or 0, b.mark.need or 0
    if na ~= nb then return na < nb end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    return a.id < b.id
  end)
end

local function sortOther(rows, env)
  sort(rows, function(a, b)
    local da, db = a.mark.mark == "done" and 1 or 0, b.mark.mark == "done" and 1 or 0
    if da ~= db then return da < db end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    return a.id < b.id
  end)
end

-- The names a zone may go by in the game's quest log headers: Candle's name and the client's name of its map.
local function zoneNamesOf(z, env)
  local out = {}
  if z and type(z.name) == "string" then out[z.name:lower()] = true end
  if z and z.map and type(env.mapInfo) == "function" then
    local ok, info = pcall(env.mapInfo, z.map)
    if ok and type(info) == "table" and type(info.name) == "string" then out[info.name:lower()] = true end
  end
  return out
end

-- "In your log, elsewhere" by zone (the owner, 2026-11-19: "It can be broken down by zone too"). The group is the
-- zone the GAME lists the quest under (its log header, env.logInfo[id].header), else the quest's home zone in the
-- data; a quest with neither goes in the last group. A header is matched to a Candle zone key by name (the home
-- zone's names first, then every zone's: Candle's name and the client's name of its map) so the group's name can
-- go to that zone; a header that names no zone (a category the game files it under that Candle calls otherwise)
-- keeps its own words and has no zone to go to.
View.NO_ZONE = "?"                       -- the last group's key
View.NO_ZONE_NAME = "Zone not known"

-- every zone's names, lower-cased -> zone key (the first in DB.zones() order), once per env version
local function zoneIndex(env)
  return cached(env, "zoneIndex|" .. tostring(env.side), function()
    local d = DB()
    local out = {}
    if not (d and type(d.zones) == "function") then return out end
    local okZ, keys = pcall(d.zones)
    for _, key in ipairs(okZ and type(keys) == "table" and keys or {}) do
      local z = Z(key, env.side)
      if z then
        for n in pairs(zoneNamesOf(z, env)) do
          if out[n] == nil then out[n] = key end
        end
      end
    end
    return out
  end)
end

-- -> group key, group name, zone key | nil. A group that is a zone is always named by the zone's Candle name, however
-- the header wrote it (review LK10: one key, one name, so the groups sort into one run each); only a header that
-- names no zone keeps its own words (key "h:<words>").
local function zoneTitle(key, env)
  local z = Z(key, env.side)
  return z and type(z.name) == "string" and z.name or tostring(key)
end
local function groupOf(q, id, env)
  local li = type(env.logInfo) == "table" and type(env.logInfo[id]) == "table" and env.logInfo[id] or nil
  local header = li and type(li.header) == "string" and li.header ~= "" and li.header or nil
  local hz = q and q.home and Z(q.home, env.side) or nil
  if header then
    local low = header:lower()
    if hz and zoneNamesOf(hz, env)[low] then return q.home, zoneTitle(q.home, env), q.home end
    local key = zoneIndex(env)[low]
    if key then return key, zoneTitle(key, env), key end
    return "h:" .. low, header, nil
  end
  if hz then return q.home, zoneTitle(q.home, env), q.home end
  return View.NO_ZONE, View.NO_ZONE_NAME, nil
end

-- the elsewhere rows: by group (names in alphabetical order, the zone not known last), then ready to hand in first,
-- then level, then id
local function sortElsewhere(rows, env)
  sort(rows, function(a, b)
    local ua, ub = a.group == View.NO_ZONE and 1 or 0, b.group == View.NO_ZONE and 1 or 0
    if ua ~= ub then return ua < ub end
    if a.group ~= b.group then
      local na, nb = tostring(a.groupName):lower(), tostring(b.groupName):lower()
      if na ~= nb then return na < nb end
      return tostring(a.group) < tostring(b.group)
    end
    local ra, rb = a.mark.mark == "turnin" and 0 or 1, b.mark.mark == "turnin" and 0 or 1
    if ra ~= rb then return ra < rb end
    local la, lb = lvOf(a, env), lvOf(b, env)
    if la ~= lb then return la < lb end
    return a.id < b.id
  end)
end

-- View.groups(rows) -> { { key, name, zone, rows, ready }, ... }: rows as the elsewhere section orders them, cut where
-- the group changes (a search or a marker filter may have left out rows: the groups are of the rows given). `ready`
-- counts the rows ready to hand in. Rows without a group (another section's) make one group of their own each run.
function View.groups(rows)
  local out, cur = {}, nil
  for _, r in ipairs(type(rows) == "table" and rows or {}) do
    local key = r.group or View.NO_ZONE
    if not cur or cur.key ~= key then
      cur = { key = key, name = r.groupName or View.NO_ZONE_NAME, zone = r.zone, rows = {}, ready = 0 }
      out[#out + 1] = cur
    end
    cur.rows[#cur.rows + 1] = r
    if type(r.mark) == "table" and r.mark.mark == "turnin" then cur.ready = cur.ready + 1 end
  end
  return out
end

-- ---------------------------------------------------------------- LIST2: the list read like a quest log
-- (the owner, 2026-11-19, after looking at the window in game: "Quests to turn in are grouped by turn in location
-- (person/item)", "Update in progress to show objective", "Quests to pick up are sorts by area then quest giver";
-- notes/view.md 11)

View.NO_PLACE = "?place"                 -- the ready quests whose hand-in place the data does not know
View.NO_PLACE_NAME = "Hand-in place not known"

-- View.logGroups(rows) -> { { kind = "place", key, name, x, y, rows } | { kind = "rows", rows }, ... }
--   "In your log" as the section orders it (ready to hand in first, by place): each run of ready rows with one place
--   (row.place: the first who takes it standing on the map shown, else the first in the data) is a "place" segment,
--   named after that person or object; everything else (in progress) is a "rows" segment. Any subset of the
--   section's rows may be given (a search, a marker filter): the segments are of the rows given.
function View.logGroups(rows)
  local out, cur = {}, nil
  for _, r in ipairs(type(rows) == "table" and rows or {}) do
    local ready = type(r.mark) == "table" and r.mark.mark == "turnin"
    if ready then
      local p = r.place
      local key = p and p.key or View.NO_PLACE
      if not cur or cur.kind ~= "place" or cur.key ~= key then
        cur = { kind = "place", key = key, name = p and p.name or View.NO_PLACE_NAME, x = p and p.x, y = p and p.y,
          rows = {} }
        out[#out + 1] = cur
      end
    else
      if not cur or cur.kind ~= "rows" then
        cur = { kind = "rows", rows = {} }
        out[#out + 1] = cur
      end
    end
    cur.rows[#cur.rows + 1] = r
  end
  return out
end

View.OUT_AREA = "out"                    -- givers outside every hub (items, people off the map, lone givers)
View.LOW_AREA = "low"                    -- the trivial (grey) quests: the section's end, as before
View.LOW_AREA_NAME = "Low level"
View.HIGH_AREA = "high"                  -- quests 5+ levels above the character (LIST3): after every area, before Low
View.HIGH_AREA_NAME = "Well above your level"

-- the zone's hubs by key ({ name, givers }), named as Model.hubs names them now: once per env version and per change
-- of the hub names alone (View.hubGen: DB.refreshHubs keeps the lists but a hub's name may have changed)
local function hubsOf(zoneKey, env)
  return cached(env, "hubs|" .. tostring(zoneKey) .. "|" .. tostring(env.side) .. "|" .. View.hubGen, function()
    local out = {}
    local M = NS.Model
    if not (M and type(M.hubs) == "function") then return out end
    local ok, hubs = pcall(M.hubs, zoneKey, env.side)
    for _, h in ipairs(ok and type(hubs) == "table" and hubs or {}) do
      if type(h.key) == "string" then out[h.key] = h end
    end
    return out
  end)
end

-- View.areas(rows, zoneKey, env [, at]) -> { { kind = "area", key, name, rows, dist }, ... }
--   "You can take" (or any of its rows, in the section's order: area, giver, level, chain step, the grey ones last)
--   cut by area: the hub its giver stands in (row.area; the hub's name as Model.hubs gives it; hubs of one name are one
--   area, keyed by the first's hub key), "Elsewhere in <zone>"
--   for givers outside every hub (View.OUT_AREA, always after the hubs), then the quests 5+ levels above the character
--   in one segment (View.HIGH_AREA, "Well above your level"), and the grey quests in one last segment of their own
--   (View.LOW_AREA, "Low level"). at = { x, y } in map units (0 to 100) when the character stands on the zone's map:
--   the areas nearest it first (the distance to the area's nearest giver); else the area holding the quest closest to
--   the character's level first, then the data's order (Model.hubs': most quests first). Rows inside a segment keep
--   their order (the section's: closeness of level first, LIST3). Not cached: `at` moves; one pass over the rows.
function View.areas(rows, zoneKey, env, at)
  env = type(env) == "table" and env or {}
  local hubs = hubsOf(zoneKey, env)
  local z = Z(zoneKey, env.side)
  local outName = "Elsewhere in " .. (z and type(z.name) == "string" and z.name or tostring(zoneKey))
  local areas, byKey, low, high = {}, {}, nil, nil
  for _, r in ipairs(type(rows) == "table" and rows or {}) do
    local b = band(r)
    local seg
    if b == 2 then
      low = low or { kind = "area", key = View.LOW_AREA, name = View.LOW_AREA_NAME, rows = {} }
      seg = low
    elseif b == 1 then
      high = high or { kind = "area", key = View.HIGH_AREA, name = View.HIGH_AREA_NAME, rows = {} }
      seg = high
    else
      local h = r.area and hubs[r.area] or nil
      -- two hubs one sub-zone names alike (Undercity's two "The Apothecarium") are one area: keyed by the name
      local name = h and tostring(h.name or r.area) or outName
      local key = h and ("n:" .. name:lower()) or View.OUT_AREA
      seg = byKey[key]
      if not seg then
        seg = { kind = "area", key = h and r.area or View.OUT_AREA, name = name, rows = {}, order = #areas + 1, hubs = {} }
        byKey[key] = seg
        areas[#areas + 1] = seg
      end
      if h and not seg.hubs[h] then seg.hubs[h] = true; seg.hubs[#seg.hubs + 1] = h end
      local c = closeness(r, env)
      if not seg.best or c < seg.best then seg.best = c end
    end
    seg.rows[#seg.rows + 1] = r
  end
  local ax, ay = type(at) == "table" and tonumber(at.x or at[1]), type(at) == "table" and tonumber(at.y or at[2])
  for _, a in ipairs(areas) do
    if ax and ay then
      local best
      for _, h in ipairs(a.hubs) do
        for _, g in ipairs(h.givers or {}) do
          if type(g.x) == "number" and type(g.y) == "number" then
            local d = (g.x - ax) * (g.x - ax) + (g.y - ay) * (g.y - ay)
            if not best or d < best then best = d end
          end
        end
      end
      a.dist = best and math.sqrt(best) or nil
    end
  end
  sort(areas, function(a, b)
    local oa, ob = a.key == View.OUT_AREA and 1 or 0, b.key == View.OUT_AREA and 1 or 0
    if oa ~= ob then return oa < ob end
    if ax and ay then
      local da, db = a.dist or math.huge, b.dist or math.huge
      if da ~= db then return da < db end
    else
      -- no position: the area holding the quest closest to the character's level first (LIST3)
      local ca, cb = a.best or math.huge, b.best or math.huge
      if ca ~= cb then return ca < cb end
    end
    return a.order < b.order
  end)
  for _, a in ipairs(areas) do a.order, a.hubs, a.best = nil, nil, nil end
  if high then
    -- well above you: by level, lowest first (the rows came by closeness, which is the same order above you)
    areas[#areas + 1] = high
  end
  if low then areas[#areas + 1] = low end
  return areas
end

-- View.todo(q, env) -> text, open | nil
--   What is left to do of a quest in progress (LIST2), from View.objectives: the first objective not done with its
--   count as the game gives it ("0 / 10 Highperch Wyvern Egg"), then "+N more" when N more are not done. When the game
--   gives no objective lines, the data's first objective without a count (Candle cannot say how many are done):
--   "Kill Boar", and an item with its verb, "Collect Alien Egg" (the item alone read like a second title).
--   nil when nothing is left (or the quest has no objective: then who takes it is what is left), with open = 0.
--   Not cached: progress and bags change without the env version moving; the caller asks once per list build.
function View.todo(q, env)
  if type(q) ~= "table" then return nil, 0 end
  local okO, objs = pcall(View.objectives, q, env)
  objs = okO and type(objs) == "table" and objs or {}
  local fromGame = false
  for _, o in ipairs(objs) do if o.game == true then fromGame = true end end
  local open = {}
  for _, o in ipairs(objs) do if o.done ~= true then open[#open + 1] = o end end
  if #open == 0 then return nil, 0 end
  local first = open[1]
  local name = tostring(first.name or "")
  local text = name
  if fromGame and type(first.text) == "string" and first.text ~= "" then text = first.text .. " " .. name
  elseif first.kind == "collect" then
    -- an item named alone reads as a second title ("Alien Egg · Alien Egg"): with no count, the verb says what it is
    local M = NS.Model
    text = ((M and M.OBJ_LABEL and M.OBJ_LABEL.collect) or "Collect") .. " " .. name
  end
  if #open > 1 then text = text .. " +" .. (#open - 1) .. " more" end
  return text, #open
end

-- Has a log quest that belongs to another zone something to do on THIS zone's map? (the owner, 2026-11-19, wants
-- the in-progress quests in the list of the map shown; "The Warsong Reports" is a Barrens quest whose three
-- deliveries are in Ashenvale.) -> "turnin" (who it is handed to stands on this map) | "objective" (an objective not
-- finished yet is found on this map; never for a quest ready to hand in) | nil
--   "turnin" is read from the row (the data alone). "objective" depends on objective progress and bag counts, which do
--   not move the env version (review LG2), so it is worked out in two halves: candidatesOf (the data's half, once per
--   zone and env version) and openHere (the progress half, on every View.rows / View.markers call; the zone is built
--   again when its answer changed). An objective "is found on this map" when one of its NPC or object sources has a
--   place on the map, a place whose spot is not known (-1, -1) included: the map is known (review LG5).
local function candidatesOf(zoneKey, env)
  local out = {}
  local side = env.side
  local z = Z(zoneKey, side)
  local zmap = z and z.map or nil
  local W = NS.Where
  if not zmap or type(env.log) ~= "table" or not (type(W) == "table" and type(W.targets) == "function") then return out end
  local inZone = {}
  for _, l in ipairs({ z.quests, z.startsHere }) do for _, id in ipairs(list(l)) do inZone[id] = true end end
  local ids = {}
  for id, v in pairs(env.log) do
    if type(id) == "number" and not inZone[id] and v ~= "ready" then ids[#ids + 1] = id end
  end
  sort(ids)
  for _, id in ipairs(ids) do
    local q = Q(id, side) or Q(id, side == "H" and "A" or "H")
    local _, ender = nil, nil
    if q then _, ender = peopleOf(q.ends, zmap, false) end
    if q and not (ender and ender.x) then
      local ok, ts = pcall(W.targets, q, side)
      local targets = {}
      for _, t in ipairs(ok and type(ts) == "table" and ts or {}) do
        if type(t) == "table" and t.role == "objective" then
          local here = false
          for _, src in ipairs(list(t.sources)) do
            if type(src) == "table" and (src.kind == "npc" or src.kind == "object") then
              for _, p in ipairs(list(src.places)) do if type(p) == "table" and p.map == zmap then here = true end end
            end
          end
          if here then targets[#targets + 1] = { id = t.id, kind = t.kind } end
        end
      end
      if #targets > 0 then out[#out + 1] = { id = id, q = q, targets = targets } end
    end
  end
  return out
end

-- -> "id,id,..." of the candidates with an objective found here still open (the signature the build is keyed on),
-- and the same as a set
local function openHere(cands, env)
  local hits, parts = {}, {}
  for _, c in ipairs(cands) do
    local okO, objs = pcall(View.objectives, c.q, env)
    objs = okO and type(objs) == "table" and objs or {}
    local open = false
    for _, t in ipairs(c.targets) do
      local done = false
      for _, o in ipairs(objs) do
        if o.id == t.id and (t.kind ~= "item" or o.item == t.id) then done = o.done == true; break end
      end
      if not done then open = true; break end
    end
    if open then hits[c.id] = true; parts[#parts + 1] = c.id end
  end
  return concat(parts, ","), hits
end

local function hereFor(row, id, openSet)
  for _, g in ipairs(row.enders or {}) do
    if type(g.x) == "number" and type(g.y) == "number" then return "turnin" end
  end
  if openSet and openSet[id] then return "objective" end
  return nil
end

-- The zone's whole list, every section (other included), no search: { by = { [section] = rows }, info }.
--   openSet: openHere's set (the log quests of other zones with an objective still open on this map).
--   Every quest the character holds has exactly one row (review R4, LG1): a held quest is never hidden as a race or
--   class variant, and one the data has for the other faction's view only is listed with that view's record.
local function build(zoneKey, env, openSet)
  local side = env.side
  local other = side == "H" and "A" or "H"
  local z = Z(zoneKey, side)
  local zmap = z and z.map or nil
  local info = { shown = 0, total = 0, log = 0, take = 0, unsure = 0, notyet = 0, other = 0, elsewhere = 0,
                 hiddenVariants = 0, otherFaction = 0, unknownLog = 0, awayHere = 0, logHeader = 0, notInGame = 0 }
  local ids, inZone, qs = {}, {}, {}
  local logT = type(env.log) == "table" and env.log or {}
  local doneT = type(env.done) == "table" and env.done or {}
  local unknown = {}
  for _, l in ipairs({ z and z.quests, z and z.startsHere }) do
    for _, id in ipairs(list(l)) do
      if not inZone[id] then
        inZone[id] = true
        local q = Q(id, side)
        if not q and logT[id] ~= nil then q = Q(id, other) end
        if q then
          if q.side and side and q.side ~= side and logT[id] == nil then
            info.otherFaction = info.otherFaction + 1
          elseif NS.Model and type(NS.Model.notInGameHidden) == "function" and NS.Model.notInGameHidden(id, env) then
            info.notInGame = info.notInGame + 1      -- not in the game yet (P2-055): no row, so no mark on any map
          else
            ids[#ids + 1] = id
            qs[id] = q
          end
        elseif logT[id] ~= nil then
          unknown[#unknown + 1] = id
        end
      end
    end
  end
  info.total = #ids
  local away = {}
  for id in pairs(logT) do
    if type(id) == "number" and not inZone[id] then
      local q = Q(id, side) or Q(id, other)
      if q then away[#away + 1] = id; qs[id] = q
      else unknown[#unknown + 1] = id end
    end
  end
  sort(away)
  sort(unknown)
  local every = {}
  for _, id in ipairs(ids) do every[#every + 1] = id end
  for _, id in ipairs(away) do every[#every + 1] = id end
  -- held or done: never hidden (the data's race set can be wrong, or Forever opened the quest to more races)
  local keep = {}
  for _, id in ipairs(every) do if logT[id] ~= nil or doneT[id] == true then keep[id] = true end end

  local M = NS.Model
  local tags, dinfo = {}, { hidden = {} }
  if M and type(M.distinct) == "function" then
    local ok, t, i = pcall(M.distinct, every, env, { keep = keep })
    if ok and type(t) == "table" then tags, dinfo = t, i or dinfo end
  end
  local hidden = dinfo.hidden or {}
  listNames = {}
  for _, id in ipairs(every) do
    if not hidden[id] then
      local nm = qs[id].name or ("quest " .. id)
      listNames[id] = tags[id] and (nm .. " (" .. tags[id] .. ")") or nm
    end
  end

  -- where each giver of the zone's map stands in Model.hubs' order: { hub index, giver index }
  local place = {}
  if M and type(M.hubs) == "function" and zmap then
    local ok, hubs = pcall(M.hubs, zoneKey, side, env)
    for hi, h in ipairs(ok and type(hubs) == "table" and hubs or {}) do
      for gi, g in ipairs(h.givers or {}) do place[g.key] = { hi, gi, h.key } end
    end
  end

  local by = { log = {}, elsewhere = {}, take = {}, unsure = {}, notyet = {}, other = {} }
  local function put(row)
    local sec = row.section
    info[sec] = info[sec] + 1
    local t = by[sec]
    t[#t + 1] = row
  end
  for _, id in ipairs(ids) do
    if hidden[id] and not keep[id] then info.hiddenVariants = info.hiddenVariants + 1
    else put(rowOf(qs[id], env, zmap, tags[id])) end
  end
  -- a log quest of another zone: "In your log, elsewhere", unless it has something to do on this map (then this
  -- zone's "In your log", with the zone the game's log lists it under: row.away = that zone's name, row.here = why),
  -- or the game's log files it under the zone shown (review LK9: never an elsewhere group named after this zone;
  -- row.here = "header", row.away = its home zone's name, as an unknown quest under this zone's header is)
  for _, id in ipairs(away) do
    local row = rowOf(qs[id], env, zmap, tags[id], "elsewhere")
    local why = hereFor(row, id, openSet)
    local hz = qs[id].home and Z(qs[id].home, side) or nil
    local homeName = hz and type(hz.name) == "string" and hz.name or true
    if why then
      row.section, row.here, row.away = "log", why, homeName
      if type(row.away) == "string" then
        row.line = row.line .. SEP .. "listed under " .. row.away
        row.listed = row.away
      end
      info.awayHere = info.awayHere + 1
    else
      row.group, row.groupName, row.zone = groupOf(qs[id], id, env)
      if row.zone == zoneKey then
        row.section, row.here, row.away = "log", "header", homeName
        row.group, row.groupName, row.zone = nil, nil, nil
        info.logHeader = info.logHeader + 1
      end
    end
    put(row)
  end
  if #unknown > 0 then
    local names = zoneNamesOf(z, env)
    for _, id in ipairs(unknown) do
      local row = unknownRow(id, env, names)
      if row.section == "elsewhere" then
        row.group, row.groupName, row.zone = groupOf(nil, id, env)
        if row.zone == zoneKey then
          row.section = "log"
          row.group, row.groupName, row.zone = nil, nil, nil
        end
      end
      info.unknownLog = info.unknownLog + 1
      if row.section == "log" then info.total = info.total + 1 end
      put(row)
    end
  end

  -- the area (Model.hubs' hub key) each quest to take is given in: its giver's hub; nil = outside every hub (LIST2)
  for _, sec in ipairs({ by.take, by.unsure }) do
    for _, r in ipairs(sec) do
      local p = r.giver and place[r.giver.key]
      r.area = p and p[3] or nil
    end
  end
  sortLog(by.log, env)
  sortElsewhere(by.elsewhere, env)
  -- the map's markers keep the order by place (grey last, hub, giver, level, chain step) they had before LIST3
  local placed = {}
  for _, k in ipairs({ "take", "unsure" }) do
    local c = {}
    for i, r in ipairs(by[k]) do c[i] = r end
    sortByPlace(c, env, place)
    placed[k] = c
  end
  sortTake(by.take, env, place)
  sortTake(by.unsure, env, place)
  sortNotYet(by.notyet, env)
  sortOther(by.other, env)
  return { by = by, info = info, placed = placed }
end

-- Chains.of(id, side) re-sorts the quest's whole group on every call. While a list is built, NS.Chains.of answers
-- from a memo per group root, with the step index from Chains.depth: the same values Chains.of gives (Query.lua does
-- the same). It is put back afterwards, also on an error. (Since M1-056 the list's chain numbers come from
-- Chains.pos, which keeps its own answers; the memo stays for any group question asked during a build.)
local function chainMemo(side)
  local C = NS.Chains
  if type(C) ~= "table" or type(C.of) ~= "function" or type(C.index) ~= "function" or type(C.depth) ~= "function" then
    return nil
  end
  local real = C.of
  local okI, ix = pcall(C.index, side)
  if not okI or type(ix) ~= "table" or type(ix.comp) ~= "table" then return nil end
  local groups = {}
  return function(id, s)
    if type(s) == "table" then s = s.side end
    if s ~= side then return real(id, s) end
    local root = ix.comp[id]
    if not root then return nil end
    local g = groups[root]
    if g == nil then
      local c = real(id, s)
      groups[root] = c or false
      return c
    end
    if g == false then return nil end
    local out = {}
    for k, v in pairs(g) do out[k] = v end
    out.index = C.depth(id, side)
    return out
  end, real
end

local function buildMemo(zoneKey, env, openSet)
  local memo, real = chainMemo(env.side)
  if memo then NS.Chains.of = memo end
  local ok, r = pcall(build, zoneKey, env, openSet)
  listNames = nil
  if memo and NS.Chains.of == memo then NS.Chains.of = real end
  if not ok then error(r, 0) end
  return r
end

-- One slot per zone and env version: { cands, sig, full, views = { ["0"|"1"] }, marks = { [key] }, nMarks }. The
-- zone's build is kept while openHere's signature stays the same; when it changes (an objective finished, an item
-- picked up) the zone is built again and the views and markers made from the old build are dropped with it.
View.builds = 0                          -- zone builds made (tests)
local function fullOf(zoneKey, env)
  local slot = cached(env, "zone|" .. tostring(zoneKey), function() return {} end)
  if not slot.cands then
    local ok, c = pcall(candidatesOf, zoneKey, env)
    slot.cands = ok and type(c) == "table" and c or {}
  end
  local sig, openSet = openHere(slot.cands, env)
  if slot.full == nil or slot.sig ~= sig then
    slot.full = buildMemo(zoneKey, env, openSet)
    slot.sig, slot.views, slot.marks, slot.nMarks = sig, {}, {}, 0
    View.builds = View.builds + 1
  end
  return slot.full, slot
end

-- A view of the whole list: the default (no "other"), or all; with a search, the rows whose name, or the name of
-- who starts it (a log quest: who it is turned in to), holds the text, whatever the case (the owner looked for
-- "Terrors From the Deep" under its starter's name, the object "Painted Hide", 2026-11-18). info is the build's
-- counts with `shown` = the rows returned.
-- With LANG's NS.Names (wave C): a quest's name also matches through the client's name and the data's, folded
-- (NS.Names.folded once per quest, kept on the row; NS.Names.fold once per search text; NS.Names.matchFolded).
-- Without it, the data's name as before.
local function namesMatch(row, folded, side)
  local N = NS.Names
  if not folded or type(N) ~= "table" or type(N.matchFolded) ~= "function" or type(N.folded) ~= "function" then return false end
  if row.fold1 == nil then
    local ok, f1, f2 = pcall(N.folded, "quest", row.id, side)
    row.fold1, row.fold2 = ok and f1 or false, ok and f2 or false
  end
  for _, f in ipairs({ row.fold1, row.fold2 }) do
    if f then
      local ok, hit = pcall(N.matchFolded, folded, f)
      if ok and hit ~= nil and hit ~= false then return true end
    end
  end
  return false
end

local function viewOf(full, all, needle, text, side)
  local sections, shown = {}, 0
  local folded = nil
  local N = NS.Names
  if needle and type(N) == "table" and type(N.fold) == "function" then
    local ok, f = pcall(N.fold, text or needle)
    if ok and f ~= nil then folded = f end
  end
  for _, s in ipairs(View.SECTIONS) do
    if s.key ~= "other" or all then
      local src = full.by[s.key] or {}
      local rows = src
      if needle then
        rows = {}
        for _, row in ipairs(src) do
          if row.name:lower():find(needle, 1, true) or namesMatch(row, folded, side)
             or (row.giver and type(row.giver.name) == "string" and row.giver.name:lower():find(needle, 1, true)) then
            rows[#rows + 1] = row
          end
        end
      end
      if #rows > 0 then
        sections[#sections + 1] = { key = s.key, title = s.title, rows = rows,
          groups = s.key == "elsewhere" and View.groups(rows) or nil }
        shown = shown + #rows
      end
    end
  end
  local info = {}
  for k, v in pairs(full.info) do info[k] = v end
  info.shown = shown
  return { sections, info }
end

-- View.rows(zoneKey, env [, opts]) -> sections, info   (contract in notes/view.md)
--   The zone is built once per env version (all sections); the default and the "all" view are kept, a search
--   filters those rows again on every call (review R8: no build and no cache entry per search text; one slot keeps
--   the last search's answer for repeated paints).
function View.rows(zoneKey, env, opts)
  env = type(env) == "table" and env or {}
  opts = type(opts) == "table" and opts or {}
  local all = opts.all == true
  local find = type(opts.find) == "string" and opts.find or ""
  local full, zs = fullOf(zoneKey, env)
  if find == "" then
    local k = all and "1" or "0"
    local r = zs.views[k]
    if not r then r = viewOf(full, all, nil); zs.views[k] = r end
    return r[1], r[2]
  end
  local needle = find:lower()
  local slot = cached(env, "find|", function() return {} end)
  if slot.full == full and slot.all == all and slot.needle == needle then return slot.r[1], slot.r[2] end
  local r = viewOf(full, all, needle, find, env.side)
  slot.full, slot.all, slot.needle, slot.r = full, all, needle, r
  return r[1], r[2]
end

-- View.count(zoneKey, env) -> info: the counts View.rows gives (total, log, take, unsure, notyet, other, elsewhere,
-- hiddenVariants, otherFaction, unknownLog), without building anything a second time. Shared: do not change it.
-- `shown` is the default view's row count.
function View.count(zoneKey, env)
  local _, info = View.rows(zoneKey, env)
  return info
end

-- ---------------------------------------------------------------- the map
local function byRankDesc(a, b)
  if a.rank ~= b.rank then return a.rank > b.rank end
  return a.order < b.order
end

-- One entry per quest at every giver (take, not yet, might be for you) or ender (the log) standing on the zone's map
-- (review R12: every one, not the first only). A quest with two givers on the map is at both.
local function markersOf(full, d, withUnsure)
  local byKey, list_, order = {}, {}, 0
  for _, s in ipairs(View.SECTIONS) do
    if s.key ~= "other" and (s.key ~= "unsure" or withUnsure) then
      -- the map's order is the giver's place (LIST3 reordered the list by level; the markers keep the place order)
      for _, r in ipairs((full.placed and full.placed[s.key]) or full.by[s.key] or {}) do
        local inLog = s.key == "log" or s.key == "elsewhere"
        local people = inLog and r.enders or r.givers
        for _, g in ipairs(people or {}) do
          if type(g.x) == "number" and type(g.y) == "number" then
            order = order + 1
            local m = byKey[g.key]
            if not m then
              m = { key = g.key, x = g.x, y = g.y, entries = {}, givers = { g.name }, has = {} }
              byKey[g.key] = m
              list_[#list_ + 1] = m
            end
            if not m.has[r.id] then
              m.has[r.id] = true
              m.entries[#m.entries + 1] = { id = r.id, rank = r.mark.rank, order = order, mark = r.mark }
            end
          end
        end
      end
    end
  end
  for _, m in ipairs(list_) do sort(m.entries, byRankDesc) end

  -- single-link merge of markers closer than d
  if type(d) == "number" and d > 0 and #list_ > 1 then
    local parent = {}
    for i = 1, #list_ do parent[i] = i end
    local function root(i) while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end return i end
    local d2 = d * d
    for i = 1, #list_ do
      for j = i + 1, #list_ do
        local dx, dy = list_[i].x - list_[j].x, list_[i].y - list_[j].y
        if dx * dx + dy * dy < d2 then
          local a, b = root(i), root(j)
          if a ~= b then if a < b then parent[b] = a else parent[a] = b end end
        end
      end
    end
    local groups, gorder = {}, {}
    for i, m in ipairs(list_) do
      local r = root(i)
      if not groups[r] then groups[r] = {}; gorder[#gorder + 1] = r end
      table.insert(groups[r], m)
    end
    local merged = {}
    for _, r in ipairs(gorder) do
      local ms = groups[r]
      if #ms == 1 then
        merged[#merged + 1] = ms[1]
      else
        local top = ms[1]
        for _, m in ipairs(ms) do
          if byRankDesc(m.entries[1], top.entries[1]) then top = m end
        end
        local one = { key = top.key, x = top.x, y = top.y, entries = {}, givers = {}, keys = {} }
        local seenG, seenQ = {}, {}
        local function addG(m)
          one.keys[#one.keys + 1] = m.key
          for _, n in ipairs(m.givers) do
            if not seenG[n] then seenG[n] = true; one.givers[#one.givers + 1] = n end
          end
          -- a quest whose two givers merged is listed once
          for _, e in ipairs(m.entries) do
            if not seenQ[e.id] then seenQ[e.id] = true; one.entries[#one.entries + 1] = e end
          end
        end
        addG(top)
        for _, m in ipairs(ms) do if m ~= top then addG(m) end end
        sort(one.entries, byRankDesc)
        merged[#merged + 1] = one
      end
    end
    list_ = merged
  end

  local out = {}
  for _, m in ipairs(list_) do
    local top = m.entries[1].mark
    local ids = {}
    for _, e in ipairs(m.entries) do ids[#ids + 1] = e.id end
    out[#out + 1] = { key = m.key, x = m.x, y = m.y, name = m.givers[1], mark = top.mark, colour = top.colour,
      need = top.need, count = #ids, ids = ids, givers = m.givers, keys = m.keys or { m.key }, rank = top.rank }
  end
  -- least useful first, so the most useful is drawn last (on top)
  sort(out, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.count ~= b.count then return a.count < b.count end
    return a.key > b.key
  end)
  return out
end

-- View.markers(zoneKey, env [, opts]) -> { { key, x, y, name, mark, colour, need, count, ids, givers, keys, rank } }
--   opts.merge: single-link merge distance in map units; opts.unsure = true: the "Might be for you" quests too
--   (left out by default: Candle cannot say they are for this character).
--   The merge distance is rounded to 0.01 map units, and a zone keeps at most View.MARK_SLOTS answers (review LG4: a
--   window being resized asks with a new distance every frame); past that its kept answers are dropped and made again.
View.MARK_SLOTS = 8
function View.markers(zoneKey, env, opts)
  env = type(env) == "table" and env or {}
  opts = type(opts) == "table" and opts or {}
  local d = tonumber(opts.merge)
  if d and d > 0 and d < math.huge then d = math.floor(d * 100 + 0.5) / 100 else d = nil end
  if d == 0 then d = nil end
  local u = opts.unsure == true
  local full, zs = fullOf(zoneKey, env)
  local key = tostring(d or 0) .. "|" .. (u and "u" or "")
  local m = zs.marks[key]
  if not m then
    if zs.nMarks >= View.MARK_SLOTS then zs.marks, zs.nMarks = {}, 0 end
    m = markersOf(full, d, u)
    zs.marks[key] = m
    zs.nMarks = zs.nMarks + 1
  end
  return m
end
