-- Candle on the game's own map window (M1 marks; the docked panel D1 retired 2026-11-19) and the marks on Candle's own
-- map from the same model (MAPS; notes/worldmarks.md), against a STRICT stand-in
-- of the map window (tests/lua/world_stand.lua: any mutating call on a stand-in Blizzard frame and any key written on
-- one is a failure; their tables are compared key by key with a copy taken before the addon loaded).
--   luajit tests/lua/world_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local stand = dofile(here .. "world_stand.lua")
local t = client.checker()
_G.KC_WIDGET_LEVELS = true          -- widgets.lua: GetFrameLevel and SetScale / GetScale answer (the levels and scales are checked)

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- a GameTooltip that records (the allowed use: Skin.tipShow, as Pins.lua's)
local function tooltip()
  local T = { lines = {}, shown = false }
  function T.SetOwner(self, o) self.owner, self.lines = o, {} end
  function T.ClearLines(self) self.lines = {} end
  function T.AddLine(self, text) self.lines[#self.lines + 1] = text end
  function T.SetText(self, text) self.lines = { text } end
  function T.SetItemByID(self, id) self.item, self.lines = id, { "item " .. tostring(id) } end
  function T.Show(self) self.shown = true end
  function T.Hide(self) self.shown = false end
  return T
end

-- o.log (the quest log), o.quests (facts the game answers), o.stand (world_stand options), o.noWorldMap,
-- o.screenW (false: no GetScreenWidth), o.noTip, o.addons = { names loaded }, o.settings, o.without (dotted paths),
-- o.events = { event names the client knows besides the defaults }, o.beforeLogin(NS) (run between load and login)
local function boot(o)
  o = o or {}
  client.install()
  _G.UISpecialFrames = {}
  local S = client.state
  for _, e in ipairs(o.events or {}) do client.events[e] = true end
  if o.log then S.log = o.log end
  for id, f in pairs(o.quests or {}) do S.quests[id] = f end
  stand.build(client, o.stand)
  if o.noWorldMap then _G.WorldMapFrame, _G.QuestMapFrame = nil, nil end
  _G.GetScreenWidth = o.screenW ~= false and function() return o.screenW or 1920 end or nil
  _G.GameTooltip = (not o.noTip) and tooltip() or nil
  _G.InCombatLockdown = function() return S.combat == true end
  if o.addons then
    local set = {}
    for _, n in ipairs(o.addons) do set[n] = true end
    _G.C_AddOns = { IsAddOnLoaded = function(n) return set[n] == true, set[n] == true end }
  else
    _G.C_AddOns = nil
  end
  for _, w in ipairs(o.without or {}) do
    if _G[w] ~= nil and not w:find("%.") then _G[w] = nil else client.without(w) end
  end
  if o.settings then _G.KoboldsCandleDB = { settings = o.settings } end
  local ok, err = pcall(client.load, dir, files)
  t.ok(ok, "every file loads: " .. tostring(err))
  if o.beforeLogin then o.beforeLogin(_G.KoboldsCandleNS) end
  client.login()
  return _G.KoboldsCandleNS
end

-- The game's map refreshes Candle's marks on the NEXT frame (review GM1: every signal of one frame is one refresh),
-- and a zoom's merge once the scale has been still for WorldMarks.QUIET seconds. The game's acts below are followed
-- by a frame (client.tick(0)) or, for a zoom, by the quiet time; the coalescing block plays them raw.
local raw = { show = stand.show, hide = stand.hide, zoom = stand.zoom, map = stand.map, size = stand.size, slash = client.slash }
local function frame() client.tick(0) end
local function still() client.tick(0.5) end
stand.show = function() raw.show() frame() end
stand.hide = function() raw.hide() frame() end
stand.map = function(id) raw.map(id) frame() end
stand.zoom = function(s) raw.zoom(s) still() end
stand.size = function(...) raw.size(...) still() end
-- "map debug" stands for WM.debug()'s lines printed as the removed word printed them (/candle map debug went with
-- M1-055; WM.debug stays and the checks below read its lines)
client.slash = function(text)
  if text == "map debug" then
    local NS = _G.KoboldsCandleNS
    for _, l in ipairs(NS.WorldMap.debug()) do NS.print("map debug: " .. l) end
  else
    raw.slash(text)
  end
  frame()
end

local function said(text) return client.said(text) ~= nil end
local function countSaid(text)
  local n = 0
  for _, l in ipairs(client.chat) do if l:find(text, 1, true) then n = n + 1 end end
  return n
end
local function problems()
  for _, l in ipairs(client.chat) do
    if l:find("an error while", 1, true) or l:find("failed:", 1, true) or l:find("could not", 1, true)
       or l:find("attempt to", 1, true) then return l end
  end
  return nil
end
local function guardClean(label)
  t.eq(#stand.bad, 0, label .. ": nothing mutating called on the game's frames (" .. tostring(stand.bad[1]) .. ")")
  local same, which = stand.unchanged()
  t.ok(same, label .. ": no key added to or changed on the game's tables (" .. tostring(which) .. ")")
end
local function onCanvas(shownOnly)
  local out = {}
  for _, f in ipairs(client.frames) do
    if f.parent == stand.W.canvas and (not shownOnly or f.shown == true) then out[#out + 1] = f end
  end
  return out
end
local function giverOf(NS, key)
  for _, d in ipairs(NS.WorldMarks.view.givers or {}) do
    if d.key == key then return d end
    for _, k in ipairs(d.keys or {}) do if k == key then return d end end
  end
end
local CW, CH = 1002, 668
-- Track held quests through the real path (Game.track, as Candle's Track button and shift-click do). The owner's rule
-- (notes/own-window-plan.md decision 7): with nothing tracked a held quest's objective spots and its in-progress
-- turn-in mark do not show, so every check below that wants spots tracks its quests first. The stand-in client has no
-- call that reads the game's tracking, so this is Candle's own set (trackSrc "own").
local function trackIds(NS, ids, on)
  for _, id in ipairs(ids) do
    local ok, why = NS.Game.track(id, on ~= false)
    t.ok(ok == true, "Game.track(" .. id .. ") from the fixture (" .. tostring(why) .. ")")
  end
end
local function logIds(log)
  local ids = {}
  for _, e in ipairs(log) do if e.id then ids[#ids + 1] = e.id end end
  return ids
end
-- what WorldMarks did with SetPassThroughButtons ({} on a build without the count)
local function passOf(NS) return NS.WorldMarks.stats().pass or {} end
local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6 end

-- ---- the guard itself works ---------------------------------------------------------------------------------------
boot()
WorldMapFrame:SetPoint("CENTER")
WorldMapFrame.added = true
t.ok(#stand.bad == 2 and stand.bad[1] == "WorldMapFrame:SetPoint" and stand.bad[2] == "key written: WorldMapFrame.added",
  "the guard catches a mutating call and a written key")
t.ok(not stand.unchanged(), "the table comparison sees the written key")
-- deny by default (review GM3): a method the stand-in does not name is still caught, through the addon's own guarded
-- calls too; a known getter is not
stand.bad = {}
local canvas0 = WorldMapFrame:GetCanvas()
canvas0:SetIgnoreParentScale(true)
KoboldsCandleNS.WorldMap.get1(WorldMapFrame, "SetUserPlaced", true)
KoboldsCandleNS.Skin.call(canvas0, "SetFlattensRenderLayers", true)
WorldMapFrame:GetLeft()
t.ok(#stand.bad == 3 and stand.bad[1]:find("SetIgnoreParentScale", 1, true) and stand.bad[2]:find("SetUserPlaced", 1, true)
  and stand.bad[3]:find("SetFlattensRenderLayers", 1, true), "the guard catches a method it does not list, a getter passes ("
  .. table.concat(stand.bad, ", ") .. ")")

-- ---- the log used below: quests of Durotar with objectives (real data) ----------------------------------------------
local LOG = {
  { header = true, title = "Durotar" },
  { id = 788, title = "Cutting Teeth", level = 2 },               -- the game gives its count (3 / 12)
  { id = 789, title = "Sting of the Scorpid", level = 3 },        -- no count from the game
  { id = 840, title = "Conscript of the Horde", level = 10 },
}
local FACTS = { [788] = { title = "Cutting Teeth", level = 2, objectives = {
  { text = "3/12 Mottled Boar slain", type = "monster", numFulfilled = 3, numRequired = 12, finished = false } } } }

-- ---- the map closed: no work; then opened ---------------------------------------------------------------------------
local NS = boot({ log = LOG, quests = FACTS })
local M, WM = NS.WorldMarks, NS.WorldMap
-- nothing tracked at first (the stand-in tracks nothing): see the MAPS block for that case; here the log is tracked
t.ok(type(NS.Panel.env().tracked) == "table" and next(NS.Panel.env().tracked) == nil and NS.Panel.env().trackSrc == "own",
  "a known log on a client that cannot read tracking: env.tracked = {} from Candle's own set")
trackIds(NS, logIds(LOG))
t.ok(type(M) == "table" and type(WM) == "table" and type(NS.Marks) == "table", "NS.WorldMarks, NS.WorldMap, NS.Marks are set")
t.ok(NS.WorldPanel == nil, "the side panel (NS.WorldPanel) is retired")
t.eq(M.stats().work, 0, "the map closed: no refresh at load or login")
t.eq(#onCanvas(), 0, "the map closed: no frame of ours on its canvas")
t.ok(stand.secure == 3 and WM.hooks.OnMapChanged == true and WM.hooks.OnCanvasScaleChanged == true and WM.hooks.OnShow == true
  and WM.hooks.OnSizeChanged == true and WM.hooks.OnHide == true,
  "hooked once: OnShow, OnHide, OnSizeChanged (HookScript), OnMapChanged, OnCanvasScaleChanged (hooksecurefunc; Pins.lua's own OnMapChanged is the third)")
client.fire("QUEST_LOG_UPDATE")
client.tick(1)
t.eq(M.stats().work, 0, "a quest event with the map closed: no work")
guardClean("closed")

stand.show()
local v = M.view
t.eq(v.zone, "m1411", "opened on Durotar: Candle's zone m1411")
t.ok(#v.givers >= 5, "giver marks placed (" .. #v.givers .. ")")
t.eq(M.stats().work, 1, "one refresh for the show")
-- a known giver: Gornek (n:3143) at 42.06, 68.33 in the data
local gornek = giverOf(NS, "n:3143")
t.ok(gornek ~= nil, "Gornek has a mark")
local GX, GY = gornek.x, gornek.y
-- the frame's own scale is 1 / s (review GM5): its offsets are in its own units (canvas units = offset x its scale,
-- as Blizzard's pins are placed) and every part inside keeps its size on screen
local function partsOf(f)
  local out = {}
  for _, c in ipairs(client.frames) do if c.parent == f then out[#out + 1] = c end end
  return out
end
for _, s in ipairs({ 1, 2, 4, 0.5 }) do
  stand.zoom(s)
  local d = giverOf(NS, "n:3143")
  local f = d and d.frame
  local p = f and f.point or {}
  local fs = f and (rawget(f, "scale") or 1) or 1
  t.ok(d and p[1] == "CENTER" and p[2] == stand.W.canvas and p[3] == "TOPLEFT" and near(p[4] * fs, GX / 100 * CW)
    and near(p[5] * fs, -(GY / 100 * CH)), "zoom " .. s .. ": Gornek's mark at his place on the canvas (" .. tostring(p[4] * fs) .. ", " .. tostring(p[5] * fs) .. ")")
  t.ok(d and near(fs, 1 / s) and near(d.size * fs * s, 22) and near(f.width * fs * s, 26),
    "zoom " .. s .. ": the frame's scale is 1 / " .. s .. ", the mark 22 px on screen (" .. tostring(d and d.size * fs * s) .. ")")
  local mk = partsOf(f)[1]
  t.ok(mk and near(mk.width * fs * s, 22) and near(mk.height * fs * s, 22),
    "zoom " .. s .. ": the mark's art inside it is 22 px on screen too (" .. tostring(mk and mk.width * fs * s) .. ")")
  t.ok(f and f.parent == stand.W.canvas and f.shown == true, "zoom " .. s .. ": a frame of ours, child of the canvas, shown")
  t.eq(M.view.scale, s, "zoom " .. s .. ": the scale read through GetCanvasScale")
end
stand.zoom(1)
-- frame levels (the owner, 2026-11-19: marks showed in cities only; the game's explored-area layer covers a zone's
-- canvas at an absolute level far above the canvas's own): ours above that layer, under the group members' pins
local L = stand.LEVEL
do
  local lv = M.view.levels
  local EXP, POI, MEM = L.PIN_FRAME_LEVEL_MAP_EXPLORATION, L.PIN_FRAME_LEVEL_AREA_POI, L.PIN_FRAME_LEVEL_GROUP_MEMBER
  t.ok(type(lv) == "table" and lv.spot == POI + 1 and lv.giver == POI + 2 and lv.how:find("AREA_POI", 1, true),
    "levels: from the game's pin level manager, just above the area POI pins (" .. tostring(lv and lv.how) .. ")")
  local lo, hi = math.huge, 0
  for _, d in ipairs(M.view.givers) do
    local l = d.frame.frameLevel
    if type(l) ~= "number" then lo = -1 break end
    lo, hi = math.min(lo, l), math.max(hi, l)
  end
  t.ok(lo > EXP and hi + 2 < MEM, "every giver mark is above the explored-area layer (" .. EXP .. ") and under the group members ("
    .. MEM .. "): " .. tostring(lo) .. " to " .. tostring(hi))
  t.ok(lo >= lv.giver and hi <= lv.giver + 39, "giver marks use at most 40 levels")
  t.ok(lv.flame > hi + 2 and lv.flame < MEM, "the flame pins' level is above the givers, under the group members")
  local b = WM.btn.wiki
  t.ok(b and type(b.frameLevel) == "number" and b.frameLevel > L.PIN_FRAME_LEVEL_AREA_POI_BANNER,
    "the Compendium button is above every pin type of the game's (" .. tostring(b and b.frameLevel) .. ")")
  t.ok(WM.isOurs(gornek.frame) and not WM.isOurs(stand.W.explored), "our frames on the canvas are known as ours")
  local dbg = table.concat(WM.debug(), "\n")
  t.ok(dbg:find("levels: spots " .. (POI + 1), 1, true) and dbg:find("explored layer " .. EXP, 1, true),
    "/candle map debug says the levels and where they came from")
end
-- merged again by on-screen distance
stand.zoom(4)
local nIn = #M.view.givers
stand.zoom(0.3)
local nOut = #M.view.givers
t.ok(nOut < nIn, "zoomed out: marks merged (" .. nOut .. " < " .. nIn .. ")")
t.ok(M.view.merge > 5, "zoomed out: the merge distance grows (" .. tostring(M.view.merge) .. " map units)")
stand.zoom(1)
-- the counts beside a mark and the hover
local busy = nil
for _, d in ipairs(M.view.givers) do if d.count > 1 and (not busy or d.count > busy.count) then busy = d end end
t.ok(busy ~= nil, "a mark with a count")
if busy then
  busy.frame.scripts.OnEnter(busy.frame)
  local L = GameTooltip.lines
  local extra = (busy.hidden or 0) > 0 and 1 or 0       -- "+N more of theirs not on the map" (review MT8)
  t.ok(L[1] == table.concat(busy.givers, ", ") and #L == busy.count + 2 + extra and L[#L] == "Click: show in Candle",
    "hover: the giver, one line a quest, the hint (" .. tostring(L[1]) .. ", " .. #L .. ")")
  t.ok(L[2]:find(":", 1, true) and (L[2]:find("Can take", 1, true) or L[2]:find("Ready to turn in", 1, true) or L[2]:find("In your log", 1, true)
    or L[2]:find("Not yet", 1, true)), "hover: each quest line starts with its mark word (" .. tostring(L[2]) .. ")")
  busy.frame.scripts.OnLeave(busy.frame)
  t.eq(GameTooltip.shown, false, "leaving the mark hides the tooltip")
end
-- a giver with 14 quests (Durotar's 14 first quests, the words built by the same function)
do
  local ids = {}
  for _, id in ipairs(NS.DB.zone("m1411", "H").quests) do if #ids < 14 then ids[#ids + 1] = id end end
  local rows = M.giverTip({ givers = { "Fourteen" }, ids = ids, idx = {} })
  t.ok(#rows == 15 and rows[1].text == "Fourteen" and rows[14].text == "+2 more" and rows[15].text == "Click: show in Candle",
    "a giver with 14 quests: 12 listed, then +2 more (" .. #rows .. ", " .. tostring(rows[14] and rows[14].text) .. ")")
end
-- a chain part and a level in the line
do
  local found = false
  for _, d in ipairs(M.view.givers) do
    for _, r in ipairs(M.giverTip(d)) do
      if r.text:find("%[%d+%]") and r.text:find("%d+/%d+$") then found = true end
    end
  end
  t.ok(found, "hover: a quest line carries its level [n] and its chain part n/m")
end

-- ---- the objective spots of the log's quests ------------------------------------------------------------------------
local byQuest = {}
for _, p in ipairs(M.view.spots) do byQuest[p.quest] = (byQuest[p.quest] or 0) + 1 end
t.ok((byQuest[788] or 0) > 0 and (byQuest[789] or 0) > 0, "spots for both log quests with objectives (" .. tostring(byQuest[788]) .. ", " .. tostring(byQuest[789]) .. ")")
t.ok((byQuest[788] or 0) <= 25 and (byQuest[789] or 0) <= 25, "at most 25 spots an objective")
local s788, s789
for _, p in ipairs(M.view.spots) do
  if p.quest == 788 and not s788 then s788 = p end
  if p.quest == 789 and not s789 then s789 = p end
end
t.ok(s788 and s789 and s788.colour ~= s789.colour and s788.colour == NS.Marks.SPOT_COLOURS[1] and s789.colour == NS.Marks.SPOT_COLOURS[2],
  "one colour a quest, by its place in the log (first, second)")
local same = true
for _, p in ipairs(M.view.spots) do if p.quest == 788 and p.colour ~= s788.colour then same = false end end
t.ok(same, "every spot of a quest in its one colour")
t.ok(s788 and near(s788.frame.point[4], s788.x / 100 * CW) and s788.frame.parent == stand.W.canvas and near(s788.size, M.SPOT_PX),
  "a spot at its place on the canvas, a badge of WorldMarks.SPOT_PX (17) with its rim")
if s788 then
  s788.frame.scripts.OnEnter(s788.frame)
  local L = GameTooltip.lines
  t.ok(L[1] == s788.name and L[2] == "Cutting Teeth  3 / 12", "hover on a spot: the target, the quest and the game's count (" .. tostring(L[2]) .. ")")
end
-- the count the game's map shows is the game's NOW (seen in game 2026-12-14): a kill (no objective finished) builds no
-- new marks, and the mark the game's map drew itself (its own copy) says the new count when hovered again
if s788 then
  client.state.quests[788].objectives[1] = { text = "4/12 Mottled Boar slain", type = "monster", numFulfilled = 4,
    numRequired = 12, finished = false }
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  local again
  for _, p in ipairs(M.view.spots) do if p.quest == 788 and not again then again = p end end
  t.ok(again ~= nil and again.tid ~= nil, "the game's map's own copy of the mark carries its objective")
  again.frame.scripts.OnEnter(again.frame)
  t.eq(GameTooltip.lines[2], "Cutting Teeth  4 / 12", "a kill: the mark the game's map drew says the new count (4 / 12)")
  client.state.quests[788].objectives[1] = { text = "3/12 Mottled Boar slain", type = "monster", numFulfilled = 3,
    numRequired = 12, finished = false }
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
end
if s789 then
  local rows = M.spotTip(s789)
  t.ok(rows[2].text == "Sting of the Scorpid", "hover on a spot without a count from the game: the quest alone (" .. tostring(rows[2].text) .. ")")
end
-- the stand-in widgets answer SetMouseClickEnabled with a no-op: the spot keeps the mouse for its hover; without the
-- call it takes none (both checked here)
t.ok(s788 and s788.frame.mouse == true and s788.frame.SetMouseClickEnabled ~= nil, "a spot: hover kept where clicks can be turned off")

-- ---- the layers --------------------------------------------------------------------------------------------------------
local function counts() return #M.view.givers, #M.view.spots end
local g0, sp0 = counts()
local function hasMark(kind) for _, d in ipairs(M.view.givers) do if d.mark == kind then return true end end return false end
t.ok(not hasMark("lock"), "not yet: off by default (no padlock)")
client.slash("map notyet on")
t.ok(hasMark("lock") and #M.view.givers > g0, "/candle map notyet on: padlocks drawn")
t.eq(KoboldsCandleDB.settings.worldMap.notyet, true, "notyet saved")
client.slash("map notyet off")
t.eq(#M.view.givers, g0, "notyet off again")
client.slash("map take off")
t.ok(not hasMark("take"), "take off: no take mark")
client.slash("map log off")
t.eq(#M.view.givers, 0, "take and log off: no giver mark (the log quests' turn-ins were the rest)")
client.slash("map take on")
client.slash("map log on")
t.eq(#M.view.givers, g0, "take and log on again")
client.slash("map spots off")
t.eq(#M.view.spots, 0, "spots off: no spot")
client.slash("map spots on")
t.eq(#M.view.spots, sp0, "spots on again")
client.slash("map unsure on")
local gU = #M.view.givers
t.ok(gU >= g0, "unsure on: the might-be marks join (" .. gU .. ")")
client.slash("map unsure off")
client.slash("map done on")
t.eq(#M.view.givers, g0, "done on: nothing more (View.markers gives no done quests; said in the notes)")
client.slash("map done off")
client.slash("map off")
t.ok(#onCanvas(true) == 0 and M.stats().givers == 0, "/candle map off: nothing of ours on the canvas")
client.slash("map on")
t.eq(#M.view.givers, g0, "/candle map on: back")
client.chat = {}
client.slash("map")
t.ok(said("Candle on the game's map: on (take on, log on, spots on, notyet off, done off, unsure off).") and said("giver marks"),
  "/candle map: the status")
client.chat = {}
client.slash("map debug")
t.ok(said("map debug: map id: 1411, type 3, Candle's zone: m1411") and said("scale 1 (GetCanvasScale)") and said("canvas: 1002 x 668")
  and said("map debug: maximized: false") and said("map debug: tracked: 3 of 3 held quests, from own")
  and said("frames in the pool") and said("last error: none"), "/candle map debug: what the adapter found, and the tracked line")
t.ok(not said("room for the panel") and not said("panel:"), "/candle map debug: no panel line any more")
guardClean("layers")

-- ---- coalescing, the hidden map, a second refresh --------------------------------------------------------------------
local w0, c0 = M.stats().work, M.stats().created
for _ = 1, 6 do client.fire("QUEST_LOG_UPDATE") end
t.eq(M.stats().work, w0, "quest events: nothing at once")
client.tick(0.6)
t.eq(M.stats().work, w0 + 1, "six quest events: one refresh 0.5 s later")
t.eq(M.stats().created, c0, "a second refresh makes no new frame")
client.state.combat = true
client.fire("QUEST_ACCEPTED")
client.tick(0.6)
t.eq(M.stats().work, w0 + 2, "in combat the marks still refresh (our own frames)")
client.state.combat = false
stand.hide()
local wh = M.stats().work
client.fire("QUEST_LOG_UPDATE")
client.fire("UPDATE_FACTION")
client.tick(1)
t.eq(M.stats().work, wh, "the map hidden: quest events do no work")
stand.show()
t.eq(M.stats().work, wh + 1, "shown again: one refresh")
t.eq(M.stats().created, c0, "shown again: no new frame")

-- ---- maps with nothing of ours --------------------------------------------------------------------------------------
stand.map(1414)                                     -- Kalimdor: a continent
t.ok(#M.view.givers == 0 and #onCanvas(true) == 0, "a continent map: nothing of ours")
stand.map(9999)                                     -- a map the client does not know and Candle has no zone for
t.eq(#onCanvas(true), 0, "a map with no zone of Candle's: nothing")
stand.map(1413)
t.eq(M.view.zone, "m1413", "the Barrens: marks for that zone")
stand.map(1411)
t.eq(M.view.zone, "m1411", "and back to Durotar")
guardClean("maps")

-- ---- a click on a giver mark: Candle's window at that giver (the side panel is retired, 2026-11-19) ---------------
local one, many
for _, d in ipairs(M.view.givers) do
  if d.count == 1 and not one then one = d end
  if d.count > 1 and not many then many = d end
end
t.ok(NS.Window.frame() == nil or NS.Window.frame():IsShown() ~= true, "Candle's window closed before the click")
many.frame.scripts.OnClick(many.frame, "LeftButton")
t.ok(NS.Window.frame():IsShown() == true and NS.Window.state.zone == "m1411" and type(NS.Window.state.filter) == "table"
  and NS.Window.state.filter.key == many.key and NS.Window.view.head.filter ~= nil,
  "a click on a mark: Candle's window opens at that zone, its list showing that giver's quests")
NS.Window.toggle(false)
one.frame.scripts.OnClick(one.frame, "LeftButton")
t.ok(NS.Window.frame():IsShown() == true and NS.Window.state.open == true and NS.Window.state.sel == one.ids[1],
  "a mark with one quest: the window opens on that quest's box")
local fBefore = NS.Window.state.filter
many.frame.scripts.OnClick(many.frame, "RightButton")
t.ok(NS.Window.state.filter == fBefore, "a right click does nothing of ours")
NS.Window.toggle(false)
NS.Window.state:back()
t.eq(WM.openMarker(nil), nil, "openMarker without a marker: nothing")
guardClean("click")

-- ---- the one "Compendium" button (slice S10, 2026-12-13: the candle button and its menu came off the game's map) ---
local b = WM.btn.wiki
local bs = b and NS.Skin.state[b]
local fp = bs and bs.fs.point
t.ok(type(b) == "table" and b.parent == stand.W.wm and fp and fp[1] == "TOPLEFT" and fp[2] == stand.W.sc and fp[3] == "TOPLEFT"
  and fp[4] == 44 + 9 and fp[5] == -10 - 4, "the Compendium button: a child of the map window, its own place at the scroll area's top left (44, -10)")
t.eq(bs and bs.fs:GetText(), "Compendium", "its label")
t.ok(WM.button == nil and WM.menu == nil and WM.placeButton == nil and WM.buttonAt == nil and WM.paintMenu == nil, "the candle button's menu and placing are gone")
-- nothing else of ours on the map window outside its canvas: the button only (the marks on the canvas wait for D1)
do
  local mine = {}
  -- shown or not: the stand-in makes a frame hidden, the game makes it shown (the button is never shown by hand)
  for _, f in ipairs(client.frames) do
    if f.parent == stand.W.wm or f.parent == stand.W.sc then mine[#mine + 1] = f end
  end
  t.ok(#mine == 1 and mine[1] == b, "the map window holds one frame of ours outside its canvas: the button (" .. #mine .. ")")
end
-- the game's ways to show, hide or toggle its map record every call while the button is pressed: a click of ours
-- must reach none of them (review of S10, Should 2: only WM.openGame, the "Game's map" chip, may)
local gameWays = { "ToggleWorldMap", "ShowUIPanel", "HideUIPanel", "ToggleFrame" }
local gameCalls, savedWays = {}, {}
for _, n in ipairs(gameWays) do
  savedWays[n] = rawget(_G, n)
  _G[n] = function() gameCalls[#gameCalls + 1] = n end
end
-- its click with the hub off: the Compendium opens and closes, as before
local Hub, Comp = NS.Hub, NS.Compendium
t.ok(type(Hub) == "table" and Hub.on() == false, "(the hub is off)")
t.ok(not Comp.shown(), "(the Compendium is closed)")
b.scripts.OnClick(b, "LeftButton")
t.ok(Comp.shown() and not NS.Window.frame():IsShown(), "hub off: the click opens the Compendium")
t.eq(WM.pressCompendium(), "compendium", "hub off: what was asked is the Compendium")
t.ok(not Comp.shown(), "a second click closes it")
t.ok(stand.W.wm:IsShown(), "the game's map stays open")
-- its click with the hub on: Candle's window on top, at the map the game's map shows (NS.Hub.showOnMap). The old
-- Compendium frame, open when the hub went on, steps aside (review of S10, Should 1)
Comp.toggle(true)
local oldFrame = rawget(_G, "KoboldsCompendiumWindow")
t.ok(oldFrame and oldFrame:IsShown(), "(hub off: the old Compendium frame is open)")
t.ok(Hub.set(true) == true and Hub.on(), "(the hub switched on)")
-- Hub.set(true) puts an open old frame away itself (Hub.lua); shown again by hand, the state a missed way in leaves
if oldFrame then oldFrame:Show() end
t.ok(oldFrame and oldFrame:IsShown(), "(the hub on, the old frame shown again)")
stand.map(1411)
b.scripts.OnClick(b, "LeftButton")
frame()
t.ok(oldFrame and not oldFrame:IsShown(), "hub on: the click hides the old Compendium frame left open from before")
t.ok(NS.Window.frame():IsShown() and NS.Window.state.zone == "m1411", "hub on: the click opens Candle's window at Durotar, the map shown (" .. tostring(NS.Window.state.zone) .. ")")
t.ok(stand.W.wm:IsShown(), "hub on: the game's map is not closed (nothing of the game's is changed)")
t.ok(Hub.log.last:find("show on map: m1411", 1, true) ~= nil or Hub.log.last:find("go hub", 1, true) ~= nil,
  "the hub was asked for map 1411 (" .. tostring(Hub.log.last) .. ")")
-- the stand-in hub records what is asked: a map we have no zone record of falls back to the hub where it was
local realHub = NS.Hub
local asked = {}
NS.Hub = { on = function() return true end,
  showOnMap = function(spec) asked[#asked + 1] = spec return spec.zone == "m1411", "no map of ours" end,
  go = function(kind) asked[#asked + 1] = "go " .. tostring(kind) return true end }
if oldFrame then oldFrame:Show() end
t.eq(WM.pressCompendium(), "hub map", "a map of ours: the hub's map")
t.ok(oldFrame and not oldFrame:IsShown(), "a hub that hides nothing itself: the click puts the old frame away (Comp.hideOld)")
t.ok(type(asked[1]) == "table" and asked[1].zone == "m1411" and asked[1].map == 1411 and #asked == 1,
  "NS.Hub.showOnMap{ zone = \"m1411\", map = 1411 }, nothing else")
stand.map(1414)
asked = {}
if oldFrame then oldFrame:Show() end
t.eq(WM.pressCompendium(), "hub", "a continent (no zone record of ours): the hub where it was")
t.ok(oldFrame and not oldFrame:IsShown(), "the hub where it was: the old frame put away too")
t.ok(type(asked[1]) == "table" and asked[1].zone == "m1414" and asked[2] == "go hub", "showOnMap answered false, then NS.Hub.go(\"hub\")")
NS.Hub = { on = function() error("boom") end }
t.eq(WM.pressCompendium(), "compendium", "a hub that raises: read as off, the Compendium")
Comp.toggle(false)
NS.Hub = realHub
t.eq(table.concat(gameCalls, ", "), "", "no click of the button showed, hid or toggled the game's map")
for _, n in ipairs(gameWays) do _G[n] = savedWays[n] end
Hub.set(false)
stand.map(1411)
NS.Window.toggle(false)
-- the slash words of the candle button are gone: /candle map button ... only says the usage now
client.chat = {}
client.slash("map button 30 -40")
t.ok(said("/candle map: on | off") and KoboldsCandleDB.settings.worldMap.bx == nil, "/candle map button 30 -40: not a word any more, nothing saved")
t.ok(fp[4] == 44 + 9 and fp[5] == -10 - 4, "and the button has not moved")
-- the Marks menu in Candle's own window (WM.newMenu, the menu's only home now): the same saved switches
NS.Window.toggle(true)
NS.Window.marksMenu(true)
local wmenu = NS.Window.built().marksMenu
local wRow = {}
for _, r in ipairs(wmenu and wmenu.rows or {}) do if r.b.shown then wRow[r.item.key] = r end end
t.ok(wmenu and wmenu.frame.shown == true and wmenu.frame.parent == NS.Window.frame() and wRow.notyet and wRow.allmarks
  and not wRow.window and not wRow.soon and not wRow.levelup and not wRow.minimap,
  "Candle's window: the Marks menu (the layers and the game's map switch), a frame of the window")
t.ok(wRow.take.tick.shown == true and wRow.notyet.tick.shown == false, "ticks follow the layers (not yet: switched off above)")
wRow.notyet.b.scripts.OnClick(wRow.notyet.b)
frame()
t.ok(KoboldsCandleDB.settings.worldMap.notyet == true and wRow.notyet.tick.shown == true and hasMark("lock"),
  "its click saves the switch for both maps: ticked, padlocks drawn on the game's map")
wRow.notyet.b.scripts.OnClick(wRow.notyet.b)
frame()
t.eq(KoboldsCandleDB.settings.worldMap.notyet, false, "a second click switches it back")
t.ok(not hasMark("lock"), "the game's map follows at once (no padlock)")
local winLock = false
for _, d in ipairs(NS.Window.view.markers or {}) do if d.mark == "lock" then winLock = true end end
t.ok(not winLock and wRow.notyet.tick.shown == false, "and Candle's own map too (no padlock, unticked)")
wRow.allmarks.b.scripts.OnClick(wRow.allmarks.b)
frame()
t.ok(WM.on() == false and #onCanvas(true) == 0, "the game's map switch in the Marks menu: all marks off there")
wRow.allmarks.b.scripts.OnClick(wRow.allmarks.b)
frame()
t.ok(WM.on() == true and #M.view.givers > 0, "and on again")
-- GM11: an entry that raises while the menu is painted: kept for the debug line, no Lua error in front of the player
wRow.take.item.click = function() error("boom") end
local okR = pcall(wRow.take.b.scripts.OnClick, wRow.take.b)
client.chat = {}
client.slash("map debug")
t.ok(okR and said("last error: menu (take): ") and said("boom"), "GM11: a failing menu entry is caught and said in the debug line")
t.ok(said("Compendium button: on the canvas's parent at 44, -10"), "the debug line says where the Compendium button is")
NS.Window.marksMenu(false)
NS.Window.toggle(false)
-- WM.setSoon(n): exactly n when n is one of SOON_STEPS, one change signal; anything else leaves it alone (the settings
-- panel's way in; the menu's "soon" entry went with the candle button)
do
  local heard, changed = 0, 0
  NS.WorldMap.listen(function(w) if w == "settings" then heard = heard + 1 end end)
  local G = NS.Game
  local keepCh = G.changed
  G.changed = function(...) changed = changed + 1 return keepCh(...) end
  t.ok(type(NS.WorldMap.setSoon) == "function", "WM.setSoon exists")
  t.eq(NS.WorldMap.setSoon(10), 10, "setSoon(10) returns 10")
  t.eq(KoboldsCandleDB.settings.soon, 10, "and saves it under settings.soon")
  t.ok(heard == 1 and changed == 1, "one settings signal and one Game.changed (" .. heard .. ", " .. changed .. ")")
  t.eq(NS.WorldMap.setSoon(4), 10, "setSoon(4): not a step, nothing changes")
  t.eq(NS.WorldMap.setSoon("x"), 10, "setSoon(\"x\"): nothing changes")
  t.ok(heard == 1 and changed == 1, "and no signal for a refused value")
  t.eq(NS.WorldMap.setSoon(10), 10, "the same value again")
  t.ok(heard == 1, "sends no second signal")
  NS.WorldMap.setSoon(5)
  G.changed = keepCh
end
t.ok(not problems(), "no error said: " .. tostring(problems()))
guardClean("button")

-- ---- the caps --------------------------------------------------------------------------------------------------------
local BIG = { { header = true, title = "Durotar" } }
for _, id in ipairs({ 837, 818, 96821, 791, 817, 788, 789, 827, 4402, 813, 784, 792, 835, 815, 816, 825, 834 }) do
  BIG[#BIG + 1] = { id = id, title = "q" .. id, level = 5 }
end
NS = boot({ log = BIG })
NS.Marks.SPREAD = 0          -- MARKS2: the caps are checked without the badges' spread (it alone keeps these under 300)
M = NS.WorldMarks
trackIds(NS, logIds(BIG))
stand.show()
local per, total = {}, #M.view.givers + #M.view.spots
for _, p in ipairs(M.view.spots) do
  local k = p.quest .. ":" .. tostring(p.objective)
  per[k] = (per[k] or 0) + 1
end
local most = 0
for _, n in pairs(per) do if n > most then most = n end end
t.ok(most == 25, "a busy objective is thinned to 25 spots (" .. most .. ")")
t.ok(total == 300, "300 frames in all (" .. total .. ": " .. #M.view.givers .. " givers first)")
t.eq(#onCanvas(true), 300, "300 frames of ours shown on the canvas")
local made = M.stats().created
stand.zoom(2)
t.eq(M.stats().created, made, "a second refresh (zoom) makes 0 new frames")
t.eq(#onCanvas(), made, "the pool is all there is")
guardClean("caps")

-- ---- another addon that marks the map -------------------------------------------------------------------------------
NS = boot({ addons = { "Questie" } })
client.chat = {}
stand.show()
stand.hide()
stand.show()
local line = client.said("Another addon also marks quests on the map")
t.ok(countSaid("Another addon also marks quests on the map") == 1 and line:find("/candle map off hides Candle's", 1, true),
  "another map addon loaded: said once")
t.ok(not line:find("Questie", 1, true), "the line does not name it")
guardClean("other addon")

-- ---- saved settings with junk ----------------------------------------------------------------------------------------
NS = boot({ settings = { worldMap = { on = "yes", take = 5, spots = false, notyet = "x", bx = "x", by = 99999 }, worldPanel = "no" } })
WM = NS.WorldMap
t.ok(WM.on() == true and WM.layer("take") == true and WM.layer("spots") == false and WM.layer("notyet") == false,
  "junk saved values read back as the defaults (a real false kept)")
local sv = KoboldsCandleDB.settings.worldMap
t.ok(sv.on == nil and sv.take == nil and sv.notyet == nil and sv.spots == false, "junk values removed from the saved table")
t.eq(KoboldsCandleDB.settings.worldPanel, nil, "the retired side panel's saved switch is removed (review MT16 e)")
-- worldMap.bx / by (the candle button's place, gone with it in slice S10) are left unread: a saved one errs nothing
stand.show()
local wb = WM.btn.wiki
local wfp = wb and NS.Skin.state[wb].fs.point
t.ok(wfp and wfp[4] == 44 + 9 and wfp[5] == -10 - 4 and sv.bx == "x" and sv.by == 99999,
  "the old button's saved place is left unread: the Compendium button at its own place")
t.ok(not problems(), "and no error (" .. tostring(problems()) .. ")")
t.ok(WM.layer("notyet", "window") == true and WM.layer("spots", "window") == false,
  "Candle's own map: a layer not saved reads as its own default (not yet on), a saved one as saved")

-- ---- everything missing --------------------------------------------------------------------------------------------
NS = boot({ noWorldMap = true, noTip = true, screenW = false, without = { "hooksecurefunc", "C_Map", "C_QuestLog" } })
client.chat = {}
for _, words in ipairs({ "map", "map debug", "map on", "map spots off" }) do
  local ok, err = pcall(client.slash, words)
  t.ok(ok, "no map window: /candle " .. words .. " runs (" .. tostring(err) .. ")")
end
t.ok(said("map window: not loaded"), "no map window: the debug line says so")
t.ok(not problems(), "no map window: no error (" .. tostring(problems()) .. ")")
t.eq(NS.WorldMarks.stats().work, 0, "no map window: no work")
-- no pin level manager: above the highest shown child of the canvas that is not ours (a hidden pin does not count)
NS = boot({ log = LOG, quests = FACTS, stand = { noManager = true } })
stand.show()
do
  local lv = NS.WorldMarks.view.levels
  local MEM = stand.LEVEL.PIN_FRAME_LEVEL_GROUP_MEMBER
  t.ok(#NS.WorldMarks.view.givers >= 5 and lv.spot == MEM + 1 and lv.giver == MEM + 2 and lv.how:find("highest child", 1, true),
    "no manager: marks above the canvas's highest shown child (" .. tostring(lv.how) .. ")")
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  stand.zoom(2)
  t.eq(NS.WorldMarks.view.levels.giver, MEM + 2, "no manager: a second and third refresh do not climb over our own frames")
  t.eq(NS.WorldMap.btn.wiki.frameLevel, MEM + 70, "no manager: the Compendium button above them")
  guardClean("no manager")
end
-- neither a manager nor children: the canvas's own level + 50 / 60, as before
NS = boot({ log = LOG, quests = FACTS, stand = { noManager = true, noPins = true } })
stand.show()
do
  local lv = NS.WorldMarks.view.levels
  t.ok(lv.spot == 8 + 50 and lv.giver == 8 + 60 and lv.top == 8 + 150 and lv.how:find("a guess", 1, true),
    "no manager, no pins: the canvas's level + 50 / 60 / 150 (" .. tostring(lv.how) .. ")")
  guardClean("no manager, no pins")
end
-- the level cap, and a level out of range
do
  NS = boot({ log = LOG, quests = FACTS })
  local A = NS.WorldMap.adapter
  local was = stand.LEVEL.PIN_FRAME_LEVEL_AREA_POI
  stand.LEVEL.PIN_FRAME_LEVEL_AREA_POI = 9890
  local lv = A.levels()
  t.ok(lv.top + 10 <= A.MAX_LEVEL and lv.spot < lv.giver and lv.giver < lv.flame and lv.flame < lv.top,
    "levels near the client's top are moved down together (" .. lv.spot .. " .. " .. lv.top .. ")")
  stand.LEVEL.PIN_FRAME_LEVEL_AREA_POI = 99999
  t.ok(A.pinLevel(nil, "PIN_FRAME_LEVEL_AREA_POI") == nil and A.levels().base == stand.LEVEL.PIN_FRAME_LEVEL_GOSSIP,
    "a level out of range is not believed (the next type's is used)")
  stand.LEVEL.PIN_FRAME_LEVEL_AREA_POI = was
  guardClean("levels asked directly")
end

-- ---- the owner's Ashenvale (2026-11-19): four log quests above "You can take", a list two wheel notches down ----------
do
  NS = boot({ stand = { map = 1440 }, log = {
    { header = true, title = "Ashenvale" },
    { id = 216, title = "Between a Rock and a Thistlefur", level = 24 }, { id = 6462, title = "Troll Charm", level = 24 },
    { header = true, title = "Blackfathom Deeps" },
    { id = 6563, title = "The Essence of Aku'Mai", level = 22 }, { id = 6921, title = "Amongst the Ruins", level = 27 },
    { header = true, title = "The Barrens" },
    { id = 6543, title = "The Warsong Reports", level = 19 }, { id = 4921, title = "Lost in Battle", level = 20 } } })
  stand.show()
  -- (the side panel showed it until it was retired; Candle's own window lists the same rows)
  NS.Window.state:setZone("m1440", "pick")
  NS.Window.toggle(true, true)     -- keep: a plain open starts fresh at the character's zone (owner, 2026-11-19)
  local P2 = { state = NS.Window.state, panel = NS.Window.panel() }
  local v = P2.panel.view
  t.ok(P2.state.zone == "m1440" and v.heads[1] and v.heads[1].key == "log" and v.heads[1].n == 5,
    "Ashenvale: In your log first, five quests (two of Ashenvale, two of Blackfathom Deeps, one of the Barrens with its deliveries here): "
      .. tostring(v.heads[1] and v.heads[1].n))
  local warsong, lost
  for _, r in ipairs(v.rows) do
    local row = r.row or r
    if (r.id or row.id) == 6543 then warsong = true end
    if (r.id or row.id) == 4921 then lost = true end
  end
  t.ok(warsong and not lost, "The Warsong Reports (objectives on this map) is listed; Lost in Battle (nothing here) is not")
  t.ok(v.clips == true and v.listOff == 0, "the list cuts its rows at its edge; not scrolled")
  local whole = #v.rows
  P2.state:scrollList(-1, 120)
  v = P2.panel.view
  t.ok(v.listOff > 0 and v.listOff <= v.listMax, "one wheel notch: scrolled (" .. tostring(v.listOff) .. " of " .. tostring(v.listMax) .. ")")
  local headLog = false
  for _, hd in ipairs(v.heads) do if hd.key == "log" then headLog = true end end
  t.ok(#v.rows >= whole - 2 and (v.listOff >= 28 and not headLog or headLog),
    "scrolled: rows half out of the list are still drawn (" .. #v.rows .. " of " .. whole .. ")")
  NS.Window.toggle(false)
  guardClean("Ashenvale")
end

-- ---- where an objective is got: always in the quest box, the item's own tooltip on hover -----------------------------
do
  NS = boot({ stand = { map = 1454 }, log = { { header = true, title = "Mage" }, { id = 1944, title = "Waters of Xavian", level = 26 } } })
  stand.show()
  NS.Window.toggle(true)
  local P2 = { state = NS.Window.state, panel = NS.Window.panel() }
  local wl = NS.Box.objectiveWhere(1944, NS.Panel.env())
  t.ok(#wl == 1 and wl[1].kind == "item" and wl[1].id == 7268 and wl[1].text == "Found in Xavian Waterfall \194\183 Ashenvale",
    "Waters of Xavian: the sample is found in Xavian Waterfall, Ashenvale (" .. tostring(wl[1] and wl[1].text) .. ")")
  local w2 = NS.Box.objectiveWhere(896, NS.Panel.env())
  t.ok(w2[1] and w2[1].text:find("^Drops from Venture Co%. ") and w2[1].text:find("The Barrens %(%+2 more%)$") and w2[1].more == 2,
    "Miner's Fortune: the likeliest dropper, its zone, and how many more (" .. tostring(w2[1] and w2[1].text) .. ")")
  local w3 = NS.Box.objectiveWhere(216, NS.Panel.env())
  t.ok(#w3 == 2 and w3[1].kind == "npc" and w3[1].text:find("^Ashenvale: %d+ known spots"),
    "a creature objective: its zone and known spots (" .. tostring(w3[1] and w3[1].text) .. ")")
  P2.state:openQuest(1944)
  local ob = P2.panel.view.objectives or {}
  t.ok(ob[1] and ob[1].where == wl[1].text and ob[1].tipItem == 7268,
    "the quest box's first view carries the line under the objective (" .. tostring(ob[1] and ob[1].where) .. ")")
  local hit
  for _, f in ipairs(client.frames) do
    local s = NS.Skin.state[f]
    if type(s) == "table" and s.item == 7268 and f.shown ~= false then hit = f end
  end
  t.ok(hit ~= nil, "a hover area lies over the objective and its where line")
  if hit then
    hit.scripts.OnEnter(hit)
    local T = _G.GameTooltip
    local all = table.concat(T.lines, " | ")
    t.ok(T.item == 7268 and T.shown == true and all:find("Found in Xavian Waterfall", 1, true) and all:find("Ashenvale", 1, true),
      "hover: the game's own item tooltip, with where it is found under it (" .. all .. ")")
    hit.scripts.OnLeave(hit)
    t.eq(T.shown, false, "leaving hides it")
  end
  guardClean("where")
end
-- a finished objective has no where line; a client whose tooltip lacks SetItemByID shows Candle's lines
do
  NS = boot({ stand = { map = 1454 }, log = { { header = true, title = "Mage" }, { id = 1944, title = "Waters of Xavian", level = 26 } },
    quests = { [1944] = { title = "Waters of Xavian", level = 26, objectives = {
      { text = "Xavian Water Sample: 1/1", type = "item", numFulfilled = 1, numRequired = 1, finished = true } } } } })
  stand.show()
  NS.Window.toggle(true)
  NS.Window.open(1944)
  local ob = NS.Window.panel().view.objectives or {}
  t.ok(ob[1] and ob[1].done == true and ob[1].where == nil, "a finished objective: no where line")
  local T = _G.GameTooltip
  T.SetItemByID = nil
  t.eq(NS.QuestSheet.itemTip({}, 7268, { { text = "x" } }), false, "no SetItemByID: the caller shows Candle's own lines")
end

-- the map arrives later (on demand)
stand.build(client, {})
client.fire("ADDON_LOADED", "Blizzard_WorldMap")
stand.show()
t.ok(#NS.WorldMarks.view.givers > 0, "the map loaded later: hooked and marked when it opens")
guardClean("late load")

NS = boot({ stand = { wmWithout = { GetCanvas = true } } })
client.chat = {}
stand.show()
stand.hide()
stand.show()
t.eq(countSaid("Candle cannot put its marks on the game's map (the map has no GetCanvas)"), 1, "no GetCanvas: one chat line, once")
t.eq(#onCanvas(), 0, "no GetCanvas: nothing drawn")
client.chat = {}
client.slash("map debug")
t.ok(said("calls: GetCanvas no") and said("canvas: none"), "no GetCanvas: the debug line says so")
guardClean("no canvas")

NS = boot({ stand = { wmWithout = { GetCanvasScale = true, OnCanvasScaleChanged = true, IsMaximized = true, OnMapChanged = true },
  canvasWithout = { GetScale = true } }, noTip = true })
stand.show()
t.ok(#NS.WorldMarks.view.givers > 0 and NS.WorldMarks.view.scale == 1, "no scale call: placed at scale 1")
t.ok(NS.WorldMap.hooks.OnCanvasScaleChanged == "missing" and NS.WorldMap.hooks.OnMapChanged == "missing", "the missing hooks are recorded")
local d1 = NS.WorldMarks.view.givers[1]
local okTip = pcall(d1.frame.scripts.OnEnter, d1.frame)
t.ok(okTip and NS.Skin.tipLast and NS.Skin.tipLast[1].text == table.concat(d1.givers, ", "), "no GameTooltip: Candle's own tooltip box")
t.ok(not problems(), "no scale call, no tooltip: no error (" .. tostring(problems()) .. ")")
guardClean("no scale")

-- junk answers: strings, nil, 0, negative sizes
NS = boot({ stand = { junk = true } })
client.chat = {}
local okJ, errJ = pcall(function()
  stand.show()
  stand.zoom(2)
  stand.map(1413)
  stand.size(10, 10)
  client.slash("map debug")
  NS.WorldMarks.refresh("test")
end)
t.ok(okJ, "junk answers: no error (" .. tostring(errJ) .. ")")
t.ok(not problems(), "junk answers: nothing said as an error (" .. tostring(problems()) .. ")")
guardClean("junk")

-- the mouse calls: the right button passed through on a giver mark; a client without SetMouseClickEnabled
NS = boot({ log = LOG, quests = FACTS })
trackIds(NS, logIds(LOG))
local pass, CF = {}, _G.CreateFrame
_G.CreateFrame = function(...)
  local f = CF(...)
  f.SetPassThroughButtons = function(self, ...) pass[#pass + 1] = { self, ... } end
  f.SetMouseClickEnabled = function() error("not on this client") end
  return f
end
stand.show()
_G.CreateFrame = CF
local gv, sp = NS.WorldMarks.view.givers[1], NS.WorldMarks.view.spots[1]
t.ok(#pass > 0 and pass[1][2] == "RightButton" and passOf(NS).done == #pass
  and NS.WorldMarks.stats().passRight:find("^yes") ~= nil, "giver marks pass the right button to the map (" .. NS.WorldMarks.stats().passRight .. ")")
t.ok(gv and gv.frame.mouse == true, "a giver mark takes the mouse")
t.ok(sp and sp.frame.mouse == false, "no SetMouseClickEnabled: a spot takes no mouse at all (no hover, the map's clicks pass)")
guardClean("mouse")


-- ==== MAPS (2026-11-19, notes/worldmarks.md 9): ONE model (Marks.lua), two hosts, the tracked rule =================
-- Four held quests of Durotar: 788 and 789 in progress, 4402 in progress, 792 ready to hand in. All four are handed in
-- to the same person (n:3145), and 788, 789, 4402 have objective spots on the map. Tracking goes through the real path
-- (NS.Game.track, Candle's own set on this stand-in client); only the "not known" case (env.tracked nil: an env with no
-- log read) is laid onto the env by hand, because Game.lua never gives nil while the log is known.
do
  local HELD = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 },
    { id = 789, title = "Sting of the Scorpid", level = 3 }, { id = 4402, title = "Galgar's Cactus Apple Surprise", level = 3 },
    { id = 792, title = "Vile Familiars", level = 4, complete = true } }
  NS = boot({ log = HELD, quests = FACTS })
  local Mk, Wm, W = NS.Marks, NS.WorldMarks, NS.Window
  local function env() return NS.Panel.env() end
  -- the tracked set through Game.track (on / off for each held quest named)
  local function track(set)
    for _, id in ipairs({ 788, 789, 4402, 792 }) do NS.Game.track(id, set[id] == true) end
  end
  -- not known: laid onto the (cached) env by hand, as an env with no log read would be; Game.changed() ends it
  local function notKnown()
    local e = env()
    e.tracked, e.trackSrc = nil, nil
  end
  -- both maps painted again (as a quest event or the tracked change event would)
  local function both()
    Wm.refresh("test")
    W.paint()
  end
  local function spotsBy(list)
    local per = {}
    for _, p in ipairs(list or {}) do per[p.quest] = (per[p.quest] or 0) + 1 end
    return per
  end
  local function idsOf(list)
    local s = {}
    for _, d in ipairs(list or {}) do for _, id in ipairs(d.ids or {}) do s[id] = true end end
    return s
  end
  local function spotKey(p) return p.quest .. "@" .. string.format("%.3f,%.3f", p.x, p.y) end
  stand.show()
  W.toggle(true)
  t.eq(W.state.zone, "m1411", "MAPS: Candle's window on Durotar")

  -- as the character comes in: the log known, nothing tracked (the stand-in tracks nothing; trackSrc "own")
  t.ok(type(env().tracked) == "table" and next(env().tracked) == nil and env().trackSrc == "own",
    "at login: env.tracked = {} (never nil while the log is known), Candle's own set on this client")
  t.ok(#Wm.view.spots == 0 and #W.view.places == 0, "at login, nothing tracked: no objective spot on either map")
  local gi0, wi0 = idsOf(Wm.view.givers), idsOf(W.view.markers)
  t.ok(gi0[792] and wi0[792] and not gi0[788] and not wi0[788] and not gi0[4402] and not wi0[4402],
    "at login, nothing tracked: the ready \"?\" alone of the held quests")

  -- every held quest in progress tracked through Game.track: all their places, on both maps
  track({ [788] = true, [789] = true, [4402] = true })
  both()
  local g, wv = spotsBy(Wm.view.spots), spotsBy(W.view.places)
  t.ok(env().trackSrc == "own" and env().tracked[788] and (g[788] or 0) > 0 and (g[789] or 0) > 0 and (g[4402] or 0) > 0 and not g[792],
    "all three in progress tracked: the game's map shows the spots of each (none for the ready one)")
  t.ok(wv[788] == g[788] and wv[789] == g[789] and wv[4402] == g[4402] and not wv[792],
    "all tracked: Candle's own map shows the very same spots (" .. tostring(wv[788]) .. ", " .. tostring(wv[789]) .. ", " .. tostring(wv[4402]) .. ")")
  local gi, wi = idsOf(Wm.view.givers), idsOf(W.view.markers)
  t.ok(gi[788] and gi[789] and gi[4402] and gi[792] and wi[788] and wi[789] and wi[4402] and wi[792],
    "all tracked: every held quest's turn-in mark on both maps")

  -- the same model: the same spots (place and quest), the same hover lines, the same givers' quests
  local gs = {}
  for _, p in ipairs(Wm.view.spots) do gs[spotKey(p)] = p end
  local same, n = true, 0
  for _, p in ipairs(W.view.places) do
    n = n + 1
    local q = gs[spotKey(p)]
    if not q or q.colour ~= p.colour or q.name ~= p.name then same = false end
  end
  t.ok(same and n == #Wm.view.spots, "both maps draw the same spots: place, quest, colour, name (" .. n .. ")")
  local p1 = W.view.places[1]
  local gRows, wRows = Wm.spotTip(gs[spotKey(p1)]), W.spotTip(p1)
  local sameTip = #gRows == #wRows
  for i = 1, #gRows do if gRows[i].text ~= wRows[i].text then sameTip = false end end
  t.ok(sameTip and gRows[2].text:find("Cutting Teeth", 1, true) ~= nil, "a spot's hover lines are the same on both maps (" .. tostring(gRows[2] and gRows[2].text) .. ")")
  -- the window's spot frame shows them on hover, takes no click
  local wf = p1.frame
  wf.scripts.OnEnter(wf)
  t.ok(GameTooltip.lines[2] == gRows[2].text, "hover on a spot of Candle's map: the same lines in the game's tooltip")
  wf.scripts.OnLeave(wf)
  -- a giver the two maps did not merge differently: the same quests and the same lines but the click hint
  local gk = {}
  for _, d in ipairs(Wm.view.givers) do if #(d.keys or {}) <= 1 then gk[d.key] = d end end
  local pair
  for i, d in ipairs(W.view.markers) do
    local o = gk[d.key]
    if o and #(d.keys or {}) <= 1 and table.concat(o.ids, ",") == table.concat(d.ids, ",") then pair = { o, d, i } break end
  end
  t.ok(pair ~= nil, "a giver drawn alike on both maps")
  if pair then
    local a = Wm.giverTip(pair[1])
    local b = W.giverTip(W.built().markerPool[pair[3]].marker)
    local alike = #a == #b
    for i = 1, #a - 1 do if a[i].text ~= b[i].text then alike = false end end
    t.ok(alike and a[#a].text == "Click: show in Candle" and b[#b].text == "Click: list only these.",
      "a giver's hover lines are the same on both maps; only the click hint names what a click there does")
  end

  -- tracked: 788 and 789; 4402 not; 792 ready
  track({ [788] = true, [789] = true })
  both()
  g, wv = spotsBy(Wm.view.spots), spotsBy(W.view.places)
  t.ok((g[788] or 0) > 0 and (g[789] or 0) > 0 and not g[4402] and not g[792], "tracked 788 and 789: only their spots on the game's map")
  t.ok(wv[788] == g[788] and wv[789] == g[789] and not wv[4402], "and on Candle's own map")
  gi, wi = idsOf(Wm.view.givers), idsOf(W.view.markers)
  t.ok(gi[788] and gi[789] and not gi[4402] and wi[788] and wi[789] and not wi[4402],
    "an untracked quest in progress: no turn-in mark on either map")
  t.ok(gi[792] and wi[792], "the ready quest's \"?\" shows untracked, on both maps")
  client.chat = {}
  client.slash("map debug")
  t.ok(said("map debug: tracked: 2 of 4 held quests, from own"), "/candle map debug: the tracked count and where it came from")

  -- nothing tracked again (stop tracking both): only what can be taken, and the ready quest's "?"
  track({})
  both()
  t.ok(#Wm.view.spots == 0 and #W.view.places == 0, "nothing tracked: no objective spot on either map")
  gi, wi = idsOf(Wm.view.givers), idsOf(W.view.markers)
  t.ok(gi[792] and wi[792] and not gi[788] and not wi[788] and not gi[4402], "nothing tracked: the ready \"?\" alone of the held quests")
  local takeG, takeW = 0, 0
  for _, d in ipairs(Wm.view.givers) do if d.mark == "take" then takeG = takeG + 1 end end
  for _, d in ipairs(W.view.markers) do if d.mark == "take" then takeW = takeW + 1 end end
  t.ok(takeG > 0 and takeW > 0, "nothing tracked: quests that can be taken still show (" .. takeG .. ", " .. takeW .. ")")
  client.chat = {}
  client.slash("map debug")
  t.ok(said("map debug: tracked: 0 of 4 held quests, from own"), "/candle map debug: 0 tracked, Candle's own set")

  -- the quest open in Candle's quest box shows its places while it is open (and the window is shown)
  W.open(4402)
  frame()
  g, wv = spotsBy(Wm.view.spots), spotsBy(W.view.places)
  t.ok((g[4402] or 0) > 0 and (wv[4402] or 0) > 0 and not g[788], "the open quest (4402, untracked): its spots on both maps while open")
  gi, wi = idsOf(Wm.view.givers), idsOf(W.view.markers)
  t.ok(gi[4402] and wi[4402], "and its turn-in mark")
  -- with 788 tracked too (first in the log), the open quest's spots still come first (review GM4 h / MT14)
  track({ [788] = true })
  client.tick(1)
  g = spotsBy(Wm.view.spots)
  t.ok((g[788] or 0) > 0 and (g[4402] or 0) > 0, "788 tracked and 4402 open: both quests' spots (" .. tostring(g[788]) .. ", " .. tostring(g[4402]) .. ")")
  t.eq(Wm.view.spots[1].quest, 4402, "the open quest's spots are drawn first, before the log's first quest (first under the cap)")
  t.eq(W.view.places[1].quest, 4402, "and first on Candle's own map")
  track({})
  client.tick(1)
  client.chat = {}
  client.slash("map debug")
  t.ok(said("open in Candle: 4402"), "/candle map debug names the open quest")
  W.back()
  frame()
  g, wv = spotsBy(Wm.view.spots), spotsBy(W.view.places)
  t.ok(not g[4402] and not wv[4402], "closed again (Back): its places go")
  -- the window closed and opened again with the quest still open (review MT5): no refresh by hand
  W.open(4402)
  frame()
  t.ok(spotsBy(Wm.view.spots)[4402] ~= nil, "4402 open again: its spots on the game's map")
  W.toggle(false)
  frame()
  t.ok(not spotsBy(Wm.view.spots)[4402], "Candle's window closed: its open quest's places leave the game's map at once")
  W.openQuest(4402)                -- asked for (review S2: keep alone keeps nothing; a plain reopen starts fresh)
  frame()
  t.ok(W.state.open == true and W.state.sel == 4402 and spotsBy(Wm.view.spots)[4402] ~= nil,
    "Candle's window opened again with 4402 kept: its places come back on the game's map")
  t.eq((type(Wm.watchWindow) == "function" and Wm.watchWindow() or nil), "onShown", "with the real Window.onShown: the window's show and hide are heard through it")
  W.back()
  frame()

  -- not known (env.tracked nil: an env with no log read; Game.lua never gives it while the log is known): every held
  -- quest's places, as before the rule, on both maps
  notKnown()
  both()
  t.eq(#Wm.view.spots, #W.view.places, "env.tracked nil (not known): as before the rule, on both maps")
  t.ok(spotsBy(Wm.view.spots)[4402] ~= nil and spotsBy(Wm.view.spots)[788] ~= nil, "not known: every held quest's spots")
  NS.Game.changed()

  -- the rule in the model itself (logic only)
  local e = { log = { [1] = "active", [2] = "ready", [3] = "active" }, tracked = { [1] = true } }
  t.ok(Mk.shows(1, e) and not Mk.shows(3, e) and Mk.shows(3, e, 3) and Mk.shows(3, { log = e.log }),
    "Marks.shows: tracked yes, untracked no, the open quest yes, tracked not known yes")
  local tr = Mk.tracking(e)
  t.ok(tr.known and tr.n == 1 and tr.held == 3 and not Mk.tracking({ log = e.log }).known, "Marks.tracking counts tracked of held")

  -- painting the window's marks is the marks scope: the map is not laid out again
  track({ [788] = true })
  client.tick(1)
  local c0 = W.counts()
  NS.Window.state:openQuest(788)
  NS.Window.state:back()
  local c1 = W.counts()
  t.ok(c1.map == c0.map and c1.marks > c0.marks, "opening and closing a quest repaints the marks, never lays the map out (map paints "
    .. c0.map .. " -> " .. c1.map .. ")")
  W.toggle(false)
  guardClean("MAPS: two hosts, the tracked rule")
end

-- the cap on Candle's own map: the same 300 frames in all, one pool (BIG log: 17 quests of Durotar)
do
  NS = boot({ log = BIG })
  NS.Marks.SPREAD = 0        -- MARKS2: checked at the full cap, without the badges' spread
  local W = NS.Window
  trackIds(NS, logIds(BIG))
  W.toggle(true)
  local v = W.view
  t.ok(#v.markers + #v.places == 300, "Candle's own map: 300 marks and spots in all (" .. #v.markers .. " + " .. #v.places .. ")")
  local pool = #W.built().markerPool
  t.eq(pool, 300, "one pool of 300 frames")
  W.setZone("m1413")
  W.setZone("m1411")
  t.eq(#W.built().markerPool, pool, "other zones and back: no new frame past the cap")
  local spotFrames = 0
  for _, p in ipairs(W.built().markerPool) do if p.role == "spot" and p.b.shown then spotFrames = spotFrames + 1 end end
  t.eq(spotFrames, #W.view.places, "the frames shown as spots are the spots drawn")
  W.toggle(false)
end

-- ==== The reviews' fixes (2026-11-19: review/game-map.md GM1 to GM13, review/waveA-maps-tips.md; worldmarks.md 10) ===
-- shown frames of ours on the game's canvas
local function shownOurs(NS)
  local out = {}
  for _, f in ipairs(onCanvas(true)) do if NS.WorldMap.isOurs(f) then out[#out + 1] = f end end
  return out
end

-- ---- GM1: every signal of one frame is one refresh; a zoom that eases is re-placed, merged once ------------------------
do
  NS = boot({ log = BIG })
  NS.Marks.SPREAD = 0        -- MARKS2: checked at the full cap, without the badges' spread
  M, WM = NS.WorldMarks, NS.WorldMap
  trackIds(NS, logIds(BIG))
  local A = WM.adapter
  local levelsAsked, origLevels = 0, A.levels
  A.levels = function(...) levelsAsked = levelsAsked + 1 return origLevels(...) end
  -- the game opens its map: OnShow, then SetMapID (OnMapChanged), then ResetZoom (OnCanvasScaleChanged), one frame
  -- (Blizzard's WorldMapMixin:OnShow, wow-ui-source, branch forever; not seen on Forever). Before: 3 refreshes.
  stand.game(function()
    stand.W.wm:Show()
    stand.W.wm:SetMapID(1411)
    stand.W.wm:SetCanvasScale(1)
  end)
  t.eq(M.stats().work, 0, "GM1: the map opened: nothing at once (the signals only mark what is dirty)")
  frame()
  t.eq(M.stats().work, 1, "GM1: show + map change + zoom in one frame = ONE refresh on the next frame (was 3)")
  still()
  t.eq(M.stats().work, 1, "GM1: and no second one once the scale is still (the show's refresh used it)")
  local g0 = #M.view.givers + #M.view.spots
  -- a zoom that eases over thirty frames (Blizzard's MapCanvas_ScrollContainerMixin eases currentScale in OnUpdate
  -- and calls OnCanvasScaleChanged on every frame it moves; not seen on Forever)
  local w0, r0, made0 = M.stats().work, (M.stats().rescales or 0), M.stats().created
  for i = 1, 30 do
    stand.game(function() stand.W.wm:SetCanvasScale(1 + i * 0.05) end)
    client.tick(1 / 60)
  end
  local during = M.stats().work - w0
  still()
  local work30, re30 = M.stats().work - w0, (M.stats().rescales or 0) - r0
  t.eq(during, 0, "GM1: while the zoom eases, the model never runs (" .. during .. " refreshes during it)")
  t.eq(work30, 1, "GM1: thirty scale steps over thirty frames = 1 refresh once still (was 30 before the coalescing): " .. work30)
  t.ok(re30 >= 1 and re30 <= 30, "GM1: the frames already drawn are re-placed at most once a frame (" .. re30 .. " re-placings)")
  t.eq(M.stats().created, made0, "GM1: the zoom made no new frame")
  t.eq(M.view.scale, 2.5, "GM1: the marks are for the last scale")
  local d = M.view.givers[#M.view.givers]
  t.ok(d and near((rawget(d.frame, "scale") or 1), 1 / 2.5), "GM1: a mark's frame is at the last scale (" .. tostring(d and rawget(d.frame, "scale")) .. ")")
  -- thirty steps in ONE frame: one re-placing
  local r1 = (M.stats().rescales or 0)
  stand.game(function() for i = 1, 30 do stand.W.wm:SetCanvasScale(2.5 - i * 0.05) end end)
  frame()
  t.eq((M.stats().rescales or 0) - r1, 1, "GM1: thirty scale steps in one frame: one re-placing")
  still()
  t.ok(near(M.view.scale, 1), "GM1: and the model at the new scale once still")
  -- ten size changes over ten frames: one refresh
  local w2 = M.stats().work
  for i = 1, 10 do raw.size(1024 + i, 768 + i) client.tick(1 / 60) end
  still()
  t.eq(M.stats().work - w2, 1, "GM1: ten size changes over ten frames = 1 refresh (was 10)")
  -- a quest event and a layer switched in the same frame: one refresh
  local w3 = M.stats().work
  WM.signal("quest")
  WM.set("notyet", true)
  WM.set("notyet", false)
  frame()
  t.eq(M.stats().work - w3, 1, "GM1: a quest event and two layer switches in one frame = 1 refresh")
  t.eq(#M.view.givers + #M.view.spots, g0, "GM1: the same marks drawn")
  t.eq(levelsAsked, 1, "GM1: the frame levels were read ONCE for this show (" .. levelsAsked .. "; the button, the marks, the zoom and the quest events share them)")
  raw.hide()
  raw.show()
  frame()
  t.eq(levelsAsked, 2, "GM1: and once more when the map opens again")
  A.levels = origLevels
  guardClean("GM1")
end

-- ---- GM2: the right button's pass-through is never asked for in combat --------------------------------------------
do
  NS = boot({ log = LOG, quests = FACTS, events = { "PLAYER_REGEN_ENABLED" } })
  trackIds(NS, logIds(LOG))
  local pass, CF = {}, _G.CreateFrame
  _G.CreateFrame = function(...)
    local f = CF(...)
    f.SetPassThroughButtons = function(self, ...)
      pass[#pass + 1] = { self, ..., combat = client.state.combat == true }
    end
    return f
  end
  client.state.combat = true
  stand.show()                       -- the map opened for the first time in a fight: every frame is made in combat
  local n = #NS.WorldMarks.view.givers + #NS.WorldMarks.view.spots
  local st = NS.WorldMarks.stats()
  t.ok(n > 0 and #pass == 0 and passOf(NS).waiting == st.created, "GM2: frames made in combat: SetPassThroughButtons not called ("
    .. #pass .. " calls, " .. passOf(NS).waiting .. " waiting)")
  client.chat = {}
  client.slash("map debug")
  t.ok(said("frames made in combat wait for its end"), "GM2: /candle map debug says the call waits for the end of combat")
  client.state.combat = false
  client.fire("PLAYER_REGEN_ENABLED")
  local inFight = 0
  for _, p in ipairs(pass) do if p.combat then inFight = inFight + 1 end end
  st = NS.WorldMarks.stats()
  t.ok(#pass == st.created and inFight == 0 and passOf(NS).waiting == 0 and passOf(NS).done == st.created,
    "GM2: combat over: every frame given the call, none in combat (" .. #pass .. " of " .. st.created .. ")")
  client.chat = {}
  client.slash("map debug")
  t.ok(said("right click passes to the map: yes (" .. st.created .. " frames)"), "GM2: the debug line says what was really done")
  -- the end of combat not heard (an event the client refuses): the next refresh out of combat gives the call
  client.state.combat = true
  client.slash("map notyet on")                     -- more marks: new frames, made in combat
  local made = NS.WorldMarks.stats().created
  t.ok(passOf(NS).waiting > 0, "GM2: new frames in a second fight wait too")
  client.state.combat = false
  client.slash("map notyet off")
  t.eq(passOf(NS).waiting, 0, "GM2: the next refresh out of combat gives them the call (" .. made .. " frames)")
  _G.CreateFrame = CF
  -- no InCombatLockdown: called as before, and said
  NS = boot({ log = LOG, quests = FACTS, without = { "InCombatLockdown" } })
  stand.show()
  client.chat = {}
  client.slash("map debug")
  t.ok(said("combat not known (InCombatLockdown missing)"), "GM2: without InCombatLockdown: called anyway, and said")
  guardClean("GM2")
end

-- ---- GM4 / MT2: the frame levels and the left-over frames, read on the FRAMES, on both maps ---------------------------
do
  NS = boot({ log = LOG, quests = FACTS })
  M, WM = NS.WorldMarks, NS.WorldMap
  trackIds(NS, logIds(LOG))
  NS.Pins.add({ kind = "start", map = 1411, x = 40, y = 60, text = "Gornek", key = "n:3143" })
  stand.show()
  local lv = M.view.levels
  local MEM = stand.LEVEL.PIN_FRAME_LEVEL_GROUP_MEMBER
  local spotL, giverLo, giverHi = {}, math.huge, 0
  for _, p in ipairs(M.view.spots) do spotL[p.frame.frameLevel or -1] = true end
  for _, d in ipairs(M.view.givers) do
    giverLo, giverHi = math.min(giverLo, d.frame.frameLevel or -1), math.max(giverHi, d.frame.frameLevel or -1)
  end
  local onlySpot = true
  for l in pairs(spotL) do if l ~= lv.spot then onlySpot = false end end
  t.ok(#M.view.spots > 0 and onlySpot and lv.spot < giverLo, "GM4 a: every spot frame at the spot level, under every giver ("
    .. lv.spot .. " < " .. giverLo .. ")")
  t.ok(giverHi < lv.flame and lv.flame < MEM, "GM4 a: the givers under the flames, the flames under the group members (the arrow)")
  local flame = NS.Pins.world.frames[1]
  t.ok(flame and flame.shown == true and flame.frameLevel == lv.flame and WM.isOurs(flame),
    "GM4 b, c: Pins' flame on the game's map at the flame level, and known as ours (" .. tostring(flame and flame.frameLevel) .. ")")
  local nShown = #shownOurs(NS)
  t.eq(nShown, #M.view.givers + #M.view.spots + 1, "GM4 f: frames of ours shown = marks + spots + the flame")
  client.slash("map spots off")
  t.eq(#shownOurs(NS), #M.view.givers + 1, "GM4 f: spots switched off: their frames are hidden, not left on the map")
  client.slash("map take off")
  t.eq(#shownOurs(NS), #M.view.givers + 1, "GM4 f: take switched off too: left-over giver frames hidden")
  client.slash("map take on")
  client.slash("map spots on")
  -- (GM4 d, the survey's map probe squares, went with the survey: M1-055)
  -- GM4 e: our frames ARE among the canvas's children now; a new show must not climb over them
  local kids = { stand.W.canvas:GetChildren() }
  local ourKids = 0
  for _, c in ipairs(kids) do if WM.isOurs(c) then ourKids = ourKids + 1 end end
  t.ok(ourKids > 10, "GM4 e: the stand-in canvas lists our frames among its children (" .. ourKids .. ")")
  guardClean("GM4 levels")
end
do
  NS = boot({ log = LOG, quests = FACTS, stand = { noManager = true } })
  stand.show()
  local MEM = stand.LEVEL.PIN_FRAME_LEVEL_GROUP_MEMBER
  t.eq(NS.WorldMarks.view.levels.giver, MEM + 2, "GM4 e: no manager: above the game's highest child")
  stand.hide()
  stand.show()
  stand.zoom(2)
  t.eq(NS.WorldMarks.view.levels.giver, MEM + 2, "GM4 e: opened again: still above the game's highest child, not above our own frames")
  t.eq(NS.WorldMap.btn.wiki.frameLevel, MEM + 70, "GM4 e: the Compendium button too")
  guardClean("GM4 e")
end
-- GM4 i: a map the client calls a continent gets nothing, even where Candle has a zone for its id
do
  NS = boot({ log = LOG, quests = FACTS })
  stand.show()
  t.ok(#NS.WorldMarks.view.givers > 0, "GM4 i: Durotar as a zone: marks")
  client.state.maps[1411].mapType = 2
  stand.map(1411)
  t.ok(#NS.WorldMarks.view.givers == 0 and #shownOurs(NS) == 0, "GM4 i: the same map called a continent (type 2): nothing of ours")
  client.state.maps[1411].mapType = 3
  stand.map(1411)
  t.ok(#NS.WorldMarks.view.givers > 0, "GM4 i: a zone again: marks")
end
-- GM4 j: the map already open when Candle hooks it
do
  NS = boot({ log = LOG, quests = FACTS, stand = { shown = true } })
  frame()
  t.ok(NS.WorldMarks.stats().work == 1 and #NS.WorldMarks.view.givers > 0, "GM4 j: the map open at login: marked once it is hooked")
  guardClean("GM4 j")
end

-- ---- MT2 on Candle's own map: spots under the givers under the arrow; nothing left over --------------------------------
do
  NS = boot({ log = BIG })
  UIParent:SetFrameLevel(1)                 -- the window's frames then answer a level (widgets.lua, KC_WIDGET_LEVELS)
  local W = NS.Window
  trackIds(NS, logIds(BIG))
  W.toggle(true)
  local you = W.built().you and W.built().you.frame
  local youL = you and you.frameLevel
  local sLo, sHi, gLo, gHi = math.huge, 0, math.huge, 0
  for _, p in ipairs(W.built().markerPool) do
    if p.b.shown and type(p.b.frameLevel) == "number" then
      if p.role == "spot" then sLo, sHi = math.min(sLo, p.b.frameLevel), math.max(sHi, p.b.frameLevel)
      else gLo, gHi = math.min(gLo, p.b.frameLevel), math.max(gHi, p.b.frameLevel) end
    end
  end
  t.ok(#W.view.places > 0 and sHi < gLo and type(youL) == "number" and gHi < youL,
    "MT2: Candle's map: spots (" .. sHi .. ") under every giver (" .. gLo .. " to " .. gHi .. ") under the arrow (" .. tostring(youL) .. ")")
  local function shownMarks()
    local n = 0
    for _, p in ipairs(W.built().markerPool) do if p.b.shown then n = n + 1 end end
    return n
  end
  t.eq(shownMarks(), #W.view.markers + #W.view.places, "MT2: Candle's map: frames shown = marks + spots")
  NS.WorldMap.set("spots", false)
  t.eq(shownMarks(), #W.view.markers, "MT2: spots switched off: their frames hidden on Candle's map")
  NS.WorldMap.set("spots", true)
  W.setZone("m1413")
  t.eq(shownMarks(), #W.view.markers + #W.view.places, "MT2: another zone: no frame of the last zone left shown")
  W.setZone("m1411")
  -- MT14: a click on a spot frame of Candle's map filters nothing (a spot takes no click)
  local sp = W.view.places[1]
  if sp and sp.frame.scripts.OnClick then sp.frame.scripts.OnClick(sp.frame, "LeftButton") end
  t.ok(sp and not W.state.filter, "MT14: a click on a spot of Candle's map sets no filter")
  W.toggle(false)
  guardClean("MT2")
end

-- ---- GM4 g / MT14: no spots for a quest ready to hand in, nor for an objective the game counts as done ---------------
do
  local HELD2 = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 },
    { id = 792, title = "Vile Familiars", level = 4, complete = true } }
  local FACTS2 = { [788] = { title = "Cutting Teeth", level = 2, objectives = {
    { text = "12/12 Mottled Boar slain", type = "monster", numFulfilled = 12, numRequired = 12, finished = true } } } }
  NS = boot({ log = HELD2, quests = FACTS2 })
  trackIds(NS, { 788, 792 })
  stand.show()
  local per = {}
  for _, p in ipairs(NS.WorldMarks.view.spots) do per[p.quest] = (per[p.quest] or 0) + 1 end
  t.ok(not per[792], "GM4 g: 792 tracked but ready to hand in: no spots (its \"?\" only)")
  t.ok(not per[788], "GM4 g: 788 tracked, its one objective counted done by the game: no spots")
  local ids = {}
  for _, d in ipairs(NS.WorldMarks.view.givers) do for _, id in ipairs(d.ids) do ids[id] = true end end
  t.ok(ids[792], "GM4 g: the ready quest's \"?\" is drawn")
  -- the control: the objective not done gives spots (so the check above can fail)
  client.state.quests[788].objectives[1] = { text = "3/12 Mottled Boar slain", type = "monster", numFulfilled = 3,
    numRequired = 12, finished = false }
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  per = {}
  for _, p in ipairs(NS.WorldMarks.view.spots) do per[p.quest] = (per[p.quest] or 0) + 1 end
  t.ok((per[788] or 0) > 0, "GM4 g: the control: 3 / 12, its spots show (" .. tostring(per[788]) .. ")")
end

-- ---- MT1: a Track click, a shift-click and the game's own tracker each repaint BOTH maps ------------------------------
do
  NS = boot({ log = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 } }, quests = FACTS,
    events = { "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE" } })
  local W, Wm = NS.Window, NS.WorldMarks
  stand.show()
  W.toggle(true)
  local function places() return #Wm.view.spots, #W.view.places end
  local a, b = places()
  t.ok(a == 0 and b == 0, "MT1: nothing tracked: no spots on either map")
  -- 1. Candle's Track button at the foot of the quest box
  W.open(788)
  W.panel().foot.btn.track:Click()
  W.back()
  client.tick(1)
  a, b = places()
  t.ok(W.env().tracked[788] == true and a > 0 and b > 0 and a == b,
    "MT1: Track pressed in Candle: both maps show 788's spots, no refresh by hand (" .. a .. ", " .. b .. ")")
  -- 2. shift-click on its row (stop tracking)
  local function cardOf(id)
    for _, p in ipairs(W.panel().rowPool or {}) do if p.row and p.row.id == id then return p end end
  end
  _G.IsShiftKeyDown = function() return true end
  cardOf(788).b:Click()
  client.tick(1)
  a, b = places()
  t.ok(W.env().tracked[788] == nil and a == 0 and b == 0, "MT1: shift-click: tracking stopped, both maps lose the spots")
  cardOf(788).b:Click()
  client.tick(1)
  a, b = places()
  t.ok(a > 0 and b > 0, "MT1: shift-click again: both maps show them")
  _G.IsShiftKeyDown = nil
  -- 3. the game's own tracker (a client that reads tracking; the watch events: the wiki's names, not seen on Forever)
  local watch = {}
  C_QuestLog.GetQuestWatchType = function(id) return watch[id] and 0 or nil end
  client.fire("QUEST_WATCH_LIST_CHANGED")
  client.tick(1)
  a, b = places()
  t.ok(W.env().trackSrc == "game" and a == 0 and b == 0, "MT1: the game's tracker without 788: no spots on either map")
  watch[788] = true
  client.fire("QUEST_WATCH_LIST_CHANGED")
  client.tick(1)
  a, b = places()
  t.ok(a > 0 and b > 0 and a == b, "MT1: 788 tracked in the game's own tracker: both maps show its spots (" .. a .. ", " .. b .. ")")
  C_QuestLog.GetQuestWatchType = nil
  W.toggle(false)
  guardClean("MT1")
end

-- ---- MT5 with the real Window.onShown (Window.lua's): the open quest follows the window --------------------------------
do
  NS = boot({ log = { { header = true, title = "Durotar" }, { id = 4402, title = "Galgar's Cactus Apple Surprise", level = 3 } } })
  local W, Wm = NS.Window, NS.WorldMarks
  t.ok(type(W.onShown) == "function", "MT5: Window.lua has its own onShown")
  stand.show()
  W.toggle(true)
  W.open(4402)
  frame()
  local function has4402() for _, p in ipairs(Wm.view.spots) do if p.quest == 4402 then return true end end return false end
  t.eq((type(Wm.watchWindow) == "function" and Wm.watchWindow() or nil), "onShown", "MT5: Window.onShown is used when it exists")
  t.ok(has4402(), "MT5: the open quest's places on the game's map")
  W.toggle(false)
  frame()
  t.ok(not has4402(), "MT5 (onShown): the window closed: they go")
  W.openQuest(4402)                -- asked for (review S2: keep alone keeps nothing; a plain reopen starts fresh)
  frame()
  t.ok(W.state.sel == 4402 and has4402(), "MT5 (onShown): opened again with the quest kept: they come back")
  -- the owner's rule (2026-11-19): a plain reopen starts fresh, so no quest is open and its places stay away
  W.toggle(false)
  frame()
  W.toggle(true)
  frame()
  t.ok(W.state.open == false and W.state.sel == false and not has4402(),
    "a plain reopen starts fresh: no quest open, 4402's places stay off the game's map")
  W.toggle(false)
end

-- ---- MT5 fall back: a Window without onShown is heard through hooks on its frame ----------------------------------
-- Window.onShown is taken away just before WorldMarks.lua loads (WorldMarks looks for it at load) and put back once
-- the hooks are on, so this part runs the fall back and nothing else sees the change.
do
  local realLoadfile, saved = loadfile, nil
  _G.loadfile = function(path, ...)
    local chunk, err = realLoadfile(path, ...)
    if chunk and tostring(path):match("WorldMarks%.lua$") then
      local inner = chunk
      chunk = function(...)
        local N = _G.KoboldsCandleNS
        if type(N) == "table" and type(N.Window) == "table" and saved == nil then
          saved = N.Window.onShown
          N.Window.onShown = nil
        end
        return inner(...)
      end
    end
    return chunk, err
  end
  local okBoot, errBoot = pcall(boot, { log = { { header = true, title = "Durotar" }, { id = 4402, title = "Galgar's Cactus Apple Surprise", level = 3 } } })
  _G.loadfile = realLoadfile
  t.ok(okBoot and type(saved) == "function", "MT5 fall back: booted with Window.onShown taken away (" .. tostring(errBoot) .. ")")
  NS = _G.KoboldsCandleNS
  local W, Wm = NS.Window, NS.WorldMarks
  stand.show()
  W.toggle(true)
  W.open(4402)
  frame()
  t.eq((type(Wm.watchWindow) == "function" and Wm.watchWindow() or nil), "hooks", "without Window.onShown: the window's show and hide are heard through hooks on its frame")
  if type(saved) == "function" then W.onShown = saved end   -- put back; the hooks stay the way heard
  local function has4402() for _, p in ipairs(Wm.view.spots) do if p.quest == 4402 then return true end end return false end
  t.ok(has4402(), "MT5 (hooks): the open quest's places on the game's map")
  W.toggle(false)
  frame()
  t.ok(not has4402(), "MT5 (hooks): the window closed: they go")
  W.openQuest(4402)                -- asked for (review S2: keep alone keeps nothing; a plain reopen starts fresh)
  frame()
  t.ok(W.state.sel == 4402 and has4402(), "MT5 (hooks): opened again with the quest kept: they come back")
  W.toggle(false)
  guardClean("MT5 hooks")
end

-- ---- GM5: a client that refuses SetScale on our frames: sizes divided by the scale, as before -------------------------
do
  NS = boot({ log = LOG, quests = FACTS })
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local f = CF(...)
    f.SetScale = function() error("not on this client") end
    return f
  end
  stand.show()
  stand.zoom(2)
  _G.CreateFrame = CF
  local d = NS.WorldMarks.view.givers[1]
  t.ok(d and rawget(d.frame, "scale") == nil and near(d.size * 2, 22) and near(d.frame.width * 2, 26)
    and near(d.frame.point[4], d.x / 100 * CW), "GM5: no SetScale: the mark's size divided by the scale, placed in canvas units ("
    .. tostring(d and rawget(d.frame, "scale")) .. ", " .. tostring(d and d.size) .. ", " .. tostring(d and d.frame.width) .. ", " .. tostring(d and d.frame.point[4]) .. ")")
  guardClean("GM5 fallback")
end

-- ---- GM6 / MT6: spots at the data's "place not known" (-1, -1) are drawn on neither map --------------------------------
do
  NS = boot({ stand = { map = 225 }, log = { { header = true, title = "The Stockade" }, { id = 387, title = "Quell The Uprising", level = 26 } } })
  trackIds(NS, { 387 })
  -- Where.spots no longer gives (-1, -1) (fixed at the source; where_test pins it). Marks' own filter is the second
  -- protection: a stand-in of Where.spots hands it places off the map beside the real ones.
  local realSpots, raw0 = NS.Where.spots, 0
  NS.Where.spots = function(kind, id, map)
    local out = {}
    for _, p in ipairs(realSpots(kind, id, map) or {}) do out[#out + 1] = p end
    out[#out + 1] = { map = map, x = -1, y = -1 }
    out[#out + 1] = { map = map, x = 50, y = 100.5 }
    out[#out + 1] = { map = map, x = 42, y = 58 }       -- one on the map, to show the filter keeps it
    raw0 = raw0 + 2
    return out
  end
  stand.show()
  local W = NS.Window
  W.setZone("m225")
  W.toggle(true)
  local bad = 0
  for _, p in ipairs(NS.WorldMarks.view.spots) do if p.x < 0 or p.y < 0 or p.x > 100 or p.y > 100 then bad = bad + 1 end end
  for _, p in ipairs(W.view.places or {}) do if p.x < 0 or p.y < 0 or p.x > 100 or p.y > 100 then bad = bad + 1 end end
  t.ok(raw0 > 0, "GM6: the stand-in Where.spots handed Marks spots off the map for 387 on map 225 (" .. raw0 .. "), so the check can fail")
  t.eq(bad, 0, "GM6 / MT6: no spot off the map on either map")
  t.ok(#NS.WorldMarks.view.spots > 0 and #(W.view.places or {}) > 0, "GM6: a spot on the map still drawn on both maps ("
    .. #NS.WorldMarks.view.spots .. ", " .. #(W.view.places or {}) .. ")")
  NS.Where.spots = realSpots
  t.ok(type(NS.Marks.onMap) == "function" and not NS.Marks.onMap(-1, -1) and NS.Marks.onMap(0, 100) and not NS.Marks.onMap(50, 100.5), "GM6: Marks.onMap")
  W.toggle(false)
end

-- ---- GM8: a cap cuts the LEAST useful end; more than 39 marks: the most useful keep their own levels -------------------
do
  NS = boot({ log = LOG, quests = FACTS, stand = { map = 1454 } })
  local e = NS.Panel.env()
  local all = NS.Marks.build("m1411", e, { merge = 0, layers = NS.Marks.defaults("game") })
  local five = NS.Marks.build("m1411", e, { merge = 0, layers = NS.Marks.defaults("game"), cap = 5 })
  local same = #five.givers == 5 and five.cut == true
  for i = 1, 5 do
    if not (five.givers[i] and five.givers[i].key == all.givers[#all.givers - 5 + i].key) then same = false end
  end
  t.ok(#all.givers > 5 and same, "GM8 / MT14: a cap of 5 keeps the LAST five of " .. #all.givers .. " (the most useful, drawn on top)")
  -- (with the quests not in the game yet shown, ticket P2-055: without them Orgrimmar has 36 marks, not 42)
  NS.WorldMap.setShowNotInGame(true)
  stand.show()                                  -- Orgrimmar, every layer on, zoomed in: more than 39 marks
  client.slash("map notyet on")
  client.slash("map unsure on")
  client.slash("map done on")
  stand.zoom(1.4)
  local gs = NS.WorldMarks.view.givers
  local lv = NS.WorldMarks.view.levels
  local top = gs[#gs]
  local distinct, seen = true, {}
  for i = math.max(1, #gs - 38), #gs do
    local l = gs[i].frame.frameLevel
    if seen[l] then distinct = false end
    seen[l] = true
  end
  t.ok(#gs > 39 and top.frame.frameLevel == lv.giver + 39 and distinct,
    "GM8: " .. #gs .. " marks: the last (most useful) at giver + 39, the last 39 each on a level of its own")
  t.eq(gs[1].frame.frameLevel, lv.giver + 1, "GM8: the least useful share the lowest level")
end

-- ---- MT8: a mark names only the people whose quests it shows, and says how many of theirs it does not --------------
do
  local HELD = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 },
    { id = 789, title = "Sting of the Scorpid", level = 3 }, { id = 4402, title = "Galgar's Cactus Apple Surprise", level = 3 },
    { id = 792, title = "Vile Familiars", level = 4, complete = true } }
  NS = boot({ log = HELD, quests = FACTS })
  stand.show()
  local d = giverOf(NS, "n:3145")
  local rows = d and NS.WorldMarks.giverTip(d) or {}
  local more
  for _, r in ipairs(rows) do if r.text:find("more of theirs", 1, true) then more = r.text end end
  t.ok(d and (d.hidden or 0) >= 3 and more == "+" .. d.hidden .. " more of theirs not on the map (layers, tracking)",
    "MT8: nothing tracked: the turn-in person's mark says " .. tostring(d and d.count) .. " and that " .. tostring(d and d.hidden)
      .. " more of theirs are not shown (" .. tostring(more) .. ")")
  -- zoomed out, marks merge: every person a mark names has a quest on it (nothing tracked leaves out the quests in
  -- progress, so people who only take those in are left out of a merged mark)
  stand.zoom(0.3)
  local people = {}
  for _, m in ipairs(NS.View.markers("m1411", NS.Panel.env(), {})) do
    local set = {}
    for _, id in ipairs(m.ids) do set[id] = true end
    people[m.key] = set
  end
  local merged, wrong = 0, 0
  for _, g in ipairs(NS.WorldMarks.view.givers) do
    if #(g.keys or {}) > 1 then merged = merged + 1 end
    for _, k in ipairs(g.keys or {}) do
      local hit = false
      for _, id in ipairs(g.ids) do if people[k] and people[k][id] then hit = true end end
      if not hit then wrong = wrong + 1 end
    end
    if #(g.givers or {}) > #(g.keys or {}) then wrong = wrong + 1 end
  end
  t.ok(merged > 0, "MT8: zoomed out, some marks are merged (" .. merged .. ")")
  t.eq(wrong, 0, "MT8: no merged mark names a person none of whose quests it shows")
end

-- ---- GM13 d: the log's order comes from the env (Game.lua's own walk), not a walk of the log on every refresh -------
do
  NS = boot({ log = LOG, quests = FACTS })
  local A = NS.WorldMap.adapter
  local e = NS.env()
  local want = {}
  for _, x in ipairs(LOG) do if x.id then want[#want + 1] = tostring(x.id) end end
  local got = {}
  for i, id in ipairs(A.logOrder() or {}) do got[i] = tostring(id) end
  t.ok(type(e.logOrder) == "table" and A.logOrder() == e.logOrder, "GM13 d: A.logOrder is the env's list")
  t.eq(table.concat(got, ","), table.concat(want, ","), "GM13 d: in the log's order")
  local walks, GI = 0, C_QuestLog.GetInfo
  C_QuestLog.GetInfo = function(...) walks = walks + 1 return GI(...) end
  stand.show()
  NS.WorldMarks.refresh("asked")
  C_QuestLog.GetInfo = GI
  t.eq(walks, 0, "GM13 d: a refresh with the env known does not walk the log")
end

-- ---- MARKS2 (notes/worldmarks.md 11): the same badges on the game's map, the colours, the hover -------------------
do
  NS = boot({ log = LOG, quests = FACTS })
  trackIds(NS, { 788, 789 })
  stand.show()
  local Mw, W = NS.WorldMarks, NS.Window
  local spots = Mw.view.spots
  local kinds, signs = {}, 0
  for _, p in ipairs(spots) do
    kinds[p.quest .. ":" .. tostring(p.kind)] = true
    if p.badge and p.badge.disc.shown and tostring(rawget(p.badge.sign, "texture")):find("Art\\sign_" .. p.kind, 1, true) then signs = signs + 1 end
  end
  t.ok(#spots > 0 and kinds["788:kill"] and kinds["789:loot"], "MARKS2: the game's map draws badges: 788 kill, 789 loot")
  t.eq(signs, #spots, "MARKS2: each badge on the game's map carries its kind's sign")
  local p = spots[1]
  t.ok(p and near(p.size, Mw.SPOT_PX) and p.badge.rim.width == Mw.SPOT_PX and p.badge.disc.width == Mw.SPOT_PX - 3,
    "MARKS2: a badge of " .. Mw.SPOT_PX .. " px with its rim, the disc 3 less")
  -- zoomed: the frame keeps its size on screen (its own scale), the badge the same size inside it
  stand.zoom(2)
  local q = Mw.view.spots[1]
  t.ok(q and near(q.size, Mw.SPOT_PX) and near(q.frameScale, 0.5) and q.badge.rim.width == Mw.SPOT_PX,
    "MARKS2: zoomed in (canvas scale 2): the badge's frame at scale 1/2, the badge drawn at " .. Mw.SPOT_PX)
  stand.zoom(1)
  -- the same colours as Candle's map and Marks.colourOf
  local agree = true
  for _, s in ipairs(Mw.view.spots) do
    local c = NS.Marks.colourOf(s.quest, NS.Panel.env(), "m1411")
    if not c or c[1] ~= s.colour[1] or c[2] ~= s.colour[2] or c[3] ~= s.colour[3] then agree = false end
  end
  t.ok(agree, "MARKS2: colourOf agrees with every badge on the game's map")
  t.ok(NS.Marks.colourOf(788, NS.Panel.env(), "m1411") and NS.Marks.colourOf(840, NS.Panel.env(), "m1411") == nil,
    "MARKS2: colourOf: 788 has a colour on Durotar's map, 840 (no place there) none")
  W.toggle(true)
  local same = true
  for _, wp in ipairs(W.view.places) do
    if NS.Marks.colourOf(wp.quest, NS.Panel.env(), "m1411") ~= nil and NS.Marks.colourOf(wp.quest, NS.Panel.env(), "m1411")[1] ~= wp.colour[1] then same = false end
  end
  t.ok(same and #W.view.places == #Mw.view.spots, "MARKS2: both maps: the same badges in the same colours")
  -- hover: a badge on the game's map tells Candle's window's state
  local heard = {}
  W.state.setHover = function(self, id) heard[#heard + 1] = id self.hover = id self:emit(NS.State.scopes("hover")) end
  local c0 = W.counts()
  p = Mw.view.spots[1]
  p.frame.scripts.OnEnter(p.frame)
  local c1 = W.counts()
  t.ok(heard[1] == p.quest and W.view.hovered and W.view.hovered.quest == p.quest and W.view.hovered.places > 0,
    "MARKS2: a badge hovered on the game's map: the window's state hears its quest and Candle's map rings its places")
  t.ok(c1.model == c0.model and c1.placed == c0.placed and c1.map == c0.map, "MARKS2: ... without a model or a placing")
  p.frame.scripts.OnLeave(p.frame)
  t.ok(heard[2] == false and W.view.hovered.places == 0, "MARKS2: left: setHover(false), the rings go")
  rawset(W.state, "setHover", false)     -- the real State.setHover exists since LIST2: hide it for this check
  t.ok(pcall(p.frame.scripts.OnEnter, p.frame) and Mw.hover(788) == false, "MARKS2: without setHover nothing is called")
  rawset(W.state, "setHover", nil)
  pcall(p.frame.scripts.OnLeave, p.frame)
  W.toggle(false)
  guardClean("MARKS2")
end

-- ==== WAYBACK (wave B, 2026-11-20): WM.openGame, the game's map from a click of Candle's "Game's map" button ========
-- The game's entry points are stand-ins that play the game (stand.show is allowed); Candle may call only them, never
-- a mutating method of the map window itself (guardClean).
do
  local G = { toggle = 0, panel = 0 }
  local function entries(o)
    o = o or {}
    G.toggle, G.panel = 0, 0
    _G.ToggleWorldMap = (not o.noToggle) and function()
      G.toggle = G.toggle + 1
      if o.toggleRaises then error("blocked") end
      if not o.toggleDud then raw.show() end
    end or nil
    _G.ShowUIPanel = (not o.noPanel) and function(f)
      G.panel = G.panel + 1
      if f == stand.W.wm then raw.show() end
    end or nil
    _G.ToggleFrame = function() error("Candle must not use ToggleFrame") end
    _G.GetBindingKey = function(cmd) if cmd == "TOGGLEWORLDMAP" then return "M" end end
  end
  local NS = boot()
  entries()
  local WM = NS.WorldMap
  t.ok(type(WM.openGame) == "function", "WAYBACK: WM.openGame exists")
  t.ok(not stand.W.wm:IsShown(), "WAYBACK: the game's map starts closed")
  local ok, why = WM.openGame()
  t.ok(ok == true and why == "opened" and stand.W.wm:IsShown(), "WAYBACK: out of combat the game's map opens (" .. tostring(why) .. ")")
  t.ok(G.toggle == 1 and G.panel == 0, "WAYBACK: through the game's own ToggleWorldMap, once; ShowUIPanel not needed")
  ok, why = WM.openGame()
  t.ok(ok == true and why:find("open already", 1, true) and G.toggle == 1, "WAYBACK: already open: nothing called (a toggle would close it)")
  guardClean("WAYBACK open")
  raw.hide()
  -- in combat: refused, the key named
  client.state.combat = true
  ok, why = WM.openGame()
  t.ok(ok == false and why == "in combat: use M", "WAYBACK: in combat refused, the plain key named while it is the game's (" .. tostring(why) .. ")")
  t.eq(G.toggle, 1, "WAYBACK: in combat nothing of the game's is called")
  local realWay = NS.Keys.wayBack
  NS.Keys.wayBack = function() return "CTRL-M" end
  ok, why = WM.openGame()
  t.eq(why, "in combat: use CTRL-M", "WAYBACK: in combat with the map key Candle's: the key + modifier Keys took")
  NS.Keys.wayBack = function() return nil, "no key combination with the map key was free" end
  ok, why = WM.openGame()
  t.ok(ok == false and why:find("in combat: use the game's micro button", 1, true), "WAYBACK: in combat and no key: the micro button")
  NS.Keys.wayBack = realWay
  client.state.combat = false
  -- controller mode: refused
  _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
  ok, why = WM.openGame()
  t.ok(ok == false and why:find("controller mode", 1, true) and G.toggle == 1, "WAYBACK: controller mode refused, nothing called")
  _G.InputUtil = nil
  -- no ToggleWorldMap: the game's panel manager; it raises: the same
  entries({ noToggle = true })
  ok, why = WM.openGame()
  t.ok(ok and G.panel == 1 and stand.W.wm:IsShown(), "WAYBACK: without ToggleWorldMap, ShowUIPanel(WorldMapFrame)")
  raw.hide()
  entries({ toggleRaises = true })
  ok, why = WM.openGame()
  t.ok(ok and G.toggle == 1 and G.panel == 1, "WAYBACK: ToggleWorldMap raised: ShowUIPanel tried after it")
  raw.hide()
  entries({ noToggle = true, noPanel = true })
  ok, why = WM.openGame()
  t.ok(ok == false and why:find("gave no way to open its map", 1, true) and why:find("use M", 1, true),
    "WAYBACK: neither exists: refused, the key named (" .. tostring(why) .. ")")
  entries({ toggleDud = true })
  ok, why = WM.openGame()
  t.ok(ok == false and why:find("did not open", 1, true) and G.panel == 0, "WAYBACK: the toggle ran but the map stayed closed: said, no second call")
  guardClean("WAYBACK fall backs")
  -- the debug line
  entries()
  WM.openGame()
  client.chat = {}
  client.slash("map debug")
  local dbg = table.concat(client.chat, "\n")
  t.ok(dbg:find("game's map button: ToggleWorldMap yes, ShowUIPanel yes, ToggleFrame yes (not used), WorldMapFrame:Show yes (not used), WorldMapMicroButton no (not used)", 1, true) ~= nil,
    "WAYBACK: map debug lists the entry points, the used and the looked-at ones")
  t.ok(dbg:find("key for the map now: M", 1, true)
    and dbg:find("last: ok, opened [ToggleWorldMap ran]", 1, true), "WAYBACK: map debug says the key and the last answer")
  -- review wave B, K2 (the owner decides about the button; only the debug line changes): say plainly when
  -- controller mode was not determined, and how often the button was pressed with the map already open
  t.ok(dbg:find("controller mode NOT DETERMINED (InputUtil.IsGamepadUIEnabled missing): not refused", 1, true) ~= nil,
    "K2: map debug says plainly that controller mode NOT DETERMINED (" .. dbg:match("controller mode[^;]*") .. ")")
  t.ok(dbg:find("with the map already open 1", 1, true) ~= nil, "K2: map debug counts the presses with the map already open")
  _G.InputUtil = { IsGamepadUIEnabled = function() error("no gamepad") end }
  t.ok(WM.openLine():find("controller mode NOT DETERMINED (InputUtil.IsGamepadUIEnabled raised: ", 1, true) ~= nil,
    "K2: a raising IsGamepadUIEnabled is said as such")
  _G.InputUtil = { IsGamepadUIEnabled = function() return false end }
  t.ok(WM.openLine():find("controller mode off", 1, true) ~= nil, "K2: controller mode read: off")
  _G.InputUtil = nil
  raw.hide()

  -- reachable only from a click: every event, slash word, timer and hover calls nothing of it
  NS = boot()
  entries()
  local evs = {}
  for _, f in ipairs(client.frames) do for e in pairs(f.events or {}) do evs[e] = true end end
  local nEv = 0
  for e in pairs(evs) do pcall(client.fire, e) pcall(client.fire, e, 840) nEv = nEv + 1 end
  client.chat = {}
  raw.slash("help")
  local words = {}
  for _, l in ipairs(client.chat) do local w = l:match("/candle (%S+)") if w then words[#words + 1] = w end end
  for _, w in ipairs(words) do
    for _, rest in ipairs({ "", "status", "on", "off", "debug", "map", "game", "open" }) do pcall(raw.slash, w .. " " .. rest) end
  end
  client.run(20, 0.5)
  local snap = {}
  for _, f in ipairs(client.frames) do snap[#snap + 1] = f end
  for _, f in ipairs(snap) do
    local en, le = f.scripts and f.scripts.OnEnter, f.scripts and f.scripts.OnLeave
    if type(en) == "function" then pcall(en, f) end
    if type(le) == "function" then pcall(le, f) end
  end
  t.ok(nEv >= 10 and #words >= 5, "WAYBACK sweep: " .. nEv .. " events, " .. #words .. " slash words")
  t.ok(G.toggle == 0 and G.panel == 0 and NS.WorldMap.opened.asked == 0,
    "WAYBACK sweep: no event, slash command, timer or hover opens the game's map")
  -- static: every file that names openGame names it in its definition, a presence test, or inside an OnClick closure
  local bad = {}
  local list = io.popen(package.config:sub(1, 1) == "\\" and ('dir /b "' .. dir:gsub("/", "\\") .. '\\*.lua" 2>nul')
    or ('ls "' .. dir .. '"/*.lua 2>/dev/null'))
  for name in list:lines() do
    name = name:match("([^/\\]+)$")
    local h = io.open(dir .. "/" .. name, "rb")
    local lines = {}
    for l in (h:read("*a"):gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = (l:gsub("%-%-.*$", "")) end
    h:close()
    for ln, l in ipairs(lines) do
      local s = l:find("openGame", 1, true)
      if s then
        local okHere = (name == "WorldMap.lua" and l:match("^function WM%.openGame%s*%(")) or l:match("isFn%s*%([%w_%.]*openGame%s*%)")
          or l:match("type%s*%([%w_%.]*openGame%s*%)")
        if not okHere then
          for back = ln, 1, -1 do
            local upto = back == ln and lines[back]:sub(1, s - 1) or lines[back]
            if upto:find("function%s*%(") or upto:match("^function ") or upto:match("^local function ") then
              okHere = (upto:find("\"OnClick\"", 1, true) or upto:find("button%s*%(") or upto:find("chip%s*%(")) ~= nil   -- K.chip: a button with a click
              break
            end
          end
        end
        if not okHere then bad[#bad + 1] = name .. ":" .. ln end
      end
    end
  end
  list:close()
  t.eq(#bad, 0, "WAYBACK: openGame is named only in its definition, presence tests and OnClick closures (" .. table.concat(bad, ", ") .. ")")
  -- the check itself sees a bad use
  local probe = "NS.on(\"X\", function() NS.WorldMap.openGame() end)"
  local s = probe:find("openGame", 1, true)
  t.ok(not probe:sub(1, s - 1):find("\"OnClick\"", 1, true), "WAYBACK: the static check would refuse an event handler")
  guardClean("WAYBACK sweep")
  _G.ToggleWorldMap, _G.ShowUIPanel, _G.ToggleFrame, _G.GetBindingKey = nil, nil, nil, nil
end

t.done("world_mock")
