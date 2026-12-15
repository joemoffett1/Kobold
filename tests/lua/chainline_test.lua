-- tests/lua/chainline_test.lua: a quest's chain on the quest pages is its LINE (Chains.line, ticket M1-056,
-- notes/goals.md "Lines"), on Candle's quest page (Box.chainBlocks) and the Compendium's (WikiQuest WQ.chain).
--   luajit tests/lua/chainline_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. Scarlet Diversions (5096) is step 1 of 8, named Scholomance key; its three lead-ins (5093/5094/5095) are a
--      lead-in block, not steps; The Scourge Cauldrons (5228) is "also opens", not a step. A lead-in's own page
--      (5093) shows the chain it leads to with no step of its own. The cauldron line (5228) is its own chain.
--   1b. One number everywhere (review Must fix 1): the Labels line, the quest detail's chain row, the list's badge,
--      the All quests Chain column, /candle chain, the pane line and the Compendium give the page's "N of M"
--      (Chains.pos), over every Horde quest; Chains.pos keeps its answers, bounded, dropped with the data.
--   2. Over every quest of the data on both sides: each two steps in a row are linked by the data (the first's
--      `next` names the second, or the second needs the first), none left out (the other faction's quests are steps,
--      `other`); no step is a lead-in of the step after it. The old joined groups are gone.
--   2b. Symmetric (Should fix 3): every step's own page gives the same steps before it (one number), and from the
--      open quest on the very same line; also on the pages (Chains.shown). 2c. One key a line (Should fix 4), the
--      chains board lists none twice. 2d. The other faction's steps greyed and numbered (Should fix 5).
--   3. The 500-quest agreement: Candle's page and the Compendium's give the same steps and position; and the
--      prototype's WHOLE set (tests/lua/chainline_expect.lua, tools/chain_expect.py STRIDE 1, 3,973 chains): equal,
--      or differing for a counted reason (Should fix 6), none without one.
--   5. Each rule on a made quest set, several checks each (Should fix 7): back walk, forward walk, lead-in, branch
--      link, one key, loop guard (a runaway walk is stopped and fails).
--   4. No chain title names a place not known to be in Forever (Must fix 2), with and without the Compendium part:
--      9122 "Naxxramas attunement" is "Chain of 4 quests"; a line none of whose quests is in the game is not shown.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local PROTO = dofile(here .. "chainline_expect.lua")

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
  say(("chainline_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
local kdb = client.kdb
kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = kdb.load(true)
  if loadedDb then break end
  say("chainline_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local C, Box, WQ, DB = NS.Chains, NS.Box, NS.WikiQuest, NS.DB
if not ok(type(C) == "table" and type(C.line) == "function", "Chains.line exists") then finish() end

local function envFor(side)
  local e = {}
  for k, v in pairs(Box.env()) do e[k] = v end
  e.side = side
  return e
end
local function has(t, x)
  if type(t) == "number" then t = { t } end
  for _, y in ipairs(t or {}) do if math.abs(y) == x then return true end end
  return false
end
-- Box's blocks -> steps (each a list of quest ids), the lead-ins, the "also opens" ids, the head
local function page(id, env)
  local bb = Box.chainBlocks(id, env, true, {})
  local head = bb[1]
  if not (head and head.kind == "chain") then return nil end
  local steps, leads, opens, cur = {}, {}, {}, nil
  for j = 2, #bb do
    local b = bb[j]
    if b.kind == "step" then cur = nil steps[#steps + 1] = { b.quest }
    elseif b.kind == "group" and b.role then cur = b.role
    elseif b.kind == "group" then cur = "alts" steps[#steps + 1] = {}
    elseif b.kind == "qitem" then
      if cur == "alts" then table.insert(steps[#steps], b.quest)
      elseif cur == "lead" then leads[#leads + 1] = b.quest
      elseif cur == "opens" then opens[#opens + 1] = b.quest end
    end
  end
  return { head = head, steps = steps, leads = leads, opens = opens }
end
local function ids(steps) local t = {} for _, s in ipairs(steps) do t[#t + 1] = table.concat(s, "|") end return table.concat(t, ",") end

-- 1. Scarlet Diversions ----------------------------------------------------------------------------------------------
do
  local H = envFor("H")
  local p = page(5096, H)
  if ok(p, "5096 has a chain on Candle's page") then
    eq(p.head.count, "Step 1 of 8", "5096: Scarlet Diversions is step 1 of 8")
    eq(ids(p.steps), "5096,5098,838,964,5514,5802,5804,5511", "5096: the key line, as the prototype")
    ok(p.head.named and p.head.text:find("^Scholomance key"), "5096: named Scholomance key (" .. tostring(p.head.text) .. ")")
    table.sort(p.leads)
    eq(table.concat(p.leads, ","), "5093,5094,5095", "5096: the three Call to Arms quests are lead-ins")
    eq(table.concat(p.opens, ","), "5228", "5096: The Scourge Cauldrons is another chain, linked")
    for _, s in ipairs(p.steps) do
      for _, x in ipairs(s) do ok(x ~= 5093 and x ~= 5094 and x ~= 5095 and x ~= 105 and x ~= 5228, "5096: no step " .. x) end
    end
  end
  local c = WQ.chain(5096, H)
  eq(c and c.at, 1, "5096: the Compendium page, step 1")
  eq(c and c.n, 8, "5096: the Compendium page, of 8")
  eq(c and c.leads and #c.leads, 3, "5096: the Compendium page has the three lead-ins")
  local rows = WQ.chainRows({ env = H, q = DB.quest(5096, "H"), chain = c, id = 5096 })
  local before, numbered = 0, 0
  for _, r in ipairs(rows) do if r.step == "before" then before = before + 1 else numbered = numbered + 1 end end
  eq(before, 3, "5096: the Compendium chain table, three rows 'before'")
  eq(numbered, 8, "5096: the Compendium chain table, eight numbered rows")
  -- a lead-in's own page: the chain it leads to, itself a lead-in
  local p3 = page(5093, H)
  if ok(p3, "5093 (a lead-in) shows the chain it leads to") then
    eq(p3.head.at, nil, "5093: no step of its own")
    eq(#p3.steps, 8, "5093: the eight steps")
    ok(has(p3.leads, 5093), "5093: listed as a lead-in")
    eq(p3.head.count, "8 steps", "5093: the count")
  end
  local c3 = WQ.chain(5093, H)
  eq(c3 and c3.at, nil, "5093: the Compendium page gives no step number")
  -- the cauldron line is its own chain, from Scarlet Diversions (5228 needs 5096: the data says so)
  local p4 = page(5228, H)
  if ok(p4, "5228 has a chain") then
    eq(p4.steps[1] and p4.steps[1][1], 5096, "5228: starts with Scarlet Diversions (its prerequisite)")
    eq(p4.steps[2] and p4.steps[2][1], 5228, "5228: step 2")
    for _, s in ipairs(p4.steps) do ok(s[1] ~= 5098 and s[1] ~= 5511, "5228: no key-line step " .. s[1]) end
  end
  -- Alas, Andorhal (105): its own line from All Along the Watchtowers
  local p5 = page(105, H)
  ok(p5 and #p5.steps <= 3, "105: a short line of its own (" .. (p5 and ids(p5.steps) or "none") .. ")")
end

-- 1b. one number everywhere (review of M1-056, Must fix 1): every place that shows a step number or a chain's length
-- says the quest page's. The Labels line, the quest detail's chain row, the list's badge (View.chain), the All quests
-- Chain column (Query), /candle chain and the pane line, for 5096 (was "Chain 2 of 12" under "Step 1 of 8"), 1642 and
-- 1071 (the review's), then Chains.pos against the page over every quest of one side.
local function labelChain(id, env)
  local q = DB.quest(id, env.side)
  for _, l in ipairs(NS.Labels.of(q, env.side, env)) do if l.key == "chain" then return l.text end end
  return nil
end
local function detailChain(id, env)
  for _, r in ipairs(NS.Model.questDetail(id, env) or {}) do if r.kind == "chain" then return r.text end end
  return nil
end
local function chatChain(id)
  local said = {}
  local realPrint = NS.print
  NS.print = function(t) said[#said + 1] = tostring(t) end
  local okC = pcall(NS.Chat.chain, tostring(id))
  NS.print = realPrint
  return okC and said[1] or nil
end
do
  local H = envFor("H")
  for _, id in ipairs({ 5096, 1642, 1071, 1641 }) do
    local side = (DB.quest(id, "H") and "H") or "A"
    local e = envFor(side)
    local p = page(id, e)
    local at, n = p and p.head.at, p and #p.steps
    local want = at and ("Chain " .. at .. " of " .. n) or nil
    if ok(p and at, id .. ": a page with a step") then
      eq(labelChain(id, e), want, id .. ": the Labels line says the page's numbers")
      local d = detailChain(id, e)
      ok(d and d:find("^" .. want .. ": "), id .. ": the quest detail's chain row (" .. tostring(d) .. ")")
      local v = NS.View.chain(DB.quest(id, side), e)
      eq(v and v.text, at .. "/" .. n, id .. ": the list's badge")
      eq(v and NS.Panel.chainWords(v):match("step %d+ of %d+$"), "step " .. at .. " of " .. n, id .. ": the badge's words")
      local row = NS.Query.row(DB.quest(id, side), e)
      eq(row and row.chain and NS.Query.column("chain").cell(row), at .. " of " .. n, id .. ": the All quests Chain column")
      local pl
      for _, l in ipairs(C.paneLines(id, e)) do if l.kind == "chain" then pl = l.text end end
      ok(pl and pl:find("%(" .. at .. " of " .. n .. "%)$"), id .. ": the pane line (" .. tostring(pl) .. ")")
      local wq = WQ.chain(id, e)
      eq(wq and (wq.at .. " of " .. wq.n), at .. " of " .. n, id .. ": the Compendium page")
    end
  end
  eq(labelChain(5096, H), "Chain 1 of 8", "5096: Labels says Chain 1 of 8 (was 2 of 12)")
  -- /candle chain (its own env, the character playing): the page's numbers for that env
  if ok(NS.Chat and type(NS.Chat.chain) == "function", "/candle chain exists") then
    for _, id in ipairs({ 5096, 1642, 1071 }) do
      local e = Box.env()
      local pos = C.pos(id, e)
      local said = chatChain(id)
      if pos then
        ok(said and said:find(": this is step " .. pos.index .. " of " .. pos.count, 1, true),
          "/candle chain " .. id .. " says the page's step " .. pos.index .. " of " .. pos.count .. " (" .. tostring(said) .. ")")
      else
        ok(said and said:find("not part of a chain", 1, true), "/candle chain " .. id .. ": no line here (" .. tostring(said) .. ")")
      end
    end
  end
  -- every quest of the Horde side: Chains.pos is the page's head (step and count), or nil where the page has no step
  local all = DB.questIds()
  table.sort(all)
  local tried, bad, firstBad = 0, 0, nil
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") then
      tried = tried + 1
      local p = page(id, H)
      local pos = C.pos(id, H)
      local same
      if p and p.head.at then same = pos ~= nil and pos.index == p.head.at and pos.count == #p.steps and pos.key == p.head.key
      else same = pos == nil end
      if not same then bad = bad + 1 firstBad = firstBad or id end
    end
  end
  ok(tried > 2500, "Horde quests tried (" .. tried .. ")")
  eq(bad, 0, "Chains.pos equals the quest page's step and count on every Horde quest (first: " .. tostring(firstBad) .. ")")
  -- the cache: a second pass over the same quests works nothing out again
  local before = C.posStats.worked
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") then C.pos(id, H) end
  end
  eq(C.posStats.worked, before, "Chains.pos keeps its answers: a second pass works out none")
  -- bounded: a small cap drops the bucket whole and answers stay right
  local cap = C.POS_MAX
  C.POS_MAX = 50
  local okCap = true
  for i = 1, 400 do
    local id = all[i]
    local p = DB.quest(id, "H") and page(id, H)
    local pos = C.pos(id, H)
    if p and p.head.at and not (pos and pos.index == p.head.at) then okCap = false end
  end
  C.POS_MAX = cap
  ok(okCap, "with a cap of 50 the answers stay the page's")
  -- dropped with the data (second review, Should fix 6: a reset keeping the answers passed): 5096 is kept, then reset
  C.pos(5096, H)
  local wk = C.posStats.worked
  C.pos(5096, H)
  eq(C.posStats.worked, wk, "5096's answer is kept before the reset")
  C.reset()
  local w0 = C.posStats.worked
  C.pos(5096, H)
  eq(C.posStats.worked, w0 + 1, "Chains.reset drops the kept answers")
  -- a quest-log change costs nothing (second review, Should fix 1): the answers are kept per side, race, class and the
  -- not-in-game switch, not per env version; a quest turned in, or one taken, works out nothing again
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") then C.pos(id, H) end
  end
  local H2 = {}
  for k, v in pairs(H) do H2[k] = v end
  local d2, l2 = {}, {}
  for k, v in pairs(type(H.done) == "table" and H.done or {}) do d2[k] = v end
  for k, v in pairs(type(H.log) == "table" and H.log or {}) do l2[k] = v end
  d2[5096], l2[5098] = true, {}
  H2.done, H2.log = d2, l2
  local realV = NS.envVersion
  NS.envVersion = function() return 987654 end
  local w1 = C.posStats.worked
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") then C.pos(id, H2) end
  end
  NS.envVersion = realV
  eq(C.posStats.worked - w1, 0, "a quest turned in and one taken (new env version): no answer worked out again")
  eq(C.posKey(H), C.posKey(H2), "the answers' key holds no quest log or version")
  -- ... but a line whose every quest is not in the game appears when the game shows one of them (in the log)
  local hiddenLine
  local showAll = envFor("H")
  showAll.showNotInGame = true
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") and NS.Model.notInGame(id) and not C.pos(id, H) and C.pos(id, showAll) then
      hiddenLine = id
      break
    end
  end
  if ok(hiddenLine, "a quest on a line hidden as not in the game") then
    local H3 = {}
    for k, v in pairs(H) do H3[k] = v end
    local l3 = {}
    for k, v in pairs(type(H.log) == "table" and H.log or {}) do l3[k] = v end
    l3[hiddenLine] = {}
    H3.log = l3
    local p3 = C.pos(hiddenLine, H3)
    ok(p3 ~= nil, hiddenLine .. ": in the log, its line shows (the kept answer is worked out again)")
    eq(C.pos(hiddenLine, H) and true or false, false, hiddenLine .. ": out of the log again, hidden again")
  end
  -- the name of an unnamed line is worked out when read; the Chain column sorts without it (plain sortName)
  local unnamed
  for _, id in ipairs(all) do
    local p = DB.quest(id, "H") and C.pos(id, H)
    if p and not p.named then unnamed = p break end
  end
  if ok(unnamed, "an unnamed line") then
    ok(rawget(unnamed, "name") == nil and type(unnamed.sortName) == "string", "its name is not worked out until read")
    ok(type(unnamed.name) == "string" and rawget(unnamed, "name") == unnamed.name, "read once, then kept (" .. tostring(unnamed.name) .. ")")
  end
end

-- 1c. the second review's Should fix (M1-056) -------------------------------------------------------------------------
do
  local A, H = envFor("A"), envFor("H")
  -- 3: race variants the data links by `next` only keep their chain: 1794 The Tome of Valor (dwarf, beside 1793,
  -- human; both `next` 1649) and 7670 Lord Grayson Shadowbreaker (beside 7638, which 7637 lists alone)
  for _, t in ipairs({ { 1794, 1793, PROTO[1794] and #PROTO[1794] or 8 }, { 7670, 7638, nil } }) do
    local id, twin = t[1], t[2]
    local L = C.line(id, "A")
    if ok(L, id .. " has a chain again") then
      eq(L.index, 1, id .. ": step 1")
      local s1 = L.steps[1]
      ok(s1.any and has(s1.any, id) and has(s1.any, twin), id .. ": step 1 is the set of " .. id .. " and " .. twin)
      local L2 = C.line(twin, "A")
      eq(L2 and L2.key, L.key, id .. ": the same line as " .. twin .. "'s page")
      eq(L2 and L2.count, L.count, id .. ": the same length as " .. twin .. "'s page")
      if t[3] then eq(L.count, t[3], id .. ": the prototype's length") end
    end
    ok(C.pos(id, A) ~= nil, id .. ": a step number in the lists too")
  end
  -- 4: /candle chain prints the page's line: as many numbered steps as the page, this quest at the page's step
  local function chatAll(id)
    local said = {}
    local realPrint = NS.print
    NS.print = function(t) said[#said + 1] = tostring(t) end
    local okC = pcall(NS.Chat.chain, tostring(id))
    NS.print = realPrint
    return okC and said or {}
  end
  local e = Box.env()
  local all = DB.questIds()
  table.sort(all)
  local tried, bad, firstBad = 0, 0, nil
  for i = 1, #all, 7 do
    local id = all[i]
    local p = C.pos(id, e)
    if p then
      tried = tried + 1
      local said = chatAll(id)
      local nums, hereAt = 0, nil
      for _, l in ipairs(said) do
        local n = tonumber(l:match("^  (%d+)%. "))
        if n then nums = nums + 1; if l:find("<- this quest", 1, true) then hereAt = n end end
      end
      local pg = page(id, e)
      if nums ~= p.count or hereAt ~= p.index or not pg or #pg.steps ~= nums then bad = bad + 1; firstBad = firstBad or id end
    end
  end
  ok(tried > 300, "/candle chain tried on " .. tried .. " quests with a step")
  eq(bad, 0, "/candle chain lists the page's steps, this quest at its number (first: " .. tostring(firstBad) .. ")")
  if DB.quest(206, e.side) and C.pos(206, e) then
    local n206 = 0
    for _, l in ipairs(chatAll(206)) do if l:match("^  %d+%. ") then n206 = n206 + 1 end end
    eq(n206, C.pos(206, e).count, "206: as many steps listed as 'step N of M' says (was 7 under 'step 4 of 4')")
  end
  -- 5: a fork start (a quest opening two ways or more, no `next`) has no line of its own and is step 1 on each way's
  -- page, as the approved prototype draws it (compendium.html `chain`: 20 Blackrock Menace has no chain, 19's chain is
  -- 20, 19). One rule: such a quest is numbered on another page only when the prototype gives it no chain of its own
  local p20 = C.pos(20, A)
  eq(p20, nil, "20 (opens 19 and 115): no step on its own page, as the prototype")
  eq(PROTO[20], nil, "the prototype gives 20 no chain")
  local L19 = C.line(19, "A")
  eq(L19 and L19.steps[1].id, 20, "19's page: 20 is step 1, as the prototype (" .. table.concat(PROTO[19] or {}, ",") .. ")")
  local numbered = {}
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and (not q.side or q.side == "H") then
      local L = C.line(id, H)
      if L and L.index and #L.steps >= 2 then
        for _, s in ipairs(L.steps) do if not s.any then numbered[s.id] = true end end
      end
    end
  end
  local forks, unlike = 0, 0
  for id in pairs(numbered) do
    if not C.pos(id, H) and DB.quest(id, "H") and not (DB.quest(id, "H").side == "A") then
      forks = forks + 1
      if PROTO[id] and #PROTO[id] > 1 and C.line(id, H) == nil then unlike = unlike + 1 end
    end
  end
  say(("chainline_test: /candle chain = the page on %d quests; %d fork starts numbered only on other pages (Horde), %d unlike the prototype"):format(tried, forks, unlike))
  ok(forks > 20, "quests numbered on other pages with no number of their own (" .. forks .. ")")
  eq(unlike, 0, "each is a quest the prototype gives no chain of its own either")
end

-- 2. every quest, both sides: steps linked by the data, no lead-in a step ------------------------------------------
do
  local all = DB.questIds()
  table.sort(all)
  local lines, unlinked, otherLines, leadSteps, longest, firstBad, badOther = 0, 0, 0, 0, 0, nil, 0
  local distinct = {}
  for _, id in ipairs(all) do
    for _, side in ipairs({ "A", "H" }) do
      local q = DB.quest(id, side)
      if q and (not q.side or q.side == side) then
        local L = C.line(id, side)
        if L then
          lines = lines + 1
          distinct[side .. L.key] = true
          if #L.steps > longest then longest = #L.steps end
          if L.others > 0 then otherLines = otherLines + 1 end
          local nOther = 0
          for _, s in ipairs(L.steps) do
            if s.other then
              nOther = nOther + 1
              local qs = DB.quest(s.id, side)
              if not (qs and qs.side and qs.side ~= side) then badOther = badOther + 1 end
            end
          end
          if nOther ~= L.others then badOther = badOther + 1 end
          for j = 2, #L.steps do
            local a, b = L.steps[j - 1], L.steps[j]
            local linked = false
            for _, x in ipairs(a.any or { a.id }) do
              local qa, qb = DB.quest(x, side), DB.quest(b.id, side)
              if (qa and tonumber(qa.next) == b.id) or (qb and (has(qb.preAll, x) or has(qb.preAny, x))) then linked = true end
              if qa and tonumber(qa.breadcrumbFor) == b.id then leadSteps = leadSteps + 1 end
            end
            -- no step is left out any more (the other faction's are steps, `other`): every pair is linked
            if not linked then unlinked = unlinked + 1 firstBad = firstBad or (id .. side) end
          end
        end
      end
    end
  end
  local nd = 0
  for _ in pairs(distinct) do nd = nd + 1 end
  ok(lines > 2000, "lines on both sides (" .. lines .. ")")
  eq(unlinked, 0, "every two steps in a row are linked by the data, none left out (first: " .. tostring(firstBad) .. ")")
  eq(leadSteps, 0, "no lead-in is a step before the quest it leads to")
  eq(badOther, 0, "a step marked `other` is the other faction's only, and `others` counts them")
  ok(otherLines >= 1 and otherLines < 200, "pages whose line holds a step of the other faction: some, not many (" .. otherLines .. ")")
  ok(longest < 82, "no line as long as the old joined group of 82 (" .. longest .. ")")
  say("chainline_test: " .. lines .. " pages with a line, " .. nd .. " distinct lines, longest " .. longest .. ", "
    .. otherLines .. " with a step of the other side (greyed, numbered)")
end

-- 2b. symmetric (review of M1-056, Should fix 3): over ALL quests of both sides, for every line and every step of it,
-- the step's own page gives the same steps up to that step (the same number), and from the open quest on, the very
-- same line (same steps, same key). Before a fork (a quest whose line goes on another way, 1085 opens two ways) only
-- the steps up to it are the same: a quest is on one line from its own page. A quest of a "one of" set that has a
-- step before of its own is on that line from its own page (counted, not compared).
local lineCache = {}
local function lineOf(id, side)
  local k = side .. id
  local v = lineCache[k]
  if v == nil then v = C.line(id, side) or false; lineCache[k] = v end
  return v or nil
end
local function stepKey(s)
  local t = {}
  for _, x in ipairs(s.any or { s.id }) do t[#t + 1] = x end
  table.sort(t)
  return table.concat(t, "|")
end
do
  local all = DB.questIds()
  table.sort(all)
  local pairsN, twoNumbers, notSame, forks, ownLine, firstTwo, firstNot = 0, 0, 0, 0, 0, nil, nil
  for _, id in ipairs(all) do
    for _, side in ipairs({ "A", "H" }) do
      local q = DB.quest(id, side)
      if q and (not q.side or q.side == side) then
        local L = lineOf(id, side)
        if L and L.index and #L.steps >= 2 then
          for i, s in ipairs(L.steps) do
            for _, x in ipairs(s.any or { s.id }) do
              -- a set's other alternatives may go on their own way (Path of Defense 1498 and Ulag the Cleaver 1819
              -- are one set before 1502 and before 1820): counted, not compared; the set's own quest (s.id) is
              if x ~= s.id then ownLine = ownLine + 1
              else
                pairsN = pairsN + 1
                local M = lineOf(x, side)
                local at = M and #M.steps >= 2 and M.index
                -- the open quest's own step, when the open quest is another alternative of it: from here on as before
                local fwd = i > L.index or (i == L.index and x == id)
                if not fwd and not at then
                  -- a quest that opens several ways (Blackrock Menace 20 opens 19 and 115; Claiming Arathi Basin 8374
                  -- opens five): on its own page no line goes on from it, so it shows none: a fork, no second number
                  forks = forks + 1
                else
                  -- the same quest at each step before (a step's "one of" set is what the NEXT quest takes, so it may
                  -- list more on a page whose line goes on another way: Call of Earth 1517 is one of 2 before 1462,
                  -- one of 3 before 1518, step 2 on both)
                  local samePrefix = at == i
                  for k = 1, i do samePrefix = samePrefix and M.steps[k] and M.steps[k].id == L.steps[k].id end
                  if not samePrefix then twoNumbers = twoNumbers + 1 firstTwo = firstTwo or (id .. side .. ">" .. x) end
                  if fwd then
                    local same = samePrefix and #M.steps == #L.steps and M.key == L.key
                    for k = i + 1, #L.steps do same = same and stepKey(M.steps[k]) == stepKey(L.steps[k]) end
                    if not same then notSame = notSame + 1 firstNot = firstNot or (id .. side .. ">" .. x) end
                  elseif samePrefix and (#M.steps ~= #L.steps or M.key ~= L.key) then
                    forks = forks + 1
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  ok(pairsN > 15000, "steps compared with their own page (" .. pairsN .. ")")
  eq(twoNumbers, 0, "no step has two numbers: its own page gives the same steps before it (first: " .. tostring(firstTwo) .. ")")
  eq(notSame, 0, "from the open quest on, every step's own page gives the same line (first: " .. tostring(firstNot) .. ")")
  say(("chainline_test: symmetric over %d steps; %d before a fork (own line goes on another way), %d set members with a line of their own"):format(
    pairsN, forks, ownLine))
  -- the same on the pages themselves (Chains.shown, what Box draws, other races' variants left out), as the review
  -- counted (35 pages gave a step two numbers): every lone quest step's own page numbers it the same, or shows none
  local pagesN, twoOnPages, firstP = 0, 0, nil
  for _, side in ipairs({ "A", "H" }) do
    local e = envFor(side)
    for _, id in ipairs(all) do
      local q = DB.quest(id, side)
      local view = q and (not q.side or q.side == side) and C.shown(id, e)
      if view then
        pagesN = pagesN + 1
        for k, s in ipairs(view.steps) do
          if #s.ids == 1 then
            local p = C.pos(s.id, e)
            if p and p.index ~= k then twoOnPages = twoOnPages + 1 firstP = firstP or (id .. side .. ">" .. s.id) end
          end
        end
      end
    end
  end
  ok(pagesN > 4000, "pages with a chain (" .. pagesN .. ")")
  eq(twoOnPages, 0, "no page gives a step another number than the step's own page (first: " .. tostring(firstP) .. ")")
  -- the reviewer's case: Tome of Divinity, 1642 is the same step on 1641's page and its own
  for _, side in ipairs({ "A" }) do
    local a, b = lineOf(1641, side), lineOf(1642, side)
    if ok(a and b, "1641 and 1642 have lines (" .. side .. ")") then
      eq(b.index, 2, "1642 is step 2 on its own page, as on 1641's")
      eq(b.key, a.key, "1641's and 1642's pages give the same line")
    end
  end
end

-- 2c. one key a line (review of M1-056, Should fix 4): 5627's line has one key whichever of its first step's
-- alternatives is open; every line is keyed by its first step's lowest id; the Compendium's endgame chains board lists
-- no line twice.
do
  for _, side in ipairs({ "A", "H" }) do
    local L = lineOf(5627, side)
    if L then
      local keys = {}
      for _, s in ipairs(L.steps) do
        for _, x in ipairs(s.any or { s.id }) do
          local M = lineOf(x, side)
          if M and (not s.any or C.prevOf(x, side, side) == nil) then keys[M.key] = true end
        end
      end
      local n = 0
      for _ in pairs(keys) do n = n + 1 end
      eq(n, 1, "5627's line has one key from every page of it (" .. side .. ")")
    end
  end
  local bad = 0
  for k, L in pairs(lineCache) do
    if L then
      local low = L.steps[1].id
      for _, x in ipairs(L.steps[1].any or {}) do if x < low then low = x end end
      if L.key ~= "l" .. low .. ":" .. L.steps[#L.steps].id then bad = bad + 1 end
    end
  end
  eq(bad, 0, "every line is keyed by its first step's lowest id and its last step")
  for _, cs in ipairs({ "mine", "all" }) do
    local S = WQ.chainsBoard({ cs = cs })
    local seen, twice, rows = {}, 0, 0
    for _, s in ipairs(S) do
      if s.kind == "list" then
        for _, g in ipairs(s.groups) do
          for _, r in ipairs(g.rows) do
            rows = rows + 1
            -- a line is fixed by its last step (the steps before it are its walk back)
            if seen[r.lastId] then twice = twice + 1 end
            seen[r.lastId] = true
          end
        end
      end
    end
    ok(rows > 5, "the chains board lists chains (" .. cs .. ", " .. rows .. ")")
    eq(twice, 0, "the chains board lists no line twice (" .. cs .. ")")
  end
end

-- 2d. the other faction's steps (review of M1-056, Should fix 5): shown greyed and numbered on the page, never left out
do
  local all = DB.questIds()
  table.sort(all)
  local pagesN, badPages, firstBad, example = 0, 0, nil, nil
  for _, id in ipairs(all) do
    for _, side in ipairs({ "A", "H" }) do
      local q = DB.quest(id, side)
      local L = q and (not q.side or q.side == side) and lineOf(id, side)
      -- (a step of the other faction that is a same-named variant of a step for this character is left out with the
      -- other races' variants, Model.distinct: Akiris by the Bundle 623 beside 617; such a page is not counted)
      local e = L and L.others > 0 and L.index and envFor(side)
      local view = e and C.shown(id, e)
      local hasOther = false
      for _, s in ipairs(view and view.steps or {}) do if s.other then hasOther = true end end
      if hasOther then
        pagesN = pagesN + 1
        local bb = Box.chainBlocks(id, e, true, {})
        local nOther, okP = 0, bb[1] and bb[1].kind == "chain"
        for _, b in ipairs(bb) do
          if b.kind == "step" and b.other then
            nOther = nOther + 1
            okP = okP and b.state == "never" and type(b.num) == "number"
          end
        end
        local pos = C.pos(id, e)
        okP = okP and nOther >= 1 and pos ~= nil and pos.count == bb[1].n
        if not okP then badPages = badPages + 1 firstBad = firstBad or (id .. side)
        else example = example or (id .. side .. ": " .. bb[1].count .. ", " .. nOther .. " greyed") end
      end
    end
  end
  ok(pagesN >= 13, "pages with a step of the other faction (" .. pagesN .. ")")
  eq(badPages, 0, "each shows those steps greyed (state never), numbered, counted in N of M (first: " .. tostring(firstBad) .. ")")
  say("chainline_test: other faction's steps on " .. pagesN .. " pages, e.g. " .. tostring(example))
  -- Alliance 1385 (the review's): its Horde steps are steps
  local L = lineOf(1385, "A")
  if L then ok(L.others >= 1, "1385 (Alliance): the Horde steps are steps (" .. L.others .. ")") end
end

-- 3. the 500-quest agreement: Candle's page = the Compendium's = the prototype's ------------------------------------
do
  local all = DB.questIds()
  table.sort(all)
  local stepN = math.max(1, math.floor(#all / 500))
  local tried, withChain, differ, firstBad = 0, 0, 0, nil
  for i = 1, #all, stepN do
    if tried >= 500 then break end
    local id = all[i]
    local q = DB.quest(id, "H") or DB.quest(id, "A")
    local side = (q and q.side) or "H"
    local e = envFor(side)
    if DB.quest(id, side) then
      tried = tried + 1
      local p = page(id, e)
      local c = WQ.chain(id, e)
      local same
      if not p or #p.steps < 2 then same = (c == nil)
      else
        withChain = withChain + 1
        same = c ~= nil and c.n == #p.steps and c.at == p.head.at
        for k, s in ipairs(p.steps) do
          same = same and c.steps[k] and table.concat(c.steps[k].ids, "|") == table.concat(s, "|")
        end
      end
      if not same then differ = differ + 1 firstBad = firstBad or id end
    end
  end
  ok(tried >= 450, "the agreement tried about 500 quests (" .. tried .. ")")
  ok(withChain >= 150, "many have a chain (" .. withChain .. ")")
  eq(differ, 0, "Candle's quest page and the Compendium's give the same chain (first: " .. tostring(firstBad) .. ")")

  -- against the prototype, over its WHOLE set (every quest of its index with a chain, tools/chain_expect.py STRIDE 1:
  -- 3,973): its chain's quests, in order, are Candle's steps (a step of alternatives holds the prototype's one),
  -- except where the rule differs on purpose, each counted under the first reason that holds: a quest of the
  -- prototype's data no longer in Kobold DB's (or changed since its snapshot); Candle goes on to the one quest opened;
  -- a lead-in the prototype counts as step 1; a breadcrumb the prototype walks on from; the symmetric walk (a quest's
  -- next is not taken when that quest's own step before is another, or a step is found back through a quest whose
  -- next names it); a prerequisite picked for this side or because its `next` names the quest.
  local n, same, why = 0, 0, { lead = 0, crumb = 0, side = 0, pick = 0, data = 0, only = 0, sym = 0, nig = 0, other = 0 }
  local others = {}
  for id, want in pairs(PROTO) do
    local q = DB.quest(id, "H") or DB.quest(id, "A")
    local side = (q and q.side) or "H"
    if q and DB.quest(id, side) then
      n = n + 1
      local L = C.line(id, side)
      local got = {}
      for _, s in ipairs(L and L.steps or {}) do got[#got + 1] = s end
      local match = #got == #want
      for k = 1, #want do
        local s = got[k]
        local okK = false
        if s then for _, x in ipairs(s.any or { s.id }) do if x == want[k] then okK = true end end end
        match = match and okK
      end
      if match then same = same + 1
      else
        local missing = false
        for _, x in ipairs(want) do if not DB.quest(x, side) then missing = true end end
        local otherSide = false
        for _, x in ipairs(want) do local qx = DB.quest(x, side) if qx and qx.side and qx.side ~= side then otherSide = true end end
        -- a breadcrumb in the prototype's chain: at its start a lead-in (Candle shows it apart), else one the
        -- prototype walks on from (Candle's line stops at a breadcrumb: it leads to a line, it is not one)
        local isLead, isCrumb = false, false
        for k, x in ipairs(want) do
          local qx = DB.quest(x, side)
          if qx and qx.breadcrumbFor and tonumber(qx.breadcrumbFor) ~= 0 then
            if k == 1 and has(want, tonumber(qx.breadcrumbFor)) then isLead = true else isCrumb = true end
          end
        end
        -- Candle goes on past the prototype's last quest (it names no next quest) to the one quest it opens
        local only = false
        do
          local lastW = want[#want]
          local qx = DB.quest(lastW, side)
          if qx and not qx.next and C.nextOf(lastW, side, side) then only = true end
        end
        -- the symmetric walk: a `next` the prototype follows that Candle does not (that quest's own step before is
        -- another), or a step before the prototype's first found through a quest whose `next` names it
        local sym = false
        for k = 1, #want - 1 do
          local qa = DB.quest(want[k], side)
          if qa and tonumber(qa.next) == want[k + 1] and C.prevOf(want[k + 1], side, side) ~= want[k] then sym = true end
        end
        do
          local q1 = DB.quest(want[1], side)
          local hasPre = q1 and ((type(q1.preAll) == "table" and #q1.preAll > 0) or (type(q1.preAny) == "table" and #q1.preAny > 0)
            or (type(q1.preAll) == "number" and q1.preAll ~= 0) or (type(q1.preAny) == "number" and q1.preAny ~= 0))
          if not hasPre and C.prevOf(want[1], side, side) then sym = true end
        end
        -- every quest of the prototype's chain hidden as not in the game: no line (Model.notInGameHidden)
        local nig = true
        for _, x in ipairs(want) do if not NS.Model.notInGameHidden(x, nil) then nig = false end end
        if missing then why.data = why.data + 1
        elseif nig and not L then why.nig = why.nig + 1
        elseif only then why.only = why.only + 1
        elseif isLead then why.lead = why.lead + 1
        elseif isCrumb then why.crumb = why.crumb + 1
        elseif sym then why.sym = why.sym + 1
        else
          -- the prototype's first prerequisite differs from Candle's pick (one this side may take, or one whose next
          -- names the quest)
          local pick, forSide = false, false
          for _, x in ipairs(want) do
            local qx = DB.quest(x, side)
            local pre = qx and ((type(qx.preAll) == "table" and qx.preAll[1]) or (type(qx.preAll) == "number" and qx.preAll ~= 0 and qx.preAll)
              or (type(qx.preAny) == "table" and qx.preAny[1]) or (type(qx.preAny) == "number" and qx.preAny ~= 0 and qx.preAny))
            local mine = C.prevOf(x, side, side)
            if pre and mine ~= math.abs(pre) then
              pick = true
              local qp = DB.quest(math.abs(pre), side)
              if qp and qp.side and qp.side ~= side then forSide = true end
            end
          end
          if forSide or (otherSide and not pick) then why.side = why.side + 1
          elseif pick then why.pick = why.pick + 1
          else why.other = why.other + 1 others[#others + 1] = id end
        end
      end
    end
  end
  ok(n >= 3500, "the prototype's whole set compared (" .. n .. ")")
  local diffs = n - same
  say(("chainline_test: prototype %d compared, %d equal; on purpose: not in today's data %d, every quest not in the game %d, "
    .. "on to the one quest opened %d, lead-in %d, walks on from a breadcrumb %d, symmetric walk %d, prerequisite for "
    .. "this side %d, prerequisite picked %d; other %d"):format(n, same, why.data, why.nig, why.only, why.lead, why.crumb,
    why.sym, why.side, why.pick, why.other))
  ok(same >= n * 0.75, "at least 3 in 4 equal the prototype's chain (" .. same .. " of " .. n .. ")")
  table.sort(others)
  eq(why.other, 0, "no difference from the prototype without a reason (" .. table.concat(others, ",", 1, math.min(#others, 12)) .. ")")
  eq(diffs, why.lead + why.crumb + why.side + why.pick + why.only + why.data + why.sym + why.nig + why.other, "every difference counted")
end

-- 5. each rule on a made quest set, several checks each (review of M1-056, Should fix 7: a mutation of a rule was
-- caught by one check only). The data is swapped for these quests while the checks run (NS.DB.quest / questIds),
-- then put back. Rules: the back walk, the forward walk, the lead-in block, the branch link, the loop guard.
do
  local F = {
    -- back walk: along preAll alone; the prerequisite whose next names the quest; through a next when none is listed
    [101] = { name = "Back one" }, [102] = { name = "Back two", preAll = { 101 } }, [103] = { name = "Back three", preAll = { 102 } },
    [111] = { name = "Pick far" }, [112] = { name = "Pick near", next = 113 }, [113] = { name = "Pick end", preAll = { 111, 112 } },
    [121] = { name = "Tome one", next = 122 }, [122] = { name = "Tome two" },
    -- forward walk: along next; on to the one quest opened that needs it alone; not where that quest's step before
    -- is another (symmetric)
    [201] = { name = "Fwd one", next = 202 }, [202] = { name = "Fwd two", next = 203 }, [203] = { name = "Fwd three" },
    [211] = { name = "Open one", opens = { 212 } }, [212] = { name = "Open two", preAll = { 211 } },
    [220] = { name = "Cut zero", next = 221 }, [221] = { name = "Cut one", preAll = { 220 }, next = 223 },
    [222] = { name = "Cut other", next = 223 }, [223] = { name = "Cut end", preAll = { 222 } },
    -- lead-in: 301 leads to 302 (a breadcrumb), never a step; its own page shows 302's line with no step of its own
    [301] = { name = "Lead in", breadcrumbFor = 302 }, [302] = { name = "Lead target", breadcrumbs = { 301 }, next = 303 },
    [303] = { name = "Lead after", preAll = { 302 } },
    -- a lead-in the data also lists as the prerequisite: still no step (311 leads to 312, 312 needs 311)
    [311] = { name = "Listed lead", breadcrumbFor = 312 }, [312] = { name = "Listed target", preAll = { 311 }, breadcrumbs = { 311 }, next = 313 },
    [313] = { name = "Listed after", preAll = { 312 } },
    -- a lead-in with a step before of its own: its line ends at it, the quest it leads to is not its next step
    [320] = { name = "Crumb before", next = 321 }, [321] = { name = "Crumb mid", preAll = { 320 }, breadcrumbFor = 322, next = 322 },
    [322] = { name = "Crumb target", breadcrumbs = { 321 }, next = 323 }, [323] = { name = "Crumb end", preAll = { 322 } },
    -- one key: a first step of three alternatives, the step before 604 being 603 (its next names 604)
    [601] = { name = "Key one", opens = { 604 } }, [602] = { name = "Key two", opens = { 604 } },
    [603] = { name = "Key three", next = 604 },
    [604] = { name = "Key end", preAny = { 601, 602, 603 } },
    -- branch: 401 goes on to 402; it also opens 404 (another chain, linked); 402 also needs 405 (linked)
    [401] = { name = "Branch one", next = 402, opens = { 402, 404 } }, [402] = { name = "Branch two", preAll = { 401, 405 } },
    [404] = { name = "Branch other", preAll = { 401 } }, [405] = { name = "Branch need" },
    -- loops: next round a ring; a breadcrumb ring; a quest that needs itself; a prerequisite ring
    [501] = { name = "Ring one", next = 502 }, [502] = { name = "Ring two", next = 503 }, [503] = { name = "Ring three", next = 501 },
    [511] = { name = "Crumb one", breadcrumbFor = 512 }, [512] = { name = "Crumb two", breadcrumbFor = 511 },
    [521] = { name = "Self", preAll = { 521 }, next = 522 }, [522] = { name = "Self after", preAll = { 521 } },
    [541] = { name = "Pair one", next = 542 }, [542] = { name = "Pair two", next = 541 },
    [531] = { name = "Pre one", preAll = { 533 } }, [532] = { name = "Pre two", preAll = { 531 } }, [533] = { name = "Pre three", preAll = { 532 } },
  }
  local fids = {}
  for id, q in pairs(F) do q.id = id fids[#fids + 1] = id end
  table.sort(fids)
  local realDB = NS.DB
  NS.DB = setmetatable({ quest = function(id) return F[id] end, questIds = function() return fids end,
    find = function() return {} end }, { __index = realDB })
  C.reset()
  -- a walk that never ends is stopped (an instruction budget) and fails its check instead of hanging the test
  local function guarded(fn, ...)
    local args = { ... }
    local co = coroutine.create(function()
      debug.sethook(function() error("runaway walk") end, "", 2000000)    -- LuaJIT: one hook for all threads
      return fn(unpack(args))
    end)
    local okR, r = coroutine.resume(co)
    debug.sethook()
    return okR and r or nil, not okR
  end
  local function steps(id)
    local L = guarded(C.line, id, "A")
    if not L then return "none" end
    local t = {}
    for _, s in ipairs(L.steps) do t[#t + 1] = tostring(s.id) end
    return table.concat(t, ",")
  end
  local function L(id) return (guarded(C.line, id, "A")) end
  local okF = pcall(function()
    -- back walk
    eq(steps(103), "101,102,103", "back: along preAll, 103's page")
    eq(L(103) and L(103).index, 3, "back: 103 is step 3")
    eq(L(102) and L(102).index, 2, "back: 102 is step 2 on its own page")
    eq(C.prevOf(113, "A", "A"), 112, "back: the prerequisite whose next names it (not the first listed)")
    eq(steps(113), "112,113", "back: 113's line through 112")
    eq(L(122) and L(122).index, 2, "back: 122 lists none, 121's next names it: step 2 (Tome of Divinity)")
    eq(steps(122), "121,122", "back: 122's page, the same line as 121's")
    eq(L(122) and L(121) and L(122).key, L(121) and L(121).key, "back: 121's and 122's pages, one key")
    -- forward walk
    eq(steps(201), "201,202,203", "forward: along next, 201's page")
    eq(L(201) and L(201).count, 3, "forward: 3 steps")
    eq(steps(211), "211,212", "forward: on to the one quest opened that needs it")
    eq(steps(221), "220,221", "forward: 221's next (223) has another step before (222): the line ends at 221")
    ok(has(L(221) and L(221).opens or {}, 223), "forward: 223 is linked as another chain from 221")
    eq(steps(223), "222,223", "forward: 223's own line is 222's")
    eq(C.nextOf(221, "A", "A"), nil, "forward: nextOf(221) is not 223")
    -- lead-in block
    eq(steps(302), "302,303", "lead: 301 is no step of 302's line")
    eq(L(302) and table.concat(L(302).leads, ","), "301", "lead: 301 is its lead-in")
    eq(L(301) and L(301).index, nil, "lead: 301's own page has no step")
    eq(steps(301), "302,303", "lead: 301's own page shows the line it leads to")
    eq(L(301) and L(301).lead, 301, "lead: 301's page says it is the lead-in")
    eq(L(303) and L(303).index, 2, "lead: 303 is step 2 (the lead-in not counted)")
    eq(C.prevOf(312, "A", "A"), nil, "lead: 312 lists its lead-in 311 as needed, still no step before")
    eq(steps(312), "312,313", "lead: 311 is no step of 312's line")
    eq(L(313) and L(313).index, 2, "lead: 313 is step 2")
    eq(L(312) and table.concat(L(312).leads, ","), "311", "lead: 311 is the lead-in of 312's line")
    eq(L(311) and L(311).index, nil, "lead: 311's own page has no step")
    eq(steps(321), "320,321", "lead: a lead-in with a step before ends its line (no walk on to 322)")
    eq(steps(322), "322,323", "lead: 322's own line starts at 322")
    eq(L(323) and L(323).index, 2, "lead: 323 is step 2, not 4")
    eq(C.nextOf(321, "A", "A"), nil, "lead: nextOf(321) is not the quest it leads to")
    -- branch link
    eq(steps(401), "401,402", "branch: 401 goes on to 402 (its next)")
    ok(has(L(401) and L(401).opens or {}, 404), "branch: 404 is linked from 401, not a step")
    ok(not has(L(401) and L(401).ids or {}, 404), "branch: 404 is not in 401's line")
    ok(has(L(402) and L(402).needs or {}, 405), "branch: 405 is linked as needed from another chain")
    eq(steps(404), "401,404", "branch: 404's own page, its line from 401")
    eq(L(404) and L(404).key ~= (L(401) and L(401).key), true, "branch: two lines, two keys")
    -- one key
    for _, k in ipairs({ 601, 602, 603, 604 }) do
      eq(L(k) and L(k).key, "l601:604", "key: " .. k .. "'s page keys the line by the first step's lowest id")
    end
    eq(L(604) and L(604).steps[1].id, 603, "key: the set's own quest is 603 (its next names 604)")
    eq(L(602) and L(602).index, 1, "key: 602 is one of step 1")
    -- loop guard
    local ring, stopped = guarded(C.line, 501, "A")
    ok(not stopped and ring and #ring.steps <= 3, "loop: a next ring ends (" .. tostring(ring and #ring.steps) .. " steps)")
    local seenR, dup = {}, false
    for _, s in ipairs(ring and ring.steps or {}) do if seenR[s.id] then dup = true end seenR[s.id] = true end
    ok(not dup, "loop: each quest of the ring once")
    local _, s2 = guarded(C.line, 511, "A")
    ok(not s2, "loop: a breadcrumb ring ends")
    local self, s3 = guarded(C.line, 522, "A")
    ok(not s3 and self and #self.steps == 2, "loop: a quest that needs itself ends (" .. steps(522) .. ")")
    local pre, s4 = guarded(C.line, 532, "A")
    ok(not s4 and pre and #pre.steps <= 3, "loop: a prerequisite ring ends")
    local _, s5 = guarded(C.shown, 503, { side = "A" })
    ok(not s5, "loop: the page of a ring's quest ends")
    for _, k in ipairs({ 541, 542 }) do
      local pr, s6 = guarded(C.line, k, "A")
      ok(not s6 and pr and #pr.steps == 2, "loop: a pair whose nexts name each other ends at two steps (" .. k .. ")")
    end
    local r2 = guarded(C.line, 502, "A")
    ok(r2 and #r2.steps <= 3 and r2.index ~= nil, "loop: a ring's middle quest has a step on its own page")
  end)
  NS.DB = realDB
  C.reset()
  ok(okF, "the made quest set's checks ran")
end

-- 4. no chain title names a place not known to be in Forever ----------------------------------------------------------
-- (review of M1-056, Must fix 2). The rule: a line every quest of which is hidden as not in the game
-- (Model.notInGameHidden) is not shown; a hand-given name naming a dungeon or raid not known in Forever
-- (Chains.placeClosed: the Compendium part's list when installed, else the quest data's own marks) gives way to the
-- name of the line's first quest in the game, and when that names such a place too, to "Chain of N quests".
-- 9122: "Naxxramas attunement" -> its first quest in the game is The Dread Citadel - Naxxramas -> "Chain of 4 quests",
-- with and without the part.
do
  local H = envFor("H")
  -- without the part: the data's own marks know the six closed raids, and nothing else
  local closed = {}
  for _, k in ipairs(DB.zones()) do
    local z = DB.zone(k)
    if z and (z.kind == "dungeon" or z.kind == "raid") and C.placeClosed(k, z) then closed[#closed + 1] = z.name end
  end
  table.sort(closed)
  -- (second review: 5 quests or more to judge, so Blackwing Lair 2/2 and Ruins of Ahn'Qiraj 1/1 are too few)
  eq(table.concat(closed, ", "), "Ahn'Qiraj, Molten Core, Naxxramas, Zul'Gurub",
    "without the part: the closed places the quest data marks (5 quests or more)")
  -- the 90% rule is an assumption made safe (second review, Should fix 5): one marked quest never closes a place, and
  -- a place the owner ruled open is never closed, whatever the data or the part say
  do
    local share, min = C.CLOSED_SHARE, C.CLOSED_MIN
    C.CLOSED_SHARE, C.CLOSED_MIN = 0, 1                 -- every dungeon or raid with a quest would close
    C.reset()
    local opened, nClosed = {}, 0
    for _, k in ipairs(DB.zones()) do
      local z = DB.zone(k)
      if z and (z.kind == "dungeon" or z.kind == "raid") then
        if C.placeClosed(k, z) then nClosed = nClosed + 1 elseif C.OPEN_PLACES[z.name] then opened[#opened + 1] = z.name end
      end
    end
    table.sort(opened)
    ok(nClosed > 6, "with no share and no minimum, places close (" .. nClosed .. ")")
    ok(#opened >= 1 and table.concat(opened, ","):find("Onyxia's Lair", 1, true),
      "the owner's open raids are never closed (" .. table.concat(opened, ", ") .. ")")
    C.CLOSED_SHARE, C.CLOSED_MIN = share, 1
    C.reset()
    local few = {}
    for _, k in ipairs(DB.zones()) do
      local z = DB.zone(k)
      if z and (z.kind == "dungeon" or z.kind == "raid") and C.placeClosed(k, z) then few[#few + 1] = z.name end
    end
    table.sort(few)
    ok(table.concat(few, ", "):find("Blackwing Lair", 1, true), "with a minimum of 1, Blackwing Lair 2/2 would close: the minimum decides (" .. table.concat(few, ", ") .. ")")
    C.CLOSED_SHARE, C.CLOSED_MIN = share, min
    C.reset()
  end
  -- every chain name, not only the pages' (second review, Should fix 2): the group (Chain filter, chains list,
  -- /candle copy) and the named list go through the one title rule (Chains.title)
  do
    local g = C.of(9122, "H")
    ok(g and not C.hiddenPlaceIn(g.name) and g.renamed == "Naxxramas", "9122's group is titled without Naxxramas (" .. tostring(g and g.name) .. ")")
    local words = NS.Query.filter("chain").describe(NS.Query.filter("chain").norm({ g and g.key or "c0" }), H)
    ok(not words:find("Naxxramas", 1, true) and words:find("^Chain group: "), "the Chain filter's words (" .. words .. ")")
    eq(C.find("naxxramas attunement", "H"), nil, "a name naming a closed place does not find the chain")
    local lines, title = NS.Chat.copyLines("naxxramas", H)
    ok(lines and not tostring(title):find("Naxxramas attunement", 1, true) and not tostring(lines[1]):find("Naxxramas attunement", 1, true),
      "/candle copy naxxramas: no closed-place title (" .. tostring(title) .. " / " .. tostring(lines and lines[1]) .. ")")
    local badN = 0
    for _, side in ipairs({ "A", "H" }) do
      for _, e in ipairs(C.named(side)) do if C.hiddenPlaceIn(e.name) then badN = badN + 1 end end
      for _, e in ipairs(C.list(nil, envFor(side), { sync = true })) do if C.hiddenPlaceIn(e.name) then badN = badN + 1 end end
    end
    eq(badN, 0, "no named chain or chains-list entry names a closed place, both sides")
  end
  local before = page(9122, H)
  if ok(before, "9122 has a chain without the part") then
    eq(before.head.text, "Chain of 4 quests", "without the part: 9122's title names no closed raid")
    eq(before.head.renamed, "Naxxramas", "without the part: the closed place is said")
  end
  local wq0 = WQ.chain(9122, H)
  eq(wq0 and wq0.name, "Chain of 4 quests", "without the part: the Compendium page's title")
  eq(C.pos(9122, H) and C.pos(9122, H).name, "Chain of 4 quests", "without the part: the badge's and table's name")
  -- a line all of whose quests are hidden as not in the game is not shown; with the setting on it is
  local all = DB.questIds()
  table.sort(all)
  local gone, shownBad = 0, 0
  local showAll = envFor("H")
  showAll.showNotInGame = true
  for _, id in ipairs(all) do
    local q = DB.quest(id, "H")
    if q and NS.Model.notInGame(id) and (not q.side or q.side == "H") then
      local L = C.line(id, H)
      if L then
        local any = false
        for _, x in ipairs(L.ids) do if not NS.Model.notInGameHidden(x, H) then any = true end end
        if not any then shownBad = shownBad + 1 end
      elseif C.line(id, showAll) and #C.line(id, showAll).steps >= 2 then
        gone = gone + 1
      end
    end
  end
  eq(shownBad, 0, "no line is shown whose every quest is not in the game")
  ok(gone > 20, "lines of quests none of which is in the game are not shown (" .. gone .. "), with the setting on they are")
  -- every hand-given title on both sides, without the part: none names a closed place
  for _, side in ipairs({ "A", "H" }) do
    for _, e in ipairs(C.named(side)) do
      for _, a in ipairs(e.anchors) do
        local L = C.line(a, envFor(side))
        if L and L.named then eq(C.hiddenPlaceIn(L.name), nil, "without the part: chain title " .. L.name .. " (" .. side .. ")") end
      end
    end
  end
  local okP = pcall(function()
    for _, name in ipairs(kdb.tocFiles(kdb.dir .. "/KoboldDB_Compendium/KoboldDB_Compendium.toc")) do
      local chunk = assert(loadfile(kdb.dir .. "/KoboldDB_Compendium/" .. name))
      assert(pcall(chunk, "KoboldDB_Compendium", {}))
    end
  end)
  if ok(okP, "the Compendium part loads") then
    NS.WikiData.reset()
    C.reset()
    local p = page(9122, H)
    if ok(p, "9122 has a chain") then
      ok(not p.head.text:find("Naxxramas", 1, true), "9122: no title naming Naxxramas (" .. p.head.text .. ")")
      eq(p.head.text, "Chain of 4 quests", "9122: its first quest in the game names Naxxramas too: Chain of 4 quests")
      eq(p.head.renamed, "Naxxramas", "9122: the hidden place is said")
    end
    local c = WQ.chain(9122, H)
    eq(c and c.name, "Chain of 4 quests", "9122: the Compendium page's title too")
    -- every named chain, with the part: no title names a hidden dungeon or raid (taken from a quest or not)
    local renamed = {}
    for _, side in ipairs({ "A", "H" }) do
      for _, e in ipairs(C.named(side)) do
        for _, a in ipairs(e.anchors) do
          local L = C.line(a, envFor(side))
          if L and L.named then eq(C.hiddenPlaceIn(L.name), nil, "chain title " .. L.name .. " (" .. side .. ")") end
          if L and L.renamed then renamed[side .. L.key] = L.name end
        end
      end
    end
    local nR = 0
    for _ in pairs(renamed) do nR = nR + 1 end
    eq(nR, 2, "the renamed lines: Naxxramas's one line (its three ways in are one step), each side")
  end
end

finish()
