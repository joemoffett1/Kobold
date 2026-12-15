-- Game.lua against the stand-in client: env (PLAN.md 3.3), saved characters (3.6), and every optional call
-- removed in turn giving "not known" instead of an error.
--   luajit tests/lua/game_mock.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = arg[1] or (here .. "../../KoboldsCandle")
local t = client.checker()

-- A stand-in for DB.lua's two set functions (the data session defines the real sets).
local function dbStub()
  return {
    raceSet = function(id) return id and (100 + id) or nil end,
    classSet = function(id) return id and (200 + id) or nil end,
  }
end

local function boot(opts)
  opts = opts or {}
  client.install(opts.state)
  for _, w in ipairs(opts.without or {}) do client.without(w) end
  KoboldsCandleDB = opts.db
  if not opts.noDB then KoboldsCandleNS = { DB = dbStub() } end
  client.load(dir, { "Core.lua", "Game.lua" })
  client.login()
  return KoboldsCandleNS
end
local KEY = "Testtroll-Stand In"
local function errorsSaid()
  for _, l in ipairs(client.chat) do
    if l:find("an error while", 1, true) or l:find("failed", 1, true) or l:find("could not start", 1, true) then return l end
  end
  return nil
end

-- the full client
local NS = boot()
local env = NS.env()
t.eq(env.side, "H", "side")
t.eq(env.race, 108, "race through DB.raceSet")
t.eq(env.class, 203, "class through DB.classSet")
t.eq(env.raceId, 8, "raw race id")
t.ok(env.raceIndex == 108 and env.classIndex == 203, "raceIndex / classIndex for Rules")
t.eq(env.map, 1411, "map where the character stands")
t.eq(env.level, 12, "level")
t.eq(env.key, KEY, "key")
t.ok(env.mine == true, "mine")
t.ok(env.done[788] == true and env.done[999] == nil, "done from the completed list")
t.eq(env.doneSrc, "game", "doneSrc")
t.eq(env.log[840], "active", "log active")
t.eq(env.log[784], "ready", "log ready")
t.eq(env.log[842], "failed", "log failed")
local logN = 0
for _ in pairs(env.log) do logN = logN + 1 end
t.eq(logN, 3, "headers skipped")
t.ok(env.logKnown == true, "logKnown")
do -- env.logOrder (review GM13 d): the held ids in the log's own order, from the same walk
  local want = {}
  for _, e in ipairs(client.state.log or {}) do if e.id then want[#want + 1] = tostring(e.id) end end
  local got = {}
  for i, id in ipairs(env.logOrder or {}) do got[i] = tostring(id) end
  t.eq(table.concat(got, ","), table.concat(want, ","), "env.logOrder: the log's order")
end
t.eq(env.isTrivial(788), true, "isTrivial yes")
t.eq(env.isTrivial(840), false, "isTrivial no")
t.eq(env.trivial, 5, "trivial range")
local m = env.mapInfo(1411)
t.ok(m and m.name == "Durotar" and m.parent == 1414 and m.type == 3, "mapInfo")
t.ok(env.mapInfo(99999) == nil, "mapInfo unknown map")
t.ok(env.mapInfo("x") == nil, "mapInfo bad id")
t.ok(env.skill == nil, "skill not known (U6)")
t.ok(type(env.rep) == "table", "rep readable")
t.eq(env.rep[76], 3100, "rep value")
t.ok(env.rep[9999] == nil, "rep of a faction the client gives nothing for")
t.ok(env.spell(123) == nil, "spell not known")
client.state.spells[123] = true
t.eq(env.spell(123), true, "spell known")
t.ok(env.spec(1) == nil, "spec not known")
t.eq(env.soon, 3, "soon default")
t.ok(NS.env() == env, "env cached while nothing changes")
NS.settings().soon = 5
NS.Game.changed()
t.eq(NS.env().soon, 5, "soon from settings after Game.changed")
t.ok(NS.env(KEY) == NS.env(), "env(own key) is the current env")

-- saved at login
local c = KoboldsCandleDB.chars[KEY]
t.ok(type(c) == "table", "character saved at login")
t.ok(c and c.done:sub(1, 8) == "788,789," and c.doneN == 24, "done saved as a sorted string")
t.ok(c and c.side == "H" and c.race == 8 and c.class == 3 and c.level == 12, "side, race, class, level saved")
t.ok(c and type(c.at) == "number" and type(c.mark) == "table" and type(c.taxi) == "table", "at, mark, taxi")

-- versions
local v1 = NS.envVersion()
t.eq(NS.envVersion(), v1, "version stable")
client.fire("QUEST_LOG_UPDATE")
t.eq(NS.envVersion(), v1, "a log update with no change keeps the version")
client.state.log[2].complete = true
client.fire("QUEST_LOG_UPDATE")
local v2 = NS.envVersion()
t.ok(v2 > v1, "a log change bumps the version")
t.eq(NS.env().log[840], "ready", "log re-read")
-- turn in before the game's list has it
table.remove(client.state.log, 2)
client.fire("QUEST_TURNED_IN", 840, 420, 0)
t.ok(NS.envVersion() > v2, "turn in bumps")
t.ok(NS.env().done[840] == true and NS.env().log[840] == nil, "turned-in quest done at once, gone from the log")
t.ok(c.done:find("840", 1, true) and c.doneN == 25, "saved on turn in")
client.state.completed[#client.state.completed + 1] = 840
client.fire("QUEST_LOG_UPDATE")
NS.Game.invalidate("done")
t.ok(NS.env().done[840] == true, "still done once the game lists it")
NS.Game.saveChar()
t.eq(c.doneN, 25, "no double count")
-- level up before UnitLevel catches up
client.fire("PLAYER_LEVEL_UP", 13)
t.eq(NS.env().level, 13, "level from PLAYER_LEVEL_UP")
t.eq(c.level, 13, "level saved")
client.state.player.level = 13
NS.Game.invalidate("unit")
t.eq(NS.env().level, 13, "level once UnitLevel agrees")
-- marks
local v3 = NS.envVersion()
t.ok(NS.Game.setMark(788, "ignore"), "setMark")
t.ok(NS.envVersion() > v3, "a mark bumps")
t.eq(NS.env().mark[788], "ignore", "mark in env")
t.eq(c.mark[788], "ignore", "mark saved")
NS.Game.setMark(788, nil)
t.ok(NS.env().mark[788] == nil, "mark cleared")
NS.Game.setMark(5, "bogus")
t.ok(NS.env().mark[5] == nil, "a bad mark value clears")
-- reputation re-read after UPDATE_FACTION
local before = NS.env()
t.eq(before.rep[76], 3100, "rep read")
client.state.factions[76].value = 4000
client.fire("UPDATE_FACTION")
t.ok(NS.env() ~= before, "UPDATE_FACTION makes a new env")
t.eq(NS.env().rep[76], 4000, "rep re-read after UPDATE_FACTION")

-- a saved character (an alt)
KoboldsCandleDB.chars["Alt-Stand In"] = { side = "A", race = 1, class = 1, level = 30, done = "2,16,16", mark = { [5] = "done" } }
local alt = NS.env("Alt-Stand In")
t.ok(alt and alt.side == "A" and alt.race == 101 and alt.class == 201 and alt.level == 30, "alt facts")
t.ok(alt and alt.done[16] == true and alt.done[788] == nil, "alt done")
t.ok(alt and next(alt.log) == nil and alt.logKnown == false, "alt log empty")
t.ok(alt and alt.skill == nil and alt.rep == nil and alt.trivial == nil, "alt skills, rep, grey range not known")
t.ok(alt and alt.spell(1) == nil and alt.spec(1) == nil and alt.isTrivial(788) == nil, "alt calls not known")
t.ok(alt and alt.mapInfo(1411).name == "Durotar", "alt mapInfo")
t.ok(alt and alt.mark[5] == "done" and alt.mine == false and alt.name == "Alt", "alt marks, name")
t.ok(NS.env("Alt-Stand In") == alt, "alt env cached")
NS.Game.setMark(6, "ignore", "Alt-Stand In")
t.ok(NS.env("Alt-Stand In") ~= alt and NS.env("Alt-Stand In").mark[6] == "ignore", "alt mark makes a new alt env")
t.ok(NS.env("Nobody-Here") == nil, "unknown character: nil")
local list = NS.charList()
t.ok(#list == 2 and list[1].key == KEY and list[2].key == "Alt-Stand In", "charList: me first, then the alt")
t.eq(list[1].text, "Testtroll - Stand In (level 13, Horde)", "charList text")
t.eq(list[2].text, "Alt - Stand In (level 30, Alliance)", "alt text")
-- moving to another zone
client.state.map = 1454
client.fire("ZONE_CHANGED_NEW_AREA")
t.eq(NS.env().map, 1454, "map follows a zone change")
KoboldsCandleDB.chars["Bad-Stand In"] = { side = "Q", level = "x", done = 5 }
local bad = NS.env("Bad-Stand In")
t.ok(bad and bad.side == nil and bad.level == nil and next(bad.done) == nil, "corrupt saved character reads as not known")
t.ok(not errorsSaid(), "no errors on the full client: " .. tostring(errorsSaid()))

-- an empty completed list at login never replaces a saved one
local st = client.defaultState()
st.completed = {}
NS = boot({ state = st, db = { chars = { [KEY] = { done = "1,2,3", doneN = 3 } } } })
t.eq(KoboldsCandleDB.chars[KEY].done, "1,2,3", "saved done kept when the game's list is empty at login")
st.completed = { 1, 2, 3, 4 }
client.tick(4)   -- the second read 3 s after entering the world
t.eq(KoboldsCandleDB.chars[KEY].doneN, 4, "saved again once the list arrives")

-- without DB.lua: race and class sets not known
NS = boot({ noDB = true })
t.ok(NS.env().race == nil and NS.env().class == nil and NS.env().raceId == 8, "no NS.DB: sets nil, ids kept")

-- every optional call removed in turn: no error, the documented "not known" result
local CASES = {
  { "C_QuestLog.GetTrivialRange", function(e) return e.trivial == nil end },
  { "C_QuestLog.IsQuestTrivial", function(e) return e.isTrivial(788) == nil end },
  { "C_QuestLog.GetAllCompletedQuestIDs", function(e) return e.doneSrc == "flag" and e.done[788] == true and e.done[999] == nil end },
  { "C_QuestLog.IsQuestFlaggedCompleted", function(e) return e.doneSrc == "game" and e.done[788] == true end },
  { "C_QuestLog.GetNumQuestLogEntries", function(e) return e.log == nil and e.logKnown == false end },
  { "C_QuestLog.GetInfo", function(e) return e.log[840] == "active" and e.log[842] == "failed" end },
  { "C_QuestLog.GetQuestIDForLogIndex", function(e) return e.log[840] == "active" end },
  { "C_QuestLog.IsFailed", function(e) return e.log[842] == "active" end },
  { "C_QuestLog.IsComplete", function(e) return e.log[784] == "ready" end },
  { "C_QuestLog.ReadyForTurnIn", function(e) return e.log[784] == "ready" end },
  { "C_QuestLog", function(e) return e.done == nil and e.doneSrc == "none" and e.log == nil end },
  { "C_Map.GetMapInfo", function(e) return e.mapInfo(1411) == nil end },
  { "C_Map.GetBestMapForUnit", function(e) return e.map == nil end },
  { "C_Map", function(e) return e.mapInfo(1411) == nil and e.map == nil end },
  { "C_Reputation.GetFactionDataByID", function(e) return e.rep and e.rep[76] == 3100 end },
  { "C_Reputation", function(e) return e.rep and e.rep[76] == 3100 end },
  { "GetFactionInfoByID", function(e) return e.rep and e.rep[76] == 3100 end },
  { "UnitFactionGroup", function(e) return e.side == nil end },
  { "UnitRace", function(e) return e.race == nil and e.raceId == nil end },
  { "UnitClass", function(e) return e.class == nil and e.classId == nil end },
  { "UnitLevel", function(e) return e.level == nil end },
  { "UnitName", function(e) return e.key == nil end },
  { "GetRealmName", function(e) return e.key == nil end },
  { "IsPlayerSpell", function(e) return e.spell(1) == nil end },
  { "IsSpellKnown", function(e) return e.spell(1) == nil end },
  { "C_Timer", function(e) return e.level == 12 end },
  { "time", function(e) return e.level == 12 end },
  { "CreateFrame", function(e) return e.level == 12 end },
}
for _, case in ipairs(CASES) do
  local path, expect = case[1], case[2]
  local ok, err = pcall(function()
    NS = boot({ without = { path } })
    local e = NS.env()
    NS.envVersion()
    client.fire("QUEST_LOG_UPDATE")
    client.fire("QUEST_TURNED_IN", 840, 420, 0)
    client.fire("PLAYER_LEVEL_UP", 13)
    client.fire("UPDATE_FACTION")
    client.tick(4)
    NS.Game.saveChar()
    NS.Game.setMark(1, "done")
    NS.env("Alt-Nowhere")
    t.ok(expect(e), "without " .. path .. ": not known as documented")
  end)
  t.ok(ok, "without " .. path .. ": no error (" .. tostring(err) .. ")")
  t.ok(not errorsSaid(), "without " .. path .. ": nothing reported (" .. tostring(errorsSaid()) .. ")")
end
-- both reputation calls gone: rep not known
NS = boot({ without = { "C_Reputation", "GetFactionInfoByID" } })
t.ok(NS.env().rep == nil, "no reputation call: rep nil")
-- both completed-quest calls gone, a saved list exists: the saved one is used
NS = boot({ without = { "C_QuestLog.GetAllCompletedQuestIDs", "C_QuestLog.IsQuestFlaggedCompleted" },
  db = { chars = { [KEY] = { done = "7,8" } } } })
t.ok(NS.env().doneSrc == "saved" and NS.env().done[8] == true, "no completed calls: saved list")
NS = boot({ without = { "C_QuestLog.GetAllCompletedQuestIDs", "C_QuestLog.IsQuestFlaggedCompleted" } })
t.ok(NS.env().doneSrc == "none" and NS.env().done == nil, "no completed calls, nothing saved: done not known")

-- ---- the review's fixes in the game adapter (L1, 2026-11-19)
-- R9: where the character stands changes no list
NS = boot()
local e0, b0 = NS.env(), NS.Game.bumps
client.state.map = 1413
client.fire("ZONE_CHANGED_NEW_AREA")
local e1 = NS.env()
t.ok(e1 == e0 and e1.map == 1413 and NS.Game.bumps == b0, "R9: a map change puts the map on the same env, no new version")
client.state.player.level = 13
NS.Game.invalidate("unit")
t.ok(NS.env() ~= e0, "R9: a level change still makes a new env")
-- R9: UPDATE_FACTION: a new env only when an answer a requirement uses changed, at most once per 2 s
NS = boot()
local env = NS.env()
t.eq(env.rep[76], 3100, "R9: rep read")
env.repNote(76, 3000)                         -- a requirement compares Orgrimmar against 3000
local v0 = NS.envVersion()
client.state.factions[76].value = 3200
client.fire("UPDATE_FACTION")
t.ok(NS.envVersion() == v0 and NS.env() == env and env.rep[76] == 3200,
  "R9: a gain that changes no requirement's answer: same env, the value taken in place")
client.state.factions[76].value = 2900
client.fire("UPDATE_FACTION")                 -- within 2 s of the last check: waits
t.ok(NS.envVersion() == v0, "R9: a second change within 2 s waits")
client.tick(3)
t.ok(NS.envVersion() > v0 and NS.env().rep[76] == 2900, "R9: after the wait, crossing 3000 makes a new env")
-- R9: a skill re-read that changes nothing makes no new env
local v1 = NS.envVersion()
client.fire("SKILL_LINES_CHANGED")
t.eq(NS.envVersion(), v1, "R9: SKILL_LINES_CHANGED with nothing changed: same version")

-- R2: a repeatable turned in this session is not "done"; a once-only one is
NS = boot()
client.state.quests[840].repeatable = true
table.remove(client.state.log, 2)
client.fire("QUEST_TURNED_IN", 840, 420, 0)
t.ok(NS.env().done[840] == nil, "R2: a repeatable turned in is not made done by Candle")
client.state.completed[#client.state.completed + 1] = 840
NS.Game.invalidate("done")
t.ok(NS.env().done[840] == true, "R2: when the game's own list holds it, the game is believed")

-- R3: a quest under a folded header is kept while the game says it is held
NS = boot()
t.ok(NS.env().log[842] == "failed" and NS.env().logInfo[842].header == "The Barrens"
  and NS.env().logInfo[842].name == "Crossroads Conscription" and NS.env().logInfo[842].level == 12,
  "R3: logInfo: the game's name, level and header")
local folded = table.remove(client.state.log, 5)          -- 842 no longer walked (its header folded)
local realOn, realNum = C_QuestLog.IsOnQuest, C_QuestLog.GetNumQuestLogEntries
C_QuestLog.IsOnQuest = function(id) if id == 842 then return true end return realOn(id) end
C_QuestLog.GetNumQuestLogEntries = function() local a, b = realNum() return a, b + 1 end
C_QuestLog.IsFailed = function(id) return id == 842 end
client.fire("QUEST_LOG_UPDATE")
local e3 = NS.env()
t.ok(e3.log[842] == "failed" and e3.logInfo[842].header == "The Barrens" and e3.logPartial == nil,
  "R3: kept (the game still says it is held), with what was seen of it; nothing missing")
C_QuestLog.IsOnQuest = function(id) return realOn(id) end
client.fire("QUEST_LOG_UPDATE")
t.ok(NS.env().log[842] == nil and NS.env().logPartial == true, "R3: no longer held: dropped; the game counts one more: logPartial")
t.ok(NS.Game.probes.logKeep == "C_QuestLog.IsOnQuest", "R3: the call that answered is recorded")
C_QuestLog.IsOnQuest = nil
client.fire("QUEST_LOG_UPDATE")
local e4 = NS.env()
t.ok(NS.Game.probes.logKeep == "none" and e4.log[842] == nil, "R3: without IsOnQuest a missing id is dropped, recorded as none")

-- R6: an empty completed list at login is not "nothing done" while a saved list exists
local st6 = client.defaultState()
st6.completed = {}
NS = boot({ state = st6, db = { chars = { [KEY] = { done = "1,2,3", doneN = 3 } } } })
t.ok(NS.env().doneSrc == "saved" and NS.env().done[2] == true, "R6: empty at login: the saved list stands in")
client.tick(4)
t.ok(NS.env().doneSrc == "saved", "R6: still empty at 3 s: still the saved list")
st6.completed = { 1, 2, 3, 4, 5 }
client.tick(7)
t.ok(NS.env().doneSrc == "game" and NS.env().done[5] == true, "R6: read again at 10 s: the game's list")
local st7 = client.defaultState()
st7.completed = {}
NS = boot({ state = st7, db = { chars = { [KEY] = { done = "1,2,3", doneN = 3 } } } })
client.tick(31)
t.ok(NS.env().doneSrc == "game" and next(NS.env().done) == nil, "R6: after the 30 s read an empty list is believed")
t.eq(KoboldsCandleDB.chars[KEY].done, "1,2,3", "R6: and the saved list is still not overwritten by it")

-- R5: profession skill, each source in turn
NS = boot()
t.ok(NS.env().skill == nil and NS.Game.probes.skill == "none", "R5: no skill call: skill not known, recorded none")
client.install()
C_TradeSkillUI = { GetProfessionInfoBySkillLineID = function(line)
  if line == 164 then return { skillLevel = 120 } end
  return { skillLevel = 0 }
end }
KoboldsCandleDB = nil
KoboldsCandleNS = { DB = dbStub() }
client.load(dir, { "Core.lua", "Game.lua" })
client.login()
NS = KoboldsCandleNS
t.ok(NS.env().skill[164] == 120 and NS.env().skill[165] == nil and NS.env().skillAll == true
  and NS.Game.probes.skill:find("^C_TradeSkillUI"), "R5: the trade-skill call: every line answered, skillAll")
C_TradeSkillUI = nil
client.install()
GetProfessions = function() return 1, nil, nil, 2 end
GetProfessionInfo = function(i)
  if i == 1 then return "Leatherworking", 0, 75, 150, 0, 0, 165 end
  if i == 2 then return "Fishing", 0, 30, 75, 0, 0, 356 end
end
KoboldsCandleDB = nil
KoboldsCandleNS = { DB = dbStub() }
client.load(dir, { "Core.lua", "Game.lua" })
client.login()
NS = KoboldsCandleNS
t.ok(NS.env().skill[165] == 75 and NS.env().skill[356] == 30 and NS.env().skillAll == true
  and NS.Game.probes.skill == "GetProfessions", "R5: GetProfessions + GetProfessionInfo")
GetProfessions, GetProfessionInfo = nil, nil
client.install()
local lines = { { "Professions", true, true }, { "Blacksmithing", false, nil, 140 }, { "Secondary Skills", true, false } }
GetNumSkillLines = function() return #lines end
GetSkillLineInfo = function(i) local l = lines[i] return l[1], l[2], l[3], l[4] end
GetLocale = function() return "enUS" end
KoboldsCandleDB = nil
local stub = dbStub()
stub.skillName = function(id) if id == 164 then return "Blacksmithing" end if id == 185 then return "Cooking" end end
KoboldsCandleNS = { DB = stub }
client.load(dir, { "Core.lua", "Game.lua" })
client.login()
NS = KoboldsCandleNS
t.ok(NS.env().skill[164] == 140 and NS.env().skillAll == false and NS.Game.probes.skill:find("folded", 1, true),
  "R5: the classic skill list, a header folded: skillAll false (a skill not listed is not known)")
GetLocale = function() return "deDE" end
lines = { { "Berufe", true, true }, { "Schmiedekunst", false, nil, 140 } }
NS.Game.invalidate("skill")
t.ok(NS.env().skill == nil, "R5: a client in another language: not matched, not known")
GetNumSkillLines, GetSkillLineInfo, GetLocale = nil, nil, nil
client.install()

-- LG9: a classic skill list whose header answers nil for "expanded" counts as folded (skillAll false)
local function bootSkill(setup)
  client.install()
  C_TradeSkillUI, GetProfessions, GetProfessionInfo, GetNumSkillLines, GetSkillLineInfo, GetLocale = nil, nil, nil, nil, nil, nil
  setup()
  KoboldsCandleDB = nil
  local st = dbStub()
  st.skillName = function(id) if id == 164 then return "Blacksmithing" end end
  KoboldsCandleNS = { DB = st }
  client.load(dir, { "Core.lua", "Game.lua" })
  client.login()
  return KoboldsCandleNS
end
NS = bootSkill(function()
  GetNumSkillLines = function() return 2 end
  GetSkillLineInfo = function(i) if i == 1 then return "Professions", true, nil end return "Blacksmithing", false, nil, 140 end
  GetLocale = function() return "enUS" end
end)
t.ok(NS.env().skill[164] == 140 and NS.env().skillAll == false, "LG9: a header answering nil for expanded counts as folded")
t.ok(NS.Game.probes.skillInfoByID == "missing", "LG9: whether C_SkillInfo.GetSkillLineInfoByID exists is recorded")
GetNumSkillLines, GetSkillLineInfo, GetLocale = nil, nil, nil
-- LG8: the trade-skill call answering 0 for every line is not believed alone
local function zeroTrade() C_TradeSkillUI = { GetProfessionInfoBySkillLineID = function() return { skillLevel = 0 } end } end
NS = bootSkill(function()
  zeroTrade()
  GetProfessions = function() return 1 end
  GetProfessionInfo = function(i) if i == 1 then return "Blacksmithing", 0, 150, 225, 0, 0, 164 end end
end)
t.ok(NS.env().skill and NS.env().skill[164] == 150, "LG8: every line 0 from the trade call: GetProfessions corrects it (150)")
NS = bootSkill(function() zeroTrade() end)
t.ok(NS.env().skill == nil and NS.Game.probes.skill:find("0 for every line", 1, true),
  "LG8: every line 0 and no other source: skill not known (" .. tostring(NS.Game.probes.skill) .. ")")
NS = bootSkill(function()
  zeroTrade()
  GetProfessions = function() return nil end
  GetProfessionInfo = function() return nil end
end)
t.ok(NS.env().skill and next(NS.env().skill) == nil and NS.env().skillAll == true, "LG8: two sources agree on no profession: none")
C_TradeSkillUI, GetProfessions, GetProfessionInfo = nil, nil, nil
client.install()

-- LG10: without C_Timer the login grace ends at once: an empty completed list is believed, not the saved one for ever
local st10 = client.defaultState()
st10.completed = {}
NS = boot({ state = st10, db = { chars = { [KEY] = { done = "1,2,3", doneN = 3 } } }, without = { "C_Timer" } })
client.tick(40)
t.ok(NS.env().doneSrc == "game" and NS.env().done[2] == nil, "LG10: no C_Timer: the grace ends, the game's (empty) list is used")
t.eq(KoboldsCandleDB.chars[KEY].done, "1,2,3", "LG10: the saved list is still not overwritten by an empty one")

-- flight points the character knows (the collector calls this at the flight map)
NS = boot({ db = { chars = { [KEY] = { taxiBy = "state", taxi = { [5] = true, x = true, [6] = "yes" } } } } })
t.eq(NS.Game.noteTaxi({ 23, 23, "25", -1, 2.5, "x" }), 2, "noteTaxi: two new nodes, bad ids skipped")
local tx = KoboldsCandleDB.chars[KEY].taxi
t.ok(tx[23] == true and tx[25] == true and tx[5] == true, "noteTaxi: saved under chars[key].taxi, old ones kept")
t.ok(tx.x == nil and tx[6] == nil, "noteTaxi: corrupt entries dropped")
-- a set filled by the old rule (no taxiBy mark: it lists every node, P2-035) is not believed and is emptied by the
-- first read under the new rule
NS = boot({ db = { chars = { [KEY] = { taxi = { [26] = true, [27] = true, [23] = true } } } } })
t.ok(next(NS.env().taxi) == nil, "an unmarked saved set is not in env.taxi")
t.eq(NS.Game.noteTaxi({ 23 }), 1, "the first read under the new rule")
tx = KoboldsCandleDB.chars[KEY].taxi
t.ok(tx[23] == true and tx[26] == nil and tx[27] == nil and KoboldsCandleDB.chars[KEY].taxiBy == "state",
  "the old set is emptied, the mark is set, only what was read now is known")
t.ok(NS.env().taxi[23] == true and NS.env().taxi[26] == nil, "and env.taxi now carries it")
NS = boot({ db = { chars = { [KEY] = { taxiBy = "state", taxi = { [5] = true, [23] = true, [25] = true } } } } })
t.eq(NS.Game.noteTaxi({ 23 }), 0, "noteTaxi: a known node is not new")
t.eq(NS.Game.noteTaxi("x"), 0, "noteTaxi: not a list")
t.eq(NS.Game.noteTaxi({ 9 }, "Alt-Nowhere"), 1, "noteTaxi for another key")
-- "Getting there" (P2-035): the env carries the character's flight points as a set of its own, and where it stands
do
  NS = boot({ db = { chars = { [KEY] = { taxiBy = "state", taxi = { [5] = true, x = true, [6] = "yes" } },
    ["Alty-Stand In"] = { side = "H", race = 8, class = 1, level = 12, taxiBy = "state", taxi = { [40] = true } } } } })
  local S = client.state
  local e1 = NS.env()
  t.ok(type(e1.taxi) == "table" and e1.taxi[5] == true and e1.taxi.x == nil and e1.taxi[6] == nil,
    "env.taxi: the saved flight points, corrupt entries left out")
  t.ok(e1.taxi ~= KoboldsCandleDB.chars[KEY].taxi, "env.taxi is a copy, not the saved table")
  local before = NS.envVersion()
  t.eq(NS.Game.noteTaxi({ 23 }), 1, "a new flight point")
  t.ok(NS.envVersion() > before and NS.env().taxi[23] == true and NS.env().taxi[5] == true,
    "a new flight point makes a new env that carries it")
  before = NS.envVersion()
  NS.Game.noteTaxi({ 23 })
  t.eq(NS.envVersion(), before, "nothing new: the env stays")
  local alt = NS.env("Alty-Stand In")
  t.ok(alt and alt.taxi[40] == true and alt.taxi[23] == nil and alt.spot == nil,
    "another character's env: its own flight points, no position")
  -- where the character stands
  t.ok(type(NS.env().spot) == "function" and NS.env().spot == NS.Game.spot, "env.spot is Game.spot")
  S.map, S.pos = 1411, { 0.4567, 0.1234 }
  local m, x, y = NS.Game.spot()
  t.ok(m == 1411 and x == 45.67 and y == 12.34, "Game.spot: map and percent (" .. tostring(m) .. ", " .. tostring(x) .. ", " .. tostring(y) .. ")")
  S.pos = nil
  t.ok(NS.Game.spot() == nil, "no position from the client: nil")
  S.pos = { 0, 0 }
  t.ok(NS.Game.spot() == nil, "0, 0 is no position")
  S.map, S.pos = nil, { 0.5, 0.5 }
  t.ok(NS.Game.spot() == nil, "no map: nil")
  local keepMap = C_Map
  C_Map = nil
  t.ok(NS.Game.spot() == nil, "no C_Map: nil, no error")
  C_Map = { GetBestMapForUnit = function() error("boom") end, GetPlayerMapPosition = function() error("boom") end }
  t.ok(NS.Game.spot() == nil, "the calls raising: nil, no error")
  C_Map = keepMap
end

-- the QUEST item's env fields on the plain stand-in (no tracking, text or cap call: client.lua has none of them)
NS = boot()
local eq = NS.env()
t.ok(type(eq.tracked) == "table" and next(eq.tracked) == nil and eq.trackSrc == "own", "no call reads tracking: Candle's own (empty) set")
t.ok(eq.logCap == nil, "logCap: nil when the client does not say")
t.ok(eq.questText(840) == nil and eq.questTimer(840) == nil and eq.questMoney(840) == nil,
  "no text or timer call; GetRequiredMoney answers 0: nothing")
t.ok(NS.Game.probes.questMoney == "C_QuestLog.GetRequiredMoney", "the money call that answered is recorded")
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
NS.Game.changed()
t.eq(NS.env().logCap, 40, "logCap once the client answers")
local alt2 = NS.env("Alt-Nowhere")
t.ok(alt2 == nil, "no saved alt: nil")
KoboldsCandleDB.chars["Alt-Stand In"] = { side = "A", level = 3 }
t.ok(NS.env("Alt-Stand In").tracked == nil, "a saved character: tracked not known")
-- the log not known: tracked not known
NS = boot({ without = { "C_QuestLog.GetNumQuestLogEntries" } })
t.ok(NS.env().tracked == nil and NS.env().trackSrc == nil, "no log: tracked nil (readers behave as before)")
t.ok(KoboldsCandleDB.chars["-"] == nil, "no stray character entry written")

-- The name index warmed after login a slice at a time (review LG7): Model.warmNames(env.side, 300) once a frame
-- through NS.after, until whole; the first list afterwards does not pay for it.
do
  local Qs, reads = {}, 0
  for i = 1, 1000 do Qs[i] = { name = (i % 3 == 0) and "Same Name" or ("Quest " .. i) } end
  local function warmBoot(o)
    o = o or {}
    client.install()
    for _, w in ipairs(o.without or {}) do client.without(w) end
    KoboldsCandleDB = nil
    local db = dbStub()
    db.questIds = function() local out = {} for i = 1, #Qs do out[i] = i end return out end
    db.quest = function(id) reads = reads + 1 return Qs[id] end
    KoboldsCandleNS = { DB = db }
    client.load(dir, { "Core.lua", "Model.lua", "Game.lua" })
    if o.beforeLogin then o.beforeLogin(KoboldsCandleNS) end
    client.login()
    return KoboldsCandleNS
  end
  local W = warmBoot()
  t.ok(W.Game.warmState().started and W.Game.warmState().slices == 0, "warm: started at login, nothing built in the login frame itself")
  client.tick(0)
  local s = W.Game.warmState()
  t.ok(s.done == true and not s.failed and s.slices == 4, "warm: 1000 quests in 4 slices of " .. W.Game.WARM_SLICE .. " (" .. tostring(s.slices) .. ")")
  t.ok(W.Model.warmNames("H", 1) == true, "warm: the index is whole afterwards")
  reads = 0
  local fam = W.Model.sameName(3, W.env())
  t.ok(#fam == 333 and reads < 400, "warm: the first question afterwards does not build the index (" .. reads .. " reads)")
  client.tick(1)
  t.eq(W.Game.warmState().slices, 4, "warm: nothing more once whole")
  t.ok(errorsSaid() == nil, "warm: no error said")

  -- an error stops it for good
  local calls = 0
  W = warmBoot({ beforeLogin = function(N) N.Model.warmNames = function() calls = calls + 1 error("boom") end end })
  client.tick(0)
  client.tick(1)
  s = W.Game.warmState()
  t.ok(calls == 1 and type(s.failed) == "string" and s.failed:find("boom", 1, true) ~= nil and not s.done,
    "warm: an error stops it for good (" .. calls .. " call)")

  -- no timer: nothing is warmed and nothing fails loudly (the first question builds the index, as before)
  W = warmBoot({ without = { "C_Timer" } })
  s = W.Game.warmState()
  t.ok(s.failed == "no timer" and s.slices == 0 and errorsSaid() == nil, "warm: no timer: left to the first question")
  t.ok(#W.Model.sameName(3, W.env()) == 333, "warm: no timer: the index still answers")
end

t.done("game_mock")
