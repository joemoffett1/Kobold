-- Kobold's Candle: the game adapter. Builds `env` (PLAN.md 3.3), the character as the logic sees it, from the
-- client, and saves the character under KoboldsCandleDB.chars (3.6) at login and on every turn in.
--
--   NS.env()            the current character's env (cached; a new table whenever something in it changed)
--   NS.env(charKey)     a saved character's env (log empty; skills, rep, spells, grey range not known); nil if none
--   NS.envVersion()     grows whenever any env changes; caches key on it
--   NS.Game.setMark(id, "done" | "ignore" | nil [, charKey])   the player's own marks
--   NS.Game.has("C_QuestLog.GetTrivialRange")   whether the client has that call
--   NS.Game.saveChar()  write the current character to chars now
--   NS.Game.noteTaxi({nodeIDs} [, charKey])   flight points the character knows (the collector, at the flight map)
--   NS.Game.spot()                            where the character stands: uiMapID, x, y (percent), or nil
--   env.taxi = { [nodeID] = true } (a copy of chars[key].taxi), env.spot = Game.spot on the env of the character
--   playing: what Travel.lua ("Getting there") reads
--
-- Every game call is checked with type() and wrapped in pcall; a missing call gives "not known" (nil), never an
-- error. Nothing here accepts or completes a quest. Since 2026-11-19 (the QUEST item, notes/actions.md) three actions
-- the player asks for with a button of Candle's are here, each game-changing call in ONE local function reached only
-- through Game.track / Game.share / Game.abandon (tests/lua/noauto_test.lua checks where the names stand):
--   NS.Game.track(questId [, on]) -> ok, why    track / stop tracking (the game's own state; Candle's own set when the
--                                               game does not take it)
--   NS.Game.canShare(questId) -> ok, why        NS.Game.share(questId) -> ok, why
--   NS.Game.abandon(questId) -> ok, why         shows the GAME's own "are you sure"; the game abandons on its yes
--   NS.Game.trackReset() -> ok, why             forget Candle's own tracked set and use the game's again (refused,
--                                               nothing cleared, when no call reads the game's tracking)
--   NS.Game.chatLink(itemId [, variant]) -> ok, why         (2026-12-14, the shelf tabs' review MF1) a shift-click on an item row of
--                                               the Items / Professions tab puts the game's own link into the chat box
--                                               the player has open; true only on the game's own true (noauto rule 10)
--   NS.Game.chatLinkDebug() -> one line         what the last such shift-click found (M1-086; /candle hub link)
--   NS.Game.tryOnReward(itemId) -> consumed     Ctrl-left on a reward asks the game's dressing room to preview it
-- More env fields (2026-11-19): tracked ({ [questId] = true } of held quests; nil = not known), trackSrc ("game" |
-- "own"), logCap (the most quests the log holds, nil = the client did not say), and three functions for a held quest:
-- questText(id) (its own description), questTimer(id) (seconds left), questMoney(id) (copper it needs).
--
-- Extra env fields beyond 3.3: key, name, mine (true for the current character), raceId, classId (the game's
-- ids), raceIndex / classIndex (= race / class: Candle's index from NS.DB.raceSet / classSet, which Rules reads
-- first), map (the uiMapID where the character stands, nil = not known), doneSrc ("game" | "flag" | "saved" |
-- "session" | "none"; session has only witnessed hand-ins, done is nil for "none"), logKnown (log is nil when the client gave no log).
-- Added 2026-11-19 (review L1): logInfo ({ [questId] = { name, level, header } } from the log walk: the game's title,
-- level and the header it is filed under), logPartial (true when the game says more quests are held than env.log
-- has), skill / skillAll (profession skill by skill line id; skillAll = false when the source may miss some, then a
-- skill not listed is "not known"), repNote(factionId, value) (Rules says which values a requirement compares to),
-- logOrder (held quest ids in the log's own order from the same walk; nil when the log is not known; the order alone
-- moving updates it on the env in use, no new env).
--
--   NS.charList()       { { key, text }, ... } saved characters, the one playing first (the shell's dropdown)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Game = NS.Game or {}
NS.Game = Game
Game.probes = Game.probes or {}   -- what the client answered (saved with the look probes, Skin.record)

local type, pairs, ipairs, pcall, tostring, tonumber, select = type, pairs, ipairs, pcall, tostring, tonumber, select

---------------------------------------------------------------------------------------------------------------
-- Calling the client
---------------------------------------------------------------------------------------------------------------

-- "C_QuestLog.GetInfo" -> the function, or nil
local function fnAt(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return type(t) == "function" and t or nil
end
Game.fnAt = fnAt

function Game.has(path) return fnAt(path) ~= nil end

local function pass(ok, ...)
  if ok then return ... end
  return nil
end

-- The call's returns, or nothing when it is missing or raised an error.
local function call(path, ...)
  local fn = fnAt(path)
  if not fn then return nil end
  return pass(pcall(fn, ...))
end
Game.call = call

-- The game writes the combat log to disk. Candle never reads it. These two flags live only until
-- reload, and no login, event or timer starts or stops logging. Only Settings' confirmed clicks write.
local logStarted, restoreAdvanced = false, false
local ADVANCED = "advancedCombatLogging"
Game.COMBAT_LOG_HELP = "Check Advanced Combat Logging in Network. Use /combatlog to toggle."
local function combatLogging(on)
  if on ~= nil then call("LoggingCombat", on) end
  return call("LoggingCombat")
end

local function advancedLogging(on)
  local setter = Game.has("C_CVar.SetCVar") and "C_CVar.SetCVar" or "SetCVar"
  if on ~= nil then call(setter, ADVANCED, on and 1 or 0) end
  local value = call(Game.has("C_CVar.GetCVar") and "C_CVar.GetCVar" or "GetCVar", ADVANCED)
  if value == "1" or value == 1 or value == true then return true end
  if value == "0" or value == 0 or value == false then return false, Game.has(setter) end
end

function Game.combatLogState()
  local running = combatLogging()
  if running == true then return logStarted and "on" or "other" end
  if running ~= false then return "manual" end
  logStarted = false
  if restoreAdvanced then return "restore" end
  local current, writable = advancedLogging()
  if current == nil or (not current and not writable) then return "manual" end
  return "off", current
end

function Game.setCombatLog(on)
  -- Recheck after the warning. A player or another addon may have started a log meanwhile.
  local state, current = Game.combatLogState()
  if on then
    if state ~= "off" then return false, Game.COMBAT_LOG_HELP end
    if not current then
      local enabled = advancedLogging(true)
      restoreAdvanced = enabled ~= false
      if enabled == nil then return false, "Check Advanced Combat Logging in Network or choose Restore." end
      if not enabled then return false, Game.COMBAT_LOG_HELP end
    end
    local running = combatLogging(true)
    if running == true then logStarted = true return true end
    if running ~= false then return false, Game.COMBAT_LOG_HELP end
    -- Start failed and the game confirms logging is off. Undo only the setting we changed.
  elseif state == "on" then
    if combatLogging(false) ~= false then return false, "Check the log. Use /combatlog if still recording." end
    logStarted = false
  elseif state ~= "restore" then
    return false, "No recording started by Candle to stop."
  end
  if restoreAdvanced then
    local enabled = advancedLogging()
    if enabled == nil or (enabled and advancedLogging(false) ~= false) then
      return false, "Check Advanced Combat Logging in Network. It was off before."
    end
    restoreAdvanced = false
  end
  if on then return false, Game.COMBAT_LOG_HELP end
  return true
end

-- One paint reads the player's own saved auction ladder once. History's low and total
-- cannot tell us what a stack costs. Only use actual units at recorded price tiers.
function Game.auctionStackReader()
  local items = call("KoboldsShinyNS.realmItems")
  if type(items) ~= "table" then return nil end
  return function(item, count)
    local line = items[item]
    if type(line) ~= "string" or type(count) ~= "number" or count < 1 then return nil end
    local total, tiers = line:match("^%d+;(%d+);(.+)$")
    if not total or tonumber(total) < count then return nil end
    local cost, last = 0, 0
    for tier in (tiers .. ","):gmatch("([^,]*),") do
      local price, qty = tier:match("^(%d+):(%d+)$")
      price, qty = tonumber(price), tonumber(qty)
      if not price or price <= last or price >= math.huge or qty < 1 then return nil end
      local take = math.min(count, qty)
      cost, last, count = cost + take * price, price, count - take
      if count == 0 then return cost end
    end
  end
end

-- No action on load or selection. The optional link only opens the matching ledger page.
function Game.writLedger()
  if Game.has("KoboldsShinyNS.showPage") and Game.has("KoboldsShinyNS.writSelect") then
    return function(item)
      call("KoboldsShinyNS.showPage", "writs")
      call("KoboldsShinyNS.writSelect", item)
    end
  end
end

function Game.crateLedger()
  if Game.has("KoboldsShinyNS.showPage") and Game.has("KoboldsShinyNS.crateSelect") then
    return function(item)
      call("KoboldsShinyNS.showPage", "crates")
      call("KoboldsShinyNS.crateSelect", item)
    end
  end
end

-- A quote for one item in copper. Shiny's public history reader selects the character's realm and
-- faction. A later scan with no stock supersedes older quotes. Both addons are optional and read only.
function Game.auctionPrice(item)
  if type(item) ~= "number" or item <= 0 then return nil end
  local function price(p)
    if type(p) == "number" and p > 0 and p < math.huge and p == math.floor(p) then return p end
  end
  local history = call("KoboldsShinyHistory.readings", item)
  local last = type(history) == "table" and history[#history]
  if type(last) == "table" and type(last.qty) == "number" and last.qty > 0 and price(last.low) then
    -- Scan days start at 2020-01-01 UTC (KoboldsShiny.lua, DAY_ZERO).
    local now, day = call("time"), last.day
    if type(now) == "number" and type(day) == "number" and day >= 0 and day == math.floor(day) then
      local age = math.floor((now - 1577836800) / 86400) - day
      if age >= 0 then return last.low, age end
    end
    return last.low
  end
  return price(call("Auctionator.API.v1.GetAuctionPriceByItemID", "KoboldsCandle", item))
end

---------------------------------------------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------------------------------------------

local version = 0
local dirty = { unit = true, done = true, log = true, skill = true, track = true }
local cur = nil              -- the current env, rebuilt when something changed
local unit = {}              -- side, race, class, level, ids, name
local levelSeen = nil        -- PLAYER_LEVEL_UP's level, until UnitLevel catches up
local doneSet, doneN, doneSrc = {}, 0, "none"
local pending = {}           -- turned in this session, not yet in the game's completed list
local repeatChecks = {}      -- repeatable ID -> remaining history reads, never proof of completion
local logSet, logKey, logKnown = {}, "", false
local altCache = {}          -- charKey -> { v = version, env = env }
local mapCache = {}

local function bump() version = version + 1 cur = nil end
Game.bumps = 0                 -- how many times the env version moved (tests)
local realBump = bump
bump = function() Game.bumps = Game.bumps + 1 realBump() end

local SIDES = { Horde = "H", Alliance = "A" }

local function mapSet(fnName, id)
  local db = NS.DB
  if type(db) ~= "table" or type(db[fnName]) ~= "function" or id == nil then return nil end
  local ok, v = pcall(db[fnName], id)
  if ok then return v end
  return nil
end

local function effectiveLevel(fallback)
  local lv = call("UnitEffectiveLevel", "player")
  return type(lv) == "number" and lv > 0 and lv or fallback
end

local function readUnit()
  local u = {}
  local eng = call("UnitFactionGroup", "player")
  u.side = SIDES[eng]
  local raceName, _, raceId = call("UnitRace", "player")
  local className, _, classId = call("UnitClass", "player")
  u.raceId = tonumber(raceId)
  u.classId = tonumber(classId)
  -- as the client writes them, for the reader's markers in quest text (Box.readerText, P2-046); UnitSex has not
  -- been seen on this client: 3 is taken to be female, anything else shows a marker's first form
  u.raceName = type(raceName) == "string" and raceName ~= "" and raceName or nil
  u.className = type(className) == "string" and className ~= "" and className or nil
  u.sex = tonumber((call("UnitSex", "player")))
  u.race = mapSet("raceSet", u.raceId)
  u.class = mapSet("classSet", u.classId)
  local lv = tonumber((call("UnitLevel", "player")))
  if levelSeen and lv and lv < levelSeen then u.levelPending = true end
  if levelSeen and (not lv or lv < levelSeen) then lv = levelSeen end
  u.level = lv
  u.effectiveLevel = u.levelPending and lv or effectiveLevel(lv)
  u.name = call("UnitName", "player")
  local map = tonumber((call("C_Map.GetBestMapForUnit", "player")))
  u.map = map and map > 0 and map or nil
  local range = call("C_QuestLog.GetTrivialRange")
  u.trivial = type(range) == "number" and range or nil
  return u
end

-- The map is not compared: where the character stands changes no list (review R9); refresh puts it on the env in
-- place.
local function sameUnit(a, b)
  if a.effectiveLevel ~= b.effectiveLevel or a.levelPending ~= b.levelPending then return false end
  for _, k in ipairs({ "side", "race", "class", "level", "raceId", "classId", "name", "trivial", "raceName", "className", "sex" }) do
    if a[k] ~= b[k] then return false end
  end
  return true
end

-- The completed list. "game": the full list; "flag": asked one quest at a time; "saved": the saved character's
-- list (the client has neither call); "none": nothing known.
-- At login the client may give an empty completed list before it has the real one (review R6): while `loginGrace`
-- lasts (until the read 30 s after entering the world) an empty list with a saved list behind it is not "nothing
-- done": the saved list is used (src "saved") and the game is asked again at 3, 10 and 30 s.
local loginGrace = true
local function savedDone()
  local key = NS.charKey and NS.charKey()
  local c = key and Game.savedChar(key)
  if c and type(c.done) == "string" then
    local set, n = Game.parseDone(c.done)
    if n > 0 then return set, n end
  end
  return nil
end

local function readDone()
  local list = call("C_QuestLog.GetAllCompletedQuestIDs")
  if type(list) == "table" and #list == 0 and loginGrace then
    local set, n = savedDone()
    if set then
      for id in pairs(pending) do if not set[id] then set[id] = true n = n + 1 end end
      Game.probes.doneEmpty = "an empty completed list was answered at login; the saved list stood in"
      return set, n, "saved"
    end
  end
  if type(list) == "table" then
    local set, n = {}, 0
    for _, id in ipairs(list) do
      if type(id) == "number" and not set[id] then set[id] = true n = n + 1 end
    end
    for id in pairs(pending) do
      if set[id] then pending[id] = nil
      else set[id] = true n = n + 1 end
    end
    return set, n, "game"
  end
  if fnAt("C_QuestLog.IsQuestFlaggedCompleted") then
    local seen = {}
    for id in pairs(pending) do seen[id] = true end
    local set = setmetatable({}, { __index = function(_, id)
      if seen[id] == nil then
        local v = call("C_QuestLog.IsQuestFlaggedCompleted", id)
        seen[id] = v == true
      end
      return seen[id] or nil
    end })
    return set, nil, "flag"
  end
  local key = NS.charKey and NS.charKey()
  local c = key and Game.savedChar(key)
  if c and type(c.done) == "string" then
    local set, n = Game.parseDone(c.done)
    for id in pairs(pending) do if not set[id] then set[id] = true n = n + 1 end end
    return set, n, "saved"
  end
  local set, n = {}, 0
  for id in pairs(pending) do set[id] = true n = n + 1 end
  -- A confirmed hand-in is still evidence without an API or saved list. Absence from this set says nothing.
  return set, n, n > 0 and "session" or "none"
end

local function sameDone(a, an, asrc, b, bn, bsrc)
  -- A lazy flag table caches both positive and negative answers. On history invalidation read new flags,
  -- even when QUEST_REMOVED has already refreshed the log and nothing else would invalidate the lists.
  if asrc ~= bsrc or asrc == "flag" then return false end
  if an ~= bn then return false end
  for id in pairs(a) do if not b[id] then return false end end
  return true
end

-- The quest log walk: { [questId] = "active" | "ready" | "failed" }, plus what the walk saw of each quest
-- (logInfo: name, level, the header it is under) and whether quests are missing (partial).
-- Review R3 feared that a folded header hides its quests from the walk. On Forever that was NOT seen: the map probe's
-- walk found all 19 quests with 8 of 11 headers folded (PLAN.md 7, "The map probe's answers"). What follows is a
-- guard for a case not seen: Candle never unfolds a header (that would change the game's log), every id seen in the
-- log this session is remembered (per character) and, when a walk lacks one, it is kept while the game still says
-- the character is on it (C_QuestLog.IsOnQuest, guarded; Game.probes.logKeep records which answered). Without that
-- call a missing id is dropped, as before.
local held = {}              -- [charKey] = { [questId] = logInfo entry }
local function heldOf()
  local key = (NS.charKey and NS.charKey()) or "-"
  local h = held[key]
  if not h then h = {}; held[key] = h end
  return h
end
local function logState(id)
  if call("C_QuestLog.IsFailed", id) == true then return "failed" end
  if call("C_QuestLog.ReadyForTurnIn", id) == true or call("C_QuestLog.IsComplete", id) == true then return "ready" end
  return "active"
end
-- Which of a held quest's objectives the game says are finished ("10": the first done, the second not; "" when the
-- game gives none): in the log's key, so the env moves exactly when an objective finishes or un-finishes (its spots
-- go from the map at once, seen in game 2026-12-14), never for a kill that finishes nothing (the counts are not in it)
local function doneKey(id)
  local objs = call("C_QuestLog.GetQuestObjectives", id)
  if type(objs) ~= "table" then return "" end
  local b = {}
  for i, o in ipairs(objs) do b[i] = (type(o) == "table" and o.finished == true) and "1" or "0" end
  return table.concat(b)
end

local function readLog()
  local num, numQuests = call("C_QuestLog.GetNumQuestLogEntries")
  num, numQuests = tonumber(num), tonumber(numQuests)
  if not num then return {}, "", false, {}, false end
  local set, ids, info = {}, {}, {}
  local header, folded = nil, false
  for i = 1, math.min(num, 200) do
    local id
    local e = call("C_QuestLog.GetInfo", i)
    if type(e) == "table" then
      if e.isHeader then
        header = type(e.title) == "string" and e.title or nil
        if e.isCollapsed == true then folded = true end
      else
        id = tonumber(e.questID)
      end
    else
      id = tonumber((call("C_QuestLog.GetQuestIDForLogIndex", i)))
    end
    if id and id > 0 and not set[id] then
      set[id] = logState(id)
      ids[#ids + 1] = id
      info[id] = { name = type(e) == "table" and type(e.title) == "string" and e.title or nil,
        level = type(e) == "table" and tonumber(e.level) or nil, header = header,
        difficultyLevel = type(e) == "table" and tonumber(e.difficultyLevel) or nil,
        isScaling = type(e) == "table" and e.isScaling == true or nil }
    end
  end
  local walked = #ids
  local h = heldOf()
  local canAsk = fnAt("C_QuestLog.IsOnQuest") ~= nil
  for id, li in pairs(h) do
    if not set[id] then
      local on = canAsk and call("C_QuestLog.IsOnQuest", id) or nil
      if on == true then
        set[id] = logState(id)
        ids[#ids + 1] = id
        info[id] = li
        Game.probes.logKeep = "C_QuestLog.IsOnQuest"
      else
        h[id] = nil                                -- gone (or no way to ask): forgotten
      end
    end
  end
  if not canAsk then Game.probes.logKeep = "none" end
  for _, id in ipairs(ids) do
    local li = info[id]
    if not li.name then
      local t = call("C_QuestLog.GetTitleForQuestID", id)
      if type(t) == "string" then li.name = t end
    end
    h[id] = li
  end
  if folded then Game.probes.logFolded = "a folded header was seen in the log walk" end
  local order = {}                                 -- the log's own order (the walk's, then the ids kept), before the sort
  for i, id in ipairs(ids) do order[i] = id end
  table.sort(ids)
  local parts = {}
  -- the game's title and header are in the key too: a quest the data lacks is shown by them (review R4)
  for i, id in ipairs(ids) do
    parts[i] = id .. "=" .. set[id] .. "=" .. tostring(info[id].name) .. "=" .. tostring(info[id].header)
      .. "=" .. tostring(info[id].level) .. "=" .. tostring(info[id].difficultyLevel) .. "=" .. tostring(info[id].isScaling)
      .. "=" .. doneKey(id)
  end
  -- partial: the game says more quests are held than Candle has (some stay hidden under a folded header)
  local partial = numQuests ~= nil and numQuests > #ids
  if numQuests and numQuests > walked then
    Game.probes.logWalk = "walked " .. walked .. " of " .. numQuests .. " quests, kept " .. (#ids - walked)
  end
  return set, table.concat(parts, ",") .. (partial and "|p" or ""), true, info, partial, order
end
Game.forgetLog = function(id) local h = heldOf() if id then h[id] = nil else for k in pairs(h) do h[k] = nil end end end

local logInfo, logPartial = {}, false
local logOrder = nil         -- held quest ids in the log's order (env.logOrder; review GM13 d), nil = not known
local skillSet, skillAll, skillSrc = nil, nil, nil
local readSkills    -- below

local function sameSkill(a, aAll, b, bAll)
  if (a == nil) ~= (b == nil) or aAll ~= bAll then return false end
  if a == nil then return true end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function refresh()
  local changed = false
  -- Scaling can change on a log update without a player level-up.
  if dirty.log and not dirty.unit and effectiveLevel(unit.level) ~= unit.effectiveLevel then dirty.unit = true end
  if dirty.unit then
    dirty.unit = false
    local u = readUnit()
    if not sameUnit(u, unit) then unit = u changed = true
    else
      unit.map = u.map                         -- where the character stands: no new env (review R9)
      if cur then cur.map = u.map end
    end
  end
  if dirty.skill then
    dirty.skill = false
    local t, all, src = readSkills()
    if not sameSkill(t, all, skillSet, skillAll) then skillSet, skillAll, skillSrc = t, all, src changed = true end
  end
  if dirty.done then
    dirty.done = false
    local set, n, src = readDone()
    if not sameDone(set, n, src, doneSet, doneN, doneSrc) then
      doneSet, doneN, doneSrc = set, n, src
      changed = true
    end
    -- Charge one read even when removal and several log updates arrive together.
    for id, left in pairs(repeatChecks) do
      repeatChecks[id] = left > 1 and not doneSet[id] and left - 1 or nil
    end
  end
  if dirty.log then
    dirty.log = false
    local set, key, known, info, partial, order = readLog()
    if key ~= logKey or known ~= logKnown then
      logSet, logKey, logKnown, logInfo, logPartial = set, key, known, info or {}, partial == true
      changed = true
      dirty.track = true
      if known and Game.pruneOwn then Game.pruneOwn() end    -- the own tracked set loses quests no longer held (QA13)
    end
    -- the order alone moving makes no new env (as the map, above): the env in use carries the new order
    logOrder = known and order or nil
    if cur then cur.logOrder = logOrder end
  end
  if dirty.track then
    dirty.track = false
    if Game.readTrackNow() then changed = true end
  end
  if changed then bump() end
end
Game.refresh = refresh

-- Something env carries changed outside the game's events (a setting such as the Soon window): new env.
function Game.changed() bump() end

function Game.invalidate(what)
  if what then dirty[what] = true
  else dirty.unit, dirty.done, dirty.log, dirty.skill, dirty.track = true, true, true, true, true end
end

---------------------------------------------------------------------------------------------------------------
-- Functions on env
---------------------------------------------------------------------------------------------------------------

local function notKnown() return nil end

-- The first result is the normal colour, the second the mouse highlight. Use the stable font names from
-- the survey. Only the five RelativeContentDifficulty values are valid (the converter defaults to yellow).
local difficultyFonts = { QuestDifficulty_Trivial = "grey", QuestDifficulty_Standard = "green",
  QuestDifficulty_Difficult = "yellow", QuestDifficulty_VeryDifficult = "orange", QuestDifficulty_Impossible = "red" }
local function difficultyKey(c)
  if type(c) == "table" then return difficultyFonts[c.font] end
end

local function questDifficulty(id)
  if call("HaveQuestData", id) == false then return nil end
  local n = call("C_PlayerInfo.GetContentDifficultyQuestForPlayer", id)
  if type(n) ~= "number" or n < 0 or n > 4 or n % 1 ~= 0 then return nil end
  return difficultyKey(call("GetDifficultyColor", n))
end

local function questLevel(id)
  if call("HaveQuestData", id) == false then return nil end
  return call("C_QuestLog.GetQuestDifficultyLevel", id)
end

local function levelDifficulty(level, scaling)
  return difficultyKey(call("GetQuestDifficultyColor", level, scaling))
end

-- The game's own grey answer for one quest: true | false | nil.
local function isTrivial(id)
  local v = call("C_QuestLog.IsQuestTrivial", id)
  if type(v) == "boolean" then return v end
  return nil
end

-- { name, parent, type } from C_Map.GetMapInfo, cached (map names do not change in a session).
local function mapInfo(uiMapID)
  if type(uiMapID) ~= "number" then return nil end
  local c = mapCache[uiMapID]
  if c == nil then
    c = false
    local m = call("C_Map.GetMapInfo", uiMapID)
    if type(m) == "table" and type(m.name) == "string" then
      c = { name = m.name, parent = tonumber(m.parentMapID), type = tonumber(m.mapType) }
    end
    mapCache[uiMapID] = c
  end
  return c or nil
end
Game.mapInfo = mapInfo

-- spell(id): true when the client says the character knows it; nil otherwise. A "no" is reported as nil (not
-- known) until the survey shows these calls answer "no" correctly on Forever (neither is named in PLAN.md 2.3).
local function spellKnown(id)
  if type(id) ~= "number" then return nil end
  local a = call("IsPlayerSpell", id)
  if a == true then Game.probes.spell = "IsPlayerSpell answers true" return true end
  local b = call("IsSpellKnown", id)
  if b == true then Game.probes.spell = "IsSpellKnown answers true" return true end
  -- a "no" is not believed yet; what the calls said is recorded so the owner's file shows whether they answer it
  if not Game.probes.spell and (a == false or b == false) then Game.probes.spell = "answers false (not used)" end
  return nil
end

-- Reputation, U6: a table that asks the client per faction when read; nil when the client has neither call.
-- A faction the client gives nothing for reads nil (not known for that faction).
local function readRep(fid)
  local v
  if fnAt("C_Reputation.GetFactionDataByID") then
    local d = call("C_Reputation.GetFactionDataByID", fid)
    if type(d) == "table" and type(d.currentStanding) == "number" then v = d.currentStanding end
  end
  if v == nil and fnAt("GetFactionInfoByID") then
    local name, _, _, _, _, value = call("GetFactionInfoByID", fid)
    if name ~= nil and type(value) == "number" then v = value end
  end
  return v
end

local repSeen = nil          -- the current env's reputation memo: [factionId] = value | false (not known)
local repUsed = {}           -- [factionId] = { [value] = true }: the values requirements compare against (Rules)
local function repNote(fid, val)
  if type(fid) ~= "number" or type(val) ~= "number" then return end
  local t = repUsed[fid]
  if not t then t = {}; repUsed[fid] = t end
  t[val] = true
end

local function repTable()
  if not fnAt("C_Reputation.GetFactionDataByID") and not fnAt("GetFactionInfoByID") then repSeen = nil return nil end
  local seen = {}
  repSeen = seen
  return setmetatable({}, { __index = function(_, fid)
    if type(fid) ~= "number" then return nil end
    if seen[fid] == nil then
      local v = readRep(fid)
      seen[fid] = v == nil and false or v
    end
    return seen[fid] or nil
  end })
end

-- UPDATE_FACTION (review R9): the factions read so far are read again; a new env only when a value some requirement
-- compares against changed its answer (or, for a faction no requirement noted, when its value changed). Otherwise the
-- memo takes the new values in place. At most one check every 2 seconds.
local REP_EVERY = 2
local repLast, repWaiting = nil, false
local function now()
  local t = call("GetTime")
  return type(t) == "number" and t or nil
end
local function answers(v, val) if v == false or v == nil then return nil end return v >= val end
function Game.repCheck()
  repWaiting = false
  repLast = now()
  local seen = repSeen
  if not seen then return false end
  local moved = false
  local fresh = {}
  for fid, old in pairs(seen) do
    local v = readRep(fid)
    if v == nil then v = false end
    fresh[fid] = v
    if v ~= old then
      local used = repUsed[fid]
      if used and next(used) then
        for val in pairs(used) do
          if answers(old, val) ~= answers(v, val) then moved = true end
        end
      else
        moved = true
      end
    end
  end
  if moved then bump() return true end
  for fid, v in pairs(fresh) do seen[fid] = v end
  return false
end
local function repChanged()
  local t = now()
  if repLast == nil or t == nil or t - repLast >= REP_EVERY or type(NS.after) ~= "function" then
    Game.repCheck()
  elseif not repWaiting then
    repWaiting = true
    NS.after(REP_EVERY - (t - repLast), function() Game.repCheck() end)
  end
end

-- Profession skill (review R5). PLAN.md 2.3 (U6) records that Forever HAS C_SkillInfo.GetSkillLineInfoByID and does
-- NOT have GetNumSkillLines / GetSkillLineInfo; what C_SkillInfo.GetSkillLineInfoByID answers is not recorded, so it
-- is not called (Game.probes.skillInfoByID says whether it exists). The others are tried, guarded, in this order, and
-- the one that answered is named in Game.probes.skill (saved with the look probes, Skin.record):
--   1. C_TradeSkillUI.GetProfessionInfoBySkillLineID(skillLine) for each skill line (skillLevel). An answer of 0 for
--      EVERY line is not believed alone (review LG8): the next source is asked, and "no profession" stands only when
--      it agrees; otherwise skill is not known.
--   2. GetProfessions() + GetProfessionInfo(index) (skillLevel 3rd, skillLine 7th)
--   3. the classic skill list, GetNumSkillLines + GetSkillLineInfo(i) (name 1st, header 2nd, expanded 3rd, rank 4th),
--      matched by the English skill name (DB.skillName), so only on an English client. Recorded as MISSING on
--      Forever (PLAN.md 2.3, U6): kept for a client that has it.
-- -> { [skillLine] = rank }, all (true: a skill line not listed is not learned), source; or nil (not known).
Game.SKILL_LINES = { 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 129 }
readSkills = function()
  Game.probes.skillInfoByID = fnAt("C_SkillInfo.GetSkillLineInfoByID") and "exists (not called)" or "missing"
  local fn = fnAt("C_TradeSkillUI.GetProfessionInfoBySkillLineID")
  local tradeAllZero = false
  if fn then
    local t, answered, every = {}, 0, true
    for _, line in ipairs(Game.SKILL_LINES) do
      local info = call("C_TradeSkillUI.GetProfessionInfoBySkillLineID", line)
      if type(info) == "table" and type(info.skillLevel) == "number" then
        answered = answered + 1
        if info.skillLevel > 0 then t[line] = info.skillLevel end
      else
        every = false
      end
    end
    if answered > 0 and next(t) ~= nil then
      Game.probes.skill = "C_TradeSkillUI.GetProfessionInfoBySkillLineID (" .. answered .. " of " .. #Game.SKILL_LINES .. ")"
      return t, every, "trade"
    end
    if answered > 0 then
      tradeAllZero = true
      Game.probes.skill = "C_TradeSkillUI.GetProfessionInfoBySkillLineID answered 0 for all " .. answered .. " lines (not believed alone)"
    end
  end
  if fnAt("GetProfessions") and fnAt("GetProfessionInfo") then
    local r = { pcall(fnAt("GetProfessions")) }
    if r[1] then
      local t, any, listed = {}, false, false
      for i = 2, 7 do
        local idx = r[i]
        if type(idx) == "number" then
          listed = true
          local _, _, rank, _, _, _, line = call("GetProfessionInfo", idx)
          if type(rank) == "number" and type(line) == "number" then t[line] = rank; any = true end
        end
      end
      if any then
        Game.probes.skill = "GetProfessions"
        return t, true, "professions"
      end
      if tradeAllZero and not listed then
        -- two sources agree: no profession learned
        Game.probes.skill = "C_TradeSkillUI 0 for every line and GetProfessions lists none: no profession"
        return {}, true, "trade+professions"
      end
    end
  end
  local n = tonumber((call("GetNumSkillLines")))
  if n and n > 0 then
    local D = NS.DB
    local byName = {}
    for _, line in ipairs(Game.SKILL_LINES) do
      local nm = D and type(D.skillName) == "function" and D.skillName(line)
      if type(nm) == "string" then byName[nm:lower()] = line end
    end
    local t, folded = {}, false
    for i = 1, math.min(n, 100) do
      local name, isHeader, expanded, rank = call("GetSkillLineInfo", i)
      if isHeader then
        if expanded ~= true then folded = true end   -- nil (a client that does not say) counts as folded (LG9)
      elseif type(name) == "string" and type(rank) == "number" then
        local line = byName[name:lower()]
        if line then t[line] = rank end
      end
    end
    local loc = call("GetLocale")
    local english = loc == "enUS" or loc == "enGB"
    Game.probes.skill = "GetSkillLineInfo" .. (folded and " (a header folded)" or "") .. (english and "" or " (not English: not matched)")
    if not english and next(t) == nil then return nil, nil, nil end
    return t, (not folded) and english, "skilllines"
  end
  if tradeAllZero then
    Game.probes.skill = "C_TradeSkillUI.GetProfessionInfoBySkillLineID answered 0 for every line and no other source"
      .. " agreed: skill not known"
    return nil, nil, nil
  end
  Game.probes.skill = "none"
  return nil, nil, nil
end
Game.readSkills = function() return readSkills() end

local function soon()
  return NS.rdNum(NS.settings(), "soon", 3, 0, 60, true)
end
-- The settings' switch "Show quests that are not in the game yet" (ticket P2-055; WorldMap.lua owns its setter):
-- off unless the player switched it on. env.showNotInGame carries it to Model.notInGameHidden.
local function showNotInGame()
  return NS.rdBool(NS.settings(), "showNotInGame", false) == true
end

---------------------------------------------------------------------------------------------------------------
-- Saved characters
---------------------------------------------------------------------------------------------------------------

-- "1,2,5" -> set, count
function Game.parseDone(text)
  local set, n = {}, 0
  if type(text) ~= "string" then return set, 0 end
  for d in text:gmatch("%d+") do
    local id = tonumber(d)
    if id and not set[id] then set[id] = true n = n + 1 end
  end
  return set, n
end

function Game.savedChar(key)
  local chars = NS.rdObj(NS.saved(), "chars")
  local c = chars[key]
  if type(c) ~= "table" then return nil end
  return c
end

-- Marks live in the saved character, so they survive and other characters' views can show them.
local function marksOf(key)
  if not key then return {} end
  local chars = NS.rdObj(NS.saved(), "chars")
  local c = NS.rdObj(chars, key)
  local mark = NS.rdObj(c, "mark")
  for id, v in pairs(mark) do
    if type(id) ~= "number" or (v ~= "done" and v ~= "ignore") then mark[id] = nil end
  end
  return mark
end

function Game.setMark(id, value, key)
  key = key or NS.charKey()
  if type(id) ~= "number" or not key then return false end
  if value ~= "done" and value ~= "ignore" then value = nil end
  marksOf(key)[id] = value
  bump()
  return true
end

-- Writes the current character to chars. The done list is written only when it came from the game's full
-- list; an empty list right after login (the client may not have sent it yet) never replaces a saved one.
function Game.saveChar()
  local key = NS.charKey()
  if not key then return false end
  refresh()
  local chars = NS.rdObj(NS.saved(), "chars")
  local c = NS.rdObj(chars, key)
  c.side = unit.side or c.side
  c.race = unit.raceId or c.race
  c.class = unit.classId or c.class
  c.level = unit.level or c.level
  c.at = tonumber((call("time"))) or c.at
  if doneSrc == "game" and not (doneN == 0 and (tonumber(c.doneN) or 0) > 0) then
    local ids = {}
    for id in pairs(doneSet) do ids[#ids + 1] = id end
    table.sort(ids)
    c.done = table.concat(ids, ",")
    c.doneN = #ids
  end
  NS.rdObj(c, "mark")
  NS.rdObj(c, "taxi")
  return true
end

-- Flight points the character knows (chars[key].taxi = { [nodeID] = true }, chars[key].taxiBy = "state"). The
-- collector calls this while the flight map is open, with the nodes the client's flight map says are Current or
-- Reachable. Only adds: a node once known stays known. Returns how many were new.
-- taxiBy says which rule filled the set. Until P2-035 the rule was the node's `isUndiscovered == false`, which is
-- true of every node on Forever (U5), so a set without the mark lists whole continents, the other faction's nodes
-- included: it is emptied here on the first read by the new rule, and env.taxi leaves it out until then.
function Game.noteTaxi(ids, key)
  key = key or NS.charKey()
  if not key or type(ids) ~= "table" then return 0 end
  local c = NS.rdObj(NS.rdObj(NS.saved(), "chars"), key)
  local taxi = NS.rdObj(c, "taxi")
  if c.taxiBy ~= "state" then
    local had = next(taxi) ~= nil
    for id in pairs(taxi) do taxi[id] = nil end
    c.taxiBy = "state"
    if had then bump() end
  end
  for id, v in pairs(taxi) do
    if type(id) ~= "number" or v ~= true then taxi[id] = nil end
  end
  local added = 0
  for _, id in ipairs(ids) do
    id = tonumber(id)
    if id and id > 0 and id == math.floor(id) and taxi[id] ~= true then
      taxi[id] = true
      added = added + 1
    end
  end
  if added > 0 then bump() end      -- env.taxi is a copy: a new env carries the new points ("Getting there")
  return added
end

-- The flight points a saved character knows, as a set of its own (env.taxi): { [nodeID] = true }. Empty when
-- no flight map was read for it by the rule that can be trusted (taxiBy, see Game.noteTaxi). Reading only; corrupt
-- entries are left out, not repaired.
local function taxiOf(key)
  local out = {}
  local c = key and Game.savedChar(key)
  if c and c.taxiBy == "state" and type(c.taxi) == "table" then
    for id, v in pairs(c.taxi) do
      if type(id) == "number" and v == true then out[id] = true end
    end
  end
  return out
end

-- Where the character stands: uiMapID, x, y in percent (2 decimals), or nil when the client gives no map or no
-- position (inside most dungeons). C_Map.GetBestMapForUnit and GetPlayerMapPosition (PLAN.md 2.3), each guarded;
-- the vector is read through GetXY when it has one, else its x / y fields. Reading only.
function Game.spot()
  local map = tonumber((call("C_Map.GetBestMapForUnit", "player")))
  if not map or map <= 0 then return nil end
  local pos = call("C_Map.GetPlayerMapPosition", map, "player")
  if type(pos) ~= "table" then return nil end
  local x, y
  if type(pos.GetXY) == "function" then
    local ok, a, b = pcall(pos.GetXY, pos)
    if ok then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(pos.x), tonumber(y) or tonumber(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  return map, math.floor(x * 10000 + 0.5) / 100, math.floor(y * 10000 + 0.5) / 100
end

---------------------------------------------------------------------------------------------------------------
-- The quest page of a held quest: its own description, a timer, the money it needs (reading only)
---------------------------------------------------------------------------------------------------------------
-- None of these calls has been seen answering on Forever: the map probe had no quest selected (PLAN.md 7,
-- 2026-11-19). Each is tried guarded and Game.probes says which answered. Nothing that selects a quest is called to
-- read: a call that answers only for the game's selected quest is used only when that quest is the one asked for.

local function inCombat() return call("InCombatLockdown") == true end
Game.inCombat = inCombat

-- The log index of a held quest: C_QuestLog.GetLogIndexForQuestID, else a walk of the log's entries.
local function logIndexOf(id)
  id = tonumber(id)
  if not id then return nil end
  local i = tonumber((call("C_QuestLog.GetLogIndexForQuestID", id)))
  if i and i > 0 then return i end
  local num = tonumber((call("C_QuestLog.GetNumQuestLogEntries")))
  for k = 1, math.min(num or 0, 200) do
    local e = call("C_QuestLog.GetInfo", k)
    if type(e) == "table" and not e.isHeader and tonumber(e.questID) == id then return k end
  end
  return nil
end
Game.logIndexOf = logIndexOf

-- { [questId] = log index } from ONE walk of the log, for a reader that asks many quests (review QA17); nil when the
-- client has C_QuestLog.GetLogIndexForQuestID (one call a quest is cheaper than a walk).
local function logIndexMap()
  if fnAt("C_QuestLog.GetLogIndexForQuestID") then return nil end
  local m = {}
  local num = tonumber((call("C_QuestLog.GetNumQuestLogEntries")))
  for k = 1, math.min(num or 0, 200) do
    local e = call("C_QuestLog.GetInfo", k)
    local q = type(e) == "table" and not e.isHeader and tonumber(e.questID) or nil
    if q and q > 0 and not m[q] then m[q] = k end
  end
  return m
end

-- The game's selected quest: id (0 / nil = none), and whether the client has the call at all.
local function selectedQuest()
  if not fnAt("C_QuestLog.GetSelectedQuest") then return nil, false end
  return tonumber((call("C_QuestLog.GetSelectedQuest"))), true
end
Game.selectedQuest = selectedQuest

local function textAt(fn, idx)
  local ok, a, b
  if idx then ok, a, b = pcall(fn, idx) else ok, a, b = pcall(fn) end
  if not ok then return nil, nil, tostring(a) end
  return type(a) == "string" and a or nil, type(b) == "string" and b or nil
end

-- The quest's own description. Tried: GetQuestLogQuestText(log index) (an optional index on the modern client per
-- warcraft.wiki.gg; the classic one reads the selected quest only). A client that ignores the index answers the
-- selected quest's text for every index, so the answer is compared with another held quest's: the same text twice
-- is not used. The selected quest itself may be read without an index. Cached per quest once read.
local textCache = {}
local function questTextOf(id)
  id = tonumber(id)
  if not id or logSet[id] == nil then return nil end
  if textCache[id] then return textCache[id] end
  local fn = fnAt("GetQuestLogQuestText")
  if not fn then Game.probes.questText = "none (GetQuestLogQuestText missing)" return nil end
  local idx = logIndexOf(id)
  local sel = selectedQuest()
  local desc, err, how, _
  if idx then desc, _, err = textAt(fn, idx) how = "GetQuestLogQuestText(log index)" end
  if (not idx or err or not desc or desc == "") and sel == id then
    desc, _, err = textAt(fn)
    how = "GetQuestLogQuestText() for the game's selected quest"
  end
  if err then Game.probes.questText = "GetQuestLogQuestText raised: " .. err return nil end
  if type(desc) ~= "string" or desc == "" then
    Game.probes.questText = "GetQuestLogQuestText gave no text" .. (idx and "" or " (no log index)")
    return nil
  end
  if sel ~= id then
    local other
    if sel and sel > 0 then other = logIndexOf(sel) end
    if not other or other == idx then
      for oid in pairs(logSet) do
        if oid ~= id then
          local oi = logIndexOf(oid)
          if oi and oi ~= idx then other = oi break end
        end
      end
    end
    if not other or other == idx then
      -- nothing to compare with (one quest in the log, or the others have no log index): a call that ignores its
      -- index would answer another quest's text here unseen, so the text is not used (review QA10)
      Game.probes.questText = "GetQuestLogQuestText could not be checked against another quest: not used"
      return nil
    end
    local d2 = textAt(fn, other)
    if d2 == desc then
      Game.probes.questText = "GetQuestLogQuestText gives the same text for two quests (it ignores the index): not used"
      return nil
    end
  end
  Game.probes.questText = how
  textCache[id] = desc
  return desc
end
Game.questTextOf = questTextOf

-- A quest handed in or abandoned: its cached text goes, and it leaves Candle's own tracked set (Game.dropOwn).
function Game.forgetQuest(id)
  if type(id) ~= "number" then return end
  textCache[id] = nil
  if Game.dropOwn then Game.dropOwn(id) end
end

local function packed(ok, ...) return ok, { n = select("#", ...), ... } end

-- Assumptions to verify on a timed quest in Forever: GetTimeAllowed(id) gives total then elapsed in seconds.
-- A total alone is not time remaining. Legacy seconds need a unique match in the CURRENT log, never list order.
local function validSeconds(n)
  return type(n) == "number" and n > 0 and n < math.huge
end

local function timerStopped(id)
  return call("C_QuestLog.IsOnQuest", id) == false or call("C_QuestLog.IsFailed", id) == true
end

local function questTimerOf(id)
  id = tonumber(id)
  if not id or not logSet[id] or logSet[id] == "failed" then return nil end
  local total, elapsed = call("C_QuestLog.GetTimeAllowed", id)
  if total ~= nil or elapsed ~= nil then
    if not (validSeconds(total) and type(elapsed) == "number" and elapsed >= 0 and elapsed < total) then return nil end
    if timerStopped(id) then return nil end
    Game.probes.questTimer = "C_QuestLog.GetTimeAllowed"
    return total - elapsed
  end
  if fnAt("GetQuestIndexForTimer") then
    for _, path in ipairs({ "GetQuestTimers", "C_QuestLog.GetQuestTimers" }) do
      local fn = fnAt(path)
      if fn then
        local ok, r = packed(pcall(fn))
        if ok then
          local list = type(r[1]) == "table" and r[1] or r
          local match
          local n = list == r and r.n or #list
          if n > 200 then return nil end
          for i = 1, n do
            local idx = call("GetQuestIndexForTimer", i)
            if type(idx) == "number" and idx >= 1 and idx <= 200 and idx == math.floor(idx) then
              local row = call("C_QuestLog.GetInfo", idx)
              if type(row) == "table" and not row.isHeader and row.questID == id then
                if match or not validSeconds(list[i]) then return nil end
                match = list[i]
              end
            end
          end
          if match then
            if timerStopped(id) then return nil end
            Game.probes.questTimer = path .. " + GetQuestIndexForTimer"
            return match
          end
        end
      end
    end
  end
  return nil
end
Game.questTimerOf = questTimerOf

-- Copper a held quest needs: C_QuestLog.GetRequiredMoney(id) (exists on Forever, PLAN.md 2.3; its answer for a quest
-- needing money has not been seen).
local function questMoneyOf(id)
  id = tonumber(id)
  if not id or logSet[id] == nil then return nil end
  local v = call("C_QuestLog.GetRequiredMoney", id)
  if type(v) == "number" then
    Game.probes.questMoney = "C_QuestLog.GetRequiredMoney"
    if v > 0 then return v end
  end
  return nil
end
Game.questMoneyOf = questMoneyOf

-- The most quests the log holds: C_QuestLog.GetMaxNumQuestsCanAccept() answered 40 on Forever (the map probe,
-- PLAN.md 7, 2026-11-19). Read until it answers a number, then kept for the session.
local logCap = nil
function Game.logCapOf()
  if logCap then return logCap end
  local v = tonumber((call("C_QuestLog.GetMaxNumQuestsCanAccept")))
  if v and v > 0 then logCap = v Game.probes.logCap = "C_QuestLog.GetMaxNumQuestsCanAccept" end
  return logCap
end

---------------------------------------------------------------------------------------------------------------
-- Tracking (notes/own-window-plan.md section 5: the game's own tracked state, Candle's own set as the fall back)
---------------------------------------------------------------------------------------------------------------
-- Read: C_QuestLog.GetQuestWatchType(id) (nil = not tracked, wiki), else C_QuestLog.GetNumQuestWatches +
-- GetQuestIDForQuestWatchIndex, else the classic IsQuestWatched(log index). None has been seen on Forever. The
-- event QUEST_WATCH_LIST_CHANGED (wiki; QUEST_WATCH_UPDATE on the classic client) marks the state for a re-read.
-- Candle's own set is saved per character (chars[key].track = { [questId] = true }). It is used when no read call
-- exists, or for the rest of the SESSION when the calls that change tracking are missing or raised (review QA3: the
-- switch is never saved, so the game is tried again after a /reload). When the calls ran but the game's state did not
-- change (its tracker full, or a state that follows a moment late), Candle stays on the game's state, says so, and
-- reads it again on the next watch event and after a short wait.

local trackGame = nil        -- { [id] = true } the game's tracked held quests as last read; nil = nothing read
local trackHow = nil         -- the call that read it
local ownMode = {}           -- [charKey] = why tracking is Candle's own set this session (nil = the game's)
local ownSaid = {}           -- [charKey] = true once the own-list sentence was said this session (review QA16)
local trackWait = {}         -- [questId] = { on, at }: a change the game answered but has not shown yet
Game.TRACK_LOOK = { 1, 3 }   -- seconds after a change the game did not show at once: read its state again

-- Who repaints when the tracked set may have changed (wave A merge: both maps' marks, the list's gold strip, the foot's
-- button label). fn(why): why = "candle" (Game.track / trackReset, from a click) or "game" (the game's watch events:
-- its own tracker, another addon). Listeners only repaint; the set itself is read again lazily through NS.env().
local trackFns = {}
function Game.onTrack(fn) if type(fn) == "function" then trackFns[#trackFns + 1] = fn end end
local function trackChanged(why)
  for i = 1, #trackFns do pcall(trackFns[i], why) end
end
Game.trackChanged = trackChanged

-- The own set of a character (created when missing). A switch saved by an earlier build (chars[key].trackOwn) is
-- not believed any more: it is cleared here.
local function ownOf(key)
  if not key then return {}, {} end
  local c = NS.rdObj(NS.rdObj(NS.saved(), "chars"), key)
  if c.trackOwn ~= nil then c.trackOwn = nil end
  local t = NS.rdObj(c, "track")
  for id, v in pairs(t) do
    if type(id) ~= "number" or v ~= true then t[id] = nil end
  end
  return t, c
end
local function ownWhy(key)
  if not key then return nil end
  return ownMode[key]
end

-- whether the client has any call that reads the game's tracked state
local function canReadTrack()
  return fnAt("C_QuestLog.GetQuestWatchType") ~= nil
    or (fnAt("C_QuestLog.GetNumQuestWatches") ~= nil and fnAt("C_QuestLog.GetQuestIDForQuestWatchIndex") ~= nil)
    or fnAt("IsQuestWatched") ~= nil
end

-- one quest: true / false; nil when no read call answers. map: a logIndexMap() for the classic call (QA17).
local function watchedNow(id, map)
  if fnAt("C_QuestLog.GetQuestWatchType") then
    local ok, v = pcall(fnAt("C_QuestLog.GetQuestWatchType"), id)
    if ok then return v ~= nil and v ~= false end
  end
  if fnAt("C_QuestLog.GetNumQuestWatches") and fnAt("C_QuestLog.GetQuestIDForQuestWatchIndex") then
    local n = tonumber((call("C_QuestLog.GetNumQuestWatches")))
    if n then
      for i = 1, math.min(n, 100) do
        if tonumber((call("C_QuestLog.GetQuestIDForQuestWatchIndex", i))) == id then return true end
      end
      return false
    end
  end
  if fnAt("IsQuestWatched") then
    local idx
    if map then idx = map[id] else idx = logIndexOf(id) end
    if idx then
      local v = call("IsQuestWatched", idx)
      if v ~= nil then return v == true or v == 1 end
    end
  end
  return nil
end
Game.watchedNow = watchedNow

local function readTrack()
  if not logKnown then return nil, nil end
  local t, how = {}, nil
  if fnAt("C_QuestLog.GetQuestWatchType") then
    how = "C_QuestLog.GetQuestWatchType"
    for id in pairs(logSet) do if watchedNow(id) == true then t[id] = true end end
    return t, how
  end
  if fnAt("C_QuestLog.GetNumQuestWatches") and fnAt("C_QuestLog.GetQuestIDForQuestWatchIndex") then
    local n = tonumber((call("C_QuestLog.GetNumQuestWatches")))
    if n then
      for i = 1, math.min(n, 100) do
        local id = tonumber((call("C_QuestLog.GetQuestIDForQuestWatchIndex", i)))
        if id and logSet[id] ~= nil then t[id] = true end
      end
      return t, "C_QuestLog.GetNumQuestWatches"
    end
  end
  if fnAt("IsQuestWatched") then
    local map = logIndexMap()        -- one walk of the log for every quest, not one a quest (QA17)
    for id in pairs(logSet) do if watchedNow(id, map) == true then t[id] = true end end
    return t, "IsQuestWatched"
  end
  return nil, nil
end

local function sameSet(a, b)
  if (a == nil) ~= (b == nil) then return false end
  if a == nil then return true end
  for k in pairs(a) do if not b[k] then return false end end
  for k in pairs(b) do if not a[k] then return false end end
  return true
end

-- refresh(): re-read the game's tracked set; true when it changed
function Game.readTrackNow()
  local t, how = readTrack()
  trackHow = how
  Game.probes.trackRead = how or "none"
  if sameSet(t, trackGame) then return false end
  trackGame = t
  return true
end

-- -> tracked held quests, "game" | "own"; nil when the log is not known
function Game.trackedNow(key)
  if not logKnown then return nil, nil end
  key = key or NS.charKey()
  local t = {}
  if ownWhy(key) or trackGame == nil then
    for id in pairs(ownOf(key)) do if logSet[id] ~= nil then t[id] = true end end
    return t, "own"
  end
  for id in pairs(trackGame) do t[id] = true end
  return t, "game"
end

-- Why tracking is Candle's own set now (nil = it is the game's).
function Game.trackOwnWhy(key)
  key = key or NS.charKey()
  local w = ownWhy(key)
  if w then return w end
  if trackGame == nil then return "the client has no call that reads tracking" end
  return nil
end

local function setOwn(key, id, on)
  local t = ownOf(key)
  t[id] = on and true or nil
  bump()
end

-- A quest handed in or abandoned leaves Candle's own set.
local function dropOwn(id)
  local key = NS.charKey and NS.charKey()
  if not key or type(id) ~= "number" then return end
  local c = Game.savedChar(key)
  if c and type(c.track) == "table" and c.track[id] ~= nil then c.track[id] = nil bump() end
end
Game.dropOwn = dropOwn

-- After a log read (review QA13): ids of the own set the character is no longer on leave it, also when the quest left
-- the log without QUEST_REMOVED / QUEST_TURNED_IN. Asked with C_QuestLog.IsOnQuest (guarded); without that call an id
-- not in a whole log (not partial) is dropped.
local function pruneOwn()
  local key = NS.charKey and NS.charKey()
  local c = key and Game.savedChar(key)
  if not (c and type(c.track) == "table") then return end
  local canAsk = fnAt("C_QuestLog.IsOnQuest") ~= nil
  for id in pairs(c.track) do
    if type(id) ~= "number" then
      c.track[id] = nil
    elseif logSet[id] == nil then
      local on = nil
      if canAsk then on = call("C_QuestLog.IsOnQuest", id) end
      if on == false or (not canAsk and not logPartial) then c.track[id] = nil end
    end
  end
end
Game.pruneOwn = pruneOwn

-- For the rest of this session Candle's own set, starting from what the game had tracked (the map does not lose its
-- quests). The reason is kept short (QA11).
local function goOwn(key, why)
  local t = ownOf(key)
  for id in pairs(t) do t[id] = nil end
  for id in pairs(trackGame or {}) do t[id] = true end
  why = tostring(why)
  if #why > 200 then why = why:sub(1, 200) .. "..." end
  ownMode[key] = why
  bump()
end

-- /candle quest track game. -> true | false, why. Refused when nothing reads the game's tracking (review QA12): the
-- own list is then all there is, and it is kept.
function Game.trackReset()
  local key = NS.charKey and NS.charKey()
  if not key then return false, "Your character has not been read yet; try again in a moment." end
  if not canReadTrack() then
    return false, "This client has no call that reads the game's tracked quests, so Candle's own list stays (nothing was cleared)."
  end
  ownMode[key], ownSaid[key] = nil, nil
  local c = NS.rdObj(NS.rdObj(NS.saved(), "chars"), key)
  c.trackOwn, c.track = nil, nil
  dirty.track = true
  bump()
  trackChanged("candle")
  return true
end

-- The game's state did not show the change at once: look again a little later (and on the next watch event), so a
-- state that follows a moment late ends up right. Only reads: no game call changes anything here.
local function lookAgain()
  if type(NS.after) ~= "function" then return end
  for _, s in ipairs(Game.TRACK_LOOK) do
    NS.after(s, function() dirty.track = true trackChanged("game") end)
  end
end

-- The ONE place the game's tracking is changed (noauto_test). Reached only through Game.track. questID nil: the
-- names it would try (for the status lines), nothing called.
-- -> "followed" | "unchanged" (a call ran, the state did not follow) | "failed" (missing or raised), how
-- Blizzard's own function of its quest page's track button comes first; that it flips the state is read from
-- Blizzard's UI source and NOT recorded in PLAN.md (PLAN.md 7 records only that the button calls it). When it raises,
-- the documented calls are tried (review QA14).
local function setWatch(questID, on)
  local ways = { "QuestMapQuestOptions_TrackQuest", "C_QuestLog.AddQuestWatch", "C_QuestLog.RemoveQuestWatch" }
  if questID == nil then return ways end
  local raised = nil
  local toggle = fnAt(ways[1])
  if toggle then
    local ok, err = pcall(toggle, questID)
    if ok then
      if watchedNow(questID) == on then return "followed", ways[1] end
      return "unchanged", ways[1]
    end
    raised = ways[1] .. " raised: " .. tostring(err)
  end
  local path = on and ways[2] or ways[3]
  local fn = fnAt(path)
  if not fn then
    if raised then return "failed", raised .. "; the client has no " .. path end
    return "failed", "the client has neither " .. ways[1] .. " nor " .. path
  end
  local ok, err = pcall(fn, questID)
  if not ok then return "failed", (raised and (raised .. "; ") or "") .. path .. " raised: " .. tostring(err) end
  if watchedNow(questID) == on then return "followed", path end
  return "unchanged", path
end

-- Track (on = true), stop tracking (false) or flip (nil) a held quest. Called ONLY from a click handler. The game's
-- state is read back after the change:
--   it followed                -> ok
--   a call ran, no change      -> not ok, "the game did not take it"; Candle stays on the game's state and looks
--                                 again (lookAgain and the watch event)
--   the calls missing / raised -> Candle's own set for the rest of the session (never in combat: try again after)
function Game.track(questId, on)
  local id = tonumber(questId)
  if not id then return false, "No quest." end
  refresh()
  if not logKnown or logSet[id] == nil then return false, "Only a quest in your log can be tracked." end
  local key = NS.charKey()
  local trackedSet = Game.trackedNow(key) or {}
  if on == nil then on = not trackedSet[id] end
  on = on == true
  local why = Game.trackOwnWhy(key)
  if why then
    setOwn(key, id, on)
    Game.probes.trackSet = "Candle's own set (" .. why .. ")"
    trackChanged("candle")
    if ownSaid[key] then return true, nil end
    ownSaid[key] = true
    return true, "Candle's own list: the game's tracker is not changed (" .. why .. ")."
  end
  local before = watchedNow(id)
  if before == on then trackWait[id] = nil dirty.track = true trackChanged("candle") return true, nil end
  -- the same change asked again while the game's answer to the last one may still be coming: not sent twice (a
  -- second flip of the game's toggle would undo the first)
  local w, t = trackWait[id], now()
  if w and w.on == on and t and w.at and t - w.at < Game.TRACK_LOOK[#Game.TRACK_LOOK] then
    return false, "Candle is still waiting for the game's answer to the last press; try again in a moment."
  end
  trackWait[id] = nil
  if before == nil then
    Game.probes.trackSet = "the game's tracked state of quest " .. id .. " could not be read: nothing changed"
    return false, "The game's tracked state of this quest cannot be read; nothing was changed."
  end
  local status, how = setWatch(id, on)
  dirty.track = true
  if status == "followed" then
    Game.probes.trackSet = how .. ": the game's state followed"
    refresh()
    trackChanged("candle")
    return true, nil
  end
  if status == "unchanged" then
    trackWait[id] = { on = on, at = now() }
    Game.probes.trackSet = how .. " answered, but the game's state did not change (yet)"
    lookAgain()
    trackChanged("candle")
    return false, "The game did not take it" .. (inCombat() and " in combat" or "")
      .. " (its tracker may be full). Candle shows the game's state and looks again in a moment."
  end
  if inCombat() then
    Game.probes.trackSet = "in combat: " .. tostring(how)
    return false, "The game did not take it in combat; try again after the fight."
  end
  goOwn(key, how)
  setOwn(key, id, on)
  ownSaid[key] = true
  Game.probes.trackSet = "switched to Candle's own set for this session: " .. tostring(how)
  trackChanged("candle")
  return true, "Candle keeps its own tracked list this session; the game's tracker is not changed (" .. tostring(how) .. ")."
end

---------------------------------------------------------------------------------------------------------------
-- Share and abandon (a button of Candle's; the game's own function first, its documented calls else)
---------------------------------------------------------------------------------------------------------------
-- Both put back what they changed and do nothing they cannot check (reviews QA1, QA2, QA4, QA5): a quest is selected
-- in the game only to act on it, the selection is read back before anything is done with it, and the game's own
-- selection is put back afterwards (or at once on a failure). When something cannot be checked the player is sent to
-- the game's own quest log.

local USE_LOG = "use the game's own quest log for this"

-- true / false; nil when no call says
local function inGroup()
  local v = call("IsInGroup")
  if type(v) == "boolean" then return v end
  for _, path in ipairs({ "GetNumGroupMembers", "GetNumPartyMembers" }) do
    local n = tonumber((call(path)))
    if n then return n > 0 end
  end
  return nil
end
Game.inGroup = inGroup

local function heldNow(id)
  refresh()
  return type(id) == "number" and logKnown and logSet[id] ~= nil
end

-- A held quest's title: the game's, else the log walk's, else "Quest <id>".
local function titleOf(id)
  local t = call("C_QuestLog.GetTitleForQuestID", id)
  if type(t) == "string" and t ~= "" then return t end
  if logInfo[id] and type(logInfo[id].name) == "string" then return logInfo[id].name end
  return "Quest " .. tostring(id)
end

-- The ONE place the game's selected quest is changed (noauto_test). Used by the share and abandon paths only.
-- pick = true: questID is selected first and the selection READ BACK; anything else stops there with the selection
-- put back. After fn the previous selection is put back (pick), or, without pick, only when fn failed or raised and
-- the selection moved (Blizzard's own function may select). questID nil: the names, nothing called.
-- -> fn's answers, or nil, why
local function withSelected(questID, fn, pick)
  local ways = { "C_QuestLog.SetSelectedQuest" }
  if questID == nil then return ways end
  local set = fnAt(ways[1])
  local before, canRead = selectedQuest()
  if pick then
    if not set then return nil, "the client has no " .. ways[1] end
    if not canRead then return nil, "the game's selected quest cannot be read, so Candle cannot check it" end
    if before ~= questID then
      local ok, err = pcall(set, questID)
      local now = selectedQuest()
      if not ok or now ~= questID then
        if now ~= before then pcall(set, before or 0) end
        Game.probes.selection = "asked for " .. questID .. ", the game's selection is " .. tostring(now)
          .. (ok and "" or (" (raised: " .. tostring(err) .. ")")) .. "; put back to " .. tostring(before or 0)
        return nil, ok and "the game did not select the quest asked for" or (ways[1] .. " raised: " .. tostring(err))
      end
    end
  end
  local okF, a, b = pcall(fn)
  local good = okF and a ~= nil and a ~= false
  if set and canRead then
    local now = selectedQuest()
    if now ~= before and (pick or not good) then
      pcall(set, before or 0)
      local back = selectedQuest()
      Game.probes.selection = "changed to " .. tostring(now) .. ", put back to " .. tostring(before or 0)
        .. (back == before and "" or (" (the game now says " .. tostring(back) .. ")"))
    elseif pick then
      Game.probes.selection = "the quest was already the game's selected one"
    end
  end
  if not okF then return nil, tostring(a) end
  return a, b
end

-- The ONE place a quest is shared (noauto_test). Reached only through Game.share. questID nil: the names.
-- Blizzard's own function of its quest page's share button first (PLAN.md 7 records that the button calls it); else
-- the documented push by log index with the quest selected and the selection read back (QA2).
local function pushQuest(questID)
  local ways = { "QuestMapQuestOptions_ShareQuest", "QuestLogPushQuest" }
  if questID == nil then return ways end
  local own = fnAt(ways[1])
  if own then
    return withSelected(questID, function()
      local ok, err = pcall(own, questID)
      if not ok then return nil, ways[1] .. " raised: " .. tostring(err) end
      return true, ways[1]
    end, false)
  end
  local push = fnAt(ways[2])
  if not push then return nil, "the client has neither " .. ways[1] .. " nor " .. ways[2] .. "; " .. USE_LOG end
  local idx = logIndexOf(questID)
  if not idx then return nil, "the quest has no place in the game's log list now; " .. USE_LOG end
  local ok, how = withSelected(questID, function()
    local okP, err = pcall(push, idx)
    if not okP then return nil, ways[2] .. " raised: " .. tostring(err) end
    return true, ways[2]
  end, true)
  if not ok and how and not how:find(USE_LOG, 1, true) then how = how .. "; " .. USE_LOG end
  return ok, how
end

-- -> ok, why. Greyed for: not shareable (C_QuestLog.IsPushableQuest false), not in a party, in combat (Questie's
-- comment says the share call is blocked in combat; not seen on Forever). A call that does not answer does not grey.
function Game.canShare(questId)
  local id = tonumber(questId)
  if not heldNow(id) then return false, "Only a quest in your log can be shared." end
  if call("C_QuestLog.IsPushableQuest", id) == false then return false, "This quest cannot be shared." end
  if inGroup() == false then return false, "You are not in a party." end
  if inCombat() then return false, "Not during a fight: share it when combat ends." end
  return true, nil
end

-- Called ONLY from a click handler.
function Game.share(questId)
  local id = tonumber(questId)
  local can, why = Game.canShare(id)
  if not can then return false, why end
  local ok, how = pushQuest(id)
  Game.probes.shareSet = ok and how or ("not shared: " .. tostring(how))
  if ok then return true, nil end
  return false, "Could not share: " .. tostring(how) .. "."
end

-- The chat calls: two sets, each asked separately, the first present wins. M1-086 (owner in game 2026-12-14: "shift
-- click to link item in chat doesn't seem to work"). ASSUMED, NOT SEEN IN GAME (`/candle hub link` tells): that
-- Forever's client has the table ChatFrameUtil (the active box, the last box, the insert) and may lack the old
-- globals ChatEdit_*; the code before M1-086 asked only for the old names. With either set, both or neither the code
-- below does the same thing: link when a set answers, the page when none does.
local ACTIVE_BOX = { "ChatFrameUtil.GetActiveWindow", "ChatEdit_GetActiveWindow" }
local LAST_BOX = { "ChatFrameUtil.GetLastActiveWindow", "ChatEdit_GetLastActiveWindow" }
local function firstFn(paths)
  for _, p in ipairs(paths) do if fnAt(p) then return p end end
  return nil
end

-- The read-out (Game.chatLinkDebug, /candle hub link): plain words, nothing acted on. linkSeen: the last click with the
-- link modifier held; lastPlain: how the modifier read on the last click without it, and how many such clicks since.
local linkSeen, lastPlain, plainSince = nil, nil, 0

-- an error's text, cut short (a game error is a file and line; nothing of the chat box is ever in it)
local function short(err)
  local s = tostring(err)
  if #s > 80 then s = s:sub(1, 80) .. "..." end
  return s
end

-- The ONE place to insert links into active chat (noauto_test). Only Game.chatLink for items and
-- Game.questChatLink for held quest titles. -> true only when the game's own call answers true; else nil, why.
local function insertLink(link)
  local path = fnAt("ChatFrameUtil.InsertLink") and "ChatFrameUtil.InsertLink"
    or (fnAt("ChatEdit_InsertLink") and "ChatEdit_InsertLink") or nil
  if not path then return nil, "the client has no link insert" end
  local ok, res = pcall(fnAt(path), link)
  if not ok then return nil, path .. " raised: " .. short(res) end
  if res == true then return true, path .. " answered true" end
  return nil, path .. " answered " .. tostring(res)
end

-- A last-active box is diagnostic only. An exposed visibility or focus check must succeed.
local function activeBox(box)
  if type(box) ~= "table" then return false end
  for _, method in ipairs({ "IsShown", "IsVisible", "HasFocus" }) do
    if type(box[method]) == "function" then
      local ok, yes = pcall(box[method], box)
      if not ok or (yes ~= true and yes ~= 1) then return false end
    end
  end
  return true
end

-- A Shift-click on a held quest title only (M1-159). No retry on a refused insertion.
-- Probe the client's ID-based getters, or its old log-index getter. None confirmed on Forever.
-- Accept exactly one game hyperlink, never a selected quest, a constructed link or a deferred retry.
function Game.questChatLink(id)
  local shift = call("IsShiftKeyDown")
  if shift ~= true and shift ~= 1 then return false end
  if not heldNow(id) then return false end
  local index = logIndexOf(id)
  if not index then return false end
  local path = firstFn({ "C_QuestLog.GetQuestLink", "GetQuestLink" })
  local link = call(path or "GetQuestLogQuestLink", path and id or index)
  if type(link) ~= "string" then return false end
  local body = link:match("^|c%x%x%x%x%x%x%x%x(.*)|r$") or link
  local key = body:match("^|Hquest:([^|]+)|h%[[^|]+%]|h$")
  if not key or (key ~= tostring(id) and not key:match("^" .. id .. ":[%d:%-]+$")) then return false end
  local active = firstFn(ACTIVE_BOX)
  local box = active and call(active)
  if type(box) ~= "table" then return false end
  for _, method in ipairs({ "IsShown", "HasFocus" }) do
    if type(box[method]) == "function" and not pass(pcall(box[method], box)) then return false end
  end
  return insertLink(link) == true
end

-- Read-only, of the box the game said is active: its text's length, and whether that text holds this item's link. The
-- text itself is never kept, stored or printed (M1-086 review M2: an insert that answers nil or raises AFTER putting the
-- link in must not also open the page).
local function boxLetters(box)
  if type(box) ~= "table" then return nil end
  if type(box.GetNumLetters) == "function" then
    local ok, n = pcall(box.GetNumLetters, box)
    if ok and type(n) == "number" then return n end
  end
  if type(box.GetText) == "function" then
    local ok, t = pcall(box.GetText, box)
    if ok and type(t) == "string" then return #t end
  end
  return nil
end
local function boxHasItem(box, id)
  if type(box) ~= "table" or type(box.GetText) ~= "function" then return nil end
  local ok, t = pcall(box.GetText, box)
  if not (ok and type(t) == "string") then return nil end
  return t:find("|Hitem:" .. id .. "[:|]") ~= nil
end

-- Same field grammar as standalone Loot. Empty fields are allowed, and
-- a minus sign can occur only at the start of a nonempty integer.
local function matchesItemKey(key, id)
  if not key or key:match("^[^:]+") ~= tostring(id) then return false end
  for field in key:gmatch("[^:]+") do
    if not field:match("^%-?%d+$") then return false end
  end
  return true
end

local function itemLinkKey(link)
  local body = type(link) == "string" and
    (link:match("^|c%x%x%x%x%x%x%x%x(.*)|r$") or link:match("^|cnIQ%d+:(.*)|r$") or link)
  return body and body:match("^|Hitem:([^|]+)|h%[[^|%c]+%]|h$")
end

-- A page may request an exact item string or a complete link. Keep only
-- the validated numeric fields for the client's tooltip and lookup calls.
function Game.itemVariant(id, variant)
  if type(variant) ~= "string" then return end
  local key = variant:match("^item:(.+)$") or itemLinkKey(variant)
  if matchesItemKey(key, id) then return "item:" .. key end
end

local function currentItemLink(id, variant)
  if variant and Game.itemVariant(id, variant) ~= variant then return nil, "bad variant" end
  local path = firstFn({ "C_Item.GetItemInfo", "GetItemInfo" })
  if not path then return nil, "no call", "the client has no GetItemInfo" end
  local ok, name, link = pcall(fnAt(path), variant or id)
  if not ok then return nil, "raised", path .. " raised: " .. short(name) end
  local key = itemLinkKey(link)
  if matchesItemKey(key, id) and (not variant or "item:" .. key == variant) then return link, "link" end
  return nil, "no link"
end

local function dressReward(link)
  local wearable = call("C_Item.IsDressableItemByID", link)
  if wearable == true or wearable == 1 then call("DressUpItemLink", link) end
end

-- M1-114-D2. True consumes Ctrl-left on a reward, even if the game refuses the
-- preview. Never fall through to chat or navigation, or try again on a later event.
function Game.tryOnReward(itemId)
  local ctrl = call("IsControlKeyDown")
  if ctrl ~= true and ctrl ~= 1 then return false end
  local shift, alt = call("IsShiftKeyDown"), call("IsAltKeyDown")
  if (shift ~= false and shift ~= 0) or (alt ~= false and alt ~= 0) or inCombat() then return true end
  local id = tonumber(itemId)
  if id and id > 0 and id % 1 == 0 then
    local link = currentItemLink(id)
    if link then dressReward(link) end
  end
  return true
end

-- Insert only a single, matching game link, preserving
-- the full client payload. A cache miss asks for data only. No callback retries the click.
function Game.chatLink(itemId, variant)
  local id = tonumber(itemId)
  local ctrl = call("IsControlKeyDown")
  if ctrl == true or ctrl == 1 then return false, "control held" end
  local shift = call("IsShiftKeyDown")
  local held, by = shift == true or shift == 1, "IsShiftKeyDown"
  if not held then
    lastPlain, plainSince = by .. "=false", plainSince + 1
    Game.probes.chatLink = "shift not held"
    return false, "shift not held"
  end
  local seen = { item = id, mod = by .. "=true" }
  linkSeen, plainSince = seen, 0
  local function no(why) seen.result = why Game.probes.chatLink = why return false, why end
  if not id or id <= 0 or id % 1 ~= 0 then return no("no item") end
  local lastPath = firstFn(LAST_BOX)
  if lastPath then
    local okL, last = pcall(fnAt(lastPath))
    local shown = okL and type(last) == "table" and type(last.IsShown) == "function" and pass(pcall(last.IsShown, last)) or nil
    seen.last = not okL and "raised" or (last and ("a box (shown " .. tostring(shown) .. ")") or "none")
  else
    seen.last = "no call"
  end
  local activePath = firstFn(ACTIVE_BOX)
  seen.via = activePath or "none"
  if not activePath then return no("the client has no active chat box call") end
  local okA, box = pcall(fnAt(activePath))
  if not okA then seen.active = "raised" return no(activePath .. " raised: " .. short(box)) end
  seen.active = box and "a box" or "none"
  if not activeBox(box) then return no("no chat box open") end
  local link, status, why = currentItemLink(id, variant)
  seen.info = status
  if why then return no(why) end
  if not link then
    if fnAt("C_Item.RequestLoadItemDataByID") then call("C_Item.RequestLoadItemDataByID", id) end
    return no("the game has no link for the item yet (asked to load it: shift-click again)")
  end
  local before = boxLetters(box)
  local ok, how = insertLink(link)
  seen.insert = how
  if ok then
    seen.result = "inserted"
    Game.probes.chatLink = how
    return true, nil
  end
  -- not the game's own true: did the link go in anyway? (lengths and the item id only; the text is not kept)
  local after = boxLetters(box)
  local grew = before ~= nil and after ~= nil and after > before
  seen.grew = (before == nil or after == nil) and "not readable" or (grew and "yes" or "no")
  if grew and boxHasItem(box, id) ~= false then
    seen.result = "inserted (" .. how .. ", text grew)"
    Game.probes.chatLink = seen.result
    return true, nil
  end
  return no(how)
end

-- One plain line: what the last click with the link modifier on an item row found (nothing called, nothing acted on).
function Game.chatLinkDebug()
  local cvar
  if fnAt("C_CVar.GetCVar") then cvar = call("C_CVar.GetCVar", "loadDeprecationFallbacks")
  elseif fnAt("GetCVar") then cvar = call("GetCVar", "loadDeprecationFallbacks") end
  local calls = "box calls: new " .. tostring(fnAt(ACTIVE_BOX[1]) ~= nil) .. ", old "
    .. tostring(fnAt(ACTIVE_BOX[2]) ~= nil) .. ", fallbacks cvar " .. tostring(cvar)
  local plain = "plain clicks since: " .. plainSince .. (lastPlain and (" (modifier read " .. lastPlain .. ")") or "")
  local s = linkSeen
  if not s then return "No click with the link modifier on an item row yet this session; " .. plain .. "; " .. calls end
  return "Last shift-click: item " .. tostring(s.item) .. "; modifier " .. tostring(s.mod) .. "; active box "
    .. tostring(s.active) .. " (" .. tostring(s.via) .. "); last box " .. tostring(s.last) .. "; item info "
    .. tostring(s.info) .. "; insert " .. tostring(s.insert) .. "; text grew: " .. tostring(s.grew or "not asked")
    .. "; result " .. tostring(s.result) .. "; " .. plain .. "; " .. calls
end

-- Which quest the game has marked for abandon: id or nil, name or nil, the call that read it (nil: no call reads it).
-- C_QuestLog.GetAbandonQuest (an id, wiki) else GetAbandonQuestName (a name, the classic client). Neither is recorded
-- on Forever.
local function markedQuest()
  if fnAt("C_QuestLog.GetAbandonQuest") then
    return tonumber((call("C_QuestLog.GetAbandonQuest"))), nil, "C_QuestLog.GetAbandonQuest"
  end
  for _, path in ipairs({ "C_QuestLog.GetAbandonQuestName", "GetAbandonQuestName" }) do
    if fnAt(path) then
      local n = call(path)
      return nil, type(n) == "string" and n ~= "" and n or nil, path
    end
  end
  return nil, nil, nil
end
Game.markedQuest = markedQuest

-- Is the marked quest the one asked for? -> true | false, why. By name only when no other held quest has that name.
local function markIs(questID, mid, mname)
  if mid then
    if mid == questID then return true end
    return false, "the game marked quest " .. tostring(mid) .. ", not " .. questID
  end
  if not mname then return false, "the game did not say which quest it marked" end
  if mname ~= titleOf(questID) then return false, "the game marked \"" .. mname .. "\"" end
  for oid in pairs(logSet) do
    if oid ~= questID and titleOf(oid) == mname then
      return false, "two quests in the log are called \"" .. mname .. "\", so the marked one cannot be told"
    end
  end
  return true
end

-- An item's name, or nil while the client has not loaded it.
local function itemName(iid)
  if type(iid) ~= "number" then return nil end
  local n = call("C_Item.GetItemNameByID", iid)
  if type(n) == "string" and n ~= "" then return n end
  n = call("GetItemInfo", iid)
  if type(n) == "string" and n ~= "" then return n end
  return nil
end

-- What abandoning the marked quest destroys (C_QuestLog.GetAbandonQuestItems: a text on the classic client, a list
-- of item ids on the modern one, wiki). -> "" (nothing), the items' names, false (there are items but their names are
-- not known yet), or nil (the client does not say), how
local function abandonItems()
  local fn = fnAt("C_QuestLog.GetAbandonQuestItems")
  if not fn then return nil, "C_QuestLog.GetAbandonQuestItems missing: whether items are destroyed is not known" end
  local ok, v = pcall(fn)
  if not ok then return nil, "C_QuestLog.GetAbandonQuestItems raised: " .. tostring(v) end
  if v == nil or v == "" then return "", "none" end
  if type(v) == "string" then return v, "a text" end
  if type(v) == "table" then
    local names = {}
    for _, iid in ipairs(v) do
      local n = itemName(tonumber(iid))
      if not n then return false, "item " .. tostring(iid) .. " has no name yet" end
      names[#names + 1] = n
    end
    if #names == 0 then return "", "none" end
    return table.concat(names, ", "), "a list of " .. #names
  end
  return nil, "C_QuestLog.GetAbandonQuestItems answered a " .. type(v)
end

-- The ONE place an abandon is asked for (noauto_test). It only SHOWS the game's own confirmation; the game abandons
-- when the player says yes, Candle never answers it. Blizzard's own function of its quest page's abandon button comes
-- first (PLAN.md 7 records that the button calls it; what the function does inside is read from Blizzard's UI source
-- only and NOT recorded in PLAN.md). Else the quest is selected (read back), marked (read back: QA1), the game's popup
-- shown with the title of the quest the GAME has marked and its items warning when the game says items are destroyed
-- (QA6), and the selection put back. Before marking, both abandon popups are hidden, and again after any failure, so no
-- popup for another quest stays up over a new mark (QA4). The mark is read again after the selection is put back.
-- questID nil: the names, and whether the game's abandon dialog exists (for the status lines).
local function showAbandon(questID)
  local ways = { "QuestMapQuestOptions_AbandonQuest", "C_QuestLog.SetAbandonQuest", "StaticPopup_Show", "StaticPopup_Hide" }
  local dialogs = rawget(_G, "StaticPopupDialogs")
  local hasDialog = type(dialogs) == "table" and type(dialogs.ABANDON_QUEST) == "table"
  local hasItemsDialog = type(dialogs) == "table" and type(dialogs.ABANDON_QUEST_WITH_ITEMS) == "table"
  if questID == nil then return ways, hasDialog end
  local hide = fnAt(ways[4])
  local function hideBoth()
    if hide then
      pcall(hide, "ABANDON_QUEST")
      pcall(hide, "ABANDON_QUEST_WITH_ITEMS")
    end
  end
  -- the mark read again at the end: anything but the quest asked for takes the popups away
  local function checkMark(ok, how)
    if not ok then return ok, how end
    local mid, mname, mhow = markedQuest()
    if not mhow then return ok, how end
    local same, why = markIs(questID, mid, mname)
    if same then return ok, how end
    hideBoth()
    return nil, why .. " after the selection was put back; the popup was taken away"
  end
  local own = fnAt(ways[1])
  if own then
    local ok, how = withSelected(questID, function()
      local okO, err = pcall(own, questID)
      if not okO then hideBoth() return nil, ways[1] .. " raised: " .. tostring(err) end
      local mid, mname, mhow = markedQuest()
      if mhow then
        local same, why = markIs(questID, mid, mname)
        if not same then hideBoth() return nil, why end
      end
      local shown = call("StaticPopup_Visible", "ABANDON_QUEST") or call("StaticPopup_Visible", "ABANDON_QUEST_WITH_ITEMS")
      Game.probes.abandonPopup = shown and ("shown: " .. tostring(shown)) or "not read (StaticPopup_Visible gave nothing)"
      Game.probes.abandonMark = mhow and ("read with " .. mhow) or "not read (no call reads the mark)"
      return true, ways[1]
    end, false)
    return checkMark(ok, how)
  end
  local mark, show = fnAt(ways[2]), fnAt(ways[3])
  if not (mark and show and hide and hasDialog) then
    return nil, "the client cannot show its own confirmation here; " .. USE_LOG
  end
  local _, _, readHow = markedQuest()
  if not readHow then
    return nil, "the client has no call that says which quest is marked for abandon, so Candle cannot check it; " .. USE_LOG
  end
  local ok, how = withSelected(questID, function()
    hideBoth()
    local okM, err = pcall(mark)
    if not okM then hideBoth() return nil, ways[2] .. " raised: " .. tostring(err) end
    local mid, mname = markedQuest()
    local same, why = markIs(questID, mid, mname)
    if not same then hideBoth() return nil, why end
    -- the popup's text is what the GAME has marked, never Candle's intent
    local title = mid and titleOf(mid) or mname
    local items, itemsHow = abandonItems()
    Game.probes.abandonItems = itemsHow
    local which, extra = "ABANDON_QUEST", nil
    if items == false then
      hideBoth()
      return nil, "the quest has items that abandoning destroys and their names are not loaded yet; try again in a moment"
    elseif type(items) == "string" and items ~= "" then
      if not hasItemsDialog then
        hideBoth()
        return nil, "the quest has items that abandoning destroys and the game's warning for that cannot be shown"
      end
      which, extra = "ABANDON_QUEST_WITH_ITEMS", items
    end
    local okS, dialog = pcall(show, which, title, extra)
    if not okS then hideBoth() return nil, ways[3] .. " raised: " .. tostring(dialog) end
    if dialog == nil then hideBoth() return nil, "the game did not show its confirmation" end
    Game.probes.abandonPopup = "shown: " .. which .. (items == nil and " (whether items are destroyed is not known)" or "")
    Game.probes.abandonMark = "read with " .. readHow
    return true, ways[3] .. "(" .. which .. ")"
  end, true)
  if not ok then
    hideBoth()
    if how and not how:find(USE_LOG, 1, true) then how = how .. "; " .. USE_LOG end
    return ok, how
  end
  return checkMark(ok, how)
end

-- Called ONLY from a click handler. -> ok, why (ok: the game's "are you sure" is up; nothing is abandoned yet).
function Game.abandon(questId)
  local id = tonumber(questId)
  if not heldNow(id) then return false, "Only a quest in your log can be abandoned." end
  local ok, how = showAbandon(id)
  Game.probes.abandonSet = ok and how or ("not shown: " .. tostring(how))
  if ok then return true, nil end
  return false, "Could not ask the game: " .. tostring(how) .. "."
end

---------------------------------------------------------------------------------------------------------------
-- env
---------------------------------------------------------------------------------------------------------------

-- A quest's objectives as the game gives them (C_QuestLog.GetQuestObjectives: it answers for a quest NOT in the log
-- too, PLAN.md 7, build 70938), copied into plain tables: { { text, type, need, have, finished } }. `have` and
-- `finished` are kept only when they are a number / a boolean (whether the game fills them for a quest not in the
-- log is not known). Nothing is cached: progress changes.
Game.probes = Game.probes or {}
local function objectivesOf(id)
  if type(id) ~= "number" then return nil end
  local objs = call("C_QuestLog.GetQuestObjectives", id)
  if type(objs) ~= "table" then
    Game.probes.objectives = fnAt("C_QuestLog.GetQuestObjectives") and "C_QuestLog.GetQuestObjectives (no answer)" or "none"
    return nil
  end
  Game.probes.objectives = "C_QuestLog.GetQuestObjectives"
  local out = {}
  for _, o in ipairs(objs) do
    if type(o) == "table" then
      out[#out + 1] = { text = type(o.text) == "string" and o.text or "", type = type(o.type) == "string" and o.type or nil,
        need = type(o.numRequired) == "number" and o.numRequired or nil,
        have = type(o.numFulfilled) == "number" and o.numFulfilled or nil,
        finished = type(o.finished) == "boolean" and o.finished or nil }
    end
  end
  return out
end
Game.objectivesOf = objectivesOf

-- How many of an item are in the bags: C_Item.GetItemCount, else the global GetItemCount. NEITHER is recorded as
-- existing on Forever (PLAN.md 2.3 lists no item count call): the first that answers with a number is used and
-- named in Game.probes.itemCount; none -> nil (no count).
local function itemCountOf(id)
  if type(id) ~= "number" then return nil end
  for _, path in ipairs({ "C_Item.GetItemCount", "GetItemCount" }) do
    if fnAt(path) then
      local n = call(path, id)
      if type(n) == "number" then Game.probes.itemCount = path return n end
    end
  end
  if not Game.probes.itemCount then Game.probes.itemCount = "none" end
  return nil
end
Game.itemCountOf = itemCountOf

local function currentEnv()
  refresh()
  if cur then return cur end
  local key = NS.charKey()
  local log = {}
  for id, s in pairs(logSet) do log[id] = s end
  cur = {
    key = key, name = unit.name, mine = true,
    className = unit.className, raceName = unit.raceName, sex = unit.sex,   -- for Box.readerText only
    side = unit.side, race = unit.race, class = unit.class, level = unit.level,
    raceIndex = unit.race, classIndex = unit.class,
    raceId = unit.raceId, classId = unit.classId, map = unit.map,
    done = doneSrc ~= "none" and doneSet or nil, doneSrc = doneSrc,
    log = logKnown and log or nil, logKnown = logKnown,
    mark = marksOf(key),
    showNotInGame = showNotInGame(),
    skill = skillSet,  -- R5: Game.probes.skill names the call that answered; skillAll is set below
    rep = repTable(), repNote = repNote,
    logInfo = logInfo, logPartial = logPartial or nil,
    logOrder = logKnown and logOrder or nil,   -- held quest ids in the log's order, from the same walk (GM13 d)
    spell = spellKnown,
    spec = notKnown,   -- no specialization call is known
    isTrivial = isTrivial,
    trivial = unit.trivial,
    effectiveLevel = unit.effectiveLevel,
    questDifficulty = not unit.levelPending and questDifficulty or nil,
    questLevel = not unit.levelPending and questLevel or nil,
    levelDifficulty = not unit.levelPending and levelDifficulty or nil,
    mapInfo = mapInfo,
    soon = soon(),
    objectives = objectivesOf,   -- the game's objective lines of a quest (View.objectives)
    itemCount = itemCountOf,     -- how many of an item are in the bags
    questText = Game.questTextOf,     -- a held quest's own description (nil when no call answered)
    questTimer = Game.questTimerOf,   -- seconds left on a held quest's timer (nil = none or not known)
    questMoney = Game.questMoneyOf,   -- copper a held quest needs (nil = none or not known)
    logCap = Game.logCapOf(),
    taxi = taxiOf(key),               -- the flight points this character knows (Travel.lua)
    spot = Game.spot,                 -- where the character stands, asked when a line is written (Travel.lua)
  }
  cur.tracked, cur.trackSrc = Game.trackedNow(key)
  if skillSet ~= nil then cur.skillAll = skillAll end   -- true / false (false: a skill not listed is not known)
  return cur
end

local function savedEnv(key)
  local c = Game.savedChar(key)
  if not c then return nil end
  local hit = altCache[key]
  if hit and hit.v == version then return hit.env end
  local set, n = Game.parseDone(c.done)
  local raceId = tonumber(c.race)
  local classId = tonumber(c.class)
  local race, class = mapSet("raceSet", raceId), mapSet("classSet", classId)
  local e = {
    key = key, name = key:match("^(.-)%-") or key, mine = false,
    side = (c.side == "H" or c.side == "A") and c.side or nil,
    race = race, class = class, raceIndex = race, classIndex = class,
    level = NS.rdNum(c, "level", nil, 1, 100, true),
    raceId = raceId, classId = classId, map = nil,
    done = set, doneSrc = "saved",
    log = {}, logKnown = false,
    mark = marksOf(key),
    showNotInGame = showNotInGame(),
    skill = nil, rep = nil,
    spell = notKnown, spec = notKnown, isTrivial = notKnown,
    trivial = nil,
    mapInfo = mapInfo,
    soon = soon(),
    taxi = taxiOf(key),   -- that character's flight points; no spot: where it stands is not known
  }
  altCache[key] = { v = version, env = e }
  return e
end

function NS.env(charKey)
  if charKey ~= nil then
    local me = NS.charKey()
    if charKey ~= me then return savedEnv(charKey) end
  end
  return currentEnv()
end

function NS.envVersion()
  refresh()
  return version
end

-- Saved characters for the shell's Character dropdown: the one playing first, then the rest by name.
function NS.charList()
  local me = NS.charKey()
  local chars = NS.rdObj(NS.saved(), "chars")
  local keys = {}
  for key, c in pairs(chars) do
    if type(key) == "string" and type(c) == "table" and key ~= me and (c.level ~= nil or c.done ~= nil) then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys)
  if me then table.insert(keys, 1, me) end
  local out = {}
  for i, key in ipairs(keys) do
    local c = type(chars[key]) == "table" and chars[key] or {}
    local name, realm = key:match("^(.-)%-(.+)$")
    local level = NS.rdNum(c, "level", nil, 1, 100, true)
    local side = c.side == "H" and "Horde" or c.side == "A" and "Alliance" or nil
    local extra = {}
    if level then extra[#extra + 1] = "level " .. level end
    if side then extra[#extra + 1] = side end
    out[i] = { key = key, text = (name or key) .. (realm and (" - " .. realm) or "")
      .. (#extra > 0 and (" (" .. table.concat(extra, ", ") .. ")") or "") }
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------

local function onEvent(event, fn)
  if type(NS.on) == "function" then NS.on(event, fn) end
end

onEvent("PLAYER_ENTERING_WORLD", function()
  Game.invalidate()
  mapCache = {}
  Game.saveChar()
  -- the completed list may arrive after the first moments of a login: read and save again a little later (3, 10
  -- and 30 s, review R6); after the last read an empty list is believed. NS.after answers false when it cannot
  -- schedule (no C_Timer): the grace then ends at once (review LG10), or an empty list would never be believed.
  local scheduled = false
  if type(NS.after) == "function" then
    NS.after(3, function() dirty.done = true Game.saveChar() end)
    NS.after(10, function() dirty.done = true Game.saveChar() end)
    scheduled = NS.after(30, function() loginGrace = false dirty.done = true Game.saveChar() end) == true
  end
  if not scheduled then loginGrace = false dirty.done = true end
end)
onEvent("PLAYER_LOGIN", function() Game.invalidate() Game.saveChar() end)

-- The name index (Model.warmNames, review LG7) is built after login a slice of at most WARM_SLICE quests a frame.
-- Expensive records yield early on the client's millisecond clock. Stops on an error or when no timer can be
-- set (the first question then finishes the index as before); runs once per session.
Game.WARM_SLICE = 300
Game.WARM_MS = 1.5
local warm = { started = false, done = false, failed = false, slices = 0 }
function Game.warmState() return { started = warm.started, done = warm.done, failed = warm.failed, slices = warm.slices } end
local function warmStep()
  if warm.done or warm.failed then return end
  local M = NS.Model
  if type(M) ~= "table" or type(M.warmNames) ~= "function" or type(NS.env) ~= "function" then warm.failed = true return end
  local ok, whole = pcall(function()
    local e = NS.env()
    local side = type(e) == "table" and e.side or nil
    if side ~= "H" and side ~= "A" then return "wait" end   -- the faction not read yet: a later frame
    local clock = rawget(_G, "debugprofilestop")
    local expired
    if type(clock) == "function" then
      local read, start = pcall(clock)
      if read and type(start) == "number" then
        expired = function()
          local good, now = pcall(clock)
          return good and type(now) == "number" and now - start >= Game.WARM_MS
        end
      end
    end
    return M.warmNames(side, Game.WARM_SLICE, expired)
  end)
  if not ok then warm.failed = tostring(whole) return end
  if whole == "wait" then
    warm.waits = (warm.waits or 0) + 1
    if warm.waits > 300 then warm.failed = "faction not known" return end
  else
    warm.slices = warm.slices + 1
  end
  if whole == true then warm.done = true return end
  if not (type(NS.after) == "function" and NS.after(0, warmStep) == true) then warm.failed = "no timer" end
end
onEvent("PLAYER_ENTERING_WORLD", function()
  if warm.started then return end
  warm.started = true
  if not (type(NS.after) == "function" and NS.after(0, warmStep) == true) then warm.failed = "no timer" end
end)
onEvent("PLAYER_LOGOUT", function() Game.saveChar() end)
onEvent("PLAYER_LEVEL_UP", function(_, level)
  if type(level) == "number" then levelSeen = level end
  dirty.unit, dirty.log = true, true
  Game.saveChar()
  -- UnitLevel can still be the old one during the event. Refresh after the client has caught up.
  if unit.levelPending and type(NS.after) == "function" then
    NS.after(0, function() dirty.unit, dirty.log = true, true end)
  end
end)
-- A repeatable quest (the data's flags, or the game's own C_QuestLog.IsRepeatableQuest) turned in this session is not
-- made "done" here (review R2): it can be taken again. Whether the game's completed list ever holds a repeatable is
-- not known; when it does, the game is believed.
function Game.isRepeatable(id)
  if call("C_QuestLog.IsRepeatableQuest", id) == true then return true end
  local D, L = NS.DB, NS.Labels
  if type(D) == "table" and type(D.quest) == "function" and type(L) == "table" and type(L.isRepeatable) == "function" then
    local ok, r = pcall(function() return L.isRepeatable(D.quest(id, unit.side)) end)
    if ok and r then return true end
  end
  return false
end
onEvent("QUEST_TURNED_IN", function(_, questID)
  if type(questID) == "number" then
    Game.forgetLog(questID)
    Game.forgetQuest(questID)
    if Game.isRepeatable(questID) then
      -- The history may still be stale. Read now and on up to two follow-up log changes.
      repeatChecks[questID] = 3
    else
      pending[questID] = true
    end
  end
  dirty.done, dirty.log = true, true
  Game.saveChar()
end)
onEvent("QUEST_ACCEPTED", function() dirty.log = true end)
onEvent("ZONE_CHANGED_NEW_AREA", function() dirty.unit = true end)
onEvent("ZONE_CHANGED", function() dirty.unit = true end)
onEvent("QUEST_REMOVED", function(_, questID)
  if repeatChecks[questID] then dirty.done = true end
  if type(questID) == "number" then Game.forgetLog(questID) Game.forgetQuest(questID) end
  dirty.log = true
end)
onEvent("QUEST_LOG_UPDATE", function()
  if next(repeatChecks) then dirty.done = true end
  dirty.log, dirty.track = true, true
  if unit.levelPending then dirty.unit = true end
end)
-- the game's tracked list changed (wiki names; neither seen on Forever)
onEvent("QUEST_WATCH_LIST_CHANGED", function() dirty.track = true trackChanged("game") end)
onEvent("QUEST_WATCH_UPDATE", function() dirty.track = true trackChanged("game") end)
onEvent("UPDATE_FACTION", function() repChanged() end)
onEvent("SKILL_LINES_CHANGED", function() dirty.skill = true end)
