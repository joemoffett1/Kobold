-- Consider: which "quests to consider" rows still matter to a character, and their words (notes/consider.md).
-- Run: luajit tests/lua/consider_test.lua KoboldsCandle
-- Every name, id and place here is made up for the test; none is a game fact.
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir(), { "Consider" }, true)
local C = NS.Consider
local check, eq = F.check, F.eq

check(type(C) == "table" and type(C.rows) == "function" and type(C.forQuest) == "function", "module loaded")
eq(#C.rows("m1", { side = "A" }), 0, "no data: no rows, no error")
eq(#C.forQuest(1, { side = "A" }), 0, "no data: forQuest empty")

-- quests: 1..3 the area's (hub near Camp Leader), 10 the exception, 20 needs 21 (another zone), 30/31 sent back,
-- 40 has lead-in 41 elsewhere, 50 a class quest exception (class 8 only), 60 Horde only, 70 note, 80/81 any-of
local quests = {
  ["1"] = { name = "Field Work", level = 12 }, ["2"] = { name = "Field Pests", level = 13 },
  ["3"] = { name = "Field Hunt", level = 14 },
  ["10"] = { name = "Lost Lamb", level = 13, minLevel = 9 },
  ["20"] = { name = "Second Letter", level = 15 }, ["21"] = { name = "First Letter", level = 14 },
  ["30"] = { name = "Scout the Ridge", level = 20 }, ["31"] = { name = "Back to the Ridge", level = 21 },
  ["40"] = { name = "Camp Duty", level = 25 }, ["41"] = { name = "Report to Camp", level = 24 },
  ["50"] = { name = "Arcane Notes", level = 13, classes = { 8 } },
  ["60"] = { name = "Horde Errand", level = 13, side = "H" },
  ["70"] = { name = "Odd Stone", level = 30 },
  ["80"] = { name = "Either Path", level = 18 }, ["81"] = { name = "Path One", level = 17 },
  ["82"] = { name = "Path Two", level = 17 },
  ["90"] = { name = "Far Future", level = 40, minLevel = 35 },
}
local rows = {
  { id = "m1:also:10:1", kind = "also", zone = "m1", quests = { 10 }, other = { 1, 2, 3 }, level = 13,
    origin = "derived", place = { map = 1, x = 40.2, y = 22.6, r = 3 },
    hub = { name = "near Camp Leader", who = "Camp Leader", x = 55, y = 30 },
    from = { map = 1, x = 60.4, y = 19.2, who = "Old Farmer" } },
  { id = "m1:also:50:1", kind = "also", zone = "m1", quests = { 50 }, other = { 1, 2 }, level = 13,
    origin = "derived", hub = { who = "Camp Leader" }, from = { zone = "m9", name = "Big City", who = "Teacher" } },
  { id = "m1:also:60:1", kind = "also", zone = "m1", quests = { 60 }, other = { 1, 2 }, level = 13, origin = "derived",
    hub = { who = "Camp Leader" }, from = { zone = "m9", name = "Big City" } },
  { id = "m1:also:90:1", kind = "also", zone = "m1", quests = { 90 }, other = { 1, 2 }, level = 40, origin = "derived",
    hub = { who = "Camp Leader" }, from = { map = 1, x = 10, y = 10, who = "Sage" } },
  { id = "m1:before:20:21", kind = "before", zone = "m1", quests = { 20 }, other = { 21 }, any = false,
    from = { zone = "m2", name = "Other Vale" }, froms = { { zone = "m2", name = "Other Vale" } }, level = 15,
    origin = "derived" },
  { id = "m1:before:80:81-82", kind = "before", zone = "m1", quests = { 80 }, other = { 81, 82 }, any = true,
    froms = { { zone = "m2", name = "Other Vale" }, { zone = "m3", name = "Third Hills" } }, level = 18,
    origin = "derived" },
  { id = "m1:back:30:31", kind = "back", zone = "m1", quests = { 30, 31 }, other = {}, level = 21, origin = "derived",
    place = { map = 1, x = 70, y = 70 }, ender = { map = 1, x = 50, y = 40, who = "Ridge Captain", far = 36 } },
  { id = "m1:crumb:40:41", kind = "crumb", zone = "m1", quests = { 40 }, other = { 41 }, level = 25, origin = "derived",
    from = { zone = "m2", name = "Other Vale", who = "Herald" } },
  { id = "m1:note:70", kind = "note", zone = "m1", quests = { 70 }, other = {}, level = 30, origin = "owner",
    text = "A written note about Odd Stone." },
}
C.setData({ quests = { A = quests, H = quests }, A = { m1 = rows }, H = { m1 = { rows[3] } } })

local function ids(list)
  local t = {}
  for _, r in ipairs(list) do t[#t + 1] = r.id end
  return table.concat(t, " ")
end
local function byId(list, id) for _, r in ipairs(list) do if r.id == id then return r end end end

-- a fresh Mage, level 13, nothing done
local env = { side = "A", class = 8, level = 13, done = {}, log = {}, mark = {}, soon = 3 }
local all = C.rows("m1", env)
eq(ids(all), "m1:also:10:1 m1:also:50:1 m1:also:90:1 m1:before:20:21 m1:before:80:81-82 m1:back:30:31 m1:crumb:40:41 m1:note:70",
  "every row but the Horde one, in the data's order")

-- words, and the quests each names (for links)
local r = byId(all, "m1:also:10:1")
eq(r.text, "Lost Lamb (from Old Farmer (60, 19)) is done where 3 quests from near Camp Leader are (40, 23): Field Work, Field Pests, Field Hunt.", "also words")
eq(table.concat(r.quests, ","), "10,1,2,3", "also names the exception, then the area's quests")
eq(r.subject, 10, "subject")
eq(byId(all, "m1:also:50:1").text, "Arcane Notes (picked up in Big City from Teacher) is done where 2 quests from near Camp Leader are: Field Work, Field Pests.", "also from another zone")
eq(byId(all, "m1:before:20:21").text, "Second Letter needs First Letter (Other Vale) first: a quest from another zone, not a lead-in.", "before words")
eq(byId(all, "m1:before:80:81-82").text, "Either Path needs one of Path One (Other Vale), Path Two (Third Hills) first: a quest from another zone, not a lead-in.", "before, any of")
eq(byId(all, "m1:back:30:31").text, "Scout the Ridge and Back to the Ridge are done at the same place (70, 70); Scout the Ridge is turned in 36 map units away (Ridge Captain), and Back to the Ridge needs it first.", "back words")
eq(byId(all, "m1:crumb:40:41").text, "Report to Camp (in Other Vale) leads to Camp Duty here, and is lost once Camp Duty is taken.", "crumb words")
eq(table.concat(byId(all, "m1:crumb:40:41").quests, ","), "41,40", "crumb names the lead-in first")
eq(byId(all, "m1:note:70").text, "A written note about Odd Stone.", "note keeps its text")
eq(byId(all, "m1:note:70").origin, "owner", "note origin")

-- dimming: far above (minLevel 35 > 13 + 3) dimmed, not hidden; grey only with the game's grey range
check(byId(all, "m1:also:90:1").dim == true, "far above: dimmed")
check(byId(all, "m1:also:10:1").dim == nil, "near level: not dimmed")
check(byId(all, "m1:also:10:1", nil) ~= nil, "dimmed rows stay")
local hi = C.rows("m1", { side = "A", class = 8, level = 30, done = {} })
check(byId(hi, "m1:also:10:1").dim == nil, "no grey range from the game: nothing dimmed below")
hi = C.rows("m1", { side = "A", class = 8, level = 30, trivial = 8, done = {} })
check(byId(hi, "m1:also:10:1").dim == true, "below the grey range: dimmed")
check(byId(hi, "m1:note:70").dim == nil, "at level: not dimmed")
check(byId(C.rows("m1", { side = "A" }), "m1:also:90:1").dim == nil, "level not known: nothing dimmed")

-- class and side
local war = C.rows("m1", { side = "A", class = 1, level = 13, done = {} })
check(byId(war, "m1:also:50:1") == nil, "a class quest is gone for another class")
check(byId(C.rows("m1", { side = "A", level = 13 }), "m1:also:50:1") ~= nil, "class not known: kept")
eq(ids(C.rows("m1", { side = "H", class = 1 })), "m1:also:60:1", "the Horde view reads its own rows")
check(byId(C.rows("m1", { side = "A", race = 2, level = 13 }), "m1:also:10:1") ~= nil, "no race set: kept")
quests["10"].races = { 1, 3 }
check(byId(C.rows("m1", { side = "A", race = 2 }), "m1:also:10:1") == nil, "a race the quest is not for: gone")
check(byId(C.rows("m1", { side = "A", race = 1 }), "m1:also:10:1") ~= nil, "a race it is for: kept")
quests["10"].races = nil

-- also: exception done, in the log, or marked done; area all done
local function with(t) local e = { side = "A", class = 8, level = 13, done = {}, log = {}, mark = {} }
  for k, v in pairs(t) do e[k] = v end return e end
check(byId(C.rows("m1", with({ done = { [10] = true } })), "m1:also:10:1") == nil, "exception done: gone")
check(byId(C.rows("m1", with({ mark = { [10] = "done" } })), "m1:also:10:1") == nil, "exception marked done: gone")
check(byId(C.rows("m1", with({ mark = { [10] = "ignore" } })), "m1:also:10:1") ~= nil, "an ignore mark hides nothing")
check(byId(C.rows("m1", with({ log = { [10] = "active" } })), "m1:also:10:1") == nil, "exception in the log: gone")
check(byId(C.rows("m1", with({ done = { [1] = true, [2] = true } })), "m1:also:10:1") ~= nil, "one area quest left: kept")
check(byId(C.rows("m1", with({ done = { [1] = true, [2] = true, [3] = true } })), "m1:also:10:1") == nil,
  "every area quest done: gone")
check(byId(C.rows("m1", with({ done = { ["10"] = true } })), "m1:also:10:1") == nil, "string keys in env.done read too")

-- before: gone once the prerequisite is done; any-of: once one is done
check(byId(C.rows("m1", with({ done = { [21] = true } })), "m1:before:20:21") == nil, "prerequisite done: gone")
check(byId(C.rows("m1", with({ done = { [20] = true } })), "m1:before:20:21") == nil, "quest itself done: gone")
check(byId(C.rows("m1", with({ log = { [21] = "active" } })), "m1:before:20:21") ~= nil, "prerequisite only taken: kept")
check(byId(C.rows("m1", with({ done = { [82] = true } })), "m1:before:80:81-82") == nil, "one of any-of done: gone")

-- back: gone once the first or the second is done
check(byId(C.rows("m1", with({ done = { [30] = true } })), "m1:back:30:31") == nil, "first done: gone")
check(byId(C.rows("m1", with({ done = { [31] = true } })), "m1:back:30:31") == nil, "second done: gone")
check(byId(C.rows("m1", with({ log = { [30] = "active" } })), "m1:back:30:31") ~= nil, "first in the log: kept")

-- crumb: gone once the destination is taken or the lead-in is done or taken
check(byId(C.rows("m1", with({ log = { [40] = "active" } })), "m1:crumb:40:41") == nil, "destination taken: gone")
check(byId(C.rows("m1", with({ done = { [41] = true } })), "m1:crumb:40:41") == nil, "lead-in done: gone")
check(byId(C.rows("m1", with({ log = { [41] = "active" } })), "m1:crumb:40:41") == nil, "lead-in in the log: gone")

-- note: gone once its quest is done
check(byId(C.rows("m1", with({ done = { [70] = true } })), "m1:note:70") == nil, "note's quest done: gone")

-- forQuest: every row naming the quest, as subject or other
eq(ids(C.forQuest(1, env)), "m1:also:10:1 m1:also:50:1 m1:also:90:1", "an area quest is named by three rows")
eq(ids(C.forQuest(21, env)), "m1:before:20:21", "a prerequisite finds its row")
eq(ids(C.forQuest("41", env)), "m1:crumb:40:41", "a string id works")
eq(#C.forQuest(999, env), 0, "a quest no row names")
eq(#C.forQuest(21, with({ done = { [21] = true } })), 0, "forQuest filters the same way")
eq(#C.rows("nope", env), 0, "unknown zone: no rows")

-- the packed data is read when nothing was set
C.setData(nil)
NS.DataConsider = { quests = { A = quests }, A = { m1 = { rows[9] } } }
eq(ids(C.rows("m1", { side = "A" })), "m1:note:70", "NS.DataConsider read when no table was set")
eq(ids(C.rows("m1", nil)), "m1:note:70", "no env: the Alliance view, nothing hidden")

F.finish("consider_test")
