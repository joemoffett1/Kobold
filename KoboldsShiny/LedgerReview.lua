-- The queue and live auctions share the list. The card always identifies
-- the one auction a click would buy. LedgerBuyout owns requests and receipts.
local N, UI = KoboldsShinyNS, KoboldsShinyUI
if not (N and N.auction and N.auction.buyout) then return end
local A = N.auction
local min,max,floor = math.min,math.max,math.floor
local GOLD, DIM, GREEN, RED = "|cffffd778", "|cffc2ae93", "|cff78e790", "|cffff8981"
local columns = {
  {key="name", title="Gear", flex=1, min=88},
  {key="qty", title="Bought", width=64, align="RIGHT"},
  {key="limit", title="Max each", width=73, align="RIGHT"},
  {key="cost", title="Budget", width=84, align="RIGHT"},
}

local offerColumns = {
  {key="seller",title="Seller",min=90,flex=1},
  {key="state",title="Status",width=64},
  {key="price",title="Buyout",width=73,align="RIGHT"},
  {key="profit",title="Est. profit",width=81,align="RIGHT"},
}

local function nextLine(q)
  for i=1,#q.orders-1 do
    local k = (q.at+i-1) % #q.orders+1
    if q.orders[k].done < q.orders[k].qty then return k end
  end
end

-- Show the next live tiers after the displayed auction. A competing
-- buyer can change these counts without changing the approved limits.
local function nextPrices(q,e)
  for _,line in ipairs(q.tiers) do line:Hide() end
  if not q.offer or not e.live or q.tierSpace == 0 then return end
  local skip, left, slot = e.done+1, min(e.qty-e.done,e.available)-1, 1
  if left<=0 then return end
  for _,tier in ipairs(e.live.tiers) do
    local count = min(left,tier[2]-skip)
    skip = max(0,skip-tier[2])
    if count > 0 then
      local line = q.tiers[slot]
      local prefix = slot==1 and "Next" or "Then"
      local more = slot == q.tierSpace and left > count and ("   ·   +"..(left-count).." more") or ""
      line:SetText(UI.show(prefix.."   "..count.." × "..A.coin(tier[1])..more))
      line:Show()
      left,slot=left-count,slot+1
      if left==0 or slot>q.tierSpace then break end
    end
  end
end

local function drawRows(q)
  -- A receipt affects only one order, even in a market-wide queue.
  local fresh = q.drawn ~= q.orders
  local rows = fresh and {} or q.list.rows
  q.drawn = q.orders
  for i=fresh and 1 or q.at,fresh and #q.orders or q.at do
    local e = q.orders[i]
    local r = e.row
    local num = e.done .. " / " .. e.qty
    if e.done == e.qty then num = GREEN .. num .. "|r" end
    local tip = {r.name, "Budget for " .. e.qty .. "   " .. A.coin(e.cost), "Paid so far   " .. A.coin(e.paid)}
    local left = e.qty
    for _,t in ipairs(e.schedule.tiers) do
      if left <= 0 then break end
      local take = min(left,t[2])
      if #tip < 11 then tip[#tip+1]=take .. " × " .. A.coin(t[1]) .. "   " .. A.coin(t[1]*take) end
      left = left-take
    end
    rows[i] = { item=r.item, link=r.link, quote=r, pick=e, index=i, tip=tip,
      cols={r.cols[1],num,A.coin(e.limit),A.coin(e.cost)} }
  end
  q.list:SetRows(rows)
end

local function drawOffers(q)
  local e,rows = q.entry,{}
  local o = q.offer or q.preview
  local value = o and o.margin and o.price+o.margin
  local position,tier,covered = e.done,0,0
  for _,a in ipairs(q.checked or {}) do
    if not q.bought[a.id] then
      while covered<=position and tier<#e.schedule.tiers do
        tier=tier+1
        covered=covered+e.schedule.tiers[tier][2]
      end
      local seller = a.seller or "Unknown"
      local margin = value and value-a.price
      local nextUp = o and a.id==o.id
      local status = nextUp and q.offer and (q.pending and "Buying" or GOLD.."Next|r")
        or not value and DIM.."Unchecked|r"
        or (margin and margin<=0) and RED.."Loss|r"
        or a.price>e.row.maxBuy and RED.."Over max|r"
        or position>=e.qty and DIM.."Extra|r"
        or a.price>e.schedule.tiers[tier][1] and RED.."Higher|r" or "Queued"
      local tip = {e.row.name, "Auction "..a.id, "Seller  "..seller, "Buyout  "..A.coin(a.price)}
      rows[#rows+1] = {item=e.row.item,link=a.link,tip=tip,auction=a,nextUp=nextUp,
        cols={seller,status,A.coin(a.price),A.signed(margin)}}
      position = position+a.qty
    end
  end
  local count = #rows
  if count==0 then
    rows[1]={left=q.phase=="done" and "Target reached" or q.phase=="stopped"
      and "No verified buyout" or "Checking auctions…",wide=true}
  end
  q.offers:SetRows(rows)
  q.liveTab:SetLabel(q.compact and "Offers" or ("Live offers"..(count>0 and " ("..count..")" or "")))
  q.queueTab:SetLabel(q.compact and "Queue" or "Queue ("..q.total..")")
end

local function actionLayout(q)
  local h,w = q.card:GetHeight(),q.card:GetWidth()
  local small = h<206 and q.revision
  q.action:SetShown(h>=234 and not q.revision)
  q.labels[4]:SetShown(not small)
  q.amount:SetShown(not q.pending and not small)
  q.max:SetShown(not q.pending and not small)
  q.reprice:SetShown(q.revision and true or false)
  UI.box(q.reprice,q.card,9,small and h-65 or h-70,w-18,23)
end

local cartColumns={
  {key="name", title="Gear", flex=1, min=104},
  {key="qty", title="Qty", width=44, align="RIGHT", tip="Total copies requested, including purchases already made."},
  {key="done", title="Bought", width=53, align="RIGHT"},
  {key="left", title="Left", width=42, align="RIGHT", drop=1},
  {key="paid", title="Paid", width=92, align="RIGHT", drop=2},
  {key="cost", title="Total cost", width=90, align="RIGHT", tip="Paid plus the planned prices of remaining copies."},
  {key="profit", title="Est. profit", width=94, align="RIGHT", tip="Expected net material proceeds minus gear cost. Setup applies once to the cart."},
}
local function profitLabel(cart)
  return cart.stations and not cart.station and "Profit before setup" or "Est. profit"
end

local function cartRow(q,g)
  local done=g.done==g.qty
  g.cols={g.title,tostring(g.qty),done and (GREEN..g.done.."|r") or tostring(g.done),
    tostring(g.qty-g.done),A.coin(g.paid),A.coin(g.cost),A.signed(g.profit)}
  g.tip={g.name,"Bought "..g.done.." / "..g.qty.."   ·   Paid "..A.coin(g.paid),
    "Left to pay "..A.coin(g.cost-g.paid).."   ·   Total "..A.coin(g.cost),
    "Profit before setup  "..A.signed(g.profit)}
  for _,index in ipairs(g.orders) do
    local e=q.orders[index]
    g.tip[#g.tip+1]=e.done.." / "..e.qty.."   "..e.row.name
  end
  if not done then g.tip[#g.tip+1]="Click to check the next unfinished auction for this item." end
end

-- The cart occupies the market area until End. Its visible list is the
-- player's order, independent of new AH search results and browser filters.
function A.buyout.cart(page)
  local f=page.live
  local q=UI.panel(f,"surface")
  q:Hide()
  q.inline,q.market=true,f
  q.header,q.card=UI.panel(q,"header"),UI.panel(q,"header")
  A.buyout.bind(q)
  q.title=UI.singleLine(q.header,"title")
  q.title:SetText("Cart")
  q.progress=UI.singleLine(q.header,"GameFontHighlight")
  q.wallet=UI.singleLine(q.header,"GameFontHighlightSmall","RIGHT")
  q.track=UI.rule(q.header,0.29,0.23,0.16,1)
  q.fill=UI.rule(q.header,0.90,0.68,0.28,1)
  q.totals={}
  for i,key in ipairs({"cost","paid","left","setup","profit"}) do
    q.totals[key]=UI.metric(q.header,i,i==1 and "LEFT" or "RIGHT")
  end
  q.list=UI.table(q,cartColumns,{headH=23,tightBelow=700,decorate=A.compactLine,
    selected=function(g) return g.item==q.entry.row.item end,
    onEnter=N.rowEnter,onLeave=N.rowLeave,
    onClick=function(line,button)
      if q.pending or button~="LeftButton" or not line.row then return end
      for _,i in ipairs(line.row.orders) do
        local e=q.orders[i]
        if e.done<e.qty then return q:Select(i) end
      end
    end})
  q.name=UI.singleLine(q.card,"section")
  q.note=UI.singleLine(q.card,"GameFontHighlightSmall")
  q.stop=UI.button(q.card,"End",48,function()
    q:Close()
    N.ahShow("de")
  end,"Leave the cart and recalculate from the latest prices.",true)
  q.refresh=UI.button(q.card,"Retry",53,function() q:Refresh() end,"Check this item again without buying.",true)
  q.nextItem=UI.button(q.card,"Skip",48,function() q:Next() end,"Check the next unfinished order without removing this one.",true)
  function q:Next()
    local i=nextLine(self)
    if i then self:Select(i) end
  end
  local function metric(cell,label,value,tip)
    cell:Set(cell.cw,42,label,value,tip)
  end
  function q:Totals()
    local cart,t=self.cart,self.totals
    self.progress:SetText(self.done.." / "..self.total.." bought   ·   "..#cart.rows..(#cart.rows==1 and " type" or " types"))
    self.wallet:SetText(UI.show("Available  "..A.coin(self.gold)))
    local short=self.gold and self.gold<cart.cost-self.paid
    self.wallet:SetTextColor(1,short and 0.59 or 0.89,short and 0.45 or 0.72)
    self.fill:SetWidth(max(1,floor((self.w-16)*self.done/self.total)))
    self.fill:SetShown(self.done>0)
    metric(t.cost,"Cart total",A.coin(cart.cost),{"Total gear cost","Paid plus the remaining approved tiers. A cheaper receipt lowers this estimate.",
      "Original gear budget  "..A.coin(self.cost)})
    metric(t.paid,"Paid",A.coin(self.paid),"Confirmed purchases only.")
    metric(t.left,"Left to pay",A.coin(cart.cost-self.paid),"Planned cost of unfinished purchases.")
    if cart.stations and t.setup:IsShown() then
      metric(t.setup,cart.stations.." Salvager"..(cart.stations==1 and "" or "s"),
        cart.station and A.coin(cart.station) or "Unpriced","Estimated setup is deducted from profit when priced. It is never bought by this cart.")
    end
    local gainLabel=t.profit.cw<124 and cart.stations and not cart.station and "Pre-setup profit" or profitLabel(cart)
    metric(t.profit,gainLabel,A.signed(cart.profit),{"Estimated profit for the entire cart",
      "Material proceeds after the auction cut, less total gear cost.",
      cart.station and ("Includes setup of "..A.coin(cart.station)) or cart.stations and "Setup price unavailable. Profit excludes setup." or "No Salvager setup."})
  end
  function q:Layout(w,h)
    self.w,self.h=w,h
    f:SetSize(w,h)
    UI.box(self,f,0,0,w,h)
    local small=w<700
    local bottom=small and 76 or 52
    UI.box(self.header,self,2,2,w-4,76)
    UI.box(self.title,self.header,54,1,49,28)
    UI.box(self.progress,self.header,106,2,w-274,25)
    UI.box(self.wallet,self.header,w-165,2,151,25)
    UI.box(self.track,self.header,6,29,w-16,2)
    UI.box(self.fill,self.header,6,29,1,2)
    local setup=self.cart.stations and w>=645
    self.totals.setup:SetShown(setup and true or false)
    local keys=setup and {"cost","paid","left","setup","profit"} or {"cost","paid","left","profit"}
    for i,key in ipairs(keys) do
      local cell=self.totals[key]
      local x=floor((w-12)*(i-1)/#keys)
      cell.cw=floor((w-12)*i/#keys)-x
      UI.box(cell,self.header,4+x,32,cell.cw,42)
    end
    self:Totals()
    UI.box(self.list,self,6,82)
    self.list:SetRowSize(min(22,UI.density().rowH))
    self.list:Layout(w-12,h-bottom-87)
    UI.box(self.card,self,2,h-bottom,w-4,bottom-2)
    local x=w-345
    UI.box(self.name,self.card,9,2,small and w-24 or x-16,22)
    UI.box(self.note,self.card,9,25,small and w-24 or x-14,21)
    local y=small and 47 or 10
    UI.box(self.stop,self.card,x,y,46,26)
    UI.box(self.refresh,self.card,x+49,y,51,26)
    UI.box(self.nextItem,self.card,x+103,y,46,26)
    UI.box(self.buy,self.card,x+153,y,179,26)
  end
  function q:Render()
    local e,o=self.entry,self.offer or self.preview
    local live=self.phase=="ready" and o
    local poor=live and (not self.gold or self.gold<o.price)
    local cart=self.cart
    local g=cart.byItem[e.row.item]
    if self.drawn~=cart then
      self.drawn=cart
      for _,row in ipairs(cart.rows) do cartRow(self,row) end
      self.list.offset=0
      self.list:SetRows(cart.rows)
      self.active=false
    elseif self.lastCount~=self.done then
      cartRow(self,g)
      self.list:Paint()
    end
    self.lastCount=self.done
    if self.active~=g then
      self.active=g
      local off=self.list:GetOffset()
      if g.index<=off or g.index>off+self.list:Visible() then self.list:SetOffset(g.index-1)
      else self.list:Paint() end
    end
    self:Totals()
    self.name:SetText(self.done==self.total and GREEN.."Cart complete|r" or e.row.cols[1])
    local note=poor and "Not enough gold" or self.message
    if live and not poor then
      note=(e.available or 0).." live   ·   Profit each "..A.signed(o.margin).."   ·   "..(o.seller or ("#"..o.id))
    elseif self.phase=="price" then
      note="Above limit: "..A.coin(o.price).."   ·   Retry or skip"
    end
    self.note:SetText(UI.show(note))
    self.buy:SetLabel(live and UI.show("Buy 1   ·   "..A.coin(o.price)) or self.pending and "Waiting…" or
      self.done==self.total and "Complete" or "Buy 1")
    self.buy:SetEnabled(live and not poor,poor and "Not enough gold." or self.message)
    self.refresh:SetEnabled(not self.pending and e.done<e.qty)
    self.nextItem:SetEnabled(not self.pending and nextLine(self)~=nil)
  end
  UI.tip(q.card,function()
    local o=q.offer or q.preview
    return {q.entry.row.name, o and ("Auction #"..o.id.."   ·   "..(o.seller or "Unknown seller")) or q.message,
      "Approved price  "..A.coin(q.ceiling), "Only a click on Buy 1 spends gold."}
  end)
  q.card:EnableMouse(true)
  return q
end

function A.buyout.build(page)
  local q = UI.panel(page,"surface",true)
  q:Hide()
  q:SetPoint("TOPLEFT",page,"TOPLEFT",6,-6)
  q.inline=false
  q.header, q.card, q.footer = UI.panel(q,"header"),UI.panel(q,"surface"),UI.panel(q,"header")
  A.buyout.bind(q)
  q.back = UI.segment(q.header,"Back",60,function()
    q:Close()
    N.ahShow("de")
  end,"Return to Disenchant.")
  q.title = UI.singleLine(q.header,"title")
  q.title:SetText("Review purchases")
  q.wallet = UI.singleLine(q.header,"GameFontHighlight","CENTER")
  q.progress = UI.singleLine(q.header,"section","RIGHT")
  q.spent = UI.singleLine(q.header,"GameFontHighlight","RIGHT")
  q.list = UI.table(q,columns,{headH=23,rowH=32,tightBelow=510,decorate=A.gearLine,
    selected=function(r) return r.index==q.at end,
    onEnter=N.rowEnter,onLeave=N.rowLeave,
    onClick=function(line)
      local r = line.row
      if r and r.index then q:Select(r.index) end
    end})
  q.offers = UI.table(q,offerColumns,{headH=23,rowH=32,tightBelow=510,
    decorate=function(t,b,row)
      local a = row.auction
      if not a then return A.itemLine(t,b,row) end
      A.itemLine(t,b,row,row.cols[1],"#"..a.id,a.qty>1 and ("x"..a.qty) or nil)
    end,
    selected=function(r) return r.nextUp end,
    onEnter=N.rowEnter,onLeave=N.rowLeave})
  function q:ShowOffers(on)
    self.list:SetShown(not on)
    self.offers:SetShown(on)
    self.liveTab:Select(on)
    self.queueTab:Select(not on)
  end
  q.liveTab = UI.segment(q,"Live offers",120,function() q:ShowOffers(true) end,
    "Matching auctions for this gear, cheapest first. Use the buy button to confirm one.")
  q.queueTab = UI.segment(q,"Queue",104,function() q:ShowOffers(false) end,
    "Select gear from your queue to check its auctions.")
  q.icon = q.card:CreateTexture(nil,"ARTWORK")
  q.name, q.roll = UI.singleLine(q.card,"section"),UI.singleLine(q.card,"GameFontHighlightSmall")
  q.item = CreateFrame("Button",nil,q.card)
  q.item:SetScript("OnEnter",function(self)
    local auction = q.offer or q.preview
    local link = auction and auction.link or q.entry.row.link
    if not GameTooltip then return end
    GameTooltip:SetOwner(self,UI.tipAnchor(self))
    if link and type(GameTooltip.SetHyperlink)=="function" then GameTooltip:SetHyperlink(link)
    else GameTooltip:SetText(q.entry.row.name) end
    GameTooltip:Show()
  end)
  q.item:SetScript("OnLeave",N.rowLeave)
  q.seller = UI.singleLine(q.card,"body")
  q.rules, q.values, q.labels = {},{},{}
  for i,label in ipairs({"Next buyout","This copy's limit","Est. profit","Target quantity"}) do
    q.rules[i] = UI.rule(q.card,0.28,0.22,0.16)
    q.labels[i] = UI.singleLine(q.card,"body")
    q.labels[i]:SetText(label)
    q.values[i] = UI.singleLine(q.card,i==1 and "title" or "GameFontHighlight","RIGHT")
  end
  q.amount = UI.stepper(q.card,{min=function() return max(1,q.entry and q.entry.done or 0) end,
    max=function() return q.entry and q.entry.max or 1 end, w=41,
    tip="Total to buy for this line, including confirmed purchases."},
    function() return q.entry and q.entry.qty or 1 end,function(n) q:Quantity(n) end)
  q.max = UI.button(q.card,"Max",43,function() q:Quantity(q.entry.max) end,
    "Include all eligible copies of this line within this plan.",true)
  q.receipt = UI.singleLine(q.card,"dim")
  q.receipt:SetTextColor(0.86,0.73,0.55)
  q.tiers = {UI.singleLine(q.card,"body"),UI.singleLine(q.card,"body")}
  q.action = UI.singleLine(q.card,"body","CENTER")
  q.refresh = UI.button(q.card,"Refresh",78,function() q:Refresh() end,"Request fresh listings. No purchase is made.",true)
  local pressedPlan
  q.reprice = UI.button(q.card,"Update plan",200,function(_,button)
    local seen = pressedPlan
    pressedPlan = nil
    -- A price update can arrive while the player holds the button down.
    if button=="LeftButton" and (not seen or seen==q.revision) then q:UpdatePlan() end
  end,
    {"Update plan","Use the shown live prices and available quantity for this gear. No purchase is made.",
     "The total below includes gear you already bought."},true)
  q.reprice:RegisterForClicks("LeftButtonUp")
  q.reprice:HookScript("OnMouseDown",function(_,button)
    if button=="LeftButton" then pressedPlan=q.revision end
  end)
  function q:Next()
    local at = nextLine(self)
    if at then
      local off = self.list:GetOffset()
      if at <= off or at > off+self.list:Visible() then self.list:SetOffset(at-1) end
      self:Select(at)
    end
  end
  q.nextItem = UI.button(q.footer,"Next gear",106,function() q:Next() end,
    "Check the next unfinished line. No purchase is made.",true)
  q.find = UI.button(q.footer,"Find in AH",100,function()
    if q.pending or not q.entry then return end
    local r = q.entry.row
    N.searchAH(r.item,r.searchName)
  end,"Leave review and search for this gear on Blizzard's Buy tab.",true)
  q.budget = UI.singleLine(q.footer,"section")
  q.note = UI.singleLine(q.footer,"GameFontHighlightSmall")
  q.footer:EnableMouse(true)
  UI.tip(q.footer,function()
    return {"Cart total","Paid plus the planned cost of remaining gear. Hover over a gear row for its tiers.",
      "Remaining  "..A.coin(q.cart.cost-q.paid), q.cart.station and ("Setup deducted  "..A.coin(q.cart.station))}
  end)

  function q:Layout(w,h)
    self:SetSize(w,h)
    self.w,self.h=w,h
    local cardW = min(412,max(319,floor(w*0.43)))
    local stack = w < 716
    local top,bot = 50,58
    local bodyH = h-top-bot
    self.compact = stack
    UI.box(self.header,self,2,2,w-4,42)
    UI.box(self.back,self.header,52,7,61,28)
    UI.box(self.title,self.header,124,3,164,36)
    self.title:SetShown(not stack)
    local summaryX = stack and 290 or w-221
    UI.box(self.wallet,self.header,293,3,summaryX-300,36)
    self.wallet:SetShown(not stack)
    UI.box(self.progress,self.header,summaryX,3,w-22-summaryX,17)
    UI.box(self.spent,self.header,summaryX,20,w-22-summaryX,19)
    local leftW = w-cardW-20
    if stack then
      leftW,cardW = w-12,w-12
      bodyH = max(156,bodyH-72)
    end
    UI.box(self.liveTab,self,stack and 125 or 6,stack and 9 or top,stack and 76 or 137,stack and 28 or 24)
    UI.box(self.queueTab,self,stack and 205 or 147,stack and 9 or top,stack and 76 or 114,stack and 28 or 24)
    for _,list in ipairs({self.list,self.offers}) do
      list:SetRowSize(UI.density().rowH<=20 and 30 or 32)
      UI.box(list,self,6,stack and top or top+30)
      list:Layout(leftW,stack and 66 or bodyH-30)
    end
    UI.box(self.card,self,w-cardW-6,top+(stack and 72 or 0),cardW,bodyH)
    local panel = self.card
    local thin = bodyH < 287
    local compact = bodyH < 234
    local step = max(22,min(36,floor((bodyH-208)/4)))
    local start = compact and 39 or (thin and 55 or 73)
    UI.box(self.icon,panel,10,8,compact and 25 or 34,compact and 25 or 34)
    UI.box(self.item,panel,6,4,cardW-12,compact and 30 or 44)
    UI.box(self.name,panel,52,5,cardW-64,18)
    UI.box(self.roll,panel,52,22,cardW-64,16)
    UI.box(self.seller,panel,12,thin and 38 or 46,cardW-24,16)
    self.seller:SetShown(not compact)
    for i=1,4 do
      local y=start+(i-1)*step
      UI.box(self.rules[i],panel,10,y,cardW-20,1)
      UI.box(self.labels[i],panel,12,y+1,113,step-1)
      UI.box(self.values[i],panel,128,y+1,cardW-140,step-1)
    end
    UI.box(self.amount,panel,cardW-156,start+3*step+floor((step-22)/2))
    UI.box(self.max,panel,cardW-54,start+3*step+floor((step-22)/2),43,22)
    UI.box(self.receipt,panel,12,start+4*step+3,cardW-24,17)
    self.receipt:SetShown(not thin)
    local y = start+4*step+26
    self.tierSpace = max(0,min(2,floor((bodyH-66-y)/21)))
    for i,line in ipairs(self.tiers) do UI.box(line,panel,12,y+(i-1)*21,cardW-24,20) end
    if self.entry then nextPrices(self,self.entry) end
    UI.box(self.action,panel,6,bodyH-62,cardW-12,18)
    actionLayout(self)
    UI.box(self.refresh,panel,9,bodyH-38,75,29)
    UI.box(self.buy,panel,90,bodyH-38,cardW-99,29)
    UI.box(self.footer,self,2,h-52,w-4,50)
    local many = #self.orders>1
    local findX = w-(many and 225 or 119)
    UI.box(self.budget,self.footer,10,3,findX-16,21)
    UI.box(self.note,self.footer,10,25,w-28,19)
    UI.box(self.find,self.footer,findX,4,101,22)
    UI.box(self.nextItem,self.footer,w-118,4,101,22)
    self.nextItem:SetShown(many)
    if self:IsShown() and self.entry then drawOffers(self) end
  end

  function q:Render()
    local e,o = self.entry,self.offer or self.preview
    if not e then return end
    local r=e.row
    self.progress:SetText(self.done.." / "..self.total.." bought")
    self.spent:SetText(UI.show("Spent  "..A.coin(self.paid)))
    self.wallet:SetText(UI.show("Available  "..A.coin(self.gold)))
    self.name:SetText(r.shortName or r.cols[1])
    self.roll:SetText((r.rollText and (GOLD..r.rollText.."|r   ·   ") or "").."iLvl "..r.ilvl.."   ·   "..r.kind)
    self.icon:SetTexture(UI.iconOf(r) or "Interface\\Icons\\INV_Enchant_Disenchant")
    self.seller:SetText(o and ("Auction #"..o.id.."   ·   "..(o.seller or "Seller unavailable"))
      or self.phase=="done" and "Target reached" or self.phase=="stopped" and "No verified buyout" or "Checking auctions…")
    self.values[1]:SetText(o and UI.show(A.coin(o.price)) or "—")
    self.values[2]:SetText(e.done < e.qty and UI.show(A.coin(self.ceiling)) or "—")
    self.values[3]:SetText(o and UI.show(A.signed(o.margin)) or "—")
    local stock = e.available and ("   ·   "..e.available..(self.revision and " profitable" or " eligible")) or ""
    self.receipt:SetText(UI.show(e.done.." / "..e.qty.." bought   ·   "..A.coin(e.paid).." paid"..stock))
    nextPrices(self,e)
    self.amount:Refresh()
    if self.revision then
      self.reprice:SetLabel(UI.show("Update plan   ·   "..(self.revision.qty-e.done).." for "..A.coin(self.revision.cost-e.paid)))
    end
    actionLayout(self)
    self.max:SetEnabled(e.qty~=e.max and e.max>0,"All available copies selected.")
    self.values[4]:SetText(self.pending and tostring(e.qty) or "")
    local live = self.phase=="ready" and o
    local poor = live and (not self.gold or self.gold < o.price)
    self.action:SetText(poor and RED.."Not enough gold for this auction.|r"
      or live and "One click buys one auction." or self.phase=="done" and GREEN.."Quantity reached|r"
      or self.pending and GOLD.."Waiting for receipt…|r" or (self.phase=="stopped" or self.phase=="blocked") and DIM.."Refresh to check again.|r"
      or DIM.."Checking live listings…|r")
    self.buy:SetLabel(live and UI.show("Buy 1   ·   "..A.coin(o.price)) or self.pending and "Waiting…"
      or self.revision and "Above limit" or self.phase=="blocked" and "Unavailable" or "Buy one")
    self.buy:SetEnabled(live and not poor,poor and "Not enough gold." or self.message)
    self.refresh:SetEnabled(not self.pending and e.done < e.qty,"No other purchase while waiting for a receipt.")
    self.nextItem:SetEnabled(not self.pending and nextLine(self)~=nil,"No other unfinished gear.")
    self.find:SetEnabled(not self.pending,"Wait for the receipt before leaving review.")
    local cart=self.cart
    local summary="Total "..A.coin(cart.cost).."   ·   "..profitLabel(cart).." "..A.signed(cart.profit)
    self.budget:SetFontObject("GameFontNormal")
    self.budget:SetText(UI.show(summary))
    UI.fitMoney(self.budget,summary)
    local note = live and self.lastBuy and (GREEN..self.lastBuy) or
      ((self.phase=="stopped" or self.phase=="blocked") and RED or self.phase=="done" and GREEN or GOLD)..self.message
    self.note:SetText(UI.show(note.."|r"))
    drawRows(self)
    drawOffers(self)
  end
  return q
end
