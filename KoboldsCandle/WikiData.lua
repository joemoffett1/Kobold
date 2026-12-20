-- Kobold's Candle: the Compendium's page facts (ticket M1-037, notes/wikidata.md). Logic only: no game call, no frame.
-- Given a creature or an item id, it gathers everything that page shows from the Kobold DB parts (the global
-- KoboldDB and its registered parts: Quests, Items, Crafts, World, Text), each value with its source mark, as
-- arrays of plain rows the list widget (WikiList.lua) takes. Missing values are nil (the page draws "no data yet");
-- a block whose part is not installed is nil with a reason in facts.why[block].
--
-- Opening a page never stalls the game. The parts store most lists one way only (what drops ITEM, who sells ITEM,
-- what NPC teaches); the other way (what a creature drops or sells, the quests a creature or item is in, the recipes
-- that make or use an item) is found by a scan done in slices: WikiData.step() does one bounded slice of work and
-- returns. A page is a table filled in place as its slices finish: facts.ready, facts.wait[block], facts.progress.
--
--   WD.creature(id [, opts]) -> facts     opts.side "A" | "H" (default "A"); opts.now = true: finish at once (tests,
--                                          off-game tools: may take long)
--     facts = { kind = "creature", id, ready, progress 0..1, wait = { [block] = true }, why = { [block] = reason },
--       name, title, minLevel, maxLevel, rank (0..4), rankName, side, type (nil: not shipped, why.type),
--       places   { { map, zone, count, points = { { x, y }, ... } } }      most spawns first
--       drops    { { item, name, quality, class, world, how, spell, chance, n, mark, label, source, shared } }
--                how "kill" | "skin" | "pick" | "mine" | "herb" | "spell" (gathered from the corpse: lines filed under a
--                gathering spell, `spell` set; WD.GATHER); chance high first (unknown rate last), then item id
--       dropBlocks { { how, title ("Drops" | "Skinning" | "Pickpocketing" | "Mining" | ...), rows } } the same rows,
--                one block a way of getting them, in WD.DROP_BLOCKS order, empty blocks left out
--       sells    { { item, name, quality, price, buyCount, stack, sell, stock, limited, standing, faction, factionName, mark,
--                    label, source } }   by name
--       trainer  { kind, mark, label, source } | nil
--       teaches  { { spell, name, skill, level, fee, mark, label, source } }   by skill, then level, then spell
--       quests   { { quest, name, level, role ("starts" | "ends" | "objective"), side ("A" | "H" | nil both) } }
--                by level, then quest id
--       dialogue the Text part's record (shared: do not change it) | nil }
--   WD.item(id [, opts]) -> facts
--     facts = { kind = "item", id, ready, progress, wait, why,
--       name, quality, class, subclass, slot, itemLevel, reqLevel, sell, buy, buyCount, stack, bonding, icon,
--       startsQuest, repFaction, repStanding,
--       droppedBy   { { how, id, holder, name, nameKnown, holderGuessed, spell, chance, n, mark, label, source,
--                   shared } }  kills, skinning, pockets, fishing (id = the ui map, name = its zone), mining and herb
--                   gathering; how as for a creature's drops. holder "creature" | "object" | "item" | "zone": what
--                   the id is, its name read from that kind's table; nameKnown false: not shipped, name is
--                   "creature 123" (draw it as a name not known); holderGuessed: the kind is inferred (WD.holderOf)
--       containedIn { the same rows for how "item" (a container), "object" and "open" (a chest opened with a spell) }
--       soldBy      { { npc, name, price, buyCount, stock, limited, mark, label, source } }   by name
--       madeBy      { { spell, name, skill, skillName, minRank, yellow, grey, madeMin, madeMax } }
--       usedIn      { { spell, item, name, quality, count, skill, skillName } }   by product name
--       teaches     { spell, name, skill, skillName, rank, item, itemName } | nil   (a recipe item)
--       startsQuests, rewardOf, neededFor, givenBy   { { quest, name, level, role, side } }
--                   rewardOf roles "reward" | "choice"; neededFor "need" | "objective"; givenBy "given"; starts "starts" }
--   WD.step() -> busy, progress     one bounded slice of the front job (the page opened or asked for last first, then
--                                   index builds)
--   WD.busy()                       true while a page or a build waits for slices
--   WD.cancel(facts | kind, id)     stop a waiting page (a closed one): marked `cancelled`, never filled further
--   WD.setClock(fn)                 fn() -> milliseconds (in game the shell passes debugprofilestop): a slice then also
--                                   stops after WD.SLICE_MS; without it, WD.SLICE's counts alone bound a slice
--   WD.build(name)                  queue a whole reverse index ("drops" | "sells" | "quests" | "recipes") behind
--                                   the pages; once ready, pages read it at once instead of scanning
--   WD.index(name) -> state ("none" | "queued" | "building" | "ready"), progress, entries
--   WD.MARKS                        mark -> what it means (WikiList's `marks` for a source column)
--   WD.markOf(label, n)             the mark of a line: "C" counted in Forever (n), "F" seen in Forever, "G" read in
--                                   the game's own window, "~" the original game's, not seen in Forever
--   WD.SLICE                        the work one slice may do (tuned so a slice stays near 1 ms in LuaJIT)
--   WD.reset()                      drop every page, job and index
--   A read done when a page opens that fails (a damaged or half-written data file) leaves its block nil with
--   facts.why[block] = "could not be read: ...": never an error.
--
-- The Compendium part (KoboldDB_Compendium, optional; M1-053, notes/wikidata.md "2026-12-13: the Compendium part"):
--   WD.hidden(kind, id) -> true, "closed" | "junk" | false   left out of the Compendium (false without the part)
--   WD.compendium() -> the part's reader or nil;  WD.READY_MADE (default true): read its ready-made reverse lists
--   WD.gatherOf(spell, id) -> how, holder, guessed, from ("part" | "guess"), spellName   a gathering line's kind
--   WD.dropHidden(list, field, kind), WD.craftHidden(spell, Crafts): left-out rows out of a visible page's lists
--   The part's fifth round (2026-12-13, data 2026121308), each guarded (nil / unchanged without it):
--   WD.bossOrder(enc) -> n, orderIndex;  WD.orderBosses(rows) -> rows, used (a boss list in the fights' order, renumbered)
--   WD.bossChests(enc), WD.chestsIn(instance) -> { object ids };  WD.objectDrops(object) -> drop rows;  WD.objectName(id)
--   WD.seenItem(item) -> { item, name, craft, mark "F" };  WD.serviceInfo(npc) -> { level_lo, level_hi, side, title, mark }
--   New fields (all nil when not known, each with its mark; nothing above renamed):
--     creature: hidden, hiddenWhy, nameMark, nameSource, fromCompendium, type/typeMark, family/familyMark,
--       friendlyTo/friendlyMark, sideFixed, reactSeen, battlemaster, levelsSeen, nearest, combat, seen, mana/manaMark,
--       xp, casts, original, fights; places[i].mark / .source for a place from the part; why.measured
--     item: hidden, hiddenWhy, armor, dps, numbersMark, durability, durabilityPlayers, durabilityMark; droppedBy rows
--       nameMark, nameSource, holderFrom, spellName; soldBy rows nameMark; why.measured
--
-- Every record it reads from a part is shared; the rows it makes are its own (cached: do not change them).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WD = NS.WikiData or {}
NS.WikiData = WD

local type, tonumber, tostring, pairs, ipairs, next, pcall = type, tonumber, tostring, pairs, ipairs, next, pcall
local find, match, sub, byte, gmatch = string.find, string.match, string.sub, string.byte, string.gmatch
local sort, remove, insert = table.sort, table.remove, table.insert
local min, floor = math.min, math.floor

-- How much one slice may do. Measured in tests/lua/wikidata_test.lua: every slice under 5 ms in LuaJIT, most near 1.
WD.SLICE = {
  strings = 600,    -- packed strings looked at by a scan (a plain or pattern find each)
  bytes = 80000,    -- ... and at most this many bytes of them
  decodes = 30,     -- records decoded in one slice (a scan's hits, a full index's quests or recipes)
  lines = 600,      -- drop lines parsed (an item's own list, the whole drop index)
  rows = 120,       -- rows made (names looked up) in one slice
}
WD.SLICE_MS = 2     -- with a clock (WD.setClock): a slice stops once this many ms are used (checked every few units)
WD.KEEP = 24        -- finished pages kept

-- The clock: a function returning milliseconds, passed in by the shell (in game: debugprofilestop; off-game: a test's
-- own). WikiData calls nothing of the game's itself. Without one, slices are bounded by WD.SLICE's counts alone.
local clock, t0
function WD.setClock(fn) clock = type(fn) == "function" and fn or nil end
local function overTime()
  if not t0 then return false end
  local ok, t = pcall(clock)
  return ok and type(t) == "number" and t - t0 >= WD.SLICE_MS
end
WD.PENDING = 4      -- pages waiting at once (the oldest is dropped)

WD.MARKS = {
  C = "Counted in WoW Forever by players: the number is the corpses counted",
  F = "Seen in WoW Forever by players",
  G = "Read in WoW Forever from the game's own window",
  ["~"] = "The original game's, not seen in WoW Forever",
}

local ref = KoboldDB and type(KoboldDB.reference) == "function" and KoboldDB.reference() or {}
WD.RANK = ref.rank or {}

function WD.markOf(label, n)
  if label == "open-old" then return "~" end
  if label == "game" then return "G" end
  if label == "open" then return n and "C" or "F" end
  return nil
end

local function K() local k = _G.KoboldDB return type(k) == "table" and k or nil end
local function part(name)
  local k = K()
  if not k or type(k.part) ~= "function" then return nil end
  local p = k.part(name)
  return type(p) == "table" and p or nil
end
local function raw(section, name)
  local k = K()
  local r = k and type(k.raw) == "table" and k.raw[section] or nil
  r = type(r) == "table" and r[name] or nil
  return type(r) == "table" and r or nil
end

local WHY = {
  Quests = "Kobold DB's quest data (KoboldDB_Quests) is not loaded",
  Items = "Kobold DB's item data (KoboldDB_Items) is not installed",
  Crafts = "Kobold DB's crafting data (KoboldDB_Crafts) is not installed",
  World = "Kobold DB's drop data (KoboldDB_World) is not installed",
  Text = "Kobold DB's text data (KoboldDB_Text) is not installed",
  Compendium = "Kobold DB's Compendium data (KoboldDB_Compendium) is not installed",
}
WD.WHY = WHY

---------------------------------------------------------------------------------------------------------------
-- The Compendium part (KoboldDB_Compendium, M1-053, notes/wikidata.md "2026-12-13: the Compendium part")
---------------------------------------------------------------------------------------------------------------

-- WD.READY_MADE = false: build the reverse lists as before even with the part installed (measuring, tests)
WD.READY_MADE = true
function WD.compendium() return part("Compendium") end
-- The part's ready-made lists, or nil: not installed, switched off, or refused by the part itself (listsCurrent():
-- an installed World / Crafts / Quests / Items part of another data build; then WikiData builds its own, as without)
local function readyMade()
  if WD.READY_MADE == false then return nil end
  local Cp = part("Compendium")
  if not Cp then return nil end
  if type(Cp.listsCurrent) == "function" then
    local ok, current = pcall(Cp.listsCurrent)
    if not ok or not current then return nil end
  end
  return Cp
end
WD.readyMade = readyMade

-- a guarded call into the part: its result, or nil when the part is absent, lacks the call or it fails
local function cp(fname, ...)
  local Cp = part("Compendium")
  local fn = Cp and Cp[fname]
  if type(fn) ~= "function" then return nil end
  local ok, a = pcall(fn, ...)
  if ok then return a end
  return nil
end
WD.cp = cp

-- Left out of the Compendium (closed content, junk): true, why ("closed" | "junk"), else false. A thin pass-through to
-- the part's KoboldDB.hidden; false when the part is not installed (or the call fails).
function WD.hidden(kind, id)
  local k = K()
  local fn = k and k.hidden
  if type(fn) ~= "function" then return false end
  local ok, h, why = pcall(fn, kind, id)
  if ok and h then return true, why end
  return false
end

-- Remove, in place, the rows of list whose row[field] the part leaves out as kind; nothing without the part
function WD.dropHidden(list, field, kind)
  if type(list) ~= "table" then return list end
  local n = 0
  for i = 1, #list do
    local r = list[i]
    if not (r[field] and WD.hidden(kind, r[field])) then n = n + 1 list[n] = r end
  end
  for i = #list, n + 1, -1 do list[i] = nil end
  return list
end

-- A craft the part leaves out with what it makes or needs: its product or any material left out (the workshop's
-- closed_craft rule in pack_compendium.py). C: the Crafts part. False without the part.
function WD.craftHidden(spell, C)
  if not spell or type(C) ~= "table" or type(C.recipe) ~= "function" then return false end
  local k = K()
  if not (k and type(k.hidden) == "function") then return false end
  local rc = k.recipe(spell)
  if type(rc) ~= "table" then return false end
  if rc.item and WD.hidden("item", rc.item) then return true end
  for _, m in ipairs(type(rc.materials) == "table" and rc.materials or {}) do
    local item = type(m) == "table" and (m.item or m[1]) or nil
    if item and WD.hidden("item", item) then return true end
  end
  return false
end

-- The part's fifth round (Kobold DB 2026121308; the workshop's compendium-part.md "Fifth round"), each read through
-- this one guarded path; without the part (or the call) every answer is nil / unchanged and the pages do as before.
-- A boss fight's place among its instance's fights: n (1-based), the client's OrderIndex; nil when not known
function WD.bossOrder(enc)
  local Cp = part("Compendium")
  local fn = Cp and Cp.bossOrder
  if type(fn) ~= "function" or tonumber(enc) == nil then return nil end
  local ok, n, order = pcall(fn, tonumber(enc))
  if ok and tonumber(n) then return tonumber(n), tonumber(order) end
  return nil
end
-- A boss list's rows (Dungeon.bossList's: { id, ids, order, ... }) put in place into the fights' order and numbered
-- again (row.order): by the client's OrderIndex (the part's bossOrder's second answer; the prototype's sort), then the
-- encounter number (the prototype's data order on a tie: Baron Aquanis before Aku'mai, both 0). The first answer (n,
-- the place among fights of one mode) is not used: a list mixes the modes' fights. A row the part gives no place
-- keeps its place after the placed row before it; with no row placed nothing changes. -> rows, used
function WD.orderBosses(rows)
  if type(rows) ~= "table" or #rows < 1 then return rows, false end
  local keyed, any = {}, false
  for i, r in ipairs(rows) do
    -- the row's own encounter (r.id: the one the list is keyed by); its other modes' numbers only when it has none
    -- (Sunken Temple's Avatar of Hakkar is 3583 at 1000, and 492 of another mode at -500)
    local best, bestE
    local _, o0 = WD.bossOrder(r.id)
    if o0 then best, bestE = o0, tonumber(r.id) end
    for _, e in ipairs(not best and type(r.ids) == "table" and r.ids or {}) do
      local _, o = WD.bossOrder(e)
      e = tonumber(e)
      if o and (not best or o < best or (o == best and e < bestE)) then best, bestE = o, e end
    end
    if best then any = true end
    keyed[i] = { r = r, n = best, e = bestE, i = i }
  end
  if not any then return rows, false end
  -- an unplaced row sorts just after the placed row before it
  local last, lastE = -math.huge, 0
  for _, k in ipairs(keyed) do
    if k.n then last, lastE = k.n, k.e else k.n, k.e = last, lastE + 0.5 end
  end
  sort(keyed, function(a, b)
    if a.n ~= b.n then return a.n < b.n end
    if a.e ~= b.e then return a.e < b.e end
    return a.i < b.i
  end)
  for i, k in ipairs(keyed) do rows[i] = k.r k.r.order = i end
  return rows, true
end
-- The chest a boss's loot is in ({ object ids }, The Seven, King Gordok, Prince Tortheldrin) and the chests with loot
-- standing in an open instance ({ object ids }, the original game's places); {} / nil when not known
function WD.bossChests(enc)
  local t = cp("bossChests", tonumber(enc))
  return type(t) == "table" and t or nil
end
function WD.chestsIn(instance)
  local t = cp("chestsIn", tonumber(instance))
  return type(t) == "table" and t or nil
end
-- (WD.objectDrops and WD.objectName, the chests' loot and names: below, after the row helpers they use)
-- An item seen in WoW Forever that the client has no record of: { item, name (nil for a material), craft, mark "F" }
function WD.seenItem(item)
  local r = cp("seenItem", tonumber(item))
  return type(r) == "table" and r or nil
end
-- A trainer the Quests part lacks: { npc, level_lo, level_hi, side, title, source, mark "F" }, or nil
function WD.serviceInfo(npc)
  local r = cp("serviceInfo", tonumber(npc))
  return type(r) == "table" and r or nil
end

-- A creature the Quests part lacks: its English name and source from the part (mark "F"), or nil
local function partCreature(id)
  local r = cp("creature", id)
  return type(r) == "table" and r or nil
end
-- A creature's English name: the Quests part's, else the Compendium part's; nil when neither names it (M1-050 fix
-- round: the search showed "npc 15185" for a creature only the part names). The directory already has the header.
function WD.creatureName(id, header)
  id = tonumber(id)
  if not id then return nil end
  local name = (header or WD.npcHead(id))[1]
  if type(name) ~= "string" or name == "" then
    local pc = partCreature(id)
    name = pc and pc.name
  end
  return (type(name) == "string" and name ~= "") and name or nil
end

---------------------------------------------------------------------------------------------------------------
-- Reading the first fields of a packed record without decoding the rest (names, levels)
---------------------------------------------------------------------------------------------------------------

local B_TILDE, B_LBRACK, B_LBRACE, B_COMMA, B_QUOTE, B_X = byte("~"), byte("["), byte("{"), byte(","), byte("'"), byte("x")

-- the first n top-level fields of "[a,b,...": strings and numbers; stops at a nested value. A new table.
local function head(str, n)
  local out = {}
  if type(str) ~= "string" or byte(str, 1) ~= B_LBRACK then return out end
  local pos = 2
  for i = 1, n do
    local c = byte(str, pos)
    if c == B_TILDE then
      pos = pos + 1
    elseif c == B_LBRACK or c == B_LBRACE or c == nil then
      break
    else
      local a, b = find(str, "^[%-%d%.eE+]+", pos)
      if not a then break end
      if byte(str, b + 1) == B_QUOTE then
        local len = tonumber(sub(str, a, b))
        out[i] = sub(str, b + 2, b + 1 + len)
        pos = b + 2 + len
      else
        out[i] = tonumber(sub(str, a, b))
        pos = b + 1
      end
    end
    if byte(str, pos) ~= B_COMMA then break end
    pos = pos + 1
  end
  return out
end
WD.head = head

local function npcHead(id)
  local s = raw("quests", "npcs")
  s = s and s[id] or nil
  if not s then
    local h = raw("quests", "npcsH")
    s = h and h[id] or nil
  end
  return head(s, 5)   -- name, title, minLevel, maxLevel, rank
end
WD.npcHead = npcHead

-- Home and Browse walk the same candidates, one per call. False spends a
-- slice slot on a duplicate, hidden or unnamed ID. Nil ends the walk.
-- Home only needs the ID. Browse also asks for the faction's short record.
function WD.creatureDirectory(side)
  local base, horde = raw("quests", "npcs"), raw("quests", "npcsH")
  local ids = cp("creatureIds")
  if type(ids) ~= "table" then ids = nil end
  if not (base or horde or ids) then return nil end
  local sources, seen = { base or {}, horde or {}, ids or {} }, {}
  local index, key = 1, nil
  local hidden = NS.Wiki and NS.Wiki.hidden or WD.hidden
  -- Search falls back to its placeholder-name check without the optional exclusions.
  local junkName = not WD.compendium() and NS.SearchView and NS.SearchView.junkName
  return function()
    local id
    while sources[index] do
      key = next(sources[index], key)
      if key then
        if sources[index] == ids then id = ids[key] else id = key end
        break
      end
      index = index + 1
    end
    if not sources[index] then return nil end
    if type(id) ~= "number" or id <= 0 or seen[id] then return false end
    seen[id] = true
    if hidden("creature", id) then return false end
    local packed = (side == "H" and horde and horde[id]) or (base and base[id]) or (horde and horde[id])
    local h = head(packed, side and 5 or 1)
    local name = WD.creatureName(id, h)
    if not name or (junkName and junkName(name)) then return false end
    if not side then return id end
    local map = type(packed) == "string" and tonumber(packed:match(",{(%d+):")) or nil
    if not h[1] or h[1] == "" then
      local extra, service = partCreature(id), WD.serviceInfo(id)
      map = extra and tonumber(extra.map)
      if service then h[2], h[3], h[4] = service.title, service.level_lo, service.level_hi or service.level_lo end
      if not h[3] then
        local kind = cp("kind", id)
        if type(kind) == "table" then h[3], h[4] = kind.lv_lo, kind.lv_hi end
      end
    end
    return { id = id, name = name, title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5], map = map }
  end
end

local function objectName(id)
  local s = raw("quests", "objects")
  s = s and s[id] or nil
  if not s then
    local h = raw("quests", "objectsH")
    s = h and h[id] or nil
  end
  return head(s, 1)[1]
end
-- What the id of a gathering line is: holder ("creature" | "object"), guessed (true when no shipped table said so)
local function holderOf(g, id)
  if g == "skin" or g == "pick" then return "creature", false end
  if g == "open" then return "object", false end
  if objectName(id) then return "object", false end
  if npcHead(id)[1] then return "creature", false end
  return "object", true
end
WD.holderOf = holderOf

-- The name of what a drop line comes from, by its real kind: name, nameKnown (false: "creature 123", not shipped)
local function holderName(holder, id)
  local name
  if holder == "creature" then
    name = npcHead(id)[1]
    if not name then local pc = partCreature(id) name = pc and pc.name end
  else name = objectName(id) end
  if name then return name, true end
  return holder .. " " .. tostring(id), false
end

-- Keep the selector's conditions on both directions before merging methods.
-- Current packed lines omit them. Never apply a conditional count to a plain row.
function WD.resolveDrop(item, npc, row, evidence)
  row.quest, row.group, row.difficulty = evidence.quest, evidence.group, evidence.difficulty
  if NS.DB and NS.DB.dropRate then
    row.chance = NS.DB.dropRate(item, npc, row.how, row, evidence)
  end
end

local function itemHead(id)
  local s = raw("items", "item")
  return head(s and s[id] or nil, 4)   -- name, description, quality, class
end
local function questHead(id)
  local s = raw("quests", "quests")
  s = s and s[id] or nil
  if not s then
    local h = raw("quests", "questsH")
    s = h and h[id] or nil
  end
  return head(s, 2)   -- name, level
end

-- a ui map's zone name: the core's zone "m<map>", else the zone whose record names that map
local zoneOfMap
local function zoneName(map)
  local k = K()
  if not k or type(k.zone) ~= "function" then return nil end
  local z = k.zone("m" .. tostring(map))
  if z and z.name then return z.name end
  if not zoneOfMap then
    zoneOfMap = {}
    if type(k.zones) == "function" then
      for _, key in ipairs(k.zones()) do
        local r = k.zone(key)
        if r and r.map and r.name and zoneOfMap[r.map] == nil then zoneOfMap[r.map] = r.name end
      end
    end
  end
  return zoneOfMap[tonumber(map)]
end

---------------------------------------------------------------------------------------------------------------
-- Drop lines (the World part's format, World.lua)
---------------------------------------------------------------------------------------------------------------

local DROP_SOURCE_DEFAULT = { e = { "eg-link", "open" }, l = { "polestar", "open" }, c = { "cmangos", "open-old" },
  q = { "pfquest", "open-old" }, d = { "droptables", "open" } }
local HOW_DEFAULT = { k = "kill", i = "item", o = "object", s = "skin", p = "pick", f = "fish" }
local function dropSource(code)
  local W = part("World")
  local t = W and W.DROP_SOURCE or DROP_SOURCE_DEFAULT
  return t[code]
end
local function howName(h)
  local W = part("World")
  local t = W and W.HOW or HOW_DEFAULT
  return t[h]
end

-- one line "<how><id><letter><chance>[n<count>]" (or "x<spell>_..."): how, id, spell, letter, chance, n
local function dropLine(e)
  local spell, rest = match(e, "^x(%d+)_(.+)$")
  local how, id, code, chance, tail = match(rest or e, "^(%a?)(%d+)(%a)([%d.]*)(.*)$")
  if not id then return nil end
  return spell and "spell" or howName(how), tonumber(id), tonumber(spell), code, tonumber(chance),
    tonumber(match(tail, "^n(%d+)$"))
end

-- Gathering lines. EG Link files skinning, mining, herb gathering, opening ... under the SPELL cast ("x8613_113...":
-- Skinning on creature 113), with no letter saying whether the id after it is a creature or an object (the two id
-- ranges overlap: 119 is Longsnout and Abercrombie's Crate). The core groups these spells using the same
-- client spell names as the Compendium drop index.
--   skin, pick: the id is a creature (a corpse is skinned, a pocket picked)
--   mine, herb: an object (a node) when the id is a shipped object, else a creature (a corpse gathered) when it is a
--               shipped creature, else an object whose name is not known
--   open:       an object (a chest, a crate, a box) always
--   spell:      any other spell: object if shipped as one, else creature if shipped as one, else object
WD.GATHER = ref.gather or {}
-- the title of each drop block on a creature page, in page order
WD.DROP_BLOCKS = {
  { how = "kill", title = "Drops" }, { how = "skin", title = "Skinning" }, { how = "pick", title = "Pickpocketing" },
  { how = "mine", title = "Mining" }, { how = "herb", title = "Herb gathering" },
  { how = "spell", title = "Gathered with a spell" },
}
function WD.gatherKind(spell) return WD.GATHER[tonumber(spell)] or "spell" end

-- What a gathering line is (M1-053): how ("skin" | "pick" | "mine" | "herb" | "open" | "spell"), holder ("creature" |
-- "object"), guessed (true: no table said so), from ("part": the Compendium part's spell table, EG Link's evidence;
-- "guess": WD.GATHER and WD.holderOf above, kept as the fallback when the part is absent or lacks the spell), and
-- the spell's name when the part has it. The part's table is used whatever WD.READY_MADE says.
local function gatherOf(spell, id)
  local g = cp("gather", spell)
  if type(g) == "table" and type(g.how) == "string" then
    local h = cp("gatherHolder", spell, id)
    if h == "creature" or h == "object" then return g.how, h, false, "part", g.name end
  end
  local how = WD.gatherKind(spell)
  local h, guessed = holderOf(how, id)
  return how, h, guessed, "guess", nil
end
WD.gatherOf = gatherOf

local byChanceTie
local function byChance(a, b)
  local x, y = a.chance, b.chance
  if x ~= y then
    if x == nil then return false end
    if y == nil then return true end
    return x > y
  end
  local p, q = a.item or a.id or 0, b.item or b.id or 0
  if p ~= q then return p < q end
  return byChanceTie(a, b)
end
byChanceTie = function(a, b)
  if (a.how or "") ~= (b.how or "") then return (a.how or "") < (b.how or "") end
  if (a.spell or 0) ~= (b.spell or 0) then return (a.spell or 0) < (b.spell or 0) end
  if (a.source or "") ~= (b.source or "") then return (a.source or "") < (b.source or "") end
  return (a.shared and 1 or 0) < (b.shared and 1 or 0)
end
local function byName(a, b)
  local x, y = a.name, b.name
  if x ~= y then
    if x == nil then return false end
    if y == nil then return true end
    return x < y
  end
  return (a.item or a.npc or a.spell or 0) < (b.item or b.npc or b.spell or 0)
end
local function byLevel(a, b)
  local x, y = a.level, b.level
  if x ~= y then
    if x == nil then return false end
    if y == nil then return true end
    return x < y
  end
  if a.quest ~= b.quest then return a.quest < b.quest end
  return (a.role or "") < (b.role or "")
end
WD.sorts = { byChance = byChance, byName = byName, byLevel = byLevel }

-- A chest's (an object's) drops as page rows { item, name, quality, how = "object", chance, n, label, source, mark },
-- highest chance first, left-out items out; nil without the part (the part's dropsBy("object"), fifth round). Kept per
-- object, at most WD.KEEP_CHESTS lists (a dungeon has up to about a dozen chests)
WD.KEEP_CHESTS = 16
local objectDropsKept, objectDropsN = {}, 0
function WD.objectDrops(object)
  object = tonumber(object)
  if not object then return nil end
  local hit = objectDropsKept[object]
  if hit then return hit end
  local list = cp("dropsBy", "object", object)
  if type(list) ~= "table" then return nil end
  local out = {}
  for _, r in ipairs(list) do
    if type(r) == "table" and r.item and not WD.hidden("item", r.item) then
      local ih = itemHead(r.item)
      local row = { item = r.item, name = ih[1], quality = ih[3], how = "object", chance = tonumber(r.chance),
        n = tonumber(r.n), label = r.label, source = r.source, mark = WD.markOf(r.label, r.n), shared = r.shared }
      -- M1-224: the chance shown is DB.dropRate's (too few samples: none), the same on every page that lists the chest
      WD.resolveDrop(r.item, object, row, r)
      out[#out + 1] = row
    end
  end
  sort(out, byChance)
  if objectDropsN >= WD.KEEP_CHESTS then objectDropsKept, objectDropsN = {}, 0 end
  objectDropsKept[object], objectDropsN = out, objectDropsN + 1
  return out
end
-- A chest's name (the Quests part's objects), or nil
function WD.objectName(object) return tonumber(object) and objectName(tonumber(object)) or nil end

---------------------------------------------------------------------------------------------------------------
-- Scans: a resumable walk over one or more packed tables, a bounded slice each call
---------------------------------------------------------------------------------------------------------------

local sizes = setmetatable({}, { __mode = "k" })
local function sizeOf(t)
  local n = sizes[t]
  if n then return n end
  n = 0
  for _ in pairs(t) do n = n + 1 end
  sizes[t] = n
  return n
end

-- A scan phase: test(str, key) -> true when the string may hold the id (cheap); hit(key, str, job) does the work
-- for a candidate (a decode). Returns a phase function(job) -> done, progress.
local function scanPhase(tables, test, hit)
  local ti, k, seen, total = 1, nil, 0, nil
  return function(job)
    if not total then
      total = 0
      for _, t in ipairs(tables) do total = total + sizeOf(t) end
    end
    local S = WD.SLICE
    local n, bytes, hits = 0, 0, 0
    while ti <= #tables do
      local t = tables[ti]
      local v
      k, v = next(t, k)
      if k == nil then
        ti = ti + 1
      else
        seen = seen + 1
        n = n + 1
        if type(v) == "string" then
          bytes = bytes + #v
          if test(v, k) then
            hits = hits + 1
            hit(k, v, job, t)
          end
        end
        if n >= S.strings or bytes >= S.bytes or hits >= S.decodes or (n % 16 == 0 and overTime()) then
          return false, total > 0 and seen / total or 1
        end
      end
    end
    return true, 1
  end
end

-- a row phase: make(i) for i = 1..count() in slices, then finish()
local function rowPhase(count, make, finish)
  local i = 0
  return function()
    local c = count()
    local stop = min(c, i + WD.SLICE.rows)
    while i < stop do
      i = i + 1
      make(i)
      if i % 16 == 0 and overTime() then break end
    end
    if i >= c then
      if finish then finish() end
      return true, 1
    end
    return false, c > 0 and i / c or 1
  end
end

---------------------------------------------------------------------------------------------------------------
-- The finders: one id's reverse list, by a scan (or from a whole index when it is ready)
---------------------------------------------------------------------------------------------------------------

local IDX = {}          -- name -> { state, progress, data, job, entries }
local function index(name)
  local x = IDX[name]
  return x and x.state == "ready" and x.data or nil
end

-- Is the drop line starting at `a` a real start (at the string's start or after a comma)?
local function lineStart(s, a) return a == 1 or byte(s, a - 1) == B_COMMA end
local function lineAt(s, a)
  local e = find(s, ",", a, true)
  return sub(s, a, (e or #s + 1) - 1)
end

-- what one creature drops (kill, skin, pick): raw lines { item, how, chance, n, code, shared } into out.
-- onlyShared: Drop Tables' share-alike file alone (the Compendium part ships every other line ready-made)
local function dropsScan(npc, out, onlyShared)
  local tables, shared = {}, {}
  for i, name in ipairs({ "drops", "dropsShared" }) do
    local t = raw("world", name)
    if t and (i == 2 or not onlyShared) then tables[#tables + 1] = t; shared[t] = (i == 2) end
  end
  local pat, xpat = "[ksp]" .. npc .. "%a", "_" .. npc .. "%a"
  -- the start of the gathering line "x<spell>_<npc>..." whose "_" is at u, or nil
  local function spellStart(s, u)
    local b = u - 1
    while true do
      local c = byte(s, b)
      if not c or c < 48 or c > 57 then break end
      b = b - 1
    end
    if b < u - 1 and byte(s, b) == B_X and lineStart(s, b) then return b end
    return nil
  end
  return scanPhase(tables, function(s)
    local a = find(s, pat)
    while a do
      if lineStart(s, a) then return true end
      a = find(s, pat, a + 1)
    end
    a = find(s, xpat)
    while a do
      if spellStart(s, a) then return true end
      a = find(s, xpat, a + 1)
    end
    return false
  end, function(item, s, _, t)
    local a = find(s, pat)
    while a do
      if lineStart(s, a) then
        local how, id, spell, code, chance, n = dropLine(lineAt(s, a))
        if id == npc and not spell then
          out[#out + 1] = { item = item, how = how, chance = chance, n = n, code = code, shared = shared[t] or nil }
        end
      end
      a = find(s, pat, a + 1)
    end
    a = find(s, xpat)
    while a do
      local b = spellStart(s, a)
      if b then
        local _, id, spell, code, chance, n = dropLine(lineAt(s, b))
        local g, holder = nil, nil
        if id == npc and spell then g, holder = gatherOf(spell, id) end
        if holder == "creature" then
          out[#out + 1] = { item = item, how = g, spell = spell, chance = chance, n = n, code = code,
            shared = shared[t] or nil }
        end
      end
      a = find(s, xpat, a + 1)
    end
  end)
end

---------------------------------------------------------------------------------------------------------------
-- Whole reverse indexes (built in slices; for measuring and for a session that opens many pages)
---------------------------------------------------------------------------------------------------------------

local BUILDERS = {}

-- drops: "<how><id>" -> flat { item, chance|false, n|false, code (letter, "*" after it for the shared file), ... }
BUILDERS.drops = function()
  local tables = {}
  for i, name in ipairs({ "drops", "dropsShared" }) do
    local t = raw("world", name)
    if t then tables[#tables + 1] = { t = t, shared = i == 2 } end
  end
  local data, entries = {}, 0
  local ti, k, s, pos, seen, total = 1, nil, nil, 1, 0, nil
  return function()
    if not total then
      total = 0
      for _, x in ipairs(tables) do total = total + sizeOf(x.t) end
    end
    local lines = 0
    while ti <= #tables do
      local x = tables[ti]
      if not s then
        local v
        k, v = next(x.t, k)
        if k == nil then
          ti = ti + 1
        else
          seen = seen + 1
          s, pos = type(v) == "string" and v or nil, 1
        end
      else
        local e = find(s, ",", pos, true)
        -- parsed in place: a string a line (about 250,000) made Lua's string table double mid-build, one 7 ms slice
        -- on a cold run. Only the small repeated pieces (ids, rates, letters) become strings.
        local p2, spell = pos, nil
        local _, xb, sp = find(s, "^x(%d+)_", pos)
        if xb then spell, p2 = sp, xb + 1 end
        local _, b, h, idS, code, chS = find(s, "^(%a?)(%d+)(%a)([%d.]*)", p2)
        local id = idS and tonumber(idS)
        if id and e and b >= e then id = nil end
        local chance, n
        if id then
          chance = tonumber(chS)
          local _, nb, nS = find(s, "^n(%d+)", b + 1)
          if nS and (nb + 1 == (e or #s + 1)) then n = tonumber(nS) end
        end
        if id then
          local hk = spell and ("x" .. spell .. "_" .. h) or h
          -- bucketed by id / 1024: no table grows past ~1,000 keys, so no rehash stalls one slice
          local byHow = data[hk]
          if not byHow then byHow = {} data[hk] = byHow end
          local bk = floor(id / 1024)
          local bucket = byHow[bk]
          if not bucket then bucket = {} byHow[bk] = bucket end
          local l = bucket[id]
          if not l then l = {} bucket[id] = l entries = entries + 1 end
          local m = #l
          l[m + 1], l[m + 2], l[m + 3], l[m + 4] = k, chance or false, n or false, x.shared and (code .. "*") or code
        end
        if e then pos = e + 1 else s = nil end
        lines = lines + 1
        if lines >= WD.SLICE.lines or (lines % 32 == 0 and overTime()) then
          return false, total > 0 and seen / total or 1
        end
      end
    end
    return true, 1, data, entries
  end
end

-- sells: npc -> flat { item, code, stock|false, limited|false, ... }
BUILDERS.sells = function()
  local t = raw("crafts", "sellers") or {}
  local data, entries = {}, 0
  local k, seen, total = nil, 0, nil
  local decode = K() and K().decode
  return function()
    total = total or sizeOf(t)
    local n = 0
    while true do
      local v
      k, v = next(t, k)
      if k == nil then return true, 1, data, entries end
      seen = seen + 1
      local rows = decode and decode(v)
      for _, r in ipairs(type(rows) == "table" and rows or {}) do
        local npc = r[1]
        if npc then
          local l = data[npc]
          if not l then l = {} data[npc] = l entries = entries + 1 end
          local m = #l
          l[m + 1], l[m + 2], l[m + 3], l[m + 4] = k, r[2] or false, r[3] or false, r[4] == 1
        end
      end
      n = n + 1
      if n >= WD.SLICE.decodes * 4 or (n % 16 == 0 and overTime()) then return false, total > 0 and seen / total or 1 end
    end
  end
end

-- the quest roles of one decoded quest record: calls put(kind ("npc" | "object" | "item"), id, role)
local QF
local function questFields()
  if QF then return QF end
  local Q = part("Quests")
  local f = Q and Q.QUEST_FIELDS
  if type(f) ~= "table" then return nil end
  QF = {}
  for i, name in ipairs(f) do QF[name] = i end
  return QF
end
local function questRoles(rec, put)
  local f = questFields()
  if not f or type(rec) ~= "table" then return end
  local st, en = rec[f.starts], rec[f.ends]
  if type(st) == "table" then
    for _, id in ipairs(st[1] or {}) do put("npc", id, "starts") end
    for _, id in ipairs(st[2] or {}) do put("object", id, "starts") end
    for _, id in ipairs(st[3] or {}) do put("item", id, "starts") end
  end
  if type(en) == "table" then
    for _, id in ipairs(en[1] or {}) do put("npc", id, "ends") end
    for _, id in ipairs(en[2] or {}) do put("object", id, "ends") end
  end
  for _, o in ipairs(type(rec[f.objectives]) == "table" and rec[f.objectives] or {}) do
    local kind = o[1]
    if kind == "npc" or kind == "credit" then put("npc", o[2], "objective")
    elseif kind == "object" then put("object", o[2], "objective")
    elseif kind == "item" then put("item", o[2], "objective") end
  end
  for _, id in ipairs(type(rec[f.needItems]) == "table" and rec[f.needItems] or {}) do put("item", id, "need") end
  if rec[f.sourceItem] then put("item", rec[f.sourceItem], "given") end
  local rw = rec[f.reward]
  if type(rw) == "table" then
    for _, it in ipairs(rw[2] or {}) do put("item", type(it) == "table" and it[1] or it, "reward") end
    for _, it in ipairs(rw[3] or {}) do put("item", type(it) == "table" and it[1] or it, "choice") end
  end
end

-- quests: kind -> id -> flat { quest, role, side ("A" | "H" | "AH"), ... }
BUILDERS.quests = function()
  local data, entries = { npc = {}, object = {}, item = {} }, 0
  local tables = {}
  local qa, qh = raw("quests", "quests"), raw("quests", "questsH")
  if qa then tables[#tables + 1] = { t = qa, side = "A" } end
  if qh then tables[#tables + 1] = { t = qh, side = "H" } end
  local decode = K() and K().decode
  local ti, k, seen, total = 1, nil, 0, nil
  return function()
    if not total then
      total = 0
      for _, x in ipairs(tables) do total = total + sizeOf(x.t) end
    end
    local n = 0
    while ti <= #tables do
      local x = tables[ti]
      local v
      k, v = next(x.t, k)
      if k == nil then
        ti = ti + 1
      else
        seen = seen + 1
        local quest = k
        -- questsH holds only the Horde records that differ: an Alliance record with none is both sides' ("AH")
        local side = x.side
        if side == "A" and not (qh and qh[quest]) then side = "AH" end
        questRoles(decode and decode(v), function(kind, id, role)
          local byId = data[kind]
          local l = byId[id]
          if not l then l = {} byId[id] = l entries = entries + 1 end
          for j = 1, #l, 3 do
            if l[j] == quest and l[j + 1] == role then
              if l[j + 2] ~= side then l[j + 2] = "AH" end
              return
            end
          end
          local m = #l
          l[m + 1], l[m + 2], l[m + 3] = quest, role, side
        end)
        n = n + 1
        if n >= WD.SLICE.decodes or (n % 4 == 0 and overTime()) then return false, total > 0 and seen / total or 1 end
      end
    end
    return true, 1, data, entries
  end
end

-- recipes: { makes = { [item] = { spell, ... } }, uses = { [item] = { spell, count, ... } } }
local RF
local function recipeFields()
  if RF then return RF end
  local f = raw("crafts", "fields")
  f = f and f.recipe
  if type(f) ~= "table" then return nil end
  RF = {}
  for i, name in ipairs(f) do RF[name] = i end
  return RF
end
BUILDERS.recipes = function()
  local t = raw("crafts", "recipe") or {}
  local data, entries = { makes = {}, uses = {} }, 0
  local decode = K() and K().decode
  local k, seen, total = nil, 0, nil
  return function()
    total = total or sizeOf(t)
    local f = recipeFields()
    local n = 0
    while f do
      local v
      k, v = next(t, k)
      if k == nil then break end
      seen = seen + 1
      local r = decode and decode(v)
      if type(r) == "table" then
        local item = r[f.item]
        if item then
          local l = data.makes[item]
          if not l then l = {} data.makes[item] = l entries = entries + 1 end
          l[#l + 1] = k
        end
        for _, m in ipairs(type(r[f.materials]) == "table" and r[f.materials] or {}) do
          local l = data.uses[m[1]]
          if not l then l = {} data.uses[m[1]] = l entries = entries + 1 end
          l[#l + 1], l[#l + 2] = k, m[2]
        end
      end
      n = n + 1
      if n >= WD.SLICE.decodes * 2 or (n % 8 == 0 and overTime()) then return false, total > 0 and seen / total or 1 end
    end
    return true, 1, data, entries
  end
end

---------------------------------------------------------------------------------------------------------------
-- The queue
---------------------------------------------------------------------------------------------------------------

local queue = {}       -- jobs: pages (front) then builds
local pages = {}       -- "creature:12" -> facts (finished or waiting)
local pageOrder = {}   -- finished page keys, oldest first

local function keep(key)
  for i, k in ipairs(pageOrder) do if k == key then remove(pageOrder, i) break end end
  pageOrder[#pageOrder + 1] = key
  while #pageOrder > WD.KEEP do
    local old = remove(pageOrder, 1)
    pages[old] = nil
  end
end

-- run one slice of a job; true when it finished
local function runJob(job)
  if job.build then
    local done, p, data, entries = job.fn()
    local x = IDX[job.build]
    x.state, x.progress = done and "ready" or "building", p or 0
    if done then x.data, x.entries = data, entries or 0 end
    return done, x.progress
  end
  local facts = job.facts
  while job.phase <= #job.phases do
    local ph = job.phases[job.phase]
    local ok, done, p = pcall(ph.fn, job)
    if not ok then
      facts.why[ph.block] = "could not be read: " .. tostring(done)
      facts[ph.block] = nil
      done, p = true, 1
    end
    if done then
      job.phase = job.phase + 1
      local last = true
      for j = job.phase, #job.phases do if job.phases[j].block == ph.block then last = false break end end
      if last then facts.wait[ph.block] = nil end
      facts.progress = (job.phase - 1) / #job.phases
      if job.phase > #job.phases then break end
      return false, facts.progress
    end
    facts.progress = (job.phase - 1 + (p or 0)) / #job.phases
    return false, facts.progress
  end
  facts.ready, facts.progress = true, 1
  keep(job.key)
  return true, 1
end

function WD.step()
  local job = queue[1]
  if not job then return false, 1 end
  if clock then
    local ok, t = pcall(clock)
    t0 = ok and type(t) == "number" and t or nil
  end
  local done, p = runJob(job)
  t0 = nil
  if done then
    for i, j in ipairs(queue) do if j == job then remove(queue, i) break end end
  end
  return #queue > 0, p
end

function WD.busy() return #queue > 0 end

-- the Compendium part's ready-made list for each index (M1-053): with the part, nothing is built
local READY_LIST = { drops = "dropsBy", sells = "sellsBy", quests = "questsOf", recipes = "recipesOf" }

function WD.build(name)
  if not BUILDERS[name] then return false end
  local x = IDX[name]
  if x and (x.state == "ready" or x.state == "queued" or x.state == "building") then return true end
  if readyMade() then
    -- the part ships this list turned round: "ready" at once, no data of ours (pages read the part)
    local Cp = part("Compendium")
    local counts = type(Cp.counts) == "table" and Cp.counts or {}
    IDX[name] = { state = "ready", progress = 1, entries = tonumber(counts[READY_LIST[name]]) or 0, fromPart = true }
    return true
  end
  IDX[name] = { state = "queued", progress = 0 }
  queue[#queue + 1] = { build = name, fn = BUILDERS[name]() }
  return true
end

-- state, progress, entries, fromPart (true: the Compendium part's ready-made list, nothing built)
function WD.index(name)
  local x = IDX[name]
  if not x then return "none", 0, 0 end
  return x.state, x.progress or 0, x.entries or 0, x.fromPart or nil
end

local spellKeyList   -- the part's gathering spells (worked out on first use)

-- The gathering spells the part's dropsBy is filed under ("x<spell>"), ascending; {} without the part
function WD.gatherSpells()
  if spellKeyList then return spellKeyList end
  local d = raw("compendium", "dropsBy")
  local l = {}
  for key in pairs(d or {}) do
    local sp = type(key) == "string" and tonumber(match(key, "^x(%d+)$"))
    if sp then l[#l + 1] = sp end
  end
  sort(l)
  if d then spellKeyList = l end
  return l
end

-- The local Items and Skinning lists read the reverse index directly. Include the same spell records
-- as the wiki before choosing a rate for skinning or picking pockets. Never edit the part's cached rows.
local function byItem(r) return r.item end
function WD.gatheredDrops(npc, how, base)
  if #base == 0 then return base end
  local d = raw("compendium", "dropsBy")
  if not (d and NS.Wiki and NS.Wiki.mergeLines and readyMade()) then return base end
  local rows, listed
  for _, spell in ipairs(WD.gatherSpells()) do
    local t = d["x" .. spell]
    if t and t[npc] and gatherOf(spell, npc) == how then
      if not rows then
        rows, listed = {}, {}
        for _, r in ipairs(base) do rows[#rows + 1] = r listed[r.item] = true end
      end
      for _, r in ipairs(cp("dropsBy", "spell", npc, spell) or {}) do
        -- A spell record may also contain ordinary loot. Only resolve items the method lists.
        if listed[r.item] then
          rows[#rows + 1] = { item = r.item, chance = r.chance, label = r.label, source = r.source,
            mark = WD.markOf(r.label, r.n), n = r.n }
        end
      end
    end
  end
  if rows then return NS.Wiki.mergeLines(rows, byItem) end
  return base
end

-- The forever-db vendor lines of one npc (the part's sellsBy has none: they ship in KoboldDB_Crafts only, and only
-- for recipe items): Crafts' sellers of each recipe item, a plain find for the npc, decode only the hits. Appended to
-- `hits` as { item, code = "f", stock, limited }. About 2,000 lookups, no reverse list kept.
function WD.foreverDbSells(npc, hits)
  local sellers, items = raw("crafts", "sellers"), raw("crafts", "recipeItem")
  local k = K()
  if not sellers or not items or not k or type(k.decode) ~= "function" then return hits end
  local needle = "[" .. npc .. ","
  for item in pairs(items) do
    local s = sellers[item]
    if type(s) == "string" and find(s, needle, 1, true) then
      for _, r in ipairs(k.decode(s) or {}) do
        if r[1] == npc and r[2] == "f" then
          hits[#hits + 1] = { item = item, code = "f", stock = r[3], limited = r[4] == 1 or nil }
        end
      end
    end
  end
  return hits
end
function WD.reset()
  queue, pages, pageOrder, IDX = {}, {}, {}, {}
  zoneOfMap, QF, RF = nil, nil, nil
  spellKeyList = nil
  objectDropsKept, objectDropsN = {}, 0
end

-- Stop the work of a page that is still waiting: WD.cancel(facts) or WD.cancel("creature" | "item", id) (every side).
-- Its table is marked cancelled and never filled further; asking for the page again makes a new one. A finished page
-- stays kept (it costs no work). Returns how many waiting pages were stopped.
function WD.cancel(a, id)
  local n = 0
  id = tonumber(id)
  for i = #queue, 1, -1 do
    local j = queue[i]
    if j.facts and (j.facts == a or (type(a) == "string" and j.facts.kind == a and j.facts.id == id)) then
      remove(queue, i)
      j.facts.cancelled = true
      if pages[j.key] == j.facts then pages[j.key] = nil end
      n = n + 1
    end
  end
  return n
end

-- THE one check every kept list of the Compendium's pages uses (fix round of the wiring review, 2026-12-13; additive):
-- WD.dataOf() is what a list is read from now: the Compendium part's table, else Kobold DB's core, else false. A list
-- keeps it (kept.of = WD.dataOf()) and is thrown away when WD.stale(kept): read before the part arrived (late, on
-- demand), or from another Kobold DB (a reload). WD.stale(nil) is false (nothing kept).
function WD.dataOf() return part("Compendium") or K() or false end
function WD.stale(kept) return type(kept) == "table" and kept.of ~= WD.dataOf() end

-- what a page's facts were read from. A page read before the part loaded lacks its facts; it is not handed out again
-- once the part is there (wiring round, 2026-12-13)
local function questKey(opts)
  local M = NS.Model
  return M and type(M.questVisibilityKey) == "function" and M.questVisibilityKey(opts and opts.env) or nil
end

local function open(key, facts, phases, opts)
  facts.of = WD.dataOf()
  facts.questKey, facts.hiddenFn = questKey(opts), WD.hidden
  local job = { key = key, facts = facts, phases = phases, phase = 1 }
  for _, ph in ipairs(phases) do facts.wait[ph.block] = true end
  if opts and opts.now then
    t0 = nil
    while not runJob(job) do end
    return facts
  end
  -- the page opened last goes first; at most WD.PENDING pages wait
  insert(queue, 1, job)
  local waiting = 0
  for i = 1, #queue do
    local j = queue[i]
    if j and j.facts then
      waiting = waiting + 1
      if waiting > WD.PENDING then
        j.facts.dropped = true
        remove(queue, i)
        pages[j.key] = nil
        break
      end
    end
  end
  return facts
end

local function cached(key, opts)
  local f = pages[key]
  if not f then return nil end
  if WD.stale(f) or f.questKey ~= questKey(opts) or f.hiddenFn ~= WD.hidden then
    -- read from other parts: forgotten (a waiting job of it is cancelled: it fills nothing late)
    for i, j in ipairs(queue) do if j.facts == f then remove(queue, i) break end end
    f.cancelled = true
    pages[key] = nil
    return nil
  end
  if f.ready then return f end
  for i, j in ipairs(queue) do
    if j.facts == f then
      if opts and opts.now then
        -- asked to finish now: run its job to the end
        t0 = nil
        while not runJob(j) do end
        remove(queue, i)
      elseif i > 1 then
        -- asked again while it waits: it goes to the front
        remove(queue, i)
        insert(queue, 1, j)
      end
      break
    end
  end
  return f
end

---------------------------------------------------------------------------------------------------------------
-- A creature's page
---------------------------------------------------------------------------------------------------------------

-- A read done when a page opens, guarded: a damaged or half-written data file gives the blocks nil with a reason
-- in facts.why, never an error. True when the read went through.
local function guard(f, blocks, fn)
  local ok, err = pcall(fn)
  if ok then return true end
  for _, b in ipairs(blocks) do
    if b ~= "basic" then f[b] = nil end
    f.why[b] = "could not be read: " .. tostring(err)
  end
  return false
end
WD.guard = guard

local function plainHas(s, digits)
  -- a plain find of the id's digits not inside a longer number
  local a, b = find(s, digits, 1, true)
  while a do
    local before, after = byte(s, a - 1), byte(s, b + 1)
    if not (before and before >= 48 and before <= 57) and not (after and after >= 48 and after <= 57) then return true end
    a, b = find(s, digits, b + 1, true)
  end
  return false
end

-- the quests one npc / object / item is in: rows { quest, role, side } into out, by scan or by index
local function questPhases(kind, id, out, block, env)
  local phases = {}
  local found = {}
  local function put(quest, role, side)
    local wiki = NS.Wiki
    if wiki and type(wiki.hidden) == "function" then
      if wiki.hidden("quest", quest, env) then return end
    elseif WD.hidden("quest", quest) then return end
    local key = quest .. ":" .. role
    local r = found[key]
    if r then
      if r.side ~= side then r.side = "AH" end
      return
    end
    r = { quest = quest, role = role, side = side }
    found[key] = r
    out[#out + 1] = r
  end
  local scan, supplement
  phases[#phases + 1] = { block = block, fn = function(job)
    if supplement then return supplement() end
    local Cr = readyMade()
    if Cr and type(Cr.questsOf) == "function" then
      -- the part's ready-made list (M1-053): one decode
      for _, r in ipairs(Cr.questsOf(kind, id) or {}) do put(r.quest, r.role, r.side or "AH") end
      -- Packed lists omit most marked quests. Check only those records, a slice
      -- at a time, and use the fallback's exact role and faction decoding.
      local d = NS.DB
      local marked = d and type(d.notInGameIds) == "function" and d.notInGameIds()
      if not marked or #marked == 0 then return true, 1 end
      local qa, qh = raw("quests", "quests"), raw("quests", "questsH")
      local digits, decode = tostring(id), K().decode
      supplement = rowPhase(function() return #marked end, function(i)
        local quest = marked[i]
        local function inspect(s, side)
          if not s or not plainHas(s, digits) then return end
          questRoles(decode(s), function(k2, id2, role)
            if k2 == kind and id2 == id then put(quest, role, side) end
          end)
        end
        inspect(qa and qa[quest], (qh and qh[quest]) and "A" or "AH")
        inspect(qh and qh[quest], "H")
      end)
      return supplement()
    end
    local x = index("quests")
    if x then
      local l = x[kind][id] or {}
      for j = 1, #l, 3 do put(l[j], l[j + 1], l[j + 2]) end
      return true, 1
    end
    if not scan then
      local tables, sideOf = {}, {}
      local qa, qh = raw("quests", "quests"), raw("quests", "questsH")
      if qa then tables[#tables + 1] = qa sideOf[qa] = "A" end
      if qh then tables[#tables + 1] = qh sideOf[qh] = "H" end
      local digits = tostring(id)
      local decode = K().decode
      scan = scanPhase(tables, function(s) return plainHas(s, digits) end, function(quest, s, _, t)
        -- questsH holds only the Horde records that differ: an Alliance record with none is both sides' ("AH")
        local side = (t == qh) and "H" or ((qh and qh[quest]) and "A" or "AH")
        questRoles(decode(s), function(k2, id2, role)
          if k2 == kind and id2 == id then put(quest, role, side) end
        end)
      end)
    end
    return scan(job)
  end }
  -- names and levels
  phases[#phases + 1] = { block = block, fn = rowPhase(function() return #out end, function(i)
    local r = out[i]
    local h = questHead(r.quest)
    r.name, r.level = h[1], h[2]
    if r.side == "AH" then r.side = nil end
  end, function() sort(out, byLevel) end) }
  return phases
end

-- Only the selected drop needs a fallback scan without the optional index.
-- The caller owns the continuation, so a new selection drops the old scan.
function WD.itemQuestReader(id, env)
  local rows = {}
  local scan = questPhases("item", id, rows, "quests", env)[1]
  return function()
    if scan.fn() then return rows end
  end
end

-- a spell school mask as names, lowest bit first (the part's casts give the mask; KoboldDB's notes name the bits)
WD.SCHOOLS = ref.schools or {}
function WD.schoolNames(mask)
  mask = tonumber(mask)
  if not mask or mask <= 0 then return nil end
  local out = {}
  for _, s in ipairs(WD.SCHOOLS) do
    if floor(mask / s[1]) % 2 == 1 then out[#out + 1] = s[2] end
  end
  return #out > 0 and out or nil
end

-- the boss fights the Maps part names (the game's encounter table) after a creature's name: { { encounter, map } }
-- or nil. A plain find in the packed boss lists ("<numbers>|<name>|..."), nothing decoded, nothing kept.
local function fightsNamed(name)
  local t = raw("maps", "dungeonBosses")
  if not t or type(name) ~= "string" or name == "" then return nil end
  local out
  local needle = "|" .. name
  for map, s in pairs(t) do
    if type(s) == "string" then
      local a, b = find(s, needle, 1, true)
      while a do
        local c = byte(s, b + 1)
        if c == nil or c == 124 or c == 59 then          -- the name ends there: the end, "|" or ";"
          local st = a - 1
          while st > 0 and byte(s, st) ~= 59 do st = st - 1 end
          local nums = sub(s, st + 1, a - 1)
          if find(nums, "^[%d+]+$") then
            for e in gmatch(nums, "%d+") do
              out = out or {}
              out[#out + 1] = { encounter = tonumber(e), map = tonumber(map) or map }
            end
          end
        end
        a, b = find(s, needle, b + 1, true)
      end
    end
  end
  if out then sort(out, function(x, y) return x.encounter < y.encounter end) end
  return out
end

-- The mark of a creature's type or family: the part's own mark ("~" for the original game's), else by its source
-- (sight F: seen in Forever; client / cache G: the game's tables or records; original ~), else G
WD.KIND_FROM = { sight = "F", client = "G", cache = "G", original = "~", cmangos = "~" }
function WD.kindMark(mark, from)
  if mark == "~" then return "~" end
  return WD.KIND_FROM[from] or mark or "G"
end

-- A creature's type and its mark from the part (C.kind), or nil: for lists that show a type (places' Creatures tab)
function WD.creatureType(id)
  local kd = cp("kind", id)
  if type(kd) ~= "table" or not kd.type then return nil end
  return kd.type, WD.kindMark(kd.type_mark, kd.type_from)
end

-- An item's carry or equip limit (the part's limitOf, ItemSparse.LimitCategory) worded as the prototype's tooltip
-- line (items.js / pvp.js): label "Unique-Equipped" (flags 1) or "Unique", value "<name> (<quantity>)"; nil without
-- the part, without the call, or for an item with no limit
function WD.itemLimit(item)
  local l = cp("limitOf", item)
  if type(l) ~= "table" or not l.name then return nil end
  local equipped = (tonumber(l.flags) or 0) % 2 == 1
  local label = equipped and "Unique-Equipped" or "Unique"
  local value = tostring(l.name) .. " (" .. tostring(l.quantity or "?") .. ")"
  return { label = label, value = value, text = label .. ": " .. value, equipped = equipped, name = l.name,
    quantity = l.quantity, mark = l.mark or "G" }
end

-- The creature facts the Compendium part holds, onto a creature page's facts (M1-053; notes/wikidata.md, the dated
-- heading). Each value nil when not known; each fact with its mark. Called by WD.creature when the part is there.
function WD.creatureFacts(f, id)
  -- a creature the Quests part lacks: its name, source and one place
  local pc = partCreature(id)
  if pc and not f.name then
    f.name, f.nameMark, f.nameSource, f.fromCompendium = pc.name, pc.mark or "F", pc.source, true
    if f.why.basic == "this creature is not in the data" then f.why.basic = nil end
    -- a trainer the Quests part lacks: level, side and title from the part's serviceInfo (fifth round, mark "F")
    local si = WD.serviceInfo(id)
    if si then
      f.title = f.title or si.title
      if not f.minLevel and tonumber(si.level_lo) then
        f.minLevel, f.maxLevel = tonumber(si.level_lo), tonumber(si.level_hi) or tonumber(si.level_lo)
      end
      if si.side and not f.side then f.side = si.side end
      f.serviceMark = si.mark or "F"
    end
    if not f.places and pc.map and pc.x and pc.y then
      f.places = { { map = pc.map, zone = zoneName(pc.map), count = 1, points = { { pc.x, pc.y } }, mark = pc.mark or "F",
        source = pc.source } }
    end
  end
  -- type and family (the client's Creature table), the side it is friendly to after the kill-list fix, levels seen
  local kd = cp("kind", id)
  if type(kd) == "table" then
    -- the mark by where the type came from (the part's fourth round: type_from sight | client | cache | original;
    -- "original" is the original game's, CMaNGOS', marked "~"; sight: seen in Forever, "F")
    if kd.type then f.type, f.typeMark, f.typeFrom = kd.type, WD.kindMark(kd.type_mark, kd.type_from), kd.type_from f.why.type = nil end
    if kd.family then f.family, f.familyMark = kd.family, WD.kindMark(kd.family_mark, kd.family_from) end
    if kd.side_fix == 1 then
      f.friendlyTo, f.sideFixed, f.friendlyMark = nil, true, "K"   -- attackable: the npc table's "both sides" was wrong
    elseif kd.side then
      f.friendlyTo, f.friendlyMark = kd.side, "K"
    end
    if kd.react_side then f.reactSeen = { side = kd.react_side, react = kd.react, mark = "F" } end
    if kd.battlemaster then f.battlemaster = true end
    if kd.lv_lo or kd.lv_hi then f.levelsSeen = { lo = kd.lv_lo, hi = kd.lv_hi, n = kd.lv_n, mark = "C" } end
  end
  if not f.sideFixed and not f.friendlyTo and f.side then f.friendlyTo = f.side end
  if not f.type then
    f.why.type = kd and "the creature's type is not known (not in the client's Creature table)"
      or "the creature's type is not known"
  end
  -- the nearest named place
  local near = cp("nearest", "creature", id)
  if type(near) == "table" and near.name then
    f.nearest = { name = near.name, place = near.place, dist = near.dist, map = near.map, x = near.x, y = near.y,
      mark = near.mark or "K" }
  end
  -- health and melee per level seen (level 0: the readings with no level, all levels together)
  local combat = cp("combat", id)
  if type(combat) == "table" and #combat > 0 then
    local rows = {}
    for i, c in ipairs(combat) do
      local hmax
      for _, h in ipairs(type(c.health) == "table" and c.health or {}) do if not hmax or h > hmax then hmax = h end end
      rows[i] = { level = c.level, spawns = c.spawns, health = c.health, healthMax = hmax, healthSeen = c.health_seen,
        meleeLow = c.melee_low, meleeHigh = c.melee_high, meleeHits = c.melee_hits, mark = c.mark or "C" }
    end
    sort(rows, function(a, b) return (a.level or 0) < (b.level or 0) end)
    f.combat = rows
  end
  -- how often seen, mana
  local seen = cp("seen", id)
  if type(seen) == "table" then
    f.seen = { players = seen.players, spawns = seen.spawns, deaths = seen.deaths, mark = seen.mark or "C" }
    local p = type(seen.power) == "table" and seen.power or nil
    if p and type(p.mana) == "table" and #p.mana > 0 then f.mana = p.mana f.manaMark = seen.mark or "C" end
  end
  -- XP per kill by character and creature level
  local xp = cp("xp", id)
  if type(xp) == "table" and #xp > 0 then
    local rows = {}
    for i, x in ipairs(xp) do
      rows[i] = { characterLevel = x.character_level, creatureLevel = x.creature_level, xp = x.xp, kills = x.kills,
        mark = x.mark or "C" }
    end
    sort(rows, function(a, b)
      if (a.characterLevel or 0) ~= (b.characterLevel or 0) then return (a.characterLevel or 0) < (b.characterLevel or 0) end
      return (a.creatureLevel or 0) < (b.creatureLevel or 0)
    end)
    f.xp = rows
  end
  -- spells cast (a boss: spell, school and cast time only)
  local casts = cp("casts", id)
  if type(casts) == "table" and #casts > 0 then
    local C = part("Crafts")
    local rows = {}
    for i, c in ipairs(casts) do
      local sp = C and type(C.spell) == "function" and C.spell(c.spell) or nil
      rows[i] = { spell = c.spell, name = type(sp) == "table" and sp.name or nil, school = c.school,
        schools = WD.schoolNames(c.school), castMs = c.cast_ms, starts = c.starts, successes = c.successes,
        kills = c.kills, perKill = c.per_kill, mark = c.mark or "C" }
    end
    f.casts = rows
  end
  -- the original game's armour, resistances, respawn: "~" (armour nil where the workshop doubts it)
  local o = cp("original", id)
  if type(o) == "table" then
    f.original = { armor = o.armor, resist = { holy = o.res_holy, fire = o.res_fire, nature = o.res_nature,
      frost = o.res_frost, shadow = o.res_shadow, arcane = o.res_arcane }, respawnMin = o.respawn_min,
      respawnMax = o.respawn_max, mark = "~" }
  end
  -- boss fights seen (EG Link): the encounters the Maps part names after this creature
  local named = fightsNamed(f.name)
  if named then
    local rows = {}
    for _, e in ipairs(named) do
      local r = cp("encounter", e.encounter)
      if type(r) == "table" then
        rows[#rows + 1] = { encounter = e.encounter, instance = r.instance or e.map, pulls = r.pulls, kills = r.kills,
          players = r.players, runs = r.runs, mark = r.mark or "C" }
      end
    end
    if #rows > 0 then f.fights = rows end
  end
end

function WD.creature(id, opts)
  id = tonumber(id)
  if not id then return nil, "no id" end
  local side = opts and opts.side == "H" and "H" or "A"
  local key = "creature:" .. id .. ":" .. side
  local f = cached(key, opts)
  if f then return f end
  f = { kind = "creature", id = id, ready = false, progress = 0, wait = {}, why = {}, of = WD.dataOf() }
  pages[key] = f
  local k, Q = K(), part("Quests")

  -- the record itself: one decode, at once
  f.why.type = "the creature's type is not in the shipped data"
  if not k then
    f.why.basic = "Kobold DB is not loaded"
  elseif not Q then
    f.why.basic = WHY.Quests
  else guard(f, { "basic", "places" }, function()
    local n = (k.npc or Q.npc)(id, side)
    if not n then
      f.why.basic = "this creature is not in the data"
    else
      f.name, f.title, f.minLevel, f.maxLevel, f.rank, f.side = n.name, n.title, n.minLevel, n.maxLevel, n.rank, n.side
      f.rankName = n.rank and WD.RANK[n.rank] or nil
      local places = {}
      for map, pts in pairs(n.spawns or {}) do
        local list = {}
        for i, p in ipairs(pts) do list[i] = { p[1], p[2] } end
        places[#places + 1] = { map = map, zone = zoneName(map), count = #pts, points = list }
      end
      sort(places, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.map < b.map end)
      f.places = places
    end
  end) end
  local T = part("Text")
  if T and type(T.npc) == "function" then
    if guard(f, { "dialogue" }, function() f.dialogue = k.npcText(id) end) and not f.dialogue then
      f.why.dialogue = "no dialogue recorded for this creature"
    end
  else
    f.why.dialogue = WHY.Text
  end

  -- the Compendium part's facts (M1-053): a few one-row decodes, at once
  f.hidden, f.hiddenWhy = WD.hidden("creature", id)
  if part("Compendium") then
    guard(f, { "measured" }, function() WD.creatureFacts(f, id) end)
  else
    f.why.measured = WHY.Compendium
  end

  local phases = {}
  -- drops (reverse of the World part)
  if not part("World") and not readyMade() then
    f.why.drops = WHY.World
  else
    local hits = {}
    f.drops, f.dropBlocks = {}, {}
    local scan
    phases[#phases + 1] = { block = "drops", fn = function(job)
      if readyMade() and raw("compendium", "dropsBy") then
        -- the part's ready-made lists (M1-053): kills, skinning, pockets, then each gathering spell done on a creature,
        -- read from its packed strings directly. Not through its dropsBy(): that turns Drop Tables' whole share-alike
        -- file round on first use (about 1.5 MB kept, 1.8 MB of garbage); those lines are found here by a scan of that
        -- one small file (World's DataDropsShared.lua), a few slices, as before.
        if not scan then
          local d = raw("compendium", "dropsBy")
          local function take(key, how, spell)
            local t = d[key]
            local s = type(t) == "table" and t[id] or nil
            if type(s) ~= "string" then return end
            for e in gmatch(s, "[^,]+") do
              local item, code, chance, tail = match(e, "^(%d+)(%a)([%d.]*)(.*)$")
              if item then
                hits[#hits + 1] = { item = tonumber(item), how = how, spell = spell, code = code, chance = tonumber(chance),
                  n = tonumber(match(tail, "^n(%d+)$")) }
              end
            end
          end
          for _, h in ipairs({ "k", "s", "p" }) do take(h, howName(h)) end
          for _, spell in ipairs(WD.gatherSpells()) do
            local g, holder = gatherOf(spell, id)
            if holder == "creature" then take("x" .. spell, g, spell) end
          end
          scan = dropsScan(id, hits, true)
        end
        return scan(job)
      end
      local x = index("drops")
      if x then
        local function take(byHow, how, spell)
          local b = byHow and byHow[floor(id / 1024)]
          local l = b and b[id]
          for j = 1, #(l or {}), 4 do
            local code = l[j + 3]
            local sh = sub(code, 2, 2) == "*"
            hits[#hits + 1] = { item = l[j], how = how, spell = spell, chance = l[j + 1] or nil, n = l[j + 2] or nil,
              code = sub(code, 1, 1), shared = sh or nil }
          end
        end
        for _, h in ipairs({ "k", "s", "p" }) do take(x[h], howName(h)) end
        for hk, byHow in pairs(x) do
          local spell = tonumber(match(hk, "^x(%d+)_"))
          local g, holder
          if spell then g, holder = gatherOf(spell, id) end
          if holder == "creature" then take(byHow, g, spell) end
        end
        return true, 1
      end
      if not scan then scan = dropsScan(id, hits) end
      return scan(job)
    end }
    phases[#phases + 1] = { block = "drops", fn = rowPhase(function() return #hits end, function(i)
      local h = hits[i]
      local s = h.code and dropSource(h.code) or nil
      local label = h.label or (s and s[2]) or nil
      local ih = itemHead(h.item)
      f.drops[i] = { item = h.item, name = ih[1], quality = ih[3], how = h.how, spell = h.spell, chance = h.chance,
        n = h.n, label = label, source = h.source or (s and s[1]) or h.code, mark = WD.markOf(label, h.n),
        shared = h.shared, class = tonumber(ih[4]), world = h.how == "kill" and cp("worldDrop", h.item) ~= nil }
      WD.resolveDrop(h.item, id, f.drops[i], h)
    end, function()
      -- an item the Compendium part leaves out is not listed (the World part's own lines still hold some: the scan
      -- and built paths, and Drop Tables' lines read beside the ready-made list; review of M1-053)
      WD.dropHidden(f.drops, "item", "item")
      sort(f.drops, byChance)
      -- one block a way of getting it: Drops (kills), Skinning, Pickpocketing, Mining, Herb gathering, ...
      local blocks, at = {}, {}
      for _, b in ipairs(WD.DROP_BLOCKS) do at[b.how] = { how = b.how, title = b.title, rows = {} } end
      for _, r in ipairs(f.drops) do
        local b = at[r.how] or at.spell
        b.rows[#b.rows + 1] = r
      end
      for _, b in ipairs(WD.DROP_BLOCKS) do
        if #at[b.how].rows > 0 then blocks[#blocks + 1] = at[b.how] end
      end
      f.dropBlocks = blocks
    end) }
  end

  -- goods sold (reverse of the Crafts part's sellers) and lessons (forward)
  local C = part("Crafts")
  if not C then
    f.why.sells, f.why.teaches, f.why.trainer = WHY.Crafts, WHY.Crafts, WHY.Crafts
  else
    local hits = {}
    f.sells = {}
    local scan
    phases[#phases + 1] = { block = "sells", fn = function(job)
      local Cr = readyMade()
      if Cr and type(Cr.sellsBy) == "function" then
        -- the part's ready-made list (M1-053); it has no forever-db line (they ship in Crafts only): those are
        -- added from Crafts' own sellers of the recipe items (WD.foreverDbSells)
        for _, r in ipairs(Cr.sellsBy(id) or {}) do
          hits[#hits + 1] = { item = r.item, source = r.source, label = r.label, stock = r.stock, limited = r.limited }
        end
        WD.foreverDbSells(id, hits)
        return true, 1
      end
      local x = index("sells")
      if x then
        local l = x[id] or {}
        for j = 1, #l, 4 do hits[#hits + 1] = { item = l[j], code = l[j + 1] or nil, stock = l[j + 2] or nil, limited = l[j + 3] or nil } end
        return true, 1
      end
      if not scan then
        local t = raw("crafts", "sellers")
        local needle = "[" .. id .. ","
        local decode = K().decode
        scan = scanPhase({ t or {} }, function(s) return find(s, needle, 1, true) ~= nil end, function(item, s)
          for _, r in ipairs(decode(s) or {}) do
            if r[1] == id then hits[#hits + 1] = { item = item, code = r[2], stock = r[3], limited = r[4] == 1 or nil } end
          end
        end)
      end
      return scan(job)
    end }
    local I = part("Items")
    phases[#phases + 1] = { block = "sells", fn = rowPhase(function() return #hits end, function(i)
      local h = hits[i]
      local s = h.code and C.SELL_SOURCE and C.SELL_SOURCE[h.code] or nil
      local label = h.label or (s and s[2]) or nil
      -- Missing item details must not discard this seller's other listings.
      local it
      if I and type(k.item) == "function" then
        local ok, details = pcall(k.item, h.item)
        if ok and type(details) == "table" then it = details end
      end
      local row = { item = h.item, stock = h.stock, limited = h.limited, label = label,
        source = h.source or (s and s[1]) or h.code, mark = WD.markOf(label) }
      if it then
        row.name, row.quality, row.price, row.buyCount = it.name, it.quality, it.buy, it.buy_count
        row.stack, row.sell = it.stack, it.sell
        row.faction, row.standing = it.rep_faction, it.rep_standing
        row.factionName = it.rep_faction and k.faction and k.faction(it.rep_faction) or nil
      else
        row.name = itemHead(h.item)[1]
      end
      f.sells[i] = row
    end, function() WD.dropHidden(f.sells, "item", "item") sort(f.sells, byName) end) }

    guard(f, { "trainer" }, function()
      local tr = C.trainer(id)
      if tr then f.trainer = { kind = tr.kind, label = tr.label, source = tr.source, mark = WD.markOf(tr.label) } end
    end)
    local lessons
    if guard(f, { "teaches" }, function() lessons = C.teaches(id) end) and type(lessons) ~= "table" then
      lessons = nil
      f.why.teaches = "could not be read: no list"
    end
    if lessons then f.teaches = {} end
    if lessons then phases[#phases + 1] = { block = "teaches", fn = rowPhase(function() return #lessons end, function(i)
      local l = lessons[i]
      local named, sp = pcall(C.spell, l.spell)
      if not named or type(sp) ~= "table" then sp = nil end
      -- A missing recipe reader must not discard the teacher's own fees and requirements.
      local ok, rc = pcall(k.recipe, l.spell)
      if not ok or type(rc) ~= "table" then rc = nil end
      f.teaches[i] = { spell = l.spell, name = sp and sp.name or nil, skill = l.skill, level = l.level, fee = l.fee,
        skillLine = rc and rc.skill_line or nil, label = l.label, source = l.source, mark = WD.markOf(l.label) }
    end, function()
      sort(f.teaches, function(a, b)
        if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) < (b.skill or 0) end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.spell < b.spell
      end)
    end) } end
  end

  -- quests it starts, ends or is an objective of (reverse of the Quests part)
  if Q then
    f.quests = {}
    for _, ph in ipairs(questPhases("npc", id, f.quests, "quests", opts and opts.env)) do phases[#phases + 1] = ph end
  else
    f.why.quests = WHY.Quests
  end
  return open(key, f, phases, opts)
end

---------------------------------------------------------------------------------------------------------------
-- An item's page
---------------------------------------------------------------------------------------------------------------

-- One example link for a directory row. Prefer a seller, then a direct
-- drop. Stop at the first visible, named destination. A whole WD.item
-- would also build the quest and craft lists for every item in the book.
local function directoryNPC(id, prefix)
  if not id or NS.Wiki.hidden("creature", id) then return end
  local name, known = holderName("creature", id)
  if known then return prefix .. name, "creature", id end
end

local function directoryDrop(lines)
  if type(lines) ~= "string" then return end
  for line in lines:gmatch("[^,]+") do
    local how, id, spell = dropLine(line)
    if how == "spell" then
      local method, holder = gatherOf(spell, id)
      how = holder == "creature" and method or nil
    end
    if how == "kill" or how == "skin" or how == "pick" then
      local prefix = how == "kill" and "Drop · " or how == "skin" and "Skin · " or "Pocket · "
      local text, kind = directoryNPC(id, prefix)
      if text then return text, kind, id end
    elseif how == "item" and not NS.Wiki.hidden("item", id) then
      local name = itemHead(id)[1]
      if name then return "Open · " .. name, "item", id end
    elseif how == "fish" and not NS.Wiki.hidden("place", id) then
      local name = zoneName(id)
      if name then return "Fish · " .. name, "place", id end
    end
  end
end

function WD.itemAcquisition(id)
  local vendors = raw("crafts", "sellers")
  if vendors and vendors[id] and part("Crafts") then
    local ok, rows = pcall(K().sellers, id)
    if ok and type(rows) == "table" then
      for _, r in ipairs(rows) do
        local text, kind = directoryNPC(r.npc, "Vendor · ")
        if text then return text, kind, r.npc end
      end
    end
  end
  if part("World") then
    local drops = raw("world", "drops")
    local text, kind, target = directoryDrop(drops and drops[id])
    if text then return text, kind, target end
    local shared = raw("world", "dropsShared")
    return directoryDrop(shared and shared[id])
  end
end

function WD.item(id, opts)
  id = tonumber(id)
  if not id then return nil, "no id" end
  local key = "item:" .. id
  local f = cached(key, opts)
  if f then return f end
  f = { kind = "item", id = id, ready = false, progress = 0, wait = {}, why = {}, of = WD.dataOf() }
  pages[key] = f
  local k, I, C, W, Q = K(), part("Items"), part("Crafts"), part("World"), part("Quests")

  if not k then
    f.why.basic = "Kobold DB is not loaded"
  elseif not I then
    f.why.basic = WHY.Items
    -- the quest part knows a quest item's name
    local qi
    if Q then guard(f, { "basic" }, function() qi = (k.questItem or Q.item)(id) end) end
    if qi then f.name = qi.name end
  else
    local it
    guard(f, { "basic" }, function() it = k.item(id) end)
    if not it then
      -- seen in WoW Forever in a profession window, no record in the client (the Compendium part's seenItem, fifth
      -- round): the page opens with what is known, its name (nil for a material) and the craft, mark "F"
      local si = WD.seenItem(id)
      if si then
        f.seen = { craft = tonumber(si.craft), mark = si.mark or "F" }
        if type(si.name) == "string" and si.name ~= "" then f.name, f.nameMark = si.name, si.mark or "F" end
        f.why.basic = f.name and nil or "seen in WoW Forever in a profession window; its name is not known yet"
      else
        f.why.basic = f.why.basic or "this item is not in the data"
      end
    else
      f.name, f.quality, f.class, f.subclass, f.slot = it.name, it.quality, it.class, it.subclass, it.slot
      f.itemLevel, f.reqLevel, f.sell, f.buy, f.buyCount = it.item_level, it.required_level, it.sell, it.buy, it.buy_count
      f.stack, f.bonding, f.icon, f.startsQuest = it.stack, it.bonding, it.icon, it.starts_quest
      f.repFaction, f.repStanding = it.rep_faction, it.rep_standing
    end
  end

  -- the Compendium part's facts (M1-053): left out, armour and DPS, durability
  f.hidden, f.hiddenWhy = WD.hidden("item", id)
  if part("Compendium") then
    guard(f, { "measured" }, function()
      local nums = cp("itemNumbers", id)
      if type(nums) == "table" then f.armor, f.dps, f.numbersMark = nums.armor, nums.dps, nums.mark or "G" end
      local d = cp("durability", id)
      if type(d) == "table" and d.durability then
        f.durability, f.durabilityPlayers, f.durabilityMark = d.durability, d.players, d.mark or "C"
      end
    end)
  else
    f.why.measured = WHY.Compendium
  end

  local phases = {}
  -- dropped by / contained in: the World part's own list for this item, parsed in slices
  if not W then
    f.why.droppedBy, f.why.containedIn = WHY.World, WHY.World
  else
    local lines = {}
    f.droppedBy, f.containedIn = {}, {}
    phases[#phases + 1] = { block = "droppedBy", fn = function()
      for i, name in ipairs({ "drops", "dropsShared" }) do
        local t = raw("world", name)
        local s = t and t[id]
        if type(s) == "string" then lines[#lines + 1] = { s = s, shared = i == 2 } end
      end
      return true, 1
    end }
    local li, pos = 1, 1
    local parsed = {}
    phases[#phases + 1] = { block = "droppedBy", fn = function()
      local n = 0
      while li <= #lines do
        local L = lines[li]
        local e = find(L.s, ",", pos, true)
        local how, src, spell, code, chance, cnt = dropLine(sub(L.s, pos, (e or #L.s + 1) - 1))
        if src then parsed[#parsed + 1] = { how = how, id = src, spell = spell, code = code, chance = chance, n = cnt, shared = L.shared or nil } end
        if e then pos = e + 1 else li, pos = li + 1, 1 end
        n = n + 1
        if n >= WD.SLICE.lines or (n % 32 == 0 and overTime()) then return false, 0.5 end
      end
      return true, 1
    end }
    phases[#phases + 1] = { block = "droppedBy", fn = rowPhase(function() return #parsed end, function(i)
      local p = parsed[i]
      local s = dropSource(p.code)
      local label = s and s[2] or nil
      local row = { how = p.how, id = p.id, spell = p.spell, chance = p.chance, n = p.n, label = label,
        source = s and s[1] or p.code, mark = WD.markOf(label, p.n), shared = p.shared }
      -- the holder: what the id is, so its name comes from the right table (a spell's line names a creature or an
      -- object by the spell: WD.GATHER); a name not shipped shows as "creature 123" with nameKnown false
      local holder, guessed
      if p.how == "spell" then
        local g, from, sname
        g, holder, guessed, from, sname = gatherOf(p.spell, p.id)
        row.how, row.holderFrom, row.spellName = g, from, sname
      elseif p.how == "kill" or p.how == "skin" or p.how == "pick" then
        holder = "creature"
      elseif p.how == "object" then
        holder = "object"
      elseif p.how == "item" then
        holder = "item"
      elseif p.how == "fish" then
        holder = "zone"
      end
      row.holder, row.holderGuessed = holder, guessed or nil
      if holder == "creature" then
        row.world = row.how == "kill" and cp("worldDrop", id) ~= nil
        WD.resolveDrop(id, p.id, row, p)
      elseif holder == "object" then
        -- M1-224: a chest's or a node's chance is DB.dropRate's, as on the dungeon pages (WD.objectDrops)
        WD.resolveDrop(id, p.id, row, p)
      end
      local name
      if holder == "creature" then
        local h = npcHead(p.id)
        name, row.minLevel, row.maxLevel = h[1], h[3], h[4]
        if not name then
          -- a creature the Quests part lacks: its name from the Compendium part (M1-053), mark "F"
          local pc = partCreature(p.id)
          if pc and pc.name then name, row.nameMark, row.nameSource = pc.name, pc.mark or "F", pc.source end
        end
      elseif holder == "object" then
        name = objectName(p.id)
      elseif holder == "item" then
        local h = itemHead(p.id)
        name, row.quality = h[1], h[3]
      elseif holder == "zone" then
        name = zoneName(p.id)
      end
      row.nameKnown = name ~= nil
      row.name = name or ((holder == "zone" and "map" or holder or "source") .. " " .. tostring(p.id))
      local list = (p.how == "item" or p.how == "object" or row.how == "open") and f.containedIn or f.droppedBy
      -- a creature, object or item the Compendium part leaves out is not listed (review of M1-053)
      local hk = (holder == "creature" or holder == "object" or holder == "item") and holder or nil
      if not (hk and WD.hidden(hk, p.id)) then list[#list + 1] = row end
    end, function()
      sort(f.droppedBy, byChance)
      sort(f.containedIn, byChance)
    end) }
  end

  -- sold by (forward), made by / used in (reverse of the recipes), what a recipe item teaches (forward)
  if not C then
    f.why.soldBy, f.why.madeBy, f.why.usedIn, f.why.teaches = WHY.Crafts, WHY.Crafts, WHY.Crafts, WHY.Crafts
  else
    local sellers
    if guard(f, { "soldBy" }, function() sellers = k.sellers(id) end) and type(sellers) ~= "table" then
      sellers = nil
      f.why.soldBy = "could not be read: no list"
    end
    if sellers then f.soldBy = {} end
    if sellers then phases[#phases + 1] = { block = "soldBy", fn = rowPhase(function() return #sellers end, function(i)
      local s = sellers[i]
      local h = npcHead(s.npc)
      local pc = not h[1] and partCreature(s.npc) or nil
      f.soldBy[i] = { npc = s.npc, name = h[1] or (pc and pc.name), nameMark = pc and (pc.mark or "F") or nil, price = f.buy, buyCount = f.buyCount, stock = s.stock, limited = s.limited,
        label = s.label, source = s.source, mark = WD.markOf(s.label) }
    end, function() WD.dropHidden(f.soldBy, "npc", "creature") sort(f.soldBy, byName) end) } end

    guard(f, { "teaches" }, function()
      local ri = C.recipeItem(id)
      if ri and ri.spell then
        local sp, rc = C.spell(ri.spell), k.recipe(ri.spell)
        f.teaches = { spell = ri.spell, name = sp and sp.name or nil, skill = ri.skill_line, rank = ri.skill_rank,
          skillName = ri.skill_line and k.skillName and k.skillName(ri.skill_line) or nil, item = rc and rc.item or nil }
        if f.teaches.item then f.teaches.itemName = itemHead(f.teaches.item)[1] end
      else
        f.why.teaches = "not a recipe"
      end
    end)

    local makes, uses = {}, {}
    f.madeBy, f.usedIn = {}, {}
    local scan
    phases[#phases + 1] = { block = "madeBy", fn = function(job)
      local Cr = readyMade()
      if Cr and type(Cr.recipesOf) == "function" then
        -- the part's ready-made list (M1-053): one decode
        local r = Cr.recipesOf(id) or {}
        for _, s in ipairs(r.makes or {}) do makes[#makes + 1] = s end
        for _, u in ipairs(r.uses or {}) do uses[#uses + 1] = { spell = u.spell, count = u.count } end
        return true, 1
      end
      local x = index("recipes")
      if x then
        for _, s in ipairs(x.makes[id] or {}) do makes[#makes + 1] = s end
        local l = x.uses[id] or {}
        for j = 1, #l, 2 do uses[#uses + 1] = { spell = l[j], count = l[j + 1] } end
        return true, 1
      end
      if not scan then
        local rf = recipeFields()
        local decode = k.decode
        local digits = tostring(id)
        scan = scanPhase({ raw("crafts", "recipe") or {} }, function(s) return plainHas(s, digits) end, function(spell, s)
          local r = decode(s)
          if type(r) ~= "table" or not rf then return end
          if r[rf.item] == id then makes[#makes + 1] = spell end
          for _, m in ipairs(type(r[rf.materials]) == "table" and r[rf.materials] or {}) do
            if m[1] == id then uses[#uses + 1] = { spell = spell, count = m[2] } end
          end
        end)
      end
      return scan(job)
    end }
    phases[#phases + 1] = { block = "madeBy", fn = rowPhase(function() return #makes end, function(i)
      local spell = makes[i]
      local rc, sp = k.recipe(spell), C.spell(spell)
      f.madeBy[i] = { spell = spell, name = sp and sp.name or nil, skill = rc and rc.skill_line or nil,
        skillName = rc and rc.skill_line and k.skillName and k.skillName(rc.skill_line) or nil,
        minRank = rc and rc.min_rank or nil, yellow = rc and rc.yellow or nil, grey = rc and rc.grey or nil,
        madeMin = rc and rc.made_min or nil, madeMax = rc and rc.made_max or nil }
    end, function()
      local n = 0
      for i = 1, #f.madeBy do
        local r = f.madeBy[i]
        if not WD.craftHidden(r.spell, C) then n = n + 1 f.madeBy[n] = r end
      end
      for i = #f.madeBy, n + 1, -1 do f.madeBy[i] = nil end
      sort(f.madeBy, function(a, b) return a.spell < b.spell end)
    end) }
    phases[#phases + 1] = { block = "usedIn", fn = rowPhase(function() return #uses end, function(i)
      local u = uses[i]
      local rc = k.recipe(u.spell)
      local product = rc and rc.item or nil
      local h = product and itemHead(product) or {}
      local sp = C.spell(u.spell)
      f.usedIn[i] = { spell = u.spell, item = product, name = h[1] or (sp and sp.name) or nil, quality = h[3],
        count = u.count, skill = rc and rc.skill_line or nil,
        skillName = rc and rc.skill_line and k.skillName and k.skillName(rc.skill_line) or nil }
    end, function()
      -- a craft that makes or needs an item the Compendium part leaves out is not listed (its ready-made lists
      -- hold none: pack_compendium.py's closed_craft rule; M1-053, widened to materials by its review)
      local n = 0
      for i = 1, #f.usedIn do
        local r = f.usedIn[i]
        if not WD.craftHidden(r.spell, C) then n = n + 1 f.usedIn[n] = r end
      end
      for i = #f.usedIn, n + 1, -1 do f.usedIn[i] = nil end
      sort(f.usedIn, byName)
    end) }
  end

  -- quests: starts, reward of, needed for, given by
  if Q then
    local all = {}
    for _, ph in ipairs(questPhases("item", id, all, "quests")) do phases[#phases + 1] = ph end
    f.startsQuests, f.rewardOf, f.neededFor, f.givenBy = {}, {}, {}, {}
    phases[#phases + 1] = { block = "quests", fn = function()
      local into = { starts = f.startsQuests, reward = f.rewardOf, choice = f.rewardOf, need = f.neededFor,
        objective = f.neededFor, given = f.givenBy }
      for _, r in ipairs(all) do
        local l = into[r.role]
        if l then l[#l + 1] = r end
      end
      f.quests = all
      return true, 1
    end }
  else
    f.why.quests = WHY.Quests
  end
  return open(key, f, phases, opts)
end

return WD
