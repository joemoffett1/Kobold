-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubtabmonsters_test.lua: the Monsters tab's logic (HubTabMonstersData.lua; notes/hub-tab-monsters.md):
-- the grid's arithmetic, the scroll in whole rows, the three orders, the levels and their colours, the rank, the quest
-- badge, the tooltip's lines, the foot line, what is kept between paints and the cost, on plain tables and then on
-- the shipped data (the shelf's own "mob" rows of Undercity, Western Plaguelands and The Barrens, for the Horde).
--   luajit tests/lua/hubtabmonsters_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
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
  say(("hubtabmonsters_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/HubTabMonstersData.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "SetCreature",
    "GetModelFileID", "SetScript", "OnUpdate", "NS.Game", "_G", "os.clock", "rawget", "debugprofilestop" }) do
    ok(not code:find(g, 1, true), "HubTabMonstersData.lua makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "HubTabMonstersData.lua: no goto, no bit")
end

-- the addon with every Kobold DB part, then this tab's two files (not in the .toc yet: the merger adds them)
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
local function has(name) for _, x in ipairs(files) do if x == name then return true end end return false end
if not has("HubTabMonstersData.lua") then files[#files + 1] = "HubTabMonstersData.lua" end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why = client.kdb.load(true)
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local D = NS.HubTabMonstersData
if not ok(type(D) == "table", "HubTabMonstersData is loaded") then finish() end

-- 2. the grid ----------------------------------------------------------------------------------------------------------
do
  local L = D.layout(900, 218)
  eq(L.cols, 7, "900 x 218: seven columns (the prototype's)")
  eq(L.rows, 3, "900 x 218: three whole rows")
  ok(L.tileW >= 112 and L.tileW <= 130, "900 x 218: a tile about 126 wide (" .. L.tileW .. ")")
  ok(L.tileH >= D.SIZE.tileMin and L.tileH <= 64, "900 x 218: a tile about 64 tall (" .. L.tileH .. ")")
  ok(L.x0 + L.cols * L.stepX - D.SIZE.gap <= 900 - D.SIZE.padX + 1, "900: the last column ends inside the box")
  ok(D.SIZE.bar + D.SIZE.top + L.rows * L.stepY - D.SIZE.gap <= 218, "218: the last row ends inside the box")
  eq(L.visible, 21, "900 x 218: 21 tiles at once")
  local S = D.layout(738, 152)
  eq(S.cols, 6, "738 x 152: six columns")
  eq(S.rows, 2, "738 x 152: two whole rows")
  ok(D.SIZE.bar + D.SIZE.top + S.rows * S.stepY - D.SIZE.gap <= 152, "152: the last row ends inside the box")
  eq(S.visible, 12, "738 x 152: 12 tiles at once")
  local B = D.layout(2400, 1200)
  ok(B.visible <= D.SIZE.max, "a huge box: never more than SIZE.max tiles (" .. B.visible .. ")")
  local W = D.layout(6000, 152)               -- one row wider than the cap: columns are given up
  local used = 2 * D.SIZE.padX + W.cols * W.tileW + (W.cols - 1) * D.SIZE.gap
  ok(W.cols * W.rows <= D.SIZE.max and used <= 6000 and used > 6000 - W.cols - D.SIZE.gap, "a very wide box: the fewer columns share the whole width (" .. used .. " of 6000)")
  eq(D.layout(738, 40).rows, 0, "a box with room for the bar alone: no row")
  -- the scroll
  local W = D.window(70, L, 0, "a note")
  eq(W.totalRows, 10, "70 tiles in seven columns: ten rows")
  eq(W.shownRows, 3, "three shown")
  eq(W.noteRow, nil, "the note is not in view at the top")
  W = D.window(70, L, 999, "a note")
  ok(W.first == W.maxFirst and W.noteRow ~= nil, "scrolled to the end: the note under the last row (first " .. W.first .. ")")
  eq(D.window(70, L, -5, nil).first, 0, "the scroll never goes above the first row")
  W = D.window(2, L, 0, "note")
  ok(W.shownRows == 1 and W.noteRow == 1 and W.maxFirst == 0, "two monsters: one row, the note under it, no scroll")
  W = D.window(12, S, 0, "note")
  ok(W.maxFirst == 1, "12 tiles filling 738 x 152: one more step shows the note (" .. W.maxFirst .. ")")
end

-- 3. plain rows: levels, colours, rank, orders, badge, tooltip, foot ----------------------------------------------------
local function row(id, name, lo, hi, extra)
  local r = { id = id, kind = "creature", name = name, minLevel = lo, maxLevel = hi, points = 10 }
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
do
  eq(D.levelText(row(1, "a", 50, 51)), "50-51", "a level range")
  eq(D.levelText(row(1, "a", 52, 52)), "52", "one level")
  eq(D.levelText({ id = 1, seen = { 30, 32, 4 } }), "30-32", "no data level: the levels counted in Forever")
  eq(D.levelText({ id = 1 }), nil, "no level at all: nil")
  local env = { level = 50, trivial = 8 }
  eq(D.levelColour(row(1, "a", 50, 51), env), "yellow", "1 above: yellow")
  eq(D.levelColour(row(1, "a", 52, 53), env), "orange", "3 above: orange")
  eq(D.levelColour(row(1, "a", 55, 56), env), "red", "5 or more above: red")
  eq(D.levelColour(row(1, "a", 44, 45), env), "green", "5 under: green")
  eq(D.levelColour(row(1, "a", 38, 40), env), "grey", "under the grey range: grey")
  eq(D.levelColour(row(1, "a", 38, 40), {}), nil, "no character level: no colour")
  eq(D.RANK[1].word .. D.RANK[1].edge, "ELITEgold", "rank 1: elite, gold edge")
  eq(D.RANK[4].word .. D.RANK[4].edge, "RAREsilver", "rank 4: rare, silver edge")

  D.reset()
  eq(D.order(), "quest", "the default order: your quests first")
  ok(D.setOrder("level") == true and D.order() == "level", "By level is chosen")
  ok(D.setOrder("level") == false, "the same order again: nothing")
  ok(D.setOrder("nonsense") == false and D.order() == "level", "an unknown order is refused")
  D.reset()

  local rows = { row(11, "Zeta", 40, 41), row(12, "Alpha", 55, 56, { rank = 1 }), row(13, "Beta", 45, 46),
    row(14, "Gamma", 50, 50, { rank = 4 }), row(15, "Delta", nil, nil) }
  local needs = { [13] = { text = "4/15", done = false, quests = {}, open = 1 },
    [14] = { text = "8/8", done = true, quests = {}, open = 0 } }
  local list = D.tiles(rows, env, "quest", needs)
  eq(list[1].id, 13, "your quests first: the open need first")
  eq(list[2].id, 14, "then the finished need")
  eq(list[3].id, 11, "then the rest by level (40 before 55)")
  eq(list[#list].id, 15, "no level: last")
  eq(list[1].countText, "\195\15110", "the spawn count \"x10\"")
  eq(list[2].rank and list[2].rank.word, "RARE", "the rare's rank on its tile")
  list = D.tiles(rows, env, "level", needs)
  eq(list[1].id, 11, "by level: 40 first, needs or not")
  -- by kind: stand-in kinds
  local realCp = NS.WikiData.cp
  NS.WikiData.cp = function(what, id)
    if what ~= "kind" then return realCp(what, id) end
    local k = { [11] = { type = "Beast", family = "Wolf" }, [12] = { type = "Undead" }, [13] = { type = "Humanoid" },
      [14] = { type = "Undead", type_mark = "~" }, [15] = { type = "Not specified" } }
    return k[id]
  end
  D.forgetKinds()
  local info
  list, info = D.tiles(rows, env, "kind", needs)
  eq(list[1].kind, "Humanoid", "by kind: Humanoid first (KIND_ORDER)")
  eq(list[2].kind, "Beast", "then Beast")
  eq(list[3].kind, "Undead", "then Undead")
  eq(list[#list].kind, D.OTHER, "\"Not specified\": Other, last")
  eq(#list, 5, "by kind is one flow: no heading tiles")
  eq(D.kindLine(info), "Humanoid 1 \194\183 Beast 1 \194\183 Undead 2 \194\183 Other 1", "the kinds on the key line")
  eq(D.kindOf(11).key, "Beast/Wolf", "a beast's family is its icon key")
  eq(D.kindOf(14).mark, "~", "the original game's kind keeps its ~")
  -- the kinds are read once per creature, and a slice reads at most KIND_SLICE
  D.forgetKinds()
  local many = {}
  for i = 1, 100 do many[i] = row(1000 + i, "m" .. i, 10, 10) end
  local r0 = D.stats.kindReads
  ok(D.kindStep(many) == true, "a slice of 100 unread kinds leaves some")
  eq(D.stats.kindReads - r0, D.KIND_SLICE, "one slice reads KIND_SLICE kinds")
  local steps = 1
  while D.kindStep(many) do steps = steps + 1 end
  eq(D.stats.kindReads - r0, 100, "every kind read once")
  ok(D.kindsReady(many), "and then the kinds are ready")
  r0 = D.stats.kindReads
  D.kindOf(1001) D.kindStep(many)
  eq(D.stats.kindReads - r0, 0, "a kind read is not read again")
  NS.WikiData.cp = realCp
  D.forgetKinds()

  -- the tooltip
  local t = D.tiles({ row(12, "Alpha", 55, 56, { rank = 1, guess = true }) }, env, "level",
    { [12] = { text = "4/15", done = false, open = 1, quests = { { quest = 1, name = "Kill Them", text = "4/15" },
      { quest = 2, name = "Bags of Loot", via = "a fang", need = 8, done = false } } } })[1]
  local tip = D.tip(t)
  eq(tip[1].text, "Alpha", "the tooltip: the whole name first")
  eq(tip[2].text, "Level 55-56 elite", "the level and the rank")
  eq(tip[2].colour, "red", "in the level's colour")
  local joined = {}
  for _, l in ipairs(tip) do joined[#joined + 1] = l.text end
  joined = table.concat(joined, " | ")
  ok(joined:find("Needed for Kill Them: 4/15", 1, true), "the held quest and the count (" .. joined .. ")")
  ok(joined:find("Needed for Bags of Loot: drops a fang (8)", 1, true), "an item it drops, the need with no count (never ?/8)")
  ok(joined:find(D.GUESS, 1, true), "a guessed monster says so")
  ok(joined:find("10 places on this map", 1, true), "how many places")
  eq(tip[#tip].text, D.CLICK, "the last line: what a click does")
end

eq(D.countText({ have = 4, need = 15 }), "4/15", "the badge's count: have / need")
eq(D.countText({ need = 8 }), nil, "no count of the game's or the bags': no text (never ?/8)")
eq(D.countText({ have = 3 }), "3", "a count with no need: the count")

-- 4. the badge from a real held quest ------------------------------------------------------------------------------------
do
  -- a real quest with a kill objective, and a real one with an item a creature drops
  local kill, killNpc, loot, lootNpc
  local ids = NS.DB.questIds()
  for _, q in ipairs(ids) do
    local rec = NS.DB.quest(q, "H")
    for _, o in ipairs(type(rec) == "table" and type(rec.objectives) == "table" and rec.objectives or {}) do
      if type(o) == "table" and o.kind == "npc" and not kill then kill, killNpc = q, o.id end
      if type(o) == "table" and o.kind == "item" and not loot then
        local it = NS.DB.item(o.id, "H")
        if type(it) == "table" and type(it.drops) == "table" and it.drops[1] then loot, lootNpc = q, it.drops[1] end
      end
    end
    if kill and loot then break end
  end
  ok(kill and loot, "found a real kill quest (" .. tostring(kill) .. ") and a real loot quest (" .. tostring(loot) .. ")")
  if kill and loot then
    local have = 3
    local env = { side = "H", level = 30, log = { [kill] = true, [loot] = true },
      objectives = function(qid)
        local rec = NS.DB.quest(qid, "H")
        local out = {}
        for _, o in ipairs(rec.objectives) do
          local nm = (o.kind == "npc" and (NS.DB.npc(o.id, "H") or {}).name) or (o.kind == "item" and (NS.DB.item(o.id, "H") or {}).name) or "x"
          out[#out + 1] = { type = o.kind == "item" and "item" or "monster", text = nm .. ": " .. have .. "/" .. tostring(o.n),
            have = have, need = tonumber(o.n) or 1, finished = have >= (tonumber(o.n) or 1) }
        end
        return out
      end }
    local rows = { row(killNpc, "the kill", 20, 21), row(lootNpc, "the loot", 20, 21), row(1, "nobody needs me", 20, 21) }
    local needs = D.needs(env, rows)
    ok(needs[killNpc] ~= nil, "a kill objective's creature has a badge")
    ok(needs[killNpc] and needs[killNpc].text and needs[killNpc].text:match("^3/%d+$"), "with the player's own count (" .. tostring(needs[killNpc] and needs[killNpc].text) .. ")")
    -- a kill later (seen in game 2026-12-14: a map hover kept 0 / 8): nothing forgotten, the next read has the new count
    do
      local _, sig1 = D.needs(env, rows)
      have = 5
      local again, sig2 = D.needs(env, rows)
      ok(again[killNpc] and again[killNpc].text and again[killNpc].text:match("^5/%d+$"),
        "a kill later, nothing forgotten: the badge's new count (" .. tostring(again[killNpc] and again[killNpc].text) .. ")")
      ok(sig1 ~= sig2, "and a new signature: the tiles are made again (D.tilesFor)")
      have = 3
    end
    ok(needs[lootNpc] ~= nil, "a creature that drops an item objective has a badge")
    eq(needs[1], nil, "a creature no held quest needs has none")
    -- finished: green (done), sorted after the open needs
    have = 999
    D.forget()
    needs = D.needs(env, rows)
    ok(needs[killNpc] and needs[killNpc].done == true, "the objective finished: done (drawn green)")
    -- ready to hand in: done too
    have = 0
    env.log[kill] = "ready"
    D.forget()
    needs = D.needs(env, rows)
    ok(needs[killNpc] and needs[killNpc].done == true, "the quest ready to hand in: done")
    -- no count from the game: no "?/n"
    env.log[kill] = true
    env.objectives = nil
    D.forget()
    needs = D.needs(env, rows)
    ok(needs[killNpc] and needs[killNpc].text == nil, "no count from the game: no count on the badge (never ?/n)")
    -- the quest leaves the log: the badge goes
    env.log = { [loot] = true }
    D.forget()
    needs = D.needs(env, rows)
    eq(needs[killNpc], nil, "the quest left the log: no badge")
    -- the index is built again only when the log holds other quests
    local b0 = D.stats.indexBuilds
    D.needs(env, rows) D.needs(env, rows)
    eq(D.stats.indexBuilds, b0, "the same log: the index is not built again")
  end
end

-- 5. the shipped data: the shelf's own rows ---------------------------------------------------------------------------
local function modelOf(zone, env)
  local H = NS.HubShelfData
  H.forget()
  local st = { zone = zone }
  local m = H.model(st, env, "mob")
  local steps, most = 0, 0
  while m.ready == false and steps < 500 do
    H.step()
    steps = steps + 1
    m = H.model(st, env, "mob")
  end
  return m, steps
end
do
  local env = { side = "H", level = 53, trivial = 8, log = {} }
  for _, z in ipairs({ { "m1458", "Undercity" }, { "m1422", "Western Plaguelands" }, { "m1413", "The Barrens" } }) do
    local m, steps = modelOf(z[1], env)
    ok(m.ready ~= false and m.tab == "mob", z[2] .. ": the shelf's Monsters rows are read (" .. steps .. " steps)")
    D.reset()
    D.forget()
    local b0 = D.stats.builds
    local list, info = D.tilesFor(m, env)
    eq(#list, #m.rows, z[2] .. ": one tile per row of the shelf, none added, none dropped")
    D.tilesFor(m, env)
    eq(D.stats.builds - b0, 1, z[2] .. ": a second paint with nothing changed builds nothing")
    local seen, okKeys = {}, true
    for _, t in ipairs(list) do if seen[t.key] then okKeys = false end seen[t.key] = true end
    ok(okKeys, z[2] .. ": every tile's key is its own")
    -- By kind: the kinds a slice at a time
    D.setOrder("kind")
    D.forgetKinds()
    local r0, slices, worst = D.stats.kindReads, 0, 0
    while true do
      local before = D.stats.kindReads
      local more = D.kindStep(m.rows)
      slices = slices + 1
      worst = math.max(worst, D.stats.kindReads - before)
      if not more then break end
    end
    ok(worst <= D.KIND_SLICE, z[2] .. ": no slice reads more than KIND_SLICE kinds (" .. worst .. ")")
    local kl, ki = D.tilesFor(m, env)
    eq(#kl, #m.rows, z[2] .. ": By kind shows every monster")
    local k0 = D.stats.kindReads
    D.tilesFor(m, env)
    eq(D.stats.kindReads - k0, 0, z[2] .. ": By kind's second paint reads no kind")
    local foot = D.foot(m, list, D.layout(900, 218), env)
    say(("  %s (Horde): %d monsters, %d kinds (%s), kind slices %d, foot: %s"):format(z[2], #list,
      #(ki.kinds or {}), tostring(D.kindLine(ki)), slices, tostring(foot)))
    if z[2] == "Undercity" then
      ok(#list <= 4, "Undercity: only a few monsters for the Horde (" .. #list .. ")")
      ok(foot and foot:find("Nothing else to fight in Undercity.", 1, true), "Undercity: the foot says there is nothing else to fight")
      ok(foot and foot:find("people are under NPCs.", 1, true), "and where the city's people are")
    end
    if z[2] == "The Barrens" then ok(#list > 100, "The Barrens: the worst zone's monsters (" .. #list .. ")") end
    D.reset()
  end
end

finish()
