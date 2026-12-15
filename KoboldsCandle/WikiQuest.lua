-- Kobold's Candle: the Compendium's quest page and the Quests section (ticket M1-044, notes/wiki-quest.md). LOGIC
-- ONLY: no game call, no frame. It words what Candle's quest brain already knows (DB, Model, Rules, Chains, Box,
-- Query, Travel, Labels) and the Kobold DB parts (Compendium: how many of each objective; Text: the quest's text;
-- Items: an item's quality) as the page model Wiki.lua defines; WikiPage.lua draws it. Nothing here judges a quest
-- itself: the state is Rules.state, the chain Box.chainBlocks (Candle's own page's), the table's rows Query's, the hidden rule
-- Model.notInGameHidden (kept exactly: the owner's open question).
--
-- The layout is the HTML prototype's (docs/work/kobolds-compendium/prototype/sections/quests.js; shots quests_*.png,
-- qu_*.png, r_q*.png), frozen by the owner: the same blocks in the same order with the same words.
--
--   WikiQuest.facts(id, env) -> facts           what the page shows, read per id (no index is built)
--   WikiQuest.model(facts [, opts]) -> model    the quest page (pure: tests call it with facts made at once)
--   WikiQuest.build(id, variant, ctx)           the "quest" page kind (id = the quest's id)
--   WikiQuest.tableModel(state, picks, zone)    the section's own page "quests": every quest, a WikiList table
--   WikiQuest.tableStep()                       one slice of it (the side counts, then Query's job)
--   WikiQuest.board(view, picks)                "questProgress": progress by zone ("zone") or the endgame chains
--   WikiQuest.side(env)                         "A" | "H": the side the pages are built for (the character's)
--   Registered page kinds: "quest", "quests" (variant = a zone key: that zone only), "questProgress" (variant "zone" |
--   "chains"). The Browse tree's lines: All quests, a table / Progress by zone / Endgame chains.
-- No action: no Track, Share or Abandon here (the hard rule allows those only from Candle's own quest page, which
-- keeps them; tests/lua/noauto_test.lua).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WQ = NS.WikiQuest or {}
NS.WikiQuest = WQ

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local floor, max, min = math.floor, math.max, math.min
local format, concat = string.format, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local SEP = " \194\183 "
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function call(fn, ...)
  if not isFn(fn) then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
  return nil
end
local function list(t) return isTable(t) and t or EMPTY end
local function num(n) return W().num(n) end
local function nd() return W().noData() end
local function plural(n, one, many) return num(n) .. " " .. (n == 1 and one or (many or (one .. "s"))) end

WQ.LIMIT = 15                 -- rows a block shows before "show all N"
WQ.OTHER_MAX = 12             -- "Other quests from <giver>": the prototype's 12
WQ.COUNT_SLICE = 400          -- quest ids counted a slice (the table's side counts)
WQ.LIST_KEEP = 30             -- seconds the table's rows are kept after the player leaves it

WQ.MARKS_NOTE = "~ the original game's, not seen in WoW Forever \194\183 G read in game (the game's own quest "
  .. "record or window) \194\183 F seen in WoW Forever (EG Link) \194\183 W Wowhead's WoW Forever page"
-- where a value came from (q.src, DB.ORIGINS) -> the page's mark
WQ.SRC_MARK = { game = "G", wowhead = "W", classic = "~" }
WQ.KIND_WORD = { npc = "Creature", item = "Item", object = "Object", area = "Place", rep = "Reputation",
  credit = "Event", spell = "Spell" }
WQ.STAND = { { -42000, "hated" }, { -6000, "hostile" }, { -3000, "unfriendly" }, { 0, "neutral" },
  { 3000, "friendly" }, { 9000, "honored" }, { 21000, "revered" }, { 42000, "exalted" } }
-- the table's state words (the prototype's State column), from Rules.state
WQ.STATE_CELL = { ready = "Ready", active = "In log", done = "Done" }

---------------------------------------------------------------------------------------------------------------
-- Small words
---------------------------------------------------------------------------------------------------------------

function WQ.env()
  local B = NS.Box
  if isTable(B) and isFn(B.env) then return B.env() end
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return {}
end
function WQ.side(env)
  env = env or WQ.env()
  return env.side == "H" and "H" or "A"
end

local function sideWord(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or "Both") end
WQ.sideWord = sideWord
local function tagWord(t)
  if type(t) ~= "string" or t == "" then return "Normal" end
  return (t:sub(1, 1):upper() .. t:sub(2)):gsub("Pvp", "PvP")
end
WQ.tagWord = tagWord
local function marked(text, m)
  if text == nil then return nil end
  if m == "~" then return "~ " .. text end
  if m then return text .. " " .. m end
  return text
end
WQ.marked = marked
local function srcMark(q, field) return WQ.SRC_MARK[isTable(q.src) and q.src[field] or ""] end
function WQ.standOf(v)
  local w = WQ.STAND[1][2]
  for _, s in ipairs(WQ.STAND) do if v >= s[1] then w = s[2] end end
  return w
end
local function className(id)
  local R = NS.Rules
  local c = isTable(R) and isTable(R.CLASSES) and R.CLASSES[id] or nil
  return c and c.name or ("class " .. tostring(id))
end
local function classList(set)
  local ids = {}
  for k, v in pairs(list(set)) do if v == true and tonumber(k) then ids[#ids + 1] = k end end
  table.sort(ids)
  local out = {}
  for i, id in ipairs(ids) do out[i] = className(id) end
  return out
end
local function factionName(id)
  local R = NS.Rules
  local n = isTable(R) and call(R.factionName, id) or nil
  return type(n) == "string" and n or ("faction " .. tostring(id))
end

-- names, each read once a page (the records are DB's shared, cached ones)
local function DB() return NS.DB end
local function npcRec(id, side) local d = DB() return d and call(d.npc, id, side) or nil end
local function objRec(id, side) local d = DB() return d and call(d.object, id, side) or nil end
local function questRec(id, side) local d = DB() return d and call(d.quest, id, side) or nil end
local function itemInfo(id)
  local k = KDB()
  local r = k and isFn(k.item) and call(k.item, id) or nil
  local name, quality = r and r.name, r and r.quality
  if not name then
    local d = DB()
    local x = d and call(d.item, id) or nil
    name = x and x.name
  end
  return name or ("item " .. tostring(id)), tonumber(quality)
end
WQ.itemInfo = itemInfo
local function hidden(kind, id) return W().hidden(kind, id) end
-- a quest row's reputation rewards ({ faction, amount, name }, Query's row.rep) less the factions the Compendium part
-- leaves out (its hidden("faction", id)); the same table when none is left out
local NO_REPS = {}
function WQ.visibleReps(reps)
  if type(reps) ~= "table" then return NO_REPS end
  local out
  for i, x in ipairs(reps) do
    local fid = type(x) == "table" and (x.faction or x[1]) or nil
    if fid and hidden("faction", fid) then
      if not out then out = {} for j = 1, i - 1 do out[j] = reps[j] end end
    elseif out then out[#out + 1] = x end
  end
  return out or reps
end
-- a quest left out of the Compendium, except that the game beats the mark: the part leaves out exactly the quests the
-- data marks "not in the game yet", and a marked quest in this character's log or handed in is shown, as Candle's own
-- rule says (Model.notInGameHidden / notInGameNote; second review 2026-12-13)
local function questHidden(id, env)
  if not hidden("quest", id) then return false end
  local M = NS.Model
  if not (isTable(M) and call(M.notInGame, id) and isFn(M.notInGameNote)) then return true end
  local ok, note = pcall(M.notInGameNote, id, env or WQ.env())
  return not (ok and note == nil)
end
WQ.questHidden = questHidden

-- a quest's name, told apart from same-named quests (CLAUDE.md: Model.taggedName wherever a quest is shown)
function WQ.questName(id, env)
  local M = NS.Model
  local n = isTable(M) and call(M.taggedName, id, env) or nil
  if type(n) == "string" then return n end
  local q = questRec(id, env and env.side)
  return q and q.name or ("quest " .. tostring(id))
end

-- a place left out of Forever (a closed dungeon or raid: Model.placeHidden, the Compendium part's list): never named,
-- never opened
local function placeHidden(key)
  if type(key) ~= "string" then return false end
  local M = NS.Model
  if isTable(M) and isFn(M.placeHidden) and call(M.placeHidden, key) == true then return true end
  return hidden("place", key)
end
WQ.placeHidden = placeHidden

-- the zone where a quest is taken: its first giver's (creature, then object) first spot, when that zone is shown
function WQ.takenZone(q)
  local M, d = NS.Model, DB()
  if not (isTable(M) and isTable(q) and isTable(q.starts) and d) then return nil end
  for _, k in ipairs({ "npc", "object" }) do
    for _, gid in ipairs(list(q.starts[k])) do
      local rec = k == "npc" and npcRec(gid) or objRec(gid)
      local m = rec and call(M.firstSpot, rec)
      local key = m and ("m" .. tostring(m)) or nil
      if key and call(d.zone, key) and not placeHidden(key) then return key end
    end
  end
  return nil
end

-- the zone a quest is filed under: its name, its key, its map (a link to its place page when it is a zone). A quest
-- whose own zone is a closed place (8181 Confront Yeh'kinya: Zul'Gurub) is filed where it is taken (its giver's
-- zone), else under no zone: nothing names or opens a hidden place.
function WQ.zoneOf(q, env)
  if not isTable(q) then return nil end
  local key = q.home
  if not key then return nil end
  if placeHidden(key) then
    key = WQ.takenZone(q)
    if not key then return nil end
  end
  local d = DB()
  local z = d and call(d.zone, key, env and env.side) or nil
  local B = NS.Box
  local name = (isTable(B) and call(B.zoneName, key, env)) or (z and z.name) or nil
  if name == tostring(key) then name = nil end
  return { key = key, name = name, map = z and z.map, kind = z and z.kind }
end

-- one spot of a creature or object: the quest's zone map first, else its first good spawn -> { map, x, y, zone }
local function spotOf(rec, zoneMap, env)
  local M = NS.Model
  if not (isTable(M) and isTable(rec)) then return nil end
  local m, x, y
  if zoneMap then x, y = call(M.spotOn, rec, zoneMap) if x then m = zoneMap end end
  if not m then m, x, y = call(M.firstSpot, rec) end
  if not (m and x and y) then return nil end
  if placeHidden("m" .. tostring(m)) then return nil end   -- a spot inside a closed place is not named
  local d = DB()
  local z = d and call(d.zone, "m" .. tostring(m)) or nil
  local zone = z and z.name
  if not zone and isFn(env and env.mapInfo) then
    local info = call(env.mapInfo, m)
    zone = isTable(info) and info.name or nil
  end
  return { map = m, x = x, y = y, zone = zone or ("map " .. tostring(m)) }
end
WQ.spotOf = spotOf

-- who starts or ends a quest: { kind, id, name, link, note } per creature, object, item
function WQ.people(ref, env, zoneMap, kinds)
  local out = {}
  local side = env and env.side
  for _, k in ipairs(kinds or { "npc", "object", "item" }) do
    for _, id in ipairs(list(isTable(ref) and ref[k] or nil)) do
      local e = { kind = k, id = id }
      if k == "npc" then
        local r = npcRec(id, side)
        e.name = r and r.name or ("creature " .. tostring(id))
        if not hidden("creature", id) then e.link = { kind = "creature", id = id } end
        e.spot = spotOf(r, zoneMap, env)
      elseif k == "object" then
        local r = objRec(id, side)
        e.name = r and r.name or ("object " .. tostring(id))
        e.note = "an object"
        e.spot = spotOf(r, zoneMap, env)
      else
        local name, q = itemInfo(id)
        e.name, e.quality, e.note = name, q, "an item"
        if not hidden("item", id) then e.link = { kind = "item", id = id, quality = q } end
        e.carried = true
      end
      out[#out + 1] = e
    end
  end
  return out
end
local function peopleText(P)
  if #P == 0 then return nil end
  local t = {}
  for i, p in ipairs(P) do t[i] = p.name .. (p.note and (" (" .. p.note .. ")") or "") end
  return concat(t, ", ")
end
WQ.peopleText = peopleText

---------------------------------------------------------------------------------------------------------------
-- The facts of one quest page (read per id; nothing builds an index)
---------------------------------------------------------------------------------------------------------------

-- how many of each objective: the game's own quest record (the Compendium part's objectives: the quest cache "G",
-- EG Link's copy "F"); nil without the part
function WQ.counts(id)
  local C = part("Compendium")
  if not (C and isFn(C.objectives)) then return nil end
  local rows = call(C.objectives, id)
  if not isTable(rows) then return nil end
  local by = { kind = {}, n = {} }
  for _, r in ipairs(rows) do
    if isTable(r) then
      local k = r.kind == "monster" and "npc" or (r.kind == "gameobject" and "object" or r.kind)
      if r.object then by.kind[tostring(k) .. ":" .. tostring(r.object)] = r end
      if r.n then by.n[r.n] = r end
    end
  end
  return by
end

-- the objectives as rows: { kind, word, id, name, link, count, mark, from = { names }, fromLink, spot, where }
local function objectiveRows(q, env, zoneMap, counts)
  local out = {}
  local side = env and env.side
  for i, o in ipairs(list(q.objectives)) do
    if isTable(o) then
      local r = { kind = o.kind, word = WQ.KIND_WORD[o.kind] or tostring(o.kind or ""), id = o.id, text = o.text, n = i }
      if o.kind == "npc" or o.kind == "credit" then
        local rec = o.id and npcRec(o.id, side) or nil
        r.name = rec and rec.name or o.text
        if o.id and rec and not hidden("creature", o.id) then r.link = { kind = "creature", id = o.id } end
        r.spot = spotOf(rec, zoneMap, env)
      elseif o.kind == "object" then
        local rec = o.id and objRec(o.id, side) or nil
        r.name = rec and rec.name or o.text
        r.spot = spotOf(rec, zoneMap, env)
      elseif o.kind == "item" then
        local name, quality = itemInfo(o.id)
        r.name, r.quality = name, quality
        if o.id and not hidden("item", o.id) then r.link = { kind = "item", id = o.id, quality = quality } end
        -- the creatures and objects that give it (DB's item record: its droppers), the first four
        local d = DB()
        local it = d and call(d.item, o.id, side) or nil
        local from = {}
        for _, nid in ipairs(list(it and it.drops)) do
          if not hidden("creature", nid) then
            local nr = npcRec(nid, side)
            from[#from + 1] = { kind = "npc", id = nid, name = nr and nr.name or ("creature " .. tostring(nid)), rec = nr }
          end
        end
        for _, oid in ipairs(list(it and it.objects)) do
          local orr = objRec(oid, side)
          from[#from + 1] = { kind = "object", id = oid, name = orr and orr.name or ("object " .. tostring(oid)), rec = orr }
        end
        r.from = from
        if from[1] then r.spot = spotOf(from[1].rec, zoneMap, env) end
      elseif o.kind == "rep" then
        r.name = o.id and factionName(o.id) or nil
        -- no link to a faction the Compendium part leaves out (its hidden("faction", id), fourth round)
        if o.id and not hidden("faction", o.id) then r.link = { kind = "faction", id = o.id } end
        r.amount = tonumber(o.n)
      else
        r.name = o.text
      end
      -- how many: the game's own record (by kind and thing, else by the objective's place in the list)
      if counts and (o.kind == "npc" or o.kind == "item" or o.kind == "object" or o.kind == "credit") then
        local c = counts.kind[(o.kind == "credit" and "npc" or o.kind) .. ":" .. tostring(o.id)] or counts.n[i]
        if c and tonumber(c.amount) then r.count, r.mark = tonumber(c.amount), c.mark or "G" end
      end
      r.needsCount = (o.kind == "npc" or o.kind == "item" or o.kind == "object") and r.count == nil
      out[#out + 1] = r
    end
  end
  return out
end
WQ.objectiveRows = objectiveRows

-- the quest's own text (the Text part): { { head, text, mark } } Description, Progress, Completion
function WQ.texts(id, env)
  local T = part("Text")
  local t = T and isFn(T.quest) and call(T.quest, id) or nil
  if not isTable(t) then return {} end
  local from = list(t.from)
  local B = NS.Box
  local who = isTable(B) and call(B.reader, env) or nil
  local out = {}
  for _, p in ipairs({ { "details", "Description" }, { "progress", "Progress" }, { "reward", "Completion" } }) do
    local s = t[p[1]]
    if type(s) == "string" and s ~= "" then
      if isTable(B) and isFn(B.readerText) then s = B.readerText(s, who) or s end
      local f = from[p[1]]
      out[#out + 1] = { head = p[2], text = (s:gsub("\r", "")), mark = f == "old" and "~" or ((f == "record") and "G" or nil) }
    end
  end
  return out
end

-- the chain: exactly the one Candle's own quest page shows (Box.chainBlocks, every step unfolded: any chain, named or
-- not, other races' and classes' variants of a step left out by Model.distinct as there) -> { name (nil when Candle
-- names none), estimate, steps = { { num, ids, here, state } }, at, n, key } | nil
local ALL_OPEN = setmetatable({}, { __index = function() return true end })   -- every list of alternatives unfolded
function WQ.chain(id, env)
  local B = NS.Box
  if not (isTable(B) and isFn(B.chainBlocks)) then return nil end
  local blocks = call(B.chainBlocks, id, env, true, { lists = ALL_OPEN })
  local head = isTable(blocks) and blocks[1] or nil
  if not (isTable(head) and head.kind == "chain") then return nil end
  local steps, cur, leads = {}, nil, {}
  for i = 2, #blocks do
    local b = blocks[i]
    if isTable(b) then
      if b.kind == "step" then
        cur = { num = b.num, ids = { b.quest }, here = b.here == true, state = b.state }
        steps[#steps + 1] = cur
      elseif b.kind == "group" and b.role then
        -- a lead-in, or another chain met here (M1-056): not a step
        cur = nil
      elseif b.kind == "qitem" and b.list == "chain:lead" then
        leads[#leads + 1] = b.quest
      elseif b.kind == "group" then
        cur = { num = b.num, ids = {}, here = b.here == true, state = b.state, list = "chain:" .. tostring(b.num) }
        steps[#steps + 1] = cur
      elseif b.kind == "qitem" and cur and cur.list and b.list == cur.list then
        cur.ids[#cur.ids + 1] = b.quest
      end
    end
  end
  if #steps < 2 then return nil end
  local name, estimate
  if head.named and type(head.text) == "string" and head.text ~= "" then
    estimate = head.text:find(" ~$") ~= nil
    name = estimate and head.text:sub(1, -3) or head.text
  end
  return { name = name, estimate = estimate or nil, steps = steps, at = head.at, n = #steps, leads = leads,
    key = head.key or ("q" .. tostring(id)) }
end

-- the giver's other quests: the Compendium part's ready-made list (one decode), else WikiData's creature facts
-- (found in slices: the page's only waiting block). -> ids | nil (still gathering), work | nil
function WQ.otherIds(gid, id, env)
  local C = part("Compendium")
  local current = C and isFn(C.listsCurrent) and call(C.listsCurrent)
  if C and current and isFn(C.questsOf) then
    local rows = call(C.questsOf, "npc", gid)
    if isTable(rows) then
      local out = {}
      for _, r in ipairs(rows) do
        if isTable(r) and r.role == "starts" and r.quest ~= id then out[#out + 1] = r.quest end
      end
      return out
    end
  end
  local WD = NS.WikiData
  if not (isTable(WD) and isFn(WD.creature)) then return {} end
  local f = WD.creature(gid, { side = env.side == "H" and "H" or "A" })
  if not isTable(f) then return {} end
  if not f.ready then return nil, f end
  local out = {}
  for _, r in ipairs(list(f.quests)) do
    if isTable(r) and r.role == "starts" and r.quest ~= id then out[#out + 1] = r.quest end
  end
  return out
end

-- everything the page shows. opts.now: WikiData's facts finished at once (tests)
function WQ.facts(id, env, opts)
  env = env or WQ.env()
  opts = opts or EMPTY
  local f = { id = id, env = env }
  local q = questRec(id, env.side)
  f.q = q
  if not q then return f end
  f.name = WQ.questName(id, env)
  f.zone = WQ.zoneOf(q, env)
  local zmap = f.zone and f.zone.map
  f.givers = WQ.people(q.starts, env, zmap)
  f.enders = WQ.people(q.ends, env, zmap, { "npc", "object" })
  f.counts = WQ.counts(id)
  f.objectives = objectiveRows(q, env, zmap, f.counts)
  f.chain = WQ.chain(id, env)
  f.texts = WQ.texts(id, env)
  -- the character's own state: Rules.state, the game winning over an overruled done mark (Model.gameWins)
  local M, R = NS.Model, NS.Rules
  local envS = isTable(M) and call(M.gameWins, id, env) or env
  if isTable(R) then f.state = call(R.state, q, envS or env) end
  -- the label only when the game does not vouch for the quest (in the log or handed in: Model.notInGameNote's rule)
  f.notInGame = isTable(M) and call(M.notInGameNote, id, env) and call(M.notInGame, id) or nil
  -- what it needs first (Chains.before) and opens (Chains.after)
  local C = NS.Chains
  if isTable(C) then
    f.before = call(C.before, id, env)
    f.after = call(C.after, id, env.side)
  end
  -- "Getting there": to the giver before it is taken, to the turn-in while held; none once done (Box.thereLine)
  local held = isTable(env.log) and env.log[id] ~= nil
  if f.state ~= "done" then
    local P = held and f.enders or f.givers
    for _, p in ipairs(P) do
      if p.spot then
        local B = NS.Box
        local line = isTable(B) and call(B.thereLine, p.spot, env) or nil
        if isTable(line) and type(line.text) == "string" then f.there = line.text end
        break
      end
    end
  end
  -- the giver's other quests (the first creature that gives it)
  local g = nil
  for _, p in ipairs(f.givers) do if p.kind == "npc" then g = p break end end
  f.giver = g
  if g then
    local ids, work = WQ.otherIds(g.id, id, env)
    if work and opts.now then
      local WD = NS.WikiData
      for _ = 1, 100000 do if work.ready or work.cancelled then break end WD.step() end
      ids, work = WQ.otherIds(g.id, id, env)
    end
    f.others, f.otherWork = ids, work
  end
  return f
end

---------------------------------------------------------------------------------------------------------------
-- The quest page
---------------------------------------------------------------------------------------------------------------

local function questLinkRow(r) return { kind = "quest", id = r.id } end
local function chainText(id, env)
  local c = WQ.chain(id, env)
  if not c or not c.at then return nil end
  return "step " .. c.at .. " of " .. c.n
end

-- a link column's text in the list's plain ink on a row where it opens nothing (an area, an object, "no data yet"):
-- only a real link is coloured as one (WikiList: a column's colour(row), else the link colour)
local function plainInk()
  local Sk = NS.Skin
  local C = isTable(Sk) and Sk.C or nil
  return isTable(C) and (C.ink or C.text) or nil
end
local function plainUnless(has)
  return function(r) if has(r) then return nil end return plainInk() end
end
WQ.plainUnless = plainUnless

WQ.OBJ_COLUMNS = {
  { key = "word", title = "Kind", width = 80 },
  { key = "what", title = "Objective", kind = "link", min = 170, flex = 1,
    text = function(r) return r.whatText end, value = function(r) return r.whatText end,
    colour = plainUnless(function(r) return r.link end) },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
}
WQ.OBJ_COLUMNS_FROM = {}
for i, c in ipairs(WQ.OBJ_COLUMNS) do WQ.OBJ_COLUMNS_FROM[i] = c end
WQ.OBJ_COLUMNS_FROM[#WQ.OBJ_COLUMNS_FROM + 1] = { key = "from", title = "Comes from", kind = "link", min = 120, flex = 0.8,
  drop = 1, text = function(r) return r.fromText end, value = function(r) return r.fromText end,
  colour = plainUnless(function(r) return r.fromLink end) }
WQ.ITEM_COLUMNS = {
  { key = "name", title = "Quest item", kind = "link", min = 150, flex = 0.6, quality = true,
    withIcon = function(r) return { item = r.item } end },
  { key = "note", title = "Note", min = 150, flex = 1 },
}
WQ.WHERE_COLUMNS = {
  { key = "step", title = "Step", width = 76 },
  { key = "who", title = "Who or what", kind = "link", min = 160, flex = 1,
    colour = plainUnless(function(r) return r.link end) },
  { key = "zone", title = "Zone", kind = "link", min = 110, flex = 0.5, text = function(r) return r.zone or nd() end,
    value = function(r) return r.zone end, colour = plainUnless(function(r) return r.map end) },
  { key = "at", title = "Map", width = 76, align = "RIGHT", text = function(r) return r.at or "" end },
}
WQ.CHAIN_COLUMNS = {
  { key = "step", title = "Step", width = 56, align = "RIGHT", sortable = false },
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, sortable = false,
    colour = plainUnless(function(r) return not r.here end) },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT", sortable = false,
    text = function(r) return r.level and tostring(r.level) or "" end },
  { key = "giver", title = "Giver", kind = "link", min = 120, flex = 0.6, sortable = false,
    text = function(r) return r.giver or "none" end, colour = plainUnless(function(r) return r.giverId end) },
  { key = "zone", title = "Zone", min = 90, flex = 0.4, drop = 1, sortable = false },
}
WQ.OTHER_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1 },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or "" end },
  { key = "side", title = "Side", width = 70 },
  { key = "chain", title = "Chain", width = 90, text = function(r) return r.chain or "none" end },
}

local function where(r) return r.spot and r.spot.zone or nil end
local function xy(s) return s and format("%.0f, %.0f", s.x, s.y) or nil end

-- the chain table: the quests that lead into it ("before"), then every step (alternatives share a step number)
function WQ.chainRows(f)
  local env, q, c = f.env, f.q, f.chain
  local zoneName = f.zone and f.zone.name
  local rows = {}
  local inChain = {}
  for _, s in ipairs(c and c.steps or EMPTY) do for _, x in ipairs(s.ids) do inChain[x] = true end end
  local function row(step, qid, here)
    local r = questRec(qid, env.side)
    if not r or questHidden(qid, env) then return end
    local g
    for _, n in ipairs(list(r.starts and r.starts.npc)) do g = n break end
    local gr = g and npcRec(g, env.side) or nil
    local z = WQ.zoneOf(r, env)
    local zn = z and z.name or nil
    rows[#rows + 1] = { step = step, id = qid, name = WQ.questName(qid, env), here = here or nil, level = r.level,
      giver = gr and gr.name or nil, giverId = (gr and g and not hidden("creature", g)) and g or nil,
      zone = (zn and zn ~= zoneName) and zn or "",
      sideNote = (r.side and r.side ~= q.side) and sideWord(r.side) or nil }
  end
  -- lead-ins: the chain's (Chains.line: of its first step and of this quest), else this quest's own breadcrumbs
  local before, bseen = {}, {}
  for _, b in ipairs(c and c.leads or EMPTY) do if not bseen[b] then bseen[b] = true before[#before + 1] = b end end
  for _, b in ipairs(list(q.breadcrumbs)) do if not bseen[b] then bseen[b] = true before[#before + 1] = b end end
  for _, b in ipairs(before) do if not inChain[b] then row("before", b, b == f.id) end end
  for _, s in ipairs(c and c.steps or EMPTY) do
    for _, x in ipairs(s.ids) do row(tostring(s.num), x, x == f.id) end
  end
  return rows
end

function WQ.model(f, opts)
  f = isTable(f) and f or {}
  opts = isTable(opts) and opts or EMPTY
  local q, env, id = f.q, f.env or WQ.env(), f.id
  if not q then
    return { title = "Not in the database", tag = "Quest",
      lead = "There is no quest " .. tostring(id) .. " in the database." }
  end
  local m = { title = f.name or q.name, tag = "Quest", sections = {}, notes = { WQ.MARKS_NOTE } }
  local zn = f.zone and f.zone.name
  local zoneIsPlace = f.zone and f.zone.kind == "zone" and f.zone.map
  local c = f.chain
  local stepText = (c and c.at) and ("step " .. c.at .. " of " .. c.n) or nil
  -- the sub line: Level 53 · needs level 50 · Horde · Western Plaguelands · step 1 of 8
  local sub = { "Level " .. (q.level == nil and "?" or (q.level < 0 and "scales" or tostring(q.level))),
    "needs level " .. (q.minLevel == nil and "?" or tostring(q.minLevel)), sideWord(q.side) }
  if zn then sub[#sub + 1] = zn end
  if stepText then sub[#sub + 1] = stepText end
  m.sub = concat(sub, SEP)

  -- the lead, from the data only
  local tag = type(q.tag) == "string" and q.tag:lower() or nil
  local side = q.side and (sideWord(q.side) .. " quest") or "quest for both sides"
  local w1 = (tag and (tag .. " ") or "") .. side
  local lead = (w1:match("^[aeiouAEIOU]") and "An " or "A ") .. w1
  local gt = peopleText(f.givers or EMPTY)
  if gt then lead = lead .. " from " .. gt end
  if zn then lead = lead .. ", filed under " .. zn end
  lead = lead .. "."
  if c and c.at then
    local last = c.steps[c.n]
    local lastName = (last and last.ids[1]) and WQ.questName(last.ids[1], env) or nil
    lead = lead .. " Step " .. c.at .. " of " .. c.n .. " in a chain that ends with "
      .. ((c.at == c.n or not lastName) and "this quest" or lastName)
    if not lead:find("[%.!?]$") then lead = lead .. "." end
  end
  if f.notInGame then lead = lead .. " Marked not in the game yet (" .. tostring(f.notInGame) .. ")." end
  if q.new then lead = lead .. " New in WoW Forever." end
  m.lead = lead

  -- the rewards: Experience, Money, Reputation on the fact line; each item its own row with its link, icon, quality
  local R = isTable(q.reward) and q.reward or nil
  local xp
  if type(q.xp) == "number" and q.xp > 0 then xp = marked(num(q.xp), WQ.SRC_MARK[q.xpSrc] or srcMark(q, "xp"))
  elseif q.xp == 0 then xp = "none" end
  local money
  if R and tonumber(R.money) and R.money > 0 then money = marked(W().money(R.money), srcMark(q, "reward"))
  elseif R then money = "none" end
  local line = { { "Experience", xp }, { "Money", money } }
  -- a faction the Compendium part leaves out (Zandalar Tribe, Brood of Nozdormu ...: its hidden("faction", id)) is
  -- left out of the rewards
  local reps = {}
  for _, rr in ipairs(list(q.repReward)) do
    if isTable(rr) and rr[1] and not hidden("faction", rr[1]) then reps[#reps + 1] = rr end
  end
  if #reps == 0 then line[#line + 1] = { "Reputation", "none" } end
  if #list(R and R.items) == 0 and #list(R and R.choices) == 0 then line[#line + 1] = { "Items", R and "none" or nil } end
  m.facts = { line }
  for _, rr in ipairs(reps) do
    if isTable(rr) and rr[1] then
      local v = tonumber(rr[2]) or 0
      m.facts[#m.facts + 1] = { { label = "Reputation", value = marked(factionName(rr[1]) .. " " .. (v > 0 and "+" or "") .. v,
        srcMark(q, "repReward")), link = { kind = "faction", id = rr[1] } } }
    end
  end
  local function itemFacts(label, items)
    for _, it in ipairs(list(items)) do
      if isTable(it) and it[1] and not hidden("item", it[1]) then
        local name, quality = itemInfo(it[1])
        local n = tonumber(it[2]) or 1
        m.facts[#m.facts + 1] = { { label = label, value = name .. (n > 1 and (" x" .. n) or ""), icon = { item = it[1] },
          link = { kind = "item", id = it[1], quality = quality } } }
      end
    end
  end
  itemFacts("Items", R and R.items)
  itemFacts("Choice of", R and R.choices)

  local S = m.sections
  -- Objectives: the objective text, then each objective with how many and what gives it, then the quest items
  local O = f.objectives or EMPTY
  local anyFrom, anyCount, anyCountKind = false, false, false
  for _, o in ipairs(O) do
    if o.from and #o.from > 0 then anyFrom = true end
    if o.count then anyCount = true end
    if o.kind == "npc" or o.kind == "item" or o.kind == "object" then anyCountKind = true end
  end
  local text = isTable(NS.Box) and isFn(NS.Box.readerText) and q.text and NS.Box.readerText(q.text, NS.Box.reader(env)) or q.text
  if type(text) == "string" and text ~= "" then
    S[#S + 1] = { title = "Objectives", kind = "text", text = text:gsub("\r", "") }
  end
  local orows = {}
  for _, o in ipairs(O) do
    local name = o.name
    local t
    if o.kind == "rep" then
      t = (name or nd()) .. (o.amount and (" to " .. num(o.amount)) or "")
    elseif o.kind == "area" or o.kind == "spell" then
      t = name or o.text or nd()
    else
      t = (o.count and (o.count .. " x ") or "") .. (name or nd())
      if o.needsCount and f.counts ~= nil then t = t .. "   how many: " .. nd() end
    end
    local from
    if o.from and #o.from > 0 then
      local names = {}
      for i = 1, min(4, #o.from) do names[i] = o.from[i].name end
      from = concat(names, ", ") .. (#o.from > 4 and (" +" .. (#o.from - 4)) or "")
    end
    orows[#orows + 1] = { word = o.word, whatText = t, mark = o.count and o.mark or nil, fromText = anyFrom and (from or "none") or nil,
      link = o.link, fromLink = (o.from and o.from[1] and o.from[1].kind == "npc") and { kind = "creature", id = o.from[1].id } or nil }
  end
  local objNote
  if anyCountKind and not anyCount then
    objNote = "How many of each: the game's own quest records hold no count for this quest (no data yet); the objective text may say it."
  elseif anyCount then
    objNote = "How many: the game's own quest record (G: our copy of the quest cache; F: EG Link's copy, for quests ours lacks)."
  end
  S[#S + 1] = { title = (#S == 0) and "Objectives" or nil, kind = "list", rows = orows, limit = WQ.LIMIT,
    columns = anyFrom and WQ.OBJ_COLUMNS_FROM or WQ.OBJ_COLUMNS, note = objNote,
    link = function(r, key) if key == "from" then return r.fromLink end return r.link end }
  -- the quest items: the one handed over when it is taken, the ones it needs that are no objective
  local irows = {}
  local objItem = {}
  for _, o in ipairs(O) do if o.kind == "item" and o.id then objItem[o.id] = true end end
  local function addItem(iid, note)
    if not iid or hidden("item", iid) then return end
    local name, quality = itemInfo(iid)
    irows[#irows + 1] = { item = iid, name = name, quality = quality, note = note }
  end
  if q.sourceItem then addItem(q.sourceItem, "handed over when the quest is taken") end
  for _, n in ipairs(list(q.needItems)) do if not objItem[n] and n ~= q.sourceItem then addItem(n, "needed") end end
  if #irows > 0 then
    S[#S + 1] = { kind = "list", rows = irows, columns = WQ.ITEM_COLUMNS, limit = WQ.LIMIT, noTitle = true,
      link = function(r) return { kind = "item", id = r.item, quality = r.quality } end, itemOf = function(r) return r.item end }
  end

  -- Where it is taken, done and handed in
  local wrows = {}
  local function peopleRows(step, P)
    for _, p in ipairs(P) do
      if p.carried then
        wrows[#wrows + 1] = { step = step, who = p.name .. " (an item)", link = p.link, zone = "carried, not a place" }
      else
        local s = p.spot
        wrows[#wrows + 1] = { step = step, who = p.name .. (p.note and (" (" .. p.note .. ")") or ""), link = p.link,
          zone = s and s.zone or nil, map = s and s.map, at = xy(s) }
      end
    end
  end
  peopleRows("Take it", f.givers or EMPTY)
  local anyObjPlace = false
  for _, o in ipairs(O) do
    if o.kind ~= "rep" and o.kind ~= "spell" and o.kind ~= "credit" then
      local s = o.spot
      local what = o.kind == "area" and (o.name or o.text) or (o.name or nil)
      wrows[#wrows + 1] = { step = "Objective", who = what or nd(), link = o.link, zone = s and s.zone or nil,
        map = s and s.map, at = xy(s) }
      anyObjPlace = true
    end
  end
  peopleRows("Hand in", f.enders or EMPTY)
  S[#S + 1] = { title = "Where it is taken, done and handed in", kind = "list", rows = wrows, columns = WQ.WHERE_COLUMNS,
    limit = WQ.LIMIT,
    note = anyObjPlace and "Objective places are the spawn points of the creatures and objects named (for an item, those that give it)." or nil,
    link = function(r, key)
      if key == "zone" then return r.map and { kind = "place", id = r.map } or nil end
      return r.link
    end }
  -- Getting there (Travel.lua, in words): only when Travel answers
  if f.there then S[#S + 1] = { kind = "text", text = f.there } end

  -- the chain, with the quests that lead into it
  local crows = WQ.chainRows(f)
  if (c and c.n > 1) or #crows > 1 then
    local opens = {}
    local inChain = {}
    for _, s in ipairs(c and c.steps or EMPTY) do for _, x in ipairs(s.ids) do inChain[x] = true end end
    for _, o in ipairs(list(f.after)) do
      if not inChain[o] and not questHidden(o, env) and questRec(o, env.side) then opens[#opens + 1] = WQ.questName(o, env) end
    end
    local hasBefore = false
    for _, r in ipairs(crows) do if r.step == "before" then hasBefore = true end end
    -- titled by Candle's chain name, else (as the prototype) by the chain's last quest
    local cname = c and c.name and (c.name .. (c.estimate and " ~" or "")) or nil
    if c and not cname then
      local last = c.steps[c.n]
      cname = (last and last.ids[1]) and WQ.questName(last.ids[1], env) or nil
    end
    S[#S + 1] = { title = "Chain" .. (cname and (": " .. cname) or ""), kind = "list",
      rows = crows, columns = WQ.CHAIN_COLUMNS, limit = WQ.LIMIT,
      expandText = function(t) return "show all " .. num(t) .. " quests" end,
      note = (hasBefore and "Quests marked before lead here and are optional. " or "")
        .. (#opens > 0 and ("Handing this in also opens " .. concat(opens, ", ") .. ". ") or "")
        .. "Steps follow the database's quest links.",
      link = function(r, key)
        if key == "giver" then return r.giverId and { kind = "creature", id = r.giverId } or nil end
        if r.here then return nil end
        return { kind = "quest", id = r.id }
      end }
  end

  -- the quest's own text
  local T = f.texts or EMPTY
  for i, t in ipairs(T) do
    S[#S + 1] = { title = i == 1 and "Quest text" or nil, kind = "text",
      text = marked(t.head, t.mark) .. "\n" .. t.text }
  end

  -- other quests from the same giver (the prototype's 12, by level)
  local g = f.giver
  if g then
    local title = "Other quests from " .. g.name
    if f.others == nil then
      S[#S + 1] = { title = title, kind = "list", rows = EMPTY, columns = WQ.OTHER_COLUMNS, loading = true }
    elseif #f.others > 0 then
      local rows = {}
      for _, oid in ipairs(f.others) do
        local r = questRec(oid, env.side)
        local M = NS.Model
        if r and not questHidden(oid, env) and not (isTable(M) and call(M.notInGameHidden, oid, env)) then
          rows[#rows + 1] = { id = oid, name = WQ.questName(oid, env), level = r.level, side = sideWord(r.side),
            chain = chainText(oid, env) }
        end
      end
      table.sort(rows, function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
      end)
      for i = #rows, WQ.OTHER_MAX + 1, -1 do rows[i] = nil end
      if #rows > 0 then
        S[#S + 1] = { title = title, kind = "list", rows = rows, columns = WQ.OTHER_COLUMNS, limit = WQ.OTHER_MAX,
          link = questLinkRow }
      end
    end
  end

  -- the info box: the giver's place, Quest, People, Chain
  local p0
  for _, p in ipairs(f.givers or EMPTY) do if p.spot then p0 = p break end end
  local box = {}
  local d = q
  local qrows = { { "Level", q.level and (q.level < 0 and "scales" or tostring(q.level)) or nil },
    { "Needs", "level " .. (q.minLevel == nil and "?" or tostring(q.minLevel)) .. (q.maxLevel and (" to " .. q.maxLevel) or "") },
    { "Side", sideWord(q.side) }, { "Type", tagWord(q.tag) } }
  local function repNeed(r, word, below)
    if not (isTable(r) and r[1] and tonumber(r[2])) or hidden("faction", r[1]) then return end
    local v = tonumber(r[2])
    qrows[#qrows + 1] = { label = "Reputation", value = factionName(r[1]) .. " " .. word .. " " .. num(v) .. " ("
      .. WQ.standOf(below and (v - 1) or v) .. ")", link = { kind = "faction", id = r[1] } }
  end
  repNeed(d.minRep, "at least", false)
  repNeed(d.maxRep, "below", true)
  local cls = classList(q.classes)
  if #cls > 0 then qrows[#qrows + 1] = { "Class", concat(cls, ", ") } end
  if q.new then qrows[#qrows + 1] = { "New in Forever", "yes" } end
  if f.notInGame then qrows[#qrows + 1] = { "In the game", "not yet" } end
  qrows[#qrows + 1] = { "Quest id", tostring(id) }
  -- the character's own state (Rules.state through the env: done, in the log, can take, ...)
  local B = NS.Box
  if f.state then
    local word = isTable(B) and call(B.stateWord, f.state, q.minLevel) or tostring(f.state)
    if f.state == "active" and isTable(env.log) and env.log[id] == "failed" then word = "Failed" end
    qrows[#qrows + 1] = { "You", word }
  end
  box[#box + 1] = { title = "Quest", rows = qrows }
  local giverRow
  local G1 = (f.givers or EMPTY)[1]
  if G1 then giverRow = { label = "Giver", value = peopleText(f.givers), link = (#f.givers == 1) and G1.link or nil }
  else giverRow = { "Giver", nil } end
  local E1 = (f.enders or EMPTY)[1]
  local endRow
  if E1 and G1 and E1.id == G1.id and E1.kind == G1.kind and #f.enders == 1 then endRow = { "Hand in to", "the same" }
  elseif E1 then endRow = { label = "Hand in to", value = peopleText(f.enders), link = (#f.enders == 1) and E1.link or nil }
  else endRow = { "Hand in to", nil } end
  box[#box + 1] = { title = "People", rows = { giverRow, endRow } }
  -- Chain: the step, the quest before it (else what it needs: Chains.before), what else it needs, the next
  local before, also = nil, {}
  if c and c.at and c.at > 1 then
    local prev = c.steps[c.at - 1]
    before = prev and prev.ids[1]
  end
  for _, s in ipairs(list(f.before)) do
    local qid = isTable(s) and (s.id or (isTable(s.any) and s.any[1] and s.any[1].id)) or nil
    if qid and qid ~= before and qid ~= id then also[#also + 1] = qid end
  end
  local needs = {}
  for _, x in ipairs(list(q.preAll)) do needs[#needs + 1] = math.abs(x) end
  for _, x in ipairs(list(q.preAny)) do needs[#needs + 1] = math.abs(x) end
  local direct = {}
  for _, x in ipairs(needs) do if x ~= before and not questHidden(x, env) then direct[#direct + 1] = x end end
  local opensAny = not c and (tonumber(q.next) or (isTable(q.opens) and q.opens[1])) or nil
  if (c and c.n > 1) or #direct > 0 or opensAny then
    local rows = {}
    if c and c.at then rows[#rows + 1] = { "Step", c.at .. " of " .. c.n } end
    if before then rows[#rows + 1] = { label = "Before", value = WQ.questName(before, env), link = { kind = "quest", id = before } }
    elseif #direct > 0 then
      rows[#rows + 1] = { label = "Before", value = WQ.questName(direct[1], env), link = { kind = "quest", id = direct[1] } }
      table.remove(direct, 1)
    else rows[#rows + 1] = { "Before", "none" } end
    for _, x in ipairs(direct) do
      rows[#rows + 1] = { label = "Also needs", value = WQ.questName(x, env), link = { kind = "quest", id = x } }
    end
    local nextId = (c and c.at and c.steps[c.at + 1]) and c.steps[c.at + 1].ids[1] or nil
    if not nextId and not c then
      local nx = tonumber(q.next) or (isTable(q.opens) and tonumber(q.opens[1])) or nil
      if nx and not questHidden(nx, env) then nextId = nx end
    end
    if nextId then rows[#rows + 1] = { label = "Next", value = WQ.questName(nextId, env), link = { kind = "quest", id = nextId } }
    else rows[#rows + 1] = { "Next", "none" } end
    box[#box + 1] = { title = "Chain", rows = rows }
  end
  m.infobox = { groups = box,
    picture = p0 and { zone = p0.spot.zone, map = p0.spot.map, x = p0.spot.x, y = p0.spot.y,
      label = p0.spot.zone } or nil }   -- the picture draws the place's numbers itself
  return m
end

-- the zone a quest page sits under (its crumb: the table of that zone)
function WQ.crumbs(id)
  local env = WQ.env()
  local q = questRec(tonumber(id), env.side)
  local z = q and WQ.zoneOf(q, env)
  if z and z.name then return { { text = z.name, kind = "quests", variant = z.key } } end
  return {}
end

function WQ.name(id)
  local env = WQ.env()
  local q = questRec(tonumber(id), env.side)
  if not q then return nil end
  return WQ.questName(tonumber(id), env)
end

function WQ.build(id, variant, ctx)
  id = tonumber(id)
  if id and questHidden(id) then
    local q = questRec(id, WQ.side())
    return { title = q and q.name or ("Quest " .. tostring(id)), tag = "Quest", lead = W().HIDDEN }
  end
  local env = WQ.env()
  local f = WQ.facts(id, env)
  if f.otherWork then
    local WC = NS.WikiCreature
    if isTable(WC) and isFn(WC.workOf) then W().wait(WC.workOf(f.otherWork)) end
  end
  return WQ.model(f)
end

---------------------------------------------------------------------------------------------------------------
-- The section's own page: every quest in a table (the prototype's quests:0), its filters as pickers
---------------------------------------------------------------------------------------------------------------

-- the filters (the prototype's FL: Level, Side, Type, State, List), each a picker row (the Compendium has no popup)
WQ.FILTERS = {
  { name = "lv", label = "Level", options = { { key = "0", label = "Any level" }, { key = "low", label = "1 to 29" },
    { key = "mid", label = "30 to 49" }, { key = "top", label = "50 to 60" } } },
  { name = "sd", label = "Side", options = { { key = "H", label = "Horde and both" }, { key = "A", label = "Alliance and both" },
    { key = "all", label = "Either side" } } },
  { name = "ty", label = "Type", options = { { key = "0", label = "Any type" }, { key = "normal", label = "Normal" },
    { key = "elite", label = "Elite" }, { key = "dungeon", label = "Dungeon" }, { key = "pvp", label = "PvP" } } },
  { name = "st", label = "State", options = { { key = "0", label = "Any state" }, { key = "log", label = "In log" },
    { key = "ready", label = "Ready to hand in" } } },
  { name = "ni", label = "List", options = { { key = "0", label = "In the game" }, { key = "nig", label = "Not in the game yet" } } },
}
WQ.LEVELS = { low = { 1, 29 }, mid = { 30, 49 }, top = { 50, 60 } }

-- the pickers offered: the List picker ("Not in the game yet") only without the Compendium part, which leaves every
-- marked quest out of the Compendium (KoboldDB.hidden): with it that choice could only ever be empty
local FILTERS_PART = {}
for _, fl in ipairs(WQ.FILTERS) do if fl.name ~= "ni" then FILTERS_PART[#FILTERS_PART + 1] = fl end end
function WQ.filters()
  local k = KDB()
  if k and isFn(k.hidden) then return FILTERS_PART end
  return WQ.FILTERS
end

-- the choices in force: the picks, else the defaults (the side: the character's and both)
function WQ.filterValues(picks, env)
  picks = isTable(picks) and picks or EMPTY
  local v = { ni = "0" }
  for _, fl in ipairs(WQ.filters()) do
    local p = picks[fl.name]
    local ok = false
    for _, o in ipairs(fl.options) do if o.key == p then ok = true end end
    v[fl.name] = ok and p or (fl.name == "sd" and WQ.side(env) or "0")
  end
  return v
end

-- the Query spec of the choices (zone: a zone key or nil)
function WQ.spec(v, zone)
  local f = {}
  if zone then f.zone = zone end
  if WQ.LEVELS[v.lv] then f.level = { WQ.LEVELS[v.lv][1], WQ.LEVELS[v.lv][2] } end
  if v.sd == "H" or v.sd == "A" then f.side = { v.sd, "both" } end
  if v.st == "log" then f.state = { "active" } elseif v.st == "ready" then f.state = { "ready" } end
  return { filters = f, sort = { key = "level" } }
end

-- the type filter (the prototype's: the quest's tag; Normal = none)
function WQ.typeOk(row, ty)
  if ty == "0" then return true end
  local t = isTable(row.q) and type(row.q.tag) == "string" and row.q.tag:lower() or "normal"
  return t == ty
end

local T = { rows = {}, ready = false }
WQ.tableState = T
function WQ.resetTable()
  if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
  T.rows, T.ready, T.job, T.sig, T.counts, T.countPos, T.ids, T.missing = {}, false, nil, nil, nil, nil, nil, nil
  T.restate, T.ver = nil, nil
end

-- the character's state moves (NS.envVersion: Game's quest events): the table, the board and a quest page are judged
-- again against it
function WQ.version()
  if not isFn(NS.envVersion) then return nil end
  local ok, v = pcall(NS.envVersion)
  return ok and v or nil
end

-- the quests whose own zone is a closed place, by the zone they are filed under instead (WQ.zoneOf): { [zoneKey] =
-- { ids }, homes = { [zoneKey] = { hidden zone keys } } }; a few quests (8181), read from the hidden places' own
-- lists once a side
local refiledBy = {}
function WQ.refiled(side)
  side = side == "H" and "H" or "A"
  local hit = refiledBy[side]
  if hit and hit.hiddenSeam == (KDB() and KDB().hidden or false) then return hit end
  local out = { homes = {}, hiddenSeam = KDB() and KDB().hidden or false }
  local d = DB()
  for _, key in ipairs(d and isFn(d.zones) and d.zones() or EMPTY) do
    if placeHidden(key) then
      local z = call(d.zone, key, side)
      for _, qid in ipairs(list(z and z.quests)) do
        local q = questRec(qid, side)
        if q and q.home == key and not hidden("quest", qid) then
          local to = WQ.takenZone(q)
          if to then
            out[to] = out[to] or {}
            table.insert(out[to], qid)
            out.homes[to] = out.homes[to] or {}
            local seen = false
            for _, h in ipairs(out.homes[to]) do if h == key then seen = true end end
            if not seen then table.insert(out.homes[to], key) end
          end
        end
      end
    end
  end
  refiledBy[side] = out
  return out
end

local function tableEnv(v)
  local env = WQ.env()
  if v and v.ni == "nig" then
    -- the marked quests are the list asked for: the settings' own switch (env.showNotInGame) lets them through the
    -- rule, and only marked ones are kept (Model.notInGameHidden itself is unchanged)
    local e = {}
    for k, x in pairs(env) do e[k] = x end
    e.showNotInGame = true
    env = e
  end
  return env
end

-- a row of Query's whose zone is a closed place: filed under the zone where it is taken (WQ.zoneOf)
local function refile(r, env)
  if not (r.zoneKey and placeHidden(r.zoneKey)) then return end
  local z = WQ.zoneOf(r.q, env)
  r.zoneKey, r.zoneName = z and z.key or nil, z and z.name or nil
end

-- the state column judged again (the character's state moved): Rules.state, as Query judges it, WQ.RESTATE_SLICE
-- rows a slice; no row is built again. With the State picker on, a row no longer in that state goes at the end.
WQ.RESTATE_SLICE = 400
local function restateStep()
  local R = NS.Rules
  local rows, env = T.rows, T.env
  local stop = min(#rows, T.restate + WQ.RESTATE_SLICE - 1)
  for i = T.restate, stop do
    local r = rows[i]
    if isTable(R) and isTable(r.q) then
      local st = call(R.state, r.q, env)
      if st then r.state = st end
    end
  end
  T.restate = stop + 1
  if T.restate <= #rows then return true end
  local want = T.v and (T.v.st == "log" and "active" or (T.v.st == "ready" and "ready")) or nil
  if want then
    local n = 0
    for i = 1, #rows do if rows[i].state == want then n = n + 1 rows[n] = rows[i] end end
    for i = #rows, n + 1, -1 do rows[i] = nil end
  end
  T.restate = nil
  return false
end

-- the side counts of the sub line: every quest in the game for each side (Model.notInGameHidden's rule)
local function countStep(env)
  local d = DB()
  if not (d and isFn(d.questIds)) then T.counts = { H = 0, A = 0 } return end
  if not T.ids then T.ids, T.countPos, T.countAcc = d.questIds(), 1, { H = 0, A = 0 } return end
  local M = NS.Model
  local stop = min(#T.ids, T.countPos + WQ.COUNT_SLICE - 1)
  for i = T.countPos, stop do
    local qid = T.ids[i]
    local q = d.quest(qid, env.side == "H" and "H" or "A")   -- the character's side's records only (Query decodes the same)
    if q and not questHidden(qid, env) and not (isTable(M) and call(M.notInGameHidden, qid, env)) then
      if q.side ~= "A" then T.countAcc.H = T.countAcc.H + 1 end
      if q.side ~= "H" then T.countAcc.A = T.countAcc.A + 1 end
    end
  end
  T.countPos = stop + 1
  if T.countPos > #T.ids then T.counts, T.ids = T.countAcc, nil end
end

-- one slice: the counts first, then Query's job (judged a slice a step; cancelled when the page is left)
function WQ.tableStep()
  if T.ready then
    if T.restate then return restateStep() end
    return false
  end
  local env = T.env or WQ.env()
  if not T.counts then countStep(env) return true end
  local job = T.job
  if not job then T.ready = true return false end
  local ok, done = pcall(job.step, job)
  if not ok then T.ready, T.err = true, done return false end
  if done then
    local rows = job:rows()
    if not rows then
      -- replaced or cancelled by someone else (Candle's own table started a job): judged again
      T.job = nil
      WQ.startJob(T.v, T.zone)
      return true
    end
    -- a zone's table also takes the quests filed under it because their own zone is closed (WQ.refiled), judged by
    -- Query with the same choices
    local extra = nil
    if T.zone then
      local rf = WQ.refiled(env.side)
      local ids = rf[T.zone]
      if ids and #ids > 0 and isTable(NS.Query) and isFn(NS.Query.start) then
        local spec = WQ.spec(T.v, nil)
        spec.filters.zone = rf.homes[T.zone]
        local okX, jx = pcall(NS.Query.start, spec, env, { keep = true, ids = ids })
        if okX and isTable(jx) then
          for _ = 1, 100 do if jx:step(math.huge) then break end end
          extra = jx:rows()
        end
      end
    end
    local out = {}
    local M = NS.Model
    for _, list_ in ipairs({ rows, extra or EMPTY }) do
      for _, r in ipairs(list_) do
        if WQ.typeOk(r, T.v.ty) and not questHidden(r.id, env)
          and (T.v.ni ~= "nig" or (isTable(M) and call(M.notInGame, r.id))) then
          refile(r, env)
          out[#out + 1] = r
        end
      end
    end
    -- no zone picked: the rows by zone, then level (the prototype's groups; here a Zone column)
    if not T.zone then
      table.sort(out, function(a, b)
        local za, zb = a.zoneName or "~", b.zoneName or "~"
        if za ~= zb then return za < zb end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
      end)
    end
    T.rows, T.ready = out, true
    return false
  end
  return true
end

function WQ.startJob(v, zone)
  local Q = NS.Query
  T.v, T.zone = v, zone
  T.ver, T.restate = WQ.version(), nil
  if not (isTable(Q) and isFn(Q.start)) then T.ready, T.missing = true, true return end
  local env = tableEnv(v)
  T.env = env
  local ok, job = pcall(Q.start, WQ.spec(v, zone), env, { keep = true })
  T.job = ok and job or nil
  if not ok then T.ready, T.err = true, job end
end

local function tableWork()
  return {
    step = WQ.tableStep,
    done = function() return T.ready and not T.restate end,
    cancel = function()
      -- rows judged whole stay (let go WQ.LIST_KEEP s later); a state check left half done goes on when back
      if T.ready then return end
      if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
      T.job, T.sig, T.ready = nil, nil, false
    end,
  }
end

-- the table's Objective cell (the prototype's): the first objective of the data, its count from the game's record,
-- "+N" for the others; nil when the data lists none
function WQ.firstObjective(q, env)
  local o = isTable(q) and list(q.objectives)[1] or nil
  if not isTable(o) then return nil end
  local side = env and env.side
  local name
  if o.kind == "npc" or o.kind == "credit" then local r = o.id and npcRec(o.id, side) name = r and r.name or o.text
  elseif o.kind == "object" then local r = o.id and objRec(o.id, side) name = r and r.name or o.text
  elseif o.kind == "item" then name = (itemInfo(o.id))
  elseif o.kind == "rep" then name = o.id and factionName(o.id) or nil
  else
    name = o.text
    if type(name) == "string" and #name > 30 then name = name:sub(1, 28) .. "..." end
  end
  if not name then return nil end
  local counts = (o.kind == "npc" or o.kind == "item" or o.kind == "object") and WQ.counts(q.id) or nil
  local c = counts and (counts.kind[o.kind .. ":" .. tostring(o.id)] or counts.n[1]) or nil
  if c and tonumber(c.amount) and tonumber(c.amount) > 1 then name = name .. " x" .. c.amount .. " " .. (c.mark or "G") end
  local n = #list(q.objectives)
  return name .. (n > 1 and ("  " .. W().faint("+" .. (n - 1))) or "")
end

-- same-named quests told apart (Model.taggedName), read once a row
local tagged = setmetatable({}, { __mode = "k" })
local function qText(r)
  local t = tagged[r]
  if not t then t = WQ.questName(r.id, T.env or WQ.env()) or r.name or ("quest " .. tostring(r.id)) tagged[r] = t end
  return t
end
local function firstItem(r)
  local it = r.items and r.items[1] or (r.choices and r.choices[1])
  return it and it[1] or nil
end
local tableLink   -- (row, key) -> the link a cell opens (below)
WQ.STATE_ICON = { ready = "Interface\\GossipFrame\\ActiveQuestIcon", active = "Interface\\GossipFrame\\IncompleteQuestIcon",
  take = "Interface\\GossipFrame\\AvailableQuestIcon" }
function WQ.stateIcon(r)
  if not isTable(r) then return nil end
  if r.state == "ready" then return WQ.STATE_ICON.ready end
  if r.state == "active" then return WQ.STATE_ICON.active end
  if r.sideKey and r.sideKey ~= "both" and r.sideKey ~= WQ.side(T.env) then return nil end
  return WQ.STATE_ICON.take
end
WQ.TABLE_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 160, flex = 1,
    -- M1-050: the state mark in front of the name, the prototype's qmark (quests.js): ready the game's "?", in the log
    -- the game's grey "?", another side's quest none (the prototype greys a "!": the game has no grey "!" file),
    -- else the game's "!" (~: the files are the Classic client's GossipFrame icons, not yet seen in Forever)
    withIcon = function(r) return WQ.stateIcon(r) end,
    text = function(r)
      local t = qText(r)
      if r.q and r.q.new then t = t .. "  " .. W().faint("new") end
      if T.v and T.v.ni == "nig" then t = t .. "  " .. W().faint("not in game") end
      return t
    end, value = qText, sort = function(r) return r.sortName end },
  { key = "level", title = "Level", kind = "number", width = 44, align = "RIGHT",
    value = function(r) return r.level end, text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "needs", title = "Needs", kind = "number", width = 46, align = "RIGHT",
    value = function(r) return r.minLevel end, text = function(r) return r.minLevel and tostring(r.minLevel) or nd() end },
  { key = "type", title = "Type", width = 66, drop = 3, sortable = true,
    value = function(r) return isTable(r.q) and type(r.q.tag) == "string" and r.q.tag or "" end,
    text = function(r)
      local t = tagWord(isTable(r.q) and r.q.tag or nil)
      local cls = isTable(r.q) and classList(r.q.classes) or EMPTY
      if #cls > 0 then t = t .. ", " .. concat(cls, ", ") .. " only" end
      return t
    end },
  { key = "objective", title = "Objective", min = 100, flex = 0.6, drop = 5, sortable = false,
    text = function(r)
      local e = T.env or WQ.env()
      local t = WQ.firstObjective(r.q, e)
      return t or nd()   -- none listed (talk to, deliver): "no data yet", as the prototype
    end },
  { key = "giver", title = "Giver", kind = "link", min = 100, flex = 0.6, drop = 4,
    value = function(r) return r.starts end, text = function(r) return r.starts or nd() end,
    colour = plainUnless(function(r) return tableLink(r, "giver") end) },
  { key = "reward", title = "Reward", kind = "link", min = 90, flex = 0.5, drop = 6, sortable = false,
    colour = plainUnless(function(r) return tableLink(r, "reward") end),
    text = function(r)
      if not r.rewardKnown then return nd() end
      local it, ch = r.items or EMPTY, r.choices or EMPTY
      if #it == 0 and #ch == 0 then return "none" end
      local t = ""
      if #it > 0 then t = (itemInfo(it[1][1])) .. (#it > 1 and (" +" .. (#it - 1)) or "") end
      if #ch > 0 then t = t .. (#it > 0 and ", " or "") .. "choice of " .. #ch end
      return t
    end },
  { key = "rep", title = "Reputation", min = 90, flex = 0.5, drop = 7,
    value = function(r) local v = WQ.visibleReps(r.rep) return v[1] and v[1].amount or nil end,
    text = function(r)
      local v = WQ.visibleReps(r.rep)
      local x = v[1]
      if not x then return "none" end
      return marked(x.name .. " " .. (x.amount > 0 and "+" or "") .. x.amount, srcMark(r.q, "repReward"))
        .. (#v > 1 and (" and " .. (#v - 1) .. " more") or "")
    end },
  { key = "xp", title = "XP", kind = "number", width = 62, align = "RIGHT", drop = 2,
    value = function(r) return isTable(r.q) and r.q.xp or nil end,
    text = function(r)
      local x = isTable(r.q) and r.q.xp
      if type(x) == "number" and x > 0 then return marked(num(x), WQ.SRC_MARK[r.q.xpSrc]) end
      if x == 0 then return "none" end
      return nd()
    end },
  { key = "money", title = "Money", kind = "money", width = 72, align = "RIGHT", drop = 1,
    value = function(r) return r.money end,
    text = function(r)
      if r.money == nil then return nd() end
      if r.money == 0 then return "none" end
      return W().money(r.money)
    end },
  { key = "state", title = "State", width = 58,
    value = function(r) local M = NS.Model return isTable(M) and isTable(M.STATE_ORDER) and M.STATE_ORDER[r.state] or 99 end,
    text = function(r)
      if WQ.STATE_CELL[r.state] then return WQ.STATE_CELL[r.state] end
      if r.sideKey and r.sideKey ~= "both" and r.sideKey ~= WQ.side(T.env) then return "Other side" end
      return "none"
    end },
}
WQ.TABLE_COLUMNS_ZONE = {}
for i, c in ipairs(WQ.TABLE_COLUMNS) do WQ.TABLE_COLUMNS_ZONE[i] = c end
table.insert(WQ.TABLE_COLUMNS_ZONE, 2, { key = "zone", title = "Zone", min = 90, flex = 0.5, drop = 8,
  value = function(r) return r.zoneName end, text = function(r) return r.zoneName or nd() end })

function tableLink(r, key)
  if key == "giver" then
    local g = r.giverKeys and r.giverKeys[1]
    local id = g and tonumber(g:match("^n:(%d+)$"))
    return (id and not hidden("creature", id)) and { kind = "creature", id = id } or nil
  end
  if key == "reward" then
    local iid = firstItem(r)
    if iid and not hidden("item", iid) then local _, qy = itemInfo(iid) return { kind = "item", id = iid, quality = qy } end
    return nil
  end
  return { kind = "quest", id = r.id }
end

function WQ.tableModel(picks, zone)
  local env = WQ.env()
  local v = WQ.filterValues(picks, env)
  local sig = concat({ v.lv, v.sd, v.ty, v.st, v.ni, tostring(zone) }, "|")
  if T.sig ~= sig then
    if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
    T.rows, T.ready, T.job, T.sig = {}, false, nil, sig
    WQ.startJob(v, zone)
  elseif T.ready and not T.restate then
    -- the character's state moved since the rows were judged: the state column again, in slices (no Query rerun)
    local ver = WQ.version()
    if ver ~= T.ver then T.ver, T.env, T.restate = ver, tableEnv(v), 1 end
  end
  local d = DB()
  local zname
  if zone then
    local B = NS.Box
    zname = isTable(B) and call(B.zoneName, zone, env) or tostring(zone)
  end
  local S = {}
  for _, fl in ipairs(WQ.filters()) do
    S[#S + 1] = { kind = "facts", facts = {}, picker = { name = fl.name, label = fl.label, options = fl.options,
      selected = v[fl.name] } }
  end
  local n = #T.rows
  local counted = T.ready and (num(n) .. " " .. (v.ni == "nig" and "marked not in the game yet" or (n == 1 and "quest" or "quests"))
    .. (zname and (" in " .. zname) or "")) or "..."
  S[#S + 1] = { kind = "facts", facts = { { { "Shown", counted } } } }
  S[#S + 1] = { kind = "list", rows = T.rows, columns = zone and WQ.TABLE_COLUMNS or WQ.TABLE_COLUMNS_ZONE, limit = 50,
    loading = (not T.ready) or nil, link = tableLink,
    empty = T.ready and ("No quest matches these filters" .. (zname and (" in " .. zname) or "") .. ".") or nil,
    expandText = function(t) return "show all " .. num(t) end,
    note = "Click a column title to sort; again to reverse. Marks: ~ the original game's number, not seen in WoW "
      .. "Forever \194\183 G read in game \194\183 W Wowhead. State comes from the quest log." }
  local sub
  if T.counts then
    sub = num(T.counts.H) .. " quests for the Horde, " .. num(T.counts.A) .. " for the Alliance" .. SEP
      .. (zname and ("quests filed under " .. zname) or "every zone")
  else
    sub = zname and ("quests filed under " .. zname) or "every zone"
  end
  if not (d and isFn(d.quest)) then sub = "Kobold DB's quest data is not loaded." end
  -- titled "Quests" with or without a zone, as the prototype (the zone is in the sub line; the trail is "Quests")
  return { title = "Quests", sub = sub, sections = S }
end

-- the table is let go a while after the player leaves it (its rows hold Query's rows: a few MB)
function WQ.tableLeft(now)
  local function free()
    local Wk = W()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if c and c.kind == "quests" then return end
    WQ.resetTable()
  end
  if now or not isFn(NS.after) then free() else NS.after(WQ.LIST_KEEP, free) end
end

---------------------------------------------------------------------------------------------------------------
-- The progress board (the prototype's quests:2): by zone, and the endgame chains
---------------------------------------------------------------------------------------------------------------

WQ.BOARD_VIEW = { name = "view", options = { { key = "zone", label = "By zone" }, { key = "chains", label = "Endgame chains" } } }
WQ.BOARD_ZONES = { name = "zl", options = { { key = "top", label = "Levels 40 to 60" }, { key = "all", label = "All zones" } } }
-- the endgame chains: a pick, each named by one quest in it (the prototype's CH); everything else read from the data
WQ.CHAINS = { { "Keys", { 5096, 5092, 4742, 3801 } }, { "Gear and mounts", { 8915, 8907, 7562, 97175, 7670 } },
  { "Story", { 5944, 5382 } } }
WQ.ZONE_SLICE = 2             -- zones counted a slice (each judged whole by Model.zoneCount: a few ms)

local B = { zone = nil }
WQ.boardState = B
function WQ.resetBoard() B.zone = nil end

-- the zone rows, counted in slices: { key, name, group, lo, hi, n, log, ready, places }. The count is Candle's own
-- (Model.zoneCount, the figure of Candle's zone lines: no quest of another side, race or class, none marked not in
-- the game yet) with the repeatable and seasonal quests Candle counts apart added back, as the prototype counts them
-- (Western Plaguelands, Horde: Candle's 54 + 12 repeatable = 66). Done: Candle's done figure. A quest whose own zone
-- is closed counts where it is taken (WQ.refiled).
local function zoneStep(env)
  local Z = B.zone
  local M = NS.Model
  if not Z.list then
    local rows = isTable(M) and call(M.zoneList, env, { counts = false, ranges = false }) or {}
    local keep = {}
    for _, r in ipairs(rows) do if r.kind == "zone" then keep[#keep + 1] = r end end
    -- the log, by zone (the zone each quest is filed under: WQ.zoneOf)
    Z.list, Z.pos, Z.rows, Z.logBy, Z.readyBy = keep, 1, {}, {}, {}
    for qid, st in pairs(list(env.log)) do
      local q = questRec(qid, env.side)
      local z = q and WQ.zoneOf(q, env)
      if z then
        if st == "ready" then Z.readyBy[z.key] = (Z.readyBy[z.key] or 0) + 1
        else Z.logBy[z.key] = (Z.logBy[z.key] or 0) + 1 end
      end
    end
    Z.done = 0
    Z.refiled = WQ.refiled(env.side)
    return true
  end
  -- M1-050: the Levels column is the prototype's (export_db.py zone levelLow / levelHigh, quests.js board): the 15th
  -- to 85th percentile of the zone's hostile creatures' levels (WikiPlaceData's index, the Places pages' own rule),
  -- "city" when the creatures give none; the quests' range (Model.levelRange) only without that file. The creatures'
  -- part of the index is read here a slice a step first (it was "~ 4 to 60" for Mulgore: its quests' levels).
  local PL = NS.WikiPlaceData
  local LI = isTable(PL) and isFn(PL.levelIndex) and call(PL.levelIndex) or nil
  if isTable(LI) and not (LI.creatures or LI.ready) and isFn(LI.step) then
    call(LI.step)
    return true
  end
  local hubs = KDB() and isFn(KDB().hubs) and call(KDB().hubs) or nil
  local R, L = NS.Rules, NS.Labels
  local stop = min(#Z.list, Z.pos + WQ.ZONE_SLICE - 1)
  for i = Z.pos, stop do
    local zr = Z.list[i]
    local c = isTable(M) and call(M.zoneCount, zr.key, env) or nil
    local n = c and ((c.total or 0) + (c.repeatable or 0) + (c.seasonal or 0)) or 0
    Z.done = Z.done + (c and c.done or 0)
    for _, qid in ipairs(list(Z.refiled and Z.refiled[zr.key])) do
      local q = questRec(qid, env.side)
      local st = q and isTable(R) and call(R.state, q, env) or nil
      if st and st ~= "never" and not (isTable(M) and call(M.notInGameHidden, qid, env)) then
        n = n + 1
        if st == "done" and not (isTable(L) and call(L.isRepeatable, q)) then Z.done = Z.done + 1 end
      end
    end
    if n > 0 then
      local lo, hi = nil, nil
      if isTable(LI) and isFn(PL.levels) then
        local lv = call(PL.levels, zr.key)
        if isTable(lv) and lv.lo and not lv.quests then lo, hi = lv.lo, lv.hi end
      elseif isTable(M) then
        lo, hi = call(M.levelRange, zr.key, env.side)
      end
      local places, seen = {}, {}
      for _, h in ipairs(list(isTable(hubs) and zr.map and hubs[zr.map] or nil)) do
        local t = isTable(h) and h[3]
        if type(t) == "string" and t ~= "" and not seen[t] then seen[t] = true places[#places + 1] = t end
      end
      Z.rows[#Z.rows + 1] = { key = zr.key, name = zr.name, group = zr.group, map = zr.map, lo = lo, hi = hi, n = n,
        log = Z.logBy[zr.key] or 0, ready = Z.readyBy[zr.key] or 0, places = places }
    end
  end
  Z.pos = stop + 1
  if Z.pos > #Z.list then Z.ready = true return false end
  return true
end
function WQ.boardStep()
  if not B.zone then return false end
  if B.zone.ready then return false end
  return zoneStep(B.zone.env)
end

WQ.ZONE_COLUMNS = {
  { key = "name", title = "Zone", kind = "link", min = 140, flex = 0.8, sortable = false,
    text = function(r) return r.name .. (r.here and ("  " .. W().faint("you are here")) or "") end },
  { key = "levels", title = "Levels", width = 76, sortable = false,
    text = function(r) return r.lo and ("~ " .. W().levels(r.lo, r.hi)) or W().faint("city") end },
  { key = "n", title = "Quests", kind = "number", width = 54, align = "RIGHT", sortable = false },
  { key = "log", title = "Log", kind = "number", width = 40, align = "RIGHT", sortable = false },
  { key = "ready", title = "Ready", kind = "number", width = 46, align = "RIGHT", sortable = false },
  { key = "places", title = "Places named in quests", min = 140, flex = 1, drop = 1, sortable = false,
    text = function(r)
      local p = r.places or EMPTY
      if #p == 0 then return "none" end
      return concat(p, ", ", 1, min(4, #p)) .. (#p > 4 and (", +" .. (#p - 4)) or "")
    end },
}

function WQ.byZone(picks)
  local env = WQ.env()
  local ver = WQ.version()
  if not B.zone or B.zone.side ~= env.side then
    B.zone = { env = env, side = env.side, ver = ver }
  elseif B.zone.ready and B.zone.ver ~= ver then
    -- the character's state moved (a quest taken, handed in, a level): counted again in slices, the last whole count
    -- shown meanwhile
    B.zone = { env = env, side = env.side, ver = ver, prev = B.zone }
  end
  local Z = B.zone
  local zl = isTable(picks) and picks.zl == "all" and "all" or "top"
  local S = {}
  S[#S + 1] = { kind = "facts", facts = {}, picker = { name = "zl", options = WQ.BOARD_ZONES.options, selected = zl } }
  local shownZ = Z.ready and Z or Z.prev
  if not shownZ then
    S[#S + 1] = { kind = "list", rows = EMPTY, columns = WQ.ZONE_COLUMNS, loading = true }
    return S, Z
  end
  if Z.ready then Z.prev = nil end
  env = shownZ.env
  local M = NS.Model
  local here = isTable(M) and call(M.hereZone, env) or nil
  local groups, total, zones, gi = {}, 0, 0, {}
  local inLog, ready = 0, 0
  for _, st in pairs(list(env.log)) do if st == "ready" then ready = ready + 1 else inLog = inLog + 1 end end
  local rows = {}
  for _, r in ipairs(shownZ.rows) do
    total, zones = total + r.n, zones + 1
    if zl == "all" or (r.hi and r.hi >= 40) then
      r.here = r.key == here or nil
      rows[#rows + 1] = r
    end
  end
  for _, r in ipairs(rows) do
    local g = (r.group == "Eastern Kingdoms" or r.group == "Kalimdor") and r.group or "Elsewhere"
    if not gi[g] then gi[g] = { title = g, rows = {} } end
    table.insert(gi[g].rows, r)
  end
  for _, g in ipairs({ "Eastern Kingdoms", "Kalimdor", "Elsewhere" }) do
    local G = gi[g]
    if G then
      table.sort(G.rows, function(a, b)
        if (a.lo or 0) ~= (b.lo or 0) then return (a.lo or 0) < (b.lo or 0) end
        return a.name < b.name
      end)
      G.limit = #G.rows
      groups[#groups + 1] = G
    end
  end
  local doneText = isTable(env.done) and num(shownZ.done) or nil
  S[#S + 1] = { kind = "facts", facts = { { { "Quests for the " .. sideWord(env.side), num(total) .. " in " .. zones .. " zones" },
    { "Done", doneText }, { "In log", num(inLog) }, { "Ready to hand in", num(ready) } } } }
  S[#S + 1] = { kind = "list", columns = WQ.ZONE_COLUMNS, groups = groups,
    link = function(r) return { kind = "quests", variant = r.key } end,
    note = "A row opens the quest table for that zone. Quests counts the " .. sideWord(env.side) .. " and both-sides "
      .. "quests filed under the zone, without those marked not in the game yet or meant for another race or class "
      .. "(repeatable ones included). Levels are worked out from the quests there (~)." }
  return S, Z
end

WQ.CHAIN_BOARD_COLUMNS = {
  { key = "last", title = "Chain, by its last quest", kind = "link", min = 150, flex = 1, sortable = false },
  { key = "who", title = "Who", min = 80, flex = 0.4, sortable = false },
  { key = "first", title = "Starts with", kind = "link", min = 130, flex = 0.7, sortable = false },
  { key = "n", title = "Steps", kind = "number", width = 46, align = "RIGHT", sortable = false },
  { key = "done", title = "Done", min = 90, flex = 0.5, sortable = false, text = function(r) return r.done or nd() end },
  { key = "zones", title = "Runs through", min = 100, flex = 0.6, drop = 2, sortable = false,
    text = function(r) return r.zones or nd() end },
  { key = "gives", title = "Gives at the end", kind = "link", min = 100, flex = 0.6, drop = 1, sortable = false,
    colour = plainUnless(function(r) return r.givesId end) },
}

function WQ.chainsBoard(picks)
  local env = WQ.env()
  local cs = isTable(picks) and picks.cs == "all" and "all" or "mine"
  local S = {}
  S[#S + 1] = { kind = "facts", facts = {}, picker = { name = "cs", options = {
    { key = "mine", label = sideWord(env.side) .. " and both" }, { key = "all", label = "Both sides" } }, selected = cs } }
  local groups, shown, inLog, seenChain = {}, 0, 0, {}
  for _, g in ipairs(WQ.CHAINS) do
    local rows = {}
    for _, qid in ipairs(g[2]) do
      local side = env.side
      local q0 = questRec(qid, side)
      if not q0 and cs == "all" then side = side == "H" and "A" or "H" q0 = questRec(qid, side) end
      local e = env
      if side ~= env.side then e = {} for k, x in pairs(env) do e[k] = x end e.side = side end
      local c = q0 and not questHidden(qid, e) and WQ.chain(qid, e) or nil
      if c and seenChain[c.key] then c = nil end
      if c then
        seenChain[c.key] = true
        local fid, lid = c.steps[1].ids[1], c.steps[c.n].ids[1]
        local fq, lq = questRec(fid, side), questRec(lid, side)
        if fq and lq and (cs == "all" or not fq.side or fq.side == env.side) then
          shown = shown + 1
          local who = sideWord(fq.side)
          local cls = classList(fq.classes)
          if #cls > 0 then who = who .. ", " .. concat(cls, ", ") end
          local at, stLog = nil, nil
          local doneN = 0
          for _, s in ipairs(c.steps) do
            for _, x in ipairs(s.ids) do
              local st = isTable(e.log) and e.log[x]
              if st then at, stLog = s.num, st end
            end
            if s.state == "done" then doneN = doneN + 1 end
          end
          local done
          if at then
            inLog = inLog + 1
            done = doneN .. " of " .. c.n .. ", step " .. at .. (stLog == "ready" and " ready" or " in log")
          elseif isTable(e.done) then
            done = doneN .. " of " .. c.n
          end
          local zs, seen = {}, {}
          for _, s in ipairs(c.steps) do
            local z = WQ.zoneOf(questRec(s.ids[1], side), e)
            if z and z.name and not seen[z.name] then seen[z.name] = true zs[#zs + 1] = z.name end
          end
          local R = isTable(lq.reward) and lq.reward or EMPTY
          local its = {}
          for _, it in ipairs(list(R.items)) do its[#its + 1] = it[1] end
          for _, it in ipairs(list(R.choices)) do its[#its + 1] = it[1] end
          local gives = "no item"
          if #its > 0 then
            local names = {}
            for i = 1, min(3, #its) do names[i] = (itemInfo(its[i])) end
            gives = concat(names, ", ") .. (#its > 3 and (" +" .. (#its - 3)) or "")
          end
          local gnpc = fq.starts and list(fq.starts.npc)[1]
          local gr = gnpc and npcRec(gnpc, side)
          rows[#rows + 1] = { last = WQ.questName(lid, e), lastId = lid, who = who,
            first = WQ.questName(fid, e) .. (gr and (" (" .. gr.name .. ")") or ""), firstId = fid, n = c.n, done = done,
            zones = #zs > 0 and concat(zs, ", ") or nil, gives = gives, givesId = its[1] }
        end
      end
    end
    if #rows > 0 then groups[#groups + 1] = { title = g[1], rows = rows, limit = #rows } end
  end
  S[#S + 1] = { kind = "facts", facts = { { { "Shown", shown .. " chains" }, { "With a quest in the log", tostring(inLog) } } } }
  S[#S + 1] = { kind = "list", columns = WQ.CHAIN_BOARD_COLUMNS, groups = groups,
    link = function(r, key)
      if key == "first" then return { kind = "quest", id = r.firstId } end
      if key == "gives" then return r.givesId and { kind = "item", id = r.givesId } or nil end
      return { kind = "quest", id = r.lastId }
    end,
    note = "The chains are a pick; their steps follow Candle's chains (each quest's before and next). Done counts the "
      .. "steps this character has handed in." }
  return S
end

function WQ.board(view, picks)
  view = (view == "chains") and "chains" or "zone"
  local S = { { kind = "facts", facts = {}, picker = { name = "view", options = WQ.BOARD_VIEW.options, selected = view,
    onPick = function(key) local Wk = W() if isFn(Wk.open) then Wk.open("questProgress", nil, key) end end } } }
  local more, Z
  if view == "zone" then more, Z = WQ.byZone(picks) else more = WQ.chainsBoard(picks) end
  for _, s in ipairs(more) do S[#S + 1] = s end
  return { title = "Quest progress", sections = S,
    sub = view == "zone" and "Quests, in log and ready, zone by zone, for this character"
      or "Long chains of the endgame: keys, gear and mounts, story" }, Z
end

---------------------------------------------------------------------------------------------------------------
-- Registering the page kinds
---------------------------------------------------------------------------------------------------------------

local shown = false
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and c.kind == "quests" or false
  if shown and not here and (#T.rows > 0 or T.job) then WQ.tableLeft() end
  shown = here
end

---------------------------------------------------------------------------------------------------------------
-- The character's quest events: a quest page, the table or the board shown is judged again
---------------------------------------------------------------------------------------------------------------
-- The events Candle's own window listens to (Window.lua), through Candle's one event frame (NS.on, Core.lua): no frame
-- of ours. A burst of events is one refresh WQ.REFRESH_DELAY seconds later (NS.after: never in the frame of the
-- events, so never inside the login's storm), and only while one of this section's pages is the one shown; the page
-- then re-reads the state (NS.envVersion moved): a quest page its facts, the table its State column alone
-- (restateStep, in slices), the board its counts (the last whole count shown meanwhile). Shut, the window is only
-- marked to build its page again when next shown (Wiki.rebuild). Errors are caught; after WQ.ERR_CAP the hook stops.
-- It only reads: nothing here can reach a quest action (tests/lua/noauto_test.lua).
WQ.EVENTS = { "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }
WQ.REFRESH_DELAY = 0.5
WQ.ERR_CAP = 5
local QUEST_KINDS = { quest = true, quests = true, questProgress = true }
local ev = { pending = false, errors = 0, off = false, heard = {}, runs = 0, marked = 0 }
WQ.eventState = ev

local function questPageCurrent()
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  return c and QUEST_KINDS[c.kind] or false
end
local function windowShown()
  local Cp = NS.Compendium
  return isTable(Cp) and isFn(Cp.shown) and call(Cp.shown) == true or false
end
local function failed(err)
  ev.errors = ev.errors + 1
  if isFn(NS.caught) then pcall(NS.caught, "the Compendium's quest pages (a quest event)", err) end
  if ev.errors >= WQ.ERR_CAP then ev.off = true end
end

local function refreshNow()
  ev.pending = false
  if ev.off or not questPageCurrent() then return end
  if not windowShown() then
    local ok, err = pcall(W().rebuild)
    if not ok then failed(err) end
    return
  end
  ev.runs = ev.runs + 1
  local ok, err = pcall(W().refresh)
  if not ok then failed(err) end
end
WQ.refreshNow = refreshNow

function WQ.onQuestEvent()
  if ev.off or ev.pending then return end
  local ok, err = pcall(function()
    if not questPageCurrent() then return end
    if not windowShown() then
      -- shut: no work now; the page is built again (and judged) when the window is next shown
      ev.marked = ev.marked + 1
      W().rebuild()
      return
    end
    ev.pending = true
    if not (isFn(NS.after) and NS.after(WQ.REFRESH_DELAY, refreshNow) == true) then
      ev.pending = false   -- no timer: no refresh in the event's own frame; the next page built reads the state
    end
  end)
  if not ok then ev.pending = false failed(err) end
end

function WQ.hookEvents()
  if WQ.hooked or not isFn(NS.on) then return end
  WQ.hooked = true
  for _, e in ipairs(WQ.EVENTS) do
    local ok, took = pcall(NS.on, e, function() WQ.onQuestEvent() end)
    ev.heard[e] = ok and took == true
  end
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) then return false end
  Wk.register("quest", { section = "quests", title = function(id) return WQ.name(id) end,
    crumbs = function(id) return WQ.crumbs(id) end,
    build = function(id, variant, ctx) return WQ.build(id, variant, ctx) end })
  Wk.register("quests", {
    crumbs = function() return {} end,
    children = { { title = "All quests, a table", kind = "quests" },
      { title = "Progress by zone", kind = "questProgress", variant = "zone" },
      { title = "Endgame chains", kind = "questProgress", variant = "chains" } },
    build = function(id, variant, ctx)
      local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
      local m = WQ.tableModel(picks, variant)
      if not T.ready or T.restate then Wk.wait(tableWork()) end
      return m
    end })
  Wk.register("questProgress", { section = "quests",
    title = function(id, variant) return variant == "chains" and "Endgame chains" or "Progress by zone" end,
    build = function(id, variant, ctx)
      local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
      local m, Z = WQ.board(variant, picks)
      if Z and not Z.ready then
        Wk.wait({ step = WQ.boardStep, done = function() return Z.ready end,
          cancel = function() if B.zone == Z and not Z.ready then B.zone = Z.prev end end })
      end
      return m
    end })
  if not WQ.listening and isFn(Wk.listen) then WQ.listening = true Wk.listen(onWiki) end
  WQ.hookEvents()
  return true
end
WQ.register = register
register()

return WQ
