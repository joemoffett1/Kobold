-- needs: kobold-db (every part built)
-- tests/lua/hubshelf_test.lua: the hub shelf's data, six tabs (HubShelfData.lua, slice S03, ticket M1-062,
-- notes/hub-shelf-data.md), on the shipped data: the whole addon in .toc order with every Kobold DB part loaded.
--   luajit tests/lua/hubshelf_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
--
-- What it holds:
--   1. Logic only: no game call named in the file.
--   2. Three zones (The Barrens, the biggest; Orgrimmar, a city; Darkspear Islands, almost nothing): each of the
--      monster, NPC, gathering and place tabs has the zone page's own rows (WikiPlace.zoneModel's tabs, its
--      Dungeons box); the two quest tabs are View.rows' "take" and "log" sections.
--   3. The quest rows do not move with a search typed, a section folded or the filter bar set (the old list's
--      Panel.items does); the marker filter narrows them to the giver's quests and `showing` names the giver.
--   4. Same-named quests carry their tag: no list of any zone has two rows of one name.
--   5. The row fields and column keys of notes/hub.md 3.3.4; "~" kept on values not seen in Forever.
--   6. Work: nothing for a tab not shown; one bounded slice a step; the worst zone's longest step measured.
--   7. Items and Professions: not ready with a wait line while HubZoneJob is a stub; a real job's rows when ready.
--   8. The empty states: no zone, a zone the Compendium hides, nothing to take, a giver with nothing.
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
local measured = ""
local function finish()
  say(("hubshelf_test: %d checks, %d failed%s"):format(checks, failed, measured))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/HubShelfData.lua", "r"))
  local text = h:read("*a")
  h:close()
  local code = text:gsub("%-%-[^\n]*", "")
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "SetScript",
    "WorldMapFrame", "debugprofilestop", "UnitLevel", "GetQuestLogTitle", "C_QuestLog", "NS.Game", "Panel.items" }) do
    ok(not code:find(g, 1, true), "HubShelfData.lua makes no game call and never reads Panel.items (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "HubShelfData.lua: no goto, no bit")
  ok(not text:find("STUB = true", 1, true), "HubShelfData.lua is no stub any more")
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
do
  local loadedDb, why
  for attempt = 1, 6 do
    loadedDb, why = client.kdb.load(true)
    if loadedDb then break end
    say("hubshelf_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
    local t = os.clock() + 10
    while os.clock() < t do end
  end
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
local H, PD, WPl, View, State, Panel = NS.HubShelfData, NS.WikiPlaceData, NS.WikiPlace, NS.View, NS.State, NS.Panel
if not ok(type(H) == "table" and type(PD) == "table" and type(WPl) == "table", "HubShelfData, WikiPlace(Data) exist") then
  finish()
end
local env = NS.env()
ok(type(env) == "table" and env.side == "H", "the stand-in character is Horde")
-- (M1-094) this test holds the shelf's lists to View's sections row for row: the folded quest groups (HubGroups.lua)
-- are switched off here and held by tests/lua/hubgroups_test.lua (every row shown or in a group, exactly once)
NS.HubGroups = nil

-- the zone job is S08's: this test pins the stub's answers for the item and prof tabs (section 7 swaps in a job)
local realJob = NS.HubZoneJob
NS.HubZoneJob = { STUB = true, start = function(map)
  return { map = map, ready = false, done = 0, total = 0, items = {}, profs = {}, step = function() return false end,
    cancel = function() end }
end }

local function stateAt(key)
  local st = State.new({})
  st:start(key)
  return st
end
-- step until nothing waits -> steps, the longest step in ms
local function drain(limit)
  local n, longest = 0, 0
  for _ = 1, limit or 10000 do
    local a = os.clock()
    local more, did = H.step()
    local d = (os.clock() - a) * 1000
    if d > longest then longest = d end
    if did then n = n + 1 end
    if not more then break end
  end
  return n, longest
end
local function modelReady(st, tab)
  local m = H.model(st, env, tab)
  if not m.ready then drain() m = H.model(st, env, tab) end
  return m
end
local areasMs = 0
local function tabOf(m, key) for _, t in ipairs(m.tabs) do if t.key == key then return t end end end
local function pageTab(pm, key) for _, t in ipairs(pm.tabs or {}) do if t.key == key then return t end end end
local function setOf(rows, field)
  local s, n = {}, 0
  for _, r in ipairs(rows) do s[r[field or "id"]] = true n = n + 1 end
  return s, n
end
local function sameSet(a, b)
  for k in pairs(a) do if not b[k] then return false end end
  for k in pairs(b) do if not a[k] then return false end end
  return true
end
-- Monsters' order (owner's Undercity report, 2026-12-14): the monsters by level then name, then the other side's
-- people (row.theirs) by name, never one of theirs before a monster -> true | false
local function mobOrdered(rows)
  local inTheirs = false
  for i, r in ipairs(rows) do
    if r.theirs then
      if inTheirs and H.byName(r, rows[i - 1]) then return false end
      inTheirs = true
    else
      if inTheirs then return false end
      if i > 1 and H.byLevelName(r, rows[i - 1]) then return false end
      local a1, b1 = i > 1 and tonumber(rows[i - 1].minLevel), tonumber(r.minLevel)
      if a1 and b1 and a1 > b1 then return false end
    end
  end
  return true
end
local function sectionRows(key, sec)
  local secs = View.rows(key, env, {})
  for _, s in ipairs(secs) do if s.key == sec then return s.rows end end
  return {}
end

-- 2. three zones: each tab is the zone page's own list ------------------------------------------------------------
local ZONES = {
  { key = "m1413", name = "The Barrens", why = "the biggest zone of the shipped data" },
  { key = "m1454", name = "Orgrimmar", why = "a city" },
  { key = "m2524", name = "Darkspear Islands", why = "a zone with almost nothing" },
}
for _, Z in ipairs(ZONES) do
  local key = Z.key
  local zrec = KoboldDB.zone(key)
  ok(zrec and zrec.name == Z.name, key .. " is " .. Z.name)
  local map = zrec and zrec.map
  H.forget()
  local st = stateAt(key)
  -- the page, its scan read whole
  PD.scanNow(map)
  local pm = WPl.zoneModel(key, {})
  local nC, nP = pageTab(pm, "creatures").count, pageTab(pm, "people").count
  local m = modelReady(st, "mob")
  eq(m.zone, key, Z.name .. ": the model's zone")
  eq(m.map, map, Z.name .. ": the model's map")
  eq(#m.rows, nC, Z.name .. ": Monsters has the page's Creatures (" .. tostring(nC) .. ")")
  eq(tabOf(m, "mob").n, nC, Z.name .. ": the Monsters tab counts its rows")
  -- the page's split for the same side (PD.whoSplit): Monsters are its Creatures; NPCs its People that do something,
  -- the rest counted in the note (m.counts: folk, unknown)
  local pagePeople, pageMob = PD.whoSplit(PD.scan(map).rows, env.side)
  ok(sameSet(setOf(m.rows), (setOf(pageMob))), Z.name .. ": the same creatures as the page")
  m = modelReady(st, "npc")
  local cnt = m.counts or {}
  local nNpc = #m.rows
  eq(#m.rows + (cnt.folk or 0) + (cnt.unknown or 0) + (cnt.theirs or 0), nP, Z.name .. ": NPCs, the ones not listed and"
    .. " the other side's people (counted) are the page's People (" .. tostring(nP) .. ")")
  eq(tabOf(m, "npc").n, #m.rows, Z.name .. ": the NPCs tab counts its rows")
  local inPage, pageSet = true, setOf(pagePeople)
  for _, r in ipairs(m.rows) do if not pageSet[r.id] or not r.role then inPage = false end end
  ok(inPage, Z.name .. ": every NPC is one of the page's People and does something")
  -- gathering: the page's Gathering tab, its groups' rows
  local gs = pageTab(pm, "gather").sections()[1]
  local nG = 0
  for _, g in ipairs(gs.groups or {}) do nG = nG + #g.rows end
  m = modelReady(st, "gath")
  eq(#m.rows, nG, Z.name .. ": Gathering has the page's gathering lines (" .. nG .. ")")
  -- places: the page's Places tab, then its Dungeons box
  local nParts = pageTab(pm, "parts").count
  local nDoors = #PD.doors(map)
  m = modelReady(st, "place")
  -- an area of a door's name is that door: one row (review S03, SF6)
  local partNames, nNames = {}, 0
  for _, r in ipairs(pageTab(pm, "parts").sections()[1].rows or {}) do
    if not partNames[r.name] then partNames[r.name] = true nNames = nNames + 1 end
  end
  for _, d in ipairs(PD.doors(map)) do if not partNames[d.name] then partNames[d.name] = true nNames = nNames + 1 end end
  eq(#m.rows, nNames, Z.name .. ": Places has the page's places and dungeon doors, one row a name (" .. nParts .. " + "
    .. nDoors .. " -> " .. nNames .. ")")
  ok(sameSet(setOf(m.rows, "name"), partNames), Z.name .. ": the same place names as the page")
  -- the quest tabs: View.rows' sections as they are (the one not-in-game rule is View's; the shelf adds none)
  -- (review M3) with View's "Might be for you" section after it
  local take = #sectionRows(key, "take") + #sectionRows(key, "unsure")
  m = H.model(st, env, "take")
  eq(#m.rows, take, Z.name .. ": You can take is View's \"take\" and \"unsure\" sections (" .. take .. ")")
  eq(tabOf(m, "take").n, take, Z.name .. ": the take tab counts its rows")
  local log = sectionRows(key, "log")
  m = H.model(st, env, "have")
  eq(#m.rows, #log, Z.name .. ": Quests you have is View's \"log\" section (" .. #log .. ")")
  ok(tabOf(m, "have").ready and tabOf(m, "take").ready, Z.name .. ": the quest tabs are ready at once")
  Z.take, Z.have, Z.mob, Z.npc = take, #log, nC, nNpc
end
ok(ZONES[1].mob >= 150, "The Barrens has a big monster list (" .. tostring(ZONES[1].mob) .. ")")
ok(ZONES[2].npc >= 100, "Orgrimmar has many NPCs (" .. tostring(ZONES[2].npc) .. ")")
eq((ZONES[3].mob or 0) + (ZONES[3].npc or 0), 0, "Darkspear Islands has no creature at all")

-- 2b. Monsters and NPCs follow the player's side (owner, in game 2026-12-14, Undercity as Horde: "Monsters 116 · NPCs
-- 113"; "that includes npcs as well"). Before the fix the split had no side: Undercity 116 / 113, Orgrimmar 109 / 150,
-- Stormwind City 151 / 165, The Barrens 244 / 132, Hillsbrad Foothills for either side the same. The 114 of Undercity's
-- 116 were creatures the Quests part lacks (named by the Compendium part) with no side in the data.
do
  local envA, envNone = {}, {}
  for k, v in pairs(env) do envA[k] = v envNone[k] = v end
  envA.side, envNone.side = "A", nil
  local SIDES = { H = env, A = envA }
  local function split(key, e)
    H.forget()
    local st = stateAt(key)
    local function ready(tab)
      local m = H.model(st, e, tab)
      if not m.ready then drain() m = H.model(st, e, tab) end
      return m
    end
    local mob = ready("mob")
    local npc = ready("npc")
    local listed = 0
    for _, r in ipairs(mob.rows) do if r.theirs then listed = listed + 1 end end
    return { mob = mob, npc = npc, own = #mob.rows, theirs = (mob.counts or {}).theirs or 0, listedTheirs = listed,
      n = #npc.rows, counts = npc.counts or {} }
  end
  -- every row where the rule puts it: no Monster friendly to the side or of the other side (ruling 6: those are
  -- counted, not listed), no NPC hostile to it, no NPC without a role
  local function placedRight(c, side)
    for _, r in ipairs(c.mob.rows) do
      local stn = PD.standing(r, side)
      if stn ~= "foe" then return false, "Monsters holds " .. tostring(r.name) .. " (" .. stn .. ")" end
      -- a creature the data gives no side is a monster only by a guess from its kills or a sighting
      if r.nameOnly and PD.sideOfRow(r) == nil and r.reactSide ~= side then
        return false, "no side, in Monsters: " .. tostring(r.name)
      end
    end
    for _, r in ipairs(c.npc.rows) do
      local stn = PD.standing(r, side)
      if stn == "foe" or stn == "theirs" then return false, "NPCs holds " .. tostring(r.name) .. " (" .. stn .. ")" end
      if not r.role then return false, "NPCs holds " .. tostring(r.name) .. " with no role" end
    end
    return true
  end
  local CASES = {
    { key = "m1458", name = "Undercity", own = "H", before = "116 / 113" },
    { key = "m1454", name = "Orgrimmar", own = "H", before = "109 / 150" },
    { key = "m1453", name = "Stormwind City", own = "A", before = "151 / 165" },
    { key = "m1413", name = "The Barrens", before = "244 / 132" },
    { key = "m1424", name = "Hillsbrad Foothills", contested = true },
  }
  local got = {}
  for _, Z in ipairs(CASES) do
    for side, e in pairs(SIDES) do
      local c = split(Z.key, e)
      got[Z.name .. side] = c
      local tag = Z.name .. " (" .. side .. "): Monsters " .. c.own .. " (+" .. c.theirs .. " of theirs counted), NPCs " .. c.n
        .. (Z.before and (", before " .. Z.before) or "")
      local okP, why = placedRight(c, side)
      ok(okP, tag .. ": every row where the rule puts it (" .. tostring(why) .. ")")
      ok(mobOrdered(c.mob.rows) and c.listedTheirs == 0, tag .. ": monsters by level, none of the other side's people")
      local other = side == "H" and "Alliance" or "Horde"
      local note = c.npc.note or ""
      if c.theirs > 0 then
        ok(note:find("+" .. c.theirs .. " " .. other .. " people, attackable", 1, true) ~= nil,
          tag .. ": the other side's people counted in the NPCs note (" .. tostring(c.npc.note) .. ")")
      else
        ok(not note:find("people, attackable", 1, true), tag .. ": no count of the other side's people when none")
      end
      if Z.own == side then
        -- a capital of the player's own side: next to no monsters, its people under NPCs
        ok(c.own <= 10 and c.theirs == 0, tag .. ": next to no monsters in one's own capital")
        ok(c.n >= 100, tag .. ": its people are NPCs")
        ok((c.counts.folk or 0) > 0 and type(c.npc.note) == "string" and c.npc.note:find("not listed", 1, true) ~= nil,
          tag .. ": the guards and townsfolk counted in the note (" .. tostring(c.npc.note) .. ")")
      elseif Z.own then
        -- the other side's capital: its people are attackable, counted in the note, not listed among the monsters
        ok(c.theirs >= 100 and c.own <= 10, tag .. ": the other side's capital: next to no monsters, its people counted")
        ok(c.n <= 20, tag .. ": few NPCs for a visitor of the other side")
      else
        ok(c.own >= 40, tag .. ": a wild zone keeps its monsters")
        -- (Hillsbrad Foothills: Southshore and Tarren Mill, more of the other side's people than monsters for either)
        ok(c.theirs > 0 and (Z.contested or c.theirs < c.own), tag .. ": the other side's people, counted")
      end
    end
  end
  -- the same creature is a Monster to one side and an NPC to the other (an Orgrimmar vendor), never both to one side
  do
    local h, a = got["OrgrimmarH"], got["OrgrimmarA"]
    local inNpcH = {}
    for _, r in ipairs(h.npc.rows) do inNpcH[r.id] = true end
    local both = 0
    local sp = H.creatureSplit({ all = PD.scanNow(1454).rows }, "A")
    for _, r in ipairs(sp.theirsRows or {}) do if inNpcH[r.id] then both = both + 1 end end
    ok(both >= 100 and a.theirs == #(sp.theirsRows or {}), "Orgrimmar: " .. both .. " Horde NPCs are the Alliance's \"theirs\""
      .. " (counted: " .. a.theirs .. ")")
  end
  -- Undercity, the owner's own words: a city's vendors the Quests part lacks are NPCs, with what they do
  do
    local c = got["UndercityH"]
    local vendors = 0
    for _, r in ipairs(c.npc.rows) do
      if r.nameOnly and WPl.roleWords(r) and WPl.roleWords(r):find("vendor", 1, true) then vendors = vendors + 1 end
    end
    ok(vendors >= 15, "Undercity (H): the vendors the Quests part lacks are NPCs, \"vendor\" ("  .. vendors .. ")")
    local guessed = 0
    for _, r in ipairs(c.npc.rows) do
      if r.guess and (WPl.friendly(r) or ""):sub(1, 2) == "~ " then guessed = guessed + 1 end
    end
    ok(guessed > 0, "Undercity (H): a side guessed from the city reads \"~ Horde\" (" .. guessed .. ")")
  end
  -- the side not known yet (before login): nobody is "theirs", friendly people of either side are NPCs
  do
    local c = split("m1458", envNone)
    local okP = placedRight(c, nil)
    ok(okP and c.theirs == 0 and c.own <= 10, "Undercity, side not known: Monsters " .. c.own .. ", none of theirs, NPCs " .. c.n)
  end
  -- the tab counts follow the side
  do
    H.forget()
    local st = stateAt("m1458")
    modelReady(st, "mob")
    local nH = tabOf(H.model(st, env, "take"), "mob").n
    local nA = tabOf(H.model(st, envA, "take"), "mob").n
    ok(nH and nA and nH <= 10 and nA <= 10 and got["UndercityA"].theirs >= 200, "Undercity: the Monsters tab counts "
      .. tostring(nH) .. " for the Horde, " .. tostring(nA) .. " for the Alliance (its " .. got["UndercityA"].theirs
      .. " Horde people counted in the note, not listed)")
  end
  H.forget()
end

-- the have tab: ready first (Panel.logSplit), then the rest
do
  local st = stateAt("m1411")
  local m = H.model(st, env, "have")
  ok(#m.rows >= 2, "Durotar: the character holds quests here (" .. #m.rows .. ")")
  local seenOpen, order = false, true
  for _, r in ipairs(m.rows) do
    if r.mark == "progress" then seenOpen = true elseif r.mark == "turnin" and seenOpen then order = false end
    ok(r.mark == "turnin" or r.mark == "progress", "a held quest's mark is turnin or progress (" .. tostring(r.mark) .. ")")
  end
  ok(order, "Quests you have: ready to hand in first")
  local open, ready = Panel.logSplit(sectionRows("m1411", "log"))
  eq(#m.rows, #open + #ready, "Quests you have: Panel.logSplit's two halves")
  local nReady, nOpen = 0, 0
  for _, r in ipairs(m.rows) do
    if r.ready then
      nReady = nReady + 1
      ok(r.needs == "done, hand in" and r.needs == H.HAND_IN, "a ready quest: \"done, hand in\"")
    else
      nOpen = nOpen + 1
      ok(r.needs == nil or type(r.needs) == "string", "a quest in progress: what it still needs is words")
    end
  end
  ok(nReady >= 1 and nOpen >= 1, "Durotar: a quest ready to hand in and one in progress were both looked at (" .. nReady
    .. ", " .. nOpen .. ")")
end

-- 3. the quest rows ignore search, folds and the filter bar; the marker filter narrows them ------------------------
do
  local key = "m1413"
  local st = stateAt(key)
  local function ids(tab)
    local out = {}
    for i, r in ipairs(H.model(st, env, tab).rows) do out[i] = r.id end
    return table.concat(out, ",")
  end
  local take0, have0 = ids("take"), ids("have")
  local items0 = #Panel.items(st, env)
  st.find = "zzzz no such quest"
  st.folded = { take = true, log = true, elsewhere = true }
  Panel.setSpec(st, { filters = { level = { min = 36, max = 36 } } })
  local items1 = #Panel.items(st, env)
  ok(items1 < items0, "the old list (Panel.items) loses rows under the search, the folds and the filter bar (" .. items0 .. " -> " .. items1 .. ")")
  eq(ids("take"), take0, "You can take: the same rows with a search typed, sections folded and the filter bar set")
  eq(ids("have"), have0, "Quests you have: the same rows with a search typed, sections folded and the filter bar set")
  st.find, st.folded = "", { elsewhere = true }
  Panel.setSpec(st, nil)

  -- the marker filter: the first marker of the zone with two quests or more
  local marks = View.markers(key, env)
  local mk
  for _, x in ipairs(marks) do if #(x.ids or {}) >= 2 and x.name then mk = x break end end
  if ok(mk ~= nil, "The Barrens has a giver's mark with two quests or more") then
    local takeIds = {}
    for _, r in ipairs(sectionRows(key, "take")) do takeIds[r.id] = true end
    local want = 0
    for _, id in ipairs(mk.ids) do if takeIds[id] then want = want + 1 end end
    st:filterMarker(mk)
    local m = H.model(st, env, "take")
    ok(type(m.showing) == "table" and m.showing.label == st.filterName and m.showing.label:find(mk.name, 1, true) == 1,
      "the marker filter: showing names the giver (" .. tostring(m.showing and m.showing.label) .. ")")
    local own, inside = {}, true
    for _, id in ipairs(mk.ids) do own[id] = true end
    for _, r in ipairs(m.rows) do if not own[r.id] then inside = false end end
    ok(inside, "the marker filter: only that giver's quests")
    eq(#m.rows, want, "the marker filter: every quest of that giver's mark you can take")
    eq(tabOf(m, "take").n, #m.rows, "the marker filter: the take tab counts the giver's quests")
    local mh = H.model(st, env, "have")
    ok(mh.showing ~= nil, "the marker filter holds on the have tab too")
    local outside = 0
    for _, r in ipairs(mh.rows) do if not own[r.id] then outside = outside + 1 end end
    eq(outside, 0, "the have tab under the marker filter: the giver's quests only")
    -- a giver whose quest the character holds: the have tab keeps exactly those (the loop above has rows to look at)
    local heldIds = {}
    for _, r in ipairs(sectionRows(key, "log")) do heldIds[r.id] = true end
    local hk
    for _, x in ipairs(marks) do
      for _, id in ipairs(x.ids or {}) do if heldIds[id] and x.name then hk = x end end
      if hk then break end
    end
    if ok(hk ~= nil, "The Barrens has a giver's mark with a quest the character holds") then
      st:filterMarker(hk)
      local mine = {}
      for _, id in ipairs(hk.ids) do if heldIds[id] then mine[id] = true end end
      local mh2 = H.model(st, env, "have")
      ok(#mh2.rows >= 1 and sameSet(setOf(mh2.rows), mine), "the have tab under a holder's marker: its held quests ("
        .. #mh2.rows .. ")")
      st:filterMarker(mk)
    end
    local mm = H.model(st, env, "place")
    ok(mm.showing ~= nil and #mm.rows > 0, "the other tabs keep their rows under the marker filter")
    st:filterMarker(nil)
    m = H.model(st, env, "take")
    ok(m.showing == nil, "show all: nothing named")
    eq(ids("take"), take0, "show all: every quest again")
  end
end

-- 4. same-named quests carry their tag, in every zone: tagged against the list's own rows alone (S11 review MF1) ----
local tagSeen, tagBefore, twice, bare, lonely, zonesSwept, nothingToTake = 0, 0, {}, {}, {}, 0, nil
local noWhere, whereRows = {}, 0
do
  for _, k in ipairs(KoboldDB.zones()) do
    local z = KoboldDB.zone(k)
    if z and z.kind == "zone" then
      zonesSwept = zonesSwept + 1
      local st = stateAt(k)
      for _, tab in ipairs({ "take", "have" }) do
        local seen, bases = {}, {}
        local rows = H.model(st, env, tab).rows
        if tab == "take" and #rows == 0 and not nothingToTake and not PD.hidden(k) then nothingToTake = k end
        for _, r in ipairs(rows) do
          bases[r.base or r.name] = (bases[r.base or r.name] or 0) + 1
        end
        for _, r in ipairs(rows) do
          -- what the eye reads: the name, and on the take tab the From beside it
          local key = r.name .. "|" .. tostring(tab == "take" and r.from or "")
          if seen[key] then twice[#twice + 1] = k .. " " .. tab .. ": " .. r.name end
          seen[key] = true
          local n = bases[r.base or r.name]
          if n > 1 and not r.tag then bare[#bare + 1] = k .. " " .. tab .. ": " .. r.name end
          if n == 1 and r.tag then lonely[#lonely + 1] = k .. " " .. tab .. ": " .. r.name end
          if r.tag then tagSeen = tagSeen + 1 end
          local full, plain = NS.Model.taggedName(r.id, env)
          if full ~= plain then tagBefore = tagBefore + 1 end
          -- (S11 review SF1) a giver standing in the zone always has a Where when the zone has a named place
          if tab == "take" and r.at then
            whereRows = whereRows + 1
            local named = false
            for _, h in ipairs(NS.Model.hubs(k, env.side)) do if h.named then named = true end end
            if named and (r.where == nil or r.where == "") then noWhere[#noWhere + 1] = k .. ": " .. r.name end
          end
        end
      end
      H.forget(k)
    end
  end
end
local function some(l) return table.concat(l, "; ", 1, math.min(#l, 3)) end
eq(#twice, 0, "no list of " .. zonesSwept .. " zones shows two quests alike (" .. some(twice) .. ")")
eq(#bare, 0, "a name two rows of one list share is never bare (" .. some(bare) .. ")")
eq(#lonely, 0, "a quest alone with its name in its list carries no tag (" .. some(lonely) .. ")")
eq(#noWhere, 0, "every quest to take whose giver stands in a zone with a named place says Where (" .. whereRows
  .. " rows; " .. some(noWhere) .. ")")
ok(tagSeen > 0, "same-named quests show their tag (" .. tagSeen .. " rows)")
measured = measured .. (" (tags on the quest tabs, every zone: %d, was %d tagged against the whole data)"):format(tagSeen, tagBefore)
do
  -- the rule's own check: rows alike with no tag the data can give are told apart by the quest's number
  local st = stateAt("m1413")
  local before = H.model(st, env, "take").rows
  if ok(#before >= 2, "The Barrens: two quests to take") then
    local realTag, realDistinct = NS.Model.taggedName, NS.Model.distinct
    NS.Model.taggedName = function() return "Same Name", "Same Name", nil end
    NS.Model.distinct = function() return {}, {} end
    H.forget()
    local rows = H.model(st, env, "take").rows
    NS.Model.taggedName, NS.Model.distinct = realTag, realDistinct
    local seen, dup = {}, false
    for _, r in ipairs(rows) do
      local key = r.name .. "|" .. tostring(r.from)
      if seen[key] then dup = true end
      seen[key] = true
    end
    ok(not dup, "names made alike on purpose are told apart in the list")
    H.forget()
  end
end

-- 5. row fields, column keys, "~" ------------------------------------------------------------------------------------
do
  local st = stateAt("m1413")
  local WANT = {
    take = "mark,name,chain,from,where,rep,xp,money", have = "mark,name,chain,needs,next,xp,money",
    item = "name,type,source,sell", gath = "name,type,needs,where", prof = "prof,what,name,level,owned,from",
    place = "name,type,what", notyet = "mark,name,why,from,where", never = "mark,name,why,from,where",
    done = "mark,name,chain,note,from,where",
  }
  local KIND_OF = { mark = "icon", name = "link", chain = "chip", level = "number", xp = "number", money = "money", sell = "money" }
  for tab, want in pairs(WANT) do
    if tab ~= "item" and tab ~= "gath" and tab ~= "prof" and tab ~= "place" then
      eq(table.concat(H.KEYS[tab] or {}, ","), want, "KEYS." .. tab .. " names the columns' keys (notes/hub.md 3.3.4)")
    end
    local keys, shaped = {}, true
    for i, c in ipairs(H.columns(tab)) do
      keys[i] = c.key
      if type(c.title) ~= "string" or c.sortable ~= false or not (c.width or (c.min and c.flex)) then shaped = false end
      if c.kind ~= (KIND_OF[c.key] or "text") then shaped = false end
    end
    eq(table.concat(keys, ","), want, "the " .. tab .. " tab's column keys")
    ok(shaped, "the " .. tab .. " tab's columns: a title, the contract's kind, a width, sortable = false")
  end
  for tab, src in pairs({ mob = WPl.CREATURE_COLUMNS, npc = WPl.PEOPLE_COLUMNS }) do
    local cols = H.columns(tab)
    local keys, srcKeys, off = {}, {}, true
    for i, c in ipairs(cols) do keys[i] = c.key if c.sortable ~= false or c == src[i] then off = false end end
    for i, c in ipairs(src) do srcKeys[i] = c.key end
    if tab == "npc" then srcKeys[#srcKeys + 1] = "where" end
    eq(table.concat(keys, ","), table.concat(srcKeys, ","), tab .. ": WikiPlace's own columns (npc: and \"where\")")
    ok(cols ~= src and off, tab .. ": copies, every one sortable = false")
    local pageSorts = true
    for _, c in ipairs(src) do if c.sortable == false then pageSorts = false end end
    ok(pageSorts, tab .. ": the page's own columns still sort")
  end
  local npcCols = {}
  for _, c in ipairs(H.columns("npc")) do npcCols[#npcCols + 1] = c.title end
  ok(not table.concat(npcCols, ","):find("For you", 1, true), "NPCs: no \"For you\" column (M1-062-D1, its recommended answer)")

  local function rowsOk(tab, kind, extra)
    local m = modelReady(st, tab)
    local good, bad = 0, nil
    for _, r in ipairs(m.rows) do
      local fine = r.kind == kind and type(r.name) == "string" and r.name ~= "" and r.id ~= nil
        and (r.link == nil or (type(r.link) == "table" and type(r.link.kind) == "string"))
        and (r.at == nil or (r.at.zone == "m1413" and type(r.at.points) == "table" and #r.at.points > 0
          and type(r.at.points[1][1]) == "number"))
      if fine and extra then fine = extra(r) end
      if fine then good = good + 1 elseif not bad then bad = r end
    end
    eq(good, #m.rows, tab .. ": every row has the contract's fields (first bad: " .. tostring(bad and bad.name) .. ")")
    return m
  end
  local MARKS = { take = true, turnin = true, progress = true }
  local COLOURS = { yellow = true, orange = true, blue = true, green = true, grey = true, red = true }
  local m = rowsOk("take", "quest", function(r)
    return MARKS[r.mark] and (r.colour == nil or COLOURS[r.colour]) and r.link.kind == "quest" and r.link.id == r.id
      and (r.chain == nil or (type(r.chain.at) == "number" and type(r.chain.of) == "number"))
      and (r.xp == nil or type(r.xp) == "number") and (r.money == nil or type(r.money) == "number")
  end)
  local chains, froms, wheres, ats = 0, 0, 0, 0
  for _, r in ipairs(m.rows) do
    if r.chain then chains = chains + 1 end
    if r.from then froms = froms + 1 end
    if r.where then wheres = wheres + 1 end
    if r.at then ats = ats + 1 end
  end
  ok(chains > 0 and froms > 0 and wheres > 0 and ats > 0, "take rows carry chains, givers, areas and a place on the map ("
    .. chains .. ", " .. froms .. ", " .. wheres .. ", " .. ats .. ")")
  rowsOk("have", "quest")
  local mob = rowsOk("mob", "creature", function(r) return r.link.kind == "creature" and r.link.id == r.id end)
  local withAt = 0
  for _, r in ipairs(mob.rows) do if r.at then withAt = withAt + 1 end end
  ok(withAt > #mob.rows / 2, "monsters carry their spawn points for the map (" .. withAt .. " of " .. #mob.rows .. ")")
  local npc = rowsOk("npc", "creature")
  -- one sort when copied: monsters by level then name, NPCs by name; an NPC's Where is the hub at its first spawn
  ok(mobOrdered(mob.rows) and #mob.rows > 1, "Monsters: by level, then name; the other side's people after")
  local lv1 = mob.rows[1].minLevel
  local lvN
  for _, r in ipairs(mob.rows) do if not r.theirs then lvN = r.minLevel end end
  ok(lv1 == nil or lvN == nil or lv1 <= lvN, "Monsters: the lowest level first (" .. tostring(lv1) .. " .. " .. tostring(lvN) .. ")")
  local sorted = true
  for i = 2, #npc.rows do if tostring(npc.rows[i].name) < tostring(npc.rows[i - 1].name) then sorted = false end end
  ok(sorted and #npc.rows > 1, "NPCs: by name")
  local wheres2, whereOk = 0, true
  for _, r in ipairs(npc.rows) do
    if r.where then
      wheres2 = wheres2 + 1
      local p = r.at and r.at.points[1]
      if not p or r.where ~= NS.DB.hubName(1413, p[1], p[2]) then whereOk = false end
    end
  end
  ok(wheres2 > #npc.rows / 3 and whereOk, "NPCs: Where is the quest hub at the first spawn (" .. wheres2 .. " of " .. #npc.rows .. ")")
  local g = rowsOk("gath", "node")
  local tilde, skills = 0, 0
  for _, r in ipairs(g.rows) do
    if r.needs then skills = skills + 1 if r.needs:find("~ %d") then tilde = tilde + 1 end end
  end
  ok(skills > 0 and tilde == skills, "gathering skills keep their \"~\" (" .. tilde .. " of " .. skills .. ")")
  rowsOk("place", "place")
  -- XP estimates keep their "~"; the monster levels are the page's own words
  local xpCol, est, estOk = H.columns("take")[7], 0, true
  for _, tab in ipairs({ "take", "have" }) do
    for _, r in ipairs(H.model(st, env, tab).rows) do
      if r.xpEst and (r.xp or 0) > 0 then
        est = est + 1
        if not xpCol.text(r):find("^~ ") then estOk = false end
      end
    end
  end
  ok(estOk, "an XP that is an estimate is written with \"~\" (" .. est .. " rows)")
  eq(xpCol.text({ xp = 1234 }), "1,234 xp", "XP is drawn as it reads: \"1,234 xp\"")
  eq(xpCol.text({ xp = 1234, xpEst = true }), "~ 1,234 xp", "an estimated XP: \"~ 1,234 xp\"")
  eq(xpCol.text({}), "", "no XP: nothing written")
  eq(xpCol.text({ quest = { repReward = { { 76, 250 } } } }), "reputation", "no XP but reputation: \"reputation\"")
  eq(xpCol.text({ xp = 0, quest = { repReward = { { 76, -25 } } } }), "", "no XP and a reputation loss: nothing written")
  -- a real quest of the data that gives reputation and no XP: its row says so
  local repRow
  for _, k in ipairs(KoboldDB.zones()) do
    local z = KoboldDB.zone(k)
    if z and z.kind == "zone" then
      for _, r in ipairs(H.model(stateAt(k), env, "take").rows) do
        if (r.xp or 0) <= 0 and r.xpText == "reputation" then repRow = r break end
      end
      H.forget(k)
    end
    if repRow then break end
  end
  ok(repRow ~= nil, "a quest to take that gives reputation and no XP reads \"reputation\" (" .. tostring(repRow and repRow.id) .. ")")
  -- the widths: the quest's name gets the room, From and Where are cut first (the mock-up)
  local tc = H.columns("take")
  ok(tc[2].flex > tc[4].flex + tc[5].flex and tc[2].min > tc[4].min, "the take tab: the name has the room, From is cut first")
  local tr = H.model(st, env, "take").rows[1]
  ok(tr and tr.xpText == xpCol.text(tr) and (tr.xp == nil or tr.xpText:find(" xp$")), "a row carries its XP words, xpText ("
    .. tostring(tr and tr.xpText) .. ")")
  local lvCol = H.columns("mob")[2]
  local same = true
  for _, r in ipairs(mob.rows) do if lvCol.text(r) ~= WPl.creLevel(r) and not (WPl.creLevel(r) == nil) then same = false end end
  ok(same, "monster levels: the page's own words (seen in Forever, else listed)")
  ok(#H.model(st, env, "take").rows > 0 and NS.WikiList.cell(H.columns("take")[2], H.model(st, env, "take").rows[1]) ~= "",
    "a take row's name is a cell the list widget can read")
end

-- 6. work: nothing for a tab not shown; one slice a step; the worst zone ------------------------------------------
do
  H.forget()
  PD.reset()
  local st = stateAt("m1413")
  local m0 = H.model(st, env, "take")
  ok(tabOf(m0, "gath").n == nil and tabOf(m0, "place").n == nil and tabOf(m0, "mob").n == nil,
    "the take tab shown: the other tabs not counted yet")
  -- the other tabs' counts, a slice a step, in this order: gathering, places (its area, its towns, its rows), the
  -- creature scan
  -- (M1-091) first the never list's scan (its count), a slice of QSLICE quests a step
  local keys = {}
  for _ = 1, 60 do
    local w0 = H.waiting()
    local k = w0 and w0.key or "-"
    if keys[#keys] ~= k then keys[#keys + 1] = k end
    if k == "creatures" or k == "-" then break end
    H.step()
  end
  eq(table.concat(keys, ","), "scan,gath,areas,towns,place,creatures", "the background count's order")
  m0 = H.model(st, env, "take")
  ok(tabOf(m0, "gath").n ~= nil and tabOf(m0, "place").n ~= nil, "gathering and places counted, one step each")
  -- the shown tab's own work goes first: Monsters shown, its scan waits; a zone change drops it
  local m = H.model(st, env, "mob")
  ok(m.ready == false and m.wait == H.WAIT.mob and #m.rows == 0, "monsters not read yet: not ready, the wait line")
  ok(tabOf(m, "mob").n == nil and tabOf(m, "mob").ready == false, "while still counting the Monsters tab has no count")
  local w = H.waiting()
  ok(w and w.zone == "m1413" and w.key == "creatures", "the shown tab's work waits")
  H.step()
  local scan0 = PD.scan(1413)
  local pos0 = scan0.pos
  local other = stateAt("m1411")
  H.model(other, env, "take")
  local w2 = H.waiting()
  ok(w2 and w2.zone == "m1411", "another zone shown: its work, not the last zone's (" .. tostring(w2 and w2.zone) .. ")")
  for _ = 1, 3 do H.step() end
  eq(PD.scan(1413).pos, pos0, "a zone no longer shown: its creature scan is not stepped again")
  -- back to The Barrens on the take tab: its creature work goes on in the background, from where it was
  H.model(st, env, "take")
  w = H.waiting()
  ok(w and w.zone == "m1413" and w.key == "creatures", "shown again: the count goes on (" .. tostring(w and w.key) .. ")")
  H.model(st, env, "mob")
  -- each step: at most one slice of the scan (PD.SLICE records) or of the copy (H.SLICE rows)
  local scan = PD.scan(1413)
  local realStep = scan.step
  local biggest = 0
  scan.step = function()
    local before = scan.pos
    local r = realStep()
    if scan.pos - before > biggest then biggest = scan.pos - before end
    return r
  end
  local n = 0
  local zc
  while true do
    local more2 = H.step()
    n = n + 1
    if not more2 or n > 1000 then break end
  end
  scan.step = realStep
  ok(biggest > 0 and biggest <= PD.SLICE, "a step reads at most one slice of the zone's creatures (" .. biggest .. ")")
  local rows = #scan.rows
  local records = 0
  for _ in pairs(KoboldDB.raw.quests.npcs) do records = records + 1 end
  ok(records > PD.SLICE and n >= math.ceil(records / PD.SLICE) + math.ceil(rows / H.SLICE),
    "the work took one step a slice (" .. n .. " steps for " .. records .. " records and " .. rows .. " rows)")
  m = H.model(st, env, "mob")
  ok(m.ready and m.wait == nil and #m.rows > 0, "after the steps the monsters are there")
  local npc = H.model(st, env, "npc")
  ok(npc.ready and #npc.rows > 0, "the NPCs came with the same reading")
  ok(H.step() == false, "nothing waits once read (the stub job counts nothing)")
  local mt = H.model(st, env, "take")
  local six = true
  for _, t in ipairs(mt.tabs) do
    if t.key ~= "item" and t.key ~= "prof" and t.n == nil then six = false end
  end
  ok(six and tabOf(mt, "item").n == nil, "after a drain every tab but the stub job's two has its count")

  -- the worst zone of the shipped data: every zone's monster tab read from cold. The checks COUNT the work (a wall
  -- clock check failed at random on a loaded machine): each creature step reads at most PD.SLICE records of the scan,
  -- the zone's creature work takes at least one step a slice of the records and of the rows copied, and gathering,
  -- the area pass, the towns and the places are one step each. The wall clock is printed only.
  local worst = { ms = 0 }
  local slowest = { ms = 0 }
  areasMs = 0
  local unsortedAt, scanUnsorted
  local records = 0
  for _ in pairs(KoboldDB.raw.quests.npcs) do records = records + 1 end
  local realScan = PD.scan
  local scanMost = 0
  PD.scan = function(map)
    local S = realScan(map)
    if type(S) == "table" and not S.counted then
      local inner = S.step
      S.counted = true
      S.step = function(...)
        local before = S.pos
        local a, b = inner(...)
        if S.pos - before > scanMost then scanMost = S.pos - before end
        return a, b
      end
    end
    return S
  end
  local fewSteps, notOnce = {}, {}
  for _, k in ipairs(KoboldDB.zones()) do
    local z = KoboldDB.zone(k)
    if z and type(z.map) == "number" and not PD.WORLD[z.map] then
      H.forget()
      PD.reset()
      local s = stateAt(k)
      H.model(s, env, "mob")
      -- counted per kind of step; timed (information only) per kind, the area index's one pass apart
      local steps, longest = 0, 0
      local kinds = {}
      for _ = 1, 10000 do
        local wk = H.waiting()
        if not wk then break end
        local a0 = os.clock()
        H.step()
        local d = (os.clock() - a0) * 1000
        steps = steps + 1
        kinds[wk.key] = (kinds[wk.key] or 0) + 1
        if wk.key == "areas" then
          if d > areasMs then areasMs = d end
        elseif d > longest then longest = d end
      end
      local copied = #H.model(s, env, "mob").rows + #H.model(s, env, "npc").rows
      local need = math.ceil(records / PD.SLICE) + math.ceil(copied / H.SLICE)
      if steps == 0 then
        -- a place the Compendium hides: no work at all
      elseif (kinds.creatures or 0) < need then fewSteps[#fewSteps + 1] = z.name .. " " .. (kinds.creatures or 0) .. " < " .. need end
      for _, key in ipairs({ "gath", "areas", "towns", "place" }) do
        if steps > 0 and kinds[key] ~= 1 then notOnce[#notOnce + 1] = z.name .. " " .. key .. " " .. tostring(kinds[key]) end
      end
      local mm = H.model(s, env, "mob")
      if not mobOrdered(mm.rows) and not unsortedAt then unsortedAt = z.name end
      if not scanUnsorted then
        local sr = PD.scan(z.map).rows or {}
        for i = 2, #sr do
          local a1, b1 = tonumber(sr[i - 1].minLevel), tonumber(sr[i].minLevel)
          if not sr[i].person and not sr[i - 1].person and a1 and b1 and a1 > b1 then scanUnsorted = z.name break end
        end
      end
      local total = #mm.rows + #H.model(s, env, "npc").rows
      if total > (worst.rows or -1) then worst = { key = k, name = z.name, rows = total, steps = steps, ms = longest } end
      if longest > slowest.ms then slowest = { key = k, name = z.name, rows = total, steps = steps, ms = longest } end
    end
  end
  PD.scan = realScan
  ok(scanMost > 0 and scanMost <= PD.SLICE, "every zone: a creature step reads at most PD.SLICE records of the scan ("
    .. scanMost .. " of " .. PD.SLICE .. ")")
  ok(#fewSteps == 0, "every zone: the creature work takes a step a slice of the records and of the rows, never whole ("
    .. table.concat(fewSteps, "; ") .. ")")
  ok(#notOnce == 0, "every zone: gathering, the area pass, the towns and the places one step each ("
    .. table.concat(notOnce, "; ") .. ")")
  ok(unsortedAt == nil, "every zone's Monsters: by level, then name (" .. tostring(unsortedAt) .. ")")
  -- the page's scan comes in level order today (scanUnsorted: none); the shelf sorts once anyway: a scan read in the
  -- reverse order still gives monsters by level then name, NPCs by name
  do
    H.forget()
    local sc = PD.scanNow(1413) or PD.scan(1413)
    local rows = sc.rows
    local n = #rows
    for i = 1, math.floor(n / 2) do rows[i], rows[n - i + 1] = rows[n - i + 1], rows[i] end
    local s2 = stateAt("m1413")
    H.model(s2, env, "mob")
    drain()
    local mr, nr = H.model(s2, env, "mob").rows, H.model(s2, env, "npc").rows
    for i = 1, math.floor(n / 2) do rows[i], rows[n - i + 1] = rows[n - i + 1], rows[i] end
    local okM, okN = #mr > 1 and mobOrdered(mr), #nr > 1
    for i = 2, #nr do if H.byName(nr[i], nr[i - 1]) then okN = false end end
    ok(okM and okN, "a scan in another order: still monsters by level then name, NPCs by name (the scan's own: "
      .. tostring(scanUnsorted or "in level order") .. ")")
    H.forget()
  end
  measured = measured .. (" (wall clock, information only: worst zone %s: %d creatures, %d steps, longest step %.1f ms; slowest step anywhere %.1f ms in %s)")
    :format(worst.name, worst.rows, worst.steps, worst.ms, slowest.ms, slowest.name)
    .. (" (area index slice %.1f ms)"):format(areasMs)
  H.forget()
end

-- 7. items and professions ---------------------------------------------------------------------------------------
do
  local st = stateAt("m1413")
  for _, tab in ipairs({ "item", "prof" }) do
    local m = H.model(st, env, tab)
    ok(m.ready == false and type(m.wait) == "string" and m.wait ~= "" and #m.rows == 0,
      tab .. " while HubZoneJob is a stub: not ready, a wait line (" .. tostring(m.wait) .. ")")
    ok(tabOf(m, tab).ready == false and tabOf(m, tab).n == nil, tab .. ": the tab has no count yet")
    eq(m.tab, tab, tab .. ": the tab asked for")
  end
  drain()
  ok(H.waiting() == nil and tabOf(H.model(st, env, "item"), "item").n == nil, "a stub job: nothing to step, no count")
  -- a real job (S08's shape): stepped, then its rows
  local left = 3
  local kept = {}
  NS.HubZoneJob = { start = function(map)
    if kept[map] then return kept[map] end
    local j = { map = map, ready = false, done = 0, total = 3, items = {}, profs = {} }
    function j.step()
      left = left - 1
      j.done = j.done + 1
      if left <= 0 then
        j.ready = true
        j.items = { { id = 4306, kind = "item", link = { kind = "item", id = 4306 }, name = "Silk Cloth", type = "Cloth", source = "drops here", sell = 150 } }
        j.profs = { { id = 2, kind = "recipe", link = { kind = "item", id = 2 }, prof = "Tailoring", what = "Recipe sold", name = "Pattern", level = 100, owned = "no", from = "a vendor", tone = "red" } }
        return false
      end
      return true
    end
    function j.cancel() end
    kept[map] = j
    return j
  end }
  H.forget()
  local m = H.model(st, env, "item")
  ok(m.ready == false and m.wait == H.WAIT.itemWork, "a real job still working: its own wait line")
  drain()
  m = H.model(st, env, "item")
  ok(m.ready and #m.rows == 1 and m.rows[1].name == "Silk Cloth", "the job's items once it is ready")
  local p = H.model(st, env, "prof")
  ok(p.ready and #p.rows == 1 and p.rows[1].tone == "red" and tabOf(p, "item").n == 1, "the job's profession lines, and both counts")
  -- no zone job at all: the same not-ready answer
  NS.HubZoneJob = nil
  H.forget()
  m = H.model(st, env, "prof")
  drain()
  m = H.model(st, env, "prof")
  ok(m.ready == false and m.wait == H.WAIT.prof and H.waiting() == nil, "no HubZoneJob: not ready, the wait line, nothing to step")
  NS.HubZoneJob = realJob
  H.forget()

  -- the real zone job (S08), when it is built: The Barrens stepped through the shelf, one bounded slice a step
  if type(realJob) == "table" and not realJob.STUB and type(realJob.start) == "function" then
    if type(realJob.reset) == "function" then realJob.reset() end
    m = H.model(st, env, "item")
    ok(m.ready == false and m.wait == H.WAIT.itemWork and tabOf(m, "item").n == nil, "the real job working: not ready, its wait line")
    local w = H.waiting()
    ok(w and w.key == "job", "the job is the shown tab's work")
    -- drained on a FAKE clock handed to the job (every look moves it FAKE_STEP ms on; no wall clock in a check): each
    -- step stops at its first look past HubZoneJob.SLICE_MS, and reads at most its slice of creatures and of rows
    local job = realJob.start(1413)
    local FAKE_STEP = 0.25
    local fk = { t = 0, looks = 0 }
    realJob.setClock(function() fk.looks = fk.looks + 1 fk.t = fk.t + FAKE_STEP return fk.t end)
    local steps, longest, mostLooks, maxRead, maxRows, jobSteps = 0, 0, 0, 0, 0, 0
    local lastDone, lastRows = job.done, #(job.all or {})
    for _ = 1, 100000 do
      local isJob = (H.waiting() or {}).key == "job"
      local l0 = fk.looks
      local a = os.clock()
      local more, did = H.step()
      local d = (os.clock() - a) * 1000
      if d > longest then longest = d end
      if did then steps = steps + 1 end
      if isJob then jobSteps = jobSteps + 1 end
      if fk.looks - l0 > mostLooks then mostLooks = fk.looks - l0 end
      if job.done - lastDone > maxRead then maxRead = job.done - lastDone end
      local nr = #(job.all or {})
      if nr - lastRows > maxRows then maxRows = nr - lastRows end
      lastDone, lastRows = job.done, nr
      if not more then break end
    end
    realJob.setClock(nil)
    m = H.model(st, env, "item")
    ok(m.ready and job.ready and #m.rows == #job.items and #m.rows > 0, "Items: the job's rows once ready (" .. #m.rows .. ")")
    local maxLooks = realJob.SLICE_MS / FAKE_STEP + 2
    ok(jobSteps >= 3 and mostLooks <= maxLooks and maxRead <= realJob.SLICE and maxRows <= realJob.ROW_SLICE,
      ("the job's steps through the shelf stay bounded, on the fake clock (%d job steps, never whole; at most %d looks a step"
      .. " of %d allowed; at most %d creatures of %d, %d rows of %d)"):format(jobSteps, mostLooks, maxLooks, maxRead,
      realJob.SLICE, maxRows, realJob.ROW_SLICE))
    -- the cut list: drops here, one row a vendor, the note line under it
    eq(m.note, job.note, "Items: the job's note is the model's note (" .. tostring(m.note) .. ")")
    ok(type(m.note) == "string" and m.note ~= "", "The Barrens: a note line under the Items list")
    local vendors, vOk = 0, true
    for _, r in ipairs(m.rows) do
      if r.vendor then
        vendors = vendors + 1
        if r.kind ~= "creature" or H.columns("item")[4].text(r) ~= "" or r.link.kind ~= "creature" then vOk = false end
      end
    end
    ok(vendors > 0 and vOk, "Items: a vendor is one row, the creature's link, no price written (" .. vendors .. ")")
    -- every tab counted after a drain begun on the take tab (MF1)
    H.forget()
    if type(realJob.reset) == "function" then realJob.reset() end
    PD.reset()
    H.model(st, env, "take")
    drain(100000)
    local mt, all = H.model(st, env, "take"), true
    for _, t in ipairs(mt.tabs) do if t.n == nil or not t.ready then all = false end end
    ok(all and #mt.tabs == 8, "after a drain from the take tab all eight tabs have their count")
    eq(tabOf(mt, "item").n, #realJob.start(1413).items, "the Items count is the job's cut list")
    eq(tabOf(mt, "mob").n, #H.model(st, env, "mob").rows, "the Monsters count is its rows")
    m = H.model(st, env, "item")
    measured = measured .. (" (zone job, The Barrens: %d steps, longest %.1f ms on the wall clock, information only, %d items)")
      :format(steps, longest, #m.rows)
    local p = H.model(st, env, "prof")
    eq(#p.rows, #job.profs, "Professions: the job's rows")
    eq(tabOf(p, "item").n, #job.items, "the Items tab counts the job's items")
    local cols = H.columns("prof")
    local lvOk, ownOk, tones = true, true, 0
    local lacking = setmetatable({ skill = {}, skillAll = true }, { __index = env })
    for _, r in ipairs(H.model(st, lacking, "prof").rows) do if r.tone == "red" then tones = tones + 1 end end
    for _, r in ipairs(p.rows) do
      if r.levelText and cols[4].text(r) ~= r.levelText then lvOk = false end
      if r.kind == "recipe" and r.owned == nil and cols[5].text(r) ~= H.NO_DATA then ownOk = false end
    end
    ok(lvOk, "a profession line's level is its levelText (the \"~\" kept)")
    ok(ownOk, "Owned with no answer from the game: \"no data yet\"")
    ok(tones > 0, "HubZoneJob.apply ran: with no profession every recipe and node line is red (" .. tones .. ")")
    local sellCol, saleOk = H.columns("item")[4], true
    for _, r in ipairs(m.rows) do
      if r.sell == nil and r.noSale and sellCol.text(r) ~= H.NO_SALE then saleOk = false end
      if type(r.sell) == "number" and sellCol.text(r) ~= NS.WikiList.money(r.sell) then saleOk = false end
    end
    ok(saleOk, "Sells for: the price, or \"no sale\"")
    eq(sellCol.text({ noSale = true }), H.NO_SALE, "Sells for: an item the game buys for nothing says \"no sale\"")
    eq(sellCol.text({}), "", "Sells for: no price known, nothing written")
    eq(cols[5].text({ kind = "recipe", owned = true }) .. cols[5].text({ kind = "recipe", owned = false }), "YesNo", "Owned: Yes / No")
  end
  H.forget()
end

-- 8. empty states --------------------------------------------------------------------------------------------------
do
  local m = H.model(State.new({}), env, "take")
  ok(m.zone == nil and #m.rows == 0 and m.empty == H.EMPTY.noZone, "no zone: the empty line says so")
  m = H.model(nil, nil, nil)
  ok(m.tab == "take" and #m.tabs == 8, "no state: the take tab, eight tabs, nothing raised")
  eq(H.model(stateAt("m1413"), env, "nope").tab, "take", "a tab nobody has falls back to \"take\"")
  -- a zone the Compendium hides (a closed raid): nothing listed, the hidden line
  local hiddenKey
  for _, k in ipairs(KoboldDB.zones()) do if PD.hidden(k) then hiddenKey = k break end end
  if ok(hiddenKey ~= nil, "the data has a place the Compendium hides") then
    for _, tab in ipairs({ "take", "have", "mob", "place" }) do
      m = H.model(stateAt(hiddenKey), env, tab)
      ok(#m.rows == 0 and m.empty == H.EMPTY.hidden, hiddenKey .. " " .. tab .. ": nothing, \"" .. tostring(m.empty) .. "\"")
    end
  end
  -- a zone with nothing to take for this character
  if ok(nothingToTake ~= nil, "a zone with nothing to take (" .. tostring(nothingToTake) .. ")") then
    m = H.model(stateAt(nothingToTake), env, "take")
    ok(#m.rows == 0 and m.empty == H.EMPTY.take and tabOf(m, "take").n == 0, "nothing to take: 0, the empty line")
  end
  local st = stateAt("m2524")
  -- one slice of work: step answers true for it (the drawing then repaints when it turns false), then false
  H.forget()
  PD.scanNow(2524)
  m = H.model(st, env, "mob")
  ok(m.ready == false, "Darkspear Islands, scan read: the copy is one slice still to do")
  local a, b = H.step()
  ok(a == true and b == true and H.model(st, env, "mob").ready, "a single slice: step() answers true, and the tab is ready")
  drain()
  local c = H.step()
  ok(c == false, "then nothing is left: false")
  m = modelReady(st, "mob")
  ok(m.ready and #m.rows == 0 and m.empty == H.EMPTY.mob and tabOf(m, "mob").n == 0, "no monsters: ready, 0, the empty line")
  -- a giver with nothing on this tab: the empty line names the giver
  local st2 = stateAt("m1413")
  local marks = View.markers("m1413", env)
  local held = {}
  for _, r in ipairs(sectionRows("m1413", "log")) do held[r.id] = true end
  local mk
  for _, x in ipairs(marks) do
    local any = false
    for _, id in ipairs(x.ids or {}) do if held[id] then any = true end end
    if not any and x.name then mk = x break end
  end
  if ok(mk ~= nil, "The Barrens has a giver none of whose quests the character holds") then
    st2:filterMarker(mk)
    local mh = H.model(st2, env, "have")
    ok(#mh.rows == 0 and mh.empty == H.EMPTY.haveOf:format(st2.filterName),
      "a giver none of whose quests you hold: the line names the giver (" .. tostring(mh.empty) .. ")")
  end
  -- not in the game yet: the shelf follows the one rule (Model.notInGameHidden, env.showNotInGame), as the map's
  -- marks do, in both states
  do
    local envOff = setmetatable({ showNotInGame = false }, { __index = env })
    local envOn = setmetatable({ showNotInGame = true }, { __index = env })
    local found
    for _, k in ipairs(KoboldDB.zones()) do
      local z = KoboldDB.zone(k)
      if z and z.kind == "zone" then
        for _, r in ipairs(View.rows(k, envOn, {})) do
          if r.key == "take" then
            for _, q in ipairs(r.rows or {}) do if NS.Model.notInGame(q.id) then found = k end end
          end
        end
      end
      if found then break end
    end
    if ok(found ~= nil, "a zone offers a quest not in the game yet (" .. tostring(found) .. ")") then
      for _, E in ipairs({ { envOff, "off" }, { envOn, "on" } }) do
        local e, word = E[1], E[2]
        H.forget()
        local rows = H.model(stateAt(found), e, "take").rows
        local viewIds = {}
        for _, s in ipairs(View.rows(found, e, {})) do
          if s.key == "take" then for _, q in ipairs(s.rows) do viewIds[q.id] = true end end
        end
        ok(sameSet(setOf(rows), viewIds), "showNotInGame " .. word .. ": You can take is View's take section")
        local marked = {}
        for _, x in ipairs(View.markers(found, e)) do for _, id in ipairs(x.ids or {}) do marked[id] = true end end
        local agree, nig = true, 0
        for _, r in ipairs(rows) do
          if NS.Model.notInGame(r.id) then nig = nig + 1 end
          if r.at and not marked[r.id] then agree = false end
        end
        local missing = 0
        for id in pairs(marked) do
          if NS.Model.notInGame(id) and viewIds[id] == nil then
            local inTake = false
            for _, s in ipairs(View.rows(found, e, {})) do
              for _, q in ipairs(s.rows or {}) do if q.id == id and s.key ~= "take" then inTake = true end end
            end
            if not inTake then missing = missing + 1 end
          end
        end
        ok(agree and missing == 0, "showNotInGame " .. word .. ": every placed take row has its mark on the map, and no mark "
          .. "of a not-in-game quest lacks its row")
        if word == "off" then eq(nig, 0, "showNotInGame off: no quest not in the game yet")
        else ok(nig > 0, "showNotInGame on: the quests not in the game yet are offered (" .. nig .. ")") end
      end
      H.forget()
    end
  end
  -- every zone: no place the Compendium leaves out (a closed raid) and no name twice on the Places tab
  do
    local hiddenNames = WPl.hiddenPlaceNames()
    local bad, twice2, zonesP = {}, {}, 0
    for _, k in ipairs(KoboldDB.zones()) do
      local z = KoboldDB.zone(k)
      if z and type(z.map) == "number" and not PD.WORLD[z.map] and not PD.hidden(k) then
        zonesP = zonesP + 1
        local seen = {}
        for _, r in ipairs(H.model(stateAt(k), env, "place").rows) do
          if hiddenNames[r.name] and not r.door then bad[#bad + 1] = z.name .. ": " .. r.name end
          if seen[r.name] then twice2[#twice2 + 1] = z.name .. ": " .. r.name end
          seen[r.name] = true
        end
        H.forget(k)
      end
    end
    ok(next(hiddenNames) ~= nil, "the Compendium leaves places out (their names read from its lists)")
    eq(#bad, 0, "no zone's Places names a place left out, over " .. zonesP .. " zones (" .. table.concat(bad, "; ") .. ")")
    eq(#twice2, 0, "no zone's Places names one place twice (" .. table.concat(twice2, "; ") .. ")")
  end
  for _, tab in ipairs(H.TABS) do
    ok(type(H.EMPTY[tab]) == "string" and H.EMPTY[tab] ~= "", "every tab has an empty line (" .. tab .. ")")
  end
end

-- 9. Bosses (S26, ticket M1-077): a dungeon's or open raid's boss list is the first tab, under the map ---------------
do
  local WDg, Dg, Hub = NS.WikiDungeon, NS.Dungeon, NS.Hub
  H.forget()
  H.resetTabs()
  Hub.reset()
  local function keysOf(m) local o = {} for i, tb in ipairs(m.tabs) do o[i] = tb.key end return table.concat(o, ",") end
  local function nameText(m, r) return m.columns[1].text(r) end
  -- the page's own Bosses table, for the same dungeon (WikiDungeon.gather: Place column = placeText)
  local function pageBosses(key)
    local d = WDg.gather(key, { now = true })
    return d and d.bosses or {}
  end
  local function strip(s) return type(s) == "string" and (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or s end
  -- The Deadmines, as the shelf asks (with the hub's own tab): Bosses, first, chosen, 8 rows numbered 1 to 8
  local st = stateAt("m291")
  local m = H.model(st, env, Hub.tab())
  eq(keysOf(m), "boss,take,have,mob,npc,item,gath,prof,place", "The Deadmines: nine tabs, Bosses first")
  eq(m.tab, "boss", "entering a dungeon shows its Bosses tab (the hub's tab was " .. tostring(Hub.tab()) .. ")")
  eq(Hub.tab(), "take", "... and the hub's own tab is not changed")
  ok(m.tabs[1].label == "Bosses" and m.tabs[1].n == 8 and m.tabs[1].ready == true, "the tab reads \"Bosses 8\"")
  eq(table.concat(H.KEYS.boss, ","), "name,where,quests", "the boss tab's column keys (the plan's)")
  local cols = {}
  for i, c in ipairs(m.columns) do cols[i] = c.key .. ":" .. tostring(c.kind) .. ":" .. tostring(c.sortable) end
  eq(table.concat(cols, " "), "name:link:false where:text:false quests:text:false", "its columns: kinds, nothing sorts")
  local page = pageBosses("m291")
  local numbers = Dg.bossNumbers("m291")
  local bad, keys, dup = {}, {}, {}
  for i, r in ipairs(m.rows) do
    local p = page[i]
    if not (p and p.name == r.name and p.order == r.order and r.order == i) then bad[#bad + 1] = "order " .. tostring(r.name) end
    if not (p and strip(p.place) == r.where) then bad[#bad + 1] = "where " .. tostring(r.name) .. ": " .. tostring(r.where) .. " / " .. tostring(p and p.place) end
    if numbers[r.encounter] ~= r.order then bad[#bad + 1] = "map number " .. tostring(r.name) end
    if nameText(m, r) ~= r.order .. ". " .. r.name then bad[#bad + 1] = "text " .. tostring(nameText(m, r)) end
    if keys[r.key] then dup[#dup + 1] = r.key end
    keys[r.key] = true
    if not (r.id == r.key and type(r.key) == "string") then bad[#bad + 1] = "key " .. tostring(r.name) end
  end
  ok(#bad == 0, "The Deadmines: each row is the dungeon page's boss (its number, its Place words) and its number is the "
    .. "map mark's (Dungeon.bossNumbers): " .. table.concat(bad, "; "))
  eq(#dup, 0, "every boss row has its own key")
  eq(nameText(m, m.rows[1]), "1. Rhahk'Zor", "a row's first cell: the number and the name in one text")
  eq(m.rows[8].name .. " | " .. m.rows[8].where .. " | " .. m.rows[8].quests,
    "Edwin VanCleef | floor 2 F | The Defias Brotherhood", "VanCleef: floor 2 (EG Link's place), his quest named")
  ok(m.rows[3].where:sub(1, 2) == "~ ", "a place only the original game's data gives keeps its \"~\" (" .. m.rows[3].name .. ": " .. m.rows[3].where .. ")")
  local r1 = m.rows[1]
  ok(r1.kind == "creature" and r1.link.kind == "creature" and r1.link.id == r1.npc and r1.npc == 644,
    "a boss whose creature the page's resolver finds is a monster row (the side shows it): Rhahk'Zor 644")
  ok(type(r1.list) == "table" and type(r1.list.floors) == "table" and r1.encounter == 2741 and r1.zone == "m291",
    "... carrying its encounter, its zone and the boss list's row (its floors, for the map's turn)")
  -- the other eight tabs in a dungeon are the zone's own readers, unchanged (Deadmines: 0 to take, monsters inside)
  local mt = H.model(st, env, "have")
  ok(mt.tab == "have" and mt.empty == H.EMPTY.have and #mt.rows == 0 and #mt.tabs == 9,
    "asked for \"have\" by another reader: that tab as before (none of your quests is in The Deadmines)")
  -- the tab the dungeon shows: the player's own press wins (HubShelfData.chose), leaving gives the outdoor tab back
  H.chose("take")
  eq(H.model(st, env, Hub.tab()).tab, "take", "the player presses You can take in the dungeon: it shows")
  Hub.setTab("mob")
  eq(H.model(st, env, Hub.tab()).tab, "mob", "another tab pressed: it shows")
  Hub.setTab("boss")
  eq(H.model(st, env, Hub.tab()).tab, "boss", "Bosses pressed: it shows")
  local out = stateAt("m1413")
  eq(H.model(out, env, Hub.tab()).tab, "take", "leaving with Bosses chosen: the outdoor tab the player had (take)")
  ok(#H.model(out, env, Hub.tab()).tabs == 8, "an outdoor zone: the eight tabs, no Bosses")
  Hub.setTab("npc")
  H.model(out, env, Hub.tab())
  eq(H.model(stateAt("m291"), env, Hub.tab()).tab, "boss", "entering again (from NPCs): Bosses again")
  Hub.setTab("boss")
  H.model(stateAt("m291"), env, Hub.tab())
  eq(H.model(out, env, Hub.tab()).tab, "npc", "and out again: NPCs, the tab the player had outdoors")
  Hub.reset()
  H.resetTabs()
  eq(H.model(stateAt("m291"), env, "place").tab, "place", "a reader asking for one tab (not the hub's) gets that tab")
  -- a raid: open ones have the tab, a closed one has nothing
  m = H.model(stateAt("m248"), env, Hub.tab())
  ok(m.tab == "boss" and m.tabs[1].key == "boss" and #m.rows == 1 and m.rows[1].name == "Onyxia", "Onyxia's Lair (an open raid): Bosses, Onyxia")
  for _, k in ipairs({ "d16597", "d16871" }) do
    m = H.model(stateAt(k), env, Hub.tab())
    ok(m.tabs[1].key == "boss" and #m.rows > 0, KoboldDB.zone(k).name .. " (an open raid): Bosses, " .. #m.rows)
    local nd = 0
    for _, r in ipairs(m.rows) do if r.where == H.NO_DATA then nd = nd + 1 end end
    ok(nd == 0 or nd == #m.rows, "... a place the data lacks reads \"no data yet\", as on its page (" .. nd .. " of " .. #m.rows .. ")")
  end
  local closedN = 0
  for _, k in ipairs(KoboldDB.zones()) do
    local z = KoboldDB.zone(k)
    if z and z.kind == "raid" and PD.hidden(k) then
      closedN = closedN + 1
      m = H.model(stateAt(k), env, Hub.tab())
      ok(#m.tabs == 8 and m.tab == "take" and #m.rows == 0 and m.empty == H.EMPTY.hidden,
        z.name .. " (closed): no Bosses tab, no row, no count")
      ok(H.bossRows(k, env) == nil, z.name .. " (closed): no boss rows, even asked directly")
    end
  end
  ok(closedN >= 6, "the closed raids are checked (" .. closedN .. ")")
  -- (review M2) the gate is the open places' list, not the data having no list: made up, a closed raid given The
  -- Deadmines' boss list still has no rows
  do
    local real = WDg.bossRows
    WDg.bossRows = function(key) if key == "m232" then return real("m291") end return real(key) end
    ok(H.bossRows("m232", env) == nil and H.bossRows("m1413", env) == nil,
      "a closed raid (made up: with a boss list) and an outdoor zone: no boss rows")
    WDg.bossRows = real
  end
  -- every open dungeon and raid: the tab is there exactly when the page has a boss list; its rows the page's
  local open, withList, without, worst, worstAt, slow = 0, 0, {}, 0, "", {}
  local twiceQ, badText = {}, {}
  local numDiff, pageDiff, linkBad, noCreature, allRows = {}, {}, {}, 0, 0
  local pagesOf = {}
  -- the cost from cold COUNTED, not timed (a wall clock check failed at random on a loaded machine): the creature
  -- resolver reads the creature tables in ONE pass for the whole boss list (WikiMap.bossNpcs), never a pass a boss.
  -- The passes are counted by the `pairs` calls over the Quests part's creature table; the wall clock is printed only.
  local npcsT = KoboldDB.raw.quests.npcs
  local realPairs = pairs
  local passes, anyPass = 0, 0
  local function countingPairs(t, ...) if t == npcsT then passes = passes + 1 end return realPairs(t, ...) end
  for _, rec in ipairs(WDg.instances().list) do
    open = open + 1
    local list = WDg.bossRows(rec.key)
    NS.WikiMap.npcOf = {}                                     -- the creature resolver from cold: the worst case
    passes = 0
    _G.pairs = countingPairs
    local a = os.clock()
    local okB, rows = pcall(H.bossRows, rec.key, env)
    local ms = (os.clock() - a) * 1000
    _G.pairs = realPairs
    if not okB then error(rows) end
    if ms > worst then worst, worstAt = ms, rec.name end
    anyPass = math.max(anyPass, passes)
    if passes > 1 then slow[#slow + 1] = rec.name .. " " .. passes .. " passes" end
    H.forget(rec.key)
    m = H.model(stateAt(rec.key), env, Hub.tab())
    pagesOf[rec.key] = pageBosses(rec.key)
    if #list > 0 then
      withList = withList + 1
      ok(m.tabs[1].key == "boss" and m.tabs[1].n == #list and rows and #rows == #list,
        rec.name .. ": Bosses " .. #list .. ", the page's list")
      for _, r in ipairs(rows or {}) do
        for _, f in ipairs({ nameText(m, r), r.where, r.quests }) do
          if type(f) ~= "string" or f:find("nil", 1, true) or f:find("table:", 1, true) then badText[#badText + 1] = rec.name .. ": " .. tostring(f) end
        end
        if r.where == "" then badText[#badText + 1] = rec.name .. " " .. r.name .. ": an empty Place" end
        -- (review SF2) one numbering everywhere: the row's number = its place in the list = the dungeon page's = the
        -- number on our map's mark (Dungeon.bossNumbers)
        allRows = allRows + 1
        local i = nil
        for k, rr in ipairs(rows) do if rr == r then i = k end end
        local p = pagesOf[rec.key][i]
        if not (p and p.name == r.name and p.order == r.order and r.order == i) then pageDiff[#pageDiff + 1] = rec.name .. " " .. r.name end
        if NS.Dungeon.bossNumbers(rec.key)[r.encounter] ~= r.order then numDiff[#numDiff + 1] = rec.name .. " " .. r.name end
        -- (review SF1, SF3) a boss with its creature: a monster row; without: noCreature, its boss page's link, said
        local placeText = m.columns and m.columns[2] and m.columns[2].text and m.columns[2].text(r) or r.where
        if r.npc then
          if not (r.kind == "creature" and r.noCreature == nil and r.link.kind == "creature" and r.link.id == r.npc
            and placeText == r.where) then linkBad[#linkBad + 1] = rec.name .. " " .. r.name end
        else
          noCreature = noCreature + 1
          local vk, venc = WDg.variantOf(r.link.variant)
          if not (r.kind == "boss" and r.noCreature == true and r.link.kind == "dungeon" and r.link.id == rec.key
            and vk == "boss" and venc == r.encounter and placeText == r.where .. H.BOSS_PAGE) then
            linkBad[#linkBad + 1] = rec.name .. " " .. r.name
          end
        end
        local seenQ = {}
        for part in (r.quests .. "; "):gmatch("(.-); ") do
          if part ~= "" and seenQ[part] then twiceQ[#twiceQ + 1] = rec.name .. " " .. r.name .. ": " .. part end
          seenQ[part] = true
        end
      end
    else
      without[#without + 1] = rec.name
      ok(m.tabs[1].key ~= "boss" and #m.tabs == 8, rec.name .. ": no boss list in the data, no Bosses tab")
    end
    H.forget(rec.key)
  end
  ok(open >= 25 and withList >= 25, "every open dungeon and raid looked at (" .. open .. ", " .. withList .. " with a boss list)")
  eq(#pageDiff, 0, "every open place: each row is the dungeon page's boss at the same number (" .. allRows .. " rows): " .. table.concat(pageDiff, "; "))
  eq(#numDiff, 0, "every open place: each row's number is its mark's on our map (Dungeon.bossNumbers): " .. table.concat(numDiff, "; "))
  eq(#linkBad, 0, "every boss row: with its creature a monster row; without one noCreature, the boss page's link, "
    .. "\"its page\" after its Place: " .. table.concat(linkBad, "; "))
  ok(noCreature > 0 and noCreature < allRows, "... " .. noCreature .. " of " .. allRows .. " boss rows have no one creature")
  -- (review SF5) the tab's note: what ~ and F mean, each part in the dungeon page's own words
  m = H.model(stateAt("m291"), env, Hub.tab())
  ok(m.tab == "boss" and m.note == H.BOSS_NOTE, "the Bosses tab's note says what ~ and F mean (" .. tostring(m.note) .. ")")
  local notPage = {}
  for part in (H.BOSS_NOTE .. " \194\183 "):gmatch("(.-) \194\183 ") do
    if not WDg.MARKS_NOTE:find(part, 1, true) then notPage[#notPage + 1] = part end
  end
  eq(#notPage, 0, "... each part in the dungeon page's words (WikiDungeon.MARKS_NOTE): " .. table.concat(notPage, "; "))
  ok(H.model(stateAt("m291"), env, "mob").note ~= H.BOSS_NOTE, "... another tab of the dungeon: not that note")
  -- none today lacks a list; made up: the data gives The Deadmines none -> no Bosses tab (not an empty one)
  do
    local real = WDg.bossRows
    WDg.bossRows = function(key) if key == "m291" then return {} end return real(key) end
    H.forget("m291")
    m = H.model(stateAt("m291"), env, Hub.tab())
    ok(#m.tabs == 8 and m.tabs[1].key == "take" and m.tab == Hub.tab(), "a dungeon with no boss list (made up): no Bosses tab, the hub's tab")
    WDg.bossRows = real
    H.forget("m291")
  end
  eq(#badText, 0, "no cell reads nil, a table or nothing: " .. table.concat(badText, "; "))
  eq(#twiceQ, 0, "no boss names one quest twice: " .. table.concat(twiceQ, "; "))
  ok(anyPass == 1 and #slow == 0, "a dungeon's boss rows from cold read the creature table in one pass at most, never a"
    .. " pass a boss (counted; the most " .. anyPass .. " passes" .. (#slow > 0 and (": " .. table.concat(slow, "; ")) or "") .. ")")
  measured = measured .. (" (bosses: %d open, %d with a list, none: %s; worst from cold %.0f ms on the wall clock, information only, %s)"):format(open,
    withList, #without > 0 and table.concat(without, ", ") or "none", worst, worstAt)
  -- the quests: names when few (each tagged against the tab's other quests), the count when more
  m = H.model(stateAt("m242"), env, Hub.tab())
  local many, few = nil, nil
  for _, r in ipairs(m.rows) do
    if #r.questIds > H.BOSS_NAMES then many = many or r elseif #r.questIds > 0 then few = few or r end
  end
  ok(many and many.quests == (H.QUESTS):format(#many.questIds), "Blackrock Depths: a boss with " .. (many and #many.questIds or 0)
    .. " quests says the count (" .. tostring(many and many.name) .. ": " .. tostring(many and many.quests) .. ")")
  ok(few and not few.quests:find("^%d"), "... one with few names them (" .. tostring(few and few.name) .. ": " .. tostring(few and few.quests) .. ")")
  local hiddenQ = 0
  for _, r in ipairs(m.rows) do
    for _, q in ipairs(r.questIds) do if KoboldDB.notInGame and KoboldDB.notInGame(q) then hiddenQ = hiddenQ + 1 end end
  end
  eq(hiddenQ, 0, "no quest \"not in the game yet\" is counted")
  -- a boss the resolver cannot tie to one creature keeps a row: the boss's page is its link
  local ring
  for _, r in ipairs(m.rows) do if r.kind == "boss" then ring = r end end
  ok(ring and ring.link.kind == "dungeon" and ring.link.id == "m242" and ring.link.variant == "boss:" .. ring.encounter,
    "a fight with no one creature (" .. tostring(ring and ring.name) .. "): kind boss, its link the boss's page")
  -- the picked places' note (HubPicks.note: its 300-dot cap cut them) joins the shelf's note; none: unchanged
  do
    local realP = NS.HubPicks
    local before = H.model(stateAt("m1413"), env, "take").note
    NS.HubPicks = { note = function(z) return z == "m1413" and "300 of 412 picked places shown" or nil end }
    local n = H.model(stateAt("m1413"), env, "take").note
    ok(n == (before and (before .. "; ") or "") .. "300 of 412 picked places shown", "the picked places' note is the shelf's note (" .. tostring(n) .. ")")
    NS.HubPicks = { note = function() return nil end }
    eq(H.model(stateAt("m1413"), env, "take").note, before, "no note from the picks: the shelf's note unchanged")
    NS.HubPicks = { note = function() error("raised for the test") end }
    eq(H.model(stateAt("m1413"), env, "take").note, before, "a picks note that raises: unchanged, no error")
    NS.HubPicks = realP
  end
  H.forget()
  H.resetTabs()
  Hub.reset()
end

-- 10. (2026-12-15) M1-087 levels, M1-089 Rep, M1-090 Not yet, M1-091 Never, M1-092 Done: the quest-status lists on the
-- shipped data, Arathi Highlands and Undercity; every verdict View's and Rules' own -------------------------------------
do
  H.forget()
  H.resetTabs()
  local Rules, Model = NS.Rules, NS.Model
  ok(H.STATUS_AS == "chips", "the quest-status lists are chips on the take tab (the tabs variant is for the comparison only)")
  local function allSection(key, env2, sec)
    for _, s in ipairs(View.rows(key, env2, { all = true })) do if s.key == sec then return s.rows end end
    return {}
  end
  -- the list `view` of a zone, worked out to the end; -> model, steps, the most quests one step read
  local function viewOf(st, view, env2)
    H.setQuestView(view)
    local m = H.model(st, env2, "take")
    local steps, most = 0, 0
    while not m.ready and steps < 500 do
      local sw = H._status(st.zone)
      local L = sw and sw.lists[view]
      local before = (L and #L.rows or 0) + (sw and sw.scanPos or 0)
      H.step()
      sw = H._status(st.zone)
      L = sw and sw.lists[view]
      local after = (L and #L.rows or 0) + (sw and sw.scanPos or 0)
      if after - before > most then most = after - before end
      steps = steps + 1
      m = H.model(st, env2, "take")
    end
    return m, steps, most
  end
  for _, key in ipairs({ "m1417", "m1458" }) do
    local zname = key == "m1417" and "Arathi Highlands" or "Undercity"
    local st = stateAt(key)
    local m0 = H.model(st, env, "take")
    -- the chips: four, Can take chosen, counts at once for Not yet and Done, Never after its scan
    eq(m0.views and #m0.views, 4, zname .. ": four chips on the take tab")
    ok(m0.views[1].key == "take" and m0.views[1].on and m0.views[1].n == #m0.rows, zname .. ": \"Can take\" chosen, its count the take rows'")
    -- (review H2) View's notyet section less the quests whose earlier quest can never be done (H.doomOf: Never)
    local doomed, notyetIds = {}, {}
    for _, r in ipairs(allSection(key, env, "notyet")) do
      local q = NS.DB.quest(r.id, env.side) or NS.DB.quest(r.id, env.side == "H" and "A" or "H")
      if H.doomOf(q, env) then doomed[r.id] = true else notyetIds[r.id] = true end
    end
    local nNotyet = 0
    for _ in pairs(notyetIds) do nNotyet = nNotyet + 1 end
    eq(m0.views[2].n, nNotyet, zname .. ": \"Not yet\" counted at once (View's notyet section less the closed for good)")
    ok(m0.views[3].n == nil and m0.views[3].ready == false, zname .. ": \"Never\" not counted before its scan")
    local mN, stepsN, mostN = viewOf(st, "never", env)
    local mY, stepsY, mostY = viewOf(st, "notyet", env)
    local mD = viewOf(st, "done", env)
    local mT = (function() H.setQuestView("take") return H.model(st, env, "take") end)()
    ok(mostN <= H.QSLICE and mostY <= H.QSLICE, zname .. ": no step reads more than " .. H.QSLICE .. " quests (never "
      .. mostN .. " in " .. stepsN .. " steps, not yet " .. mostY .. " in " .. stepsY .. ")")
    eq(mT.views[3].n, #mN.rows, zname .. ": \"Never\" counted once the scan is through")
    -- Not yet: exactly View's notyet section, its reasons View.mark's own words
    ok(sameSet(setOf(mY.rows), notyetIds), zname .. ": Not yet is View's notyet section less the closed (" .. #mY.rows .. ")")
    -- why: View.mark's words; a quest waiting on the level AND something else says both, the level first (review M1)
    local whyOk, whyBad, both = true, nil, 0
    local byId = {}
    for _, r in ipairs(allSection(key, env, "notyet")) do byId[r.id] = r end
    for _, r in ipairs(mY.rows) do
      local vw = byId[r.id].mark.why
      local good
      if r.lockOther and type(vw) == "string" and vw:find("^Needs level") then
        good = type(r.why) == "string" and r.why:find("^Level %d+, ") ~= nil
        both = both + 1
      else
        good = type(r.why) == "string" and r.why ~= "" and r.why == vw
      end
      if not good then whyOk, whyBad = false, r.name .. ": " .. tostring(r.why) end
    end
    ok(whyOk, zname .. ": every Not yet row says why, in View.mark's words or the level and the other lock (" .. tostring(whyBad) .. "; " .. both .. " say both)")
    -- sorted by how soon: the level it opens at never goes down
    local soonOk = true
    local me = env.level or 0
    for i = 2, #mY.rows do
      local a = math.max(mY.rows[i - 1].minLevel or 0, me)
      local b = math.max(mY.rows[i].minLevel or 0, me)
      if b < a then soonOk = false end
    end
    -- and within one opening level: a quest waiting on the level alone before one waiting on something else, then by level
    for i = 2, #mY.rows do
      local a, b = mY.rows[i - 1], mY.rows[i]
      if math.max(a.minLevel or 0, me) == math.max(b.minLevel or 0, me) then
        local la = a.lockOther and 1 or 0
        local lb = b.lockOther and 1 or 0
        if lb < la or (la == lb and (tonumber(b.level) or 999) < (tonumber(a.level) or 999)) then soonOk = false end
      end
    end
    ok(soonOk and #mY.rows > 1, zname .. ": Not yet by how soon it opens (first " .. tostring(mY.rows[1] and mY.rows[1].why) .. ")")
    -- Never: View's never rows, and the quests View has no row for whose Rules.state is never or lost
    local neverIds = setOf(allSection(key, env, "other"))
    local viewNever = 0
    for _, r in ipairs(allSection(key, env, "other")) do if r.mark.mark == "never" then viewNever = viewNever + 1 end end
    local scanOk, theirs, theirsLast, sawTheirs = true, 0, true, false
    for _, r in ipairs(mN.rows) do
      local q = r.quest
      local s, reasons = Rules.state(q, env)
      if doomed[r.id] then
        -- (review H2) closed for good through its earlier quest: H.doomOf's words
        local d = H.doomOf(q, env)
        if not (d and r.why == d.words) then scanOk = false end
      else
        if not (s == "never" or s == "lost") then scanOk = false end
        if r.why ~= Rules.stateLine(q, env, s, reasons) then scanOk = false end
      end
      if r.theirs then theirs = theirs + 1 sawTheirs = true elseif sawTheirs then theirsLast = false end
    end
    ok(scanOk and #mN.rows >= viewNever, zname .. ": every Never row is Rules.state never or lost, its why Rules.stateLine's ("
      .. #mN.rows .. ", " .. viewNever .. " from View's list)")
    ok(theirsLast, zname .. ": the other faction's quests last")
    -- (review M4) the orders: Never by (theirs, level, name), Done by (level, name); a scaling level counts as the character's
    local function lvOf(r) local v = tonumber(r.level) or 999 if v < 0 then v = env.level or 0 end return v end
    local function ordered(rows, theirsFirst)
      for i = 2, #rows do
        local a, b = rows[i - 1], rows[i]
        local ta, tb = theirsFirst and (a.theirs and 1 or 0) or 0, theirsFirst and (b.theirs and 1 or 0) or 0
        if ta ~= tb then if ta > tb then return false, b.name end
        elseif lvOf(a) ~= lvOf(b) then if lvOf(a) > lvOf(b) then return false, b.name end
        elseif tostring(a.base or a.name) > tostring(b.base or b.name) then return false, b.name end
      end
      return true
    end
    local okN, badN = ordered(mN.rows, true)
    ok(okN and #mN.rows > 3, zname .. ": Never in order: this faction's first, then by level, then name (" .. tostring(badN) .. ")")
    local okD, badD = ordered(mD.rows, false)
    ok(okD, zname .. ": Done in order: by level, then name (" .. tostring(badD) .. ")")
    if key == "m1417" then
      ok(theirs > 0 and mN.fold and mN.fold.n == theirs and mN.fold.label == "Alliance quests", "Arathi Highlands: the Alliance's quests counted ("
        .. theirs .. ") and foldable")
      local one
      for _, r in ipairs(mN.rows) do if r.theirs then one = r break end end
      eq(one and one.why, "Alliance only", "Arathi Highlands: an Alliance quest says why: \"Alliance only\"")
      H.setQuestView("never")
      H.setTheirsFolded(true)
      local mF = H.model(st, env, "take")
      local any = false
      for _, r in ipairs(mF.rows) do if r.theirs then any = true end end
      ok(not any and #mF.rows == #mN.rows - theirs and mF.fold.folded, "Arathi Highlands: one press folds them away")
      H.setTheirsFolded(false)
      H.setQuestView("take")
    end
    -- no quest in two lists; "not in the game yet" in none; same-named quests told apart in each
    local seen, twice, ngShown = {}, 0, 0
    local function names(rows)
      local s, dup = {}, false
      for _, r in ipairs(rows) do
        local k = tostring(r.name) .. "\0" .. tostring(r.from or "")
        if s[k] then dup = true end
        s[k] = true
      end
      return dup
    end
    for _, rows in ipairs({ mT.rows, H.model(st, env, "have").rows, mY.rows, mN.rows, mD.rows }) do
      for _, r in ipairs(rows) do
        if seen[r.id] then twice = twice + 1 end
        seen[r.id] = true
        if Model.notInGameHidden(r.id, env) then ngShown = ngShown + 1 end
      end
    end
    eq(twice, 0, zname .. ": no quest in two lists")
    -- (review M3) and every quest of the zone is in one of them, unless "not in the game yet", in the log elsewhere,
    -- or the scan found it open to this character in a way View holds no row for (none expected)
    local zset = {}
    local zr = NS.DB.zone(key)
    for _, l in ipairs({ zr and zr.quests or {}, zr and zr.startsHere or {} }) do for _, id in ipairs(l) do zset[id] = true end end
    local missing, missingN = {}, 0
    for id in pairs(zset) do
      if not seen[id] and not Model.notInGameHidden(id, env) then
        missingN = missingN + 1
        if #missing < 5 then missing[#missing + 1] = id .. " " .. tostring(Rules.questName(id, env.side)) end
      end
    end
    eq(missingN, 0, zname .. ": every quest of the zone is in one list or hidden as not in the game (" .. table.concat(missing, ", ") .. ")")
    -- (review L3) Done's "of M": the zone's quests of the take, have, Not yet and Done lists
    local ofM = 0
    for _, rows in ipairs({ mT.rows, H.model(st, env, "have").rows, mY.rows, mD.rows }) do
      for _, r in ipairs(rows) do if zset[r.id] then ofM = ofM + 1 end end
    end
    eq(mT.views[4].of, ofM, zname .. ": Done's \"of M\" is the zone's quests of the take, have, Not yet and Done lists")
    local ngCand = 0
    for _, id in ipairs(H._status(key).cand or {}) do if Model.notInGameHidden(id, env) then ngCand = ngCand + 1 end end
    eq(ngCand, 0, zname .. ": the Never scan never even reads a quest \"not in the game yet\"")
    -- a name two rows of one list share carries its tag on every one of them (Model.distinct over the list's rows)
    local untagged, groups = 0, 0
    for _, rows in ipairs({ mY.rows, mN.rows, mD.rows }) do
      local by = {}
      for _, r in ipairs(rows) do local b = tostring(r.base or r.name) by[b] = (by[b] or 0) + 1 end
      for _, r in ipairs(rows) do
        if by[tostring(r.base or r.name)] > 1 then
          groups = groups + 1
          if not r.tag then untagged = untagged + 1 end
        end
      end
    end
    ok(untagged == 0, zname .. ": same-named rows each carry a tag (" .. groups .. " rows share a name, " .. untagged .. " untagged)")
    eq(ngShown, 0, zname .. ": no quest \"not in the game yet\" in any list")
    if key == "m1458" then
      ok(View.count(key, env).notInGame > 0, "Undercity has quests \"not in the game yet\" (" .. View.count(key, env).notInGame
        .. "): the check above has some to hide")
    end
    ok(not names(mY.rows) and not names(mN.rows) and not names(mD.rows), zname .. ": same-named quests told apart in each list")
    -- the levels beside the name: the record's level and lowest level
    local lvOk, lvN = true, 0
    for _, rows in ipairs({ mT.rows, mY.rows, mN.rows }) do
      for _, r in ipairs(rows) do
        local q = r.quest or NS.DB.quest(r.id, env.side) or NS.DB.quest(r.id, env.side == "H" and "A" or "H")
        local wantLv = (q.level and q.level < 0) and H.SCALES or (q.level and tostring(q.level)) or nil
        local wantMin = (q.minLevel and q.minLevel > 0) and ("min " .. q.minLevel) or nil
        if r.lvText ~= wantLv or r.minText ~= wantMin then lvOk = false end
        lvN = lvN + 1
      end
    end
    ok(lvOk and lvN > 0, zname .. ": every row's levels are its record's (" .. lvN .. " rows)")
    H.forget(key)
  end
  -- M1-089: reputation on the take list: the cards' one wording (HubCardsData.repText), every faction in its lines
  do
    local st = stateAt("m1458")
    local m = H.model(st, env, "take")
    local HC = NS.HubCardsData
    local multi, checked, good = nil, 0, true
    for _, r in ipairs(m.rows) do
      local q = NS.DB.quest(r.id, env.side)
      local want, all = HC.repText(q, env)
      if want == nil then
        if r.rep ~= nil then good = false end
      else
        checked = checked + 1
        if not r.rep or r.rep.text ~= want or #r.rep.lines ~= #all then good = false end
        if #all > 1 then multi = multi or r end
      end
    end
    ok(good and checked > 0, "Undercity: Rep is the cards' words (HubCardsData.repText), every faction in its lines (" .. checked .. " quests)")
    ok(multi ~= nil and multi.rep.text:find(" %+%d+$") ~= nil, "Undercity: a quest of several factions reads \"+N\" ("
      .. tostring(multi and multi.name) .. ": " .. tostring(multi and multi.rep.text) .. ")")
    ok((H.repOf({ repReward = { { 68, 250 } }, src = { repReward = "classic" } }, env) or {}).text:find("^~") ~= nil, "Rep: the original game's value keeps its \"~\"")
    eq(H.repOf({ repReward = {} }, env), nil, "Rep: none, nothing")
    H.forget("m1458")
  end
  -- M1-092: Done follows the game's record (env.done, from the game's completed list) and moves when one is handed in
  do
    local key = "m1417"
    local st = stateAt(key)
    local ids = {}
    for _, r in ipairs(allSection(key, env, "notyet")) do if #ids < 3 then ids[#ids + 1] = r.id end end
    local function envWith(n)
      local e = {}
      for k, v in pairs(env) do e[k] = v end
      e.done, e.doneSrc = {}, "game"
      for i = 1, n do e.done[ids[i]] = true end
      return e
    end
    local e2 = envWith(2)
    local m2 = viewOf(st, "done", e2)
    ok(sameSet(setOf(m2.rows), { [ids[1]] = true, [ids[2]] = true }), "Done: the two quests the game says are done")
    local t2 = H.model(st, e2, "take").views[4]
    ok(t2.n == 2 and type(t2.of) == "number" and t2.of >= #allSection(key, e2, "take") + 2, "Done: \"2 of " .. tostring(t2.of) .. "\"")
    local e3 = envWith(3)                          -- a third handed in: the game's record moved (a new env, as Game.lua makes)
    local m3 = viewOf(st, "done", e3)
    eq(#m3.rows, 3, "Done: one more handed in, the list follows with no reopening")
    eq(H.model(st, e3, "take").views[4].n, 3, "Done: and its count")
    eq(H.model(st, e3, "take").views[4].of, t2.of, "Done: of the same zone total")
    -- (review L1) the game says the Alliance's Northfold Manor (681) is done for this Horde character: the game beats
    -- the data, so it is under Done (it was in no list)
    local e4 = envWith(0)
    e4.done[681] = true
    local m4 = viewOf(st, "done", e4)
    local has = false
    for _, r in ipairs(m4.rows) do if r.id == 681 then has = true end end
    ok(has and H.model(st, e4, "take").views[4].n == 1, "Done: a quest of the other faction the game says is done is listed")
    H.setQuestView("take")
    H.forget(key)
  end
  -- (review H2, 2026-12-15) a quest whose earlier quest is closed for good to this character is Never, not Not yet:
  -- the review's own examples, the chain followed, the words; and over the whole data for three characters, no quest
  -- Rules calls locked whose earlier quest is closed stays out of H.doomOf's reach (the audit's count, information)
  do
    local function envAs(side, level)
      local e = {}
      for k, v in pairs(env) do e[k] = v end
      e.side, e.level, e.done, e.doneSrc = side, level, {}, "game"
      if side ~= env.side then e.raceIndex, e.race, e.classIndex, e.class = nil, nil, nil, nil end
      return e
    end
    local h40, a20 = envAs("H", 40), envAs("A", 20)
    local function quest(id, side) return NS.DB.quest(id, side) or NS.DB.quest(id, side == "H" and "A" or "H") end
    local d = H.doomOf(quest(92169, "H"), h40)
    ok(d and d.words:find("which is the other faction's$") ~= nil, "Horde 40: Paying Back the Pact can never open: \"" .. tostring(d and d.words) .. "\"")
    for _, id in ipairs({ 93072, 93129 }) do
      local dd = H.doomOf(quest(id, "A"), a20)
      ok(dd and dd.id == 93066, "Alliance 20: " .. tostring(Rules.questName(id, "A")) .. " needs the Horde's 93066: closed (" .. tostring(dd and dd.words) .. ")")
    end
    -- the chain: a quest whose earlier quest is itself closed through ITS earlier quest
    local fakeA = { id = 999001, side = "H", level = 40, minLevel = 30, preAll = { 999002 } }
    local fakeB = { id = 999002, side = "H", level = 40, minLevel = 30, preAll = { 92169 } }
    local realQ = NS.DB.quest
    NS.DB.quest = function(id, side) if id == 999001 then return fakeA elseif id == 999002 then return fakeB end return realQ(id, side) end
    local dc = H.doomOf(fakeA, h40)
    ok(dc and dc.id == 999002 and dc.words:find("which can never open for you$"), "a chain two deep: closed through the earlier quest's own (" .. tostring(dc and dc.words) .. ")")
    -- a loop in the data ends (the visited set)
    fakeB.preAll = { 999001 }
    local okLoop, dl = pcall(H.doomOf, fakeA, h40)
    ok(okLoop and dl == nil, "a loop in the chain ends, nothing closed")
    NS.DB.quest = realQ
    -- a done earlier quest is never closed
    local hd = envAs("H", 40)
    hd.done[90647] = true
    ok(H.doomOf(quest(92169, "H"), hd) == nil, "an earlier quest the game says is done closes nothing (the game beats the data)")
    -- on the shelf: Paying Back the Pact's zone, Horde 40: under Never with those words, not under Not yet
    local pz = nil
    for _, k in ipairs(KoboldDB.zones()) do
      local z = NS.DB.zone(k)
      for _, id in ipairs(z and z.quests or {}) do if id == 92169 then pz = k end end
      if pz then break end
    end
    if ok(pz ~= nil, "Paying Back the Pact has a zone (" .. tostring(pz) .. ")") then
      H.forget()
      local stP = stateAt(pz)
      local mY2 = viewOf(stP, "notyet", h40)
      local mN2 = viewOf(stP, "never", h40)
      local inY, inN = false, nil
      for _, r in ipairs(mY2.rows) do if r.id == 92169 then inY = true end end
      for _, r in ipairs(mN2.rows) do if r.id == 92169 then inN = r end end
      ok(not inY and inN and inN.why == d.words, "Horde 40 in " .. tostring(pz) .. ": Paying Back the Pact is under Never, why \"" .. tostring(inN and inN.why) .. "\"")
      H.setQuestView("take")
      H.forget()
    end
    -- (review M1, M2) over the review's zones for its two characters: no Not yet row names the level alone while
    -- another lock waits too; a row whose why names a quest of its own base name carries that quest's chain tag
    local WANT = { H = { "Arathi Highlands", "Stranglethorn Vale", "Undercity", "Desolace" },
      A = { "Westfall", "Redridge Mountains", "Wetlands", "Darkshore" } }
    local byName = {}
    for _, k in ipairs(KoboldDB.zones()) do local z = NS.DB.zone(k) if z and z.name then byName[z.name] = byName[z.name] or k end end
    local levelAlone, saysBoth, selfNamed, selfBad, badEx = 0, 0, 0, 0, nil
    for side, names in pairs(WANT) do
      local e = side == "H" and h40 or a20
      for _, zn in ipairs(names) do
        local k = byName[zn]
        if k then
          H.forget()
          local mYz = viewOf(stateAt(k), "notyet", e)
          for _, r in ipairs(mYz.rows) do
            if r.lockOther and type(r.why) == "string" and r.why:find("^Needs level") then levelAlone = levelAlone + 1 end
            if r.lockOther and type(r.why) == "string" and r.why:find("^Level %d+, ") then saysBoth = saysBoth + 1 end
            if r.afterId then
              local _, ab = Model.taggedName(r.afterId, e)
              if ab == r.base then
                selfNamed = selfNamed + 1
                local full = Model.taggedName(r.id, e)
                if r.name ~= full then selfBad = selfBad + 1 badEx = badEx or (r.name .. " / " .. tostring(r.why)) end
              end
            end
          end
        end
      end
    end
    H.setQuestView("take")
    H.forget()
    eq(levelAlone, 0, "Not yet: no row says only the level while another lock waits (" .. saysBoth .. " say both)")
    ok(saysBoth > 0, "Not yet: some rows say both (" .. saysBoth .. ")")
    ok(selfNamed > 0 and selfBad == 0, "Not yet: a row whose why names its own base name carries the same chain's tag ("
      .. selfNamed .. " rows, " .. selfBad .. " not: " .. tostring(badEx) .. ")")
    -- the audit: over every quest, for both characters
    local audit = {}
    for _, e in ipairs({ h40, a20 }) do
      local n, memo = 0, {}
      for _, id in ipairs(NS.DB.questIds()) do
        local q = NS.DB.quest(id, e.side)
        if q and not Model.notInGameHidden(id, e) then
          local s1 = Rules.state(q, e)
          local dd = (s1 == "locked" or s1 == "soon") and H.doomOf(q, e, memo) or nil
          if dd then
            n = n + 1
            if os.getenv("DOOM_LIST") then say("  " .. e.side .. " " .. id .. " " .. q.name .. ": " .. dd.words) end
          end
        end
      end
      audit[#audit + 1] = e.side .. " " .. e.level .. ": " .. n
      ok(n >= 2, "the audit finds the closed-for-good quests Rules calls locked (" .. e.side .. " " .. e.level .. ": " .. n .. ")")
    end
    say("NOTE closed for good though Rules says locked (now Never on the shelf): " .. table.concat(audit, "; "))
  end
  -- the "tabs" variant (drawn for the comparison): three tabs after "Quests you have", Done "N of M" in its label
  do
    H.STATUS_AS = "tabs"
    local st = stateAt("m1417")
    local m = H.model(st, env, "notyet")
    local keys = {}
    for i, t in ipairs(m.tabs) do keys[i] = t.key end
    eq(table.concat(keys, ","), "take,have,notyet,never,done,mob,npc,item,gath,prof,place", "tabs variant: the eleven tabs")
    ok(m.tab == "notyet" and m.views == nil, "tabs variant: the Not yet tab, no chips")
    ok(tabOf(m, "done").label:find("^Done 0 of %d+$") ~= nil, "tabs variant: \"" .. tostring(tabOf(m, "done").label) .. "\"")
    H.STATUS_AS = "chips"
    H.forget()
    H.resetTabs()
  end
end

finish()
