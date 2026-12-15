-- needs: kobold-db
-- The kept collectors record exactly what they did before the removal of M1-055 (2026-12-13): the whole addon in .toc
-- order replays one made-up session (login, a quest window, accept, progress, reward, turn in, a gossip and a greeting
-- window, a new explored piece, a walk into the next zone, the flight map, a level up, a few player commands, log out)
-- and the saved table is compared byte for byte with kept_replay_expect.lua, which the same replay wrote on the addon
-- as it was BEFORE the removal. Left out of the comparison: only the keys the removal took away (collect.edges,
-- collect.trails, collect.survey, collect.look, collect.wikiProbe, settings.collectChat).
--   luajit tests/lua/kept_replay_mock.lua KoboldsCandle
--   KEPT_REPLAY_WRITE=<file> luajit tests/lua/kept_replay_mock.lua <addon dir>   writes the dump instead of comparing
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = (arg[1] or (here .. "../../KoboldsCandle")):gsub("[/\\]$", "")
local t = client.checker()

local T0 = 1700000000
local LEFT_OUT = { ["collect.edges"] = true, ["collect.trails"] = true, ["collect.survey"] = true,
  ["collect.look"] = true, ["collect.wikiProbe"] = true, ["settings.collectChat"] = true }

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

-- the session
client.install()
client.now = T0
KoboldsCandleDB = nil
client.load(dir, files)
client.login()
client.tick(5)
local S = client.state

S.npc = { guid = client.guid("Creature", 3143), name = "Gornek" }
S.window = { id = 788, title = "Cutting Teeth", text = "Kill the boars.", objective = "Kill 10 Mottled Boars.", xp = 170,
  money = 35, rewards = { { 6948, 1, "Hearthstone" } }, choices = { { 2, 1, "A" }, { 3, 2, "B" } } }
client.fire("QUEST_DETAIL", 0)
client.fire("QUEST_ACCEPTED", 788)
client.tick(4)
client.now = T0 + 95
S.npc = { guid = client.guid("Creature", 3145), name = "Zureetha Fargaze" }
S.window = { id = 788, title = "Cutting Teeth" }
client.fire("QUEST_PROGRESS")
client.fire("QUEST_COMPLETE")
S.npc = nil
client.fire("QUEST_TURNED_IN", 788, 170, 35)
client.tick(4)

client.now = T0 + 200
S.window = nil
S.npc = { guid = client.guid("Creature", 3144), name = "Eitrigg" }
S.gossip.available = { { title = "Sharptalon's Claw", questLevel = 30, isTrivial = false, frequency = 0,
  repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 2 },
  { title = "A Quest Nobody Listed", questLevel = 14, isTrivial = false, frequency = 0, repeatable = false,
    isComplete = false, isLegendary = false, isIgnored = false, questID = 99001 } }
S.gossip.active = { { title = "Conscript of the Horde", questLevel = 10, isTrivial = false, frequency = 0,
  repeatable = false, isComplete = false, isLegendary = false, isIgnored = false, questID = 840 } }
client.fire("GOSSIP_SHOW", nil)
client.now = T0 + 300
S.npc = { guid = client.guid("GameObject", 123), name = "Wanted Poster" }
S.greeting = { available = { { id = 99002, title = "Wanted: Somebody" } }, active = { { id = 842, title = "Crossroads Conscription" } } }
client.fire("QUEST_GREETING")
S.npc = nil

S.explored[1411][2] = { textureWidth = 128, textureHeight = 256, offsetX = 0, offsetY = 300, isShownByMouseOver = false,
  fileDataIDs = { 270400 } }
client.fire("ZONE_CHANGED")
client.tick(3)
client.tick(10)
S.map = 1413
client.fire("ZONE_CHANGED_NEW_AREA")
client.tick(3)
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
client.tick(3)
S.taxiMap = 1414
client.fire("TAXIMAP_OPENED", 1)
S.player.level = 13
client.fire("PLAYER_LEVEL_UP", 13)
client.fire("QUEST_LOG_UPDATE")
client.tick(5)
for _, cmd in ipairs({ "quest 788", "zone", "count", "chain 788", "goal 788" }) do pcall(client.slash, cmd) end
client.tick(5)
client.fire("PLAYER_LOGOUT")

-- the dump: every key sorted, numbers exact, the removed keys left out
local function key(k) return type(k) == "number" and ("[" .. string.format("%.17g", k) .. "]") or ("." .. tostring(k)) end
local function lt(a, b)
  if type(a) ~= type(b) then return type(a) < type(b) end
  if type(a) == "number" or type(a) == "string" then return a < b end
  return tostring(a) < tostring(b)
end
local out = {}
local function dump(v, path, name)
  if LEFT_OUT[name] then return end
  if type(v) == "table" then
    local ks = {}
    for k in pairs(v) do
      if not LEFT_OUT[(name and (name .. ".") or "") .. tostring(k)] then ks[#ks + 1] = k end
    end
    table.sort(ks, lt)
    out[#out + 1] = path .. " = {" .. #ks .. "}"
    for _, k in ipairs(ks) do
      dump(v[k], path .. key(k), (name and (name .. ".") or "") .. tostring(k))
    end
  elseif type(v) == "number" then
    out[#out + 1] = path .. " = " .. string.format("%.17g", v)
  else
    out[#out + 1] = path .. " = " .. type(v) .. ":" .. tostring(v)
  end
end
local db = KoboldsCandleDB
local top = {}
for k in pairs(db) do top[#top + 1] = k end
table.sort(top, lt)
for _, k in ipairs(top) do dump(db[k], key(k), tostring(k)) end
local text = table.concat(out, "\n")

local write = os.getenv("KEPT_REPLAY_WRITE")
if write and write ~= "" then
  local h = assert(io.open(write, "wb"))
  h:write("-- written by tests/lua/kept_replay_mock.lua on the addon BEFORE the removal of M1-055 (2026-12-13)\nreturn [==[\n",
    text, "\n]==]\n")
  h:close()
  print("kept_replay_mock: wrote " .. #out .. " lines to " .. write)
  os.exit(0)
end

local want = dofile(here .. "kept_replay_expect.lua")
want = want:gsub("\r", ""):gsub("\n$", "")
t.ok(#out > 100, "the session recorded something (" .. #out .. " lines)")
t.ok(db.collect and next(db.collect.quests or {}) ~= nil and #(db.collect.turnins or {}) > 0 and #(db.collect.offers or {}) > 0,
  "quests, turn-ins and offers were recorded")
t.ok(type(db.chars) == "table" and next(db.chars) ~= nil, "the character's record was written")
if text ~= want then
  local a, b = {}, {}
  for l in (text .. "\n"):gmatch("(.-)\n") do a[#a + 1] = l end
  for l in (want .. "\n"):gmatch("(.-)\n") do b[#b + 1] = l end
  for i = 1, math.max(#a, #b) do
    if a[i] ~= b[i] then
      print("first difference at line " .. i .. ":\n  now:    " .. tostring(a[i]) .. "\n  before: " .. tostring(b[i]))
      break
    end
  end
end
t.ok(text == want, "the kept saved tables are byte for byte what the addon wrote before the removal (" .. #out .. " lines)")
t.done("kept_replay_mock")
