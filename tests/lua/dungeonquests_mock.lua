-- Quest marks inside a dungeon (ticket P2-054): Dungeon.questPlaces / questLeftOut / questBosses, the dungeon branch
-- of the ONE marks model (Marks.build with opts.dungeon, Marks.bossQuests), the quest box's "Inside the dungeon"
-- lines, the window drawing the model on a dungeon's map, and one hover text for a quest mark and a boss mark on
-- the same spot. The whole addon in .toc order on the shared stand-in client, with the real KoboldDB_Maps and
-- KoboldDB_Quests of the workshop beside this repo. A check follows the data. Nothing here was seen in game.
--   luajit tests/lua/dungeonquests_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- Ragefire Chasm (zone m213, a Horde dungeon; the stand-in's character is a Horde hunter):
--   5722 Searching for the Lost Satchel   handed to Maur Grimtotem, who stands inside
--   5724 Returning the Lost Satchel       given by Maur Grimtotem
--   5728 Hidden Enemies                   wants Jergosh the Invoker and Bazzalan (both bosses)
--   5761 Slaying the Beast                wants Taragaman the Hungerer
--   5723 Testing an Enemy's Strength      wants Ragefire Troggs and Shamans: more than 8 places each, left out
-- The Hall of Thanes (zone d16919, new in Forever): 96395 An Ancient Grudge wants the boss of encounter 3493.
local S = client.defaultState()
S.log = {
  { header = true, title = "Ragefire Chasm" },
  { id = 5722, title = "Searching for the Lost Satchel", level = 16 },
  { id = 5728, title = "Hidden Enemies", level = 16 },
  { id = 5761, title = "Slaying the Beast", level = 16 },
  { id = 5723, title = "Testing an Enemy's Strength", level = 15 },
  { header = true, title = "The Hall of Thanes" },
  { id = 96395, title = "An Ancient Grudge", level = 60 },
}
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, D, DB, Mk, WM, Box = NS.Window, NS.Dungeon, NS.DB, NS.Marks, NS.WorldMap, NS.Box

if not ok(type(DB.dungeonQuests) == "function" and DB.dungeonQuests(389) ~= nil and DB.dungeonQuestFloorSpots(389, 1) ~= nil,
  "the data folder KoboldDB_Maps beside this repo has the quest places inside the dungeons") then
  t.done("dungeonquests_mock")
  return
end
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
local function has(s, word) return type(s) == "string" and s:find(word, 1, true) ~= nil end
local function tipOf(rows)
  local out = {}
  for i, r in ipairs(rows or {}) do out[i] = r.text end
  return table.concat(out, " | ")
end
-- an env of our own: the character's, with the log, the tracked set and nothing else changed
local base = W.env()
local function envWith(log, tracked)
  local e = {}
  for k, v in pairs(base) do e[k] = v end
  e.log, e.tracked = log, tracked
  return e
end
local ALL = {}
for _, l in ipairs(Mk.LAYERS) do ALL[l.key] = true end
local function layersBut(...)
  local out = {}
  for k in pairs(ALL) do out[k] = true end
  for _, k in ipairs({ ... }) do out[k] = false end
  return out
end
local function giverWith(model, id)
  for _, g in ipairs(model.givers) do
    for _, q in ipairs(g.ids) do if q == id then return g end end
  end
end
local function spotsOf(model, id)
  local out = {}
  for _, s in ipairs(model.spots) do if s.quest == id then out[#out + 1] = s end end
  return out
end

-- ---- where the places fall (Dungeon.questPlaces), against the data, for every original dungeon -----------------------
do
  local bad, quests, placed, unsure, offNow, leftOut = {}, 0, 0, 0, 0, 0
  for _, a in ipairs(D.ART) do
    local rec, fit = DB.dungeonQuests(a.id), D.floorFit(a.id)
    if rec then
      -- what the data says: per quest, role and thing, how many of its places each of Candle's floors holds
      local want = {}                                           -- [floor] = { [quest .. role .. key] = n }
      for i = 1, #a.floors do want[i] = {} end
      for id, list in pairs(rec.quests) do
        quests = quests + 1
        for _, mark in ipairs(list) do
          if mark.thing.leftOut then leftOut = leftOut + 1 end
          for _, p in ipairs(mark.thing.places) do
            local info = D.floorsOfPlace(fit, p)
            placed = placed + 1
            if info.offMap then offNow = offNow + 1 elseif info.unsure then unsure = unsure + 1 end
            for _, i in ipairs(info.floors) do
              local k = id .. mark.role .. mark.thing.key
              want[i][k] = (want[i][k] or 0) + 1
            end
          end
        end
      end
      for i = 1, #a.floors do
        local qp = D.questPlaces(D.artMap(a.key, i))
        local got = {}
        for id, list in pairs(qp and qp.quests or {}) do
          for _, e in ipairs(list) do
            if #e.spots > 0 then got[id .. e.role .. e.key] = #e.spots end
            if e.leftOut and #e.spots > 0 then bad[#bad + 1] = a.name .. ": a left-out thing has a spot" end
            for _, s in ipairs(e.spots) do
              if not (s.x >= 0 and s.x <= 100 and s.y >= 0 and s.y <= 100) then bad[#bad + 1] = a.name .. ": a spot off the picture" end
              if (s.floorUnsure == true) ~= (#s.floors > 1) then bad[#bad + 1] = a.name .. ": unsure flag" end
            end
          end
        end
        for k, n in pairs(want[i]) do if got[k] ~= n then bad[#bad + 1] = a.name .. " floor " .. i .. ": " .. k end end
        for k in pairs(got) do if not want[i][k] then bad[#bad + 1] = a.name .. " floor " .. i .. ": extra " .. k end end
      end
    end
  end
  ok(#bad == 0, "every quest place of every original dungeon is on each floor the data gives it, and on no other ("
    .. quests .. " quests, " .. placed .. " places of quest roles, " .. unsure .. " with a floor that is not certain, " .. offNow
    .. " off the painted pictures): " .. table.concat(bad, "; ", 1, math.min(#bad, 5)))
  ok(leftOut > 0 and unsure > 0 and offNow > 0, "the data has left-out things, uncertain floors and places off the pictures (" .. leftOut .. " left out)")
  ok(D.questPlaces(nil) == nil and D.questPlaces({}) == nil and D.questPlaces({ art = "nonsense" }) == nil
    and D.questPlaces(D.artMap("t3065")) == nil, "no quest place for nothing, nonsense, or a new dungeon's map")
end

-- ---- the model: Ragefire Chasm ------------------------------------------------------------------------------------
local RFC = D.questPlaces(D.artMap("ragefire", 1))
do
  -- nothing in the log: the giver inside
  local env = envWith({}, nil)
  local m = Mk.build("m213", env, { layers = ALL, dungeon = RFC })
  local g = giverWith(m, 5724)
  ok(m.dungeon == true and g ~= nil and g.name == "Maur Grimtotem" and g.dungeon == true and g.unseen == true
    and g.x >= 0 and g.x <= 100 and g.count == #g.ids, "nothing in the log: Returning the Lost Satchel is marked at its giver, Maur Grimtotem")
  ok(giverWith(m, 5722) == nil, "... and a quest he only takes (not in the log) is not marked at him")
  ok(#m.spots == 0 and #m.routes == 0, "... no objective spot: no quest is held")
  local tip = tipOf(Mk.giverTip(g, env, "Click: list only these."))
  ok(has(tip, "Maur Grimtotem") and has(tip, Mk.DUNGEON_NOTE) and has(Mk.DUNGEON_NOTE, "original game") and has(Mk.DUNGEON_NOTE, "not seen in WoW Forever"),
    "its hover says the place is from the original game and not seen in Forever: " .. tip)
  -- the Marks menu's switches: the layer of that quest's mark switched off
  local layer = Mk.layerOf(g.idx[5724].mark)
  local off = Mk.build("m213", env, { layers = layersBut(layer), dungeon = RFC })
  ok(giverWith(off, 5724) == nil, "the layer \"" .. layer .. "\" switched off in the Marks menu: that mark is gone, as outdoors")
  local none = {}
  for k in pairs(ALL) do none[k] = false end
  local m0 = Mk.build("m213", env, { layers = none, dungeon = RFC })
  ok(#m0.givers == 0 and #m0.spots == 0, "every layer off: nothing is drawn")
end
do
  -- three quests held: the hand-in person, and the objectives' places in the quests' colours
  local log = { [5722] = "active", [5728] = "active", [5761] = "active" }
  local env = envWith(log, nil)
  local order = { 5722, 5728, 5761 }
  local m = Mk.build("m213", env, { layers = ALL, dungeon = RFC, order = order })
  local g = giverWith(m, 5722)
  ok(g and g.name == "Maur Grimtotem" and (g.mark == "progress" or g.mark == "turnin" or g.count > 1),
    "Searching for the Lost Satchel in the log: marked at the person it is handed to (mark \"" .. tostring(g and g.mark) .. "\")")
  local s28, s61 = spotsOf(m, 5728), spotsOf(m, 5761)
  local names = {}
  for _, s in ipairs(s28) do names[#names + 1] = s.name end
  table.sort(names)
  eq(table.concat(names, ", "), "Bazzalan, Jergosh the Invoker", "Hidden Enemies in the log: a spot for each of its two targets")
  ok(#s61 == 1 and s61[1].name == "Taragaman the Hungerer" and s61[1].kind == "loot" and s61[1].dungeon == true and s61[1].unseen == true
    and s61[1].target ~= s61[1].name,
    "Slaying the Beast: one spot at the boss, to loot the item the quest wants, flagged as the original game's place")
  ok(s28[1].colour == Mk.SPOT_COLOURS[1] and s61[1].colour == Mk.SPOT_COLOURS[2] and m.colours[5728] == Mk.SPOT_COLOURS[1],
    "the colours are handed out in the log's order from the same palette as outdoors")
  local c = Mk.colourOf(5761, env, "m213")
  ok(c and c[1] == Mk.SPOT_COLOURS[2][1] and c[2] == Mk.SPOT_COLOURS[2][2], "Marks.colourOf answers that colour for the dungeon's zone")
  local tip = tipOf(Mk.spotTip(s61[1], env))
  ok(has(tip, "Taragaman the Hungerer") and has(tip, "Slaying the Beast") and has(tip, Mk.DUNGEON_NOTE), "a spot's hover: the target, the quest, and that it is not seen in Forever: " .. tip)
  ok(m.kinds.kill == 2 and m.kinds.loot == 1, "the model counts two kill spots and one loot spot, by the same rule as outdoors")
  -- the tracked rule, unchanged
  local mNone = Mk.build("m213", envWith(log, {}), { layers = ALL, dungeon = RFC, order = order })
  ok(#mNone.spots == 0 and giverWith(mNone, 5722) == nil, "tracking known and nothing tracked: no objective spot and no in-progress hand-in mark")
  local mOne = Mk.build("m213", envWith(log, { [5761] = true }), { layers = ALL, dungeon = RFC, order = order })
  ok(#mOne.spots == 1 and mOne.spots[1].quest == 5761 and mOne.spots[1].colour == Mk.SPOT_COLOURS[1],
    "one quest tracked: only its place shows, in the first colour")
  local mOpen = Mk.build("m213", envWith(log, {}), { layers = ALL, dungeon = RFC, order = order, open = 5728 })
  ok(#spotsOf(mOpen, 5728) == 2 and #spotsOf(mOpen, 5761) == 0, "the quest open in the quest box shows its places while it is open")
  -- ready to hand in: its places go
  local mReady = Mk.build("m213", envWith({ [5722] = "active", [5728] = "ready", [5761] = "active" }, nil), { layers = ALL, dungeon = RFC, order = order })
  ok(#spotsOf(mReady, 5728) == 0 and #spotsOf(mReady, 5761) == 1, "a quest ready to hand in has no objective spot left")
  -- the spots layer
  local mNoSpots = Mk.build("m213", env, { layers = layersBut("spots"), dungeon = RFC, order = order })
  ok(#mNoSpots.spots == 0 and giverWith(mNoSpots, 5722) ~= nil, "\"Where your quests' objectives are\" switched off: no spot, the people stay")
  -- the cap
  local mCap = Mk.build("m213", env, { layers = ALL, dungeon = RFC, order = order, cap = 2 })
  ok(#mCap.givers + #mCap.spots <= 2 and mCap.cut == true, "the cap holds inside a dungeon too")
end

-- ---- the 8-point rule: named in the quest's box, no mark ----------------------------------------------------------
do
  local left = D.questLeftOut("m213", 5723)
  local names = {}
  for i, x in ipairs(left) do names[i] = x.name .. " " .. tostring(x.points) end
  ok(#left == 2 and left[1].points > 8 and left[2].points > 8, "Testing an Enemy's Strength: two things left out by the 8-point rule (" .. table.concat(names, ", ") .. ")")
  local m = Mk.build("m213", envWith({ [5723] = "active" }, nil), { layers = ALL, dungeon = RFC })
  ok(#spotsOf(m, 5723) == 0, "... neither draws a mark")
  local env = envWith({ [5723] = "active" }, nil)
  local lines = Box.dungeonLeftOut(5723, env)
  ok(#lines == 2 and lines[1].kind == "line" and has(lines[1].text, left[1].name)
    and has(lines[1].text, tostring(left[1].points) .. " places inside the dungeon") and has(lines[1].text, "too many to mark")
    and has(lines[2].text, left[2].name),
    "... and the quest's box names both: \"" .. tostring(lines[1] and lines[1].text) .. "\"")
  local blocks = Box.boxBlocks(5723, env, false)
  local found, afterObjective, beforeStarts = 0, false, false
  local seenObjective = false
  for _, b in ipairs(blocks) do
    if b.kind == "head" and b.text == "Objective" then seenObjective = true end
    if b.leftOut then
      found = found + 1
      afterObjective = seenObjective
    end
    if b.kind == "head" and b.text == "Starts at" and found == 2 then beforeStarts = true end
  end
  ok(found == 2 and afterObjective and beforeStarts, "the quest box has one line for each, under its objectives and above \"Starts at\"")
  ok(#Box.dungeonLeftOut(5728, env) == 0 and #D.questLeftOut("m213", 5728) == 0, "a quest with nothing left out has no such lines")
  ok(#Box.dungeonLeftOut(788, env) == 0 and #D.questLeftOut("m1411", 788) == 0 and #D.questLeftOut(nil, nil) == 0, "nor has an outdoor quest")
end

-- ---- floors: a place whose floor is not certain; a place off the pictures goes to the fallback view -----------------
do
  local sfk = D.questPlaces(D.artMap("shadowfang", 1))
  local e
  for _, x in ipairs(sfk.quests[1013] or {}) do if x.role == "objective" then e = x end end
  if ok(e and #e.spots == 1 and e.spots[1].floorUnsure == true and #e.spots[1].floors > 1, "Shadowfang Keep: The Book of Ur's floor is not certain") then
    local m = Mk.build("m310", envWith({ [1013] = "active" }, nil), { layers = ALL, dungeon = sfk })
    local s = spotsOf(m, 1013)[1]
    ok(s and s.floorUnsure == true, "... its spot is drawn on this floor, flagged")
    local tip = tipOf(Mk.spotTip(s, base))
    ok(has(tip, Mk.DUNGEON_FLOOR .. D.floorWords(e.spots[1].floors)), "... and its hover says the floors it could be on: " .. tip)
    local other = D.questPlaces(D.artMap("shadowfang", e.spots[1].floors[2]))
    local e2
    for _, x in ipairs(other.quests[1013] or {}) do if x.role == "objective" then e2 = x end end
    ok(e2 and #e2.spots == 1, "... and it is on the other floor it could be on as well")
  end
  -- Scholomance: off the pictures Candle draws
  local s1 = D.questPlaces(D.artMap("scholomance", 1))
  local onPainted = 0
  for _, list in pairs(s1.quests) do for _, x in ipairs(list) do onPainted = onPainted + #x.spots end end
  eq(onPainted, 0, "Scholomance, painted floor 1: no quest place can be put on it")
  local m1 = Mk.build("m306", envWith({ [4771] = "active" }, nil), { layers = ALL, dungeon = s1 })
  eq(#m1.spots, 0, "... so Dawn's Gambit draws no mark there")
  local fbArt = D.artMap("scholomance", 5)
  if ok(fbArt and fbArt.fallback == true, "Scholomance has its fallback view") then
    local sf = D.questPlaces(fbArt)
    local onFb = 0
    for _, list in pairs(sf.quests) do for _, x in ipairs(list) do onFb = onFb + #x.spots end end
    ok(sf.fallback == true and onFb > 0, "... on which " .. onFb .. " quest places are drawn")
    local mf = Mk.build("m306", envWith({ [4771] = "active" }, nil), { layers = ALL, dungeon = sf })
    ok(#spotsOf(mf, 4771) == 1 and spotsOf(mf, 4771)[1].name == "Vectus" and spotsOf(mf, 4771)[1].floorUnsure == nil,
      "... Dawn's Gambit's target Vectus among them, with no floor doubt")
  end
end

-- ---- a new dungeon: the only quest marks are on bosses ------------------------------------------------------------
local TIES = D.questBosses("d16919")
do
  ok(type(TIES) == "table" and type(TIES[96395]) == "table" and TIES[96395][1] == 3493, "The Hall of Thanes: An Ancient Grudge is tied to the boss of encounter 3493")
  ok(D.questBosses("t3065") ~= nil and D.questBosses(3065) ~= nil and D.questBosses("m213") == nil and D.questBosses(nil) == nil,
    "the same by the map's art key and the instance number; none for an original dungeon")
  local by = Mk.bossQuests("d16919", envWith({ [96395] = "active" }, nil), { ties = TIES, layers = ALL })
  ok(by[3493] and by[3493][1].id == 96395 and has(by[3493][1].name, "An Ancient Grudge"), "in the log: that boss is wanted for it")
  local n = 0
  for _ in pairs(by) do n = n + 1 end
  ok(n >= 1, n .. " bosses of the Hall are wanted by a quest shown, with every layer on")
  ok(next(Mk.bossQuests("d16919", envWith({ [96395] = "ready" }, nil), { ties = { [96395] = TIES[96395] }, layers = ALL })) == nil,
    "ready to hand in: the boss no longer names it")
  ok(next(Mk.bossQuests("d16919", envWith({ [96395] = "active" }, {}), { ties = { [96395] = TIES[96395] }, layers = ALL })) == nil,
    "tracking known and the quest not tracked: not named (the tracked rule)")
  ok(next(Mk.bossQuests("d16919", envWith({ [96395] = "active" }, { [96395] = true }), { ties = { [96395] = TIES[96395] }, layers = layersBut("spots") })) == nil,
    "the objectives' layer off: not named")
  local none = {}
  for k in pairs(ALL) do none[k] = false end
  ok(next(Mk.bossQuests("d16919", envWith({}, nil), { ties = TIES, layers = none })) == nil, "not in the log and every layer off: no boss names a quest")
  ok(next(Mk.bossQuests("d16919", base, {})) == nil and next(Mk.bossQuests(nil, base, { ties = TIES })) == nil, "no ties, or no zone: nothing")
end

-- ---- the window ----------------------------------------------------------------------------------------------------
-- the stand-in game answers no tracking call, so Candle keeps its own tracked set, which starts empty: the held
-- quests are tracked here as a player would (the tracked rule itself is checked on the model above)
for _, id in ipairs({ 5722, 5728, 5761, 5723, 96395 }) do NS.Game.track(id, true) end
client.run(0.1)
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map
local layer
for _, L in ipairs(W.layers()) do if L.key == D.BOSS_LAYER then layer = L end end
local function pick(key)
  W.setZone(key)
  client.run(0.1)
end
local function shownPlaces()
  local n = 0
  for _, p in ipairs(W.view.places or {}) do if p.shown then n = n + 1 end end
  return n
end

pick("m213")
do
  local model = W.view.model
  ok(map:Art().art == "ragefire" and W.view.dungeonQuests and W.view.dungeonQuests.art == "ragefire" and model and model.dungeon == true,
    "Ragefire Chasm picked: the marks are the one model's, built for the dungeon's map")
  local maur
  for _, mk in ipairs(W.view.markers or {}) do if mk.name == "Maur Grimtotem" then maur = mk end end
  ok(maur ~= nil and maur.shown == true, "Maur Grimtotem's mark is drawn (the log holds a quest handed to him)")
  ok(#W.view.places == #model.spots and #model.spots >= 3 and shownPlaces() == #model.spots,
    #model.spots .. " objective spots of the held quests are drawn")
  -- a mark is where the map itself puts that point
  local bad = {}
  for _, p in ipairs(W.view.places) do
    local px, py = map:toView(p.x / 100, p.y / 100)
    if not (px and math.abs(px - p.px) < 0.51 and math.abs(py - p.py) < 0.51) then bad[#bad + 1] = tostring(p.name) end
  end
  ok(#bad == 0, "each spot is at its own place on the floor's picture: " .. table.concat(bad, ", "))
  if maur then
    local px, py = map:toView(maur.x / 100, maur.y / 100)
    ok(px and math.abs(px - maur.px) < 0.51 and math.abs(py - maur.py) < 0.51, "... and so is the person's mark")
    ok(has(tipOf(W.giverTip(maur)), Mk.DUNGEON_NOTE), "its hover in the window says it is not seen in Forever")
  end
  ok(W.view.spots == nil, "no \"Starts\" / \"Ends\" flag is put on a dungeon's map")
  -- the Marks menu's switch
  local was = WM.layer("spots")
  WM.set("spots", false)
  client.run(0.1)
  ok(#(W.view.places or {}) == 0, "\"Where your quests' objectives are\" switched off in the Marks menu: the spots are gone")
  WM.set("spots", was)
  client.run(0.1)
  ok(#W.view.places == #W.view.model.spots and #W.view.places >= 3, "switched on again: they are back")
  -- the boss marks are still there, with their own layer
  ok(D.bossView and D.bossView.drawn == 4, "the four boss marks are drawn beside them")
end

-- a quest mark and a boss mark on the same spot: one hover text names both
do
  local frames = D.bossPoolOf(layer.holder).frames
  local pair
  for _, p in ipairs(W.built().markerPool) do
    if p.role == "spot" and p.spot and p.b.shown then
      local px, py = map:toView(p.spot.x / 100, p.spot.y / 100)
      for _, r in ipairs(frames) do
        if r.on and px and math.abs(r.px - px) <= D.BOSS_MARK.reach and math.abs(r.py - py) <= D.BOSS_MARK.reach then
          pair = pair or { p = p, r = r }
        end
      end
    end
  end
  if ok(pair ~= nil, "a quest spot lies on a boss mark (" .. tostring(pair and pair.p.spot.name) .. " / " .. tostring(pair and pair.r.item.name) .. ")") then
    -- a tooltip of the game's that remembers its owner, as the game's does
    local tipState = { shown = false, owner = nil }
    rawset(_G, "GameTooltip", {
      SetOwner = function(_, o) tipState.owner = o end, ClearLines = function() end, AddLine = function() end,
      Show = function() tipState.shown = true end, Hide = function() tipState.shown = false tipState.owner = nil end,
      IsShown = function() return tipState.shown end, GetOwner = function() return tipState.owner end,
    })
    local cur = { 0, 0 }
    rawset(_G, "GetCursorPosition", function() return cur[1], cur[2] end)
    for _, f in ipairs({ W.built().mapUi, layer.holder }) do
      f.GetLeft = function() return 100 end
      f.GetTop = function() return 700 end
      f.GetEffectiveScale = function() return 1 end
    end
    -- the mouse enters the quest spot: its own text
    pair.p.b.scripts.OnEnter(pair.p.b)
    local first = tipOf(NS.Skin.tipLast)
    ok(tipState.owner == pair.p.b and has(first, pair.p.spot.name) and not has(first, "boss here") and not has(first, "CMaNGOS"),
      "the mouse on the quest spot: the quest's hover text")
    -- the boss hover's next look, with the cursor on the boss mark under it
    cur[1], cur[2] = 100 + pair.r.px, 700 - pair.r.py
    local what = D.bossHover()
    local both = tipOf(NS.Skin.tipLast)
    ok(what == "mark" and tipState.owner == pair.p.b and has(both, pair.r.item.name) and has(both, Mk.DUNGEON_NOTE)
      and (has(both, "Other players met this boss here.") or has(both, "original game's data (2006)")),
      "... then one hover text has the quest's lines and the boss's: " .. both)
    ok(pair.r.lit == true, "... and the boss's mark is lit")
    ok(pair.r.shared == true and pair.r.back.shown == false and pair.r.dot.shown == false and pair.r.ring.shown ~= false,
      "... and that boss mark is drawn as its ring alone, so the quest's badge under it shows through")
    local alone
    for _, r in ipairs(frames) do if r.on and not r.shared then alone = alone or r end end
    ok(alone and alone.back.shown ~= false and alone.dot.shown ~= false, "a boss mark with no quest mark under it keeps its backing and dot")
    local before = NS.Skin.tipLast
    D.bossHover()
    ok(NS.Skin.tipLast == before, "... shown once, not again on every look")
    -- the cursor leaves the boss mark but stays on the quest spot
    cur[1], cur[2] = 5, 5
    D.bossHover()
    local after = tipOf(NS.Skin.tipLast)
    ok(has(after, pair.p.spot.name) and not has(after, "Other players met") and not has(after, "(2006)") and pair.r.lit == false,
      "off the boss mark: the quest's own text again")
    pair.p.b.scripts.OnLeave(pair.p.b)
    rawset(_G, "GameTooltip", nil)
    rawset(_G, "GetCursorPosition", nil)
  end
end

-- another floor: the model is built again for it
pick("m310")
ok(W.view.dungeonQuests and W.view.dungeonQuests.art == "shadowfang" and W.view.dungeonQuests.floor == 1, "Shadowfang Keep picked: floor 1's quest places")
W.state:setFloor(2)
client.run(0.1)
ok(W.view.dungeonQuests and W.view.dungeonQuests.floor == 2 and W.view.model and W.view.model.dungeon == true, "its floor 2: floor 2's")

-- a new dungeon: a boss names the quest; nothing else
pick("d16919")
do
  ok(W.view.dungeonQuests == nil and #(W.view.markers or {}) == 0 and #(W.view.places or {}) == 0,
    "The Hall of Thanes picked: no quest mark of the model is drawn on a new dungeon's map")
  local marks = D.bossMarksOn(map:Art())
  local wanted, others = nil, 0
  for _, mk in ipairs(marks and marks.marks or {}) do
    if mk.id == 3493 then wanted = mk elseif mk.quests then others = others + #mk.quests end
  end
  if ok(wanted and wanted.quests and wanted.quests[1].id == 96395, "the boss of encounter 3493 (" .. tostring(wanted and wanted.name) .. ") carries the quest in the log that asks for it") then
    local tip = tipOf(D.bossTip(wanted))
    ok(has(tip, "Wanted for: ") and has(tip, "An Ancient Grudge"), "... and its hover names it: " .. tip)
  end
  local t2 = W.bossQuests("d16919")
  ok(t2 == W.bossQuests("d16919"), "asked again with nothing moved: the same answer is kept")
  ok(W.bossQuests("m213") == nil and W.bossQuests(nil) == nil, "an original dungeon, or nothing: no such list")
end

-- a reader that answers nothing, nonsense, or raises: the map as before, no quest mark, nothing fails
do
  local real = DB.dungeonQuests
  for _, case in ipairs({ { "nothing", function() return nil end }, { "nonsense", function() return "x" end },
    { "an error", function() error("boom") end } }) do
    DB.dungeonQuests = case[2]
    W.forgetMarks()
    pick("m1411")
    pick("m213")
    ok(map:Art().art == "ragefire" and W.view.dungeonQuests == nil and #(W.view.places or {}) == 0 and W.view.error == nil
      and layer.errors == 0 and D.bossView and D.bossView.drawn == 4, "the quest places' reader answers " .. case[1] .. ": the map and its boss marks, no quest mark")
  end
  DB.dungeonQuests = real
  W.forgetMarks()
  pick("m1411")
  ok(W.view.dungeonQuests == nil and W.view.model and W.view.model.dungeon ~= true, "Durotar picked: the outdoor model, as before")
  pick("m213")
  ok(W.view.dungeonQuests ~= nil and #W.view.places >= 3, "the real reader again: Ragefire Chasm's quest marks")
end

W.toggle(false)
client.run(0.1)
local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("dungeonquests_mock")
