-- Item visits reuse WikiItem's incremental acquisition, quest and recipe projections.
-- Only the row key and filters live in history. Never pin a cached record there.
local NS = KoboldsCandleNS
local W = NS.Wiki
local Actions = NS.CompendiumItemActions
local order = {"Skinning","Sources","Chests","Vendors","Gather","Crafted","Other","Uses","Quests","Set","Bonuses","Suffixes"}
local function place(map)
  if map then return {kind="place",id=NS.WikiPlaceData and NS.WikiPlaceData.idOf(map) or map} end
end
local function linkedItem(target)
  if type(target)=="table" and target.kind=="item" then return target.id,target.variant end
end
local function previewNote(name,variant)
  if not name then return end
  return "Preview "..name..". "..(variant and "Chat uses the original item link." or "Chat links the base item.")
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
    row.item,row.itemVariant=linkedItem(link)
    -- On reverse acquisition rows r.item is the product, not the holder.
    if not row.item then
      if r.holder=="item" then row.item=r.id
      elseif not r.holder and (r.spell or group=="Other") then row.item=r.item end
    end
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
      for _,r in ipairs(s.rows) do
        add("Gather",r,r.skill,"Nodes",r.count or "Unknown",place(r.map)).gather=s.gather
      end
    elseif s.columns and s.columns==NS.WikiItem.SET_COLUMNS and s.rows and s.rows[1] then
      local member=s.rows[1]
      local data=NS.CompendiumItemsData
      local side=(NS.env() or {}).side
      groups.Set.title=s.title..(member.rewardPath and " · "..member.rewardPath or "")
      for _,r in ipairs(s.rows) do
        local proof=data and data.upgrades and data.upgrades[r.item]
        local gate=proof and proof[side] and proof[side].gate
        local req=(r.reqLevel or 0)>0 and r.reqLevel or gate and (gate.."*") or "—"
        if gate then groups.Set.gate=gate end
        add("Set",r,r.slotName,req,r.itemLevel or "—",s.link(r))
      end
      for _,bonus in ipairs(data and data.bonuses and data.bonuses[member.setId] or {}) do
        local threshold,spell,label=unpack(bonus)
        -- Passive set effects rarely have a class ability page.
        local link=NS.WikiClassData.ability(spell) and {kind="spell",id=spell}
        add("Bonuses",{key=spell,name=label,threshold=threshold},threshold.." pieces",nil,nil,link)
      end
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
  -- A bundled quest reward isn't a direct quest-to-item join. Resolve it
  -- against the active faction and avoid duplicating direct reward rows.
  local data=NS.CompendiumItemsData
  local path=data and data.upgrades and data.upgrades[m.titleItem]
  local upgrade=path and NS.CompendiumSources and NS.CompendiumSources.upgrade(m.titleItem)
  if upgrade then
    add("Quests",{quest=upgrade.id,name=upgrade.name,level=upgrade.level,
      lines={"Level "..upgrade.minLevel.." quest",upgrade.upgrade.direct and "Direct reward" or NS.WikiItem.name(upgrade.bundle)}},
      "Upgrade",upgrade.zoneName,nil,{kind="quest",id=upgrade.id})
  end
  for _,g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.lines then
      loading=loading or g.lines.loading
      for _,r in ipairs(g.lines.rows or {}) do recipe(r,g.lines.slot=="used") end
    end
    for _,r in ipairs(g.entries or {}) do
      local replacement=path and ((path.A and r.quest==path.A.quest) or (path.H and r.quest==path.H.quest))
      if not replacement then add("Quests",r,g.title,"",r.right,r.link) end
    end
  end
  -- Gear's "How to get it" groups contain the ingredients, without the
  -- recipe target. Read that link from the same already requested item.
  if m.tag=="Gear" and m.titleItem and NS.WikiData then
    local facts=NS.WikiData.item(m.titleItem)
    for _,r in ipairs(facts and facts.madeBy or {}) do recipe(r,false) end
  end
  if data and data.rolls[m.titleItem] and data.suffixes then
    for i,name in ipairs(data.suffixes) do
      local roll=data.rolls[m.titleItem][i]
      if roll then
        local words={}
        for _,stat in ipairs(NS.CompendiumItems.stats) do
          if roll[stat[1]] then words[#words+1]=string.format("%+d ",roll[stat[1]])..stat[2] end
        end
        local row=add("Suffixes",{key=i,name=name},#words>0 and table.concat(words,", ") or "Values unknown")
        row.item,row.itemNote=m.titleItem,previewNote(name)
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
NS.CompendiumItems.slots=slots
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
local function tooltip(detail,id,variant,equipped,previewed)
  local lines=detail.lines
  local tip=NS.WikiPage.itemLines(id,variant,detail.itemTips)
  if tip.retrieving or tip.gaveUp or #tip.lines==0 then
    if equipped then
      local head=NS.WikiItem.head(id)
      lines[#lines+1]={label="Equipped",value=head and head.name or "Item "..id,action={kind="item",id=id,variant=variant}}
    end
    if not previewed then fixedStats(lines,id) end
  elseif previewed and #tip.lines>1 then
    lines[#lines+1]={label=variant and "Original item tooltip" or "Base item tooltip",heading=true}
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
    lines[#lines+1]={label="Against yours",value=label,item=id,itemVariant=link,action={kind="item",id=id,variant=link}}
    fixedStats(lines,item,id,roll)
  end)
end
local function compare(detail,t,suffix)
  local lines=detail.lines
  detail.itemTips={}
  local data=NS.CompendiumItemsData
  local roll=suffix and data and data.rolls[t.item] and data.rolls[t.item][suffix]
  if roll then
    lines[#lines+1]={label="Preview totals",value=data.suffixes[suffix],heading=true}
    fixedStats(lines,t.item,nil,roll)
    if not next(roll) then lines[#lines+1]={label="Suffix values unknown"} end
  end
  tooltip(detail,t.item,t.variant,false,roll)
  local found=equipped(t.item,function(id,link)
    local first=#lines+1
    tooltip(detail,id,link,true)
    for i=first,#lines do lines[i].item,lines[i].itemVariant=id,link end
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
  row.tip=table.concat({row.tip,row.zone or "",row.side,tostring(row.level),contact and contact.name or "",
    table.concat(r.lines or {},"  ")},"  ")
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
-- Auction readers can cross addon boundaries. Resolve the optional unit
-- quote once for a built fact row, never once per wheel tick.
local quotes=setmetatable({},{__mode="k"})
local function factValue(f)
  if f.auction and NS.Game and NS.Game.auctionPrice then
    if quotes[f]==nil then
      local ok,amount=pcall(NS.Game.auctionPrice,f.auction)
      quotes[f]=ok and type(amount)=="number" and amount>0 and W.money(amount) or false
    end
    if quotes[f] then return quotes[f] end
  end
  return f.value or f.copper and W.money(f.copper) or "Unknown"
end
local function preview(m,row,suffix,choice,turn)
  local lines={}
  -- This heading stays visible when the source links scroll out of view.
  -- The tooltip, equipment comparison and trade facts always belong to m.
  local box=m.infobox or {}
  local t=box.tooltip
  local d={title=m.title,icon=m.icon,lines=lines,item=m.titleItem or (t and t.item),
    itemVariant=t and t.variant}
  if row then
    local r=row.record
    if row.group=="Set" and r.cur then
      lines[#lines+1]={label="Current piece",item=r.item}
    elseif row.link then
      local label="Open "..row.label
      if r.spell and row.group=="Uses" then label="Recipe · "..row.label
      elseif r.spell and row.group=="Crafted" then label="Open crafting recipe" end
      lines[#lines+1]={label=label,action=row.link,item=row.item,itemVariant=row.itemVariant}
    end
    if r.map then
      local maps=NS.WikiMap
      if maps and row.gather then
        d.nodeInk=NS.HubPicks.INK[row.gather.kind]
        d.map=maps.itemNodes(r,row.nodesOn,choice,d.nodeInk)
      elseif maps and r.location then d.map=maps.itemSource(r,choice)
      else
        local x,y=NS.Model.spotOn(r.location,r.map)
        d.map={map=r.map,x=x,y=y,label=row.label}
      end
      if row.group~="Chests" and not row.gather then
        local spec=d.map
        local manual=choice and choice.key==r.key and choice.map==r.map and spec and spec.options
        local floor,art=spec and spec.floor,spec and spec.art
        encounter(d,r)
        if manual and d.boss and floor~=spec.floor then
          spec.floor,spec.art,spec.marks=floor,art,{}
          d.otherFloor=true
        end
      end
      lines[#lines+1]={label=r.zone or r.name,value=d.boss and ("Floor "..d.boss.floor) or r.coordinates,action=d.map and d.map.link or place(r.map)}
    end
    if row.group=="Quests" then
      questPreview(d,row)
      for _,text in ipairs(r.lines or {}) do lines[#lines+1]={label=text} end
    end
    if r.conditions then lines[#lines+1]={label=(r.conditions:gsub("^ · ",""))} end
    if r.spell and r.item then
      local head=NS.WikiItem.head(r.item)
      lines[#lines+1]={label="Item · "..(head and head.name or row.label),icon={item=r.item},item=r.item,
        action={kind="item",id=r.item}}
    end
  end
  -- A pinned hand-in shares the selected source map only in its own
  -- outdoor zone. Never carry a spawn cloud over to a different map.
  if turn and row and (row.gather or row.record.location) then
    d.turn=turn
    if not d.map or d.map.map~=turn.map then
      d.map={map=turn.map,zone="m"..turn.map,label=turn.zone,link=place(turn.map),marks={}}
      d.boss=nil
    else d.withSource=true end
    d.map.x,d.map.y=turn.x,turn.y
    d.map.spotInk,d.map.spotEdge=NS.Skin.MIDNIGHT.pgLink,NS.Skin.C.wkWell
  end
  d.sourceCount=#lines
  if t then
    compare(d,t,suffix)
    local data=NS.CompendiumItemsData
    if suffix and data and data.rolls[t.item] and data.rolls[t.item][suffix] then
      d.suffix=data.suffixes[suffix]
      d.itemNote=previewNote(d.suffix,t.variant)
    end
  end
  for _,g in ipairs(box.groups or {}) do
    for _,f in ipairs(g.rows or {}) do
      lines[#lines+1]={label=f.label,value=factValue(f),action=f.link}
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
  Actions.wire(b,function()
    Actions.leave(b)
    S.tipHide()
    if rawget(b,"target") then NS.Redesign.activate(b.target) end
  end)
  b:SetScript("OnEnter",function()
    if Actions.enter(b) then return end
    if rawget(b,"tip") then S.tipShow(b,{b.tip}) end
  end)
  b:SetScript("OnLeave",function() if not Actions.leave(b) then S.tipHide() end end)
  b:SetScript("OnHide",function() Actions.leave(b) end)
  return b
end
local function pool(host)
  local ui=rawget(host,"itemUI")
  if not ui then
    ui={buttons={},bars={},map=CreateFrame("Frame",nil,host)}
    host.itemUI=ui
    host:SetScript("OnHide",function()
      if ui.edit then ui.edit:ClearFocus() end
      for _,b in ipairs(ui.buttons) do
        Actions.bind(b,nil)
        b.target,b.item,b.variant,b.tip=nil,nil,nil,nil
      end
    end)
    local e=CreateFrame("EditBox",nil,host)
    ui.edit=e
    S.font(e,"input")
    e:SetAutoFocus(false)
    e:SetScript("OnTextChanged",function(_,user)
      if user and not ui.setting then ui.view.filter.change(e:GetText()) end
    end)
    e:SetScript("OnEscapePressed",function() e:ClearFocus() end)
    e:SetScript("OnArrowPressed",function(_,key) ui.view.onKey(key) end)
    e:SetScript("OnKeyDown",function(_,key)
      if key=="PAGEUP" or key=="PAGEDOWN" or ((key=="HOME" or key=="END") and e:GetText()=="") then
        ui.view.onKey(key)
      end
    end)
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
    return f
  end
  local function box(x1,y,bw,bh)
    bar(x1,y,bw,bh,edge)
    bar(x1+1,y+1,bw-2,bh-2,panel)
  end
  local function label(x1,y,bw,bh,value,ink,target,role,back,pic,tip,item,variant,picSize,note)
    bcount=bcount+1
    local b=ui.buttons[bcount]
    if not b then b=cell(host) ui.buttons[bcount]=b end
    local fs=b.text
    fs:SetJustifyH("LEFT")
    local text=tostring(value or "")
    if not item then item,variant=linkedItem(target) end
    b.target,b.item,b.tip,b.variant=target,item,tip,variant
    Actions.bind(b,item,tip or text,variant,note)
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
      b.target,b.tip,b.item,b.variant=nil,nil,nil,nil
      Actions.bind(b,nil)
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
  local variant=detail.itemVariant
  local name=detail.suffix and v.title.." "..detail.suffix or v.title
  label(10,10,size,size,"",nil,nil,nil,bg,tex,name,v.item,variant,nil,detail.itemNote)
  local title=label(16+size,8,left-size-21,size+2,name,color,nil,"zone",nil,nil,name,v.item,variant,nil,detail.itemNote)
  title.text:SetText(name)
  if S.textWidth(title.text,"zone")>2*(left-size-29) then S.font(title.text,"name") end
  title.text:SetWordWrap(true)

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
    for _,key in ipairs({"Item level","Stacks to","Vendor sell","Auction house","Level","Class","Binds","Trading"}) do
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
    local id,link,note=l.item,l.itemVariant,l.itemNote
    if not id and not target then id,link,note=v.item,variant,detail.itemNote end
    local split=l.value and floor(left*.46) or left-7
    local tip=l.label..(l.value and "  "..l.value or "")
    local first=label(6,y,split-6,fh,l.label,l.lc or (l.value and dim or ink),target,nil,nil,nil,tip,id,link,nil,note)
    first:EnableMouseWheel(true)
    first:SetScript("OnMouseWheel",factWheel)
    if l.value then
      local last=label(split,y,left-split-6,fh,l.value,valueInk,target,nil,nil,nil,tip,id,link,nil,note)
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
    if spec.embed and spec.embed.source then spec.embed.mark=(mw<270 or mh<175) and 5 or 7 end
    if NS.WikiMap.thumb(ui.map,spec) then return end
    ui.map:Hide()
    local marks=not detail.otherFloor and detail.boss and detail.boss.spots or spec.marks or {}
    if #marks==0 and not spec.x then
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
      if point.x and point.y then
        local picked=detail.boss and point==detail.boss.point
        local sz=picked and 15 or 6
        local px=mx+point.x*(mw-sz)
        local py=my+point.y*(mh-sz)
        bar(px,py,sz,sz,picked and gold or white)
        bar(px+1,py+1,sz-2,sz-2,point.ink and S.C[point.ink] or S.C.hubGold)
        if picked then
          label(max(mx,min(px+17,mx+mw-190)),max(my,py-5),min(186,mw),23,r.name,gold,row.action,"body",bg)
        elseif point.boss and point.boss.id then
          label(px-5,py-6,22,19,point.boss.order,white,
            {kind="dungeon",id=spec.link.id,variant="boss:"..point.boss.id},"line",lit,nil,point.boss.name)
        end
      end
    end
    if NS.WikiMap.validPoint(spec.x,spec.y,100) then
      local px,py=mx+spec.x/100*(mw-9),my+spec.y/100*(mh-9)
      bar(px,py,9,9,spec.spotEdge or S.C.wkWell)
      bar(px+1,py+1,7,7,spec.spotInk or S.C.pgRed)
    end
  end
  if single then
    if ui.grip then ui.grip:Hide() end
    ui.edit:ClearFocus()
    ui.edit:Hide()
    local boss=detail.boss
    box(x,0,width,h)
    bar(x+1,1,width-2,62,{.085,.124,.175})
    label(x+10,4,width-160,22,"Dungeon boss"..(r.minLevel and " · Level "..r.minLevel or ""),dim)
    label(x+10,23,width*.38,33,r.name,gold,row.action,"zone")
    label(x+10+width*.38,23,width*.40-15,33,r.zone.." · Floor "..boss.floor.." ›",blue,boss.action,"body")
    if v.nextFloor then
      label(x+10+width*.38,4,width*.40-15,22,"Viewing floor "..detail.map.floor.." ›",blue,v.nextFloor)
    end
    label(w-106,5,100,22,"Drop chance",dim)
    label(w-106,26,100,27,row.cells[3],white,nil,"body")
    positionMap(x+2,65,width-4,h-67)
    finish()
    return
  end
  if row then
    local y=cardH+9
    local available=min(h-y,small and 360 or 418)
    if available>=86 and row.group=="Suffixes" then
      local selected=detail.suffix and row.label==detail.suffix
      local message=selected and "Clear preview" or "Preview"
      box(0,y,left,86)
      label(6,y+4,left-108,24,row.label,gold,nil,"name")
      label(left-102,y+4,96,24,message,blue,row.action,"line",bg)
      local adds=row.cells[1]=="Values unknown" and row.cells[1] or "Adds "..row.cells[1]
      label(6,y+31,left-12,23,adds,white,row.action,"line",nil,nil,row.tip,row.item,nil,nil,row.itemNote)
      label(6,y+54,left-12,22,"Shift-click links the base item.",dim,nil,"line",nil,nil,nil,row.item,nil,nil,row.itemNote)
    elseif available>65 then
      box(0,y,left,available)
      label(6,y+4,detail.map and 86 or left-12,26,detail.map and "Where" or row.group,gold,nil,"name")
      if detail.map then
        local zone=detail.turn and detail.turn.zone or r.zone or (row.gather and r.name) or detail.map.zone or r.name
        local extra=v.nextFloor or (v.enlarge and NS.WikiMap.canShowNodes() and v.enlarge)
        label(92,y+4,left-98-(extra and 70 or 0),26,zone,blue,detail.map.link)
        if extra then
          label(left-77,y+4,72,26,v.enlarge and "Enlarge" or ("Floor "..detail.map.floor.." ›"),blue,extra)
        end
        local both=detail.turn and detail.withSource
        positionMap(7,y+32,left-14,available-69-(both and 22 or 0))
        local by=y+available-34-(both and 22 or 0)
        if detail.contact then
          label(5,by,left-(v.pin and 90 or 10),30,detail.contact.label,detail.contact.action and blue or white,
            detail.contact.action,"body",nil,nil,row.tip)
          if v.pin then label(left-86,by,81,30,v.pinned and "Unpin" or "Pin turn-in",blue,v.pin) end
        elseif not detail.turn or both then
          local showNodeKey=both and (not row.gather or row.nodesOn)
          local offset=showNodeKey and 12 or 0
          if showNodeKey then bar(7,by+10,8,8,S.C[detail.nodeInk or "hubGold"]) end
          local caption=row.label
          if row.gather then
            caption=not r.count and "Position unknown" or row.nodesOn and (r.count.." recorded locations") or "Locations hidden"
          end
          label(5+offset,by,left-92-offset,26,caption,white,row.action,"body",nil,nil,row.tip,row.item,row.itemVariant)
          local count=row.spawns and (row.spawns..(row.spawns==1 and " spawn" or " spawns"))
          if row.gather then
            if r.count then label(left-87,by,82,26,row.cells[2],blue,row.action) end
          else label(left-87,by,82,26,count or r.coordinates or "",dim,nil,"line",nil,nil,r.coordinates) end
        end
        if detail.turn then
          local t=detail.turn
          local ty=y+available-32
          bar(7,ty+9,8,8,detail.map.spotInk)
          label(17,ty,left-84,26,"Turn in · "..t.name,blue,{kind="quest",id=t.quest},"line",nil,nil,t.title.." · "..t.text)
          label(left-65,ty,60,26,"Unpin",blue,v.unpin)
        end
      else
        for i=1,detail.sourceCount do
          local l=detail.lines[i]
          if i*23+32<=available then label(6,y+6+i*23,left-12,22,l.label,l.action and blue or white,l.action,"body",
            nil,nil,l.label,l.item,l.itemVariant) end
        end
        if 55+detail.sourceCount*23<=available then
          local summary=row.group=="Set" and (row.cells[1].." · Req "..row.cells[2].." · iLvl "..row.cells[3])
            or table.concat(row.cells,"  ")
          label(6,y+32+detail.sourceCount*23,left-12,23,summary,dim)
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
  local sources=v.category=="Skinning" or v.category=="Sources" and not v.waters
  local heading=({Skinning="Monsters",Uses="Crafts",Gather="Gathering",Chests="Chests and containers"})[v.category] or v.category or "How to get"
  if v.category=="Set" then heading=v.setTitle end
  if v.category=="Bonuses" then heading="Set bonuses" end
  if v.waters then heading="Where to catch" end
  local count=v.category=="Set" and "  ("..#v.rows..")" or "  "..#v.rows
  label(x+7,top+5,width-185-(v.cycle and 125 or 0),27,heading..count,gold,nil,"name")
  if v.cycle then label(w-308,top+5,123,26,v.methodLabel.." ›",blue,v.cycle,"line",bg) end
  bar(w-179,top+5,168,26,bg)
  put(ui.edit,host,w-173,top+5,157,26)
  if ui.edit:GetText()~=v.filter.value then
    ui.setting=true
    ui.edit:SetText(v.filter.value)
    ui.setting=false
  end
  if v.filter.value=="" then
    local hint=label(w-177,top+5,158,26,v.filter.placeholder,dim)
    hint:EnableMouse(false)
  end
  local rw=width-20
  local gate=v.category=="Set" and v.setGate
  if gate then label(x+7,h-26,width-14,24,"* Level "..gate.." quest. No equip level listed.",dim) end
  local linesH=h-top-63-(gate and 26 or 0)
  local rh=small and 19 or 21
  local cap=max(1,floor(linesH/rh))
  -- A fresh visit can arrive at a specific source far down the sorted
  -- table. Reveal it until the player explicitly scrolls, sorts or filters.
  local topRow=state.first
  if not topRow and v.selected then
    for i,row in ipairs(v.rows) do
      if row==v.selected then
        if i>cap then topRow=i-floor(cap/2) end
        break
      end
    end
  elseif topRow and state.listCapacity and cap<state.listCapacity then
    -- Only follow a selection in the rows lost to the resize. A player
    -- who scrolled it out of view keeps their position instead.
    for i=topRow+cap,min(#v.rows,topRow+state.listCapacity-1) do
      if v.rows[i].selected then topRow=i-cap+1 break end
    end
  end
  local first=min(topRow or 1,max(1,#v.rows-cap+1))
  v.first,v.capacity=first,cap
  if state.first and v.selected and (not state.key or state.key==v.selected.key) then
    state.first,state.listCapacity=first,cap
  end
  local widths=sources and {54,rw-54-155-56-103,155,56,103} or
    {floor(rw*.43),floor(rw*.28),floor(rw*.14),floor(rw*.15)}
  local headers=sources and {"Level","Source","Place","Spawns","Chance"} or {cols[1].label,cols[2].label,cols[3].label,cols[4].label}
  local chests=v.category=="Chests"
  if chests then
    widths={rw-74-158-76-95-55,74,158,76,95,55}
    headers={"Container","Type","Place","Spawns","Chance",""}
  end
  if v.category=="Suffixes" then widths={floor(rw*.35),floor(rw*.65)} headers={"Suffix","Added stats"} end
  if v.category=="Set" then widths={rw-220,110,55,55} headers={"Piece","Slot","Req","iLvl"} end
  if v.category=="Bonuses" then widths={rw-105,105} headers={"Effect","Threshold"} end
  if v.category=="Gather" then headers={"Zone","Skill","Map","Nodes"} end
  if v.waters then widths={rw-214,120,94} headers={"Zone","Method","Chance"} end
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
    if v.waters then values={a.label,a.cells[1],a.cells[3]} end
    local xx=x+8
    for j,bw in ipairs(widths) do
      local name=j==((sources or quests) and 2 or 1)
      local destination=name and not chests and a.action or nil
      if chests and j==6 and a.link then destination=a.action end
      if quests and j==3 and a.place then
        destination=function() state.key=a.key return ctx.activate(a.place) end
      elseif j==3 and a.gather then
        destination=entry.count and a.action or nil
      elseif j==3 and entry.map and not v.waters then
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
      elseif name and a.item and v.category~="Suffixes" then
        local rec=NS.WikiItem.record(a.item)
        texture=rec and rec.icon
      end
      local rankW=name and a.rank and (a.rank=="Rare elite" and 70 or 45) or 0
      local itemCell=name or v.category=="Suffixes" or chests and j==6
      local b=label(xx,y,bw-rankW,rh,values[j],tint,destination or a.select,"line",colour,texture,a.tip,
        itemCell and a.item,itemCell and a.itemVariant,nil,a.itemNote)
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
  if #v.rows>cap then
    if not ui.grip then
      ui.grip=NS.CompendiumShell.scrollThumb(host,function() return ui.view.first end,function(start,dy)
        local view=ui.view
        local first=floor(start+dy*(#view.rows-view.capacity)/ui.range+.5)
        if first~=view.first then view.scrollBy(first-view.first) end
      end)
    end
    local grip=max(14,floor(linesH*cap/#v.rows))
    ui.range=max(1,linesH-grip)
    put(ui.grip,host,w-10,top+57+(first-1)*ui.range/(#v.rows-cap),7,grip)
  elseif ui.grip then ui.grip:Hide() end
  finish()
end

-- Avoid decoding hundreds of NPC headers again on every list scroll. An
-- acquisition record lives as long as its owning data job.
local ranks=setmetatable({},{__mode="k"})
NS.Redesign.register("ItemDetail",function(ctx)
  local m,state=ctx.model,ctx.state
  local groups,origin,loading=collect(m)
  local tabs,rows={},{}
  local picks=W.picks and W.picks() or {}
  local nodes=picks.gatherNodes
  local turn
  if picks.turnIn then
    for _,a in ipairs(groups.Quests) do
      if a.record.quest==picks.turnIn and a.record.turn then turn=a.record.turn break end
    end
  end
  local active=state.category or (origin and origin.group)
  if active and #groups[active]==0 and not loading then active=nil end
  local selected
  local function selectGroup(name)
    state.anchors=state.anchors or {}
    if selected then state.anchors[active]=selected.key end
    state.category,state.query,state.key,state.scroll=name,"",nil,0
    state.key,state.method=state.anchors[name],nil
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
  local requestedFloor=active=="Sources" and tonumber(query:match("%f[%a]floor%s*(%d+)"))
  local terms={}
  local words=requestedFloor and query:gsub("%f[%a]floor%s*%d+"," ") or query
  for term in words:gmatch("%S+") do if term~="·" then terms[#terms+1]=term end end
  local function matches(row)
    if #terms==0 and not requestedFloor then return true end
    local r=row.record
    local text=(row.tip.." "..tostring(row.level).." "..tostring(r.id or r.item or "").." "..(r.method or "")):lower()
    local function hit(where)
      for _,term in ipairs(terms) do if not where:find(term,1,true) then return false end end
      return true
    end
    if not requestedFloor and hit(text) then return true end
    if active=="Chests" or not r.location or not r.maps then return false end
    -- A holder can have spawns on several maps or instance floors. Project
    -- just the matching map without changing the cached default location.
    local loc,found=r.location
    for map,zone in pairs(r.maps) do
      local floor=loc.floors and loc.floors[map]
      local extra=floor and " Floor "..floor or ""
      local where=table.concat({row.label,row.cells[1],zone,extra,row.cells[3],r.method or "",r.id or ""}," "):lower()
      if (not requestedFloor or requestedFloor==floor) and hit(where) and (not found or tostring(map)<tostring(found)) then found=map end
    end
    if not found then return false end
    if found==r.map then return true end
    local projected=NS.WikiItem.sourceAt(r,found)
    row.record,row.cells[2]=projected,projected.zone
    row.tip=row.label.."  "..table.concat(row.cells,"  ")..(r.conditions or "")
    return true
  end
  local methods,known={{name="All methods"}},{}
  local key=state.key or (origin and origin.key)
  local env=active=="Quests" and NS.WikiQuest and NS.WikiQuest.env() or {}
  for _,row in ipairs(groups[active] or {}) do
    local r=row.record
    if active=="Sources" and r.how and not known[r.how] then
      methods[#methods+1]={key=r.how,name=r.method or r.how}
      known[r.how]=true
    end
    if active=="Vendors" and r.conditions then
      row.stock=tonumber(r.conditions:match("Stock (%d+)"))
      row.limited=r.conditions:find("Limited stock",1,true)
    end
    row.level=r.minLevel and W.levels(r.minLevel,r.maxLevel) or "—"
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
    if (not state.method or r.how==state.method) and matches(row) then
      r=row.record
      local points=r.location and r.location.spawns and r.location.spawns[r.map]
      row.spawns=points and #points
      rows[#rows+1]=row
      if row.key==key then selected=row end
      row.select=function(keyboard)
        state.category,state.key=active,row.key
        if active=="Suffixes" then state.itemSuffix,state.factOffset=r.key,0 end
        if turn and keyboard~=true and r.map and r.map~=turn.map then return W.pick("turnIn",false) end
        ctx.refresh()
      end
      row.action=function()
        state.category,state.key=active,row.key
        if row.gather then
          local choices={gatherNodes={map=r.map,on=not row.nodesOn}}
          if turn and r.map~=turn.map then choices.turnIn=false end
          return W.pickSet(choices)
        end
        if active=="Suffixes" then
          if state.itemSuffix==r.key then state.itemSuffix=nil else state.itemSuffix=r.key end
          state.factOffset=0
        end
        if row.link and not (active=="Set" and r.cur) then return ctx.activate(row.link) end
        ctx.refresh()
      end
    end
  end
  local function sortValue(row)
    local r,k=row.record,state.sort
    if k=="Skill" then return r.skillN or -1 end
    if k=="Nodes" then return r.count or -1 end
    if k=="Level" then return row.levelValue or r.minLevel or -1 end
    if k=="Slot" then return r.slotName or "" end
    if k=="Req" then return r.reqLevel or -1 end
    if k=="iLvl" then return r.itemLevel or -1 end
    if k=="Threshold" then return r.threshold or -1 end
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
    if k=="Method" or k=="Profession" or k=="Role" or k=="Added stats" then return row.cells[1] end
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
  if not selected and active=="Set" then
    for _,row in ipairs(rows) do if row.record.cur then selected=row break end end
  end
  selected=selected or rows[1]
  if active=="Suffixes" then
    for _,row in ipairs(rows) do
      if row.record.key==state.itemSuffix then selected=row break end
    end
  end
  if selected then selected.selected=active~="Suffixes" or selected.record.key==state.itemSuffix end
  if active=="Gather" then
    for _,row in ipairs(rows) do
      local r=row.record
      row.nodesOn=row.selected and r.count and (not turn or turn.map==r.map)
        and not (nodes and nodes.map==r.map and not nodes.on)
      row.cells[2]=r.count and (row.nodesOn and "Hide nodes" or "Show nodes") or ""
    end
  end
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
  local v={title=m.title,subtitle=m.sub or m.lead,icon=m.icon,tabs=tabs,rows=rows,
    detail=preview(m,selected,state.itemSuffix,state.floor,turn),
    category=active,selected=selected,gear=m.tag=="Gear",setTitle=groups.Set.title,setGate=groups.Set.gate,
    columns=columns,
    filter={value=state.query or "",placeholder="Filter list",change=function(value)
      state.query,state.scroll,state.first=value,0,1
      ctx.refresh()
    end},
    empty=(loading and "Loading sources...") or (query~="" and "No matching rows.") or m.lead or "No known sources."}
  v.item,v.itemVariant,v.itemNote=v.detail.item or ctx.id,v.detail.itemVariant,v.detail.itemNote
  v.waters=active=="Sources" and #methods==2 and methods[2].key=="fish"
  if v.waters or active=="Gather" then v.filter.placeholder="Find zone" end
  if #methods>2 then
    for i,method in ipairs(methods) do
      if method.key==state.method then
        v.methodLabel=method.name
        v.cycle=function()
          state.method,state.first=methods[i%#methods+1].key,1
          if turn and selected and state.method and selected.record.how~=state.method then return W.pick("turnIn",false) end
          ctx.refresh()
        end
      end
    end
  end
  local spec=v.detail.map
  if selected and spec then
    local r=selected.record
    if selected.gather and r.count and (not turn or v.detail.withSource) and NS.WikiMap.canShowNodes() then
      v.enlarge=function() return NS.WikiMap.showNodes(r,selected.gather,selected.nodesOn) end
    end
    if spec.options and #spec.options>1 and spec.floor then
      v.nextFloor=function()
        state.floor={key=r.key,map=r.map,floor=spec.floor%#spec.options+1}
        ctx.refresh()
      end
    end
    if active=="Quests" and r.turn then
      v.pinned=turn and turn.quest==r.quest
      v.pin=function() return W.pick("turnIn",not v.pinned and r.quest or false) end
    end
    if turn then v.unpin=function() return W.pick("turnIn",false) end end
  end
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
    if key~="UP" and key~="DOWN" and key~="END" and key~="HOME" and key~="PAGEUP" and key~="PAGEDOWN" then return end
    local at=1
    for i,a in ipairs(rows) do if a.selected then at=i break end end
    local step=(key=="PAGEUP" or key=="PAGEDOWN") and (v.capacity or 1) or 1
    at=key=="HOME" and 1 or key=="END" and #rows or
      max(1,min(#rows,at+((key=="UP" or key=="PAGEUP") and -step or step)))
    if rows[at] then
      state.first=max(1,at-(v.capacity or 1)+1,min(at,v.first or 1))
      rows[at].select(true)
    end
  end
  v.ownHeader,v.customKey=true,"ItemDetail"
  v.custom=function(host,w,h) draw(host,w,h,v,ctx) end
  return v
end)
