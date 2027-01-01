-- A gear purchase is a single auction at its exact buyout. Only Confirm's
-- left-click can submit one. Scans, result events and timers never spend.
local N, UI, V = KoboldsShinyNS, KoboldsShinyUI, KoboldsShinyVariants
if not (N and N.auction and UI and V) then return end
local A, AH = N.auction, C_AuctionHouse
local floor, min, max = math.floor, math.min, math.max
local Buy = {}
A.buyout = Buy

local function call(fn, ...)
  if type(fn) ~= "function" then return end
  local ok, value = pcall(fn, ...)
  if ok then return value end
end

local function sameKey(a,b)
  return a and b and a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0)
    and (a.itemSuffix or 0) == (b.itemSuffix or 0) and (a.battlePetSpeciesID or 0) == (b.battlePetSpeciesID or 0)
end

local function atHouse()
  return AuctionHouseFrame and AuctionHouseFrame:IsShown() and KoboldsShinyScan_AtAuctionHouse()
end

-- A review has its own quantities and tier ceilings. Repainting the market
-- or a new search changing the saved book cannot raise these prices.
local function prices(r, n)
  local cost, cap = 0, nil
  for _,tier in ipairs(r.tiers) do
    if n <= 0 or tier[1] > r.maxBuy then break end
    local take = min(n,tier[2])
    cost, cap, n = cost + take * tier[1], tier[1], n - take
  end
  if n == 0 then return cost, cap end
end

local function plan(picks, single)
  local out = {}
  for _,p in ipairs(picks) do
    local r = p.row
    local available = r.minimum and 1 or (r.qty or 0)
    local n = min(available, floor(p.qty))
    if n > 0 and r.variant ~= "?" and r.maxBuy and r.buyout <= r.maxBuy then
      local cost, limit = prices(r,n)
      if cost and (not p.limit or limit <= p.limit) then
        out[#out+1] = { row=r, schedule=r, single=single, qty=n, max=n, done=0, paid=0, cost=cost, limit=limit, receipts={} }
      end
    end
  end
  return out
end

-- A cart row is a display total. Only the individual orders and their
-- schedules can authorize a particular suffix, auction and price.
local function buildCart(q)
  local cart={rows={},byItem={},cost=0,profit=0}
  for index,e in ipairs(q.orders) do
    local r=e.row
    local g=cart.byItem[r.item]
    if not g then
      g={item=r.item,name=N.itemName(r.item),title=r.shortName or r.cols[1],
        index=#cart.rows+1,orders={},qty=0,done=0,cost=0,paid=0,profit=0}
      cart.byItem[r.item]=g
      cart.rows[g.index]=g
    end
    g.orders[#g.orders+1]=index
    -- A revised live schedule includes receipt prices at the front. An
    -- original schedule still contains the old ceilings for those positions.
    local committed=prices(e.schedule,e.done)
    local cost=e.paid+e.cost-committed
    local profit=e.qty*r.value-cost
    g.qty,g.done=g.qty+e.qty,g.done+e.done
    g.paid,g.cost,g.profit=g.paid+e.paid,g.cost+cost,g.profit+profit
    cart.cost,cart.profit=cart.cost+cost,cart.profit+profit
    if r.detail.o.boosted then
      cart.seconds=r.cast+r.gap
      cart.boosted=(cart.boosted or 0)+e.qty
    end
  end
  A.priceSetup(cart)
  cart.profit=cart.profit-(cart.station or 0)
  q.cart=cart
end

local function current(q)
  local p = N.ahPage()
  if not (p and p.market and q:IsShown() and N.ahShown() and atHouse()) then return false end
  if q.direct then
    return p.live and (p.live.direct==q or (p.live.peek==q and p.live.direct:IsShown()
        and not p.live.direct.pending and p.live.list:IsShown())) and p.live:IsShown() and p.live.browse:IsShown()
      and not (p.review and (p.review:IsShown() or p.review.pending))
  end
  return p.review==q
end

local function levelMatches(target,key)
  return key.itemLevel==target.ilvl or key.itemLevel==0
end

local function sameRoll(target, key, link, name)
  if not key or key.itemID~=target.item or not levelMatches(target,key) or (key.battlePetSpeciesID or 0)~=0 then return false end
  if link and (type(link) ~= "string" or tonumber(link:match("item:(%d+)")) ~= target.item) then return false end
  -- Zero in a server key is not evidence of a particular gear level.
  -- Require the actual link and independently loaded item data.
  if key.itemLevel==0 then
    if not link then return false end
    local level=call(C_Item and C_Item.GetDetailedItemLevelInfo,link)
    if not level and C_Item and C_Item.GetItemInfo then
      local ok,_,_,_,base=pcall(C_Item.GetItemInfo,target.item)
      if ok then level=base end
    end
    if level~=target.ilvl then return false end
  end
  local roll = V.identify(target.item, link, name, key)
  return roll == target.variant and roll ~= "?"
end

-- Get the server's key from the browse. The suffix on it can be different
-- from the item-link bonus used by the replicated whole-market scan.
local function findKey(r)
  local unresolved = {}
  local results = call(AH.GetBrowseResults)
  if type(results) ~= "table" then return nil,unresolved end
  for _,b in ipairs(results) do
    local k = b.itemKey
    if k and k.itemID == r.item and levelMatches(r,k) and (k.battlePetSpeciesID or 0) == 0 then
      local link = b.itemLink or b.sampleItemLink or b.appearanceLink
      if type(link)~="string" or not link:find("item:",1,true) then link=nil end
      local roll, name = V.identify(r.item,link,b.itemName,k)
      if roll==r.variant then return k end
      if not name then unresolved[#unresolved+1] = k end
    end
  end
  return nil,unresolved
end

local function inspect(q, r)
  if type(r) ~= "table" or r.containsOwnerItem or r.containsAccountItem or r.isOwner or (r.numOwnerItems or 0)>0 then return end
  local id, price, amount = r.auctionID, r.buyoutAmount, r.quantity
  if type(id) ~= "number" or id <= 0 or q.bought[id] or type(price) ~= "number" or price <= 0
    or type(amount) ~= "number" or amount < 1 then return end
  local target = q.entry.row
  if r.itemKey and not sameKey(q.key,r.itemKey) then return end
  if not sameRoll(target, q.key, r.itemLink, r.itemName) then return end
  -- The key locates results. The link independently verifies a random roll
  -- before a buyout can be armed, even if the server echoed the requested key.
  if target.variant and (not r.itemLink or V.identify(target.item, r.itemLink, nil) ~= target.variant) then return end
  if not r.itemLink and not r.itemKey then return end
  local owners = type(r.owners) == "table" and r.owners
  local seller = owners and (#owners>1 and "Multiple sellers" or owners[1])
  return { id=id, price=price, qty=amount, link=r.itemLink, seller=seller,
    owners=owners and table.concat(owners,"\n") }
end

local function sameOffer(a,b)
  return a and b and a.id==b.id and a.price==b.price and a.link==b.link
    and a.owners==b.owners and a.qty==b.qty
end

-- Opaque browse keys are excluded from a batch. A player can still check
-- one such key. Only make it actionable if the live links name one roll.
local function resolveKey(q,n)
  local row = q.entry.row
  if not row.unnamed then return true end
  if row.query ~= q.key.itemSuffix or tostring(row.query) ~= row.variant then return false end
  local key,name,link
  for i=1,n do
    local r = call(AH.GetItemSearchResultInfo,q.key,i)
    if not r or (r.itemKey and not sameKey(q.key,r.itemKey)) then return false end
    if r.itemLink then
      local roll,label,valid = V.identify(row.item,r.itemLink,nil)
      if not valid or not roll or roll=="?" or not label or (key and key~=roll) then return false end
      key,name,link = roll,label,valid
    end
  end
  if not key then return false end
  q.entry.row = A.namedRoll(row,key,name,link)
  return true
end

local function cheaper(a,b)
  return a.price < b.price or (a.price==b.price and a.id<b.id)
end

local function unchanged(a,b)
  if not a or not b or #a~=#b then return false end
  for i,o in ipairs(a) do
    if not sameOffer(o,b[i]) then return false end
  end
  return true
end

local function read(q)
  if not call(AH.HasFullItemSearchResults,q.key) then return nil, "incomplete" end
  local n = call(AH.GetNumItemSearchResults,q.key)
  if type(n) ~= "number" then return nil, "unavailable" end
  q.resultCount=n
  if not resolveKey(q,n) then return nil,"unidentified" end
  local seen, list = {}, {}
  for i=1,n do
    local r = call(AH.GetItemSearchResultInfo,q.key,i)
    if not r then return nil, "unavailable" end
    local o = inspect(q,r)
    if o and not seen[o.id] then
      seen[o.id] = true
      list[#list+1] = o
    end
  end
  table.sort(list,cheaper)
  return list[1], nil, list
end

-- Use the new material prices on each confirmation, even when the offer
-- itself has not moved. No live search may increase the pre-reviewed cap.
local function quote(q, o)
  local r = q.entry.row
  local live = A.buyQuote({item=r.item, lines={{o.price,1}}, listed=1, full=true, variant=r.variant, roll={name=r.name,link=o.link}})
  if not (live and live.value) then return end
  return live.profit,min(r.maxBuy,A.priceLimit(live,r.limits),q.entry.cartLimit or math.huge)
end

-- A complete, current ladder can be returned again immediately after a
-- receipt. Compare tier quantities, independent of the order of sellers.
-- Always save the first verified suffix key and any change in supply.
local function sameStock(q,r,lines)
  if not q.direct or q.entry.version~=N.version() or r.minimum or r.age~=0
      or (r.query and r.query~=q.key.itemSuffix) then return false end
  local tier,remaining,count=0,0,0
  for _,line in ipairs(lines) do
    if remaining==0 then
      tier=tier+1
      if not r.tiers[tier] then return false end
      remaining=r.tiers[tier][2]
    end
    if line[1]~=r.tiers[tier][1] then return false end
    remaining=remaining-line[2]
    count=count+line[2]
    if remaining<0 then return false end
  end
  return remaining==0 and tier==#r.tiers and count==r.listed
end

local function updateBook(q)
  -- Keep other rolls intact. If the live list was incomplete or the game
  -- supplied no usable confirmation of identity, leave the old quote alone.
  if q.previewOnly or not q.checked or not q.key or not KoboldsShinyScan_SaveLadder then return end
  local r, lines, groups = q.entry.row, {}, nil
  if r.variant and (q.key.itemSuffix or 0) == 0 then return end
  for _,o in ipairs(q.checked) do
    local count = o.qty - (q.bought[o.id] and 1 or 0)
    if count > 0 then
      lines[#lines+1] = {o.price,count}
      if r.variant then
        groups = V.add(groups,r.variant,r.name,o.link,o.price,count,false,q.key.itemSuffix)
      end
    end
  end
  if A.live then A.live.note(r,q.key,lines) end
  local same=sameStock(q,r,lines)
  if same and (not r.variant or r.query) then return end
  local previous=same and N.realmItems()[r.item]
  local ok, saved, changed = pcall(KoboldsShinyScan_SaveLadder,r.item,lines,groups,q.key)
  if not ok or not saved then return end
  if same and previous==N.realmItems()[r.item] then
    -- Only the lookup key was new. The full item ladder (including
    -- siblings) is unchanged, so keep the prices on screen in place.
    r.query=q.key.itemSuffix
  elseif changed then A.gearChanged(r.item) end
end

-- Local, on-demand status. Do not include sellers, links or player data.
function Buy.diagnosis(q)
  local r=q and q.entry and q.entry.row
  if not r then return Buy.lastBlock or "Choose a gear row at the auction house." end
  local key=q.key
  local lookup=q.lookup and " / "..q.lookup or ""
  local result=rawget(q,"resultCount")
  return string.format("Item %d  ·  level %s  ·  suffix %s  ·  %s%s%s  ·  %s",
    r.item,tostring(key and key.itemLevel or r.ilvl),tostring(key and key.itemSuffix or r.query or "?"),
    q.phase,lookup,result and ("  ·  "..result.." results") or "",UI.plainText(q.message))
end

function Buy.why(page)
  local f=page and page.live
  local review=page and page.review
  local q=review and review:IsShown() and review or f and f.direct
  local info=Buy.diagnosis(q)
  N.say(info)
  if f and f.peek:IsShown() then N.say("Row  ·  "..Buy.diagnosis(f.peek))
  elseif Buy.lastBlock and info~=Buy.lastBlock then N.say("Last block  ·  "..Buy.lastBlock) end
end

local function set(q, phase, message, offer, preview)
  q.phase, q.message, q.offer = phase, message, offer or false
  q.preview = preview or false
  if phase~="price" then q.revision=false end
  q.gold = call(GetMoney) or false
  if (phase=="stopped" or phase=="blocked" or phase=="uncertain") and q.entry then
    Buy.lastBlock=Buy.diagnosis(q)
  end
  q:Render()
end
-- Nothing can be bought for this target: sold out, over the limit or not
-- identifiable. The market list may then move the fixed button to its next
-- row. A timeout, combat or a busy auction house is never reported here.
local function dry(q)
  if q.direct and not q.previewOnly and q.onDry and q.entry then q.onDry(q.entry.row,q.family) end
end
local function stop(q, reason, empty)
  q.seq = q.seq + 1
  set(q, "stopped", reason)
  if empty then dry(q) end
end

-- Without HasSearchResults, a complete and non-empty answer is the evidence.
local function held(key)
  local has=call(AH.HasSearchResults,key)
  if has==nil then
    return call(AH.HasFullItemSearchResults,key) and (call(AH.GetNumItemSearchResults,key) or 0)>0
  end
  return has
end

local function idsOf(list)
  local ids={}
  for i,o in ipairs(list or {}) do ids[i]=o.id end
  return ids
end

local function problem()
  if not atHouse() then return "Open the auction house." end
  if InCombatLockdown and InCombatLockdown() then return "Leave combat, then refresh." end
  if KoboldsShinyScan_Progress() then return "Wait for the scan to finish." end
  if not (AH and AH.PlaceBid and AH.SendSearchQuery and AH.GetItemSearchResultInfo) then return "Buyouts unavailable. Use Find in AH." end
end

local function ready()
  return not AH.IsThrottledMessageSystemReady or call(AH.IsThrottledMessageSystemReady)
end

local function after(q, delay, fn)
  local seq = q.seq
  C_Timer.After(delay,function()
    if q.seq == seq and current(q) then fn(q) end
  end)
end

-- Throttling may defer a price lookup, never the action of buying.
local function request(q, phase, action)
  local why = problem()
  if why then return stop(q,why) end
  if not ready() then
    if q.phase~="waiting" then set(q,"waiting","Waiting for AH…") end
    after(q,0.25,function() request(q,phase,action) end)
    return
  end
  q.phase = phase
  local ok, sent = pcall(action)
  if not ok or sent == false then stop(q,"Search unavailable. Refresh or use Find in AH.") end
end

-- A repeated SendSearchQuery can be silent on Forever. Refresh an
-- existing result set, and never treat that previous copy as the reply.
local arrived
local function search(q, key, retry)
  q.key, q.pages, q.resultCount = key, 0, nil
  call(AH.GetItemKeyInfo,key)
  set(q,"search",retry and "Retrying live price…" or "Looking up live prices…")
  request(q,"search",function()
    local held = call(AH.HasSearchResults,key)
    if held and AH.RefreshItemSearchResults then
      q.lookup="refresh"
      return AH.RefreshItemSearchResults(key)
    end
    local order = Enum and Enum.AuctionHouseSortOrder or {}
    q.lookup=retry and "retry" or "search"
    local result = AH.SendSearchQuery(key,{{sortOrder=order.Buyout or 4,reverseSort=false},
      {sortOrder=order.Bid or 3,reverseSort=false}},true)
    -- A cold key can miss the very first request despite having item
    -- data. Retry the lookup once only if the game still holds no result.
    -- The original timeout applies to both attempts. Never retry a bid.
    if held==false and not retry then
      after(q,2.4,function()
        if q.phase=="search" and q.key==key and call(AH.HasSearchResults,key)==false then
          search(q,key,true)
        end
      end)
    end
    -- Some searches populate the cache without firing UPDATED. A transition
    -- from no results to a new, complete book can be checked in that case.
    if held==false then
      local tries=0
      local function check()
        if q.phase~="search" or q.key~=key then return end
        if call(AH.HasSearchResults,key) and call(AH.HasFullItemSearchResults,key)
            and (call(AH.GetNumItemSearchResults,key) or 0)>0 then return arrived(q) end
        tries=tries+1
        if tries<8 then after(q,.35,check) end
      end
      after(q,.35,check)
    end
    return result
  end)
end

-- A full scan contains link bonuses, not the auction house's search
-- keys. A fresh name browse supplies both those keys and a lower bound
-- on the price for each. Search only rolls that can beat the best real
-- listing seen so far. In particular, my own cheap auction cannot win.
local present
local function useChoice(q,p)
  q.entry.row,q.entry.schedule,q.entry.cartLimit=p.row,p.row,p.limit
end

local function consider(q,offer)
  local pool=q.pool
  local margin,limit=quote(q,offer)
  if margin and margin>0 and limit and offer.price<=limit then
    if not pool.best or cheaper(offer,pool.best.offer) then
      pool.best={offer=offer,key=q.key,choice=pool.active.choice}
    end
  else pool.blocked=true end
end

local function groupNext(q)
  local pool=q.pool
  while true do
    local nextKey=table.remove(pool.queue,1)
    if not nextKey or (pool.best and nextKey.low>=pool.best.offer.price) then break end
    pool.active=nextKey
    if nextKey.choice then useChoice(q,nextKey.choice) end
    -- After a receipt, stale browse minimums can point at the same
    -- auction again. Re-read the game's complete book for a key we
    -- just verified in this run. Manual Refresh always starts clean.
    local seen=q.recent[nextKey.id]
    local o
    if nextKey.choice and q.continuing and seen and GetTime()-seen<6
        and call(AH.HasSearchResults,nextKey.key) then
      q.key=nextKey.key
      local list
      o,_,list=read(q)
      if o then nextKey.seen,nextKey.ids=true,idsOf(list) end
    end
    if not o then return search(q,nextKey.key) end
    consider(q,o)
  end
  q.pool=false
  local win=pool.best
  if not win then return stop(q,pool.blocked and "No offers within limits." or "No eligible buyout. Try Refresh.",true) end
  useChoice(q,win.choice)
  q.key=win.key
  local offer,_,list=read(q)
  if not sameOffer(offer,win.offer) then return stop(q,"Offer changed. Try Refresh.") end
  return present(q,offer,list)
end

-- One name browse and one search per suffix serve a whole run of
-- purchases. An auction ID and its buyout never change, so an answer the
-- game still holds stays usable until that auction is bought or gone.
-- Only a suffix not searched yet, or one that lost its answer, is asked
-- for again. Refresh, another item or 90 seconds start from a new browse.
local function regroup(q)
  local memo,row=q.memo,q.entry.row
  if not (memo and q.family and memo.item==row.item and GetTime()-memo.at<90) then return false end
  for roll in pairs(q.family) do
    if not memo.rolls[roll] then return false end
  end
  local pool={pages=0,keys=memo.keys,queue={},searching=true}
  q.pool=pool
  for _,entry in pairs(memo.keys) do
    local choice=entry.roll and q.family[entry.roll]
    entry.choice=choice or nil
    if choice and entry.seen and held(entry.key) then
      pool.active=entry
      useChoice(q,choice)
      q.key=entry.key
      local o,err,list=read(q)
      if o then
        entry.ids,entry.low=idsOf(list),o.price
        consider(q,o)
      else
        -- An answer that lost auctions nobody here bought is asked for again.
        local expected=err~=nil
        for _,id in ipairs(entry.ids or {}) do
          if not q.bought[id] then expected=true end
        end
        if expected then pool.queue[#pool.queue+1]=entry end
      end
    elseif choice or not (entry.seen or entry.roll) then
      pool.queue[#pool.queue+1]=entry
    end
  end
  table.sort(pool.queue,function(a,b)
    if a.low~=b.low then return a.low<b.low end
    return (a.key.itemSuffix or 0)<(b.key.itemSuffix or 0)
  end)
  groupNext(q)
  return true
end

local function groupPage(q,added)
  local pool=q.pool
  if not pool or pool.searching then return end
  local hits=call(AH.GetBrowseResults)
  local row=q.entry.row
  local function collect(results)
    if type(results)~="table" then return end
    for _,b in ipairs(results) do
      local k=b.itemKey
      if k and k.itemID==row.item and levelMatches(row,k) and (k.battlePetSpeciesID or 0)==0 then
        local id=(k.itemLevel or 0)..":"..(k.itemSuffix or 0)
        local roll,label=V.identify(row.item,b.itemLink or b.sampleItemLink or b.appearanceLink,b.itemName,k)
        local choice=q.family[roll]
        -- A key with no readable name can only be matched by its result link.
        if choice or not label then
          pool.keys[id]={key=k,id=id,choice=choice,roll=choice and roll or nil,low=tonumber(b.minPrice) or 0}
        end
      end
    end
  end
  collect(hits)
  collect(added)
  if not hits and not added then return end
  if call(AH.HasFullBrowseResults)==false then
    pool.pages=pool.pages+1
    if pool.pages>12 or not AH.RequestMoreBrowseResults then return stop(q,"Incomplete gear list. Try Refresh.") end
    return request(q,"browse",function() AH.RequestMoreBrowseResults() end)
  end
  for _,entry in pairs(pool.keys) do pool.queue[#pool.queue+1]=entry end
  table.sort(pool.queue,function(a,b)
    if a.low~=b.low then return a.low<b.low end
    return (a.key.itemSuffix or 0)<(b.key.itemSuffix or 0)
  end)
  pool.searching=true
  local rolls={}
  for roll in pairs(q.family) do rolls[roll]=true end
  q.memo={item=row.item,at=GetTime(),keys=pool.keys,rolls=rolls}
  return groupNext(q)
end

-- Some clients supply a base name for every key. Wait briefly for cached
-- names, then inspect the links for those still unnamed, one key at a time.
-- The same bounded request timeout applies across all the candidates.
local function browseArrived(q)
  local key,unknown = findKey(q.entry.row)
  if key then return search(q,key) end
  if #unknown==0 or q.resolving then return end
  q.resolving = true
  after(q,0.7,function()
    if q.phase~="browse" then return end
    local match,keys = findKey(q.entry.row)
    if match then return search(q,match) end
    q.candidates = keys
    if keys[1] then search(q,table.remove(keys,1)) end
  end)
end

-- Ask for the item first, as in the scanner. A catalogue price or name
-- doesn't mean the game has the item data it needs to answer the query.
local function itemKey(r)
  if r.liveKey then return r.liveKey end
  local key=call(AH.MakeItemKey,r.item)
  local level=r.ilvl
  if key and key.itemID==r.item and (key.battlePetSpeciesID or 0)==0
      and (key.itemLevel==r.ilvl or key.itemLevel==0) then level=key.itemLevel end
  return {itemID=r.item,itemLevel=level,itemSuffix=r.query or 0,battlePetSpeciesID=0}
end

-- Rows from the live list carry the auction house's own key for every roll.
-- The name browse that would find those keys is not needed, and it would
-- replace the gear list the live reading is paging through.
local function known(q)
  local pool,rolls={pages=0,keys={},queue={},searching=true},{}
  for roll,choice in pairs(q.family) do
    local key=choice.row.liveKey
    if not key then return false end
    local id=(key.itemLevel or 0)..":"..(key.itemSuffix or 0)
    local entry={key=key,id=id,choice=choice,roll=roll,low=choice.row.buyout}
    pool.keys[id]=entry
    pool.queue[#pool.queue+1]=entry
    rolls[roll]=true
  end
  if not pool.queue[1] then return false end
  table.sort(pool.queue,function(a,b)
    if a.low~=b.low then return a.low<b.low end
    return (a.key.itemSuffix or 0)<(b.key.itemSuffix or 0)
  end)
  q.pool=pool
  q.memo={item=q.entry.row.item,at=GetTime(),keys=pool.keys,rolls=rolls}
  groupNext(q)
  return true
end

local function begin(q)
  local e=q.entry
  local r=e.row
  if q.family and (regroup(q) or known(q)) then return end
  if q.family and AH.SendBrowseQuery and AH.GetBrowseResults then
    q.pool={pages=0,keys={},queue={}}
  else
    local key=e.key or ((not r.variant or r.query) and itemKey(r))
    if key then
      -- Later in the same run, an answer the game still holds for this
      -- exact key needs no second search.
      if q.direct and q.continuing and held(key) then
        q.key=key
        local offer,_,list=read(q)
        if offer then return present(q,offer,list) end
      end
      return search(q,key)
    end
    local k = findKey(r)
    if k then return search(q,k) end
  end
  set(q,"browse","Finding this gear…")
  q.lookup="browse"
  request(q,"browse",function()
    local order = Enum and Enum.AuctionHouseSortOrder or {}
    local filters = Enum and Enum.AuctionHouseFilter or {}
    return AH.SendBrowseQuery({ searchString=N.itemName(r.item),
      sorts={{sortOrder=order.Price or 0,reverseSort=false},{sortOrder=order.Name or 1,reverseSort=false}},
      filters={filters.UncommonQuality or 8,filters.RareQuality or 9,filters.EpicQuality or 10},
      itemClassFilters={{classID=2},{classID=4}} })
  end)
end

local function load(q)
  if not current(q) or q.pending then return end
  q.seq = q.seq + 1
  q.key, q.checked, q.pages, q.lookup, q.resultCount = false, false, 0, false, nil
  q.candidates,q.resolving,q.pool={},false,false
  local e = q.entry
  e.available,e.live = nil,nil
  if e.done >= e.qty then return set(q,"done","Target reached. Choose another line or go back.") end
  q.ceiling = select(2,prices(e.schedule,e.done+1))
  local why = problem()
  if why then return stop(q,why) end
  local r = e.row
  after(q,10,function()
    if q.phase=="waiting" then return stop(q,"AH busy. Try Refresh.") end
    if q.phase=="browse" then return stop(q,"No matching gear. Refresh the scan.",true) end
    if q.phase=="search" or q.phase=="more" then return stop(q,"No AH reply. Try Refresh.") end
  end)
  local item=C_Item
  if not (item and item.RequestLoadItemDataByID and call(item.IsItemDataCachedByID,r.item)==false) then
    return begin(q)
  end
  set(q,"loading","Loading gear data…")
  call(item.RequestLoadItemDataByID,r.item)
  local tries=0
  local function loaded()
    if q.phase~="loading" then return end
    if call(item.IsItemDataCachedByID,r.item) then return begin(q) end
    tries=tries+1
    -- An already-open result set is independently refreshable even when
    -- the item cache hasn't finished loading its tooltip.
    if tries==5 and not q.family and (not r.variant or r.query) then
      local key=e.key or itemKey(r)
      if call(AH.HasSearchResults,key) and AH.RefreshItemSearchResults then return search(q,key) end
    end
    if tries>=40 then return stop(q,"Item data missing. Try Refresh.") end
    after(q,.1,loaded)
  end
  after(q,.05,loaded)
end

-- A user may expand one item to the live supply, even when Gear only
-- provided just a minimum. Keep the agreed tiers until the user changes
-- the quantity. Batch targets must stay inside their original allocation.
local function available(e, list, liveLimit)
  local count, tiers = e.done, {}
  for _,receipt in ipairs(e.receipts) do tiers[#tiers+1] = receipt end
  local ceiling = min(e.row.maxBuy,liveLimit)
  for _,o in ipairs(list) do
    if o.price > ceiling then break end
    count = count + o.qty
    local last = tiers[#tiers]
    if #tiers > e.done and last[1] == o.price then last[2] = last[2]+o.qty
    else tiers[#tiers+1] = {o.price,o.qty} end
  end
  e.available = count - e.done
  e.live = {tiers=tiers, maxBuy=e.row.maxBuy}
  if e.single then e.max=count end
end

local function changeOrder(q,n,cost,limit)
  local e = q.entry
  q.total,q.cost = q.total+n-e.qty,q.cost+cost-e.cost
  e.qty,e.cost,e.limit = n,cost,limit
  buildCart(q)
  if e.done<n then q.ceiling = select(2,prices(e.schedule,e.done+1)) end
end

present = function(q,offer,list)
  local e = q.entry
  e.key, q.checked = q.key, list
  updateBook(q)
  local margin,limit = quote(q,offer)
  offer.margin = margin
  available(e,list,limit or 0)
  q.seq = q.seq + 1
  if not margin or margin<=0 or not limit or offer.price>limit then
    local why=margin and limit and ("Lowest "..A.coin(offer.price).." exceeds your limit of "..A.coin(limit)..".")
      or "Scan Materials for current prices."
    set(q,"blocked",why,nil,offer)
    return dry(q)
  end
  -- A direct purchase has no reserved tiers. Display the verified price
  -- on the live list and require a fresh click on that exact listing.
  if q.direct then q.ceiling=offer.price end
  if offer.price > q.ceiling then
    -- A disappearing tier can make the next copy dearer but still profitable.
    -- Preview the exact replacement quantity and cost without changing either.
    local n = min(e.qty,e.done+e.available)
    local cost,cap = prices(e.live,n)
    q.revision = {qty=n,cost=cost,limit=cap}
    return set(q,"price","Above limit. Updated target   "..(q.total-e.qty+n).."   ·   Total budget   "
      ..A.coin(q.cost-e.cost+cost).." including purchases.",nil,offer)
  end
  set(q,"ready","Confirm one auction at the displayed price.",offer)
end

arrived = function(q)
  if q.pool and not q.pool.active.choice then
    -- Opaque browse keys sometimes acquire names only in their item links.
    -- A link can select a roll only from this row's eligible set.
    local n=call(AH.GetNumItemSearchResults,q.key) or 0
    for i=1,n do
      local hit=call(AH.GetItemSearchResultInfo,q.key,i)
      local roll=hit and V.identify(q.entry.row.item,hit.itemLink,nil)
      if q.family[roll] then
        q.pool.active.choice,q.pool.active.roll=q.family[roll],roll
        useChoice(q,q.pool.active.choice)
        break
      end
    end
    if not q.pool.active.choice and call(AH.HasFullItemSearchResults,q.key) then
      q.pool.active.seen=true
      return groupNext(q)
    end
  end
  local offer, err, list = read(q)
  if err == "incomplete" and q.pages < 20 and AH.RequestMoreItemSearchResults then
    q.pages = q.pages + 1
    set(q,"more","Loading more offers…")
    -- The return value is hasFullResults. False is normal until the page arrives.
    request(q,"more",function() AH.RequestMoreItemSearchResults(q.key) end)
    return
  end
  if q.pool and err~="incomplete" then
    if err then return stop(q,"Incomplete results. Try Refresh.") end
    local pool=q.pool
    pool.active.seen,pool.active.ids=true,idsOf(list)
    if offer then
      -- The cheapest copy still for sale, not the browse's older minimum.
      pool.active.low=offer.price
      q.recent[pool.active.id]=GetTime()
      consider(q,offer)
    elseif pool.active.choice and call(AH.GetNumItemSearchResults,q.key)==0 then
      -- Only retire a sold-out suffix after a positive key match.
      q.checked=list
      updateBook(q)
      q.checked=false
    end
    return groupNext(q)
  end
  if err=="unidentified" then return stop(q,"Cannot verify a single suffix for this listing. Refresh or scan again.",true) end
  if err then return stop(q,"Incomplete results. Refresh for a full price check.") end
  if not offer and q.candidates[1] then return search(q,table.remove(q.candidates,1)) end
  if not offer then
    -- A complete, empty result for a known key can retire that tier. A
    -- guessed suffix, own auctions or unverifiable links cannot prove it.
    local r=q.entry.row
    if q.direct and (not r.variant or (r.query and r.query==q.key.itemSuffix))
        and call(AH.GetNumItemSearchResults,q.key)==0 then
      q.checked=list
      updateBook(q)
    end
    return stop(q,"No matching buyout. Refresh or choose another item.",true)
  end
  present(q,offer,list)
end

-- A receipt and the item list can arrive in either order. Disable the old
-- button immediately, then read the current list once after the burst of
-- updates. Only a missing or incomplete list needs a new search.
local function advance(q,message)
  -- Offers seen before this purchase that nobody here has bought yet.
  local more=false
  for _,o in ipairs(q.checked or {}) do
    if not q.bought[o.id] then more=true break end
  end
  q.seq = q.seq + 1
  q.checked, q.entry.available, q.entry.live = false, nil, nil
  q.ceiling = select(2,prices(q.entry.schedule,q.entry.done+1))
  set(q,"settling",message)
  local started=GetTime()
  local function check()
    local why = problem()
    if why then return stop(q,why) end
    if not ready() then
      if GetTime()-started>=10 then return stop(q,"Auction house still busy. Refresh in a moment.") end
      return after(q,q.direct and 0.05 or 0.25,check)
    end
    -- Several suffixes: the answers already held decide, and load() only
    -- browses again when they cannot.
    if q.family then return load(q) end
    local offer,err,list = read(q)
    if offer then return present(q,offer,list) end
    -- A complete list with nothing left of what was seen before is used up.
    if q.direct and not err and not more and q.key then
      return stop(q,"No matching buyout. Refresh or choose another item.",true)
    end
    load(q)
  end
  -- The live list re-arms on the next frame. Bought auctions are left out
  -- by ID, so the order of the receipt and the list update does not matter.
  after(q,q.direct and 0.02 or 0.25,check)
end

-- The bid did not become a purchase. An auction that is gone is left out
-- and the next one armed. One the auction house only dropped or refused is
-- still for sale, so it is armed again. Three in a row stop the run.
local function lost(q,o,message,gone)
  q.pending=false
  if gone then q.bought[o.id]=true end
  q.misses=q.misses+1
  if not current(q) then return end
  if q.reselect then return q:Follow(q.wanted,true,q.wantedLimit,q.wantedFamily) end
  if q.misses>=3 then return stop(q,"Three buyouts in a row failed. Refresh, or scan again.") end
  q.continuing=true
  advance(q,message)
end

-- Kept private to this file: only the visible button's left-button release
-- can reach PlaceBid, once, after re-reading the auction that was displayed.
local function confirm(q, button, main)
  local pressed = q.pressed
  q.pressed = false
  if button ~= "LeftButton" or not current(q) or q.phase ~= "ready" or q.pending or not q.offer then return end
  if pressed and not sameOffer(pressed,q.offer) then return end
  local why = problem()
  if why then return stop(q,why) end
  if not ready() then return advance(q,"Auction house busy. Checking again…") end
  local seen, e = q.offer, q.entry
  if e.done >= e.qty then return stop(q,"Target reached.") end
  local o = read(q)
  if not sameOffer(o,seen) then return advance(q,"Listing changed. Checking the next auction…") end
  local margin,limit=quote(q,o)
  if not margin or margin<=0 or not limit or o.price>limit or o.price>q.ceiling then
    return stop(q,"Price or profit changed. Refresh the listing.")
  end
  local gold = call(GetMoney)
  if not gold or gold < o.price then return stop(q,"Not enough gold for this auction.") end
  o.margin = margin
  o.version = N.version()
  o.gold = gold
  if main and main~=q then
    -- Only the main control owns payment, receipts and the cart. Preserve
    -- its selection while buying a different verified row under the mouse.
    main.entry,main.checked,main.key,main.ceiling=e,q.checked,q.key,q.ceiling
    main.reselect,main.pressed,main.pool=true,false,false
    q:Close()
    q=main
  end
  q.seq, q.pending, q.acted = q.seq + 1, o, GetTime()
  set(q,"buying","Waiting for the auction house…",o)
  local ok, accepted = pcall(AH.PlaceBid,o.id,o.price)
  if not ok or accepted == false then
    q.pending = false
    return stop(q,"Buyout blocked. No retry was sent.")
  end
  local function uncertain()
    if q.pending == o then
      set(q,"uncertain","No receipt yet. Check your mail before retrying.",o)
    end
  end
  if not q.direct then return after(q,10,uncertain) end
  -- The auction house sometimes drops a bid without a word. No receipt
  -- and not a copper spent after three seconds: nothing was bought, and
  -- the same auction is offered again. Any change in gold keeps the
  -- careful wait.
  after(q,3,function()
    if q.pending ~= o then return end
    if call(GetMoney) == o.gold then return lost(q,o,"No answer. Checking that auction again…") end
    after(q,7,uncertain)
  end)
end

-- A bound key is one press for one auction, through the same checks as the
-- fixed button: the offer on its face, verified, within limits, one bid.
function Buy.key(q)
  if not q.direct or q.previewOnly or q.buy.off or not q.buy:IsShown() then return end
  q.pressed = false
  confirm(q,"LeftButton")
end

-- One row is reused for many items as the list scrolls. Remember the
-- exact offer on mouse-down, and require that same offer, row and gesture
-- on release. Hovering and the lookup timers never reach confirm().
function Buy.bindPrice(line,button,main,source)
  local press
  local function down(control,mouse)
    press=nil
    if mouse~="LeftButton" or (control==line and not (IsAltKeyDown and IsAltKeyDown())) then return end
    local q=source(line)
    if q and q.phase=="ready" and q.offer and not button.off then
      press={control=control,q=q,offer=q.offer,serial=q.seq}
    end
  end
  local function release(control,mouse)
    local held=press
    press=nil
    if not held or mouse~="LeftButton" or held.control~=control or main.pending or not current(main)
        or button.off or not button:IsShown() or not line:IsShown() then return end
    local q=source(line)
    if not q or q~=held.q or q.seq~=held.serial or not sameOffer(held.offer,q.offer) then return end
    q.pressed=held.offer
    confirm(q,mouse,main)
  end
  button:RegisterForClicks("LeftButtonUp")
  button:HookScript("OnMouseDown",down)
  button:SetScript("OnClick",release)
  line:HookScript("OnMouseDown",down)
  line:HookScript("OnClick",function(self,mouse)
    if IsAltKeyDown and IsAltKeyDown() and not (IsShiftKeyDown and IsShiftKeyDown()) then release(self,mouse)
    else press=nil end
  end)
  line:HookScript("OnHide",function() press=nil end)
end

local function complete(q,id)
  local paid = q.pending
  if not paid or id ~= paid.id then return end
  local e = q.entry
  q.pending, q.bought[id] = false, true
  if e.available then e.available = max(0,e.available-1) end
  local finished=q.sourceCart and q.sourceCart:Consume(e.row,paid.price)
  if q.direct then
    q.count,q.paid,q.misses,q.acted=q.count+1,q.paid+paid.price,0,GetTime()
    if q.onBought then q.onBought() end
    if atHouse() and N.version()==paid.version then updateBook(q) end
    if not current(q) then return end
    -- With or without a cart, the list may move the button on after this.
    q.followCart=finished~=true and not q.reselect
    if finished and not q.reselect then
      q.ended=true
      return q:Follow(nil)
    end
    if q.followCart then N.ahPriceChanged() end
    q.continuing,q.hurry=true,true
    -- This roll's share of the cart is bought. Never arm one more copy of
    -- it: wait for the list to hand over the next chosen item.
    if finished==false and not q.reselect and not q.sourceCart.byKey[e.row.key] then
      if q.family then q.family[e.row.variant]=nil end
      if not (q.family and next(q.family)) then
        q.seq=q.seq+1
        set(q,"settling","Purchased. Next item…")
        return after(q,1,function()
          if q.phase=="settling" then stop(q,"Select the next item.") end
        end)
      end
    end
    local sameGroup=q.family and q.wanted and q.wanted.item==e.row.item
    if not q.wanted or (q.wanted.key~=e.row.key and not sameGroup) or q.reselect then
      return q:Follow(q.wanted,true,q.wantedLimit,q.wantedFamily)
    end
    return advance(q,"Purchased. Checking the next auction…")
  end
  e.receipts[#e.receipts+1] = {paid.price,1}
  e.paid, e.done = e.paid + paid.price, e.done + 1
  q.paid, q.done = q.paid + paid.price, q.done + 1
  -- Replace exactly one reserved price with the receipt. Unrelated and
  -- duplicate receipts have already returned, and no repricing is implied.
  local cart=q.cart
  local g=cart.byItem[e.row.item]
  local saved=q.ceiling-paid.price
  g.done,g.paid=g.done+1,g.paid+paid.price
  g.cost,g.profit=g.cost-saved,g.profit+saved
  cart.cost,cart.profit=cart.cost-saved,cart.profit+saved
  q.lastBuy = "Bought "..e.row.name.." for "..A.coin(paid.price).."   ·   Auction "..paid.id
  -- The player can go Back while payment is pending. Apply the receipt to
  -- its snapshot only if a newer scan hasn't already replaced that book.
  if atHouse() and N.version()==paid.version then updateBook(q) end
  if not current(q) then return end
  if e.done >= e.qty then
    if q.done == q.total then return set(q,"done","Purchase complete. Collect your gear from the mailbox.") end
    set(q,"done","Quantity reached. Checking the next item…")
    return after(q,0.40,function() q:Next() end)
  end
  advance(q,"Purchased. Checking the next auction…")
end

local function onEvent(q,event,arg)
  if event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then return complete(q,arg) end
  if event=="AUCTION_HOUSE_CLOSED" then
    q.pending=false
    for id in pairs(q.bought) do q.bought[id]=nil end
    if q.direct then
      q.count,q.paid,q.wanted,q.ended,q.followCart=0,0,false,false,false
      q.memo,q.misses=false,0
      if q.sourceCart then q.sourceCart:Clear() end
      if q.onClosed then q.onClosed() end
    end
    q:Close()
    return
  end
  if event=="AUCTION_HOUSE_SHOW_ERROR" and q.pending then
    if q.direct and not q.previewOnly then
      local codes=Enum and Enum.AuctionHouseError or {}
      -- A database error is not the answer to this bid. Keep waiting.
      if arg==(codes.DatabaseError or 10) then return end
      local gone=arg==(codes.ItemNotFound or 4)
      return lost(q,q.pending,gone and "That auction is gone. Checking the next…"
        or "The auction house refused. Checking again…",gone)
    end
    q.pending=false
    return stop(q,"Buyout not confirmed. Check the listing and refresh.")
  end
  if not current(q) or q.pending then return end
  if event=="PLAYER_MONEY" then
    q.gold = call(GetMoney) or false
    return q:Render()
  end
  if event=="PLAYER_REGEN_DISABLED" then return stop(q,"Leave combat, then refresh.") end
  if q.phase == "browse" and (event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
      or ((event=="ITEM_KEY_ITEM_INFO_RECEIVED" or event=="ITEM_DATA_LOAD_RESULT") and arg==q.entry.row.item)) then
    if q.pool then
      if event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then groupPage(q,arg) end
    else browseArrived(q) end
  elseif (event=="ITEM_SEARCH_RESULTS_UPDATED" or event=="ITEM_SEARCH_RESULTS_ADDED") and sameKey(q.key,arg) then
    if q.phase=="search" or q.phase=="more" then
      arrived(q)
    elseif q.phase=="ready" or q.phase=="price" or q.phase=="blocked" then
      local o,_,list = read(q)
      if not sameOffer(o,q.offer or q.preview) then
        advance(q,"Listing changed. Checking the next auction…")
      elseif not unchanged(q.checked,list) then
        present(q,o,list)
      end
    end
  end
end

function A.reviewing(key)
  local page = N.ahPage()
  local q = page and page.review
  if q and current(q) then return sameKey(q.key,key) end
  q=page and page.live and page.live.direct
  if q and current(q) and sameKey(q.key,key) then return true end
  q=page and page.live and page.live.peek
  return q and current(q) and sameKey(q.key,key)
end

function Buy.bind(q)
  q.direct=rawget(q,"direct")==true
  q.previewOnly,q.lookup=false,false
  q.seq, q.pending, q.offer, q.key = 0, false, false, false
  q.preview, q.revision, q.checked = false, false, false
  q.pool,q.family,q.wantedFamily=false,false,false
  q.recent,q.continuing={},false
  q.entry, q.orders, q.phase, q.bought = false, {}, "closed", {}
  -- Use a fixed button. Fitting its label on refresh must not move the click target.
  q.buy = UI.button(q.card,"Buy one",200,function(_,button) confirm(q,button) end,
    { "Confirm one auction", "Only this item, suffix and buyout. Wait for the receipt before buying another." },true)
  q.buy:RegisterForClicks("LeftButtonUp")
  -- Never transfer the release of a held button to a replacement listing.
  q.pressed = false
  q.buy:HookScript("OnMouseDown",function(_,button)
    if button=="LeftButton" then q.pressed=q.offer or {} end
  end)
  UI.primary(q.buy)
  function q:Close()
    self.seq = self.seq + 1
    self.phase, self.offer = "closed", false
    if self.pressed then self.pressed={} end
    self.buy:SetEnabled(false)
    self:Hide()
    if self.inline then self.market.browse:Show() self.market.footer:Show() end
  end
  function q:Select(index)
    if self.pending or not self.orders[index] then return end
    self.at, self.entry = index,self.orders[index]
    if not self.inline then self.offers:SetOffset(0) end
    load(self)
  end
  function q:Refresh()
    if not self.pending then load(self) end
  end
  function q:UpdatePlan()
    if not current(self) or self.phase~="price" or self.pending or not self.revision then return end
    local why = problem()
    if why then return stop(self,why) end
    local e,revision = self.entry,self.revision
    local o,_,list = read(self)
    if not unchanged(self.checked,list) then return advance(self,"Prices changed. Checking the new total…") end
    local _,limit = quote(self,o)
    if not limit or limit<revision.limit then return present(self,o,list) end
    e.schedule = e.live
    e.max = min(e.max,e.done+e.available)
    changeOrder(self,revision.qty,revision.cost,revision.limit)
    advance(self,"Plan updated. Checking the next listing…")
  end
  function q:Quantity(n)
    if self.pending or not self.entry then return end
    local e = self.entry
    n = max(e.done,1,min(e.max,floor(n)))
    if n == e.qty then return end
    -- Max may include newly discovered supply. Only Update plan may
    -- replace a ceiling after the live price has exceeded it.
    local schedule = e.single and n>e.qty and self.phase=="ready" and e.live or e.schedule
    local cost,limit = prices(schedule,n)
    if not cost then return end
    e.schedule = schedule
    changeOrder(self,n,cost,limit)
    if e.done == n or self.phase=="done" then load(self)
    elseif self.phase=="price" then present(self,self.preview,self.checked)
    else self:Render() end
  end
  q:SetScript("OnEvent",function(self,event,...)
    local ok,err = pcall(onEvent,self,event,...)
    if not ok then
      if current(self) then stop(self,"Unable to verify this auction. Use Find in AH.") end
      N.say("Buyout review: "..tostring(err))
    end
  end)
  for _,event in ipairs({"ITEM_SEARCH_RESULTS_UPDATED","ITEM_SEARCH_RESULTS_ADDED",
      "ITEM_KEY_ITEM_INFO_RECEIVED","ITEM_DATA_LOAD_RESULT","PLAYER_MONEY",
      "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED","AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
      "AUCTION_HOUSE_PURCHASE_COMPLETED","AUCTION_HOUSE_SHOW_ERROR","AUCTION_HOUSE_CLOSED","PLAYER_REGEN_DISABLED"}) do
    pcall(q.RegisterEvent,q,event)
  end
end

-- The highlighted market row owns just one active lookup. Keep this
-- separate from the optional cart and use the same guarded Buy 1 handler.
function Buy.bindDirect(q)
  q.direct,q.inline,q.card,q.sourceCart=true,false,q,false
  Buy.bind(q)
  q.count,q.paid,q.wanted,q.reselect,q.ended,q.followCart=0,0,false,false,false,false
  q.memo,q.misses,q.hurry,q.onDry,q.onClosed,q.onBought=false,0,false,false,false,false
  q.acted=false
  q:Hide()
  function q:Follow(row,force,cartLimit,family)
    if force then self.ended,self.followCart=false,false end
    if self.ended then row=nil end
    cartLimit=cartLimit or false
    self.wanted,self.wantedLimit,self.wantedFamily=row or false,cartLimit,family or false
    self:Show()
    if self.pending then
      -- Preserve the offer, key and ceiling until its own receipt arrives.
      self.reselect=self.reselect or force or self.phase=="closed"
      return self:Render()
    end
    self.reselect=false
    local hurry=self.hurry
    self.hurry=false
    local old=self.entry and self.entry.row
    if force or not row or not old or old.item~=row.item or self.phase=="closed" then
      self.recent,self.continuing,self.memo={},false,false
    end
    if force then self.misses=0 end
    local previous=self.family
    self.family=family or false
    -- A fresh result can rank a different suffix first. A repaint from
    -- saving that result must not select the old scan favourite again.
    if family and old and row and row.item==old.item and family[old.variant] then
      local active=family[old.variant]
      row,cartLimit=active.row,active.limit
    end
    if previous and not family or family and not previous then force=true end
    if not force and old and row and old.key==row.key and old.ilvl==row.ilvl
        and old.maxBuy==row.maxBuy and self.phase~="closed" and (self.entry.cartLimit==cartLimit
          or (self.phase=="ready" and self.offer and (not cartLimit or self.offer.price<=cartLimit))) then
      self.entry.cartLimit=cartLimit
      self.entry.row,self.entry.schedule,self.entry.version=row,row,N.version()
      return self:Render()
    end
    self.seq=self.seq+1
    self.key,self.checked,self.entry,self.pool=false,false,false,false
    self.lookup,self.resultCount=false,nil
    self.ceiling=nil
    if not row then return set(self,"idle","Select eligible gear.") end
    self.entry={row=row,schedule=row,version=N.version(),cartLimit=cartLimit,qty=1,done=0,receipts={}}
    set(self,"checking","Checking live buyouts…")
    -- Let quick typing and row changes settle before asking the AH. Only
    -- the final selection can start a search. The timer cannot spend gold.
    -- A move that follows a receipt or a sold-out row has nothing to wait for.
    after(self,hurry and 0 or 0.15,load)
  end
end

function A.openReview(page,picks,single,inline,sourceCart)
  if not (atHouse() and page.market and N.ahShown()) or KoboldsShinyScan_Progress() then return end
  local orders = plan(picks,single)
  if #orders == 0 then return end
  local old,direct=page.review,page.live.direct
  if direct.pending or (old and old.pending) then return N.notice("Waiting for the previous auction receipt. Check your purchases before retrying.") end
  direct:Close()
  if old and old:IsShown() then old:Close() end
  local slot=inline and "cartBar" or "fullReview"
  if not rawget(page,slot) then page[slot]=inline and Buy.cart(page) or Buy.build(page) end
  local q=page[slot]
  page.review=q
  q.bought=direct.bought
  q.sourceCart=sourceCart or false
  q.orders = orders
  q.lastBuy,q.gold = false,call(GetMoney) or false
  q.total,q.cost,q.done,q.paid = 0,0,0,0
  for _,e in ipairs(orders) do
    q.total, q.cost = q.total + e.qty, q.cost + e.cost
  end
  buildCart(q)
  if inline then
    page.live.browse:Hide()
    page.live.footer:Hide()
  else page.live:Hide() end
  q.entry, q.offer, q.at = orders[1],false,1
  q:Layout(page.w-12,page.h-12)
  if not inline then
    q.list:SetOffset(0)
    q:ShowOffers(#orders==1)
  end
  q:Show()
  q:Select(1)
end
