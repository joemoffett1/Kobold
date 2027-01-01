-- Live deals for Auction House > Kobold > Disenchant.
-- Reads the auction house's own gear list, cheapest first, a page at a time,
-- and keeps only gear that disenchants for more than its lowest buyout. The
-- list is built from what the auction house says now, never from a saved scan.
-- Queries only: nothing here buys, bids, posts or cancels, and nothing is saved.
local N, V = KoboldsShinyNS, KoboldsShinyVariants
if not (N and N.auction and V and C_Timer and C_AuctionHouse) then return end
local A, AH = N.auction, C_AuctionHouse
local floor, ceil, max = math.floor, math.ceil, math.max

local REPEAT = 120      -- seconds between two readings of the gear list
local PAGE_WAIT = 10    -- seconds to wait for one page
local CHUNK = 150       -- browse rows looked at per step
local STEP = 0.05       -- seconds between steps
local KEEP = 300        -- seconds a row lives when a reading could not finish
local MAX_PAGES = 400

local L = { rows = {}, rev = 0, pass = false, ended = false, passes = 0, count = 0, failed = false }
A.live = L

local function call(fn, ...)
  if type(fn) ~= "function" then return end
  local ok, value = pcall(fn, ...)
  if ok then return value end
end

-- The Disenchant list, only while it is the thing on screen.
local function view()
  local page = N.ahPage and N.ahPage()
  local f = page and page.market and page.live
  if not (f and N.ahShown() and f:IsShown() and KoboldsShinyScan_AtAuctionHouse()) then return end
  if page.review and (page.review:IsShown() or page.review.pending) then return end
  return f
end

function L.on() return not L.failed and N.settings().ahLive ~= false end

-- A purchase and its lookups always go first. The gear list is only asked
-- for while both buy controls rest and the last click is a second old.
local BUSY = { checking = true, loading = true, browse = true, search = true, more = true, settling = true,
  waiting = true, buying = true }
local function quiet(f)
  if KoboldsShinyScan_Progress() or (InCombatLockdown and InCombatLockdown()) then return false end
  for _, q in ipairs({ f.direct, f.peek }) do
    if q.pending or (q:IsShown() and BUSY[q.phase]) then return false end
  end
  local acted = f.direct.acted
  if acted and GetTime() - acted < 1 then return false end
  return not AH.IsThrottledMessageSystemReady or call(AH.IsThrottledMessageSystemReady) == true
end

local function touch()
  L.rev = L.rev + 1
  if N.ahPriceChanged then N.ahPriceChanged() end
end

-- The same browse the Gear only scan sends: armour and weapons, uncommon and better, cheapest first.
local function query()
  local order = Enum and Enum.AuctionHouseSortOrder or {}
  local filter = Enum and Enum.AuctionHouseFilter or {}
  local class = Enum and Enum.ItemClass or {}
  return {
    searchString = "",
    sorts = { { sortOrder = order.Price or 0, reverseSort = false }, { sortOrder = order.Name or 1, reverseSort = false } },
    filters = { filter.UncommonQuality or 8, filter.RareQuality or 9, filter.EpicQuality or 10,
      filter.LegendaryQuality or 11, filter.ArtifactQuality or 12 },
    itemClassFilters = { { classID = class.Weapon or 2 }, { classID = class.Armor or 4 } },
  }
end

-- What the materials are worth decides every row. A purchase changes none of it.
local function priceSig()
  local items = N.realmItems()
  local parts = { tostring(N.settings().deSalvager == true), tostring((N.deAuctionRevision())),
    tostring(N.state("Enchanting").ctx.opts.cut), items[279985] or "" }
  for _, id in ipairs(N.DE_MATS) do parts[#parts + 1] = items[id] or "" end
  return table.concat(parts, "|")
end

-- The most one copy may cost: a whole copper under what it disenchants for. false when it has no price.
local function worth(p, id)
  local w = p.worth[id]
  if w == nil then
    local value, known = N.deValue(id, N.state("Enchanting").ctx, { salvager = N.settings().deSalvager == true })
    if value and known then
      if math.abs(value - floor(value + 0.5)) < 1e-7 then value = floor(value + 0.5) end
      w = max(0, ceil(value) - 1)
    else
      w = false
      if value then p.unpriced = true end
    end
    p.worth[id] = w
  end
  return w
end

-- One row of the browse: an item key, its cheapest buyout and how many are listed.
local function take(p, b, again)
  local key = type(b) == "table" and b.itemKey
  local id = type(key) == "table" and key.itemID
  if type(id) ~= "number" or id <= 0 or (key.battlePetSpeciesID or 0) ~= 0 then return end
  local suffix = tonumber(key.itemSuffix) or 0
  if not again then
    local k = id .. ":" .. tostring(key.itemLevel or 0) .. ":" .. suffix
    if p.keys[k] then return end
    p.keys[k] = true
    p.count = p.count + 1
    p.fresh = p.fresh + 1
  end
  local low, qty = tonumber(b.minPrice) or 0, tonumber(b.totalQuantity) or 0
  if low <= 0 or qty <= 0 then return end
  low = ceil(low)
  local can, pending = N.deCanPrice(id)
  if not can then
    if pending and not again then p.later[#p.later + 1] = b end
    return
  end
  local most = worth(p, id)
  if not most or low > most then return end
  local link = b.itemLink or b.sampleItemLink or b.appearanceLink
  if type(link) ~= "string" or not link:find("item:", 1, true) then link = nil end
  local roll, label, valid = V.identify(id, link, b.itemName, key)
  if roll == "?" then
    -- The server's own suffix still finds the listing. Its name comes with the live answer.
    if suffix == 0 then return end
    roll, label, valid = tostring(suffix), nil, nil
  end
  local rk = roll and (id .. ":" .. roll) or id
  local now = GetTime()
  local old = L.rows[rk]
  if old and old.pass == p.n and not old.full then
    -- A second key of the same roll in this reading: the cheaper one leads.
    old.listed = old.listed + qty
    if low < old.lines[1][1] then old.lines[1][1], old.key = low, key end
    old.quote = nil
    return
  end
  if old and old.full and old.lines[1][1] == low and old.listed == qty then
    old.pass, old.at = p.n, now   -- the browse agrees with the offers already checked
    return
  end
  L.rows[rk] = { item = id, key = key, lines = { { low, 1 } }, listed = qty, full = false, variant = roll,
    roll = roll and { name = label, link = valid, query = suffix ~= 0 and suffix or nil } or nil,
    at = now, pass = p.n }
  p.found = p.found + 1
end

local function results()
  local list = call(AH.GetBrowseResults)
  return type(list) == "table" and list or nil
end

-- An event either carries the rows it added, or says "read the list". The
-- list only grows while one browse is paged, so the rows already taken are
-- skipped by position. A shorter list is a new one: take all of it.
local function absorb(p, list, whole)
  if type(list) ~= "table" then return end
  local from = 1
  if whole then
    if #list >= p.read then from = p.read + 1 end
    p.read = #list
  end
  for i = from, #list do p.queue[#p.queue + 1] = list[i] end
end

local function finish(p, full)
  local now = GetTime()
  L.pass, L.ended, L.passes = false, now, L.passes + 1
  L.unpriced = p.unpriced and p.found == 0
  full = full and p.restarts == 0
  for rk, row in pairs(L.rows) do
    -- A complete list that no longer has a row means it is sold. An
    -- unfinished one proves nothing, so its rows only age out.
    if (full and row.pass ~= p.n and row.at < p.started) or (not full and now - row.at > KEEP) then L.rows[rk] = nil end
  end
  if p.later[1] then
    -- Gear the game had no data for yet. Look once more when it has had time to load.
    local n = p.n
    C_Timer.After(1.5, function()
      if L.passes ~= n or L.pass then return end
      for _, b in ipairs(p.later) do take(p, b, true) end
      touch()
    end)
  end
  touch()
end

local function begin()
  L.pass = { n = L.passes + 1, started = GetTime(), phase = "send", page = 0, queue = {}, at = 1, keys = {}, worth = {},
    later = {}, count = 0, found = 0, fresh = 0, stale = 0, restarts = 0, read = 0, broken = false, unpriced = false,
    silent = false }
end

local function send(p)
  local first = p.phase == "send"
  p.phase, p.sent, p.page = "wait", GetTime(), p.page + 1
  L.sending = true
  local ok
  if first then ok = pcall(AH.SendBrowseQuery, query()) else ok = pcall(AH.RequestMoreBrowseResults) end
  L.sending = false
  if not ok and L.pass == p then finish(p, false) end
end

-- AUCTION_HOUSE_BROWSE_RESULTS_UPDATED (read the list) and ..._ADDED (the rows added).
function L.onBrowse(added)
  local p = L.pass
  if not (p and p.phase == "wait") then return end
  p.fresh, p.silent = 0, false
  if type(added) == "table" then absorb(p, added) else absorb(p, results(), true) end
  p.phase = "got"
end

local function step()
  local f = view()
  if not (f and L.on()) then return false end
  local p, now = L.pass, GetTime()
  if not p then
    if (not L.ended or now - L.ended >= REPEAT) and quiet(f) then begin() end
    return true
  end
  if p.at <= #p.queue then
    local n = 0
    while p.at <= #p.queue and n < CHUNK do
      take(p, p.queue[p.at])
      p.at, n = p.at + 1, n + 1
    end
    if p.at > #p.queue then
      p.queue, p.at = {}, 1
      touch()
    end
    return true
  end
  if p.phase == "wait" then
    if now - p.sent >= PAGE_WAIT then
      p.fresh, p.silent = 0, true
      absorb(p, results(), true)   -- last look, in case the rows came without their event
      p.phase = "got"
    end
  elseif p.phase == "got" then
    p.stale = p.fresh > 0 and 0 or p.stale + 1
    local full = call(AH.HasFullBrowseResults)
    if p.broken then
      -- Another browse replaced the list this reading was paging through. Start over, a few times at most.
      p.restarts = p.restarts + 1
      if p.restarts > 3 then return finish(p, false) or true end
      p.phase, p.page, p.keys, p.stale, p.read, p.broken = "send", 0, {}, 0, 0, false
    elseif p.silent and p.fresh == 0 then finish(p, false)   -- the page never came
    elseif full == true then finish(p, true)
    elseif full == nil or type(AH.RequestMoreBrowseResults) ~= "function" or p.stale >= 3 or p.page >= MAX_PAGES then
      finish(p, false)
    else p.phase = "more" end
  elseif quiet(f) then
    send(p)
  end
  return true
end

local ticking = false
local function tick()
  ticking = false
  local ok, more = pcall(step)
  if not ok then
    -- One error ends live reading for this session. The saved-scan list still works.
    L.failed, L.pass = true, false
    N.say("Live deals stopped: " .. tostring(more))
    touch()
    return
  end
  if more then L.wake() end
end
function L.wake()
  if ticking or not L.on() then return end
  ticking = true
  C_Timer.After(STEP, tick)
end

function L.enable(on)
  -- On is the default, so only "off" is written down.
  if on then N.settings().ahLive = nil else N.settings().ahLive = false end
  if not on then L.pass = false end
  L.ended = false
  touch()
  if on then L.wake() end
end

-- The buy controls just read every offer of one roll. Those are the row's exact prices now.
function L.note(r, key, lines)
  if not r or not key or not L.on() then return end
  local suffix = tonumber(key.itemSuffix) or 0
  local row = L.rows[r.key]
  if not row then
    -- A live answer can give an unnamed suffix its name, and with it a new row key.
    for rk, other in pairs(L.rows) do
      if other.item == r.item and other.key and (tonumber(other.key.itemSuffix) or 0) == suffix
          and suffix ~= 0 then
        L.rows[rk] = nil
        row = other
        break
      end
    end
  end
  local tiers, total = {}, 0
  for _, line in ipairs(lines) do
    local last = tiers[#tiers]
    if last and last[1] == line[1] then last[2] = last[2] + line[2] else tiers[#tiers + 1] = { line[1], line[2] } end
    total = total + line[2]
  end
  if total == 0 then
    -- Every copy is bought or gone.
    L.rows[r.key] = nil
    if row then touch() end
    return
  end
  row = row or { item = r.item, pass = L.pass and L.pass.n or L.passes }
  row.key, row.lines, row.listed, row.full, row.at, row.quote = key, tiers, total, true, GetTime(), nil
  row.variant = r.variant
  row.roll = r.variant and { name = r.searchName, link = r.link, query = suffix ~= 0 and suffix or nil } or nil
  L.rows[r.key] = row
  touch()
end

-- The rows in the shape the Disenchant list is built from (LedgerAuction.lua's own book).
function L.book()
  local sig = priceSig()
  if L.sig ~= sig then
    L.sig = sig
    for _, row in pairs(L.rows) do row.quote = nil end
    if L.pass then L.pass.worth = {} end
    L.cache = nil
  end
  if L.cache and L.cache.rev == L.rev then
    L.cache.log, L.cache.info = N.deAuctionRevision()
    return L.cache
  end
  local book = { rows = {}, byKey = {}, cut = N.state("Enchanting").ctx.opts.cut, missing = 0, profitable = 0, minimum = 0,
    live = true, rev = L.rev }
  for _, row in pairs(L.rows) do
    local r = row.quote
    if r == nil then
      r = A.buyQuote(row) or false
      if r then r.live, r.liveKey, r.seen = true, row.key, row.at end
      row.quote = r
    end
    if r and r.value then
      book.rows[#book.rows + 1] = r
      book.byKey[r.key] = r
      if r.profit and r.profit > 0 then book.profitable = book.profitable + 1 end
      if r.minimum then book.minimum = book.minimum + 1 end
    end
  end
  book.log, book.info = N.deAuctionRevision()
  L.cache = book
  return book
end

local function ago(seconds)
  seconds = max(0, floor(seconds))
  return seconds < 60 and (seconds .. "s") or (floor(seconds / 60) .. "m")
end

-- One line for the header: what the list is made of right now.
function L.status()
  if L.failed then return "Live stopped" end
  local n = L.cache and L.cache.rev == L.rev and L.cache.profitable or nil
  local p = L.pass
  if L.unpriced then return "Click Materials first" end
  if p then return "Reading\226\128\166 " .. (n or 0) .. " deals" end
  if not L.ended then return "Starting\226\128\166" end
  return (n or 0) .. " deals \194\183 " .. ago(GetTime() - L.ended) .. " ago"
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg)
  if event == "AUCTION_HOUSE_CLOSED" then
    L.rows, L.pass, L.ended, L.cache = {}, false, false, nil
    L.rev = L.rev + 1
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
    if L.pass and L.pass.phase == "wait" then finish(L.pass, false) end
  else
    L.onBrowse(arg)
  end
end)
for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_CLOSED" }) do
  pcall(events.RegisterEvent, events, event)
end

-- The client holds one browse list. A browse that is not this file's own (a scan, the Buy tab, another addon)
-- replaces it, so the reading under way starts over. A post-hook: the call itself is untouched.
if type(hooksecurefunc) == "function" and type(AH.SendBrowseQuery) == "function" then
  pcall(hooksecurefunc, AH, "SendBrowseQuery", function()
    if not L.sending and L.pass then L.pass.broken = true end
  end)
end
