-- needs: kobold-db (every part built)
-- tests/lua/hubgroups_test.lua: crowded quests folded into one row (HubGroups.lua, ticket M1-094; notes/hub-groups.md)
-- on the shipped data: the whole addon in .toc order (HubGroups.lua put before Hub.lua while the .toc does not name
-- it yet), the stand-in Horde character with env copies for other levels.
--   luajit tests/lua/hubgroups_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- What it holds:
--   1. Logic only: no game call named in HubGroups.lua.
--   2. What a group is: the books by the four librarians (books and milestones, never their other quests), the cloth,
--      the flowers, the writs, rule 2 (repeatables of one giver); fewer than MIN rows: not folded.
--   3. Undercity's books (design B): one head, "the three nearest" under it, nearest first; progress from the game's
--      record (env.done) over the zone's whole view; the next reward from the milestones' own text; yards only from
--      where the character stands; opened: every book, this continent first, then the milestones.
--   4. Design A groups (cloth, flowers): one head; opened, one line each.
--   5. No quest lost or doubled: every input row is shown or inside a folded group, exactly once.
--   6. The counts: the take tab's and the chips' numbers count a folded group as one row.
--   7. The fold is the player's: nothing opens by itself; kept for the session per list.
--   8. The map: a giver mark whose quests are a folded group says the group in one line (Marks.giverTip).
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
  say(("hubgroups_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only
do
  local h = assert(io.open(ADDON .. "/HubGroups.lua", "r"))
  local text = h:read("*a")
  h:close()
  local code = text:gsub("%-%-[^\n]*", "")
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "SetScript",
    "GetItemCount", "C_Item", "NS.Game", "env.spot", "env.itemCount", "UnitLevel" }) do
    ok(not code:find(g, 1, true), "HubGroups.lua makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "HubGroups.lua: no goto, no bit")
end

local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  local listed = false
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line == "HubGroups.lua" then listed = true end
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
  if not listed then
    for i, name in ipairs(files) do if name == "Hub.lua" then table.insert(files, i, "HubGroups.lua") break end end
  end
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
do
  local loadedDb, why = client.kdb.load(true)
  if not ok(loadedDb, "Kobold DB loads: " .. tostring(why)) then finish() end
end
client.install()
_G.UISpecialFrames = {}
_G.KoboldsCandleNS = nil
do
  local loaded, err = pcall(client.load, ADDON, files)
  ok(loaded, "every file loads: " .. tostring(err))
end
client.login()
local NS = _G.KoboldsCandleNS
local G, H, DB, State = NS.HubGroups, NS.HubShelfData, NS.DB, NS.State
if not ok(type(G) == "table" and type(G.fold) == "function", "HubGroups is loaded") then finish() end
local base = NS.env()
ok(base.side == "H", "the stand-in character is Horde")
local function envAt(level, done)
  local e = {}
  for k, v in pairs(base) do e[k] = v end
  e.level = level
  e.done = done or {}
  e.doneSrc = "game"
  return e
end
local function stateAt(key)
  local st = State.new({})
  st:start(key)
  return st
end
local function drain() for _ = 1, 20000 do if not H.step() then break end end end
local function model(zone, env, view)
  H.forget()
  H.setQuestView(view or "take")
  local st = stateAt(zone)
  H.model(st, env, "take")
  drain()
  return H.model(st, env, "take"), st
end
local function rowsOf(m, wide) local out = {} for _, r in ipairs(m.rows) do if r.wide == wide then out[#out + 1] = r end end return out end
local function headOf(m, key)
  for _, r in ipairs(m.rows) do if r.wide == "head" and r.group.key == key then return r end end
  return nil
end
local function questName(id) local q = DB.quest(id, "H") or DB.quest(id, "A") return q and q.name end
local function idByName(name)
  for _, id in ipairs(DB.questIds()) do if questName(id) == name then return id end end
  return nil
end

-- 2. what a group is ---------------------------------------------------------------------------------------------------
do
  local env = envAt(40)
  local friend = idByName("Friend of the Library")
  local c = G.classify(friend, env)
  ok(c and c.key == "books" and c.role == "milestone" and c.need == 10, "Friend of the Library: the books' milestone at 10 (its own text)")
  for _, name in ipairs({ "Research Access", "A Lesson in Literacy" }) do
    local id = idByName(name)
    ok(id ~= nil, "the data has " .. name)
    ok(G.classify(id, env) == nil, name .. " (Owen Thadd's, no book lying in the world) is no book")
  end
  local potato = idByName("Undead Potatoes")
  c = G.classify(potato, env)
  ok(c and c.key == "books" and c.role == "book", "Undead Potatoes is a book")
  local p = G.bookPlace(potato, "H")
  ok(p and p.zoneName == "Western Plaguelands" and math.abs(p.x - 38.2) < 0.05 and math.abs(p.y - 54.6) < 0.05,
    "Undead Potatoes lies in Western Plaguelands 38.2, 54.6 (the item's object's spawn)")
  c = G.classify(idByName("A Donation of Wool"), env)
  ok(c and c.key == "cloth", "A Donation of Wool is a cloth hand-in")
  c = G.classify(idByName("Corrupted Songflower"), env)
  ok(c and c.key == "flowers", "Corrupted Songflower is a corrupted flower")
  -- rule 2: a repeatable no hand list names, grouped by its giver's name
  local found = nil
  for _, id in ipairs(DB.questIds()) do
    local q = DB.quest(id, "H")
    if q and NS.Labels.isRepeatable(q) then
      local cc = G.classify(id, env)
      if cc and cc.entry == nil then found = cc break end
    end
  end
  ok(found and found.key:find("^rep:") and found.title:find("%(repeatable%)$"), "rule 2: a repeatable outside the hand list is its giver's group (" .. tostring(found and found.title) .. ")")
  -- a quest of no group
  ok(G.classify(idByName("Return to the Marsh"), env) == nil, "an ordinary quest is in no group")
  -- the hand list is credited: every entry says why
  for _, e in ipairs(G.LIST) do ok(type(e.why) == "string" and #e.why > 20, "hand list " .. e.key .. " says why") end
end

-- 3. Undercity's books, design B --------------------------------------------------------------------------------------
local UC = "m1458"
do
  G.reset()
  G.setHere(nil)
  local env = envAt(40)
  local m = model(UC, env)
  local heads = rowsOf(m, "head")
  local books = headOf(m, "books")
  ok(books ~= nil, "Undercity: the books fold into one head")
  local raw = 0
  do
    local st = stateAt(UC)
    H.setQuestView("take")
    local G0 = NS.HubGroups
    NS.HubGroups = nil
    H.forget()
    local m0 = H.model(st, env, "take")
    raw = #m0.rows
    NS.HubGroups = G0
    local nOwen = 0
    for _, r in ipairs(m0.rows) do if r.from == "Owen Thadd" or r.from == "Oran Snakewrithe" then nOwen = nOwen + 1 end end
    ok(nOwen >= 38, "without the groups the take list has " .. nOwen .. " rows of the two librarians")
  end
  local g = books and books.group
  if g then
    eq(g.style, "books", "the books are design B on the take list")
    eq(g.total, 38, "38 books in all")
    eq(g.done, 0, "none handed in (an empty record)")
    ok(g.next and g.next.need == 10 and g.next.name:find("Friend of the Library"), "next reward at 10, Friend of the Library")
    eq(g.more, #g.books - 3, "N more = the books left less the three shown")
    eq(g.fromMe, false, "where the character stands not known: no yards")
    -- the three nearest under it
    local after = {}
    for i, r in ipairs(m.rows) do if r == books then for k = 1, 4 do after[k] = m.rows[i + k] end end end
    ok(after[1] and after[1].wide == "caption" and after[1].text == G.NEAREST_WORDS, "a caption \"The three nearest\" under the head")
    for k = 2, 4 do ok(after[k] and after[k].wide == "line" and after[k].nth == k - 1, "book line " .. (k - 1) .. " under it") end
    ok(after[2] and after[2].distText == nil, "no yards drawn without the character's place")
    ok(after[2] and after[3] and after[2].dist and after[3].dist and after[2].dist <= after[3].dist and after[3].dist <= after[4].dist,
      "nearest first (from the librarian's spot)")
    eq(#rowsOf(m, "line"), 3, "folded: only the three nearest are lines")
  end
  -- the take tab's count: a folded group counts as one row
  local take = m.tabs[1]
  eq(take.key, "take", "the first tab is take")
  eq(take.n, raw - g.n + 1 - ((headOf(m, "cloth") and (headOf(m, "cloth").group.n - 1)) or 0), "the take tab counts the books as ONE row")
  eq(m.views and m.views[1].n, take.n, "the Can take chip says the same")
  -- the record moves: seven handed in
  local done = {}
  local k = 0
  for _, l in ipairs(g and g.books or {}) do if k < 7 then done[l.quest] = true k = k + 1 end end
  local env7 = envAt(40, done)
  local m7 = model(UC, env7)
  local g7 = headOf(m7, "books") and headOf(m7, "books").group
  eq(g7 and g7.done, 7, "seven handed in: \"7 of 38\"")
  eq(g7 and g7.total, 38, "of the same 38")
  -- (review M4: progress-next-done) Friend of the Library handed in: the next reward is the next one, never a done one
  local friendId = idByName("Friend of the Library")
  local done2 = {}
  for id in pairs(done) do done2[id] = true end
  done2[friendId] = true
  local mf = model(UC, envAt(40, done2))
  local gf = headOf(mf, "books") and headOf(mf, "books").group
  ok(gf and not (gf.next and gf.next.id == friendId), "a milestone already handed in is never the next reward ("
    .. tostring(gf and gf.next and gf.next.name) .. ")")
  eq(gf and gf.done, 7, "a milestone handed in is no book handed in")
  -- where the character stands: yards drawn
  G.setHere(1458, 70, 36)
  local mh = model(UC, env)
  local gh = headOf(mh, "books").group
  ok(gh.fromMe == true, "the character's place known: yards from there")
  local first = gh.books[1]
  ok(first and type(first.distText) == "string" and first.distText:find(" yd$"), "the nearest book says its yards (" .. tostring(first and first.distText) .. ")")
  -- a place on the other continent: no yards (another world), after this continent's
  local seenOther, orderOk = false, true
  for _, l in ipairs(gh.books) do
    if l.dist == nil then seenOther = true elseif seenOther then orderOk = false end
  end
  ok(seenOther and orderOk, "the other continent's books come after every book with yards")
  -- opened by the player: every book, the continents' captions, the milestones last
  ok(not G.isOpen("take", "books"), "nothing opens by itself")
  G.setOpen("take", "books", true)
  local mo = model(UC, env)
  local lines = rowsOf(mo, "line")
  local nBooks, nMile = 0, 0
  for _, l in ipairs(lines) do if l.group.key == "books" then if l.need then nMile = nMile + 1 else nBooks = nBooks + 1 end end end
  eq(nBooks, #gh.books, "opened: every book left is a line")
  ok(nMile >= 1, "opened: the milestone(s) as lines after the books")
  local caps = {}
  for _, c in ipairs(rowsOf(mo, "caption")) do if c.group.key == "books" then caps[#caps + 1] = c.text end end
  ok(#caps == 2 and caps[1]:find("^Eastern Kingdoms, nearest first") and caps[2]:find("^Kalimdor"),
    "opened: Eastern Kingdoms first, then Kalimdor (" .. table.concat(caps, " | ") .. ")")
  eq(mo.tabs[1].n, mh.tabs[1].n, "opening a group does not change the tab's count")
  G.setOpen("take", "books", false)
  ok(not G.isOpen("take", "books") and G.isOpen("done", "books") == false, "the fold is per list and kept until changed")
  G.setHere(nil)
end

-- 4 and 5. design A groups; nothing lost or doubled ---------------------------------------------------------------------
local function wholeCheck(zone, env, label, view)
  local m = model(zone, env, view)
  local G0 = NS.HubGroups
  NS.HubGroups = nil
  local _, st = nil, nil
  _, st = model(zone, env, view)
  local m0 = H.model(st, env, "take")
  NS.HubGroups = G0
  local want, got = {}, {}
  for _, r in ipairs(m0.rows) do want[r.id] = true end
  local twice = false
  local function put(id) if got[id] then twice = true end got[id] = true end
  for _, r in ipairs(m.rows) do
    if r.wide == "head" then for _, x in ipairs(r.group.rows) do put(x.id) end
    elseif r.wide == nil then put(r.id) end
  end
  local same = true
  for id in pairs(want) do if not got[id] then same = false end end
  for id in pairs(got) do if not want[id] then same = false end end
  ok(same and not twice, label .. ": every quest of the list shown or in a folded group, exactly once")
  return m, m0
end
do
  G.reset()
  local m = wholeCheck("m1454", envAt(55), "Orgrimmar 55")
  local cloth = headOf(m, "cloth")
  ok(cloth and cloth.group.n == 6 and cloth.group.style == "table", "Orgrimmar 55: \"Cloth hand-ins (6)\", design A")
  eq(#rowsOf(m, "line"), 0, "folded: no line")
  G.setOpen("take", "cloth", true)
  local mo = model("m1454", envAt(55))
  local n = 0
  for _, l in ipairs(rowsOf(mo, "line")) do if l.group.key == "cloth" then n = n + 1 end end
  eq(n, 6, "opened: one line a hand-in")
  local items = G.itemsOfLine(rowsOf(mo, "line")[1])
  ok(#items == 1 and type(items[1].name) == "string" and items[1].name:find("Cloth$"), "a hand-in's line names the cloth it asks (" .. tostring(items[1] and items[1].name) .. ")")
  G.reset()
  -- Undercity's quartermaster: three, under MIN: left as quests
  local mu = model(UC, envAt(40))
  ok(headOf(mu, "cloth") == nil, "Undercity: three cloth hand-ins are fewer than " .. G.MIN .. ": not folded")
  wholeCheck(UC, envAt(40), "Undercity 40")
  local mf = wholeCheck("m1448", envAt(52), "Felwood 52")
  local fl = headOf(mf, "flowers")
  ok(fl and fl.group.n >= 20, "Felwood: the corrupted flowers fold into one row (" .. tostring(fl and fl.group.n) .. ")")
  local me = wholeCheck("m1423", envAt(60), "Eastern Plaguelands 60")
  ok(headOf(me, "writs") ~= nil, "Eastern Plaguelands: the Craftsman's Writs fold")
  wholeCheck("m1413", envAt(60), "The Barrens 60")
  -- the status lists after the review's fix round (quests closed for good moved to Never, the unsure ones to Can take):
  -- a group's quests may sit in any of them, each still shown or folded exactly once
  for _, view in ipairs({ "notyet", "never", "done" }) do
    wholeCheck(UC, envAt(20), "Undercity 20, " .. view, view)
    wholeCheck("m1448", envAt(40), "Felwood 40, " .. view, view)
  end
  H.setQuestView("take")
end

-- 6. the status lists fold too, and their chips count a group as one -----------------------------------------------------
do
  G.reset()
  local env = envAt(20)
  local m = model(UC, env, "notyet")
  local heads = rowsOf(m, "head")
  local any = heads[1]
  ok(any ~= nil and any.group.style == "table", "Not yet in Undercity at 20: a group folds there too, design A (" .. tostring(any and any.group.title) .. ")")
  local nShown = 0
  for _, r in ipairs(m.rows) do if r.wide == nil or r.wide == "head" then nShown = nShown + 1 end end
  eq(m.views[2].n, nShown, "the Not yet chip counts what the list shows (a folded group as one)")
  H.setQuestView("take")
end

-- 8. the map: the giver mark says the group in one line, from what the shelf FOLDED (review M1-M3: one source) --------
do
  G.reset()
  local env = envAt(40)
  local layers = { layers = NS.Marks.defaults("window") }
  -- nothing published for the zone yet (the shelf has not shown it): every quest listed, no group line
  local m00 = NS.Marks.build(UC, env, layers)
  local any = 0
  for _, g in ipairs(m00.givers) do if g.group then any = any + 1 end end
  eq(any, 0, "a zone the shelf has not shown: no mark says a group")
  -- the shelf's model of Undercity publishes its folded groups
  local m = model(UC, env)
  local head = headOf(m, "books")
  local pub = G.shown(UC)
  ok(pub and pub.books and head and pub.books.n == head.n, "published: the books with the shelf's own number ("
    .. tostring(pub and pub.books and pub.books.n) .. " / head " .. tostring(head and head.n) .. ")")
  local model0 = NS.Marks.build(UC, env, layers)
  local owen = nil
  for _, g in ipairs(model0.givers) do
    for _, n in ipairs(g.givers or { g.name }) do if n == "Owen Thadd" then owen = g end end
  end
  ok(owen ~= nil and owen.group ~= nil and owen.group.key == "books", "Owen Thadd's ONE mark carries its folded group")
  if owen then
    eq(owen.group.n, head and head.n, "the mark's group number is the shelf's")
    local rows = NS.Marks.giverTip(owen, env)
    local one, words = 0, nil
    for _, r in ipairs(rows) do if r.text:find("^Books: one row on the shelf, %d+ quests") then one = one + 1 words = r.text end end
    eq(one, 1, "its hover says the books in one line")
    ok(words and words:find(tostring(head and head.n), 1, true), "with the shelf's number (" .. tostring(words) .. ")")
    ok(#rows <= 2 + 6, "and not thirty lines (" .. #rows .. ")")
    eq(owen.count, #owen.ids - owen.group.mine + 1, "the badge counts the group as one row (" .. tostring(owen.count) .. ")")
    -- the game's own map: no shelf there, the neutral words
    local d = {}
    for k, v in pairs(owen) do d[k] = v end
    d.gameMap = true
    local grows = NS.Marks.giverTip(d, env)
    local neutral = 0
    for _, r in ipairs(grows) do
      if r.text:find("^Books: %d+ quests$") then neutral = neutral + 1 end
      ok(not r.text:find("shelf", 1, true), "the game's map hover names no shelf (" .. r.text .. ")")
    end
    eq(neutral, 1, "the game's map: \"Books: N quests\"")
    -- the same quests on a zone the shelf has not shown (Stormwind's librarians give the same books): nothing said
    ok(G.markOf(owen.ids, env, "m1453") == nil, "only the zone the shelf published says its groups")
    -- the shelf publishing something else moves the generation (the map's marks follow)
    local genP = G.gen()
    G.publish(UC, {}, env)
    ok(G.gen() > genP, "a new publication moves the generation")
    local genQ = G.gen()
    G.publish(UC, {}, env)
    eq(G.gen(), genQ, "the same publication again does not")
    model(UC, env)                                   -- the shelf's own publication again
    -- (review of M1-088 L4) the take tab searched: no group folded, so none published (no mark says "one row")
    local mf2 = H.model(stateAt(UC), env, "take", { take = "book" })
    ok(mf2.finding == true and G.markOf(owen.ids, env, UC) == nil, "the take tab searched: no group said on the map")
    model(UC, env)
    -- opened on the shelf: the generation moves (the window's marks are built again), the hover lists the quests
    local gen0 = G.gen()
    G.setOpen("take", "books", true)
    ok(G.gen() > gen0, "opening the group moves the generation (the map's marks follow)")
    local m2 = NS.Marks.build(UC, env, layers)
    local o2 = nil
    for _, g in ipairs(m2.givers) do if g.key == owen.key then o2 = g end end
    ok(o2 and o2.group == nil, "opened on the shelf: the hover lists the quests again")
    G.reset()
  end
  -- a group the shelf did not fold (fewer than MIN rows): the mark says nothing of it (review M1: cloth in Undercity)
  local m3 = model(UC, env)
  local folded = {}
  for _, r in ipairs(m3.rows) do if r.wide == "head" then folded[r.group.key] = true end end
  local said = 0
  local mm = NS.Marks.build(UC, env, layers)
  for _, g in ipairs(mm.givers) do
    if g.group and not folded[g.group.key] then said = said + 1 end
  end
  eq(said, 0, "no mark says a group the shelf did not fold")
  G.reset()
end

-- 9. no false member (review H1): every member keeps the hand list's STATED rule, both sides, every class --------------
do
  local BOOKS = { [211022] = true, [7825] = true, [211033] = true, [5497] = true }
  local CALLS = { [15350] = true, [15351] = true }
  local function starters(q)
    local v = q.starts and q.starts.npc
    if type(v) == "number" then v = { v } end
    local s = {}
    for _, id in ipairs(type(v) == "table" and v or {}) do s[id] = true end
    return s
  end
  local function hasAny(set, ids) for id in pairs(ids) do if set[id] then return true end end return false end
  local bad, members, books = {}, 0, 0
  for _, side in ipairs({ "H", "A" }) do
    local env = { side = side, level = 60 }
    G.forget()
    for _, id in ipairs(DB.questIds()) do
      local c = G.classify(id, env)
      if c then
        members = members + 1
        local q = DB.quest(id, side) or DB.quest(id, side == "H" and "A" or "H")
        local name = q and q.name or ""
        local st = starters(q or {})
        local fine
        if c.key == "books" then
          books = books + 1
          fine = q.new == true and hasAny(BOOKS, st)
        elseif c.key == "calls" then fine = hasAny(CALLS, st)
        elseif c.key == "cloth" then fine = name:find("^A Donation of ") or name == "Additional Runecloth"
        elseif c.key == "flowers" then fine = name:find("^Corrupted ") ~= nil
        elseif c.key == "writs" then fine = name:find("^Craftsman's Writ %- ") ~= nil
        elseif c.key == "crates" then fine = name == "A Sealed Crate"
        elseif c.key == "fishing" then fine = name == "Master Angler" or name:find("^Rare Fish %- ") ~= nil
        elseif c.key == "librams" then fine = name:find("^Libram of ") ~= nil
        elseif c.key:find("^rep:") then fine = NS.Labels.isRepeatable(q) == true
        else fine = false end
        if not fine and #bad < 5 then bad[#bad + 1] = side .. " " .. id .. " " .. name .. " in " .. c.key end
      end
    end
  end
  eq(#bad, 0, "every group member keeps its stated rule (" .. table.concat(bad, "; ") .. ")")
  ok(books > 0 and members > books, "members seen: " .. members .. ", books and milestones " .. books)
  for _, side in ipairs({ "H", "A" }) do
    G.forget()
    eq(G.classify(1861, { side = side }), nil, side .. ": Mirror Lake (Jennea Cannon's mage quest, not new) is in no group")
  end
  -- an Alliance mage in Stormwind: the books group holds no quest outside the books
  G.forget()
  G.reset()
end

finish()
