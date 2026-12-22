-- Item visits reuse WikiItem's incremental acquisition, quest and recipe projections.
-- Only the row key and filters live in history. Never pin a cached record there.
local NS = KoboldsCandleNS
local W = NS.Wiki
local order = {"Skinning","Sources","Chests","Vendors","Gather","Crafted","Other","Uses","Quests","Suffixes"}
local function place(map)
  if map then return {kind="place",id=NS.WikiPlaceData and NS.WikiPlaceData.idOf(map) or map} end
end

local function collect(m)
  local groups, origin, loading = {}, nil, false
  local chests={}
  for _,name in ipairs(order) do groups[name]={} end
  local function add(group,r,method,zone,value,link)
    local rows=groups[group]
    local key=table.concat({group,method or "",r.key or r.quest or r.spell or r.id or r.item or #rows},":")
    local row={key=key,label=r.name or r.plain or "Unknown",icon=r.icon,
      cells={method or "",zone or "",value or ""},link=link,record=r,group=group}
    rows[#rows+1]=row
    return row
  end
  local function recipe(r,used)
    local link=r.spell and {kind="recipe",id=r.spell} or r.link
    add(used and "Uses" or "Crafted",r,r.sub or r.skillName,r.spell and "Recipe" or "Ingredient",
      r.right or (r.count and "x"..r.count),link)
  end
  for _,s in ipairs(m.sections or {}) do
    loading=loading or s.loading
    local a=s.acquisition
    if a then
      for _,r in ipairs(s.rows) do
        local sale=r.how=="sell"
        local link=r.link
        if r.holder=="object" and r.id then link={kind="object",id=r.id} end
        local value
        if sale then
          value=r.price~=nil and W.money(r.price) or "Unknown"
          if (r.buyCount or 0)>1 then value=value.." / "..r.buyCount end
        else value=r.pool and "Shared" or W.pct(r.chance) or "Unknown" end
        local bucket=sale and "Vendors" or r.how=="skin" and "Skinning" or "Sources"
        local row
        if r.holder=="object" and r.location and (r.how=="open" or r.how=="object") then
          -- One object can occur in several places. Keep the cached source's
          -- default zone intact and let history identify the exact occurrence.
          local function chest(source)
            -- Opening with a spell can repeat the same chest loot entry.
            -- Coalesce missing rates but retain distinct conditions and odds.
            local key=table.concat({"chest",source.id,tostring(source.map),source.conditions or ""},":")
            local prior=chests[key]
            if prior then
              if not source.chance or source.chance==prior.record.chance then return prior end
              if not prior.record.chance then
                prior.record,prior.cells[3]=source,value
                return prior
              end
              key=key..":"..source.chance
              if chests[key] then return chests[key] end
            end
            local entry=add("Chests",source,"Chest",source.zone or "Unknown",value,link)
            entry.key=key
            chests[key]=entry
            return entry
          end
          row=chest(r)
          for map in pairs(r.location.maps or {}) do
            if map~=r.map then chest(NS.WikiItem.sourceAt(r,map)) end
          end
        elseif r.holder=="item" then
          row=add("Chests",r,"Container","Carried item",value,link)
        else
          row=add(bucket,r,r.side or r.method or r.how,r.zone,value,link)
        end
        if a.from and a.from.id==r.id and a.from.holder==r.holder and
           (not a.from.how or a.from.how==r.how) then origin=row end
      end
      for _,r in ipairs(a.also and a.also.rows or {}) do
        add("Chests",r,"Container","Carried item",r.right or "Unknown",r.link)
      end
    elseif s.gather then
      for _,r in ipairs(s.rows) do add("Gather",r,r.skill,"Nodes",r.count or "Unknown",place(r.map)) end
    elseif s.kind=="list" then
      for _,r in ipairs(s.rows) do
        if r.spell then recipe(r,r.usedFor)
        else
          local view=NS.CompendiumModel.row(s,r)
          add("Other",r,s.title,r.what or view.cells[1],r.value or view.cells[2],view.action)
        end
      end
    end
  end
  for _,g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.lines then
      loading=loading or g.lines.loading
      for _,r in ipairs(g.lines.rows or {}) do recipe(r,g.lines.slot=="used") end
    end
    for _,r in ipairs(g.entries or {}) do add("Quests",r,g.title,"",r.right,r.link) end
  end
  -- Gear's "How to get it" groups contain the ingredients, without the
  -- recipe target. Read that link from the same already requested item.
  if m.tag=="Gear" and m.titleItem and NS.WikiData then
    local facts=NS.WikiData.item(m.titleItem)
    for _,r in ipairs(facts and facts.madeBy or {}) do recipe(r,false) end
  end
  local data=NS.CompendiumItemsData
  if data and data.rolls[m.titleItem] and data.suffixes then
    for i,name in ipairs(data.suffixes) do
      local roll=data.rolls[m.titleItem][i]
      if roll then
        local words={}
        for _,stat in ipairs(NS.CompendiumItems.stats) do
          if roll[stat[1]] then words[#words+1]="+"..roll[stat[1]].." "..stat[2] end
        end
        add("Suffixes",{key=i,name=name},#words>0 and table.concat(words,", ") or "Values unknown")
      end
    end
  end
  table.sort(groups.Chests,function(a,b)
    if a.label~=b.label then return a.label<b.label end
    if a.cells[2]~=b.cells[2] then return a.cells[2]<b.cells[2] end
    return a.key<b.key
  end)
  return groups,origin,loading
end

-- Inventory type and character slot IDs differ for cloaks, robes and weapons.
local slots={{1},{2},{3},{4},{5},{6},{7},{8},{9},{10},{11,12},{13,14},{16,17},{17},{18},{15},
  {16},false,{19},{5},{16},{17},{17},false,{18},{18},false,{18}}
-- Roll keys identify database alternatives, not client hyperlink suffix IDs.
-- Compare only a chosen roll and never guess the roll on an equipped item.
local function fixedStats(lines,id,other,roll)
  local data=NS.CompendiumItemsData
  local stats=NS.CompendiumItems and NS.CompendiumItems.stats
  if not (data and stats and (data.fixed[id] or roll)) then return end
  if other and (not data.fixed[other] or (data.rolls[id] and not roll) or data.rolls[other]) then return end
  local base=data.fixed[id] or {}
  local against=other and data.fixed[other] or {}
  local first=true
  for _,stat in ipairs(stats) do
    local amount=(base[stat[1]] or 0)+(roll and roll[stat[1]] or 0)-(against[stat[1]] or 0)
    if amount~=0 then
      if first and other then lines[#lines+1]={label=roll and "Change with suffix" or "Change in fixed stats",heading=true} end
      first=false
      lines[#lines+1]={label=stat[2],value=string.format("%+d",amount),delta=other and amount}
    end
  end
end
local function tooltip(lines,id,variant,equipped)
  local tip=NS.WikiPage.itemLines(id,variant)
  if tip.retrieving or tip.gaveUp or #tip.lines==0 then
    if equipped then
      local head=NS.WikiItem.head(id)
      lines[#lines+1]={label="Equipped",value=head and head.name or "Item "..id,action={kind="item",id=id,variant=variant}}
    end
    fixedStats(lines,id)
  end
  if tip.retrieving or #tip.lines==0 then
    lines[#lines+1]={label="Loading item details..."}
    return
  end
  for i,l in ipairs(tip.lines) do
    if i>1 or tip.gaveUp or equipped then
      local label=l.left or ""
      if equipped and i==1 then
        lines[#lines+1]={label="Equipped",value=label,action={kind="item",id=id,variant=variant}}
      else lines[#lines+1]={label=label,value=l.right,lc=l.lc,rc=l.rc} end
    end
  end
end
-- The finder and item page must compare the same slots and never invent a roll.
local function equipped(item,visit)
  local head=NS.WikiItem.head(item)
  local candidates=head and slots[head.slot]
  if not candidates then return end
  local read=rawget(_G,"GetInventoryItemLink")
  local found=false
  if type(read)=="function" then
    for _,slot in ipairs(candidates) do
      local ok,link=pcall(read,"player",slot)
      local id=ok and type(link)=="string" and tonumber(link:match("item:(%d+)"))
      if id then
        found=true
        visit(id,link)
      end
    end
  end
  return found
end
function NS.CompendiumItems.against(lines,item,roll)
  equipped(item,function(id,link)
    local head=NS.WikiItem.head(id)
    local label=link:match("%[([^%]]+)%]") or (head and head.name) or "Item "..id
    lines[#lines+1]={label="Against yours",value=label,action={kind="item",id=id,variant=link}}
    fixedStats(lines,item,id,roll)
  end)
end
local function compare(lines,t,suffix)
  local data=NS.CompendiumItemsData
  local roll=suffix and data and data.rolls[t.item] and data.rolls[t.item][suffix]
  if roll then
    lines[#lines+1]={label="Preview",value=data.suffixes[suffix],heading=true}
    for _,stat in ipairs(NS.CompendiumItems.stats) do
      if roll[stat[1]] then lines[#lines+1]={label=stat[2],value="+"..roll[stat[1]]} end
    end
  end
  tooltip(lines,t.item,t.variant)
  local found=equipped(t.item,function(id,link)
    tooltip(lines,id,link,true)
    fixedStats(lines,t.item,id,roll)
  end)
  if found==false then lines[#lines+1]={label="Equipment comparison unavailable"} end
end

-- The source's first zone is not necessarily the boss's floor. Use the DB's
-- floor-specific placement and never project outdoor coordinates onto it.
local function encounter(d,r)
  local spec=d.map
  if not (spec and spec.link and spec.link.kind=="dungeon" and NS.Dungeon and NS.DB) then return end
  local key=spec.link.id
  local entry=NS.Dungeon.artEntry(key)
  local floors=entry and NS.DB.dungeonFloors(entry.id)
  for n,f in ipairs(floors and floors.floors or {}) do
    local spots=NS.DB.dungeonBossFloorSpots(entry.id,n) or {}
    for _,point in ipairs(spots) do
      local boss=point.boss
      if boss and boss.name==r.name and point.x and point.y then
        d.boss={name=r.name,spots=spots,point=point,floor=f.floor or n,
          action={kind="dungeon",id=key,variant="boss:"..boss.id}}
        local fit=NS.Dungeon.floorFit(key)
        local floorID=fit and fit.candle[n]
        local art=floorID and NS.Dungeon.artMap(entry.key,floorID,key)
        if art then
          spec.art,spec.floor=art,floorID
          spec.marks={{x=point.x,y=point.y,text=tostring(boss.order or ""),active=true}}
        else spec.art=nil end
        return
      end
    end
  end
end

-- The item owns the role and required quantity. Resolve the active quest
-- tab against the player's faction only when it is actually opened.
local function questFacts(row,env)
  local r=row.record
  local Q=NS.WikiQuest
  local q=r.quest and Q and NS.DB and NS.DB.quest and NS.DB.quest(r.quest,env.side)
  local zone=q and Q.zoneOf(q,env)
  local contact=r.turn or r.taker
  row.quest=q
  row.levelValue=tonumber(r.level or (q and q.level))
  row.level=row.levelValue==-1 and "Scales" or row.levelValue or "—"
  row.side=q and Q.sideWord(q.side) or "—"
  row.zone=(contact and contact.zone) or (zone and zone.name)
  row.place=place(r.turn and r.turn.map or (zone and zone.map))
  row.amount=tonumber(r.count)
  row.tip=table.concat({row.tip,row.zone or "",row.side,tostring(row.level),contact and contact.name or ""},"  ")
end
local function questPreview(d,row)
  local r=row.record
  local contact=r.turn or r.taker
  local spot=r.turn
  local role="Turn in"
  if not contact and row.quest and row.cells[1]~="Required for" then
    role="Starts"
    local zone=NS.WikiQuest.zoneOf(row.quest,NS.WikiQuest.env())
    local people=NS.WikiQuest.people(row.quest.starts,NS.WikiQuest.env(),zone and zone.map)
    contact=people[1]
    for _,p in ipairs(people) do if p.spot then contact=p break end end
    spot=contact and contact.spot
  end
  if not contact or not contact.name then return end
  local kind=contact.kind=="npc" and "creature" or contact.kind
  local link=contact.link
  if contact.id and kind and not (W.hidden and W.hidden(kind,contact.id)) then
    link=link or {kind=kind,id=contact.id}
  end
  d.contact={label=role.." · "..contact.name,action=link}
  d.lines[#d.lines+1]=d.contact
  if spot and spot.map and spot.x and spot.y and not (NS.Model.dungeonMaps and NS.Model.dungeonMaps()[spot.map]) then
    d.map={map=spot.map,x=spot.x,y=spot.y,label=contact.name,link=place(spot.map),
      zone=spot.zone or row.zone}
  end
end
local function preview(m,row,suffix)
  local lines={}
  -- This heading stays visible when the source links scroll out of view.
  -- The tooltip, equipment comparison and trade facts always belong to m.
  local d={title=m.title,icon=m.icon,lines=lines}
  if row then
    local r=row.record
    if row.link then
      local label="Open "..row.label
      if r.spell and row.group=="Uses" then label="Recipe · "..row.label
      elseif r.spell and row.group=="Crafted" then label="Open crafting recipe" end
      lines[#lines+1]={label=label,action=row.link}
    end
    if r.map then
      local maps=NS.WikiMap
      if maps and r.source and r.points then d.map=maps.itemNodes(r,true)
      elseif maps and r.location then d.map=maps.itemSource(r)
      else
        local x,y=NS.Model.spotOn(r.location,r.map)
        d.map={map=r.map,x=x,y=y,label=row.label}
      end
      if row.group~="Chests" then encounter(d,r) end
      lines[#lines+1]={label=r.zone or r.name,value=d.boss and ("Floor "..d.boss.floor) or r.coordinates,action=d.map and d.map.link or place(r.map)}
    end
    if row.group=="Quests" then questPreview(d,row) end
    if r.conditions then lines[#lines+1]={label=(r.conditions:gsub("^ · ",""))} end
    if r.spell and r.item then
      local head=NS.WikiItem.head(r.item)
      lines[#lines+1]={label="Item · "..(head and head.name or row.label),icon={item=r.item},
        action={kind="item",id=r.item}}
    end
  end
  d.sourceCount=#lines
  local box=m.infobox or {}
  if box.tooltip then compare(lines,box.tooltip,suffix) end
  for _,g in ipairs(box.groups or {}) do
    for _,f in ipairs(g.rows or {}) do
      lines[#lines+1]={label=f.label,value=f.value or f.copper and W.money(f.copper) or "Unknown",action=f.link}
    end
  end
  return d
end

-- One reusable body for both equipment and materials. Text, hit regions and
-- textures are pooled by role; scrolling never creates a control per record.
local S=NS.Skin
local gold,white,dim,blue={1,.84,.49},{.96,.89,.76},{.74,.63,.50},{.39,.70,1}
local bg,panel,alt,lit,edge={.065,.054,.05},{.127,.103,.086},{.094,.084,.078},{.255,.193,.126},{.265,.215,.15}
local min,max,floor=math.min,math.max,math.floor
local tabIcons={Skinning="INV_Misc_Pelt_Wolf_01",Sources="Ability_Hunter_BeastCall",Chests="INV_Box_01",
  Vendors="INV_Misc_Coin_01",Gather="Trade_Herbalism",Crafted="Trade_BlackSmithing",Other="INV_Box_01"}
local function put(f,parent,x,y,w,h)
  S.call(f,"ClearAllPoints")
  S.call(f,"SetPoint","TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  S.call(f,"SetSize",max(1,floor(w)),max(1,floor(h)))
  S.call(f,"Show")
end
local function cell(parent)
  local b=CreateFrame("Button",nil,parent)
  b.base=S.rect(b,bg)
  b.base:SetAllPoints(b)
  b.highlight=S.rect(b,gold,"HIGHLIGHT",0,.13)
  b.highlight:SetAllPoints(b)
  b.text=S.text(b,"line")
  b.pic=b:CreateTexture(nil,"ARTWORK")
  b:SetScript("OnClick",function()
    S.tipHide()
    if rawget(b,"target") then NS.Redesign.activate(b.target) end
  end)
  b:SetScript("OnEnter",function()
    if rawget(b,"item") and NS.QuestSheet and NS.QuestSheet.itemTip and NS.QuestSheet.itemTip(b,b.item,nil,rawget(b,"variant")) then return end
    if rawget(b,"tip") then S.tipShow(b,{b.tip}) end
  end)
  b:SetScript("OnLeave",function() S.tipHide() end)
  return b
end
local function pool(host)
  local ui=rawget(host,"itemUI")
  if not ui then
    ui={buttons={},bars={},map=CreateFrame("Frame",nil,host)}
    host.itemUI=ui
    local e=CreateFrame("EditBox",nil,host)
    ui.edit=e
    S.font(e,"input")
    e:SetAutoFocus(false)
    e:SetScript("OnTextChanged",function(_,user)
      if user and not ui.setting then ui.view.filter.change(e:GetText()) end
    end)
    e:SetScript("OnEscapePressed",function() e:ClearFocus() end)
    e:SetScript("OnArrowPressed",function(_,key) ui.view.onKey(key) end)
    e:SetScript("OnEnterPressed",function() e:ClearFocus() ui.view.onKey("ENTER") end)
    host:EnableMouseWheel(true)
    host:SetScript("OnMouseWheel",function(_,delta) ui.view.scrollBy(-delta*3) end)
  end
  return ui
end
local function draw(host,w,h,v,ctx)
  local ui=pool(host)
  ui.view=v
  local state,detail,small=ctx.state,v.detail,w<1100
  local left=small and 260 or 320
  local x=left+10
  local width=w-x
  local bcount,rcount=0,0
  local function bar(x1,y,bw,bh,colour)
    rcount=rcount+1
    local f=ui.bars[rcount]
    if not f then f=S.rect(host,colour) ui.bars[rcount]=f else S.fill(f,colour) end
    put(f,host,x1,y,bw,bh)
  end
  local function box(x1,y,bw,bh)
    bar(x1,y,bw,bh,edge)
    bar(x1+1,y+1,bw-2,bh-2,panel)
  end
  local function label(x1,y,bw,bh,value,ink,target,role,back,pic,tip,item,variant,picSize)
    bcount=bcount+1
    local b=ui.buttons[bcount]
    if not b then b=cell(host) ui.buttons[bcount]=b end
    local fs=b.text
    fs:SetJustifyH("LEFT")
    local text=tostring(value or "")
    b.target,b.item,b.tip,b.variant=target,item,tip,variant
    b:SetScript("OnMouseWheel",function(_,delta) v.scrollBy(-delta*3) end)
    b:EnableMouseWheel(true)
    fs:SetWordWrap(false)
    if rawget(b,"meter") then b.meter:Hide() end
    S.call(b,"EnableMouse",true)
    S.call(b.highlight,target and "Show" or "Hide")
    if back then S.fill(b.base,back) b.base:Show() else b.base:Hide() end
    put(b,host,x1,y,bw,bh)
    S.font(fs,role or "line")
    S.ink(fs,ink or white)
    local start=4
    if pic then
      local sz=min(bh-2,bw-2,picSize or bh)
      b.pic:SetTexture(pic)
      b.pic:SetTexCoord(.07,.93,.07,.93)
      put(b.pic,b,1,floor((bh-sz)/2),sz,sz)
      start=sz+5
    else b.pic:Hide() end
    local room=bw-start-3
    if room<4 then fs:Hide() return b end
    put(fs,b,start,0,room,bh)
    fs:SetText(text)
    if S.textWidth(fs,role)>room and not text:find("|",1,true) then
      b.tip=tip or text
      local shortened=text
      repeat
        local prior=#shortened
        shortened=shortened:gsub("[\1-\127\194-\244][\128-\191]*$","")
        if #shortened==prior then shortened="" end
        fs:SetText(shortened.."...")
      until #shortened<1 or S.textWidth(fs,role)<=room
    end
    return b
  end
  local function finish()
    for i=bcount+1,#ui.buttons do
      local b=ui.buttons[i]
      b.target,b.tip,b.item=nil,nil,nil
      b:SetScript("OnMouseWheel",nil)
      b:Hide()
    end
    for i=rcount+1,#ui.bars do ui.bars[i]:Hide() end
  end
  local row=v.selected
  local r=row and row.record
  local single=v.gear and #v.tabs==1 and #v.rows==1 and detail.boss and v.filter.value==""
  local cardH=v.gear and min(h,small and 396 or 480) or (small and 158 or 175)
  if v.gear and not single and (detail.map or v.category=="Chests") then cardH=min(cardH,floor(h*.55)) end
  box(0,0,left,cardH)
  local size=small and 51 or 56
  local color=NS.WikiPage.qualityInk(ctx.model.quality) or white
  local item=NS.WikiItem.record(ctx.id)
  local tex=item and item.icon or (NS.WikiPage.icon(v.icon) or {}).file
  bar(9,9,size+2,size+2,color)
  local itemTip=ctx.model.infobox and ctx.model.infobox.tooltip
  local variant=itemTip and itemTip.variant
  label(10,10,size,size,"",nil,nil,nil,bg,tex,v.title,ctx.id,variant)
  local title=label(16+size,8,left-size-21,size+2,v.title,color,nil,"zone",nil,nil,v.title,ctx.id,variant)
  title.text:SetWordWrap(true)
  title.text:SetText(v.title)

  local facts={}
  local values={}
  for i=detail.sourceCount+1,#detail.lines do
    local l=detail.lines[i]
    values[l.label]=l
    if v.gear or l.action then facts[#facts+1]=l end
  end
  if not v.gear then
    local kind=values.Kind and values.Kind.value or ctx.model.tag
    local a,b=tostring(kind or "Item"):match("^([^,]+),?%s*(.*)")
    table.insert(facts,1,{label=a,value=b})
    for _,key in ipairs({"Item level","Stacks to","Vendor sell","Level","Class","Binds"}) do
      local l=values[key]
      if l and l.value~="any" and l.value~="no" and l.value~="Unknown" then facts[#facts+1]=l end
    end
    if #facts==1 then facts[#facts+1]={label=ctx.model.lead or "Item data unavailable"} end
  end
  local fh=small and 18 or 20
  local fy=size+17
  local visible=floor((cardH-fy-4)/fh)
  local offset=min(max(0,#facts-visible),state.factOffset or 0)
  local function factWheel(_,delta)
    state.factOffset=max(0,min(#facts-visible,offset-delta*3))
    ctx.refresh()
  end
  for i=1,min(#facts,visible) do
    local l=facts[i+offset]
    local y=fy+(i-1)*fh
    local ink=l.action and blue or l.heading and gold or white
    local valueInk=l.rc or (l.delta and (l.delta>0 and {.35,1,.45} or {1,.35,.28})) or ink
    local target=l.action
    local related=type(target)=="table" and target.kind=="item" and target
    local split=l.value and floor(left*.46) or left-7
    local tip=l.label..(l.value and "  "..l.value or "")
    local first=label(6,y,split-6,fh,l.label,l.lc or (l.value and dim or ink),target,nil,nil,nil,tip,related and related.id,related and related.variant)
    first:EnableMouseWheel(true)
    first:SetScript("OnMouseWheel",factWheel)
    if l.value then
      local last=label(split,y,left-split-6,fh,l.value,valueInk,target,nil,nil,nil,tip,related and related.id,related and related.variant)
      last:EnableMouseWheel(true)
      last:SetScript("OnMouseWheel",factWheel)
    end
  end
  if #facts>visible then bar(left-5,fy+offset*fh*visible/#facts,2,max(3,fh*visible*visible/#facts),gold) end
  ui.map:Hide()
  local function positionMap(mx,my,mw,mh)
    local spec=detail.map
    if not spec or mh<45 then return end
    put(ui.map,host,mx,my,mw,mh)
    if NS.WikiMap.thumb(ui.map,spec) then return end
    ui.map:Hide()
    local marks=detail.boss and detail.boss.spots or spec.marks or {}
    if #marks==0 then
      label(mx,my,mw,30,"No recorded position",dim)
      return
    end
    -- When map tiles are unavailable, plot only recorded normalized points.
    bar(mx,my,mw,mh,bg)
    label(mx+4,my,mw-8,21,detail.boss and "Encounter positions" or "Recorded positions",dim)
    my,mh=my+23,mh-26
    for i=1,4 do
      bar(mx+mw*i/5,my,1,mh,edge)
      bar(mx,my+mh*i/5,mw,1,edge)
    end
    for i,point in ipairs(marks) do
      if point.x and point.y and i<=200 then
        local picked=detail.boss and point==detail.boss.point
        local sz=picked and 15 or 6
        local px=mx+point.x*(mw-sz)
        local py=my+point.y*(mh-sz)
        bar(px,py,sz,sz,picked and gold or white)
        bar(px+1,py+1,sz-2,sz-2,{.75,.25,.15})
        if picked then
          label(max(mx,min(px+17,mx+mw-190)),max(my,py-5),min(186,mw),23,r.name,gold,row.action,"body",bg)
        elseif point.boss and point.boss.id then
          label(px-5,py-6,22,19,point.boss.order,white,
            {kind="dungeon",id=spec.link.id,variant="boss:"..point.boss.id},"line",lit,nil,point.boss.name)
        end
      end
    end
  end
  if single then
    ui.edit:Hide()
    local boss=detail.boss
    box(x,0,width,h)
    bar(x+1,1,width-2,62,{.085,.124,.175})
    label(x+10,4,width-160,22,"Dungeon boss"..(r.minLevel and " · Level "..r.minLevel or ""),dim)
    label(x+10,23,width*.38,33,r.name,gold,row.action,"zone")
    label(x+10+width*.38,23,width*.40-15,33,r.zone.." · Floor "..boss.floor.." ›",blue,boss.action,"body")
    label(w-106,5,100,22,"Drop chance",dim)
    label(w-106,26,100,27,row.cells[3],white,nil,"body")
    positionMap(x+2,65,width-4,h-67)
    finish()
    return
  end
  if row then
    local y=cardH+9
    local available=min(h-y,small and 360 or 418)
    if available>65 then
      box(0,y,left,available)
      label(6,y+4,detail.map and 86 or left-12,26,detail.map and "Where" or row.group,gold,nil,"name")
      if detail.map then
        label(92,y+4,left-98,26,r.zone or detail.map.zone or r.name,blue,detail.map.link)
        positionMap(7,y+32,left-14,available-69)
        if detail.contact then
          label(5,y+available-34,left-10,30,detail.contact.label,detail.contact.action and blue or white,detail.contact.action,"body")
        else
          label(5,y+available-34,left-76,30,row.label,white,row.action,"body")
        end
        local count=row.spawns and (row.spawns..(row.spawns==1 and " spawn" or " spawns"))
        if not detail.contact then label(left-75,y+available-34,70,30,count or r.coordinates or "",dim,nil,"line",nil,nil,r.coordinates) end
      else
        for i=1,detail.sourceCount do
          local l=detail.lines[i]
          if i*23+32<=available then label(6,y+6+i*23,left-12,22,l.label,l.action and blue or white,l.action,"body") end
        end
        if 55+detail.sourceCount*23<=available then
          label(6,y+32+detail.sourceCount*23,left-12,23,table.concat(row.cells,"  "),dim)
        end
      end
    end
  end
  -- A single source needs one heading. Reserve the two group labels for
  -- materials that actually have both acquisition and usage methods.
  local tabs=#v.tabs>1 and v.tabs or {}
  local tabW=min(165,floor(width/max(1,#tabs)))
  local mixed=false
  for _,t in ipairs(tabs) do
    if t.label=="Uses" or t.label=="Quests" then mixed=true end
  end
  mixed=mixed and not v.gear and tabs[1].label~="Uses" and tabs[1].label~="Quests"
  local tabY=mixed and 18 or 0
  local used=false
  for i,t in ipairs(tabs) do
    local tx=x+(i-1)*tabW
    local extra=t.label=="Uses" or t.label=="Quests" or t.label=="Suffixes"
    if mixed and (i==1 or (extra and not used)) then
      label(tx,0,extra and min(width,tabW) or min(width,max(tabW,125)),18,extra and "USED IN" or "OBTAINED FROM",dim)
    end
    used=used or extra
    local word=t.label=="Uses" and "Crafts" or t.label
    local icon=tabW>=104 and tabIcons[t.label] and "Interface\\Icons\\"..tabIcons[t.label]
    label(tx,tabY,tabW-2,26,word.." "..t.count,t.active and gold or dim,t.action,"line",t.active and panel or bg,icon,nil,nil,nil,16)
    if t.active then bar(tx+3,tabY+26,tabW-8,2,gold) end
  end
  local top=#tabs>0 and tabY+35 or 0
  box(x,top,width,h-top)
  local cols=v.columns
  local sources=v.category=="Skinning" or v.category=="Sources"
  local heading=({Skinning="Monsters",Uses="Crafts",Gather="Gathering",Chests="Chests and containers"})[v.category] or v.category or "How to get"
  label(x+7,top+5,width-185,27,heading.."  "..#v.rows,gold,nil,"name")
  bar(w-179,top+5,168,26,bg)
  put(ui.edit,host,w-173,top+5,157,26)
  if ui.edit:GetText()~=v.filter.value then
    ui.setting=true
    ui.edit:SetText(v.filter.value)
    ui.setting=false
  end
  if v.filter.value=="" then
    local hint=label(w-177,top+5,158,26,"Filter list",dim)
    hint:EnableMouse(false)
  end
  local rw=width-20
  local linesH=h-top-63
  local rh=small and 19 or 21
  local cap=max(1,floor(linesH/rh))
  local first=min(state.first or 1,max(1,#v.rows-cap+1))
  v.first,v.capacity=first,cap
  local widths=sources and {54,rw-54-155-56-103,155,56,103} or
    {floor(rw*.43),floor(rw*.28),floor(rw*.14),floor(rw*.15)}
  local headers=sources and {"Level","Source","Place","Spawns","Chance"} or {cols[1].label,cols[2].label,cols[3].label,cols[4].label}
  local chests=v.category=="Chests"
  if chests then
    widths={rw-74-158-76-95-55,74,158,76,95,55}
    headers={"Container","Type","Place","Spawns","Chance",""}
  end
  if v.category=="Suffixes" then widths={floor(rw*.35),floor(rw*.65)} headers={"Suffix","Stats"} end
  local quests=v.category=="Quests"
  if quests then
    local placeW=small and 122 or 188
    widths={55,rw-placeW-55-66-79-128,placeW,79,128,66}
    headers={"Level","Quest","Place","Side","Role","Needs"}
    if not small then widths[2]=widths[2]-72 widths[7]=72 headers[7]="Base XP" end
  end
  if v.category=="Vendors" then
    widths={rw-142-80-71-109,80,142,71,109}
    headers={"Vendor","Side","Place","Stock","Price"}
  end
  local ox=x+8
  for j,bw in ipairs(widths) do
    local header=headers[j]
    local suffix=state.sort==header and (state.reverse and " -" or " +") or ""
    local head=label(ox,top+36,bw,21,header..suffix,state.sort==header and gold or dim,header~="" and function() v.sortBy(header) end,"line",bg)
    if j==#widths and v.category~="Suffixes" then head.text:SetJustifyH("RIGHT") end
    ox=ox+bw
  end
  if #v.rows==0 then label(x+8,top+63,rw,30,v.empty,dim,nil,"body") end
  for i=first,min(#v.rows,first+cap-1) do
    local a=v.rows[i]
    local entry=a.record
    local y=top+57+(i-first)*rh
    local colour=a.selected and lit or i%2==1 and alt or bg
    local values=sources and {a.level,a.label,a.cells[2],a.spawns or "—",a.cells[3]} or
      {a.label,a.cells[1],a.cells[2],a.cells[3]}
    if chests then values={a.label,a.cells[1],a.cells[2],a.spawns or "—",a.cells[3],a.link and "Open" or ""} end
    if v.category=="Vendors" then values={a.label,entry.side or "—",a.cells[2],a.stock or (a.limited and "Limited" or "—"),a.cells[3]} end
    if quests then values={a.level,a.label,a.zone or "—",a.side,a.cells[1],a.amount or "—",a.quest and a.quest.xp or "—"} end
    local xx=x+8
    for j,bw in ipairs(widths) do
      local name=j==((sources or quests) and 2 or 1)
      local destination=name and not chests and a.action or nil
      if chests and j==6 and a.link then destination=a.action end
      if quests and j==3 and a.place then
        destination=function() state.key=a.key return ctx.activate(a.place) end
      elseif j==3 and entry.map then
        destination=function()
          state.key=a.key
          local instance=entry.location and entry.location.instances and entry.location.instances[entry.map]
          return ctx.activate(instance and {kind="dungeon",id=instance} or place(entry.map))
        end
      end
      local tint=name and white or (destination and blue or dim)
      local texture
      if name and chests and entry.holder=="object" then
        texture="Interface\\Icons\\INV_Box_01"
      elseif name and entry.item and not entry.holder then
        local rec=NS.WikiItem.record(entry.item)
        texture=rec and rec.icon
      end
      local rankW=name and a.rank and (a.rank=="Rare elite" and 70 or 45) or 0
      local b=label(xx,y,bw-rankW,rh,values[j],tint,destination or a.select,"line",colour,texture,a.tip,texture and not entry.holder and entry.item)
      if j==#widths and v.category~="Suffixes" then b.text:SetJustifyH("RIGHT") end
      if rankW>0 then label(xx+bw-rankW,y,rankW,rh,a.rank,dim,a.select,"line",colour,nil,a.tip) end
      if sources and j==5 and entry.chance then
        b.meter=rawget(b,"meter") or S.rect(b,gold,"ARTWORK")
        put(b.meter,b,4,floor(rh/2)-1,max(1,26*min(1,entry.chance/100)),3)
      end
      xx=xx+bw
    end
    if a.selected then bar(x+5,y,3,rh,gold) end
  end
  if #v.rows>cap then bar(w-8,top+57+(first-1)*linesH/#v.rows,4,linesH*cap/#v.rows,gold) end
  finish()
end

-- Avoid decoding hundreds of NPC headers again on every list scroll. An
-- acquisition record lives as long as its owning data job.
local ranks=setmetatable({},{__mode="k"})
NS.Redesign.register("ItemDetail",function(ctx)
  local m,state=ctx.model,ctx.state
  local groups,origin,loading=collect(m)
  local tabs,rows={},{}
  local active=state.category or (origin and origin.group)
  if active and #groups[active]==0 and not loading then active=nil end
  local function selectGroup(name)
    state.category,state.query,state.key,state.scroll=name,"",nil,0
    state.first,state.sort,state.reverse,state.factOffset=1,nil,nil,0
    ctx.refresh()
  end
  for _,name in ipairs(order) do
    if #groups[name]>0 then
      active=active or name
      tabs[#tabs+1]={label=name,active=active==name,count=#groups[name],action=function() selectGroup(name) end}
    end
  end
  local query=(state.query or ""):lower():match("^%s*(.-)%s*$")
  local terms={}
  for term in query:gmatch("%S+") do terms[#terms+1]=term end
  local function matches(row)
    if #terms==0 then return true end
    local text=(row.tip.." "..tostring(row.level).." "..tostring(row.record.id or row.record.item or "")):lower()
    for _,term in ipairs(terms) do if not text:find(term,1,true) then return false end end
    return true
  end
  local selected
  local key=state.key or (origin and origin.key)
  local env=active=="Quests" and NS.WikiQuest and NS.WikiQuest.env() or {}
  for _,row in ipairs(groups[active] or {}) do
    local r=row.record
    if active=="Vendors" and r.conditions then
      row.stock=tonumber(r.conditions:match("Stock (%d+)"))
      row.limited=r.conditions:find("Limited stock",1,true)
    end
    row.level=r.minLevel and W.levels(r.minLevel,r.maxLevel) or "—"
    local points=r.location and r.location.spawns and r.location.spawns[r.map]
    row.spawns=points and #points
    row.tip=row.label.."  "..table.concat(row.cells,"  ")..(r.conditions or "")
    if (active=="Skinning" or active=="Sources") and r.holder=="creature"
      and NS.WikiData and NS.WikiData.npcHead and NS.WikiCreature then
      if ranks[r]==nil then
        local rank=NS.WikiData.npcHead(r.id)[5]
        ranks[r]=NS.WikiCreature.RANK_WORD[rank] or false
      end
      row.rank=ranks[r]
      if row.rank then row.tip=row.tip.."  "..row.rank end
    end
    if active=="Quests" then questFacts(row,env) end
    if matches(row) then
      rows[#rows+1]=row
      if row.key==key then selected=row end
      row.select=function()
        state.category,state.key=active,row.key
        if active=="Suffixes" then state.itemSuffix,state.factOffset=r.key,0 end
        ctx.refresh()
      end
      row.action=function()
        state.category,state.key=active,row.key
        if active=="Suffixes" then
          if state.itemSuffix==r.key then state.itemSuffix=nil else state.itemSuffix=r.key end
          state.factOffset=0
        end
        if row.link then return ctx.activate(row.link) end
        ctx.refresh()
      end
    end
  end
  local function sortValue(row)
    local r,k=row.record,state.sort
    if k=="Level" then return row.levelValue or r.minLevel or -1 end
    if k=="Needs" then return row.amount or -1 end
    if k=="Base XP" then return row.quest and row.quest.xp or -1 end
    if k=="Place" and active=="Quests" then return row.zone or "" end
    if k=="Spawns" then return row.spawns or -1 end
    if k=="Chance" then return r.chance or tonumber(tostring(r.right):match("^([^%%]+)%%$")) or -1 end
    if k=="Type" and active=="Chests" then return row.cells[1] end
    if k=="Price" then return r.price or -1 end
    if k=="Stock" then return row.stock or (row.limited and 0 or -1) end
    if k=="Side" then return row.side or r.side or "" end
    if k=="Amount" then return r.count or -1 end
    if k=="Place" or k=="Type" or k=="Place / type" then return row.cells[2] end
    if k=="Method" or k=="Profession" or k=="Role" or k=="Stats" then return row.cells[1] end
    return row.label
  end
  if active=="Skinning" and not state.sort then
    table.sort(rows,function(a,b)
      local av,bv=a.record.chance or -1,b.record.chance or -1
      if av~=bv then return av>bv end
      if (a.spawns or 0)~=(b.spawns or 0) then return (a.spawns or 0)>(b.spawns or 0) end
      if a.label~=b.label then return a.label<b.label end
      return a.key<b.key
    end)
  elseif state.sort then
    table.sort(rows,function(a,b)
      local x,y=sortValue(a),sortValue(b)
      if x==y then return a.key<b.key end
      if state.reverse then return x>y end
      return x<y
    end)
  end
  selected=selected or rows[1]
  if active=="Suffixes" then
    for _,row in ipairs(rows) do
      if row.record.key==state.itemSuffix then selected=row break end
    end
  end
  if selected then selected.selected=active~="Suffixes" or selected.record.key==state.itemSuffix end
  local recipe=active=="Uses" or active=="Crafted"
  local price=active=="Vendors" and "Price" or (active=="Sources" or active=="Skinning" or active=="Chests") and "Chance"
    or active=="Quests" and "Details" or "Amount"
  local columns={{label=(active or "Sources").." ("..#rows..")",width=2.4},{label="Method",width=1.3},
    {label="Place / type",width=1.65},{label=price,width=1.15}}
  if recipe then
    columns[1].width=3.1
    columns[2]={label="Profession",width=1.8}
    columns[3]={label="Type",width=1}
    columns[4].width=.8
  elseif active=="Quests" then
    columns[1].width=3
    columns[2]={label="Role",width=1.9}
    columns[3]={label="",width=.1}
  end
  local v={title=m.title,subtitle=m.sub or m.lead,icon=m.icon,tabs=tabs,rows=rows,detail=preview(m,selected,state.itemSuffix),
    category=active,selected=selected,gear=m.tag=="Gear",
    columns=columns,
    filter={value=state.query or "",placeholder="Filter list",change=function(value)
      state.query,state.scroll,state.first=value,0,1
      ctx.refresh()
    end},
    empty=(loading and "Loading sources...") or (query~="" and "No matching rows.") or m.lead or "No known sources."}
  function v.sortBy(field)
    state.reverse=state.sort==field and not state.reverse or state.sort~=field and field=="Chance"
    state.sort,state.first=field,1
    ctx.refresh()
  end
  function v.scrollBy(amount)
    state.first=max(1,min(#rows-(v.capacity or 1)+1,(v.first or 1)+amount))
    ctx.refresh()
  end
  function v.onKey(key)
    if key=="ENTER" and selected then return selected.action() end
    if key~="UP" and key~="DOWN" then return end
    local at=1
    for i,a in ipairs(rows) do if a.selected then at=i break end end
    at=max(1,min(#rows,at+(key=="UP" and -1 or 1)))
    if rows[at] then
      state.first=max(1,at-(v.capacity or 1)+1,min(at,v.first or 1))
      rows[at].select()
    end
  end
  v.ownHeader,v.customKey=true,"ItemDetail"
  v.custom=function(host,w,h) draw(host,w,h,v,ctx) end
  return v
end)
