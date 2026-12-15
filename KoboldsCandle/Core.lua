-- Kobold's Candle: core.
-- The shared namespace, the saved table and its typed readers, chat output, the /candle command, one shared
-- event frame, and the start-up guard. Every other file reaches these through KoboldsCandleNS (PLAN.md 3.2).
--
--   NS.saved()                          KoboldsCandleDB with every top-level shape of PLAN.md 3.6 ensured
--   NS.settings()                       its settings table
--   NS.rdNum / rdEnum / rdBool / rdStr / rdObj / rdArr (t, key, default, ...)   typed readers (below)
--   NS.print(text)                      one chat line, prefixed "Candle"
--   NS.command(word, fn, help)          registers /candle <word>; fn(rest, word) gets the text after the word
--   NS.charKey()                        "Name-Realm", nil while the game has not said
--   NS.on(event, fn)                    fn(event, ...) on the shared event frame; false if the client refused it
--   NS.after(seconds, fn)               C_Timer.After when the client has it; false otherwise
--   NS.onStart(fn)                      fn() once the saved table is loaded (ADDON_LOADED), inside the guard
--   NS.onReset(fn)                      fn(what) after /candle reset ("settings") or reset all yes ("all")
--
-- Start-up runs every onStart function inside pcall; the first failure prints ONE line that offers /candle reset.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

NS.ADDON = "KoboldsCandle"
NS.SAVED_V = 1

local type, pairs, ipairs, tostring, tonumber, pcall = type, pairs, ipairs, tostring, tonumber, pcall

---------------------------------------------------------------------------------------------------------------
-- Typed readers. Each takes (t, key, default, ...), never errors on a bad t, and returns a value of the right
-- type: the stored one when it is valid, else the default. A stored value of the wrong type or out of range is
-- removed from t (so a corrupt saved file heals). Scalars are NOT written when absent, so a later change of a
-- default reaches old saved files. rdObj and rdArr DO store the table they return, so callers can fill it.
---------------------------------------------------------------------------------------------------------------

local function holder(t) return type(t) == "table" end

-- rdNum(t, key, default [, min [, max [, whole]]])  number within [min, max]; whole = true wants an integer
function NS.rdNum(t, k, default, min, max, whole)
  if not holder(t) then return default end
  local v = t[k]
  if v == nil then return default end
  if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge
      or (min and v < min) or (max and v > max) or (whole and v ~= math.floor(v)) then
    t[k] = nil
    return default
  end
  return v
end

-- rdEnum(t, key, default, allowed)  allowed: an array of values or a set { [value] = true }
function NS.rdEnum(t, k, default, allowed)
  if not holder(t) then return default end
  local v = t[k]
  if v == nil then return default end
  local ok = false
  if type(allowed) == "table" then
    if allowed[v] == true then ok = true
    else
      for _, a in ipairs(allowed) do if a == v then ok = true break end end
    end
  end
  if not ok then t[k] = nil return default end
  return v
end

function NS.rdBool(t, k, default)
  if not holder(t) then return default end
  local v = t[k]
  if v == nil then return default end
  if type(v) ~= "boolean" then t[k] = nil return default end
  return v
end

-- rdStr(t, key, default [, maxLen])
function NS.rdStr(t, k, default, maxLen)
  if not holder(t) then return default end
  local v = t[k]
  if v == nil then return default end
  if type(v) ~= "string" or (maxLen and #v > maxLen) then t[k] = nil return default end
  return v
end

-- rdObj(t, key [, default])  a table, stored in t[key]. default: a table to store when absent or bad (else {}).
function NS.rdObj(t, k, default)
  if not holder(t) then return type(default) == "table" and default or {} end
  local v = t[k]
  if type(v) ~= "table" then
    v = type(default) == "table" and default or {}
    t[k] = v
  end
  return v
end

-- rdArr(t, key [, default])  a table with keys 1..n and no holes, stored in t[key]. A table with other keys is
-- rebuilt from its positive whole-number keys in order (anything else in it is dropped).
function NS.rdArr(t, k, default)
  if not holder(t) then return type(default) == "table" and default or {} end
  local v = t[k]
  if type(v) ~= "table" then
    v = type(default) == "table" and default or {}
    t[k] = v
    return v
  end
  local n, count = #v, 0
  for _ in pairs(v) do count = count + 1 end
  if count == n then return v end
  local keys = {}
  for key in pairs(v) do
    if type(key) == "number" and key >= 1 and key == math.floor(key) then keys[#keys + 1] = key end
  end
  table.sort(keys)
  local out = {}
  for i, key in ipairs(keys) do out[i] = v[key] end
  t[k] = out
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The saved table (PLAN.md 3.6)
---------------------------------------------------------------------------------------------------------------

local COLLECT_TABLES = { "quests", "unknown", "npcs", "offers", "turnins", "explored", "taxi" }
local COLLECT_ARRAYS = { offers = true, turnins = true }
local ensured = nil   -- the root table last checked

-- What the removed collecting left in the saved file (M1-055, 2026-12-13), dropped at the first load that finds it,
-- then never written again: the survey and the probes kept under it (collect.survey: the client survey, the map
-- window's probe, the dungeon probe, the keys' and tooltips' test records, the old faces test, the terrain probe),
-- the look probes (collect.look), the old wiki probe's answers (collect.wikiProbe, removed earlier the same day) and
-- the collector's chat switch (settings.collectChat). collect.edges and collect.trails are NOT dropped although
-- nothing here writes them any more: the workshop's import (kobold-db build/quests/import_collected.py) still reads
-- them. Nothing else is touched.
NS.DEAD_KEYS = { collect = { "survey", "look", "wikiProbe" }, settings = { "collectChat" } }
local function dropDead(db)
  for part, keys in pairs(NS.DEAD_KEYS) do
    local t = db[part]
    if type(t) == "table" then
      for _, k in ipairs(keys) do t[k] = nil end
    end
  end
end
NS.dropDead = dropDead

local function ensure(db)
  local v = NS.rdNum(db, "v", nil, 1, nil, true)
  db.v = v or NS.SAVED_V   -- a newer version is kept as it is (never written down)
  local chars = NS.rdObj(db, "chars")
  for key, c in pairs(chars) do
    if type(key) ~= "string" or type(c) ~= "table" then chars[key] = nil end
  end
  NS.rdObj(db, "settings")
  NS.rdObj(db, "ui")
  local goals = NS.rdObj(db, "goals")
  for key, list in pairs(goals) do
    if type(key) ~= "string" or type(list) ~= "table" then goals[key] = nil end
  end
  local collect = NS.rdObj(db, "collect")
  for _, name in ipairs(COLLECT_TABLES) do
    if COLLECT_ARRAYS[name] then NS.rdArr(collect, name) else NS.rdObj(collect, name) end
  end
  dropDead(db)
  return db
end

-- The root of KoboldsCandleDB, every top-level shape ensured. Before ADDON_LOADED the game has not read the saved
-- file yet: a table made then is replaced by the saved one when it loads (NS.loaded says which).
function NS.saved()
  local db = KoboldsCandleDB
  if type(db) ~= "table" then
    db = {}
    KoboldsCandleDB = db
    ensured = nil
  end
  if ensured ~= db then
    ensure(db)
    ensured = db
  end
  return db
end

function NS.settings()
  return NS.rdObj(NS.saved(), "settings")
end

---------------------------------------------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------------------------------------------

local PREFIX = "|cffffb84dCandle|r "

local heard   -- the lines of the /candle command running now (NS.slash), nil outside one
local SAID_LINE = 600   -- a recorded line is cut at this many characters (review wave B, K12); chat gets it whole

function NS.print(text)
  if heard and #heard < 400 then heard[#heard + 1] = tostring(text):sub(1, SAID_LINE) end
  text = PREFIX .. tostring(text)
  local chat = DEFAULT_CHAT_FRAME
  if type(chat) == "table" and type(chat.AddMessage) == "function" then
    if pcall(chat.AddMessage, chat, text) then return end
  end
  if type(print) == "function" then pcall(print, text) end
end

---------------------------------------------------------------------------------------------------------------
-- Character key
---------------------------------------------------------------------------------------------------------------

function NS.charKey()
  local name, realm
  if type(UnitName) == "function" then
    local ok, n, r = pcall(UnitName, "player")
    if ok then name, realm = n, r end
  end
  if (type(realm) ~= "string" or realm == "") and type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok then realm = r end
  end
  if type(name) ~= "string" or name == "" or type(realm) ~= "string" or realm == "" then return nil end
  return name .. "-" .. realm
end

---------------------------------------------------------------------------------------------------------------
-- Events: one shared frame
---------------------------------------------------------------------------------------------------------------

local handlers = {}        -- event -> { fn, ... }
local refused = {}         -- event -> error text, for events the client would not register
local reported = {}        -- "event:index" -> true once an error was printed
NS.refusedEvents = refused

local eventFrame
local function dispatch(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok and not reported[event .. ":" .. i] then
      reported[event .. ":" .. i] = true
      NS.print("an error while handling " .. tostring(event) .. ": " .. tostring(err))
    end
  end
end

local function frame()
  if eventFrame == nil then
    eventFrame = false
    if type(CreateFrame) == "function" then
      local ok, f = pcall(CreateFrame, "Frame")
      if ok and type(f) == "table" then
        eventFrame = f
        pcall(f.SetScript, f, "OnEvent", dispatch)
      end
    end
  end
  return eventFrame or nil
end

-- fn(event, ...) runs on every `event`. Returns true when the client accepted the event, false when it refused
-- it (unknown on this client) or there is no frame; the handler is kept either way.
function NS.on(event, fn)
  if type(event) ~= "string" or type(fn) ~= "function" then return false end
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
  end
  list[#list + 1] = fn
  if refused[event] then return false end
  local f = frame()
  if not f then return false end
  if #list > 1 then return true end
  local ok, err = pcall(f.RegisterEvent, f, event)
  if not ok then
    refused[event] = tostring(err)
    return false
  end
  return true
end

function NS.after(seconds, fn)
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    return (pcall(C_Timer.After, seconds, fn))
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- /candle
---------------------------------------------------------------------------------------------------------------

local commands = {}   -- word -> { fn, help }

function NS.command(word, fn, help)
  if type(word) ~= "string" or type(fn) ~= "function" then return end
  commands[word:lower()] = { fn = fn, help = type(help) == "string" and help or "" }
end

local function helpLines()
  local words = {}
  for w in pairs(commands) do words[#words + 1] = w end
  table.sort(words)
  NS.print("Kobold's Candle commands:")
  if type(NS.toggleWindow) == "function" then NS.print("  /candle - open or close the window") end
  for _, w in ipairs(words) do
    local h = commands[w].help
    NS.print("  /candle " .. w .. (h ~= "" and (" - " .. h) or ""))
  end
end
NS.help = helpLines

-- What a command said is kept, so the owner need not copy chat by hand: collect.said["<word> <rest>"] =
-- { at = time, lines = { ... } }, the newest SAID_KEEP commands, each replaced when typed again. Read after a
-- /reload (the game writes the saved file then). Only what is printed while the command runs: lines a command
-- prints later from a timer or an event are not in it. A run that prints nothing removes that key's earlier entry
-- (review wave B, K12: an old run's lines must not stand for the newest one).
local SAID_KEEP = 40

local function remember(word, rest, lines)
  if type(lines) ~= "table" then return end
  local key = (word .. " " .. rest:lower()):gsub("%s+", " "):gsub(" $", ""):sub(1, 80)
  if #lines == 0 then
    local c = NS.saved().collect
    if type(c) == "table" and type(c.said) == "table" then c.said[key] = nil end
    return
  end
  local said = NS.rdObj(NS.rdObj(NS.saved(), "collect"), "said")
  local at = type(time) == "function" and tonumber((time())) or 0
  said[key] = { at = at, lines = lines }
  local keys = {}
  for k, v in pairs(said) do
    if type(k) ~= "string" or type(v) ~= "table" then said[k] = nil else keys[#keys + 1] = k end
  end
  if #keys > SAID_KEEP then
    table.sort(keys, function(x, y)
      local ax, ay = tonumber(said[x].at) or 0, tonumber(said[y].at) or 0
      if ax ~= ay then return ax > ay end
      return x < y
    end)
    local extra = #keys - SAID_KEEP
    for i = #keys, 1, -1 do
      if extra <= 0 then break end
      if keys[i] ~= key then said[keys[i]] = nil extra = extra - 1 end
    end
  end
end

-- An error caught in a handler of ours (a click, a paint): kept so it can be read after a /reload, because the owner's
-- client does not show Lua errors. NS.caught(where, err): the newest ERRORS_KEEP under collect.said["(errors)"]
-- (a key no command can have), and one chat line per distinct text, at most ERRORS_SAY a session. Never raises.
local ERRORS_KEEP, ERRORS_SAY = 40, 8
local errorsSaid, errorsSaidN = {}, 0
function NS.caught(where, err)
  local text = (tostring(where) .. ": " .. tostring(err)):sub(1, 600)
  pcall(function()
    local said = NS.rdObj(NS.rdObj(NS.saved(), "collect"), "said")
    local e = said["(errors)"]
    if type(e) ~= "table" or type(e.lines) ~= "table" then e = { lines = {} } said["(errors)"] = e end
    e.at = type(time) == "function" and tonumber((time())) or 0
    e.lines[#e.lines + 1] = text
    while #e.lines > ERRORS_KEEP do table.remove(e.lines, 1) end
  end)
  if not errorsSaid[text] and errorsSaidN < ERRORS_SAY then
    errorsSaid[text] = true
    errorsSaidN = errorsSaidN + 1
    pcall(NS.print, "something of Candle's failed (" .. text .. "). It is saved; /reload and tell the author.")
  end
  return text
end

local function slash(msg)
  msg = type(msg) == "string" and msg or ""
  local word, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
  word = (word or ""):lower()
  if word == "" then
    if type(NS.toggleWindow) == "function" then
      local ok, err = pcall(NS.toggleWindow)
      if not ok then NS.print("the window could not open: " .. tostring(err)) end
      return
    end
    helpLines()
    return
  end
  if word == "help" or word == "?" then helpLines() return end
  local c = commands[word]
  if not c then
    NS.print("unknown command \"" .. word .. "\".")
    helpLines()
    return
  end
  local mine = heard == nil and word ~= "reset"
  if mine then heard = {} end
  local ok, err = pcall(c.fn, rest or "", word)
  if not ok then NS.print("/candle " .. word .. " failed: " .. tostring(err)) end
  if mine then
    local lines = heard
    heard = nil
    pcall(remember, word, rest or "", lines)
  end
end
NS.slash = slash

SLASH_KOBOLDSCANDLE1 = "/candle"
if type(SlashCmdList) == "table" then SlashCmdList.KOBOLDSCANDLE = slash end

---------------------------------------------------------------------------------------------------------------
-- Reset
---------------------------------------------------------------------------------------------------------------

-- NS.onReset(fn): fn(what) runs after /candle reset replaced the settings (what = "settings") or /candle reset all
-- yes replaced everything (what = "all"), so a file that acts on a setting (Keys: the overrides) can act on the new
-- one at once (review wave B, K1). Files loaded after Core register here; Core calls none of them by name. Each
-- runs in pcall; a failure is said once per reset.
local resetHooks = {}
function NS.onReset(fn)
  if type(fn) == "function" then resetHooks[#resetHooks + 1] = fn end
end
local function afterReset(what)
  for i = 1, #resetHooks do
    local ok, err = pcall(resetHooks[i], what)
    if not ok then NS.print("after the reset, a part of Candle could not follow the new settings: " .. tostring(err)) end
  end
end

NS.command("reset", function(rest)
  rest = (rest or ""):lower()
  if rest == "all" then
    NS.print("this deletes everything Candle saved on this account: characters, goals, marks and collected"
      .. " readings. Type /candle reset all yes to do it.")
    return
  end
  if rest == "all yes" then
    KoboldsCandleDB = nil
    ensured = nil
    NS.saved()
    NS.print("all saved data cleared. Type /reload to start again.")
    afterReset("all")
    return
  end
  local db = KoboldsCandleDB
  if type(db) ~= "table" then db = {} KoboldsCandleDB = db end
  db.settings, db.ui = {}, {}
  ensured = nil
  NS.saved()
  afterReset("settings")
  NS.print("settings and window layout cleared (characters, goals and collected readings kept)."
    .. " Type /reload to start again. /candle reset all clears everything.")
end, "clear saved settings (reset all: everything)")

---------------------------------------------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------------------------------------------

local starters = {}
NS.loaded = false
NS.failed = false

local function runStarter(fn)
  local ok, err = pcall(fn)
  if not ok and not NS.failed then
    NS.failed = tostring(err)
    NS.print("could not start: " .. NS.failed .. ". Type /candle reset to clear its saved settings, then /reload.")
  end
  return ok
end

function NS.onStart(fn)
  if type(fn) ~= "function" then return end
  if NS.loaded then runStarter(fn) return end
  starters[#starters + 1] = fn
end

-- A table that holds data: anything but empty tables and a version number "v" (the shapes NS.saved() makes).
local function holdsData(t)
  if type(t) ~= "table" then return false end
  for k, v in pairs(t) do
    if type(v) == "table" then
      if holdsData(v) then return true end
    elseif k ~= "v" then
      return true
    end
  end
  return false
end

-- Carries the saved table over from the old spelling of the name (KeboldsCandleDB, until 2026-12-13) to
-- KoboldsCandleDB, at ADDON_LOADED (ticket M1-054). The old table moves only when the new one is missing or holds no
-- data (a table NS.saved() made before the load holds only shapes); the old global is cleared only after a
-- successful move; when both hold data the new is kept, the old is left untouched and say() is called once.
-- -> "moved" | "kept-both" | "nothing" | "failed". No game call: env is the global table.
function NS.carryOver(env, say)
  local OLD, NEW = "KeboldsCandleDB", "KoboldsCandleDB"
  local old, new = env[OLD], env[NEW]
  if not holdsData(old) then return "nothing" end
  if holdsData(new) then
    if type(say) == "function" then
      say("saved data under both the old name (KeboldsCandleDB) and the new one: the new one is used, the old one"
        .. " is left untouched.")
    end
    return "kept-both"
  end
  local ok = pcall(function()
    if type(new) == "table" then
      for k in pairs(new) do new[k] = nil end
      for k, v in pairs(old) do new[k] = v end       -- keep the table a reference may already hold
    else
      env[NEW] = old
    end
  end)
  if not ok or not holdsData(env[NEW]) then return "failed" end
  env[OLD] = nil
  return "moved"
end

local function start()
  if NS.loaded then return end
  NS.loaded = true
  runStarter(function() NS.carryOver(getfenv and getfenv(1) or _G, NS.print) end)
  if not runStarter(function() ensured = nil NS.saved() end) then return end
  for _, fn in ipairs(starters) do runStarter(fn) end
end
NS.start = start

NS.on("ADDON_LOADED", function(_, name)
  if name == NS.ADDON then start() end
end)
