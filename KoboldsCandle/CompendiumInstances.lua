-- Instance pages share WikiDungeon's incremental jobs, floor picks and native history.
local NS=KoboldsCandleNS
local W,D=NS.Wiki,NS.WikiDungeon
local function link(id,variant,tab)
  return {kind="dungeon",id=id,variant=variant,tab=tab}
end
local function columns(...)
  local cols={}
  for i=1,select("#",...),2 do
    cols[#cols+1]={label=select(i,...),width=select(i+1,...)}
  end
  return cols
end
local function findable(ctx,v,hint,key)
  key=key or "query"
  local state=ctx.state
  v.filter={value=state[key] or "",placeholder=hint,change=function(text)
    state.scroll,state[key]=0,text
    ctx.refresh()
  end}
  v.empty="No matching records"
  local q=v.filter.value:lower()
  return function(...)
    if q=="" then return true end
    for i=1,select("#",...) do
      if tostring(select(i,...) or ""):lower():find(q,1,true) then return true end
    end
    return false
  end
end
local function npcIcon(id)
  local kind=id and NS.WikiData.creatureType(id)
  return NS.Skin.CREATURE_ICON[kind] or "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01"
end
local function itemRecord(id)
  local db=rawget(_G,"KoboldDB")
  local items=db and db.part("Items")
  return items and items.item(id),items
end
local function itemIcon(id)
  local it=itemRecord(id)
  return it and it.icon or {item=id}
end
local colours={[2]={.29,.9,.24},[3]={.32,.66,1},[4]={.76,.47,1},[5]={1,.52,.15}}
local function gear(row,r,it)
  it=it or itemRecord(r.item)
  local info=r.bucket and r or D.lootRow(r)
  local bind=({[1]="BoP",[2]="BoE",[3]="BoU"})[it and it.bonding]
  local slot=info.slotWord or info.typeWord or "—"
  if info.arm then slot=slot.." · "..info.arm end
  row.colour=colours[it and it.quality or r.quality]
  row.item,row.icon=r.item,it and it.icon or {item=r.item}
  row.tip={row.label,slot,bind or "",W.pct(r.chance) or "Unknown chance"}
  return slot,bind or "—"
end
local function guideIcon(m)
  return (NS.WikiPlace and NS.WikiPlace.icon(m.title)) or "Interface\\Icons\\INV_Misc_Key_14"
end
local function directory(ctx,v)
  local matches=findable(ctx,v,"Instance or zone")
  local state=ctx.state
  local P,K=NS.WikiPlaceData,rawget(_G,"KoboldDB")
  local lands=P.CONTINENTS
  local shown=state.land or lands[1] and lands[1].map
  local records=D.instances().byKey
  local marks,targets={},{}
  v.columns=columns("Instance",4.5,"Levels",1.4,"Zone",3,"Quests",1.2)
  v.tabs=NS.CompendiumModel.tabs(ctx.model)
  v.subtitle="Entrances by zone"
  v.rowHeight=22
  v.icon="Interface\\Icons\\INV_Misc_Map_01"
  local group=state.cluster
  if group then
    v.tabs[#v.tabs+1]={label="Clear pins",action=function() state.cluster=nil ctx.refresh() end}
  end
  local function world(e)
    if not (shown and e and K and K.mapWorld and K.worldMap and NS.WikiMap.validPoint(e.x,e.y,100)) then return end
    local ok,inst,n,w=pcall(K.mapWorld,e.map,e.x,e.y)
    if ok and inst and n and w then
      local ready,x,y=pcall(K.worldMap,shown,inst,n,w)
      if ready and NS.WikiMap.validPoint(x,y,100) then return x,y end
    end
  end
  for _,s in ipairs(ctx.model.sections) do
    for _,r in ipairs(s.rows or {}) do
      if matches(r.name,r.zone,r.type) and (not group or group:find("|"..r.key.."|",1,true)) then
        local row={label=r.name,action=link(r.key),icon=guideIcon({title=r.name}),
          cells={r.levelText or "—",r.zone or "Unknown",r.quests},colour={.38,.69,1},
          tip={r.name,r.players and r.players.." players" or "Group size unknown",r.door or "Entrance unknown"}}
        v.rows[#v.rows+1]=row
        local x,y=world(records[r.key] and records[r.key].entrance)
        if x then
          marks[#marks+1]={id=r.key,name=r.name,x=x,y=y,number=#v.rows,link=row.action,tip=r.name}
          targets[r.key]=row.action
        end
      end
    end
  end
  local lines={}
  for _,l in ipairs(lands) do
    lines[#lines+1]={label=l.name,value=l.map==shown and "Selected" or nil,
      action=function() state.land,state.cluster=l.map,nil ctx.refresh() end}
  end
  lines[#lines+1]={label="All places",action={kind="places"}}
  local spec={map=shown,zone=P.CONT_NAME[shown],label=P.CONT_NAME[shown],atlas=true}
  NS.WikiMap.embed(spec,marks,{},"Entrances")
  v.detail={title="Entrances by zone",lines=lines,map=spec,bindMap=function(frame)
    if NS.CompendiumPlaces then
      return NS.CompendiumPlaces.bind(frame,function(pin)
        if pin.count>1 then
          local ids={}
          for key in pairs(pin.group) do ids[#ids+1]=key end
          state.cluster,state.scroll="|"..table.concat(ids,"|").."|",0
          ctx.refresh()
        elseif targets[pin.id] then ctx.activate(targets[pin.id]) end
      end)
    end
  end}
  return v
end
-- Reuse the encounter job already scheduled by WikiDungeon. A quest title
-- alone is never evidence that a boss supplies its objective.
local questFloors=setmetatable({},{__mode="k"})
local function questIndex(ctx)
  local key=D.keyOf(ctx.id)
  local job=D.jobs[key]
  if not job or not job.npcs then return end
  if questFloors[ctx.model] then return questFloors[ctx.model] end
  local d=D.gather(key,{job=job})
  if not d then return end
  local index={npc={},item={},object={},d=d}
  local function add(bucket,id,b)
    if not id then return end
    bucket[id]=bucket[id] or {}
    bucket[id][b.order]=b
  end
  for _,b in ipairs(d.bosses) do
    add(index.npc,b.npc,b)
    for _,drop in ipairs(b.drops or {}) do add(index.item,drop.item,b) end
    for _,chest in ipairs(b.chests or {}) do add(index.object,chest.id,b) end
  end
  if not W.work() then questFloors[ctx.model]=index end
  return index
end
local function questBosses(index,r,q)
  local found,ordered={},{}
  if not index then return ordered end
  local function collect(bucket,id)
    if not bucket or not bucket[id] then return end
    for order,b in pairs(bucket[id]) do found[order]=b end
  end
  collect(index.item,r.item)
  for _,o in ipairs(q and q.objectives or {}) do
    if o.kind=="item" or o.kind=="npc" or o.kind=="object" then collect(index[o.kind],o.id) end
  end
  for _,b in ipairs(index.d.bosses) do
    if found[b.order] then ordered[#ordered+1]=b end
  end
  return ordered
end
local function questStops(ctx,v,index,bosses)
  if #bosses==0 then return end
  local key=D.keyOf(ctx.id)
  local d=index.d
  local stops,first={},nil
  for _,b in ipairs(bosses) do
    local lines=v.detail.lines
    lines[#lines+1]={label=b.order..". "..b.name,value=b.floorNo and "Floor "..b.floorNo or "Boss",
      action=D.bossLink(b),tip={b.name,b.place or "Position unknown"}}
    stops[b.order]=b
    first=first or b.floorNo
  end
  if not first then return end
  if first~=d.floor then d=D.gather(key,{job=d.job,floor=first}) end
  if not (d and d.art and d.floors) then return end
  local marks={}
  for _,mk in ipairs(d.floors.marks[first] or {}) do
    if stops[mk.text] then marks[#marks+1]=mk end
  end
  if #marks==0 then return end
  v.detail.map={art=d.art,marks=marks,zone=key,label=d.name,floor=first}
  v.detail.bindMap=function(frame)
    local t=NS.WikiMap.thumbOf(frame)
    if not t or not t.over then return end
    t.questStops=t.questStops or {}
    for i,mk in ipairs(marks) do
      local b=stops[mk.text]
      local hit=t.questStops[i] or CreateFrame("Button",nil,t.over)
      t.questStops[i]=hit
      hit:SetSize(19,19)
      hit:ClearAllPoints()
      hit:SetPoint("CENTER",t.marks[i].sq,"CENTER",0,0)
      hit:SetScript("OnEnter",function() NS.Skin.tipShow(hit,{b.name}) end)
      hit:SetScript("OnLeave",function() NS.Skin.tipHide() end)
      hit:SetScript("OnClick",function() NS.Skin.tipHide() ctx.activate(D.bossLink(b)) end)
      hit:Show()
    end
    return function()
      for _,hit in ipairs(t.questStops) do
        hit:Hide()
        hit:SetScript("OnClick",nil)
        hit:SetScript("OnEnter",nil)
      end
    end
  end
end
local function questRewards(lines,q,env)
  local groups=NS.WikiQuest.rewardFacts(q,env)
  for i,group in ipairs(groups) do
    local heading
    for _,fact in ipairs(group) do
      local id=fact.link and fact.link.kind=="item" and fact.link.id
      if id then
        local title=fact.label=="Choice of" and "Choose one" or "You receive"
        if heading~=title then lines[#lines+1]={label=title,section=true} heading=title end
        lines[#lines+1]={label=fact.value,icon=itemIcon(id),item=id,action=fact.link}
      elseif i==1 and fact.value~="Unknown" and fact.value~="none" then
        if not heading then lines[#lines+1]={label="Rewards",section=true} heading=true end
        lines[#lines+1]={label=fact.factionName or fact.label,
          value=fact.change and string.format("%+d",fact.change) or fact.value,action=fact.link}
      end
    end
  end
end
local function quests(ctx,v)
  local matches=findable(ctx,v,"Quest, giver or zone")
  v.rowHeight=22
  v.columns=ctx.small and columns("Quest",4,"Level",1,"Starts",3,"XP",1,"Side",1)
    or columns("Quest",4,"Level",1,"Starts",3,"Where",2.6,"XP",1,"Side",1.2,"Boss",1)
  local env=NS.env()
  local index=questIndex(ctx)
  local pick
  for _,s in ipairs(ctx.model.sections) do
    for _,r in ipairs(s.rows or {}) do
      if r.quest and matches(r.questName,r.name,r.from,r.startZone,r.turn) then
        local row={quest=r.quest,label=r.questName or r.name,cells={r.level or "—",r.from or (r.item and r.name) or "Unknown"},
          giver=r.fromLink or (r.item and {kind="item",id=r.item})}
        local q=NS.WikiQuest.linkedQuest(r.quest,env)
        local status=q and NS.Rules.state(q,NS.Model.gameWins(r.quest,env) or env)
        row.status=status and NS.Box.stateWord(status,q.minLevel) or "Unknown"
        row.cellActions={[2]=row.giver}
        if not ctx.small then
          row.cells[3]=r.startZone or "—"
          row.cellActions[3]=r.startMap and {kind="place",id=r.startMap}
        end
        row.cells[#row.cells+1]=q and q.xp or "—"
        row.cells[#row.cells+1]=r.side and (ctx.small and r.side:sub(1,1) or r.side) or "—"
        row.tip={row.label,row.status,r.side or "Either side",q and q.text or ""}
        row.bosses=questBosses(index,r,q)
        if not ctx.small then
          local ids={}
          for _,boss in ipairs(row.bosses) do
            ids[#ids+1]=boss.order
            row.tip[#row.tip+1]=boss.order..". "..boss.name
          end
          row.cells[6]=#ids>0 and table.concat(ids,", ") or "—"
          if #ids==1 then row.cellActions[6]=D.bossLink(row.bosses[1]) end
        end
        row.icon=status=="done" and "Interface\\Icons\\INV_Misc_Note_05" or "Interface\\Icons\\INV_Misc_Note_01"
        row.action=function()
          if ctx.state.quest==r.quest then return ctx.activate({kind="quest",id=r.quest}) end
          ctx.state.quest=r.quest
          ctx.refresh()
        end
        v.rows[#v.rows+1]=row
        if not pick or r.quest==ctx.state.quest then pick={data=r,row=row} end
      end
    end
  end
  if pick then
    local r=pick.data
    pick.row.selected=true
    local q=NS.WikiQuest.linkedQuest(r.quest,env)
    v.detail={title=r.questName or r.name,lines={
      {label="Open quest",value=pick.row.status,action={kind="quest",id=r.quest}},
      {label="Starts with",value=r.from or (r.item and r.name) or "Unknown",action=pick.row.giver},
      {label="Start zone",value=r.startZone or "Unknown",action=r.startMap and {kind="place",id=r.startMap}},
      {label="Turn in to",value=r.turn or "Unknown",action=r.turnLink},
      {label="Minimum level",value=r.minimum or "—"},{label="Side",value=r.side or "—"}
    }}
    local lines=v.detail.lines
    questStops(ctx,v,index,pick.row.bosses)
    if q and q.text then
      lines[#lines+1]="Objectives"
      local text=""
      for word in q.text:gmatch("%S+") do
        if #text+#word>(ctx.small and 33 or 48) then lines[#lines+1]=text text="" end
        text=text=="" and word or text.." "..word
      end
      if text~="" then lines[#lines+1]=text end
    end
    local counts=NS.WikiQuest.counts(r.quest)
    for _,obj in ipairs(q and q.objectives or {}) do
      local kind=obj.kind=="npc" and "creature" or obj.kind
      local count=counts and counts.kind[tostring(obj.kind)..":"..tostring(obj.id)]
      local value=count and count.amount and ("× "..count.amount)
      if not obj.id or not kind or W.hidden(kind,obj.id) then
        -- Keep the objective text above even when its target is private.
      elseif obj.kind=="item" then
        local it=itemRecord(obj.id)
        lines[#lines+1]={label=it and it.name or "Item "..obj.id,icon=itemIcon(obj.id),item=obj.id,
          value=value,action={kind="item",id=obj.id}}
      elseif obj.kind=="object" then
        local name=NS.WikiData.objectName(obj.id)
        if name then lines[#lines+1]={label=name,value=value,action={kind="object",id=obj.id}} end
      elseif obj.kind=="npc" and not NS.WikiQuest.creditMarker(obj,env) then
        lines[#lines+1]={label=NS.WikiData.creatureName(obj.id) or "Creature "..obj.id,icon=npcIcon(obj.id),
          value=value,action={kind="creature",id=obj.id}}
      end
    end
    if q then questRewards(lines,q,env) end
  elseif not ctx.state.query then v.empty="No instance quests recorded" end
  return v
end
-- A detail column does not need to format the whole loot list a second time.
local function sidebar(m)
  local view=NS.CompendiumModel.make({model={title=m.title,infobox=m.infobox,facts=m.facts}})
  return view.detail
end
local function featuredSet(id,items)
  local set=items and items.set(id)
  if not set then return end
  local K=rawget(_G,"KoboldDB")
  local world=K and K.part("World")
  local lines={}
  for _,piece in ipairs(set.items or {}) do
    local it=items.item(piece)
    if it and not W.hidden("item",piece) then
      lines[#lines+1]={label=it.name,item=piece,icon=it.icon,action={kind="item",id=piece}}
      for _,src in ipairs(world and world.drops(piece) or {}) do
        if src.how=="kill" and src.id and not W.hidden("creature",src.id) then
          lines[#lines+1]={label=NS.WikiData.creatureName(src.id) or "Creature "..src.id,
            value=W.pct(src.chance) or "Unknown",action={kind="creature",id=src.id}}
        end
      end
    end
  end
  if #lines>0 then return {title=set.name,lines=lines} end
end
local function loot(ctx,v)
  local matches=findable(ctx,v,"Item, source or slot")
  v.columns=columns("Item",5.6,"Slot",2.4,"Bind",1,"Chance",1.6)
  local groups,counts,top,pack={},{},nil,nil
  local state,sets,options=ctx.state,{},{}
  for _,s in ipairs(ctx.model.sections) do
    if s.picker and (s.picker.name=="slot" or s.picker.name=="arm") then
      local key=s.picker.name
      if not options[key] then options[key]={selected=s.picker.selected} end
      for _,choice in ipairs(s.picker.options) do
        local label=choice.key=="all" and key=="slot" and "All slots" or choice.label
        table.insert(options[key],{label=label,value=choice.key==s.picker.selected and "Selected" or nil,
          action=function() state.scroll=0 W.pick(key,choice.key) end})
      end
    end
    for _,g in ipairs(s.groups or {}) do
      local rows={}
      for _,r in ipairs(g.rows) do
        local it,items=itemRecord(r.item)
        if it and it.set then
          if not counts[it.set] then sets[#sets+1]=it.set end
          counts[it.set]=(counts[it.set] or 0)+1
          if not top or counts[it.set]>counts[top] then top,pack=it.set,items end
        end
        local name=r.name or ("Item "..r.item)
        if matches(name,g.title,r.bucket,r.arm,r.item,r.typeWord,r.slotWord) then
          local label=ctx.small and name:gsub("^Formula: Enchant Weapon %- ","Enchant: ") or name
          local row={label=label,action=s.link(r),rate=r.chance or -1}
          local slot,bind=gear(row,r,it)
          row.tip[1]=name
          row.cells={slot,bind,W.pct(r.chance) or "Unknown"}
          rows[#rows+1]=row
        end
      end
      if #rows>0 then
        table.sort(rows,function(x,y)
          if x.rate==y.rate then return x.label<y.label end
          if x.rate<0 or y.rate<0 then return y.rate<0 end
          if ctx.state.ascending then return x.rate<y.rate end
          return x.rate>y.rate
        end)
        groups[#groups+1]={title=g.title,rows=rows}
      end
    end
    if s.loading then v.empty="Collecting drops…" elseif s.empty then v.empty=s.empty end
  end
  v.columns[4].action=function() ctx.state.ascending=not ctx.state.ascending ctx.state.scroll=0 ctx.refresh() end
  v.columns[4].active=true
  v.columns[4].desc=not state.ascending
  v.detail=sidebar(ctx.model)
  local function panel(label,key)
    v.tabs[#v.tabs+1]={label=label,active=state.lootPane==key,action=function()
      if state.lootPane==key then state.lootPane=nil else state.lootPane=key end
      ctx.refresh()
    end}
  end
  if top then panel("Sources","sources") end
  if #sets>1 then panel("Sets ("..#sets..")","sets") end
  local active={}
  for _,key in ipairs({"slot","arm"}) do
    local sel=options[key] and options[key].selected
    if sel and sel~="all" then active[#active+1]=sel end
  end
  if options.slot then panel(#active>0 and table.concat(active," + ") or "Filters","filters") end
  if state.lootPane=="filters" and options.slot then
    local lines={}
    for _,key in ipairs({"arm","slot"}) do
      for _,entry in ipairs(options[key] or {}) do lines[#lines+1]=entry end
    end
    v.detail={title="Loot filters",lines=lines}
  elseif state.lootPane=="sets" and #sets>1 then
    local lines={}
    for _,id in ipairs(sets) do
      local set=pack.set(id)
      if set then lines[#lines+1]={label=set.name,action=function()
        state.lootSet,state.lootPane=id,nil
        ctx.refresh()
      end} end
    end
    v.detail={title="Item sets",lines=lines}
  elseif top and state.lootPane~="sources" then
    v.detail=featuredSet(counts[state.lootSet] and state.lootSet or top,pack) or v.detail
  end
  v.subtitle=ctx.variant=="loot" and "Drops by source · Select Chance to change order" or ctx.model.sub
  for _,line in ipairs(v.detail and v.detail.lines or {}) do
    if type(line)=="table" and type(line.action)=="table" and line.action.variant then
      line.tip=line.value
      line.label=line.value
      line.value=nil
    end
  end
  local key=D.keyOf(ctx.id)
  local bosses=key and D.bossRows(key)
  for _,g in ipairs(groups) do
    local order=tonumber((g.title or ""):match("^(%d+)%."))
    local boss=order and bosses and bosses[order]
    local open=boss and boss.id and link(ctx.id,"boss:"..boss.id)
    v.rows[#v.rows+1]={label=g.title or "Drops",action=open,icon=guideIcon(ctx.model),
      cells={#g.rows.." items"},colour=NS.Skin.C.wkTitle}
    for _,r in ipairs(g.rows) do v.rows[#v.rows+1]=r end
  end
  return v
end
local function allDrops(ctx,v)
  local matches=findable(ctx,v,"Item, source or method","dropQuery")
  v.columns=columns("Item",5,"Source",3,"Method",1.4,"Chance",1.3)
  v.subtitle="All recorded sources · Shared and unknown rates have no individual percentage"
  for _,s in ipairs(ctx.model.sections) do
    if s.key=="drops" then
      if s.loading then v.empty="Collecting drops…" end
      for _,r in ipairs(s.rows) do
        if matches(r.name,r.sourceName,r.method,r.item) then
          v.rows[#v.rows+1]={label=r.name,cells={r.sourceName,r.method,W.pct(r.chance) or "—"},
            action=s.link(r,"name"),icon={item=r.item}}
        end
      end
    end
  end
  return v
end

local function floors(v,p,ctx)
  for _,opt in ipairs(p and p.options or {}) do
    local label=tonumber(opt.key) and ("Floor "..opt.key) or opt.label
    v.tabs[#v.tabs+1]={label=label,active=opt.key==p.selected,action=function()
      if ctx then ctx.state.encounter,ctx.state.previewScroll=nil,0 end
      if p.onPick then p.onPick(opt.key) else W.pick(p.name,opt.key) end
    end}
  end
end
-- Onyxia (10184) can be opened before the client spell cache is warm.
-- Build 71542 SpellName, SpellMisc and Spell, keyed by exact recorded spell.
-- Keep blank effects blank, even when another cast shares the same name.
local onyxiaCasts={
  [15847]={"Tail Sweep",134307,"Damages and knocks back enemies in a cone behind the caster."},
  [18392]={"Fireball",135812,"Deals Fire damage to enemies in the targeted area."},
  [18435]={"Flame Breath",135805,"Deals Fire damage in a cone in front of the caster."},
  [18500]={"Wing Buffet",134316,"Damages and knocks back enemies in a cone in front of the caster."},
  [19633]={"Knock Away",132939,"Deals extra damage and knocks the target back."},
  [19983]={"Cleave",132338,"Deals extra damage to the target and nearby allies."},
  [20279]={"Summon Player",136235,"Summons an enemy player."},
  [20311]={"Summon Player",136235},
  [22191]={"Heated Ground",135805},
  [22686]={"Bellowing Roar",136129,"Causes the target to flee in fear."},
  [1297517]={"Breath",135805},
}

-- Keep the loot table and map in view while comparing recorded casts.
local function castBand(host,w,h,deck)
  local skin=NS.Skin
  local ui=host.casts
  local function place(f,x,y,width,height)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",host,"TOPLEFT",x,-y)
    f:SetSize(width,height)
    f:Show()
  end
  if type(ui)~="table" then
    ui={tiles={}}
    host.casts=ui
    ui.bg=skin.rect(host,{.105,.083,.067})
    ui.name=skin.text(host,"pgBody",skin.C.wkTitle)
    ui.meta=skin.text(host,"line",skin.C.wkGold)
    ui.description=skin.text(host,"body",skin.C.wkText)
    ui.description:SetWordWrap(true)
    local function button(label)
      local b=CreateFrame("Button",nil,host)
      b.edge=skin.rect(b,skin.C.line)
      b.edge:SetAllPoints(b)
      b.light=skin.rect(b,skin.C.wkGold,"HIGHLIGHT",0,.25)
      b.light:SetAllPoints(b)
      if label then
        b.text=skin.text(b,"body",skin.C.wkTitle)
        b.text:SetAllPoints(b)
        b.text:SetJustifyH("CENTER")
        b.text:SetText(label)
      else
        b.pic=b:CreateTexture(nil,"ARTWORK")
        b.pic:SetPoint("TOPLEFT",b,"TOPLEFT",2,-2)
        b.pic:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-2,2)
      end
      b:SetScript("OnEnter",function() if b.tip then skin.tipShow(b,b.tip) end end)
      b:SetScript("OnLeave",function() skin.tipHide() end)
      b:SetScript("OnClick",function() skin.tipHide() if b.action then NS.Redesign.activate(b.action) end end)
      return b
    end
    ui.prev,ui.next,ui.open=button("<"),button(">"),button("Open spell")
    ui.tile=button
  end
  local n,i=#deck,deck.index
  local cols=math.min(math.floor(w*.38/40),n>8 and math.ceil(n/2) or n)
  cols=math.max(1,cols)
  local first=math.floor((i-1)/(2*cols))*2*cols+1
  local count=math.min(n-first+1,2*cols)
  place(ui.bg,0,0,w,h-6)
  for j=1,count do
    local row=deck[first+j-1]
    local b=ui.tiles[j] or ui.tile()
    ui.tiles[j]=b
    place(b,6+((j-1)%cols)*40,(count>cols and 4 or 24)+math.floor((j-1)/cols)*40,38,38)
    local icon=NS.WikiPage.icon(row.icon)
    b.pic:SetTexture(icon and icon.file or row.castIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
    b.action,b.tip=row.preview,row.castTip
    skin.fill(b.edge,row.selected and skin.C.wkGold or skin.C.line)
  end
  for j=count+1,#ui.tiles do ui.tiles[j]:Hide() end
  local x=cols*40+18
  local active=deck[i]
  place(ui.name,x,4,w-x-162,24)
  ui.name:SetText(active.castName.."  ·  "..i.." / "..n)
  place(ui.meta,x,28,w-x-8,18)
  ui.meta:SetText(deck.meta)
  place(ui.description,x,46,w-x-8,36)
  ui.description:SetText(deck.description)
  local function arrow(b,pos,target)
    place(b,pos,5,24,23)
    b.action=target and target.preview or false
    b.tip=target and target.castTip or false
    b:SetAlpha(target and 1 or .35)
  end
  arrow(ui.prev,w-150,deck[i-1])
  arrow(ui.next,w-123,deck[i+1])
  place(ui.open,w-94,5,88,23)
  ui.open.action,ui.open.tip=active.action,{active.castName,deck.description}
end

local function castPreview(v,ctx,deck)
  if #deck==0 then return end
  deck.index=1
  for i,row in ipairs(deck) do
    local fallback=row.cast.actor==10184 and onyxiaCasts[row.spell]
    row.castName=fallback and row.label=="Spell "..row.spell and fallback[1] or row.label
    row.castIcon=fallback and fallback[2]
    row.castEffect=row.cast.effect or (fallback and fallback[3])
    row.castTip={row.castName,"Spell "..row.spell,row.castEffect or row.caster}
    local key=row.action.variant..":"..row.spell
    if ctx.state.castKey==key then deck.index=i end
    row.preview=function()
      ctx.state.castKey=key
      ctx.refresh()
    end
  end
  local row=deck[deck.index]
  row.selected=true
  local cast=row.cast
  local facts=W.spellFacts(row.spell)
  local text=facts and facts.text
  if type(text)~="string" or text=="" or text:find("$",1,true) then text=row.castEffect end
  deck.description=text or "No description recorded for this spell."
  local cols=NS.WikiCreature.CAST_COLUMNS
  local actor=NS.WikiClassData.npc(cast.actor)
  deck.meta=table.concat({row.caster or (actor and actor.name) or "Recorded cast",cols[2].text(cast),cols[3].text(cast),"Spell "..row.spell},"  ·  ")
  v.casts=deck
  v.bandKey,v.bandHeight="boss-spells",92
  v.band=function(host,w,h) castBand(host,w,h,deck) end
end

local function encounter(ctx,v)
  local _,id=D.variantOf(ctx.variant)
  local key=D.keyOf(ctx.id)
  local bosses=key and D.bossRows(key) or {}
  for i,b in ipairs(bosses) do
    if b.id==id and #bosses>1 then
      local function neighbour(label,target)
        if target and target.id then
          v.tabs[#v.tabs+1]={label=label,tip={target.name},action=link(ctx.id,"boss:"..target.id)}
        end
      end
      neighbour("< Previous",bosses[i-1])
      v.tabs[#v.tabs+1]={label="Boss "..i.." of "..#bosses,active=true}
      neighbour("Next >",bosses[i+1])
      break
    end
  end
  v.detail=sidebar(ctx.model)
  for _,line in ipairs(v.detail and v.detail.lines or {}) do
    if type(line)=="table" and type(line.action)=="table" and line.action.kind=="creature" then
      v.icon=npcIcon(line.action.id)
    elseif type(line)=="table" and line.label=="Health" and tonumber(tostring(line.value):sub(1,1)) then
      v.subtitle=(v.subtitle or "").." · "..line.value.." HP"
    end
  end
  v.columns=columns("Encounter",5.8,"Slot",2.3,"Bind",1,"Chance",2.62)
  v.empty="No recorded abilities or drops"
  local deck={}
  local function add(s)
    local link=s.headLink
    v.rows[#v.rows+1]={label=s.title or "Details",cells={link and link.text or s.empty or ""},action=link,tip=s.text}
    if s.picker and s.picker.name=="actor" then
      for _,o in ipairs(s.picker.options) do
        local on=o.key==s.picker.selected
        v.rows[#v.rows+1]={label=o.label,cells={on and "Selected" or "Show abilities"},selected=on,
          action=function() W.pick("actor",o.key) end}
      end
    end
    for _,g in ipairs(s.groups or {{rows=s.rows or {}}}) do
      if g.title then v.rows[#v.rows+1]={label=g.title,cells={""}} end
      for _,r in ipairs(g.rows) do
        local row=NS.CompendiumModel.row(s,r)
        row.label=r.name or row.label
        if r.spell then
          row.spell=r.spell
          row.action={kind="spell",id=r.spell,variant="actor:"..r.actor}
          row.icon={spell=r.spell}
          row.cast,row.caster=r,g.title
          deck[#deck+1]=row
          row.cells={"Recorded cast"}
        elseif r.item then
          local slot,bind=gear(row,r)
          row.cells={slot,bind,W.pct(r.chance) or "Unknown chance"}
        else row.cells={r.from or table.concat(row.cells,"  ")} end
        row.tip={row.label,r.effect or row.cells[1]}
        v.rows[#v.rows+1]=row
      end
    end
  end
  local drops
  for _,s in ipairs(ctx.model.sections) do
    if s.kind=="map" and v.detail then
      v.detail.map=s.map
      floors(v,s.picker)
    elseif s.title=="Drops" then drops=s end
  end
  if ctx.model.lead then v.rows[1]={label="Encounter notes",cells={"Hover to read"},tip={ctx.model.lead}} end
  if drops then add(drops) end
  for _,s in ipairs(ctx.model.sections) do
    if s~=drops and (s.kind=="list" or s.headLink) then add(s) end
  end
  castPreview(v,ctx,deck)
  return v
end
-- Keep nearby labels legible at the compact size. Only their presentation
-- moves: never change WikiDungeon's coordinates or the floor art.
local function spaceMarks(frame,spec)
  local thumb=NS.WikiMap.thumbOf(frame)
  if not thumb or not thumb.marks then return end
  local canvas=thumb.m
  local area=canvas:View()
  local used={}
  local function fits(x,y)
    if x<10 or y<10 or x>frame:GetWidth()-10 or y>frame:GetHeight()-27 then return false end
    for _,other in ipairs(used) do
      if math.abs(other.x-x)<21 and math.abs(other.y-y)<19 then return false end
    end
    return true
  end
  local function nearest(x,y)
    if fits(x,y) then return x,y end
    for radius=5,120,5 do
      for step=0,15 do
        local theta=step*math.pi/8
        local dx,dy=x+radius*math.cos(theta),y+radius*math.sin(theta)
        if fits(dx,dy) then return dx,dy end
      end
    end
    return x,y
  end
  for i,mk in ipairs(spec.marks or {}) do
    local pin=thumb.marks[i]
    local px,py=canvas:toView(mk.x,mk.y)
    if pin and px and py then
      local x,y=nearest(area.x+px,area.y+py)
      used[#used+1]={x=x,y=y}
      pin.sq:ClearAllPoints()
      pin.sq:SetSize(19,17)
      pin.sq:SetPoint("CENTER",canvas.frame,"TOPLEFT",x,-y)
      pin.fs:ClearAllPoints()
      pin.fs:SetPoint("CENTER",pin.sq,"CENTER",0,0)
      pin.sq:Show()
      pin.fs:Show()
    elseif pin then
      pin.sq:Hide()
      pin.fs:Hide()
    end
  end
end

-- The guide reuses numbered selectors between repaints. A selector has the
-- same behavior on a floor and in the strip. Double-click opens the boss.
local function highlight(row,on)
  for _,btn in ipairs(row.controls) do
    if btn.row==row then
      NS.Skin.fill(btn.edge,on and NS.Skin.C.wkGold or btn.colour)
      local light=on and .75 or btn.selected and .55 or .38
      btn.pic:SetVertexColor(light,light,light)
    end
  end
end
local function selector(pool,parent,index,row,x,y,d,selected,pin)
  local btn=pool[index]
  if not btn then
    btn=CreateFrame("Button",nil,parent)
    pool[index]=btn
    btn.edge=NS.Skin.rect(btn,NS.Skin.C.line)
    btn.edge:SetAllPoints(btn)
    btn.pic=btn:CreateTexture(nil,"ARTWORK")
    btn.pic:SetPoint("TOPLEFT",btn,"TOPLEFT",2,-2)
    btn.pic:SetPoint("BOTTOMRIGHT",btn,"BOTTOMRIGHT",-2,2)
    btn.pic:SetTexCoord(.07,.93,.07,.93)
    btn.number=NS.Skin.text(btn,"pgNote",NS.Skin.C.wkTitle)
    btn.number:SetPoint("CENTER",btn,"CENTER",0,0)
    btn.number:SetJustifyH("CENTER")
    btn:SetScript("OnClick",function() NS.Skin.tipHide() btn.row.preview() end)
    btn:SetScript("OnDoubleClick",function() if btn.row.action then btn.row.action() end end)
    btn:SetScript("OnEnter",function()
      if not btn.row then return end
      highlight(btn.row,true)
      NS.Skin.tipShow(btn,btn.row.tip)
    end)
    btn:SetScript("OnLeave",function()
      NS.Skin.tipHide()
      if btn.row then highlight(btn.row,false) end
    end)
  end
  btn.row,btn.selected=row,selected
  row.controls[#row.controls+1]=btn
  btn.colour=selected and NS.Skin.C.wkGold or NS.Skin.C.line
  NS.Skin.fill(btn.edge,btn.colour)
  btn:ClearAllPoints()
  btn:SetSize(d,d)
  if pin then btn:SetPoint("CENTER",pin,"CENTER",0,0)
  else btn:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y) end
  btn.pic:SetTexture(row.icon)
  local light=selected and .55 or .38
  btn.pic:SetVertexColor(light,light,light)
  btn.number:SetText(tostring(row.order))
  btn:Show()
end
local function hideRest(pool,n)
  for i=n+1,#pool do pool[i]:Hide() pool[i].row=nil end
end
local function preview(ctx,v,row)
  local b=row.boss
  local lines={}
  local function add(label,value,action,icon,item,spell)
    lines[#lines+1]={label=label,cells=value and {value} or {},action=action,icon=icon,item=item,spell=spell,
      tip={label,value or ""},colour=action and {.45,.73,1} or NS.Skin.C.wkTitle}
  end
  local kind=b.npc and NS.WikiData.cp("kind",b.npc)
  local level=b.level or kind and W.levels(kind.lv_lo,kind.lv_hi)
  local stats="Level "..(level or "—").."    ·    HP "..(b.health or "—")
  add("Boss details",b.place,row.action,row.icon)
  if b.item then
    add(b.featured:gsub("^Formula: Enchant Weapon %- ","Enchant: "),W.pct(b.chance) or "—",{kind="item",id=b.item,source=b.featuredFrom},itemIcon(b.item),b.item)
  end
  if b.id then add("All drops",b.count and tostring(b.count),link(ctx.id,"loot:b"..b.id)) end
  local spells=b.npc and D.castsOf(b.npc) or {}
  add("Spells",#spells==0 and "Unknown" or tostring(#spells))
  for _,r in ipairs(spells) do
    add(r.name,nil,{kind="spell",id=r.spell,variant="actor:"..r.actor},{spell=r.spell},nil,r.spell)
  end
  if v.monsters and #v.monsters>0 then
    add("Instance monsters",tostring(#v.monsters))
    for _,r in ipairs(v.monsters) do
      add(r.name,r.points and "× "..r.points,{kind="creature",id=r.id},npcIcon(r.id))
    end
  end
  return {title=b.name,subtitle=stats,icon=row.icon,rows=lines,rowHeight=22,
    columns=columns("Encounter",3,"Details",1.2),scroll=ctx.state.previewScroll or 0,
    onScroll=function(y) ctx.state.previewScroll=y end}
end
local function paint(host,w,h,ctx,v)
  if type(host.instanceMap)~="table" then
    host.instanceMap=CreateFrame("Frame",nil,host)
    host.instanceRoster=CreateFrame("Frame",nil,host)
    host.instancePage=NS.CompendiumShell.create(host.instanceRoster,NS.Redesign.activate)
    host.selectors,host.markers={},{}
  end
  local map,roster,page=host.instanceMap,host.instanceRoster,host.instancePage
  for _,row in ipairs(v.rows) do row.controls={} end
  local left=math.floor(math.min(w*.55,h*1.5))
  map:SetSize(left,h)
  map:ClearAllPoints()
  map:SetPoint("TOPLEFT",host,"TOPLEFT",0,0)
  map:Show()
  local shown=NS.WikiMap.thumb(map,v.map)
  local function position(thumb)
    local pins=0
    for _,r in ipairs(v.rows) do r.controls={host.selectors[r.order]} end
    spaceMarks(map,v.map)
    for i,m in ipairs(v.map.marks or {}) do
      local r=v.byOrder[m.text]
      local pin=thumb.marks[i]
      if r and pin and pin.sq:IsShown() then
        pins=pins+1
        selector(host.markers,thumb.over,pins,r,nil,nil,20,v.chosen==r,pin.sq)
      end
    end
    hideRest(host.markers,pins)
  end
  if not shown then map:Hide() left=0 hideRest(host.markers,0) end
  local d=ctx.small and 34 or 44
  local cols=math.max(1,math.floor((w-left-8)/d))
  local top=v.chosen and math.ceil(#v.rows/cols)*d+3 or 0
  for i,r in ipairs(v.rows) do
    selector(host.selectors,host,i,r,left+6+(i-1)%cols*d,math.floor((i-1)/cols)*d,d-3,v.chosen==r)
  end
  hideRest(host.selectors,#v.rows)
  if shown then
    local t=NS.WikiMap.thumbOf(map)
    local canvas,button=t.m,t.btn
    local saved=ctx.state.floorZoom
    if saved and saved.floor==v.map.floor then
      canvas:SetView(saved.zoom,saved.cx,saved.cy)
    else ctx.state.floorZoom=nil end
    position(t)
    -- Preserve the existing left click and repaint only the map during zoom.
    local function zoom(delta)
      if delta then
        local x,y=canvas:CursorAt()
        canvas:ZoomAt(x,y,delta)
      else canvas:ResetView() end
      ctx.state.floorZoom={floor=v.map.floor,zoom=canvas.zoom,cx=canvas.cx,cy=canvas.cy}
      position(t)
    end
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel",function(_,delta) zoom(delta) end)
    button:SetScript("OnMouseDown",function(_,key) if key=="RightButton" then zoom() end end)
    button:SetScript("OnEnter",function()
      NS.Skin.tipShow(button,{v.map.label or v.title,"Wheel to zoom · Right-click to reset","Click to open the map"})
    end)
  end
  roster:SetSize(w-left,h-top)
  roster:ClearAllPoints()
  roster:SetPoint("TOPLEFT",host,"TOPLEFT",left,-top)
  page:Layout(w-left,h-top,true)
  page:Show(v.preview or {title="Encounters",empty=v.empty,rows={}})
end
-- The game loads these backgrounds by FileDataID. A dark panel remains
-- when the local client cannot resolve an illustration.
local backgrounds={m291=131833,m242=131824,m253=131825,m213=131862,m306=131868,m225=131870}
local function masthead(ctx,v,door)
  local key=D.keyOf(ctx.id)
  v.toolbarKey="instance-guide"
  v.toolbar=function(host,w)
    local ui=host.instanceHeader
    if type(ui)~="table" then
      ui={buttons={}}
      host.instanceHeader=ui
      ui.base=NS.Skin.rect(host,{.14,.11,.08})
      ui.image=host:CreateTexture(nil,"ARTWORK")
      ui.pic=host:CreateTexture(nil,"ARTWORK")
      ui.name=NS.Skin.text(host,"zone",NS.Skin.C.wkTitle)
      ui.summary=NS.Skin.text(host,"line",NS.Skin.C.wkText)
    end
    local function place(f,x,y,width,height)
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT",host,"TOPLEFT",x,-y)
      f:SetSize(width,height)
      f:Show()
    end
    place(ui.base,0,6,w,52)
    place(ui.image,0,6,w,52)
    ui.image:SetTexture(backgrounds[key] or 131829)
    ui.image:SetTexCoord(.07,.93,.39,.49)
    ui.image:SetVertexColor(.31,.27,.24)
    ui.image:SetAlpha(.77)
    local icon=NS.WikiPage.icon(v.icon)
    place(ui.pic,10,13,38,38)
    ui.pic:SetTexture(icon and icon.file or "Interface\\Icons\\INV_Misc_Key_14")
    place(ui.name,58,9,w-325,23)
    ui.name:SetText(v.title)
    place(ui.summary,58,32,w-325,20)
    ui.summary:SetText(v.subtitle or "")
    local x=0
    for i,t in ipairs(v.tabs) do
      local b=ui.buttons[i]
      if not b then
        b=CreateFrame("Button",nil,host)
        ui.buttons[i]=b
        b.label=NS.Skin.text(b,"body",NS.Skin.C.wkText)
        b.label:SetAllPoints(b)
        b.label:SetJustifyH("CENTER")
        b.light=NS.Skin.rect(b,NS.Skin.C.wkGold,"HIGHLIGHT",0,.13)
        b.light:SetAllPoints(b)
        b.base=NS.Skin.rect(b,{.12,.095,.08})
        b.base:SetAllPoints(b)
        b.rule=NS.Skin.rect(b,NS.Skin.C.wkGold,"ARTWORK")
        b.rule:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",0,0)
        b.rule:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",0,0)
        b.rule:SetHeight(2)
        b:SetScript("OnClick",function() NS.Redesign.activate(b.action) end)
      end
      b.action=t.action
      local title=t.label
      if title=="Entrance" then
        place(b,w-255,17,245,29)
        if door and door.x and door.y then title=string.format("Entrance zone · %.1f, %.1f",door.x,door.y) end
      else
        local width=math.min(114,math.floor(w/#v.tabs))
        place(b,x,60,width-2,27)
        x=x+width
      end
      if t.active then b.rule:Show() else b.rule:Hide() end
      NS.Skin.ink(b.label,t.active and NS.Skin.C.wkTitle or NS.Skin.C.wkText)
      b.label:SetText(title)
    end
    for i=#v.tabs+1,#ui.buttons do ui.buttons[i]:Hide() ui.buttons[i].action=nil end
    return 91
  end
end

local function guide(ctx,v)
  v.columns=columns("Encounter",5,"Level",1.2,"Floor",1.4)
  v.empty="No encounters recorded"
  v.encounters=v.rows
  local roster
  v.byOrder={}
  for _,s in ipairs(ctx.model.sections) do
    if s.kind=="map" and s.map.art then
      v.map=s.map
      floors(v,s.picker,ctx)
    elseif s.title=="Monsters" then v.monsters=s.rows
    elseif s.kind=="list" and not roster then roster=s end
  end
  for _,rec in ipairs(roster and roster.rows or {}) do
    local b=rec.boss or rec
    local target=D.bossLink(b)
    local row={label=b.order..". "..b.name,cells={b.level or "—",b.floorNo or (rec.boss and rec.floor) or (b.floor~="not placed" and b.floor) or "—"},
      selected=ctx.state.encounter==b.id,tip={b.name,b.place or "Position unknown"}}
    row.order,row.boss,row.icon=b.order,b,(b.item and (itemRecord(b.item) or {}).icon) or npcIcon(b.npc)
    v.byOrder[b.order]=row
    if b.id==ctx.state.encounter then v.chosen=row end
    row.preview=function()
      ctx.state.encounter,ctx.state.previewScroll=b.id,0
      if ctx.state.floorZoom and (not row.controls or #row.controls<2) then ctx.state.floorZoom=nil end
      if v.map and v.map.floor and b.floorNo and b.floorNo~=v.map.floor then
        W.pick("mapChoice",{floor=b.floorNo,id=b.id})
      else ctx.refresh() end
    end
    if target then row.action=function()
      ctx.state.encounter,ctx.state.previewScroll=b.id,0
      local floor=v.map and v.map.floor
      local ok=ctx.activate(target)
      if floor and W.current().variant==target.variant then
        for _,section in ipairs(W.model().sections or {}) do
          local picker=section.map and section.picker
          for _,opt in ipairs(picker and picker.options or {}) do
            if tonumber(opt.key)==floor then W.pick("floor",opt.key) break end
          end
        end
      end
      return ok
    end end
    v.rows[#v.rows+1]=row
  end
  if v.map then
    if not v.chosen then
      for _,r in ipairs(v.rows) do
        if r.boss.floorNo==v.map.floor then v.chosen=r break end
      end
      v.chosen=v.chosen or v.rows[1]
    end
    if v.chosen then v.preview=preview(ctx,v,v.chosen) end
    v.customKey="instances"
    v.custom=function(host,w,h) paint(host,w,h,ctx,v) end
  else
    v.subtitle="Floor art unavailable · "..(v.subtitle or "")
    v.detail=sidebar(ctx.model)
  end
  return v
end

NS.Redesign.register("Instances",function(ctx)
  local m=ctx.model
  if not m or not m.sections or #m.sections==0 then return NS.CompendiumModel.make(ctx) end
  local v={title=m.title,subtitle=m.sub,rows={},tabs={},icon=guideIcon(m),rowHeight=22}
  if ctx.kind=="dungeons" then return directory(ctx,v) end
  local variant=D.variantOf(ctx.variant)
  local active
  for _,t in ipairs(m.tabs or {}) do if t.cur then active=t.key end end
  local id=ctx.id
  v.tabs={
    {label="Guide",active=not variant and active=="overview" and not ctx.state.door,action=function() ctx.state.door=nil return ctx.activate(link(id,nil,"overview")) end},
    {label="Loot",active=variant=="loot",action=link(id,"loot")},
    {label="Quests",active=active=="quests",action=link(id,nil,"quests")},
  }
  if variant=="loot" or active=="drops" then
    v.tabs[#v.tabs+1]={label="All drops",active=active=="drops",action=link(id,nil,"drops")}
  end
  if variant=="loot" then return loot(ctx,v) end
  if variant=="boss" then masthead(ctx,v) return encounter(ctx,v) end
  if active=="quests" then return quests(ctx,v) end
  if active=="drops" then return allDrops(ctx,v) end
  local door=m.infobox and m.infobox.picture
  masthead(ctx,v,door)
  if door and door.map then
    v.tabs[#v.tabs+1]={label="Entrance",active=ctx.state.door,action=function()
      ctx.state.door=true
      ctx.refresh()
    end}
    if ctx.state.door then
      v.detail={title=door.zone or "Entrance",map=door,lines={
        {label="Show on map",action=function() NS.WikiMap.show(door) end},
        {label="Explore zone",action={kind="place",id=door.map}}
      }}
      v.columns=columns("Travel",2,"Details",3)
      for _,line in ipairs(sidebar(m).lines) do
        if type(line)=="table" then v.rows[#v.rows+1]=line end
      end
      v.scroll=0
      return v
    end
  end
  return guide(ctx,v)
end)
