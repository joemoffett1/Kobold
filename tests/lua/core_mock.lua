-- Core.lua against the stand-in client: saved shapes and repair, typed readers, /candle, events, start-up guard.
--   luajit tests/lua/core_mock.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = arg[1] or (here .. "../../KoboldsCandle")
local t = client.checker()

local function boot(db, without)
  client.install()
  for _, w in ipairs(without or {}) do client.without(w) end
  KoboldsCandleDB = db
  client.load(dir, { "Core.lua" })
  return KoboldsCandleNS
end
local function has(text) return client.said(text) ~= nil end

-- fresh install: every top-level shape of PLAN.md 3.6
local NS = boot(nil)
local db = KoboldsCandleDB
t.ok(type(db) == "table", "saved table created")
t.eq(db.v, 1, "v")
for _, k in ipairs({ "chars", "settings", "ui", "goals", "collect" }) do t.ok(type(db[k]) == "table", k .. " is a table") end
for _, k in ipairs({ "quests", "unknown", "npcs", "offers", "turnins", "explored", "taxi" }) do
  t.ok(type(db.collect[k]) == "table", "collect." .. k .. " is a table")
end
for _, k in ipairs({ "edges", "trails", "survey", "look" }) do
  t.ok(db.collect[k] == nil, "collect." .. k .. " is no longer made (M1-055)")
end

-- M1-055: the removed collecting's keys are dropped from a saved file that holds them; every kept key stays as it was
do
  local function deep(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = deep(x) end
    return o
  end
  local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, x in pairs(a) do if not same(x, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  local kept = {
    v = 1,
    chars = { ["Me-Realm"] = { side = "H", race = 8, class = 3, level = 20, done = "1,2,3", taxi = { [23] = true } } },
    settings = { tips = { on = false }, keys = { quest = true }, worldMap = { on = true }, candleMarks = "glyph" },
    ui = { size = { w = 900, h = 600 } },
    goals = { ["Me-Realm"] = { 788, 840 } },
    collect = {
      v = 1, build = 70938,
      quests = { [788] = { t = "Cutting Teeth", lv = 2, xp = 170 } },
      unknown = { [99001] = { t = "A Quest Nobody Listed", lv = 14 } },
      npcs = { ["n:3143"] = "Gornek;1411;45.2;12.3;Razor Hill" },
      offers = { "1700000000;n:3143;1411;788;" },
      turnins = { "1700000095;788;12;170;35;95" },
      explored = { [1411] = { "256;256;512;0;270341,270342" } },
      taxi = { [23] = "Orgrimmar;1414;55;42" },
      mined = { [788] = { t = "Cutting Teeth" } }, mine = { v = 1, done = 1 },
      minedMore = { [99001] = { t = "x" } }, mineMore = { v = 1 },
      said = { ["count"] = { at = 1, lines = { "Durotar: 1 / 2" } }, ["(errors)"] = { at = 2, lines = { "boom" } } },
      -- read by the workshop's import (kobold-db build/quests/import_collected.py): kept although nothing writes them
      edges = { ["1411>1413"] = 2 },
      trails = { [309] = "70938;19675;120;1411;45.2,12.3;46,13;47,14;48,15;49,16" },
    },
  }
  local dead = deep(kept)
  dead.collect.survey = { v = 1, at = 5, quests = {}, map = { v = 1 }, dungeon = { v = 1, looks = {} },
    keys = { since = 3 }, tips = { v = 1, lines = { "x" } }, faces = { v = 1 }, terrain = { v = 1, probes = {} } }
  dead.collect.look = { v = 4, skin = { "icon;a;b" } }
  dead.collect.wikiProbe = { v = 1, answers = { "x" } }
  dead.settings.collectChat = true
  local want = deep(kept)
  boot(dead)
  db = KoboldsCandleDB
  t.ok(db.collect.survey == nil and db.collect.look == nil and db.collect.wikiProbe == nil and db.settings.collectChat == nil,
    "clean-up: collect.survey, collect.look, collect.wikiProbe and settings.collectChat dropped")
  for _, part in ipairs({ "chars", "settings", "ui", "goals", "collect" }) do
    t.ok(same(db[part], want[part]), "clean-up: every kept key of " .. part .. " is untouched")
  end
  t.eq(db.collect.edges["1411>1413"], 2, "clean-up: collect.edges kept (the workshop's import reads it)")
  t.ok(type(db.collect.trails[309]) == "string", "clean-up: collect.trails kept (the workshop's import reads it)")
  local names = {}
  for part, keys in pairs(NS.DEAD_KEYS) do for _, k in ipairs(keys) do names[#names + 1] = part .. "." .. k end end
  table.sort(names)
  t.eq(table.concat(names, " "), "collect.look collect.survey collect.wikiProbe settings.collectChat",
    "the clean-up's list is exactly these four keys")
  NS = boot(nil)
  db = KoboldsCandleDB
end
t.ok(NS.loaded == true and NS.failed == false, "started cleanly")
t.ok(NS.settings() == db.settings, "settings() is the saved settings table")
t.ok(NS.saved() == db, "saved() returns the root")

-- corrupt and older tables heal
NS = boot({ v = "x", chars = 5, settings = "bad", ui = { size = 2 }, goals = { a = 3, ["Me-R"] = { 1, 2 } },
  collect = { quests = 3, turnins = { [1] = "a", [5] = "b", x = "c" } } })
db = KoboldsCandleDB
t.eq(db.v, 1, "bad v replaced")
t.ok(type(db.chars) == "table" and type(db.settings) == "table", "bad chars / settings replaced")
t.eq(db.ui.size, 2, "good ui kept")
t.ok(db.goals.a == nil and type(db.goals["Me-R"]) == "table", "bad goal dropped, good kept")
t.ok(type(db.collect.quests) == "table", "bad collect.quests replaced")
t.ok(#db.collect.turnins == 2 and db.collect.turnins[1] == "a" and db.collect.turnins[2] == "b"
  and db.collect.turnins.x == nil, "sparse turnins compacted")
t.ok(NS.failed == false, "a corrupt table does not fail the start")
NS = boot("garbage")
t.ok(type(KoboldsCandleDB) == "table" and KoboldsCandleDB.v == 1, "a string saved table is replaced")
NS = boot({ v = 7, chars = { ["A-B"] = { level = 3 }, bad = 4 } })
t.eq(KoboldsCandleDB.v, 7, "a newer version number is kept")
t.ok(KoboldsCandleDB.chars["A-B"].level == 3 and KoboldsCandleDB.chars.bad == nil, "chars entries checked")

-- typed readers
local r = { a = 5, b = "x", c = 500, d = 0 / 0, e = 2.5, f = math.huge }
t.eq(NS.rdNum(r, "a", 1), 5, "rdNum valid")
t.eq(NS.rdNum(r, "b", 1), 1, "rdNum wrong type -> default")
t.ok(r.b == nil, "rdNum removes a wrong type")
t.eq(NS.rdNum(r, "c", 1, 0, 100), 1, "rdNum out of range -> default")
t.ok(r.c == nil, "rdNum removes out of range")
t.eq(NS.rdNum(r, "d", 2), 2, "rdNum NaN -> default")
t.eq(NS.rdNum(r, "e", 3, nil, nil, true), 3, "rdNum whole wanted")
t.eq(NS.rdNum(r, "f", 4), 4, "rdNum infinity -> default")
t.eq(NS.rdNum(r, "zz", 9), 9, "rdNum absent -> default")
t.ok(r.zz == nil, "rdNum does not write a default")
t.eq(NS.rdNum(nil, "a", 3), 3, "rdNum on a non-table")
local e = { k = "y", j = "q", s = 4 }
t.eq(NS.rdEnum(e, "k", "x", { "x", "y" }), "y", "rdEnum array")
t.eq(NS.rdEnum(e, "j", "x", { x = true }), "x", "rdEnum set, bad value")
t.ok(e.j == nil, "rdEnum removes a bad value")
t.eq(NS.rdEnum(e, "s", "x", "notatable"), "x", "rdEnum with bad allowed list")
local b = { y = true, n = false, bad = 1 }
t.eq(NS.rdBool(b, "y", false), true, "rdBool true")
t.eq(NS.rdBool(b, "n", true), false, "rdBool false kept")
t.eq(NS.rdBool(b, "bad", true), true, "rdBool wrong type")
t.ok(b.bad == nil, "rdBool removes a wrong type")
local s = { a = "hello", b = 3, c = ("x"):rep(50) }
t.eq(NS.rdStr(s, "a", "d"), "hello", "rdStr valid")
t.eq(NS.rdStr(s, "b", "d"), "d", "rdStr wrong type")
t.eq(NS.rdStr(s, "c", "d", 10), "d", "rdStr too long")
local o = { bad = 3 }
local made = NS.rdObj(o, "new")
t.ok(type(made) == "table" and o.new == made, "rdObj stores a new table")
t.ok(NS.rdObj(o, "bad") == o.bad and type(o.bad) == "table", "rdObj replaces a non-table")
local given = {}
t.ok(NS.rdObj(o, "other", given) == given, "rdObj stores the given default")
t.ok(type(NS.rdObj(nil, "x")) == "table", "rdObj on a non-table")
local a = { list = { [1] = "a", [3] = "c", name = "n" }, ok = { 1, 2 }, str = "s" }
local fixed = NS.rdArr(a, "list")
t.ok(#fixed == 2 and fixed[2] == "c" and fixed.name == nil and a.list == fixed, "rdArr compacts")
t.ok(NS.rdArr(a, "ok") == a.ok, "rdArr keeps a good array")
t.ok(type(NS.rdArr(a, "str")) == "table" and #a.str == 0, "rdArr replaces a non-table")

-- /candle
local got = {}
NS.command("ping", function(rest, word) got.rest, got.word = rest, word end, "answers")
client.chat = {}
client.slash("PING  hello World ")
t.eq(got.rest, "hello World", "command gets the rest")
t.eq(got.word, "ping", "command word lower-cased")
client.chat = {}
client.slash("")
t.ok(has("/candle ping - answers") and has("/candle reset"), "/candle alone lists commands without a window")
client.chat = {}
client.slash("nope")
t.ok(has("unknown command \"nope\"") and has("/candle ping"), "unknown word answered with the list")
local toggled = 0
NS.toggleWindow = function() toggled = toggled + 1 end
client.chat = {}
client.slash("   ")
t.eq(toggled, 1, "/candle alone toggles the window when one is defined")
t.eq(#client.chat, 0, "no list printed when the window opens")
client.slash("help")
t.ok(has("/candle - open or close the window"), "help mentions the window")
NS.toggleWindow = function() error("broken window") end
client.chat = {}
client.slash("")
t.ok(has("could not open"), "a failing window is reported")
NS.toggleWindow = nil
NS.command("boom", function() error("kaboom") end, "fails")
client.chat = {}
client.slash("boom")
t.ok(has("/candle boom failed") and has("kaboom"), "a failing command is reported, not raised")
t.eq(SLASH_KOBOLDSCANDLE1, "/candle", "slash name")

-- what a command says is kept under collect.said (newest 40, replaced when typed again)
do
  NS.command("tell", function(rest) NS.print("one " .. rest) NS.print("two") end, "says two lines")
  NS.command("quiet", function() end, "says nothing")
  client.slash("tell  Status ")
  local said = KoboldsCandleDB.collect.said
  local e = type(said) == "table" and said["tell status"]
  t.ok(type(e) == "table" and #e.lines == 2 and e.lines[1] == "one Status" and e.lines[2] == "two",
    "a command's lines are saved under collect.said")
  t.ok(type(e) == "table" and type(e.at) == "number", "with the time")
  client.slash("quiet")
  t.ok(said["quiet"] == nil, "a command that says nothing saves nothing")
  NS.print("outside a command")
  t.eq(#said["tell status"].lines, 2, "a line printed outside a command is not added")
  client.slash("boom")
  t.ok(type(said["boom"]) == "table" and tostring(said["boom"].lines[#said["boom"].lines]):find("failed", 1, true),
    "a failing command's line is saved")
  client.slash("tell status")
  t.eq(#said["tell status"].lines, 2, "typed again: replaced, not appended")
  for i = 1, 60 do client.slash("tell n" .. i) end
  local n = 0
  for _ in pairs(said) do n = n + 1 end
  t.ok(n <= 40, "at most 40 commands kept (" .. n .. ")")
  t.ok(type(said["tell n60"]) == "table", "the newest is kept")
  -- K12 (review wave B): a run that prints nothing removes that key's stale entry; a line is capped at 600
  local loud = true
  NS.command("maybe", function() if loud then NS.print("said once") end end, "says something, then nothing")
  client.slash("maybe")
  t.ok(type(said["maybe"]) == "table", "K12: the first run's lines are saved")
  loud = false
  client.slash("maybe")
  t.ok(said["maybe"] == nil, "K12: a later run that prints nothing removes the stale entry")
  NS.command("long", function() NS.print(("x"):rep(2000)) end, "one long line")
  client.slash("long")
  local ll = said["long"] and said["long"].lines[1]
  t.ok(type(ll) == "string" and #ll <= 600, "K12: a recorded line is capped at 600 characters (" .. tostring(ll and #ll) .. ")")
end

-- character key
t.eq(NS.charKey(), "Testtroll-Stand In", "charKey")

-- events
local seen = {}
t.ok(NS.on("QUEST_ACCEPTED", function(ev, id) seen[#seen + 1] = ev .. ":" .. tostring(id) end), "event registered")
t.ok(NS.on("QUEST_ACCEPTED", function() error("handler broke") end), "second handler")
t.ok(NS.on("QUEST_ACCEPTED", function(_, id) seen[#seen + 1] = "third:" .. id end), "third handler")
client.chat = {}
client.fire("QUEST_ACCEPTED", 840)
client.fire("QUEST_ACCEPTED", 841)
t.ok(seen[1] == "QUEST_ACCEPTED:840" and seen[2] == "third:840" and seen[4] == "third:841", "handlers run in order, past an error")
local errLines = 0
for _, l in ipairs(client.chat) do if l:find("handler broke", 1, true) then errLines = errLines + 1 end end
t.eq(errLines, 1, "a handler error is printed once")
t.eq(NS.on("NOT_A_REAL_EVENT", function() end), false, "an unknown event is refused, not raised")
t.ok(NS.refusedEvents.NOT_A_REAL_EVENT ~= nil, "refused event recorded")
t.ok(NS.after(1, function() got.timer = true end) == true, "after scheduled")
client.tick(2)
t.ok(got.timer == true, "after ran")

-- start-up guard: one line offering /candle reset, the other start functions still run
client.install()
KoboldsCandleDB = nil
assert(loadfile(dir .. "/Core.lua"))("KoboldsCandle", {})
NS = KoboldsCandleNS
local ran = {}
NS.onStart(function() error("start broke") end)
NS.onStart(function() ran.second = true end)
NS.onStart(function() error("second break") end)
client.fire("ADDON_LOADED", "SomeOtherAddon")
t.ok(NS.loaded == false, "another addon's ADDON_LOADED does not start Candle")
client.fire("ADDON_LOADED", "KoboldsCandle")
local resetLines = 0
for _, l in ipairs(client.chat) do if l:find("/candle reset", 1, true) then resetLines = resetLines + 1 end end
t.eq(resetLines, 1, "a failed start prints one line offering /candle reset")
t.ok(type(NS.failed) == "string" and NS.failed:find("start broke", 1, true), "NS.failed holds the first error")
t.ok(ran.second == true, "later start functions still run")
NS.onStart(function() ran.late = true end)
t.ok(ran.late == true, "onStart after load runs at once")

-- /candle reset
KoboldsCandleDB.settings.x = 1
KoboldsCandleDB.chars["Me-R"] = { level = 5 }
client.slash("reset")
t.ok(KoboldsCandleDB.settings.x == nil and KoboldsCandleDB.chars["Me-R"].level == 5, "reset clears settings, keeps chars")
client.chat = {}
client.slash("reset all")
t.ok(KoboldsCandleDB.chars["Me-R"] ~= nil and has("reset all yes"), "reset all asks first")
client.slash("reset all yes")
t.ok(next(KoboldsCandleDB.chars) == nil and KoboldsCandleDB.v == 1, "reset all yes clears everything")
-- K1 (review wave B): NS.onReset(fn) runs fn after the settings were replaced, so files loaded later (Keys)
-- can act on the new settings; a failing hook is said, not raised, and the others still run
do
  local calls = {}
  t.ok(type(NS.onReset) == "function", "K1: NS.onReset exists")
  if type(NS.onReset) == "function" then
    NS.onReset(function(what) calls[#calls + 1] = { what = what, settings = KoboldsCandleDB.settings } end)
    NS.onReset(function() error("hook broke") end)
    NS.onReset(function(what) calls[#calls + 1] = { what = what .. "!" } end)
  end
  KoboldsCandleDB.settings.keys = { map = true }
  client.chat = {}
  client.slash("reset")
  t.ok(#calls == 2 and calls[1].what == "settings" and calls[2].what == "settings!", "K1: every hook runs after /candle reset")
  t.ok(calls[1] and calls[1].settings == KoboldsCandleDB.settings and calls[1].settings.keys == nil,
    "K1: a hook sees the new, empty settings")
  t.ok(has("hook broke"), "K1: a failing hook is said")
  calls = {}
  client.slash("reset all")
  t.eq(#calls, 0, "K1: reset all (the question) runs no hook")
  client.slash("reset all yes")
  t.ok(#calls == 2 and calls[1].what == "all", "K1: reset all yes runs the hooks too")
end

-- missing pieces of the client degrade
NS = boot(nil, { "CreateFrame" })
t.eq(NS.on("QUEST_ACCEPTED", function() end), false, "no CreateFrame: on() says false")
NS.start()
t.ok(NS.loaded == true and type(KoboldsCandleDB) == "table", "manual start without an event frame")
NS = boot(nil, { "C_Timer" })
t.eq(NS.after(1, function() end), false, "no C_Timer: after() says false")
NS = boot(nil, { "UnitName" })
t.ok(NS.charKey() == nil, "no UnitName: charKey nil")
NS = boot(nil, { "GetRealmName" })
t.ok(NS.charKey() == nil, "no realm: charKey nil")
NS = boot(nil, { "DEFAULT_CHAT_FRAME" })
client.chat = {}
NS.print("to print")
t.ok(has("to print"), "print falls back to print()")
NS = boot(nil, { "SlashCmdList" })
t.ok(NS.loaded == true, "no SlashCmdList: still loads")

t.done("core_mock")
