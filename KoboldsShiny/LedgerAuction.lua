-- Buy-to-disenchant view of the current auction house. No purchase or cast is performed here.
local NS, UI = KoboldsShinyNS, KoboldsShinyUI
if not NS or not UI then return end
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local GOLD, DIM, GREEN, RED = "|cffffd778", "|cffc2ae93", "|cff78e790", "|cffff8981"
local COLOR = { [2] = "|cff55ef32", [3] = "|cff549fff", [4] = "|cffc070ff" }
local QUALITY = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }
local ICON = "Interface\\Icons\\INV_Enchant_Disenchant"
local settings = NS.settings
local variants = KoboldsShinyVariants
local focus, search, status = nil, "", ""
local cache, selected
local columns = {
  { key = "name", title = "Gear", min = 118, flex = 1, sortable = true, tip = { "Gear", "Crafted and dropped gear with a buyout and a known disenchant band. Verify the particular item can be disenchanted." } },
  { key = "ilvl", title = "iLvl", width = 40, align = "RIGHT", sortable = true, drop = 5 },
  { key = "buyout", title = "Buyout", width = 76, align = "RIGHT", sortable = true, tip = { "Buyout", "Lowest price per item in this auction house. A gear browse gives only the minimum." } },
  { key = "value", title = "DE value", width = 89, align = "RIGHT", sortable = true, drop = 4, tip = { "Expected value", "Material proceeds after the auction cut. A missing price makes the estimate unknown." } },
  { key = "profit", title = "Profit each", width = 88, align = "RIGHT", sortable = true, tip = { "Profit per item", "Expected net proceeds minus the lowest buyout. Excludes lost deposits and the cost of relisting." } },
  { key = "roi", title = "ROI", width = 50, align = "RIGHT", sortable = true, drop = 2, tip = { "Return", "Expected profit as a percentage of the lowest buyout." } },
  { key = "qty", title = "Buy / All", width = 71, align = "RIGHT", sortable = true, tip = { "Profitable quantity", "Eligible copies within the limits / all copies listed in the scan. Minimum prices alone do not count." } },
  { key = "total", title = "Total profit", width = 95, align = "RIGHT", sortable = true, drop = 1, tip = { "Total profit", "Adds up the expected profit at each profitable price tier. Click to rank by the total instead." } },
  { key = "ph", title = "Profit/hr", width = 96, align = "RIGHT", sortable = true, drop = 3.5, tip = { "Profit per hour", "At the lowest buyout, using your disenchant cast and gap. Excludes shopping, mailing and selling time. The Inspector also prices the profitable batch." } },
}
local A = { columns = columns }
NS.auction = A

local function coin(v)
  if not v then return DIM .. "?|r" end
  local n = floor(math.abs(v) + 0.5)
  if n < 10000 then return NS.money(n) end
  return NS.money(n) .. " " .. (n % 100) .. UI.MARK.c
end

local function signed(v)
  if not v then return DIM .. "-|r" end
  if v == 0 then return DIM .. coin(0) .. "|r" end
  return (v < 0 and RED .. "-" or GREEN .. "+") .. coin(v) .. "|r"
end

A.coin, A.signed = coin, signed

local function ageText(days)
  if days == 0 then return "Today" end
  if days == 1 then return "Yesterday" end
  return days and (days .. " days ago") or "Saved prices"
end

-- Walk the actual tiers. A minimum from a browse is never multiplied by the listed quantity.
local function quote(id, L, ctx, scenario, isMin, today, variant, roll)
  local value, known, d = NS.deValue(id, ctx, scenario)
  if not d then return end
  local o = d.o
  local r = { item = id, name = NS.itemName(id), auction = true, ilvl = o.ilvl, kind = o.kind,
    quality = o.quality, detail = d, buyout = L.tiers[1][1], tiers = L.tiers, listed = L.total,
    minimum = isMin, cut = ctx.opts.cut, day = L.day, age = today and max(0, today - L.day) or nil }
  r.variant, r.link = variant, roll and roll.link
  r.query = roll and tonumber(roll.query) or nil
  r.key = variant and (id .. ":" .. variant) or id
  if variant then r.name = variants.label(id, variant, roll) end
  if roll and roll.name then r.searchName = roll.name
  elseif variant and tonumber(variant) and KoboldsShinyGearData.names[tonumber(variant)] then r.searchName = r.name end
  r.unnamed = variant ~= nil and not r.searchName
  local words = { r.name, tostring(id), r.kind, QUALITY[r.quality], variant or "" }
  for _, line in ipairs(d.lines) do
    words[#words + 1] = NS.itemName(line.item)
    words[#words + 1] = tostring(line.item)
    local m = ctx.ladder(line.item)
    if m and m.day and today then r.oldest = max(r.oldest or 0, today - m.day) end
  end
  r.words = string.lower(table.concat(words, " "))
  if not known then return r end
  -- Cancel tiny floating point residue at exact whole copper, without rounding a fractional valuation.
  if math.abs(value - floor(value + 0.5)) < 1e-7 then value = floor(value + 0.5) end
  r.value, r.maxBuy = value, max(0, ceil(value) - 1)
  r.profit = value - r.buyout
  r.cast, r.measured = NS.deCast()
  r.gap = ctx.opts.gap or 0
  local seconds = r.cast + r.gap
  if seconds > 0 then r.ph = r.profit * 3600 / seconds end
  r.roi = r.profit * 100 / r.buyout
  if not isMin then
    local qty, spent = 0, 0
    for _, tier in ipairs(L.tiers) do
      if tier[1] > r.maxBuy then break end
      qty, spent = qty + tier[2], spent + tier[1] * tier[2]
    end
    r.qty, r.total = qty, qty * value - spent
    if qty > 0 and seconds > 0 then r.batchRate = r.total * 3600 / (qty * seconds) end
  end
  return r
end

-- Price just the Buy screen's offers, without walking or replacing the whole scan.
function A.buyQuote(reading)
  if not (reading and reading.lines[1] and NS.deCanPrice(reading.item)) then return end
  local day = floor((time() - NS.DAY_ZERO) / 86400)
  local L = { day = day, tiers = reading.lines, total = reading.listed }
  return quote(reading.item, L, NS.state("Enchanting").ctx,
    { salvager = settings().deSalvager == true }, not reading.full, day, reading.variant, reading.roll)
end

-- A verified live buyout changes prices for one piece of gear, never the
-- material inputs used by other gear. Carry this hint across consecutive
-- receipts only while the complete pricing context matches. Any scan,
-- settings change, outcome update or unrelated price edit drops the hint.
local changedItems,changedSig
function A.gearChanged(id)
  local before=cache and NS.state("Enchanting").sig
  NS.bump()
  if before and (before==cache.sig or before==changedSig) then
    changedItems=changedItems or {}
    changedItems[id]=true
    changedSig=NS.state("Enchanting").sig
  else
    changedItems,changedSig=nil,nil
  end
end

local function quotes()
  local st, S = NS.state("Enchanting"), settings()
  local items = NS.realmItems()
  local log, info = NS.deAuctionRevision()
  local boosted = S.deSalvager == true
  local today = time and floor((time() - NS.DAY_ZERO) / 86400)
  local same=cache and cache.items==items and cache.boosted==boosted and cache.day==today
    and cache.log==log and cache.info==info
  if same and cache.sig==st.sig and not cache.pending then return cache end
  local changed=same and changedSig==st.sig and changedItems
  changedItems,changedSig=nil,nil
  local house = KoboldsShinyHouse and KoboldsShinyHouse.peek(KoboldsShinyDB.realms)
  local minima = house and house.deMin or {}
  local book = { items = items, sig = st.sig, log = log, day=today, boosted = boosted, rows = {}, byKey = {},
    cut = st.ctx.opts.cut, profitable = 0, missing = 0, minimum = 0 }
  local scenario = { salvager = boosted }
  local function include(r)
    if not r then return end
    book.rows[#book.rows + 1] = r
    book.byKey[r.key]=r
    if not r.value then book.missing = book.missing + 1 end
    if r.profit and r.profit > 0 then book.profitable = book.profitable + 1 end
    if r.minimum then book.minimum = book.minimum + 1 end
  end
  local function add(id, text, key, roll)
    local L = NS.E.parseLadder(text)
    if not L or not L.tiers[1] or L.tiers[1][1] <= 0 then return end
    local browse = (roll and roll.minimum) or (not roll and minima[id]) or (#L.tiers == 1 and L.tiers[1][2] < L.total)
    include(quote(id, L, st.ctx, scenario, browse, today, key, roll))
  end
  local function readItem(id,text)
    if type(id) == "number" and type(text) == "string" and text:find(":", 1, true) then
      local shape, pending = NS.deGearInfo(id)
      if pending then
        book.pending=book.pending or {}
        book.pending[id]=true
      end
      if shape then
        local rolls = variants and variants.marketPrices(house, id)
        if rolls then
          for key, roll in pairs(rolls) do add(id, roll.price, key, roll) end
        else
          add(id, text, variants and variants.random(id) and "?" or nil)
        end
      end
    end
  end
  if changed then
    for id in pairs(cache.pending or {}) do changed[id]=true end
    for _,r in ipairs(cache.rows) do if not changed[r.item] then include(r) end end
    for id in pairs(changed) do readItem(id,items[id]) end
  else
    for id,text in pairs(items) do readItem(id,text) end
  end
  book.log, book.info = NS.deAuctionRevision()
  cache = book
  return book
end

function A.active() return settings().deSource ~= "craft" end
function A.status() return status end
function A.selected(row)
  if row.rolls then return selected and selected.item==row.item end
  return row.auction and row.key == focus
end
function A.sort(k)
  local S = settings()
  if k == (S.aucSort or 5) then S.aucDesc = S.aucDesc == false
  else S.aucDesc = k ~= 1 and k ~= 3 end
  S.aucSort = k
  focus = nil  -- start with the new leader in both the list and Inspector
  NS.resetScroll()
  NS.refresh()
end

local combined
local function choose(r)
  if IsShiftKeyDown and IsShiftKeyDown() then NS.linkRow(r) return end
  local S,pg=settings(),NS.pageOf("disenchant")
  local m=pg and pg.market
  local log,info=NS.deAuctionRevision()
  local group=m and m.groups and m.groups[r.item]
  focus,S.detailOff=r.key,nil
  -- Repainting the old and new highlights must not sort thousands of
  -- unchanged offers. A new book or a folded pane needs the normal refresh.
  if m and pg.active and A.active() and pg.split.rightW>0 and m.book and m.book==cache
      and m.version==NS.version() and m.book.log==log and m.book.info==info
      and (S.aucSplit or group) then
    selected=S.aucSplit and r or combined(group)
    focus=S.aucSplit and r.key or group.key
    m.inspected=selected
    m.pane:Fill(selected)
    pg.table:Paint()
    return
  end
  NS.refresh()
end

local function dress(r)
  -- r.live: read from the auction house a moment ago (LedgerLive.lua), so its lowest price is a real one.
  local tag = (r.minimum and not r.live) and (GOLD .. "~|r") or ""
  if r.variant then
    local base = NS.itemName(r.item)
    r.base = base
    local suffix = r.name:sub(1, #base) == base and r.name:sub(#base + 1):match("^%s*(.+)$")
    r.shortName = COLOR[r.quality] .. base .. "|r"
    r.rollText = suffix or r.name
  end
  r.cols = { COLOR[r.quality] .. r.name .. "|r", tostring(r.ilvl), tag .. coin(r.buyout), coin(r.value),
    signed(r.profit), r.roi and string.format("%.0f%%", r.roi) or "-", r.qty and tostring(r.qty) or "-", signed(r.total), signed(r.ph) }
  r.tip = { r.name, QUALITY[r.quality] .. " " .. r.kind .. "  ·  Item level " .. r.ilvl .. "  ·  " .. (r.live and "Listed now" or ageText(r.age)),
    r.value and ("Expected profit each " .. signed(r.profit) .. "    Max buyout " .. coin(r.maxBuy)) or "Scan disenchant materials to price every outcome.",
    r.minimum and (r.live and "Lowest price shown. Buy 1 reads every copy's price." or "Minimum only. Scan AH to price multiple copies.")
      or ("Buyouts recorded for " .. r.listed .. " listed."),
    "Click to inspect. Right-click for item actions. Shift-click to link." }
  r.menu = true
  r.action = function() choose(r) end
  return r
end

-- A live answer may be the first one carrying the name for a browse key.
-- Keep the scan's price limits on a separate copy for the open review.
function A.namedRoll(row, key, name, link)
  local copy = {}
  for k,v in pairs(row) do copy[k]=v end
  copy.variant,copy.name,copy.searchName,copy.link = key,name,name,link
  copy.unnamed,copy.key = false, row.item..":"..key
  return dress(copy)
end

-- Keep all three denominations even with a wider client font. Reused
-- cells return to the player's normal font before the next measurement.
local function fitCoins(fs, text)
  UI.cellFont(fs)
  UI.fitMoney(fs,text)
end

-- A two-line item cell leaves room for the suffix or exact auction ID.
function A.itemLine(t, b, row, title, hint, extra)
  if not title or not row.cols then
    if rawget(b, "gearHint") then b.gearHint:Hide() end
    return
  end
  if not rawget(b, "gearHint") then
    b.gearHint = UI.singleLine(b, "GameFontHighlightSmall")
    b.gearHint:SetTextColor(0.86, 0.72, 0.52)
  end
  local x = max(30, t.xs[1] + 5)
  local w = t.ws[1] + t.xs[1] - x
  local size = min(27, t.rowH - 6)
  UI.box(b.icon, b, 3, floor((t.rowH - size) / 2), size, size)
  UI.box(b.cells[1], b, x, 0, w, floor(t.rowH / 2))
  b.cells[1]:SetText(title)
  UI.box(b.gearHint, b, x, floor(t.rowH / 2), w, floor(t.rowH / 2))
  b.gearHint:SetText(extra and hint .. "  ·  " .. extra or hint)
  b.gearHint:Show()
  if extra and b.gearHint.IsTruncated and b.gearHint:IsTruncated() then b.gearHint:SetText(hint) end
  for i=2,#t.columns do
    if t.shown[i] then fitCoins(b.cells[i],row.cols[i]) end
  end
end

function A.compactLine(t,b,row)
  if not row.cols then return end
  for i=2,#t.columns do
    if t.shown[i] then fitCoins(b.cells[i],row.cols[i]) end
  end
end

function A.gearLine(t, b, row)
  local r = row.quote or row
  if not r.auction or not row.cols then return A.itemLine(t,b,row) end
  local extra = row.pick and ("x" .. row.pick.qty) or r.minimum and "min only"
    or (r.qty and (r.qty > 0 and ("x" .. r.qty) or "loss") or "unpriced")
  A.itemLine(t,b,row,r.shortName or r.cols[1],r.rollText or ("iLvl " .. r.ilvl),extra)
end

-- Only the display is pooled. The cheapest matching roll supplies the link
-- and inspector. Never pass pooled quantities to an exact auction search.
function A.groups(list,book,s)
  local all,byID,out = {},{},{}
  for _,r in ipairs(book.rows) do all[r.item]=(all[r.item] or 0)+r.listed end
  for _,r in ipairs(list) do
    local g = byID[r.item]
    if not g then
      g={quote=r,listed=all[r.item],qty=0,total=0,rolls={},item=r.item,name=r.base or r.name}
      byID[r.item]=g
      out[#out+1]=g
    end
    if r.buyout<g.quote.buyout or (r.buyout==g.quote.buyout and tostring(r.key)<tostring(g.quote.key)) then g.quote=r end
    g.rolls[#g.rolls+1]=r
    if r.qty~=nil and not r.unnamed then g.priced=true end
    if r.qty and r.qty>0 and not (r.minimum or r.unnamed or r.variant=="?") then
      g.qty=g.qty+r.qty
      g.total=g.total+r.total
    end
  end
  local key=(A.columns[s.aucSort] or A.columns[5]).key
  table.sort(out,function(a,b)
    local x,y=a[key] or a.quote[key],b[key] or b.quote[key]
    if x==y then return a.item<b.item end
    if not x or not y then return y==nil end
    if s.aucDesc~=false then return x>y end
    return x<y
  end)
  return out,byID
end

local function reset(pg, showAll)
  local S = settings()
  S.aucAll, S.aucQuality, S.aucKind, S.aucRoi, S.aucMin = showAll, nil, nil, nil, nil
  S.aucRange,S.aucCap=nil,nil
  focus,search=nil,""
  if pg and pg.market then
    local m=pg.market
    m.resetting=true
    m.find:SetText("")
    for _,box in ipairs({m.low,m.high,m.cap,m.margin,m.roi}) do box:SetText("") end
    m.resetting=false
  end
  NS.resetScroll()
  NS.refresh()
end

-- The AH page and full window share quotes, not selection, sort order or filters.
-- Constrain the whole price ladder, including any later live quantity edits.
-- Cached quotes are also used by the standalone window, so keep them intact.
-- Keep an immutable copy of the limits on a picked quote. Live material
-- prices can change before a click, so apply these limits again at purchase.
function A.priceLimit(r,limits)
  if not limits then return r.maxBuy end
  local cap=min(r.maxBuy,limits.cap or math.huge,floor(r.value-(limits.profit or 0)))
  if limits.roi then cap=min(cap,floor(r.value*100/(100+limits.roi)+1e-7)) end
  return cap
end

-- A sale reuses all unrelated rows. Reuse their formatted limits too.
-- Weak keys release these copies on the next full scan.
local filtered=setmetatable({},{__mode="k"})
function A.constrained(r,S)
  if not r.value or not (S.aucCap or S.aucMin or S.aucRoi) then return r.cols and r or dress(r) end
  local copy=filtered[r]
  if copy and copy.limits.cap==S.aucCap and copy.limits.profit==S.aucMin
      and copy.limits.roi==S.aucRoi then return copy end
  copy={}
  filtered[r]=copy
  for k,v in pairs(r) do copy[k]=v end
  copy.limits={cap=S.aucCap,profit=S.aucMin,roi=S.aucRoi}
  copy.maxBuy=A.priceLimit(r,copy.limits)
  if r.qty then
    copy.qty,copy.total=0,0
    for _,t in ipairs(r.tiers) do
      if t[1]>copy.maxBuy then break end
      copy.qty=copy.qty+t[2]
      copy.total=copy.total+t[2]*(r.value-t[1])
    end
  end
  copy.batchRate=copy.qty and copy.qty>0 and copy.total*3600/(copy.qty*(copy.cast+copy.gap)) or nil
  return dress(copy)
end

-- S.live (the auction house list only): the rows come from what the auction
-- house lists now (LedgerLive.lua), not from the saved scans.
function A.marketRows(S, searchText, key, grouped)
  local book, list, current = (S.live and A.live and A.live.book()) or quotes(), {}, nil
  local term = string.lower(searchText or ""):match("^%s*(.-)%s*$")
  for _, r in ipairs(book.rows) do
    if (S.aucAll or (r.profit and r.profit > 0))
      and (not S.aucCap or r.buyout <= S.aucCap)
      and (not S.aucRange or (r.ilvl >= S.aucRange[1] and r.ilvl <= S.aucRange[2]))
      and (not S.aucKind or S.aucKind == r.kind) and (not S.aucQuality or S.aucQuality == r.quality)
      and (not S.aucRoi or (r.roi and r.roi >= S.aucRoi)) and (not S.aucMin or (r.profit and r.profit >= S.aucMin))
      and (term == "" or r.words:find(term, 1, true)) then
      list[#list + 1] = A.constrained(r,S)
      if key == r.key then current = list[#list] end
    end
  end
  if grouped then return list,book,current end
  local by, desc = (columns[S.aucSort] or columns[5]).key, S.aucDesc ~= false
  table.sort(list, function(a, b)
    local x, y = a[by], b[by]
    if x == y then
      if a.item == b.item then return tostring(a.key) < tostring(b.key) end
      return a.item < b.item
    end
    if x == nil or y == nil then return y == nil end
    if desc then return x > y end
    return x < y
  end)
  return list, book, current or list[1]
end

function A.rows(pg)
  local S = settings()
  local list, book, current = A.marketRows(S, search, focus)
  selected = current
  if pg and pg.market then pg.market.book=book end
  if selected and S.aucSplit then focus = selected.key end
  status = string.format("%d shown   ·   %d profitable of %d   ·   %d%% AH cut", #list, book.profitable, #book.rows, book.cut)
  if book.missing > 0 then status = status .. "   ·   " .. book.missing .. " unpriced" end
  if book.minimum > 0 then status = status .. "   ·   ~ minimum only" end
  if #list == 0 then
    local empty
    if #book.rows == 0 then
      empty = { title = "Scan gear and materials", text = "Open the auction house and scan for weapons, armor and disenchant materials. Your last scan stays available here.",
        button = "Scan AH", onClick = function() NS.scanButton("quick") end }
    elseif book.missing == #book.rows and not S.aucAll then
      empty = { title = "Material prices needed", text = "Gear buyouts are available. Scan the materials to calculate expected profit after the auction cut.",
        button = "Scan disenchant materials", onClick = function() NS.scanButton("de") end }
    else
      empty = { title = "No gear matches", text = "Try all gear to see losses and items with missing material prices.",
        button = "Show all gear", onClick = function() reset(pg, true) end }
    end
    empty.icon = ICON
    return { { empty = empty, left = empty.title } }, "Disenchant"
  end
  return list, "Disenchant"
end

-- Build the merged price ladder only for the item being inspected.
-- A Shopping order still uses the original suffix and price of each pick.
combined=function(g)
  if #g.rolls==1 and (not g.quote.variant or g.quote.unnamed or g.quote.minimum) then return g.quote end
  local r,prices={},{}
  for key,v in pairs(g.quote) do r[key]=v end
  for _,roll in ipairs(g.rolls) do
    if not roll.minimum and not roll.unnamed and roll.variant~="?" then
      for _,tier in ipairs(roll.tiers) do prices[tier[1]]=(prices[tier[1]] or 0)+tier[2] end
    end
  end
  r.tiers={}
  for p,n in pairs(prices) do r.tiers[#r.tiers+1]={p,n} end
  table.sort(r.tiers,function(a,b) return a[1]<b[1] end)
  r.name,r.variant,r.unnamed,r.link,r.searchName=g.name,nil,nil,nil,nil
  r.key,r.rolls,r.listed,r.minimum=g.item,g.rolls,g.listed,#r.tiers==0
  r.qty,r.total=g.priced and g.qty or nil,g.priced and g.total or nil
  r.batchRate=r.qty and r.qty>0 and r.total*3600/(r.qty*(r.cast+r.gap)) or nil
  return r
end

function A.view(pg,rows)
  local m,S=pg.market,settings()
  m.version,m.groups=NS.version(),nil
  if m.book and m.cart then m.cart:Sync(m.book,S) end
  m.offers=rows[1] and rows[1].auction and rows or {}
  if #m.offers==0 then return rows end
  if S.aucSplit then
    local out={}
    for i,r in ipairs(rows) do
      local cols={unpack(r.cols)}
      cols[7]=(not (r.minimum or r.unnamed or r.variant=="?") and r.qty or 0).." / "..r.listed
      out[i]={auction=true, item=r.item, key=r.key, cols=cols, link=r.link, menu=true,
        quote=r,exact=true,qty=not (r.minimum or r.unnamed or r.variant=="?") and r.qty or 0,
        searchName=r.searchName, tip=r.tip, action=r.action, variant=r.variant}
    end
    return out
  end
  local groups
  groups,m.groups=A.groups(rows,m.book,S)
  local active
  for _,g in ipairs(groups) do
    local r=g.quote
    g.key,g.auction,g.menu,g.action,g.link=r.key,true,true,r.action,r.link
    g.cols={unpack(r.cols)}
    g.cols[1]=r.shortName or r.cols[1]
    g.cols[7]=g.qty.." / "..g.listed
    g.cols[8]=signed(g.priced and g.total)
    g.tip={g.name,g.qty.." eligible of "..g.listed.." listed", "Select to see the price tiers and materials."}
    if focus and selected and selected.item==g.item then active=g end
  end
  active=active or groups[1]
  selected,focus=combined(active),active.key
  status=string.format("%d gear types   ·   %d%% AH cut",#groups,m.book.cut)
  if m.book.minimum>0 then status=status.."   ·   ~ minimum only" end
  if m.book.missing>0 then status=status.."   ·   "..m.book.missing.." unpriced" end
  return groups
end

-- Inspector. The chance, count and net unit price stay on the same line as each material.
local paneColumns = {
  { key = "name", flex = 1, min = 74 },
  { key = "chance", width = 41, align = "RIGHT", fixed = true },
  { key = "count", width = 34, align = "RIGHT", fixed = true },
  { key = "price", width = 94, align = "RIGHT" },
}
local function details(r, n, large, pick)
  if not r then return {} end
  local out = {}
  local function row(a, b, c, d, item)
    out[#out + 1] = { cols = { a, b or "", c or "", d or "" }, item = item }
    return out[#out]
  end
  local function note(text) out[#out + 1] = { left = text, wide = true } end
  local function metric(label, text)
    out[#out + 1] = { left = label, price = text, right = text }
    return out[#out]
  end
  if pick then
    metric(GOLD .. "Queue limit|r", coin(pick.limit)).tip = { "Queue limit", "The highest price selected for this gear. Break-even limit " .. coin(r.maxBuy) }
    metric("Buy " .. pick.qty .. " for", coin(pick.cost))
    metric("Profit for " .. pick.qty, signed(pick.profit))
  elseif not large then
    metric("Max buyout", GOLD .. coin(r.maxBuy) .. "|r").tip = { "Maximum buyout", "Highest profitable price within the current limits." }
    row("Profitable", r.qty and tostring(r.qty) or "-", "", signed(r.total)).tip = { "Profitable copies", "Quantity and total profit across buyouts below break-even." }
  end
  if r.minimum then note(GOLD .. "Minimum only. Scan AH for quantities.|r") end
  if r.variant == "?" then note(GOLD .. "Suffix unavailable. Scan AH for fresh rolls.|r") end
  if r.age and r.age > 0 then note(GOLD .. "Gear price from " .. string.lower(ageText(r.age)) .. ". Check the live buyout.|r") end
  if r.oldest and r.oldest > 0 then note(GOLD .. "Oldest material price is " .. r.oldest .. " days old.|r") end
  local o = r.detail.o
  if large then
    metric(GOLD .. "Disenchant results|r", o.boosted and "Salvager" or (o.est and "Estimated" or "Measured"))
  end
  row(GOLD .. "Material|r", DIM .. "Odds|r", DIM .. "Qty|r", DIM .. "Net each|r").band = true
  local gross = 0
  for _, l in ipairs(r.detail.lines) do
    local count = l.min == l.max and tostring(l.min) or (l.min .. "-" .. l.max)
    local x = row(NS.itemText(l.item), string.format("%.0f%%", l.chance * 100), count, coin(l.each), l.item)
    x.drop = l
    x.tip = { NS.itemName(l.item), string.format("%.1f%% chance, %.2f on average when it drops.", l.chance * 100, l.avg),
      l.each and ((l.how == "AH" and "After AH cut " or "Vendor value ") .. coin(l.each) .. " each. Expected contribution " .. coin(l.value)) or "No usable price. Scan disenchant materials." }
    if l.each then gross = gross + l.chance * l.avg * (l.how == "AH" and l.ahp or l.each) end
  end
  if r.value then
    metric("Expected materials", coin(gross))
    metric("Auction cut (" .. r.cut .. "%)", "-" .. coin(gross - r.value))
    metric("Net disenchant value", coin(r.value))
    metric("Lowest buyout", "-" .. coin(r.buyout))
    metric(GOLD .. "Expected profit each|r", signed(r.profit)).band = true
    if r.ph then
      local rate = metric("Profit/hr at lowest", signed(r.ph))
      rate.ph = r.ph
      rate.tip = { "Profit per hour at the lowest buyout",
        string.format("%.2fs per disenchant (%s) + %.2fs between casts.", r.cast, r.measured and "measured" or "estimated", r.gap),
        "Casting time only. The listed supply may run out sooner." }
      if r.batchRate then
        metric("Profitable batch/hr", signed(r.batchRate)).tip = { "Rate across all profitable copies",
          string.format("%d casts at the prices below, %.1fs including gaps.", r.qty, r.qty * (r.cast + r.gap)),
          "This rate uses the total profit and time for the available batch." }
      end
    end
  else
    note(GOLD .. "Scan materials to price all outcomes.|r")
  end
  local source = o.boosted and "Salvager · +0.5 dust or essence on average"
    or (o.fixed and "Ironfeather Leggings · one Nexus Crystal")
    or (not o.est and ("From " .. o.n .. " logged disenchants in this band"))
    or (o.lines[1].item == 20725 and "Estimate · one Nexus Crystal per piece")
    or "Estimated yields · actual drops vary"
  note(DIM .. source .. "|r")
  if not r.minimum then
    if large then
      metric(GOLD .. "Buyout prices|r", r.listed .. " listed")
      local head = row("Each", "Qty", "Profit each", "Subtotal")
      head.band, head.tierHead = true, true
    else
      row(GOLD .. "Buyout prices|r", DIM .. "Qty|r", "", DIM .. "Profit each|r").band = true
    end
    local cost, left, seen = 0, n, 0
    for _, tier in ipairs(r.tiers) do
      local p, count = tier[1], tier[2]
      local take = r.maxBuy and p <= r.maxBuy and min(left, count) or 0
      cost, left, seen = cost + p * take, left - take, seen + count
      local each = r.value and (r.value - p)
      local subtotal = each and count * each
      local x
      if large then
        x = row(coin(p), tostring(count), signed(each), signed(subtotal))
      else
        x = row(coin(p), tostring(count), take > 0 and (GOLD .. "+" .. take .. "|r") or "", signed(each))
      end
      x.tier, x.each, x.subtotal, x.hasSubtotal = true, each, subtotal, large
      x.tip = { coin(p) .. " each", "Cost for " .. count .. " at this price " .. coin(count * p), each and ("Profit at this tier " .. signed(count * each)) or "Missing material prices." }
    end
    if seen < r.listed then note(DIM .. "Only the first " .. seen .. " of " .. r.listed .. " have recorded prices.|r") end
    if left == 0 then metric("Cost for " .. n .. " selected", coin(cost)) end
  end
  return out
end

-- Price tiers need a wider third column than material quantities. Restore each reused
-- cell before drawing the next kind of row, including when scrolled in the middle.
local function dressDetail(t, b, x)
  if not rawget(b, "oddsBar") then
    b.oddsBar = UI.rule(b, 0.93, 0.70, 0.23, 1)
  end
  b.oddsBar:Hide()
  local name = b.cells[1]
  local wrap = x.drop and t.ws[1] < 138
  name:SetWordWrap(wrap and true or false)
  if wrap then
    name:SetFontObject("GameFontHighlightSmall")
    name.fontName = "GameFontHighlightSmall"
  else UI.cellFont(name) end
  name:SetHeight(wrap and t.rowH or 0)
  if not x.cols then
    b.cells[1]:ClearAllPoints()
    b.cells[1]:SetPoint("LEFT", t.xs[1], 0)
    return
  end
  local prices = x.tierHead or x.hasSubtotal
  local right = t.lineW - t.d.edge - 3
  local step = floor((right - 44) / 3)
  local pos = { 6, right - 2 * step - 40, right - 2 * step, right - step, right }
  for i = 1, 4 do
    local cell = b.cells[i]
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", prices and pos[i] or t.xs[i], 0)
    cell:SetWidth(prices and pos[i + 1] - pos[i] - 4 or t.ws[i])
    if i > 1 then fitCoins(cell, x.cols[i]) end
  end
  if x.drop and t.rowH >= 22 then
    local size = max(2, floor(t.ws[2] * x.drop.chance))
    b.oddsBar:ClearAllPoints()
    b.oddsBar:SetPoint("BOTTOMLEFT", t.xs[2] + t.ws[2] - size, 1)
    b.oddsBar:SetSize(size, 2)
    b.oddsBar:Show()
  end
end

function A.buildPane(host, review, market)
  local selected, quantity, batch, inCart = nil, 1, nil, nil
  local function cartRow(r)
    if market.groups then return market.groups[r.item] end
    return {item=r.item,key=r.key,quote=r,exact=true,qty=r.qty}
  end
  local p = CreateFrame("Frame", nil, host)
  p:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
  p.head = UI.rule(p, 0.19, 0.15, 0.108, 1)
  p.summary, p.metrics = UI.inspectorSummary(p)
  p.large = false
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(34, 34)
  p.icon:SetPoint("TOPLEFT", 8, -8)
  p.name, p.sub = UI.text(p, "section"), UI.text(p, "dim")
  for i, fs in ipairs({ p.name, p.sub }) do
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetPoint("TOPLEFT", 50, i == 1 and -9 or -28)
  end
  p.list = UI.table(p, paneColumns, { header = false, decorate = dressDetail, onClick = NS.rowClick, onEnter = NS.rowEnter, onLeave = NS.rowLeave,
    empty = { icon = ICON, title = "Choose a piece of gear", text = "Select a listing to inspect the materials, break-even price and buyouts." } })
  p.list:SetPoint("TOPLEFT", 3, -52)
  p.find = UI.button(p, "Find in AH", 88, function()
    if selected then NS.searchAH(selected.item, selected.searchName) end
  end, { "Find in AH", "Search for this item in the open auction house. Check its eligibility and price before buying." })
  p.find:SetPoint("BOTTOMLEFT", 5, 6)
  p.add = UI.button(p, "Add to list", 93, function()
    if not selected or selected.unnamed or quantity > (selected.qty or 0) then return end
    if selected.rolls then
      local plan=A.bestBatch(selected.rolls,quantity)
      local targets={}
      for i,pick in ipairs(plan.picks) do
        local r=pick.row
        targets[i]={n=pick.qty,limit=pick.limit,variant=r.variant,name=r.searchName}
      end
      local ok,err=NS.shopSetGear(selected.item,targets)
      NS.notice(ok and ("Shopping · "..plan.qty.." x "..selected.name) or err)
      return
    end
    local i, err = NS.shopAdd({ kind = "disenchant", id = selected.item, n = quantity, limit = batch and batch.limit or selected.maxBuy,
      variant = selected.variant, name = selected.searchName })
    NS.notice(i and ("Shopping · " .. quantity .. " x " .. selected.name) or err)
    NS.refresh()
  end, { "Add to Shopping", "Set the number to buy for disenchanting. Setting it again replaces this item's previous target. No purchase is made." })
  p.add:SetPoint("BOTTOMRIGHT", -5, 6)
  if review then
    p.add:SetLabel("+ List")
    p.review = UI.button(p, "Review", 90, function()
      if selected then review(selected, quantity) end
    end, { "Review buyouts", "Check the selected quantity against the live auctions. This button spends nothing." }, true)
    UI.primary(p.review)
  elseif market then
    p.toCart=UI.button(p,"Add to cart",96,function()
      if not selected or selected.unnamed or not selected.qty or selected.qty<1 then return end
      local box=p.step.box
      if box:HasFocus() or tonumber(box:GetText())~=quantity then box:GetScript("OnEnterPressed")(box) end
      market:EditCart(cartRow(selected),quantity)
    end,{"Set cart quantity","Set this gear to the chosen number of copies. Use Shopping for a separate shopping list."},true)
    UI.primary(p.toCart)
  end
  p.step = UI.stepper(p, { min = 1, max = function() return max(1, batch and batch.qty or selected and selected.qty or 1) end, w = 38,
    tip = review and "Number of copies for Review or Shopping." or "Number of copies for the cart or Shopping." }, function() return quantity end, function(n)
      quantity = n
      p:Fill(selected, batch)
    end)
  p.step:SetPoint("RIGHT", review and p.review or market and p.toCart or p.add, "LEFT", -5, 0)
  function p:Layout(w, h)
    self:SetSize(w, h)
    local big = self.large and w >= 382 and h >= 400
    self.expanded = big
    local top, pad, btn = big and 101 or 52, big and 6 or 3, big and 24 or 22
    UI.box(self.head, self, 1, 1, w - 2, big and 48 or 47)
    UI.box(self.icon, self, pad + 3, 7, 34, 34)
    local tx = big and 51 or 49
    self.name:SetFontObject(big and "GameFontNormalLarge" or "GameFontNormal")
    UI.box(self.name, self, tx, 5, w - tx - 10, 21)
    UI.box(self.sub, self, tx, 26, w - tx - 10, 16)
    self.sub:SetTextColor(0.86, 0.73, 0.55)
    if big then self.summary:Layout(pad, 52, w - pad * 2) end
    UI.box(self.list, self, pad, top)
    self.list:SetRowSize(nil)
    self.list:Layout(w - pad * 2, max(40, h - top - btn - 15))
    local y = h - btn - 7
    if review then
      local orderW = min(110, w - 238)
      UI.box(self.find, self, pad, y, 78, btn)
      UI.box(self.add, self, pad + 82, y, 51, btn)
      UI.box(self.review, self, w - pad - orderW, y, orderW, btn)
    elseif market then
      local narrow=w<356
      local findW,shopW=narrow and 48 or 78,narrow and 53 or 72
      local cartW=narrow and 85 or min(122,w-266)
      self.find:SetLabel(narrow and "Find" or "Find in AH")
      self.add:SetLabel(narrow and "+ List" or "Shopping")
      UI.box(self.find,self,pad,y,findW,btn)
      UI.box(self.add,self,pad+findW+5,y,shopW,btn)
      UI.box(self.toCart,self,w-pad-cartW,y,cartW,btn)
    end
  end
  function p:Fill(r, pick)
    local n=market and r and market.cart:Count(cartRow(r)) or 0
    if (selected and selected.key) ~= (r and r.key) or (batch and batch.qty) ~= (pick and pick.qty) or n~=inCart then
      inCart=n
      quantity = pick and pick.qty or max(1,n)
      self.list:SetOffset(0)
    end
    selected, batch = r, pick
    quantity = min(quantity, max(1, r and r.qty or 1))
    self.shownVariant = r and r.variant or nil
    self.shownID, self.rows = r and r.item or false, details(r, quantity, self.expanded, pick)
    if self.expanded and r then
      self.summary:Show()
      local a, b, c = self.metrics[1], self.metrics[2], self.metrics[3]
      a:Set(a.cw, UI.INSPECTOR_METRICS_H, "Max buyout", coin(r.maxBuy), { "Max buyout", "Highest profitable price after the auction cut, subject to your limits." })
      b:Set(b.cw, UI.INSPECTOR_METRICS_H, "Profitable qty", r.qty or "-", { "Profitable quantity", "Priced copies that meet your limits and make a profit at scanned prices." })
      c:Set(c.cw, UI.INSPECTOR_METRICS_H, "Total profit", signed(r.total), { "Total profit", "Sum across all profitable tiers at their actual prices." })
    else self.summary:Hide() end
    if review and r and r.rollText then
      self.name:SetText(r.shortName)
      self.sub:SetText(GOLD .. r.rollText .. "|r  ·  iLvl " .. r.ilvl .. "  ·  " .. r.kind .. "  ·  " .. ageText(r.age))
    else
      self.name:SetText(r and (COLOR[r.quality] .. r.name .. "|r") or "Disenchant")
      self.sub:SetText(r and (QUALITY[r.quality] .. " " .. r.kind .. "  ·  Item level " .. r.ilvl .. "  ·  " .. ageText(r.age)) or "Auction house")
    end
    local tex = (r and not UI.plain() and settings().icons ~= false) and UI.iconOf(r)
    self.icon:SetTexture(tex or ICON)
    if settings().icons == false then self.icon:Hide() else self.icon:Show() end
    self.list:SetRows(self.rows)
    self.find:SetEnabled(r ~= nil, "Choose gear first.")
    local can = r and not r.unnamed and (r.qty or 0) > 0
    if review then
      local eligible = can or (r and r.variant ~= "?" and (r.minimum or r.query) and (r.profit or 0) > 0)
      self.review:SetLabel(eligible and r.unnamed and "Check roll" or quantity == 1 and "Review" or "Review " .. quantity)
      self.review:SetEnabled(eligible and true or false, "Select profitable gear with an identified roll.")
    elseif market then
      self.toCart:SetLabel(n>0 and "Set cart qty" or "Add to cart")
      self.toCart:SetEnabled(can and true or false,"Select profitable gear with an identified roll.")
    end
    self.add:SetEnabled(can and true or false, r and r.unnamed and "Scan AH to identify the suffix."
      or r and r.minimum and "Scan AH for buyout quantities." or "Select a profitable listing with material prices.")
    if can then self.step:Refresh() self.step:Show() else self.step:Hide() end
  end
  return p
end

local function setFilter(key, value)
  settings()[key] = value
  if key == "deSalvager" then NS.bump() end   -- includes craft values, plans and tooltips
  NS.resetScroll()
  NS.refresh()
end
local function choices(menu, key, entries)
  for _, pair in ipairs(entries) do
    local value = pair[2]
    menu[#menu + 1] = { text = pair[1], radio = true, checked = settings()[key] == value, func = function() setFilter(key, value) end }
  end
  return menu
end
-- Numeric limits are shared by the visible list, inspector and cart.
-- Price fields read silver, while saved values and auctions use copper.
local function limits(m,bar,market)
  local S=settings()
  m.limits=market.put(CreateFrame("Frame",nil,bar),8)
  m.limits:SetSize(500,22)
  local function label(x,w,text)
    local fs=UI.singleLine(m.limits,"GameFontHighlightSmall")
    fs:SetText(text)
    UI.box(fs,m.limits,x,0,w,22)
    return fs
  end
  local function field(x,width,value,tip,letters)
    local box=UI.edit(m.limits,width,true)
    UI.box(box,m.limits,x,1,width,20)
    box:SetMaxLetters(letters or 7)
    box:SetText(value and tostring(value) or "")
    box:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    UI.tip(box,tip)
    return box
  end
  m.level=label(0,25,"iLvl")
  local range=S.aucRange
  m.low=field(29,30,range and range[1]>0 and range[1],"Minimum item level",3)
  m.dash=label(63,8,"-")
  m.high=field(76,30,range and range[2]<1000 and range[2],"Maximum item level",3)
  m.capLabel=label(117,68,"Max buy (s)")
  m.cap=field(187,57,S.aucCap and S.aucCap/100,"Maximum buyout per copy in silver")
  m.marginLabel=label(255,77,"Min profit (s)")
  m.margin=field(334,51,S.aucMin and S.aucMin/100,"Minimum profit per copy in silver")
  m.roiLabel=label(395,63,"Min ROI %")
  m.roi=field(461,39,S.aucRoi,"Minimum return on cost in percent",5)
  local function changed()
    if m.resetting then return end
    local lo,hi=tonumber(m.low:GetText()),tonumber(m.high:GetText())
    local cap,margin=tonumber(m.cap:GetText()),tonumber(m.margin:GetText())
    S.aucRange=(lo or hi) and {lo or 0,hi or 9999} or nil
    S.aucCap,S.aucMin=cap and cap*100,margin and margin*100
    S.aucRoi=tonumber(m.roi:GetText())
    focus=nil
    NS.resetScroll()
    NS.refresh()
  end
  for _,box in ipairs({m.low,m.high,m.cap,m.margin,m.roi}) do box:SetScript("OnTextChanged",changed) end
end

function A.build(pg)
  local bar, at = pg.bar, pg.at
  local m = { resetting=false }
  pg.market = m
  m.header = UI.panel(pg.frame, "header")
  m.header:Hide()
  m.icon = m.header:CreateTexture(nil, "ARTWORK")
  m.icon:SetTexture(ICON)
  UI.box(m.icon, m.header, 9, 7, 24, 24)
  m.title = UI.singleLine(m.header, "title")
  UI.box(m.title, m.header, 42, 2, 111, 34)
  m.title:SetText("Disenchant")
  m.craftHint = UI.singleLine(m.header, "dim")
  bar:SetFrameLevel((m.header:GetFrameLevel() or 0) + 1)
  local function switch(to)
    settings().deSource = to
    NS.resetScroll()
    NS.refresh()
  end
  pg.auctionMode=at.put(UI.segment(bar,"Auction house",111,function() switch("auction") end,
    "Rank listed weapons and armor by disenchant profit."),2)
  pg.craftMode=at.put(UI.segment(bar,"Crafting",85,function() switch("craft") end,
    "Compare craft costs with disenchant proceeds."),10)
  local market = at.sub(A.active)
  m.scan = market.right(NS.scanControl(UI.button(bar, "Scan AH", 87, function() NS.scanButton("quick") end,
    { "Scan AH", "Read gear and materials from the whole auction house. One request per 15 minutes. If unavailable, try Gear only and scan materials separately." }), NS.quickWhy), 5)
  m.sortLabel = market.label("Sort by")
  m.sort = market.put(UI.dropdown(bar, 124, function()
    return (columns[settings().aucSort] or columns[5]).title
  end, function()
    local entries = {}
    for k, c in ipairs(columns) do
      local index = k
      entries[k] = { text = c.title, radio = true, checked = k == (settings().aucSort or 5), func = function() A.sort(index) end }
    end
    entries[#entries + 1] = { text = "Reverse order", func = function() A.sort(settings().aucSort or 5) end }
    return entries
  end, { "Sort all gear", "Choose any column, including those hidden at this width. Choose again to reverse the order." }), 8)
  m.summary=UI.singleLine(m.header,"GameFontHighlightSmall")
  market.row(2)
  m.find = market.put(UI.search(bar, 160, function(self)
    local value = self:GetText() or ""
    if not m.resetting and value ~= search then search = value focus=nil NS.resetScroll() NS.refresh() end
  end), 7)
  m.find:SetMaxLetters(48)
  UI.tip(m.find, { "Search gear", "Search by equipment, material, type or item ID." })
  m.kind = market.put(UI.dropdown(bar, 102, function()
    local k = settings().aucKind
    return k == "weapon" and "Weapons" or k == "armor" and "Armor" or "All gear"
  end, function() return choices({}, "aucKind", { { "All gear" }, { "Weapons", "weapon" }, { "Armor", "armor" } }) end), 5)
  m.quality = market.put(UI.dropdown(bar, 109, function() return QUALITY[settings().aucQuality] or "All qualities" end,
    function() return choices({}, "aucQuality", { { "All qualities" }, { "Uncommon", 2 }, { "Rare", 3 }, { "Epic", 4 } }) end), 6)
  m.profit = market.put(UI.check(bar, "Profitable only", function() return not settings().aucAll end,
    function(v) setFilter("aucAll", not v) end, "Hide losses, break-even items and incomplete estimates."), 6)
  m.split=market.put(UI.check(bar,"Split rolls",function() return settings().aucSplit==true end,
    function(v) setFilter("aucSplit",v and true or nil) end,
    "List each suffix separately. Otherwise combine all matching suffixes of the same gear."),8)
  market.row(3)
  limits(m,bar,market)
  m.clear=market.put(UI.button(bar,"Clear",64,function() reset(pg,false) end,"Clear search and limits and show profitable gear.",true),5)
  at.row(2)
  m.salvager = at.right(UI.check(bar, "Arcane Salvager", function() return settings().deSalvager == true end,
    function(v) setFilter("deSalvager", v and true or nil) end, { "Optional estimate", "Assume 0.5 extra dust or essence per green result, using base ranges. Unverified. No buff detection. Shards and crystals stay unchanged." }), 8)
  m.gear = NS.footButton(pg, { label = "Gear only", when = A.active, onClick = function() NS.scanButton("gear") end,
    tip = { "Gear only", "Refresh minimum buyouts while Scan AH is on cooldown. Existing material prices are reused." } })
  m.pane = A.buildPane(pg.split.right,nil,m)
  A.buildPlan(pg)
  pg.table.opts.decorate=function(t,b,row) A.cartLine(m,t,b,row) end
  UI.primary(m.scan)
  pg.topLayout = A.layout
  at.row(2)
end

-- The large frame uses one slim title strip. Move limits to a separate
-- line only when the filters cannot all fit beside search and Details.
function A.layout(pg,w,height)
  local m,bar,big=pg.market,pg.bar,pg.immersive
  m.pane.large=big
  pg.table.opts.tightBelow=A.active() and 1100 or 720
  pg.table:SetRowSize(nil,big and 23 or 20)
  local function put(b,x,y,width,h) UI.box(b,bar,x,y,width,h) end
  m.header:SetShown(big)
  if not big then
    m.find:SetSize(155,20)
    pg.eFind:SetSize(140,20)
    m.scan:SetSize(87,22)
    m.sort:SetSize(124,22)
    pg.bDetails:SetSize(81,22)
    return pg.at.flow:Layout(w)
  end
  UI.box(m.header,pg.frame,0,0,w,38)
  put(pg.auctionMode,156,6,115,26)
  put(pg.craftMode,273,6,81,26)
  put(pg.bDetails,w-84,44,84,23)
  m.craftHint:SetShown(not A.active() and w>=1000)
  m.summary:SetShown(A.active() and w>=1100)
  if A.active() then
    put(m.sortLabel,374,12)
    put(m.sort,427,7,129,24)
    UI.box(m.summary,m.header,570,7,max(1,w-842),23)
    put(m.salvager,w-254,8)
    put(m.scan,w-104,6,96,26)
    local fixed=107+118+UI.widthOf(m.profit)+UI.widthOf(m.split)+23
    local withLimits=UI.widthOf(m.limits)+172
    local wrap=w<fixed+150+withLimits
    local x=min(290,w-fixed-(wrap and 91 or withLimits))
    put(m.find,0,45,x,22)
    put(m.kind,x+8,44,100,23)
    put(m.quality,x+115,44,111,23)
    put(m.profit,x+233,45)
    put(m.split,x+242+UI.widthOf(m.profit),45)
    local start=wrap and 0 or x+fixed+6
    put(m.limits,start,wrap and 73 or 45)
    put(m.clear,start+UI.widthOf(m.limits)+8,wrap and 73 or 44,64,23)
    return wrap and 96 or 69
  end
  UI.box(m.craftHint,m.header,369,8,w-621,22)
  put(pg.eFind,w-232,8,218,22)
  put(pg.dProf,0,44)
  local x=UI.widthOf(pg.dProf)+12
  put(pg.cMine,x,45)
  put(pg.cPriced,x+UI.widthOf(pg.cMine)+12,45)
  put(m.salvager,w-241,45)
  return 69
end

function A.paint(pg)
  local m, s, S = pg.market, pg.split, settings()
  pg.auctionMode:Select(A.active())
  pg.craftMode:Select(not A.active())
  m.plan:SetShown(A.active())
  m.salvager:Refresh()
  if not A.active() then
    m.craftHint:SetText(S.deSalvager and GOLD .. "Salvager estimate · green gear only|r" or "Craft cost vs. disenchant proceeds")
    m.pane:Hide()
    return
  end
  pg.pane:Hide()
  m.kind:Refresh()
  m.quality:Refresh()
  m.split:Refresh()
  m.inspected=selected
  m.plan:Refresh()
  m.sort:Refresh()
  m.profit:Refresh()
  if m.cart.stations and not m.cart.station then status=status.."   ·   Profit before setup" end
  pg.table:SetSort(S.aucSort or 5, S.aucDesc ~= false)
  if s.rightW > 0 then
    m.pane:Layout(s.rightW, s.h)
    m.pane:Fill(selected)
    m.pane:Show()
  else m.pane:Hide() end
end
