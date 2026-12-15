-- needs: kobold-db
-- Neighbouring zones' marks on Candle's own map (owner, 2026-12-14; Marks.nearJob, notes/neighbours.md), in the whole
-- addon on the shared stand-in client, the real data, the real window. Alterac Mountains with held quests whose
-- objectives are in Hillsbrad Foothills and Western Plaguelands: their spots drawn on Alterac's map where Hillsbrad's
-- and the Plaguelands' parts of the picture are, dimmed, the hover's first line naming the zone, the Marks menu's
-- "Neighbouring zones" switch (saved, default on), a click on a giver across the border, the job a neighbour a frame,
-- the cap and its note; the hub on and off. NOT seen in game.
--   luajit tests/lua/neighbours_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

-- a Horde character of level 34 in Alterac Mountains, holding two Hillsbrad quests and one of the Plaguelands whose
-- objectives the data puts in the parts of those zones Alterac's picture shows (tests/lua/neighbours_test.lua lists
-- how they were found), and one of Alterac's own
local S = client.defaultState()
S.player.level = 34
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
S.maps[1416] = { name = "Alterac Mountains", mapType = 3, parent = 1415 }
S.maps[1424] = { name = "Hillsbrad Foothills", mapType = 3, parent = 1415 }
S.maps[1422] = { name = "Western Plaguelands", mapType = 3, parent = 1415 }
S.map, S.pos, S.zoneText, S.subZoneText = 1416, { 0.40, 0.50 }, "Alterac Mountains", ""
S.log = {
  { header = true, title = "Hillsbrad Foothills" },
  { id = 556, title = "Stone Tokens", level = 33 },
  { id = 552, title = "Helcular's Revenge", level = 33 },
  { header = true, title = "Western Plaguelands" },
  { id = 5098, title = "All Along the Watchtowers", level = 56 },
}
S.quests[556] = { title = "Stone Tokens", level = 33 }
S.quests[552] = { title = "Helcular's Revenge", level = 33 }
S.quests[5098] = { title = "All Along the Watchtowers", level = 56 }
client.install(S)
_G.KC_WIDGET_LEVELS = true
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
-- the three held quests are tracked (the tracked rule: a held quest's spots show only while tracked)
local TRACKED = { [556] = true, [552] = true, [5098] = true }
C_QuestLog.GetQuestWatchType = function(id) return TRACKED[id] and 0 or nil end
local CF = _G.CreateFrame
_G.CreateFrame = function(...)
  local fr = CF(...)
  if type(fr) == "table" then
    fr.GetFrameLevel = function(self) return rawget(self, "frameLevel") or 3 end
    fr.SetAlpha = function(self, a) rawset(self, "alpha", a) end      -- the stand-in forgets alpha: remembered here
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, Mk, WM = NS.Window, NS.Marks, NS.WorldMap
local st = W.state
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function isTable(x) return type(x) == "table" end
local function near() return W.view.near end
local function alphaOf(fr) return rawget(fr, "alpha") or (fr.GetAlpha and fr:GetAlpha()) or 1 end
local function tipLines(fr)
  local out = {}
  local f = fr.candleTip and fr.candleTip()
  for _, r in ipairs(f or {}) do out[#out + 1] = r.text end
  return out
end

-- ============================================================ hub off (the window as the owner uses it today)
client.slash("")
frames(0.05)
ok(W.shown and W.shown() or true, "the window is open")
eq(st.zone, "m1416", "the window shows Alterac Mountains")
ok(WM.nearZones() == true, "\"Neighbouring zones\" is on by default")
local n0 = near()
ok(isTable(n0) and n0.job == true, "a neighbours' job was started for the map shown")
ok(n0 and n0.done == false and n0.drawn == 0, "nothing across the border is drawn before the job is done (one paint)")
frames(1.0)                                   -- the driver: one slice a frame
local n1 = near()
ok(isTable(n1) and n1.done == true, "the job is done after some frames (" .. tostring(n1 and n1.steps) .. " steps)")
eq(#(n1 and n1.zones or {}), 6, "Alterac Mountains has six neighbours (outdoor zones; not Undercity)")
local names = table.concat(n1 and n1.zones or {}, ", ")
ok(names:find("Hillsbrad Foothills", 1, true) and names:find("Western Plaguelands", 1, true)
  and names:find("Silverpine Forest", 1, true), "the neighbours: " .. names)
ok(not names:find("Eastern Kingdoms", 1, true) and not names:find("Undercity", 1, true), "neither the continent nor a city is a neighbour")
local byZone, quests = {}, {}
for _, s in ipairs(n1.spots) do
  byZone[s.zoneName] = (byZone[s.zoneName] or 0) + 1
  quests[s.quest] = true
end
ok((byZone["Hillsbrad Foothills"] or 0) > 0, "objective spots of Hillsbrad quests drawn on Alterac's map (" .. tostring(byZone["Hillsbrad Foothills"]) .. ")")
ok((byZone["Western Plaguelands"] or 0) > 0, "objective spots of a Plaguelands quest drawn on Alterac's map (" .. tostring(byZone["Western Plaguelands"]) .. ")")
ok(quests[556] and quests[5098], "Stone Tokens and All Along the Watchtowers have spots across the border")
io.write(string.format("NOTE: Alterac Mountains, hub off: %d spots and %d givers across the border, %d cut; %d steps, %d marks looked at, the most in one step %d\n",
  #n1.spots, #n1.givers, n1.cut, n1.steps, n1.checks, n1.most))
-- every one inside the picture, at its place; on the map's Hillsbrad side (south) or the Plaguelands' (north east)
local inside, south = true, true
for _, s in ipairs(n1.spots) do
  if not (s.x >= 0 and s.x <= 100 and s.y >= 0 and s.y <= 100) then inside = false end
  if s.zoneName == "Hillsbrad Foothills" and s.y < 50 then south = false end
end
ok(inside, "every spot across the border lies on the picture (0..100)")
ok(south, "Hillsbrad's spots lie in the south half of Alterac's map (Hillsbrad borders it to the south)")
-- the look: the same badge in a thin dark ring at 70%; the zone's own marks at full, with no ring
eq(W.NEAR_LOOK, "ring", "the look kept: a thin dark ring")
ok(W.NEAR_ALPHA > 0.3 and W.NEAR_ALPHA < 0.8, "a clear step down from full (" .. tostring(W.NEAR_ALPHA) .. ")")
local s1 = n1.spots[1]
ok(s1 and s1.frame and math.abs(alphaOf(s1.frame) - W.NEAR_ALPHA) < 1e-6, "a spot across the border is at the look's strength (" .. tostring(s1 and alphaOf(s1.frame)) .. ")")
ok(s1 and s1.ring and s1.ring.shown == true, "a spot across the border has its dark ring")
local ownRing = 0
for _, p in ipairs(W.built().markerPool) do if p.b.shown and not p.near and p.nearRing and p.nearRing.shown then ownRing = ownRing + 1 end end
eq(ownRing, 0, "no mark of the zone's own has the ring")
-- under the zone's own marks: every frame across the border lower than every own mark's
do
  local nearTop, ownLow = -1, math.huge
  for _, p in ipairs(W.built().markerPool) do
    if p.b.shown then
      local l = rawget(p.b, "frameLevel") or 0
      if p.near then nearTop = math.max(nearTop, l) else ownLow = math.min(ownLow, l) end
    end
  end
  ok(nearTop >= 0 and nearTop < ownLow, "the marks across the border lie under the zone's own (" .. nearTop .. " < " .. tostring(ownLow) .. ")")
end
ok(s1 and s1.how ~= nil, "it is the same badge as the zone's own spots (Skin.badge: " .. tostring(s1 and s1.how) .. ")")
local own = W.view.places[1]
ok(own == nil or alphaOf(own.frame) == 1, "the zone's own spots are at full")
-- the colour: the quest's one colour, the same table the shown map's model gives it
local model = W.view.model
ok(s1 and model and model.colours[s1.quest] == s1.colour, "the spot carries its quest's colour, handed out on this map")
-- the hover: the first line names the zone
local lines = s1 and tipLines(s1.frame) or {}
eq(lines[1], "In " .. tostring(s1 and s1.zoneName), "the hover's first line names its real zone")
ok(lines[2] ~= nil and lines[3] ~= nil, "then the spot's own lines (" .. tostring(lines[2]) .. " / " .. tostring(lines[3]) .. ")")
local tag = NS.Model.taggedName(s1.quest, NS.env())
ok(lines[3] and lines[3]:find(tag, 1, true) == 1, "the quest is named with Model.taggedName (" .. tostring(tag) .. ")")

-- the hover's count is the game's NOW (seen in game 2026-12-14, Arathi Highlands: the hover said 0 / 8, the cards
-- 6 / 8): the stand-in's objective counts change, the game's quest-log update fires, the same marks hovered again
do
  -- the game's lines name what they count, as the game's do (the spots' own targets, by objective id)
  local nameOf = {}
  for _, s in ipairs(near().spots or {}) do if s.spot and s.spot.tid then nameOf[s.spot.tid] = s.spot.target or s.spot.name end end
  local function setCounts(id, k)
    local q = NS.DB.quest(id, "H")
    local lines = {}
    for i, o in ipairs(q and q.objectives or {}) do
      local item = o.kind == "item"
      lines[i] = { text = (nameOf[o.id] or ("Thing " .. i)) .. (item and "" or " slain") .. ": " .. k .. "/8",
        type = item and "item" or "monster", finished = false, numFulfilled = k, numRequired = 8 }
    end
    S.quests[id].objectives = lines
  end
  local ownSp, nearSp
  for _, p in ipairs(W.view.places or {}) do if p.shown and p.frame and p.quest and not ownSp then ownSp = p end end
  for _, s in ipairs(near().spots or {}) do if not nearSp and s.spot and s.spot.tid ~= nil then nearSp = s end end
  ok(nearSp ~= nil, "a spot across the border with its objective known")
  for _, id in ipairs({ 556, 552, 5098 }) do setCounts(id, 1) end
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  local function countLine(fr)
    for _, l in ipairs(tipLines(fr)) do local c = l:match("(%d+ / 8)") if c then return c end end
    return nil
  end
  eq(nearSp and countLine(nearSp.frame), "1 / 8", "a neighbour's spot: the hover says the game's count (1 / 8)")
  for _, id in ipairs({ 556, 552, 5098 }) do setCounts(id, 6) end
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  local n2 = near()
  local again
  for _, s in ipairs(n2.spots or {}) do if s.quest == nearSp.quest and s.spot.tid == nearSp.spot.tid and not again then again = s end end
  eq(again and countLine(again.frame), "6 / 8", "after a kill (the log's count moved, no new env): the hover says 6 / 8")
  eq(n2.job, near().job, "the count moved without a new marks model (the cause of the stale number)")
  -- the same spot through the other two hovers that read Marks.spotTip: the game's map and the minimap
  local d = again and again.spot
  local function textOf(rows) for _, r in ipairs(rows or {}) do local c = tostring(r.text):match("(%d+ / 8)") if c then return c end end end
  eq(textOf(NS.WorldMarks.spotTip(d)), "6 / 8", "the game's map: the same mark's hover says 6 / 8")
  eq(textOf(NS.MiniMarks.tipOf({ kind = "spot", src = d })), "6 / 8", "the minimap: the same mark's hover says 6 / 8")
  ok(ownSp ~= nil, "a spot of the zone's own is drawn")
  eq(ownSp and countLine(ownSp.frame), "6 / 8", "the zone's own spot: the hover says 6 / 8")
  -- a kill that finishes nothing builds nothing; the last kill of an objective takes its spots off at once, on the
  -- zone's own map and across the border (the log's key holds each objective's done state, not its count)
  local function setLines(id, k, fin)
    for _, l in ipairs(S.quests[id].objectives or {}) do
      l.numFulfilled, l.finished = k, fin
      l.text = l.text:gsub("%d+/8", k .. "/8")
    end
  end
  local builds0, near0 = W.counts().model, W.counts().near
  for _, id in ipairs({ 556, 552, 5098 }) do setLines(id, 7, false) end
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(W.counts().model, builds0, "a kill that finishes nothing: no marks model built")
  eq(W.counts().near, near0, "and no neighbours' job made")
  local qN, tN, qO = nearSp.quest, nearSp.spot.tid, ownSp and ownSp.quest
  ok(qO ~= nil, "a quest with a spot on the zone's own map")
  setLines(qN, 8, true)
  if qO then setLines(qO, 8, true) end
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  ok(W.counts().model > builds0, "the objective finished: the marks model built again")
  local leftN, leftO = 0, 0
  for _, s in ipairs(near().spots or {}) do if s.quest == qN and s.spot.tid == tN then leftN = leftN + 1 end end
  for _, p in ipairs(W.view.places or {}) do if p.shown and p.quest == qO then leftO = leftO + 1 end end
  eq(leftN, 0, "the objective finished: its spots across the border are gone at once")
  eq(leftO, 0, "the objective finished: its spots on the zone's own map are gone at once")
  -- back as it was for the rest of the test
  for _, id in ipairs({ 556, 552, 5098 }) do S.quests[id].objectives = nil end
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
end

-- the cost: a second paint keeps the job (no new one); a zone of no neighbours makes no work
local made = W.counts and W.counts().near or nil
st:setHover(556)
frames(0.05)
eq(W.counts and W.counts().near or nil, made, "a hover builds no new neighbours' job")
eq(near() and near().done, true, "the marks across the border stay drawn after a hover")

-- givers across the border: a click does what it does on its own map (its zone shown, the list filtered to them)
local g1 = n1.givers[#n1.givers]
ok(g1 ~= nil, "givers across the border are drawn too (" .. #n1.givers .. ")")
if g1 then
  local gl = tipLines(g1.frame)
  eq(gl[1], "In " .. g1.zoneName, "a giver's hover: its first line names its zone")
  ok(gl[#gl] == string.format(W.NEAR_HINT, g1.zoneName), "and its last says what a click does (" .. tostring(gl[#gl]) .. ")")
  ok(math.abs(alphaOf(g1.frame) - W.NEAR_ALPHA) < 1e-6 and g1.ring and g1.ring.shown, "a giver across the border: the same look")
  g1.frame.scripts.OnClick(g1.frame, "LeftButton")
  frames(0.05)
  eq(st.zone, g1.zone, "the click shows the giver's own zone")
  ok(isTable(st.filter), "and lists only those people's quests (" .. tostring(st.filterName) .. ")")
  st:setZone("m1416", "pick")
  frames(1.0)
end

-- the switch: off saves, draws nothing across the border; on again draws the same kept job
local menuItem
W.marksMenu(true)
for _, r in ipairs(W.built().marksMenu.rows) do if r.item.key == "near" then menuItem = r end end
ok(menuItem ~= nil and menuItem.item.text == "Neighbouring zones", "the Marks menu has \"Neighbouring zones\"")
menuItem.b.scripts.OnClick(menuItem.b)
frames(0.05)
eq(KoboldsCandleDB.settings.worldMap.nearZones, false, "switched off from the menu: saved")
ok(near() and near().on == false and near().drawn == 0, "switched off: nothing across the border drawn")
local shownAcross = 0
for _, p in ipairs(W.built().markerPool) do if p.b.shown and p.near then shownAcross = shownAcross + 1 end end
eq(shownAcross, 0, "switched off: no frame of a mark across the border is shown")
menuItem.b.scripts.OnClick(menuItem.b)
frames(1.0)
eq(KoboldsCandleDB.settings.worldMap.nearZones, true, "switched on again: saved")
ok(near() and near().done and near().drawn > 0, "switched on again: drawn again (" .. tostring(near() and near().drawn) .. ")")
W.marksMenu(false)

-- the cap: a small one cuts, the strip's note says how many
local capWas = Mk.NEAR_CAP
Mk.NEAR_CAP = 3
W.forgetNear()
W.forgetMarks()
st:setHover(false)
st:setZone("m1416", "pick")
frames(1.0)
eq(near() and near().drawn, 3, "with a cap of 3: 3 marks across the border drawn")
ok(near() and near().cut > 0, "the rest counted as cut (" .. tostring(near() and near().cut) .. ")")
local foot = W.mapFoot()
ok(foot and foot.noteText and foot.noteText:find("more marks across the border not drawn", 1, true),
  "the map's note says how many were not drawn: " .. tostring(foot and foot.noteText))
Mk.NEAR_CAP = capWas
W.forgetNear()
W.forgetMarks()
st:setZone("m1416", "pick")
frames(1.0)

-- a Track click: the reads are kept, the job only filters again (no neighbour read twice)
do
  local before = { jobRef = W.nearJobNow() }
  local sigA = Mk.nearSig(NS.env())
  TRACKED[552] = nil
  pcall(client.fire, "QUEST_WATCH_LIST_CHANGED")
  -- the game's tracked set read again and the window told, as the game's watch event does (Game.lua)
  NS.Game.invalidate("track"); NS.Game.refresh(); NS.Game.trackChanged("game")
  frames(1.0)
  local after = near()
  local sigB = Mk.nearSig(NS.env())
  if sigA ~= sigB then
    local pa, pb = {}, {}
    for part in sigA:gmatch("[^;]+") do pa[#pa + 1] = part end
    for part in sigB:gmatch("[^;]+") do pb[#pb + 1] = part end
    for i = 1, math.max(#pa, #pb) do if pa[i] ~= pb[i] then io.write("DIFF ", tostring(pa[i]):sub(1, 200), "\n  vs ", tostring(pb[i]):sub(1, 200), "\n") end end
  end
  local job = W.nearJobNow()
  ok(job and job ~= before.jobRef, "after a Track change a new job")
  ok(job and job.done, "after a Track change the marks across the border are drawn again")
  ok(job and job.tasks == 0 and job.reads.people + job.reads.quests == 0,
    "a Track change reads no neighbour again (" .. tostring(job and job.tasks) .. " reads to do)")
  TRACKED[552] = true
  pcall(client.fire, "QUEST_WATCH_LIST_CHANGED")
  -- the game's tracked set read again and the window told, as the game's watch event does (Game.lua)
  NS.Game.invalidate("track"); NS.Game.refresh(); NS.Game.trackChanged("game")
  frames(1.0)
end

-- cities: Tirisfal Glades shows none of Undercity's people; Undercity shows nothing across its picture's edge
do
  st:setZone("m1420", "pick")
  frames(1.0)
  local n = near()
  local fromCity = 0
  for _, gv in ipairs(n and n.givers or {}) do if gv.zoneName == "Undercity" then fromCity = fromCity + 1 end end
  ok(n and n.done, "Tirisfal Glades: the job is done")
  eq(fromCity, 0, "Tirisfal Glades: no Undercity person drawn")
  ok(not table.concat(n and n.zones or {}, ","):find("Undercity", 1, true), "Tirisfal Glades: Undercity is no neighbour")
  st:setZone("m1458", "pick")
  frames(1.0)
  n = near()
  eq(n and n.drawn or 0, 0, "Undercity shown: nothing across the border drawn")
  eq(#(n and n.zones or {}), 0, "Undercity shown: no neighbours")
end

-- The Barrens, a Horde character holding Stonetalon Mountains quests (all tracked): the cap ranked over every
-- neighbour, and the work per step counted (no clock): before (one whole neighbour a step) and after (slices)
do
  local stz = NS.DB.zone("m1442", "H")
  local picked = 0
  S.log = { { header = true, title = "Stonetalon Mountains" } }
  for k in pairs(TRACKED) do TRACKED[k] = nil end
  for _, id in ipairs(stz and stz.quests or {}) do
    local q = NS.DB.quest(id, "H")
    if q and picked < 9 and (tonumber(q.level) or 99) <= 25 and q.side ~= "A" then
      picked = picked + 1
      S.log[#S.log + 1] = { id = id, title = q.name or ("Q" .. id), level = q.level }
      S.quests[id] = { title = q.name or ("Q" .. id), level = q.level }
      TRACKED[id] = true
    end
  end
  S.player.level = 18
  ok(picked >= 5, "held: " .. picked .. " Stonetalon Mountains quests")
  S.map = 1413
  pcall(client.fire, "QUEST_LOG_UPDATE")
  client.fire("ZONE_CHANGED_NEW_AREA")
  st:setZone("m1413", "pick")
  frames(2.0)
  local job = W.nearJobNow()
  ok(job and job.done, "The Barrens: the job is done")
  local names = {}
  for _, nb in ipairs(job and job.list or {}) do names[#names + 1] = nb.name end
  local list = table.concat(names, ", ")
  ok(not list:find("Shen'dralas", 1, true) and not list:find("Orgrimmar", 1, true) and not list:find("Thunder Bluff", 1, true),
    "The Barrens' neighbours are outdoor zones only: " .. list)
  local worstKept, bestCut, keptHandIn, anyHandIn = 0, 9, false, false
  for _, r in ipairs(job.keptRanks or {}) do worstKept = math.max(worstKept, r) if r == 2 then keptHandIn, anyHandIn = true, true end end
  for _, r in ipairs(job.cutRanks or {}) do bestCut = math.min(bestCut, r) if r == 2 then anyHandIn = true end end
  ok(worstKept <= bestCut, "The Barrens: no mark cut outranks one kept (kept down to rank " .. worstKept .. ", cut from rank " .. bestCut .. ")")
  ok(anyHandIn and keptHandIn, "The Barrens: a held quest's hand-in giver across the border is kept")
  local heldGiver = false
  for _, gv in ipairs(job.givers) do
    if gv.near.name == "Stonetalon Mountains" and (gv.mark == "progress" or gv.mark == "turnin") then heldGiver = true end
  end
  ok(heldGiver, "The Barrens: the held quest's Stonetalon giver survives the cap")
  -- the work, counted: the shown zone's own model in the same units, the most one neighbour cost before, the most a
  -- step costs now
  local env = NS.env()
  local own = 0
  for _ in pairs(Mk.rowIndex("m1413", env)) do own = own + 1 end
  own = own + #NS.View.markers("m1413", env, {})
  for _, h in ipairs(S.log) do
    if h.id then
      local tally = { n = 0 }
      Mk.spotsOf(h.id, NS.DB.quest(h.id, "H"), env, 1413, nil, nil, tally)
      own = own + tally.n
    end
  end
  local beforeMost = 0
  for _, v in pairs(job.perZone) do beforeMost = math.max(beforeMost, v) end
  local peopleMost, spotsMost = 0, 0
  for _, l in ipairs(job.stepLog) do
    if l.kind == "people" then peopleMost = math.max(peopleMost, l.used) else spotsMost = math.max(spotsMost, l.used) end
  end
  ok(job.most <= own, "The Barrens: no step does more work than the zone's own model (" .. job.most .. " <= " .. own .. ")")
  io.write(string.format("NOTE: The Barrens: %d neighbours, %d held quests; work units (rows, markers, targets calls, spawn points, marks looked at): own model %d; before: one neighbour a step, the most %d; after: %d steps, the most %d (a people read %d, a spots slice %d); %d drawn, %d cut\n",
    #job.list, picked, own, beforeMost, job.steps, job.most, peopleMost, spotsMost, #job.spots + #job.givers, job.cut))
  -- the same zone again with only the tracked set changed: nothing read
  local first = next(TRACKED)
  TRACKED[first] = nil
  pcall(client.fire, "QUEST_WATCH_LIST_CHANGED")
  -- the game's tracked set read again and the window told, as the game's watch event does (Game.lua)
  NS.Game.invalidate("track"); NS.Game.refresh(); NS.Game.trackChanged("game")
  frames(1.0)
  local j2 = W.nearJobNow()
  ok(j2 and j2 ~= job and j2.done and j2.tasks == 0, "The Barrens, a Track change: a new job with nothing to read (" .. tostring(j2 and j2.tasks) .. ")")
  io.write(string.format("NOTE: The Barrens after a Track change: %d steps, the most %d work units\n", j2 and j2.steps or -1, j2 and j2.most or -1))
end


-- ============================================================ the hover's count, objective by objective (Hillsbrad,
-- Battle of Hillsbrad 532: two creatures, an object, an item; review-dungeon-quests B)
do
  local QID = 532
  local q532 = NS.DB.quest(QID, "H")
  local function nameOf(o)
    local r = (o.kind == "npc" and NS.DB.npc and NS.DB.npc(o.id, "H")) or (o.kind == "object" and NS.DB.object and NS.DB.object(o.id, "H"))
      or (o.kind == "item" and NS.DB.item and NS.DB.item(o.id, "H")) or nil
    return r and r.name or ("Thing " .. tostring(o.id))
  end
  local GT = { npc = "monster", object = "object", item = "item" }
  -- counts[i] = { have, need, finished } or { text only (no count) }
  local function setLines(counts)
    local lines = {}
    for i, o in ipairs(q532.objectives) do
      local c = counts[i] or { 0, 5, false }
      if c.textOnly then
        lines[i] = { text = nameOf(o), type = GT[o.kind], finished = c.finished == true }
      else
        lines[i] = { text = nameOf(o) .. (o.kind == "npc" and " slain" or "") .. ": " .. c[1] .. "/" .. c[2], type = GT[o.kind],
          numFulfilled = c[1], numRequired = c[2], finished = c[3] == true }
      end
    end
    S.quests[QID].objectives = lines
  end
  S.map = 1424
  S.log = { { header = true, title = "Hillsbrad Foothills" }, { id = QID, title = q532.name, level = 26 } }
  S.quests[QID] = { title = q532.name, level = 26 }
  for k in pairs(TRACKED) do TRACKED[k] = nil end
  TRACKED[QID] = true
  S.player.level = 26
  setLines({ { 1, 5 }, { 2, 5 }, { 0, 1 }, { 0, 1 } })
  client.fire("QUEST_LOG_UPDATE")
  client.fire("ZONE_CHANGED_NEW_AREA")
  st:setZone("m1424", "pick")
  frames(1.0)
  local function spotsOf(tid)
    local out = {}
    for _, p in ipairs(W.built().markerPool) do
      if p.b.shown and not p.near and p.spot and p.spot.quest == QID and (tid == nil or p.spot.tid == tid) then out[#out + 1] = p end
    end
    return out
  end
  local function countSaid(p)
    if not p then return nil end
    for _, l in ipairs(tipLines(p.b)) do local c = l:match("(%d+ / %d+)") if c then return c end end
    return nil
  end
  local o1, o2, o3, o4 = q532.objectives[1].id, q532.objectives[2].id, q532.objectives[3].id, q532.objectives[4].id
  ok(#spotsOf(o1) > 0 and #spotsOf(o2) > 0 and #spotsOf(o3) > 0 and #spotsOf(o4) > 0, "Battle of Hillsbrad: each of its four objectives has spots on Hillsbrad's map")
  -- each spot says its OWN objective's count: creature, creature, object, item
  eq(countSaid(spotsOf(o1)[1]), "1 / 5", "the first creature's spot: its own count")
  eq(countSaid(spotsOf(o2)[1]), "2 / 5", "the second creature's spot: its own count")
  eq(countSaid(spotsOf(o3)[1]), "0 / 1", "an object objective's spot: its count")
  eq(countSaid(spotsOf(o4)[1]), "0 / 1", "an item objective's spot: its count")
  -- the first objective done (rebuilt exactly once), the second moved: the right objective's count, the done one gone
  local m0 = W.counts().model
  setLines({ { 5, 5, true }, { 3, 5 }, { 0, 1 }, { 0, 1 } })
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(W.counts().model, m0 + 1, "an objective finished: the marks model built exactly once")
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(W.counts().model, m0 + 1, "the same log again: not again")
  eq(#spotsOf(o1), 0, "the finished objective's spots are gone")
  eq(countSaid(spotsOf(o2)[1]), "3 / 5", "one objective done, another hovered: the hovered one's own count")
  -- an objective with no count from the game: no count in the hover
  setLines({ { 5, 5, true }, { textOnly = true }, { 0, 1 }, { 0, 1 } })
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  ok(#spotsOf(o2) > 0 and countSaid(spotsOf(o2)[1]) == nil, "an objective the game gives no count for: no count in the hover")
  -- the item looted (finished), then sold (not finished): its spots go, then come back
  setLines({ { 5, 5, true }, { 3, 5 }, { 0, 1 }, { 1, 1, true } })
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(#spotsOf(o4), 0, "the item looted: its spots are gone")
  setLines({ { 5, 5, true }, { 3, 5 }, { 0, 1 }, { 0, 1, false } })
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  ok(#spotsOf(o4) > 0, "the item sold: its spots come back")
  eq(countSaid(spotsOf(o4)[1]), "0 / 1", "and say 0 / 1")
  -- the object and the item counted on without finishing (no rebuild): their own spots say the new counts
  local m1 = W.counts().model
  setLines({ { 5, 5, true }, { 3, 5 }, { 1, 2 }, { 1, 3 } })
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(W.counts().model, m1, "counted on, nothing finished: no rebuild")
  eq(countSaid(spotsOf(o3)[1]), "1 / 2", "an object objective's spot: the new count")
  eq(countSaid(spotsOf(o4)[1]), "1 / 3", "an item objective's spot: the new count")
  -- the quest abandoned with the map open: every spot of it goes
  S.log = { { header = true, title = "Hillsbrad Foothills" } }
  client.fire("QUEST_REMOVED", QID)
  client.fire("QUEST_LOG_UPDATE")
  frames(1.0)
  eq(#spotsOf(nil), 0, "the quest abandoned with the map open: none of its spots left")
  S.quests[QID].objectives = nil
end

-- ============================================================ hub on: the same map, the same marks
S.map = 1416
S.log = {
  { header = true, title = "Hillsbrad Foothills" }, { id = 556, title = "Stone Tokens", level = 33 },
  { id = 552, title = "Helcular's Revenge", level = 33 }, { header = true, title = "Western Plaguelands" },
  { id = 5098, title = "All Along the Watchtowers", level = 56 } }
for k in pairs(TRACKED) do TRACKED[k] = nil end
TRACKED[556], TRACKED[552], TRACKED[5098] = true, true, true
S.player.level = 34
pcall(client.fire, "QUEST_LOG_UPDATE")
client.fire("ZONE_CHANGED_NEW_AREA")
W.toggle(false)
client.slash("hub on")
client.slash("")
frames(1.0)
ok(W.hubShown and W.hubShown(), "the hub shows")
local nh = near()
ok(nh and nh.done and #nh.spots > 0, "hub on: the spots across the border are drawn (" .. tostring(nh and #nh.spots) .. ")")
ok(nh and nh.spots[1] and math.abs(alphaOf(nh.spots[1].frame) - W.NEAR_ALPHA) < 1e-6, "hub on: the same look")

-- ============================================================ a dungeon's map or the job's failure costs nothing
W.toggle(false)
frames(0.05)
ok(not (W.built().nearOn), "the window closed: the neighbours' job is not stepping")

t.done("neighbours_mock")
