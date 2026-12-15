-- The rebuilt window (Skin.lua, Window.lua; notes/window.md) outside the game, on the shared stand-in client with
-- the real data: what it shows (sections, rows, marks and colours, kind icons chosen, chain parts, one count, the
-- map's markers and the key line, the quest box's blocks, the icon sheet's entries), with the game's art found and
-- with every new atlas missing, marks as art and as glyphs, the game's colour table present and absent, the
-- smallest window, the search (in the zone and elsewhere), the marker filter, the folded "elsewhere" section, and
-- /candle alone opening it (the only window since 2026-11-18). Tests read what the window recorded, never pixels
-- (tools/picture.py draws the pixels).
--   luajit tests/lua/window_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local pass, fail = 0, 0
local ok_bags
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

-- the atlases PLAN.md 7 lists for the symbols, answered by a stand-in C_Texture (none is a Forever fact here)
local ATLASES = { "questnormal", "questturnin", "quest-in-progress-icon-yellow", "quest-repeatable-available",
  "quest-repeatable-turnin", "questlog-questtypeicon-lock", "QuestSharing-Padlock", "questlog-questtypeicon-dungeon",
  "questlog-questtypeicon-raid", "questlog-questtypeicon-pvp", "questlog-questtypeicon-group",
  "nameplates-icon-elite-gold", "common-icon-checkmark", "common-icon-redx", "QuestBG-Parchment" }
for _, c in ipairs({ "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" }) do
  ATLASES[#ATLASES + 1] = "classicon-" .. c
end
ATLASES[#ATLASES + 1] = "minimaparrow"
ATLASES[#ATLASES + 1] = "ui-hud-minimap-arrow-player"

-- o.art = true: the atlases exist; o.colours = true: the game's QuestDifficultyColors; o.desat = false: textures
-- without SetDesaturated; o.events = { names } the client knows besides the stand-in's defaults
local function boot(o)
  o = o or {}
  client.install()
  for _, e in ipairs(o.events or {}) do client.events[e] = true end
  _G.UISpecialFrames = {}
  -- one quest of another zone in the log (The Barrens), for "In your log, elsewhere"
  table.insert(client.state.log, { id = 870, title = "The Forgotten Pools", level = 14 })
  -- o.bare = true: the window as SHELL built it, before the views of wave C met it: every file loads in .toc order,
  -- but the shell's view host is taken away from TableView.lua on (so All quests, Search and At my level register
  -- nothing, also at login) and put back after login, and NS.Settings is taken away (no settings button). The
  -- panel's own search (the fall back without a Search view) and the shell's registry are checked in that world;
  -- tests/lua/wavec_mock.lua checks the real views together.
  local hostBack
  local loaded, err = pcall(client.loadAround, dir, files, "TableView.lua", function(NS0)
    if not o.bare then return end
    local Win = NS0.Window
    local mt = getmetatable(Win.view)
    hostBack = { reg = Win.registerView, add = Win.addView, mt = mt, call = mt and rawget(mt, "__call") }
    Win.registerView, Win.addView = nil, nil
    if mt then mt.__call = nil end
  end)
  check(loaded, "every file loads: " .. tostring(err))
  local set = {}
  for _, a in ipairs(ATLASES) do set[a] = true end
  if o.art then
    _G.C_Texture = { GetAtlasInfo = function(a) if set[a] then return { width = 32, height = 32 } end return nil end }
  else
    _G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" then return { width = 512, height = 512 } end return nil end }
  end
  -- bags (o.bags = false: no item count call at all)
  if o.bags ~= false then
    _G.C_Item = _G.C_Item or {}
    _G.C_Item.GetItemCount = function(id) return (o.carry or {})[id] or 0 end
  end
  _G.QuestDifficultyColors = o.colours and {
    trivial = { r = 0.5, g = 0.5, b = 0.5 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
    difficult = { r = 1, g = 1, b = 0 }, verydifficult = { r = 1, g = 0.5, b = 0.25 }, impossible = { r = 1, g = 0.1, b = 0.1 },
  } or nil
  client.login()
  local NS = KoboldsCandleNS
  if hostBack then
    NS.Window.registerView, NS.Window.addView = hostBack.reg, hostBack.add
    if hostBack.mt then hostBack.mt.__call = hostBack.call end
    NS.Settings = nil
  end
  NS.Skin.reset()
  -- every texture made from now on records SetAtlas / SetDesaturated / SetVertexColor / SetTexture (the stand-in's
  -- widgets answer unknown keys with a no-op)
  local made = {}
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local fr = CF(...)
    -- font strings keep the face they were given (GetFont answers it, as the game's do)
    local CFS = fr.CreateFontString
    fr.CreateFontString = function(self, ...)
      local fs = CFS(self, ...)
      fs.SetFont = function(ff, file, size, flags) rawset(ff, "font", { file, size, flags }) return true end
      fs.GetFont = function(ff) local v = rawget(ff, "font") if v then return v[1], v[2], v[3] end return nil end
      return fs
    end
    if fr.kind == "EditBox" then
      fr.SetFont = function(ff, file, size, flags) rawset(ff, "font", { file, size, flags }) return true end
      fr.GetFont = function(ff) local v = rawget(ff, "font") if v then return v[1], v[2], v[3] end return nil end
    end
    local CT = fr.CreateTexture
    fr.CreateTexture = function(self, ...)
      local t = CT(self, ...)
      made[#made + 1] = t
      t.SetAtlas = function(tt, a) tt.atlas = a end
      if o.desat ~= false then t.SetDesaturated = function(tt, v) tt.desat = v end else t.SetDesaturated = false end   -- (nil would fall back to the stand-in's no-op)
      t.SetVertexColor = function(tt, r, g, b) tt.vertex = { r, g, b } end
      t.SetAlpha = function(tt, a) tt.alpha = a end
      t.SetRotation = function(tt, r) rawset(tt, "rot", r) end
      t.SetColorTexture = function(tt, r, g, b, a) rawset(tt, "color", { r, g, b, a }) end
      rawset(t, "color", false)
      return t
    end
    return fr
  end
  return NS, made
end

local function rowsOf(items) local t = {} for _, it in ipairs(items or {}) do if it.kind == "row" then t[#t + 1] = it.row end end return t end
local function headsOf(items) local t = {} for _, it in ipairs(items or {}) do if it.kind == "head" then t[#t + 1] = it.key end end return t end

-- ---- the default view, art found ------------------------------------------------------------------------------------
do
  local NS = boot({ art = true, carry = { [4646] = 2 }, bare = true })   -- the panel's own search: no Search view
  local W, V = NS.Window, NS.View
  ok_bags = NS.Game.itemCountOf(4646) == 2 and NS.Game.probes.itemCount == "C_Item.GetItemCount"
  local function ok(c, n) return check(c, "art: " .. n) end
  ok(ok_bags, "env.itemCount reads the bags through C_Item.GetItemCount, recorded in the probes")
  local ran, e = pcall(client.slash, "look")
  ok(ran and W.frame() and W.frame():IsShown() == true, "/candle look opens the rebuilt window: " .. tostring(e))
  ok(NS.Look == nil and NS.Kit == nil and NS.UI == nil, "the look test and the old kit are gone")
  local v = W.view
  ok(v.error == nil, "painted without an error (" .. tostring(v.error) .. ")")
  ok(W.state.zone == "m1411" and v.head.zone == "Durotar", "opens on the character's zone (" .. tostring(W.state.zone) .. ")")
  ok(v.crumb.cont == "Kalimdor" and v.crumb.zone == "Durotar", "breadcrumb: the continent from the map's parent, then the zone")
  ok(v.head.count:match("^%d+ for you now \194\183 %d+ in the zone$") ~= nil, "ONE count at the list's head (" .. v.head.count .. ")")
  local env = W.env()
  local secs, info = V.rows("m1411", env, {})
  local want = {}
  -- P2-043: the list cuts View's "log" in two, "In your log" (not finished) and "Completed" (ready) right under it
  for _, s in ipairs(secs) do
    local nReady = 0
    for _, r in ipairs(s.rows or {}) do if s.key == "log" and r.mark.mark == "turnin" then nReady = nReady + 1 end end
    if s.key ~= "log" or nReady < #(s.rows or {}) then want[#want + 1] = s.key end
    if nReady > 0 then want[#want + 1] = NS.Panel.DONE_KEY end
  end
  ok(table.concat(headsOf(v.items), ",") == table.concat(want, ","), "the sections in View's order (" .. table.concat(want, ",") .. ")")
  ok(v.head.count == ((info.log + info.take) .. " for you now \194\183 " .. info.total .. " in the zone"), "the count is View's info")
  local elsewhere
  for _, it in ipairs(v.items) do if it.kind == "head" and it.key == "elsewhere" then elsewhere = it end end
  ok(elsewhere and elsewhere.folded == true, "\"In your log, elsewhere\" starts folded")
  local hasElse = false
  for _, r in ipairs(rowsOf(v.items)) do if r.id == 870 then hasElse = true end end
  ok(not hasElse, "folded: its quest (870, The Barrens) is not listed")
  NS.Window.state.folded.elsewhere = false
  W.paint()
  for _, r in ipairs(rowsOf(W.view.items)) do if r.id == 870 then hasElse = true end end
  ok(hasElse, "unfolded: 870 is listed")
  -- rows as drawn
  local drawn = W.view.rows
  ok(#drawn >= 5, "rows are drawn (" .. #drawn .. ")")
  local marks, colours, atlas, chains, kindsSeen = {}, {}, 0, 0, 0
  for _, d in ipairs(drawn) do
    marks[d.mark] = true; colours[d.colour] = true
    if tostring(d.markHow):find("^atlas:") then atlas = atlas + 1 end
    if d.chain then chains = chains + 1; ok(d.chain:match("^%d+/%d+$"), "chain part as x/y (" .. d.chain .. ")") end
    for _, k in ipairs(d.kinds) do kindsSeen = kindsSeen + 1; ok(k.how ~= nil, "a kind icon was chosen for " .. k.key) end
    ok(#d.kinds <= 2, "at most two kind icons on a row")
  end
  local locks = 0
  for _, d in ipairs(drawn) do if (d.mark == "lock" or d.mark == "progress") and d.markHow == "drawn" then locks = locks + 1 end end
  ok(atlas + locks == #drawn, "every mark is the game's art when the atlases exist, a lock our padlock, in progress our dots (" .. atlas .. " + " .. locks .. " of " .. #drawn .. ")")
  ok(marks.turnin and marks.progress, "the log's quests: turn in and in progress marks")
  local okTurn = false
  for _, d in ipairs(drawn) do if d.id == 784 and d.mark == "turnin" and d.markHow == "atlas:questturnin" then okTurn = true end end
  ok(okTurn, "784 (complete in the log) is a turn-in drawn with questturnin")
  -- names are View's tagged names, never bare
  local allRows = rowsOf(W.view.items)
  local seen, dup = {}, 0
  for _, r in ipairs(allRows) do if seen[r.name] then dup = dup + 1 end seen[r.name] = true end
  ok(dup == 0, "no two rows of the list read alike (" .. dup .. ")")
  -- the map
  local mk = W.view.markers or {}
  ok(#mk >= 3, "markers are drawn on the map (" .. #mk .. ")")
  local total, n = 0, 0
  for _, m in ipairs(mk) do
    total = total + m.count
    if tostring(m.how):find("^atlas:") or (m.mark == "lock" and m.how == "drawn") then n = n + 1 end
    ok(m.mark == "take" or m.mark == "turnin" or m.mark == "progress" or m.mark == "lock", "a marker's mark is one of four (" .. tostring(m.mark) .. ")")
  end
  ok(n == #mk, "every marker is the game's art (a lock: our padlock)")
  ok(#(W.view.key or {}) >= 1 and (W.view.key[1] == "take" or W.view.key[1] == "turnin" or W.view.key[1] == "progress" or W.view.key[1] == "lock"),
    "one key line, marks first (" .. table.concat(W.view.key or {}, ",") .. ")")
  ok(W.view.status:find("Testtroll, level 12 Troll Hunter", 1, true) ~= nil, "status line: the character (" .. tostring(W.view.status) .. ")")
  -- desaturate and colour: a green mark is desaturated, a yellow one is not
  local Skin = NS.Skin
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local gm = Skin.mark(holder)
  gm:Set("take", "green", 20)
  local ym = Skin.mark(holder)
  ym:Set("take", "yellow", 20)
  ok(gm.tex.desat == true and gm.tex.vertex and gm.tex.vertex[2] > gm.tex.vertex[1], "green: desaturated, then coloured")
  ok(ym.tex.desat == false and ym.tex.vertex[1] == 1, "yellow: the art as it is")
  local bm = Skin.mark(holder)
  ok(bm:Set("take", "blue", 20) == "atlas:quest-repeatable-available" and bm.tex.desat == false, "blue take: the game's ready-made blue art")
  local pm = Skin.mark(holder)
  ok(pm:Set("progress", "yellow", 20) == "atlas:questturnin" and pm.tex.desat == true and pm.tex.vertex[1] == pm.tex.vertex[3],
    "in progress: the turn-in \"?\" desaturated and grey (MARKS2; the owner: \"a grey ? like when you cant turn a quest in\")")
  local pg = Skin.mark(holder)
  ok(pg:Set("progress", "green", 20) == "atlas:questturnin" and pg.tex.vertex and pg.tex.vertex[2] == pg.tex.vertex[1],
    "in progress, green: still grey, never the mark's colour (MARKS2)")
  ok(pg:Set("turnin", "green", 20) == "atlas:questturnin" and pg.tex.alpha == 1, "ready to turn in stays the \"?\" art at full strength")
  local lm = Skin.mark(holder)
  ok(lm:Set("lock", "red", 20) == "drawn" and lm.lock and type(lm.lock.body.color) == "table" and lm.lock.body.color[1] > 0.8,
    "lock: our padlock in the mark's colour even with the art there (seen in game: the tinted art is a dark blob)")
  local la = Skin.mark(holder)
  ok(la:Set("lockArt", "red", 20) == "atlas:questlog-questtypeicon-lock", "the game's padlock is still there for the icon sheet")
  local pd = Skin.mark(holder)
  ok(pd:Set("progressDots", "yellow", 20) == "atlas:quest-in-progress-icon-yellow", "and the dots art")
  local locksArt, progArt = 0, 0
  for _, d in ipairs(W.view.rows) do
    if d.mark == "lock" and d.markHow == "drawn" then locksArt = locksArt + 1 end
  end
  for _, m in ipairs(W.view.markers) do
    if m.mark == "lock" then ok(m.how == "drawn", "a lock marker is our padlock") end
    if m.mark == "progress" then ok(m.how == "drawn", "an in-progress marker is our three dots") end
  end
  local kw = Skin.kind(holder)
  ok(kw:Set({ key = "dungeon" }, 16) == "atlas:questlog-questtypeicon-dungeon", "dungeon kind: the quest log's symbol")
  ok(kw:Set({ key = "class", class = 2 }, 16) == "atlas:classicon-paladin", "class kind: classicon-paladin")
  ok(kw:Set({ key = "profession", skill = 164 }, 16) == "file:136241", "profession kind: the skill's icon file id")
  ok(kw:Set({ key = "elite", group = 5 }, 16) == "atlas:nameplates-icon-elite-gold", "elite (with a group size): the dragon")
  ok(Skin.colourSource() ~= "QuestDifficultyColors", "without QuestDifficultyColors the colours are ours (" .. Skin.colourSource() .. ")")
  local g = Skin.colour("green")
  ok(math.abs(g[1] - 0x40 / 255) < 0.01 and math.abs(g[2] - 0xc0 / 255) < 0.01, "our green is #40c040")

  -- the marker filter
  local best, bi
  for i, m in ipairs(W.view.markers) do if not best or m.count > best.count then best, bi = m, i end end
  W.filterMarker(bi)
  local ids = {}
  for _, id in ipairs(best.ids) do ids[id] = true end
  local rs, outside = rowsOf(W.view.items), 0
  for _, r in ipairs(rs) do if not ids[r.id] then outside = outside + 1 end end
  if best.count > 1 then
    ok(#rs == best.count and outside == 0, "a marker clicked: the list shows only its quests (" .. #rs .. " of " .. best.count .. ")")
    ok(W.view.head.filter ~= nil and W.view.head.filter:find(best.name, 1, true) == 1, "\"Showing: " .. tostring(W.view.head.filter) .. "\"")
  else
    ok(W.view.open == best.ids[1], "a marker with one quest opens it")
  end
  W.filterMarker(nil)
  ok(W.view.head.filter == nil and #rowsOf(W.view.items) > best.count, "show all clears the filter")
  -- a single-quest marker opens the quest
  for i, m in ipairs(W.view.markers) do
    if m.count == 1 then
      W.filterMarker(i)
      ok(W.view.open == m.ids[1] and W.view.box ~= nil, "a marker with one quest opens its box")
      W.back(); W.filterMarker(nil)
      break
    end
  end

  -- the quest box: a quest that is a step of a chain
  local pick
  for _, r in ipairs(rowsOf(W.view.items)) do if r.chain and r.chain.count >= 3 and not pick then pick = r.id end end
  pick = pick or 840
  W.open(pick)
  local box = W.view.box or {}
  ok(box[1] and box[1].kind == "title", "the quest box opens with a title block")
  ok(W.view.boxMark and W.view.boxMark.mark ~= nil, "the box shows the quest's mark and its words (" .. tostring(W.view.boxMark and W.view.boxMark.words) .. ")")
  local kinds = {}
  for _, b in ipairs(box) do kinds[b.kind] = true end
  ok(kinds.head and kinds.where, "Objective, Starts at and Turn in")
  if pick ~= 840 then ok(#(W.view.steps or {}) >= 3, "the Quest chain section with each step's mark (" .. #(W.view.steps or {}) .. ")") end
  local nMore = #box
  W.setMore(true); W.paint()
  ok(#W.view.box > nMore, "More details unfolds on the same sheet (" .. nMore .. " -> " .. #W.view.box .. ")")
  W.setMore(false)
  ok(W.view.spots ~= nil, "the open quest's start and end are worked out on the map")
  -- objectives in the box: 840 is in the log; the stand-in game answers "0/5 ... slain" for it
  W.open(840)
  local ob = W.view.objectives or {}
  ok(#ob >= 1 and ob[1].text == "0 / 5" and ob[1].source == "log", "the box lists each objective with its count ("
    .. tostring(ob[1] and ob[1].text) .. " " .. tostring(ob[1] and ob[1].name) .. ", " .. tostring(ob[1] and ob[1].source) .. ")")
  local tipLines = W.questTip({ id = 840, name = "Conscript of the Horde", level = 10, mark = { mark = "progress", colour = "yellow" }, kinds = {} }, W.env())
  local hasCount = false
  for _, l in ipairs(tipLines) do if l.text:find("^0 / 5") then hasCount = true end end
  ok(hasCount, "the row's tooltip carries the same objective lines")
  ok(NS.Game.probes.objectives == "C_QuestLog.GetQuestObjectives", "the objectives call is recorded in the probes")
  W.back()
  ok(W.view.box == nil and #W.view.rows > 0, "Back returns to the list")

  -- the search: in the zone, nothing, elsewhere
  local first = rowsOf(W.view.items)[1]
  local word = first and first.name:match("^(%a%a%a%a+)") or "Conscript"
  W.setFind(word)
  local found, wrong = rowsOf(W.view.items), 0
  for _, r in ipairs(found) do if not r.name:lower():find(word:lower(), 1, true) and not r.elsewhere then wrong = wrong + 1 end end
  ok(#found >= 1, "the search narrows the list (\"" .. word .. "\": " .. #found .. " rows)")
  W.setFind("zzqqxx no such quest")
  local notes = 0
  for _, it in ipairs(W.view.items) do if it.kind == "note" then notes = notes + 1 end end
  ok(notes == 1 and #rowsOf(W.view.items) == 0, "a search that finds nothing says so")
  W.setFind("Sharptalon's Claw")
  local els = headsOf(W.view.items)
  ok(els[1] == "find" and #rowsOf(W.view.items) >= 1 and rowsOf(W.view.items)[1].elsewhere == true, "a quest of another zone is found under Elsewhere")
  local other = rowsOf(W.view.items)[1]
  W.open(other.id, other.zone)
  ok(W.state.zone == other.zone and W.view.open == other.id, "opening it moves the map to its zone (" .. tostring(other.zone) .. ")")
  W.setFind("")
  W.setZone("m1411")

  -- "Show done and not for you"
  local before = #rowsOf(W.view.items)
  W.setAll(true)
  ok(#rowsOf(W.view.items) > before, "the chip adds done and not-for-you quests (" .. before .. " -> " .. #rowsOf(W.view.items) .. ")")
  W.setAll(false)

  -- the smallest window
  W.frame():SetSize(940, 560)
  W.paint()
  ok(W.view.w == 940 and W.view.h == 560 and W.view.error == nil and #W.view.rows >= 3, "the smallest window paints (" .. tostring(W.view.w) .. "x" .. tostring(W.view.h) .. ", " .. #W.view.rows .. " rows)")
  ok(W.view.map and W.view.map.w > 200 and math.abs(W.view.map.w / W.view.map.h - 1.5) < 0.05, "the map keeps its 3:2 shape")

  -- the icon sheet (/candle icons) and the saved look record (collect.look) were removed by M1-055
  ok(W.iconEntries == nil and W.iconFrame == nil, "no icon sheet (M1-055)")
  ok(KoboldsCandleDB.collect.look == nil, "no look record saved (M1-055)")
  -- the marks still resolve with the art: what the sheet used to show
  ok(Skin.resolve("kind:dungeon") ~= nil, "the kit still resolves its pictures")
  -- /candle alone is the same window
  pcall(client.slash, "look")
  ok(W.frame():IsShown() ~= true, "/candle look closes the window again")
  ran, e = pcall(client.slash, "")
  ok(ran and W.frame():IsShown() == true, "/candle alone opens it: " .. tostring(e))
  pcall(client.slash, "")
  ok(W.frame():IsShown() ~= true, "and closes it")
end

-- ---- every new atlas missing: every fallback ---------------------------------------------------------------------------
do
  local NS = boot({ art = false, colours = true, bags = false })
  local W, Skin = NS.Window, NS.Skin
  local function ok(c, n) return check(c, "no art: " .. n) end
  pcall(client.slash, "look")
  ok(W.view.error == nil and #W.view.rows > 0, "the window paints")
  local glyphs, locks = 0, 0
  for _, d in ipairs(W.view.rows) do
    if d.mark == "lock" then if d.markHow == "drawn" then locks = locks + 1 end
    elseif d.markHow == "glyph" then glyphs = glyphs + 1 end
  end
  ok(glyphs >= 1, "marks fall back to glyphs (" .. glyphs .. ")")
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  ok(Skin.mark(holder):Set("lock", "red", 20) == "drawn", "the padlock falls back to ours")
  local kw = Skin.kind(holder)
  ok(kw:Set({ key = "dungeon" }, 16) == "badge" and Skin.resolve("kind:dungeon").letter == "D", "dungeon: a D badge")
  ok(kw:Set({ key = "class", class = 2 }, 16) == "file:626003", "class: the file id of ChrClasses")
  ok(Skin.colourSource() == "QuestDifficultyColors", "the game's colour table is used when it is there")
  local g = Skin.colour("green")
  ok(g[1] == 0.25 and g[2] == 0.75, "green from QuestDifficultyColors.standard")
  ok(Skin.colour("red")[1] > 0.8 and Skin.colour("blue")[3] > 0.9, "red and blue are ours")
  for _, m in ipairs(W.view.markers or {}) do ok(m.how == "glyph" or m.how == "drawn", "a marker falls back (" .. tostring(m.how) .. ")") end
  -- a file id that SetTexture refuses: the letter badge
  -- no item count call: no bags count, recorded as such
  ok(NS.Game.itemCountOf(4646) == nil and NS.Game.probes.itemCount == "none", "without an item count call, none (" .. tostring(NS.Game.probes.itemCount) .. ")")
  local kw2 = Skin.kind(holder)
  kw2.tex.SetTexture = function() error("no file ids here") end
  ok(kw2:Set({ key = "profession", skill = 164 }, 16) == "badge", "a refused file id falls back to the letter badge")
end

-- ---- marks as glyphs; no SetDesaturated ---------------------------------------------------------------------------------
do
  local NS = boot({ art = true, desat = false })
  local W, Skin = NS.Window, NS.Skin
  local function ok(c, n) return check(c, "glyph: " .. n) end
  pcall(client.slash, "marks glyph")
  ok(Skin.marksMode() == "glyph" and KoboldsCandleDB.settings.candleMarks == "glyph", "/candle marks glyph is saved")
  pcall(client.slash, "look")
  local glyph, lockArt = 0, 0
  for _, d in ipairs(W.view.rows) do
    if d.mark == "lock" then if tostring(d.markHow):find("^atlas:") then lockArt = lockArt + 1 end
    elseif d.markHow == "glyph" then glyph = glyph + 1 end
  end
  ok(glyph >= 1, "the marks are glyphs (" .. glyph .. ")")
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local m = Skin.mark(holder)
  ok(m:Set("lock", "red", 20) == "drawn", "the padlock is ours in glyph mode too")
  local pq = Skin.mark(holder)
  ok(pq:Set("progress", "yellow", 20) == "glyph" and pq.glyph.text == "?", "in progress is a grey \"?\" glyph in glyph mode (MARKS2)")
  local a = Skin.mark(holder)
  ok(a:Set("take", "green", 20, "art") == "atlas:questnormal" and a.tex.vertex and a.tex.vertex[2] > a.tex.vertex[1], "without SetDesaturated the art still takes the vertex colour")
  local probes = table.concat(Skin.probes(), "\n")
  ok(probes:find("tint;desaturate;no SetDesaturated", 1, true) ~= nil, "and the record says so")
  pcall(client.slash, "marks art")
  ok(Skin.marksMode() == "art", "/candle marks art")
  pcall(client.slash, "marks sideways")
  ok(Skin.marksMode() == "art", "a wrong word changes nothing")
  -- a bad saved value is read back as the default
  KoboldsCandleDB.settings.candleMarks = 42
  ok(Skin.marksMode() == "art", "a bad saved marks value reads as art")
  KoboldsCandleDB.settings.candleWin = { w = "wide", h = 99999, x = {} }
  pcall(client.slash, "look"); pcall(client.slash, "look")
  ok(W.view.w == 1100 or W.view.w >= 940, "a bad saved size is replaced by the default")
end

-- ---- the character's own marker on the map ("you are here") ------------------------------------------------------------
do
  local NS = boot({ art = true })
  local W, Skin = NS.Window, NS.Skin
  local function ok(c, n) return check(c, "you: " .. n) end
  local facing = 1.25
  _G.GetPlayerFacing = function() return facing end
  pcall(client.slash, "look")
  local y = W.view.you
  ok(y and y.shown == true and y.map == 1411, "shown on the player's own map (" .. tostring(y and y.map) .. ")")
  local okB, cw, ch = pcall(W.built().map.canvasBox, W.built().map)
  ok(okB and cw > 0 and math.abs(y.px - 0.452 * cw) < 0.01 and math.abs(y.py - 0.123 * ch) < 0.01,
    "at the right pixel of the canvas (" .. tostring(y.px) .. ", " .. tostring(y.py) .. ")")
  ok(y.how == "atlas:minimaparrow", "the game's minimap arrow (" .. tostring(y.how) .. ")")
  local you = W.built().you
  ok(you.tex.rot == facing and y.facing == facing, "turned by the facing (" .. tostring(you.tex.rot) .. ")")
  local pt = you.frame.point
  ok(type(pt) == "table" and pt[1] == "CENTER" and pt[3] == "TOPLEFT", "anchored by its centre to the canvas")
  -- it moves while the window is open, without a repaint
  local paints, placed, ticks = W.paints, W.youPlaced, W.youTicks
  client.state.pos = { 0.6, 0.5 }
  facing = 3.0
  client.run(0.55, 0.05)
  y = W.view.you
  ok(W.paints == paints, "moving rebuilt nothing (" .. tostring(paints) .. " -> " .. tostring(W.paints) .. " paints)")
  ok(W.youTicks > ticks and W.youTicks <= ticks + 6, "at most 10 placings a second (" .. (W.youTicks - ticks) .. " in 0.55 s)")
  ok(math.abs(y.px - 0.6 * cw) < 0.01 and math.abs(y.py - 0.5 * ch) < 0.01 and you.tex.rot == 3.0, "it followed the character and turned")
  -- facing nil: upright
  facing = nil
  W.placeYou()
  ok(you.tex.rot == 0 and W.view.you.facing == nil, "no facing (an instance): drawn upright")
  -- another map shown: the stand-in game answers only for the player's map
  W.built().map:Show(1414)
  W.placeYou()
  ok(W.view.you.shown == false and you.frame:IsShown() ~= true, "on a map the game gives no position for: hidden")
  W.built().map:Show("m1411")
  W.placeYou()
  ok(W.view.you.shown == true, "back on the zone: shown again")
  -- the position call missing: no marker, no error
  local gp = _G.C_Map.GetPlayerMapPosition
  _G.C_Map.GetPlayerMapPosition = nil
  local okP = pcall(W.placeYou)
  ok(okP and W.view.you.shown == false, "without C_Map.GetPlayerMapPosition: no marker, no error")
  _G.C_Map.GetPlayerMapPosition = function() return { x = 0.25, y = 0.75 } end
  W.placeYou()
  ok(W.view.you.shown == true and W.view.you.x == 0.25, "a position with x / y fields (no GetXY) works too")
  _G.C_Map.GetPlayerMapPosition = function() error("no") end
  ok(pcall(W.placeYou) and W.view.you.shown == false, "a position call that raises an error: no marker")
  _G.C_Map.GetPlayerMapPosition = gp
  -- the window hidden: nothing ticks
  pcall(client.slash, "look")
  ok(W.frame():IsShown() ~= true, "closed")
  ticks = W.youTicks
  client.run(1, 0.05)
  ok(W.youTicks == ticks, "nothing ticks while the window is hidden")
  pcall(client.slash, "look")
  client.run(0.3, 0.05)
  ok(W.youTicks > ticks, "and it ticks again when it opens")
  -- the probes (read in memory; Skin.record and the icon sheet were removed by M1-055)
  local probes = table.concat(Skin.probes(), "\n")
  ok(probes:find("atlas;minimaparrow;found", 1, true) ~= nil, "the arrow atlas is in the probes")
  ok(Skin.record == nil, "Skin.record is gone (M1-055)")
end

-- ---- the marker without the arrow atlases: the arrow file, then our dot
do
  local NS = boot({ art = false })
  local W, Skin = NS.Window, NS.Skin
  local function ok(c, n) return check(c, "you, no art: " .. n) end
  _G.GetPlayerFacing = nil
  pcall(client.slash, "look")
  ok(W.view.you.shown == true and W.view.you.how == "file:Interface\\Minimap\\MinimapArrow", "the arrow file (" .. tostring(W.view.you.how) .. ")")
  ok(W.view.you.facing == nil, "no GetPlayerFacing: upright")
  pcall(client.slash, "look")
  Skin.playerFile = false
  Skin.reset()
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local p = Skin.player(holder)
  ok(p:Set(24) == "dot" and p:Face(2.0) == nil and p.tex.rot == 0, "no art at all: our gold dot, never turned")
  Skin.playerFile = nil
end

-- ---- W1 (2026-11-19): the split, paint scopes and the review's window fixes -------------------------------------------

local function delta(a, b) local d = {} for k, v in pairs(b) do d[k] = v - (a[k] or 0) end return d end

-- R7: what each change costs. The map's real paints are counted on the widget itself, the rest by the window and the
-- panel (Window.counts). Before the split (measured 2026-11-19 on the same stand-in): a first open 3 map paints, a
-- wheel notch on the list or the box 2 map paints and a list build each, 20 size changes 40 map paints.
do
  local NS = boot({ art = true, bare = true })   -- R8 counts the panel's own search: no Search view
  local W = NS.Window
  local function ok(c, n) return check(c, "R7: " .. n) end
  local mapPaints = 0
  local create = NS.Map.create
  NS.Map.create = function(...)
    local m = create(...)
    local p = m.paint
    m.paint = function(...) mapPaints = mapPaints + 1 return p(...) end
    return m
  end
  pcall(client.slash, "look")
  local c0 = W.counts()
  ok(mapPaints == 1 and c0.map == 1, "a full open lays the map out once (" .. mapPaints .. " paints, counted " .. c0.map .. ")")
  ok(c0.listBuild == 1 and c0.boxBuild == 0, "and builds the list once (" .. c0.listBuild .. ")")
  local P = W.panel()
  -- a wheel notch on the list
  local m0 = mapPaints
  P.list.scripts.OnMouseWheel(P.list, -1)
  local d = delta(c0, W.counts())
  ok(mapPaints == m0 and d.map == 0 and d.listBuild == 0 and d.listPlace == 1 and d.boxPaint == 0,
    "a wheel notch on the list: 0 map layouts, 0 list builds, the list placed once")
  ok(W.state.listOff > 0, "and the list moved (" .. W.state.listOff .. ")")
  -- typing: waits, then one list build and no map layout
  local s = W.built().search
  c0 = W.counts()
  for _, t in ipairs({ "b", "bo", "boa" }) do
    s.text = t
    s.scripts.OnTextChanged(s, true)
    client.tick(0.05)
  end
  d = delta(c0, W.counts())
  ok(d.listBuild == 0 and W.state.find == "", "R8: nothing is searched while keys come faster than the wait")
  client.tick(NS.Panel.FIND_WAIT + 0.05)        -- the wait: 0.3 s since P2-044 (it was 0.15)
  d = delta(c0, W.counts())
  ok(W.state.find == "boa" and d.listBuild == 1, "R8: one search after the last key and the wait (" .. tostring(d.listBuild) .. " builds)")
  ok(mapPaints == m0 and d.map == 0, "typing: no map layout")
  s.text = ""
  s.scripts.OnTextChanged(s, true)
  client.tick(NS.Panel.FIND_WAIT + 0.05)
  ok(W.state.find == "", "the search cleared")
  -- open a quest, then a wheel notch on the box
  local id
  for _, it in ipairs(W.view.items) do if it.kind == "row" then id = it.row.id break end end
  W.open(id)
  c0 = W.counts()
  P.sheet.scripts.OnMouseWheel(P.sheet, -1)
  d = delta(c0, W.counts())
  ok(mapPaints == m0 and d.map == 0 and d.listBuild == 0 and d.boxBuild == 0 and d.boxPaint == 1 and d.marks == 0,
    "a wheel notch on the box: 0 map layouts, 0 list builds, 1 box paint (and the blocks not asked for again)")
  W.back()
  -- resizing: at most one paint every 0.05 s while the corner is dragged, one full paint at the end
  local f = W.built().frame
  c0 = W.counts()
  local p0 = W.paints
  for i = 1, 20 do
    f.width = 1100 + i * 5
    f.scripts.OnSizeChanged(f)
    client.run(0.025, 0.025)
  end
  local during = W.paints - p0
  ok(during >= 2 and during <= 11, "20 size changes in 0.5 s: at most one paint per 0.05 s (" .. during .. " paints)")
  ok(W.view.w == 1200, "the last size was painted (" .. tostring(W.view.w) .. ")")
  d = delta(c0, W.counts())
  ok(d.listBuild == 0, "dragging builds no list (" .. d.listBuild .. ")")
  local l0 = W.counts().listBuild
  W.built().grip.scripts.OnMouseUp(W.built().grip)
  ok(W.paints == p0 + during + 1 and W.counts().listBuild == l0 + 1, "letting go: one full paint")
  -- close and open again: nothing about the map changed
  m0 = mapPaints
  pcall(client.slash, "look"); pcall(client.slash, "look")
  ok(mapPaints == m0, "close and open again: no map layout (" .. (mapPaints - m0) .. ")")
  -- R8: no timer at all: typing searches at once
  local CT = _G.C_Timer
  _G.C_Timer = nil
  s.text = "Conscript"
  s.scripts.OnTextChanged(s, true)
  ok(W.state.find == "Conscript", "R8: without C_Timer the search runs at once")
  _G.C_Timer = CT
  -- Enter searches at once
  s.text = "Vanquish"
  s.scripts.OnTextChanged(s, true)
  s.scripts.OnEnterPressed(s)
  ok(W.state.find == "Vanquish", "R8: Enter searches at once")
  client.tick(0.3)
  ok(W.state.find == "Vanquish", "and the waiting search does not run again")
  -- R8: other zones only from three letters
  W.setFind("zq")
  local note
  for _, it in ipairs(W.view.items) do if it.kind == "note" then note = it.text end if it.kind == "head" and it.key == "find" then note = "find" end end
  ok(note and note ~= "find" and note:find("3 letters", 1, true), "R8: two letters with nothing here: other zones are not searched (" .. tostring(note) .. ")")
  W.setFind("")
end

-- R1: the window follows the character to a new zone unless the player picked a zone since the last zone change
do
  local NS = boot({ art = true, bare = true })   -- WN12 e searches with the panel's own search: no Search view
  local W = NS.Window
  local function ok(c, n) return check(c, "R1: " .. n) end
  pcall(client.slash, "look")
  ok(W.state.zone == "m1411", "opens on Durotar")
  pcall(client.slash, "look")
  client.state.map, client.state.pos = 1413, { 0.5, 0.5 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(0.5)
  pcall(client.slash, "look")
  ok(W.state.zone == "m1413" and W.view.head.zone == "The Barrens", "walked to the Barrens while closed: opens on the Barrens (" .. tostring(W.state.zone) .. ")")
  client.state.map, client.state.pos = 1411, { 0.45, 0.12 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  ok(W.state.zone == "m1413", "while open: not at once (the event is painted a moment later)")
  client.tick(0.5)
  ok(W.state.zone == "m1411", "while open: follows a moment later (" .. tostring(W.state.zone) .. ")")
  -- a zone picked by the player stays until the next zone change
  W.setZone("m1413")
  ok(W.state.picked == true, "picking a zone is remembered")
  pcall(client.slash, "look"); pcall(client.slash, "look")
  ok(W.state.zone == "m1411" and W.state.picked == false,
    "picked, then closed: opening again starts at the character's zone (owner, 2026-11-19: " .. tostring(W.state.zone) .. ")")
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(0.5)
  ok(W.state.zone == "m1411", "the next zone change follows the character again")
  -- a map click and a quest opened from another zone are picks too
  W.setFind("Sharptalon's Claw")
  local other
  for _, it in ipairs(W.view.items) do if it.kind == "row" and it.row.elsewhere then other = it.row break end end
  ok(other ~= nil, "a quest of another zone found (review WN12 e)")
  if other then
    W.open(other.id, other.zone)
    ok(W.state.picked == true and W.state.zone == other.zone, "a quest opened from Elsewhere is a pick")
    pcall(client.slash, "look"); pcall(client.slash, "look")
    ok(W.state.zone == "m1411" and W.state.open == false and W.state.sel == false,
      "and opening again starts fresh: the character's zone, no quest open (" .. tostring(W.state.zone) .. ")")
  end
  -- Fresh on every plain open (owner, 2026-11-19: "if you close the map and open it back up no matter where you ended
  -- you should start back in your current zone. It shouldn't auto have a quest open. It often opens to a drilled down
  -- quest giver"): no search, no marker filter, no quest; a click on the map off every giver shows all again
  do
    local st = W.state
    if W.frame():IsShown() ~= true then pcall(client.slash, "look") end
    W.setZone("m1413")
    W.setFind("claw")
    ok(st.find == "claw", "fresh: a search is typed")
    pcall(client.slash, "look"); pcall(client.slash, "look")
    ok(st.find == "" and st.zone == "m1411", "fresh: closed and opened: the search is gone, the character's zone (" .. tostring(st.zone) .. ")")
    ok(#(W.view.markers or {}) > 0, "fresh: the zone has marks to click")
    W.filterMarker(1)
    ok(st.filter ~= false, "fresh: a mark clicked: the list shows its quests only")
    pcall(client.slash, "look"); pcall(client.slash, "look")
    ok(st.filter == false and st.filterName == false and st.open == false and st.sel == false and st.listOff == 0,
      "fresh: closed and opened: no marker filter, no quest open, the list at its top")
    W.filterMarker(1)
    local keys = st.filter and st.filter.keys
    W.built().map:ClickAt(0.01, 0.01, "LeftButton")
    ok(st.filter == false and st.zone == "m1411",
      "a click on the map off every giver shows all again (owner: \"it should auto click the show all\")")
    W.filterMarker(1)
    W.toggle(false)
    W.toggle(true, true)
    ok(st.filter == false and keys ~= nil, "keep = true with nothing asked while closed: fresh too (review S2)")
    W.filterMarker(nil)
  end
end

-- R17: picking a zone clears the search and the marker filter; Back after a quest of the results returns to them;
-- the filter keeps the marker's giver keys and, since review MT8, the mark's own quest ids (a quest gone since drops
-- out of the rows, which come from View); typing clears the filter
do
  local NS = boot({ art = true, bare = true })   -- the panel's own search: no Search view
  local W = NS.Window
  local function ok(c, n) return check(c, "R17: " .. n) end
  pcall(client.slash, "look")
  W.setFind("Conscript")
  ok(W.built().search.text == "Conscript", "the box shows the search")
  W.setZone("m1413")
  ok(W.state.find == "" and W.built().search.text == "", "picking a zone clears the search and the box (" .. tostring(W.built().search.text) .. ")")
  W.setZone("m1411")
  local bi, best
  for i, m in ipairs(W.view.markers) do if m.count > 1 and (not best or m.count > best.count) then best, bi = m, i end end
  if bi then
    W.filterMarker(bi)
    local f = W.state.filter
    local same = type(f) == "table" and type(f.ids) == "table"
    for _, id in ipairs(best.ids) do same = same and f.ids[id] == true end
    ok(type(f) == "table" and type(f.keys) == "table" and #f.keys >= 1 and same, "the filter holds the giver keys and the mark's own ids (MT8)")
    local n = 0
    for _, it in ipairs(W.view.items) do if it.kind == "row" then n = n + 1 end end
    ok(n == best.count, "and the list shows the marker's quests (" .. n .. " of " .. best.count .. ")")
    W.setFind("a")
    ok(W.state.filter == false and W.view.head.filter == nil, "a search clears the marker filter")
    W.setFind("")
    W.filterMarker(bi)
    W.setZone("m1413")
    ok(W.state.filter == false, "picking a zone clears it too")
    W.setZone("m1411")
  end
  W.setFind("Sharptalon's Claw")
  local other
  for _, it in ipairs(W.view.items) do if it.kind == "row" and it.row.elsewhere then other = it.row break end end
  ok(other ~= nil, "a quest of another zone found")
  if other then
    W.open(other.id, other.zone)
    ok(W.state.find == "Sharptalon's Claw", "opening a search result keeps the search")
    W.back()
    local rows = 0
    for _, it in ipairs(W.view.items) do if it.kind == "row" and it.row.id == other.id then rows = rows + 1 end end
    ok(W.view.box == nil and rows == 1, "Back returns to the results")
  end
end

-- R10, R11, R21, R24: a failing paint says so once; the arrow ticks again after the interface is hidden and shown;
-- reputation repaints; the zone picker closes on an outside click and on Escape before the window
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "fixes: " .. n) end
  pcall(client.slash, "look")
  -- R10
  local items = NS.Panel.items
  NS.Panel.items = function() error("a bad quest") end
  client.chat = {}
  W.paint(); W.paint(); W.setAll(true); W.setAll(false)
  local said = 0
  for _, l in ipairs(client.chat) do if l:find("could not be drawn", 1, true) then said = said + 1 end end
  ok(W.view.error ~= nil and said == 1, "R10: a failing paint is said once (" .. said .. " lines)")
  NS.Panel.items = items
  W.paint()
  ok(W.view.error == nil, "and the next good paint clears it")
  -- R11
  local f = W.built().frame
  f.scripts.OnHide(f)              -- the interface hidden (Alt+Z): the window gets OnHide but stays "shown"
  local t0 = W.youTicks
  client.run(0.3, 0.05)
  ok(W.youTicks == t0, "R11: nothing ticks while the interface is hidden")
  f.scripts.OnShow(f)
  client.run(0.3, 0.05)
  ok(W.youTicks > t0, "R11: the arrow ticks again when it is shown (" .. (W.youTicks - t0) .. ")")
  -- R21: reputation
  local p0 = W.paints
  client.fire("UPDATE_FACTION"); client.fire("UPDATE_FACTION"); client.fire("QUEST_LOG_UPDATE")
  client.tick(0.5)
  ok(W.paints == p0 + 1, "R21: a reputation change repaints, with the others in one paint (" .. (W.paints - p0) .. ")")
  -- R21: the zone picker
  local b = W.built()
  b.zoneB.scripts.OnClick(b.zoneB)
  ok(W.state.picker == true and b.picker:IsShown() == true and b.catcher:IsShown() == true, "the zone picker opens, with the catcher under it")
  b.catcher.scripts.OnClick(b.catcher)
  ok(W.state.picker == false and b.picker:IsShown() ~= true and b.catcher:IsShown() ~= true and f:IsShown() == true,
    "a click outside closes the picker, not the window")
  local listed = {}
  for _, n in ipairs(_G.UISpecialFrames) do listed[n] = true end
  ok(listed.KoboldsCandleWindowEscape and not listed.KoboldsCandleWindow, "Escape goes through a frame of ours, not the window's")
  local function escape()        -- what the game's Escape does with UISpecialFrames
    for _, n in ipairs(_G.UISpecialFrames) do
      local fr = _G[n]
      if type(fr) == "table" and fr:IsShown() == true then fr:Hide() end
    end
  end
  b.zoneB.scripts.OnClick(b.zoneB)
  escape()
  client.tick(0.1)
  ok(W.state.picker == false and f:IsShown() == true and b.escape:IsShown() == true, "Escape closes the picker first; the window stays")
  escape()
  ok(f:IsShown() ~= true, "the next Escape closes the window")
  pcall(client.slash, "look")
  ok(f:IsShown() == true and b.escape:IsShown() == true, "opened again, Escape is armed again")
  b.escape.scripts.OnHide(b.escape)  -- hidden with the interface: still "shown" itself
  ok(f:IsShown() == true, "the interface hidden does not close the window")
  -- hasQuests counts with View.count when the logic has it (no "show all" list built just to count)
  local V = NS.View
  local rowsAll, asked = 0, 0
  local rows = V.rows
  V.rows = function(z, e, o) if o and o.all then rowsAll = rowsAll + 1 end return rows(z, e, o) end
  V.count = function() asked = asked + 1 return { total = 5, take = 2 } end
  ok(W.hasQuests("m1413", W.env()) == true and asked == 1 and rowsAll == 0, "hasQuests asks View.count, builds no list")
  V.count = function() return 0 end
  ok(W.hasQuests("m1413", W.env()) == false and rowsAll == 0, "a count of 0: no quests")
  V.count = nil
  ok(W.hasQuests("m1413", W.env()) == true and rowsAll == 1, "without View.count: the list's total, as before")
  V.rows = rows
  -- R24: pooled sheet textures keep no picture
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local view = {}
  local sheet = NS.QuestSheet.create(holder, { view = view, sel = function() return 840 end })
  sheet:paint({ { kind = "gains", xp = 100 } }, 300, W.env())
  local t1 = sheet.tex[1]
  ok(t1 and t1.texture == "Interface\\Icons\\XP_Icon", "the XP icon is drawn")
  t1.SetAtlas = false          -- a client without SetAtlas
  sheet:paint({ { kind = "check", mark = "check", ok = true, text = "Level 5" } }, 300, W.env())
  ok(sheet.tex[1] == t1 and rawget(t1, "texture") == nil, "R24: reused for a tick without SetAtlas, it no longer shows the XP icon")
end

-- R24 with WN3: a build that fails half way leaves nothing on screen, says what failed once, and is tried again on a
-- later open a bounded number of times, never making a second frame of a name. The game shows a new frame (the
-- stand-in makes them hidden), so here every frame is made shown, as in the game.
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "WN3: " .. n) end
  local CF = _G.CreateFrame
  local named = {}
  _G.CreateFrame = function(kind, name, ...)
    local fr = CF(kind, name, ...)
    fr.shown = true                     -- as the game makes it
    if name then named[name] = (named[name] or 0) + 1 end
    return fr
  end
  local create = NS.Panel.create
  local tries = 0
  NS.Panel.create = function(...) tries = tries + 1 error("no panel today") end
  client.chat = {}
  pcall(client.slash, "look")
  local f1 = _G.KoboldsCandleWindow
  ok(type(f1) == "table" and f1:IsShown() ~= true, "a build that failed after the frame was made leaves it hidden")
  local hidden = true
  for _, fr in ipairs(client.frames) do
    if fr.parent == _G.UIParent and fr:IsShown() == true and fr ~= _G.DEFAULT_CHAT_FRAME and fr.name ~= "KoboldsCandleMinimapButton" then hidden = false end
  end
  ok(hidden, "nothing it made under UIParent is left shown (the catcher, the Escape frame)")
  pcall(client.slash, "look")
  ok(tries == 2 and W.frame() == nil and named.KoboldsCandleWindow == 1 and named.KoboldsCandleWindowSearch == 1,
    "a later open tries again, without a second frame of the window's names (" .. tries .. " tries, "
    .. tostring(named.KoboldsCandleWindow) .. " named)")
  local said = 0
  for _, l in ipairs(client.chat) do if l:find("could not be built", 1, true) then said = said + 1 end end
  ok(said == 1, "the same failure is said once (" .. said .. " lines)")
  NS.Panel.create = create
  pcall(client.slash, "look")
  ok(W.frame() ~= nil and W.frame():IsShown() == true and tries == 2, "the third try builds the window, shown")
  local esc = 0
  for _, n in ipairs(_G.UISpecialFrames) do if n == "KoboldsCandleWindowEscape" then esc = esc + 1 end end
  ok(esc == 1 and named.KoboldsCandleWindowEscape == 1, "the Escape frame is one, listed once")
  for _, n in ipairs(_G.UISpecialFrames) do local fr = _G[n] if type(fr) == "table" and fr:IsShown() == true then fr:Hide() end end
  ok(W.frame():IsShown() ~= true, "and Escape closes the window")
  _G.CreateFrame = CF
end
do
  local NS = boot({ art = true })
  local W = NS.Window
  local tries = 0
  local CF = _G.CreateFrame
  _G.CreateFrame = function(kind, name, ...)
    if name == "KoboldsCandleWindow" then tries = tries + 1 error("no frames today") end
    return CF(kind, name, ...)
  end
  client.chat = {}
  for _ = 1, 5 do pcall(client.slash, "look") end
  pcall(client.slash, "")
  local said, gaveUp = 0, 0
  for _, l in ipairs(client.chat) do
    if l:find("could not be built", 1, true) then said = said + 1 end
    if l:find("tries", 1, true) then gaveUp = gaveUp + 1 end
  end
  check(tries == W.BUILD_TRIES and said == 2 and gaveUp == 1 and W.frame() == nil,
    "R24: a build that keeps failing is tried " .. W.BUILD_TRIES .. " times, each failure said once (" .. tries .. " tries, " .. said .. " lines)")
  -- (the icon sheet had the same guard; it was removed by M1-055)
  _G.CreateFrame = CF
end

-- R15: a face the client refuses falls back to the client's own font file (read, never assigned)
do
  local NS = boot({ art = true })
  local Skin = NS.Skin
  local function ok(c, n) return check(c, "R15: " .. n) end
  local function fsWith(refuse)
    local fs = { font = false }
    fs.SetFont = function(self, file, size, flags)
      if refuse[file] == "false" then return false end
      if refuse[file] == "silent" then return nil end
      self.font = { file, size, flags }
      return true
    end
    fs.GetFont = function(self) if self.font then return self.font[1], self.font[2] end return nil end
    return fs
  end
  local fs = fsWith({})
  ok(Skin.font(fs, "name") == true and fs.font[1] == "Fonts\\FRIZQT__.TTF" and fs.font[2] == 15, "a face that takes is used")
  _G.STANDARD_TEXT_FONT = "Fonts\\ARHei.ttf"
  Skin.reset()
  fs = fsWith({ ["Fonts\\FRIZQT__.TTF"] = "false" })
  ok(Skin.font(fs, "name") == false and fs.font and fs.font[1] == "Fonts\\ARHei.ttf" and fs.font[2] == 15,
    "SetFont answers false: STANDARD_TEXT_FONT at the same size (" .. tostring(fs.font and fs.font[1]) .. ")")
  _G.STANDARD_TEXT_FONT = nil
  Skin.reset()
  local read = 0
  _G.GameFontNormal = { GetFont = function() read = read + 1 return "Fonts\\2002.ttf", 12 end,
    SetFont = function() error("never assigned") end }
  fs = fsWith({ ["Fonts\\ARIALN.TTF"] = "silent" })
  ok(Skin.font(fs, "line") == false and fs.font and fs.font[1] == "Fonts\\2002.ttf" and read == 1,
    "no font afterwards: the file GameFontNormal reads back (" .. tostring(fs.font and fs.font[1]) .. ")")
  local probes = table.concat(Skin.probes(), "\n")
  ok(probes:find("fontfile;Fonts\\ARIALN.TTF;refused, the client's font used", 1, true) ~= nil, "the probes say so")
  _G.GameFontNormal = nil
  Skin.reset()
  fs = fsWith({ ["Fonts\\ARIALN.TTF"] = "false" })
  ok(Skin.font(fs, "line") == false and fs.font == false, "no client font found: nothing else is tried, no error")
end

-- What the logic's next build (L1) adds, drawn when it is there: a section of its own title, a quest Candle cannot
-- judge at half strength with its reason, a log quest the data lacks, a failed quest
do
  local NS = boot({ art = true })
  local W, V = NS.Window, NS.View
  local function ok(c, n) return check(c, "L1 rows: " .. n) end
  pcall(client.slash, "look")
  local rows = V.rows
  V.rows = function(zone, env, opts)
    if opts and opts.all then return rows(zone, env, opts) end
    return {
      { key = "log", title = "In your log", rows = {
        { id = 990001, name = "A Quest Candle Lacks", level = 12, unknown = true, mark = { mark = "progress", colour = "yellow" }, kinds = {} },
        { id = 842, name = "Crossroads Conscription", level = 12, line = "Level 12 \194\183 Gornek", kinds = {},
          mark = { mark = "progress", colour = "yellow", failed = true } } } },
      { key = "unsure", title = "Might be for you", rows = {
        { id = 841, name = "A Maybe Quest", level = 11, line = "Level 11 \194\183 Someone", kinds = {},
          mark = { mark = "take", colour = "yellow", unsure = true, why = "Needs Leatherworking 150: not checked" } } } },
    }, { shown = 3, total = 3, log = 2, take = 0 }
  end
  W.paint()
  local heads, byId = {}, {}
  for _, h in ipairs(W.view.heads or {}) do heads[h.key] = h.title end
  for _, d in ipairs(W.view.rows or {}) do byId[d.id] = d end
  ok(heads.unsure == "Might be for you", "a section the panel did not know is drawn under its own title")
  local u = byId[990001]
  ok(u and u.line == "Level 12 \194\183 not in Candle's data" and u.name == "A Quest Candle Lacks", "an unknown row from its own name and level (" .. tostring(u and u.line) .. ")")
  local fl = byId[842]
  ok(fl and fl.line:find("^Failed") ~= nil, "a failed quest says Failed in line two (" .. tostring(fl and fl.line) .. ")")
  local un = byId[841]
  ok(un and un.alpha == 0.5 and un.line:find("Needs Leatherworking 150: not checked", 1, true) ~= nil, "a quest Candle cannot judge at half strength, with its reason")
  ok(byId[842] and byId[842].alpha == 1, "the others at full strength")
  W.open(990001)
  ok(W.view.error == nil and W.view.open == 990001 and type(W.view.box) == "table", "the unknown quest opens a box, however short")
  W.back()
  local lines = W.lines()
  ok(table.concat(lines, "\n"):find("not in Candle's data", 1, true) ~= nil, "/candle look print says it too")
  V.rows = rows
  V.reset()
end

-- The panel is a component: two of them under two parents, each with its own state and zone, both paint; neither
-- touches the other
do
  local NS = boot({ art = true })
  local function ok(c, n) return check(c, "two panels: " .. n) end
  local hostA = _G.CreateFrame("Frame", nil, UIParent)
  local hostB = _G.CreateFrame("Frame", nil, UIParent)
  local sA, sB = NS.State.new(), NS.State.new()
  local A = NS.Panel.create(hostA, { state = sA, search = true })
  local B = NS.Panel.create(hostB, { state = sB, search = true })
  ok(A.frame.parent == hostA and B.frame.parent == hostB, "each panel's frame is a child of its own parent")
  A:Layout(384, 600); B:Layout(384, 600)
  sA:setZone("m1411"); sB:setZone("m1413")
  local function rowsOfView(p) local n = 0 for _, it in ipairs(p.view.items or {}) do if it.kind == "row" then n = n + 1 end end return n end
  ok(A.view.head.zone == "Durotar" and B.view.head.zone == "The Barrens", "each shows its own zone (" .. tostring(A.view.head.zone) .. ", " .. tostring(B.view.head.zone) .. ")")
  ok(rowsOfView(A) > 0 and rowsOfView(B) > 0 and #A.view.rows > 0 and #B.view.rows > 0, "both lists are built and drawn")
  local id
  for _, it in ipairs(B.view.items) do if it.kind == "row" then id = it.row.id break end end
  sB:openQuest(id)
  ok(B.view.open == id and type(B.view.box) == "table" and A.view.open == nil and A.view.box == nil, "a quest opened in one leaves the other's list")
  local before = A.counts.listBuild
  local s = A.search.box
  s.text = "Conscript"
  s.scripts.OnTextChanged(s, true)
  client.tick(NS.Panel.FIND_WAIT + 0.05)
  ok(sA.find == "Conscript" and sB.find == "" and A.counts.listBuild == before + 1, "its own search box searches its own list")
  ok(NS.Window.frame() == nil, "and Candle's window was never built")
end

-- ==== LIST (2026-11-19, notes/own-window-plan.md 4.2; notes/view.md 9): the log in the list =============================
-- "In your log, elsewhere" by zone (per-group folds, the zone name a link of its own, the section still one line when
-- folded), the log count "N / cap", tracked rows and shift-click, the foot of the quest box (a stand-in bar: the real
-- one is QuestSheet.actions, built by another item). A panel on a host of its own, given a made env.
do
  local NS = boot({ art = true })
  local V = NS.View
  local function ok(c, n) return check(c, "LIST: " .. n) end
  local base = NS.Panel.env()
  local function envWith(over)
    local e = {}
    for k, v in pairs(base) do e[k] = v end
    for k, v in pairs(over or {}) do e[k] = v end
    return e
  end
  -- two quests each of three other zones that land under "elsewhere" in Durotar (nothing to do on its map)
  local ZONES = { "m1413", "m1412", "m1420" }
  local cand, logT = {}, {}
  for _, zk in ipairs(ZONES) do
    local z = NS.DB.zone(zk, "H")
    local n = 0
    for _, id in ipairs(z and z.quests or {}) do
      local q = NS.DB.quest(id, "H")
      if q and q.home == zk and n < 6 then cand[#cand + 1] = { id = id, zone = zk }; logT[id] = "active"; n = n + 1 end
    end
  end
  local probe = envWith({ log = logT })
  local secs = V.rows("m1411", probe)
  local inElse = {}
  for _, s in ipairs(secs) do if s.key == "elsewhere" then for _, r in ipairs(s.rows) do inElse[r.id] = true end end end
  local pick, per = {}, {}
  for _, c in ipairs(cand) do
    per[c.zone] = per[c.zone] or 0
    if inElse[c.id] and per[c.zone] < 2 then pick[#pick + 1] = c; per[c.zone] = per[c.zone] + 1 end
  end
  ok(#pick == 6, "six quests of three zones for elsewhere (" .. #pick .. ")")
  local log, logInfo = {}, {}
  for i, c in ipairs(pick) do
    log[c.id] = (i % 2 == 0) and "ready" or "active"
    logInfo[c.id] = { header = NS.DB.zone(c.zone, "H").name }
  end
  local tracked = { [pick[1].id] = true, [pick[3].id] = true }
  local env = envWith({ log = log, logInfo = logInfo, logCap = 40, tracked = tracked })
  local host = _G.CreateFrame("Frame", nil, UIParent)
  local st = NS.State.new()
  local P = NS.Panel.create(host, { state = st, env = function() return env end })
  P:Layout(384, 2400)
  st:setZone("m1411")
  -- (LIST2: the headers of a hand-in place or an area are kind "group" too, with `sub`; these checks are of the zone groups)
  local function itemsOf(kind) local t = {} for _, it in ipairs(P.view.items or {}) do if it.kind == kind and not it.sub then t[#t + 1] = it end end return t end
  local function headOf(key) for _, it in ipairs(P.view.items or {}) do if it.kind == "head" and it.key == key then return it end end end

  -- the section folded by default: ONE line
  local eh = headOf("elsewhere")
  ok(eh and eh.folded == true and eh.n == 6 and #itemsOf("group") == 0, "folded by default: one line, no group, no row")
  local onlyHead = true
  for i, it in ipairs(P.view.items) do if it == eh and P.view.items[i + 1] and P.view.items[i + 1].kind ~= "head" then onlyHead = false end end
  ok(onlyHead, "nothing under the folded section's line")

  -- unfolded: one group per zone, by name, each with its own header, ready first
  st:toggleFold("elsewhere")
  local gs = itemsOf("group")
  local names = {}
  for i, g in ipairs(gs) do names[i] = g.name end
  local want = {}
  for _, zk in ipairs(ZONES) do want[#want + 1] = NS.DB.zone(zk, "H").name end
  table.sort(want, function(a, b) return a:lower() < b:lower() end)
  ok(#gs == 3 and table.concat(names, "|") == table.concat(want, "|"), "three zone groups in name order (" .. table.concat(names, "|") .. ")")
  local orderOk, i0 = true, nil
  for i, it in ipairs(P.view.items) do
    if it.kind == "group" then i0 = i end
    if it.kind == "row" and i0 and P.view.items[i - 1].kind == "row" and P.view.items[i - 1].row.mark.mark ~= "turnin"
       and it.row.mark.mark == "turnin" then orderOk = false end
  end
  ok(orderOk, "ready to hand in first in each group")
  ok(#P.view.groups == 3 and P.view.groups[1].zone ~= nil and P.view.groups[1].count:find("1 ready", 1, true),
    "each group header is drawn with its zone and count (" .. tostring(P.view.groups[1] and P.view.groups[1].count) .. ")")

  -- one group folded by itself: its rows go, the others stay; the section stays open
  local g1 = gs[1]
  local gp
  for _, p in ipairs(P.groupPool) do if p.key == g1.key then gp = p end end
  ok(gp ~= nil, "the first group has a header widget")
  gp.b:Click()
  ok(st.folded["elsewhere:" .. g1.key] == true, "a click on the group's header folds it (state.folded[\"elsewhere:\" .. key])")
  local rowsLeft, gFold = 0, nil
  for _, it in ipairs(P.view.items) do
    if it.kind == "row" and it.row.group == g1.key then rowsLeft = rowsLeft + 1 end
    if it.kind == "group" and it.key == g1.key then gFold = it.folded end
  end
  ok(rowsLeft == 0 and gFold == true and #itemsOf("group") == 3 and headOf("elsewhere").folded == false,
    "folded: its rows hidden, its header kept, the other groups and the section untouched")
  -- the zone name is a link of its own: it goes to the zone, and does not fold
  local before = st.folded["elsewhere:" .. g1.key]
  for _, p in ipairs(P.groupPool) do if p.key == gs[2].key then gp = p end end
  local zoneTo = gs[2].zone
  gp.link:Click()
  ok(st.zone == zoneTo and st.folded["elsewhere:" .. g1.key] == before and st.folded["elsewhere:" .. gs[2].key] == nil,
    "a click on a group's zone name goes to that zone (" .. tostring(st.zone) .. "), no fold changes")
  ok(gp.link ~= gp.b and gp.link.parent == gp.b, "the zone name is its own click target, on top of the header")
  st:setZone("m1411")
  -- a group whose header names no zone: a plain name (the link does not take the mouse)
  local env2 = envWith({ log = { [pick[1].id] = "active" }, logInfo = { [pick[1].id] = { header = "Not A Zone" } } })
  local P2 = NS.Panel.create(_G.CreateFrame("Frame", nil, UIParent), { state = NS.State.new(), env = function() return env2 end })
  P2:Layout(384, 800)
  P2.state:setZone("m1411"); P2.state:toggleFold("elsewhere")
  local g2 = P2.view.groups and P2.view.groups[1]
  ok(g2 and g2.name == "Not A Zone" and g2.zone == nil and P2.groupPool[1].zone == false, "a header that names no zone: no zone to go to")
  P2.groupPool[1].link:Click()
  ok(P2.state.zone == "m1411", "and its name goes nowhere")

  -- search keeps working: a quest of a folded group is found, the folds are not in the way (review LK11 a: the group
  -- folded is the one that holds the quest searched for)
  local holder
  for _, it in ipairs(P.view.items) do if it.kind == "group" and it.zone == pick[1].zone then holder = it end end
  ok(holder ~= nil, "LK11 a: the group of the quest searched for")
  local foldedHere = holder and not holder.folded
  if foldedHere then st:toggleGroup(holder.key) end
  ok(st:groupFolded(holder and holder.key), "LK11 a: that group is folded before the search")
  st:toggleFold("elsewhere")
  local q1 = NS.DB.quest(pick[1].id, "H")
  st:setFind(q1.name)
  local found = false
  for _, it in ipairs(P.view.items) do if it.kind == "row" and it.row.id == pick[1].id then found = true end end
  ok(found and headOf("elsewhere") and headOf("elsewhere").folded == false, "a search finds a quest of the folded section and group")
  st:setFind("")
  ok(headOf("elsewhere").folded == true, "the search cleared: folded again")
  if foldedHere then st:toggleGroup(holder.key) end
  -- the marker filter: only the marker's quests (as before); elsewhere rows are not on Durotar's map
  local mk = V.markers("m1411", env)
  if mk[#mk] then
    st:filterMarker(mk[#mk])
    local stray = 0
    local allowed = {}
    for _, id in ipairs(mk[#mk].ids) do allowed[id] = true end
    for _, it in ipairs(P.view.items) do if it.kind == "row" and not allowed[it.row.id] then stray = stray + 1 end end
    ok(stray == 0 and #itemsOf("group") == 0, "the marker filter still lists only its quests")
    st:filterMarker(nil)
  end

  -- the log count
  ok(P.view.head.log == "6 / 40 in your log", "the log count with a cap (" .. tostring(P.view.head.log) .. ")")
  ok(P.view.head.count:match("^%d+ for you now \194\183 %d+ in the zone$") ~= nil, "the zone count is kept (" .. P.view.head.count .. ")")
  ok(P.logCount.shown == true and P.logCount.text == "6 / 40 in your log", "drawn on the chip's line")
  env = envWith({ log = log, logInfo = logInfo, logCap = nil, tracked = tracked })
  st:setAll(false)
  ok(P.view.head.log == "6 in your log", "without a cap: the number held alone (" .. tostring(P.view.head.log) .. ")")
  env = envWith({ log = log, logInfo = logInfo, logCap = 40, logPartial = true, tracked = tracked })
  st:setAll(false)
  ok(P.view.head.log == "6+ / 40 in your log", "more held than the walk saw: 6+ (" .. tostring(P.view.head.log) .. ")")
  env = envWith({ log = false, logCap = 40 })
  st:setAll(false)
  ok(P.view.head.log == nil and P.logCount.shown == false, "the log not known: no log count")
  ok(NS.Panel.logCount({ log = {}, logCap = 0 }) == "0 in your log", "a cap of 0 is no cap")

  -- tracked rows
  env = envWith({ log = log, logInfo = logInfo, logCap = 40, tracked = tracked })
  st:toggleFold("elsewhere"); st:toggleGroup(g1.key)
  local tr, untr = 0, 0
  for _, d in ipairs(P.view.rows) do if d.tracked then tr = tr + 1 else untr = untr + 1 end end
  ok(tr == 2 and untr >= 4, "a mark on the two tracked rows (" .. tr .. " marked, " .. untr .. " not)")
  local barsShown = 0
  for _, p in ipairs(P.rowPool) do if p.row and p.trackBar.shown == true then barsShown = barsShown + 1 end end
  ok(barsShown == 2, "the strip is shown on those two cards only (" .. barsShown .. ")")
  local lines = NS.Panel.questTip(V.rows("m1411", env)[1].rows[1], env)
  ok(type(lines) == "table", "a row's tooltip still builds")
  env = envWith({ log = log, logInfo = logInfo, logCap = 40, tracked = { [999999] = true, [pick[2].id] = true } })
  env.tracked[pick[2].id] = true
  st:emit(NS.State.scopes("listPlace"))
  tr = 0
  for _, d in ipairs(P.view.rows) do if d.tracked then tr = tr + 1 end end
  ok(tr == 1, "a wheel-notch paint (listPlace) follows env.tracked without building the list (" .. tr .. ")")
  env = envWith({ log = log, logInfo = logInfo, logCap = 40 })    -- env.tracked nil: not known
  st:emit(NS.State.scopes("listPlace"))
  tr = 0
  for _, d in ipairs(P.view.rows) do if d.tracked then tr = tr + 1 end end
  barsShown = 0
  for _, p in ipairs(P.rowPool) do if p.row and p.trackBar.shown == true then barsShown = barsShown + 1 end end
  ok(tr == 0 and barsShown == 0, "env.tracked nil: no mark at all")
  ok(NS.Panel.tracked({ id = 5, mark = { mark = "take" } }, { log = {}, tracked = { [5] = true } }) == nil,
    "a quest not held is never marked tracked")

  -- shift-click on a held quest's row
  env = envWith({ log = log, logInfo = logInfo, logCap = 40, tracked = tracked })
  st:emit(NS.State.scopes("listPlace"))
  local shift = false
  _G.IsShiftKeyDown = function() return shift end
  local realTrack = NS.Game.track
  local calls = {}
  NS.Game.track = function(id, on) calls[#calls + 1] = { id, on } return true end
  local function cardOf(id) for _, p in ipairs(P.rowPool) do if p.row and p.row.id == id then return p end end end
  local c1, c2 = cardOf(pick[1].id), cardOf(pick[2].id)
  ok(c1 and c2, "the two cards are drawn")
  local buildsBefore = P.counts.listBuild
  shift = true
  c1.b:Click()
  ok(#calls == 1 and calls[1][1] == pick[1].id and calls[1][2] == nil and st.open == false,
    "shift-click on a tracked quest: NS.Game.track(id), flipped on the game's own state (LK14 b), the quest is not opened")
  c2.b:Click()
  ok(#calls == 2 and calls[2][1] == pick[2].id and calls[2][2] == nil, "shift-click on an untracked one: track(id)")
  -- the track box (2026-11-19): shown on held rows, filled on the tracked ones; a plain click on it tracks, opens nothing
  do
    local on, off, none = 0, 0, 0
    for _, d in ipairs(P.view.rows) do
      if d.trackBox == "on" then on = on + 1 elseif d.trackBox == "off" then off = off + 1 else none = none + 1 end
    end
    ok(on == 2 and off >= 1, "the track box: filled on the two tracked rows, empty on the other held rows (" .. on .. " / " .. off .. " / " .. none .. ")")
    ok(c1.trackBox.shown == true and c1.trackBoxOn.shown == true and c2.trackBox.shown == true and c2.trackBoxOn.shown ~= true,
      "the box is drawn on both cards, its fill on the tracked one only")
    local notHeld
    for _, p in ipairs(P.rowPool) do if p.row and p.b.shown ~= false and not NS.Panel.held(p.row, env) then notHeld = p end end
    ok(notHeld == nil or notHeld.trackBox.shown ~= true, "no box on a quest that is not in the log")
    shift = false
    local n0 = #calls
    c2.trackBox:Click()
    ok(#calls == n0 + 1 and calls[#calls][1] == pick[2].id and calls[#calls][2] == nil and st.open == false,
      "a plain click on the box: NS.Game.track(id), the quest is not opened")
    local tipLines = NS.Panel.trackTip(c2.row, env)
    ok(tipLines[1].text == "Track" and NS.Panel.trackTip(c1.row, env)[1].text == "Stop tracking", "the box's tooltip names the action")
    calls[#calls] = nil       -- the checks below count the calls from the two shift-clicks on
    shift = true
  end
  -- LK5: what the game answered is said; a raising call says so; a plain success with no words says nothing
  client.chat = {}
  NS.Game.track = function(id, on) calls[#calls + 1] = { id, on } return false, "The game did not take it in combat; try again after the fight." end
  c1.b:Click()
  ok(client.chat[#client.chat] and client.chat[#client.chat]:find("did not take it in combat", 1, true) ~= nil,
    "LK5: a refusal is said (" .. tostring(client.chat[#client.chat]) .. ")")
  NS.Game.track = function(id, on) calls[#calls + 1] = { id, on } return true, "Candle's own list: the game's tracker is not changed (x)." end
  c1.b:Click()
  ok(client.chat[#client.chat] and client.chat[#client.chat]:find("Candle's own list", 1, true) ~= nil, "LK5: the switch to Candle's own list is said")
  NS.Game.track = function(id) calls[#calls + 1] = { id } error("no tracking today") end
  c1.b:Click()
  ok(client.chat[#client.chat] and client.chat[#client.chat]:find("that did not work", 1, true) ~= nil
    and client.chat[#client.chat]:find("no tracking today", 1, true) ~= nil, "LK5: a raising call is said")
  local nChat = #client.chat
  NS.Game.track = function(id, on) calls[#calls + 1] = { id, on } return true end
  c1.b:Click()
  ok(#client.chat == nChat and st.open == false, "LK5: a plain success says nothing; no shift-click opened the quest")
  for _ = 1, 4 do table.remove(calls) end
  ok(P.counts.listBuild == buildsBefore, "tracking repaints without building the list")
  shift = false
  c2.b:Click()
  ok(#calls == 2 and st.open == true and st.sel == pick[2].id, "a plain click opens the quest as before, no track call")
  st:back()
  -- a quest that is not held: shift-click opens it
  local notHeld
  for _, p in ipairs(P.rowPool) do if p.row and not log[p.row.id] and p.row.mark.mark == "take" then notHeld = p break end end
  shift = true
  if notHeld then
    local nid = notHeld.row.id
    notHeld.b:Click()
    ok(#calls == 2 and st.open == true and st.sel == nid, "shift-click on a quest not held: opened, never tracked")
    st:back()
  end
  -- without NS.Game.track: shift-click opens
  NS.Game.track = nil
  c1 = cardOf(pick[1].id)
  c1.b:Click()
  ok(#calls == 2 and st.open == true and st.sel == pick[1].id, "without NS.Game.track a shift-click opens the quest")
  st:back()
  -- no IsShiftKeyDown at all: a plain click
  NS.Game.track = function(id, on) calls[#calls + 1] = { id, on } return true end
  _G.IsShiftKeyDown = nil
  cardOf(pick[1].id).b:Click()
  ok(#calls == 2 and st.open == true, "no IsShiftKeyDown in the client: a plain click")
  st:back()
  NS.Game.track = realTrack

  -- the foot of the quest box: a stand-in bar to the 4.1 contract
  local realActions = NS.QuestSheet.actions
  local function standIn(height)
    local made = {}
    NS.QuestSheet.actions = function(parent, h)
      local fr = _G.CreateFrame("Frame", nil, parent)
      local pts = {}
      fr.SetPoint = function(self, ...) pts[#pts + 1] = { ... } end
      fr.ClearAllPoints = function() for k in pairs(pts) do pts[k] = nil end end
      fr.SetHeight = function(self, v) self.height = v end
      local bar = { frame = fr, pts = pts, paints = {}, host = h, parent = parent }
      function bar:paint(id, e, w)
        self.paints[#self.paints + 1] = { id, e, w }
        if type(height) == "function" then return height() end
        return height
      end
      made[#made + 1] = bar
      return bar
    end
    return made
  end
  local function boxPanel()
    local s = NS.State.new()
    local p = NS.Panel.create(_G.CreateFrame("Frame", nil, UIParent), { state = s, env = function() return env end })
    p:Layout(384, 700)
    s:setZone("m1411")
    return p, s
  end
  NS.QuestSheet.actions = nil
  local P0, s0 = boxPanel()
  s0:openQuest(pick[1].id)
  local _, _, sheetH0 = P0:sheetGeometry()
  ok(P0.foot == nil and P0.view.foot == nil, "no QuestSheet.actions: no foot, the box as before")
  local made = standIn(0)
  local PA, sA = boxPanel()
  local bar = made[1]
  ok(#made == 1 and bar.parent == PA.boxHost and PA.foot == bar, "made once, under the quest box")
  sA:openQuest(pick[1].id)
  local _, _, sheetHA = PA:sheetGeometry()
  ok(#bar.paints == 1 and bar.paints[1][1] == pick[1].id and bar.paints[1][2] == env and bar.paints[1][3] == 384 - 19,
    "bar:paint(questId, env, width) on the box paint (" .. tostring(bar.paints[1] and bar.paints[1][3]) .. ")")
  ok(PA.view.foot.h == 0 and bar.frame.shown == false and sheetHA == sheetH0, "height 0: no foot, the sheet as tall as before")
  made = standIn(30)
  local PB, sB = boxPanel()
  bar = made[1]
  sB:openQuest(pick[1].id)
  local _, _, sheetHB = PB:sheetGeometry()
  local bl, br = false, false
  for _, pt in ipairs(bar.pts) do
    if pt[1] == "BOTTOMLEFT" and pt[2] == PB.boxHost then bl = true end
    if pt[1] == "BOTTOMRIGHT" and pt[2] == PB.boxHost then br = true end
  end
  ok(bl and br and bar.frame.height == 30 and bar.frame.shown == true, "height 30: shown, fixed to the bottom of the box")
  ok(sheetHB == sheetH0 - 30 - NS.Panel.SIZE.footGap and PB.sheet.point and PB.sheet.point[5] == 9 + 30 + NS.Panel.SIZE.footGap,
    "the scrolled sheet ends above the foot (" .. tostring(sheetH0) .. " -> " .. tostring(sheetHB) .. ")")
  local n0 = #bar.paints
  sB:scrollBox(-1, 48)
  ok(#bar.paints == n0, "a wheel notch on the box does not repaint the foot (it does not scroll)")
  sB:openQuest(pick[2].id)
  ok(#bar.paints == n0 + 1 and bar.paints[#bar.paints][1] == pick[2].id, "another quest opened: painted again for it")
  PB:Layout(400, 700); PB:Paint({ boxPlace = true })
  ok(#bar.paints == n0 + 2 and bar.paints[#bar.paints][3] == 400 - 19, "a new size: painted again at the new width")
  -- LK11 b: ONE panel whose bar's height goes 30 -> 0 -> 30: the bar hidden and shown again, the sheet re-anchored
  local hh = 30
  made = standIn(function() return hh end)
  local PD, sD = boxPanel()
  local barD = made[1]
  local gap = NS.Panel.SIZE.footGap
  local function bottomY() return PD.sheet.point and PD.sheet.point[5] end
  sD:openQuest(pick[1].id)
  ok(barD.frame.shown == true and bottomY() == 9 + 30 + gap, "LK11 b: height 30: shown, the sheet above it (" .. tostring(bottomY()) .. ")")
  hh = 0
  sD:openQuest(pick[2].id)
  ok(barD.frame.shown == false and bottomY() == 9, "LK11 b: then 0 on the same panel: hidden, the sheet to the bottom (" .. tostring(bottomY()) .. ")")
  hh = 30
  sD:openQuest(pick[1].id)
  ok(barD.frame.shown == true and bottomY() == 9 + 30 + gap, "LK11 b: then 30 again: shown, the sheet above it")
  local got = nil
  sB:listen(function(sc) got = sc end)
  bar.host.changed()
  ok(got and got.box and got.list, "host.changed() after an action repaints the box and the list")
  NS.QuestSheet.actions = function() error("broken bar") end
  local PC, sC = boxPanel()
  sC:openQuest(pick[1].id)
  ok(PC.foot == nil and PC.footErr ~= nil and PC.view.box ~= nil, "a bar that fails to build: no foot, the box still drawn")
  NS.QuestSheet.actions = realActions

  -- the hide option went with the panel on the game's map window (review MT16 e, WN10): a host passing it still gets
  -- every section
  local PH = NS.Panel.create(_G.CreateFrame("Frame", nil, UIParent), { state = NS.State.new(), env = function() return env end,
    hide = { log = true, elsewhere = true } })
  PH:Layout(384, 800)
  PH.state:setZone("m1411"); PH.state:toggleFold("elsewhere")
  local shownElse = false
  for _, it in ipairs(PH.view.items) do if it.kind == "head" and it.key == "elsewhere" then shownElse = true end end
  ok(shownElse, "MT16 e: no hide option any more: \"elsewhere\" is listed")
  _G.IsShiftKeyDown = nil
end

-- ==== LIST2 (2026-11-19, notes/own-window-plan.md 4.2b; notes/view.md 11): the list read like a quest log ==========
-- Six held quests of Durotar on a panel of its own (a made env): three ready to hand in at two people, three in
-- progress (stand-in objective lines, one with two left, one with none from the game); "You can take" by area; a
-- tracked row's strip in its places' colour; the quest under the mouse lit without building or placing anything.
do
  local NS = boot({ art = true })
  local V = NS.View
  local function ok(c, n) return check(c, "LIST2: " .. n) end
  local base = NS.Panel.env()
  local function envWith(over)
    local e = {}
    for k, v in pairs(base) do e[k] = v end
    for k, v in pairs(over or {}) do e[k] = v end
    return e
  end
  -- Durotar's quests whose first hand-in person stands on its map, by that person
  local byEnder, enderOrder, withObj = {}, {}, {}
  local seen = {}
  for _, s in ipairs(V.rows("m1411", envWith({ log = {} }), { all = true })) do
    if s.key ~= "elsewhere" then
      for _, r in ipairs(s.rows) do
        local e1
        for _, e in ipairs(r.enders or {}) do if type(e.x) == "number" then e1 = e break end end
        local q = NS.DB.quest(r.id, "H")
        if e1 and q and q.home == "m1411" and not seen[r.id] then
          seen[r.id] = true
          if not byEnder[e1.key] then byEnder[e1.key] = {}; enderOrder[#enderOrder + 1] = e1.key end
          table.insert(byEnder[e1.key], { id = r.id, ender = e1.name, objs = #(q.objectives or {}) })
        end
      end
    end
  end
  local A, B
  for _, k in ipairs(enderOrder) do
    if not A and #byEnder[k] >= 2 then A = k elseif A and not B and k ~= A then B = k end
  end
  local ready = { byEnder[A][1], byEnder[A][2], byEnder[B][1] }
  local used = { [ready[1].id] = true, [ready[2].id] = true, [ready[3].id] = true }
  local act = {}
  for _, k in ipairs(enderOrder) do
    for _, c in ipairs(byEnder[k]) do if not used[c.id] and c.objs > 0 and #act < 3 then act[#act + 1] = c; used[c.id] = true end end
  end
  ok(A and B and #act == 3, "three ready quests at two people and three with objectives in Durotar")
  local log = {}
  for _, c in ipairs(ready) do log[c.id] = "ready" end
  for _, c in ipairs(act) do log[c.id] = "active" end
  -- the game's lines: two left of three (a1), one left (a2), none given (a3: the data's words, no count)
  local lines = {
    [act[1].id] = { { text = "Thing A: 3/10", type = "monster", need = 10, have = 3 }, { text = "Thing B: 1/4", type = "item", need = 4, have = 1 },
      { text = "Thing C: 2/2", type = "object", need = 2, have = 2, finished = true } },
    [act[2].id] = { { text = "Thing D: 5/5", type = "monster", need = 5, have = 5, finished = true }, { text = "Thing E: 2/8", type = "item", need = 8, have = 2 } },
  }
  local calls = 0
  local env = envWith({ log = log, logInfo = {}, logCap = 40, tracked = { [ready[1].id] = true, [act[1].id] = true },
    objectives = function(id) calls = calls + 1 return lines[id] end })
  local host = _G.CreateFrame("Frame", nil, UIParent)
  local st = NS.State.new()
  local P = NS.Panel.create(host, { state = st, env = function() return env end })
  P:Layout(384, 3000)
  st:setZone("m1411")
  local function itemOfRow(id) for _, it in ipairs(P.view.items) do if it.kind == "row" and it.row.id == id then return it end end end
  local function drawnOf(id) for _, d in ipairs(P.view.rows) do if d.id == id then return d end end end

  -- 1. ready to hand in, grouped by where: a header per person with its count, then its rows without "turn in to"
  local seq, inLog = {}, false
  for _, it in ipairs(P.view.items) do
    if it.kind == "head" then inLog = it.key == "log" or it.key == NS.Panel.DONE_KEY end   -- P2-043: the ready ones are "Completed"
    if inLog and it.kind == "group" then seq[#seq + 1] = "[" .. it.name .. " " .. it.n .. "]" end
    if inLog and it.kind == "row" then seq[#seq + 1] = tostring(it.row.id) .. (it.under and ("/" .. it.under) or "") end
  end
  local s = table.concat(seq, " ")
  local nameA, nameB = ready[1].ender, ready[3].ender
  ok(s:find("[" .. nameA .. " 2]", 1, true) and s:find("[" .. nameB .. " 1]", 1, true), "a header per hand-in person with its count ("
    .. s .. ")")
  local headers, firstRowAfter = 0, true
  for _, it in ipairs(P.view.items) do if it.kind == "group" and it.sub == "place" then headers = headers + 1 end end
  ok(headers == 2, "two place headers, one at a place with one quest (" .. headers .. ")")
  local r1 = itemOfRow(ready[1].id)
  ok(r1 and r1.under == "place" and not r1.base:find("turn in", 1, true) and r1.base == r1.row.lv,
    "a ready row under its header: the level alone (" .. tostring(r1 and r1.base) .. "; was " .. tostring(r1 and r1.row.line) .. ")")
  local d1 = drawnOf(ready[1].id)
  ok(d1 and d1.line == r1.base and NS.Panel.lineOf(r1.row) == r1.base, "the card and the text print say the same (" .. tostring(d1 and d1.line) .. ")")
  ok(#P.view.subs >= 2 and P.view.subs[1].sub == "place", "the headers are drawn (view.subs), apart from the zone groups (view.groups)")
  local tipText = {}
  for _, l in ipairs(NS.Panel.questTip(r1.row, env)) do tipText[#tipText + 1] = l.text end
  ok(table.concat(tipText, "|"):find("Turn in to " .. nameA, 1, true), "the row's tooltip still names who takes it")

  -- 2. in progress: what is left to do, kept right as progress changes
  local a1, a2, a3 = itemOfRow(act[1].id), itemOfRow(act[2].id), itemOfRow(act[3].id)
  ok(a1 and a1.base:find("3 / 10", 1, true) and a1.base:find("+1 more", 1, true) and not a1.base:find("turn in", 1, true),
    "two left: the first with its count, \"+1 more\" (" .. tostring(a1 and a1.base) .. ")")
  ok(a2 and a2.base:find("2 / 8", 1, true) and not a2.base:find("more", 1, true), "one left: its count alone (" .. tostring(a2 and a2.base) .. ")")
  ok(a3 and not a3.base:find(" / ", 1, true) and not a3.base:find("turn in", 1, true) and a3.base:find("^Level"),
    "no lines from the game: the data's words, no count (" .. tostring(a3 and a3.base) .. ")")
  local c0, b0 = calls, P.counts.listBuild
  st:scrollList(-1, 30); st:scrollList(1, 30)
  ok(calls == c0 and P.counts.listBuild == b0, "a wheel notch reads no objective and builds nothing (" .. (calls - c0) .. " reads)")
  lines[act[1].id][1] = { text = "Thing A: 10/10", type = "monster", need = 10, have = 10, finished = true }
  st:scrollList(-1, 30)
  ok(drawnOf(act[1].id) == nil or drawnOf(act[1].id).line:find("3 / 10", 1, true), "placed again only: the line of the last build")
  st:emit(NS.State.scopes("list"))              -- what the window does on QUEST_LOG_UPDATE
  local a1b = itemOfRow(act[1].id)
  ok(a1b and a1b.base:find("1 / 4", 1, true) and not a1b.base:find("more", 1, true),
    "the list built again (a quest event): the next objective (" .. tostring(a1b and a1b.base) .. ")")
  ok(calls - c0 <= 3, "a list build reads each row in progress once (" .. (calls - c0) .. " reads for 3)")

  -- 3. "You can take" by area: a header per hub, "Elsewhere in Durotar" after them, Low level last
  local take, inTake = {}, false
  for _, it in ipairs(P.view.items) do
    if it.kind == "head" then inTake = it.key == "take" end
    if inTake and it.kind == "group" then take[#take + 1] = it end
  end
  local hubs = NS.Model.hubs("m1411", "H")
  local hubNames = {}
  for _, h in ipairs(hubs) do hubNames[h.name] = h end
  local tn = {}
  for i, g in ipairs(take) do tn[i] = g.name end
  ok(#take >= 2 and take[1].sub == "area" and hubNames[take[1].name] ~= nil, "area headers named as Model.hubs names them ("
    .. table.concat(tn, " | ") .. ")")
  local lowAt, outAt = nil, nil
  for i, g in ipairs(take) do if g.name == "Low level" then lowAt = i elseif g.name == "Elsewhere in Durotar" then outAt = i end end
  ok((lowAt == nil or lowAt == #take) and (outAt == nil or outAt == #take or outAt == #take - 1), "Elsewhere in Durotar after the hubs, Low level last")
  -- the character by a hub that is not first in the data's order: that area comes first at the next list build
  local firstName = take[1].name
  local other
  for _, g in ipairs(take) do if hubNames[g.name] and g.name ~= firstName then other = hubNames[g.name] break end end
  local CM = _G.C_Map
  local realPos = CM.GetPlayerMapPosition
  CM.GetPlayerMapPosition = function(map) if map == 1411 then return { x = other.x / 100, y = other.y / 100 } end end
  st:emit(NS.State.scopes("list"))
  local first2
  for _, it in ipairs(P.view.items) do if it.kind == "group" and it.sub == "area" then first2 = it.name break end end
  ok(other and first2 == other.name, "standing at " .. tostring(other and other.name) .. ": its area first (" .. tostring(first2) .. ")")
  local pos = NS.Panel.playerAt("m1411", env)
  ok(pos and math.abs(pos.x - other.x) < 0.01, "Panel.playerAt in map units (" .. tostring(pos and pos.x) .. ")")
  CM.GetPlayerMapPosition = function() return nil end
  ok(NS.Panel.playerAt("m1411", env) == nil, "not on the map: no position (the data's order)")
  CM.GetPlayerMapPosition = function() error("no") end
  ok(NS.Panel.playerAt("m1411", env) == nil, "a call that raises: no position")
  CM.GetPlayerMapPosition = realPos
  -- a search keeps the area headers; a marker filter drops them (the filter line names the place already)
  local someTake
  for _, it in ipairs(P.view.items) do if it.kind == "row" and it.row.section == "take" then someTake = it.row break end end
  st:setFind(someTake.name:sub(1, 6))
  local aHead = false
  for _, it in ipairs(P.view.items) do if it.kind == "group" and it.sub == "area" then aHead = true end end
  ok(aHead, "a search keeps the area headers")
  st:setFind("")
  local mk
  for _, m in ipairs(V.markers("m1411", env)) do if m.mark == "take" and m.count >= 2 then mk = m break end end
  st:filterMarker(mk)
  local aHead2, rowsF = false, 0
  for _, it in ipairs(P.view.items) do
    if it.kind == "group" and it.sub == "area" then aHead2 = true end
    if it.kind == "row" then rowsF = rowsF + 1 end
  end
  ok(mk and not aHead2 and rowsF >= 2, "a marker filter: no area headers, its quests listed (" .. rowsF .. ")")
  st:filterMarker(nil)

  -- 4. a tracked row's strip in its places' colour (Marks.colourOf, MARKS2's), gold without one
  local Mk = NS.Marks
  local realColour = Mk and Mk.colourOf
  local askedZone
  Mk.colourOf = function(id, e, zone) askedZone = zone if id == act[1].id then return { 0.2, 0.6, 1 } end return nil end
  st:scrollList(1, 30)
  local dA, dR = drawnOf(act[1].id), drawnOf(ready[1].id)
  ok(dA and dA.tracked and dA.trackFrom == "marks" and dA.trackColour[1] == 0.2 and dA.trackColour[3] == 1 and askedZone == "m1411",
    "tracked, a colour on this map: the strip takes it (" .. tostring(dA and dA.trackFrom) .. ")")
  local barColour
  for _, p in ipairs(P.rowPool) do if p.row and p.row.id == act[1].id then barColour = rawget(p.trackBar, "color") end end
  ok(barColour and barColour[1] == 0.2 and barColour[2] == 0.6, "the strip's texture is that colour")
  ok(dR and dR.tracked and dR.trackFrom == "gold" and dR.trackColour == NS.Skin.C.gold, "tracked, no colour from the marks: gold")
  Mk.colourOf = function() error("broken") end
  st:scrollList(1, 30)
  ok(drawnOf(act[1].id).trackFrom == "gold", "a colourOf that raises: gold")
  Mk.colourOf = function() return { r = 0.9, g = 0.1, b = 0.3 } end
  st:scrollList(1, 30)
  ok(drawnOf(act[1].id).trackColour[1] == 0.9, "a colour as { r, g, b } fields is read too")
  Mk.colourOf = nil
  st:scrollList(1, 30)
  ok(drawnOf(act[1].id).trackFrom == "gold" and drawnOf(act[2].id).tracked == nil, "no colourOf at all: gold; untracked rows: no strip")
  Mk.colourOf = realColour

  -- 5. the quest under the mouse: lit, nothing built, nothing laid out
  local cb = { listBuild = P.counts.listBuild, listPlace = P.counts.listPlace, boxPaint = P.counts.boxPaint, boxBuild = P.counts.boxBuild,
    hover = P.counts.hover }
  st:setHover(act[2].id)
  ok(P.counts.listBuild == cb.listBuild and P.counts.listPlace == cb.listPlace and P.counts.boxPaint == cb.boxPaint
    and P.counts.boxBuild == cb.boxBuild and P.counts.hover == cb.hover + 1,
    "a paint that hears only hover: no build, no placing (hover paints " .. P.counts.hover - cb.hover .. ")")
  local litP
  for _, p in ipairs(P.rowPool) do if p.row and p.row.id == act[2].id then litP = p end end
  ok(litP and litP.lit == true and #P.view.lit == 1 and P.view.lit[1] == act[2].id, "the row whose quest is state.hover is lit")
  local fill = litP and rawget(litP.fill, "color")
  ok(fill and fill[1] == NS.Skin.C.cardHover[1] and fill[2] == NS.Skin.C.cardHover[2], "lit = the card's hover colour")
  st:setHover(false)
  ok(litP.lit == false and #P.view.lit == 0 and P.counts.listPlace == cb.listPlace, "hover cleared: unlit, still nothing placed")
  -- the mouse on a card sets state.hover; leaving it clears it
  local pr
  for _, p in ipairs(P.rowPool) do if p.row and p.row.id == ready[1].id then pr = p end end
  pr.b.scripts.OnEnter(pr.b)
  ok(st.hover == ready[1].id and pr.lit == true, "the mouse on a row: state.hover is its quest")
  pr.b.scripts.OnLeave(pr.b)
  ok(st.hover == false and pr.lit == false, "the mouse leaves: hover false")
  -- the same through the window (driven): the panel's counts hold too
  local W = NS.Window
  client.slash("look")
  local wp = W.panel()
  local wid
  for _, it in ipairs(W.view.items or {}) do if it.kind == "row" then wid = it.row.id break end end
  local wc = { listBuild = wp.counts.listBuild, listPlace = wp.counts.listPlace, boxPaint = wp.counts.boxPaint, hover = wp.counts.hover }
  W.state:setHover(wid)
  ok(wid and wp.counts.listBuild == wc.listBuild and wp.counts.listPlace == wc.listPlace and wp.counts.boxPaint == wc.boxPaint
    and wp.counts.hover == wc.hover + 1 and wp.view.lit[1] == wid,
    "in the window: setHover lights the row, nothing built or placed")
  W.state:setHover(false)
end

-- ==== LIST3 (wave C, 2026-11-21, notes/view.md 12): one-line rows, the order, Goals, the chain badge, the filter slot ==
-- The list's block (LIST owns it): row sizes (compact / normal / roomy, settings.rowSize through the typed reader,
-- Panel.setRowSize), the second half of a one-line row, the level and XP columns, "You can take" for a level 36
-- character in Undercity, "Low level" folded, the Goals section from NS.Goals, the chain badge's words, and the filter
-- bar's slot with a stand-in of FILTERS' Filters.create (the real one is another builder's).
do
  local NS = boot({ art = true })
  local V, P0 = NS.View, NS.Panel
  local function ok(c, n) return check(c, "LIST3: " .. n) end
  -- the real Filters.lua loads since the wave C merge: taken away here, so the list's head is checked without it
  -- and then with the stand-in below (wavec_mock.lua checks the real bar in the list's head)
  NS.Filters = nil
  local base = P0.env()
  local function envWith(over)
    local e = {}
    for k, v in pairs(base) do e[k] = v end
    for k, v in pairs(over or {}) do e[k] = v end
    return e
  end
  P0.setRowSize("normal")
  -- trivial = 9: a made-up grey range (as view_test's), so Undercity has low-level quests at 36
  local env = envWith({ level = 36, log = {}, logInfo = {}, tracked = {}, trivial = 9, isTrivial = false })
  local host = _G.CreateFrame("Frame", nil, UIParent)
  local st = NS.State.new()
  local P = P0.create(host, { state = st, env = function() return env end })
  P:Layout(384, 3000)
  st:setZone("m1458")
  local function rowItems() local t = {} for _, it in ipairs(P.view.items) do if it.kind == "row" then t[#t + 1] = it end end return t end
  local function drawnOf(id) for _, d in ipairs(P.view.rows or {}) do if d.id == id then return d end end end

  -- 1. one line by default: 26 high + 2, the second half without the level, the level and XP columns
  ok(P0.rowSize() == "normal" and P.view.head.rowSize == "normal", "the default row size is normal")
  local its = rowItems()
  ok(#its > 10 and its[1].h == P0.ROW.normal.h + P0.ROW.normal.gap and its[1].size == "normal", "normal rows: "
    .. P0.ROW.normal.h .. " high and " .. P0.ROW.normal.gap .. " apart (" .. tostring(its[1] and its[1].h) .. ")")
  local steal = drawnOf(1164)
  ok(steal and steal.size == "normal" and steal.half and not steal.half:find("Level", 1, true) and steal.half ~= ""
    and steal.line:find("^Level 36"), "a quest to take: the giver as the second half, no level in it (" .. tostring(steal and steal.half) .. ")")
  ok(steal and steal.lv == "36" and steal.xp == "2,800 xp", "the level and XP at the right (" .. tostring(steal and steal.lv) .. ", "
    .. tostring(steal and steal.xp) .. ")")
  local pSteal
  for _, p in ipairs(P.rowPool) do if p.row and p.row.id == 1164 then pSteal = p end end
  ok(pSteal and pSteal.line.text == steal.half and pSteal.name.text == steal.name and pSteal.xpFs.text == "2,800 xp",
    "the one line draws the name, the second half and the XP")
  ok(pSteal and pSteal.line.point and pSteal.line.point[1] == "RIGHT" and pSteal.name.point and pSteal.name.point[1] == "LEFT"
    and pSteal.name.point[2] == pSteal.b, "anchored: the name from the row's left, the second half to the right side")

  -- review L14: a placement again (a wheel notch) measures nothing new: the measures are cached per font, width, text
  local mc = P0.measures
  P:Paint(NS.State.scopes("listPlace"))
  st:scrollList(-1, 30)          -- the rows a notch brings into view are measured once
  st:scrollList(1, 30)
  local miss0, hit0 = mc.misses, mc.hits
  st:scrollList(-1, 30)
  st:scrollList(1, 30)
  ok(mc.misses == miss0 and mc.hits > hit0, "L14: placing the rows again measures nothing new (" .. (mc.hits - hit0) .. " from the cache)")
  local wBefore = mc.w
  P0.setRowSize("compact")
  ok(P0.measures.w ~= wBefore, "L14: a new row size clears the cache")
  P0.setRowSize("normal")

  -- 2. U7: for a level 36 character, "You can take" opens near 36; 5+ above after; Low level folded
  local seq, inTake = {}, false
  for _, it in ipairs(P.view.items) do
    if it.kind == "head" then inTake = it.key == "take" end
    if inTake then seq[#seq + 1] = it end
  end
  local firstRow, firstHigh, lastFor, lowGroup
  for i, it in ipairs(seq) do
    if it.kind == "row" then
      local b = V.band(it.row)
      if not firstRow then firstRow = it.row end
      if b == 0 then lastFor = i elseif b == 1 and not firstHigh then firstHigh = i end
    elseif it.kind == "group" and it.foldKey then lowGroup = it end
  end
  ok(firstRow and V.band(firstRow) == 0 and math.abs(firstRow.level - 36) <= 2, "the list's first quest to take is near level 36 ("
    .. tostring(firstRow and firstRow.name) .. ", " .. tostring(firstRow and firstRow.level) .. ")")
  ok(firstHigh and lastFor and lastFor < firstHigh, "every quest for you before the first one 5+ above")
  local highHead
  for _, it in ipairs(seq) do if it.kind == "group" and it.name == V.HIGH_AREA_NAME then highHead = it end end
  ok(highHead and highHead.sub == "area" and not highHead.folded, "\"Well above your level\" is a header of its own, open")
  ok(lowGroup and lowGroup.name == "Low level" and lowGroup.folded == true and lowGroup.foldKey == P0.LOW_FOLD
    and seq[#seq].kind == "group", "\"Low level\" last and folded: its rows are not listed")
  local lowDrawn
  for _, g in ipairs(P.view.subs or {}) do if g.foldKey then lowDrawn = g end end
  local lowP
  for _, gp in ipairs(P.groupPool) do if gp.foldKey then lowP = gp end end
  ok(lowP and lowP.fold.text == "+", "its header has a fold sign")
  if lowP then lowP.b.scripts.OnClick(lowP.b) end
  local after, n2 = false, 0
  for _, it in ipairs(P.view.items) do
    if it.kind == "group" and it.foldKey then after = true
    elseif after and it.kind == "row" then n2 = n2 + 1
    elseif after and it.kind ~= "row" then after = false end
  end
  ok(n2 > 5 and st.folded[P0.LOW_FOLD] == true, "a click unfolds Low level (" .. n2 .. " rows)")
  st:toggleFold(P0.LOW_FOLD)

  -- 3. the sizes: compact tighter, roomy the two-line card; a bad saved value is dropped by the typed reader
  local builds = P.counts.listBuild
  local okC = P0.setRowSize("compact")
  its = rowItems()
  ok(okC and P.counts.listBuild > builds and its[1].h == P0.ROW.compact.h + P0.ROW.compact.gap and drawnOf(1164).size == "compact",
    "Panel.setRowSize(\"compact\"): every panel builds its list again, " .. P0.ROW.compact.h .. " high")
  P0.setRowSize("roomy")
  its = rowItems()
  local sr = drawnOf(1164)
  ok(its[1].h == P0.ROW.roomy.h + P0.ROW.roomy.gap and sr.size == "roomy" and sr.half == nil and sr.line:find("^Level 36"),
    "roomy: the two-line card, line two with its level (" .. tostring(sr.line) .. ")")
  local okBad, why = P0.setRowSize("huge")
  ok(okBad == false and type(why) == "string" and P0.rowSize() == "roomy", "an unknown size is refused (" .. tostring(why) .. ")")
  local s = NS.settings()
  s.rowSize = "huge"
  ok(P0.rowSize() == "normal" and s.rowSize == nil, "a bad saved value: normal, and dropped from the settings")
  s.rowSize = "compact"
  ok(P0.rowSize() == "compact", "read from settings.rowSize")
  P0.setRowSize("normal")

  -- 4. the chain badge says itself: the sign drawn, "step 1 of 2" in the row's tooltip
  local chained
  for _, it in ipairs(rowItems()) do if it.row.chain and it.row.chain.index and it.row.chain.count then chained = it.row break end end
  local dc = chained and drawnOf(chained.id)
  ok(dc and dc.chain == chained.chain.text and dc.chainWords:find("step " .. chained.chain.index .. " of " .. chained.chain.count, 1, true),
    "the badge's words: " .. tostring(dc and dc.chainWords))
  local pc
  for _, p in ipairs(P.rowPool) do if p.row == chained then pc = p end end
  ok(pc and pc.chainSign.shown == true and #pc.chainSignParts == 8, "the chain sign beside \"" .. tostring(chained and chained.chain.text) .. "\"")
  local tipT = {}
  for _, l in ipairs(P0.questTip(chained, env)) do tipT[#tipT + 1] = l.text end
  ok(table.concat(tipT, "|"):find("step " .. chained.chain.index .. " of " .. chained.chain.count, 1, true), "the row's tooltip says the step")
  ok(table.concat(tipT, "|"):find("XP at your level", 1, true) or chained.xp == nil, "the row's tooltip gives the XP")
  ok(P0.chainWords({ index = 1, count = 2, name = "The Plot", text = "1/2" }) == "Chain The Plot: step 1 of 2", "Panel.chainWords")

  -- 5. Goals: a section at the top when the character has goals; a goal of another zone names it and opens there
  ok(headsOf(P.view.items)[1] ~= "goals", "no goals: no Goals section")
  local G = NS.Goals
  local inZone = firstRow.id
  local okA = G.add(870)
  local okB = G.add(inZone)
  st:emit(NS.State.scopes("list"))
  local heads = headsOf(P.view.items)
  ok(okA and okB and heads[1] == "goals" and P.view.items[1].n == 2, "two goals: the Goals section first (" .. tostring(heads[1]) .. ")")
  local g870, gIn
  for _, it in ipairs(P.view.items) do
    if it.kind == "row" and it.goal then if it.row.id == 870 then g870 = it.row elseif it.row.id == inZone then gIn = it.row end end
  end
  ok(g870 and g870.elsewhere and g870.zone ~= "m1458" and P0.lineOf(g870):find("in " .. P0.zoneName(g870.zone, env), 1, true),
    "a goal in another zone names it (" .. tostring(g870 and P0.lineOf(g870)) .. ")")
  ok(gIn and not gIn.elsewhere and P0.lineOf(gIn):find("You can take it now", 1, true), "a goal here you can take: says so ("
    .. tostring(gIn and P0.lineOf(gIn)) .. ")")
  local dg = drawnOf(870)
  ok(dg and dg.goal and dg.half and not dg.half:find("Level", 1, true), "drawn as a one-line row with what is in the way")
  P0.rowClick(st, g870, env, false)
  ok(st.sel == 870 and st.open == true and st.zone == g870.zone, "a click on a goal of another zone opens the quest there")
  st:back()
  st:setZone("m1458")
  st:toggleFold("goals")
  ok(P.view.items[1].key == "goals" and P.view.items[1].folded and P.view.items[2].kind == "head", "the Goals section folds")
  st:toggleFold("goals")
  st:setFind("xyz")
  ok(headsOf(P.view.items)[1] ~= "goals", "a search hides the Goals section")
  st:setFind("")
  G.remove(870); G.remove(inZone)
  st:emit(NS.State.scopes("list"))
  ok(headsOf(P.view.items)[1] ~= "goals", "goals removed: the section goes")
  local s0 = P0.goalLine({ finished = true }, { mark = {} }, env, "m1458")
  local s1 = P0.goalLine({ id = 5, total = 3, done = 1, next = { id = 4, name = "First Step", any = 3 } }, { mark = {} }, env, "m1458")
  local s2 = P0.goalLine({ reachable = false, why = "Locked out: X" }, { mark = {} }, env, "m1458")
  ok(s0 == "Done" and s1 == "Step 2 of 3: First Step (or 2 more)" and s2 == "Locked out: X", "Panel.goalLine: done, the next step, "
    .. "the way blocked (" .. s1 .. ")")
  -- review L9: a goal not in this side's data is a row that says so; one raising goal is its own row, the section stays;
  -- an empty goal line leaves no trailing separator
  local realG, realLine = NS.Goals, P0.goalLine
  NS.Goals = { list = function() return { 870, 99999999, inZone } end, summary = function(id) return { id = id, total = 1, done = 0 } end }
  P0.goalLine = function(s9, r9, ...)
    if r9.id == inZone then error("broken goal") end
    if r9.id == 870 then return "" end
    return realLine(s9, r9, ...)
  end
  local gr = P0.goalRows(st, env)
  P0.goalLine, NS.Goals = realLine, realG
  local byG = {}
  for _, r9 in ipairs(gr) do byG[r9.id] = r9 end
  ok(#gr == 3 and byG[99999999] and byG[99999999].missing and byG[99999999].line:find("Not in Candle's data", 1, true),
    "L9: a goal the side's data lacks is listed and says why (" .. tostring(byG[99999999] and byG[99999999].line) .. ")")
  ok(byG[inZone] and byG[inZone].line:find("could not read this goal", 1, true) and byG[870],
    "L9: one raising goal is its own row; the others stay (" .. tostring(byG[inZone] and byG[inZone].line) .. ")")
  ok(byG[870] and byG[870].line == byG[870].lv, "L9: an empty goal line: \"" .. tostring(byG[870] and byG[870].line) .. "\", no separator")

  -- 6. the filter slot: a stand-in of FILTERS' bar; the list keeps what its spec keeps (judged by Query)
  ok(P.filters == nil and P.view.head.bar == nil and P.headH == 74, "without NS.Filters: the head as before (" .. tostring(P.headH) .. ")")
  local made = {}
  NS.Filters = { create = function(parent, opts)
    local bar = { frame = _G.CreateFrame("Frame", nil, parent), opts = opts, cur = {} }
    made[#made + 1] = bar
    bar.Layout = function(w) bar.w = w return 26 end
    bar.spec = function() return bar.cur end
    bar.set = function(sp) bar.cur = sp end
    bar.summary = function() return "stand-in" end
    return bar
  end }
  local st2 = NS.State.new()
  local P2 = P0.create(host, { state = st2, env = function() return env end })
  P2:Layout(384, 3000)
  st2:setZone("m1458")
  local bar = made[1]
  ok(bar and P2.filters == bar and table.concat(bar.opts.keys, ",") == "labels,state,level,chain", "Filters.create with the keys kind, "
    .. "state, level range, only chains (" .. table.concat(bar and bar.opts.keys or {}, ",") .. ")")
  ok(P2.view.head.bar == 26 and P2.headH == 68 + 26 + 6 and bar.w and bar.w > 300, "the bar under the chip's line, its height "
    .. "from its Layout (head " .. tostring(P2.headH) .. ")")
  local all0 = 0
  for _, it in ipairs(P2.view.items) do if it.kind == "row" then all0 = all0 + 1 end end
  bar.opts.onChange({ filters = { level = { min = 30, max = 37 } } })
  local kept, wrong = 0, 0
  for _, it in ipairs(P2.view.items) do
    if it.kind == "row" then
      kept = kept + 1
      local l = it.row.level
      if not (type(l) == "number" and l >= 30 and l <= 37) then wrong = wrong + 1 end
    end
  end
  ok(kept > 0 and kept < all0 and wrong == 0, "a level range of 30 to 37: only those rows (" .. kept .. " of " .. all0 .. ")")
  ok(P2.view.head.spec == "Level 30 to 37", "the head knows the filter's words (" .. tostring(P2.view.head.spec) .. ")")
  bar.opts.onChange({ filters = { chain = true } })
  local noChain = 0
  kept = 0
  for _, it in ipairs(P2.view.items) do
    if it.kind == "row" then kept = kept + 1 if not NS.Chains.of(it.row.id, "H") then noChain = noChain + 1 end end
  end
  ok(kept > 0 and noChain == 0, "only chains: every row is in a chain (" .. kept .. ")")
  bar.opts.onChange({ filters = { level = { min = 61, max = 62 } } })
  local note
  for _, it in ipairs(P2.view.items) do if it.kind == "note" then note = it.text end end
  ok(note and note:find("matches the filter", 1, true) and note:find("Level 61 to 62", 1, true), "nothing kept: says so (" .. tostring(note) .. ")")
  bar.opts.onChange({ filters = {} })
  local back = 0
  for _, it in ipairs(P2.view.items) do if it.kind == "row" then back = back + 1 end end
  ok(back == all0, "no filter set: every row again")
  -- the same through Panel.judge: Query decides, over the ids given only
  local set = P0.judge({ filters = { level = { min = 36, max = 36 } } }, { 1164, 1109 }, env)
  ok(set and set[1164] and not set[1109], "Panel.judge: Query over the ids given (36 kept, 33 not)")
  -- review L12: Panel.judge hands Query its ids (Query.start's opts.ids); the queue is those ids, nothing replaced
  local seenOpts
  local realStart = NS.Query.start
  NS.Query.start = function(sp, e, o) seenOpts = o return realStart(sp, e, o) end
  local jset = P0.judge({ filters = { level = { min = 1, max = 60 } } }, { 1164, 1109 }, env)
  NS.Query.start = realStart
  ok(type(seenOpts) == "table" and type(seenOpts.ids) == "table" and table.concat(seenOpts.ids, ",") == "1164,1109",
    "L12: Panel.judge passes its ids to Query.start (opts.ids)")
  ok(jset and jset[1164] and jset[1109], "L12: and judges just those (both kept by Level 1 to 60)")
  local jq = NS.Query.start({ filters = { level = { min = 1, max = 60 } } }, env, { keep = true, ids = { 1164, 1109 } })
  ok(table.concat(jq.queue, ",") == "1164,1109" and jq.pos == 1, "L12: the job's queue is the ids given")
  while not jq:step(math.huge) do end
  local doneN, ofN = jq:progress()
  ok(doneN == 2 and ofN == 2 and jq.stats.judged == 2,
    "L12: Query judged the two ids only (" .. tostring(jq.stats.judged) .. " of " .. tostring(ofN) .. ")")
  -- review L1: a quest IN THE LOG is never hidden by the filter bar (level 36 character holding 1109, level 33)
  local envL = envWith({ level = 36, log = { [1109] = "active" }, logInfo = {}, tracked = {}, trivial = 9, isTrivial = false })
  local stL = NS.State.new()
  local PL = P0.create(host, { state = stL, env = function() return envL end })
  PL:Layout(384, 3000)
  stL:setZone("m1458")
  local function logRows(p)
    local n, inLog, cur = 0, false, nil
    for _, it in ipairs(p.view.items) do
      if it.kind == "head" then cur = it.key end
      if it.kind == "row" and (cur == "log" or cur == "elsewhere") then n = n + 1 if it.row.id == 1109 then inLog = true end end
    end
    return n, inLog
  end
  local nBefore, had = logRows(PL)
  local barL = made[#made]
  barL.opts.onChange({ filters = { level = { min = 36, max = 36 } } })
  local nAfter, has = logRows(PL)
  ok(had and has and nAfter == nBefore, "L1: a filter of Level 36 to 36 keeps quest 1109 (level 33) in \"In your log\" ("
    .. nBefore .. " -> " .. nAfter .. ")")
  ok(PL.view.head.specNote and PL.view.head.specNote:find("log is always shown", 1, true), "L1: the head says the log is always shown ("
    .. tostring(PL.view.head.specNote) .. ")")
  -- the judge keeps an id the side's data lacks and an id whose judging raises
  local setU = P0.judge({ filters = { level = { min = 36, max = 36 } } }, { 1164, 999999 }, env)
  ok(setU and setU[999999] == true, "L1: an id the data lacks is kept by the judge")
  local Rs = NS.Rules.state
  NS.Rules.state = function(q, e) if q and q.id == 1164 then error("judging broke") end return Rs(q, e) end
  local setE = P0.judge({ filters = { state = { "open" } } }, { 1164 }, env)
  NS.Rules.state = Rs
  ok(setE and setE[1164] == true, "L1: an id whose judging raises is kept")
  -- review L2: two lists with the same NUMBER of ids do not share an answer; a failed judge is not cached and says so
  P0.setSpec(stL, { filters = { level = { min = 36, max = 36 } } })
  local Pj = P0.judge
  local calls = 0
  P0.judge = function(...) calls = calls + 1 return Pj(...) end
  local secA = { { key = "take", rows = { { id = 1164 } } } }
  local secB = { { key = "take", rows = { { id = 1109 } } } }
  local kA = P0.keptOf(stL, envL, secA)
  local kB = P0.keptOf(stL, envL, secB)
  ok(kA and kA[1164] and kB and not kB[1164] and not kB[1109] and calls == 2, "L2: the cache is keyed by the ids, not their count")
  P0.keptOf(stL, envL, secB)
  ok(calls == 2, "L2: the same ids again: the cached answer")
  P0.judge = function() calls = calls + 1 return nil, "broken judge" end
  local secC = { { key = "take", rows = { { id = 1165 } } } }
  local kC, whyC = P0.keptOf(stL, envL, secC)
  local kC2 = P0.keptOf(stL, envL, secC)
  ok(kC == nil and kC2 == nil and calls == 4 and tostring(whyC):find("broken judge", 1, true), "L2: a failed judge is not cached")
  stL:emit(NS.State.scopes("list"))
  ok(PL.view.head.specNote and PL.view.head.specNote:find("could not be applied", 1, true), "L2: the head says the filter could not "
    .. "be applied (" .. tostring(PL.view.head.specNote) .. ")")
  P0.judge = Pj
  barL.opts.onChange({ filters = {} })
  ok(PL.view.head.specNote == nil, "no filter: no note in the head")
  -- a bar that fails to build: the head as before, said in filterErr
  NS.Filters = { create = function() error("broken bar") end }
  local P3 = P0.create(host, { state = NS.State.new(), env = function() return env end })
  ok(P3.filters == nil and tostring(P3.filterErr):find("broken bar", 1, true), "a bar that raises: left out")
  NS.Filters = nil
  st:setZone("m1411")
end

-- ==== MAPS (2026-11-19, notes/worldmarks.md 9): quest places on Candle's own map, the Marks menu ====================
-- (the panel / list checks above are another work item's; this block is the map's)
do
  local NS = boot({ art = true })
  local W = NS.Window
  -- a held quest of Durotar whose objective (Mottled Boars) has spots on the map; the log is read again
  table.insert(client.state.log, 2, { id = 788, title = "Cutting Teeth", level = 2 })
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  -- the owner's rule: a held quest's places show when it is tracked; the stand-in tracks nothing, so 788 is tracked
  -- through the real path (Candle's own set on this client)
  local okT = NS.Game.track(788, true)
  check(okT == true and W.env().tracked[788] == true, "maps: Game.track(788) from the fixture")
  W.toggle(true)
  local v = W.view
  local held = 0
  for id in pairs(W.env().log or {}) do held = held + 1 end
  check(type(v.places) == "table" and type(v.model) == "table", "maps: the window keeps the spots it drew and the model")
  check(#v.markers == #v.model.givers and #v.places == #v.model.spots, "maps: it draws the model, nothing else ("
    .. #v.markers .. " marks, " .. #v.places .. " spots)")
  check(held > 0 and #v.places > 0, "maps: the tracked quest's spots on Candle's own map (" .. #v.places .. ")")
  local p = v.places[1]
  check(p and p.frame.parent == W.built().marks and p.size == W.SPOT_PX, "maps: a spot is a frame of the marker canvas, a badge of Window.SPOT_PX units with its rim")
  -- tracked, nothing: only what can be taken (and a ready "?")
  NS.Game.track(788, false)
  client.tick(1)
  check(#W.view.places == 0, "maps: nothing tracked (stop tracking 788): no spot, repainted by the tracked change")
  local progress = false
  for _, d in ipairs(W.view.markers) do if d.mark == "progress" then progress = true end end
  check(not progress, "maps: nothing tracked: no in-progress turn-in mark")
  NS.Game.track(788, true)
  client.tick(1)
  check(#W.view.places > 0, "maps: tracked again: its spots again")
  -- the Marks button and its menu (the game's map's layers)
  local b = W.built().marksB
  check(b and b.parent == W.built().crumb, "maps: a Marks button on the line over the map")
  b.scripts.OnClick(b, "LeftButton")
  local menu = W.built().marksMenu
  -- with the optional map data installed the menu also has the detailed map's two switches (P2-031)
  local extra = NS.WorldMap.hasTerrain() and 2 or 0
  -- ... and, with the boss places installed, the switch for the boss marks (P2-051)
  local bossRow = NS.WorldMap.hasBossMarks() and 1 or 0
  -- ... and the people and places switches: the master row and one row a layer (S24, M1-075)
  local peopleRows = (type(NS.People) == "table" and type(NS.People.LAYERS) == "table") and (1 + #NS.People.LAYERS) or 0
  check(menu and menu.frame.shown == true and #menu.items == #NS.Marks.LAYERS + 2 + extra + bossRow + peopleRows,
    "maps: a click opens the menu: the six layers, Neighbouring zones, the game's map switch" .. (extra > 0 and ", Detailed terrain and Caves" or "")
    .. (bossRow > 0 and ", Dungeon bosses" or ""))
  local spots
  for _, r in ipairs(menu.rows) do if r.item.key == "spots" then spots = r end end
  spots.b.scripts.OnClick(spots.b)
  check(KoboldsCandleDB.settings.worldMap.spots == false and #W.view.places == 0, "maps: Spots off from the menu: saved, no spot drawn")
  spots.b.scripts.OnClick(spots.b)
  check(#W.view.places > 0, "maps: Spots on again")
  b.scripts.OnClick(b, "LeftButton")
  check(menu.frame.shown == false, "maps: a second click closes the menu")
  W.marksMenu(true)
  W.toggle(false)
  W.toggle(true)
  check(menu.frame.shown == false, "maps: the menu does not come back with the window")
  -- the marks are the marks scope: switching a layer never lays the map out
  local c0 = W.counts()
  NS.WorldMap.set("take", false)
  NS.WorldMap.set("take", true)
  local c1 = W.counts()
  check(c1.map == c0.map and c1.marks >= c0.marks + 2, "maps: a layer switched repaints the marks, not the map")
  W.toggle(false)
  -- the model is logic only
  local h = assert(io.open(dir .. "/Marks.lua", "r"))
  local src = h:read("*a")
  h:close()
  check(not src:find("CreateFrame", 1, true) and not src:find("_G", 1, true) and not src:find("C_[A-Z]") and not src:find("goto ", 1, true),
    "maps: Marks.lua makes no game call")
end

-- ==== MERGE (wave A, 2026-11-19, notes/wave-a-merge.md): the items working together ==================================
-- Track through Candle's button, a shift-click and the game's own tracker: both maps' marks follow (never the map's
-- layout), the row's gold strip and the foot's label follow. An explicit open of a quest survives showing the window
-- (review WN2), and Window.openHere is the keys' way in.
do
  -- the game's watch events (wiki names, not seen on Forever) are known to this client
  local NS = boot({ art = true, events = { "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE" } })
  local W, WM = NS.Window, NS.WorldMap
  local function ok(c, n) return check(c, "MERGE: " .. n) end
  table.insert(client.state.log, 2, { id = 788, title = "Cutting Teeth", level = 2 })
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  W.toggle(true)
  local st = W.state
  ok(st.zone == "m1411" and W.env().trackSrc == "own" and next(W.env().tracked) == nil,
    "Durotar, the log known, nothing tracked (Candle's own set: the stand-in has no tracking call)")
  ok(#W.view.places == 0, "nothing tracked: no spot on Candle's map")
  local function cardOf(id)
    for _, p in ipairs(W.panel().rowPool or {}) do if p.row and p.row.id == id then return p end end
  end
  local c0, q0 = W.counts(), WM.questEvents

  -- 1. Candle's Track button at the foot of the quest box
  W.open(788)
  local bar = W.panel().foot
  ok(type(bar) == "table" and bar.view.shown == true and bar.view.buttons.track.label == "Track",
    "the real foot (QuestSheet.actions) under the held quest: Track")
  ok(#W.view.places > 0, "the open quest shows its places while open, untracked")
  bar.btn.track:Click()
  ok(W.env().tracked[788] == true and bar.view.buttons.track.label == "Stop tracking", "Track pressed: tracked, the label is Stop tracking")
  client.tick(1)
  W.back()
  ok(#W.view.places > 0, "back to the list: the tracked quest's places stay")
  local card = cardOf(788)
  ok(card and card.trackBar.shown == true, "its row has the gold strip")
  ok(WM.questEvents > q0, "the game's map was told (WorldMap.questEvent: " .. q0 .. " -> " .. WM.questEvents .. ")")

  -- 2. shift-click on the row: Panel passes `not tracked` to NS.Game.track
  local shift = true
  _G.IsShiftKeyDown = function() return shift end
  local q1 = WM.questEvents
  card.b:Click()
  client.tick(1)
  ok(W.env().tracked[788] == nil and st.open == false, "shift-click on the tracked row: stop tracking, the quest not opened")
  ok(#W.view.places == 0 and cardOf(788).trackBar.shown == false, "its places and its strip go")
  ok(WM.questEvents > q1, "the game's map was told again")
  cardOf(788).b:Click()
  client.tick(1)
  ok(W.env().tracked[788] == true and #W.view.places > 0 and cardOf(788).trackBar.shown == true,
    "shift-click again: tracked, its places and its strip back")
  shift = false
  W.open(788)
  ok(W.panel().foot.view.buttons.track.label == "Stop tracking", "the foot's label follows a shift-click")
  W.back()

  -- 3. the game's own tracker (stand-in watch calls, the wiki's names): a change there reaches both maps
  local watch = {}
  C_QuestLog.GetQuestWatchType = function(id) return watch[id] and 0 or nil end
  local q2 = WM.questEvents
  client.fire("QUEST_WATCH_LIST_CHANGED")
  client.tick(1)
  ok(W.env().trackSrc == "game" and W.env().tracked[788] == nil and #W.view.places == 0 and cardOf(788).trackBar.shown == false,
    "a client that reads tracking: the game's set (788 not in it): no spot, no strip")
  watch[788] = true
  client.fire("QUEST_WATCH_LIST_CHANGED")
  client.tick(1)
  ok(W.env().tracked[788] == true and #W.view.places > 0 and cardOf(788).trackBar.shown == true,
    "tracked in the game's own tracker: its places and strip on Candle's window, no click of ours")
  ok(WM.questEvents >= q2 + 2, "each watch event told the game's map (" .. q2 .. " -> " .. WM.questEvents .. ")")
  local c1 = W.counts()
  ok(c1.map == c0.map and c1.marks > c0.marks, "every tracked change repainted the marks, never laid the map out (map "
    .. c0.map .. " -> " .. c1.map .. ", marks " .. c0.marks .. " -> " .. c1.marks .. ")")
  C_QuestLog.GetQuestWatchType = nil
  _G.IsShiftKeyDown = nil

  -- 4. WN2: an explicit open survives showing the window (the follow would have moved the view off it)
  W.toggle(false)
  client.state.map = 1413
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  W.toggle(true)
  ok(st.zone == "m1413", "the control: shown again after a zone change, the window follows to the Barrens")
  W.toggle(false)
  client.state.map = 1411
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  client.slash("look quest 870")
  ok(W.frame():IsShown() == true and st.open == true and st.sel == 870,
    "/candle look quest 870 with the window closed: the quest is open (" .. tostring(st.zone) .. ", " .. tostring(st.sel) .. ")")
  -- 5. the keys' way in: at the character's zone; the quest key shows the list, the map key leaves the page
  W.toggle(false)
  ok(W.openHere(true) == true and st.zone == "m1411" and st.open == false, "Window.openHere(true): Durotar, the list")
  W.open(788)
  W.toggle(false)
  ok(W.openHere(false) == true and st.zone == "m1411" and st.open == false and st.sel == false,
    "Window.openHere(false): fresh too: the list, no page (owner, 2026-11-19: both keys open the same way)")
  W.toggle(false)
end

-- ==== FIXWINDOW (2026-11-19): the window review (WN), LIST / KEYS (LK) and MAPS / TIPS (MT) findings on the window ====
local function escapeKey()        -- what the game's Escape does with UISpecialFrames
  for _, n in ipairs(_G.UISpecialFrames) do
    local fr = _G[n]
    if type(fr) == "table" and fr:IsShown() == true then fr:Hide() end
  end
end

-- WN1 the zone picker's lines; WN5 a pick brings the map back; MT7 the Marks menu as a popup; Win.onShown
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "FIX: " .. n) end
  local heard = {}
  W.onShown(function(on) heard[#heard + 1] = on end)
  pcall(client.slash, "look")
  ok(heard[1] == true and #heard == 1, "onShown: told true once the window is shown")
  local b = W.built()
  local Z = W.SIZE
  -- WN1
  b.zoneB.scripts.OnClick(b.zoneB)
  local lines = W.view.pickLines or {}
  ok(#lines >= 10, "WN1: the picker draws its lines (" .. #lines .. ")")
  local laid, inside, steps = true, true, true
  for i, l in ipairs(lines) do
    local r = b.pickPool[i]
    local pt = r and r.fs.point
    if not (pt and pt[1] == "TOPRIGHT" and pt[2] == b.picker and pt[5] == -l.top and r.fs.height == Z.pickLine - 4) then laid = false end
    if l.top < 0 or l.top + l.h > Z.pickH then inside = false end
    if i > 1 and l.top - lines[i - 1].top ~= Z.pickLine then steps = false end
  end
  ok(laid, "WN1: each line laid out by its own top, both edges at the same height, a height of its own")
  ok(inside and steps, "WN1: one line under the other, " .. Z.pickLine .. " apart, all inside the picker")
  local st = W.state
  st:scrollPicker(-1)
  lines = W.view.pickLines or {}
  ok(lines[1] and lines[1].top >= 0 and W.state.pickOff > 0, "WN1: scrolled, the first line still starts inside")
  st:scrollPicker(1)
  -- a click on Durotar's line after going up to the continent: the map is Durotar's again (WN5)
  local m = b.map
  b.contB.scripts.OnClick(b.contB)
  local okC, cur = pcall(m.Current, m)
  ok(okC and cur ~= 1411, "WN5: the breadcrumb's continent shows the continent (" .. tostring(cur) .. ")")
  local hit
  for i, l in ipairs(W.view.pickLines or {}) do if l.key == "m1411" then hit = b.pickPool[i] end end
  ok(hit ~= nil, "WN5: Durotar's line in the picker")
  if hit then hit.b.scripts.OnClick(hit.b) end
  okC, cur = pcall(m.Current, m)
  ok(cur == 1411 and W.state.zone == "m1411" and W.state.picker == false, "WN5: picking the zone shown brings its map back (" .. tostring(cur) .. ")")
  b.contB.scripts.OnClick(b.contB)
  W.setZone("m1411")
  okC, cur = pcall(m.Current, m)
  ok(cur == 1411, "WN5: so does Window.setZone of the zone shown")
  -- MT7: the Marks menu
  local chipOn = function() return NS.Skin.state[b.marksB] and NS.Skin.state[b.marksB].on == true end
  b.marksB.scripts.OnClick(b.marksB, "LeftButton")
  local menu = b.marksMenu
  ok(menu and menu.frame.shown == true and chipOn() and b.catcher:IsShown() == true, "MT7: the menu open, its chip on, the catcher under it")
  b.catcher.scripts.OnClick(b.catcher)
  ok(menu.frame.shown == false and not chipOn() and b.catcher:IsShown() ~= true and b.frame:IsShown() == true,
    "MT7: a click outside closes the menu, the chip off, the window open")
  W.marksMenu(true)
  escapeKey()
  client.tick(0.1)
  ok(menu.frame.shown == false and not chipOn() and b.frame:IsShown() == true and b.escape:IsShown() == true,
    "MT7: Escape closes the menu first; the window stays")
  b.zoneB.scripts.OnClick(b.zoneB)
  W.marksMenu(true)
  ok(W.state.picker == false and menu.frame.shown == true, "MT7: one popup at a time (the menu closes the picker)")
  b.zoneB.scripts.OnClick(b.zoneB)
  ok(W.state.picker == true and menu.frame.shown == false and not chipOn(), "MT7: and the picker the menu")
  st:closePicker()
  W.marksMenu(true)
  W.toggle(false)
  ok(not chipOn() and menu.frame.shown == false and b.catcher:IsShown() ~= true, "MT7: closed with the menu open: the chip is not left on")
  ok(heard[#heard] == false and #heard == 2, "onShown: told false on a toggle")
  pcall(client.slash, "look")
  ok(heard[#heard] == true and #heard == 3, "onShown: true again")
  b.close.scripts.OnClick(b.close)
  ok(heard[#heard] == false and #heard == 4 and b.frame:IsShown() ~= true, "onShown: false on Close")
  pcall(client.slash, "look")
  escapeKey()
  ok(heard[#heard] == false and #heard == 6, "onShown: false on Escape")
  pcall(client.slash, "look")
  b.frame.scripts.OnHide(b.frame)          -- the interface hidden (Alt+Z): the window stays "shown"
  b.frame.scripts.OnShow(b.frame)
  ok(#heard == 7, "onShown: the interface hidden and shown tells nothing (" .. #heard .. ")")
  W.toggle(false)
  W.openHere(false)
  ok(heard[#heard] == true and #heard == 9, "onShown: Window.openHere tells true")
  W.toggle(false)
end

-- WN2 (the reviewer's scenario), WN7, WN8, WN13 g, LK4, WN12 c / d, WN11
do
  local NS = boot({ art = true, events = { "BAG_UPDATE_DELAYED" }, bare = true })   -- WN10 uses the panel's own search
  local W = NS.Window
  local st = W.state
  local function ok(c, n) return check(c, "FIX: " .. n) end
  local q784 = NS.DB.quest(784, "H")
  ok(q784 and q784.home == "m1411", "quest 784 is Durotar's")
  -- WN2: closed, last on Durotar, no pick since the last zone change, the character in the Barrens
  pcall(client.slash, "look")
  ok(st.zone == "m1411", "opens on Durotar")
  W.toggle(false)
  client.state.map, client.state.pos = 1413, { 0.5, 0.5 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  client.slash("look quest 784")
  ok(W.frame():IsShown() == true and st.zone == "m1411" and st.open == true and st.sel == 784,
    "WN2: /candle look quest 784 (a quest of the zone last shown) with the character elsewhere opens 784 ("
    .. tostring(st.zone) .. ", " .. tostring(st.sel) .. ", open " .. tostring(st.open) .. ")")
  -- WN7: crossing a zone border while reading it keeps the box
  client.state.map, client.state.pos = 1411, { 0.45, 0.12 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  W.setZone("m1411")
  W.open(784)
  client.state.map, client.state.pos = 1413, { 0.5, 0.5 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(st.zone == "m1411" and st.open == true and st.sel == 784, "WN7: a zone change does not close the quest box (" .. tostring(st.zone) .. ")")
  W.back()
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(st.zone == "m1413", "WN7: with the box closed, the next zone change follows (" .. tostring(st.zone) .. ")")
  client.state.map, client.state.pos = 1411, { 0.45, 0.12 }
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  W.setZone("m1411")
  -- WN8: a zone picked while a search waits for the next key
  local box = W.built().search
  box.text = "boar"
  box.scripts.OnTextChanged(box, true)
  client.tick(0.05)
  W.setZone("m1413")
  ok(box.text == "" and st.find == "", "WN8: right after the pick, the box is empty (" .. tostring(box.text) .. ")")
  client.tick(0.3)
  ok(st.find == "" and st.zone == "m1413", "WN8: and the waiting search never runs in the new zone (" .. tostring(st.find) .. ")")
  W.setZone("m1411")
  -- WN13 g: /candle look find on an open window: one paint, no map layout
  local p0, c0 = W.paints, W.counts()
  client.slash("look find Vanquish")
  local c1 = W.counts()
  ok(W.paints == p0 + 1 and c1.map == c0.map and st.find == "Vanquish", "WN13 g: look find on an open window paints once ("
    .. (W.paints - p0) .. ")")
  -- WN10: a search with a marker filter that keeps none of the zone's matches looks in other zones, as a search with
  -- no match here does (the list's own rows are counted, not View's)
  local mine = {}
  for _, it in ipairs(W.view.items) do if it.kind == "row" then mine[it.row.id] = true end end
  local other
  for _, mk in ipairs(W.view.markers or {}) do
    local hits = false
    for _, i in ipairs(mk.ids or {}) do if mine[i] then hits = true end end
    if not hits and not other then other = mk end
  end
  ok(next(mine) ~= nil and other ~= nil, "WN10: a marker none of whose quests the search found")
  if other then
    st:filterMarker(other)
    st.open = false
    W.paint()
    local said
    for _, it in ipairs(W.view.items) do
      if it.kind == "note" then said = it.text end
      if it.kind == "head" and it.key == "find" then said = "Elsewhere" end
    end
    ok(said and not said:find("Nothing here for you now", 1, true), "WN10: the filtered search says what it found elsewhere, not the empty-zone note ("
      .. tostring(said) .. ")")
  end
  W.setFind("")
  -- LK4: /candle look print with "In your log, elsewhere" unfolded (870, a Barrens quest, is in the log)
  st.folded.elsewhere = false
  W.paint()
  local groups = 0
  for _, it in ipairs(W.view.items) do if it.kind == "group" then groups = groups + 1 end end
  local okL, lines = pcall(W.lines)
  local text = okL and table.concat(lines, "\n") or tostring(lines)
  ok(groups >= 1 and okL and text:find("\n   - ", 1, true) ~= nil, "LK4: look print lists the elsewhere group (" .. groups .. " groups, "
    .. (okL and "no error" or text) .. ")")
  local okP = pcall(client.slash, "look print")
  ok(okP, "LK4: /candle look print runs")
  -- WN12 c: the bag event is one the client knows here: it repaints
  local pb = W.paints
  client.fire("BAG_UPDATE_DELAYED")
  client.tick(0.5)
  ok(W.paints == pb + 1, "WN12 c: BAG_UPDATE_DELAYED repaints, once (" .. (W.paints - pb) .. ")")
  -- WN12 d: a quest open, the window resized: the box laid out again (boxLayout), its blocks not asked again
  local id
  for _, it in ipairs(W.view.items) do if it.kind == "row" then id = it.row.id break end end
  W.open(id)
  local f = W.built().frame
  local cb = W.counts()
  f.width = 1200
  f.scripts.OnSizeChanged(f)
  client.run(0.2, 0.05)
  local ca = W.counts()
  ok(ca.boxLayout > cb.boxLayout and ca.boxBuild == cb.boxBuild, "WN12 d: a new size lays the box out again ("
    .. cb.boxLayout .. " -> " .. ca.boxLayout .. "), no build")
  W.back()
  -- WN11: a row cut by the list's top edge takes no click on its hidden part
  local P = W.panel()
  for _, p in ipairs(P.rowPool) do p.b.SetHitRectInsets = function(self, l, r, t, bt) self.hit = { l, r, t, bt } end end
  st.folded.elsewhere = true
  st.listOff = 0
  local cut
  for step = 1, 8 do      -- LIST2: an area header may be what 40 cuts; on by 10 until a row is cut
    st:scrollList(-1, step == 1 and 40 or 10)
    for _, d in ipairs(P.view.rows) do if d.cut and d.cut[1] > 0 then cut = d end end
    if cut then break end
  end
  local hitOk = false
  local function hitOf(p) return rawget(p.b, "hit") end
  for _, p in ipairs(P.rowPool) do if p.row and cut and p.row.id == cut.id and hitOf(p) and hitOf(p)[3] == cut.cut[1] then hitOk = true end end
  ok(P.clips == true and cut ~= nil and hitOk, "WN11: a row scrolled half out at the top: its click area starts where it shows ("
    .. tostring(cut and cut.cut[1]) .. ")")
  local whole = true
  for _, p in ipairs(P.rowPool) do if p.row and hitOf(p) and p.row.id ~= (cut and cut.id) and hitOf(p)[3] ~= 0 then whole = false end end
  ok(whole, "WN11: rows wholly inside keep their whole click area")
  -- LK14 a: the quest key on a closed window with a page open: the list, in one paint
  W.open(id)
  W.toggle(false)
  local po = W.paints
  W.openHere(true)
  ok(st.zone == "m1411" and st.open == false and st.sel == false and W.paints == po + 1,
    "LK14 a: Window.openHere(true) over an open page: the list, in one paint (" .. (W.paints - po) .. ", " .. tostring(st.zone) .. ")")
  W.toggle(false)
end

-- MT9 the marks model kept; MT10 the open quest's flags above the marks; MT14 a spot takes no click
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "FIX: " .. n) end
  -- frame levels answered (the stand-in leaves GetFrameLevel unanswered); the click setting recorded
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local fr = CF(...)
    fr.GetFrameLevel = function(self) return rawget(self, "frameLevel") or 3 end
    fr.SetMouseClickEnabled = function(self, v) rawset(self, "clicks", v) end
    return fr
  end
  table.insert(client.state.log, 2, { id = 788, title = "Cutting Teeth", level = 2 })
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  NS.Game.track(788, true)
  W.toggle(true)
  local st = W.state
  ok(#W.view.places > 0, "788 tracked: its spots on the map (" .. #W.view.places .. ")")
  -- MT9: typing builds no marks model and places no frame
  local c0 = W.counts()
  local box = W.built().search
  for _, t in ipairs({ "b", "bo", "boa" }) do
    box.text = t
    box.scripts.OnTextChanged(box, true)
    client.tick(NS.Panel.FIND_WAIT + 0.05)
  end
  local c1 = W.counts()
  ok(st.find == "boa" and c1.marks == c0.marks and c1.model == c0.model, "MT9: three searches: no marks paint, no model ("
    .. (c1.model - c0.model) .. " models)")
  W.setFind("")
  -- a marks paint with nothing changed: the model kept, the frames left where they are
  c0 = W.counts()
  W.later(NS.State.scopes("marks"))
  client.tick(0.5)
  c1 = W.counts()
  ok(c1.marks == c0.marks + 1 and c1.model == c0.model and c1.placed == c0.placed,
    "MT9: a marks paint with nothing changed: the model kept, nothing placed again (" .. (c1.model - c0.model) .. " models, "
    .. (c1.placed - c0.placed) .. " placings)")
  -- the tracked set changed: a new model
  NS.Game.track(788, false)
  client.tick(1)
  local c2 = W.counts()
  ok(c2.model == c1.model + 1 and #W.view.places == 0, "MT9: the tracked set changed: the model built again")
  NS.Game.track(788, true)
  client.tick(1)
  -- MT14: a spot frame takes no click and filters nothing; a giver's does
  local spotP, giverP
  for _, p in ipairs(W.built().markerPool) do
    if p.role == "spot" and p.b.shown == true then spotP = spotP or p end
    if p.role == "giver" and p.b.shown == true then giverP = giverP or p end
  end
  ok(spotP and rawget(spotP.b, "clicks") == false, "MT14: a spot frame takes no click")
  ok(giverP and rawget(giverP.b, "clicks") ~= false, "MT14: a giver frame does")
  if spotP then spotP.b.scripts.OnClick(spotP.b) end
  ok(st.filter == false, "MT14: a click on a spot frame filters nothing")
  if giverP then giverP.b.scripts.OnClick(giverP.b) end
  ok(st.filter ~= false, "MT14: a click on a giver mark filters the list")
  W.filterMarker(nil)
  -- MT10: the open quest's flags on a frame above every mark
  W.open(788)
  local b = W.built()
  local flags = b.flags
  local top = 0
  for _, p in ipairs(b.markerPool) do if p.b.shown == true and (rawget(p.b, "frameLevel") or 0) > top then top = rawget(p.b, "frameLevel") end end
  ok(flags and flags.parent == b.marks and b.spots[1].pin.parent == flags and b.spots[1].fs.parent == flags,
    "MT10: the Starts / Ends flags are on a frame of their own")
  ok(flags and rawget(flags, "frameLevel") and rawget(flags, "frameLevel") > top and top > 0,
    "MT10: above every mark (" .. tostring(flags and rawget(flags, "frameLevel")) .. " over " .. top .. ")")
  ok(b.spots[1].pin.shown == true or (W.view.spots == nil), "MT10: the flag drawn for the open quest")
  W.back()
  W.toggle(false)
  _G.CreateFrame = CF
end

-- WN4 the minimap button dragged; WN6 the box's mark for a log quest the data lacks; WN9 a panel painting itself
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "FIX: " .. n) end
  -- WN4
  local MM = _G.CreateFrame("Frame", "Minimap", UIParent)
  MM.GetCenter = function() return 900, 700 end
  MM.GetWidth = function() return 140 end
  MM.GetEffectiveScale = function() return 1 end
  local cx, cy = 1000, 700
  _G.GetCursorPosition = function() return cx, cy end
  local mm = W.minimapButton()
  ok(mm ~= nil, "WN4: the minimap button is made")
  local function drag(x, y)
    cx, cy = x, y
    mm.scripts.OnDragStart(mm)
    mm.scripts.OnUpdate(mm, 0.1)
    mm.scripts.OnDragStop(mm)
    return NS.Skin.settings().minimap.angle
  end
  local e, wst, s, n = drag(1000, 700), drag(800, 700), drag(900, 600), drag(900, 800)
  local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.01 end
  ok(near(e, 0) and near(wst, 180) and near(s, 270) and near(n, 90), "WN4: the angle follows the cursor round the minimap's centre (east "
    .. tostring(e) .. ", west " .. tostring(wst) .. ", south " .. tostring(s) .. ", north " .. tostring(n) .. ")")
  _G.GetCursorPosition = function() error("no cursor") end
  local before = NS.Skin.settings().minimap.angle
  local okD = pcall(drag, 1, 1)
  ok(okD and NS.Skin.settings().minimap.angle == before, "WN4: a raising GetCursorPosition moves nothing and raises nothing")
  _G.GetCursorPosition, _G.Minimap = nil, nil
  -- WN6: the box's mark for a quest the data lacks, from the block's own state
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local view = {}
  local sheet = NS.QuestSheet.create(holder, { view = view, sel = function() return 990001 end })
  sheet:paint({ { kind = "sub", text = "Level 12", state = "In your log", icon = "log" } }, 300, W.env())
  ok(view.boxMark and view.boxMark.mark == "progress" and view.boxMark.words == "In your log",
    "WN6: a log quest the data lacks: the in-progress mark, not \"can take\" (" .. tostring(view.boxMark and view.boxMark.mark) .. ")")
  sheet:paint({ { kind = "sub", text = "Level 12", state = "Ready to turn in", icon = "turnin" } }, 300, W.env())
  ok(view.boxMark and view.boxMark.mark == "turnin", "WN6: ready: the turn-in mark")
  view.steps = nil
  sheet:paint({ { kind = "step", quest = 990002, text = "A step the data lacks", icon = "turnin" } }, 300, W.env())
  ok(view.steps and view.steps[1] and view.steps[1].mark == "turnin", "WN6: a chain step the data lacks takes its block's state")
  -- WN9: a panel that paints itself says a failing paint once
  local host = _G.CreateFrame("Frame", nil, UIParent)
  local s = NS.State.new()
  local P = NS.Panel.create(host, { state = s })
  P:Layout(384, 600)
  s:setZone("m1411")
  local items = NS.Panel.items
  NS.Panel.items = function() error("a bad list") end
  client.chat = {}
  s:setAll(true); s:setAll(false); s:setAll(true)
  local said = 0
  for _, l in ipairs(client.chat) do if l:find("could not be drawn", 1, true) and l:find("a bad list", 1, true) then said = said + 1 end end
  ok(said == 1 and P.view.error ~= nil, "WN9: a panel on its own says a failing paint once (" .. said .. " lines)")
  NS.Panel.items = items
  s:setAll(false)
  ok(P.view.error == nil and P.view.head.all == false, "WN9: the next good paint clears it")
end

-- ==== MARKS2 (2026-11-19, notes/worldmarks.md 11): places that say what they are ===================================
-- The grey "?" for a quest in progress, the objective badges and their kinds, the colours handed out per map
-- (Marks.colourOf), the hover both ways (a stand-in of State.lua's setHover, another work item's), the body.
do
  _G.KC_WIDGET_LEVELS = true                 -- frame levels answered (widgets.lua), to check the body's level
  local NS = boot({ art = true, events = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" } })
  local W, Mk, Skin = NS.Window, NS.Marks, NS.Skin
  local function ok(c, n) return check(c, "marks2: " .. n) end
  rawset(UIParent, "frameLevel", 1)          -- so the window's frames answer a level (their parents' chain)
  -- 1. the grey "?" ------------------------------------------------------------------------------------------------
  local holder = _G.CreateFrame("Frame", nil, UIParent)
  local g = Skin.mark(holder)
  local y = Skin.mark(holder)
  ok(g:Set("progress", "orange", 20, "art") == "atlas:questturnin" and g.tex.desat == true, "in progress: the turn-in \"?\" art, desaturated")
  ok(g.tex.vertex[1] == Skin.PROGRESS_GREY[1] and g.tex.vertex[2] == g.tex.vertex[1] and g.tex.vertex[3] == g.tex.vertex[1]
    and g.tex.alpha == 1, "in progress: grey at full strength, whatever the mark's colour (orange asked)")
  ok(y:Set("turnin", "yellow", 20, "art") == "atlas:questturnin" and y.tex.desat == false and y.tex.vertex[1] == 1,
    "ready: the yellow \"?\" as it is (not desaturated, vertex 1)")
  local yt = Skin.mark(holder)
  for _, ck in ipairs({ "green", "orange", "red" }) do   -- owner, 2026-11-20: a ready "?" is yellow whatever the level
    local yo = Skin.mark(holder)
    ok(yo:Set("turnin", ck, 20, "art") == "atlas:questturnin" and yo.colourKey == "yellow" and yo.tex.desat == false,
      "ready to turn in, a " .. ck .. " quest: the yellow \"?\", not the quest's colour")
  end
  ok(yt:Set("turnin", "grey", 20, "art") == "atlas:questturnin" and yt.tex.desat == false and yt.tex.vertex[1] == 1,
    "a trivial (grey) quest ready to hand in keeps the yellow \"?\": grey says only \"not finished\"")
  local nd = Skin.mark(holder)
  rawset(nd.tex, "SetDesaturated", false)
  ok(nd:Set("progress", "yellow", 20, "art") == "glyph" and nd.glyph.text == "?",
    "a texture without SetDesaturated: our grey \"?\" glyph, never a tinted yellow one")
  local gg = Skin.mark(holder)
  ok(gg:Set("progress", "yellow", 20, "glyph") == "glyph" and gg.glyph.text == "?", "glyph mode: a \"?\" glyph")
  local yg = Skin.mark(holder)
  yg:Set("turnin", "yellow", 20, "glyph")
  ok(yg.glyph.text == "?" and Skin.colour("yellow")[3] < 0.2 and Skin.PROGRESS_GREY[3] > 0.5,
    "glyph mode: the ready \"?\" yellow, the one in progress grey (blue part 0 against " .. Skin.PROGRESS_GREY[3] .. ")")
  ok(Skin.resolve("mark:progress").grey == true and Skin.GLYPH.progress == "?", "the registry records the grey \"?\"")
  -- the list's rows and the key follow through Skin's mark
  W.toggle(true)
  local progRows, prog = 0, 0
  for _, d in ipairs(W.view.rows or {}) do
    if d.mark == "progress" then
      progRows = progRows + 1
      if d.markHow == "atlas:questnormal" then prog = prog + 1 end
    end
  end
  -- the owner, 2026-11-19: the grey "?" is for the MAP only; a row of a quest not finished is a "!"
  ok(progRows > 0 and prog == progRows, "every in-progress ROW is the \"!\" art, not a \"?\" (" .. prog .. " of " .. progRows .. ")")
  local keyGrey = false
  for _, p in ipairs(W.built().keyPool) do
    if p.mark.mark == "progress" and p.mark.frame.shown and p.mark.tex.desat == true then keyGrey = true end
  end
  ok(keyGrey, "the key's in-progress mark is the grey \"?\"")
  W.toggle(false)

  -- 2. kinds -------------------------------------------------------------------------------------------------------
  ok(Mk.kindOf({ kind = "npc" }, { how = "kill" }) == "kill", "an NPC objective: kill")
  ok(Mk.kindOf({ kind = "item" }, { how = "drop" }) == "loot", "an item that drops: loot")
  ok(Mk.kindOf({ kind = "item" }, { how = "object", kind = "object" }) == "object", "an item found in an object: object")
  ok(Mk.kindOf({ kind = "item" }, { how = "vendor" }) == "talk", "an item sold by someone: talk")
  ok(Mk.kindOf({ kind = "object" }, { how = "use", kind = "object" }) == "object", "an object objective: object")
  ok(Mk.kindOf({ kind = "npc", credit = true, text = "Speak with the Elder" }, { how = "credit" }) == "talk", "a kill credit that says speak: talk")
  ok(Mk.kindOf({ kind = "npc", credit = true, text = "Explore the camp" }, { how = "credit" }) == "go", "a kill credit that says explore: go")
  ok(Mk.kindOf({ kind = "npc", credit = true }, { how = "credit" }) == "kill", "a kill credit without words: kill")

  -- the badges on Candle's map: 788 (kill boars) and 789 (scorpid tails: loot) held and tracked, one ready (784)
  table.insert(client.state.log, 2, { id = 788, title = "Cutting Teeth", level = 2 })
  table.insert(client.state.log, 3, { id = 789, title = "Sting of the Scorpid", level = 3 })
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  NS.Game.track(788, true)
  NS.Game.track(789, true)
  client.tick(1)
  W.toggle(true)
  local v = W.view
  local kinds, byQ, frames, signs = {}, {}, {}, 0
  for _, p in ipairs(v.places) do
    kinds[p.kind] = (kinds[p.kind] or 0) + 1
    byQ[p.quest] = byQ[p.quest] or {}
    byQ[p.quest][p.kind] = true
    frames[p.frame] = true
    if p.badge and p.badge.sign.shown and tostring(rawget(p.badge.sign, "texture")):find("Art\\sign_" .. p.kind, 1, true) then signs = signs + 1 end
  end
  ok(#v.places > 0 and byQ[788] and byQ[788].kill and byQ[789] and byQ[789].loot,
    "788's places are kill badges, 789's loot badges (" .. #v.places .. " places)")
  ok(signs == #v.places, "each badge carries its kind's sign (ours: the stand-in has no crosshair atlas) (" .. signs .. ")")
  local p1 = v.places[1]
  ok(p1.size == W.SPOT_PX and W.SPOT_PX > 7 and W.SPOT_PX < W.SIZE.markPx and p1.badge.disc.shown and p1.badge.rim.shown,
    "a badge: " .. W.SPOT_PX .. " units, larger than the old 7 px dot, smaller than a giver (" .. W.SIZE.markPx .. ")")
  ok(p1.badge.disc.vertex[1] == p1.colour[1] and p1.badge.disc.vertex[2] == p1.colour[2], "the badge's disc in its quest's colour")
  local lvlG, lvlS = nil, nil
  for _, mk in ipairs(W.built().markerPool) do
    if mk.b.shown and mk.role == "giver" and rawget(mk.b, "frameLevel") then lvlG = math.min(lvlG or 999, rawget(mk.b, "frameLevel")) end
    if mk.b.shown and mk.role == "spot" and rawget(mk.b, "frameLevel") then lvlS = math.max(lvlS or 0, rawget(mk.b, "frameLevel")) end
  end
  ok(lvlG and lvlS and lvlS < lvlG, "the badges under every giver mark (" .. tostring(lvlS) .. " < " .. tostring(lvlG) .. ")")
  local perObj = {}
  for _, p in ipairs(v.places) do local k = p.quest .. ":" .. tostring(p.objective) perObj[k] = (perObj[k] or 0) + 1 end
  local most = 0
  for _, n in pairs(perObj) do if n > most then most = n end end
  ok(most <= Mk.SPOTS, "still at most " .. Mk.SPOTS .. " an objective (" .. most .. ")")
  local tooClose = 0
  for i, a in ipairs(v.places) do
    for j = i + 1, #v.places do
      local b = v.places[j]
      if a.quest == b.quest and a.objective == b.objective and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < Mk.SPREAD ^ 2 then tooClose = tooClose + 1 end
    end
  end
  ok(tooClose == 0, "no two badges of one objective closer than " .. Mk.SPREAD .. " map units (" .. tooClose .. ")")
  -- the key names the kinds on the map, and only those
  local said = table.concat(W.view.key, ",")
  ok(said:find("place:kill", 1, true) and said:find("place:loot", 1, true) and not said:find("place:talk", 1, true),
    "the key names kill and loot, not talk (" .. said .. ")")
  -- the hover text is unchanged in content (Marks.spotTip)
  local rows = W.spotTip(p1)
  ok(rows[1].text == tostring(p1.name) and rows[2].text:find(NS.Model.taggedName(p1.quest, W.env()), 1, true) == 1,
    "a badge's hover: the place, then its quest (as before)")

  -- 3. colours: handed out to the quests WITH places on the map shown -------------------------------------------------
  -- the log's first quest (840, Conscript of the Horde) has no place on Durotar's map: 788 takes the first colour
  local m = v.model
  ok(m.colours[788] == Mk.SPOT_COLOURS[1] and m.colours[789] == Mk.SPOT_COLOURS[2],
    "788 and 789 take the palette's first two colours (the log's first quest has no place here)")
  local c788, c840 = Mk.colourOf(788, W.env(), "m1411"), Mk.colourOf(840, W.env(), "m1411")
  ok(c788 and c788[1] == Mk.SPOT_COLOURS[1][1] and c788.r == c788[1] and c788.g == c788[2] and c788.b == c788[3] and c840 == nil,
    "colourOf: 788's colour ({ r, g, b } and .r .g .b), nil for a quest with no place on this map")
  local agree = true
  for _, p in ipairs(v.places) do
    local c = Mk.colourOf(p.quest, W.env(), "m1411")
    if not c or c[1] ~= p.colour[1] or c[2] ~= p.colour[2] or c[3] ~= p.colour[3] then agree = false end
  end
  ok(agree, "colourOf agrees with every badge drawn")
  ok(Mk.colourOf(788, W.env(), "m1413") == nil, "another zone's map: nil")
  -- worked out without a model of that env (a fresh env table): the same answer
  local fresh = {}
  for k2, v2 in pairs(W.env()) do fresh[k2] = v2 end
  local cf = Mk.colourOf(789, fresh, "m1411")
  ok(cf and cf[1] == Mk.SPOT_COLOURS[2][1], "colourOf with an env no model was built for: worked out the same way")
  -- stop tracking 788: 789 now has the first colour (one quest on the map, the first colour)
  NS.Game.track(788, false)
  client.tick(1)
  ok(W.view.model.colours[789] == Mk.SPOT_COLOURS[1] and Mk.colourOf(789, W.env(), "m1411")[1] == Mk.SPOT_COLOURS[1][1]
    and Mk.colourOf(788, W.env(), "m1411") == nil, "788 untracked: 789 takes the first colour, 788 has none")
  -- open 788 (untracked): its places show in the colour after the tracked ones, 789 keeps its own
  W.open(788)
  ok(W.view.model.colours[788] == Mk.SPOT_COLOURS[2] and W.view.model.colours[789] == Mk.SPOT_COLOURS[1],
    "an untracked quest opened: its places in the next colour; the tracked quest's colour does not move")
  W.back()
  NS.Game.track(788, true)
  client.tick(1)

  -- 4. hover both ways ----------------------------------------------------------------------------------------------
  local st = W.state
  local heard = {}
  st.setHover = function(self, id)               -- a stand-in of State.lua's command (LIST2 adds the real one)
    heard[#heard + 1] = id
    self.hover = id
    self:emit(NS.State.scopes("hover"))
  end
  local c0 = W.counts()
  st:setHover(789)
  local c1 = W.counts()
  local h = W.view.hovered
  local n789 = 0
  for _, p in ipairs(W.view.places) do if p.quest == 789 then n789 = n789 + 1 end end
  ok(h and h.quest == 789 and h.places == n789 and n789 > 0, "hover 789: its " .. n789 .. " places ringed (" .. tostring(h and h.places) .. ")")
  ok(h.marks >= 1, "hover 789: its turn-in mark ringed too (" .. tostring(h.marks) .. ")")
  local ringed, other = 0, 0
  for _, p in ipairs(W.view.places) do
    if p.badge.ring.shown then if p.quest == 789 then ringed = ringed + 1 else other = other + 1 end end
  end
  ok(ringed == n789 and other == 0, "only 789's badges carry the ring")
  ok(c1.model == c0.model and c1.placed == c0.placed and c1.map == c0.map and c1.hover == c0.hover + 1,
    "a hover builds no model, places no frame, lays no map out (model " .. c0.model .. " -> " .. c1.model .. ", placed "
    .. c0.placed .. " -> " .. c1.placed .. ", hover " .. c0.hover .. " -> " .. c1.hover .. ")")
  st:setHover(false)
  local any = 0
  for _, p in ipairs(W.view.places) do if p.badge.ring.shown then any = any + 1 end end
  ok(any == 0 and W.view.hovered.places == 0, "hover off: no ring")
  -- a badge entered and left: the state hears the quest, then false
  heard = {}
  local p788
  for _, p in ipairs(W.view.places) do if p.quest == 788 and not p788 then p788 = p end end
  p788.frame.scripts.OnEnter(p788.frame)
  p788.frame.scripts.OnLeave(p788.frame)
  ok(heard[1] == 788 and heard[2] == false, "a badge entered then left: setHover(788), setHover(false)")
  rawset(st, "setHover", false)     -- the real State.setHover exists since LIST2: hide it for this check
  local okNo = pcall(p788.frame.scripts.OnEnter, p788.frame)
  ok(okNo and W.hoverQuest(788) == false, "without setHover a badge's hover still works and calls nothing")
  rawset(st, "setHover", nil)
  pcall(p788.frame.scripts.OnLeave, p788.frame)

  -- 5. the body ------------------------------------------------------------------------------------------------------
  local dead, at = false, {}
  _G.UnitIsDeadOrGhost = function(u) return u == "player" and dead end
  _G.C_DeathInfo = { GetCorpseMapPosition = function(map)
    local p = at[map]
    if not p then return nil end
    return { x = p[1], y = p[2], GetXY = function(self) return self.x, self.y end }
  end }
  at[1411] = { 0.40, 0.30 }
  W.placeCorpse()
  local body = W.built().corpse
  ok(body.frame.shown ~= true and W.view.corpse.dead == false, "alive: no body drawn")
  dead = true
  W.placeCorpse()
  local cv = W.view.corpse
  ok(body.frame.shown == true and cv.shown and math.abs(cv.x - 0.40) < 1e-9, "dead: the body on Durotar's map at 40, 30")
  ok(cv.px and cv.px > 0 and math.abs(body.frame.point[4] - cv.px) < 1e-6 and body.frame.point[2] == W.built().marks,
    "placed on the marks' canvas")
  local lvM, lvY = rawget(W.built().marks, "frameLevel"), rawget(W.built().you.frame, "frameLevel")
  ok(type(lvM) == "number" and rawget(body.frame, "frameLevel") > lvM + 201 and rawget(body.frame, "frameLevel") < lvY,
    "the body above every mark, under the character's marker (" .. tostring(rawget(body.frame, "frameLevel")) .. ")")
  -- the ticker places it (the character's marker's own)
  dead = false
  local d = W.built().youDriver
  d.scripts.OnUpdate(d, 0.2)
  ok(body.frame.shown == false, "the ticker hides it once alive again")
  dead = true
  -- the body on another map: the status line says where
  at[1411] = nil
  at[1413] = { 0.5, 0.5 }
  client.state.map, client.state.zoneText = 1413, "The Barrens"
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  W.setZone("m1411")
  W.placeCorpse()
  ok(body.frame.shown == false and W.view.corpse.line == "Your body is in The Barrens"
    and W.view.status:find("Your body is in The Barrens", 1, true),
    "on another map: the status line says where (" .. tostring(W.view.status) .. ")")
  client.state.map, client.state.zoneText = 1411, "Durotar"
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  -- the debug line
  local dbg = W.corpseDebug()
  ok(dbg:find("C_DeathInfo.GetCorpseMapPosition", 1, true) and dbg:find("UnitIsDeadOrGhost: true", 1, true)
    and dbg:find("PLAYER_DEAD yes", 1, true) and dbg:find("CORPSE_IN_RANGE refused", 1, true),
    "the debug line: the call, the answer, the events accepted and refused (" .. dbg .. ")")
  local inMap = false
  for _, l in ipairs(NS.WorldMap.debug()) do if l:find("^body: ") then inMap = true end end
  ok(inMap, "/candle map debug carries the body's line")
  -- a death event places it at once
  at[1411] = { 0.2, 0.7 }
  client.fire("PLAYER_DEAD")
  ok(body.frame.shown == true and math.abs(W.view.corpse.y - 0.7) < 1e-9, "PLAYER_DEAD: placed at once")
  dead = false
  client.fire("PLAYER_ALIVE")
  ok(body.frame.shown == false, "PLAYER_ALIVE: gone")
  -- no call at all: nothing drawn, said
  _G.C_DeathInfo = nil
  dead = true
  W.placeCorpse()
  ok(body.frame.shown == false and W.corpseDebug():find("no C_DeathInfo", 1, true), "a client without the call: nothing drawn, the debug line says so")
  _G.UnitIsDeadOrGhost, _G.C_DeathInfo = nil, nil
  W.toggle(false)
  _G.KC_WIDGET_LEVELS = nil
end

-- ==== CHAIN2 (2026-11-19, notes/window.md 13): a list of quests is a list ==========================================
-- The owner's case on the real data: Necromancy 101 (84402), one of forty alternative first steps of the library
-- chain whose second step is Research Access, open with More details on. Each alternative is one item: drawn with its
-- mark and where it is from, lit under the mouse without any paint, a click opens it, "Show all 40" unfolds in place.
do
  local NS = boot({ art = true })
  local W = NS.Window
  local st = W.state
  local function ok(c, n) return check(c, "CHAIN2: " .. n) end
  client.slash("look")
  W.setMore(true)
  W.open(84402)
  local P = W.panel()
  local v = P.view
  local items = v.qitems or {}
  ok(#items == 8, "eight of the forty drawn, folded (" .. #items .. ")")
  ok(items[1] and items[1].quest == 84402 and items[1].here == true and items[1].click == false,
    "the open quest first, marked as this quest, not a link to itself")
  local fromOk, marks, owen = 0, 0, 0
  for _, it in ipairs(items) do
    if type(it.from) == "string" and it.from ~= "" then fromOk = fromOk + 1 end
    if it.mark then marks = marks + 1 end
    if tostring(it.from):find("Owen Thadd", 1, true) then owen = owen + 1 end
  end
  ok(fromOk == 8 and marks == 8 and owen >= 5, "each item has its mark and where it is from (" .. owen .. " name Owen Thadd)")
  ok(items[2] and tostring(items[2].from):find("Undercity", 1, true) ~= nil, "where from names the place: " .. tostring(items[2] and items[2].from))
  local fold = (v.qfolds or {})[1]
  ok(fold and fold.text == "Show all 40" and fold.list == "chain:1", "one line \"Show all 40\" (" .. tostring(fold and fold.text) .. ")")
  local stepTexts = 0
  for _, b in ipairs(v.box or {}) do if tostring(b.text or ""):find(" or ", 1, true) and b.kind == "step" then stepTexts = stepTexts + 1 end end
  ok(stepTexts == 0, "no chain step is an \"or\" paragraph any more")
  -- the hover: one item lit, nothing painted
  local tipped
  local tipShow = NS.Skin.tipShow
  NS.Skin.tipShow = function(owner, rows) tipped = rows return tipShow(owner, rows) end
  local c0 = { b = P.counts.boxBuild, p = P.counts.boxPaint, l = P.counts.boxLayout, fs = #P.painter.fs, qi = #P.painter.qi }
  local it = items[3]
  local enter, leave = it.button:GetScript("OnEnter"), it.button:GetScript("OnLeave")
  ok(type(enter) == "function" and type(leave) == "function", "the item's button has its enter and leave")
  enter(it.button)
  local lit = 0
  for _, x in ipairs(items) do if x.hl:IsShown() == true then lit = lit + 1 end end
  ok(it.hl:IsShown() == true and lit == 1 and v.lit == it.quest, "the mouse on an item lights that item alone (" .. lit .. " lit)")
  ok(P.counts.boxBuild == c0.b and P.counts.boxPaint == c0.p and P.counts.boxLayout == c0.l and #P.painter.fs == c0.fs
    and #P.painter.qi == c0.qi, "the hover paints nothing (no build, no paint, no new font string)")
  local tipText = {}
  for _, r in ipairs(tipped or {}) do tipText[#tipText + 1] = tostring(r.text) end
  local tj = table.concat(tipText, " | ")
  ok(tipped and tipText[1] == it.text and tj:find("Can take", 1, true) and tj:find("From: " .. it.from, 1, true)
    and tj:find("Click to open this quest", 1, true) and not tj:find("Shift-click", 1, true),
    "its tooltip is the list row's, with where it is from: " .. tj)
  leave(it.button)
  ok(it.hl:IsShown() ~= true and v.lit == false, "leaving puts it out")
  items[1].button:GetScript("OnEnter")(items[1].button)
  ok(items[1].hl:IsShown() ~= true, "the open quest's own item is not lit (it is not a link)")
  items[1].button:GetScript("OnLeave")(items[1].button)
  NS.Skin.tipShow = tipShow
  -- scrolling moves the sheet, never rebuilds it
  local b1 = P.counts.boxBuild
  st:scrollBox(-1, 120)
  ok(P.counts.boxBuild == b1 and #(v.qitems or {}) == 8, "scrolling builds nothing again")
  -- "Show all 40", then "Show fewer"
  local click = fold.button and fold.button:GetScript("OnClick")
  ok(type(click) == "function", "the fold line is a link")
  click(fold.button, "LeftButton")
  local f2 = (v.qfolds or {})[1]
  ok(#(v.qitems or {}) == 40 and f2 and f2.text == "Show fewer" and st.sel == 84402 and st.boxOff == 120,
    "Show all 40 unfolds in place: forty items, \"Show fewer\", the same quest and scroll (" .. #(v.qitems or {}) .. ")")
  local names, sorted = {}, true
  for i = 2, #v.qitems do
    local a, b = v.qitems[i - 1], v.qitems[i]
    if i > 2 and a.text:lower() > b.text:lower() then sorted = false end
  end
  ok(sorted, "the others by name")
  f2.button:GetScript("OnClick")(f2.button, "LeftButton")
  ok(#(v.qitems or {}) == 8 and v.qfolds[1].text == "Show all 40", "Show fewer folds it again")
  -- a click on an item opens that quest; the list folds again for another quest
  v.qfolds[1].button:GetScript("OnClick")(v.qfolds[1].button, "LeftButton")
  local target = v.qitems[12]
  target.button:GetScript("OnClick")(target.button, "LeftButton")
  ok(st.sel == target.quest and st.open == true, "a click on an item opens that quest (" .. tostring(target.text) .. ")")
  local first = v.qitems[1]
  ok(first and first.quest == target.quest and first.here == true and #v.qitems == 8,
    "there it is the one marked as this quest, first, and the list is folded again")
  -- Research Access: Before this and Requirements are labels with items too (More details)
  W.open(97286)
  local lists = {}
  for _, x in ipairs(v.qitems or {}) do lists[x.list] = (lists[x.list] or 0) + 1 end
  local reqKey
  for k in pairs(lists) do if k:find("^req:") then reqKey = k end end
  ok(lists["chain:1"] == 8 and lists["before:1"] == 8 and reqKey and lists[reqKey] == 8 and #v.qfolds == 3,
    "Research Access: the chain, Before this and Requirements each eight items and a fold")
  W.setMore(false)
  W.paint()
  ok(#v.qitems == 8 and #v.qfolds == 1, "More details closed: the chain's list alone")
  W.back()
end

-- ==== MAPWIN (wave B, 2026-11-20, notes/window.md 0 and 14): zoom, pan, full screen, coordinates, layers, the game's
-- map button, the dungeon's map =====================================================================================
do
  _G.KC_WIDGET_LEVELS = true           -- frame levels answered, so the layers' holders get theirs
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "mapwin: " .. n) end
  local cursor = { 0, 0 }
  _G.GetCursorPosition = function() return cursor[1], cursor[2] end
  UIParent.width, UIParent.height = 1920, 1080
  UIParent.frameLevel = 1
  -- a layer registered before the window is built, one after
  local A = { builds = 0, places = 0, hides = 0 }
  local okReg = W.mapLayer({ key = "people", level = 5,
    build = function(h) A.builds = A.builds + 1; A.holder = h; A.dot = CreateFrame("Frame", nil, h); A.dot:SetSize(10, 10) end,
    place = function(h, ctx) A.places = A.places + 1; A.ctx = ctx; return 3 end,
    hide = function() A.hides = A.hides + 1 end })
  ok(okReg == true and A.builds == 0, "a layer registered before the window is built: nothing made yet")
  ok(W.mapLayer({ level = 2 }) == false, "a layer without a key is refused")
  table.insert(client.state.log, 2, { id = 788, title = "Cutting Teeth", level = 2 })
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  NS.Game.track(788, true)
  -- This block holds the map as it is WITHOUT the detailed ground: "Detailed terrain" is switched off for it, and
  -- everything below (4x at most, the mouse area, the marks) must be exactly as before P2-031. The detailed map
  -- with the switch on is tests/lua/terrain_mock.lua.
  NS.WorldMap.setTerrain("detail", false)
  W.toggle(true)
  client.tick(0.1)
  local o = W.built()
  local m = o.map
  local c = m.canvas
  ok(m.zoom == 1 and W.view.zoom.zoom == 1, "opens at 1x (the whole map)")
  ok(m:maxZoom() == 4 and m:detailOn() == false, "Detailed terrain off: the deepest zoom is 4x and no ground piece is asked for")
  ok(A.builds == 1 and A.holder and A.holder.parent == m.frame, "the layer's holder made once at the build, a child of the map's frame")
  ok(A.holder.frameLevel == o.marksLevel + 5, "the holder at the marks' level + its level (" .. tostring(A.holder.frameLevel) .. ")")
  ok(A.places >= 1 and A.ctx.zoom == 1 and A.ctx.shown == true and A.ctx.mapID == 1411 and A.ctx.zoneKey == "m1411",
    "place(holder, ctx) after the paint: Durotar's map at 1x")
  local v0 = W.mapView()
  ok(A.ctx.w == v0.w and A.ctx.h == v0.h and A.holder.width == v0.w, "ctx.w / h are the holder's, the part of the map shown")
  local hx, hy = A.ctx.toPixel(0.5, 0.5)
  ok(math.abs(hx - v0.w / 2) < 0.01 and math.abs(hy - v0.h / 2) < 0.01 and A.ctx.toPixel(1.2, 0.5) == nil, "toPixel at 1x: the centre is the middle, outside is nil")
  ok(#W.view.markers >= 3 and #W.view.places > 0, "marks and badges on the map (" .. #W.view.markers .. ", " .. #W.view.places .. ")")
  local B = { builds = 0, places = 0 }
  W.mapLayer({ key = "test.late", level = 3, build = function() B.builds = B.builds + 1 end, place = function() B.places = B.places + 1 end })
  client.tick(0.05)
  ok(B.builds == 1 and B.places == 1, "a layer registered while the window is open: built and placed on the next frame")
  -- the wheel: one step in about the cursor; the point under it stays where it was
  local mk = W.view.markers[1]
  local fx, fy = mk.x / 100, mk.y / 100
  cursor[1], cursor[2] = 100 + fx * c.kW, 500 - fy * c.kH     -- the stand-in's GetLeft 100, GetTop 500
  local before = v0.left + fx * v0.cw
  local c0 = W.counts()
  c.scripts.OnMouseWheel(c, 1)
  local v1 = W.mapView()
  local c1 = W.counts()
  ok(m.zoom == 1.25 and W.view.zoom.zoom == 1.25, "a wheel notch: one step in (1.25x)")
  ok(math.abs((v1.left + fx * v1.cw) - before) < 0.01, "the map point under the cursor stays under it")
  ok(c1.model == c0.model and c1.placed == c0.placed + 1 and c1.map == c0.map, "a step re-places the marks from the kept model (no build, no map layout)")
  local p1 = W.view.markers[1]
  ok(math.abs(p1.px - mk.x / 100 * v1.cw) < 0.01 and p1.size == W.SIZE.markPx and p1.frame.width == W.SIZE.markPx + 4,
    "marks on their places on the zoomed canvas, the same size on screen")
  ok(W.view.places[1].size == W.SPOT_PX and W.view.places[1].frame.width == W.SPOT_PX, "badges keep their size")
  ok(A.ctx.zoom == 1.25, "the layer placed again for the zoom")
  ok(o.zoomB.shown == true and NS.Skin.state[o.zoomB].fs.text == "Zoom 1.25x, reset", "the reset chip while zoomed ("
    .. tostring(NS.Skin.state[o.zoomB].fs.text) .. ")")
  ok(W.view.merge.zoom == 1, "the marks are still merged as at 1x")
  client.tick(0.25)
  ok(W.view.merge.zoom == 1.25 and W.counts().model == c1.model + 1, "once the zoom is still for 0.2 s the marks are merged again (one build)")
  for _ = 1, 10 do c.scripts.OnMouseWheel(c, 1) end
  ok(m.zoom == 4, "at most 4x (" .. m.zoom .. ")")
  local l, r, t, b = unpack(m.insets)
  ok(l >= 0 and r >= 0 and t >= 0 and b >= 0 and math.abs((l + r) - 3 * v1.w) < 0.5 and math.abs((t + b) - 3 * v1.h) < 0.5,
    "the canvas's mouse area cut to the part shown")
  local hidden = 0
  for _, d in ipairs(W.view.markers) do
    if d.shown == false then hidden = hidden + 1; ok(d.frame.shown == false, "a mark off the part shown is hidden") end
  end
  ok(hidden > 0 and W.view.culled == hidden + (function() local n = 0 for _, p in ipairs(W.view.places) do if p.shown == false then n = n + 1 end end return n end)(),
    "at 4x some marks are off the part shown and hidden (" .. hidden .. ")")
  local tx, ty = A.ctx.toPixel(0.01, 0.01)
  ok(tx == nil, "toPixel nil for a point outside what shows at 4x")
  -- a drag pans; it is never a click
  client.tick(0.3)
  W.filterMarker(nil)
  local mk2
  for _, d in ipairs(W.view.markers) do if #(d.ids or {}) > 1 then mk2 = d break end end
  W.state:filterMarker(mk2)
  ok(W.state.filter ~= false, "a marker filter set")
  local cx0 = m.cx
  local placed0, pans0 = W.counts().placed, W.pans
  c.scripts.OnMouseDown(c, "LeftButton")
  cursor[1] = cursor[1] + 60
  c.scripts.OnUpdate(c, 0.01)
  ok(m.cx < cx0 and math.abs(m.cx - (cx0 - 60 / c.kW)) < 1e-6 or m.cx == NS.Map.clampCentre(cx0 - 60 / c.kW, 4), "a drag to the right moves the map with the cursor")
  ok(W.pans > pans0 and W.counts().placed == placed0, "a pan places nothing again, it only shows or hides frames")
  ok(A.ctx and A.places > 0, "the layer is placed on a pan")
  c.scripts.OnMouseUp(c, "LeftButton")
  ok(W.state.filter ~= false, "the release of a drag is not a click (the filter stays)")
  -- a still press is a click (off any zone: the filter clears)
  client.now = client.now + 1
  c.scripts.OnMouseDown(c, "LeftButton")
  c.scripts.OnUpdate(c, 0.01)
  c.scripts.OnMouseUp(c, "LeftButton")
  ok(W.state.filter == false and m.zoom == 4, "a press that does not move is a click as before")
  -- a second release soon after: back to 1x, and not a click
  W.state:filterMarker(mk2)
  client.now = client.now + 0.1
  c.scripts.OnMouseDown(c, "LeftButton")
  c.scripts.OnMouseUp(c, "LeftButton")
  ok(m.zoom == 1 and W.state.filter ~= false and o.zoomB.shown == false, "a double click while zoomed: the whole map, no click")
  -- at 1x a double click is two clicks
  client.now = client.now + 1
  c.scripts.OnMouseUp(c, "LeftButton")
  ok(W.state.filter == false, "at 1x a click clears the filter as before")
  -- the reset chip
  W.zoomTo(2)
  client.tick(0.3)
  ok(m.zoom == 2 and W.view.merge.zoom == 2, "zoomed to 2x and merged")
  o.zoomB.scripts.OnClick(o.zoomB, "LeftButton")
  ok(m.zoom == 1 and W.view.zoom.zoom == 1, "the chip goes back to 1x")
  -- the wheel over the list scrolls the list, not the map
  local list
  for _, f in ipairs(client.frames) do
    if f.scripts and f.scripts.OnMouseWheel and f ~= c and f.parent and W.panel() and (f.parent == W.panel().frame or (f.parent.parent == W.panel().frame)) then list = list or f end
  end
  local off0 = W.state.listOff
  if list then list.scripts.OnMouseWheel(list, -1) end
  ok(list and W.state.listOff > off0 and m.zoom == 1, "the wheel over the list scrolls the list")
  W.state:scrollList(10)
  -- another zone: the zoom goes back to 1x
  W.zoomTo(3.2)
  W.setZone("m1413")
  ok(m.zoom == 1 and W.view.zoom.zoom == 1 and W.view.merge.zoom == 1, "another zone: the whole map again")
  W.setZone("m1411")
  -- coordinates in the status line
  local vv = W.mapView()
  cursor[1], cursor[2] = 100 + 0.5 * c.kW, 500 - 0.25 * c.kH
  client.run(0.2)
  ok(W.view.coords.cursor and math.abs(W.view.coords.cursor[1] - 50) < 0.01 and math.abs(W.view.coords.cursor[2] - 25) < 0.01
    and W.view.coords.text:find("Cursor 50.0, 25.0", 1, true) == 1, "the cursor's map coordinates (" .. tostring(W.view.coords.text) .. ")")
  ok(W.view.you.shown and W.view.coords.text:find("You " .. string.format("%.1f", W.view.you.x * 100), 1, true) ~= nil, "and the character's")
  cursor[1] = 100 + 1.5 * c.kW
  client.run(0.2)
  ok(W.view.coords.cursor == nil and W.view.coords.text:find("^You ") ~= nil, "the cursor off the map: only the character's")
  local sp, cpt = rawget(o.status, "point"), rawget(o.coords, "point")    -- a font string keeps its last point
  ok(sp and sp[1] == "RIGHT" and sp[2] == o.coords and sp[3] == "LEFT" and cpt and cpt[1] == "RIGHT" and cpt[2] == o.statusBar,
    "the coordinates hug the line's right end; the character's text ends at their left")
  -- full screen and back
  local t = KoboldsCandleDB.settings.candleWin
  local w0, h0 = o.frame.width, o.frame.height
  ok(NS.Skin.state[o.fullB].fs.text == "Full screen", "a Full screen button in the bar")
  o.fullB.scripts.OnClick(o.fullB, "LeftButton")
  ok(W.isFull() and t.full == true and o.frame.width == 1920 - 32 and o.frame.height == 1080 - 32, "full screen: the screen less 16 a side ("
    .. tostring(o.frame.width) .. " x " .. tostring(o.frame.height) .. ")")
  ok(NS.Skin.state[o.fullB].fs.text == "Restore" and o.grip.shown == false and (t.w or W.SIZE.w) == w0,
    "Restore; the corner hidden; the size to go back to kept (" .. tostring(o.grip.shown) .. ", " .. tostring(t.w) .. ")")
  ok(W.view.w == 1888 and W.view.h == 1048, "painted at the full size")
  W.toggle(false); W.toggle(true)
  ok(o.frame.width == 1888 and W.isFull(), "still full screen after closing and opening")
  o.fullB.scripts.OnClick(o.fullB, "LeftButton")
  ok(not W.isFull() and t.full == nil and o.frame.width == w0 and o.frame.height == h0 and o.grip.shown == true, "Restore: the saved size again")
  t.full = "yes"
  ok(W.isFull() == false and t.full == nil, "a junk saved value is read as off and dropped")
  -- the layer: a pan and a zoom place it; layerDirty is coalesced; closing hides it
  client.tick(0.05)
  local n0, nB = A.places, B.places
  W.layerDirty("people"); W.layerDirty("people")
  ok(A.places == n0, "layerDirty waits for the next frame")
  client.tick(0.01)
  ok(A.places == n0 + 1 and B.places == nB, "two calls: one placing, of that layer only (" .. (A.places - n0) .. ", " .. (B.places - nB) .. ")")
  local nh = A.hides
  W.toggle(false)
  ok(A.hides == nh + 1 and A.holder.shown == false, "the window closed: hide(holder)")
  W.toggle(true)
  client.tick(0.05)
  ok(A.holder.shown == true and A.places > n0 + 1, "opened again: placed again")
  m:Show("s1")
  W.placeLayers(nil, "test")
  ok(A.hides == nh + 2, "the map shows nothing: hide(holder)")
  W.setZone("m1411")
  W.mapLayer({ key = "bad", place = function() error("boom") end })
  client.tick(0.05)
  W.paint()
  local bad
  for _, L in ipairs(W.layers()) do if L.key == "bad" then bad = L end end
  ok(bad and bad.errors > 0 and tostring(bad.err):find("boom") and W.view.error == nil, "a layer that raises: kept, the window still paints")
  -- the game's map button: only while WorldMap.lua offers the call
  local WM = NS.WorldMap
  local key = "open" .. "Game"
  WM[key] = nil
  W.paint()
  ok(o.gameB.shown == false, "no Game's map button without the call")
  local answer = { false, "in combat: use CTRL-M" }
  WM[key] = function() return answer[1], answer[2] end
  W.paint()
  ok(o.gameB.shown == true, "the Game's map button with it")
  o.gameB.scripts.OnClick(o.gameB, "LeftButton")
  local tipText = table.concat(GameTooltip and GameTooltip.lines or {}, "|")
  ok(W.gameMapLog().last == "refused: in combat: use CTRL-M" and W.gameMapLog().why == "in combat: use CTRL-M", "a refusal is kept, its reason for the tooltip")
  local tl = W.gameMapTip()
  ok(tl[#tl].text == "in combat: use CTRL-M", "the tooltip ends with the reason")
  answer[1] = true
  o.gameB.scripts.OnClick(o.gameB, "LeftButton")
  ok(W.gameMapLog().last == "opened" and #W.gameMapTip() == 2, "opened: no reason in the tooltip")
  WM[key] = function() error("no") end
  o.gameB.scripts.OnClick(o.gameB, "LeftButton")
  ok(W.gameMapLog().last:find("^raised") ~= nil, "a call that raises is said, not raised")
  WM[key] = nil
  W.paint()
  ok(o.gameB.shown == false, "hidden again when the call is gone")
  -- the dungeon's map
  W.toggle(false)
  client.state.maps[1581] = { name = "The Deadmines", mapType = 4, parent = 1436 }
  client.state.maps[1582] = { name = "The Deadmines", mapType = 4, parent = 1436 }
  W.toggle(true)
  ok(m:Current() == 1411, "without NS.Dungeon: the zone as before")
  W.toggle(false)
  NS.Dungeon = { here = function() return nil end }
  W.toggle(true)
  ok(m:Current() == 1411 and W.state.instance == false, "here() nil: the zone as before")
  W.toggle(false)
  local floors = { { map = 1581, name = "Upper deck" }, { map = 1582, name = "The cove" } }
  NS.Dungeon.here = function() return { map = 1581, name = "The Deadmines", floors = floors, floor = 1 } end
  W.toggle(true)
  ok(m:Current() == 1581 and W.view.crumb.cont == "The Deadmines", "a fresh open in a dungeon: its map (" .. tostring(m:Current()) .. ")")
  ok(o.floorB.shown == true and NS.Skin.state[o.floorB].fs.text == "Floor: Upper deck (1 of 2)", "the floor chip")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  ok(m:Current() == 1582 and W.view.floor.floor == 2, "a click: the next floor")
  o.zoneB.scripts.OnClick(o.zoneB, "LeftButton")
  ok(m:Current() == 1411 and W.state.instance == false and o.floorB.shown == false, "back to the zone from the breadcrumb")
  floors[2] = nil
  NS.Dungeon.here = function() return { map = 1581, name = "The Deadmines", floors = floors, floor = 1 } end
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(m:Current() == 1581 and o.floorB.shown == false, "the follow after a zone change: the dungeon's map, one floor: no chip")
  NS.Dungeon.here = function() error("x") end
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(m:Current() == 1411, "here() raising: the zone (" .. tostring(m:Current()) .. ")")
  -- DUNGEON's onChange: heard once, followed while the window is shown
  local changed
  local floor = 1
  floors[2] = { map = 1582, name = "The cove" }
  NS.Dungeon = { onChange = function(fn) changed = fn end,
    here = function() return { map = 1581, name = "The Deadmines", floors = floors, floor = floor } end }
  W.toggle(false); W.toggle(true)
  ok(type(changed) == "function" and m:Current() == 1581, "NS.Dungeon.onChange is listened to; the open shows the dungeon")
  floor = 2
  changed()
  ok(m:Current() == 1582 and W.view.floor.floor == 2, "onChange: the floor the character is on now")
  NS.Dungeon = nil
  -- the holders take no mouse; a layer at level 0 sits at the marks' own level (under the marks)
  ok(A.holder.mouse == false, "the holder takes no mouse")
  local Z = {}
  W.mapLayer({ key = "under", level = 0, build = function(h) Z.h = h end })
  ok(Z.h and Z.h.frameLevel == o.marksLevel, "level 0: the marks' frame level, under every mark")
  -- the status lines (/candle view no longer prints them, M1-055)
  local said = table.concat(W.statusLines(), "\n")
  ok(said:find("zoom 1.00x", 1, true) and said:find("layers: %d+") and said:find("people (level 5", 1, true)
    and said:find("game's map button: not shown", 1, true) and said:find("dungeon: ", 1, true) and said:find("coordinates: ", 1, true),
    "the status lines say the zoom, the layers, the button, the dungeon, the coordinates")
  client.slash("view zoom 2")
  ok(m.zoom == 2, "/candle view zoom 2")
  client.slash("view zoom reset")
  ok(m.zoom == 1, "/candle view zoom reset")
  W.toggle(false)
  _G.KC_WIDGET_LEVELS = nil
end

-- ==== the review of wave B, findings W1 to W10 (notes/review-wave-b.md) ============================================
do
  _G.KC_WIDGET_LEVELS = true
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "review W: " .. n) end
  local cursor = { 0, 0 }
  _G.GetCursorPosition = function() return cursor[1], cursor[2] end
  UIParent.width, UIParent.height = 1920, 1080
  UIParent.frameLevel = 1
  W.toggle(true)
  client.tick(0.1)
  local o = W.built()
  local m = o.map
  local c = m.canvas
  ok(m:Current() == 1411, "opens on Durotar")

  -- W1: a right click up to the map above stays there through the next game event
  c.scripts.OnMouseUp(c, "RightButton")
  local up = m:Current()
  ok(up ~= 1411 and up ~= nil, "W1: a right click goes up a map (" .. tostring(up) .. ")")
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  ok(m:Current() == up, "W1: the next game event leaves the map above as it is (" .. tostring(m:Current()) .. ")")
  client.fire("BAG_UPDATE_DELAYED")
  client.tick(1)
  ok(m:Current() == up, "W1: and the one after")
  W.setZone("m1411")
  ok(m:Current() == 1411, "W1: a zone picked brings the zone back")
  -- the same on a dungeon's map
  client.state.maps[1581] = { name = "The Deadmines", mapType = 4, parent = 1413 }   -- a parent the stand-in knows
  W.toggle(false)
  NS.Dungeon = { here = function() return { map = 1581, name = "The Deadmines", floors = {}, floor = 1 } end }
  W.toggle(true)
  ok(m:Current() == 1581, "W1: a fresh open in a dungeon: its map")
  c.scripts.OnMouseUp(c, "RightButton")
  local upD = m:Current()
  client.fire("QUEST_LOG_UPDATE")
  client.tick(1)
  ok(upD ~= 1581 and m:Current() == upD, "W1: right click up from the dungeon's map stays (" .. tostring(upD) .. ", " .. tostring(m:Current()) .. ")")

  -- W4: the dungeon left while the window was closed; opened with keep (a caller chose what to show)
  W.toggle(false)
  NS.Dungeon.here = function() return nil end
  W.toggle(true, true)
  ok(W.state.instance == false and m:Current() == 1411, "W4: an open with keep after leaving the dungeon: the zone, not the old dungeon ("
    .. tostring(m:Current()) .. ")")
  -- in the dungeon with a quest open (not free to follow): leaving it is still followed
  NS.Dungeon.here = function() return { map = 1581, name = "The Deadmines", floors = {}, floor = 1 } end
  W.toggle(false); W.toggle(true)
  ok(m:Current() == 1581, "W4: in the dungeon again")
  W.open(788, nil)
  ok(W.state.open == true, "W4: a quest open")
  NS.Dungeon.here = function() return nil end
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(W.state.instance == false and m:Current() == 1411 and W.state.open == true,
    "W4: the zone event after leaving: the dungeon's map dropped, the quest still open (" .. tostring(m:Current()) .. ")")
  NS.Dungeon = nil

  -- W2: zoom and pan do not survive a close and open, with or without keep, nor the map key's open
  W.toggle(false); W.toggle(true)
  W.zoomTo(2.5, 0.3, 0.3)
  client.tick(0.3)
  ok(m.zoom == 2.5 and m.cx ~= 0.5, "W2: zoomed and moved")
  W.toggle(false); W.toggle(true)
  ok(m.zoom == 1 and m.cx == 0.5 and m.cy == 0.5 and W.view.zoom.zoom == 1 and o.zoomB.shown == false,
    "W2: closed and opened: the whole map at 1x (" .. tostring(m.zoom) .. ")")
  client.tick(0.3)
  ok(W.view.merge.zoom == 1, "W2: marks merged as at 1x")
  W.zoomTo(2)
  W.toggle(false); W.toggle(true, true)
  ok(m.zoom == 1, "W2: an open with keep: 1x too")
  W.zoomTo(2)
  W.toggle(false); W.openHere(true)
  ok(m.zoom == 1, "W2: the map key's open: 1x")
  W.zoomTo(2)
  W.toggle(true)
  ok(m.zoom == 2, "W2: a show of a window already shown changes nothing")
  W.resetZoom()

  -- W3: a press whose release never came is dropped when the window hides
  cursor[1], cursor[2] = 300, 300
  W.zoomTo(2)
  c.scripts.OnMouseDown(c, "LeftButton")
  ok(m.press ~= false, "W3: a press")
  W.toggle(false)
  ok(m.press == false, "W3: the window hidden: the press dropped")
  W.toggle(true)
  local cx3 = m.cx
  cursor[1] = 400
  ok(c.scripts.OnUpdate == nil, "W3: no driver left running")
  m.onUpdate(c, 0.01)
  ok(m.cx == cx3, "W3: opened again, the map does not follow the cursor")

  -- W6: the wheel never zooms the map while the zone picker or the Marks menu is open
  W.zoomTo(1)
  W.state:togglePicker()
  ok(W.state.picker and m.wheelHeld == true, "W6: the picker open: the map's wheel held")
  c.scripts.OnMouseWheel(c, 1)
  ok(m.zoom == 1, "W6: a wheel over the map behind the picker does not zoom")
  W.state:closePicker()
  ok(m.wheelHeld == false, "W6: the picker shut: the wheel is the map's again")
  c.scripts.OnMouseWheel(c, 1)
  ok(m.zoom == 1.25, "W6: and zooms")
  W.resetZoom()
  if W.marksMenu(true) then
    ok(m.wheelHeld == true, "W6: the Marks menu open: the wheel held")
    c.scripts.OnMouseWheel(c, 1)
    ok(m.zoom == 1, "W6: no zoom behind the Marks menu")
    W.marksMenu(false)
    ok(m.wheelHeld == false, "W6: the menu shut: let go")
  end
  W.toggle(false); W.toggle(true)
  W.state:togglePicker()
  W.toggle(false)
  ok(m.wheelHeld == false, "W6: the window closed with the picker open: the wheel is let go")
  W.toggle(true)

  -- W7: "Cursor x, y" only while the cursor is on the map itself (the mouse focus is the map or a frame of it)
  cursor[1], cursor[2] = 100 + 0.5 * c.kW, 500 - 0.5 * c.kH
  local focus = { c }
  _G.GetMouseFoci = function() return focus end
  client.run(0.2)
  ok(W.view.coords.cursor ~= nil, "W7: focus on the canvas: the cursor's coordinates")
  focus = { o.marks }
  client.run(0.2)
  ok(W.view.coords.cursor ~= nil, "W7: focus on a mark of the map: still the map")
  focus = { o.zoomB }
  client.run(0.2)
  ok(W.view.coords.cursor == nil, "W7: focus on a chip over the map: no cursor coordinates")
  focus = {}
  client.run(0.2)
  ok(W.view.coords.cursor == nil, "W7: no focus (another window, the world): none")
  focus = { c }
  W.state:togglePicker()
  client.run(0.2)
  ok(W.view.coords.cursor == nil, "W7: the picker open: none")
  W.state:closePicker()
  _G.GetMouseFoci = nil
  client.run(0.2)
  ok(W.view.coords.cursor ~= nil and W.view.coords.focus == "not probed", "W7: without the focus call: from the cursor alone, as before")

  -- W8: the holder follows the marks' level now, and a new level for the same key
  local L8 = {}
  W.mapLayer({ key = "w8", level = 5, build = function(h) L8.h = h end })
  client.tick(0.05)
  ok(L8.h and L8.h.frameLevel == o.marks.frameLevel + 5, "W8: the holder at the marks' level + 5")
  o.marks.frameLevel = o.marks.frameLevel + 40          -- the window raised: the marks' level moved
  W.layerDirty("w8")
  client.tick(0.05)
  ok(L8.h.frameLevel == o.marks.frameLevel + 5, "W8: the marks' level moved: the holder follows (" .. tostring(L8.h.frameLevel) .. ")")
  W.mapLayer({ key = "w8", level = 9 })
  client.tick(0.05)
  ok(L8.h.frameLevel == o.marks.frameLevel + 9, "W8: registered again with another level: re-levelled")

  -- W9: a pan frame: one view worked out, the ctx table reused
  local P9 = {}
  W.mapLayer({ key = "w9", level = 2, place = function(h, ctx) P9[#P9 + 1] = ctx end })
  W.zoomTo(3)
  client.tick(0.3)
  local views9, realView = 0, m.View
  rawset(m, "View", function(self) views9 = views9 + 1 return realView(self) end)
  local n9 = #P9
  cursor[1], cursor[2] = 300, 300
  c.scripts.OnMouseDown(c, "LeftButton")
  cursor[1] = 340
  c.scripts.OnUpdate(c, 0.01)
  cursor[1] = 360
  c.scripts.OnUpdate(c, 0.01)
  c.scripts.OnMouseUp(c, "LeftButton")
  rawset(m, "View", nil)
  ok(#P9 >= n9 + 2 and P9[#P9] == P9[n9 + 1], "W9: the layers get one ctx table, filled again on every pan frame")
  ok(views9 == 0, "W9: no new View() table on a pan frame (" .. views9 .. ")")
  ok(P9[#P9].zoom == 3 and P9[#P9].mapID == 1411, "W9: the reused ctx says the map as it is now")
  W.resetZoom()

  -- W10: a saved place with x but a dropped y: the status lines still read
  local t = KoboldsCandleDB.settings.candleWin
  t.x, t.y = 200, "junk"
  local said = table.concat(W.statusLines(), "\n")
  ok(said:find("window: ", 1, true) and said:find("centred", 1, true) and said:find("layers: ", 1, true), "W10: the status lines read with y dropped")
  W.toggle(false)
  _G.KC_WIDGET_LEVELS = nil
end

-- ==== the dungeons' own map tiles in the window (2026-11-20, notes/dungeon.md): Dungeon.lua's art drawn by CandleMap ====
do
  _G.KC_WIDGET_LEVELS = true
  local NS = boot({ art = true })
  local W = NS.Window
  local D = NS.Dungeon
  local function ok(c, n) return check(c, "art: " .. n) end
  UIParent.width, UIParent.height = 1920, 1080
  UIParent.frameLevel = 1
  local known = true                          -- the client's two file tests (stand-ins): every tile known, or none
  _G.C_UIFileAsset = { GetFileID = function() if known then return 449591 end return nil end }
  _G.GetFileIDFromPath = function() if known then return 449591 end return -3 end
  local inst = false                          -- the instance the character is in: false, or { id, name, kind }
  _G.IsInInstance = function() if inst then return true, inst.kind or "party" end return false, "none" end
  _G.GetInstanceInfo = function()
    if not inst then return "Durotar", "none", 0, "", 5, 0, false, 1, 0, nil end
    return inst.name, inst.kind or "party", 1, "Normal", 5, 0, false, inst.id, 5, nil
  end
  local L = { places = 0 }
  W.mapLayer({ key = "test.art", level = 4, place = function(h, ctx)
    L.places = L.places + 1
    L.mapID, L.zoneKey, L.art, L.w = ctx.mapID, ctx.zoneKey, ctx.art, ctx.w
    L.px = ctx.toPixel(0.5, 0.5)
  end })
  W.toggle(true)
  client.tick(0.1)
  local o = W.built()
  local m = o.map
  ok(m:Current() == 1411 and m:Art() == nil, "outside, Durotar: no art")

  -- (b) a dungeon's zone picked from anywhere: its art in place of the empty state
  W.setZone("m302")
  client.tick(0.05)
  local id, key = m:Current()
  local a = m:Art()
  ok(id == nil and key == "m302" and a and a.art == "monastery" and a.floor == 1 and a.floors == 4,
    "Scarlet Monastery picked: its own map, floor 1 of 4; Current() is nil, m302 (" .. tostring(id) .. ", " .. tostring(key) .. ")")
  ok(m.pools.tile.list[1].texture == "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery1_1", "drawn from the client's file by path")
  ok(m.model.kind == "map" and m:wheelWanted() == true, "a map that zooms (not the empty state)")
  ok(o.floorB.shown == true and NS.Skin.state[o.floorB].fs.text == "Floor 1 of 4", "the floor chip: Floor 1 of 4 (no floor names)")
  -- since P2-054 a dungeon's own map carries the quest marks the data has places for inside it (here: a giver who
  -- stands inside); they are the dungeon's own (tests/lua/dungeonquests_mock.lua), never the zone map's marks
  do
    local onlyDungeon = true
    for _, mk in ipairs(W.view.markers or {}) do if mk.dungeon ~= true then onlyDungeon = false end end
    ok(onlyDungeon and #(W.view.places or {}) == 0 and (W.view.model == nil or W.view.model.dungeon == true or #(W.view.markers or {}) == 0),
      "no mark of the zone's own map on it: only the marks of places inside the dungeon, and no objective place (no quest is held)")
  end
  ok(W.view.you.shown == false and (W.view.coords.text or "") == "", "no character, no coordinates")
  ok(L.places > 0 and L.mapID == nil and L.zoneKey == "m302" and L.art and L.art.art == "monastery" and L.px,
    "a layer gets no mapID, the zone key, ctx.art, and a toPixel that works")
  local layerErr = {}
  for _, Ly in ipairs(W.layers()) do if Ly.err then layerErr[#layerErr + 1] = Ly.key .. ": " .. tostring(Ly.err) end end
  ok(#layerErr == 0, "every layer (people, minimap marks, dungeon) placed on an art map without an error: " .. table.concat(layerErr, "; "))
  ok(D.shown == nil, "outside: no dungeon caption on it")
  ok(W.view.crumb.zone == "Scarlet Monastery" and W.view.crumb.back == nil, "the breadcrumb: the dungeon's zone, no \"back to\"")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  ok(m:Art().floor == 3 and W.view.floor.floor == 3 and m.pools.tile.list[12].texture == "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery3_12",
    "two clicks on the chip: floor 3, its tiles")
  W.zoomTo(2)
  ok(m.zoom == 2, "it zooms like a zone map")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  ok(m.zoom == 1 and m:Art().floor == 4, "another floor: the whole map again")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  ok(m:Art().floor == 3, "the chip wraps: 4, 1, 2, 3")
  -- the zone link opens the picker (the zone's own art is the zone's map)
  o.zoneB.scripts.OnClick(o.zoneB, "LeftButton")
  ok(W.state.picker == true and m:Art() ~= nil, "the zone link on the dungeon's art opens the zone picker")
  W.state:closePicker()
  W.setZone("m1411")
  ok(m:Current() == 1411 and m:Art() == nil and o.floorB.shown == false, "another zone picked: its map, no chip")
  W.setZone("m302")
  ok(m:Art() and m:Art().floor == 3, "the dungeon again: the floor last chosen this session")
  W.setZone("m1411")

  -- (a) inside The Deadmines: the game gives no map (as on Forever); a fresh open shows its art, floor 1
  W.toggle(false)
  inst = { id = 36, name = "Deadmines" }
  client.state.map = nil
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  W.toggle(true)
  client.tick(0.1)
  a = m:Art()
  ok(a and a.art == "deadmines" and a.floor == 1 and W.state.zone == "m291" and W.state.instance and W.state.instance.art == "deadmines",
    "a fresh open inside: The Deadmines' own map, floor 1, the list on its zone (" .. tostring(W.state.zone) .. ")")
  ok(W.view.head and W.view.head.zone == "The Deadmines", "the list shows The Deadmines' quests (" .. tostring(W.view.head and W.view.head.zone) .. ")")
  ok(W.view.crumb.cont == "The Deadmines" and W.view.crumb.back == "m1411", "the breadcrumb: the dungeon, back to Durotar")
  ok(o.zoneFs.text == "back to Durotar", "the zone link reads \"back to Durotar\" (" .. tostring(o.zoneFs.text) .. ")")
  ok(o.floorB.shown == true and NS.Skin.state[o.floorB].fs.text == "Floor 1 of 2", "the floor chip: Floor 1 of 2")
  client.tick(0.05)
  ok(D.shown == "You are inside The Deadmines.\nThe game gives no position here: pick the floor you are on.",
    "the caption says only what is still true (" .. tostring(D.shown) .. ")")
  o.floorB.scripts.OnClick(o.floorB, "LeftButton")
  client.tick(0.05)
  ok(m:Art().floor == 2 and W.state.instance.floor == 2 and D.shown ~= nil, "the chip: floor 2, the caption still there")
  -- the status lines and Dungeon.mapLine name the map in use (the words that printed them went with M1-055)
  local said = table.concat(W.statusLines(), "\n")
  ok(said:find("showing the client's own map tiles of The Deadmines, floor 2 of 2 (you are inside it)", 1, true)
    and said:find("dungeon map in use: the client's own map tiles of The Deadmines", 1, true), "the status lines: which map and why")
  ok(D.mapLine():find("map in use: the client's own map tiles of The Deadmines", 1, true), "Dungeon.mapLine: the same line")
  -- (c) "back to Durotar" leaves it
  o.zoneB.scripts.OnClick(o.zoneB, "LeftButton")
  ok(W.state.instance == false and W.state.zone == "m1411" and m:Current() == 1411 and m:Art() == nil, "back to Durotar: its map, the art left")
  client.tick(0.05)
  ok(D.shown ~= "You are inside The Deadmines.\nThe game gives no position here: pick the floor you are on.", "the art's caption is gone")
  -- the follow after a zone event, still inside: the art again, at the floor last chosen
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(m:Art() and m:Art().art == "deadmines" and m:Art().floor == 2 and W.state.zone == "m291", "a zone event inside: followed into the dungeon's art (floor 2 remembered)")
  -- leaving the instance: the next follow goes to the character's zone (review W4)
  inst = false
  client.state.map = 1411
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.tick(1)
  ok(W.state.instance == false and m:Current() == 1411 and m:Art() == nil and W.state.zone == "m1411", "left the dungeon: Durotar again ("
    .. tostring(W.state.zone) .. ")")
  -- left while the window was closed: the fresh open is the zone, not the old dungeon
  inst = { id = 36, name = "Deadmines" }
  client.state.map = nil
  W.toggle(false); W.toggle(true)
  ok(m:Art() and m:Art().art == "deadmines", "inside again")
  W.toggle(false)
  inst = false
  client.state.map = 1411
  W.toggle(true, true)
  ok(W.state.instance == false and m:Art() == nil and m:Current() == 1411, "W4: opened with keep after leaving: not the old dungeon (" .. tostring(m:Current()) .. ")")

  -- an instance with no art: today's behaviour and caption. (It was Ruins of Lordaeron, 2999, seen in game; that one
  -- has a map since its ground pieces ship, P3-028-D2 of 2026-11-24. The Searing Basin is in no map data.)
  W.toggle(false)
  inst = { id = 2720, name = "The Searing Basin" }
  client.state.map = nil
  W.toggle(true)
  client.tick(0.05)
  ok(W.state.instance == false and m:Art() == nil and m:Current() == 1411, "no art for 2720: the last zone shown, as before")
  ok(D.shown == "You are inside The Searing Basin, a dungeon.\nThe game has no map of it: this map is not where you are.",
    "no art: today's caption (" .. tostring(D.shown) .. ")")
  -- a client without the tiles (another locale): no art, no green squares; today's caption
  W.toggle(false)
  inst = { id = 36, name = "Deadmines" }
  known = false                    -- a client whose tests answer otherwise: other functions (the answers are kept a session)
  _G.C_UIFileAsset = { GetFileID = function() if known then return 449591 end return nil end }
  _G.GetFileIDFromPath = function() if known then return 449591 end return -3 end
  W.toggle(true)
  client.tick(0.05)
  ok(W.state.instance == false and m:Art() == nil, "tiles not known: no art inside")
  ok(D.shown == "You are inside Deadmines, a dungeon.\nThe game has no map of it: this map is not where you are.", "tiles not known: today's caption (" .. tostring(D.shown) .. ")")
  W.setZone("m291")
  ok(m:Art() == nil and m.model.kind == "empty", "tiles not known: a dungeon's zone picked shows the empty state as before")
  -- without Dungeon.lua's art calls (a stand-in NS.Dungeon): as before
  known = true
  NS.Dungeon = { here = function() return nil end }
  W.toggle(false); W.toggle(true)
  ok(m:Art() == nil and W.state.instance == false, "an NS.Dungeon without art calls: no art, no error")
  W.setZone("m291")
  ok(m:Art() == nil, "and a dungeon zone picked: as before")
  NS.Dungeon = D
  inst = false
  client.state.map = 1411
  _G.IsInInstance, _G.GetInstanceInfo, _G.C_UIFileAsset, _G.GetFileIDFromPath = nil, nil, nil, nil
  W.toggle(false)
  _G.KC_WIDGET_LEVELS = nil
end

-- ==== SHELL (wave C, 2026-11-21, notes/window.md 17): the top bar, the view host, the popup, the key, the zone list ====
-- Two stand-in views (a table-like one, a search one) and a stand-in NS.Settings, in the bare window (boot's o.bare:
-- the real views and settings of wave C taken away; wavec_mock.lua checks them together).
do
  local NS = boot({ art = true, bare = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "SHELL: " .. n) end
  UIParent.width, UIParent.height = 1920, 1080
  pcall(client.slash, "look")
  local b = W.built()
  local K = NS.Skin
  local st = W.state
  local function label(btn) return K.state[btn] and K.state[btn].fs.text end
  -- the top bar alone: no view buttons (one view), the small X, no settings button, the search from the title
  ok(W.view.bar and #W.view.bar.views == 0 and W.view.bar.searchFrom == "title", "one view: no view buttons, the search box after the title")
  ok(label(b.close) == "X" and b.close.scripts.OnClick ~= nil, "a small X in place of the wide Close (" .. tostring(label(b.close)) .. ")")
  ok(b.setB.shown == false and W.view.bar.settings == false, "no NS.Settings.open: no settings button")
  ok(st.view == "zone" and W.currentView().key == "zone" and W.view.host.view == "zone", "the built-in zone view shows")
  ok(W.view({ key = "zone", title = "Mine" }) == false, "\"zone\" cannot be registered again")
  ok(W.view({ title = "no key" }) == false, "a view needs a key")
  -- two stand-in views
  local T = { built = 0, layouts = {}, paints = 0, shows = 0, hides = 0, parent = nil, scopes = nil }
  local tableFrame
  ok(W.view({ key = "allq", title = "All quests", order = 10,
    build = function(parent) T.built = T.built + 1; T.parent = parent; tableFrame = CreateFrame("Frame", nil, parent) return tableFrame end,
    layout = function(fr, w, h) T.layouts[#T.layouts + 1] = { w, h } end,
    paint = function(fr, scopes, env) T.paints = T.paints + 1; T.scopes = scopes; T.env = env end,
    onShow = function() T.shows = T.shows + 1 end, onHide = function() T.hides = T.hides + 1 end }) == true,
    "NS.Window.view{ ... } registers a view")
  local S = { built = 0, paints = 0, find = nil }
  W.view({ key = "search", title = "Search", order = 20, search = true,
    build = function(parent) S.built = S.built + 1 return CreateFrame("Frame", nil, parent) end,
    paint = function() S.paints = S.paints + 1; S.find = st.find end })
  ok(#W.views() == 3 and W.views()[1].key == "zone" and W.views()[2].key == "allq" and W.views()[3].key == "search",
    "the views in order, the zone first")
  ok(W.searchViewKey() == "search", "the search view is the one registered with search = true")
  local bar = W.view.bar
  ok(bar and table.concat(bar.views, ",") == "zone,allq" and bar.on == "zone", "the bar: Zone and All quests (Search only while searching): "
    .. table.concat(bar and bar.views or {}, ","))
  ok(K.state[b.viewBtns.zone].on == true and K.state[b.viewBtns.allq].on == false and (b.viewBtns.search == nil or b.viewBtns.search.shown == false),
    "the zone chip is on; the search chip hidden")
  ok(K.state[b.viewBtns.allq].fs.point[2] == b.viewBtns.zone and K.state[b.viewBtns.zone].fs.point[2] == b.title,
    "each view chip anchored to the one before it, the first to the title (no width estimated)")
  local sp = b.search.point
  -- (since M1-035 the Compendium's button stands left of Full screen while Compendium.lua is loaded)
  local rightOf = W.view.bar.compendium and b.wikiB or b.fullB
  ok(sp and sp[1] == "RIGHT" and sp[2] == rightOf and W.view.bar.searchFrom == "views", "the search box between the chips and Full screen (or the Compendium's button)")
  ok(bar.hint:find("people", 1, true) ~= nil, "with a search view, the hint names people and items (" .. tostring(bar.hint) .. ")")
  -- the settings button, through SETTINGS' NS.Settings.open
  local opened = 0
  NS.Settings = { open = function() opened = opened + 1 end }
  W.paint()
  ok(b.setB.shown == true and W.view.bar.settings == true and b.search.point[2] == b.setB, "NS.Settings.open there: the button shows, the search box ends at it")
  b.setB.scripts.OnClick(b.setB, "LeftButton")
  ok(opened == 1, "a click on it calls NS.Settings.open")
  -- the table-like view takes the whole body
  local Z = W.SIZE
  local fullW, bodyH = W.view.w - 2, W.view.h - Z.bar - Z.status - 2
  b.viewBtns.allq.scripts.OnClick(b.viewBtns.allq, "LeftButton")
  ok(st.view == "allq" and W.currentView().key == "allq" and T.built == 1 and T.parent == b.body, "its chip shows it; built once, a child of the body")
  ok(tableFrame.shown == true and b.mapArea.shown == false and b.side.shown == false, "the view shown, the map and the list hidden")
  ok(T.layouts[1] and T.layouts[1][1] == fullW and T.layouts[1][2] == bodyH and T.shows == 1, "laid out over the whole body ("
    .. tostring(T.layouts[1] and T.layouts[1][1]) .. " x " .. tostring(T.layouts[1] and T.layouts[1][2]) .. "), told it shows")
  ok(T.paints >= 1 and type(T.scopes) == "table" and T.scopes.view == true and type(T.env) == "table", "painted with the scopes and the env")
  ok(K.state[b.viewBtns.allq].on == true and K.state[b.viewBtns.zone].on == false, "its chip on")
  ok(W.view.host.view == "allq" and W.view.host.column == false, "the host: no quest column")
  -- the quest box beside it
  local p0 = T.paints
  ok(W.openQuest(840) == true and st.open == true and st.sel == 840, "Win.openQuest from the view opens the box")
  ok(st.view == "allq" and b.side.shown == true and W.view.host.column == true and W.view.box ~= nil, "beside the view, the same panel")
  local last = T.layouts[#T.layouts]
  ok(last[1] == fullW - Z.side and last[2] == bodyH, "the view laid out narrower by the quest column (" .. tostring(last[1]) .. ")")
  ok(T.paints > p0, "and painted again")
  ok(b.mapArea.shown == false and b.side.shown == true, "the map stays hidden")
  -- Back returns to the view
  W.panel().backBtn.scripts.OnClick(W.panel().backBtn, "LeftButton")
  ok(st.open == false and st.view == "allq" and b.side.shown == false and T.layouts[#T.layouts][1] == fullW, "Back: the view over the whole body again")
  -- a search shows the search view; cleared, the view before
  W.setFind("Conscript")
  ok(st.view == "search" and st.viewBack == "allq" and S.built == 1 and S.find == "Conscript", "a search shows the search view (find \"" .. tostring(S.find) .. "\")")
  ok(tableFrame.shown == false and T.hides == 1, "the table view hidden, told so")
  ok(table.concat(W.view.bar.views, ",") == "zone,allq,search" and K.state[b.viewBtns.search].on == true, "the bar now has the search chip, on")
  W.setFind("")
  ok(st.view == "allq" and st.viewBack == false and tableFrame.shown == true and table.concat(W.view.bar.views, ",") == "zone,allq",
    "cleared: back to the view before, the search chip gone")
  -- from the zone view too
  W.showView("zone")
  ok(b.mapArea.shown == true and b.side.shown == true and W.view.error == nil, "the zone view again: map and list")
  W.setFind("Conscript")
  ok(st.view == "search", "searching from the zone view")
  W.setFind("")
  ok(st.view == "zone" and b.mapArea.shown == true, "and back to the zone view")
  -- Win.openZone: the zone view at a zone, zoomed about a place
  W.showView("allq")
  ok(W.openZone("m1411", { x = 50, y = 40 }) == true and st.view == "zone" and st.zone == "m1411" and b.mapArea.shown == true,
    "Win.openZone: the zone view at that zone")
  local v = W.mapView()
  ok(v and math.abs(v.zoom - 2) < 1e-6, "about the place given, zoomed 2x (" .. tostring(v and v.zoom) .. ")")
  ok(W.openZone("no such zone") == false, "an unknown zone: false")
  W.resetZoom()
  -- a fresh open is the zone view, nothing open (owner, 2026-11-19)
  W.showView("allq")
  W.openQuest(840)
  W.toggle(false)
  W.toggle(true)
  ok(st.view == "zone" and st.open == false and st.filter == false and b.mapArea.shown == true and tableFrame.shown == false,
    "a fresh open: the zone view, no quest open, the other view hidden")
  -- a view whose build raises: said once, a note in its place, the window still painted
  W.view({ key = "broken", title = "Broken", order = 30, build = function() error("no frame for you") end })
  W.showView("broken")
  ok(W.view.error == nil and b.viewNote.shown == true and tostring(b.viewNote.text):find("could not be drawn", 1, true), "a failing view: a note in its place (" .. tostring(b.viewNote.text) .. ")")
  ok(W.views()[4].err and W.views()[4].err:find("no frame for you", 1, true), "its error kept for /candle view")
  W.showView("zone")
  ok(b.viewNote.shown == false, "the note goes with it")
  -- registered again: replaced
  W.view({ key = "allq", title = "All of them", order = 10, build = function(parent) return CreateFrame("Frame", nil, parent) end })
  W.paint()
  ok(label(b.viewBtns.allq) == "All of them" and #W.views() == 4, "the same key again replaces the view (its chip's label)")

  -- the popup contract
  local pop = CreateFrame("Frame", nil, b.frame)
  rawset(pop, "SetParent", function(self, p) rawset(self, "parentSet", p) end)
  local closed = {}
  ok(W.popup(pop, function(why) closed[#closed + 1] = why end) == true, "Win.popup shows a frame")
  ok(rawget(pop, "parentSet") == b.catcher and pop.shown == true and b.catcher:IsShown() == true and W.popupShown() == pop,
    "a child of the catcher, shown, the catcher under it")
  b.catcher.scripts.OnClick(b.catcher)
  ok(pop.shown == false and closed[1] == "outside" and b.catcher:IsShown() ~= true and b.frame:IsShown() == true,
    "a click outside closes it (onClose \"outside\"), the window stays")
  W.popup(pop, function(why) closed[#closed + 1] = why end)
  escapeKey()
  client.tick(0.1)
  ok(pop.shown == false and closed[2] == "escape" and b.frame:IsShown() == true, "Escape closes it first (onClose \"escape\")")
  W.popup(pop, function(why) closed[#closed + 1] = why end)
  b.zoneB.scripts.OnClick(b.zoneB)
  ok(pop.shown == false and closed[3] == "another popup" and st.picker == true and W.popupShown() == b.picker,
    "the zone list opening closes it: one popup at a time")
  W.popup(pop, function(why) closed[#closed + 1] = why end)
  ok(st.picker == false and b.picker.shown == false and W.popupShown() == pop, "and a popup closes the zone list")
  ok(W.popupClose() == true and closed[4] == "asked" and W.popupClose() == false, "Win.popupClose closes it once")
  W.marksMenu(true)
  ok(select(2, W.popupShown()) == "marks", "the Marks menu is a popup of the same kind")
  W.popup(pop)
  ok(b.marksMenu.frame.shown == false and K.state[b.marksB].on == false, "a popup closes the Marks menu and its chip")
  W.popupClose()
  W.toggle(false)
  ok(W.popup(pop) == false and b.catcher:IsShown() ~= true, "a popup with the window closed is refused, no catcher left over the game (review S5)")
  W.popupClose()
  W.toggle(true)

  -- the key: a "?" chip beside Marks shows it as a popup
  ok(label(b.keyB) == "?" and K.state[b.marksB].fs.point[2] == b.keyB, "a \"?\" chip, Marks anchored to it")
  ok(b.key.shown ~= true and #(W.view.key or {}) >= 1, "the key is not drawn under the map, its entries still worked out (" .. table.concat(W.view.key or {}, ",") .. ")")
  b.keyB.scripts.OnClick(b.keyB, "LeftButton")
  ok(b.key.shown == true and W.view.keyShown == true and K.state[b.keyB].on == true and W.popupShown() == b.key, "a click shows it as a popup, the chip on")
  ok(b.key.height == 30 + #W.view.key * Z.keyLine + 8, "one line per entry (" .. tostring(b.key.height) .. ")")
  b.catcher.scripts.OnClick(b.catcher)
  ok(b.key.shown == false and K.state[b.keyB].on == false, "a click outside closes it, the chip off")
  -- the room it took goes to the map: full screen, the map's height is the body less the breadcrumb
  W.setFull(true)
  local bh = W.view.h - Z.bar - Z.status - 2
  ok(W.view.map and W.view.map.h > bh - Z.crumb - Z.keyH - 8 and W.view.map.h <= bh - Z.crumb - 8,
    "the map takes the key's old line (" .. tostring(W.view.map and W.view.map.h) .. " of " .. (bh - Z.crumb - 8) .. ")")
  W.setFull(false)

  -- the status line: the log count, the character, the data's stamp
  local sp2 = W.view.statusParts or {}
  ok(type(sp2.log) == "string" and sp2.log:find("in your log", 1, true) and W.view.status:find(sp2.log, 1, true) == 1,
    "the status starts with the log count (" .. tostring(W.view.status) .. ")")
  ok(W.view.status:find("Testtroll, level 12 Troll Hunter", 1, true) ~= nil, "the character is still named")
  ok(type(sp2.data) == "string" and sp2.data:find("^data of ") ~= nil, "the data's stamp from NS.DB (" .. tostring(sp2.data) .. ")")
  local realDB = NS.DB
  NS.DB = setmetatable({ source = "KoboldDB only" }, { __index = realDB })
  ok(W.dataLine() == "quest data missing (KoboldDB_Quests)", "the quest part missing: said")
  NS.DB = setmetatable({ meta = { whole = false, built = "2026-11-20" } }, { __index = realDB })
  ok(W.dataLine() == "data not whole (2026-11-20)", "a stamp that says not whole: said")
  NS.DB = setmetatable({ meta = {} }, { __index = realDB })
  ok(W.dataLine() == nil, "no stamp: nothing")
  NS.DB = realDB

  -- the zone list: the filter box, the jump links, done / total
  local realCounts = NS.Counts
  NS.Counts = { zone = function(key) if key == "m1411" then return { text = "3 / 40", total = 40, done = 3 } end return nil end }
  b.zoneB.scripts.OnClick(b.zoneB)
  ok(st.picker == true and st.pickFind == "" and W.view.pickFind == "", "the zone list opens with an empty filter")
  local lines = W.view.pickLines or {}
  ok(lines[1] and lines[1].top >= Z.pickTop, "its lines start under the filter box and the links (" .. tostring(lines[1] and lines[1].top) .. ")")
  local dur
  for i, l in ipairs(lines) do if l.key == "m1411" then dur = i end end
  ok(dur and lines[dur].count == "3 / 40", "a zone's done / total at its line's right (" .. tostring(dur and lines[dur].count) .. ")")
  if dur then
    local r = b.pickPool[dur]
    ok(r.fs.point[1] == "TOPRIGHT" and r.fs.point[2] == r.count and r.count.point[2] == b.picker, "the name ends at the count's left (anchored)")
  end
  -- 2026-12-13: the data has no unconfirmed dungeon or raid any more (the 14 not known in WoW Forever left out), so
  -- the list has no "Unconfirmed dungeons" group and no link to it: a link shows only for a group the list holds.
  ok(table.concat(W.view.pickJumps or {}, ",") == "Zones,Dungeons,Raids,Battlegrounds", "the jump links (" .. table.concat(W.view.pickJumps or {}, ",") .. ")")
  -- 2026-12-13 (owner): a link to a group with no zone is not drawn at all (it was greyed); the next takes its place
  ok(table.concat(W.view.pickJumpLinks or {}, ",") == "Zones,Dungeons,Raids,Battlegrounds", "the links drawn (" .. table.concat(W.view.pickJumpLinks or {}, ",") .. ")")
  ok(b.jumps[4].text == "Unconfirmed" and b.jumps[4].b:IsShown() ~= true, "the Unconfirmed link is hidden")
  ok(b.jumps[5].fs.point[1] == "LEFT" and b.jumps[5].fs.point[2] == b.jumps[3].fs, "Battlegrounds sits right of Raids")
  b.jumps[2].b.scripts.OnClick(b.jumps[2].b)
  lines = W.view.pickLines or {}
  ok(lines[1] and lines[1].head and lines[1].text == "Dungeons" and lines[1].top == Z.pickTop, "\"Dungeons\" scrolls its heading to the top")
  b.jumps[3].b.scripts.OnClick(b.jumps[3].b)
  ok((W.view.pickLines or {})[1] and W.view.pickLines[1].text == "Raids", "\"Raids\" too")
  b.jumps[1].b.scripts.OnClick(b.jumps[1].b)
  ok(st.pickOff == 0, "\"Zones\": back to the top")
  local fb = b.pickFind.box
  fb.text = "durot"
  fb.scripts.OnTextChanged(fb, true)
  ok(st.pickFind == "", "P2-044: the zone list is not narrowed inside the key press")
  client.tick(W.PICK_WAIT + 0.02)
  lines = W.view.pickLines or {}
  local zones, wrong = 0, 0
  for _, l in ipairs(lines) do if not l.head then zones = zones + 1; if not l.text:lower():find("durot", 1, true) then wrong = wrong + 1 end end end
  ok(st.pickFind == "durot" and zones >= 1 and wrong == 0, "typing narrows the list by name (" .. zones .. " zones)")
  ok(lines[1] and lines[1].head == true, "the heading above a match stays")
  ok(table.concat(W.view.pickJumps, ","):find("Dungeons", 1, true) == nil, "a jump to a heading the list no longer has is dimmed")
  ok(table.concat(W.view.pickJumpLinks or {}, ","):find("Dungeons", 1, true) ~= nil and b.jumps[2].b:IsShown() ~= false,
    "but still drawn: its group is not empty, only filtered away")
  fb.scripts.OnEnterPressed(fb)
  ok(st.zone == "m1411" and st.picker == false, "Enter picks the first zone listed")
  b.zoneB.scripts.OnClick(b.zoneB)
  ok(st.pickFind == "" , "opened again: the filter empty")
  fb.text = "zzqq"
  fb.scripts.OnTextChanged(fb, true)
  client.tick(W.PICK_WAIT + 0.02)
  ok(W.view.picker == 0 and b.pickPool[1].fs.text:find("No zone called", 1, true), "nothing matches: one line says so")
  fb.scripts.OnEscapePressed(fb)
  ok(st.picker == true and st.pickFind == "" and fb.text == "", "Escape in the box: clears it first, the list stays")
  fb.scripts.OnEscapePressed(fb)
  ok(st.picker == false and b.picker.shown == false and b.catcher:IsShown() ~= true, "Escape again: the list closes")
  NS.Counts = realCounts
  -- 2026-12-13 (owner: only the raids and dungeons known to be in WoW Forever): with the Compendium part installed the
  -- six closed raids have no line; without it (above, and the owner's game until his next install) nothing is hidden
  do
    local K = KoboldDB
    local keys, nParts = {}, #K.meta.parts
    for k in pairs(K) do keys[k] = true end
    local okP, whyP = dofile(here .. "kdb.lua").part("KoboldDB_Compendium")
    ok(okP, "the Compendium part loads (" .. tostring(whyP) .. ")")
    W.zoneCache = nil
    b.zoneB.scripts.OnClick(b.zoneB)
    local all, raids, inRaids = {}, {}, false
    for _, e in ipairs(W.pickList()) do
      if e.head then inRaids = e.text == "Raids" else all[e.key] = true; if inRaids then raids[#raids + 1] = e.text end end
    end
    local gone = 0
    for _, k in ipairs({ "m166", "m232", "m233", "m247", "m287", "m320" }) do if not all[k] then gone = gone + 1 end end
    ok(gone == 6, "the six closed raids have no line (" .. gone .. ")")
    ok(table.concat(raids, ",") == "Hyjal Summit,Onyxia's Lair,The Barrow Deeps", "Raids: the three open ones (" .. table.concat(raids, ",") .. ")")
    ok(table.concat(W.view.pickJumpLinks or {}, ",") == "Zones,Dungeons,Raids,Battlegrounds", "the links drawn, the part present")
    fb.scripts.OnEscapePressed(fb)
    -- the part out again, as before
    for k in pairs(K) do if not keys[k] then K[k] = nil end end
    K.parts.Compendium = nil
    while #K.meta.parts > nParts do table.remove(K.meta.parts) end
    W.zoneCache = nil
  end
  NS.Counts = realCounts
  -- a switch to another view closes the zone list and hides the layers
  b.zoneB.scripts.OnClick(b.zoneB)
  W.showView("search")
  ok(st.picker == false and W.popupShown() == nil, "another view: the zone list closes")
  W.showView("zone")

  -- the planning session's points (2026-11-21): registerView is a function, NS.Window.view stays the same table
  ok(type(W.registerView) == "function" and W.registerView({ key = "lvl", title = "At my level", order = 15,
    build = function(p) return CreateFrame("Frame", nil, p) end }) == true, "NS.Window.registerView(spec) registers")
  ok(getmetatable(W.view).__call ~= nil and W.view.markers ~= nil, "Win.view: still the table of what was drawn, and callable")
  -- LEVEL's way in: state:setView("lvl") with the window closed, then Win.toggle(true)
  W.toggle(false)
  st:setView("lvl")
  W.toggle(true)
  ok(st.view == "lvl" and W.currentView().key == "lvl" and st.open == false, "a view chosen while closed is the one the open shows")
  W.toggle(false); W.toggle(true)
  ok(st.view == "zone", "the next plain open is the zone view again")
  -- a popup opened from a view closes (onClose once) when the view changes
  local n = 0
  W.showView("lvl")
  W.popup(pop, function() n = n + 1 end)
  W.showView("zone")
  ok(n == 1 and pop.shown == false and W.popupShown() == nil, "a change of view closes a popup, onClose once")
  W.popupClose()
  ok(n == 1, "and not again")
  -- the planning session's second message: SEARCH's at = { x, y, map } in the data's 0..100, centred
  W.openZone("m1411", { x = 50, y = 40, map = 1411 })
  local vz = W.mapView()
  ok(vz and math.abs(vz.zoom - 2) < 1e-6 and math.abs(vz.cx - 0.5) < 1e-6 and math.abs(vz.cy - 0.4) < 1e-6,
    "openZone: at in the data's units with its map: centred on it at 2x (" .. tostring(vz and vz.cx) .. ", " .. tostring(vz and vz.cy) .. ")")
  W.resetZoom()
  W.openZone("m1411", { x = 50, y = 40, map = 9999 })
  vz = W.mapView()
  ok(vz and vz.zoom == 1, "openZone: a spot on another map: the zone at 1x")
  -- SEARCH's way in with the window closed: setFind, setView("search"), toggle(true)
  W.toggle(false)
  st:setFind("Conscript")
  st:setView("search")
  W.toggle(true)
  ok(st.view == "search" and st.find == "Conscript" and b.search.text == "Conscript", "a search set while closed opens on the search view with its text")
  W.setFind("")
  ok(st.view == "zone", "cleared: the zone view")
  -- a view is told when the window closes, and again when it opens on it
  local H = { show = 0, hide = 0 }
  W.registerView({ key = "hz", title = "HZ", order = 60, build = function(p) return CreateFrame("Frame", nil, p) end,
    onShow = function() H.show = H.show + 1 end, onHide = function() H.hide = H.hide + 1 end })
  W.showView("hz")
  W.toggle(false)
  ok(H.show == 1 and H.hide == 1, "closing the window tells the view it is hidden (" .. H.show .. ", " .. H.hide .. ")")
  st:setView("hz")
  W.toggle(true)
  ok(st.view == "hz" and H.show == 2, "opened again on it (asked while closed): told it shows again")
  W.showView("zone")
  ok(H.hide == 2, "left: told once more")
  -- LANG: the breadcrumb takes NS.Names.zone
  NS.Names = { zone = function(k) return k == "m1411" and "Durotar (client)" or nil end }
  W.setZone("m1411")
  ok(W.view.crumb.zone == "Durotar (client)", "the breadcrumb's zone name through NS.Names.zone (" .. tostring(W.view.crumb.zone) .. ")")
  NS.Names = nil
  W.paint()
  -- a registration after the build shows in the bar at once
  W.registerView({ key = "late", title = "Late", order = 50, build = function(p) return CreateFrame("Frame", nil, p) end })
  ok(b.viewBtns.late and b.viewBtns.late.shown == true, "a view registered after the build: its chip at once")

  -- the status lines say the views, the one shown, the popup (/candle view no longer prints them, M1-055)
  local said = {}
  local P = NS.print
  local all = table.concat(W.statusLines(), "\n")
  ok(all:find("views: zone (Zone, built in, shown)", 1, true) and all:find("allq (All of them)", 1, true) and all:find("search (Search, search)", 1, true),
    "the status lines: the views registered and the one shown")
  ok(all:find("popup: none open", 1, true) and all:find("settings button shown", 1, true), "the status lines: the popup open (none), the settings button")
  said = {}
  NS.print = function(t) said[#said + 1] = t end
  W.statusCommand("show allq")
  NS.print = P
  ok(st.view == "allq" and table.concat(said, " "):find("view: allq", 1, true), "/candle view show <key>")
  W.showView("zone")
  W.toggle(false)
  NS.Settings = nil
end

-- ==== SHEET (wave C, 2026-11-21, notes/actions.md 7): Set as goal, Hide this quest, Mark done on the quest page;
-- blocks of other files (QuestSheet.block); "Pin on map" as a chip. Every chip is pressed through its own OnClick
-- script; none may reach the game (Game.track / share / abandon are counted and must stay at 0).
do
  local NS = boot({ art = true })
  local W = NS.Window
  local st = W.state
  local Sh = NS.QuestSheet
  local function ok(c, n) return check(c, "SHEET: " .. n) end
  local acted = 0
  for _, k in ipairs({ "track", "share", "abandon" }) do
    local real = NS.Game[k]
    NS.Game[k] = function(...) acted = acted + 1 return real(...) end
  end
  client.slash("look")
  local P = W.panel()
  local v = P.view
  local pick
  for _, r in ipairs(rowsOf(W.view.items)) do
    if r.mark and r.mark.mark == "take" and not pick then pick = r.id end
  end
  ok(pick ~= nil, "a quest you can take in the list (" .. tostring(pick) .. ")")
  W.open(pick)
  local function chips()
    local t = {}
    for _, c in ipairs((v.controls or {}).items or {}) do t[#t + 1] = c.key .. "=" .. c.text .. (c.on and "*" or "") end
    return table.concat(t, ",")
  end
  local function press(key)
    for _, c in ipairs((v.controls or {}).items or {}) do
      if c.key == key then
        local fn = c.button:GetScript("OnClick")
        if type(fn) ~= "function" then return false end
        fn(c.button, "LeftButton")
        return true
      end
    end
    return false
  end
  ok(chips() == "goal=Set as goal,hide=Hide this quest", "the game answers which quests are done: goal and hide, no Mark done ("
    .. chips() .. ")")
  local lay = v.layout or {}
  ok(lay[1] and lay[1].kind == "title" and lay[2] and lay[2].kind == "controls", "the chips are right under the title")
  local foot = P.foot and P.foot.view
  ok(not (foot and foot.shown), "a quest not held: no Abandon / Share / Track row (the chips are not near it)")
  -- Set as goal
  local lb = P.counts.listBuild
  ok(press("goal"), "the goal chip has its OnClick")
  ok(NS.Goals.has(pick) and chips() == "goal=Remove goal*,hide=Hide this quest", "Set as goal: a goal, the chip reads Remove goal ("
    .. chips() .. ")")
  ok(P.counts.listBuild > lb, "the list is built again after the goal changed (Goals.onChange)")
  ok(st.sel == pick and st.open == true, "the page stays open on the quest")
  -- Hide this quest
  local ev = NS.envVersion()
  press("hide")
  local key = NS.charKey()
  ok(KoboldsCandleDB.chars[key].mark[pick] == "ignore" and NS.env().mark[pick] == "ignore", "Hide this quest: saved as the mark ignore")
  ok(NS.envVersion() > ev, "a new env after the mark (every cache built again)")
  ok(chips() == "goal=Remove goal*,hide=Show this quest again*", "the chip reads Show this quest again (" .. chips() .. ")")
  local row
  W.back()
  -- (View.mark sorts a hidden quest under "Done or not for you", left out of the default list: asked for in
  -- notes/wave-c-sheet.md, in since the wave C merge, so the check is "gone"; the quest is still a goal here, and the
  -- Goals section lists goals whatever their state, so a row under Goals does not count)
  local head
  for _, it in ipairs(W.view.items or {}) do
    if it.kind == "head" then head = it.key end
    if it.kind == "row" and it.row.id == pick and head ~= "goals" then row = it.row end
  end
  ok(row == nil, "back in the list: the row is gone (outside the Goals section)")
  W.open(pick)
  press("hide")
  ok(KoboldsCandleDB.chars[key].mark[pick] == nil and chips() == "goal=Remove goal*,hide=Hide this quest", "Show this quest again: the mark taken off")
  press("goal")
  ok(not NS.Goals.has(pick) and chips():find("^goal=Set as goal,"), "Remove goal")
  -- Mark done: only where the game cannot say (no completed-quest call answers)
  local realAll = _G.C_QuestLog.GetAllCompletedQuestIDs
  client.without("C_QuestLog.GetAllCompletedQuestIDs")
  client.without("C_QuestLog.IsQuestFlaggedCompleted")
  NS.Game.invalidate()
  NS.Game.changed()
  W.open(pick)
  ok(NS.env().doneSrc ~= "game" and NS.env().doneSrc ~= "flag", "no completed-quest call: doneSrc " .. tostring(NS.env().doneSrc))
  ok(chips() == "goal=Set as goal,hide=Hide this quest,done=Mark done", "the game cannot say: Mark done offered (" .. chips() .. ")")
  press("done")
  ok(KoboldsCandleDB.chars[key].mark[pick] == "done" and chips() == "goal=Set as goal,done=Not done*",
    "Mark done: saved, the chip reads Not done, Hide gives way (" .. chips() .. ")")
  ok(v.boxMark and v.boxMark.mark == "done", "the page's state follows: Done (" .. tostring(v.boxMark and v.boxMark.words) .. ")")
  press("done")
  ok(KoboldsCandleDB.chars[key].mark[pick] == nil and chips():find("done=Mark done", 1, true), "Not done: the mark taken off")
  -- review L6: a hidden quest is not offered Mark done (it would lose the hide)
  press("hide")
  ok(chips() == "goal=Set as goal,hide=Show this quest again*", "L6: hidden: no Mark done (" .. chips() .. ")")
  press("hide")
  -- review L4: the game wins. Marked done while the game could not say; then the game's completed list answers and
  -- does not list it: the mark is overruled on the page, said so, and the chip clears it
  press("done")
  _G.C_QuestLog.GetAllCompletedQuestIDs = realAll
  NS.Game.invalidate()
  NS.Game.changed()
  W.open(pick)
  ok(NS.env().doneSrc == "game" and chips() == "goal=Set as goal,done=Clear my mark*", "L4: the game's list answered: Clear my mark ("
    .. chips() .. ")")
  ok(v.controls and tostring(v.controls.note):find("the game says it is not", 1, true), "L4: the page says so (" .. tostring(v.controls and v.controls.note) .. ")")
  ok(v.boxMark and v.boxMark.mark ~= "done", "L4: the page's state follows the game (" .. tostring(v.boxMark and v.boxMark.words) .. ")")
  press("done")
  ok(KoboldsCandleDB.chars[key].mark[pick] == nil, "L4: Clear my mark takes it off")
  W.open(840)
  ok(not chips():find("done=", 1, true), "a quest in the log: never Mark done (" .. chips() .. ")")
  -- a stand-in block of another file, between Starts at (30) and Turn in (40); the real blocks of other files
  -- (GraphBox's, since the wave C merge) are set aside for these checks and put back after them
  local realBlocks = {}
  for name, b in pairs(Sh.registry) do realBlocks[name] = b end
  for name in pairs(realBlocks) do Sh.registry[name] = nil end
  local paints, made = 0, nil
  ok(Sh.block("stand", { order = 35, title = "Stand-in block", paint = function(parent, id, env, w)
    paints = paints + 1
    made = made or parent:CreateFontString(nil, "OVERLAY")
    made:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    made:SetText("quest " .. tostring(id) .. ", " .. tostring(w) .. " wide")
    return 40
  end }), "QuestSheet.block registers a block")
  W.open(pick)
  local seq = {}
  for _, l in ipairs(v.layout or {}) do seq[#seq + 1] = l.kind == "block" and ("[" .. l.name .. "]") or tostring(l.text or l.kind) end
  local sj = table.concat(seq, ",")
  ok(sj:find("Starts at,[stand],Turn in", 1, true) ~= nil, "the block is drawn between Starts at and Turn in (" .. sj .. ")")
  local e = (v.blocks or {})[1]
  ok(e and e.name == "stand" and e.h == Sh.EXT_HEAD + 40 + 4 and paints == 1 and not e.folded, "its head and its 40 high body (" .. tostring(e and e.h) .. ")")
  W.paint()
  P:Paint(NS.State.scopes("box"))
  ok(paints >= 2, "its height is asked again on a repaint (" .. paints .. ")")
  -- QuestSheet.changed(): the block's height changed by itself; three calls, ONE re-lay on the next frame
  local bb, pb = P.counts.boxBuild, paints
  Sh.changed() Sh.changed() Sh.changed()
  ok(P.counts.boxBuild == bb and paints == pb, "QuestSheet.changed() waits for the next frame")
  client.run(0.05)
  ok(P.counts.boxBuild == bb + 1 and paints == pb + 1, "one re-lay for three calls, the height asked again ("
    .. (P.counts.boxBuild - bb) .. " builds, " .. (paints - pb) .. " paints)")
  client.run(0.05)
  ok(P.counts.boxBuild == bb + 1, "and nothing more on the frames after")
  -- review L7: a block that calls QuestSheet.changed() from its own paint: one more repaint, then refused (not every frame)
  local loopPaints = 0
  Sh.block("loopy", { order = 66, title = "Loopy block", paint = function()
    loopPaints = loopPaints + 1
    Sh.changed()
    return 10
  end })
  Sh.changed()
  for _ = 1, 10 do client.run(0.05) end
  local lp = loopPaints
  for _ = 1, 10 do client.run(0.05) end
  ok(lp >= 1 and lp <= 3 and loopPaints == lp, "L7: changed() from inside a paint: at most one more repaint, then quiet ("
    .. lp .. " paints over 20 frames)")
  ok(Sh.relay.refused >= 1, "L7: the call from inside the repaint it caused is refused (" .. Sh.relay.refused .. ")")
  local errsL = KoboldsCandleDB.collect and KoboldsCandleDB.collect.said and KoboldsCandleDB.collect.said["(errors)"]
  local seenL = false
  for _, l in ipairs(errsL and errsL.lines or {}) do if l:find("inside its own paint", 1, true) then seenL = true end end
  ok(seenL, "L7: kept through NS.caught")
  Sh.block("loopy", nil)
  W.open(pick)
  bb, pb = P.counts.boxBuild, paints
  -- a block registered while the page is open appears on the next paint
  Sh.block("late", { order = 65, title = "Late block", paint = function() return 20 end })
  Sh.changed()
  client.run(0.05)
  local late
  for _, x in ipairs(v.blocks or {}) do if x.name == "late" then late = x end end
  ok(late and late.h == Sh.EXT_HEAD + 20 + 4, "a block registered later is drawn on the next paint")
  Sh.block("late", nil)
  -- fold it with a click on its head
  local hit
  for _, b in ipairs(P.painter.hit) do
    local s = NS.Skin.state[b]
    if b:IsShown() and s and s.tip and s.tip[1] and s.tip[1].text == "Stand-in block" then hit = b end
  end
  ok(hit ~= nil, "the head is a click area")
  local before = paints
  hit:GetScript("OnClick")(hit, "LeftButton")
  e = (v.blocks or {})[1]
  ok(e and e.folded and e.h == Sh.EXT_HEAD and paints == before, "folded: the head alone, its paint not asked (" .. tostring(e and e.h) .. ")")
  Sh.folded.stand = nil
  -- a block whose paint raises is left out, the page still drawn, the error kept once
  Sh.block("bad", { order = 25, title = "Broken", paint = function() error("stand-in failure") end })
  W.open(pick)
  W.paint()
  P:Paint(NS.State.scopes("box"))
  local bad
  for _, x in ipairs(v.blocks or {}) do if x.name == "bad" then bad = x end end
  local errs = KoboldsCandleDB.collect and KoboldsCandleDB.collect.said and KoboldsCandleDB.collect.said["(errors)"]
  local n = 0
  for _, l in ipairs(errs and errs.lines or {}) do if l:find("stand-in failure", 1, true) then n = n + 1 end end
  ok(bad and bad.error and tostring(bad.error):find("stand-in failure", 1, true) and bad.h == 0, "the raising block is left out, its error kept")
  ok(n == 1, "the error is saved once, not on every paint (" .. n .. ")")
  ok(v.controls ~= nil and (v.blocks[2] or {}).name == "stand", "the rest of the page is drawn")
  Sh.block("bad", nil)
  Sh.block("stand", nil)
  W.open(pick)
  ok(#(v.blocks or {}) == 0, "taken away: no block")
  for name, b in pairs(realBlocks) do Sh.registry[name] = b end
  -- Pin on map is a chip of the kit
  ok(v.pins and v.pins[1] and v.pins[1].text == "Pin on map", "Pin on map under a place (" .. tostring(v.pins and #v.pins) .. ")")
  local pinChip
  for _, p in ipairs(P.painter.chip) do
    local s = NS.Skin.state[p.b]
    if p.b:IsShown() and s and s.fs and s.fs:GetText() == "Pin on map" then pinChip = p end
  end
  local pinLink = false
  for _, p in ipairs(P.painter.link) do if p.fs:IsShown() and p.fs:GetText() == "Pin on map" then pinLink = true end end
  ok(pinChip ~= nil and not pinLink, "it is a chip, not a link")
  pinChip.b:GetScript("OnClick")(pinChip.b, "LeftButton")
  ok(v.pins[1].text == "Remove pin" and v.pins[1].pinned == true, "a click pins it; the chip reads Remove pin")
  for _, p in ipairs(P.painter.chip) do
    local s = NS.Skin.state[p.b]
    if p.b:IsShown() and s and s.fs and s.fs:GetText() == "Remove pin" then p.b:GetScript("OnClick")(p.b, "LeftButton") break end
  end
  ok(v.pins[1].text == "Pin on map", "and a second click takes it off")
  ok(acted == 0, "no chip reached the game (track, share, abandon: " .. acted .. ")")
  W.back()
end

-- ---- no automation: the window's files call nothing that plays for the player -----------------------------------------
do
  local banned = { "AcceptQuest", "CompleteQuest", "GetQuestReward", "AbandonQuest", "SetAbandonQuest", "AddQuestWatch",
    "QuestLogPushQuest", "AddWaypoint", "SetSuperTrackedQuestID", "SelectAvailableQuest", "SelectActiveQuest" }
  for _, name in ipairs({ "Skin.lua", "Window.lua", "WindowEntry.lua", "State.lua", "Panel.lua", "QuestSheet.lua" }) do
    local h = assert(io.open(dir .. "/" .. name, "r"))
    local src = h:read("*a")
    h:close()
    for _, b in ipairs(banned) do check(not src:find(b, 1, true), name .. " never calls " .. b) end
    check(not src:find("goto ", 1, true) and not src:find("bit%.") , name .. ": no goto, no bit")
    -- no game font object is ever given to our text; the only game font objects named are the ones the font
    -- fallback READS a file from (Skin.FALLBACK_FONT_OBJECTS, read with GetFont, review R15)
    local named = 0
    for line in (src .. "\n"):gmatch("(.-)\n") do
      if line:find("GameFont", 1, true) and not line:find("FALLBACK_FONT_OBJECTS", 1, true) then named = named + 1 end
    end
    check(not src:find("SetFontObject", 1, true) and named == 0, name .. ": no game font object for our text (" .. named .. " lines)")
  end
end

-- M1-036: the owner, 2026-12-12: "clicking the map does not move to another map". Every click here goes through the
-- canvas's OWN scripts (OnEnter, OnMouseDown, OnUpdate, OnMouseUp) at a cursor place, as the game delivers it, not
-- through ClickAt: a right click goes up to the continent, a left click on another zone enters it and the list
-- follows, a left click on a zone map with no zone in it does nothing and says why on /candle view's "map clicks:" line.
do
  local NS = boot({ art = true })
  local W = NS.Window
  local function ok(c, n) return check(c, "map click (M1-036): " .. n) end
  pcall(client.slash, "look")
  local m = W.built().map
  local c = m.canvas
  local rects = { [1411] = { 0.55, 0.75, 0.40, 0.70 }, [1413] = { 0.30, 0.50, 0.40, 0.70 }, [1454] = { 0.60, 0.65, 0.42, 0.48 },
    [2524] = { 0.05, 0.10, 0.05, 0.10 } }
  local realRect = C_Map.GetMapRectOnMap
  C_Map.GetMapRectOnMap = function(id, top) local r = rects[id] if r and top == 1414 then return r[1], r[2], r[3], r[4] end return realRect(id, top) end
  local cur = { 0, 0 }
  local realCursor = rawget(_G, "GetCursorPosition")
  _G.GetCursorPosition = function() return cur[1], cur[2] end
  local function click(fx, fy, b)
    local s = c:GetEffectiveScale() or 1
    cur[1], cur[2] = (c:GetLeft() + fx * c.kW) * s, (c:GetTop() - fy * c.kH) * s
    c.scripts.OnEnter(c)
    c.scripts.OnMouseDown(c, b)
    if c.scripts.OnUpdate then c.scripts.OnUpdate(c, 0.02) end
    c.scripts.OnMouseUp(c, b)
    client.tick(0.5)
  end
  ok(m:Current() == 1411 and W.state.zone == "m1411", "the window opens on Durotar")
  click(0.5, 0.5, "RightButton")
  ok(m:Current() == 1414, "a right click goes up to Kalimdor (" .. tostring(m:Current()) .. ")")
  click(0.40, 0.55, "LeftButton")
  ok(m:Current() == 1413, "a left click on the Barrens enters it (" .. tostring(m:Current()) .. ")")
  ok(W.state.zone == "m1413", "and the list follows (" .. tostring(W.state.zone) .. ")")
  click(0.5, 0.5, "LeftButton")
  ok(m:Current() == 1413, "a left click on a zone map with no zone in it stays")
  local line = m:clickLine()
  ok(line:find("into map 1413", 1, true) ~= nil and line:find("no zone to click", 1, true) ~= nil,
    "the clicks are kept for /candle view (" .. line:sub(1, 80) .. "...)")
  C_Map.GetMapRectOnMap = realRect
  _G.GetCursorPosition = realCursor
end

io.stdout:write(string.format("window_mock: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
