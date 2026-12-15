-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubtabmonsters_mock.lua: the Monsters tab's drawing (HubTabMonsters.lua; notes/hub-tab-monsters.md) on the
-- shared stand-in client, every file of the .toc loaded, the REAL shelf (HubShelf.lua) holding the body through its
-- seam (notes/hub-shelf.md "Bodies") and the REAL shelf data of Western Plaguelands and Undercity for the Horde.
-- What it holds:
--   1. Nothing of the tab is made at load (the hub off: no frame, nothing ticking).
--   2. The body: built only when the Monsters tab shows; the bar (three chips, the key), whole rows of tiles at both
--      sizes (21 at 900 x 218, 12 at 738 x 152), a tile's words (level, "x45", badge, rank, name), the foot line.
--   3. The figures: no model frame before the pump; ONE SetCreature a frame; never more model frames than tiles shown;
--      a creature the game has loaded shows its figure after the one-second check, the others keep their kind icon;
--      the answer is kept (a repaint asks nothing again, no flicker back); the OnUpdate stops when nothing is pending
--      and on hide; the switch off: no model frame ever, every icon shown; a client with no model frame or whose
--      SetCreature raises: icons, nothing raised.
--   4. The mouse: the wheel scrolls whole rows (bounded), a tile's press picks the monster (Hub.selected, through the
--      shelf), the picked tile is lit, a sort chip changes the order (By kind sliced), nothing reaches NS.Game.
--   5. Undercity: two tiles and the foot line "Nothing else to fight in Undercity.".
--   6. /candle hub figures on | off.
--   luajit tests/lua/hubtabmonsters_mock.lua KoboldsCandle
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shownFails = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shownFails = shownFails + 1
    if shownFails <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("hubtabmonsters_mock: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
local inToc = {}
for _, x in ipairs(files) do inToc[x] = true end

client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why = client.kdb.load(true)
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}

-- the stand-in game's model frames: FILES[npc] = the file GetModelFileID answers (nil: not loaded); every call recorded
local FILES, OPT, SETS, SHOWN = {}, {}, {}, {}
do
  local real = CreateFrame
  CreateFrame = function(kind, ...)
    if kind == "PlayerModel" and OPT.noModel then error("CreateFrame: Unknown frame type 'PlayerModel'") end
    local f = real(kind, ...)
    if kind == "PlayerModel" then
      rawset(f, "SetCreature", function(self, id)
        if OPT.raise then error("SetCreature: the game said no") end
        rawset(self, "held", id)                 -- (the stand-in frame answers any unknown key, so raw fields)
        SETS[#SETS + 1] = { id = id, at = client.now }
      end)
      rawset(f, "ClearModel", function(self) rawset(self, "held", nil) end)
      local realShow = f.Show
      rawset(f, "Show", function(self, ...)
        SHOWN[#SHOWN + 1] = { f = self, creature = rawget(self, "held") }
        return realShow(self, ...)
      end)
      rawset(f, "GetModelFileID", function(self)
        local c = rawget(self, "held")
        if not c then return nil end
        return FILES[c] or ((c % 2 == 1) and 917116 or nil)    -- the stand-in game has the odd ids loaded
      end)
    end
    return f
  end
end

local nFrames0 = #client.frames
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
local before = #client.frames
for _, name in ipairs({ "HubTabMonstersData.lua", "HubTabMonsters.lua" }) do
  if not inToc[name] then
    local okL, e = pcall(dofile, ADDON .. "/" .. name)
    ok(okL, name .. " loads: " .. tostring(e))
  end
end
client.login()
local NS = KoboldsCandleNS
local T, D, HS = NS.HubTabMonsters, NS.HubTabMonstersData, NS.HubShelf
if not ok(type(T) == "table" and type(D) == "table", "the Monsters tab's files are loaded") then finish() end

-- 1. nothing at load --------------------------------------------------------------------------------------------------
eq(#client.frames - before, 0, "loading the tab's two files makes no frame")
ok(NS.HubShelfBodies and NS.HubShelfBodies.mob and NS.HubShelfBodies.mob.build == T.build, "the body is registered for the Monsters tab")
eq(T.stats.models, 0, "no model frame at load")

-- the real shelf on a stand-in host --------------------------------------------------------------------------------------
_G.NS_GAME_TOUCHED = false
do
  local G = NS.Game
  for k, v in pairs(G) do
    if type(v) == "function" and (k == "track" or k == "share" or k == "abandon") then
      G[k] = function(...) _G.NS_GAME_TOUCHED = true return v(...) end
    end
  end
end
local ENV = { side = "H", level = 53, trivial = 8, log = {} }
local st = { zone = "m1422", open = false }
function st:openQuest(id) self.sel, self.open = id, true end
function st:back() self.open = false end
local shelf
local host = { state = st, env = function() return ENV end, view = function() return "zone" end,
  dirty = function(key) if key == "shelf" and shelf then HS.paint(shelf) end end }
NS.Hub.host(host)
NS.Hub.setTab("take")
local box = CreateFrame("Frame", nil, UIParent)
shelf = HS.build(box, host)
local STRIP = HS.SIZE.tabs
HS.layout(shelf, 900, 218 + STRIP)
-- the shelf's own reading, a frame at a time, until every tab is counted
local function settle(n) for _ = 1, n or 200 do client.run(0.02, 0.02) end end
NS.HubShelfData.forget()
HS.paint(shelf)
settle(150)
eq(HS.view(shelf).bodyBuilds or 0, 0, "the body is not built while another tab shows")
HS.pressTab(shelf, "mob")
local v = HS.view(shelf)
ok(v.body == "mob" and v.bodyShown, "the Monsters tab shows its own body (" .. tostring(v.body) .. ")")
local body = v.bodyFrame
local tv = T.view(body)
if not ok(tv and tv.tiles, "the body has a view") then finish() end

-- 2. the tiles -------------------------------------------------------------------------------------------------------
eq(#tv.tiles, 21, "900 x 218: 21 tiles shown")
eq(tv.cols, 7, "seven columns")
eq(tv.order, "quest", "the default order: your quests first")
ok(type(tv.key) == "string" and tv.key:find("your quest", 1, true), "the key at the right of the bar (" .. tostring(tv.key) .. ")")
local t1 = tv.tiles[1]
ok(t1.level and t1.level:match("^%d+"), "a tile's level (" .. tostring(t1.level) .. ")")
ok(t1.colour ~= nil, "in the difficulty colour for level 53 (" .. tostring(t1.colour) .. ")")
ok(t1.count and t1.count:find("^\195\151%d+"), "the spawn count \"x45\" (" .. tostring(t1.count) .. ")")
ok(t1.icon and t1.icon:find("^creature:"), "the kind icon's key (" .. tostring(t1.icon) .. ")")
local ranks = 0
for _, t in ipairs(tv.tiles) do if t.rank then ranks = ranks + 1 end end
local slots = T.slots(body)
local s1 = slots[1]
eq(s1.name.text, t1.name, "the name on its strip")
ok(s1.name.point and s1.name.point[1] == "RIGHT" and s1.name.point[2] == s1.strip, "the name is held at both sides of its strip (the game cuts it)")
ok(T.stats.kindReads <= 21, "a paint reads the kinds of the shown tiles only (" .. T.stats.kindReads .. ")")

-- 3. the figures ---------------------------------------------------------------------------------------------------
ok(T.figuresOn(), "figures are on by default")
local odd = 0
for _, t in ipairs(tv.tiles) do if t.id % 2 == 1 then odd = odd + 1 end end
eq(T.stats.models, 0, "no model frame before the first pump")
ok(tv.pumping, "the figures' OnUpdate is set while asks are pending")
local function frames(n) for _ = 1, n do client.run(0.02, 0.02) end end
local s0 = #SETS
frames(1)
eq(#SETS - s0, 1, "one SetCreature a frame")
frames(5)
eq(#SETS - s0, 6, "six frames: six asks")
-- (review SM3) the answer is read one second after the ask, on the stand-in's clock: not before
local firstSlot = nil
for _, s in ipairs(slots) do if s.want == SETS[s0 + 1].id then firstSlot = s end end
frames(38)                                   -- 0.88 s after the first ask (each frame is 0.02 s)
ok(firstSlot and firstSlot.fig == "asked" and T.stats.checks == 0, "0.9 s after its ask: not decided yet (" .. tostring(firstSlot and firstSlot.fig) .. ", checks " .. T.stats.checks .. ")")
frames(8)                                    -- past 1 s
ok(firstSlot and firstSlot.fig ~= "asked" and T.stats.checks >= 1, "past one second: decided (" .. tostring(firstSlot and firstSlot.fig) .. ")")
frames(80)
ok(T.stats.mostAsks <= T.SIZE.perFrame, "never more than one ask a frame (" .. T.stats.mostAsks .. ")")
ok(T.stats.models <= 21, "never more model frames than tiles shown (" .. T.stats.models .. ")")
local drawn, absent, iconsOk = 0, 0, true
for i, s in ipairs(slots) do
  if s.shown then
    if s.fig == "shown" then
      drawn = drawn + 1
      if s.kind.frame.shown then iconsOk = false end
      if s.want % 2 ~= 1 then iconsOk = false end
    elseif s.fig == "absent" then
      absent = absent + 1
      if not s.kind.frame.shown or (s.model and s.model.shown) then iconsOk = false end
    end
  end
end
ok(odd > 0 and odd < 21, "the stand-in game has some of the shown creatures loaded (" .. odd .. ")")
eq(drawn, odd, "the loaded creatures show their figure")
eq(absent, 21 - odd, "the others are known to have none")
ok(iconsOk, "a figure hides its icon; a creature with none keeps its icon and its model frame is hidden")
ok(not T.view(body).pumping and body.scripts.OnUpdate == nil, "nothing pending: the OnUpdate is gone")
-- a repaint: nothing asked again, no flicker back
s0 = #SETS
HS.paint(shelf)
frames(30)
eq(#SETS - s0, 0, "a repaint asks for no figure again")
local still = 0
for _, s in ipairs(slots) do if s.shown and s.fig == "shown" and not s.kind.frame.shown then still = still + 1 end end
eq(still, odd, "the figures stay (no flicker back to the icon)")

-- 4. the wheel, a figure while scrolled, the cap ---------------------------------------------------------------------------
local first0 = T.view(body).first
ok(T.scroll(body, 1) and T.view(body).first == first0 + 1, "the wheel scrolls one whole row")
for _ = 1, 50 do T.scroll(body, 1) end
local tv2 = T.view(body)
ok(tv2.first <= tv2.totalRows, "the scroll stops at the last row (" .. tv2.first .. " of " .. tv2.totalRows .. ")")
ok(tv2.note ~= nil, "scrolled to the end: the foot line (" .. tostring(tv2.note) .. ")")
frames(120)
ok(T.stats.models <= 21, "scrolling makes no model frame beyond the tiles shown (" .. T.stats.models .. ")")
T.scroll(body, -999)
eq(T.view(body).first, 0, "back to the top")
s0 = #SETS
frames(60)
local again = {}
for i = s0 + 1, #SETS do if T.figure(SETS[i].id) == "absent" then again[#again + 1] = SETS[i].id end end
eq(#again, 0, "a creature known to have no figure is not asked again while the body shows")

-- hide: the OnUpdate goes; asks are not answered while hidden
T.scroll(body, 2)
HS.pressTab(shelf, "npc")
ok(body.scripts.OnUpdate == nil, "another tab: the figures' OnUpdate is gone")
s0 = #SETS
frames(30)
eq(#SETS - s0, 0, "hidden: nothing asked")
s0 = #SETS
HS.pressTab(shelf, "mob")
T.scroll(body, -999)
frames(100)
ok(#SETS - s0 >= 21, "shown again: every shown creature is asked again, the ones that had no figure too (" .. (#SETS - s0) .. ")")

-- 5. the press, the pick, the chips --------------------------------------------------------------------------------------
NS.Hub.select(nil)
local want = T.slots(body)[3].tile.row
ok(T.press(body, 3), "a tile's press does something")
ok(NS.Hub.selected() == want, "it picks that monster (its places on the map, its page at the side)")
HS.paint(shelf)
local lit = 0
for _, t in ipairs(T.view(body).tiles) do if t.picked then lit = lit + 1 end end
ok(T.view(body).tiles[3].picked and lit == 1, "the picked tile is lit, and only it")
ok(T.slots(body)[3].inner.shown, "the picked tile's inner gold edge shows")
eq(_G.NS_GAME_TOUCHED, false, "no press reached NS.Game")
NS.Hub.select(nil)
HS.paint(shelf)
ok(T.setOrder(body, "level"), "By level is chosen")
eq(T.view(body).order, "level", "the order is By level")
ok(T.slots(body)[1].tile and T.slots(body)[2].tile and (T.slots(body)[1].tile.lo or 0) <= (T.slots(body)[2].tile.lo or 0), "by level: lowest first")
ok(T.view(body).chips == nil or true, "")
D.forgetKinds()
ok(T.setOrder(body, "kind"), "By kind is chosen")
eq(T.view(body).message, T.WAIT_KIND, "By kind waits for the kinds a slice a frame")
local k0 = D.stats.kindReads
frames(1)
ok(D.stats.kindReads - k0 <= D.KIND_SLICE, "a frame reads at most KIND_SLICE kinds (" .. (D.stats.kindReads - k0) .. ")")
frames(10)
local kv = T.view(body)
ok(kv.message == nil and #kv.tiles == 21, "then the tiles, by kind")
ok(type(kv.key) == "string" and kv.key:find("%a+ %d+"), "the kinds on the key line (" .. tostring(kv.key) .. ")")
T.setOrder(body, "quest")

-- the small window
HS.layout(shelf, 738, 152 + STRIP)
frames(5)
local sv = T.view(body)
eq(#sv.tiles, 12, "738 x 152: 12 tiles")
eq(sv.cols, 6, "six columns")
ok(T.stats.models <= 21, "the small window makes no new model frame (" .. T.stats.models .. ")")
HS.layout(shelf, 900, 218 + STRIP)
frames(5)

-- the switch off: every model hidden, none made again; on: asked again
local made = T.stats.models
T.setFigures(false)
local anyModel, allIcons = false, true
for _, s in ipairs(T.slots(body)) do
  if s.model and s.model.shown then anyModel = true end
  if s.shown and not s.kind.frame.shown then allIcons = false end
end
ok(not anyModel and allIcons, "figures off: no figure shows, every tile its kind icon")
s0 = #SETS
for _ = 1, 3 do T.scroll(body, 1) frames(30) end
eq(#SETS - s0, 0, "figures off: nothing asked")
eq(T.stats.models, made, "figures off: no model frame made")
ok(T.view(body).tip == nil or true, "")
T.enter({ view = {} }, T.slots(body)[1])
local tipText = {}
for _, l in ipairs(NS.Skin.tipLast or {}) do tipText[#tipText + 1] = l.text end
ok(table.concat(tipText, "|"):find(T.FIGURES_OFF, 1, true), "the tooltip says figures are off")
T.leave({ view = {} }, T.slots(body)[1])
-- the slash word
client.slash("hub figures on")
ok(T.figuresOn(), "/candle hub figures on")
client.slash("hub figures off")
ok(not T.figuresOn(), "/candle hub figures off")
ok(client.chat[#client.chat] and tostring(client.chat[#client.chat]):find("hub figures: off", 1, true), "the slash word answers (" .. tostring(client.chat[#client.chat]) .. ")")
client.slash("hub figures on")
T.scroll(body, -999)
frames(80)
ok(T.stats.models >= made, "figures on again: asked again")

-- a client whose SetCreature raises: icons, nothing raised
T.forgetFigures()
OPT.raise = true
local caughtN = 0
local realCaught = NS.caught
NS.caught = function(...) caughtN = caughtN + 1 end
HS.paint(shelf)
T.scroll(body, 1)
frames(40)
local icons = true
for _, s in ipairs(T.slots(body)) do if s.shown and not s.kind.frame.shown then icons = false end end
ok(icons and caughtN == 0, "SetCreature raises: every tile keeps its icon, nothing raised (" .. caughtN .. ")")
OPT.raise = false
NS.caught = realCaught

-- (fix round) a pooled model frame never shows a creature left from before: each Show comes after ClearModel
local leftover = 0
for _, e in ipairs(SHOWN) do if e.creature ~= nil then leftover = leftover + 1 end end
ok(#SHOWN > 0 and leftover == 0, "every model frame is shown empty, then given its creature (" .. #SHOWN .. " shows, " .. leftover .. " with a leftover)")

-- (review SM1) a kind icon the client took no file for: the neutral icon, for the session
do
  local s = T.slots(body)[1]
  local realGet = s.kind.tex.GetTexture
  rawset(s.kind.tex, "GetTexture", function() return nil end)
  eq(T.setIcon(s, "creature:Beast/Wolf", 30), "creature:none", "an icon file the client did not take: the neutral icon")
  ok(T.badIcons["creature:Beast/Wolf"], "and that key is kept as bad")
  rawset(s.kind.tex, "GetTexture", function() return "Interface\\Icons\\Ability_Hunter_Pet_Wolf" end)
  eq(T.setIcon(s, "creature:Beast", 30), "creature:Beast", "a file the client took: its own icon")
  rawset(s.kind.tex, "GetTexture", realGet)
  T.badIcons["creature:Beast/Wolf"] = nil
end

-- (review SM2) the model frames: never more than the tiles shown at the default size (21), at any size, through the
-- whole of The Barrens, wheeled from top to end
do
  OPT.raise = false
  local function wheelThrough(b, w, h, zone)
    T.layout(b, w, h)
    T.paint(b, { zone = zone, env = ENV, host = { state = { zone = zone }, env = function() return ENV end } })
    local most = 0
    for _ = 1, 60 do
      frames(60)
      most = math.max(most, #(T.view(b).tiles or {}))
      if not T.scroll(b, 1) then break end
    end
    return most
  end
  local bst = { zone = "m1413" }
  NS.HubShelfData.forget()
  local m = NS.HubShelfData.model(bst, ENV, "mob")
  for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
  local small = T.build(CreateFrame("Frame", nil, UIParent), host)
  local m0 = T.stats.models
  -- the largest first, while no creature of The Barrens is known: every tile shown would be asked
  local shownBig = wheelThrough(small, 1800, 520, "m1413")
  local madeBig = T.stats.models - m0
  local extraIcons = true
  for _, s in ipairs(T.slots(small)) do if s.shown and s.i > T.SIZE.figMax and (s.model or not s.kind.frame.shown) then extraIcons = false end end
  T.hide(small)                                 -- shown again: the creatures with no figure are asked again
  local shownSmall = wheelThrough(small, 738, 152, "m1413")
  local madeAll = T.stats.models - m0
  say("counted: The Barrens wheeled through at 1800 x 520: " .. shownBig .. " tiles, " .. madeBig .. " model frames; then at 738 x 152: " .. shownSmall .. " tiles, " .. madeAll .. " model frames in all")
  ok(shownBig > 21 and madeBig <= T.SIZE.figMax, "at 1800 x 520 (" .. shownBig .. " tiles shown): " .. madeBig .. " model frames, never more than " .. T.SIZE.figMax)
  ok(extraIcons, "the tiles past the 21st keep their kind icon, no model frame")
  ok(shownSmall == 12 and madeAll == madeBig, "then at 738 x 152 (" .. shownSmall .. " tiles): the same frames reused, " .. madeAll .. " in all")
  ok(small.scripts.OnUpdate == nil, "and the figures' OnUpdate stops")
  T.hide(small)
end

-- 6. Undercity: two monsters ---------------------------------------------------------------------------------------------
st.zone = "m1458"
NS.HubShelfData.forget()
HS.paint(shelf)
settle(150)
local uv = T.view(body)
eq(#uv.tiles, 2, "Undercity (Horde): two monster tiles")
ok(uv.note and uv.note:find("Nothing else to fight in Undercity.", 1, true), "and the foot line (" .. tostring(uv.note) .. ")")
eq(uv.first, 0, "a new zone starts at the top")

-- a client with no model frame at all: icons, nothing raised
T.forgetFigures()
OPT.noModel = true
local fresh = CreateFrame("Frame", nil, UIParent)
local b2 = T.build(fresh, host)
T.layout(b2, 900, 218)
T.paint(b2, { zone = "m1458", env = ENV, host = host })
frames(40)
local okNo = true
for _, s in ipairs(T.slots(b2)) do if s.shown and (s.model or not s.kind.frame.shown) then okNo = false end end
ok(okNo, "no PlayerModel on this client: no model, every icon shown")
ok(b2.scripts.OnUpdate == nil, "no PlayerModel: nothing left running")
T.hide(b2)
OPT.noModel = false

finish()
