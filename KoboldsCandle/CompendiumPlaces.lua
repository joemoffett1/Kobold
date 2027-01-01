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
  if (kind=="dungeon" or kind=="raid") and NS.WikiPlace and NS.WikiPlace.instanceIcon then
    return NS.WikiPlace.instanceIcon(kind=="raid")
  end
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
local function panel(key,fraction,caption,buttons,draw,filters,atlas)
  return {key=key,fraction=fraction,draw=function(parent,w,h)
    local S=NS.Skin
    local pool=parent.places
    if not pool then
      pool={frame=CreateFrame("Frame",nil,parent),buttons={},text=S.text(parent,"line")}
      parent.places=pool
      pool.text:SetJustifyH(atlas and "LEFT" or "CENTER")
      pool.text:SetTextColor(1,.82,.46)
      if atlas then
        S.rect(parent,{.133,.093,.058}):SetAllPoints(parent)
        S.edge(parent,S.C.wkLine)
        pool.title=S.text(parent,"line",{.82,.76,.66})
        pool.title:SetJustifyH("RIGHT")
      end
    end
    if pool.unbind then pool.unbind() pool.unbind=nil end
    local function position(o,x,y,width,height)
      o:ClearAllPoints()
      o:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
      o:SetSize(width,height)
      o:Show()
    end
    local n=0
    local function button(item,x,y,width)
      n=n+1
      local b=pool.buttons[n]
      if not b then
        b=CreateFrame("Button",nil,parent)
        pool.buttons[n]=b
        b.fill=S.rect(b,{.11,.15,.19},"BACKGROUND",0,1)
        b.fill:SetAllPoints(b)
        if atlas then S.edge(b,S.C.wkLine) end
        b.label=S.text(b,"line")
        b.label:SetAllPoints(b)
        b.label:SetJustifyH("CENTER")
        b:SetScript("OnClick",function() b.go() end)
        b:SetScript("OnEnter",function() b.label:SetTextColor(1,1,1) end)
        b:SetScript("OnLeave",function() b.label:SetTextColor(1,.82,.46) end)
      end
      b.label:SetTextColor(1,.82,.46)
      b.label:SetText(item.label)
      if atlas then b.fill:SetColorTexture(.078,.066,.057,1)
      else b.fill:SetColorTexture(item.active and .32 or .165,item.active and .23 or .133,.106,1) end
      b.go=item.action
      position(b,x,y,width,23)
      return b
    end
    local function bar(items,y)
      local width=math.floor((w-4)/#items)
      for i,item in ipairs(items) do
        button(item,3+(i-1)*width,y,width-2)
      end
    end
    local top,foot=filters and 28 or 2,52
    if atlas then
      top,foot=37,35
      local selector=button({label=atlas.zone and atlas.zone.name or "All zones"},9,7,183)
      if not pool.picker then
        local d={root=parent,open=selector,bar=parent,barHeight=32,map=pool.frame}
        NS.CompendiumZonePicker(d)
        pool.picker=d
        selector.label:ClearAllPoints()
        selector.label:SetPoint("TOPLEFT",selector,"TOPLEFT",8,0)
        selector.label:SetPoint("BOTTOMRIGHT",selector,"BOTTOMRIGHT",-17,0)
        selector.label:SetJustifyH("LEFT")
        for i=0,3 do
          local t=S.rect(selector,S.C.wkGold,"ARTWORK")
          t:SetPoint("RIGHT",selector,"RIGHT",-7-i,1-i)
          t:SetSize(7-i*2,1)
        end
      end
      local d=pool.picker
      d.model,d.limit=atlas,math.min(15,math.max(3,math.floor((h-76)/24)))
      selector.go=selector.run
      if buttons[3] then
        pool.title:Hide()
        button(buttons[3],w-107,7,98)
      else
        pool.title:SetText(atlas.caption)
        position(pool.title,196,7,w-206,23)
      end
      button(buttons[2],w-88,h-29,79)
      position(pool.text,10,h-29,w-105,23)
    else
      bar(buttons,h-26)
      if filters then bar(filters,2) end
      position(pool.text,3,h-51,w-6,23)
    end
    for i=n+1,#pool.buttons do pool.buttons[i]:Hide() end
    local mw,mh=w-4,h-top-foot
    local mapHeight=atlas and math.min(mh,math.floor(mw*668/850)) or mh
    local mapWidth=atlas and math.min(mw,math.floor(mh*850/668)) or mw
    position(pool.frame,math.floor((w-mapWidth)/2),top+math.floor((mh-mapHeight)/2),mapWidth,mapHeight)
    pool.text:SetText(caption)
    pool.unbind=draw(pool.frame,mapWidth,mapHeight,function(label) pool.text:SetText(label or caption) end)
    if pool.picker and pool.picker.menu:IsShown() then pool.picker.updatePicker() end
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

-- Same header for both ways into the atlas. Keep the native search field
-- and its keyboard controls in the tab row below the illustration.
local function directoryHeader(ctx,m,instances)
  m.customHeaderKey="places"
  m.headerHeight=ctx.small and 34 or 50
  m.customHeader=function(host,_,_,w,h)
    local S=NS.Skin
    local a=rawget(host,"directory")
    if not a then
      S.rect(host,{.052,.079,.106}):SetAllPoints(host)
      S.edge(host,{.35,.29,.18})
      a={crests={},art=host:CreateTexture(nil,"BACKGROUND",nil,1),title=S.text(host,"zone",S.C.wkTitle),
        hint=S.text(host,"line",{.66,.78,.9}),summary=S.text(host,"line",{.84,.8,.7})}
      host.directory=a
      a.art:SetAllPoints(host)
      a.art:SetTexCoord(.04,.96,.34,.45)
      a.art:SetAlpha(.19)
      a.hint:SetText("Browse by location")
      a.summary:SetJustifyH("RIGHT")
    end
    a.art:SetTexture(instances and 131824 or 131839)
    a.activate=ctx.activate
    local sideSize=ctx.small and 22 or 26
    local rhs=NS.CompendiumShell.drawSides(a,host,a.crests,m.sides,w-6,math.floor((h-sideSize)/2),sideSize)
    local function set(s,x,y,width,height)
      s:ClearAllPoints()
      s:SetPoint("TOPLEFT",host,"TOPLEFT",x,-y)
      s:SetSize(width,height)
      s:Show()
    end
    a.title:SetText(m.title)
    set(a.title,12,0,225,ctx.small and h or 30)
    if ctx.small then a.hint:Hide() else set(a.hint,13,26,225,20) end
    a.summary:SetText(m.subtitle)
    set(a.summary,242,0,rhs-253,h)
  end
end

local function entrancePoint(e,continent)
  local K=rawget(_G,"KoboldDB")
  if not (e and continent and K and K.mapWorld and K.worldMap and NS.WikiMap and NS.WikiMap.validPoint(e.x,e.y,100)) then return end
  local ok,inst,n,w=pcall(K.mapWorld,e.map,e.x,e.y)
  if ok and inst and n and w then
    local ready,x,y=pcall(K.worldMap,continent,inst,n,w)
    if ready and NS.WikiMap.validPoint(x,y,100) then return x,y end
  end
end

local function zoomLine(zoom,change)
  return {label="Zoom",value=tostring(zoom).."x",tip="Cycle map zoom · 1x, 2x, 4x",
    action=function() change(zoom>=4 and 1 or zoom*2) end}
end

local function directory(ctx,instances)
  local P,state=NS.WikiPlaceData,ctx.state
  local category=state.category or "all"
  local entrances=instances~=nil or category=="dungeon" or category=="raid"
  local query=(state.query or ""):lower():match("^%s*(.-)%s*$")
  local function matches(name,kind,zone)
    return query=="" or name:lower():find(query,1,true)
      or entrances and ((zone or ""):lower():find(query,1,true) or kinds[kind]:lower():find(query,1,true))
  end
  local function travelMatch(map)
    if not map or entrances then return end
    for _,flight in ipairs(P.flights(map) or {}) do
      local name=P.fpName(flight)
      if name and name:lower():find(query,1,true) then return name end
    end
    for _,door in ipairs(P.doors(map) or {}) do
      if door.name and door.name:lower():find(query,1,true) then return door.name end
    end
  end
  local function reset()
    state.scroll,state.group,state.mapPin=0,nil,nil
    ctx.refresh()
  end
  local env=NS.env and NS.env() or {}
  local playerLevel=tonumber(env.level)
  local tabs=instances and instances.tabs or {}
  if not instances then
    for i,t in ipairs(types) do
      local key=t[1]
      tabs[i]={label=t[2],active=category==key,action=function() state.category,state.pick=key,nil reset() end}
    end
  end
  if playerLevel and not instances then
    tabs[#tabs+1]={label="Level "..playerLevel,active=state.near,action=function() state.near=not state.near reset() end}
  end
  if state.group then tabs[#tabs+1]={label="Clear pins",action=reset} end
  local m={title=instances and instances.title or "Places",tabs=tabs,rows={},icon=picture("zone","Places"),
    filter={placeholder=entrances and "Instance or zone" or "Find a place",value=state.query or "",change=function(q) state.query=q reset() end},
    sides=NS.CompendiumShell.sides(state.side,function(side) state.side=side reset() end),
    columns={{label="Place",width=4.3},{label="Levels",width=1.35},{label="Territory",width=1.8},
      {label="In",width=2.7},{label="Quests",width=1.4}},empty="No matching places"}
  m.rowHeight=19
  m.cursorKey=table.concat({ctx.tab or category,query,tostring(state.pick),tostring(state.sort),tostring(state.reverse),
    tostring(state.near),tostring(state.continent),state.group or ""},"|")
  if not P or (not instances and P.REFERENCE==false) then m.empty=P and P.UPDATE_NEEDED or "Atlas unavailable" return m end
  directoryHeader(ctx,m,instances)
  if instances then
    m.empty=state.pick and "No matching instances here. Choose All zones to search everywhere." or "No matching instances."
  end
  local continent=state.continent
  if not state.world and not continent and ctx.kind=="place" and P.CONT_NAME[tonumber(ctx.id)] then
    continent=tonumber(ctx.id)
  end
  local shown=continent or state.preview or (P.CONTINENTS[1] and P.CONTINENTS[1].map)
  local atlas={zones={},env=env,countOnly=true,sides=m.sides,entrances=entrances or category=="all"}
  local combined=P.REFERENCE~=false and not continent and not state.pins and NS.CompendiumHomeMap
  if entrances then
    m.columns={{label="Place",width=4.5},{label="Levels",width=1.25},{label="In",width=3.15},{label="Quests",width=1.28}}
  elseif ctx.small then
    if combined then table.remove(m.columns,3) m.columns[4].label="Qs"
    else m.columns[5]=nil end
  end
  local list,byMap,group,counts={}, {}, {}, {all=0}
  for key in (state.group or ""):gmatch("[^|]+") do group[key]=true end
  local showBosses,showPlayers,showMonsters
  local function add(r,k,c,host,record)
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
    if instances and not record then return end
    if state.pick and r.map~=state.pick and (not r.entrance or r.entrance.map~=state.pick) then return end
    counts[k]=(counts[k] or 0)+1
    counts.all=counts.all+1
    if category~="all" and category~=k or continent and c~=continent then return end
    local zone=host and host.name or record and record.zone
    local via
    if not matches(r.name,k,zone) then
      via=(k=="zone" or k=="city") and travelMatch(r.map)
      if not via then return end
    end
    if state.group and not group[r.key] then return end
    local level,estimate
    if record then
      if record.lo then level={lo=record.lo,hi=tonumber((record.levelText or ""):match("(%d+)$"))}
      else estimate=P.levels(r.key) end
    else level=r.minLevel and {lo=r.minLevel,hi=r.maxLevel} or P.levels(r.key) end
    if (k=="raid" or k=="dungeon") and level and level.quests then estimate,level=level,nil end
    if state.near and playerLevel and (not level or not level.lo or playerLevel<level.lo or playerLevel>(level.hi or level.lo)) then return end
    local kind=(k=="raid" and "dungeon") or ((k=="city" or k=="zone") and "place") or k
    local action={kind=kind,id=kind=="dungeon" and r.key or r.id}
    local terr=kind=="place" and territory(P.zoneSide(r.key),state.side) or "—"
    local bosses,players=record and record.bosses,record and record.players
    if kind=="dungeon" then
      local D=NS.WikiDungeon
      if not record and (not ctx.small or entrances) and D.bossRows then bosses=#D.bossRows(r.key) end
      if not record and D.lockout and r.map then local _,n=D.lockout(r.map,k) players=n end
      if not ctx.small and bosses and bosses>0 then showBosses=true end
      if not ctx.small and players then showPlayers=true end
      -- The normal level index skips quest counts on maps where creature
      -- spawns already supplied the range. Fill just those missing counts.
      if not record and not P.questCount(r.key) and P.questLevels then P.questLevels(r.key) end
    end
    local monsters=monstersByPlace[r.key]
    if monsters and not ctx.small then showMonsters=true end
    local icon=instances and instances.icon({title=r.name,raid=k=="raid"}) or picture(k,r.name)
    local lv=record and record.levelText and record.levelText:gsub(" to ","-") or range(level)
    if entrances and lv=="Unknown" then lv="—" end
    list[#list+1]={label=r.name,key=r.key,icon=icon,action=action,monsters=monsters,via=via,
      kind=k,bosses=bosses,players=players,host=host,
      door=record and record.door,colour=entrances and {.35,.66,1} or nil,
      questRange=estimate and estimate.quests and range(estimate),
      low=level and level.lo or math.huge,level=level,continent=c,map=r.map,entrance=r.entrance,
      cells={lv,terr,zone or P.CONT_NAME[c] or "Unknown",tostring(record and record.quests or P.questCount(r.key) or "-")}}
  end
  for _,c in ipairs(P.CONTINENTS) do
    for _,r in ipairs(P.contZones(c.map)) do
      add(r,P.CITIES[r.name] and "city" or "zone",c.map)
    end
  end
  for _,r in ipairs(P.offZones()) do add(r,P.CITIES[r.name] and "city" or "zone") end
  local function venue(r,k)
    local record=instances and instances.rows[r.key]
    if instances and not record then return end
    local host=r.entrance and byMap[r.entrance.map]
    if host and k~="battleground" and (category=="all" or category==k) and matches(r.name,k,host.name) then
      host.count=(host.count or 0)+1
      host.names=host.names and host.names..", "..r.name or r.name
      if combined and not host.pinX then host.pinX,host.pinY=entrancePoint(r.entrance,host.continent) end
    end
    add(r,k,host and host.continent or r.continent,host,record)
  end
  if NS.WikiDungeon then for _,r in ipairs(NS.WikiDungeon.instances().list) do venue(r,r.kind) end end
  if not instances then
    if NS.WikiPvpData then for _,r in ipairs(NS.WikiPvpData.list()) do venue(r,"battleground") end end
    for i,t in ipairs(types) do tabs[i].label=t[2].." "..(counts[t[1]] or 0) end
  end
  local showKind=not ctx.small and category=="all" and not instances
  if showKind then m.columns[#m.columns+1]={label="Kind",width=2} end
  if showMonsters then m.columns[#m.columns+1]={label="Monsters",width=1.85} end
  if showBosses then m.columns[#m.columns+1]={label="Bosses",width=1.25} end
  if showPlayers then m.columns[#m.columns+1]={label="Players",width=1.35} end
  if showKind and showPlayers and showBosses then
    m.columns[1].width,m.columns[4].width=4.1,2.8
  end
  for _,col in ipairs(m.columns) do
    local sort=col.label
    if entrances and sort=="Quests" then
      col.tip={"Quests filed here","The guide can also show quests started by a boss drop."}
    end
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
    if state.sort=="Place" then return (r.label:gsub("^The ","")) end
    if state.sort=="In" then return r.cells[3] end
    if state.sort=="Territory" then return r.cells[2] end
    if state.sort=="Qs" or state.sort=="Quests" then return tonumber(r.cells[4]) or -1 end
    return r.low
  end
  table.sort(list,function(a,b)
    if state.sort=="Monsters" or state.sort=="Bosses" or state.sort=="Players" or state.sort=="Levels" then
      local key=state.sort=="Levels" and "low" or state.sort:lower()
      local x,y=a[key],b[key]
      if x~=y then
        if not x or x==math.huge then return false end
        if not y or y==math.huge then return true end
        if state.reverse then return x>y end
        return x<y
      end
    elseif state.reverse then
      a,b=b,a
    end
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
    if r.via then r.tip[#r.tip+1]=r.via end
    if entrances then
      r.tip={r.label,kinds[r.kind].." · "..r.cells[1].." · "..r.cells[3],
        r.players and r.players.." players" or "Group size unknown"}
      if r.bosses then r.tip[#r.tip+1]=r.bosses..(r.bosses==1 and " boss" or " bosses") end
      if r.door then r.tip[#r.tip+1]=r.door end
      r.tip[#r.tip+1]="Quests filed here · "..r.cells[4]
      if r.questRange then r.tip[#r.tip+1]="Estimated quest levels · "..r.questRange end
    elseif ctx.small and not combined then r.cells[4]=nil end
    m.rows[i]=r
    targets[r.key]=r.action
    if shown and r.continent==shown and NS.WikiMap then
      local row={id=r.key,name=r.label,number=i,L=r.level}
      if r.action.kind=="place" then
        row.map=r.map
        NS.WikiPlace.atlasMarks(shown,{row})
      elseif r.entrance then
        row.x,row.y=entrancePoint(r.entrance,shown)
      end
      if row.x and row.y then
        row.tip=r.label.." · "..r.cells[1].." · "..r.cells[entrances and 3 or 2]
        row.link=r.action
        marks[#marks+1]=row
        if not combined then r.label=i..". "..r.label end
      end
    end
    local noTerritory=entrances or ctx.small and combined
    if noTerritory then table.remove(r.cells,2) end
    if r.host then
      r.cellActions={[noTerritory and 2 or 3]={kind="place",id=r.host.id}}
    end
    if showKind then r.cells[#r.cells+1]=kinds[r.kind] end
    if showMonsters then r.cells[#r.cells+1]=tostring(r.monsters or "—") end
    if showBosses then r.cells[#r.cells+1]=r.bosses and r.bosses>0 and tostring(r.bosses) or "—" end
    if showPlayers then r.cells[#r.cells+1]=tostring(r.players or "—") end
  end
  local lines={}
  local total=#list..(entrances and (#list==1 and " instance" or " instances") or (#list==1 and " place" or " places"))
  m.subtitle=(state.group and "Map selection" or P.CONT_NAME[continent] or "World").." · "..total
  local d={title=P.CONT_NAME[shown] or "Atlas",lines=lines}
  m.detail=d
  if shown and NS.WikiMap then
    d.map={map=shown,zone=d.title,label=d.title,atlas=true}
    NS.WikiMap.embed(d.map,marks,{mapZoom=state.atlasZoom,mapChoice={id=state.mapPin}},"Places")
    -- Choosing a pin in a zoomed map should not recenter the atlas on Back.
    d.map.embed.cx,d.map.embed.cy=state.atlasX,state.atlasY
    if state.mapPin then
      for _,r in ipairs(list) do r.selected=r.key==state.mapPin end
    end
    d.bindMap=function(frame)
      return bind(frame,function(pin)
        if pin.count>1 then
          local keys={}
          for key in pairs(pin.group) do keys[#keys+1]=key end
          table.sort(keys)
          state.group,state.scroll=table.concat(keys,"|"),0
          ctx.refresh()
        elseif targets[pin.id] then
          state.mapPin=pin.id
          ctx.activate(targets[pin.id])
        end
      end,list)
    end
  end
  lines[1]={label="World map",action=function()
    state.pick,state.pins=nil,nil
    state.continent,state.world,state.preview=nil,true,shown
    reset() end}
  for _,c in ipairs(P.CONTINENTS) do
    local id=c.map
    lines[#lines+1]={label=c.name,action=function()
      state.continent,state.pick,state.atlasZoom,state.atlasX,state.atlasY=id,nil,nil,nil,nil
      reset()
    end}
  end
  if d.map and not combined then
    lines[#lines+1]=zoomLine(state.atlasZoom or 1,function(z)
      local sel=d.map.embed.selected
      state.atlasZoom,state.atlasX,state.atlasY=z,sel and sel.x/100,sel and sel.y/100
      ctx.refresh()
    end)
    if not instances and P.CONT_NAME[shown] then
      lines[#lines+1]={label="Towns",value=P.CONT_NAME[shown],action={kind="place",id=shown,tab="towns"}}
    end
  end
  lines[#lines+1]=#marks>0 and "Choose a pin or a list entry." or "No locations on this map."
  if combined then
    local function describe(z)
      local level=P.levels(z.key)
      local parts={z.name}
      if level and level.lo then parts[#parts+1]="Lv "..range(level) end
      if z.count then parts[#parts+1]=z.count..(z.count==1 and " entrance" or " entrances")
      else parts[#parts+1]=territory(z.side,state.side) end
      return table.concat(parts," · ")
    end
    for _,z in ipairs(atlas.zones) do z.tip=z.names or describe(z) end
    local buttons={lines[1],{label="Atlas pins",action=function()
      state.pins,state.preview,state.pick=true,atlas.zone and atlas.zone.continent or shown,nil
      reset()
    end}}
    if atlas.zone then
      m.subtitle=atlas.zone.name.." · "..total
      buttons[3]={label="Open zone",action=function() ctx.activate({kind="place",id=atlas.zone.id}) end}
    end
    atlas.caption=(entrances or category=="all") and "Entrances by zone" or "Select a zone"
    table.sort(atlas.zones,function(a,b) return a.name<b.name end)
    local choices={{name="All zones",clear=true,action=lines[1].action}}
    for _,z in ipairs(atlas.zones) do choices[#choices+1]=z end
    m.atlas,m.atlasButtons=atlas,buttons
    m.sidePanel=panel("places",ctx.small and .43 or .47,atlas.zone and describe(atlas.zone) or "Choose a zone on the map or from the list",buttons,
      function(frame,w,h,preview)
        atlas.preview=function(z) preview(z and describe(z)) end
        atlas.atlasZones=choices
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
      end,nil,atlas)
  end
  return m
end
NS.CompendiumPlaces.directory=directory

local status={open="Available",active="In log",ready="In log",done="Done",never="Ineligible",
  lost="Ineligible",locked="Locked",soon="Locked"}

local function zoneMap(ctx,m,key,z,tab)
  local state,P,Q=ctx.state,NS.WikiPlaceData,NS.WikiQuest
  local quests=tab=="quests"
  local group=state.pinTab==tab and state.pinIds
  local function reset()
    state.pinTab,state.pinIds,state.scroll=nil,nil,0
    if quests then
      state.cursor,state.zoneQuestList,state.camp=nil,0,nil
      state.shellCursor,state.shellTarget=nil,nil
    end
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
    buttons[#buttons+1]={label="Quest chains",action=function() ctx.activate({kind="questTrees",id=key}) end}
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
      local added=add("door:"..r.key,r.name,link,r.kind,range(P.levels(r.key)),r.x,r.y,nil,1)
      if added then added.icon=picture(r.kind,r.name) end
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
  if quests and NS.CompendiumQuestDiscovery then NS.CompendiumQuestDiscovery.zone(ctx,m,key,z.map) end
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

-- Queries belong to this visit and tab. Search every field before removing
-- columns on narrow layouts, so a hidden giver remains searchable.
local function filter(ctx,m,key,hint)
  local state=ctx.state
  local text=state[key] or ""
  m.filter={value=text,placeholder=hint,change=function(value)
    state[key],state.scroll=value,0
    ctx.refresh()
  end}
  m.cursorKey=key..":"..text
  return text:lower():match("^%s*(.-)%s*$")
end

local function localList(ctx,m,section,key,hint)
  local query=filter(ctx,m,key,hint)
  local rows={}
  for _,r in ipairs(section.rows or {}) do
    local row=NS.CompendiumModel.row(section,r)
    if query=="" or (row.label.." "..table.concat(row.cells," ")):lower():find(query,1,true) then
      row.key=r.key or r.quest or r.id
      if section.initialId then row.selected=r.name==section.initialId end
      rows[#rows+1]=row
    end
  end
  m.rows,m.empty=rows,query~="" and "No matches" or section.empty
end

local function towns(ctx)
  local m=NS.CompendiumModel.make(ctx)
  local s=ctx.model.sections[1]
  if not s or s.kind~="list" then return m end
  local id=ctx.id
  m.tabs={{label="Atlas",action={kind="place",id=id}},{label="Towns",active=true}}
  m.columns={{label="Town",width=4},{label="Zone",width=3},{label="Services",width=4}}
  localList(ctx,m,s,"townQuery","Town, zone or service")
  m.rowHeight=22
  m.subtitle=#m.rows.." towns"
  return m
end

-- A zone can have thousands of drops. Filter the prepared search text and
-- defer item art, chance formatting and links until a row comes into view.
local dropRow={__index=function(p,key)
  local row=rawget(p,"drawn")
  if not row then
    local r,grid=p.record,p.grid
    local source=grid.link(r,"source")
    local chance=NS.Wiki.pct(r.chance) or "—"
    row={label=r.name,item=r.item,icon={item=r.item},action=grid.link(r,"name"),
      cells={r.source,r.method,chance},cellActions={source},
      itemNote=r.source.." · "..r.method.." · "..chance,
      tip={r.name,r.source,r.method,grid.note}}
    if grid.wide then row.cells[4],row.cells[5],row.cells[6]=r.type,r.level or "—",r.use or "—" end
    if r.npc then
      local hint=grid.npc and "Right-click to clear creature filter" or "Right-click to show this creature's drops"
      row.tip[#row.tip+1]=hint
      row.preview=function() grid.setNpc(not grid.npc and r.npc or nil) end
    end
    p.drawn=row
  end
  return row[key]
end}

local function drops(ctx,s)
  local state=ctx.state
  local m={title=ctx.model.title,tabs=NS.CompendiumModel.tabs(ctx.model),rows={},rowHeight=22,
    columns={{label="Item",width=4},{label="Creature",width=3},{label="Method",width=1.3},{label="Chance",width=1}}}
  if not ctx.small then
    m.columns[5],m.columns[6],m.columns[7]={label="Type",width=1.8},{label="Item lvl",width=1},{label="Use lvl",width=1}
  end
  local query=filter(ctx,m,"dropQuery","Item, creature or method")
  m.cursorKey=m.cursorKey..":"..tostring(state.dropNpc)
  local grid={wide=not ctx.small,link=s.link,npc=state.dropNpc,note=s.note}
  grid.setNpc=function(id)
    state.dropNpc,state.scroll=id,0
    ctx.refresh()
  end
  if grid.npc then
    m.tabs[#m.tabs+1]={label="All creatures",action=function() grid.setNpc(nil) end}
  end
  local source
  for _,r in ipairs(s.rows) do
    if not grid.npc or r.npc==grid.npc then
      source=r.source
      if query=="" or r.search:find(query,1,true) then
        m.rows[#m.rows+1]=setmetatable({key=r.key,record=r,grid=grid},dropRow)
      end
    end
  end
  m.subtitle=(grid.npc and source and source.." · " or "")..#m.rows.." drops"
  m.empty=#s.rows>0 and "No matching drops" or s.empty
  return m
end

-- On Map, provide the same selection as the pins even for locations with no
-- art or coordinates. The Open column follows a record without losing the map.
local function mapList(ctx,m,spec)
  local view=spec.embed
  local selected=view.selected
  local lines={zoomLine(view.zoom,function(z) NS.Wiki.pick("mapZoom",z) end)}
  if view.group then
    lines[#lines+1]={label="All locations",action=function() NS.Wiki.pick("mapChoice",nil) end}
  end
  if spec.x and spec.y then
    lines[#lines+1]={label=spec.label or spec.zone,value=string.format("%.1f, %.1f",spec.x,spec.y)}
  end
  if view.canShow then
    lines[#lines+1]={label="Show on map",action=function() NS.WikiMap.show(spec) end}
  end
  for i,r in ipairs(m.rows) do
    if i>1 then
      lines[#lines+1]={label=r.label,value=r.cells[1],action=r.action,icon=r.icon,tip=r.tip}
    end
  end
  for _,line in ipairs(m.detail.lines) do lines[#lines+1]=line end
  m.detail.lines=lines
  m.detail.key="map:"..tostring(selected and selected.id)
  m.detail.title=spec.label or spec.zone
  m.columns={{label=view.title,width=4},{label="Location",width=2},{label="Details",width=1.5}}
  m.rows={}
  local query=filter(ctx,m,"localMapQuery",ctx.variant and "Find a person" or "Find a place")
  local function selectPin(id)
    NS.Wiki.pick("mapChoice",{id=id})
  end
  for _,r in ipairs(view.rows) do
    if query=="" or r.name:lower():find(query,1,true) then
      local id=r.id
      m.rows[#m.rows+1]={label=r.number..". "..r.name,key=id,selected=r==selected,
        cells={r.where or "Unknown",r.link and "Open" or "—"},cellActions={[2]=r.link},
        action=function() selectPin(id) end,tip={r.name,r.where or "Location unknown"}}
    end
  end
  m.detail.bindMap=function(frame)
    return bind(frame,function(pin)
      if pin.count>1 then NS.Wiki.pick("mapChoice",{group=pin.group})
      else selectPin(pin.id) end
    end,m.rows)
  end
  m.empty=query~="" and "No matches" or ctx.variant and "No people recorded" or "No places recorded"
end

local function place(ctx)
  local P=NS.WikiPlaceData
  local tab=ctx.tab or ctx.model.tab or "overview"
  local first=ctx.model.sections and ctx.model.sections[1]
  if tab=="drops" and first and first.acquisition then return drops(ctx,first) end
  local m=NS.CompendiumModel.make(ctx)
  local key,z=P.keyOf(ctx.id)
  if not key or not z then return m end
  if ctx.variant then
    for i,t in ipairs(ctx.model.tabs or {}) do
      if m.tabs[i] and t.key=="overview" then m.tabs[i].label="Services"
      elseif m.tabs[i] and t.key=="quests" then m.tabs[i].label="Local quests" end
    end
  end
  if first and first.kind=="list" then
    if tab=="parts" then localList(ctx,m,first,"partsQuery","Find a place")
    elseif tab=="quests" and ctx.variant then localList(ctx,m,first,"localQuestQuery","Quest, zone or giver") end
    if first.loading and #first.rows==0 then
      m.empty="Loading…"
      if m.rows[1] and m.rows[1].label=="No records" then m.rows[1].label=m.empty end
    end
  end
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
  local lines={{label="Zone quests",action=ctx.variant and {kind="place",id=ctx.id,tab="quests"}
    or function() NS.Wiki.setTab("quests") end}}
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
    end
  end
  m.detail=d
  m.rowHeight=19
  m.detailLeft,m.detailWidth=true,.44
  if ctx.variant and ctx.small and tab=="people" then
    m.detailWidth=.38
    if m.columns[2] then m.columns[2].width=225 end
  end
  if tab=="map" and d.map and d.map.embed then
    mapList(ctx,m,d.map)
    return m
  end
  if not ctx.variant then
    for i,t in ipairs(ctx.model.tabs or {}) do
      if t.count and m.tabs[i] then m.tabs[i].label=t.label.." "..t.count end
    end
    if tab=="drops" then
      m.detail=nil
      if m.columns[1] then m.columns[1].width=m.columns[1].width*1.25 end
    end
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
      if tab=="parts" and c[4] then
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

NS.CompendiumPlaces.view=place
NS.Redesign.register("Places",function(ctx)
  if ctx.tab=="towns" and NS.WikiPlaceData and NS.WikiPlaceData.WORLD[tonumber(ctx.id)] then return towns(ctx) end
  if ctx.kind=="places" or not NS.WikiPlaceData or NS.WikiPlaceData.WORLD[tonumber(ctx.id)] then return directory(ctx) end
  return place(ctx)
end)
