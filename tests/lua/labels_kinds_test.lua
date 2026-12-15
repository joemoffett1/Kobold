-- tests/lua/labels_kinds_test.lua: the labels added by the data rework of 2026-11-17 (notes/data3.md, PLAN 4.4):
-- objective types (one label per kind of objective a quest has), "Ends in another zone" (q.endsIn) and "Returns"
-- (q.returns), the last two baked by tools/make_data.py from where the givers stand.
--   luajit tests/lua/labels_kinds_test.lua KoboldsCandle
-- Part 1 uses a stand-in NS.DB and made-up quests; part 2 the committed Data*.lua (and prints the counts).
-- Exits non-zero on a failure.

local ADDON = arg[1] or "KoboldsCandle"
local total, failed = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then failed = failed + 1; io.write("  FAIL ", msg, "\n") end
end

-- part 1: made-up quests over a stand-in DB ----------------------------------------------------------------------
KoboldsCandleNS = {}
local NS = KoboldsCandleNS
local ZONES = { mZ = { kind = "zone", name = "Plainland" }, m77 = { kind = "zone", name = "Farland", map = 77 } }
NS.DB = { zone = function(k) return ZONES[k] end, item = function() return nil end }
dofile(ADDON .. "/Labels.lua")
local L = NS.Labels

local function labels(q)
  q.id = q.id or 1
  q.home = q.home or "mZ"
  q.objectives = q.objectives or {}
  q.starts = q.starts or { npc = { 1 }, object = {}, item = {} }
  q.src = q.src or {}
  local out, by, at = L.of(q, "A"), {}, {}
  for i, l in ipairs(out) do
    check(type(l.key) == "string" and type(l.text) == "string" and type(l.tip) == "string" and #l.tip > 10
      and type(l.estimate) == "boolean" and (l.group == nil or l.group == "objective"),
      "label shape {key, text, tip, estimate, group}: " .. tostring(l.key))
    by[l.key] = l
    at[l.key] = i
  end
  return out, by, at
end
local function keys(by)
  local t = {}
  for k in pairs(by) do t[#t + 1] = k end
  table.sort(t)
  return table.concat(t, ",")
end

-- one label per kind of objective
local KIND = { npc = "kill", credit = "kill", item = "collect", object = "useobject", area = "explore", rep = "standing",
  spell = "cast" }
for kind, key in pairs(KIND) do
  local _, by = labels({ objectives = { { kind = kind, id = 5, text = kind == "area" and "Scout the camp" or nil } } })
  check(keys(by) == key, "a quest with one " .. kind .. " objective: " .. key .. " alone (" .. keys(by) .. ")")
  check(by[key] and by[key].group == "objective" and by[key].estimate == false, key .. " is an objective label, not a guess")
end
local out, by = labels({ objectives = { { kind = "npc", id = 1 }, { kind = "npc", id = 2 }, { kind = "credit", id = 3 },
  { kind = "item", id = 4 }, { kind = "item", id = 5 } } })
check(keys(by) == "collect,kill" and #out == 2, "several objectives of a kind give the label once (" .. keys(by) .. ")")
check(out[1].key == "kill" and out[2].key == "collect", "in the order of Labels.OBJECTIVE")
check(L.text(out) == "Kill, Collect", "as text: " .. L.text(out))
out, by = labels({ objectives = { { kind = "item", id = 4 }, { kind = "object", id = 9 }, { kind = "area", text = "Find the cave" },
  { kind = "rep", id = 87, n = 3000 }, { kind = "spell", id = 7 }, { kind = "npc", id = 1 } } })
check(keys(by) == "cast,collect,explore,kill,standing,useobject", "every kind at once (" .. keys(by) .. ")")
check(by.explore.text == "Explore or event" and by.useobject.text == "Use an object" and by.standing.text == "Reach a standing"
  and by.cast.text == "Cast a spell", "their plain names")
-- an escort is the Escort label's (by the text), not Explore
out, by = labels({ objectives = { { kind = "area", text = "Escort the prisoner to the gate" } } })
check(keys(by) == "escort" and by.escort.estimate == true and by.escort.group == "objective",
  "an area objective that is an escort: Escort only (" .. keys(by) .. ")")
-- no objective at all: Talk to, or Deliver when the quest hands over an item
out, by = labels({})
check(keys(by) == "talk" and by.talk.estimate == false and by.talk.text == "Talk to", "no objective: Talk to (" .. keys(by) .. ")")
out, by = labels({ sourceItem = 6635 })
check(keys(by) == "deliver" and by.deliver.estimate == false, "no objective and an item handed over: Deliver (" .. keys(by) .. ")")
out, by = labels({ new = true })
check(by.talk and by.talk.estimate == true and by.talk.tip:find("guess", 1, true) ~= nil and by.new ~= nil,
  "a new quest with no objective recorded: Talk to as a guess")
check(L.text(out):find("~Talk to", 1, true) ~= nil, "... shown with ~: " .. L.text(out))
out, by = labels({ new = true, objectives = { { kind = "npc", id = 1 } } })
check(by.kill and by.kill.estimate == false, "a new quest WITH an objective: not a guess")
out, by = labels({ sourceItem = 5, objectives = { { kind = "item", id = 5 } } })
check(by.deliver == nil and by.talk == nil and by.collect ~= nil, "Deliver and Talk to only without any objective")
-- the objective labels come after the type labels
local at
out, by, at = labels({ tag = "elite", new = true, special = 1, objectives = { { kind = "npc", id = 1 } } })
check(at.elite < at.kill and at.repeatable < at.kill and at.new < at.kill, "objective labels come last: " .. L.text(out))
-- reputation a quest gives or needs is NOT a label (owner's decision)
out, by = labels({ repReward = { { 76, 250 } }, minRep = { 76, 3000 }, objectives = { { kind = "npc", id = 1 } } })
check(by.standing == nil and keys(by) == "kill", "reputation given or needed adds no label (" .. keys(by) .. ")")
-- Labels.objectiveTypes and the list a query can offer
local types, guess = L.objectiveTypes({ objectives = { { kind = "item", id = 1 }, { kind = "npc", id = 2 } } })
check(types.kill and types.collect and not types.talk and guess == false, "Labels.objectiveTypes: a set of keys")
types, guess = L.objectiveTypes({ new = true })
check(types.talk and guess == true, "... and whether it is a guess")
check(L.objectiveTypes({ objectives = 5 }).talk == true, "a broken objectives field reads as none")
local seen = {}
for _, t in ipairs(L.OBJECTIVE) do
  check(type(t.key) == "string" and type(t.text) == "string" and type(t.tip) == "string" and not seen[t.key], "Labels.OBJECTIVE entry " .. tostring(t.key))
  seen[t.key] = true
end
check(#L.OBJECTIVE == 8 and seen.kill and seen.collect and seen.useobject and seen.explore and seen.standing and seen.cast
  and seen.deliver and seen.talk, "Labels.OBJECTIVE lists the eight keys")

-- Ends in another zone
out, by = labels({ endsIn = 77, objectives = { { kind = "npc", id = 1 } } })
check(by.elsewhere and by.elsewhere.text == "Ends in Farland" and by.elsewhere.estimate == false and by.elsewhere.group == nil,
  "endsIn a map with a zone: Ends in <zone>")
check(by.elsewhere.tip:find("Farland", 1, true) ~= nil, "... and the tip names it")
out, by = labels({ endsIn = 999, objectives = { { kind = "npc", id = 1 } } })
check(by.elsewhere and by.elsewhere.text == "Ends in another zone", "endsIn a map with no zone record: Ends in another zone")
out, by = labels({ objectives = { { kind = "npc", id = 1 } } })
check(by.elsewhere == nil and by.returns == nil, "neither field: neither label")
-- Returns
out, by, at = labels({ returns = true, endsIn = 77, objectives = { { kind = "npc", id = 1 } } })
check(by.returns and by.returns.text == "Returns" and by.returns.estimate == false and by.returns.tip:find("back", 1, true) ~= nil,
  "returns = true: Returns")
check(at.elsewhere < at.returns and at.returns < at.kill, "Ends in, Returns, then the objective types: " .. L.text(out))
out, by = labels({ returns = 1 })
check(by.returns == nil, "only true counts")

-- part 2: the committed data -------------------------------------------------------------------------------------
KoboldsCandleNS = {}
NS = KoboldsCandleNS
assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load())   -- the data addon (Kobold DB)
for _, f in ipairs({ "DB.lua",
  "Labels.lua" }) do dofile(ADDON .. "/" .. f) end
local DB, Lb = NS.DB, NS.Labels
local ORDER = { "kill", "collect", "useobject", "explore", "standing", "cast", "deliver", "talk", "escort", "elsewhere", "returns" }
for _, side in ipairs({ "A", "H" }) do
  local count, guess, errs, none, view = {}, {}, 0, 0, 0
  for _, id in ipairs(DB.questIds()) do
    local q = DB.quest(id, side)
    if q.side == nil or q.side == side then
      view = view + 1
      local ok, ls = pcall(Lb.of, q, side)
      if not ok then errs = errs + 1 else
        local any = false
        for _, l in ipairs(ls) do
          count[l.key] = (count[l.key] or 0) + 1
          if l.estimate then guess[l.key] = (guess[l.key] or 0) + 1 end
          if l.group == "objective" then any = true end
        end
        if not any then none = none + 1 end
      end
    end
  end
  check(errs == 0, side .. ": Labels.of on every quest of the view without an error (" .. errs .. ")")
  check(none == 0, side .. ": every quest has at least one objective label (" .. none .. " without)")
  check((count.collect or 0) > 1000 and (count.kill or 0) > 300 and (count.talk or 0) > 300 and (count.deliver or 0) > 300,
    side .. ": the common objective types are common")
  check((count.elsewhere or 0) > 300 and (count.returns or 0) > 200 and (count.returns or 0) < view / 2,
    side .. ": Ends in another zone and Returns on real quests (" .. tostring(count.elsewhere) .. ", " .. tostring(count.returns) .. ")")
  local parts = {}
  for _, k in ipairs(ORDER) do
    parts[#parts + 1] = k .. " " .. (count[k] or 0) .. ((guess[k] and k ~= "escort") and (" (" .. guess[k] .. " a guess)") or "")
  end
  io.write("  ", side, " view, ", view, " quests: ", table.concat(parts, ", "), "\n")
end
-- known quests (QuestieDB e1652ce; if upstream moved a giver, check upstream and update the fixture)
local function has(id, key, side)
  for _, l in ipairs(Lb.of(DB.quest(id, side or "A"), side or "A")) do if l.key == key then return l end end
  return nil
end
check(has(788, "kill") and not has(788, "collect") and not has(788, "talk"), "788 Cutting Teeth: Kill")
check(has(16, "collect") ~= nil and not has(16, "kill"), "16 Give Gerard a Drink (item objective 159): Collect")
local e65 = has(65, "elsewhere")
check(e65 and e65.text == "Ends in Redridge Mountains" and has(65, "returns") ~= nil,
  "65 The Defias Brotherhood: starts in Westfall, ends in Redridge Mountains, and the chain comes back (" .. tostring(e65 and e65.text) .. ")")
local e132 = has(132, "elsewhere")
check(e132 and e132.text == "Ends in Westfall" and has(132, "returns") == nil,
  "132 The Defias Brotherhood: from Redridge back to Westfall; nothing later returns to Redridge")
check(has(135, "returns") ~= nil and has(142, "returns") == nil and has(142, "elsewhere") == nil,
  "135 leaves Westfall for Stormwind and the chain comes back; 142 stays in Westfall")
check(has(12, "returns") == nil and has(12, "elsewhere") == nil, "12 The People's Militia: one giver throughout, no Returns")
check(DB.quest(65, "A").endsIn == 1433 and DB.quest(65, "A").returns == true and DB.quest(142, "A").returns == nil,
  "the baked fields decode: endsIn a map id, returns true or nil")

print(string.format("labels_kinds_test: %d checks, %d failed", total, failed))
os.exit(failed == 0 and 0 or 1)
