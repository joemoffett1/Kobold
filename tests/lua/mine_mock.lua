-- Mine.lua against the stand-in client: the commands, the pacing (never more than `rate` a second, never more
-- than 5 loads waiting), no answer counted and not saved, going on after a stop or a reload, the re-read rule for a
-- lower character, the record's shape and string cleaning, every game call missing in turn, corrupt saved tables,
-- the choice samples, and the rule for a mined XP in DB.lua's live overlay (on the committed Data*.lua).
--   luajit tests/lua/mine_mock.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = (arg[1] or (here .. "../../KoboldsCandle")):gsub("[/\\]$", "")
local t = client.checker()

local BUILD = 70938
local FILES = { "Core.lua", "Mine.lua" }

-- quests 1..n the stand-in game knows: level 10 to 39, some XP, money on every third
local function world(n)
  local S = client.defaultState()
  S.quests, S.log, S.completed = {}, {}, {}
  for id = 1, n do
    S.quests[id] = { title = "Quest " .. id, level = 10 + id % 30, xp = 100 + id, money = id % 3 == 0 and 50 or 0 }
  end
  return S
end

local IDS = {}
local function dbStub()
  return { questIds = function() local out = {} for i, id in ipairs(IDS) do out[i] = id end return out end }
end
local function range(n) local out = {} for i = 1, n do out[i] = i end return out end

local function boot(opts)
  opts = opts or {}
  client.install(opts.state)
  for _, w in ipairs(opts.without or {}) do client.without(w) end
  if not opts.keepDB then KoboldsCandleDB = opts.db end
  IDS = opts.ids or IDS
  if opts.noDB then KoboldsCandleNS = nil else KoboldsCandleNS = { DB = opts.dbStub or dbStub() } end
  client.load(dir, opts.files or FILES)
  client.login()
  client.chat = {}
  return KoboldsCandleNS
end

local function problems()
  for _, l in ipairs(client.chat) do
    if l:find("an error", 1, true) or l:find("failed:", 1, true) or l:find("could not start", 1, true)
        or l:find("attempt to", 1, true) then return l end
  end
  for _, e in ipairs(client.errors) do return tostring(e) end
  return nil
end
local function said(text) return client.said(text) ~= nil end
local function C() return KoboldsCandleDB.collect end
local function count(tbl) local n = 0 for _ in pairs(tbl or {}) do n = n + 1 end return n end
local function slash(words) client.slash("mine" .. (words and (" " .. words) or "")) end

-- the record's shape: PLAN 3.6's names where they overlap, plus rep, plv, xpAt
local SHAPE = { t = "string", lv = "number", tag = "number", tagName = "string", group = "number", type = "number",
  obj = "string", objs = "table", xp = "number", money = "number", items = "string", choices = "string",
  rep = "boolean", plv = "number", xpAt = "string", side = "string", build = "number", day = "number" }
local function shapeOk(r, name)
  if not t.ok(type(r) == "table", name .. ": a record") then return end
  for k, v in pairs(r) do
    t.ok(SHAPE[k] ~= nil, name .. ": field " .. tostring(k) .. " is a known one")
    if SHAPE[k] then t.eq(type(v), SHAPE[k], name .. ": field " .. k .. " type") end
  end
  for _, k in ipairs({ "items", "choices" }) do
    if r[k] and r[k] ~= "" then      -- "id:n,id:n"; an item whose count was not read is its id alone
      local good = true
      for part in (r[k] .. ","):gmatch("([^,]*),") do
        if not (part:match("^%d+:%d+$") or part:match("^%d+$")) then good = false end
      end
      t.ok(good, name .. ": " .. k .. " is \"id:n,id:n\" (" .. r[k] .. ")")
    end
  end
  if r.xpAt then t.ok(r.xpAt:match("^%d+:%d+[%d:,]*$") ~= nil, name .. ": xpAt is \"plv:xp,plv:xp\"") end
  if r.side then t.ok(r.side == "A" or r.side == "H", name .. ": side A or H") end
  for i, o in ipairs(r.objs or {}) do
    t.ok(type(o[1]) == "string" and (o[2] == nil or type(o[2]) == "string") and (o[3] == nil or type(o[3]) == "number"),
      name .. ": objs[" .. i .. "] is { text, kind, n }")
  end
end
local SUMMARY = { build = "number", day = "number", char = "string", plv = "number", total = "number", read = "number",
  miss = "string", secs = "number", done = "boolean", samples = "table" }
local function summaryOk(m, name)
  if not t.ok(type(m) == "table", name .. ": collect.mine is a table") then return end
  for k, v in pairs(m) do
    t.ok(SUMMARY[k] ~= nil, name .. ": summary field " .. tostring(k) .. " is a known one")
    if SUMMARY[k] then t.eq(type(v), SUMMARY[k], name .. ": summary field " .. k .. " type") end
  end
  t.ok(m.miss == "" or m.miss:match("^%d[%d,]*%d$") or m.miss:match("^%d+$"), name .. ": miss is \"id,id\"")
end

-- ---- the commands -------------------------------------------------------------------------------------------
local NS = boot({ state = world(30), ids = range(30) })
t.ok(type(NS.Mine) == "table" and NS.Mine.running() == false, "NS.Mine is there and nothing runs at load")
t.ok(KoboldsCandleDB.collect.mined == nil and KoboldsCandleDB.collect.mine == nil, "loading writes nothing")
slash("status")
t.ok(said("no sweep is running") and said("0 quests have a reading"), "status when idle")
t.ok(not said("the last sweep"), "no last sweep yet")
slash("rate")
t.ok(said("10 quests a second") and NS.Mine.rate() == 10, "the default rate is 10")
slash("rate 20")
t.ok(NS.Mine.rate() == 20 and KoboldsCandleDB.settings.mineRate == 20 and said("20 quests a second"), "rate 20 is saved in settings")
for _, bad in ipairs({ "0", "51", "x", "2.5", "-3" }) do
  slash("rate " .. bad)
  t.eq(NS.Mine.rate(), 20, "rate " .. bad .. " is refused")
end
KoboldsCandleDB.settings.mineRate = "fast"
t.eq(NS.Mine.rate(), 10, "a corrupt saved rate reads as the default")
slash("rate 50") slash("rate 1")
t.eq(NS.Mine.rate(), 1, "rate 1 and 50 are the ends")
slash("rate 10")
slash("bogus")
t.ok(said("mine stop, mine status, mine again"), "an unknown word lists the words")
slash("stop")
t.ok(said("no sweep is running"), "stop with nothing running says so")

client.chat = {}
slash()
t.ok(NS.Mine.running() == true, "/candle mine starts a sweep")
t.ok(said("reading 30 of 30 quests") and said("10 a second") and said("about 3 seconds") and said("mine stop"),
  "the start line: how many ids, the rate, roughly how long: " .. tostring(client.chat[1]))
local m = C().mine
summaryOk(m, "at start")
t.ok(m.total == 30 and m.read == 0 and m.done == false and m.miss == "" and m.build == BUILD and m.plv == 12
  and m.char == "Testtroll-Stand In", "the summary is written at the start")
client.chat = {}
slash()
t.ok(said("0 of 30 read") and said("waiting"), "/candle mine while one runs gives the status: " .. tostring(client.chat[1]))
slash("again")
t.ok(said("stop first") and NS.Mine.running(), "mine again while one runs is refused")
client.run(1)
client.chat = {}
slash("status")
t.ok(said("of 30 read") and said("left at 10 a second"), "status while running")
slash("stop")
t.ok(NS.Mine.running() == false and said("stopped (you stopped it)") and said("goes on with the rest"), "stop stops it and says how to go on")
local readSoFar = count(C().mined)
t.ok(readSoFar >= 5 and readSoFar <= 11 and C().mine.read == readSoFar and C().mine.done == false,
  "about one second at 10 a second was read (" .. readSoFar .. "), the summary says so and is not done")
client.run(5)
t.eq(count(C().mined), readSoFar, "nothing more is read after a stop")
t.ok(not problems(), "no error so far: " .. tostring(problems()))

-- ---- going on, the whole sweep, the record -------------------------------------------------------------------
local S = client.state
S.quests[30].rewards = { { id = 6948, n = 1 } }
S.quests[30].choices = { { id = 2, n = 1 }, { id = 3, n = 2 } }
S.quests[30].tag = { tagName = "Elite", tagID = 1 }
S.quests[30].group, S.quests[30].repeatable = 3, true
S.quests[30].objective = "Bring 15 Skeletal Fragments to Apothecary Dithers.\n\nThen rest."
S.quests[30].objectives = { { text = "0/15  ", type = "item", numRequired = 15, numFulfilled = 0, finished = false },
  { text = "Defeat Vorsha the Lasher", type = "event", numRequired = 1 }, "junk", { type = "item" } }
client.chat = {}
slash()
t.ok(said(("reading %d of 30 quests (%d already read on this client build)"):format(30 - readSoFar, readSoFar)),
  "going on skips what is read: " .. tostring(client.chat[1]))
client.run(8)
t.ok(NS.Mine.running() == false and said("mine: finished."), "the sweep finishes by itself")
t.eq(count(C().mined), 30, "every quest has a reading")
m = C().mine
summaryOk(m, "at the end")
t.ok(m.done == true and m.read == 30 - readSoFar and m.total == 30 - readSoFar and m.miss == "" and m.secs >= 2 and m.secs <= 4,
  "the summary of a finished sweep (read " .. tostring(m.read) .. ", " .. tostring(m.secs) .. " s)")
t.ok(said("0 no answer") and said("seconds"), "the end line: read, no answer, seconds")
for _, pct in ipairs({ 10, 20, 30, 40, 50, 60, 70, 80, 90 }) do
  t.ok(said("mine: " .. pct .. "%"), "a line at " .. pct .. " percent")
end
t.ok(not said("mine: 100%"), "no 100 percent line: the end line says it")
for id, r in pairs(C().mined) do
  t.ok(type(id) == "number", "mined key is a quest id")
  shapeOk(r, "mined[" .. tostring(id) .. "]")
end
local r7 = C().mined[7]
t.ok(r7.t == "Quest 7" and r7.lv == 17 and r7.xp == 107 and r7.money == 0, "title, level, XP, money 0")
t.ok(r7.tag == nil and r7.tagName == "" and r7.group == 0 and r7.type == 0 and r7.rep == false, "no tag = \"\", group 0, not repeatable")
t.ok(r7.items == "" and r7.choices == "", "no reward items and no choices are \"\" (read and empty)")
t.ok(r7.obj == "Kill 5 things." and #r7.objs == 1 and r7.objs[1][1] == "0/5 Quest 7 slain" and r7.objs[1][2] == "monster"
  and r7.objs[1][3] == 5, "the objective text is the tooltip's wrapped line; objectives are { text, kind, n }")
t.ok(r7.side == "H" and r7.build == BUILD and r7.day == math.floor(client.now / 86400), "side, build as a number, the day")
t.eq(r7.plv, 12, "plv is the reading character's level")
local r30 = C().mined[30]
t.ok(r30.items == "6948:1" and r30.choices == "2:1,3:2", "reward items and choices as \"id:n,id:n\"")
t.ok(r30.tag == 1 and r30.tagName == "Elite" and r30.group == 3 and r30.rep == true, "tag, group size, repeatable")
t.ok(r30.obj == "Bring 15 Skeletal Fragments to Apothecary Dithers.\n\nThen rest.", "a text with line breaks is kept as it came")
t.ok(#r30.objs == 2 and r30.objs[1][1] == "0/15  " and r30.objs[1][2] == "item" and r30.objs[1][3] == 15
  and r30.objs[2][2] == "event", "objectives: odd entries left out, the rest as the game gave them")
t.ok(r30.money == 50 and r30.xp == 130, "money and XP of quest 30")
client.chat = {}
slash()
t.ok(NS.Mine.running() == false and said("all 30 quests already have a reading") and said("mine again"),
  "nothing left: says so and starts nothing")
t.ok(C().mine.done == true and C().mine.read == 30 - readSoFar, "the last summary is not overwritten by a sweep that did not start")
slash("status")
t.ok(said("30 quests have a reading (30 from this client build)") and said("the last sweep read"), "status after a sweep")
t.ok(not problems(), "no error in the whole sweep: " .. tostring(problems()))

-- ---- again: everything is read again -------------------------------------------------------------------------
S.quests[7].title = "Quest 7 renamed"
client.chat = {}
slash("again")
t.ok(said("reading 30 of 30 quests") and NS.Mine.running(), "mine again reads all of them")
client.run(8)
t.ok(C().mined[7].t == "Quest 7 renamed" and C().mine.read == 30 and C().mine.done == true, "the new reading replaced the old one")

-- ---- a client build change: everything is wanted again ---------------------------------------------------------
S.build[2] = "71000"
client.chat = {}
slash()
t.ok(said("reading 30 of 30 quests"), "another client build: every quest is read again")
slash("stop")
S.build[2] = tostring(BUILD)

-- ---- pacing ---------------------------------------------------------------------------------------------------
-- never more than `rate` requests in any second
local function windowOk(rate)
  local reqs = client.requests
  for i = 1, #reqs - rate do
    if reqs[i + rate].at - reqs[i].at < 1 - 1e-6 then return false, i end
  end
  return true
end
-- the most loads waiting at once: requests sent and not yet answered
local function watchWaiting()
  local w = { now = 0, most = 0, set = {} }
  local orig = C_QuestLog.RequestLoadQuestByID
  C_QuestLog.RequestLoadQuestByID = function(id)
    if not w.set[id] then w.set[id] = true w.now = w.now + 1 if w.now > w.most then w.most = w.now end end
    return orig(id)
  end
  local f = CreateFrame("Frame")
  f:RegisterEvent("QUEST_DATA_LOAD_RESULT")
  f:SetScript("OnEvent", function(_, _, id) if w.set[id] then w.set[id] = nil w.now = w.now - 1 end end)
  return w
end

for _, case in ipairs({ { rate = 10, secs = 6, delay = 0.1 }, { rate = 50, secs = 4, delay = 0 }, { rate = 1, secs = 5.5, delay = 0.1 },
    { rate = 50, secs = 6, delay = 0.7 }, { rate = 7, secs = 5, delay = 0.02, step = 0.4 }, { rate = 50, secs = 3, delay = 0.1, step = 0.01 } }) do
  local name = ("rate %d, answers after %s s, frames of %s s"):format(case.rate, tostring(case.delay), tostring(case.step or 0.05))
  local st = world(400)
  st.loadDelay = case.delay
  NS = boot({ state = st, ids = range(400), db = nil })
  KoboldsCandleDB = nil
  NS.settings().mineRate = case.rate
  local w = watchWaiting()
  slash()
  client.run(case.secs, case.step)
  local okW, at = windowOk(case.rate)
  t.ok(okW, name .. ": never more than " .. case.rate .. " requests in a second (at request " .. tostring(at) .. ")")
  t.ok(w.most <= 5, name .. ": never more than 5 loads waiting (most " .. w.most .. ")")
  local n = #client.requests
  t.ok(n <= case.rate * case.secs + case.rate, name .. ": at most rate x seconds requests (" .. n .. ")")
  local least = math.floor(case.rate * case.secs * 0.5)
  if case.delay >= 0.7 then least = math.floor(5 / case.delay * case.secs * 0.6) end   -- 5 waiting is the limit here
  t.ok(n >= math.min(least, 400), name .. ": and it does move (" .. n .. " requests, at least " .. least .. ")")
  if case.delay >= 0.7 then t.eq(w.most, 5, name .. ": slow answers fill the 5 places") end
  t.ok(count(C().mined) <= n and count(C().mined) >= n - 5, name .. ": every answered request is a reading")
  t.ok(not problems(), name .. ": no error: " .. tostring(problems()))
  slash("stop")
end
-- uneven frames: a slow frame may release its share at once, but the second it starts still holds no more than `rate`
do
  local st = world(400)
  st.loadDelay = 0
  NS = boot({ state = st, ids = range(400) })
  KoboldsCandleDB = nil
  slash()
  for _ = 1, 4 do
    client.run(0.5, 0.5)
    client.run(1.2, 0.05)
    client.run(0.3, 0.3)
    client.run(0.4, 0.02)
  end
  local okW, at = windowOk(10)
  t.ok(okW, "uneven frames: never more than 10 requests in a second (at request " .. tostring(at) .. ")")
  t.ok(#client.requests >= 60 and #client.requests <= 106, "uneven frames: close to 10 a second all the same (" .. #client.requests .. " in 9.6 s)")
  slash("stop")
end
-- the rate can change while it runs
do
  local st = world(400)
  NS = boot({ state = st, ids = range(400) })
  KoboldsCandleDB = nil
  slash("rate 2")
  slash()
  client.run(3)
  local slow = #client.requests
  slash("rate 40")
  client.run(3)
  local fast = #client.requests - slow
  t.ok(slow >= 5 and slow <= 8 and fast >= 80 and fast <= 125, "a new rate applies at once (" .. slow .. " then " .. fast .. " requests in 3 s each)")
  slash("stop") slash("rate 10")
end
-- one frame never walks the list: a single step releases at most 5
do
  NS = boot({ state = world(400), ids = range(400) })
  KoboldsCandleDB = nil
  client.state.loadDelay = 0
  slash("rate 50")
  slash()
  local before = #client.requests
  NS.Mine.step(0.5)
  NS.Mine.step(10)            -- a frozen frame counts as half a second, not ten
  t.ok(#client.requests - before <= 10, "two long frames release at most 5 each (" .. (#client.requests - before) .. ")")
  slash("stop") slash("rate 10")
end

-- ---- no answer: a failed load, silence; neither is saved ------------------------------------------------------
do
  local st = world(10)
  st.loadSilent = { [12] = true, [5] = true }
  NS = boot({ state = st, ids = range(12) })       -- 11 and 12 are not known to the game; 12 and 5 never get a result
  KoboldsCandleDB = nil
  slash()
  client.run(2.5)
  t.ok(NS.Mine.running() == true, "still waiting for the silent one at 2.5 s")
  client.run(2)
  t.ok(NS.Mine.running() == false and said("mine: finished."), "finished once the 3 seconds were over")
  local c = C()
  t.eq(count(c.mined), 10, "ten readings")
  t.ok(c.mined[11] == nil and c.mined[12] == nil, "no answer is not saved as a reading")
  t.ok(c.mine.read == 10 and c.mine.miss == "11,12" and c.mine.done == true and c.mine.total == 12, "the summary lists them: " .. tostring(c.mine.miss))
  t.ok(c.mine.secs >= 3, "the silent one took its 3 seconds (" .. tostring(c.mine.secs) .. ")")
  t.ok(said("10 read, 2 no answer") and said("no answer for 11, 12"), "the end line counts and names them")
  summaryOk(c.mine, "with misses")
  -- quest 5: the title answered but no load result came: read after a second, without the empty answers
  local r5 = c.mined[5]
  t.ok(r5 and r5.t == "Quest 5" and r5.lv == 15 and r5.xp == 105 and r5.obj == "Kill 5 things.", "no load result but a title: what the game said is kept")
  t.ok(r5.money == nil and r5.items == nil and r5.choices == nil and r5.rep == nil and r5.tagName == nil and r5.group == nil,
    "without a load result zero, false and empty answers are not recorded")
  shapeOk(r5, "a reading without a load result")
  t.ok(c.mined[4].money == 0 and c.mined[4].items == "", "with a load result they are")
  -- going on: the ids that gave no answer are asked again, last; a new quest comes first
  st.quests[13] = { title = "Quest 13", level = 20, xp = 300 }
  st.loadSilent[5] = nil
  IDS = range(13)
  client.requests = {}
  client.chat = {}
  slash()
  t.ok(said("reading 3 of 13 quests (10 already read"), "the ids without a reading are asked again: " .. tostring(client.chat[1]))
  client.run(0.3)
  t.ok(client.requests[1].id == 13 and c.mined[13] ~= nil, "a quest never asked comes before the ones that gave no answer")
  slash("stop")
  t.ok(C().mine.miss == "11,12" and C().mine.read == 1, "stopped before they were asked again: they are still listed (" .. tostring(C().mine.miss) .. ")")
  slash()
  client.run(5)
  t.ok(C().mine.miss == "11,12" and C().mine.done == true and C().mine.read == 0 and C().mine.total == 2, "asked again, still no answer")
  -- the game learns quest 11: the next sweep reads it and only 12 stays listed
  st.quests[11] = { title = "Quest 11", level = 21, xp = 5 }
  slash()
  client.run(5)
  t.ok(C().mined[11] ~= nil and C().mine.miss == "12" and C().mine.read == 1, "a quest that answers later leaves the list")
  t.ok(not problems(), "no error with missing answers: " .. tostring(problems()))
end
-- a load result that comes after the title was read replaces that reading in full, during the sweep or after it
do
  local st = world(40)
  st.loadSilent = { [2] = true, [4] = true }
  NS = boot({ state = st, ids = range(40) })
  KoboldsCandleDB = nil
  slash()
  client.run(1.5)
  t.ok(NS.Mine.running() and C().mined[2] and C().mined[2].items == nil, "read without a load result at first")
  local readThen = C().mine.read
  client.fire("QUEST_DATA_LOAD_RESULT", 2, true)
  t.ok(C().mined[2].items == "" and C().mined[2].money == 0 and C().mined[2].rep == false, "the late load result gives the full reading")
  t.eq(C().mine.read, readThen, "and is not counted twice")
  client.run(6)
  t.ok(not NS.Mine.running() and C().mined[4].items == nil, "the sweep is over; quest 4 still has its short reading")
  client.fire("QUEST_DATA_LOAD_RESULT", 4, false)
  t.ok(C().mined[4].items == nil, "a late result that says the load failed changes nothing")
  client.fire("QUEST_DATA_LOAD_RESULT", 4, true)
  t.ok(C().mined[4].items == "" and C().mine.read == 40, "a result after the sweep still completes the reading")
  client.fire("QUEST_DATA_LOAD_RESULT", 999, true)
  client.fire("QUEST_DATA_LOAD_RESULT", "x", true)
  client.fire("QUEST_DATA_LOAD_RESULT")
  t.ok(not problems() and C().mined[999] == nil, "load results of other quests, or odd ones, do nothing")
end
-- the load result inside the request call, and a quest whose load fails though the game knows a title
do
  local st = world(6)
  st.loadDelay = 0
  st.loadFail = { [4] = true }
  NS = boot({ state = st, ids = range(6) })
  KoboldsCandleDB = nil
  slash()
  client.run(1.5)
  t.ok(NS.Mine.running() == false and count(C().mined) == 5 and C().mined[4] == nil and C().mine.miss == "4",
    "a load that fails is no answer, even with a title; results inside the request call are read")
end

-- ---- a reload in the middle -----------------------------------------------------------------------------------
do
  local st = world(60)
  NS = boot({ state = st, ids = range(60) })
  KoboldsCandleDB = nil
  slash()
  client.run(2)
  local n = count(C().mined)
  t.ok(n >= 10 and n < 60 and C().mine.read == n, "part of the sweep is saved as it goes (" .. n .. ")")
  client.reload()
  KoboldsCandleNS = { DB = dbStub() }
  client.load(dir, FILES)
  client.login()
  NS = KoboldsCandleNS
  t.ok(NS.Mine.running() == false and count(C().mined) == n, "after a reload nothing runs and the readings are there")
  client.chat = {}
  slash("status")
  t.ok(said("did not finish"), "the status says the last sweep did not finish")
  slash()
  t.ok(said(("reading %d of 60 quests"):format(60 - n)), "a new /candle mine goes on with the rest")
  client.run(8)
  t.ok(count(C().mined) == 60 and C().mine.done == true, "and finishes")
end

-- ---- logging out or leaving the world stops it quietly --------------------------------------------------------
for _, event in ipairs({ "PLAYER_LOGOUT", "PLAYER_LEAVING_WORLD" }) do
  NS = boot({ state = world(60), ids = range(60) })
  KoboldsCandleDB = nil
  slash()
  client.run(1)
  client.chat = {}
  client.fire(event)
  t.ok(NS.Mine.running() == false and #client.chat == 0, event .. " stops the sweep without a chat line")
  t.ok(C().mine.done == false and C().mine.read == count(C().mined) and C().mine.read > 0, event .. ": the summary is left true")
  client.run(3)
  t.eq(count(C().mined), C().mine.read, event .. ": nothing is read afterwards")
end

-- ---- the re-read rule for a lower character, and whose XP is kept ----------------------------------------------
do
  NS = boot({ state = world(6), ids = range(6) })
  local wanted = NS.Mine.wanted
  t.ok(wanted(nil, BUILD, 12, false) == true, "no reading: wanted")
  t.ok(wanted({ build = BUILD, lv = 20, plv = 36 }, BUILD, 12, false) == true, "XP not full (plv 36 > lv 20) and I am lower (12): wanted")
  t.ok(wanted({ build = BUILD, lv = 20, plv = 36 }, BUILD, 36, false) == false, "the same level as before: not wanted")
  t.ok(wanted({ build = BUILD, lv = 20, plv = 36 }, BUILD, 40, false) == false, "a higher character: not wanted")
  t.ok(wanted({ build = BUILD, lv = 40, plv = 36 }, BUILD, 12, false) == false, "XP was full (plv 36 <= lv 40): not wanted")
  t.ok(wanted({ build = BUILD, lv = 36, plv = 36 }, BUILD, 12, false) == false, "plv = lv is full: not wanted")
  t.ok(wanted({ build = BUILD, plv = 36 }, BUILD, 12, false) == false, "no level in the old reading: not wanted")
  t.ok(wanted({ build = BUILD, lv = 20, plv = 36 }, BUILD, nil, false) == false, "my level not known: not wanted")
  t.ok(wanted({ build = 70000, lv = 40, plv = 36 }, BUILD, 12, false) == true, "another client build: wanted")
  t.ok(wanted({ build = BUILD, lv = 40, plv = 36 }, BUILD, 12, true) == true, "again: wanted")
  t.ok(wanted("junk", BUILD, 12, false) == true, "a reading that is not a table: wanted")
  -- a level 36 character read everything; now the level 12 one sweeps
  local day = 20000
  KoboldsCandleDB = { collect = { mined = {
    [1] = { t = "Quest 1", lv = 11, xp = 50, money = 7, plv = 36, side = "H", build = BUILD, day = day },      -- not full
    [2] = { t = "Quest 2", lv = 40, xp = 900, plv = 36, side = "H", build = BUILD, day = day },                 -- full
    [3] = { t = "Quest 3", lv = 5, xp = 20, plv = 10, side = "H", build = BUILD, day = day, xpAt = "36:10" },   -- not full, but by a lower one
    [4] = { t = "Quest 4", lv = 14, xp = 60, plv = 36, side = "H", build = 70000, day = day },                  -- an older build
  } } }
  client.chat = {}
  slash()
  t.ok(said("reading 4 of 6 quests (2 already read"), "1 (not full, I am lower), 4 (older build), 5 and 6 (new) are read: " .. tostring(client.chat[1]))
  client.run(3)
  local c = C()
  t.ok(c.mined[1].plv == 12 and c.mined[1].xp == 101 and c.mined[1].money == 0 and c.mined[1].xpAt == "36:50",
    "the lower character's XP replaces the higher one's, which is kept in xpAt (" .. tostring(c.mined[1].xpAt) .. ")")
  t.ok(c.mined[2].plv == 36 and c.mined[2].xp == 900 and c.mined[3].plv == 10 and c.mined[3].xpAt == "36:10", "2 and 3 are left alone")
  t.ok(c.mined[4].build == BUILD and c.mined[4].plv == 12 and c.mined[4].xpAt == nil, "an older build's reading is replaced whole")
  -- a level 50 character reads everything again: the lower characters' XP, money and plv stay
  client.state.player.level = 50
  for id = 1, 6 do client.state.quests[id].xp = 1000 + id end
  client.state.quests[1].title = "Quest 1 by the high one"
  slash("again")
  client.run(3)
  t.ok(c.mined[1].plv == 12 and c.mined[1].xp == 101 and c.mined[1].money == 0 and c.mined[1].t == "Quest 1 by the high one",
    "a higher character's reading gives the other fields; XP, money and plv stay the lower one's")
  t.eq(c.mined[1].xpAt, "36:50,50:1001", "its own XP figure goes into xpAt")
  t.ok(c.mined[2].plv == 36 and c.mined[2].xp == 900 and c.mined[2].xpAt == "50:1002", "the same for a reading that was full")
  t.eq(c.mined[3].xpAt, "36:10,50:1003", "xpAt grows, one figure a level")
  slash("again")
  client.run(3)
  t.eq(c.mined[3].xpAt, "36:10,50:1003", "the same level again adds nothing to xpAt")
  -- lay on its own: at most six figures, the oldest go
  local lay = NS.Mine.lay
  local old = { build = 1, plv = 5, xp = 10, xpAt = "10:1,11:1,12:1,13:1,14:1,15:1" }
  local laid = lay(old, { build = 1, plv = 20, xp = 3 })
  t.ok(laid.xpAt == "11:1,12:1,13:1,14:1,15:1,20:3" and laid.plv == 5 and laid.xp == 10, "xpAt keeps the newest six")
  laid = lay({ build = 1, plv = 30, xp = 10 }, { build = 1, plv = 20, xp = 0 })
  t.ok(laid.plv == 20 and laid.xp == 0 and laid.xpAt == "30:10", "a lower reader's 0 XP is its answer; the old figure is kept aside")
  laid = lay({ build = 1, plv = 10 }, { build = 1, plv = 20, xp = 7 })
  t.ok(laid.plv == 20 and laid.xp == 7, "an older reading without XP gives way")
  laid = lay({ build = 1, plv = 10, xp = 5, xpAt = 9 }, { build = 1, xp = 7 })
  t.ok(laid.xp == 7 and laid.plv == nil and laid.xpAt == nil, "no level this time: the new reading stands as it is")
  t.ok(not problems(), "no error in the re-read rule: " .. tostring(problems()))
end

-- ---- string cleaning ------------------------------------------------------------------------------------------
do
  local st = world(4)
  st.quests[1].tag = { tagName = "Elite; Raid,\nDungeon|x  ", tagID = 62 }
  st.quests[1].title = string.rep("T", 2500)
  st.quests[1].objective = string.rep("o", 2500)
  st.quests[1].objectives = { { text = string.rep("x", 2500), type = "mon;ster,", numRequired = 3 } }
  st.quests[2].title = "   "
  st.quests[2].objective = " "
  st.quests[2].tag = { tagID = 81 }
  st.quests[3].title = "Semi;colon, comma | pipe"
  st.quests[3].level = 0
  st.quests[3].xp, st.quests[3].money = -5, 1 / 0
  NS = boot({ state = st, ids = range(4) })
  KoboldsCandleDB = nil
  slash()
  client.run(2)
  local c = C()
  t.eq(c.mined[1].tagName, "Elite Raid Dungeon x", "a tag name loses ; , | and line breaks")
  t.ok(#c.mined[1].t == 2000 and #c.mined[1].obj == 2000 and #c.mined[1].objs[1][1] == 2000, "long texts are cut at 2,000")
  t.eq(c.mined[1].objs[1][2], "mon ster", "an objective's kind is cleaned")
  t.ok(c.mined[2].t == nil and c.mined[2].obj == "" and c.mined[2].tag == 81 and c.mined[2].tagName == nil,
    "a blank title is no title; a blank wrapped line is \"\"; a tag without a name keeps its id")
  t.eq(c.mined[3].t, "Semi;colon, comma | pipe", "a title is kept as the game gave it (table form)")
  t.ok(c.mined[3].lv == nil and c.mined[3].xp == nil and c.mined[3].money == nil, "level 0, negative XP and infinite money are not recorded")
  for id, r in pairs(c.mined) do shapeOk(r, "cleaned mined[" .. id .. "]") end
end

-- ---- the choice samples, and reward items the game counts but does not name ------------------------------------
do
  local st = world(12)
  for _, id in ipairs({ 3, 6, 8, 11 }) do st.quests[id].choices = { { id = 100 + id, n = 2 }, { id = 200 + id, n = 1 } } end
  st.quests[6].rewards = { { id = 777, n = 5 } }
  for _, id in ipairs({ 2, 9, 10, 12 }) do st.quests[id].rewards = { { id = 300 + id, n = 3 } } end   -- a reward, no choice
  NS = boot({ state = st, ids = range(12) })
  KoboldsCandleDB = nil
  slash()
  client.run(6)
  local sm, byId = C().mine.samples, {}
  for _, e in ipairs(sm) do byId[e.id] = e end
  t.eq(#sm, 6, "samples: the first three quests with a choice and the first three with only a reward item")
  t.ok(byId[3] and byId[6] and byId[8] and not byId[11] and byId[3].kind == "choice", "the first three with a choice (3, 6, 8), not the fourth")
  t.ok(byId[2] and byId[9] and byId[10] and not byId[12] and byId[2].kind == "reward" and byId[2].ni == 1 and byId[2].n == 0,
    "the first three with only a reward item (2, 9, 10)")
  local s3 = byId[3]
  t.ok(s3.n == 2 and s3.ni == 0 and s3.choice.ok == true and s3.choice.n == 8 and s3.choice[6] == 103 and s3.choice[1] == nil
    and s3.choice[3] == 1, "the first look, raw: 8 returns, the item id 6th, no name yet, the game's filler count")
  t.ok(s3.choice2 and s3.choice2.n == 8 and s3.choice2[1] == "Item 103" and s3.choice2[3] == 2 and s3.choice2[6] == 103,
    "the second look, raw: the name has come and the count with it")
  t.ok(byId[6].reward.ok == true and byId[6].reward.n == 6 and byId[6].reward[6] == 777 and byId[6].reward2[3] == 5
    and byId[6].reward2[1] == "Item 777", "and of the reward call, both looks")
  t.ok(s3.reward.n == 6 and s3.reward[3] == 1 and s3.reward[6] == nil, "a quest without a reward item: the game's filler answer is kept as it is")
  t.eq(C().mined[3].choices, "103:2,203:1", "the choices themselves, with the counts of the second look")
  t.eq(C().mined[6].items, "777:5", "and the reward item")
  for id, r in pairs(C().mined) do shapeOk(r, "with items: mined[" .. id .. "]") end
  -- the next sweep on the same build keeps them and adds none beyond three of a kind
  slash("again")
  client.run(6)
  t.ok(#C().mine.samples == 6 and C().mine.samples[1].id == sm[1].id, "samples are kept by the next sweep of the same build")
  client.state.build[2] = "71111"
  slash()
  client.run(6)
  t.ok(#C().mine.samples == 6 and C().mine.build == 71111 and C().mine.samples[1].choice2 == nil and C().mine.samples[1].reward2 == nil,
    "a new build takes its own samples; the items are known by now, so there is no second look")
  t.ok(C().mine.samples[2].choice[1] == "Item 103" and C().mine.samples[2].choice[3] == 2, "and the first look has name and count")
  -- the choice call missing: the sample says so, the choices are not read
  NS = boot({ state = st, ids = range(12), without = { "GetQuestLogChoiceInfo" } })
  KoboldsCandleDB = nil
  slash()
  client.run(6)
  t.ok(C().mine.samples[1].choice.missing == true and C().mined[3].choices == nil and C().mined[4].choices == "",
    "without the choice call: recorded as missing; a quest with none still reads \"\"")
  -- the call raises: recorded as the error
  NS = boot({ state = st, ids = range(12) })
  KoboldsCandleDB = nil
  GetQuestLogChoiceInfo = function() error("boom") end
  slash()
  client.run(8)
  t.ok(C().mine.samples[1].choice.ok == false and tostring(C().mine.samples[1].choice.err):find("boom") and C().mined[3].choices == nil
    and C().mined[3].t == "Quest 3", "a call that raises: the error is in the sample, the field is absent, the rest is read")
  -- the game counts two choices but names only one at first: one more look a second later
  st.itemLoad = 0
  NS = boot({ state = st, ids = range(12) })
  KoboldsCandleDB = nil
  local orig, calls = GetQuestLogChoiceInfo, 0
  GetQuestLogChoiceInfo = function(i, id)
    if id == 3 and i == 2 then
      calls = calls + 1
      if calls == 1 then return nil, nil, 1, 0, nil, nil, nil, nil end
    end
    return orig(i, id)
  end
  slash()
  client.run(0.4)
  t.ok(C().mined[3] == nil and C().mined[2] ~= nil, "a quest whose items are not named yet waits")
  client.run(4)
  t.eq(C().mined[3].choices, "103:2,203:1", "the second look reads them")
  -- and when the second look does not name them either, the field stays absent (never half a list)
  NS = boot({ state = st, ids = range(12) })
  KoboldsCandleDB = nil
  orig = GetQuestLogChoiceInfo
  GetQuestLogChoiceInfo = function(i, id)
    if id == 3 and i == 2 then return nil, nil, 1, 0, nil, nil, nil, nil end
    return orig(i, id)
  end
  slash()
  client.run(5)
  t.ok(C().mined[3] ~= nil and C().mined[3].choices == nil and C().mined[3].items == "" and C().mine.done == true,
    "items the game never names: the list is not recorded, the rest is")
  -- more items than a quest can have, or a count that is no whole number: not read
  NS = boot({ state = st, ids = range(12) })
  KoboldsCandleDB = nil
  GetNumQuestLogRewards = function(id) return id == 2 and 99 or id == 4 and 1.5 or id == 5 and -1 or 0 end
  slash()
  client.run(5)
  t.ok(C().mined[2].items == nil and C().mined[4].items == nil and C().mined[5].items == nil and C().mined[1].items == "",
    "an impossible item count is not read")
  t.ok(not problems(), "no error in the samples: " .. tostring(problems()))
end

-- ---- an item's count is believed only when its name came with it ------------------------------------------------
do
  local st = world(8)
  st.quests[2].rewards = { { id = 777, n = 5 } }
  st.quests[5].choices = { { id = 103, n = 2 }, { id = 203, n = 4 } }
  st.quests[5].rewards = { { id = 900, n = 8 } }
  -- the names come at once: no second look, the counts are read
  st.itemLoad = 0
  NS = boot({ state = st, ids = range(8) })
  KoboldsCandleDB = nil
  slash()
  client.run(1.6)
  t.ok(not NS.Mine.running() and C().mined[2].items == "777:5" and C().mined[5].choices == "103:2,203:4" and C().mined[5].items == "900:8",
    "names at the first look: counts read, no waiting")
  -- the names never come: the ids alone, after one more look
  st.itemLoad = false
  NS = boot({ state = st, ids = range(8) })
  KoboldsCandleDB = nil
  slash()
  client.run(0.9)
  t.ok(NS.Mine.running() and C().mined[2] == nil and C().mined[3] ~= nil, "no name yet: the quest waits for one more look")
  client.run(3)
  local c = C()
  t.ok(not NS.Mine.running() and c.mined[2].items == "777" and c.mined[5].choices == "103,203" and c.mined[5].items == "900",
    "the names never came: the items are saved by id alone, the filler count is not believed (" .. tostring(c.mined[5].choices) .. ")")
  t.ok(c.mined[2].choices == "" and c.mined[2].t == "Quest 2" and c.mined[2].xp == 102, "the rest of the reading is whole")
  for id, r in pairs(c.mined) do shapeOk(r, "no names: mined[" .. id .. "]") end
  t.ok(NS.Mine.countless("777") and NS.Mine.countless("1:2,5") and not NS.Mine.countless("1:2,5:1") and not NS.Mine.countless("")
    and not NS.Mine.countless(nil), "countless: a list with an item that has no count")
  -- the same session: not asked again; a later session: only those quests, once
  client.chat = {}
  slash()
  t.ok(not NS.Mine.running() and said("all 8 quests already have a reading"), "the same session does not ask for the counts again")
  client.reload()
  KoboldsCandleNS = { DB = dbStub() }
  client.load(dir, FILES)
  client.login()
  NS = KoboldsCandleNS
  client.state.itemLoad = 0
  client.chat = {}
  slash()
  t.ok(NS.Mine.running() and said("reading 2 of 8 quests (6 already read"), "a later session asks again for the two quests without counts: " .. tostring(client.chat[1]))
  client.run(2)
  c = C()
  t.ok(c.mined[2].items == "777:5" and c.mined[5].choices == "103:2,203:4" and c.mined[5].items == "900:8", "and now reads them")
  client.chat = {}
  slash()
  t.ok(said("all 8 quests already have a reading"), "after that nothing is left to ask")
  -- counts once read are not lost to a later look that gets no names
  client.state.itemLoad = false
  client.itemAsked = {}
  slash("again")
  client.run(5)
  t.ok(c.mined[2].items == "777:5" and c.mined[5].choices == "103:2,203:4", "a later reading without names keeps the counts read before")
  local lay = NS.Mine.lay
  t.eq(lay({ build = 1, items = "1:2,5:3" }, { build = 1, items = "1,7" }).items, "1,7", "but other items replace the list")
  t.eq(lay({ build = 1, items = "1:2,5:3" }, { build = 2, items = "1,5" }).items, "1,5", "and so does another client build")
  t.eq(lay({ build = 1, items = "1,5" }, { build = 1, items = "1:2,5:3" }).items, "1:2,5:3", "counts replace ids alone")
  -- a quest whose level follows the asker (second sweep, 2026-11-17: 8389 is 19 to a level 36, 10 to a level 1)
  t.ok(lay({ build = 1, lv = 19, plv = 36, xp = 370 }, { build = 1, lv = 10, plv = 1, xp = 420 }).scales == true,
    "different levels told to characters of different levels: scales")
  t.ok(lay({ build = 1, lv = 19, plv = 36, xp = 370 }, { build = 1, lv = 19, plv = 1, xp = 725 }).scales == nil,
    "the same level told to both: not flagged")
  t.ok(lay({ build = 1, lv = 19, plv = 36 }, { build = 1, lv = 10, plv = 36 }).scales == nil,
    "the same character told another level: not flagged")
  t.ok(lay({ build = 1, lv = 19, plv = 36 }, { build = 2, lv = 10, plv = 1 }).scales == nil,
    "another client build: not flagged")
  t.ok(lay({ build = 1, lv = 10, plv = 1, scales = true }, { build = 1, lv = 10, plv = 1 }).scales == true,
    "once seen it stays")
  t.ok(not problems(), "no error with nameless items: " .. tostring(problems()))
end

-- ---- every game call missing in turn --------------------------------------------------------------------------
local FIELD_OF = {
  ["C_QuestLog.GetTitleForQuestID"] = { "t" }, ["C_QuestLog.GetQuestDifficultyLevel"] = { "lv" },
  ["C_QuestLog.GetQuestTagInfo"] = { "tag", "tagName" }, ["C_QuestLog.GetSuggestedGroupSize"] = { "group" },
  ["C_QuestLog.GetQuestType"] = { "type" }, ["C_QuestLog.IsRepeatableQuest"] = { "rep" },
  ["C_QuestLog.GetQuestObjectives"] = { "objs" }, ["C_TooltipInfo.GetHyperlink"] = { "obj" }, ["C_TooltipInfo"] = { "obj" },
  ["GetQuestLogRewardXP"] = { "xp" }, ["GetQuestLogRewardMoney"] = { "money" },
  ["GetNumQuestLogRewards"] = { "items" }, ["GetQuestLogRewardInfo"] = { "items" },
  ["GetNumQuestLogChoices"] = { "choices" }, ["GetQuestLogChoiceInfo"] = { "choices" },
  ["UnitLevel"] = { "plv" }, ["UnitFactionGroup"] = { "side" }, ["GetBuildInfo"] = { "build" }, ["time"] = { "day" },
}
local ALL_FIELDS = { "t", "lv", "tag", "tagName", "group", "type", "rep", "obj", "objs", "xp", "money", "items", "choices",
  "plv", "side", "build", "day" }
local REMOVE = { "C_QuestLog.GetTitleForQuestID", "C_QuestLog.GetQuestDifficultyLevel", "C_QuestLog.GetQuestTagInfo",
  "C_QuestLog.GetSuggestedGroupSize", "C_QuestLog.GetQuestType", "C_QuestLog.IsRepeatableQuest",
  "C_QuestLog.GetQuestObjectives", "C_TooltipInfo.GetHyperlink", "C_TooltipInfo", "GetQuestLogRewardXP",
  "GetQuestLogRewardMoney", "GetNumQuestLogRewards", "GetQuestLogRewardInfo", "GetNumQuestLogChoices",
  "GetQuestLogChoiceInfo", "UnitLevel", "UnitFactionGroup", "GetBuildInfo", "time", "GetTime", "date", "UnitName",
  "GetRealmName", "C_Timer", "C_Timer.After", "CreateFrame", "C_QuestLog.RequestLoadQuestByID", "C_QuestLog",
  "event:QUEST_DATA_LOAD_RESULT", "event:PLAYER_LOGOUT", "event:PLAYER_LEAVING_WORLD", "DEFAULT_CHAT_FRAME", "UIParent" }
for _, path in ipairs(REMOVE) do
  local ok, err = pcall(function()
    local st = world(8)
    -- every quest has every kind of fact, so a missing field can only come from the missing call
    for id = 1, 8 do
      local q = st.quests[id]
      q.tag, q.group, q.repeatable = { tagName = "Elite", tagID = 1 }, 2, true
      q.rewards, q.choices, q.money, q.elite = { { id = 10, n = 1 } }, { { id = 11, n = 1 } }, 5, true
    end
    NS = boot({ state = st, ids = range(8), without = { path } })
    KoboldsCandleDB = nil
    slash()
    client.run(8)
    t.ok(NS.Mine.running() == false, "without " .. path .. ": the sweep ends")
    local c = C()
    if path == "C_QuestLog" then
      t.ok(count(c.mined) == 0 and c.mine.read == 0 and c.mine.miss == "1,2,3,4,5,6,7,8", "without C_QuestLog: nothing answers, nothing is saved")
    else
      t.eq(count(c.mined), 8, "without " .. path .. ": all eight are still read")
      local gone = {}
      for _, f in ipairs(FIELD_OF[path] or {}) do gone[f] = true end
      for id = 1, 8 do
        local r = c.mined[id] or {}
        for _, f in ipairs(ALL_FIELDS) do
          if gone[f] then
            t.ok(r[f] == nil, "without " .. path .. ": field " .. f .. " is absent (quest " .. id .. ")")
          else
            t.ok(r[f] ~= nil, "without " .. path .. ": field " .. f .. " is still read (quest " .. id .. ")")
          end
        end
        shapeOk(r, "without " .. path .. ": mined[" .. id .. "]")
      end
    end
    summaryOk(c.mine, "without " .. path)
    if path == "UnitName" or path == "GetRealmName" then t.ok(c.mine.char == nil, "without " .. path .. ": no character name in the summary") end
    if path == "C_QuestLog.RequestLoadQuestByID" then t.ok(said("no call to load a quest"), "without the load call: said so") end
    if path == "event:QUEST_DATA_LOAD_RESULT" then t.ok(said("does not report when a quest has loaded"), "without the load event: said so") end
  end)
  t.ok(ok, "without " .. path .. ": no error (" .. tostring(err) .. ")")
  t.ok(not problems(), "without " .. path .. ": nothing reported (" .. tostring(problems()) .. ")")
end
-- no frame and no timer: nothing can pace a sweep, so none starts
do
  NS = boot({ state = world(8), ids = range(8), without = { "CreateFrame", "C_Timer" } })
  KoboldsCandleDB = { collect = { mine = { build = 1, read = 5, total = 9, miss = "", secs = 3, done = true, samples = {} } } }
  slash()
  t.ok(NS.Mine.running() == false and said("no frame and no timer"), "no frame and no timer: said so, nothing started")
  t.ok(C().mine.read == 5 and C().mine.done == true and count(C().mined) == 0 and #client.requests == 0,
    "and the last summary is left as it was, no quest asked")
end
-- a timer that stops working in the middle
do
  NS = boot({ state = world(40), ids = range(40), without = { "CreateFrame" } })
  KoboldsCandleDB = nil
  slash()
  client.run(1)
  local n = count(C().mined)
  C_Timer.After = function() error("no more timers") end
  client.run(2)
  t.ok(NS.Mine.running() == false and n > 0 and count(C().mined) < 40 and said("timer stopped"), "the timer stops: the sweep stops and says so")
end

-- ---- quest data, or the saved table, in a bad way ---------------------------------------------------------------
do
  NS = boot({ state = world(5), noDB = true })
  KoboldsCandleDB = nil
  slash()
  t.ok(not KoboldsCandleNS.Mine.running() and said("no quest data is loaded"), "no quest data: said so")
  for name, stub in pairs({
    ["a list that raises"] = { questIds = function() error("x") end },
    ["a list that is no table"] = { questIds = function() return 5 end },
    ["an empty list"] = { questIds = function() return {} end },
    ["no list call"] = {},
  }) do
    NS = boot({ state = world(5), dbStub = stub })
    KoboldsCandleDB = nil
    slash()
    t.ok(not NS.Mine.running() and said("no quest data is loaded") and not problems(), name .. ": said so, no error")
  end
  NS = boot({ state = world(5), dbStub = { questIds = function() return { 3, "x", -1, 2.5, 0, 4, false, 3 } end } })
  KoboldsCandleDB = nil
  slash()
  client.run(3)
  t.ok(C().mined[3] and C().mined[4] and count(C().mined) == 2 and not problems(), "odd ids in the list are left out")

  local function corrupt(name, db, check)
    NS = boot({ state = world(5), ids = range(5), db = db })
    local ok, err = pcall(function()
      slash("status")
      slash()
      client.run(3)
      slash("status")
    end)
    t.ok(ok and not problems(), name .. ": no error (" .. tostring(err or problems()) .. ")")
    if check then check() end
  end
  corrupt("collect.mined not a table", { collect = { mined = "x" } }, function()
    t.ok(type(C().mined) == "table" and count(C().mined) == 5, "collect.mined not a table: replaced, the sweep reads") end)
  corrupt("collect not a table", { collect = 7 }, function() t.eq(count(C().mined), 5, "collect not a table: replaced") end)
  corrupt("the saved table not a table", "junk", function() t.eq(count(C().mined), 5, "the saved table not a table: replaced") end)
  corrupt("collect.mine not a table", { collect = { mine = "x" } }, function() t.ok(type(C().mine) == "table" and C().mine.read == 5, "collect.mine not a table: replaced") end)
  corrupt("a summary of odd types", { collect = { mine = { build = "b", miss = 5, read = "many", total = {}, secs = "x", done = "yes",
    samples = "none" } } }, function() t.ok(C().mine.read == 5 and C().mine.done == true, "a summary of odd types: replaced by the new sweep's") end)
  corrupt("odd records", { collect = { mined = { [1] = "bad", x = { t = "X" }, [2.5] = {}, [2] = { t = 5, lv = "x", objs = "no", rep = "yes",
    xp = {}, items = 3, xpAt = false, plv = "low", build = BUILD, extra = "kept" }, [3] = { build = BUILD, objs = { "a", { 5 }, { "ok", 7, "n" } } } } } },
    function()
      local c = C()
      t.ok(c.mined.x == nil and c.mined[2.5] == nil, "odd keys are dropped")
      t.ok(c.mined[1] and c.mined[1].t == "Quest 1", "a record that was not a table is read anew")
      local r2 = c.mined[2]
      t.ok(r2.t == nil and r2.lv == nil and r2.objs == nil and r2.rep == nil and r2.xp == nil and r2.items == nil and r2.xpAt == nil
        and r2.plv == nil and r2.build == BUILD, "fields of the wrong type are dropped, the record stays (same build: not read again)")
      t.ok(#c.mined[3].objs == 1 and c.mined[3].objs[1][1] == "ok" and c.mined[3].objs[1][2] == nil and c.mined[3].objs[1][3] == nil,
        "objectives that are not { text, kind, n } are dropped")
      t.eq(count(c.mined), 5, "the three without a reading were read")
    end)
  -- a table written by a newer Candle is left alone
  NS = boot({ state = world(5), ids = range(5), db = { collect = { v = 99, mined = { [1] = { t = "theirs" } } } } })
  slash()
  t.ok(not NS.Mine.running() and said("newer Candle") and C().mined[1].t == "theirs" and C().mine == nil and C().v == 99,
    "a newer collect table: nothing is written")
  slash("status")
  t.ok(not problems(), "status with a newer table: no error")
end

-- ---- with the collector and the real DB loaded (the .toc's game files) -----------------------------------------
do
  client.install(world(5))
  KoboldsCandleDB, KoboldsCandleNS = nil, nil
  local ok, err = pcall(client.load, dir, { "DataQuests.lua", "DataNpcs.lua", "DataObjects.lua", "DataItems.lua", "DataZones.lua",
    "DB.lua", "Core.lua", "Chains.lua", "Game.lua", "Collect.lua", "Mine.lua" })
  t.ok(ok, "loads after the collector: " .. tostring(err))
  client.login()
  client.tick(5)
  NS = KoboldsCandleNS
  local allIds = NS.DB.questIds()
  local all, at788 = #allIds, 0
  for i, id in ipairs(allIds) do if id == 788 then at788 = i end end
  local function commas(n)
    local text, k = tostring(n), 0
    repeat text, k = text:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
    return text
  end
  -- the stand-in game knows quest 788 (the shipped Cutting Teeth, level 2) as the game would tell a level 12 character
  client.state.quests[788] = { title = "Cutting Teeth (the game's)", level = 2, xp = 99999, money = 30 }
  client.state.loadDelay = 0
  NS.settings().mineRate = 50
  client.chat = {}
  slash()
  t.ok(all > 5000 and at788 > 0 and said("reading " .. commas(all) .. " of " .. commas(all) .. " quests"),
    "the sweep walks DB.questIds(): " .. tostring(client.chat[1]))
  local resets = 0
  local origReset = NS.Chains.reset
  NS.Chains.reset = function(...) resets = resets + 1 return origReset(...) end
  client.run(at788 / 50 + 3, 0.02)
  slash("stop")
  t.ok(C().mined[788] ~= nil and resets == 1, "788 was read in the first seconds; chain names are worked out again once, at the end")
  local q = NS.DB.quest(788, "H")
  t.ok(q.name == "Cutting Teeth (the game's)" and q.src.name == "game", "the mined title shows at once in DB.quest")
  t.ok(q.xp ~= 99999, "the XP a level 12 character was told for a level 2 quest is not laid over (" .. tostring(q.xp) .. ")")
  for k in pairs(C()) do
    t.ok(k == "mined" or k == "mine" or k == "minedMore" or k == "mineMore" or ({ v = 1, build = 1, quests = 1, unknown = 1, npcs = 1, offers = 1, turnins = 1, explored = 1,
      edges = 1, taxi = 1, said = 1, trails = 1 })[k] ~= nil, "collect key " .. tostring(k) .. " is the collector's or the sweep's")
  end
  t.ok(not problems(), "no error with everything loaded: " .. tostring(problems()))
end

-- ---- /candle mine more: the client's quest ids the data does not ship, saved apart ------------------------------
do
  -- the stand-in game knows quests 1..30 (shipped) and 101..110 (not shipped); 120 is in the client's list but the
  -- game does not answer it (no facts: its load result says false); 5 is in the list AND shipped
  local function moreWorld()
    local st = world(30)
    for id = 101, 110 do
      st.quests[id] = { title = "Unshipped " .. id, level = 20, xp = 900 + id, money = 77,
        rewards = id == 101 and { { id = 4598, n = 8 } } or nil }
    end
    return st
  end
  local LIST = "5,101-110,120"
  local function bootMore(opts)
    opts = opts or {}
    local o = { state = opts.state or moreWorld(), ids = range(30), without = opts.without, db = opts.db, keepDB = opts.keepDB }
    NS = boot(o)
    if opts.list == false then NS.MineIds = nil else NS.MineIds = { v = 1, n = 12, ids = opts.list or LIST } end
    return NS
  end
  local function more(words) client.slash("mine more" .. (words and (" " .. words) or "")) end

  -- the list decoder
  NS = bootMore({ list = "5-3,abc,0,7,7,8-9, 12 ,-4" })
  local ids = NS.Mine.moreIds()
  t.ok(ids and #ids == 4 and ids[1] == 7 and ids[2] == 8 and ids[3] == 9 and ids[4] == 12, "moreIds: odd parts left out, repeats once, ranges expanded")
  NS.MineIds = { ids = "1-999999" }
  t.eq(#NS.Mine.moreIds(), 20000, "moreIds: at most 20,000 ids")
  NS.MineIds = { ids = 5 }
  t.ok(NS.Mine.moreIds() == nil, "moreIds: ids not a string = nil")

  -- no list loaded: said, nothing starts, status says so
  NS = bootMore({ list = false })
  KoboldsCandleDB = nil
  more()
  t.ok(not NS.Mine.running() and said("MineIds.lua) is not loaded") and said("restart the game"), "mine more without MineIds.lua: said, not started")
  client.chat = {}
  slash("status")
  t.ok(said("mine more: 0 readings; the list of the client's quest ids (MineIds.lua) is not loaded"), "status without the list says so")

  -- start, stop, resume, finish
  NS = bootMore()
  KoboldsCandleDB = nil
  client.chat = {}
  more()
  t.ok(NS.Mine.running(), "mine more starts")
  t.ok(said("mine more: reading 11 of the 11 quest ids the client knows and Candle does not ship") and said("10 a second")
    and said("up to 7 seconds if it answers none") and said("mine stop"), "the start line: the shipped id 5 is left out: " .. tostring(client.chat[1]))
  t.ok(type(C().mineMore) == "table" and C().mine == nil and C().mined == nil, "its summary is collect.mineMore; the first sweep's keys untouched")
  summaryOk(C().mineMore, "mineMore at start")
  t.ok(C().mineMore.total == 11 and C().mineMore.done == false and C().mineMore.build == BUILD, "the summary at the start")
  client.chat = {}
  slash()
  t.ok(said("mine more: 0 of 11 read") and NS.Mine.running(), "/candle mine while mine more runs: its status, no second sweep")
  more("again")
  t.ok(said("a sweep is running"), "mine more again while one runs is refused")
  client.run(0.45)
  slash("stop")
  local part = count(C().minedMore)
  t.ok(not NS.Mine.running() and part >= 2 and part < 10 and said("mine more: stopped (you stopped it)") and said("/candle mine more goes on"),
    "stop: part read (" .. part .. "), says how to go on")
  t.ok(count(C().mined) == 0 and C().mine == nil, "nothing written to the first sweep's keys")
  t.ok(C().mineMore.done == false and C().mineMore.read == part, "the summary says how far it got")
  -- a reload in the middle, then going on
  client.reload()
  KoboldsCandleNS = { DB = dbStub() }
  client.load(dir, FILES)
  client.login()
  NS = KoboldsCandleNS
  NS.MineIds = { v = 1, n = 12, ids = LIST }
  client.state.loadDelay = 0.1
  client.chat = {}
  more()
  t.ok(said("reading " .. (11 - part) .. " of the 11") and said("(" .. part .. " already read on this client build)"),
    "after a reload: only the rest is asked: " .. tostring(client.chat[1]))
  client.run(8)
  t.ok(not NS.Mine.running() and said("mine more: finished") and said("1 no answer"), "finished, one no answer")
  t.ok(said("mine more: no answer for 120"), "the unanswered id is named")
  local mm = C().minedMore
  t.eq(count(mm), 10, "ten readings in collect.minedMore")
  t.ok(mm[120] == nil and mm[5] == nil, "the unanswered id is not saved; the shipped id is not asked")
  t.ok(C().mineMore.miss == "120" and C().mineMore.done == true, "the unanswered id is recorded as not answered (miss)")
  for id = 101, 110 do shapeOk(mm[id], "minedMore[" .. id .. "]") end
  summaryOk(C().mineMore, "mineMore at the end")
  t.ok(mm[103].t == "Unshipped 103" and mm[103].lv == 20 and mm[103].xp == 1003 and mm[103].money == 77 and mm[103].plv == 12
    and mm[103].build == BUILD and mm[103].side == "H", "the same fields as the first sweep")
  t.ok(mm[101].items == "4598:8", "reward items with their count after the second look")
  t.ok(count(C().mined) == 0, "still nothing in collect.mined")
  -- status reports both sweeps
  client.chat = {}
  slash("status")
  t.ok(said("mine: no sweep is running. 0 quests have a reading") and said("mine more: 10 of the 11 client quest ids Candle does not ship have a reading (10 from this client build)")
    and said("mine more: the last one read " .. (10 - part) .. " of " .. (11 - part) .. ", 1 no answer"), "status reports both: " .. table.concat(client.chat, " | "))
  -- again: an unanswered id is asked last; everything read already
  client.chat = {}
  more()
  t.ok(said("reading 1 of the 11") and NS.Mine.running(), "the next mine more asks only the unanswered id")
  client.run(5)
  client.chat = {}
  more()
  t.ok(said("reading 1 of the 11"), "an id the game never answers is asked again by every mine more (it has no reading)")
  slash("stop")
  client.state.quests[120] = { title = "Late 120", level = 30 }
  more()
  client.run(5)
  client.chat = {}
  more()
  t.ok(said("all 11 quests already have a reading") and said("/candle mine more again"), "nothing left: says how to read again")
  more("again")
  t.ok(said("reading 11 of the 11") and NS.Mine.running(), "mine more again reads all again")
  slash("stop")

  -- the two sweeps do not mix: the first sweep after mine more leaves minedMore as it was, and the other way round
  local before = {}
  for id, r in pairs(C().minedMore) do before[id] = r.t end
  client.chat = {}
  slash()
  client.run(8)
  t.ok(count(C().mined) == 30 and C().mine.done == true, "the first sweep reads the 30 shipped quests")
  for id in pairs(C().mined) do t.ok(id <= 30, "collect.mined holds shipped ids only (" .. id .. ")") end
  local same = count(C().minedMore) == count(before)
  for id, title in pairs(before) do if C().minedMore[id].t ~= title then same = false end end
  t.ok(same, "collect.minedMore untouched by the first sweep")
  for id in pairs(C().minedMore) do t.ok(id > 100, "collect.minedMore holds unshipped ids only (" .. id .. ")") end
  client.chat = {}
  slash("status")
  t.ok(said("mine: no sweep is running. 30 quests have a reading") and said("mine more: 11 of the 11"), "status after both")
  -- while the first sweep runs, status names the second's readings too; mine more then gives the status
  slash("again")
  client.chat = {}
  more()
  t.ok(said("mine: 0 of 30 read") and said("mine more: 11 of the 11") and NS.Mine.running(), "mine more while the first runs: status of both")
  slash("stop")
  more("again")
  client.chat = {}
  slash("status")
  t.ok(said("mine more: ") and said("waiting") and said("shipped quests have a reading"), "status while mine more runs names the first sweep's readings")
  slash("stop")
  t.ok(not problems(), "no error in the two sweeps: " .. tostring(problems()))

  -- the cap: a full collect.minedMore saves nothing new and stops
  local full = {}
  for i = 1, NS.Mine.MORE_MAX do full[50000 + i] = { t = "old", build = BUILD } end
  NS = bootMore({ db = { collect = { minedMore = full } } })
  client.chat = {}
  more()
  client.run(3)
  t.ok(not NS.Mine.running() and said("10 answered but not saved: the saved list is full (4,000 readings)")
    and count(C().minedMore) == NS.Mine.MORE_MAX and said("mine more: finished"), "the cap: nothing new is saved, the sweep ends and says so")
  -- an id already in a full list is still read again (no new record)
  NS = bootMore({ db = { collect = { minedMore = full } } })
  full[50001] = nil
  full[103] = { t = "old 103", build = 1 }
  more()
  client.run(8)
  t.ok(C().minedMore[103].t == "Unshipped 103" and count(C().minedMore) == NS.Mine.MORE_MAX, "a full list still re-reads its own ids")

  -- corrupt saved tables
  for name, db in pairs({
    ["minedMore not a table"] = { collect = { minedMore = "x" } },
    ["mineMore not a table"] = { collect = { mineMore = 5 } },
    ["odd records"] = { collect = { minedMore = { [101] = "bad", x = {}, [102] = { t = 5, lv = "x", build = BUILD } } } },
    ["a summary of odd types"] = { collect = { mineMore = { build = "b", miss = 5, read = "many", done = "yes" } } },
  }) do
    NS = bootMore({ db = db })
    local ok, err = pcall(function() slash("status") more() client.run(8) slash("status") end)
    t.ok(ok and not problems(), name .. ": no error (" .. tostring(err or problems()) .. ")")
    t.ok(type(C().minedMore) == "table" and C().minedMore.x == nil and type(C().minedMore[101]) == "table", name .. ": healed and read")
    if name == "odd records" then
      t.ok(C().minedMore[102].t == nil and C().minedMore[102].build == BUILD, "odd records: wrong types dropped, the record stays")
    end
    summaryOk(C().mineMore, name)
  end
  -- every game call missing in turn: no error, the sweep ends
  for _, path in ipairs({ "C_QuestLog", "C_QuestLog.RequestLoadQuestByID", "event:QUEST_DATA_LOAD_RESULT", "GetBuildInfo",
    "UnitLevel", "CreateFrame", "C_TooltipInfo", "GetQuestLogRewardInfo" }) do
    local ok, err = pcall(function()
      NS = bootMore({ without = { path } })
      KoboldsCandleDB = nil
      more()
      client.run(10)
    end)
    t.ok(ok and not NS.Mine.running() and not problems(), "mine more without " .. path .. ": ends, no error (" .. tostring(err or problems()) .. ")")
    if path == "C_QuestLog" then
      t.ok(count(C().minedMore) == 0 and C().mineMore.miss == "101,102,103,104,105,106,107,108,109,110,120", "without C_QuestLog: all unanswered, nothing saved")
    else
      t.eq(count(C().minedMore), 10, "mine more without " .. path .. ": ten read")
    end
  end
  -- a newer collect table: nothing written
  NS = bootMore({ db = { collect = { v = 99 } } })
  more()
  t.ok(not NS.Mine.running() and said("newer Candle") and C().minedMore == nil, "mine more with a newer table: nothing written")
end

-- the real MineIds.lua: decodes to its own count, and no id of it is shipped by the committed data
do
  client.install(world(1))
  KoboldsCandleDB, KoboldsCandleNS = nil, nil
  local ok, err = pcall(client.load, dir, { "DataQuests.lua", "DB.lua", "Core.lua", "Mine.lua", "MineIds.lua" })
  t.ok(ok, "loads with MineIds.lua after Mine.lua: " .. tostring(err))
  client.login()
  NS = KoboldsCandleNS
  local list = NS.Mine.moreIds()
  t.ok(type(NS.MineIds) == "table" and list and #list == NS.MineIds.n and #list > 1000, "MineIds.lua decodes to its n (" .. tostring(list and #list) .. ")")
  local shipped = {}
  for _, id in ipairs(NS.DB.questIds()) do shipped[id] = true end
  local clash = 0
  for _, id in ipairs(list or {}) do if shipped[id] then clash = clash + 1 end end
  t.eq(clash, 0, "no id of MineIds.lua is shipped")
  client.chat = {}
  client.slash("mine more")
  local function commas(n)
    local text, k = tostring(n), 0
    repeat text, k = text:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
    return text
  end
  t.ok(said("reading " .. commas(#list) .. " of the " .. commas(#list)), "mine more walks the whole list: " .. tostring(client.chat[1]))
  client.slash("mine stop")
  local f = assert(io.open(dir .. "/MineIds.lua", "rb"))
  local src = f:read("*a")
  f:close()
  t.ok(not src:find("%f[%w_]goto%f[^%w_]") and #src < 20000, "MineIds.lua is small (" .. #src .. " bytes) and plain")
end

-- ---- DB.lua's live overlay: the rule for a mined XP (the committed data, no client) -----------------------------
do
  client.install()
  KoboldsCandleNS = {}
  local SAVED = { collect = {} }
  KoboldsCandleNS.saved = function() return SAVED end
  assert(client.kdb.load())   -- the data addon (Kobold DB)
  for _, f in ipairs({ "DB.lua" }) do
    dofile(dir .. "/" .. f)
  end
  local DB = KoboldsCandleNS.DB
  local shipped = DB.quest(788, "H")
  t.ok(shipped and shipped.name == "Cutting Teeth" and shipped.level == 2 and type(shipped.xp) == "number", "788 as shipped")
  local function mined(fields)
    local r = { t = "Cutting Teeth", lv = 2, side = "H", build = BUILD, day = 20000 }
    for k, v in pairs(fields) do r[k] = v end
    SAVED = { collect = { mined = { [788] = r } } }
    DB.reset()
    return DB.quest(788, "H"), r
  end
  local XP = shipped.xp + 1000      -- a figure the shipped data does not have
  -- above the quest's level: never the full XP
  local q = mined({ xp = XP, plv = 36 })
  t.ok(q.xp == shipped.xp and q.src.xp == shipped.src.xp and q.xpSrc == shipped.xpSrc, "plv 36 > lv 2: q.xp is not touched")
  q = mined({ xp = XP, plv = 3 })
  t.ok(q.xp == shipped.xp and q.src.xp == shipped.src.xp, "plv 3 > lv 2: one level above is not full either")
  -- at or below: the full XP, origin game
  q = mined({ xp = XP, plv = 2 })
  t.ok(q.xp == XP and q.src.xp == "game" and q.xpSrc == "game", "plv 2 = lv 2: the mined XP is the full XP")
  q = mined({ xp = XP, plv = 1 })
  t.ok(q.xp == XP and q.src.xp == "game", "plv 1 < lv 2: full")
  t.ok(shipped.xp ~= XP and DB.quest(788, "A").xp == XP, "the shipped record is not changed; both views get it")
  -- the conditions one by one
  q = mined({ xp = XP, plv = 2, lv = 0 }); t.ok(q.xp == shipped.xp, "lv 0: not laid over")
  q = mined({ xp = XP, plv = 2, lv = false }); t.ok(q.xp == shipped.xp, "no level in the reading: not laid over")
  q = mined({ xp = XP }); t.ok(q.xp == shipped.xp, "no plv: not laid over")
  q = mined({ xp = 0, plv = 1 }); t.ok(q.xp == shipped.xp, "0 XP: not laid over")
  q = mined({ xp = "many", plv = 1 }); t.ok(q.xp == shipped.xp, "XP that is not a number: not laid over")
  q = mined({ xp = XP, plv = 60, lv = 60 }); t.ok(q.xp == shipped.xp, "at the level cap: not laid over")
  q = mined({ xp = XP, plv = 59, lv = 60 }); t.ok(q.xp == XP and q.level == 60, "plv 59, lv 60: full")
  q = mined({ xp = XP, plv = 29, lv = 30 }); t.ok(q.xp == XP and q.level == 30 and q.src.level == "game", "the reading's own level is the one that counts")
  q = mined({ xp = XP, plv = 30, lv = 30 }); t.ok(q.level == shipped.level and q.src.level == shipped.src.level, "a level equal to the asking character's own, other than the shipped one, is not laid over (the quest may scale)")
  q = mined({ xp = XP, plv = 30, lv = 29 }); t.ok(q.xp == shipped.xp and q.level == 29, "... both ways")
  -- a quest whose level follows the asker: neither its level nor its XP is laid over
  q = mined({ xp = XP, plv = 1, lv = 10, scales = true })
  t.ok(q.xp == shipped.xp and q.level == shipped.level and q.src.level == shipped.src.level, "scales: level and XP stay as shipped")
  -- the shipped figure is the finer base of the game's rounded one: it stays, confirmed (needs Xp.lua's rounding)
  do
    dofile(dir .. "/Xp.lua")
    local X = KoboldsCandleNS.Xp
    local id, base
    for _, n in ipairs(DB.questIds()) do
      local s = DB.quest(n, "A")
      if s and type(s.xp) == "number" and type(s.level) == "number" and s.level > 1 and X.round(s.xp) ~= s.xp then
        id, base = n, s
        break
      end
    end
    t.ok(id ~= nil, "the data ships a base that is not a round figure")
    if id then
      local function at(xp)
        SAVED = { collect = { mined = { [id] = { t = base.name, lv = base.level, plv = 1, xp = xp, side = "A", build = BUILD, day = 20000 } } } }
        DB.reset()
        return DB.quest(id, "A")
      end
      local g = at(X.round(base.xp))
      t.ok(g.xp == base.xp and g.src.xp == "game" and g.xpSrc == "game",
        "the game's full XP is what the shipped base rounds to: the base stays, origin game (" .. id .. ": " .. base.xp .. ")")
      t.ok(X.at(g, 1) == X.round(base.xp), "... and it shows as the game's figure")
      g = at(X.round(base.xp) + 500)
      t.ok(g.xp == X.round(base.xp) + 500, "any other figure from the game replaces it")
      SAVED = {}
      DB.reset()
    end
  end
  -- money: only below the cap
  q = mined({ money = 4321, plv = 36 })
  t.ok(q.reward and q.reward.money == 4321 and q.src.reward == "game", "mined money is laid over when plv < 60")
  q = mined({ money = 4321, plv = 60 })
  t.ok((q.reward and q.reward.money) == (shipped.reward and shipped.reward.money), "mined money at level 60 is not")
  q = mined({ money = 4321 })
  t.ok((q.reward and q.reward.money) == (shipped.reward and shipped.reward.money), "mined money without plv is not")
  local hadItems = (shipped.reward and shipped.reward.items) or {}
  local hadChoices = (shipped.reward and shipped.reward.choices) or {}
  local sup = "159:2"
  for _, p in ipairs(hadItems) do sup = sup .. "," .. p[1] .. ":" .. p[2] end
  q = mined({ money = 4321, plv = 60, items = sup, choices = "" })
  local has159 = false
  for _, p in ipairs(q.reward.items) do if p[1] == 159 and p[2] == 2 then has159 = true end end
  t.ok(has159 and #q.reward.items == #hadItems + 1 and q.src.reward == "game"
    and q.reward.money == (shipped.reward and shipped.reward.money), "items that name every shipped item are laid over at any level; money stays")
  t.ok(#q.reward.choices == #hadChoices, "an empty choice list from the sweep removes nothing")
  -- quest 6 ships choice items: the sweep's "none" or a shorter list never removes them (first sweep, 2026-11-16)
  do
    local six = DB.quest(6, "A")
    local n = #((six.reward and six.reward.choices) or {})
    t.ok(n >= 2, "quest 6 ships choice items")
    local first = six.reward.choices[1][1]
    SAVED = { collect = { mined = { [6] = { t = six.name, lv = six.level, plv = 1, side = "A", build = BUILD, day = 20000, choices = "", items = "", money = 0 } } } }
    DB.reset()
    local g = DB.quest(6, "A")
    t.ok(#g.reward.choices == n and (g.reward.money or 0) == (six.reward.money or 0), "no choices and 0 money from the sweep: the shipped reward stays")
    SAVED.collect.mined[6].choices = first .. ":1"
    DB.reset()
    t.ok(#DB.quest(6, "A").reward.choices == n, "fewer choices than shipped: kept")
    local all = "999999:1"
    for _, p in ipairs(six.reward.choices) do all = all .. "," .. p[1] .. ":" .. p[2] end
    SAVED.collect.mined[6].choices = all
    DB.reset()
    t.ok(#DB.quest(6, "A").reward.choices == n + 1, "every shipped choice named plus one: laid over")
    SAVED = {}
    DB.reset()
  end
  -- an item the sweep read without its count keeps the shipped count; one the data does not list counts 1
  local multi
  for _, id in ipairs(DB.questIds()) do
    local s = DB.quest(id, "A")
    if s and s.reward and s.reward.items[1] and s.reward.items[1][2] > 1 then multi = s break end
  end
  if t.ok(multi ~= nil, "the data has a quest that gives several of one item") then
    local iid, n = multi.reward.items[1][1], multi.reward.items[1][2]
    SAVED = { collect = { mined = { [multi.id] = { items = iid .. ",999999", choices = "", build = BUILD } } } }
    DB.reset()
    local s = DB.quest(multi.id, "A")
    t.ok(s.reward.items[1][1] == iid and s.reward.items[1][2] == n and s.reward.items[2][1] == 999999 and s.reward.items[2][2] == 1
      and s.src.reward == "game", "an item read without its count keeps the shipped count (" .. n .. "); an unlisted one counts 1")
    SAVED.collect.mined[multi.id].items = iid .. ":1"
    t.eq(DB.quest(multi.id, "A").reward.items[1][2], 1, "a count the game gave replaces the shipped one")
  end
  -- everything else, whenever read
  q = mined({ t = "Mined Title", lv = 3, tag = 1, tagName = "Elite", group = 5, obj = "Mined text.", rep = true, plv = 60,
    objs = { { "x", "item", 3 } }, type = 1 })
  t.ok(q.name == "Mined Title" and q.src.name == "game" and q.level == 3 and q.src.level == "game", "title and level")
  t.ok(q.tag == "elite" and q.src.tag == "game" and q.groupSize == 5 and q.text == "Mined text." and q.src.text == "game", "tag, group size, objective text")
  t.ok(math.floor(q.special) % 2 == 1 and (math.floor(shipped.special or 0) % 2 == 1 or q.src.special == "game"), "repeatable sets the repeatable flag")
  t.ok(q.giverAt == nil and q.starts.npc[1] == shipped.starts.npc[1] and q.src.starts == shipped.src.starts, "a mined reading names no giver")
  q = mined({ tagName = "", rep = false, group = 0, obj = "", items = "", choices = "", plv = 12 })
  t.ok(q.tag == shipped.tag and q.special == shipped.special and q.groupSize == shipped.groupSize and q.text == shipped.text,
    "\"no tag\", not repeatable, group 0 and an empty text remove nothing")
  t.ok(#((q.reward and q.reward.items) or {}) == #hadItems and #((q.reward and q.reward.choices) or {}) == #hadChoices,
    "an empty item list from the sweep removes nothing")
  -- a change in place is seen without a refresh
  local r
  q, r = mined({ xp = XP, plv = 2 })
  r.xp = XP + 1
  t.eq(DB.quest(788, "H").xp, XP + 1, "a mined reading changed in place is picked up")
  r.plv = 9
  t.eq(DB.quest(788, "H").xp, shipped.xp, "and so is its level: the XP is no longer full")
  -- the collector's reading wins field by field; a turn-in's XP wins over a mined XP
  SAVED = { collect = {
    mined = { [788] = { t = "Mined Title", lv = 2, obj = "Mined text.", money = 50, items = "159:2", choices = "7:1", xp = XP, plv = 2,
      tagName = "Elite", side = "A", build = BUILD } },
    quests = { [788] = { t = "Seen Title", money = 77, choices = "", giver = "n:999", gmap = 1411, gx = 50, gy = 60, side = "H" } },
    turnins = {},
  } }
  DB.reset()
  q = DB.quest(788, "H")
  t.ok(q.name == "Seen Title", "the collector's title beats the mined one")
  t.ok(q.text == "Mined text." and q.tag == "elite", "fields the collector did not read come from the sweep")
  t.ok(q.reward.money == 77 and #q.reward.choices == 0 and q.reward.items[1][1] == 159, "money and choices from the collector, items from the sweep")
  t.ok(q.starts.npc[1] == 999 and q.giverAt and q.giverAt.map == 1411, "the collector's giver, by its own side, is still laid over")
  t.ok(q.xp == XP and q.src.xp == "game", "no turn-in: the mined full XP")
  SAVED.collect.turnins = { "1000;788;2;95;5;30" }
  t.eq(DB.quest(788, "H").xp, 95, "a turn-in at the quest's level beats the mined XP")
  SAVED.collect.turnins = { "1000;788;9;10;5;30" }
  t.eq(DB.quest(788, "H").xp, XP, "a turn-in above the quest's level does not; the mined full XP stays")
  SAVED.collect.mined[788].lv = 9
  SAVED.collect.mined[788].plv = 9
  t.eq(DB.quest(788, "H").xp, 10, "the mined level also decides which turn-in was at full XP")
  -- a quest that scales (level -1) keeps its level and its XP
  local scaling
  for _, id in ipairs(DB.questIds()) do
    local s = DB.quest(id, "A")
    if s and s.level == -1 then scaling = s break end
  end
  if t.ok(scaling ~= nil, "the data has a quest that scales") then
    SAVED = { collect = { mined = { [scaling.id] = { t = scaling.name, lv = 30, xp = 12345, plv = 20, build = BUILD } } } }
    DB.reset()
    local s = DB.quest(scaling.id, "A")
    t.ok(s.level == -1 and s.xp == scaling.xp, "a scaling quest: level and XP are left alone")
  end
  -- a quest the data lacks stays nil; odd tables never break DB.quest
  SAVED = { collect = { mined = { [99999999] = { t = "Not in the data" } } } }
  DB.reset()
  t.ok(DB.quest(99999999) == nil, "a mined reading for a quest not in the data gives no record")
  local function sameAsShipped(label)
    DB.reset()
    local ok, qq = pcall(DB.quest, 788, "H")
    t.ok(ok and qq and qq.name == "Cutting Teeth" and qq.src.name == shipped.src.name and qq.xp == shipped.xp, label)
  end
  SAVED = { collect = { mined = "x" } }; sameAsShipped("collect.mined not a table")
  SAVED = { collect = { mined = { [788] = "bad" } } }; sameAsShipped("a mined reading that is not a table")
  SAVED = { collect = { mined = { [788] = { t = 5, lv = "x", items = 7, choices = {}, tagName = 9, group = "3", obj = false,
    xp = "1", plv = {}, money = "2", rep = "yes" } } } }
  sameAsShipped("every mined field of the wrong type")
  SAVED = { collect = { mined = { ["788"] = { t = "Text key", lv = 2 } } } }
  DB.reset()
  t.eq(DB.quest(788, "H").name, "Text key", "a reading under a text key is still found")
end

-- ---- it only reads: no identifier that acts on a quest, no goto, no bit library ----------------------------------
do
  local f = assert(io.open(dir .. "/Mine.lua", "rb"))
  local source = f:read("*a")
  f:close()
  for _, bad in ipairs({ "AcceptQuest", "CompleteQuest", "GetQuestReward", "AbandonQuest", "SelectAvailableQuest",
    "SelectActiveQuest", "AddQuestWatch", "SetSuperTrackedQuestID", "QuestLogPushQuest", "goto", "bit", "bit32",
    "ShareQuest", "ConfirmAcceptQuest", "AcknowledgeAutoAcceptQuest", "SetAbandonQuest", "AddWorldQuestWatch" }) do
    t.ok(not source:find("%f[%w_]" .. bad .. "%f[^%w_]"), "Mine.lua does not name " .. bad)
  end
  -- (the check that each call is one the survey probes went with the survey, M1-055)
end

t.done("mine_mock")
