-- Kobold's Candle: the Monsters tab of the hub's shelf, design A "picture tiles" (the owner's pick of 2026-12-14;
-- docs/work/kobolds-compendium/prototype/shelf-tabs.html, shots shelf_monsters_A_*.png). LOGIC: plain Lua 5.1, no
-- game call, no frame. HubTabMonsters.lua draws what this file answers. notes/hub-tab-monsters.md. NOT SEEN IN GAME.
--
-- The monsters themselves are NOT worked out here: they are the "mob" tab's rows of NS.HubShelfData.model (the
-- creatures the player's side can attack on the shown map; notes/hub-shelf-data.md), used as they are. This file adds
-- what a tile needs:
--   D.layout(w, h) -> L                 the grid in a body box of w x h: cols, rows, tileW, tileH, where the bar ends
--   D.window(n, L, first, note)         the scroll arithmetic, whole rows only: first, maxFirst, totalRows, noteRow
--   D.order() / D.setOrder(key)         "quest" (default) | "level" | "kind" | "gold", kept for the session
--   D.kindOf(id) -> { type, mark, family, key } | nil
--                                       a creature's kind from the Compendium part (C.kind, through WikiData.cp), read
--                                       once per creature and session; mark "~" when it is the original game's
--   D.kindStep(rows) -> more            By kind needs every row's kind: KIND_SLICE unread ones a call
--   D.needs(env, rows) -> byNpc, sig    which of these monsters a held quest needs, with the player's own count:
--                                       NS.TipIndex.build (the tooltips' index: a kill objective, or the creature
--                                       drops an item objective) and NS.View.objectives (the cards' counts). Nothing
--                                       is re-derived here.
--   D.levelText(row), D.levelColour(row, env)   "50-51"; the colour KEY by NS.Rules.colour (the quests' own rule)
--   D.tiles(rows, env, order, needs) -> list, info      the tiles in that order (By kind: one flow; info.kinds)
--   D.kindLine(info) -> "Undead 31 · Humanoid 20" | nil  By kind's words on the bar's key line
--   D.tilesFor(model, env) -> list, info                the same, kept while nothing it reads has changed
--   D.tip(tile) -> rows                 the tooltip's lines (text and a colour KEY each)
--   D.foot(model, list, L, env) -> text|nil   the one small line at the foot: what is NOT listed, as counts
--   D.stats                             work counted for the tests: kindReads, indexBuilds, objectiveReads, builds
--
-- A tile: { key = "mob:<id>", id, row (the shelf's row, the thing Hub.select takes), name, level, colour, count,
--           countText ("x45": the spawn points on this map), need = nil | { text, done, quests = {...}, open },
--           rank = nil | { word, edge }, kind, guess }
-- need.text nil: a held quest needs it but no count could be read (the badge shows the mark alone, never "?/8").

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local D = NS.HubTabMonstersData or {}
NS.HubTabMonstersData = D

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, ceil, max, min, huge = math.floor, math.ceil, math.max, math.min, math.huge
local sort, concat = table.sort, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

---------------------------------------------------------------------------------------------------------------
-- The grid (the prototype's: tiles about 112 wide and 64 tall, 5 apart, 8 from the sides, under a 22 high bar)
---------------------------------------------------------------------------------------------------------------

-- bar: the line of sort chips and the key. tileW: the least width of a tile (the columns share what is left).
-- tileH: a tile's height when there is room; tileMin: the least, before a row is given up. name: the name strip.
-- note: the small line at the foot. max: the most tiles ever drawn at once (so the most figures).
D.SIZE = { bar = 22, padX = 8, gap = 5, top = 4, foot = 2, tileW = 112, tileH = 64, tileMin = 52, name = 16, note = 16,
  max = 48 }

-- -> { w, h, cols, rows, tileW, tileH, stepX, stepY, x0, y0, gridH, visible }
-- rows: the whole rows the box has room for (0: the bar alone). The tiles take the height the rows leave, from
-- tileMin up to tileH, so a box of 152 shows two rows and a box of 218 three, each whole.
function D.layout(w, h)
  local Z = D.SIZE
  w, h = max(1, floor(tonumber(w) or 0)), max(1, floor(tonumber(h) or 0))
  local cols = max(1, floor((w - 2 * Z.padX + Z.gap) / (Z.tileW + Z.gap)))
  local tileW = max(1, floor((w - 2 * Z.padX - (cols - 1) * Z.gap) / cols))
  local avail = h - Z.bar - Z.top - Z.foot
  local rows, tileH = 0, Z.tileH
  local r = 1
  while true do
    local th = floor((avail - (r - 1) * Z.gap) / r)
    if th < Z.tileMin then break end
    rows, tileH = r, min(Z.tileH, th)
    r = r + 1
  end
  -- never more tiles than the cap (a very large window): whole rows are given up, not columns
  while rows > 1 and rows * cols > Z.max do rows = rows - 1 end
  if rows * cols > Z.max then
    cols = max(1, floor(Z.max / max(1, rows)))
    -- (review SM2) fewer columns: they share the whole width again
    tileW = max(1, floor((w - 2 * Z.padX - (cols - 1) * Z.gap) / cols))
  end
  return { w = w, h = h, cols = cols, rows = rows, tileW = tileW, tileH = tileH, stepX = tileW + Z.gap,
    stepY = tileH + Z.gap, x0 = Z.padX, y0 = Z.bar + Z.top, gridH = h - Z.bar, visible = rows * cols }
end

-- The scroll, in whole rows. n tiles; first = the first row shown (0 based). With a note line the list is one line
-- longer: when the rows fill the box, one more step shows the note under the last row.
-- -> { first, maxFirst, totalRows, shownRows, noteRow (the row slot the note stands in, nil: not in view) }
function D.window(n, L, first, note)
  local cols, rows = max(1, L.cols), L.rows
  local total = ceil(max(0, n) / cols)
  local extra = 0
  if note and rows > 0 and total >= rows then
    -- the note fits under a full box only when the rows leave it room
    local spare = L.gridH - D.SIZE.top - rows * L.stepY
    if spare < D.SIZE.note then extra = 1 end
  end
  local maxFirst = max(0, total - rows + extra)
  first = max(0, min(floor(tonumber(first) or 0), maxFirst))
  local shown = max(0, min(rows, total - first))
  local noteRow = nil
  if note and rows > 0 then
    local under = D.SIZE.top + shown * L.stepY
    if first + shown >= total and under + D.SIZE.note <= L.gridH then noteRow = shown end
  end
  return { first = first, maxFirst = maxFirst, totalRows = total, shownRows = shown, noteRow = noteRow }
end

---------------------------------------------------------------------------------------------------------------
-- The four orders
---------------------------------------------------------------------------------------------------------------

D.ORDERS = { "quest", "level", "kind", "gold" }
D.ORDER_LABEL = { quest = "Your quests first", level = "By level", kind = "By kind", gold = "Gold/kill" }
local orderNow, descending = "quest", false
function D.order() return orderNow end
function D.descending() return descending end
function D.setOrder(key, desc)
  desc = desc == true
  if not D.ORDER_LABEL[key] or (key == orderNow and desc == descending) then return false end
  orderNow, descending = key, desc
  return true
end
function D.reset() orderNow, descending = "quest", false end

---------------------------------------------------------------------------------------------------------------
-- A creature's kind (beast, humanoid, undead ...): the Compendium part's, read once per creature
---------------------------------------------------------------------------------------------------------------

D.KIND_SLICE = 40                      -- unread kinds a step reads (By kind)
D.OTHER = "Other"                      -- no kind in the data, or the client's "Not specified"
-- the groups' order under By kind: the kinds a player meets most first; a kind not named here goes before Other
D.KIND_ORDER = { "Humanoid", "Beast", "Undead", "Demon", "Elemental", "Dragonkin", "Giant", "Mechanical", "Critter",
  "Totem", "Non-combat Pet" }
D.stats = { kindReads = 0, indexBuilds = 0, objectiveReads = 0, builds = 0 }

local kinds = {}                       -- npc id -> { type, mark, family, key } | false (read, the data has none)
local kindEpoch = 0                    -- goes up with every kind read: a kept list of tiles is then out of date

local function readKind(id)
  D.stats.kindReads = D.stats.kindReads + 1
  kindEpoch = kindEpoch + 1
  local WD = NS.WikiData
  local rec = false
  if isTable(WD) and isFn(WD.cp) then
    local ok, kd = pcall(WD.cp, "kind", id)
    if ok and isTable(kd) and type(kd.type) == "string" and kd.type ~= "" and kd.type ~= "Not specified" then
      local mark = isFn(WD.kindMark) and WD.kindMark(kd.type_mark, kd.type_from) or kd.type_mark
      local fam = type(kd.family) == "string" and kd.family ~= "" and kd.family or nil
      -- "~": the original game's, not seen in WoW Forever. Any other source (seen, the client's own tables) is plain.
      rec = { type = kd.type, mark = mark == "~" and "~" or nil, family = fam,
        key = fam and (kd.type .. "/" .. fam) or kd.type }
    end
  end
  kinds[id] = rec
  return rec
end

function D.kindKnown(id) return kinds[id] ~= nil end
function D.kindOf(id)
  if id == nil then return nil end
  local rec = kinds[id]
  if rec == nil then rec = readKind(id) end
  return rec or nil
end
-- (tests) forget every kind read
function D.forgetKinds() kinds, kindEpoch = {}, kindEpoch + 1 end

-- One slice of By kind's reading: up to KIND_SLICE creatures whose kind was not read yet. -> more (some are left)
function D.kindStep(rows)
  local left = D.KIND_SLICE
  for _, r in ipairs(rows or {}) do
    if isTable(r) and r.id ~= nil and kinds[r.id] == nil then
      if left <= 0 then return true end
      readKind(r.id)
      left = left - 1
    end
  end
  return false
end
function D.kindsReady(rows)
  for _, r in ipairs(rows or {}) do
    if isTable(r) and r.id ~= nil and kinds[r.id] == nil then return false end
  end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The quest badge: which monsters the held quests need, with the player's own count
---------------------------------------------------------------------------------------------------------------

D.NEED = "need"                        -- a quest needs it and no count could be read
local idxKey, idx = nil, nil

-- the tooltips' index of the held quests (TipIndex.build), built again only when the log holds other quests
local function indexOf(env)
  local TI = NS.TipIndex
  if not (isTable(TI) and isFn(TI.build)) or not isTable(env) or not isTable(env.log) then return nil end
  local ids = {}
  for q in pairs(env.log) do if type(q) == "number" then ids[#ids + 1] = q end end
  if #ids == 0 then return nil end
  sort(ids)
  local key = tostring(env.side) .. ":" .. concat(ids, ",")
  if key ~= idxKey then
    D.stats.indexBuilds = D.stats.indexBuilds + 1
    local ok, built = pcall(TI.build, env)
    idx, idxKey = (ok and isTable(built)) and built or nil, key
  end
  return idx
end

-- "4/15": the player's own count. Never "?/8" (the tooltips' rule, review MT11): with no count of the game's or the
-- bags', nil (the badge then shows the quest mark alone; the tooltip says the need).
local function countText(o)
  local need = tonumber(o.need)
  if need and need > 0 then
    if type(o.have) ~= "number" then return nil end
    return tostring(o.have) .. "/" .. tostring(need)
  end
  if type(o.have) == "number" and o.have > 0 then return tostring(o.have) end
  return nil
end
D.countText = countText

local function itemName(id, env)
  local d = NS.DB
  if isTable(d) and isFn(d.item) then
    local ok, it = pcall(d.item, id, env.side)
    if ok and isTable(it) and type(it.name) == "string" then return it.name end
  end
  return "item " .. tostring(id)
end

-- open before done; a kill objective before "it drops ..."; then the quest's name
local function byNeed(a, b)
  if a.done ~= b.done then return not a.done end
  local va, vb = a.via and 1 or 0, b.via and 1 or 0
  if va ~= vb then return va < vb end
  if a.name ~= b.name then return a.name < b.name end
  return a.quest < b.quest
end

-- rows: the shelf's monster rows. -> { [npc id] = { text, done, open, quests = { line, ... } } }, sig
-- line = { quest, name, text ("4/15" | "?/8" | "2" | nil), have, need, done, via (the item's name | nil) }
-- A monster is done (green) when every held quest that needs it has that objective finished, or is ready to hand
-- in; it leaves the list when the quest leaves the log. Only the quests tied to a monster of `rows` are read.
function D.needs(env, rows)
  local out, sigs = {}, {}
  local index = indexOf(env)
  if not (index and isTable(index.npc)) then return out, "" end
  local TI, V, DBs = NS.TipIndex, NS.View, NS.DB
  local memo = {}
  local function objectivesOf(qid)
    local hit = memo[qid]
    if hit ~= nil then return hit or nil end
    D.stats.objectiveReads = D.stats.objectiveReads + 1
    local objs = false
    if isTable(V) and isFn(V.objectives) and isTable(DBs) and isFn(DBs.quest) then
      local okQ, q = pcall(DBs.quest, qid, env.side)
      if okQ and isTable(q) then
        local ok, list = pcall(V.objectives, q, env)
        if ok and isTable(list) then objs = list end
      end
    end
    memo[qid] = objs
    return objs or nil
  end
  for _, r in ipairs(rows or {}) do
    local entries = isTable(r) and index.npc[r.id] or nil
    if entries then
      local rec = { quests = {}, open = 0 }
      for _, e in ipairs(entries) do
        local ready = env.log[e.quest] == "ready"
        local line = { quest = e.quest, done = ready }
        local okN, nm = pcall(TI.questName, index, e.quest, env)
        line.name = (okN and type(nm) == "string") and nm or ("quest " .. tostring(e.quest))
        if e.via then line.via = itemName(e.via, env) end
        for _, o in ipairs(objectivesOf(e.quest) or {}) do
          if isTable(o) and o.id == e.target and o.kind == e.objKind then
            line.have, line.need = type(o.have) == "number" and o.have or nil, tonumber(o.need)
            line.text = countText(o)
            line.done = ready or o.done == true
            break
          end
        end
        rec.quests[#rec.quests + 1] = line
        if not line.done then rec.open = rec.open + 1 end
      end
      sort(rec.quests, byNeed)
      local first = rec.quests[1]
      rec.done = rec.open == 0
      -- the badge: the first open need's own count (a done one only when every need is done); nil: the mark alone
      rec.text = first.text
      out[r.id] = rec
      sigs[#sigs + 1] = tostring(r.id) .. "=" .. tostring(rec.text) .. (rec.done and "d" or "o") .. #rec.quests
    end
  end
  return out, concat(sigs, ";")
end

---------------------------------------------------------------------------------------------------------------
-- Level, rank, the tiles
---------------------------------------------------------------------------------------------------------------

-- A creature the Quests part lacks has no level of the data's; the levels counted in WoW Forever (row.seen) stand in.
local function levelsOf(r)
  local lo, hi = tonumber(r.minLevel), tonumber(r.maxLevel)
  if not lo and isTable(r.seen) then lo, hi = tonumber(r.seen[1]), tonumber(r.seen[2]) end
  if lo and not hi then hi = lo end
  if hi and not lo then lo = hi end
  if lo and hi and hi < lo then hi = lo end
  return lo, hi
end
D.levelsOf = levelsOf

function D.levelText(r)
  local lo, hi = levelsOf(r)
  if not lo then return nil end
  if hi > lo then return lo .. "-" .. hi end
  return tostring(lo)
end

-- The colour KEY of a creature's level for this character: the quests' own rule (Rules.colour's thresholds and the
-- game's grey range, env.trivial), asked with the creature's highest level. nil: the level or the character's is not
-- known (drawn plain). Only env.level and env.trivial are handed on: the rule never asks the game about a quest.
function D.levelColour(r, env)
  local _, hi = levelsOf(r)
  local R = NS.Rules
  if not hi or not isTable(env) or type(env.level) ~= "number" or not (isTable(R) and isFn(R.colour)) then return nil end
  local ok, key, hard = pcall(R.colour, { level = hi }, { level = env.level, trivial = env.trivial }, "open")
  -- 5 or more levels above: the rule's "hard" (orange with the hard label for a quest) is red for a monster, as the
  -- game's own level colours run grey, green, yellow, orange, red
  if ok and key == "orange" and hard then return "red" end
  if ok and type(key) == "string" then return key end
  return nil
end

-- the data's rank (the scan row's `rank`): 1 elite, 2 rare elite, 3 boss, 4 rare. The edge: gold or silver.
D.RANK = { [1] = { word = "ELITE", edge = "gold", say = "elite" }, [2] = { word = "RARE ELITE", edge = "gold", say = "rare elite" },
  [3] = { word = "BOSS", edge = "gold", say = "boss" }, [4] = { word = "RARE", edge = "silver", say = "rare" } }

local function byLevel(a, b)
  local la, lb = a.lo or huge, b.lo or huge
  if la ~= lb then return la < lb end
  local ha, hb = a.hi or huge, b.hi or huge
  if ha ~= hb then return ha < hb end
  if a.name ~= b.name then return a.name < b.name end
  return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
end
-- needed and not finished first, then needed and finished, then the rest
local function needClass(t) return (not t.need) and 2 or (t.need.done and 1 or 0) end
local function byQuest(a, b)
  local ca, cb = needClass(a), needClass(b)
  if ca ~= cb then return ca < cb end
  return byLevel(a, b)
end
local kindRank = nil
local function rankOfKind(k)
  if not kindRank then
    kindRank = {}
    for i, name in ipairs(D.KIND_ORDER) do kindRank[name] = i end
  end
  if k == D.OTHER then return 1000 end
  return kindRank[k] or 500
end
local function byKind(a, b)
  local ka, kb = rankOfKind(a.kind), rankOfKind(b.kind)
  if ka ~= kb then return ka < kb end
  if a.kind ~= b.kind then return tostring(a.kind) < tostring(b.kind) end
  return byLevel(a, b)
end

-- rows: the shelf's monster rows, as they are. order: "quest" | "level" | "kind" | "gold". D.goldStep finishes gold order.
-- -> list, info = { n (monsters), needed (with an open quest need), done, order, kinds = { { kind, n } } | nil }
-- By kind reads every row's kind (D.kindOf: the caller steps D.kindStep first when that must not happen at once).
function D.tiles(rows, env, order, needs, desc)
  D.stats.builds = D.stats.builds + 1
  order = D.ORDER_LABEL[order] and order or "quest"
  needs = isTable(needs) and needs or {}
  local list = {}
  local info = { n = 0, needed = 0, done = 0, order = order }
  for _, r in ipairs(rows or {}) do
    if isTable(r) and r.id ~= nil then
      local lo, hi = levelsOf(r)
      local t = { key = "mob:" .. tostring(r.id), id = r.id, row = r, name = tostring(r.name or ("creature " .. tostring(r.id))),
        lo = lo, hi = hi, level = D.levelText(r), colour = D.levelColour(r, env),
        count = tonumber(r.points), need = needs[r.id], rank = D.RANK[tonumber(r.rank) or 0], guess = r.guess == true or nil }
      -- "x45": how many places it stands at on this map (U+00D7, the prototype's sign)
      t.countText = (t.count and t.count > 0) and ("\195\151" .. t.count) or nil
      if order == "kind" then
        local k = D.kindOf(r.id)
        t.kind = k and k.type or D.OTHER
      end
      if t.need then
        if t.need.done then info.done = info.done + 1 else info.needed = info.needed + 1 end
      end
      list[#list + 1] = t
    end
  end
  info.n = #list
  local less = order == "kind" and byKind or (order == "level" and byLevel or byQuest)
  if desc then
    sort(list, function(a, b)
      if order == "level" and (a.lo == nil) ~= (b.lo == nil) then return a.lo ~= nil end
      return less(b, a)
    end)
  else
    sort(list, less)
  end
  if order == "kind" then
    -- ONE flow, no heading tiles (at 738 x 152 two rows of six: a heading would cost a monster's place); the kinds and
    -- their counts are said on the bar's key line instead (D.kindLine), and each tile's icon / tooltip names its kind
    local groups, last = {}, nil
    for _, t in ipairs(list) do
      if not last or last.kind ~= t.kind then
        last = { kind = t.kind, n = 0 }
        groups[#groups + 1] = last
      end
      last.n = last.n + 1
    end
    info.kinds = groups
  end
  return list, info
end

-- By kind's key line: "Undead 31 · Humanoid 20 · Beast 12" (the kinds in the tiles' order)
function D.kindLine(info)
  local parts = {}
  for _, g in ipairs(isTable(info) and info.kinds or {}) do parts[#parts + 1] = tostring(g.kind) .. " " .. g.n end
  if #parts == 0 then return nil end
  return concat(parts, " \194\183 ")
end

-- The tiles of a shelf model's monster rows, kept while the rows, the order, the quests' counts, the character's level
-- and the kinds read are what they were (a repaint for a pick or a figure builds nothing).
local kept = nil
function D.tilesFor(model, env)
  env = isTable(env) and env or {}
  local rows = isTable(model) and isTable(model.rows) and model.rows or {}
  local order = orderNow
  local needs, sig = D.needs(env, rows)
  local epoch = order == "kind" and kindEpoch or 0
  local k = kept
  if k and k.rows == rows and k.n == #rows and k.order == order and k.desc == descending and k.sig == sig and k.level == env.level
    and k.trivial == env.trivial and k.epoch == epoch then
    return k.list, k.info
  end
  local list, info = D.tiles(rows, env, order, needs, descending)
  kept = { rows = rows, n = #rows, order = order, desc = descending, sig = sig, level = env.level, trivial = env.trivial,
    epoch = order == "kind" and kindEpoch or 0, list = list, info = info }
  return list, info
end
function D.forget() kept, idxKey, idx = nil, nil, nil end

---------------------------------------------------------------------------------------------------------------
-- A tile's tooltip, and the one line at the foot
---------------------------------------------------------------------------------------------------------------

-- Sort only on request, pricing a few monsters per frame. Unknown amounts stay last
-- either way. A rare item can never move a monster up this list.
function D.goldStep(job, desc)
  local list = job.list
  local last = min(#list, job.pos + 5)
  for i = job.pos, last do
    local t = list[i]
    t.gold = NS.WikiCreature.killValue(t.id, nil, nil, job.quotes)
  end
  job.pos = last + 1
  if last < #list then return true end
  sort(list, function(a, b)
    local av, bv = a.gold.base, b.gold.base
    if av == bv then return byLevel(a, b) end
    if not av or not bv then return av ~= nil end
    if desc then return av > bv end
    return av < bv
  end)
  job.pos, job.quotes = nil, nil
  return false
end

-- For the other orders, read only visible tiles. The hover shows the full amount.
function D.goldText(t, quotes)
  if quotes then t.gold = NS.WikiCreature.killValue(t.id, nil, nil, quotes) end
  local c = t.gold.base
  if not c then return "Unknown" end
  if c == 0 then return "0c" end
  if c < 1 then return "<1c" end
  if c < 100 then return floor(c + .5) .. "c" end
  if c < 1000 then return string.format("%.1fs", c / 100) end
  if c < 10000 then return floor(c / 100 + .5) .. "s" end
  if c < 100000 then return string.format("%.1fg", c / 10000) end
  return floor(c / 10000 + .5) .. "g"
end

D.CLICK = "Click: show on the map"
D.NO_DATA = "no data yet"
D.GUESS = "Side unknown"

-- -> { { text, colour = a colour KEY | nil }, ... } (the drawing turns the keys into colours; the first is the name)
function D.tip(t)
  if not isTable(t) or t.heading then return nil end
  local rows = { { text = t.name, colour = "title" } }
  if t.level then
    rows[#rows + 1] = { text = "Level " .. t.level .. (t.rank and (" " .. t.rank.say) or ""), colour = t.colour or "text" }
  elseif t.rank then
    rows[#rows + 1] = { text = t.rank.say:sub(1, 1):upper() .. t.rank.say:sub(2) .. ", level: " .. D.NO_DATA, colour = "text" }
  else
    rows[#rows + 1] = { text = "Level: " .. D.NO_DATA, colour = "dim" }
  end
  local k = D.kindOf(t.id)
  if k then
    rows[#rows + 1] = { text = "Kind: " .. k.type .. (k.family and (" (" .. k.family .. ")") or ""),
      colour = "text" }
  else
    rows[#rows + 1] = { text = "Kind: " .. D.NO_DATA, colour = "dim" }
  end
  if t.count and t.count > 0 then
    rows[#rows + 1] = { text = t.count == 1 and "1 place on this map" or (t.count .. " places on this map"), colour = "text" }
  else
    rows[#rows + 1] = { text = "Places: " .. D.NO_DATA, colour = "dim" }
  end
  for _, q in ipairs(t.need and t.need.quests or {}) do
    local what = q.via and (": drops " .. q.via) or ""
    local count = q.text and ((q.via and " " or ": ") .. q.text) or ""
    if not q.text and q.need and q.need > 0 then count = q.via and (" (" .. q.need .. ")") or (": " .. q.need) end
    if q.done then
      rows[#rows + 1] = { text = "Done for " .. q.name .. what .. count, colour = "done" }
    else
      rows[#rows + 1] = { text = "Needed for " .. q.name .. what .. count, colour = "need" }
    end
  end
  if t.gold then
    for _, line in ipairs(t.gold.tip) do rows[#rows + 1] = { text = line, colour = "text" } end
  end
  if t.guess then rows[#rows + 1] = { text = D.GUESS, colour = "dim" } end
  rows[#rows + 1] = { text = D.CLICK, colour = "dim" }
  return rows
end

-- The foot line: what the list leaves out, as counts, in the data's own words (the NPCs tab's note says the same);
-- a place with almost nothing to fight (a city) says so first. Shown small under the last row.
D.FEW = "Nothing else to fight in %s."
D.FEW_HERE = "Nothing else to fight here."
D.PEOPLE = "Its %s people are under NPCs."
local function num(n)
  local s = tostring(floor(tonumber(n) or 0))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end
function D.foot(model, list, L, env)
  if not isTable(model) then return nil end
  local H = NS.HubShelfData or {}
  local parts = {}
  local n = 0
  for _, t in ipairs(list or {}) do if not t.heading then n = n + 1 end end
  local c = isTable(model.counts) and model.counts or {}
  if n > 0 and n < max(1, isTable(L) and L.cols or 1) then
    local name = nil
    local PD = NS.WikiPlaceData
    if isTable(PD) and isFn(PD.zone) and model.zone then
      local ok, z = pcall(PD.zone, model.zone)
      if ok and isTable(z) and type(z.name) == "string" and z.name ~= "" then name = z.name end
    end
    local s = name and D.FEW:format(name) or D.FEW_HERE
    local npcs = nil
    for _, tb in ipairs(isTable(model.tabs) and model.tabs or {}) do
      if isTable(tb) and tb.key == "npc" and type(tb.n) == "number" then npcs = tb.n end
    end
    if npcs and npcs > 0 then s = s .. " " .. D.PEOPLE:format(num(npcs)) end
    parts[#parts + 1] = s
  end
  local words = {}
  if (tonumber(c.theirs) or 0) > 0 and H.THEIRS_NOTE and isTable(H.SIDE_NAME) then
    -- the other side's name: the counts were made for the character's side (env.side)
    local side = isTable(env) and env.side or nil
    local other = side == "A" and "H" or (side == "H" and "A" or nil)
    if other then words[#words + 1] = H.THEIRS_NOTE:format(num(c.theirs), H.SIDE_NAME[other]) end
  end
  if (tonumber(c.unknown) or 0) > 0 and H.UNKNOWN_NOTE then words[#words + 1] = H.UNKNOWN_NOTE:format(num(c.unknown)) end
  if (tonumber(c.folk) or 0) > 0 and H.FOLK_NOTE then words[#words + 1] = H.FOLK_NOTE:format(num(c.folk)) end
  if #words > 0 then parts[#parts + 1] = concat(words, "; ") end
  if type(model.note) == "string" and model.note ~= "" then parts[#parts + 1] = model.note end
  if #parts == 0 then return nil end
  return concat(parts, " ")
end

return D
