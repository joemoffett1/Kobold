-- tests/lua/wikifaction_test.lua: the Compendium's reputation pages (WikiFaction.lua, WikiFactionData.lua, ticket
-- M1-047, notes/wiki-faction.md) through the stand-in client, the whole addon in .toc order with every Kobold DB part.
--   luajit tests/lua/wikifaction_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built); the prototype's data (../docs/work/kobolds-compendium/prototype/data/factions.js)
-- for section 3 (skipped, with a line said, when it is not there)
--
-- What it holds:
--   1. Both files are logic: no game call in either.
--   2. The page kinds, the tree's lines, the index built at once (its size, time and memory).
--   3. 14 real factions against the prototype's data (loose: its snapshot is older): name, side, parent, the lead,
--      the blocks and tabs in the prototype's order, the quests in the game (80 %), the items (80 %), the vendors,
--      the starting standing of a race, the info box's rows; a parent's "Factions in it"; a left-out faction.
--   4. The landing list and a group's page: the groups in the game's order, the counts, "show all", "My zone".
--   5. The character's standing comes from the game (the stand-in's C_Reputation), never from the data; not readable:
--      "no data yet".
--   6. Without the Compendium part: the list says what is missing; a faction page still has its quests and items.
--   7. In the window, in slices: the page opens at once with loading lines, fills in over several pumps, keeps the tab
--      and the scroll over refreshes, keeps the tab over back / forward; leaving cancels the build (nothing late
--      reaches another page); a stale work does nothing; the index is let go after leaving the section.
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
  say(("wikifaction_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
for _, name in ipairs({ "WikiFaction.lua", "WikiFactionData.lua" }) do
  local h = assert(io.open(ADDON .. "/" .. name, "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TooltipInfo",
    "C_Item", "C_Spell", "GetItemInfo", "GetSpellInfo", "UnitFactionGroup", "debugprofilestop", "SetScript",
    "C_Reputation", "GetFactionInfo", "GetNumFactions", "UnitRace", "UnitClass", "GetWatchedFactionInfo" }) do
    ok(not code:find(g, 1, true), name .. " makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), name .. ": no goto, no bit")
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
  if loadedDb and _G.KoboldDB and _G.KoboldDB.part("Compendium") then break end
  loadedDb = false
  say("wikifaction_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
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
local K = _G.KoboldDB
local Wiki, WP, Comp, WF, FD = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiFaction, NS.WikiFactionData
if not ok(type(WF) == "table" and type(FD) == "table", "WikiFaction and WikiFactionData exist") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end

-- helpers ------------------------------------------------------------------------------------------------------------
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function colOf(s, key) for _, c in ipairs(s.columns or {}) do if c.key == key then return c end end end
local function infoRow(m, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    for _, r in ipairs(g.rows) do if r.label == label then return r end end
  end
  return nil
end
local function infoLabels(m)
  local out = {}
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do for _, r in ipairs(g.rows) do out[#out + 1] = r.label end end
  return table.concat(out, ",")
end
local function plain(t) return type(t) == "string" and t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or t end
local function most(found, total) return total == 0 or found * 5 >= total * 4 end
local function build(kind, id, tab, picks)
  local d = Wiki.registered(kind)
  local raw = d.build(id, nil, { tab = tab, picks = picks or {} })
  return Wiki.normalise(raw, nil, { tab = tab, picks = picks or {} }), raw
end

-- 2. the kinds, the tree, the index ----------------------------------------------------------------------------------
ok(Wiki.registered("rep") and Wiki.registered("repGroup") and Wiki.registered("faction"), "the three page kinds are registered")
eq(Wiki.registered("faction").section, "rep", "a faction page is in Reputation")
eq(Wiki.registered("repGroup").section, "rep", "a group page is in Reputation")
do
  local kids = Wiki.registered("rep").children
  local names = {}
  for i, c in ipairs(kids) do names[i] = c.title end
  eq(table.concat(names, "|"), "All factions|Horde|Horde Forces|Other Horde factions|Alliance|Alliance Forces|"
    .. "Other Alliance factions|Steamwheedle Cartel|Either side", "the tree's lines are the prototype's (rep_1.png)")
end
FD.free()
collectgarbage() collectgarbage()
local mem0 = collectgarbage("count")
local t0 = os.clock()
local st, slices = FD.buildNow()
local ms = (os.clock() - t0) * 1000
collectgarbage() collectgarbage()
local kb = collectgarbage("count") - mem0
ok(st and st.ready, "the index is built")
local nq, ni, nf = 0, 0, 0
for _, list in pairs(st.quests) do nf = nf + 1 nq = nq + #list end
for _, list in pairs(st.items) do ni = ni + #list end
say(("  index: %d slices, %.0f ms, %.0f KB kept; %d quest lines over %d factions, %d items, %d titled vendors"):format(
  slices, ms, kb, nq, nf, ni, #st.titled))
ok(slices > 20, "it is built in slices (" .. slices .. ")")
ok(nq > 1000 and ni > 400, "quest lines and items found (" .. nq .. ", " .. ni .. ")")
ok(kb < 3000, "the index keeps under 3 MB (" .. math.floor(kb) .. " KB)")
-- one slice's time, warm (LuaJIT: the brief's measure; the game's Lua is about as fast)
do
  FD.free()
  local w = FD.work()
  -- each slice's records COUNTED (a wall clock check failed at random on a loaded machine): at most its phase's
  -- slice (FD.QUEST_SLICE, FD.ITEM_SLICE, FD.NPC_SLICE); the wall clock is printed only
  local SLICE_OF = { quests = FD.QUEST_SLICE, questsH = FD.QUEST_SLICE, items = FD.ITEM_SLICE, npcs = FD.NPC_SLICE }
  local worst, over, overAt, counted = 0, 0, nil, 0
  while true do
    local st = FD.state()
    local phase, pos, nkeys = st and st.phase, st and st.pos, st and st.keys and #st.keys
    local a = os.clock()
    local busy = w.step()
    worst = math.max(worst, (os.clock() - a) * 1000)
    if nkeys and SLICE_OF[phase] then
      local st2 = FD.state()
      local read = (st2 and st2.phase == phase and st2.keys) and (st2.pos - pos) or (nkeys - pos + 1)
      counted = counted + 1
      if read - SLICE_OF[phase] > over then over, overAt = read - SLICE_OF[phase], phase end
    end
    if not busy then break end
  end
  say(("  longest slice %.2f ms (wall clock, information only)"):format(worst))
  ok(counted > 20 and over == 0, "no slice reads more records than its phase's slice (counted over " .. counted
    .. " slices; the most past it " .. over .. ", " .. tostring(overAt) .. ")")
  ok(FD.index() ~= nil, "the work finishes the index")
end

-- 3. real factions against the prototype's data ----------------------------------------------------------------------
-- a small JSON reader for the prototype's data file (arrays, objects, strings, numbers, null, true, false)
local function json(s)
  local pos = 1
  local function ws() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
  local val
  local function str()
    local out, i = {}, pos + 1
    while true do
      local c = s:sub(i, i)
      if c == '"' then pos = i + 1 return table.concat(out) end
      if c == "\\" then
        local n = s:sub(i + 1, i + 1)
        if n == "u" then
          local code = tonumber(s:sub(i + 2, i + 5), 16)
          if code < 128 then out[#out + 1] = string.char(code)
          elseif code < 2048 then out[#out + 1] = string.char(192 + math.floor(code / 64), 128 + code % 64)
          else out[#out + 1] = string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64) end
          i = i + 6
        else
          out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[n] or n
          i = i + 2
        end
      else
        local j = s:find('["\\]', i)
        out[#out + 1] = s:sub(i, j - 1)
        i = j
      end
    end
  end
  function val()
    ws()
    local c = s:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1 ws()
      if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
      while true do
        ws()
        local k = str()
        ws() pos = pos + 1
        t[k] = val()
        ws()
        local d = s:sub(pos, pos) pos = pos + 1
        if d == "}" then return t end
      end
    elseif c == "[" then
      local t, n = {}, 0
      pos = pos + 1 ws()
      if s:sub(pos, pos) == "]" then pos = pos + 1 return t end
      while true do
        n = n + 1
        t[n] = val()
        ws()
        local d = s:sub(pos, pos) pos = pos + 1
        if d == "]" then t.n = n return t end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
    else
      local a, b = s:find("^-?[%d%.eE+-]+", pos)
      pos = b + 1
      return tonumber(s:sub(a, b))
    end
  end
  return val()
end
local P
do
  local h = io.open(here .. "../../../docs/work/kobolds-compendium/prototype/data/factions.js", "r")
  if h then
    local text = h:read("*a")
    h:close()
    local body = text:match("%]=(.*)$") or ""
    local okj, data = pcall(json, body)
    if okj and type(data) == "table" then P = data end
  end
end
local function protoFaction(id)
  local f = P and P.factions
  if not f then return nil end
  local cols = {}
  for i, c in ipairs(f.cols) do cols[c] = i end
  for _, r in ipairs(f.rows) do
    if r[cols.id] == id then
      local out = {}
      for c, i in pairs(cols) do out[c] = r[i] end
      return out
    end
  end
  return nil
end

-- the prototype's tab order and the info box's rows (rep.js page())
local TABS = "quests,items,vendors"
local BOX = { "Side", "Part of", "Starts at", "By race", "Standing", "Rewards by standing", "Reputation a kill", "Faction id" }
local function inBoxOrder(m)
  local at = 1
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    for _, r in ipairs(g.rows) do
      while at <= #BOX and BOX[at] ~= r.label do at = at + 1 end
      if at > #BOX then return false, r.label end
    end
  end
  return true
end
local function tabKeys(m)
  local out = {}
  for _, t in ipairs(m.tabs or {}) do out[#out + 1] = t.key end
  return table.concat(out, ",")
end
local function tabSections(raw, key)
  for _, t in ipairs(raw.tabs or {}) do if t.key == key then return t.sections end end
  return nil
end

if not P then
  say("  (the prototype's data is not beside this repo: section 3 skipped)")
else
  -- 14 ids: the old sample page, cities of both sides, battleground factions (items with standings; tied by title
  -- only), parents, a faction with many items, closed raids' factions, one with no starting standing, one outside
  -- the game's list, a junk row
  local IDS = { 529, 21, 76, 72, 889, 510, 509, 169, 67, 59, 576, 270, 609, 2802 }
  local troll = 8
  for _, id in ipairs(IDS) do
    local p = protoFaction(id)
    local tag = "faction " .. id .. " (" .. tostring(p and p.name) .. ")"
    local m, raw = build("faction", id)
    -- the part's fourth round leaves some out (Zandalar Tribe 270: closed content): such a page is its title and
    -- "Not known to be in WoW Forever" alone, whatever the prototype showed
    local hiddenNow = Wiki.hidden("faction", id)
    if hiddenNow then
      eq(m.lead, Wiki.HIDDEN, tag .. ": left out by the part, Not known to be in WoW Forever")
      eq(#(m.sections or {}), 0, tag .. ": and nothing else")
      eq(m.tabs, nil, tag .. ": no tabs")
    end
    if not hiddenNow and ok(p ~= nil, tag .. " is in the prototype's data") then
      eq(m.title, p.name, tag .. ": the title")
      eq(m.tag, "Faction", tag .. ": the tag")
      if p.description then eq(m.lead, p.description, tag .. ": the lead is the game's description") end
      local side = infoRow(m, "Side")
      -- the part's corrected "shown" flag (the client's own flags, fourth round), not the prototype's: Legacy Track
      -- 2802 is no longer in the game's list, so it has no side word
      local pf = FD.faction(id)
      if p.side or (pf and FD.shown(pf)) then
        eq(side and side.value, p.side == "H" and "Horde" or p.side == "A" and "Alliance" or "Horde and Alliance", tag .. ": the side")
      end
      if p.parent then
        local po = infoRow(m, "Part of")
        ok(po and po.link and po.link.kind == "faction" and po.link.id == p.parent, tag .. ": Part of links the parent")
      end
      local okOrder, bad = inBoxOrder(m)
      ok(okOrder, tag .. ": the info box's rows in the prototype's order (" .. infoLabels(m) .. ", " .. tostring(bad) .. ")")
      eq(infoRow(m, "Faction id") and infoRow(m, "Faction id").value, tostring(id), tag .. ": Faction id")
      ok(infoRow(m, "Reputation a kill") and infoRow(m, "Reputation a kill").value == nil, tag .. ": Reputation a kill: no data yet")
      -- the prototype's quests in the game, items and vendors
      local pq, pi = {}, {}
      for _, q in ipairs(P.quests and P.quests[tostring(id)] or {}) do if not q[5] then pq[#pq + 1] = q[1] end end
      for _, it in ipairs(P.items and P.items[tostring(id)] or {}) do pi[#pi + 1] = it end
      local pv = p.vendors or {}
      local Q, left = FD.questRows(id)
      local IT, VE = FD.itemRows(id), FD.vendorRows(id)
      if #pq + #pi + #pv == 0 then
        eq(m.tabs, nil, tag .. ": no tabs when nothing is tied to it")
      else
        eq(tabKeys(m), TABS, tag .. ": the tabs in the prototype's order")
        local dflt = (#Q > 0 and "quests") or (#IT > 0 and "items") or "vendors"
        eq(m.tab, dflt, tag .. ": the first tab is the prototype's (Quests, else Items, else Vendors)")
      end
      local have = {}
      for _, r in ipairs(Q or {}) do have[r.quest] = r end
      local found = 0
      for _, q in ipairs(pq) do if have[q] then found = found + 1 end end
      ok(most(found, #pq), tag .. ": the prototype's quests in the game are listed (" .. found .. " of " .. #pq .. ", we have " .. #Q .. ")")
      local amounts, aok = 0, 0
      for _, q in ipairs(P.quests and P.quests[tostring(id)] or {}) do
        local r = have[q[1]]
        if r and q[4] then amounts = amounts + 1 if r.amount == q[4] then aok = aok + 1 end end
      end
      ok(most(aok, amounts), tag .. ": the amounts match (" .. aok .. " of " .. amounts .. ")")
      local hi = {}
      for _, r in ipairs(IT or {}) do hi[r.item] = r end
      local fi, sok = 0, 0
      for _, it in ipairs(pi) do
        local r = hi[it[1]]
        if r then fi = fi + 1 if r.standing == it[4] then sok = sok + 1 end end
      end
      ok(most(fi, #pi), tag .. ": the prototype's items are listed (" .. fi .. " of " .. #pi .. ")")
      ok(most(sok, fi), tag .. ": with the standing each needs (" .. sok .. " of " .. fi .. ")")
      local hv = {}
      for _, r in ipairs(VE or {}) do hv[r.npc] = r end
      local fv, how = 0, 0
      for _, v in ipairs(pv) do
        if hv[v[1]] then fv = fv + 1 if hv[v[1]].how == v[3] then how = how + 1 end end
      end
      ok(most(fv, #pv), tag .. ": the prototype's vendors are listed (" .. fv .. " of " .. #pv .. ")")
      ok(most(how, fv), tag .. ": tied the same way (" .. how .. " of " .. fv .. ")")
      -- the starting standing of a Troll (the stand-in's race)
      local f = FD.faction(id)
      local pe
      for _, e in ipairs(p.start or {}) do
        if not (e.races and not (function() for _, x in ipairs(e.races) do if x == troll then return true end end end)()) then pe = e break end
      end
      local me = FD.startFor(f, troll, 3)
      eq(me and me.base, pe and pe.base, tag .. ": a Troll's starting standing")
      -- the Items tab: grouped by standing, lowest first, each name links its item page with its quality
      local its = tabSections(raw, "items")
      if #IT > 0 and its then
        local s = its[1]
        ok(s.groups and #s.groups >= 1, tag .. ": Items grouped by standing")
        local order, lastS = true, -1
        for _, g in ipairs(s.groups or {}) do
          local sIdx
          for k = 0, 7 do if FD.ST[k] == g.title then sIdx = k end end
          if sIdx then if sIdx < lastS then order = false end lastS = sIdx end
        end
        ok(order, tag .. ": the standings lowest first, as the prototype")
        local r1 = s.groups[1].rows[1]
        local l = s.link(r1)
        ok(l.kind == "item" and l.id == r1.item and l.quality == r1.quality, tag .. ": an item links its page with its quality")
        ok(s.itemOf(r1) == r1.item, tag .. ": its tooltip is the game's own item tooltip")
      end
      -- the Quests tab: 25 then show all; each name links its quest page; the reputation with its sign and mark
      local qs = tabSections(raw, "quests")
      if #Q > 0 and qs then
        local s = qs[1]
        eq(s.limit, 25, tag .. ": 25 quests, then show all (the prototype's page of 25)")
        local r1 = s.rows[1]
        eq(s.link(r1).kind, "quest", tag .. ": a quest links its page")
        local amt = cell(colOf(s, "amount"), r1)
        ok(r1.amount == nil or amt:find("^[+-]?[%d,]+%.?%d*$"), tag .. ": the reputation as +150 (" .. tostring(amt) .. ")")
        ok(r1.mark == nil or FD.MARKS[r1.mark], tag .. ": its mark is a known one (" .. tostring(r1.mark) .. ")")
        if (left or 0) > 0 then ok(s.note and s.note:find(left .. " more quests are marked", 1, true), tag .. ": the left-out quests are counted in the note") end
      end
    end
  end
  -- Argent Dawn in detail (rep_1.png): 115 quests in the prototype, Neutral (200) for every race
  do
    local m = build("faction", 529)
    eq(infoRow(m, "Starts at") and plain(infoRow(m, "Starts at").value), "Neutral (200)", "Argent Dawn starts at Neutral (200)")
    eq(infoRow(m, "By race"), nil, "every race starts the same: no By race row")
    eq(m.sub, "Horde and Alliance", "its sub line")
    local q = FD.questRows(529)
    ok(#q >= 90, "Argent Dawn: about the prototype's 115 quests (" .. #q .. ")")
  end
  -- Orgrimmar: a race row (Orc, Troll Friendly; Tauren, Undead ...; the Alliance other side)
  do
    local m = build("faction", 76)
    local br = infoRow(m, "By race")
    ok(br and br.value and br.value:find("Hated (cannot rise)", 1, true) and br.value:find("Troll", 1, true), "Orgrimmar: By race lists each race's start (" .. tostring(br and br.value) .. ")")
    local sa = infoRow(m, "Starts at")
    ok(sa and sa.value and sa.value:find("Troll", 1, true), "Orgrimmar: Starts at names the character's race (" .. tostring(sa and sa.value) .. ")")
    local cr = Wiki.registered("faction").crumbs(76)
    eq(cr[1] and cr[1][1], "Horde", "Orgrimmar's crumb is its group, Horde")
    eq(cr[1] and cr[1][2], "repGroup", "a group page")
  end
  -- a parent: Factions in it, before the tabs
  do
    local m = build("faction", 169)
    local first = m.sections[1]
    eq(first and first.title, "Factions in it", "Steamwheedle Cartel: Factions in it first")
    ok(first and #first.rows >= 4, "its four towns (" .. tostring(first and #first.rows) .. ")")
    eq(m.lead, "Steamwheedle Cartel groups " .. #first.rows .. " factions.", "a parent with no description: its lead")
    eq(Wiki.registered("faction").crumbs(169)[1], nil, "a parent is its group's own heading: no group crumb")
  end
  -- Warsong Outriders: tied by title only; the note says why its goods are not under Items
  do
    local m, raw = build("faction", 889, "vendors")
    local VE = FD.vendorRows(889)
    ok(#VE >= 1, "Warsong Outriders: its supply officers (" .. #VE .. ")")
    local s = tabSections(raw, "vendors")[1]
    ok(s.note and s.note:find("no standing", 1, true), "the note says the game's item data gives its goods no standing")
    eq(cell(colOf(s, "why"), VE[1]):gsub("|c%x+", ""):gsub("|r", ""), "its title names the faction", "tied by its title")
    eq(m.tab, "vendors", "the vendors tab is the chosen one")
  end
  -- a left-out (junk) faction: its title and "Not known to be in WoW Forever" alone
  do
    local hid = K.Compendium.hiddenIds("faction")
    local m = build("faction", hid[1])
    eq(m.lead, Wiki.HIDDEN, "a left-out faction (" .. hid[1] .. ") says Not known to be in WoW Forever")
    eq(#m.sections, 0, "and nothing else")
  end
  -- an id nobody has
  do
    local m = build("faction", 999999)
    ok(m.lead and m.lead:find("no data yet", 1, true), "an unknown id: no data yet")
  end
end

-- 4. the landing list and a group page -------------------------------------------------------------------------------
do
  local m = build("rep")
  eq(m.title, "Reputation", "the landing's title")
  local s = m.sections[1]
  local titles = {}
  for _, g in ipairs(s.groups or {}) do titles[#titles + 1] = g.title end
  eq(table.concat(titles, "|"), "Horde|Horde Forces|Other Horde factions|Alliance|Alliance Forces|Other Alliance factions|"
    .. "Steamwheedle Cartel|Either side", "the groups in the prototype's order (rep_0.png)")
  local L = FD.listed(false)
  local total = 0
  for _, f in ipairs(L) do if FD.groupOf(f, L) ~= nil then total = total + 1 end end
  ok(m.sub and m.sub:find("^" .. total .. " factions"), "the sub line counts the factions (" .. tostring(m.sub) .. ")")
  -- the list is the part's own: every faction it marks shown and does not leave out, no other (its fourth round
  -- corrected "shown" to the client's flags and leaves out closed content's factions; counts move with the data)
  do
    local Cp = K.Compendium
    local want, inList = {}, {}
    for _, id in ipairs(Cp.factionIds()) do
      local f = Cp.faction(id)
      if f and (f.shown == 1 or f.shown == true) and not Cp.hidden("faction", id) then want[id] = true end
    end
    local extra, missing = 0, 0
    for _, f in ipairs(L) do inList[f.id] = true if not want[f.id] then extra = extra + 1 end end
    for id in pairs(want) do if not inList[id] then missing = missing + 1 end end
    eq(extra, 0, "the list holds only the part's shown factions, none left out")
    eq(missing, 0, "the list holds every faction the part shows")
    for _, id in ipairs({ 270, 910 }) do
      ok(Cp.hidden("faction", id) and not inList[id], "faction " .. id .. " (left out by the part) is not listed")
    end
    for _, id in ipairs(Cp.hiddenIds("faction")) do
      if inList[id] then ok(false, "a left-out faction listed: " .. id) end
    end
    -- the "all" list too (fix round of the wiring review: a mutation dropping the hidden check passed, because the
    -- shown flag alone keeps the left-out factions out of the shown list, and the part ships no record of them today):
    -- a stand-in hides Orgrimmar (76), a shown faction with a record, so both lists' checks run on a real row
    local all0 = FD.listed(true)
    local had = false
    for _, f in ipairs(all0) do if f.id == 76 then had = true end end
    ok(had and #all0 > #L, "the all list holds Orgrimmar and more than the shown one (" .. #all0 .. ", " .. #L .. ")")
    local realHidden = Wiki.hidden
    Wiki.hidden = function(kind, id) if kind == "faction" and tonumber(id) == 76 then return true end return realHidden(kind, id) end
    FD.free()
    for _, which in ipairs({ true, false }) do
      local inL = false
      for _, f in ipairs(FD.listed(which)) do if f.id == 76 then inL = true end end
      ok(not inL, "a hidden faction is in neither list (" .. (which and "all" or "shown") .. ")")
    end
    Wiki.hidden = realHidden
    FD.free()
    FD.buildNow()               -- the index the checks below read (FD.free let it go)
    ok(total > 0 and total == #L - (function() local n = 0 for _, f in ipairs(L) do if FD.groupOf(f, L) == nil then n = n + 1 end end return n end)(),
      "the sub line's count is the list's factions (" .. total .. ")")
  end
  local first = s.groups[1].rows
  local names = {}
  for _, r in ipairs(first) do names[r.name] = r end
  ok(names.Orgrimmar and names.Undercity and names["Thunder Bluff"] and names["Darkspear Trolls"], "Horde's four cities")
  eq(s.groups[2].sub, "Horde", "Horde Forces' side word")
  eq(s.groups[1].sub, nil, "no side word when it is the group's own name")
  local o = names.Orgrimmar
  ok(o and o.quests and o.quests > 200, "Orgrimmar's quests counted (" .. tostring(o and o.quests) .. ")")
  eq(s.link(o).kind, "faction", "a row links its faction page")
  eq(s.link(o).id, 76, "Orgrimmar's")
  ok(s.more and s.more.text:find("^show all %d+"), "show all (" .. tostring(s.more and s.more.text) .. ")")
  ok(s.note and s.note:find("showing " .. total .. " of " .. total, 1, true), "the note: showing N of N")
  ok(s.picker and s.picker.options[2].label == "My zone", "the zone picker: All zones, My zone")
  -- every faction
  local ma = build("rep", nil, nil, { all = "1" })
  local sa = ma.sections[1]
  ok(#sa.groups == 9, "show all adds the closing group (" .. #sa.groups .. ")")
  eq(sa.groups[#sa.groups].title, "Not in the game's reputation list", "the closing group")
  eq(sa.more.text, "only the game's reputation list", "and the way back")
  for _, g in ipairs(sa.groups) do
    for _, r in ipairs(g.rows) do ok(not Wiki.hidden("faction", r.id), "no left-out faction listed (" .. r.id .. ")") end
  end
  -- My zone: the stand-in stands in Durotar (map 1411)
  local e = NS.env()
  local mz = build("rep", nil, nil, { zone = "mine" })
  local sz = mz.sections[1]
  local zn = 0
  for _, r in ipairs(sz.rows or {}) do zn = zn + 1 ok(FD.zonesOf(r.id)["m" .. tostring(e.map)], "a faction listed has quests in the zone (" .. r.id .. ")") end
  ok(zn > 0 or sz.empty, "My zone lists the factions with quests there (" .. zn .. " in m" .. tostring(e.map) .. ")")
  -- a group page
  local mg = build("repGroup", "892")
  eq(mg.title, "Horde Forces", "a group page's title")
  eq(mg.tag, "Factions", "its tag")
  ok(mg.sub and mg.sub:find("factions \194\183 Horde", 1, true), "its sub line (" .. tostring(mg.sub) .. ")")
  eq(#mg.sections[1].groups, 1, "one group")
end

-- 5. the character's standing comes from the game ------------------------------------------------------------------
do
  -- the stand-in client: Orgrimmar 3100 (Friendly), Darkspear Trolls 9500 (Honored); the data's start for a Troll in
  -- Orgrimmar is 3100 too, so Darkspear Trolls (data: Friendly) tells the game's answer from the data's
  local m = build("faction", 530)
  local srow = infoRow(m, "Standing")
  ok(srow and srow.value and srow.value:find("^Honored") and srow.value:find("500 of 12,000", 1, true),
    "Darkspear Trolls: the game's 9,500 is Honored, 500 of 12,000 (" .. tostring(srow and srow.value) .. ")")
  local land = build("rep")
  local cellTxt
  for _, g in ipairs(land.sections[1].groups) do for _, r in ipairs(g.rows) do if r.id == 530 then cellTxt = r.standing end end end
  eq(cellTxt, "Honored", "the list's standing cell is the game's")
  local cellStorm
  for _, g in ipairs(land.sections[1].groups) do for _, r in ipairs(g.rows) do if r.id == 72 then cellStorm = plain(r.standing) end end end
  eq(cellStorm, "other side", "a faction the game gives nothing for: where a Troll starts (Stormwind: other side)")
  -- not readable: the env has no rep table
  local realEnv = NS.env
  NS.env = function() return { raceId = 8, classId = 3, rep = nil } end
  local m2 = build("faction", 530)
  eq(infoRow(m2, "Standing").value, nil, "no reputation call answering: the Standing row is no data yet")
  NS.env = function() error("boom") end
  local ok3, m3 = pcall(build, "faction", 530)
  ok(ok3 and infoRow(m3, "Standing").value == nil, "an env that fails: no data yet, nothing raised")
  NS.env = realEnv
  eq(FD.mine(76, { rep = setmetatable({}, { __index = function() error("refused") end }) }), nil, "a rep table that errs reads nil")
  local p = FD.progress(42999)
  eq(p.standing, "Exalted", "42,999 is Exalted")
  eq(FD.word(-42000), "Hated", "-42,000 is Hated")
  eq(FD.word(2999), "Neutral", "2,999 is Neutral")
  eq(FD.word(3000), "Friendly", "3,000 is Friendly")
end

-- 6. without the Compendium part ---------------------------------------------------------------------------------------
do
  local saved, savedHidden = K.parts.Compendium, K.hidden
  K.parts.Compendium, K.hidden = nil, nil
  FD.free()
  FD.buildNow()
  local m = build("rep")
  ok(m.sections[1].note and m.sections[1].note:find("KoboldDB_Compendium", 1, true), "the list says the Compendium part is missing")
  local mf = build("faction", 529)
  eq(mf.title, "Argent Dawn", "a faction page still has its name (the core's names)")
  ok(#FD.questRows(529) >= 90, "and its quests (the Quests part's)")
  eq(infoRow(mf, "Starts at").value, nil, "Starts at: no data yet")
  eq(infoRow(mf, "Side").value, nil, "Side: no data yet")
  eq(tabKeys(mf), TABS, "its tabs")
  eq(#FD.listed(false), 0, "no part: the list is empty")
  K.parts.Compendium, K.hidden = saved, savedHidden
  -- the part arrives later (loaded on demand): the list made without it is not kept (the "cached before the part
  -- loaded" bug of the wiring round): no FD.free here
  ok(#FD.listed(false) > 0, "the part arrives: the list is made again from it (" .. #FD.listed(false) .. ")")
  local m2 = build("rep")
  ok(m2.sections[1].groups and #m2.sections[1].groups > 0, "the landing lists the factions once the part is there")
  FD.free()
end

-- 6b. every faction link leaves out a faction the part hides (its hidden("faction", id), fourth round): quest
-- rewards, a quest's reputation needs and objectives, the quest table's Reputation column, an item's Reputation row,
-- a vendor's Needs column. A stand-in hides Orgrimmar (76) so the check can fail on real rows.
do
  FD.buildNow()
  local Q = FD.questRows(76) or {}
  local qid = Q[1] and Q[1].quest
  ok(qid ~= nil, "a quest rewarding Orgrimmar (" .. tostring(qid) .. ")")
  local WQ = NS.WikiQuest
  local function linksTo(m, fid)
    local n = 0
    for _, line in ipairs(m.facts or {}) do
      for _, r in ipairs(line) do if type(r) == "table" and r.link and r.link.kind == "faction" and r.link.id == fid then n = n + 1 end end
    end
    for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
      for _, r in ipairs(g.rows or {}) do if r.link and r.link.kind == "faction" and r.link.id == fid then n = n + 1 end end
    end
    return n
  end
  local qm = Wiki.registered("quest").build(qid, nil, { picks = {} })
  ok(linksTo(qm, 76) > 0, "before: the quest page links Orgrimmar")
  local realHidden = Wiki.hidden
  Wiki.hidden = function(kind, id) if kind == "faction" and tonumber(id) == 76 then return true end return realHidden(kind, id) end
  local qm2 = Wiki.registered("quest").build(qid, nil, { picks = {} })
  eq(linksTo(qm2, 76), 0, "a hidden faction: the quest page names it nowhere")
  local reps = { { faction = 76, amount = 250, name = "Orgrimmar" }, { faction = 530, amount = 75, name = "Darkspear Trolls" } }
  local v = WQ.visibleReps(reps)
  eq(#v, 1, "the quest table's Reputation column skips a hidden faction")
  eq(v[1].faction, 530, "... and keeps the others")
  local WC = NS.WikiCreature
  local need = WC.SELL_COLUMNS_REP[#WC.SELL_COLUMNS_REP]
  eq(need.value({ faction = 76, standing = 4, factionName = "Orgrimmar" }), nil, "a vendor's Needs names no hidden faction")
  Wiki.hidden = realHidden
  ok(need.value({ faction = 76, standing = 4, factionName = "Orgrimmar" }) ~= nil, "... and names a shown one")
  eq(#WQ.visibleReps(reps), 2, "nothing hidden: both rewards")
end

-- 7. in the window, in slices ---------------------------------------------------------------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local n = 0
  for _ = 1, max or 4000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
FD.free()
Wiki.reset()
ok(Comp.open("faction", 529), "a faction page opens in the window")
eq(Comp.view.page.title, "Argent Dawn", "at once, with its name")
ok((Comp.view.page.loading or 0) > 0, "its tabs show the quiet loading line (" .. tostring(Comp.view.page.loading) .. ")")
ok(FD.building(), "the index is being built")
WP.pump(page(), 0.01)
Wiki.setTab("vendors")
eq(Wiki.current().tab, "vendors", "a tab picked while it fills")
local p = page()
p:ScrollTo(40)
local before = p.scroll
local steps0 = WP.PUMP.steps
WP.PUMP.steps = 4          -- a few slices a frame, as a slower frame would allow
local n = pumpAll()
WP.PUMP.steps = steps0
ok(n >= 2, "it fills in over several pumps (" .. n .. ")")
ok(FD.index() ~= nil, "the index is done")
eq(Wiki.model().tab, "vendors", "the tab is kept over the refreshes")
eq(page().scroll, before, "the scroll is kept over the refreshes")
eq(Comp.view.page.loading, 0, "no loading line once done")
-- back and forward keep the tab
Comp.open("faction", 76)
eq(Wiki.model().tab, "quests", "another faction opens on its own first tab")
Wiki.back()
eq(Wiki.model().tab, "vendors", "back: the tab chosen before")
-- leaving mid-build cancels it; nothing late reaches the next page
FD.free()
Wiki.reset()
Comp.open("rep")
WP.pump(page(), 0.01)
local st1 = FD.state()
ok(st1 and not st1.ready, "the landing builds the index")
local stale = Wiki.work()
Comp.open("item", 2589)
eq(FD.state(), nil, "leaving the reputation pages cancels the build")
ok(stale and stale.step() == false, "the stale work does nothing")
pumpAll()
eq(FD.state(), nil, "nothing late was built for the page left")
eq(Wiki.current().kind, "item", "the item page stays")
Wiki.back()
pumpAll()
ok(FD.index() ~= nil, "coming back builds it anew and finishes")
local land = Wiki.model()
ok(land.sections[1].groups and #land.sections[1].groups == 8, "the landing is filled")
-- the window's own OnUpdate pump
FD.free()
Comp.open("faction", 59)
client.run(4, 0.05)
ok(FD.index() ~= nil, "the window's own OnUpdate pump finishes the index")
-- a quest link opens the quest page kind
local qs = Wiki.model()
-- the index is let go a while after leaving the section
Comp.open("item", 2589)
client.tick(WF.LIST_KEEP + 1)
eq(FD.state(), nil, "the index is let go " .. WF.LIST_KEEP .. " s after leaving the section")
ok(qs ~= nil, "the faction page was built")

-- the Darkmoon Faire (owner's ruling M1-047-D1, shipped by the part's fifth round): in the reputation list, its page
-- opens, its four deck quests (7907, 7927-7929) are tied to it and counted; the data marks them "not in the game yet"
-- (L5, a seasonal event), so Candle's one rule (Model.notInGameHidden) leaves them out of the list and says how many
do
  local Cp = KoboldDB.part("Compendium")
  eq(Cp.hidden("faction", 909), false, "the part shows the Darkmoon Faire")
  local inList = false
  for _, f in ipairs(FD.listed(false)) do if (type(f) == "table" and f.id or f) == 909 then inList = true end end
  ok(inList, "the Darkmoon Faire is in the reputation list")
  FD.buildNow()
  local rows, left = FD.questRows(909)
  eq(#rows + left, 4, "its four deck quests are tied to it (" .. #rows .. " shown, " .. left .. " marked not in the game yet)")
  local m = Wiki.normalise(Wiki.registered("faction").build(909, nil, { picks = {} }), nil, { picks = {} })
  eq(m.title, "Darkmoon Faire", "its page opens")
  ok(m.lead ~= nil and m.lead ~= Wiki.HIDDEN, "its page is not the hidden page")
  FD.free()
end

eq(#caughtLog, 0, "no error was caught (" .. tostring(caughtLog[1]) .. ")")
finish()
