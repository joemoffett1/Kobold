-- Kobold's Candle: goals, the quests a player pinned (PLAN.md 4.5, M6, 5b "Goals").
-- A goal is only a note the player keeps: nothing here tracks a quest in the game's tracker or log (PLAN 3.8).
-- Saved per character as KoboldsCandleDB.goals["Name-Realm"] = { questId, ... } (PLAN 3.6), read through Core's
-- typed readers. Only the character playing edits its own list; another saved character's goals are shown, never
-- changed. Reads NS.DB, NS.Chains and NS.saved inside functions only.
--
--   NS.Goals.has(id [, charKey])        is this quest a goal (of the character playing, or of charKey)?
--   NS.Goals.add(id)  -> ok, why         pin a goal for the character playing
--   NS.Goals.remove(id) -> ok, why       unpin it
--   NS.Goals.list([charKey]) -> ids      in the order they were pinned
--   NS.Goals.onChange(fn)                fn(charKey) after every add / remove
--   NS.Goals.summary(id, env)            what the Goals page shows for one goal (below)
--   NS.Goals.MAX                         the most goals a character keeps (50)
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Goals = {}
NS.Goals = Goals

Goals.MAX = 50

local listeners = {}

-- The saved root's goals table, through Core when it is there (NS.saved ensures `goals`), else the bare global.
local function goalsRoot()
  if type(NS.saved) == "function" then
    local ok, db = pcall(NS.saved)
    if ok and type(db) == "table" then
      if type(NS.rdObj) == "function" then return NS.rdObj(db, "goals") end
      if type(db.goals) ~= "table" then db.goals = {} end
      return db.goals
    end
  end
  if type(KoboldsCandleDB) ~= "table" then KoboldsCandleDB = {} end
  if type(KoboldsCandleDB.goals) ~= "table" then KoboldsCandleDB.goals = {} end
  return KoboldsCandleDB.goals
end

local function me()
  if type(NS.charKey) == "function" then
    local ok, k = pcall(NS.charKey)
    if ok and type(k) == "string" and k ~= "" then return k end
  end
  return nil
end
Goals.me = me

-- A character's list, made sound: whole positive numbers, each once, at most MAX (the first MAX kept).
local function read(charKey)
  if type(charKey) ~= "string" or charKey == "" then return {} end
  local root = goalsRoot()
  local raw
  if type(NS.rdArr) == "function" then
    if root[charKey] == nil then return {} end
    raw = NS.rdArr(root, charKey, {})
  else
    raw = type(root[charKey]) == "table" and root[charKey] or {}
  end
  local out, seen, changed = {}, {}, false
  for _, v in ipairs(raw) do
    local id = tonumber(v)
    if id and id > 0 and id == math.floor(id) and not seen[id] and #out < Goals.MAX then
      seen[id] = true
      out[#out + 1] = id
      if id ~= v then changed = true end
    else
      changed = true
    end
  end
  if changed or #out ~= #raw then
    if #out > 0 then root[charKey] = out else root[charKey] = nil end
  end
  return out
end

local function write(charKey, ids)
  local root = goalsRoot()
  if #ids > 0 then root[charKey] = ids else root[charKey] = nil end
end

local function fire(charKey)
  for _, fn in ipairs(listeners) do pcall(fn, charKey) end
end

function Goals.onChange(fn)
  if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- Goals.list([charKey]) -> a copy of the ids (the character playing when charKey is nil)
function Goals.list(charKey)
  local out = {}
  for i, id in ipairs(read(charKey or me())) do out[i] = id end
  return out
end

function Goals.has(id, charKey)
  id = tonumber(id)
  if not id then return false end
  for _, x in ipairs(read(charKey or me())) do if x == id then return true end end
  return false
end

-- Can this character's goals be changed here? Only the character playing's.
function Goals.canEdit(charKey)
  return charKey == nil or charKey == me()
end

local function inData(id)
  local DB = NS.DB
  if not DB or type(DB.quest) ~= "function" then return true end    -- nothing to check against: take it
  return (DB.quest(id, "A") or DB.quest(id, "H")) ~= nil
end

-- Goals.add(id) -> true | false, why
function Goals.add(id)
  id = tonumber(id)
  if not id or id <= 0 or id ~= math.floor(id) then return false, "not a quest id" end
  local key = me()
  if not key then return false, "your character has not been read yet" end
  if not inData(id) then return false, "quest " .. id .. " is not in the data" end
  local ids = read(key)
  for _, x in ipairs(ids) do if x == id then return false, "already a goal" end end
  if #ids >= Goals.MAX then return false, "you have " .. Goals.MAX .. " goals, the most Candle keeps: remove one first" end
  ids[#ids + 1] = id
  write(key, ids)
  fire(key)
  return true
end

-- Goals.remove(id) -> true | false, why
function Goals.remove(id)
  id = tonumber(id)
  if not id then return false, "not a quest id" end
  local key = me()
  if not key then return false, "your character has not been read yet" end
  local ids, out, found = read(key), {}, false
  for _, x in ipairs(ids) do
    if x == id then found = true else out[#out + 1] = x end
  end
  if not found then return false, "not a goal" end
  write(key, out)
  fire(key)
  return true
end

-- Goals.summary(id, env) -> {
--   id, name, state (the goal quest's own), done, total, left (steps not done), next = { id, name, state, any } | nil,
--   reachable, why, warnings = Chains.goal's, locks = { names the path locks out }, finished (the goal is done),
--   goal = the whole Chains.goal result }
function Goals.summary(id, env)
  env = env or {}
  local C = NS.Chains
  if not C or type(C.goal) ~= "function" then return nil end
  local g = C.goal(id, env)
  local last = g.steps[#g.steps]
  local out = {
    id = id, name = g.name, state = last and last.state or "missing", done = g.done, total = g.total,
    left = g.total - g.done, reachable = g.reachable, why = g.why, warnings = g.warnings, locks = {}, goal = g,
    finished = last ~= nil and last.state == "done",
  }
  if g.next then
    out.next = { id = g.next.id, name = g.next.name, state = g.next.state, any = g.next.any and #g.next.any or nil }
  end
  local seen = {}
  for _, w in ipairs(g.warnings) do
    if w.kind == "exclusive" and w.quest and not seen[w.quest] then
      seen[w.quest] = true
      out.locks[#out.locks + 1] = NS.Rules and NS.Rules.tagged(w.quest, env) or tostring(w.quest)
    end
  end
  return out
end

-- Goals.summaries(env [, charKey]) -> one summary per goal, in the order pinned
function Goals.summaries(env, charKey)
  local out = {}
  for _, id in ipairs(Goals.list(charKey)) do
    local ok, s = pcall(Goals.summary, id, env)
    if ok and s then out[#out + 1] = s end
  end
  return out
end
