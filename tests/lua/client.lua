-- The one shared stand-in client for Kobold's Candle's Lua tests (PLAN.md 3.7).
--
--   local client = dofile(<tests/lua>/client.lua)
--   client.install([state])          fresh globals shaped like the documented Forever returns (PLAN.md 2.3)
--   client.without("C_QuestLog.GetTrivialRange")   remove one call (any dotted path from _G);
--   client.without("event:QUEST_DATA_LOAD_RESULT") make one event unknown (RegisterEvent then errors, as in game);
--   client.without("frame:PlayerModel")            make one frame type unknown to CreateFrame
--   client.load(addonDir, {"Core.lua", ...})       run addon files in that order, then ADDON_LOADED
--   client.login()                   PLAYER_LOGIN + PLAYER_ENTERING_WORLD
--   client.fire(event, ...)          deliver an event to every frame registered for it
--   client.tick(seconds)             advance the clock and run due C_Timer callbacks
--   client.chat                      every line printed to the chat frame (colour codes kept)
--   client.slash("count")            run "/candle count" through SlashCmdList
--   client.state                     the data the stand-in answers from (change it, then fire events)
--   client.reload()                  forget the addon's namespace but keep KoboldsCandleDB (like /reload)
--
-- Added by the collect session (M3), all driven by client.state:
--   state.npc = { guid = "Creature-0-1-0-1-3143-0000000001", name = "Gornek" }   what UnitGUID / UnitName answer
--                                    for "npc" and "questnpc" (nil = nobody in front of the player)
--   state.window = { id, title, text, objective, xp, money, rewards = { {id, n, name} }, choices = {...} }
--                                    the open quest window (QuestFrame globals); nil = none open (they answer 0 / "")
--   state.greeting = { available = { {id, title} }, active = { {id, title} } }     the greeting window's lists
--   state.gossip.available / .active entries are C_GossipInfo's documented shape: { title, questLevel, isTrivial,
--                                    frequency, repeatable, isComplete, isLegendary, isIgnored, questID }
--   state.onTaxi (UnitOnTaxi), state.taxiMap (GetTaxiMapID), state.itemGUIDs[guid] = itemID (C_Item.GetItemIDByGUID),
--   state.quests[id].spells = { spell ids } (C_QuestInfoSystem.GetQuestRewardSpells), .group, .objectives
--   client.guid(kind, id)            a GUID string in the modern format ("Creature-0-1-0-1-<id>-0000000001")
--
-- Added by the mine session (2026-11-16), shaped like the owner's first survey file (notes/client-data.md):
--   client.run(seconds [, step])     frames: every step (default 0.05 s) runs the due timers, then every frame's
--                                    OnUpdate(frame, step). client.tick alone runs no OnUpdate.
--   client.requests                  { { id, at } } every RequestLoadQuestByID call, in order
--   state.loadDelay (seconds, default 0.1; 0 = the load result arrives inside the request call),
--   state.loadSilent[id] = true (no load result ever), state.loadFail[id] = true (a result that says false)
--   state.quests[id].rewards / .choices = { { id, n } }  GetNumQuestLogRewards(id), GetQuestLogRewardInfo(i, id)
--                                    (6 returns, as the survey's file shows them for an item the client had not
--                                    loaded: nil, nil, 1, 0, nil, itemID; with nothing there nil, nil, 1, 0),
--                                    GetNumQuestLogChoices(id), GetQuestLogChoiceInfo(i, id) (8 returns; the item
--                                    id 6th is an ASSUMPTION). state.itemLoad = seconds after the first asking at
--                                    which the item's name, texture, real count and quality come too (default 0.5,
--                                    0 = at once, false = never): an ASSUMPTION, the survey only saw the first look
--   state.quests[id].objective       the tooltip's wrapped line (C_TooltipInfo.GetHyperlink("quest:<id>").lines:
--                                    title, a blank line, then { leftText, wrapText = true })
--   state.quests[id].tag = { tagName, tagID }   GetQuestTagInfo's answer as the game gave it (no isElite)
--   GetQuestLogRewardXP answers two values (the game did); the event PLAYER_LEAVING_WORLD is known.
--
-- Frames come from widgets.lua (owned by the UI session): every unknown key of a frame is a no-op function, so
-- code must test template children with type(x) == "table". Nothing here is a confirmed Forever value: the shapes
-- follow Blizzard's documented returns, the numbers are made up. Correct them from the survey's saved file.

local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local makeWidgets = dofile(here .. "widgets.lua")

local client = {}

local DEFAULT_EVENTS = {
  "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LEVEL_UP",
  "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "GOSSIP_SHOW", "GOSSIP_CLOSED",
  "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_PROGRESS",
  "QUEST_GREETING", "QUEST_FINISHED", "QUEST_LOG_UPDATE", "QUEST_DATA_LOAD_RESULT", "TAXIMAP_OPENED",
  "UPDATE_FACTION", "SKILL_LINES_CHANGED",
}
local FRAME_TYPES = { "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar",
  "GameTooltip", "PlayerModel", "ModelScene", "Cooldown" }

-- A small world: Horde troll on Durotar (made-up ids where Forever's are not known).
local function defaultState()
  return {
    player = { name = "Testtroll", realm = "Stand In", side = "Horde", race = "Troll", raceFile = "Troll",
      raceID = 8, class = "Hunter", classFile = "HUNTER", classID = 3, level = 12, guid = "Player-1-0001" },
    build = { "1.60.1", "70938", "Nov 1 2026", 16001 },
    completed = { 788, 789, 790, 791, 792, 793, 794, 804, 805, 806, 808, 817, 818, 823, 826, 827, 828, 829, 830,
      831, 832, 834, 835, 837 },
    -- the quest log: headers and quests, in order
    log = {
      { header = true, title = "Durotar" },
      { id = 840, title = "Conscript of the Horde", level = 10 },
      { id = 784, title = "Vanquish the Betrayers", level = 10, complete = true },
      { header = true, title = "The Barrens" },
      { id = 842, title = "Crossroads Conscription", level = 12, failed = true },
    },
    -- facts the getters answer for any quest id (absent = the getter answers nil)
    quests = {
      [788] = { title = "Cutting Teeth", level = 2, xp = 170, money = 35 },
      [840] = { title = "Conscript of the Horde", level = 10, xp = 420 },
      [784] = { title = "Vanquish the Betrayers", level = 10, xp = 875, money = 450 },
      [842] = { title = "Crossroads Conscription", level = 12 },
      [2] = { title = "Sharptalon's Claw", level = 30, xp = 2450, elite = false },
    },
    trivialRange = 5,
    map = 1411,           -- where the player stands
    pos = { 0.452, 0.123 },
    zoneText = "Durotar", subZoneText = "Razor Hill",
    maps = {
      [946] = { name = "Cosmic", mapType = 0, parent = 0 },
      [947] = { name = "Azeroth", mapType = 1, parent = 946 },
      [1414] = { name = "Kalimdor", mapType = 2, parent = 947 },
      [1411] = { name = "Durotar", mapType = 3, parent = 1414 },
      [1413] = { name = "The Barrens", mapType = 3, parent = 1414 },
      [1454] = { name = "Orgrimmar", mapType = 3, parent = 1414 },
      [2524] = { name = "Darkspear Islands", mapType = 3, parent = 1414 },
    },
    explored = {
      [1411] = { { textureWidth = 256, textureHeight = 256, offsetX = 512, offsetY = 0, isShownByMouseOver = false,
        fileDataIDs = { 270341, 270342 } } },
    },
    taxi = {
      [1414] = {
        { nodeID = 23, name = "Orgrimmar, Durotar", faction = 2, position = { x = 0.55, y = 0.42 }, isUndiscovered = false },
        { nodeID = 25, name = "The Crossroads, The Barrens", faction = 2, position = { x = 0.52, y = 0.53 }, isUndiscovered = true },
      },
      [1411] = {
        { nodeID = 23, name = "Orgrimmar, Durotar", faction = 2, position = { x = 0.45, y = 0.10 }, isUndiscovered = false },
      },
    },
    factions = { [76] = { name = "Orgrimmar", reaction = 5, value = 3100 }, [530] = { name = "Darkspear Trolls", reaction = 6, value = 9500 } },
    gossip = { available = {}, active = {} },
    greeting = { available = {}, active = {} },
    npc = nil, window = nil, onTaxi = false, taxiMap = nil, itemGUIDs = {},
    spells = {},
  }
end

local G = _G
local installed = {}     -- global names this client set, so install() can put the originals back
local originals = {}     -- what those globals were before (false = absent)
local function set(name, v)
  if originals[name] == nil then originals[name] = G[name] or false end
  installed[name] = true
  G[name] = v
end

local function copyArr(t) local o = {} for i, v in ipairs(t or {}) do o[i] = v end return o end

local function vector(x, y)
  local v = { x = x, y = y }
  v.GetXY = function(self) return self.x, self.y end
  return v
end

function client.install(state)
  for name in pairs(installed) do
    if originals[name] then G[name] = originals[name] else G[name] = nil end
  end
  installed = {}
  G.KoboldsCandleNS, G.KoboldsCandleDB = nil, nil
  local S = state or defaultState()
  client.state = S
  client.now, client.timers, client.chat, client.frames, client.errors = 1000, {}, {}, {}, {}
  client.events = {}
  for _, e in ipairs(DEFAULT_EVENTS) do client.events[e] = true end
  client.frameTypes = {}
  for _, t in ipairs(FRAME_TYPES) do client.frameTypes[t] = true end
  client.calls = {}      -- name -> count of calls of recorded stand-in functions
  client.requests = {}   -- { id, at } per RequestLoadQuestByID call
  local function note(name) client.calls[name] = (client.calls[name] or 0) + 1 end

  local widget = makeWidgets(client.frames)
  local function frame(kind, name, parent, template)
    local f = widget(kind, name, parent, template)
    f.shown = false
    f.points = {}
    f.RegisterEvent = function(self, e)
      if not client.events[e] then error("Attempt to register unknown event \"" .. tostring(e) .. "\"", 2) end
      self.events[e] = true
    end
    f.UnregisterAllEvents = function(self) self.events = {} end
    f.IsEventRegistered = function(self, e) return self.events[e] == true end
    f.SetPoint = function(self, ...) self.point = { ... } self.points[#self.points + 1] = { ... } end
    f.ClearAllPoints = function(self) self.point = nil self.points = {} end
    f.SetAllPoints = function(self, other) self.allPoints = other or true end
    f.SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end
    f.SetFrameStrata = function(self, s) self.strata = s end
    f.EnableMouse = function(self, v) self.mouse = v end
    if kind == "PlayerModel" then
      f.SetCreature = function(self, id) self.creature = id note("PlayerModel.SetCreature") end
      f.SetDisplayInfo = function(self, id) self.displayInfo = id end
      f.SetUnit = function(self, u) self.unit = u end
      f.ClearModel = function(self) self.creature = nil end
    end
    client.frames[#client.frames + 1] = f
    if name then set(name, f) end
    return f
  end
  client.frame = frame

  set("CreateFrame", function(kind, name, parent, template)
    if not client.frameTypes[kind] then error("CreateFrame: Unknown frame type '" .. tostring(kind) .. "'", 2) end
    return frame(kind, name, parent, template)
  end)
  set("UIParent", frame("Frame", nil, nil))
  G.UIParent.shown = true
  set("DEFAULT_CHAT_FRAME", frame("Frame", nil, G.UIParent))
  G.DEFAULT_CHAT_FRAME.AddMessage = function(_, text) client.chat[#client.chat + 1] = text end
  set("print", function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    client.chat[#client.chat + 1] = table.concat(parts, " ")
  end)
  set("SlashCmdList", {})
  set("time", function() return math.floor(client.now) end)
  set("GetTime", function() return client.now end)
  set("date", os.date)
  set("geterrorhandler", function() return function(e) client.errors[#client.errors + 1] = e end end)
  set("GetBuildInfo", function() return S.build[1], S.build[2], S.build[3], S.build[4] end)
  set("GetRealmName", function() return S.player.realm end)

  -- unit functions
  local function npcUnit(u) return (u == "npc" or u == "questnpc") and type(S.npc) == "table" and S.npc or nil end
  set("UnitName", function(u)
    if u == "player" then return S.player.name, nil end
    local n = npcUnit(u)
    if n then return n.name, nil end
  end)
  set("UnitFactionGroup", function(u) if u == "player" then return S.player.side, S.player.side end end)
  set("UnitRace", function(u) if u == "player" then return S.player.race, S.player.raceFile, S.player.raceID end end)
  set("UnitClass", function(u) if u == "player" then return S.player.class, S.player.classFile, S.player.classID end end)
  set("UnitLevel", function(u) if u == "player" then return S.player.level end end)
  set("UnitGUID", function(u)
    if u == "player" then return S.player.guid end
    local n = npcUnit(u)
    if n then return n.guid end
  end)
  set("UnitOnTaxi", function() return S.onTaxi == true end)
  set("C_Item", { GetItemIDByGUID = function(guid) return S.itemGUIDs and S.itemGUIDs[guid] or nil end })
  set("GetTaxiMapID", function() return S.taxiMap end)
  set("GetZoneText", function() return S.zoneText end)
  set("GetSubZoneText", function() return S.subZoneText end)
  set("IsSpellKnown", function(id) return S.spells[id] == true end)
  set("IsPlayerSpell", function(id) return S.spells[id] == true end)

  -- C_Timer
  set("C_Timer", {
    After = function(sec, fn) client.timers[#client.timers + 1] = { at = client.now + (sec or 0), fn = fn } end,
    NewTimer = function(sec, fn)
      local t = { at = client.now + (sec or 0), fn = fn }
      t.Cancel = function(self) self.cancelled = true end
      t.IsCancelled = function(self) return self.cancelled == true end
      client.timers[#client.timers + 1] = t
      return t
    end,
  })

  -- C_QuestLog (documented on Forever, PLAN.md 2.3)
  local function entries()
    local out, quests = {}, 0
    for i, e in ipairs(S.log) do
      out[i] = e
      if not e.header then quests = quests + 1 end
    end
    return out, quests
  end
  local function logIndex(id)
    for i, e in ipairs(S.log) do if e.id == id then return i end end
  end
  local function isDone(id) for _, d in ipairs(S.completed) do if d == id then return true end end return false end
  local function facts(id) return S.quests[id] end
  set("C_QuestLog", {
    GetAllCompletedQuestIDs = function() note("GetAllCompletedQuestIDs") return copyArr(S.completed) end,
    IsQuestFlaggedCompleted = function(id) return isDone(id) end,
    GetNumQuestLogEntries = function() local e, q = entries() return #e, q end,
    GetInfo = function(i)
      local e = S.log[i]
      if not e then return nil end
      local f = e.id and facts(e.id) or {}
      return { title = e.title, questLogIndex = i, questID = e.id or 0, campaignID = nil, level = e.level or 0,
        difficultyLevel = e.level or 0, suggestedGroup = e.group or 0, frequency = e.frequency or 0,
        isHeader = e.header == true, isCollapsed = false, startEvent = false, isTask = false, isBounty = false,
        isStory = false, isScaling = false, isOnMap = true, hasLocalPOI = false, isHidden = e.hidden == true,
        isAutoComplete = false, overridesSortOrder = false, readyForTranslation = true, _xp = f.xp }
    end,
    GetQuestIDForLogIndex = function(i) local e = S.log[i] return e and e.id or nil end,
    GetLogIndexForQuestID = function(id) return logIndex(id) end,
    IsOnQuest = function(id) return logIndex(id) ~= nil end,
    IsComplete = function(id) local i = logIndex(id) return i ~= nil and S.log[i].complete == true end,
    ReadyForTurnIn = function(id) local i = logIndex(id) return i ~= nil and S.log[i].complete == true end,
    IsFailed = function(id) local i = logIndex(id) return i ~= nil and S.log[i].failed == true end,
    GetQuestObjectives = function(id)
      local f = facts(id)
      if not f then return {} end
      if f.objectives then return copyArr(f.objectives) end
      return { { text = "0/5 " .. (f.title or "thing") .. " slain", type = "monster", finished = false,
        numFulfilled = 0, numRequired = 5 } }
    end,
    GetTitleForQuestID = function(id) local f = facts(id) return f and f.title or nil end,
    RequestLoadQuestByID = function(id)
      note("RequestLoadQuestByID")
      client.requests[#client.requests + 1] = { id = id, at = client.now }
      if S.loadSilent and S.loadSilent[id] then return end
      local function answer()
        client.fire("QUEST_DATA_LOAD_RESULT", id, facts(id) ~= nil and not (S.loadFail and S.loadFail[id]))
      end
      if S.loadDelay == 0 then answer() else C_Timer.After(S.loadDelay or 0.1, answer) end
    end,
    GetQuestDifficultyLevel = function(id) local f = facts(id) return f and f.level or 0 end,
    GetQuestTagInfo = function(id)
      local f = facts(id)
      if f and type(f.tag) == "table" then return { tagName = f.tag.tagName, tagID = f.tag.tagID } end
      if not f or f.elite == nil then return nil end
      return { tagName = f.elite and "Elite" or "Group", tagID = f.elite and 1 or 41, isElite = f.elite == true }
    end,
    GetQuestType = function(id) local f = facts(id) return f and (f.elite and 1 or 0) or nil end,
    GetSuggestedGroupSize = function(id) local f = facts(id) return f and f.group or 0 end,
    IsRepeatableQuest = function(id) local f = facts(id) return f and f.repeatable == true or false end,
    IsQuestTrivial = function(id) local f = facts(id) return f ~= nil and f.level + S.trivialRange < S.player.level end,
    GetTrivialRange = function() return S.trivialRange end,
    GetRequiredMoney = function() return 0 end,
  })

  -- the reward globals of U1 (whether they exist on Forever is not known: present here, removed in tests)
  local function win() return type(S.window) == "table" and S.window or nil end
  set("GetRewardXP", function() local w = win() return w and w.xp or 0 end)
  set("GetRewardMoney", function() local w = win() return w and w.money or 0 end)
  set("GetNumQuestRewards", function() local w = win() return w and #(w.rewards or {}) or 0 end)
  set("GetQuestText", function() local w = win() return w and w.text or "" end)
  set("GetObjectiveText", function() local w = win() return w and w.objective or "" end)
  set("GetRewardText", function() return "" end)
  set("GetQuestLogRewardXP", function(id) local f = facts(id) local xp = f and f.xp or 0 return xp, xp end)
  set("GetQuestLogRewardMoney", function(id) local f = facts(id) return f and f.money or 0 end)
  -- reward and choice items by quest id, as the survey's saved file shows them: name and texture not there yet,
  -- the count 3rd, 0 4th, the item id 6th; asked for an item that is not there the game still answered count 1
  -- ASSUMED: once the client has the item (S.itemLoad seconds after it was first asked for; default 0.5, false =
  -- never, 0 = at once) the same call answers name, texture, the real count, quality, usable, item id.
  client.itemAsked = {}
  local function logItem(kind, i, id)
    local f = facts(id)
    local list = f and f[kind] or nil
    local it = type(list) == "table" and list[i] or nil
    if not it then return nil end
    local iid = it.id or it[1]
    if not iid then return nil, nil, 1, 0, nil, nil end          -- an item the game does not name (yet)
    client.itemAsked[iid] = client.itemAsked[iid] or client.now
    local wait = S.itemLoad == nil and 0.5 or S.itemLoad
    if wait == false or client.now - client.itemAsked[iid] < wait then return nil, nil, 1, 0, nil, iid end
    return it.name or ("Item " .. iid), 134400, it.n or it[2] or 1, it.quality or 1, true, iid
  end
  set("GetNumQuestLogRewards", function(id) local f = facts(id) return f and type(f.rewards) == "table" and #f.rewards or 0 end)
  set("GetQuestLogRewardInfo", function(i, id)
    local name, texture, n, quality, usable, iid = logItem("rewards", i, id)
    if n == nil then return nil, nil, 1, 0, nil, nil end
    return name, texture, n, quality, usable, iid
  end)
  set("GetNumQuestLogChoices", function(id) local f = facts(id) return f and type(f.choices) == "table" and #f.choices or 0 end)
  set("GetQuestLogChoiceInfo", function(i, id)
    local name, texture, n, quality, usable, iid = logItem("choices", i, id)
    if n == nil then return nil, nil, 1, 0, nil, nil, nil, nil end
    return name, texture, n, quality, usable, iid, nil, nil
  end)
  -- quest giver window globals (QuestFrame)
  set("GetQuestID", function() local w = win() return w and w.id or 0 end)
  set("GetTitleText", function() local w = win() return w and w.title or "" end)
  local function windowItem(kind, i)
    local w = win()
    local list = w and (kind == "reward" and w.rewards or kind == "choice" and w.choices) or nil
    return list and list[i] or nil
  end
  -- name, texture, count, quality, isUsable, itemID
  set("GetQuestItemInfo", function(kind, i)
    local it = windowItem(kind, i)
    if not it then return nil end
    return it.name or ("Item " .. it.id), 134400, it.n or 1, 1, true, it.id
  end)
  set("GetQuestItemLink", function(kind, i)
    local it = windowItem(kind, i)
    if not it then return nil end
    return "|cffffffff|Hitem:" .. it.id .. "::::::::12:::::::|h[" .. (it.name or "Item") .. "]|h|r"
  end)
  set("GetNumQuestChoices", function() local w = win() return w and #(w.choices or {}) or 0 end)
  set("GetNumQuestItems", function() return 0 end)
  set("GetQuestMoneyToGet", function() return 0 end)
  -- the greeting window: isTrivial, frequency, isRepeatable, isLegendary, questID
  local function greet(kind) return type(S.greeting) == "table" and S.greeting[kind] or {} end
  set("GetNumAvailableQuests", function() return #greet("available") end)
  set("GetAvailableQuestInfo", function(i)
    local q = greet("available")[i]
    if not q then return nil end
    return false, 0, false, false, q.id
  end)
  set("GetAvailableTitle", function(i) local q = greet("available")[i] return q and q.title or nil end)
  set("GetNumActiveQuests", function() return #greet("active") end)
  set("GetActiveQuestID", function(i) local q = greet("active")[i] return q and q.id or 0 end)
  set("GetActiveTitle", function(i) local q = greet("active")[i] return q and q.title or nil end)

  set("C_QuestInfoSystem", { GetQuestRewardSpells = function(id)
    local f = facts(id)
    return copyArr(f and f.spells or {})
  end })
  set("C_GossipInfo", {
    GetAvailableQuests = function() return copyArr(S.gossip.available) end,
    GetActiveQuests = function() return copyArr(S.gossip.active) end,
  })
  set("C_TooltipInfo", {
    GetHyperlink = function(link)
      local id = tonumber(tostring(link):match("^quest:(%d+)"))
      local f = id and facts(id)
      if not f then return nil end
      return { type = 23, id = id, lines = { { leftText = f.title, type = 0 }, { leftText = " ", type = 1 },
        { leftText = f.objective or "Kill 5 things.", type = 0, wrapText = true } } }
    end,
  })
  set("C_PlayerInfo", { GetContentDifficultyQuestForPlayer = function(id)
    local f = facts(id)
    if not f then return nil end
    local d = f.level - S.player.level
    return d >= 5 and 4 or d >= 3 and 3 or d >= -2 and 2 or d >= -S.trivialRange and 1 or 0
  end })
  set("GetQuestDifficultyColor", function(level)
    local d = (level or 0) - S.player.level
    if d >= 5 then return { r = 1, g = 0.1, b = 0.1, font = "QuestDifficulty_Impossible" } end
    if d >= 3 then return { r = 1, g = 0.5, b = 0.25, font = "QuestDifficulty_VeryDifficult" } end
    if d >= -2 then return { r = 1, g = 1, b = 0, font = "QuestDifficulty_Difficult" } end
    if d >= -S.trivialRange then return { r = 0.25, g = 0.75, b = 0.25, font = "QuestDifficulty_Standard" } end
    return { r = 0.5, g = 0.5, b = 0.5, font = "QuestDifficulty_Trivial" }
  end)

  -- reputation (U6: which of the two exists on Forever is not known)
  set("C_Reputation", {
    GetFactionDataByID = function(id)
      local f = S.factions[id]
      if not f then return nil end
      return { factionID = id, name = f.name, reaction = f.reaction, currentStanding = f.value,
        currentReactionThreshold = 3000, nextReactionThreshold = 9000 }
    end,
  })
  set("GetFactionInfoByID", function(id)
    local f = S.factions[id]
    if not f then return nil end
    return f.name, "", f.reaction, 3000, 9000, f.value, false, false, false, false, false, false, false, id
  end)

  -- maps
  local function mapInfo(id)
    local m = S.maps[id]
    if not m then return nil end
    return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parent, flags = 0 }
  end
  set("C_Map", {
    GetMapInfo = mapInfo,
    GetBestMapForUnit = function(u) if u == "player" then return S.map end end,
    GetPlayerMapPosition = function(mapID, u)
      if u ~= "player" or mapID ~= S.map or not S.pos then return nil end
      return vector(S.pos[1], S.pos[2])
    end,
    GetMapChildrenInfo = function(id)
      local out = {}
      for cid, m in pairs(S.maps) do if m.parent == id then out[#out + 1] = mapInfo(cid) end end
      table.sort(out, function(a, b) return a.mapID < b.mapID end)
      return out
    end,
    GetMapRectOnMap = function(id, top) if S.maps[id] and S.maps[top] then return 0.4, 0.6, 0.3, 0.5 end end,
    GetMapArtLayers = function(id)
      if not S.maps[id] then return nil end
      return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256, minScale = 1, maxScale = 1,
        additionalZoomSteps = 0 } }
    end,
    GetMapArtLayerTextures = function(id, layer)
      if not S.maps[id] or layer ~= 1 then return nil end
      local out = {}
      for i = 1, 12 do out[i] = 100000 + id * 16 + i end
      return out
    end,
    GetMapArtID = function(id) return S.maps[id] and id + 10000 or nil end,
    GetMapInfoAtPosition = function(id) return mapInfo(id) end,
    GetMapHighlightInfoAtPosition = function() return nil end,
    GetAreaInfo = function(area) return area == 14 and "Durotar" or nil end,
    GetWorldPosFromMapPos = function() return nil end,
    GetMapPosFromWorldPos = function() return nil end,
    SetUserWaypoint = function() note("SetUserWaypoint") end,
    ClearUserWaypoint = function() end,
    GetMapLinksForMap = function() return {} end,
  })
  set("C_MapExplorationInfo", { GetExploredMapTextures = function(id)
    local out = {}
    for i, t in ipairs(S.explored[id] or {}) do out[i] = t end
    return out
  end })
  set("C_TaxiMap", {
    GetTaxiNodesForMap = function(id) local out = {} for i, n in ipairs(S.taxi[id] or {}) do out[i] = n end return out end,
    GetAllTaxiNodes = function(id)
      local out = {}
      for i, n in ipairs(S.taxi[id] or {}) do
        out[i] = { nodeID = n.nodeID, name = n.name, position = n.position, state = n.isUndiscovered and 2 or 1, slotIndex = i }
      end
      return out
    end,
  })

  -- the world map: a canvas our test frame may be parented to (U9)
  local wm = frame("Frame", "WorldMapFrame", G.UIParent)
  local canvas = frame("Frame", nil, wm)
  wm.GetCanvas = function() return canvas end
  wm.AddDataProvider = function() note("WorldMapFrame.AddDataProvider") end
  wm.GetMapID = function() return S.map end
  client.canvas = canvas
  return S
end

-- Remove one call, event or frame type ("C_QuestLog.GetTrivialRange", "UnitRace", "event:X", "frame:PlayerModel").
function client.without(path)
  local kind, name = path:match("^(%a+):(.+)$")
  if kind == "event" then client.events[name] = nil return end
  if kind == "frame" then client.frameTypes[name] = nil return end
  local t, last = G, nil
  local parts = {}
  for p in path:gmatch("[^%.]+") do parts[#parts + 1] = p end
  for i = 1, #parts - 1 do
    t = rawget(t, parts[i])
    if type(t) ~= "table" then return end
  end
  last = parts[#parts]
  t[last] = nil
end

function client.fire(event, ...)
  local list = {}
  for _, f in ipairs(client.frames) do list[#list + 1] = f end
  for _, f in ipairs(list) do
    if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end

function client.tick(seconds)
  local stop = client.now + (seconds or 0)
  for _ = 1, 10000 do
    local best, bi = nil, nil
    for i, t in ipairs(client.timers) do
      if t.at <= stop and (not best or t.at < best.at) then best, bi = t, i end
    end
    if not best then break end
    table.remove(client.timers, bi)
    if best.at > client.now then client.now = best.at end
    if not best.cancelled then best.fn(best) end
  end
  client.now = stop
end

-- Frames: every `step` seconds (default 0.05) the due timers run, then every frame's OnUpdate(frame, step).
function client.run(seconds, step)
  step = step or 0.05
  local stop = client.now + (seconds or 0)
  while client.now + step <= stop + 1e-9 do
    client.tick(step)
    local list = {}
    for _, f in ipairs(client.frames) do list[#list + 1] = f end
    for _, f in ipairs(list) do
      local fn = f.scripts and f.scripts.OnUpdate
      if type(fn) == "function" then fn(f, step) end
    end
  end
end

-- Kobold DB step 1 (2026-11-17): the data moved to the folders KoboldDB and KoboldDB_Quests (tests/lua/kdb.lua).
-- As the game loads an addon's `## Dependencies:` first, client.load loads them before the addon's files when the
-- addon's .toc names them; a name of the old data files (DataQuests.lua ... DataChains.lua) in a list is skipped
-- when the file is no longer in the addon folder (the dependency gave the same data).
local kdb = dofile(here .. "kdb.lua")
client.kdb = kdb

function client.load(dir, files, addonName)
  dir = dir:gsub("[/\\]$", "") .. "/"
  local okDeps, why = kdb.ensure(dir .. "KoboldsCandle.toc")
  if not okDeps then error("cannot load the data addon: " .. tostring(why)) end
  local kept = {}
  for _, f in ipairs(files) do
    local h = kdb.MOVED[f] and io.open(dir .. f, "r")
    if h then h:close() end
    if not kdb.MOVED[f] or h then kept[#kept + 1] = f
    elseif f == "DataMaps.lua" or f == "DataChains.lua" then kept[#kept + 1] = { moved = f } end
  end
  files = kept
  for _, f in ipairs(files) do
    -- a list that loads the old DataMaps.lua / DataChains.lua without DB.lua (map_mock's light load): the one thing
    -- those files did, setting NS.DataMaps / NS.DataChains, now done from the data addon (DB.lua does it in game)
    if type(f) == "table" then
      local K = G.KoboldDB
      G.KoboldsCandleNS = G.KoboldsCandleNS or {}
      local NS = G.KoboldsCandleNS
      if f.moved == "DataMaps.lua" and type(K) == "table" and K.revealTable() then
        NS.DataMaps, NS.DataMapsMeta = K.revealTable(), K.revealMeta
      elseif f.moved == "DataChains.lua" and type(K) == "table" and K.part("Quests") then
        NS.DataChains = K.part("Quests").chains()
      end
      f = nil
    end
    local chunk, err
    if f then chunk, err = loadfile(dir .. f) else chunk = function() end end
    if not chunk then error("cannot load " .. f .. ": " .. tostring(err)) end
    client.addonTable = client.addonTable or {}
    chunk("KoboldsCandle", client.addonTable)
  end
  client.fire("ADDON_LOADED", addonName or "KoboldsCandle")
end

-- Loads `files` in their order, but calls take(NS) just before `target` loads: how a test checks the case where a
-- contract another file makes is absent (a partial install) while every file still loads in .toc order.
--   client.loadAround(dir, files, "LevelView.lua", function(NS) ... end)
function client.loadAround(dir, files, target, take)
  local first, mine, rest = {}, {}, {}
  for _, f in ipairs(files) do
    if f == target then mine[1] = f elseif #mine == 0 then first[#first + 1] = f else rest[#rest + 1] = f end
  end
  assert(#mine == 1, "client.loadAround: " .. tostring(target) .. " is not in the list")
  client.load(dir, first)
  if type(take) == "function" then take(G.KoboldsCandleNS) end
  client.load(dir, mine)
  if #rest > 0 then client.load(dir, rest) end
end

-- the shell's view host taken away (Window.lua's NS.Window.registerView and the call of NS.Window.view); the record
-- of what the window drew (NS.Window.view's fields) stays readable, since Window.lua writes into it
function client.noViewHost(NS)
  local Win = type(NS) == "table" and NS.Window
  if type(Win) ~= "table" then return end
  local mt = getmetatable(Win.view)
  Win.view = setmetatable({}, { __index = type(mt) == "table" and mt.__index or nil })
  Win.registerView, Win.addView = nil, nil
end

-- NS[name] replaced by a view of it that answers nil for `keys` (until a test writes one of them): the files loaded
-- afterwards see those calls absent, while the owner file's own local table, and so its own code, keep them.
-- Every other read and write passes through to the real table. -> the proxy
function client.hide(NS, name, keys)
  local real = type(NS) == "table" and NS[name]
  if type(real) ~= "table" then return nil end
  local hidden = {}
  for _, k in ipairs(keys) do hidden[k] = true end
  local proxy = setmetatable({}, {
    __index = function(_, k) if hidden[k] then return nil end return real[k] end,
    __newindex = function(t, k, v) if hidden[k] then rawset(t, k, v) else real[k] = v end end,
  })
  NS[name] = proxy
  return proxy
end

function client.login()
  client.fire("PLAYER_LOGIN")
  client.fire("PLAYER_ENTERING_WORLD", true, false)
end

-- Like /reload: the namespace goes, the saved table stays (as the game writes and reads it back).
function client.reload()
  local db = G.KoboldsCandleDB
  local S = client.state
  client.install(S)
  G.KoboldsCandleDB = db
end

function client.slash(text)
  local fn = G.SlashCmdList and G.SlashCmdList.KOBOLDSCANDLE
  if type(fn) ~= "function" then error("/candle is not registered") end
  fn(text or "")
end

-- Every chat line containing text (plain find).
function client.said(text)
  for _, line in ipairs(client.chat) do if line:find(text, 1, true) then return line end end
end

-- A tiny assert kit shared by the mocks: t.ok(cond, name), t.eq(a, b, name), t.done(label) exits non-zero on failure.
function client.checker()
  local t = { n = 0, fails = 0 }
  function t.ok(cond, name)
    t.n = t.n + 1
    if not cond then t.fails = t.fails + 1 io.write("FAIL: " .. tostring(name) .. "\n") end
    return cond
  end
  function t.eq(a, b, name)
    return t.ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")")
  end
  function t.done(label)
    io.write(string.format("%s: %d checks, %d failed\n", label, t.n, t.fails))
    os.exit(t.fails == 0 and 0 or 1)
  end
  return t
end

-- A GUID in the modern format: "Creature-0-1-0-1-3143-0000000001", "GameObject-0-1-0-1-123-...", "Item-1-0-...".
function client.guid(kind, id)
  if kind == "Item" then return "Item-1-0-" .. string.format("%016X", id or 1) end
  if kind == "Player" then return "Player-1-" .. string.format("%08X", id or 1) end
  return kind .. "-0-1-0-1-" .. tostring(id) .. "-0000000001"
end

client.defaultState = defaultState
return client
