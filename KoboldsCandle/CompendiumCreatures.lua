-- Creature directory and combat page. All filter and location choices belong to this visit.
local NS = KoboldsCandleNS
local WC, W = NS.WikiCreature, NS.Wiki
local function contains(text, q)
  return q == "" or (text and string.find(string.lower(tostring(text)), q, 1, true))
end

local function change(ctx, key, value)
  return function()
    ctx.state[key], ctx.state.scroll = value, 0
    ctx.refresh()
  end
end

local function filter(ctx, key, hint, section)
  return {value=ctx.state[key] or "", placeholder=hint,
    change=function(text)
      -- While drops load, keep the provisional tab only if the player uses it.
      if section then ctx.state.section=section end
      change(ctx,key,text)()
    end}
end

-- Keep classification metadata only while the original directory remains cached.
local C, indexes = {}, setmetatable({}, {__mode="k"})
NS.CompendiumCreatures=C
local function category(record,side,rank)
  if rank==3 then return "Monsters" end
  if not record then return "Unknown" end
  if record.reactSide==side and record.react==4 then return "NPCs" end
  local stance=NS.WikiPlaceData.standing(record,side)
  if stance=="foe" or stance=="theirs" then return "Monsters" end
  if stance=="friend" or record.role then return "NPCs" end
  return "Unknown"
end

local icons={Beast="Ability_Tracking",Humanoid="Spell_Holy_PrayerOfHealing",Undead="Spell_Shadow_AnimateDead",
  Demon="Spell_Shadow_SummonFelHunter",Dragonkin="INV_Misc_Head_Dragon_01",Giant="Ability_GolemThunderClap",
  Elemental="Spell_Frost_SummonWaterElemental",Mechanical="INV_Misc_Gear_01",Critter="INV_Misc_Rabbit_2",
  NPCs="INV_Misc_Note_01",Monsters="Ability_Hunter_BeastCall",Unknown="INV_Misc_Spyglass_03"}
local function face(kind,group)
  return "Interface\\Icons\\"..(icons[kind] or icons[group] or icons.Unknown)
end

local function here()
  local host=NS.Hub and NS.Hub.host()
  return host and host.env and host.env() or NS.WikiQuest.env()
end
local function selectZone(s,id,name)
  return function()
    s.zone,s.map,s.scroll=name,id,0
    s.choosing,s.findZone,s.field,s.more=nil,nil,nil,nil
    W.refresh()
  end
end
local function atlas(ctx,m,env)
  if not NS.CompendiumHomeMap then return end
  local zones,chosen={},nil
  local pd,s=NS.WikiPlaceData,ctx.state
  for _,continent in ipairs(pd.CONTINENTS or {}) do
    for _,z in ipairs(pd.contZones(continent.map)) do
      if z.map and not pd.hidden(z.key) then
        local entry={map=z.map,name=z.name,key=z.key,action=selectZone(s,z.map,z.name)}
        zones[#zones+1]=entry
        if z.map==s.map then chosen=entry end
      end
    end
  end
  local data={zones=zones,zone=chosen,env=env}
  m.sidePanel={key="creatures-atlas",fraction=.43,draw=function(parent,w,h)
    local ui=parent.creatureAtlas
    if not ui then
      ui={world=CreateFrame("Frame",nil,parent),footer=CreateFrame("Button",nil,parent)}
      parent.creatureAtlas=ui
      local skin=NS.Skin
      skin.rect(ui.footer,{.13,.10,.08}):SetAllPoints(ui.footer)
      ui.title=skin.text(ui.footer,"line",skin.C.wkTitle)
      ui.title:SetPoint("LEFT",ui.footer,"LEFT",8,0)
      ui.title:SetJustifyH("LEFT")
      ui.open=skin.text(ui.footer,"line",{.43,.72,1})
      ui.open:SetPoint("RIGHT",ui.footer,"RIGHT",-8,0)
      ui.world:SetPoint("TOPLEFT",parent,"TOPLEFT",0,0)
      ui.footer:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",0,0)
      ui.footer:SetScript("OnClick",function() ui.activate() end)
    end
    ui.world:SetSize(w,h-31)
    ui.footer:SetSize(w,30)
    ui.title:SetWidth(w-139)
    local range=chosen and pd.levels(chosen.key)
    local suffix=range and range.lo and ("   "..W.levels(range.lo,range.hi)) or ""
    ui.title:SetText((s.zone or "All zones")..suffix)
    ui.open:SetText(s.map and "Open zone ›" or "Choose zone ›")
    -- The pooled footer outlives the directory. Keep only navigation callbacks,
    -- otherwise it also holds the entire creature index through ctx.model.
    local activate,refresh=ctx.activate,ctx.refresh
    ui.activate=function()
      if s.map then activate({kind="place",id=s.map})
      else s.choosing,s.scroll=true,0 refresh() end
    end
    NS.CompendiumHomeMap.draw(ui.world,w,h-31,data,ctx)
  end}
end

local function column(ctx,label,key,width,base,reverse)
  local s=ctx.state
  local active=(s.order or base)==key
  local desc=active and (s.order and s.desc or not s.order and reverse)
  return {active=active,label=label,desc=desc,width=width,action=function()
    s.desc=active and not desc or not active and reverse or false
    s.order,s.scroll=key,0
    ctx.refresh()
  end}
end

local function order(rows,key,reverse)
  table.sort(rows,function(a,b)
    local x,y=a[key],b[key]
    if x~=y then
      if x==nil or y==nil then return y==nil end
      if reverse then return x>y end
      return x<y
    end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
end

local function filters(ctx,m,data)
  local s=ctx.state
  local lines={}
  m.detailLeft,m.detailWidth=true,.34
  m.detail={title="Filters",lines=lines}
  for _,pair in ipairs({{"rank","Rank"},{"kind","Type"},{"family","Family"},{"lo","Min level"},{"hi","Max level"}}) do
    local field,label=pair[1],pair[2]
    lines[#lines+1]={label=label,value=tostring(s[field] or "All"),action=function()
      s.valueSearch=nil
      change(ctx,"field",field)()
    end}
    if s.field==field then
      local options={}
      if field=="lo" or field=="hi" then for n=1,99 do options[n]=n end
      elseif field=="rank" then options={"Common","Elite","Rare","Boss","Unknown"}
      else
        for k in pairs(data[field]) do options[#options+1]=k end
        table.sort(options)
      end
      m.filter=filter(ctx,"valueSearch","Find "..label:lower())
      m.columns={{label=label,width=1}}
      local function option(value)
        local name=tostring(value or "All")
        if contains(name,string.lower(s.valueSearch or "")) then
          m.rows[#m.rows+1]={label=name,selected=s[field]==value,action=function()
            s[field],s.field,s.valueSearch=value,nil,nil
            if field=="rank" then s.rare=value=="Rare" end
            change(ctx,"scroll",0)()
          end}
        end
      end
      option()
      for _,value in ipairs(options) do option(value) end
      m.empty="No matching options."
    end
  end
  lines[#lines+1]={label="Show map",action=function() s.field,s.more=nil,nil ctx.refresh() end}
  return s.field~=nil
end
function C.prepare()
  local index,visit=WC.list(),W.visit()
  if index.missing or not visit then return end
  local data=indexes[index.rows] or {next=1,kind={},family={},names={}}
  indexes[index.rows]=data
  visit.redesign=visit.redesign or {}
  local state=visit.redesign
  if not state.initialized then
    local env=here()
    local z=env.map and NS.WikiPlaceData.zone("m"..env.map)
    state.initialized,state.side=true,env.side
    if z and z.kind=="zone" and z.name then state.map,state.zone=env.map,z.name end
  end
  local scan=state.map and NS.WikiPlaceData.scan(state.map)
  local levels=NS.WikiPlaceData.levelIndex and NS.WikiPlaceData.levelIndex()
  if data.ready and (not scan or scan.ready) and (not levels or levels.ready) then return end
  -- Wiki owns cancellation when the player leaves this visit.
  W.wait({oneSlice=true,batch=true,step=function()
    if W.visit()~=visit then return false end
    if not data.ready then
      local endAt=math.min(#index.rows,data.next+119)
      for i=data.next,endAt do
        local r=index.rows[i]
        local record=r.map and NS.WikiPlaceData.creatureAt(r.id,r.map,true)
        local extra=NS.WikiData and NS.WikiData.cp("kind",r.id)
        local kind=record and record.kind or extra and extra.type
        local family=extra and extra.family
        if kind then data.kind[kind]=true end
        if family then data.family[family]=true end
        data.names[r.name]=(data.names[r.name] or 0)+1
        data[i]={H=category(record,"H",r.rank),A=category(record,"A",r.rank),
          family=family,kind=kind,role=r.title or kind or (record and record.role and "Service")}
      end
      data.next,data.ready=endAt+1,endAt==#index.rows
      return not data.ready or (scan and not scan.ready) or (levels and not levels.ready)
    end
    if scan and not scan.ready and not scan.cancelled and scan.step() then return true end
    return levels and not levels.ready and levels.step()
  end})
end

-- The scanned zone contains secondary spawns as well as primary locations.
-- Retain only row numbers, and only while the corresponding scan is cached.
local function zoneIndices(data,scan,rows,map)
  if not scan then return end
  data.zones=data.zones or setmetatable({},{__mode="k"})
  local matches=data.zones[scan]
  if not matches then
    matches={}
    for i,r in ipairs(rows) do
      if r.map==map or scan.byId[r.id] then matches[#matches+1]=i end
    end
    data.zones[scan]=matches
  end
  return matches
end

local function directory(ctx)
  local s, index = ctx.state, WC.list()
  local env=here()
  local level=tonumber(env.level)
  local m = {title="Creatures", rows={}, tabs={}, icon="Interface\\Icons\\INV_Misc_Head_Dragon_01"}
  local function add(label, active, action)
    m.tabs[#m.tabs+1] = {label=label,active=active,action=action}
  end
  add("All zones", not s.map and not s.choosing, function()
    s.choosing,s.zone=nil,nil
    s.map,s.scroll=nil,0
    W.refresh()
  end)
  add("Choose zone", s.choosing, change(ctx,"choosing",not s.choosing))
  for _,name in ipairs({"All types","Monsters","NPCs","Unknown"}) do
    local choice=name~="All types" and name or nil
    add(name,s.category==choice,change(ctx,"category",choice))
  end
  m.compactHeader=#m.tabs
  add("Rares",s.rare,function()
    s.rank=not s.rare and "Rare" or nil
    change(ctx,"rare",not s.rare)()
  end)
  if level then add("Level "..level.." ±2",s.near,change(ctx,"near",not s.near)) end
  m.sides=NS.CompendiumShell.sides(s.side or "both",function(v) change(ctx,"side",v)() end)
  add("Filters",s.more,function()
    s.choosing,s.field=nil,nil
    change(ctx,"more",not s.more)()
  end)
  add("Reset",false,function()
    s.kind,s.family,s.rank,s.lo,s.hi,s.more,s.field,s.order,s.desc=nil,nil,nil,nil,nil,nil,nil,nil,nil
    s.map,s.zone,s.choosing,s.rare,s.near,s.search,s.findZone=nil,nil,nil,nil,nil,nil,nil
    s.side,s.category,s.scroll=env.side,nil,0
    local z=env.map and NS.WikiPlaceData.zone("m"..env.map)
    if z and z.kind=="zone" and z.name then s.map,s.zone=env.map,z.name end
    W.refresh()
  end)
  if index.missing then m.empty="Creature records unavailable." return m end
  if not index.ready then m.empty="Reading creatures…" return m end
  if s.choosing then
    atlas(ctx,m,env)
    m.filter=filter(ctx,"findZone","Search zones")
    local zones, q = {}, string.lower(s.findZone or "")
    local function include(id,name)
      if id and name and not zones[id] and contains(name,q) then
        zones[id]=true
        m.rows[#m.rows+1]={label=name,action=selectZone(s,id,name),selected=id==s.map}
      end
    end
    -- A creature can spawn in a second zone without any creature listing that zone first.
    local pd=NS.WikiPlaceData
    for continent in pairs(pd.CONT_NAME or {}) do
      for _,z in ipairs(pd.contZones(continent)) do include(z.map,z.name) end
    end
    for _,r in ipairs(index.rows) do include(r.map,r.zone) end
    table.sort(m.rows,function(a,b) return a.label<b.label end)
    m.empty="No matching zones."
    return m
  end
  local scan=s.map and NS.WikiPlaceData.scan(s.map)
  local data=indexes[index.rows]
  if not data or not data.ready or (scan and not scan.ready) then m.empty="Reading locations…" return m end
  if s.map then
    m.detail={title=s.zone,map={map=s.map,zone=s.zone,label=s.zone,profile=true,visit=W.visit()},
      lines={{label="Open zone",action={kind="place",id=s.map}}}}
  end
  if s.more then
    if filters(ctx,m,data) then return m end
  else atlas(ctx,m,env) end
  local q=string.lower(s.search or "")
  local base=(level and (s.map or s.near)) and "distance" or "label"
  local function sortToggle(label,key)
    local c=column(ctx,label,key,1,base)
    add(label..(c.active and (c.desc and " -" or " +") or ""),c.active,c.action)
  end
  sortToggle("Type","typeName")
  if level then sortToggle("Closest level","distance") end
  m.rowHeight=ctx.small and 37 or 43
  m.columns={column(ctx,"Name","label",4.5,base),column(ctx,"Level","low",1.6,base),
    column(ctx,"Rank","rank",1.65,base),column(ctx,"Location","location",2.5,base)}
  m.filter=filter(ctx,"search","Find a creature or NPC")
  local counts={["All types"]=0,Monsters=0,NPCs=0,Unknown=0}
  local matches=zoneIndices(data,scan,index.rows,s.map)
  for n=1,matches and #matches or #index.rows do
    local i=matches and matches[n] or n
    local r=index.rows[i]
    local info=data[i]
    local first=info[s.side or "both"]
    local group=first or (info.H==info.A and info.H) or "Both"
    local role=info.role or (group=="Both" and "NPC / Monster" or group=="NPCs" and "NPC" or group=="Monsters" and "Monster" or "Unknown")
    local rank=tonumber(r.rank)
    local word=WC.RANK_WORD[rank] or (rank==0 and "Common" or "Unknown")
    local lo,hi=tonumber(r.minLevel),tonumber(r.maxLevel or r.minLevel)
    if (matches or not s.map or s.map==r.map)
       and (not s.rank or s.rank==word or rank==2 and (s.rank=="Rare" or s.rank=="Elite"))
       and (not s.kind or s.kind==info.kind) and (not s.family or s.family==info.family)
       and (not s.lo or hi and hi>=s.lo) and (not s.hi or lo and lo<=s.hi)
       and (not s.lo or not s.hi or s.lo<=s.hi)
       and (not level or not s.near or (lo and hi and hi>=level-2 and lo<=level+2))
       and (contains(r.name,q) or contains(role,q) or contains(info.kind,q) or contains(info.family,q)
         or contains(s.zone or r.zone,q) or tostring(r.id)==q) then
      counts["All types"]=counts["All types"]+1
      if group=="Both" then
        counts[info.H],counts[info.A]=counts[info.H]+1,counts[info.A]+1
      else counts[group]=counts[group]+1 end
      if not s.category or group==s.category or (not first and (info.A==s.category or info.H==s.category)) then
        local zone=s.zone or r.zone
        local typeName=info.kind or role
        local sub=(info.family and info.family.." · " or "")..role
        if data.names[r.name]>1 then sub=sub.." · #"..r.id end
        m.rows[#m.rows+1]={key=r.id,label=r.name,sub=sub,icon=face(info.kind,group),
          tip={r.name,sub,"Horde · "..info.H,"Alliance · "..info.A,zone or "Zone unknown",role~=typeName and typeName or nil},
          typeName=typeName,
          distance=lo and level and math.max(0,lo-level,level-hi) or nil,
          rank=rank,low=lo,location=zone,
          cells={W.levels(lo,hi) or "—", word,zone or "—"},
          action={kind="creature",id=r.id,variant=s.map}}
      end
    end
  end
  for _,tab in ipairs(m.tabs) do
    if counts[tab.label] then
      tab.name=tab.label
      local label=tab.name=="All types" and "All" or tab.name
      tab.label,tab.count=label,counts[tab.name]
    end
  end
  if s.order or base=="distance" then order(m.rows,s.order or base,s.desc) end
  m.subtitle=(s.zone or "All zones").." · "..#m.rows.." results"
  if s.lo and s.hi and s.lo>s.hi then m.empty="Minimum level exceeds maximum." return m end
  m.empty="No matching creatures. Try Reset."
  return m
end

local function waypoint(ctx,pt)
  if not (pt.map and pt.x and pt.y and NS.WikiMap and NS.WikiMap.show) then return end
  return function()
    return NS.WikiMap.show({map=pt.map,x=pt.x,y=pt.y,label=ctx.model.title})
  end
end

-- A fixed portrait stays outside both scrolling areas. Some creatures have no
-- model in the client, so keep the location full-width until a file arrives.
local function portrait(host,width,_,d)
  local skin=NS.Skin
  local call=skin.call
  local card=rawget(host,"portrait")
  if not card then
    card={title=skin.text(host,"pgBody",{1,.84,.53})}
    host.portrait=card
    local ok,model=pcall(CreateFrame,"PlayerModel",nil,host)
    if ok and model then
      card.model=model
      call(model,"EnableMouse",false)
      call(model,"SetPoint","TOPLEFT",host,"TOPLEFT",4,-2)
      call(model,"SetSize",44,41)
      call(model,"SetScript","OnModelLoaded",function()
        if card.actor then card.layout() end
      end)
      call(host,"SetScript","OnHide",function()
        card.actor=nil
        call(model,"ClearModel")
        call(model,"Hide")
      end)
    end
    card.layout=function()
      local _,file=call(card.model,"GetModelFileID")
      local visible=tonumber(file) and tonumber(file)>0
      local left=visible and 53 or 12
      call(card.model,"SetAlpha",visible and 1 or 0)
      call(card.title,"ClearAllPoints")
      call(card.title,"SetPoint","TOPLEFT",host,"TOPLEFT",left,-1)
      call(card.title,"SetSize",card.width-left-9,42)
    end
  end
  card.width=width
  call(card.title,"SetText",d.title)
  if card.model and card.actor~=d.actor then
    call(card.model,"ClearModel")
    card.actor=d.actor
    call(card.model,"Show")
    call(card.model,"SetCreature",card.actor)
  end
  card.layout()
  return 45
end

local function detail(ctx,p,section)
  local chosen=ctx.state.point or p.point or 1
  local pt=p.points[chosen] or p.points[1]
  local d={title=pt and pt.zone or "Location unknown", lines={},header=portrait,actor=ctx.id}
  if pt then
    d.map={profile=true,visit=W.visit(),map=pt.map,zone=pt.zone,label=pt.zone,marks=pt.marks,
           point=pt.id,x=pt.x,y=pt.y}
    d.lines[1]={label="Open zone",value=pt.at,action={kind="place",id=pt.map}}
    d.lines[2]={label="Spawns",value=tostring(pt.count or "—")}
    if #p.points>1 then
      d.lines[3]={label="Next spawn",value=chosen.." / "..#p.points,action=function()
        ctx.state.section,ctx.state.point=section,chosen%#p.points+1
        if ctx.state.section=="Kin" then
          ctx.state.kinMap=p.points[ctx.state.point].map
          ctx.state.scroll=0
          W.refresh()
        else ctx.refresh() end
      end}
    end
    local show=waypoint(ctx,pt)
    if show then d.lines[#d.lines+1]={label="Show on map",value=pt.at,action=show} end
  end
  if NS.WikiData and NS.WikiDungeon then
    local f=NS.WikiData.creature(ctx.id,{side=WC.side()})
    for _,r in ipairs(f and f.fights or {}) do
      local key=NS.WikiDungeon.keyOf(r.instance)
      if key then
        d.lines[#d.lines+1]={label="Boss encounter",action={kind="dungeon",id=key,variant="boss:"..r.encounter}}
      end
    end
  end
  for _,stat in ipairs(p.stats or {}) do
    local value=tostring(stat.value)
    local seconds=stat.label=="Respawn" and tonumber(value:match("^(%d+) s$"))
    if seconds and seconds>=60 then
      value=math.floor(seconds/60).." min"..(seconds%60>0 and " "..(seconds%60).." s" or "")
    end
    d.lines[#d.lines+1]={label=stat.label,value=value,tip=stat.tip}
  end
  return d
end

local function clearDropFilter(s)
  s.dropKind,s.dropQuery,s.dropExact,s.dropTarget,s.dropReturn=nil,nil,nil,nil,nil
  s.dropReveal=nil
  s.shellCursor,s.shellTarget,s.shellQuery,s.scroll=nil,nil,nil,0
end

local function dropSearch(ctx,m)
  local s=ctx.state
  m.filter={value=s.dropQuery or "",placeholder="Item, type, source or quest",change=function(text)
    if (s.dropQuery or "")==text then return end
    if (s.dropQuery or "")=="" then
      s.dropReturn={scroll=s.scroll,cursor=s.shellCursor,key=s.shellTarget}
    end
    s.dropExact,s.dropTarget,s.dropQuery,s.scroll=nil,nil,text,0
    if text=="" and s.dropReturn then
      local old=s.dropReturn
      s.scroll,s.shellCursor,s.shellTarget,s.shellQuery=old.scroll,old.cursor,old.key,""
      s.dropReturn=nil
    end
    ctx.refresh()
  end}
end

local function drops(ctx,p,m,questOnly)
  local s=ctx.state
  local q=string.lower(s.dropQuery or "")
  local group=p.roles.Drops
  local data=group and group.acquisition
  m.pins=data and data.pins or {}
  local needs={}
  for _,pin in ipairs(m.pins) do needs[pin.item]=needs[pin.item] or pin end
  m.dropKind=s.dropKind or "all"
  dropSearch(ctx,m)
  m.rowHeight=ctx.small and 21 or 23
  m.columns={column(ctx,"Item","label",4.4,"rate",true),column(ctx,"Kind","kind",1.9,"rate",true),
    column(ctx,"Source","how",1.7,"rate",true),column(ctx,"Chance","rate",1.65,"rate",true)}
  if not questOnly then
    m.tabs[#m.tabs+1]={label=s.flat and "Group drops" or "Flat list",active=s.flat,action=change(ctx,"flat",not s.flat)}
    if data and data.filters and #data.filters>1 then
      for i,f in ipairs(data.filters) do
        if f.key==m.dropKind then
          local nextKey=data.filters[i%#data.filters+1].key
          m.tabs[#m.tabs+1]={label="Type · "..f.name,count=f.count,active=f.key~="all",action=function()
            s.dropKind,s.dropReturn,s.dropTarget,s.scroll=nextKey,nil,nil,0
            s.shellCursor=nil
            ctx.refresh()
          end}
          break
        end
      end
    end
  end
  m.tabs[#m.tabs+1]={label="Reset",action=function()
    s.order,s.desc=nil,nil
    clearDropFilter(s)
    ctx.refresh()
  end}
  local seen,groups={},{}
  local env=(questOnly or q~="") and NS.WikiQuest and NS.WikiQuest.env()
  if questOnly then m.detail={title="Quest uses",key="quests:"..q,lines={}} end
  for _,r in ipairs(group and group.rows or {}) do
    local quest=r.relatedID or r.quest or r.class==12 or (r.quests and r.quests.ids and r.quests.ids[1])
    local how=r.method or r.how or "Unknown"
    local name=r.name or ("Item "..r.item)
    local wi=NS.WikiItem
    local head=wi and wi.head(r.item)
    local kind=head and wi.kindOf(head.class,head.subclass)
    kind=kind and (kind:match(", (.+)") or kind) or (r.class==12 and "Quest" or r.type or "—")
    local rate=not r.pool and tonumber(r.chance) or nil
    if rate and (rate<0 or rate>100) then rate=nil end
    local need=needs[r.item]
    local cat=need and 0 or r.how=="skin" and 4 or r.how=="pick" and 5 or r.how and r.how~="kill" and 6
      or r.class==12 and 3 or r.world and rate and rate>=0 and rate<2 and 2 or 1
    local source=need and "Quest needs" or ({"Ordinary drops","World drops","Quest items","Skinning","Pickpocket","Gathering"})[cat]
    local match=contains(name,q) or contains(kind,q) or contains(how,q) or contains(source,q)
      or contains(r.search,q) or contains(r.related,q) or contains(r.item,q)
    if s.dropExact and not questOnly then
      match=r.compactMatch
    elseif quest and not match then
      local function matchesQuest(id)
        return id and not W.hidden("quest",id,env) and
          (tostring(id)==q or contains(NS.Model.taggedName(id,env),q))
      end
      match=matchesQuest(r.quest) or matchesQuest(r.relatedID)
      for _,id in ipairs(r.quests and r.quests.ids or {}) do
        if match or matchesQuest(id) then match=true break end
      end
    end
    if (questOnly and quest or not questOnly and (m.dropKind=="all" or r.belongs and r.belongs[m.dropKind])) and match then
      if questOnly then
        local ids=seen[r.item] or {}
        seen[r.item]=ids
        local function link(id)
          if not id or ids[id] or W.hidden("quest",id,env) then return end
          if not ids.lines then
            ids.lines={{label=name}}
            groups[#groups+1]=ids.lines
          end
          ids[id]=true
          local title=NS.Model.taggedName(id,env) or ("Quest "..id)
          local label=(r.quest==id and "Objective · " or "Used in · ")..title
          ids.lines[#ids.lines+1]={label=label,tip=label,action={kind="quest",id=id}}
        end
        link(r.quest)
        for _,id in ipairs(r.quests and r.quests.ids or {}) do link(id) end
        link(r.relatedID)
      end
      local pct=rate and (tostring(rate).."%") or "Unknown"
      local progress=need and (tostring(need.have or "?").."/"..tostring(need.need or "?"))
      local target=s.dropTarget
      local selected=target and target.item==r.item and (not target.how or target.how==r.how)
        and (not target.quest or target.quest==r.quest) and (not target.group or target.group==r.group)
        and (not target.difficulty or target.difficulty==r.difficulty)
      local key=r.key or table.concat({r.item,r.how or how,r.spell or "",r.quest or ""},":")
      local item=wi and wi.record(r.item)
      local quality=r.quality or (head and head.quality)
      local colour=quality and NS.Skin and {NS.Skin.qualityColour(quality)} or nil
      m.rows[#m.rows+1]={key=key,label=name,item=r.item,icon={item=r.item,fallback=item and item.icon},colour=colour,
        kind=kind,how=how,category=cat,source=source,progress=rate and rate/100,action={kind="item",id=r.item,source={holder="creature",id=ctx.id,how=r.how}},
        itemNote=source.." · "..how.." · "..pct..(need and (" · "..(need.title or "Quest").." "..progress) or ""),
        method=r.how,pool=r.pool,relatedID=r.relatedID,need=need,selected=selected,
        cellActions=need and {{kind="quest",id=need.quest}},
        tip={name,source,how.." · "..pct,r.related or ""},cells={progress or kind,how,pct},rate=rate}
    end
  end
  if questOnly then
    for _,lines in ipairs(groups) do
      for _,line in ipairs(lines) do m.detail.lines[#m.detail.lines+1]=line end
    end
    if #groups==0 then m.detail.lines[1]="No matching quest links." end
  end
  local count=#m.rows
  if m.subtitle then m.subtitle=m.subtitle.." · "..count.." / "..(group and #group.rows or 0) end
  local desc=s.desc
  if not s.order then desc=true end
  order(m.rows,s.order or "rate",desc)
  if not s.flat and not questOnly then
    local buckets={}
    for _,r in ipairs(m.rows) do
      local bucket=buckets[r.category] or {}
      buckets[r.category]=bucket
      bucket[#bucket+1]=r
    end
    m.rows={}
    for i=0,6 do
      local list=buckets[i]
      if list then
        m.rows[#m.rows+1]={label=list[1].source.."   "..#list,colour={1,.78,.35},key="group:"..i,header=true}
        for _,r in ipairs(list) do m.rows[#m.rows+1]=r end
      end
    end
  end
  if s.dropReveal and not p.loading then
    for i,row in ipairs(m.rows) do
      if row.selected then
        s.scroll=math.max(0,i-3)*m.rowHeight
        s.dropReveal=nil
        break
      end
    end
  end
  m.empty=p.loading and "Reading drops…" or (group and "No matching drops." or "No recorded drops.")
end

-- Match Studio's area-local Kin groups. A shared family word outranks
-- a suffix. Only fall back to pet family for a creature without a group.
local skip={}
for word in ("Greater Lesser Elder Young Lost Corrupted Mutated Wandering Giant Enraged Mad Boss Foreman Sister Supervisor Overseer Baron Warlord Grand Big Ambassador Engineer Tinkerer Geopriest Taskmaster Wooly Ornery Fleeting The Captain Lord Lady High Old Dark"):gmatch("%S+") do skip[word]=true end
local kinCache=setmetatable({},{__mode="k"})
local function kinIndex(scan)
  if kinCache[scan] then return kinCache[scan] end
  local first,last,groups,families,byId={},{},{},{},{}
  for _,r in ipairs(scan.rows or {}) do
    if r.name and r.minLevel and (not r.side or r.side=="") and not r.role then
      local a,b=r.name:match("^%S+"),r.name:match("%S+$")
      if a and b then
        if not skip[a] then first[a]=(first[a] or 0)+1 end
        last[b]=(last[b] or 0)+1
        byId[r.id]={record=r,last=b}
      end
    end
  end
  for id,entry in pairs(byId) do
    local r=entry.record
    local key
    for word in r.name:gmatch("%S+") do
      if (first[word] or 0)>1 then key=word break end
    end
    if not key and last[entry.last]>1 and r.name:find(" ") then key=entry.last end
    if key then
      groups[key]=groups[key] or {}
      entry.group=groups[key]
      table.insert(entry.group,r)
    end
    local info=NS.WikiData and NS.WikiData.cp and NS.WikiData.cp("kind",id)
    local family=info and info.family
    if family and family~="" then
      families[family]=families[family] or {}
      entry.family=families[family]
      table.insert(entry.family,r)
    end
  end
  kinCache[scan]=byId
  return byId
end

local function kin(ctx,m,map)
  local scan=NS.WikiPlaceData.scan(map)
  m.empty="No related creatures recorded in this zone."
  if not scan or scan.missing then return end
  if not scan.ready then m.empty="Reading local creatures…" return end
  local self=kinIndex(scan)[ctx.id]
  local list=self and ((self.group and #self.group>1 and self.group) or self.family)
  if not list or #list<2 then return end
  m.filter=filter(ctx,"kinQuery","Search related creatures")
  local query=(ctx.state.kinQuery or ""):lower()
  m.columns={{label="Kin   "..#list,width=4},{label="Level",width=1.4},{label="Rank",width=1.7},{label="Spawns",width=1.2}}
  for _,r in ipairs(list) do
    if contains(r.name,query) then
      local row={key=r.id,label=r.name,icon=face(r.kind,"Monsters"),selected=r.id==ctx.id,
        low=r.minLevel,high=r.maxLevel or r.minLevel,
        cells={W.levels(r.minLevel,r.maxLevel) or "—",WC.RANK_WORD[r.rank] or "—",tostring(r.points or "—")}}
      if not row.selected then row.action={kind="creature",id=r.id,variant=map} end
      m.rows[#m.rows+1]=row
    end
  end
  table.sort(m.rows,function(a,b)
    if a.low~=b.low then return a.low<b.low end
    if a.high~=b.high then return a.high<b.high end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
  m.empty="No matching creatures."
end

local function questDrops(row,r,actor)
  if not r.items or not r.items[1] then return end
  local names={}
  for _,drop in ipairs(r.items) do
    local chance=not drop.pool and tonumber(drop.chance)
    local known=chance and chance>=0 and chance<=100
    names[#names+1]=(drop.name or ("Item "..drop.item)).." · "..(known and (chance.."%") or "Chance unknown")
  end
  row.sub=table.concat(names,", ")
  row.tip={row.label,row.sub}
  if r.requires then row.tip[#row.tip+1]="Requires "..r.requires end
  if #names==1 then
    local drop=r.items[1]
    row.preview={kind="item",id=drop.item,source={holder="creature",id=actor,how=drop.how}}
    row.tip[#row.tip+1]="Right-click to open item"
  end
end

local function creature(ctx)
  local p,s=ctx.model.profile,ctx.state
  if not p then return NS.CompendiumModel.make(ctx) end
  local data=p.roles.Drops and p.roles.Drops.acquisition
  if data and data.compactKey and data.compact~=s.dropHandoff then
    local pick=data.compact
    clearDropFilter(s)
    s.dropHandoff,s.section,s.flat=pick,"Drops",true
    s.order,s.desc,s.dropKind,s.dropQuery=nil,nil,pick.kind,pick.query
    s.dropExact=pick.query and pick.query~=""
    if pick.item then s.dropTarget,s.dropReveal=pick,true end
  end
  local section=s.section
  if not section then
    if (ctx.tab=="Drops" or ctx.tab=="Quests" or ctx.tab=="Abilities" or ctx.tab=="Locations")
      and p.roles[ctx.tab] then section=ctx.tab
    elseif not (p.roles.Drops and p.roles.Drops.rows[1]) then
      for _,key in ipairs({"Quests","Abilities","Locations"}) do
        if p.roles[key] and p.roles[key].rows[1] then section=key break end
      end
    end
  end
  section=section or "Drops"
  local m={title=ctx.model.title,subtitle=p.line,detail=detail(ctx,p,section),tabs={},rows={},
    icon=face(p.role,"Monsters"),detailLeft=true,detailWidth=.34}
  if not p.roles.Drops and NS.WikiData then
    local f=NS.WikiData.creature(ctx.id,{side=WC.side()})
    if f and f.wait and f.wait.drops then m.subtitle=(m.subtitle or "").." · Reading drops…" end
  end
  local map=m.detail.map and m.detail.map.map
  for _,name in ipairs({"Drops","Kin","Quest items","Locations","Quests","Abilities"}) do
    if name=="Kin" and map then
      m.tabs[#m.tabs+1]={label=name,active=section==name,action=function()
        s.section,s.kinMap,s.scroll="Kin",map,0
        W.refresh()
      end}
    elseif p.roles[name] or name=="Drops" or name=="Quest items" or name=="Locations" then
      local rows=p.roles[name] and p.roles[name].rows
      m.tabs[#m.tabs+1]={label=name,count=rows and #rows,active=section==name,action=change(ctx,"section",name)}
    end
  end
  if section=="Kin" and map then
    kin(ctx,m,map)
  elseif section=="Locations" then
    m.filter=filter(ctx,"locationQuery","Search zones or coordinates",section)
    local query=string.lower(s.locationQuery or "")
    m.columns={{label="Zone",width=3},{label="Coordinates",width=2}}
    for i,pt in ipairs(p.points) do
      if contains(pt.zone,query) or contains(pt.at,query) then
        local show=waypoint(ctx,pt)
        m.rows[#m.rows+1]={key="point:"..i,label=pt.zone,cells={pt.at},selected=i==(s.point or p.point or 1),
          preview=show,tip=show and {pt.zone,pt.at,"Right-click to show on map"},
          action=function() s.section,s.point=section,i ctx.refresh() end}
      end
    end
    m.empty=query~="" and "No matching spawns." or "No recorded spawns."
  elseif section=="Drops" or section=="Quest items" then
    drops(ctx,p,m,section=="Quest items")
  else
    local role=p.roles[section]
    local casts={}
    m.filter=filter(ctx,section.."Query","Search "..string.lower(section),section)
    local query=string.lower(s[section.."Query"] or "")
    if section=="Abilities" then
      m.columns={{label="Spell",width=3},{label="School",width=2},{label="Cast",width=1}}
      for _,a in ipairs(NS.WikiDungeon.castsOf(ctx.id)) do casts[a.spell]=a end
    elseif section=="Quests" then
      m.rowHeight=42
      m.columns={{label="Quest",width=4},{label="Role",width=2},{label="Status",width=2}}
    end
    for _,r in ipairs(role and role.rows or {}) do
      local row=NS.CompendiumModel.row(role,r)
      if section=="Abilities" and r.spell then
        local cast=casts[r.spell]
        if cast then
          row.label,row.tip=cast.name,cast.effect or cast.name
          row.spell,row.icon=r.spell,{spell=r.spell,fallback="Interface\\Icons\\Spell_Nature_Lightning"}
          row.action={kind="spell",id=r.spell,variant="actor:"..ctx.id}
        else row.action=nil end
      elseif section=="Quests" then
        row.label,row.sub=r.name or row.label,r.objective
        row.cells={r.role or "",r.status or ""}
        questDrops(row,r,ctx.id)
        if r.quest then row.action={kind="quest",id=r.quest} end
      else row.cells={} end
      if contains(row.label,query) or contains(row.sub,query) or contains(r.quest or r.spell,query)
        or contains(table.concat(row.cells," "),query) or contains(r.requires,query) then
        m.rows[#m.rows+1]=row
      end
    end
    m.empty="No matching "..string.lower(section).."."
  end
  return m
end

NS.Redesign.register("Creatures", function(ctx)
  if ctx.kind=="creatures" then return directory(ctx) end
  return creature(ctx)
end)

-- The set of held quests can stay the same while objective counts change.
-- Coalesce updates, and never repaint a different visit after navigation.
if NS.on and NS.after then
  local pending
  local function refreshNeeds()
    local entry=W.current()
    if not entry or (entry.kind~="creature" and entry.kind~="item") or not NS.Compendium.shown() then return end
    local visit=W.visit()
    if pending==visit then return end
    pending=visit
    if not NS.after(.15,function()
      if pending~=visit then return end
      pending=nil
      if visit==W.visit() and NS.Compendium.shown() then W.refresh() end
    end) then pending=nil end
  end
  for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_TURNED_IN"}) do
    NS.on(event,refreshNeeds)
  end
end
