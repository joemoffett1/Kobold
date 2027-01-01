-- Kobold's Loot. The visible selection is independent of the recording run.
local _,L = ...
local K,C=L.K,L.K.c
local at,draw,text,block,cash=K.at,K.draw,K.text,K.block,K.cash
local min,max,floor=math.min,math.max,math.floor

local function closeEditor(u)
  u.item=nil
  u.amount:ClearFocus()
  u.quantity:ClearFocus()
  u.editor:Hide()
end

function L.closeMenus(u)
  u.monsterMenu:Hide()
  u.groupMenu:Hide()
  u.farmMenu:Hide()
end

function L.resetItems(u,clear)
  L.closeMenus(u)
  closeEditor(u)
  u.drops.cursor,u.drops.offset=1,0
  u.sort,u.reverse="value",true
  if clear then u.drops.search:SetText("") end
end

local function clearFilters(u)
  u.source,u.filterKind,u.mobKind=nil,nil,nil
  u.mobs.offset,u.mobs.cursor=0,1
  u.mobs.search:SetText("")
  L.resetItems(u,true)
end

local function setPane(u,pane)
  u.tab,u.pane,u.source,u.filterKind="runs",pane,nil,nil
  u.lifetime=false
  L.resetItems(u,true)
end

function L.choose(id)
  local u=L.ui
  u.source,u.filterKind=id,nil
  if u.tab=="runs" then u.pane="loot" end
  L.resetItems(u,true)
  L.refresh()
end

function L.openFarm(key,archive,kind)
  local u=L.ui
  u.farmKey,u.archive,u.checked,u.kind=key,archive,{},kind
  if key then u.reveal=true elseif not archive then u.sessions.offset=0 end
  u.inspect,u.lifetime,u.review=nil,false,nil
  u.pane,u.visits.offset=archive and "loot" or "visits",0
  u.visitKey,u.visitDesc,u.netRate="started",true,false
  clearFilters(u)
  L.refresh()
end

function L.revealRun(u,run)
  if not run then return end
  u.farmKey,u.kind=L.farmKey(run),nil
  u.inspect,u.archive=run,false
  u.checked,u.sessions.offset,u.visits.offset={},0,0
  u.reveal=true
end

-- Inspecting a visit changes only the detail view. Neither the comparison
-- order nor its chosen subset is reconstructed from the detail filter.
function L.inspectRun(run,source)
  if not run then return end
  local u=L.ui
  setPane(u,"loot")
  u.inspect,u.source=run,source
  L.refresh()
end

function L.selectRun(index,combine)
  local u=L.ui
  local run=L.db.runs[index]
  if combine and run then
    if u.farmKey~=L.farmKey(run) then u.farmKey=nil end
    u.inspect,u.archive=nil,false
    u.checked[run]=not u.checked[run] or nil
    setPane(u,"visits")
    L.refresh()
  elseif run then
    L.revealRun(u,run)
    L.inspectRun(run)
  elseif index==0 and L.db.past then L.openFarm(nil,true)
  else L.openFarm(nil) end
end

local function switch(tab,lifetime)
  local u=L.ui
  u.tab,u.lifetime=tab,tab=="monsters" and lifetime or false
  clearFilters(u)
  L.refresh()
end

local function scope(u,lifetime)
  u.lifetime=lifetime
  clearFilters(u)
  L.refresh()
end

local function visits(u)
  u.inspect,u.review=nil,nil
  if u.archive then u.archive=false end
  setPane(u,"visits")
  L.refresh()
end

-- Opening Log from the live tracker is a temporary detour. Keep an explicit
-- Back target even when the farm being reviewed was a different dungeon.
local function remember(u)
  if u.review then return end
  u.review={tab=u.tab,pane=u.pane,source=u.source,inspect=u.inspect,archive=u.archive,kind=u.kind,
    filter=u.filterKind,lifetime=u.lifetime,mobKind=u.mobKind,mobOffset=u.mobs.offset,
    itemOffset=u.drops.offset,query=u.drops.search:GetText(),sort=u.sort,reverse=u.reverse,
    farm=u.farmKey,checked=u.checked,visitOffset=u.visits.offset,sessionOffset=u.sessions.offset}
end

local function restore(u)
  local r=u.review
  if not r then visits(u) return end
  u.review=nil
  L.resetItems(u)
  u.tab,u.pane,u.source,u.inspect,u.archive=r.tab,r.pane,r.source,r.inspect,r.archive
  u.filterKind,u.lifetime,u.mobKind=r.filter,r.lifetime,r.mobKind
  u.farmKey,u.checked,u.kind=r.farm,r.checked,r.kind
  u.drops.search:SetText(r.query or "")
  u.mobs.offset,u.drops.offset,u.visits.offset=r.mobOffset,r.itemOffset,r.visitOffset
  u.sessions.offset,u.sort,u.reverse=r.sessionOffset,r.sort,r.reverse
  L.refresh()
end

function L.showLive(source)
  local u=L.ui
  local run=L.db.runs[#L.db.runs]
  if not run then L.openFarm(nil) return end
  if u.inspect~=run or u.tab~="runs" or u.pane~="loot" or u.source~=source or u.filterKind then remember(u) end
  u.archive=false
  L.inspectRun(run,source)
end

function L.afterDelete()
  local u=L.ui
  if u.review then restore(u) else visits(u) end
end

function L.onStart(run)
  local u=L.ui
  L.focus=run
  if not u then return end
  if u.dialog==u.confirmDelete then L.closeDialog(u) end
  -- Automatic starts belong to the live tracker. They may add a row to
  -- this review, but must never replace a checked or inspected record.
  if run.kind~="manual" then return end
  if u.dialog then L.closeDialog(u) end
  if next(u.checked) or u.tab=="monsters" then remember(u) end
  L.revealRun(u,run)
  setPane(u,"loot")
end

local function itemFor(u)
  if not u.item then return end
  local src=u.listView or u.view
  return (u.expenses and u.view.supplies or src.items)[u.item]
end

function L.openItem(row)
  local u=L.ui
  u.item=row.key or row.id
  u.amount:SetText(tostring(row.each or ""))
  u.quantity:SetText(tostring(row.qty))
  L.paint()
end

local function editor(u)
  local p=K.frame(u.body)
  u.editor=p
  p:Hide()
  u.amount,u.quantity=K.edit(p),K.edit(p)
  for _,box in ipairs({u.amount,u.quantity}) do
    box:SetNumeric(true)
    box:SetMaxLetters(10)
  end
  local function save(rule)
    if not u.item then return end
    local change=u.expenses and L.editCost or L.edit
    if not change(L.db,u.item,rule) then return end
    u.amount:ClearFocus()
    L.refresh()
    local row=itemFor(u)
    if row then u.amount:SetText(tostring(row.each or "")) end
  end
  local function apply()
    local s=u.amount:GetText()
    if s and s:match("^%d+$") then save(tonumber(s)) end
  end
  local function quantity()
    if u.costRun and u.expenses and u.item then
      local n=tonumber(u.quantity:GetText())
      if L.setUsage(u.costRun,u.item,n) then
        u.quantity:ClearFocus()
        if n==0 then closeEditor(u) end
        L.refresh()
      end
    end
  end
  u.amount:SetScript("OnEnterPressed",apply)
  u.quantity:SetScript("OnEnterPressed",quantity)
  u.apply=K.button(p,apply)
  u.reset=K.button(p,function() save(nil) end,"Use the default price again")
  u.useAH=K.button(p,function() save("ah") end)
  u.useVendor=K.button(p,function() save("vendor") end)
  u.setQuantity=K.button(p,quantity,"Correct total units used in this run. Set zero to remove.")
  u.back=K.button(p,function() closeEditor(u) L.paint() end)
end

local function editorPaint(u,w,y,row)
  local p,cost=u.editor,u.expenses
  K.clear(p)
  K.plate(p,u.body,0,y,w,72,C.panel,C.metal)
  local age=row.basis=="AH" and (row.age and " · "..row.age.."d old" or " · Age unknown") or ""
  local origin=cost and "Replacement cost" or "Sale price"
  text(p,"item",12,3,w-24,27,row.name.."    ·    "..origin.."    ·    "..row.basis.."  "..cash(row.each).." each"..age,C.title,14)
  draw(u.back,12,33,66,28,"Back")
  local x=92
  u.useAH:SetShown(not cost)
  u.useVendor:SetShown(not cost)
  if not cost then
    draw(u.useAH,x,33,59,28,"AH",L.db.edits[u.item]=="ah")
    draw(u.useVendor,x+65,33,81,28,"Vendor",L.db.edits[u.item]=="vendor")
    x=x+161
  end
  text(p,"copper",x,33,92,28,"Unit copper",C.dim,13)
  K.field(u.amount,x+86,33,110,28)
  draw(u.apply,x+203,33,74,28,"Apply",true)
  draw(u.reset,x+283,33,74,28,"Reset")
  local correct=cost and u.costRun~=nil
  u.quantity:SetShown(correct)
  u.setQuantity:SetShown(correct)
  if correct then
    x=x+(w>=780 and 392 or 365)
    text(p,"units",x,33,42,28,"Used",C.dim,13)
    K.field(u.quantity,x+46,33,70,28)
    draw(u.setQuantity,x+123,33,115,28,"Set quantity")
    if w>=817 then text(p,"remove",x+249,33,w-x-258,28,"0 removes",C.dim,13) end
  end
end

local function screen()
  local w,h=UIParent:GetWidth(),UIParent:GetHeight()
  return w and w>1 and w or 1366,h and h>1 and h or 860
end

local function savePosition(u)
  local x,y=u.frame:GetLeft(),u.frame:GetTop()
  if not x or not y then return end
  local _,sh=screen()
  local opts=L.db.options
  opts.logLeft=x*u.fit
  opts.logTop=sh-y*u.fit
end

local function layout(u)
  local f,m,p=u.frame,u.main,u.body
  local sw,sh=screen()
  local opts=L.db.options
  local minW,minH=720,538
  local scale=min(1,(sw-6)/minW,(sh-6)/minH)
  local maxW,maxH=floor((sw-6)/scale),floor((sh-6)/scale)
  local width=floor(min(maxW,max(minW,tonumber(opts.logWidth) or min(1200,sw*.91))))
  local height=floor(min(maxH,max(minH,tonumber(opts.logHeight) or min(752,sh*.91))))
  local _,pixels=L.call(GetPhysicalScreenSize)
  local grid=pixels and pixels>0 and pixels/sh or 1
  local left=tonumber(opts.logLeft) or (sw-width*scale)/2
  local top=tonumber(opts.logTop) or (sh-height*scale)/2
  left=min(sw-width*scale,max(0,left))
  top=min(sh-height*scale,max(0,top))
  local snap=scale*grid
  if u.width~=width or u.height~=height or u.fit~=scale or u.left~=left or u.top~=top or f.lootPixelScale~=snap then
    f:SetScale(scale)
    f.lootPixelScale=snap
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",floor(left*grid+.5)/snap,-floor(top*grid+.5)/snap)
    f:SetSize(width,height)
    u.width,u.height,u.fit,u.left,u.top=width,height,scale,left,top
  end
  block(f,"border",0,0,width,height,C.metal)
  local w,h=width-2,height-2
  at(m,f,1,1,w,h)
  block(m,"background",0,0,w,h,C.base,1,-8)
  at(p,m,0,54,w,h-54)
  return w,h
end

local function sizing(u)
  local f,opts=u.frame,L.db.options
  f.onMoved=function() savePosition(u) u.left=nil L.paint() end
  u.grip=K.resize(f,{
    change=function(w,h,done)
      if not u.dragging then
        opts.logLeft,opts.logTop=u.left,u.top
      end
      u.dragging=not done
      local sw,sh=screen()
      opts.logWidth=max(720,min(floor((sw-6)/u.fit),floor(w+.5)))
      opts.logHeight=max(538,min(floor((sh-6)/u.fit),floor(h+.5)))
      L.paint()
    end,
    reset=function()
      opts.logWidth,opts.logHeight=nil,nil
      opts.logLeft,opts.logTop=nil,nil
      u.dragging=nil
      L.paint()
    end,
  })
  L.call(f.RegisterEvent,f,"UI_SCALE_CHANGED")
  L.call(f.RegisterEvent,f,"DISPLAY_SIZE_CHANGED")
  f:SetScript("OnEvent",function() u.left=nil L.paint() end)
end

local function build()
  local u={size=L.db.options.largeLog and 15 or 13,sort="value",reverse=true,
    tab="runs",pane="visits",mobKey="kills",mobDesc=true,checked={}}
  L.ui=u
  local f=K.window("KoboldsLootWindow","CENTER",0,0)
  u.frame=f
  if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,"KoboldsLootWindow") end
  local m=K.frame(f)
  local p=K.frame(m)
  u.main,u.body=m,p
  u.hero=K.frame(p)
  u.profile=K.frame(p)
  u.profile:EnableMouse(true)
  u.profile:SetScript("OnEnter",function(b) K.tip(b,L.sourceTip(b.entry)) end)
  u.profile:SetScript("OnLeave",K.untip)
  u.run=K.button(p,function()
    if not L.db.current and u.farm then L.control("start",u.farm)
    else L.control("toggle") end
  end,function()
    return L.db.current and "Pause or resume this run" or "Start a new manual run under this name"
  end)
  u.finish=K.button(p,function() L.control("finish") end)
  u.runs=K.button(m,function() switch("runs") end)
  u.monsters=K.button(m,function() switch("monsters",not next(u.runSelection)) end)
  u.large=K.button(m,function()
    u.size=u.size==13 and 15 or 13
    L.db.options.largeLog=u.size==15
    L.paint()
  end,"Change text size")
  u.compact=K.button(m,L.togglePop,"Show the movable tracker")
  u.close=K.button(m,function() f:Hide() end,"Close. Tracking continues.")
  u.live=K.button(m,function() L.showLive() end,"Open the current run")
  u.all=K.button(p,function() scope(u,true) end,"All runs, the archive and kills outside runs")
  u.thisRun=K.button(p,function() scope(u,false) end,"Return to the runs being reviewed")
  u.ah=K.button(p,function() L.db.mode="ah" L.refresh() end,"Auction value after 5% fee, with vendor fallback")
  u.vendor=K.button(p,function() L.db.mode="vendor" L.refresh() end,"Vendor sell value")
  u.backReview=K.button(p,function() restore(u) end,"Return to your earlier review")
  u.backMonsters=K.button(p,function() L.choose(nil) end,"Return to the monster list")
  u.pool=K.button(p,function() setPane(u,"loot") L.refresh() end)
  u.viewLoot=K.button(p,function() setPane(u,"loot") L.refresh() end)
  u.compare=K.button(p,function() visits(u) end,"Compare the times, kills and earnings of individual visits")
  u.rateGross=K.button(p,function() u.netRate=false L.paint() end,"Value per hour before consumables")
  u.rateNet=K.button(p,function() u.netRate=true L.paint() end,"Net requires complete supply and loot prices")
  u.showCosts=function()
    if u.view.tracked==0 and not L.db.options.costs and L.db.current and
        u.selected and u.selected[#L.db.runs] then
      u.openSettings(true)
      return
    end
    setPane(u,"costs")
    L.refresh()
  end
  u.costs=K.button(p,u.showCosts,"View consumables and correct usage or unit costs")
  u.trackCosts=K.button(p,function() u.openSettings(true) end,"Set up supply tracking")
  L.lists(u)
  L.historyControls(u)
  L.dungeonControls(u)
  editor(u)
  L.dialogs(u)
  sizing(u)
  u.conditional={u.new,u.run,u.finish,u.rename,u.delete,u.all,u.thisRun,u.backReview,u.backMonsters,
    u.profile,u.pool,u.costs,u.compare,u.viewLoot,u.addSupply,u.trackCosts,u.rateGross,u.rateNet,
    u.sessions.frame,u.visits.frame,u.checkAll,u.allFarms,u.farmPicker,u.clearChecks,u.archiveButton,
    u.findMonster,u.groupBy}
  f:SetScript("OnHide",function()
    p:Hide()
    u.dragging=nil
    L.closeMenus(u)
    L.closeDialog(u)
    u.mobs.search:ClearFocus()
    u.drops.search:ClearFocus()
    closeEditor(u)
    K.untip()
  end)
  local last=L.db.runs[#L.db.runs]
  if last then u.farmKey=L.farmKey(last) u.reveal=true end
  return u
end

local function header(u,w)
  local m,db=u.main,L.db
  local compact=w<915
  block(m,"band",0,0,w,53,C.bar,1,-3)
  K.fade(m,"glow",0,0,w,53,C.gold,.045)
  block(m,"bandLine",0,53,w,1,C.edge)
  K.round(m,block(m,"candleRim",12,13,27,27,C.metal,1,5))
  K.round(m,K.image(m,"candle",13,14,25,25,"Interface\\Icons\\INV_Misc_Candle_03",.06,.94,.06,.94))
  text(m,"title",45,0,160,53,"Kobold's Loot",C.gold,compact and 16 or 18,nil,true)
  local x=compact and 187 or floor(min(260,w*.23))
  draw(u.runs,x,0,68,54,"Farms",u.tab=="runs","tab",14)
  draw(u.monsters,x+76,0,91,54,"Monsters",u.tab=="monsters","tab",14)
  draw(u.large,w-231,10,36,33,u.size==13 and "A+" or "A-",false,"link",13)
  draw(u.settings,w-192,10,73,33,"Tracking",false,"link",13)
  draw(u.compact,w-115,10,77,33,"Pop out",false,"link",14)
  draw(u.close,w-36,10,32,33,"X",false,"link",14)
  u.live:SetShown(db.current==true)
  if db.current then
    local area=w-x-414
    at(u.live,m,x+171,3,area,46)
    K.clear(u.live)
    if area>165 then text(u.live,"zone",0,0,area-90,46,L.runTitle(db.runs[#db.runs]),C.ink,13,"RIGHT") end
    block(u.live,"status",area-80,20,6,6,db.since and C.live or C.partial)
  end
end

local function activeSeconds(u)
  local db=L.db
  local active=db.current and (not u.selected or u.selected[#db.runs])
  return u.view.elapsed+(active and db.since and max(0,L.now()-db.since) or 0)
end

local function netValue(v)
  return L.netReturn(v.timedValue,v.tracked>0 and v.cost,v.missing>0,v.costPartial or v.missingCosts>0)
end

local function values(u)
  local v,seconds=u.view,activeSeconds(u)
  local net=netValue(v)
  local money=v.timedValue
  if u.netRate then money=net end
  local rate=L.hourly(money,seconds)
  local function stat(i,value,color)
    local col=u.metrics[i]
    local fs=text(u.hero,"value"..i,col.x,u.statY+20,col.w,31,value,color or C.title,col.size,col.align)
    local real=L.call(fs.GetUnboundedStringWidth,fs) or fs:GetStringWidth() or 0
    if real>col.w then K.font(fs,max(12,floor(col.size*col.w/real))) end
  end
  local function price(i,value,partial)
    return (partial and "~" or "")..cash(value,u.metrics[i].w<142)
  end
  local avg=v.runs>1 and K.time(floor(seconds/v.runs+.5)) or K.num(v.pieces)
  if u.expenses then
    stat(1,price(1,L.hourly(net,seconds)),net and (net<0 and C.bad or C.live) or C.dim)
    stat(2,price(2,net),net and (net<0 and C.bad or C.live) or C.dim)
    stat(3,price(3,v.timedValue,v.missing>0))
    stat(4,price(4,v.tracked>0 and v.cost or nil,v.costPartial or v.missingCosts>0),C.partial)
    stat(5,v.tracked.." / "..v.runs)
  else
    stat(1,price(1,rate,not u.netRate and v.missing>0),u.netRate and (net and (net<0 and C.bad or C.live) or C.dim) or C.gold)
    stat(2,price(2,v.value,v.missing>0))
    stat(3,K.time(seconds))
    stat(4,avg)
    stat(5,K.num(v.kills))
  end
end

function L.clock()
  L.popClock()
  local db,u=L.db,L.ui
  if not u or not u.frame:IsShown() or not u.view or not u.metrics then return end
  local now=L.now()
  if db.current then
    text(u.live,"timer",u.live:GetWidth()-71,0,71,46,K.time(L.elapsed(db,now)),C.ink,14,"RIGHT")
    L.historyClock(u,now)
  end
  values(u)
end

local function hero(u,x,y,w,h)
  local p,v,run=u.hero,u.view,u.inspect
  K.clear(p)
  at(p,u.body,x,y,w,h)
  local title=L.farmLabel(u)
  local details=u.tab=="runs" and run
  local buttons=x+w
  local function action(b,width,label,style)
    buttons=buttons-width
    draw(b,buttons,y+11,width,30,label,false,style or "link",13)
    buttons=buttons-4
  end
  if details then
    title=title.."  #"..(L.visitNumber(run) or "")
    if run==L.tracking:current() then
      action(u.finish,76,"Finish","action")
      action(u.run,66,L.db.since and "Pause" or "Resume")
    elseif not L.db.current then action(u.run,89,"Run again","action") end
    action(u.delete,66,"Delete")
    u.delete.txt:SetTextColor(unpack(C.bad))
    action(u.rename,68,"Rename")
    action(u.backReview,76,u.review and "< Back" or "< Runs")
  else
    if u.tab=="runs" and not u.archive then action(u.new,88,"Start run","action") end
    local count
    if u.lifetime then count=K.count(v.outside,"outside kill")
    elseif not u.archive and not run and u.checkedCount>0 then
      action(u.clearChecks,48,"Clear")
      count=u.checkedCount.." of "..#u.available.." selected"
    else count=K.count(v.runs,"run") end
    local width=math.min(184,max(76,#count*7+9))
    buttons=buttons-width-6
    text(p,"selection",buttons-x,3,width,46,count,u.checkedCount>0 and not u.lifetime and C.gold or C.dim,13,"RIGHT")
  end
  local titleWidth=buttons-x-12
  local heading=text(p,"heading",0,1,titleWidth,49,title,C.title,w<750 and 23 or 26,nil,true)
  if (heading:GetStringWidth() or 0)>titleWidth then K.font(heading,18,true) end
  local labels=u.expenses and {"Net / hour","Net","Loot value","Known costs","Tracked"} or
    {u.netRate and "Net / hour" or "Value / hour","Total value","Active time",v.runs>1 and "Avg. run" or "Items","Kills"}
  local spans=u.expenses and {.235,.453,.665,.875,1} or {.272,.54,.758,.909,1}
  local offset=0
  local pos=h-55
  u.statY=pos
  u.metrics={}
  for i,label in ipairs(labels) do
    local right=floor(w*spans[i])
    local width=right-offset-(i<5 and 8 or 0)
    local align=i==5 and "RIGHT" or "LEFT"
    local size=(w>=795 and 20 or w>=686 and 18 or 16)+(u.size-13)
    if u.expenses and i>=3 then size=size-2 end
    u.metrics[i]={x=offset,w=width,size=size,align=align}
    text(p,"label"..i,offset,pos,width,20,label,C.dim,u.size,align)
    offset=right
  end
end

local function tabs(u,x,y,w)
  local left=x
  if not u.archive then
    draw(u.compare,x,y,61,38,"Runs",u.comparing,"tab",u.size+1)
    left=x+66
  end
  draw(u.pool,left,y,56,38,"Loot",u.pane=="loot","tab",u.size+1)
  draw(u.costs,left+61,y,60,38,"Costs",u.expenses,"tab",u.size+1)
  if u.comparing then
    if u.hasCosts then
      draw(u.rateGross,x+w-303,y,62,38,"Gross",not u.netRate,"tab")
      draw(u.rateNet,x+w-238,y,46,38,"Net",u.netRate,"tab")
    end
    draw(u.viewLoot,x+w-171,y,171,38,u.checkedCount>0 and "View selected loot  >" or "View all loot  >",true,"link",14)
    u.viewLoot.txt:SetTextColor(unpack(C.gold))
  elseif u.expenses then
    if u.costRun and u.costRun.supplies then draw(u.addSupply,x+w-291,y+3,109,29,"Add usage",true,"link")
    else draw(u.trackCosts,x+w-299,y+3,119,29,"Cost tracking",true,"link") end
    K.field(u.drops.search,x+w-176,y+3,176,29,"Search supplies")
  else
    if w>=700 then K.field(u.drops.search,x+w-357,y+3,170,29,"Search items")
    else K.field(u.drops.search,x+195,y+3,w-391,29,"Search") end
    L.drawGroup(u,x+w-115,y+3)
  end
  block(u.body,"tabLine",x,y+37,w,1,C.edge)
end

local function sourceProfile(u,x,y,w)
  local entry,src=u.byID[u.source],u.listView
  local b=u.profile
  K.clear(b)
  b.entry=entry
  at(b,u.body,x,y,w,61)
  b:Show()
  local inset=entry.npc and K.portrait(b,entry.npc,2,4,50) or 3
  text(b,"name",inset,5,w*.55-inset,25,entry.name,C.title,u.size+3)
  local level=entry.npc and L.monsterLabel(entry.npc) or "Unattributed loot"
  text(b,"level",inset,30,w*.55-inset,21,level,C.dim,u.size-1)
  local summary=K.count(src.kills,"kill").."   ·   "..cash(src.valuePerKill,true).." / kill"
  if not entry.data then summary="No linked loot" end
  text(b,"kills",w*.54,7,w*.46,21,summary,C.ink,u.size,"RIGHT")
  text(b,"total",w*.54,29,w*.46,22,K.count(src.pieces,"item").."    "..cash(src.value),C.gold,u.size+1,"RIGHT")
end

local function notice(u,src)
  local notes={}
  if u.expenses then
    if src.tracked==0 then return "Enable consumable tracking for future runs.",C.dim end
    if src.costPartial then notes[#notes+1]="Partial supply record" end
    if src.missingCosts>0 then notes[#notes+1]=K.count(src.missingCosts,"unpriced unit").."  ·  Click a supply to set its price" end
    if src.missing>0 then notes[#notes+1]="Some loot is unpriced" end
    if #notes==0 then
      return u.costRun and "Select a supply to edit its price or quantity." or "Open one run to correct supply usage.",C.dim
    end
    return table.concat(notes,"   ·   "),C.partial
  end
  if src.emptyLoot>0 then notes[#notes+1]=L.emptyLabel(src) end
  if src.missing>0 then notes[#notes+1]=K.count(src.missing,"unpriced item").." excluded" end
  if src.incomplete then notes[#notes+1]="Incomplete kill count"
  elseif src.untracked then notes[#notes+1]="Averages exclude loot without a kill" end
  if #notes>0 then return table.concat(notes,"   ·   "),C.partial end
  return K.count(src.pieces,"item"),C.dim
end

local function itemPane(u,x,y,w,h)
  local src,p=u.listView,u.body
  local monsters=u.tab=="monsters"
  if monsters then
    draw(u.backMonsters,x,y,116,36,"< Monsters",false,"link",14)
    K.dropdown(u.findMonster,x+122,y+2,min(226,w-330),31,"Switch monster")
    K.field(u.drops.search,x+w-185,y+3,185,29,"Search items")
    y,h=y+37,h-37
  elseif not u.expenses then
    L.filters(u,x,y,w,false)
    y,h=y+56,h-56
  end
  if u.source and not u.expenses then
    sourceProfile(u,x,y,w)
    y,h=y+61,h-61
  end
  if u.expenses then
    text(p,"costNote",x+4,y+3,w-8,28,"Replacement cost for supplies used during the selected runs",C.dim,13)
    y,h=y+32,h-32
  end
  local caption,color=notice(u,src)
  local width=w
  if not u.expenses then
    width=w-min(w-230,326)
    local money="Coin   "..cash(src.coin,true).."      Items   "..cash(src.value-src.coin,true)
    text(p,"breakdown",x+width,y+h-31,w-width-5,29,money,C.ink,w<725 and 12 or 13,"RIGHT")
  end
  text(p,"foot",x+4,y+h-31,width-8,29,caption,color,13)
  L.itemList(u,x,y,w,h-34)
end

local function body(u,w,h)
  local p=u.body
  local rail=w>=959 and floor(min(284,w*.235)) or w>=805 and 181 or 0
  local pad=w>=980 and 22 or 14
  local x,y=rail+pad,rail==0 and 39 or 5
  local width=w-x-pad
  local headerHeight=h>=552 and 123 or 108
  local row=itemFor(u)
  local bottom=h-(row and 80 or 12)
  L.rail(u,rail,row and bottom or h)
  hero(u,x,y,width,headerHeight)
  y=y+headerHeight+3
  if u.tab=="monsters" then
    if u.source then itemPane(u,x,y,width,bottom-y)
    else
      local start=L.filters(u,x,y-8,width,true)
      local right=x+width
      draw(u.all,right-77,y+2,77,34,"All time",u.lifetime,"tab",13)
      if next(u.runSelection) then draw(u.thisRun,right-182,y+2,101,34,"Current runs",not u.lifetime,"tab",13) end
      local size=min(200,width-start-193)
      K.field(u.mobs.search,right-189-size,y+3,size,29,"Search monsters")
      block(p,"tabLine",x,y+35,width,1,C.edge)
      L.monsterList(u,x,y+36,width,bottom-y-36)
    end
  else
    tabs(u,x,y,width)
    y=y+38
    if u.comparing then L.paintVisits(u,x,y,width,bottom-y)
    else itemPane(u,x,y,width,bottom-y) end
  end
  if row then editorPaint(u,w,h-72,row) end
end

function L.paint()
  local u=L.ui
  if not u or not u.view or not u.frame:IsShown() or u.painting then return end
  u.painting=true
  K.clear(u.body)
  K.clear(u.main)
  local w,h=layout(u)
  header(u,w)
  for _,b in ipairs(u.conditional) do b:Hide() end
  for _,list in ipairs({u.head,u.mobHead,u.visitHead,u.filters,u.tiles}) do
    for _,b in pairs(list) do b:Hide() end
  end
  local mobs=u.tab=="monsters" and not u.source
  if not mobs then u.mobs.frame:Hide() u.mobs.search:Hide() end
  if mobs or u.comparing then u.drops.frame:Hide() u.drops.search:Hide() end
  if not itemFor(u) then closeEditor(u) end
  body(u,w,h-54)
  L.paintDialog(u,w,h)
  u.painting=false
  L.clock()
end

function L.refresh()
  L.refreshPop()
  local u=L.ui
  if not u or not u.frame:IsShown() then return end
  u.prices,u.savedValues,u.visibleItems={},{},{}
  L.prepareHistory(u)
  local function price(id,cost) return L.priceFor(u,id,cost) end
  local grouped=u.tab=="runs" and u.pane=="loot"
  local group=grouped and u.group~="none" and u.group or nil
  local opts=grouped and {group=not (u.source or u.filterKind) and group or nil} or nil
  u.view=L.summary(L.db,u.selected,price,opts)
  if grouped or u.tab=="monsters" then L.prepareSources(u) end
  u.listView=u.view
  local filter=u.tab=="monsters" and u.mobKind or u.filterKind
  if u.source or filter then
    if u.source and not filter and group~="location" and u.view.sources[u.source] then
      u.listView=u.view.sources[u.source]
    else
      u.listView=L.summary(L.db,u.selected,price,{group=group,npc=u.source,kind=filter})
    end
  end
  u.hasCosts=false
  for _,i in ipairs(u.available) do
    if L.db.runs[i].supplies then u.hasCosts=true break end
  end
  u.costRun=nil
  if u.expenses and u.selected and u.view.runs==1 then u.costRun=L.db.runs[next(u.selected)] end
  if not u.hasCosts then u.netRate=false end
  L.paint()
end

function KoboldsLoot_Open()
  if not L.db then return end
  local u=L.ui or build()
  u.frame:Show()
  u.body:Show()
  u.frame:Raise()
  L.closeMenus(u)
  L.refresh()
end

local function say(message)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cfff2c14eKobold's Loot|r  "..message) end
end

local function slash(line)
  local db=L.db
  if not db then say("Save unavailable. Check the installed version.") return end
  local cmd,tail=(line or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd=cmd:lower()
  if cmd=="pop" then L.togglePop()
  elseif cmd=="start" then L.control("start",L.cleanName(tail))
  elseif cmd=="pause" and db.since or cmd=="resume" and db.current and not db.since then L.control("toggle")
  elseif cmd=="finish" then L.control("finish")
  elseif cmd=="use" then
    local item,qty,price=tail:match("^(%d+)%s*(%d*)%s*(%d*)$")
    if not item then item,qty,price=tail:match("^(.-|h|?r?)%s*(%d*)%s*(%d*)$") end
    if not item or not db.since or not db.options.costs or
        not L.addSupply(L.tracking:current(),item,qty=="" and "1" or qty,price) then
      say("Enable consumable costs during a run. Use /kloot use <item ID> [quantity] [copper each].")
    else say("Added to the current run's costs.") end
  elseif cmd=="status" then
    local kills=L.killStatus()
    if L.killRestricted then kills=kills.." · Some kill events restricted"
    elseif not L.killEvent then kills=kills.." · Loot only" end
    local supplies=not db.options.costs and "off" or L.noSupplyEvent and "manual only" or "on"
    say(kills.." · "..K.count(L.kills(db),"kill").." · Consumables "..supplies..
      (L.incomplete and " · Some data unreadable" or ""))
  elseif cmd=="resize" then
    if tail:lower()=="pop" then
      if not L.pop or not L.pop.frame:IsShown() then L.togglePop() end
      L.pop.grip:FocusResize()
    else
      KoboldsLoot_Open()
      L.ui.grip:FocusResize()
    end
  elseif cmd=="tracking" then KoboldsLoot_Open() L.ui.openSettings()
  elseif cmd=="monsters" then KoboldsLoot_Open() switch("monsters",true)
  elseif cmd=="" then KoboldsLoot_Open()
  else say("/kloot  ·  start [name]  ·  pause  ·  resume  ·  finish  ·  pop  ·  monsters  ·  tracking  ·  resize  ·  use  ·  status") end
end
SLASH_KOBOLDSLOOT1="/kloot"
if type(SlashCmdList)=="table" then SlashCmdList.KOBOLDSLOOT=slash end
