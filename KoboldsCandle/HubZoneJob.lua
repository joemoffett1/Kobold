-- Kobold's Candle: a zone's items and profession lines, worked out in slices (slice S08, ticket M1-067; the note is
-- notes/hub-zone-job.md, the contract notes/hub.md "The zone job"). LOGIC ONLY: no game call, no frame, no timer of its
-- own: the caller steps the job. NOT SEEN IN GAME.
--
--   HubZoneJob.start(map) -> job { map, ready, done, total, items, all, note, profs, missing, step() -> more, cancel() }
--       map      the zone's ui map number (1413 The Barrens)
--       ready    true once every row is made (the lists are filled in place; read them only when ready)
--       done, total   creatures read of the zone's creatures (total is 0 until the zone's creature list is read)
--       items    the shelf's "item" rows as HubZoneJob.CUT cuts them (below); all = every item row, uncut
--       note     nil, or the one line under the list saying what the cut left out ("+483 world drops")
--       missing  nil, or why the items and recipes could not be read ("no data yet": a part not installed, or parts of
--                another data build); the job is then ready with what it could make (gathering nodes, trainers)
--       itemsPartial  true if optional item names, extra vendors or shared drops are unavailable (a miss is uncertain)
--       step()   one bounded slice of work; true while more is to do. A ready or cancelled job answers false
--       cancel() stops the job; it is forgotten (a new start for its zone makes a new one)
--   Two zones are kept (HubZoneJob.KEEP): a second start for the same zone answers the kept job, finished or not.
--
--   An item row, one per item however many creatures give it (job.all, ordered by quality, best first, then name):
--     { id, kind = "item", link = { kind = "item", id }, name, type, source, sell, noSale, mark,
--       quality, class, subclass, count (creatures here that drop or sell it), droppers, sellers, best (the highest
--       known rate of its drop lines here, percent), world (true: a world drop, C.worldDrop), zones (sold: how many
--       zones its vendors stand in, everywhere), chance, chanceMark (one dropper only), nameKnown,
--       from = { { npc, name, how, chance, mark } } }
--     type: the client's class words ("Trade Goods, Cloth"); sell: the vendor price in copper, nil with noSale = true
--     when the game buys it for nothing. mark: "~" when every line behind the row is the original game's (not seen in
--     WoW Forever), else the best of C / F / G. source: "drops from 31 creatures here; ~ sold by Mavren": "~ " before
--     each part whose every line is the original game's; a rate when one creature drops it ("(0.25%)", "(under 0.01%)").
--     Also on every item row (the Items tab's, 2026-12-14): quest (true: class 12, or it binds as a quest item, or it
--     starts a quest), bonding, buy, buyCount (the vendor's price in copper and for how many; the Items part's), icon
--     (the Items part's file number; the drawing asks the game instead), and on a "sell" line of `from`: stock, limited.
--     And startsQuest (true: the item starts a quest), slot, itemLevel, reqLevel (the Items part's; the Items tab tells
--     same-named rows apart with them). A world drop also has worldLevel (the Compendium part's level of it) and worldUp (true: that level and above).
--   job.tab  the Items tab's part (HubTabItemsData.lua: its categories, what it leaves out, the counts, each category's
--     rows in order), made inside this job's own steps: every row is handed to HubTabItemsData.add as it is made (in the
--     row slices), then HubTabItemsData.step orders one slice a step (phase "tab") before the last step. nil when that
--     file is not loaded or its part failed (job.tabFailed says why; the job and its profession lines go on).
--   A vendor row (cut "D" only): one row a vendor of the zone, in place of the goods it sells:
--     { id = npc, kind = "creature", vendor = true, link = { kind = "creature", id = npc }, name, type (its title, else
--       "Vendor"), source ("sells 81 things"; "~ " first when every line is the original game's), goods, mark,
--       sell = nil }
--   The cuts (HubZoneJob.cut(job, how) -> rows, note; HubZoneJob.CUT is the one used for job.items, the owner's choice):
--     "all"  every row;  "A" common or better, a drop kept at 1 % or more, every sold item kept;
--     "B"    A less goods sold in five zones or more;  "C" common or better, no world drop, a drop at 5 % or more or
--            sold in fewer than three zones;  "D" drops here only (common or better, no world drop, 5 % or more), then
--            one row a vendor, the world drops as the note line. A drop of unknown rate is in "all" only.
--   profs: the shelf's "prof" rows, ordered by profession name, then Trainer, Recipe sold, Recipe that drops, node,
--   then level, then name:
--     recipe { id = recipe item, kind = "recipe", link = { kind = "item", id }, prof, profId, what = "Recipe sold" |
--              "Recipe that drops", name (the recipe item's), level (the skill the recipe item asks), levelText, spell,
--              mark (of that line's givers), from, count, owned, tone }
--     node   { id = object, kind = "node", link = { kind = "profession", id = profId, variant = "nodes@<map>" }, prof,
--              profId, what = "Herb node" | "Ore node", name, level (the skill the node needs), levelMark ("~": the
--              original game's lock), levelText ("~ 150"), count, from, tone }
--     trainer { id = npc, kind = "creature", link = { kind = "creature", id }, prof, profId, what = "Trainer", name,
--              level = nil, recipes (how many of its lessons are known), upTo (the highest skill it asks),
--              from (its nearest named place; nil when none is known: draw "no data yet"), tone }
--   owned, tone and have are nil ("no data yet") until HubZoneJob.apply(job, env): have = the env's skill in the line's
--   profession (env.skill, env.skillAll: Game.lua's); tone "red" when the profession is lacking (every kind of line) or
--   its skill is under the line's level (recipe and node); owned from env.recipeKnown(spell) -> true | false when such a
--   function exists. No env answers recipeKnown today: whether the game tells an addon the recipes known while the
--   profession window is shut is NOT ESTABLISHED (the spec, part 5 line 17). Never guessed.
--
--   HubZoneJob.apply(job, env)  owned / tone / have on the job's prof rows from the env (in place)
--   HubZoneJob.SLICE, ROW_SLICE, FDB_SLICE    the most work of one step (creatures, rows, recipe items)
--   HubZoneJob.setClock(fn)     fn() -> milliseconds; a step also stops after HubZoneJob.SLICE_MS (one creature or row at
--                               least). Without a call the clock is SearchView's (SV.realClock: the game's
--                               debugprofilestop, read there); setClock(false): no clock, the counts alone
--   HubZoneJob.peek(map) -> the kept job of that zone or nil (never starts one)
--   HubZoneJob.kept() -> how many jobs are kept;  HubZoneJob.reset() forgets them (tests)
--
-- What is read, and only through the readers the Compendium's pages use, so that nothing left out of WoW Forever can
-- appear (a closed raid's creature or item, junk, a hidden person):
--   the zone's creatures: WikiPlaceData's PD.scan(map) (the Monsters / NPCs tabs and the zone page; hidden creatures
--     are not in it); what each drops: the Compendium part's dropsBy("kill" | "skin" | "pick", npc), what each sells:
--     its sellsBy(npc), plus the Crafts part's forever-db recipe vendor lines as WikiData.foreverDbSells reads them;
--     every item passed through WikiData.hidden("item") as the creature page does (WD.dropHidden)
--   recipes: the Crafts part's recipeItem (an item a creature here drops or sells that teaches a recipe); the
--     profession is the recipe's own (crafts.recipe[spell], as WikiProfData reads it), the line left out when
--     WikiData.hidden says so of its spell (left-out crafts are not written into the Crafts part at all)
--   trainers: the Crafts part's teaches of a creature here, counted for a profession when it teaches one of its
--     recipes (WikiProfData's rule)
--   nodes: WikiProfData.nodePoints(prof, map) (the profession page's zone pick)
--   world drops: the Compendium part's worldDrop(item); the zones an item is sold in: the Crafts part's sellers
-- Gathering done on a corpse (mining or herb gathering filed under a spell) is not read: kills, skinning and pockets.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubZoneJob = NS.HubZoneJob or {}
NS.HubZoneJob = HubZoneJob

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local find, match, gmatch, format = string.find, string.match, string.gmatch, string.format
local sort, min, concat = table.sort, math.min, table.concat

HubZoneJob.SLICE = 8        -- creatures one step reads at most (three drop lists, a sell list, a lesson list each)
HubZoneJob.ROW_SLICE = 120  -- item rows one step makes at most (an item record's head and its vendors' zones each)
HubZoneJob.SLICE_MS = 4     -- with a clock: a step also stops once this many ms are used (one unit at least)
HubZoneJob.FDB_SLICE = 300  -- recipe items one step looks at for forever-db vendor lines (a plain find each)
HubZoneJob.KEEP = 2         -- zones kept (the one shown and the one before: going back is free)
HubZoneJob.HOWS = { { how = "kill", words = "drops from" }, { how = "skin", words = "skinned from" },
  { how = "pick", words = "pickpocketed from" } }
HubZoneJob.WHAT_ORDER = { Trainer = 1, ["Recipe sold"] = 2, ["Recipe that drops"] = 3, ["Herb node"] = 4, ["Ore node"] = 4 }
HubZoneJob.NO_DATA = "Kobold DB's Compendium data (KoboldDB_Compendium) is not installed, or its lists are of another data build"
-- How the Items list is cut (S1 of the review; the owner picks one of A, B, C, D: this is the one line that changes)
HubZoneJob.CUTS = { "all", "A", "B", "C", "D" }
HubZoneJob.CUT = "D"
HubZoneJob.FLOOR = { quality = 1, rateA = 1, rateC = 5, zonesB = 5, zonesC = 3 }

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local EMPTY = {}

-- The clock: fn() -> milliseconds. Handed in with setClock, else SearchView's SV.realClock (the game's
-- debugprofilestop, read in that file; this file calls nothing of the game's itself); setClock(false): none.
local clock
function HubZoneJob.setClock(fn)
  if fn == false then clock = false else clock = isFn(fn) and fn or nil end
end
local function now()
  local f = clock
  if f == nil then
    local SV = NS.SearchView
    f = isTable(SV) and isFn(SV.realClock) and SV.realClock or nil
  end
  if not f then return nil end
  local ok, t = pcall(f)
  return (ok and type(t) == "number") and t or nil
end
local function over(t0)
  if not t0 then return false end
  local t = now()
  return t ~= nil and t - t0 >= HubZoneJob.SLICE_MS
end

-- Kobold DB, its parts and raw tables, read at call time (never at load)
local function KDB() local k = KoboldDB return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function rawOf(section, name)
  local k = KDB()
  local r = k and isTable(k.raw) and k.raw[section] or nil
  r = isTable(r) and r[name] or nil
  return isTable(r) and r or nil
end
local function WD() return NS.WikiData end
local function hidden(kind, id)
  local W = WD()
  if isTable(W) and isFn(W.hidden) then return (W.hidden(kind, id)) and true or false end
  return false
end
local function head(s, n)
  local W = WD()
  if isTable(W) and isFn(W.head) then return W.head(s, n) end
  return EMPTY
end
local function markOf(label, n)
  local W = WD()
  if isTable(W) and isFn(W.markOf) then return W.markOf(label, n) end
  return nil
end
local function pcallOf(p, name, ...)
  local fn = p and p[name]
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, ...)
  if ok then return v end
  return nil
end
local function profName(id)
  local k = KDB()
  if k and isFn(k.skillName) then
    local ok, n = pcall(k.skillName, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return "skill " .. tostring(id)
end
local function isProf(id)
  local PD = NS.WikiProfData
  return isTable(PD) and isFn(PD.prof) and PD.prof(id) ~= nil
end
-- the profession of a recipe: its own record's first field (crafts.recipe[spell]), as WikiProfData reads it (a recipe
-- item's own skill line can differ: the First Aid manuals carry 2942, their recipes 129)
local function recipeLine(spell)
  local recipe = rawOf("crafts", "recipe")
  local rs = recipe and recipe[spell]
  return type(rs) == "string" and tonumber(match(rs, "^%[(%d+),")) or nil
end
local function placeOf(npc)
  local C = part("Compendium")
  local n = C and pcallOf(C, "nearest", "creature", npc)
  return isTable(n) and type(n.name) == "string" and n.name or nil
end
-- The same rounding as the item and creature pages.
local function pct(v)
  if NS.Wiki and NS.Wiki.pct then return NS.Wiki.pct(v) end
  if v >= 1 then return (format("%.1f", v):gsub("%.0$", "")) .. "%" end
  if v >= 0.01 then return format("%.2g", v) .. "%" end
  return "under 0.01%"
end
HubZoneJob.pct = pct
local function skillText(level)
  if not level then return nil end
  return tostring(level)
end
-- the mark of some lines: "~" when every line is the original game's, else the best of C, F, G (nil: none known)
local RANK = { C = 1, F = 2, G = 3 }
local function bestMark(lines)
  local best, tilde, any = nil, 0, 0
  for _, l in ipairs(lines) do
    any = any + 1
    if l.mark == "~" then tilde = tilde + 1
    elseif l.mark and RANK[l.mark] and (not best or RANK[l.mark] < RANK[best]) then best = l.mark end
  end
  if any > 0 and tilde == any then return "~" end
  return best
end
HubZoneJob.bestMark = bestMark

-- The words of who gives an item: "drops from Kobold Vermin (12.5%)", "~ drops from 31 creatures here"
local function whoWords(words, list, chance)
  if #list == 0 then return nil end
  local t
  if #list == 1 then
    t = words .. " " .. (list[1].name or ("creature " .. tostring(list[1].npc)))
    if chance then t = t .. " (" .. pct(chance) .. ")" end
  else
    local noun = words == "sold by" and "vendors" or "creatures"
    t = words .. " " .. tostring(#list) .. " " .. noun .. " here"
  end
  return t
end

---------------------------------------------------------------------------------------------------------------
-- The cuts (S1): job.all -> the rows shown, and the note line
---------------------------------------------------------------------------------------------------------------

local function keepA(r, F)
  return (r.quality or 0) >= F.quality and (r.sellers > 0 or (r.best ~= nil and r.best >= F.rateA))
end
local CUTS = {
  all = function(r) return true end,
  A = keepA,
  B = function(r, F)
    return (r.quality or 0) >= F.quality and ((r.best ~= nil and r.best >= F.rateA) or (r.sellers > 0 and (r.zones or 0) < F.zonesB))
  end,
  C = function(r, F)
    return (r.quality or 0) >= F.quality and not r.world
      and ((r.best ~= nil and r.best >= F.rateC) or (r.sellers > 0 and (r.zones or 0) < F.zonesC))
  end,
  D = function(r, F)
    return (r.quality or 0) >= F.quality and not r.world and r.droppers > 0 and r.best ~= nil and r.best >= F.rateC
  end,
}
-- -> rows, note
function HubZoneJob.cut(job, how)
  if not (isTable(job) and isTable(job.all)) then return {}, nil end
  how = CUTS[how] and how or "all"
  local keep, F = CUTS[how], HubZoneJob.FLOOR
  local rows, left, world = {}, 0, 0
  for _, r in ipairs(job.all) do
    if keep(r, F) then rows[#rows + 1] = r
    else
      left = left + 1
      if r.world and r.droppers > 0 then world = world + 1 end
    end
  end
  local note
  if how == "D" then
    for _, v in ipairs(job.vendors or EMPTY) do rows[#rows + 1] = v end
    if world > 0 then note = "+" .. tostring(world) .. " world drops" end
  elseif left > 0 and how ~= "all" then
    note = "+" .. tostring(left) .. " more not listed"
  end
  return rows, note
end

---------------------------------------------------------------------------------------------------------------
-- One zone's job
---------------------------------------------------------------------------------------------------------------

local kept, keptOrder = {}, {}

local function forget(map)
  kept[map] = nil
  for i, m in ipairs(keptOrder) do if m == map then table.remove(keptOrder, i) break end end
end

local function newJob(map)
  local J = { map = map, ready = false, done = 0, total = 0, items = {}, all = {}, profs = {}, steps = 0, phase = "scan" }
  local W = WD()
  J.of = isTable(W) and isFn(W.dataOf) and W.dataOf() or nil
  -- the working tables, let go when the job ends (S5)
  local acc, accOrder = {}, {}   -- [item] = { drops = { [how] = { { npc, name, chance, mark } } }, sold = { ... } }
  local seen = {}                -- "<how>:<npc>:<item>" lines already taken
  local byNpc = {}               -- the zone's creatures by id (the scan's rows)
  local trainers = {}            -- { npc, name, profId, recipes, upTo }
  local vendors, vendorOrder = {}, {}   -- [npc] = { r, lines = { { mark } } }
  local npcMap = {}              -- [npc] = the map it stands on first (the zones an item is sold in)
  local scan, C, pos, cursor, rowPos

  -- the Items tab's part (HubTabItemsData.lua, when it is loaded): each call behind a pcall, so a failure there costs
  -- that tab alone (J.tab nil, J.tabFailed the reason): the job, its item rows and its profession lines go on
  local function tabCall(name, ...)
    local T = NS.HubTabItemsData
    if J.tabFailed or not (isTable(T) and isFn(T[name])) then return nil end
    local ok, v = pcall(T[name], ...)
    if ok then return v end
    J.tabFailed, J.tab = tostring(v), nil
    if isFn(NS.caught) then pcall(NS.caught, "the Items tab's part of the zone job", v) end
    return nil
  end

  local function entry(item)
    local e = acc[item]
    if not e then
      e = { drops = {}, sold = {} }
      acc[item] = e
      accOrder[#accOrder + 1] = item
    end
    return e
  end
  local function addDrop(item, how, r, d)
    local key = how .. ":" .. r.id .. ":" .. item
    if seen[key] then return end
    seen[key] = true
    local e = entry(item)
    e.drops[how] = e.drops[how] or {}
    local l = e.drops[how]
    local chance = tonumber(d.chance)
    if NS.DB and NS.DB.dropRate then chance = NS.DB.dropRate(item, r.id, how, d) end
    l[#l + 1] = { npc = r.id, name = r.name, how = how, chance = chance, mark = markOf(d.label, d.n) }
  end
  local function addSell(item, r, label, d)
    local key = "sell:" .. r.id .. ":" .. item
    if seen[key] then return end
    seen[key] = true
    local e = entry(item)
    local line = { npc = r.id, name = r.name, how = "sell", mark = markOf(label) }
    if isTable(d) then line.stock, line.limited = tonumber(d.stock), d.limited and true or nil end
    e.sold[#e.sold + 1] = line
    local v = vendors[r.id]
    if not v then v = { r = r, lines = {} } vendors[r.id] = v vendorOrder[#vendorOrder + 1] = r.id end
    v.lines[#v.lines + 1] = line
  end

  -- a profession trainer standing here: the lessons of its that are recipes of one of the twelve professions
  local function trainerOf(r)
    local teaches = rawOf("crafts", "teaches")
    local s = teaches and teaches[r.id]
    if type(s) ~= "string" then return end
    local by = {}
    for spell, skill in gmatch(s, "%[(%d+),%d+'[^,]*,([^,]*),[^,]*,[^%]]*%]") do
      spell = tonumber(spell)
      local sl = recipeLine(spell)
      if sl and isProf(sl) and not hidden("spell", spell) then
        local t = by[sl]
        if not t then
          t = { npc = r.id, name = r.name, profId = sl, recipes = 0 }
          by[sl] = t
          trainers[#trainers + 1] = t
        end
        t.recipes = t.recipes + 1
        skill = tonumber(skill)
        if skill and (not t.upTo or skill > t.upTo) then t.upTo = skill end
      end
    end
  end

  local function readCreature(r)
    for _, h in ipairs(HubZoneJob.HOWS) do
      local list = pcallOf(C, "dropsBy", h.how, r.id)
      if h.how ~= "kill" and W and W.gatheredDrops and isTable(list) then
        list = W.gatheredDrops(r.id, h.how, list)
      end
      for _, d in ipairs(isTable(list) and list or EMPTY) do
        local item = isTable(d) and tonumber(d.item)
        if item and not hidden("item", item) then addDrop(item, h.how, r, d) end
      end
    end
    local sells = pcallOf(C, "sellsBy", r.id)
    for _, d in ipairs(isTable(sells) and sells or EMPTY) do
      local item = isTable(d) and tonumber(d.item)
      if item and not hidden("item", item) then addSell(item, r, d.label, d) end
    end
    trainerOf(r)
  end

  -- how many zones the vendors of an item stand in, everywhere (the Crafts part's sellers; each vendor's first map)
  local function zonesSold(item)
    local sellers = rawOf("crafts", "sellers")
    local s = sellers and sellers[item]
    if type(s) ~= "string" then return nil end
    local npcs, npcsH = rawOf("quests", "npcs"), rawOf("quests", "npcsH")
    local maps, n = {}, 0
    for npc in gmatch(s, "%[(%d+),") do
      npc = tonumber(npc)
      local m = npcMap[npc]
      if m == nil then
        local rs = (npcs and npcs[npc]) or (npcsH and npcsH[npc])
        m = type(rs) == "string" and tonumber(match(rs, "{(%d+):%[")) or false
        npcMap[npc] = m
      end
      if m and not maps[m] then maps[m] = true n = n + 1 end
    end
    return n
  end

  local function itemRow(item)
    local e = acc[item]
    local t = rawOf("items", "item")
    local h = head(t and t[item], 16)
    local name, quality, class, subclass, sell = h[1], tonumber(h[3]), tonumber(h[4]), tonumber(h[5]), tonumber(h[12])
    local bonding, buy, buyCount, icon, startsQuest = tonumber(h[11]), tonumber(h[13]), tonumber(h[14]), tonumber(h[15]), tonumber(h[16])
    local nameKnown = type(name) == "string" and name ~= ""
    if not nameKnown then
      local PD = NS.WikiProfData
      local v = isTable(PD) and isFn(PD.item) and PD.item(item) or nil
      if isTable(v) and v.name then name, nameKnown = v.name, true end
    end
    local WI = NS.WikiItem
    local row = { id = item, kind = "item", link = { kind = "item", id = item },
      name = nameKnown and name or ("item " .. tostring(item)), nameKnown = nameKnown,
      type = isTable(WI) and isFn(WI.kindOf) and WI.kindOf(class, subclass) or nil,
      quality = quality, class = class, subclass = subclass, from = {},
      bonding = bonding, buy = buy, buyCount = buyCount, icon = icon,
      quest = (class == 12 or bonding == 4 or startsQuest ~= nil) or nil, startsQuest = startsQuest ~= nil or nil,
      slot = tonumber(h[6]), itemLevel = tonumber(h[7]), reqLevel = tonumber(h[8]) }
    if sell == 0 then row.noSale = true elseif sell then row.sell = sell end
    local parts, givers, droppers = {}, {}, 0
    for _, hw in ipairs(HubZoneJob.HOWS) do
      local l = e.drops[hw.how]
      if l then
        sort(l, function(a, b)
          local x, y = a.chance or -1, b.chance or -1
          if x ~= y then return x > y end
          return a.npc < b.npc
        end)
        local one = #l == 1 and l[1] or nil
        if one and hw.how == "kill" and one.chance then row.chance, row.chanceMark = one.chance, one.mark end
        parts[#parts + 1] = whoWords(hw.words, l, one and one.chance)
        for _, f in ipairs(l) do
          row.from[#row.from + 1] = f
          if f.chance and (not row.best or f.chance > row.best) then row.best = f.chance end
          if not givers[f.npc] then givers[f.npc] = true droppers = droppers + 1 end
        end
      end
    end
    if #e.sold > 0 then
      sort(e.sold, function(a, b) if a.name ~= b.name then return (a.name or "") < (b.name or "") end return a.npc < b.npc end)
      parts[#parts + 1] = whoWords("sold by", e.sold)
      for _, f in ipairs(e.sold) do row.from[#row.from + 1] = f givers[f.npc] = true end
      row.zones = zonesSold(item)
    end
    local n = 0
    for _ in pairs(givers) do n = n + 1 end
    row.count, row.droppers, row.sellers = n, droppers, #e.sold
    row.source = concat(parts, "; ")
    row.mark = bestMark(row.from)
    if droppers > 0 and C then
      local wd = pcallOf(C, "worldDrop", item)
      row.world = wd ~= nil or nil
      if type(wd) == "table" then row.worldLevel, row.worldUp = tonumber(wd.level), wd.upward == 1 or nil end
    end
    return row
  end

  -- the recipe lines of an item a creature here gives: one for "sold", one for "drops"
  local function recipeRows(row)
    local ri = rawOf("crafts", "recipeItem")
    local s = ri and ri[row.id]
    if type(s) ~= "string" then return end
    local spell, rank = match(s, "^%[(%d+),[^,]*,([^,%]]*)")
    spell, rank = tonumber(spell), tonumber(rank)
    local sl = spell and recipeLine(spell)
    if not (sl and isProf(sl)) or hidden("spell", spell) then return end
    local e = acc[row.id]
    local function line(what, list)
      local from
      if #list == 1 then
        local place = placeOf(list[1].npc)
        from = (list[1].name or ("creature " .. tostring(list[1].npc))) .. (place and (", " .. place) or "")
      else
        from = tostring(#list) .. (what == "Recipe sold" and " vendors here" or " creatures here")
      end
      local mark = bestMark(list)
      J.profs[#J.profs + 1] = { id = row.id, kind = "recipe", link = { kind = "item", id = row.id }, prof = profName(sl),
        profId = sl, what = what, name = row.name, level = rank, levelText = skillText(rank), spell = spell,
        quality = row.quality, from = from, count = #list, mark = mark }
    end
    if #e.sold > 0 then line("Recipe sold", e.sold) end
    local dropped = {}
    for _, hw in ipairs(HubZoneJob.HOWS) do for _, f in ipairs(e.drops[hw.how] or EMPTY) do dropped[#dropped + 1] = f end end
    if #dropped > 0 then line("Recipe that drops", dropped) end
  end

  local function nodeRows()
    local PD = NS.WikiProfData
    if not (isTable(PD) and isFn(PD.nodePoints)) then return end
    for _, p in ipairs(PD.PROFS or EMPTY) do
      if p.node then
        local ok, list = pcall(PD.nodePoints, p.id, map)
        for _, n in ipairs(ok and isTable(list) and list or EMPTY) do
          local mark = n.skill and (n.skillMark or "~") or nil
          J.profs[#J.profs + 1] = { id = n.object, kind = "node",
            link = { kind = "profession", id = p.id, variant = "nodes@" .. tostring(map) }, prof = profName(p.id),
            profId = p.id, what = p.node == "herb" and "Herb node" or "Ore node",
            name = n.name or ("object " .. tostring(n.object)), level = n.skill, levelMark = mark,
            levelText = skillText(n.skill), count = n.count,
            from = n.count and (tostring(n.count) .. " in this zone") or nil }
        end
      end
    end
  end

  local function trainerRows()
    for _, t in ipairs(trainers) do
      J.profs[#J.profs + 1] = { id = t.npc, kind = "creature", link = { kind = "creature", id = t.npc },
        prof = profName(t.profId), profId = t.profId, what = "Trainer", name = t.name, recipes = t.recipes, upTo = t.upTo,
        from = placeOf(t.npc) }
    end
  end

  local function vendorRows()
    local out = {}
    for _, npc in ipairs(vendorOrder) do
      local v = vendors[npc]
      local mark = bestMark(v.lines)
      local n = #v.lines
      out[#out + 1] = { id = npc, kind = "creature", vendor = true, link = { kind = "creature", id = npc },
        name = v.r.name, type = (type(v.r.title) == "string" and v.r.title ~= "") and v.r.title or "Vendor",
        source = "sells " .. tostring(n) .. (n == 1 and " thing" or " things"),
        goods = n, mark = mark }
    end
    sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    J.vendors = out
  end

  local function finish()
    sort(J.all, function(a, b)
      local x, y = a.quality or -1, b.quality or -1
      if x ~= y then return x > y end
      if a.name ~= b.name then return a.name < b.name end
      return a.id < b.id
    end)
    local W = HubZoneJob.WHAT_ORDER
    sort(J.profs, function(a, b)
      if a.prof ~= b.prof then return a.prof < b.prof end
      local x, y = W[a.what] or 9, W[b.what] or 9
      if x ~= y then return x < y end
      local p, q = a.level or 99999, b.level or 99999
      if p ~= q then return p < q end
      if a.name ~= b.name then return (a.name or "") < (b.name or "") end
      return a.id < b.id
    end)
    J.items, J.note = HubZoneJob.cut(J, HubZoneJob.CUT)
    J.cut = HubZoneJob.CUT
    J.ready, J.done = true, J.total
    J.phase = "ready"
    -- let the working tables go (the rows keep what they show)
    acc, accOrder, seen, byNpc, trainers, vendors, vendorOrder, npcMap, scan, C = nil, nil, nil, nil, nil, nil, nil,
      nil, nil, nil
  end

  local STEP = {}
  -- the zone's creatures: one slice of WikiPlaceData's own scan (shared with the Monsters and NPCs tabs)
  STEP.scan = function()
    local PD = NS.WikiPlaceData
    if not scan or scan.cancelled then
      scan = isTable(PD) and isFn(PD.scan) and PD.scan(map) or nil
      if not scan then J.missing, J.phase = HubZoneJob.NO_DATA, "nodes" return end
    end
    if not scan.ready then scan.step() return end
    J.total = #scan.rows
    for _, r in ipairs(scan.rows) do byNpc[r.id] = r end
    C = part("Compendium")
    -- Optional sources can leave useful matches, but a miss is inconclusive without item names, recipe
    -- vendors or the shared drop lists. Keep the ordinary rows and the profession job available.
    J.itemsPartial = not (rawOf("items", "item") and rawOf("crafts", "recipeItem")
      and rawOf("crafts", "sellers") and rawOf("world", "dropsShared"))
    local current = C and isFn(C.listsCurrent) and pcallOf(C, "listsCurrent") == true
    if not current then
      -- no lists to read: the trainers alone (the Crafts part's), no items, no recipes
      J.missing = HubZoneJob.NO_DATA
      C = nil
    end
    pos = 1
    J.phase = "creatures"
  end
  STEP.creatures = function(late)
    local rows = scan.rows
    local stop = min(#rows, pos + HubZoneJob.SLICE - 1)
    local t0 = now()
    for i = pos, stop do
      local r = rows[i]
      if C then readCreature(r) else trainerOf(r) end
      if i < stop and ((late and late()) or over(t0)) then stop = i break end
    end
    pos = stop + 1
    J.done = min(J.total, stop)
    if pos > #rows then J.phase = C and "fdb" or "nodes" cursor = nil end
  end
  -- the forever-db recipe vendor lines (Crafts only; the Compendium part's sellsBy has none): WikiData.foreverDbSells'
  -- reading, turned round: each recipe item's sellers looked at once for a vendor of this zone
  STEP.fdb = function()
    local items, sellers = rawOf("crafts", "recipeItem"), rawOf("crafts", "sellers")
    if not (items and sellers) then J.phase = "rows" rowPos = 1 return end
    local k = cursor
    for _ = 1, HubZoneJob.FDB_SLICE do
      k = next(items, k)
      if k == nil then break end
      local s = sellers[k]
      if type(s) == "string" and find(s, "'f", 1, true) and not hidden("item", k) then
        for npc in gmatch(s, "%[(%d+),1'f[,%]]") do
          local r = byNpc[tonumber(npc)]
          if r then addSell(k, r, "open") end
        end
      end
    end
    cursor = k
    if k == nil then J.phase = "rows" rowPos = 1 end
  end
  STEP.rows = function(late)
    local stop = min(#accOrder, rowPos + HubZoneJob.ROW_SLICE - 1)
    local t0 = now()
    if rowPos == 1 and J.tab == nil then J.tab = tabCall("begin", J) end
    for i = rowPos, stop do
      local row = itemRow(accOrder[i])
      J.all[#J.all + 1] = row
      recipeRows(row)
      if J.tab then tabCall("add", J.tab, row) end
      if i < stop and ((late and late()) or over(t0)) then stop = i break end
    end
    rowPos = stop + 1
    if rowPos > #accOrder then J.phase = J.tab and "tab" or "nodes" end
  end
  -- the Items tab's rows put in order, one bounded slice a step (HubTabItemsData.step: whole buckets of a category
  -- and a quality, HubTabItemsData.SORT_SLICE rows at most unless one bucket alone is larger)
  STEP.tab = function()
    if not (J.tab and tabCall("step", J.tab)) then J.phase = "nodes" end
  end
  STEP.nodes = function()
    trainerRows()
    nodeRows()
    vendorRows()
    finish()
  end

  -- Search may already have spent part of its slice before borrowing this job.
  function J.step(late)
    if J.ready or J.cancelled then return false end
    J.steps = J.steps + 1
    STEP[J.phase](isFn(late) and late or nil)
    return not J.ready
  end
  function J.cancel()
    if J.cancelled then return end
    J.cancelled = true
    if kept[map] == J then forget(map) end
  end
  return J
end

function HubZoneJob.start(map)
  map = tonumber(map)
  if not map then
    return { ready = true, done = 0, total = 0, items = {}, all = {}, profs = {}, steps = 0,
      step = function() return false end, cancel = function() end }
  end
  local J = kept[map]
  local W = WD()
  if J and (J.cancelled or (isTable(W) and isFn(W.stale) and W.stale(J))) then forget(map) J = nil end
  if J then
    forget(map)
    keptOrder[#keptOrder + 1] = map
    kept[map] = J
    return J
  end
  J = newJob(map)
  kept[map] = J
  keptOrder[#keptOrder + 1] = map
  while #keptOrder > HubZoneJob.KEEP do
    local old = table.remove(keptOrder, 1)
    local O = kept[old]
    kept[old] = nil
    if O and not O.ready then O.cancelled = true end
  end
  return J
end

-- owned, tone and have of the prof rows from the env: have = env.skill[profession] (0 when env.skillAll says every
-- profession is listed and this one is not); tone "red" when it is 0 (every kind of line: the spec reds the
-- profession you lack) or under the line's level (recipe and node lines); owned from env.recipeKnown(spell) only
function HubZoneJob.apply(job, env)
  if not (isTable(job) and isTable(job.profs)) then return job end
  local skill = isTable(env) and isTable(env.skill) and env.skill or nil
  local knows = isTable(env) and isFn(env.recipeKnown) and env.recipeKnown or nil
  for _, r in ipairs(job.profs) do
    r.tone, r.owned, r.have = nil, nil, nil
    if skill then
      local rank = tonumber(skill[r.profId])
      if rank == nil and env.skillAll ~= false then rank = 0 end
      r.have = rank
      if rank and (rank <= 0 or (r.kind ~= "creature" and r.level and rank < r.level)) then r.tone = "red" end
    end
    if knows and r.kind == "recipe" and r.spell then
      local ok, v = pcall(knows, r.spell)
      if ok and (v == true or v == false) then r.owned = v end
    end
  end
  return job
end

-- the kept job of a zone, or nil; never starts one (the Items tab's label asks it on every repaint, shown or not)
function HubZoneJob.peek(map)
  local J = kept[tonumber(map) or false]
  if J and J.cancelled then return nil end
  return J
end
function HubZoneJob.kept() return #keptOrder end
function HubZoneJob.reset()
  for _, J in pairs(kept) do if not J.ready then J.cancelled = true end end
  kept, keptOrder = {}, {}
end

return HubZoneJob
