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
--   SV.start(text, env [, opts]) -> job   a search stepped a slice at a time: job:step([budget]) -> done, job.res
--                                        opts.suggest adds the hub dropdown's log and objective ranking only
--                                        opts.lane names the caller's lane (default "main"; the hub's list "suggest"):
--                                        a job takes buffers only from an older job of its own lane (M1-222); SV.query's
--                                        lane is "query"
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
local floor, max, min, huge = math.floor, math.max, math.min, math.huge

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
SV.ORDER_RUN = 8      -- the order stage sorts runs of this many by insertion, then merges them (M1-222)
SV.ORDER_CHECK = 32   -- and looks at the clock every this many moves: a step stops on the clock, not on a count
SV.STEP_MS = 4        -- and a step stops early once it has taken this long (the game's clock, debugprofilestop),
                      -- looked at every SV.CHECK names: a slow client does less a frame, never a longer frame
SV.CHECK = 512        -- plain name matches
SV.CHECK_PROBE = 64   -- the same for a probe of the look (M1-197): it is given what is left of a step, so it must
                      -- end close to its time; what it reads after its last look at the clock is this much at most
SV.CHECK_FILTER = 8   -- filters can decode records
SV.CHECK_RANK = 4     -- unfiltered ranking can still read pages or a second folded name
-- Leave room for the final clock interval and progress updates. The DB
-- reader and place-level index each process a whole chunk before returning.
local function allowance(chunked) return max(0, SV.STEP_MS - (chunked and 1 or 0.25)) end
SV.NARROW = true      -- a text that only grew since the last whole scan tests only that scan's candidates
SV.HIDE_NOT_IN_GAME = true -- M2-012-D1: the Settings switch restores name matches. Direct quest IDs still work.
-- the kinds NS.Wiki.open(kind, id) is called with, per group (the Compendium page of a result; M1-038): the
-- Compendium's own kind names (notes/wiki.md: its links use { kind = "place", id = 1422 }); a zone opens as a place
-- by its map number (SV.placeId: "m1429" -> 1429)
SV.WIKI_KIND = { quests = "quest", people = "creature", items = "item", zones = "place", spells = "spell" }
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
--   item = { [itemId] = roles } }   roles = { starts, ends, objective, needed, drops }
--   (drops: a creature only; the quests that ask for an item it drops, addDrops)
local ours = {}
local world = nil
SV.stats = { slices = 0, built = {}, last = nil, lastMs = nil, lastAt = nil, most = 0, finds = 0, jobs = 0,
  steps = 0, mostScores = 0, reruns = 0, refolds = 0, mostWorld = 0, narrowed = 0, scans = 0 }

SV.KIND = { quest = 1, npc = 2, item = 3, zone = 4, faction = 5, class = 6, race = 7, profession = 8, spell = 11 }
-- by kind. 5 .. 8 (M1-050): factions (the ready-made list's kind 5), classes, races and professions (added here from
-- the Compendium part's game tables); 9 and 10 are not kinds of the list but the zones split in the Compendium's
-- search (dungeons and raids, battlegrounds: a zone's sort key is its kind order). Candle's own Search view keeps
-- its first four groups plus optional player spells (11).
local GROUP = { "quests", "people", "items", "zones", "factions", "classes", "races", "profs", "dungeons", "bgs", "spells" }
SV.GROUP = GROUP
local NGROUP = #GROUP
SV.WIKI_KIND_WIDE = { factions = "faction", classes = "class", races = "race", profs = "profession" }
local ZONE_ORDER = { zone = 0, dungeon = 1, raid = 2, battleground = 3, category = 4 }

local gen = 0          -- grows when a folded name changes: a scan made before it is not narrowed from
-- A lane is what one caller's live search works in: its two scan buffers, its top-N heaps (with the order stage's two
-- index arrays) and its marks of the quests already counted, all reused, never made again (M1-222). A new job in a lane
-- takes them from the lane's older job, which that caller has dropped. Two callers live at once (the results' SV.run
-- and the suggestion list, opts.lane "suggest") each keep their own lane, so neither takes the other's work: they once
-- shared one set and restarted each other for ever. SV.query (chat, tests) has a lane of its own ("query").
local lanes            -- by name
local lastScan         -- the last whole scan of any lane: a longer text narrows from it
local function laneOf(name)
  local l = lanes[name]
  if not l then
    l = { name = name, bufs = { { n = 0, idx = {} }, { n = 0, idx = {} } }, last = nil, heaps = {}, hid = {} }
    for g = 1, NGROUP do l.heaps[g] = { n = 0, c = {}, s = {}, w = {}, k = {}, f = {}, tie = {} } end
    l.heaps.a, l.heaps.b = {}, {}
    lanes[name] = l
  end
  return l
end
SV.laneOf = laneOf
-- every scan made so far is no longer narrowed from (the index was built again or a name refolded)
local function forgetScans()
  lastScan = nil
  for _, l in pairs(lanes) do l.last = nil end
end

local function freshBuffers()
  lanes = {}
  lastScan = nil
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
    o = { pos = 1, ready = false, quests = {}, marked = {}, reward = {}, byId = {}, npc = {}, item = {}, wn = {}, wi = {},
      out = { junk = 0, hidden = 0 }, hf = hiddenFn(), cp = compendiumThere() }
    ours[side] = o
  end
  return o
end

local function addRole(map, id, role, qid, w)
  if type(id) ~= "number" then return end
  if w then w[id] = true end
  local e = map[id]
  if not e then e = { starts = {}, ends = {}, objective = {}, needed = {}, drops = {} }; map[id] = e end
  local l = e[role]
  if l[#l] ~= qid then l[#l + 1] = qid end
end
-- The creatures an item a quest asks for drops from: the quest is listed under each of them too ("Glade Viper"
-- finds "Poison Tips", which names only Glade Viper Venom; owner, 2026-12-21). An item more than SV.DROPPERS
-- creatures drop (a potion, a herb, cloth) is the world's, not the quest's: none of them is listed for it.
SV.DROPPERS = 60
function SV.droppers(o, item)
  if type(item) ~= "number" then return nil end
  o.dr = o.dr or {}
  local l = o.dr[item]
  if l == nil then
    local d = DB()
    local ok, rec = pcall(function() return d and isFn(d.item) and d.item(item) or nil end)
    l = ok and isTable(rec) and isTable(rec.drops) and #rec.drops > 0 and #rec.drops <= SV.DROPPERS and rec.drops or false
    o.dr[item] = l
  end
  return l or nil
end
function SV.addDrops(o, item, qid, wn)
  for _, n in ipairs(SV.droppers(o, item) or {}) do addRole(o.npc, n, "drops", qid, wn) end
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
      elseif ob.kind == "item" then addRole(o.item, ob.id, "objective", qid, wi); SV.addDrops(o, ob.id, qid, wn) end
    end
  end
  for _, it in ipairs(list(q.needItems)) do addRole(o.item, it, "needed", qid, wi); SV.addDrops(o, it, qid, wn) end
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
    local ok, h, why = pcall(hf, SV.HIDE_KIND[kind], id)   -- a zone by its KEY ("m233"): the part's zone keys (2026-12-13)
    if ok and h and kind == 1 and NS.Model and isFn(NS.Model.questExcluded) then
      h = NS.Model.questExcluded(id, h, why)
    end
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
  if not (isTable(K) and isTable(K.parts)) then return "" end
  local p = K.parts
  return table.concat({ tostring(p.Search), tostring(p.Quests), tostring(p.Items), tostring(p.Compendium),
    tostring(p.Crafts), tostring(p.World), tostring(p.Maps), tostring(K.raw) }, ":")
end

local function newWorld()
  return { n = 0, nm = {}, nm2 = {}, kd = {}, id = {}, rk = {}, zl = {}, ready = false, src = nil, at = 1, read = 0, total = 0,
    counts = { 0, 0, 0, 0, 0, 0, 0, 0, [11] = 0 }, skip = {}, npcAt = {}, prebuilt = false, hasQuests = false, out = { junk = 0, hidden = 0 },
    parts = partsSig(), hf = hiddenFn(), cp = compendiumThere() }
end

local function add(w, kind, id, f, f2, rk)
  if type(f) ~= "string" or f == "" then return end
  local n = w.n + 1
  w.n = n
  w.nm[n], w.kd[n], w.id[n], w.rk[n] = f, kind, id, rk or 0
  if f2 and f2 ~= f then w.nm2[n] = f2 end
  if kind == 2 then w.npcAt[id] = n end
  if kind == 4 then w.zl[#w.zl + 1] = n end     -- the places, for a nickname or initials typed (M1-197)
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
    local _, q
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
        if okF and isTable(f) and type(f.name) == "string" and (f.shown == 1 or f.shown == true)
            and not isLeftOut(w, 5, id, nil, w.hf) then
          rows[#rows + 1] = { 5, id, f.name, 0 }
        end
      end
    end
  end
  if #rows == 0 and not w.abilityIter then return 0 end
  for _, r in ipairs(rows) do add(w, r[1], r[2], SV.fold(r[3]), nil, r[4]) end
  return #rows
end

-- Both the shared list and the local fallback finish here. Keep the class in
-- the sort field for class filters. No member, effect or training sweep.
local function finishExtras(w, t0, ms)
  if not w.extras then
    local cd = NS.WikiClassData
    w.abilitySource = cd and cd.abilitySource and cd.abilitySource()
    w.abilityIter = w.abilitySource and cd.abilityHeaders()
    SV.addExtras(w)
    if ms and clock() - t0 >= ms then return false end
  end
  while w.abilityIter do
    local id, class, name = w.abilityIter()
    if not id then w.abilityIter = nil break end
    add(w, 11, id, SV.fold(name), nil, class)
    if ms and w.counts[11] % 32 == 0 and clock() - t0 >= ms then return false end
  end
  return true
end

-- The adoption runs as a cursor (S14 fix round: its hidden filter read 38,000 names in one go, 14 to 21 ms): a check
-- of every entry, the hidden filter, the counts, each a piece at a time with the clock looked at every
-- SV.ADOPT_CHECK entries. NOTHING of the list is searchable before the whole filter has run: `world` is set only at
-- the very end (SV.ready is false until then, so a search made meanwhile answers "building"), never a list half
-- filtered. SV.adoptBegin(l) -> cursor; SV.adoptStep(a, ms) -> done, ok, why (ms nil = to the end).
SV.ADOPT_CHECK = 128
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
    -- Without Items, the authoritative item names and IDs are the Quests part's.
    -- They can differ from the full item table used to make the packed list.
    if not partLoaded("Items") and partLoaded("Quests") then a.questItems = rawTable("quests", "items") end
    -- Always copy in the timed walk. Even without a hidden filter the
    -- extra page names and ability headers need writable arrays.
    a.nm, a.kd, a.id, a.rk, a.m = {}, {}, {}, {}, 0
  end
  -- 2: hidden() (M1-041) leaves names out: the list copied without them (names only folded: the junk rule, which
  -- reads the name as written, is the list maker's to apply)
  if a.phase == 2 then
    local i, m = a.i, a.m
    local nm, kd, id, rk = a.nm, a.kd, a.id, a.rk
    while i <= n do
      if not (a.questItems and w.kd[i] == 3)
          and (not w.hf or not SV.HIDE_KIND[w.kd[i]] or not isLeftOut(w, w.kd[i], w.id[i], nil, w.hf)) then
        m = m + 1
        nm[m], kd[m], id[m], rk[m] = w.nm[i], w.kd[i], w.id[i], w.rk[i]
      end
      i = i + 1
      if over(i) then a.i, a.m = i, m return false end
    end
    w.n, w.nm, w.kd, w.id, w.rk = m, nm, kd, id, rk
    a.phase, a.i = 3, 1
  end
  -- 3: the counts (a kind this file has no group for, a later list's new kind, is left out, never counted)
  if a.phase == 3 then
    local i = a.i
    while i <= w.n do
      local k = w.kd[i]
      if w.counts[k] then w.counts[k] = w.counts[k] + 1 else w.skip[k] = true end
      if k == 1 then
        w.hasQuests = true
        w.questIds = w.questIds or {}
        w.questIds[w.id[i]] = true
      end
      if k == 2 then w.npcAt[w.id[i]] = i end
      if k == 4 then w.zl[#w.zl + 1] = i end
      i = i + 1
      if over(i) then a.i = i return false end
    end
    a.phase = 4
    if ms and clock() - t0 >= ms then return false end
  end
  -- Reuse the local decoder, still yielding before the list becomes searchable.
  if a.phase == 4 and a.questItems then
    local source, count = { kind = 3, how = "qitem" }, 0
    while true do
      local key, packed = next(a.questItems, a.itemKey)
      if not key then break end
      if type(packed) == "string" then addPacked(w, source, key, packed) end
      a.itemKey, count = key, count + 1
      if over(count) then return false end
    end
    a.phase = 5
  end
  if not finishExtras(w, t0, ms) then return false end
  if not partLoaded("Quests") then w.skip[1], w.skip[2] = true, true end
  if not partLoaded("Items") and not a.questItems then w.skip[3] = true end
  w.read, w.total = n, n
  world = w
  gen = gen + 1
  forgetScans()
  a.done, a.ok = true, true
  return true, true
end

-- The ready-made list (M1-042): { n, name = { folded names }, kind = { 1 .. 5 }, id = { ids; a zone's key },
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
  -- Some named creatures have a page but no quest record. The packed list already
  -- includes these. Read the same records in the local walk, after the quest NPCs.
  if not dbNpcs and partLoaded("Quests") and partLoaded("Compendium") then
    local C = kdb().part("Compendium")
    if isFn(C.creatureIds) and isFn(C.creature) then
      local ok, keys = pcall(C.creatureIds)
      if ok and isTable(keys) then src[#src + 1] = { kind = 2, how = "extraNpc", keys = keys, read = C.creature, kindOf = C.kind } end
    end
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
  local t0, check = clock(), 64
  while done < budget do
    if done >= check then                    -- the time cap (SV.STEP_MS): a slow client reads less a slice
      if clock() - t0 >= allowance() then break end
      check = done + 64
    end
    local s = w.src[w.at]
    if not s then break end
    if s.keys then
      s.pos = s.pos or 1
      while done < budget and done < check and s.pos <= #s.keys do
        local key = s.keys[s.pos]
        if s.how == "zone" then if not isLeftOut(w, 4, key, nil, w.hf) then addZone(w, key) end
        elseif s.how == "extraNpc" then
          local ok, rec = pcall(s.read, key)
          if ok and rec and not w.npcAt[key] and type(rec.name) == "string" and not isLeftOut(w, 2, key, rec.name, w.hf) then
            -- Match the packed search: a Compendium-only creature's level
            -- comes from its kind record, not the name and coordinates.
            local kind = isFn(s.kindOf) and s.kindOf(key)
            local level = kind and (tonumber(kind.lv_hi) or tonumber(kind.lv_lo))
            add(w, 2, key, foldName(rec.name), nil, level or 0)
          end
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
    if done > 0 and clock() - t0 >= allowance() then return false end
    if not finishExtras(w, t0, allowance()) then return false end
    w.ready = true
    w.src = nil                     -- the record tables are the data addon's: no reference kept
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
  if world and world.parts ~= partsSig() then
    ours = {}
    if NS.SearchKeys and isFn(NS.SearchKeys.forget) then NS.SearchKeys.forget() end
    dropped = true
  end
  local cd = NS.WikiClassData
  if world and (dropped or world.hf ~= hf or world.cp ~= cpt
      or (world.ready and world.abilitySource ~= (cd and cd.abilitySource and cd.abilitySource()))) then
    world = nil
    dropped = true
  end
  if dropped then
    gen = gen + 1
    forgetScans()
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
  local t0 = clock()  -- include world setup and obtaining the quest IDs
  -- Fetch and adopt the list in separate slices before the quest walk. Once adoption starts its cursor
  -- holds the list, even though fetched has been cleared.
  if not world then
    if fetched == nil and not adopting then
      -- the data addon's list made a step at a time when it can (KoboldDB.part("Search").listStep(ms)), else at once
      local K = kdb()
      local okP, p = false, nil
      if K and isFn(K.part) then okP, p = pcall(K.part, "Search") end
      if okP and isTable(p) and isFn(p.listStep) then
        local okS, done, l = pcall(p.listStep, allowance(true))
        if okS and not done then return false, 0 end
        if okS and isTable(l) then fetched = l return false, 0 end
      end
      fetched = readyMade() or false
      if fetched then return false, 0 end
    end
    -- the adoption a piece a slice (its cursor); the world is set only when the whole filter has run
    if fetched and not adopting then adopting = SV.adoptBegin(fetched) fetched = nil end
    if adopting then
      local done, ok = SV.adoptStep(adopting, allowance(true))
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
    local i = o.pos
    while i <= stop do
      local id = ids[i]
      local q = Q(id, side)
      if q then
        -- Reuse the bounded quest walk for names missing from the packed index.
        -- Visibility is decided later, so changing Settings needs no rebuild.
        if not isLeftOut(o, 1, id, q.name, o.hf) then
          local f, fe = foldedOf("quest", id, side, q.name)
          local e = { id = id, f = f, fe = fe, side = q.side, lv = tonumber(q.level) }
          o.quests[#o.quests + 1] = e
          o.byId[id] = e
          if NS.Model and isFn(NS.Model.notInGame) and NS.Model.notInGame(id) then
            o.marked[#o.marked + 1] = e
          end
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
      if (i - o.pos) % 4 == 0 and clock() - t0 >= allowance(true) then break end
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
-- The same priority applies on a later name update as in the heap. Exact (0) stays before a connected
-- result (0.5), which moves ahead of ordinary prefixes (1). The original name score stays on each row.
local function priority(score, reason)
  return reason and score > 0 and 0.5 or score
end
local function before(a, b)
  local sa, sb = priority(a.score, a.reason), priority(b.score, b.reason)
  if sa ~= sb then return sa < sb end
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
-- finds it. The Settings switch and the character log are read by Model.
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
  return h.tie[i] > h.tie[j]
end
local function swap(h, i, j)
  h.tie[i], h.tie[j] = h.tie[j], h.tie[i]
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
local function heapPut(h, cap, c, s, w, k, f, tie)
  -- A suggestion uses the data id for a stable tie even when the fallback index was walked in hash order.
  tie = tie or c
  local n = h.n
  if n < cap then
    n = n + 1
    h.n = n
    h.c[n], h.s[n], h.w[n], h.k[n], h.f[n] = c, s, w, k, f
    h.tie[n] = tie
    -- a heap that can hold every candidate never drops one: the order stage sorts it whole, so no heap is kept
    if h.flat then return end
    local i = n
    while i > 1 do
      local p = floor(i / 2)
      if worse(h, i, p) then swap(h, i, p) i = p else break end
    end
    return
  end
  -- full: the new one goes in only when it is before the worst kept (the root)
  local hs, hw, hk, hf = h.s[1], h.w[1], h.k[1], h.f[1]
  if s > hs or (s == hs and (w < hw or (w == hw and (k > hk or (k == hk and (f > hf or (f == hf and tie > h.tie[1])))))))
  then return end
  h.tie[1] = tie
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

-- One group's kept entries put in order, best first, a piece at a time (M1-222). A merge sort of their places in the
-- heap's arrays: runs of SV.ORDER_RUN sorted by insertion, then merged in pairs, resumable at any element (st holds
-- where), then the candidates copied out in that order. It looks at the clock every SV.ORDER_CHECK moves and stops
-- once the step's time is spent or `budget` moves are made. Every move is counted in SV.stats.orderOps (the tests'
-- stand-in clock is charged by it). About three times cheaper a match than taking a heap apart, the same order (each
-- entry's tie-breaker is its own). -> true when the group is whole, and the moves made
local function orderGroup(st, h, out, t0, limit, budget)
  local n, RUN, every = h.n, SV.ORDER_RUN, SV.ORDER_CHECK
  local stats = SV.stats
  local base = stats.orderOps or 0
  local src, dst = st.src, st.dst
  local ops, check = 0, every
  if st.phase == 1 then                       -- runs by insertion (a run is never cut: RUN * (RUN + 1) / 2 moves at most)
    local lo = st.lo
    while lo <= n do
      local hi = min(n, lo + RUN - 1)
      for i = lo, hi do
        local j = i - 1
        while j >= lo and worse(h, src[j], i) do src[j + 1] = src[j] j = j - 1 end
        src[j + 1] = i
        ops = ops + (i - j)
      end
      lo = hi + 1
      if ops >= check then
        stats.orderOps = base + ops
        if ops >= budget or clock() - t0 >= limit then st.lo = lo return false, ops end
        check = ops + every
      end
    end
    st.phase, st.lo, st.width = 2, 1, RUN
  end
  if st.phase == 2 then                       -- merges, a pair of runs after another, each width twice the last
    while st.width < n do
      local width = st.width
      while st.lo <= n do
        local lo = st.lo
        local mid, hi = min(n, lo + width - 1), min(n, lo + 2 * width - 1)
        local i, j, o = st.i or lo, st.j or mid + 1, st.o or lo
        while o <= hi do
          local x, y = src[i], src[j]
          if i > mid or (j <= hi and worse(h, x, y)) then dst[o] = y j = j + 1 else dst[o] = x i = i + 1 end
          o = o + 1
          ops = ops + 1
          if ops >= check then
            stats.orderOps = base + ops
            if ops >= budget or clock() - t0 >= limit then
              st.i, st.j, st.o = i, j, o
              if o > hi then st.i, st.j, st.o, st.lo = nil, nil, nil, hi + 1 end
              return false, ops
            end
            check = ops + every
          end
        end
        st.i, st.j, st.o, st.lo = nil, nil, nil, hi + 1
      end
      src, dst = dst, src
      st.src, st.dst, st.width, st.lo = src, dst, width * 2, 1
    end
    st.phase = 3
  end
  local c = h.c                               -- the candidates in order
  for i = #out + 1, n do
    out[i] = c[src[i]]
    ops = ops + 1
    if ops >= check then
      stats.orderOps = base + ops
      if i < n and (ops >= budget or clock() - t0 >= limit) then return false, ops end
      check = ops + every
    end
  end
  stats.orderOps = base + ops
  return true, ops
end
-- the order stage's place for the next group (its two index arrays are the lane's, reused)
local function orderReset(st, heaps)
  st.phase, st.lo, st.width, st.src, st.dst, st.i, st.j, st.o = 1, 1, SV.ORDER_RUN, heaps.a, heaps.b, nil, nil, nil
  return st
end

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
-- the quests a job has already counted or listed: ONE table a lane reuses for every job, marked with the job's number
-- (a table a job grew to 700 entries for "the" was most of a keystroke's garbage)
local ser = 0
local function nextSer() ser = ser + 1 return ser end

-- the lane's buffer that is not its last whole scan, nor the scan this job narrows from (another lane's last scan is
-- never written: that lane's own jobs choose by its own last)
local function freeBuf(lane, src)
  local b1, b2 = lane.bufs[1], lane.bufs[2]
  if lane.last == b1 or src == b1 then return b2 end
  return b1
end

-- the scan's source and buffer, from scratch or narrowed from the last whole scan
local function scanFrom(job, narrow)
  local prev = lastScan
  local qf = job.res.folded
  job.src = nil
  if narrow and SV.NARROW and prev and prev.done and prev.side == job.side and prev.gen == gen and prev.q
      and #qf > #prev.q and sub(qf, 1, #prev.q) == prev.q then
    job.src, job.srcOwner = prev, prev.owner
  end
  local out = freeBuf(job.lane, job.src)
  out.owner, out.n, out.done, out.q, out.side, out.gen = job, 0, false, qf, job.side, gen
  job.out = out
  job.pos = 1
  job.total = job.src and job.src.n or (job.nq + world.n)
  job.narrowed = job.src ~= nil
end

-- Keep the name scan reusable by every search. Even when a quest names a creature
-- directly, or its objective item names it as a dropper, the creature must be in the searchable index.
function SV.suggestKey(env)
  local ids, parts = {}, { partsSig(), tostring(env.side), tostring(env.key), tostring(env.map),
    tostring(env.showNotInGame == true), tostring(env.done) }
  if NS.Model and isFn(NS.Model.questVisibilityKey) then parts[#parts + 1] = NS.Model.questVisibilityKey(env) end
  if env.logKnown ~= false and isTable(env.log) then
    for id in pairs(env.log) do if type(id) == "number" then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do parts[#parts + 1] = id .. ":" .. tostring(env.log[id]) end
  end
  return table.concat(parts, "\3"), ids
end

-- Queue only objectives connected by a matching title or objective name. A quest ready for hand-in still
-- gets its log label but no longer supplies targets. Neither vendors nor quest givers imply a drop.
local function objectives(job, id)
  local env, side, ctx, qf = job.env, job.side, job.context, job.res.folded
  local e = job.o.byId[id]
  if not e or (e.side and e.side ~= side) or not env.log[id] or env.log[id] == "failed" then return end
  local title = rankOf(e.f, e.fe, qf, job.ws)
  if title then ctx.quests[id] = "In your log" end
  if env.log[id] == "ready" then return end
  local d, q, w = DB(), Q(id, side), job.res.src.w
  for _, obj in ipairs(list(q and q.objectives)) do
    if isTable(obj) and type(obj.id) == "number" then
      local item, name, targets, matched
      if obj.kind == "item" and isFn(d.item) then
        item = d.item(obj.id, side)
        name = item and item.name
        if type(name) == "string" and name ~= "" and not isLeftOut(nil, 3, obj.id, name, w.hf) then
          matched = SV.score(SV.fold(name), qf, job.ws)
          if matched then ctx.items[obj.id] = "Quest objective" end
          targets = item.drops
        end
      elseif obj.kind == "npc" and w.npcAt[obj.id] then
        local j = w.npcAt[obj.id]
        matched = rankOf(w.nm[j], w.nm2[j], qf, job.ws)
        targets = { obj.id }
      end
      if (title or matched) and isTable(targets) then
        ctx.sources[#ctx.sources + 1] = { ids = targets, score = min(title or 5, matched or 5),
          reason = item and ("Drops " .. name) or "Quest objective" }
      end
    end
  end
end

-- One extra creature at most, even for an item dropped by hundreds. Prefer a close name match, then
-- the creature with the most known spots here, then id. The map is a tie-breaker, never a filter.
local function contextStep(job, t0, limit)
  local ctx, w, d = job.context, job.res.src.w, DB()
  while ctx.next <= #ctx.ids do
    objectives(job, ctx.ids[ctx.next])
    ctx.next = ctx.next + 1
    if clock() - t0 >= limit then return false end
  end
  while ctx.source <= #ctx.sources do
    local src = ctx.sources[ctx.source]
    for i = ctx.at, #src.ids do
      local id = src.ids[i]
      local j = w.npcAt[id]
      local npc = j and isFn(d.npc) and d.npc(id, job.side)
      if npc and type(npc.name) == "string" and npc.name ~= "" then
        local spots = npc.spawns and npc.spawns[job.env.map]
        local n = isTable(spots) and #spots or 0
        local best = ctx.best
        if not best or src.score < best.score or (src.score == best.score
            and (n > best.n or (n == best.n and id < best.id))) then
          ctx.best = { id = id, j = j, score = src.score, n = n, reason = src.reason }
        end
      end
      if clock() - t0 >= limit then ctx.at = i + 1 return false end
    end
    ctx.source, ctx.at = ctx.source + 1, 1
  end
  local best = ctx.best
  if best then
    ctx.people[best.id] = best.reason
    if not rankOf(w.nm[best.j], w.nm2[best.j], job.res.folded, job.ws) then job.extra = job.nq + best.j end
  end
  job.res.reasons = { quests = ctx.quests, people = ctx.people, items = ctx.items }
  job.context = nil
  return true
end

-- Shared destinations and ranking for global search. The book also includes
-- both factions. Local lists and callers without options keep their own rules.
function SV.options(scope, wide, includeSide, filters)
  return { pages = true, filters = filters, wide = wide, fromBook = wide, scope = scope, suggest = true, allMatches = true, includeSide = includeSide }
end

function SV.start(text, env, opts)
  env = isTable(env) and env or {}
  local wide = isTable(opts) and opts.wide == true
  local pages = wide or (isTable(opts) and opts.pages == true)
  local side = sideOf(env)
  local raw = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local res = { text = raw, quests = {}, people = {}, items = {}, zones = {}, hidden = 0, notInGame = 0,
    found = { quests = 0, people = 0, items = 0, zones = 0 }, listed = { quests = 0, people = 0, items = 0, zones = 0 },
    byQ = {}, byP = {}, byI = {}, pre = 0 }
  res.spells, res.found.spells, res.listed.spells = {}, 0, 0
  if pages then
    res.pages, res.wide = true, wide or nil
    for g = 5, 10 do res[GROUP[g]] = {} res.found[GROUP[g]] = 0 res.listed[GROUP[g]] = 0 end
  end
  -- the filter keys: the words left go to the name scan, the tokens are tested in the select (cheap ones first)
  local SKs = NS.SearchKeys
  local F, nameText = nil, raw
  local scope = isTable(opts) and opts.scope and SKs and SKs.scope(opts.scope)
  local tokens = {}
  if scope then
    res.scope, res.scopeLabel = scope.key, scope.label
    tokens[1] = { k = "kind", v = scope.kinds }
  end
  local filters = pages and opts.filters
  if filters and SKs then
    if filters.zone then tokens[#tokens + 1] = { k = "zone", v = { filters.zone } } end
    if filters.level then tokens[#tokens + 1] = SKs.parse("level:" .. filters.level).toks[1] end
    res.menu = (filters.zone or filters.level) and true or nil
  end
  -- what was asked, kept with the result (M1-197: a miss names the menu choices that narrowed it and the look for
  -- other names searches the same way). The caller's own table: read, never changed.
  res.opts = isTable(opts) and opts or nil
  local phrase = pages and SKs and SKs.gearPhrase(raw)
  if (pages or res.scope == "Spell") and isTable(SKs) and isFn(SKs.parse) and (phrase or SKs.hasKey(raw)) then
    local ok, p = pcall(SKs.parse, phrase or raw)
    if phrase then res.phrase = phrase end
    if ok and isTable(p) and #p.toks > 0 then
      res.toks, nameText = p.toks, p.text
      for _, tok in ipairs(p.toks) do tokens[#tokens + 1] = tok end
    end
  end
  if #tokens > 0 then
    local o0 = ourIndex(side)
    local ok, compiled = pcall(SKs.compile, tokens, { side = side, fold = SV.fold, npcRoles = o0.npc,
      env = env, both = wide or opts.includeSide, reward = o0.reward, itemByName = SV.itemByName })
    if ok then F = compiled
    elseif isFn(NS.caught) then NS.caught("the search's filters", compiled) end
  end
  res.filter = F
  for _, token in ipairs(res.toks or {}) do if token.k == "side" then res.sideFilter = true end end
  res.fromBook = isTable(opts) and opts.fromBook == true
  res.includeSide = wide or res.fromBook or res.sideFilter or (isTable(opts) and opts.includeSide == true)
  local qf = SV.fold(nameText)
  res.folded = qf
  res.words = nameText                         -- the words left once the typed filters are taken out (M1-197)
  res.side = side
  -- the caller's lane (M1-222): a job takes buffers only from an older job of the same lane
  local lane = laneOf(isTable(opts) and type(opts.lane) == "string" and opts.lane or "main")
  local job = setmetatable({ res = res, env = env, side = side, stage = "scan", pos = 1, ms = 0, steps = 0,
    done = false, lane = lane, hid = lane.hid, ser = nextSer(), wide = wide, pages = pages, flt = F,
    probe = isTable(opts) and opts.probe == true or nil }, Job)
  local asId = tonumber(nameText)
  local qa = asId and Q(asId, side) or nil
  if res.opts and res.opts.redesign then job.numeric = asId end
  local minimum = res.opts and res.opts.redesign and 2 or SV.MIN
  if #qf < minimum and not qa and not res.toks and not job.numeric then res.short = true job.done = true return job end
  SV.fresh()                                   -- a part loaded late, or hidden() appeared: built again first
  if not SV.ready(side) then res.building = true job.done = true return job end
  local ck = side .. (wide and "\1w" or pages and "\1p" or "") .. "\0" .. raw
    .. "\2" .. (res.scope or "") .. "\2" .. (F and F.sig or "")
  -- A quest's visibility depends on the same character facts even for a plain name search.
  local key, ids = SV.suggestKey(env)
  res.visibility = key
  ck = ck .. "\4" .. key .. (res.fromBook and "\6book" or res.includeSide and "\6both" or "")
  if isTable(opts) and opts.allMatches then
    ck = ck .. "\5all"
    job.allMatches, res.allMatches = true, true
  end
  if isTable(opts) and opts.suggest then
    ck = ck .. "\3suggest"
    job.suggest = true
    if #ids > 0 and #qf >= SV.MIN and not asId then
      job.context = { ids = ids, next = 1, source = 1, at = 1, sources = {},
        quests = {}, items = {}, people = {} }
    end
  end
  if res.opts and res.opts.redesign then ck = ck .. "\7redesign" end
  job.ck = ck
  local hit = SV.cache[ck]
  if hit then job.res, job.done, job.cached = hit, true, true return job end
  -- a probe (M1-197: a name tried after a miss) is no search the player asked for: counted apart
  if job.probe then SV.stats.probes = (SV.stats.probes or 0) + 1 else SV.stats.jobs = SV.stats.jobs + 1 end
  job.ws = words(qf)
  job.o = ourIndex(side)
  if world.hasQuests and job.o.packed ~= world then
    job.o.packed, job.o.missing = world, {}
    local missing = job.o.missing
    for _, e in ipairs(job.o.marked) do
      if not world.questIds[e.id] then missing[#missing + 1] = e end
    end
  end
  job.names = world.hasQuests and job.o.missing or job.o.quests
  job.nq = #job.names
  res.src = { o = job.o, w = world, names = job.names, nq = job.nq, ws = job.ws, env = env }
  if qa and F and not SKs.test(F, 1, asId, tonumber(qa.level) or 0, SV.fold(qa.name)) then
    if #qf < minimum and not job.numeric then job.done = true return job end
    qa = nil
  end
  if qa and job.o.byId[asId] then
    job.hid[asId] = job.ser                   -- seen: the walk does not list it again
    if res.includeSide or mine(qa, side) then
      local r = { id = asId, score = -1, sk = "", lv = tonumber(qa.level), rk = 0 }
      res.quests[1] = r
      res.byQ[asId] = r
      res.pre = 1
    else
      res.hidden = res.hidden + 1             -- a number typed follows the same rule (V9)
      res.hiddenId = asId
    end
    -- a short number (fewer than SV.MIN letters) finds only that quest: no name is searched for "12"
    if #qf < minimum and not job.numeric then
      res.found.quests, res.listed.quests = #res.quests, #res.quests
      res.sel = { quests = {}, people = {}, items = {}, zones = {} }
      job.done = true
      return job
    end
  end
  job.hidden0 = res.hidden
  scanFrom(job, not job.numeric)
  return job
end

-- one row of a group, made from its candidate (asked only for rows that are shown: SV.rows)
local NONE = { starts = {}, ends = {}, objective = {}, needed = {}, drops = {} }
local function keep(ids, side, res)
  local out = {}
  for _, id in ipairs(list(ids)) do
    local q = Q(id, side)
    if q and res.src.o.byId[id] and (res.includeSide or mine(q, side)) and not notInGame(id, res.src.env) then
      out[#out + 1] = id
    end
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
    local e = S.names[c]
    id, f, f2, lv = e.id, e.f, e.fe, e.lv
    rk = lv or 0
  else
    local j = c - S.nq
    id, f, f2, rk = S.w.id[j], S.w.nm[j], S.w.nm2[j], S.w.rk[j]
  end
  local s = res.opts and res.opts.redesign and tonumber(qf)==id and -1 or rankOf(f, f2, qf, ws) or 4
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
    local starts, ends, obj = keep(rl.starts, side, res), keep(rl.ends, side, res), keep(rl.objective, side, res)
    local drops = rl.drops and rl.drops[1] and keep(rl.drops, side, res) or NONE.drops
    local qs = uniq(starts, ends, obj, drops)
    -- weight: the select's own (any quest names them), so the rows keep the order the heap chose
    local r = { id = id, name = shown, data = name, title = rec and rec.title, lo = rec and rec.minLevel, hi = rec and rec.maxLevel, score = s, sk = f, rk = rk, starts = starts,
      ends = ends, objective = obj, drops = drops, quests = qs, weight = o.wn[id] and 1 or 0 }
    res.byP[id] = r
    return r
  elseif g == "items" then
    local rec, full = itemRecords(id)
    local name = (rec and rec.name) or (full and full.name) or ("item " .. id)
    local shown = namesCall("item", id) or name
    local rl = o.item[id] or NONE
    local starts = keep(rl.starts, side, res)
    local sq = (rec and type(rec.startsQuest) == "number" and rec.startsQuest)
      or (full and type(full.starts_quest) == "number" and full.starts_quest) or nil
    if sq then
      starts = uniq(starts, keep({ sq }, side, res))
    end
    local rw = keep(o.reward[id], side, res)
    local needed = uniq(keep(rl.objective, side, res), keep(rl.needed, side, res))
    local qs = uniq(starts, needed, rw)
    local r = { id = id, name = shown, data = name, score = s, sk = f, rk = rk, starts = starts, needed = needed,
      reward = rw, quests = qs, weight = o.wi[id] and 1 or 0,
      req = full and tonumber(full.required_level), class = full and full.class, subclass = full and full.subclass,
      icon = full and full.icon, slot = full and tonumber(full.slot), quality = full and tonumber(full.quality) or nil }
    local source = res.filter and res.filter.ctx.acquired and res.filter.ctx.acquired[id]
    if source then r.zone, r.acquisition, r.source = source.zone, source.kind, source end
    res.byI[id] = r
    return r
  elseif g == "spells" then
    local a, m = NS.WikiClassData.ability(id)
    if not a then
      return { id = id, name = "Ability unavailable", detail = NS.SearchKeys.CLASS[rk], score = s, page = "spell" }
    end
    local detail = NS.WikiClass.abilityDetail(a)
    return { id = id, name = a.name, icon = m.icon, detail = detail, score = s, sk = f, rk = rk, page = "spell" }
  elseif SV.WIKI_KIND_WIDE[g] then
    return { id = id, key = id, name = SV.pageName(g, id), score = s, sk = f, rk = rk, page = SV.WIKI_KIND_WIDE[g] }
  end
  local z = Z(id)
  return { key = id, name = zoneName(id, S.env), score = s, sk = f, rk = rk, kind = z and z.kind or "zone" }
end

-- The dropdown can jump to the very end with the thumb. Decode just that row without growing a sparse
-- array inside SV.rows, whose callers expect a contiguous list.
function SV.rowAt(res, g, i)
  if res[g] and res[g][i] then return res[g][i] end
  local src, sel = res.src, res.sel and res.sel[g]
  if not (sel and src and src.w == world and src.o == ours[res.side]) then return end
  local c = sel[i - (g == "quests" and res.pre or 0)]
  if not c then return end
  local r = makeRow(res, g, c)
  local reasons = res.reasons and res.reasons[g]
  if reasons then r.reason = reasons[r.id] end
  return r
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
    local ok, r = pcall(SV.rowAt, res, g, i)
    if not ok or not r then
      if isFn(NS.caught) then NS.caught("a search row", r) end
      break
    end
    rows[i] = r
  end
  return rows
end

function Job:step(budget, ms)
  if self.done then return true end
  -- A zone may need a whole creature or quest record in addition to the
  -- usual final clock interval. Keep that headroom while selecting, too.
  local reserve = self.flt and self.flt.zones and 1 or 0
  local limit = min(ms or SV.STEP_MS, max(0, allowance() - reserve))
  local t0 = clock()
  self.steps = self.steps + 1
  SV.stats.steps = SV.stats.steps + 1
  local res, side, qf, ws, o = self.res, self.side, self.res.folded, self.ws, self.o
  local given = tonumber(budget)
  budget = given or SV.SCAN
  -- a newer search of this lane took this job's buffer, or its top-N heaps mid-select, or another search wrote over
  -- the scan this one narrows from while it still reads it: the job starts again from every name (M1-222: only a job
  -- of the same lane takes a buffer or the heaps; the scan narrowed from matters only until this scan is whole)
  local heaps = self.lane.heaps
  if self.stage ~= "rows" and (self.out.owner ~= self
      or (self.stage == "scan" and self.src and (self.src.owner ~= self.srcOwner or not self.src.done))
      or (self.stage ~= "scan" and heaps.owner ~= self)) then
    self.stage = "scan"
    res.hidden, res.notInGame = self.hidden0 or 0, 0
    local typed = res.pre > 0 and res.quests[1] and res.quests[1].id or res.hiddenId
    self.ser = nextSer()
    if typed then self.hid[typed] = self.ser end
    scanFrom(self, false)
    SV.stats.restarts = (SV.stats.restarts or 0) + 1
  end
  -- a filter that needs something built first (the places' level index for a Level key): in slices, within the step
  if self.flt and not self.prepared then
    local SKs = NS.SearchKeys
    local okP, ready = true, true
    if isTable(SKs) and isFn(SKs.prepare) then
      okP, ready = pcall(SKs.prepare, self.flt, function(ahead)
        return clock() - t0 + (ahead or 0) >= min(limit, allowance(true))
      end)
    end
    if not okP or ready then self.prepared = true end
    if not self.prepared or clock() - t0 >= limit then
      self.ms = self.ms + (clock() - t0)
      return false
    end
  end
  if self.context and not contextStep(self, t0, limit) then
    self.ms = self.ms + (clock() - t0)
    return false
  end
  if self.stage == "scan" then
    local out, src = self.out, self.src
    local idx, n = out.idx, out.n
    local sidx = src and src.idx or nil
    local nq, oq, nm, nm2 = self.nq, self.names, world.nm, world.nm2
    local nw, w1 = #ws, ws[1]
    local stop = min(self.total, self.pos + budget - 1)
    local every = self.probe and SV.CHECK_PROBE or SV.CHECK
    local check, cap = self.pos + every, limit
    for p = self.pos, stop do
      if p >= check then                     -- the time cap: the rest waits for the next frame
        if clock() - t0 >= cap then stop = p - 1 break end
        check = p + every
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
      if self.numeric then
        hit = c > nq and world.id[c - nq] == self.numeric
      elseif nw == 1 then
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
      self.lane.last = out
      -- a probe's scan is of no text the player typed: the next letter still narrows from the player's own last scan
      if not self.probe then lastScan = not self.numeric and out or nil end
      SV.stats.scans = SV.stats.scans + 1
      if self.narrowed then SV.stats.narrowed = SV.stats.narrowed + 1 end
      self.stage = "select"
      self.pos = 1
      heaps.owner = self
      -- a group that can keep every candidate (Quests always; every group of a search for all matches) only appends
      local all = out.n + (self.extra and 1 or 0)
      local capAll = self.allMatches and all or SV.MAX
      for g = 1, NGROUP do
        local h = heaps[g]
        h.n, h.flat = 0, (g == 1 and SV.MAX_QUESTS or capAll) >= all
      end
      self.orderGroup, res.sel, self.ord = 1, {}, nil
      self.count = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    end
  elseif self.stage == "select" then
    local out = self.out
    -- The extra candidate passes the same filters and heap limit. Never append it to the shared scan buffer.
    local idx, n = out.idx, out.n + (self.extra and 1 or 0)
    local nq, oq, w = self.nq, self.names, world
    local hid, ser, env, cap = self.hid, self.ser, self.env, self.allMatches and n or SV.MAX
    local count = self.count
    local stop = min(n, self.pos + (given or SV.SELECT) - 1)
    local N = NS.Names
    local mf = isTable(N) and isFn(N.matchFolded) and N.matchFolded or false
    local flt, wide = self.flt, self.wide
    local SKt = flt and NS.SearchKeys and NS.SearchKeys.test or nil
    -- a filter reads records: the clock is looked at more often (SV.CHECK_FILTER), so no step runs long
    local every = flt and SV.CHECK_FILTER or SV.CHECK_RANK
    local check, capMs = self.pos + every, limit
    for p = self.pos, stop do
      if p >= check then
        if clock() - t0 >= capMs then stop = p - 1 break end
        check = p + every
      end
      local c = p <= out.n and idx[p] or self.extra
      local kind, id, f, f2, rk, qside
      if c <= nq then
        local e = oq[c]
        kind, id, f, f2, rk, qside = 1, e.id, e.f, e.fe, e.lv or 0, e.side
      else
        local j = c - nq
        kind, id, f, f2, rk = w.kd[j], w.id[j], w.nm[j], w.nm2[j], w.rk[j]
        if kind == 1 then local e = o.byId[id] qside = e and e.side end
      end
      local take = not w.skip[kind]
      if take and kind == 5 and res.opts and res.opts.redesign then
        take = NS.CompendiumReputation and NS.CompendiumReputation.allowed(id)
      end
      local g = kind
      if kind > 4 and kind ~= SV.KIND.spell and not self.pages then take = false end
      if take and SV.WIKI_KIND_WIDE[GROUP[kind]] then take = SV.pageAvailable(GROUP[kind], id) end
      if take and self.pages and kind == 4 then
        -- Darkspear Islands is stored as a zone but opens a battleground page.
        local page = rk ~= 4 and SV.zonePage(id)
        if page == "dungeon" then g = 9
        elseif page == "battleground" then g, rk = 10, 3
        elseif page == "place" then rk = 0
        else take = false end
      end
      if take and SKt then
        local okT, pass = pcall(SKt, flt, kind, id, rk, f)
        if not (okT and pass) then take = false end
      end
      -- A readable header can hide a bad member. Validate only candidates that
      -- passed the name and filters, before counting or using a result slot.
      -- Check the clock after each decode, even for an unfiltered search.
      if kind == SV.KIND.spell then
        if take then take = NS.WikiClassData.ability(id) ~= nil end
        check = p + 1
      end
      -- a creature no data names (neither the Quests part nor the Compendium part) is not listed: no "npc <id>" row
      if take and kind == 2 and not npcNamed(id) then take = false end
      if take and kind == 1 then
        if hid[id] == ser or not o.byId[id] then take = false
        -- the other faction's quests: left out of Candle's own search (V9); the Compendium's lists both sides, as the
        -- prototype does (its Side key picks one: side:alliance)
        elseif not (SV.OTHER_SIDE or res.includeSide or not (qside and qside ~= side)) then
          hid[id] = ser
          res.hidden = res.hidden + 1
          take = false
        elseif notInGame(id, env) then
          hid[id] = ser
          res.notInGame = res.notInGame + 1
          take = false
        else
          hid[id] = ser   -- a marked name may also be in the packed list
        end
      end
      if take then
        local s = rankOf(f, f2, qf, ws, mf) or 4
        local wt = 0
        if kind == 2 then wt = o.wn[id] and 1 or 0
        elseif kind == 3 then wt = o.wi[id] and 1 or 0 end
        count[g] = count[g] + 1
        local reasons = res.reasons and res.reasons[GROUP[g]]
        if reasons then s = priority(s, reasons[id]) end
        heapPut(heaps[g], kind == 1 and SV.MAX_QUESTS or cap, c, s, wt, rk or 0, f or "", self.suggest and id)
      end
    end
    local looked = stop - self.pos + 1
    if looked > SV.stats.mostScores then SV.stats.mostScores = looked end
    self.pos = stop + 1
    if self.pos > n then self.stage = "order" end
  elseif self.stage == "order" then
    -- Each shown group put in order and copied out (orderGroup), one group after another. A step stops on the clock
    -- (M1-222: it also stopped after 150 heap extractions, so 24,000 matches took about 160 frames, each using a
    -- fraction of its time). A budget given (chat, tests) still bounds the moves a step.
    local left = given or huge
    local st = self.ord or orderReset({}, heaps)
    self.ord = st
    while self.orderGroup <= NGROUP do
      local kind = self.orderGroup
      local h, g = heaps[kind], GROUP[kind]
      if self.pages or kind <= 4 or kind == SV.KIND.spell then
        local out = res.sel[g] or {}
        res.sel[g] = out
        local whole, used = orderGroup(st, h, out, t0, limit, left)
        left = left - used
        if not whole then break end
        local pre = (kind == 1) and res.pre or 0
        res.found[g], res.listed[g] = self.count[kind] + pre, #out + pre
      end
      self.orderGroup = kind + 1
      orderReset(st, heaps)
      if left <= 0 then break end
    end
    if self.orderGroup > NGROUP then self.stage, self.rowGroup, self.ord = "rows", 1, nil end
  elseif self.stage == "rows" then
    -- A single client lookup can spend the entire slice. Resume from the
    -- contiguous prefix, and only publish after all group previews exist.
    while self.rowGroup <= NGROUP do
      local g = GROUP[self.rowGroup]
      local n = res.listed[g] or 0
      if n > 0 and #res[g] < min(n, SV.CAP) then
        local nextRow = #res[g] + 1
        if #SV.rows(res, g, nextRow) < nextRow then self.rowGroup = self.rowGroup + 1 end
        if clock() - t0 >= limit then break end
      else
        self.rowGroup = self.rowGroup + 1
      end
    end
    self.done = self.rowGroup > NGROUP
  end
  self.ms = self.ms + (clock() - t0)
  res.ms = self.ms
  if self.done then
    -- Keep only the verified hits in the result cache. Release the zone
    -- job's other rows and its decoded holder locations after selection.
    if self.flt and self.flt.zones then
      for _, p in ipairs(self.flt.toks) do p.lookup = nil end
    end
    -- A probe (M1-197: the look for other names after a miss) is not the player's search: it is not "the last
    -- search" and takes no place among the 16 kept.
    if not self.probe then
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
  end
  return self.done
end

-- the whole search now (chat, tests)
function SV.query(text, env, opts)
  -- its own lane unless told: a search run whole at once never takes a live job's buffers (M1-222)
  if not (isTable(opts) and opts.lane) then
    local o2 = { lane = "query" }
    if isTable(opts) then for k, v in pairs(opts) do o2[k] = v end end
    opts = o2
  end
  local job = SV.start(text, env, opts)
  local guard = 0
  -- a step still stops at SV.STEP_MS: a filtered search over every name takes a few hundred of them
  while not job:step(1e9) and guard < 100000 do guard = guard + 1 end
  return job.res
end

-- Keep a group together. Its strongest hit decides which heading comes first, with the normal order on a tie.
function SV.suggestGroups(res, groups)
  local ordered, ranks, exactOnly, lastExact = {}, {}, {}
  for i, g in ipairs(groups) do
    local r = res[g.key] and res[g.key][1]
    local priority = 3
    if r and r.score and r.score <= 0 then
      priority = 0
      -- Exact groups keep their normal relative order. Only the last can include partial names
      -- without putting a partial before another group's exact name (e.g. creature and item Jade).
      if lastExact then exactOnly[lastExact] = true end
      lastExact = g.key
    elseif r and r.reason then priority = g.key == "quests" and 1 or 2 end
    ordered[i], ranks[g] = g, priority * #groups + i
  end
  table.sort(ordered, function(a, b) return ranks[a] < ranks[b] end)
  return ordered, exactOnly
end

function SV.total(res)
  local f = isTable(res) and res.found or {}
  local n = 0
  -- Compendium results can also contain recipes, talents, trainers and bosses.
  for _, count in pairs(f) do n = n + (tonumber(count) or 0) end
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

-- What a person does for quests: "gives 3, takes 2, part of 1, drops for 1" ("no quests recorded")
function SV.roleText(p)
  local parts = {}
  local g, t, o = #list(p.starts), #list(p.ends), #list(p.objective)
  if g > 0 then parts[#parts + 1] = "gives " .. g end
  if t > 0 then parts[#parts + 1] = "takes " .. t end
  if o > 0 then parts[#parts + 1] = "part of " .. o end
  local dr = #list(p.drops)
  if dr > 0 then parts[#parts + 1] = "drops for " .. dr end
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
      .. (chance and (", " .. chance) or "") .. SEP .. where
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

-- ================================================================================================================
-- A SEARCH THAT FOUND NOTHING (M1-197; notes/searchview.md "M1-197")
-- ================================================================================================================
-- This view's lines (SV.lines) and the suggestions' (HubSuggest.lines) say a miss with the SAME lines:
-- SV.missLines(res, env). What a miss can offer is looked for after the search, by a job of its own stepped a slice
-- a frame like the search (SV.fixStart, fix:step), dropped when the player types on:
--   * narrowed by the Type, zone or level menu: how many matches there are without them ("Clear filters");
--   * typed filters: how many the words alone find ("Remove filters");
--   * else other names, each SEARCHED FOR, the same way as the text typed, before it is offered (one that finds
--     nothing is never offered):
--       - what a crafting action makes and its profession (the Crafts part: Smelt Copper makes Copper Bar);
--       - the item or the creature that has the number typed, when no quest has it;
--       - a place by the name players type for it (SV.NICK, hand-written) or by its initials (WC);
--       - a close spelling of the words typed: every name of the index read once; a word of SV.FIX_MIN letters or
--         more may be one slip away (a letter added, dropped, changed, two neighbours swapped), two slips from
--         SV.FIX_FAR letters; its first letter is kept. Only the closest spellings that find something are offered,
--         the one that finds most first.
-- Only names of the index are read, so a name left out of it (closed content, junk) is never offered. The text typed
-- is never changed here: a name offered is a line the player presses. What was found is kept with the result
-- (res.miss), so the same miss asked again says it at once.
SV.FIX_MAX = 3        -- names offered at most
SV.FIX_TRY = 6        -- candidates searched for at most, to find them
SV.FIX_CANDS = 48     -- close spellings kept at most while the names are read
SV.FIX_MIN = 4        -- letters a word needs before a close spelling is looked for
SV.FIX_FAR = 8        -- from this many letters two slips are allowed, else one
SV.FIX_CHECK = 32     -- names read between two looks at the clock
SV.FIX_MARGIN = 1     -- ms of a step's time kept back: a step of the look aims at SV.STEP_MS - 0.25 - 1 (2.75)
SV.FIX_SLACK = 0.5    -- the names are read until this long before that: the last ones end after the clock was read,
                      -- and the collector takes its turn now and then (measured: a step of names up to 0.4 ms late)
SV.FIX_OVER = 0.5     -- a probe's step is given the time left less this: it ends after its time by what it does
                      -- between two looks at the clock (measured 0.18 ms at most without a zone menu)
SV.FIX_ZONE = 1       -- and less this too when a zone menu narrows the probe: one record's places are read whole
                      -- (Job:step keeps the same back for it). There the 2.75 is measured, not a rule: see Fix:step
SV.FIX_PROBE = 0.5    -- ms a probe's step is given at least: with less to give, the look waits for the next frame

-- The words. Two sets behind one constant (the review's ruling, 2026-12-16): "mockup" is the chosen mock-up's own
-- wording (docs/work/wiki-and-search-redesign/prototype/search.html, blank() and notes()), the default; "plain" is
-- the builder's (it names the text typed). Where the mock-up has no words (waiting, typed filters) both say ours.
-- unit: what the menus' count is counted in. names: the menus' choices on a line of their own.
SV.MISS_WORDS = "mockup"
SV.MISS_SETS = {
  mockup = {
    looking = "Looking for other names ...",
    lookingNumber = "Looking for an item or a creature with that number ...",
    short = "Keep typing", shortHelp = "Enter at least three letters or a quest number.",
    shortOffer = "Type three letters or more",
    shortAlt = "Try this name from the list.", shortAlts = "Try a name from the list.",
    none = "No matches", noneHelp = "Try a shorter name or a quest number.",
    typo = "No exact spelling found",
    alt = "Try this name from the list.", alts = "Try a name from the list.",
    craftTitle = "Crafting action", craft = "Look up its product or the profession.",
    number = "No matching quest number",
    numberHelp = "Numbers search quests. Try an item or creature by name.",
    numberAlt = "Try this %s by name.", numberAlts = "Try one of these by name.",
    other = "No other matches",
    otherSide = "Use the option above to include the other faction.",
    otherSettings = "Turn on the quest option in Settings or search by quest number.",
    filtered = "No matches with these filters", names = false,
    counting = "Counting the matches without them ...",
    before = "%s before narrowing.", unit = { "result", "results" },
    clear = "Clear filters",
    plain = "%s without the typed filters.", plainClear = "Remove filters",
    typedHelp = "Take a filter away, or give one a second value (kind:item,recipe) to widen it.",
    noItems = "Item names are not installed, so items were not searched.",
    noQuests = "Quest and creature names are not installed, so they were not searched.",
  },
  plain = {
    looking = "Looking for other names ...",
    lookingNumber = "Looking for an item or a creature with that number ...",
    short = "Type %d letters or more, or a quest's number.", shortHelp = false,
    shortOffer = "Type %d letters or more, or a quest's number.",
    shortAlt = "Or try this name:", shortAlts = "Or try one of these names:",
    none = "No matches for \"%s\"", noneHelp = "Try a shorter name, or a quest's number.",
    typo = "No matches for \"%s\"",
    alt = "Try this name:", alts = "Try one of these names:",
    craftTitle = "No matches for \"%s\"", craft = "It is a crafting action. Look up what it makes or its profession:",
    number = "No quest has the number %s",
    numberHelp = "Numbers search quests. Try an item or a creature by name.",
    numberAlt = "Try this %s by name:", numberAlts = "Try one of these by name:",
    other = "No other matches",
    otherSide = "Use the line above to include the other faction.",
    otherSettings = "Turn on the quest option in Settings, or search by the quest's number.",
    filtered = "No matches with these filters", names = true,
    counting = "Counting the matches without them ...",
    before = "%s before narrowing.", unit = { "match", "matches" },
    clear = "Clear filters",
    plain = "%s without the typed filters.", plainClear = "Remove typed filters",
    typedHelp = "Take a filter away, or give one a second value (kind:item,recipe) to widen it.",
    noItems = "Item names are not installed, so items were not searched.",
    noQuests = "Quest and creature names are not installed, so they were not searched.",
  },
}
local function missWords() return SV.MISS_SETS[SV.MISS_WORDS] or SV.MISS_SETS.mockup end
-- SV.MISS.<key>: the word of the set in use (read through, so a test or a picture that changes SV.MISS_WORDS sees it)
SV.MISS = setmetatable({}, { __index = function(_, k) return missWords()[k] end })

-- The names players really type for a place, by the place's key in the index (HAND-WRITTEN, 2026-12-16: common
-- player usage, no data source; the keys are the shipped zone and instance keys). A key the index does not hold
-- offers nothing, and each place is searched for before it is offered, like any other name: nothing here can offer
-- what does not open. Names a plain search already finds by its letters (Strat, Scholo, Org, Darn, Ony, Naxx,
-- Gnomer, Mara, Ulda) need no line. Two places of one nickname are both offered, in this order.
SV.NICK = {
  wc = { "m279" }, rfc = { "m213" }, rfk = { "m301" }, rfd = { "m300" }, sfk = { "m310" }, brd = { "m242" },
  brs = { "m253" }, lbrs = { "m253" }, ubrs = { "m253" }, dm = { "m234", "m291" }, vc = { "m291" },
  zf = { "m219" }, st = { "m220" }, sm = { "m302" }, stocks = { "m225" },
  sw = { "m1453" }, og = { "m1454" }, ["if"] = { "m1455" }, tb = { "m1456" }, uc = { "m1458" },
  mc = { "m232" }, bwl = { "m287" }, zg = { "m233" }, aq = { "m247", "m320" },
  stv = { "m1434" }, wpl = { "m1422" }, epl = { "m1423" },
}

local abs, gmatch = math.abs, string.gmatch
local function strip(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
-- a text that is digits and nothing else, as a number (a quest's number is typed that way; "1e5" and "0x10" are words)
local function digits(s) s = strip(s) return find(s, "^%d+$") and tonumber(s) or nil end

-- How far two short words are apart: a letter added, dropped or changed, or two neighbours swapped, each one slip.
-- -> the number of slips when it is `most` or fewer, else nil. Three rows, reused.
local rowA, rowB, rowC = {}, {}, {}
local function slips(a, b, most)
  local la, lb = #a, #b
  if abs(la - lb) > most then return nil end
  local prev2, prev, cur = rowA, rowB, rowC
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    cur[0] = i
    local ai, low = byte(a, i), i
    for j = 1, lb do
      local bj = byte(b, j)
      local v = prev[j - 1] + ((ai == bj) and 0 or 1)
      local x = prev[j] + 1
      if x < v then v = x end
      x = cur[j - 1] + 1
      if x < v then v = x end
      if i > 1 and j > 1 and ai == byte(b, j - 1) and byte(a, i - 1) == bj then
        x = prev2[j - 2] + 1
        if x < v then v = x end
      end
      cur[j] = v
      if v < low then low = v end
    end
    if low > most then return nil end
    prev2, prev, cur = prev, cur, prev2
  end
  local d = prev[lb]
  return d <= most and d or nil
end
SV.slips = slips

-- the words typed, each with what a close spelling of it may look like (nil for a word too short to correct, or
-- one that does not start with a letter or a digit)
local function fixWords(qf)
  local out = {}
  for w in gmatch(qf, "%S+") do
    local t = { w = w }
    local c = sub(w, 1, 1)
    if #w >= SV.FIX_MIN and find(c, "^%w$") then
      t.most = #w >= SV.FIX_FAR and 2 or 1
      t.lo, t.hi = #w - t.most, #w + t.most
      t.pat = "%f[%w']" .. c .. "[%w']*"            -- a word of the name that starts with the same letter
      t.b2, t.b3 = byte(w, 2), byte(w, 3)
    end
    out[#out + 1] = t
  end
  return out
end

-- Is the name f the words typed with a slip or two? Every word typed must be in the name as it is, or be close to
-- one of the name's words. -> slips (1 or more), the words typed with each slip put right, and how many letters
-- were only DROPPED from what was typed to get there (a word shorter than the one typed by exactly its slips: the
-- review's "bpar" read as "bar") | nil
local nearBuf = {}
local function nearName(f, tw, n)
  local total, dropped = 0, 0
  for i = 1, n do
    local t = tw[i]
    if find(f, t.w, 1, true) then
      nearBuf[i] = t.w
    else
      if not t.pat then return nil end
      local best, bestD
      local pos = 1
      while true do
        local a, b = find(f, t.pat, pos)
        if not a then break end
        local len = b - a + 1
        if len >= t.lo and len <= t.hi then
          -- one slip past the first letter leaves the second or the third letter where it was, or one place off
          local c2, c3 = byte(f, a + 1), byte(f, a + 2)
          if c2 == t.b2 or c2 == t.b3 or c3 == t.b2 or c3 == t.b3 then
            local cand = sub(f, a, b)
            local d = slips(t.w, cand, t.most)
            if d and d > 0 and (not bestD or d < bestD) then best, bestD = cand, d end
          end
        end
        pos = b + 1
      end
      if not best then return nil end
      nearBuf[i] = best
      total = total + bestD
      if #t.w - #best == bestD then dropped = dropped + bestD end
    end
  end
  if total == 0 then return nil end
  return total, table.concat(nearBuf, " ", 1, n), dropped
end
SV.nearName = function(f, qf) local tw = fixWords(qf) return nearName(f, tw, #tw) end

-- A place by its initials: "wc" is Wailing Caverns, "zf" Zul'Farrak, "ol" Onyxia's Lair. Two initials at least; a
-- leading "the" is not counted, "of" and "the" are counted or not.
local SMALL = { the = true, of = true, ["and"] = true }
local function initialsOf(f, pat, skipSmall)
  local out, n = "", 0
  for wd in gmatch(f, pat) do
    if not ((skipSmall and SMALL[wd]) or (n == 0 and wd == "the")) then
      out = out .. sub(wd, 1, 1)
      n = n + 1
    end
  end
  return n >= 2 and out or nil
end
local function abbreviates(q, f)
  return q == initialsOf(f, "%S+", false) or q == initialsOf(f, "%S+", true)
    or q == initialsOf(f, "%w+", false) or q == initialsOf(f, "%w+", true)
end
SV.abbreviates = abbreviates

-- The places of the index by their initials, and by their key: made once per index from its zones (w.zl, about a
-- hundred), kept with it. A category of quests ("Seasonal") is no place.
local function placeMaps(w)
  if w.abbr then return w.abbr, w.zoneAt end
  local by, at = {}, {}
  local function put(ini, p)
    if not ini or #ini > 5 then return end
    local l = by[ini]
    if not l then l = {} by[ini] = l end
    for i = 1, #l do if l[i] == p then return end end
    l[#l + 1] = p
  end
  for _, p in ipairs(w.zl or NONE) do
    local key = w.id[p]
    local z = Z(key)
    local kind = z and z.kind or "zone"
    at[key] = p
    if kind ~= "category" then
      for _, f in ipairs({ w.nm[p], w.nm2[p] or false }) do
        if f then
          put(initialsOf(f, "%S+", false), p) put(initialsOf(f, "%S+", true), p)
          put(initialsOf(f, "%w+", false), p) put(initialsOf(f, "%w+", true), p)
        end
      end
    end
  end
  w.abbr, w.zoneAt = by, at
  return by, at
end

-- The places a short text can mean, best first -> { positions in the index }: the hand-written names (SV.NICK) in
-- their order, then the places with those initials, dungeons, raids and battlegrounds before zones (two places can
-- share initials: both are offered). Letters only, 2 to 5 of them.
local function placesFor(w, qf)
  local out = {}
  if not (w and w.ready and #qf >= 2 and #qf <= 6 and find(qf, "^%a+$")) then return out end
  local by, at = placeMaps(w)
  local seen = {}
  for _, key in ipairs(SV.NICK[qf] or NONE) do
    local p = at[key]
    if p and not seen[p] then seen[p] = true out[#out + 1] = p end
  end
  local l = by[qf]
  if l then
    for pass = 1, 2 do
      for _, p in ipairs(l) do
        local z = Z(w.id[p])
        local instance = z and z.kind and z.kind ~= "zone" or false
        if not seen[p] and (pass == 1) == (instance and true or false) then seen[p] = true out[#out + 1] = p end
      end
    end
  end
  return out
end

-- Can a text too short to search still be answered? Only by a place's nickname or initials (the mock-up's "WC"): no
-- search runs for it. Before the index is built only the hand-written names can say so.
function SV.shortOffer(text)
  local qf = SV.fold(strip(text))
  if #qf < 2 or #qf >= SV.MIN or not find(qf, "^%a+$") then return false end
  if world and world.ready then return #placesFor(world, qf) > 0 end
  return SV.NICK[qf] ~= nil
end
-- the names of those places, as the index folds them (tests)
function SV.placeNames(text)
  local out, w = {}, world
  for _, p in ipairs(placesFor(w, SV.fold(strip(text)))) do out[#out + 1] = w.nm[p] end
  return out
end

-- the name of an entry of the index as the data spells it (a candidate is offered in that spelling)
local function properName(kind, id, env)
  if kind == 4 then return zoneName(id, env) end
  if kind == 3 then
    local rec, full = itemRecords(id)
    return (rec and rec.name) or (full and full.name) or nil
  end
  if kind == 2 then return creatureName(id) end
  if kind == 1 then local q = Q(id, env and env.side) return q and q.name or nil end
  local g = GROUP[kind]
  if g and SV.WIKI_KIND_WIDE[g] then return SV.pageName(g, id) end
  return nil
end

-- Does this result want the look for other names? Not while there is something else to say (matches, quests left
-- out, an index being built), not once it was looked for (res.miss), and for a text too short to search only when
-- it is a number or a place's short name (nothing else can answer it).
function SV.fixWanted(res)
  if not isTable(res) or res.miss or res.empty or res.building or res.failed then return false end
  -- the whole index, this side's quests too: a name tried while they are still read would find nothing
  if not SV.ready(res.side) then return false end
  if res.short then return digits(res.text) ~= nil or SV.shortOffer(res.text) end
  if not (isTable(res.found) and isTable(res.src) and res.src.w == world) then return false end
  if SV.total(res) > 0 or (res.hidden or 0) > 0 or (res.notInGame or 0) > 0 then return false end
  return true
end

local Fix = {}
Fix.__index = Fix
-- which kind of offer comes first; within a kind the order they were found in, but close spellings by their slips
local WHY_ORDER = { product = 1, profession = 2, item = 3, creature = 3, place = 4, spelling = 5 }
local function better(a, b)
  local wa, wb = WHY_ORDER[a.why] or 9, WHY_ORDER[b.why] or 9
  if wa ~= wb then return wa < wb end
  if a.why ~= "spelling" then return a.seq < b.seq end
  if a.d ~= b.d then return a.d < b.d end
  if a.drop ~= b.drop then return a.drop < b.drop end
  if a.n ~= b.n then return a.n > b.n end
  return a.text < b.text
end
local function byCount(a, b)
  if a.count ~= b.count then return a.count > b.count end
  return a.text < b.text
end

-- The options of a probe: the search as it was asked (the same pages, sides and menu choices), in the look's own
-- lane, kept out of the results kept. `bare`: without the Type, zone and level menus.
local function probeOpts(fix, bare)
  local o, src = { lane = fix.lane, probe = true }, fix.res.opts
  if src then
    o.pages, o.wide, o.fromBook, o.includeSide, o.suggest = src.pages, src.wide, src.fromBook, src.includeSide, src.suggest
    o.redesign = src.redesign
    if not bare then o.scope, o.filters = src.scope, src.filters end
  end
  return o
end

-- laneName: the caller's own ("main" for this view, "suggest" for the list): two looks live at once never share a
-- lane, so neither takes the other's buffers (M1-222).
function SV.fixStart(res, env, laneName)
  local fix = setmetatable({ res = res, env = isTable(env) and env or {}, lane = "fix-" .. tostring(laneName or "main"),
    w = world, out = { alts = {} }, cands = {}, list = {}, close = 0, done = false, steps = 0, at = 1, pos = 1,
    seq = 0, tried = 0, spelt = {}, bound = 0, turns = 0 }, Fix)
  -- a zone chosen in the results' menu narrows the probes too (Fix:search keeps more time back for them)
  fix.zoned = isTable(res.opts) and isTable(res.opts.filters) and res.opts.filters.zone ~= nil
  local words = strip(res.words or res.text)
  fix.qf = res.folded or SV.fold(words)
  fix.names = isTable(res.src) and res.src.names or nil
  fix.nq = fix.names and res.src.nq or 0
  local queue = {}
  if not res.short then
    if res.scope or res.menu then queue[#queue + 1] = "before" end
    if res.toks and not res.phrase and words ~= "" then queue[#queue + 1] = "plain" end
  end
  if not res.toks then
    fix.num = digits(words)
    if fix.num then
      queue[#queue + 1] = "scan"
    else
      fix.tw = fixWords(fix.qf)
      if not res.short then
        for _, t in ipairs(fix.tw) do if t.pat then fix.spell = true end end
        if fix.qf ~= "" then queue[#queue + 1] = "crafts" end
      end
      queue[#queue + 1] = "places"
      if fix.spell then queue[#queue + 1] = "scan" end
    end
    queue[#queue + 1] = "verify"
  end
  fix.queue = queue
  SV.stats.fixes = (SV.stats.fixes or 0) + 1
  return fix
end

function Fix:finish()
  self.done, self.job = true, nil
  self.out.done = true
  self.res.miss = self.out
  return true
end

-- drop: letters only dropped from what was typed (spellings). A spelling two dropped letters away is never kept:
-- typing two letters too many is not a slip anyone makes (the review's "Nefarain" read as "Nefara").
function Fix:add(text, d, kind, id, why, whole, drop)
  if type(text) ~= "string" or text == "" or text == self.qf then return end
  drop = drop or 0
  if why == "spelling" and drop >= 2 then return end
  local c = self.cands[text]
  if not c then
    if why == "spelling" then
      if self.close >= SV.FIX_CANDS then return end
      self.close = self.close + 1
    end
    self.seq = self.seq + 1
    c = { text = text, d = d, n = 0, why = why, seq = self.seq, drop = drop }
    self.cands[text] = c
    self.list[#self.list + 1] = c
  end
  c.n = c.n + 1
  if d < c.d then c.d, c.drop = d, drop end
  if (WHY_ORDER[why] or 9) < (WHY_ORDER[c.why] or 9) then c.why = why end
  if whole and not c.kind then c.kind, c.id = kind, id end     -- an entry whose whole name it is: offered in its spelling
end

-- A probe search stepped inside this step's time: -> its result when whole, nil when the time is up. A probe's own
-- step looks at the clock in its own rhythm and ends a little after the time it was given, so it is given the time
-- left to this step's bound LESS SV.FIX_OVER (review R2-3; and less SV.FIX_ZONE under a zone menu), and none is
-- stepped with under SV.FIX_PROBE to give. Only a step that has done nothing yet gives one turn regardless: the
-- look can never stand still.
function Fix:search(text, bare, t0)
  local job = self.job
  local room = self.bound - SV.FIX_OVER - ((self.zoned and not bare) and SV.FIX_ZONE or 0)
  while true do
    local give = room - (clock() - t0)
    if give < SV.FIX_PROBE then
      if self.turns > 0 then return nil end
      give = SV.FIX_PROBE
    end
    if not job then
      job = SV.start(text, self.env, probeOpts(self, bare))
      self.job = job
    end
    if job.done then break end
    self.turns = self.turns + 1
    job:step(nil, give)
    if job.done then break end
  end
  local res = job.res
  if res.opts and res.opts.redesign and NS.CompendiumSearch then
    -- A correction and "before narrowing" must count the same groups as
    -- the page they open. A wider probe may still need its own index slices.
    if self.turns > 0 then return nil end
    self.turns = self.turns + 1
    if NS.CompendiumSearch.prepare(res) then return nil end
    res = NS.CompendiumSearch.results(res, true)
  end
  self.job = nil
  return res
end

function Fix:before(t0)
  local r = self:search(self.res.text, true, t0)
  if not r then return false end
  self.out.before = SV.total(r)
  -- Two-letter place initials can have unrelated matches in other scopes.
  -- Still verify the place in this scope before suggesting a filter reset.
  if self.out.before > 0 and not (r.opts and r.opts.redesign and SV.shortOffer(r.text)) then self:finish() end
  return true
end

function Fix:plain(t0)
  local words = strip(self.res.words)
  local r = self:search(words, false, t0)
  if not r then return false end
  self.out.plain, self.out.words = SV.total(r), words
  return true
end

-- a place by the name players type for it, or by its initials (no name is read: the index's own small table).
-- Letters that are a place's short name are not read as a misspelling too ("lbrs" is Blackrock Spire, not "Lars").
function Fix:places()
  local w = self.w
  for _, p in ipairs(placesFor(w, self.qf)) do
    self:add(w.nm[p], 0, 4, w.id[p], "place", true)
    self.placed = true
  end
  return true
end

-- every name of the index read once: a close spelling, or the entry that has the number typed
function Fix:scan(t0, limit)
  local w, tw, num = self.w, self.tw, self.num
  if self.placed and not num then return true end
  self.turns = self.turns + 1
  local n = tw and #tw or 0
  local nq, oq = self.nq, self.names
  local total = nq + w.n
  local check = self.pos + SV.FIX_CHECK
  for p = self.pos, total do
    if p >= check then
      if clock() - t0 >= limit then self.pos = p return false end
      check = p + SV.FIX_CHECK
    end
    local f, f2, kind, id
    if p <= nq then
      local e = oq[p]
      f, f2, kind, id = e.f, e.fe, 1, e.id
    else
      local j = p - nq
      f, f2, kind, id = w.nm[j], w.nm2[j], w.kd[j], w.id[j]
    end
    if f and not w.skip[kind] then
      if num then
        if id == num and (kind == 3 or kind == 2) then self:add(f, 0, kind, id, kind == 3 and "item" or "creature", true) end
      else
        local d, fixed, drop = nearName(f, tw, n)
        local whole = d and fixed == f
        if not d and f2 then
          d, fixed, drop = nearName(f2, tw, n)
          whole = d and fixed == f2
        end
        if d then self:add(fixed, d, kind, id, "spelling", whole, drop) end
      end
    end
  end
  self.pos = total + 1
  return true
end

-- a crafting action of that very name (the Crafts part's spells, their names read first; nothing decoded but the
-- one recipe found): what it makes, and its profession when that has a page
function Fix:crafts(t0, limit)
  if self.craftT == nil then self.craftT = rawTable("crafts", "spell") or false end
  local t, K = self.craftT, kdb()
  local okC, C = false, nil
  if t and K and isFn(K.part) then okC, C = pcall(K.part, "Crafts") end
  if not (t and okC and isTable(C) and isFn(C.recipe)) then return true end
  self.turns = self.turns + 1
  local qf, read = self.qf, 0
  local k, v = self.craftK, nil
  while true do
    k, v = next(t, k)
    if k == nil then break end
    read = read + 1
    if type(v) == "string" then
      local a, b, len = find(v, "^%[(%d+)'")
      len = a and tonumber(len) or nil
      if len == #qf then
        local name = sub(v, b + 1, b + len)
        if SV.fold(name) == qf then
          local okR, r = pcall(C.recipe, k)
          if okR and isTable(r) then
            self.out.craft = name
            local item = tonumber(r.item)
            local rec, full = nil, nil
            if item then rec, full = itemRecords(item) end
            local made = (rec and rec.name) or (full and full.name)
            if type(made) == "string" then self:add(SV.fold(made), 0, 3, item, "product", true) end
            local line = tonumber(r.skill_line)
            if self.res.pages and line and SV.pageAvailable("profs", line) then
              self:add(SV.fold(SV.pageName("profs", line)), 0, 8, line, "profession", true)
            end
          end
        end
      end
    end
    if read % 32 == 0 and clock() - t0 >= limit then self.craftK = k return false end
  end
  return true
end

-- The candidates searched for, best first, SV.FIX_TRY of them at most. Close spellings: only the closest that find
-- something (once one a slip away finds something, none two slips away is tried), then the one that finds most
-- first, and one that only drops a letter from what was typed goes when another does not ("bpar": Bear and Boar,
-- not Bar).
function Fix:verify(t0, limit)
  if not self.sorted then
    table.sort(self.list, better)
    self.sorted, self.vi = true, 1
  end
  local out, spelt = self.out, self.spelt
  while self.vi <= #self.list and self.tried < SV.FIX_TRY do
    local c = self.list[self.vi]
    local spelling = c.why == "spelling"
    if spelling and self.tier and c.d > self.tier then break end
    if not spelling and #out.alts >= SV.FIX_MAX then break end
    if not c.query then
      local label = c.kind and properName(c.kind, c.id, self.env) or nil
      -- a spelling put right word by word has no entry to take its capitals from: each word gets one
      c.query = (type(label) == "string" and SV.fold(label) == c.text) and label
        or (c.text:gsub("(%S)(%S*)", function(a, b) return string.upper(a) .. b end))
    end
    local r = self:search(c.query, false, t0)
    if not r then return false end
    local n = SV.total(r)
    -- a place is offered only where the Type chosen can open a place of that name: its search must find a place
    -- (under Items "Scarlet Monastery" finds things, none of them the place: no offer; review R2-6)
    if c.why == "place" then
      local f = isTable(r.found) and r.found or NONE
      if (tonumber(f.zones) or 0) + (tonumber(f.dungeons) or 0) + (tonumber(f.bgs) or 0) == 0 then n = 0 end
    end
    self.tried = self.tried + 1
    if n > 0 then
      local alt = { query = c.query, text = c.query, count = n, why = c.why, kind = c.kind, id = c.id, drop = c.drop }
      if spelling then
        self.tier = self.tier or c.d
        spelt[#spelt + 1] = alt
      else
        out.alts[#out.alts + 1] = alt
      end
    end
    self.vi = self.vi + 1
  end
  local whole = false
  for _, a in ipairs(spelt) do if a.drop == 0 then whole = true end end
  table.sort(spelt, byCount)
  for _, a in ipairs(spelt) do
    if #out.alts < SV.FIX_MAX and not (whole and a.drop > 0) then out.alts[#out.alts + 1] = a end
  end
  return true
end

-- One bounded piece of the look (ms: this step's time, SV.STEP_MS at most) -> done. A step is to end within that
-- time less SV.FIX_MARGIN (2.75 ms of the 4). What makes it so: the names are read until SV.FIX_SLACK before it (32
-- names between two looks at the clock), and a probe is given the time left less SV.FIX_OVER (Fix:search) and looks
-- at the clock every SV.CHECK_PROBE names. The arithmetic is pinned on a stand-in clock (searchmiss_mock.lua part
-- 8); that a probe's step ends within SV.FIX_OVER of its time is measured, not a rule. Under a zone menu less holds:
-- a probe narrowed by a zone reads one creature's or quest's places whole between two looks at the clock, as the
-- player's own search there does, and such a step was measured up to 2.5 ms past its time. SV.FIX_ZONE keeps 1 ms
-- more back for it: there the 2.75 held in every measurement of the look (2.32 ms the longest), and by arithmetic a
-- step stays inside the frame's SV.STEP_MS. All of it bounds the look's own work: a turn of the garbage collector
-- that lands inside a step comes on top, as for any step of any search (notes/searchview.md "Cost, and what the
-- bound is"). An index built again since ends the look with nothing found: the search itself is run again by its
-- view.
function Fix:step(ms)
  if self.done then return true end
  self.steps = self.steps + 1
  local t0 = clock()
  local bound = max(0.75, min(tonumber(ms) or SV.STEP_MS, allowance()) - SV.FIX_MARGIN)
  local limit = bound - SV.FIX_SLACK
  self.bound, self.turns = bound, 0
  if world ~= self.w or not SV.ready(self.res.side) then return self:finish() end
  while true do
    local stage = self.queue[self.at]
    if not stage then return self:finish() end
    local whole = self[stage](self, t0, limit)
    if self.done then return true end
    if not whole then return false end
    self.at = self.at + 1
    if clock() - t0 >= limit then return false end
  end
end

-- the whole look now (chat, tests)
function SV.fixNow(res, env, laneName)
  if not SV.fixWanted(res) then return res and res.miss or nil end
  local fix = SV.fixStart(res, env, laneName or "query")
  local guard = 0
  while not fix:step() and guard < 100000 do guard = guard + 1 end
  return res.miss
end

-- The lines of a result that found nothing (or of a text too short to search) -> lines, each with miss = true:
--   { kind = "miss", text, title = true }                 the heading
--   { kind = "note", text, dim = true }                   the help under it
--   { kind = "alt", action = "alt", query, text, right }  a name offered, and how many it finds
--   { kind = "note", action, text, link = true [, query] } "Clear filters", "Remove filters"
-- action: "alt" (search for l.query), "filters.clear" (the Type, zone and level menus back to all), "typed.clear"
-- (search for l.query: the words without the typed filters), and SV.visibilityLines' own ("side", "list.notInGame").
-- While the look for other names runs, a line says so; the lines are made again when it ends.
function SV.missLines(res, env)
  local W, out = missWords(), {}
  local m = isTable(res.miss) and res.miss or nil
  local pending = not m and SV.fixWanted(res)
  local typed = tostring(res.text or "")
  local a = m and m.alts or NONE
  local function head(text) out[#out + 1] = { kind = "miss", text = text, title = true, miss = true } end
  local function help(text) out[#out + 1] = { kind = "note", text = text, dim = true, miss = true } end
  local function act(action, text, query)
    out[#out + 1] = { kind = "note", text = text, action = action, query = query, link = true, miss = true }
  end
  local function offers()
    for _, alt in ipairs(a) do
      out[#out + 1] = { kind = "alt", action = "alt", id = alt.query, query = alt.query, text = alt.text,
        right = plural(alt.count, "match", "matches"), miss = true }
    end
  end
  local function count(n) return plural(n, W.unit[1], W.unit[2]) end
  local function numbered()
    head(W.number:format(typed))
    if pending then help(W.lookingNumber)
    elseif #a == 0 then help(W.numberHelp)
    else
      help(#a == 1 and W.numberAlt:format(a[1].why == "creature" and "creature" or "item") or W.numberAlts)
      offers()
    end
  end
  if res.short then
    if digits(typed) then numbered() return out end
    if pending then
      head(W.shortOffer:format(SV.MIN))
      help(W.looking)
    elseif #a > 0 then
      head(W.shortOffer:format(SV.MIN))
      help(#a == 1 and W.shortAlt or W.shortAlts)
      offers()
    else
      head(W.short:format(SV.MIN))
      if W.shortHelp then help(W.shortHelp) end
    end
    return out
  end
  -- quests left out come first, with the way to see them
  if (res.hidden or 0) > 0 or (res.notInGame or 0) > 0 then
    SV.visibilityLines(out, res)
    head(W.other)
    if (res.notInGame or 0) > 0 then help(W.otherSettings) else help(W.otherSide) end
    return out
  end
  -- narrowed by a menu: how many matches without them, and the way back
  local narrowed = res.scope ~= nil or res.menu
  if narrowed and #a == 0 and not (m and m.before == 0) then
    head(W.filtered)
    if W.names then
      local SKs = NS.SearchKeys
      local said = isTable(SKs) and isFn(SKs.narrowText) and SKs.narrowText(res.scope, res.opts and res.opts.filters) or ""
      if said ~= "" then out[#out + 1] = { kind = "note", text = said, miss = true } end
    end
    if pending then help(W.counting)
    elseif m and m.before then help(W.before:format(count(m.before))) end
    if not pending then act("filters.clear", W.clear) end
    return out
  end
  if res.toks then
    head(W.filtered)
    if pending then help(W.counting)
    elseif m and (m.plain or 0) > 0 then
      help(W.plain:format(count(m.plain)))
      act("typed.clear", W.plainClear, m.words)
    else
      help(W.typedHelp)
    end
    return out
  end
  if digits(res.words or typed) then
    numbered()
  elseif pending then
    head(W.none:format(typed))
    help(W.looking)
  elseif #a == 0 then
    head(W.none:format(typed))
    help(W.noneHelp)
  elseif m.craft then
    head(W.craftTitle:format(typed))
    help(W.craft)
    offers()
  else
    head(W.typo:format(typed))
    help(#a == 1 and W.alt or W.alts)
    offers()
  end
  -- a kind of name that is not installed was not searched
  local skip = isTable(res.src) and isTable(res.src.w) and res.src.w.skip or nil
  if skip and skip[3] then help(W.noItems) end
  if skip and skip[1] then help(W.noQuests) end
  SV.visibilityLines(out, res)
  return out
end

-- ---------------------------------------------------------------- chat (/candle find <text>)
local function plainText(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
SV.plainText = plainText

local function notYet(n)
  return plural(n, "quest", "quests") .. " left out. Not in the game yet.  Settings"
end
SV.notYetText = notYet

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
    if (res.notInGame or 0) > 0 then out[#out + 1] = notYet(res.notInGame) end
    return out
  end
  out[1] = "Search \"" .. tostring(res.text) .. "\": " .. plural(f.quests, "quest", "quests") .. ", "
    .. plural(f.people, "creature or person", "creatures and people") .. ", " .. plural(f.items, "item", "items") .. ", "
    .. plural(f.zones, "zone", "zones") .. (res.hidden > 0 and (" (" .. plural(res.hidden, "quest", "quests")
      .. " of the other faction left out)") or "")
  if (res.notInGame or 0) > 0 then out[#out + 1] = notYet(res.notInGame) end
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
  { key = "items", title = "Items" }, { key = "zones", title = "Zones" }, { key = "spells", title = "Spells" } }
SV.HEADS = HEADS
-- the Compendium's search (M1-050): the prototype's groups, in its order (search.js KORDER and PLURAL; recipes stay
-- with the items, objects are not searched)
local HEADS_WIDE = { { key = "people", title = "NPCs and monsters" }, { key = "items", title = "Items and gear" },
  { key = "quests", title = "Quests" }, { key = "zones", title = "Places" }, { key = "dungeons", title = "Dungeons and raids" },
  { key = "bgs", title = "Battlegrounds" }, { key = "factions", title = "Factions" }, { key = "classes", title = "Classes" },
  { key = "races", title = "Races" }, { key = "profs", title = "Professions" }, { key = "spells", title = "Spells" } }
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
local PAGE_WORD = { spells = "spell", factions = "faction", classes = "class", races = "race", profs = "profession" }
local function fillPage(l)
  local r = rawget(l, "_r")
  local g = rawget(l, "group")
  if not r then r = SV.rowAt(rawget(l, "_result"), g, rawget(l, "_index")) end
  if not r then return end
  local word = r.detail or PAGE_WORD[g] or ""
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
  rawset(l, "_cells", nil)
  local zoneLine = rawget(l, "kind") == "zone"
  for _, k in ipairs(FILLED) do if not (zoneLine and k == "zone") then rawset(l, k, nil) end end
  rawset(l, "_filled", nil)
end
SV.LAZY = LAZY

FILL.quest = function(l)
  local q = SV.questRow(rawget(l, "quest"), rawget(l, "_env"), rawget(l, "wide"))
  l._quest = q
  rawset(l, "text", q.name); rawset(l, "right", q.right); rawset(l, "mark", q.mark); rawset(l, "colour", q.colour)
  rawset(l, "notInGame", q.notInGame)
end
FILL.sub = function(l)
  local q = SV.questRow(rawget(l, "quest"), rawget(l, "_env"))
  rawset(l, "text", q.name); rawset(l, "right", rawget(l, "role") .. SEP .. q.right)
  rawset(l, "mark", q.mark); rawset(l, "colour", q.colour)
  rawset(l, "notInGame", q.notInGame)
end
-- A long list already has the ordered candidate IDs. Decode the quest links of items and
-- creatures only when their lines come into view or the player unfolds one of them.
local function lineRecord(l, group)
  local r = rawget(l, "_r")
  if not r then
    r = SV.rowAt(rawget(l, "_result"), group, rawget(l, "_index"))
    if r then rawset(l, "_r", r) rawset(l, "count", #r.quests) end
  end
  return r
end

FILL.person = function(l)
  local r, env = lineRecord(l, "people"), rawget(l, "_env") or {}
  if not r then return end
  local pl = SV.placeOf(r.id, env)
  l._place = pl.zone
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
  local r, env = lineRecord(l, "items"), rawget(l, "_env") or {}
  if not r then return end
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

function SV.visibilityLines(out, res)
  if (res.hidden or 0) > 0 then
    out[#out + 1] = { kind = "note", action = "side",
      text = plural(res.hidden, "quest", "quests") .. " of the other faction left out.  Include here" }
  elseif res.includeSide and not res.wide and not res.fromBook and not res.sideFilter then
    out[#out + 1] = { kind = "note", action = "side", text = "Both factions included.  Show my faction" }
  end
  if (res.notInGame or 0) > 0 then
    out[#out + 1] = { kind = "note", text = notYet(res.notInGame), action = "list.notInGame" }
  end
end

-- Without a cursor this returns the whole list for synchronous callers.
-- The view keeps partial lines private and resumes at the next group row.
-- A short preview for every kind, then one uninterrupted remainder each.
-- Keep ranges, not decoded rows. The cursor can resume at any index in either pass.
local function resultRuns(res)
  local heads = res.pages and HEADS_WIDE or HEADS
  if not res.allMatches then
    if res.spells and res.spells[1] then heads = SV.suggestGroups(res, heads) end
    return heads
  end
  local hs = NS.HubSuggest
  local ordered, exact = SV.suggestGroups(res, res.pages and hs and hs.GROUPS or heads)
  local runs, rest = {}, {}
  for _, h in ipairs(ordered) do
    local n = res.listed[h.key] or 0
    if n > 0 then
      local take = min(n, hs and hs.PER or 3)
      if exact[h.key] then
        while take > 1 and res[h.key][take].score > 0 do take = take - 1 end
      end
      runs[#runs + 1] = { key = h.key, title = h.title, last = take }
      if take < n then rest[#rest + 1] = { key = h.key, title = h.title, first = take + 1 } end
    end
  end
  if #runs == 1 then runs[1].last = nil
  else for _, run in ipairs(rest) do runs[#runs + 1] = run end end
  return runs
end

function SV.lines(res, env, ui, cursor)
  env = isTable(env) and env or {}
  ui = isTable(ui) and ui or {}
  local open, rows = ui.open or {}, ui.rows or {}
  local out = cursor and cursor.out or {}
  local start = cursor and (cursor.start or clock())
  if not res or res.empty then return out end
  if res.short then
    for _, l in ipairs(SV.missLines(res, env)) do out[#out + 1] = l end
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
  if #out == 0 and isTable(res.toks) and #res.toks > 0 then
    local SKs = NS.SearchKeys
    local parts = {}
    for _, t in ipairs(res.toks) do
      local okC, label, words = pcall(SKs.chipText, t)
      if okC then parts[#parts + 1] = { label = label, words = words } end
    end
    out[#out + 1] = { kind = "chips", chips = parts, text = "", indent = 0 }
  end
  -- nothing found: the lines the suggestions say too (M1-197, SV.missLines above): quests left out and the way to
  -- see them first, then the menus that narrowed it, else other names that do find something
  if SV.total(res) == 0 then
    for _, l in ipairs(SV.missLines(res, env)) do out[#out + 1] = l end
    return out
  end
  local heads = cursor and cursor.runs or resultRuns(res)
  if cursor then cursor.runs = heads end
  for group = cursor and cursor.group or 1, #heads do
    local h = heads[group]
    local n = res.found[h.key] or 0
    local listed = res.listed and res.listed[h.key] or #(res[h.key] or {})
    if n > 0 then
      local first = cursor and cursor.row or h.first or 1
      if first == (h.first or 1) then
        local drill = res.allMatches and #heads > 1 and not res.scope and NS.HubSuggest
        out[#out + 1] = { kind = "head", text = res.scopeLabel or h.title, right = tostring(n), group = h.key,
          continued = h.first ~= nil, scope = drill and drill.scopes[h.key] or nil }
      end
      local expanded = res.allMatches or res.scope or open[h.key]
      local defer = res.allMatches and (h.key == "people" or h.key == "items" or h.key == "quests" or h.key == "spells")
        and res.src and res.src.w == world
      local incremental = cursor and expanded and not defer
      local rowsOf = SV.rows(res, h.key, expanded and not defer and not incremental and listed or SV.CAP)
      local shown = (defer or incremental) and listed or expanded and #rowsOf or min(SV.CAP, #rowsOf)
      for i = first, h.last or shown do
        if incremental and not rowsOf[i] then SV.rows(res, h.key, i) end
        local r = rowsOf[i]
        if not r and defer and h.key == "quests" then
          local index, src = res.sel.quests[i - res.pre], res.src
          local id = index <= src.nq and src.names[index].id or src.w.id[index - src.nq]
          out[#out + 1] = lazy({ kind = "quest", quest = id, wide = res.includeSide }, env)
        elseif not r and defer and h.key == "spells" then
          local id = res.src.w.id[res.sel[h.key][i] - res.src.nq]
          out[#out + 1] = lazy({ kind = "page", page = "spell", id = id, group = h.key, _result = res, _index = i }, env)
        elseif not r and defer then
          local id = res.src.w.id[res.sel[h.key][i] - res.src.nq]
          local person = h.key == "people"
          local key = (person and "n:" or "i:") .. id
          if rows[key] then
            r = SV.rowAt(res, h.key, i)
          else
            local l = { kind = person and "person" or "item", key = key, unfolded = false, _result = res, _index = i }
            if person then l.npc = id else l.item = id end
            out[#out + 1] = lazy(l, env)
          end
        end
        if not r then
          -- The folded row above needs no further detail yet.
        elseif h.key == "quests" then
          out[#out + 1] = lazy({ kind = "quest", quest = r.id, wide = res.includeSide and true or nil }, env, r)
        elseif h.key == "people" then
          local key = "n:" .. r.id
          out[#out + 1] = lazy({ kind = "person", npc = r.id, key = key, unfolded = rows[key] == true,
            count = #r.quests }, env, r)
          if rows[key] then
            -- "Getting there" (P2-035): how to reach this person, in words (Travel.lua); nothing is drawn
            local there = SV.thereText(r.id, env)
            if there then out[#out + 1] = { kind = "source", text = there, indent = 1, there = true } end
            subQuests(out, { { "gives", r.starts }, { "takes", r.ends }, { "objective", r.objective }, { "drops", r.drops } }, env, key)
          end
        elseif h.key == "items" then
          local key = "i:" .. r.id
          out[#out + 1] = lazy({ kind = "item", item = r.id, key = key, unfolded = rows[key] == true,
            count = #r.quests }, env, r)
          if rows[key] then
            local source = r.source
            local rewards = source and (source.quest and { source.quest } or NONE) or r.reward
            subQuests(out, { { "starts", r.starts }, { "needed", r.needed }, { "reward", rewards } }, env, key)
            if source then
              local name = source.quest and questName(source.quest, env) or source.name
              out[#out + 1] = { kind = "source", text = (name or source.kind) .. SEP .. source.zone, indent = 1 }
            else
              local src, more = SV.itemSources(r.id, env)
              if #src == 0 then out[#out + 1] = { kind = "source", text = "Where to get it: not recorded", indent = 1 } end
              for _, s in ipairs(src) do out[#out + 1] = { kind = "source", text = s, indent = 1 } end
              if more > 0 then out[#out + 1] = { kind = "source", text = "+ " .. more .. " more sources", indent = 1 } end
            end
          end
        elseif PAGE_WORD[h.key] then
          out[#out + 1] = lazy({ kind = "page", page = r.page, id = r.id, group = h.key }, env, r)
        else
          out[#out + 1] = lazy({ kind = "zone", zone = r.key }, env, r)
        end
        if cursor and (incremental or i % 128 == 0) and clock() - start >= allowance() then
          cursor.out, cursor.group, cursor.row = out, group, i + 1
          return nil
        end
      end
      if cursor then cursor.row = nil end
      if listed > SV.CAP and not res.allMatches and not res.scope then
        out[#out + 1] = { kind = "more", group = h.key, text = open[h.key] and "Show fewer" or ("Show all " .. listed),
          open = open[h.key] == true }
      end
      if n > listed and not h.last then
        out[#out + 1] = { kind = "note", text = "The first " .. listed .. " of " .. n .. " are listed: type more letters.", dim = true }
      end
    end
  end
  SV.visibilityLines(out, res)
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
  page = 22, chips = 24, alt = 22, miss = 44 }
SV.MISS_INSET = 30         -- a miss's heading, help and offers stand in from the left, as the mock-up's message does
SV.MISS_HEAD = 23          -- and its heading is the mock-up's size on the results (search.html "#results .msg h3")
SV.TOP = 36                -- the status line above the list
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
  if V.fromHub and NS.Hub.on() then
    return NS.Hub.showOnMap({ zone = key, map = at and at.map, x = at and at.x, y = at and at.y })
  end
  if isFn(W.openZone) then W.openZone(key, at) return true end
  if isFn(W.setZone) then W.setZone(key) return true end
  return false
end
SV.openQuest, SV.openZone = openQuest, openZone

local function repaint() if F then SV.paintLines() end end

-- Bookmarks contain no decoded records, widgets or jobs. Keep IDs typed:
-- e.g. the first and continued headings in one group are distinct targets.
local function identity(l)
  return rawget(l, "item") or rawget(l, "npc") or rawget(l, "quest") or rawget(l, "zone")
    or rawget(l, "id") or rawget(l, "action") or rawget(l, "group")
end

local function position(l, i, y, selected)
  l.y, l.position = y, i
  if selected and selected.kind == l.kind and selected.id == identity(l)
    and selected.owner == rawget(l, "owner") and selected.continued == rawget(l, "continued") then
    selected.index = i
  end
  return y + (SV.H[l.kind] or 20)
end

local function selection()
  local l = V.lines[V.selected]
  if l then return { kind = l.kind, id = identity(l), owner = rawget(l, "owner"), continued = rawget(l, "continued") } end
end

local function folds(rows)
  local out = {}
  for key, open in pairs(rows) do if open then out[key] = true end end
  return out
end

function SV.capture(visit)
  visit.results = { text = V.text, offset = V.offset, rows = folds(V.ui.rows), drill = V.drill,
    selected = selection(), grouped = V.groupedOffset, keyboard = V.keyboard, beforeFilters = V.beforeFilters }
end

function SV.restore(visit)
  local b = visit and visit.results
  if not b then return end
  if visit.bar then NS.HubBar.restore(visit.bar) end
  V.restore, V.interrupted = b, true
  win().state.find = b.text
  SV.setText(b.text)
end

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
local typePages = { Faction = "faction", Class = "class", Race = "race", Profession = "profession",
  Dungeon = "dungeon", Raid = "dungeon", Battleground = "battleground" }
function SV.hasType(key)
  if not registered(typePages[key]) then return false end
  local CD, PD = NS.WikiClassData, NS.WikiProfData
  if key == "Class" then return CD and isFn(CD.classes) and #CD.classes() > 0 end
  if key == "Race" then return CD and isFn(CD.races) and #CD.races() > 0 end
  if key == "Profession" then
    for _, p in ipairs(PD and PD.PROFS or {}) do if PD.name(p.id) then return true end end
    return false
  end
  if key == "Faction" then return NS.WikiFactionData and NS.WikiFactionData.hasPart() end
  return true
end
function SV.pageAvailable(group, id)
  if not registered(SV.WIKI_KIND_WIDE[group]) then return false end
  local CD, PD, FD = NS.WikiClassData, NS.WikiProfData, NS.WikiFactionData
  if group == "factions" then return FD and FD.faction(id) ~= nil end
  if group == "classes" then return CD and CD.class(id) ~= nil end
  if group == "races" then return CD and CD.race(id) ~= nil end
  if group == "profs" then return PD and PD.prof(id) ~= nil end
  return false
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
function SV.fromCompendium(text)
  SV.compendiumText = trim(text) ~= "" and trim(text) or nil
  local bar = NS.HubBar
  if bar and isFn(bar.openBookSearch) then bar.openBookSearch(SV.compendiumText) end
end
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
  if not V.fromHub and SV.host() ~= "compendium" then return nil end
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

-- Another text the player chose on a miss (M1-197). With the hub its results are a new step of the history
-- (HubBar.searchFor), so Back returns to the words typed; without the hub the top bar takes the text.
function SV.searchFor(text)
  text = strip(text)
  if text == "" then return false end
  V.lastAction = "search " .. text
  local bar = NS.HubBar
  if V.fromHub and isTable(bar) and isFn(bar.searchFor) then return bar.searchFor(text) == true end
  local W = win()
  local st = W and W.state
  if not (isTable(st) and isFn(st.setFind)) then return false end
  if SV.host() == "compendium" then SV.compendiumText = text end       -- still the Compendium's search
  st:setFind(text)
  return true
end

-- The Type, zone and level menus back to all (M1-197: "Clear filters" on a miss); the text stays as typed.
function SV.clearNarrowing()
  local bar = NS.HubBar
  if not (V.fromHub and isTable(bar)) then return false end
  V.lastAction = "filters cleared"
  if V.filters and isFn(bar.filterResults) then bar.filterResults(nil) end
  if V.scope and isFn(bar.setScope) then bar.setScope(nil, true) end
  return true
end

function SV.activate(l, button, part)
  if not isTable(l) then return end
  V.lastAction = nil
  if V.fromHub then
    if V.job or V.pending then return end
    V.selected = rawget(l, "position")
    V.keyboard = nil
    if l.kind == "head" and l.scope then
      if NS.HubBar.setScope(l.scope, true) then V.drill = true end
      return
    end
  end
  if l.action == "side" then
    V.includeSide = not V.includeSide or nil
    if V.fromHub then NS.HubBar.setResultSide(V.includeSide) end
    SV.run()
    return
  elseif l.action == "list.notInGame" then
    NS.Settings.open(l.action)
    return
  elseif l.action == "alt" or l.action == "typed.clear" then
    -- a name offered after a miss, or the words without the typed filters (M1-197): the player's own press
    SV.searchFor(l.query)
    return
  elseif l.action == "filters.clear" then
    SV.clearNarrowing()
    return
  elseif l.kind == "more" then
    V.ui.open[l.group] = not V.ui.open[l.group]
    V.lastAction = "group " .. l.group
  elseif l.kind == "quest" or l.kind == "sub" then
    -- Book results keep the full page route. Map and standalone search
    -- retain the quest box beside the list.
    V.lastAction = "quest " .. tostring(l.quest)
    if V.fromBook and wikiOpen("quests", l.quest) then return end
    openQuest(l.quest)
    if V.fromHub then return end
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
      if l.page == "spell" then
        if not NS.WikiClassData.ability(l.id) then return end
        if NS.Hub and NS.Hub.on() then
          NS.Hub.select(nil)
          NS.Hub.go(l.page, l.id, tostring(l.id))
          return
        end
      end
      local ok, err = pcall(NS.Wiki.open, l.page, l.id)
      if ok then V.lastAction = "page " .. tostring(l.page) .. " " .. tostring(l.id) return end
      if isFn(NS.caught) then NS.caught("opening a page from the search", err) end
    end
    return
  else
    return
  end
  if V.fromHub then SV.run(true) else SV.relines() end
end

-- the game's own item tooltip (QuestSheet's when it is there, else the same probe: SetOwner + SetItemByID)
local function itemTip(owner, id, rows)
  local QS = NS.QuestSheet
  if isTable(QS) and isFn(QS.itemTip) then
    local ok, drew = pcall(QS.itemTip, owner, id, rows)
    if not (ok and drew) then return false end
  else
    local T = rawget(_G, "GameTooltip")
    if not (isTable(T) and isFn(T.SetItemByID) and call(T, "SetOwner", owner, "ANCHOR_RIGHT")) then return false end
    local ok, drew = call(T, "SetItemByID", id)
    if not ok or drew == false then call(T, "Hide") return false end
    call(T, "Show")
  end
  V.tip = "game item " .. id
  return true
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

-- Only the already focused hub edit box sends navigation commands here.
function SV.navigate(key)
  if not V.fromHub or V.job or V.pending then return end
  local n, i = #V.lines, V.selected
  local step = max(1, floor(V.listH / SV.H.item) - 1)
  local delta = (key == "UP" or key == "PAGEUP" or key == "END") and -1 or 1
  if key == "HOME" then i = 1
  elseif key == "END" then i = n
  elseif key == "UP" or key == "DOWN" then i = i and i + delta or (delta > 0 and 1 or n)
  elseif key == "PAGEUP" or key == "PAGEDOWN" then i = min(n, max(1, (i or 1) + delta * step))
  else return end
  while i >= 1 and i <= n do
    local l = V.lines[i]
    if identity(l) and (l.kind ~= "head" or l.scope) then
      V.selected, V.keyboard = i, true
      local bottom = l.y + SV.H[l.kind]
      SV.scrollTo(key == "HOME" and 0 or min(l.y, max(V.offset, bottom - V.listH)))
      if l.kind == "item" then
        for _, row in ipairs(F.rows) do
          if row.line == l then hover(row.b, l) V.keyTip = true break end
        end
      end
      return
    end
    i = i + delta
  end
end

function SV.clearKeyTip()
  if V.keyTip then unhover() V.keyTip = nil end
end

local function newRow(list)
  local Sk = K()
  local b = CreateFrame("Button", nil, list)
  local r = { b = b }
  r.shade = Sk.rect(b, Sk.MIDNIGHT.hubPanel2, "BACKGROUND")
  call(r.shade, "SetAllPoints", b)
  r.icon = b:CreateTexture(nil, "ARTWORK")
  call(r.icon, "SetPoint", "LEFT", b, "LEFT", 9, 0)
  call(r.icon, "SetSize", 15, 15)
  r.level = Sk.text(b, "body", Sk.MIDNIGHT.hubDim)
  r.place = Sk.text(b, "body", Sk.MIDNIGHT.hubDim)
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
      if r.line and r.line.kind == "item" and Sk.itemPress(button, r.line.item) then return end
      local ok, err = pcall(SV.activate, r.line, button)       -- never lost (NS.caught)
      if not ok and isFn(NS.caught) then NS.caught("a search line's click", err) end
    end)
    b:SetScript("OnEnter", function() r.over = true pcall(hover, b, r.line) end)
    b:SetScript("OnLeave", function() r.over = nil pcall(unhover) end)
    b:SetScript("OnHide", function() if r.over then r.over = nil pcall(unhover) end end)
  end
  return r
end

local function level(lo, hi)
  if not tonumber(lo) or tonumber(lo) <= 0 then return end
  return "Lv " .. lo .. (hi and hi ~= lo and ("-" .. hi) or "")
end

local function progress(q, e, item)
  if not (q and e.log and e.log[q.id] and NS.View and NS.View.objectives) then return end
  local lines = NS.View.objectives(q, e)
  for _, obj in ipairs(lines) do
    if (item and item == obj.item or not item and #lines == 1) and obj.have and obj.need and obj.need > 0 then
      return obj.have .. "/" .. obj.need
    end
  end
end

-- Decode the extra columns once, only when a result enters the row pool.
local function cells(l)
  if l._cells then return l._cells end
  local c, r, e = {}, l._r or {}, l._env
  local group = l.group
  c.reason = r.reason
  if l.kind == "quest" then
    local q, data = l._quest, Q(l.quest, e.side)
    c.level, c.zone = level(q.level), q.zoneKey and q.zone
    local count = progress(data, e)
    c.reason = q.notInGame or q.otherSide or c.reason or (data and data.minLevel and ("Min " .. data.minLevel))
    if count then c.reason = (r.reason or "In your log") .. SEP .. count end
  elseif l.kind == "item" then
    group, c.icon = "items", r.icon
    c.level = r.req and r.req > 0 and ("Req. " .. r.req)
    local sub = NS.WikiItem and NS.WikiItem.SUBCLASS and NS.WikiItem.SUBCLASS[r.class]
    local itemType, slot = sub and sub[r.subclass], NS.SearchKeys.SLOT[r.slot]
    c.reason = c.reason or (slot and itemType and itemType ~= slot and (itemType .. SEP .. slot)) or slot or itemType
      or (#r.needed > 0 and "Quest item") or (#r.starts > 0 and "Starts a quest") or (#r.reward > 0 and "Quest reward")
    if r.reason then
      for _, id in ipairs(r.needed) do
        local q = Q(id, e.side)
        local count = progress(q, e, r.id)
        if count then
          c.reason, c.zone = questName(id, e) .. SEP .. count, q.home and zoneName(q.home, e)
          break
        end
      end
    end
    if r.zone then
      c.zone = r.zone
      c.reason = r.source.name or r.acquisition
    end
  elseif l.kind == "person" then
    group, c.zone = "people", l._place
    local PD = NS.WikiPlaceData
    local k = PD and PD.kindOf and PD.kindOf(r.id)
    c.icon = k and K().CREATURE_ICON[k.type]
    c.level = level(r.lo or (k and k.lv_lo) or r.rk, r.hi or (k and k.lv_hi))
    c.reason = c.reason or (k and k.type)
  elseif l.kind == "zone" then
    group, c.reason = "zones", l.right
  elseif l.kind == "page" then
    c.reason, c.icon = l.detail, r.icon
  end
  if group and not c.icon then
    for _, g in ipairs(NS.HubSuggest.GROUPS) do if g.key == group then c.icon = g.icon break end end
  end
  l._cells = c
  return c
end

local function paintResult(r, l, w)
  local sk, b = K(), r.b
  local C, c = sk.MIDNIGHT, cells(l)
  local text = NS.HubSuggest.lit(l.text, V.res.folded, C.hubGold)
  if l.unfolded then text = "- " .. text end
  sk.font(r.left, "body", 13)
  sk.ink(r.left, l.notInGame and C.hubFaint or C.hubText)
  sk.ink(r.right, l._r and l._r.reason and C.pgLink or C.hubDim)
  if c.icon then call(r.icon, "SetTexture", c.icon) call(r.icon, "Show") end
  local zone = floor(w * 0.55)
  local reason = floor(w * 0.73)
  call(r.level, "ClearAllPoints")
  call(r.level, "SetPoint", "LEFT", b, "LEFT", zone - 78, 0)
  call(r.level, "SetWidth", 74)
  call(r.level, "SetText", c.level or "")
  call(r.level, "Show")
  call(r.place, "ClearAllPoints")
  call(r.place, "SetPoint", "LEFT", b, "LEFT", zone, 0)
  call(r.place, "SetWidth", reason - zone - 6)
  call(r.place, "SetText", c.zone or "")
  call(r.place, "Show")
  call(r.left, "ClearAllPoints")
  call(r.left, "SetPoint", "LEFT", b, "LEFT", 31, 0)
  call(r.left, "SetPoint", "RIGHT", r.level, "LEFT", -6, 0)
  call(r.left, "SetText", text)
  call(r.right, "SetPoint", "LEFT", b, "LEFT", reason, 0)
  call(r.right, "SetText", c.reason or "")
end

local function paintRow(r, l, y, w)
  local Sk = K()
  local b = r.b
  if r.over and r.line ~= l then pcall(unhover) pcall(hover, b, l) end
  r.line = l
  local h = SV.H[l.kind] or 20
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", F.list, "TOPLEFT", 0, -y)
  call(b, "SetSize", w, h)
  local x = (l.miss and SV.MISS_INSET or 10) + (l.indent or 0) * SV.INDENT
  local click = (V.fromHub and l.scope ~= nil) or l.action ~= nil
    or l.kind ~= "head" and l.kind ~= "note" and l.kind ~= "source" and l.kind ~= "chips" and l.kind ~= "miss"
  call(b, "EnableMouse", click)
  if click then call(r.hl, "Show") else call(r.hl, "Hide") end
  if l.kind == "head" then call(r.rule, "Show") else call(r.rule, "Hide") end
  local midnight = V.fromHub and Sk.MIDNIGHT
  call(r.icon, "Hide")
  call(r.level, "Hide")
  call(r.place, "Hide")
  local chosen = midnight and V.selected == l.position
  -- a miss's lines are one message, not rows of a list: no stripes under them
  if midnight and (chosen or l.kind == "head" or (l.position % 2 == 0 and not l.miss)) then
    Sk.fill(r.shade, chosen and midnight.hubLine or l.kind == "head" and midnight.hubPanel2 or midnight.hubPanel)
    call(r.shade, "Show")
  else call(r.shade, "Hide") end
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
  local role = (l.kind == "head") and "head"
    or ((l.kind == "sub" or l.kind == "source" or (l.kind == "note" and not l.title)) and "small" or "line")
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
  local C = Sk.C
  local text = tostring(l.text or "")
  if l.miss then
    -- A search that found nothing (M1-197), as the chosen mock-up draws it: a gold heading with air above it, the
    -- help in the second-rank colour, then what can be pressed in the link colour, the same in the suggestions. An
    -- offer's count stands right after its name, in the one text (never placed by a width).
    local link = midnight and midnight.pgLink or C.gold
    call(r.right, "SetText", "")
    if l.kind == "miss" then
      Sk.font(r.left, "zone", SV.MISS_HEAD)
      Sk.ink(r.left, midnight and midnight.hubGold or C.gold)
      call(r.left, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", x, 7)
      call(r.left, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    else
      Sk.font(r.left, "line", 13)
      call(r.left, "SetPoint", "LEFT", b, "LEFT", x, 0)
      call(r.left, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
      local dim = midnight and midnight.hubDim or C.dim
      if l.kind == "alt" then
        Sk.ink(r.left, link)
        text = ink(text, link) .. ink(SEP .. tostring(l.right or ""), dim)
      elseif l.action then Sk.ink(r.left, link)
      elseif l.dim then Sk.ink(r.left, dim)
      else Sk.ink(r.left, midnight and midnight.hubText or C.text) end
    end
    call(r.left, "SetText", text)
    call(b, "Show")
    l.top, l.h, l.x = y, h, x
    return
  end
  call(r.left, "SetPoint", "LEFT", b, "LEFT", x, 0)
  if (l.right or "") ~= "" then call(r.left, "SetPoint", "RIGHT", r.right, "LEFT", -10, 0)
  else call(r.left, "SetPoint", "RIGHT", b, "RIGHT", -10, 0) end
  if midnight and (l.kind == "person" or l.kind == "item" or l.kind == "quest" or l.kind == "page" or l.kind == "zone") then
    paintResult(r, l, w)
    call(b, "Show")
    l.top, l.h, l.x = y, h, 31
    return
  elseif l.kind == "head" then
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
  elseif l.action or l.kind == "more" then
    Sk.ink(r.left, C.gold)
  elseif l.kind == "source" or (l.kind == "note" and l.dim) then
    Sk.ink(r.left, C.dim)
  else
    Sk.ink(r.left, C.text)
  end
  if midnight and l.kind == "head" then
    Sk.font(r.left, "body", 13)
    Sk.font(r.right, "body", 13)
    Sk.ink(r.left, midnight.hubGold)
    Sk.ink(r.right, midnight.pgLink)
    call(r.left, "SetText", l.text .. "  " .. l.right .. (l.continued and "  (continued)" or ""))
    call(r.right, "SetText", l.scope and ("View all " .. l.right .. " >") or "")
  else
    call(r.left, "SetText", text)
  end
  call(b, "Show")
  l.top, l.h, l.x = y, h, x
end

-- the lines from the last result and the folds (no new search)
function SV.relines()
  V.lines = SV.lines(V.res, env(), { open = V.ui.open, rows = V.ui.rows, progress = V.progress })
  local top = 0
  for i, l in ipairs(V.lines) do top = position(l, i, top) end
  V.height = top
  repaint()
end

function SV.scrollTo(off)
  local room = max(0, (V.height or 0) - (V.listH or 0))
  SV.clearKeyTip()
  V.offset = max(0, min(floor(tonumber(off) or 0), room))
  repaint()
end

-- draws the lines that show (a pool of rows: only what fits the list's height is made)
-- Use the bar's existing wheel, keyboard narrowing and popup catcher.
-- Menu choices are independent of any tokens typed into the box.
local function filterMenu(anchor, key)
  local title = key == "zone" and "All zones" or "Any level"
  local choices = key == "zone" and NS.SearchKeys.values("zone")
    or { "1-10", "11-20", "16-20", "21-30", "31-40", "41-50", "51-60", "61-70" }
  local options, filters = {}, V.filters or {}
  local function option(value)
    local text = value and (key == "zone" and value or "Level " .. value) or title
    options[#options + 1] = { text = text, cur = filters[key] == value, pick = function()
      local new = { zone = filters.zone, level = filters.level }
      new[key] = value
      return NS.HubBar.filterResults((new.zone or new.level) and new or nil)
    end }
  end
  option()
  for _, value in ipairs(choices) do option(value) end
  NS.HubBar.menuOpen({ menu = "filters", text = title, options = options, anchor = anchor })
end

local function typedMenu(anchor)
  if V.job or V.pending then return end
  local res, options = V.res, {}
  local text = res.phrase or res.text
  for _, tok in ipairs(res.toks or {}) do
    local label, words = NS.SearchKeys.chipText(tok)
    local cleaned = trim(trim(text:sub(1, tok.first - 1)) .. " " .. trim(text:sub(tok.last + 1)))
    options[#options + 1] = { text = "Remove " .. label .. " " .. words, pick = function()
      return NS.HubBar.filterResults(V.filters, cleaned)
    end }
  end
  NS.HubBar.menuOpen({ menu = "filters", text = "Typed filters", options = options, anchor = anchor })
end

local function buildFilters(f, Sk)
  local C = Sk.MIDNIGHT
  local bar = CreateFrame("Frame", nil, f)
  F.controls = bar
  call(bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 10, 0)
  call(bar, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -12, 0)
  call(bar, "SetHeight", SV.TOP)
  local suggest, label = Sk.link(bar, "body", C.pgLink, function()
    V.keyboard = nil
    NS.HubSuggest.fromResults()
  end)
  F.suggest = suggest
  call(label, "SetText", "< Suggestions")
  call(label, "SetPoint", "RIGHT", bar, "RIGHT", 0, 0)
  F.clear = Sk.chip(bar, "Clear filters", function() NS.HubBar.filterResults(nil) end)
  Sk.place(F.clear, "RIGHT", suggest, "LEFT", -10, 0)
  local function picker(key, width)
    local b = CreateFrame("Button", nil, bar)
    call(b, "SetSize", width, 25)
    call(Sk.rect(b, C.hubWell, "BACKGROUND"), "SetAllPoints", b)
    Sk.edge(b, C.hubLine)
    call(Sk.rect(b, C.hubGold, "HIGHLIGHT", nil, 0.12), "SetAllPoints", b)
    local arrow = NS.HubBar.arrowOf(b)
    call(arrow, "SetPoint", "RIGHT", b, "RIGHT", -3, 0)
    call(arrow, "EnableMouse", false)
    local fs = Sk.text(b, "pgBody", C.hubText)
    call(fs, "SetWordWrap", false)
    call(fs, "SetPoint", "LEFT", b, "LEFT", 7, 0)
    call(fs, "SetPoint", "RIGHT", arrow, "LEFT", -2, 0)
    call(b, "SetScript", "OnClick", function() filterMenu(b, key) end)
    return b, fs
  end
  F.level, F.levelText = picker("level", 110)
  F.zone, F.zoneText = picker("zone", 184)
  call(F.zone, "SetPoint", "RIGHT", F.level, "LEFT", -6, 0)
  F.typed = Sk.chip(bar, "Remove typed filter", typedMenu)
  Sk.place(F.typed, "RIGHT", F.zone, "LEFT", -8, 0)
  F.back, F.backText = Sk.link(bar, "body", C.pgLink, function() NS.Hub.back() end)
  call(F.backText, "SetText", "< Back to grouped results")
  call(F.backText, "SetPoint", "LEFT", bar, "LEFT", 0, 0)
end

local function paintFilters()
  call(F.controls, V.fromHub and "Show" or "Hide")
  call(F.back, V.drill and "Show" or "Hide")
  local filters = V.filters or {}
  local typed = V.res and V.res.toks and #V.res.toks > 0 and not V.job and not V.pending
  call(F.typed, typed and "Show" or "Hide")
  call(F.clear, V.filters and "Show" or "Hide")
  call(F.level, "ClearAllPoints")
  call(F.level, "SetPoint", "RIGHT", V.filters and F.clear or F.suggest, "LEFT", -10, 0)
  call(F.levelText, "SetText", filters.level and "Level " .. filters.level or "Any level")
  call(F.zoneText, "SetText", filters.zone or "All zones")
  call(F.status, "ClearAllPoints")
  call(F.status, "SetPoint", "LEFT", V.drill and F.back or F.controls, V.drill and "RIGHT" or "LEFT", V.drill and 12 or 0, 0)
  call(F.status, "SetPoint", "RIGHT", V.fromHub and (typed and F.typed or F.zone) or F.controls, V.fromHub and "LEFT" or "RIGHT", -12, 0)
end

function SV.paintLines()
  if not F then return end
  local w, h = V.w or 400, V.listH or 300
  local used = 0
  V.drawn = 0
  -- Seek past the offscreen prefix even when scrolled to the last item.
  local first, last = 1, #V.lines
  while first < last do
    local mid = floor((first + last) / 2)
    if V.lines[mid + 1].y <= V.offset then first = mid + 1 else last = mid end
  end
  for i = first, #V.lines do
    local l = V.lines[i]
    local lh = SV.H[l.kind] or 20
    local y = l.y - V.offset
    if y >= h then break end
    if y + lh > 0 and (not V.fromHub or (y >= 0 and y + lh <= h)) then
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
    F.thumbY, F.thumbH, F.travel = ty, th, h - th
    call(F.thumb, "SetPoint", "TOPRIGHT", F.track, "TOPRIGHT", -1, -ty)
    call(F.thumb, "SetSize", 6, th)
    call(F.thumb, "Show"); call(F.track, "Show")
  else
    call(F.thumb, "Hide"); call(F.track, "Hide")
  end
  local sk, C = K(), K().MIDNIGHT
  sk.fill(F.bg, V.fromHub and C.pgPaper or sk.C.panel)
  sk.ink(F.status, V.fromHub and C.hubGold or sk.C.dim)
  paintFilters()
  call(F.status, "SetText", V.fromHub and not V.job and V.res and V.res.found
    and plural(SV.total(V.res), "match", "matches") or V.status or "")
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

-- The look for other names after a miss (M1-197; SV.fixStart): a slice a frame through NS.after until it ends, then
-- the lines are made again. Nothing runs once it has ended. A new search, the view hiding or an index built again
-- drops it (V.fix is no longer this one). Without a timer it runs at once.
local function fixRun()
  V.fix = nil
  local res = V.res
  -- A number or two letters, too short to search, shown before the index was ever built (the first thing typed
  -- after a login): the index is built first, as the first search builds it, since a place's initials are looked
  -- for in it. Once only.
  if isTable(res) and res.short and not res.miss and not res.fixBuilt and not SV.ready(sideOf(env()))
      and (digits(res.text) or find(SV.fold(strip(res.text)), "^%a%a+$")) then
    res.fixBuilt = true
    SV.build(sideOf(env()), function(ok)
      if ok ~= false and V.res == res and not V.job and not V.pending and not V.fix then fixRun() end
    end)
    return
  end
  if not SV.fixWanted(res) then return end
  local fix = SV.fixStart(res, env(), "main")
  V.fix = fix
  local function step()
    while V.fix == fix do
      local ok, done = pcall(fix.step, fix)
      if not ok then
        if isFn(NS.caught) then NS.caught("the look for other names", done) end
        res.miss = res.miss or { alts = {}, done = true }
        done = true
      end
      if done then
        V.fix = nil
        if V.res == res and not V.job then
          SV.relines()
          -- a line chosen before (Back to this miss) is chosen again once the names are there
          local want = V.fixSelect
          if want then
            for i, l in ipairs(V.lines) do
              if l.kind == want.kind and identity(l) == want.id then V.selected = i break end
            end
            repaint()
          end
        end
        V.fixSelect = nil
        return
      end
      if not (isFn(NS.after) and NS.after(0, step)) then
        -- no timer: the rest at once
      else
        return
      end
    end
  end
  if not (isFn(NS.after) and NS.after(0, step)) then step() end
end
SV.fixRun = fixRun

-- runs the search for the text the view holds now (after the debounce), building the index first when needed. The
-- search is a job stepped a slice a frame (SV.start, review V5); the lines shown before stay until it is whole.
function SV.run(keepScroll)
  local text = V.text or ""
  local e = env()
  V.job, V.fix, V.fixSelect = nil, nil, nil
  if text:gsub("%s", "") == "" then V.res = { empty = true } V.status = "" SV.relines() return end
  -- The origin changes the faction default, not page coverage or ranking.
  local book = V.fromBook or (not V.fromHub and SV.host() == "compendium")
  local opts = (V.fromHub or book) and SV.options(V.scope, book, V.includeSide, V.filters) or nil
  local job = SV.start(text, e, opts)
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
  -- Complete search, layout and placement privately. A new text, a context
  -- change or Back can retire the job between any two steps, even on a hit.
  local cursor, lines, at, top = {}, nil, 1, 0
  local restore = V.restore
  local selected = restore and restore.selected or keepScroll and selection()
  if selected then selected.index = nil end
  local function advance()
    if not job.done then
      if not job:step() then return false end
      if clock() - cursor.start >= allowance() then return false end
    end
    if not lines then
      lines = SV.lines(job.res, e, V.ui, cursor)
      if not lines or clock() - cursor.start >= allowance() then return false end
    end
    while at <= #lines do
      local l = lines[at]
      top = position(l, at, top, selected)
      at = at + 1
      if at % 256 == 0 and clock() - cursor.start >= allowance() then return false end
    end
    return true
  end
  if not job.done then
    V.status = "Search \"" .. tostring(job.res.text) .. "\"" .. SEP .. "searching ..."
    repaint()
  end
  local function stepIt()
    while V.job == job do
      cursor.start = clock()
      if job.res.visibility and (job.res.visibility ~= SV.suggestKey(env()) or job.res.src.w ~= world) then
        SV.run(keepScroll)
        return
      end
      local ok, done = pcall(advance)
      if not ok then
        V.job = nil
        if isFn(NS.caught) then NS.caught("the search", done) end
        return
      end
      if V.job ~= job then return end
      if done then
        V.job, V.res, V.lines, V.height = nil, job.res, lines, top
        V.ver, V.status = envVersion(), statusOf(job.res)
        V.selected, V.restore = selected and selected.index or nil, nil
        SV.scrollTo(restore and restore.offset or keepScroll and V.offset or (not V.scope and V.groupedOffset) or 0)
        V.fixSelect = selected and not selected.index and selected or nil
        fixRun()                               -- a miss: other names are looked for (nothing else starts it)
        return
      end
      if isFn(NS.after) and NS.after(0, stepIt) then return end
    end
  end
  stepIt()
end

-- a new text: the folds go, the search runs SV.DELAY later if the text has not changed again
local token = 0
function SV.setText(text)
  text = tostring(text or "")
  local bar = NS.HubBar
  local scope, fromHub, includeSide, fromBook, filters
  if bar and isFn(bar.searchScope) then scope, fromHub, includeSide, fromBook, filters = bar.searchScope(text) end
  if text == V.text and not fromHub then includeSide = V.includeSide end
  if not V.interrupted and text == V.text and scope == V.scope and fromHub == V.fromHub and includeSide == V.includeSide
    and fromBook == V.fromBook and filters == V.filters then return false end
  V.job, V.interrupted, V.pending = nil, nil, nil
  V.includeSide = includeSide
  local drill
  if V.restore then
    V.beforeFilters = V.restore.beforeFilters
  elseif text ~= V.text or scope ~= V.scope or not fromHub then
    V.beforeFilters = nil
  elseif filters ~= V.filters then
    drill = V.drill
    if not V.filters then
      local visit = {}
      SV.capture(visit)
      V.beforeFilters = visit.results
    elseif not filters then
      V.restore, V.beforeFilters = V.beforeFilters, nil
    end
  end
  V.filters = filters
  if text ~= V.text or not fromHub or not V.fromHub then
    V.groupedOffset = nil
  elseif not V.scope and scope then
    V.groupedOffset = V.offset
  end
  V.scope, V.fromHub, V.fromBook = scope, fromHub, fromBook
  V.text = text
  local b = V.restore
  if b and b.text ~= text then b, V.restore = nil, nil end
  V.selected, V.keyboard, V.drill = nil, b and b.keyboard, drill or b and b.drill
  if b then V.groupedOffset = b.grouped end
  V.ui = { open = {}, rows = b and folds(b.rows) or {} }
  token = token + 1
  local mine0 = token
  local function later()
    if mine0 ~= token then return end
    V.pending = nil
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
  call(F.status, "SetWordWrap", false)
  buildFilters(f, Sk)
  local l = CreateFrame("Frame", nil, f)
  F.list = l
  call(l, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -SV.TOP)
  call(l, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(l, "SetClipsChildren", true)
  local track = CreateFrame("Button", nil, l)
  F.track = track
  call(track, "SetPoint", "TOPRIGHT", l, "TOPRIGHT", -1, 0)
  call(track, "SetPoint", "BOTTOMRIGHT", l, "BOTTOMRIGHT", -1, 0)
  call(track, "SetWidth", 8)
  call(track, "EnableMouse", true)
  call(Sk.rect(track, Sk.MIDNIGHT.hubWell, "BACKGROUND"), "SetAllPoints", track)
  F.thumb = Sk.rect(track, Sk.MIDNIGHT.hubGold, "ARTWORK")
  local grab
  local function drag()
    local cursor = rawget(_G, "GetCursorPosition")
    if not isFn(cursor) or not F.travel or F.travel <= 0 then return end
    local ok, _, y = pcall(cursor)
    local _, top = call(track, "GetTop")
    local _, scale = call(track, "GetEffectiveScale")
    if not (ok and tonumber(y) and tonumber(top) and tonumber(scale) and scale > 0) then return end
    local pos = top - y / scale
    if not grab then
      local within = pos - F.thumbY
      grab = within >= 0 and within <= F.thumbH and within or F.thumbH / 2
    end
    SV.scrollTo((pos - grab) * (V.height - V.listH) / F.travel)
  end
  local function stop() grab = nil call(track, "SetScript", "OnUpdate", nil) end
  call(track, "SetScript", "OnMouseDown", function()
    drag()
    call(track, "SetScript", "OnUpdate", drag)
  end)
  call(track, "SetScript", "OnMouseUp", stop)
  call(track, "SetScript", "OnHide", stop)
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

-- Rerun a name search if its visibility changes. Other changes only update the row details.
function SV.paint(frame, scopes, e)
  if isTable(e) then V.env = e end
  if not SV.setText(SV.findText()) then
    local r = V.res
    if isTable(r) and not r.empty and not r.short and not r.building and not r.failed and not V.job then
      if r.side and (r.side ~= sideOf(env()) or r.visibility ~= SV.suggestKey(env())) then
        local ok, err = pcall(SV.run, true)
        if not ok and isFn(NS.caught) then NS.caught("the search", err) end
      else
        local v = envVersion()
        if v ~= V.ver then
          V.ver = v
          if V.fromHub then SV.run(true) else SV.relines() SV.scrollTo(V.offset) end
        end
      end
    end
  end
  tickProgress()
  -- a look for other names dropped when the view hid is taken up again
  if not V.job and not V.pending and not V.fix and SV.fixWanted(V.res) then fixRun() end
  repaint()
end

function SV.onShow()
  -- the index on first use: started as soon as the view shows (the search itself waits for the debounce)
  local side = sideOf(env())
  SV.fresh()
  if not SV.ready(side) then SV.build(side, function() tickProgress() end) end
end

function SV.onHide()
  if NS.HubBar and NS.HubBar.closeFilters then NS.HubBar.closeFilters() end
  if V.job or V.pending then
    token = token + 1
    V.job, V.pending, V.interrupted = nil, nil, true
  end
  V.fix = nil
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
