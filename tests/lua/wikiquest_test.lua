-- tests/lua/wikiquest_test.lua: the Compendium's quest page and Quests section (WikiQuest.lua, ticket M1-044,
-- notes/wiki-quest.md) through the stand-in client, the whole addon in .toc order with Kobold DB's parts loaded.
--   luajit tests/lua/wikiquest_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. The file is logic: no game call; it names no quest action (Game.track / share / abandon).
--   2. 12 quests (tests/lua/wikiquest_expect.lua, made by tools/wikiquest_expect.py from the HTML prototype's data)
--      built at once: title, sub line, lead, the blocks in the prototype's order, the givers and turn-ins, the rewards
--      and choices as item links, money, XP, reputation, the objectives, a class, the chain, the info box. Run twice:
--      WITHOUT the Compendium part (a player who has not installed it), then WITH it (how many of each objective).
--   3. A quest not in the data; a quest left out of Forever (hidden): its title and "Not known to be in WoW Forever".
--   4. The page in the window, data in slices: "Other quests from <giver>" gathers (WikiData, no part), the page's
--      scroll is kept over the refreshes, leaving cancels the work, nothing late reaches the next page.
--   5. The table (the section's page "quests"): fills in slices (Query's job), a zone (Western Plaguelands: the
--      prototype's 66 quests), the pickers restart it and keep the list's sort, leaving cancels the job, the side counts.
--   6. The progress board (by zone, endgame chains); the Browse tree's lines; search results open a quest page.
--   7. Memory and time of the table (reported).
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local EXPECT = dofile(here .. "wikiquest_expect.lua")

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
  say(("wikiquest_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only, no action ------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/WikiQuest.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TooltipInfo",
    "C_Item", "C_Spell", "C_QuestLog", "GetItemInfo", "GetSpellInfo", "UnitFactionGroup", "debugprofilestop",
    "SetScript", "AbandonQuest", "QuestLogPushQuest", "AddQuestWatch", "SetAbandonQuest" }) do
    ok(not code:find(g, 1, true), "WikiQuest.lua makes no game call (" .. g .. ")")
  end
  for _, g in ipairs({ "%.track", "%.share", "%.abandon", "Game%." }) do
    ok(not code:find(g), "WikiQuest.lua names no quest action (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "no goto, no bit")
end

-- the addon with every Kobold DB part but the Compendium's (a part mid-rebuild: wait and retry)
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
  say("wikiquest_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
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
local Wiki, WP, Comp, WD, WQ = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiData, NS.WikiQuest
if not ok(type(WQ) == "table" and type(Wiki) == "table", "WikiQuest exists") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end
ok(Wiki.registered("quest") and Wiki.registered("quests") and Wiki.registered("questProgress"), "the three page kinds are registered")
eq(Wiki.registered("quest").section, "quests", "a quest page is in Quests")
eq(Wiki.registered("questProgress").section, "quests", "the progress board is in Quests")

-- helpers ------------------------------------------------------------------------------------------------------------
local function titles(m)
  local out, by = {}, {}
  for _, s in ipairs(m.sections or {}) do
    if s.title then out[#out + 1] = s.title by[s.title] = s end
  end
  return out, by
end
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function factRows(m, label)
  local out = {}
  for _, line in ipairs(m.facts or {}) do
    for _, f in ipairs(line) do
      if (f.label or f[1]) == label then out[#out + 1] = f end
    end
  end
  return out
end
local function boxRow(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then
      for _, r in ipairs(g.rows) do if (r.label or r[1]) == label then return r end end
    end
  end
  return nil
end
local function val(r) return r and (r.value or r[2]) end
-- the prototype's blocks, in order (quests.js page())
local ORDER = { "Objectives", "Where it is taken, done and handed in", "Chain", "Quest text", "Other quests" }
local function orderOk(m)
  local at = 1
  for _, t in ipairs((titles(m))) do
    local found = false
    while at <= #ORDER do
      if t:sub(1, #ORDER[at]) == ORDER[at] then found = true break end
      at = at + 1
    end
    if not found then return false, t end
  end
  return true
end
local SIDE = { H = "Horde", A = "Alliance" }
local function envFor(side)
  local e = {}
  for k, v in pairs(NS.Box.env()) do e[k] = v end
  e.side = side
  return e
end

-- 2. the 12 quests, without the part, then with it -----------------------------------------------------------------
local function quests(withPart)
  local tagP = withPart and " [part]" or " [no part]"
  for _, e in ipairs(EXPECT.quests) do
    local tag = "quest " .. e.id .. " (" .. e.why .. ")" .. tagP
    local side = e.side or "A"
    local f = WQ.facts(e.id, envFor(side), { now = true })
    local m = Wiki.normalise(WQ.model(f))
    ok(f.q ~= nil, tag .. ": in the data")
    ok(m.title and m.title:find(e.name, 1, true) == 1, tag .. ": title " .. tostring(m.title))
    eq(m.tag, "Quest", tag .. ": the kind tag")
    ok(m.sub and m.sub:find("Level " .. tostring(e.level), 1, true), tag .. ": the sub line has its level: " .. tostring(m.sub))
    ok(m.sub and m.sub:find("needs level " .. tostring(e.minLevel), 1, true), tag .. ": the sub line has the level needed")
    ok(m.sub and m.sub:find(SIDE[e.side] or "Both", 1, true), tag .. ": the sub line has the side")
    local good, bad = orderOk(m)
    ok(good, tag .. ": blocks in the prototype's order (" .. tostring(bad) .. ")")
    local _, by = titles(m)
    ok(by["Where it is taken, done and handed in"] ~= nil, tag .. ": Where it is taken, done and handed in is always there")
    -- the lead says the side and the giver
    ok(m.lead and m.lead:find(e.side and (SIDE[e.side] .. " quest") or "quest for both sides", 1, true), tag .. ": the lead's side")
    if e.notInGame then ok(m.lead:find("Marked not in the game yet", 1, true), tag .. ": the lead says not in the game yet") end
    -- givers and turn-ins: the Where block's rows, linked to their creature pages
    local W = by["Where it is taken, done and handed in"]
    local takes, hands = {}, {}
    for _, r in ipairs(W and W.rows or {}) do
      if r.step == "Take it" and r.link and r.link.kind == "creature" then takes[r.link.id] = true end
      if r.step == "Hand in" and r.link and r.link.kind == "creature" then hands[r.link.id] = true end
    end
    for _, g in ipairs(e.givers) do ok(takes[g], tag .. ": giver " .. g .. " linked") end
    for _, g in ipairs(e.enders) do ok(hands[g], tag .. ": turn-in " .. g .. " linked") end
    for _, g in ipairs(e.giverItems) do
      local found = false
      for _, r in ipairs(W and W.rows or {}) do if r.step == "Take it" and r.link and r.link.kind == "item" and r.link.id == g then found = true end end
      ok(found, tag .. ": the item that starts it is linked (" .. g .. ")")
    end
    -- the rewards: item links (with quality where the Items part knows it), choices, money, XP, reputation
    local function linkedItems(label)
      local s = {}
      for _, r in ipairs(factRows(m, label)) do if r.link and r.link.kind == "item" then s[r.link.id] = r end end
      return s
    end
    local items, choices = linkedItems("Items"), linkedItems("Choice of")
    for _, i in ipairs(e.items) do ok(items[i], tag .. ": reward item " .. i .. " linked") end
    for _, i in ipairs(e.choices) do
      ok(choices[i], tag .. ": choice " .. i .. " linked")
      ok(choices[i] and choices[i].icon and choices[i].icon.item == i, tag .. ": choice " .. i .. " has its icon")
    end
    local money = factRows(m, "Money")[1]
    if e.money and e.money > 0 then ok(val(money) and val(money):find(NS.Wiki.money(e.money), 1, true), tag .. ": money " .. tostring(val(money)))
    else ok(val(money) == "none" or val(money) == nil, tag .. ": no money") end
    local xp = factRows(m, "Experience")[1]
    if e.xp and e.xp > 0 then ok(val(xp) and val(xp):find(NS.Wiki.num(e.xp), 1, true), tag .. ": XP " .. tostring(val(xp)) .. " want " .. e.xp) end
    local reps = {}
    for _, r in ipairs(factRows(m, "Reputation")) do if r.link then reps[r.link.id] = true end end
    for _, fid in ipairs(e.rep) do ok(reps[fid], tag .. ": reputation with faction " .. fid .. " linked") end
    -- the objectives: as many rows as the prototype's (the data is the same snapshot family)
    local objList
    for _, s in ipairs(m.sections) do
      if s.kind == "list" and s.columns and s.columns[2] and s.columns[2].key == "what" then objList = s end
    end
    ok(objList ~= nil, tag .. ": the objective table is there")
    eq(objList and #objList.rows, #e.objectives, tag .. ": objectives")
    -- the info box: level, side, type, quest id, the character's state; a class quest names its class
    eq(val(boxRow(m, "Quest", "Level")), tostring(e.level), tag .. ": box level")
    eq(val(boxRow(m, "Quest", "Side")), SIDE[e.side] or "Both", tag .. ": box side")
    eq(val(boxRow(m, "Quest", "Quest id")), tostring(e.id), tag .. ": box quest id")
    ok(val(boxRow(m, "Quest", "You")) ~= nil, tag .. ": the character's state is said")
    if #e.classes > 0 then ok(boxRow(m, "Quest", "Class") ~= nil, tag .. ": a class quest names its class") end
    if e.tag then eq(val(boxRow(m, "Quest", "Type")), NS.WikiQuest.tagWord(e.tag), tag .. ": its type") end
    if e.minRep then
      local r = boxRow(m, "Quest", "Reputation")
      ok(r and r.link and r.link.kind == "faction" and r.link.id == e.minRep[1], tag .. ": the reputation it needs, linked")
    end
    if e.sourceItem then
      local found = false
      for _, s in ipairs(m.sections) do
        for _, r in ipairs(s.kind == "list" and s.rows or {}) do if r.item == e.sourceItem then found = true end end
      end
      ok(found, tag .. ": the quest item handed over is listed")
    end
    -- a list's every row of a quest link is a quest of the data, not hidden
    for _, s in ipairs(m.sections) do
      if s.kind == "list" and type(s.link) == "function" then
        for _, r in ipairs(s.rows) do
          local l = s.link(r, "name")
          if l and l.kind == "quest" then ok(NS.DB.quest(l.id, side) ~= nil and not Wiki.hidden("quest", l.id), tag .. ": quest link " .. tostring(l.id)) end
        end
      end
    end
  end
  -- edge: the item objective's count, the game's own record (the part only)
  local f33 = WQ.facts(33, envFor("A"), { now = true })
  local o = f33.objectives[1]
  if withPart then
    eq(o and o.count, 8, "quest 33: 8 Tough Wolf Meat from the game's own record (the part)")
    eq(o and o.mark, "G", "quest 33: the count is marked G (the quest cache)")
    local m = WQ.model(f33)
    local hasNote = false
    for _, s in ipairs(m.sections) do if s.note and s.note:find("How many: the game's own quest record", 1, true) then hasNote = true end end
    ok(hasNote, "quest 33: the note says where the count is from")
  else
    eq(o and o.count, nil, "quest 33 without the part: no count (nothing invented)")
  end
  -- quest 33's chain is the one Candle's own quest page shows (Box.chainBlocks), whatever it is
  do
    local e33 = envFor("A")
    local bb = NS.Box.chainBlocks(33, e33, true, {})
    local head = bb[1]
    local m33 = WQ.model(f33)
    local _, by33 = titles(m33)
    local any = false
    for t in pairs(by33) do if t:find("^Chain") then any = true end end
    if head and head.kind == "chain" then
      ok(any, "quest 33: a chain block, as Candle's own page")
      if head.at then ok((m33.sub or ""):find("step " .. head.at .. " of " .. head.n, 1, true), "quest 33: its step in the sub line") end
    else
      ok(not any, "quest 33: no chain block, as Candle's own page")
    end
  end
  -- the chain: Scarlet Diversions is a step of Candle's own chain, its row not a link, the others are
  local f = WQ.facts(5096, envFor("H"), { now = true })
  local m = WQ.model(f)
  local _, by = titles(m)
  local ch
  for t, s in pairs(by) do if t:find("^Chain") then ch = s end end
  ok(ch and #ch.rows >= 2, "5096: the chain block lists its steps")
  local here, linked = false, 0
  for _, r in ipairs(ch and ch.rows or {}) do
    if r.here then here = true ok(ch.link(r) == nil, "5096: the page's own step is not a link") elseif ch.link(r) then linked = linked + 1 end
  end
  ok(here and linked > 0, "5096: its own step marked, the others linked")
  ok(boxRow(m, "Chain", "Step") and boxRow(m, "Chain", "Next"), "5096: the info box's Chain group (Step, Next)")
  ok(m.infobox.picture and m.infobox.picture.zone and m.infobox.picture.x, "5096: the info box's picture is the giver's place")
  ok(by["Quest text"] ~= nil, "5096: its own text (the Text part)")
end

quests(false)
-- now with the Compendium part
local compLoaded, compWhy = true, nil
do
  local cf = kdb.tocFiles(kdb.dir .. "/KoboldDB_Compendium/KoboldDB_Compendium.toc")
  if not cf then compLoaded, compWhy = false, "no KoboldDB_Compendium.toc" end
  for _, name in ipairs(cf or {}) do
    local chunk, e = loadfile(kdb.dir .. "/KoboldDB_Compendium/" .. name)
    if not chunk then compLoaded, compWhy = false, e break end
    local okRun, e2 = pcall(chunk, "KoboldDB_Compendium", {})
    if not okRun then compLoaded, compWhy = false, e2 break end
  end
end
if ok(compLoaded and KoboldDB.part("Compendium"), "the Compendium part loads: " .. tostring(compWhy)) then
  WD.reset()
  quests(true)
  -- with the part, the giver's other quests are the ready-made list: no waiting
  local f = WQ.facts(5096, envFor("H"))
  ok(f.others ~= nil and f.otherWork == nil, "with the part: Other quests from the giver at once")
  -- the game beats the mark (second review): the part leaves out the marked quests, but one in the log is shown
  local qid = 3506
  local q = NS.DB.quest(qid, "H")
  ok(NS.Model.notInGame(qid) and Wiki.hidden("quest", qid), "3506 is marked and left out by the part")
  eq(WQ.build(qid).lead, Wiki.HIDDEN, "a marked quest not held: Not known to be in WoW Forever")
  table.insert(client.state.log, { id = qid, title = q.name, level = q.level })
  client.fire("QUEST_LOG_UPDATE")
  local m = WQ.build(qid)
  ok(m.lead ~= Wiki.HIDDEN and m.title and m.title:find(q.name, 1, true), "a marked quest in the log opens as its page (" .. tostring(m.lead) .. ")")
  ok(not m.lead:find("Marked not in the game yet", 1, true), "and is not labelled (the game vouches for it)")
  eq(WQ.questHidden(qid), false, "WQ.questHidden: held, shown")
  for i = #client.state.log, 1, -1 do if client.state.log[i].id == qid then table.remove(client.state.log, i) end end
  client.fire("QUEST_LOG_UPDATE")
  eq(WQ.questHidden(qid), true, "WQ.questHidden: let go, left out again")
end

-- 3. not in the data; hidden -----------------------------------------------------------------------------------------
do
  local m = WQ.build(999999)
  eq(m.title, "Not in the database", "a quest id not in the data")
  -- a quest the Compendium part leaves out (closed content)
  local hid
  for _, id in ipairs(NS.DB.questIds()) do if Wiki.hidden("quest", id) then hid = id break end end
  if ok(hid ~= nil, "the part leaves some quest out") then
    local mh = Wiki.normalise(WQ.build(hid))
    eq(mh.lead, Wiki.HIDDEN, "a left-out quest's page says it is not known to be in Forever (" .. hid .. ")")
    eq(#mh.sections, 0, "and shows nothing else")
  end
end

-- the game beats the mark: a marked quest in the character's log is not labelled (Model.notInGameNote; review)
do
  local e = envFor("H")
  e.log = { [3506] = "active" }
  local m = WQ.model(WQ.facts(3506, e, { now = true }))
  ok(NS.Model.notInGame(3506) == nil or not m.lead:find("not in the game yet", 1, true), "3506 in the log: no 'not in the game yet' in the lead")
  ok(boxRow(m, "Quest", "In the game") == nil, "3506 in the log: no 'In the game: not yet' row")
end

-- 3a. a reputation reward with a faction the part leaves out (Zandalar Tribe, Brood of Nozdormu ...) is named nowhere:
-- not on the quest page, not in the table's Reputation column (fix round of the wiring review: a mutation dropping the
-- hidden check from WQ.visibleReps passed this file). The quests are found in the data by the rule, not pinned. The
-- shipped data rewards no left-out faction today (the part leaves them out at the source), so a stand-in also hides
-- Orgrimmar (76) and the check runs on real rows.
do
  local realHidden = Wiki.hidden
  Wiki.hidden = function(kind, id) if kind == "faction" and tonumber(id) == 76 then return true end return realHidden(kind, id) end
  local repCol
  for _, c in ipairs(WQ.TABLE_COLUMNS) do if c.key == "rep" then repCol = c end end
  local found, pageBad, colBad, colKept = 0, {}, {}, 0
  for _, id in ipairs(NS.DB.questIds()) do
    local q = NS.DB.quest(id)
    local rr = type(q) == "table" and type(q.repReward) == "table" and q.repReward or {}
    local hid, shown = false, 0
    for _, x in ipairs(rr) do
      if type(x) == "table" and x[1] then
        if Wiki.hidden("faction", x[1]) then hid = true else shown = shown + 1 end
      end
    end
    if hid and not Wiki.hidden("quest", id) and found < 40 then
      found = found + 1
      local m = Wiki.normalise(WQ.model(WQ.facts(id, envFor("A"), { now = true })))
      for _, r in ipairs(factRows(m, "Reputation")) do
        if r.link and Wiki.hidden("faction", r.link.id) then pageBad[#pageBad + 1] = id .. ":" .. r.link.id end
      end
      -- the table's row, as Query's augment makes it
      local rep = {}
      for _, x in ipairs(rr) do
        if type(x) == "table" and x[1] then rep[#rep + 1] = { faction = x[1], amount = x[2] or 0, name = "f" .. x[1] } end
      end
      table.sort(rep, function(a, b) if a.amount ~= b.amount then return a.amount > b.amount end return a.faction < b.faction end)
      local row = { rep = rep, q = q }
      for _, x in ipairs(WQ.visibleReps(rep)) do
        if Wiki.hidden("faction", x.faction) then colBad[#colBad + 1] = id .. ":" .. x.faction end
      end
      local t = repCol and repCol.text(row) or ""
      for _, x in ipairs(rep) do
        if Wiki.hidden("faction", x.faction) and tostring(t):find("f" .. x.faction .. " ", 1, true) then colBad[#colBad + 1] = id .. ":" .. x.faction end
      end
      if shown > 0 and #WQ.visibleReps(rep) == shown then colKept = colKept + 1 end
    end
  end
  Wiki.hidden = realHidden
  ok(found > 0, "some quests reward a faction left out (" .. found .. " looked at)")
  eq(#pageBad, 0, "the quest page names no left-out faction in its rewards (" .. table.concat(pageBad, ", ") .. ")")
  eq(#colBad, 0, "the table's Reputation column names no left-out faction (" .. table.concat(colBad, ", ") .. ")")
  ok(colKept > 0, "... and keeps the shown factions of those rows (" .. colKept .. ")")
  -- the column keeps the shown ones (a check that drops everything would pass the two above)
  local v = WQ.visibleReps({ { faction = 76, amount = 250, name = "Orgrimmar" }, { faction = 530, amount = 75, name = "Darkspear Trolls" } })
  eq(#v, 2, "nothing hidden: visibleReps keeps both")
end

-- 3b. the chain equals Candle's own quest page's (Box.chainBlocks) on 500 quests (review: 46% lost it) -----------------
do
  local ids = NS.DB.questIds()
  local step = math.max(1, math.floor(#ids / 500))
  local tried, withChain, diff, firstBad = 0, 0, 0, nil
  for i = 1, #ids, step do
    if tried >= 500 then break end
    local id = ids[i]
    for _, side in ipairs({ "H", "A" }) do
      local e = envFor(side)
      if NS.DB.quest(id, side) and not Wiki.hidden("quest", id) then
        tried = tried + 1
        local bb = NS.Box.chainBlocks(id, e, true, {})
        local head = bb[1]
        local c = WQ.chain(id, e)
        local want = (head and head.kind == "chain") and head or nil
        if want then withChain = withChain + 1 end
        local same = (want == nil and c == nil) or (want and c and c.n == want.n and c.at == want.at)
        -- each step's quests: Box's step quest, or its alternatives (qitems under the group)
        if same and want then
          local k = 0
          for j = 2, #bb do
            local b = bb[j]
            if b.kind == "step" then k = k + 1 same = same and c.steps[k] and c.steps[k].ids[1] == b.quest end
            if b.kind == "group" and not b.role then k = k + 1 same = same and c.steps[k] and #c.steps[k].ids == b.n end
          end
        end
        -- and the page shows a Chain block exactly when Candle's page does
        if same then
          local m = WQ.model(WQ.facts(id, e, { now = true }))
          local any = false
          for _, s in ipairs(m.sections or {}) do if s.title and s.title:find("^Chain") then any = true end end
          if want and not any then same = false end
        end
        if not same then diff = diff + 1 firstBad = firstBad or (id .. side) end
        break
      end
    end
  end
  ok(tried >= 450, "the chain check tried about 500 quests (" .. tried .. ")")
  ok(withChain >= 150, "many of them have a chain on Candle's page (" .. withChain .. ")")
  eq(diff, 0, "the Compendium page's chain equals Candle's own on every one (first: " .. tostring(firstBad) .. ")")
  local c2 = WQ.chain(2, envFor("H"))
  eq(c2 and c2.n, 2, "quest 2 (Sharptalon's Claw) has its line's 2 steps (M1-056; the prototype's 6383, 2)")
  local b7 = NS.Box.chainBlocks(7, envFor("A"), true, {})[1]
  local c7 = WQ.chain(7, envFor("A"))
  eq(c7 and c7.n, b7 and b7.n, "quest 7 (Kobold Camp Cleanup) has Candle's chain")
end

-- 3c. a quest whose zone is a closed place (8181 Confront Yeh'kinya: Zul'Gurub) is filed where it is taken ------------
do
  local e = envFor("H")
  local f = WQ.facts(8181, e, { now = true })
  if ok(f.q ~= nil and not Wiki.hidden("quest", 8181), "8181 is in the data and shown") then
    ok(NS.Model.placeHidden(f.q.home) == true, "its own zone (" .. tostring(f.q.home) .. ") is a hidden place (the part)")
    eq(f.zone and f.zone.name, "Tanaris", "8181 is filed under the zone where it is taken")
    local m = WQ.model(f)
    ok(not (m.sub or ""):find("Zul'Gurub", 1, true) and not (m.lead or ""):find("Zul'Gurub", 1, true),
      "8181: neither the sub line nor the lead names Zul'Gurub")
    local hiddenLink = false
    for _, s in ipairs(m.sections) do
      for _, r in ipairs(s.kind == "list" and s.rows or {}) do
        if r.map and NS.Model.placeHidden("m" .. tostring(r.map)) then hiddenLink = true end
        if r.zone == "Zul'Gurub" then hiddenLink = true end
      end
    end
    ok(not hiddenLink, "8181: no row names or opens Zul'Gurub")
    local saved = NS.Box.env
    NS.Box.env = function() return e end
    local cr = WQ.crumbs(8181)
    NS.Box.env = saved
    ok(cr[1] and cr[1].variant == "m1446", "8181's crumb opens the Tanaris table (" .. tostring(cr[1] and cr[1].variant) .. ")")
    local rf = WQ.refiled("H")
    local inT = false
    for _, x in ipairs(rf.m1446 or {}) do if x == 8181 then inT = true end end
    ok(inT, "8181 is counted with Tanaris on the board and listed in its table")
  end
end

-- 3d. a link column is coloured as a link only on a row whose cell opens something --------------------------------------
do
  local plain = NS.Skin.C.ink
  ok(WQ.OBJ_COLUMNS[2].colour({ whatText = "Explore" }) == plain, "an objective with no link is plain text")
  ok(WQ.OBJ_COLUMNS[2].colour({ link = { kind = "creature", id = 1 } }) == nil, "an objective with a link keeps the link colour")
  local who, zone = WQ.WHERE_COLUMNS[2], WQ.WHERE_COLUMNS[3]
  ok(who.colour({}) == plain and zone.colour({}) == plain, "an object giver / a place-less row: plain text")
  ok(zone.colour({ map = 1446 }) == nil, "a row with a place: link colour")
  ok(WQ.CHAIN_COLUMNS[2].colour({ here = true }) == plain and WQ.CHAIN_COLUMNS[2].colour({}) == nil, "the chain's own step is plain")
  ok(WQ.CHAIN_COLUMNS[4].colour({}) == plain, "a chain step with no giver to open: plain")
  local giverCol, rewardCol
  for _, c in ipairs(WQ.TABLE_COLUMNS) do if c.key == "giver" then giverCol = c elseif c.key == "reward" then rewardCol = c end end
  ok(giverCol.colour({ giverKeys = { "o:123" } }) == plain, "the table: an object giver is plain")
  ok(rewardCol.colour({ items = {}, choices = {} }) == plain, "the table: no reward item is plain")
end

-- 4. the page in the window, data in slices (without the part's ready-made list) ---------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local n = 0
  for i = 1, max or 6000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
do
  local realPart = KoboldDB.part
  -- the part's lists refused (as when its build differs): WikiData's creature facts are gathered in slices
  local C = realPart("Compendium")
  local realCurrent = C.listsCurrent
  C.listsCurrent = function() return false, "Quests" end
  WD.reset()
  Wiki.reset()
  NS.env().side = NS.env().side
  ok(Comp.open("quest", 5096), "a quest page opens in the window")
  local title = Comp.view.page.title
  ok(title and title:find("Scarlet Diversions", 1, true), "it opens at once with its name: " .. tostring(title))
  ok((Comp.view.page.loading or 0) > 0, "Other quests from the giver gathers: a quiet loading line")
  ok(Wiki.work() ~= nil, "the page has work waiting")
  local p = page()
  p:ScrollTo(80)
  local before = p.scroll
  local n = pumpAll()
  ok(n >= 2, "it fills in over several pumps (" .. n .. ")")
  eq(Wiki.work(), nil, "no work left")
  eq(Comp.view.page.loading, 0, "no loading line once done")
  eq(p.scroll, before, "the page's scroll is kept over the refreshes")
  local other = false
  for _, r in ipairs(p.view.sections) do if r.title and r.title:find("^Other quests from") then other = true end end
  ok(other, "Other quests from High Executor Derrington is drawn")
  -- leaving cancels; nothing late reaches the next page
  WD.reset()
  Wiki.reset()
  Comp.open("quest", 5096)
  local work = Wiki.work()
  local fA = work and work.facts
  WP.pump(page(), 0.01)
  local progA = fA and fA.progress
  Comp.open("item", 7909)
  ok(fA and fA.cancelled, "leaving the quest page cancels its work")
  pumpAll()
  eq(fA and fA.progress, progA, "the cancelled work was never filled further")
  eq(Wiki.current().kind, "item", "the next page stays the current one")
  Wiki.back()
  eq(Wiki.current().kind, "quest", "back to the quest")
  ok(Wiki.work() ~= nil, "coming back gathers anew")
  pumpAll()
  C.listsCurrent = realCurrent
end

-- 5. the table ----------------------------------------------------------------------------------------------------------
do
  WQ.resetTable()
  Wiki.reset()
  collectgarbage("collect")
  local m0 = collectgarbage("count")
  local t0 = os.clock()
  Comp.open("quests", nil, "m1422")
  eq(Comp.view.page.title, "Quests", "the table opens at once, titled Quests as the prototype")
  do
    local bc = Wiki.breadcrumb()
    ok(#bc == 1 and bc[1].text == "Quests" and bc[1].current, "the zone table's trail: Quests (the zone is in the sub line)")
  end
  ok((Comp.view.page.loading or 0) > 0, "its rows are gathered: a loading line")
  local n = pumpAll()
  local ms = (os.clock() - t0) * 1000
  ok(n >= 3, "the table fills in slices (" .. n .. " pumps)")
  local T = WQ.tableState
  ok(T.ready and T.counts and T.counts.H > 3000 and T.counts.A > 3000, "the side counts (" .. tostring(T.counts and T.counts.H) .. ", " .. tostring(T.counts and T.counts.A) .. ")")
  local within = math.abs(#T.rows - 66) <= 13
  ok(within, "Western Plaguelands lists about the prototype's 66 quests for the Horde (" .. #T.rows .. ")")
  ok(Comp.view.page.sub and Comp.view.page.sub:find("for the Horde", 1, true), "the sub line counts each side")
  -- every row: a quest of the zone, for the Horde or both, linked to its page
  local bad = 0
  for _, r in ipairs(T.rows) do if r.zoneKey ~= "m1422" or r.sideKey == "A" then bad = bad + 1 end end
  eq(bad, 0, "every row is a Horde or both-sides quest of the zone")
  -- sort a column, then change a picker: the rows are judged again, the sort kept
  local p = page()
  local listRec
  for _, r in ipairs(p.view.sections) do if r.list then listRec = r end end
  if listRec then listRec.list:Sort("xp", true) end
  Wiki.pick("lv", "top")
  ok(not T.ready, "a picker starts the judging again")
  pumpAll()
  for _, r in ipairs(T.rows) do if (r.level or 0) < 50 or (r.level or 0) > 60 then bad = bad + 1 end end
  eq(bad, 0, "Level 50 to 60: every row in the range")
  p = page()
  for _, r in ipairs(p.view.sections) do if r.list then listRec = r end end
  ok(listRec and listRec.list.sortKey == "xp" and listRec.list.desc == true, "the list's sort is kept over the pick")
  eq(Wiki.picks().lv, "top", "the pick is kept on the page")
  -- the type picker: only dungeon quests
  Wiki.pick("lv", "0")
  Wiki.pick("ty", "elite")
  pumpAll()
  for _, r in ipairs(T.rows) do if not (r.q and r.q.tag and r.q.tag:lower() == "elite") then bad = bad + 1 end end
  eq(bad, 0, "Type Elite: only elite quests")
  -- "Not in the game yet": with the Compendium part (which leaves every marked quest out) the choice is not offered
  Wiki.pick("ty", "0")
  local function hasList()
    for _, s in ipairs(Wiki.model().sections) do if s.picker and s.picker.name == "ni" then return true end end
    return false
  end
  ok(not hasList(), "with the Compendium part the List picker (Not in the game yet: always empty) is not offered")
  Wiki.pick("ni", "nig")
  pumpAll()
  ok(#T.rows > 0 and WQ.filterValues({ ni = "nig" }).ni == "0", "a stale List pick is ignored with the part: the quests in the game")
  -- without the part (its hidden list gone) the choice is there and lists only marked quests, through the settings'
  -- own switch (the rule itself unchanged)
  local realHidden = KoboldDB.hidden
  KoboldDB.hidden = nil
  WQ.resetTable()
  Comp.open("quests", nil, "m1446")   -- Tanaris: quests marked not in the game yet
  ok(hasList(), "without the part the List picker is offered")
  Wiki.pick("ni", "nig")
  pumpAll()
  for _, r in ipairs(T.rows) do if not NS.Model.notInGame(r.id) then bad = bad + 1 end end
  ok(#T.rows > 0, "List Not in the game yet, without the part: the marked quests of the zone (" .. #T.rows .. ")")
  eq(bad, 0, "List Not in the game yet: only quests the data marks")
  KoboldDB.hidden = realHidden
  Wiki.pick("ni", "0")
  pumpAll()
  local has8181 = false
  for _, r in ipairs(T.rows) do if r.id == 8181 then has8181 = r.zoneKey == "m1446" and r.zoneName == "Tanaris" end end
  ok(has8181, "the Tanaris table lists 8181 (its own zone, Zul'Gurub, is closed), filed under Tanaris")
  local zgRows = 0
  WQ.resetTable()
  Comp.open("quests")
  pumpAll()
  for _, r in ipairs(T.rows) do if r.zoneName == "Zul'Gurub" or (r.zoneKey and NS.Model.placeHidden(r.zoneKey)) then zgRows = zgRows + 1 end end
  eq(zgRows, 0, "the table of every quest names no closed place in its Zone column")
  Comp.open("quests", nil, "m1422")
  pumpAll()
  ok(NS.Model.notInGameHidden(3506, NS.env()) == true or NS.Model.notInGame(3506) == nil, "the rule still hides a marked quest elsewhere")
  -- every zone: a Zone column; a row link opens its quest page
  Wiki.reset()
  local t1 = os.clock()
  Comp.open("quests")
  local nAll = pumpAll()
  say(("wikiquest_test: every quest judged: %.0f ms in %d pumps"):format((os.clock() - t1) * 1000, nAll))
  ok(#T.rows > 2500, "every quest for this side (" .. #T.rows .. ")")
  local s
  for _, x in ipairs(Wiki.model().sections) do if x.kind == "list" then s = x end end
  ok(s and s.columns[2].key == "zone", "with no zone the table has a Zone column")
  local l = s and s.link(T.rows[1], "name")
  ok(l and l.kind == "quest" and l.id == T.rows[1].id, "a row opens its quest page")
  collectgarbage("collect")
  local kept = (collectgarbage("count") - m0) / 1024
  say(("wikiquest_test: the table of every quest: %.0f ms (with the zone, pickers), %.1f MB kept while shown"):format(ms, kept))
  -- leaving: the job is cancelled and the rows let go
  Comp.open("quest", 33)
  local job = T.job
  ok(job == nil or job.cancelled or job.done, "leaving the table cancels its job")
  WQ.tableLeft(true)
  eq(#T.rows, 0, "the rows are let go after leaving")
  if jit and jit.flush then jit.flush() end
  collectgarbage("collect") collectgarbage("collect")
  local after = (collectgarbage("count") - m0) / 1024
  say(("wikiquest_test: after leaving the table: %.1f MB kept (the quest records DB decoded stay cached, as for Candle's own views)"):format(after))
  ok(after < kept, "leaving the table lets memory go")
end

-- 5b. quest events: what the pages show of the character is judged again (review: never refreshed) ------------------
do
  local ev = WQ.eventState
  for _, e in ipairs(WQ.EVENTS) do ok(ev.heard[e], "the quest pages hear " .. e .. " through Candle's one event frame") end
  Wiki.reset()
  WQ.resetTable()
  Comp.open("quests", nil, "m1422")
  pumpAll()
  local T = WQ.tableState
  local r
  for _, x in ipairs(T.rows) do
    if x.state ~= "active" and x.state ~= "ready" and x.state ~= "done" and x.state ~= "never" then r = x break end
  end
  local stateCol
  for _, c in ipairs(WQ.TABLE_COLUMNS) do if c.key == "state" then stateCol = c end end
  if ok(r ~= nil, "the zone table has a quest not taken yet") then
    local rows, job, oldState = T.rows, T.job, r.state
    local runs = ev.runs
    -- a quest taken: a storm of events in one frame
    table.insert(client.state.log, { id = r.id, title = r.name, level = r.level })
    for _ = 1, 20 do client.fire("QUEST_LOG_UPDATE") end
    client.fire("QUEST_ACCEPTED", r.id)
    eq(ev.runs, runs, "no refresh in the frame of the events")
    eq(r.state, oldState, "the row is not judged in the frame of the events")
    client.tick(WQ.REFRESH_DELAY + 0.1)
    eq(ev.runs, runs + 1, "one refresh for a burst of 21 events")
    pumpAll()
    eq(r.state, "active", "the row is judged again: in the log")
    eq(stateCol.text(r), "In log", "its State cell says In log")
    ok(T.rows == rows and T.job == job, "only the State column was judged again (the rows are the same, no new Query job)")
    -- handed in while the window is shut: nothing runs now; the state is right when it is shown again
    Comp.toggle(false)
    for i = #client.state.log, 1, -1 do if client.state.log[i].id == r.id then table.remove(client.state.log, i) end end
    table.insert(client.state.completed, r.id)
    local marked = ev.marked
    client.fire("QUEST_TURNED_IN", r.id, 0, 0)
    client.fire("QUEST_LOG_UPDATE")
    client.tick(WQ.REFRESH_DELAY + 0.1)
    eq(ev.runs, runs + 1, "the window shut: no refresh")
    ok(ev.marked > marked, "the window shut: the page is only marked to be built again")
    eq(r.state, "active", "the window shut: nothing judged")
    Comp.toggle(true)
    pumpAll()
    eq(r.state, "done", "shown again: the row reads Done")
    eq(stateCol.text(r), "Done", "its State cell says Done")
    -- another page shown: an event does nothing for the quest pages
    Comp.open("item", 7909)
    local runs2 = ev.runs
    client.fire("QUEST_LOG_UPDATE")
    client.tick(WQ.REFRESH_DELAY + 0.1)
    eq(ev.runs, runs2, "another section's page shown: no refresh")
    -- the board's log count and the quest page's state follow too
    Comp.open("questProgress", nil, "zone")
    pumpAll()
    local function wplRow()
      for _, s in ipairs(Wiki.model().sections) do
        for _, g in ipairs(s.groups or {}) do for _, x in ipairs(g.rows) do if x.key == "m1422" then return x end end end
      end
    end
    local before = wplRow()
    local logBefore = before and before.log or 0
    local r2
    for _, x in ipairs(T.rows) do if x ~= r and x.state ~= "active" and x.state ~= "done" and x.state ~= "never" then r2 = x break end end
    if r2 then
      table.insert(client.state.log, { id = r2.id, title = r2.name, level = r2.level })
      client.fire("QUEST_ACCEPTED", r2.id)
      client.tick(WQ.REFRESH_DELAY + 0.1)
      pumpAll()
      local after = wplRow()
      eq(after and after.log, logBefore + 1, "the board's Log count for Western Plaguelands follows a quest taken")
      Comp.open("quest", r2.id)
      pumpAll()
      local function you() local x = boxRow(Wiki.model(), "Quest", "You") return x and (x.value or x[2]) end
      local was = you()
      for i = #client.state.log, 1, -1 do if client.state.log[i].id == r2.id then table.remove(client.state.log, i) end end
      table.insert(client.state.completed, r2.id)
      client.fire("QUEST_TURNED_IN", r2.id, 0, 0)
      client.tick(WQ.REFRESH_DELAY + 0.1)
      pumpAll()
      ok(you() ~= was, "the quest page's You line follows a quest handed in (" .. tostring(was) .. " -> " .. tostring(you()) .. ")")
    end
    -- errors are caught; after WQ.ERR_CAP the hook stops
    local realRefresh = Wiki.refresh
    local realCaught = NS.caught
    local said = 0
    NS.caught = function() said = said + 1 end
    Wiki.refresh = function() error("boom") end
    for _ = 1, WQ.ERR_CAP + 2 do client.fire("QUEST_LOG_UPDATE") client.tick(WQ.REFRESH_DELAY + 0.1) end
    Wiki.refresh = realRefresh
    NS.caught = realCaught
    eq(said, WQ.ERR_CAP, "a failing refresh is caught, said, and stops after " .. WQ.ERR_CAP)
    ok(ev.off, "the hook is off after the cap")
    ev.off, ev.errors = false, 0
  end
end

-- 6. the board, the tree, search -------------------------------------------------------------------------------------
do
  Wiki.reset()
  WQ.resetBoard()
  Comp.open("questProgress", nil, "zone")
  ok((Comp.view.page.loading or 0) > 0, "the board counts its zones in slices")
  pumpAll()
  local m = Wiki.model()
  local list
  for _, s in ipairs(m.sections) do if s.kind == "list" then list = s end end
  ok(list and #list.rows > 10, "the board lists zones (" .. tostring(list and #list.rows) .. ")")
  local wpl
  for _, r in ipairs(list and list.rows or {}) do if r.key == "m1422" then wpl = r end end
  ok(wpl and math.abs(wpl.n - 66) <= 13, "Western Plaguelands counts about 66 quests (" .. tostring(wpl and wpl.n) .. ")")
  -- every zone's count is Candle's own (Model.zoneCount) with its repeatable and seasonal quests added back, as the
  -- prototype: no other race's or class's quest (Orgrimmar counted 97 the board's own way), plus a refiled quest (8181)
  do
    local env = NS.Box.env()
    local rf = WQ.refiled(env.side)
    local bad, firstBad = 0, nil
    for _, r in ipairs(list and list.rows or {}) do
      local c = NS.Model.zoneCount(r.key, env)
      local want = c.total + c.repeatable + c.seasonal
      for _, qid in ipairs(rf[r.key] or {}) do
        local st = NS.Rules.state(NS.DB.quest(qid, env.side), env)
        if st ~= "never" then want = want + 1 end
      end
      if r.n ~= want then bad = bad + 1 firstBad = firstBad or (r.name .. " " .. r.n .. " vs " .. want) end
    end
    eq(bad, 0, "each zone's count is Candle's (+ repeatable, seasonal) (" .. tostring(firstBad) .. ")")
    local c = NS.Model.zoneCount("m1422", env)
    eq(wpl and wpl.n, c.total + c.repeatable, "Western Plaguelands: Candle's " .. c.total .. " + " .. c.repeatable .. " repeatable")
  end
  -- M1-050: the Levels column is the prototype's rule (the zone's hostile creatures, 15th to 85th percentile; "city"
  -- when they give none): the same range as the place page's (WikiPlaceData.levels), never the quests' spread
  do
    local PL = NS.WikiPlaceData
    PL.levelIndexNow()
    local bad, wide, firstBad = 0, 0, nil
    for _, r in ipairs(list and list.rows or {}) do
      local lv = PL.levels(r.key)
      local want = (lv and lv.lo and not lv.quests) and (lv.lo .. "-" .. lv.hi) or "nil"
      local got = r.lo and (r.lo .. "-" .. r.hi) or "nil"
      if want ~= got then bad = bad + 1 firstBad = firstBad or (r.name .. " " .. got .. " vs " .. want) end
      if r.lo and r.hi and r.hi - r.lo > 25 then wide = wide + 1 io.stdout:write("  wide range: ", r.name, " ", r.lo, " to ", r.hi, "\n") end
    end
    eq(bad, 0, "the board's level ranges are the place pages' creature ranges (" .. tostring(firstBad) .. ")")
    ok(wide <= 2, "at most two zones span more than 25 levels (" .. wide .. ")")
    local mul
    for _, r in ipairs(list and list.rows or {}) do if r.name == "Mulgore" then mul = r end end
    ok(mul == nil or (mul.hi and mul.hi <= 15), "Mulgore no longer reads ~ 4 to 60 (" .. tostring(mul and mul.lo) .. " to "
      .. tostring(mul and mul.hi) .. ")")
  end
  -- M1-050: the quest table's state mark in front of the name (the prototype's qmark)
  eq(WQ.stateIcon({ state = "ready" }), WQ.STATE_ICON.ready, "a quest ready to hand in: the game's ?")
  eq(WQ.stateIcon({ state = "active" }), WQ.STATE_ICON.active, "a quest in the log: the grey ?")
  eq(WQ.stateIcon({ state = "available", sideKey = "both" }), WQ.STATE_ICON.take, "a quest to take: the game's !")
  local cols = NS.WikiPage.columns(WQ.TABLE_COLUMNS)
  eq(cols[1] and cols[1].kind, "icon", "the table's first column is the mark")
  local l = wpl and list.link(wpl)
  ok(l and l.kind == "quests" and l.variant == "m1422", "a zone row opens the table of that zone")
  Wiki.pick("zl", "all")
  m = Wiki.model()
  local listAll
  for _, s in ipairs(m.sections) do if s.kind == "list" then listAll = s end end
  ok(listAll and #listAll.rows >= #list.rows, "All zones lists at least as many")
  Comp.open("questProgress", nil, "chains")
  m = Wiki.model()
  local ch
  for _, s in ipairs(m.sections) do if s.kind == "list" then ch = s end end
  ok(ch and #ch.rows >= 3, "the endgame chains (" .. tostring(ch and #ch.rows) .. ")")
  local ids = {}
  for _, r in ipairs(ch and ch.rows or {}) do ok(not ids[r.lastId], "each chain once") ids[r.lastId] = true end
  -- the tree
  Comp.open("quest", 5096)
  local tr = Wiki.tree()
  local lines = {}
  for _, r in ipairs(tr.rows) do if r.key == "quests" and r.depth == 1 then lines[#lines + 1] = r.title end end
  local joined = table.concat(lines, "|")
  ok(joined:find("All quests, a table", 1, true) and joined:find("Progress by zone", 1, true)
    and joined:find("Endgame chains", 1, true) and joined:find("Scarlet Diversions", 1, true), "the tree: " .. joined)
  local crumbs = Wiki.breadcrumb()
  ok(#crumbs >= 3 and crumbs[2].text == "Western Plaguelands" and crumbs[2].variant == "m1422", "the crumbs: Quests, the zone, the quest")
  -- a search result opens the quest page
  local SV = NS.SearchView
  if ok(SV and SV.wikiOpen, "the search view's opener") then
    Wiki.reset()
    ok(SV.wikiOpen("quests", 33), "a found quest opens")
    eq(Wiki.current().kind, "quest", "as a Compendium quest page")
  end
end

-- 7. memory: the table's own rows are let go after leaving; what stays is Candle's shared caches (DB's decoded
-- records, Model's and Chains' caches, as for Candle's own views) ------------------------------------------------------
do
  local function mb() if jit and jit.flush then jit.flush() end collectgarbage("collect") collectgarbage("collect") return collectgarbage("count") / 1024 end
  local function shared() NS.Model.clearCache() NS.Model.resetHubs() NS.Chains.reset() NS.DB.reset() end
  Wiki.reset()
  WQ.resetTable()
  Comp.open("quest", 33)
  pumpAll()
  shared()
  local m0 = mb()
  Comp.open("quests")
  pumpAll()
  local shownMB = mb() - m0
  Comp.open("quest", 33)
  pumpAll()
  local leftMB = mb() - m0
  WQ.tableLeft(true)
  local freedMB = mb() - m0
  shared()
  local ownMB = mb() - m0
  say(("wikiquest_test: memory, every quest: %.1f MB while shown, %.1f MB just after leaving, %.1f MB once the rows are let go (%.1f MB of it Candle's shared caches), %.1f MB of ours left"):format(
    shownMB, leftMB, freedMB, freedMB - ownMB, ownMB))
  ok(#WQ.tableState.rows == 0, "the rows are let go")
  ok(freedMB < leftMB - 5, "letting the rows go frees several MB (" .. string.format("%.1f", leftMB - freedMB) .. ")")
  ok(ownMB < 2, "nothing of the table's own stays beyond Candle's shared caches (" .. string.format("%.1f", ownMB) .. " MB)")
end

-- nothing went wrong unnoticed
local errs = {}
for _, l in ipairs(caughtLog) do errs[#errs + 1] = l end
eq(#errs, 0, "no error caught (" .. tostring(errs[1]) .. ")")
finish()
