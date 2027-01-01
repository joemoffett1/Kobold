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
local weaponType={[0]="Axe","Axe","Bow","Gun","Mace","Mace","Polearm","Sword","Sword",
  [10]="Staff",[13]="Fist weapon",[15]="Dagger",[16]="Thrown",[18]="Crossbow",[19]="Wand"}
local binding={[1]="BoP",[2]="BoE",[3]="BoU"}
local function gear(row,r,it)
  it=it or itemRecord(r.item)
  local info=r.bucket and r or D.lootRow(r)
  local bind=binding[it and it.bonding]
  local slot=info.slotWord or info.typeWord or "—"
  local class,sub=it and it.class,it and it.subclass
  local kind=class==2 and weaponType[sub] or (class==4 and sub==6 and "Shield") or info.arm
  if kind and kind~=slot and slot~="Back" then slot=slot.." · "..kind end
  row.colour=colours[it and it.quality or r.quality]
  row.item,row.icon=r.item,it and it.icon or {item=r.item}
  row.tip={row.label,slot,bind or "",W.pct(r.chance) or "Unknown chance"}
  if r.label=="open-old" and r.chance then
    row.itemNote="Original game rate, unconfirmed in Forever"
    row.tip[#row.tip+1]=row.itemNote
  end
  return slot,bind or "—"
end
local function guideIcon(m)
  return NS.WikiPlace.instanceIcon(m.raid or m.kind=="raid" or m.type=="Raid")
end
local function directory(ctx,v)
  -- Reuse the Places atlas without replacing the dungeon guide's live quest
  -- counts, scan-derived level ranges, tab route or per-visit filters.
  local rows={}
  for _,s in ipairs(ctx.model.sections) do
    for _,r in ipairs(s.rows or {}) do rows[r.key]=r end
  end
  v.tabs=NS.CompendiumModel.tabs(ctx.model)
  for i,t in ipairs(ctx.model.tabs or {}) do
    v.tabs[i].count=tonumber(t.count)
    local s=ctx.state
    if t.cur and s.directoryTab~=t.key then
      -- Switching via a link or the history must have the same effect as
      -- clicking the tab. A dungeon search cannot hide all the raids.
      s.directoryQueries=s.directoryQueries or {}
      if s.directoryTab then s.directoryQueries[s.directoryTab]=s.query end
      s.directoryTab,s.query=t.key,s.directoryQueries[t.key]
      s.scroll,s.pick,s.group=0,nil,nil
    end
  end
  v.tabs[#v.tabs+1]={label="All places",action={kind="places"}}
  return NS.CompendiumPlaces.directory(ctx,{rows=rows,icon=guideIcon,tabs=v.tabs,title=v.title})
end
-- Reuse the encounter job already scheduled by WikiDungeon. A quest title
-- alone is never evidence that a boss supplies its objective.
local questFloors=setmetatable({},{__mode="k"})
local function questIndex(ctx)
  local key=D.keyOf(ctx.id)
  local job=D.jobs[key]
  if not job or not job.npcs then return end
  if questFloors[ctx.model] then return questFloors[ctx.model] end
  -- While the job is advancing, show the basic quest table immediately.
  -- Joining drops on each partial result repeats the same scans and can
  -- reorder the selected quest while the encounters are still loading.
  if W.work() then return end
  local d=D.gather(key,{job=job})
  if not d then return end
  local index={npc={},item={},object={},encounter={},near={},direct={},starts={},inside={},d=d,art={}}
  local function add(bucket,id,b)
    if not id then return end
    bucket[id]=bucket[id] or {}
    bucket[id][b.order]=b
  end
  for _,b in ipairs(d.bosses) do
    add(index.npc,b.npc,b)
    add(index.encounter,b.id,b)
    add(index.direct,D.encounterQuest[b.id],b)
    for _,npc in ipairs(b.members or {}) do add(index.npc,npc,b) end
    for _,drop in ipairs(b.drops or {}) do add(index.item,drop.item,b) end
    for _,chest in ipairs(b.chests or {}) do add(index.object,chest.id,b) end
  end
  -- The shared model has a separate row for raid starters. A dungeon boss
  -- can also drop one, e.g. An Unsent Letter, even for a quest based outside.
  for _,r in ipairs(D.startRows(d)) do index.starts[r.quest]=r end
  local map=d.rec.map
  if map then
    for id,encounters in pairs(NS.DB.dungeonQuestBosses(map) or {}) do
      for _,enc in ipairs(encounters) do
        for _,b in pairs(index.encounter[enc] or {}) do add(index.direct,id,b) end
      end
    end
  end
  -- A quest may involve a creature near a boss without that boss
  -- supplying the quest item. Use the guide's own nearest-stop index
  -- and keep those locations separate from confirmed encounter links.
  local markers=map and NS.DB.dungeonQuests(map)
  local byNpc,helpers={},{}
  for _,b in ipairs(d.bosses) do
    for _,r in ipairs(NS.CompendiumStopsData.monsters[b.id] or {}) do add(byNpc,r[1],b) end
    add(byNpc,b.helper,b)
    add(helpers,b.helper,b)
  end
  for id,list in pairs(markers and markers.quests or {}) do
    local source,count=nil,0
    for _,mark in ipairs(list) do
      local t=mark.thing
      if mark.role=="giver" then index.inside[id]=true end
      if mark.role=="objective" then source,count=t,count+1 end
      if t and (t.kind=="npc" or t.kind=="object") then
        for _,b in pairs(index[t.kind][t.id] or {}) do add(index.direct,id,b) end
        if t.kind=="npc" then
          for _,b in pairs(byNpc[t.id] or {}) do add(index.near,id,b) end
        end
      end
    end
    -- Sneed's Shredder is a unique objective, tied to that encounter.
    -- A common drop available from other packs on the route is not.
    if count==1 and source and source.kind=="npc" then
      for _,b in pairs(helpers[source.id] or {}) do add(index.direct,id,b) end
    end
  end
  questFloors[ctx.model]=index
  return index
end
local spaceMarks
local function questBosses(index,row,q)
  local found,ordered={},{}
  row.near={}
  if not index then return ordered end
  local function collect(bucket,id)
    for order,b in pairs(bucket[id] or {}) do found[order]=b end
  end
  collect(index.direct,row.quest)
  collect(index.item,row.item)
  for _,o in ipairs(q and q.objectives or {}) do
    if o.kind=="item" or o.kind=="npc" or o.kind=="object" then collect(index[o.kind],o.id) end
  end
  local near=index.near[row.quest] or {}
  for _,b in ipairs(index.d.bosses) do
    if found[b.order] or near[b.order] then
      ordered[#ordered+1]=b
      if not found[b.order] then row.near[b.order]=true end
    end
  end
  return ordered
end
local function questStops(ctx,detail,index,row)
  if #row.bosses==0 then return end
  local d=index.d
  local stops,placed={},{}
  for _,b in ipairs(row.bosses) do stops[b.order]=b end
  local fl=d.floors
  local first
  detail.floors={}
  for n=1,fl and fl.n or 0 do
    if not (fl.info.fallback and n==fl.n and #detail.floors>0) then
      for _,mk in ipairs(fl.marks[n] or {}) do
        if stops[mk.text] then
          if not placed[n] then
            placed[n]={}
            detail.floors[#detail.floors+1]=n
          end
          placed[n][#placed[n]+1]=mk
          if not row.near[mk.text] then first=first or n end
        end
      end
    end
  end
  local state=ctx.state
  local selected=state.questFloorFor==row.quest and state.questFloor
  local floor=placed[selected] and selected or first
  -- If a quest only has a set of nearby encounters, let the player
  -- choose a floor. A single nearby stop is labelled as such on its map.
  detail.chooseFloor=function(n)
    state.questFloorFor,state.questFloor=row.quest,n
    ctx.refresh()
  end
  if not floor and #row.bosses==1 then floor=detail.floors[1] end
  if not floor then return end
  local art=index.art[floor]
  if not art then
    local selected=d.floor==floor and d or D.gather(d.key,{job=d.job,floor=floor})
    art=selected and selected.art
    index.art[floor]=art
  end
  if not art then return end
  local spec={art=art,marks=placed[floor],zone=d.key,label=d.name,floor=floor}
  detail.map=spec
  detail.bindMap=function(frame)
    local size=ctx.small and 22 or 28
    if spaceMarks then spaceMarks(frame,spec,size+5) end
    return NS.CompendiumInstanceQuests.pins(frame,spec,d.bosses,row,size,fl.marks[floor])
  end
end
local function questRewards(lines,q,env)
  local groups=NS.WikiQuest.rewardFacts(q,env)
  local rewards={}
  for _,group in ipairs(groups) do
    local heading
    for _,fact in ipairs(group) do
      local id=fact.link and fact.link.kind=="item" and fact.link.id
      if id then
        local title=fact.label=="Choice of" and "Choose one" or "You receive"
        if heading~=title then rewards[#rewards+1]={label=title,section=true} heading=title end
        rewards[#rewards+1]={label=fact.value:gsub(" x1$",""),icon=itemIcon(id),item=id,action=fact.link}
      end
    end
  end
  for _,fact in ipairs(groups[1] or {}) do
    if fact.value~="Unknown" and fact.value~="none" then
      local xp=fact.label=="Experience" and env.level and q.xp and fact.value~=W.num(q.xp)
      if xp then rewards[#rewards+1]={label="Base XP",value=W.num(q.xp)} end
      rewards[#rewards+1]={label=xp and "XP at level "..env.level or fact.factionName or fact.label,
        value=fact.change and string.format("%+d",fact.change) or fact.value,action=fact.link,delta=fact.change}
    end
  end
  if #rewards>0 then
    lines[#lines+1]={label="Rewards",section=true}
    for _,r in ipairs(rewards) do lines[#lines+1]=r end
  end
end
local function questDetail(ctx,row,index,env)
  local q=row.q
  local ender=q and NS.WikiQuest.people(q.ends,env)[1]
  local where=ender and ender.spot
  local finish={label="Turn in to",value=row.turn or "Unknown",action=row.turnLink}
  local turnZone=where and where.zone and {label="End zone",value=where.zone,action=where.map and {kind="place",id=where.map}}
  local header={
    {label="Open quest",value=row.status,action=row.open},
    {label="Starts with",value=row.from or "Unknown",action=row.giver,item=row.item},
    {label=row.item and "Dropped by" or "Start zone",value=row.where or "Unknown",action=row.whereLink},
    finish,{label="Minimum level",value=row.minimum or "—"},{label="Side",value=row.side}
  }
  -- The header and scroll area share the very same actions as the list.
  local detail={title=row.label,key=row.quest,lines=header,afterHeader={},row=row,
    header=NS.CompendiumInstanceQuests.header,objectives={},stops={}}
  local body=detail.afterHeader
  if q then
    local counts=NS.WikiQuest.counts(row.quest)
    local rows=NS.WikiQuest.objectiveRows(q,env,nil,counts)
    local live={}
    if row.state=="active" or row.state=="ready" then
      -- Log order can disagree with the database or include hidden credit
      -- targets. Only show progress for the named, linked objective.
      for _,p in ipairs(NS.WikiQuest.guideProgress(q,env,counts)) do
        if p.source=="log" and p.matched=="name" and p.index and p.id and p.have and p.need and p.need>0 then
          live[p.index]=p
        end
      end
    end
    for _,o in ipairs(rows) do
      local label=o.name or o.text
      if label and label~="" then
        local link=o.link
        if o.kind=="object" and o.id and not W.hidden("object",o.id) then link={kind="object",id=o.id} end
        local item=o.kind=="item" and o.id
        local source=o.from and #o.from==1 and o.from[1]
        local amount=o.count or o.amount
        local p=live[o.n]
        local icon=item and itemIcon(item) or o.kind=="npc" and o.id and NS.CompendiumEncounterArt.icon(o.id) or nil
        local line={label=label,action=link,item=item or nil,icon=icon,
          value=p and p.id==o.id and (p.have.."/"..p.need) or amount and amount>1 and ("× "..amount) or nil}
        if source and source.name~=label then
          line.source=source.name
          line.sourceLink={kind=source.kind=="npc" and "creature" or source.kind,id=source.id}
        end
        detail.objectives[#detail.objectives+1]=line
      end
    end
  end
  header[#header+1]="Objectives"
  for _,o in ipairs(detail.objectives) do header[#header+1]=o end
  for _,boss in ipairs(row.bosses) do
    local b={label=boss.order..". "..boss.name,boss=boss,action=D.bossLink(boss),
      value=row.near[boss.order] and "Nearby" or boss.floorNo and "Floor "..boss.floorNo or "Boss"}
    detail.stops[#detail.stops+1]=b
    header[#header+1]=b
  end
  questStops(ctx,detail,index,row)
  -- A crowded route still exposes every target and every boss by name.
  for i=3,#detail.objectives do body[#body+1]=detail.objectives[i] end
  if #detail.stops>1 then
    body[#body+1]={label="Quest stops",section=true}
    for _,r in ipairs(detail.stops) do body[#body+1]=r end
  end
  if row.turn then
    body[#body+1]=finish
    if turnZone then body[#body+1]=turnZone end
  end
  if q then questRewards(body,q,env) end
  if row.text and row.text~="" then
    local lines,t={},""
    for word in row.text:gmatch("%S+") do
      if t~="" and #t+#word>(ctx.small and 43 or 54) then lines[#lines+1]=t t="" end
      t=t=="" and word or t.." "..word
    end
    if t~="" then lines[#lines+1]=t end
    -- Keep the quest instruction beside its pickup, leaving long text on
    -- the scrollable panel when it would displace the map and rewards.
    if #lines<=(ctx.small and 2 or 4) and (not ctx.small or #detail.stops<=1) then
      detail.summary=lines
    else
      body[#body+1]={label="Quest text",section=true}
      for _,s in ipairs(lines) do body[#body+1]=s end
    end
  end
  local listed={}
  for _,r in ipairs(header) do listed[r]=true end
  for _,r in ipairs(body) do if not listed[r] then header[#header+1]=r end end
  return detail
end
local function quests(ctx,v)
  local matches=findable(ctx,v,"Quest, giver, boss or zone")
  local env=NS.env()
  local reader=NS.Box.reader(env)
  local index=questIndex(ctx)
  local seen={}
  local function append(r)
    local id=r.quest
    if not id or seen[id] then return end
    seen[id]=true
    local q=NS.WikiQuest.linkedQuest(id,env)
    local start=index and index.starts[id] or r.item and r
    local status,reasons
    local stateEnv=NS.Model.gameWins(id,env) or env
    if q then status,reasons=NS.Rules.state(q,stateEnv) end
    local row={quest=id,key=id,q=q,label=r.questName or r.name,open={kind="quest",id=id},
      state=status or "unknown",status=status and NS.Box.stateWord(status,q.minLevel) or "Unknown",
      side=r.side or NS.WikiQuest.sideWord(q and q.side),sideKey=q and q.side or "both",
      level=r.level or q and q.level,minimum=r.minimum or q and q.minLevel,
      turn=r.turn or start and start.turn,turnLink=r.turnLink or start and start.turnLink}
    if reasons then
      row.reason=NS.Rules.stateLine(q,stateEnv,status,reasons)
      row.failed=reasons.failed
      if row.failed then row.status=row.reason end
    end
    if start then
      row.from,row.item=start.name,start.item
      row.giver={kind="item",id=start.item}
      row.where=start.boss
      if start.encounter then row.whereLink=link(ctx.id,"boss:"..start.encounter) end
    else
      row.from,row.giver=r.from,r.fromLink
      row.where,row.whereLink=r.startZone,r.startMap and {kind="place",id=r.startMap}
    end
    row.inside=index and index.inside[id]
    row.bosses=questBosses(index,row,q)
    local stops,names={},{}
    row.text=q and NS.Box.readerText(q.text,reader)
    row.tip={row.label,row.reason or row.status,row.side,row.text or ""}
    for _,boss in ipairs(row.bosses) do
      names[#names+1]=boss.name
      stops[#stops+1]=boss.order
      row.tip[#row.tip+1]=boss.order..". "..boss.name..(row.near[boss.order] and " (nearby)" or "")
    end
    if not matches(id,row.label,row.from,row.where,row.turn,row.side,row.status,row.reason,table.concat(names," ")) then return end
    row.xp=q and q.xp
    row.cells={row.level or "—",row.from or "Unknown"}
    row.cellActions={[2]=row.giver}
    if not ctx.small then row.cells[3]=row.where or "—" row.cellActions[3]=row.whereLink end
    row.cells[#row.cells+1]=row.xp or "—"
    row.cells[#row.cells+1]=row.side
    if not ctx.small then
      row.cells[6]=#stops>0 and table.concat(stops,", ") or "—"
      if #stops==1 then row.cellActions[6]=D.bossLink(row.bosses[1]) end
    end
    row.action=function()
      if ctx.state.quest==id then return ctx.activate(row.open) end
      ctx.state.quest,ctx.state.questFloor,ctx.state.questFloorFor=id,nil,nil
      ctx.refresh()
    end
    v.rows[#v.rows+1]=row
  end
  for _,s in ipairs(ctx.model.sections) do
    for _,r in ipairs(s.rows or {}) do append(r) end
  end
  for _,r in pairs(index and index.starts or {}) do append(r) end
  local pick=NS.CompendiumInstanceQuests.table(ctx,v)
  if pick then
    pick.selected=true
    v.detail=questDetail(ctx,pick,index,env)
  elseif v.filter.value=="" then v.empty="No instance quests recorded" end
  return v
end
-- A detail column does not need to format the whole loot list a second time.
local function sidebar(m)
  local view=NS.CompendiumModel.make({model={title=m.title,infobox=m.infobox,facts=m.facts}})
  return view.detail
end
-- The Loot and All drops pages share the guide's title strip, including on
-- direct loot links where WikiDungeon has supplied only a source-specific title.
local function lootTitle(ctx,v)
  local key=D.keyOf(ctx.id)
  local d=key and D.instances().byKey[key]
  if not d then return end
  v.title=d.name
  v.raid=d.kind=="raid"
  local normal,raids=D.landRows()
  for _,r in ipairs(d.kind=="raid" and raids or normal) do
    if r.key==key then
      v.subtitle=r.type..(r.zone and " · "..r.zone or "")
      v.headFacts={}
      local function add(label,x) if x then v.headFacts[#v.headFacts+1]={label,x} end end
      add("Levels",r.levelText and r.levelText:gsub(" to ","-"))
      add(r.bosses==1 and "Boss" or "Bosses",r.bosses)
      add("Players",r.players)
      break
    end
  end
end
local function portrait(npc,encounter,name)
  return NS.CompendiumEncounterArt.icon(npc,encounter,name)
end
local setOrder={[1]=1,[2]=2,[3]=3,[16]=4,[5]=5,[20]=5,[4]=6,[19]=7,[9]=8,[10]=9,[6]=10,[7]=11,[8]=12,[11]=13,[12]=14}
local function featuredSet(id,items,from,infobox,raid)
  local set=items and items.set(id)
  if not set then return end
  local K=rawget(_G,"KoboldDB")
  local world=K and K.part("World")
  local pieces,lines,trash={},{},{}
  for _,g in ipairs(infobox and infobox.groups or {}) do
    for _,r in ipairs(g.rows) do
      local npc=r.link and (r.link.variant or ""):match("^loot:n(%d+)$")
      if npc then trash[tonumber(npc)]=true end
    end
  end
  for _,piece in ipairs(set.items or {}) do
    local it=items.item(piece)
    if it and not W.hidden("item",piece) then pieces[#pieces+1]=it end
  end
  if #pieces==0 then return end
  table.sort(pieces,function(a,b)
    local x,y=setOrder[a.slot] or 99,setOrder[b.slot] or 99
    if x~=y then return x<y end
    return a.name<b.name
  end)
  local armour=pieces[1].class==4 and D.ARMOURS[pieces[1].subclass]
  for _,it in ipairs(pieces) do
    if it.class~=4 or D.ARMOURS[it.subclass]~=armour then armour=nil end
    local piece=it.id
    local bind=binding[it.bonding]
    local slot=D.SLOT_WORD[it.slot] or ""
    local row={label=it.name,item=piece,icon=it.icon or {item=piece},colour=colours[it.quality],
      slot=slot,bind=bind,boe=it.bonding==2,action={kind="item",id=piece},tip={it.name,slot,bind}}
    lines[#lines+1]=row
    local sources={}
    for _,src in ipairs(world and world.drops(piece) or {}) do
      local object=src.how=="object"
      local kind=object and "object" or "creature"
      if (src.how=="kill" or object) and src.id and not W.hidden(kind,src.id) then
        local name=object and (D.chestLabel(src.id) or NS.WikiData.objectName(src.id))
          or (not object and NS.WikiData.creatureName(src.id)) or (object and "Chest " or "Creature ")..src.id
        local boss=from[piece] and from[piece][kind..src.id]
        local rate=NS.DB.dropRate(piece,src.id,src.how,src,src)
        local target=boss and boss.action or {kind=kind,id=src.id}
        local source={label=name,value=W.pct(rate) or "Unknown",rate=rate or -1,action=target,
          boss=boss,boe=row.boe,trash=not (boss or object) and trash[src.id],
          icon=boss and boss.icon or object and "Interface\\Icons\\INV_Box_01" or nil}
        source.tip={name,boss and ("Open "..boss.label) or source.value}
        if src.label=="open-old" and rate then source.tip[#source.tip+1]="Original game rate, unconfirmed in Forever" end
        sources[#sources+1]=source
      end
    end
    table.sort(sources,function(a,b)
      if (not a.boss)~=(not b.boss) then return not not a.boss end
      if (not a.trash)~=(not b.trash) then return not a.trash end
      if a.rate~=b.rate then return a.rate>b.rate end
      return a.label<b.label
    end)
    local heading
    for _,source in ipairs(sources) do
      if source.trash and not heading then
        lines[#lines+1]={label=raid and "Raid Trash" or "Dungeon Trash",section=true,boe=row.boe}
        heading=true
      end
      lines[#lines+1]=source
    end
    if #sources==0 then row.noDrops=true end
  end
  local meta={"Set"}
  if armour then meta[#meta+1]=armour end
  meta[#meta+1]=#pieces..(#pieces==1 and " piece" or " pieces")
  return {title=set.name,lines=lines,set=id,meta=table.concat(meta," · ")}
end
local function resetLoot(state)
  state.lootTop,state.lootRight,state.lootCursor,state.scroll=nil,nil,nil,0
end
local function loot(ctx,v)
  lootTitle(ctx,v)
  local matches=findable(ctx,v,"Item, source, quest or slot","lootQuery")
  local change=v.filter.change
  v.filter.change=function(q) resetLoot(ctx.state) change(q) end
  v.columns=columns("Item",5.6,"Slot",2.4,"Bind",1,"Chance",1.6)
  local groups,counts,top,pack={},{},nil,nil
  local bossGroups={}
  local state,sets,options=ctx.state,{},{}
  local env,from=NS.env(),{}
  local _,source=D.variantOf(ctx.variant)
  local showShared=state.sharedLoot
  if showShared==nil then showShared=source~=nil end
  local function byChance(a,b)
    if a.rate==b.rate then
      if a.label==b.label then return a.item<b.item end
      return a.label<b.label
    end
    if a.rate<0 or b.rate<0 then return b.rate<0 end
    if state.ascending then return a.rate<b.rate end
    return a.rate>b.rate
  end
  local function collect(s,g)
    local encounter=g.encounter
    local name=g.name or g.title or "Drops"
    local head={label=name,head=true,colour=NS.Skin.C.wkTitle}
    if encounter then
      bossGroups[encounter]=false
      head.action=link(ctx.id,"boss:"..encounter)
      head.icon=portrait(g.npc,encounter,name)
      head.face=true
    elseif g.chest then
      head.action={kind="object",id=g.chest}
      head.icon="Interface\\Icons\\INV_Box_01"
    elseif g.npc and not W.hidden("creature",g.npc) then
      head.action={kind="creature",id=g.npc}
      head.icon=portrait(g.npc,nil,name)
      head.face=true
    end
    local rows,quests={},{}
    for _,r in ipairs(g.rows) do
      local it,items=itemRecord(r.item)
      if it and it.set and items.set then
        if not counts[it.set] then
          sets[#sets+1]=it.set
          counts[it.set]={total=0}
        end
        local seen=counts[it.set]
        if not seen[r.item] then seen.total,seen[r.item]=seen.total+1,true end
        if not top or seen.total>counts[top].total then top,pack=it.set,items end
        local src=s.link(r).source
        if src and src.id and encounter then
          from[r.item]=from[r.item] or {}
          from[r.item][src.holder..src.id]=head
        end
      end
      -- Cloth, food and shared world drops are still on All drops and in a
      -- source search. Keep the boss comparison focused on that boss's loot.
      if not r.world or showShared or v.filter.value~="" or r.class==12 then
        local label=r.name or ("Item "..r.item)
        local qid,_,note=D.questOfItem(r.item,ctx.model.questHome,env)
        if matches(label,g.title,r.bucket,r.arm,r.item,r.typeWord,r.slotWord,note) then
          local world=r.world and NS.WikiItem.isGear(r.class)
          local row={label=label,action=s.link(r),rate=not world and r.chance or -1}
          local slot,bind=gear(row,r,it)
          local chance=row.rate>=0 and W.pct(row.rate) or "—"
          if world then
            row.itemNote="Shared world drop. No individual chance is known."
            row.tip={label,slot,bind,row.itemNote}
          end
          row.cells={slot,bind,chance}
          if qid and note then
            row.quest={kind="quest",id=qid}
            row.note=note:gsub("^Needs · ",""):gsub("^Starts · ","Starts ")
            row.tip[#row.tip+1]=note
          end
          local dest=(qid or r.class==12) and quests or rows
          dest[#dest+1]=row
        end
      end
    end
    if #rows+#quests==0 then return end
    table.sort(rows,byChance)
    table.sort(quests,byChance)
    local group={head}
    for _,r in ipairs(rows) do group[#group+1]=r end
    if #quests>0 then
      group[#group+1]={label="Quest items",section=true}
      for _,r in ipairs(quests) do group[#group+1]=r end
    end
    groups[#groups+1]=group
    if encounter then bossGroups[encounter]=group end
  end
  for _,s in ipairs(ctx.model.sections) do
    if s.picker and (s.picker.name=="slot" or s.picker.name=="arm") then
      local key=s.picker.name
      if not options[key] then options[key]={selected=s.picker.selected} end
      for _,choice in ipairs(s.picker.options) do
        local label=choice.key=="all" and key=="slot" and "All slots" or choice.label
        table.insert(options[key],{label=label,value=choice.key==s.picker.selected and "Selected" or nil,
          action=function() resetLoot(state) W.pick(key,choice.key) end})
      end
    end
    for _,g in ipairs(s.groups or {}) do collect(s,g) end
    if s.loading then v.empty="Collecting drops…" elseif s.empty then v.empty=s.empty end
  end
  v.columns[4].action=function() state.ascending=not state.ascending resetLoot(state) ctx.refresh() end
  v.columns[4].active=true
  v.columns[4].desc=not state.ascending
  local function panel(label,key)
    v.tabs[#v.tabs+1]={label=label,active=state.lootPane==key,action=function()
      if state.lootPane==key then state.lootPane=nil else state.lootPane=key end
      ctx.refresh()
    end}
  end
  if top then panel("Sources","sources") end
  if #sets>1 then panel("Sets ("..#sets..")","sets") end
  local active=state.sharedLoot~=nil
  for _,key in ipairs({"slot","arm"}) do
    local sel=options[key] and options[key].selected
    if sel and sel~="all" then active=true end
  end
  -- A direct Loot link must still describe every encounter in the guide
  -- even if no source is known yet. Preserve empty search/filter results.
  if not (source or active or W.work()) and v.filter.value=="" then
    local bosses=D.bossRows(D.keyOf(ctx.id))
    if bosses and #bosses>#groups then
      groups={}
      for _,b in ipairs(bosses) do
        local group=bossGroups[b.id]
        if not group then
          local shared=group==false
          group={{label=b.name,head=true,face=true,icon=portrait(nil,b.id,b.name),action=link(ctx.id,"boss:"..b.id)},
            {label=shared and "Shared drops only" or "No drops recorded",empty=true,
              action=shared and link(ctx.id,"loot:b"..b.id) or nil}}
        end
        groups[#groups+1]=group
      end
    end
  end
  for _,group in ipairs(groups) do
    for _,r in ipairs(group) do
      r.index=#v.rows+1
      v.rows[r.index]=r
    end
  end
  if options.slot then panel(active and "Filters *" or "Filters","filters") end
  if state.lootPane=="filters" and options.slot then
    local lines={{label="Shared drops",value=showShared and "Shown" or "Hidden",action=function()
      resetLoot(state)
      if state.sharedLoot==nil then state.sharedLoot=not showShared else state.sharedLoot=nil end
      ctx.refresh()
    end,tip={"Include world drops","All drops and text searches include these regardless of this setting."}}}
    if active then
      lines[#lines+1]={label="Reset filters",action=function()
        resetLoot(state)
        state.sharedLoot=nil
        W.pickSet({arm="all",slot="all"})
      end}
    end
    for _,key in ipairs({"arm","slot"}) do
      for _,entry in ipairs(options[key] or {}) do lines[#lines+1]=entry end
    end
    v.detail={title="Loot filters",lines=lines}
  elseif state.lootPane=="sets" and #sets>1 then
    local lines={}
    for _,id in ipairs(sets) do
      local set=pack.set(id)
      if set then
        local piece=set.items and set.items[1]
        lines[#lines+1]={label=set.name,icon=piece and itemIcon(piece),
          tip={set.name,counts[id].total.." of "..#(set.items or {}).." pieces in the current sources"},action=function()
          state.lootSet,state.lootPane,state.lootSetTop=id,nil,nil
          ctx.refresh()
        end}
      end
    end
    v.detail={title="Item sets",lines=lines}
  elseif top and state.lootPane~="sources" then
    v.detail=featuredSet(counts[state.lootSet] and state.lootSet or top,pack,from,ctx.model.infobox,v.raid)
  end
  if not v.detail then
    v.detail=sidebar(ctx.model)
    for _,line in ipairs(v.detail and v.detail.lines or {}) do
      if type(line)=="table" and type(line.action)=="table" and line.action.variant then
        local _,src=D.variantOf(line.action.variant)
        local kind,id=(src or ""):match("^([bno])(%d+)$")
        id=tonumber(id)
        if kind=="b" then line.icon=portrait(nil,id,line.value)
        elseif kind=="n" then line.icon=portrait(id,nil,line.value)
        elseif kind=="o" then line.icon="Interface\\Icons\\INV_Box_01" end
        line.tip=line.value
        line.label=line.value
        line.value=nil
      end
    end
  end
  NS.CompendiumLoot.mount(ctx,v,groups)
  return v
end
-- Thousands of source lines can be present in a large raid. Resolve item
-- art, links and formatted cells only when the shell actually shows a row.
local dropProxy={__index=function(p,key)
  local row=rawget(p,"drawn")
  if not row then
    local r,grid=p.record,p.grid
    local source=grid.link(r,"sourceName")
    if source and source.dropSource then
      local pick=source.dropSource
      source=function()
        grid.state.scroll,grid.state.dropScope=0,pick
        grid.state.revealDrop=r.key
        NS.Redesign.refresh()
      end
    end
    row={label=r.name,item=r.item,icon=itemIcon(r.item),colour=colours[r.quality],
      cells={r.sourceName,r.method,W.pct(r.chance) or "—"},action=grid.link(r,"name"),
      cellActions={source},tip={r.name,r.sourceName,r.method,W.pct(r.chance) or "Unknown or shared rate"}}
    row.itemNote=r.sourceName.." · "..r.method.." · "..(W.pct(r.chance) or "Unknown or shared rate")
    if grid.wide then
      row.cells[4],row.cells[5],row.cells[6]=r.kind,r.itemLevel or "—",r.reqLevel or "—"
    end
    if grid.quest then
      local n=#row.cells+1
      row.cells[n]=r.related or "—"
      if r.questID then row.cellActions[n]=grid.link(r,"related") end
    end
    if r.related then row.tip[#row.tip+1]=r.related end
    p.drawn=row
  end
  return row[key]
end}
-- Repainting a sorted list or typing in search should not re-sort 6,000
-- records. The native job owns the immutable input list. A new job, visit or
-- column layout gets a new cache. Neither cache nor controls enter saved data.
local dropGrids=setmetatable({},{__mode="k"})
local function orderedDrops(s,state,wide,quest)
  local rows=s.rows
  local g=dropGrids[rows]
  if not g or g.state~=state or g.wide~=wide or g.quest~=quest or #g.base~=#rows then
    g={state=state,wide=wide,quest=quest,base={},link=s.link}
    for i,r in ipairs(rows) do
      g.base[i]=setmetatable({record=r,key=r.key,grid=g},dropProxy)
    end
    dropGrids[rows]=g
  end
  local key=state.dropSort
  if not key then return g.base end
  if g.key==key and g.desc==state.dropDesc then return g.sorted end
  -- Many entries have the same source, method or chance. Sort distinct
  -- values once, preserve the incoming quest priority on ties, keep missing
  -- values last in both directions and never alter the shared records.
  local buckets,values,none={},{},{}
  for _,p in ipairs(g.base) do
    local value=p.record[key]
    local bucket=none
    if value~=nil then
      bucket=buckets[value]
      if not bucket then
        bucket={}
        values[#values+1]=value
        buckets[value]=bucket
      end
    end
    bucket[#bucket+1]=p
  end
  table.sort(values)
  local sorted={}
  for i=1,#values+1 do
    local k=state.dropDesc and #values-i+1 or i
    for _,r in ipairs(buckets[values[k]] or none) do sorted[#sorted+1]=r end
  end
  g.key,g.desc,g.sorted=key,state.dropDesc,sorted
  return sorted
end
local function allDrops(ctx,v)
  lootTitle(ctx,v)
  findable(ctx,v,"Item, source, method or quest","dropQuery")
  local state=ctx.state
  local search=NS.Names.fold(v.filter.value) or ""
  v.cursorKey=table.concat({"drops",search,state.dropHow or "",state.dropScope or "",state.dropSort or "",
    state.dropDesc and "desc" or "asc"},"|")
  local function choose(key,value)
    state[key]=value
    state.scroll=0
    ctx.refresh()
  end
  local wide=not ctx.small
  local quest=wide or not state.dropPanel
  v.columns=columns("Item",4.8,"Source",3.4,"Method",1.45,"Chance",1.55)
  if wide then
    for _,col in ipairs(columns("Type",1.9,"iLvl",.88,"Req.",.88)) do v.columns[#v.columns+1]=col end
  end
  if quest then v.columns[#v.columns+1]={label="Quest",width=4} end
  local sortKeys={Item="name",Source="sourceName",Method="method",Chance="chance",Type="kind",
    iLvl="itemLevel",["Req."]="reqLevel",Quest="related"}
  for _,col in ipairs(v.columns) do
    local key=sortKeys[col.label]
    col.active,col.desc=state.dropSort==key,state.dropDesc
    if key=="chance" then col.tip={"Drop chance","A dash means the chance is unknown or shared.",
      "Quest drops depend on eligibility."} end
    col.action=function()
      local desc=key=="chance" or key=="itemLevel" or key=="reqLevel"
      if state.dropSort==key then
        if state.dropDesc~=desc then state.dropDesc=nil choose("dropSort",nil) return end
        state.dropDesc=not desc
      else state.dropDesc=desc end
      choose("dropSort",key)
    end
  end
  for _,s in ipairs(ctx.model.sections) do
    if s.key=="drops" then
      if s.loading then v.empty="Collecting drops…" end
      local a=s.acquisition
      if a then
        v.tabs[#v.tabs+1]={label=(state.dropHow or state.dropScope) and "Filters *" or "Filters",
          active=state.dropPanel,action=function() state.dropPanel=not state.dropPanel ctx.refresh() end}
        local function reset()
          state.dropHow,state.dropScope,state.dropQuery=nil,nil,nil
          state.dropDesc,state.dropSort=nil,nil
          choose("scroll",0)
        end
        if state.dropScope or state.dropHow or state.dropSort or search~="" then
          v.tabs[#v.tabs+1]={label="Reset",action=reset}
        end
        if state.dropPanel then
          local lines={"Method"}
          local function option(k,x)
            local value=x.key
            local flag=(state[k] or "all")==value
            lines[#lines+1]={label=x.name,value=flag and "Selected" or nil,action=function()
              if value=="all" then choose(k,nil) else choose(k,value) end
            end}
          end
          for _,m in ipairs(a.methods) do option("dropHow",m) end
          lines[#lines+1]="Type or source"
          for _,f in ipairs(a.filters) do option("dropScope",f) end
          v.detail={title="Drop filters",lines=lines}
          v.detailWidth=wide and .25 or .33
        end
      end
      local rows=s.rows and orderedDrops(s,state,wide,quest) or {}
      if not (state.dropHow or state.dropScope) and search=="" then v.rows=rows
      else
        for _,p in ipairs(rows) do
          local r=p.record
          if (not state.dropHow or state.dropHow==r.how)
              and (not state.dropScope or (r.belongs and r.belongs[state.dropScope]))
              and (search=="" or (r.search or ""):find(search,1,true)) then
            v.rows[#v.rows+1]=p
          end
        end
      end
    end
  end
  if state.revealDrop then
    for i,p in ipairs(v.rows) do
      if p.key==state.revealDrop then
        state.shellCursor,state.shellTarget,state.shellQuery=i,p.key,v.cursorKey
        state.scroll=math.max(0,i-3)*v.rowHeight
        break
      end
    end
    state.revealDrop=nil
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
-- The boss page keeps the instance's source/actor IDs attached to every
-- action. Distinct casts named alike can have different descriptions.
local function castPreview(v,ctx,deck)
  if #deck==0 then return end
  local cols=NS.WikiCreature.CAST_COLUMNS
  deck.index=1
  for i,row in ipairs(deck) do
    local r=row.cast
    local data=NS.CompendiumBossCasts[row.spell] or {}
    row.castName=row.label=="Spell "..row.spell and data[1] or row.label
    row.castIcon=r.castIcon or data[2]
    row.icon=row.castIcon or {spell=row.spell}
    row.castEffect=r.effect or data[5]
    local meta={}
    local cast,school=cols[3].text(r),cols[2].text(r)
    if cast and cast~=W.noData() then meta[#meta+1]=cast=="instant" and "Instant" or cast end
    if school and school~=W.noData() then meta[#meta+1]=school end
    if data[3] then meta[#meta+1]=data[3].." yd range" end
    if data[4] then
      local span=data[4]%60==0 and (data[4]/60).." min" or data[4].." s"
      meta[#meta+1]="Lasts "..span
    end
    if #meta==0 then meta[1]="Spell "..row.spell end
    row.castMeta=table.concat(meta," · ")
    row.castTip={row.castName,row.castMeta,(row.caster or v.title).." · Spell "..row.spell,row.castEffect}
    local key=row.action.variant..":"..row.spell
    if ctx.state.castKey==key then deck.index=i end
    row.preview=function()
      ctx.state.castKey=key
      ctx.refresh()
    end
  end
  local row=deck[deck.index]
  row.selected=true
  local facts=W.spellFacts(row.spell)
  local text=facts and facts.text
  if type(text)~="string" or text=="" or text:find("$",1,true) then text=row.castEffect end
  deck.description=text or "No description recorded for this spell."
  deck.meta=row.castMeta
  v.casts=deck
end

local function bossHeader(ctx,v,place,id,rail)
  local npc=rail.npc
  local kind=place.kind=="raid" and "Raid boss" or "Boss"
  local species,source
  if npc then species,source=NS.WikiData.creatureType(npc) end
  if species then kind=kind.." · "..(source=="~" and "~" or "")..species end
  v.headline=kind.." · "..place.name
  v.icon=NS.CompendiumEncounterArt and NS.CompendiumEncounterArt.icon(npc,id,v.title) or npcIcon(npc)
  v.headFacts={}
  local function fact(label,value)
    if value then v.headFacts[#v.headFacts+1]={label,tostring(value)} end
  end
  for _,line in ipairs(v.detail.lines) do
    if type(line)=="table" and line.value then
      if line.label=="Level" then fact("Level",line.value)
      elseif line.label=="Health" then fact("HP",line.value) end
    end
  end
  if npc then
    -- Reuse the page model's cached actor facts, never infer damage from HP.
    local C=NS.WikiCreature
    local extra=C.extra(NS.WikiData.creature(npc,{side=C.side()}))
    local measured,original=C.measured(extra),C.original(extra)
    local melee=D.melee(npc,measured)
    fact("Damage",melee and melee:gsub(" a hit$",""):gsub(" to ","–"))
    if original and original.armor then fact("Armor","~"..original.armor) end
  end
  local bosses=D.bossRows(place.key)
  for i,b in ipairs(bosses) do
    if b.id==id and #bosses>1 then
      local function neighbour(label,target)
        if target and target.id then
          v.tabs[#v.tabs+1]={label=label,tip={target.name},action=link(ctx.id,"boss:"..target.id)}
        end
      end
      v.headIndex="Boss "..i.." of "..#bosses
      neighbour("< Previous",bosses[i-1])
      v.tabs[#v.tabs+1]={label=v.headIndex,active=true}
      neighbour("Next >",bosses[i+1])
      break
    end
  end
  if #bosses==1 then
    local reset,players=D.lockout(place.map,place.kind)
    fact("Players",players)
    fact("Lockout",reset)
  end
end

local function nearby(v,key,id,env,addQuest)
  local data=NS.CompendiumStopsData
  local rows=data and data.monsters[id]
  if not rows then return end
  local byId={}
  for _,entry in ipairs(rows) do
    local npc,count,estimated=unpack(entry)
    local name=NS.WikiData.creatureName(npc)
    if name and not W.hidden("creature",npc) then
      local face=NS.CompendiumEncounterArt and NS.CompendiumEncounterArt.icon(npc) or npcIcon(npc)
      local watch=data.watch and data.watch[npc]
      v.monsters[#v.monsters+1]={label=name,npc=npc,count=count,icon=face,action={kind="creature",id=npc},
        tip={name,"~"..count.." nearby spawn points in original data",estimated and "Floor estimated from map position." or "Grouped by the nearest boss.",watch}}
      byId[npc]=name
    end
  end
  -- A nearby objective is useful, but it must never look like a boss drop.
  if not next(byId) then return end
  local world=KoboldDB.part("World")
  for _,qid in ipairs(D.questIds(key,env)) do
    local q=NS.WikiQuest.linkedQuest(qid,env)
    for _,o in ipairs(q and q.objectives or {}) do
      local actor=o.kind=="npc" and byId[o.id]
      if o.kind=="item" and world and not W.hidden("item",o.id) then
        for _,src in ipairs(world.drops(o.id) or {}) do
          if src.how=="kill" and byId[src.id] then actor=byId[src.id] break end
        end
      end
      if actor then addQuest(qid,nil,"Nearby · "..actor) break end
    end
  end
end

local function encounter(ctx,v)
  local _,id=D.variantOf(ctx.variant)
  local key=D.keyOf(ctx.id)
  local place=key and D.instances().byKey[key]
  local rail=ctx.model.encounter
  if not (place and rail) then return NS.CompendiumModel.make(ctx) end
  v.detail=sidebar(ctx.model) or {title=v.title,lines={}}
  v.monsters,v.dropGroups,v.related,v.notes={},{},{},{}
  local env,deck,added=NS.env(),{},{}
  bossHeader(ctx,v,place,id,rail)
  local function addQuest(qid,action,source)
    if added[qid] then return end
    local q=NS.WikiQuest.linkedQuest(qid,env)
    if not q then return end
    added[qid]=true
    local level=q.level and q.level>0 and q.level or "—"
    local name=NS.WikiQuest.questName(qid,env)
    local objective=NS.WikiQuest.firstObjective(q,env)
    local side=NS.WikiQuest.sideWord(q.side)
    local where=source and side.." · "..source or side
    local label=level.."   "..name
    if source then label=label.." · Nearby" end
    local row={label=label,sub=objective or q.text,quest=qid,nearby=source,side=q.side,
      action=action or {kind="quest",id=qid},cells={},
      tip={name,where,q.text or objective or ""}}
    if q.side and env.side and (q.side=="A" or q.side=="H") and q.side~=env.side then row.colour={.75,.68,.54} end
    v.related[#v.related+1]=row
  end
  local methods={}
  local function drop(r,row,g)
    local key=r.how or "kill"
    if r.holderKind=="object" then key="chest" end
    if not methods[key] then
      local title=({kill="Drops",chest="Chests",skin="Skinning",pick="Pickpocket"})[key] or g.title or "Other"
      methods[key]={key=key,label=title,rows={}}
      v.dropGroups[#v.dropGroups+1]=methods[key]
    end
    local slot,bind=gear(row,r)
    local source=r.sourceName or g.title or v.title
    row.cells={slot,bind,W.pct(r.chance) or "Unknown chance"}
    row.source,row.chance,row.slot,row.bind=source,r.chance,slot,bind
    row.reqLevel,row.itemLevel=r.reqLevel,r.itemLevel
    row.itemNote=source.." · "..row.cells[3]..(row.itemNote and " · "..row.itemNote or "")
    row.tip[#row.tip+1]=source
    local group=methods[key]
    if group.holder and group.holder~=r.holder then group.shared=true end
    group.holder=r.holder or group.holder
    local rows=group.rows
    rows[#rows+1]=row
  end
  if ctx.model.lead then
    v.notes[1]={label="Encounter notes",cells={"Hover to read"},tip={v.title,ctx.model.lead}}
  end
  for _,s in ipairs(ctx.model.sections) do
    if s.kind=="map" then
      v.detail.map=s.map
      floors(v,s.picker)
    elseif s.headLink then
      v.notes[#v.notes+1]={label=s.title,cells={s.headLink.text or ""},action=s.headLink,tip={s.title,s.text or s.note}}
    end
    if s.picker and s.picker.name=="actor" then
      v.actors={}
      for _,o in ipairs(s.picker.options) do
        local on=o.key==s.picker.selected or not s.picker.selected and o.key=="all"
        local opt={label=o.label,cells={on and "Selected" or "Show abilities"},selected=on,all=o.key=="all",tip={o.label},
          action=function() W.pick("actor",o.key) end}
        v.actors[#v.actors+1]=opt
        v.notes[#v.notes+1]=opt
      end
    end
    if s.kind=="list" then
      for _,g in ipairs(s.groups or {{rows=s.rows}}) do
        for _,r in ipairs(g.rows or {}) do
          local row=NS.CompendiumModel.row(s,r)
          row.label=r.name or row.label
          if r.spell then
            row.spell=r.spell
            row.action={kind="spell",id=r.spell,variant="actor:"..r.actor}
            row.cast,row.caster=r,g.title
            deck[#deck+1]=row
          elseif r.item then drop(r,row,g)
          elseif r.quest then addQuest(r.quest,row.action)
          else v.notes[#v.notes+1]=row end
        end
      end
    end
  end
  nearby(v,key,id,env,addQuest)
  castPreview(v,ctx,deck)
  if #v.dropGroups>0 then
    local matches=findable(ctx,v,"Filter drops","bossQuery")
    local change=v.filter.change
    v.filter.change=function(text)
      ctx.state.drops,ctx.state.showNotes=nil,nil
      change(text)
    end
    for _,g in ipairs(v.dropGroups) do
      g.filtered={}
      for _,row in ipairs(g.rows) do
        if matches(row.label,row.item,row.slot,row.bind,row.source,g.label) then
          g.filtered[#g.filtered+1]=row
        end
      end
    end
  end
  for _,line in ipairs(v.detail.lines) do
    if type(line)=="table" and (line.value or line.action) then v.notes[#v.notes+1]=line end
  end
  local function append(rows)
    for _,row in ipairs(rows) do v.rows[#v.rows+1]=row end
  end
  for _,g in ipairs(v.dropGroups) do append(g.rows) end
  append(v.related)
  append(deck)
  append(v.notes)
  append(v.monsters)
  return NS.CompendiumBoss.page(ctx,v)
end
-- The floor map and quest thumbnails use the same collision handling.
spaceMarks=NS.CompendiumGuide.spaceMarks
local masthead=NS.CompendiumGuide.masthead
local function stopCasts(ids)
  local rows,seen={},{}
  for _,id in ipairs(ids) do
    if id and not W.hidden("creature",id) then
      for _,r in ipairs(D.castsOf(id)) do
        if not seen[r.spell] then
          seen[r.spell]=true
          local facts=W.spellFacts(r.spell) or {}
          local data=NS.CompendiumBossCasts[r.spell] or {}
          local cols=NS.WikiCreature.CAST_COLUMNS
          local meta={}
          if #ids>1 then meta[#meta+1]=NS.CompendiumStopsData.names[id] or NS.WikiData.creatureName(id) end
          local function part(s) if s and s~=W.noData() then meta[#meta+1]=s end end
          part(cols[3].text(r))
          part(cols[2].text(r))
          local range=facts.maxRange or data[3]
          if range and range>0 then part(range.." yd range") end
          if data[4] and data[4]>0 then part("Lasts "..data[4].." s") end
          local effect=facts.text
          if not effect or effect=="" or effect:find("$",1,true) then effect=data[5] or r.effect end
          local text=table.concat(meta," · ")
          local label=r.name or data[1] or ("Spell "..r.spell)
          rows[#rows+1]={label=label,spell=r.spell,icon=r.castIcon or data[2] or {spell=r.spell},meta=text,
            action={kind="spell",id=r.spell,variant="actor:"..id},effect=effect,tip={label,text,effect or ""}}
        end
      end
    end
  end
  return rows
end
local function monsterRows(ctx,v,p,nearby)
  local state=ctx.state
  local watch=NS.CompendiumStopsData.watch
  p.warn=state.warn
  p.all=state.showAll or nearby==nil
  local function add(id,n,estimate)
    local name=NS.WikiData.creatureName(id)
    if not name or W.hidden("creature",id) then return end
    local note
    if p.all then
      note=n and n.." recorded location"..(n==1 and "" or "s").." in this instance" or "Recorded in this instance"
    else
      note="~"..n.." original spawn"..(n==1 and "" or "s").." nearest this stop"
      if estimate then note=note.." · Estimated floor" end
    end
    local m={id=id,label=name,points=n,watch=watch[id],note=note,selected=state.monster==id,
      icon=NS.CompendiumEncounterArt.icon(id,nil,name),action={kind="creature",id=id},
      tip={name,note,watch[id] or "Click to inspect abilities"}}
    m.preview=function()
      state.monster=not m.selected and id or nil
      state.focusMonster=not m.selected
      ctx.refresh()
    end
    if m.selected then
      p.picked=m
      local measured=NS.WikiCreature.measured({combat=NS.WikiData.cp("combat",id)})
      local kind=NS.WikiData.cp("kind",id) or {}
      local npc=NS.WikiClassData.npc(id)
      local level=W.levels(kind.lv_lo or (npc and npc.minLevel),kind.lv_hi or (npc and npc.maxLevel))
      local info={kind.type or "Creature"}
      if level then info[#info+1]="Lv "..level end
      if measured.healthBox then info[#info+1]=measured.healthBox.." HP" end
      local melee=D.melee and D.melee(id,measured) or measured.melee
      if melee then info[#info+1]=melee end
      m.meta=table.concat(info," · ")
      m.spells=stopCasts({id})
    end
    if m.watch then
      p.warning=function() state.warn=not state.warn ctx.refresh() end
    end
    p.monsters[#p.monsters+1]=m
    p.rows[#p.rows+1]=m
  end
  if p.all then
    for _,r in ipairs(v.monsters or {}) do add(r.id,v.map and r.points or nil) end
  else
    for _,r in ipairs(nearby) do add(r[1],r[2],r[3]) end
  end
  if nearby and v.monsters and #v.monsters>0 then
    p.showAll=function()
      state.showAll=not p.all
      state.monster,state.previewScroll=nil,0
      ctx.refresh()
    end
  end
end
local function stopGear(r,b)
  local it=itemRecord(r.item)
  if not it or r.world or (it.class~=2 and it.class~=4) or (it.quality or 0)<2 then return end
  local row={label=r.name or it.name,action=D.bossSource(b,r),holder=b.npc,source=b.name,chance=r.chance}
  row.slot,row.bind=gear(row,r,it)
  row.rate=W.pct(row.chance) or "—"
  if row.itemNote then row.rate=row.rate.."*" end
  row.tip[#row.tip+1]=b.name
  return row
end
local function preview(ctx,v,row)
  local b=row.boss
  local door=row.order==0
  local p={title=b.name,order=b.order,icon=row.icon,rows={},spells={},monsters={},numbers={},open=row.action}
  local previous,nextRow=v.byOrder[b.order-1],v.byOrder[b.order+1]
  if previous then p.previous,p.previousTip=previous.preview,previous.tip end
  if nextRow then p.next,p.nextTip=nextRow.preview,nextRow.tip end
  local nearby
  local function add(label,value,action,icon,item)
    local r={label=label,cells={value},action=action,icon=icon,item=item,tip={label,value or ""}}
    p.rows[#p.rows+1]=r
    return r
  end
  if door then
    p.openLabel="Entrance zone"
    local e=v.entrance
    p.subtitle=e.zone or e.label or "Entrance"
    if e.x and e.y then p.subtitle=p.subtitle..string.format(" · %.1f, %.1f",e.x,e.y) end
    nearby=row.position and row.position.monsters
    p.drops=add("Loot",nil,link(ctx.id,"loot"))
  else
    local kind=b.npc and NS.WikiData.cp("kind",b.npc) or {}
    local level=b.level or W.levels(kind.lv_lo,kind.lv_hi)
    local about={ctx.model.tag=="Raid" and "Raid boss" or "Boss"}
    if kind.type then about[#about+1]=kind.type end
    if b.floorNo and #v.floors>1 then about[#about+1]="Floor "..b.floorNo end
    p.subtitle=table.concat(about," · ")
    if level then p.numbers[#p.numbers+1]={"Level",level} end
    if b.health then p.numbers[#p.numbers+1]={"HP",b.health} end
    if b.melee then
      p.numbers[#p.numbers+1]={"Damage",(b.melee:gsub(" a hit$",""):gsub(" to ","-"))}
      p.damageNote="Recorded melee damage per hit"
    end
    p.openLabel="Boss details"
    add("Boss details",b.place,row.action,row.icon)
    if b.item then
      local label=b.featured:gsub("^Formula: Enchant Weapon %- ","Enchant: ")
      p.featured=add(label,W.pct(b.chance) or "—",{kind="item",id=b.item,source=b.featuredFrom},itemIcon(b.item),b.item)
      local it=itemRecord(b.item)
      p.featured.colour=it and colours[it.quality]
    end
    if b.id then p.drops=add("All drops",b.count and tostring(b.count),link(ctx.id,"loot:b"..b.id)) end
    local members=b.members and #b.members>0 and b.members or {b.npc}
    p.spells=stopCasts(members)
    for _,spell in ipairs(p.spells) do p.rows[#p.rows+1]=spell end
    nearby=NS.CompendiumStopsData.monsters[b.id]
  end
  monsterRows(ctx,v,p,nearby)
  NS.CompendiumGuideRoute.decorate(ctx,v,p,stopCasts,stopGear)
  return p
end
local function guide(ctx,v)
  v.columns=columns("Encounter",5,"Level",1.2,"Floor",1.4)
  v.empty="No encounters recorded"
  v.encounters=v.rows
  local state=ctx.state
  local roster
  v.byOrder,v.floors={},{}
  for _,s in ipairs(ctx.model.sections) do
    local embed=s.kind=="map" and s.map.embed
    if embed and embed.title=="Bosses" and embed.rows then
      roster=embed
      v.monsters=embed.monsters
      if not state.encounter then state.encounter=embed.inside end
    end
    if s.kind=="map" and s.map.art then
      -- Keep the map model unchanged. An entry mark belongs to this view only.
      v.map={}
      for k,x in pairs(s.map) do if k~="embed" then v.map[k]=x end end
      v.map.marks={}
      for i,m in ipairs(s.map.marks or {}) do v.map.marks[i]=m end
      local before=#v.tabs
      local picker=s.picker
      if embed and picker then
        local options={}
        for _,o in ipairs(picker.options or {}) do
          if tonumber(o.key) then options[#options+1]=o end
        end
        picker={selected=picker.selected,name=picker.name,onPick=picker.onPick,options=options}
      end
      floors(v,picker,ctx)
      for i=before+1,#v.tabs do
        local tb=v.tabs[i]
        local activate=tb.action
        tb.guideFloor=true
        tb.action=function()
          state.monster,state.floorZoom,state.focusMonster=nil,nil,nil
          activate()
        end
        v.floors[#v.floors+1]=tb
      end
      for i,o in ipairs(picker and picker.options or {}) do
        if o.label:lower():match("minimap") then v.floors[i].label="Minimap" end
        v.floors[i].tip={v.floors[i].label}
      end
    elseif s.title=="Monsters" then v.monsters=s.rows
    elseif s.kind=="list" and s.title=="Bosses" and not roster then roster=s end
  end
  local function selectStop(row)
    local b=row.boss
    state.encounter,state.previewScroll=b.id,0
    state.monster,state.focusMonster,state.guideTrash,state.lastEnemy=nil,nil,nil,nil
    local f=v.map and v.map.floor
    local stop=f and (b.floorNo or (b.floors and b.floors[f] and f))
    if f and not stop and b.floors then
      for i=1,#v.floors do if b.floors[i] then stop=i break end end
    end
    if stop and stop~=f then
      state.floorZoom=nil
      W.pick("mapChoice",{floor=stop,id=b.id})
    else
      if v.map and state.floorZoom then
        for _,m in ipairs(v.map.marks) do
          if m.text==b.order then
            state.floorZoom.cx,state.floorZoom.cy=m.x,m.y
            break
          end
        end
      end
      ctx.refresh()
    end
  end
  if v.entrance then
    local position=NS.CompendiumStopsData.doors[D.keyOf(ctx.id)]
    local door={label="Entrance",order=0,position=position,icon=v.icon,
      boss={id=0,name="Entrance",order=0,floorNo=position and position.floor},
      tip={"Entrance",v.entrance.zone or "View the entrance"}}
    for _,t in ipairs(v.tabs) do if t.label=="Entrance" then door.action=t.action end end
    door.preview=function() selectStop(door) end
    v.doorStop,v.byOrder[0]=door,door
    if state.encounter==0 then v.chosen=door end
    if position and v.map and position.floor==(v.map.floor or 1) and not v.map.art.fallback then
      v.map.marks[#v.map.marks+1]={text=0,x=position.x,y=position.y,unsure=position.estimated}
    end
  end
  for _,rec in ipairs(roster and roster.rows or {}) do
    local b=rec.boss or rec
    local target=D.bossLink(b)
    local row={label=b.order..". "..b.name,cells={b.level or "—",b.floorNo or (rec.boss and rec.floor) or (b.floor~="not placed" and b.floor) or "—"},
      selected=state.encounter==b.id,tip={b.name,b.place or "Position unknown","Click to inspect · Double-click for details"}}
    row.order,row.boss,row.icon=b.order,b,NS.CompendiumEncounterArt.icon(b)
    v.byOrder[b.order]=row
    if b.id==state.encounter then v.chosen=row end
    row.preview=function() selectStop(row) end
    if target then row.action=function()
      if not state.guideTrash then state.encounter=b.id end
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
  if not v.map then
    v.subtitle="Floor art unavailable · "..(v.subtitle or "")
    v.detail=sidebar(ctx.model)
    v.chosen=v.chosen or v.rows[1]
  elseif not v.chosen then
    local f=v.map.floor or 1
    for _,r in ipairs(v.rows) do
      if r.boss.floorNo==f then v.chosen=r break end
      if r.boss.floors and r.boss.floors[f] then v.chosen=v.chosen or r end
    end
    if not v.chosen and v.doorStop and v.doorStop.position and v.doorStop.position.floor==f then
      v.chosen=v.doorStop
    end
    if not v.chosen then
      if #v.floors<2 then v.chosen=v.rows[1] or v.doorStop
      else v.empty="No stops marked on this floor. Pick a boss above." end
    end
  end
  if v.map or #v.rows>0 then
    if v.chosen then v.chosen.selected=true v.preview=preview(ctx,v,v.chosen) end
    v.customKey="instances"
    v.custom=function(host,w,h) NS.CompendiumGuide.paint(host,w,h,ctx,v) end
  end
  return v
end

NS.Redesign.register("Instances",function(ctx)
  local m=ctx.model
  if not m or not m.sections or #m.sections==0 then return NS.CompendiumModel.make(ctx) end
  local rec=ctx.id and D.instances().byKey[D.keyOf(ctx.id)]
  local v={title=m.title,subtitle=m.sub,rows={},tabs={},icon=guideIcon(rec or m),rowHeight=22}
  if ctx.kind=="dungeons" then return directory(ctx,v) end
  local variant=D.variantOf(ctx.variant)
  local active
  for _,t in ipairs(m.tabs or {}) do if t.cur then active=t.key end end
  local id=ctx.id
  if active=="map" and not m.infobox then lootTitle(ctx,v) end
  local function backInside()
    ctx.state.door=nil
    local current=W.current()
    if active=="map" and not variant and current.id==id and current.tab=="map" then return ctx.refresh() end
    return ctx.activate(link(id,nil,"overview"))
  end
  v.tabs={
    {label="Guide",active=not variant and (active=="overview" or active=="map"),action=backInside},
    {label="Loot",active=variant=="loot",action=link(id,"loot")},
    {label="Quests",active=active=="quests",action=link(id,nil,"quests")},
  }
  if variant=="loot" or active=="drops" then
    v.tabs[#v.tabs+1]={label="All drops",active=active=="drops",action=link(id,nil,"drops")}
  end
  local door=m.infobox and m.infobox.picture
  if not (door and door.map and door.preview=="door") then
    local p=rec and rec.entrance
    local zone=p and D.zoneName(p.map)
    door=p and {map=p.map,x=p.x,y=p.y,preview="door",zone=zone,label=zone or "Entrance"}
  end
  v.entrance=door
  if variant=="loot" or variant=="boss" or active=="quests" or active=="drops" then
    if variant=="loot" then loot(ctx,v)
    elseif variant=="boss" then encounter(ctx,v)
    elseif active=="quests" then quests(ctx,v)
    else allDrops(ctx,v) end
    if door and door.map then
      v.tabs[#v.tabs+1]={label="Entrance",action=function() NS.WikiMap.show(door) end}
    end
    masthead(ctx,v,door)
    return v
  end
  masthead(ctx,v,door)
  if door and door.map then
    v.tabs[#v.tabs+1]={label="Entrance",active=ctx.state.door,action=ctx.state.door and backInside or function()
      ctx.state.door=true
      ctx.refresh()
    end}
    if ctx.state.door then
      -- This is the destination already. Clicking the outdoor map should
      -- enlarge it without replacing the saved interior floor selection.
      local outside={zone=door.zone,label=door.label,map=door.map,x=door.x,y=door.y}
      v.detailWidth=ctx.small and .5 or .55
      v.detail={title=door.zone or "Entrance",map=outside,lines={
        {label="Show on map",action=function() NS.WikiMap.show(door) end},
        {label="Explore zone",action={kind="place",id=door.map}}
      }}
      v.columns=columns("Travel",2,"Details",3)
      local side=sidebar(m)
      for _,line in ipairs(side and side.lines or {}) do
        if type(line)=="table" then v.rows[#v.rows+1]=line end
      end
      -- An embedded Map visit intentionally has no infobox. Use the same
      -- entrance record without opening a second visit or losing its floor.
      if #v.rows==0 then
        v.rows[1]={label="Zone",cells={door.zone or "Entrance"},action={kind="place",id=door.map}}
        if door.x and door.y then
          v.rows[#v.rows+1]={label="At",cells={string.format("%.1f, %.1f",door.x,door.y)}}
        end
        v.rows[#v.rows+1]={label="Return inside",cells={m.title},action=backInside}
      end
      v.scroll=0
      return v
    end
  end
  return guide(ctx,v)
end)
