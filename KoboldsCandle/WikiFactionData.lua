-- Kobold's Candle: the reputation facts for the Compendium's faction pages (ticket M1-047, notes/wiki-faction.md).
-- LOGIC ONLY: no game call, no frame. It reads Kobold DB's parts through their readers and raw tables; the
-- character's own standing comes in through the env (NS.env: Game.lua reads the game's reputation calls, type()-checked
-- and pcall-wrapped) and is only worded here.
--
--   FD.faction(id) -> the Compendium part's record { id, name, description, parent, side, shown, start } | nil
--   FD.name(id) -> the faction's English name (the part's, else the core's KoboldDB.faction) | nil
--   FD.ids() -> every faction id the part has, ascending ({} without the part);  FD.hasPart() -> bool
--   FD.listed(all) -> the factions a list shows: the game's reputation list (shown), or every row with all; never a
--                     left-out or junk one (Wiki.hidden "faction")
--   FD.GROUPS, FD.groupOf(f, L), FD.groupName(g), FD.group(key), FD.children(L, id)   the prototype's groups
--   FD.word(v) -> "Honored";  FD.progress(v) -> { standing, within, cap }  (the game's scale)
--   FD.startFor(f, race, class) -> { base, max } | nil;  FD.byRace(f, class) -> { { text, { race names } } } | nil
--   FD.mine(fid, env) -> { standing, value, within, cap } | nil   the character's own (env.rep, the game's answer)
--   FD.work() -> the index's work for Wiki.wait (built in slices, once; kept while reputation pages are visited)
--   FD.index() -> the index when built, else nil: { quests = { [fid] = rows }, items = { [fid] = rows }, titled }
--   FD.questRows(fid) -> rows, left (quests marked "not in the game yet" left out);  FD.itemRows(fid);
--   FD.vendorRows(fid)
--   FD.free()      let the index go (the page kind calls it a while after the player leaves the section)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local FD = NS.WikiFactionData or {}
NS.WikiFactionData = FD

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local find, sub, min = string.find, string.sub, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function hidden(kind, id, e)
  local Wk = W()
  return isTable(Wk) and isFn(Wk.hidden) and Wk.hidden(kind, id, e) or false
end

-- slices (LuaJIT on this machine: 5,611 quests decode in ~32 ms, 25,163 items in ~44 ms): about 1 ms each, so the
-- window's pump (WikiPage: 4 ms a frame) takes a few a frame
FD.QUEST_SLICE = 120
FD.ITEM_SLICE = 500
FD.NPC_SLICE = 4000

---------------------------------------------------------------------------------------------------------------
-- Standings: the game's words and scale (the prototype's ST and word())
---------------------------------------------------------------------------------------------------------------

local ref = KoboldDB and type(KoboldDB.reference) == "function" and KoboldDB.reference() or {}
FD.ST = ref.standing or {}
FD.EDGE = {}
local edges = ref.boundaries or {}
for i = #edges - 1, 1, -1 do
  FD.EDGE[#FD.EDGE + 1] = { FD.ST[i - 1], edges[i], edges[i + 1] - edges[i] }
end
function FD.word(v)
  v = tonumber(v)
  if not v then return nil end
  for _, e in ipairs(FD.EDGE) do if v >= e[2] then return e[1] end end
  return FD.ST[0]
end
function FD.progress(v)
  v = tonumber(v)
  if not v then return nil end
  for _, e in ipairs(FD.EDGE) do
    if v >= e[2] then return { standing = e[1], within = min(v - e[2], e[3]), cap = e[3] } end
  end
  if FD.ST[0] then return { standing = FD.ST[0], within = 0, cap = edges[2] - edges[1] } end
end
function FD.sideWord(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or "Horde and Alliance") end

---------------------------------------------------------------------------------------------------------------
-- The factions (the Compendium part's game table)
---------------------------------------------------------------------------------------------------------------

function FD.hasPart()
  local C = part("Compendium")
  return C ~= nil and isFn(C.faction)
end
function FD.faction(id)
  id = tonumber(id)
  local C = part("Compendium")
  if not (id and C and isFn(C.faction)) then return nil end
  local ok, r = pcall(C.faction, id)
  return ok and isTable(r) and r or nil
end
function FD.name(id)
  local f = FD.faction(id)
  if f and type(f.name) == "string" then return f.name end
  local k = KDB()
  if k and isFn(k.faction) then
    local ok, n = pcall(k.faction, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return nil
end
-- Merchant's Favor. The compact map list and the wiki share the same ordered fill choices.
-- Cache the catalogue only. Counts belong to one paint, never to a cached database record.
local tierNames = { "Apprentice", "Journeyman", "Expert", "Artisan" }
local catalogue
function FD.crateTiers()
  local C, I = part("Crafts"), part("Items")
  if not (C and isFn(C.crateIds) and isFn(C.crate)) then return {} end
  if catalogue and catalogue.crafts == C and catalogue.items == I then return catalogue.tiers end
  local tiers, byTier = {}, {}
  local function itemName(id)
    local item = I and isFn(I.item) and I.item(id)
    if not item and NS.DB and isFn(NS.DB.item) then item = NS.DB.item(id) end
    return item and item.name or ("Item " .. id)
  end
  for _, id in ipairs(C.crateIds()) do
    local c = C.crate(id)
    if c and c.tier and c.kind and isTable(c.options) and #c.options > 0 then
      local t = byTier[c.tier]
      if not t then
        t = { tier = c.tier, name = tierNames[c.tier] or ("Tier " .. c.tier), crates = {} }
        byTier[c.tier], tiers[#tiers + 1] = t, t
      end
      local crate = { item = id, name = c.kind, class = c.goods == 1 and "Crafted" or "Raw",
        source = c, options = {}, itemPage = I and isFn(I.item) and I.item(id) ~= nil }
      for _, option in ipairs(c.options) do
        crate.options[#crate.options + 1] = { item = option.item, name = itemName(option.item), count = option.count }
      end
      t.crates[#t.crates + 1] = crate
    end
  end
  table.sort(tiers, function(a, b) return a.tier < b.tier end)
  catalogue = { crafts = C, items = I, tiers = tiers }
  return tiers
end

-- Compare buying one full stack. Bag counts are a separate readiness check,
-- never a discount. Keep the first catalogue option on a tie.
function FD.crates(quote)
  local data = { rows = {}, byItem = {}, tiers = {}, crafted = 0 }
  local tiers = FD.crateTiers()
  for i = #tiers, 1, -1 do
    local t = tiers[i]
    data.tiers[i] = { t.name, #t.crates }
    for _, c in ipairs(t.crates) do
      local s = c.source
      local r = { name = t.name .. " " .. c.name, class = c.class, item = c.item, source = s,
        favor = s.favor, coin = s.silver, options = {}, cratePrice = quote and quote(c.item, 1) }
      local ids, labels = { c.item, s.quest, s.sealed }, {}
      for _, o in ipairs(c.options) do
        local f = { item = o.item, count = o.count, label = o.count .. " × " .. o.name, name = o.name,
          cost = quote and quote(o.item, o.count) }
        if f.cost and r.cratePrice then
          f.total = f.cost + r.cratePrice
          if r.coin then
            f.net = f.total - r.coin
            if r.favor and r.favor > 0 then f.perFavor = math.floor(f.net / r.favor + 0.5) end
          end
        end
        if f.cost and (not r.best or f.cost < r.best.cost) then
          r.best, r.cheapest, r.fillCost, r.perFavor = f, f.label, f.cost, f.perFavor
        end
        r.options[#r.options + 1], labels[#labels + 1], ids[#ids + 1] = f, f.label, f.item
      end
      r.accepted, r.searchText = table.concat(labels, " · "), table.concat(ids, " ")
      if s.goods == 1 then data.crafted = data.crafted + 1 end
      data.rows[#data.rows + 1], data.byItem[r.item] = r, r
    end
  end
  return data
end

function FD.fillRecipes(item)
  local C, out = part("Crafts"), {}
  if C and isFn(C.makes) and isFn(C.recipe) then
    for _, spell in ipairs(C.makes(item)) do
      local recipe = C.recipe(spell)
      if recipe then out[#out + 1] = recipe end
    end
  end
  return out
end

-- One completion per quest, including when two different professions can fill it.
-- Only the tier counters follow a profession filter. Searching never changes the totals.
function FD.writs(env, side, quote, profession)
  local C = part("Crafts")
  if not (C and isFn(C.writIds) and isFn(C.writ)) then return nil end
  env = env or {}
  local function counter(label)
    return { label = label, done = 0, total = 0 }
  end
  local function add(t, completed)
    t.total = t.total + 1
    -- A session-only history proves individual hand-ins, never the missing ones.
    if completed == nil then t.done = nil
    elseif completed and t.done then t.done = t.done + 1 end
  end
  local result = { rows = {}, byQuest = {}, all = counter("Completed"), professions = {}, tiers = {} }
  for i = 1, 3 do result.tiers[i] = counter(tierNames[i + 1]) end
  for _, id in ipairs(C.writIds()) do
    local w = C.writ(id)
    if w and w.quest and not result.byQuest[w.quest] and not W().hidden("quest", w.quest, env) then
      local r = { item = id, quest = w.quest, name = w.name, wants = w.wants, count = w.count,
        source = w, rank = w.rank, tier = tierNames[w.rank + 1], customer = w.customer, zone = w.zone, rep = w.rep,
        faction = side == "A" and w.faction_a or w.faction_h, professions = {}, recipes = {} }
      r.done = NS.Rules.isDone(env, w.quest)
      r.searchText = table.concat({ w.quest, id, w.wants, w.envelope }, " ")
      result.faction = r.faction
      result.byQuest[w.quest] = r
      add(result.all, r.done)
      local names = {}
      if isFn(C.makes) and isFn(C.recipe) then
        for _, spell in ipairs(C.makes(w.wants)) do
          local recipe = C.recipe(spell)
          local name = recipe and NS.WikiProfData.name(recipe.skill_line)
          if name then
            r.recipes[#r.recipes + 1] = { name = name, recipe = recipe }
            if not r.professions[name] then
              names[#names + 1], r.professions[name] = name, true
              local counts = result.professions
              counts[name] = counts[name] or counter(name)
              add(counts[name], r.done)
            end
          end
        end
      end
      table.sort(names)
      r.profession = table.concat(names, " / ")
      if #names > 1 then result.shared = true end
      if not profession or r.professions[profession] then
        add(result.tiers[r.rank], r.done)
        result.rows[#result.rows + 1] = r
      end
      if quote then
        r.writPrice, r.itemPrice = quote(id, 1), quote(w.wants, w.count)
        if r.writPrice and r.itemPrice then
          r.total = r.writPrice + r.itemPrice
          if r.rep and r.rep > 0 then r.perRep = math.floor(r.total / r.rep + 0.5) end
        end
      end
    end
  end
  table.sort(result.rows, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.profession ~= b.profession then return a.profession < b.profession end
    return a.name < b.name
  end)
  return result
end

-- Trade contacts and reputation ids are stable even without the optional Crafts
-- records. Discover deliveries from each contact's quest roles, including those
-- with no reputation or matching crate (see prototype/writs-evidence.md).
local trade = { A = { npc = 256390, faction = 2586 }, H = { npc = 256386, faction = 2587 } }

local function deliveryCrates()
  local byQuest = {}
  for _, tier in ipairs(FD.crateTiers()) do
    for _, c in ipairs(tier.crates) do
      local id = c.source.quest
      if id then
        local group = byQuest[id]
        if not group then
          group = { tier = tier.name, class = c.class, source = c.source, items = {} }
          byQuest[id] = group
        end
        group.items[#group.items + 1] = { item = c.item, name = tier.name .. " " .. c.name }
      end
    end
  end
  return byQuest
end

local function deliveryRow(q, side, crate)
  local contact = trade[side]
  local r = { quest = q.id, name = q.name, category = "Trade quests", faction = contact.faction, side = side,
    chain = q.next ~= nil or (q.preAny and q.preAny[1] ~= nil) }
  local payout = q.reward and q.reward.money
  if payout and payout > 0 then r.money = payout end
  for _, rr in ipairs(q.repReward or {}) do
    if rr[1] == contact.faction and rr[2] > 0 then r.rep = rr[2] end
  end
  if crate or q.name == "A Sealed Crate" then r.category, r.sealed = "Sealed crates", true end
  if crate then
    local s = crate.source
    r.item, r.favor, r.money, r.crates = s.sealed, s.favor, s.silver or r.money, crate.items
    r.objective = "Sealed " .. crate.tier .. " Crate · " .. (crate.class == "Crafted" and "Goods" or "Raw")
  else
    for _, obj in ipairs(q.objectives or {}) do
      if obj.kind == "item" then
        local item = NS.DB.item(obj.id, side) or NS.WikiProfData.item(obj.id)
        r.item = obj.id
        r.objective = "1 × " .. (item and item.name or "Item " .. obj.id)
        break
      end
    end
    -- The chain's NPC objectives name the contact. Its text supplies the task and count.
    if not r.objective and q.text then
      local count = q.text:match("^Complete (%d+) shipments by delivering stocked crates")
      r.objective = count and (count .. " × Stocked crates delivered")
        or q.text:match("^(Fulfill %d+ Craftsman's Writs)") or q.text
    end
  end
  r.objective = r.objective or "Objective unknown"
  local rewards = {}
  if r.rep then rewards[#rewards + 1] = "+" .. W().num(r.rep) .. " rep" end
  if q.xp and q.xp > 0 then rewards[#rewards + 1] = W().num(q.xp) .. " XP" end
  if r.favor then rewards[#rewards + 1] = r.favor .. " Favor" end
  if r.money then rewards[#rewards + 1] = W().money(r.money) end
  r.rewards = #rewards > 0 and table.concat(rewards, " · ") or "—"
  return r
end

-- a quest's hand-in NPCs; none when the record lacks them (M1-224: never indexed bare)
local function endNpcs(q)
  return type(q.ends) == "table" and type(q.ends.npc) == "table" and q.ends.npc or {}
end

function FD.delivery(q, side)
  for _, npc in ipairs(endNpcs(q)) do
    if npc == trade[side].npc then return deliveryRow(q, side, deliveryCrates()[q.id]), npc end
  end
end

function FD.deliveries(e, side)
  local hub = trade[side]
  local wd = NS.WikiData
  local cp = wd.readyMade()
  local roles
  local _, supplement = NS.Model.questVisibilityKey(e)
  if cp and isFn(cp.questsOf) and not supplement then roles = cp.questsOf("npc", hub.npc) end
  if not roles then
    local f = wd.creature(hub.npc, { side = side, env = e })
    if not f.ready then return nil, f end
    roles = f.quests or {}
  end
  local exclude, ids = {}, {}
  local C = part("Crafts")
  if C and isFn(C.writIds) and isFn(C.writ) then
    for _, item in ipairs(C.writIds()) do
      local w = C.writ(item)
      if w and w.quest then exclude[w.quest] = true end
    end
  end
  local crates = deliveryCrates()
  local person = NS.WikiQuest.people({ npc = { hub.npc } }, e)[1]
  local zone = person.spot and person.spot.zone or "Unknown"
  local result = { person = person, faction = hub.faction, rows = {}, sealed = 0 }
  for _, link in ipairs(roles) do
    local id = link.quest
    if link.role == "ends" and not exclude[id] and not hidden("quest", id, e) then
      local q = NS.DB.quest(id, side)
      if q and (not q.side or q.side == side) then
        for _, npc in ipairs(endNpcs(q)) do
          if npc == hub.npc then
            exclude[id], ids[#ids + 1] = true, id
            local r = deliveryRow(q, side, crates[id])
            r.customer, r.zone = person.name, zone
            if r.sealed then result.sealed = result.sealed + 1 end
            r.searchText = zone .. " " .. (r.item or "")
            result.rows[#result.rows + 1] = r
            break
          end
        end
      end
    end
  end
  local tags = NS.Model.distinct(ids, { side = side }, { hide = false })
  for _, r in ipairs(result.rows) do
    -- Multiple contacts on a shared quest can give a tag from the opposite side.
    if tags[r.quest] then r.name = r.name .. " (" .. r.quest .. ")" end
  end
  table.sort(result.rows, function(a, b)
    if a.sealed ~= b.sealed then return not a.sealed end
    if a.chain ~= b.chain then return a.chain end
    return a.quest < b.quest
  end)
  return result
end

function FD.fillCounts(required, carried)
  if type(carried) == "number" and carried >= 0 then return carried, math.max(0, required - carried) end
end

function FD.ids()
  local C = part("Compendium")
  if not (C and isFn(C.factionIds)) then return {} end
  local ok, ids = pcall(C.factionIds)
  return ok and isTable(ids) and ids or {}
end
local function shown(f) return f.shown == 1 or f.shown == true end
FD.shown = shown

-- the factions a list shows (the prototype's listed()): kept per "all" while the part is the same
local listedCache = {}
function FD.listed(all)
  local key = all and "all" or "shown"
  -- kept while the part is the same: a list made before the part loaded (late, on demand) was empty and stayed so
  -- (the "cached before the part loaded" bug of the wiring round, 2026-12-13); another part starts afresh
  local WD = NS.WikiData                -- the one check of every kept list (fix round of the wiring review)
  if WD.stale(listedCache) then listedCache = { of = WD.dataOf() } end
  if listedCache[key] then return listedCache[key] end
  local out = {}
  for _, id in ipairs(FD.ids()) do
    local f = FD.faction(id)
    if f and (all or shown(f)) and not hidden("faction", id) then out[#out + 1] = f end
  end
  listedCache[key] = out
  return out
end

-- the prototype's groups: { key, label, side, parent id }: the game's own parents, then the rest by side
FD.GROUPS = {}
for _, group in ipairs({ { "H", "Other Horde factions" }, { "A", "Other Alliance factions" }, { "N", "Either side" } }) do
  local side = group[1]
  for _, r in ipairs(ref.parents or {}) do
    if r.side == side then
      FD.GROUPS[#FD.GROUPS + 1] = { key = tostring(r.id), side = side ~= "N" and side or nil, parent = r.id }
    end
  end
  FD.GROUPS[#FD.GROUPS + 1] = { key = "o" .. side, label = group[2], side = side }
end
FD.GROUPS[#FD.GROUPS + 1] = { key = "oX", label = "Not in the game's reputation list" }
local groupBy = {}
for _, g in ipairs(FD.GROUPS) do groupBy[g.key] = g end
function FD.group(key) return groupBy[tostring(key)] end

function FD.children(L, id)
  local out = {}
  for _, f in ipairs(L) do if f.parent == id then out[#out + 1] = f end end
  return out
end
-- the group key of a faction; nil for a parent (a group's own heading)
function FD.groupOf(f, L)
  if not shown(f) then return "oX" end
  if f.parent ~= nil then return tostring(f.parent) end
  for _, x in ipairs(L) do if x.parent == f.id then return nil end end
  return f.side == "H" and "oH" or (f.side == "A" and "oA" or "oN")
end
function FD.groupKey(f, L) return FD.groupOf(f, L) or tostring(f.id) end
function FD.groupName(g)
  if not g then return nil end
  if not g.parent then return g.label end
  return FD.name(g.parent) or ("faction " .. g.parent)
end

---------------------------------------------------------------------------------------------------------------
-- Starting standings (the faction's `start`: { { base, max, races, classes } }) and the playable races
---------------------------------------------------------------------------------------------------------------

local function has(list, v)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end
-- the start entry that applies to a race and class (the prototype's startFor); nil without a race
function FD.startFor(f, race, class)
  if not (isTable(f) and isTable(f.start) and race) then return nil end
  for _, e in ipairs(f.start) do
    if isTable(e) and not (isTable(e.races) and not has(e.races, race))
      and not (isTable(e.classes) and class ~= nil and not has(e.classes, class)) then
      return e
    end
  end
  return nil
end
-- the playable races: those the client's race table gives classes (the 10 of WoW Forever)
function FD.races()
  local C = part("Compendium")
  if not (C and isFn(C.races)) then return nil end
  local ok, rs = pcall(C.races)
  if not (ok and isTable(rs)) then return nil end
  local out = {}
  for _, r in ipairs(rs) do if isTable(r.classes) and #r.classes > 0 then out[#out + 1] = r end end
  return out
end
function FD.raceName(race)
  local C = part("Compendium")
  if not (race and C and isFn(C.race)) then return nil end
  local ok, r = pcall(C.race, race)
  return ok and isTable(r) and r.name or nil
end
function FD.startText(e)
  if not e then return nil end
  if edges[1] and (tonumber(e.max) or 0) <= edges[1] then return FD.ST[0] .. " (cannot rise)" end
  return FD.word(e.base)
end
-- where each playable race starts, grouped by standing; nil when every race starts the same (the prototype's byRace)
function FD.byRace(f, class)
  local P = FD.races()
  if not (P and isTable(f) and isTable(f.start) and #f.start > 0) then return nil end
  local G, order = {}, {}
  for _, r in ipairs(P) do
    local t = FD.startText(FD.startFor(f, r.id, class)) or "no data yet"
    if not G[t] then G[t] = {} order[#order + 1] = t end
    G[t][#G[t] + 1] = r.name
  end
  if #order < 2 then return nil end
  local out = {}
  for i, t in ipairs(order) do out[i] = { t, G[t] } end
  return out
end

-- the character's own standing: the env's rep table answers the game's value (Game.lua: C_Reputation /
-- GetFactionInfoByID, read only); nil when not readable
function FD.mine(fid, env)
  if not (isTable(env) and env.rep ~= nil) then return nil end
  local ok, v = pcall(function() return env.rep[fid] end)
  if not ok or type(v) ~= "number" then return nil end
  local p = FD.progress(v)
  if not p then return nil end
  p.value = v
  return p
end

---------------------------------------------------------------------------------------------------------------
-- The index: quests that give reputation, items that need a standing, vendors whose title names a faction. Built in
-- slices from the raw parts (no record cached), once; kept while the reputation pages are visited.
---------------------------------------------------------------------------------------------------------------

-- a quest's origin letter for its repReward field (Quests.lua Q.ORIGINS) -> the mark
FD.QMARK = { g = "G", n = "G", t = "F", f = "F", b = "F", c = "~", w = "W" }
FD.MARKS = {
  G = "Read in WoW Forever from the game's own window",
  F = "From a WoW Forever source",
  ["~"] = "The original game's, not seen in WoW Forever",
  W = "From Wowhead, the last resort",
}
local QI = { name = 1, level = 2, side = 7, zone = 10, home = 12, repReward = 41, src = 43 }
local II = { name = 1, quality = 3, sell = 12, buy = 13, faction = 24, standing = 25 }
do
  -- the field positions from the parts' own field lists when they are there (the packed order may grow)
  local Q = part("Quests")
  if Q and isTable(Q.QUEST_FIELDS) then
    for i, n in ipairs(Q.QUEST_FIELDS) do if QI[n] then QI[n] = i end end
  end
end

local S = nil          -- the index being built or built
local gen = 0

local function offers()
  local k = KDB()
  local crafts = k and k.raw and k.raw.crafts
  return crafts and crafts.sellers
end
local function fresh()
  gen = gen + 1
  local crafts, sellers = part("Crafts"), offers()
  return { gen = gen, of = NS.WikiData.dataOf(), phase = "quests", pos = 1, keys = nil, quests = {}, items = {}, titled = {}, ready = false,
    missing = { offers = not (crafts and isFn(crafts.sellers) and isTable(sellers)) or nil },
    seenQ = {}, itemPart = part("Items"), craftsPart = crafts, sellers = sellers }
end

local function itemFields()
  local k = KDB()
  local f = k and isTable(k.raw) and isTable(k.raw.items) and isTable(k.raw.items.fields) and k.raw.items.fields.item
  if isTable(f) then
    for i, n in ipairs(f) do
      if n == "rep_faction" then II.faction = i elseif n == "rep_standing" then II.standing = i
      elseif n == "sell" then II.sell = i elseif n == "buy" then II.buy = i
      elseif n == "quality" then II.quality = i elseif n == "name" then II.name = i end
    end
  end
end

-- the table's own order (a sort of 25,000 keys took a 4 ms slice); the lists are sorted at the end
local function keysOf(t)
  local keys = {}
  for id in pairs(t) do keys[#keys + 1] = id end
  return keys
end

local function addQuest(st, id, rec, side)
  local rr = rec[QI.repReward]
  if not isTable(rr) or #rr == 0 then return end
  local srcCode = type(rec[QI.src]) == "string" and rec[QI.src] or ""
  local mark = FD.QMARK[sub(srcCode, QI.repReward, QI.repReward)]
  local seen = st.seenQ[id]
  for _, x in ipairs(rr) do
    local fid, amount = isTable(x) and tonumber(x[1]), isTable(x) and tonumber(x[2])
    if fid and not (seen and seen[fid]) then
      if not seen then seen = {} st.seenQ[id] = seen end
      seen[fid] = true
      local list = st.quests[fid]
      if not list then list = {} st.quests[fid] = list end
      list[#list + 1] = { quest = id, amount = amount, mark = mark, name = type(rec[QI.name]) == "string" and rec[QI.name] or nil,
        level = tonumber(rec[QI.level]), home = rec[QI.home], side = side }
    end
  end
end

local function stepQuests(st, which)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests[which] or nil
  if not isTable(t) then
    if which == "quests" then st.missing.quests = true end
    return false
  end
  if not st.keys then st.keys = keysOf(t) st.pos = 1 return true end
  local decode = k.decode
  local stop = min(#st.keys, st.pos + FD.QUEST_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    -- only a record that names a reputation reward: its packed list "[[fid,amount]" (a cheap look first)
    if type(s) == "string" and find(s, "[[", 1, true) then
      local ok, rec = pcall(decode, s)
      if ok and isTable(rec) then addQuest(st, id, rec, which == "questsH" and "H" or nil) end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

local function stepItems(st)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.items) and k.raw.items.item or nil
  if not isTable(t) then st.missing.items = true return false end
  if not st.keys then itemFields() st.keys = keysOf(t) st.pos = 1 return true end
  local decode = k.decode
  local stop = min(#st.keys, st.pos + FD.ITEM_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    if type(s) == "string" then
      local ok, rec = pcall(decode, s)
      local fid = ok and isTable(rec) and tonumber(rec[II.faction]) or nil
      if fid then
        local list = st.items[fid]
        if not list then list = {} st.items[fid] = list end
        list[#list + 1] = { item = id, standing = tonumber(rec[II.standing]), name = type(rec[II.name]) == "string" and rec[II.name] or nil,
          quality = tonumber(rec[II.quality]), sell = tonumber(rec[II.sell]), buy = tonumber(rec[II.buy]) }
      end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

-- an npc's packed record "[<len>'<name>,<len>'<title>,...": the name and the title without decoding it
local function nameTitle(s)
  local a, b, len = find(s, "^%[(%d+)'")
  if not a then return nil, nil end
  len = tonumber(len)
  local name = sub(s, b + 1, b + len)
  local p = b + len + 1
  if sub(s, p, p) ~= "," then return name, nil end
  local c, d, len2 = find(s, "^(%d+)'", p + 1)
  if not c then return name, nil end
  return name, sub(s, d + 1, d + tonumber(len2))
end
FD.nameTitle = nameTitle

local function stepNpcs(st)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests.npcs or nil
  if not isTable(t) then return false end
  if not st.keys then st.keys = keysOf(t) st.pos = 1 return true end
  local stop = min(#st.keys, st.pos + FD.NPC_SLICE - 1)
  for i = st.pos, stop do
    local id = st.keys[i]
    local s = t[id]
    if type(s) == "string" and (find(s, "Supply Officer", 1, true) or find(s, "Quartermaster", 1, true)) then
      local name, title = nameTitle(s)
      if title and (title:match("Supply Officer$") or title:match("Quartermaster$")) then
        local head = title:gsub("Supply Officer", ""):gsub("Quartermaster", ""):match("^%s*(.-)%s*$")
        if head ~= "" and head ~= "Alliance Cloth" and head ~= "Horde Cloth" then
          st.titled[#st.titled + 1] = { npc = id, name = name, head = head }
        end
      end
    end
  end
  st.pos = stop + 1
  return st.pos <= #st.keys
end

FD.PHASES = { "quests", "questsH", "items", "npcs" }
local nextPhase = { quests = "questsH", questsH = "items", items = "npcs", npcs = "done" }

-- one slice -> busy
function FD.step()
  local st = S
  if not st or st.ready then return false end
  local more
  if st.phase == "quests" or st.phase == "questsH" then more = stepQuests(st, st.phase)
  elseif st.phase == "items" then more = stepItems(st)
  elseif st.phase == "npcs" then more = stepNpcs(st) end
  if not more then
    st.phase, st.keys, st.pos = nextPhase[st.phase] or "done", nil, 1
    if st.phase == "done" then
      st.seenQ = nil
      for _, list in pairs(st.quests) do
        table.sort(list, function(a, b)
          if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
          return a.quest < b.quest
        end)
      end
      for _, list in pairs(st.items) do table.sort(list, function(a, b) return a.item < b.item end) end
      table.sort(st.titled, function(a, b) return a.npc < b.npc end)
      st.ready = true
      return false
    end
  end
  return true
end

-- the index (and the rows kept by its gen) belongs to the data it was read from: NS.WikiData.stale, the one check
-- (fix round of the wiring review: rowsKept survived the part's arrival); a build under way is dropped too (its
-- work's gen no longer matches: nothing late is filled)
local function dropStale()
  if S and (NS.WikiData.stale(S) or S.itemPart ~= part("Items") or S.craftsPart ~= part("Crafts") or S.sellers ~= offers()) then S = nil end
end
function FD.index() dropStale() return S and S.ready and S or nil end
function FD.building() dropStale() return S ~= nil and not S.ready end
-- the work a page hands to Wiki.wait; a build begun by a page that was left is dropped (cancel), so nothing late
-- reaches another page, and the next page begins anew
function FD.work()
  dropStale()
  if S and S.ready then return nil end
  if not S then S = fresh() end
  local mine = S.gen
  return {
    sharedAcrossTabs = true, -- filters and tabs all wait for the same index
    step = function()
      if not S or S.gen ~= mine then return false end
      return FD.step()
    end,
    done = function() return not S or S.gen ~= mine or S.ready end,
    cancel = function() if S and S.gen == mine and not S.ready then S = nil end end,
  }
end
-- finish at once (tests and tools)
function FD.buildNow()
  dropStale()
  if not S then S = fresh() end
  local n = 0
  while FD.step() do n = n + 1 end
  return S, n
end
function FD.free()
  S = nil
  listedCache = {}
  FD.resetRows()
end
function FD.state() return S end

---------------------------------------------------------------------------------------------------------------
-- A faction's rows (kept per faction while the index is the same)
---------------------------------------------------------------------------------------------------------------

local rowsKept = {}
function FD.resetRows() rowsKept = {} end
local function kept(kind, fid)
  local st = FD.index()
  if not st then return nil end
  local k = kind .. tostring(fid)
  local r = rowsKept[k]
  if r and r.gen == st.gen then return r, k, st end
  return nil, k, st
end

-- Pass one visibility key through a whole directory paint. A Settings
-- change invalidates just the visible rows, not the sliced reverse index.
function FD.visibility(e)
  if not e and isFn(NS.env) then
    local ok, current = pcall(NS.env)
    if ok and isTable(current) then e = current end
  end
  local m = NS.Model
  e = e or {}
  return { env = e, key = m and isFn(m.questVisibilityKey) and m.questVisibilityKey(e) or nil }
end
local function zoneName(home)
  local k = KDB()
  if not (k and isFn(k.zone) and type(home) == "string") then return nil end
  local ok, z = pcall(k.zone, home)
  return ok and isTable(z) and z.name or nil
end

-- the quests in the game that give reputation with it, by level (the prototype's liveQuests); left = how many
-- quests marked "not in the game yet" (or left out of the Compendium) were left out
function FD.questRows(fid, visibility)
  local hit, key, st = kept("q", fid)
  visibility = visibility or FD.visibility()
  if hit and hit.visibility == visibility.key then return hit.rows, hit.left end
  if not st then return nil, 0 end
  local rows, left = {}, 0
  for _, r in ipairs(st.quests[tonumber(fid)] or {}) do
    if hidden("quest", r.quest, visibility.env) then left = left + 1
    else
      r.zoneName = r.zoneName or zoneName(r.home)
      rows[#rows + 1] = r
    end
  end
  rowsKept[key] = { gen = st.gen, rows = rows, left = left, visibility = visibility.key }
  return rows, left
end

-- the vendors' lines of an item: the best mark (the game's window, a WoW Forever source, the original game's)
local SELL_RANK = { game = 1, open = 2, ["open-old"] = 3 }
local function sellers(item)
  local Cr = part("Crafts")
  if not (Cr and isFn(Cr.sellers)) then return nil end
  local ok, list = pcall(Cr.sellers, item)
  return ok and isTable(list) and list or nil
end

-- the items that need a standing with it (each with its price at a vendor and what a vendor pays)
function FD.itemRows(fid)
  local hit, key, st = kept("i", fid)
  if hit then return hit.rows end
  if not st then return nil end
  local rows = {}
  for _, r in ipairs(st.items[tonumber(fid)] or {}) do
    if not hidden("item", r.item) then
      local best
      local sl = not st.missing.offers and sellers(r.item) or nil
      for _, s in ipairs(sl or {}) do
        if not best or (SELL_RANK[s.label] or 4) < (SELL_RANK[best.label] or 4) then best = s end
      end
      r.offersKnown, r.sold = sl ~= nil, best ~= nil
      r.costMark = best and ((best.label == "game" and "G") or (best.label == "open" and "F") or (best.label == "open-old" and "~")) or nil
      r.sellers = sl
      rows[#rows + 1] = r
    end
  end
  rowsKept[key] = { gen = st.gen, rows = rows }
  return rows
end

-- the vendors: those selling its goods ("item"), then those whose title names it ("title"; the prototype's rule:
-- "<head> Supply Officer" / "<head> Quartermaster", the head the faction's name without "The", its first word, or
-- its beginning)
local function titleMatches(fname, head)
  local fw = (fname or ""):gsub("The ", "")
  return fw == head or fw:match("^(%S+)") == head or sub(fw, 1, #head + 1) == head .. " "
end
FD.titleMatches = titleMatches

local function npcName(id)
  local k = KDB()
  local t = k and isTable(k.raw) and isTable(k.raw.quests) and k.raw.quests.npcs or nil
  local s = isTable(t) and t[id] or nil
  if type(s) == "string" then
    local n = nameTitle(s)
    if n then return n, true end
  end
  local C = part("Compendium")
  if C and isFn(C.creature) then
    local ok, r = pcall(C.creature, id)
    if ok and isTable(r) and type(r.name) == "string" then return r.name, false end
  end
  return nil, false
end
FD.npcName = npcName

function FD.vendorRows(fid)
  local hit, key, st = kept("v", fid)
  if hit then return hit.rows end
  if not st then return nil end
  fid = tonumber(fid)
  local by, order = {}, {}
  for _, it in ipairs(FD.itemRows(fid) or {}) do
    for _, s in ipairs(it.sellers or {}) do
      local n = s.npc
      if n and not hidden("creature", n) then
        local v = by[n]
        if not v then v = { npc = n, how = "item", goods = 0 } by[n] = v order[#order + 1] = n end
        v.goods = v.goods + 1
      end
    end
  end
  local fname = FD.name(fid)
  for _, t in ipairs(st.titled) do
    if fname and not by[t.npc] and titleMatches(fname, t.head) and not hidden("creature", t.npc) then
      local sells = true
      local C = part("Compendium")
      if C and isFn(C.sellsBy) then
        local ok, list = pcall(C.sellsBy, t.npc)
        if ok and isTable(list) then sells = #list > 0 end
      end
      if sells then by[t.npc] = { npc = t.npc, how = "title", goods = 0 } order[#order + 1] = t.npc end
    end
  end
  table.sort(order)
  local rows = {}
  for i, n in ipairs(order) do
    local v = by[n]
    v.name, v.known = npcName(n)
    rows[i] = v
  end
  rowsKept[key] = { gen = st.gen, rows = rows }
  return rows
end

-- Read the selected faction only. Keep detail rows out of directory counts,
-- and rebuild their quest links when Settings changes the visible quest set.
local function requirement(fid, req, below)
  if not (isTable(req) and req[1] and tonumber(req[2])) or hidden("faction", req[1]) then return end
  local rank = FD.word(req[2])
  if not rank then return end
  local p = FD.progress(req[2])
  local name = req[1] ~= fid and ((FD.name(req[1]) or "Other faction") .. " ") or ""
  return name .. (below and "Below " or "") .. rank .. (p.within > 0 and (" +" .. W().num(p.within)) or ""), rank
end

local function gains(fid, visible, e)
  local ids, rows, rewards = {}, {}, {}
  for i, r in ipairs(visible) do ids[i] = r.quest end
  local tags = NS.Model.distinct(ids, e, { hide = false })
  for _, original in ipairs(visible) do
    local id = original.quest
    local q = NS.DB.quest(id, original.side or e.side)
    local tag = tags[id]
    local title = original.name or ("Quest " .. id)
    local r = { quest = id, name = tag and (title .. " (" .. tag .. ")") or title,
      amount = original.amount, mark = original.mark, zoneName = original.zoneName, home = original.home }
    if q then
      r.minLevel, r.maxLevel = q.minLevel, q.maxLevel
      r.kind = NS.Labels.isRepeatable(q) and "repeat" or "once"
      r.xp, r.money = NS.Xp.full(q), q.reward and q.reward.money
      local low, rank = requirement(fid, q.minRep)
      local high, ceiling = requirement(fid, q.maxRep, true)
      r.requires = low and high and (low .. ", " .. high) or low or high
      r.rank, r.ceiling = rank, ceiling
      local who, names = NS.WikiQuest.people(q.starts, e), {}
      for _, person in ipairs(who) do names[#names + 1] = person.name end
      r.giver, r.giverLink = table.concat(names, ", "), #who == 1 and who[1].link or nil
      if q.reward then
        for _, group in ipairs({ q.reward.items or {}, q.reward.choices or {} }) do
          for _, item in ipairs(group) do
            if item[1] then rewards[item[1]] = rewards[item[1]] or r end
          end
        end
      end
    end
    rows[#rows + 1] = r
  end
  table.sort(rows, function(a, b)
    if a.minLevel ~= b.minLevel then return (a.minLevel or -1) < (b.minLevel or -1) end
    return a.quest < b.quest
  end)
  return rows, rewards
end

local function itemFact(reader, id)
  if not isFn(reader) then return end
  local ok, fact = pcall(reader, id)
  if ok and isTable(fact) then return fact end
end

local function unlocks(items, rewards, byNpc)
  local rows, I, C, WI = {}, part("Items"), part("Compendium"), NS.WikiItem
  for _, item in ipairs(items) do
    local r = { item = item.item, name = item.name or ("Item " .. item.item), quality = item.quality,
      standing = item.standing, sell = item.sell, sold = item.sold, offersKnown = item.offersKnown }
    local it = itemFact(I and I.item, r.item)
    if it then
      r.level, r.ilvl, r.slot = it.required_level, it.item_level, WI.SLOT[it.slot]
      local types = WI.SUBCLASS[it.class]
      r.type = types and types[it.subclass] or WI.CLASS[it.class]
      if item.sold and (it.buy_count or 1) > 1 then r.name = r.name .. " × " .. it.buy_count end
    end
    local n = itemFact(C and C.itemNumbers, r.item)
    if n then r.armor, r.dps = n.armor, n.dps end
    if item.sold then
      r.cost = item.buy
      local vendors = {}
      for _, offer in ipairs(item.sellers) do
        local npc = byNpc[offer.npc]
        if npc and npc.name then
          vendors[#vendors + 1] = npc.name
          if #vendors == 1 and npc.known then r.sourceLink = { kind = "creature", id = npc.npc } end
        end
      end
      r.source = vendors[1]
      if #vendors > 1 then
        r.source = r.source .. " +" .. (#vendors - 1)
        r.otherVendors = table.concat(vendors, ", ")
      end
    elseif rewards[r.item] then
      r.questReward = true
      local q = rewards[r.item]
      r.source, r.sourceLink = q.name, { kind = "quest", id = q.quest }
    end
    rows[#rows + 1] = r
  end
  table.sort(rows, function(a, b)
    if a.standing ~= b.standing then return (a.standing or 8) < (b.standing or 8) end
    if a.level ~= b.level then return (a.level or -1) < (b.level or -1) end
    if a.name ~= b.name then return a.name < b.name end
    return a.item < b.item
  end)
  return rows
end

function FD.details(fid, visibility)
  local hit, key, st = kept("details", fid)
  if not st then return end
  local e = visibility.env
  if hit and hit.visibility == visibility.key and hit.side == e.side then return hit end
  local visible, left = FD.questRows(fid, visibility)
  local quests, rewards = gains(fid, visible, e)
  local vendors, byNpc = {}, {}
  for _, v in ipairs(FD.vendorRows(fid)) do
    local person = NS.WikiQuest.people({ npc = { v.npc } }, e)[1]
    local r = { npc = v.npc, name = v.name, known = v.known, goods = v.goods, how = v.how, spot = person and person.spot }
    vendors[#vendors + 1], byNpc[r.npc] = r, r
  end
  local items = unlocks(FD.itemRows(fid), rewards, byNpc)
  local data = { gen = st.gen, visibility = visibility.key, side = e.side,
    quests = quests, left = left, vendors = vendors, items = items, missing = st.missing }
  rowsKept[key] = data
  return data
end

-- counts for the lists: quests in the game, items not left out
function FD.counts(fid, visibility)
  local st = FD.index()
  local q = st and not st.missing.quests and FD.questRows(fid, visibility)
  local i = st and not st.missing.items and FD.itemRows(fid)
  return q and #q or nil, i and #i or nil
end

-- the zones a faction has quests in (the "My zone" filter): { [home key] = true }
function FD.zonesOf(fid, visibility)
  local out = {}
  for _, r in ipairs(FD.questRows(fid, visibility) or {}) do if r.home then out[r.home] = true end end
  return out
end

return FD
