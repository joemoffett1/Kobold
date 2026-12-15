-- Kobold's Candle: the Search view (wave C, SEARCH; widened by M1-038; notes/searchview.md, notes/wave-c-d-plan.md).
-- Typing in the window's top bar (state.find not empty) shows this view: what matched, in four groups, Quests,
-- Creatures and people, Items, Zones, each with a count, at most SV.CAP rows, then "Show all N" which unfolds the
-- group in place. Since M1-038 it searches EVERY creature, item, quest and zone the shipped Kobold DB parts hold, not
-- only what quests touch. A result opens its Compendium page through NS.Wiki.open(kind, id) when the window has it;
-- without it, as before: a quest opens beside the view (Win.openQuest); a person or an item unfolds in place (the
-- quests they give, take, need, reward or start, where an item is got); a zone opens the Zone view.
--
-- The file has two halves. The LOGIC half makes no game call (it reads NS.DB, NS.Now, NS.Model, NS.Where, NS.View,
-- NS.Names, NS.Counts and the data addon's KoboldDB inside functions); the DRAWING half makes the frames (every
-- game call behind type() / pcall). It never touches the keyboard focus (the top bar's box is the shell's).
--
--   SV.fold(text) -> folded text          NS.Names.fold when LANG's file is there, else lower case, Latin accents
--                                         taken off, spaces collapsed
--   SV.score(foldedName, foldedQuery [, words]) -> 0 exact | 1 the name starts with it | 2 a word starts with it
--                                         | 3 inside a word | 4 every word, not together | nil no match
--   SV.step(side [, budget]) -> done, fraction   one slice of the index: the quests' walk (names folded, rewards,
--                                         people / items -> quests, Now.index's rules), then the world list
--   SV.ready(side) -> bool                SV.build(side, onReady(ok, err)) the whole index a slice a frame (NS.after)
--   SV.adopt(list) -> ok, why             a ready-made list (M1-042) in place of the world list
--   SV.fresh() -> dropped                 the index built again at the next search when a KoboldDB part registered
--                                         since, or NS.WikiData.hidden appeared / changed (review 2026-12-13)
--   SV.junkName(name) -> bool             the workshop's junk rule: the fallback when KoboldDB_Compendium is absent
--                                         (with it, the part's junk list; quests keep the rule: M1-053)
--   SV.compendiumThere() -> bool          the Compendium part is installed (NS.WikiData.compendium)
--   SV.placeId(zoneKey) -> map number     a zone as the Compendium names a place ("m1429" -> 1429)
--   SV.indexCounts(side)                  { quests, creatures, items, zones, prebuilt, ready }
--   SV.start(text, env) -> job            a search stepped a slice at a time: job:step([budget]) -> done, job.res
--   SV.query(text, env) -> res            the whole search at once: { text, folded, short, quests, people, items,
--                                         zones, found, listed, hidden, notInGame, ms }
--   SV.rows(res, group, upto)             a group's rows made up to `upto` (only the first SV.CAP are made at once)
--   SV.namesChanged(kind, id)             a name the client gave later: that entry refolded (never a whole search)
--   SV.chatLines(res, env) -> lines       the grouped results as chat lines (/candle find <text>)
--   SV.def                                the view's table as given to NS.Window.view (build, layout, paint ...)
--   SV.view                               the drawn state for tests: lines = { { kind, text, right, ... } }, status
--
-- /candle find <text>.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local SV = NS.SearchView or {}
NS.SearchView = SV

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function list(t)
  if isTable(t) then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end

SV.CAP = 8            -- rows a group shows before "Show all N"
SV.MIN = 3            -- letters needed before a search runs (a quest id typed as a number is searched at once)
SV.DELAY = 0          -- the search runs on the frame after the text changed (0.15 until P2-044: the top bar's box
                      -- already waits Panel.FIND_WAIT for the next key; a second wait only added delay). Several
                      -- changes in one frame still make one search (the token in SV.setText).
SV.BUDGET = 400       -- quests a slice of the index takes
SV.WORLD_BUDGET = 1000 -- creatures, items and zones a slice of the index reads at most (M1-038; and SV.STEP_MS)
SV.MAX = 200          -- rows a group can list ("Show all"): its best SV.MAX, kept by a bounded heap (the found
                      -- counts say how many matched; the full list is never sorted)
SV.MAX_QUESTS = 1e9   -- but Quests lists every match, as before M1-038 ("Show all 1126" for "the"): at most the 5,611
                      -- quests, made into rows only when unfolded, drawn a screenful at a time (a pool of rows)
SV.SCAN = 8000        -- names (or candidates) a step of a search looks at (a search is a job stepped a frame at a
                      -- time: a whole pass over about 38,000 names is 5 steps; a letter typed onto the last text, 1)
SV.SELECT = 1500      -- candidates a step of a search ranks at most (a rank costs more than a scan's test)
SV.ORDER = 150        -- quests a step puts in order at most (about 10 comparisons each; and SV.STEP_MS) (Quests keeps every match: its order is a step of its own)
SV.STEP_MS = 4        -- and a step stops early once it has taken this long (the game's clock, debugprofilestop),
                      -- looked at every SV.CHECK names: a slow client does less a frame, never a longer frame
SV.CHECK = 1000
SV.CHECK_FILTER = 32  -- with filter keys (M1-050) a candidate reads records: the clock is looked at every 32 of them
SV.NARROW = true      -- a text that only grew since the last whole scan tests only that scan's candidates
SV.HIDE_NOT_IN_GAME = false -- true: quests Model.notInGameHidden hides are left out of a search by name (and
                      -- counted). false (the owner's P3-051-D2: "still found by search, greyed, with the label"):
                      -- found and labelled. Which one stands is the owner's question M1-038-D1.
-- the kinds NS.Wiki.open(kind, id) is called with, per group (the Compendium page of a result; M1-038): the
-- Compendium's own kind names (notes/wiki.md: its links use { kind = "place", id = 1422 }); a zone opens as a place
-- by its map number (SV.placeId: "m1429" -> 1429)
SV.WIKI_KIND = { quests = "quest", people = "creature", items = "item", zones = "place" }
SV.OTHER_SIDE = false  -- false: the other faction's quests are left out (and counted); true: listed (review V9)
SV.RERUN_GAP = 1      -- a name that arrived and changes what matches runs the search again at most once a second
SV.SUB = 30           -- quests listed under an unfolded person or item at most
SV.SOURCES = 5        -- places an unfolded item names at most
-- the hover of a found quest that is marked "not in the game yet" (ticket P2-055)
SV.NOT_IN_GAME_TIP = "Not in the game yet: hidden from the map and the lists."

local SEP = " \194\183 "   -- " · "

-- ================================================================================================================
-- LOGIC (no game call)
-- ================================================================================================================

local function DB() return NS.DB end
local function Q(id, side) local d = DB(); return d and isFn(d.quest) and d.quest(id, side) or nil end
local function Z(key, side) local d = DB(); return d and isFn(d.zone) and key and d.zone(key, side) or nil end
local function sideOf(env) return (isTable(env) and env.side == "H") and "H" or "A" end

-- ---------------------------------------------------------------- folding
-- U+00C0 .. U+00FF (two bytes, 195 then 128 .. 191) -> the letter without its accent; "?" = kept as it is
local LATIN = "AAAAAA?CEEEEIIIIDNOOOOO?OUUUUY??aaaaaa?ceeeeiiiidnooooo?ouuuuy?y"
local SPECIAL = { [0xC6] = "ae", [0xDE] = "th", [0xDF] = "ss", [0xE6] = "ae", [0xFE] = "th" }
local ACCENT = {}
for cp = 0xC0, 0xFF do
  local ch = SPECIAL[cp] or LATIN:sub(cp - 0xC0 + 1, cp - 0xC0 + 1)
  if ch ~= "?" then ACCENT[string.char(195, 128 + cp - 0xC0)] = ch end
end

local function ownFold(s)
  s = tostring(s or "")
  s = s:gsub("\195[\128-\191]", ACCENT)
  s = s:gsub("\226\128[\152\153]", "'")              -- curly apostrophes
  s = s:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return s
end
SV.ownFold = ownFold

function SV.fold(s)
  local N = NS.Names
  if isTable(N) and isFn(N.fold) then
    local ok, f = pcall(N.fold, s)
    if ok and type(f) == "string" then return f end
  end
  return ownFold(s)
end

local function words(q)
  local out = {}
  for w in q:gmatch("%S+") do out[#out + 1] = w end
  return out
end
SV.words = words

-- The order is LANG's (`Names.matchFolded`: 1 exact, 2 start of the text, 3 start of a word, 4 inside), shifted
-- down by one, plus 4 = every word but apart; with NS.Names present its answer is used, so nothing reorders when
-- LANG's file arrives.
local START = "[%s%-%(%[\"'/:,%.]"
function SV.score(f, q, ws)
  if type(f) ~= "string" or type(q) ~= "string" or q == "" then return nil end
  local N = NS.Names
  if isTable(N) and isFn(N.matchFolded) then
    local ok, r = pcall(N.matchFolded, q, f)
    if ok and type(r) == "number" then return r - 1 end
  end
  if f == q then return 0 end
  local a = f:find(q, 1, true)
  if a == 1 then return 1 end
  if a then
    while a do
      if f:sub(a - 1, a - 1):match(START) then return 2 end
      a = f:find(q, a + 1, true)
    end
    return 3
  end
  ws = ws or words(q)
  if #ws > 1 then
    for _, w in ipairs(ws) do if not f:find(w, 1, true) then return nil end end
    return 4
  end
  return nil
end

-- ---------------------------------------------------------------- names (the client's when LANG's Names.lua answers)
-- NS.Names (LANG): every name call returns name, src ("client" | "data"), both nil when unknown
-- An item is never asked of the client to load (V1, 2026-11-21): the name the client has now, else the data's.
local NOLOAD = { noLoad = true }
local function namesCall(kind, id, env)
  local N = NS.Names
  local fn = isTable(N) and N[kind] or nil
  if not isFn(fn) then return nil end
  local ok, n = pcall(fn, id, kind == "item" and NOLOAD or env)
  if ok and type(n) == "string" and n ~= "" then return n end
  return nil
end
SV.clientName = namesCall

-- The folded names of one id for an index: f1, f2 (f2 nil when the same). Names.folded when there, else ours.
local function foldedOf(kind, id, side, dataName)
  local N = NS.Names
  if isTable(N) and isFn(N.folded) then
    local ok, f1, f2 = pcall(N.folded, kind, id, kind == "item" and { noLoad = true, side = side } or side)
    if ok and type(f1) == "string" then return f1, (type(f2) == "string" and f2 ~= f1) and f2 or nil end
  end
  local f1 = SV.fold(dataName or "")
  return f1, nil
end
SV.foldedOf = foldedOf

local function zoneName(key, env)
  local n = namesCall("zone", key)
  if n then return n end
  local M = NS.Model
  if isTable(M) and isFn(M.zoneName) then
    local ok, z = pcall(M.zoneName, key, env)
    if ok and type(z) == "string" then return z end
  end
  local z = Z(key)
  return z and z.name or tostring(key)
end
SV.zoneName = zoneName

local function questName(id, env)
  local N = NS.Names
  if isTable(N) and isFn(N.questTagged) then
    local ok, full = pcall(N.questTagged, id, env)
    if ok and type(full) == "string" and full ~= "" then return full end
  end
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local ok, full = pcall(M.taggedName, id, env)
    if ok and type(full) == "string" then return full end
  end
  local q = Q(id, env and env.side)
  return (q and q.name) or ("quest " .. tostring(id))
end
SV.questName = questName

-- ---------------------------------------------------------------- the index, in slices (M1-038)
-- Two parts, built one after the other a slice a frame (SV.build):
--  * ours[side]: the quests' walk (as since wave C): every quest's name folded, o.quests = { { id, f, fe, side, lv } },
--    the items quests reward, and the person / item -> quests roles (Now.index's rules). SV.BUDGET quests a slice.
--  * the world list (side-free): every creature (the Quests part's NPCs), every item (the Items part; without it
--    the Quests part's quest items) and every zone (the core's), as flat arrays: nm (folded name), nm2 (a second
--    folded name: a zone's client name, else nil), kd (kind: 1 quest, 2 creature, 3 item, 4 zone), id (number; a
--    zone's key), rk (a small sort key: a creature's level, 10 - an item's quality, a zone's kind order). Read
--    name-first from the packed records (no record decoded), SV.WORLD_BUDGET records a slice. A part that is not
--    loaded is not read: that kind is not searched.
--  * A ready-made list (ticket M1-042) is taken whole instead of the world list (SV.adopt; notes/searchview.md
--    "The ready-made list"): KoboldDB.part("Search").list() when such a part is loaded, else SV.readyMade.
-- ours[side] = { pos, ready, quests, byId, reward = { [itemId] = { quest ids } }, npc = { [npcId] = roles },
--   item = { [itemId] = roles } }   roles = { starts, ends, objective, needed }
local ours = {}
local world = nil
SV.stats = { slices = 0, built = {}, last = nil, lastMs = nil, lastAt = nil, most = 0, finds = 0, jobs = 0,
  steps = 0, mostScores = 0, reruns = 0, refolds = 0, mostWorld = 0, narrowed = 0, scans = 0 }

SV.KIND = { quest = 1, npc = 2, item = 3, zone = 4, faction = 5, class = 6, race = 7, profession = 8 }
-- by kind. 5 .. 8 (M1-050): factions (the ready-made list's kind 5), classes, races and professions (added here from
-- the Compendium part's game tables); 9 and 10 are not kinds of the list but the zones split in the Compendium's
-- search (dungeons and raids, battlegrounds: a zone's sort key is its kind order). Candle's own Search view keeps
-- its four groups: it never takes 5 .. 10 (the job's `wide`, SV.host()).
local GROUP = { "quests", "people", "items", "zones", "factions", "classes", "races", "profs", "dungeons", "bgs" }
SV.GROUP = GROUP
local NGROUP = #GROUP
local NKIND = 8                                             -- kinds the world list holds
SV.WIKI_KIND_WIDE = { factions = "faction", classes = "class", races = "race", profs = "profession" }
local ZONE_ORDER = { zone = 0, dungeon = 1, raid = 2, battleground = 3, category = 4 }

local gen = 0          -- grows when a folded name changes: a scan made before it is not narrowed from
local bufs, lastBuf    -- the two scan buffers (reused, never made again) and the one holding the last whole scan
local heaps            -- the top-N of each group (reused)

local function freshBuffers()
  bufs = { { n = 0, idx = {} }, { n = 0, idx = {} } }
  lastBuf = nil
  heaps = {}
  for g = 1, NGROUP do heaps[g] = { n = 0, c = {}, s = {}, w = {}, k = {}, f = {} } end
end
freshBuffers()

local fetched = nil      -- the ready-made list fetched by SV.step's first cold slice, adopted by the next (S14 fix round)
local adopting = nil     -- SV.step's adoption under way (SV.adoptBegin's cursor), a piece a slice
function SV.reset()
  ours = {}
  world = nil
  fetched = nil
  adopting = nil
  gen = gen + 1
  freshBuffers()
  SV.cache = {}
  SV.stats = { slices = 0, built = {}, last = nil, lastMs = nil, lastAt = nil, most = 0, finds = 0, jobs = 0,
    steps = 0, mostScores = 0, reruns = 0, refolds = 0, mostWorld = 0, narrowed = 0, scans = 0 }
end
SV.cache = {}

-- ---- what the search leaves out (the owner's M1-021-D4: content not known to be in WoW Forever is left out)
-- THE seam: NS.WikiData.hidden(kind, id) (M1-041's part and its reader: closed content and junk, the workshop's
-- lists), asked once per name when the index is built, with the Compendium's kind names (SV.WIKI_KIND: quest,
-- creature, item, place; a place by its map number). A name it answers true for is not in the index. When that
-- call appears later (its part loads after the index was built) the index is built again at the next search
-- (SV.fresh). Since M1-053 WikiData.hidden always exists and answers false without the KoboldDB_Compendium part: then
-- only the junk rule below applies and closed-raid creatures (Ragnaros 11502, Hakkar 14834, Kel'Thuzad 15990) and
-- their loot are still found; no id is listed here. The part appearing later rebuilds the index too (o.cp, w.cp).
local function hiddenFn()
  local WD = NS.WikiData
  local h = isTable(WD) and WD.hidden or nil
  return isFn(h) and h or nil
end
SV.hiddenFn = hiddenFn
-- M1-053: with the Compendium part installed its junk list replaces the temporary junk rule (junkName) for creatures
-- and items; quests keep the rule (the part lists no junk quest: the workshop tests quests by the same rule on the
-- fly). Without the part the rule applies as before. Read once per build (o.cp, w.cp; SV.fresh compares).
local function compendiumThere()
  local WD = NS.WikiData
  if isTable(WD) and isFn(WD.compendium) then
    local ok, c = pcall(WD.compendium)
    return ok and c ~= nil or false
  end
  return false
end
SV.compendiumThere = compendiumThere

local function idsAll()
  local N = NS.Now
  if isTable(N) and isFn(N.allIds) then return N.allIds() end
  local d = DB()
  return d and isFn(d.questIds) and d.questIds() or {}
end

local function ourIndex(side)
  local o = ours[side]
  if not o then
    o = { pos = 1, ready = false, quests = {}, reward = {}, byId = {}, npc = {}, item = {}, wn = {}, wi = {},
      out = { junk = 0, hidden = 0 }, hf = hiddenFn(), cp = compendiumThere() }
    ours[side] = o
  end
  return o
end

local function addRole(map, id, role, qid, w)
  if type(id) ~= "number" then return end
  if w then w[id] = true end
  local e = map[id]
  if not e then e = { starts = {}, ends = {}, objective = {}, needed = {} }; map[id] = e end
  local l = e[role]
  if l[#l] ~= qid then l[#l + 1] = qid end
end
-- the quest's people and items (Now.index's rules)
-- mineQ: a quest of this side (or of both): its people and items are marked in o.wn / o.wi, the "has quests"
-- weight of the order (the quests a row lists are this side's: SV.OTHER_SIDE)
local function addRoles(o, q, qid, mineQ)
  local st, en = isTable(q.starts) and q.starts or {}, isTable(q.ends) and q.ends or {}
  local wn, wi = mineQ and o.wn or nil, mineQ and o.wi or nil
  for _, n in ipairs(list(st.npc)) do addRole(o.npc, n, "starts", qid, wn) end
  for _, it in ipairs(list(st.item)) do addRole(o.item, it, "starts", qid, wi) end
  for _, n in ipairs(list(en.npc)) do addRole(o.npc, n, "ends", qid, wn) end
  for _, ob in ipairs(list(q.objectives)) do
    if type(ob) == "table" then
      if ob.kind == "npc" or ob.kind == "credit" then addRole(o.npc, ob.id, "objective", qid, wn)
      elseif ob.kind == "item" then addRole(o.item, ob.id, "objective", qid, wi) end
    end
  end
  for _, it in ipairs(list(q.needItems)) do addRole(o.item, it, "needed", qid, wi) end
  if type(q.sourceItem) == "number" then addRole(o.item, q.sourceItem, "needed", qid, wi) end
end

local function addReward(o, item, qid, mineQ)
  item = tonumber(item)
  if not item then return end
  if mineQ then o.wi[item] = true end
  local l = o.reward[item]
  if not l then l = {}; o.reward[item] = l end
  if l[#l] ~= qid then l[#l + 1] = qid end
end

-- the time in ms: the game's debugprofilestop, else os.clock (the tests' LuaJIT)
local function realClock()
  local f = rawget(_G, "debugprofilestop")
  if isFn(f) then
    local ok, v = pcall(f)
    if ok and type(v) == "number" then return v end
  end
  local o = rawget(_G, "os")                       -- the tests' LuaJIT (the game has debugprofilestop)
  if isTable(o) and isFn(o.clock) then return o.clock() * 1000 end
  return 0
end
SV.realClock = realClock
-- every slice and step reads the time through SV.clock: a test puts a stand-in clock here to check the time cap
-- (SV.STEP_MS) by the rule itself, not by the wall clock (review 2, M1-050)
SV.clock = realClock
local function clock() return SV.clock() end

-- ---- the world list
local function kdb() local K = rawget(_G, "KoboldDB") return isTable(K) and K or nil end
local function partLoaded(name)
  local K = kdb()
  if not (K and isFn(K.part)) then return false end
  local ok, p = pcall(K.part, name)
  return ok and isTable(p)
end
-- KoboldDB.raw.<part>.<name> (KoboldDB.lua: "Data lives in KoboldDB.raw.<part>.<name> = { [key] = "packed" }")
local function rawTable(part, name)
  local K = kdb()
  local r = K and isTable(K.raw) and K.raw[part] or nil
  r = isTable(r) and r[name] or nil
  return isTable(r) and r or nil
end

local byte, find, sub = string.byte, string.find, string.sub
-- a packed scalar at p (KoboldDB.decode's format): -> value, the position after it and its comma
local function scalar(s, p, keep)
  if not p then return nil, nil end
  local c = byte(s, p)
  if c == 126 then return nil, p + 2 end                      -- "~"
  local a, b = find(s, "^%-?[%d%.eE+]+", p)
  if not a then return nil, nil end
  if byte(s, b + 1) == 39 then                                -- "<len>'text"
    local len = tonumber(sub(s, a, b))
    if not len then return nil, nil end
    return keep and sub(s, b + 2, b + 1 + len) or nil, b + 3 + len
  end
  return tonumber(sub(s, a, b)), b + 2
end
SV.scalar = scalar

-- The fold of a data name for the world list: a plain name (printable ASCII, no "|" escape, no double or end
-- space: nearly every English name) is only lower-cased, which is what Names.fold answers for it (A-Z by byte
-- range; tests/lua/searchwide_mock.lua compares the two on every name); any other goes through SV.fold.
local lower = string.lower
local function plainName(name)
  return not find(name, "[^ -{}~]") and not find(name, "  ", 1, true) and byte(name, 1) ~= 32 and byte(name, -1) ~= 32
end
local function foldName(name)
  if plainName(name) then return lower(name) end
  return SV.fold(name)
end
SV.foldName = foldName

-- ---- what the search leaves out: hiddenFn above (the seam), and the temporary junk rule

-- TEMPORARY (until M1-041 ships the junk marks): the workshop's junk rule by name, ported line by line from
-- kobold-db/build/compendium_rules.py is_junk (the rule export_db.py ships as `junk`). Case matters where it does
-- there. Python's \b is a word edge: a word character is a letter, a digit or "_" (any byte of a non-ASCII letter
-- counts as one). Kept real names: Test of Faith, Test Your ..., The Gordok Taste Test, Toxic Test, High Test
-- Eternium Fishing Line, Old Murk-Eye, Tari'qa, Testament ..., Unstable Trigger. Remove this function (and its one
-- call in leftOut) once hidden() answers.
local function wb(c) return c ~= nil and (c >= 128 or c == 95 or (c >= 48 and c <= 57) or (c >= 65 and c <= 90)
  or (c >= 97 and c <= 122)) end
local function word(s, w)                         -- \bw\b (w starts and ends with a word character)
  local a = find(s, w, 1, true)
  while a do
    if not wb(byte(s, a - 1)) and not wb(byte(s, a + #w)) then return true end
    a = find(s, w, a + 1, true)
  end
  return false
end
local function starts(s, p) return find(s, p, 1, true) == 1 end
local function ends(s, p) return #s >= #p and find(s, p, #s - #p + 1, true) ~= nil end
-- the quick look first (nearly every name): a junk name holds two capitals in a row, or one of these in lower case
local JUNK_HINT = { "test", "dnt", "zz", "unused", "eprecat", "epricat", "monster - ", "(old)", "[ph]", "placeholder",
  "faction", "credit", "trigger", "stalker", "debug target", "doodad" }
local function junkName(n, l)
  if type(n) ~= "string" then return false end
  l = l or lower(n)
  local hint = find(n, "%u%u") or find(l, "%d [bpge]")
  if not hint then
    for i = 1, #JUNK_HINT do if find(l, JUNK_HINT[i], 1, true) then hint = true break end end
    if not hint then return false end
  end
  if not find(n, "%S") then return false end
  l = lower(n)
  -- JUNK_RE (any case)
  if (starts(l, "deprecated") or starts(l, "depricated")) and not wb(byte(l, 11)) then return true end
  if word(l, "deprecated") or word(l, "unused") then return true end
  if starts(l, "[dnt]") or (starts(l, "dnt") and not wb(byte(l, 4))) then return true end
  if starts(l, "test") and find(sub(l, 5, 5), "^%s") then
    local r = sub(l, 6)
    if not ((starts(r, "of") and not wb(byte(r, 3))) or (starts(r, "your") and not wb(byte(r, 5)))) then return true end
  end
  if find(l, "[ph]", 1, true) or starts(l, "monster - ") or find(l, "(old)", 1, true) then return true end
  -- JUNK_START, JUNK_ANY, the bare words
  for _, p in ipairs(SV.JUNK_START) do if starts(n, p) then return true end end
  for _, p in ipairs(SV.JUNK_ANY) do if find(n, p, 1, true) then return true end end
  if n == "OLD" or n == "DNT" or n == "test" or n == "TEST" then return true end
  local c3 = byte(n, 4)
  if (starts(n, "OLD") or starts(n, "QA")) then
    local c = starts(n, "OLD") and c3 or byte(n, 3)
    if c and c >= 65 and c <= 90 then return true end
  end
  if starts(n, "DNT") and not wb(c3) then return true end
  -- ^(Test|TEST|test)(\b|[A-Z]), but not ^Test (of|Your)\b, Testing, Testament
  local t4 = sub(n, 1, 4)
  if t4 == "Test" or t4 == "TEST" or t4 == "test" then
    local c = byte(n, 5)
    if (not wb(c) or (c >= 65 and c <= 90))
        and not ((starts(n, "Test of") and not wb(byte(n, 8))) or (starts(n, "Test Your") and not wb(byte(n, 10))))
        and not starts(n, "Testing") and not starts(n, "Testament") then return true end
  end
  -- "test" as a word anywhere, but not test of / test your / taste test / toxic test / high test
  if word(l, "test") and not (word(l, "test of") or word(l, "test your") or word(l, "taste test")
      or word(l, "toxic test") or word(l, "high test")) then return true end
  -- the capital words anywhere ("Shadowy Potion OLD"; "Old Murk-Eye" is real)
  for _, w in ipairs({ "OLD", "QA", "NYI", "PH", "DNT", "DND" }) do if word(n, w) then return true end end
  if find(n, "(DELETE ME)", 1, true) or word(n, "of Critical Testing") or word(n, "of Tradeskill Testing") then return true end
  -- \b\d+ (blue|purple|green|epic)\b, any case ("2100 Test 2h Axe 63 blue")
  for a, colour, b in string.gmatch(l, "()%d+ (%a+)()") do
    if (colour == "blue" or colour == "purple" or colour == "green" or colour == "epic")
        and not wb(byte(l, a - 1)) and not wb(byte(l, b)) then return true end
  end
  -- INVIS_RE (the game's invisible helpers)
  if find(n, "(Only GM can see it)", 1, true) or n == "Credit" or ends(n, "Credit Marker") or starts(n, "Trigger ")
      or word(n, "Trigger Invisible") or n == "Invisible Stalker" or word(n, "Debug Target")
      or word(n, "Quest Doodad") then return true end
  -- (?<!Unstable )(?<!Tru-)\bTrigger$ (also covers "\b(Mulgore|World|Cannon|Invisible|Wave) Trigger$")
  if ends(n, "Trigger") then
    local a = #n - 6
    if not wb(byte(n, a - 1)) and not (a > 9 and sub(n, a - 9, a - 1) == "Unstable ")
        and not (a > 4 and sub(n, a - 4, a - 1) == "Tru-") then return true end
  end
  return false
end
SV.JUNK_START = { "[PH]", "PH ", "[DNT]", "(DNT)", "DNT ", "[DND]", "zz", "ZZ", "Deprecated", "DEPRECATED", "[Deprecated",
  "Monster - ", "(OLD)", "OLD ", "<TXT>", "<NYI>", "NYI ", "Unused", "UNUSED", "[UNUSED]", "Placeholder", "[TEST]", "QA ",
  "QA_" }
SV.JUNK_ANY = { "[DNT]", "(DNT)", "[PH]", "(not a real faction)", "DNT KILL CREDIT" }
SV.junkName = junkName

-- a zone's id as the Compendium names a place: its map number ("m1429" -> 1429; the zone's own map when the data
-- gives one), else the key itself (a dungeon "d..." or a category "s..." has no map of its own)
function SV.placeId(key)
  local z = Z(key)
  if z and type(z.map) == "number" then return z.map end
  return tonumber(type(key) == "string" and key:match("^m(%d+)$") or nil) or key
end

-- is this name left out of the index? kind 1 .. 4, id (a zone's key), name (the data's, as written), hf (hiddenFn())
SV.HIDE_KIND = { "quest", "creature", "item", "place", "faction" }   -- 5 (M1-050): a hidden faction is never listed
local function isLeftOut(w, kind, id, name, hf, folded)
  if hf then
    local ok, h = pcall(hf, SV.HIDE_KIND[kind], id)   -- a zone by its KEY ("m233"): the part's zone keys (2026-12-13)
    if ok and h then if w then w.out.hidden = w.out.hidden + 1 end return true end
  end
  -- TEMPORARY rule (see junkName): the fallback when the Compendium part is absent; with it, quests only (M1-053)
  if kind ~= 4 and not (w and w.cp and kind ~= 1) and junkName(name, folded) then
    if w then w.out.junk = w.out.junk + 1 end
    return true
  end
  return false
end
SV.isLeftOut = isLeftOut

-- what the index was built against: the data parts loaded and the hidden() call (SV.fresh compares)
local function partsSig()
  local K = rawget(_G, "KoboldDB")
  local n = 0
  if isTable(K) and isTable(K.parts) then for _ in pairs(K.parts) do n = n + 1 end end
  return n
end

local function newWorld()
  return { n = 0, nm = {}, nm2 = {}, kd = {}, id = {}, rk = {}, ready = false, src = nil, at = 1, read = 0, total = 0,
    counts = { 0, 0, 0, 0, 0, 0, 0, 0 }, skip = {}, prebuilt = false, hasQuests = false, out = { junk = 0, hidden = 0 },
    parts = partsSig(), hf = hiddenFn(), cp = compendiumThere() }
end

local function add(w, kind, id, f, f2, rk)
  if type(f) ~= "string" or f == "" then return end
  local n = w.n + 1
  w.n = n
  w.nm[n], w.kd[n], w.id[n], w.rk[n] = f, kind, id, rk or 0
  if f2 and f2 ~= f then w.nm2[n] = f2 end
  w.counts[kind] = w.counts[kind] + 1
end

-- one packed record of a table: its name (field 1) and its sort key
local function addPacked(w, s, id, v)
  local a, b, len = find(v, "^%[(%d+)'")
  if not a then return end
  len = tonumber(len)
  local name = sub(v, b + 1, b + len)
  local pl = plainName(name)
  local f = pl and lower(name) or SV.fold(name)
  if isLeftOut(w, s.kind, id, name, w.hf, pl and f or nil) then return end   -- f is the name in lower case only when plain
  local p = b + len + 2
  local rk = 0
  if s.how == "npc" then                        -- name, title, minLevel, maxLevel
    local _, lo, hi
    _, p = scalar(v, p)
    lo, p = scalar(v, p)
    hi = scalar(v, p)
    rk = tonumber(hi) or tonumber(lo) or 0
  elseif s.how == "item" and s.quality then     -- name, description, quality
    local q
    _, p = scalar(v, p)
    q = scalar(v, p)
    rk = 10 - (tonumber(q) or 0)
  else
    rk = 10
  end
  add(w, s.kind, id, f, nil, rk)
end

local function addZone(w, key)
  local z = Z(key)
  local name = zoneName(key, nil)
  local f = SV.fold(name)
  local f2 = (z and type(z.name) == "string" and z.name ~= name) and SV.fold(z.name) or nil
  add(w, 4, key, f, f2, ZONE_ORDER[z and z.kind or "zone"] or 5)
end

-- The Compendium's own kinds that no list ships (M1-050): classes (6), races (7) and professions (8), a handful of
-- rows from the Compendium part's game tables (WikiClassData, WikiProfData: the pages' own lists), and the
-- factions (5) when the list had none (the built world list: the part's factionIds, hidden ones left out). Added
-- once, when the world list is whole. A list whose arrays are the part's own is copied first (never changed).
function SV.addExtras(w)
  if not isTable(w) or w.extras then return 0 end
  w.extras = true
  local rows = {}
  local CD, PD = NS.WikiClassData, NS.WikiProfData
  if isTable(CD) and isFn(CD.classes) then
    local ok, l = pcall(CD.classes)
    for _, c in ipairs(ok and isTable(l) and l or {}) do
      if isTable(c) and type(c.name) == "string" then rows[#rows + 1] = { 6, c.id, c.name, 0 } end
    end
  end
  if isTable(CD) and isFn(CD.races) then
    local ok, l = pcall(CD.races)
    for _, r in ipairs(ok and isTable(l) and l or {}) do
      if isTable(r) and type(r.name) == "string" then rows[#rows + 1] = { 7, r.id, r.name, 0 } end
    end
  end
  if isTable(PD) and isTable(PD.PROFS) and isFn(PD.name) then
    for _, p in ipairs(PD.PROFS) do
      local ok, n = pcall(PD.name, p.id)
      if ok and type(n) == "string" and not n:find("^Profession ") then rows[#rows + 1] = { 8, p.id, n, 0 } end
    end
  end
  if (w.counts[5] or 0) == 0 then
    local K = kdb()
    local C = K and isFn(K.part) and select(2, pcall(K.part, "Compendium")) or nil
    if isTable(C) and isFn(C.factionIds) and isFn(C.faction) then
      local ok, ids = pcall(C.factionIds)
      for _, id in ipairs(ok and isTable(ids) and ids or {}) do
        local okF, f = pcall(C.faction, id)
        if okF and isTable(f) and type(f.name) == "string" and f.shown ~= 0 and f.shown ~= false
            and not isLeftOut(w, 5, id, nil, w.hf) then
          rows[#rows + 1] = { 5, id, f.name, 0 }
        end
      end
    end
  end
  if #rows == 0 then return 0 end
  if w.shared then
    local nm, kd, id, rk = {}, {}, {}, {}
    for i = 1, w.n do nm[i], kd[i], id[i], rk[i] = w.nm[i], w.kd[i], w.id[i], w.rk[i] end
    w.nm, w.kd, w.id, w.rk, w.shared = nm, kd, id, rk, nil
  end
  for _, r in ipairs(rows) do add(w, r[1], r[2], SV.fold(r[3]), nil, r[4]) end
  return #rows
end

-- The adoption runs as a cursor (S14 fix round: its hidden filter read 38,000 names in one go, 14 to 21 ms): a check
-- of every entry, the hidden filter, the counts, each a piece at a time with the clock looked at every
-- SV.ADOPT_CHECK entries. NOTHING of the list is searchable before the whole filter has run: `world` is set only at
-- the very end (SV.ready is false until then, so a search made meanwhile answers "building"), never a list half
-- filtered. SV.adoptBegin(l) -> cursor; SV.adoptStep(a, ms) -> done, ok, why (ms nil = to the end).
SV.ADOPT_CHECK = 500
function SV.adoptBegin(l)
  local a = { l = l, phase = 0, i = 1 }
  if not isTable(l) then a.done, a.ok, a.why = true, false, "not a table" return a end
  local n = tonumber(l.n)
  if not n or n < 1 then a.done, a.ok, a.why = true, false, "no names" return a end
  for _, k in ipairs({ "name", "kind", "id", "sort" }) do
    if not isTable(l[k]) or l[k][1] == nil or l[k][n] == nil then a.done, a.ok, a.why = true, false, "the " .. k .. " array is not " .. n .. " long" return a end
  end
  local w = newWorld()
  w.n, w.nm, w.kd, w.id, w.rk = n, l.name, l.kind, l.id, l.sort
  w.prebuilt, w.ready = true, true
  a.w, a.n, a.phase = w, n, 1
  return a
end

function SV.adoptStep(a, ms)
  if not isTable(a) then return true, false, "no adoption" end
  if a.done then return true, a.ok, a.why end
  local w, n = a.w, a.n
  local t0, every = clock(), SV.ADOPT_CHECK
  local function over(i) return ms and i % every == 0 and clock() - t0 >= ms end
  -- 1: every entry checked once (review): a name that is not text, a kind or a sort key that is not a number, or no id
  -- refuses the list (the world list is then built here)
  if a.phase == 1 then
    local i = a.i
    while i <= n do
      local k = w.kd[i]
      if type(w.nm[i]) ~= "string" or type(k) ~= "number" or w.id[i] == nil or type(w.rk[i]) ~= "number" then
        a.done, a.ok, a.why = true, false, "entry " .. i .. " is not a name, a kind, an id and a sort number"
        return true, false, a.why
      end
      i = i + 1
      if over(i) then a.i = i return false end
    end
    a.phase, a.i = 2, 1
    if w.hf then a.nm, a.kd, a.id, a.rk, a.m = {}, {}, {}, {}, 0 else a.phase = 3 end
  end
  -- 2: hidden() (M1-041) leaves names out: the list copied without them (names only folded: the junk rule, which
  -- reads the name as written, is the list maker's to apply)
  if a.phase == 2 then
    local i, m = a.i, a.m
    local nm, kd, id, rk = a.nm, a.kd, a.id, a.rk
    while i <= n do
      if not SV.HIDE_KIND[w.kd[i]] or not isLeftOut(w, w.kd[i], w.id[i], nil, w.hf) then
        m = m + 1
        nm[m], kd[m], id[m], rk[m] = w.nm[i], w.kd[i], w.id[i], w.rk[i]
      end
      i = i + 1
      if over(i) then a.i, a.m = i, m return false end
    end
    w.n, w.nm, w.kd, w.id, w.rk = m, nm, kd, id, rk
    a.phase, a.i = 3, 1
  elseif a.phase == 3 and a.i == 1 and not w.hf then
    w.shared = true                    -- the arrays are the list's own: SV.addExtras copies them before adding
  end
  -- 3: the counts (a kind this file has no group for, a later list's new kind, is left out, never counted)
  if a.phase == 3 then
    local i = a.i
    while i <= w.n do
      local k = w.kd[i]
      if w.counts[k] then w.counts[k] = w.counts[k] + 1 else w.skip[k] = true end
      if k == 1 then w.hasQuests = true end
      i = i + 1
      if over(i) then a.i = i return false end
    end
    a.phase = 4
    if ms and clock() - t0 >= ms then return false end
  end
  -- 4: the extras, then the list is the world: searchable from here on, not before
  SV.addExtras(w)
  if not partLoaded("Quests") then w.skip[1], w.skip[2] = true, true end
  if not partLoaded("Items") and not partLoaded("Quests") then w.skip[3] = true end
  w.read, w.total = n, n
  world = w
  gen = gen + 1
  lastBuf = nil
  a.done, a.ok = true, true
  return true, true
end

-- The ready-made list (M1-042): { n, name = { folded names }, kind = { 1 .. 4 }, id = { ids; a zone's key },
-- sort = { small numbers } }, every array n long. -> true, or false and why. A kind whose data part is not loaded
-- is left out of the results (the rows could not be shown). At once (SV.step adopts a piece a slice).
function SV.adopt(l)
  local _, ok, why = SV.adoptStep(SV.adoptBegin(l), nil)
  if ok then return true end
  return false, why
end

local function readyMade()
  local K = kdb()
  local p = K and isFn(K.part) and select(2, pcall(K.part, "Search")) or nil
  if isTable(p) and isFn(p.list) then
    local ok, l = pcall(p.list)
    if ok and isTable(l) then return l end
  end
  return SV.readyMade
end

local function worldInit()
  if world then return world end
  if adopting then                   -- one under way (SV.step's): finished at once for a caller that needs the world now
    local a = adopting
    adopting = nil
    SV.adoptStep(a, nil)
    if world then return world end
    fetched = false                  -- refused: the world list is built here
  end
  local l
  if fetched ~= nil then l = fetched or nil fetched = nil else l = readyMade() end
  if l and SV.adopt(l) then return world end
  local w = newWorld()
  local src = {}
  local d = DB()
  -- a data layer that lists its own ids (DB.npcIds / DB.itemIds: the tests' stand-in data) is read through its
  -- records; Candle's DB.lua has neither, so the packed records of the parts are read name first
  local dbNpcs = d and isFn(d.npcIds) and isFn(d.npc)
  local dbItems = d and isFn(d.itemIds) and isFn(d.item)
  if dbNpcs then
    src[#src + 1] = { kind = 2, how = "dbnpc", keys = d.npcIds() }
  elseif partLoaded("Quests") then
    local t = rawTable("quests", "npcs")
    if t then src[#src + 1] = { kind = 2, how = "npc", t = t } end
  end
  local items = (not dbItems) and partLoaded("Items") and rawTable("items", "item") or nil
  if dbItems then
    src[#src + 1] = { kind = 3, how = "dbitem", keys = d.itemIds() }
  elseif items then
    local f = rawTable("items", "fields")
    f = isTable(f) and f.item or nil
    -- the field order is the file's own (fields.item): name first and quality third, as today; else no quality
    local ok = isTable(f) and f[1] == "name"
    src[#src + 1] = { kind = 3, how = "item", t = items, quality = ok and f[3] == "quality" or nil, named = ok }
    if not ok then src[#src] = nil end
  elseif partLoaded("Quests") then
    local t = rawTable("quests", "items")
    if t then src[#src + 1] = { kind = 3, how = "qitem", t = t } end
  end
  src[#src + 1] = { kind = 4, how = "zone", keys = d and isFn(d.zones) and d.zones() or {} }
  local total = 0
  for _, s in ipairs(src) do
    if s.t then
      local c = 0
      for _ in pairs(s.t) do c = c + 1 end
      s.count = c
    else
      s.count = #s.keys
    end
    total = total + s.count
  end
  w.src, w.total = src, total
  w.from = {}
  for _, s in ipairs(src) do w.from[#w.from + 1] = s.how end
  world = w
  return w
end

-- one slice of the world list: at most `budget` records -> done
local function worldStep(budget)
  local w = worldInit()
  if w.ready then return true end
  local d0 = DB()
  local done = 0
  local t0, check = clock(), 250
  while done < budget do
    if done >= check then                    -- the time cap (SV.STEP_MS): a slow client reads less a slice
      if clock() - t0 >= SV.STEP_MS then break end
      check = done + 250
    end
    local s = w.src[w.at]
    if not s then break end
    if s.keys then
      s.pos = s.pos or 1
      while done < budget and done < check and s.pos <= #s.keys do
        local key = s.keys[s.pos]
        if s.how == "zone" then if not isLeftOut(w, 4, key, nil, w.hf) then addZone(w, key) end
        else
          local rec = s.how == "dbnpc" and d0.npc(key) or d0.item(key)
          if isTable(rec) and type(rec.name) == "string" and not isLeftOut(w, s.kind, key, rec.name, w.hf) then
            local rk = s.how == "dbnpc" and (tonumber(rec.maxLevel) or tonumber(rec.minLevel) or 0)
              or (10 - (tonumber(rec.quality) or 0))
            add(w, s.kind, key, foldName(rec.name), nil, rk)
          end
        end
        s.pos = s.pos + 1
        done = done + 1
      end
      if s.pos > #s.keys then w.at = w.at + 1 end
    else
      local t, k, v = s.t, s.key, nil
      local ended = false
      while done < budget and done < check do
        k, v = next(t, k)
        if k == nil then ended = true break end
        done = done + 1
        if type(v) == "string" then addPacked(w, s, k, v) end
      end
      s.key = k
      if ended then w.at = w.at + 1 end
    end
  end
  w.read = w.read + done
  if done > SV.stats.mostWorld then SV.stats.mostWorld = done end
  if not w.src[w.at] then
    w.ready = true
    w.src = nil                     -- the record tables are the data addon's: no reference kept
    SV.addExtras(w)
    SV.stats.world ={ creatures = w.counts[2], items = w.counts[3], zones = w.counts[4], quests = w.counts[1] }
  end
  return w.ready
end

-- Is the index still built against what is there now? A Kobold DB part that registered since (a part loaded late:
-- KoboldDB has no load callback, so the count of KoboldDB.parts is compared) drops the world list; hidden() that
-- appeared (or changed) since drops the whole index. Either is built again, a slice a frame, at the next search
-- (SV.start answers "building" and the view builds it). Not while a build runs. -> true when something was dropped
local building = {}
function SV.fresh()
  if next(building) then return false end
  local hf, cpt, dropped = hiddenFn(), compendiumThere(), false
  for side, o in pairs(ours) do
    if o.hf ~= hf or o.cp ~= cpt then ours[side] = nil dropped = true end
  end
  if world and (world.hf ~= hf or world.cp ~= cpt or world.parts ~= partsSig()) then
    world = nil
    dropped = true
  end
  if dropped then
    gen = gen + 1
    lastBuf = nil
    SV.cache = {}
    SV.stats.stale = (SV.stats.stale or 0) + 1
  end
  return dropped
end

function SV.ready(side)
  side = side == "H" and "H" or "A"
  return ourIndex(side).ready and world ~= nil and world.ready
end

-- One slice: at most `budget` quests of the walk, then SV.WORLD_BUDGET records of the world list a slice.
-- -> done, fraction (0 .. 1)
function SV.step(side, budget)
  side = side == "H" and "H" or "A"
  budget = tonumber(budget) or SV.BUDGET
  SV.stats.slices = SV.stats.slices + 1
  -- a cold start (S14 fix round, review S14 SF2): fetching the ready-made list and adopting it each take a slice of
  -- their own, before the quest walk; the fetch itself (KoboldDB.part("Search").list()) is the data addon's, one call
  if not world then
    if fetched == nil then
      -- the data addon's list made a step at a time when it can (KoboldDB.part("Search").listStep(ms)), else at once
      local K = kdb()
      local okP, p = false, nil
      if K and isFn(K.part) then okP, p = pcall(K.part, "Search") end
      if okP and isTable(p) and isFn(p.listStep) then
        local okS, done, l = pcall(p.listStep, SV.STEP_MS)
        if okS and not done then return false, 0 end
        if okS and isTable(l) then fetched = l return false, 0 end
      end
      fetched = readyMade() or false
      if fetched then return false, 0 end
    end
    -- the adoption a piece a slice (its cursor); the world is set only when the whole filter has run
    if fetched and not adopting then adopting = SV.adoptBegin(fetched) fetched = nil end
    if adopting then
      local done, ok = SV.adoptStep(adopting, SV.STEP_MS)
      if not done then return false, 0 end
      adopting = nil
      if ok then return false, 0 end
      fetched = false                -- refused: worldInit builds the world list
    end
    worldInit()
    if world and world.prebuilt then return false, 0 end
  end
  local o = ourIndex(side)
  local w = worldInit()
  local ids = idsAll()
  local n = #ids
  local function frac()
    local all = n + w.total
    return all > 0 and min(1, ((o.ready and n or (o.pos - 1)) + w.read) / all) or 1
  end
  if not o.ready then
    local stop = min(n, o.pos + budget - 1)
    if stop - o.pos + 1 > SV.stats.most then SV.stats.most = stop - o.pos + 1 end
    local t0, i = clock(), o.pos
    while i <= stop do
      local id = ids[i]
      local q = Q(id, side)
      if q then
        -- a quest left out (hidden() or the junk rule) is not searched by name; its number typed still finds it, and
        -- who gives and takes it is still known (the quests under a person)
        if not isLeftOut(o, 1, id, q.name, o.hf) then
          local f, fe = foldedOf("quest", id, side, q.name)
          local e = { id = id, f = f, fe = fe, side = q.side, lv = tonumber(q.level) }
          o.quests[#o.quests + 1] = e
          o.byId[id] = e
        end
        local mineQ = not (q.side and q.side ~= side)
        local rw = isTable(q.reward) and q.reward or nil
        if rw then
          for _, it in ipairs(list(rw.items)) do addReward(o, isTable(it) and it[1] or it, id, mineQ) end
          for _, it in ipairs(list(rw.choices)) do addReward(o, isTable(it) and it[1] or it, id, mineQ) end
        end
        addRoles(o, q, id, mineQ)
      end
      i = i + 1
      -- the time cap (SV.STEP_MS; review S14 SF2: a slice of 400 quests took 10.6 ms): the rest waits a frame
      if (i - o.pos) % 25 == 0 and clock() - t0 >= SV.STEP_MS then break end
    end
    stop = i - 1
    o.pos = stop + 1
    if o.pos > n then
      o.ready = true
      SV.stats.built[side] = #o.quests
    end
    if not (o.ready and w.ready) then return false, frac() end
    return true, 1
  end
  if worldStep(SV.WORLD_BUDGET) then return true, 1 end
  return false, frac()
end

-- The whole index a slice a frame through NS.after; onReady() when whole. Without a timer it is built at once
-- (said by SV.stats.oneGo; only a client without C_Timer, which Forever has: PLAN.md 7).
SV.progress = {}
function SV.build(side, onReady)
  side = side == "H" and "H" or "A"
  if SV.ready(side) then if isFn(onReady) then pcall(onReady) end return true end
  local b = building[side]
  if b then
    if isFn(onReady) then b.fns[#b.fns + 1] = onReady end
    return false
  end
  b = { fns = { onReady } }
  building[side] = b
  -- onReady(true) when whole; onReady(false, err) when a slice failed (V17: the view then says so, never
  -- "Building the index ..." for ever; the next search tries again)
  local function finish(okAll, err)
    building[side] = nil
    if okAll ~= false then SV.progress[side] = 1 end
    for _, fn in ipairs(b.fns) do if isFn(fn) then pcall(fn, okAll ~= false, err) end end
  end
  local function slice()
    local ok, done, frac = pcall(SV.step, side, SV.BUDGET)
    if not ok then
      SV.stats.error = tostring(done)
      if isFn(NS.caught) then NS.caught("the search index", done) end
      finish(false, tostring(done))
      return
    end
    SV.progress[side] = frac
    if isFn(SV.onSlice) then pcall(SV.onSlice, side, frac) end
    if done then finish() return end
    if isFn(NS.after) and NS.after(0, slice) then return end
    -- no timer: the rest at once
    SV.stats.oneGo = true
    local guard = 0
    while not done and guard < 100000 do
      ok, done = pcall(SV.step, side, SV.BUDGET)
      if not ok then SV.stats.error = tostring(done) finish(false, tostring(done)) return end
      guard = guard + 1
    end
    finish(true)
  end
  SV.progress[side] = 0
  slice()
  return SV.ready(side)
end

-- what the index holds, for the tests: { quests, creatures, items, zones, prebuilt, from }
function SV.indexCounts(side)
  local o = ours[side == "H" and "H" or "A"]
  local w = world
  return { quests = o and #o.quests or 0, creatures = w and w.counts[2] or 0, items = w and w.counts[3] or 0,
    zones = w and w.counts[4] or 0, listQuests = w and w.counts[1] or 0, prebuilt = w and w.prebuilt or false,
    from = w and w.from or nil, ready = w and w.ready or false,
    -- left out (M1-021-D4): by hidden() (M1-041) and by the temporary junk rule, the world list's and the quests'
    hidden = (w and w.out.hidden or 0) + (o and o.out.hidden or 0), junk = (w and w.out.junk or 0) + (o and o.out.junk or 0),
    hiddenCall = hiddenFn() ~= nil }
end

-- ---------------------------------------------------------------- the search
-- The order in a group: the match (0 exact .. 4 words apart), then people / items with quests before those
-- without (`weight`), then the small sort key `rk` (level; an item's quality, best first; a zone's kind), then the
-- folded name `sk` (made once with the row), then the level, then the id. The comparator folds nothing.
local function before(a, b)
  if a.score ~= b.score then return a.score < b.score end
  if (a.weight or 0) ~= (b.weight or 0) then return (a.weight or 0) > (b.weight or 0) end
  if (a.rk or 0) ~= (b.rk or 0) then return (a.rk or 0) < (b.rk or 0) end
  local na, nb = a.sk or "", b.sk or ""
  if na ~= nb then return na < nb end
  if (a.lv or 0) ~= (b.lv or 0) then return (a.lv or 0) < (b.lv or 0) end
  if a.id and b.id and type(a.id) == type(b.id) then return a.id < b.id end
  return tostring(a.id or a.key) < tostring(b.id or b.key)
end
local function sortScored(t)
  table.sort(t, before)
  return t
end
SV.sortScored = sortScored

local function uniq(...)
  local out, seen = {}, {}
  for i = 1, select("#", ...) do
    for _, id in ipairs(select(i, ...) or {}) do
      if not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
  end
  return out
end


-- THE rule for the other faction's quests (one constant; the same in All quests and At my level, review V9):
-- SV.OTHER_SIDE = false leaves them out everywhere in Search (a quest's name, a quest number typed, the quests
-- under a person or an item) and counts the quests left out by name or number, once each.
local function mine(q, side)
  if SV.OTHER_SIDE then return true end
  return not (q and q.side and q.side ~= side)
end
SV.mine = mine

-- The data's "not in the game yet" (Model.notInGameHidden, the one rule: marked, the switch off, not in the log
-- nor handed in). SV.HIDE_NOT_IN_GAME = true: such a quest found by its name is left out and counted (the
-- Compendium's way, M1-021-D4: what is not known to exist in Forever is left out); a quest's number typed still
-- finds it. false (today, P3-051-D2): found, greyed, labelled (SV.questRow).
local function notInGame(id, env)
  if not SV.HIDE_NOT_IN_GAME then return false end
  local M = NS.Model
  if not (isTable(M) and isFn(M.notInGameHidden)) then return false end
  local ok, h = pcall(M.notInGameHidden, id, env)
  return ok and h == true
end

-- the rank of a name that holds every word (the scan's test passed): Names.matchFolded (1 .. 4) shifted to 0 .. 3,
-- else 4 (every word, apart). No pcall per name: matchFolded is a plain logic call; SV.score (with its pcall) is
-- the fallback when Names.lua is not there.
local function rank1(f, qf, ws, mf)
  if not f then return nil end
  if mf then
    local r = mf(qf, f)
    if r then return r - 1 end
    if #ws > 1 then
      for i = 1, #ws do if not find(f, ws[i], 1, true) then return nil end end
      return 4
    end
    return nil
  end
  return SV.score(f, qf, ws)
end
local function rankOf(f1, f2, qf, ws, mf)
  if mf == nil then
    local N = NS.Names
    mf = isTable(N) and isFn(N.matchFolded) and N.matchFolded or false
  end
  local s = rank1(f1, qf, ws, mf or nil)
  if f2 then
    local s2 = rank1(f2, qf, ws, mf or nil)
    if s2 and (not s or s2 < s) then s = s2 end
  end
  return s
end

-- every word of the text in f (the scan's test: a name matches only when every word is in it)
local function allWords(f, ws, nw)
  if not f then return false end
  for i = 1, nw do if not find(f, ws[i], 1, true) then return false end end
  return true
end

-- ---- the top N of a group: a bounded heap whose root is the worst kept (no table made: parallel arrays reused)
local function worse(h, i, j)       -- is entry i after entry j in the order?
  local s1, s2 = h.s[i], h.s[j]
  if s1 ~= s2 then return s1 > s2 end
  local w1, w2 = h.w[i], h.w[j]
  if w1 ~= w2 then return w1 < w2 end
  local k1, k2 = h.k[i], h.k[j]
  if k1 ~= k2 then return k1 > k2 end
  local f1, f2 = h.f[i], h.f[j]
  if f1 ~= f2 then return f1 > f2 end
  return h.c[i] > h.c[j]
end
local function swap(h, i, j)
  h.c[i], h.c[j] = h.c[j], h.c[i]
  h.s[i], h.s[j] = h.s[j], h.s[i]
  h.w[i], h.w[j] = h.w[j], h.w[i]
  h.k[i], h.k[j] = h.k[j], h.k[i]
  h.f[i], h.f[j] = h.f[j], h.f[i]
end
local function siftDown(h, i, n)
  while true do
    local l, r, m = i * 2, i * 2 + 1, i
    if l <= n and worse(h, l, m) then m = l end
    if r <= n and worse(h, r, m) then m = r end
    if m == i then return end
    swap(h, i, m)
    i = m
  end
end
local function heapPut(h, cap, c, s, w, k, f)
  local n = h.n
  if n < cap then
    n = n + 1
    h.n = n
    h.c[n], h.s[n], h.w[n], h.k[n], h.f[n] = c, s, w, k, f
    local i = n
    while i > 1 do
      local p = floor(i / 2)
      if worse(h, i, p) then swap(h, i, p) i = p else break end
    end
    return
  end
  -- full: the new one goes in only when it is before the worst kept (the root)
  local hs, hw, hk, hf = h.s[1], h.w[1], h.k[1], h.f[1]
  if s > hs or (s == hs and (w < hw or (w == hw and (k > hk or (k == hk and (f > hf or (f == hf and c > h.c[1])))))))
  then return end
  h.c[1], h.s[1], h.w[1], h.k[1], h.f[1] = c, s, w, k, f
  siftDown(h, 1, n)
end
-- the kept entries in order, best first, as a new list of candidates (at most SV.MAX numbers)
local function heapList(h)
  local n = h.n
  for last = n, 2, -1 do swap(h, 1, last) siftDown(h, 1, last - 1) end
  local out = {}
  for i = 1, n do out[i] = h.c[i] end
  h.n = 0
  return out
end
SV.heapPut, SV.heapList = heapPut, heapList

-- A search is a job (SV.start), stepped a slice at a time (review V5; M1-038):
--   "scan"   every name (the quests' and the world list's) tested for every word of the text: SV.SCAN names a
--            step, into a reused buffer of candidates. When the text only grew since the last whole scan (same side,
--            no name changed since), only that scan's candidates are tested ("narrowed"): every later letter is one
--            short step.
--   "select" the candidates ranked (SV.score), the other faction's quests and those not in the game yet left out
--            and counted, each group's count, and each group's best SV.MAX kept by a bounded heap: the full list is
--            never sorted. SV.SCAN candidates a step.
--   then the first SV.CAP rows of each group are made; the rest only when asked (SV.rows: "Show all", chat).
-- SV.query runs a job to its end at once (chat, tests).
--   res.short = true: too few letters (no search). res.building = true: the index is not whole yet.
--   quests  { id, score, sk, lv, rk }   people { id, name, title, score, sk, rk, starts, ends, objective, quests }
--   items   { id, name, score, sk, rk, starts, needed, reward, quests }      zones { key, name, score, sk, kind, rk }
--   found   matches per group (after what is left out); listed: rows that can be shown per group (at most SV.MAX)
--   hidden  quests of the other faction left out (by name or by the number typed), each counted once
--   notInGame  quests left out as not in the game yet (by name)
local Job = {}
Job.__index = Job
-- the quests a job has already counted or listed: ONE table reused by every job, marked with the job's number (a
-- table a job grew to 700 entries for "the" was most of a keystroke's garbage)
local HID, ser = {}, 0
local function nextSer() ser = ser + 1 return ser end

local function otherBuf() return (lastBuf == bufs[1]) and bufs[2] or bufs[1] end

-- the scan's source and buffer, from scratch or narrowed from the last whole scan
local function scanFrom(job, narrow)
  local prev = lastBuf
  local qf = job.res.folded
  job.src = nil
  if narrow and SV.NARROW and prev and prev.done and prev.side == job.side and prev.gen == gen and prev.q
      and #qf > #prev.q and sub(qf, 1, #prev.q) == prev.q then
    job.src, job.srcOwner = prev, prev.owner
  end
  local out = otherBuf()
  out.owner, out.n, out.done, out.q, out.side, out.gen = job, 0, false, qf, job.side, gen
  job.out = out
  job.pos = 1
  job.total = job.src and job.src.n or (job.nq + world.n)
  job.narrowed = job.src ~= nil
end

-- opts (M1-050) = { wide = true }: the Compendium's search (SV.host() == "compendium"): every group (factions,
-- classes, races, professions; the zones split into places, dungeons and raids, battlegrounds; quest categories left
-- out: no page) and the filter keys of NS.SearchKeys (the prototype's grammar). Without it: Candle's own Search, as
-- before (no key is parsed, four groups).
function SV.start(text, env, opts)
  env = isTable(env) and env or {}
  local wide = isTable(opts) and opts.wide == true
  local side = sideOf(env)
  local raw = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local res = { text = raw, quests = {}, people = {}, items = {}, zones = {}, hidden = 0, notInGame = 0,
    found = { quests = 0, people = 0, items = 0, zones = 0 }, listed = { quests = 0, people = 0, items = 0, zones = 0 },
    byQ = {}, byP = {}, byI = {}, pre = 0 }
  if wide then
    res.wide = true
    for g = 5, NGROUP do res[GROUP[g]] = {} res.found[GROUP[g]] = 0 res.listed[GROUP[g]] = 0 end
  end
  -- the filter keys: the words left go to the name scan, the tokens are tested in the select (cheap ones first)
  local SKs = NS.SearchKeys
  local F, nameText = nil, raw
  if wide and isTable(SKs) and isFn(SKs.parse) and SKs.hasKey(raw) then
    local okP, p = pcall(SKs.parse, raw)
    if okP and isTable(p) and #p.toks > 0 then
      local o0 = ourIndex(side)
      local okC, compiled = pcall(SKs.compile, p.toks, { side = side, fold = SV.fold, npcRoles = o0.npc,
        reward = o0.reward, itemByName = SV.itemByName })
      if okC and compiled then
        F, nameText = compiled, p.text
        res.toks = p.toks
      elseif not okC and isFn(NS.caught) then NS.caught("the search's filters", compiled) end
    end
  end
  res.filter = F
  local qf = SV.fold(nameText)
  res.folded = qf
  res.side = side
  local job = setmetatable({ res = res, env = env, side = side, stage = "scan", pos = 1, ms = 0, steps = 0,
    done = false, hid = HID, ser = nextSer(), wide = wide, flt = F }, Job)
  local asId = (not F) and tonumber(raw) or nil
  local qa = asId and Q(asId, side) or nil
  if #qf < SV.MIN and not qa and not F then res.short = true job.done = true return job end
  SV.fresh()                                   -- a part loaded late, or hidden() appeared: built again first
  if not SV.ready(side) then res.building = true job.done = true return job end
  local ck = side .. (wide and "\1w" or "") .. "\0" .. qf .. (F and ("\2" .. F.sig) or "")
  job.ck = ck
  local hit = SV.cache[ck]
  if hit then job.res, job.done, job.cached = hit, true, true return job end
  SV.stats.jobs = SV.stats.jobs + 1
  job.ws = words(qf)
  job.o = ourIndex(side)
  job.nq = world.hasQuests and 0 or #job.o.quests
  res.src = { o = job.o, w = world, nq = job.nq, ws = job.ws, env = env }
  if qa then
    HID[asId] = job.ser                       -- seen: the walk does not list it again
    if mine(qa, side) then
      local r = { id = asId, score = -1, sk = "", lv = tonumber(qa.level), rk = 0 }
      res.quests[1] = r
      res.byQ[asId] = r
      res.pre = 1
    else
      res.hidden = res.hidden + 1             -- a number typed follows the same rule (V9)
      res.hiddenId = asId
    end
    -- a short number (fewer than SV.MIN letters) finds only that quest: no name is searched for "12"
    if #qf < SV.MIN then
      res.found.quests, res.listed.quests = #res.quests, #res.quests
      res.sel = { quests = {}, people = {}, items = {}, zones = {} }
      job.done = true
      return job
    end
  end
  job.hidden0 = res.hidden
  scanFrom(job, true)
  return job
end

-- one row of a group, made from its candidate (asked only for rows that are shown: SV.rows)
local NONE = { starts = {}, ends = {}, objective = {}, needed = {} }
local function keep(ids, side)
  local out = {}
  for _, id in ipairs(list(ids)) do
    local q = Q(id, side)
    if q and mine(q, side) then out[#out + 1] = id end
  end
  return out
end
-- an item's records: the Quests part's (roles, sources) and the Items part's (every item: name, quality)
local function itemRecords(id)
  local d = DB()
  local rec = d and isFn(d.item) and d.item(id) or nil
  local K, full = kdb(), nil
  if K and isFn(K.item) then
    local ok, r = pcall(K.item, id)
    if ok and isTable(r) then full = r end
  end
  return rec, full
end
SV.itemRecords = itemRecords

-- a creature's English name from the data: the Quests part's record, else the Compendium part's (NS.WikiData); nil
-- when neither names it
local function creatureName(id)
  local WD = NS.WikiData
  if isTable(WD) and isFn(WD.creatureName) then
    local ok, n = pcall(WD.creatureName, id)
    if ok and type(n) == "string" then return n end
  end
  local d = DB()
  local rec = d and isFn(d.npc) and d.npc(id) or nil
  return rec and rec.name or nil
end
SV.creatureName = creatureName
-- cheap first: a record in the Quests part names it; else ask for the name
local function npcNamed(id)
  local n, h = rawTable("quests", "npcs"), rawTable("quests", "npcsH")
  if (n and n[id]) or (h and h[id]) then return true end
  return creatureName(id) ~= nil
end

local function makeRow(res, g, c)
  local S = res.src
  local side, qf, ws = res.side, res.folded, S.ws
  local id, f, f2, rk, lv
  if c <= S.nq then
    local e = S.o.quests[c]
    id, f, f2, lv = e.id, e.f, e.fe, e.lv
    rk = lv or 0
  else
    local j = c - S.nq
    id, f, f2, rk = S.w.id[j], S.w.nm[j], S.w.nm2[j], S.w.rk[j]
  end
  local s = rankOf(f, f2, qf, ws) or 4
  local o = S.o
  if g == "quests" then
    if not lv then local q = Q(id, side) lv = q and tonumber(q.level) or nil end
    local r = { id = id, score = s, sk = f, lv = lv, rk = rk or 0 }
    res.byQ[id] = r
    return r
  elseif g == "people" then
    local d = DB()
    local rec = d and isFn(d.npc) and d.npc(id) or nil
    -- a creature only the Compendium part names: the part's name (never "npc <id>": one no data names is not listed)
    -- (the select leaves a nameless one out; the list's own spelling is the last resort, never the id)
    local name = rec and rec.name or creatureName(id) or f or ""
    local shown = namesCall("npc", id) or name
    local rl = o.npc[id] or NONE
    local starts, ends, obj = keep(rl.starts, side), keep(rl.ends, side), keep(rl.objective, side)
    local qs = uniq(starts, ends, obj)
    -- weight: the select's own (any quest names them), so the rows keep the order the heap chose
    local r = { id = id, name = shown, data = name, title = rec and rec.title, score = s, sk = f, rk = rk, starts = starts,
      ends = ends, objective = obj, quests = qs, weight = o.wn[id] and 1 or 0 }
    res.byP[id] = r
    return r
  elseif g == "items" then
    local rec, full = itemRecords(id)
    local name = (rec and rec.name) or (full and full.name) or ("item " .. id)
    local shown = namesCall("item", id) or name
    local rl = o.item[id] or NONE
    local starts = keep(rl.starts, side)
    local sq = (rec and type(rec.startsQuest) == "number" and rec.startsQuest)
      or (full and type(full.starts_quest) == "number" and full.starts_quest) or nil
    if sq then
      local q = Q(sq, side)
      if q and mine(q, side) then starts = uniq(starts, { sq }) end
    end
    local rw = keep(o.reward[id], side)
    local needed = uniq(keep(rl.objective, side), keep(rl.needed, side))
    local qs = uniq(starts, needed, rw)
    local r = { id = id, name = shown, data = name, score = s, sk = f, rk = rk, starts = starts, needed = needed,
      reward = rw, quests = qs, weight = o.wi[id] and 1 or 0,
      quality = full and tonumber(full.quality) or nil }
    res.byI[id] = r
    return r
  elseif SV.WIKI_KIND_WIDE[g] then
    return { id = id, key = id, name = SV.pageName(g, id), score = s, sk = f, rk = rk, page = SV.WIKI_KIND_WIDE[g] }
  end
  local z = Z(id)
  return { key = id, name = zoneName(id, S.env), score = s, sk = f, rk = rk, kind = z and z.kind or "zone" }
end

-- Rows of group g made up to `upto` (the first SV.CAP when the search ends; all listed for "Show all"; chat).
-- A result whose index was dropped since (SV.reset) makes no more rows. -> the group's rows
function SV.rows(res, g, upto)
  if not isTable(res) or not isTable(res[g]) then return {} end
  local rows = res[g]
  local sel = res.sel and res.sel[g]
  local S = res.src
  if not (sel and S) then return rows end
  if S.w ~= world or S.o ~= ours[res.side] then return rows end
  local pre = (g == "quests") and (res.pre or 0) or 0
  upto = min(tonumber(upto) or #sel + pre, #sel + pre)
  for i = #rows + 1, upto do
    local c = sel[i - pre]
    if not c then break end
    local ok, r = pcall(makeRow, res, g, c)
    if not ok or not r then
      if isFn(NS.caught) then NS.caught("a search row", r) end
      break
    end
    rows[i] = r
  end
  return rows
end

function Job:step(budget)
  if self.done then return true end
  local t0 = clock()
  self.steps = self.steps + 1
  SV.stats.steps = SV.stats.steps + 1
  local res, side, qf, ws, o = self.res, self.side, self.res.folded, self.ws, self.o
  local given = tonumber(budget)
  budget = given or SV.SCAN
  -- another search took this job's buffer (or the one it narrows from) meanwhile: the scan starts again, whole
  -- (or the top-N heaps, mid-select): the job starts again from every name
  if self.out.owner ~= self or (self.src and (self.src.owner ~= self.srcOwner or not self.src.done))
      or ((self.stage == "select" or self.stage == "order") and heaps.owner ~= self) then
    self.stage = "scan"
    res.hidden, res.notInGame = self.hidden0 or 0, 0
    local typed = res.pre > 0 and res.quests[1] and res.quests[1].id or res.hiddenId
    self.ser = nextSer()
    if typed then HID[typed] = self.ser end
    scanFrom(self, false)
    SV.stats.restarts = (SV.stats.restarts or 0) + 1
  end
  -- a filter that needs something built first (the places' level index for a Level key): in slices, within the step
  if self.flt and not self.prepared then
    local SKs = NS.SearchKeys
    local okP, ready = true, true
    if isTable(SKs) and isFn(SKs.prepare) then
      okP, ready = pcall(SKs.prepare, self.flt, function() return clock() - t0 >= SV.STEP_MS end)
    end
    if okP and not ready then
      self.ms = self.ms + (clock() - t0)
      return false
    end
    self.prepared = true
  end
  if self.stage == "scan" then
    local out, src = self.out, self.src
    local idx, n = out.idx, out.n
    local sidx = src and src.idx or nil
    local nq, oq, nm, nm2 = self.nq, o.quests, world.nm, world.nm2
    local nw, w1 = #ws, ws[1]
    local stop = min(self.total, self.pos + budget - 1)
    local check, cap = self.pos + SV.CHECK, SV.STEP_MS
    for p = self.pos, stop do
      if p >= check then                     -- the time cap: the rest waits for the next frame
        if clock() - t0 >= cap then stop = p - 1 break end
        check = p + SV.CHECK
      end
      local c = sidx and sidx[p] or p
      local f, f2
      if c <= nq then
        local e = oq[c]
        f, f2 = e.f, e.fe
      else
        local j = c - nq
        f, f2 = nm[j], nm2[j]
      end
      local hit
      if nw == 1 then
        hit = (f and find(f, w1, 1, true)) or (f2 and find(f2, w1, 1, true))
      else
        hit = allWords(f, ws, nw) or allWords(f2, ws, nw)
      end
      if hit then n = n + 1; idx[n] = c end
    end
    out.n = n
    local looked = stop - self.pos + 1
    if looked > SV.stats.mostScores then SV.stats.mostScores = looked end
    self.pos = stop + 1
    if self.pos > self.total then
      out.done = true
      lastBuf = out
      SV.stats.scans = SV.stats.scans + 1
      if self.narrowed then SV.stats.narrowed = SV.stats.narrowed + 1 end
      self.stage = "select"
      self.pos = 1
      heaps.owner = self
      for g = 1, NGROUP do heaps[g].n = 0 heaps[g].last = nil end
      self.count = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    end
  elseif self.stage == "select" then
    local out = self.out
    local idx, n = out.idx, out.n
    local nq, oq, w = self.nq, o.quests, world
    local hid, ser, env, cap = HID, self.ser, self.env, SV.MAX
    local count = self.count
    local stop = min(n, self.pos + (given or SV.SELECT) - 1)
    local N = NS.Names
    local mf = isTable(N) and isFn(N.matchFolded) and N.matchFolded or false
    local flt, wide = self.flt, self.wide
    local SKt = flt and NS.SearchKeys and NS.SearchKeys.test or nil
    -- a filter reads records: the clock is looked at more often (SV.CHECK_FILTER), so no step runs long
    local every = flt and SV.CHECK_FILTER or SV.CHECK / 4
    local check, capMs = self.pos + every, SV.STEP_MS
    for p = self.pos, stop do
      if p >= check then
        if clock() - t0 >= capMs then stop = p - 1 break end
        check = p + every
      end
      local c = idx[p]
      local kind, id, f, f2, rk, qside
      if c <= nq then
        local e = oq[c]
        kind, id, f, f2, rk, qside = 1, e.id, e.f, e.fe, e.lv or 0, e.side
      else
        local j = c - nq
        kind, id, f, f2, rk = w.kd[j], w.id[j], w.nm[j], w.nm2[j], w.rk[j]
        if kind == 1 then local q = Q(id, side) qside = q and q.side or nil end
      end
      local take = not w.skip[kind]
      local g = kind
      if kind > 4 and not wide then take = false end       -- Candle's own Search: its four groups only
      if take and wide and kind == 4 then                  -- the Compendium's: places, dungeons and raids, battlegrounds
        if rk == 1 or rk == 2 then g = 9 elseif rk == 3 then g = 10 elseif rk == 4 then take = false end
      end
      if take and SKt then
        local okT, pass = pcall(SKt, flt, kind, id, rk, f)
        if not (okT and pass) then take = false end
      end
      -- a creature no data names (neither the Quests part nor the Compendium part) is not listed: no "npc <id>" row
      if take and kind == 2 and not npcNamed(id) then take = false end
      if take and kind == 1 then
        if hid[id] == ser then take = false
        -- the other faction's quests: left out of Candle's own search (V9); the Compendium's lists both sides, as the
        -- prototype does (its Side key picks one: side:alliance)
        elseif not (SV.OTHER_SIDE or wide or not (qside and qside ~= side)) then
          hid[id] = ser
          res.hidden = res.hidden + 1
          take = false
        elseif notInGame(id, env) then
          hid[id] = ser
          res.notInGame = res.notInGame + 1
          take = false
        end
      end
      if take then
        local s = rankOf(f, f2, qf, ws, mf) or 4
        local wt = 0
        if kind == 2 then wt = o.wn[id] and 1 or 0
        elseif kind == 3 then wt = o.wi[id] and 1 or 0 end
        count[g] = count[g] + 1
        heapPut(heaps[g], kind == 1 and SV.MAX_QUESTS or cap, c, s, wt, rk or 0, f or "")
      end
    end
    local looked = stop - self.pos + 1
    if looked > SV.stats.mostScores then SV.stats.mostScores = looked end
    self.pos = stop + 1
    if self.pos > n then self.stage = "order" end
  elseif self.stage == "order" then
    -- the kept entries in order: the quests (every match: SV.MAX_QUESTS) heap-sorted SV.ORDER entries a step, the
    -- other groups (at most SV.MAX) at once
    local h = heaps[1]
    local last = h.last or h.n
    local stopAt = max(1, last - (given or SV.ORDER))
    local k = 0
    while last > stopAt do
      swap(h, 1, last) siftDown(h, 1, last - 1) last = last - 1
      k = k + 1
      if k % 50 == 0 and clock() - t0 >= SV.STEP_MS then break end
    end
    h.last = last
    if last <= 1 then
      h.last = nil
      local count = self.count
      res.sel = {}
      for kind = 1, (self.wide and NGROUP or 4) do
        local g = GROUP[kind]
        local hk = heaps[kind]
        if kind == 1 then
          local out = {}
          for i = 1, hk.n do out[i] = hk.c[i] end
          hk.n = 0
          res.sel[g] = out
        else
          res.sel[g] = heapList(hk)
        end
        local pre = (g == "quests") and res.pre or 0
        res.found[g] = count[kind] + pre
        res.listed[g] = #res.sel[g] + pre
        SV.rows(res, g, SV.CAP)
      end
      self.done = true
    end
  end
  self.ms = self.ms + (clock() - t0)
  res.ms = self.ms
  if self.done then
    SV.stats.last, SV.stats.lastMs, SV.stats.lastSteps = res.text, res.ms, self.steps
    local cnt = 0
    for _ in pairs(SV.cache) do cnt = cnt + 1 end
    if cnt >= 16 then                        -- the oldest goes (never the whole cache)
      local oldK, oldAt
      for k, r in pairs(SV.cache) do if not oldAt or (r.at or 0) < oldAt then oldK, oldAt = k, r.at or 0 end end
      if oldK then SV.cache[oldK] = nil end
    end
    SV.stats.made = (SV.stats.made or 0) + 1
    res.at = SV.stats.made
    SV.cache[self.ck] = res
  end
  return self.done
end

-- the whole search now (chat, tests)
function SV.query(text, env, opts)
  local job = SV.start(text, env, opts)
  local guard = 0
  -- a step still stops at SV.STEP_MS: a filtered search over every name takes a few hundred of them
  while not job:step(1e9) and guard < 100000 do guard = guard + 1 end
  return job.res
end

function SV.total(res)
  local f = isTable(res) and res.found or {}
  local n = 0
  for _, g in ipairs(GROUP) do n = n + (tonumber(f[g]) or 0) end
  return n
end

-- an item's id by its name (the `drops:` key): the world list's items, exact folded name first, then one that starts
-- with it (the prototype's dropCanon); nil when none or the index is not built
function SV.itemByName(name)
  local w = world
  if not (w and w.ready) then return nil end
  local q = SV.fold(name)
  if q == "" then return nil end
  local starts
  local nm, kd, id = w.nm, w.kd, w.id
  for i = 1, w.n do
    if kd[i] == 3 then
      local f = nm[i]
      if f == q then return id[i] end
      if not starts and f and find(f, q, 1, true) == 1 then starts = id[i] end
    end
  end
  return starts
end

-- ---------------------------------------------------------------- one row's words (asked only for rows shown)
local function stateMark(q, env)
  local V = NS.View
  if isTable(V) and isFn(V.mark) then
    local ok, m = pcall(V.mark, q, env)
    if ok and isTable(m) then return m.mark, m.colour, m.state end
  end
  local R = NS.Rules
  local ok, st = pcall(R.state, q, env)
  st = ok and st or "unknown"
  local okC, c = pcall(R.colour, q, env, st)
  return "take", okC and c or "yellow", st
end

-- -> { id, name (tagged), level, zone, zoneKey, mark, colour, state, right, notInGame }
-- A quest the data marks "not in the game yet" (ticket P2-055) is still found: greyed, with that label first on its
-- right (notInGame = the label). One in the character's log or handed in is listed as usual (Model.notInGameNote).
-- `wide` (the Compendium's search, which lists both sides' quests): a quest of the other side only says so first on
-- its right, "Alliance" or "Horde", as the prototype's quest row does (search.js what()); in the same text, so it sits
-- where the row's own right-hand text sits (no width guessed). Candle's own search leaves those quests out.
SV.SIDE_WORD = { A = "Alliance", H = "Horde" }
function SV.questRow(id, env, wide)
  env = isTable(env) and env or {}
  local q = Q(id, env.side)
  if not q then return { id = id, name = "quest " .. tostring(id), right = "", mark = "take", colour = "grey" } end
  local mark, colour, st = stateMark(q, env)
  local lv
  if type(q.level) == "number" then lv = q.level < 0 and "any level" or ("level " .. q.level) else lv = "level ?" end
  local zone = q.home and zoneName(q.home, env) or "no zone"
  local right = lv .. SEP .. zone
  local other = nil
  if wide and q.side and q.side ~= sideOf(env) and SV.SIDE_WORD[q.side] then
    other = SV.SIDE_WORD[q.side]
    right = other .. SEP .. right
  end
  local M, notYet = NS.Model, nil
  if isTable(M) and isFn(M.notInGameNote) then
    local ok, note = pcall(M.notInGameNote, id, env)
    if ok and type(note) == "string" then notYet = note end
  end
  if notYet then colour, right = "grey", notYet .. SEP .. right end
  return { id = id, name = questName(id, env), level = q.level, zone = zone, zoneKey = q.home, mark = mark,
    colour = colour, state = st, right = right, notInGame = notYet, otherSide = other }
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- What a person does for quests: "gives 3, takes 2, part of 1" ("no quests recorded")
function SV.roleText(p)
  local parts = {}
  local g, t, o = #list(p.starts), #list(p.ends), #list(p.objective)
  if g > 0 then parts[#parts + 1] = "gives " .. g end
  if t > 0 then parts[#parts + 1] = "takes " .. t end
  if o > 0 then parts[#parts + 1] = "part of " .. o end
  if #parts == 0 then return "no quests recorded" end
  return table.concat(parts, ", ")
end

-- Where a person stands: the place with the most known spots (Where's order), its zone key, a spot and the hub
-- -> { zoneKey, zone, x, y, hub, map, text } (text "Tirisfal Glades · Brill" | "place not known")
function SV.placeOf(id, env)
  env = isTable(env) and env or {}
  local W, M, d = NS.Where, NS.Model, DB()
  local out = { text = "place not known" }
  if not (isTable(W) and isFn(W.targets)) then return out end
  local ok, ts = pcall(W.targets, { objectives = { { kind = "npc", id = id } } }, env.side)
  local s = ok and isTable(ts) and ts[1] and ts[1].sources and ts[1].sources[1] or nil
  local p = s and s.places and s.places[1] or nil
  if not p then
    if s and (s.unmapped or 0) > 0 then out.text = "in an area with no map" end
    return out
  end
  out.map, out.zoneKey = p.map, p.zoneKey
  out.zone = p.zoneKey and zoneName(p.zoneKey, env) or p.zone
  if (p.spots or 0) > 0 and isTable(M) and isFn(M.spotOn) and d and isFn(d.npc) then
    local x, y = M.spotOn(d.npc(id), p.map)
    out.x, out.y = x, y
    if x and isFn(d.hubName) then
      local okH, hub = pcall(d.hubName, p.map, x, y)
      if okH and type(hub) == "string" and hub ~= "" then out.hub = hub end
    end
  end
  out.text = tostring(out.zone or "?") .. (out.hub and (SEP .. out.hub) or "")
    .. ((p.spots or 0) == 0 and " (place on the map not known)" or "")
  return out
end

-- "Getting there: fly to ..., then walk ..." for a person (Travel.lua over SV.placeOf's spot), or nil when the
-- person has no spot on a map, Travel.lua is not loaded or the data addon has no flight routes.
function SV.thereText(id, env)
  local Tr = NS.Travel
  if not (isTable(Tr) and isFn(Tr.line)) then return nil end
  local ok, p = pcall(SV.placeOf, id, env)
  if not (ok and isTable(p) and p.map and p.x and p.y) then return nil end
  local okT, text = pcall(Tr.line, { map = p.map, x = p.x, y = p.y }, env)
  if okT and type(text) == "string" and text ~= "" then return text end
  return nil
end

-- What an item is to quests: "needed for 2 quests, reward of 1, starts Dark Council"
function SV.itemText(it, env)
  local parts = {}
  local n = #list(it.needed)
  if n > 0 then parts[#parts + 1] = "needed for " .. plural(n, "quest", "quests") end
  if #list(it.reward) > 0 then parts[#parts + 1] = "reward of " .. #it.reward end
  local st = list(it.starts)
  if #st == 1 then parts[#parts + 1] = "starts " .. questName(st[1], env)
  elseif #st > 1 then parts[#parts + 1] = "starts " .. plural(#st, "quest", "quests") end
  if #parts == 0 then return "not used by any quest recorded" end
  return table.concat(parts, ", ")
end

-- Where an item is got, in the words the quest box uses: "Drops from Scarlet Warrior (level 30-32), ~10% · Tirisfal
-- Glades". -> lines, more (sources not listed)
function SV.itemSources(id, env, cap)
  env = isTable(env) and env or {}
  cap = cap or SV.SOURCES
  local W, M = NS.Where, NS.Model
  if not (isTable(W) and isFn(W.targets)) then return {}, 0 end
  local ok, ts = pcall(W.targets, { objectives = { { kind = "item", id = id } } }, env.side)
  local srcs = ok and isTable(ts) and ts[1] and ts[1].sources or {}
  local HOW = isTable(M) and M.HOW_TEXT or {}
  local out = {}
  for i, s in ipairs(srcs) do
    if i > cap then break end
    local chance = (s.how == "drop" and isTable(M) and isFn(M.chanceText)) and M.chanceText(s.chance) or nil
    local lvl = (isTable(M) and isFn(M.levelText)) and M.levelText(s) or ""
    local p = s.places and s.places[1]
    local where = p and (p.zoneKey and zoneName(p.zoneKey, env) or p.zone) or "place not known"
    if p and #s.places > 1 then where = where .. " (+" .. (#s.places - 1) .. " more)" end
    out[#out + 1] = (HOW[s.how] or s.how or "From") .. " " .. tostring(s.name) .. lvl
      .. (chance and (", ~" .. chance) or "") .. SEP .. where
  end
  return out, max(0, #srcs - cap)
end

local KIND_WORD = { zone = "zone", dungeon = "dungeon", raid = "raid", battleground = "battleground", category = "category" }
-- -> { key, name, word ("dungeon", "unconfirmed raid" ...), lo, hi, done, total, right }
function SV.zoneRow(z, env)
  env = isTable(env) and env or {}
  local rec = Z(z.key)
  local M = NS.Model
  local word = KIND_WORD[z.kind] or tostring(z.kind or "zone")
  if isTable(M) and isFn(M.unconfirmed) and M.unconfirmed(rec) then word = "unconfirmed " .. word end
  local parts = {}
  local lo, hi
  if isTable(M) and isFn(M.levelRange) then
    local ok, a, b = pcall(M.levelRange, z.key, env.side)
    if ok then lo, hi = a, b end
  end
  if lo and hi then parts[#parts + 1] = (lo == hi) and ("level " .. lo) or ("levels " .. lo .. " to " .. hi) end
  local C, done, total = NS.Counts, nil, nil
  if isTable(C) and isFn(C.zone) then
    local ok, c = pcall(C.zone, z.key)
    if ok and isTable(c) and type(c.total) == "number" then done, total = c.done, c.total end
  end
  if total then parts[#parts + 1] = tostring(done or 0) .. " / " .. total .. " done"
  elseif rec then parts[#parts + 1] = plural(#list(rec.quests), "quest", "quests") end
  return { key = z.key, name = z.name, word = word, lo = lo, hi = hi, done = done, total = total,
    right = table.concat(parts, SEP) }
end

-- ---------------------------------------------------------------- chat (/candle find <text>)
local function plainText(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
SV.plainText = plainText

function SV.chatLines(res, env, cap)
  env = isTable(env) and env or {}
  cap = cap or SV.CAP
  local out = {}
  if res.short then
    out[1] = "Type " .. SV.MIN .. " letters or more to search (\"" .. tostring(res.text) .. "\" is too short)."
    return out
  end
  if res.building then out[1] = "The search index is still being built; try again in a moment." return out end
  local f = res.found
  if SV.total(res) == 0 then
    out[1] = "Nothing found for \"" .. tostring(res.text) .. "\". Try fewer letters, or part of a name."
    if (res.hidden or 0) > 0 then out[2] = plural(res.hidden, "quest", "quests") .. " of the other faction left out." end
    return out
  end
  out[1] = "Search \"" .. tostring(res.text) .. "\": " .. plural(f.quests, "quest", "quests") .. ", "
    .. plural(f.people, "creature or person", "creatures and people") .. ", " .. plural(f.items, "item", "items") .. ", "
    .. plural(f.zones, "zone", "zones") .. (res.hidden > 0 and (" (" .. plural(res.hidden, "quest", "quests")
      .. " of the other faction left out)") or "")
  local function group(title, key, line)
    local n = f[key] or 0
    if n == 0 then return end
    local rows = SV.rows(res, key, cap)
    out[#out + 1] = title .. " (" .. n .. "):"
    for i, r in ipairs(rows) do
      if i > cap then break end
      out[#out + 1] = "  " .. plainText(line(r))
    end
    if n > min(cap, #rows) then out[#out + 1] = "  ... and " .. (n - min(cap, #rows)) .. " more" end
  end
  group("Quests", "quests", function(r) local q = SV.questRow(r.id, env) return q.name .. " (" .. q.right .. ")" end)   -- q.right says "not in the game yet" first for a marked quest
  group("Creatures and people", "people", function(r)
    return r.name .. ": " .. SV.roleText(r) .. SEP .. SV.placeOf(r.id, env).text end)
  group("Items", "items", function(r) return r.name .. ": " .. SV.itemText(r, env) end)
  group("Zones", "zones", function(r) local z = SV.zoneRow(r, env) return z.name .. " (" .. z.word
    .. (z.right ~= "" and (", " .. z.right) or "") .. ")" end)
  return out
end

-- ---------------------------------------------------------------- the lines of the view (a model; the drawing paints it)
-- ui = { open = { quests = true ... } (groups unfolded), rows = { ["n:12"] = true ... } (rows unfolded) }
-- -> lines { { kind = "head" | "quest" | "person" | "item" | "zone" | "sub" | "source" | "more" | "note",
--              text, right, indent, quest, key, group, item, zone, at, mark, colour, quality, tip } }
local HEADS = { { key = "quests", title = "Quests" }, { key = "people", title = "Creatures and people" },
  { key = "items", title = "Items" }, { key = "zones", title = "Zones" } }
SV.HEADS = HEADS
-- the Compendium's search (M1-050): the prototype's groups, in its order (search.js KORDER and PLURAL; recipes stay
-- with the items, objects are not searched)
local HEADS_WIDE = { { key = "people", title = "NPCs and monsters" }, { key = "items", title = "Items and gear" },
  { key = "quests", title = "Quests" }, { key = "zones", title = "Places" }, { key = "dungeons", title = "Dungeons and raids" },
  { key = "bgs", title = "Battlegrounds" }, { key = "factions", title = "Factions" }, { key = "classes", title = "Classes" },
  { key = "races", title = "Races" }, { key = "profs", title = "Professions" } }
SV.HEADS_WIDE = HEADS_WIDE

-- the name of a faction, class, race or profession result (the section pages' own data)
function SV.pageName(g, id)
  local n
  if g == "factions" then
    local FD = NS.WikiFactionData
    if isTable(FD) and isFn(FD.name) then local ok, v = pcall(FD.name, id) if ok then n = v end end
    if not n then local K = kdb() if K and isFn(K.faction) then local ok, v = pcall(K.faction, id) if ok then n = v end end end
  elseif g == "classes" or g == "races" then
    local CD = NS.WikiClassData
    local fn = isTable(CD) and CD[g == "classes" and "class" or "race"] or nil
    if isFn(fn) then local ok, r = pcall(fn, id) if ok and isTable(r) then n = r.name end end
  elseif g == "profs" then
    local PD = NS.WikiProfData
    if isTable(PD) and isFn(PD.name) then local ok, v = pcall(PD.name, id) if ok then n = v end end
  end
  return type(n) == "string" and n ~= "" and n or (tostring(g) .. " " .. tostring(id))
end
local PAGE_WORD = { factions = "faction", classes = "class", races = "race", profs = "profession" }
local function fillPage(l)
  local r = rawget(l, "_r")
  local g = rawget(l, "group")
  local word = PAGE_WORD[g] or ""
  if g == "factions" then
    local K = kdb()
    local C = K and isFn(K.part) and select(2, pcall(K.part, "Compendium")) or nil
    local okF, f = false, nil
    if isTable(C) and isFn(C.faction) then okF, f = pcall(C.faction, r.id) end
    local SKs = NS.SearchKeys
    local side = okF and isTable(f) and isTable(SKs) and isFn(SKs.sideWord) and SKs.sideWord(f.side) or nil
    if side and side ~= "Both" then word = word .. SEP .. side end
  end
  rawset(l, "text", r.name); rawset(l, "detail", word); rawset(l, "right", "")
end

-- A line's words are worked out only when something reads them (the paint, for the lines drawn; a test): the
-- lines of a group of 1,118 quests "Show all" are small tables, and only the 20 or so drawn ask SV.questRow,
-- SV.placeOf and the rest (review V10). A line keeps its raw fields (kind, quest, npc, item, key, group, indent,
-- owner, count, unfolded); the rest are filled once, on the first read of a field it lacks (SV.unfill(l) forgets).
local FILL = {}
local LAZY = { __index = function(l, k)
  if rawget(l, "_filled") then return nil end
  rawset(l, "_filled", true)
  local fn = FILL[rawget(l, "kind")]
  if fn then
    local ok, err = pcall(fn, l)
    if not ok and isFn(NS.caught) then NS.caught("a search line", err) end
  end
  return rawget(l, k)
end }
local FILLED = { "text", "right", "detail", "mark", "colour", "zone", "at", "quality", "notInGame" }
local function lazy(l, env, r)
  rawset(l, "_env", env)
  rawset(l, "_r", r)
  return setmetatable(l, LAZY)
end
SV.lazy = lazy
function SV.unfill(l)
  if not isTable(l) or getmetatable(l) ~= LAZY then return end
  local zoneLine = rawget(l, "kind") == "zone"
  for _, k in ipairs(FILLED) do if not (zoneLine and k == "zone") then rawset(l, k, nil) end end
  rawset(l, "_filled", nil)
end
SV.LAZY = LAZY

FILL.quest = function(l)
  local q = SV.questRow(rawget(l, "quest"), rawget(l, "_env"), rawget(l, "wide"))
  rawset(l, "text", q.name); rawset(l, "right", q.right); rawset(l, "mark", q.mark); rawset(l, "colour", q.colour)
  rawset(l, "notInGame", q.notInGame)
end
FILL.sub = function(l)
  local q = SV.questRow(rawget(l, "quest"), rawget(l, "_env"))
  rawset(l, "text", q.name); rawset(l, "right", rawget(l, "role") .. SEP .. q.right)
  rawset(l, "mark", q.mark); rawset(l, "colour", q.colour)
  rawset(l, "notInGame", q.notInGame)
end
FILL.person = function(l)
  local r, env = rawget(l, "_r"), rawget(l, "_env") or {}
  local pl = SV.placeOf(r.id, env)
  local zk = pl.zoneKey
  if not zk then                     -- no place of their own: the home zone of their first quest
    local q1 = r.quests[1] and Q(r.quests[1], env.side)
    zk = q1 and q1.home or nil
  end
  rawset(l, "text", r.name .. (r.title and (" <" .. r.title .. ">") or ""))
  rawset(l, "detail", SV.roleText(r)); rawset(l, "right", pl.text); rawset(l, "zone", zk)
  if pl.x and pl.zoneKey then rawset(l, "at", { x = pl.x, y = pl.y, map = pl.map }) end
end
FILL.item = function(l)
  local r, env = rawget(l, "_r"), rawget(l, "_env") or {}
  local q = r.quality
  if q == nil then
    local rec, full = itemRecords(r.id)
    q = (isTable(full) and tonumber(full.quality)) or (isTable(rec) and tonumber(rec.quality)) or nil
  end
  rawset(l, "text", r.name); rawset(l, "detail", SV.itemText(r, env))
  rawset(l, "quality", q)
end
FILL.zone = function(l)
  local z = SV.zoneRow(rawget(l, "_r"), rawget(l, "_env") or {})
  rawset(l, "text", z.name); rawset(l, "detail", z.word); rawset(l, "right", z.right)
end
FILL.page = fillPage

local function subQuests(out, roles, env, owner)
  local seen, n = {}, 0
  for _, rl in ipairs(roles) do
    for _, qid in ipairs(list(rl[2])) do
      if not seen[qid] then
        seen[qid] = true
        n = n + 1
        if n <= SV.SUB then
          out[#out + 1] = lazy({ kind = "sub", quest = qid, role = rl[1], indent = 1, owner = owner }, env)
        end
      end
    end
  end
  if n > SV.SUB then
    out[#out + 1] = { kind = "note", text = (n - SV.SUB) .. " more quests not listed", indent = 1 }
  end
  if n == 0 then out[#out + 1] = { kind = "note", text = "No quests recorded", indent = 1 } end
end

local function leftOut(n) return plural(n, "quest", "quests") .. " of the other faction left out." end
-- quests left out as not in the game yet (Settings, "Show quests that are not in the game yet", brings them back)
local function notYet(n)
  return plural(n, "quest", "quests") .. " not in the game yet left out (Settings: show quests that are not in the game yet)."
end
SV.notYetText = notYet

function SV.lines(res, env, ui)
  env = isTable(env) and env or {}
  ui = isTable(ui) and ui or {}
  local open, rows = ui.open or {}, ui.rows or {}
  local out = {}
  if not res or res.empty then return out end
  if res.short then
    out[1] = { kind = "note", text = "Type " .. SV.MIN .. " letters or more to search quests, creatures, people, items and zones." }
    return out
  end
  if res.failed then
    out[1] = { kind = "note", text = "The search index could not be built: " .. tostring(res.err or "an error") }
    out[2] = { kind = "note", text = "Change the text to try again.", dim = true }
    return out
  end
  if res.building then
    local p = floor(((ui.progress or 0) * 100) + 0.5)
    out[1] = { kind = "note", text = "Building the index ... " .. p .. "%", building = true }
    out[2] = { kind = "note", text = "The search runs by itself when it is ready.", dim = true }
    return out
  end
  -- the filter chips (the Compendium's search, M1-050): one line of what each key asks, as the prototype's chips read
  if isTable(res.toks) and #res.toks > 0 then
    local SKs = NS.SearchKeys
    local parts = {}
    for _, t in ipairs(res.toks) do
      local okC, label, words = pcall(SKs.chipText, t)
      if okC then parts[#parts + 1] = { label = label, words = words } end
    end
    out[#out + 1] = { kind = "chips", chips = parts, text = "", indent = 0 }
  end
  if SV.total(res) == 0 and res.filter then
    out[#out + 1] = { kind = "note", text = "Nothing matches all of that." }
    out[#out + 1] = { kind = "note", text = "Take a key away, or give one key a second value (kind:item,recipe) to widen it.", dim = true }
    if res.hidden > 0 then out[#out + 1] = { kind = "note", text = leftOut(res.hidden), dim = true } end
    return out
  end
  if SV.total(res) == 0 then
    out[#out + 1] = { kind = "note", text = "Nothing found for \"" .. tostring(res.text) .. "\"." }
    out[2] = { kind = "note", text = "Try fewer letters, or part of a name: \"" .. tostring(res.text):sub(1, max(SV.MIN, #tostring(res.text) - 3))
      .. "\" finds more.", dim = true }
    out[3] = { kind = "note", text = "Search looks at the names of every quest, creature, person, item and zone.", dim = true }
    out[4] = { kind = "note", text = "A quest's number finds that quest.", dim = true }
    if res.hidden > 0 then out[#out + 1] = { kind = "note", text = leftOut(res.hidden), dim = true } end
    if (res.notInGame or 0) > 0 then out[#out + 1] = { kind = "note", text = notYet(res.notInGame), dim = true } end
    return out
  end
  for _, h in ipairs(res.wide and HEADS_WIDE or HEADS) do
    local n = res.found[h.key] or 0
    local listed = res.listed and res.listed[h.key] or #res[h.key]
    if n > 0 then
      out[#out + 1] = { kind = "head", text = h.title, right = tostring(n), group = h.key }
      local rowsOf = SV.rows(res, h.key, open[h.key] and listed or SV.CAP)
      local shown = open[h.key] and #rowsOf or min(SV.CAP, #rowsOf)
      for i = 1, shown do
        local r = rowsOf[i]
        if h.key == "quests" then
          out[#out + 1] = lazy({ kind = "quest", quest = r.id, wide = res.wide and true or nil }, env, r)
        elseif h.key == "people" then
          local key = "n:" .. r.id
          out[#out + 1] = lazy({ kind = "person", npc = r.id, key = key, unfolded = rows[key] == true,
            count = #r.quests }, env, r)
          if rows[key] then
            -- "Getting there" (P2-035): how to reach this person, in words (Travel.lua); nothing is drawn
            local there = SV.thereText(r.id, env)
            if there then out[#out + 1] = { kind = "source", text = there, indent = 1, there = true } end
            subQuests(out, { { "gives", r.starts }, { "takes", r.ends }, { "objective", r.objective } }, env, key)
          end
        elseif h.key == "items" then
          local key = "i:" .. r.id
          out[#out + 1] = lazy({ kind = "item", item = r.id, key = key, unfolded = rows[key] == true,
            count = #r.quests }, env, r)
          if rows[key] then
            subQuests(out, { { "starts", r.starts }, { "needed", r.needed }, { "reward", r.reward } }, env, key)
            local src, more = SV.itemSources(r.id, env)
            if #src == 0 then out[#out + 1] = { kind = "source", text = "Where to get it: not recorded", indent = 1 } end
            for _, s in ipairs(src) do out[#out + 1] = { kind = "source", text = s, indent = 1 } end
            if more > 0 then out[#out + 1] = { kind = "source", text = "+ " .. more .. " more sources", indent = 1 } end
          end
        elseif PAGE_WORD[h.key] then
          out[#out + 1] = lazy({ kind = "page", page = r.page, id = r.id, group = h.key }, env, r)
        else
          out[#out + 1] = lazy({ kind = "zone", zone = r.key }, env, r)
        end
      end
      if listed > SV.CAP then
        out[#out + 1] = { kind = "more", group = h.key, text = open[h.key] and "Show fewer" or ("Show all " .. listed),
          open = open[h.key] == true }
      end
      if n > listed then
        out[#out + 1] = { kind = "note", text = "The first " .. listed .. " of " .. n .. " are listed: type more letters.", dim = true }
      end
    end
  end
  if res.hidden > 0 then
    out[#out + 1] = { kind = "note", text = leftOut(res.hidden), dim = true }
  end
  if (res.notInGame or 0) > 0 then
    out[#out + 1] = { kind = "note", text = notYet(res.notInGame), dim = true }
  end
  return out
end

-- ================================================================================================================
-- DRAWING (frames of ours, children of the window's body; every game call behind type() / pcall)
-- ================================================================================================================

local function K() return NS.Skin end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end

SV.H = { head = 26, quest = 22, person = 22, item = 22, zone = 22, sub = 20, source = 18, more = 22, note = 20,
  page = 22, chips = 24 }
SV.TOP = 30                -- the status line above the list
SV.INDENT = 22

SV.view = { lines = {}, status = "", offset = 0, ui = { open = {}, rows = {} } }
local V = SV.view
local F = nil              -- the drawn frames: { frame, status, list, rows = {pool}, thumb, track }

local function win() return isTable(NS.Window) and NS.Window or nil end

-- the text the top bar holds (state.find), "" when there is none
function SV.findText()
  if V.forced ~= nil then return V.forced end
  local W = win()
  local st = W and W.state
  local t = isTable(st) and st.find or nil
  return type(t) == "string" and t or ""
end

local function env()
  if V.env then return V.env end
  local B = NS.Box
  if isTable(B) and isFn(B.env) then return B.env() end
  return {}
end

local function hex(c) return string.format("ff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)) end
local function ink(text, c) return "|c" .. hex(c) .. tostring(text) .. "|r" end

-- the actions of a line (each through the shell's contract, else the older calls Window.lua has)
local function openQuest(id)
  local W = win()
  if not W then return false end
  if isFn(W.openQuest) then W.openQuest(id) return true end
  if isFn(W.open) then W.open(id) return true end
  return false
end
local function openZone(key, at)
  local W = win()
  if not (W and key) then return false end
  if isFn(W.openZone) then W.openZone(key, at) return true end
  if isFn(W.setZone) then W.setZone(key) return true end
  return false
end
SV.openQuest, SV.openZone = openQuest, openZone

local function repaint() if F then SV.paintLines() end end

-- what a press on a line does. A person: a click (either button) folds their quests open or shut in place and the
-- search stays (review V6: the old left click went to the zone, which ends the search); the small "map" on the row
-- (part = "map") opens their zone on the map, centred on them.
-- A result's Compendium page (M1-038): the ONE call NS.Wiki.open(kind, id), when the window has it (Wiki.lua, the
-- shell's; SV.WIKI_KIND names the kinds) AND that kind of page is built (Wiki.registered(kind), when Wiki.lua has
-- that call: an unbuilt kind would open "This page is not built yet." in place of what the click did before).
-- -> true when it was called without an error; false: today's behaviour.
local function wikiHas(group)
  local Wk = NS.Wiki
  if not (isTable(Wk) and isFn(Wk.open)) then return false end
  if isFn(Wk.registered) then
    local ok, def = pcall(Wk.registered, SV.WIKI_KIND[group])
    if not (ok and def) then return false end
  end
  return true
end
local function wikiOpen(group, id)
  local Wk = NS.Wiki
  if id == nil or not wikiHas(group) then return false end
  local ok, err = pcall(Wk.open, SV.WIKI_KIND[group], id)
  if ok then V.lastAction = "page " .. tostring(SV.WIKI_KIND[group]) .. " " .. tostring(id) return true end
  if isFn(NS.caught) then NS.caught("opening a page from the search", err) end
  return false
end
SV.wikiOpen = wikiOpen
SV.hasWiki = wikiHas

-- A zone result's own page (follow-up of the section pages, 2026-12-13): a dungeon or raid its dungeon page
-- (NS.WikiDungeon knows the key), a battleground its battleground page (NS.WikiPvpData.find knows the key: Darkspear
-- Islands is a zone of kind "zone"), else its place page (SV.WIKI_KIND.zones). Each only when that kind is
-- registered. -> kind, id | nil (no page: today's behaviour, the zone on the map)
local function registered(kind)
  local Wk = NS.Wiki
  if not (isTable(Wk) and isFn(Wk.open)) then return false end
  if not isFn(Wk.registered) then return kind == SV.WIKI_KIND.zones end
  local ok, def = pcall(Wk.registered, kind)
  return ok and def ~= nil and def ~= false
end
function SV.zonePage(key)
  if key == nil then return nil end
  local rec = Z(key)
  local k = isTable(rec) and rec.kind or nil
  local DG = NS.WikiDungeon
  if (k == "dungeon" or k == "raid") and registered("dungeon") and isTable(DG) and isFn(DG.keyOf) then
    local ok, dk = pcall(DG.keyOf, key)
    if ok and dk ~= nil then return "dungeon", dk end
  end
  local PV = NS.WikiPvpData
  if registered("battleground") and isTable(PV) and isFn(PV.find) then
    local ok, b = pcall(PV.find, key)
    if ok and isTable(b) then return "battleground", key end
  end
  if registered(SV.WIKI_KIND.zones) then return SV.WIKI_KIND.zones, SV.placeId(key) end
  return nil
end
-- The search's host (fix round of the wiring review, 2026-12-13): the Compendium's search box hands its text to this
-- view (Compendium.search -> SV.fromCompendium(text) -> Window.openOn). While the bar still holds that text the search
-- is the Compendium's: a zone result opens its Compendium page. Any other text (typed in Candle's own bar) is Candle's
-- own search: a zone result opens Candle's Zone view, as it always did. -> "compendium" | "candle"
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
function SV.fromCompendium(text) SV.compendiumText = trim(text) ~= "" and trim(text) or nil end
-- Refining in the same bar (M1-050 fix round, the prototype's way): an edit of the Compendium's text that still holds a
-- filter key (SearchKeys.hasKey: `key:` or a quoted phrase) stays the Compendium's search, its filters kept; plain words
-- with no key are Candle's own search again, exactly as before M1-050.
function SV.host()
  local c = SV.compendiumText
  if c then
    local now = trim(SV.findText())
    if now == c then return "compendium" end
    local SKs = NS.SearchKeys
    if now ~= "" and isTable(SKs) and isFn(SKs.hasKey) and SKs.hasKey(now) then
      SV.compendiumText = now
      return "compendium"
    end
  end
  SV.compendiumText = nil
  return "candle"
end
-- the zone page a click on this zone line opens, in this host: nil in Candle's own search (the Zone view)
function SV.zoneTarget(key)
  if SV.host() ~= "compendium" then return nil end
  return SV.zonePage(key)
end
local function zoneOpen(key)
  local kind, id = SV.zoneTarget(key)
  if not kind or id == nil then return false end
  local ok, err = pcall(NS.Wiki.open, kind, id)
  if ok then V.lastAction = "page " .. tostring(kind) .. " " .. tostring(id) return true end
  if isFn(NS.caught) then NS.caught("opening a page from the search", err) end
  return false
end
SV.zoneOpen = zoneOpen

function SV.activate(l, button, part)
  if not isTable(l) then return end
  V.lastAction = nil
  if l.kind == "more" then
    V.ui.open[l.group] = not V.ui.open[l.group]
    V.lastAction = "group " .. l.group
  elseif l.kind == "quest" or l.kind == "sub" then
    -- A quest has a view of Candle's own: the quest box beside the Search view, which stays (wave C; the end-to-end
    -- wavec_mock). It never opens the Compendium's quest page from here (regression 2026-12-13: once WikiQuest.lua
    -- registered "quest", the click left the Search view). Only kinds with no view of Candle's own open a page.
    V.lastAction = "quest " .. tostring(l.quest)
    openQuest(l.quest)
  elseif l.kind == "person" then
    if part == "map" then
      if not l.zone then return end
      V.lastAction = "zone " .. tostring(l.zone)
      openZone(l.zone, l.at)
      return
    end
    -- a left click opens the page (with the Compendium); a right click, or no Compendium: their quests fold in place
    if button ~= "RightButton" and wikiOpen("people", l.npc) then return end
    V.ui.rows[l.key] = not V.ui.rows[l.key]
    V.lastAction = "fold " .. l.key
  elseif l.kind == "item" then
    if button ~= "RightButton" and wikiOpen("items", l.item) then return end
    V.ui.rows[l.key] = not V.ui.rows[l.key]
    V.lastAction = "fold " .. l.key
  elseif l.kind == "zone" then
    if zoneOpen(l.zone) then return end
    V.lastAction = "zone " .. tostring(l.zone)
    openZone(l.zone)
  elseif l.kind == "page" then
    -- a faction, class, race or profession (the Compendium's search only, M1-050): its page; nothing to unfold
    if l.page and registered(l.page) then
      local ok, err = pcall(NS.Wiki.open, l.page, l.id)
      if ok then V.lastAction = "page " .. tostring(l.page) .. " " .. tostring(l.id) return end
      if isFn(NS.caught) then NS.caught("opening a page from the search", err) end
    end
    return
  else
    return
  end
  SV.relines()
end

-- the game's own item tooltip (QuestSheet's when it is there, else the same probe: SetOwner + SetItemByID)
local function itemTip(owner, id, rows)
  local QS = NS.QuestSheet
  if isTable(QS) and isFn(QS.itemTip) then
    local ok, drew = pcall(QS.itemTip, owner, id, rows)
    if ok and drew then V.tip = "game item " .. id return true end
  end
  local T = rawget(_G, "GameTooltip")
  if isTable(T) and isFn(T.SetOwner) and isFn(T.SetItemByID) and pcall(T.SetOwner, T, owner, "ANCHOR_RIGHT")
      and pcall(T.SetItemByID, T, id) then
    call(T, "Show")
    V.tip = "game item " .. id
    return true
  end
  return false
end

local function hover(b, l)
  local Sk = K()
  if not isTable(l) then return end
  if l.kind == "item" then
    if itemTip(b, l.item, { { text = l.text }, { text = SV.plainText(l.detail) } }) then return end
    if Sk then Sk.tipShow(b, { l.text, SV.plainText(l.detail), SV.hasWiki("items") and "Click: its page; right click: what it is for"
      or "Click: what it is for and where it is got" }) end
    V.tip = "ours item " .. tostring(l.item)
  elseif l.kind == "person" then
    local tl = { l.text, l.detail, l.right, SV.hasWiki("people") and "Click: their page; right click: their quests below"
      or (l.unfolded and "Click: fold their quests shut" or "Click: their quests below") }
    if l.zone then tl[#tl + 1] = "map: their zone on the map, centred on them" end
    if Sk then Sk.tipShow(b, tl) end
    V.tip = "person " .. tostring(l.npc)
  elseif l.kind == "quest" or l.kind == "sub" then
    local B = NS.Box
    local from = isTable(B) and isFn(B.fromText) and select(2, pcall(B.fromText, l.quest, env())) or nil
    -- no hole in the list when there is no "from" line (review V13: ipairs stopped at it and lost the last line)
    local tl = { SV.plainText(l.text) }
    if type(from) == "string" and from ~= "" then tl[#tl + 1] = from end
    if type(l.notInGame) == "string" then tl[#tl + 1] = SV.NOT_IN_GAME_TIP end
    tl[#tl + 1] = "Click: open the quest"
    if Sk then Sk.tipShow(b, tl) end
    V.tip = "quest " .. tostring(l.quest)
  elseif l.kind == "zone" then
    if Sk then Sk.tipShow(b, { l.text, l.detail .. (l.right ~= "" and (SEP .. l.right) or ""), SV.zoneTarget(l.zone) and "Click: its page" or "Click: open it on the map" }) end
    V.tip = "zone " .. tostring(l.zone)
  elseif l.kind == "page" then
    if Sk then Sk.tipShow(b, { l.text, l.detail, "Click: its page" }) end
    V.tip = "page " .. tostring(l.page) .. " " .. tostring(l.id)
  end
end
local function unhover()
  local Sk = K()
  if Sk then pcall(Sk.tipHide) end
  local T = rawget(_G, "GameTooltip")
  if V.tip and V.tip:find("^game item") and isTable(T) then call(T, "Hide") end
  V.tip = nil
end

local function newRow(list)
  local Sk = K()
  local b = CreateFrame("Button", nil, list)
  local r = { b = b }
  call(b, "EnableMouse", true)
  call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
  r.hl = b:CreateTexture(nil, "HIGHLIGHT")
  call(r.hl, "SetAllPoints", b)
  Sk.fill(r.hl, Sk.C.cardHover, 0.9)
  r.rule = Sk.rect(b, Sk.C.line, "ARTWORK")
  call(r.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 8, 0)
  call(r.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 0)
  call(r.rule, "SetHeight", 1)
  r.mark = Sk.mark(b)
  r.right = Sk.text(b, "line", Sk.C.dim)
  call(r.right, "SetJustifyH", "RIGHT")
  r.left = Sk.text(b, "line", Sk.C.text)
  -- a person's "map": their zone on the map (the kit's link: its click is caught)
  r.map, r.mapFs = Sk.link(b, "small", Sk.C.gold, function() SV.activate(r.line, "LeftButton", "map") end)
  call(r.mapFs, "SetText", "map")
  call(r.map, "Hide")
  if isFn(r.map.SetScript) then
    r.map:SetScript("OnEnter", function()
      pcall(Sk.tipShow, r.map, { "Show on the map", "Their zone, centred on them (the search ends)" })
    end)
    r.map:SetScript("OnLeave", function() pcall(Sk.tipHide) end)
  end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      local ok, err = pcall(SV.activate, r.line, button)       -- never lost (NS.caught)
      if not ok and isFn(NS.caught) then NS.caught("a search line's click", err) end
    end)
    b:SetScript("OnEnter", function() pcall(hover, b, r.line) end)
    b:SetScript("OnLeave", function() pcall(unhover) end)
  end
  return r
end

local function paintRow(r, l, y, w)
  local Sk = K()
  local b = r.b
  r.line = l
  local h = SV.H[l.kind] or 20
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", F.list, "TOPLEFT", 0, -y)
  call(b, "SetSize", w, h)
  local x = 10 + (l.indent or 0) * SV.INDENT
  local click = l.kind ~= "head" and l.kind ~= "note" and l.kind ~= "source" and l.kind ~= "chips"
  call(b, "EnableMouse", click)
  if click then call(r.hl, "Show") else call(r.hl, "Hide") end
  if l.kind == "head" then call(r.rule, "Show") else call(r.rule, "Hide") end
  -- the mark (quests) or a fold sign (people, items)
  call(r.mark.frame, "Hide")
  if l.mark then
    r.mark:Set(l.mark, l.colour or "yellow", l.kind == "sub" and 14 or 16)
    call(r.mark.frame, "ClearAllPoints")
    call(r.mark.frame, "SetPoint", "LEFT", b, "LEFT", x, 0)
    call(r.mark.frame, "Show")
    x = x + (l.kind == "sub" and 18 or 20)
  end
  -- right first; the left text ends at the right text's left edge (never an estimated width)
  local role = (l.kind == "head") and "head" or ((l.kind == "sub" or l.kind == "source" or l.kind == "note") and "small" or "line")
  Sk.font(r.right, role)
  Sk.font(r.left, l.kind == "head" and "head" or (role == "small" and "small" or "line"))
  call(r.right, "ClearAllPoints")
  call(r.mapFs, "ClearAllPoints")
  if l.kind == "person" and l.zone then
    call(r.mapFs, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    call(r.map, "Show")
    call(r.right, "SetPoint", "RIGHT", r.mapFs, "LEFT", -10, 0)     -- anchored to the link, never by a width
  else
    call(r.map, "Hide")
    call(r.right, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
  end
  call(r.right, "SetText", l.right or "")
  call(r.left, "ClearAllPoints")
  call(r.left, "SetPoint", "LEFT", b, "LEFT", x, 0)
  if (l.right or "") ~= "" then call(r.left, "SetPoint", "RIGHT", r.right, "LEFT", -10, 0)
  else call(r.left, "SetPoint", "RIGHT", b, "RIGHT", -10, 0) end
  local C = Sk.C
  local text = tostring(l.text or "")
  if l.kind == "head" then
    Sk.ink(r.left, C.gold); Sk.ink(r.right, C.gold)
  elseif l.kind == "quest" or l.kind == "sub" then
    Sk.ink(r.left, Sk.colour(l.colour or "yellow")); Sk.ink(r.right, C.dim)
  elseif l.kind == "person" or l.kind == "item" then
    local c = C.text
    if l.kind == "item" and l.quality then local qr, qg, qb = Sk.qualityColour(l.quality) c = { qr, qg, qb } end
    Sk.ink(r.left, c); Sk.ink(r.right, C.dim)
    text = (l.unfolded and "- " or "+ ") .. ink(text, c) .. (l.detail and ("   " .. ink(l.detail, C.dim)) or "")
  elseif l.kind == "zone" or l.kind == "page" then
    Sk.ink(r.left, C.text); Sk.ink(r.right, C.dim)
    text = ink(text, C.text) .. "   " .. ink(l.detail or "", C.dim)
  elseif l.kind == "chips" then
    -- the filters as the prototype's chips read: the key in gold, its words after it, one line (one font string: the
    -- pieces are joined in the text, never placed side by side by a width)
    Sk.ink(r.left, C.text)
    local parts = {}
    for _, c in ipairs(l.chips or {}) do parts[#parts + 1] = ink(c.label, C.gold) .. " " .. ink(c.words, C.text) end
    text = ink("Filters  ", C.dim) .. table.concat(parts, ink("   \194\183   ", C.dim))
  elseif l.kind == "more" then
    Sk.ink(r.left, C.gold)
  elseif l.kind == "source" or (l.kind == "note" and l.dim) then
    Sk.ink(r.left, C.dim)
  else
    Sk.ink(r.left, C.text)
  end
  call(r.left, "SetText", text)
  call(b, "Show")
  l.top, l.h, l.x = y, h, x
end

-- the lines from the last result and the folds (no new search)
function SV.relines()
  V.lines = SV.lines(V.res, env(), { open = V.ui.open, rows = V.ui.rows, progress = V.progress })
  local top = 0
  for _, l in ipairs(V.lines) do l.y = top; top = top + (SV.H[l.kind] or 20) end
  V.height = top
  repaint()
end

function SV.scrollTo(off)
  local room = max(0, (V.height or 0) - (V.listH or 0))
  V.offset = max(0, min(floor(tonumber(off) or 0), room))
  repaint()
end

-- draws the lines that show (a pool of rows: only what fits the list's height is made)
function SV.paintLines()
  if not F then return end
  local w, h = V.w or 400, V.listH or 300
  local used = 0
  V.drawn = 0
  for _, l in ipairs(V.lines) do
    local lh = SV.H[l.kind] or 20
    local y = l.y - V.offset
    if y + lh > 0 and y < h then
      used = used + 1
      local r = F.rows[used]
      if not r then r = newRow(F.list); F.rows[used] = r end
      paintRow(r, l, y, w - 8)
      l.y = y + V.offset
    end
  end
  V.drawn = used
  for i = used + 1, #F.rows do call(F.rows[i].b, "Hide"); F.rows[i].line = nil end
  -- the scroll thumb: shown only when the lines are taller than the list
  local total = V.height or 0
  if total > h and h > 0 then
    local th = max(20, floor(h * h / total))
    local ty = floor((h - th) * V.offset / max(1, total - h))
    call(F.thumb, "ClearAllPoints")
    call(F.thumb, "SetPoint", "TOPRIGHT", F.list, "TOPRIGHT", -1, -ty)
    call(F.thumb, "SetSize", 4, th)
    call(F.thumb, "Show"); call(F.track, "Show")
  else
    call(F.thumb, "Hide"); call(F.track, "Hide")
  end
  call(F.status, "SetText", V.status or "")
end

local function statusOf(res)
  if not res or res.empty then return "" end
  local t = "\"" .. tostring(res.text) .. "\""
  if res.short then return "Search " .. t end
  if res.building then return "Search " .. t .. SEP .. "building the index" end
  if res.failed then return "Search " .. t .. SEP .. "the index stopped on an error" end
  local n = SV.total(res)
  return "Search " .. t .. SEP .. plural(n, "match", "matches")
    .. (res.ms and (SEP .. string.format("%.0f ms", res.ms)) or "")
end

local function envVersion()
  if not isFn(NS.envVersion) then return nil end
  local ok, v = pcall(NS.envVersion)
  return ok and v or nil
end

-- runs the search for the text the view holds now (after the debounce), building the index first when needed. The
-- search is a job stepped a slice a frame (SV.start, review V5); the lines shown before stay until it is whole.
function SV.run(keepScroll)
  local text = V.text or ""
  local e = env()
  V.job = nil
  if text:gsub("%s", "") == "" then V.res = { empty = true } V.status = "" SV.relines() return end
  -- the Compendium's search (its box handed the text on, SV.host): every group and the filter keys (M1-050)
  local job = SV.start(text, e, { wide = SV.host() == "compendium" })
  V.job = job
  if job.res.building then
    local side = sideOf(e)
    V.progress = SV.progress[side] or 0
    SV.build(side, function(ok, err)
      if V.text ~= text or V.job ~= job then return end
      V.job = nil
      if ok == false then
        V.res = { text = text, failed = true, err = err }
        V.status = statusOf(V.res)
        SV.relines()
        return
      end
      V.progress = 1
      SV.run(keepScroll)
    end)
    if V.job ~= job then return end            -- built at once (no timer): the search above already ran
    V.progress = SV.progress[side] or V.progress
    V.res = job.res
    V.status = statusOf(job.res)
    SV.relines()
    return
  end
  local function finish()
    V.job = nil
    V.res = job.res
    V.ver = envVersion()
    V.status = statusOf(job.res)
    if not keepScroll then V.offset = 0 end
    SV.relines()
    if keepScroll then SV.scrollTo(V.offset) end
  end
  if job.done then finish() return end
  V.status = "Search \"" .. tostring(job.res.text) .. "\"" .. SEP .. "searching ..."
  repaint()
  local function stepIt()
    if V.job ~= job then return end            -- a newer text took over
    local ok, done = pcall(job.step, job)
    if not ok then
      V.job = nil
      if isFn(NS.caught) then NS.caught("the search", done) end
      return
    end
    if done then finish() return end
    if not (isFn(NS.after) and NS.after(0, stepIt)) then
      local guard = 0
      while not job:step() and guard < 1000 do guard = guard + 1 end
      finish()
    end
  end
  stepIt()
end

-- a new text: the folds go, the search runs SV.DELAY later if the text has not changed again
local token = 0
function SV.setText(text)
  text = tostring(text or "")
  if text == V.text then return false end
  V.text = text
  V.ui = { open = {}, rows = {} }
  token = token + 1
  local mine0 = token
  local function later()
    if mine0 ~= token then return end
    local ok, err = pcall(SV.run)
    if not ok and isFn(NS.caught) then NS.caught("the search", err) end
  end
  if isFn(NS.after) and NS.after(SV.DELAY, later) then V.pending = true return true end
  later()
  return true
end

-- building progress while the index grows: the note line is redrawn each slice
local function tickProgress()
  if not (V.res and V.res.building) then return end
  local p = SV.progress[sideOf(env())]
  if p and p ~= V.progress then V.progress = p SV.relines() end
end
SV.onSlice = function() tickProgress() end

-- ---------------------------------------------------------------- the view's functions (NS.Window.view's contract)
function SV.buildFrame(parent)
  local Sk = K()
  local f = CreateFrame("Frame", nil, parent)
  F = { frame = f, rows = {} }
  SV.frames = F
  F.bg = Sk.rect(f, Sk.C.panel, "BACKGROUND")
  call(F.bg, "SetAllPoints", f)
  F.status = Sk.text(f, "status", Sk.C.dim)
  call(F.status, "SetPoint", "TOPLEFT", f, "TOPLEFT", 10, -8)
  call(F.status, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -10, -8)
  local l = CreateFrame("Frame", nil, f)
  F.list = l
  call(l, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -SV.TOP)
  call(l, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(l, "SetClipsChildren", true)
  F.track = Sk.rect(l, Sk.C.track, "BORDER")
  call(F.track, "SetPoint", "TOPRIGHT", l, "TOPRIGHT", -1, 0)
  call(F.track, "SetPoint", "BOTTOMRIGHT", l, "BOTTOMRIGHT", -1, 0)
  call(F.track, "SetWidth", 4)
  F.thumb = Sk.rect(l, Sk.C.scroll, "ARTWORK")
  call(f, "EnableMouseWheel", true)
  if isFn(f.SetScript) then
    f:SetScript("OnMouseWheel", function(_, delta)
      local ok, err = pcall(SV.scrollTo, (V.offset or 0) - (tonumber(delta) or 0) * 3 * 22)
      if not ok and isFn(NS.caught) then NS.caught("the search's scrolling", err) end
    end)
  end
  return f
end

function SV.layout(frame, w, h)
  V.w, V.h = tonumber(w) or V.w or 400, tonumber(h) or V.h or 300
  V.listH = max(0, V.h - SV.TOP)
  call(frame, "SetSize", V.w, V.h)
  SV.scrollTo(V.offset or 0)
end

-- The character changed (a quest abandoned, accepted, handed in, a level): the lines are made again from the same
-- result, so each quest's mark and state are this env's (review V4). A search is the same whatever the character's
-- state, so it is not run again; only another side (another character's env) searches again.
function SV.paint(frame, scopes, e)
  if isTable(e) then V.env = e end
  if not SV.setText(SV.findText()) then
    local r = V.res
    if isTable(r) and not r.empty and not r.short and not r.building and not r.failed and not V.job then
      if r.side and r.side ~= sideOf(env()) then
        local ok, err = pcall(SV.run, true)
        if not ok and isFn(NS.caught) then NS.caught("the search", err) end
      else
        local v = envVersion()
        if v ~= V.ver then V.ver = v SV.relines() SV.scrollTo(V.offset) end
      end
    end
  end
  tickProgress()
  repaint()
end

function SV.onShow()
  -- the index on first use: started as soon as the view shows (the search itself waits for the debounce)
  local side = sideOf(env())
  SV.fresh()
  if not SV.ready(side) then SV.build(side, function() tickProgress() end) end
end

function SV.onHide()
  pcall(unhover)
end

SV.def = { key = "search", title = "Search", order = 90, search = true,
  build = function(parent) return SV.buildFrame(parent) end,
  layout = function(frame, w, h) return SV.layout(frame, w, h) end,
  paint = function(frame, scopes, e) return SV.paint(frame, scopes, e) end,
  onShow = function() return SV.onShow() end,
  onHide = function() return SV.onHide() end }

-- A name the client gave later (LANG's Names.onChange(fn(kind, id)); review V1). Only THAT entry is folded again:
--   a quest: its index entry; then in each kept result (the one shown and the cached ones) its rank is worked out
--     against that result's text: the same rank -> nothing; another rank -> that group sorted again; matched now
--     and not before (or the other way) -> a cached result is dropped (that one only), the result shown is
--     searched again, at most once every SV.RERUN_GAP seconds;
--   a person or an item: its name and rank in the results that hold it (they come from the data's English names,
--     so no result gains or loses one); never a search again;
--   a zone: the zone names are folded again for the next search.
-- The view is drawn again only when the id is among the lines drawn or a group's order moved, once a frame at most.
-- No load is asked here (items are read with noLoad), so an item the client can never load cannot keep it going.
local paintDue, rerunDue, lastRerun = false, false, nil
local function nowSec()
  local f = rawget(_G, "GetTime")
  if isFn(f) then local ok, t = pcall(f) if ok and type(t) == "number" then return t end end
  return nil
end
local function kept()
  local out, seen = {}, {}
  for _, r in pairs(SV.cache) do if not seen[r] then seen[r] = true; out[#out + 1] = r end end
  local cur = V.res
  if isTable(cur) and cur.byQ and not seen[cur] then out[#out + 1] = cur end
  return out
end
local function drawnHas(kind, id)
  for _, r in ipairs(F and F.rows or {}) do
    local l = r.line
    if l and r.b and r.b.shown ~= false then
      local k = rawget(l, "kind")
      if (kind == "quest" and (k == "quest" or k == "sub") and rawget(l, "quest") == id)
        or (kind == "npc" and k == "person" and rawget(l, "npc") == id)
        or (kind == "item" and k == "item" and rawget(l, "item") == id)
        or (kind == "zone" and k == "zone" and rawget(l, "zone") == id) then return l end
    end
  end
  return nil
end
local function later(fn, wait)
  if not (isFn(NS.after) and NS.after(wait or 0, fn)) then fn() end
end
local function paintSoon(order)
  if order then V.reorder = true end
  if paintDue then return end
  paintDue = true
  later(function()
    paintDue = false
    SV.stats.namePaints = (SV.stats.namePaints or 0) + 1
    if V.reorder then V.reorder = false SV.relines()
    else
      for _, l in ipairs(V.lines or {}) do if rawget(l, "_stale") then rawset(l, "_stale", nil) SV.unfill(l) end end
      repaint()
    end
  end)
end
local function rerunSoon()
  if rerunDue then return end
  rerunDue = true
  local t = nowSec()
  local wait = (t and lastRerun) and max(0, lastRerun + SV.RERUN_GAP - t) or (lastRerun and SV.RERUN_GAP or 0)
  later(function()
    rerunDue = false
    lastRerun = nowSec() or 0
    local r = V.res
    if not (isTable(r) and r.byQ) or V.job then return end
    SV.stats.reruns = SV.stats.reruns + 1
    for k, c in pairs(SV.cache) do if c == r then SV.cache[k] = nil end end
    local ok, err = pcall(SV.run, true)
    if not ok and isFn(NS.caught) then NS.caught("the search after a name arrived", err) end
  end, wait)
end

local function rankOf(f1, f2, res)
  local qf = res.folded
  local ws = words(qf or "")
  local s = SV.score(f1, qf, ws)
  if f2 then
    local s2 = SV.score(f2, qf, ws)
    if s2 and (not s or s2 < s) then s = s2 end
  end
  return s
end

function SV.namesChanged(kind, id)
  id = tonumber(id) or id
  SV.stats.refolds = SV.stats.refolds + 1
  local cur = V.res
  local order = false
  if kind == "quest" and type(id) == "number" then
    for side, o in pairs(ours) do
      local e = o.byId and o.byId[id]
      if e then
        local q = Q(id, side)
        e.f, e.fe = foldedOf("quest", id, side, q and q.name)
        gen = gen + 1                             -- a scan made before this name is not narrowed from
        local theirs = e.side and e.side ~= side and not SV.OTHER_SIDE
        for _, res in ipairs(kept()) do
          if res.side == side and not theirs then
            local s = rankOf(e.f, e.fe, res)
            local r = res.byQ[id]
            if r and r.score == -1 then           -- typed by its number: stays first
              r.sk = e.f
            elseif r and s then
              if r.score ~= s or r.sk ~= e.f then
                r.score, r.sk = s, e.f
                sortScored(res.quests)
                if res == cur then order = true end
              end
            elseif r or s then                     -- it now matches, or no longer does
              if res == cur then rerunSoon()
              else for k, c in pairs(SV.cache) do if c == res then SV.cache[k] = nil end end end
            end
          end
        end
      end
    end
  elseif (kind == "item" or kind == "npc") and type(id) == "number" then
    for _, res in ipairs(kept()) do
      local r = (kind == "item" and res.byI or res.byP or {})[id]
      if r then
        local shown = namesCall(kind, id) or r.data or r.name
        local f1, f2 = foldedOf(kind, id, res.side, r.data)
        local s = rankOf(f1, f2 or SV.fold(r.data or ""), res) or 3
        local sk = f1 or SV.fold(shown)
        if s ~= r.score or sk ~= r.sk then
          r.score, r.sk = s, sk
          sortScored(kind == "item" and res.items or res.people)
          if res == cur then order = true end
        end
        r.name = shown
      end
    end
  elseif kind == "zone" then
    -- the zone's entry in the world list folded again (a ready-made list holds the data's names only)
    local w = world
    if w and not w.prebuilt then
      for i = 1, w.n do
        if w.kd[i] == 4 and w.id[i] == id then
          local z = Z(id)
          local name = zoneName(id, nil)
          w.nm[i] = SV.fold(name)
          w.nm2[i] = (z and type(z.name) == "string" and z.name ~= name) and SV.fold(z.name) or nil
          gen = gen + 1
        end
      end
    end
  end
  if order then paintSoon(true) return end
  local l = drawnHas(kind, id)
  if l then rawset(l, "_stale", true) paintSoon(false) end
end

SV.namesHooked = false
function SV.hookNames()
  if SV.namesHooked then return true end
  local N = NS.Names
  if not (isTable(N) and isFn(N.onChange)) then return false end
  local ok = pcall(N.onChange, function(kind, id) pcall(SV.namesChanged, kind, id) end)
  SV.namesHooked = ok
  return ok
end

-- Registered with the shell (at load, else once from NS.onStart): NS.Window.registerView(spec), else a callable
-- NS.Window.view (a function, or the shell's table with a __call). Neither = no shell: /candle find answers in chat.
SV.registered = false
function SV.register()
  if SV.registered then return true end
  local W = win()
  if not W then return false end
  local fn
  if isFn(W.registerView) then fn = W.registerView
  else
    local v = W.view
    local mt = (type(v) == "table") and getmetatable(v) or nil
    if isFn(v) or (isTable(mt) and isFn(mt.__call)) then fn = function(spec) return v(spec) end end
  end
  if not fn then SV.registerError = "the window has no views yet" return false end
  local ok, err = pcall(fn, SV.def)
  if ok then SV.registered = true SV.registerError = nil return true end
  SV.registerError = tostring(err)
  return false
end
SV.register()
SV.hookNames()
if isFn(NS.onStart) then
  NS.onStart(function()
    if not SV.registered then SV.register() end
    SV.hookNames()
  end)
end

-- ---------------------------------------------------------------- /candle find
local function findCommand(rest)
  rest = tostring(rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" then NS.print("/candle find <text>: every quest, creature, item and zone") return end
  -- with the shell: the text into the top bar, the Search view chosen, the window open
  local W = win()
  local st = W and W.state
  if SV.registered and isTable(st) and isFn(st.setFind) and isFn(st.setView) and isFn(W.toggle) then
    st:setFind(rest)
    st:setView("search")
    W.toggle(true)
    NS.print("searching for \"" .. rest .. "\" in the window.")
    return
  end
  local e = env()
  local res = SV.query(rest, e)
  if res.building then
    NS.print("building the search index first; the results follow in a moment.")
    SV.build(sideOf(e), function(ok, err)
      if ok == false then NS.print("the search index stopped on an error: " .. tostring(err)) return end
      for _, line in ipairs(SV.chatLines(SV.query(rest, e), e)) do NS.print(line) end
    end)
    return
  end
  for _, line in ipairs(SV.chatLines(res, e)) do NS.print(line) end
end
SV.command = findCommand
if isFn(NS.command) then NS.command("find", findCommand, "<text>: search every quest, creature, item and zone") end

return SV
