-- Auction House > Kobold > Disenchant. Reuse Shiny's quotes and Inspector.
-- Display base items, keep exact suffix schedules for live checkout.
local N, UI = KoboldsShinyNS, KoboldsShinyUI
if not (N and UI and N.auction) then return end
local A = N.auction
local min, max, floor = math.min, math.max, math.floor
local GOLD, DIM, GREEN, RED = "|cffffd778", "|cffc2ae93", "|cff78e790", "|cffff8981"
local ICON = "Interface\\Icons\\INV_Enchant_Disenchant"

-- Estimate a single set of stations for the whole order, across gear and
-- suffixes. A partial setup price cannot be used as the cost of the set.
function A.priceSetup(b)
  if not b.boosted or b.boosted==0 then return end
  local perStation = max(1,floor(900/b.seconds))
  b.stations = math.ceil(b.boosted/perStation)
  local l = N.E.parseLadder(N.realmItems()[279985])
  if l then
    local estimate = N.E.supCost({steps=l.tiers},0,b.stations)
    if estimate.short==0 then b.station = estimate.cost end
  end
end

-- With equal cast times the best next buy is the most profitable remaining tier.
-- Keep the tier count, not one table per copy. Sorting or selecting another row
-- must never change the estimate for the same filtered set.
local function bestBatch(list, target, cart)
  local offers, b = {}, { qty = 0, cost = 0, profit = 0, available = 0, skipped = 0, picks = {}, byKey = {} }
  for _, r in ipairs(list) do
    if r.profit and r.profit > 0 and not (cart and cart:Excluded(r)) then
      if r.minimum or r.unnamed or r.variant=="?" then
        b.skipped = b.skipped + 1
      else
        b.seconds = r.cast + r.gap
        local skip=cart and cart.byKey[r.key] and cart.byKey[r.key].qty or 0
        for _, t in ipairs(r.tiers) do
          if t[1] > r.maxBuy then break end
          local n=max(0,t[2]-skip)
          skip=max(0,skip-t[2])
          if n>0 then
            b.available=b.available+n
            offers[#offers+1]={item=r,qty=n,price=t[1],margin=r.value-t[1]}
          end
        end
      end
    end
  end
  table.sort(offers, function(x, y)
    if x.margin ~= y.margin then return x.margin > y.margin end
    if x.price ~= y.price then return x.price < y.price end
    return tostring(x.item.key) < tostring(y.item.key)
  end)
  for _, offer in ipairs(offers) do
    local take = target and min(offer.qty,target-b.qty) or offer.qty
    if take<=0 then break end
    b.qty = b.qty + take
    b.cost = b.cost + take * offer.price
    b.profit = b.profit + take * offer.margin
    local pick = b.byKey[offer.item.key]
    if not pick then
      pick = { row = offer.item, qty = 0, cost = 0, profit = 0 }
      b.picks[#b.picks + 1] = pick
      b.byKey[offer.item.key] = pick
    end
    pick.qty, pick.limit = pick.qty + take, offer.price
    pick.cost, pick.profit = pick.cost + take * offer.price, pick.profit + take * offer.margin
    if offer.item.detail.o.boosted then b.boosted = (b.boosted or 0) + take end
    b.old = b.old or (offer.item.age or 0) > 0 or (offer.item.oldest or 0) > 0
  end
  A.priceSetup(b)
  return b
end

A.bestBatch=bestBatch

-- A cart contains only the exact picks a player added. A filter or a new
-- sort never fills it. A fresh book can reduce a pick but cannot silently
-- substitute another suffix or approve a price above the selected limit.
local function newCart()
  local cart={}
  function cart:Set(picks)
    self.picks,self.byKey,self.byItem=picks,{},{}
    self.qty,self.types,self.cost,self.profit=0,0,0,0
    self.boosted,self.stations,self.station=nil,nil,nil
    for _,p in ipairs(picks) do
      local r=p.row
      self.byKey[r.key]=p
      if not self.byItem[r.item] then self.types=self.types+1 end
      self.byItem[r.item]=(self.byItem[r.item] or 0)+p.qty
      self.qty,self.cost,self.profit=self.qty+p.qty,self.cost+p.cost,self.profit+p.profit
      if r.detail.o.boosted then
        self.boosted=(self.boosted or 0)+p.qty
        self.seconds=r.cast+r.gap
      end
    end
    A.priceSetup(self)
  end
  function cart:NewOrder()
    self.done,self.paid,self.earned,self.used=0,0,0,0
  end
  function cart:Clear()
    self:NewOrder()
    self.dropped,self.skip,self.skipKey=0,{},{}
    self:Set({})
  end
  function cart:Excluded(r)
    return self.skip[r.item] or self.skipKey[r.key]
  end
  -- The editable quantities shrink on receipt. Keep the full forecast
  -- visible until Clear or the first addition to a new order.
  function cart:Totals()
    if self.done==0 then return self end
    local total={qty=self.done+self.qty,cost=self.paid+self.cost,profit=self.earned+self.profit,
      boosted=self.used+(self.boosted or 0),seconds=self.seconds}
    A.priceSetup(total)
    return total
  end
  function cart:Reserved()
    return self.qty>0 and self.done+self.qty or 0
  end
  function cart:Capacity(list)
    local n=self:Reserved()
    for _,r in ipairs(list) do
      if (r.qty or 0)>0 and not (r.minimum or r.unnamed or r.variant=="?" or self:Excluded(r)) then
        local p=self.byKey[r.key]
        n=n+max(0,r.qty-(p and p.qty or 0))
      end
    end
    return n
  end
  function cart:Sync(book,s)
    if self.book==book and self.cap==s.aucCap and self.margin==s.aucMin and self.roi==s.aucRoi then return end
    self.book,self.cap,self.margin,self.roi=book,s.aucCap,s.aucMin,s.aucRoi
    local nextPicks,previous={},self.qty
    for _,p in ipairs(self.picks) do
      local r=book.byKey[p.row.key]
      if r and r.value and r.buyout<=p.limit then
        local row=A.constrained(r,s)
        if row==p.row then
          nextPicks[#nextPicks+1]=p
        else
          local n=0
          for _,tier in ipairs(row.tiers) do
            if tier[1]>p.limit then break end
            n=n+tier[2]
          end
          local pick=bestBatch({row},min(n,p.qty)).picks[1]
          if pick then nextPicks[#nextPicks+1]=pick end
        end
      end
    end
    self:Set(nextPicks)
    if self.qty<previous then self.dropped=previous-self.qty end
  end
  function cart:Count(row)
    if row.pick or row.exact then
      local p=self.byKey[row.quote.key]
      return p and p.qty or 0
    end
    return self.byItem[row.item] or 0
  end
  function cart:Change(row,n)
    if self.qty==0 and n>0 then self:NewOrder() end
    local picks,added={},false
    local exact=row.pick or row.exact
    -- Respect deliberate removals and reductions on subsequent Fill clicks.
    -- Adding the item again or clearing the cart releases the exclusion.
    local reduced=n<self:Count(row) or nil
    if exact then
      self.skipKey[row.quote.key]=reduced
    else
      self.skip[row.item]=reduced
      for _,r in ipairs(row.rolls) do self.skipKey[r.key]=nil end
    end
    local function insert()
      if n>0 then
        local batch=bestBatch(row.rolls or {row.quote},n)
        for _,p in ipairs(batch.picks) do picks[#picks+1]=p end
      end
      added=true
    end
    for _,p in ipairs(self.picks) do
      if (exact and p.row.key==row.quote.key) or (not exact and p.row.item==row.item) then
        if not added then insert() end
      else picks[#picks+1]=p end
    end
    if not added then insert() end
    self.dropped=0
    self:Set(picks)
  end
  -- Top up the order using only unselected copies from the current view.
  function cart:Fill(list,target)
    if target and target<=self:Reserved() then return end
    if self.qty==0 then self:NewOrder() end
    local extra=bestBatch(list,target and target-self:Reserved(),self)
    local picks={}
    for _,p in ipairs(self.picks) do
      local more=extra.byKey[p.row.key]
      if more then p=bestBatch({more.row},p.qty+more.qty).picks[1] end
      picks[#picks+1]=p
    end
    for _,p in ipairs(extra.picks) do
      if not self.byKey[p.row.key] then picks[#picks+1]=p end
    end
    self.dropped=0
    self:Set(picks)
  end
  -- The live auction house had nothing for these rolls. Take them out, keep
  -- them out of the next Fill, and count them as removed by supply.
  function cart:Drop(gone)
    local picks,lost={},0
    for _,p in ipairs(self.picks) do
      if gone[p.row.key] then
        lost=lost+p.qty
        self.skipKey[p.row.key]=true
      else picks[#picks+1]=p end
    end
    if lost>0 then
      self:Set(picks)
      self.dropped=self.dropped+lost
    end
  end
  function cart:Consume(r,price)
    local p=self.byKey[r.key]
    if not p then return end
    self.done,self.paid,self.earned=self.done+1,self.paid+price,self.earned+r.value-price
    if r.detail.o.boosted then self.used=self.used+1 end
    -- Take the paid copy from the front. Selecting the cheapest n-1 from
    -- the old book would also drop the last (often more expensive) tier.
    local picks={}
    for _,pick in ipairs(self.picks) do
      if pick~=p then picks[#picks+1]=pick
      elseif p.qty>1 then
        local cost=p.cost-price
        picks[#picks+1]={row=p.row,qty=p.qty-1,limit=p.limit,cost=cost,profit=(p.qty-1)*p.row.value-cost}
      end
    end
    self:Set(picks)
    return self.qty==0
  end
  cart:Clear()
  return cart
end


local function status(b,compact)
  if b.qty == 0 then
    if (b.skipped or 0) > 0 then return "Scan AH for quantities and exact suffixes." end
    return "No priced, profitable copies in this view."
  end
  local profit = b.profit - (b.station or 0)
  local spend,gain = A.coin(b.cost),A.signed(profit)
  if compact then
    return "Cost "..spend:gsub(" ","").."  Est. profit "..gain:gsub(" ","")
  end
  return "Cost " .. spend .. "    Est. profit " .. gain
end

A.batchStatus=status

-- The standalone Shiny window builds a manual cart from saved prices.
-- Only the AH can look up a real listing or show a button that spends gold.
function A.buildPlan(pg)
  local m=pg.market
  local p=UI.panel(pg.split.left,"header")
  m.plan,m.target,m.cart=p,200,newCart()
  m.capacity=0
  p.caption=UI.singleLine(p,"GameFontHighlightSmall")
  p.caption:SetText("Fill to")
  p.stock=UI.singleLine(p,"section")
  p.summary=UI.singleLine(p,"body")
  local function fillTarget() return min(m.target or m.capacity,m.capacity) end
  local function target(n)
    m.target=n
    p:Refresh()
  end
  p.qty=UI.stepper(p,{w=46,min=1,max=function() return m.capacity end,
    tip="Target size for Fill. Enter a number, or use Max for all eligible copies."},fillTarget,target)
  p.qty.box:SetScript("OnEditFocusGained",function(box) box:HighlightText() end)
  p.max=UI.button(p,"Max",43,function() target(nil) end,"Set the Fill target to all eligible copies.",true)
  local function repaint()
    p:Refresh()
    pg.table:Paint()
    if pg.split.rightW>0 then m.pane:Fill(m.inspected) end
  end
  function m:EditCart(row,n)
    self.cart:Change(row,n)
    repaint()
  end
  p.fill=UI.button(p,"Fill",46,function()
    local box=p.qty.box
    if box:HasFocus() or tonumber(box:GetText())~=fillTarget() then box:GetScript("OnEnterPressed")(box) end
    m.cart:Fill(m.offers or {},fillTarget())
    repaint()
  end,"Keep your choices and add the most profitable remaining copies from the current results.",true)
  local function refreshFill()
    local target=tonumber(p.qty.box:GetText()) or fillTarget()
    p.fill:SetEnabled(m.cart:Reserved()<min(target,m.capacity),"Increase the target or change the filters.")
  end
  p.qty.box:HookScript("OnTextChanged",function(_,user) if user then refreshFill() end end)
  p.clear=UI.button(p,"Clear",53,function()
    m.cart:Clear()
    repaint()
  end,"Empty the cart and reset items skipped by Fill.",true)
  local function why()
    if m.cart.qty==0 then return "Add items on the rows or use Fill." end
    if KoboldsShinyScan_Progress and KoboldsShinyScan_Progress() then return "Wait until the scan finishes." end
  end
  p.start=N.scanControl(UI.button(p,"Checkout",91,function()
    local reason=why()
    if reason then return N.notice(reason) end
    if not N.ahShow or not N.ahShow("de") then return N.notice("Open the auction house to check this cart.") end
    local page=N.ahPage()
    if page.review and page.review:IsShown() then
      N.notice("Finish or end the current cart before starting another.")
      return
    end
    A.openReview(page,m.cart.picks,false,true,m.cart)
    if page.review and page.review:IsShown() then KoboldsShinyFrame:Hide() end
  end,"Check your cart at the open auction house. Each purchase requires a click on Buy 1.",true),why)
  UI.primary(p.start)
  p:EnableMouse(true)
  UI.tip(p,function()
    local b=m.cart:Totals()
    return {"Cart from saved prices",b.qty>0 and status(b) or "Use Add or All to choose gear, or Fill to reach a target.",
      "Live listings are checked in the auction house.",
      b.stations and (b.station and ("Setup deducted: "..A.coin(b.station)) or "Salvager price unknown. Profit is before setup.")}
  end)
  function p:Layout(w,h)
    local stack=w<855
    local height=stack and 57 or 34
    UI.box(self,pg.split.left,0,h-height,w,height)
    UI.box(self.caption,self,7,5,38,22)
    UI.box(self.qty,self,45,5)
    UI.box(self.max,self,147,5,43,22)
    UI.box(self.fill,self,195,5,46,22)
    UI.box(self.clear,self,w-158,5,53,22)
    UI.box(self.start,self,w-100,5,92,23)
    local x,y=stack and 8 or 255,stack and 30 or 5
    UI.box(self.stock,self,x,y,93,22)
    UI.box(self.summary,self,x+96,y,w-x-96-(stack and 8 or 166),22)
    local cols=A.planColumns
    local tight=w<720
    cols[1].min=tight and 100 or 118
    cols[5].width=tight and 78 or 88
    cols[7].width=tight and 64 or 71
    cols[8].width=tight and 86 or 95
    cols[#cols].width=tight and 66 or 102
    pg.table:Layout(w,h-height-4)
  end
  function p:Refresh()
    local list,b=m.offers or {},m.cart
    if not m.batch or self.offers~=list or self.target~=m.target then
      m.batch=bestBatch(list,m.target)
      self.offers,self.target=list,m.target
    end
    if m.book then b:Sync(m.book,N.settings()) end
    m.capacity=b:Capacity(list)
    m.summary:SetText(m.batch.available.." eligible copies   ·   "..(m.book and m.book.cut or 0).."% AH cut")
    self.qty:Refresh()
    local totals=b:Totals()
    self.stock:SetText(b.done>0 and ("Cart   "..b.done.."/"..totals.qty) or ("Cart   "..b.qty..(b.qty==1 and " item" or " items")))
    self.max:SetEnabled(m.target~=nil and m.capacity>0,"All eligible copies are already targeted.")
    refreshFill()
    self.clear:SetEnabled(totals.qty>0 or next(b.skip) or next(b.skipKey),"The cart is empty.")
    self.summary:SetText(UI.show(totals.qty>0 and status(totals) or "Add gear from the list or use Fill."))
    if totals.qty>0 and self.summary.IsTruncated and self.summary:IsTruncated() then self.summary:SetText(status(totals,true)) end
    local message=why()
    self.start:SetEnabled(N.atAuctionHouse() and not message,message or "Open the auction house first.")
  end
end

local basket = {
  { key = "name", title = "Gear", min = 90, flex = 1, sortable = false },
  { key = "cap", title = "Pay up to", width = 70, align = "RIGHT", sortable = false },
  { key = "spent", title = "Spend", width = 78, align = "RIGHT", sortable = false },
  { key = "gain", title = "Profit", width = 86, align = "RIGHT", sortable = false },
}
local indexes = { 1, 7, 3, 5, 6, 8, 9, 2, 4 }
local cols, columnIndex = {}, {}
for i, k in ipairs(indexes) do
  local c = {}
  for key, v in pairs(A.columns[k]) do c[key] = v end
  c.drop = i >= 5 and i or nil
  if basket[i] then c.min, c.width = basket[i].min, basket[i].width end
  cols[i],columnIndex[c.key] = c,i
end

cols[2].title,cols[2].width,cols[2].sortable = "Qty / All",72,true
cols[2].tip = {"Eligible / listed", "Priced copies within your limits / all recorded copies, including other suffixes and losses."}
cols[3].title,cols[3].tip="Buy 1",{"Buy one","Hover to check live listings. Click the gold price, or Alt-click that row, to buy one."}
cols[4].width = 85

local function scan() return KoboldsShinyScan_Progress and KoboldsShinyScan_Progress() end

-- Keep ROI ahead of the less important hourly projection as space shrinks.
cols[5].drop,cols[6].drop,cols[7].drop=1,2,3
local cartColumn={key="cart",title="Cart",align="CENTER",width=105,fixed=true,sortable=false}
cols[#cols+1],basket[#basket+1]=cartColumn,cartColumn
A.planColumns={}
for i,col in ipairs(A.columns) do
  A.planColumns[i]={}
  for key,value in pairs(col) do A.planColumns[i][key]=value end
end
A.planColumns[#A.planColumns+1]={key="cart",title="Cart",align="CENTER",width=102,fixed=true,sortable=false}

-- Reuse one set of buttons for each visible line. Never let an outstanding
-- edit or held click transfer to a different item after a scroll or resort.
local function cartLine(f,t,b,row)
  local c=rawget(b,"cartControls")
  if not (row.quote and t.columns[#t.columns].key=="cart") then
    if c then c:Hide() end
    return
  end
  A.compactLine(t,b,row)
  if not c then
    c=CreateFrame("Frame",nil,b)
    b.cartControls=c
    local function change(n)
      if not (b.row and b.row.quote) or (f.direct and f.direct.pending) or scan() then return end
      local maxQty=b.row.pick and b.row.quote.qty or b.row.qty
      n=min(max(0,floor(n)),maxQty or 0)
      f:EditCart(b.row,n)
    end
    local function button(label,tip,amount)
      local pressed
      local control=UI.button(c,label,28,function()
        local same=not pressed or pressed==c.identity
        pressed=nil
        if same and b.row then change(amount(f.cart:Count(b.row),c.maxQty)) end
      end,tip,"inline")
      control:HookScript("OnMouseDown",function() pressed=c.identity end)
      return control
    end
    c.add=button("+ Add","Add one copy. Shift-click to add all eligible copies.",
      function(_,n) return IsShiftKeyDown and IsShiftKeyDown() and n or 1 end)
    c.all=button(DIM.."All|r","Add every eligible copy of this item.",function(_,n) return n end)
    c.less=button("-","Remove one copy.",function(n) return n-1 end)
    c.more=button("+","Add one more copy. Shift-click for all.",
      function(n,m) return IsShiftKeyDown and IsShiftKeyDown() and m or n+1 end)
    c.remove=button(RED.."x|r","Remove and skip this item on Fill until you add it again or clear the cart.",function() return 0 end)
    c.qty=UI.edit(c,36,true)
    c.qty:SetMaxLetters(6)
    UI.tip(c.qty,"Type the number of copies for this row. Zero removes it.")
    c.qty:SetScript("OnEditFocusGained",function(box) c.editing=c.identity box:HighlightText() end)
    local function commit(box)
      local n=tonumber(box:GetText())
      local same=c.editing==c.identity
      c.editing=false
      box:ClearFocus()
      if same and n and b.row and n~=f.cart:Count(b.row) then change(n)
      elseif b.row then box:SetText(tostring(f.cart:Count(b.row))) end
    end
    -- WoW buttons can be clicked while an edit box keeps keyboard focus.
    -- Positive edits update the order immediately. Commit zero on Enter or
    -- blur, so clearing the old number doesn't remove the control mid-edit.
    c.qty:SetScript("OnTextChanged",function(box,user)
      if not user or c.editing~=c.identity or not b.row then return end
      local n=tonumber(box:GetText())
      if n and n>0 and n<=c.maxQty and n~=f.cart:Count(b.row) then change(n) end
    end)
    c.qty:SetScript("OnEnterPressed",commit)
    c.qty:SetScript("OnEditFocusLost",function(box) if c.editing then commit(box) end end)
    c.qty:SetScript("OnEscapePressed",function(box)
      c.editing=false
      box:ClearFocus()
      if b.row then box:SetText(tostring(f.cart:Count(b.row))) end
    end)
  end
  c:Show()
  local key=(row.pick or row.exact) and ("roll:"..row.key) or row.item
  if c.identity~=key then
    c.editing=false
    c.qty:ClearFocus()
    c.identity=key
  end
  local last=#t.columns
  local w,h=t.ws[last],t.rowH-2
  UI.box(c,b,t.xs[last],1,w,h)
  local n=f.cart:Count(row)
  local short=w<90
  c.maxQty=(row.pick and row.quote.qty or row.qty) or 0
  local locked=(f.direct and f.direct.pending) or scan()
  local usable=c.maxQty>0 and not locked
  c.add:SetShown(n==0)
  c.all:SetShown(n==0 and w>=66)
  c.less:SetShown(n>0 and not short)
  c.more:SetShown(n>0 and not short)
  c.remove:SetShown(n>0)
  c.qty:SetShown(n>0)
  if n==0 then
    local split=w<66 and w or max(40,floor(w/2))
    UI.box(c.add,c,0,0,split-1,h)
    if split<w then UI.box(c.all,c,split+1,0,w-split-1,h) end
    c.add:SetEnabled(usable,"Requires priced, identified stock.")
    c.all:SetEnabled(usable,"Requires priced, identified stock.")
  else
    if not short then
      UI.box(c.less,c,0,0,18,h)
      UI.box(c.more,c,w-39,0,18,h)
    end
    UI.box(c.qty,c,short and 2 or 23,1,short and w-24 or w-65,h-2)
    UI.box(c.remove,c,w-18,0,18,h)
    c.less:SetEnabled(usable)
    c.more:SetEnabled(usable and n<c.maxQty,"All eligible copies are selected.")
    c.remove:SetEnabled(not locked)
    if not c.editing then c.qty:SetText(tostring(n)) end
  end
end
A.cartLine=cartLine

local function scanAge()
  local h = KoboldsShinyHouse.peek(KoboldsShinyDB.realms)
  local last = h and h.deRead
  if not (last and last.at) then return "Saved prices" end
  local ago = max(0, time() - last.at)
  local span = ago < 60 and "<1m" or ago < 3600 and floor(ago / 60) .. "m"
    or ago < 86400 and floor(ago / 3600) .. "h" or floor(ago / 86400) .. "d"
  return (last.partial and "Partial " or last.browse and "Gear " or "Scan ") .. span .. " ago"
end

-- Show a quote under the Buy tab strip, clear of Blizzard's selectable auctions.
-- Only price the item and suffix actually displayed. Stale answers may update the
-- saved book but must never look like the next auction's price.
function A.showBuy(read, ah)
  local bar = A.buyBar
  if read then
    local id, _, suffix = N.buyScreenItem()
    if id ~= read.item or (suffix and suffix ~= read.suffix) then read = nil end
  end
  if not read then
    if bar then bar:Hide() end
    return
  end
  local rev, info = N.deAuctionRevision()
  if read.priceVersion ~= N.version() or read.rev ~= rev or read.info ~= info then
    read.quote = A.buyQuote(read)
    read.priceVersion, read.rev, read.info = N.version(), rev, info
  end
  local r = read.quote
  if not r then
    if bar then bar:Hide() end
    return
  end
  if not bar then
    bar = UI.button(ah, "", 530, function()
      local row = A.buyBar.quote
      if row and N.ahShow("de") then
        local page = N.ahPage()
        if page.live then page.live:Focus(row) end
      end
    end, function() return A.buyBar.lines end, true)
    A.buyBar = bar
    bar:SetHeight(26)
    bar:SetPoint("TOPRIGHT", ah, "BOTTOMRIGHT", -6, -37)
  end
  if bar:IsShown() and bar.quote == r then return end
  bar.quote = r
  local label = GOLD .. (r.detail.o.boosted and "DE + Salvager" or "Disenchant") .. "|r"
  if r.value then
    label = label .. "    Max " .. A.coin(r.maxBuy) .. "    Profit " .. A.signed(r.profit) .. "    " .. A.signed(r.ph) .. "/hr"
  else
    label = label .. "    Scan materials to see expected profit"
  end
  bar:SetLabel(label)
  bar.lines = { r.name, "Lowest displayed buyout " .. A.coin(r.buyout) .. " · " .. (read.full and "Complete results" or "Partial results"),
    r.detail.o.boosted and "Uses the optional +0.5 dust or essence estimate." or "Uses the regular disenchant estimate.",
    "Profit/hr assumes continued supply at this price. Click to inspect the saved offers on the Kobold tab." }
  bar:Show()
end

-- Rolls the live auction house had nothing to sell for, within the limits,
-- on this visit. The Buy button passes over them until Refresh, a scan,
-- a changed filter or a click on the row.
local dead={}
local function revive(group)
  if not group then
    for key in pairs(dead) do dead[key]=nil end
    return
  end
  for _,r in ipairs(group.rolls) do dead[r.key]=nil end
end

-- A fixed buy button for the selected row. The list and its filters stay
-- visible. Opening Details, a cart or Review is a separate user choice.
local phaseText={
  checking="Checking…",loading="Loading gear…",browse="Finding gear…",waiting="AH busy…",
  search="Checking price…",more="More offers…",settling="Next offer…",
}

local function stoppedText(message)
  local reason=message:match("^[^.]+") or message
  if #reason<=19 then return reason end
  if message:find("suffix") then return "Unknown suffix" end
  if message:find("gold") then return "Low gold" end
  if message:find("combat") then return "In combat" end
  if message:find("scan") then return "Scanning…" end
  return "Check listing"
end

local function directControls(f)
  local q=CreateFrame("Frame",nil,f.browse)
  A.buyout.bindDirect(q)
  q.waiting=false
  q.name=UI.singleLine(q,"GameFontHighlightSmall")
  q.refresh=UI.button(q,"Refresh",66,function()
    if q.pending then return end
    revive()
    f:Passed(0)
    if q.wanted then return q:Follow(q.wanted,true,q.wantedLimit,q.wantedFamily) end
    q.followCart=not q.ended
    f:Paint(true)
  end,"Recheck the highlighted item, and everything Buy passed over, without buying.",true)
  q.onDry=function(row,family) f:Dry(row,family) end
  q.onClosed=function() revive() f:Passed(0) end
  q.onBought=function() f.passedNote=false end
  function q:Layout(x,y,w)
    UI.box(self,f.browse,x,y,w,25)
    local priceW=w>=315 and 153 or 139
    local buttonX=w-priceW
    UI.box(self.name,self,0,1,buttonX-79,23)
    UI.box(self.refresh,self,buttonX-72,1,66,23)
    UI.box(self.buy,self,buttonX,0,priceW,25)
  end
  function q:Render()
    local o=self.phase=="ready" and self.offer
    local r=self.entry and self.entry.row
    local poor=o and (not self.gold or self.gold<o.price)
    local reason=self.message
    local label="Buy 1"
    local title=r and (r.shortName or r.cols[1]) or "Select gear"
    if self.ended then
      label="Cart complete"
    elseif self.pending then
      label=self.phase=="uncertain" and "Check mail" or "Waiting…"
    elseif o then
      label=UI.show("Buy 1  ·  "..A.coin(o.price))
      if poor then title,reason=RED.."Not enough gold|r","Not enough gold for this auction." end
    elseif self.phase=="blocked" then
      label="Outside limits"
    elseif self.phase=="stopped" then
      label=stoppedText(reason)
    elseif self.phase=="search" and self.lookup=="retry" then
      label="Retrying…"
    elseif r then
      label=phaseText[self.phase] or "Checking…"
    end
    self.name:SetText(title)
    f:BuyStatus()
    self.buy:SetLabel(label)
    self.buy:SetEnabled(o and not poor and not self.pending,reason)
    self.refresh:SetEnabled(not self.pending,reason)
    if self.pending and f.peek:IsShown() then f.peek:Close() end
    f:PaintPrices()
    local waiting=not not self.pending
    if self.waiting~=waiting then
      self.waiting=waiting
      f:Tick(scan())
      f.list:Paint()
      if not waiting then f:ResumeHover() end
    end
  end
  q:EnableMouse(true)
  local function offerTip()
    local o=q.offer or q.preview
    local r=q.entry and q.entry.row
    return {r and r.name or "Select gear",q.message,
      o and ("Auction #"..o.id.."  ·  "..(o.seller or "Unknown seller")),
      o and ("Buyout "..A.coin(o.price).."    Profit "..A.signed(o.margin)),
      o and o.margin and string.format("ROI %.1f%%",100*o.margin/o.price),
      o and "One click, or one press of your Buy key, buys this auction. Buy then moves to the next deal by itself."}
  end
  UI.tip(q,offerTip)
  UI.tip(q.buy,offerTip)
  return q
end

-- A group can contain both unverified scans and usable buyouts. Choose a
-- real suffix, never the combined quantity or the price of another roll.
local function directOffer(group,cart)
  local best
  for _,r in ipairs(group.rolls) do
    if (not cart or cart.byKey[r.key]) and not dead[r.key] and r.maxBuy and r.buyout<=r.maxBuy and r.variant~="?" and (not r.unnamed or r.query)
        and (r.minimum or (r.qty or 0)>0)
        and (not best or r.buyout<best.buyout or (r.buyout==best.buyout and tostring(r.key)<tostring(best.key))) then
      best=r
    end
  end
  return best
end

local function liveChoice(group,cart)
  local row=directOffer(group,cart)
  if not row then return end
  local pick=cart and cart.byKey[row.key]
  local limit=pick and pick.limit or false
  if not row.variant or row.unnamed then return row,limit end
  local family,n={},0
  for _,r in ipairs(group.rolls) do
    local p=cart and cart.byKey[r.key]
    if (not cart or p) and not dead[r.key] and r.variant and r.variant~="?" and not r.unnamed and r.maxBuy
        and r.buyout<=r.maxBuy and (r.minimum or (r.qty or 0)>0) then
      family[r.variant]={row=r,limit=p and p.limit or false}
      n=n+1
    end
  end
  return row,limit,(n>1 or not row.query) and family or nil
end

-- The buyout column doubles as an immediate, single-auction action.
-- Keep scanned prices visible while idle. Only a verified live price gets
-- the gold face and an active mouse target.
local function pricesOnRows(f)
  local main=f.direct
  local peek=CreateFrame("Frame",nil,f.browse)
  f.peek=peek
  A.buyout.bindDirect(peek)
  peek.buy:Hide()
  peek.previewOnly=true
  peek.bought=main.bought
  local hover,identity,token=nil,nil,0
  local function matches(b,q)
    local r=q.entry and q.entry.row
    local row=rawget(b,"row")
    return row and row.quote and r and row.item==r.item and (not row.pick or row.key==r.key)
  end
  local function source(b)
    if not main:IsShown() or main.pending or not f.list:IsShown() or scan() then return end
    if matches(b,main) and not main.ended then return main end
    if hover==b and b.cartControls.identity==identity and peek:IsShown() and matches(b,peek) then return peek end
  end
  local function metrics(b,w,o)
    -- Only the hovered/selected offer is live. Restore the scan values
    -- as soon as that price is no longer being displayed on this line.
    if not o and not rawget(w,"quoted") then return end
    w.quoted=o or false
    local r=b.row.quote
    local function put(i,value)
      if not f.list.shown[i] or not b.cells[i] then return end
      local fs=b.cells[i]
      local text=value or b.row.cols[i]
      UI.cellFont(fs)
      fs:SetText(UI.show(text))
      UI.fitMoney(fs,text)
    end
    put(columnIndex.profit,o and A.signed(o.margin))
    put(columnIndex.ph,o and r.cast+r.gap>0 and A.signed(o.margin*3600/(r.cast+r.gap)))
    put(columnIndex.roi,o and string.format("%.0f%%",100*o.margin/o.price))
  end
  local function paint(b)
    local w=rawget(b,"rowBuy")
    if not w or not w:IsShown() or not rawget(b,"row") or not b.row.quote then return end
    local q=source(b)
    local o=q and q.phase=="ready" and q.offer
    local ready=o and q.gold and q.gold>=o.price
    local message=q and q.message or "Hover to check this item."
    local caption=""
    if ready then
      local cost=UI.plainText(A.coin(o.price))
      caption="Buy "..cost
      if UI.textWidth(caption,"GameFontHighlightSmall")>w:GetWidth()-3 then
        cost=cost:gsub(" ","")
        caption="Buy "..cost
      end
      if UI.textWidth(caption,"GameFontHighlightSmall")>w:GetWidth()-3 then caption=cost end
    elseif o then caption="Low gold" message="Not enough gold for this item."
    elseif hover==b and not main.pending then
      if not q and b.row.rolls and not directOffer(b.row) then
        caption=b.row.quote.value and "No offer" or "Unpriced"
        message=b.row.quote.value and "No verified gear within your limits." or "Scan Materials to price this item."
      elseif q and q.phase=="stopped" then caption="No offer"
      elseif q and q.phase=="blocked" then caption="Over limit"
      else caption="Checking…" end
    elseif main.pending and matches(b,main) then caption="Waiting…" end
    metrics(b,w,ready and o)
    b.cells[3]:SetAlpha(caption=="" and 1 or 0)
    w.glow:SetShown(not not ready)
    w:SetLabel(caption)
    w:SetEnabled(ready,message)
    if not ready then w:SetAlpha(1) end
  end
  function f:PaintPrices()
    for _,b in ipairs(self.list.lines) do if b:IsShown() then paint(b) end end
  end
  function peek:Render() f:PaintPrices() f:BuyStatus() end
  local function cancel()
    hover,identity,token=nil,nil,token+1
    if peek:IsShown() then peek:Close() end
  end
  function f:StopHover()
    cancel()
    self:PaintPrices()
    self:BuyStatus()
  end
  main:HookScript("OnHide",cancel)
  local function enter(b)
    local row=rawget(b,"row")
    if not row or not row.quote or row.pick or main.pending or scan() then return end
    local id=b.cartControls.identity
    if hover==b and id==identity then token=token+1 return end
    cancel()
    hover,identity=b,id
    f:PaintPrices()
    if matches(b,main) and not main.ended then return end
    local function check()
      if hover~=b or identity~=id or main.pending or scan() or not b:IsShown()
          or not f:IsShown() or not f.list:IsShown() or not main:IsShown() then return end
      if matches(b,main) and not main.ended then return end
      -- The AH has one shared browse result set. Give cart searches
      -- priority and never issue a second name query during one.
      if main.phase~="ready" and main.phase~="idle" and main.phase~="stopped" and main.phase~="blocked" then
        return C_Timer.After(.15,check)
      end
      local chosen,limit,family=liveChoice(b.row)
      peek:Follow(chosen,true,limit,family)
    end
    C_Timer.After(.12,check)
  end
  function f:ResumeHover()
    local b=hover
    if not b or not b:IsShown() or identity~=b.cartControls.identity then return end
    -- The button may still be under the mouse after a receipt. Only
    -- resume that item, never the row that moved into a sold-out slot.
    cancel()
    enter(b)
  end
  local function leave(b)
    if hover~=b then return end
    -- Crossing from a row into its child price button is one hover.
    token=token+1
    local leaving=token
    C_Timer.After(.05,function()
      if hover==b and token==leaving then f:StopHover() end
    end)
  end
  function f:PriceCell(t,b,row)
    local w=rawget(b,"rowBuy")
    if hover==b and (not row.quote or b.cartControls.identity~=identity) then cancel() end
    if not row.quote or row.pick or not t.shown[3] then
      if w then w:Hide() w.quoted=false b.cells[3]:SetAlpha(1) end
      return
    end
    if not w then
      w=UI.button(b,"",70,nil,nil,"inline")
      b.rowBuy=w
      w.glow=w:CreateTexture(nil,"BACKGROUND")
      w.glow:SetColorTexture(.52,.34,.07,.75)
      w.glow:SetAllPoints()
      w.label:SetFontObject("GameFontHighlightSmall")
      UI.tip(w,function()
        local q=source(b)
        local o=q and q.offer
        return {q and q.entry and q.entry.row.name or N.itemName(b.row.item),
          o and ("Buy one for "..A.coin(o.price).."   ·   "..A.signed(o.margin).." profit") or "Checking the cheapest eligible listing.",
          "Click the gold price or Alt-click the row. One click buys one auction."}
      end)
      w:HookScript("OnEnter",function() enter(b) end)
      w:HookScript("OnLeave",function() leave(b) end)
      b:HookScript("OnEnter",enter)
      b:HookScript("OnLeave",leave)
      b:HookScript("OnHide",function() if hover==b then cancel() end end)
      A.buyout.bindPrice(b,w,main,source)
    end
    UI.box(w,b,t.xs[3],1,t.ws[3],t.rowH-2)
    w:Show()
    paint(b)
  end
end

-- Key binding (Bindings.xml): the fixed Buy button's own action, one press
-- for one auction, only while the Disenchant list is open.
function KoboldsShiny_BuyNext()
  local page=N.ahPage and N.ahPage()
  local f=page and page.market and page.live
  if f and f.direct and A.buyout then A.buyout.key(f.direct) end
end

function A.liveView(page)
  local f = UI.panel(page, "surface", true)
  f:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -6)
  -- The optional checkout has its own progress view. Keep the list and
  -- its edit boxes together so they can be restored at the same position.
  local browse=CreateFrame("Frame",nil,f)
  browse:SetAllPoints(f)
  f.browse=browse
  local s, term, focus, picking = { aucSort = 5, aucDesc = true }, "", nil, false
  local list, book, current, version, grouped, byItem, focusItem
  f.cart=newCart()
  f.direct=directControls(f)
  f.direct.sourceCart=f.cart
  -- Rows in a row that had nothing to buy, since the last purchase. A row
  -- picked by hand is never left on the player's behalf before it sold one.
  local passed,boughtAt,picked=0,0,nil
  f.passedNote=false
  function f:Passed(n)
    passed,picked=n,nil
    self.passedNote=false
  end
  local function render(reset)
    if page.review and page.review.inline and page.review:IsShown() then return end
    if reset then
      focus,focusItem=nil,nil
      revive()
      f:Passed(0)
      f.direct.ended,f.direct.followCart=false,false
      f.list:SetOffset(0)
      f.direct:Close()
    end
    f:Paint()
  end
  local function sort(k)
    if s.aucSort == k then s.aucDesc = not s.aucDesc else s.aucDesc = k ~= 1 and k ~= 3 end
    s.aucSort = k
    render(true)
  end
  f.header = UI.panel(browse, "header")
  f.title = UI.singleLine(f.header, "title")
  f.title:SetText("Disenchant")
  f.back = UI.segment(f.header, "Scans", 76, function() N.ahShow("scans") end, "Return to the scan cards.")
  f.salvager = UI.check(f.header, "Arcane Salvager", function() return N.settings().deSalvager == true end,
    function(v)
      N.settings().deSalvager = v and true or nil
      N.bump()
      N.refresh()
      render(false)
    end, { "Manual Salvager estimate", "For green gear, increase the maximum dust or essence by one. Assumes +0.5 on average. No shard or crystal bonus.",
      "The cart estimates one Salvager per 15 minutes of green casts. No buff detection or station purchase." })
  if A.live then
    f.liveCheck = UI.check(f.header, "Live", function() return A.live.on() end, function(v)
      A.live.enable(v)
      render(true)
    end, { "Live deals", "Read the auction house's gear list now, cheapest first, and list only gear worth disenchanting. No scan is needed, and the list is read again every two minutes.",
      "Unticked: the list comes from your saved scans, as before." })
  end
  local function ageText()
    return s.live and A.live.status() or scanAge()
  end
  f.quick = UI.button(f.header, "Scan AH", 88, function() N.scanButton("quick") end,
    { "Scan AH", "Refresh gear, exact suffixes and material prices. The whole-house scan is limited to once per 15 minutes." })
  -- The Live switch does the gear reading by itself, so it takes that button's place.
  if not A.live then
    f.gear = UI.button(f.header, "Gear only", 93, function() N.scanButton("gear") end,
      "Browse minimum gear prices between whole-house scans. Minimums alone cannot supply a batch.")
  end
  f.mats = UI.button(f.header, "Materials", 96, function() N.scanButton("de") end, "Refresh disenchant materials.")
  f.stop = UI.button(f.header, "Stop", 88, function() KoboldsShinyScan_Stop() end, "Stop this scan.")
  f.find = UI.search(browse, 180, function(self)
    local q = self:GetText() or ""
    if q ~= term then term = q render(true) end
  end)
  f.find:SetMaxLetters(48)
  function f:Focus(row)
    self.direct.ended=false
    picking, s.aucAll, s.aucRange, s.aucKind, s.aucQuality = false, true, nil, nil, nil
    s.aucCap,s.aucMin,s.aucRoi=nil,nil,nil
    f.resetting=true
    for _,box in ipairs({f.low,f.high,f.cap,f.margin,f.roi}) do box:SetText("") end
    f.resetting=nil
    focus, focusItem, term = row.key, row.item, row.searchName or tostring(row.item)
    self.find:SetText(term)
    self.list:SetOffset(0)
    render(false)
  end
  UI.tip(f.find, { "Search", "Enter an item name, suffix, material or item ID." })
  local function filter(key, choices, tooltip)
    return UI.dropdown(browse, 100, function()
      for _, p in ipairs(choices) do if s[key] == p[2] then return p[1] end end
    end, function()
      local items = {}
      for _, p in ipairs(choices) do
        local value = p[2]
        items[#items + 1] = { text = p[1], radio = true, checked = s[key] == value,
          func = function() s[key] = value render(true) end }
      end
      return items
    end, tooltip)
  end
  f.kind = filter("aucKind", { { "All gear" }, { "Weapons", "weapon" }, { "Armor", "armor" } }, "Show weapons, armor or both.")
  f.quality = filter("aucQuality", { { "All qualities" }, { "Uncommon", 2 }, { "Rare", 3 }, { "Epic", 4 } }, "Filter by item quality.")
  local function field(w,tip)
    local box=UI.edit(browse,w,true)
    box:SetMaxLetters(7)
    UI.tip(box,tip)
    box:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged",function()
      if f.resetting==true then return end
      local lo,hi=tonumber(f.low:GetText()),tonumber(f.high:GetText())
      s.aucRange=(lo or hi) and {lo or 0, hi or math.huge}
      s.aucCap=tonumber(f.cap:GetText())
      s.aucMin=tonumber(f.margin:GetText())
      s.aucRoi=tonumber(f.roi:GetText())
      if s.aucCap then s.aucCap=s.aucCap*100 end
      if s.aucMin then s.aucMin=s.aucMin*100 end
      render(true)
    end)
    return box
  end
  f.low=field(38,"Minimum item level. Blank for any.")
  f.high=field(38,"Maximum item level. Blank for any.")
  f.cap=field(66,"Maximum buyout per copy in silver. Blank for no limit.")
  f.margin=field(66,"Minimum profit per copy in silver. Blank for any profitable copy.")
  f.roi=field(48,"Minimum ROI per copy in percent. Blank for any return.")
  f.roi:SetMaxLetters(5)
  local function caption(text)
    local label=UI.singleLine(browse,"GameFontHighlightSmall")
    label:SetText(text)
    return label
  end
  f.level,f.dash=caption("iLvl"),caption("-")
  f.capLabel,f.marginLabel=caption("Max buy (s)"),caption("Min profit (s)")
  f.roiLabel=caption("Min ROI %")
  f.profit = UI.check(browse, "Profitable only", function() return not s.aucAll end,
    function(v) s.aucAll = not v render(true) end, "Hide losses and missing prices.")
  f.sort = UI.dropdown(browse, 120, function() return A.columns[s.aucSort].title end, function()
    local items = {}
    for k, c in ipairs(A.columns) do
      local index = k
      items[#items + 1] = { text = c.title, checked = k == s.aucSort, radio = true, func = function() sort(index) end }
    end
    return items
  end, "Sort by any column. Choose again to reverse the order.")
  f.details = UI.segment(browse, "Details", 72, function()
    if f.single then f.inspect = not f.inspect else f.wide = not f.wide end
    f:Layout(f.w, f.h)
    if not (page.review and page.review:IsShown()) then render(false) end
  end,
    "Toggle the selected item's prices, materials and buyout limit.")
  f.wide = true
  f.inspect = false
  pricesOnRows(f)
  f.list = UI.table(browse, cols, {
    headH = 23, rowH = min(22, UI.density().rowH), tightBelow = 610, decorate = function(t,b,row) cartLine(f,t,b,row) f:PriceCell(t,b,row) end,
    onEnter = function(line)
      N.rowEnter(line)
      if line.row.quote and not line.row.pick and type(GameTooltip)=="table" then
        GameTooltip:AddLine("Alt-click when the price turns gold to buy one.",1,.82,.32,true)
        GameTooltip:Show()
      end
    end, onLeave = N.rowLeave,
    onSort = function(_, i) sort(indexes[i]) end,
    selected = function(r) return r.key and r.key == focus end,
    onClick = function(line, button)
      local r = line.row and line.row.quote
      if not r then return end
      if IsShiftKeyDown and IsShiftKeyDown() then N.linkRow(r)
      elseif button == "RightButton" then N.ahRowClick(r, button, line)
      elseif IsAltKeyDown and IsAltKeyDown() and not line.row.pick then return
      else
        focus,focusItem=r.key,r.item
        revive(line.row.rolls and line.row or {rolls={r}})
        f:Passed(0)
        picked=f.direct.count
        f.pane:Fill(r,line.row.pick)
        current=r
        f:Track(true)
        f.list:Paint()
      end
    end,
  })
  f.side = UI.panel(browse, "surface")
  f.pane = A.buildPane(f.side, function(row, qty)
    A.openReview(page, { { row = row, qty = qty } }, true,false,f.cart)
  end)
  f.pane.list.opts.tightBelow = 370
  f.footer = UI.panel(f, "header")
  f.batch = false
  local target=200
  local function fillTarget() return min(target or f.capacity,f.capacity) end
  local function setTarget(n)
    target=n
    f:Paint(true)
  end
  f.capacity=0
  f.queueLabel=UI.singleLine(f.footer,"GameFontHighlightSmall")
  f.queueLabel:SetText("Fill to")
  f.queueQty=UI.stepper(f.footer,{w=49,min=1,max=function() return f.capacity end,
    tip="Target cart size. Fill adds only the missing copies from these results."},fillTarget,setTarget)
  f.queueQty.box:SetScript("OnEditFocusGained",function(box) box:HighlightText() end)
  f.queueQty.box:HookScript("OnTextChanged",function(_,user) if user then f:Tick(scan()) end end)
  f.queueAll=UI.button(f.footer,"Max",44,function() setTarget(nil) end,
    "Set the fill target to all eligible copies. Click Fill to add them.",true)
  f.fill=UI.button(f.footer,"Fill",49,function()
    if f.direct.pending or scan() then return end
    local box=f.queueQty.box
    if box:HasFocus() or tonumber(box:GetText())~=fillTarget() then box:GetScript("OnEnterPressed")(box) end
    f.cart:Fill(list,fillTarget())
    f:Paint(true)
    if f.cart.qty>0 and (f.direct.ended or not f.cart.byKey[focus]) then f:FocusPick() end
  end,{"Fill to target","Keep your choices and add the most profitable remaining copies from these results. Never buys anything."},true)
  f.clearCart=UI.button(f.footer,"Clear",58,function()
    if f.direct.pending or scan() then return end
    f.cart:Clear()
    f.direct.ended=false
    f:Paint(true)
  end,"Empty the cart and reset items skipped by Fill.",true)
  f.showBatch=UI.segment(f.footer,"Cart only",96,function()
    picking=not picking
    render(true)
  end,"See the exact suffixes and prices of just the copies you added. Return to All gear to keep shopping.")
  f.summary=UI.singleLine(f.footer,"section")
  f.cartCount=UI.singleLine(f.footer,"section")
  f.reviewBatch=UI.button(f.footer,"Review",114,function()
    if picking and f.cart.qty>0 then A.openReview(page,f.cart.picks,false,false,f.cart) end
  end,"Review the live offers for this cart, one suffix at a time.",true)
  f.start=UI.button(f.footer,"Breakdown",114,function()
    if f.cart.qty>0 then A.openReview(page,f.cart.picks,false,true,f.cart) end
  end,"Optional cart breakdown. You can buy directly from the list.",true)
  f.note=UI.singleLine(f.footer,"dim")
  f.marketNote=""
  f.hint=UI.singleLine(f.header,"dim","RIGHT")
  f.age=UI.singleLine(f.header,"GameFontHighlightSmall","RIGHT")
  f.footer:EnableMouse(true)
  UI.tip(f.footer,function()
    local c=f.cart:Totals()
    return {"Your cart",f.cart.qty.." remaining across "..f.cart.types.." gear types",
      c.qty>0 and status(c) or "Use Add or All on a row. Fill is optional.",
      c.stations and (c.station and ("Setup deducted: "..A.coin(c.station)) or "Profit before setup. Salvager price missing.")}
  end)
  local function summaryBox()
    local c=f.cart:Totals()
    f.cartCount:SetText(f.cart.done>0 and ("Cart   "..f.cart.done.."/"..c.qty.." bought")
      or ("Cart   "..c.qty..(c.qty==1 and " item" or " items")))
    local summary=c.qty>0 and status(c) or DIM.."Keep clicking Buy 1. It moves to the next deal by itself.|r"
    f.summary:SetText(UI.show(summary))
    if c.qty>0 and f.summary.IsTruncated and f.summary:IsTruncated() then
      f.summary:SetText(status(c,true))
    end
  end
  function f:Layout(w,h)
    self.w, self.h = w, h
    self:SetSize(w,h)
    -- The normal 800-wide AH leaves 778 here. Preserve the portrait inset,
    -- then give the clock all space between the Salvager label and scan buttons.
    local stacked = w < 750
    local scanX = w - 277
    UI.box(self.header, self, 2, 2, w - 4, stacked and 70 or 39)
    UI.box(self.back, self.header, 53, 6, 62, 27)
    UI.box(self.title, self.header, 125, 3, 104, 32)
    UI.box(self.salvager, self.header, 233, 9)
    local clockX = 239 + UI.widthOf(self.salvager)
    local clockW = (stacked and w - 14 or scanX - 8) - clockX
    UI.box(self.age, self.header, clockX, 2, clockW, 17)
    UI.box(self.hint, self.header, clockX, 19, clockW, 17)
    local scanY = stacked and 38 or 6
    UI.box(self.mats, self.header, scanX, scanY, 85, 27)
    local liveCheck = rawget(self, "liveCheck")
    if liveCheck then
      UI.box(liveCheck, self.header, scanX + 85 - UI.widthOf(liveCheck), scanY + 3)
      UI.box(self.mats, self.header, scanX + 90, scanY, 85, 27)
    else
      UI.box(self.gear, self.header, scanX + 90, scanY, 85, 27)
    end
    UI.box(self.quick, self.header, scanX + 180, scanY, 85, 27)
    UI.box(self.stop, self.header, scanX + 180, scanY, 85, 27)

    local y, extra = stacked and 78 or 47, w < 514 + UI.widthOf(self.profit)
    local sortX = w - 193
    local x = stacked and 8 or sortX - 319 - UI.widthOf(self.profit)
    UI.box(self.find, self, 8, stacked and 41 or y + 1, stacked and scanX - 12 or x - 14, 23)
    UI.box(self.kind, self, x, y, 85, 25)
    UI.box(self.quality, self, x + 90, y, 112, 25)
    UI.box(self.level,self,x+207,y,26,25)
    UI.box(self.low,self,x+234,y+2,28,21)
    UI.box(self.dash,self,x+265,y,7,25)
    UI.box(self.high,self,x+274,y+2,28,21)
    UI.box(self.details, self, w - 77, y, 69, 25)
    if extra then y = y + 30 end
    UI.box(self.profit, self, extra and 8 or x + 309, y + 1)
    UI.box(self.sort, self, extra and w - 119 or sortX, y, 111, 25)

    y=y+27
    UI.box(self.capLabel,self,9,y,68,23)
    UI.box(self.cap,self,79,y+1,61,21)
    UI.box(self.marginLabel,self,150,y,81,23)
    UI.box(self.margin,self,233,y+1,57,21)
    UI.box(self.roiLabel,self,302,y,64,23)
    UI.box(self.roi,self,369,y+1,46,21)
    local stackedBuy=w<724
    if stackedBuy then y=y+27 end
    local buyX=stackedBuy and 9 or 427
    self.direct:Layout(buyX,y,w-buyX-8)
    self.stackQueue = w < 750
    local top, footer = y + 31, self.stackQueue and 79 or 56
    local bodyH = h - top - footer - 5
    -- Both the offers and the batch need 324 for their four columns, 48 for
    -- the icon and spacing, and 20 for the scrollbar. Never overlap Details.
    self.single = w < 392 + 328 + 18
    local side = (self.single and self.inspect) or (not self.single and not self.wide)
    local paneW = self.single and w - 12 or min(417, max(328, floor(w * 0.42)))
    local listW = w - 12 - ((side and not self.single) and paneW + 6 or 0)
    local narrow=listW<522
    cartColumn.width=narrow and 57 or 105
    for _,layout in ipairs({cols,basket}) do
      layout[1].min=narrow and 72 or 123
      layout[2].width=narrow and 54 or 66
      layout[3].width=narrow and 63 or (layout==cols and listW>=570 and 98 or 76)
      layout[4].width=narrow and 67 or 85
    end
    self.list:SetRowSize(min(22, UI.density().rowH))
    UI.box(self.list, self, 6, top)
    self.list:Layout(listW, bodyH)
    self.list:SetShown(not self.single or not side)
    self.details:SetLabel(self.single and side and "List" or "Details")
    self.details:Select(side)
    self.pane:Layout(paneW,bodyH)
    if side then
      UI.box(self.side, self, w - paneW - 6, top, paneW, bodyH)
      self.side:Show()
    else self.side:Hide() end
    UI.box(self.footer, self, 2, h - footer, w - 4, footer - 2)
    local compact=w<550
    local startX=w-(compact and 101 or 122)
    local viewX=startX-(compact and 92 or 105)
    local clearX=viewX-63
    UI.box(self.cartCount,self.footer,10,3,123,23)
    UI.box(self.summary,self.footer,self.stackQueue and 10 or 137,self.stackQueue and 27 or 3,
      self.stackQueue and w-24 or clearX-145,23)
    UI.box(self.clearCart,self.footer,clearX,3,58,23)
    UI.box(self.showBatch,self.footer,viewX,3,startX-viewX-5,23)
    UI.box(self.reviewBatch,self.footer,startX,3,w-startX-11,23)
    UI.box(self.start,self.footer,startX,3,w-startX-11,23)
    local fy=footer-26
    UI.box(self.queueLabel,self.footer,10,fy,39,22)
    UI.box(self.queueQty,self.footer,51,fy)
    UI.box(self.queueAll,self.footer,158,fy,44,22)
    UI.box(self.fill,self.footer,207,fy,49,22)
    UI.box(self.note,self.footer,265,fy,w-278,22)
    summaryBox()
    if book then self:QueueNote(list,book) end
  end
  -- The engine found nothing to buy for the fixed button's target. Pass
  -- over it and arm the next one: the next chosen item with a cart, the
  -- next row of the list without one. A long run of empty rows stops, so
  -- old scan data cannot walk the whole list.
  function f:Dry(row,family)
    local q=self.direct
    if family then
      for _,choice in pairs(family) do dead[choice.row.key]=GetTime() end
    end
    -- A live answer can rename the roll. Pass over the row the list knows.
    dead[row.key]=GetTime()
    if q.wanted then dead[q.wanted.key]=GetTime() end
    if picked==q.count and self.cart.qty==0 then return self:PaintPrices() end
    if q.count~=boughtAt then passed,boughtAt=0,q.count end
    passed=passed+1
    self.passedNote="Passed over "..(row.shortName or row.cols[1])..": nothing to buy."
    if passed>25 then
      q.message="25 rows in a row had nothing to buy. Scan AH for fresh prices."
      return q:Render()
    end
    if self.cart.qty>0 then
      self.cart:Drop(dead)
      if self.cart.qty==0 then
        -- The cart is used up. Never carry on into gear nobody chose.
        q.ended=true
        q:Follow(nil)
        return self:Paint(true)
      end
    end
    q.followCart,q.hurry=true,true
    self:Paint(true)
  end
  function f:FocusPick()
    local p=self.cart.picks[1]
    if not picking then
      for _,candidate in ipairs(self.cart.picks) do
        if byItem[candidate.row.item] then p=candidate break end
      end
    end
    if not p then return end
    focus,focusItem,current=p.row.key,p.row.item,p.row
    self.direct.ended=false
    self:Paint()
  end
  function f:EditCart(row,n)
    local selectRow=n>self.cart:Count(row) and (row.key~=focus or self.direct.ended)
    self.cart:Change(row,n)
    if selectRow then
      current,focus,focusItem=row.quote,row.key,row.item
      self.pane:Fill(current,row.pick)
    end
    self:Paint(true)
    if not picking and n==0 and row.key==focus and self.cart.qty>0 then
      self:FocusPick()
    elseif selectRow and not picking then self:Track(self.direct.ended) end
  end
  function f:Track(force)
    local q=self.direct
    if scan() or (page.review and (page.review:IsShown() or page.review.pending)) then
      q:Close()
    elseif picking then
      local pick=self.cart.byKey[focus]
      q:Follow(current,force,pick and pick.limit)
    else
      local group=current and byItem[current.item]
      -- While there is a cart, only a cart item can own the fixed
      -- button. Other rows remain available through their own prices.
      local cart=self.cart.qty>0 and self.cart or nil
      if cart and not (group and cart.byItem[group.item]) then
        local pick=q.wanted and cart.byKey[q.wanted.key] or cart.picks[1]
        group=byItem[pick.row.item]
        if not group then return q:Follow(pick.row,false,pick.limit) end
        force=false
      end
      if not group then return q:Follow(nil,force) end
      local chosen,limit,family=liveChoice(group,cart)
      q:Follow(chosen,force,limit,family)
    end
  end
  function f:Tick(p)
    local busy = p ~= nil
    if busy then
      revive()
      self:Passed(0)
    end
    if busy and self.direct:IsShown() then self.direct:Close() end
    self.age:SetText(busy and "Scanning" or ageText())
    if busy then
      self.stop:Show()
      self.quick:Hide()
      self.note:SetText(GOLD .. "Scanning   |r" .. N.scanText(p))
    else
      self.stop:Hide()
      self.quick:Show()
      local reason = N.quickWhy()
      self.quick:SetEnabled(not reason, reason)
    end
    if rawget(self, "gear") then self.gear:SetEnabled(not busy and not self.direct.pending, "A scan or purchase is in progress.") end
    self.mats:SetEnabled(not busy and not self.direct.pending, "A scan or purchase is in progress.")
    if self.direct.pending then self.quick:SetEnabled(false,"Waiting for the auction receipt.") end
    local locked=busy or self.direct.pending or (page.review and page.review.pending)
    local reason=busy and "Wait until the scan finishes." or "Waiting for the auction receipt."
    self.start:SetEnabled(not locked and self.cart.qty>0,locked and reason or "Add an item to your cart.")
    self.reviewBatch:SetEnabled(not locked and self.cart.qty>0,reason)
    local goal=tonumber(self.queueQty.box:GetText()) or fillTarget()
    self.fill:SetEnabled(not locked and self.cart:Reserved()<min(self.capacity,goal),locked and reason or "Increase the target or change the filters.")
    self.clearCart:SetEnabled(not locked and (self.cart.qty>0 or self.cart.done>0 or next(self.cart.skip) or next(self.cart.skipKey)),locked and reason or "The cart is empty.")
    self.showBatch:SetEnabled(not locked and self.cart.qty>0,locked and reason or "The cart is empty.")
    if busy then self.pane.review:SetEnabled(false, "Wait until the scan finishes.") end
    if busy then self.pane.find:SetEnabled(false, "Wait until the scan finishes.") end
  end
  local elapsed = 0
  f:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    if elapsed >= 1 then
      elapsed = 0
      -- Local clock only. The cooldown should expire without another click or query.
      if not scan() and not self.direct.pending then
        self.age:SetText(ageText())
        local reason = N.quickWhy()
        self.quick:SetEnabled(not reason, reason)
      end
    end
  end)
  -- Quantity edits only redistribute the same visible prices. A scan,
  -- changed item data, a new filter or a new sort still rebuilds the view.
  function f:Paint(quantityOnly)
    s.live = A.live and A.live.on() or nil
    if s.live then A.live.wake() end
    local liveCheck = rawget(self, "liveCheck")
    if liveCheck then liveCheck:Refresh() end
    local log,info = N.deAuctionRevision()
    local reuse = quantityOnly and book and N.version()==version and book.log==log and book.info==info
      and (book.live or false)==(s.live or false) and (not book.live or book.rev==A.live.rev)
    if not reuse then
      list,book,current = A.marketRows(s, term, focus, true)
      grouped,byItem=A.groups(list,book,s)
      version = N.version()
      if book.live then
        -- A row passed over earlier counts again once the auction house lists it anew.
        for _,r in ipairs(book.rows) do
          local at=dead[r.key]
          if at and r.seen and r.seen>at then dead[r.key]=nil end
        end
      end
    end
    if not reuse or self.previewTarget~=target then
      self.batch,self.previewTarget=bestBatch(list,target),target
    end
    if not self.direct.pending then self.cart:Sync(book,s) end
    self.capacity=self.cart:Capacity(list)
    if picking and self.cart.qty==0 then
      picking,current,focus,focusItem=false,nil,nil,nil
      self.direct:Close()
    end
    local pick
    local follow=self.direct.followCart
    self.direct.followCart=false
    if picking then
      pick=self.cart.byKey[focus] or self.cart.picks[1]
      current = pick.row
    end
    if not picking then
      -- Follow the same base item across suffixes. Selling out must never
      -- arm the item that slid into its old position in the table.
      local group=focusItem and byItem[focusItem] or nil
      local cart=self.cart.qty>0 and self.cart or nil
      if follow and not (group and directOffer(group,cart)) then
        group=nil
        if cart then
          -- Move only among chosen, visible items. If a search hides every
          -- remaining choice, wait for the player to select or clear it.
          for _,p in ipairs(cart.picks) do
            local g=byItem[p.row.item]
            if g and directOffer(g,cart) then group=g break end
          end
        else
          -- No cart: the next row of the list, in the order it is sorted.
          for _,g in ipairs(grouped) do
            if directOffer(g) then group=g break end
          end
        end
      elseif not focusItem or (not group and self.direct.phase=="closed") then
        group=current and byItem[current.item] or grouped[1]
      end
      -- A live list changes under the player: a bought-out row leaves it,
      -- a better deal arrives. With no cart and no row picked by hand, the
      -- button goes to the first buyable row when its own row has nothing
      -- left, or when the last click is three seconds old.
      if s.live and not cart and not self.direct.pending and picked~=self.direct.count then
        local acted=self.direct.acted
        if not (group and directOffer(group)) or not (acted and GetTime()-acted<3) then
          for _,g in ipairs(grouped) do
            if directOffer(g) then group=g break end
          end
        end
      end
      current=group and group.quote
      if current then focusItem=current.item end
    end
    focus = current and current.key
    self.showBatch:SetLabel(picking and "All gear" or "Cart only")
    self.showBatch:Select(picking)
    self.start:SetShown(not picking)
    self.reviewBatch:SetShown(picking)
    self.reviewBatch:SetLabel("Review "..self.cart.qty)
    self.queueQty:Refresh()
    self.queueAll:SetEnabled(target~=nil and self.capacity>0,"All eligible copies are already targeted.")
    summaryBox()
    if reuse and not picking and self.list.columns==cols then
      self:Track()
      self.list:Paint()
      self:QueueNote(list,book)
      return
    end
    self.salvager:Refresh()
    self.profit:Refresh()
    for _, d in ipairs({ self.kind, self.quality, self.sort }) do d:Refresh() end
    local use = picking and basket or cols
    if self.list.columns ~= use then self.list:SetColumns(use) end
    if picking then
      self.sort:SetEnabled(false, "Your cart is shown in the order you added the items.")
      self.sort.label:SetText("Cart order")
    else
      self.sort:SetEnabled(true)
      self.list:SetSort(A.columns[s.aucSort].key, s.aucDesc)
    end
    local rows = {}
    for _, entry in ipairs(picking and self.cart.picks or grouped) do
      local r = picking and entry.row or entry.quote
      local cells = {}
      if picking then
        cells = { "x"..entry.qty.."  "..r.cols[1], A.coin(entry.limit), A.coin(entry.cost), A.signed(entry.profit) }
      else
        for i, k in ipairs(indexes) do cells[i] = r.cols[k] end
        cells[1]=r.shortName or r.cols[1]
        -- A live row not opened yet has one known price: show how many are listed.
        cells[2]=(book.live and not entry.priced) and tostring(entry.listed) or entry.qty.." / "..entry.listed
        cells[6]=A.signed(entry.priced and entry.total)
      end
      rows[#rows + 1] = { key = r.key, item = r.item, link = r.link, quote = r, cols = cells, tip = r.tip, variant = r.variant,
        rolls=entry.rolls, listed=entry.listed, qty=entry.qty, pick = picking and entry or nil }
    end
    if #rows == 0 then
      local empty = { icon = ICON }
      if book.live and #book.rows == 0 then
        local reading = A.live.pass or not A.live.ended
        empty.title = reading and "Reading the auction house" or "No deals right now"
        empty.text = A.live.unpriced and "Material prices are needed first. Click Materials."
          or reading and "Gear worth disenchanting appears here as the list comes in."
          or "Nothing listed disenchants for more than it costs. The list is read again every two minutes."
      elseif #book.rows == 0 then
        empty.title, empty.text = "Scan the auction house", "Use Scan AH for gear and materials, or Gear only to update minimum prices."
      elseif book.missing == #book.rows and not s.aucAll then
        empty.title, empty.text = "Material prices needed", "Scan Materials to value the gear, or uncheck Profitable only to inspect it now."
      else
        empty.title, empty.text = "No matching gear", "Try another level or quality, or include items with losses and missing prices."
        empty.button = "Show all gear"
        empty.onClick = function()
          s.aucKind, s.aucQuality, s.aucRange, s.aucAll = nil, nil, nil, true
          s.aucCap,s.aucMin,s.aucRoi=nil,nil,nil
          self.resetting=true
          for _,box in ipairs({self.low,self.high,self.cap,self.margin,self.roi}) do box:SetText("") end
          self.resetting=nil
          term = ""
          self.find:SetText("")
          render(true)
        end
      end
      rows[1] = { empty = empty, left = empty.title }
    end
    self.list:SetRows(rows)
    if follow and focus then
      for i,row in ipairs(rows) do
        if row.key==focus then
          local at=self.list:GetOffset()
          if i<=at or i>at+self.list:Visible() then self.list:SetOffset(i-1) end
          break
        end
      end
    end
    self.pane:Fill(current, pick)
    self:Track()
    self:QueueNote(list,book)
  end
  -- Keep payment totals in the first line. The second line can explain
  -- a stalled search even on a client that hides disabled-button tips.
  function f:BuyStatus()
    local q=self.direct
    local note=self.marketNote
    if q.phase=="stopped" or q.phase=="blocked" or q.phase=="uncertain" then
      note=RED..q.message.."|r"
    elseif self.passedNote and q.phase~="idle" then
      note=GOLD..self.passedNote.."|r"
    elseif self.peek:IsShown() and (self.peek.phase=="stopped" or self.peek.phase=="blocked") then
      note=GOLD..self.peek.message.."|r"
    end
    self.note:SetText(UI.show(note))
  end
  function f:QueueNote(list,book)
    local b=self.cart:Totals()
    local note=self.batch.available.." eligible"
    if self.cart.done>0 then
      note="Paid "..A.coin(self.cart.paid).."   ·   Left "..A.coin(self.cart.cost)
    elseif next(self.cart.skip) or next(self.cart.skipKey) then
      note=note.."   ·   Fill skips removed items"
    elseif self.direct.count>0 then
      note="Bought "..self.direct.count.." for "..A.coin(self.direct.paid).."   ·   "..note
    elseif self.w>=660 then
      note=note.."   ·   "..book.cut.."% AH cut"
    end
    if self.cart.dropped>0 then note=GOLD..self.cart.dropped.." removed by price or supply|r   ·   "..note end
    if b.stations and (self.w>=650 or self.cart.done==0 or not b.station) then
      local cost = b.station and (" "..A.coin(b.station)) or " · profit before setup"
      note = note .. GOLD .. "   ·   "..b.stations..(b.stations==1 and " Salvager" or " Salvagers")..cost.."|r"
    end
    if self.batch.old and not s.live then note = note .. GOLD .. "   ·   Older prices|r" end
    if self.batch.skipped > 0 and not s.live then note = note .. "   ·   " .. self.batch.skipped .. " unverified" end
    if book.missing > 0 then note = note .. "   ·   " .. book.missing .. " unpriced" end
    self.marketNote=note
    self:BuyStatus()
    self.hint:SetText(string.format("%.1fs / cast", (N.deCast()) + (N.state("Enchanting").ctx.opts.gap or 0)))
    self:Tick(scan())
  end
  return f
end
