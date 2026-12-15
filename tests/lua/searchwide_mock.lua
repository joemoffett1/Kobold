-- The search over every creature, item, quest and zone (ticket M1-038, notes/searchview.md "M1-038"). The whole addon
-- in .toc order on the shared stand-in client with the real shipped Kobold DB parts, the Items and World parts
-- too (Candle carries them since M1-033; tests/lua/kdb.lua loads only the core, Quests and Maps, so this file loads
-- the other two itself). Holds:
--   * the index: built in slices (never more than SV.BUDGET quests or SV.WORLD_BUDGET other names a slice), every
--     kind there, its build time and memory (printed: notes/searchview.md quotes them);
--   * ranking (exact, start, word start, inside, words apart; ties by quests first, then the sort key, then the
--     name) and grouping, on a ready-made stand-in list (SV.adopt, the shape M1-042 is to ship);
--   * the top N: a group's listed rows are exactly the first SV.MAX of a full sort done here the slow way;
--   * a keystroke: one pass in steps of at most SV.SCAN names; a letter typed onto the text is narrowed from the
--     last scan and gives the same answer as a whole scan; its time on the LuaJIT interpreter (jit.off) against the
--     frame budget; its garbage;
--   * the focus rule: searching, repainting, "Show all", opening a result never take nor drop the keyboard;
--   * a result opens its page through NS.Wiki.open(kind, id) when that kind of page is built; else today's click;
--   * a part not installed: that kind is not searched (Items absent: only the Quests part's quest items).
-- The data is rebuilt by other agents at times: a data file that fails to load is tried again (3 times); no exact
-- count is pinned.
--   luajit tests/lua/searchwide_mock.lua KoboldsCandle
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq
local say = function(s) io.stdout:write(s, "\n") end
local jitOff = rawget(_G, "jit") and jit.off
if jitOff then jit.off() end              -- the interpreter only: the game's Lua has no compiler either
-- a fine clock (os.clock counts whole milliseconds on Windows): the performance counter through LuaJIT's ffi
local nowMs = function() return os.clock() * 1000 end
do
  local okF, ffi = pcall(require, "ffi")
  if okF then
    local okC = pcall(ffi.cdef, "int QueryPerformanceCounter(int64_t *c); int QueryPerformanceFrequency(int64_t *f);")
    local cnt, frq = okC and ffi.new("int64_t[1]"), okC and ffi.new("int64_t[1]")
    if okC and pcall(function() return ffi.C.QueryPerformanceFrequency(frq) end) then
      local per = tonumber(frq[0]) / 1000
      nowMs = function() ffi.C.QueryPerformanceCounter(cnt) return tonumber(cnt[0]) / per end
    end
  end
end

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- ============================================================ 0. load, with the Items and World parts
local kdb = client.kdb
local function loadPart(part)
  local list = kdb.tocFiles(kdb.dir .. "/" .. part .. "/" .. part .. ".toc")
  if not list then return false, "no " .. part end
  for _, name in ipairs(list) do
    local chunk, err = loadfile(kdb.dir .. "/" .. part .. "/" .. name)
    if not chunk then return false, err end
    local okRun, e = pcall(chunk, part, {})
    if not okRun then return false, e end
  end
  return true
end
local function wait(sec) local t0 = os.clock() while os.clock() - t0 < sec do end end
local S, loaded, why
for attempt = 1, 3 do
  S = client.defaultState()
  S.player.side = "Horde"
  client.install(S)
  for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
  _G.UISpecialFrames = {}
  loaded, why = kdb.load(true)
  if loaded then loaded, why = loadPart("KoboldDB_Items") end
  if loaded then loaded, why = loadPart("KoboldDB_World") end
  if loaded then loaded, why = pcall(client.load, dir, files) end
  if loaded then break end
  say("  load attempt " .. attempt .. " failed (the data may be being rebuilt): " .. tostring(why))
  wait(3)
end
ok(loaded, "the addon and the data parts load: " .. tostring(why))
if not loaded then t.done("searchwide_mock") return end
client.login()
local NS = KoboldsCandleNS
local SV = NS.SearchView
local K = KoboldDB
ok(K.part("Items") ~= nil and K.part("Quests") ~= nil, "the Items and Quests parts are loaded")
local env = NS.env()
eq(env.side, "H", "a Horde character")

-- ============================================================ 1. the index in slices: time, memory, every kind
local SLOW0 = 5
local function mb(kb) return string.format("%.2f MB", kb / 1024) end
SV.reset()
NS.Names.reset()
collectgarbage("collect"); collectgarbage("collect")
local mem0 = collectgarbage("count")
local slices, worstMs, totalMs, fracs, memQuests = 0, 0, 0, {}, nil
local worldMs, worstWorld, questMs, worldSlices = 0, 0, 0, 0
local done = false
while not done and slices < 5000 do
  local t0 = nowMs()
  local frac
  done, frac = SV.step("H")
  local ms = nowMs() - t0
  totalMs = totalMs + ms
  if ms > worstMs then worstMs = ms end
  if memQuests then
    worldMs = worldMs + ms
    worldSlices = worldSlices + 1
    if ms > worstWorld then worstWorld = ms end
  else
    questMs = questMs + ms
  end
  slices = slices + 1
  fracs[#fracs + 1] = frac
  if not memQuests and SV.stats.built.H then
    collectgarbage("collect"); collectgarbage("collect")
    memQuests = collectgarbage("count") - mem0
  end
end
ok(done and SV.ready("H"), "the index is whole after " .. slices .. " slices")
local grows = true
for i = 2, #fracs do if fracs[i] < fracs[i - 1] then grows = false end end
ok(grows and fracs[#fracs] == 1, "its progress only grows, to 100% (\"Building the index ... 40%\")")
ok(SV.stats.most <= SV.BUDGET, "never more than SV.BUDGET quests a slice (" .. SV.stats.most .. ")")
ok(SV.stats.mostWorld <= SV.WORLD_BUDGET, "never more than SV.WORLD_BUDGET other names a slice (" .. SV.stats.mostWorld .. ")")
collectgarbage("collect"); collectgarbage("collect")
local memIndex = collectgarbage("count") - mem0
local c = SV.indexCounts("H")
local names = c.quests + c.creatures + c.items + c.zones
ok(c.quests > 5000, "every quest (" .. c.quests .. ")")
ok(c.creatures > 6000, "every creature and person of the Quests part (" .. c.creatures .. ")")
ok(c.items > 20000, "every item of the Items part (" .. c.items .. ")")
ok(c.zones > 100, "every zone (" .. c.zones .. ")")
eq(c.prebuilt, false, "built here (no ready-made list shipped yet)")
local memWorld = memIndex - (memQuests or 0)
say(string.format("  index: %d names (%d quests, %d creatures and people, %d items, %d zones); %d slices, %.0f ms in all,"
  .. " worst slice %.1f ms (LuaJIT interpreter): the quests' walk (as since wave C) %.0f ms, the world list %.0f ms, its"
  .. " worst slice %.1f ms; memory: the quests' walk %s (most of it the quest records the data"
  .. " addon decodes and keeps, shared with every view), the world list %s", names, c.quests,
  c.creatures, c.items, c.zones, slices, totalMs, worstMs, questMs, worldMs, worstWorld, mb(memQuests or 0), mb(memWorld)))
-- the average (a single slice can hold a pause of the collector, which no budget controls)
local avgWorld = worldMs / math.max(1, worldSlices)
-- information only (the wall clock; the slice's size is checked by count above: SV.WORLD_BUDGET)
say(string.format("  a slice of the world list: %.1f ms on average, %d slices; x%d = %.1f ms against a frame of %.1f ms (wall clock, information only)",
  avgWorld, worldSlices, SLOW0, avgWorld * SLOW0, 1000 / 60))
ok(memWorld < 6 * 1024, "the world list takes less than 6 MB here (" .. mb(memWorld) .. ")")
-- the world list's fast fold is Names.fold for every name of the data
do
  local differ, seen = 0, 0
  local function each(t)
    for _, v in pairs(t) do
      local a, b, len = v:find("^%[(%d+)'")
      if a then
        local name = v:sub(b + 1, b + tonumber(len))
        seen = seen + 1
        if SV.foldName(name) ~= SV.fold(name) then differ = differ + 1 if differ < 4 then say("  fold differs: " .. name) end end
      end
    end
  end
  each(K.raw.items.item)
  each(K.raw.quests.npcs)
  eq(differ, 0, "the list's fold equals Names.fold for all " .. seen .. " item and creature names")
end

-- ============================================================ 2. a search over every kind, grouped
SV.cache = {}
local res = SV.query("scarlet", env)
for _, g in ipairs({ "quests", "people", "items", "zones" }) do
  ok(res.found[g] > 0, "\"scarlet\" finds " .. g .. " (" .. res.found[g] .. ")")
end
-- items no quest uses are found now (the Items part): e.g. armour
local plainItems = 0
for _, r in ipairs(SV.rows(res, "items")) do if #r.quests == 0 then plainItems = plainItems + 1 end end
ok(plainItems > 0, "items no quest uses are found too (" .. plainItems .. " of " .. res.listed.items .. " listed)")
-- an item with quality: its line's colour comes from the Items part
local lines = SV.lines(res, env, { open = { items = true }, rows = {} })
local withQ = 0
for _, l in ipairs(lines) do if l.kind == "item" and l.quality then withQ = withQ + 1 end end
ok(withQ > 0, "item lines carry their quality (" .. withQ .. ")")
-- a creature no quest names: "Scarlet" monsters
local someCreature = false
for _, r in ipairs(SV.rows(res, "people")) do if #r.quests == 0 then someCreature = true end end
ok(someCreature, "creatures no quest names are found too")
local heads = {}
for _, l in ipairs(lines) do if l.kind == "head" then heads[#heads + 1] = l.text end end
eq(table.concat(heads, ","), "Quests,Creatures and people,Items,Zones", "four groups in order")
-- the count of a group is all its matches; Show all lists the best SV.MAX
local the = SV.query("the", env)
ok(the.found.items > SV.MAX and the.listed.items == SV.MAX, "\"the\": " .. the.found.items .. " items found, the best "
  .. the.listed.items .. " listed")
local tl = SV.lines(the, env, {})
local note
for _, l in ipairs(tl) do if (l.text or ""):find("^The first " .. SV.MAX .. " of %d+ are listed") then note = l end end
ok(note ~= nil, "and a line says only the first " .. SV.MAX .. " are listed")
-- but Quests lists every match, as before M1-038 (review: "the" showed all 1,126; M1-038 had cut it to 200)
ok(the.found.quests > SV.MAX and the.listed.quests == the.found.quests, "\"the\": Quests lists every match ("
  .. the.listed.quests .. " of " .. the.found.quests .. ")")
local qNote = false
for _, l in ipairs(tl) do if (l.text or ""):find(" of " .. the.found.quests .. " are listed", 1, true) then qNote = true end end
ok(not qNote, "and no \"first N\" line for Quests")

-- ============================================================ 3. the top N is the full sort's first N (never sorted whole)
do
  local function key(row) return row.score .. "|" .. (row.weight or 0) .. "|" .. (row.rk or 0) .. "|" .. row.sk end
  for _, text in ipairs({ "ore", "the", "kobold" }) do
    for _, g in ipairs({ "quests", "people", "items" }) do
      local saved = SV.MAX
      local cap = g == "quests" and SV.MAX_QUESTS or SV.MAX   -- Quests lists every match (as before M1-038)
      SV.MAX = 1e6
      SV.cache = {}
      local all = SV.query(text, env)
      local rows = {}
      for i, row in ipairs(SV.rows(all, g)) do rows[i] = row end
      SV.sortScored(rows)                         -- the slow way: every match sorted in full
      SV.MAX = saved
      SV.cache = {}
      local r = SV.query(text, env)
      eq(r.found[g], #rows, text .. ", " .. g .. ": the same count either way")
      local same = true
      for i, row in ipairs(SV.rows(r, g)) do if key(row) ~= key(rows[i]) then same = false end end
      ok(same and r.listed[g] == math.min(cap, #rows), text .. ", " .. g .. ": the " .. r.listed[g] .. " listed are the first of a full sort of "
        .. #rows)
    end
  end
  SV.cache = {}
end

-- ============================================================ 4. ranking and ties, on a ready-made stand-in list
do
  local saved = { SV.indexCounts("H") }
  local L = { n = 0, name = {}, kind = {}, id = {}, sort = {} }
  local function put(kind, id, name, sort)
    L.n = L.n + 1
    L.name[L.n], L.kind[L.n], L.id[L.n], L.sort[L.n] = SV.fold(name), kind, id, sort
  end
  -- creatures (kind 2), ids that do not exist in the data: a creature no data names is not listed (M1-050 fix round),
  -- so a stand-in names these for the length of this section
  local WDn = NS.WikiData
  local realName = WDn.creatureName
  WDn.creatureName = function(id) if id >= 900000 and id < 900100 then return "Stand-in " .. id end return realName(id) end
  put(2, 900001, "Kobold Tunneler", 5)
  put(2, 900002, "Tunnel Rat Kobold", 3)
  put(2, 900003, "Kobold", 9)
  put(2, 900004, "Kobolds Den Keeper", 1)
  put(2, 900005, "Rat of the Kobold Mine", 2)
  put(2, 900006, "Old Kobold", 2)
  put(2, 900007, "Old Kobold", 1)
  put(2, 900008, "Ankobold Spirit", 1)
  put(3, 900101, "Kobold Candle", 7)
  put(3, 900102, "Kobold Candle", 4)
  put(4, "m-kobold", "Kobold Burrows", 0)
  SV.reset()
  SV.readyMade = L
  local okBuild = SV.build("H")
  client.tick(30)
  ok(SV.ready("H") and SV.indexCounts("H").prebuilt == true, "a ready-made list is taken whole (SV.adopt)")
  local r = SV.query("kobold", env)
  local ids = {}
  for _, row in ipairs(SV.rows(r, "people")) do ids[#ids + 1] = row.id - 900000 end
  -- 3 exact; 4 then 1 start with it (sort key 1 before 5); 6 7 a word starts with it (7 before 6: sort key 1 < 2),
  -- then 2 5 (2: sort 3 after 5: sort 2); 8 inside a word
  eq(table.concat(ids, ","), "3,4,1,7,6,5,2,8", "exact, start, word start, inside; ties by the sort key, then the name")
  local apart = SV.query("rat kobold", env)
  local ap = {}
  for _, row in ipairs(SV.rows(apart, "people")) do ap[#ap + 1] = row.id - 900000 .. ":" .. row.score end
  eq(table.concat(ap, ","), "2:2,5:4", "\"Tunnel Rat Kobold\" holds the text (a word starts it), \"Rat of the Kobold Mine\" every word apart")
  local it = SV.rows(r, "items")
  eq(it[1] and it[1].id, 900102, "items: ties by the sort key (an item's 10 - quality: the better first)")
  eq(r.found.zones, 1, "a zone of the list is found")
  ok(r.found.quests + r.hidden > 0, "the quests come from the quests' walk when the list holds none ("
    .. r.found.quests .. " found, " .. r.hidden .. " of the other faction)")
  SV.readyMade = nil
  SV.reset()
  SV.build("H")
  client.tick(60)
  ok(SV.ready("H") and SV.indexCounts("H").prebuilt == false, "without it the list is built again here")
  ok(SV.adopt({ n = 3, name = { "a" }, kind = {}, id = {}, sort = {} }) == false, "a list with short arrays is refused")
  -- review: every entry is checked; a kind with no group (a later list's) is left out, never breaks a search
  ok(SV.adopt({ n = 2, name = { "kobold", 7 }, kind = { 2, 2 }, id = { 1, 2 }, sort = { 0, 0 } }) == false,
    "a list with a name that is not text is refused")
  ok(SV.adopt({ n = 2, name = { "kobold", "kobold" }, kind = { 2, nil }, id = { 1, 2 }, sort = { 0, 0 } }) == false,
    "a list with a hole in its kinds is refused")
  ok(SV.adopt({ n = 2, name = { "kobold x", "kobold y" }, kind = { 2, 5 }, id = { 900001, 77 }, sort = { 0, 0 } }) == true,
    "a list holding a kind with no group yet is taken")
  local r5 = SV.query("kobold", env)
  ok(not r5.building and r5.found.people == 1 and SV.total(r5) == 1 + r5.found.quests,
    "and a search over it lists the known kinds only, without an error (" .. SV.total(r5) .. " found)")
  WDn.creatureName = realName
  -- a creature in the list that no data names is left out (never an "npc <id>" row)
  ok(SV.adopt({ n = 2, name = { "kobold x", "kobold y" }, kind = { 2, 2 }, id = { 900001, 999999 }, sort = { 0, 0 } }) == true,
    "a list of two creatures no data names is taken")
  SV.cache = {}
  local r6 = SV.query("kobold", env)
  eq(r6.found.people, 0, "and neither is listed: a creature with no name anywhere is not shown")
  SV.reset()
  SV.build("H")
  client.tick(60)
end

-- ============================================================ 5. a keystroke: steps, narrowing, time, garbage
local function runJob(text, budget)
  local job = SV.start(text, env)
  local worst, steps, ms = 0, 0, 0
  while true do
    local t0 = nowMs()
    local d = job:step(budget)
    local s = nowMs() - t0
    ms = ms + s
    steps = steps + 1
    if s > worst then worst = s end
    if d or steps > 1000 then break end
  end
  return job, worst, steps, ms
end
local function sig(r)
  local o = {}
  for _, g in ipairs({ "quests", "people", "items", "zones" }) do
    local ids = {}
    for _, row in ipairs(SV.rows(r, g)) do ids[#ids + 1] = tostring(row.id or row.key) end
    o[#o + 1] = g .. "=" .. r.found[g] .. ":" .. table.concat(ids, ",")
  end
  return table.concat(o, " | ") .. " | hidden " .. r.hidden
end
do
  -- narrowed equals whole, letter by letter
  local same, narrowedSteps = true, 0
  local typed = { "sca", "scar", "scarl", "scarle", "scarlet", "scarlet m", "scarlet mo" }
  SV.cache = {}
  for _, text in ipairs(typed) do
    local job, _, steps = runJob(text)
    local a = sig(job.res)
    if job.narrowed then narrowedSteps = math.max(narrowedSteps, steps) end
    SV.NARROW = false
    SV.cache = {}
    local whole = runJob(text)
    SV.NARROW = true
    SV.cache = {}
    if sig(whole.res) ~= a then same = false say("  narrowed differs for " .. text) end
    -- keep the narrowed scan as the last one for the next letter
    runJob(text)
    SV.cache = {}
  end
  ok(same, "a letter typed onto the text: narrowed from the last scan, the same results as a whole scan")
  ok(SV.stats.narrowed > 0, "narrowing was used (" .. SV.stats.narrowed .. " of " .. SV.stats.scans .. " scans)")
  -- a scan takes ceil(names / SV.SCAN) steps, then the select
  SV.cache = {}
  SV.NARROW = false
  local job, _, steps = runJob("sca")
  SV.NARROW = true
  ok(steps >= math.ceil(names / SV.SCAN) + 1, "a whole scan is stepped (" .. steps .. " steps for " .. names .. " names)")
  ok(SV.stats.mostScores <= SV.SCAN, "no step looks at more than SV.SCAN names (" .. SV.stats.mostScores .. ")")
  -- backspace: a shorter text is a whole scan again (or the cache), never wrong
  SV.cache = {}
  local back = runJob("scarle")
  SV.cache = {}
  SV.NARROW = false
  local backWhole = runJob("scarle")
  SV.NARROW = true
  eq(sig(back.res), sig(backWhole.res), "a letter taken away gives the same as a whole scan")
end

-- time: each step of a keystroke, best of 3 runs, on the interpreter
local FRAME = 1000 / 60
local SLOW = 5              -- the game's Lua assumed up to 5 times slower than this interpreter (3 likely)
local timing = {}
local function timeTyping(word)
  local worstFirst, worstNext, allMs = 1e9, 1e9, 0
  for run = 1, 3 do
    SV.cache = {}
    SV.NARROW = false
    local _, w1, _, ms1 = runJob(word:sub(1, 3))      -- the first search: a whole scan
    SV.NARROW = true
    local wn, total = 0, ms1
    for i = 4, #word do
      SV.cache = {}
      local _, w, _, ms = runJob(word:sub(1, i))
      if w > wn then wn = w end
      total = total + ms
    end
    if w1 < worstFirst then worstFirst = w1 end
    if wn < worstNext then worstNext = wn end
    allMs = total
  end
  timing[#timing + 1] = string.format("%s: worst step of the first scan %.2f ms, of a later letter %.2f ms", word, worstFirst, worstNext)
  return worstFirst, worstNext
end
local worstAll = 0
for _, word in ipairs({ "scarlet", "runecloth", "the defias", "thrall", "ore", "kobold" }) do
  local a, b = timeTyping(word)
  worstAll = math.max(worstAll, a, b)
end
for _, line in ipairs(timing) do say("  " .. line) end
-- one whole pass in one go (the research's number): every name once
do
  local best = 1e9
  for _ = 1, 3 do
    SV.cache = {}
    SV.NARROW = false
    local _, _, _, ms = runJob("sca", 1e9)
    SV.NARROW = true
    if ms < best then best = ms end
  end
  say(string.format("  one whole pass over %d names and its select, in one step: %.2f ms (x3 = %.1f, x5 = %.1f ms in the game)",
    names, best, best * 3, best * 5))
end
-- information only (the wall clock; a step's size is checked by count above: SV.SCAN, and its cap by the stand-in
-- clock with the filter keys below)
say(string.format("  every step of a keystroke: worst %.2f ms, x%d = %.1f ms against a frame of %.1f ms (wall clock, information only)",
  worstAll, SLOW, worstAll * SLOW, FRAME))
-- the time cap of a name scan by the rule itself: a stand-in clock that has run out at once stops a step at its
-- first look (SV.CHECK names), so a whole pass takes about names / SV.CHECK steps, never one
do
  local oldClock, n = SV.clock, 0
  SV.clock = function() n = n + 1 return n * 1000 end
  SV.cache = {}
  SV.NARROW = false
  local job, _, steps = runJob("sca", 1e9)
  SV.NARROW = true
  SV.clock = oldClock
  ok(job.done and steps >= math.floor(names / SV.CHECK), "a name scan stops on the stand-in clock every SV.CHECK names ("
    .. steps .. " steps for " .. names .. " names, budget 1e9)")
end

-- garbage: what one keystroke leaves behind (the collector stopped while it runs)
do
  local function garbage(text, prev)
    SV.cache = {}
    if prev then runJob(prev) end                  -- the last scan to narrow from
    SV.cache = {}
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    runJob(text)
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    return kb
  end
  local g1 = garbage("sca")
  local g2 = garbage("scarl", "scar")
  local g3 = garbage("the")
  local g4 = garbage("kobold", "kobol")
  say(string.format("  garbage a keystroke: \"sca\" (whole scan) %.1f KB, \"scarl\" (narrowed) %.1f KB, \"the\" %.1f KB, \"kobold\" %.1f KB",
    g1, g2, g3, g4))
  -- what is left is the result itself: its tables, the best SV.MAX of each group (numbers), the SV.CAP rows of each
  -- group made for the lines (a person's or an item's quest lists); the scan's buffers and heaps are reused
  ok(g2 < 32 and g4 < 32, string.format("a narrowed keystroke allocates little (%.1f, %.1f KB)", g2, g4))
  ok(g1 < 48 and g3 < 96, string.format("a whole scan too: the buffers are reused (%.1f, %.1f KB)", g1, g3))
end

-- ============================================================ 6. the focus rule, through the real window
do
  local W = NS.Window
  local st = W.state
  -- every edit box behaves as the game's where it matters: who has the keyboard
  local focused
  local boxes = {}
  for _, f in ipairs(client.frames) do if f.kind == "EditBox" or f.objectType == "EditBox" then boxes[#boxes + 1] = f end end
  local probe = CreateFrame("EditBox", nil, UIParent)
  probe.SetFocus = function(self) focused = self end
  probe.ClearFocus = function(self) if focused == self then focused = nil end end
  probe.HasFocus = function(self) return focused == self end
  probe:SetFocus()
  local src = io.open(dir .. "/SearchView.lua", "r"):read("*a")
  ok(not src:find("SetFocus", 1, true) and not src:find("ClearFocus", 1, true) and not src:find("EnableKeyboard", 1, true),
    "SearchView.lua never calls SetFocus, ClearFocus or EnableKeyboard")
  W.toggle(true)
  for _, text in ipairs({ "sca", "scar", "scarlet", "kobold", "zqxjvw", "" }) do
    st:setFind(text)
    client.run(0.3)
  end
  ok(probe:HasFocus(), "typing, searching and repainting never take the keyboard from the box that has it")
  st:setFind("scarlet")
  client.run(0.3)
  local V = SV.view
  local more
  for _, l in ipairs(V.lines) do if l.kind == "more" then more = l break end end
  if more then SV.activate(more, "LeftButton") end
  client.run(0.1)
  ok(probe:HasFocus(), "\"Show all\" does not take the keyboard")
  -- the Wiki: a stand-in that records, every kind built
  local realWiki = NS.Wiki
  local opened = {}
  local NOT_BUILT = { place = true, dungeon = true, battleground = true }
  NS.Wiki = { open = function(kind, id) opened[#opened + 1] = kind .. " " .. tostring(id) return true end,
    registered = function(kind) return not NOT_BUILT[kind] and {} or nil end }
  local function first(kind) for _, l in ipairs(V.lines) do if l.kind == kind then return l end end end
  local q, p, it, z = first("quest"), first("person"), first("item"), first("zone")
  local nq = #opened
  SV.activate(q, "LeftButton")
  ok(#opened == nq and SV.view.lastAction == "quest " .. tostring(q and q.quest),
    "a quest opens beside the view, never its page, even with every kind built (regression 2026-12-13)")
  SV.activate(p, "LeftButton")
  eq(opened[#opened], "creature " .. tostring(p and p.npc), "a creature or person: NS.Wiki.open(\"creature\", id)")
  SV.activate(it, "LeftButton")
  eq(opened[#opened], "item " .. tostring(it and it.item), "an item: NS.Wiki.open(\"item\", id)")
  local n0 = #opened
  SV.activate(p, "RightButton")
  eq(#opened, n0, "a right click on a person folds their quests in place (no page)")
  SV.activate(z, "LeftButton")
  eq(#opened, n0, "a kind of page not built yet (here: place, dungeon, battleground) keeps today's click")
  -- the kinds are the Compendium's (notes/wiki.md: quest, creature, item, place); a zone is a place by its map number
  eq(SV.WIKI_KIND.zones, "place", "a zone result opens page kind \"place\"")
  eq(SV.placeId("m1429"), 1429, "by its map number (\"m1429\" -> 1429), as the Compendium's links name a place")
  NS.Wiki.registered = function() return {} end
  -- the section pages (2026-12-13): a dungeon or raid opens its dungeon page, a battleground its battleground page,
  -- any other zone its place page; a kind not registered falls back to the place page, then to today's click
  local function zoneKind(key) local r = KoboldDB.zone(key) return r and r.kind end
  -- the host (fix round of the wiring review): typed in Candle's own bar, a zone result opens Candle's Zone view with
  -- every page kind built; handed on by the Compendium's search box (SV.fromCompendium), it opens the page
  local function zoneLine(text, want, own)
    st:setFind(text)
    SV.fromCompendium(not own and text or nil)
    client.run(0.3)
    for _, l in ipairs(SV.view.lines) do if l.kind == "zone" and want(l.zone) then return l end end
  end
  do
    local own = zoneLine("scholomance", function(k) return zoneKind(k) == "dungeon" end, true)
    local nOwn = #opened
    SV.activate(own, "LeftButton")
    eq(#opened, nOwn, "Candle's own search: a dungeon's zone line opens no Compendium page")
    eq(SV.view.lastAction, "zone " .. tostring(own and own.zone), "Candle's own search: it opens Candle's Zone view")
  end
  local plain = zoneLine("elwynn", function(k) return zoneKind(k) == "zone" end)
  eq(SV.host(), "compendium", "the Compendium's search box handed the text on")
  SV.activate(plain, "LeftButton")
  eq(opened[#opened], "place " .. tostring(plain and SV.placeId(plain.zone)), "a zone: NS.Wiki.open(\"place\", its map number)")
  ok(plain and type(SV.placeId(plain.zone)) == "number", "a map's zone opens with a number ("
    .. tostring(plain and plain.zone) .. " -> " .. tostring(plain and SV.placeId(plain.zone)) .. ")")
  local dun = zoneLine("scholomance", function(k) return zoneKind(k) == "dungeon" end)
  ok(dun ~= nil, "a dungeon is found as a zone result")
  SV.activate(dun, "LeftButton")
  eq(opened[#opened], "dungeon " .. tostring(dun and NS.WikiDungeon.keyOf(dun.zone)), "a dungeon: NS.Wiki.open(\"dungeon\", its key)")
  local raid = zoneLine("onyxia", function(k) return zoneKind(k) == "raid" end)
  ok(raid ~= nil, "a raid is found as a zone result")
  SV.activate(raid, "LeftButton")
  eq(opened[#opened], "dungeon " .. tostring(raid and raid.zone), "a raid: its dungeon page")
  -- (here without the Compendium part: the battlegrounds are the zones of kind "battleground"; Darkspear Islands, a
  -- zone of kind "zone", is a battleground only with the part's table: search_mock checks it with the part)
  for _, name in ipairs({ "warsong", "alterac valley" }) do
    local bg = zoneLine(name, function(k) return NS.WikiPvpData.find(k) ~= nil end)
    ok(bg ~= nil, name .. ": found as a zone result")
    SV.activate(bg, "LeftButton")
    eq(opened[#opened], "battleground " .. tostring(bg and bg.zone), name .. ": NS.Wiki.open(\"battleground\", its key)")
  end
  NOT_BUILT = { dungeon = true, battleground = true }
  NS.Wiki.registered = function(kind) return not NOT_BUILT[kind] and {} or nil end
  SV.activate(dun, "LeftButton")
  eq(opened[#opened], "place " .. tostring(dun and SV.placeId(dun.zone)), "no dungeon page: a dungeon opens its place page")
  NOT_BUILT = { place = true, dungeon = true, battleground = true }
  NS.Wiki.registered = function(kind) return not NOT_BUILT[kind] and {} or nil end
  st:setFind("scarlet")
  client.run(0.3)
  ok(probe:HasFocus(), "opening a result does not take the keyboard")
  -- an error in Wiki.open is caught, and the click does what it did before
  local caught = {}
  local realCaught = NS.caught
  NS.caught = function(where) caught[#caught + 1] = where end
  NS.Wiki = { open = function() error("stand-in page failure") end }
  local before = SV.view.ui.rows[it.key]
  SV.activate(first("item"), "LeftButton")
  ok(#caught == 1 and SV.view.ui.rows[it.key] ~= before, "a failing Wiki.open is caught and the item unfolds as before")
  NS.caught = realCaught
  NS.Wiki = nil
  SV.activate(first("quest"), "LeftButton")
  ok(SV.view.lastAction and SV.view.lastAction:find("^quest ") ~= nil, "no Wiki: a quest opens beside the view as before")
  NS.Wiki = realWiki
  st:setFind("")
  client.run(0.2)
  W.toggle(false)
end

-- ============================================================ 6b. the real top box while a sliced scan runs (review)
-- The stand-in C_Timer runs After(0) chains inside one tick, so above a whole scan ends in one "frame". Here After(0)
-- waits for the next frame (as in the game) and frames are 1/60 s: the scan is truly spread over frames, the player
-- keeps typing into the window's own top box while it runs, and a newer text supersedes the running scan.
do
  local W, Panel = NS.Window, NS.Panel
  local st = W.state
  local V = SV.view
  W.toggle(true)
  st:setFind("")
  client.run(0.3)
  local top = W.built().search
  ok(type(top) == "table", "the window's top search box is there")
  local focused, sets = nil, 0
  top.text = top.GetText and top:GetText() or ""
  top.SetFocus = function(self) focused = self end
  top.ClearFocus = function(self) if focused == self then focused = nil end end
  top.HasFocus = function(self) return focused == self end
  top.GetText = function(self) return self.text end
  top.SetText = function(self, s)
    if focused == self then sets = sets + 1 end
    s = tostring(s or "")
    if s == self.text then return end
    self.text = s
    local fn = self.scripts and self.scripts.OnTextChanged
    if type(fn) == "function" then fn(self, false) end
  end
  local function key(ch) top.text = top.text .. ch top.scripts.OnTextChanged(top, true) end
  local CT, realAfter, realWait = _G.C_Timer, _G.C_Timer.After, Panel.FIND_WAIT
  local FR = 1 / 60
  CT.After = function(sec, fn) realAfter(math.max(sec or 0, FR), fn) end
  Panel.FIND_WAIT = 0.02                  -- the box's wait ends while the older scan still runs
  SV.NARROW, SV.cache = false, {}
  local shown = {}                        -- every result the view showed, in order
  local scanFrames, lastShown = 0, nil
  local function frame()
    client.run(FR, FR)
    if V.job then scanFrames = scanFrames + 1 end
    local r = V.res
    if type(r) == "table" and r.text and r ~= lastShown then lastShown = r shown[#shown + 1] = r.text end
  end
  local fn = top.scripts.OnMouseDown
  if type(fn) == "function" then fn(top, "LeftButton") end
  top:SetFocus()
  for _, ch in ipairs({ "s", "c", "o" }) do key(ch) frame() end
  for _ = 1, 4 do frame() end             -- the wait ends; the scan of "sco" starts and steps
  local midScan = V.job ~= nil and V.job.res.text == "sco"
  ok(midScan, "a scan of \"sco\" is running, spread over frames (" .. scanFrames .. " frames so far)")
  local steps0 = midScan and V.job.steps or 0
  key("u")                                -- typed while it runs
  ok(top:HasFocus() and top.text == "scou", "the box keeps the keyboard and the letter mid-scan")
  for _ = 1, 3 do frame() end
  key("r")
  for _ = 1, 60 do frame() end
  eq(top.text, "scour", "every letter typed during the scans is in the box")
  ok(top:HasFocus(), "the box still has the keyboard after scans, repaints and results arriving")
  eq(sets, 0, "the addon never set the box's text while it had the keyboard")
  eq(V.res and V.res.text, "scour", "the result shown is the newest text's")
  local stale = false
  for _, s in ipairs(shown) do if s == "sco" or s == "scou" then stale = true end end
  ok(not stale, "a superseded scan never showed its results (shown: " .. table.concat(shown, ", ") .. ")")
  ok(steps0 >= 1 and scanFrames >= 3, "the scans really ran over several frames (" .. scanFrames .. ")")
  say("  the top box during sliced scans: " .. scanFrames .. " frames with a scan running; results shown in turn: "
    .. table.concat(shown, ", "))
  -- Enter mid-scan: searches the text now and gives the keyboard back; Escape gives it back
  SV.cache = {}
  key("g")
  top.scripts.OnEnterPressed(top)
  ok(not top:HasFocus(), "Enter gives the keyboard back")
  eq(st.find, "scourg", "Enter searches the text at once")
  for _ = 1, 60 do frame() end
  eq(V.res and V.res.text, "scourg", "and its result is shown")
  top:SetFocus()
  key("e")
  frame() frame()
  top.scripts.OnEscapePressed(top)
  ok(not top:HasFocus(), "Escape gives the keyboard back")
  eq(top.text, "scourge", "and leaves the text")
  for _ = 1, 60 do frame() end
  CT.After, Panel.FIND_WAIT, SV.NARROW = realAfter, realWait, true
  st:setFind("")
  client.run(0.3)
  W.toggle(false)
end

-- ============================================================ 7. a part not installed is not searched
do
  local items = K.parts.Items
  K.parts.Items = nil
  SV.reset()
  SV.build("H")
  client.tick(60)
  local c2 = SV.indexCounts("H")
  ok(SV.ready("H") and c2.items > 0 and c2.items < c.items, "without the Items part: only the Quests part's quest items ("
    .. c2.items .. " of " .. c.items .. ")")
  local r = SV.query("scarlet", env)
  ok(r.found.items > 0, "and they are still found")
  -- the part loads late (review: it was not searched until /reload): the next search finds the index stale and
  -- builds it again, a slice a frame
  K.parts.Items = items
  local r2 = SV.query("scarlet", env)
  ok(r2.building == true, "a part that registered after the index was built: the next search rebuilds first")
  SV.build("H")
  client.tick(60)
  local c3 = SV.indexCounts("H")
  eq(c3.items, c.items, "and the late part's items are in the index (" .. c3.items .. ")")
  ok(SV.query("scarlet", env).found.items > r.found.items, "and found")
  SV.reset()
end

-- ============================================================ 8. what the search leaves out (M1-021-D4; review MUST-FIX)
do
  -- the temporary junk rule: the workshop's is_junk (kobold-db/build/compendium_rules.py), ported; real names
  local junk = { "TEST Ragnaros Hammer", "Monster - Mace, Thrall's Hammer", "Deprecated Elwynn Trout", "Fast Test Staff",
    "Staff of Spell Penetration - Fire (TEST)", "Test Stamina Chest", "Deprecated [PH] Redridge Rye",
    "[PH] Mail Boots of the Shining Dawn", "UNUSED", "Shambling Skeleton UNUSED", "TEST WOLF (ALPHA FIRST)",
    "PvP Tower Credit Marker", "Trigger Guse", "Skyborne Test", "<TXT>Plaguewood Capture Quest Doodad",
    "Silithus Dust Turnin Quest Doodad Horde", "[DNT] Kill Credit: The Doors", "Credit", "DNT KILL CREDIT",
    "Monster - Item, Ahn'Qiraj Held Scepter" }
  local kept = { "Test of Faith", "Test of Lore", "The Gordok Taste Test", "Toxic Test", "High Test Eternium Fishing Line",
    "Old Murk-Eye", "Tari'qa", "Testament of Hope", "Rexxar's Testament", "Unstable Trigger",
    "Craftsman's Writ: Unstable Trigger", "Taste Testing", "Testing an Enemy's Strength", "The Test of Skulls, Scryer",
    "Old Skull", "Big Bag o' Gold", "Kor'gresh Coldrage", "Grizzly Pants", "Ragnaros", "Kel'Thuzad" }
  local bad = {}
  for _, n in ipairs(junk) do if not SV.junkName(n) then bad[#bad + 1] = n end end
  for _, n in ipairs(kept) do if SV.junkName(n) then bad[#bad + 1] = n end end
  eq(table.concat(bad, "; "), "", #junk .. " junk names and " .. #kept .. " real names judged as the workshop judges them")
  SV.reset()
  SV.build("H")
  client.tick(60)
  local c4 = SV.indexCounts("H")
  say("  left out by the junk rule: " .. c4.junk .. " names; left by hidden(): " .. c4.hidden .. " (no hidden() yet)")
  -- the rule (re-pinned 2026-12-13, snapshot kobold-2026-12-13h: the parts now ship almost no junk, so no count is
  -- pinned): whatever the index holds, no name the junk rule matches is ever shown in the results, in Candle's own
  -- search or the Compendium's; SV.junkName stays the fallback filter
  do
    local shown, junkShown, firstJunk = 0, 0, nil
    for _, word in ipairs({ "test", "deprecated", "unused", "credit", "monster", "[ph]", "dnt", "doodad", "trigger",
        "marker", "world", "trainer" }) do
      for _, opts in ipairs({ false, { wide = true } }) do
        SV.cache = {}
        local r = SV.query(word, env, opts or nil)
        for _, g in ipairs(SV.GROUP) do
          if r[g] then
            for _, row in ipairs(SV.rows(r, g, 200)) do
              local nm = row.data or row.name
              if type(nm) == "string" then
                shown = shown + 1
                if SV.junkName(nm) then junkShown = junkShown + 1 firstJunk = firstJunk or (g .. " " .. nm) end
              end
            end
          end
        end
      end
    end
    ok(shown > 100, "the junk-prone words still find real names (" .. shown .. " rows)")
    eq(junkShown, 0, "no name the junk rule matches is shown in any result (" .. tostring(firstJunk) .. ")")
  end
  -- the fallback filter still acts on the index built here (no part's list): what it leaves out is counted
  ok(c4.junk >= 0 and c4.junk == (SV.indexCounts("H").junk), "the junk rule's count is kept (" .. c4.junk .. ")")
  local function finds(text, g, name)            -- by name, or by id when `name` is a number
    SV.cache = {}
    local r = SV.query(text, env)
    for _, row in ipairs(SV.rows(r, g)) do
      if (row.data or row.name) == name or row.id == name or row.key == name then return true end
    end
    return false
  end
  ok(not finds("deprecated elwynn trout", "items", "Deprecated Elwynn Trout"), "\"Deprecated Elwynn Trout\" is not found")
  ok(not finds("ragnaros hammer", "items", "TEST Ragnaros Hammer"), "\"TEST Ragnaros Hammer\" is not found")
  ok(not finds("thrall's hammer", "items", "Monster - Mace, Thrall's Hammer"), "\"Monster - Mace, Thrall's Hammer\" is not found")
  ok(finds("murk-eye", "people", "Old Murk-Eye"), "\"Old Murk-Eye\" (a real name) is found")
  ok(finds("high test", "items", "High Test Eternium Fishing Line"), "\"High Test Eternium Fishing Line\" is found")
  -- Kobold DB packs no left-out creature into any part since its third round (build/left_out.py): Ragnaros 11502
  -- (Molten Core, closed) is not in the Quests part, so even without the Compendium part he is not found
  ok(not finds("ragnaros", "people", 11502), "Ragnaros 11502 (closed content) is not found, even without the part")
  ok(not finds("ragnaros", "people", "Ragnaros"), "no Ragnaros of any id")

  -- the seam: NS.WikiData.hidden(kind, id), the Compendium's kind names; appearing later rebuilds the index
  local WD = NS.WikiData or {}
  NS.WikiData = WD
  local real = WD.hidden
  local kinds = {}
  WD.hidden = function(kind, id)
    kinds[kind] = (kinds[kind] or 0) + 1
    return (kind == "creature" and (id == 11502 or id == 14834 or id == 15990 or id == 448)) or (kind == "place" and id == "m1429")
      or (kind == "quest" and id == 7) or false
  end
  local r = SV.query("ragnaros", env)
  ok(r.building == true, "hidden() that appears after the index was built: the next search rebuilds first")
  SV.build("H")
  client.tick(60)
  ok(SV.ready("H"), "and the index is whole again")
  eq((kinds.quest or 0) > 5000 and (kinds.creature or 0) > 6000 and (kinds.item or 0) > 20000 and (kinds.place or 0) > 100,
    true, "hidden() is asked for every name with the Compendium's kinds (quest " .. tostring(kinds.quest) .. ", creature "
    .. tostring(kinds.creature) .. ", item " .. tostring(kinds.item) .. ", place " .. tostring(kinds.place) .. ")")
  ok(not finds("ragnaros", "people", 11502), "with hidden(): Ragnaros 11502 is not found")
  -- the stand-in also hides Hogger 448, a creature the parts still ship: the seam can fail on a real row
  ok(not finds("hogger", "people", 448), "with hidden(): Hogger 448 (the stand-in hides him) is not found")
  ok(finds("onyxia", "people", 10184), "(a creature the stand-in does not hide, Onyxia 10184, still is)")
  ok(not finds("hakkar", "people", 14834) and not finds("kel'thuzad", "people", 15990),
    "nor Hakkar 14834 nor Kel'Thuzad 15990")
  ok(not finds("elwynn forest", "zones", "Elwynn Forest"), "a place hidden by its zone key (\"m1429\", as the part lists zone keys; 2026-12-13) is not found")
  ok(finds("westfall", "zones", "Westfall"), "other places still are")
  eq(SV.indexCounts("H").hidden >= 2, true, "and counted (" .. SV.indexCounts("H").hidden .. ": Hogger, Elwynn Forest)")
  WD.hidden = real
  ok(SV.fresh() == true, "hidden() going away rebuilds too")
  SV.reset()
end

-- ============================================================ 9. the real Compendium part (M1-053)
-- Everything above ran without KoboldDB_Compendium (the junk rule as the fallback). Loaded late here, as a part
-- that registers after the index was built: the index is built again; the part's lists leave out the closed content
-- and the junk creatures and items; quests keep the junk rule (the part lists no junk quest).
do
  local WD = NS.WikiData
  SV.reset()
  SV.build("H")
  client.tick(60)
  ok(SV.ready("H") and not SV.compendiumThere(), "without the part: the index is whole, the junk rule applies")
  local okC, whyC = loadPart("KoboldDB_Compendium")
  ok(okC and K.part("Compendium") ~= nil and SV.compendiumThere(), "the Compendium part loads late: " .. tostring(whyC))
  local function finds(text, g, name)
    SV.cache = {}
    local r = SV.query(text, env)
    for _, row in ipairs(SV.rows(r, g)) do
      if (row.data or row.name) == name or row.id == name or row.key == name then return true end
    end
    return false
  end
  local r = SV.query("ragnaros", env)
  ok(r.building == true, "the part appearing after the index was built: the next search rebuilds first")
  SV.build("H")
  client.tick(60)
  ok(SV.ready("H"), "and the index is whole again")
  local c = SV.indexCounts("H")
  say("  with the part: left out by its list " .. c.hidden .. " names, by the junk rule (quests only) " .. c.junk)
  -- the part's ready-made search list (DataSearch.lua, M1-042) is adopted when there: its names are left out already
  ok(c.hidden > 1000 or c.prebuilt, "the part's list leaves out more than 1,000 names (" .. c.hidden .. "), or the "
    .. "part's ready-made search list, filtered already, is adopted (" .. tostring(c.prebuilt) .. ")")
  ok(c.junk < 200, "the junk rule now applies to quests only (" .. c.junk .. " names)")
  ok(not finds("ragnaros", "people", 11502), "Ragnaros 11502 is not found")
  ok(not finds("hakkar", "people", 14834), "Hakkar 14834 is not found")
  ok(not finds("kel'thuzad", "people", 15990), "Kel'Thuzad 15990 is not found")
  ok(not finds("lord kazzak", "people", 12397), "Lord Kazzak 12397 is not found")
  ok(finds("onyxia", "people", 10184), "Onyxia 10184 is found")
  ok(finds("8181", "quests", 8181) or finds("confront yeh'kinya", "quests", 8181), "Confront Yeh'kinya 8181 is found")
  ok(not finds("deprecated elwynn trout", "items", "Deprecated Elwynn Trout"), "a junk item stays out (the part's list)")
  ok(finds("murk-eye", "people", "Old Murk-Eye"), "\"Old Murk-Eye\" (a real name) is still found")
  ok(WD.hidden("creature", 11502) == true and WD.hidden("creature", 10184) == false, "WikiData.hidden answers from the part")
  -- with the part's battleground table: Darkspear Islands (a zone of kind "zone") opens its battleground page
  do
    SV.cache = {}
    local dsi
    for _, row in ipairs(SV.rows(SV.query("darkspear islands", env), "zones")) do
      if row.name == "Darkspear Islands" then dsi = row.key end
    end
    ok(dsi ~= nil, "Darkspear Islands is found as a zone (" .. tostring(dsi) .. ")")
    -- PD.list is kept from its first call (here before the part loaded late; in game the part loads with the addon):
    -- the search opens the battleground page exactly when the PvP section knows the zone as a battleground
    local PV = NS.WikiPvpData
    local known = PV.find(dsi) ~= nil
    say("  Darkspear Islands: the PvP list " .. (PV.list().withPart and "has" or "was kept without") .. " the part's table")
    local k, id = SV.zonePage(dsi)
    eq(k and (k .. " " .. tostring(id)), known and ("battleground " .. tostring(dsi)) or ("place " .. tostring(SV.placeId(dsi))),
      "Darkspear Islands opens the page the PvP section gives it")
  end
  SV.reset()
end

-- ============================================================ 10. the Compendium's search: groups and filter keys (M1-050)
-- The Compendium part is loaded (section 9). The Compendium's search (opts.wide: SV.host() == "compendium") lists the
-- prototype's groups (factions, classes, races, professions; dungeons and raids, battlegrounds apart from places) and
-- takes the prototype's filter keys (NS.SearchKeys). Candle's own search (no opts) stays as it was: four groups, no key
-- parsed. Each check is pinned to a rule and to ids, never to a count of the data.
do
  pcall(loadPart, "KoboldDB_Crafts")
  local SK = NS.SearchKeys
  ok(type(SK) == "table" and type(SK.parse) == "function", "SearchKeys.lua is loaded")
  SV.reset()
  SV.build("H")
  client.tick(80)
  ok(SV.ready("H"), "the index is whole")
  local WIDE = { wide = true }
  -- a search stepped as the window steps it: every step's time and the garbage of the whole search
  local function run(text, opts)
    SV.cache = {}
    collectgarbage("collect")
    local m0 = collectgarbage("count")
    local job = SV.start(text, env, opts)
    local most, steps, guard = 0, 0, 0
    while true do
      local t0 = nowMs()
      local d = job:step()
      local ms = nowMs() - t0
      if ms > most then most = ms end
      steps = steps + 1
      guard = guard + 1
      if d or guard > 100000 then break end
    end
    local m1 = collectgarbage("count")
    return job.res, most, steps, m1 - m0
  end
  local function has(res, g, id)
    for _, row in ipairs(SV.rows(res, g)) do if row.id == id or row.key == id then return true end end
    return false
  end
  -- the grammar, the prototype's parse() (search.js)
  local p = SK.parse('kind:item zone:"Western Plaguelands" level:20-30 sword')
  eq(#p.toks, 3, "three keys parsed")
  eq(p.text, "sword", "the plain words left for the name")
  eq(p.toks[1].v[1], "Item", "kind:item canonised to Item")
  eq(p.toks[2].v[1], "Western Plaguelands", "a quoted zone kept whole")
  ok(p.toks[3].num and p.toks[3].op == "-" and p.toks[3].a == 20 and p.toks[3].b == 30, "level:20-30 a range")
  p = SK.parse("level>=55 -kind:quest,creature sell<=50s armor:300")
  ok(p.toks[1].op == ">=" and p.toks[1].a == 55, "level>=55")
  ok(p.toks[2].neg and #p.toks[2].v == 2 and p.toks[2].v[2] == "Creature", "a minus and two values: not quest or creature")
  ok(p.toks[3].op == "<=" and p.toks[3].a == 5000, "sell<=50s is 5000 copper")
  eq(SK.parse("sell>=1.5").toks[1].a, 15000, "a bare number is gold (sell>=1.5 is 1g 50s)")
  eq(#SK.parse("sell>=1g50s").toks, 0, "two units in one number are not a number (the prototype's pnum)")
  ok(p.toks[4].op == "=" and p.toks[4].a == 300, "armor:300 exact")
  p = SK.parse('"the scarlet" k:bg lvl:57 t:cloth q:epic s:back c:mage from:vendor r:trainer side:horde rank:boss m:health d:"linen cloth"')
  local keys = {}
  for _, tk in ipairs(p.toks) do keys[#keys + 1] = tk.k end
  eq(table.concat(keys, " "), "name kind level type quality slot class source role side rank measured drops",
    "every short spelling of the prototype's keys")
  eq(p.toks[2].v[1], "Battleground", "bg is Battleground (KSYN)")
  local label, words = SK.chipText(SK.parse("-kind:item,recipe").toks[1])
  eq(label .. " " .. words, "Kind is not Item or Recipe", "a chip reads as the prototype's")
  label, words = SK.chipText(SK.parse("level:20-29").toks[1])
  eq(label .. " " .. words, "Level 20 to 29", "a range chip")
  ok(not SK.hasKey("hogger") and SK.hasKey("hogger z:elwynn"), "plain words are not keys")

  -- Candle's own search: no key parsed, its four groups
  local r = run("kind:item linen")
  ok(r.filter == nil and r.wide == nil, "Candle's own search parses no key")
  ok(r.found.factions == nil, "and has no Factions group")

  -- the groups of the Compendium's search
  r = run("warrior", WIDE)
  ok(r.wide and has(r, "classes", 1), "Warrior is found as a class")
  r = run("tauren", WIDE)
  ok(has(r, "races", 6), "Tauren is found as a race")
  r = run("blacksmithing", WIDE)
  ok(has(r, "profs", 164), "Blacksmithing is found as a profession")
  r = run("argent dawn", WIDE)
  ok(has(r, "factions", 529), "Argent Dawn 529 is found as a faction (the list's kind 5)")
  r = run("scholomance", WIDE)
  ok((r.found.dungeons or 0) >= 1 and (r.found.zones or 0) == 0 or has(r, "dungeons", "m1007") or (r.found.dungeons or 0) >= 1,
    "Scholomance is under Dungeons and raids (" .. tostring(r.found.dungeons) .. ")")
  r = run("warsong", WIDE)
  ok((r.found.bgs or 0) >= 1, "Warsong Gulch is under Battlegrounds (" .. tostring(r.found.bgs) .. ")")
  -- the head lines follow the prototype's titles and order
  local heads = {}
  for _, l in ipairs(SV.lines(run("dawn", WIDE), env, {})) do if l.kind == "head" then heads[#heads + 1] = l.title or l.text end end
  say("  heads for \"dawn\": " .. table.concat(heads, " | "))
  -- a hidden faction, class or creature is never listed
  local WD = NS.WikiData
  local oldH = WD.hidden
  WD.hidden = function(kind, id) if kind == "faction" and id == 529 then return true end return oldH and oldH(kind, id) end
  SV.fresh(); SV.reset(); SV.build("H"); client.tick(80)
  r = run("argent dawn", WIDE)
  ok(not has(r, "factions", 529), "a faction hidden() names is not listed")
  WD.hidden = oldH
  SV.fresh(); SV.reset(); SV.build("H"); client.tick(80)

  -- the filters, each tested against the record it reads
  local K = rawget(_G, "KoboldDB")
  local function each(res, g, fn)
    local n, bad = 0, 0
    for _, row in ipairs(SV.rows(res, g, 200)) do n = n + 1 if not fn(row) then bad = bad + 1 end end
    return n, bad
  end
  local most, mostText = 0, ""
  local function track(res, ms)
    if ms > most then most, mostText = ms, tostring(res and res.text) end
    return res
  end
  local items = K.raw.items.item
  local F = K.raw.items.fields.item
  local function fieldOf(id, name)
    local s = items[id]
    if not s then return nil end
    local idx
    for i, f in ipairs(F) do if f == name then idx = i end end
    local buf = {}
    SK.readFields(s, idx, buf)
    return buf[idx]
  end
  local t0 = nowMs()
  local res, ms, steps, kb = run("kind:item quality:epic slot:back", WIDE)
  track(res, ms)
  say(string.format("  kind:item quality:epic slot:back: %d found, %d steps, longest %.2f ms, garbage %.0f KB, total %.0f ms",
    SV.total(res), steps, ms, kb, nowMs() - t0))
  local n, bad = each(res, "items", function(row) return fieldOf(row.id, "quality") == 4 and fieldOf(row.id, "slot") == 16 end)
  ok(n > 0 and bad == 0, "every epic back item is epic and a back item (" .. n .. ", " .. bad .. " wrong)")
  ok((res.found.people or 0) == 0 and (res.found.quests or 0) == 0, "kind:item lists no creature and no quest")

  res, ms, steps, kb = run("kind:creature level:60 rank:boss", WIDE)
  track(res, ms)
  say(string.format("  kind:creature level:60 rank:boss: %d, longest step %.2f ms, garbage %.0f KB", SV.total(res), ms, kb))
  n, bad = each(res, "people", function(row)
    local s = K.raw.quests.npcs[row.id] or (K.raw.quests.npcsH and K.raw.quests.npcsH[row.id])
    local buf = {}
    SK.readFields(s, 5, buf)
    return buf[5] == 3 and (buf[3] or 0) <= 60 and (buf[4] or buf[3] or 0) >= 60
  end)
  ok(n > 0 and bad == 0, "every level 60 boss has rank 3 and level 60 in its range (" .. n .. ", " .. bad .. " wrong)")

  res, ms = run('kind:quest zone:"Mulgore"', WIDE)
  track(res, ms)
  n, bad = each(res, "quests", function(row)
    local q = NS.DB.quest(row.id, "H")
    return q and (q.zone == 215 or q.home == "m1412" or q.zone == 1412)
  end)
  ok(n > 0 and bad == 0, "quests in Mulgore are found, each with Mulgore's zone (" .. n .. ", " .. bad .. " with another zone number)")
  ok((res.found.people or 0) == 0, "kind:quest lists no creature")

  res, ms = run("kind:item level:20-30 type:cloth", WIDE)
  track(res, ms)
  n, bad = each(res, "items", function(row)
    local lv = fieldOf(row.id, "required_level")
    return lv and lv >= 20 and lv <= 30 and fieldOf(row.id, "class") == 4 and fieldOf(row.id, "subclass") == 1
  end)
  ok(n > 0 and bad == 0, "level 20 to 30 cloth: every one in range and cloth (" .. n .. ", " .. bad .. " wrong)")

  -- (the prototype's kinds: a recipe is a Recipe, not an Item: -kind:item alone keeps the linen patterns)
  res, ms = run("-kind:item,creature,quest linen", WIDE)
  track(res, ms)
  local recipes = res.found.items or 0
  n, bad = each(res, "items", function(row) return fieldOf(row.id, "class") == 9 end)
  ok(n > 0 and bad == 0, "-kind:item keeps only recipes among the items (" .. n .. " recipes, " .. bad .. " others)")
  res, ms = run("-kind:item,recipe,creature,quest linen", WIDE)
  track(res, ms)
  ok((res.found.items or 0) == 0 and (res.found.people or 0) == 0, "a minus key leaves those kinds out ("
    .. tostring(res.found.items) .. " items, " .. tostring(res.found.people) .. " creatures, filter "
    .. tostring(res.filter ~= nil) .. ")")

  res, ms = run("kind:item sell>=10g", WIDE)
  track(res, ms)
  n, bad = each(res, "items", function(row) return (fieldOf(row.id, "sell") or 0) >= 100000 end)
  ok(n > 0 and bad == 0, "sell>=10g: every item sells for 10 gold or more (" .. n .. ", " .. bad .. " wrong)")

  res, ms = run("role:flight side:horde", WIDE)
  track(res, ms)
  n, bad = each(res, "people", function(row)
    local s = K.raw.quests.npcs[row.id] or (K.raw.quests.npcsH and K.raw.quests.npcsH[row.id])
    local buf = {}
    SK.readFields(s, 7, buf, true)
    return math.floor((buf[7] or 0) / 8) % 2 == 1
  end)
  ok(n > 0 and bad == 0, "role:flight: every one is a flight master (" .. n .. ", " .. bad .. " wrong)")

  res, ms = run("kind:item armor>=500", WIDE)
  track(res, ms)
  local C = K.part("Compendium")
  n, bad = each(res, "items", function(row) local x = C.itemNumbers(row.id) return x and (x.armor or 0) >= 500 end)
  ok(n > 0 and bad == 0, "armor>=500: every one has 500 armour or more (" .. n .. ", " .. bad .. " wrong)")

  res, ms = run("dps:40-60", WIDE)
  track(res, ms)
  n, bad = each(res, "items", function(row) local x = C.itemNumbers(row.id) return x and x.dps and x.dps >= 40 and x.dps <= 60 end)
  ok(n > 0 and bad == 0, "dps:40-60: every weapon in range (" .. n .. ", " .. bad .. " wrong)")

  res, ms = run('d:"linen cloth"', WIDE)
  track(res, ms)
  ok((res.found.people or 0) > 0, "drops:\"linen cloth\": creatures that drop it (" .. tostring(res.found.people) .. ")")

  res, ms = run("kind:item from:vendor class:mage", WIDE)
  track(res, ms)
  -- (review must-fix: the Class key matched nothing, and this line printed 0 and passed)
  n, bad = each(res, "items", function(row)
    local s = items[row.id]
    local nest, buf, ids = {}, {}, {}
    local ci
    for i, f in ipairs(F) do if f == "classes" then ci = i end end
    SK.readFields(s, ci, buf, false, nest)
    local mage = false
    for j = 1, SK.listAt(s, nest[ci], ids) do if ids[j] == 8 then mage = true end end
    return mage and #ids < 9 and #K.sellers(row.id) > 0
  end)
  ok(n > 0 and bad == 0, "kind:item from:vendor class:mage: every one names the Mage among fewer than nine classes and"
    .. " has a seller (" .. n .. ", " .. bad .. " wrong; the prototype finds 43)")

  -- EVERY filter key on the real data: more than zero results, and two pinned ids each found (an empty result never
  -- passes). The ids were read off the data of 2026-12-13 (13h) and agree with the prototype's index where it has them.
  do
    local savedMax = SV.MAX
    SV.MAX = 1e6                                   -- every match listed, so a pinned id is found wherever it ranks
    local function inRes(r, g, id)
      for _, row in ipairs(SV.rows(r, g, 1e6)) do if row.id == id or row.key == id then return true end end
      return false
    end
    local CASES = {
      { "kind", "kind:battleground", "bgs", { "m1459", "m1460" } },
      { "kind", "kind:raid", "dungeons", { "m248" } },
      { "zone", "zone:mulgore kind:quest", "quests", { 747, 752 } },
      { "zone", 'zone:"elwynn forest" kind:creature', "people", { 810, 2046 } },
      { "level", "kind:creature level:60 rank:boss", "people", { 10540, 9816 } },
      { "level", "kind:dungeon level>=55", "dungeons", { "d16554", "m306" } },
      { "armor", "kind:item armor>=500", "items", { 16730, 15413 } },
      { "dps", "dps>=60", "items", { 16997, 18582 } },
      { "sell", "kind:item sell>=10g", "items", { 19228, 19287 } },
      { "quality", "kind:item quality:epic slot:back", "items", { 18509, 21583 } },
      { "slot", "kind:item slot:chest armor>=500", "items", { 12895, 16726 } },
      { "type", "kind:item type:cloth level:20-30", "items", { 7048, 4317 } },
      { "type", "kind:creature type:dragonkin", "people", { 4323, 4324 } },
      { "class", "kind:quest class:warlock", "quests", { 1470, 3105 } },
      { "class", "kind:item from:vendor class:mage", "items", { 16441, 16444 } },
      { "source", "from:vendor kind:recipe", "items", { 249486, 254124 } },
      { "source", "from:crafted kind:item", "items", { 12360, 15872 } },
      { "source", "from:drop kind:recipe", "items", { 11733, 18333 } },
      { "role", "role:flight side:horde", "people", { 3310, 2995 } },
      { "role", "role:battlemaster", "people", { 2302, 857 } },
      { "side", "kind:quest side:alliance", "quests", { 783, 92479 } },
      { "side", "kind:faction side:horde", "factions", { 530, 729 } },
      { "rank", "rank:rare level>=50", "people", { 8303, 14344 } },
      { "measured", "m:health", "people", { 247126, 255702 } },
      { "measured", "m:casts", "people", { 260042, 261306 } },
      { "drops", 'd:"linen cloth"', "people", { 1501, 1890 } },
    }
    local seenKey = {}
    for _, c in ipairs(CASES) do
      local r, cms = run(c[2], WIDE)
      track(r, cms)
      local found = r.found[c[3]] or 0
      local miss = {}
      for _, id in ipairs(c[4]) do if not inRes(r, c[3], id) then miss[#miss + 1] = tostring(id) end end
      ok(found > 0 and #miss == 0, c[1] .. ": " .. c[2] .. " finds " .. found .. " " .. c[3] .. ", the pinned "
        .. table.concat(c[4], ", ") .. " among them" .. (#miss > 0 and (" (missing " .. table.concat(miss, ", ") .. ")") or ""))
      if found > 0 and #miss == 0 then seenKey[c[1]] = true end
    end
    local missingKeys = {}
    for _, Kk in ipairs(SK.KEYS) do if not seenKey[Kk.k] then missingKeys[#missingKeys + 1] = Kk.k end end
    eq(table.concat(missingKeys, ", "), "", "every filter key has a case that finds its pinned ids")
    -- and the other way: a pinned id that must not pass
    local function notIn(text, g, id, why)
      local r = run(text, WIDE)
      ok((r.found[g] or 0) > 0 and not inRes(r, g, id), why .. " (" .. text .. ")")
    end
    notIn("kind:quest side:alliance", "quests", 8, "A Rogue's Deal 8 (Horde) is not an Alliance quest")
    notIn("kind:quest class:warlock", "quests", 1884, "a Mage quest is not a Warlock one")
    notIn("kind:item from:vendor class:mage", "items", 787, "Slitherskin Mackerel 787 (every class) is not limited to the Mage")
    notIn("m:health", "people", 103, "Garrick Padfoot 103: fights recorded with no health measured are not \"Has health\"")
    SV.MAX = savedMax
    -- a creature only the Compendium part names shows its name (review: "npc 15185", "npc 16356")
    for _, w in ipairs({ { "brood of nozdormu", 15185, "Brood of Nozdormu" }, { "scourge invasion minion", 16356 } }) do
      local r = run(w[1], WIDE)
      local row
      for _, x in ipairs(SV.rows(r, "people")) do if x.id == w[2] then row = x end end
      local want = w[3] or NS.WikiData.creatureName(w[2])
      ok(row and type(want) == "string" and row.name == want and not tostring(row.name):find("^npc "),
        w[2] .. " is listed by the part's name (" .. tostring(row and row.name) .. ")")
      ok(K.raw.quests.npcs[w[2]] == nil, "(" .. w[2] .. " has no Quests part record: the part's name is the only one)")
    end
  end

  -- the Compendium's search lists both sides' quests (the prototype's); Candle's own search keeps its rule (V9)
  do
    local envA = {}
    for k2, v2 in pairs(env) do envA[k2] = v2 end
    envA.side = "A"
    SV.build("A")
    client.tick(80)
    ok(SV.ready("A"), "the Alliance side's index is whole")
    local function count(text, e, opts)
      SV.cache = {}
      local r = SV.query(text, e, opts)
      return r.found.quests or 0, r
    end
    local nH = count("kind:quest level:57", env, WIDE)
    local nA = count("kind:quest level:57", envA, WIDE)
    ok(nH > 0 and nH == nA, "kind:quest level:57: the same quests on either side (" .. nH .. " Horde, " .. nA
      .. " Alliance; the prototype lists 89)")
    local sA = count("kind:quest side:horde", envA, WIDE)
    ok(sA > 0, "an Alliance character finds the Horde's quests with side:horde (" .. sA .. ")")
    local oA, rA = count("kobold camp cleanup", envA)
    local oH, rH = count("kobold camp cleanup", env)
    local function hasQ(r, id) for _, row in ipairs(SV.rows(r, "quests")) do if row.id == id then return true end end return false end
    ok(hasQ(rA, 7) and not hasQ(rH, 7) and rH.hidden > 0,
      "Candle's own search: Kobold Camp Cleanup 7 for the Alliance, left out (counted) for the Horde")
    -- the other side's quests are marked in the Compendium's results (second review; the prototype's what()):
    -- "Alliance" first on the row's right, in the same text; the player's own side's and Candle's own search unmarked
    local function rightOf(r, e, id)
      for _, l in ipairs(SV.lines(r, e, { open = { quests = true }, rows = {} })) do
        if l.kind == "quest" and l.quest == id then return tostring(l.right) end
      end
    end
    local _, wH = count("kobold camp cleanup", env, WIDE)
    local _, wA = count("kobold camp cleanup", envA, WIDE)
    local rgH, rgA, rgOwn = rightOf(wH, env, 7), rightOf(wA, envA, 7), rightOf(rA, envA, 7)
    ok(rgH and rgH:find("^Alliance \194\183 level") ~= nil, "the Compendium, a Horde character: Kobold Camp Cleanup 7 says"
      .. " Alliance first on its right (" .. tostring(rgH) .. ")")
    ok(rgA and not rgA:find("Alliance", 1, true), "an Alliance character's own quest is not marked (" .. tostring(rgA) .. ")")
    ok(rgOwn and not rgOwn:find("Alliance", 1, true), "Candle's own search: no side word (" .. tostring(rgOwn) .. ")")
    SV.cache = {}
    local wHo = SV.query("kind:quest side:horde level:20", envA, WIDE)
    local marked, rowsN = 0, 0
    for _, l in ipairs(SV.lines(wHo, envA, { open = { quests = true }, rows = {} })) do
      if l.kind == "quest" then
        rowsN = rowsN + 1
        if tostring(l.right):find("Horde \194\183 level", 1, true) then marked = marked + 1 end
      end
    end
    ok(rowsN > 0 and marked == rowsN, "an Alliance character's side:horde results each say Horde (" .. marked .. " of " .. rowsN .. ")")
  end

  -- from: (review: 11.3 ms longest step, 230 ms, 26.5 MB garbage): read off the packed strings now
  do
    SV.cache = {}
    collectgarbage("collect")
    collectgarbage("stop")
    local g0 = collectgarbage("count")
    local job = SV.start("from:vendor kind:recipe", env, WIDE)
    local longest, tsum = 0, 0
    repeat
      local a = nowMs()
      local d = job:step()
      local s = nowMs() - a
      tsum = tsum + s
      if s > longest then longest = s end
    until d
    local gkb = collectgarbage("count") - g0
    collectgarbage("restart")
    -- the wall clock is printed only: Windows can pause the program for 10 to 25 ms inside any step (second review)
    say(string.format("  from:vendor kind:recipe: %d found, longest step %.2f ms (wall clock, information only), %.0f ms in all, garbage %.1f MB",
      job.res.found.items or 0, longest, tsum, gkb / 1024))
    ok((job.res.found.items or 0) > 0, "from:vendor kind:recipe finds recipes (" .. tostring(job.res.found.items) .. ")")
    ok(gkb < 4 * 1024, string.format("and under 4 MB of garbage (%.1f MB; 26.5 MB before)", gkb / 1024))
  end
  -- the time cap by the rule itself, not the wall clock: a stand-in clock (SV.clock) that moves only when a candidate's
  -- record is read (SearchKeys.test), PER ms each. A step must stop once the clock says SV.STEP_MS is spent: at most
  -- SV.CHECK_FILTER candidates read past the budget (the clock is looked at every SV.CHECK_FILTER of them).
  local PER = 0.05
  local function capped(text)
    local SKm = NS.SearchKeys
    local oldTest, oldClock = SKm.test, SV.clock
    local fake, tests = 0, 0
    SV.clock = function() return fake end
    SKm.test = function(...) fake = fake + PER tests = tests + 1 return oldTest(...) end
    SV.cache = {}
    local job = SV.start(text, env, WIDE)
    local most, past, steps, full, guard = 0, 0, 0, 0, 0
    local within = math.floor(SV.STEP_MS / PER + 0.5)
    repeat
      tests = 0
      local d = job:step()
      steps, guard = steps + 1, guard + 1
      if tests > most then most = tests end
      if tests - within > past then past = tests - within end
      if tests >= within then full = full + 1 end
    until d or guard > 100000
    SKm.test, SV.clock = oldTest, oldClock
    return job.res, most, past, steps, full
  end
  for _, text in ipairs({ "from:vendor kind:recipe", "level:1-80", "kind:item from:vendor class:mage",
      "kind:creature level:60 rank:boss", "dps>=60", "m:health" }) do
    local r, most, past, steps, full = capped(text)
    local what = string.format("%s: the stand-in clock stops every step on time (%d steps,"
      .. " %d of them stopped by the clock, at most %d candidates a step, %d read past the %g ms; at most %d allowed)",
      text, steps, full, most, past, SV.STEP_MS, SV.CHECK_FILTER)
    say("  " .. what)
    ok(full > 0 and past <= SV.CHECK_FILTER, what)
    ok(SV.total(r) > 0, text .. ": and still finds (" .. SV.total(r) .. ")")
  end
  -- the check can fail: the clock looked at too seldom reads far past the budget
  do
    local oldEvery = SV.CHECK_FILTER
    SV.CHECK_FILTER = 1e9
    local _, _, past = capped("level:1-80")
    SV.CHECK_FILTER = oldEvery
    ok(past > SV.CHECK_FILTER, "with the clock never looked at, the same check sees " .. past .. " candidates past the budget")
  end
  -- the chips line, the empty answer
  local ls = SV.lines(run("kind:item level:20-29", WIDE), env, {})
  ok(ls[1] and ls[1].kind == "chips" and #ls[1].chips == 2, "the filters show as a line of chips first")
  ls = SV.lines(run("kind:faction rank:boss", WIDE), env, {})
  local nothing = false
  for _, l in ipairs(ls) do if l.kind == "note" and tostring(l.text):find("Nothing matches", 1, true) then nothing = true end end
  ok(nothing, "nothing matching every key says so")
  -- a filter-only search, every name a candidate: no step over about 8 ms (the interpreter, jit off)
  res, ms, steps, kb = run("level:1-80", WIDE)
  track(res, ms)
  say(string.format("  level:1-80 (every name a candidate): %d found, %d steps, longest %.2f ms, garbage %.0f KB",
    SV.total(res), steps, ms, kb))
  -- information only (the wall clock): the step's cap is checked above with the stand-in clock
  say(string.format("  the longest step of every filtered search: %.2f ms (%s; wall clock, information only)", most, mostText))
  -- memory: the same filtered search twenty times leaves no growth behind
  collectgarbage("collect")
  local m0 = collectgarbage("count")
  for _ = 1, 20 do run("kind:item quality:epic slot:back", WIDE) end
  collectgarbage("collect")
  local grow = collectgarbage("count") - m0
  say(string.format("  twenty filtered searches: memory after %.0f KB", grow))
  ok(grow < 600, "twenty filtered searches leave memory flat (" .. string.format("%.0f", grow) .. " KB)")
  -- a page line opens its page
  local opened
  local oldOpen = NS.Wiki.open
  NS.Wiki.open = function(kind, id) opened = kind .. " " .. tostring(id) return true end
  for _, l in ipairs(SV.lines(run("tauren", WIDE), env, {})) do
    if l.kind == "page" and l.page == "race" then SV.activate(l, "LeftButton") break end
  end
  NS.Wiki.open = oldOpen
  eq(opened, "race 6", "a race line opens its page")
  SV.reset()
end

t.done("searchwide_mock")
