-- Kobold's Candle: what Candle draws on a map, ONE model for every place that draws it (notes/worldmarks.md section
-- 9). Built 2026-11-19 (item MAPS of notes/own-window-plan.md 4.2), off-game tests only.
-- Logic only: no frame, no game call, nothing saved. The hosts are WorldMarks.lua (frames of ours on the game's map
-- canvas) and Window.lua (Candle's own map); a later minimap host reads the same model.
--
-- What is drawn:
--   givers   View.markers (quest givers, and the people the log's quests are handed to), each kept to the quests of the
--            layers switched on and to the tracked rule below; its mark and count then come from the quests kept
--   spots    where the held quests' objectives not finished yet are (Where.targets -> Where.spots -> Where.thin), at
--            most Marks.SPOTS an objective; each spot says what the player does there (kind) and carries its quest's
--            colour. Colours are handed out in the log's order to the quests that HAVE spots on the map shown (MARKS2):
--            quests on one map share a colour only past the palette's size; the quest open in Candle's box, shown
--            only because it is open, takes the colour after them (opening it moves no other quest's colour)
--   routes   the walk of the person an escort quest follows (ticket P2-032, notes/escort.md): for the held quests
--            that show by the tracked rule (not once ready to hand in) and for the quest open in Candle's box, in
--            the log or not. A dotted path in the quest's colour, and a "go" spot where the walk ends. Under the
--            "Where your quests' objectives are" layer. The walks are the ORIGINAL game's (DB.escortRoute): the hover
--            says so. Where the person is on the path is not drawn: an addon cannot read it
--   capped   givers first (a cut drops the least useful), then spots (the open quest's first, then the log's order),
--            Marks.CAP in all; a spot at the data's "place not known" (-1, -1), or anywhere off 0..100, is never kept
--
-- The tracked rule (owner, 2026-11-19, notes/own-window-plan.md decisions 4, 7, 8; contract env.tracked in 4.1):
--   a held quest's objective spots and its in-progress turn-in mark show only when env.tracked[id] is true;
--   its "?" once it is ready to hand in always shows; the quest open in Candle's quest box shows its places while it
--   is open; quests that can be taken are not touched by the rule. env.tracked == nil = not known: every held quest's
--   places show, as before the rule.
--
--   Marks.LAYERS                          { key, label, def, win } in menu order (win: the default on Candle's
--                                         own map when it differs from the game's map: def)
--   Marks.defaults(host)                  { [layer] = default } for "game" (the game's map) or "window"
--   Marks.layerOf(mark)                   the layer one quest's mark belongs to
--   Marks.tracking(env) -> { known, n, held, src }   how many held quests are tracked (src = env.trackSrc)
--   Marks.shows(id, env, open) -> bool    the tracked rule for a held quest's spots and in-progress turn-in
--   Marks.build(zone, env, opts) -> model
--     opts.merge   View.markers' merge distance, map units      opts.layers { [layer] = bool } (default: game's)
--     opts.map     the uiMapID the spots are for (default: the zone's own map)
--     opts.open    the quest open in Candle's quest box (nil: none)     opts.order  held quest ids in the log's order
--     opts.cap     frames in all (Marks.CAP)
--     model = { zone, map, givers = { g ... }, spots = { s ... }, cut, tracking }
--     g = { key, keys, x, y, name, givers, ids, count, mark, colour, need, rank, idx, hidden }
--         (idx: id -> the zone's row; hidden: quests of the people named that this mark does not show)
--     s = { x, y, name, target, quest, count, colour, objective, kind }                  (x, y: map units 0 to 100)
--       kind: "kill" | "loot" | "object" | "talk" | "go" (Marks.kindOf: what the player does at that place)
--     model.colours = { [quest id] = { r, g, b } }   the quests with spots on this map; model.kinds = { kind = n }
--     model.routes = { { quest, colour, segs = { { { x, y }, ... }, ... }, last = { x, y } | nil, points, total } }
--       segs: the walk's runs of points that lie on this map, in walking order (map units); last: where it ends,
--       when that is on this map (it is then also a spot: kind "go", route = true; recorded = true when the
--       path is a walk recorded in Forever and not the original game's, ticket P2-047)
--   Marks.lowCount(model [, job]) -> number of distinct low-level quests hidden on the map, including neighbours
--   Marks.routeOn(questId, mapID) -> { quest, segs, last, points, total } | nil   one quest's walk on one map
--   Marks.routeDots(route, cw, ch, gap [, out, max]) -> { { px, py }, ... }, cut   the dots of a route on a canvas
--                                         cw x ch, one every `gap` along the path (the hosts draw these)
--   Marks.colourOf(questId, env, zoneKey) -> { r, g, b } (also .r .g .b) | nil   the colour that quest's places are
--                                         drawn in on that zone's map (the last model built for the zone, or worked
--                                         out the same way); nil when it has none drawn there
--   Marks.kindOf(target, source [, text]) -> kind
--   Marks.giverTip(g, env [, hint]) / Marks.spotTip(s, env) -> rows { text, tone }
--     tone: nil (the first line), "dim", a quest colour key ("yellow" ...), or an { r, g, b } table
--   Marks.ink(rows, inkFn) -> rows { text, colour }      the host turns a tone into its colour

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Marks = type(NS.Marks) == "table" and NS.Marks or {}
NS.Marks = Marks

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

Marks.CAP = 300                  -- frames in all (givers first)
Marks.SPOTS = 25                 -- spots one objective keeps (Where.thin)
Marks.TIP_QUESTS = 12            -- quests a giver's tooltip lists before "+N more"
Marks.ROUTE_STEP = 7              -- pixels on screen from one dot of an escort's path to the next
Marks.ROUTE_DOT = 4              -- a dot's size on screen
Marks.ROUTE_DOTS = 600           -- dots one map draws in all
Marks.ROUTE_END = "The walk ends here"
-- eight distinct colours for the held quests' spots, handed out in the log's order to the quests with spots on the map
-- shown (Marks.colourOf)
Marks.SPOT_COLOURS = { { 0.95, 0.36, 0.22 }, { 0.30, 0.70, 1.00 }, { 0.42, 0.86, 0.30 }, { 0.72, 0.46, 1.00 },
  { 1.00, 0.46, 0.76 }, { 0.20, 0.86, 0.80 }, { 1.00, 0.72, 0.20 }, { 0.95, 0.95, 0.95 } }

-- The layers, in menu order. Candle's own map showed padlocks ("Not yet") before it had layers, so its default keeps
-- them (win); the game's map has them off. A layer the player switches is saved once and both maps follow it.
Marks.LAYERS = {
  { key = "take", label = "Quests you can take", def = true },
  { key = "log", label = "Turn-ins of your quests", def = true },
  { key = "spots", label = "Where your quests' objectives are", def = true },
  { key = "notyet", label = "Not yet (padlocks)", def = false, win = true },
  { key = "done", label = "Done", def = false },
  { key = "unsure", label = "Might be for you", def = false },
  { key = "low", label = "Low-level quests", def = false },
}
function Marks.defaults(host)
  local out = {}
  for _, l in ipairs(Marks.LAYERS) do
    if host == "window" and l.win ~= nil then out[l.key] = l.win else out[l.key] = l.def end
  end
  return out
end

-- which layer a quest's mark belongs to
function Marks.layerOf(m)
  if not isTable(m) then return "take" end
  if m.unsure == true then return "unsure" end
  if m.mark == "turnin" or m.mark == "progress" then return "log" end
  if m.mark == "lock" then return "notyet" end
  if m.mark == "done" or m.mark == "never" then return "done" end
  return "take"
end
local layerOf = Marks.layerOf

local function heldOf(env)
  return isTable(env) and isTable(env.log) and env.log or nil
end

-- How many held quests are tracked: { known = env.tracked ~= nil, n, held, src }
function Marks.tracking(env)
  local log = heldOf(env) or {}
  local held, n = 0, 0
  local tr = isTable(env) and env.tracked or nil
  for id in pairs(log) do
    if type(id) == "number" then
      held = held + 1
      if isTable(tr) and tr[id] == true then n = n + 1 end
    end
  end
  return { known = isTable(tr), n = n, held = held, src = isTable(env) and env.trackSrc or nil }
end

-- The tracked rule for a HELD quest's objective spots and its in-progress turn-in mark.
function Marks.shows(id, env, open)
  if open ~= nil and id == open then return true end
  local tr = isTable(env) and env.tracked or nil
  if not isTable(tr) then return true end        -- not known: every held quest's places show, as before
  return tr[id] == true
end
local shows = Marks.shows

-- id -> the zone's row (every section), for words, levels, chain parts and the layer
local function rowIndex(zone, env)
  local V = NS.View
  local idx = {}
  if not (isTable(V) and isFn(V.rows)) then return idx end
  local ok, secs = pcall(V.rows, zone, env, { all = true })
  if ok and isTable(secs) then
    for _, s in ipairs(secs) do for _, r in ipairs(s.rows or {}) do idx[r.id] = r end end
  end
  return idx
end
Marks.rowIndex = rowIndex

-- Is this quest of a marker kept? Its layer is on, and a held quest still in progress passes the tracked rule (its
-- "?" once ready always shows). The second result flags a low-level quest that would otherwise show.
-- View.mark already holds Rules.difficulty's answer, independent of a lock or blue repeatable icon.
local function keep(id, m, on, env, open)
  if not on[layerOf(m)] then return false end
  local log = heldOf(env)
  local s = log and log[id]
  if s == nil and not on.low and isTable(m) and m.levelColour == "grey" then return false, true end
  if s ~= nil and s ~= "ready" and not (isTable(m) and m.mark == "turnin") then return shows(id, env, open) end
  return true
end

-- A quest may have several givers, or a giver on both sides of a border. Count the quest once.
function Marks.lowCount(model, job)
  local here = model and model.hiddenLow or {}
  local n = 0
  for _ in pairs(here) do n = n + 1 end
  if job and job.done then
    for id in pairs(job.hiddenLow or {}) do if not here[id] then n = n + 1 end end
  end
  return n
end

-- The zone's people one by one (View.markers unmerged): key -> { name, ids = { [id] = true } }. Asked only when a
-- merged marker lost quests to the layers or the tracked rule (View caches the answer per env).
local function keyIndex(zone, env, unsure)
  local V = NS.View
  local out = {}
  if not (isTable(V) and isFn(V.markers)) then return out end
  local ok, l = pcall(V.markers, zone, env, { unsure = unsure == true })
  for _, m in ipairs(ok and isTable(l) and l or {}) do
    local set = {}
    for _, id in ipairs(m.ids or {}) do set[id] = true end
    if m.key ~= nil then out[m.key] = { name = m.name, ids = set } end
  end
  return out
end

-- A marker of View.markers kept to the quests that show. -> marker | nil (nothing left)
-- When quests are left out, the mark names only the people whose quests it still shows (keys, givers, name: a
-- click lists those people's quests), and `hidden` counts their quests that are not shown, so the count, the hover
-- and the click agree (review MT8). people(): keyIndex for this zone, asked only when needed.
local function filtered(mk, idx, on, env, open, people, hiddenLow)
  local kept, keptSet = {}, {}
  local top, topRank = nil, nil
  for _, id in ipairs(mk.ids or {}) do
    local r = idx[id]
    local m = r and r.mark or nil
    local show, low = keep(id, m, on, env, open)
    if low and hiddenLow then hiddenLow[id] = true end
    if show then
      kept[#kept + 1] = id
      keptSet[id] = true
      local rank = m and tonumber(m.rank) or 0
      if not topRank or rank > topRank then top, topRank = m, rank end
    end
  end
  if #kept == 0 then return nil end
  local out = { key = mk.key, keys = mk.keys, x = mk.x, y = mk.y, name = mk.name, givers = mk.givers, ids = kept,
    count = #kept, rank = mk.rank, need = mk.need, mark = mk.mark, colour = mk.colour, idx = idx, hidden = 0 }
  if #kept < #(mk.ids or {}) then
    if top then out.mark, out.colour, out.need, out.rank = top.mark, top.colour, top.need, top.rank end
    out.hidden = #(mk.ids or {}) - #kept
    local keys = isTable(mk.keys) and mk.keys or { mk.key }
    local by = #keys > 1 and isFn(people) and people() or nil
    if isTable(by) then
      local keys2, names, seenN, all = {}, {}, {}, {}
      for _, k in ipairs(keys) do
        local p = by[k]
        local hit = false
        if p then for id in pairs(p.ids) do if keptSet[id] then hit = true end end end
        if hit then
          keys2[#keys2 + 1] = k
          for id in pairs(p.ids) do all[id] = true end
          if p.name and not seenN[p.name] then seenN[p.name] = true names[#names + 1] = p.name end
        end
      end
      if #keys2 > 0 then
        local n = 0
        for _ in pairs(all) do n = n + 1 end
        out.keys, out.givers, out.name = keys2, #names > 0 and names or mk.givers, names[1] or mk.name
        out.hidden = math.max(0, n - #kept)
        local stillTop = false
        for _, k in ipairs(keys2) do if k == mk.key then stillTop = true end end
        if not stillTop then out.key = keys2[1] end
      end
    end
  end
  return out
end
Marks.filtered = filtered

-- The held quests in the order spots are drawn: the open quest first, then the log's order (opts.order), then the
-- rest by id. -> ids, position (1-based, the log's order) per id
local function heldOrder(env, order, open)
  local log = heldOf(env) or {}
  local seen, ids, posOf = {}, {}, {}
  for _, id in ipairs(isTable(order) and order or {}) do
    if log[id] ~= nil and not seen[id] then seen[id] = true ids[#ids + 1] = id end
  end
  local rest = {}
  for id in pairs(log) do if type(id) == "number" and not seen[id] then rest[#rest + 1] = id end end
  table.sort(rest)
  for _, id in ipairs(rest) do ids[#ids + 1] = id end
  for i, id in ipairs(ids) do posOf[id] = i end
  if open and posOf[open] then
    local out = { open }
    for _, id in ipairs(ids) do if id ~= open then out[#out + 1] = id end end
    ids = out
  end
  return ids, posOf
end
Marks.heldOrder = heldOrder

local function questOf(id, env)
  local d = NS.DB
  if isTable(d) and isFn(d.quest) then
    local ok, q = pcall(d.quest, id, env.side)
    if ok and isTable(q) then return q end
  end
  return nil
end

local function taggedName(id, env)
  local Mo = NS.Model
  if isTable(Mo) and isFn(Mo.taggedName) then
    local ok, n = pcall(Mo.taggedName, id, env)
    if ok and type(n) == "string" then return n end
  end
  return "quest " .. tostring(id)
end

-- M1-119. Allocate across the whole log in id order. Panning, changing the open quest,
-- changing the order of the cards and moving to another zone must not swap two letters.
function Marks.initials(env, open)
  local ids, used, out = heldOrder(env), {}, {}
  if open and not (heldOf(env) or {})[open] then ids[#ids + 1] = open end
  for i, id in ipairs(ids) do
    local name = taggedName(id, env):upper():gsub("^THE ", "")
    local function free(text)
      for ch in text:gmatch("[A-Z]") do if not used[ch] then return ch end end
    end
    -- (M1-230) a log longer than the alphabet: two letters of the quest's own name (the first letters of its first
    -- two words, else its first letter and another). A name with no letter of A to Z (empty, digits, a client in
    -- another script) takes the next free pair of the plain run AA, AB, ... Never a number.
    local function pair()
      local words = {}
      for word in name:gsub("'", ""):gmatch("[A-Z]+") do words[#words + 1] = word end
      local a = words[1] and words[1]:sub(1, 1)
      if not a then return nil end
      for k = 2, #words do
        local two = a .. words[k]:sub(1, 1)
        if not used[two] then return two end
      end
      for other in (name:gsub("^[^A-Z]*[A-Z]", "") .. "ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch("[A-Z]") do
        if not used[a .. other] then return a .. other end
      end
    end
    local function plain()
      local A = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
      for a = 1, 26 do
        for b = 1, 26 do
          local two = A:sub(a, a) .. A:sub(b, b)
          if not used[two] then return two end
        end
      end
      local n = i                                        -- 702 marks taken (no log is that long): letters still
      local three = ""
      for _ = 1, 3 do three = A:sub(n % 26 + 1, n % 26 + 1) .. three n = math.floor(n / 26) end
      return three
    end
    local ch = free(name:gsub("([A-Z])[A-Z]+", "%1")) or free(name)
      or free("ABCDEFGHIJKLMNOPQRSTUVWXYZ") or pair() or plain()
    used[ch], out[id] = true, ch
  end
  return out
end

-- A compact window fits fewer full labels. Zooming reveals more of them.
function Marks.groupRadius(width)
  return width and width < 650 and 110 or 74
end

---------------------------------------------------------------------------------------------------------------
-- Groups (M1-230; the owner's chosen picture, crowded-markers-c.png): the nearby spots of ONE objective are one badge
-- and small plain dots, a dotted line from each dot to its badge. Worked out in screen units, so a zoom changes the
-- groups: the hosts ask again once a zoom or a drag is over, never while the map moves. Y is the frame's (up).
---------------------------------------------------------------------------------------------------------------

-- from: the first bead, this far from the small dot's centre; gap: the last bead, this far outside the badge's box;
-- step: beads never closer than this; perLine / budget: the most beads on one line and on one map
Marks.GROUP = { from = 8, gap = 2, step = 7, perLine = 12, budget = 300 }

-- What one group is made of: one quest's one objective, one kind of thing to do there
function Marks.groupKey(quest, objective, kind)
  return tostring(quest) .. ":" .. tostring(objective or 0) .. ":" .. tostring(kind)
end

-- points = { { x, y, key } ... } -> lead: lead[i] is the point that carries i's badge (i itself for a badge). A
-- point with no key is its own badge. Within one key the badge goes to the point with the most others closer than
-- `radius` (so the lines are short and spread around it), then to the next such among those left; a small dot hangs
-- under its nearest badge. The points are put in order first (by x, then y), so the answer is the same whatever
-- order they arrive in.
-- COST: every pair of points of one key is compared, so the work grows with the square of the largest key. The caps
-- keep a key at 25 points (Marks.SPOTS for an objective, Pins.SPOTS for a saved entry). Timed by the review of
-- 2026-12-16 (LuaJIT, interpreter): 100 pins x 25 spots = 2,500 points in about 9 ms a regroup, 300 quest spots
-- 1.2 ms, the minimap's 60 marks 0.1 ms; 1,750 points in ONE key would take about 78 ms. Do not raise either cap
-- without bounding the key here first.
function Marks.groupSpots(points, radius)
  local lead, buckets, order = {}, {}, {}
  for i = 1, #points do
    lead[i] = i
    local k = points[i].key
    if k ~= nil then
      local b = buckets[k]
      if not b then b = {} buckets[k] = b order[#order + 1] = b end
      b[#b + 1] = i
    end
  end
  local r2 = radius * radius
  for _, b in ipairs(order) do
    local m = #b
    if m > 1 then
      table.sort(b, function(i, j)
        local p, q = points[i], points[j]
        if p.x ~= q.x then return p.x < q.x end
        if p.y ~= q.y then return p.y < q.y end
        return i < j                       -- two on the same point: either may carry the badge, the picture is the same
      end)
      local near = {}
      for a = 1, m do near[a] = {} end
      for a = 1, m do
        local p = points[b[a]]
        for c = a + 1, m do
          local q = points[b[c]]
          local dx, dy = p.x - q.x, p.y - q.y
          if dx * dx + dy * dy < r2 then
            near[a][#near[a] + 1] = c
            near[c][#near[c] + 1] = a
          end
        end
      end
      local taken, head, left = {}, {}, m
      while left > 0 do
        local best, most = nil, -1
        for a = 1, m do
          if not taken[a] then
            local c = 0
            for _, o in ipairs(near[a]) do if not taken[o] then c = c + 1 end end
            if c > most then best, most = a, c end
          end
        end
        taken[best], head[best] = true, true
        left = left - 1
        for _, o in ipairs(near[best]) do
          if not taken[o] then taken[o] = true left = left - 1 end
        end
      end
      for a = 1, m do
        if not head[a] then
          local p, to, least = points[b[a]], nil, nil
          for _, o in ipairs(near[a]) do
            if head[o] then
              local q = points[b[o]]
              local dx, dy = p.x - q.x, p.y - q.y
              local d = dx * dx + dy * dy
              if not least or d < least or (d == least and o < to) then to, least = o, d end
            end
          end
          if to then lead[b[a]] = b[to] end
        end
      end
    end
  end
  return lead
end

-- The beads of one dotted line, from a small dot at (0, 0) to its badge at (dx, dy): -> { { x, y } ... }. The first is
-- o.from from the dot, the last o.gap outside the badge's box (o.halfW x o.halfH around its centre), the rest evenly
-- between, never closer than o.step, at most o.perLine (or n, when given: a crowded map's share).
function Marks.linkPoints(dx, dy, o, n)
  local out = {}
  local len = math.sqrt(dx * dx + dy * dy)
  if len <= 0 or n == 0 then return out end
  local ux, uy = dx / len, dy / len
  local ax, ay = math.abs(ux), math.abs(uy)
  local box = math.min(ax > 0 and o.halfW / ax or math.huge, ay > 0 and o.halfH / ay or math.huge)
  local first, last = o.from, len - box - o.gap
  if last < first then return out end
  local count = math.floor((last - first) / o.step) + 1
  if count > o.perLine then count = o.perLine end
  if n and count > n then count = n end
  if count == 1 then                       -- one bead alone sits in the middle
    local t = (first + last) / 2
    out[1] = { ux * t, uy * t }
    return out
  end
  for k = 1, count do
    local t = first + (last - first) * (k - 1) / (count - 1)
    out[k] = { ux * t, uy * t }
  end
  return out
end

-- How many beads each line gets when a map may hold `budget` in all. wants = { beads a line would take ... }. Under
-- the budget every line keeps its own; over it every line is thinned alike, whatever order the lines come in: a
-- line left with less than one bead is not drawn (the short ones go first: their dot is beside its badge anyway).
-- A map that could keep less than half its beads draws none: beads more than twice as far apart do not read as a
-- line, so a map that crowded shows its badges and small dots alone.
function Marks.linkBudget(wants, budget)
  local out, total = {}, 0
  for i = 1, #wants do total = total + wants[i] end
  local share = total > budget and budget / total or 1
  if share < 0.5 then share = 0 end
  for i = 1, #wants do out[i] = share < 1 and math.floor(wants[i] * share) or wants[i] end
  return out
end

-- The whole answer for one map: out[i] = false (point i carries a badge) or { x, y, dots = { { x, y } ... } }: the way
-- from small dot i to its badge and the beads of its line, counted from i's own centre.
-- o = { radius, halfW, halfH [, from, gap, step, perLine, budget, scale] }; scale multiplies every length (a host
-- whose frames are not in screen units). A point may carry its own halfW (a badge wider than the others: two
-- letters); a line to it ends outside that box.
function Marks.grouping(points, o)
  local G, k = Marks.GROUP, o.scale or 1
  local q = { from = (o.from or G.from) * k, gap = (o.gap or G.gap) * k, step = (o.step or G.step) * k,
    halfW = o.halfW * k, halfH = o.halfH * k, perLine = o.perLine or G.perLine }
  local wide = {}
  local function boxOf(l)                    -- the line's clearances at badge l: its own width when it has one
    local hw = points[l].halfW
    if not hw then return q end
    local t = wide[hw]
    if not t then
      t = { from = q.from, gap = q.gap, step = q.step, halfW = hw * k, halfH = q.halfH, perLine = q.perLine }
      wide[hw] = t
    end
    return t
  end
  local lead = Marks.groupSpots(points, o.radius * k)
  local out, small, wants, boxes = {}, {}, {}, {}
  for i = 1, #points do
    local l = lead[i]
    if l == i then
      out[i] = false
    else
      local way = { x = points[l].x - points[i].x, y = points[l].y - points[i].y }
      local box = boxOf(l)
      way.dots = Marks.linkPoints(way.x, way.y, box)
      out[i] = way
      small[#small + 1] = way
      wants[#wants + 1] = #way.dots
      boxes[#boxes + 1] = box
    end
  end
  local counts = Marks.linkBudget(wants, o.budget or G.budget)
  for j, way in ipairs(small) do
    if counts[j] ~= wants[j] then way.dots = Marks.linkPoints(way.x, way.y, boxes[j], counts[j]) end
  end
  return out
end

-- One quest's objectives as View.objectives gives them (asked once a quest, review GM13 e)
local function objectivesOf(q, env)
  local V = NS.View
  if not (isTable(V) and isFn(V.objectives)) then return {} end
  local ok, objs = pcall(V.objectives, q, env)
  return ok and isTable(objs) and objs or {}
end

-- The game's count of an objective (only when the game or the bags gave the number), and whether it is done
local function countOf(objs, t)
  for _, o in ipairs(objs) do
    if o.id == t.id and (t.kind ~= "item" or o.item == t.id) then
      local done = o.done == true
      if o.source ~= "data" and type(o.text) == "string" then return o.text, done end
      return nil, done
    end
  end
  return nil, false
end

-- a place on the map in map units (0 to 100 both ways)
local function onMap(x, y)
  return type(x) == "number" and type(y) == "number" and x >= 0 and x <= 100 and y >= 0 and y <= 100
end
Marks.onMap = onMap

-- What the player does at a place (MARKS2): from Where's target kind and the source's `how`.
--   an NPC objective (kill)                       kill    (a kill credit: by the game's or the data's words, below)
--   an object objective (use)                     object
--   an item that drops from a creature            loot
--   an item found in an object                    object
--   an item sold by someone                       talk    (go to that person: the badge's sign for "talk to")
-- A kill credit is only an NPC id in the data ("For a few quests the creature is freed, healed or spoken to instead:
-- the data does not say which", Labels): the data's objective text decides when it has one ("speak", "talk" ->
-- talk; "explore", "scout", "find", "reach" ... -> go), else kill. (12 kill credits a side in the shipped data, most
-- without a text: nearly all read as kill.)
Marks.KINDS = { "kill", "loot", "object", "talk", "go", "dungeon", "raid" }   -- dungeon / raid: at the entrance (spotsOf)
local TALK_WORDS = { "speak", "spoke", "talk", "ask", "tell", "report", "listen", "meet", "greet", "consult", "convince" }
local GO_WORDS = { "explore", "scout", "discover", "investigate", "reach", "visit", "find", "found", "locate", "go to",
  "travel", "enter", "survey", "mark" }
local function hasWordIn(text, list)
  for _, w in ipairs(list) do if text:find(w, 1, true) then return true end end
  return false
end
function Marks.kindOf(t, src, text)
  t, src = isTable(t) and t or {}, isTable(src) and src or {}
  if t.kind == "item" then
    if src.how == "drop" then return "loot" end
    if src.how == "vendor" then return "talk" end
    return "object"
  end
  if t.kind == "object" or src.kind == "object" then return "object" end
  if t.credit or src.how == "credit" then
    local words = (type(text) == "string" and text or "") .. " " .. (type(t.text) == "string" and t.text or "")
    words = words:lower()
    if hasWordIn(words, TALK_WORDS) then return "talk" end
    if hasWordIn(words, GO_WORDS) then return "go" end
  end
  return "kill"
end
local kindOf = Marks.kindOf

-- MARKS2: a badge is 17 px where a dot was 7, so a camp of 25 spawns drew one blob. Within one objective, a spot closer
-- than Marks.SPREAD map units to one already kept (in Where.thin's order) is left out: the same on both maps (a
-- distance in map units, not pixels), so both hosts draw the same model. 2 units = 17 px on a 856 px wide map.
Marks.SPREAD = 2.0
local function spread(list)
  local out, d2 = {}, Marks.SPREAD * Marks.SPREAD
  for _, p in ipairs(list) do
    local near = false
    for _, k in ipairs(out) do
      local dx, dy = p.x - k.x, p.y - k.y
      if dx * dx + dy * dy < d2 then near = true break end
    end
    if not near then out[#out + 1] = p end
  end
  return out
end
Marks.spread = spread

-- The spots of one held quest on a map: { group per objective = { { x, y, name, target, quest, count, colour,
-- objective, kind } } }. None for a quest ready to hand in, nor for an objective the game counts as done.
local function spotsOf(id, q, env, map, colour, clip, tally)
  local W = NS.Where
  local out = {}
  if not (isTable(W) and isFn(W.targets) and isFn(W.spots) and isFn(W.thin)) then return out end
  local log = heldOf(env)
  if log and log[id] == "ready" then return out end
  local ok, ts = pcall(W.targets, q, env.side)
  if tally then tally.n = tally.n + 1 end           -- the work, counted (Marks.nearJob): one targets call
  if not ok or not isTable(ts) then return out end
  local objs = nil
  for _, t in ipairs(ts) do
    if isTable(t) and t.role == "objective" then
      objs = objs or objectivesOf(q, env)
      local count, done = countOf(objs, t)
      if not done then
        local pts = {}
        for _, src in ipairs(isTable(t.sources) and t.sources or {}) do
          if src.kind == "npc" or src.kind == "object" then
            local okS, sp = pcall(W.spots, src.kind, src.id, map)
            if tally then tally.n = tally.n + 1 + (okS and isTable(sp) and #sp or 0) end   -- the spawn list read
            local kind = kindOf(t, src)
            for _, p in ipairs(okS and isTable(sp) and sp or {}) do
              -- the data's "place not known" is (-1, -1): only a place on the map (0 to 100) is drawn (GM6 / MT6)
              -- clip (neighbouring zones): only the part of this map that lands inside the picture shown
              if onMap(p.x, p.y) and (not clip or (p.x >= clip[1] and p.x <= clip[3] and p.y >= clip[2] and p.y <= clip[4])) then
                pts[#pts + 1] = { map = p.map, x = p.x, y = p.y, name = src.name or t.name, kind = kind }
              end
            end
          end
        end
        local okT, thin = pcall(W.thin, pts, Marks.SPOTS)
        local list = spread(okT and isTable(thin) and thin or {})
        if #list > 0 then
          local group = {}
          for _, p in ipairs(list) do
            group[#group + 1] = { x = p.x, y = p.y, name = p.name, target = t.name, quest = id, count = count,
              colour = colour, objective = t.objective, kind = p.kind or "kill", tid = t.id, tkind = t.kind }
          end
          out[#out + 1] = group
        end
      end
    end
  end
  -- (2026-12-14) a quest done in a dungeon or raid (Model.dungeonOf, the one rule): ONE spot at the instance's
  -- entrance, kind "dungeon" / "raid" (the dungeon's sign on a disc in the quest's colour), while something is left
  -- to do (not ready; an objective not done, or none known). Only where the entrance is known: never a guess. On a
  -- neighbour's map (clip) it is kept as any spot is, so it is carried over the border by the neighbours' rule.
  local Mo = NS.Model
  local dg = isTable(Mo) and isFn(Mo.dungeonOf) and Mo.dungeonOf(id, env) or nil
  local e = isTable(dg) and dg.entrance or nil
  if e and e.map == map and onMap(e.x, e.y)
     and (not clip or (e.x >= clip[1] and e.x <= clip[3] and e.y >= clip[2] and e.y <= clip[4])) then
    objs = objs or objectivesOf(q, env)
    local left = #objs == 0
    for _, o in ipairs(objs) do if o.done ~= true then left = true end end
    if left then
      table.insert(out, 1, { { x = e.x, y = e.y, name = Marks.ENTRANCE_WORD .. tostring(dg.name), quest = id,
        colour = colour, objective = 0, kind = dg.kind == "raid" and "raid" or "dungeon", entrance = dg.name,
        instance = dg.kind, seen = e.seen and true or nil } })
    end
  end
  return out
end
Marks.spotsOf = spotsOf
Marks.ENTRANCE_WORD = "Entrance of "
Marks.ENTRANCE_NOTE = "Its objectives are inside: the mark stands at the door."

local function zoneMap(zone, env)
  local d = NS.DB
  if not (isTable(d) and isFn(d.zone)) then return nil end
  local ok, z = pcall(d.zone, zone, env.side)
  return ok and isTable(z) and z.map or nil
end

---------------------------------------------------------------------------------------------------------------
-- Escort routes (ticket P2-032): the walk of the person a quest follows, as the data addon ships it (the original
-- game's, from cmangos), put on the map shown. Logic only; the hosts draw the dots.
---------------------------------------------------------------------------------------------------------------

local routeMemo = {}             -- map -> { [quest id] = route | false } (the shipped data does not change)

-- One quest's walk on one map: the runs of its points that lie on the map (a walk that leaves the picture is
-- broken there), or nil when the quest has no walk, the map shows another world, or less than two points are on it.
function Marks.routeOn(id, map)
  if type(id) ~= "number" or type(map) ~= "number" then return nil end
  local m = routeMemo[map]
  if not m then m = {} routeMemo[map] = m end
  local hit = m[id]
  if hit ~= nil then return hit or nil end
  local d = NS.DB
  if not (isTable(d) and isFn(d.escortRoute) and isFn(d.worldMap)) then return nil end
  m[id] = false
  local ok, r = pcall(d.escortRoute, id)
  if not ok or not isTable(r) or not isTable(r.points) then return nil end
  local segs, cur, n, last = {}, nil, 0, nil
  local total = #r.points
  for i, p in ipairs(r.points) do
    local okW, x, y = pcall(d.worldMap, map, r.instance, p[1], p[2])
    if okW and onMap(x, y) then
      if not cur then cur = {} end
      cur[#cur + 1] = { x, y }
      if i == total then last = { x, y } end
    else
      if cur and #cur >= 2 then segs[#segs + 1] = cur n = n + #cur end
      cur = nil
    end
  end
  if cur and #cur >= 2 then segs[#segs + 1] = cur n = n + #cur end
  if #segs == 0 then return nil end
  local route = { quest = id, segs = segs, last = last, points = n, total = total, source = r.source,
    recorded = r.recorded == true or nil }
  m[id] = route
  return route
end
local routeOn = Marks.routeOn
Marks.forgetRoutes = function() routeMemo = {} end

-- The dots of a route on a canvas cw x ch (pixels, or the game's canvas units): one at the start of each run, then
-- one every `gap` along it. Appended to `out` (so several routes share one list and one cap). -> out, cut (true
-- when `max` dots were reached and the rest is left out)
function Marks.routeDots(route, cw, ch, gap, out, max)
  out = isTable(out) and out or {}
  max = tonumber(max) or Marks.ROUTE_DOTS
  gap = tonumber(gap) or Marks.ROUTE_STEP
  if not (isTable(route) and isTable(route.segs)) or not (gap > 0) or type(cw) ~= "number" or type(ch) ~= "number" then
    return out, false
  end
  local n = #out
  for _, seg in ipairs(route.segs) do
    local ax, ay = seg[1][1] / 100 * cw, seg[1][2] / 100 * ch
    if n >= max then return out, true end
    n = n + 1
    out[n] = { ax, ay }
    local since = 0                -- path walked since the last dot
    for i = 2, #seg do
      local bx, by = seg[i][1] / 100 * cw, seg[i][2] / 100 * ch
      local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
      local at = gap - since
      while at <= len do
        if n >= max then return out, true end
        n = n + 1
        out[n] = { ax + (bx - ax) * at / len, ay + (by - ay) * at / len }
        at = at + gap
      end
      since = len - (at - gap)
      ax, ay = bx, by
    end
  end
  return out, false
end

local placesOf, colours, remember     -- below (MARKS2)
local dungeonModel, dungeonPlaces     -- below (quest marks inside a dungeon, P2-054)

function Marks.build(zone, env, opts)
  env = isTable(env) and env or {}
  opts = isTable(opts) and opts or {}
  local on = isTable(opts.layers) and opts.layers or Marks.defaults("game")
  local cap = tonumber(opts.cap) or Marks.CAP
  local open = opts.open
  local map = opts.map or zoneMap(zone, env)
  local model = { zone = zone, map = map, initials = Marks.initials(env, open), givers = {}, spots = {}, hiddenLow = {}, cut = false, tracking = Marks.tracking(env) }
  if not zone then return model end
  -- inside a dungeon (P2-054): the same layers, tracked rule, cap and colours, on the places the data has for the
  -- dungeon's map shown instead of the zone map's
  if isTable(opts.dungeon) then return dungeonModel(zone, env, opts, model, on, cap, open) end
  local V = NS.View
  local list = {}
  if isTable(V) and isFn(V.markers) then
    local okM, l = pcall(V.markers, zone, env, { merge = opts.merge, unsure = on.unsure == true })
    if okM and isTable(l) then list = l else model.err = "View.markers: " .. tostring(l) end
  end
  local idx = rowIndex(zone, env)
  local byKey = false
  local function people()
    if not byKey then byKey = keyIndex(zone, env, on.unsure == true) end
    return byKey
  end
  -- opts.clip = { x0, y0, x1, y1 } (map units of this map): a neighbouring zone's build reads only the part of its map
  -- that lands inside the picture shown (Marks.nearJob); marks outside are not looked at further
  local clip = isTable(opts.clip) and opts.clip or nil
  model.clipped = 0                  -- givers left out by the clip (looked at once, no further work)
  for _, mk0 in ipairs(list) do
    local inside = not clip or (type(mk0.x) == "number" and type(mk0.y) == "number" and mk0.x >= clip[1]
      and mk0.x <= clip[3] and mk0.y >= clip[2] and mk0.y <= clip[4])
    if not inside then model.clipped = model.clipped + 1 end
    local mk = inside and filtered(mk0, idx, on, env, open, people, model.hiddenLow) or nil
    if mk and type(mk.x) == "number" and type(mk.y) == "number" then
      mk.group = Marks.groupOf(mk.ids, env, zone)  -- (M1-094) a folded group's quests: one line in the hover
      -- (review M2) the badge counts what the shelf shows: the group's quests are ONE row there
      if mk.group and type(mk.count) == "number" then mk.count = mk.count - (mk.group.mine or 0) + 1 end
      model.givers[#model.givers + 1] = mk
    end
  end
  -- View.markers lists the least useful first (the most useful is drawn last, on top): a cap drops from the start
  -- (review GM8)
  if #model.givers > cap then
    local keptG = {}
    for i = #model.givers - cap + 1, #model.givers do keptG[#keptG + 1] = model.givers[i] end
    model.givers, model.cut = keptG, true
  end
  model.colours, model.kinds, model.routes = {}, {}, {}
  if on.spots and map and (heldOf(env) or type(open) == "number") then
    local groups, ids = placesOf(env, map, opts.order, open, clip)
    model.colours = colours(ids, groups, env)
    local n = #model.givers
    for _, id in ipairs(ids.draw) do
      if n + #model.spots >= cap then model.cut = true break end
      local colour = model.colours[id]
      for _, group in ipairs(groups[id] or {}) do
        for _, p in ipairs(group) do
          if n + #model.spots >= cap then model.cut = true break end
          p.colour = colour
          model.spots[#model.spots + 1] = p
          model.kinds[p.kind] = (model.kinds[p.kind] or 0) + 1
        end
      end
    end
    -- the escort routes of the quests that show, and of the quest open in Candle's box; where a walk ends is a spot
    for _, id in ipairs(ids.walks) do
      local rt = ids.routes[id]
      local colour = model.colours[id]
      model.routes[#model.routes + 1] = { quest = id, colour = colour, segs = rt.segs, last = rt.last,
        points = rt.points, total = rt.total, recorded = rt.recorded }
      if rt.last then
        if n + #model.spots >= cap then model.cut = true
        else
          model.spots[#model.spots + 1] = { x = rt.last[1], y = rt.last[2], name = Marks.ROUTE_END, quest = id,
            colour = colour, kind = "go", route = true, recorded = rt.recorded }
          model.kinds.go = (model.kinds.go or 0) + 1
        end
      end
    end
  end
  -- a neighbour's build (clip) is not this zone's map: Marks.colourOf keeps answering for the zone's own map
  if not clip then remember(zone, env, model, { map = map, spots = on.spots == true, order = opts.order, open = open }) end
  return model
end

---------------------------------------------------------------------------------------------------------------
-- Colours (MARKS2): handed out to the quests that have places on the map shown, so that two quests on one map share
-- a colour only past the palette's size. The last model built for a zone is remembered; Marks.colourOf answers from
-- it while the env has not moved, else works the colours out again the same way (no frame, no cap).
---------------------------------------------------------------------------------------------------------------

-- Every held quest that shows on this map with its spot groups. -> groups { [id] = { group ... } }, ids = { draw =
-- { id ... } (the order spots are drawn: the open quest first, then the log's), colour = { id ... } (the order
-- colours are handed out: the log's, the quests shown by the tracked rule first, then the open quest; a quest has
-- a colour when it has spots or an escort route on this map), routes = { [id] = route }, walks = { id ... } (the
-- quests with a route, in drawing order; the open quest that is not in the log last) }
function placesOf(env, map, order, open, clip)
  local drawOrder = heldOrder(env, order, open)
  local logOrder = heldOrder(env, order, nil)
  local groups, has = {}, {}
  local log = heldOf(env) or {}
  local routes, walks = {}, {}
  for _, id in ipairs(drawOrder) do
    if shows(id, env, open) then
      local q = questOf(id, env)
      local gs = q and spotsOf(id, q, env, map, nil, clip) or {}
      -- its escort's path, until the quest is ready to hand in (the walk is over then). Not for a neighbour's map
      -- (clip): the shown map's own walk is already put on it from the world's yards (routeOn)
      local rt = (not clip) and log[id] ~= "ready" and routeOn(id, map) or nil
      if #gs > 0 or rt then groups[id], has[id] = gs, true end
      if rt then routes[id] = rt walks[#walks + 1] = id end
    end
  end
  -- the quest open in Candle's box that is not in the log: its path shows while it is open (it has no other place)
  local extra = nil
  if type(open) == "number" and log[open] == nil and not clip then
    local rt = routeOn(open, map)
    if rt then routes[open] = rt walks[#walks + 1] = open extra = open end
  end
  local colourOrder, late = {}, {}
  for _, id in ipairs(logOrder) do
    if has[id] then
      if shows(id, env, nil) then colourOrder[#colourOrder + 1] = id else late[#late + 1] = id end
    end
  end
  for _, id in ipairs(late) do colourOrder[#colourOrder + 1] = id end
  if extra then colourOrder[#colourOrder + 1] = extra end
  return groups, { draw = drawOrder, colour = colourOrder, routes = routes, walks = walks }
end
Marks.placesOf = placesOf

function colours(ids, groups, env)
  local out, P = {}, Marks.SPOT_COLOURS
  for i, id in ipairs(ids.colour) do
    out[id] = P[(i - 1) % #P + 1]        -- the palette's own table: both maps' spots of a quest share it
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Inside a dungeon (ticket P2-054). Marks.build(zone, env, { dungeon = places, ... }) with places =
-- NS.Dungeon.questPlaces(art): where the data puts the people and things of the dungeon's quests on the map shown
-- (a painted floor or the fallback view), { quests = { [id] = { { role, key, kind, id, name, leftOut, spots = {
-- { x, y, floorUnsure, floors } } } } } }. The model has the outdoor model's shape:
--   givers   for a quest of the zone's list that is NOT in the log: where its giver stands; for one in the log:
--            where the person it is handed to stands. Kept by the same `keep` as outdoors (the layers of the Marks
--            menu; the tracked rule for a held quest still in progress). One mark per person and place; its mark and
--            count come from the quests kept, as outdoors
--   spots    for the held quests that show by the tracked rule (not once ready to hand in): where the creatures
--            and objects of their objectives not finished yet stand, in the quest's colour (the same hand-out as
--            outdoors), thinned by Marks.SPREAD. A thing the data left out (more than 8 spawn points) has no spot
--   every mark carries dungeon = true, unseen = true (the original game's place, not seen in Forever), and
--   floorUnsure / floors where the floor is not certain; the hover says both (giverTip, spotTip)
--   Marks.bossQuests(zone, env, opts) -> { [encounter number] = { { id, name } } }   a NEW dungeon (opts.ties =
--            NS.Dungeon.questBosses: quest -> encounter numbers): the quests that show by the same rules and want
--            that boss. A held quest shows while it is not ready and passes the tracked rule and the spots layer;
--            another quest shows when its own layer is on
---------------------------------------------------------------------------------------------------------------
Marks.DUNGEON_FLOOR = "Possible location on "
Marks.DUNGEON_BOSS = "Wanted for: "

local function floorWords(floors)
  local D = NS.Dungeon
  if isTable(D) and isFn(D.floorWords) then
    local ok, s = pcall(D.floorWords, floors)
    if ok and type(s) == "string" then return s end
  end
  return "one of several floors"
end

-- the spot groups of one held quest on the dungeon's map shown (one group per objective), as spotsOf gives them
local function dungeonSpotsOf(id, q, env, entries)
  local out = {}
  local byKey, order = {}, {}
  for _, e in ipairs(entries) do
    if e.role == "objective" and isTable(e.spots) and not byKey[e.key] then byKey[e.key] = e order[#order + 1] = e.key end
  end
  if #order == 0 then return out end
  local used = {}
  local function mark(group, e, s, name, t, count, kind)
    group[#group + 1] = { x = s.x, y = s.y, name = name, target = t and t.name or nil, quest = id, count = count,
      objective = t and t.objective or nil, kind = kind, dungeon = true, unseen = true, tid = t and t.id or nil,
      tkind = t and t.kind or nil,
      floorUnsure = s.floorUnsure or nil, floors = s.floors }
  end
  local W = NS.Where
  local ts = nil
  if isTable(W) and isFn(W.targets) and q then
    local ok, l = pcall(W.targets, q, env.side)
    ts = ok and isTable(l) and l or nil
  end
  local objs = nil
  for _, t in ipairs(ts or {}) do
    if isTable(t) and t.role == "objective" then
      objs = objs or objectivesOf(q, env)
      local count, done = countOf(objs, t)
      local group = {}
      for _, src in ipairs(isTable(t.sources) and t.sources or {}) do
        local e = (src.kind == "npc" or src.kind == "object") and byKey[(src.kind == "npc" and "n" or "o") .. tostring(src.id)] or nil
        if e then
          used[e.key] = true
          if not done then
            local kind = kindOf(t, src)
            for _, s in ipairs(e.spots) do
              if onMap(s.x, s.y) then mark(group, e, s, src.name or e.name or t.name, t, count, kind) end
            end
          end
        end
      end
      group = spread(group)
      if #group > 0 then out[#out + 1] = group end
    end
  end
  -- a thing the data names for the quest that no objective of ours leads to: drawn plainly, under its own name
  for _, key in ipairs(order) do
    if not used[key] then
      local e, group = byKey[key], {}
      for _, s in ipairs(e.spots) do
        if onMap(s.x, s.y) then mark(group, e, s, e.name, nil, nil, e.kind == "object" and "object" or "kill") end
      end
      group = spread(group)
      if #group > 0 then out[#out + 1] = group end
    end
  end
  return out
end

-- placesOf for a dungeon's map: the held quests that show, with their spot groups; no escort route inside
function dungeonPlaces(env, dg, order, open)
  local drawOrder = heldOrder(env, order, open)
  local logOrder = heldOrder(env, order, nil)
  local quests = isTable(dg) and isTable(dg.quests) and dg.quests or {}
  local log = heldOf(env) or {}
  local groups, has = {}, {}
  for _, id in ipairs(drawOrder) do
    if isTable(quests[id]) and log[id] ~= "ready" and shows(id, env, open) then
      local gs = dungeonSpotsOf(id, questOf(id, env), env, quests[id])
      if #gs > 0 then groups[id], has[id] = gs, true end
    end
  end
  local colourOrder, late = {}, {}
  for _, id in ipairs(logOrder) do
    if has[id] then
      if shows(id, env, nil) then colourOrder[#colourOrder + 1] = id else late[#late + 1] = id end
    end
  end
  for _, id in ipairs(late) do colourOrder[#colourOrder + 1] = id end
  return groups, { draw = drawOrder, colour = colourOrder, routes = {}, walks = {} }
end
Marks.dungeonPlaces = dungeonPlaces

function dungeonModel(zone, env, opts, model, on, cap, open)
  local dg = opts.dungeon
  local quests = isTable(dg.quests) and dg.quests or {}
  model.dungeon, model.map = true, nil
  model.colours, model.kinds, model.routes = {}, {}, {}
  local idx = rowIndex(zone, env)
  local log = heldOf(env) or {}
  -- 1. the people: a quest not in the log at its giver, a quest in the log at the person it is handed to
  local ids = {}
  for id in pairs(quests) do if type(id) == "number" and idx[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  local at, order = {}, {}
  for _, id in ipairs(ids) do
    local m = idx[id].mark
    local role = log[id] ~= nil and "turnin" or "giver"
    local kept, low = keep(id, m, on, env, open)
    for _, e in ipairs(quests[id]) do
      if e.role == role and isTable(e.spots) then
        for _, s in ipairs(e.spots) do
          if onMap(s.x, s.y) then
            if low then model.hiddenLow[id] = true end
            local key = "dq:" .. tostring(e.key) .. ":" .. string.format("%.2f,%.2f", s.x, s.y)
            local g = at[key]
            if not g then
              g = { key = key, keys = { key }, x = s.x, y = s.y, name = e.name, givers = { e.name }, ids = {}, count = 0,
                    hidden = 0, idx = idx, dungeon = true, unseen = true, floorUnsure = s.floorUnsure or nil,
                    floors = s.floors, thing = e.key, rank = -math.huge }
              at[key] = g
              order[#order + 1] = g
            end
            if kept then
              g.ids[#g.ids + 1] = id
              g.count = #g.ids
              local rank = isTable(m) and tonumber(m.rank) or 0
              if rank > g.rank or g.mark == nil then
                g.rank, g.mark, g.colour, g.need = rank, isTable(m) and m.mark or "take", isTable(m) and m.colour or nil,
                  isTable(m) and m.need or nil
              end
            else
              g.hidden = g.hidden + 1
            end
          end
        end
      end
    end
  end
  local givers = {}
  for _, g in ipairs(order) do if g.count > 0 then givers[#givers + 1] = g end end
  -- the least useful first, as View.markers lists them (the most useful is drawn last, on top; a cap drops the first)
  for i, g in ipairs(givers) do g.seq = i end
  table.sort(givers, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.seq < b.seq
  end)
  if #givers > cap then
    local keptG = {}
    for i = #givers - cap + 1, #givers do keptG[#keptG + 1] = givers[i] end
    givers, model.cut = keptG, true
  end
  model.givers = givers
  -- 2. where the held quests' objectives are
  if on.spots and heldOf(env) then
    local groups, pl = dungeonPlaces(env, dg, opts.order, open)
    model.colours = colours(pl, groups, env)
    local n = #model.givers
    for _, id in ipairs(pl.draw) do
      if n + #model.spots >= cap then model.cut = true break end
      local colour = model.colours[id]
      for _, group in ipairs(groups[id] or {}) do
        for _, p in ipairs(group) do
          if n + #model.spots >= cap then model.cut = true break end
          p.colour = colour
          model.spots[#model.spots + 1] = p
          model.kinds[p.kind] = (model.kinds[p.kind] or 0) + 1
        end
      end
    end
  end
  remember(zone, env, model, { dungeon = dg, spots = on.spots == true, order = opts.order, open = open })
  return model
end

function Marks.bossQuests(zone, env, opts)
  env = isTable(env) and env or {}
  opts = isTable(opts) and opts or {}
  local out = {}
  local ties = opts.ties
  if not (zone and isTable(ties)) then return out end
  local on = isTable(opts.layers) and opts.layers or Marks.defaults("game")
  local open = opts.open
  local idx = rowIndex(zone, env)
  local log = heldOf(env) or {}
  local ids = {}
  for id in pairs(ties) do if type(id) == "number" and idx[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local m = idx[id].mark
    local show
    if log[id] ~= nil then
      show = log[id] ~= "ready" and on.spots == true and shows(id, env, open)
    else
      show = keep(id, m, on, env, open)
    end
    if show then
      for _, enc in ipairs(isTable(ties[id]) and ties[id] or {}) do
        local l = out[enc]
        if not l then l = {} out[enc] = l end
        l[#l + 1] = { id = id, name = idx[id].name or taggedName(id, env), held = log[id] ~= nil or nil }
      end
    end
  end
  return out
end

local function envVersion()
  if not isFn(NS.envVersion) then return nil end
  local ok, v = pcall(NS.envVersion)
  if ok and v ~= nil then return v end
  return nil
end

local memo = {}                  -- zone key -> { env, ver, colours, how }
function remember(zone, env, model, how)
  if not zone then return end
  memo[zone] = { env = env, ver = envVersion(), colours = model.colours, how = how }
end
Marks.forget = function() memo = {} end

local function rgb(c)
  if not isTable(c) then return nil end
  return { c[1], c[2], c[3], r = c[1], g = c[2], b = c[3] }
end

function Marks.colourOf(questId, env, zoneKey)
  if type(questId) ~= "number" or not zoneKey then return nil end
  env = isTable(env) and env or {}
  local m = memo[zoneKey]
  local ver = envVersion()
  if m and m.env == env and m.ver == ver then return rgb(m.colours[questId]) end
  -- not built for this env yet: the same work as Marks.build's, with what the last build of this zone used (the
  -- spots layer, the open quest, the log's order), else the defaults
  local how = m and m.how or {}
  local map = how.map or zoneMap(zoneKey, env)
  local out = {}
  if isTable(how.dungeon) then
    if how.spots ~= false and heldOf(env) then
      local groups, ids = dungeonPlaces(env, how.dungeon, how.order, how.open)
      out = colours(ids, groups, env)
    end
  elseif (how.spots ~= false) and map and (heldOf(env) or type(how.open) == "number") then
    local groups, ids = placesOf(env, map, how.order, how.open)
    out = colours(ids, groups, env)
  end
  memo[zoneKey] = { env = env, ver = ver, colours = out, how = how }
  return rgb(out[questId])
end

---------------------------------------------------------------------------------------------------------------
-- Neighbouring zones (owner, 2026-12-14: "Can we have all zones show somehow so its easier to see objectives that are
-- right across the border technically in another zone"). NOT SEEN IN GAME. notes/neighbours.md.
-- A zone's picture also shows the edges of the zones around it. Every mark a neighbouring zone's map would draw (the
-- same readers as Marks.build: layers, tracked rule, open quest) whose place falls inside the picture shown is put on
-- it too.
--   The rectangles: DB.mapWorld(map, x, y) / DB.worldMap(map, instance, north, west) (KoboldDB.mapWorld / worldMap:
--   the client's UiMapAssignment rectangles, KoboldDB/DataFlight.lua's flightMaps; PLAN.md: the formula reproduces
--   all 74 flight point positions the game gave). Nothing is placed by hand.
--   Marks.toMap(fromMap, x, y, toMap) -> x, y (percent; may be off 0..100) | nil (no rectangle, another world)
--   Marks.rect(map) -> { inst, north0, west0, north1, west1 } | nil   the map's picture in world yards (memo)
--   Marks.outdoor(map) -> bool   an outdoor map: one the client gives map reveal pieces (NS.DataMaps, the shipped
--     reveal table: the client's UiMap "show overlays" flag; the six capitals, the continents, Darkspear Islands and
--     the instances have none), and not in Marks.NEAR_NOT. A city or an indoor map is never a source of neighbours'
--     marks and has no neighbours itself (an underground city's people would be drawn in the open). Without the
--     reveal table nothing is told apart: no neighbours at all
--   Marks.NEAR_NOT   maps the data cannot tell from an outdoor zone that the owner ruled out (2026-12-14): Shen'dralas,
--     a map lying whole inside The Barrens' picture; its client rows (UiMap flags 2, AreaTable flags 0x40) are an
--     outdoor zone's. A hand-made list of one, because the data has nothing to tell it by
--   Marks.neighbours(map, env) -> { { zone, map, name, clip = { x0, y0, x1, y1 } }, ... }   every outdoor zone of the
--     same world whose map's rectangle overlaps this map's (an area, not an edge), not one whose rectangle holds this
--     whole map; none for a map that is not outdoor. clip = this map's picture in that zone's map units, cut to
--     0..100. In zone key order. Memo per map (the shipped data does not change)
--   Marks.nearJob(zone, env, opts) -> job   opts = Marks.build's (map = the map shown, layers, merge, open, order) +
--     shown = the shown map's own model (for its colours, its count against Marks.CAP, and not drawing a thing twice)
--     The work is READ once per shown map and neighbour for the session (Marks.forgetNear): a neighbour's people
--     (View.markers + its rows, for the part inside the picture) and each held quest's spots there, each kept while
--     what it was read from did not move (nearSig: the character's state without the tracked set, the map's order
--     and where the character stands; a quest's own objectives for its spots). A Track click or the open quest
--     changing reads nothing again: the last step only filters again (layers, the tracked rule) and places.
--     job.step() -> more   one slice: a neighbour's people read (its zone's rows: View's own unit, never cut), or
--       held quests' spots until Marks.NEAR_BUDGET work units are spent, or the last step (filter, rank, cap, place)
--     job.done, job.givers, job.spots (marks as Marks.build's, x, y on the map shown, near = { zone, name, map, x, y }),
--     job.cut, job.cutRanks ({ rank ... } of the marks cut), job.steps, job.checks (work units: rows built,
--     markers read, targets calls, spawn points read, marks looked at), job.most (the most in one step), job.list
--     (the neighbours), job.reads ({ people = n, quests = n } read this job: 0 when all came from the session's),
--     job.stepLog ({ kind = "people" | "spots" | "finish", used, reads } a step), job.tasks (reads to do at the start),
--     job.perZone ({ [neighbour zone] = work units read for it }: what one step did before the reads were sliced)
--   The cap ranks every neighbour's marks together (owner, 2026-12-14): 1 objective spots of held quests (the open
--     quest's first), 2 hand-ins of held quests (a giver mark "turnin" / "progress"), 3 givers of quests the player
--     can take now ("take"), 4 the rest (not yet, done, might be for you); inside a rank the nearer to the shown
--     zone first (the distance from the middle of the shown picture: the zone's own border is not in the data).
--     Marks.NEAR_CAP at most, never past Marks.CAP with the shown map's own.
--   Nothing drawn twice: a person (its giver key) or a spot (its quest and thing) landing within Marks.SPREAD * 2
--     (people) or Marks.SPREAD (spots) of one already drawn, the shown map's own or another neighbour's
---------------------------------------------------------------------------------------------------------------
Marks.NEAR_CAP = 60
Marks.NEAR_BUDGET = 400          -- work units a spots step spends at most (the first read of a slice always runs)
Marks.NEAR_WORD = "In "
Marks.NEAR_NOT = { [2652] = "Shen'dralas" }
Marks.NEAR_RANKS = { "objective spots of held quests", "hand-ins of held quests", "givers of quests you can take",
  "the rest (not yet, done, might be for you)" }

local rectMemo = {}
function Marks.rect(map)
  if type(map) ~= "number" then return nil end
  local hit = rectMemo[map]
  if hit ~= nil then return hit or nil end
  local d = NS.DB
  rectMemo[map] = false
  if not (isTable(d) and isFn(d.mapWorld)) then return nil end
  local ok1, i1, n1, w1 = pcall(d.mapWorld, map, 0, 0)
  local ok2, i2, n2, w2 = pcall(d.mapWorld, map, 100, 100)
  if not (ok1 and ok2 and type(i1) == "number" and i1 == i2 and type(n1) == "number" and type(w1) == "number"
    and type(n2) == "number" and type(w2) == "number") or n1 == n2 or w1 == w2 then return nil end
  local r = { i1, n1, w1, n2, w2 }
  rectMemo[map] = r
  return r
end

function Marks.toMap(from, x, y, to)
  local d = NS.DB
  if not (isTable(d) and isFn(d.mapWorld) and isFn(d.worldMap)) or type(x) ~= "number" or type(y) ~= "number" then
    return nil
  end
  if from == to then return x, y end
  local ok, i, n, w = pcall(d.mapWorld, from, x, y)
  if not (ok and i and n and w) then return nil end
  local ok2, x2, y2 = pcall(d.worldMap, to, i, n, w)
  x2, y2 = ok2 and tonumber(x2) or nil, ok2 and tonumber(y2) or nil
  if not (x2 and y2) then return nil end
  return x2, y2
end
local toMap = Marks.toMap

function Marks.outdoor(map)
  if type(map) ~= "number" or Marks.NEAR_NOT[map] then return false end
  local t = NS.DataMaps
  return isTable(t) and isTable(t[map]) and #t[map] > 0 or false
end
local outdoor = Marks.outdoor

local nearMemo = {}
local rawMemo, rawOrder = {}, {}  -- [shown map] = { [neighbour zone] = { people = { key, list, idx }, spots = { [id] = { key, groups } } } }
Marks.NEAR_KEEP_MAPS = 4          -- shown maps whose reads are kept for the session (the oldest goes first)
Marks.forgetNeighbours = function() nearMemo = {} rectMemo = {} end
Marks.forgetNear = function() rawMemo, rawOrder = {}, {} end
function Marks.neighbours(map, env)
  if type(map) ~= "number" then return {} end
  if nearMemo[map] then return nearMemo[map] end
  local out = {}
  local d = NS.DB
  local me = Marks.rect(map)
  if not (me and isTable(d) and isFn(d.zones) and isFn(d.zone)) then return out end
  if not outdoor(map) then nearMemo[map] = out return out end     -- a city, a continent, an indoor map: none
  local side = isTable(env) and env.side or nil
  -- north grows up, west grows left: a rectangle's top is its larger north, its left its larger west
  local mT, mB = math.max(me[2], me[4]), math.min(me[2], me[4])
  local mL, mR = math.max(me[3], me[5]), math.min(me[3], me[5])
  local okZ, keys = pcall(d.zones)
  local seenMap = { [map] = true }
  for _, key in ipairs(okZ and isTable(keys) and keys or {}) do
    local ok, z = pcall(d.zone, key, side)
    local m = ok and isTable(z) and tonumber(z.map) or nil
    local r = m and not seenMap[m] and z.kind == "zone" and outdoor(m) and Marks.rect(m) or nil
    if r and r[1] == me[1] then
      local T, B = math.max(r[2], r[4]), math.min(r[2], r[4])
      local L, R = math.max(r[3], r[5]), math.min(r[3], r[5])
      local overlaps = math.min(mT, T) > math.max(mB, B) and math.min(mL, L) > math.max(mR, R)
      -- not one that holds the whole map shown (its ground is not this picture's); one the map shown holds is kept
      -- (Mulgore on The Barrens' picture)
      local holds = T >= mT and B <= mB and L >= mL and R <= mR
      if overlaps and not holds then
        seenMap[m] = true
        local ax, ay = toMap(map, 0, 0, m)
        local bx, by = toMap(map, 100, 100, m)
        if ax and bx then
          local clip = { math.max(0, math.min(ax, bx)), math.max(0, math.min(ay, by)),
                         math.min(100, math.max(ax, bx)), math.min(100, math.max(ay, by)) }
          if clip[3] > clip[1] and clip[4] > clip[2] then
            out[#out + 1] = { zone = key, map = m, name = z.name or key, clip = clip }
          end
        end
      end
    end
  end
  nearMemo[map] = out
  return out
end

-- What a neighbour's reads depend on, as one string: the character's state WITHOUT the tracked set (a Track click
-- reads nothing again), the log's order, where the character stands, and the functions (new each env). Tables are
-- read two levels deep (the reputation's factions), so an env made again with the same contents gives the same string.
local SIG_SKIP = { tracked = true, trackSrc = true, logOrder = true, map = true, logInfo = true, logPartial = true }
local function digest(v, depth)
  local tv = type(v)
  if tv == "table" then
    if depth >= 2 then return "{}" end
    local ks = {}
    for k in pairs(v) do ks[#ks + 1] = k end
    table.sort(ks, function(a, b)
      local ta, tb = type(a), type(b)
      if ta ~= tb then return ta < tb end
      if ta == "number" or ta == "string" then return a < b end
      return false
    end)
    local parts = {}
    for _, k in ipairs(ks) do
      local x = v[k]
      if type(x) ~= "function" then parts[#parts + 1] = tostring(k) .. "=" .. digest(x, depth + 1) end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  if tv == "function" or tv == "userdata" or tv == "thread" then return "" end
  return tostring(v)
end
function Marks.nearSig(env)
  if not isTable(env) then return "" end
  local ks = {}
  for k, v in pairs(env) do if type(k) == "string" and not SIG_SKIP[k] and type(v) ~= "function" then ks[#ks + 1] = k end end
  table.sort(ks)
  local parts = {}
  for _, k in ipairs(ks) do parts[#parts + 1] = k .. ":" .. digest(env[k], 0) end
  return table.concat(parts, ";")
end
-- a held quest's spots depend on its objectives as the game counts them (a finished one has none)
local function questSig(id, q, env)
  local parts = { tostring(heldOf(env) and heldOf(env)[id]) }
  for _, o in ipairs(objectivesOf(q, env)) do
    parts[#parts + 1] = tostring(o.id) .. "/" .. tostring(o.done) .. "/" .. tostring(o.text)
  end
  return table.concat(parts, "|")
end

local function near2(a, x, y) local dx, dy = a.x - x, a.y - y return dx * dx + dy * dy end

-- the rank of a giver across the border (the cap's order)
local function giverRank(g)
  local m = g.mark
  if m == "turnin" or m == "progress" then return 2 end
  if m == "take" and g.unsure ~= true then return 3 end
  return 4
end
Marks.giverRank = giverRank

function Marks.nearJob(zone, env, opts)
  env = isTable(env) and env or {}
  opts = isTable(opts) and opts or {}
  local map = opts.map or zoneMap(zone, env)
  local shown = isTable(opts.shown) and opts.shown or { givers = {}, spots = {}, colours = {} }
  if not isTable(shown.colours) then shown.colours = {} end
  local on = isTable(opts.layers) and opts.layers or Marks.defaults("game")
  local open = opts.open
  local list = {}
  for _, nb in ipairs(Marks.neighbours(map, env)) do if nb.zone ~= zone then list[#list + 1] = nb end end
  local job = { zone = zone, map = map, list = list, givers = {}, spots = {}, cut = 0, cutRanks = {}, steps = 0,
    checks = 0, most = 0, done = false, added = {}, reads = { people = 0, quests = 0 }, stepLog = {},
    perZone = {}, hiddenLow = {} }
  local me = Marks.rect(map)
  -- the session's reads for this shown map
  local mine = rawMemo[map]
  if not mine then
    mine = {}
    rawMemo[map] = mine
    rawOrder[#rawOrder + 1] = map
    while #rawOrder > Marks.NEAR_KEEP_MAPS do rawMemo[table.remove(rawOrder, 1)] = nil end
  end
  local sig = Marks.nearSig(env)
  -- the held quests whose spots are read (every held quest not ready, tracked or not: the tracked rule filters later)
  local held = {}
  local log = heldOf(env) or {}
  for _, id in ipairs((heldOrder(env, opts.order, nil))) do
    if log[id] ~= "ready" then
      local q = questOf(id, env)
      if q then held[#held + 1] = { id = id, q = q, sig = questSig(id, q, env) } end
    end
  end
  -- what is still to read: tasks in order (a neighbour's people, then its quests' spots)
  local tasks = {}
  for _, nb in ipairs(list) do
    local raw = mine[nb.zone]
    if not raw then raw = { spots = {} } mine[nb.zone] = raw end
    nb.raw = raw
    local r = Marks.rect(nb.map)
    local merge = tonumber(opts.merge)
    if merge and me and r and r[3] ~= r[5] then merge = merge * math.abs((me[3] - me[5]) / (r[3] - r[5])) end
    local pkey = sig .. "#" .. string.format("%.3f", merge or -1) .. "#" .. tostring(on.unsure == true)
    nb.merge, nb.pkey = merge, pkey
    if not (raw.people and raw.people.key == pkey) then tasks[#tasks + 1] = { nb = nb, kind = "people" } end
    if on.spots then
      for _, h in ipairs(held) do
        local s = raw.spots[h.id]
        if not (s and s.key == h.sig) then tasks[#tasks + 1] = { nb = nb, kind = "spots", h = h } end
      end
    end
  end
  local at = 0
  local function readPeople(nb)
    local V = NS.View
    local out = { key = nb.pkey, list = {}, idx = {}, people = false }
    local n = 0
    if isTable(V) and isFn(V.markers) then
      local okM, l = pcall(V.markers, nb.zone, env, { merge = nb.merge, unsure = on.unsure == true })
      local c = nb.clip
      for _, mk in ipairs(okM and isTable(l) and l or {}) do
        n = n + 1
        if type(mk.x) == "number" and type(mk.y) == "number" and mk.x >= c[1] and mk.x <= c[3] and mk.y >= c[2]
          and mk.y <= c[4] then out.list[#out.list + 1] = mk end
      end
    end
    out.idx = rowIndex(nb.zone, env)
    for _ in pairs(out.idx) do n = n + 1 end          -- the rows built for the zone: View's work, counted
    nb.raw.people = out
    job.reads.people = job.reads.people + 1
    return n
  end
  local function readSpots(nb, h)
    local tally = { n = 0 }
    local groups = spotsOf(h.id, h.q, env, nb.map, nil, nb.clip, tally)
    nb.raw.spots[h.id] = { key = h.sig, groups = groups }
    job.reads.quests = job.reads.quests + 1
    return tally.n
  end
  -- the last step: filter by the layers and the tracked rule, place, leave out what is drawn already, rank, cap
  local function finish()
    local n = 0
    local cx, cy = 50, 50
    local cand = {}
    local keptG, keptS = {}, {}
    for _, g in ipairs(shown.givers or {}) do keptG[#keptG + 1] = g end
    for _, s in ipairs(shown.spots or {}) do keptS[#keptS + 1] = s end
    local twiceG = (Marks.SPREAD * 2) ^ 2
    local function samePerson(g, x, y)
      local mine2 = {}
      for _, k in ipairs(isTable(g.keys) and g.keys or { g.key }) do if k ~= nil then mine2[k] = true end end
      for _, o in ipairs(keptG) do
        if near2(o, x, y) < twiceG then
          for _, k in ipairs(isTable(o.keys) and o.keys or { o.key }) do if mine2[k] then return true end end
        end
      end
      return false
    end
    local function sameSpot(p, x, y)
      for _, o in ipairs(keptS) do
        if o.quest == p.quest and o.name == p.name and near2(o, x, y) < Marks.SPREAD * Marks.SPREAD then return true end
      end
      return false
    end
    local drawOrder = heldOrder(env, opts.order, open)
    for _, nb in ipairs(list) do
      local raw = nb.raw
      local near = function(ox, oy) return { zone = nb.zone, name = nb.name, map = nb.map, x = ox, y = oy } end
      -- people: the same `filtered` as Marks.build (layers, tracked rule); people() asked only when needed
      local pp = raw.people
      if pp then
        -- the zone's people one by one: read once with the people (kept with them), not again on a Track click
        local function people()
          if not pp.byKey then
            pp.byKey = keyIndex(nb.zone, env, on.unsure == true)
            for _ in pairs(pp.byKey) do n = n + 1 end
          end
          return pp.byKey
        end
        for _, mk0 in ipairs(pp.list) do
          n = n + 1
          local mk = filtered(mk0, pp.idx, on, env, open, people, job.hiddenLow)
          if mk then
            local x, y = toMap(nb.map, mk.x, mk.y, map)
            if x and onMap(x, y) and not samePerson(mk, x, y) then
              local c = {}
              for k, v in pairs(mk) do c[k] = v end
              c.x, c.y, c.near = x, y, near(mk.x, mk.y)
              cand[#cand + 1] = { m = c, rank = giverRank(c), d = (x - cx) ^ 2 + (y - cy) ^ 2, giver = true }
              keptG[#keptG + 1] = c
            end
          end
        end
      end
      -- spots: the held quests that show (the tracked rule, the open quest), in drawing order
      if on.spots then
        for _, id in ipairs(drawOrder) do
          local s = raw.spots[id]
          if s and log[id] ~= "ready" and shows(id, env, open) then
            for _, group in ipairs(s.groups) do
              for _, p in ipairs(group) do
                n = n + 1
                local x, y = toMap(nb.map, p.x, p.y, map)
                if x and onMap(x, y) and not sameSpot(p, x, y) then
                  local c = {}
                  for k, v in pairs(p) do c[k] = v end
                  c.x, c.y, c.near = x, y, near(p.x, p.y)
                  cand[#cand + 1] = { m = c, rank = 1, d = (x - cx) ^ 2 + (y - cy) ^ 2, first = id == open }
                  keptS[#keptS + 1] = c
                end
              end
            end
          end
        end
      end
    end
    -- rank all of them together; the open quest's spots first in rank 1; then the nearer to the shown zone
    for i, c in ipairs(cand) do c.seq = i end
    table.sort(cand, function(a, b)
      if a.rank ~= b.rank then return a.rank < b.rank end
      if (a.first == true) ~= (b.first == true) then return a.first == true end
      if a.d ~= b.d then return a.d < b.d end
      return a.seq < b.seq
    end)
    local room = math.min(Marks.NEAR_CAP, math.max(0, Marks.CAP - #(shown.givers or {}) - #(shown.spots or {})))
    local gs = {}
    for i, c in ipairs(cand) do
      if i <= room then
        if c.giver then gs[#gs + 1] = c else job.spots[#job.spots + 1] = c.m end
      else
        job.cut = job.cut + 1
        job.cutRanks[#job.cutRanks + 1] = c.rank
      end
    end
    -- givers are drawn least useful first (the most useful last, on top), as Marks.build lists them
    for i = #gs, 1, -1 do job.givers[#job.givers + 1] = gs[i].m end
    job.keptRanks = {}
    for i = 1, math.min(room, #cand) do job.keptRanks[i] = cand[i].rank end
    -- the colours the shown map handed out; a quest with places only across the border takes the next one
    local nColours = 0
    for _ in pairs(shown.colours) do nColours = nColours + 1 end
    for _, s in ipairs(job.spots) do
      local c = shown.colours[s.quest]
      if not c then
        local P = Marks.SPOT_COLOURS
        nColours = nColours + 1
        c = P[(nColours - 1) % #P + 1]
        shown.colours[s.quest] = c          -- the shown model's own table: Marks.colourOf answers it too
        job.added[#job.added + 1] = s.quest
      end
      s.colour = c
    end
    job.done = true
    return n
  end
  function job.step()
    if job.done then return false end
    job.steps = job.steps + 1
    local used, kind, reads = 0, "finish", 0
    if at >= #tasks then
      used = finish()
    else
      -- a neighbour's people: alone in its step (its zone's rows are View's own unit); spots: to the budget
      local t = tasks[at + 1]
      kind = t.kind
      if t.kind == "people" then
        at = at + 1
        used = readPeople(t.nb)
        reads = 1
        job.perZone[t.nb.zone] = (job.perZone[t.nb.zone] or 0) + used
      else
        while at < #tasks and tasks[at + 1].kind == "spots" and (used == 0 or used < Marks.NEAR_BUDGET) do
          at = at + 1
          local u = readSpots(tasks[at].nb, tasks[at].h)
          used = used + u
          reads = reads + 1
          job.perZone[tasks[at].nb.zone] = (job.perZone[tasks[at].nb.zone] or 0) + u
        end
      end
    end
    job.stepLog[#job.stepLog + 1] = { kind = kind, used = used, reads = reads }
    job.checks = job.checks + used
    if used > job.most then job.most = used end
    return not job.done
  end
  -- every step at once (tests; a host with no way to step a frame at a time)
  function job.run(max)
    local k = 0
    while job.step() do k = k + 1 if max and k >= max then break end end
    return job
  end
  job.tasks = #tasks
  -- nothing to read (every read kept from before: a Track click, the open quest): the last step at once
  if #tasks == 0 then job.step() end
  return job
end

---------------------------------------------------------------------------------------------------------------
-- Hover lines (the same on every map; the host adds its own click hint and turns tones into colours)
---------------------------------------------------------------------------------------------------------------

-- Both sorts of hand-in are in the log. Name the state of each quest, including on a shared mark.
Marks.MARK_WORD = { take = "Can take", turnin = "Ready to turn in", progress = "In progress", lock = "Not yet",
  done = "Done", never = "Not for you" }
local function markWord(m)
  if isTable(m) and m.unsure == true then return "Might be for you" end
  return isTable(m) and (Marks.MARK_WORD[m.mark] or tostring(m.mark)) or "Can take"
end
Marks.markWord = markWord

-- The map keeps a single badge for the group's offers while the player browses Special.
Marks.GROUP_WORDS = "%s: %d quests in Special"
Marks.GROUP_WORDS_WORLD = "%s: %d quests"
function Marks.groupOf(ids, env, zone)
  local G = NS.HubGroups
  if not (isTable(G) and isFn(G.markOf)) then return nil end
  local ok, g = pcall(G.markOf, ids, env, zone)
  return ok and isTable(g) and g or nil
end

function Marks.giverTip(d, env, hint)
  env = isTable(env) and env or {}
  local rows = { { text = table.concat(d.givers or { d.name or "?" }, ", ") } }
  -- a mark across the border (Marks.nearJob): its first line names the zone it is really in
  if isTable(d.near) then table.insert(rows, 1, { text = Marks.NEAR_WORD .. tostring(d.near.name) }) end
  local idx = d.idx or {}
  local ids = d.ids or {}
  local grp = isTable(d.group) and isTable(d.group.ids) and d.group or nil
  if grp then
    rows[#rows + 1] = { text = string.format(d.gameMap and Marks.GROUP_WORDS_WORLD or Marks.GROUP_WORDS, tostring(grp.title),
      tonumber(grp.n) or 0), tone = "yellow" }
    local rest = {}
    for _, id in ipairs(ids) do if not grp.ids[id] then rest[#rest + 1] = id end end
    ids = rest
  end
  for i, id in ipairs(ids) do
    if i > Marks.TIP_QUESTS then
      rows[#rows + 1] = { text = "+" .. (#ids - Marks.TIP_QUESTS) .. " more", tone = "dim" }
      break
    end
    local r = idx[id]
    local m = r and r.mark or nil
    local lv = r and type(r.level) == "number" and r.level > 0 and (" [" .. r.level .. "]") or ""
    local name = (r and r.name) or taggedName(id, env)
    local chain = r and r.chain and r.chain.text and ("  " .. r.chain.text) or ""
    rows[#rows + 1] = { text = markWord(m) .. ":" .. lv .. " " .. name .. chain, tone = (m and m.colour) or "yellow" }
  end
  local hidden = tonumber(d.hidden) or 0
  if hidden > 0 then
    rows[#rows + 1] = { text = "+" .. hidden .. " more of theirs not on the map (layers, tracking)",
      tone = "dim" }
  end
  if d.dungeon == true then                       -- a place inside a dungeon (P2-054): say what it rests on
    if d.floorUnsure then rows[#rows + 1] = { text = Marks.DUNGEON_FLOOR .. floorWords(d.floors) .. ".", tone = "dim" } end
  end
  if type(hint) == "string" then rows[#rows + 1] = { text = hint, tone = "dim" } end
  return rows
end

-- The objective's count NOW (seen in game 2026-12-14: the hover said 0 / 8 while the cards said 6 / 8): a kill makes
-- no new env (the log key holds no counts), so the marks model, and the count copied into a spot when it was built,
-- is kept. The hover asks the same reader the cards ask (View.objectives over env.objectives, the game's own lines)
-- at hover time; the spot's built count only when the objective is not known (tid nil).
function Marks.liveCount(d, env)
  if not (isTable(d) and d.tid ~= nil and d.quest ~= nil) then return isTable(d) and d.count or nil end
  local q = questOf(d.quest, env)
  if not q then return d.count end
  local count, done = countOf(objectivesOf(q, env), { id = d.tid, kind = d.tkind })
  return count, done
end

function Marks.spotTip(d, env)
  env = isTable(env) and env or {}
  local rows = { { text = tostring(d.name or d.target or "?") } }
  if isTable(d.near) then table.insert(rows, 1, { text = Marks.NEAR_WORD .. tostring(d.near.name) }) end
  local count = Marks.liveCount(d, env)
  rows[#rows + 1] = { text = taggedName(d.quest, env) .. (count and ("  " .. count) or ""), tone = d.colour }
  if d.target and d.target ~= d.name then rows[#rows + 1] = { text = "For: " .. tostring(d.target), tone = "dim" } end
  if d.entrance then                              -- a dungeon quest's mark at the door (Model.dungeonOf)
    rows[#rows + 1] = { text = Marks.ENTRANCE_NOTE, tone = "dim" }
    if type(d.x) == "number" and type(d.y) == "number" then
      rows[#rows + 1] = { text = string.format("%.1f, %.1f", d.x, d.y), tone = "dim" }
    end
  end
  if d.dungeon == true then
    if d.floorUnsure then rows[#rows + 1] = { text = Marks.DUNGEON_FLOOR .. floorWords(d.floors) .. ".", tone = "dim" } end
  end
  return rows
end

function Marks.ink(rows, inkFn)
  local out = {}
  for i, r in ipairs(rows or {}) do
    local c = nil
    if r.tone ~= nil and isFn(inkFn) then
      local ok, v = pcall(inkFn, r.tone)
      if ok then c = v end
    end
    out[i] = { text = r.text, colour = c }
  end
  return out
end
