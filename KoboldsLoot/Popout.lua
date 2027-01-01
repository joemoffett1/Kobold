-- The popout always shows the active (or last finished) run. Browsing history
-- or combining runs in the log cannot change this timer or its denominator.
local _,L = ...
local K,C = L.K,L.K.c
local cash,text,draw,block = K.cash,K.text,K.draw,K.block
local floor,min,max = math.floor,math.min,math.max
local defaultWidth,pad,step=340,12,40
local poolTop=108
local billRows,billHeight=4,25

-- A narrow tracker still fits the timer, both amounts, and one row each of
-- loot and supplies. Preserve the preferred size across display changes.
local function widthFor(p,w)
  return max(320,min(p.maxWidth,floor((tonumber(w) or defaultWidth)+.5)))
end

local function resizeGrip(p,anchor)
  local function resize(w,h,done,reset)
    local opts=L.db.options
    local pos=L.db.position or {}
    local start=p.drag or {w=p.width,h=p.frame:GetHeight(),rows=p.rows,limit=opts.lootRows,
      fixed=opts.popRows,x=pos.x or 215,top=pos.top or (pos.y or 65)+132}
    local delta=floor((h-start.h)/step+.5)
    local width=widthFor(p,w)
    if reset then
      opts.popWidth,opts.popRows,opts.lootRows=nil,nil,3
    else
      opts.popWidth=width
      opts.popRows=delta~=0 and min(5,max(1,start.rows+delta)) or start.fixed
      opts.lootRows=opts.popRows or start.limit
    end
    -- Saved positions are centered horizontally. Keep the left edge still.
    L.db.position={x=start.x+(width-start.w)*p.fit/2,top=start.top}
    p.drag=not done and start or nil
    anchor()
    L.paintPop()
  end
  return K.resize(p.frame,{change=resize,reset=function() resize(defaultWidth,0,true,true) end})
end

local function page(p,delta)
  local target=math.max(1,min(p.pages,p.page+delta))
  if target~=p.page then
    K.untip()
    p.page=target
    L.paintPop()
  end
end

local function move(p,step)
  if #p.monsters==0 then return end
  if p.picker then p.picker:Hide() end
  local index=1
  for i,row in ipairs(p.monsters) do if row.id==p.source then index=i break end end
  p.source=p.monsters[(index-1+step)%#p.monsters+1].id
  L.paintPop()
end

local function build()
  local p={mode="run",icons={},page=1,pages=1,bills={},billPage=1}
  L.pop=p
  local pos=L.db.position or {}
  local f=K.window("KoboldsLootTracker","CENTER",pos.x or 215,pos.y or 65)
  p.frame=f
  -- Preserve the existing center-based position on upgrade. Anchor the top
  -- edge so new loot rows grow down without moving the tabs or pause button.
  local function anchor()
    local saved=L.db.position or {}
    local x,top=saved.x or 215,saved.top or (saved.y or 65)+132
    local _,pixels=L.call(GetPhysicalScreenSize)
    local w,h=UIParent:GetWidth() or 0,UIParent:GetHeight() or 0
    local fit=w>0 and h>0 and min(1,w/320,h/384) or 1
    if p.fit~=fit then f:SetScale(fit) end
    p.fit=fit
    p.maxWidth=w>0 and min(580,floor(w/fit)) or 580
    p.maxHeight=h>0 and floor(h/fit+.01) or math.huge
    p.width=widthFor(p,L.db.options.popWidth)
    p.columns=floor((p.width-2*pad+4)/step)
    f:ClearAllPoints()
    if w>0 and h>0 then
      local scale=pixels and pixels>0 and pixels/h or 1
      f.lootPixelScale=scale*fit
      local left=floor(((w-p.width*fit)/2+x)*scale+.5)
      local down=floor((h/2-top)*scale+.5)
      f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",left/f.lootPixelScale,-down/f.lootPixelScale)
    else
      f.lootPixelScale=1
      f:SetPoint("TOP",UIParent,"CENTER",x,top)
    end
  end
  anchor()
  p.grip=resizeGrip(p,anchor)
  L.call(f.RegisterEvent,f,"UI_SCALE_CHANGED")
  L.call(f.RegisterEvent,f,"DISPLAY_SIZE_CHANGED")
  f:SetScript("OnEvent",function()
    anchor()
    if f:IsShown() and p.view then L.paintPop() end
  end)
  f.onMoved=function()
    local x,y=f:GetCenter()
    local cx,cy=UIParent:GetCenter()
    if x and y and cx and cy then
      L.db.position={x=x*p.fit-cx,top=(y+f:GetHeight()/2)*p.fit-cy}
      anchor()
    end
  end
  local function close() f:Hide() K.untip() end
  local function expand(cost)
    close()
    KoboldsLoot_Open()
    L.showLive(not cost and p.mode=="monster" and p.source or nil)
  end
  p.expand=K.button(f,function() expand() end,"Open the full log")
  p.close=K.button(f,close,"Hide tracker. Recording continues.")
  p.run=K.button(f,function() p.mode="run" L.paintPop() end)
  p.monster=K.button(f,function() p.mode="monster" L.paintPop() end)
  p.prev=K.button(f,function() move(p,-1) end,"Previous monster")
  p.next=K.button(f,function() move(p,1) end,"Next monster")
  f:SetScript("OnHide",function()
    p.drag=nil
    if p.picker then p.picker:Hide() end
  end)
  p.profile=K.button(f,function(b)
    if p.mode~="monster" or #p.monsters<2 then return end
    K.untip()
    if p.picker and p.picker:IsShown() then p.picker:Hide() return end
    p.picker=p.picker or K.picker(f,function(id)
      if p.view.sources[id] then p.source=id L.paintPop() end
    end)
    local choices={}
    for i,src in ipairs(p.monsters) do
      choices[i]={id=src.id,npc=src.id,name=src.name,data=src,
        note=p.width>=430 and K.count(src.kills,"kill") or nil}
    end
    p.picker:Open(b,choices,p.source,b:GetWidth(),5)
  end)
  p.profile:SetScript("OnEnter",function(b)
    if p.mode=="monster" then
      local lifetime=K.count(L.kills(L.db,p.source),"lifetime kill")
      K.tip(b,L.monsterTip(p.view.sources[p.source]).."\n"..lifetime..
        (#p.monsters>1 and "\nClick to choose a monster" or ""))
    elseif p.record then
      local detail=p.view.emptyLoot>0 and "\n"..L.emptyLabel(p.view) or ""
      K.tip(b,L.runTitle(p.record)..detail)
    end
  end)
  p.profile:SetScript("OnLeave",K.untip)
  p.profile:RegisterForDrag("LeftButton")
  p.profile:SetScript("OnDragStart",function()
    if p.picker then p.picker:Hide() end
    K.untip()
    f:StartMoving()
  end)
  p.profile:SetScript("OnDragStop",function() f:StopMovingOrSizing() f.onMoved() end)
  p.pause=K.button(f,function() L.control("toggle") end)
  p.finish=K.button(f,function() L.control("finish") end)
  p.costToggle=K.button(f,function()
    L.db.options.popCosts=not p.expanded
    L.paintPop()
  end,"Supplies used during the whole run")
  local function billPage(delta)
    p.billPage=max(1,min(p.billPages,p.billPage+delta))
    L.paintPop()
  end
  p.billPrev=K.button(f,function() billPage(-1) end,"Previous supplies")
  p.billNext=K.button(f,function() billPage(1) end,"Next supplies")
  p.editCost=function(b)
    local item=b.item or p.unpriced
    if not item then return end
    if IsShiftKeyDown and IsShiftKeyDown() then return L.link(item.id) end
    expand(true)
    local u=L.ui
    u.showCosts()
    local row=u.view.supplies[item.id]
    if row then
      u.drops.search:SetText(tostring(item.id))
      L.openItem(row)
      u.amount:SetFocus()
      u.amount:HighlightText()
    end
  end
  p.fixCost=K.button(f,p.editCost,function()
    return (p.unpriced and p.unpriced.name or "Supply")..
      "\nNo auction price available. Set your cost per item in copper, or enter 0 if free."
  end)
  p.prevPage=K.button(f,function() page(p,-1) end,"Previous loot page")
  p.nextPage=K.button(f,function() page(p,1) end,"Next loot page")
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel",function(_,delta) page(p,delta>0 and -1 or 1) end)
  p.openStack=function(b)
    if IsShiftKeyDown and IsShiftKeyDown() then L.link(b.item.id,b.item.link) else expand() end
  end
  return p
end

-- Keep every label on the same inset as the loot grid. Use the measured
-- game font so a long visit title cannot overrun Pause or the arrows.
local function measured(t)
  return L.call(t.GetUnboundedStringWidth,t) or t:GetStringWidth() or 0
end

local function shorten(t,w,s)
  if measured(t)<=w then return false end
  -- End on a character boundary, even when the input has multibyte names.
  s=s:sub(1,96)
  repeat
    local nextName,n=s:gsub("[^\128-\191][\128-\191]*$","")
    s=n>0 and nextName or ""
    t:SetText(s.."…")
  until s=="" or measured(t)<=w
  return true
end

local function title(f,x,w,name,monster)
  local t=text(f,"title",x,monster and 43 or 47,w,26,name,C.title,monster and 15 or 19,nil,not monster)
  if not monster and measured(t)>w then K.font(t,16,true) end
  if measured(t)>w then K.font(t,monster and 13 or 14) end
  return shorten(t,w,name)
end

-- A small chevron, with a full-height hit area for paging while moving.
local function arrow(b,x,y,size,forward,enabled)
  K.at(b,b:GetParent(),x,y,size,size)
  b:Show()
  b:SetEnabled(enabled)
  local mid=floor(size/2)-1
  local color=enabled and C.ink or C.edge
  for i=-4,4 do
    local dx=(2-math.abs(i))*(forward and 1 or -1)
    block(b,"chevron"..i,mid+dx,mid+i,2,2,color)
  end
end

local function caret(b,key,x,y,open)
  for i=-4,4 do
    local d=math.abs(i)
    block(b,key..i,x+(open and i or 2-d),y+(open and 2-d or i),1.5,1.5,C.gold)
  end
end

local function header(p,src,mob)
  local f,db,run=p.frame,L.db,p.record
  local width=p.width
  block(f,"head",1,1,width-2,34,C.tree,1,2)
  block(f,"headLine",1,35,width-2,1,C.line,1,3)
  if run then K.placeArt(f,"place",run,1,36,width-2,poolTop-36) end
  draw(p.run,6,1,48,35,"Run",not mob,"tab",14)
  draw(p.monster,55,1,77,35,"Monster",mob,"tab",14)
  draw(p.expand,width-80,3,46,30,"Log",false,"link",13)
  draw(p.close,width-35,3,29,30,"X",false,"link",13)
  p.close.txt:SetTextColor(unpack(C.dim))
  p.state=not run and "Ready" or not db.current and "Saved" or
    L.tracking.left and "Outside" or db.since and "Live" or "Paused"
  p.statusColor=db.since and C.live or db.current and C.partial or C.dim
  local browse=mob and #p.monsters>1
  local toggle=not L.tracking.left
  p.prev:SetShown(browse)
  p.next:SetShown(browse)
  p.pause:SetShown(toggle)
  if not browse and p.picker then p.picker:Hide() end
  if browse then
    arrow(p.prev,width-pad-58,toggle and 76 or 60,24,false,true)
    arrow(p.next,width-pad-24,toggle and 76 or 60,24,true,true)
  end
  if toggle then
    local label=db.since and "Pause" or db.current and "Resume" or "Start"
    draw(p.pause,width-pad-59,browse and 47 or 59,59,25,label,false,nil,12)
  end
  local x=pad
  local stop=width-pad-((browse or toggle) and 68 or 0)
  local heading,note
  if mob and src then
    x=x+K.portrait(f,src.id,x,49,46)
    heading=src.name
    local info=L.monster(src.id)
    local partial=src.incomplete or src.untracked or src.missing>0
    local average=(partial and src.valuePerKill and "~" or "")..cash(src.valuePerKill,true)
    local rank=info.rank and info.rank~="Normal" and "  ·  |cfff2c14e"..info.rank.."|r" or ""
    note="Level "..info.level..rank.."\n"..K.count(src.kills,"kill").."  ·  "..average.." / kill"
  elseif mob and p.view.unidentified>0 then
    heading,note="Unidentified kills",K.count(p.view.unidentified,"empty corpse").." counted in the run"
  elseif mob then
    heading,note="No monsters yet","Loot a creature to see its drops."
  elseif run then
    heading=L.runTitle(run)
    local kind=run.kind=="dungeon" and "Dungeon" or run.kind=="field" and "World" or "Manual"
    local number=p.number and p.number>1 and "Run #"..p.number.."  ·  " or ""
    note=(number=="" and kind.."  ·  " or number)..K.count(src.kills,"kill").."  ·  "..K.count(src.pieces,"item")
  else
    heading="Kobold's Loot"
    note=db.options.dungeon and db.options.field and "Dungeon and world tracking on" or
      db.options.dungeon and "Dungeon tracking on" or db.options.field and "World tracking on" or "Manual tracking"
  end
  local clipped=title(f,x,stop-x-(browse and 18 or 0),heading,mob and src~=nil)
  p.profile:SetShown((mob and src~=nil) or clipped or (not mob and p.view.emptyLoot>0))
  if p.profile:IsShown() then
    K.at(p.profile,f,pad,39,stop-pad,66)
    K.clear(p.profile)
    if browse then caret(p.profile,"choose",stop-pad-9,17,true) end
  end
  local detail=text(f,"note",x,mob and src and 66 or 74,stop-x,mob and src and 35 or 20,note,C.ink,12)
  if measured(detail)>stop-x then K.font(detail,11) end
end

-- Keep the metal icons at native small sizes even beside the larger first
-- denomination. A change from silver to gold must clear the previous parts.
local function amount(p,key,x,y,value,col,align)
  local f,field=p.frame,p.width/2-2*pad
  local line=f[key.."Money"]
  if not line then
    line=K.frame(f)
    f[key.."Money"]=line
  end
  K.clear(line)
  K.at(line,f,x,y,field,28)
  if not value then
    text(line,"none",0,0,field,28,"—",C.dim,18,align)
    return
  end
  local g,s,c=K.coins(value)
  local pos=0
  local function part(n,metal)
    local first=pos==0
    local size=first and (g>=1000 and 17 or 21) or 15
    local coin=first and 14 or 12
    local digits=K.num(n)
    local t=text(line,metal,pos,first and 0 or 4,field,first and 28 or 24,digits,first and col or C.ink,size)
    local w=math.ceil(measured(t))
    if w==0 then w=math.ceil(size*.6*#digits) end
    t:SetWidth(w+2)
    pos=pos+w+2
    K.image(line,metal.."Icon",pos,first and 8 or 11,coin,coin,K.coinIcon(metal))
    pos=pos+coin+7
  end
  if g>0 then part(g,"Gold") end
  if s>0 then part(s,"Silver") end
  if c>0 or value==0 then part(c,"Copper") end
  local length=pos-7
  if length>field then
    K.clear(line)
    text(line,"compact",0,0,field,28,cash(value,true),col,16,align)
  elseif align=="RIGHT" then K.at(line,f,x+field-length,y,length,28) end
end

local function netLine(p,key,x,label,value,align)
  local field=p.width/2-2*pad
  local color=value and value<0 and C.bad or C.live
  local prefix="|cffb5a789"..label.."|r   "
  local t=text(p.frame,key,x,p.totalsY+52,field,22,prefix..cash(value),color,13,align)
  if measured(t)>field then K.font(t,12) end
  if measured(t)>field then t:SetText(prefix..cash(value,true)) end
end

local function clock(p)
  local f,db=p.frame,L.db
  local width,half=p.width,p.width/2
  local secs=db.current and L.elapsed(db,L.now()) or p.record and p.record.elapsed or 0
  p.hourly=L.hourly(p.total,secs)
  local timer=text(f,"timer",width-148,1,65,34,K.time(secs),C.title,14,"RIGHT")
  if measured(timer)>60 then K.font(timer,12) end
  text(f,"state",132,1,width-221-min(62,floor(measured(timer))),34,p.state,p.statusColor,12,"RIGHT")
  amount(p,"rate",half+pad,p.totalsY+22,p.hourly,C.gold,"RIGHT")
  if p.showNet then
    local net=L.hourly(p.view.net,secs)
    netLine(p,"netRate",half+pad,"Net / hr",net,"RIGHT")
  end
end

local function stackButton(p)
  local b=K.button(p.frame,p.openStack)
  b:SetScript("OnEnter",function(self)
    local row=self.item
    if not GameTooltip or not row then return end
    K.tip(self,row)
    GameTooltip:AddDoubleLine("Each",row.each and cash(row.each) or "Unpriced",1,.82,.36,1,.95,.8)
    GameTooltip:AddDoubleLine("Total  ("..K.num(row.qty)..")",row.value and cash(row.value) or "Unpriced",
      1,.82,.36,1,.95,.8)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave",K.untip)
  return b
end

local function stack(b,item)
  K.clear(b)
  -- Thirty-two points of art, framed by a dark keyline and a rarity edge.
  local quality=item.quality or 1
  local edge=quality>1 and K.quality(quality) or quality==0 and C.line or C.edge
  block(b,"iconDark",0,0,36,36,C.black)
  block(b,"iconEdge",0,0,36,36,edge,quality>1 and .86 or 1,1)
  block(b,"inset",1,1,34,34,C.black,1,2)
  K.image(b,"icon",2,2,32,32,item.icon or "Interface\\Icons\\INV_Misc_QuestionMark",.075,.925,.075,.925)
  if item.qty>1 then
    local fade=K.fade(b,"shade",2,16,32,18,C.black,.9,"bottom")
    fade:SetDrawLayer("ARTWORK",2)
    local count=text(b,"count",1,17,32,17,K.num(item.qty),C.title,13,"RIGHT",false,true)
    if measured(count)>32 then K.font(count,11,false,true) end
    if measured(count)>32 then count:SetText(K.num(floor(item.qty/1000)).."k") end
  end
end

local function pool(p,src,rows)
  local f=p.frame
  local width,columns=p.width,p.columns
  local gap=(width-2*pad-36)/(columns-1)
  local list=src and K.sorted(src.items,nil,"value",true) or {}
  local slots=columns*rows
  p.pages=max(1,math.ceil(#list/slots))
  p.page=min(p.page,p.pages)
  local start=(p.page-1)*slots
  local paging=p.pages>1
  p.prevPage:SetShown(paging)
  p.nextPage:SetShown(paging)
  text(f,"label",pad,poolTop,60,30,"Loot pool",C.ink,12)
  text(f,"stacks",68,poolTop,35,30,K.num(#list),C.dim,12)
  if paging then
    arrow(p.prevPage,99,poolTop+3,24,false,p.page>1)
    arrow(p.nextPage,171,poolTop+3,24,true,p.page<p.pages)
    text(f,"page",123,poolTop,48,30,p.page.." / "..p.pages,C.ink,12,"CENTER")
  end
  local coins=src and src.coin or 0
  text(f,"coins",195,poolTop,width-195-pad,30,"|cffb5a789Coin|r  "..cash(coins,true),C.ink,12,"RIGHT")
  for i=1,max(#p.icons,min(slots,#list-start)) do
    local item=i<=slots and list[start+i] or nil
    local b=p.icons[i] or stackButton(p)
    p.icons[i],b.item=b,item
    b:SetShown(item~=nil)
    if item then
      K.at(b,f,pad+(i-1)%columns*gap,poolTop+30+floor((i-1)/columns)*step,36,36)
      stack(b,item)
    end
  end
  if #list==0 then
    local message=coins>0 and "Coin only" or src and src.emptyLoot>0 and
      K.count(src.emptyLoot,"empty corpse") or "No items yet"
    text(f,"waiting",pad,poolTop+30,width-2*pad,36,message,C.dim,13,"CENTER")
  end
end

-- Expenses always cover the run. Never allocate a potion to the monster
-- being inspected, or show net earnings when one side is incomplete.
local function costState(p,mob)
  local v=p.view
  p.costs=v.tracked>0
  local net=L.netReturn(v.timedValue,p.costs and v.cost,v.missing>0,v.costPartial or v.missingCosts>0)
  p.showNet=not mob and net~=nil
  p.expanded=p.costs and L.db.options.popCosts~=false
  p.unpriced=nil
  if v.missingCosts>0 then
    for _,item in ipairs(p.supplies) do
      if not item.each then p.unpriced=item break end
    end
  end
end

local function layout(p,rows,mob)
  local f,width=p.frame,p.width
  costState(p,mob)
  local stats=(p.showNet or p.unpriced) and 82 or 58
  local base=poolTop+76+stats+35+(p.costs and 32 or 0)+(p.expanded and 26 or 0)
  -- Make both lists pageable on a small screen, keeping the totals, run
  -- controls and the grip accessible. A clamp never changes saved rows.
  p.billRows=max(1,min(billRows,floor((p.maxHeight-base)/billHeight)))
  p.billPages=max(1,math.ceil(#p.supplies/p.billRows))
  p.billPage=min(p.billPages,p.billPage)
  if p.expanded then base=base+min(#p.supplies,p.billRows)*billHeight end
  p.rows=max(1,min(rows,1+floor((p.maxHeight-base)/step)))
  local extra=(p.rows-1)*step
  p.totalsY=poolTop+76+extra
  p.costY=p.totalsY+stats
  local height=base+extra
  local scale=f.lootPixelScale
  f:SetSize(floor(width*scale+.5)/scale,floor(height*scale+.5)/scale)
  K.clear(f)
  block(f,"rim",0,0,width,height,C.metal,1,-8)
  block(f,"bg",1,1,width-2,height-2,C.base,1,-7)
  block(f,"well",1,poolTop,width-2,76+extra,C.well,1,2)
  block(f,"foot",1,height-35,width-2,34,C.tree,1,2)
end

local function earnings(p,src,mob)
  local f,top,v=p.frame,p.totalsY,p.view
  local width,half,field=p.width,p.width/2,p.width/2-2*pad
  local missing=src and src.missing or 0
  local label=missing>0 and "Total  ·  "..K.num(missing).." unpriced" or mob and "Monster total" or "Total"
  text(f,"totalLabel",pad,top+5,field,19,label,missing>0 and C.partial or C.dim,12)
  text(f,"hourLabel",half+pad,top+5,field,19,"Value / hour",C.dim,12,"RIGHT")
  amount(p,"sum",pad,top+22,p.total,C.title)
  p.fixCost:SetShown(p.unpriced~=nil)
  block(f,"divide",half,top+10,1,p.showNet and 62 or 38,C.line,.55,3)
  if p.unpriced then
    local warning="No price for "..p.unpriced.name
    local t=text(f,"missing",pad,top+52,width-110,22,warning,C.partial,13)
    if measured(t)>width-110 then K.font(t,12) end
    shorten(t,width-110,warning)
    draw(p.fixCost,width-88,top+51,76,24,"Set cost",true,nil,13)
  elseif p.showNet then
    netLine(p,"net",pad,"Net",v.net)
  end
  clock(p)
end

local function billAmount(b,key,x,w,value)
  local t=text(b,key,x,0,w,billHeight,cash(value),value and C.ink or C.partial,12,"RIGHT")
  if measured(t)>w then K.font(t,11) end
  if measured(t)>w then t:SetText(cash(value,true)) end
end

local function expenses(p)
  local f,t,y,v=p.frame,p.costToggle,p.costY,p.view
  local width=p.width
  t:SetShown(p.costs)
  local paging=p.expanded and p.billPages>1
  p.billPrev:SetShown(paging)
  p.billNext:SetShown(paging)
  for _,b in ipairs(p.bills) do b:Hide() end
  if not p.costs then return end
  K.at(t,f,1,y,width-2,32)
  block(t,"line",0,0,width-2,1,C.line)
  caret(t,"toggle",15,15,p.expanded)
  local label=v.costPartial and "Run costs  ·  partial" or "Run costs"
  text(t,"label",26,0,width-168,32,label,v.costPartial and C.partial or C.ink,13)
  local total=p.unpriced and (v.cost>0 and cash(v.cost).." + ?" or "Unpriced") or cash(v.cost)
  text(t,"total",width-pad-134,0,121,32,total,p.unpriced and C.partial or C.title,13,"RIGHT")
  if not p.expanded then return end
  y=y+32
  if #p.supplies==0 then
    text(f,"noCosts",pad,y,width-2*pad,21,"No supplies recorded",C.dim,12)
    return
  end
  local right=width-pad
  local money=min(90,floor(width*.19))
  -- Reserve room for all three denominations on high-priced supplies,
  -- without sacrificing the name column on ordinary food and potions.
  if (p.supplies[1].value or 0)>=10000 then money=max(money,84) end
  local qty=right-2*money-30
  if paging then
    arrow(p.billPrev,pad,y,21,false,p.billPage>1)
    arrow(p.billNext,pad+71,y,21,true,p.billPage<p.billPages)
    text(f,"billPage",pad+21,y,50,21,p.billPage.." / "..p.billPages,C.ink,12,"CENTER")
  else
    text(f,"supplies",pad,y,qty-pad,21,"Supplies used",C.dim,12)
  end
  text(f,"qty",qty,y,30,21,"Qty",C.dim,12,"RIGHT")
  text(f,"each",right-2*money,y,money,21,"Each",C.dim,12,"RIGHT")
  text(f,"cost",right-money,y,money,21,"Cost",C.dim,12,"RIGHT")
  for i=1,p.billRows do
    local item=p.supplies[(p.billPage-1)*p.billRows+i]
    if not item then break end
    local b=p.bills[i] or K.button(f,p.editCost,function(self) return self.item end)
    p.bills[i],b.item=b,item
    b:Show()
    K.at(b,f,pad,y+21+(i-1)*billHeight,right-pad,billHeight)
    K.icon(b,item,0,3,19)
    local w=qty-pad-24
    local name=text(b,"name",23,0,w,billHeight,item.name,item.each and C.ink or C.partial,12)
    shorten(name,w,item.name)
    text(b,"qty",qty-pad,0,30,billHeight,K.num(item.qty),C.ink,12,"RIGHT")
    billAmount(b,"each",right-pad-2*money+4,money-4,item.each)
    billAmount(b,"total",right-pad-money+4,money-4,item.value)
  end
end

local function footer(p,mob)
  local f,v=p.frame,p.view
  local width=p.width
  local y=f:GetHeight()-35
  local active=L.db.current==true
  p.finish:SetShown(active)
  local info
  if mob and p.record then info=p.record.name..(p.number and "  ·  Run #"..p.number or "")
  elseif v.emptyLoot>0 then info=K.count(v.emptyLoot,"empty corpse")
  elseif p.unpriced then info="Net pending  ·  "..K.count(v.missingCosts,"unpriced use")
  elseif v.valuePerKill then info="Value / kill   "..cash(v.valuePerKill,true)
  elseif p.record then info=v.untracked and "No recorded kills" or "Waiting for a kill"
  else info=K.count(L.kills(L.db),"lifetime kill") end
  local w=width-(active and 128 or 38)
  local t=text(f,"stat",pad,y,w,34,info,C.dim,12)
  if mob then shorten(t,w,info) end
  if active then
    draw(p.finish,width-110,y+2,86,30,"Finish run",false,"link",13)
    p.finish.txt:SetJustifyH("RIGHT")
    p.finish.txt:SetTextColor(unpack(C.gold))
  end
end

function L.paintPop()
  local p,db=L.pop,L.db
  local mob=p.mode=="monster"
  local src=p.view
  if mob then src=p.view.sources[p.source] end
  local key=mob and p.source or nil
  if p.pageKey~=key or p.pageRun~=p.record then
    p.page,p.pageKey,p.pageRun=1,key,p.record
  end
  local rows=tonumber(db.options.popRows)
  if not L.integer(rows) or rows<1 or rows>5 then
    rows=min(db.options.lootRows,max(1,math.ceil((src and src.unique or 0)/p.columns)))
  end
  p.total=src and src.value or 0
  layout(p,rows,mob)
  header(p,src,mob)
  pool(p,src,p.rows)
  earnings(p,src,mob)
  expenses(p)
  footer(p,mob)
end

function L.popClock()
  if L.pop and L.pop.frame:IsShown() then clock(L.pop) end
end

function L.refreshPop()
  local p,db=L.pop,L.db
  if not p or not p.frame:IsShown() then return end
  local n=#db.runs
  if p.record~=db.runs[n] then
    p.billPage=1
    if p.picker then p.picker:Hide() end
  end
  p.record=db.runs[n]
  p.number=L.visitNumber(p.record)
  p.view=L.summary(db,n>0 and {[n]=true} or {},L.lookup)
  p.supplies=K.sorted(p.view.supplies,nil,"value",true)
  p.monsters=K.sorted(p.view.sources,nil,"kills",true,true)
  if not p.view.sources[p.source] or p.source==0 then
    p.source=p.monsters[1] and p.monsters[1].id
  end
  L.paintPop()
end

function L.togglePop()
  local p=L.pop or build()
  if p.frame:IsShown() then
    p.frame:Hide()
    KoboldsLoot_Open()
  else
    if L.ui then
      if L.ui.tab=="monsters" then p.mode,p.source="monster",L.ui.source end
      L.ui.frame:Hide()
    end
    p.frame:Show()
    p.frame:Raise()
    L.refreshPop()
  end
end

-- A named child of Minimap is also discoverable by minimap button collectors.
-- Only position it on creation and during our own drag. A collector may take
-- over its parent, scripts and position afterwards.
function L.setupMinimap()
  local map=rawget(_G,"Minimap")
  if L.minimap or not map then return end
  local b=CreateFrame("Button","KoboldsLootMinimapButton",map)
  L.minimap=b
  b:SetSize(31,31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel((map:GetFrameLevel() or 0)+10)
  b:EnableMouse(true)
  b:RegisterForClicks("LeftButtonUp","RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b.icon=K.image(b,"candle",7,5,20,20,"Interface\\Icons\\INV_Misc_Candle_03",.06,.94,.06,.94,"BACKGROUND")
  K.image(b,"rim",0,0,53,53,"Interface\\Minimap\\MiniMap-TrackingBorder",0,1,0,1,"OVERLAY")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local function place()
    local angle=math.rad(tonumber(L.db.options.minimapAngle) or 160)
    local dx,dy=math.cos(angle),math.sin(angle)
    if L.call(GetMinimapShape)=="SQUARE" then
      local side=math.max(math.abs(dx),math.abs(dy))
      dx,dy=dx/side,dy/side
    end
    local w,h=map:GetWidth(),map:GetHeight()
    local rx,ry=w and w>60 and w/2+5 or 75,h and h>60 and h/2+5 or 75
    b:ClearAllPoints()
    b:SetPoint("CENTER",map,"CENTER",dx*rx,dy*ry)
  end
  local function drag()
    local x,y=map:GetCenter()
    local px,py=GetCursorPosition()
    local scale=map:GetEffectiveScale() or 1
    if not x or not y or not px or not py or scale<=0 then return end
    L.db.options.minimapAngle=math.deg(math.atan2(py/scale-y,px/scale-x))%360
    place()
  end
  b:SetScript("OnDragStart",function() K.untip() b:SetScript("OnUpdate",drag) end)
  b:SetScript("OnDragStop",function() b:SetScript("OnUpdate",nil) end)
  b:SetScript("OnEnter",function()
    K.tip(b,"Kobold's Loot\nLeft-click to toggle the tracker\nRight-click to open the log\nDrag to move")
  end)
  b:SetScript("OnLeave",K.untip)
  b:SetScript("OnClick",function(_,button)
    K.untip()
    if button=="RightButton" then
      if L.pop then L.pop.frame:Hide() end
      KoboldsLoot_Open()
    elseif L.pop and L.pop.frame:IsShown() then
      L.pop.frame:Hide()
    else L.togglePop() end
  end)
  place()
  b:Show()
end
