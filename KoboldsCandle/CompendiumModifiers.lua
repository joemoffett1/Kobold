-- In-place spell experiments. Only the active tab, scroll row and open
-- point selector live here. The simulation owns values shared across spells.
local NS=KoboldsCandleNS
local M={}
NS.CompendiumModifiers=M
local min,max,floor,ceil=math.min,math.max,math.floor,math.ceil
local panel,bar,edge={.135,.106,.085},{.096,.08,.072},{.29,.23,.15}
local muted,green,gold,blue={.74,.66,.54},{.68,.94,.47},{1,.8,.36},{.66,.83,1}
local notes={
  [2]="Choose active effects. Stacking is an estimate.",
  [3]="Conditional effects are excluded from a normal cast."
}
local races={
  [2]="Orc · Blood Fury increases spell power.",
  [3]="Dwarf · Hit chance does not affect damage per cast.",
  [6]="Tauren · No racial bonus to this spell.",
  [8]="Troll · Bonuses depend on the target and cast.",
  [96]="Skyborne · Bonuses depend on the target and cast."
}

local function talentAction(ctx,talents,label)
  local name=ctx.id==7 and label=="Clearcasting" and "Elemental Focus" or label:gsub("’","'")
  local talent=talents[name]
  if not talent then return end
  return function()
    local s=ctx.state
    s.pick,s.tree,s.query,s.scroll,s.modifierMenu=talent.id,talent.tree,"",0,nil
    s.legacyTalents=nil
    NS.Wiki.setTab("talents")
  end
end

local empty={
  "No talent adjustments are modeled for this spell.",
  "No conditional modifiers are modeled for this spell.",
  "No additional effects are listed for this spell."
}
-- Always keep the full, unabridged description in the tooltip.
local function caption(text,width,lines)
  local limit=max(5,floor((width-10)/6)*(lines or 1))
  if #text<=limit then return text end
  local prefix=text:sub(1,limit-3):gsub("[\194-\244][\128-\191]*$","")
  return prefix:gsub("%s+$","").."..."
end

function M.draw(ctx,x,y,w,h,sim,tile)
  if not sim then return end
  local s=ctx.state
  local lists={sim.talents or {},sim.modifiers or {},sim.other or {}}
  local tab=lists[s.modifierTab] and s.modifierTab or 1
  local rows=lists[tab]
  local compact=h<155 or w<470
  local head=compact and 24 or 35
  local note=notes[tab]
  if not sim.enabled and tab~=3 then note="Turn on Apply bonuses to preview changes." end
  local race=tab==2 and not sim.universal and races[s.race]
  if sim.universal and tab==3 then note="See the tooltip for full effect details." end
  if #rows==0 then note,race=nil,nil end
  local top=y+head+3
  local bottom=y+h-2
  if note then bottom=bottom-17 end
  if race then top=top+17 end
  local cols=tab==1 and 2 or 1
  if sim.universal and tab==1 and (compact or #rows==1) then cols=1 end
  local maxRows=ceil(#rows/cols)
  local count=max(1,floor((bottom-top)/(tab==3 and 51 or compact and 34 or 46)))
  local height=min(floor((bottom-top)/count),tab==3 and 61 or compact and 42 or 58)
  local last=max(1,maxRows-count+1)
  local first=min(last,max(1,s.modifierTop or 1))
  local function update()
    s.modifierMenu=nil
    ctx.refresh()
  end
  local function scroll(d)
    s.modifierTop=min(last,max(1,first-d))
    update()
  end
  local wheel=last>1 and scroll or nil
  tile(x,y,w,h,{bg=edge,wheel=wheel})
  tile(x+1,y+1,w-2,h-2,{bg=panel,wheel=wheel})
  tile(x+1,y+1,w-2,head,{bg=bar})
  local at=x+3
  for i,label in ipairs({"Talents","Modifiers","Other effects"}) do
    local width=(w<340 and {60,76,94} or {62,78,98})[i]
    if i==2 and sim.enabled then
      for _,m in ipairs(lists[2]) do
        if (m.points or 0)>0 then label=label.." •" break end
      end
    end
    tile(at,y+1,width,head-2,{label=label,align="CENTER",bg=bar,color=i==tab and gold or nil,
      role="line",tip=sim.universal and (label.." · "..#lists[i]) or nil,
      action=function() s.modifierTab,s.modifierTop=i,1 update() end})
    if i==tab then tile(at+5,y+head-1,width-10,2,{bg=gold}) end
    at=at+width
  end
  if wheel then
    for i,d in ipairs({1,-1}) do
      local active=d==1 and first>1 or d==-1 and first<last
      tile(x+w-96+(i-1)*21,y+1,21,head-2,{label=d==1 and "<" or ">",bg=bar,
        tip="Rows "..first.."–"..(first+count-1).." of "..maxRows,wheel=scroll,
        color=active and gold or muted,action=active and function() scroll(sim.universal and d*count or d) end or nil})
    end
  end
  tile(x+w-53,y+1,50,head-2,{label="Reset",bg=bar,align="CENTER",color=blue,role="line",
    tip="Clear points and modifiers for this spell",action=function() sim.reset() update() end})
  if #rows==0 then
    local target
    for i=1,3 do if #lists[i]>0 then target=i break end end
    local middle=top+floor((bottom-top)/2)
    tile(x+5,middle-24,w-10,24,{label=empty[tab],align="CENTER",role="line",bg=panel,color=muted})
    if target then
      tile(x+5,middle,w-10,22,{label=({"View talents","View modifiers","View other effects"})[target],
        role="line",align="CENTER",color=blue,bg=panel,
        action=function() s.modifierTab,s.modifierTop=target,1 update() end})
    else
      tile(x+5,middle,w-10,22,{label="Select a rank to inspect its effects.",role="line",align="CENTER",bg=panel})
    end
    return
  end
  if race then tile(x+6,top-17,w-12,17,{bg=panel,label=race,role="line",color=muted,wheel=wheel}) end
  if note then tile(x+6,bottom,w-12,17,{bg=panel,label=note,role="line",color=muted,wheel=wheel}) end
  local talents={}
  for _,t in ipairs((NS.CompendiumShaman or NS.WikiClassData).talents(ctx.id)) do
    if t.name then talents[t.name:gsub("’","'")]=t end
  end
  local width=floor((w-6)/cols)
  for index=(first-1)*cols+1,min(#rows,(first+count-1)*cols) do
    local row=rows[index]
    local left=x+3+(index-1)%cols*width
    local line=top+(ceil(index/cols)-first)*height
    local mid=line+floor(height/2)
    local function set(n) row.set(max(0,min(row.max,n))) update() end
    local menuKey=sim.universal and (tab.."/"..index.."/"..row.label) or row.label
    if row.set and sim.enabled and s.modifierMenu==menuKey then
      -- Keep all choices in the same row so no popup can cover the ranks.
      local step=floor((width-8)/(row.max+1))
      tile(left,line,width,16,{bg=panel,label=caption(row.label,width),role="line",color=gold,
        action=update,tip="Close without changing points"})
      if step<23 then
        -- Stacks can greatly outnumber the choices in an ordinary talent.
        local size=floor((width-8)/5)
        for i,value in ipairs({0,max(0,row.points-1),row.points,min(row.max,row.points+1),row.max}) do
          tile(left+4+(i-1)*size,line+16,size-1,height-17,{
            label=({"Min","-",tostring(row.points),"+","Max"})[i],active=i==3,role="line",
            align="CENTER",tip="Set "..value,action=function() set(value) end})
        end
      else
        for n=0,row.max do
          tile(left+4+n*step,line+16,step-1,height-17,{label=tostring(n),active=n==row.points,
            align="CENTER",action=function() set(n) end})
        end
      end
    else
      local effect=row.describe and row.describe(sim) or row.effect or ""
      local tip={row.label,effect}
      if row.describe then tip[#tip+1]=row.effect end
      local jump=talentAction(ctx,talents,row.label)
      if jump then tip[#tip+1]="Open in Talents" end
      local size=row.icon and (compact and 24 or 32) or 0
      local start=left+size+5
      local nameWidth=width-size-9
      if row.set then
        local knob=row.max>=10 and 71 or compact and 45 or 54
        nameWidth=nameWidth-knob-2
        local label=row.max==1 and (row.points==1 and "On" or "Off") or row.points.." / "..row.max.." v"
        if row.max>=100 then label=row.points.."/"..row.max.." v" end
        if row.id=="mael" then label=row.points..(row.points==1 and " stack" or " stacks") end
        local function choose()
          if row.max==1 then set(1-row.points) else s.modifierMenu=menuKey ctx.refresh() end
        end
        local px=left+width-knob-5
        tile(px,mid-12,knob,24,{bg=edge})
        tile(px+1,mid-11,knob-2,22,{label=label,bg=bar,align="CENTER",
          color=sim.enabled and gold or muted,role=compact and "pgLabel" or "line",
          tip={row.label,effect,sim.enabled and "Click to select or scroll to adjust" or "Apply bonuses is off"},
          action=sim.enabled and choose or nil,wheel=sim.enabled and function(d) set(row.points+d) end or wheel})
      end
      if size>0 then
        tile(left+5,mid-floor(size/2),size,size,{icon=row.icon,bg=edge,tip=tip,action=jump,wheel=wheel})
      end
      local title=row.label
      if sim.universal then title=caption(title,nameWidth) end
      if nameWidth<105 and row.id=="wave" then title="Imp. Healing Wave" end
      tile(start,line+1,nameWidth,tab==3 and 16 or floor(height/2)-1,
        {label=title,bg=panel,role=nameWidth<121 and "small" or compact and "line" or "pgBody",tip=tip,action=jump,wheel=wheel})
      local effectY=tab==3 and line+17 or mid
      if nameWidth<164 then
        effect=effect:gsub(" sec","s"):gsub(" at 1 point"," at 1 pt")
      elseif row.id=="mael" and nameWidth<340 then
        effect=caption(effect,nameWidth)
      end
      local effectH=line+height-effectY-1
      local wrap=tab==3 or sim.universal and effectH>=26
      if sim.universal then effect=caption(effect,nameWidth,wrap and 2 or 1) end
      tile(start,effectY,nameWidth,effectH,{label=effect,role=compact and "pgLabel" or "line",
        wrap=wrap,bg=panel,color=sim.enabled and (row.points or 0)>0 and green or muted,tip=tip,action=jump,wheel=wheel})
    end
    tile(left+5,line+height-1,width-10,1,{bg=edge})
  end
end
