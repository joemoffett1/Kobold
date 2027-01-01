-- A recipe is addressed by crafting spell, never by its pattern or its product.
local NS=KoboldsCandleNS
local W,PD,WD,WI=NS.Wiki,NS.WikiProfData,NS.WikiData,NS.WikiItem
local Recipes={}
NS.CompendiumRecipes=Recipes
local function item(id) return {kind="item",id=id} end
local function name(id) return WI.name(id) or ("Item "..id) end
local P=NS.CompendiumProfessions
local function icon(id) return P.icon(id) end
local function view()
  local visit=W.visit() or {}
  visit.redesign=visit.redesign or {}
  return visit.redesign
end

-- Keep only the current material's index. Wiki.wait cancels pending work on navigation.
local job,used
local function here() return W.current() and W.current().kind=="recipe" end
PD.showing.recipe=here
W.listen(function(why)
  if why=="page" and not here() and used then
    job,used=nil,nil
    PD.left(NS.after,NS.WikiProf.LIST_KEEP)
  end
end)
function Recipes.prepare(id)
  used=true
  local d=PD.data()
  if not d.ready then
    W.wait({step=PD.step})
    return {title="Recipe"}
  end
  local r=PD.recipeOf(id)
  local state=view()
  -- Deep links from the profession table seed this visit once. A manual
  -- tab change and subsequent Back must not reset it to the original link.
  if r and not state.recipeSeeded then
    local entry=W.current()
    local key=entry and entry.variant
    if key=="teachers" then state.teachers=true end
    local wanted=type(key)=="string" and tonumber(key:match("^material:(%d+)$"))
    if wanted then
      for i,a in ipairs(r.mats or {}) do
        if a.item==wanted then state.material,state.tradePick=i,wanted break end
      end
    end
    state.recipeSeeded=true
  end
  local mat=r and state.material and r.mats[state.material]
  if mat then
    local f=WD.item(mat.item)
    if f and (not job or f~=job.facts) then job={facts=f} end
    if f and not f.ready then
      W.wait({step=function()
        WD.step()
        return not (f.ready or f.cancelled or f.dropped) and WD.busy()
      end,cancel=function() WD.cancel(f) end})
    elseif f and not job.result then
      if not job.step then job.result=WI.acquisitions(f,true,NS.env(),nil,job) end
      if job.step then W.wait({step=job.step}) end
    end
  else job=nil end
  return {title=r and r.name or "Recipe"}
end

local function sourceLink(x)
  local kind=({creature="creature",object="object",zone="place",item="item"})[x.holder]
  if kind then return {kind=kind,id=x.id} end
end

local gold,dim,ink,blue={1,.82,.48},{.73,.66,.54},{.94,.88,.78},{.42,.72,1}
local stripe,well,chosen={.14,.11,.09},{.085,.07,.055},{.25,.19,.12}
local min,max,floor=math.min,math.max,math.floor
local function preview(id,c)
  local out={}
  local function add(label,target,note)
    out[#out+1]={label=label,action=target,note=note}
  end
  for _,spell in ipairs(c and c.makes and c.makes(id) or {}) do
    local craft=PD.recipeOf(spell)
    if craft then
      add("Craft · "..(PD.name(craft.sl) or "Recipe"),{kind="recipe",id=spell},
        craft.learnFrom~="client" and craft.learnAt and "Skill "..craft.learnAt)
    end
  end
  local label,kind,source=WD.itemAcquisition(id)
  if label and kind and source then
    add(label,{kind=kind,id=source},kind=="creature" and WI.zoneOf("creature",source) or nil)
  end
  if c and c.sellers then
    for _,v in ipairs(c.sellers(id)) do
      if #out>=5 then break end
      if source~=v.npc and not W.hidden("creature",v.npc) then
        local npc=PD.npc(v.npc)
        if npc and npc.name then add("Vendor · "..npc.name,{kind="creature",id=v.npc},WI.zoneOf("creature",v.npc)) end
      end
    end
  end
  return out
end

local function quantity(host,m,count,x)
  local edit=rawget(host,"craftQuantity")
  if not edit then
    local skin=NS.Skin
    edit=CreateFrame("EditBox",nil,host)
    host.craftQuantity=edit
    edit:SetAutoFocus(false)
    skin.font(edit,"input")
    skin.rect(edit,well):SetAllPoints(edit)
    skin.edge(edit,skin.C.edge)
    skin.call(edit,"SetTextInsets",5,4,0,0)
    skin.call(edit,"SetNumeric",true)
    skin.call(edit,"SetMaxLetters",3)
    edit:SetSize(44,30)
    edit:SetScript("OnTextChanged",function(box,user)
      if user and tonumber(box:GetText()) then box.change(box:GetText()) end
    end)
    edit:SetScript("OnEditFocusGained",function(box) box:HighlightText() end)
    edit:SetScript("OnEditFocusLost",function(box) box:SetText(tostring(box.amount)) end)
    local function done(box) box:ClearFocus() end
    edit:SetScript("OnEnterPressed",done)
    edit:SetScript("OnEscapePressed",done)
    edit:SetScript("OnHide",function(box) box:ClearFocus() box.change=nil end)
  end
  edit:ClearAllPoints()
  edit:SetPoint("TOPLEFT",host,"TOPLEFT",x+65,-120)
  edit.change,edit.amount=m.setCrafts,count
  if edit:GetText()~=tostring(count) then edit:SetText(tostring(count)) end
end

local function teacherMap(row)
  if not row or not row.cellActions then return end
  local id=row.cellActions[2].id
  local npc=NS.DB.npc(row.action.id,NS.WikiCreature.side())
  if not npc or not npc.spawns or not npc.spawns[id] then return end
  local map=NS.WikiMap.itemSource({map=id,zone=row.cells[2],location={instances={},spawns=npc.spawns}})
  if #map.marks>0 then return map end
end

-- The wide schematic keeps the selected trainer and their zone beside the
-- batch. Its rows are the same faction-filtered records as Learned from.
local function teaching(host,m,cell,x,w,h)
  local rows=m.teaching
  local n=#rows
  cell(x,0,w,32,"Learned from   "..n,m.tabs[2].action,"Browse teachers and patterns",nil,gold,stripe,"name")
  if n==0 then cell(x,33,w,25,"No trainer or pattern recorded.",nil,nil,nil,dim) return end
  local map=m.teacherMap
  local mh=map and min(floor(h*.41),floor(w*.67)) or 0
  local capacity=max(1,floor((h-mh-64)/24))
  local selected=m.teacherRow
  local top=max(0,min(n-capacity,selected-floor(capacity/2)))
  local split=floor(w*.56)
  for i=top+1,min(n,top+capacity) do
    local row=rows[i]
    local y=34+24*(i-top-1)
    local bg=i==selected and chosen or i%2==0 and stripe or well
    cell(x,y,split,23,row.label,i==selected and row.action or function() m.selectTeacher(i) end,
      row.tip or row.label,row.icon,ink,bg,"pgBody",nil,nil,row.action.kind=="item" and row.action.id or nil)
    cell(x+split,y,w-split,23,row.cells[2]~="" and row.cells[2] or row.cells[1],
      row.cellActions and row.cellActions[2] or row.action,nil,nil,blue,bg,"pgBody","RIGHT")
  end
  local y=35+24*min(n,capacity)
  cell(x,y,32,25,"<",selected>1 and function() m.selectTeacher(selected-1) end,"Previous",nil,gold,stripe,"body","CENTER")
  cell(x+32,y,w-64,25,rows[selected].label,rows[selected].action,"Open record",nil,blue,stripe,"body","CENTER")
  cell(x+w-32,y,32,25,">",selected<n and function() m.selectTeacher(selected+1) end,"Next",nil,gold,stripe,"body","CENTER")
  if map then
    host.teacher=rawget(host,"teacher") or CreateFrame("Frame",nil,host)
    local f=host.teacher
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",host,"TOPLEFT",x,-y-27)
    f:SetSize(w,mh)
    f:Show()
    if not NS.WikiMap.thumb(f,map) then f:Hide() end
  end
end

-- The table and the map share a visit with the recipe. Only the open
-- material owns a source index, even when switching back and forth.
local function inlineSources(host,m,draw,x,w,h,mapX,mapW)
  local list=m.expanded
  local rows=list.rows
  local map=list.detail.map
  local narrow=not mapX
  local floorY=narrow and (list.record and h-min(166,floor(h*.4)) or h) or h
  local label=list.detail.title.."  ·  "..#rows
  draw(x,0,w-81,30,label,list.detail.lines[1].action,"Open material",list.detail.icon,gold,stripe,"name")
  draw(x+w-81,0,81,30,"Fewer",list.tabs[1].action,"Collapse sources",nil,gold,chosen,"body","CENTER")
  local rh=list.rowHeight or 22
  local capacity=max(1,floor((floorY-82)/rh))
  local n=#rows
  local top=max(0,min(n-capacity,list.top))
  if list.focus then top=max(list.focus-capacity,min(top,list.focus-1)) end
  list.top,list.capacity=top,capacity
  list.rememberTop(top)
  host:EnableMouseWheel(true)
  host:SetScript("OnMouseWheel",function(_,d) list.scrollTo(top-d*3) end)
  local cols={0,floor(w*.40),floor(w*.58),w-73,w}
  for j,col in ipairs(list.columns or {}) do
    draw(x+cols[j],31,cols[j+1]-cols[j],23,col.label,col.action,col.label,nil,gold,stripe,"line")
  end
  if n==0 then draw(x,56,w,26,list.empty,nil,nil,nil,dim) end
  for i=top+1,min(n,top+capacity) do
    local row=rows[i]
    local bg=row.selected and chosen or i%2==0 and stripe or well
    for j=1,4 do
      local text=j==1 and row.label or row.cells[j-1]
      local open=j==1 and row.selected and row.preview
      draw(x+cols[j],55+(i-top-1)*rh,cols[j+1]-cols[j],rh-1,text,open or row.action,
        open and {row.label,"Open record"} or row.tip,nil,open and blue or ink,bg,"pgBody",nil,nil,
        row.preview and row.preview.kind=="item" and row.preview.id or nil)
    end
  end
  if n>0 then
    local y=floorY-26
    draw(x,y,32,24,"<",top>0 and function() list.scrollTo(top-capacity) end,"Previous",nil,gold,stripe,"body","CENTER")
    draw(x+32,y,w-64,24,(top+1).."–"..min(n,top+capacity).." / "..n.."   ·   Select a place for the map",nil,nil,nil,dim,stripe,"line","CENTER")
    draw(x+w-32,y,32,24,">",top+capacity<n and function() list.scrollTo(top+capacity) end,"Next",nil,gold,stripe,"body","CENTER")
  end
  if narrow and not list.record then return end
  local y=narrow and floorY or 0
  local a,b=mapX or x,mapW or w
  if not list.record then draw(a,y,b,30,"Select a source location to preview its map.",nil,nil,nil,dim,stripe) return end
  local record=list.record
  local size=narrow and floor(b*.49) or b
  draw(a,y,size,25,record.name,sourceLink(record),record.name,nil,blue,stripe,"pgBody")
  if not narrow then y=y+26 else a,b=a+size,b-size end
  local places=list.locations
  local index=list.locationIndex
  local step=#places>1 and 27 or 0
  if step>0 then
    local function move(delta) return function() list.location((index-1+delta)%#places+1) end end
    draw(a,y,step,25,"<",move(-1),"Previous location",nil,gold,chosen,"body","CENTER")
    draw(a+b-step,y,step,25,">",move(1),"Next location",nil,gold,chosen,"body","CENTER")
  end
  draw(a+step,y,b-2*step,25,record.zone,map and list.showMap,record.coordinates,nil,gold,stripe,"pgBody","CENTER")
  y=y+26
  if narrow then a,b=x,w end
  if map then
    host.sourceThumb=rawget(host,"sourceThumb") or CreateFrame("Frame",nil,host)
    local f=host.sourceThumb
    local mh=min(h-y,floor(b*.67))
    local mw=min(b,floor(mh*1.5))
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",host,"TOPLEFT",a+floor((b-mw)/2),-y)
    f:SetSize(mw,mh)
    f:Show()
    if NS.WikiMap.thumb(f,map) then return end
    f:Hide()
  end
  draw(a,y,b,24,map and "Open map" or "No coordinates recorded",list.showMap,nil,nil,dim,well,"line","CENTER")
end

local function plate(ctx,m,r,rank,count,adjust)
  local s=ctx.state
  local green,spec,c=P.craftFacts(r)
  local spell=c and c.spell and c.spell(r.spell)
  local cast=spell and spell.cast_ms
  local active=1
  for i,row in ipairs(m.rows) do
    if not m.expanded then row.sources=preview(row.key,c) end
    if s.tradePick==row.key then active=i end
  end
  m.activeAction=m.rows[active] and m.rows[active].action
  P.keyboard(m,s,m.rows,ctx.refresh)
  m.customKey="recipeMaterials"
  m.custom=function(host,w,h)
    local draw,finish=P.canvas(host)
    if rawget(host,"teacher") then host.teacher:Hide() end
    if rawget(host,"sourceThumb") then host.sourceThumb:Hide() end
    local left=floor(w*(m.teaching and .33 or .39))
    local right=m.teaching and floor(w*.355) or w-left-9
    local x=m.teaching and 0 or left+9
    local offset=m.teaching and right+9 or 0
    local function cell(xx,...) return draw(offset+xx,...) end
    if m.expanded then
      inlineSources(host,m,draw,x,right,h,m.teaching and offset+left+9,w-offset-left-9)
    elseif m.teaching then teaching(host,m,draw,offset+left+9,w-offset-left-9,h) end
    local product=r.item and item(r.item)
    cell(0,0,left,49,product and "Crafting details  ›" or "Crafting details",
      product,m.title,m.icon,P.quality(r.item) or gold,chosen,"title")
    local split=floor(left*.6)
    local sw=floor(split/4)
    for i,k in ipairs({"Skill","Yellow","Green","Grey"}) do
      local v=({rank,r.yellow,green,r.grey})[i]
      local colour=({{1,.58,.22},{1,.86,.30},{.49,.92,.30},dim})[i]
      cell((i-1)*sw,50,sw,24,v or "—",nil,k,nil,colour,stripe,"name")
      cell((i-1)*sw,74,sw,20,k,nil,nil,nil,dim,stripe,"line")
    end
    cell(split,50,left-split,24,cast and (cast/1000).." sec" or "—",nil,"Recorded cast time",nil,ink,stripe,"name")
    cell(split,74,left-split,20,"Cast",nil,nil,nil,dim,stripe,"line")
    local requirement=spec and ("Requires "..spec.."   ·   "..m.status) or m.status
    cell(0,97,left,22,requirement,nil,requirement,nil,ink,well,"line")
    cell(0,120,65,30,"Crafts",nil,nil,nil,dim,stripe)
    quantity(host,m,count,offset)
    cell(110,120,31,30,"−",count>1 and adjust(-1) or nil,"One fewer",nil,count>1 and gold or dim,chosen,"title")
    cell(143,120,31,30,"+",count<999 and adjust(1) or nil,"One more",nil,count<999 and gold or dim,chosen,"title")
    local makes=tostring((r.madeMin or 1)*count)
    if r.madeMax and r.madeMax~=r.madeMin then makes=makes.."–"..r.madeMax*count end
    cell(176,120,left-176,30,"Makes "..makes,product,m.title,nil,ink,stripe)
    local start=154
    local cols={0,left-144,left-97,left-49,left}
    for j,header in ipairs({"Reagents","Each","Total","Bags"}) do
      cell(cols[j],start,cols[j+1]-cols[j],20,header,nil,nil,nil,dim,stripe,"line")
    end
    local n=#m.rows
    local rh=min(39,floor((h-start-24)/max(n,1)))
    local total=min(n,4)
    local top=max(0,min(s.tradeOffset or 0,n-total))
    if active<=top or active>top+total then top=max(0,active-total) end
    local block=floor(h/max(1,total))
    if n==0 then cell(0,start+24,left,24,m.empty) end
    for i,row in ipairs(m.rows) do
      local y=start+22+(i-1)*rh
      local bg=i==active and chosen or i%2==1 and stripe or well
      local function selectRow()
        if m.expanded or active==i then return row.action() end
        s.tradePick=row.key
        ctx.refresh()
      end
      local hint=m.expanded and (i==active and "Collapse sources" or "View sources")
        or i==active and "All sources and map" or "Preview sources"
      cell(0,y,cols[2],rh-1,row.label,selectRow,{row.label,hint},row.icon,ink,bg,nil,nil,nil,row.key)
      for j=2,4 do
        local value=row.cells[j-1]
        local low=j==4 and tonumber(value) and value<row.cells[2]
        cell(cols[j],y,cols[j+1]-cols[j],rh-1,value,row.action,"View all sources",nil,
          low and {1,.52,.38} or ink,bg,"line",nil,nil,row.key)
      end
      if not m.expanded and i>top and i<=top+total then
        local yy=(i-top-1)*block
        draw(x,yy,right-115,30,row.label,item(row.key),"Open material",row.icon,P.quality(row.key) or ink,bg,"name")
        draw(x+right-115,yy,115,30,"All sources  ›",row.action,"All sources and map",nil,gold,bg)
        local limit=min(#row.sources,floor((block-34)/20))
        for j=1,limit do
          local v=row.sources[j]
          local offset=yy+31+(j-1)*20
          local width=v.note and floor(right*.65) or right
          draw(x,offset,width,19,v.label,v.action,v.label,nil,blue,j%2==0 and stripe or well,"pgBody")
          if v.note then draw(x+width,offset,right-width,19,v.note,v.action,v.note,nil,dim,j%2==0 and stripe or well,"line","RIGHT") end
        end
        if limit==0 then draw(x,yy+31,right,21,"Check all recorded sources",row.action,nil,nil,blue) end
      end
    end
    finish()
  end
end

local function build(ctx)
  local r=PD.recipeOf(ctx.id)
  if not r then
    return {title="Recipe",empty=not PD.data().ready and "Loading recipes…" or "No recipe recorded for this spell."}
  end
  local s,env=ctx.state,NS.env()
  local mat=s.material and r.mats[s.material]
  local count=s.crafts or 1
  local profession=PD.name(r.sl) or "Profession"
  local rank=r.learnFrom~="client" and (r.learnAt or r.tSkill or r.riRank) or nil
  local learned=P.learned(env,r.spell)
  local lines={}
  local function line(label,value,action,pic)
    lines[#lines+1]={label=label,value=value,action=action,icon=pic}
  end
  local rows={}
  local m={title=r.name or (r.item and name(r.item)) or "Recipe",icon=r.item and icon(r.item),item=r.item,
    itemAction=r.item and item(r.item),
    subtitle=profession..(rank and "   ·   Skill "..rank or ""),
    status=learned and "Learned" or learned==false and "Unlearned" or "Learned status unknown",
    tabs={},rows=rows,detail={title=mat and name(mat.item) or "Crafting",icon=mat and icon(mat.item),lines=lines}}
  if r.sl and PD.name(r.sl) then
    m.pageTrail={{text="Professions",kind="profs"},{text=profession,kind="profession",id=r.sl},
      {text="Recipes",kind="profession",id=r.sl,tab="recipes"},{text=m.title}}
  end
  -- Keep the page title and the crafting panel distinct. A teacher list has
  -- no crafting panel, so its heading carries the learned status instead.
  if s.teachers then m.subtitle=m.subtitle.."   ·   "..m.status end
  local function choose(i,teachers)
    return function()
      s.sourceMemory=s.sourceMemory or {}
      if mat then
        s.sourceMemory[mat.item]={key=s.source,map=s.sourceMap,top=s.sourceTop}
      elseif not s.teachers then s.materialQuery=s.query end
      if i then s.tradePick=r.mats[i].item end
      local prev=i and s.sourceMemory[s.tradePick] or {}
      s.source,s.sourceMap,s.sourceTop=prev.key,prev.map,prev.top
      s.material,s.teachers,s.query,s.scroll=i,teachers,not i and not teachers and s.materialQuery or "",0
      W.refresh()
    end
  end
  local function tab(label,action,active)
    m.tabs[#m.tabs+1]={label=label,action=action,active=active}
  end
  tab("Reagents",choose(),not mat and not s.teachers)
  tab("Learned from",choose(nil,true),s.teachers)
  if mat then tab("Sources",choose(s.material),true) end
  if r.item then tab("Makes",item(r.item)) end
  tab(profession,{kind="profession",id=r.sl})
  m.filter={value=s.query or "",placeholder=mat and "Filter sources or places" or s.teachers and "Filter trainers or patterns" or "Filter reagents",
    change=function(v) s.query,s.scroll,s.sourceTop=v,0,0 ctx.refresh() end}
  local q=(s.query or ""):lower()
  local function include(text) return text:lower():find(q,1,true) end
  local function teachers(rows,include)
    local _,_,crafts=P.craftFacts(r)
    local function person(id,t,role,pattern)
      if not t or W.hidden("creature",id) then return end
      local label=t.name or (role.." "..id)
      local zone=t.maps and t.maps[1] and PD.zoneName(t.maps[1]) or "Unknown"
      local side=t.side=="H" and "Horde" or t.side=="A" and "Alliance"
      if (not s.side or s.side=="both" or not side or s.side==t.side)
          and include(label.." "..zone.." "..role.." "..(pattern or "").." "..(t.title or "")) then
        rows[#rows+1]={label=label,cells={role,zone},tip={label,role..(side and " · "..side or ""),zone,pattern or t.title},
          cellActions=zone~="Unknown" and {[2]={kind="place",id=t.maps[1]}} or nil,
          action={kind="creature",id=id}}
      end
    end
    for _,id in ipairs(r.ri or {}) do
      if include(name(id)) then rows[#rows+1]={label=name(id),icon=icon(id),cells={"Pattern",""},action=item(id)} end
      for _,v in ipairs(crafts and crafts.sellers and crafts.sellers(id) or {}) do
        person(v.npc,PD.npc(v.npc),"Vendor",name(id))
      end
    end

    for _,t in ipairs(r.teachers or {}) do
      person(t.npc,t,"Trainer")
    end
  end
  local function materials(target)
    for i,a in ipairs(r.mats) do
      local label=name(a.item)
      if mat or include(label) then
        target.rows[#target.rows+1]={key=a.item,label=label,icon=icon(a.item),cells={a.count,a.count*count,env.itemCount and env.itemCount(a.item) or "—"},
          tip={label,"View sources"},action=mat and i==s.material and m.tabs[1].action or choose(i)}
      end
    end
  end
  m.setCrafts=function(value)
    local nextCount=max(1,min(999,floor(tonumber(value) or 1)))
    if nextCount~=count then s.crafts=nextCount ctx.refresh() end
  end
  local function adjust(n) return function() m.setCrafts(count+n) end end
  local function expand()
    local recipe={title=m.title,status=m.status,icon=m.icon,rows={},expanded=m,setCrafts=m.setCrafts,
      teaching=not ctx.small}
    materials(recipe)
    plate(ctx,recipe,r,rank,count,adjust)
    m.materials,m.custom,m.customKey=recipe.rows,recipe.custom,"recipeExpanded"
    m.top=s.sourceTop or 0
    m.rememberTop=function(top) s.sourceTop=top end
    if s.revealSource then
      for i,row in ipairs(rows) do if row.selected then m.focus=i break end end
      s.revealSource=nil
    end
    m.scrollTo=function(top)
      s.sourceTop=max(0,min(top,#rows-(m.capacity or 1)))
      ctx.refresh()
    end
    m.onKey=function(key)
      if #rows==0 then return end
      local index
      for i,row in ipairs(rows) do if row.selected then index=i break end end
      if key=="ENTER" then
        local row=rows[index or m.top+1] or rows[1]
        NS.Redesign.activate(row.preview or row.action)
      elseif key=="UP" or key=="DOWN" then
        local i=index and index+(key=="UP" and -1 or 1) or m.top+1
        i=max(1,min(#rows,i))
        s.sourceTop=max(i-(m.capacity or 1),min(i-1,m.top))
        if rows[i].preview then rows[i].action() else ctx.refresh() end
      end
    end
    return m
  end
  if mat then
    line("Open material",mat.count*count.." needed",item(mat.item))
    if not job or job.facts.id~=mat.item or not job.result then
      m.empty=W.work() and "Loading sources…" or "Source data unavailable."
      return expand()
    end
    m.columns={{label="Source",width=3.7},{label="Method",width=1.8},{label="Place",width=2.7},{label="Chance",width=1.4}}
    m.empty=q~="" and "No matching sources." or "No sources recorded for this material."
    local chosen
    m.rowHeight=ctx.small and 21 or 25
    for _,x in ipairs(job.result.rows) do
      if include(x.name.." "..x.method.." "..(x.locations or x.zone)) then
        if s.source==x.key and s.sourceMap and x.maps and x.maps[s.sourceMap] then
          x=WI.sourceAt(x,s.sourceMap)
        end
        local mapped=x.coordinates~=""
        local selected=s.source==x.key
        if selected then chosen=x end
        local rate=not x.pool and tonumber(x.chance) or nil
        local chance=x.how=="sell" and "—" or (rate and W.pct(rate) or "Unknown")
        rows[#rows+1]={key=x.key,label=x.name,cells={x.method,x.zone,chance},rate=rate,selected=selected,mapped=mapped,
          preview=sourceLink(x),tip={x.name,selected and "Select the name to open the record" or "Select to preview the location",x.method.."  "..chance,x.zone,mapped and x.coordinates or "No coordinates recorded"},
          action=function()
            s.source,s.sourceMap,s.revealSource=x.key,x.map,true
            ctx.refresh()
          end}
      end
    end
    if chosen then
      m.record=chosen
      local spec=NS.WikiMap.itemSource(chosen)
      line(chosen.name,nil,sourceLink(chosen))
      line(chosen.zone)
      if spec and #spec.marks>0 then
        m.detail.map=spec
        m.showMap=function() NS.WikiMap.show(spec) end
        line("Show on map",chosen.coordinates,m.showMap)
      else line("No coordinates recorded") end
      local locations={}
      m.locations,m.locationIndex=locations,1
      m.location=function(i) s.sourceMap=locations[i].id ctx.refresh() end
      for id,zone in pairs(chosen.maps or {}) do
        locations[#locations+1]={id=id,zone=zone}
      end
      if #locations>1 then
        table.sort(locations,function(a,b)
          if a.zone==b.zone then return tostring(a.id)<tostring(b.id) end
          return a.zone<b.zone
        end)
        line("Locations",#locations)
        for i,loc in ipairs(locations) do
          if loc.id==chosen.map then m.locationIndex=i end
          line(loc.zone,loc.id==chosen.map and "Selected" or "Preview",function()
            s.sourceMap=loc.id
            ctx.refresh()
          end)
        end
      end
    else line("Select a source to see its location.") end
    for _,c in ipairs(job.facts.madeBy or {}) do
      local label=c.name or ("Recipe "..c.spell)
      if include(label) then
        rows[#rows+1]={label=label,cells={"Craft",PD.name(c.skill) or "","—"},action={kind="recipe",id=c.spell}}
      end
    end
    m.subtitle=mat.count*count.." × "..name(mat.item).."  ·  "..#rows.." sources"
    for key,col in ipairs(m.columns) do
      col.action=function()
        s.sourceDesc=s.sourceSort==key and not s.sourceDesc or (s.sourceSort~=key and key==4)
        s.sourceSort,s.scroll,s.sourceTop=key,0,0
        ctx.refresh()
      end
      if s.sourceSort==key then
        col.label=col.label..(s.sourceDesc and " v" or " ^")
        local function value(row)
          if key==4 then return row.rate end
          return key==1 and row.label or row.cells[key-1]
        end
        table.sort(rows,function(a,b)
          local x,y=value(a),value(b)
          if x==y then return a.label<b.label end
          if not x or not y then return y==nil end
          return (s.sourceDesc and x>y) or (not s.sourceDesc and x<y)
        end)
      end
    end
    expand()
  elseif s.teachers then
    m.columns={{label="Learned from",width=4},{label="Type",width=2},{label="Place",width=3}}
    m.empty=q~="" and "No matching teachers or patterns." or "No trainer or pattern recorded."
    m.sides=NS.CompendiumShell.sides(s.side or "both",function(side) s.side,s.scroll=side,0 ctx.refresh() end)
    teachers(rows,include)
  else
    m.columns={{label="Reagent",width=4},{label="Each"},{label="Total"},{label="Bags"}}
    m.empty=q~="" and "No matching reagents." or "No reagents recorded."
    materials(m)
    line("Crafts",tostring(count))
    line("Add one", "+",adjust(1))
    line("Remove one","−",adjust(-1))
    if r.item then
      local amount=tostring((r.madeMin or 1)*count)
      if r.madeMax and r.madeMax~=r.madeMin then amount=amount.."–"..r.madeMax*count end
      line(name(r.item).." × "..amount,nil,item(r.item),icon(r.item))
    end
    line("Select a reagent for sources.")
    if not ctx.small then
      m.teaching={}
      teachers(m.teaching,function() return true end)
      m.teacherRow=1
      for i,row in ipairs(m.teaching) do
        if row.action.id==s.teacherId and row.action.kind==s.teacherKind then m.teacherRow=i end
      end
      m.teacherMap=teacherMap(m.teaching[m.teacherRow])
      m.selectTeacher=function(i)
        local row=m.teaching[i]
        if not row then return end
        s.teacherId,s.teacherKind=row.action.id,row.action.kind
        ctx.refresh()
      end
    end
    plate(ctx,m,r,rank,count,adjust)
  end
  line(profession,env.skill and env.skill[r.sl] or "—",{kind="profession",id=r.sl})
  if rank then line("Learn",rank) end
  if r.yellow then line("Yellow",r.yellow) end
  local green,spec=P.craftFacts(r)
  if green then line("Green",green) end
  if spec then line("Requires",spec) end
  if r.grey then line("Grey",r.grey) end
  line("Trainers",r.trainers,choose(nil,true))
  for _,id in ipairs(r.ri or {}) do line(name(id),nil,item(id),icon(id)) end
  return m
end
NS.Redesign.register("Recipes",build)
return Recipes
