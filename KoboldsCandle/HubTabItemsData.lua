-- Kobold's Candle: the Items tab of the shelf under the map, design A (category chips, one-line rows): its LOGIC.
-- The categories, the default cut ("left out until pressed"), the counts, the order, a row's words. No game call, no
-- frame; HubTabItems.lua draws it. The note is notes/hub-tab-items.md. NOT SEEN IN GAME.
--
-- The owner, 2026-12-14: "The items panel needs work. It should represent the actual item thats available. ... It
-- wouldn't too useful if the items shown are clutter. Might be useful to have item categories".
--
-- Every row is ONE real item a creature of the zone sells or drops (the zone job's row, HubZoneJob.lua: job.all), never
-- a vendor. The work is done INSIDE the zone job's own steps (HubZoneJob calls begin / add / step below, each behind a
-- pcall: a failure here costs the Items tab alone, never the job's profession lines):
--   T.begin(job) -> tab                 the job's Items-tab part, kept as job.tab
--   T.add(tab, row)                     one row marked (row.cat, row.out, row.src, row.more) and counted; called once a
--                                       row, in the job's own row slices (HubZoneJob.ROW_SLICE rows a step at most)
--   T.step(tab) -> more                 one slice of ordering: whole (category, quality) buckets until T.SORT_SLICE rows
--                                       are sorted (one bucket at least); false once tab.ready
--   tab = { ready, total, world, n = { shown = { [cat] = n }, vgear = {...}, books = {...}, rare = {...}, world = {...},
--           junk = {...} }, cats = { [cat] = { row, ... } } (every row of the category, in order), sorts, biggest }
--
-- A row's category (T.catOf, from the Items part's class / subclass and the quest flag; the chips' order):
--   quest   binds as a quest item (bonding 4), or the item starts a quest, or class 12 (Quest) that no vendor here
--           sells (review SI1, 2026-12-14: a vendor's class-12 goods, the Argent Dawn's Mantle of the Dawn and Hallowed
--           Brazier, are bought with reputation, not quest items; they go by the rules below, "other")
--   recipe  class 9 (Recipe) but its "Book" subclass          book    class 9, subclass 0 (a class's spell book)
--   trade   class 7 (Trade Goods), class 5 (Reagent), class 15 subclass 1 (Miscellaneous, Reagent)
--   food    class 0 subclass 5 (Food & Drink)
--   potion  class 0 subclass 1, 2, 3, 4, 7 (potions, elixirs, flasks, scrolls, bandages)
--   bag     class 1 (Container), 11 (Quiver), 6 (Projectile)
--   gear    class 2 (Weapon), class 4 (Armor)                 other   everything else
-- What is left out until its chip is pressed (T.outOf; the FIRST rule that fits, so every row is in one group only):
--   world   a world drop (the Compendium part's worldDrop) that no vendor here sells; one a vendor here sells is
--           listed as sold. Pressed on, its rows say "world drop" and the data's level (review MF2, 2026-12-14)
--   junk    poor quality (0)
--   books   a class book (class 9, subclass 0) a vendor here sells and nothing here drops
--   vgear   white or grey armour and weapons a vendor here sells and nothing here drops; NOT the tools (Weapon,
--           Miscellaneous: mining pick, skinning knife, blacksmith hammer; Weapon, Fishing Pole)
--   rare    no vendor here sells it and its best drop here is under T.RARE (5) percent, or of no known rate
-- "All" is what is shown by default (plus the groups pressed on), not everything.
-- Same-named items (review SI2): every row whose name another row of the zone has gets row.tag, from what tells the
-- group apart (the level it needs, the classes it is for, its slot, its item level, who it comes from; the item's id
-- last), made the first time one of them is shown (T.show); the drawing writes "Name (tag)", the tag never cut.
-- The order (T.less): the categories in the chips' order (quest items first), then the best quality first, then what
-- drops here before what is only sold, the likelier drop first, then the name.
--
--   T.model(job [, opts]) -> model      what the tab shows now (opts.hidden: the zone is not known to be in Forever)
--     opts.find: local query; opts.reveal: include matches hidden by the five browsing filters in this result alone
--     found = { n, of, hidden, revealed, summary, action } only after a search of available zone rows
--     { ready, wait, empty, missing, zone, chip (the one shown as chosen), chips = { { key, label, short, n, on } }
--       (All first, then only categories with something), offs = { { key, label, short, n, on, tip } } (only groups
--       with something), rows, world, worldText, total, shown (All's number), done, total creatures }
--   T.setChip(key) / T.chip(); T.toggle(out [, on]) / T.isOn(out); T.reset()     the choice: kept for the session in
--     this file's locals, as the cards' chip is (HubCardsData): no saved table for hub choices exists, none is added
--   T.show(row) -> { kind, chip, who, tail, num, numTone, extra, cut }   a row's words, made the first time it is drawn
--   T.tip(row) -> lines                 every source of the item here, for under the game's own tooltip
--   T.count(job) -> n | nil             All's number (the tab's label); nil while the job runs
--   T.visits                            rows looked at by model() since load (tests count a press's work with it)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local T = NS.HubTabItemsData or {}
NS.HubTabItemsData = T

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local sort, concat = table.sort, table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

T.CATS = { "quest", "recipe", "trade", "food", "potion", "bag", "gear", "book", "other" }
T.LABELS = { all = "All", quest = "Quest items", recipe = "Recipes", trade = "Trade goods", food = "Food and drink",
  potion = "Potions and scrolls", bag = "Bags and ammo", gear = "Gear", book = "Books", other = "Other" }
-- the shorter words a narrow shelf uses (the prototype's, under 800 wide)
T.SHORT = { quest = "Quest", food = "Food", potion = "Potions", bag = "Bags" }
T.OUTS = { "vgear", "books", "rare", "world", "junk" }
T.OUT_LABELS = { vgear = "Plain vendor gear", books = "Class books", rare = "Rare drops (under 5%)", world = "World drops",
  junk = "Junk" }
T.OUT_SHORT = { vgear = "Vendor gear", rare = "Rare drops", world = "World" }
T.OUT_TIPS = {
  vgear = "White and grey weapons and armour that a vendor here sells. Tools (mining pick, skinning knife, fishing pole) are always listed.",
  books = "Spell books and grimoires a vendor here sells to one class.",
  rare = "What no vendor here sells and drops here under 5% of the time, or at a rate nobody has counted.",
  world = "What the data counts as a world drop: it can drop from many creatures of its level, not only these. No vendor here sells it.",
  junk = "Grey things only a vendor wants.",
}
T.RARE = 5                 -- percent: a drop under it is a rare drop
T.SORT_SLICE = 200         -- rows one ordering step sorts (whole buckets; one bucket at least)
T.TIP_LINES = 8            -- sources listed in a tooltip before "and N more"
T.VIEWS = 8                -- lists kept per zone (a chip and the groups pressed on)
T.WAIT = "Working out this zone's items..."
T.WORDS = {
  hidden = "Not known to be in WoW Forever.",
  none = "No items known in this zone.",
  noData = "Items: no data yet",
  partial = "Some item data is unavailable.",
  noJob = "Items of this zone: still to come.",
  allOut = "Nothing here is listed by default. Press a \"left out\" box below to list those.",
  kind = "Nothing of this kind here.",
  world = "world drops",
  noRate = "not known",
  pays = "pays ",
  worldDrop = "world drop",
  level = "level ",
  andUp = " and up",
}
T.CHIP = { sell = "SOLD", kill = "DROP", skin = "SKIN", pick = "PICK" }
T.HOW = { sell = "Sold by", kill = "Drops from", skin = "Skinned from", pick = "Pickpocketed from" }
T.TOOLS = { [14] = true, [20] = true }   -- Weapon subclasses that are tools, not plain gear
T.POTIONS = { [1] = true, [2] = true, [3] = true, [4] = true, [7] = true }
T.GENERIC = { Other = true, Miscellaneous = true, Junk = true }
T.visits = 0

local CAT_ORDER = {}
for i, k in ipairs(T.CATS) do CAT_ORDER[k] = i end

---------------------------------------------------------------------------------------------------------------
-- One row: its category, its group, its best source
---------------------------------------------------------------------------------------------------------------

function T.catOf(row)
  if not isTable(row) then return "other" end
  local c, s = tonumber(row.class), tonumber(row.subclass)
  -- the quest flag: bonding 4 or a quest it starts (row.quest also holds class 12, so it is read only off class 12)
  if tonumber(row.bonding) == 4 or row.startsQuest == true then return "quest" end
  if c == 12 then
    if (tonumber(row.sellers) or 0) == 0 then return "quest" end
  elseif row.quest == true then
    return "quest"
  end
  if c == 9 then return s == 0 and "book" or "recipe" end
  if c == 7 or c == 5 or (c == 15 and s == 1) then return "trade" end
  if c == 0 then
    if s == 5 then return "food" end
    if T.POTIONS[s or -1] then return "potion" end
    return "other"
  end
  if c == 1 or c == 11 or c == 6 then return "bag" end
  if c == 2 or c == 4 then return "gear" end
  return "other"
end

-- -> nil (shown by default) | "world" | "junk" | "books" | "vgear" | "rare"
function T.outOf(row)
  if not isTable(row) then return nil end
  local sold, dropped = (tonumber(row.sellers) or 0) > 0, (tonumber(row.droppers) or 0) > 0
  local c, s, q = tonumber(row.class), tonumber(row.subclass), tonumber(row.quality)
  if row.world and dropped and not sold then return "world" end
  if q == 0 then return "junk" end
  if sold and not dropped then
    if c == 9 and s == 0 then return "books" end
    if (c == 2 or c == 4) and (q or 1) <= 1 and not (c == 2 and T.TOOLS[s or -1]) then return "vgear" end
  end
  if not sold then
    local best = tonumber(row.best)
    if best == nil and T.catOf(row) == "quest" then return nil end
    if best == nil or best < T.RARE then return "rare" end
  end
  return nil
end

-- the source a row names: the likeliest drop when it drops here at T.RARE percent or more (or nothing sells it),
-- else the first vendor. -> the line of row.from, how many other lines
function T.sourceOf(row)
  local from = isTable(row) and isTable(row.from) and row.from or {}
  local drop, seller
  for _, f in ipairs(from) do
    if f.how == "sell" then
      seller = seller or f
    elseif drop == nil or (tonumber(f.chance) or -1) > (tonumber(drop.chance) or -1) then
      drop = f
    end
  end
  local src
  if seller and not (drop and (tonumber(drop.chance) or 0) >= T.RARE) then src = seller else src = drop or seller end
  return src, src and (#from - 1) or 0
end

function T.mark(row)
  row.cat = T.catOf(row)
  row.out = T.outOf(row)
  row.src, row.more = T.sourceOf(row)
  return row
end

-- the order inside one (category, quality) bucket: what drops here first, the likelier first, then the name
local function lessIn(a, b)
  local ad, bd = isTable(a.src) and a.src.how ~= "sell", isTable(b.src) and b.src.how ~= "sell"
  if ad ~= bd then return ad end
  if ad then
    local x, y = tonumber(a.src.chance) or -1, tonumber(b.src.chance) or -1
    if x ~= y then return x > y end
  end
  local an, bn = tostring(a.name or ""), tostring(b.name or "")
  if an ~= bn then return an < bn end
  return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
end
-- the whole order (tests, and anyone holding rows of several buckets)
function T.less(a, b)
  local x, y = CAT_ORDER[a.cat] or 99, CAT_ORDER[b.cat] or 99
  if x ~= y then return x < y end
  x, y = tonumber(a.quality) or -1, tonumber(b.quality) or -1
  if x ~= y then return x > y end
  return lessIn(a, b)
end

---------------------------------------------------------------------------------------------------------------
-- The job's part: counted and bucketed a row at a time, ordered a slice at a time
---------------------------------------------------------------------------------------------------------------

function T.begin(job)
  local tab = { ready = false, total = 0, world = 0, n = { shown = {} }, cats = {}, buckets = {}, keys = {}, pos = 1,
    sorts = 0, biggest = 0, views = {}, viewOrder = {}, names = {}, sameGroups = 0 }
  for _, g in ipairs(T.OUTS) do tab.n[g] = {} end
  for _, c in ipairs(T.CATS) do tab.cats[c] = {} end
  if isTable(job) then tab.map = job.map end
  return tab
end

function T.add(tab, row)
  T.mark(row)
  tab.total = tab.total + 1
  if row.out == "world" then tab.world = tab.world + 1 end
  -- same-named rows share one list (row.same); tagged when one of them is first shown
  local nm = tostring(row.name or "")
  local grp = tab.names[nm]
  if grp == nil then
    tab.names[nm] = row
  else
    if grp.id ~= nil then                     -- the first holder of the name was a row: a group of two now
      local first = grp
      grp = { first }
      first.same = grp
      tab.names[nm] = grp
      tab.sameGroups = tab.sameGroups + 1
    end
    grp[#grp + 1] = row
    row.same = grp
  end
  local g = tab.n[row.out or "shown"]
  g[row.cat] = (g[row.cat] or 0) + 1
  local q = tonumber(row.quality) or -1
  local key = (CAT_ORDER[row.cat] or 99) * 100 + (50 - q)      -- ascending: the chips' order, the best quality first
  local b = tab.buckets[key]
  if not b then
    b = { key = key, cat = row.cat, rows = {} }
    tab.buckets[key] = b
    tab.keys[#tab.keys + 1] = key
  end
  b.rows[#b.rows + 1] = row
end

function T.step(tab)
  if not isTable(tab) or tab.ready then return false end
  if not tab.keysSorted then
    sort(tab.keys)
    tab.keysSorted = true
  end
  local did = 0
  while tab.pos <= #tab.keys do
    local b = tab.buckets[tab.keys[tab.pos]]
    if did > 0 and did + #b.rows > T.SORT_SLICE then break end
    sort(b.rows, lessIn)
    local list = tab.cats[b.cat]
    for _, r in ipairs(b.rows) do list[#list + 1] = r end
    did = did + #b.rows
    if #b.rows > tab.biggest then tab.biggest = #b.rows end
    tab.pos = tab.pos + 1
  end
  tab.sorts = tab.sorts + 1
  tab.lastSorted = did
  if tab.pos > #tab.keys then
    tab.ready = true
    tab.buckets, tab.keys, tab.names = nil, nil, nil      -- the working tables let go
    return false
  end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The choice (this session's; no saved table)
---------------------------------------------------------------------------------------------------------------

local state = { chip = "all", on = {} }
function T.chip() return state.chip end
function T.setChip(key)
  if key ~= "all" and not CAT_ORDER[key] then return false end
  if state.chip == key then return false end
  state.chip = key
  return true
end
function T.isOn(out) return state.on[out] == true end
function T.toggle(out, on)
  local known = false
  for _, g in ipairs(T.OUTS) do if g == out then known = true end end
  if not known then return false end
  if on == nil then on = not state.on[out] end
  on = on == true
  if (state.on[out] == true) == on then return false end
  state.on[out] = on or nil
  return true
end
function T.reset() state.chip, state.on = "all", {} end

---------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------

local function countOf(tab, cat)
  local n = tab.n.shown[cat] or 0
  for _, g in ipairs(T.OUTS) do if state.on[g] then n = n + (tab.n[g][cat] or 0) end end
  return n
end
local function groupTotal(tab, g)
  local n = 0
  for _, c in ipairs(T.CATS) do n = n + (tab.n[g][c] or 0) end
  return n
end

-- All's number with the groups pressed on; nil while the job (or its Items part) is not ready
function T.count(job)
  local tab = isTable(job) and job.ready and job.tab or nil
  if not (isTable(tab) and tab.ready) then
    if isTable(job) and job.ready then return 0 end
    return nil
  end
  local n = 0
  for _, c in ipairs(T.CATS) do n = n + countOf(tab, c) end
  return n
end

-- Browsing uses the chosen groups. A search reads every row of the same chip, in the same order.
local function viewKey(chip, uncut)
  local sig = { chip }
  for _, g in ipairs(T.OUTS) do if uncut or state.on[g] then sig[#sig + 1] = g end end
  return concat(sig, "+")
end
function T.viewKey() return viewKey(state.chip) end

local function viewRows(tab, chip, uncut)
  if uncut and chip ~= "all" then return tab.cats[chip] end
  local key = viewKey(chip, uncut)
  local hit = tab.views[key]
  if hit then return hit end
  local rows = {}
  local cats = chip == "all" and T.CATS or { chip }
  for _, c in ipairs(cats) do
    for _, r in ipairs(tab.cats[c] or {}) do
      T.visits = T.visits + 1
      if uncut or r.out == nil or state.on[r.out] then rows[#rows + 1] = r end
    end
  end
  tab.views[key] = rows
  tab.viewOrder[#tab.viewOrder + 1] = key
  while #tab.viewOrder > T.VIEWS do
    local old = table.remove(tab.viewOrder, 1)
    tab.views[old] = nil
  end
  return rows
end

-- One row per item, even when several of the zone's creatures match the same text.
function T.findTest(row, needle)
  local H = NS.HubShelfData
  if not isTable(row) then return false end
  if H.holds(needle, row.name) then return true end
  for _, f in ipairs(isTable(row.from) and row.from or {}) do
    if isTable(f) and H.holds(needle, f.name) then return true end
  end
  return false
end

-- Keep the two answers to the most recent search. The decision to reveal belongs to the open body alone.
local function matches(tab, chip, text)
  local hits = NS.HubShelfData.narrow(viewRows(tab, chip, true), text, T.findTest, "body:item")
  local key, last = T.viewKey(), tab.matches
  if last and last.hits == hits and last.key == key then return last end
  local visible, groups, labels = {}, {}, {}
  for _, row in ipairs(hits) do
    if row.out and not state.on[row.out] then groups[row.out] = true
    else visible[#visible + 1] = row end
  end
  for _, g in ipairs(T.OUTS) do
    if groups[g] then labels[#labels + 1] = g == "rare" and T.OUT_SHORT[g] or T.OUT_LABELS[g] end
  end
  tab.matches = { key = key, hits = hits, visible = visible, filters = concat(labels, ", ") }
  return tab.matches
end

function T.model(job, opts)
  opts = isTable(opts) and opts or {}
  local m = { ready = true, zone = opts.zone, chip = "all", chips = {}, offs = {}, rows = {}, world = 0, total = 0,
    shown = 0 }
  if opts.hidden then m.empty = T.WORDS.hidden return m end
  if opts.failed or (isTable(job) and job.tabFailed) then m.empty, m.missing = T.WORDS.noData, true return m end
  if not isTable(job) then m.ready, m.wait = false, T.WORDS.noJob return m end
  if not job.ready then
    m.ready, m.wait, m.done, m.creatures = false, T.WAIT, job.done, job.total
    return m
  end
  local tab = job.tab
  if job.map == nil then m.empty = T.WORDS.none return m end        -- a place with no map of its own: nothing to read
  if job.missing or not (isTable(tab) and tab.ready) then
    m.empty, m.missing = T.WORDS.noData, true
    return m
  end
  m.total, m.world = tab.total, tab.world
  if tab.world > 0 then m.worldText = "+" .. tostring(tab.world) .. " " .. T.WORDS.world end
  local all = 0
  for _, c in ipairs(T.CATS) do all = all + countOf(tab, c) end
  m.shown = all
  local chip = state.chip
  if chip ~= "all" and countOf(tab, chip) == 0 then chip = "all" end      -- nothing of the chosen kind in this zone
  m.chip = chip
  -- (a zone with no item at all has no chip: its one sentence alone)
  if tab.total > 0 then
    m.chips[1] = { key = "all", label = T.LABELS.all, short = T.LABELS.all, n = all, on = chip == "all" }
  end
  for _, c in ipairs(T.CATS) do
    local n = countOf(tab, c)
    if n > 0 then
      m.chips[#m.chips + 1] = { key = c, label = T.LABELS[c], short = T.SHORT[c] or T.LABELS[c], n = n, on = chip == c }
    end
  end
  local outs = 0
  for _, g in ipairs(T.OUTS) do
    local n = groupTotal(tab, g)
    outs = outs + n
    if n > 0 then
      m.offs[#m.offs + 1] = { key = g, label = T.OUT_LABELS[g], short = T.OUT_SHORT[g] or T.OUT_LABELS[g], n = n,
        on = state.on[g] == true, tip = T.OUT_TIPS[g] }
    end
  end
  if opts.find and NS.HubShelfData.needle(opts.find) then
    local result = matches(tab, chip, opts.find)
    if #result.hits == 0 and job.itemsPartial then
      m.empty, m.missing = T.WORDS.partial, true
      return m
    end
    local hidden = #result.hits - #result.visible
    local reveal = hidden > 0 and opts.reveal == true
    local of = chip == "all" and all or countOf(tab, chip)
    m.rows = reveal and result.hits or result.visible
    m.found = { n = #m.rows, of = of + (reveal and hidden or 0), hidden = hidden, revealed = reveal }
    if hidden > 0 then
      m.found.summary = (reveal and ("Including " .. hidden .. " from ") or (hidden .. " hidden by ")) .. result.filters
      m.found.action = reveal and "Undo" or "Show matches"
    end
    return m
  end
  m.rows = viewRows(tab, chip)
  if #m.rows == 0 then
    if tab.total == 0 then m.empty = T.WORDS.none
    elseif all == 0 and outs > 0 then m.empty = T.WORDS.allOut
    elseif all == 0 then m.empty = T.WORDS.none
    else m.empty = T.WORDS.kind end
  end
  return m
end

-- the shown zone's key -> its ui map number (nil: a place with no map of its own), hidden (not known to be in Forever).
-- The shelf's own reading (HubShelfData's zoneOf / placeHidden): WikiPlaceData's zone, else DB's; the place rule.
function T.zoneOf(zone)
  if type(zone) ~= "string" or zone == "" then return nil, false end
  local z
  for _, P in ipairs({ NS.WikiPlaceData, NS.DB }) do
    if z == nil and isTable(P) and isFn(P.zone) then
      local ok, v = pcall(P.zone, zone)
      if ok and isTable(v) then z = v end
    end
  end
  local map = isTable(z) and tonumber(z.map) or tonumber(zone:match("^m(%d+)$"))
  local hidden = false
  local PD = NS.WikiPlaceData
  if isTable(PD) and isFn(PD.hidden) then
    local ok, h = pcall(PD.hidden, zone)
    hidden = ok and h == true
  end
  local W = NS.Wiki
  if not hidden and isTable(W) and isFn(W.hidden) then
    local ok, h = pcall(W.hidden, "place", zone)
    hidden = ok and h == true
  end
  return map, hidden
end

-- what the foot says (the prototype's words; the short one under T.WIDE)
-- (the side column shows a monster's page only, notes/hub-side-page.md: an item's page opens in the window, so the
-- prototype's "at the side" is not said)
T.HINT = "Mouse over: the game's own tooltip \194\183 Click: its page \194\183 Shift-click with chat open: link in chat"
T.HINT_SHORT = "Mouse over: tooltip \194\183 Click: its page \194\183 Shift-click: link in chat \194\183 Right-click: wiki"
T.LEFT_OUT = "left out:"
T.WIDE = 800

---------------------------------------------------------------------------------------------------------------
-- A row's words
---------------------------------------------------------------------------------------------------------------

local function money(c)
  local W = NS.Wiki
  if isTable(W) and isFn(W.money) then local ok, s = pcall(W.money, c) if ok and type(s) == "string" then return s end end
  c = tonumber(c)
  if not c then return nil end
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if k > 0 or #out == 0 then out[#out + 1] = k .. "c" end
  return concat(out, " ")
end
local function pct(v)
  local W = NS.Wiki
  if isTable(W) and isFn(W.pct) then local ok, s = pcall(W.pct, v) if ok and type(s) == "string" then return s end end
  v = tonumber(v)
  return v and (tostring(math.floor(v * 10 + 0.5) / 10) .. "%") or nil
end
T.money, T.pct = money, pct

function T.kindWord(row)
  if not isTable(row) then return "" end
  if row.cat == "quest" then return "Quest" end
  local WI = NS.WikiItem
  local c, s = tonumber(row.class), tonumber(row.subclass)
  if c == 12 then return "Item" end            -- the client's class "Quest" on a vendor's goods (review SI1)
  local cw = isTable(WI) and isTable(WI.CLASS) and WI.CLASS[c or -1] or nil
  local sub = isTable(WI) and isTable(WI.SUBCLASS) and WI.SUBCLASS[c or -1] or nil
  local sw = isTable(sub) and sub[s or -1] or nil
  if sw and sw ~= cw and not T.GENERIC[sw] then return sw end
  return cw or "Item"
end

local function nameOf(f) return f.name or ("creature " .. tostring(f.npc)) end

-- Same-named rows told apart (review SI2): the words of each thing that can differ, in this order; the first ones that
-- differ inside the group are used, one more at a time until every tag is its own; the item's id when nothing does.
local function classesWord(row)
  local WI, R = NS.WikiItem, NS.Rules
  local rec = isTable(WI) and isFn(WI.record) and WI.record(tonumber(row.id)) or nil
  local cl = isTable(rec) and isTable(rec.classes) and rec.classes or nil
  if not cl or #cl == 0 or #cl >= 9 then return "any class" end
  local names = {}
  for _, c in ipairs(cl) do
    local x = isTable(R) and isTable(R.CLASSES) and R.CLASSES[c] or nil
    names[#names + 1] = x and x.name or ("class " .. tostring(c))
  end
  return concat(names, ", ")
end
local TAG_WAYS = {
  function(r) local l = tonumber(r.reqLevel) return (l and l > 0) and ("level " .. tostring(l)) or "any level" end,
  classesWord,
  function(r)
    local WI = NS.WikiItem
    local w = isTable(WI) and isTable(WI.SLOT) and WI.SLOT[tonumber(r.slot) or 0] or nil
    return w or "no slot"
  end,
  function(r) local l = tonumber(r.itemLevel) return l and ("item level " .. tostring(l)) or "item level not known" end,
  function(r) return isTable(r.src) and nameOf(r.src) or "no source" end,
}
function T.tagGroup(grp)
  if not isTable(grp) or grp.tagged then return end
  grp.tagged = true
  local words = {}
  for i, r in ipairs(grp) do words[i] = {} end
  for _, way in ipairs(TAG_WAYS) do
    local vals, first, differs = {}, nil, false
    for i, r in ipairs(grp) do
      local ok, v = pcall(way, r)
      vals[i] = ok and tostring(v) or "?"
      if first == nil then first = vals[i] elseif vals[i] ~= first then differs = true end
    end
    if differs then
      for i in ipairs(grp) do words[i][#words[i] + 1] = vals[i] end
      local seen, unique = {}, true
      for i in ipairs(grp) do
        local k = concat(words[i], " \194\183 ")
        if seen[k] then unique = false end
        seen[k] = true
      end
      if unique then break end
    end
  end
  -- still alike (or nothing differs): the item's id after what was found
  local seen, count = {}, {}
  for i in ipairs(grp) do local k = concat(words[i], " \194\183 ") count[k] = (count[k] or 0) + 1 end
  for i, r in ipairs(grp) do
    local k = concat(words[i], " \194\183 ")
    if count[k] > 1 then words[i][#words[i] + 1] = "item " .. tostring(r.id) end
    r.tag = concat(words[i], " \194\183 ")
  end
end

-- kind: the item's kind in the client's words; chip: SOLD / DROP / SKIN / PICK; who: who sells or drops it here ("~ "
-- before a vendor only the original game records); tail: "+N" other sources; num: the vendor's price, or the drop's
-- chance ("~ 80%": the original game's number keeps its mark; "not known" for a drop nobody counted); numTone "gold"
-- (a price) | "dim" (no number) | nil; extra: "pays 2g" (what a vendor gives for a drop), "for 5" (a price for a stack)
function T.show(row)
  if not isTable(row) then return {} end
  if isTable(row.show) then return row.show end
  if isTable(row.same) then T.tagGroup(row.same) end
  local s = { kind = T.kindWord(row), tag = row.tag }
  local src = row.src
  if isTable(src) then
    s.chip = T.CHIP[src.how] or T.CHIP.kill
    local who = nameOf(src)
    if src.how == "sell" then
      local buy = tonumber(row.buy)
      if buy and buy > 0 then
        s.num, s.numTone = money(buy), "gold"
        local n = tonumber(row.buyCount)
        if n and n > 1 then s.extra = "for " .. tostring(n) end
      end
    else
      local chance = tonumber(src.chance)
      if row.out == "world" then
        -- a world drop: what the data says of it, not one creature of this zone (review MF2)
        who = T.WORDS.worldDrop
        local l = tonumber(row.worldLevel)
        if l then who = who .. ", " .. T.WORDS.level .. tostring(l) .. (row.worldUp and T.WORDS.andUp or "") end
      end
      if chance then
        s.num = pct(chance)
      else
        s.num, s.numTone = T.WORDS.noRate, "dim"
      end
      if tonumber(row.sell) and row.sell > 0 then s.extra = T.WORDS.pays .. money(row.sell) end
    end
    s.who = who
    if (tonumber(row.more) or 0) > 0 then s.tail = "+" .. tostring(row.more) end
  end
  row.show = s
  return s
end

-- every source of the item here, one line each (the row's own source first, as the job orders them: drops by rate,
-- then vendors by name), T.TIP_LINES at most and then "and N more"; then what a vendor pays; then what "~" means
function T.tip(row)
  local out = {}
  if not isTable(row) then return out end
  local from = isTable(row.from) and row.from or {}
  local shown = 0
  local function line(f)
    local t = (T.HOW[f.how] or T.HOW.kill) .. " " .. nameOf(f)
    if f.how == "sell" then
      if tonumber(f.stock) then t = t .. " \194\183 " .. tostring(f.stock) .. " in stock"
      elseif f.limited then t = t .. " \194\183 limited stock" end
    elseif tonumber(f.chance) then
      t = t .. " \194\183 " .. pct(f.chance)
    else
      t = t .. " \194\183 rate " .. T.WORDS.noRate
    end
    out[#out + 1] = { text = t }
    shown = shown + 1
  end
  if isTable(row.src) then line(row.src) end
  for _, f in ipairs(from) do
    if shown >= T.TIP_LINES then break end
    if f ~= row.src then line(f) end
  end
  if #from > shown then out[#out + 1] = { text = "and " .. tostring(#from - shown) .. " more here", dim = true } end
  local buy = tonumber(row.buy)
  if (tonumber(row.sellers) or 0) > 0 and buy and buy > 0 then
    local n = tonumber(row.buyCount)
    out[#out + 1] = { text = "A vendor asks " .. money(buy) .. ((n and n > 1) and (" for " .. tostring(n)) or ""), dim = true }
  end
  if tonumber(row.sell) and row.sell > 0 then
    out[#out + 1] = { text = "A vendor pays " .. money(row.sell), dim = true }
  elseif row.noSale then
    out[#out + 1] = { text = "No vendor buys it", dim = true }
  end
  if row.world then
    local l = tonumber(row.worldLevel)
    out[#out + 1] = { text = "A world drop" .. (l and (", " .. T.WORDS.level .. tostring(l) .. (row.worldUp and T.WORDS.andUp or "")) or ""),
      dim = true }
  end
  return out
end

return T
