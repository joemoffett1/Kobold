-- Home keeps the explorer selection in this visit. Browsing does not move Candle's quest map.
local NS=KoboldsCandleNS
local floor,min,max=math.floor,math.min,math.max
local labels={creatures="Creatures",classes="Classes and races"}
local function link(kind,id,variant) return {kind=kind,id=id,variant=variant} end

local function shortcuts(m,env,zones)
  local function add(label,to)
    m.shortcuts[#m.shortcuts+1]={label=label,action=to}
  end
  if env.raceId then add(env.raceName or "Race",link("race",env.raceId)) end
  if env.classId then add(env.className or "Class",link("class",env.classId)) end
  for _,z in ipairs(zones) do
    if z.map and z.map==env.map then add(z.name,link("place",z.id)) break end
  end
  if env.mine and type(GetBindLocation)=="function" then
    local ok,hearth=pcall(GetBindLocation)
    if ok and type(hearth)=="string" and hearth~="" then
      local dest
      for _,z in ipairs(zones) do
        if z.name==hearth then dest=link("place",z.id) break end
        for _,t in ipairs(NS.WikiPlaceData.towns(z.map)) do
          if t.name==hearth then dest=link("place",z.id,hearth) break end
        end
        if dest then break end
      end
      add("Hearth · "..hearth,dest or link("search",nil,hearth))
    end
  end
  for _,p in ipairs(NS.WikiProfData.PROFS) do
    local rank=env.skill and tonumber(env.skill[p.id])
    if rank and rank>0 then add((p.name or NS.WikiProfData.name(p.id) or "Skill").." "..rank,link("profession",p.id)) end
  end
end

local function progress(z,env)
  local zone=z and (NS.DB and NS.DB.zone(z.key,env.side) or NS.WikiPlaceData.zone(z.key))
  if not (zone and zone.quests) then return {} end
  -- Chain links reuse this render's decoded visible quests. Never carry the
  -- snapshot across changes to the character, filters, zone or quest log.
  local p={total=0,done=env.done and 0,log=env.log and 0,reps={},quests={},states={},ids={},zone=zone}
  local seen={}
  -- Apply the same manual completion rule as the quest directory.
  if env.mark and next(env.mark) then
    local source=env
    env={mark={}}
    for k,v in pairs(source) do if k~="mark" then env[k]=v end end
    for k,v in pairs(source.mark) do if v~="done" then env.mark[k]=v end end
  end
  local W=NS.WikiQuest
  local function inspect(id)
    if not seen[id] and not NS.Wiki.hidden("quest",id,env) then
      seen[id]=true
      local quest=NS.DB and NS.DB.quest(id,env.side)
      if NS.DB and not quest then return end
      if quest then
        p.quests[id]=quest
        p.ids[#p.ids+1]=id
        local state=NS.Rules.state(quest,env)
        p.states[id]=state
        p.available=(p.available or 0)+(state=="open" and 1 or 0)
        for _,pair in ipairs(W.visibleReps(quest.repReward)) do
          if (pair[2] or 0)>0 and pair[1] then p.reps[pair[1]]=true end
        end
      end
      p.total=p.total+1
      if env.done and env.done[id] then p.done=p.done+1 end
      if env.log and env.log[id] then p.log=p.log+1 end
    end
  end
  for _,id in ipairs(zone.quests) do inspect(id) end
  if W then
    for _,id in ipairs(W.refiled(env.side)[z.key] or {}) do inspect(id) end
  end
  return p
end

local function overview(m,ctx)
  local z,P=m.zone,NS.WikiPlaceData
  m.summary={}
  if not z then return end
  local function row(label,action)
    m.summary[#m.summary+1]={label=label,action=action}
  end
  local function quests(status)
    ctx.activate(link("quests",nil,z.key))
    local current=NS.Wiki.current()
    if current and current.kind=="quests" and current.variant==z.key then
      local visit=NS.Wiki.visit()
      visit.redesign=visit.redesign or {}
      visit.redesign.status=status
      ctx.refresh()
    end
  end
  m.available=function() quests("open") end
  m.inLog=function() quests("log") end
  local towns=P.towns(z.map)
  local flights=P.flights and P.flights(z.map)
  local nodes=P.nodes and P.nodes(z.map)
  local scan=P.scan and P.scan(z.map)
  m.zoneScan,m.nodes,m.flights,m.towns=scan,nodes,flights,towns
  m.levels=P.levels and P.levels(z.key,scan)
  local service="Services · Unknown"
  if scan and not scan.missing then
    if scan.ready then
      -- Match Services.catalog's named providers. Count each NPC once per
      -- role even if several sources or multiple spawn points identify it.
      local seen={trainer={},vendor={}}
      local counts={trainer=0,vendor=0}
      for _,r in ipairs(scan.rows) do
        if r.name and r.id then
          local function add(role)
            if seen[role] and not seen[role][r.id] then
              seen[role][r.id]=true
              counts[role]=counts[role]+1
            end
          end
          local flags=tonumber(r.flags) or 0
          if floor(flags/16)%2==1 then add("trainer") end
          if floor(flags/4)%2==1 then add("vendor") end
          for _,role in ipairs(r.does or {}) do add(role) end
          for _,rule in ipairs(P.ROLE_NAMES or {}) do
            if r.name:find(rule[1]) then add(rule[2]) end
          end
        end
      end
      m.serviceCounts=counts
      service="Trainers "..counts.trainer.."  ·  Vendors "..counts.vendor
    else
      service="Reading services…"
      m.scan=scan
    end
  end
  row(service,link("people",z.id))
  row("Flight points · "..(flights and #flights or "Unknown"),link("place",z.id))
  row("Resource types · "..(nodes and #nodes or "Unknown"),link("gathering",nil,tostring(z.map)))
  row("Quest chains",link("questTrees",z.key))
  row("Towns · "..(#towns>0 and #towns or "None recorded"),link("place",z.id))
  for _,town in ipairs(towns) do row(town.name,link("place",z.id,town.name)) end
  local reps={}
  for id in pairs(m.progress.reps or {}) do
    local name=NS.WikiFactionData.name(id)
    if name then reps[#reps+1]={label=name,action=link("faction",id)} end
  end
  m.reps=reps
  table.sort(reps,function(a,b) return a.label<b.label end)
  row("Quest reputation · "..(#reps>0 and #reps or "None recorded"),link("rep"))
  for _,r in ipairs(reps) do row(r.label,r.action) end
  m.summaryFirst=ctx.state.summaryZone==z.key and ctx.state.summaryFirst or 1
  m.scrollSummary=function(index)
    ctx.state.summaryZone=z.key
    ctx.state.summaryFirst=max(1,min(index,#m.summary))
    ctx.refresh()
  end
end

local function model(ctx)
  local state,P=ctx.state,NS.WikiPlaceData
  local host=NS.Hub.host()
  local env=host and host.env and host.env() or {}
  local m={ownHeader=true,env=env,title=env.name or "Compendium",subtitle=env.level and "Level "..env.level or "Character unavailable",
    filter={value=state.query,placeholder="Find a zone",change=function(v)
      state.query=v state.first=1 ctx.refresh()
    end},
    sides=NS.CompendiumShell.sides(state.side,function(side) state.side=side state.first=1 ctx.refresh() end),
    tiles={},places=link("places"),shortcuts={},zones={},atlasZones={},passThroughLevels=true}
  for _,d in ipairs(NS.WikiHome.DOORS) do
    if d.kind~="places" then
      local action=link(d.kind)
      if d.kind=="dungeons" then action.tab="dungeons" end
      m.tiles[#m.tiles+1]={label=labels[d.kind] or d.title,icon=d.icon,picture=d.picture,action=action,tip=d.line}
    end
  end
  local zones={}
  local function include(list)
    for _,z in ipairs(list) do
      if not P.hidden(z.key) then zones[#zones+1]=z end
    end
  end
  for _,c in ipairs(P.CONTINENTS or {}) do include(P.contZones(c.map)) end
  if P.offZones then include(P.offZones()) end
  table.sort(zones,function(a,b) return a.name<b.name end)
  shortcuts(m,env,zones)
  local current,selected
  local q=(state.query or ""):lower()
  for _,z in ipairs(zones) do
    local side=P.zoneSide(z.key)
    if z.name:lower():find(q,1,true) then
      local row={key=z.key,id=z.id,name=z.name,map=z.map,side=side,
        action=function() state.selected=z.key state.world=nil state.localMap=false ctx.refresh() end}
      -- A side colours the atlas. Even hostile territory remains selectable.
      m.atlasZones[#m.atlasZones+1]=row
      local matches=not state.side or state.side=="both" or side==state.side or (side~="H" and side~="A")
      if matches then m.zones[#m.zones+1]=row end
      if matches or q=="" then
        if z.key==state.selected then selected=row end
        if env.map and z.map==env.map then current=row end
      end
    end
  end
  m.world=function()
    state.selected,state.world,state.localMap=nil,true,false
    ctx.refresh()
  end
  local z=selected or current or m.zones[1] or (q=="" and m.atlasZones[1] or nil)
  m.zone=z
  m.progress=progress(z,env)
  overview(m,ctx)
  m.questMap=function()
    if NS.CompendiumMap then return NS.CompendiumMap.open(z and z.key) end
    if z then return NS.Hub.showOnMap({zone=z.key,map=z.map}) end
    return NS.Hub.go("hub")
  end
  return m
end

local ink,muted,gold={.97,.89,.76},{.69,.58,.45},{1,.83,.44}
local dark,strip,edge={.091,.075,.061},{.145,.117,.092},{.32,.26,.17}
local function place(f,parent,x,y,w,h)
  local call=NS.Skin.call
  call(f,"ClearAllPoints")
  call(f,"SetPoint","TOPLEFT",parent,"TOPLEFT",x,-y)
  call(f,"SetSize",w,h)
  call(f,"Show")
end
local function panel(parent,bg)
  local f=CreateFrame("Frame",nil,parent)
  if bg then
    NS.Skin.rect(f,bg):SetAllPoints(f)
    NS.Skin.edge(f,edge)
  end
  return f
end
local function label(parent,role,color)
  local fs=NS.Skin.text(parent,role,color)
  fs:SetJustifyH("CENTER")
  return fs
end
local function button(parent,name,flat)
  local S=NS.Skin
  local b=CreateFrame("Button",nil,parent)
  b.base=S.rect(b,flat and dark or strip)
  b.base:SetAllPoints(b)
  if not flat then S.edge(b,edge) end
  S.rect(b,gold,"HIGHLIGHT",0,.14):SetAllPoints(b)
  b.caption=label(b,"pgPic",ink)
  b.caption:SetAllPoints(b)
  b.caption:SetText(name)
  b:SetScript("OnEnter",function() if b.tip then S.tipShow(b,{b.tip}) end end)
  b:SetScript("OnLeave",function() S.tipHide() end)
  b:SetScript("OnClick",function() S.tipHide() if b.run then b.run() end end)
  return b
end

local relationInk={Friendly={.48,.87,.42},Hostile={1,.4,.31},Contested=gold}
local levelInk={red={1,.46,.35},orange={1,.68,.35},yellow=gold,green={.55,.86,.39},grey=muted}
local function description(z,m)
  if not z or z.clear then return "",ink,"",ink end
  local side=m.sides and m.sides.selected
  local relation
  if (side=="H" or side=="A") and z.side then
    relation=z.side=="neither" and "Contested" or z.side==side and "Friendly" or "Hostile"
  end
  if m.entrances then
    local count=z.count or 0
    return relation or "",relationInk[relation] or ink,count..(count==1 and " entrance" or " entrances"),count>0 and gold or muted
  end
  local P=NS.WikiPlaceData
  local lv=z==m.zone and m.levels or P.levels(z.key)
  local label,color="Levels unknown",muted
  if P.CITIES[z.name] then
    label,color="City",ink
  elseif lv and lv.lo then
    label="Lv "..lv.lo..(lv.hi and lv.hi~=lv.lo and "–"..lv.hi or "")
    local level=max(lv.lo,min(m.env.level or lv.lo,lv.hi or lv.lo))
    color=levelInk[NS.Rules.difficulty({level=level},m.env)] or gold
  end
  return relation or "",relationInk[relation] or ink,label,color
end

local function describe(d,z,m)
  local r,rc,l,lc=description(z,m)
  d.relation:SetText(r)
  NS.Skin.ink(d.relation,rc)
  d.level:SetText(l)
  NS.Skin.ink(d.level,lc)
end

-- The picker filters its own rows. Typing must never replace the selected zone.
local function picker(d)
  local S=NS.Skin
  local p=panel(d.root,dark)
  d.menu=p
  p:Hide()
  local function close() NS.Window.popupClose(p) end
  d.closePicker=close
  p:EnableMouse(true)
  local search=CreateFrame("EditBox",nil,p)
  d.zoneSearch=search
  S.font(search,"input")
  search:SetAutoFocus(false)
  place(search,p,12,5,300,25)
  local hint=S.text(p,"input",muted)
  hint:SetText("Find a zone")
  place(hint,p,12,5,300,25)
  local count=S.text(p,"pgNote",muted)
  count:SetJustifyH("RIGHT")
  place(count,p,310,5,57,25)
  local rows={}
  d.zoneRows=rows
  local hits,at={},1
  -- Preview a row without moving the selection or the keyboard cursor.
  -- The picker remains usable with the local map, or without map art.
  local hovered
  local function preview(i)
    local z=i and hits[i]
    if z and z.clear then z=nil end
    if d.map:IsShown() then NS.CompendiumHomeMap.hover(d.map,z) end
    d.model.preview(z)
  end
  local function selectZone(i)
    local z=hits[i]
    if z then close() z.action() end
  end
  local function paint()
    local first=max(1,min(at-floor(d.limit/2),#hits-d.limit+1))
    count:SetText((#hits>0 and at or 0).." / "..#hits)
    for i=1,d.limit do
      local b=rows[i]
      if not b then
        b=button(p,"",true)
        rows[i]=b
        b.caption:SetJustifyH("LEFT")
        b.caption:ClearAllPoints()
        place(b.caption,b,6,0,187,24)
        b.relation=S.text(b,"pgNote",muted)
        b.relation:SetJustifyH("RIGHT")
        place(b.relation,b,194,0,65,24)
        b.level=S.text(b,"pgPic",gold)
        b.level:SetJustifyH("RIGHT")
        place(b.level,b,261,0,100,24)
        b.run=function() selectZone(b.index) end
        b:SetScript("OnEnter",function()
          hovered=b
          preview(b.index)
        end)
        b:SetScript("OnLeave",function()
          if hovered==b then
            hovered=nil
            preview(p:IsShown() and at)
          end
        end)
      end
      local idx=first+i-1
      b.index=idx
      b:SetFrameLevel((p:GetFrameLevel() or 0)+1)
      local z=hits[idx]
      if z or (i==1 and #hits==0) then
        place(b,p,5,32+(i-1)*24,369,24)
        b.caption:SetText(z and z.name or "No matching zones")
        b.tip=z and z.name
        describe(b,z,d.model)
        S.fill(b.base,z and at==idx and {.26,.20,.13} or dark)
        S.ink(b.caption,z and z==d.model.zone and gold or ink)
      else b:Hide() end
    end
    for i=d.limit+1,#rows do rows[i]:Hide() end
    p:SetHeight(38+24*min(d.limit,max(1,#hits)))
    preview(hovered and hovered:IsShown() and hovered.index or at)
  end
  local function filter(keep)
    local q=search:GetText():lower()
    if q=="" then hint:Show() else hint:Hide() end
    hits,at={},1
    for _,z in ipairs(d.model.atlasZones) do
      if z.name:lower():find(q,1,true) then
        hits[#hits+1]=z
        if (keep and z.key==keep) or (not keep and q=="" and z==d.model.zone) then at=#hits end
      end
    end
    paint()
  end
  local function move(delta)
    hovered=nil
    at=max(1,min(#hits,at+delta))
    paint()
  end
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel",function(_,delta) move(-delta*3) end)
  p:SetScript("OnHide",function()
    hovered=nil
    search:ClearFocus()
    preview(nil)
  end)
  search:SetScript("OnTextChanged",function() hovered=nil filter() end)
  search:SetScript("OnArrowPressed",function(_,key)
    if key=="UP" then move(-1) elseif key=="DOWN" then move(1) end
  end)
  search:SetScript("OnEnterPressed",function() selectZone(at) end)
  search:SetScript("OnEscapePressed",close)
  d.open.run=function()
    if p:IsShown() then close() return end
    if not NS.Window.popup(p,nil,"compendium-zone") then return end
    place(p,d.bar,4,d.barHeight,379,100)
    search:SetFrameLevel((p:GetFrameLevel() or 0)+1)
    search:SetText("")
    filter()
    search:SetFocus()
  end
  d.updatePicker=function()
    -- A resize can move the atlas toolbar while the menu stays open.
    place(p,d.bar,4,d.barHeight,379,100)
    filter(hits[at] and hits[at].key)
  end
  d.root:SetScript("OnHide",close)
end
-- Home and the entrance atlas share the keyboard, scrolling and zone preview.
NS.CompendiumZonePicker=picker

local function create(host)
  local d={root=host,crests={},banner=panel(host),bar=panel(host,dark),map=panel(host),
    footer=panel(host,strip),tracker=panel(host),tiles=panel(host)}
  d.open=button(d.bar,"All zones    ")
  for i=0,3 do
    place(NS.Skin.rect(d.open,gold,"ARTWORK"),d.open,68+i,11+i,7-2*i,1)
  end
  d.world=button(d.bar,"World map")
  d.quests=button(d.bar,"Quest map")
  d.places=button(d.bar,"Places ›",true)
  d.open.tip="Find a zone by name"
  d.world.tip="Return to the world and clear the zone selection"
  d.quests.tip="Open the quest log and map for this zone"
  d.places.tip="Browse all places"
  d.selected=NS.Skin.text(d.footer,"pgNote",muted)
  d.selected:SetText("Selected")
  d.name=button(d.footer,"",true)
  d.name.caption:SetJustifyH("LEFT")
  d.name.tip="Switch world and zone maps"
  NS.Skin.fill(d.name.base,strip)
  d.level=NS.Skin.text(d.footer,"pgPic",gold)
  d.level:SetJustifyH("RIGHT")
  d.relation=NS.Skin.text(d.footer,"pgNote",muted)
  d.relation:SetJustifyH("RIGHT")
  picker(d)
  d.unavailable=button(host,"Map unavailable · Choose a zone")
  d.unavailable.run=d.open.run
  d.unavailable:Hide()
  return d
end

local function draw(parent,w,h,m,ctx)
  local d=parent.dashboard or create(parent)
  parent.dashboard=d
  d.activate,d.model=ctx.activate,m
  local index=NS.WikiPlaceData.levelIndex()
  -- Use the shared incremental indices. Neither scan blocks the first paint.
  local scan=m.scan
  -- Keep a short frame budget for both shared readers. The old one-slice
  -- cadence left most of a second of empty labels even on fast machines.
  -- The slice cap also bounds work when the profiler is unavailable or reset.
  local clock=type(debugprofilestop)=="function" and debugprofilestop
  parent:SetScript("OnUpdate",(scan or not index.ready) and function()
    local start=clock and clock()
    local changed=false
    for i=1,8 do
      if scan and (scan.ready or scan.cancelled or not scan.step()) then
        scan=nil
        changed=true
      end
      if not index.ready and not index.step() then changed=true end
      if changed or not start or clock()-start>=2 then break end
    end
    if index.ready and not scan then
      parent:SetScript("OnUpdate",nil)
      changed=true
    end
    if changed then ctx.refresh() end
  end or nil)
  local small=ctx.small or h<660
  local bannerH,tileH,gap=small and 54 or 72,small and 73 or 110,small and 8 or 11
  local top=bannerH+gap
  local body=h-top-gap-tileH
  local left=floor((w-gap)*(small and .47 or .50))
  local barH,footH=small and 34 or 43,small and 32 or 41
  local z=m.zone
  place(d.banner,parent,0,0,w,bannerH)
  place(d.bar,parent,0,top,left,barH)
  place(d.map,parent,0,top+barH,left,body-barH-footH)
  place(d.footer,parent,0,top+body-footH,left,footH)
  place(d.tracker,parent,left+gap,top,w-left-gap,body)
  place(d.tiles,parent,0,h-tileH,w,tileH)
  d.limit=min(15,max(3,floor((body-barH-40)/24)))
  d.barHeight=barH
  local y=floor((barH-25)/2)
  place(d.open,d.bar,9,y,82,25)
  place(d.world,d.bar,97,y,81,25)
  place(d.quests,d.bar,184,y,82,25)
  place(d.places,d.bar,left-55,y,51,25)
  NS.CompendiumShell.drawSides(d,d.bar,d.crests,m.sides,left-57,y,25)
  local function run(action)
    return function() d.closePicker() ctx.activate(action) end
  end
  d.places.run=run(m.places)
  d.quests.run=run(m.questMap)
  d.world.run=run(m.world)
  d.name.run=z and function()
    ctx.state.localMap=not ctx.state.localMap
    ctx.state.world=nil
    ctx.refresh()
  end
  place(d.selected,d.footer,9,0,75,footH)
  place(d.name,d.footer,85,2,left-258,footH-4)
  place(d.relation,d.footer,left-172,0,64,footH)
  place(d.level,d.footer,left-106,0,97,footH)
  m.preview=function(hover)
    local target=hover or z
    d.selected:SetText(hover and hover~=z and "Preview" or ctx.state.world and "Current zone" or "Selected")
    d.name.caption:SetText(target and target.name or "Choose a zone")
    describe(d,target,m)
  end
  m.preview()
  NS.CompendiumHomeArt.banner(d.banner,w,bannerH,m,ctx)
  NS.CompendiumHomeArt.tiles(d.tiles,w,tileH,m,ctx)
  if z and NS.CompendiumHomeMap.draw(d.map,left,body-barH-footH,m,ctx) then
    d.unavailable:Hide()
  else
    ctx.state.localMap=false
    d.map:Hide()
    place(d.unavailable,parent,0,top+barH,left,body-barH-footH)
  end
  NS.CompendiumHomeTracker.draw(d.tracker,w-left-gap,body,m,ctx)
  if d.menu:IsShown() then d.updatePicker() end
end

NS.Redesign.register("Home",function(ctx)
  local m=model(ctx)
  m.customKey="Home"
  m.custom=function(parent,w,h) draw(parent,w,h,m,ctx) end
  return m
end)
