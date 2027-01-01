-- The set browser groups individual rewards by path while the full catalogue
-- retains every item ID. All selections belong to the current class visit.
local NS=KoboldsCandleNS
local Sets={}
NS.CompendiumClassSets=Sets

local floor,min,max=math.floor,math.min,math.max
local tier0,upgrade,raid,honor,rank="Dungeon tier 0","Dungeon tier 0.5","Raid tier 1","PvP Honor gear","PvP Rank gear"
local priority={[tier0]=1,[upgrade]=2,[raid]=3,[honor]=4,[rank]=5}
local sides={A="Alliance",H="Horde"}
local function category(piece)
  local id,name=piece.setId,piece.set.name
  local tier=piece.tier or ""
  if tier:find("Original",1,true) then return end
  if tier:find(upgrade,1,true) then return upgrade end
  if tier==tier0 then return tier0 end
  if id>=201 and id<=209 then return raid end
  if tier==honor then return honor end
  if name:find("^Champion's ") or name:find("^Warlord's ") then return rank,"H" end
  if name:find("^Lieutenant Commander's ") or name:find("^Field Marshal's ") then return rank,"A" end
  if id==1940 or id==1941 then return "Scarlet Enclave" end
  return tier:match("^Epic · (.+)") or tier:match("^Raid[^·]+· (.+)") or name
end

-- Suggestions based on this set's bonus spells (including explicit talent
-- trees named by the client). They never impose an equip restriction.
local suggested={
  [1940]={381},[1941]={382},
  [2102]={161,164},[2103]={163},[2104]={201,202},[2105]={203},
  [2106]={381},[2107]={382},[2108]={383},[2109]={262},[2110]={263},[2111]={261},
  [2112]={282},[2113]={281},[2114]={283},[2115]={281},
  [301]={263},[386]={263},[538]={263},[2088]={263},[2089]={263},
  [2090]={262},[2091]={262},[2092]={262},[2093]={262},
  [2094]={261},[2095]={261},[2096]={261},[2097]={261},
  [381]={281},[382]={281},[397]={281},[398]={281},[539]={282},[551]={282},
  [2076]={282},[2077]={282},[2078]={283},[2079]={283},[2080]={283},[2081]={283},
  [401]={382},[402]={382},[2082]={382},[2083]={382},
  [2072]={201,202},[2073]={201,202},[2074]={201,202},[2075]={201,202},
}
local function specs(trees,ids)
  if not ids or #ids==0 then return trees,1 end
  local result,pos={},nil
  for i,tree in ipairs(trees) do
    for _,id in ipairs(ids) do
      if id==tree.id then result[#result+1]=tree pos=pos or i end
    end
  end
  return result,pos or 1
end
local function range(rows,field)
  local lo,hi
  for _,p in ipairs(rows) do
    local value=p[field]
    if value and value>0 then lo=min(lo or value,value) hi=max(hi or value,value) end
  end
  if not lo then return "-" end
  return lo==hi and tostring(lo) or lo.."-"..hi
end
local function levels(req,ilvl)
  return "Req "..(req or "-").."   ·   iLvl "..(ilvl or "-")
end
local function before(a,b)
  if a.category~=b.category then
    local x,y=priority[a.category] or 6,priority[b.category] or 6
    if x~=y then return x<y end
    return a.category<b.category
  end
  if a.side~=b.side then return a.side=="H" end
  if a.confirmed~=b.confirmed then return a.confirmed end
  if a.name~=b.name then return a.name<b.name end
  if a.order~=b.order then return a.order<b.order end
  return a.key<b.key
end
function Sets.side(r)
  local _,team=category(r)
  return team
end
local function pieceRecord(r,side)
  local data=NS.CompendiumItemsData
  local proof=data.upgrades[r.id]
  local quest=proof and proof[side]
  local gate=quest and quest.gate
  local req=r.level>0 and tostring(r.level) or gate and (gate.."*") or "-"
  return {id=r.id,slot=r.slot,label=r.name,level=r.level,req=req,gate=gate,itemLevel=r.itemLevel,
    search=r.search,lead=r.sources[1],record=r,side=side}
end

-- This cache belongs to itemRecords, the existing one-class/one-side cache.
-- No UI state, ownership or equipment is saved in it. A filtered path always
-- retains its complete list of rewards to compute both level columns.
local function catalogue(records,cid,side)
  if records.paths then return records.paths end
  local trees=tonumber(cid) and NS.WikiClassData.trees(tonumber(cid)) or {}
  local list={trees=trees,byId={},lookup={},sources={},sourceCount={},slots={}}
  local slots={}
  for id,items in pairs(records.bySet) do
    local kind,team=category(items[1])
    local byPath={}
    for _,r in ipairs(items) do
      local path=NS.CompendiumItemsData.setPaths[r.id]
      if kind and (kind~=upgrade or path) then
        local key=id.."/"..(path and path.path or "")
        local g=byPath[key]
        if not g then
          local icons,order=specs(trees,path and path.trees or suggested[id])
          local name=kind==upgrade and items.name or items.label
          g={id=id,key=key,name=name,category=kind,side=team,trees=icons,order=order,
            path=path and path.path,all={},members=items}
          byPath[key]=g
          list[#list+1]=g
        end
        local p=pieceRecord(r,team or side)
        if p.lead then g.confirmed=true end
        p.search=p.search.." "..kind:lower().." "..(g.path or ""):lower()
        g.all[#g.all+1]=p
        list.byId[r.id]=g
        if not slots[r.slot] then
          slots[r.slot]=r.slotOrder
          list.slots[#list.slots+1]=r.slot
        end
      else
        list.lookup[r.id]=r
      end
    end
    for _,g in pairs(byPath) do
      g.req,g.ilvl=range(g.all,"level"),range(g.all,"itemLevel")
      if g.req=="-" and range(g.all,"gate")~="-" then g.req=range(g.all,"gate").."*" end
      g.levels=levels(g.req,g.ilvl)
      g.tip={g.name.." #"..g.id,g.category,g.levels}
      if g.path then g.tip[#g.tip+1]=g.path.." reward path" end
    end
  end
  table.sort(list.slots,function(a,b) return slots[a]<slots[b] end)
  table.sort(list,before)
  for _,g in ipairs(list) do
    list.sourceCount[g.category]=(list.sourceCount[g.category] or 0)+1
    if list.sourceCount[g.category]==1 then
      list.sources[#list.sources+1]=g.category
    end
  end
  records.paths=list
  return list
end
function Sets.count(records,cid,side)
  return #catalogue(records,cid,side)
end
local function matchesTree(group,id)
  if not id then return true end
  for _,t in ipairs(group.trees) do if id==t.id then return true end end
  return false
end

local function equipped(group)
  -- Bonuses are shared across paths and item variants with the same set ID.
  -- Count each inventory slot once even if the set has several matching IDs.
  local valid,slots={},{}
  for _,r in ipairs(group.members) do
    valid[r.id]=true
    local head=NS.WikiItem.head(r.id)
    for _,slot in ipairs(head and NS.CompendiumItems.slots[head.slot] or {}) do slots[slot]=true end
  end
  local total,unknown=0,false
  for slot in pairs(slots) do
    local id,known=NS.CompendiumSources.equippedId(slot)
    if not known then unknown=true end
    if valid[id] then total=total+1 end
  end
  return total,unknown
end
local function progress(g,d)
  local count,uncertain=equipped(g)
  local n,known=0,0
  d.ownership={}
  for _,p in ipairs(g.all) do
    local has=NS.CompendiumSources.owned(p.id)
    d.ownership[p.id]=has
    if has~=nil then known=known+1 end
    if has then n=n+1 end
  end
  d.collected,d.known,d.equipped,d.uncertain=n,known,count,uncertain
  d.bonuses=NS.CompendiumItemsData.bonuses[g.id] or {}
end

local function comparison(d,p,s)
  local G,Items=NS.CompendiumGearStats,NS.CompendiumItems
  local target=Items.target(p.id,s)
  local other=target.id and NS.WikiItem.head(target.id)
  d.target,d.other=target,other
  local ilvl=other and other.itemLevel
  local worn=other and (other.reqLevel or 0)>0 and tostring(other.reqLevel) or "-"
  d.comparison={{label="Req",old=worn,value=p.req},
    {label="iLvl",old=ilvl,value=p.itemLevel,delta=target.compare and ilvl and p.itemLevel and p.itemLevel-ilvl}}
  -- Spell power contributes to both damage and healing. Likewise, all-resist
  -- contributes to each school. Avoid a second row for the same contribution.
  local used={[45]=true,[124]=true}
  local function stat(id)
    if used[id] then return end
    used[id]=true
    local v,old,delta=Items.delta(p.id,nil,target,id)
    if not v and not old then return end
    local line={label=G.name[id],stat=id,old=old,value=v,delta=delta}
    if G.percent[id] then
      local code=G.percent[id]
      line.tip={line.label,G.name[code].."   "..(other and G.value(target.id,code) or "-").." / "..(G.value(p.id,code) or "-")}
      used[code]=true
    end
    d.comparison[#d.comparison+1]=line
  end
  stat("armor")
  for _,group in ipairs(G.panel) do for _,id in ipairs(group) do stat(id) end end
  for _,pair in ipairs(G.rules) do stat(pair[1]) end
end
local function selectPiece(ctx,id)
  local s=ctx.state
  if s.classItem~=id then s.setFactsTop=nil end
  s.classItem=id
  ctx.refresh()
end
local function pieceRow(ctx,p,g)
  local r=p.record
  local level=levels(p.req,p.itemLevel)
  local row={key="item:"..r.id,item=r.id,label=r.name,icon=r.icon,slot=p.slot,req=p.req,level=p.level,gate=p.gate,
    itemLevel=p.itemLevel,lead=p.lead,colour={NS.Skin.qualityColour(r.quality or 1)},
    cells={r.slot,p.req,r.itemLevel or "-"},setId=r.setId,set=g and r.set or nil,
    setLabel=g and g.name,tier=g and g.category,allPieces=g and g.all,record=p,
    action={kind="item",id=r.id,quality=r.quality},preview=function() selectPiece(ctx,r.id) end}
  row.tip={r.name.." #"..r.id,p.slot.."   ·   "..level,p.lead and p.lead.label or "Source unconfirmed",
    "Select to compare. Shift-click to link in chat."}
  return row
end
local function detail(ctx,v,row,g)
  local p,s=row.record,ctx.state
  local d={key=row.item,item=row.item,title=row.label,icon=row.icon,colour=row.colour,tip=row.tip,
    open=row.action,setLabel=row.setLabel,tier=row.tier,group=g,pieces={},
    subtitle=row.slot.."   ·   "..levels(row.req,row.itemLevel)}
  if p.record.bind then d.subtitle=d.subtitle.."   ·   "..p.record.bind end
  d.lines=NS.CompendiumSources.lines(p.id,p.side)
  if g then
    for _,piece in ipairs(g.all) do d.pieces[#d.pieces+1]=pieceRow(ctx,piece,g) end
    progress(g,d)
  end
  comparison(d,p,s)
  if s.classItem~=row.item then s.setFactsTop=nil end
  s.classItem=row.item
  row.selected=true
  v.detail=d
end

local function reset(s)
  s.setSpec,s.setSlots,s.setSource,s.setMissing,s.setPvp=nil,nil,nil,nil,nil
  s.classSlot,s.classCoverage,s.listQuery="All slots","All items",""
  s.groupTop,s.galleryTop,s.setFactsTop,s.setPeek=nil,nil,nil,nil
end
function Sets.jump(s,id,list,side)
  reset(s)
  s.classItem,s.classItemMode=id,"Sets"
  local path=list.byId[id]
  if list.lookup[id] then s.listQuery="#"..id
  elseif path and path.side and path.side~=side then s.setPvp=path.side end
  s.scroll,s.shellCursor,s.shellTarget=0,nil,nil
end
function Sets.build(ctx,v,records,query,side)
  local s=ctx.state
  local list=catalogue(records,ctx.id,side)
  local team=s.setPvp or side or "both"
  local id=tonumber(query:match("^#?(%d+)$"))
  local selected,chosen
  v.paths,v.cat,v.setCount,v.side={},list,0,team
  local function eligible(p)
    if s.setSlots and not s.setSlots[p.slot] then return false end
    if id then
      if p.id~=id then return false end
    elseif not p.search:find(query,1,true) then return false end
    if s.setMissing and NS.CompendiumSources.owned(p.id)~=false then return false end
    return true
  end
  for _,g in ipairs(list) do
    if (not g.side or team=="both" or g.side==team or id) and matchesTree(g,s.setSpec)
      and (not s.setSource or s.setSource==g.category) then
      local path={group=g}
      for _,p in ipairs(g.all) do
        if eligible(p) then
          local row=pieceRow(ctx,p,g)
          if #path==0 then
            v.paths[#v.paths+1]=path
            v.rows[#v.rows+1]={label=g.name,key=g.key,colour={1,.8,.4}}
          end
          path[#path+1]=row
          v.rows[#v.rows+1]=row
          if not chosen or p.id==s.classItem then selected,chosen=path,row end
        end
      end
    end
  end
  v.setCount=#v.paths
  -- An exact lookup still reaches legacy and unverified IDs without adding
  -- a synthetic fourth reward path or a duplicate set to the picker.
  if id and list.lookup[id] and not s.setSource and not s.setSpec then
    local p=pieceRecord(list.lookup[id],side)
    if eligible(p) then
      chosen=pieceRow(ctx,p)
      v.lookup=chosen
      v.lookupNote=p.record.tier:find("Original",1,true) and
        ("Legacy set #"..chosen.setId..". This version is available by item ID.") or
        "No verified reward path for this item. Open the item to see its record."
      v.rows[1]=chosen
    end
  end
  v.selectedPath=selected
  if chosen then detail(ctx,v,chosen,selected and selected.group) end
  v.empty=s.setMissing and "No confirmed missing pieces. Unknown ownership is excluded." or "No pieces match these filters."
  v.change=function(key,value)
    if key=="reset" then reset(s)
    else
      if key=="setSlots" and value then
        local current=s.setSlots or {}
        current[value]=not current[value] or nil
        value=next(current) and current or nil
      end
      s[key]=value
      s.galleryTop,s.groupTop,s.setPeek=nil,nil,nil
    end
    ctx.refresh()
  end
end

function Sets.slotFilter(slot)
  if slot and slot~="All slots" then return {[slot]=true} end
end

local paper,gold,dim,blue={.95,.9,.79},{1,.8,.43},{.74,.66,.54},{.49,.76,1}
local well,face,strip,active={.068,.054,.046},{.095,.078,.065},{.153,.122,.087},{.247,.176,.093}
local green,red={.65,.86,.46},{1,.55,.46}
local function shade(i,picked) return picked and active or i%2==0 and face or well end
local function place(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  f:SetSize(w,h)
  f:Show()
end

-- The wide three-column page has room for 14 px Expressway. Skin applies
-- its one-point offset to these sizes. Keep the compact type unchanged.
local function setCanvas(ui,host)
  local pool,tile,finish=ui.canvas(host,ui.ctx)
  if ui.w<1320 then return pool,tile,finish end
  local size=ui.w>=1380 and 15 or 14
  local function label(x,y,w,h,info)
    if info.label and (not info.role or info.role=="pgBody" or info.role=="line") then
      info.fontSize=size
    end
    return tile(x,y,w,h,info)
  end
  return pool,label,finish
end

-- Independent scrolling in the three panels. Keep the saved first row when
-- a larger window can display the whole list, and only change it on input.
local function viewport(ui,key,rows,y,h,x,w,reveal)
  local host,s=ui.host,ui.s
  local last,total=1,0
  for i=#rows,1,-1 do
    total=total+rows[i].height
    if total>h then last=i+1 break end
  end
  local first=min(last,max(1,s[key] or 1))
  if reveal and not s[key] then
    local bottom=0
    for i=1,reveal do bottom=bottom+rows[i].height end
    while bottom>h and first<reveal do
      bottom=bottom-rows[first].height
      first=first+1
    end
    if first>1 then s[key]=first end
  end
  local function update(value)
    value=min(last,max(1,value))
    if value~=first then
      s[key]=value
      NS.Skin.tipHide()
      ui.paint()
    end
  end
  local function scroll(delta) update(first-delta) end
  local grips=ui.grips
  local bar=grips[key]
  if last>1 and host.GetFrameLevel then
    if not bar then
      bar={}
      grips[key]=bar
      bar.frame=NS.CompendiumShell.scrollThumb(host,function() return bar.first end,
        function(start,dy)
          bar.update(floor(start+dy*(bar.last-1)/bar.travel+.5))
        end)
      bar.frame:SetFrameLevel((host:GetFrameLevel() or 1)+3)
    end
    local height=max(18,floor(h*(#rows-last+1)/#rows))
    bar.first,bar.last,bar.travel,bar.update=first,last,h-height,update
    place(bar.frame,host,x+w-7,y+floor(bar.travel*(first-1)/(last-1)),7,height)
    bar.used=true
  end
  return first,scroll
end
local function drawSpecs(tile,g,x,y,w,bg,scroll,action)
  local start=x+floor((w-24*#g.trees)/2)
  for i,t in ipairs(g.trees) do
    tile(start+(i-1)*24,y,23,23,{icon=t.icon,bg=bg,tip={t.name,g.path or g.name,"Suggested specialization"},
      wheel=scroll,action=action})
  end
end
local function countSlots(selected)
  local count,slot=0,nil
  for name in pairs(selected or {}) do count=count+1 slot=name end
  return count==0 and "All slots" or count==1 and slot or (count.." slots")
end
local function closeMenu(ui)
  local menu=rawget(ui.host,"setMenu")
  if menu then NS.Window.popupClose(menu) end
end
local function menuRows(ui,key)
  local v,s=ui.v,ui.s
  local choices={}
  local function option(label,value,icon,tip)
    local selected=s[key]==value or key=="setSlots" and s.setSlots and s.setSlots[value]
    local count=key=="setSource" and (v.cat.sourceCount[value] or #v.cat)
    choices[#choices+1]={label=label,active=selected,icon=icon,tip=tip,bg=selected and active or face,count=count,
      action=function()
        if key~="setSlots" then closeMenu(ui) end
        v.change(key,value)
      end}
  end
  if key=="setSlots" then
    option("All slots")
    for _,name in ipairs(v.cat.slots) do option(name,name) end
    return "Set pieces",choices
  elseif key=="setSpec" then
    option("Any spec")
    for _,t in ipairs(v.cat.trees) do option(t.name,t.id,t.icon,"Suggested from set bonuses and rewards.") end
    return "Suggested spec",choices
  elseif key=="setSource" then
    option("All sources")
    for _,name in ipairs(v.cat.sources) do option(name,name) end
    return "Set source",choices
  end
end
local function menu(ui,key,x,y)
  local host=ui.host
  local popup=rawget(host,"setMenu")
  if not popup then
    popup=CreateFrame("Frame",nil,host)
    popup:Hide()
    popup:EnableMouse(true)
    NS.Skin.rect(popup,well):SetAllPoints(popup)
    NS.Skin.edge(popup,{.4,.32,.21})
    host.setMenu=popup
  end
  local function closed()
    NS.Skin.tipHide()
    popup.key=nil
    local pool=rawget(popup,"spellPool")
    if pool then
      for i=1,pool.count do
        local b=pool[i]
        b:Hide()
        b.info,b.activate=nil,nil
      end
      pool.count=0
    end
  end
  if NS.Window.popupShown()~=popup then
    if not NS.Window.popup(popup,closed,"class set filters") then return end
  end
  popup.key=key
  local title,choices=menuRows(ui,key)
  local width=min(ui.small and 245 or 284,ui.w-10)
  local height=min(ui.small and 32 or 39,floor((ui.h-y-42)/#choices))
  local left=min(x,ui.w-width-3)
  place(popup,host,left,y,width,height*#choices+40)
  local pool,tile,finish=setCanvas(ui,popup)
  tile(5,5,width-68,29,{label=title,color=gold,role="pgHead",bg=strip})
  tile(width-63,5,58,29,{label="Done",color=blue,align="CENTER",bg=strip,action=function() closeMenu(ui) end})
  for i,choice in ipairs(choices) do
    local top=35+(i-1)*height
    tile(5,top,width-(choice.count and 50 or 10),height-1,choice)
    if choice.count then
      tile(width-45,top,40,height-1,{label=choice.count,bg=choice.bg,align="RIGHT",color=gold,action=choice.action})
    end
  end
  finish()
  for i=1,pool.count do pool[i]:SetFrameLevel((popup:GetFrameLevel() or 5)+1) end
end
local function controls(ui,tile)
  local s,v,w,ctx=ui.s,ui.v,ui.w,ui.ctx
  local x=0
  for _,name in ipairs({"Gallery","Sets","Sources","List"}) do
    local width=name=="List" and 49 or 73
    tile(x,2,width-3,28,{label=name=="Sets" and ("Sets  "..#v.cat) or name,modeName=name,align="CENTER",
      active=name=="Sets",action=function()
        if name=="Sets" then return end
        s.revealClassItem=name=="List" and s.classItem or nil
        s.classItemMode,s.galleryTop,s.scroll,s.groupTop=name,nil,0,nil
        s.shellCursor,s.shellTarget,s.setPeek=nil,nil,nil
        s.classSlot,s.classCoverage="All slots","All items"
        ctx.refresh()
      end})
    x=x+width
  end
  local collapse=ui.small and s.hideSetFilters
  if ui.small then
    tile(x,2,79,28,{label=collapse and "+ Filters" or "- Filters",align="CENTER",color=gold,
      action=function() s.hideSetFilters=not s.hideSetFilters ctx.refresh() end})
    x=x+84
  end
  if collapse then
    tile(x+5,2,w-x-10,28,{label=v.setCount.." sets   ·   "..countSlots(s.setSlots).."   ·   "
      ..(s.setSource or "All sources")..(s.setMissing and "   ·   Missing only" or ""),align="RIGHT",color=dim})
    return 37
  end
  local spec="Any spec"
  for _,t in ipairs(v.cat.trees) do if t.id==s.setSpec then spec=t.name end end
  local span=min(680,w-x-8)
  local at=w-span
  local width=floor((span-(ui.small and 147 or 185))/3)
  local popup=rawget(ui.host,"setMenu")
  for i,k in ipairs({"setSpec","setSlots","setSource"}) do
    local label=({spec,countSlots(s.setSlots),s.setSource or "All sources"})[i]
    local start=at
    tile(at,2,width-4,28,{label=label.."  >",role="pgBody",active=s[k]~=nil,bg=s[k] and active or strip,tip=label,key=k,
      action=function() menu(ui,k,start,32) end})
    if popup and rawget(popup,"key")==k and NS.Window.popupShown()==popup then menu(ui,k,start,32) end
    at=at+width
  end
  local missingWidth=ui.small and 95 or 120
  tile(at,2,missingWidth-4,28,{label="Missing only",align="CENTER",active=s.setMissing,bg=s.setMissing and active or strip,key="setMissing",
    tip="Only show pieces confirmed absent from inventory and bank.",action=function() v.change("setMissing",not s.setMissing) end})
  at=at+missingWidth
  tile(at,2,w-at,28,{label="Reset",align="CENTER",color=gold,action=function() v.change("reset") end})
  return 37
end

local function library(ui,tile,x,y,w,h)
  local paths=ui.v.paths
  local entries,current,section,note={},nil,nil,false
  for _,path in ipairs(paths) do
    local g=path.group
    local family=g.category
    if g.side and ui.v.side~=g.side then family=family.."   ·   "..sides[g.side] end
    if not section or section.label~=family then
      section={label=family,count=0,height=32}
      entries[#entries+1]=section
    end
    if g.req:find("*",1,true) then note=true end
    section.count=section.count+1
    entries[#entries+1]={path=path,height=33}
    if path==ui.v.selectedPath then current=#entries end
  end
  local stop=y+h-(note and 62 or 34)
  local first,scroll=viewport(ui,"groupTop",entries,y+30,stop-y-30,x,w,current)
  tile(x,y,w,h,{bg=well,wheel=scroll})
  local right=x+w-8
  local nameWidth=w-202
  local function draw(label,g,path,index)
    local chosen=path==ui.v.selectedPath and path~=nil
    local function pick()
      if chosen then return end
      ui.s.galleryTop,ui.s.setPeek=nil,nil
      path[1].preview()
    end
    local height=index and 33 or 30
    local bg=not index and face or shade(index,chosen)
    local function cell(left,width,value,ink,align)
      tile(left,y,width,height,{label=value,bg=bg,color=ink,align=align,
        action=path and pick,tip=g and g.tip,wheel=scroll,wrap=true})
    end
    cell(x,nameWidth,label,chosen and gold or index and paper or dim)
    cell(x+nameWidth,79,not g and "Spec" or nil,dim,"CENTER")
    cell(right-115,59,g and g.req or "Req",index and paper or dim,"RIGHT")
    cell(right-56,56,g and g.ilvl or "iLvl",index and gold or dim,"RIGHT")
    if g then drawSpecs(tile,g,x+nameWidth,y+5,79,bg,scroll,pick) end
    if chosen then tile(x,y,3,height,{bg=gold,wheel=scroll}) end
  end
  draw("Set")
  y=y+30
  for i=first,#entries do
    local e=entries[i]
    if y+e.height>stop then break end
    if e.path then
      local g=e.path.group
      local title=g.id==1667 and (g.path=="Feline" or g.path=="Guardian") and g.name.." ("..g.path..")" or g.name
      draw(title,g,e.path,i)
    else
      tile(x,y,w-58,32,{label=e.label,bg=strip,color=gold,wheel=scroll})
      tile(right-50,y,50,32,{label=e.count,bg=strip,color=dim,align="RIGHT",wheel=scroll})
    end
    y=y+e.height
  end
  if note then tile(x,stop,w,28,{label="* Level 58 quest. No equip level listed.",color=dim,bg=well}) end
  local bottom=ui.h-32
  tile(x,bottom,w-226,30,{label=#paths.." of "..#ui.v.cat.." sets",color=dim,bg=well})
  local at=x+w-226
  for i,side in ipairs({"H","A","both"}) do
    local width=({63,76,87})[i]
    tile(at,bottom,width-2,30,{label=sides[side] or "All PvP sets",active=side==ui.v.side,align="CENTER",
      color=side==ui.v.side and gold or blue,tip="Browse "..(sides[side] or "both factions").." PvP sets",
      action=function() ui.v.change("setPvp",side) end})
    at=at+width
  end
end
local function middle(ui,tile,x,y,w,h)
  local path,d=ui.v.selectedPath,ui.v.detail
  local g=path.group
  local lines,pick={},nil
  for _,r in ipairs(path) do
    lines[#lines+1]={row=r,height=39}
    if r.selected then pick=#lines end
  end
  lines[#lines+1]={title="Set bonuses",height=36}
  for _,bonus in ipairs(d.bonuses) do lines[#lines+1]={bonus=bonus,height=28} end
  if #d.bonuses==0 then lines[#lines+1]={missing=true,height=28} end
  local top,bottom=y+(ui.small and 92 or 119),y+h-34
  local first,scroll=viewport(ui,"galleryTop",lines,top,bottom-top,x,w,pick)
  local right=x+w-9
  tile(x,y,w,h,{wheel=scroll,bg=well})
  local titleHeight=ui.small and 25 or 34
  tile(x+4,y,w-96,titleHeight,{label=g.name,color=paper,role=ui.small and "name" or "zone",tip=g.tip,wheel=scroll})
  drawSpecs(tile,g,right-82,y+floor((titleHeight-23)/2),82,well,scroll)
  y=y+titleHeight
  tile(x+4,y,w-189,23,{label=g.category..(g.path and "  ·  "..g.path or ""),color=dim,tip=g.tip,wheel=scroll})
  tile(right-176,y,176,23,{label=g.levels,color=gold,align="RIGHT",wheel=scroll})
  y=y+23
  local count=d.known==0 and "Collection unknown" or d.collected.." / "..#g.all..(g.path and " in this path" or " collected")
  if d.known>0 and d.known<#g.all then count=d.collected.." held, "..(#g.all-d.known).." unknown" end
  local worn=d.uncertain and d.equipped==0 and "Equipment unknown"
    or d.equipped..(d.uncertain and "+" or "")..(g.path and " equipped in set" or " equipped")
  local countHeight=ui.small and 21 or 30
  local available=right-x-272
  tile(x,y,144,countHeight,{label=count,color=paper,bg=strip,
    tip={d.collected.." collected in "..(g.path or g.name),d.known.." pieces with known ownership"},wheel=scroll})
  tile(right-128,y,128,countHeight,{label=worn,color=gold,align="RIGHT",bg=strip,
    tip="Bonus progress counts equipped pieces across the entire set.",wheel=scroll})
  local step=available/#g.all
  tile(x+144,y,available,countHeight,{bg=strip,wheel=scroll})
  for i,p in ipairs(g.all) do
    local has=d.ownership[p.id]
    tile(x+144+floor((i-1)*step),y+floor(countHeight/2)-3,floor(step)-2,6,
      {bg=has and green or has==false and {.36,.28,.19} or {.24,.22,.21},wheel=scroll,
      tip={p.label,has and "Collected" or has==false and "Missing" or "Ownership unknown"}})
  end
  y=y+countHeight
  local slotW,levelW=70,40
  local nameWidth=right-x-slotW-2*levelW
  local function draw(row,i)
    local selected=row and row.selected
    local bg=not row and face or shade(i,selected)
    local height=row and 39 or top-y
    local function select()
      ui.s.setPeek=ui.small
      row.preview()
    end
    local function cell(left,width,text,ink,align,icon)
      tile(left,y,width,height,{label=text,color=ink or dim,align=align,icon=icon,wrap=true,bg=bg,
        action=row and select,wheel=scroll,item=row and row.item,tip=row and row.tip})
    end
    cell(x,nameWidth,row and row.label or "Piece",row and row.colour,nil,row and row.icon)
    cell(x+nameWidth,slotW,row and row.slot or "Slot")
    cell(right-2*levelW,levelW,row and row.req or "Req",row and paper,"RIGHT")
    cell(right-levelW,levelW,row and (row.itemLevel or "-") or "iLvl",row and gold,"RIGHT")
    if selected then tile(x,y,3,height,{bg=gold,wheel=scroll}) end
  end
  draw()
  y=top
  for i=first,#lines do
    local l=lines[i]
    if y+l.height>bottom then break end
    if l.row then draw(l.row,i)
    elseif l.title then
      tile(x,y,w-193,l.height,{label=l.title,color=paper,role="name",bg=face,wheel=scroll})
      tile(right-184,y,184,l.height,{label=g.levels,color=gold,align="RIGHT",bg=face,wheel=scroll})
    elseif l.bonus then
      local threshold,spell,label=unpack(l.bonus)
      local unlocked=d.equipped>=threshold
      local colour=unlocked and green or dim
      local tip={label,threshold.." pieces required",worn}
      tile(x+3,y+2,26,24,{label=threshold,bg=strip,color=unlocked and green or gold,align="CENTER",
        tip=tip,spell=spell,wheel=scroll})
      tile(x+31,y,w-42,l.height,{label=label,color=colour,tip=tip,spell=spell,wheel=scroll,wrap=true})
    else tile(x,y,w-8,28,{label="No confirmed bonuses.",color=dim,wheel=scroll}) end
    y=y+l.height
  end
  local note=ui.small and ui.s.setPeek and g.req:find("*",1,true)
  tile(x+2,bottom,w-135,32,{label=note and "* Level 58 quest. No equip level listed." or "Shift-click to link a piece",
    role="line",color=dim,wrap=true})
  if ui.small and not ui.s.setPeek then
    tile(right-125,bottom,125,32,{label="Compare >",color=blue,align="RIGHT",
      action=function() ui.s.setPeek=true ui.paint() end})
  elseif #path<#g.all then
    tile(right-125,bottom,125,32,{label="All pieces >",color=blue,align="RIGHT",
      tip="Clear filters and keep this reward path selected.",action=function()
        local side=ui.s.setPvp
        reset(ui.s)
        ui.s.setPvp=g.side or side
        ui.ctx.refresh()
      end})
  elseif ui.small then
    local atEnd=(ui.s.galleryTop or 0)>#path
    tile(right-125,bottom,125,32,{label=atEnd and "< Pieces" or "Bonuses >",color=blue,align="RIGHT",
      action=function()
        ui.s.galleryTop=#path+1
        if atEnd then ui.s.galleryTop=nil end
        ui.paint()
      end})
  end
end

local function amount(value,stat,signed)
  if value==nil then return "-" end
  if type(value)~="number" then return value end
  local text=NS.CompendiumGearStats.percent[stat] and string.format("%.2f%%",value) or NS.CompendiumGearStats.number(value)
  return signed and value>0 and "+"..text or text
end

-- A confirmed contact can have a zone and a separate entrance. Keep the
-- text links beside one reusable map. Unmapped places remain text-only.
local function contactMap(ui,spot,x,y,width,height,scroll)
  if not (NS.WikiMap and ui.host.GetFrameLevel) then return end
  local index=ui.usedMaps+1
  local frame=ui.maps[index]
  if not frame then
    frame=CreateFrame("Frame",nil,ui.host)
    frame:SetFrameLevel((ui.host:GetFrameLevel() or 1)+2)
    frame.map=CreateFrame("Frame",nil,frame)
    frame.map:SetPoint("CENTER",frame,"CENTER")
    ui.maps[index]=frame
  end
  place(frame,ui.host,x,y,width,height)
  -- CandleMap lays out at a minimum native size. Scale the full canvas
  -- into this contact card so a pin by the map edge remains visible.
  local map=frame.map
  local scale=min(1,width/NS.Map.MIN_W,height/NS.Map.MIN_H)
  map:SetSize(width/scale,height/scale)
  map:SetScale(scale)
  local spec={map=spot.map,x=spot.x,y=spot.y,label=spot.label,
    embed={source=true,zoom=2.4,cx=spot.x/100,cy=spot.y/100}}
  if not NS.WikiMap.thumb(map,spec) then frame:Hide() return end
  local thumb=NS.WikiMap.thumbOf(map)
  if not thumb.m:View().drawn then frame:Hide() return end
  ui.usedMaps=index
  thumb.band:Hide()
  thumb.at:Hide()
  thumb.btn:SetShown(spec.embed.canShow==true)
  thumb.btn:EnableMouse(spec.embed.canShow==true)
  thumb.btn:EnableMouseWheel(true)
  thumb.btn:SetScript("OnMouseWheel",function(_,n) scroll(n) end)
  return true
end
local function hideMaps(maps,used)
  for i=used+1,#maps do
    local frame=maps[i]
    local thumb=NS.WikiMap.thumbOf(frame.map)
    if thumb then thumb.btn:SetScript("OnMouseWheel",nil) end
    frame:Hide()
  end
end

local function profile(ui,tile,x,y,w,h)
  local d=ui.v.detail
  local lines={}
  local function append(info,height) info.height=height lines[#lines+1]=info end
  local other,target=d.other,d.target
  local equipped=other and other.name or target.status
  local label=target.name or "Equipped"
  append({equipped=equipped},ui.small and 36 or 48)
  if target.warning then append({fact={label=target.warning}},28) end
  if #d.comparison>0 then
    append({header=true},28)
    for _,stat in ipairs(d.comparison) do append({stat=stat},28) end
  end
  local index=1
  while index<=#d.lines do
    local entry=d.lines[index]
    index=index+1
    if entry.spot then
      local contact={entry}
      while d.lines[index] and (d.lines[index].action or {}).kind=="place" do
        contact[#contact+1]=d.lines[index]
        index=index+1
      end
      append({contact=contact},max(84,28*#contact))
    else
      local length=#entry.label*7
      local twoLines=not entry.section and length>(entry.value and w*.59 or w-25)
      append({fact=entry},entry.section and 34 or twoLines and 38 or 28)
    end
  end
  local top,bottom=y+(ui.small and 59 or 72),y+h-39
  local first,scroll=viewport(ui,"setFactsTop",lines,top,bottom-top,x,w)
  tile(x,y,w,h,{bg=face,wheel=scroll})
  local right=x+w-11
  local size=top-y-13
  local function heading(px,py,width,height,text,icon,role,ink)
    tile(px,py,width,height,{label=text,role=role,icon=icon,color=ink or d.colour,bg=face,wheel=scroll,wrap=true,
      tip=d.tip,item=d.item,action=d.open})
  end
  heading(x+6,y+6,size,size,nil,d.icon)
  heading(x+size+10,y+2,w-size-20,top-y-25,d.title,nil,ui.small and "name" or "title")
  heading(x+size+10,top-24,w-size-20,22,d.subtitle,nil,"line",dim)
  y=top
  for i=first,#lines do
    local line=lines[i]
    local height=line.height
    if y+height>bottom then break end
    if line.equipped then
      local link=other and {kind="item",id=target.id,variant=target.link}
      local second=target.alternate
      local action=second and function()
        ui.s.targetSlot=second.slot
        ui.ctx.refresh()
      end or nil
      tile(x+4,y,96,height,{label=label..(second and " >" or ""),color=action and blue or dim,wheel=scroll,action=action})
      local record=link and NS.WikiItem.record(target.id)
      tile(x+100,y,w-110,height,{label=line.equipped,color=link and blue or dim,
        icon=link and (record and record.icon or {item=target.id}),
        item=link and target.id,itemVariant=link and target.link,wheel=scroll,action=link,wrap=true})
    elseif line.header or line.stat then
      local entry=line.stat
      local bg=line.header and strip or shade(i)
      local width=floor((w-15)*.188)
      local function cell(px,cw,text,ink,align)
        tile(px,y,cw,height,{label=text,align=align,color=ink,role="pgBody",bg=bg,
          tip=entry and entry.tip,wheel=scroll,wrap=true})
      end
      local change=entry and entry.delta
      local delta=change and (change>0 and green or change<0 and red) or paper
      cell(x+4,w-15-width*3,entry and entry.label or "Stat",entry and paper or dim)
      cell(right-width*3,width,entry and amount(entry.old,entry.stat) or "Equipped",dim,"RIGHT")
      cell(right-width*2,width,entry and amount(entry.value,entry.stat) or "Selected",entry and paper or dim,"RIGHT")
      cell(right-width,width,entry and amount(entry.delta,entry.stat,true) or "Change",entry and delta or dim,"RIGHT")
    elseif line.contact then
      local mapWidth=min(147,floor(w*.33))
      local mapped=contactMap(ui,line.contact[1].spot,right-mapWidth,y+2,mapWidth,height-4,scroll)
      local span=right-x-4-(mapped and mapWidth+5 or 0)
      local step=floor(height/#line.contact)
      for j,f in ipairs(line.contact) do
        local split=f.value and floor(span*.60) or span
        local top=y+(j-1)*step
        tile(x+4,top,split,step,{label=f.label,color=f.action and blue or paper,bg=face,wrap=true,
          action=f.action,tip=f.tip or f.label,wheel=scroll})
        if f.value then
          tile(x+4+split,top,span-split,step,{label=f.value,color=gold,bg=face,wrap=true,
            action=f.action,tip=f.tip or f.label,wheel=scroll,align="RIGHT"})
        end
      end
    else
      local f=line.fact
      local bg=f.section and strip or face
      local span=right-x-4
      local split=f.value and floor(span*.59) or span
      local function cell(px,cw,text,align,ink)
        tile(px,y,cw,height,{label=text,role=f.section and "pgHead" or "pgBody",wrap=true,
          color=ink,bg=bg,align=align,item=f.item,action=f.action,wheel=scroll,tip=f.tip or f.label})
      end
      cell(x+4,split,f.label,"LEFT",f.section and gold or f.action and blue or paper)
      if f.value then cell(x+4+split,span-split,f.value,"RIGHT",f.section and dim or gold) end
    end
    y=y+height
  end
  if ui.small or ui.v.lookup then
    tile(x+6,bottom,w-155,34,{label="< Back to sets",color=blue,action=function()
      if ui.v.lookup then return ui.v.change("reset") end
      ui.s.setPeek=nil ui.paint()
    end})
  end
  tile(right-132,bottom,132,34,{label="Open item  >",align="CENTER",item=d.item,action=d.open,bg=active,tip=d.tip,color=gold})
end

function Sets.mount(ctx,v,canvas)
  local s=ctx.state
  v.customKey,v.customDetail="ClassSets",false
  local rows,selected={},nil
  for _,r in ipairs(v.rows) do
    if r.item then rows[#rows+1]=r end
    if r.selected then selected=#rows end
  end
  v.onKey=function(key)
    if not selected then return end
    if key=="ENTER" then return ctx.activate(rows[selected].action) end
    if key=="UP" or key=="DOWN" then
      local row=rows[selected+(key=="UP" and -1 or 1)]
      if row then
        s.galleryTop,s.groupTop=nil,nil
        row.preview()
      end
    end
  end
  v.custom=function(host,w,h)
    local grips=rawget(host,"setGrips") or {}
    local maps=rawget(host,"setMaps") or {}
    host.setGrips,host.setMaps=grips,maps
    if host.SetScript and not rawget(host,"setHooks") then
      host.setHooks=true
      host:SetScript("OnHide",function()
        local popup=rawget(host,"setMenu")
        if popup then NS.Window.popupClose(popup) end
        local pool=rawget(host,"spellPool")
        if pool then
          for i=1,pool.count do
            local b=pool[i]
            b:Hide()
            NS.CompendiumItemActions.bind(b,nil)
            b.info,b.activate=nil,nil
          end
          pool.count=0
        end
        for _,bar in pairs(grips) do bar.frame:Hide() bar.update=nil end
        hideMaps(maps,0)
      end)
    end
    local ui={host=host,w=w,h=h,ctx=ctx,s=s,v=v,canvas=canvas,grips=grips,maps=maps,small=w<1170}
    function ui.paint()
      ui.usedMaps=0
      for _,bar in pairs(grips) do bar.used=nil end
      local _,tile,finish=setCanvas(ui,host)
      local y=controls(ui,tile)
      local height=h-y
      local gap=ui.small and 7 or 12
      local left=floor((w-gap)*(ui.small and .49 or .33))
      local right=ui.small and 0 or floor((w-gap)*.32)
      local center=w-left-gap-(right>0 and right+gap or 0)
      if ui.small and s.setPeek and v.selectedPath then profile(ui,tile,0,y,left,height)
      else library(ui,tile,0,y,left,height) end
      if v.selectedPath then
        middle(ui,tile,left+gap,y,center,height)
        if not ui.small then profile(ui,tile,w-right,y,right,height) end
      elseif v.lookup then
        tile(6,y+39,left-12,38,{label="Catalogue item  #"..v.lookup.item,color=gold})
        tile(6,y+78,left-12,52,{label=v.lookupNote,
          color=dim,wrap=true})
        profile(ui,tile,left+gap,y,w-left-gap,height)
      else
        tile(left+gap,y,w-left-gap,53,{label=v.empty,wrap=true,color=dim})
        tile(left+gap,y+56,124,30,{label="Reset filters",action=function() v.change("reset") end,color=blue})
      end
      finish()
      hideMaps(maps,ui.usedMaps)
      for _,bar in pairs(grips) do if not bar.used then bar.frame:Hide() bar.update=nil end end
    end
    ui.paint()
  end
end
