-- Collect.lua against the stand-in client (PLAN.md M3, game side): every event with a payload in Blizzard's
-- documented shape, each optional call and each event missing in turn, the saved shapes of PLAN.md 3.6 checked
-- field by field, the caps, a quest DB lacks, silence in chat, a reload, a corrupt saved table.
--   luajit tests/lua/collect_mock.lua KoboldsCandle
-- Optional: CANDLE_SAVED=<path to a real SavedVariables/KoboldsCandle.lua> also loads that file and runs the events
-- over it.
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = (arg[1] or (here .. "../../KoboldsCandle")):gsub("[/\\]$", "")
local t = client.checker()

local KEY = "Testtroll-Stand In"
local T0 = 1700000000
local FILES = { "Core.lua", "Game.lua", "Collect.lua" }

-- A stand-in for DB.lua: quests it knows; 77 starts from item 5555; "d100" is a dungeon key with map 1413.
local KNOWN = { [2] = true, [77] = true, [784] = true, [788] = true, [789] = true, [840] = true, [842] = true }
local function dbStub()
  return {
    quest = function(id)
      if not KNOWN[id] then return nil end
      return { id = id, starts = { npc = {}, object = {}, item = id == 77 and { 5555 } or {} } }
    end,
    zone = function(key) if key == "d100" then return { key = key, map = 1413 } end end,
    raceSet = function(id) return id end,
    classSet = function(id) return id end,
  }
end

local cards = {}
local function boot(opts)
  opts = opts or {}
  client.install(opts.state)
  client.now = opts.now or T0
  for _, w in ipairs(opts.without or {}) do client.without(w) end
  KoboldsCandleDB = opts.db
  if opts.noDB then
    KoboldsCandleNS = nil
  else
    KoboldsCandleNS = { DB = dbStub(), addSettingsCard = function(def) cards[def.key] = def end }
  end
  client.load(dir, opts.files or FILES)
  client.login()
  client.tick(5)
  client.now = opts.now or T0   -- back to the round time the checks below use
  return KoboldsCandleNS
end

local function problems()
  for _, l in ipairs(client.chat) do
    if l:find("an error while", 1, true) or l:find("failed", 1, true) or l:find("could not start", 1, true) then return l end
  end
  for _, e in ipairs(client.errors) do return tostring(e) end
  return nil
end
local function said(text) return client.said(text) ~= nil end
local function C() return KoboldsCandleDB.collect end
local function count(tbl) local n = 0 for _ in pairs(tbl or {}) do n = n + 1 end return n end

-- PLAN.md 3.6: the exact fields of a quest record, their types, and the string forms.
local SHAPE = { t = "string", lv = "number", tag = "number", tagName = "string", elite = "boolean", group = "number",
  type = "number", obj = "string", desc = "string", objs = "table", xp = "number", money = "number", items = "string",
  choices = "string", spells = "string", giver = "string", gmap = "number", gx = "number", gy = "number",
  gsub = "string", ender = "string", emap = "number", ex = "number", ey = "number", esub = "string",
  side = "string", build = "number", day = "number" }
local COLLECT_KEYS = { v = true, build = true, quests = true, unknown = true, npcs = true, offers = true,
  turnins = true, explored = true, edges = true, taxi = true, said = true, trails = true }
local function shapeOk(r, name)
  if not t.ok(type(r) == "table", name .. ": a record") then return end
  for k, v in pairs(r) do
    t.ok(SHAPE[k] ~= nil, name .. ": field " .. tostring(k) .. " is one of PLAN 3.6's")
    if SHAPE[k] then t.eq(type(v), SHAPE[k], name .. ": field " .. k .. " type") end
  end
  for _, k in ipairs({ "items", "choices" }) do
    if r[k] then t.ok(r[k] == "" or r[k]:match("^%d+:%d+$") or r[k]:match("^%d+:%d+[%d:,]*%d$"), name .. ": " .. k .. " is \"id:n,id:n\"") end
  end
  if r.spells then t.ok(r.spells == "" or r.spells:match("^[%d,]+$"), name .. ": spells is \"id,id\"") end
  for _, k in ipairs({ "giver", "ender" }) do
    if r[k] then t.ok(r[k]:match("^[noi]:%d+$") ~= nil, name .. ": " .. k .. " is \"n:id\" / \"o:id\" / \"i:id\"") end
  end
  if r.side then t.ok(r.side == "A" or r.side == "H", name .. ": side A or H") end
  if r.objs then
    for i, o in ipairs(r.objs) do
      t.ok(type(o[1]) == "string" and (o[2] == nil or type(o[2]) == "string") and (o[3] == nil or type(o[3]) == "number"),
        name .. ": objs[" .. i .. "] is { text, kind, n }")
    end
  end
end
local function allShapes()
  local c = C()
  for k in pairs(c) do t.ok(COLLECT_KEYS[k] == true, "collect key " .. tostring(k) .. " is one of PLAN 3.6's") end
  for _, name in ipairs({ "quests", "unknown" }) do
    for id, r in pairs(c[name]) do
      t.ok(type(id) == "number", name .. " key is a quest id")
      shapeOk(r, name .. "[" .. tostring(id) .. "]")
    end
  end
  for k, v in pairs(c.npcs) do
    t.ok(type(k) == "string" and k:match("^[no]:%d+$") ~= nil, "npcs key " .. tostring(k))
    t.ok(type(v) == "string" and v:match("^[^;]*;%d*;[%d.]*;[%d.]*;[^;]*$") ~= nil, "npcs value \"name;uiMapID;x;y;sub-zone\": " .. tostring(v))
  end
  for i, v in ipairs(c.turnins) do
    t.ok(v:match("^%d+;%d+;%d*;%d*;%d*;%d*$") ~= nil, "turnins[" .. i .. "] \"time;questId;playerLevel;xp;money;secondsSinceAccept\": " .. v)
  end
  for i, v in ipairs(c.offers) do
    t.ok(v:match("^%d+;[noi:%d]*;%d*;[%d,]*;[%d,]*$") ~= nil, "offers[" .. i .. "] \"time;giverKey;uiMapID;available;active\": " .. v)
  end
  for map, list in pairs(c.explored) do
    t.ok(type(map) == "number", "explored key is a uiMapID")
    local seen = {}
    for _, v in ipairs(list) do
      t.ok(v:match("^%d+;%d+;%d+;%d+;%d+[%d,]*$") ~= nil, "explored piece \"w;h;offsetX;offsetY;fileID,...\": " .. v)
      t.ok(not seen[v], "explored piece not duplicated: " .. v)
      seen[v] = true
    end
  end
  for k, v in pairs(c.taxi) do
    t.ok(type(k) == "number" and type(v) == "string" and v:match("^[^;]*;%d+;[%d.]*;[%d.]*$") ~= nil, "taxi[nodeID] = \"name;uiMapID;x;y\": " .. tostring(v))
  end
end

local GORNEK = client.guid("Creature", 3143)
local EITRIGG = client.guid("Creature", 3144)

local function detailWindow()
  local S = client.state
  S.npc = { guid = GORNEK, name = "Gornek" }
  S.window = { id = 788, title = "Cutting Teeth", text = "Kill the boars; mind the teeth, Gornek says.",
    objective = "Kill 10 Mottled Boars.", xp = 170, money = 35,
    rewards = { { id = 6948, n = 1, name = "Hearthstone" } }, choices = { { id = 2, n = 1 }, { id = 3, n = 2 } } }
  S.quests[788].spells = { 1234 }
end

-- every reading once, in a sensible order (used for "missing in turn")
local function playAll()
  local S = client.state
  detailWindow()
  client.fire("QUEST_DETAIL", 0)
  client.fire("QUEST_ACCEPTED", 788)
  client.tick(30)
  client.fire("QUEST_PROGRESS")
  client.fire("QUEST_COMPLETE")
  client.fire("QUEST_TURNED_IN", 788, 170, 35)
  S.window = nil
  S.npc = { guid = EITRIGG, name = "Eitrigg" }
  S.gossip.available = { { title = "Sharptalon's Claw", questLevel = 30, isTrivial = false, frequency = 0,
    repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 2 },
    { title = "A Quest Nobody Listed", questLevel = 14, isTrivial = false, frequency = 0, repeatable = false,
      isComplete = false, isLegendary = false, isIgnored = false, questID = 99001 } }
  S.gossip.active = { { title = "Conscript of the Horde", questLevel = 10, isTrivial = false, frequency = 0,
    repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 840 } }
  client.fire("GOSSIP_SHOW", nil)
  S.npc = { guid = client.guid("GameObject", 123), name = "Wanted Poster" }
  S.greeting = { available = { { id = 99002, title = "Wanted: Somebody" } }, active = { { id = 842, title = "Crossroads Conscription" } } }
  client.fire("QUEST_GREETING")
  S.taxiMap = 1414
  client.fire("TAXIMAP_OPENED", 1)
  S.map = 1413
  S.subZoneText = "The Crossroads"
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(3)
end

-------------------------------------------------------------------------------------------------------------------
-- 1. Load and login
-------------------------------------------------------------------------------------------------------------------
local NS = boot()
t.ok(type(NS.Collect) == "table", "NS.Collect is set")
t.ok(type(NS.Collect.unknownIn) == "function" and type(NS.Collect.onChange) == "function",
  "the contract's functions exist")
t.ok(NS.Collect.summary == nil and NS.Collect.dataCard == nil and NS.Collect.trailing == nil,
  "the summary, the Data card and the walk recorder are gone (M1-055)")
t.ok(C().edges == nil and C().trails == nil and C().survey == nil, "no edges, trails or survey made (M1-055)")
t.eq(C().v, 1, "collect.v")
t.eq(C().build, 70938, "collect.build is the client build as a number")
t.ok(not problems(), "login: nothing reported (" .. tostring(problems()) .. ")")
t.eq(C().explored[1411] and C().explored[1411][1], "256;256;512;0;270341,270342", "explored piece read at login")
t.eq(C().taxi[23], "Orgrimmar Durotar;1411;45;10", "flight point read on the zone map (zone reading kept)")
t.eq(C().taxi[25], "The Crossroads The Barrens;1414;52;53", "flight point read on the continent map")
t.ok(next(KoboldsCandleDB.chars[KEY].taxi) == nil, "known flight points not saved away from the flight master")
t.ok(cards.data == nil, "no Data card registered")
t.ok(count(C().quests) == 0 and #C().turnins == 0, "nothing else recorded at login")
t.ok(not said("collected:"), "no chat line per reading")

local kinds = {}
NS.Collect.onChange(function(questId, kind, key) kinds[#kinds + 1] = { questId, kind, key } end)

-------------------------------------------------------------------------------------------------------------------
-- 2. QUEST_DETAIL: the giver, the texts, the rewards
-------------------------------------------------------------------------------------------------------------------
detailWindow()
client.fire("QUEST_DETAIL", 0)
local q = C().quests[788]
t.ok(type(q) == "table", "QUEST_DETAIL writes quests[788]")
q = q or {}
t.eq(q.t, "Cutting Teeth", "title")
t.eq(q.desc, "Kill the boars; mind the teeth, Gornek says.", "description kept as free text in the table form")
t.eq(q.obj, "Kill 10 Mottled Boars.", "objective text")
t.eq(q.xp, 170, "reward XP")
t.eq(q.money, 35, "reward money")
t.eq(q.items, "6948:1", "reward items id:n")
t.eq(q.choices, "2:1,3:2", "choice items id:n,id:n")
t.eq(q.spells, "1234", "reward spells")
t.eq(q.giver, "n:3143", "giver from the npc GUID")
t.eq(q.gmap, 1411, "giver's map")
t.eq(q.gx, 45.2, "giver's x, 0 to 100")
t.eq(q.gy, 12.3, "giver's y, 0 to 100")
t.eq(q.gsub, "Razor Hill", "giver's sub-zone")
t.eq(q.lv, 2, "difficulty level")
t.eq(q.type, 0, "quest type")
t.ok(q.elite == nil, "no tag read for a quest not in the log: elite left unknown")
t.ok(type(q.objs) == "table" and q.objs[1][1] == "0/5 Cutting Teeth slain" and q.objs[1][2] == "monster" and q.objs[1][3] == 5,
  "objectives { text, kind, n }")
t.eq(q.side, "H", "side")
t.eq(q.build, 70938, "build")
t.eq(q.day, math.floor(T0 / 86400), "day")
t.eq(C().npcs["n:3143"], "Gornek;1411;45.2;12.3;Razor Hill", "npcs line")
t.eq(#C().offers, 1, "a direct quest window is an offer by its giver")
t.eq(C().offers[1], T0 .. ";n:3143;1411;788;", "offer line")
t.ok(kinds[1] ~= nil, "onChange listeners called")
local sawQuest, sawNpc = false, false
for _, k in ipairs(kinds) do
  if k[2] == "quest" and k[1] == 788 and k[3] == 788 then sawQuest = true end
  if k[2] == "npc" and k[1] == nil and k[3] == "n:3143" then sawNpc = true end
end
t.ok(sawQuest, "onChange: fn(788, \"quest\", 788) for a quest reading")
t.ok(sawNpc, "onChange: fn(nil, \"npc\", \"n:3143\") for a giver: no quest id")
shapeOk(q, "quests[788] after detail")

-------------------------------------------------------------------------------------------------------------------
-- 3. Accept, progress, reward window, turn in
-------------------------------------------------------------------------------------------------------------------
client.fire("QUEST_ACCEPTED", 788)
client.now = T0 + 95
client.state.npc = { guid = client.guid("Creature", 3145), name = "Zureetha Fargaze" }
client.state.window = { id = 788, title = "Cutting Teeth" }
client.fire("QUEST_PROGRESS")
t.eq(C().quests[788].ender, "n:3145", "progress window: ender")
t.eq(C().quests[788].emap, 1411, "ender's map")
t.eq(C().quests[788].giver, "n:3143", "the giver is kept")
t.eq(C().quests[788].items, "6948:1", "rewards not overwritten by the progress window")
detailWindow()
client.state.npc = { guid = client.guid("Creature", 3145), name = "Zureetha Fargaze" }
client.fire("QUEST_COMPLETE")
client.state.npc = nil
client.fire("QUEST_TURNED_IN", 788, 170, 35)
t.eq(C().turnins[1], (T0 + 95) .. ";788;12;170;35;95", "turn-in line with seconds since accept")
t.eq(C().quests[788].ender, "n:3145", "turn in: the ender from the reward window")
t.eq(C().npcs["n:3145"], "Zureetha Fargaze;1411;45.2;12.3;Razor Hill", "ender noted in npcs")

-- a turn in without an accept this session; the ender is whoever stands there
client.state.npc = { guid = client.guid("Creature", 3336), name = "Takrin Pathseeker" }
client.fire("QUEST_TURNED_IN", 840, 420, 0)
t.eq(C().turnins[2], (T0 + 95) .. ";840;12;420;0;", "no accept this session: empty seconds")
t.eq(C().quests[840].ender, "n:3336", "ender read at turn in")
t.eq(C().quests[840].xp, 420, "XP from the turn in when nothing else gave it")

-- QUEST_ACCEPTED in the older two-value form (questLogIndex, questID), on a quest in the log
client.fire("QUEST_ACCEPTED", 2, 784)
local q784 = C().quests[784]
t.ok(q784 ~= nil, "accept (index, id) form records the quest id")
t.eq(q784 and q784.elite, false, "in the log and no tag: elite = false")
t.eq(q784 and q784.group, 0, "group size from the log")
t.eq(q784 and q784.t, "Vanquish the Betrayers", "title from the log")
t.eq(q784 and q784.lv, 10, "level")
t.eq(q784 and q784.xp, 875, "XP from GetQuestLogRewardXP")
t.eq(q784 and q784.money, 450, "money from GetQuestLogRewardMoney")
t.eq(NS.Collect.acceptedId(5), 5, "accept (id) form")
t.eq(NS.Collect.acceptedId(3, 784), 784, "accept (index, id) form")
-- an elite quest in the log
client.state.log[#client.state.log + 1] = { id = 2, title = "Sharptalon's Claw", level = 30 }
client.state.quests[2].elite = true
client.state.quests[2].group = 3
client.fire("QUEST_ACCEPTED", 2)
t.eq(C().quests[2].elite, true, "elite tag")
t.eq(C().quests[2].tag, 1, "tag id")
t.eq(C().quests[2].tagName, "Elite", "tag name")
t.eq(C().quests[2].group, 3, "suggested group size")

-------------------------------------------------------------------------------------------------------------------
-- 4. Gossip and greeting windows: offers, unknown quests
-------------------------------------------------------------------------------------------------------------------
client.now = T0 + 200
client.state.window = nil
client.state.npc = { guid = EITRIGG, name = "Eitrigg" }
client.state.gossip.available = { { title = "Sharptalon's Claw", questLevel = 30, isTrivial = false, frequency = 0,
  repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 2 },
  { title = "A Quest Nobody Listed", questLevel = 14, isTrivial = false, frequency = 0, repeatable = false,
    isComplete = false, isLegendary = false, isIgnored = false, questID = 99001 } }
client.state.gossip.active = { { title = "Conscript of the Horde", questLevel = 10, isTrivial = false, frequency = 0,
  repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 840 } }
local offers0 = #C().offers
client.fire("GOSSIP_SHOW", nil)
t.eq(#C().offers, offers0 + 1, "gossip writes one offer")
t.eq(C().offers[#C().offers], (T0 + 200) .. ";n:3144;1411;2,99001;840", "gossip offer line")
t.eq(C().quests[2].giver, "n:3144", "a quest offered gets its giver")
local u = C().unknown[99001]
t.ok(u ~= nil and C().quests[99001] == nil, "a quest DB lacks goes to unknown, not quests")
t.eq(u and u.t, "A Quest Nobody Listed", "unknown: title")
t.eq(u and u.lv, 14, "unknown: level")
t.eq(u and u.giver, "n:3144", "unknown: giver")
t.eq(u and u.gx, 45.2, "unknown: giver's x")
t.eq(C().npcs["n:3144"], "Eitrigg;1411;45.2;12.3;Razor Hill", "gossip NPC noted")
client.fire("GOSSIP_SHOW", nil)
t.eq(#C().offers, offers0 + 1, "the same lists again within a minute: no new offer")
client.now = T0 + 300
client.fire("GOSSIP_SHOW", nil)
t.eq(#C().offers, offers0 + 2, "after a minute: a new offer")
-- the greeting window, on an object
client.state.npc = { guid = client.guid("GameObject", 123), name = "Wanted Poster" }
client.state.greeting = { available = { { id = 99002, title = "Wanted: Somebody" } }, active = { { id = 842, title = "Crossroads Conscription" } } }
client.fire("QUEST_GREETING")
t.eq(C().offers[#C().offers], (T0 + 300) .. ";o:123;1411;99002;842", "greeting offer line")
t.eq(C().unknown[99002] and C().unknown[99002].giver, "o:123", "greeting: unknown quest with its object giver")
t.eq(C().npcs["o:123"], "Wanted Poster;1411;45.2;12.3;Razor Hill", "objects in npcs under o: keys")
-- a detail window right after a gossip that offered the same quest: no second offer
client.state.npc = { guid = EITRIGG, name = "Eitrigg" }
client.fire("GOSSIP_SHOW", nil)
local n1 = #C().offers
client.state.window = { id = 2, title = "Sharptalon's Claw" }
client.fire("QUEST_DETAIL", 0)
t.eq(#C().offers, n1, "detail after gossip of the same quest: no extra offer")

-- unknownIn
local list = NS.Collect.unknownIn("m1411")
t.eq(#list, 2, "unknownIn(m1411): two quests")
t.ok(list[1] and list[1].id == 99001 and list[1].t == "A Quest Nobody Listed" and list[1].lv == 14
  and list[1].giver == "n:3144" and list[1].x == 45.2 and list[1].y == 12.3, "unknownIn row { id, t, lv, giver, x, y }")
t.eq(#NS.Collect.unknownIn("m1413"), 0, "unknownIn of another zone")
t.eq(#NS.Collect.unknownIn(1411), 2, "unknownIn by uiMapID")
t.eq(#NS.Collect.unknownIn("d100"), 0, "unknownIn of a key DB maps elsewhere")
t.eq(#NS.Collect.unknownIn(nil), 0, "unknownIn(nil)")
t.eq(#NS.Collect.unknownIn("s61"), 0, "unknownIn of a category")

-------------------------------------------------------------------------------------------------------------------
-- 5. Quests from items and from players
-------------------------------------------------------------------------------------------------------------------
client.state.npc = nil
client.state.window = { id = 77, title = "A Letter" }
client.fire("QUEST_DETAIL", 6789)
t.eq(C().quests[77].giver, "i:6789", "QUEST_DETAIL's start item")
t.ok(C().quests[77].gmap == nil, "an item has no place")
C().quests[77] = nil
local itemGUID = client.guid("Item", 42)
client.state.npc = { guid = itemGUID, name = "A Letter" }
client.state.itemGUIDs[itemGUID] = 6790
client.fire("QUEST_DETAIL", 0)
t.eq(C().quests[77].giver, "i:6790", "item GUID read with C_Item.GetItemIDByGUID")
C().quests[77] = nil
client.state.itemGUIDs[itemGUID] = nil
client.fire("QUEST_DETAIL", 0)
t.eq(C().quests[77].giver, "i:5555", "item GUID without an answer: DB's only starting item")
client.state.npc = { guid = client.guid("Player", 77), name = "Someone" }
client.state.window = { id = 789, title = "Sting of the Scorpid" }
client.fire("QUEST_DETAIL", 0)
t.ok(C().quests[789].giver == nil and C().quests[789].gmap == nil, "a quest shared by a player: no giver, no place")
t.ok(C().npcs["n:77"] == nil, "a player is not noted in npcs")

-------------------------------------------------------------------------------------------------------------------
-- 6. Maps: explored pieces, moves on foot, flight points at the flight master
-------------------------------------------------------------------------------------------------------------------
local S = client.state
S.explored[1411][2] = { textureWidth = 128, textureHeight = 256, offsetX = 0, offsetY = 300, isShownByMouseOver = false,
  fileDataIDs = { 270400 } }
client.fire("ZONE_CHANGED")
client.tick(3)
t.eq(#C().explored[1411], 2, "a new piece added")
t.eq(C().explored[1411][2], "128;256;0;300;270400", "piece string")
client.fire("ZONE_CHANGED")
client.tick(3)
t.eq(#C().explored[1411], 2, "no duplicate pieces")
-- zone moves are no longer counted (collect.edges, removed by M1-055)
S.map = 1413
client.fire("ZONE_CHANGED_NEW_AREA")
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
t.ok(C().edges == nil, "a zone move writes nothing (M1-055)")
S.maps[9999] = { name = "A Cave", mapType = 5, parent = 1454 }
t.eq(NS.Collect.zoneOf(9999), 1454, "zoneOf a micro map")
t.ok(NS.Collect.zoneOf(1414) == nil, "zoneOf a continent is nil")
S.taxiMap = 1414
client.fire("TAXIMAP_OPENED", 1)
t.ok(KoboldsCandleDB.chars[KEY].taxi[23] == true, "flight master: a known node saved for the character")
t.ok(KoboldsCandleDB.chars[KEY].taxi[25] == nil, "flight master: an undiscovered node not saved")
t.eq(KoboldsCandleDB.chars[KEY].taxiBy, "state", "the set is marked as read from the flight map's states")
do
  -- Forever says isUndiscovered = false for every node (PLAN.md 7, U5): that alone never makes a node known. Only
  -- the flight map's own state does (P2-035)
  local keep = S.taxi[1414]
  S.taxi[1414] = {
    { nodeID = 23, name = "Orgrimmar, Durotar", faction = 2, position = { x = 0.55, y = 0.42 }, isUndiscovered = false },
    { nodeID = 26, name = "Auberdine, Darkshore", faction = 1, position = { x = 0.40, y = 0.20 }, isUndiscovered = false },
  }
  local realAll = C_TaxiMap.GetAllTaxiNodes
  C_TaxiMap.GetAllTaxiNodes = function(id)
    local out = {}
    for i, n in ipairs(S.taxi[id] or {}) do
      out[i] = { nodeID = n.nodeID, name = n.name, position = n.position, state = n.nodeID == 26 and 2 or 1, slotIndex = i }
    end
    return out
  end
  client.fire("TAXIMAP_OPENED", 1)
  t.ok(KoboldsCandleDB.chars[KEY].taxi[26] == nil, "isUndiscovered = false with the state Unreachable: not known")
  t.ok(type(C().taxi[26]) == "string", "but its place is still recorded")
  C_TaxiMap.GetAllTaxiNodes = function() return {} end
  S.taxi[1414][2].nodeID = 28
  client.fire("TAXIMAP_OPENED", 1)
  t.ok(KoboldsCandleDB.chars[KEY].taxi[28] == nil, "a client whose flight map gives no states: nothing is saved as known")
  C_TaxiMap.GetAllTaxiNodes = realAll
  S.taxi[1414] = keep
  C().taxi[26], C().taxi[28] = nil, nil
end
t.eq(C().taxi[23], "Orgrimmar Durotar;1411;45;10", "a zone map reading is not replaced by the continent's")

allShapes()

-------------------------------------------------------------------------------------------------------------------
-- 7. Silent: no chat line per reading, no /candle collect (both removed by M1-055)
-------------------------------------------------------------------------------------------------------------------
KoboldsCandleDB.settings.collectChat = true      -- an old switch left in a saved file does nothing
client.chat = {}
client.state.npc = { guid = EITRIGG, name = "Eitrigg" }
client.state.window = { id = 99003, title = "Something New" }
client.fire("QUEST_DETAIL", 0)
t.ok(type(C().unknown[99003]) == "table", "the reading is recorded")
t.ok(not said("collected:"), "and nothing is said in chat")
KoboldsCandleDB.settings.collectChat = nil

-------------------------------------------------------------------------------------------------------------------
-- 8. Reload keeps the data; accept times are of the session only
-------------------------------------------------------------------------------------------------------------------
client.fire("QUEST_ACCEPTED", 840)
local before = { quests = count(C().quests), unknown = count(C().unknown), offers = #C().offers, turnins = #C().turnins,
  npcs = count(C().npcs), taxi = count(C().taxi), explored = #C().explored[1411] }
local db = KoboldsCandleDB
client.reload()
cards = {}
KoboldsCandleNS = { DB = dbStub(), addSettingsCard = function(d) cards[d.key] = d end }
client.load(dir, FILES)
client.login()
client.tick(5)
t.ok(KoboldsCandleDB == db, "the saved table survives the reload")
t.eq(count(C().quests), before.quests, "reload: quests kept")
t.eq(count(C().unknown), before.unknown, "reload: unknown kept")
t.eq(#C().offers, before.offers, "reload: offers kept")
t.eq(#C().turnins, before.turnins, "reload: turn-ins kept")
t.eq(count(C().npcs), before.npcs, "reload: npcs kept")
t.eq(count(C().taxi), before.taxi, "reload: taxi kept")
t.eq(#C().explored[1411], before.explored, "reload: explored kept, not duplicated")
client.fire("QUEST_TURNED_IN", 840, 420, 0)
t.ok(C().turnins[#C().turnins]:match(";840;12;420;0;$") ~= nil, "accept time not carried over a reload")
t.ok(not problems(), "after reload: nothing reported (" .. tostring(problems()) .. ")")
allShapes()

-------------------------------------------------------------------------------------------------------------------
-- 9. Caps
-------------------------------------------------------------------------------------------------------------------
local fill = { turnins = {}, offers = {} }
for i = 1, 2000 do fill.turnins[i] = (T0 + i) .. ";" .. i .. ";10;100;0;" end
for i = 1, 3000 do fill.offers[i] = (T0 + i) .. ";n:1;1411;" .. i .. ";" end
NS = boot({ db = { collect = { turnins = fill.turnins, offers = fill.offers } } })
client.fire("QUEST_TURNED_IN", 840, 420, 0)
t.eq(#C().turnins, 2000, "turn-ins capped at 2,000")
t.eq(C().turnins[1], (T0 + 2) .. ";2;10;100;0;", "the oldest turn-in dropped")
t.ok(C().turnins[2000]:match(";840;12;420;0;$") ~= nil, "the newest turn-in last")
client.state.npc = { guid = EITRIGG, name = "Eitrigg" }
client.state.gossip.available = { { questID = 2, title = "Sharptalon's Claw", questLevel = 30 } }
client.fire("GOSSIP_SHOW", nil)
t.eq(#C().offers, 3000, "offers capped at 3,000")
t.eq(C().offers[1], (T0 + 2) .. ";n:1;1411;2;", "the oldest offer dropped")
t.ok(C().offers[3000]:match(";n:3144;1411;2;$") ~= nil, "the newest offer last")
local over = {}
for i = 1, 2100 do over[i] = (T0 + i) .. ";" .. i .. ";10;100;0;" end
boot({ db = { collect = { turnins = over } } })
t.eq(#C().turnins, 2000, "an over-long saved list is cut to the newest 2,000 at load")
t.eq(C().turnins[1], (T0 + 101) .. ";101;10;100;0;", "the newest kept")

-------------------------------------------------------------------------------------------------------------------
-- 10. A corrupt saved table never breaks loading; a newer one is left alone
-------------------------------------------------------------------------------------------------------------------
for i, bad in ipairs({
  { collect = "broken" },
  { collect = { quests = 5, unknown = "x", npcs = { a = 5, ["n:1"] = "ok;1;2;3;" }, offers = { 1, "x", {} },
    turnins = "x", explored = { [1411] = "bad", foo = {}, [1413] = { "1;1;1;1;1", 7, "1;1;1;1;1" } }, edges = { x = "y", ["1>2"] = 3 },
    taxi = { [1] = {} }, survey = 3 } },
  { collect = { quests = { [788] = "str", ["840"] = {}, [784] = { t = 5, lv = "x", elite = "yes", objs = { "a", { 5 } }, xp = 10 } } } },
  { v = "x", chars = 5, collect = { v = 0 } },
}) do
  local okBoot, err = pcall(boot, { db = bad })
  t.ok(okBoot, "corrupt table " .. i .. " loads (" .. tostring(err) .. ")")
  t.ok(not problems(), "corrupt table " .. i .. ": nothing reported (" .. tostring(problems()) .. ")")
  if okBoot then
    local okPlay, perr = pcall(playAll)
    t.ok(okPlay, "corrupt table " .. i .. ": every event runs (" .. tostring(perr) .. ")")
    t.ok(not problems(), "corrupt table " .. i .. ": events report nothing (" .. tostring(problems()) .. ")")
    t.ok(type(C().quests[788]) == "table" and C().quests[788].giver == "n:3143", "corrupt table " .. i .. ": readings recorded")
    allShapes()
  end
end
boot({ db = { collect = { explored = { [1413] = { "1;1;1;1;1", 7, "1;1;1;1;1" } }, edges = { ["1>2"] = 3 } } } })
t.eq(#C().explored[1413], 1, "healed: duplicate and non-string pieces removed")
t.eq(C().edges["1>2"], 3, "a saved edges table is left as it is (the workshop's import reads it)")
boot({ db = { collect = { quests = { [784] = { t = 5, lv = "x", elite = "yes", xp = 10, objs = { "a", { "kill", "monster", 3 } } } } } } })
local h784 = C().quests[784]
t.ok(h784.t == nil and h784.lv == nil and h784.elite == nil and h784.xp == 10 and #h784.objs == 1, "healed: wrong-typed fields dropped")
-- a collect table written by a newer Candle
boot({ db = { collect = { v = 2, quests = {}, turnins = {} } } })
playAll()
t.eq(C().v, 2, "a newer collect.v is kept")
t.ok(next(C().quests) == nil and #C().turnins == 0, "the collector writes nothing into a newer table")
t.eq(NS.Collect.writable(), false, "writable() is false for a newer table")

-------------------------------------------------------------------------------------------------------------------
-- 11. Every optional call missing in turn; every event refused in turn
-------------------------------------------------------------------------------------------------------------------
local CALLS = {
  "GetQuestID", "GetTitleText", "GetQuestText", "GetObjectiveText", "GetRewardXP", "GetRewardMoney",
  "GetNumQuestRewards", "GetNumQuestChoices", "GetQuestItemInfo", "GetQuestItemLink",
  "C_QuestInfoSystem.GetQuestRewardSpells", "C_QuestInfoSystem",
  "C_QuestLog.GetTitleForQuestID", "C_QuestLog.GetQuestDifficultyLevel", "C_QuestLog.GetQuestTagInfo",
  "C_QuestLog.GetSuggestedGroupSize", "C_QuestLog.GetQuestType", "C_QuestLog.GetQuestObjectives",
  "C_QuestLog.IsOnQuest", "C_QuestLog.GetLogIndexForQuestID", "C_QuestLog.GetInfo", "C_QuestLog",
  "GetQuestLogRewardXP", "GetQuestLogRewardMoney",
  "C_GossipInfo.GetAvailableQuests", "C_GossipInfo.GetActiveQuests", "C_GossipInfo",
  "GetNumAvailableQuests", "GetAvailableQuestInfo", "GetAvailableTitle", "GetNumActiveQuests", "GetActiveQuestID",
  "GetActiveTitle",
  "UnitGUID", "UnitName", "UnitLevel", "UnitFactionGroup", "UnitOnTaxi", "GetSubZoneText", "GetBuildInfo",
  "C_Item.GetItemIDByGUID", "C_Item",
  "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition", "C_Map.GetMapInfo", "C_Map",
  "C_MapExplorationInfo.GetExploredMapTextures", "C_MapExplorationInfo",
  "C_TaxiMap.GetTaxiNodesForMap", "C_TaxiMap.GetAllTaxiNodes", "C_TaxiMap", "GetTaxiMapID",
  "C_Timer", "time", "GetTime", "date",
}
for _, path in ipairs(CALLS) do
  local ok, err = pcall(function()
    boot({ without = { path } })
    playAll()
    NS.Collect.unknownIn("m1411")
  end)
  t.ok(ok, "without " .. path .. ": no error (" .. tostring(err) .. ")")
  t.ok(not problems(), "without " .. path .. ": nothing reported (" .. tostring(problems()) .. ")")
  if ok then allShapes() end
end
-- what is lost, and what is not, with some calls missing
boot({ without = { "GetQuestItemInfo" } })
playAll()
t.eq(C().quests[788].items, "6948:1", "without GetQuestItemInfo: item ids from the item links")
boot({ without = { "GetQuestItemInfo", "GetQuestItemLink" } })
playAll()
t.ok(C().quests[788].items == nil and C().quests[788].xp == 170, "without both: items not read, the rest still is")
boot({ without = { "GetRewardXP" } })
detailWindow()
client.fire("QUEST_DETAIL", 0)
t.ok(C().quests[788].xp == nil and C().quests[788].t == "Cutting Teeth", "without GetRewardXP: XP not read")
boot({ without = { "UnitGUID" } })
playAll()
t.ok(C().quests[788].giver == nil and C().quests[788].gmap == nil, "without UnitGUID: no giver and no place")
t.ok(C().offers[1]:match("^%d+;;1411;") ~= nil, "without UnitGUID: offers without a giver")
boot({ without = { "C_Map.GetPlayerMapPosition" } })
playAll()
t.ok(C().quests[788].gmap == 1411 and C().quests[788].gx == nil, "without a position: the map only")
t.eq(C().npcs["n:3143"], "Gornek;1411;;;Razor Hill", "npcs line with empty x and y")
boot({ without = { "C_Timer" } })
t.eq(C().explored[1411] and #C().explored[1411], 1, "without C_Timer: explored read at once")

local EVENTS = { "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "GOSSIP_SHOW",
  "QUEST_GREETING", "TAXIMAP_OPENED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED" }
for _, e in ipairs(EVENTS) do
  local ok, err = pcall(function() boot({ without = { "event:" .. e } }) playAll() end)
  t.ok(ok, "event " .. e .. " refused: no error (" .. tostring(err) .. ")")
  t.ok(not problems(), "event " .. e .. " refused: nothing reported (" .. tostring(problems()) .. ")")
  if ok then
    if e == "QUEST_TURNED_IN" then t.eq(#C().turnins, 0, "without QUEST_TURNED_IN: no turn-ins")
    else t.eq(#C().turnins, 1, "event " .. e .. " refused: turn-ins still recorded") end
    if e == "QUEST_DETAIL" then t.ok(C().quests[788].giver == nil and C().quests[788].ender ~= nil, "without QUEST_DETAIL: no giver, ender still")
    else t.ok(C().quests[788] ~= nil, "event " .. e .. " refused: quest still recorded") end
  end
end

-------------------------------------------------------------------------------------------------------------------
-- 12. Without DB: nothing can be called unknown
-------------------------------------------------------------------------------------------------------------------
boot({ noDB = true })
playAll()
t.ok(C().quests[99001] ~= nil and next(C().unknown) == nil, "without DB every quest goes to quests")
t.ok(not problems(), "without DB: nothing reported")
-- a quest that later turns up in DB moves from unknown to quests
NS = boot({ db = { collect = { unknown = { [840] = { t = "Conscript of the Horde", lv = 10 } } } } })
client.fire("QUEST_ACCEPTED", 840)
t.ok(C().quests[840] ~= nil and C().quests[840].t == "Conscript of the Horde" and C().unknown[840] == nil,
  "an unknown quest DB now has moves to quests with its old reading")

-------------------------------------------------------------------------------------------------------------------
-- 14. With the real data (DB.lua and Data*.lua), when they are there
-------------------------------------------------------------------------------------------------------------------
local haveDB = io.open(dir .. "/DB.lua", "r")
if haveDB then
  haveDB:close()
  local files = {}
  local toc = io.open(dir .. "/KoboldsCandle.toc", "r")
  for line in toc:lines() do
    line = line:gsub("\r", "")
    if line:match("^Data.*%.lua$") or line == "DB.lua" then files[#files + 1] = line end
  end
  toc:close()
  for _, f in ipairs(FILES) do files[#files + 1] = f end
  local ok, err = pcall(function()
    client.install()
    client.now = T0
    KoboldsCandleDB = nil
    KoboldsCandleNS = nil
    client.load(dir, files)
    client.login()
    client.tick(5)
    playAll()
  end)
  t.ok(ok, "with the real data: every event runs (" .. tostring(err) .. ")")
  if ok then
    t.ok(C().quests[788] ~= nil, "real DB: Cutting Teeth is known")
    t.ok(C().unknown[99001] ~= nil and C().quests[99001] == nil, "real DB: a made-up id is unknown")
    t.eq(#NS.Collect.unknownIn("m1411"), 2, "real DB: unknownIn(m1411), the gossip's and the greeting's")
    allShapes()
  end
end

-------------------------------------------------------------------------------------------------------------------
-- 15. The owner's real saved file, when one is given
-------------------------------------------------------------------------------------------------------------------
local real = os.getenv("CANDLE_SAVED")
if real and real ~= "" then
  local chunk = loadfile(real)
  t.ok(chunk ~= nil, "CANDLE_SAVED loads as Lua")
  if chunk then
    local env = {}
    setfenv(chunk, env)
    pcall(chunk)
    local ok, err = pcall(function() boot({ db = env.KoboldsCandleDB }) playAll() end)
    t.ok(ok, "the real saved file: events run over it (" .. tostring(err) .. ")")
    if ok then allShapes() end
  end
end

t.done("collect_mock")
