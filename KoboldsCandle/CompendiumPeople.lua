-- Person B. Project the native creature profile without replacing its work queue or picks.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local P = {}
NS.CompendiumPeople = P

local services = {
  {4,"Vendor"},{8,"Flight master"},{16,"Trainer"},{128,"Innkeeper"},
  {256,"Banker"},{16384,"Repairs"},
}
local function roles(flags)
  flags=tonumber(flags) or 0
  local labels={}
  for _,service in ipairs(services) do
    if math.floor(flags/service[1])%2==1 then labels[#labels+1]=service[2] end
  end
  return labels
end
local function jobs(id)
  local npc=NS.DB and NS.DB.npc(id,NS.WikiCreature.side())
  return roles(npc and npc.flags)
end

-- Once the NPC's own job has finished, let Wiki cancel the zone scan on exit.
-- This is only needed on the small, location-only page.
function P.prepare(data,ctx)
  local f=data.facts
  -- A combat profile can request the same sliced index for its Kin tab.
  -- Keep the scan out of ordinary creature opens and the login path.
  local visit=NS.Wiki.visit and NS.Wiki.visit()
  local state=visit and visit.redesign
  if state and state.section=="Kin" and state.kinMap then
    local scan=NS.WikiPlaceData.scan(state.kinMap)
    if scan and not scan.ready then
      NS.Wiki.wait({oneSlice=true,batch=true,step=function() return not scan.cancelled and scan.step() end})
    end
    return
  end
  if not (f.places and f.places[1]) or f.rank==3 or f.trainer or (f.fights and f.fights[1]) then return end
  for _,key in ipairs({"drops","sells","teaches","quests","casts","combat","xp"}) do
    if f[key] and f[key][1] then return end
  end
  if f.type and f.type:lower()~="humanoid" then return end
  local want=tonumber(tostring(data.incoming):match("^m?(%d+)$"))
  local map=f.places[1].map
  for _,p in ipairs(f.places) do if p.map==want then map=want break end end
  local scan=NS.WikiPlaceData.scan(map)
  if scan and not scan.ready then
    NS.Wiki.wait({oneSlice=true,step=function() return not scan.cancelled and scan.step() end})
  end
end

-- The profile knows most services. The remaining town guards have a name and a
-- sighting but sometimes neither a side nor a job. Never infer from hostility.
function P.matches(ctx)
  local profile = ctx.model and ctx.model.profile
  if not profile then return false end
  local f = NS.WikiData.creature(ctx.id, {side=NS.WikiCreature.side()})
  if not f or not f.name or f.rank == 3 or (f.fights and f.fights[1]) then return false end
  if profile.roles.Sells or profile.roles.Teaches or f.trainer then return true end
  if #jobs(ctx.id)>0 then return true end
  for _,q in ipairs(f.quests or {}) do
    if q.role=="starts" or q.role=="ends" then return true end
  end
  -- A side can also mark a faction-aligned combat target. Objective and
  -- incidental quest-item rows do not make that target a quest giver.
  if not f.ready or profile.roles.Drops then return false end
  for _, key in ipairs({"drops","combat","xp"}) do
    if f[key] and f[key][1] then return false end
  end
  return profile.person or not f.type or f.type:lower()=="humanoid"
end

local icons = {
  Teaches="Interface\\Icons\\INV_Misc_Book_09", Sells="Interface\\Icons\\INV_Misc_Coin_01",
  Quests="Interface\\Icons\\INV_Misc_Note_01", Locations="Interface\\Icons\\INV_Misc_Map_01",
}
local labels = {Teaches="Lessons",Sells="Goods",Locations="Where",Flights="Destinations",Nearby="Services"}
local function reset(state)
  state.scroll,state.query,state.order,state.reverse,state.flat=0,nil,nil,nil,nil
end
local function tab(ctx, t, key)
  local role=t.key
  local label=labels[role] or role
  return {label=label..(t.count and " "..t.count or ""), active=role==key, action=function()
    if role~=key then
      reset(ctx.state)
      ctx.state.section=role
      if role=="Flights" or role=="Nearby" or role==ctx.tab then ctx.refresh() else NS.Wiki.setTab(role) end
    end
  end}
end

local function currentPoint(ctx, p)
  local point=p.points[p.point or 1]
  for _, at in ipairs(p.points) do
    if at.id and at.id==ctx.state.point then point=at break end
  end
  return point
end

local function detail(ctx, p, point)
  local lines={}
  local d={title=point and point.zone or "Where",lines=lines,icon=icons.Locations}
  if point then
    d.map={map=point.map,zone=point.zone,label=point.zone,profile=true,marks=point.marks or {},
      point=point.id,x=point.x,y=point.y,visit=NS.Wiki.visit and NS.Wiki.visit()}
    lines[1]={label="Open zone",value=point.at or "Unknown",action={kind="place",id=point.map}}
  else
    lines[1]={label="Location unknown"}
  end
  local offered=jobs(ctx.id)
  if #offered>0 then lines[#lines+1]=table.concat(offered," / ") end
  if p.key=="Teaches" then lines[#lines+1]="Confirm eligibility at the trainer" end
  if p.key=="Sells" then lines[#lines+1]="Prices before discounts" end
  if not p.loading then
    for _,job in ipairs(offered) do
      if job=="Vendor" and not p.roles.Sells then lines[#lines+1]="Stock unavailable" end
      if job=="Trainer" and not p.roles.Teaches then lines[#lines+1]="Lessons unavailable" end
    end
  end
  for _, stat in ipairs(p.stats or {}) do
    lines[#lines+1]={label=stat.label,value=tostring(stat.value),tip=stat.tip}
  end
  if point then
    lines[#lines+1]={label="Services in this zone",action={kind="people",id=point.map}}
  end
  lines[#lines+1]={label="NPCs and monsters",action={kind="creatures"}}
  return d
end

local function search(ctx,v,hint)
  local state=ctx.state
  local fold=NS.Names.fold
  local query=fold(state.query or "") or ""
  v.filter={value=state.query or "",placeholder=hint,change=function(q)
    state.query,state.scroll=q,0
    ctx.refresh()
  end}
  return function(text) return query=="" or (fold(text) or ""):find(query,1,true) end
end

local function nearby(ctx,v,map)
  local scan=NS.WikiPlaceData.scan(map.map)
  v.columns={{label="Services in "..map.zone,width=1.3},{label="Role",width=1}}
  v.empty="Reading local services..."
  if not scan or scan.missing then v.empty="Service records unavailable" return end
  if not scan.ready then return end
  local matches=search(ctx,v,"Name or service")
  for _,r in ipairs(scan.rows) do
    if r.id~=ctx.id and not r.critter and r.name and not NS.Wiki.hidden("creature",r.id) then
      local labels=roles(r.flags)
      if math.floor((tonumber(r.flags) or 0)/2)%2==1 then labels[#labels+1]="Quest giver" end
      if #labels>0 then
        local role=labels[1]=="Quest giver" and labels[1] or r.title or labels[1]
        local text=table.concat(labels,", ")
        if matches(r.name.." "..role.." "..text) then
          v.rows[#v.rows+1]={label=r.name,colour={.41,.71,1},cells={role},tip={r.name,role,text},
            action={kind="person",id=r.id,variant="m"..map.map}}
        end
      end
    end
  end
  table.sort(v.rows,function(a,b) return a.label<b.label end)
  v.columns[1].label=v.columns[1].label.."  "..#v.rows
  v.empty="No matching services"
end

local function flightPoint(ctx,map)
  if not map or not map.x then return end
  local active=false
  for _,job in ipairs(jobs(ctx.id)) do if job=="Flight master" then active=true end end
  if not active then return end
  local closest,distance=nil,1
  for _,fp in ipairs(NS.WikiPlaceData.flights(map.map)) do
    if fp.x and fp.y then
      local d=(fp.x-map.x)^2+(fp.y-map.y)^2
      if d<distance then closest,distance=fp,d end
    end
  end
  return closest
end

-- Direct legs come from TaxiPath. A measured multi-leg time takes precedence
-- over the sum of the two segments. Never infer a missing time from distance.
local function routes(start)
  local pd=NS.WikiPlaceData
  local list,seen,times={},{[start.id]=true},{}
  local function allowed(to)
    return not seen[to.id] and to.cmap==start.cmap and
      (start.side=="both" or to.side=="both" or not to.side or to.side==start.side)
  end
  for _,leg in ipairs(pd.flightsFrom(start)) do
    if leg.through then times[leg.to.id]=leg.seconds
    elseif allowed(leg.to) then
      seen[leg.to.id]=true
      list[#list+1]=leg
    end
  end
  local count=#list
  for i=1,count do
    local first=list[i]
    for _,second in ipairs(pd.flightsFrom(first.to)) do
      if not second.through and allowed(second.to) then
        seen[second.to.id]=true
        list[#list+1]={to=second.to,via=first.to,
          cost=first.cost and second.cost and first.cost+second.cost,
          seconds=times[second.to.id] or (first.seconds and second.seconds and first.seconds+second.seconds)}
      end
    end
  end
  table.sort(list,function(a,b)
    if (not a.via)~=(not b.via) then return not a.via end
    if a.cost==b.cost then return a.to.name<b.to.name end
    return (a.cost or math.huge)<(b.cost or math.huge)
  end)
  return list
end

local function destinations(ctx,v,fp,flights)
  local matches=search(ctx,v,"Destination or connection")
  v.columns={{label="Destination",width=3},{label="Via",width=2},{label="Time",width=1},{label="Cost",width=1.4}}
  local marks,chosen={}
  -- The destination list is the legend. Hide continent labels and keep
  -- the exact stop numbers, even for neighbouring routes.
  v.flightMap={map=fp.cmap,label=fp.name,marks=marks,x=fp.cx,y=fp.cy,
    embed={atlas=true,source=true,mark=ctx.small and 11 or 14}}
  for _,leg in ipairs(flights) do
    local dest=leg.to
    local via=leg.via and NS.WikiPlaceData.fpName(leg.via) or "Direct"
    if matches(dest.name.." "..via) then
      local n=#v.rows+1
      if dest.cx and dest.cy then marks[#marks+1]={x=dest.cx/100,y=dest.cy/100,text=tostring(n),ink="pgRed",row=n} end
      local sec=leg.seconds and math.floor(leg.seconds+.5)
      local time=sec and string.format("%d:%02d",math.floor(sec/60),sec%60) or "—"
      if ctx.state.flight==dest.id then chosen=n end
      v.rows[n]={label=n..". "..NS.WikiPlaceData.fpName(dest),key=dest.id,cells={via,time,NS.Wiki.money(leg.cost) or "—"},
        cellActions=leg.via and leg.via.map and {{kind="place",id=leg.via.map}},
        colour={.41,.71,1},tip={dest.name,via,time},action=dest.map and {kind="place",id=dest.map}}
    end
  end
  if v.rows[1] then v.rows[chosen or 1].selected=true end
  for _,mark in ipairs(marks) do
    local row=v.rows[mark.row]
    if row.selected then mark.active,mark.ink=true,nil end
    mark.pick=function()
      ctx.state.flight,ctx.state.scroll=row.key,(mark.row-1)*v.rowHeight
      ctx.state.shellCursor,ctx.state.shellTarget=nil,nil
      ctx.refresh()
    end
  end
  v.empty="No recorded destinations match"
end

-- Only keep columns that fit alongside the location panel. Other fields
-- remain in the hover text and searchable, including recipe materials.
local fields = {
  Sells={"name","goodsType","reqLevel","pack","price"}, Teaches={"name","level","skill","fee"},
  Quests={"name","starts","ends","level"}, Drops={"name","how","chance"},
}
local weights={name=4.7,level=1,reqLevel=1,pack=.8,itemLevel=1.3,stock=1,goodsType=2.7,skill=1,fee=1.7,price=2,starts=2.8,ends=2.8,materials=2.6}

local function ingredients(r)
  local out={}
  for i,mat in ipairs(r.materials or {}) do
    if i>4 then out[#out+1]="+" break end
    local it=NS.Skin.item(mat.item)
    local icon=it and it.icon
    out[#out+1]=(mat.count or 1)..(icon and ("|T"..icon..":15:15|t") or "x")
  end
  return table.concat(out," ")
end

local function endpoints(id,npc,env)
  local q=NS.DB.quest(id,env.side)
  local function first(ref)
    local people=NS.WikiQuest.people(ref,env)
    for _,p in ipairs(people) do if p.kind=="npc" and p.id==npc then return p end end
    return people[1]
  end
  local a,b=first(q and q.starts),first(q and q.ends)
  local function target(p)
    if p and not (p.kind=="npc" and p.id==npc) then return p.link end
  end
  local links={target(a),target(b)}
  local other=links[1] and a or links[2] and b
  return a and a.name or "—",b and b.name or "—",other and other.link,other and other.name,links
end

local function sortRows(ctx,v)
  local state=ctx.state
  local n
  for i,c in ipairs(v.columns) do
    c.active=state.order==c.key
    if c.active then n=i end
    c.desc=c.active and state.reverse
    c.action=function()
      state.reverse=state.order==c.key and not state.reverse
      state.order,state.scroll=c.key,0
      ctx.refresh()
    end
  end
  if not n then return end
  table.sort(v.rows,function(a,b)
    local x,y=a.sort[n],b.sort[n]
    if x==y then return a.index<b.index end
    if x==nil or y==nil then return y==nil end
    if type(x)~=type(y) then x,y=tostring(x),tostring(y) end
    if state.reverse then return y<x end
    return x<y
  end)
end
local function trainer(ctx,lines)
  local f=NS.WikiData.creature(ctx.id,{side=NS.WikiCreature.side()})
  local env=NS.WikiQuest.env()
  local skill
  for _,lesson in ipairs(f.teaches or {}) do
    if lesson.skillLine then
      if skill and skill~=lesson.skillLine then return nil,env end
      skill=lesson.skillLine
    end
  end
  if skill then
    local have=env.skill and env.skill[skill]
    if not have and env.skill and env.skillAll then have=0 end
    table.insert(lines,2,{label="Your skill",value=tostring(have or "Unknown"),
      action={kind="profession",id=skill}})
  end
  return skill,env
end

-- Group stock in the vendor's original order, lessons by training tier.
-- A column sort always compares the entire filtered list.
local function groupStock(ctx,v,lessons)
  local groups,names={},{}
  for _,r in ipairs(v.rows) do
    local key=r.group or "Other"
    if not groups[key] then
      groups[key]={}
      names[#names+1]=key
    end
    table.insert(groups[key],r)
  end
  if #names<2 then return end
  local state=ctx.state
  local flat=state.flat or state.order
  v.tabs[#v.tabs+1]={label=flat and "Group rows" or "Flat list",action=function()
    state.flat,state.order,state.reverse,state.scroll=not flat,nil,nil,0
    ctx.refresh()
  end}
  if flat then return end
  if lessons then names={"Apprentice","Journeyman","Expert","Artisan","Other"} end
  v.rows={}
  for _,name in ipairs(names) do
    local group=groups[name]
    if group then
      v.rows[#v.rows+1]={label=name.."   "..#group,colour={1,.78,.35},key="group:"..name,header=true}
      for _,row in ipairs(group) do v.rows[#v.rows+1]=row end
    end
  end
end

local function serviceRows(ctx, v, s, key)
  local state=ctx.state
  local fold=NS.Names.fold
  local query=fold(state.query or "") or ""
  local hint=key=="Locations" and "Find a zone" or "Find "..(labels[key] or key):lower()
  v.filter={value=state.query or "",placeholder=hint,change=function(q)
    state.query,state.scroll=q,0
    ctx.refresh()
  end}
  local cols,byKey={},{}
  for _, c in ipairs(s.columns) do byKey[c.key]=c end
  local compact=ctx.small and key=="Sells"
  local wanted=fields[key]
  if key=="Teaches" and byKey.ingredients then
    wanted={"name","skill","materials","fee"}
    byKey.materials={key="materials",title="Reagents",text=ingredients}
  elseif key=="Teaches" then
    wanted={"name","level","fee"}
  elseif key=="Quests" then
    byKey.starts={key="starts",title="Starts at"}
    byKey.ends={key="ends",title="Ends at"}
  elseif key=="Sells" then
    wanted=compact and {"name","goodsType","reqLevel"} or {"name","goodsType","itemLevel","reqLevel"}
    local stock,packs
    for _,r in ipairs(s.rows) do
      if r.limited or (tonumber(r.stock) or 0)>0 then stock=true end
      if (tonumber(r.pack) or 0)>1 then packs=true end
    end
    if stock then wanted[#wanted+1]="stock" end
    if packs and not compact then wanted[#wanted+1]="pack" end
    wanted[#wanted+1]="price"
  end
  if wanted then
    for _, k in ipairs(wanted) do
      if byKey[k] then cols[#cols+1]=byKey[k] end
    end
  else cols=s.columns end
  v.columns={}
  for i,c in ipairs(cols) do
    v.columns[i]={key=c.key,label=c.key=="reqLevel" and "Level" or c.key=="stock" and "Stock" or c.title,width=weights[c.key] or (i==1 and 3 or 1.5)}
    if compact and c.key=="name" then v.columns[i].width=5.55 end
  end
  local display={columns=cols,link=s.link,tip=s.tip,itemOf=s.itemOf,spellOf=s.spellOf}
  local skill,env
  if key=="Teaches" then
    skill,env=trainer(ctx,v.detail.lines)
    -- Keep the taught spell for tooltips. Only a verified lesson link,
    -- recipe or profession can supply a destination.
    display.spellOf=nil
  end
  local casts={}
  if key=="Abilities" and NS.WikiDungeon and NS.WikiDungeon.castsOf then
    for _,cast in ipairs(NS.WikiDungeon.castsOf(ctx.id)) do casts[cast.spell]=cast end
  end
  local questEnv=key=="Quests" and NS.DB and NS.WikiQuest and NS.WikiQuest.env()
  for i,r in ipairs(s.rows) do
    if key=="Quests" and NS.DB and NS.WikiQuest then
      local copy={}
      for k,val in pairs(r) do copy[k]=val end
      copy.starts,copy.ends,copy.other,copy.otherName,copy.links=endpoints(r.quest,ctx.id,questEnv)
      r=copy
    end
    local row=NS.CompendiumModel.row(display,r)
    local extra={}
    row.item,row.index,row.sort=r.item,i,{}
    local cast=casts[r.spell]
    if cast then
      row.label=cast.name or row.label
      if cast.effect then extra[#extra+1]=cast.effect end
    end
    if key=="Sells" then
      local wi=NS.WikiItem
      local item=wi and wi.head(r.item)
      row.group=item and wi.CLASS[item.class] or "Miscellaneous"
    elseif skill and tonumber(r.skill) then
      local n=tonumber(r.skill)
      row.group=n>=225 and "Artisan" or n>=150 and "Expert" or n>=75 and "Journeyman" or "Apprentice"
    end
    for j,col in ipairs(cols) do
      local value=r[col.key]
      if col.key=="name" then value=row.label
      elseif col.key=="cast" then value=r.cast_ms
      elseif col.key=="school" then value=row.cells[j-1] end
      if type(value)=="table" then value=#value end
      if type(value)=="boolean" then value=value and 1 or 0 end
      row.sort[j]=value
    end
    if r.quality and NS.Skin then row.colour={NS.Skin.qualityColour(r.quality)} end
    if key=="Teaches" then
      -- Only lessons showing a real product icon link an item. Their ordinary
      -- action still opens the recipe, and other lessons keep spell tooltips.
      row.spell,row.item=r.spell,r.product
    end
    if key=="Quests" then
      row.cellActions=r.links
      row.icon="Interface\\Icons\\INV_Misc_Note_01"
      row.colour={.41,.71,1}
      if r.other then
        row.preview=r.other
        extra[#extra+1]="Right-click for "..r.otherName
      end
    end
    local starter=skill and r.skill==0 and not r.product and not r.ingredients
    if starter and row.label:match("^spell %d+$") then
      row.label=NS.WikiProfData.name(skill) or row.label
    end
    if env then
      local have=skill and env.skill and env.skill[skill]
      if r.level and env.level and r.level>env.level then
        extra[#extra+1]="Requires level "..r.level
      elseif r.skill and have and r.skill>have then
        extra[#extra+1]="Requires skill "..r.skill
      end
    end
    if row.tip then extra[#extra+1]=row.tip end
    if key=="Sells" and r.pack and r.pack>1 then extra[#extra+1]="Pack of "..r.pack end
    if compact and r.goodsType and row.cells[1] then
      row.cells[1]=row.cells[1]:gsub("Two%-Handed ","2H "):gsub("One%-Handed ","1H ")
    end
    if byKey.standing and r.faction then
      local need=NS.WikiList.cell(byKey.standing,r)
      if need~="" then extra[#extra+1]="Requires "..need end
    end
    if r.ingredients and r.ingredients~="" then extra[#extra+1]=r.ingredients end
    if r.description and r.description~="" then extra[#extra+1]=r.description end
    if r.reqLevel then extra[#extra+1]="Requires level "..r.reqLevel end
    if (tonumber(r.stock) or 0)>0 then extra[#extra+1]="Limited stock · "..r.stock
    elseif r.limited then extra[#extra+1]="Limited stock" end
    if #extra>0 then row.tip=table.concat(extra,"\n") end
    if key=="Sells" or key=="Teaches" and r.product then row.itemNote=row.tip end
    local text=row.label.." "..table.concat(row.cells," ").." "..(row.tip or "").." "..tostring(r.item or r.spell or r.quest or "")
    if query=="" or (fold(text) or ""):find(query,1,true) then
      local target=row.action
      if key=="Abilities" and r.spell then
        -- A recorded cast belongs to this actor. Lessons keep their rank variants.
        row.spell=r.spell
        if cast or not (NS.WikiDungeon and NS.WikiDungeon.castsOf) then
          target={kind="spell",id=r.spell,variant="actor:"..ctx.id}
        else target=nil end
      elseif starter then
        target={kind="profession",id=skill}
      elseif key=="Teaches" and r.spell and (r.product or r.ingredients) then
        target={kind="recipe",id=r.spell}
      end
      local id=key..":"..tostring(r.id or r.quest or r.spell or r.item or i)..":"..tostring(r.how or "")
      row.key=id
      row.selected=state.selected==id
      if key=="Locations" and r.id and r.x and r.y then
        local function focus()
          state.point,state.selected=r.id,id
          ctx.refresh()
        end
        row.selected=v.detail.map and v.detail.map.point==r.id
        row.cellActions={focus}
        row.preview=focus
        row.tip={r.zone,r.at,"Click the zone to open it.","Right-click to preview this location"}
      end
      if target then
        row.action=function()
          state.selected=id
          if key=="Locations" then state.point=r.id end
          return ctx.activate(target)
        end
      end
      v.rows[#v.rows+1]=row
    end
  end
  sortRows(ctx,v)
  if key=="Sells" or skill then groupStock(ctx,v,skill) end
  v.empty=query~="" and "No matches. Try a different search." or "No records available."
end

local gold,blue,paper={.99,.84,.54},{.41,.71,1},{.91,.85,.74}
local function place(f,p,x,y,w,h)
  local call=NS.Skin.call
  call(f,"ClearAllPoints")
  call(f,"SetPoint","TOPLEFT",p,"TOPLEFT",x,-y)
  call(f,"SetSize",math.max(w,1),math.max(h,1))
  call(f,"Show")
end

-- The shell owns the panel's lifetime. Reuse its portrait, labels, buttons and
-- map layers, including when returning from a recipe to another service.
-- Bind to the painted squares so clamped edge stops and filtered routes
-- always have the same hit rectangles as their visible marks.
local function bindFlights(c,v)
  local thumb=NS.WikiMap.thumbOf(c.map)
  if not (thumb and thumb.over and thumb.marks) then return end
  c.stops=c.stops or {}
  for i,mark in ipairs(v.flightMap.marks) do
    local drawn=thumb.marks[i]
    if drawn and drawn.sq then
      local row=v.rows[mark.row]
      local b=c.stops[i]
      if not b then
        b=CreateFrame("Button",nil,thumb.over)
        c.stops[i]=b
        b.glow=NS.Skin.rect(b,gold,"OVERLAY",0,.35)
        b.glow:SetAllPoints(b)
        b:SetScript("OnClick",function() NS.Skin.tipHide() b.pick() end)
        b:SetScript("OnEnter",function() b.glow:Show() NS.Skin.tipShow(b,b.tip) end)
        b:SetScript("OnLeave",function() b.glow:Hide() NS.Skin.tipHide() end)
      end
      b:ClearAllPoints()
      b:SetAllPoints(drawn.sq)
      b.tip,b.pick=row.tip,mark.pick
      b.glow:Hide()
      b:Show()
      row.onHover=function(on)
        if on then b.glow:Show() else b.glow:Hide() end
      end
    end
  end
end

local function card(host,w,h,ctx,v,p,role)
  local sk=NS.Skin
  local call=sk.call
  local c=rawget(host,"personCard")
  if not c then
    c={}
    host.personCard=c
    local bg=sk.rect(host,{.105,.084,.067})
    call(bg,"SetAllPoints",host)
    sk.edge(host,sk.C.line)
    c.name=sk.text(host,"body",gold)
    c.role=sk.text(host,"line",paper)
    c.summary=sk.text(host,"line",gold)
    c.where=sk.text(host,"body",gold)
    c.note=sk.text(host,"line",paper)
    c.icon=select(2,call(host,"CreateTexture",nil,"ARTWORK"))
    local ok,model=pcall(CreateFrame,"PlayerModel",nil,host)
    if ok then
      c.model=model
      call(model,"EnableMouse",false)
      call(model,"SetScript","OnModelLoaded",function()
        local _,file=call(model,"GetModelFileID")
        if c.actor and tonumber(file) and tonumber(file)>0 then call(c.icon,"Hide") end
      end)
      call(host,"SetScript","OnHide",function()
        c.actor=nil
        call(model,"ClearModel")
        call(model,"Hide")
      end)
    end
    c.map=CreateFrame("Frame",nil,host)
    c.way=sk.button(host,"Waypoint",function() if c.mapSpec then NS.WikiMap.show(c.mapSpec) end end)
    c.zone,c.ztext=sk.link(host,"body",blue,function()
      if c.point then NS.Redesign.activate({kind="place",id=c.point.map}) end
    end)
    c.services,c.stext=sk.link(host,"line",blue,function()
      if c.point then NS.Redesign.activate({kind="people",id=c.point.map}) end
    end)
  end
  local function label(fs,value,x,y,width,height)
    place(fs,host,x,y,width,height)
    call(fs,"SetText",value or "")
  end
  local d=v.detail
  local map=d.map
  c.point=map
  c.mapSpec=map and map.x and {map=map.map,x=map.x,y=map.y,label=v.title}
  place(c.icon,host,10,10,45,45)
  call(c.icon,"SetTexture",v.icon)
  if c.model then
    place(c.model,host,8,5,52,55)
    if c.actor~=ctx.id then
      c.actor=ctx.id
      call(c.model,"ClearModel")
      call(c.model,"SetCreature",ctx.id)
    end
    local _,file=call(c.model,"GetModelFileID")
    if tonumber(file) and tonumber(file)>0 then call(c.icon,"Hide") end
  end
  local f=NS.WikiData.creature(ctx.id,{side=NS.WikiCreature.side()})
  local side=NS.WikiCreature.sideOf(f)
  local faction=side=="H" and "Horde" or side=="A" and "Alliance" or side and "Both factions" or "Side unknown"
  local level=NS.Wiki.levels(f.minLevel,f.maxLevel)
  label(c.name,level and ("Level "..level) or f.type or "Person",65,6,w-72,26)
  local crest=NS.WikiCreature.BANNER[side]
  local crestSpec=crest and NS.WikiPage.icon(crest)
  if crestSpec and crestSpec.file then
    c.crest=c.crest or select(2,call(host,"CreateTexture",nil,"ARTWORK"))
    place(c.crest,host,65,34,18,18)
    call(c.crest,"SetTexture",crestSpec.file)
    label(c.role,faction,89,31,w-96,25)
  else
    call(c.crest,"Hide")
    label(c.role,faction,65,31,w-72,25)
  end
  label(c.summary,role,10,60,w-20,25)
  local note=table.concat(jobs(ctx.id)," / ")
  if v.noServices then note="No services recorded for this person" end
  if v.flightMap then note="Numbers match the destinations" end
  if v.skill then note=v.skill end
  if note=="" or note==role then note=f.type or "" end
  for _,line in ipairs(d.lines) do
    if type(line)=="string" and line:find("unavailable") then note=line end
  end
  label(c.note,note,10,85,w-20,22)
  label(c.where,v.flightMap and "Flight routes" or (map and (d.title.."   "..(d.lines[1].value or "")) or "Location unknown"),10,110,w-20,25)
  for _,b in ipairs(c.stops or {}) do b:Hide() b.pick,b.tip=nil,nil end
  if map then
    place(c.map,host,9,139,w-18,h-204)
    if not NS.WikiMap.thumb(c.map,v.flightMap or map) then call(c.map,"Hide")
    elseif v.flightMap then bindFlights(c,v) end
    call(c.zone,"Show") call(c.services,"Show")
    label(c.ztext,"Open zone",10,h-60,w-115,22)
    label(c.stext,"Local services",10,h-33,w-115,22)
  else
    call(c.map,"Hide") call(c.zone,"Hide") call(c.services,"Hide")
  end
  if c.mapSpec then
    call(c.way,"Show")
    sk.place(c.way,"BOTTOMRIGHT",host,"BOTTOMRIGHT",-9,10)
  else call(c.way,"Hide") end
end

local function build(ctx)
  local m=ctx.model
  local p=m.profile
  if not p then return {title=m.title or "Person",empty=m.lead or "Person unavailable",rows={}} end
  local d=detail(ctx,p,currentPoint(ctx,p))
  local point=d.map
  local fp=flightPoint(ctx,point)
  local flights=fp and routes(fp)
  local nearbyPage=point and not p.loading and not fp and not p.roles.Teaches and not p.roles.Sells and
    not p.roles.Quests and not p.roles.Abilities and not p.roles.Drops and NS.WikiPlaceData
  local key=p.key
  if not ctx.tab and not ctx.state.section then
    if fp then key="Flights" elseif nearbyPage then key="Nearby" end
  elseif (fp and ctx.state.section=="Flights") or (nearbyPage and ctx.state.section=="Nearby") then
    key=ctx.state.section
  end
  local role=p.role or "Person"
  if role=="Creature" then role="No role recorded" end
  local v={title=m.title,subtitle=p.line or role,
    icon=fp and "Interface\\Icons\\Ability_Hunter_EagleEye" or icons[key] or icons.Locations,
    detail=d,tabs={},rows={},noServices=nearbyPage and true or false,rowHeight=ctx.small and 21 or 24}
  if key=="Sells" then v.subtitle="Prices before discounts"
  elseif key=="Teaches" then v.subtitle="Confirm eligibility at the trainer" end
  if fp then v.tabs[1]=tab(ctx,{key="Flights",count=#flights},key) end
  if nearbyPage then v.tabs[1]=tab(ctx,{key="Nearby"},key) end
  for _, t in ipairs(p.tabs) do v.tabs[#v.tabs+1]=tab(ctx,t,key) end
  if p.loading then v.empty="Loading services..."
  elseif key=="Flights" then destinations(ctx,v,fp,flights)
  elseif key=="Nearby" then nearby(ctx,v,point)
  elseif p.roles[key] then serviceRows(ctx,v,p.roles[key],key)
  else
    v.columns={{label="About",width=3},{label="Details",width=2}}
    for _, group in ipairs((m.infobox or {}).groups or {}) do
      for _, fact in ipairs(group.rows or {}) do
        if fact.label and fact.value then
          v.rows[#v.rows+1]={label=fact.label,cells={tostring(fact.value)},icon=fact.icon,action=fact.link}
        end
      end
    end
    for _, section in ipairs(p.sections or {}) do
      if section.kind=="text" and section.text then
        v.rows[#v.rows+1]={label=section.title or section.text,tip=section.text}
      end
    end
    v.empty="No services recorded."
  end
  if key=="Locations" and v.filter and v.filter.value~="" then
    -- Keep the visit's chosen point for clearing the filter. The card and
    -- its links may only refer to a location still in the filtered list.
    local chosen=v.rows[1]
    for _,row in ipairs(v.rows) do if row.selected then chosen=row break end end
    if not chosen or not chosen.selected then
      if chosen then chosen.selected=true end
      d=detail(ctx,p,chosen and p.points[chosen.index])
      v.detail=d
    end
  end
  for _,line in ipairs(d.lines) do
    if type(line)=="table" and line.label=="Your skill" then
      v.skill="Your skill   "..line.value
      v.tabs[#v.tabs+1]={label="Profession",action=line.action}
    end
  end
  v.cursorKey=key..":"..(ctx.state.query or "")
  v.sidePanel={key="people",fraction=nearbyPage and .49 or .30,
    draw=function(host,w,h) card(host,w,h,ctx,v,p,role) end}
  return v
end

NS.Redesign.register("People",build)
