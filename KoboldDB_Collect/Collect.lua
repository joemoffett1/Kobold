-- KoboldDB_Collect/Collect.lua: the wiring. Opens the saved store at login, hands the game's events to the
-- recorders, runs the one-second tick (the trainer window opens with no event this client lets addons see) and the
-- NPC sweep, and answers /kdb. Read-only and quiet: it prints only when asked, or once per kind of problem. See
-- notes/collect.md.
--
--   /kdb                what has been recorded          /kdb visit     who has not been read yet
--   /kdb npcs <from> <to> | <id> ... | stop             the NPC sweep: names and kinds by id (stage F)
--   /kdb off | on       stop or resume recording
--   /kdb export [on | off]     what an export would hold; turn the export for the workshop on or off (off as shipped)

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then return end
local Store, Lists, Game, Rec, Export = C.Store, C.Lists, C.Game, C.Rec, C.Export
if type(Store) ~= "table" or type(Lists) ~= "table" or type(Game) ~= "table"
  or type(Rec) ~= "table" or type(Export) ~= "table" then return end

local env = getfenv and getfenv(0) or _G
local say = Game.say
local ready, writable = false, false
local warned = {}
local lastTrainer
local sweepTicking = false
local idSources = {}

local function guarded(label, fn, ...)
  local ok, a, b, c = pcall(fn, ...)
  if not ok and not warned[label] then
    warned[label] = true
    say("Problem while reading " .. label .. ": " .. tostring(a))
  end
  if ok then return a, b, c end
  return nil
end

local function recording() return ready and Store.isOn() end

---Register where a sweep's ids come from: C.ids("npcs", function() return { 3098, 3099 } end).
function C.ids(name, fn)
  if type(name) == "string" and type(fn) == "function" then idSources[name] = fn end
end

-- ---- start -----------------------------------------------------------------------------------------------------

local function context()
  Store.context(Game.build(), Game.day(), Game.charLine())
end

local function start()
  if ready then return end
  local saved
  -- saved data of the old spelling (KeboldDB_Collect, until 2026-12-13) carried over first (ticket M1-054)
  local moved, keep = Store.carryOver(env.KeboldDBSaved, env.KoboldDBSaved, "KeboldDBSaved", say)
  if moved == "moved" then env.KoboldDBSaved, env.KeboldDBSaved = keep, nil end
  moved, keep = Store.carryOver(env.KeboldDBExport, env.KoboldDBExport, "KeboldDBExport", say)
  if moved == "moved" then env.KoboldDBExport, env.KeboldDBExport = keep, nil end
  -- then opened: what nothing reads any more is dropped from it there (Store.DEAD, ticket M1-055)
  saved, writable = Store.open(env.KoboldDBSaved, function() return math.random(1, 2147483647) end)
  env.KoboldDBSaved = saved
  context()
  ready = true
  if writable and not Export.isOn() then env.KoboldDBExport = nil end
end

-- ---- the tick --------------------------------------------------------------------------------------------------

local function tick()
  if recording() then
    -- a trainer is open when the game reports services for the NPC being talked to
    local services = Game.call("GetNumTrainerServices")
    if type(services) == "number" and services > 0 then
      local guid = Game.call("UnitGUID", "npc")
      if guid and guid ~= lastTrainer then
        lastTrainer = guid
        guarded("the trainer", Rec.trainer)
      end
    else
      lastTrainer = nil
    end
  end
  Game.after(1, tick)
end

local function sweepTick()
  if not Rec.sweepRunning() then
    sweepTicking = false
    return
  end
  local finished = guarded("the sweep", Rec.sweepStep)
  for _, name in ipairs(type(finished) == "table" and finished or {}) do
    local s = Store.sweep(name)
    say(("NPC sweep finished: %d read, %d no answer, %d seconds. /reload writes the saved file."):format(
      s.read or 0, s.miss or 0, s.secs or 0))
  end
  if not Game.after(0.1, sweepTick) then sweepTicking = false end
end

local function startSweep(name, ids, again)
  local n, why = Rec.sweepStart(name, ids, again)
  if not n then
    say("The sweep did not start: " .. tostring(why) .. ".")
    return
  end
  if n == 0 then
    say("Nothing to ask: every id has a reading of this game build already (add 'again' to ask anyway).")
    return
  end
  say(("Asking the game about %d %s, %d a second: about %d minutes. /kdb %s stop stops it."):format(
    n, "NPC" .. (n == 1 and "" or "s"), Rec.RATE, math.ceil(n / Rec.RATE / 60), name))
  if not sweepTicking then
    sweepTicking = true
    if not Game.after(0.1, sweepTick) then
      sweepTicking = false
      Rec.sweepStop(name)
      say("This game has no timer the sweep can use; nothing was asked.")
    end
  end
end

-- ---- events ----------------------------------------------------------------------------------------------------

local handlers = {}

function handlers.PLAYER_LOGIN() start() end
-- The export (P3-033): written only while the player has it on, as a second saved table; with it off the table is
-- taken away, so a file sent by mistake holds no export.
local function writeExport()
  if not ready or not writable then return end
  if Export.isOn() then
    env.KoboldDBExport = (Export.make(Rec.scrubber()))
  else
    env.KoboldDBExport = nil
  end
end

function handlers.PLAYER_LOGOUT()
  if ready then guarded("the export", writeExport) end
end
function handlers.PLAYER_LEAVING_WORLD()
  -- a loading screen: the sweep stops by itself, what was read stays
  for _, name in ipairs(Rec.SWEEPS) do Rec.sweepStop(name) end
end
function handlers.PLAYER_ENTERING_WORLD()
  if ready then context() end
end
function handlers.MERCHANT_SHOW()
  -- the list is there a moment after the window
  local function read()
    if recording() then guarded("the vendor", Rec.vendor) end
  end
  if not Game.after(0.5, read) then read() end
end
local function questWindow(event)
  if recording() then guarded("the quest window", Rec.questWindow, event) end
end
handlers.QUEST_DETAIL, handlers.QUEST_PROGRESS, handlers.QUEST_COMPLETE = questWindow, questWindow, questWindow
function handlers.GOSSIP_SHOW()
  if recording() then guarded("the greeting", Rec.gossip) end
end
function handlers.QUEST_GREETING()
  if recording() then guarded("the greeting", Rec.greeting) end
end
function handlers.ITEM_TEXT_READY()
  if recording() then guarded("the book", Rec.book) end
end
-- stage F (P3-032): the loot counter, NPCs sighted, the craft log, the escort trail. Watching only.
function handlers.LOOT_OPENED()
  if recording() then guarded("the loot", Rec.loot) end
end
function handlers.COMBAT_LOG_EVENT_UNFILTERED()
  if not recording() then return end
  local kind, dest = Game.combatEvent()
  if kind == "PARTY_KILL" then guarded("a kill", Rec.kill, dest) end
end
function handlers.PLAYER_TARGET_CHANGED()
  if recording() then guarded("an NPC in sight", Rec.sight, "target") end
end
function handlers.UPDATE_MOUSEOVER_UNIT()
  if recording() then guarded("an NPC in sight", Rec.sight, "mouseover") end
end
function handlers.UNIT_SPELLCAST_SUCCEEDED(_, unit, _, spell)
  if recording() then Rec.cast(unit, spell) end
end
function handlers.CHAT_MSG_LOOT(_, text)
  if recording() then guarded("the craft log", Rec.created, text) end
end
-- QUEST_ACCEPTED's values are (questID) on the current client and (log index, questID) on older ones. The walk is
-- recorded here always (ticket M1-055: Kobold's Candle's own recorder is gone). An older Candle that still has its
-- recorder records the same walk too; the workshop keeps one walk per quest (build/saved_collect.py).
function handlers.QUEST_ACCEPTED(_, a, b)
  local id = (type(b) == "number" and b > 0) and b or a
  if recording() then guarded("the escort walk", Rec.trailStart, id) end
end
function handlers.QUEST_TURNED_IN(_, id)
  if ready then guarded("the escort walk", Rec.trailTurnedIn, id) end
end
local SPEECH = { CHAT_MSG_MONSTER_SAY = "say", CHAT_MSG_MONSTER_YELL = "yell", CHAT_MSG_MONSTER_EMOTE = "emote",
  CHAT_MSG_MONSTER_WHISPER = "whisper" }
for event, kind in pairs(SPEECH) do
  handlers[event] = function(_, text, name, _, _, target, _, _, _, _, _, _, guid)
    if recording() then guarded("what an NPC said", Rec.speech, kind, text, name, target, guid) end
  end
end

local frame
if type(env.CreateFrame) == "function" then
  local ok, f = pcall(env.CreateFrame, "Frame")
  if ok and type(f) == "table" then frame = f end
end
if frame then
  pcall(frame.SetScript, frame, "OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then guarded(event, h, event, ...) end
  end)
  for event in pairs(handlers) do pcall(frame.RegisterEvent, frame, event) end
end
Game.after(1, tick)

-- ---- /kdb ------------------------------------------------------------------------------------------------------

local function numbersIn(text)
  local out = {}
  for n in text:gmatch("%d+") do out[#out + 1] = tonumber(n) end
  return out
end

local function command(msg)
  local text = string.lower(tostring(msg or "")):match("^%s*(.-)%s*$")
  local word, rest = text:match("^(%S*)%s*(.-)$")
  if not ready then
    say("Not started yet (the game has not finished logging in).")
    return
  end
  if word == "" or word == "status" then
    local parts = {}
    for _, row in ipairs(Lists.summary()) do
      if row.n > 0 then parts[#parts + 1] = row.label .. " " .. row.n end
    end
    say(#parts > 0 and (table.concat(parts, ". ") .. ".") or "Nothing recorded yet.")
    say(("Recording is %s.%s /kdb visit, /kdb npcs <from> <to>, /kdb export, /kdb off | on."):format(
      Store.isOn() and "on" or "off (/kdb on)",
      writable and "" or " The saved file was written by a newer version: nothing is saved this session."))
  elseif word == "visit" then
    for _, line in ipairs(Lists.visitLines(Game.mapName, 40)) do say(line) end
  elseif word == "off" then
    Store.setOn(false)
    for _, name in ipairs(Rec.SWEEPS) do Rec.sweepStop(name) end
    say("Recording is off until you type /kdb on.")
  elseif word == "on" then
    Store.setOn(true)
    say("Recording is on.")
  elseif word == "export" then
    if not writable then
      say("The saved file was written by a newer version: no export is made this session.")
    elseif rest == "on" then
      Export.setOn(true)
      say("The export is ON. When you log out (or /reload), a copy of what this collector recorded is written for the Kobold workshop.")
      local _, n = Export.make(Rec.scrubber())
      for _, line in ipairs(Export.lines(n or {})) do say(line) end
      say("Nothing is sent by the game. To share it, send the file WTF/Account/<your account>/SavedVariables/KoboldDB_Collect.lua yourself. /kdb export off stops it.")
    elseif rest == "off" then
      Export.setOn(false)
      env.KoboldDBExport = nil
      say("The export is off. No export is written, and one written earlier is removed at the next log out or /reload.")
    else
      local _, n = Export.make(Rec.scrubber())
      say(Export.isOn() and "The export is ON: a copy for the Kobold workshop is written when you log out or /reload."
        or "The export is off: nothing is written for anybody else. /kdb export on turns it on. This is what it would hold:")
      for _, line in ipairs(Export.lines(n or {})) do say(line) end
    end
  elseif word == "npcs" then
    if rest == "stop" then
      local s = Rec.sweepStop(word)
      say(s and ("Stopped: %d read, %d no answer. What was read stays."):format(s.read or 0, s.miss or 0) or "No sweep is running.")
    elseif rest == "status" or (rest == "" and Rec.sweepRunning(word)) then
      local at, total, read, miss = Rec.sweepStatus(word)
      if at then
        say(("%d of %d asked, %d read, %d no answer."):format(at, total, read, miss))
      else
        local s = Store.sweep(word)
        say(s.asked and ("The last sweep: %d asked, %d read, %d no answer%s."):format(s.asked, s.read or 0, s.miss or 0,
          s.done and "" or ", stopped early") or "No sweep has run yet.")
      end
    elseif not Store.isOn() then
      say("Recording is off (/kdb on).")
    else
      local again = rest:find("again", 1, true) ~= nil
      local nums = numbersIn(rest)
      local ids
      if #nums == 2 and nums[2] >= nums[1] and nums[2] - nums[1] <= 100000 then
        ids = {}
        for id = nums[1], nums[2] do ids[#ids + 1] = id end
      elseif #nums > 0 then
        ids = nums
      elseif idSources[word] then
        ids = guarded("the sweep's list", idSources[word])
      end
      if type(ids) ~= "table" or #ids == 0 then
        say("Which NPCs? /kdb npcs <from id> <to id> asks a range; /kdb npcs <id> <id> ... asks those.")
      else
        startSweep(word, ids, again)
      end
    end
  else
    say("Usage: /kdb [visit | npcs <from> <to> | npcs stop | export [on | off] | off | on]")
  end
end
C.command = command

env.SLASH_KOBOLDDB1 = "/kdb"
if type(env.SlashCmdList) == "table" then
  env.SlashCmdList["KOBOLDDB"] = function(msg) guarded("/kdb", command, msg) end
end
