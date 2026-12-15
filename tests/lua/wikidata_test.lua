-- tests/lua/wikidata_test.lua: the Compendium's page facts (WikiData.lua, ticket M1-037, notes/wikidata.md) over the
-- real shipped Kobold DB parts (all five optional parts loaded, as tests/lua/parts_mock.lua does).
--   luajit tests/lua/wikidata_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. 20 creatures and 20 items against the snapshot (tests/lua/wikidata_expect.lua, made by tools/wikidata_expect.py
--      from the newest snapshot): names, levels and ranks exactly; counts within a quarter (at least 3); at least
--      80 % of each sampled list present; six drop lines an id pinned with rate and mark (and, for an item, the kind
--      and name of what drops it). Loose on purpose: Kobold DB is rebuilt often.
--   1b. Gathering lines filed under a spell (review 2026-12-13): Stonetusk Boar's Skinning block holds Light Leather
--      34.72 % (72 corpses, C); every dropper of Light Leather has a holder kind and, where shipped, that kind's name.
--   2. The same 40 ids EXACTLY against a reference worked out here, at test time, from the shipped files through the
--      parts' own readers (World.dropsFrom, Crafts.sellers / teaches / makes / recipe, Quests.quest): what the page
--      lists is what the data holds, whatever the data is today.
--   3. The sliced path (WD.step) and the ready-made indexes give the same rows as the page finished at once.
--   4. A part that is absent: its blocks are nil with a reason, the others still fill.
--   5. No game call: the file runs in an environment holding only Lua's own libraries, KoboldDB and the namespace.
--   6. Timing: no slice over 5 ms in LuaJIT, cold (the first run in this process, with the clock passed in as the
--      shell does) and warm (each slice's best of three runs); memory of each whole index and of a page.
--   7. The queue: a page asked for again goes to the front; WD.cancel stops a page; no late rows reach a cancelled one.
--   8. A damaged part: the reads at page open give nil blocks with a reason, never an error.

local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local kdb = dofile(here .. "kdb.lua")
local EXPECT = dofile(here .. "wikidata_expect.lua")

local checks, failed = 0, 0
local function ok(cond, msg)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    io.write("  FAIL ", tostring(msg), "\n")
  end
  return cond
end
local function say(s) io.write(s, "\n") end

-- a fine clock: LuaJIT's ffi and Windows' performance counter when there, else os.clock (1 ms steps on Windows)
local now = os.clock
do
  local okF, ffi = pcall(require, "ffi")
  if okF and ffi.os == "Windows" then
    pcall(ffi.cdef, "int QueryPerformanceCounter(int64_t *c); int QueryPerformanceFrequency(int64_t *f);")
    local c, f = ffi.new("int64_t[1]"), ffi.new("int64_t[1]")
    if pcall(function() return ffi.C.QueryPerformanceFrequency(f) end) and tonumber(f[0]) > 0 then
      local freq = tonumber(f[0])
      now = function() ffi.C.QueryPerformanceCounter(c) return tonumber(c[0]) / freq end
    end
  end
end

-- 9b. `--measure scan | part` (run by section 9 in a fresh process, a cold start each): the memory and time of
-- opening Light Leather's item page and Wrathtail Sea Witch's (3715) creature page, driven a slice at a time as in
-- game. scan: the Compendium part not installed (today's way: scans, nothing built); part: installed, its ready-made
-- lists; built: not installed, the four whole lists built first (WD.build), then the pages.
-- Prints one line: MEASURE <mode> data=<KB after load> garbage=<KB made> kept=<KB kept> ms=<time>
if arg and arg[2] == "--measure" then
  local mode = (arg[3] == "part" or arg[3] == "built") and arg[3] or "scan"
  kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
  if mode == "part" then kdb.OPTIONAL[#kdb.OPTIONAL + 1] = "KoboldDB_Compendium" end
  collectgarbage("collect")
  local m0 = collectgarbage("count")
  local okL, whyL = kdb.load(true)
  if not okL then print("MEASURE " .. mode .. " failed: " .. tostring(whyL)) os.exit(1) end
  KoboldsCandleNS = {}
  dofile(ADDON .. "/WikiData.lua")
  local WDm = KoboldsCandleNS.WikiData
  collectgarbage("collect") collectgarbage("collect")
  local base = collectgarbage("count")
  collectgarbage("stop")
  local t0 = now()
  if mode == "built" then
    for _, name in ipairs({ "quests", "recipes", "sells", "drops" }) do WDm.build(name) end
    while WDm.busy() do WDm.step() end
  end
  WDm.item(2318)
  while WDm.busy() do WDm.step() end
  WDm.creature(3715)
  while WDm.busy() do WDm.step() end
  local ms = (now() - t0) * 1000
  local made = collectgarbage("count") - base
  collectgarbage("restart")
  collectgarbage("collect") collectgarbage("collect")
  local kept = collectgarbage("count") - base
  print(("MEASURE %s data=%.0f garbage=%.0f kept=%.0f ms=%.1f"):format(mode, base - m0, made, kept, ms))
  os.exit(0)
end

-- Kobold DB is rebuilt by another agent at times: a data file caught mid-write fails to load. Wait and retry.
kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
local loaded, why
for attempt = 1, 6 do
  loaded, why = kdb.load(true)
  if loaded then break end
  say("wikidata_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loaded, "Kobold DB loads with every part: " .. tostring(why)) then
  say(("wikidata_test: %d checks, %d failed"):format(checks, failed))
  os.exit(1)
end
local K = _G.KoboldDB
local W, C, Q, I, T = K.part("World"), K.part("Crafts"), K.part("Quests"), K.part("Items"), K.part("Text")
ok(W and C and Q and I and T, "the five parts used are registered")

-- 5. the file in an environment with no game in it: any other global it reads is recorded
KoboldsCandleNS = {}
local strayReads = {}
local ALLOWED = { KoboldDB = true, KoboldsCandleNS = true, string = true, table = true, math = true, type = true,
  tonumber = true, tostring = true, pairs = true, ipairs = true, next = true, pcall = true, setmetatable = true,
  select = true, error = true, rawget = true, unpack = true }
local env = {}
setmetatable(env, {
  __index = function(_, k)
    if ALLOWED[k] then return _G[k] end
    strayReads[k] = true
    return nil
  end,
  __newindex = function(_, k, v)
    if ALLOWED[k] then _G[k] = v else strayReads["(write) " .. tostring(k)] = true rawset(env, k, v) end
  end,
})
rawset(env, "_G", env)
local chunk = assert(loadfile(ADDON .. "/WikiData.lua"))
setfenv(chunk, env)
chunk()
local WD = KoboldsCandleNS.WikiData
ok(type(WD) == "table" and type(WD.creature) == "function" and type(WD.item) == "function" and type(WD.step) == "function",
  "WikiData loads as NS.WikiData")

---------------------------------------------------------------------------------------------------------------
-- small helpers
---------------------------------------------------------------------------------------------------------------

local function set(list, key)
  local s, n = {}, 0
  for _, r in ipairs(list or {}) do
    local k = key(r)
    if not s[k] then n = n + 1 end
    s[k] = true
  end
  return s, n
end
local function sameSet(a, b)
  for k in pairs(a) do if not b[k] then return false, "missing " .. tostring(k) end end
  for k in pairs(b) do if not a[k] then return false, "extra " .. tostring(k) end end
  return true
end
local function near(got, want)
  if want == nil then return true end
  local tol = math.max(3, math.ceil(want / 4))
  return got ~= nil and math.abs(got - want) <= tol
end
local function mostIn(sample, s)
  if not sample or #sample == 0 then return true, 0, 0 end
  local hit = 0
  for _, x in ipairs(sample) do if s[x] then hit = hit + 1 end end
  return hit >= math.ceil(#sample * 0.8), hit, #sample
end
local function sortedBy(list, less)
  for i = 2, #(list or {}) do if less(list[i], list[i - 1]) then return false end end
  return true
end
local byChance = WD.sorts.byChance

---------------------------------------------------------------------------------------------------------------
-- the small pieces
---------------------------------------------------------------------------------------------------------------

do
  local h = WD.head("[11'Flesh Eater,~,24,25,0,~,~,{1431:[[25.06,38.2]]}]", 5)
  ok(h[1] == "Flesh Eater" and h[2] == nil and h[3] == 24 and h[4] == 25 and h[5] == 0, "head reads the first fields")
  local h2 = WD.head("[5'a,b]c,[1,2],3]", 3)
  ok(h2[1] == "a,b]c" and h2[2] == nil and h2[3] == nil, "head stops at a nested value")
  ok(WD.markOf("open", 66) == "C" and WD.markOf("open") == "F" and WD.markOf("open-old") == "~" and WD.markOf("game") == "G"
    and WD.markOf(nil) == nil, "marks: counted, seen in Forever, original game, read in game")
  for _, m in ipairs({ "C", "F", "G", "~" }) do ok(type(WD.MARKS[m]) == "string", "the mark " .. m .. " is explained") end
end

---------------------------------------------------------------------------------------------------------------
-- 6a. cold timing: the first pages and the first drop index of this process, before anything else warmed them.
-- The clock is passed in as the shell passes debugprofilestop in game (milliseconds).
---------------------------------------------------------------------------------------------------------------

-- The clock passed in is a FAKE one (no wall clock in a check: machine load would fail it at random): every look at it
-- moves it FAKE_STEP ms on, so a slice "takes" the number of times it looked, and a slice that stops at its first look
-- past WD.SLICE_MS looks at most SLICE_MS / FAKE_STEP + 2 times, whatever the machine does. The wall clock around
-- each slice is printed only (NOTE lines).
local FAKE_STEP = 0.25
local COLD = {}
do
  local fake = { t = 0, looks = 0 }
  WD.setClock(function() fake.looks = fake.looks + 1 fake.t = fake.t + FAKE_STEP return fake.t end)
  WD.reset()
  local most, mostAt, worst, worstAt = 0, nil, 0, nil
  local function go(label)
    local b = { n = 0, ms = 0, worst = 0, looks = 0 }
    COLD[#COLD + 1] = { label = label, b = b }
    while WD.busy() do
      local l0 = fake.looks
      local a = now()
      WD.step()
      local ms = (now() - a) * 1000
      local looks = fake.looks - l0
      b.n, b.ms, b.worst, b.looks = b.n + 1, b.ms + ms, math.max(b.worst, ms), math.max(b.looks, looks)
      if ms > worst then worst, worstAt = ms, label end
      if looks > most then most, mostAt = looks, label end
    end
  end
  WD.creature(3715) go("creature 3715")
  WD.item(7909) go("item 7909")
  WD.build("drops") go("index drops")
  WD.build("quests") go("index quests")
  local maxLooks = WD.SLICE_MS / FAKE_STEP + 2
  ok(most <= maxLooks, ("cold, on the fake clock: every slice stops at its first look past WD.SLICE_MS %g ms (at most %d looks"
    .. " allowed; the most %d, %s)"):format(WD.SLICE_MS, maxLooks, most, tostring(mostAt)))
  local whole = {}
  for _, c in ipairs(COLD) do if c.b.n < 3 then whole[#whole + 1] = c.label .. " " .. c.b.n end end
  ok(#whole == 0, "cold: each page and index is made in several slices, never whole (" .. table.concat(whole, ", ") .. ")")
  say(("NOTE: wikidata_test: cold run (fake clock %.2f ms a look, WD.SLICE_MS %g), the most looks a slice %d (%s);"
    .. " wall clock, information only: longest %.2f ms (%s)"):format(FAKE_STEP, WD.SLICE_MS, most, tostring(mostAt), worst, tostring(worstAt)))
  for _, c in ipairs(COLD) do
    say(("NOTE:  cold %-14s %4d slices  at most %2d looks  %7.1f ms in all  longest %.2f ms (wall clock)"):format(c.label, c.b.n,
      c.b.looks, c.b.ms, c.b.worst))
  end
  WD.setClock(nil)
  WD.reset()
end

---------------------------------------------------------------------------------------------------------------
-- 1. the 20 + 20 spot checks against the snapshot (loose)
---------------------------------------------------------------------------------------------------------------

local cFacts, iFacts = {}, {}
local spotC, spotI = 0, 0
-- Left out by the Compendium part's fourth round (2026-12-13), after the snapshot was taken: Kobold DB now packs no
-- left-out content into ANY part (its build/left_out.py), so these are gone from the Items and World parts too. Ids
-- read from the shipped part; section 9 (the part loaded) checks the part hides each one, so the list cannot drift.
local LEFT_OUT_NOW = { item = { [21436] = true, [21438] = true, [22198] = true }, creature = { [12397] = true } }
-- sampled members a page no longer lists: section 9 requires the part to hide each (kind, id)
local GONE = {}
local function missingFrom(sample, s, kinds, tag)
  local out = {}
  for _, x in ipairs(sample or {}) do
    if not s[x] then out[#out + 1] = x GONE[#GONE + 1] = { kinds = kinds, id = x, tag = tag } end
  end
  return out
end
-- a sample less what is gone: the 80 % rule over what is still shipped
local function stillIn(sample, gone)
  local g = {}
  for _, x in ipairs(gone) do g[x] = true end
  local out = {}
  for _, x in ipairs(sample or {}) do if not g[x] then out[#out + 1] = x end end
  return out
end
for _, e in ipairs(EXPECT.creatures) do
  local f = WD.creature(e.id, { now = true })
  cFacts[e.id] = f
  local tag = "creature " .. e.id .. " (" .. e.why .. ")"
  local good = ok(f and f.ready, tag .. ": finished")
  good = ok(f.name == e.name, tag .. ": name " .. tostring(f.name) .. " = " .. e.name) and good
  good = ok(f.minLevel == e.minLevel and f.maxLevel == e.maxLevel, tag .. ": levels " .. tostring(f.minLevel) .. "-" ..
    tostring(f.maxLevel)) and good
  good = ok(f.rank == e.rank and (e.rank == nil or f.rankName == WD.RANK[e.rank]), tag .. ": rank") and good
  local maps = set(f.places, function(p) return p.map end)
  local mOk = mostIn(e.maps, maps)
  good = ok(mOk, tag .. ": places on the snapshot's maps") and good
  local drops = set(f.drops, function(r) return r.item end)
  local dOk, dh, dn = mostIn(e.dropItems, drops)
  good = ok(near(#f.drops, e.drops) and dOk, tag .. (": drops %d (snapshot %d), sample %d of %d"):format(#f.drops, e.drops, dh, dn)) and good
  -- six lines pinned with rate and mark, straight from SQLite
  for _, d in ipairs(e.dropRates or {}) do
    local hit
    for _, r in ipairs(f.drops) do
      if r.item == d.item and r.how == d.how and r.spell == d.spell then hit = r break end
    end
    good = ok(hit and (hit.chance == d.chance or (hit.chance and d.chance and math.abs(hit.chance - d.chance) < 0.011))
      and hit.mark == d.mark, tag .. (": drop %d %s %s at %s %s"):format(d.item, d.how, tostring(d.spell),
      tostring(d.chance), tostring(d.mark)) .. (hit and (" (page: " .. tostring(hit.chance) .. " " .. tostring(hit.mark) .. ")") or " missing")) and good
  end
  local sells = set(f.sells, function(r) return r.item end)
  local sOk, sh, sn = mostIn(e.sellItems, sells)
  good = ok(near(#f.sells, e.sells) and sOk, tag .. (": sells %d (snapshot %d), sample %d of %d"):format(#f.sells, e.sells, sh, sn)) and good
  local teach = set(f.teaches, function(r) return r.spell end)
  local tOk = mostIn(e.teachSpells, teach)
  good = ok(near(#f.teaches, e.teaches) and tOk, tag .. (": teaches %d (snapshot %d)"):format(#f.teaches, e.teaches)) and good
  local links = set(f.quests, function(r) return r.quest .. ":" .. r.role end)
  local qOk, qh, qn = mostIn(e.questLinks, links)
  good = ok(qOk and #f.quests + 3 >= e.quests, tag .. (": quests %d (snapshot %d A side), sample %d of %d"):format(#f.quests,
    e.quests, qh, qn)) and good
  good = ok((f.dialogue ~= nil) == e.dialogue, tag .. ": dialogue " .. tostring(f.dialogue ~= nil)) and good
  if good then spotC = spotC + 1 end
end
for _, e in ipairs(EXPECT.items) do
  local f = WD.item(e.id, { now = true })
  iFacts[e.id] = f
  local tag = "item " .. e.id .. " (" .. e.why .. ")"
  local good = ok(f and f.ready, tag .. ": finished")
  if LEFT_OUT_NOW.item[e.id] then
    -- left out since the snapshot: no part ships it any more, so the page has no record (section 9: hidden)
    good = ok(f.name == nil and #(f.droppedBy or {}) == 0 and #(f.soldBy or {}) == 0,
      tag .. ": left out by Kobold DB, no record, no droppers, no sellers") and good
    if good then spotI = spotI + 1 end
  else
  good = ok(f.name == e.name and f.quality == e.quality and f.reqLevel == e.reqLevel and f.sell == e.sell,
    tag .. ": name, quality, level, sell price") and good
  local by = set(f.droppedBy, function(r) return r.id end)
  local bOk, bh, bn = mostIn(e.dropSources, by)
  good = ok(near(#f.droppedBy, e.droppedBy) and bOk, tag .. (": dropped by %d (snapshot %d), sample %d of %d"):format(
    #f.droppedBy, e.droppedBy, bh, bn)) and good
  for _, d in ipairs(e.dropRates or {}) do
    local hit
    for _, r in ipairs(f.droppedBy) do
      if r.id == d.id and r.how == d.how and r.spell == d.spell then hit = r break end
    end
    if d.holder == "creature" and LEFT_OUT_NOW.creature[d.id] then
      -- a creature left out since the snapshot (Lord Kazzak 12397: not in Forever, the owner's ruling): it drops
      -- nothing on any page
      good = ok(hit == nil, tag .. (": left-out dropper %d is not listed"):format(d.id)) and good
    else
    -- (a fishing zone's name comes from the core's zones, not in the snapshot's tables: not pinned)
    local nameOk = hit and (d.holder == "zone" or d.name and (hit.name == d.name and hit.nameKnown)
      or (not d.name and hit.nameKnown == false and hit.name == d.holder .. " " .. d.id))
    good = ok(hit and (hit.chance == d.chance or (hit.chance and d.chance and math.abs(hit.chance - d.chance) < 0.011))
      and hit.mark == d.mark and hit.holder == d.holder and nameOk,
      tag .. (": dropper %s %d %s at %s %s, %s %s"):format(d.how, d.id, tostring(d.spell), tostring(d.chance),
      tostring(d.mark), tostring(d.holder), tostring(d.name)) .. (hit and (" (page: " .. tostring(hit.chance) .. " " ..
      tostring(hit.mark) .. " " .. tostring(hit.holder) .. " " .. tostring(hit.name) .. ")") or " missing")) and good
    end
  end
  local inside = set(f.containedIn, function(r) return r.id end)
  local cOk = mostIn(e.containers, inside)
  if not cOk then
    -- containers gone since the snapshot (Aquamarine 7909: Kobold DB leaves closed content's containers out of every
    -- part): the rule over the rest, and section 9 requires the part to hide each one gone
    local gone = missingFrom(e.containers, inside, { "item", "object" }, tag .. " container")
    cOk = mostIn(stillIn(e.containers, gone), inside)
  end
  good = ok(near(#f.containedIn, e.containedIn) and cOk, tag .. (": contained in %d (snapshot %d)"):format(#f.containedIn,
    e.containedIn)) and good
  local sold = set(f.soldBy, function(r) return r.npc end)
  local sOk = mostIn(e.sellers, sold)
  good = ok(near(#f.soldBy, e.soldBy) and sOk, tag .. (": sold by %d (snapshot %d)"):format(#f.soldBy, e.soldBy)) and good
  local made = set(f.madeBy, function(r) return r.spell end)
  good = ok(mostIn(e.madeBy, made), tag .. ": made by") and good
  local used = set(f.usedIn, function(r) return r.spell end)
  local uOk = mostIn(e.usedSpells, used)
  good = ok(near(#f.usedIn, e.usedIn) and uOk, tag .. (": used in %d (snapshot %d)"):format(#f.usedIn, e.usedIn)) and good
  good = ok((e.teaches == nil and f.teaches == nil) or (f.teaches and f.teaches.spell == e.teaches), tag .. ": teaches") and good
  good = ok(mostIn(e.rewardOf, set(f.rewardOf, function(r) return r.quest end)), tag .. ": reward of") and good
  good = ok(mostIn(e.neededFor, set(f.neededFor, function(r) return r.quest end)), tag .. ": needed for") and good
  good = ok(mostIn(e.startsQuests, set(f.startsQuests, function(r) return r.quest end)), tag .. ": starts") and good
  if good then spotI = spotI + 1 end
  end
end
ok(#EXPECT.creatures == 20 and #EXPECT.items == 20, "20 creatures and 20 items are checked")
say(("wikidata_test: spot checks against %s: %d of %d creatures, %d of %d items whole"):format(EXPECT.snapshot, spotC,
  #EXPECT.creatures, spotI, #EXPECT.items))

---------------------------------------------------------------------------------------------------------------
-- 1b. gathering lines filed under a spell (review 2026-12-13, Must fix): both pages
---------------------------------------------------------------------------------------------------------------

local function shippedName(holder, id)
  local function from(a, b) local r = K.raw.quests[a] local s = r and r[id] or (K.raw.quests[b] or {})[id] return WD.head(s, 1)[1] end
  if holder == "creature" then return from("npcs", "npcsH") end
  if holder == "object" then return from("objects", "objectsH") end
  if holder == "item" then return WD.head((K.raw.items.item or {})[id], 1)[1] end
  return nil
end
do
  local f = WD.creature(113, { now = true })
  local hit
  for _, r in ipairs(f.drops) do
    if r.item == 2318 and r.how == "skin" and r.spell == 8613 then hit = r end
  end
  ok(hit and hit.chance == 34.72 and hit.n == 72 and hit.mark == "C" and hit.source == "eg-link",
    "Stonetusk Boar: Light Leather skinned 34.72 % of 72 corpses, counted in Forever (filed under the Skinning spell)")
  local skin, kill
  for _, b in ipairs(f.dropBlocks or {}) do
    if b.how == "skin" then skin = b end
    if b.how == "kill" then kill = b end
  end
  local inSkin = false
  for _, r in ipairs(skin and skin.rows or {}) do if r == hit then inSkin = true end end
  ok(skin and skin.title == "Skinning" and inSkin and kill and kill.title == "Drops" and f.dropBlocks[1] == kill,
    "Stonetusk Boar: the line is in its own Skinning block, after Drops")
  local n = 0
  for _, b in ipairs(f.dropBlocks or {}) do n = n + #b.rows end
  ok(n == #f.drops, "the drop blocks hold every drop row once (" .. n .. ")")

  local i = WD.item(2318, { now = true })
  local rows, bad, unknown, spellRows = 0, {}, 0, 0
  for _, list in ipairs({ i.droppedBy, i.containedIn }) do
    for _, r in ipairs(list) do
      rows = rows + 1
      local want = shippedName(r.holder, r.id)
      local good = r.holder ~= nil and type(r.name) == "string"
      if r.holder == "creature" or r.holder == "object" or r.holder == "item" then
        if r.nameKnown then good = good and r.name == want
        else good = good and want == nil and r.name == r.holder .. " " .. r.id end
      end
      if r.spell then
        spellRows = spellRows + 1
        if WD.gatherKind(r.spell) == "skin" then good = good and r.holder == "creature" and r.how == "skin" end
      end
      if not r.nameKnown then unknown = unknown + 1 end
      if not good and #bad < 5 then bad[#bad + 1] = tostring(r.how) .. " " .. r.id .. " " .. tostring(r.holder) .. " " .. tostring(r.name) end
    end
  end
  ok(#bad == 0, ("Light Leather: each of its %d droppers has a holder kind and that kind's shipped name (%s)"):format(rows,
    table.concat(bad, "; ")))
  local longsnout
  for _, r in ipairs(i.droppedBy) do if r.id == 119 and r.spell == 8613 then longsnout = r end end
  ok(longsnout and longsnout.name == "Longsnout" and longsnout.holder == "creature",
    "Light Leather: creature 119 skinned is Longsnout, not the object Abercrombie's Crate")
  say(("wikidata_test: Light Leather: %d droppers, %d contained in, %d filed under a spell, %d named \"creature <id>\" (not shipped)"):format(
    #i.droppedBy, #i.containedIn, spellRows, unknown))
end

---------------------------------------------------------------------------------------------------------------
-- 2. exactly what the shipped files hold, worked out the slow way through the parts' own readers
---------------------------------------------------------------------------------------------------------------

local refQuests = { npc = {}, item = {} }
do
  local ids = {}
  for id in pairs(K.raw.quests.quests or {}) do ids[id] = true end
  for id in pairs(K.raw.quests.questsH or {}) do ids[id] = true end
  local side
  local function put(kind, id, quest, role)
    local t = refQuests[kind]
    if id == nil then return end
    t[id] = t[id] or {}
    local key = quest .. ":" .. role
    local was = t[id][key]
    -- the side a link holds on, through the reader's own view of each side: "A", "H", or "AH" for both
    t[id][key] = (was == nil or was == true or was == side) and side or "AH"
  end
  for id in pairs(ids) do
    for _, s in ipairs({ "A", "H" }) do
      side = s
      local q = Q.quest(id, side)
      if q then
        for _, n in ipairs(q.starts.npc) do put("npc", n, id, "starts") end
        for _, n in ipairs(q.ends.npc) do put("npc", n, id, "ends") end
        for _, n in ipairs(q.starts.item) do put("item", n, id, "starts") end
        for _, o in ipairs(q.objectives) do
          if o.kind == "npc" or o.kind == "credit" then put("npc", o.id, id, "objective") end
          if o.kind == "item" then put("item", o.id, id, "objective") end
        end
        for _, n in ipairs(q.needItems) do put("item", n, id, "need") end
        if q.sourceItem then put("item", q.sourceItem, id, "given") end
        if q.reward then
          for _, r in ipairs(q.reward.items) do put("item", r[1], id, "reward") end
          for _, r in ipairs(q.reward.choices) do put("item", r[1], id, "choice") end
        end
      end
    end
  end
  Q.reset()
end
local refSells = {}
for item in pairs(K.raw.crafts.sellers or {}) do
  for _, s in ipairs(C.sellers(item)) do
    refSells[s.npc] = refSells[s.npc] or {}
    refSells[s.npc][item] = true
  end
end
local refUses = {}
for _, spell in ipairs(C.recipeIds()) do
  for _, m in ipairs(C.recipe(spell).materials) do
    refUses[m.item] = refUses[m.item] or {}
    refUses[m.item][spell] = true
  end
end

-- a page's quest rows carry side "A" / "H" for one side's link only, nil for both (review 2026-12-13: every link of a
-- quest with no Horde record was marked "A")
local function sidesMatch(rows, ref)
  for _, r in ipairs(rows or {}) do
    local want = ref and ref[r.quest .. ":" .. r.role]
    if want == "AH" then want = nil end
    if r.side ~= want then
      io.write("  side of ", r.quest, ":", r.role, " is ", tostring(r.side), ", the reader says ", tostring(want), "\n")
      return false
    end
  end
  return true
end

-- every gathering spell the World part files lines under
local SPELLS = {}
do
  local seen = {}
  for _, name in ipairs({ "drops", "dropsShared" }) do
    for _, s in pairs(K.raw.world[name] or {}) do
      for sp in string.gmatch(s, "x(%d+)_") do
        sp = tonumber(sp)
        if not seen[sp] then seen[sp] = true SPELLS[#SPELLS + 1] = sp end
      end
    end
  end
  table.sort(SPELLS)
  ok(#SPELLS > 10, "the World part files gathering lines under " .. #SPELLS .. " spells")
end

local exactC, exactI = 0, 0
for _, e in ipairs(EXPECT.creatures) do
  local f, id = cFacts[e.id], e.id
  local tag = "creature " .. id .. " exactly"
  local want = {}
  local function v(r, mark) return tostring(r.chance) .. "/" .. tostring(mark) .. "/" .. tostring(r.n) .. "/" ..
    tostring(r.source) .. "/" .. tostring(r.shared) end
  for _, how in ipairs({ "kill", "skin", "pick" }) do
    for _, r in ipairs(W.dropsFrom(how, id)) do want[how .. ":" .. r.item .. ":nil"] = v(r, WD.markOf(r.label, r.n)) end
  end
  -- the lines filed under a gathering spell whose id is this creature
  for _, spell in ipairs(SPELLS) do
    local g = WD.gatherKind(spell)
    if WD.holderOf(g, id) == "creature" then
      for _, r in ipairs(W.dropsFrom("spell", id, spell)) do want[g .. ":" .. r.item .. ":" .. spell] = v(r, WD.markOf(r.label, r.n)) end
    end
  end
  local got = {}
  for _, r in ipairs(f.drops) do got[r.how .. ":" .. r.item .. ":" .. tostring(r.spell)] = v(r, r.mark) end
  local g1, w1 = sameSet(got, want)
  local chances = true
  for k, v in pairs(want) do if got[k] ~= v then chances = false w1 = k .. " " .. tostring(got[k]) .. " ~= " .. v end end
  local good = ok(g1 and chances, tag .. ": drops, rates, counts, marks and sources as the World part holds them (" .. tostring(w1) .. ")")
  good = ok(sortedBy(f.drops, byChance), tag .. ": drops sorted by rate, unknown last") and good
  good = ok(sameSet(set(f.sells, function(r) return r.item end), refSells[id] or {}), tag .. ": goods as the Crafts part holds them") and good
  good = ok(#f.teaches == #C.teaches(id), tag .. ": lessons as the Crafts part holds them") and good
  good = ok(sameSet(set(f.quests, function(r) return r.quest .. ":" .. r.role end), refQuests.npc[id] or {}),
    tag .. ": quests as the Quests part holds them") and good
  good = ok(sidesMatch(f.quests, refQuests.npc[id]), tag .. ": each quest link's side (nil = both)") and good
  for _, r in ipairs(f.drops) do
    if r.chance ~= nil and type(r.chance) ~= "number" then good = ok(false, tag .. ": a rate is a number") and good end
  end
  if good then exactC = exactC + 1 end
end
for _, e in ipairs(EXPECT.items) do
  local f, id = iFacts[e.id], e.id
  local tag = "item " .. id .. " exactly"
  local want = {}
  local function dk(r, mark) return r.how .. ":" .. r.id .. ":" .. tostring(r.spell) .. ":" .. tostring(r.chance) .. ":" .. tostring(mark) end
  for _, r in ipairs(W.drops(id)) do
    local how = r.how == "spell" and WD.gatherKind(r.spell) or r.how
    want[dk({ how = how, id = r.id, spell = r.spell, chance = r.chance }, WD.markOf(r.label, r.n))] = true
  end
  local got = {}
  for _, r in ipairs(f.droppedBy) do got[dk(r, r.mark)] = true end
  for _, r in ipairs(f.containedIn) do got[dk(r, r.mark)] = true end
  local good = ok(sameSet(got, want), tag .. ": dropped by and contained in, with rates and marks, as the World part holds them")
  good = ok(sortedBy(f.droppedBy, byChance), tag .. ": droppers sorted by rate") and good
  good = ok(sameSet(set(f.soldBy, function(r) return r.npc .. ":" .. tostring(r.mark) .. ":" .. tostring(r.stock) end),
    set(C.sellers(id), function(r) return r.npc .. ":" .. tostring(WD.markOf(r.label)) .. ":" .. tostring(r.stock) end)),
    tag .. ": sold by, with marks and stock") and good
  good = ok(sameSet(set(f.madeBy, function(r) return r.spell end), set(C.makes(id), function(s) return s end)), tag .. ": made by") and good
  good = ok(sameSet(set(f.usedIn, function(r) return r.spell end), refUses[id] or {}), tag .. ": used in") and good
  good = ok(sameSet(set(f.quests, function(r) return r.quest .. ":" .. r.role end), refQuests.item[id] or {}),
    tag .. ": quests") and good
  good = ok(sidesMatch(f.quests, refQuests.item[id]), tag .. ": each quest link's side (nil = both)") and good
  local ri = C.recipeItem(id)
  good = ok((ri == nil and f.teaches == nil) or (ri and f.teaches and f.teaches.spell == ri.spell), tag .. ": teaches") and good
  if good then exactI = exactI + 1 end
end
say(("wikidata_test: exactly as shipped: %d of %d creatures, %d of %d items"):format(exactC, #EXPECT.creatures, exactI,
  #EXPECT.items))

-- the rows are plain: only strings, numbers, booleans (and the places' point lists)
do
  local plain = true
  local function rowsPlain(list)
    for _, r in ipairs(list or {}) do
      for k, v in pairs(r) do
        if type(v) == "table" and k ~= "points" then plain = false end
        if type(v) == "function" then plain = false end
      end
    end
  end
  for _, f in pairs(cFacts) do rowsPlain(f.drops) rowsPlain(f.sells) rowsPlain(f.teaches) rowsPlain(f.quests) rowsPlain(f.places) end
  for _, f in pairs(iFacts) do
    rowsPlain(f.droppedBy) rowsPlain(f.containedIn) rowsPlain(f.soldBy) rowsPlain(f.madeBy) rowsPlain(f.usedIn) rowsPlain(f.quests)
  end
  ok(plain, "every row is a plain table WikiList can take")
end

---------------------------------------------------------------------------------------------------------------
-- 3. the sliced path and the ready-made indexes give the same rows
---------------------------------------------------------------------------------------------------------------

local function rowsKey(f)
  local parts = {}
  for _, block in ipairs({ "drops", "sells", "teaches", "quests", "droppedBy", "containedIn", "soldBy", "madeBy", "usedIn" }) do
    local l = f[block]
    if l then
      local keys = {}
      for _, r in ipairs(l) do
        keys[#keys + 1] = table.concat({ tostring(r.item or r.id or r.npc or r.spell or r.quest), tostring(r.how), tostring(r.spell),
          tostring(r.role), tostring(r.chance), tostring(r.mark), tostring(r.name), tostring(r.side) }, "/")
      end
      parts[#parts + 1] = block .. "=" .. table.concat(keys, ",")
    end
  end
  return table.concat(parts, ";")
end

local SAMPLE_C = { 3715, 12943, 10837, 3033, 823 }
local SAMPLE_I = { 2589, 7909, 2318, 182, 253665 }
local nowKeys = {}
for _, id in ipairs(SAMPLE_C) do nowKeys["c" .. id] = rowsKey(cFacts[id] or WD.creature(id, { now = true })) end
for _, id in ipairs(SAMPLE_I) do nowKeys["i" .. id] = rowsKey(iFacts[id] or WD.item(id, { now = true })) end

local function drive(limit)
  local n = 0
  while WD.busy() and n < (limit or 1e6) do WD.step() n = n + 1 end
  return n
end

WD.reset()
do
  local f = WD.creature(3715)
  ok(f.ready == false and f.wait.drops and f.progress == 0, "a page opened without `now` waits for its slices")
  local last, monotone, steps = 0, true, 0
  while WD.busy() do
    WD.step()
    steps = steps + 1
    if f.progress < last then monotone = false end
    last = f.progress
  end
  ok(f.ready and f.progress == 1 and next(f.wait) == nil, "the page finishes in slices (" .. steps .. ")")
  ok(monotone, "its progress only grows")
  ok(WD.creature(3715) == f, "an open page is kept: the same table comes back")
end
local sliceSame = 0
for _, id in ipairs(SAMPLE_C) do
  local f = WD.creature(id) drive()
  if ok(rowsKey(f) == nowKeys["c" .. id], "creature " .. id .. ": sliced rows = rows finished at once") then sliceSame = sliceSame + 1 end
end
for _, id in ipairs(SAMPLE_I) do
  local f = WD.item(id) drive()
  if ok(rowsKey(f) == nowKeys["i" .. id], "item " .. id .. ": sliced rows = rows finished at once") then sliceSame = sliceSame + 1 end
end

-- pages waiting at once: the oldest gives way
WD.reset()
do
  local first = WD.creature(3715)
  for _, id in ipairs({ 2850, 4096, 10447, 2266 }) do WD.creature(id) end
  ok(first.dropped == true, "the oldest of " .. (WD.PENDING + 1) .. " waiting pages is dropped")
  drive()
  ok(first.ready ~= true, "a dropped page is not finished")
  local again = WD.creature(3715, { now = true })
  ok(again ~= first and again.ready, "opening it again makes it afresh")
end

-- the indexes: built in slices, then read at once
local INDEX_MEM, INDEX_STEPS = {}, {}
WD.reset()
for _, name in ipairs({ "quests", "recipes", "sells", "drops" }) do
  collectgarbage("collect")
  local before = collectgarbage("count")
  ok(WD.build(name), "build " .. name)
  local state = WD.index(name)
  ok(state == "queued", name .. " index queued")
  INDEX_STEPS[name] = drive()
  collectgarbage("collect")
  INDEX_MEM[name] = collectgarbage("count") - before
  local st, p, entries = WD.index(name)
  ok(st == "ready" and p == 1 and entries > 0, name .. " index ready (" .. entries .. " entries, " .. INDEX_STEPS[name] .. " slices)")
end
ok(WD.build("nonsense") == false, "an unknown index is refused")
local indexSame = 0
for _, id in ipairs(SAMPLE_C) do
  local f = WD.creature(id)
  local steps = drive()
  if ok(rowsKey(f) == nowKeys["c" .. id], "creature " .. id .. ": rows from the indexes = rows by scanning") then indexSame = indexSame + 1 end
end
for _, id in ipairs(SAMPLE_I) do
  local f = WD.item(id)
  drive()
  if ok(rowsKey(f) == nowKeys["i" .. id], "item " .. id .. ": rows from the indexes = rows by scanning") then indexSame = indexSame + 1 end
end

---------------------------------------------------------------------------------------------------------------
-- 7. the queue: asked again goes to the front; cancel; no late rows for a cancelled page
---------------------------------------------------------------------------------------------------------------

WD.reset()
do
  local a = WD.creature(3715)
  local b = WD.creature(2850)
  local c = WD.creature(4096)
  ok(WD.creature(3715) == a, "asking again for a waiting page gives the same table")
  WD.step()
  ok(a.progress > 0 and b.progress == 0 and c.progress == 0, "a page asked for again goes to the front of the work")
  local n = WD.cancel(a)
  ok(n == 1 and a.cancelled == true, "WD.cancel(page) stops a waiting page")
  local was, drops = a.progress, #a.drops
  drive()
  ok(a.ready ~= true and a.progress == was and #a.drops == drops, "a cancelled page gets no more rows")
  ok(b.ready and c.ready, "the other pages still finish")
  local again = WD.creature(3715)
  ok(again ~= a, "asking for a cancelled page makes a new one")
  drive()
  ok(again.ready and a.ready ~= true and #a.drops == drops, "the new page fills; the cancelled one stays as it was")
  local d = WD.item(2318)
  local e = WD.creature(10447, { side = "H" })
  ok(WD.cancel("item", 2318) == 1 and WD.cancel("creature", 10447) == 1 and d.cancelled and e.cancelled,
    "WD.cancel(kind, id) stops a waiting page (a creature on either side)")
  ok(not WD.busy(), "nothing left to do after both are cancelled")
  ok(WD.cancel(again) == 0, "cancelling a finished page does nothing (it is kept)")
end

---------------------------------------------------------------------------------------------------------------
-- 8. a damaged part: the reads done when a page opens give a reason, never an error
---------------------------------------------------------------------------------------------------------------

do
  local function boom() error("damaged data file") end
  local stubs = { { Q, "npc" }, { T, "npc" }, { C, "trainer" }, { C, "teaches" }, { C, "sellers" }, { C, "recipeItem" },
    { I, "item" } }
  local saved = {}
  for i, s in ipairs(stubs) do saved[i] = s[1][s[2]] s[1][s[2]] = boom end
  WD.reset()
  local okC, c = pcall(WD.creature, 3033, { now = true })
  local okI, it = pcall(WD.item, 12683, { now = true })
  for i, s in ipairs(stubs) do s[1][s[2]] = saved[i] end
  ok(okC and c and c.ready, "creature page with damaged parts: no error (" .. tostring(okC or c) .. ")")
  ok(okI and it and it.ready, "item page with damaged parts: no error (" .. tostring(okI or it) .. ")")
  if okC and c then
    local function says(b) return type(c.why[b]) == "string" and c.why[b]:find("could not be read", 1, true) ~= nil end
    ok(says("basic") and says("dialogue") and says("trainer") and says("teaches") and c.teaches == nil and c.trainer == nil
      and c.places == nil, "creature: damaged reads give nil blocks with a reason")
    ok(type(c.drops) == "table" and type(c.quests) == "table", "creature: the blocks that could be read still fill")
  end
  if okI and it then
    local function says(b) return type(it.why[b]) == "string" and it.why[b]:find("could not be read", 1, true) ~= nil end
    ok(says("basic") and says("soldBy") and says("teaches") and it.soldBy == nil and it.teaches == nil,
      "item: damaged reads give nil blocks with a reason")
    ok(type(it.droppedBy) == "table" and type(it.usedIn) == "table", "item: the blocks that could be read still fill")
  end
  -- a half-written data string
  local orig = K.raw.world.drops[2318]
  K.raw.world.drops[2318] = orig:sub(1, math.floor(#orig / 2)) .. "x86"
  WD.reset()
  local okH, h = pcall(WD.item, 2318, { now = true })
  K.raw.world.drops[2318] = orig
  ok(okH and h.ready and #h.droppedBy > 0, "a half-written drop string: no error, the whole lines still show")
  local origN = K.raw.quests.npcs[3715]
  K.raw.quests.npcs[3715] = "[19'Wrathtail Se"
  if Q.reset then Q.reset() end
  WD.reset()
  local okN, n = pcall(WD.creature, 3715, { now = true })
  K.raw.quests.npcs[3715] = origN
  if Q.reset then Q.reset() end
  ok(okN and n.ready, "a cut creature record: no error (" .. tostring(okN and (n.why.basic or "read") or n) .. ")")
  WD.reset()
end

---------------------------------------------------------------------------------------------------------------
-- 4. a part that is absent
---------------------------------------------------------------------------------------------------------------

do
  local saved = {}
  for _, name in ipairs({ "World", "Crafts", "Quests", "Items", "Text" }) do saved[name] = K.parts[name] end
  local function without(name, fn)
    K.parts[name] = nil
    WD.reset()
    local okRun, err = pcall(fn)
    K.parts[name] = saved[name]
    ok(okRun, "without " .. name .. ": runs (" .. tostring(err) .. ")")
  end
  without("World", function()
    local c = WD.creature(3715, { now = true })
    ok(c.drops == nil and c.why.drops == WD.WHY.World and c.name == "Wrathtail Sea Witch", "no World part: no drops, a reason, the rest is there")
    local i = WD.item(2589, { now = true })
    ok(i.droppedBy == nil and i.containedIn == nil and i.why.droppedBy == WD.WHY.World and #i.usedIn > 0,
      "no World part: an item's droppers are nil with a reason, its recipes are there")
  end)
  without("Crafts", function()
    local c = WD.creature(12943, { now = true })
    ok(c.sells == nil and c.teaches == nil and c.why.sells == WD.WHY.Crafts and c.name ~= nil, "no Crafts part: no goods, no lessons, a reason")
    local i = WD.item(2318, { now = true })
    ok(i.soldBy == nil and i.madeBy == nil and i.usedIn == nil and i.why.usedIn == WD.WHY.Crafts and #i.droppedBy > 0,
      "no Crafts part: an item's crafts are nil with a reason, its droppers are there")
  end)
  without("Quests", function()
    local c = WD.creature(3715, { now = true })
    ok(c.name == nil and c.why.basic == WD.WHY.Quests and c.quests == nil and #c.drops > 0,
      "no Quests part: no name or quests, a reason; drops still come")
    local i = WD.item(182, { now = true })
    ok(i.quests == nil and i.why.quests == WD.WHY.Quests and i.name == "Garrick's Head", "no Quests part: an item's quests are nil with a reason")
  end)
  without("Items", function()
    local i = WD.item(2589, { now = true })
    ok(i.quality == nil and i.why.basic == WD.WHY.Items and #i.droppedBy > 0, "no Items part: no item record, a reason; droppers still come")
  end)
  without("Text", function()
    local c = WD.creature(6, { now = true })
    ok(c.dialogue == nil and c.why.dialogue == WD.WHY.Text, "no Text part: no dialogue, a reason")
  end)
  WD.reset()
  local u = WD.creature(999999999, { now = true })
  ok(u.ready and u.name == nil and u.why.basic ~= nil and #u.drops == 0 and #u.quests == 0, "an unknown creature: empty lists and a reason")
  local ui = WD.item(999999999, { now = true })
  ok(ui.ready and ui.name == nil and ui.why.basic ~= nil and #ui.droppedBy == 0, "an unknown item: empty lists and a reason")
  ok(WD.creature("x") == nil and WD.item(nil) == nil, "no id: nil")
  local c = WD.creature(3715, { now = true })
  ok(c.type == nil and type(c.why.type) == "string", "a creature's type is not shipped: nil with a reason")
end

---------------------------------------------------------------------------------------------------------------
-- 6. timing and memory
---------------------------------------------------------------------------------------------------------------

local RUN_C = { 3715, 2850, 1, 12943, 10837, 3033, 6109, 823 }
local RUN_I = { 2589, 7909, 4306, 117, 2318, 159, 253665, 3577 }
-- No clock to stop a slice here: WD.SLICE's counts alone bound it. The work a slice does is COUNTED through a clock
-- that never runs out (it always reads 0, so it never stops a slice: the same slices as with no clock) and is looked at
-- every few units (16 strings, 32 lines, 16 rows, 16, 8 or 4 decodes): a slice that looks more often than its largest
-- count allows (WD.SLICE.strings / 16, the scan's) did more than its counts allow. The wall clock is printed only.
local LOOKS_MAX = math.max(math.ceil(WD.SLICE.strings / 16), math.ceil(WD.SLICE.lines / 32), math.ceil(WD.SLICE.rows / 16)) + 2
local looked = 0
local function timedRun()
  WD.reset()
  WD.setClock(function() looked = looked + 1 return 0 end)
  collectgarbage("collect")
  local times, labels, looks = {}, {}, {}
  local function go(label)
    while WD.busy() do
      local l0 = looked
      local a = now()
      WD.step()
      times[#times + 1] = (now() - a) * 1000
      labels[#times] = label
      looks[#times] = looked - l0 - 1                     -- the slice's own first look (its start) not counted
    end
  end
  for _, id in ipairs(RUN_C) do WD.creature(id) go("creature " .. id) end
  for _, id in ipairs(RUN_I) do WD.item(id) go("item " .. id) end
  for _, name in ipairs({ "quests", "recipes", "sells", "drops" }) do WD.build(name) go("index " .. name) end
  WD.setClock(nil)
  return times, labels, looks
end
local best, labels, mostLooks, mostLooksAt
local runs = 3
for r = 1, runs do
  local t, l, lk = timedRun()
  if not best then
    best, labels = t, l
    mostLooks = 0
    for i, n in ipairs(lk) do if n > mostLooks then mostLooks, mostLooksAt = n, l[i] end end
  else
    ok(#t == #best, "run " .. r .. " takes the same slices (" .. #t .. ")")
    for i = 1, math.min(#t, #best) do if t[i] < best[i] then best[i] = t[i] end end
  end
end
ok(mostLooks <= LOOKS_MAX, ("no slice does more than WD.SLICE's counts allow (counted: at most %d looks of the clock a slice"
  .. " allowed, the most %d, %s)"):format(LOOKS_MAX, mostLooks, tostring(mostLooksAt)))
local worst, worstAt, total, byLabel = 0, nil, 0, {}
for i, ms in ipairs(best) do
  total = total + ms
  if ms > worst then worst, worstAt = ms, labels[i] end
  local b = byLabel[labels[i]] or { n = 0, ms = 0, worst = 0 }
  byLabel[labels[i]] = b
  b.n, b.ms, b.worst = b.n + 1, b.ms + ms, math.max(b.worst, ms)
end
say(("NOTE: wikidata_test: %d slices, longest %.2f ms (%s), all %.0f ms; best of %d runs (wall clock, information only)")
  :format(#best, worst, tostring(worstAt), total, runs))
for _, l in ipairs({ "creature 3715", "creature 1", "creature 10837", "item 2589", "item 7909", "index quests",
    "index recipes", "index sells", "index drops" }) do
  local b = byLabel[l]
  if b then say(("  %-16s %4d slices  %7.1f ms in all  longest %.2f ms"):format(l, b.n, b.ms, b.worst)) end
end

-- memory: each whole index, and one page
for _, name in ipairs({ "quests", "recipes", "sells", "drops" }) do
  say(("  index %-8s %8.0f KB, %d slices"):format(name, INDEX_MEM[name], INDEX_STEPS[name]))
end
ok(INDEX_MEM.drops < 40 * 1024, ("the drop index stays under 40 MB (%.1f MB; a table a row took about 140)"):format(INDEX_MEM.drops / 1024))
ok(INDEX_MEM.quests < 8 * 1024 and INDEX_MEM.recipes < 4 * 1024 and INDEX_MEM.sells < 4 * 1024, "the other indexes stay small")
do
  WD.reset()
  collectgarbage("collect")
  local before = collectgarbage("count")
  WD.creature(3715, { now = true })
  WD.item(7909, { now = true })
  collectgarbage("collect")
  local kb = collectgarbage("count") - before
  say(("  a creature page (187 drops) and an item page (1,900 droppers): %.0f KB, with the parts' own caches"):format(kb))
  ok(kb < 4 * 1024, "two big pages keep under 4 MB")
end

---------------------------------------------------------------------------------------------------------------
-- 9. The Compendium part (M1-053): everything above ran WITHOUT it (a player who has not installed the folder);
--    here it is loaded over the other parts
---------------------------------------------------------------------------------------------------------------

-- the gathering lines' kind by the guess (WD.GATHER, WD.holderOf) for every (spell, id) the World part files
local function guessOf(spell, id)
  local g = WD.gatherKind(spell)
  local h = WD.holderOf(g, id)
  return g, h
end
local GATHER_PAIRS = {}
do
  local seen = {}
  for _, name in ipairs({ "drops", "dropsShared" }) do
    for _, s in pairs(K.raw.world[name] or {}) do
      for sp, id in string.gmatch(s, "x(%d+)_(%d+)") do
        local key = sp .. "/" .. id
        if not seen[key] then seen[key] = true GATHER_PAIRS[#GATHER_PAIRS + 1] = { tonumber(sp), tonumber(id) } end
      end
    end
  end
end

do
  WD.reset()
  ok(WD.compendium() == nil and WD.hidden("creature", 11502) == false, "without the part: nothing is hidden")
  local _, _, _, from = WD.gatherOf(8613, 113)
  ok(from == "guess", "without the part: the gathering kind is the guess (WD.GATHER)")
  local f = WD.creature(3715, { now = true })
  ok(f.why.measured == WD.WHY.Compendium and f.combat == nil and f.hidden == false, "without the part: no measured facts, a reason")
  local fi = WD.item(2318, { now = true })
  ok(fi.why.measured == WD.WHY.Compendium and fi.durability == nil, "without the part: no item numbers, a reason")
end

local compLoaded, compWhy = true, nil
do
  local files = kdb.tocFiles(kdb.dir .. "/KoboldDB_Compendium/KoboldDB_Compendium.toc")
  if not files then compLoaded, compWhy = false, "no KoboldDB_Compendium.toc" end
  for _, name in ipairs(files or {}) do
    local chunk, err = loadfile(kdb.dir .. "/KoboldDB_Compendium/" .. name)
    if not chunk then compLoaded, compWhy = false, err break end
    local okRun, e = pcall(chunk, "KoboldDB_Compendium", {})
    if not okRun then compLoaded, compWhy = false, e break end
  end
end
local Cp = K.part("Compendium")
if ok(compLoaded and type(Cp) == "table" and WD.compendium() == Cp, "the Compendium part loads over the others: " .. tostring(compWhy)) then
  WD.reset()
  -- hidden: the closed raids' bosses and Lord Kazzak left out; Onyxia and Confront Yeh'kinya (8181) not
  for _, id in ipairs({ 11502, 14834, 15990, 12397 }) do
    local h, why = WD.hidden("creature", id)
    ok(h == true and why == "closed", "creature " .. id .. " is left out as closed content (" .. tostring(why) .. ")")
  end
  ok(WD.hidden("creature", 10184) == false, "Onyxia 10184 is not left out")
  -- re-pinned 2026-12-13 (snapshot kobold-2026-12-13h): Anachronos 15192, a Brood of Nozdormu person nobody has seen
  -- in Forever, is left out (he was a spot creature until then; the expectations skip left-out ids by rule now)
  ok(WD.hidden("creature", 15192) == true, "Anachronos 15192 is left out")
  for _, e in ipairs(EXPECT.creatures) do
    ok(WD.hidden("creature", e.id) == false, "spot creature " .. e.id .. " " .. tostring(e.name) .. " is shown")
  end
  ok(WD.hidden("quest", 8181) == false, "Confront Yeh'kinya 8181 is not left out")
  local fr = WD.creature(11502, { now = true })
  ok(fr.hidden == true and fr.hiddenWhy == "closed", "Ragnaros's page says hidden, closed")
  ok(WD.item(2318, { now = true }).hidden == false, "Light Leather's page is not hidden")

  -- the ready-made lookups give exactly what the built ones give (both with the part's gathering table)
  local function sortedKey(f)
    local parts = {}
    for _, block in ipairs({ "drops", "sells", "quests", "madeBy", "usedIn", "droppedBy", "containedIn", "soldBy" }) do
      local keys = {}
      for _, r in ipairs(f[block] or {}) do
        keys[#keys + 1] = table.concat({ tostring(r.item or r.id or r.npc or r.spell or r.quest), tostring(r.how),
          tostring(r.spell), tostring(r.role), tostring(r.chance), tostring(r.n), tostring(r.mark), tostring(r.source),
          tostring(r.shared), tostring(r.side), tostring(r.stock), tostring(r.count) }, "/")
      end
      table.sort(keys)
      parts[#parts + 1] = block .. "=" .. table.concat(keys, ",")
    end
    return table.concat(parts, ";")
  end
  local same, total, firstBad = 0, 0, nil
  local function both(kind, id)
    WD.reset() WD.READY_MADE = true
    local a = sortedKey(WD[kind](id, { now = true }))
    WD.reset() WD.READY_MADE = false
    local b = sortedKey(WD[kind](id, { now = true }))
    total = total + 1
    if a == b then same = same + 1 elseif not firstBad then firstBad = kind .. " " .. id end
  end
  for _, e in ipairs(EXPECT.creatures) do both("creature", e.id) end
  for _, e in ipairs(EXPECT.items) do both("item", e.id) end
  for _, id in ipairs({ 3715, 113, 69, 2734, 3134, 2908, 5164, 4494, 1 }) do both("creature", id) end
  -- review of M1-053: Runecloth 14047 (a craft needing a left-out material), Mageroyal 785 and 1074 (left-out droppers)
  for _, id in ipairs({ 2318, 2589, 4306, 7909, 12359, 2770, 14047, 785, 1074 }) do both("item", id) end
  WD.READY_MADE = true
  ok(same == total, ("the ready-made lists equal the built ones: %d of %d pages (%s)"):format(same, total, tostring(firstBad)))

  -- nothing left out inside a visible page's lists, either way (review of M1-053: the World part's own lines hold
  -- left-out droppers, e.g. Gurubashi Headhunter 11351 on Mageroyal 785)
  for _, mode in ipairs({ true, false }) do
    WD.reset() WD.READY_MADE = mode
    local leaks = {}
    for _, id in ipairs({ 785, 1074, 14047 }) do
      local fi = WD.item(id, { now = true })
      for _, b in ipairs({ "droppedBy", "containedIn" }) do
        for _, r in ipairs(fi[b] or {}) do
          if (r.holder == "creature" or r.holder == "object" or r.holder == "item") and WD.hidden(r.holder, r.id) then
            leaks[#leaks + 1] = id .. "<-" .. r.holder .. " " .. r.id
          end
        end
      end
      for _, r in ipairs(fi.soldBy or {}) do if WD.hidden("creature", r.npc) then leaks[#leaks + 1] = id .. " sold by " .. r.npc end end
    end
    ok(#leaks == 0, "no left-out creature, object or item in a visible item's lists (ready-made " .. tostring(mode) .. "): "
      .. table.concat(leaks, ", ", 1, math.min(#leaks, 5)))
  end
  WD.READY_MADE = true

  -- the part refuses its lists (another data build of World installed): WikiData builds its own, as without the part
  do
    local real = Cp.listsCurrent
    Cp.listsCurrent = function() return false, "World" end
    WD.reset()
    ok(WD.readyMade() == nil, "a part whose lists are refused is not read")
    WD.build("quests")
    local state, _, _, fromPart = WD.index("quests")
    ok(state == "queued" and fromPart == nil and WD.busy(), "refused lists: the quests index is built (" .. tostring(state) .. ")")
    WD.reset()
    local f = WD.creature(3715, { now = true })
    ok(#f.drops > 0, "refused lists: the creature page still lists drops by scan (" .. #f.drops .. ")")
    Cp.listsCurrent = real
    WD.reset()
  end

  -- the indexes are not built: the part's lists are ready at once
  WD.reset()
  for _, name in ipairs({ "quests", "recipes", "sells", "drops" }) do
    WD.build(name)
    local state, _, entries, fromPart = WD.index(name)
    ok(state == "ready" and fromPart == true and entries > 0 and not WD.busy(),
      name .. ": the part's ready-made list, nothing built (" .. tostring(entries) .. " entries)")
  end

  -- the gathering table: the part's (EG Link's evidence) against the guess; every difference listed
  local diffs, fromPart = {}, 0
  for _, p in ipairs(GATHER_PAIRS) do
    local how, holder, guessed, from = WD.gatherOf(p[1], p[2])
    if from == "part" then fromPart = fromPart + 1 end
    local gh, gholder = guessOf(p[1], p[2])
    if from == "part" and (how ~= gh or holder ~= gholder) then
      diffs[#diffs + 1] = ("%d/%d part %s %s, guess %s %s"):format(p[1], p[2], how, holder, gh, gholder)
    end
  end
  table.sort(diffs)
  say(("wikidata_test: gathering lines: %d (spell, id) pairs, %d from the part's table, %d differ from the guess")
    :format(#GATHER_PAIRS, fromPart, #diffs))
  for _, d in ipairs(diffs) do say("  " .. d) end
  -- the two found on 2026-12-13 (notes/wikidata.md): the guess is wrong in both. A new one fails here: look at it.
  local KNOWN = { ["10248/2734"] = true, ["1277271/257017"] = true }
  local unknown = {}
  for _, d in ipairs(diffs) do
    local key = d:match("^(%d+/%d+)")
    if not KNOWN[key] then unknown[#unknown + 1] = d end
  end
  ok(#unknown == 0, "every difference between the part's gathering table and the guess is a known one (" ..
    table.concat(unknown, "; ") .. ")")
  ok(fromPart == #GATHER_PAIRS, "every gathering line's kind comes from the part (" .. fromPart .. " of " .. #GATHER_PAIRS .. ")")

  -- names for the creatures the Quests part lacks: Light Leather's droppers
  WD.reset()
  local ll = WD.item(2318, { now = true })
  local unnamed, partNamed = 0, 0
  for _, r in ipairs(ll.droppedBy) do
    if not r.nameKnown then unnamed = unnamed + 1 end
    if r.nameMark == "F" then partNamed = partNamed + 1 end
  end
  say(("wikidata_test: Light Leather with the part: %d droppers named from the part (F), %d still \"creature <id>\"")
    :format(partNamed, unnamed))
  ok(partNamed > 20 and unnamed < 10, "the part names most of Light Leather's unnamed droppers")

  -- the spot checks: 12 creatures and 12 items against the snapshot (tools/wikidata_expect.py, `compendium`)
  local SC = EXPECT.compendium or { creatures = {}, items = {} }
  ok(#SC.creatures == 12 and #SC.items == 12, "12 creatures and 12 items to spot-check (" .. #SC.creatures .. ", " .. #SC.items .. ")")
  local whole = 0
  for _, e in ipairs(SC.creatures) do
    WD.reset()
    local f = WD.creature(e.id, { now = true })
    local tag = ("compendium creature %d (%s)"):format(e.id, e.why)
    local good = ok(f.name == e.name, tag .. ": name " .. tostring(f.name) .. " (snapshot " .. tostring(e.name) .. ")")
    -- the type: the snapshot's where it had one (the client's, G); since the part's fourth round most creatures have
    -- one, from the game's tables or records (G), a sighting (F) or the original game (~): the part's own value and
    -- the mark its source gives (the shipped part, not the snapshot's counts)
    local kd = Cp.kind(e.id)
    local wantType = e.type or (kd and kd.type)
    local wantMark = wantType and (kd and kd.type and WD.kindMark(kd.type_mark, kd.type_from) or "G") or nil
    good = ok(f.type == wantType and f.typeMark == wantMark and (kd == nil or kd.type_from ~= "original" or f.typeMark == "~"),
      tag .. ": type " .. tostring(f.type) .. " " .. tostring(f.typeMark) .. " (part " .. tostring(kd and kd.type) .. " from "
      .. tostring(kd and kd.type_from) .. ")") and good
    -- the workshop's side fix grew after the snapshot (239 in 2026-12-13c, 288 in the part rebuilt the same night):
    -- a fix the snapshot has must be there; one more is not a failure
    good = ok(not e.sideFixed or f.sideFixed == true, tag .. ": side fixed " .. tostring(f.sideFixed)) and good
    local lv = f.levelsSeen
    good = ok((e.lvLo == nil and lv == nil) or (lv and lv.lo == e.lvLo and lv.hi == e.lvHi and near(lv.n, e.lvN) and lv.mark == "C"),
      tag .. ": levels seen") and good
    good = ok((e.nearest == nil) == (f.nearest == nil) and (e.nearest == nil or f.nearest.name == e.nearest),
      tag .. ": nearest place " .. tostring(f.nearest and f.nearest.name)) and good
    local byLevel = {}
    for _, c in ipairs(f.combat or {}) do byLevel[c.level] = c end
    local cgood = #(f.combat or {}) == #e.combat
    for _, c in ipairs(e.combat) do
      local g = byLevel[c.level]
      if not g or g.healthMax ~= c.healthMax or g.meleeLow ~= c.meleeLow or g.meleeHigh ~= c.meleeHigh or g.mark ~= "C" then
        cgood = false
      end
    end
    good = ok(cgood, tag .. ": health and melee per level (" .. #(f.combat or {}) .. " levels, snapshot " .. #e.combat .. ")") and good
    good = ok(#(f.xp or {}) == e.xpRows and (e.xpFirst == nil or (f.xp[1].xp == e.xpFirst.xp
      and f.xp[1].characterLevel == e.xpFirst.characterLevel)), tag .. ": XP rows") and good
    local cs = set(f.casts, function(r) return r.spell end)
    local cgood2 = #(f.casts or {}) == #e.casts
    for _, s in ipairs(e.casts) do if not cs[s] then cgood2 = false end end
    for _, r in ipairs(f.casts or {}) do if r.mark ~= "C" then cgood2 = false end end
    good = ok(cgood2, tag .. ": spells cast") and good
    local o = f.original
    good = ok((e.respawnMin == nil and o == nil) or (o and o.armor == e.armor and o.respawnMin == e.respawnMin
      and o.resist.fire == e.resFire and o.mark == "~"), tag .. ": the original game's armour (" .. tostring(o and o.armor)
      .. ", doubted " .. tostring(e.armorDoubt) .. "), respawn, fire resistance, marked ~") and good
    if good then whole = whole + 1 end
  end
  -- Kobold DB's fifth round (rule 3's PlaceMap; the database agent named it): the Deer 883's nearest place is Maclure
  -- Vineyards (no nearest place in snapshot 13c; no longer one of the rule's picks since 13f)
  do
    WD.reset()
    local f = WD.creature(883, { now = true })
    local nn = f.nearest and f.nearest.name
    ok(nn == "Maclure Vineyards", "creature 883 (Deer): nearest place Maclure Vineyards (got " .. tostring(nn) .. ")")
  end
  local wholeI = 0
  for _, e in ipairs(SC.items) do
    WD.reset()
    local f = WD.item(e.id, { now = true })
    local tag = ("compendium item %d (%s)"):format(e.id, e.why)
    local good
    if WD.hidden("item", e.id) then
      -- left out by the part since the snapshot (22198: closed content): the page says so and carries none of its
      -- numbers
      good = ok(f.hidden == true and f.armor == nil and f.dps == nil, tag .. ": left out, no numbers")
    else
      good = ok(f.armor == e.armor and f.dps == e.dps, tag .. ": armour " .. tostring(f.armor) .. ", DPS " .. tostring(f.dps))
      good = ok(f.durability == e.durability and (f.durability == nil or (f.durabilityMark == "C" and f.durabilityPlayers == e.players)),
        tag .. ": durability " .. tostring(f.durability)) and good
    end
    if good then wholeI = wholeI + 1 end
  end
  say(("wikidata_test: Compendium spot checks against %s: %d of %d creatures, %d of %d items whole"):format(
    tostring(EXPECT.snapshot), whole, #SC.creatures, wholeI, #SC.items))

  -- the part's fourth round: what section 1 found gone is what the part leaves out
  for kind, ids in pairs(LEFT_OUT_NOW) do
    for id in pairs(ids) do ok(WD.hidden(kind, id), ("%s %d: left out by the shipped part"):format(kind, id)) end
  end
  for _, g in ipairs(GONE) do
    local h = false
    for _, k in ipairs(g.kinds) do if WD.hidden(k, g.id) then h = true end end
    ok(h, g.tag .. " " .. g.id .. ": gone from the page, and the part leaves it out")
  end
  do
    -- Lord Kazzak (not in Forever, the owner's ruling): hidden, and his page drops nothing
    WD.reset()
    local kz = WD.creature(12397, { now = true })
    ok(kz.hidden == true and #(kz.drops or {}) == 0, "Lord Kazzak 12397: hidden, drops nothing")
    -- a typed creature shows its type with its mark: the original game's "~", the game's records G
    local nT, nTilde, bad = 0, 0, 0
    for _, id in ipairs({ 69, 54, 60, 920, 4887, 14123, 8996, 10043, 8904 }) do
      WD.reset()
      local cf = WD.creature(id, { now = true })
      local kd = Cp.kind(id)
      if kd and kd.type then
        nT = nT + 1
        if cf.typeMark == "~" then nTilde = nTilde + 1 end
        if cf.type ~= kd.type or cf.typeMark ~= WD.kindMark(kd.type_mark, kd.type_from)
          or ((kd.type_from == "original") ~= (cf.typeMark == "~")) then bad = bad + 1 end
      end
    end
    ok(nT >= 5 and bad == 0, "typed creatures: type and mark as the part's source (" .. nT .. " typed, " .. nTilde .. " ~, " .. bad .. " wrong)")
    ok(WD.kindMark("~", "original") == "~", "kindMark: the original game's is ~")
    ok(WD.kindMark(nil, "cache") == "G", "kindMark: the game's cache is G")
    ok(WD.kindMark(nil, "sight") == "F", "kindMark: a sighting in Forever is F")
    -- without the part's kind call: no type, and the reason
    local realKind = rawget(Cp, "kind")
    rawset(Cp, "kind", nil)
    WD.reset()
    local nk = WD.creature(69, { now = true })
    ok(nk.type == nil and nk.why.type ~= nil, "without the kind call: no type, a reason")
    rawset(Cp, "kind", realKind)
    -- an item's carry limit (limitOf): Arena Master 19024's "Unique-Equipped: Arena Master (1)"
    local l = Cp.limitOf(19024)
    local wl = WD.itemLimit(19024)
    ok(l and wl and wl.label == ((l.flags or 0) % 2 == 1 and "Unique-Equipped" or "Unique")
      and wl.value == l.name .. " (" .. l.quantity .. ")", "WD.itemLimit words the part's limit (" .. tostring(wl and wl.text) .. ")")
    ok((WD.itemLimit(2589) == nil) == (Cp.limitOf(2589) == nil), "Linen Cloth: a limit only when the part has one")
    local realLim = rawget(Cp, "limitOf")
    rawset(Cp, "limitOf", nil)
    ok(WD.itemLimit(19024) == nil, "without limitOf: no limit line")
    rawset(Cp, "limitOf", realLim)
  end

  -- a creature only the part knows: its page has a name and a place
  for _, e in ipairs(SC.creatures) do
    if e.why == "name from the part" then
      WD.reset()
      local f = WD.creature(e.id, { now = true })
      ok(f.name == e.name and f.nameMark == "F" and f.fromCompendium and f.why.basic == nil,
        "creature " .. e.id .. ": the page has the part's name, marked F")
    end
  end
  -- a boss's fights (Edwin VanCleef 639: the Maps part names his fight, EG Link counted it) and his spells
  WD.reset()
  local ony = WD.creature(639, { now = true })
  say(("wikidata_test: Edwin VanCleef: %d fights seen (%s pulls, %s kills), %d spells, original armour %s"):format(
    #(ony.fights or {}), tostring(ony.fights and ony.fights[1].pulls), tostring(ony.fights and ony.fights[1].kills),
    #(ony.casts or {}), tostring(ony.original and ony.original.armor)))
  ok(ony.fights and ony.fights[1].kills and ony.fights[1].mark == "C", "Edwin VanCleef: his fight seen, counted (C)")
  ok(ony.casts and ony.casts[1].schools and ony.casts[1].castMs and ony.casts[1].mark == "C",
    "Edwin VanCleef: spells cast with school and cast time")
  ok(ony.original and ony.original.mark == "~", "Edwin VanCleef: the original game's facts, marked ~")

  -- the rows stay plain
  local plain = true
  for _, l in ipairs({ ony.combat, ony.casts, ony.xp, ony.fights }) do
    for _, r in ipairs(l or {}) do
      for k, v in pairs(r) do if type(v) == "function" then plain = false end end
    end
  end
  ok(plain, "the new rows hold no function")

  -- memory and time, a cold start each way, in a fresh process (the numbers go in notes/wikidata.md)
  local exe = arg and arg[-1]
  local script = debug.getinfo(1, "S").source:match("^@(.*)$")
  if exe and script and io.popen then
    local got = {}
    for _, mode in ipairs({ "scan", "part", "built" }) do
      local cmd = ('""%s" "%s" "%s" --measure %s"'):format(exe, script, ADDON, mode)
      local p = io.popen(cmd)
      local out = p and p:read("*a") or ""
      if p then p:close() end
      local line = out:match("MEASURE[^\n]*")
      got[mode] = line
      say("  " .. tostring(line or ("measure " .. mode .. ": no answer: " .. out:sub(1, 200))))
    end
    ok(got.scan and got.part and got.built, "the three measurements ran")
    local function num(line, key) return tonumber(line and line:match(key .. "=([%d.]+)")) end
    local gScan, gPart, gBuilt = num(got.scan, "garbage"), num(got.part, "garbage"), num(got.built, "garbage")
    local tScan, tPart = num(got.scan, "ms"), num(got.part, "ms")
    -- the pages alone: about the same memory either way (the scans make little garbage); the part saves the time, and
    -- the whole built lists (WD.build) are what it saves in memory
    ok(gPart and gScan and gPart < gScan + 1024, ("the ready-made lists: no more than 1 MB more garbage than the scans for the two pages (%s KB, scans %s KB)")
      :format(tostring(gPart), tostring(gScan)))
    ok(tPart and tScan and tPart < tScan, ("the ready-made lists are faster (%s ms, scans %s ms)"):format(tostring(tPart), tostring(tScan)))
    ok(gBuilt and gPart and gPart * 4 < gBuilt, ("the ready-made lists make far less garbage than building the lists (%s KB, built %s KB)")
      :format(tostring(gPart), tostring(gBuilt)))
  end
end
WD.reset()
WD.READY_MADE = true

-- 5. nothing but Lua, KoboldDB and the namespace was read
do
  local stray = {}
  for k in pairs(strayReads) do stray[#stray + 1] = tostring(k) end
  table.sort(stray)
  ok(#stray == 0, "no game call: no other global read or written (" .. table.concat(stray, ", ") .. ")")
end

say(("wikidata_test: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
