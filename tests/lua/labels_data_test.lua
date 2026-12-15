-- tests/lua/labels_data_test.lua: Labels.of reads the quest's type tag as shipped (q.tag, a string from Wowhead
-- or the game) and the zone kinds the build gives instance zones (PLAN 3.4, 4.4; second wave, data2).
--   luajit tests/lua/labels_data_test.lua KoboldsCandle
-- Part 1 uses a stand-in NS.DB; part 2 the committed Data*.lua. Exits non-zero on a failure.

local ADDON = arg[1] or "KoboldsCandle"
local total, failed = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then failed = failed + 1; io.write("  FAIL ", msg, "\n") end
end

-- part 1: synthetic quests over a stand-in DB ------------------------------------------------------------------
KoboldsCandleNS = {}
local NS = KoboldsCandleNS
local ZONES = { mD = { kind = "dungeon" }, mR = { kind = "raid" }, mZ = { kind = "zone" },
  s22 = { kind = "category", group = "seasonal" }, s25 = { kind = "category", group = "pvp" } }
NS.DB = { zone = function(k) return ZONES[k] end, item = function() return nil end }
dofile(ADDON .. "/Labels.lua")
local L = NS.Labels

local function labels(q)
  q.id = q.id or 1
  q.objectives = q.objectives or {}
  q.starts = q.starts or { npc = {}, object = {}, item = {} }
  q.src = q.src or {}
  local out, by = L.of(q, "A"), {}
  for _, l in ipairs(out) do
    check(type(l.key) == "string" and type(l.text) == "string" and type(l.tip) == "string"
      and type(l.estimate) == "boolean", "label shape {key, text, tip, estimate}: " .. tostring(l.key))
    by[l.key] = (by[l.key] or 0) + 1
  end
  return out, by
end
local function only(by, key) return by[key] == 1 end

local out, by = labels({ home = "mD", tag = "raid", src = { tag = "wowhead" } })
check(by.raid == 1 and by.dungeon == nil, "tag raid in a dungeon zone: Raid, not Dungeon")
check(out[1].tip:find("Wowhead", 1, true) ~= nil, "the tip names Wowhead as the source")
_, by = labels({ home = "mZ", tag = "dungeon" })
check(only(by, "dungeon") and by.raid == nil, "tag dungeon in a plain zone: Dungeon")
_, by = labels({ home = "mR" })
check(only(by, "raid"), "no tag, raid zone: Raid")
_, by = labels({ home = "mD" })
check(only(by, "dungeon"), "no tag, dungeon zone: Dungeon")
_, by = labels({ home = "mZ", flags = 64 })
check(only(by, "raid"), "no tag, questFlags 64: Raid")
_, by = labels({ home = "mZ" })
check(by.raid == nil and by.dungeon == nil and by.elite == nil, "plain quest: none of them")

_, by = labels({ home = "mZ", tag = "elite" })
check(only(by, "elite"), "tag elite: Elite")
_, by = labels({ home = "mZ", tag = "ELITE" })
check(only(by, "elite"), "the tag is read case-blind")
out, by = labels({ home = "mZ", tag = "elite", elite = false, src = { tag = "wowhead", elite = "game" } })
check(by.elite == nil, "the game saying not elite beats Wowhead's tag")
out, by = labels({ home = "mZ", elite = true, src = { elite = "game" } })
check(only(by, "elite") and out[1].tip:find("game", 1, true) ~= nil, "q.elite true (the game): Elite")
out, by = labels({ home = "mZ", tag = "elite", src = { tag = "game" } })
check(only(by, "elite") and out[1].tip:find("your game", 1, true) ~= nil, "a tag read in game says so")
_, by = labels({ home = "mZ", tag = { elite = true, group = 5 } })
check(only(by, "elite") and only(by, "group"), "the older table form still works")

_, by = labels({ home = "mZ", tag = "pvp" })
check(only(by, "pvp"), "tag pvp: PvP")
_, by = labels({ home = "s25", sort = -25, tag = "pvp" })
check(only(by, "pvp"), "PvP category and tag pvp: one PvP")
_, by = labels({ home = "mZ", tag = "world event" })
check(only(by, "event"), "tag world event: World event")
_, by = labels({ home = "s22", sort = -22, tag = "world event" })
check(only(by, "seasonal") and by.event == nil, "a seasonal quest tagged world event: Seasonal only")

out, by = labels({ home = "mZ", groupSize = 3 })
local g
for _, l in ipairs(out) do if l.key == "group" then g = l end end
check(g and g.text == "Group (3)", "group size 3: Group (3)")
_, by = labels({ home = "mZ", groupSize = 1 })
check(by.group == nil, "group size 1: no Group label")
_, by = labels({ home = "mZ", tag = "legendary" })
check(by.raid == nil and by.dungeon == nil and by.elite == nil and by.pvp == nil, "a tag with no label adds nothing")
_, by = labels({ home = "mZ", tag = "dungeon", new = true, breadcrumbFor = 5, special = 1 })
check(only(by, "dungeon") and only(by, "new") and only(by, "breadcrumb") and only(by, "repeatable"),
  "the existing labels stay beside a tag")

-- part 2: the committed data (zone kinds by Wowhead's tag, labels on real quests) -------------------------------
KoboldsCandleNS = {}
NS = KoboldsCandleNS
assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load())   -- the data addon (Kobold DB)
for _, f in ipairs({ "DB.lua",
  "Labels.lua" }) do dofile(ADDON .. "/" .. f) end
local DB, Lb = NS.DB, NS.Labels
-- the kinds are the client's own (Map.InstanceType, kobold-db P2-040): Molten Core is a raid, Gnomeregan a dungeon
local KINDS = { m233 = "raid", m320 = "raid", m166 = "raid", m247 = "raid", m248 = "raid", m287 = "raid",
  m232 = "raid", m226 = "dungeon", m242 = "dungeon", m253 = "dungeon",
  m1459 = "battleground", m1460 = "battleground", m1461 = "battleground" }
for k, kind in pairs(KINDS) do
  local z = DB.zone(k)
  check(z and z.kind == kind, k .. " (" .. tostring(z and z.name) .. ") is " .. kind .. " (got " .. tostring(z and z.kind) .. ")")
end
local count, errs = {}, 0
for _, id in ipairs(DB.questIds()) do
  local ok, ls = pcall(Lb.of, DB.quest(id, "A"), "A")
  if not ok then errs = errs + 1 else
    for _, l in ipairs(ls) do count[l.key] = (count[l.key] or 0) + 1 end
  end
end
check(errs == 0, "Labels.of on every shipped quest without an error (" .. errs .. ")")
check((count.elite or 0) > 100, "Elite labels from the shipped tags (" .. tostring(count.elite) .. ")")
check((count.pvp or 0) > 50, "PvP labels from the shipped tags (" .. tostring(count.pvp) .. ")")
check((count.raid or 0) > 300 and (count.dungeon or 0) > 300, "Raid and Dungeon labels (" .. tostring(count.raid)
  .. ", " .. tostring(count.dungeon) .. ")")

print(string.format("labels_data_test: %d checks, %d failed", total, failed))
os.exit(failed == 0 and 0 or 1)
