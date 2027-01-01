-- Class-specific search and previews over the asynchronous WikiClass scan.
-- Keep visit state scalar. The cache owns only the most recent list, never a visit.
local NS=KoboldsCandleNS
local V={}
local Sets=NS.CompendiumClassSets
NS.CompendiumClassViews=V
local last,records,slots,lastSide
local colours={}
local function filter(ctx,v,hint)
  local s=ctx.state
  v.filter={value=s.listQuery or "",placeholder=hint,change=function(text)
    s.listQuery,s.scroll,s.shellTarget,s.shellCursor,s.pathQuery,s.galleryTop,s.groupTop=text,0,nil,nil,nil,nil,nil
    s.setPeek=nil
    ctx.refresh()
  end}
  v.navigationState=s
  v.rowHeight=43
  v.empty="No matches. Change the category or clear the search."
  return (s.listQuery or ""):lower():match("^%s*(.-)%s*$")
end

-- Use the shell's column controls. Both directions work on long slot lists.
local function cycle(ctx,key,options,width)
  local s,i=ctx.state,1
  for j,x in ipairs(options) do if x==s[key] then i=j end end
  local function advance(by)
    return function()
      s[key]=options[(i+by-1)%#options+1]
      s.scroll,s.shellTarget,s.shellCursor,s.galleryTop,s.groupTop=0,nil,nil,nil,nil
      ctx.refresh()
    end
  end
  return {label=options[i].." >",width=width,action=advance(1),preview=advance(-1),
    tip={options[i],"Click for next, right-click for previous"}},options[i]
end

local titles={[8410]="Sunken Temple",[8411]="Sunken Temple",[8412]="Sunken Temple",[8413]="Sunken Temple",
  [7667]="Scholomance - The Darkreaver Menace",[8258]="Scholomance - The Darkreaver Menace",
  [97168]="Scholomance - The Darkreaver Menace",[97169]="Scholomance - The Darkreaver Menace"}
local totems={["Earth Totem"]=true,["Water Totem"]=true,["Fire Totem"]=true,["Air Totem"]=true}
local function routes(g)
  local incoming,covered={},{}
  for _,step in ipairs(g.steps) do
    local nextStep=g.byId[step.next]
    if nextStep then step.children={nextStep} end
    for _,child in ipairs(step.children) do incoming[child.id]=true end
  end
  local function walk(step,path,seen)
    covered[step.id],seen[step.id]=true,true
    path[#path+1]=step
    local leaf=true
    for _,child in ipairs(step.children) do
      if not seen[child.id] then
        leaf=false
        walk(child,path,seen)
      end
    end
    if leaf then
      local copy={}
      for i,q in ipairs(path) do copy[i]=q end
      g.paths[#g.paths+1]=copy
    end
    path[#path],seen[step.id]=nil,nil
  end
  for _,step in ipairs(g.steps) do if not incoming[step.id] then walk(step,{},{}) end end
  for _,step in ipairs(g.steps) do if not covered[step.id] then walk(step,{},{}) end end
  -- Prefer the route with the class unlock, then other rewards and longer paths.
  for i,path in ipairs(g.paths) do
    path.order,path.priority=i,0
    for _,q in ipairs(path) do
      for _,gift in ipairs(q.rewards) do
        local unlock=totems[gift.name] or gift.id==213086
        path.priority=math.max(path.priority,unlock and 2 or 1)
      end
    end
  end
  table.sort(g.paths,function(a,b)
    if a.priority~=b.priority then return a.priority>b.priority end
    if #a~=#b then return #a>#b end
    return a.order<b.order
  end)
end

local function questRecords(rows,env)
  local byTitle,groups={},{}
  for _,r in ipairs(rows) do
    local q=NS.DB.quest(r.id,env.side) or {}
    local title=titles[r.id] or r.plain or r.name
    local g=byTitle[title]
    if not g then
      g={title=title,steps={},paths={},byId={},highlight=titles[r.id],order=#groups+1}
      groups[#groups+1],byTitle[title]=g,g
    end
    local step={id=r.id,name=r.plain or r.name,level=r.level,side=r.side,zone=r.zone,
      starts=NS.WikiQuest.people(q.starts,env),ends=NS.WikiQuest.people(q.ends,env),
      rewards={},children={},next=q.next,pre=q.preAll}
    local words={r.name,tostring(r.id)}
    for _,p in ipairs(step.starts) do words[#words+1]=p.name end
    for _,kind in ipairs({"items","choices"}) do
      for _,pair in ipairs(q.reward and q.reward[kind] or {}) do
        local id=pair[1]
        if id and not NS.WikiData.hidden("item",id) then
          local name=NS.WikiItem.name(id) or ("Item "..id)
          local choice=kind=="choices"
          step.rewards[#step.rewards+1]={id=id,name=name,n=pair[2],choice=choice}
          g.choice,g.reward=g.choice or choice,g.reward or name
          if totems[name] then g.totem,g.highlight=true,name end
          if id==213086 then g.highlight="Maelstrom Weapon" end
          words[#words+1]=name
        end
      end
    end
    step.search=table.concat(words," "):lower()
    g.steps[#g.steps+1],g.byId[r.id]=step,step
  end
  for _,g in ipairs(groups) do
    for _,step in ipairs(g.steps) do
      for _,id in ipairs(step.pre or {}) do
        local parent=g.byId[id]
        if parent then parent.children[#parent.children+1]=step end
      end
    end
    routes(g)
  end
  table.sort(groups,function(a,b)
    if (not a.highlight)~=(not b.highlight) then return not not a.highlight end
    return a.order<b.order
  end)
  return groups
end

local function quests(ctx,v)
  local s=ctx.state
  local query=filter(ctx,v,"Find quest, giver or reward")
  local column,mode=cycle(ctx,"rewardMode",{"All quests","Class highlights","Item rewards","Choose one","Totems"},72)
  v.columns={column,{label="Level",width=13},{label="Routes",width=15}}
  v.detailWidth=.50
  local chosen,first
  for _,g in ipairs(records) do
    local match=mode=="All quests" or mode=="Class highlights" and g.highlight or mode=="Item rewards" and g.reward
      or mode=="Choose one" and g.choice or mode=="Totems" and g.totem
    local path
    if match then
      if (g.title.." "..(g.highlight or "")):lower():find(query,1,true) then path=1
      else
        for i,steps in ipairs(g.paths) do
          for _,step in ipairs(steps) do if step.search:find(query,1,true) then path=i break end end
          if path then break end
        end
      end
    end
    if path then
      local start=g.paths[path][1]
      local row={label=g.title,key="quest:"..g.title,sub=(g.highlight~=g.title and g.highlight) or g.reward or (start.starts[1] or {}).name or start.zone,
        colour=g.highlight and {1,.81,.44},tip={g.title,"Click to select a route","Right-click to open the starting quest"},
        cells={start.level or "-",#g.paths},preview={kind="quest",id=start.id},action=function()
          s.classQuest,s.classPath=g.title,path
          ctx.refresh()
        end}
      v.rows[#v.rows+1]=row
      local entry={row=row,group=g,path=path}
      first=first or entry
      if s.classQuest==g.title or not s.classQuest and g.title=="Call of Earth" then chosen=entry end
    end
  end
  chosen=chosen or first
  if not chosen then return end
  chosen.row.selected=true
  local g=chosen.group
  local index=(s.classQuest==g.title and s.classPath) or chosen.path
  if query~="" and s.pathQuery~=query then index=chosen.path end
  local path=g.paths[index] or g.paths[1]
  local lines={}
  local function add(label,value,action,icon)
    lines[#lines+1]={label=label,value=value,action=action,icon=icon,
      item=type(action)=="table" and action.kind=="item" and action.id or nil}
  end
  if #g.paths>1 then
    local function change(by)
      return function()
        s.classQuest,s.classPath,s.pathQuery=g.title,(index+by-1)%#g.paths+1,query
        ctx.refresh()
      end
    end
    add("< Previous route",index.." / "..#g.paths,change(-1))
    add("Next route >",#path..(#path==1 and " step" or " steps"),change(1))
  end
  for i,step in ipairs(path) do
    local side=({A="Alliance",H="Horde"})[step.side] or "Both factions"
    add(i..". "..step.name.."  #"..step.id,nil,{kind="quest",id=step.id})
    add(side.."  ·  Level "..(step.level or "-"),step.zone)
    for _,p in ipairs(step.starts) do add("Start",p.name,p.link) end
    for _,p in ipairs(step.ends) do add("Finish",p.name,p.link) end
    for _,r in ipairs(step.rewards) do
      add(r.name,(r.choice and "Choose one" or "Reward")..((r.n or 1)>1 and " x"..r.n or ""),
        {kind="item",id=r.id},{item=r.id})
    end
  end
  v.detail={title=g.title,lines=lines,key=g.title..index}
end

-- The Studio collection annotates these known sets. Other sets retain their
-- own database names and no invented tier or encounter.
local tiers={
  [1679]="Dungeon tier 0.5 · Quest upgrade",[538]="PvP · Champion rank set",
  [2109]="Epic · Leatherworking",[2110]="Epic · Leatherworking",[2111]="Epic · Leatherworking",
  [476]="Raid · Zul'Gurub",[501]="Raid tier 2.5 · Temple of Ahn'Qiraj",
  [502]="Raid · Ruins of Ahn'Qiraj",[527]="Raid tier 3 · Naxxramas"
}
local lowStanding={[0]="Hated","Hostile","Unfriendly"}
local function tier(id,set)
  if not set then return "" end
  if tiers[id] then return tiers[id] end
  for _,rank in ipairs({"Champion","Warlord","Lieutenant Commander","Field Marshal"}) do
    if set.name:find("^"..rank.."'s ") then return "PvP · "..rank.." rank set" end
  end
  return "Class set"
end
local order={}
for i,id in ipairs({1,2,3,16,5,20,4,19,9,10,6,7,8,11,12,21,13,17,22,23,15,25,26,28}) do order[id]=i end
-- If the client has not cached a new crafted item, use the inventory-slot
-- silhouette until its real icon arrives. Resolve it only for displayed rows.
local slotArt={[1]=136516,[2]=136519,[3]=136526,[5]=136512,[6]=136529,[7]=136517,[8]=136513,
  [9]=136530,[10]=136515,[11]=136514,[12]=136528,[20]=136512}
local function sameSetOrder(a,b)
  if a.slotOrder~=b.slotOrder then return a.slotOrder<b.slotOrder end
  if a.itemLevel~=b.itemLevel then return (a.itemLevel or 0)>(b.itemLevel or 0) end
  if a.name~=b.name then return a.name<b.name end
  return a.id<b.id
end
local function covers(r,coverage)
  return coverage=="All items" or (coverage=="Known sources")==(#r.sources>0)
end
local function itemRecords(rows,side)
  local K=rawget(_G,"KoboldDB")
  local pack=K.part("Items")
  local D=NS.WikiData
  local items,all,seen={}, {}, {}
  local bySet,names,bySlot,itemNames={},{},{},{}
  for _,row in ipairs(rows) do
    local id=row.id
    local it=pack.item(id) or {}
    local setId=row.setId or it.set
    local set=setId and pack.set(setId)
    local slot=NS.WikiItem.SLOT[it.slot] or NS.WikiItem.tagOf(row.class) or "Other"
    if not seen[slot] then all[#all+1],seen[slot]=slot,true end
    bySlot[slot]=math.min(bySlot[slot] or 100,order[it.slot] or 100)
    local r={id=id,name=row.name,slot=slot,set=set,icon=row.icon or it.icon or {item=id,fallback=slotArt[it.slot]},
      level=row.reqLevel or 0,
      quality=row.quality,itemLevel=row.itemLevel,tier=row.tier or tier(setId,set),setId=setId,
      slotOrder=order[it.slot] or 100,classSet=row.classSet}
    itemNames[r.name]=(itemNames[r.name] or 0)+1
    if set then
      if not bySet[setId] then
        bySet[setId]={id=setId,name=set.name}
        names[set.name]=(names[set.name] or 0)+1
      end
      local group=bySet[setId]
      group[#group+1]=r
    end
    if it.rep_faction and it.rep_faction>0 and not D.hidden("faction",it.rep_faction) then
      r.faction=it.rep_faction
      r.rep=(K.faction and K.faction(r.faction)) or ("Faction "..r.faction)
      r.standing=NS.WikiItem.STANDING[it.rep_standing] or lowStanding[it.rep_standing] or tostring(it.rep_standing or "")
    end
    r.bind=it.bonding and it.bonding>0 and NS.WikiItem.BIND[it.bonding]
    local words={r.name,"#"..id,slot,set and set.name or "",r.tier,r.rep or "",r.standing or "",
      set and ("set #"..setId) or ""}
    -- The same source order, faction and uncertainty apply in all four item views.
    r.sources=NS.CompendiumSources.list(id,set and Sets.side(r) or side)
    for _,way in ipairs(r.sources) do
      words[#words+1]=way.search
      if way.kind=="Vendor" and not r.price then
        r.price=way.price and NS.Wiki.money(way.price) or "Price unlisted"
        if (way.stack or 1)>1 then r.price=r.price.." / "..way.stack end
      end
    end
    if #r.sources==0 then words[#words+1]="No source recorded Unlisted" end
    r.search=table.concat(words," "):lower()
    items[#items+1]=r
  end
  -- A set's canonical slot list omits alternative class variants. Index all
  -- actual members once, keeping identically named sets distinct by ID.
  for _,group in pairs(bySet) do
    table.sort(group,sameSetOrder)
    group.label=group.name..(names[group.name]>1 and (" #"..group.id) or "")
    for _,piece in ipairs(group) do
      piece.setLabel=group.label
      if names[group.name]>1 then piece.search=piece.search.." "..group.label:lower() end
    end
  end
  items.bySet=bySet
  table.sort(all,function(a,b)
    if bySlot[a]~=bySlot[b] then return bySlot[a]<bySlot[b] end
    return a<b
  end)
  for i,name in ipairs(all) do bySlot[name]=i end
  for _,piece in ipairs(items) do
    piece.slotOrder=bySlot[piece.slot]
    piece.duplicate=itemNames[piece.name]>1
  end
  table.insert(all,1,"All slots")
  return items,all
end

-- The non-gallery modes use a narrow, independently scrolling group list.
-- Only paint buttons visible in either column, even with all variants enabled.
local function groupedItems(ctx,v,tile,w,h)
  local s=ctx.state
  local keys,groups,current={},{},nil
  local gold,dim={1,.81,.43},{.76,.67,.54}
  local face,active={.105,.087,.074},{.223,.165,.098}
  for _,row in ipairs(v.rows) do
    if row.item then
      local key=row.cells[2]
      if not groups[key] then
        keys[#keys+1]=key
        groups[key]={name=key}
      end
      local g=groups[key]
      g[#g+1]=row
      if row.selected then current=key end
    end
  end
  if not current then return end
  table.sort(keys,function(a,b)
    if groups[a].name==groups[b].name then return a<b end
    return groups[a].name<groups[b].name
  end)
  local min,max,floor=math.min,math.max,math.floor
  local left=min(255,floor(w*.34))
  local gh=43
  local count=max(1,floor((h-34)/gh))
  local pos=1
  for i,key in ipairs(keys) do if key==current then pos=i end end
  local limit=max(1,#keys-count+1)
  local top=min(limit,s.groupTop or max(1,pos-count+1))
  local function shift(delta)
    s.groupTop=min(limit,max(1,top-delta))
    ctx.refresh()
  end
  local function span(g,field)
    local low,high
    for _,row in ipairs(g) do
      local n=row[field]
      if n and n>0 then low,high=min(low or n,n),max(high or n,n) end
    end
    if not low then return "-" end
    return low==high and tostring(low) or low.."-"..high
  end
  local function summary(g)
    local complete=g
    local levels=span(complete,"level")
    return (levels~="-" and "Level "..levels.." · " or "").."Item level "..span(complete,"itemLevel")
  end
  for index=top,min(#keys,top+count-1) do
    local key=keys[index]
    local g=groups[key]
    local bg=key==current and active or face
    local function choose()
      s.galleryTop=1
      g[1].preview()
    end
    local y=32+(index-top)*gh
    local function line(offset,height,label,colour,role)
      tile(0,y+offset,left-7,height,{label=label,color=colour,role=role,bg=bg,
        tip={g.name,g[1].tier,summary(g),#g.." listed"},wrap=true,wheel=shift,action=choose})
    end
    line(0,22,g.name,key==current and gold or nil,"line")
    line(22,18,#g.." listed",dim,"small")
  end
  if limit>1 then
    local track=count*gh-3
    local size=max(10,floor(track*count/#keys))
    tile(left-6,32+floor((track-size)*(top-1)/(limit-1)),3,size,{bg=dim,wheel=shift})
  end
  local g=groups[current]
  local body=w-left-6
  local lines={}
  local prev
  for _,row in ipairs(g) do
    local lead=row.lead
    if lead and prev~=lead.label then
      lines[#lines+1]={label=lead.label,action=lead.action,height=28,
        item=lead.action and lead.action.kind=="item" and lead.action.id or nil}
      prev=lead.label
    end
    local vendor=row.price
    lines[#lines+1]={row=row,height=vendor and (row.rep and 86 or 70) or 55}
  end
  local total,last=0,1
  for i=#lines,1,-1 do
    total=total+lines[i].height
    if last==1 and total>h-34 then last=i+1 end
  end
  local first=min(last,s.galleryTop or 1)
  if not s.galleryTop then
    local y=32
    for i,line in ipairs(lines) do
      y=y+line.height
      if line.row and line.row.selected then
        if y>h then first=min(last,max(1,i-1)) end
        break
      end
    end
    if first>1 then s.galleryTop=first end
  end
  local function scroll(d)
    s.galleryTop=max(1,min(last,first-d))
    ctx.refresh()
  end
  local y=32
  for i=first,#lines do
    local l=lines[i]
    if y+l.height>h then break end
    if l.row then
      local row=l.row
      local bg=row.selected and active or face
      local tip=row.tip
      tile(left,y,body,l.height-3,{bg=bg,wheel=scroll,item=row.item,tip=tip,action=row.preview})
      tile(left+4,y+5,40,40,{icon=row.icon,item=row.item,action=row.action,wheel=scroll,tip=tip})
      local function text(offset,height,label,colour,role)
        tile(left+47,y+offset,body-48,height,{label=label,bg=bg,wrap=true,role=role,
          color=colour,item=row.item,action=row.preview,tip=tip,wheel=scroll})
      end
      text(1,30,row.label,row.colour,"line")
      text(31,19,row.caption,dim,"small")
      if row.price then
        text(50,16,"Base price  "..row.price,gold,"small")
        if row.rep then text(66,16,row.rep,dim,"small") end
      end
    else
      tile(left,y,body,l.height,{label=l.label,role=l.small and "small" or "line",
        color=l.small and dim or gold,wrap=true,tip=l.label,item=l.item,action=l.action,wheel=scroll})
    end
    y=y+l.height
  end
  if last>1 then
    local track=h-34
    local size=max(10,floor(track*track/total))
    tile(w-5,32+floor((track-size)*(first-1)/(last-1)),5,size,{bg=dim,wheel=scroll})
  end
end

-- Use the same live item actions on the selected title and every related
-- variant as on the catalogue. Keep the strip fixed while its facts scroll.
local function itemHeader(host,w,h,d)
  local _,tile,finish=d.canvas(host,d.ctx)
  local compact=w<420
  local size=compact and 40 or 49
  local bg,ink,muted={.126,.102,.081},{1,.825,.49},{.78,.69,.55}
  local function title(x,y,width,height,label,role,colour,icon)
    tile(x,y,width,height,{label=label,role=role,color=colour,icon=icon,bg=bg,wrap=true,
      item=d.item,tip=d.tip,action=d.open})
  end
  title(8,7,size,size,nil,nil,nil,d.icon)
  title(12+size,3,w-20-size,32,d.title,compact and "body" or "pgHead",d.colour)
  title(12+size,35,w-20-size,17,d.subtitle,"line",muted)
  local y=58
  if d.pieces and #d.pieces>0 then
    tile(8,y,w-16,23,{label=d.setLabel,role="body",color=ink,tip=d.tier,action=d.jump})
    tile(8,y+23,w-16,18,{label=d.tier,role="line",color=muted,tip=d.tier,action=d.jump})
    tile(8,y+41,w-16,18,{label=d.setCount,role="line",color=muted,action=d.jump})
    y=y+63
    local cell=compact and 28 or 37
    local n=math.max(1,math.floor((w-16)/cell))
    local rows=math.ceil(#d.pieces/n)
    for i,entry in ipairs(d.pieces) do
      local x=9+((i-1)%n)*cell
      local top=y+math.floor((i-1)/n)*cell
      tile(x,top,cell-3,cell-3,{icon=entry.icon,item=entry.item,tip=entry.tip,
        action=entry.preview,active=entry.selected,bg=entry.selected and ink or {.27,.22,.16}})
    end
    y=y+rows*cell+4
  end
  finish()
  return y
end

-- Group the visible catalogue into slot rows. Draw only the viewport, even
-- when All items includes hundreds of records without a listed source.
function V.gallery(ctx,v,canvas)
  if v.mode=="Sets" then return Sets.mount(ctx,v,canvas) end
  if v.detail then
    v.detail.header,v.detail.canvas,v.detail.ctx=itemHeader,canvas,ctx
  end
  if v.mode=="List" then return end
  local s=ctx.state
  local floor,min,max=math.floor,math.min,math.max
  local gold,dim,edge={1,.81,.43},{.76,.67,.54},{.32,.25,.16}
  local face,active={.105,.087,.074},{.223,.165,.098}
  local keys,groups={},{}
  for _,row in ipairs(v.mode=="Gallery" and v.rows or {}) do
    local key=row.cells[1]
    if not groups[key] then keys[#keys+1]=key groups[key]={} end
    local group=groups[key]
    group[#group+1]=row
  end
  -- Traverse the order on screen, skipping headings. This only runs while
  -- the search box has focus, leaving normal game keys untouched.
  local order,selected={},nil
  local function step(row)
    if not row.item then return end
    order[#order+1]=row
    if row.selected then selected=#order end
  end
  if v.mode=="Gallery" then
    for _,key in ipairs(keys) do for _,row in ipairs(groups[key]) do step(row) end end
  else
    for _,row in ipairs(v.rows) do step(row) end
  end
  v.onKey=function(key)
    if not selected then return end
    if key=="ENTER" then return ctx.activate(order[selected].action) end
    if key~="UP" and key~="DOWN" then return end
    local row=order[selected+(key=="UP" and -1 or 1)]
    if row then
      s.galleryTop,s.groupTop=nil,nil
      return row.preview()
    end
  end
  v.customKey,v.customDetail="ClassItemGallery",true
  v.custom=function(host,w,h)
    local _,tile,finish=canvas(host,ctx)
    local cols=max(1,floor((w-7)/(w<700 and 196 or 245)))
    local width=floor((w-7)/cols)
    local height=w<700 and 47 or 56
    local rows,total,chosenRow={},0,nil
    for _,key in ipairs(keys) do
      local group=groups[key]
      rows[#rows+1]={heading=key.."  "..#group,height=24}
      total=total+24
      for i=1,#group,cols do
        rows[#rows+1]={group=group,start=i,height=height}
        total=total+height
        for j=i,min(i+cols-1,#group) do if group[j].selected then chosenRow=#rows end end
      end
    end
    local top=1
    local sum=0
    for i=#rows,1,-1 do
      sum=sum+rows[i].height
      if sum>h-35 then top=min(#rows,i+1) break end
    end
    if v.mode=="Gallery" and s.galleryColumns~=cols then
      s.galleryColumns,s.galleryTop=cols,nil
    end
    local first=min(top,max(1,s.galleryTop or 1))
    if not s.galleryTop and chosenRow then
      local space=h-35
      for i=chosenRow,1,-1 do
        space=space-rows[i].height
        if space<0 then first=min(top,i+1) break end
      end
      if first>1 then s.galleryTop=first end
    end
    local function scroll(d)
      s.galleryTop=min(top,max(1,first-d))
      ctx.refresh()
    end
    local function mode(name)
      return function()
        s.classItem=v.detail and v.detail.item
        if name=="Sets" then s.setSlots=Sets.slotFilter(s.classSlot) end
        s.revealClassItem=name=="List" and s.classItem or nil
        s.classItemMode,s.galleryTop,s.scroll,s.groupTop=name,nil,0,nil
        s.shellCursor,s.shellTarget=nil,nil
        ctx.refresh()
      end
    end
    -- Keep the mode switch in the same place as Sets on the wide page.
    -- This pane is narrower than the window because of its item preview.
    local wide=(ctx.w or 0)>=1400
    local barY,barHeight,gap=wide and 2 or 0,wide and 28 or 26,wide and 3 or 2
    local x=0
    for _,name in ipairs({"Gallery","Sets","Sources","List"}) do
      local width=name=="List" and (wide and 49 or 42) or (wide and 73 or 64)
      local count=name=="Sets" and v.setCount or nil
      tile(x,barY,width-gap,barHeight,{label=count and ("Sets  "..count) or name,modeName=name,align="CENTER",
        active=name==v.mode,role="line",fontSize=wide and 15 or nil,action=mode(name),tip=count and (count.." matching sets") or nil})
      x=x+width
    end
    local remaining=floor((w-x)/2)
    for i=2,3 do
      local c=v.columns[i]
      tile(x,barY,remaining-gap,barHeight,{label=c.label,tip="Click to advance or scroll to cycle",role="line",bg=face,fontSize=wide and 15 or nil,
        wheel=function(d) if d>0 then c.preview() else c.action() end end,action=c.action})
      x=x+remaining
    end
    if v.mode~="Gallery" and #v.rows>0 then
      groupedItems(ctx,v,tile,w,h)
      finish()
      return
    end
    if #keys==0 then
      tile(0,35,w,40,{label="No matching items. Clear filters >",action=function()
        s.listQuery,s.classCoverage,s.classSlot,s.galleryTop,s.groupTop="","All items","All slots",nil,nil
        ctx.refresh()
      end})
    end
    local y=32
    for i=first,#rows do
      local group=rows[i]
      if y+group.height>h or (group.heading and y+24+height>h) then break end
      if group.heading then
        tile(0,y,w-7,23,{label=group.heading,role="pgHead",color=gold,wheel=scroll})
      else
        for j=1,cols do
          local row=group.group[group.start+j-1]
          if not row then break end
          local px=(j-1)*width
          local bg=row.selected and active or face
          local pic=height-14
          local textX=px+pic+7
          local textW=width-pic-14
          local tip=row.tip
          tile(px,y,width-5,height-5,{bg=row.selected and gold or edge,wheel=scroll,item=row.item,tip=tip,action=row.preview})
          tile(px+1,y+1,width-7,height-7,{bg=bg,wheel=scroll,item=row.item,tip=tip,action=row.preview})
          tile(px+4,y+4,pic,pic,{icon=row.icon,item=row.item,action=row.action,tip=tip,wheel=scroll})
          tile(textX,y+2,textW,height-25,{label=row.label,color=row.colour,bg=bg,role="line",wrap=true,
            item=row.item,tip=tip,wheel=scroll,action=row.preview})
          tile(textX,y+height-23,textW,16,{label=row.caption,color=dim,bg=bg,role="small",
            item=row.item,tip=tip,wheel=scroll,action=row.preview})
        end
      end
      y=y+group.height
    end
    if top>1 then
      local track=h-34
      local size=max(10,floor(track*track/total))
      tile(w-5,32,5,track,{bg=face,wheel=scroll})
      tile(w-5,32+floor((track-size)*(first-1)/(top-1)),5,size,{bg=edge,wheel=scroll})
    end
    finish()
  end
end

local function items(ctx,v)
  local s=ctx.state
  local query=filter(ctx,v,"Find item, set or source")
  local a,mode=cycle(ctx,"classItemMode",{"Gallery","Sets","Sources","List"},53)
  local b,slot=cycle(ctx,"classSlot",slots,23)
  local c,coverage=cycle(ctx,"classCoverage",{"All items","Known sources","No source"},24)
  v.gallery,v.mode=mode~="List",mode
  if mode=="List" then v.onCursor=function(row) if row.preview then row.preview() end end end
  v.columns={a,b,c}
  v.detailWidth=.37
  if mode=="Sets" then return Sets.build(ctx,v,records,query,lastSide) end
  local matches={}
  v.setCount=Sets.count(records,ctx.id,lastSide)
  for _,r in ipairs(records) do
    if (slot=="All slots" or slot==r.slot)
        and covers(r,coverage)
        and r.search:find(query,1,true) then
      matches[#matches+1]=r
    end
  end
  local function group(r)
    if mode=="Sources" then return (r.sources[1] or {}).value or "Unlisted" end
    return ""
  end
  if mode=="Gallery" then
    -- Follow equipment order, keeping sourced items first within each slot.
    table.sort(matches,function(x,y)
      if x.slotOrder~=y.slotOrder then return x.slotOrder<y.slotOrder end
      if (#x.sources>0)~=(#y.sources>0) then return #x.sources>0 end
      if (x.set~=nil)~=(y.set~=nil) then return x.set~=nil end
      if x.level~=y.level then return x.level<y.level end
      if x.name~=y.name then return x.name<y.name end
      return x.id<y.id
    end)
  else
    table.sort(matches,function(x,y)
      if group(x)~=group(y) then return group(x)<group(y) end
      if mode=="Sources" then
        local a,b=x.sources[1],y.sources[1]
        if a and b and a.label~=b.label then return a.label<b.label end
      end
      if x.level~=y.level then return x.level<y.level end
      if x.name~=y.name then return x.name<y.name end
      return x.id<y.id
    end)
  end
  local selected,chosen,heading
  for _,r in ipairs(matches) do
    local lead=r.sources[1]
    if mode~="List" and mode~="Gallery" and heading~=group(r) then
      heading=group(r)
      v.rows[#v.rows+1]={label=heading,colour={1,.8,.4}}
    end
    local open={kind="item",id=r.id,quality=r.quality}
    local quality=r.quality or 1
    if not colours[quality] then colours[quality]={NS.Skin.qualityColour(quality)} end
    local row={label=r.name,key="item:"..r.id,item=r.id,icon=r.icon,
      colour=colours[quality],
      setId=r.setId,set=r.set,setLabel=r.setLabel,allPieces=records.bySet[r.setId],
      tier=r.tier,lead=lead,price=r.price,level=r.level,itemLevel=r.itemLevel,
      rep=r.rep and (r.rep.." · "..r.standing),
      caption=(mode=="Gallery" and r.duplicate and "#"..r.id or r.slot)..(r.level>0 and " · Level "..r.level or "")..
        (mode=="Gallery" and " · "..(lead and lead.value or "Unlisted") or ""),
      sub=(r.level>0 and "Level "..r.level.."   " or "")..(mode=="Sources" and lead and lead.label or r.setLabel or "")..
        (r.duplicate and "  #"..r.id or ""),
      cells={r.slot,lead and lead.value or "Unlisted"},cellActions={[2]=lead and lead.action},
      action=open,preview=function() s.classItem=r.id ctx.refresh() end}
    row.tip={row.label,row.caption,lead and lead.label or "No source recorded for this version.",
      mode=="List" and "Click to open. Right-click to preview." or "Select to preview. Click the icon to open.",
      "Shift-click to link in chat."}
    v.rows[#v.rows+1]=row
    if mode=="List" and r.id==s.revealClassItem then
      s.scroll=math.max(0,(#v.rows-3)*v.rowHeight)
      s.shellHeight=v.rowHeight
    end
    if not chosen or r.id==s.classItem then selected,chosen=row,r end
  end
  s.revealClassItem=nil
  if not chosen then
    v.empty="No matches. Try All items or clear the filters."
    return
  end
  selected.selected=true
  local r=chosen
  local lines={{label="Open item",value="#"..r.id,item=r.id,action=selected.action,tip=selected.tip},
    {label=r.slot,value=NS.WikiItem.QUALITY[r.quality]},
    {label="Required level",value=r.level>0 and r.level or "-"},{label="Item level",value=r.itemLevel}}
  if r.bind then lines[#lines+1]={label="Binding",value=r.bind} end
  if r.classSet then
    lines[#lines+1]={label="Class restriction",value="None",tip={r.name,
      "Part of this class's dungeon set. Other classes can wear it with the right armor skill."}}
  end
  local numbers=NS.WikiData.cp("itemNumbers",r.id) or {}
  if (numbers.armor or 0)>0 then lines[#lines+1]={label="Armor",value=numbers.armor} end
  if (numbers.dps or 0)>0 then lines[#lines+1]={label="DPS",value=string.format("%.1f",numbers.dps)} end
  local data=NS.CompendiumItemsData
  local speed=data and data.speed and data.speed[r.id]
  if speed then lines[#lines+1]={label="Weapon speed",value=string.format("%.2f s",speed)} end
  local stats=data and data.fixed and data.fixed[r.id]
  if stats and NS.CompendiumItems then
    for _,stat in ipairs(NS.CompendiumItems.stats) do
      local amount=stats[stat[1]]
      if amount and amount~=0 then
        lines[#lines+1]={label=stat[2],value=(amount>0 and "+" or "")..amount,delta=amount,
          tip=stat[1]==50 and {"Bonus armor","Already included in the armor total."} or nil}
      end
    end
  end
  lines[#lines+1]=#r.sources>0 and {label="Listed sources",value=#r.sources} or
    {label="No source recorded for this version.",tip={"Source unknown","This entry does not confirm availability."}}
  for _,source in ipairs(r.sources) do lines[#lines+1]=source end
  if r.price then
    lines[#lines+1]={label="Base price",value=r.price,tip={"Before discounts","Other currencies or rank requirements may apply."}}
  end
  if r.rep then
    lines[#lines+1]={label=r.rep,value=r.standing,action={kind="faction",id=r.faction},tip={"Required reputation",r.rep,r.standing}}
  end
  local d={key=r.id,item=r.id,title=r.name,icon=selected.icon,lines=lines,open=selected.action,
    colour=selected.colour,tip=selected.tip,
    subtitle=r.slot..(r.level>0 and " · Level "..r.level or "")..(r.itemLevel and " · Item level "..r.itemLevel or "")}
  v.detail=d
  d.afterHeader={lines[1],lines[2]}
  for i=5,#lines do d.afterHeader[#d.afterHeader+1]=lines[i] end
  if r.set then
    local function related(id)
      return function()
        Sets.jump(s,id,records.paths,lastSide)
        ctx.refresh()
      end
    end
    d.pieces,d.setLabel,d.tier,d.jump={},r.setLabel,r.tier,related(r.id)
    lines[#lines+1]={label=d.setLabel,action=d.jump}
    lines[#lines+1]={label=r.tier}
    for _,piece in ipairs(selected.allPieces) do
      if covers(piece,coverage) then
        local id=piece.id
        local extra=piece.itemLevel and " · Item level "..piece.itemLevel or ""
        d.pieces[#d.pieces+1]={label=piece.name,item=id,icon=piece.icon,selected=id==r.id,
          action={kind="item",id=id},preview=related(id),tip={piece.name,piece.slot..extra,
            "Select this variant in Sets.","Shift-click to link in chat."}}
      end
    end
    local variants,pieces=#d.pieces,#(r.set.items or {})
    d.setCount=pieces.." pieces · "..variants.." listed variants"
    lines[#lines+1]={label=variants.." listed variants",value=pieces.." pieces"}
    for _,piece in ipairs(d.pieces) do lines[#lines+1]=piece end
  end
end

function V.build(ctx)
  local m=ctx.model
  local section=m and m.sections and m.sections[1]
  if section and section.loading then
    local label=ctx.tab=="quests" and "Loading class quests..." or "Loading class items..."
    return {title=m.title,icon=m.icon,tabs={},rows={},empty=label}
  end
  if not section or section.kind~="list" or not section.rows or #section.rows==0 then return end
  local v={title=m.title,icon=m.icon,tabs={},rows={}}
  local env=NS.env() or {}
  if section.rows~=last or env.side~=lastSide then
    if ctx.tab=="quests" then records=questRecords(section.rows,env)
    else records,slots=itemRecords(section.rows,env.side) end
    last,lastSide=section.rows,env.side
  end
  if ctx.tab=="quests" then quests(ctx,v) else items(ctx,v) end
  return v
end
