-- needs: kobold-db
-- The dungeon a quest is done in: Model.dungeonOf, the one rule (owner in game, 2026-12-14, on "The Grave Knight":
-- "The grave knight quest is a quest in city of dalaran which is a new dungeon. The game doesn't know where that is
-- and this also isn't showing as a dungeon quest like it should"; notes/dungeon-quests.md). On the REAL data (Kobold
-- DB, with its Compendium part for what is hidden), what these checks hold:
--   * the answer key: 40 quests written by hand (dungeon and raid quests, the new Forever dungeons, quests filed under
--     a dungeon that are done outside, outdoor elite quests, quests given next to a dungeon's door, the tag alone,
--     closed raids) give the dungeon, its kind, the signal and the entrance written here, or nothing;
--   * the totals stay in a band (a data rebuild that moves them a lot is worth a look);
--   * the quest page's words (Box.objectiveWhere, Box.dungeonBlock): "In the dungeon City of Dalaran", the entrance
--     with its pin, "Its entrance is not in the data yet." for a dungeon without one; never "Place not known";
--   * the map (Marks.spotsOf): one mark at the entrance, kind "dungeon", on the entrance's map only, none when the
--     quest is ready, none on a neighbour's map outside the picture, its hover lines;
--   * Model.SEEN_ENTRANCES (the owner's readings) replaces the data's entrance.
--   luajit tests/lua/dungeonof_test.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local kdb = dofile(here .. "kdb.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(got, want, name)
  return check(got == want, name .. " (got " .. string.format("%q", tostring(got)) .. ", wanted " .. string.format("%q", tostring(want)) .. ")")
end

local okLoad, why = kdb.load()
if not okLoad then io.stdout:write("dungeonof_test: skipped, " .. tostring(why) .. "\n") os.exit(0) end
local okC = kdb.part("KoboldDB_Compendium")
check(okC, "the Compendium part loads (the closed raids are hidden by it)")

KoboldsCandleNS = nil
for _, f in ipairs({ "DB", "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View", "Box", "Marks" }) do
  local chunk, err = loadfile(dir .. "/" .. f .. ".lua")
  if not chunk then io.stdout:write("FAIL load " .. f .. ": " .. tostring(err) .. "\n") os.exit(1) end
  chunk()
end
local NS = KoboldsCandleNS
local M, Box, Mk = NS.Model, NS.Box, NS.Marks
check(type(M.dungeonOf) == "function", "Model.dungeonOf is there")
M.clearCache()

-- the game's side of things a page needs (a stand-in env: Horde, level 33, the quest held and not done)
local function env(over)
  local e = { side = "H", race = 2, class = 1, level = 33, done = {}, log = {}, mark = {}, skill = {}, rep = {},
    tracked = {}, objectives = function() return {} end, mapInfo = function() return nil end }
  for k, v in pairs(over or {}) do e[k] = v end
  return e
end
local E = env()

-- ---------------------------------------------------------------- the answer keys
-- Three keys (fix round of the review, 2026-12-14: the first key was written from the data's own records, so it
-- checked the data against itself):
--   KEY      the builder's, from the data's records (the dungeon, its kind, the signal, the entrance map)
--   REVIEW   the independent reviewer's 43 quests and the six the review added (review-dungeon-quests.md, A1 and S3),
--            written from the original game: true = done in a dungeon, false = not
--   CLASSIC  20 more of the builder's, written from the original game itself (not from the data's fields)
-- DATA_MISS: true dungeon quests the rule cannot see because the data puts their target outdoors (Mad Magglish on The
-- Barrens, Techbot on Dun Morogh): unmarked, a data error to report to Kobold DB; a fix there flips the check.
local DAL = "City of Dalaran"
local KEY = {
  -- City of Dalaran, new in Forever: filed under it, tagged, Atrexis known only inside it; entrance in Alterac (1416)
  [96986] = { DAL, "dungeon", "zone+target", 1416 },     -- The Grave Knight (the owner's quest)
  [92456] = { DAL, "dungeon", "zone+target", 1416 },
  [92457] = { DAL, "dungeon", "zone+target", 1416 },
  -- the old dungeons
  [166] = { "The Deadmines", "dungeon", "zone+target", 1436 },
  [377] = { "The Stockade", "dungeon", "zone+target", 1453 },
  [914] = { "Wailing Caverns", "dungeon", "zone+target", 1413 },
  [971] = { "Blackfathom Deeps", "dungeon", "zone+target", 1440 },
  [1013] = { "Shadowfang Keep", "dungeon", "zone+target", 1421 },
  -- tagged dungeon, filed elsewhere, every objective inside one dungeon
  [1951] = { "Scarlet Monastery", "dungeon", "tag+target" },
  [1956] = { "Uldaman", "dungeon", "tag+target" },
  [4143] = { "Sunken Temple", "dungeon", "tag+target" },
  [7629] = { "Scholomance", "dungeon", "tag+target" },
  [84164] = { "Blackrock Spire", "dungeon", "tag+target" },   -- Just Compensation, Beaststalker (both pieces drop only there)
  [95924] = { "The Shaper's Terrace", "dungeon", "tag+target", 1449 },
  [95925] = { "The Shaper's Terrace", "dungeon", "tag+target", 1449 },
  -- a raid open in Forever
  [7635] = { "Onyxia's Lair", "raid", "tag+target" },     -- A Proper String
  [7509] = false,    -- The Forging of Quel'Serrar: done in Onyxia's Lair, but its blade has no source in the data and
                     -- its hand-in stands in Dire Maul: the rule cannot see it (a limit, not a guess)
  -- the other new Forever dungeons
  [95775] = { "The Drowned City", "dungeon", "zone+target", 1434 },
  [92065] = { "Blackmaw Hold", "dungeon", "zone+target", 1447 },
  [92401] = { "Ruins of Lordaeron", "dungeon", "zone+area", 1458 },   -- "Investigate ... in the Ruins": an area objective
  [95262] = { "Alcaz Prison", "dungeon", "zone+target", 1445 },
  [95646] = { "Excavation Site: Wetlands", "dungeon", "zone+target", 1437 },
  [94968] = { "Krol'dok Stronghold", "dungeon", "zone+target", 2548 },
  [96395] = { "The Hall of Thanes", "dungeon", "zone+target", 1455 },
  -- the hand-in or the escort's giver inside, no objective with a place
  [2904] = { "Gnomeregan", "dungeon", "zone+giver" },        -- A Fine Mess (escort Kernobee)
  [7631] = { "Dire Maul", "dungeon", "tag+target" },          -- on a second floor's map (235 to 240)
  -- filed under a dungeon but done outside it, or nothing says so: left unmarked
  [2842] = false,    -- Chief Engineer Scooty (Gnomeregan's file, no tag, no target)
  [4765] = false,    -- Delivery to Ridgewell (Blackrock Spire's file, no tag)
  [1051] = false,    -- Vorrel's Revenge (Scarlet Monastery's file, tagged elite, target outside)
  [93604] = false,   -- Agamaggan's Blood
  [94973] = false,   -- Krol'dok Moulding (crafting, no tag, no target)
  [4361] = false,    -- The Bearer of Bad News (given inside Blackrock Depths, handed in at Orgrimmar)
  [2280] = false,    -- The Platinum Discs, Horde (take them to Thunder Bluff) ...
  [2279] = false,    -- ... and its Alliance twin: the pair agrees
  -- the tag alone, naming no one instance: left unmarked
  [373] = false,     -- The Unsent Letter (tagged dungeon, filed under Stormwind)
  [84147] = false,   -- An Earnest Proposition (tier-0.5 hand-in)
  [8316] = false,    -- Armaments of War (tagged raid, Silithus)
  [6582] = false,    -- Test of Skulls, Scryer (tagged raid, Dustwallow)
  [84163] = false,   -- Just Compensation, Wildheart (its pieces drop in two dungeons)
  [1442] = false,    -- Seeking the Kor Gem (tagged, its target inside Blackfathom Deeps AND outside)
  [1654] = false,    -- The Test of Righteousness (tagged, a target inside The Deadmines AND outside)
  -- a closed raid (Molten Core, hidden by the Compendium part)
  [6642] = false,
  -- outdoor quests, some elite, given next to a dungeon's door
  [504] = false,     -- Crushridge Warmongers (Alterac, near City of Dalaran)
  [500] = false,     -- Crushridge Bounty
  [505] = false,     -- Syndicate Assassins
  [494] = false,     -- Time To Strike (Hillsbrad)
  [496] = false,     -- Elixir of Suffering (Tarren Mill)
  [9] = false,       -- The Killing Fields (Westfall, near The Deadmines)
  [12] = false,      -- The People's Militia
  [1192] = false,    -- Indurium Ore (its target inside, no tag, filed outside)
}
local REVIEW = {
  [214] = true, [2040] = true, [1486] = true, [959] = true, [5728] = true, [1014] = true, [1200] = true, [391] = true,
  [2930] = true, [2904] = true, [1144] = true, [1053] = true, [3525] = true, [2770] = true, [7064] = true, [1446] = true,
  [4143] = true, [4263] = true, [4974] = true, [5384] = true, [5212] = true, [7461] = true, [166] = true, [96986] = true,
  [7463] = true, [7581] = true, [7631] = true,                                  -- the Dire Maul floors (review S2)
  [504] = false, [682] = false, [289] = false, [373] = false, [7490] = false, [5846] = false, [3374] = false,
  [4061] = false, [6822] = false, [8183] = false, [1740] = false,
  [704] = false, [709] = false, [6521] = false, [7068] = false, [2861] = false, [6981] = false, [1489] = false,
  [2923] = false, [4201] = false,                                               -- marked wrongly by the first rule
}
local CLASSIC = {
  [1199] = true,     -- Twilight Falls (Blackfathom Deeps' cultists)
  [2846] = true,     -- Tiara of the Deep (Hydromancer Velratha, Zul'Farrak)
  [2768] = true,     -- Divino-matic Rod (Sergeant Bly, Zul'Farrak)
  [1101] = true,     -- The Crone of the Kraul (Razorfen Kraul)
  [1102] = true,     -- A Vengeful Fate (Razorfen Kraul)
  [2922] = true,     -- Save Techbot's Brain! (Gnomeregan; DATA_MISS)
  [2928] = true,     -- Gyrodrillmatic Excavationators (Gnomeregan)
  [1487] = true,     -- Deviate Eradication (Wailing Caverns)
  [3341] = true,     -- Bring the End (Amnennar, Razorfen Downs)
  [5251] = true,     -- The Archivist (Stratholme)
  [5382] = true,     -- Doctor Theolen Krastinov, the Butcher (Scholomance)
  [4134] = true,     -- Lost Thunderbrew Recipe (Blackrock Depths)
  [3802] = true,     -- Dark Iron Legacy (Blackrock Depths)
  [4701] = true,     -- Put Her Down (Blackrock Spire)
  [7488] = true,     -- Lethtendris's Web (Dire Maul)
  [7441] = true,     -- Pusillin and the Elder Azj'Tordin (Dire Maul)
  [783] = false,     -- A Threat Within (Northshire)
  [176] = false,     -- WANTED: "Hogger" (Elwynn Forest)
  [155] = false,     -- The Defias Brotherhood, the traitor's escort (Westfall, before The Deadmines)
  [33] = false,      -- Wolves Across the Border (Elwynn Forest)
  [7] = false,       -- Kobold Camp Cleanup (Northshire)
  [15] = false,      -- Investigate Echo Ridge (Northshire)
  [46] = false,      -- Bounty on Murlocs (Elwynn Forest)
}
local DATA_MISS = { [959] = true, [2922] = true }
local nKey, nYes = 0, 0
for id, want in pairs(KEY) do
  nKey = nKey + 1
  local d = M.dungeonOf(id, E) or M.dungeonOf(id, env({ side = "A" }))
  if want == false then
    check(d == nil, "quest " .. id .. ": no dungeon (got " .. tostring(d and (d.name .. " " .. d.how)) .. ")")
  else
    nYes = nYes + 1
    if check(type(d) == "table", "quest " .. id .. ": a dungeon (" .. want[1] .. ")") then
      eq(d.name, want[1], "quest " .. id .. " name")
      eq(d.kind, want[2], "quest " .. id .. " kind")
      eq(d.how, want[3], "quest " .. id .. " signal")
      if want[4] then eq(d.entrance and d.entrance.map, want[4], "quest " .. id .. " entrance map") end
    end
  end
end
check(nKey >= 40 and nYes >= 20, "the builder's key has " .. nKey .. " quests, " .. nYes .. " in a dungeon")
local function score(keyT, label)
  local right, n = 0, 0
  for id, want in pairs(keyT) do
    n = n + 1
    local d = M.dungeonOf(id, E) or M.dungeonOf(id, env({ side = "A" }))
    local expect = want
    if DATA_MISS[id] then expect = false end
    if check((d ~= nil) == expect, label .. " quest " .. id .. ": " .. (expect and "a dungeon" or "none")
      .. " (got " .. tostring(d and (d.name .. " " .. d.how)) .. ")") then
      if (d ~= nil) == want then right = right + 1 end
    end
  end
  return right, n
end
local revRight, revN = score(REVIEW, "review key")
local claRight, claN = score(CLASSIC, "classic key")
check(revN >= 46 and claN >= 20, "the review key has " .. revN .. " quests, the classic key " .. claN)

-- the owner's quest, whole
local g = M.dungeonOf(96986, E)
eq(g and g.key, "d16544", "The Grave Knight: the instance's key")
eq(g and g.map, nil, "City of Dalaran has no map of its own in the data")
eq(g and g.entrance and g.entrance.zone, "m1416", "its entrance: Alterac Mountains")
check(g and g.entrance and math.abs(g.entrance.x - 8.46) < 0.01 and math.abs(g.entrance.y - 59.21) < 0.01,
  "its entrance: 8.46, 59.21 (the data's place)")
eq(g and g.entrance and g.entrance.seen, nil, "the data's entrance is not marked seen")
eq(M.entranceWords(g), "Entrance: Alterac Mountains ~8.5, 59.2", "the entrance in words, ~ (not seen in Forever)")
eq(M.dungeonWords(g), "City of Dalaran (dungeon)", "the dungeon in words")
eq(M.dungeonWords(M.dungeonOf(7635, E) or M.dungeonOf(7635, env({ side = "A" }))), "Onyxia's Lair (raid)", "a raid in words")
eq(M.dungeonOf(96986, env({ side = "A" })) and M.dungeonOf(96986, env({ side = "A" })).name, DAL, "the other side's view reads the same dungeon")
eq(M.dungeonOf(nil, E), nil, "no id: nothing")
eq(M.dungeonOf(999999999, E), nil, "an id the data does not know: nothing")

-- the totals (information; a band)
local marked, how, heldN = 0, {}, 0
for _, id in ipairs(NS.DB.questIds and NS.DB.questIds() or {}) do
  if not (NS.DB.notInGame and NS.DB.notInGame(id)) then
    heldN = heldN + 1
    local d = M.dungeonOf(id, E) or M.dungeonOf(id, env({ side = "A" }))
    if d then marked = marked + 1 how[d.how] = (how[d.how] or 0) + 1 end
  end
end
check(marked >= 250 and marked <= 380, "quests in a dungeon: " .. marked .. " of " .. heldN .. " (a band of 250 to 380)")
check((how["zone+target"] or 0) > 200 and (how["tag+target"] or 0) > 10 and (how["zone+giver"] or 0) > 10, "the main signals name quests")

-- ---------------------------------------------------------------- Model.SEEN_ENTRANCES: the owner's reading wins
M.SEEN_ENTRANCES["d16544"] = { map = 1416, x = 9, y = 60, seen = "2026-12-15" }
M.clearCache()
local s = M.dungeonOf(96986, E)
eq(s and s.entrance and s.entrance.x, 9, "a reading of the owner's replaces the data's entrance")
eq(s and s.entrance and s.entrance.seen, "2026-12-15", "and says when it was read")
eq(M.entranceWords(s), "Entrance: Alterac Mountains 9.0, 60.0", "a reading of the owner's shows without ~")
M.SEEN_ENTRANCES["d16544"] = nil
M.clearCache()
eq(M.dungeonOf(96986, E).entrance.x, 8.46, "removed: the data's entrance again")
-- a dungeon whose entrance the data lacks (a stand-in: the zone record without its entrance)
local realZone = NS.DB.zone
NS.DB.zone = function(key, side)
  local z = realZone(key, side)
  if key ~= "d16544" or type(z) ~= "table" then return z end
  local c = {} for k, v in pairs(z) do c[k] = v end
  c.entrance = nil
  return c
end
M.clearCache()
local noE = M.dungeonOf(96986, E)
check(noE and noE.entrance == nil, "no entrance in the data: none is made up")
eq(M.entranceWords(noE), nil, "no entrance: no entrance words")

-- ---------------------------------------------------------------- the quest page (Box)
local function placeTexts(id, e)
  local t = {}
  for _, w in ipairs(Box.objectiveWhere(id, e) or {}) do t[#t + 1] = tostring(w.text) end
  return table.concat(t, " | ")
end
local held = env({ log = { [96986] = "active" } })
local pt = placeTexts(96986, held)
check(pt:find("In the dungeon City of Dalaran", 1, true) ~= nil, "page, no entrance: the objective says the dungeon (" .. pt .. ")")
check(not pt:find("not known", 1, true), "page: never \"Place not known\" for a dungeon quest")
local b = Box.dungeonBlock(96986, held)
eq(b and b.name, "In the dungeon City of Dalaran", "page, no entrance: the block's words")
eq(b and b.place, "Its entrance is not in the data yet.", "page, no entrance: says so")
eq(b and b.pin, nil, "page, no entrance: no pin")
NS.DB.zone = realZone
M.clearCache()
NS.Pins = { add = function() return true end }
b = Box.dungeonBlock(96986, held)
eq(b and b.place, "Entrance: Alterac Mountains ~8.5, 59.2", "page: the entrance, ~ (the data's, not seen in Forever)")
check(b and b.pin and b.pin.map == 1416 and b.pin.kind == "objective" and b.pin.quest == 96986, "page: the entrance has a pin (Pin on map)")
eq(b and b.kind, "where", "page: drawn as the other places (a \"where\" block)")
local blocks = Box.boxBlocks(96986, held)
local at, objAt = nil, nil
for i, bl in ipairs(blocks) do
  if bl.kind == "where" and bl.role == "dungeon" then at = i end
  if bl.kind == "head" and bl.text == "Objective" then objAt = i end
end
check(at ~= nil, "page: the quest box carries the dungeon block")
check(at and objAt and at > objAt, "page: the dungeon block is under the objective")
eq(Box.dungeonBlock(504, held), nil, "page: an outdoor quest has no dungeon block")
NS.Pins = nil

-- ---------------------------------------------------------------- the map (Marks.spotsOf)
local q = NS.DB.quest(96986, "H")
local function entranceSpots(groups)
  local t = {}
  for _, gr in ipairs(groups or {}) do for _, p in ipairs(gr) do if p.entrance then t[#t + 1] = p end end end
  return t
end
local sp = entranceSpots(Mk.spotsOf(96986, q, held, 1416, { 1, 0.8, 0 }))
eq(#sp, 1, "map: one mark at the entrance on Alterac Mountains")
eq(sp[1] and sp[1].kind, "dungeon", "map: its kind is dungeon")
eq(sp[1] and sp[1].name, "Entrance of City of Dalaran", "map: its name")
check(sp[1] and sp[1].colour and sp[1].colour[2] == 0.8, "map: in the quest's colour")
eq(#entranceSpots(Mk.spotsOf(96986, q, held, 1424, nil)), 0, "map: none on Hillsbrad (the entrance is not there)")
eq(#entranceSpots(Mk.spotsOf(96986, q, env({ log = { [96986] = "ready" } }), 1416, nil)), 0, "map: none when ready to hand in")
local doneEnv = env({ log = { [96986] = "active" }, objectives = function(id)
  if id == 96986 then return { { text = "Atrexis the Grave Knight slain: 1/1", type = "monster", need = 1, have = 1, finished = true } } end
  return {}
end })
eq(#entranceSpots(Mk.spotsOf(96986, q, doneEnv, 1416, nil)), 0, "map: none when every objective is done (not yet ready)")
eq(#entranceSpots(Mk.spotsOf(96986, q, held, 1416, nil, { 50, 0, 100, 100 })), 0, "map: none on a neighbour when outside the picture")
eq(#entranceSpots(Mk.spotsOf(96986, q, held, 1416, nil, { 0, 50, 20, 70 })), 1, "map: carried to a neighbour inside the picture")
eq(#entranceSpots(Mk.spotsOf(504, NS.DB.quest(504, "H"), env({ log = { [504] = "active" } }), 1416, nil)), 0, "map: an outdoor quest gets no entrance mark")
local tip = Mk.spotTip(sp[1] or {}, held) or {}
local tipText = {}
for _, r in ipairs(tip) do tipText[#tipText + 1] = tostring(r.text) end
tipText = table.concat(tipText, " | ")
check(tipText:find("Entrance of City of Dalaran", 1, true) and tipText:find(Mk.ENTRANCE_NOTE, 1, true)
  and tipText:find(Mk.ENTRANCE_DATA, 1, true) and tipText:find("~8.5, 59.2", 1, true), "map: the hover names the door, says the objectives are inside, the data's place (" .. tipText .. ")")

io.stdout:write(string.format("dungeonof_test: %d checks, %d failed (quests in a dungeon: %d of %d; review key %d of %d right, classic key %d of %d)\n",
  pass + fail, fail, marked, heldN, revRight, revN, claRight, claN))
os.exit(fail == 0 and 0 or 1)
