-- Same-named quests told apart (Model.distinct, Model.questTag, Model.taggedName; third look test,
-- notes/looktest3.md) and a quest's type and objectives in a few words (Model.objectiveSummary).
-- Part 1: made-up quests, one group per kind of sameness. Part 2: the real data (Kobold DB): every zone and every
-- chain of both factions' views, the number of tags that still need the quest id printed and pinned.
--   luajit tests/lua/names_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end

-- ---------------------------------------------------------------- part 1: made-up quests
do
  local NS = F.load(dir, { "Rules", "Xp", "Labels", "Chains", "Model" })
  local M = NS.Model
  F.extend(NS.DB, {
    -- one chain, three steps of one name
    [700] = { name = "Seeping Corruption" },
    [701] = { name = "Seeping Corruption", preAll = { 700 } },
    [702] = { name = "Seeping Corruption", preAll = { 701 } },
    -- race variants (the stand-in character is a Horde Troll Warrior)
    [710] = { name = "Rite Of Passage", races = { [5] = true } },
    [711] = { name = "Rite Of Passage", races = { [2] = true } },
    [712] = { name = "Rite Of Passage", races = { [8] = true } },
    -- class variants
    [720] = { name = "Pact Of Power", classes = { [9] = true } },
    [721] = { name = "Pact Of Power", classes = { [1] = true } },
    -- an exclusive choice, and a third of the same name that is not part of it
    [730] = { name = "Pick A Side", exclusive = { 731 } },
    [731] = { name = "Pick A Side", exclusive = { 730 }, starts = { npc = { 3 }, object = {}, item = {} } },
    [732] = { name = "Pick A Side" },
    -- the same errand from two givers
    [740] = { name = "Lost Supplies" },
    [741] = { name = "Lost Supplies", starts = { npc = { 2 }, object = {}, item = {} } },
    -- a repeatable set
    [750] = { name = "More Tusks" },
    [751] = { name = "More Tusks", special = 1 },
    -- only the level differs
    [760] = { name = "Patrol", level = 10 },
    [761] = { name = "Patrol", level = 20 },
    -- a true double
    [770] = { name = "Twin Task" },
    [771] = { name = "Twin Task" },
    -- a quest with no objective that hands over an item
    [780] = { name = "Deliver The Note", sourceItem = 1, ends = { npc = { 3 }, object = {} } },
  })
  NS.Chains.reset(); M.clearCache(); M.resetHubs()
  local env = F.env()
  local function ok(cond, n) return check(cond, "made-up: " .. n) end
  local function tagsOf(ids, opts) return M.distinct(ids, env, opts) end

  local t, info = tagsOf({ 700, 701, 702, 101 })
  ok(t[700] == "part 1 of 3" and t[701] == "part 2 of 3" and t[702] == "part 3 of 3" and t[101] == nil,
    "chain steps: part 1/2/3 of 3 (" .. tostring(t[700]) .. ", " .. tostring(t[701]) .. ", " .. tostring(t[702]) .. ")")
  ok(info.groups == 1 and info.shared == 3 and info.viaId == 0 and info.ambiguous == 0 and info.used.part == 1, "one shared name, told apart by the chain")

  t, info = tagsOf({ 710, 711 }, { hide = false })
  ok(t[710] == "Undead" and t[711] == "Orc", "race variants: the race (" .. tostring(t[710]) .. ", " .. tostring(t[711]) .. ")")
  t, info = tagsOf({ 710, 711, 712 })
  ok(info.hidden[710] and info.hidden[711] and not info.hidden[712] and info.hiddenN == 2 and t[712] == nil,
    "variants for another race are hidden when one for this character is there; the one left needs no tag")
  ok(t[710] == "Undead" and t[711] == "Orc", "a hidden variant is still tagged against its whole group")
  t, info = tagsOf({ 710, 711 })
  ok(info.hiddenN == 0 and t[710] == "Undead", "none hidden when no variant is for this character")

  t, info = tagsOf({ 720, 721 }, { hide = false })
  ok(t[720] == "Warlock" and t[721] == "Warrior", "class variants: the class")
  t, info = tagsOf({ 720, 721 })
  ok(info.hidden[720] and info.hiddenN == 1 and t[721] == nil, "the other class's variant is hidden (a Warrior)")

  t = tagsOf({ 730, 731, 732 })
  ok(t[730] == "choice, from Camp Leader" and t[731] == "choice, from Far Hermit" and t[732] == "from Camp Leader",
    "an exclusive choice, then the giver (" .. tostring(t[730]) .. " | " .. tostring(t[731]) .. " | " .. tostring(t[732]) .. ")")
  t = tagsOf({ 740, 741 })
  ok(t[740] == "from Camp Leader" and t[741] == "from Camp Scout", "other givers: from whom")
  t = tagsOf({ 750, 751 })
  ok(t[750] == "once" and t[751] == "repeatable", "a repeatable set: once / repeatable")
  t = tagsOf({ 760, 761 })
  ok(t[760] == "level 10" and t[761] == "level 20", "only the level differs: the level")
  t, info = tagsOf({ 770, 771 })
  ok(t[770] == "id 770" and t[771] == "id 771" and info.viaId == 2 and info.ambiguous == 0, "a true double: the id, last (" .. tostring(t[770]) .. ", " .. tostring(t[771]) .. ", " .. info.viaId .. ")")

  t, info = tagsOf({ 700, 701, 702, 710, 711, 712, 720, 721, 730, 731, 732, 740, 741, 750, 751, 760, 761, 770, 771, 101, 102 })
  ok(info.groups == 8 and info.ambiguous == 0 and info.viaId == 2, "a whole list: eight shared names, none left alike ("
    .. info.groups .. ", via id " .. info.viaId .. ")")
  local seen, dup = {}, 0
  for _, id in ipairs({ 700, 701, 702, 712, 721, 730, 731, 732, 740, 741, 750, 751, 760, 761, 770, 771 }) do
    local name = NS.DB.quest(id).name .. "|" .. tostring(t[id])
    if seen[name] then dup = dup + 1 end
    seen[name] = true
  end
  ok(dup == 0, "no two shown quests read the same")

  -- the same tag wherever a quest is named (its whole family in the data)
  ok(M.questTag(701, env) == "part 2 of 3" and M.taggedName(701, env) == "Seeping Corruption (part 2 of 3)", "taggedName: " .. M.taggedName(701, env))
  ok(M.questTag(101, env) == nil and M.taggedName(101, env) == "Clear the Camp", "a unique name has no tag")
  ok(M.questTag(712, env) == nil and M.questTag(710, env) == "Undead", "a variant for this character reads plain; the hidden one keeps its race")
  local fam = M.sameName(741, env)
  ok(#fam == 2 and fam[1] == 740 and fam[2] == 741, "sameName: every quest of the name, lowest id first")

  -- type and objectives
  local function sum(id) return M.objectiveSummary(NS.DB.quest(id, "H"), env) end
  ok(sum(101).text == "Kill: Boar" and sum(101).tip[1] == "Kill: Boar x6", "Kill: the creature; the count in the tooltip line")
  ok(sum(146).text == "Collect: Spiced Bread, Rough Stone" and #sum(146).tip == 2 and sum(146).tip[2] == "Collect: Rough Stone x10", "Collect: both items")
  ok(sum(102).text == "Talk to: Camp Leader", "no objective: Talk to the ender (" .. sum(102).text .. ")")
  ok(sum(780).text == "Deliver: Strange Note to Far Hermit", "no objective, an item handed over: Deliver (" .. sum(780).text .. ")")
  ok(sum(148).text:find("^Elite, Group %(3%)") ~= nil, "the type leads: " .. sum(148).text)
  ok(sum(142).text:find("^Daily") ~= nil, "Daily: " .. sum(142).text)
end

-- ---------------------------------------------------------------- part 2: the real data
do
  local function ok(cond, n) return check(cond, "real: " .. n) end
  KoboldsCandleNS = {}
  local NS = KoboldsCandleNS
  local loaded, why = dofile(here .. "kdb.lua").load()
  ok(loaded, "the data addon loads: " .. tostring(why))
  if loaded then
    for _, f in ipairs({ "DB", "Rules", "Xp", "Labels", "Chains", "Model" }) do dofile(dir .. "/" .. f .. ".lua") end
    local DB, M, C = NS.DB, NS.Model, NS.Chains
    local report = {}
    -- two characters of the owner's kind: the race and class make variants hide
    local ENVS = { H = { side = "H", race = 5, class = 2, level = 36 }, A = { side = "A", race = 1, class = 1, level = 36 } }
    for _, side in ipairs({ "H", "A" }) do
      local env = ENVS[side]
      local G, S, V, A, H, names = 0, 0, 0, 0, 0, {}
      for _, key in ipairs(DB.zones()) do
        local z = DB.zone(key, side)
        local ids = {}
        for _, l in ipairs({ z.quests or {}, z.startsHere or {} }) do
          for _, id in ipairs(l) do
            local q = DB.quest(id, side)
            if q and not (q.side and q.side ~= side) then ids[#ids + 1] = id end
          end
        end
        local tags, info = M.distinct(ids, env)
        G, S, V, A, H = G + info.groups, S + info.shared, V + info.viaId, A + info.ambiguous, H + info.hiddenN
        for _, id in ipairs(info.idIds) do names[DB.quest(id, side).name] = true end
      end
      local nn = 0
      for _ in pairs(names) do nn = nn + 1 end
      report[#report + 1] = string.format("%s zones: %d shared names (%d quests), %d hidden variants, %d tags need the id (%d names), %d still alike",
        side, G, S, H, V, nn, A)
      ok(A == 0, side .. ": no two quests of a zone read alike after tagging (" .. A .. ")")
      ok(G > 200 and S > 700, side .. ": the measure finds the shared names (" .. G .. ", " .. S .. ")")
      -- The cap was 30 until 2026-11-22. Kobold DB then added 119 quests the game's second sweep found (ticket
      -- P3-035). Many share a name with another of them ("Just Compensation", "Anthion's Parting Words", "An Epic
      -- Ride", ...): versions for one class or race each, and the sweep cannot read which, so only the id tells
      -- them apart. The cap went to 85 against a measured H 75, A 82.
      -- Review fix 2026-11-24: 85 guarded little. Each side is now held at what was measured that day with the
      -- data as built then (H 47 tags over 7 names, A 52 over 10): one more quest named only by its id fails
      -- here. When a data rebuild moves the number, measure again (this test prints it) and write the new one
      -- down here on purpose; lower it when the class or race of these quests is known.
      -- Measured again on 2026-11-24 after the 18 "Ashenvale Mission" quests were held back (P3-035-D3; 5,644
      -- quests): still H 47 over 7 names, A 52 over 10. Each of the 18 had a name of its own, so none needed its id.
      local CAP = { H = 47, A = 52 }
      ok(V <= CAP[side], side .. ": at most " .. CAP[side] .. " tags in all zones need the quest id (" .. V
        .. "; a data rebuild may move it: see the note above the check)")
      ok(H > 0, side .. ": variants for another race or class are hidden (" .. H .. ")")
      -- chains: the steps of each chain group
      local roots, seen = {}, {}
      for _, id in ipairs(DB.questIds()) do
        local okC, c = pcall(C.of, id, side)
        if okC and c and not seen[c.key] then seen[c.key] = true; roots[#roots + 1] = c.key end
      end
      local CG, CV, CA = 0, 0, 0
      for _, key in ipairs(roots) do
        local st = C.steps(key, env)
        if st then
          local ids = {}
          for _, s in ipairs(st) do for _, x in ipairs(C.stepIds(s)) do ids[#ids + 1] = x end end
          local _, info = M.distinct(ids, env)
          CG, CV, CA = CG + info.groups, CV + info.viaId, CA + info.ambiguous
        end
      end
      report[#report + 1] = string.format("%s chains: %d groups, %d shared names, %d tags need the id, %d still alike", side, #roots, CG, CV, CA)
      ok(CA == 0, side .. ": no two steps of a chain read alike (" .. CA .. ")")
      ok(CV <= 10, side .. ": at most 10 chain-step tags need the id (" .. CV .. ")")
    end
    -- the owner's case: "Seeping Corruption" shown three times in one box
    local envH = ENVS.H
    local res = DB.find("Seeping Corruption")
    local ids = {}
    for _, id in ipairs(res.quests) do if DB.quest(id, "H").name == "Seeping Corruption" then ids[#ids + 1] = id end end
    local seenT, alike = {}, 0
    for _, id in ipairs(ids) do
      local n = M.taggedName(id, envH)
      if seenT[n] then alike = alike + 1 end
      seenT[n] = true
      report[#report + 1] = "  " .. id .. " " .. n
    end
    ok(#ids >= 3 and alike == 0, "Seeping Corruption: " .. #ids .. " quests, each named apart")
    local sr = DB.find("Super Reaper 6000")
    local srq
    for _, id in ipairs(sr.quests) do local q = DB.quest(id, "H"); if q.name == "Super Reaper 6000" then srq = q end end
    local s = srq and M.objectiveSummary(srq, envH)
    ok(s and s.text == "Collect: Super Reaper 6000 Blueprints", "Super Reaper 6000: " .. tostring(s and s.text))
    local errs = 0
    for _, id in ipairs(DB.questIds()) do
      local okS = pcall(M.objectiveSummary, DB.quest(id, "H"), envH)
      if not okS then errs = errs + 1 end
    end
    ok(errs == 0, "objectiveSummary on every quest without an error (" .. errs .. ")")
    for _, line in ipairs(report) do io.stdout:write("  " .. line .. "\n") end
  end
end

io.stdout:write(string.format("names_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
