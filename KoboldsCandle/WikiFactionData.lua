-- Kobold's Candle: the reputation facts for the Compendium's faction pages (ticket M1-047, notes/wiki-faction.md).
-- LOGIC ONLY: no game call, no frame. It reads Kobold DB's parts through their readers and raw tables; the
-- character's own standing comes in through the env (NS.env: Game.lua reads the game's reputation calls, type()-checked
-- and pcall-wrapped) and is only worded here.
--
--   FD.faction(id) -> the Compendium part's record { id, name, description, parent, side, shown, start } | nil
--   FD.name(id) -> the faction's English name (the part's, else the core's KoboldDB.faction) | nil
--   FD.ids() -> every faction id the part has, ascending ({} without the part);  FD.hasPart() -> bool
--   FD.listed(all) -> the factions a list shows: the game's reputation list (shown), or every row with all; never a
--                     left-out or junk one (Wiki.hidden "faction")
--   FD.GROUPS, FD.groupOf(f, L), FD.groupName(g), FD.group(key), FD.children(L, id)   the prototype's groups
--   FD.word(v) -> "Honored";  FD.progress(v) -> { standing, within, cap }  (the game's scale)
--   FD.startFor(f, race, class) -> { base, max } | nil;  FD.byRace(f, class) -> { { text, { race names } } } | nil
--   FD.mine(fid, env) -> { standing, value, within, cap } | nil   the character's own (env.rep, the game's answer)
--   FD.work() -> the index's work for Wiki.wait (built in slices, once; kept while reputation pages are visited)
--   FD.index() -> the index when built, else nil: { quests = { [fid] = rows }, items = { [fid] = rows }, titled }
--   FD.questRows(fid) -> rows, left (quests marked "not in the game yet" left out);  FD.itemRows(fid);
--   FD.vendorRows(fid)
--   FD.free()      let the index go (the page kind calls it a while after the player leaves the section)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local FD = NS.WikiFactionData or {}
NS.WikiFactionData = FD

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local find, sub, min = string.find, string.sub, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function hidden(kind, id)
  local Wk = W()
  return isTable(Wk) and isFn(Wk.hidden) and Wk.hidden(kind, id) or false
end

-- slices (LuaJIT on this machine: 5,611 quests decode in ~32 ms, 25,163 items in ~44 ms): about 1 ms each, so the
-- window's pump (WikiPage: 4 ms a frame) takes a few a frame
FD.QUEST_SLICE = 120
FD.ITEM_SLICE = 500
FD.NPC_SLICE = 4000

---------------------------------------------------------------------------------------------------------------
-- Standings: the game's words and scale (the prototype's ST and word())
---------------------------------------------------------------------------------------------------------------

FD.ST = { [0] = "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
-- the lower edge of each standing and its size, as the game counts
FD.EDGE = { { "Exalted", 42000, 1000 }, { "Revered", 21000, 21000 }, { "Honored", 9000, 12000 },
  { "Friendly", 3000, 6000 }, { "Neutral", 0, 3000 }, { "Unfriendly", -3000, 3000 }, { "Hostile", -6000, 3000 },
  { "Hated", -42000, 36000 } }
function FD.word(v)
  v = tonumber(v)
  if not v then return nil end
  for _, e in ipairs(FD.EDGE) do if v >= e[2] then return e[1] end end
  return "Hated"
end
function FD.progress(v)
  v = tonumber(v)
  if not v then return nil end
  for _, e in ipairs(FD.EDGE) do
    if v >= e[2] then return { standing = e[1], within = min(v - e[2], e[3]), cap = e[3] } end
  end
  return { standing = "Hated", within = 0, cap = 36000 }
end
function FD.sideWord(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or "Horde and Alliance") end

---------------------------------------------------------------------------------------------------------------
-- The factions (the Compendium part's game table)
---------------------------------------------------------------------------------------------------------------

function FD.hasPart()
  local C = part("Compendium")
  return C ~= nil and isFn(C.faction)
end
function FD.faction(id)
  id = tonumber(id)
  local C = part("Compendium")
  if not (id and C and isFn(C.faction)) then return nil end
  local ok, r = pcall(C.faction, id)
  return ok and isTable(r) and r or nil
end
function FD.name(id)
  local f = FD.faction(id)
  if f and type(f.name) == "string" then return f.name end
  local k = KDB()
  if k and isFn(k.faction) then
    local ok, n = pcall(k.faction, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return nil
end
function FD.ids()
  local C = part("Compendium")
  if not (C and isFn(C.factionIds)) then return {} end
  local ok, ids = pcall(C.factionIds)
  return ok and isTable(ids) and ids or {}
end
local function shown(f) return f.shown == 1 or f.shown == true end
FD.shown = shown

-- the factions a list shows (the prototype's listed()): kept per "all" while the part is the same
local listedCache = {}
function FD.listed(all)
  local key = all and "all" or "shown"
  -- kept while the part is the same: a list made before the part loaded (late, on demand) was empty and stayed so
  -- (the "cached before the part loaded" bug of the wiring round, 2026-12-13); another part starts afresh
  local WD = NS.WikiData                -- the one check of every kept list (fix round of the wiring review)
  if WD.stale(listedCache) then listedCache = { of = WD.dataOf() } end
  if listedCache[key] then return listedCache[key] end
  local out = {}
  for _, id in ipairs(FD.ids()) do
    local f = FD.faction(id)
    if f and (all or shown(f)) and not hidden("faction", id) then out[#out + 1] = f end
  end
  listedCache[key] = out
  return out
end

-- the prototype's groups: { key, label, side, parent id }: the game's own parents, then the rest by side
FD.GROUPS = { { key = "67", side = "H", parent = 67 }, { key = "892", side = "H", parent = 892 },
  { key = "oH", label = "Other Horde factions", side = "H" }, { key = "469", side = "A", parent = 469 },
  { key = "891", side = "A", parent = 891 }, { key = "oA", label = "Other Alliance factions", side = "A" },
  { key = "169", parent = 169 }, { key = "oN", label = "Either side", side = "N" },
  { key = "oX", label = "Not in the game's reputation list" } }
local groupBy = {}
for _, g in ipairs(FD.GROUPS) do groupBy[g.key] = g end
function FD.group(key) return groupBy[tostring(key)] end

function FD.children(L, id)
  local out = {}
  for _, f in ipairs(L) do if f.parent == id then out[#out + 1] = f end end
  return out
end
-- the group key of a faction; nil for a parent (a group's own heading)
function FD.groupOf(f, L)
  if not shown(f) then return "oX" end
  if f.parent ~= nil then return tostring(f.parent) end
  for _, x in ipairs(L) do if x.parent == f.id then return nil end end
  return f.side == "H" and "oH" or (f.side == "A" and "oA" or "oN")
end
function FD.groupKey(f, L) return FD.groupOf(f, L) or tostring(f.id) end
function FD.groupName(g)
  if not g then return nil end
  if not g.parent then return g.label end
  return FD.name(g.parent) or ("faction " .. g.parent)
end

---------------------------------------------------------------------------------------------------------------
-- Starting standings (the faction's `start`: { { base, max, races, classes } }) and the playable races
---------------------------------------------------------------------------------------------------------------

local function has(list, v)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end
-- the start entry that applies to a race and class (the prototype's startFor); nil without a race
function FD.startFor(f, race, class)
  if not (isTable(f) and isTable(f.start) and race) then return nil end
  for _, e in ipairs(f.start) do
    if isTable(e) and not (isTable(e.races) and not has(e.races, race))
      and not (isTable(e.classes) and class ~= nil and not has(e.classes, class)) then
      return e
    end
  end
  return nil
end
-- the playable races: those the client's race table gives classes (the 10 of WoW Forever)
function FD.races()
  local C = part("Compendium")
  if not (C and isFn(C.races)) then return nil end
  local ok, rs = pcall(C.races)
  if not (ok and isTable(rs)) then return nil end
  local out = {}
  for _, r in ipairs(rs) do if isTable(r.classes) and #r.classes > 0 then out[#out + 1] = r end end
  return out
end
function FD.raceName(race)
  local C = part("Compendium")
  if not (race and C and isFn(C.race)) then return nil end
  local ok, r = pcall(C.race, race)
  return ok and isTable(r) and r.name or nil
end
function FD.startText(e)
  if not e then return nil end
  if (tonumber(e.max) or 0) <= -42000 then return "Hated (cannot rise)" end
  return FD.word(e.base)
end
-- where each playable race starts, grouped by standing; nil when every race starts the same (the prototype's byRace)
function FD.byRace(f, class)
  local P = FD.races()
  if not (P and isTable(f) and isTable(f.start) and #f.start > 0) then return nil end
  local G, order = {}, {}
  for _, r in ipairs(P) do
    local t = FD.startText(FD.startFor(f, r.id, class)) or "no data yet"
    if not G[t] then G[t] = {} order[#order + 1] = t end
    G[t][#G[t] + 1] = r.name
  end
  if #order < 2 then return nil end
  local out = {}
  for i, t in ipairs(order) do out[i] = { t, G[t] } end
  return out
end

-- the character's own standing: the env's rep table answers the game's value (Game.lua: C_Reputation /
-- GetFactionInfoByID, read only); nil when not readable
function FD.mine(fid, env)
  if not (isTable(env) and env.rep ~= nil) then return nil end
  local ok, v = pcall(function() return env.rep[fid] end)
  if not ok or type(v) ~= "number" then return nil end
  local p = FD.progress(v)
  p.value = v
  return p
end

---------------------------------------------------------------------------------------------------------------
-- The index: quests that give reputation, items that need a standing, vendors whose title names a faction. Built in
-- slices from the raw parts (no record cached), once; kept while the reputation pages are visited.
---------------------------------------------------------------------------------------------------------------

-- a quest's origin letter for its repReward field (Quests.lua Q.ORIGINS) -> the mark
FD.QMARK = { g = "G", n = "G", t = "F", f = "F", b = "F", c = "~", w = "W" }
FD.MARKS = {
  G = "Read in WoW Forever from the game's own window",
  F = "From a WoW Forever source",
  ["~"] = "The original game's, not seen in WoW Forever",
  W = "From Wowhead, the last resort",
}
local QI = { name = 1, level = 2, side = 7, zone = 10, home = 12, repReward = 41, src = 43 }
local II = { name = 1, quality = 3, sell = 12, buy = 13, faction = 24, standing = 25 }
do
  -- the field positions from the parts' own field lists when they are there (the packed order may grow)
  local Q = part("Quests")
  if Q and isTable(Q.QUEST_FIELDS) then
    for i, n in ipairs(Q.QUEST_FIELDS) do if QI[n] then QI[n] = i end end
  end
end

local S = nil          -- the index being built or built
local gen = 0

local function fresh()
  gen = gen + 1
  return { gen = gen, of = NS.WikiData.dataOf(), phase = "quests", pos = 1, keys = nil, quests = {}, items = {}, titled = {}, ready = false,
    missing = {}, seenQ = {} }
end

local function itemFields()
  local k = KDB()
  local f = k and isTable(k.raw) and isTable(k.raw.items) and isTable(k.raw.items.fields) and k.raw.items.fields.item
  if isTable(f) then
    for i, n in ipairs(f) do
      if n == "rep_faction" then II.faction = i elseif n == "rep_standing" then II.standing = i
      elseif n == "sell" then II.sell = i elseif n == "buy" then II.buy = i
      elseif n == "quality" then II.quality = i elseif n == "name" then II.name = i end
    end
  end
end

-- the table's own order (a sort of 25,000 keys took a 4 ms slice); the lists are sorted at the end
local function keysOf(t)
  local keys = {}
  for id in pairs(t) do keys[#keys + 1] = id end
  return keys
end

local function addQuest(st, id, rec, side)
  local rr = rec[QI.repReward]
  if not isTable(rr) or #rr == 0 then return end
  local srcCode = type(rec[QI.src]) == "string" and rec[QI.src] or ""
  local mark = FD.QMARK[sub(srcCode, QI.repReward, QI.repReward)]
  local seen = st.seenQ[id]
  for _, x in ipairs(rr) do
    local fid, amount = isTable(x) and tonumber(x[1]), isTable(x) and tonumber(x[2])
    if fid and not (seen and seen[fid]) then
      if not seen then seen = {} st.seenQ[id] = seen end
      seen[fid] = true
      local list = st.quests[fid]
      if not list then list = {} st.quests[fid] = list end
      list[#list + 1] = { quest = id, amount = amount, mark = mark, name = type(rec[QI.name]) == "string" and rec[QI.name] or nil,
        level = tonumber(rec[QI.level]), home = rec[QI.home], side = side }
    end
  end
end

local function stepQuests(st, which)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests[which] or nil
  if not isTable(t) then
    if which == "quests" then st.missing.quests = true end
    return false
  end
  if not st.keys then st.keys = keysOf(t) st.pos = 1 return true end
  local decode = k.decode
  local stop = min(#st.keys, st.pos + FD.QUEST_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    -- only a record that names a reputation reward: its packed list "[[fid,amount]" (a cheap look first)
    if type(s) == "string" and find(s, "[[", 1, true) then
      local ok, rec = pcall(decode, s)
      if ok and isTable(rec) then addQuest(st, id, rec, which == "questsH" and "H" or nil) end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

local function stepItems(st)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  if not isTable(t) then st.missing.items = true return false end
  if not st.keys then itemFields() st.keys = keysOf(t) st.pos = 1 return true end
  local decode = k.decode
  local stop = min(#st.keys, st.pos + FD.ITEM_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    if type(s) == "string" then
      local ok, rec = pcall(decode, s)
      local fid = ok and isTable(rec) and tonumber(rec[II.faction]) or nil
      if fid then
        local list = st.items[fid]
        if not list then list = {} st.items[fid] = list end
        list[#list + 1] = { item = id, standing = tonumber(rec[II.standing]), name = type(rec[II.name]) == "string" and rec[II.name] or nil,
          quality = tonumber(rec[II.quality]), sell = tonumber(rec[II.sell]), buy = tonumber(rec[II.buy]) }
      end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

-- an npc's packed record "[<len>'<name>,<len>'<title>,...": the name and the title without decoding it
local function nameTitle(s)
  local a, b, len = find(s, "^%[(%d+)'")
  if not a then return nil, nil end
  len = tonumber(len)
  local name = sub(s, b + 1, b + len)
  local p = b + len + 1
  if sub(s, p, p) ~= "," then return name, nil end
  local c, d, len2 = find(s, "^(%d+)'", p + 1)
  if not c then return name, nil end
  return name, sub(s, d + 1, d + tonumber(len2))
end
FD.nameTitle = nameTitle

local function stepNpcs(st)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests.npcs or nil
  if not isTable(t) then return false end
  if not st.keys then st.keys = keysOf(t) st.pos = 1 return true end
  local stop = min(#st.keys, st.pos + FD.NPC_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    if type(s) == "string" and (find(s, "Supply Officer", 1, true) or find(s, "Quartermaster", 1, true)) then
      local name, title = nameTitle(s)
      if title and (title:match("Supply Officer$") or title:match("Quartermaster$")) then
        local head = title:gsub("Supply Officer", ""):gsub("Quartermaster", ""):match("^%s*(.-)%s*$")
        if head ~= "" and head ~= "Alliance Cloth" and head ~= "Horde Cloth" then
          st.titled[#st.titled + 1] = { npc = id, name = name, head = head }
        end
      end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

FD.PHASES = { "quests", "questsH", "items", "npcs" }
local nextPhase = { quests = "questsH", questsH = "items", items = "npcs", npcs = "done" }

-- one slice -> busy
function FD.step()
  local st = S
  if not st or st.ready then return false end
  local more
  if st.phase == "quests" or st.phase == "questsH" then more = stepQuests(st, st.phase)
  elseif st.phase == "items" then more = stepItems(st)
  elseif st.phase == "npcs" then more = stepNpcs(st) end
  if not more then
    st.phase, st.keys, st.pos = nextPhase[st.phase] or "done", nil, 1
    if st.phase == "done" then
      st.seenQ = nil
      for _, list in pairs(st.quests) do
        table.sort(list, function(a, b)
          if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
          return a.quest < b.quest
        end)
      end
      for _, list in pairs(st.items) do table.sort(list, function(a, b) return a.item < b.item end) end
      table.sort(st.titled, function(a, b) return a.npc < b.npc end)
      st.ready = true
      return false
    end
  end
  return true
end

-- the index (and the rows kept by its gen) belongs to the data it was read from: NS.WikiData.stale, the one check
-- (fix round of the wiring review: rowsKept survived the part's arrival); a build under way is dropped too (its
-- work's gen no longer matches: nothing late is filled)
local function dropStale() if S and NS.WikiData.stale(S) then S = nil end end
function FD.index() dropStale() return S and S.ready and S or nil end
function FD.building() dropStale() return S ~= nil and not S.ready end
-- the work a page hands to Wiki.wait; a build begun by a page that was left is dropped (cancel), so nothing late
-- reaches another page, and the next page begins anew
function FD.work()
  dropStale()
  if S and S.ready then return nil end
  if not S then S = fresh() end
  local mine = S.gen
  return {
    step = function()
      if not S or S.gen ~= mine then return false end
      return FD.step()
    end,
    done = function() return not S or S.gen ~= mine or S.ready end,
    cancel = function() if S and S.gen == mine and not S.ready then S = nil end end,
  }
end
-- finish at once (tests and tools)
function FD.buildNow()
  dropStale()
  if not S then S = fresh() end
  local n = 0
  while FD.step() do n = n + 1 end
  return S, n
end
function FD.free()
  S = nil
  listedCache = {}
  FD.resetRows()
end
function FD.state() return S end

---------------------------------------------------------------------------------------------------------------
-- A faction's rows (kept per faction while the index is the same)
---------------------------------------------------------------------------------------------------------------

local rowsKept = {}
function FD.resetRows() rowsKept = {} end
local function kept(kind, fid)
  local st = FD.index()
  if not st then return nil end
  local k = kind .. tostring(fid)
  local r = rowsKept[k]
  if r and r.gen == st.gen then return r end
  return nil, k, st
end

local function notInGame(id)
  local Q = part("Quests")
  if not (Q and isFn(Q.notInGame)) then return nil end
  local ok, v = pcall(Q.notInGame, id)
  return ok and v or nil
end
local function zoneName(home)
  local k = KDB()
  if not (k and isFn(k.zone) and type(home) == "string") then return nil end
  local ok, z = pcall(k.zone, home)
  return ok and isTable(z) and z.name or nil
end

-- the quests in the game that give reputation with it, by level (the prototype's liveQuests); left = how many
-- quests marked "not in the game yet" (or left out of the Compendium) were left out
function FD.questRows(fid)
  local hit, key, st = kept("q", fid)
  if hit then return hit.rows, hit.left end
  if not st then return nil, 0 end
  local rows, left = {}, 0
  for _, r in ipairs(st.quests[tonumber(fid)] or {}) do
    if notInGame(r.quest) or hidden("quest", r.quest) then left = left + 1
    else
      r.zoneName = r.zoneName or zoneName(r.home)
      rows[#rows + 1] = r
    end
  end
  rowsKept[key] = { gen = st.gen, rows = rows, left = left }
  return rows, left
end

-- the vendors' lines of an item: the best mark (the game's window, a WoW Forever source, the original game's)
local SELL_RANK = { game = 1, open = 2, ["open-old"] = 3 }
local function sellers(item)
  local Cr = part("Crafts")
  if not (Cr and isFn(Cr.sellers)) then return nil end
  local ok, list = pcall(Cr.sellers, item)
  return ok and isTable(list) and list or nil
end

-- the items that need a standing with it (each with its price at a vendor and what a vendor pays)
function FD.itemRows(fid)
  local hit, key, st = kept("i", fid)
  if hit then return hit.rows end
  if not st then return nil end
  local rows = {}
  for _, r in ipairs(st.items[tonumber(fid)] or {}) do
    if not hidden("item", r.item) then
      local best
      local sl = sellers(r.item)
      for _, s in ipairs(sl or {}) do
        if not best or (SELL_RANK[s.label] or 4) < (SELL_RANK[best.label] or 4) then best = s end
      end
      r.sold = best ~= nil
      r.costMark = best and ((best.label == "game" and "G") or (best.label == "open" and "F") or (best.label == "open-old" and "~")) or nil
      r.sellers = sl
      rows[#rows + 1] = r
    end
  end
  rowsKept[key] = { gen = st.gen, rows = rows }
  return rows
end

-- the vendors: those selling its goods ("item"), then those whose title names it ("title"; the prototype's rule:
-- "<head> Supply Officer" / "<head> Quartermaster", the head the faction's name without "The", its first word, or
-- its beginning)
local function titleMatches(fname, head)
  local fw = (fname or ""):gsub("The ", "")
  return fw == head or fw:match("^(%S+)") == head or sub(fw, 1, #head + 1) == head .. " "
end
FD.titleMatches = titleMatches

local function npcName(id)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests.npcs or nil
  local s = isTable(t) and t[id] or nil
  if type(s) == "string" then
    local n = nameTitle(s)
    if n then return n, true end
  end
  local C = part("Compendium")
  if C and isFn(C.creature) then
    local ok, r = pcall(C.creature, id)
    if ok and isTable(r) and type(r.name) == "string" then return r.name, false end
  end
  return nil, false
end
FD.npcName = npcName

function FD.vendorRows(fid)
  local hit, key, st = kept("v", fid)
  if hit then return hit.rows end
  if not st then return nil end
  fid = tonumber(fid)
  local by, order = {}, {}
  for _, it in ipairs(FD.itemRows(fid) or {}) do
    for _, s in ipairs(it.sellers or {}) do
      local n = s.npc
      if n and not hidden("creature", n) then
        local v = by[n]
        if not v then v = { npc = n, how = "item", goods = 0 } by[n] = v order[#order + 1] = n end
        v.goods = v.goods + 1
      end
    end
  end
  local fname = FD.name(fid)
  for _, t in ipairs(st.titled) do
    if fname and not by[t.npc] and titleMatches(fname, t.head) and not hidden("creature", t.npc) then
      local sells = true
      local C = part("Compendium")
      if C and isFn(C.sellsBy) then
        local ok, list = pcall(C.sellsBy, t.npc)
        if ok and isTable(list) then sells = #list > 0 end
      end
      if sells then by[t.npc] = { npc = t.npc, how = "title", goods = 0 } order[#order + 1] = t.npc end
    end
  end
  table.sort(order)
  local rows = {}
  for i, n in ipairs(order) do
    local v = by[n]
    v.name, v.known = npcName(n)
    rows[i] = v
  end
  rowsKept[key] = { gen = st.gen, rows = rows }
  return rows
end

-- counts for the lists: quests in the game, items not left out
function FD.counts(fid)
  local q = FD.questRows(fid)
  local i = FD.itemRows(fid)
  return q and #q or nil, i and #i or nil
end

-- the zones a faction has quests in (the "My zone" filter): { [home key] = true }
function FD.zonesOf(fid)
  local out = {}
  for _, r in ipairs(FD.questRows(fid) or {}) do if r.home then out[r.home] = true end end
  return out
end

return FD
