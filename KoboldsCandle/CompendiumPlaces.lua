-- Places reads the same zone, instance and PvP indexes as the original book.
-- All controls belong to one history entry. Projected atlas pins never replace
-- the row, so islands and destinations without a measured point remain usable.
local NS=KoboldsCandleNS
local types={{"all","All"},{"zone","Zones"},{"city","Cities"},{"dungeon","Dungeons"},
             {"raid","Raids"},{"battleground","Battlegrounds"}}
local kinds={zone="Zone",city="City",dungeon="Dungeon",raid="Raid",battleground="Battleground"}
local kindOrder={}
for i,t in ipairs(types) do kindOrder[t[1]]=i end
local art={zone="INV_Misc_Map_01",city="INV_Misc_Key_03",dungeon="INV_Misc_Key_14",
  raid="INV_Misc_Head_Dragon_01",battleground="INV_BannerPVP_01"}
local function picture(kind,name)
  return (NS.WikiPlace and NS.WikiPlace.icon(name)) or ("Interface\\Icons\\"..art[kind])
end
local function territory(owner,side)
  if owner=="neither" then return "Contested" end
  if owner~="H" and owner~="A" then return "Unknown" end
  if side=="H" or side=="A" then return owner==side and "Friendly" or "Hostile" end
  return owner=="H" and "Horde" or "Alliance"
end
local function range(l)
  if not l or not l.lo then return "Unknown" end
  return l.hi and l.lo~=l.hi and (l.lo.."-"..l.hi) or tostring(l.lo)
end

-- Match the exact clustered pin rectangles produced by WikiMap after scaling
-- and edge clamping. The shell calls cleanup before repurposing its thumbnail.
local function bind(frame,selectPin,rows,preview)
  local thumb=NS.WikiMap.thumbOf(frame)
  if not thumb or not thumb.over then return end
  local pool=thumb.placeButtons or {}
  local byKey={}
  thumb.placeButtons=pool
  for i,pin in ipairs(thumb.pins or {}) do
    if pin.px and pin.py then
      local b=pool[i]
      if not b then
        b=CreateFrame("Button",nil,thumb.over)
        pool[i]=b
        b:SetSize(24,24)
        b:SetScript("OnClick",function() NS.Skin.tipHide() b.choose(b.pin) end)
        b:SetScript("OnEnter",function()
          if b.onPinHover then b.onPinHover(b.pin.group) end
          NS.Skin.tipShow(b,{b.pin.tip or b.pin.name or "Open"})
        end)
        b:SetScript("OnLeave",function()
          if b.onPinHover then b.onPinHover(nil) end
          NS.Skin.tipHide()
        end)
      end
      local v=thumb.m:View()
      b.pin,b.choose=pin,selectPin
      if rows then
        for id in pairs(pin.group) do byKey[id]=b end
      end
      b:ClearAllPoints()
      b:SetPoint("CENTER",thumb.m.frame,"TOPLEFT",v.x+pin.px,-v.y-pin.py)
      b:Show()
    end
  end
  for _,row in ipairs(rows or {}) do
    local b=byKey[row.key]
    if b then
      row.onHover=function(on)
        if on then
          if not b.halo then
            b.halo=b:CreateTexture(nil,"OVERLAY")
            b.halo:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            b.halo:SetBlendMode("ADD")
            b.halo:SetVertexColor(1,.82,.38)
            b.halo:SetPoint("CENTER")
            b.halo:SetSize(46,46)
          end
          b.halo:Show()
        elseif b.halo then b.halo:Hide() end
        if preview then preview(on and row.label or nil) end
      end
    end
  end
  return function()
    for _,row in ipairs(rows or {}) do row.onHover=nil end
    for _,b in pairs(pool) do
      if b.halo then b.halo:Hide() end
      b:Hide() b.pin,b.choose,b.onPinHover=nil,nil,nil
    end
  end
end

NS.CompendiumPlaces={bind=bind}

-- A map, a hover readout and one or two rows of navigation. The shell
-- owns the parent, and the same children survive filters and window resizes.
local function panel(key,fraction,caption,buttons,draw,filters)
  return {key=key,fraction=fraction,draw=function(parent,w,h)
    local S=NS.Skin
    local pool=parent.places
    if not pool then
      pool={frame=CreateFrame("Frame",nil,parent),buttons={},text=S.text(parent,"line")}
      parent.places=pool
      pool.text:SetJustifyH("CENTER")
      pool.text:SetTextColor(1,.82,.46)
    end
    if pool.unbind then pool.unbind() pool.unbind=nil end
    local function position(o,x,y,width,height)
      o:ClearAllPoints()
      o:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
      o:SetSize(width,height)
      o:Show()
    end
    local n=0
    local function bar(items,y)
      local width=math.floor((w-4)/#items)
      for i,item in ipairs(items) do
        n=n+1
        local b=pool.buttons[n]
        if not b then
          b=CreateFrame("Button",nil,parent)
          pool.buttons[n]=b
          b.fill=S.rect(b,{.11,.15,.19},"BACKGROUND",0,1)
          b.fill:SetAllPoints(b)
          b.label=S.text(b,"line")
          b.label:SetAllPoints(b)
          b.label:SetJustifyH("CENTER")
          b:SetScript("OnClick",function() b.go() end)
          b:SetScript("OnEnter",function() b.label:SetTextColor(1,1,1) end)
          b:SetScript("OnLeave",function() b.label:SetTextColor(1,.82,.46) end)
        end
        b.label:SetTextColor(1,.82,.46)
        b.label:SetText(item.label)
        b.fill:SetColorTexture(item.active and .32 or .165,item.active and .23 or .133,.106,1)
        b.go=item.action
        position(b,3+(i-1)*width,y,width-2,23)
      end
    end
    bar(buttons,h-26)
    if filters then bar(filters,2) end
    for i=n+1,#pool.buttons do pool.buttons[i]:Hide() end
    local top=filters and 28 or 2
    position(pool.frame,2,top,w-4,h-top-52)
    position(pool.text,3,h-51,w-6,23)
    pool.text:SetText(caption)
    pool.unbind=draw(pool.frame,w-4,h-top-52,function(label) pool.text:SetText(label or caption) end)
  end}
end

-- Offline catalogue counts, independent of live reaction sightings. Zone
-- scans would otherwise read every creature for each row when opening Places.
-- Refresh with luajit tests/lua/compendium_placemobs_test.lua KoboldsCandle generate
local monstersByPlace={
  d16544=10,d16550=10,d16554=23,d16597=5,d16611=15,d16620=18,d16667=10,d16732=13,
  d16842=8,d16871=11,d16919=4,m1411=69,m1412=53,m1413=154,m1416=76,m1417=70,
  m1418=58,m1419=55,m1420=101,m1421=76,m1422=73,m1423=87,m1424=44,m1425=64,
  m1426=66,m1427=43,m1428=58,m1429=64,m1431=61,m1432=58,m1433=58,m1434=154,
  m1435=49,m1436=78,m1437=100,m1438=69,m1439=85,m1440=110,m1441=72,m1442=76,
  m1443=139,m1444=102,m1445=87,m1446=78,m1447=112,m1448=72,m1449=54,m1450=1,
  m1451=79,m1452=64,m1453=1,m1454=1,m1456=6,m1459=50,m213=9,m219=19,
  m220=25,m221=25,m225=11,m226=32,m230=27,m234=2,m242=24,m2482=61,
  m248=2,m2521=46,m253=81,m2548=85,m2652=29,m279=21,m280=30,m291=18,
  m300=15,m301=36,m302=31,m306=42,m310=22,m317=52
}

local function directory(ctx)
  local P,state=NS.WikiPlaceData,ctx.state
  local category=state.category or "all"
  local query=(state.query or ""):lower()
  local function reset()
    state.scroll,state.group=0,nil
    ctx.refresh()
  end
  local env=NS.env and NS.env() or {}
  local playerLevel=tonumber(env.level)
  local tabs={}
  for i,t in ipairs(types) do
    local key=t[1]
    tabs[i]={label=t[2],active=category==key,action=function() state.category=key reset() end}
  end
  if playerLevel then
    tabs[#tabs+1]={label="Level "..playerLevel,active=state.near,action=function() state.near=not state.near reset() end}
  end
  local m={title="Places",tabs=tabs,rows={},icon=picture("zone","Places"),
    filter={placeholder="Find a place",value=state.query or "",change=function(q) state.query=q reset() end},
    sides=NS.CompendiumShell.sides(state.side,function(side) state.side=side reset() end),
    columns={{label="Place",width=4.3},{label="Levels",width=1.35},{label="Territory",width=1.8},
      {label="In",width=2.7},{label="Quests",width=1.4}},empty="No matching places"}
  m.rowHeight=19
  if not P or P.REFERENCE==false then m.empty=P and P.UPDATE_NEEDED or "Atlas unavailable" return m end
  local continent=state.continent
  if not state.world and not continent and ctx.kind=="place" and P.CONT_NAME[tonumber(ctx.id)] then
    continent=tonumber(ctx.id)
  end
  local shown=continent or state.preview or (P.CONTINENTS[1] and P.CONTINENTS[1].map)
  local atlas={zones={},env=env,countOnly=true,sides=m.sides}
  local combined=not continent and not state.pins and NS.CompendiumHomeMap
  if ctx.small then
    if combined then table.remove(m.columns,3) m.columns[4].label="Qs"
    else m.columns[5]=nil end
  end
  local list,byMap,group,counts={}, {}, {}, {all=0}
  for key in (state.group or ""):gmatch("[^|]+") do group[key]=true end
  local showBosses,showPlayers,showMonsters
  local function add(r,k,c,host)
    if not r.name or not r.key or P.hidden(r.key) then return end
    if (k=="zone" or k=="city") and r.map then
      local z={map=r.map,key=r.key,name=r.name,side=P.zoneSide(r.key),continent=c,id=r.id}
      byMap[r.map]=z
      atlas.zones[#atlas.zones+1]=z
      if state.pick==z.map then atlas.zone=z end
      z.action=function()
        if state.pick==z.map then state.pick=nil else state.pick=z.map end
        reset()
      end
    end
    if state.pick and r.map~=state.pick and (not r.entrance or r.entrance.map~=state.pick) then return end
    counts[k]=(counts[k] or 0)+1
    counts.all=counts.all+1
    if category~="all" and category~=k or continent and c~=continent then return end
    if query~="" and not r.name:lower():find(query,1,true) then return end
    if state.group and not group[r.key] then return end
    local level=r.minLevel and {lo=r.minLevel,hi=r.maxLevel} or P.levels(r.key)
    if state.near and playerLevel and (not level or not level.lo or playerLevel<level.lo or playerLevel>(level.hi or level.lo)) then return end
    local kind=(k=="raid" and "dungeon") or ((k=="city" or k=="zone") and "place") or k
    local action={kind=kind,id=kind=="dungeon" and r.key or r.id}
    local terr=kind=="place" and territory(P.zoneSide(r.key),state.side) or "—"
    local bosses,players
    if not ctx.small and kind=="dungeon" then
      local D=NS.WikiDungeon
      if D.bossRows then bosses=#D.bossRows(r.key) end
      if D.lockout and r.map then local _,n=D.lockout(r.map,k) players=n end
      if bosses and bosses>0 then showBosses=true end
      if players then showPlayers=true end
    end
    local monsters=monstersByPlace[r.key]
    if monsters and not ctx.small then showMonsters=true end
    list[#list+1]={label=r.name,key=r.key,icon=picture(k,r.name),action=action,monsters=monsters,
      kind=k,bosses=bosses,players=players,host=host,
      low=level and level.lo or math.huge,level=level,continent=c,map=r.map,entrance=r.entrance,
      cells={range(level),terr,host and host.name or P.CONT_NAME[c] or "Unknown",tostring(P.questCount(r.key) or "-")}}
  end
  for _,c in ipairs(P.CONTINENTS) do
    for _,r in ipairs(P.contZones(c.map)) do
      add(r,P.CITIES[r.name] and "city" or "zone",c.map)
    end
  end
  for _,r in ipairs(P.offZones()) do add(r,P.CITIES[r.name] and "city" or "zone") end
  local function venue(r,k)
    local host=r.entrance and byMap[r.entrance.map]
    if host and k~="battleground" and (category=="all" or category==k) then host.count=(host.count or 0)+1 end
    add(r,k,host and host.continent or r.continent,host)
  end
  if NS.WikiDungeon then for _,r in ipairs(NS.WikiDungeon.instances().list) do venue(r,r.kind) end end
  if NS.WikiPvpData then for _,r in ipairs(NS.WikiPvpData.list()) do venue(r,"battleground") end end
  for i,t in ipairs(types) do tabs[i].label=t[2].." "..(counts[t[1]] or 0) end
  local showKind=not ctx.small and category=="all"
  if showKind then m.columns[#m.columns+1]={label="Kind",width=2} end
  if showMonsters then m.columns[#m.columns+1]={label="Monsters",width=1.85} end
  if showBosses then m.columns[#m.columns+1]={label="Bosses",width=1.25} end
  if showPlayers then m.columns[#m.columns+1]={label="Players",width=1.35} end
  if showKind and showPlayers and showBosses then
    m.columns[1].width,m.columns[4].width=4.1,2.8
  end
  for _,col in ipairs(m.columns) do
    local sort=col.label
    col.active=state.sort==sort
    col.desc=state.reverse
    col.action=function()
      state.reverse=state.sort==sort and not state.reverse
      state.sort=sort
      state.scroll=0
      ctx.refresh()
    end
  end
  local function value(r)
    if not state.sort or state.sort=="Kind" then return kindOrder[r.kind] end
    if state.sort=="Bosses" then return r.bosses or 0 end
    if state.sort=="Players" then return r.players or 0 end
    if state.sort=="Place" then return r.label end
    if state.sort=="In" then return r.cells[3] end
    if state.sort=="Territory" then return r.cells[2] end
    if state.sort=="Qs" or state.sort=="Quests" then return tonumber(r.cells[4]) or -1 end
    return r.low
  end
  table.sort(list,function(a,b)
    if state.sort=="Monsters" and a.monsters~=b.monsters then
      if not a.monsters then return false end
      if not b.monsters then return true end
      if state.reverse then return a.monsters>b.monsters end
      return a.monsters<b.monsters
    end
    if state.reverse and state.sort~="Monsters" then a,b=b,a end
    if value(a)~=value(b) then return value(a)<value(b) end
    if a.low~=b.low then return a.low<b.low end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
  -- When all matches lie elsewhere, switch the preview without changing the
  -- filter. Clearing the query brings back the continent the player chose.
  if not continent then
    local first
    for _,r in ipairs(list) do
      if r.continent==shown then first=shown break end
      first=first or r.continent
    end
    shown=first or shown
  end
  local targets,marks={},{}
  for i,r in ipairs(list) do
    r.tip={r.label,table.concat(r.cells," · "),r.level and r.level.how}
    if ctx.small and not combined then r.cells[4]=nil end
    m.rows[i]=r
    targets[r.key]=r.action
    if shown and r.continent==shown and NS.WikiMap then
      local row={id=r.key,name=r.label,number=i,L=r.level}
      if r.action.kind=="place" then
        row.map=r.map
        NS.WikiPlace.atlasMarks(shown,{row})
      elseif r.entrance then
        local e,K=r.entrance,rawget(_G,"KoboldDB")
        if K and K.mapWorld and K.worldMap and NS.WikiMap.validPoint(e.x,e.y,100) then
          local ok,inst,n,w=pcall(K.mapWorld,e.map,e.x,e.y)
          if ok and inst and n and w then
            local ready,x,y=pcall(K.worldMap,shown,inst,n,w)
            if ready and NS.WikiMap.validPoint(x,y,100) then row.x,row.y=x,y end
          end
        end
      end
      if row.x and row.y then
        row.tip=r.label.." · "..r.cells[1].." · "..r.cells[2]
        row.link=r.action
        marks[#marks+1]=row
        if not combined then r.label=i..". "..r.label end
      end
    end
    if ctx.small and combined then table.remove(r.cells,2) end
    if r.host then
      r.cellActions={[ctx.small and combined and 2 or 3]={kind="place",id=r.host.id}}
    end
    if showKind then r.cells[#r.cells+1]=kinds[r.kind] end
    if showMonsters then r.cells[#r.cells+1]=tostring(r.monsters or "—") end
    if showBosses then r.cells[#r.cells+1]=r.bosses and r.bosses>0 and tostring(r.bosses) or "—" end
    if showPlayers then r.cells[#r.cells+1]=tostring(r.players or "—") end
  end
  local lines={}
  m.subtitle=(state.group and "Map selection" or P.CONT_NAME[continent] or "World").." · "..#list.." places"
  local d={title=P.CONT_NAME[shown] or "Atlas",lines=lines}
  m.detail=d
  if shown and NS.WikiMap then
    d.map={map=shown,zone=d.title,label=d.title,atlas=true}
    NS.WikiMap.embed(d.map,marks,{},"Places")
    d.bindMap=function(frame)
      return bind(frame,function(pin)
        if pin.count>1 then
          local keys={}
          for key in pairs(pin.group) do keys[#keys+1]=key end
          table.sort(keys)
          state.group,state.scroll=table.concat(keys,"|"),0
          ctx.refresh()
        elseif targets[pin.id] then ctx.activate(targets[pin.id]) end
      end,list)
    end
  end
  lines[1]={label="World map",action=function()
    state.pick,state.pins=nil,nil
    state.continent,state.world,state.preview=nil,true,shown
    reset() end}
  for _,c in ipairs(P.CONTINENTS) do
    local id=c.map
    lines[#lines+1]={label=c.name,action=function() state.continent,state.pick=id,nil reset() end}
  end
  lines[#lines+1]=#marks>0 and "Choose a pin or a list entry." or "No locations on this map."
  if combined then
    local function describe(z)
      return z.name.." · "..range(P.levels(z.key)).." · "..territory(z.side,state.side)
    end
    for _,z in ipairs(atlas.zones) do z.tip=describe(z) end
    local buttons={lines[1],{label="Atlas pins",action=function()
      state.pins,state.preview,state.pick=true,atlas.zone and atlas.zone.continent or shown,nil
      reset()
    end}}
    if atlas.zone then
      m.subtitle=atlas.zone.name.." · "..#list.." places"
      buttons[3]={label="Open zone",action=function() ctx.activate({kind="place",id=atlas.zone.id}) end}
    end
    m.atlas,m.atlasButtons=atlas,buttons
    m.sidePanel=panel("places",.44,atlas.zone and describe(atlas.zone) or "Choose a zone · Numbers show entrances",buttons,
      function(frame,w,h,preview)
        atlas.preview=function(z) preview(z and describe(z)) end
        if not NS.CompendiumHomeMap.draw(frame,w,h,atlas,{state={}}) then
          preview("Atlas unavailable · Choose a list entry")
          return
        end
        for _,r in ipairs(list) do
          local z=byMap[r.entrance and r.entrance.map or r.map]
          if z then
            r.onHover=function(on) NS.CompendiumHomeMap.hover(frame,on and z or nil) end
          end
        end
      end)
  end
  return m
end

local status={open="Available",active="In log",ready="In log",done="Done",never="Ineligible",
  lost="Ineligible",locked="Locked",soon="Locked"}

local function zoneMap(ctx,m,key,z,tab)
  local state,P,Q=ctx.state,NS.WikiPlaceData,NS.WikiQuest
  local quests=tab=="quests"
  local group=state.pinTab==tab and state.pinIds
  local function reset()
    state.pinTab,state.pinIds,state.scroll=nil,nil,0
    ctx.refresh()
  end
  local buttons={{label="World map",action=function() ctx.activate({kind="places"}) end},
    {label="Services",action=function() ctx.activate({kind="people",id=z.map}) end},
    {label="Zone facts",action=function() state.facts=true reset() end}}
  local filterKey=quests and "questQuery" or "placeQuery"
  local query=(state[filterKey] or ""):lower()
  m.filter={placeholder=quests and "Quest or giver" or "Place or service",value=state[filterKey] or "",
    change=function(s) state[filterKey]=s reset() end}
  local filters,rows,marks=nil,{},{}
  local function add(id,name,action,feature,extra,x,y,tip,priority)
    if group and not group[id] then return end
    if not (name.." "..feature.." "..extra):lower():find(query,1,true) then return end
    local located=NS.WikiMap.validPoint(x,y,100)
    local spot=located and string.format("%.1f, %.1f",x,y) or "Unknown"
    rows[#rows+1]={label=name,action=action,key=id,priority=priority,
      cells={feature,extra},tip=tip or (name.." · "..feature.." · "..spot),
      mark=located and {id=id,name=name,x=x,y=y,tip=tip or name} or nil}
    return rows[#rows]
  end
  if quests then
    m.columns={{label="Quest",width=4.5},{label="Status",width=1.6}}
    if not ctx.small then m.columns[3]={label="Starts with",width=2.6} end
    local e=Q.env()
    local side=Q.side(e)
    filters={}
    for i,word in ipairs({"All","Available","In log","Locked","Done","Ineligible"}) do
      filters[i]={label=word,active=(state.status or "All")==word,action=function() state.status=word reset() end}
    end
    for _,r in ipairs(NS.WikiPlace.questRows(P.zone(key))) do
      local q=NS.DB.quest(r.quest,side)
      if q then
        local current=NS.Rules.state(q,NS.Model.gameWins(r.quest,e))
        local word=status[current] or "Unknown"
        if not state.status or state.status=="All" or state.status==word then
          local giver=Q.people(q.starts,e,z.map)[1]
          local spot=giver and giver.spot
          if spot and spot.map~=z.map then spot=nil end
          local tip=r.name.." · "..word.."\n"..r.giverName.." · "..r.start.."\nTurn in to "..r.turn
          local label=r.name:gsub(" %(choice, from .-%)$"," (choice)"):gsub(" %(from .-%)$","")
          if r.limits and r.limits~="" then tip=tip.."\n"..r.limits end
          if q.xp and q.xp>0 then tip=tip.."\nBase XP · "..q.xp end
          local added=add(r.quest,(r.level and ("["..r.level.."] ") or "")..label,{kind="quest",id=r.quest},
            word,r.giverName,spot and spot.x,spot and spot.y,tip,r.level or 999)
          if added and not ctx.small and r.giverLink then added.cellActions={[2]=r.giverLink} end
        end
      end
    end
    buttons[#buttons+1]={label="Quest trees",action=function() ctx.activate({kind="questTrees",id=key}) end}
  else
    m.columns={{label="Place",width=4},{label="Look for",width=3},{label="Levels",width=1.3}}
    for _,r in ipairs(NS.WikiPlace.partsRows(z.map,ctx.id,key)) do
      local x,y=r.x,r.y
      if not x and r.area then x,y=P.areaPoint(z.map,{id=r.area}) end
      add("place:"..(r.area or r.name),r.name,{kind="place",id=ctx.id,variant=r.name},
        r.has and r.has:gsub(", named place","") or "Area",tostring(r.level or "—"),x,y,nil,r.has and 2 or (x and 3 or 4))
    end
    for _,r in ipairs(P.doors(z.map) or {}) do
      local link=r.kind=="battleground" and {kind="battleground",id=P.idOf(r.key)} or {kind="dungeon",id=r.key}
      add("door:"..r.key,r.name,link,r.kind,range(P.levels(r.key)),r.x,r.y,nil,1)
    end
    if #rows==0 and query=="" and not group then
      m.empty="No places recorded. See Creatures or People."
    end
    local located=false
    for _,r in ipairs(rows) do if r.mark then located=true break end end
    if not located and not group and query=="" then
      local scan=P.scan(z.map)
      if scan and scan.ready then
        local _,monsters=P.whoSplit(scan.rows,NS.WikiPlace.playerSide())
        if #monsters>0 then
          rows={}
          m.columns={{label="Creature",width=4},{label="Levels",width=1.6},{label="Spawns",width=1.4}}
          for _,r in ipairs(monsters) do
            add(r.id,r.name,{kind="creature",id=r.id,variant=z.map},NS.WikiPlace.creLevel(r) or "Unknown",
              tostring(r.points or "—"),nil,nil,nil,r.minLevel or 999)
          end
          m.filter=nil
        end
      end
    end
  end
  table.sort(rows,function(a,b)
    if a.priority~=b.priority then return a.priority<b.priority end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
  for i,row in ipairs(rows) do
    if quests and ctx.small then row.cells[2]=nil end
    if row.mark then
      row.mark.number=i
      marks[#marks+1]=row.mark
      row.label=i..". "..row.label
    end
  end
  if group then buttons[#buttons+1]={label="Clear pins",action=reset} end
  local spec=m.detail.map
  NS.WikiMap.embed(spec,marks,{},quests and "Quest starts" or "Places")
  m.rows,m.filters,m.mapButtons=rows,filters,buttons
  local caption=#rows..(quests and " quests" or " places").." · "..#marks.." mapped"
  if not m.filter then caption=#rows.." creatures · No marked places" end
  if group then caption=caption.." · Selected pins" end
  m.sidePanel=panel("zone",.49,caption,buttons,function(frame,w,h,preview)
    if not NS.WikiMap.thumb(frame,spec) then preview("Map unavailable · Choose a list entry") return end
    return bind(frame,function(pin)
      if pin.count>1 then
        state.pinTab,state.pinIds,state.scroll=tab,pin.group,0
        ctx.refresh()
      else
        for _,r in ipairs(rows) do if r.key==pin.id then ctx.activate(r.action) return end end
      end
    end,rows,preview)
  end,filters)
end

-- Preview positions directly on the existing map. The full page still opens
-- with a normal click. Hover never rebuilds the zone or its table.
local function spawnPreview(m,d,map,tab,section)
  local records={}
  if tab=="gather" then
    for _,group in ipairs(section.groups or {}) do
      for _,r in ipairs(group.rows or {}) do
        if r.object and r.name then
          -- Distinct object IDs can share one display name. Keep the
          -- source order used by CompendiumModel when flattening groups.
          local ids=records[r.name] or {}
          ids[#ids+1]=r.object
          records[r.name]=ids
        end
      end
    end
  else
    for _,r in ipairs(section.rows or {}) do if r.id and r.pts then records[r.id]=r.pts end end
  end
  local current,display
  for _,row in ipairs(m.rows) do
    local id=type(row.action)=="table" and row.action.id
    local ids=tab=="gather" and records[row.label]
    local object=ids and table.remove(ids,1)
    if object and not row.action then row.action={kind="node",id=object} end
    if object or (id and records[id]) then
      row.onHover=function(on)
        if not display or (not on and current~=row) then return end
        current=on and row or nil
        if not on then display() return end
        if object then
          if not row.positions then
            row.positions={}
            local pd=NS.WikiProfData
            if pd and pd.sourcePoints then
              for _,p in ipairs(pd.sourcePoints({kind="node",src=object},map)) do
                local t=row.positions
                t[#t+1],t[#t+2]=p[1],p[2]
              end
            end
          end
          display(row.positions)
        else display(records[id]) end
      end
    end
  end
  d.bindMap=function(frame)
    local thumb=NS.WikiMap.thumbOf(frame)
    if not thumb or not thumb.m then return end
    local pool=thumb.placeSpawns or {}
    thumb.placeSpawns=pool
    display=function(points)
      local count=0
      if points then
        local view=thumb.m:View()
        -- Dense records may be ordered by region. Retain a real sample in
        -- each occupied part of the viewport instead of dropping the tail.
        -- Up to 512 points stay exact. Larger sets use at most 32×24 dots.
        local occupied=#points>1024 and {}
        for i=1,#points-1,2 do
          local x,y=points[i],points[i+1]
          if NS.WikiMap.validPoint(x,y,100) then
            local px,py=thumb.m:toView(x/100,y/100)
            local cell
            if occupied and px and py then
              local col=math.min(31,math.max(0,math.floor(px*32/view.w)))
              local line=math.min(23,math.max(0,math.floor(py*24/view.h)))
              cell=line*32+col
            end
            if px and py and not (cell and occupied[cell]) then
              if cell then occupied[cell]=true end
              count=count+1
              local dot=pool[count] or NS.Skin.rect(thumb.btn,{1,.83,.28},"OVERLAY")
              pool[count]=dot
              dot:ClearAllPoints()
              local size=count==1 and 8 or 4
              px=math.max(size/2,math.min(view.w-size/2,px))
              py=math.max(size/2,math.min(view.h-size/2,py))
              dot:SetSize(size,size)
              dot:SetPoint("CENTER",thumb.m.frame,"TOPLEFT",view.x+px,-view.y-py)
              dot:Show()
            end
          end
        end
      end
      for i=count+1,thumb.placeSpawnCount or 0 do pool[i]:Hide() end
      thumb.placeSpawnCount=count
    end
    return function() display() display,current=nil,nil end
  end
end

local function place(ctx)
  local P=NS.WikiPlaceData
  local m=NS.CompendiumModel.make(ctx)
  local key,z=P.keyOf(ctx.id)
  if not key or not z then return m end
  if ctx.tab=="quests" or ctx.model.tab=="quests" then
    -- Keep the full native quest tooltip. Pull the starting location forward
    -- so it remains possible to distinguish quests filed in another zone.
    m.columns={{label="Quest",width=5},{label="Level",width=1},{label="Start zone",width=3}}
    if not ctx.small then m.columns[4]={label="Starts with",width=3} end
    for _,r in ipairs(m.rows) do
      local c=r.cells or {}
      if #c>1 then
        r.cells={c[1],c[4]}
        if not ctx.small then
          r.cells[3]=c[3]
          -- The giver has its own column in the wide comparison.
          r.label=r.label:gsub(" %(choice, from .-%)$"," (choice)")
        end
      elseif c[1] then
        r.label=r.label.." · "..c[1]
        r.cells={}
      end
    end
  end
  if (ctx.tab or "overview")=="overview" then
    for _,r in ipairs(m.rows) do
      local short=r.label:gsub(" %(choice, from .-%)$"," (choice)")
      if short~=r.label then r.tip=r.tip or r.label r.label=short end
    end
  end
  local lines={{label="Zone quests",action=function() NS.Wiki.setTab("quests") end}}
  if z.map then lines[#lines+1]={label="Services",action={kind="people",id=z.map}} end
  lines[#lines+1]={label="Territory",value=territory(P.zoneSide(key))}
  -- A completed local scan can supply levels before the global index is ready.
  -- Keep this page’s territory terms and preserve the other native links.
  local level=P.levels(key)
  local levels={label="Levels",value=range(level)}
  lines[#lines+1]=levels
  for _,line in ipairs(m.detail and m.detail.lines or {}) do
    local label=type(line)=="table" and line.label
    if label=="Levels" then
      if not level and line.value then levels.value=line.value end
    elseif label~="Side" and label~="Territory" and line~="The zone" then
      lines[#lines+1]=line
    end
  end
  local d={title=z.name,lines=lines,map=z.map and {map=z.map,label=z.name,zone=z.name}}
  for _,s in ipairs(ctx.model.sections or {}) do
    if s.kind=="map" and s.map then
      d.map=s.map
      d.bindMap=function(frame)
        return bind(frame,function(pin)
          if pin.count>1 then NS.Wiki.pick("mapChoice",{group=pin.group})
          else NS.Wiki.pick("mapChoice",{id=pin.id}) end
        end)
      end
    end
  end
  m.detail=d
  m.rowHeight=19
  m.detailLeft,m.detailWidth=true,.44
  local tab=ctx.tab or ctx.model.tab or "overview"
  if not ctx.variant then
    for i,t in ipairs(ctx.model.tabs or {}) do
      if t.count and m.tabs[i] then m.tabs[i].label=t.label.." "..t.count end
    end
    if tab=="drops" then
      m.detail=nil
      if m.columns[1] then m.columns[1].width=m.columns[1].width*1.25 end
    end
    if tab=="map" then m.detailWidth=.37 end
    if tab=="people" then
      m.detailWidth=.39
      if m.columns[2] then m.columns[2].width=195 end
    end
    if tab=="parts" then m.detailWidth=.39 end
    if z.map and ctx.model.sections and ctx.model.sections[1] and
        (tab=="creatures" or tab=="people" or tab=="gather") then
      spawnPreview(m,d,z.map,tab,ctx.model.sections[1])
    end
    for _,r in ipairs(m.rows) do
      local c=r.cells or {}
      if tab=="map" then
        r.tip=r.tip or r.label
        r.label=r.label:gsub(" %(choice, from .-%)$"," (choice)")
      elseif tab=="parts" and c[4] then
        r.tip=r.tip or (r.label.." · "..c[4])
        c[4]=c[4]:gsub(", named place","")
      elseif tab=="gather" and c[1] and #c[1]>28 then
        r.tip=r.tip or (r.label.." · "..c[1])
        c[1]=c[1]:match("^[^,]+").." …"
      elseif (tab=="gather" or tab=="parts") and #c==0 and #r.label>80 then
        r.tip=r.label
        r.label=tab=="parts" and "Locations use the centre of recorded markers." or "Spawns count recorded locations in this zone."
      end
    end
  end
  if not ctx.variant and z.map and NS.WikiMap and (tab=="overview" or tab=="quests") then
    if not ctx.state.facts then zoneMap(ctx,m,key,z,tab)
    else
      table.insert(lines,1,{label="Return to map",action=function() ctx.state.facts=nil ctx.refresh() end})
    end
  end
  return m
end

NS.Redesign.register("Places",function(ctx)
  if ctx.kind=="places" or not NS.WikiPlaceData or NS.WikiPlaceData.WORLD[tonumber(ctx.id)] then return directory(ctx) end
  return place(ctx)
end)
