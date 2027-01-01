if KoboldsShinyDataError then return end
-- KoboldsShiny (prototype)
-- Records, per item, the first price tiers of the auction house with the quantity at each, so one unit posted
-- at 1 copper can no longer pass for "the price". Written from Blizzard's API documentation only. The first
-- in-game runs timed out on items the client had not loaded yet, so the scan now loads each item's data before
-- searching it, and logs an outcome per item.

local MAX_TIERS = 40        -- price tiers kept per item: deep enough to price buying a few thousand of a common material
local ITEM_TIMEOUT = 3      -- seconds to wait for one item's results before moving on (answers take about 0.1 s)
local LOAD_TIMEOUT = 3      -- seconds to wait for the client to load an item's data before skipping it
local PRELOAD_AHEAD = 20    -- items whose data is requested ahead of the one being searched
local THROTTLE_GIVE_UP = 30 -- seconds to wait for the server to accept the next search before stopping
local POLL = 0.1            -- seconds between checks of the throttle / timeout
local PROGRESS_EVERY = 25   -- items between progress lines
local DAY_ZERO = 1577836800 -- 2020-01-01 00:00 UTC, the day origin the web page uses

local AH = C_AuctionHouse
local variants = KoboldsShinyVariants

-- Cheapest first, so that if the server only sends a first page it is the page the ladder needs.
-- Price is documented as 0; the fallback covers a client where the enum table is missing.
local SORTS = { {
  sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0,
  reverseSort = false,
} }

local ahOpen = false
local scan = nil       -- state of the running scan, nil when idle
-- The running scan, or the last one of this session, for Kobold's auction house page: { ids, label, total, done,
-- running, how, started, state = { [item id] = "found" | "empty" | "timeout" } } (no state = not reached yet).
local lastRun = nil
local quick = nil      -- state of the running quick scan (whole auction house, or gear by browsing), nil when idle
local Q = {}           -- the quick scan's functions, filled in further down (progress, stop, start, wait, event handlers)

local function say(msg)
  print("|cff66ccffKoboldScan|r " .. msg)
end

-- "%d" can overflow above 2^31 on some Lua builds; "%.0f" prints any whole number.
local function int(n)
  return string.format("%.0f", n)
end

local function today()
  return math.floor((time() - DAY_ZERO) / 86400)
end

-- ---- one auction house: a realm and a faction ---------------------------------------------------------------
-- Horde and Alliance have separate auction houses on a Forever realm (owner, 2026-11-22), so everything saved
-- about an auction house (prices, price history, the wait after a whole-house scan, the tracking of your own
-- auctions) is kept per realm AND faction. KoboldsShinyHouse is the one place that knows where:
--   t[<realm>]                 the table of the faction its `faction` field names ("Alliance" / "Horde"): the first
--                              faction that saved anything on the realm
--   t[<realm>/<faction>]       the other faction's table
-- t is KoboldsShinyDB.realms (scans) or KoboldsShinyDB.sales (Sales.lua). A table under the realm's name with no
-- `faction` is from before the change. It is left where it is and given to the faction that scanned it. The saved
-- prices do not say who scanned them, so "seen" (`claimed` = "<time>;seen") takes a sign that ties a character to
-- this auction house: every auction still open in the realm's old sales tracking names the character that posted
-- it (`open[..].who`), and a profession list the collector saved names its character AND that character's faction
-- in one record (`collect.recipes[..].who` / `.player`). When every such character is known and they are all of
-- one faction, the old tables are that faction's. Anything less (no open auction, a character with no saved
-- profession list, both factions) and they go to the first character that loads them ("<time>;first"). Records
-- that only say "a character of this faction was online" (trainers, vendors, the Legacy record, each rewritten
-- by whoever came last) are NOT counted. Both tables are given away in the same moment, so prices and sales
-- cannot go to different factions; one chat line says who got them, and /koboldscan faction move hands them to
-- the other faction (`claimed` = "<time>;moved").
-- While the game names no faction for the character (nil, "", "Neutral") nothing saved is read, written or given
-- away: what would be saved is held in memory (`held`) and filed in the faction's table once the game names it,
-- in this session. It is never filed for another character.
KoboldsShinyHouse = {}
local FACTIONS = { Alliance = true, Horde = true }
local OTHER = { Alliance = "Horde", Horde = "Alliance" }

local function houseOf()
  local realm = (GetRealmName and GetRealmName()) or "Unknown"
  local ok, faction = pcall(function() return (UnitFactionGroup("player")) end)
  return realm, (ok and FACTIONS[faction]) and faction or nil
end

-- The faction of the characters whose auctions the old sales tracking of this realm still lists, or nil when that
-- cannot be told for certain (see above).
local function seenFaction(realm)
  local db = type(KoboldsShinyDB) == "table" and KoboldsShinyDB or nil
  local sales = db and type(db.sales) == "table" and db.sales[realm] or nil
  local open = type(sales) == "table" and sales.open or nil
  local recs = db and type(db.collect) == "table" and db.collect.recipes or nil
  if type(open) ~= "table" or type(recs) ~= "table" then return nil end
  local side = {}   -- "<name>-<realm>" -> faction; false when two lists disagree
  for _, rec in pairs(recs) do
    if type(rec) == "table" and type(rec.who) == "string" and type(rec.player) == "string" then
      local faction, where = rec.player:match("^(%a+);[^;]*;(.*)$")   -- the collector's "faction;level;realm"
      if FACTIONS[faction] and where == realm then
        if side[rec.who] == nil then side[rec.who] = faction elseif side[rec.who] ~= faction then side[rec.who] = false end
      end
    end
  end
  local owner
  for _, a in pairs(open) do
    local faction = type(a) == "table" and type(a.who) == "string" and side[a.who .. "-" .. realm] or nil
    if not faction or (owner and owner ~= faction) then return nil end   -- somebody unknown, or both factions
    owner = faction
  end
  return owner
end

-- Gives this realm's tables from before the change to a faction (see above). mine = the character's faction.
local function claimOld(realm, mine)
  local db = type(KoboldsShinyDB) == "table" and KoboldsShinyDB or nil
  local owner, why
  for _, name in ipairs({ "realms", "sales" }) do
    local base = db and type(db[name]) == "table" and db[name][realm] or nil
    if type(base) == "table" and not FACTIONS[base.faction] then
      if not owner then
        owner = seenFaction(realm)
        why = owner and "seen" or "first"
        owner = owner or mine
      end
      base.faction = owner
      base.claimed = string.format("%.0f", (time and time()) or 0) .. ";" .. why
    end
  end
  if owner then
    say("Auction prices saved on " .. tostring(realm) .. " before this update now belong to the " .. owner .. " auction house ("
      .. (why == "seen" and ("the auctions tracked there were a " .. owner .. " character's") or "the faction of the first character to load them; the addon could not tell who scanned them")
      .. "). If that is wrong, /koboldscan faction move hands them to the " .. OTHER[owner] .. " auction house.")
  end
end

-- What was saved while the game named no faction, kept in memory only: held[t][realm] = a table shaped like
-- t[<house>]. heldNote is the note of a scan (KoboldsShinyDB.lastScan) stamped in that time.
local held = setmetatable({}, { __mode = "k" })
local heldNote = nil
local LISTS = { events = true, done = true, hints = true, log = true }
local SUMS = { posted = true, postedQty = true, sold = true, soldQty = true, expired = true, expiredQty = true, cancelled = true, cancelledQty = true }

-- Moves everything in src (held) into dest (the faction's own table). src and its inner tables stay, emptied: a
-- scan that started while the faction was unknown may still write to them, and that is moved at the next look.
local function pour(dest, src)
  for k, v in pairs(src) do
    if type(v) ~= "table" then
      dest[k], src[k] = v, nil
    else
      local d = dest[k]
      if type(d) ~= "table" then
        d = {}
        dest[k] = d
      end
      if LISTS[k] then
        for _, x in ipairs(v) do d[#d + 1] = x end
      elseif k == "hist" then   -- one reading per item and day: added to the days already there (Sales.lua)
        local record = type(KoboldsShinyHistory) == "table" and KoboldsShinyHistory.record or nil
        for id, text in pairs(v) do
          if record and d[id] ~= nil then
            for day, low, qty in tostring(text):gmatch("(%d+):(%d+):(%d+)") do
              pcall(record, dest, id, tonumber(day), tonumber(low), tonumber(qty))
            end
          else
            d[id] = text
          end
        end
      else
        for id, x in pairs(v) do
          local old = d[id]
          if k == "items" and type(x) == "table" and type(old) == "table" then   -- sales counts of one item: add up
            for f, n in pairs(x) do
              if SUMS[f] and type(n) == "number" and type(old[f]) == "number" then old[f] = old[f] + n else old[f] = n end
            end
          else
            d[id] = x
          end
        end
      end
      for id in pairs(v) do v[id] = nil end
    end
  end
end

-- The game now names the faction: what was held for this realm goes into the faction's table t[key].
local function fileHeld(t, realm, key, mine)
  local h = held[t] and held[t][realm] or nil
  if h then
    if type(t[key]) ~= "table" then
      h.faction = mine
      t[key] = h              -- the same table, so a scan still running goes on writing to the right place
      held[t][realm] = nil
    else
      pour(t[key], h)
    end
  end
  if heldNote then
    if heldNote.realm == realm then heldNote.faction = mine end
    heldNote = nil
  end
end

-- The key of this character's auction house in t, its faction and the realm. The key and the faction are nil
-- when the game names no faction (or t is no table): then no saved table is this character's.
local function houseKey(t)
  local realm, mine = houseOf()
  if not mine or type(t) ~= "table" then return nil, nil, realm end
  claimOld(realm, mine)
  local key = realm
  local base = t[realm]
  if type(base) == "table" and FACTIONS[base.faction] and base.faction ~= mine then key = realm .. "/" .. mine end
  fileHeld(t, realm, key, mine)
  return key, mine, realm
end

-- Settles whose the realm's tables from before the change are, if that is still open. The collector calls it
-- before it saves anything about this character, so the character's own records never count as a sign of who
-- scanned the old prices.
function KoboldsShinyHouse.claim()
  local realm, mine = houseOf()
  if mine then claimOld(realm, mine) end
end

-- This character's auction-house table in t, or nil when nothing was saved for it. Creates nothing. Without a
-- faction: only what this character saved in this session (held), never a faction's table.
function KoboldsShinyHouse.peek(t)
  if type(t) ~= "table" then return nil end
  local key, _, realm = houseKey(t)
  local store
  if key then store = t[key] else store = held[t] and held[t][realm] or nil end
  return type(store) == "table" and store or nil
end

-- The same, made when it is not there yet. Without a faction it is a table held in memory (see above).
function KoboldsShinyHouse.open(t)
  if type(t) ~= "table" then return nil end
  local key, mine, realm = houseKey(t)
  if not key then
    if not held[t] then held[t] = {} end
    if type(held[t][realm]) ~= "table" then held[t][realm] = {} end
    return held[t][realm]
  end
  if type(t[key]) ~= "table" then t[key] = { faction = mine } end
  return t[key]
end

-- Whether a saved note about a scan (KoboldsShinyDB.lastScan) is about this character's auction house. A note from
-- before the change names no house and counts. A note that names a faction is nobody's while the game names none.
function KoboldsShinyHouse.mine(rec)
  if type(rec) ~= "table" then return false end
  local realm, mine = houseOf()
  if rec.realm ~= nil and rec.realm ~= realm then return false end
  if rec == heldNote then return true end   -- this character's own scan of this session, faction not yet named
  if rec.faction ~= nil and rec.faction ~= mine then return false end
  return true
end

-- Writes whose auction house a note about a scan is about. "?" = the game named no faction then; the faction is
-- filled in when the game names it in this session, and until then the note is no other character's.
local function stampHouse(rec)
  local realm, mine = houseOf()
  rec.realm, rec.faction = realm, mine or "?"
  heldNote = (not mine) and rec or nil
  return rec
end
KoboldsShinyHouse.stamp = stampHouse

-- /koboldscan faction [move | swap]: who has which saved prices on this realm, and handing them to the other
-- faction when the addon gave the prices from before the update to the wrong one. It only re-labels the saved
-- tables (prices, and the sales tracking when it is the same faction's): nothing is deleted and nothing is sent
-- to the game. busy = a scan is running (it writes into the table it started with).
local function factionCommand(arg, busy)
  local realm = houseOf()
  local db = type(KoboldsShinyDB) == "table" and KoboldsShinyDB or {}
  local function n(store, field)
    local c = 0
    for _ in pairs(type(store) == "table" and type(store[field]) == "table" and store[field] or {}) do c = c + 1 end
    return c
  end
  local function prices(c) return c .. (c == 1 and " item price" or " item prices") end
  -- the realm's table of db[name], whose it is, the other faction and the other faction's table
  local function pair(name)
    local t = type(db[name]) == "table" and db[name] or nil
    local base = t and t[realm] or nil
    if type(base) ~= "table" or not FACTIONS[base.faction] then return nil end
    local other = OTHER[base.faction]
    local second = t[realm .. "/" .. other]
    return t, base, other, type(second) == "table" and second or nil
  end
  local t, base, other, second = pair("realms")
  local st, sbase, _, ssecond = pair("sales")
  local from = (base or sbase or {}).faction
  if not from then
    say("No saved auction prices on " .. tostring(realm) .. " belong to a faction yet, so there is nothing to hand over.")
    return
  end
  if sbase and sbase.faction ~= from then st, sbase, ssecond = nil, nil, nil end   -- the sales tracking is the other way round already: left alone
  local how = base and tostring(base.claimed or ""):match(";(%a+)$") or nil
  local mineN, otherN = n(base, "items"), n(second, "items")
  if arg == "" then
    say("On " .. tostring(realm) .. ": the " .. from .. " auction house has " .. prices(mineN)
      .. ((how == "seen" and " (saved before the update; given to it because the auctions tracked there were a " .. from .. " character's)")
        or (how == "first" and " (saved before the update; given to it because a " .. from .. " character loaded them first)")
        or (how == "moved" and " (handed to it with /koboldscan faction move)") or "")
      .. ", the " .. other .. " auction house has " .. prices(otherN) .. ".")
    say("/koboldscan faction move hands the " .. from .. " prices and sales tracking to the " .. other .. " auction house. Nothing is deleted, and the same command hands them back.")
    return
  end
  if arg ~= "move" and arg ~= "swap" then
    say("Usage: /koboldscan faction (who has which prices on this realm) | faction move (hand them to the other faction) | faction swap (exchange the two factions' prices).")
    return
  end
  if busy then
    say("A scan is running. Stop it first (/koboldscan stop), then type the command again. Nothing was changed.")
    return
  end
  local otherHas = otherN > 0 or n(ssecond, "items") > 0 or n(ssecond, "open") > 0
  if otherHas and arg ~= "swap" then
    say("The " .. other .. " auction house on " .. tostring(realm) .. " already has " .. prices(otherN) .. " of its own. Nothing was changed.")
    say("/koboldscan faction swap exchanges the two: " .. other .. " would get the " .. prices(mineN) .. " " .. from .. " has now, and " .. from .. " would get " .. other .. "'s.")
    return
  end
  for _, x in ipairs({ { t, second }, { st, ssecond } }) do   -- nothing may be in the way of a table that moves
    if x[1] and x[2] and x[1][realm .. "/" .. from] ~= nil then
      say("The saved data for " .. tostring(realm) .. " is not in the shape this command expects. Nothing was changed.")
      return
    end
  end
  local stamp = string.format("%.0f", (time and time()) or 0) .. ";moved"
  for _, x in ipairs({ { t, base, second }, { st, sbase, ssecond } }) do
    local tab, b, s2 = x[1], x[2], x[3]
    if tab and b then
      b.faction, b.claimed = other, stamp
      if s2 then
        tab[realm .. "/" .. other] = nil
        s2.faction = from
        tab[realm .. "/" .. from] = s2
      end
    end
  end
  say("Done. On " .. tostring(realm) .. " the " .. prices(mineN) .. " the " .. from .. " auction house had now belong to the " .. other .. " auction house"
    .. (otherHas and (", and the " .. prices(otherN) .. " " .. other .. " had now belong to " .. from) or "")
    .. ((sbase or ssecond) and ". The sales tracking went with them." or ".")
    .. " Nothing was deleted; /koboldscan faction " .. (otherHas and "swap exchanges" or "move hands") .. " them back.")
  local ns = KoboldsShinyNS   -- Kobold reads the prices again
  if type(ns) == "table" then
    if type(ns.bump) == "function" then pcall(ns.bump) end
    if type(ns.refreshSoon) == "function" then pcall(ns.refreshSoon, 0.2) end
  end
end

-- The saved table for this character's auction house (realm and faction), created on first use. Never wiped:
-- partial scans add to it.
local function realmStore()
  if type(KoboldsShinyDB) ~= "table" then KoboldsShinyDB = {} end
  local db = KoboldsShinyDB
  db.v = 1
  if type(db.realms) ~= "table" then db.realms = {} end
  local store = KoboldsShinyHouse.open(db.realms)
  if type(store.items) ~= "table" then store.items = {} end
  return store
end

-- ---- vendor values ---------------------------------------------------------------------------------------
-- What a vendor pays for an item, as the client reports it (the 11th value of C_Item.GetItemInfo, the same
-- number the item's tooltip shows). Kept for the whole account under KoboldsShinyDB.sell[item id]; the
-- Kobold lays it over the values it shipped with. A value that differs from the one read before is written to
-- KoboldsShinyDB.sellLog as "<day>;<item id>;<before>;<now>" (the newest 300 are kept).
local SELL_LOG_MAX = 300
local sellVersion = 0
function KoboldsShinyScan_NoteSell(itemID, price)
  if type(itemID) ~= "number" or type(price) ~= "number" or price < 0 then return false end
  if type(KoboldsShinyDB) ~= "table" then KoboldsShinyDB = {} end
  local db = KoboldsShinyDB
  if type(db.sell) ~= "table" then db.sell = {} end
  local old = db.sell[itemID]
  if old == price then return false end
  db.sell[itemID] = price
  sellVersion = sellVersion + 1
  if type(old) == "number" then
    if type(db.sellLog) ~= "table" then db.sellLog = {} end
    local log = db.sellLog
    log[#log + 1] = int(today()) .. ";" .. int(itemID) .. ";" .. int(old) .. ";" .. int(price)
    while #log > SELL_LOG_MAX do table.remove(log, 1) end
  end
  return true
end
-- goes up with every new or changed value, so Kobold knows when to read them again
function KoboldsShinyScan_SellVersion()
  return sellVersion
end

-- Reads the vendor value of an item whose data the client has loaded. True when it was new or different.
local function readSell(itemID)
  if not (C_Item and C_Item.GetItemInfo) then return false end
  local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(C_Item.GetItemInfo, itemID)
  if ok and name and type(sell) == "number" then return KoboldsShinyScan_NoteSell(itemID, sell) end
  return false
end

-- What the client already knows about an item: is its data cached, and does the auction house know whether it
-- is a commodity. The leading suspicion for silent timeouts is that a search is dropped unless this is known,
-- so the scan logs it per item. A later "wait for item data, then search" strategy would test these two values.
local function itemFacts(itemID, key)
  local cached, kind = "?", "?"
  if C_Item and C_Item.IsItemDataCachedByID then
    local ok, value = pcall(C_Item.IsItemDataCachedByID, itemID)
    if ok then cached = value and "yes" or "no" end
  end
  if AH.GetItemKeyInfo then
    local ok, info = pcall(AH.GetItemKeyInfo, key)
    if ok then kind = (type(info) ~= "table" and "unknown") or (info.isCommodity and "commodity") or "item" end
  end
  return cached, kind
end

-- tiers maps unit price -> quantity, which is what merges listings at the same price.
local function addTier(tiers, price, qty)
  tiers[price] = (tiers[price] or 0) + qty
end

-- Both readers return how many result rows the client holds, and whether that was the full list.
local function readCommodity(itemID, tiers)
  local n = AH.GetNumCommoditySearchResults(itemID) or 0
  for i = 1, n do
    local r = AH.GetCommoditySearchResultInfo(itemID, i)
    if r and r.unitPrice and r.quantity and r.quantity > 0 then
      addTier(tiers, r.unitPrice, r.quantity)
    end
  end
  return n, n == 0 or AH.HasFullCommoditySearchResults(itemID)
end

local function readItems(itemKey, tiers)
  local n = AH.GetNumItemSearchResults(itemKey) or 0
  local groups
  for i = 1, n do
    local r = AH.GetItemSearchResultInfo(itemKey, i)
    local qty = r and r.quantity or 0
    -- Bid-only auctions have no price anyone can simply pay, so they are not part of the ladder.
    if qty > 0 and r.buyoutAmount and r.buyoutAmount > 0 then
      -- A row of an item search is `quantity` identical auctions that each cost `buyoutAmount` (Blizzard's own
      -- window shows the buyout undivided beside the quantity): the price is not divided by the quantity.
      -- not seen in game (an item one seller listed several times)
      addTier(tiers, r.buyoutAmount, qty)
      if variants then groups = variants.search(groups, itemKey, r) end
    end
  end
  return n, n == 0 or AH.HasFullItemSearchResults(itemKey), groups
end

-- "<day>;<total qty>;<price>:<qty>,..." - a flat string so the web page can read it with one regex.
local function encode(day, tiers)
  local prices, total = {}, 0
  for price, qty in pairs(tiers) do
    prices[#prices + 1] = price
    total = total + qty
  end
  table.sort(prices)
  local parts = {}
  for i = 1, math.min(#prices, MAX_TIERS) do
    parts[i] = int(prices[i]) .. ":" .. int(tiers[prices[i]])
  end
  return int(day) .. ";" .. int(total) .. ";" .. table.concat(parts, ","), total, prices[1] or 0
end

local function finish(reason)
  local s = scan
  scan = nil
  if lastRun and lastRun.ids == s.ids then lastRun.running, lastRun.how, lastRun.done = false, reason, s.done end
  if s.done > 0 then
    s.store.day = s.day
    s.store.time = time()
  end
  -- what the last scan did, for Kobold's Scan tab
  if type(KoboldsShinyDB) == "table" then
    KoboldsShinyDB.lastScan = stampHouse({ done = s.done, total = #s.ids, found = s.found, empty = s.empty, timeouts = s.timeouts,
      time = time(), label = s.label, how = reason, sells = s.sells })
  end
  if (s.sells or 0) > 0 then
    say(s.sells .. " vendor values were new or different from the last reading. Kobold's Scan tab lists the ones that differ from its built-in data.")
  end
  say(string.format("%s: %d of %d items scanned - %d with listings, %d empty, %d timeouts, %.1f seconds.",
    reason, s.done, #s.ids, s.found, s.empty, s.timeouts, GetTime() - s.started))
  if s.partial > 0 then
    say(s.partial .. " items had more listings than the first page; their total quantity is understated.")
  end
  if s.done < #s.ids then
    say((#s.ids - s.done) .. " items were not reached and keep their earlier prices. Run the scan again for a full set; it starts from the beginning.")
  end
  if s.done > 0 then
    say("Kobold uses the new prices at once.")
  end
  -- the Kobold window re-plans from the new prices
  if type(KoboldsShiny_OnScanFinished) == "function" then pcall(KoboldsShiny_OnScanFinished, s.done, #s.ids) end
end

-- The item being waited on is settled: write its line in the per-item log, count it and move on.
-- outcome is commodity / item (the result event that answered), lastlook (rows found with no event) or timeout.
-- thr holds the throttle events seen while waiting: S sent, Q queued, D dropped, R response received, Y ready.
local function advance(outcome, rows)
  local s = scan
  s.log[#s.log + 1] = string.format("%s %s %.1fs rows=%s cached=%s key=%s thr=%s",
    int(s.waiting), outcome, GetTime() - s.sentAt, int(rows), s.cached, s.kind, s.thr)
  if (outcome == "timeout" or outcome == "noload") and s.waiting then
    -- No answer this time keeps the earlier reading (it carries its own day, and the price line says how old the
    -- oldest is): one lost search used to take every recipe using the item out of the routes. An item the client
    -- cannot load does not exist here, so it has no reading.
    if outcome == "noload" then
      s.store.items[s.waiting] = nil
      if s.store.deVariants then s.store.deVariants[s.waiting] = nil end
    end
    if lastRun and lastRun.ids == s.ids then lastRun.state[s.waiting] = "timeout" end
  end
  if outcome == "timeout" then
    s.timeouts = s.timeouts + 1
    s.lateFrom[s.waiting] = s.sentAt   -- so an answer that arrives after we gave up still shows in the log
  elseif outcome == "noload" then
    s.timeouts = s.timeouts + 1        -- the client never loaded the item, so no search was sent
  end
  s.waiting, s.key = nil, nil
  s.done = s.done + 1
  if lastRun and lastRun.ids == s.ids then lastRun.done = s.done end
  s.lastMove = GetTime()
  if s.done >= #s.ids then
    finish("Scan complete")
  elseif s.done % (#s.ids > 1000 and 100 or PROGRESS_EVERY) == 0 then   -- a scan of thousands reports every 100
    say(string.format("%d / %d (%d timeouts, %.0f s so far)", s.done, #s.ids, s.timeouts, GetTime() - s.started))
  end
end

local function record(itemID, tiers, full, outcome, rows, groups)
  local s = scan
  local text, total, low = encode(s.day, tiers)
  s.store.items[itemID] = text
  if variants then variants.save(s.store, itemID, groups, s.day, encode, tiers) end
  if s.store.deMin then s.store.deMin[itemID] = nil end
  -- one reading per item and day for the price history (Sales.lua, which loads after this file)
  if type(KoboldsShinyHistory) == "table" and KoboldsShinyHistory.record then
    pcall(KoboldsShinyHistory.record, s.store, itemID, s.day, low, total)
  end
  if total > 0 then s.found = s.found + 1 else s.empty = s.empty + 1 end
  if lastRun and lastRun.ids == s.ids then lastRun.state[itemID] = total > 0 and "found" or "empty" end
  if not full then s.partial = s.partial + 1 end
  advance(outcome, rows)
end

-- A result for an item we already gave up on: log it (nothing is stored, the scan strategy is unchanged).
-- "Answered late" and "never answered" point at different causes, so the difference is worth a line.
local function noteLate(itemID, kind, rows)
  local s = scan
  if s and s.lateFrom[itemID] then
    s.log[#s.log + 1] = string.format("%s late-%s %.1fs rows=%s", int(itemID), kind, GetTime() - s.lateFrom[itemID], int(rows))
    s.lateFrom[itemID] = nil
  end
end

-- Seen in game: a search is only answered for an item the client has already loaded. Loaded, Wool Cloth answered
-- in 0.1 s three times running and MakeItemKey filled in its item level (15); not loaded, it timed out, and the only
-- items that ever answered were ones the client had seen before. So an item's data is loaded before it is searched.
local function isCached(itemID)
  if not (C_Item and C_Item.IsItemDataCachedByID) then return true end   -- cannot tell: search straight away
  local ok, value = pcall(C_Item.IsItemDataCachedByID, itemID)
  if not ok then return true end
  return value and true or false
end

local function requestLoad(s, itemID)
  if s.asked[itemID] or isCached(itemID) then return end
  s.asked[itemID] = true
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end

-- True once the next item's data is loaded. While waiting it returns false; after LOAD_TIMEOUT it logs the item
-- as "noload" and moves on, so one item the client cannot load does not stall the scan.
local function itemReady(s, itemID)
  -- Ask for the next few items as well, so their data has usually arrived by the time their turn comes.
  for i = s.done + 1, math.min(s.done + 1 + PRELOAD_AHEAD, #s.ids) do
    requestLoad(s, s.ids[i])
  end
  if isCached(itemID) then
    s.loadAt = nil
    return true
  end
  if not s.loadAt then
    s.loadAt = GetTime()
    return false
  end
  if GetTime() - s.loadAt < LOAD_TIMEOUT then return false end
  s.waiting, s.key, s.sentAt, s.cached, s.kind, s.thr = itemID, nil, s.loadAt, "no", "?", ""
  s.loadAt = nil
  advance("noload", 0)
  return false
end

-- One move of the scan: give up on a silent item, or send the next search once the server allows it.
local function step()
  local s = scan
  if not s then return end
  if s.waiting then
    if GetTime() - s.sentAt < ITEM_TIMEOUT then return end
    -- Last look before giving up, in case results arrived without the event we were waiting for.
    local tiers = {}
    local nc, fullC = readCommodity(s.waiting, tiers)
    local ni, fullI, groups = readItems(s.key, tiers)
    if nc + ni > 0 then
      record(s.waiting, tiers, fullC and fullI, "lastlook", nc + ni, groups)
    else
      advance("timeout", 0)   -- nothing stored: a timeout is "unknown", not "no listings"
    end
    return
  end
  local itemID = s.ids[s.done + 1]
  if not itemReady(s, itemID) then return end   -- still loading, or skipped as "noload" (the scan may have ended)
  -- Sending while throttled gets the message delayed or dropped, so wait for the all-clear.
  if not AH.IsThrottledMessageSystemReady() then
    -- The item timeout only covers searches already sent; without this a throttle that never clears hangs the scan.
    if GetTime() - s.lastMove > THROTTLE_GIVE_UP then
      finish("The server throttle never cleared, scan stopped")
    end
    return
  end
  -- The item's data is loaded here, so its vendor value can be read too (no extra request).
  if readSell(itemID) then s.sells = (s.sells or 0) + 1 end
  -- Built only now: with the item's data loaded MakeItemKey fills in the item level the search needs.
  s.key = AH.MakeItemKey(itemID)
  -- Logged as they are just before the search.
  s.cached, s.kind = itemFacts(itemID, s.key)
  s.thr = ""
  s.waiting = itemID   -- set before sending: the throttle events can fire inside the call
  s.sentAt = GetTime()
  AH.SendSearchQuery(s.key, SORTS, false)
end

-- An error inside a timer callback would silently end the scan; report it and keep what was collected.
local function safeStep()
  local ok, err = pcall(step)
  if not ok and scan then
    say("Stopped by an error: " .. tostring(err))
    finish("Scan aborted")
  end
end

-- C_Timer.After cannot be cancelled, so each loop carries its scan and dies when that scan is over.
local function poll(s)
  if scan ~= s then return end
  safeStep()
  if scan == s then
    C_Timer.After(POLL, function() poll(s) end)
  end
end

-- True when a scan may start, otherwise it says why not.
local function canStart()
  if scan or quick then
    say("A scan is already running. /koboldscan stop ends it.")
  elseif not (AH and AH.SendSearchQuery and AH.IsThrottledMessageSystemReady and AH.MakeItemKey) then
    say("This client does not offer the auction house search functions this addon needs.")
  elseif not ahOpen then
    say("Please open the auction house first, then type the command again.")
  else
    return true
  end
  return false
end

local function startScan(lists, label)
  if not canStart() then return end
  local ids, seen = {}, {}
  for _, list in ipairs(lists) do
    for _, id in ipairs(list) do
      if type(id) == "number" and id > 0 and not seen[id] and (not KoboldsShinyEngine or KoboldsShinyEngine.scannable(id)) then
        seen[id] = true
        ids[#ids + 1] = id
      end
    end
  end
  if #ids == 0 then
    say("Nothing to scan: the " .. label .. " list is empty. Check that the shared item and recipe data is up to date.")
    return
  end
  local store = realmStore()
  store.log = {}   -- one line per item of this scan, see advance()
  -- An item's earlier reading is replaced when its turn comes (see advance), not here: a 40-minute scan stopped
  -- part-way must not leave everything it never reached without a price. Each reading carries its own day, and
  -- the window says how old the oldest price it uses is.
  scan = {
    ids = ids, done = 0, found = 0, empty = 0, timeouts = 0, partial = 0,
    started = GetTime(), lastMove = GetTime(), day = today(), store = store, log = store.log, lateFrom = {},
    asked = {},   -- items whose data has been requested, so each is asked for once
    label = label,
  }
  lastRun = { ids = ids, label = label, total = #ids, done = 0, running = true, started = time(), state = {} }
  -- about 0.65 s an item in the first full run (456 items in just under 5 minutes)
  say(string.format("Scanning %d items (%s), about %s. Keep the auction house open; /koboldscan stop ends it early.",
    #ids, label, #ids < 90 and (math.ceil(#ids * 0.65) .. " seconds") or (math.ceil(#ids * 0.65 / 60) .. " minutes")))
  -- Kobold shows a progress bar, also for a scan typed in chat
  if type(KoboldsShiny_OnScanStarted) == "function" then pcall(KoboldsShiny_OnScanStarted, #ids, label) end
  poll(scan)
end

-- For Kobold (Ledger.lua): scan exactly these item ids / is a scan running / is the auction house open.
function KoboldsShinyScan_Start(ids, label)
  startScan({ ids }, label)
end
function KoboldsShinyScan_Busy()
  return scan ~= nil or quick ~= nil
end
function KoboldsShinyScan_AtAuctionHouse()
  return ahOpen
end
-- nil when no scan runs, else where it stands: { done, total, found, empty, timeouts, elapsed, eta, label }
function KoboldsShinyScan_Progress()
  if quick then return Q.progress() end
  local s = scan
  if not s then return nil end
  local elapsed = GetTime() - s.started
  local left = #s.ids - s.done
  return { done = s.done, total = #s.ids, found = s.found, empty = s.empty, timeouts = s.timeouts, elapsed = elapsed,
    eta = s.done > 0 and (elapsed / s.done * left) or (left * 0.65), label = s.label }
end
-- The running scan or the last one of this session (see lastRun above), nil before the first. Read only.
function KoboldsShinyScan_Last()
  return lastRun
end
-- Ends a running scan and keeps what it collected. True when there was one.
function KoboldsShinyScan_Stop()
  if quick then return Q.stop("stopped") end
  if not scan then return false end
  finish("Scan stopped")
  return true
end
-- For Kobold's buy panel (LedgerBuy.lua): the price lines the game itself just showed for one item (the player
-- opened it on the Buy tab) become that item's reading, exactly as a scan of the item would have saved it: the
-- same string (encode), the day's history reading and the vendor-value note. tiers = { { unit price, quantity },
-- ... } in any order; an empty list is "none listed". Nothing is saved while a scan is going: the
-- results the client holds then are the scan's. Returns saved, changed (the text differs from the one before).
-- The caller decides which items are worth saving and tells Kobold that prices moved.
function KoboldsShinyScan_SaveLadder(itemID, tiers, groups, itemKey)
  if scan or quick then return false, false end
  if type(itemID) ~= "number" or itemID <= 0 or type(tiers) ~= "table" then return false, false end
  local map = {}
  for _, t in ipairs(tiers) do
    local price, qty = type(t) == "table" and tonumber(t[1]) or nil, type(t) == "table" and tonumber(t[2]) or nil
    if price and qty and price > 0 and qty > 0 then addTier(map, math.ceil(price), math.floor(qty)) end
  end
  local store, day = realmStore(), today()
  local suffix = itemKey and tonumber(itemKey.itemSuffix) or 0
  local text, total, low, partial
  if suffix ~= 0 then
    if not variants or (next(map) and not groups) then return false end
    text, total, low, partial = variants.replaceRoll(store, itemID, suffix, groups, day, encode)
  else
    text, total, low = encode(day, map)
  end
  local changed = store.items[itemID] ~= text or (store.deMin and store.deMin[itemID]) == true
    or groups ~= nil or (store.deVariants and store.deVariants[itemID] ~= nil) or false
  store.items[itemID] = text
  if variants and suffix == 0 then variants.save(store, itemID, groups, day, encode, map) end
  if itemKey and KoboldsShinyNS and KoboldsShinyNS.deCanPrice and KoboldsShinyNS.deCanPrice(itemID) then
    store.deExtra = store.deExtra or {}
    store.deExtra[itemID] = true -- a later complete market scan can see that the last copy sold
  end
  if store.deMin then store.deMin[itemID] = partial or nil end
  if type(KoboldsShinyHistory) == "table" and KoboldsShinyHistory.record then
    pcall(KoboldsShinyHistory.record, store, itemID, day, low, total)
  end
  readSell(itemID)   -- the item is on screen, so its data is loaded
  return true, changed
end

local function status()
  local items = KoboldsShinyScanItems or {}
  if scan then
    say(string.format("Scanning: %d / %d - %d with listings, %d empty, %d timeouts, %.0f s so far.",
      scan.done, #scan.ids, scan.found, scan.empty, scan.timeouts, GetTime() - scan.started))
  elseif quick then
    local ok, p = pcall(Q.progress)
    say("Quick scan running: " .. ((ok and type(p) == "table" and p.text ~= "" and p.text) or "working") .. ".")
  else
    say("Idle. The auction house is " .. (ahOpen and "open." or "closed."))
  end
  local saved = 0
  for _ in pairs(realmStore().items) do saved = saved + 1 end
  say(string.format("Lists: %d materials, %d crafted parts, %d other crafted. Saved for this realm: %d items.",
    #(items.mats or {}), #(items.parts or {}), #(items.crafted or {}), saved))
end

-- ---------------------------------------------------------------------------------------------------------
-- Quick scan (/koboldscan quick, /koboldscan gear). Written from the API pages of warcraft.wiki.gg and guarded.
--
--   quick  one request for every auction (C_AuctionHouse.ReplicateItems, allowed once per 15 minutes). After
--          REPLICATE_ITEM_LIST_UPDATE the rows are read a few hundred per frame (GetReplicateItemInfo, indexes
--          0 to GetNumReplicateItems() - 1; count, buyoutPrice and itemID are documented as available at once),
--          a price ladder is built per item Kobold knows and saved exactly as a per-item scan saves it. A
--          known item with no auction in the dump is saved as an empty reading. Other items are only counted.
--          No answer within REPLICATE_TIMEOUT seconds, no rows, or no such function: it falls back to gear.
--   gear   one browse of armour and weapons, uncommon and better (SendBrowseQuery, then RequestMoreBrowseResults
--          until HasFullBrowseResults). A browse row has the cheapest price and the number listed of one item key
--          and no ladder; item keys with the same item id are merged (cheapest price, quantities added up) and
--          saved as "<day>;<number listed>;<cheapest price>:1": ONE unit at the cheapest price, the rest of the
--          number listed without a price of its own. A reading whose tiers add up to less than its total is
--          therefore a price-and-total reading, never a full ladder. A same-day reading with more tiers is kept.
-- Queries only: nothing here buys, bids, posts or cancels.
-- ---------------------------------------------------------------------------------------------------------
local REPLICATE_COOLDOWN = 900   -- seconds the game wants between two whole-house requests (documented: 15 minutes)
local REPLICATE_TIMEOUT = 30     -- seconds to wait for the list before falling back to the gear browse
local READ_CHUNK = 500           -- auction rows read per frame
local SAVE_CHUNK = 200           -- items saved per frame
local PENDING_WAIT = 5           -- seconds given to rows that came without an item id or a count
local BROWSE_TIMEOUT = 10        -- seconds to wait for one page of browse results
local BROWSE_MAX_PAGES = 400     -- pages of 500 item keys after which the browse stops asking for more
local BROWSE_STALE = 3           -- pages in a row that brought nothing new before it stops asking
local LOAD_PER_TICK = 40         -- gear items whose data is requested per poll while the browse runs
local QUICK_LABEL = "the whole auction house (quick scan)"
local GEAR_LABEL = "gear: cheapest price and number listed (quick)"

-- One message for the player: Kobold's notice bar and chat when Kobold is loaded, else chat.
local function tell(text)
  local ns = KoboldsShinyNS
  if type(ns) == "table" and type(ns.notice) == "function" and pcall(ns.notice, text, "warn", true) then return end
  say(text)
end

local function waitText(seconds)
  if seconds >= 90 then return math.ceil(seconds / 60) .. " min" end
  return math.ceil(seconds) .. " s"
end

-- Seconds until the whole-house request may be sent again on this realm (0 = now). The time of the last request
-- is kept in the saved file (realms[...].quick.at), so a /reload does not forget it.
function KoboldsShinyScan_QuickWait()
  local q = realmStore().quick
  local at = type(q) == "table" and tonumber(q.at) or nil
  if not at then return 0 end
  local left = REPLICATE_COOLDOWN - (time() - at)
  if left <= 0 or left > REPLICATE_COOLDOWN then return 0 end   -- over, or the clock was set back
  return left
end

-- The items a quick scan saves: ids in Kobold's order, the same as a set, and the set of crafted gear.
-- From Kobold (every item any recipe makes, uses or is taught by); without it, from Items.lua.
local function knownItems()
  local ids, gear
  if type(KoboldsShiny_QuickItems) == "function" then
    local ok, a, b = pcall(KoboldsShiny_QuickItems)
    if ok and type(a) == "table" then ids, gear = a, (type(b) == "table" and b or {}) end
  end
  if not ids then
    ids, gear = {}, {}
    local items, seen = type(KoboldsShinyScanItems) == "table" and KoboldsShinyScanItems or {}, {}
    for _, list in ipairs({ items.mats or {}, items.parts or {}, items.crafted or {} }) do
      for _, id in ipairs(list) do
        if type(id) == "number" and id > 0 and not seen[id] and (not KoboldsShinyEngine or KoboldsShinyEngine.scannable(id)) then
          seen[id] = true
          ids[#ids + 1] = id
        end
      end
    end
  end
  -- The profession index is shared. Keep discoveries local to this scan and auction house.
  local all, set, equipment = {}, {}, {}
  for i, id in ipairs(ids) do all[i], set[id] = id, true end
  for id in pairs(gear) do equipment[id] = true end
  return all, set, equipment
end

local function includeGear(q, id)
  if q.known[id] then q.gear[id] = true return true end
  q.known[id], q.gear[id], q.extra[id] = true, true, true
  q.all[#q.all + 1] = id
  return true
end

local function discover(q, id)
  if q.known[id] then return true end
  if q.unknownIds[id] or not (KoboldsShinyNS and KoboldsShinyNS.deCanPrice) then return false end
  local valid, pending = KoboldsShinyNS.deCanPrice(id)
  if valid then return includeGear(q, id) end
  return false, pending
end

-- True only when the client says the item's data is loaded (isCached above answers true when it cannot tell).
local function loadedForSure(itemID)
  if not (C_Item and C_Item.IsItemDataCachedByID) then return false end
  local ok, value = pcall(C_Item.IsItemDataCachedByID, itemID)
  return ok and value and true or false
end

-- Is this armour or a weapon of uncommon quality or better, which is what the gear browse asks for? true / false,
-- nil when the client has not loaded the item (GetItemInfo: 3rd value quality, 12th class; 2 weapon, 4 armour).
local function browsable(itemID)
  if not loadedForSure(itemID) or not C_Item.GetItemInfo then return nil end
  local ok, name, _, quality, _, _, _, _, _, _, _, _, classID = pcall(C_Item.GetItemInfo, itemID)
  if not ok or not name or type(quality) ~= "number" or type(classID) ~= "number" then return nil end
  return quality >= 2 and (classID == 2 or classID == 4)
end

-- "<day>;<total>;<price>:<qty>,..." -> { day, total, n = tiers, sum = units in the tiers, low = cheapest price }
local function parseReading(text)
  if type(text) ~= "string" then return nil end
  local day, total, rest = text:match("^(%d+);(%d+);(.*)$")
  if not day then return nil end
  local r = { day = tonumber(day), total = tonumber(total), n = 0, sum = 0, low = nil }
  for p, n in rest:gmatch("(%d+):(%d+)") do
    r.n = r.n + 1
    r.sum = r.sum + tonumber(n)
    if not r.low then r.low = tonumber(p) end
  end
  return r
end

-- For Kobold's buy panel: the day and the number listed of the item's stored reading, and today's day number
-- (nil, nil, today without a reading). The panel uses it to keep a fuller same-day reading.
function KoboldsShinyScan_Reading(itemID)
  local r = parseReading(realmStore().items[itemID])
  if not r then return nil, nil, today() end
  return r.day, r.total, today()
end

local function throttleReady()
  if type(AH.IsThrottledMessageSystemReady) ~= "function" then return true end
  local ok, ready = pcall(AH.IsThrottledMessageSystemReady)
  return (not ok) or (ready and true or false)
end

local function note(q, text)
  if lastRun == q.run then q.run.note = text end
end

local function saveHistory(q, itemID, low, total)
  if type(KoboldsShinyHistory) == "table" and KoboldsShinyHistory.record then
    pcall(KoboldsShinyHistory.record, q.store, itemID, q.day, low, total)
  end
end

local function settle(q, itemID, state)
  if state == "found" then q.found = q.found + 1 elseif state == "empty" then q.empty = q.empty + 1 end
  if lastRun == q.run then q.run.state[itemID] = state end
end

local function qfinish(reason)
  local q = quick
  quick = nil
  local text
  if q.browse then
    text = string.format("%d kinds of gear read over %d %s%s: %d of them are items Kobold knows.", q.nkeys, q.page, q.page == 1 and "page" or "pages",
      q.full and "" or " (the list is NOT complete)", q.browseKnown or 0)
    if q.kept > 0 then text = text .. " " .. q.kept .. " kept a fuller reading from today." end
    if (q.foreign or 0) > 0 then
      text = text .. " " .. q.foreign .. (q.foreign == 1 and " kind in the list is" or " kinds in the list are")
        .. " not gear (another search ran at the same time): gear missing from the list was left as it was, not saved as none listed."
    end
    if (q.skipped or 0) > 0 then
      text = text .. " " .. q.skipped .. (q.skipped == 1 and " item Kobold knows was" or " items Kobold knows were")
        .. " not saved from this list (not gear, or the game has not loaded it)."
    end
    if (q.unchecked or 0) > 0 then
      text = text .. " " .. q.unchecked .. (q.unchecked == 1 and " crafted gear item" or " crafted gear items")
        .. " missing from the list could not be checked (the game has not loaded them): left as they were."
    end
  elseif q.n > 0 then
    text = string.format("%d auctions read. %d auctions of %d other items were not saved.", q.rows, q.unknownRows, q.unknown)
    if q.noBuyout > 0 then text = text .. " " .. q.noBuyout .. " auctions without a buyout were skipped." end
    if q.unread > 0 then
      text = text .. " " .. q.unread .. (q.unread == 1 and " auction" or " auctions") .. " came without an item id, so "
        .. q.left .. " items with no auction read keep their earlier price."
    end
  end
  local run = q.run
  if lastRun == run then
    run.running, run.how, run.done = false, reason, q.done
    run.note = text or ""
  end
  if q.done > 0 then
    q.store.day = q.day
    q.store.time = time()
    q.store.deRead = { at = q.store.time, browse = q.browse and true or nil,
      partial = q.done < #q.ids or q.unread > 0 or (q.browse and (not q.full or q.foreign > 0)) or nil }
  end
  if type(KoboldsShinyDB) == "table" then
    KoboldsShinyDB.lastScan = stampHouse({ done = q.done, total = #q.ids, found = q.found, empty = q.empty, timeouts = q.left, time = time(),
      label = q.label, how = reason, sells = q.sells, note = text, quick = true })
  end
  if q.sells > 0 then
    say(q.sells .. " vendor values were new or different from the last reading. Kobold's Prices page lists the ones that differ from its built-in data.")
  end
  say(string.format("%s: %d of %d items saved - %d with listings, %d without, %.1f seconds.", reason, q.done, #q.ids, q.found, q.empty, GetTime() - q.started))
  if text then say(text) end
  if q.done > 0 then
    say("Kobold uses the new prices at once.")
  end
  if type(KoboldsShiny_OnScanFinished) == "function" then pcall(KoboldsShiny_OnScanFinished, q.done, #q.ids) end
end

-- kind: "stopped" (by the player), "closed" (the auction house), "error", "failed" (why says what).
-- Before the saving starts nothing is written: half a dump would give short ladders and wrong "nothing listed".
function Q.stop(kind, why)
  local q = quick
  if not q then return false end
  local what = (q.browse ~= nil or q.mode == "gear") and "Gear scan" or "Quick scan"
  local reason = (kind == "closed" and ("Auction house closed, " .. what:lower() .. " stopped")) or (kind == "error" and (what .. " aborted"))
    or (kind == "failed" and (what .. " failed (" .. tostring(why) .. ")")) or (what .. " stopped")
  if q.phase ~= "save" then reason = reason .. ", nothing was saved" end
  qfinish(reason)
  return true
end

-- ---- the gear browse ------------------------------------------------------------------------------------

-- Documented (SendBrowseQuery): searchString and sorts are required, a browse shows nothing without at least one
-- filter, and the sorts seem to want price plus name. Enum values as documented, used when the enum is missing.
local function browseQuery()
  local order = Enum and Enum.AuctionHouseSortOrder or {}
  local filter = Enum and Enum.AuctionHouseFilter or {}
  local class = Enum and Enum.ItemClass or {}
  return {
    searchString = "",
    sorts = {
      { sortOrder = order.Price or 0, reverseSort = false },
      { sortOrder = order.Name or 1, reverseSort = false },
    },
    filters = { filter.UncommonQuality or 8, filter.RareQuality or 9, filter.EpicQuality or 10, filter.LegendaryQuality or 11,
      filter.ArtifactQuality or 12 },
    itemClassFilters = { { classID = class.Weapon or 2 }, { classID = class.Armor or 4 } },
  }
end

local function browseResults()
  if type(AH.GetBrowseResults) ~= "function" then return nil end
  local ok, list = pcall(AH.GetBrowseResults)
  return ok and type(list) == "table" and list or nil
end

-- Rows are kept per item key, so a row that arrives twice (in the event and in the full list) counts once.
local function absorb(q, list)
  if type(list) ~= "table" then return end
  for _, r in ipairs(list) do
    local key = type(r) == "table" and r.itemKey or nil
    local id = type(key) == "table" and key.itemID or nil
    if type(id) == "number" and id > 0 then
      local k = id .. ":" .. tostring(key.itemLevel or 0) .. ":" .. tostring(key.itemSuffix or 0) .. ":" .. tostring(key.battlePetSpeciesID or 0)
      if not q.keys[k] then
        q.nkeys = q.nkeys + 1
        if not q.known[id] then discover(q, id) end
      end
      q.keys[k] = { id, tonumber(r.minPrice) or 0, tonumber(r.totalQuantity) or 0, key, r.itemName,
        r.itemLink or r.sampleItemLink or r.appearanceLink }
    end
  end
end

-- The game's data for crafted gear is asked for while the browse runs, so that at the end the scan can tell which
-- of the items missing from the list are really the kind of item the browse asked for.
local function loadSome(q)
  if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
  local n = 0
  while q.loadPos <= #q.all and n < LOAD_PER_TICK do
    local id = q.all[q.loadPos]
    q.loadPos = q.loadPos + 1
    if q.gear[id] and not isCached(id) then
      pcall(C_Item.RequestLoadItemDataByID, id)
      n = n + 1
    end
  end
end

local function beginSave(q)
  local ids = {}
  if q.browse then
    absorb(q, browseResults())   -- the client's whole list, when it keeps one
    -- The client's browse list is one list: a search typed on the Buy tab, or sent by another addon, while this
    -- scan waits lands in it too. So a row is only saved for crafted gear of the scan's own set, or for an item
    -- the game says is armour or a weapon of uncommon quality or better (what the gear query asks for). A row the
    -- game says is something else proves foreign rows are in the list (q.foreign): the list is then not the gear
    -- query's own, and nothing missing from it is written down as "none listed".
    local other, fitOf = {}, {}
    for _, e in pairs(q.keys) do
      local id, low, qty = e[1], e[2], e[3]
      local fits = fitOf[id]
      if fits == nil then
        fits = browsable(id)
        if fits == nil then fits = "?" end
        fitOf[id] = fits
        if fits == false then q.foreign = q.foreign + 1 end
      end
      if not q.known[id] and fits ~= false then discover(q, id) end
      if q.known[id] and not (q.gear[id] or fits == true) then
        if not other[id] then
          other[id] = true
          q.skipped = q.skipped + 1
        end
      elseif q.known[id] then
        local b = q.browse[id]
        if not b then
          b = { qty = 0, low = nil }
          q.browse[id] = b
        end
        b.qty = b.qty + qty
        if low > 0 and (b.low == nil or low < b.low) then b.low = math.ceil(low) end
        if variants and low > 0 and qty > 0 then
          local key, name, link = variants.identify(id, e[6], e[5], e[4])
          if key then b.groups = variants.add(b.groups, key, name, link, math.ceil(low), qty, true, tonumber(e[4].itemSuffix))
          else b.unresolvedLow = math.min(b.unresolvedLow or math.ceil(low), math.ceil(low)) end
        end
      elseif not other[id] then
        other[id] = true
        q.unknown = q.unknown + 1
      end
    end
    for _, id in ipairs(q.all) do
      if q.browse[id] then ids[#ids + 1] = id end
    end
    q.browseKnown = #ids
    -- Crafted gear the complete list does not have: nothing is listed, IF the browse would have shown it.
    if q.full and q.foreign == 0 then
      for _, id in ipairs(q.all) do
        if q.gear[id] and not q.browse[id] then
          local fits = browsable(id)
          if fits == true then ids[#ids + 1] = id elseif fits == nil then q.unchecked = q.unchecked + 1 end
        end
      end
    end
  else
    for _, id in ipairs(q.all) do
      if q.tiers[id] then ids[#ids + 1] = id end
    end
    for _, id in ipairs(q.all) do
      if not q.tiers[id] then ids[#ids + 1] = id end
    end
  end
  q.ids, q.spos, q.phase = ids, 1, "save"
  if lastRun == q.run then q.run.ids, q.run.total = ids, #ids end
  if #ids == 0 then
    qfinish(q.browse and (q.full and "Gear scan complete" or "Gear scan ended early") or "Quick scan complete")
  end
end

local function nextPage(q, grew)
  q.lastMove = GetTime()
  q.stale = grew and 0 or (q.stale + 1)
  local full = nil
  if type(AH.HasFullBrowseResults) == "function" then
    local ok, value = pcall(AH.HasFullBrowseResults)
    if ok then full = value and true or false end
  end
  if full == true then
    q.full = true
    beginSave(q)
  elseif full == nil or type(AH.RequestMoreBrowseResults) ~= "function" or q.page >= BROWSE_MAX_PAGES or q.stale >= BROWSE_STALE then
    q.full = false
    beginSave(q)
  else
    q.phase = "bmore"
  end
end

local function beginBrowse(q)
  q.browse, q.phase, q.lastMove = {}, "bsend", GetTime()
  if not (type(AH.SendBrowseQuery) == "function" and type(AH.GetBrowseResults) == "function") then
    Q.stop("failed", "this client has no browse query")
  end
end

-- AUCTION_HOUSE_BROWSE_RESULTS_UPDATED (no payload: read the list) and ..._ADDED (payload: the rows added).
function Q.onBrowse(added)
  local q = quick
  if not (q and q.phase == "bwait") then return end
  local before = q.nkeys
  if type(added) == "table" then absorb(q, added) else absorb(q, browseResults()) end
  nextPage(q, q.nkeys > before)
end

function Q.onBrowseFailure()
  local q = quick
  if not (q and (q.phase == "bwait" or q.phase == "bmore")) then return end
  if q.nkeys > 0 then
    q.full = false
    beginSave(q)
  else
    Q.stop("failed", "the auction house reported a browse failure")
  end
end

-- ---- the whole house ------------------------------------------------------------------------------------

-- The whole-house request did not work: say so once and read gear by browsing instead.
local function fallback(q, why)
  q.fellBack = why
  q.label = GEAR_LABEL .. ", because the whole-house request got nowhere"
  if lastRun == q.run then q.run.label = q.label end
  tell("Quick scan: " .. why .. ". Reading gear only instead (cheapest price and number listed); materials need one of the other scans.")
  beginBrowse(q)
end

local function beginRead(q, n)
  q.phase, q.n, q.pos = "read", n, 0
end

-- REPLICATE_ITEM_LIST_UPDATE: the list is there. (It fires again for every row the client fills in afterwards;
-- those are ignored, the rows are read by position.)
function Q.onReplicate()
  local q = quick
  if not (q and q.phase == "wait") then return end
  local ok, n = pcall(AH.GetNumReplicateItems)
  n = ok and tonumber(n) or 0
  if n > 0 then
    beginRead(q, n)
  else
    fallback(q, "the auction house answered with no auctions")
  end
end

local function requestAll(q)
  if not (type(AH.ReplicateItems) == "function" and type(AH.GetNumReplicateItems) == "function" and type(AH.GetReplicateItemInfo) == "function") then
    fallback(q, "this client has no whole-auction-house request")
    return
  end
  local before = q.store.quick
  q.phase, q.sentAt = "wait", GetTime()
  -- Remembered when it is sent, answered or not: the server may have counted it. Set before the call, because
  -- the answer can arrive inside it.
  q.store.quick = { at = time() }
  local ok = pcall(AH.ReplicateItems)
  if not ok and quick == q and q.phase == "wait" then
    q.store.quick = before   -- never sent
    fallback(q, "the whole-auction-house request raised an error")
  end
end

-- One row of the dump. Returns false when the row has no item id or count yet (documented as there at once; kept
-- for a second look in case this client fills them in later).
local function readRow(q, i)
  -- returns: name, texture, count, qualityID, usable, level, levelType, minBid, minIncrement, buyoutPrice, bidAmount,
  -- highBidder, bidderFullName, owner, ownerFullName, saleStatus, itemID, hasAllInfo
  local ok, name, _, count, quality, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(AH.GetReplicateItemInfo, i)
  if not ok then return false end
  if type(itemID) ~= "number" or itemID <= 0 or type(count) ~= "number" or count <= 0 then return false end
  if type(buyout) == "number" and buyout > 0 and not q.known[itemID] and not q.unknownIds[itemID] then
    local _, pending = discover(q, itemID)
    -- The replicated quality can rule out a retry for an unknown common item. Actual
    -- gear facts, when present, take priority over placeholders in a partially filled row.
    local possible = type(quality) ~= "number" or (quality >= 2 and quality <= 4)
    if pending and possible and (not q.pendAt or GetTime() - q.pendAt < PENDING_WAIT) then return false end
  end
  if variants and q.gear[itemID] and type(buyout) == "number" and buyout > 0 then
    local link
    if type(AH.GetReplicateItemLink) == "function" then
      local got, value = pcall(AH.GetReplicateItemLink, i)
      if got then link = value end
    end
    local key, label, exact = variants.identify(itemID, link, name)
    if key == "?" and AH.GetReplicateItemLink and not q.pendAt then
      if not q.loadRoll[itemID] then
        q.loadRoll[itemID] = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
      end
      return false -- one delayed retry before recording this buyout as an unknown suffix
    end
    if key then q.variants[itemID] = variants.add(q.variants[itemID], key, label, exact, math.ceil(buyout / count), count) end
  end
  q.rows = q.rows + 1
  if type(buyout) ~= "number" or buyout <= 0 then
    q.noBuyout = q.noBuyout + 1   -- bid only: no price anyone can simply pay
    -- Leave bid-only items with the empty readings, after all actual buyouts.
    return true
  end
  if q.known[itemID] then
    local tiers = q.tiers[itemID]
    if not tiers then
      tiers = {}
      q.tiers[itemID] = tiers
    end
    addTier(tiers, math.ceil(buyout / count), count)   -- rounded up, as in the per-item scan
  else
    q.unknownRows = q.unknownRows + 1
    if not q.unknownIds[itemID] then
      q.unknownIds[itemID] = true
      q.unknown = q.unknown + 1
    end
  end
  return true
end

local function saveOne(q, id)
  if q.extra[id] then
    q.store.deExtra = q.store.deExtra or {}
    q.store.deExtra[id] = true
  end
  if q.browse then
    local b = q.browse[id]
    local qty, low = b and b.qty or 0, b and b.low or nil
    local tiers = (low and qty > 0) and 1 or 0
    local old = parseReading(q.store.items[id])
    -- Do not offer yesterday's or even this morning's cheap copies when a complete
    -- browse has just contradicted them. An unfinished page cannot retire siblings.
    local incomplete = not q.full or q.foreign > 0
    local same = old and old.n > 0 and old.low == low and old.total == qty and old.sum == old.total
    local keep = old and old.day == q.day and (same or (incomplete and old.n > 0))
    if keep then
      q.kept = q.kept + 1
      settle(q, id, (old.n > 0 or old.total > 0) and "found" or "empty")
    else
      -- ONE unit at the cheapest price; the number listed is the total. Not a ladder, and it does not look like one.
      q.store.items[id] = int(q.day) .. ";" .. int(qty) .. ";" .. (tiers == 1 and (int(low) .. ":1") or "")
      q.store.deMin = q.store.deMin or {}
      q.store.deMin[id] = tiers == 1 or nil
      saveHistory(q, id, tiers == 1 and low or 0, qty)
      settle(q, id, qty > 0 and "found" or "empty")
    end
    if variants and not (keep and incomplete) then
      if b and b.groups then
        variants.save(q.store, id, b.groups, q.day, encode, nil, qty, b.unresolvedLow)
      elseif q.store.deVariants and q.store.deVariants[id] and not keep then
        q.store.deVariants[id] = nil
      end
    end
  else
    local tiers = q.tiers[id]
    if tiers or q.unread == 0 then
      local text, total, low = encode(q.day, tiers or {})
      q.store.items[id] = text
      if variants then variants.save(q.store, id, q.variants[id], q.day, encode, tiers) end
      if q.store.deMin then q.store.deMin[id] = nil end
      saveHistory(q, id, low, total)
      settle(q, id, total > 0 and "found" or "empty")
    else
      q.left = q.left + 1
      settle(q, id, "timeout")   -- some rows could not be read: "nothing listed" would be a guess
    end
  end
  if loadedForSure(id) and readSell(id) then q.sells = q.sells + 1 end
  q.done = q.done + 1
end

function Q.step(q)
  local now = GetTime()
  if q.phase == "wait" then
    note(q, "asking for the whole auction house")
    if now - q.sentAt < REPLICATE_TIMEOUT then return end
    local ok, n = pcall(AH.GetNumReplicateItems)   -- last look, in case the list came without its event
    n = ok and tonumber(n) or 0
    if n > 0 then
      beginRead(q, n)
    else
      fallback(q, "the auction house did not answer the whole-house request within " .. REPLICATE_TIMEOUT .. " seconds")
    end
  elseif q.phase == "read" then
    local last = math.min(q.pos + READ_CHUNK, q.n) - 1
    for i = q.pos, last do   -- indexes are 0-based
      if not readRow(q, i) then
        q.pending[#q.pending + 1] = i
      end
    end
    q.pos = last + 1
    note(q, "reading " .. q.pos .. " of " .. q.n .. " auctions")
    if q.pos >= q.n then
      if #q.pending > 0 then
        q.phase, q.pendAt, q.pendNext, q.ppos, q.again = "pending", now, now + 1, 1, {}
      else
        beginSave(q)
      end
    end
  elseif q.phase == "pending" then
    if q.ppos == 1 and now < q.pendNext then return end
    local last = math.min(q.ppos + READ_CHUNK - 1, #q.pending)
    for k = q.ppos, last do
      if not readRow(q, q.pending[k]) then q.again[#q.again + 1] = q.pending[k] end
    end
    q.ppos = last + 1
    if q.ppos > #q.pending then
      q.pending, q.again, q.ppos, q.pendNext = q.again, {}, 1, now + 1
      if #q.pending == 0 or now - q.pendAt >= PENDING_WAIT then
        q.unread = #q.pending
        beginSave(q)
      end
    end
  elseif q.phase == "save" then
    local last = math.min(q.spos + SAVE_CHUNK - 1, #q.ids)
    for k = q.spos, last do saveOne(q, q.ids[k]) end
    q.spos = last + 1
    if lastRun == q.run then q.run.done = q.done end
    note(q, "saving " .. q.done .. " of " .. #q.ids .. " items")
    if q.spos > #q.ids then
      qfinish(q.browse and (q.full and "Gear scan complete" or "Gear scan ended early") or "Quick scan complete")
    end
  elseif q.phase == "bsend" or q.phase == "bmore" then
    loadSome(q)
    note(q, "reading gear: " .. q.nkeys .. " kinds so far")
    if not throttleReady() then
      if now - q.lastMove > THROTTLE_GIVE_UP then
        if q.nkeys > 0 then
          q.full = false
          beginSave(q)
        else
          Q.stop("failed", "the server throttle never cleared")
        end
      end
      return
    end
    local first = q.phase == "bsend"
    q.phase, q.sentAt, q.page = "bwait", now, q.page + 1   -- set before sending: the answer can arrive inside the call
    local ok
    if first then ok = pcall(AH.SendBrowseQuery, browseQuery()) else ok = pcall(AH.RequestMoreBrowseResults) end
    if not ok and quick == q and q.phase == "bwait" then
      if q.nkeys > 0 then
        q.full = false
        beginSave(q)
      else
        Q.stop("failed", "the browse query raised an error")
      end
    end
  elseif q.phase == "bwait" then
    loadSome(q)
    if now - q.sentAt < BROWSE_TIMEOUT then return end
    local before = q.nkeys
    absorb(q, browseResults())   -- last look, in case rows came without an event
    if q.nkeys > before then
      nextPage(q, true)
    elseif q.nkeys > 0 then
      q.full = false
      beginSave(q)
    else
      Q.stop("failed", "the auction house did not answer the gear query within " .. BROWSE_TIMEOUT .. " seconds")
    end
  end
end

-- Reading and saving go frame by frame; waiting is polled like the per-item scan.
local function qtick(q)
  if quick ~= q then return end
  local ok, err = pcall(Q.step, q)
  if not ok and quick == q then
    say("Quick scan stopped by an error: " .. tostring(err))
    Q.stop("error")
  end
  if quick == q then
    local fast = q.phase == "read" or q.phase == "pending" or q.phase == "save"
    C_Timer.After(fast and 0 or POLL, function() qtick(q) end)
  end
end

-- What Kobold's progress bars show: the same fields as a per-item scan, plus `text` (what it is doing).
function Q.progress()
  local q = quick
  local done, total, text = 0, 1, ""
  if q.phase == "wait" then
    text = string.format("asking for the whole auction house (%d s of up to %d)", GetTime() - q.sentAt, REPLICATE_TIMEOUT)
  elseif q.phase == "read" then
    done, total, text = q.pos, q.n, "reading " .. q.pos .. " of " .. q.n .. " auctions"
  elseif q.phase == "pending" then
    done, total, text = q.n, q.n, "waiting for " .. #q.pending .. " auctions the game has not filled in"
  elseif q.phase == "save" then
    done, total, text = q.done, #q.ids, "saving " .. q.done .. " of " .. #q.ids .. " items"
  else
    done, total, text = q.nkeys, math.max(q.nkeys, 1), "reading gear: " .. q.nkeys .. " kinds, page " .. math.max(q.page, 1)
  end
  return { done = done, total = total, found = q.found, empty = q.empty, timeouts = 0, elapsed = GetTime() - q.started, eta = 0,
    label = q.label, text = text, quick = true, phase = q.phase }
end

-- mode: "quick" (the whole house, falling back to gear) or "gear" (the browse alone). True when it started.
function Q.start(mode)
  if scan or quick then
    say("A scan is already running. /koboldscan stop ends it.")
    return false
  elseif type(AH) ~= "table" then
    say("This client does not offer the auction house functions this addon needs.")
    return false
  elseif not ahOpen then
    say("Please open the auction house first, then type the command again.")
    return false
  end
  if mode == "quick" then
    local wait = KoboldsShinyScan_QuickWait()
    if wait > 0 then
      tell("The game allows the whole-auction-house request once per 15 minutes: ready in " .. waitText(wait)
        .. ". Gear (quick), /koboldscan gear, works meanwhile.")
      return false
    end
  end
  local ids, known, gear = knownItems()
  if #ids == 0 then
    say("Nothing to scan: Kobold's item lists are empty.")
    return false
  end
  local store = realmStore()
  local label = mode == "quick" and QUICK_LABEL or GEAR_LABEL
  local q = {
    mode = mode, phase = mode == "quick" and "wait" or "bsend", started = GetTime(), lastMove = GetTime(), sentAt = GetTime(), day = today(), store = store, label = label,
    all = ids, known = known, gear = gear, extra = {},
    variants = {}, loadRoll = {},
    n = 0, pos = 0, tiers = {}, pending = {}, rows = 0, noBuyout = 0, unknown = 0, unknownRows = 0, unknownIds = {}, unread = 0,
    browse = nil, keys = {}, nkeys = 0, page = 0, stale = 0, full = false, unchecked = 0, loadPos = 1, foreign = 0, skipped = 0,
    ids = {}, spos = 1, done = 0, found = 0, empty = 0, kept = 0, left = 0, sells = 0,
  }
  -- Include previous discoveries so a complete scan can retire sold-out listings.
  for id in pairs(store.deExtra or {}) do
    if type(id) == "number" and id > 0 then includeGear(q, id) end
  end
  quick = q
  lastRun = { ids = {}, label = label, total = 0, done = 0, running = true, started = time(), state = {}, quick = true, note = "" }
  q.run = lastRun
  if mode == "quick" then
    say("Quick scan: asking for the whole auction house (one request, allowed once per 15 minutes). Keep the auction house open; /koboldscan stop ends it.")
  else
    say("Gear scan: browsing armour and weapons, uncommon and better. Keep the auction house open; /koboldscan stop ends it.")
  end
  if type(KoboldsShiny_OnScanStarted) == "function" then pcall(KoboldsShiny_OnScanStarted, #ids, label) end
  if mode == "quick" then requestAll(q) else beginBrowse(q) end
  if quick == q then qtick(q) end
  return true
end

-- For Kobold's buttons: does this scanner have the quick scans at all.
function KoboldsShinyScan_HasQuick()
  return true
end

SLASH_KOBOLDSSHINYSCAN1 = "/koboldscan"
SLASH_KOBOLDSSHINYSCAN2 = "/ledgerscan"   -- the name before the addon was renamed
SLASH_KOBOLDSSHINYSCAN3 = "/keboldscan"   -- the old spelling of the name (until 2026-12-13)
SlashCmdList["KOBOLDSSHINYSCAN"] = function(msg)
  local cmd = string.lower((msg or ""):match("^%s*(.-)%s*$"))
  local items = KoboldsShinyScanItems or {}
  if cmd == "" then
    -- What you buy to craft: raw materials plus the crafted parts other recipes use (bars, leather, tubes, bolts).
    startScan({ items.mats or {}, items.parts or {} }, "materials and crafted parts")
  elseif cmd == "mats" then
    startScan({ items.mats or {} }, "materials")
  elseif cmd == "parts" then
    startScan({ items.parts or {} }, "crafted parts")
  elseif cmd == "all" then
    startScan({ items.mats or {}, items.parts or {}, items.crafted or {} }, "materials, crafted parts, then everything else")
  elseif cmd == "quick" then
    Q.start("quick")
  elseif cmd == "gear" then
    Q.start("gear")
  elseif cmd == "stop" then
    if quick then
      Q.stop("stopped")
    elseif scan then
      finish("Scan stopped")
    else
      say("Nothing is running.")
    end
  elseif cmd == "status" then
    status()
  elseif cmd == "faction" or cmd:find("^faction%s") then
    factionCommand(cmd:match("^faction%s*(.-)$"), scan ~= nil or quick ~= nil)
  elseif cmd:find("^[%d,%s]+$") then
    local ids = {}
    for id in cmd:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
    startScan({ ids }, "chosen items")
  elseif type(KoboldsShiny_ScanCommand) == "function" and KoboldsShiny_ScanCommand(cmd) then
    -- a profession ("bs", "lw", ...), "route" or "everything": Kobold picked the items and started the scan
  else
    say("Usage: /koboldscan [mats | parts | all | stop | status | <item ids separated by commas or spaces>]")
    say("/koboldscan faction = which faction has which saved prices on this realm; /koboldscan faction move hands them to the other faction (saved data only).")
    say("One profession only: /koboldscan bs (or lw, tailoring, eng, alch, ench, cook, firstaid, mining), add 'all' for every item of it. /koboldscan route = just the items of your leveling route.")
    say("/koboldscan fav = the recipes you marked as favourites in Kobold (what they make and everything needed to make them).")
    say("/koboldscan everything = every item of all nine professions: materials, parts, products with gear, recipe items (several thousand, about 40 minutes).")
    say("/koboldscan quick = the whole auction house in one request (once per 15 minutes; falls back to gear when the server does not answer). /koboldscan gear = armour and weapons by browsing: cheapest price and number listed only.")
    if type(KoboldsShiny_ScanHelp) == "function" then pcall(KoboldsShiny_ScanHelp) end   -- the scans by the names Kobold's pages use
  end
end

local handlers = {}

function handlers.AUCTION_HOUSE_SHOW()
  ahOpen = true
end

-- Documented to fire twice per close; the second call finds nothing running and does nothing.
function handlers.AUCTION_HOUSE_CLOSED()
  ahOpen = false
  if scan then finish("Auction house closed, scan stopped") end
  if quick then Q.stop("closed") end
end

-- The throttle events carry no payload, but while one search is pending they can only be about it.
local function mark(letter)
  if scan and scan.waiting then scan.thr = scan.thr .. letter end
end

function handlers.AUCTION_HOUSE_THROTTLED_MESSAGE_SENT() mark("S") end
function handlers.AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED() mark("Q") end
function handlers.AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED() mark("D") end
function handlers.AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED() mark("R") end

-- Saves up to one poll interval per item compared with waiting for the next timer tick.
function handlers.AUCTION_HOUSE_THROTTLED_SYSTEM_READY()
  mark("Y")
  safeStep()
end

-- We do not know whether Forever files stackable materials as commodities, so both result kinds are handled.
-- The Blizzard window searches too; results for any item other than the one we are waiting on are ignored.
function handlers.COMMODITY_SEARCH_RESULTS_UPDATED(itemID)
  if scan and scan.waiting and itemID == scan.waiting then
    local tiers = {}
    local n, full = readCommodity(itemID, tiers)
    record(itemID, tiers, full, "commodity", n)
  elseif scan and type(itemID) == "number" and scan.lateFrom[itemID] then
    noteLate(itemID, "commodity", AH.GetNumCommoditySearchResults(itemID) or 0)
  end
end

function handlers.ITEM_SEARCH_RESULTS_UPDATED(itemKey)
  local itemID = type(itemKey) == "table" and itemKey.itemID or nil
  if scan and scan.waiting and itemID == scan.waiting then
    local tiers = {}
    -- A simultaneous search for one suffix cannot answer a scan for the entire item.
    if (tonumber(itemKey.itemSuffix) or 0) ~= (tonumber(scan.key and scan.key.itemSuffix) or 0) then return end
    local n, full, groups = readItems(itemKey, tiers)
    record(itemID, tiers, full, "item", n, groups)
  elseif scan and itemID and scan.lateFrom[itemID] then
    noteLate(itemID, "item", AH.GetNumItemSearchResults(itemKey) or 0)
  end
end

-- The quick scan's events (see Q above). REPLICATE_ITEM_LIST_UPDATE can fire thousands of times a frame while
-- rows are read, so its handler does nothing unless a quick scan is waiting for the list.
function handlers.REPLICATE_ITEM_LIST_UPDATE() Q.onReplicate() end
function handlers.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED() Q.onBrowse(nil) end
function handlers.AUCTION_HOUSE_BROWSE_RESULTS_ADDED(added) Q.onBrowse(added) end
function handlers.AUCTION_HOUSE_BROWSE_FAILURE() Q.onBrowseFailure() end

function handlers.ITEM_KEY_ITEM_INFO_RECEIVED(itemID)
  local N = KoboldsShinyNS
  if not (variants and N and N.deGearInfo and KoboldsShinyDB and type(itemID)=="number") then return end
  if variants.resolve(KoboldsShinyHouse.peek(KoboldsShinyDB.realms),itemID) then
    N.bump()
    if KoboldsShinyFrame and KoboldsShinyFrame:IsShown() then N.refresh() end
  end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
  local ok, err = pcall(handlers[event], ...)
  if not ok then
    say("Error in " .. event .. ": " .. tostring(err))
    if scan then finish("Scan aborted") end
    if quick then Q.stop("error") end
  end
end)
for event in pairs(handlers) do
  -- Registering a name the client does not know raises an error, which would stop the file loading.
  if not pcall(frame.RegisterEvent, frame, event) then
    say("This client has no event " .. event .. ".")
  end
end
