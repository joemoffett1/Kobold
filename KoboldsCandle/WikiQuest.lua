-- Kobold's Candle: the Compendium's quest page and the Quests section (ticket M1-044, notes/wiki-quest.md). LOGIC
-- ONLY: no game call, no frame. It words what Candle's quest brain already knows (DB, Model, Rules, Chains, Box,
-- Query, Travel, Labels) and the Kobold DB parts (Compendium: how many of each objective; Text: the quest's text;
-- Items: an item's quality) as the page model Wiki.lua defines; WikiPage.lua draws it. Nothing here judges a quest
-- itself: the state is Rules.state, the chain Box.chainBlocks (Candle's own page's), the table's rows Query's, the hidden rule
-- Model.notInGameHidden (kept exactly: the owner's open question).
--
-- Field Guide A shares the quest reward lines with the sheet beside the map.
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
WQ.COUNT_SLICE = 400          -- quest ids counted a slice (the table's side counts)
WQ.LIST_KEEP = 30             -- seconds the table's rows are kept after the player leaves it
-- the table's words when its search failed or has nothing to run it (M1-224: never "No quest matches")
WQ.SEARCH_FAILED, WQ.SEARCH_UNAVAILABLE = "Quest search failed", "Quest search unavailable"

WQ.KIND_WORD = { npc = "Creature", item = "Item", object = "Object", area = "Place", rep = "Reputation",
  credit = "Event", spell = "Spell" }
WQ.STAND = { { -42000, "hated" }, { -6000, "hostile" }, { -3000, "unfriendly" }, { 0, "neutral" },
  { 3000, "friendly" }, { 9000, "honored" }, { 21000, "revered" }, { 42000, "exalted" } }
-- the table's state words (the prototype's State column), from Rules.state
WQ.STATE_CELL = { ready = "Ready", active = "In log", done = "Completed" }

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
  return W().hidden("quest", id, env or WQ.env())
end
WQ.questHidden = questHidden

-- Model.sameName intentionally ignores the other side. A cross-faction
-- directory needs each title's own family of names. Only the name lookup
-- changes sides, never the character used for requirements and progress.
local titleEnv = { A = { side = "A" }, H = { side = "H" } }
function WQ.questName(id, env, q)
  q = q or questRec(id, env and env.side)
  if q and titleEnv[q.side] and env and q.side ~= env.side then env = titleEnv[q.side] end
  local M = NS.Model
  local n = isTable(M) and call(M.taggedName, id, env) or nil
  if type(n) == "string" then return n end
  return q and q.name or ("quest " .. tostring(id))
end

-- Finish the existing faction indexes in slices before painting a mixed list.
function WQ.warmNames(side, budget)
  return NS.Model.warmNames(side, budget) and NS.Model.warmNames(side == "H" and "A" or "H", budget)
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
      local k = (r.kind == "monster" or r.kind == "talkto") and "npc" or (r.kind == "gameobject" and "object" or r.kind)
      if r.object then by.kind[tostring(k) .. ":" .. tostring(r.object)] = r end
      if r.n then by.n[r.n] = r end
    end
  end
  return by
end

-- (M1-191) How many of one ITEM a quest wants: the game's record that names that very item. Never the record that
-- only shares the objective's place in the list: quest 76240 needs item 6291, and the one count on record is another
-- item's (206345). nil: not on record.
function WQ.itemCount(quest, item)
  local by = WQ.counts(quest)
  local r = by and by.kind["item:" .. tostring(item)] or nil
  local n = isTable(r) and tonumber(r.amount) or nil
  return (n and n > 0) and n or nil
end

-- Quest records can pair an internal credit NPC with the actual event.
function WQ.creditMarker(o, env)
  local rec = o.id and npcRec(o.id, env and env.side)
  return not (rec and rec.name and rec.name ~= "") or (NS.SearchView and call(NS.SearchView.junkName, rec.name))
end

-- Some game instructions never mention the creature's name. Only a
-- unique cached instruction and a matching quest target can identify it.
local function cachedPerson(q, env, counts, line)
  local record
  for _, r in pairs(counts.n) do
    if r.kind == line.gameType and r.text == line.name then
      if record then return end
      record = r
    end
  end
  if not record then
    if line.kind == "kill" then return line.id, line.index end
    return
  end
  if not record.object then return end
  local index
  for i, o in ipairs(list(q.objectives)) do
    if (o.kind == "npc" or o.kind == "credit") and o.id == record.object then
      if index or WQ.creditMarker(o, env) then return end
      index = i
    end
  end
  if index then return record.object, index end
end

function WQ.guideProgress(q, env, counts)
  local lines = call(NS.View and NS.View.objectives, q, env, WQ.creditMarker)
  local out, claimed = {}, {}
  for _, line in ipairs(list(lines)) do
    if not (line.game or line.kind == "game") or not (NS.SearchView and call(NS.SearchView.junkName, line.name)) then
      if counts and (line.gameType == "monster" or line.gameType == "talkto") then
        line.id, line.index = cachedPerson(q, env, counts, line)
        line.kind = line.id and "kill" or "game"
        if line.index then
          local other = claimed[line.index]
          if other then
            -- Two live rows cannot share a single target's details or progress.
            other.kind, other.id, other.index = "game", nil, nil
            line.kind, line.id, line.index = "game", nil, nil
          else
            claimed[line.index] = line
          end
        end
      end
      out[#out+1] = line
    end
  end
  return out
end

-- the objectives as rows: { kind, word, id, name, link, count, mark, from = { names }, fromLink, spot, where }
local function playerObjective(o)
  if not isTable(o) or o.kind == "credit" then return false end
  local kind = o.kind == "npc" and "creature" or o.kind
  if o.id and kind and hidden(kind, o.id) then return false end
  if o.kind == "npc" and o.id then
    local npc = npcRec(o.id)
    local name = npc and npc.name and npc.name:lower()
    if name and (name:find("[dnt]", 1, true) or name:find("kill credit", 1, true)) then return false end
  end
  return true
end

local function objectiveRows(q, env, zoneMap, counts)
  local out = {}
  local side = env and env.side
  local markers = false
  for i, o in ipairs(list(q.objectives)) do
    if isTable(o) and (o.kind == "npc" or o.kind == "credit")
        and (WQ.creditMarker(o, env) or not playerObjective(o)) then
      -- An internal credit target is never a row of its own (M1-181). Its live
      -- progress line, read below, carries the event's own words (M1-183).
      markers = true
    elseif playerObjective(o) then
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
        local function givers(rec)
          for _, nid in ipairs(list(rec and rec.drops)) do
            if not hidden("creature", nid) then
              local nr = npcRec(nid, side)
              from[#from + 1] = { kind = "npc", id = nid, name = nr and nr.name or ("creature " .. tostring(nid)), rec = nr }
            end
          end
          for _, oid in ipairs(list(rec and rec.objects)) do
            local orr = objRec(oid, side)
            from[#from + 1] = { kind = "object", id = oid, name = orr and orr.name or ("object " .. tostring(oid)), rec = orr }
          end
        end
        givers(it)
        -- an item the player makes has no giver of its own: the items the quest needs lead to it (Where.targets' rule)
        if #from == 0 then
          for _, nid in ipairs(list(q.needItems)) do givers(d and call(d.item, nid, side) or nil) end
        end
        r.from = from
        for _, source in ipairs(from) do
          r.spot = spotOf(source.rec, zoneMap, env)
          if r.spot then break end
        end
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
  if markers then
    -- A server event may replace several records. Use live order and
    -- counts, carrying over details only for the identified objectives.
    local byIndex, live = {}, {}
    for _, r in ipairs(out) do byIndex[r.n] = r end
    for _, row in ipairs(WQ.guideProgress(q, env, counts)) do
      if row.game then
        local r = byIndex[row.index] or { kind = "credit", word = "Event" }
        r.name, r.progress = row.name, row.text
        live[#live + 1] = r
      elseif row.kind == "game" then
        out[#out + 1] = { kind = "credit", word = "Event", name = row.name }
      end
    end
    if #live > 0 then return live end
  end
  return out
end
WQ.objectiveRows = objectiveRows

-- the quest's own text (the Text part): { { head, text, mark } } Description, Progress, Completion
function WQ.texts(id, env)
  local T = part("Text")
  local t = T and call(KDB().questText, id) or nil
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
    name, estimate = head.text, head.estimate
  end
  return { name = name, estimate = estimate or nil, steps = steps, at = head.at, n = #steps, leads = leads,
    key = head.key or ("q" .. tostring(id)) }
end

-- the giver's other quests: the Compendium part's ready-made list (one decode), else WikiData's creature facts
-- (found in slices: the page's only waiting block). -> ids | nil (still gathering), work | nil
function WQ.otherIds(gid, id, env)
  local C = part("Compendium")
  local current = C and isFn(C.listsCurrent) and call(C.listsCurrent)
  -- When a marked quest could be visible, use the same sliced supplement
  -- as the creature page. Otherwise keep the one-read shortcut.
  local _, supplement = call(NS.Model and NS.Model.questVisibilityKey, env)
  if C and current and isFn(C.questsOf) and not supplement then
    local rows = call(C.questsOf, "npc", gid)
    if isTable(rows) then
      local out = {}
      for _, r in ipairs(rows) do
        if isTable(r) and r.role == "starts" and r.quest ~= id and not questHidden(r.quest, env) then
          out[#out + 1] = r.quest
        end
      end
      return out
    end
  end
  local WD = NS.WikiData
  if not (isTable(WD) and isFn(WD.creature)) then return {} end
  local f = WD.creature(gid, { side = env.side == "H" and "H" or "A", env = env })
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
  local f = { id = id, env = env, delivery = opts.delivery }
  local q = opts.record or questRec(id, env.side)
  f.q = q
  if not q then return f end
  f.name = f.delivery and (q.name .. " (" .. id .. ")") or WQ.questName(id, env, q)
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

local function questLink(id, delivery)
  return { kind = "quest", id = id, variant = delivery and ("delivery:" .. delivery.side) }
end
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
  return function(r, midnight)
    if has(r) then return nil end
    return midnight and midnight.hubText or plainInk()
  end
end
WQ.plainUnless = plainUnless

WQ.OBJ_COLUMNS = {
  { key = "word", title = "Kind", width = 80 },
  { key = "what", title = "Objective", kind = "link", min = 170, flex = 1,
    text = function(r) return r.whatText end, value = function(r) return r.whatText end,
    colour = plainUnless(function(r) return r.link end) },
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
  { key = "who", title = "Who or what", kind = "link", min = 107, flex = 1,
    colour = plainUnless(function(r) return r.link end) },
  { key = "zone", title = "Zone", kind = "link", min = 96, flex = 0.5, text = function(r) return r.zone or nd() end,
    value = function(r) return r.zone end, colour = plainUnless(function(r) return r.map end) },
  { key = "at", title = "Map", width = 76, align = "RIGHT", text = function(r) return r.at or "" end },
}
local statusColumn = { key = "status", title = "Status", width = 115, align = "RIGHT", drop = 1, role = "small" }
WQ.CHAIN_COLUMNS = {
  { key = "step", title = "Step", width = 52, role = "small",
    text = function(r) return r.step == "before" and "Lead-in" or r.step end },
  { key = "name", title = "Quest", kind = "link", min = 130, flex = 1,
    colour = plainUnless(function(r) return not r.here end) },
  statusColumn,
  { key = "giver", title = "Giver", kind = "link", min = 135, flex = 0.6, drop = 2,
    colour = plainUnless(function(r) return r.giverId end) },
}
WQ.TREE_COLUMNS = {
  { key = "step", title = "Relation", width = 131, role = "small" },
  { key = "name", title = "Quest", kind = "link", min = 130, flex = 1 },
  statusColumn,
}
WQ.OTHER_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1 },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or "" end },
  { key = "side", title = "Side", width = 70 },
  { key = "chain", title = "Chain", width = 90, drop = 1, text = function(r) return r.chain or "none" end },
}

local function where(r) return r.spot and r.spot.zone or nil end
local function xy(s) return s and format("%.1f, %.1f", s.x, s.y) or nil end

-- Keep names out of the links, page lead and sidebar when either the Compendium or
-- the player's unreleased-quest setting excludes them. Check before resolving a name.
local function linkedQuest(id, env)
  if not id or questHidden(id, env) or (NS.Model and call(NS.Model.notInGameHidden, id, env)) then return nil end
  return questRec(id, env.side)
end

WQ.linkedQuest = linkedQuest

local function stateText(q, env)
  local e = NS.Model and call(NS.Model.gameWins, q.id, env) or env
  local st = NS.Rules and call(NS.Rules.state, q, e)
  if st == "active" and env.log and env.log[q.id] == "failed" then return "Failed" end
  return st and NS.Box and call(NS.Box.stateWord, st, q.minLevel) or ""
end

-- the chain table: the quests that lead into it ("before"), then every step (alternatives share a step number)
function WQ.chainRows(f)
  local env, q, c = f.env, f.q, f.chain
  local rows = {}
  local inChain = {}
  for _, s in ipairs(c and c.steps or EMPTY) do for _, x in ipairs(s.ids) do inChain[x] = true end end
  local function row(step, qid, here)
    local r = linkedQuest(qid, env)
    if not r then return end
    local g
    for _, n in ipairs(list(r.starts and r.starts.npc)) do g = n break end
    local gr = g and not hidden("creature", g) and npcRec(g, env.side) or nil
    rows[#rows + 1] = { step = step, id = qid, name = WQ.questName(qid, env), here = here or nil,
      status = stateText(r, env), giver = gr and gr.name or nil, giverId = gr and g or nil }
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

-- The Tree is the graph's direct neighbours, not another pass along the numbered
-- line. Keep relation groups in reading order. A next pointer alone is a lead,
-- not evidence that the quest must be completed to unlock its successor.
local relations = {
  { "all", "Needs all of" }, { "any", "Needs one of" }, { "parent", "Needs in log" },
  { "lead", "Optional lead-in" }, { "opens", "Opens on hand-in" },
  { "child", "While in log" }, { "to", "Leads to" }, { "exclusive", "Cannot combine with" },
}
local function treeRows(f)
  local env, id = f.env, f.id
  -- Graph filters out the opposite faction. Follow the viewed delivery chain,
  -- while status and visibility below still come from the actual character.
  local view = f.delivery and setmetatable({ side = f.delivery.side }, { __index = env }) or env
  local graph = NS.Graph and call(NS.Graph.around, id, view, 1)
  if not (graph and graph.nodes and graph.nodes[id]) then return {}, "Links unavailable" end
  local groups = {}
  for _, pair in ipairs(relations) do groups[pair[1]] = {} end
  local function add(key, other)
    if other == id then return end
    local q = linkedQuest(other, env)
    if not q then return end
    local rows = groups[key]
    local joint = key == "opens" and #list(q.preAll) > 1
    rows[#rows + 1] = { joint = joint, relation = key, id = other, name = WQ.questName(other, env), status = stateText(q, env) }
  end
  for _, edge in ipairs(graph.edges) do
    local kind = edge.kind
    if edge.to == id then
      local need = kind == "all" or kind == "any" or kind == "parent"
      add(need and kind or "lead", edge.from)
    elseif edge.from == id then
      local opens = kind == "all" or kind == "any"
      add(opens and "opens" or (kind == "parent" and "child" or "to"), edge.to)
    end
  end
  for _, other in ipairs(graph.nodes[id].lockouts or EMPTY) do
    if graph.nodes[other] then add("exclusive", other) end
  end
  local rows = {}
  for _, pair in ipairs(relations) do
    for _, r in ipairs(groups[pair[1]]) do
      r.step = r.joint and "Required for" or pair[2]
      if r.relation == "any" and #groups.any == 1 then r.step = "Needs first" end
      -- Rules.state treats preAll as advisory when preAny decides.
      if r.relation == "all" and #list(f.q.preAny) > 0 then r.step = "Related step" end
      rows[#rows + 1] = r
    end
  end
  local before = #groups.all + #groups.any + #groups.parent + #groups.lead
  local after = #groups.opens + #groups.child + #groups.to
  if #groups.exclusive > 0 then return rows, plural(#rows, "link") end
  return rows, before .. " before" .. SEP .. after .. " after"
end

function WQ.relationships(f)
  local c = f.chain
  local rows = c and WQ.chainRows(f) or {}
  local summary = #rows == 0 and "None" or (c.at and ("Part " .. c.at .. "/" .. c.n) or "Lead-in")
  local tree, count = treeRows(f)
  local function link(r, key)
    if key == "giver" then return r.giverId and { kind = "creature", id = r.giverId } or nil end
    if not r.here then return questLink(r.id, f.delivery) end
  end
  return { title = "Quest Chain", kind = "list", rows = rows, columns = WQ.CHAIN_COLUMNS, link = link,
      questFold = { id = f.id, key = "chain", summary = summary }, empty = "No ordered chain listed." },
    { title = "Tree", kind = "list", rows = tree, columns = WQ.TREE_COLUMNS, link = link,
      questFold = { id = f.id, key = "graph", summary = count }, empty = count == "Links unavailable" and count or "No links listed for this quest." }
end

-- Both Field Guide views use one summary followed by one line per group.
-- A stack is one option. Never deduplicate between the two lists.
function WQ.rewardFacts(q, env, fee, delivery)
  local reward = list(q.reward)
  local xp = NS.Xp.at(q, env.level)
  local base = xp == nil and type(q.xp) == "number"
  local money = tonumber(reward.money)
  -- A sealed delivery's payout is the delivery record's, not the quest's (M1-214).
  local sealed = isTable(delivery) and delivery.sealed
  if sealed then money = tonumber(delivery.money) end
  if fee and (not money or money <= 0) then money = -fee end
  local cost = money and money < 0
  local line = {
    { label = base and "Base XP" or "Experience", value = (xp or base) and num(xp or q.xp) or "Unknown" },
    { label = cost and "Cost" or "Money",
      value = not money and "Unknown" or money == 0 and "none" or W().money(math.abs(money)) },
  }
  if fee and money > 0 then line[#line+1] = { label = "Cost", value = W().money(fee) } end
  if sealed then line[#line+1] = { label = "Favor", value = delivery.favor and tostring(delivery.favor) or "Unknown" } end
  for _, rr in ipairs(WQ.visibleReps(q.repReward)) do
    if isTable(rr) and rr[1] then
      local v, name = tonumber(rr[2]), factionName(rr[1])
      line[#line+1] = { label = "Reputation", value = name .. " " .. (v and ((v > 0 and "+" or "") .. v) or "Unknown"),
        factionName = name, change = v, link = { kind = "faction", id = rr[1] } }
    end
  end
  local facts = { line }
  local function add(label, items)
    local group = {}
    for _, it in ipairs(list(items)) do
      if isTable(it) and it[1] and not hidden("item", it[1]) then
        local name, quality = itemInfo(it[1])
        group[#group+1] = { label = label, value = name .. " x" .. (tonumber(it[2]) or 1),
          icon = { item = it[1] }, link = { kind = "item", id = it[1], quality = quality, questReward = true } }
      end
    end
    if #group > 0 then facts[#facts+1] = group end
  end
  add("Choice of", reward.choices)
  add("Items", reward.items)
  if #facts == 1 then
    facts[2] = { { label = "Items", value = q.reward and "No item rewards" or "Item rewards unknown" } }
  end
  return facts
end

function WQ.model(f, opts)
  f = isTable(f) and f or {}
  opts = isTable(opts) and opts or EMPTY
  local q, env, id = f.q, f.env or WQ.env(), f.id
  if not q then
    return { title = "Not in the database", tag = "Quest",
      lead = "There is no quest " .. tostring(id) .. " in the database." }
  end
  local m = { title = f.name or q.name, tag = "Quest", sections = {} }
  local zn = f.zone and f.zone.name
  local zoneIsPlace = f.zone and f.zone.kind == "zone" and f.zone.map
  local c = f.chain
  local stepText = (c and c.at) and ("step " .. c.at .. " of " .. c.n) or nil
  local level
  if isTable(NS.Rules) then m.levelColour, level = call(NS.Rules.difficulty, q, env) end
  level = level or q.level
  local levelWord = level and (level < 0 and "scales" or tostring(level)) or nil
  -- the sub line: Level 53 · needs level 50 · Horde · Western Plaguelands · step 1 of 8
  local sub = { "Level " .. (levelWord or "?"),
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
    local lastName = last and linkedQuest(last.ids[1], env) and WQ.questName(last.ids[1], env)
    lead = lead .. " Step " .. c.at .. " of " .. c.n
    if lastName then lead = lead .. " in a chain that ends with " .. (c.at == c.n and "this quest" or lastName) end
    if not lead:find("[%.!?]$") then lead = lead .. "." end
  end
  if f.notInGame then lead = lead .. " Marked not in the game yet (" .. tostring(f.notInGame) .. ")." end
  if q.new then lead = lead .. " New in WoW Forever." end
  m.lead = lead

  -- A sealed Merchant's Favor delivery pays its recorded coin and Favor (M1-214).
  local delivery = f.delivery
  m.fieldGuide = levelWord or "?"
  m.facts = WQ.rewardFacts(q, env, NS.Box and call(NS.Box.questFee, id, env), delivery)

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
    if o.progress then
      t = o.progress .. "  " .. name
    elseif o.kind == "rep" then
      t = (name or nd()) .. (o.amount and (" to " .. num(o.amount)) or "")
    elseif o.kind == "area" or o.kind == "spell" then
      t = name or o.text or nd()
    else
      t = (o.count and (o.count .. " x ") or "") .. (name or nd())
      if o.needsCount and f.counts ~= nil then t = t .. "   how many: " .. nd() end
    end
    local from, other
    if o.from and #o.from > 0 then
      from = o.from[1].name
      if #o.from > 1 then
        from = from .. " +" .. (#o.from - 1)
        other = {}
        for i = 2, min(4, #o.from) do other[#other+1] = o.from[i].name end
      end
    end
    orows[#orows + 1] = { word = o.word, whatText = t, other = other, fromText = anyFrom and (from or "Unknown") or nil,
      link = o.link, fromLink = (o.from and o.from[1] and o.from[1].kind == "npc") and { kind = "creature", id = o.from[1].id } or nil }
  end
  local objNote
  if anyCountKind and not anyCount then
    objNote = "No data yet for objective counts. Check the quest text for quantities."
  end
  if not delivery or #orows > 0 or #S == 0 then
    S[#S + 1] = { title = (#S == 0) and "Objectives" or nil, kind = "list", rows = orows, limit = WQ.LIMIT,
      columns = anyFrom and WQ.OBJ_COLUMNS_FROM or WQ.OBJ_COLUMNS, note = objNote,
      tip = function(r) return r.other end,
      link = function(r, key) if key == "from" then return r.fromLink end return r.link end }
  end
  if delivery and delivery.crates then
    S[#S + 1] = { title = "Empty crates", kind = "list", rows = delivery.crates,
      columns = { { key = "name", title = "Choose one to fill", kind = "link", min = 150, flex = 1 } },
      itemOf = function(r) return r.item end,
      link = function(r)
        if W().registered("crate") then return { kind = "crate", id = r.item, variant = delivery.side } end
        return { kind = "item", id = r.item }
      end }
  end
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
        wrows[#wrows + 1] = { step = step, who = p.name, link = p.link,
          zone = s and s.zone or nil, map = s and s.map, at = xy(s) }
      end
    end
  end
  peopleRows("Take it", f.givers or EMPTY)
  local anyObjPlace = false
  for _, o in ipairs(O) do
    if o.spot and o.kind ~= "rep" and o.kind ~= "spell" and o.kind ~= "credit" then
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

  local chain, tree = WQ.relationships(f)
  S[#S + 1] = chain
  S[#S + 1] = tree

  -- the quest's own text
  local T = f.texts or EMPTY
  for i, t in ipairs(T) do
    S[#S + 1] = { title = i == 1 and "Quest text" or nil, kind = "text",
      text = t.head .. "\n" .. t.text }
  end

  -- All other visible quests from this giver, by level.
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
      if #rows > 0 then
        S[#S + 1] = { title = title, kind = "list", rows = rows, columns = WQ.OTHER_COLUMNS, limit = WQ.LIMIT,
          link = function(r) return questLink(r.id, delivery) end }
      end
    end
  end

  -- The hand-in location, otherwise the first usable giver or objective.
  local p0
  for _, people in ipairs({ f.enders or EMPTY, f.givers or EMPTY, O }) do
    for _, p in ipairs(people) do if p.spot then p0 = p break end end
    if p0 then break end
  end
  local box = {}
  local d = q
  local qrows = { { "Level", levelWord },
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
  -- Keep the sidebar consistent with Tree. In particular, alternatives are
  -- never described as additional mandatory steps.
  local rows = {}
  if c and c.at then rows[#rows + 1] = { "Step", c.at .. " of " .. c.n } end
  local prev = c and c.at and c.steps[c.at - 1]
  local following = c and c.at and c.steps[c.at + 1]
  local before, nextId
  for _, r in ipairs(tree.rows) do
    local key = r.relation
    if key == "all" or key == "any" or key == "parent" then
      rows[#rows + 1] = { label = r.step, value = r.name, link = tree.link(r) }
      before = true
    elseif not c and not nextId and (key == "opens" or key == "to") then nextId = r.id end
  end
  if not before and prev and linkedQuest(prev.ids[1], env) then
    rows[#rows + 1] = { label = "Before", value = WQ.questName(prev.ids[1], env), link = questLink(prev.ids[1], delivery) }
  end
  if following then nextId = following.ids[1] end
  if linkedQuest(nextId, env) then
    rows[#rows + 1] = { label = "Next", value = WQ.questName(nextId, env), link = questLink(nextId, delivery) }
  end
  if #rows > 0 then box[#box + 1] = { title = "Chain", rows = rows } end
  m.infobox = { groups = box,
    picture = p0 and { zone = p0.spot.zone, map = p0.spot.map, x = p0.spot.x, y = p0.spot.y,
      label = p0.spot.zone } or nil }   -- the picture draws the place's numbers itself
  return m
end

-- Only links from Merchant's Favor carry this variant.
local function deliveryVisit(id, variant, env)
  local side = type(variant) == "string" and variant:match("^delivery:([AH])$")
  if not side then return end
  local source = questRec(id, side)
  if not source or not NS.WikiFactionData then return end
  local r, npc = NS.WikiFactionData.delivery(source, side)
  if not r then return end
  -- Change the displayed contact and destination only. Keep the real character
  -- for eligibility and progress, and never change a cached quest record.
  local q = setmetatable({ ends = { npc = { npc } } }, { __index = source })
  local spot = spotOf(npcRec(npc, side), nil, env)
  if spot then q.home = "m" .. spot.map end
  -- a record without starts or objectives keeps them missing (M1-224: never indexed bare, never a broken page)
  if #list(isTable(source.starts) and source.starts.npc or nil) > 1 then q.starts = q.ends end
  local first = list(q.objectives)[1]
  if r.sealed then
    q.repReward = {}
    if r.item then q.objectives = { { kind = "item", id = r.item } }
    else q.text = r.objective end
  elseif q.text and isTable(first) and first.kind == "npc" then
    -- Shipment and writ counters use the hub NPC as credit, never a kill.
    q.objectives = {}
  end
  return { record = q, delivery = r }
end

-- the zone a quest page sits under (its crumb: the table of that zone)
function WQ.crumbs(id, variant)
  local env = WQ.env()
  local key, anchor = tostring(variant):match("^route:([%w_%-]+):(%d+)$")
  if key and not placeHidden(key) then
    local z = call(DB().zone, key, env.side)
    if z and z.name then
      return { { text = z.name, kind = "quests", variant = key },
        { text = "Quest chains", kind = "questTrees", id = key, variant = "step:" .. anchor } }
    end
  end
  local visit = deliveryVisit(tonumber(id), variant, env)
  local q = visit and visit.record or questRec(tonumber(id), env.side)
  local z = q and WQ.zoneOf(q, env)
  if z and z.name then return { { text = z.name, kind = "quests", variant = z.key } } end
  return {}
end

function WQ.name(id)
  local env = WQ.env()
  local q = questRec(tonumber(id), env.side)
  if not q then return nil end
  return WQ.questName(tonumber(id), env, q)
end

function WQ.build(id, variant, ctx)
  id = tonumber(id)
  if id and questHidden(id) then
    local q = questRec(id, WQ.side())
    return { title = q and q.name or ("Quest " .. tostring(id)), tag = "Quest", lead = W().HIDDEN }
  end
  local env = WQ.env()
  local f = WQ.facts(id, env, deliveryVisit(id, variant, env))
  if f.otherWork then
    local WC = NS.WikiCreature
    if isTable(WC) and isFn(WC.workOf) then W().wait(WC.workOf(f.otherWork)) end
  end
  return WQ.model(f)
end

---------------------------------------------------------------------------------------------------------------
-- Quest index (Field Guide A): one scrollable list with a filter rail on the right.
---------------------------------------------------------------------------------------------------------------

-- The Field Guide rail stores one combined pick on the history entry. Old level, side,
-- type and state picks still work when opening an existing table.
WQ.LEVELS = { low = { 1, 29 }, mid = { 30, 49 }, top = { 50, 60 } }
WQ.REWARDS = {
  { value = "items", text = "Item rewards" }, { value = "choice", text = "Choice of items" },
  { value = "fixed", text = "Guaranteed items" }, { value = "mixed", text = "Choice + guaranteed" },
  { value = "none", text = "No items" }, { value = "xp", text = "Base XP" },
  { value = "money", text = "Money" }, { value = "rep", text = "Reputation gain" },
  { value = "cost", text = "Costs money" },
}
function WQ.filterValues(picks, env, zone)
  picks = list(picks)
  local v = {}
  for k, x in pairs(list(picks.index)) do v[k] = x end
  if not picks.index then
    v.zone, v.side = zone, picks.sd
    local levels = WQ.LEVELS[picks.lv]
    if levels then v.lo, v.hi = levels[1], levels[2] end
    if picks.st == "log" then v.state = { "active" } elseif picks.st == "ready" then v.state = { "ready" } end
    v.ty = picks.ty ~= "0" and picks.ty or nil
  end
  -- Only Settings can change visibility. A stale picker cannot opt into unreleased quests.
  v.ni = "0"
  return v
end

function WQ.spec(v, zone)
  local f = { zone = zone, state = v.state, chain = v.chain, labels = v.labels }
  if v.lo or v.hi then f.level = { min = v.lo, max = v.hi } end
  if v.side == "H" or v.side == "A" then f.side = { v.side, "both" }
  elseif v.side == "both" then f.side = { "both" } end
  f.xpFull = v.xp
  if v.silver then f.money = v.silver * 100 end
  if v.rep then f.rep = { v.rep, min = 1 } end
  return { filters = f, sort = { key = "level" } }
end

local function fold(s)
  return NS.Names and NS.Names.fold and NS.Names.fold(s) or s:lower()
end

local function matchesText(r, term, side)
  if tostring(r.id):find(term, 1, true) or fold(r.name):find(term, 1, true) then return true end
  for _, who in ipairs({ r.q.starts or EMPTY, r.q.ends or EMPTY }) do
    for _, id in ipairs(list(who.npc)) do
      local npc = not hidden("creature", id) and npcRec(id, side)
      if npc and npc.name and fold(npc.name):find(term, 1, true) then return true end
    end
  end
  return false
end

local function matchingItem(r, term)
  for _, group in ipairs({ r.items or EMPTY, r.choices or EMPTY }) do
    for _, it in ipairs(group) do
      if not hidden("item", it[1]) and (not term or fold(itemInfo(it[1])):find(term, 1, true)) then return it[1] end
    end
  end
end

function WQ.rewardMatches(r, key, faction)
  -- The native directory keeps the source quest rather than materialising
  -- every detailed Query row. Both representations use the same rules.
  if key == "rep" or faction then
    local found = false
    for _, rep in ipairs(r.visibleReps or WQ.visibleReps(r.q and r.q.repReward)) do
      if (rep.amount or rep[2] or 0) > 0 and (not faction or (rep.faction or rep[1]) == faction) then found = true break end
    end
    if not found then return false end
  end
  if not key or key == "rep" then return true end
  if key == "xp" then return (NS.Xp.full(r.q) or 0) > 0 end
  local reward = r.rewardKnown == nil and r.q and r.q.reward or r
  if reward == r and not r.rewardKnown then return false end
  if key == "money" then return (reward.money or 0) > 0 end
  if key == "cost" then return (reward.money or 0) < 0 end
  local fixed, choice = #list(reward.items) > 0, #list(reward.choices) > 0
  if key == "items" then return fixed or choice end
  if key == "mixed" then return fixed and choice end
  if key == "fixed" then return fixed end
  if key == "choice" then return choice end
  return key == "none" and not fixed and not choice
end

local function matchRow(r, v, env)
  if questHidden(r.id, env) then return false end
  if v.side == "mine" and r.state == "never" then return false end
  if v.ty and tagWord(r.q.tag):lower() ~= v.ty then return false end
  if v.lo and v.hi and v.lo > v.hi then return false end
  if v.item then r.matchingItem = matchingItem(r, fold(v.item)) end
  r.visibleReps = WQ.visibleReps(r.rep)
  return WQ.rewardMatches(r, v.reward, v.rep)
    and (not v.find or matchesText(r, fold(v.find), env.side))
    and (not v.item or r.matchingItem)
end

local T = { rows = {}, ready = false }
WQ.tableState = T
function WQ.resetTable()
  T.directory=nil
  T.byId, T.zones = nil, nil
  if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
  T.rows, T.ready, T.job, T.sig, T.counts, T.countPos, T.ids, T.missing = {}, false, nil, nil, nil, nil, nil, nil
  T.restate, T.ver, T.pending, T.repOptions, T.countAcc, T.err = nil, nil, nil, nil, nil, nil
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
  local visibility = NS.Model and call(NS.Model.questVisibilityKey)
  if hit and hit.visibility == visibility and hit.hiddenSeam == (KDB() and KDB().hidden or false) then return hit end
  local out = { homes = {}, visibility = visibility, hiddenSeam = KDB() and KDB().hidden or false }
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

local function tableEnv()
  -- A manual mark is a note, not evidence of a hand-in. Keep the shared Rules
  -- precedence for active repeatables and use only recorded completion here.
  local env = WQ.env()
  if not next(list(env.mark)) then return env end
  local e = {}
  for k, x in pairs(env) do e[k] = x end
  e.mark = {}
  for k, x in pairs(env.mark) do if x ~= "done" then e.mark[k] = x end end
  return e
end

-- a row of Query's whose zone is a closed place: filed under the zone where it is taken (WQ.zoneOf)
local function refile(r, env)
  if not (r.zoneKey and placeHidden(r.zoneKey)) then return end
  local z = WQ.zoneOf(r.q, env)
  r.zoneKey, r.zoneName = z and z.key or nil, z and z.name or nil
end

-- Progress totals use exactly the rows eligible for the corresponding
-- index. Count after refiling, in the same bounded slices as the query.
local function countProgress(r)
  local key = r.zoneKey
  if not key then return end
  local z = T.zones[key]
  if not z then
    z = { n = 0, done = 0, log = 0, ready = 0 }
    T.zones[key] = z
  end
  z.n = z.n + 1
  if r.state == "done" then z.done = z.done + 1
  elseif r.state == "active" then z.log = z.log + 1
  elseif r.state == "ready" then z.ready = z.ready + 1 end
end

-- the state column judged again (the character's state moved): Rules.state, as Query judges it, WQ.RESTATE_SLICE
-- rows a slice. A state filter reruns Query to also admit newly matching quests.
WQ.RESTATE_SLICE = 400
local function restateStep()
  local R = NS.Rules
  local rows, env = T.rows, T.env
  if T.restate == 1 then T.zones = {} end
  local stop = min(#rows, T.restate + WQ.RESTATE_SLICE - 1)
  for i = T.restate, stop do
    local r = rows[i]
    if isTable(R) and isTable(r.q) then
      local st = call(R.state, r.q, env)
      if st then r.state = st end
    end
    countProgress(r)
  end
  T.restate = stop + 1
  if T.restate <= #rows then return true end
  T.restate = nil
  return false
end

-- the side counts of the sub line: every quest in the game for each side (Model.notInGameHidden's rule)
local function countStep(env)
  local d = DB()
  if not (d and isFn(d.questIds)) then T.counts = { H = 0, A = 0 } return end
  if not T.ids then
    T.ids, T.countPos = d.questIds(), 1
    T.countAcc = { H = 0, A = 0, n = 0, factions = {}, marked = {} }
    return
  end
  local M = NS.Model
  local stop = min(#T.ids, T.countPos + WQ.COUNT_SLICE - 1)
  for i = T.countPos, stop do
    local qid = T.ids[i]
    local q = d.quest(qid, env.side == "H" and "H" or "A")   -- the character's side's records only (Query decodes the same)
    local unavailable = isTable(M) and call(M.notInGameHidden, qid, env)
    if isTable(M) and call(M.notInGame, qid) then T.countAcc.marked[qid] = unavailable end
    if q and not unavailable and not questHidden(qid, env) then
      T.countAcc.n = T.countAcc.n + 1
      for _, pair in ipairs(list(q.repReward)) do
        if (pair[2] or 0) > 0 then T.countAcc.factions[pair[1]] = true end
      end
      if q.side ~= "A" then T.countAcc.H = T.countAcc.H + 1 end
      if q.side ~= "H" then T.countAcc.A = T.countAcc.A + 1 end
    end
  end
  T.countPos = stop + 1
  if T.countPos > #T.ids then
    T.counts, T.ids, T.countAcc = T.countAcc, nil, nil
    local opts = {}
    for id in pairs(T.counts.factions) do
      if not hidden("faction", id) then opts[#opts + 1] = { value = id, text = NS.Rules.factionName(id) } end
    end
    table.sort(opts, function(a, b) return a.text < b.text end)
    T.repOptions = opts
  end
end

-- After a change in the character, only marked quests can change visibility.
-- Compare their last verdicts, including in the saved character's history.
local function visibilityChanged(env)
  if T.ids then return true end
  for id, wasHidden in pairs(T.counts and T.counts.marked or EMPTY) do
    if NS.Model.notInGameHidden(id, env) ~= wasHidden then return true end
  end
  return false
end

-- Field Guide-only tests run in bounded slices after Query. This keeps the
-- extra item and NPC name lookups off the final sort frame.
local function selectStep()
  local p, v, env = T.pending, T.v, T.env
  local stop = min(#p.rows, p.i + NS.Query.BUDGET - 1)
  for i = p.i, stop do
    local r = p.rows[i]
    if matchRow(r, v, env) then
      refile(r, env)
      p.out[#p.out + 1], T.byId[r.id] = r, r
      countProgress(r)
      if r.sideKey ~= "A" then T.matches.H = T.matches.H + 1 end
      if r.sideKey ~= "H" then T.matches.A = T.matches.A + 1 end
    end
  end
  p.i = stop + 1
  if p.i <= #p.rows then return true end
  if p.extra then p.rows, p.i, p.extra = p.extra, 1, nil return true end
  T.rows, T.ready, T.pending = p.out, true, nil
  return false
end

-- one slice: the counts first, then Query's job (judged a slice a step; cancelled when the page is left)
function WQ.tableStep()
  if T.ready then
    if T.restate then return restateStep() end
    return false
  end
  local env = T.env or WQ.env()
  if not T.counts then countStep(env) return true end
  if T.pending then return selectStep() end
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
    T.pending = { rows = rows, extra = extra, out = {}, i = 1 }
  end
  return true
end

function WQ.startJob(v, zone)
  local Q = NS.Query
  T.v, T.zone, T.pending = v, zone, nil
  T.byId, T.zones = {}, {}
  T.matches = { H = 0, A = 0 }
  T.ver, T.restate = WQ.version(), nil
  -- M1-224: a search that failed (T.err) or has nothing to run it (T.missing) is said so by WQ.tableModel, never
  -- drawn as an empty result; each new search starts clear of the last one's failure
  T.err, T.missing = nil, nil
  if not (isTable(Q) and isFn(Q.start)) then T.ready, T.missing = true, true return end
  local env = tableEnv()
  T.env = env
  local ok, job = pcall(Q.start, WQ.spec(v, zone), env, { keep = true })
  T.job = ok and isTable(job) and job or nil
  if not ok then T.ready, T.err = true, job
  elseif not T.job then T.ready, T.err = true, "the search started no job" end
end

local function tableWork()
  return {
    step = WQ.tableStep,
    done = function() return T.ready and not T.restate end,
    cancel = function()
      -- rows judged whole stay (let go WQ.LIST_KEEP s later); a state check left half done goes on when back
      if T.ready then return end
      if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
      T.job, T.sig, T.ready, T.pending = nil, nil, false, nil
      T.byId, T.zones = nil, nil
    end,
  }
end

-- the table's Objective cell (the prototype's): the first objective of the data, its count from the game's record,
-- "+N" for the others; nil when the data lists none
function WQ.firstObjective(q, env)
  local o, index, n = nil, nil, 0
  for i, candidate in ipairs(isTable(q) and list(q.objectives) or EMPTY) do
    if playerObjective(candidate) then
      n = n + 1
      if not o then o, index = candidate, i end
    end
  end
  if not o then return nil end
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
  local c = counts and (counts.kind[o.kind .. ":" .. tostring(o.id)] or counts.n[index]) or nil
  if c and tonumber(c.amount) and tonumber(c.amount) > 1 then name = name .. " x" .. c.amount end
  return name .. (n > 1 and ("  " .. W().faint("+" .. (n - 1))) or "")
end

-- The person’s quest table needs a short objective and the direct gate.
-- Keep people, reward links and the full list of objectives for the selection.
function WQ.npcRow(id, env, items, tags)
  local function tagged(qid)
    local name = WQ.questName(qid, env)
    local tag = tags and tags[qid]
    if tag and name == questRec(qid, env.side).name then return name .. " (" .. tag .. ")" end
    return name
  end
  local q = questRec(id, env.side) or EMPTY
  local r = { quest = id, name = tagged(id), level = q.level, minLevel = q.minLevel,
    money = q.reward and q.reward.money, items = items, needs = {} }
  r.xp = NS.Xp.at(q, env.level)
  if r.xp == nil then r.xp, r.baseXP = NS.Xp.full(q), true end
  local any = #list(q.preAny) > 0
  local names = {}
  for _, raw in ipairs(list(any and q.preAny or q.preAll)) do
    local pre = math.abs(raw)
    if linkedQuest(pre, env) then
      names[#names + 1] = tagged(pre)
      r.needs[#r.needs + 1] = { name = names[#names], id = pre }
    end
  end
  if #names > 0 then r.requires = concat(names, any and " or " or ", ") end
  if items then
    local drops = {}
    for _, d in ipairs(items) do drops[#drops + 1] = d.name end
    r.objective = concat(drops, ", ")
  else
    r.objective = WQ.firstObjective(q, env)
    if not r.objective and #list(q.objectives) == 0 then
      local target = q.ends and list(q.ends.npc)[1]
      local person = target and not hidden("creature", target) and npcRec(target, env.side)
      if person and person.name then r.objective = "Speak to " .. person.name end
    end
  end
  return r
end

function WQ.npcDetails(r, env)
  local lines, q = {}, linkedQuest(r.quest, env)
  if not q then return lines end
  local function add(label, value, link)
    if value then lines[#lines + 1] = { label = label, value = value, link = link } end
  end
  add("", r.status)
  if r.detail then add("", r.detail) end
  add("", "Open quest", { kind = "quest", id = r.quest })
  if r.level then add("Level", r.level .. (r.minLevel and (" · min. " .. r.minLevel) or "") .. " · " .. sideWord(q.side)) end
  local function people(label, ref)
    for _, p in ipairs(WQ.people(ref, env)) do
      if p.link or p.kind == "object" then add(label, p.name, p.link) end
    end
  end
  people("Starts", q.starts)
  people("Turn in", q.ends)
  for _, pre in ipairs(r.needs) do add("Requires", pre.name, { kind = "quest", id = pre.id }) end
  local seen = {}
  for _, o in ipairs(objectiveRows(q, env, nil, WQ.counts(q.id))) do
    if o.kind == "item" then seen[o.id] = true end
    local n = o.count and o.count > 1 and (o.count .. " × ") or ""
    if o.name then add("Objective", n .. o.name, o.link) end
  end
  local function item(label, id, n, reward)
    if not id or hidden("item", id) then return end
    local name, quality = itemInfo(id)
    add(label, name .. (n and n > 1 and (" × " .. n) or ""),
      { kind = "item", id = id, quality = quality, questReward = reward })
  end
  for _, id in ipairs(list(q.needItems)) do if not seen[id] then item("Needs", id) end end
  if r.xp then add(r.baseXP and "Base experience" or "Experience", num(r.xp) .. " XP") end
  if r.money then add(r.money < 0 and "Fee" or "Coin", W().money(math.abs(r.money))) end
  for _, rep in ipairs(WQ.visibleReps(q.repReward)) do
    local n = tonumber(rep[2])
    add("Reputation", factionName(rep[1]) .. (n and (" " .. (n > 0 and "+" or "") .. n) or ""),
      { kind = "faction", id = rep[1] })
  end
  local reward = q.reward or EMPTY
  for _, it in ipairs(list(reward.items)) do item("Reward", it[1], it[2], true) end
  for _, it in ipairs(list(reward.choices)) do item("Choose", it[1], it[2], true) end
  local opened = {}
  local function follow(id)
    if id and not opened[id] and linkedQuest(id, env) then
      add("Follow-up", WQ.questName(id, env), { kind = "quest", id = id })
      opened[id] = true
    end
  end
  follow(q.next)
  for _, id in ipairs(list(q.opens)) do follow(id) end
  return lines
end

-- same-named quests told apart (Model.taggedName), read once a row
local tagged = setmetatable({}, { __mode = "k" })
local function qText(r)
  local t = tagged[r]
  if not t then
    t = WQ.questName(r.id, T.env or WQ.env(), r.q) or r.name or ("quest " .. tostring(r.id))
    tagged[r] = t
  end
  return t
end
local function firstItem(r)
  if r.matchingItem then return r.matchingItem end
  if T.v and T.v.reward == "choice" then
    for _, it in ipairs(r.choices or EMPTY) do if not hidden("item", it[1]) then return it[1] end end
  end
  return matchingItem(r)
end
local function displayReps(r)
  local reps = r.visibleReps or WQ.visibleReps(r.rep)
  if T.v and T.v.rep then
    for _, x in ipairs(reps) do if x.faction == T.v.rep then return reps, x end end
  end
  return reps, reps[1]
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
      if T.env and T.env.showNotInGame and NS.Model.notInGameNote(r.id, T.env) then t = t .. "  (not in game)" end
      return t
    end, value = qText, sort = function(r) return r.sortName end },
  { key = "level", title = "Level", kind = "number", width = 44, align = "RIGHT",
    value = function(r) return r.level end, text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "needs", title = "Min", kind = "number", width = 44, drop = 6, align = "RIGHT",
    value = function(r) return r.minLevel end, text = function(r) return r.minLevel and tostring(r.minLevel) or nd() end },
  { key = "side", title = "Side", width = 70, drop = 8, value = function(r) return sideWord(r.sideKey) end },
  { key = "type", title = "Type", width = 76, drop = 7, sortable = true,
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
  { key = "reward", title = "Items", kind = "link", width = 84, drop = 3,
    colour = plainUnless(function(r) return tableLink(r, "reward") end),
    value = function(r) return r.rewardKnown and (#r.items + #r.choices) or nil end,
    text = function(r)
      if not r.rewardKnown then return "?" end
      local fixed, choice = #r.items, #r.choices
      if fixed + choice == 0 then return "none" end
      return (choice > 0 and ("1 of " .. choice) or "") .. (fixed > 0 and (" +" .. fixed) or "")
    end },
  { key = "rep", title = "Reputation", min = 144, flex = 0.5, drop = 1.5,
    value = function(r) local _, x = displayReps(r) return x and x.amount or nil end,
    text = function(r)
      local v, x = displayReps(r)
      if not x then return "none" end
      return (x.amount > 0 and "+" or "") .. x.amount .. " " .. x.name .. (#v > 1 and " ..." or "")
    end },
  { key = "xp", title = "Base XP", kind = "number", width = 74, align = "RIGHT", drop = 1,
    value = function(r) return isTable(r.q) and NS.Xp.full(r.q) or nil end,
    text = function(r)
      local x = isTable(r.q) and NS.Xp.full(r.q)
      if type(x) == "number" and x > 0 then return num(x) end
      if x == 0 then return "0" end
      return "?"
    end },
  { key = "money", title = "Money", kind = "money", width = 104, align = "RIGHT", drop = 4,
    value = function(r) return r.money end,
    text = function(r)
      if r.money == nil then return "?" end
      if r.money < 0 then return "-" .. W().money(-r.money) end
      return W().money(r.money)
    end },
  { key = "state", title = "Status", width = 92,
    value = function(r) local M = NS.Model return isTable(M) and isTable(M.STATE_ORDER) and M.STATE_ORDER[r.state] or 99 end,
    text = function(r)
      if WQ.STATE_CELL[r.state] then return WQ.STATE_CELL[r.state] end
      if r.state == "unknown" then return "Unknown" end
      if r.sideKey and r.sideKey ~= "both" and r.sideKey ~= WQ.side(T.env) then return "Other side" end
      return NS.Rules.STATE_TEXT[r.state] or "Unknown"
    end },
}
WQ.TABLE_COLUMNS_ZONE = {}
for i, c in ipairs(WQ.TABLE_COLUMNS) do WQ.TABLE_COLUMNS_ZONE[i] = c end
table.insert(WQ.TABLE_COLUMNS_ZONE, 2, { key = "zone", title = "Zone", min = 94, flex = 0.5, drop = 2,
  value = function(r) return r.zoneName end, text = function(r) return r.zoneName or nd() end })

function tableLink(r, key)
  if key == "giver" then
    local g = r.giverKeys and r.giverKeys[1]
    local id = g and tonumber(g:match("^n:(%d+)$"))
    return (id and not hidden("creature", id)) and { kind = "creature", id = id } or nil
  end
  if key == "reward" then
    local iid = firstItem(r)
    if iid and not hidden("item", iid) then
      local _, qy = itemInfo(iid)
      return { kind = "item", id = iid, quality = qy, questReward = true }
    end
    return nil
  end
  return { kind = "quest", id = r.id }
end

local function indexSignature(v, env)
  local parts = { tostring(env.level) }
  for _, key in ipairs({ "zone", "side", "ty", "lo", "hi", "chain", "reward", "rep", "xp", "silver",
      "find", "item", "labels", "state" }) do
    local x = v[key]
    local s = isTable(x) and concat(x, ",") or tostring(x or "")
    parts[#parts + 1] = #s .. ":" .. s
  end
  return concat(parts, "|")
end

-- The index shows one reputation per row. The full breakdown stays on hover.
local function indexColumns(zone)
  local columns, byKey = {}, {}
  for _, col in ipairs(zone and WQ.TABLE_COLUMNS or WQ.TABLE_COLUMNS_ZONE) do
    local c = {}
    for key, value in pairs(col) do c[key] = value end
    byKey[c.key] = c
  end
  byKey.name.withIcon = nil
  byKey.chainIcon = { key = "chainIcon", title = "", kind = "icon", width = 16, sortable = false,
    iconSize = 12, iconTint = { 0.32, 0.89, 0.84 },
    icon = function(r) return r.chain and "Interface\\AddOns\\KoboldsCandle\\Art\\chain.tga" or nil end }
  -- (M1-236) the name's least width 180 (172) and Status 84 wide (92: its longest word, "Not for you", needs 58 with
  -- its padding): the small face is wider, and "Captain Sander's Hidden Treasure (part 4 of 4)" was newly cut on
  -- the index and the history list at 1440. The two together leave every other column where it was.
  byKey.name.min = 180
  byKey.state.width = 84
  byKey.rep.key, byKey.rep.reward = "gain", "rep"
  byKey.reward.width, byKey.reward.drop = 74, 1.25
  byKey.money.width = 92
  for _, key in ipairs({ "level", "chainIcon", "name", "zone", "state", "xp", "money", "rep", "reward", "needs", "type", "side" }) do
    if byKey[key] then columns[#columns + 1] = byKey[key] end
  end
  return columns
end
local inZone, everyZone = indexColumns(true), indexColumns(false)

function WQ.tableModel(picks, zone, bookmark)
  local env = WQ.env()
  local v = WQ.filterValues(picks, env, zone)
  zone = v.zone
  local sig, ver = indexSignature(v, env), WQ.version()
  local moved = ver ~= T.ver
  local visibility = tostring(env.showNotInGame) .. tostring(env.side) .. tostring(KDB() and KDB().hidden)
  sig = sig .. "|" .. visibility
  local recount = T.visibility ~= visibility or (moved and visibilityChanged(env))
  if recount then T.visibility, T.counts, T.ids, T.repOptions = visibility, nil, nil, nil end
  if recount or T.sig ~= sig or (moved and (v.state or v.side == "mine")) then
    if T.job and isFn(T.job.cancel) then pcall(T.job.cancel, T.job) end
    T.rows, T.ready, T.job, T.sig = {}, false, nil, sig
    WQ.startJob(v, zone)
  elseif T.ready and not T.restate and moved then
    T.ver, T.env, T.restate = ver, tableEnv(), 1
  end
  local d = DB()
  local zname = zone and call(NS.Box and NS.Box.zoneName, zone, env)
  local S = {}
  local counted = T.ready and (num(#T.rows) .. " of " .. num(T.counts and T.counts.n or #T.rows) .. " quests") or "Loading"
  local empty = v.lo and v.hi and v.lo > v.hi and "Minimum level exceeds maximum." or "No quest matches these filters."
  -- M1-224: a failed search, or none to run, is said so; its empty list is not "no matches"
  local broken = T.ready and (T.missing and "missing" or (T.err ~= nil and "err")) or nil
  if broken == "missing" then counted, empty = WQ.SEARCH_UNAVAILABLE, WQ.SEARCH_UNAVAILABLE .. "."
  elseif broken == "err" then counted, empty = WQ.SEARCH_FAILED, WQ.SEARCH_FAILED .. ". Change a filter to try again." end
  local index = { filters = v, factions = T.repOptions or EMPTY, rewards = WQ.REWARDS,
    bookmark = bookmark or {}, signature = sig }
  S[#S + 1] = { kind = "list", rows = T.rows, columns = zone and inZone or everyZone,
    loading = (not T.ready) or nil, link = tableLink,
    tip = function(row)
      local out = { { text = qText(row) .. "  #" .. row.id }, { text = row.zoneName or "Unknown zone" } }
      if row.chain then out[#out + 1] = { text = "Step " .. row.chain.index .. " of " .. row.chain.count } end
      local xp = NS.Xp.full(row.q)
      local money = row.money and ((row.money < 0 and "-" or "") .. W().money(math.abs(row.money))) or "?"
      out[#out + 1] = { text = "Base XP  " .. (xp and num(xp) or "?") .. SEP .. "Money  " .. money }
      if not row.rewardKnown then out[#out + 1] = { text = "Item rewards unknown" }
      elseif #row.items + #row.choices == 0 then out[#out + 1] = { text = "No items" } end
      for _, group in ipairs({ { "Choose one", row.choices }, { "Guaranteed", row.items } }) do
        for _, it in ipairs(group[2]) do
          if not hidden("item", it[1]) then
            out[#out + 1] = { text = group[1] .. "  " .. itemInfo(it[1]) .. " x" .. (it[2] or 1) }
          end
        end
      end
      for _, rep in ipairs(row.visibleReps) do
        out[#out + 1] = { text = (rep.amount > 0 and "+" or "") .. rep.amount .. " " .. rep.name,
          colour = NS.Skin.rewardColour(rep.amount < 0 and "loss" or "rep") }
      end
      return out
    end,
    empty = T.ready and empty or nil }
  local sub = counted .. (zname and (SEP .. zname) or "")
  if T.ready and T.matches and not broken then
    sub = sub .. SEP .. num(T.matches.H) .. " for the Horde, " .. num(T.matches.A) .. " for the Alliance"
  end
  if not (d and isFn(d.quest)) then sub = "Quest data is not loaded." end
  -- titled "Quests" with or without a zone, as the prototype (the zone is in the sub line; the trail is "Quests")
  return { title = "Quests", sub = sub, sections = S, questIndex = index }
end

-- the table is let go a while after the player leaves it (its rows hold Query's rows: a few MB)
function WQ.tableLeft(now)
  local function free()
    local Wk = W()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if c and (c.kind == "quests" or c.kind == "questProgress") then return end
    WQ.resetTable()
  end
  if now or not isFn(NS.after) then free() else NS.after(WQ.LIST_KEEP, free) end
end

---------------------------------------------------------------------------------------------------------------
-- Zone trees. A home is the journal zone, independent of where a quest
-- starts. Only the small bookmark survives navigation, never this graph.
local function describeStep(n, q, env, key, zone, deferTag)
  local z = WQ.zoneOf(q, env) or EMPTY
  local people = WQ.people(q.starts, env, z.map)
  local p = people[1]
  n.giver = p and p.name or "Unknown starter"
  if p and p.spot and p.spot.map ~= z.map and not placeHidden("m" .. p.spot.map) then n.start = p.spot.zone end
  n.outside = z.key ~= key and (z.name or "Unknown zone") or nil
  -- A journal category and a pickup map are different facts. For instance,
  -- two Booty Bay quests live under Desolace in the journal. Keep the
  -- original journal fields for callers that use the journal definition.
  n.zoneKey, n.zoneName = key, z.name
  n.pickup = n.start or z.name
  n.here = not n.outside
  if zone and zone.kind == "zone" and p and p.spot and p.spot.map and (p.spot.map == z.map or n.start) then
    n.here = p.spot.map == zone.map
  end
  n.pickupHere = p and p.spot and p.spot.map == (zone and zone.map) or false
  if not (p and p.spot and p.spot.map) then n.pickupHere = not n.outside end
  n.level = q.level and q.level > 0 and q.level or nil
  -- The browser displays one route at a time. Resolving the duplicate
  -- name tags for every quest in a large zone can unpack thousands of
  -- unrelated records. Search the real title now and tag visible steps.
  n.baseName = q.name
  n.deferTag = deferTag and q.name ~= nil
  n.name = n.deferTag and q.name or WQ.questName(n.id, env)
  n.search = fold(concat({ n.name, tostring(n.id), peopleText(people) or "", z.name or "", n.start or "" }, " "))
end

local function describeGroup(g)
  local lo, hi
  g.home = 0
  for _, n in ipairs(g.nodes) do
    if not n.outside then g.home = g.home + 1 end
    if n.level then lo, hi = min(lo or n.level, n.level), max(hi or n.level, n.level) end
  end
  g.levels = not lo and "?" or (lo == hi and tostring(lo) or (lo .. "-" .. hi))
  g.giver = g.single and "View individual quests" or g.nodes[1].giver
  -- Name ordinary lines by their start. For paired starts use the first
  -- common quest after alternatives, or the shared goal after required paths.
  local first = g.rows and g.rows[1]
  local title = g.nodes[1]
  if first and first.join == "either" then title = g.rows[2][1][1]
  elseif first and first.join == "both" then title = g.nodes[#g.nodes] end
  -- A part number distinguishes one quest, never the entire chain. Keep
  -- the group title identical in the zone preview and the chain browser.
  g.name = g.single and "Standalone quests" or title.baseName or title.name
end

-- Opening one quest only needs its connected component. Use the same
-- pickup labels and zone boundaries as browsing all chains in that zone.
function WQ.describeChain(g, key, env, records)
  local zone = key and call(DB().zone, key, env.side)
  for _, n in ipairs(g.nodes) do describeStep(n, records[n.id], env, key, zone) end
  describeGroup(g)
end

local function buildGroups(t, key, zone, env, side, includeStarts, deferTag)
  local seeds, data = {}, {}
  local function visible(id)
    local q = questRec(id, side)
    if q and not questHidden(id, env) then data[id] = q return q end
  end
  if zone then
    for _, id in ipairs(list(zone.quests)) do seeds[#seeds + 1] = id end
    for _, id in ipairs(list(WQ.refiled(side)[key])) do seeds[#seeds + 1] = id end
    if includeStarts then
      for _, id in ipairs(list(zone.startsHere)) do seeds[#seeds + 1] = id end
    end
  end
  local singles = { single = true, key = "singles", nodes = {} }
  local names = {}
  for _, g in ipairs(NS.Chains.forest(seeds, visible)) do
    for _, n in ipairs(g.nodes) do
      describeStep(n, data[n.id], env, key, zone, deferTag)
      names[n.name] = (names[n.name] or 0) + 1
      if n.outside then t.away = t.away + 1 else t.home = t.home + 1 end
    end
    if #g.nodes == 1 and #g.nodes[1].before == 0 then singles.nodes[#singles.nodes + 1] = g.nodes[1]
    else
      describeGroup(g)
      t.groups[#t.groups + 1] = g
    end
  end
  table.sort(t.groups, function(a, b)
    if #a.nodes ~= #b.nodes then return #a.nodes > #b.nodes end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  local chains = #t.groups
  if #singles.nodes > 0 then
    table.sort(singles.nodes, function(a, b)
      if a.level ~= b.level then return (a.level or 0) < (b.level or 0) end
      return a.id < b.id
    end)
    describeGroup(singles)
    t.groups[chains + 1] = singles
  end
  return data, chains, singles, names
end

function WQ.zoneGroups(key, zone, env, includeStarts)
  local t = { groups = {}, home = 0, away = 0 }
  buildGroups(t, key, zone, env, WQ.side(env), includeStarts)
  return t.groups
end

function WQ.treeModel(key, mark, includeStarts)
  local env, d = WQ.env(), DB()
  local side = WQ.side(env)
  mark = mark or {}
  key = key or mark.zone or (NS.Window and NS.Window.state and NS.Window.state.zone)
  local zones = {}
  for _, zkey in ipairs(list(d and call(d.zones))) do
    if not placeHidden(zkey) then
      local z = call(d.zone, zkey, side)
      if z and z.name and #list(z.quests) > 0 then zones[#zones + 1] = { value = zkey, text = z.name } end
    end
  end
  table.sort(zones, function(a, b) return a.text < b.text end)
  -- Browse without a map or a saved choice should open a usable tree. A
  -- populated journal category can consist entirely of unavailable quests.
  if not key then
    local refiled = WQ.refiled(side)
    local function hasVisible(ids)
      for _, id in ipairs(list(ids)) do
        if not questHidden(id, env) and questRec(id, side) then return true end
      end
    end
    for _, entry in ipairs(zones) do
      local z = call(d.zone, entry.value, side)
      if hasVisible(z and z.quests) or hasVisible(refiled[entry.value]) then
        key = entry.value
        break
      end
    end
  end
  local zone = key and not placeHidden(key) and d and call(d.zone, key, side)
  mark.zone = key
  local t = { groups = {}, mark = mark, zones = zones, home = 0, away = 0, zone = zone and zone.name or "Choose a zone" }
  local data, chains, singles, names = buildGroups(t, key, zone, env, side, includeStarts, includeStarts)
  for _, group in ipairs(t.groups) do
    local alternatives = {}
    for _, n in ipairs(group.nodes) do
      for _, id in ipairs(n.any) do alternatives[id] = true end
    end
    for _, n in ipairs(group.nodes) do
      if alternatives[n.id] and data[n.id].side then n.side = sideWord(data[n.id].side) end
      if not n.deferTag and names[n.name] > 1 then
        local pos = call(NS.Chains.pos, n.id, env)
        n.number = pos and ("Step " .. pos.index) or ("#" .. n.id)
      end
    end
  end
  return { title = "Quest chains", questTrees = t, sub = plural(t.home, "quest") .. SEP .. plural(chains, "chain")
    .. SEP .. #singles.nodes .. " standalone" .. SEP .. t.away .. " in other zones" }
end

function WQ.treeMatches(t, query)
  local term = fold((query or ""):match("^%s*(.-)%s*$"))
  local groups, matches = {}, {}
  local id = tonumber(term)
  if id then
    for _, g in ipairs(t.groups) do
      for _, n in ipairs(g.nodes) do if n.id == id then matches[id] = true end end
    end
  end
  local exact = matches[id]
  for _, group in ipairs(t.groups) do
    local hits = {}
    for _, n in ipairs(group.nodes) do
      if n.id == id or (not exact and n.search:find(term, 1, true)) then
        matches[n.id], hits[#hits + 1] = true, n
      end
    end
    if #hits > 0 then
      if group.single and #hits < #group.nodes then
        group = { key = group.key, single = true, nodes = hits }
        describeGroup(group)
      end
      groups[#groups + 1] = group
    end
  end
  return groups, matches
end

---------------------------------------------------------------------------------------------------------------
-- The progress board (the prototype's quests:2): by zone, and the endgame chains
---------------------------------------------------------------------------------------------------------------

-- the endgame chains: a pick, each named by one quest in it (the prototype's CH); everything else read from the data
WQ.CHAINS = { { "Keys", { 5096, 5092, 4742, 3801 } }, { "Gear and mounts", { 8915, 8907, 7562, 97175, 7670 } },
  { "Story", { 5944, 5382 } } }
-- Keep place metadata separate from quest counts. The hostile creature
-- ranges come from the Places index and are independent of reward filters.
local zones
function WQ.resetBoard() zones = nil end

local function zoneDetails(env)
  if zones and zones.visibility == T.visibility then return zones end
  local PL, M = NS.WikiPlaceData, NS.Model
  local rows = M and call(M.zoneList, env, { counts = false, ranges = false }) or {}
  local hubs = KDB() and call(KDB().hubs)
  zones = { visibility = T.visibility }
  for _, z in ipairs(rows) do
    if z.group and z.group:match("^map %d+$") then z.group = "Other" end
    local lv = PL and call(PL.levels, z.key)
    if lv and lv.lo and not lv.quests then z.lo, z.hi = lv.lo, lv.hi end
    local names, seen = {}, {}
    for _, h in ipairs(list(hubs and z.map and hubs[z.map])) do
      local t = isTable(h) and h[3]
      if type(t) == "string" and t ~= "" and not seen[t] then
        seen[t], names[#names + 1] = true, t
      end
    end
    z.places = concat(names, ", ")
    zones[#zones + 1] = z
  end
  table.sort(zones, function(a, b)
    if a.group ~= b.group then return a.group < b.group end
    if a.lo ~= b.lo then return (a.lo or 0) < (b.lo or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  return zones
end

WQ.ZONE_COLUMNS = {
  { key = "name", title = "Zone or category", kind = "link", min = 142, flex = 1,
    text = function(r) return r.name .. (r.here and ("  " .. W().faint("you are here")) or "") end },
  { key = "levels", title = "Levels", width = 66, value = function(r) return r.lo end,
    text = function(r) return r.lo and W().levels(r.lo, r.hi) or "—" end },
  { key = "n", title = "Quests", kind = "number", width = 64, align = "RIGHT" },
  { key = "done", title = "Done", kind = "number", width = 56, align = "RIGHT",
    text = function(r) return r.done and num(r.done) or "?" end },
  { key = "log", title = "In log", kind = "number", width = 52, align = "RIGHT" },
  { key = "ready", title = "Ready", kind = "number", width = 54, align = "RIGHT" },
  { key = "group", title = "Group", width = 136, drop = 2 },
  { key = "places", title = "Places named in quests", min = 150, flex = 1.6, drop = 1 },
}

function WQ.byZone(section, index)
  local env, total, done, log, ready = T.env, 0, 0, 0, 0
  local here = call(NS.Model.hereZone, env)
  for _, z in ipairs(zoneDetails(env)) do
    local c = T.zones[z.key]
    if c and (not index.filters.topZones or (z.hi and z.hi >= 40)) then
      local r = { id = z.key, key = z.key, name = z.name, group = z.group, here = z.key == here, places = z.places,
        lo = z.lo, hi = z.hi, n = c.n, log = c.log, ready = c.ready, done = env.done and c.done or nil }
      section.rows[#section.rows + 1] = r
      total, done, log, ready = total + r.n, done + c.done, log + r.log, ready + r.ready
    end
  end
  section.link = function(r) return { kind = "quests", variant = r.key } end
  section.tip = function(r)
    return { { text = r.name .. SEP .. r.group }, { text = plural(r.n, "matching quest") },
      { text = "Open the filtered quest index." } }
  end
  return plural(total, "quest") .. " in " .. plural(#section.rows, "group")
    .. SEP .. (env.done and num(done) or "?") .. " done" .. SEP .. log .. " in log" .. SEP .. ready .. " ready"
end

WQ.CHAIN_BOARD_COLUMNS = {
  { key = "last", title = "Final quest", kind = "link", min = 126, flex = 1.2 },
  -- (M1-236) Starts with's least width 120 (116) and Progress 74 wide (78: "10 of 12" needs 46 with its padding):
  -- "Dark Iron Legacy (part 1 of 2)" was newly cut by 3
  { key = "first", title = "Starts with", kind = "link", min = 120, flex = 1 },
  { key = "done", title = "Progress", width = 74, sort = function(r) return r.doneN end,
    text = function(r) return r.done or "?" end },
  { key = "who", title = "Who", width = 112, drop = 3 },
  { key = "group", title = "Chain", width = 116, drop = 1 },
  { key = "zones", title = "Runs through", min = 112, flex = 0.6, drop = 4 },
  { key = "gives", title = "Final rewards", kind = "link", min = 100, flex = 0.9, drop = 1,
    colour = plainUnless(function(r) return r.givesId end) },
}

function WQ.chainsBoard(picks, matches)
  local env = tableEnv()
  local cs = isTable(picks) and picks.cs == "all" and "all" or "mine"
  local groups, inLog, seenChain = {}, 0, {}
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
        if fq and lq and not questHidden(fid, e) and not questHidden(lid, e)
            and (not matches or matches[lid]) and (cs == "all" or not fq.side or fq.side == env.side) then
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
            local z = s.ids[1] and not questHidden(s.ids[1], e) and WQ.zoneOf(questRec(s.ids[1], side), e)
            if z and z.name and not seen[z.name] then seen[z.name] = true zs[#zs + 1] = z.name end
          end
          local R = isTable(lq.reward) and lq.reward or EMPTY
          local its = {}
          for _, stacks in ipairs({ list(R.items), list(R.choices) }) do
            for _, it in ipairs(stacks) do
              if not hidden("item", it[1]) then its[#its + 1] = it[1] end
            end
          end
          local gives = isTable(lq.reward) and "No items" or "?"
          local reward = matches and firstItem(matches[lid]) or its[1]
          if reward then gives = itemInfo(reward) .. (#its > 1 and (" +" .. (#its - 1)) or "") end
          local gnpc = fq.starts and list(fq.starts.npc)[1]
          local gr = gnpc and not hidden("creature", gnpc) and npcRec(gnpc, side)
          rows[#rows + 1] = { id = lid, group = g[1], doneN = done and doneN, last = WQ.questName(lid, e), lastId = lid, who = who,
            first = WQ.questName(fid, e), giver = gr and gr.name, firstId = fid, n = c.n, done = done,
            zones = #zs > 0 and concat(zs, ", ") or nil, gives = gives, givesId = reward }
        end
      end
    end
    if #rows > 0 then groups[#groups + 1] = { title = g[1], rows = rows, limit = #rows } end
  end
  return { { kind = "list", columns = WQ.CHAIN_BOARD_COLUMNS, groups = groups, inLog = inLog,
    link = function(r, key)
      if key == "first" then return { kind = "quest", id = r.firstId } end
      if key == "gives" then return r.givesId and { kind = "item", id = r.givesId, questReward = true } or nil end
      return { kind = "quest", id = r.lastId }
    end } }
end

function WQ.board(view, picks, bookmark)
  local byZone = view ~= "chains"
  local model = WQ.tableModel(picks, nil, bookmark)
  local index, source = model.questIndex, model.sections[1]
  local section = { kind = "list", rows = {}, columns = byZone and WQ.ZONE_COLUMNS or WQ.CHAIN_BOARD_COLUMNS,
    empty = "No matches. Try Clear filters." }
  model.title = byZone and "Progress by zone" or "Endgame chains"
  model.sections = { section }
  index.byZone = byZone
  index.signature = index.signature .. tostring(index.filters.topZones)
  local PL = NS.WikiPlaceData
  local li = byZone and PL and call(PL.levelIndex)
  local job = tableWork()
  local function loading() return li and not (li.creatures or li.ready) and isFn(li.step) end
  if not job.done() or loading() then
    section.loading, model.sub = true, "Loading"
    W().wait({ step = function()
      if not job.done() and job.step() then return true end
      if loading() then li.step() return loading() end
      return false
    end, cancel = job.cancel })
  elseif byZone then
    model.sub = WQ.byZone(section, index)
  else
    local chains = WQ.chainsBoard({ cs = "all" }, T.byId)[1]
    for _, g in ipairs(chains.groups) do
      for _, row in ipairs(g.rows) do section.rows[#section.rows + 1] = row end
    end
    section.link = chains.link
    section.tip = function(row)
      local lines = source.tip(T.byId[row.lastId])
      lines[#lines + 1] = { text = "Starts with " .. row.first .. (row.giver and (" (" .. row.giver .. ")") or "") }
      lines[#lines + 1] = { text = row.who .. SEP .. row.group }
      if row.zones then lines[#lines + 1] = { text = row.zones } end
      return lines
    end
    model.sub = plural(#section.rows, "chain") .. SEP .. chains.inLog .. " in log" .. SEP .. "Filters match the final quest."
  end
  return model
end

---------------------------------------------------------------------------------------------------------------
-- At my level in the book. Only the latest comparison lives here. History
-- keeps the choices, never the job or the lists of quests.
local comparison
local function sameCharacter(book, env)
  local e = book.env
  return e.key == env.key and e.side == env.side and e.level == env.level
    and e.race == env.race and e.class == env.class
end

if NS.ZoneOffer then
  -- Home can read a finished summary without starting a scan.
  function NS.ZoneOffer.cached(key, env)
    if env and comparison and comparison.ready and sameCharacter(comparison, env) and comparison.version == WQ.version() then
      return comparison.byZone[key] or nil
    end
  end
end

local function offerModel(key, _, ctx)
  local env, version = WQ.env(), WQ.version()
  if not NS.ZoneOffer or not NS.LevelView then
    return { title = "At my level", lead = "Quest comparisons are unavailable." }
  end
  if not env.side or not env.level then
    return { title = "At my level", lead = "Waiting for your character and quest data." }
  end
  if not comparison or not sameCharacter(comparison, env) or comparison.version ~= version then
    local previous = comparison and sameCharacter(comparison, env) and (comparison.ready and comparison or comparison.previous)
    comparison = NS.ZoneOffer.compare(env)
    comparison.version, comparison.previous = version, previous
  end
  local job = comparison
  if not job.ready then
    W().wait({ step = function()
      local more = job:step()
      if not more then job.previous = nil end
      return more
    end, done = function() return job.ready end })
  end
  local b = ctx.bookmark
  if not b.open then
    b.open, b.outside, b.sort, b.desc, b.scope = {}, {}, "now", true, 1
    b.initial = key
  end
  return { title = "At my level", sub = "Level " .. env.level .. SEP .. sideWord(env.side),
    offers = { book = job.ready and job or job.previous, pending = not job.ready, version = version, state = b } }
end

-- Join outside prerequisites once, retaining each target's own remaining
-- steps. For local chains the entire set of steps must agree.
local function plans(z)
  local byPath, ranked = {}, {}
  for _, id in ipairs(z.earlier.ids) do
    local route, outside, all = z.routes[id], {}, {}
    for _, s in ipairs(route) do
      local k = s.id .. s.action
      all[#all + 1] = k
      if s.away then outside[#outside + 1] = k end
    end
    local key = concat(#outside > 0 and outside or all, ",")
    local plan = byPath[key]
    if not plan then
      plan = { ids = {}, away = #outside > 0, steps = route }
      ranked[#ranked + 1], byPath[key] = plan, plan
    end
    if #route < #plan.steps then plan.steps = route end
    plan.ids[#plan.ids + 1] = id
  end
  table.sort(ranked, function(a, b)
    if #a.ids ~= #b.ids then return #a.ids > #b.ids end
    if #a.steps ~= #b.steps then return #a.steps < #b.steps end
    return a.ids[1] < b.ids[1]
  end)
  return ranked
end

local function place(key, env)
  if key and NS.DB.zone(key, env.side) and not NS.Model.placeHidden(key) then
    return NS.Model.zoneName(key, env)
  end
end

local function offerRow(book, z, id)
  local env = book.env
  local q = NS.DB.quest(id, env.side)
  local kind, gid, rec, map = NS.Model.starterOf(q, z.map)
  local link
  if gid and (kind == "npc" or kind == "item") and not hidden(kind, gid) then
    link = { kind = kind == "npc" and "creature" or "item", id = gid }
  end
  local pickup = map and place("m" .. map, env)
  local status
  if z.opens[id] then status = "Level " .. z.opens[id] .. (#z.routes[id] > 0 and " + quests" or "")
  elseif z.reasons[id] then status = z.reasons[id]
  elseif not book.low then status = "Unconfirmed"
  elseif not q.level or q.level <= 0 then status = q.level == -1 and "Scaling" or "Unknown"
  elseif q.level < book.low then status = "Below range"
  elseif q.level > book.high then status = "Above range"
  else status = "In range" end
  if z.group == "dungeon" then
    local d = NS.Model.dungeonOf(id, env)
    status = status .. SEP .. (d and d.how and "Inside" or "Dungeon-related")
  end
  return { id = id, level = q.level, name = WQ.questName(id, env), xp = NS.Xp.at(q, env.level),
    money = NS.ZoneOffer.payout(q), status = status, giverLink = link, giver = rec and rec.name or "Unknown start",
    pickup = pickup or (kind == "item" and "From item" or "Unknown start"), map = map }
end

local function offerLink(row, key)
  if key == "giver" and row.giverLink then return row.giverLink end
  return { kind = "quest", id = row.id }
end

local function pathRows(book, z, outsideOnly)
  local out = {}
  local words = { complete = "Complete", take = "Take", turnIn = "Turn in" }
  for i, plan in ipairs(plans(z)) do
    if not outsideOnly or plan.away then
      local function add(id, action, step)
        local row = offerRow(book, z, id)
        row.action = i .. ". " .. action
        row.finish = step and step.turnIn and (step.knownFinish and place(step.turnIn, book.env) or "Unknown") or ""
        if step and step.action == "turnIn" then row.pickup = "In your log" end
        row.pathKey = i .. "/" .. id .. "/" .. action .. "/" .. (#out + 1)
        out[#out + 1] = row
      end
      for _, step in ipairs(plan.steps) do add(step.id, words[step.action], step) end
      for _, id in ipairs(plan.ids) do
        local route = z.routes[id]
        for n, step in ipairs(route) do
          local done = plan.steps[n]
          if not done or done.id ~= step.id or done.action ~= step.action then add(step.id, words[step.action], step) end
        end
        add(id, z.opens[id] > book.env.level and ("Opens at " .. z.opens[id]) or "Opens")
      end
    end
  end
  return out
end

function WQ.offerList(book, z, key, outside)
  local paths = key == "earlier"
  local set = key == "money" and z.now or z[key]
  local rows = paths and pathRows(book, z, outside) or {}
  local counts = { localStart = 0, unmapped = 0, away = 0 }
  if not paths then
    for _, id in ipairs(set.ids) do
      local r = offerRow(book, z, id)
      local k = not r.map and "unmapped" or (r.map == z.map and "localStart" or "away")
      counts[k] = counts[k] + 1
      rows[#rows + 1] = r
    end
    table.sort(rows, function(a, b)
      if key == "money" and a.money ~= b.money then return (a.money or -1) > (b.money or -1) end
      if key == "level" and z.opens[a.id] ~= z.opens[b.id] then return z.opens[a.id] < z.opens[b.id] end
      if a.xp ~= b.xp then return (a.xp or -1) > (b.xp or -1) end
      return a.id < b.id
    end)
  end
  local columns = {
    -- (M1-236) Path 82 wide (86: "10. Complete" needs 67 with its padding) and the name's least width 202 (198):
    -- "Wharfmaster Dizzywig (from Kravel Koalbeard)" was newly cut at the smallest window
    paths and { key = "action", title = "Path", width = 82 }
      or { key = "level", title = "Lvl", width = 37, text = function(r) return r.level and r.level > 0 and r.level or "-" end },
    { key = "name", title = "Quest", kind = "link", min = paths and 202 or 140, flex = 3 },
    { key = "giver", title = "Starts with", kind = "link", min = paths and 114 or 92, flex = 2 },
    { key = "pickup", title = "Pickup", min = paths and 81 or 92, flex = 2 },
    paths and { key = "finish", title = "Turn in", min = 81, flex = 2 }
      or { key = "status", title = (key == "level" or key == "other") and "Requirement" or "Range", min = 96, flex = 2 },
    { key = "xp", title = "XP", width = 59, kind = "number", text = function(r) return r.xp and num(r.xp) or "?" end },
  }
  if paths then
    for _, c in ipairs(columns) do c.sortable = false end
  else
    columns[#columns + 1] = { key = "money", title = "Coin", kind = "money", width = 97,
      text = function(r) return r.money and NS.WikiList.money(r.money) or "?" end }
  end
  return { rows = rows, columns = columns, link = offerLink, counts = counts,
    slotKey = "offers/" .. z.key .. "/" .. key .. (outside and "/away" or ""),
    rowKey = function(r) return r.pathKey or r.id end,
    empty = "No matching quests.", tip = function(r) return { r.name, r.status } end }
end

-- Registering the page kinds
---------------------------------------------------------------------------------------------------------------

local shown = false
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and (c.kind == "quests" or c.kind == "questProgress") or false
  if shown and not here and (#T.rows > 0 or T.job or T.directory) then WQ.tableLeft() end
  shown = here
end

---------------------------------------------------------------------------------------------------------------
-- The character's quest events: a quest page, the table or the board shown is judged again
---------------------------------------------------------------------------------------------------------------
-- The events Candle's own window listens to (Window.lua), through Candle's one event frame (NS.on, Core.lua): no frame
-- of ours. A burst of events is one refresh WQ.REFRESH_DELAY seconds later (NS.after: never in the frame of the
-- events, so never inside the login's storm), and only while one of this section's pages is the one shown; the page
-- then re-reads the state (NS.envVersion moved): a quest page its facts, the index its state or membership,
-- the board its counts (the last whole count shown meanwhile). Shut, the window is only
-- marked to build its page again when next shown (Wiki.rebuild). Errors are caught; after WQ.ERR_CAP the hook stops.
-- It only reads: nothing here can reach a quest action (tests/lua/noauto_test.lua).
WQ.EVENTS = { "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }
WQ.REFRESH_DELAY = 0.5
WQ.ERR_CAP = 5
local QUEST_KINDS = { quest = true, quests = true, questProgress = true, questTrees = true, offers = true }
local ev = { pending = false, errors = 0, off = false, heard = {}, runs = 0, marked = 0 }
WQ.eventState = ev

local function questPageCurrent()
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  return c and (QUEST_KINDS[c.kind] or c.kind == "place" and c.tab == "quests") or false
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
  Wk.register("offers", { title = "At my level", build = offerModel })
  Wk.register("quest", { section = "quests", title = function(id) return WQ.name(id) end,
    crumbs = WQ.crumbs,
    build = function(id, variant, ctx) return WQ.build(id, variant, ctx) end })
  Wk.register("quests", {
    crumbs = function() return {} end,
    children = { { title = "Quest index", kind = "quests" },
      { title = "Quest chains", kind = "questTrees", allIds = true },
      { title = "Progress by zone", kind = "questProgress", variant = "zone" },
      { title = "Endgame chains", kind = "questProgress", variant = "chains" } },
    build = function(id, variant, ctx)
      local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
      -- The redesign owns its filters. Keep legacy saved searches on Query.
      if NS.CompendiumQuestIndex and not next(picks)
        and NS.DB and NS.DB.questIds and NS.DB.quest then
        return NS.CompendiumQuestIndex(tableEnv(),variant,ctx and ctx.tab)
      end
      local m = WQ.tableModel(picks, variant, ctx and ctx.bookmark)
      if not T.ready or T.restate then Wk.wait(tableWork()) end
      return m
    end })
  Wk.register("questTrees", { section = "quests", title = function() return "Quest chains" end,
    crumbs = function(key)
      local d = DB()
      local z = key and d and not placeHidden(key) and call(d.zone, key, WQ.side())
      if z and z.name then return { { text = z.name, kind = "quests", variant = key } } end
      return {}
    end,
    build = function(key, variant, ctx)
      local side = WQ.side()
      local function warm() return not WQ.warmNames(side, 200) end
      if NS.Model and NS.Model.warmNames and warm() and Wk.wait({ step = warm }) then
        return { title = "Quest chains", sections = { { kind = "loading" } } }
      end
      return WQ.treeModel(key, ctx and ctx.bookmark, true)
    end })
  Wk.register("questProgress", { section = "quests",
    title = function(id, variant) return variant == "chains" and "Endgame chains" or "Progress by zone" end,
    build = function(id, variant, ctx)
      local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
      return WQ.board(variant, picks, ctx and ctx.bookmark)
    end })
  if not WQ.listening and isFn(Wk.listen) then WQ.listening = true Wk.listen(onWiki) end
  WQ.hookEvents()
  return true
end
WQ.register = register
register()

return WQ
