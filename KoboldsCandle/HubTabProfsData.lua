-- Kobold's Candle: the Professions tab of the shelf under the map, design A (a row of the twelve profession icons,
-- pick one): its LOGIC. The twelve and their order, the number over each, which one is open first, the picked
-- profession's lists and their words and tones. No game call, no frame; HubTabProfs.lua draws it. The note is
-- notes/hub-tab-profs.md. NOT SEEN IN GAME.
--
-- The owner, 2026-12-14: the Professions tab "is useful but I think it needs more clarity to be actually useful to
-- players"; "Professions could show all the profession icons with a number above it allowing you to click one";
-- "Deff don't add too much that would make it a hassle to use".
--
-- What is read: the zone job's profession lines (HubZoneJob.lua, job.profs: a trainer, a recipe sold, a recipe that
-- drops, a herb or ore node) and, for what those lines lack, the same tables the profession pages read:
--   a trainer's rank title ("Artisan Alchemist")    WikiProfData.npc(id).title
--   a trainer's place on the shown map              the Quests part's npc record, WikiProfData.pointsOn
--   a recipe's price and its icon                   the Items part's item(id).buy / .icon
--   who sells or drops a recipe, the drop's chance  the zone job's own item row (job.all, by the recipe's item id)
--   a node's places and what it gives (its icon)    WikiProfData.nodePoints; the Compendium part's node(object).items
-- Nothing is written on the job or on its rows: every row shown is a table of this file. HubZoneJob.apply is not
-- called (it walks every line); its rule is D.rank and D.needTone here, asked for the rows on screen only.
--
--   D.twelve() -> { { id, name, short, gather, node, icon = "skill:<id>", group } }   the prototype's order: the six
--       crafts, the three gathering professions, the three secondary ones (WikiProfData.PROFS regrouped as WikiProf's
--       landing page groups them)
--   D.open(zone) -> g | nil, why          the zone's group (its job started or found: HubZoneJob.start); why: "none"
--       (no zone, no map), "hidden" (WikiData.hidden: not known to be in Forever)
--   D.open(zone, true) -> g | nil         the same with the job only if the zone job keeps one (HubZoneJob.peek)
--   D.peek(zone) -> g | nil               the group if this file already holds it; starts nothing
--   D.work(g) -> more, what               ONE slice: a step of the job (unless someone else stepped it since the last
--       call), else the count worked out whole once (below), else D.SLICE.detail rows of the open profession filled;
--       g.most = the most rows one detail slice touched, g.slices = how many, g.whole = the rows the count read
--   D.busy(g) -> bool                     work is left (for the open profession)
--   D.count(g) -> n | nil                 the number on the tab's label: the twelve numbers added; nil while the job
--       runs; the first ask once it is done groups the job's lines and looks up their item rows, each once, and takes
--       the world drops out (D.worldDrop, the Items tab's rule): g.world of them, said "N world-drop recipes not listed"
--   D.pick(id | nil) / D.picked()         the player's own pick (kept in this file's locals for the session, over zone
--       changes: "Nothing for Alchemy in Undercity." is said in one line when it has nothing there); D.reset()
--   D.SIZE, D.columns(w, leftHas, rightHas) -> lw, rw, D.rowsFit(h) -> rows, D.scrollTo(top, n, fit, delta) -> top
--       the geometry the drawing file places by (two columns share the width; an empty one gives its width away)
--   D.rank(env, profId) -> rank | nil, told      env.skill[profession]; 0 when the game listed the skills and this one
--       is not among them; nil when it has not told them (told = false) or env.skillAll == false and it is not listed
--   D.first(g, env) -> profId, why        which is open with no click: "mine" | "first" | "none"
--   D.model(g, env [, opts]) -> m         what the tab shows now (below); opts.known(spell) -> true | nil
--   D.need(row, rank, known) -> text, tone      a recipe's or node's "needs 35" / "you know it"
--   D.teaches(row, rank) -> text, tone          a trainer's "teaches to 200"
--   D.tip(row [, rank]) -> lines                a row's tooltip (every seller and dropper of a recipe)
--   D.countWords(cell) -> "Alchemy: 3 trainers, 3 recipes sold here"
-- Tones: "ok" (green: you can use it now), "no" (red: your skill is too low), "dim" (not one of your professions),
-- "faint" (said quietly: you know it; below you), "plain" (the game has not told the skills: nothing is coloured).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local D = NS.HubTabProfsData or {}
NS.HubTabProfsData = D

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min, format, concat = math.floor, math.max, math.min, string.format, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

D.SLICE = { lines = 150, index = 400, detail = 30 }   -- lines and index: the pieces of the count's one whole read
D.KEEP = 2                                   -- groups kept: as many zones as the zone job keeps
D.SHORT = { [164] = "Smithing", [165] = "Leather" }      -- the prototype's short names (a narrow cell)
D.SOLD = "Recipe sold"                        -- the job's word for a line a vendor sells (HubZoneJob.lua)
D.NODE_TYPE = { herb = "Herb", ore = "Ore" }  -- the words HubPicks colours a node's dots by
D.WORDS = {
  none = "No zone is shown.",
  hidden = "Not known to be in WoW Forever.",
  reading = "Working out this zone's professions...",
  failed = "Professions here: no data yet.",
  trainers = "TRAINERS HERE", recipes = "RECIPES SOLD OR DROPPED HERE", recipesShort = "RECIPES HERE",
  nodes = "TO GATHER HERE", both = "TO GATHER AND RECIPES HERE",
  know = "you know it", map = "on map",
}

local function PDx() local p = NS.WikiProfData return isTable(p) and p or nil end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function plural(n, one, many) return tostring(n) .. " " .. (n == 1 and one or many) end

---------------------------------------------------------------------------------------------------------------
-- The twelve
---------------------------------------------------------------------------------------------------------------

local twelve, twelveBy = nil, {}
function D.twelve()
  if twelve then return twelve end
  local PD = PDx()
  local out = {}
  if PD and isTable(PD.PROFS) then
    local G = { {}, {}, {} }
    for _, p in ipairs(PD.PROFS) do
      local g = p.kind ~= "primary" and 3 or (p.src ~= nil and 2 or 1)
      G[g][#G[g] + 1] = p
    end
    for gi = 1, 3 do
      for _, p in ipairs(G[gi]) do
        local name = isFn(PD.name) and PD.name(p.id) or nil
        if type(name) ~= "string" or name == "" then name = "Profession " .. tostring(p.id) end
        out[#out + 1] = { id = p.id, name = name, short = D.SHORT[p.id] or name, gather = p.src ~= nil, node = p.node,
          icon = "skill:" .. tostring(p.id), group = gi }
      end
    end
  end
  if #out > 0 then
    twelve, twelveBy = out, {}
    for _, p in ipairs(out) do twelveBy[p.id] = p end
  end
  return out
end
function D.prof(id) D.twelve() return twelveBy[tonumber(id) or -1] end

---------------------------------------------------------------------------------------------------------------
-- The player: the pick, the skill
---------------------------------------------------------------------------------------------------------------

local picked = nil
function D.pick(id)
  id = tonumber(id)
  picked = (id and D.prof(id)) and id or nil
  return picked
end
function D.picked() return picked end

function D.rank(env, profId)
  local skill = isTable(env) and isTable(env.skill) and env.skill or nil
  if not skill then return nil, false end
  local r = tonumber(skill[profId])
  if r == nil and env.skillAll ~= false then r = 0 end
  return r, true
end

---------------------------------------------------------------------------------------------------------------
-- The zone's group: the job's lines by profession, in slices
---------------------------------------------------------------------------------------------------------------

local kept, order = {}, {}

local function zoneMap(zone)
  if type(zone) ~= "string" or zone == "" then return nil end
  local Db = NS.DB
  if isTable(Db) and isFn(Db.zone) then
    local ok, z = pcall(Db.zone, zone)
    if ok and isTable(z) and type(z.map) == "number" then return z.map end
  end
  return tonumber(zone:match("^m(%d+)$"))
end
D.zoneMap = zoneMap

local function zoneHidden(zone)
  local P = NS.WikiPlaceData
  if isTable(P) and isFn(P.hidden) then
    local ok, h = pcall(P.hidden, zone)
    if ok and h then return true end
  end
  local W = NS.Wiki
  if isTable(W) and isFn(W.hidden) then
    local ok, h = pcall(W.hidden, "place", zone)
    if ok and h == true then return true end
  end
  return false
end

local function forget(zone)
  kept[zone] = nil
  for i = #order, 1, -1 do if order[i] == zone then table.remove(order, i) end end
end

local function newGroup(zone, map, job)
  return { zone = zone, map = map, job = job, pos = 0, ipos = 0, by = {}, want = {}, wantN = 0, found = 0,
    ready = false, grouped = false, indexed = false, world = 0, whole = 0, slices = 0, most = 0, total = nil, seen = nil, open = nil, cells = nil }
end

-- noStart: the job only if the zone job already keeps one (HubZoneJob.peek: the tab's label, asked shown or not)
function D.open(zone, noStart)
  local map = zoneMap(zone)
  if not map then return nil, "none" end
  if zoneHidden(zone) then return nil, "hidden" end
  local HZ = NS.HubZoneJob
  local fn = isTable(HZ) and (noStart and HZ.peek or HZ.start) or nil
  if not isFn(fn) then return nil, "none" end
  local job = fn(map)
  if not isTable(job) then return nil, "none" end
  local g = kept[zone]
  if g and g.job ~= job then forget(zone) g = nil end
  if not g then
    g = newGroup(zone, map, job)
    kept[zone] = g
    order[#order + 1] = zone
    while #order > D.KEEP do kept[table.remove(order, 1)] = nil end
  end
  return g
end
function D.peek(zone)
  local g = zone ~= nil and kept[zone] or nil
  if g and isTable(g.job) and g.job.cancelled then return nil end
  return g
end
function D.reset()
  kept, order, picked, twelve, twelveBy = {}, {}, nil, nil, {}
end
function D.keptN() return #order end

local function bucket(g, id)
  local b = g.by[id]
  if not b then
    b = { id = id, lines = { trainers = {}, nodes = {} }, nodeAt = {}, recipes = {}, at = {}, trainersN = 0, soldN = 0, dropN = 0,
      nodesN = 0, n = 0, detail = nil }
    g.by[id] = b
  end
  return b
end

-- one slice of the grouping: the job's lines by profession; a recipe that is sold AND drops here is one row
local function groupStep(g)
  local lines = isTable(g.job.profs) and g.job.profs or {}
  local n, stop = 0, min(#lines, g.pos + D.SLICE.lines)
  for i = g.pos + 1, stop do
    local r = lines[i]
    n = n + 1
    if isTable(r) and r.profId ~= nil then
      local b = bucket(g, r.profId)
      if r.kind == "creature" then
        b.lines.trainers[#b.lines.trainers + 1] = r
      elseif r.kind == "node" then
        -- one row a herb or ore by its NAME: the data has several objects of one name in a zone (The Barrens: two
        -- Peacebloom objects, 73 and 26 places); the row adds their places and keeps the lowest skill
        local key = tostring(r.name or r.id)
        local e = b.nodeAt[key]
        if not e then
          e = { r = r, ids = {}, count = 0, level = nil }
          b.nodeAt[key] = e
          b.lines.nodes[#b.lines.nodes + 1] = e
        end
        e.ids[#e.ids + 1] = r.id
        e.count = e.count + (tonumber(r.count) or 0)
        local lv = tonumber(r.level)
        if lv and (e.level == nil or lv < e.level) then e.level, e.r = lv, r end
      elseif r.kind == "recipe" and r.id ~= nil then
        local e = b.at[r.id]
        if not e then
          e = { id = r.id, kind = "recipe", profId = r.profId, name = r.name, quality = r.quality, level = r.level,
            levelText = r.levelText, spell = r.spell, link = r.link or { kind = "item", id = r.id } }
          b.at[r.id] = e
          b.recipes[#b.recipes + 1] = e
          if g.want[r.id] == nil then g.want[r.id] = e g.wantN = g.wantN + 1 end
        end
        if r.what == D.SOLD then e.sold = r else e.dropped = r end
      end
    end
  end
  g.pos = stop
  if g.pos >= #lines then
    g.grouped = true
    if g.wantN == 0 then g.indexed = true end
  end
  return n
end

-- A world drop is not "here" (the Items tab's rule, HubTabItemsData.outOf: the job's item row says world, a creature
-- here drops it and no vendor here sells it): never listed, never counted, said in one line ("3 world-drop recipes
-- not listed"). A recipe whose item row was not found stays listed.
function D.worldDrop(e)
  local it = isTable(e) and e.item or nil
  if not (isTable(it) and it.world) then return false end
  return (tonumber(it.droppers) or 0) > 0 and (tonumber(it.sellers) or 0) == 0
end

-- one slice of the index: the job's own item row of each recipe (who sells it, who drops it, the chance)
local function indexStep(g)
  local all = isTable(g.job.all) and g.job.all or {}
  local n, stop = 0, min(#all, g.ipos + D.SLICE.index)
  for i = g.ipos + 1, stop do
    local r = all[i]
    n = n + 1
    local e = isTable(r) and g.want[r.id] or nil
    if e and e.item == nil then
      e.item = r
      g.found = g.found + 1
    end
  end
  g.ipos = stop
  if g.ipos >= #all or g.found >= g.wantN then g.indexed = true end
  return n
end

-- the numbers: world drops taken out, each profession's rows counted
local function finish(g)
  local total, world = 0, 0
  for _, b in pairs(g.by) do
    local keep = {}
    b.world = 0
    for _, e in ipairs(b.recipes) do
      if D.worldDrop(e) then b.world = b.world + 1 else keep[#keep + 1] = e end
    end
    b.recipes = keep
    b.trainersN, b.nodesN, b.soldN, b.dropN = #b.lines.trainers, #b.lines.nodes, 0, 0
    for _, e in ipairs(b.recipes) do
      if e.sold then b.soldN = b.soldN + 1 else b.dropN = b.dropN + 1 end
    end
    b.n = b.trainersN + b.soldN + b.dropN + b.nodesN
    total = total + b.n
    world = world + b.world
  end
  g.total, g.world, g.ready = total, world, true
end

-- The count, worked out WHOLE the first time it is asked once the job is done (the job's lines grouped, its item
-- rows looked up, the world drops taken out): ONE number from the first moment the tab's label shows one, shown or
-- not (the shelf's own count, the job's line count, would otherwise show until this tab was opened: review 2026-12-14,
-- 133 against 132). It reads each job line and each item row at most once (g.whole: how many), the way the job's own
-- cut reads every item row in its last step. -> rows read
local function complete(g)
  if g.ready or g.failed or not (isTable(g.job) and g.job.ready) or g.job.cancelled then return 0 end
  local n = 0
  while not g.grouped do n = n + groupStep(g) end
  while not g.indexed do n = n + indexStep(g) end
  finish(g)
  g.whole = n
  return n
end

local function pctOf(v)
  local HZ = NS.HubZoneJob
  if isTable(HZ) and isFn(HZ.pct) then
    local ok, t = pcall(HZ.pct, v)
    if ok and type(t) == "string" then return t end
  end
  return format("%.1f", v) .. "%"
end
local function moneyOf(c)
  c = tonumber(c)
  if not c or c <= 0 then return nil end
  c = floor(c)
  if NS.Skin and NS.Skin.coins then return NS.Skin.coins(c) end
  local gold, silver, copper = floor(c / 10000), floor(c / 100) % 100, c % 100
  local out = {}
  if gold > 0 then out[#out + 1] = gold .. "g" end
  if silver > 0 then out[#out + 1] = silver .. "s" end
  if copper > 0 then out[#out + 1] = copper .. "c" end
  return concat(out, " ")
end
D.money = moneyOf

local function itemFacts(id)
  local I = part("Items")
  if not (I and isFn(I.item)) then return nil end
  local ok, it = pcall(I.item, id)
  return (ok and isTable(it)) and it or nil
end

-- a recipe's row filled: its icon and price, who sells it, who drops it
local function fillRecipe(e)
  local it = itemFacts(e.id)
  if it then
    e.icon = it.icon
    local buy, per = tonumber(it.buy), tonumber(it.buy_count)
    if buy and buy > 0 then e.buy = (per and per > 1) and floor(buy / per + 0.5) or buy end
  end
  local sellers, droppers = {}, {}
  for _, f in ipairs(isTable(e.item) and isTable(e.item.from) and e.item.from or {}) do
    if isTable(f) and type(f.name) == "string" then
      if f.how == "sell" then sellers[#sellers + 1] = f
      else droppers[#droppers + 1] = f end
    end
  end
  table.sort(droppers, function(a, b)
    local x, y = tonumber(a.chance) or -1, tonumber(b.chance) or -1
    if x ~= y then return x > y end
    return tostring(a.name) < tostring(b.name)
  end)
  e.sellers, e.droppers = sellers, droppers
  local first = sellers[1] or droppers[1]
  local others = (#sellers > 0 and #sellers or #droppers) - 1
  if first then
    e.who = first.name .. (others > 0 and (" +" .. others) or "")
  else
    -- the job's item row was not found: the line's own words ("Algernon", "3 vendors here")
    local l = e.sold or e.dropped
    e.who = isTable(l) and type(l.from) == "string" and l.from or ""
  end
  e.drop = #sellers == 0
  if #sellers > 0 then
    e.price = moneyOf(e.buy) or ""
  else
    local best = droppers[1]
    local ch = best and tonumber(best.chance) or nil
    e.price = ch and pctOf(ch) or "drops"
  end
  e.filled = true
end

local function npcPoints(id, map)
  local PD, k = PDx(), KDB()
  local q = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests or nil
  if not (PD and isFn(PD.pointsOn) and q) then return nil end
  local s = (isTable(q.npcs) and q.npcs[id]) or (isTable(q.npcsH) and q.npcsH[id]) or nil
  if type(s) ~= "string" then return nil end
  local ok, pts = pcall(PD.pointsOn, s, map)
  return (ok and isTable(pts) and #pts > 0) and pts or nil
end

local function fillTrainer(g, r)
  local PD = PDx()
  local t = { id = r.id, kind = "creature", profId = r.profId, name = r.name, upTo = tonumber(r.upTo),
    recipes = tonumber(r.recipes), where = type(r.from) == "string" and r.from or nil,
    link = r.link or { kind = "creature", id = r.id }, title = type(r.title) == "string" and r.title or nil }
  if not t.title and PD and isFn(PD.npc) then
    local ok, n = pcall(PD.npc, r.id)
    if ok and isTable(n) and type(n.title) == "string" and n.title ~= "" then t.title = n.title end
  end
  if isTable(r.at) and isTable(r.at.points) then
    t.at = r.at
  else
    local pts = npcPoints(r.id, g.map)
    if pts then t.at = { zone = g.zone, points = pts } end
  end
  return t
end

local function nodeIcon(object)
  local C = part("Compendium")
  if not (C and isFn(C.node)) then return nil end
  local ok, n = pcall(C.node, object)
  local first = ok and isTable(n) and isTable(n.items) and n.items[1] or nil
  local it = first and itemFacts(first) or nil
  return it and it.icon or nil
end

local function nodePoints(profId, map)
  local PD = PDx()
  if not (PD and isFn(PD.nodePoints)) then return end
  local ok, nodes = pcall(PD.nodePoints, profId, map)
  if not (ok and isTable(nodes)) then return end
  local byObject = {}
  for _, x in ipairs(nodes) do if isTable(x) and x.object ~= nil then byObject[x.object] = x end end
  return byObject
end

local function groupedPoints(zone, ids, points)
  local pts = {}
  for _, id in ipairs(ids) do
    local hit = points and points[id] or nil
    for _, q in ipairs(hit and isTable(hit.points) and hit.points or {}) do pts[#pts + 1] = q end
  end
  if #pts > 0 then return { zone = zone, points = pts } end
end

-- Restore one picked group from the profession slice for the bookmarked zone.
function D.nodeAt(profId, zone, ids)
  local map = zoneMap(zone)
  if profId and map and ids then return groupedPoints(zone, ids, nodePoints(profId, map)) end
end

-- e: one herb or ore by name (groupStep): its first line r, the objects ids, the places added
local function fillNode(g, e, points, p)
  local r = e.r
  local n = { id = r.id, kind = "node", profId = r.profId, name = r.name, level = tonumber(r.level),
    levelText = r.levelText, count = e.count > 0 and e.count or tonumber(r.count), type = p and D.NODE_TYPE[p.node] or nil,
    link = r.link, objects = e.ids, icon = nodeIcon(r.id) }
  n.spots = n.count and plural(n.count, "spot", "spots") or ""
  n.at = groupedPoints(g.zone, e.ids, points)
  return n
end

-- one slice of the open profession's lists: D.SLICE.detail rows (trainers, then recipes, then nodes; the nodes'
-- places are one read of their own slice)
local function detailStep(g, b)
  local d = b.detail
  if not d then
    d = { trainers = {}, right = {}, t = 0, r = 0, nd = 0, done = false, points = nil, pointsRead = false }
    b.detail = d
    -- the order shown: by the skill each needs, then by name (one sort of this profession's rows, its first slice)
    local function byNeed(x, y)
      local a, c = tonumber(x.level) or 0, tonumber(y.level) or 0
      if a ~= c then return a < c end
      return tostring(x.name) < tostring(y.name)
    end
    table.sort(b.recipes, byNeed)
    table.sort(b.lines.nodes, function(x, y) return byNeed(x.r, y.r) end)
    table.sort(b.lines.trainers, function(x, y)
      local a, c = tonumber(x.upTo) or 0, tonumber(y.upTo) or 0
      if a ~= c then return a > c end
      return tostring(x.name) < tostring(y.name)
    end)
  end
  local n, room = 0, D.SLICE.detail
  local tl, nl = b.lines.trainers, b.lines.nodes
  while d.t < #tl and n < room do
    d.t = d.t + 1
    d.trainers[d.t] = fillTrainer(g, tl[d.t])
    n = n + 1
  end
  if n < room and d.t >= #tl and #nl > 0 and not d.pointsRead then
    if n > 0 then return n end                 -- the read is a slice of its own
    d.pointsRead = true
    d.points = nodePoints(b.id, g.map)
    return max(1, #nl)
  end
  local p = D.prof(b.id)
  while d.t >= #tl and d.nd < #nl and n < room do
    d.nd = d.nd + 1
    d.right[#d.right + 1] = fillNode(g, nl[d.nd], d.points, p)
    n = n + 1
  end
  while d.t >= #tl and d.nd >= #nl and d.r < #b.recipes and n < room do
    d.r = d.r + 1
    local e = b.recipes[d.r]
    if not e.filled then fillRecipe(e) end
    d.right[#d.right + 1] = e
    n = n + 1
  end
  if d.t >= #tl and d.nd >= #nl and d.r >= #b.recipes then d.done = true end
  return n
end

local function count(g, n, what)
  g.slices = g.slices + 1
  if n > g.most then g.most = n end
  g.last = what
end

local function detailLeft(g)
  local b = g.open and g.by[g.open] or nil
  if not b or b.n == 0 then return nil end
  if b.detail and b.detail.done then return nil end
  return b
end

function D.work(g)
  if not isTable(g) or g.failed then return false end
  g.works = (g.works or 0) + 1                 -- every call (tests: one a paint)
  local job = g.job
  if job.cancelled then return false end
  if not job.ready then
    -- stepped by its other reader (the shelf's own pump) since this file last looked: not stepped twice a frame
    if g.seen == nil or g.seen == job.steps then
      local ok, err = pcall(job.step)
      if not ok then
        g.failed = true
        if isFn(NS.caught) then pcall(NS.caught, "the Professions tab (the zone's job)", err) end
        return false
      end
    end
    g.seen = job.steps
    g.last = "job"
    return true, "job"
  end
  if not g.ready then
    complete(g)
    g.last = "whole"
    return true, "whole"
  end
  local b = detailLeft(g)
  if not b then return false end
  count(g, detailStep(g, b), "detail")
  return detailLeft(g) ~= nil, "detail"
end

function D.busy(g)
  if not isTable(g) or g.failed then return false end
  if g.job.cancelled then return false end
  if not g.job.ready or not g.ready then return true end
  return detailLeft(g) ~= nil
end

function D.count(g)
  if not isTable(g) then return nil end
  if not g.ready then complete(g) end
  if not g.ready then return nil end
  return g.total
end

---------------------------------------------------------------------------------------------------------------
-- Which is open first; the words; the tones
---------------------------------------------------------------------------------------------------------------

-- With no click: one of the player's professions that has something here, the one gathered with here first (a herb
-- or an ore of it grows in this zone; a city has none, so there it is the one with the most here), then the one
-- with the most here. A player with no profession (or whose skills the game has not told): the first profession, in
-- the row's order, with something here.
function D.first(g, env)
  local list = D.twelve()
  local best, bestKey
  for _, p in ipairs(list) do
    local b = g.by[p.id]
    local rank = D.rank(env, p.id)
    if b and b.n > 0 and rank and rank > 0 then
      local key = (b.nodesN > 0 and 100000 or 0) + b.n
      if not best or key > bestKey then best, bestKey = p.id, key end
    end
  end
  if best then return best, "mine" end
  for _, p in ipairs(list) do
    local b = g.by[p.id]
    if b and b.n > 0 then return p.id, "first" end
  end
  return list[1] and list[1].id or nil, "none"
end

function D.needTone(rank, level)
  if rank == nil then return "plain" end
  if rank <= 0 then return "dim" end
  if not level then return "plain" end
  return rank >= level and "ok" or "no"
end

-- a recipe's or node's need: "you know it" only when an answer says so (the job's own `owned`, else known(spell))
function D.need(row, rank, known)
  if not isTable(row) then return "", "plain" end
  if row.kind == "recipe" then
    local own = nil
    local l = row.sold or row.dropped
    if isTable(l) and l.owned ~= nil then own = l.owned end
    if own == nil and isFn(known) and row.spell ~= nil then
      local ok, v = pcall(known, row.spell)
      if ok and v == true then own = true end
    end
    if own == true then return D.WORDS.know, "faint" end
  end
  local level = tonumber(row.level)
  if not level then return "", "plain" end
  return "needs " .. tostring(row.levelText or level), D.needTone(rank, level)
end

function D.teaches(row, rank)
  local up = isTable(row) and tonumber(row.upTo) or nil
  if not up then return "trainer", "dim" end
  if rank and rank > 0 then
    if up <= rank then return "to " .. up .. ", below you", "faint" end
    return "teaches to " .. up, "ok"
  end
  return "teaches to " .. up, rank == nil and "plain" or "dim"
end

-- "3 world-drop recipes not listed" | nil (none)
function D.worldWords(n)
  n = tonumber(n) or 0
  if n <= 0 then return nil end
  return plural(n, "world-drop recipe", "world-drop recipes") .. " not listed"
end

function D.countWords(c)
  if not isTable(c) then return "" end
  local parts = {}
  if (c.trainersN or 0) > 0 then parts[#parts + 1] = plural(c.trainersN, "trainer", "trainers") end
  if (c.soldN or 0) > 0 then parts[#parts + 1] = plural(c.soldN, "recipe sold", "recipes sold") end
  if (c.dropN or 0) > 0 then
    parts[#parts + 1] = (c.soldN or 0) > 0 and (c.dropN .. " more that " .. (c.dropN == 1 and "drops" or "drop"))
      or plural(c.dropN, "recipe that drops", "recipes that drop")
  end
  if (c.nodesN or 0) > 0 then
    if c.node == "ore" then parts[#parts + 1] = plural(c.nodesN, "kind of ore", "kinds of ore")
    else parts[#parts + 1] = plural(c.nodesN, "herb to gather", "herbs to gather") end
  end
  local world = D.worldWords(c.worldN)
  world = world and ("; " .. world) or ""
  if #parts == 0 then return tostring(c.name) .. ": nothing here" .. world end
  return tostring(c.name) .. ": " .. concat(parts, ", ") .. " here" .. world
end

local GREY, WHITE, GOLD = { 0.72, 0.72, 0.72 }, { 1, 1, 1 }, { 1, 0.82, 0 }

-- A row's tooltip. Line 1 is the name as plain text (the game's own item tooltip already says it: QuestSheet.itemTip
-- leaves line 1 out); every seller and dropper of a recipe is named, never "+2" alone.
function D.tip(row, rank)
  if not isTable(row) then return {} end
  local out = { tostring(row.name or "") }
  local p = D.prof(row.profId)
  local pname = p and p.name or "this profession"
  local function line(t, c) out[#out + 1] = { text = t, colour = c or WHITE } end
  if row.kind == "creature" then
    if row.title then line(row.title, GREY) end
    if row.upTo then line(pname .. " trainer: teaches up to skill " .. row.upTo)
    else line(pname .. " trainer") end
    if rank and rank > 0 then line("Your " .. pname .. ": " .. rank, GREY) end
    if row.where then line(row.where, GREY) end
    line(row.at and "Click: his place on the map, his page at the side." or "Click: his page at the side. No place known here.", GOLD)
  elseif row.kind == "node" then
    if row.level then line(pname .. " " .. tostring(row.levelText or row.level) .. " to gather it") end
    if rank and rank > 0 then line("Your " .. pname .. ": " .. rank, GREY) end
    if row.count then line(plural(row.count, "place", "places") .. " in this zone", GREY) end
    line(row.at and "Click: its places on the map." or "Its places here are not known.", row.at and GOLD or GREY)
  elseif row.kind == "recipe" then
    if row.level then line(pname .. " " .. tostring(row.levelText or row.level) .. " to learn it") end
    if rank and rank > 0 then line("Your " .. pname .. ": " .. rank, GREY) end
    local sellers, droppers = row.sellers or {}, row.droppers or {}
    if #sellers > 0 then
      line("Sold here by" .. (row.buy and (" (" .. (moneyOf(row.buy) or "") .. ")") or "") .. ":")
      for i = 1, min(#sellers, 8) do line("  " .. sellers[i].name, GREY) end
      if #sellers > 8 then line("  and " .. (#sellers - 8) .. " more", GREY) end
    end
    if #droppers > 0 then
      line("Drops here from:")
      for i = 1, min(#droppers, 8) do
        local f = droppers[i]
        local ch = tonumber(f.chance)
        line("  " .. f.name .. (ch and (", " .. pctOf(ch)) or ""), GREY)
      end
      if #droppers > 8 then line("  and " .. (#droppers - 8) .. " more", GREY) end
    end
    line("Click: its page. Shift-click with the chat box open: its link.", GOLD)
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The geometry (pure numbers; HubTabProfs.lua places by them). The body gets w x h, all of it:
--   the icon band (SIZE.band: the count, the icon, the name), then the two columns, each a head and whole rows.
---------------------------------------------------------------------------------------------------------------

D.SIZE = { band = 58, count = 12, icon = 26, label = 12, head = 18, titles = 17, row = 19, leftShare = 0.32, leftMin = 180,
  leftMax = 300, gap = 1, rowIcon = 16, wheel = 3 }

-- the two columns' widths: both with rows share (the left a third, 180 to 300); an empty one gives all its width
-- to the other; neither: 0, 0 (one calm line across the body)
function D.columns(w, leftHas, rightHas)
  w = max(0, floor(tonumber(w) or 0))
  local Z = D.SIZE
  if leftHas and rightHas then
    local lw = min(Z.leftMax, max(Z.leftMin, floor(w * Z.leftShare)))
    if lw > w - Z.leftMin then lw = floor(w / 2) end
    return lw, w - lw - Z.gap
  end
  if leftHas then return w, 0 end
  if rightHas then return 0, w end
  return 0, 0
end

-- whole rows under a column's head in a body h high
function D.rowsFit(h)
  local Z = D.SIZE
  return max(0, floor(((tonumber(h) or 0) - Z.band - 1 - Z.head - Z.titles) / Z.row))
end

-- a column's first row after a wheel turn: whole rows, never past the last full page
function D.scrollTo(top, n, fit, delta)
  local last = max(0, (tonumber(n) or 0) - max(1, tonumber(fit) or 1))
  local t = floor((tonumber(top) or 0) + (tonumber(delta) or 0))
  return max(0, min(last, t))
end

---------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------

local function zoneName(g)
  local PD = PDx()
  local n = g and PD and isFn(PD.zoneName) and PD.zoneName(g.map) or nil
  return type(n) == "string" and n or "this zone"
end

-- m = { state = "none" | "hidden" | "failed" | "reading" | "ready", line (the one line of the first four), told,
--       cells = { { id, name, short, icon, gather, node, n (nil: not counted yet), zero, mine, rank, on, trainersN,
--                   soldN, dropN, nodesN } } (the twelve, always),
--       open (the profession shown), auto (true: no pick of the player's), why, zoneName, rank (of the open one),
--       loading (the open profession's lists are still being filled),
--       trainers = rows, right = rows, rightKind = "recipes" | "nodes" | "both" | nil,
--       head = { left, leftN, right, rightShort, rightN }, legend = { rank } | nil (the open one is the player's),
--       world = "3 world-drop recipes not listed" | nil (the open profession's; the cells carry worldN),
--       empty = { left, right, all } (a sentence where a column has no row; all: neither has) }
function D.model(g, env, opts)
  opts = isTable(opts) and opts or {}
  env = isTable(env) and env or {}
  local list = D.twelve()
  local m = { cells = {}, state = "ready" }
  local _, told = D.rank(env, 0)
  m.told = told
  if not isTable(g) then
    m.state = opts.why == "hidden" and "hidden" or "none"
    m.line = D.WORDS[m.state]
  elseif g.failed then
    m.state, m.line = "failed", D.WORDS.failed
  elseif not g.ready then
    m.state, m.line = "reading", D.WORDS.reading
  end
  local counted = m.state == "ready"
  local open, why = nil, nil
  if counted then
    if picked and D.prof(picked) then open, why = picked, "picked"
    else open, why = D.first(g, env) end
    g.open = open
  elseif isTable(g) then
    g.open = nil
  end
  m.open, m.why, m.auto = open, why, why ~= "picked"
  for i, p in ipairs(list) do
    local b = counted and g.by[p.id] or nil
    local rank = D.rank(env, p.id)
    local c = { id = p.id, name = p.name, short = p.short, icon = p.icon, gather = p.gather, node = p.node,
      rank = rank, mine = rank ~= nil and rank > 0, on = open == p.id }
    if counted then
      c.n = b and b.n or 0
      c.trainersN, c.soldN, c.dropN, c.nodesN = b and b.trainersN or 0, b and b.soldN or 0, b and b.dropN or 0, b and b.nodesN or 0
      c.worldN = b and b.world or 0
      c.zero = c.n == 0
    end
    m.cells[i] = c
    if c.on then m.cell = c end
  end
  if not (counted and open) then return m end
  m.zoneName = zoneName(g)
  local c = m.cell or { name = "this profession", n = 0 }
  m.rank = c.rank
  if g.job.missing then m.note = "Recipes: no data yet" end
  local b = g.by[open]
  local W = D.WORDS
  m.head = { left = W.trainers, leftN = b and b.trainersN or 0, right = W.recipes, rightShort = W.recipesShort, rightN = 0 }
  m.trainers, m.right = {}, {}
  local recipesN = b and (b.soldN + b.dropN) or 0
  local nodesN = b and b.nodesN or 0
  m.head.rightN = recipesN + nodesN
  if nodesN > 0 then
    m.rightKind = recipesN > 0 and "both" or "nodes"
    m.head.right = recipesN > 0 and W.both or W.nodes
    m.head.rightShort = m.head.right
  elseif recipesN > 0 or not c.gather then
    m.rightKind = "recipes"
  else
    m.rightKind = "nodes"
    m.head.right, m.head.rightShort = W.nodes, W.nodes
  end
  if c.mine then m.legend = { rank = c.rank } end
  m.world = D.worldWords(b and b.world)
  local place = m.zoneName
  if not b or b.n == 0 then
    m.empty = { all = "Nothing for " .. c.name .. " in " .. place .. "." .. (m.world and (" (" .. m.world .. ")") or "") }
    return m
  end
  m.empty = {}
  if b.trainersN == 0 then m.empty.left = "No " .. c.name .. " trainer in " .. place .. "." end
  if recipesN + nodesN == 0 then
    m.empty.right = (m.rightKind == "nodes") and ("Nothing to gather for " .. c.name .. " is known in " .. place .. ".")
      or ("No " .. c.name .. " recipe is sold or dropped in " .. place .. ".")
  end
  local d = b.detail
  if d and d.done then
    m.trainers, m.right = d.trainers, d.right
  else
    m.loading = true
  end
  return m
end
