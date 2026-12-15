-- Kobold's Candle: crowded quests folded into one row (ticket M1-094, 2026-12-15; the owner picked design B for the
-- books and design A for the other groups, M1-093; notes/hub-groups.md). LOGIC ONLY: no game call, no frame. The
-- shelf's data (HubShelfData) folds its quest lists through it; the map's model (Marks.lua) asks it which group a
-- giver's quests belong to. NOT SEEN IN GAME.
--
--   HubGroups.MIN = 4                a group of fewer rows in one list is not folded
--   HubGroups.NEAREST = 3            the books always show this many nearest under their folded row
--   HubGroups.LIST                   THE hand list (titles, and what the data cannot tell): see below
--   HubGroups.classify(id, env) -> c | nil      which group a quest belongs to (kept per quest and side):
--       c = { key, title, entry (the hand list's, or nil for the data's own rule), role = "book" | "milestone" |
--             "member", need = the books a milestone asks (milestone) }
--   HubGroups.fold(rows, env, opts) -> out, info
--       rows: one shelf list's quest rows (HubShelfData's take / status rows; never written). opts = { list = "take" |
--       "notyet" | "never" | "done", zone, map, all = View.rows(zone, env, { all = true }) (the books' progress) }.
--       out: the same rows with each group of MIN or more rows in this list replaced, at its first row's place, by
--       a head row and (opened, or the books' nearest three) its lines. info = { n = the rows a player counts (a
--       folded group is ONE), groups = { g ... } }
--   HubGroups.count(rows, env) -> n  the same count without building rows (the chips' and tabs' numbers)
--   HubGroups.isOpen(list, key) / setOpen(list, key, on) / toggle(list, key)   the fold, kept for the session only;
--       nothing opens by itself
--   HubGroups.setHere(map, x, y)     where the character stands (the drawing asks env.spot and hands it in; nil:
--       not known). Only for the books' distance: no distance is shown without it, never a guessed one
--   HubGroups.markOf(ids, env, zone) -> { key, title, n, mine, ids } | nil   a giver mark's quests in a group the
--       shelf's take list FOLDED on that zone (HubGroups.publish, review M1-M3: one source for the shelf, the mark's
--       badge and its hover); n is the shelf's own number
--
-- What a group is (notes/hub-groups.md):
--   1. the hand list, first match wins: a quest whose NAME matches one of an entry's patterns, or whose giver is one
--      of an entry's npc ids (review H1: never a giver's name; for the books, also the data's `new`, and the one
--      objective an item lying in the world, or the text asking "hand in N books")
--   2. else the data's own rule: a quest the data flags repeatable (Labels.isRepeatable: special bit 1, the daily /
--      weekly / monthly flags) is grouped with the other repeatables of the SAME GIVER (npc id; the giver's name when
--      an object or an item starts it) in that list
--   3. MIN or more rows of one group in one list: folded; fewer: left as quests
-- Signals the data does not have (notes/quest-groups-notes, M1-093): a group id, the quest sort (empty for all of
-- these), how many cloths a donation asks. Hence the hand list.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubGroups = NS.HubGroups or {}
NS.HubGroups = HubGroups

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, sqrt, format = math.floor, math.sqrt, string.format

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local EMPTY = {}

HubGroups.MIN = 4
HubGroups.NEAREST = 3

-- THE hand list. Each entry: key, title (the folded row's words), style ("books": design B, progress and the nearest
-- three, on the "You can take" list; every other list and every other group: design A, one row that opens into a
-- small table), names (Lua patterns on the quest's name) and / or givers (the giver's name, exactly), why (where it
-- comes from). Owen Thadd and Oran Snakewrithe (Undercity), Garion Wendell and Jennea Cannon (Stormwind City) are the
-- library's people: the data's `new` (WoW Forever's own, the Season of Discovery books; not repeatable, so rule 2
-- cannot see them). The names are the data's own quest names over the six sweeps of M1-093 (Horde and Alliance at
-- 30, 45, 60).
HubGroups.LIST = {
  -- (review H1, 2026-12-15) the books by what the data says, never by a name: the giver is one of the four librarians BY
  -- NPC ID and the quest is the data's `new` (WoW Forever's own). Jennea Cannon is also Stormwind's mage trainer: her
  -- "Mirror Lake" (1861, not new) is one item found in the world too, and was taken for a book by her name.
  { key = "books", title = "Books", style = "books", new = true,
    giverIds = { 211022, 7825, 211033, 5497 },   -- Owen Thadd, Oran Snakewrithe (Undercity); Garion Wendell, Jennea Cannon (Stormwind)
    why = "WoW Forever's library books: the data's new flag AND one of the four librarians by npc id; a book is such a quest whose one objective is an item found in the world; \"Friend of the Library\" and the greater ones ask \"hand in N books\" in their text" },
  { key = "cloth", title = "Cloth hand-ins", names = { "^A Donation of ", "^Additional Runecloth$" },
    why = "the capitals' cloth quartermasters (and WoW Forever's two more): one quest per cloth, by name; only the last is flagged repeatable" },
  { key = "flowers", title = "Corrupted flowers",
    names = { "^Corrupted Songflower$", "^Corrupted Windblossom$", "^Corrupted Whipper Root$", "^Corrupted Night Dragon$" },
    why = "Felwood: each flower its own quest and its own giver (the flower); four names, one group" },
  { key = "writs", title = "Craftsman's Writs", names = { "^Craftsman's Writ %- " },
    why = "Eastern Plaguelands: item-started (no giver to group by), by name" },
  { key = "crates", title = "A Sealed Crate", names = { "^A Sealed Crate$" },
    why = "WoW Forever's own repeatable crates (The Barrens, Redridge Mountains): one name" },
  { key = "fishing", title = "Fishing hand-ins", names = { "^Master Angler$", "^Rare Fish %- " },
    why = "Stranglethorn Vale's fishing contest: by name" },
  { key = "librams", title = "Librams", names = { "^Libram of " },
    why = "the libram hand-ins, by name: Mathredis Firestar's five (Burning Steppes), Lorekeeper Lydros's three (Dire Maul), WoW Forever's item-started Libram of Binding (folded only where MIN or more stand in one list)" },
  { key = "calls", title = "Battleground calls", giverIds = { 15350, 15351 },  -- Horde Warbringer, Alliance Brigadier General
    why = "every quest of the two battleground envoys, by npc id (the calls to arms and the honor hand-ins; not repeatable in the data)" },
}
HubGroups.REPEAT_TITLE = "%s (repeatable)"     -- rule 2's title: the giver's name
HubGroups.BOOK_NEED = "hand in (%d+) books"    -- a milestone's own text (the data's, "You will need to hand in 10 books")

local opened = {}          -- [list .. ":" .. key] = true: opened by the player (this session)
local here = nil           -- { map, x, y } where the character stands, or nil

function HubGroups.isOpen(list, key) return opened[tostring(list) .. ":" .. tostring(key)] == true end
function HubGroups.setOpen(list, key, on)
  local k = tostring(list) .. ":" .. tostring(key)
  on = on == true
  if (opened[k] == true) == on then return false end
  opened[k] = on or nil
  return true
end
function HubGroups.toggle(list, key) return HubGroups.setOpen(list, key, not HubGroups.isOpen(list, key)) end
function HubGroups.reset() opened = {} here = nil end   -- (tests)

function HubGroups.setHere(map, x, y)
  map, x, y = tonumber(map), tonumber(x), tonumber(y)
  if map and x and y then here = { map = map, x = x, y = y } else here = nil end
end
function HubGroups.here() return here end

---------------------------------------------------------------------------------------------------------------
-- Reading the data (every call through pcall)
---------------------------------------------------------------------------------------------------------------

local function db(fn, ...)
  local D = NS.DB
  if not (isTable(D) and isFn(D[fn])) then return nil end
  local ok, a, b, c = pcall(D[fn], ...)
  if not ok then return nil end
  return a, b, c
end
local function questOf(id, side)
  local q = db("quest", id, side)
  if isTable(q) then return q end
  q = db("quest", id, side == "H" and "A" or "H")
  return isTable(q) and q or nil
end
-- the npc ids that start the quest (a set; empty: an object or an item starts it)
local function giverIds(q)
  local out = {}
  local v = isTable(q.starts) and q.starts.npc or nil
  if type(v) == "number" then v = { v } end
  for _, id in ipairs(isTable(v) and v or EMPTY) do if tonumber(id) then out[tonumber(id)] = true end end
  return out
end
-- the giver's name: the first npc, else the first object, that starts the quest (nil: item-started)
local function giverName(q)
  local s = isTable(q.starts) and q.starts or EMPTY
  for _, kind in ipairs({ "npc", "object" }) do
    local ids = s[kind]
    if type(ids) == "number" then ids = { ids } end
    for _, id in ipairs(isTable(ids) and ids or EMPTY) do
      local rec = db(kind, id)
      if isTable(rec) and type(rec.name) == "string" then return rec.name end
    end
  end
  return nil
end
local function repeatable(q)
  local L = NS.Labels
  if not (isTable(L) and isFn(L.isRepeatable)) then return false end
  local ok, r = pcall(L.isRepeatable, q)
  return ok and r == true
end
-- a collection: the quest's ONE objective is an item that lies in the world (the item's objects)
local function collectItem(q)
  local objs = isTable(q.objectives) and q.objectives or EMPTY
  if #objs ~= 1 or not isTable(objs[1]) or objs[1].kind ~= "item" then return nil end
  local it = db("item", objs[1].id)
  if isTable(it) and isTable(it.objects) and #it.objects > 0 then return it end
  return nil
end
-- the items a quest asks: { { id, name } } (the objective's count is not in the data for the cloth: not shown)
local function itemsOf(q)
  local out = {}
  for _, o in ipairs(isTable(q.objectives) and q.objectives or EMPTY) do
    if isTable(o) and o.kind == "item" and tonumber(o.id) then
      local it = db("item", o.id)
      out[#out + 1] = { id = tonumber(o.id), name = isTable(it) and it.name or nil }
    end
  end
  return out
end
HubGroups._itemsOf = itemsOf

local function setOf(list)
  local s = {}
  for _, v in ipairs(list or EMPTY) do s[v] = true end
  return s
end
for _, e in ipairs(HubGroups.LIST) do e.giverIdSet = setOf(e.giverIds) end

local kept = {}            -- [side .. id] = c | false
function HubGroups.forget() kept = {} end

-- -> c | nil (see the head of the file)
function HubGroups.classify(id, env)
  id = tonumber(id)
  if not id then return nil end
  local side = isTable(env) and env.side or nil
  local k = tostring(side) .. ":" .. id
  local hit = kept[k]
  if hit ~= nil then return hit or nil end
  kept[k] = false
  local q = questOf(id, side)
  if not q then return nil end
  local name = type(q.name) == "string" and q.name or ""
  local who = giverName(q)
  local starts = giverIds(q)
  local c = nil
  for _, e in ipairs(HubGroups.LIST) do
    local hitName = false
    for _, p in ipairs(e.names or EMPTY) do if name:find(p) then hitName = true break end end
    if hitName then c = { key = e.key, title = e.title, entry = e, role = "member" } break end
    local byGiver = false
    for gid in pairs(starts) do if e.giverIdSet[gid] then byGiver = true break end end
    if byGiver and e.new and q.new ~= true then byGiver = false end   -- (review H1) the books: the data's own flag too
    if byGiver then
      if e.style == "books" then
        local need = type(q.text) == "string" and tonumber(q.text:match(HubGroups.BOOK_NEED)) or nil
        if need then c = { key = e.key, title = e.title, entry = e, role = "milestone", need = need }
        elseif collectItem(q) then c = { key = e.key, title = e.title, entry = e, role = "book" } end
        -- the librarian's other quests (a drop to collect, a reward, a chain) are not books: left as quests
      else
        c = { key = e.key, title = e.title, entry = e, role = "member" }
      end
      if c then break end
    end
  end
  if not c and repeatable(q) then
    -- (review H1 audit) grouped by the giver's npc id (two people of one name are two givers), titled by the name
    local by = who or name
    local gid = nil
    for id2 in pairs(starts) do if not gid or id2 < gid then gid = id2 end end
    c = { key = "rep:" .. (gid and ("n" .. gid) or by), title = format(HubGroups.REPEAT_TITLE, by), role = "member" }
  end
  kept[k] = c or false
  return c
end

---------------------------------------------------------------------------------------------------------------
-- The books: where each lies, how far, how many handed in
---------------------------------------------------------------------------------------------------------------

local places = {}          -- [quest id] = place | false
-- -> { zone = "m1422", map, x, y, zoneName, more (other spots), item } | nil: the item's first object's first spot
local function bookPlace(id, side)
  local hit = places[id]
  if hit ~= nil then return hit or nil end
  places[id] = false
  local q = questOf(id, side)
  local it = q and collectItem(q)
  if not it then return nil end
  local best, spots = nil, 0
  for _, oid in ipairs(it.objects) do
    local o = db("object", oid)
    if isTable(o) and isTable(o.spawns) then
      local maps = {}
      for map in pairs(o.spawns) do if type(map) == "number" then maps[#maps + 1] = map end end
      table.sort(maps)
      for _, map in ipairs(maps) do
        for _, p in ipairs(o.spawns[map]) do
          local x, y = isTable(p) and tonumber(p[1]), isTable(p) and tonumber(p[2])
          if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
            spots = spots + 1
            if not best then best = { map = map, x = x, y = y } end
          end
        end
      end
    end
  end
  if not best then return nil end
  local key = "m" .. best.map
  local z = db("zone", key)
  best.zone = key
  best.zoneName = isTable(z) and z.name or nil
  best.more = spots - 1
  best.item = it.id
  best.itemName = it.name
  places[id] = best
  return best
end
HubGroups.bookPlace = bookPlace

local function world(map, x, y)
  local i, n, w = db("mapWorld", map, x, y)
  if type(i) == "number" and type(n) == "number" and type(w) == "number" then return i, n, w end
  return nil
end
local function continentOf(zoneKey)
  local P = NS.WikiPlaceData
  if not (isTable(P) and isFn(P.continentOf)) then return nil end
  local ok, c = pcall(P.continentOf, zoneKey)
  return ok and tonumber(c) or nil
end
HubGroups.CONT_WORDS = "%s, nearest first"
HubGroups.OTHER_WORDS = "%s"
local function continentName(c)
  local P = NS.WikiPlaceData
  local names = isTable(P) and isTable(P.CONT_NAME) and P.CONT_NAME or EMPTY
  return c and names[c] or nil
end

-- yards, rounded: to 10 under 1,000, else to 100 ("1,400 yd")
function HubGroups.yards(d)
  d = tonumber(d)
  if not d then return nil end
  local r = d < 1000 and (floor(d / 10 + 0.5) * 10) or (floor(d / 100 + 0.5) * 100)
  local s = tostring(r)
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s .. " yd"
end

---------------------------------------------------------------------------------------------------------------
-- Folding one list
---------------------------------------------------------------------------------------------------------------

-- a row that can be in a group: a quest of the data (a shelf row of kind "quest", or View's own row, or the never
-- scan's { id, q }); never a row of ours (a group's head, caption or line) or a quest the data does not hold
local function groupable(r)
  return isTable(r) and type(r.id) == "number" and not r.unknown and (r.kind == nil or r.kind == "quest")
end

-- the rows' groups in this list: { [key] = { c, rows } } and the keys in the order their first row comes
local function groupsOf(rows, env)
  local by, order = {}, {}
  for _, r in ipairs(rows) do
    local c = groupable(r) and HubGroups.classify(r.id, env) or nil
    if c then
      local g = by[c.key]
      if not g then g = { c = c, rows = {} } by[c.key] = g order[#order + 1] = c.key end
      g.rows[#g.rows + 1] = r
    end
  end
  return by, order
end

function HubGroups.count(rows, env)
  rows = isTable(rows) and rows or EMPTY
  local n = #rows
  local by = groupsOf(rows, env)
  for _, g in pairs(by) do
    if #g.rows >= HubGroups.MIN then n = n - #g.rows + 1 end
  end
  return n
end

-- the books' progress over the zone's whole view (View.rows(zone, env, { all = true })): every book of the group the
-- character can ever take here, the ones the game's record says are done, and the next milestone not done
local DONE_SECTIONS = { take = true, log = true, notyet = true, other = true, unsure = true }
local function progress(key, env, all)
  local total, done, seen = 0, 0, {}
  local next = nil
  for _, s in ipairs(isTable(all) and all or EMPTY) do
    if DONE_SECTIONS[s.key] then
      for _, r in ipairs(s.rows or EMPTY) do
        local id = tonumber(r.id)
        local mk = isTable(r.mark) and r.mark.mark or nil
        if id and not seen[id] and not (s.key == "other" and mk ~= "done") then
          seen[id] = true
          local c = HubGroups.classify(id, env)
          if c and c.key == key then
            local isDone = s.key == "other" and mk == "done"
            if c.role == "book" then
              total = total + 1
              if isDone then done = done + 1 end
            elseif c.role == "milestone" and not isDone then
              if not next or c.need < next.need then next = { need = c.need, id = id, name = r.name } end
            end
          end
        end
      end
    end
  end
  return { total = total, done = done, next = next }
end
HubGroups._progress = progress

-- one line of a group (a copy: the list's own rows are never written), kept per row so a repaint keeps it
local lines = setmetatable({}, { __mode = "k" })
local function lineOf(r, g, list)
  local l = lines[r]
  if not l then l = {} lines[r] = l end
  l.kind, l.wide, l.group, l.row, l.list = "groupLine", "line", g, r, list
  l.id, l.quest, l.key = "gl:" .. tostring(r.id), r.id, "gl:" .. list .. ":" .. tostring(r.id)
  l.name, l.base, l.tag, l.colour, l.level = r.name, r.base, r.tag, r.colour, r.level
  l.lvText, l.minText, l.from, l.where, l.xpText, l.at = r.lvText, r.minText, r.from, r.where, r.xpText, r.at
  l.rep = r.rep
  return l
end

local heads = {}           -- [list .. ":" .. key] = the head row (kept: a repaint keeps it)
local function headOf(list, key)
  local k = list .. ":" .. key
  local h = heads[k]
  if not h then h = { kind = "group", wide = "head", id = "group:" .. k, key = "group:" .. k } heads[k] = h end
  return h
end
local captions = {}
local function captionOf(list, g, i, text)
  local key = g.key
  local k = list .. ":" .. key .. ":" .. i
  local c = captions[k]
  if not c then c = { kind = "group", wide = "caption", id = "cap:" .. k, key = "cap:" .. k } captions[k] = c end
  c.text, c.group, c.list = text, g, list
  return c
end

HubGroups.NEAREST_WORDS = "The three nearest"
HubGroups.MILESTONE_WORDS = "hand in %d books"

-- the books of one folded group, ordered: the character's own continent (or the shown zone's) first, nearest first;
-- each line given its place, its yards (only from where the character stands) and its continent
local function orderBooks(g, env, opts)
  local side = isTable(env) and env.side or nil
  local ref, refFromMe = nil, false
  if here then
    local i, n, w = world(here.map, here.x, here.y)
    if i then ref, refFromMe = { i = i, n = n, w = w, cont = continentOf("m" .. here.map) }, true end
  end
  if not ref then
    -- not known where the character stands: the order is from the group's giver on the zone's own map (no yards
    -- shown: a distance from somewhere else would read as the character's)
    for _, r in ipairs(g.rows) do
      local p = isTable(r.at) and isTable(r.at.points) and r.at.points[1] or nil
      local map = opts.map
      if p and map then
        local i, n, w = world(map, tonumber(p[1]), tonumber(p[2]))
        if i then ref = { i = i, n = n, w = w, cont = continentOf(opts.zone) } break end
      end
    end
  end
  g.fromMe = refFromMe
  g.refCont = ref and ref.cont or continentOf(opts.zone)
  local books, rest = {}, {}
  for _, l in ipairs(g.lines) do
    local c = HubGroups.classify(l.quest, env)
    if c and c.role == "book" then
      local p = bookPlace(l.quest, side)
      l.place, l.dist, l.distText, l.cont = p, nil, nil, nil
      if p then
        l.cont = continentOf(p.zone)
        local i, n, w = world(p.map, p.x, p.y)
        if i and ref and i == ref.i then
          l.dist = sqrt((n - ref.n) ^ 2 + (w - ref.w) ^ 2)
          if refFromMe then l.distText = HubGroups.yards(l.dist) end
        end
      end
      books[#books + 1] = l
    else
      l.place, l.dist, l.distText, l.cont = nil, nil, nil, nil
      if c and c.role == "milestone" then l.need = c.need end
      rest[#rest + 1] = l
    end
  end
  local mine = g.refCont
  table.sort(books, function(a, b)
    local ha = (a.dist ~= nil) and 0 or ((mine and a.cont == mine) and 1 or 2)
    local hb = (b.dist ~= nil) and 0 or ((mine and b.cont == mine) and 1 or 2)
    if ha ~= hb then return ha < hb end
    if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
    local za = a.place and a.place.zoneName or "\255"
    local zb = b.place and b.place.zoneName or "\255"
    if za ~= zb then return za < zb end
    return tostring(a.base or a.name) < tostring(b.base or b.name)
  end)
  table.sort(rest, function(a, b) return (a.need or 999) < (b.need or 999) end)
  g.books, g.rest = books, rest
end

-- -> out, info (see the head of the file)
function HubGroups.fold(rows, env, opts)
  rows = isTable(rows) and rows or EMPTY
  opts = isTable(opts) and opts or {}
  local list = tostring(opts.list or "take")
  local by, order = groupsOf(rows, env)
  local folded, info = {}, { n = #rows, groups = {} }
  for _, key in ipairs(order) do
    local g0 = by[key]
    if #g0.rows >= HubGroups.MIN then
      local h = headOf(list, key)
      local e = g0.c.entry
      local g = { key = key, list = list, title = g0.c.title, entry = e, rows = g0.rows, n = #g0.rows,
        style = (list == "take" and isTable(e) and e.style == "books") and "books" or "table",
        open = HubGroups.isOpen(list, key), head = h, lines = {} }
      for i, r in ipairs(g0.rows) do g.lines[i] = lineOf(r, g, list) end
      h.group, h.name, h.n, h.list, h.open = g, g.title, g.n, list, g.open
      if g.style == "books" then
        orderBooks(g, env, opts)
        local pr = progress(key, env, opts.all)
        g.done, g.total, g.next = pr.done, pr.total, pr.next
        g.more = math.max(0, #g.books - HubGroups.NEAREST)
      end
      folded[key] = g
      info.groups[#info.groups + 1] = g
      info.n = info.n - g.n + 1
    end
  end
  if not next(folded) then return rows, info end
  local out, placed = {}, {}
  for _, r in ipairs(rows) do
    local c = groupable(r) and HubGroups.classify(r.id, env) or nil
    local g = c and folded[c.key] or nil
    if not g then
      out[#out + 1] = r
    elseif not placed[g.key] then
      placed[g.key] = true
      out[#out + 1] = g.head
      if g.style == "books" then
        if not g.open then
          if #g.books > 0 then
            out[#out + 1] = captionOf(list, g, 1, HubGroups.NEAREST_WORDS)
            for i = 1, math.min(HubGroups.NEAREST, #g.books) do
              g.books[i].nth = i
              out[#out + 1] = g.books[i]
            end
          end
        else
          -- opened: every book left, nearest first, this continent before the other; then the milestones
          local mine = g.refCont
          local first, other = {}, {}
          for i, l in ipairs(g.books) do
            l.nth = i <= HubGroups.NEAREST and i or nil
            if l.dist ~= nil or (mine and l.cont == mine) then first[#first + 1] = l else other[#other + 1] = l end
          end
          local cn = continentName(mine)
          if #first > 0 then
            out[#out + 1] = captionOf(list, g, 1, (cn and format(HubGroups.CONT_WORDS, cn) or "Nearest first")
              .. " \194\183 " .. #first)
            for _, l in ipairs(first) do out[#out + 1] = l end
          end
          if #other > 0 then
            local oc = other[1].cont
            local on = continentName(oc)
            out[#out + 1] = captionOf(list, g, 2, (on and format(HubGroups.OTHER_WORDS, on) or "Elsewhere")
              .. " \194\183 " .. #other)
            for _, l in ipairs(other) do out[#out + 1] = l end
          end
          for _, l in ipairs(g.rest) do out[#out + 1] = l end
        end
      elseif g.open then
        out[#out + 1] = captionOf(list, g, 1, "")
        for _, l in ipairs(g.lines) do l.nth = nil out[#out + 1] = l end
      end
    end
  end
  return out, info
end

-- the asked items of a group line (the drawing adds "you have N" when the game answers a bag count)
function HubGroups.itemsOfLine(l)
  if not isTable(l) then return EMPTY end
  if l.items == nil then
    local q = questOf(l.quest, nil)
    l.items = q and itemsOf(q) or EMPTY
  end
  return l.items
end

-- (review M1, M2, M3; 2026-12-15) ONE source for what the shelf folded: the shelf's data publishes, for the zone it
-- shows, the groups its "You can take" list holds (MIN or more rows, the same rule as fold and count), and the map's
-- marks read it (markOf). A zone the shelf has not shown, a group the player opened, a group the take list does not
-- fold: nothing is said, the giver's quests stay listed one by one.
--   HubGroups.publish(zone, rows, env)   the take list's rows of that zone (HubShelfData, every model of the zone)
--   HubGroups.shown(zone) -> { [key] = { key, title, n (the shelf's rows in it), ids = { [id] = true } } } | nil
--   HubGroups.gen() -> number            goes up when what is published or opened changes (the map's marks follow)
local published, pubSig, generation = {}, {}, 0
function HubGroups.gen() return generation end
function HubGroups.publish(zone, rows, env)
  if type(zone) ~= "string" then return end
  rows = isTable(rows) and rows or EMPTY
  local by, order = groupsOf(rows, env)
  local out, parts = {}, {}
  for _, key in ipairs(order) do
    local g = by[key]
    if #g.rows >= HubGroups.MIN then
      local ids = {}
      for _, r in ipairs(g.rows) do ids[r.id] = true end
      out[key] = { key = key, title = g.c.title, n = #g.rows, ids = ids }
      parts[#parts + 1] = key .. "=" .. #g.rows
    end
  end
  local sig = table.concat(parts, ",")
  if pubSig[zone] ~= sig then generation = generation + 1 end
  published[zone], pubSig[zone] = out, sig
end
function HubGroups.shown(zone) return published[zone] end
local baseSetOpen = HubGroups.setOpen
function HubGroups.setOpen(list, key, on)
  local changed = baseSetOpen(list, key, on)
  if changed then generation = generation + 1 end
  return changed
end
local baseReset = HubGroups.reset
function HubGroups.reset() baseReset() published, pubSig, generation = {}, {}, generation + 1 end

-- a giver mark's quests (ids) on the zone shown: the group the shelf folded holding the most of them, not opened by the
-- player -> { key, title, n = the shelf's rows in the group (its head's number), mine = how many are this giver's,
-- ids = { [id] = true } (this giver's in it) } | nil
function HubGroups.markOf(ids, env, zone)
  if not isTable(ids) or #ids == 0 then return nil end
  local pub = zone and published[zone] or nil
  if not pub then return nil end
  local best = nil
  for key, g in pairs(pub) do
    if not HubGroups.isOpen("take", key) then
      local mine, set = 0, {}
      for _, id in ipairs(ids) do if g.ids[id] then mine = mine + 1 set[id] = true end end
      if mine > 0 and (not best or mine > best.mine or (mine == best.mine and key < best.key)) then
        best = { key = key, title = g.title, n = g.n, mine = mine, ids = set }
      end
    end
  end
  return best
end

return HubGroups
