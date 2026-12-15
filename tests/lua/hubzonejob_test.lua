-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubzonejob_test.lua: a zone's items and profession lines worked out in slices (HubZoneJob.lua, slice S08,
-- ticket M1-067, notes/hub-zone-job.md), on the shipped data, through the stand-in client: the whole addon in .toc
-- order with every Kobold DB part loaded.
--   luajit tests/lua/hubzonejob_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
--
-- What it holds:
--   1. The file is logic: no game call, no goto, no bit.
--   2. The Barrens (job.all, the uncut list): every item listed is dropped or sold by a creature of the zone (read
--      back from the part's own lists), every creature's drops and goods are listed, one row an item, the order, the
--      row fields, the "~" of what only the original game records (each part of `source`, the row's `mark`), rates
--      under 1 % in words, every recipe item given here has its line (the profession read from the recipe itself),
--      owned and tone nil with no env, the working tables let go when the job ends.
--   3. The cuts (A, B, C, D, all): each row kept passes its rule and each row left out fails it; D's vendor rows and
--      note; HubZoneJob.CUT is what job.items holds (switching is one line); the row counts printed.
--   4. The work ends; no step reads more than HubZoneJob.SLICE creatures nor makes more than ROW_SLICE rows; with no
--      setClock the job takes SearchView's clock and a step stops at SLICE_MS (a stand-in clock).
--   5. The kept-job rule (two zones; going back answers the same job), a stale job, cancel, an empty zone, no map,
--      every hidden place.
--   6. A city (Orgrimmar): trainers and vendors, few drops.
--   7. A zone beside closed raids (Silithus, the Ahn'Qiraj gates): nothing hidden appears, and an item and a creature
--      made hidden for the test disappear (the job goes through the hidden rule).
--   8. Lists of another data build (listsCurrent false): "missing" said, no items, trainers and nodes still.
--   9. apply(job, env): tone from the env's skill (trainers too when the profession is lacking), owned only from
--      env.recipeKnown.
--  10. Every zone of the shipped data measured: the worst zone's creatures, steps, longest step, total, rows.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("hubzonejob_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- a fine clock for the reported times (Windows' os.clock moves in whole milliseconds); os.clock elsewhere
local msNow
do
  local okF, ffi = pcall(require, "ffi")
  if okF and ffi.os == "Windows" and pcall(ffi.cdef, "int QueryPerformanceCounter(int64_t *c); int QueryPerformanceFrequency(int64_t *f);") then
    local c, f = ffi.new("int64_t[1]"), ffi.new("int64_t[1]")
    ffi.C.QueryPerformanceFrequency(f)
    local freq = tonumber(f[0])
    msNow = function() ffi.C.QueryPerformanceCounter(c) return tonumber(c[0]) * 1000 / freq end
  else
    msNow = function() return os.clock() * 1000 end
  end
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/HubZoneJob.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TradeSkillUI",
    "C_Item", "C_Spell", "GetItemInfo", "GetSpellInfo", "debugprofilestop", "SetScript", "OnUpdate", "NS.Game",
    "CastSpell", "BuyMerchantItem", "DoTradeSkill", "_G", "os.clock" }) do
    ok(not code:find(g, 1, true), "HubZoneJob.lua makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "HubZoneJob.lua: no goto, no bit")
  ok(not code:find("STUB = true", 1, true), "HubZoneJob.lua is no longer a stub")
end

-- the addon with every Kobold DB part (a part mid-rebuild: wait and retry)
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("hubzonejob_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local HZ, PD, WD = NS.HubZoneJob, NS.WikiPlaceData, NS.WikiData
if not ok(type(HZ) == "table" and type(HZ.start) == "function", "HubZoneJob.start exists") then finish() end
local K = _G.KoboldDB
local C = K.part("Compendium")
if not ok(type(C) == "table" and C.listsCurrent() == true, "the Compendium part is installed and its lists current") then finish() end
eq(HZ.CUT, "D", "the cut used by default is D (the reviewer's recommendation; the owner chooses)")

-- run a job to its end, measuring each step
local function run(job, limit)
  local steps, longest, total, maxRead, maxRows = 0, 0, 0, 0, 0
  local lastDone, lastRows = job.done, #(job.all or {})
  while true do
    local t0 = msNow()
    local more = job.step()
    local ms = msNow() - t0
    steps = steps + 1
    total = total + ms
    if ms > longest then longest = ms end
    if job.done - lastDone > maxRead then maxRead = job.done - lastDone end
    local nr = #(job.all or {})
    if nr - lastRows > maxRows then maxRows = nr - lastRows end
    lastDone, lastRows = job.done, nr
    if not more or steps >= (limit or 100000) then break end
  end
  return { steps = steps, longest = longest, total = total, maxRead = maxRead, maxRows = maxRows }
end

local HOWS = { "kill", "skin", "pick" }
local function hiddenAny(kind, id) return NS.Wiki.hidden(kind, id) == true end
-- what the part says a creature gives: { [item] = true }, left-out items out (as the creature page)
local function givesOf(npc)
  local out = {}
  for _, how in ipairs(HOWS) do
    for _, d in ipairs(C.dropsBy(how, npc) or {}) do if not hiddenAny("item", d.item) then out[d.item] = "drop" end end
  end
  for _, d in ipairs(C.sellsBy(npc) or {}) do if not hiddenAny("item", d.item) then out[d.item] = out[d.item] or "sell" end end
  for _, h in ipairs(WD.foreverDbSells(npc, {})) do if not hiddenAny("item", h.item) then out[h.item] = out[h.item] or "sell" end end
  return out
end
-- the working tables a job's step still reaches (by upvalue name), through every function it closes over
local WORK = { acc = true, accOrder = true, seen = true, byNpc = true, trainers = true, vendors = true,
  vendorOrder = true, npcMap = true, scan = true }
local function heldWork(fn)
  local held, visited = {}, {}
  local function walk(f)
    if visited[f] then return end
    visited[f] = true
    local i = 1
    while true do
      local name, v = debug.getupvalue(f, i)
      if not name then break end
      if WORK[name] and v ~= nil then held[#held + 1] = name end
      if type(v) == "function" then walk(v)
      elseif type(v) == "table" and name == "STEP" then for _, g in pairs(v) do if type(g) == "function" then walk(g) end end end
      i = i + 1
    end
  end
  walk(fn)
  table.sort(held)
  return held
end

-- 2. The Barrens ------------------------------------------------------------------------------------------------------
HZ.reset()
PD.reset()
HZ.setClock(false)
local BARRENS = 1413
local job = HZ.start(BARRENS)
eq(job.ready, false, "a new job is not ready")
eq(#job.items + #job.profs, 0, "a new job has no rows yet")
ok(#heldWork(job.step) > 0, "a working job holds its working tables (the check below can fail)")
local m = run(job)
ok(job.ready, "the Barrens job ends")
eq(job.done, job.total, "the Barrens: done equals total at the end")
eq(table.concat(heldWork(job.step), ","), "", "a finished job lets its working tables go")
local scan = PD.scan(BARRENS)
ok(scan.ready and #scan.rows > 50, "the Barrens' creatures read (" .. #scan.rows .. ")")
eq(job.total, #scan.rows, "the job's total is the zone's creatures")
local all = job.all
ok(#all > 100, "the Barrens: items listed (" .. #all .. ")")
say(("the Barrens: %d creatures, %d steps (no clock), longest step %.1f ms, total %.1f ms, %d item rows uncut, %d profession rows")
  :format(job.total, m.steps, m.longest, m.total, #all, #job.profs))
ok(m.maxRead <= HZ.SLICE, "no step reads more than " .. HZ.SLICE .. " creatures (most: " .. m.maxRead .. ")")
ok(m.maxRows <= HZ.ROW_SLICE, "no step makes more than " .. HZ.ROW_SLICE .. " item rows (most: " .. m.maxRows .. ")")

-- every item listed is given by a creature of the zone (read back from the part's lists)
local gives, giveN = {}, 0
for _, r in ipairs(scan.rows) do gives[r.id] = givesOf(r.id) end
local byItem, dup, badFrom, badRow, notGiven, badCount = {}, 0, 0, 0, {}, 0
for _, r in ipairs(all) do
  if byItem[r.id] then dup = dup + 1 end
  byItem[r.id] = r
  if not (r.kind == "item" and type(r.link) == "table" and r.link.kind == "item" and r.link.id == r.id
    and type(r.name) == "string" and type(r.source) == "string" and r.source ~= ""
    and (r.sell == nil or type(r.sell) == "number") and (r.type == nil or type(r.type) == "string")) then
    badRow = badRow + 1
  end
  local given, npcs, n = false, {}, 0
  for _, f in ipairs(r.from or {}) do
    if not scan.byId[f.npc] then badFrom = badFrom + 1 end
    if gives[f.npc] and gives[f.npc][r.id] then given = true end
    if not npcs[f.npc] then npcs[f.npc] = true n = n + 1 end
  end
  if not given then notGiven[#notGiven + 1] = r.id end
  if r.count ~= n then badCount = badCount + 1 end
end
eq(dup, 0, "one row an item")
eq(badRow, 0, "every item row has notes/hub.md's fields (id, kind, link, name, type, source, sell)")
eq(badFrom, 0, "every creature an item comes from stands in the zone")
eq(badCount, 0, "every row's count is its creatures here")
eq(#notGiven, 0, "every item listed is dropped or sold by a creature of the zone (first not: " .. tostring(notGiven[1]) .. ")")
local missed, missedEx = 0, nil
for npc, g in pairs(gives) do
  for item in pairs(g) do
    giveN = giveN + 1
    if not byItem[item] then missed = missed + 1 missedEx = missedEx or (npc .. ":" .. item) end
  end
end
ok(giveN > 100, "the Barrens' creatures give things (" .. giveN .. " creature-item pairs)")
eq(missed, 0, "every creature's drops and goods are listed (first missed: " .. tostring(missedEx) .. ")")
local many
for _, r in ipairs(all) do if r.droppers >= 5 and (not many or r.droppers > many.droppers) then many = r end end
ok(many and many.source:find("creatures here", 1, true), "an item dropped by many is one row: " .. tostring(many and (many.name .. ": " .. many.source)))
local ordered = true
for i = 2, #all do
  local a, b = all[i - 1], all[i]
  local x, y = a.quality or -1, b.quality or -1
  if x < y or (x == y and a.name > b.name) then ordered = false end
end
ok(ordered, "items by quality (best first), then name")

-- M1: what only the original game records keeps its "~", part by part, and on the row's mark
local WORDS = { kill = "drops from", skin = "skinned from", pick = "pickpocketed from", sell = "sold by" }
local tildeRows, tildeBad, tildeEx, factRows = 0, 0, nil, 0
for _, r in ipairs(all) do
  local parts, allTilde, anyTilde = {}, true, false
  for _, f in ipairs(r.from) do
    local p = parts[f.how] or { n = 0, tilde = 0 }
    parts[f.how] = p
    p.n = p.n + 1
    if f.mark == "~" then p.tilde = p.tilde + 1 anyTilde = true else allTilde = false end
  end
  local good = true
  for how, p in pairs(parts) do
    local tagged = r.source:find("~ " .. WORDS[how], 1, true) ~= nil
    if (p.tilde == p.n) ~= tagged then good = false end
  end
  if allTilde then tildeRows = tildeRows + 1 if r.mark ~= "~" then good = false end
  elseif r.mark == "~" then good = false end
  if not anyTilde then factRows = factRows + 1 if r.source:find("~", 1, true) then good = false end end
  if not good then tildeBad = tildeBad + 1 tildeEx = tildeEx or (r.name .. ": " .. r.source .. " [" .. tostring(r.mark) .. "]") end
end
ok(tildeRows > 100, "the Barrens: rows whose every line is the original game's (" .. tildeRows .. ")")
ok(factRows > 100, "the Barrens: rows seen in Forever (" .. factRows .. ")")
eq(tildeBad, 0, "each part of source carries '~ ' exactly when its every line is the original game's; mark '~' exactly when every line is (first wrong: " .. tostring(tildeEx) .. ")")
-- S2: rates under 1 % in words
eq(HZ.pct(12.5), "12.5%", "a rate of 12.5")
eq(HZ.pct(3), "3%", "a rate of 3")
eq(HZ.pct(0.25), "0.25%", "a rate of 0.25")
eq(HZ.pct(0.02), "0.02%", "a rate of 0.02 (it read 0%)")
eq(HZ.pct(0.004), "under 0.01%", "a rate of 0.004")
local zeroPct = 0
for _, r in ipairs(all) do if r.source:find("(0%)", 1, true) then zeroPct = zeroPct + 1 end end
eq(zeroPct, 0, "no source reads a rate of 0%")
local small
for _, r in ipairs(all) do if r.chance and r.chance < 0.05 and r.chance > 0 and not small then small = r end end
ok(small and not small.source:find("(0%)", 1, true), "a rate under 0.05 % reads as such: " .. tostring(small and small.source))

-- profession lines
local what, profBad = {}, 0
for _, r in ipairs(job.profs) do
  what[r.what] = (what[r.what] or 0) + 1
  if not (type(r.prof) == "string" and type(r.name) == "string" and type(r.link) == "table" and r.owned == nil
    and r.tone == nil and (r.kind == "recipe" or r.kind == "node" or r.kind == "creature")) then profBad = profBad + 1 end
  if r.kind == "node" then ok(r.levelText == nil or r.levelText:sub(1, 2) == "~ ", "a node's skill keeps its '~': " .. tostring(r.levelText)) end
  if r.kind == "creature" then ok(scan.byId[r.id] and K.raw.crafts.teaches[r.id], "a trainer line stands here and teaches: " .. tostring(r.name)) end
end
eq(profBad, 0, "every profession row has prof, name, link, kind; owned and tone nil with no env")
ok((what.Trainer or 0) > 0, "the Barrens: trainers (" .. tostring(what.Trainer) .. ")")
ok((what["Herb node"] or 0) > 0 and (what["Ore node"] or 0) > 0, "the Barrens: herb and ore nodes")
ok((what["Recipe sold"] or 0) > 0 and (what["Recipe that drops"] or 0) > 0, "the Barrens: recipes sold and dropped ("
  .. tostring(what["Recipe sold"]) .. " sold, " .. tostring(what["Recipe that drops"]) .. " drop)")
-- every recipe item given here has its lines; the profession is the RECIPE's (crafts.recipe[spell]'s first field)
local lineOf, profOf = {}, {}
for _, r in ipairs(job.profs) do if r.kind == "recipe" then lineOf[r.id .. ":" .. r.what] = r end end
local lacking, lackEx, wrongProf = 0, nil, 0
for _, r in ipairs(all) do
  local s = K.raw.crafts.recipeItem[r.id]
  local spell = type(s) == "string" and tonumber(s:match("^%[(%d+),")) or nil
  local rs = spell and K.raw.crafts.recipe[spell]
  local sl = type(rs) == "string" and tonumber(rs:match("^%[(%d+),")) or nil
  if sl and NS.WikiProfData.prof(sl) and not hiddenAny("spell", spell) then
    for _, w in ipairs({ r.sellers > 0 and "Recipe sold" or false, r.droppers > 0 and "Recipe that drops" or false }) do
      if w then
        local l = lineOf[r.id .. ":" .. w]
        if not l then lacking = lacking + 1 lackEx = lackEx or r.name
        elseif l.profId ~= sl or l.spell ~= spell then wrongProf = wrongProf + 1 end
      end
    end
  end
end
eq(lacking, 0, "every recipe item given here has its profession line (first lacking: " .. tostring(lackEx) .. ")")
eq(wrongProf, 0, "every recipe line's profession is its recipe's")
local manual = lineOf["6454:Recipe that drops"]
ok(manual and manual.prof == NS.WikiProfData.name(129), "Manual: Strong Anti-Venom 6454 has its First Aid line (its item carries skill line 2942)")
local rTilde, rBad = 0, 0
for _, r in ipairs(job.profs) do
  if r.kind == "recipe" then
    if r.mark == "~" then rTilde = rTilde + 1 if r.from:sub(1, 2) ~= "~ " then rBad = rBad + 1 end
    elseif r.from:sub(1, 2) == "~ " then rBad = rBad + 1 end
  end
end
ok(rTilde > 0, "recipe lines given only by the original game's lines (" .. rTilde .. ")")
eq(rBad, 0, "a recipe line's From carries '~ ' exactly when its mark is '~'")
local pOrdered = true
for i = 2, #job.profs do
  local a, b = job.profs[i - 1], job.profs[i]
  if a.prof > b.prof then pOrdered = false end
  if a.prof == b.prof and (HZ.WHAT_ORDER[a.what] or 9) > (HZ.WHAT_ORDER[b.what] or 9) then pOrdered = false end
end
ok(pOrdered, "profession lines by profession, then Trainer, Recipe sold, Recipe that drops, nodes")

-- 3. the cuts ------------------------------------------------------------------------------------------------------------
local F = HZ.FLOOR
local RULE = {
  all = function() return true end,
  A = function(r) return (r.quality or 0) >= 1 and (r.sellers > 0 or (r.best or -1) >= 1) end,
  B = function(r) return (r.quality or 0) >= 1 and ((r.best or -1) >= 1 or (r.sellers > 0 and (r.zones or 0) < 5)) end,
  C = function(r) return (r.quality or 0) >= 1 and not r.world and ((r.best or -1) >= 5 or (r.sellers > 0 and (r.zones or 0) < 3)) end,
  D = function(r) return (r.quality or 0) >= 1 and not r.world and r.droppers > 0 and (r.best or -1) >= 5 end,
}
local function cutCounts(j, name)
  local words = {}
  for _, how in ipairs(HZ.CUTS) do
    local rows, note = HZ.cut(j, how)
    local items, vendors = 0, 0
    local inCut, bad = {}, 0
    for _, r in ipairs(rows) do
      if r.vendor then vendors = vendors + 1 else items = items + 1 inCut[r.id] = true if not RULE[how](r) then bad = bad + 1 end end
    end
    for _, r in ipairs(j.all) do if not inCut[r.id] and RULE[how](r) then bad = bad + 1 end end
    eq(bad, 0, name .. ", cut " .. how .. ": every row kept passes its rule and every row left out fails it")
    words[#words + 1] = how .. " " .. items .. (how == "D" and (" + " .. vendors .. " vendors") or "") .. (note and (" [" .. note .. "]") or "")
  end
  say(name .. " cuts: " .. table.concat(words, "; "))
end
cutCounts(job, "the Barrens")
do
  local rows, note = HZ.cut(job, "D")
  local vendors, wd, goods = 0, 0, {}
  for _, r in ipairs(all) do
    if r.world and r.droppers > 0 and not RULE.D(r) then wd = wd + 1 end
    for _, f in ipairs(r.from) do if f.how == "sell" then goods[f.npc] = (goods[f.npc] or 0) + 1 end end
  end
  local vBad = 0
  for _, r in ipairs(rows) do
    if r.vendor then
      vendors = vendors + 1
      if not (r.kind == "creature" and r.link.kind == "creature" and r.link.id == r.id and scan.byId[r.id]
        and r.goods == goods[r.id] and r.source:find("sells " .. r.goods, 1, true) and type(r.type) == "string"
        and r.sell == nil) then vBad = vBad + 1 end
      if (r.mark == "~") ~= (r.source:sub(1, 2) == "~ ") then vBad = vBad + 1 end
    end
  end
  local nVendors = 0
  for _ in pairs(goods) do nVendors = nVendors + 1 end
  eq(vendors, nVendors, "cut D: one row a vendor of the zone")
  eq(vBad, 0, "cut D: a vendor row is kind creature, opens the creature, says how many things it sells, marks '~'")
  eq(note, "+" .. wd .. " world drops", "cut D: the world drops as the note line")
  ok(#job.items == #rows and job.note == note and job.cut == "D", "job.items and job.note are cut D's")
end
-- the owner's choice is one line: HubZoneJob.CUT
HZ.CUT = "A"
HZ.reset()
local jA = HZ.start(BARRENS)
run(jA)
local rowsA = HZ.cut(jA, "A")
ok(#jA.items == #rowsA and jA.cut == "A", "HubZoneJob.CUT = \"A\": job.items is cut A (" .. #jA.items .. ")")
HZ.CUT = "D"
HZ.reset()

-- 4. a step stops at SLICE_MS with SearchView's clock when nobody calls setClock ----------------------------------------
do
  local SV = NS.SearchView
  local realClock = SV.realClock
  local fake = 0
  SV.realClock = function() fake = fake + 3 return fake end      -- 3 ms a reading
  HZ.setClock(nil)
  PD.free()
  local tj = HZ.start(BARRENS)
  local mt = run(tj)
  SV.realClock = realClock
  HZ.setClock(false)
  ok(tj.ready, "with SearchView's clock: the job ends")
  ok(mt.maxRead <= 2, "with no setClock a step stops at " .. HZ.SLICE_MS .. " ms by SearchView's clock (most creatures a step: " .. mt.maxRead .. ")")
  ok(mt.maxRows <= 2, "and so does a rows step (most: " .. mt.maxRows .. ")")
  eq(#tj.all, #all, "with a clock: the same item rows")
  eq(#tj.profs, #job.profs, "with a clock: the same profession rows")
  HZ.reset()
end
job = HZ.start(BARRENS)
run(job)

-- 5. the kept-job rule, stale, cancel, empty ---------------------------------------------------------------------------
eq(HZ.start(BARRENS), job, "a second start for the same zone answers the kept job")
local durotar = HZ.start(1411)
ok(durotar ~= job and durotar.ready == false, "another zone: a new job")
eq(HZ.start(BARRENS), job, "going back to the zone before answers the kept job (two kept)")
eq(HZ.kept(), 2, "two jobs kept")
HZ.start(1412)
eq(HZ.kept(), 2, "still two kept after a third zone")
ok(HZ.start(1411) ~= durotar, "the zone kept longest ago is forgotten (a new job)")
ok(durotar.cancelled == true, "the forgotten unfinished job is stopped")
eq(durotar.step(), false, "a forgotten job's step answers false")
-- a job read from another Kobold DB (WikiData.stale) is not answered
local kb = HZ.start(BARRENS)
kb.of = {}
ok(HZ.start(BARRENS) ~= kb, "a kept job read from other data is not answered (WikiData.stale)")
-- cancel
local c = HZ.start(1438)
c.step() c.step()
c.cancel()
eq(c.step(), false, "a cancelled job steps no more")
eq(c.ready, false, "a cancelled job is not ready")
ok(HZ.start(1438) ~= c, "a start after cancel makes a new job")
pcall(c.cancel)
HZ.reset()
local e = HZ.start(999999)
local me = run(e, 5000)
ok(e.ready and #e.items == 0 and #e.all == 0 and #e.profs == 0 and e.total == 0 and e.note == nil, "an empty zone: the job ends with nothing")
local none = HZ.start(nil)
ok(none.ready and none.step() == false and #none.items == 0, "no map: a job ready at once with nothing")
say(("an empty zone: %d steps"):format(me.steps))
-- every hidden place gives nothing
local hiddenMaps = 0
for _, key in ipairs(K.zones() or {}) do
  local z = K.zone(key)
  local mp = type(z) == "table" and tonumber(z.map) or nil
  if mp and NS.Wiki.hidden("place", key) then
    hiddenMaps = hiddenMaps + 1
    HZ.reset()
    local hj = HZ.start(mp)
    run(hj)
    ok(hj.ready and #hj.all == 0 and #hj.items == 0, "hidden place " .. key .. ": no item rows (" .. #hj.all .. ")")
  end
end
ok(hiddenMaps > 0, "hidden places tried (" .. hiddenMaps .. ")")

-- 6. a city -----------------------------------------------------------------------------------------------------------
HZ.reset()
local org = HZ.start(1454)
local mo = run(org)
ok(org.ready, "Orgrimmar's job ends")
local sold, dropped, tr = 0, 0, 0
for _, r in ipairs(org.all) do if r.sellers > 0 then sold = sold + 1 end if r.droppers > 0 then dropped = dropped + 1 end end
for _, r in ipairs(org.profs) do if r.what == "Trainer" then tr = tr + 1 end end
say(("Orgrimmar: %d creatures, %d steps, longest %.1f ms, %d items uncut (%d sold, %d dropped), %d trainer lines")
  :format(org.total, mo.steps, mo.longest, #org.all, sold, dropped, tr))
ok(sold > dropped, "a city: more items sold than dropped")
ok(tr >= 8, "a city: profession trainers (" .. tr .. ")")
cutCounts(org, "Orgrimmar")

-- 7. beside closed raids: Silithus ----------------------------------------------------------------------------------
HZ.reset()
PD.free()
local SIL = 1451
local sj = HZ.start(SIL)
run(sj)
ok(sj.ready and #sj.all > 20, "Silithus' job ends with items (" .. #sj.all .. ")")
local hid = 0
for _, r in ipairs(sj.all) do
  if hiddenAny("item", r.id) then hid = hid + 1 end
  for _, f in ipairs(r.from) do if hiddenAny("creature", f.npc) then hid = hid + 1 end end
end
for _, r in ipairs(sj.profs) do
  if hiddenAny(r.kind == "node" and "object" or (r.kind == "creature" and "creature" or "item"), r.id) then hid = hid + 1 end
end
eq(hid, 0, "Silithus: no item, creature or object left out of WoW Forever appears")
ok(hiddenAny("creature", 15180), "Baristolth of the Shifting Sands 15180 (Brood of Nozdormu, Cenarion Hold) is left out")
ok(not PD.scan(SIL).byId[15180], "and the zone's creatures do not hold him")
local victimItem, victimNpc
for _, r in ipairs(sj.all) do if r.droppers >= 1 and not victimItem then victimItem = r.id end end
for _, r in ipairs(sj.all) do
  if r.id ~= victimItem and r.count == 1 and r.from[1] and not victimNpc then victimNpc = r.from[1].npc end
end
ok(victimItem and victimNpc, "an item and a lone giver to hide")
local realHidden = K.hidden
K.hidden = function(kind, id)
  if kind == "item" and id == victimItem then return true, "closed" end
  if (kind == "creature" or kind == "npc") and id == victimNpc then return true, "closed" end
  return realHidden(kind, id)
end
HZ.reset()
PD.free()
local sj2 = HZ.start(SIL)
run(sj2)
local seenItem, seenNpc = false, false
for _, r in ipairs(sj2.all) do
  if r.id == victimItem then seenItem = true end
  for _, f in ipairs(r.from) do if f.npc == victimNpc then seenNpc = true end end
end
for _, r in ipairs(sj2.items) do if r.vendor and r.id == victimNpc then seenNpc = true end end
ok(not seenItem, "an item made hidden is not listed")
ok(not seenNpc, "a creature made hidden gives nothing to the list")
K.hidden = realHidden
HZ.reset()
PD.free()

-- 8. lists of another data build -------------------------------------------------------------------------------------
local realCurrent = C.listsCurrent
C.listsCurrent = function() return false, "World" end
local mj = HZ.start(BARRENS)
run(mj)
C.listsCurrent = realCurrent
ok(mj.ready and type(mj.missing) == "string", "lists of another build: the job ends and says why")
eq(#mj.items + #mj.all, 0, "lists of another build: no items")
local mt = 0
for _, r in ipairs(mj.profs) do if r.what == "Trainer" then mt = mt + 1 end end
ok(mt > 0, "lists of another build: the trainers still")
HZ.reset()

-- 9. apply -------------------------------------------------------------------------------------------------------------
local aj = HZ.start(BARRENS)
run(aj)
HZ.apply(aj, nil)
local anyTone = false
for _, r in ipairs(aj.profs) do if r.tone or r.owned ~= nil or r.have ~= nil then anyTone = true end end
ok(not anyTone, "no env: owned, tone and have stay nil")
HZ.apply(aj, { skill = {}, skillAll = true })
local allRed = true
for _, r in ipairs(aj.profs) do
  if r.tone ~= "red" or r.have ~= 0 then allRed = false end
  if r.owned ~= nil then allRed = false end
end
ok(allRed, "no profession at all (skillAll): every line red, trainers too (the spec reds a profession you lack), owned still nil")
HZ.apply(aj, { skill = { [182] = 300, [186] = 300, [171] = 300, [164] = 300, [333] = 300, [202] = 300, [165] = 300,
  [393] = 300, [197] = 300, [185] = 300, [129] = 300, [356] = 300 }, skillAll = true,
  recipeKnown = function(spell) return spell % 2 == 0 end })
local red, owned, ownedOk = 0, 0, true
for _, r in ipairs(aj.profs) do
  if r.tone then red = red + 1 end
  if r.kind == "recipe" then
    if r.owned ~= (r.spell % 2 == 0) then ownedOk = false end
    owned = owned + 1
  elseif r.owned ~= nil then ownedOk = false end
end
eq(red, 0, "skill 300 everywhere: nothing red")
ok(ownedOk and owned > 0, "owned is the env's recipeKnown answer on recipe lines only")
HZ.apply(aj, { skill = { [182] = 1 }, skillAll = false })
local onlyHerb, herbRed = true, 0
for _, r in ipairs(aj.profs) do
  if r.tone then
    if r.profId == 182 and r.kind ~= "creature" and r.level and r.level > 1 then herbRed = herbRed + 1 else onlyHerb = false end
  end
end
ok(onlyHerb and herbRed > 0, "skillAll false: a profession not listed is not known (not red); Herbalism 1 under a node's skill is red")
HZ.reset()

-- 10. every zone measured --------------------------------------------------------------------------------------------
local maps, seenMap = {}, {}
for _, key in ipairs(K.zones() or {}) do
  local z = K.zone(key)
  local mp = type(z) == "table" and tonumber(z.map) or nil
  if mp and not seenMap[mp] and not NS.Wiki.hidden("place", key) then seenMap[mp] = true maps[#maps + 1] = mp end
end
table.sort(maps)
local worst, longestAll = nil, 0
HZ.setClock(msNow)
local t0 = os.clock()
for _, mp in ipairs(maps) do
  HZ.reset()
  PD.free()
  local j = HZ.start(mp)
  local r = run(j)
  ok(j.ready, "zone map " .. mp .. ": the job ends")
  ok(r.maxRead <= HZ.SLICE and r.maxRows <= HZ.ROW_SLICE, "zone map " .. mp .. ": no step over its slice")
  if r.longest > longestAll then longestAll = r.longest end
  if not worst or j.total > worst.total then
    worst = { map = mp, total = j.total, steps = r.steps, longest = r.longest, ms = r.total, all = #j.all, items = #j.items, profs = #j.profs }
  end
end
HZ.setClock(false)
say(("every zone (%d maps, %.1f s, clock on): longest step anywhere %.1f ms; the worst zone, map %d: %d creatures, %d steps, longest step %.1f ms, total %.1f ms, %d item rows uncut, %d shown (cut %s), %d profession rows")
  :format(#maps, os.clock() - t0, longestAll, worst.map, worst.total, worst.steps, worst.longest, worst.ms, worst.all, worst.items, HZ.CUT, worst.profs))
HZ.reset()
PD.free()
HZ.setClock(nil)

-- 11. the Items tab's fields and part (2026-12-14; HubTabItemsData.lua, notes/hub-tab-items.md) --------------------
-- every item row carries what the Items part says of the item (quest, bonding, buy, buyCount, icon), read back from the
-- part's own record; a vendor line carries its stock; with HubTabItemsData loaded the job makes that tab's part in its
-- own steps (phase "tab") and the profession lines and item rows are exactly as without it
do
  local raw = K.raw.items.item
  local head = NS.WikiData.head
  local function profSig(j)
    local t = {}
    for i, r in ipairs(j.profs) do t[i] = table.concat({ r.kind, tostring(r.id), tostring(r.profId), tostring(r.what), tostring(r.level), tostring(r.from) }, ":") end
    return table.concat(t, "|")
  end
  local function allSig(j)
    local t = {}
    for i, r in ipairs(j.all) do t[i] = r.id .. ":" .. tostring(r.best) .. ":" .. #r.from end
    return table.concat(t, "|")
  end
  local hadTab = NS.HubTabItemsData
  NS.HubTabItemsData = nil
  HZ.reset() PD.reset() HZ.setClock(false)
  local plain = HZ.start(BARRENS)
  while plain.step() do end
  eq(plain.tab, nil, "11: without HubTabItemsData the job makes no Items-tab part")
  local plainProfs, plainAll = profSig(plain), allSig(plain)
  local badField, quests, books, stocked = 0, 0, 0, 0
  for _, r in ipairs(plain.all) do
    local h = head(raw[r.id], 16)
    local bonding, buy, cnt, icon, starts = tonumber(h[11]), tonumber(h[13]), tonumber(h[14]), tonumber(h[15]), tonumber(h[16])
    local wantQuest = (r.class == 12 or bonding == 4 or starts ~= nil) or nil
    local slot, ilvl, req = tonumber(h[6]), tonumber(h[7]), tonumber(h[8])
    if r.bonding ~= bonding or r.buy ~= buy or r.buyCount ~= cnt or r.icon ~= icon or r.quest ~= wantQuest
      or r.startsQuest ~= (starts ~= nil or nil) or r.slot ~= slot or r.itemLevel ~= ilvl or r.reqLevel ~= req then
      badField = badField + 1
      if badField <= 3 then say("  11: " .. r.name .. " fields differ from the Items part's record") end
    end
    if r.quest then quests = quests + 1 end
    if r.class == 9 and r.subclass == 0 then books = books + 1 end
    for _, f in ipairs(r.from) do if f.how == "sell" and (f.stock or f.limited) then stocked = stocked + 1 end end
  end
  eq(badField, 0, "11: quest, startsQuest, bonding, buy, buyCount, icon, slot, itemLevel, reqLevel on every row are the Items part's record's")
  -- a world drop's level and "and up": the Compendium part's worldDrop, read back (review MF2)
  local wBad, wLevel, wUp = 0, 0, 0
  for _, r in ipairs(plain.all) do
    if r.world then
      local wd = C.worldDrop(r.id)
      if not (type(wd) == "table" and r.worldLevel == tonumber(wd.level) and r.worldUp == (wd.upward == 1 or nil)) then wBad = wBad + 1 end
      if r.worldLevel then wLevel = wLevel + 1 end
      if r.worldUp then wUp = wUp + 1 end
    elseif r.worldLevel or r.worldUp then
      wBad = wBad + 1
    end
  end
  eq(wBad, 0, "11: a world drop's level and \"and up\" are the Compendium part's, and only world drops have them")
  ok(wLevel > 0, "11: the Barrens' world drops carry a level (" .. wLevel .. ", " .. wUp .. " of them \"and up\")")
  ok(quests > 0, "11: the Barrens has quest items (" .. quests .. ")")
  -- a vendor line's stock: read back from the part's own sellsBy for one line that has it
  local stockSeen = 0
  for _, r in ipairs(plain.all) do
    for _, f in ipairs(r.from) do
      if f.how == "sell" and f.stock then
        for _, d in ipairs(C.sellsBy(f.npc) or {}) do
          if d.item == r.id then stockSeen = stockSeen + 1 eq(f.stock, tonumber(d.stock), "11: a vendor line's stock is the part's") break end
        end
        break
      end
    end
    if stockSeen >= 3 then break end
  end
  ok(stocked > 0 and stockSeen > 0, "11: vendor lines carry their stock (" .. stocked .. ", " .. stockSeen .. " read back)")
  say(("11: the Barrens: %d quest items, %d class books, %d vendor lines with a stock"):format(quests, books, stocked))
  -- the Items tab's part inside the job's own steps
  local T = hadTab
  if T == nil then dofile(ADDON .. "/HubTabItemsData.lua") T = NS.HubTabItemsData else NS.HubTabItemsData = T end
  HZ.reset() PD.reset()
  local j = HZ.start(BARRENS)
  local phases, tabSteps, maxAdd, last = {}, 0, 0, 0
  while true do
    local ph = j.phase
    phases[ph] = true
    local more = j.step()
    if ph == "tab" then tabSteps = tabSteps + 1 end
    if j.tab and j.tab.total - last > maxAdd then maxAdd = j.tab.total - last end
    if j.tab then last = j.tab.total end
    if not more then break end
  end
  ok(phases.tab and tabSteps > 0, "11: the job has a tab phase (" .. tabSteps .. " steps)")
  ok(type(j.tab) == "table" and j.tab.ready, "11: the Items-tab part is made and ordered by the job's end")
  eq(j.tab.total, #j.all, "11: every row was handed to the tab part")
  ok(maxAdd <= HZ.ROW_SLICE, "11: no step handed it more than ROW_SLICE rows (" .. maxAdd .. ")")
  eq(profSig(j), plainProfs, "11: the profession lines are exactly as without the tab part (the Professions tab reads them)")
  eq(allSig(j), plainAll, "11: the item rows are exactly as without it")
  eq(j.items and #j.items, plain.items and #plain.items, "11: the cut list is as without it")
  HZ.reset() PD.reset()
end

finish()
