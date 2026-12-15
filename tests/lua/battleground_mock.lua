-- The battlegrounds in Candle (ticket P2-040; review 2026-11-24: five changes had no test). The whole addon in .toc
-- order on the shared stand-in client with the real data, where the client's own Map table makes Alterac Valley,
-- Warsong Gulch and Arathi Basin "battleground": the Battlegrounds group of the counts, "Hide dungeons" in At my
-- level leaving them alone, the "Battleground entrance" mark, the word in search, and the fifth jump link of the
-- zone list.
--   luajit tests/lua/battleground_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, DB = NS.Window, NS.DB

local BG = { m1459 = "Alterac Valley", m1460 = "Warsong Gulch", m1461 = "Arathi Basin" }
local all = true
for k, name in pairs(BG) do
  local z = DB.zone(k)
  if not (z and z.kind == "battleground" and z.name == name) then all = false end
end
if not ok(all, "the data has the three battlegrounds, kind \"battleground\"") then t.done("battleground_mock") return end

-- 1. the counts: a Battlegrounds group of its own, holding the three and nothing else; none under another group
do
  local groups = NS.Counts.groups()
  local by, order = {}, {}
  for i, g in ipairs(groups) do by[g.name] = g order[g.name] = i end
  local g = by.Battlegrounds
  local keys = {}
  for _, k in ipairs(g and g.keys or {}) do keys[k] = true end
  ok(g and g.kind == "group" and #g.keys == 3 and keys.m1459 and keys.m1460 and keys.m1461,
    "counts: the Battlegrounds group holds the three battlegrounds (" .. tostring(g and #g.keys) .. ")")
  local stray = {}
  for _, name in ipairs({ "Dungeons", "Raids", "Unconfirmed dungeons", "Other" }) do
    for _, k in ipairs(by[name] and by[name].keys or {}) do if BG[k] then stray[#stray + 1] = k .. " in " .. name end end
  end
  ok(#stray == 0, "counts: no battleground is counted under another group: " .. table.concat(stray, ", "))
  -- 2026-12-13: the data no longer ships an unconfirmed dungeon or raid (the 14 not known in WoW Forever were left
  -- out, three raids opened), so there is no "Unconfirmed dungeons" group: Battlegrounds now come right after Raids.
  ok(order.Battlegrounds and order.Raids and order["Unconfirmed dungeons"] == nil and order.Battlegrounds == order.Raids + 1
    and (not order.Classes or order.Battlegrounds < order.Classes), "counts: Battlegrounds come right after Raids (no Unconfirmed dungeons group), before Classes")
end

-- 2. At my level: "Hide dungeons" hides a dungeon and leaves a battleground alone
do
  local LV = NS.LevelView
  local env = NS.Panel.env()
  local function some(key)
    local ids = {}
    for _, id in ipairs(DB.zone(key).quests or {}) do
      local q = DB.quest(id, env.side)
      if q and (not q.side or q.side == env.side) and #ids < 3 then ids[#ids + 1] = id end
    end
    return ids
  end
  -- a confirmed dungeon with quests for this side (the first the data lists)
  local DUN
  for _, k in ipairs(DB.zones()) do
    local z = DB.zone(k)
    if not DUN and z and z.kind == "dungeon" and z.group ~= "unconfirmed" and #some(k) > 0 then DUN = k end
  end
  local byZone = { m1460 = { ids = some("m1460") }, [DUN or "?"] = { ids = DUN and some(DUN) or {} } }
  if ok(#byZone.m1460.ids > 0 and DUN ~= nil, "level: Warsong Gulch and a dungeon (" .. tostring(DUN) .. ") have quests for this side") then
    local function rowsOf(hide)
      local m = LV.model(env, byZone, { mode = "all", hideDungeons = hide, open = {} }, false)
      local by = {}
      for _, r in ipairs(m.rows) do by[r.key] = r end
      return by, m
    end
    local by = rowsOf(false)
    ok(by.m1460 and by[DUN] and by.m1460.word == "Battleground" and by.m1460.dungeonish == false and by[DUN].dungeonish == true,
      "level: Warsong Gulch is a row called Battleground, not counted as a dungeon; the dungeon is")
    ok(by.m1460 and by.m1460.group == "Battlegrounds", "level: its group is Battlegrounds (" .. tostring(by.m1460 and by.m1460.group) .. ")")
    local by2, m2 = rowsOf(true)
    ok(by2[DUN] == nil and by2.m1460 ~= nil and m2.dungeonsHidden == 1,
      "level: \"Hide dungeons\" hides the dungeon and leaves Warsong Gulch (hidden " .. tostring(m2.dungeonsHidden) .. ")")
  end
end

-- 3. the map's places: a battleground's entrance from the data is marked "Battleground entrance"
do
  local P = NS.People
  local found
  for k in pairs(BG) do
    local e = DB.zone(k).entrance
    if type(e) == "table" and tonumber(e.map) then found = found or { key = k, map = tonumber(e.map) } end
  end
  if found then
    local hit
    for _, e in ipairs(P.entrances(found.map)) do if e.key == found.key then hit = e end end
    ok(hit and hit.kind == "battleground" and hit.name == BG[found.key], "places: the data's entrance of " .. BG[found.key] .. " is listed as a battleground's")
    local item
    for _, it in ipairs(P.mergePlaces({}, P.entrances(found.map))) do if it.name == BG[found.key] then item = it end end
    ok(item and item.kind == "entrance" and item.raid == false and item.tip[2].text == "Battleground entrance",
      "places: its mark says \"Battleground entrance\" (" .. tostring(item and item.tip[2].text) .. ")")
  else
    ok(true, "places: the data gives no battleground an entrance today (the words are checked below)")
  end
  local items = P.mergePlaces({}, { { name = "Warsong Gulch", x = 0.4, y = 0.5, kind = "battleground" },
    { name = "Molten Core", x = 0.1, y = 0.1, kind = "raid" }, { name = "The Deadmines", x = 0.2, y = 0.2, kind = "dungeon" } })
  local words = {}
  for _, it in ipairs(items) do words[it.name] = it.tip[2].text end
  ok(words["Warsong Gulch"] == "Battleground entrance" and words["Molten Core"] == "Raid entrance" and words["The Deadmines"] == "Dungeon entrance",
    "places: battleground, raid and dungeon entrances each get their own word")
end

-- 4. search: a battleground is called a battleground
do
  local SV = NS.SearchView
  local env = NS.Panel.env()
  local row = SV.zoneRow({ key = "m1460", kind = "battleground", name = "Warsong Gulch" }, env)
  ok(row and row.word == "battleground", "search: the zone row's word is \"battleground\" (" .. tostring(row and row.word) .. ")")
  local guard = 0
  while not SV.ready(env.side) and guard < 10000 do SV.step(env.side, 1e9) guard = guard + 1 end   -- the index, whole
  local res = SV.query("warsong gulch", env)
  local z
  for _, r in ipairs(type(res) == "table" and res.zones or {}) do if r.key == "m1460" then z = r end end
  if ok(z ~= nil, "search: \"warsong gulch\" finds the zone") then
    eq(SV.zoneRow(z, env).word, "battleground", "search: the zone found is called a battleground")
  end
end

-- 5. the zone list: the fifth jump link scrolls to the Battlegrounds heading
do
  W.toggle(true)
  client.run(0.1)
  local b = W.built()
  b.zoneB.scripts.OnClick(b.zoneB)
  client.run(0.05)
  ok(W.state.picker == true, "the zone list opens")
  ok(b.jumps[5] and b.jumps[5].text == "Battlegrounds" and b.jumps[5].group == "Battlegrounds", "the fifth jump link is Battlegrounds")
  local shown = table.concat(W.view.pickJumps or {}, ",")
  ok(shown:find("Battlegrounds", 1, true) ~= nil, "it is lit: the list has that heading (" .. shown .. ")")
  b.jumps[5].b.scripts.OnClick(b.jumps[5].b)
  client.run(0.05)
  local lines = W.view.pickLines or {}
  ok(lines[1] and lines[1].head == true and lines[1].text == "Battlegrounds" and lines[1].top == W.SIZE.pickTop,
    "a click on it scrolls the Battlegrounds heading to the top (" .. tostring(lines[1] and lines[1].text) .. ")")
  local under = {}
  for i = 2, 4 do under[#under + 1] = lines[i] and lines[i].key or "?" end
  table.sort(under)
  eq(table.concat(under, ","), "m1459,m1460,m1461", "the three battlegrounds are the lines under it")
end

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local elines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#elines == 0, "no error was caught: " .. tostring(elines[1]))

t.done("battleground_mock")
