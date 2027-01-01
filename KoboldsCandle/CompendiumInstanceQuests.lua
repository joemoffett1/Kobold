-- Dungeon quests have contact links, encounter portraits and per-floor pins.
-- Keep those controls separate from the shell's general catalogue rows.
local NS=KoboldsCandleNS
local Skin=NS.Skin
local Q={}
NS.CompendiumInstanceQuests=Q
local floor,min,max=math.floor,math.min,math.max
local gold,ivory,dim=Skin.C.wkGold,Skin.C.wkTitle,Skin.C.dim
local selected,odd,even,strip={.245,.186,.111},{.06,.05,.042},{.086,.075,.064},{.148,.12,.094}
local blue,muted={.35,.68,1},{.56,.53,.48}
local art=NS.CompendiumEncounterArt
local items=NS.CompendiumItemActions
local function place(o,p,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",p,"TOPLEFT",floor(x),-floor(y))
  o:SetSize(max(1,floor(w)),max(1,floor(h)))
  o:Show()
end
local function button(p)
  local b=CreateFrame("Button",nil,p)
  b.hl=Skin.rect(b,gold,"HIGHLIGHT",0,.095)
  b.hl:SetAllPoints(b)
  items.wire(b,function(self,key)
    if not items.leave(self) then Skin.tipHide() end
    local a=key=="RightButton" and self.open or self.target
    if a then NS.Redesign.activate(a) end
  end)
  b:SetScript("OnEnter",function(self)
    if items.enter(self) then return end
    if self.tip then Skin.tipShow(self,self.tip) end
  end)
  b:SetScript("OnLeave",function(self) if not items.leave(self) then Skin.tipHide() end end)
  b:SetScript("OnHide",function(self) items.leave(self) end)
  return b
end
local function mark(b,row,x,y,size)
  if b.symbol then b.symbol.frame:Hide() end
  if b.tick then b.tick:Hide() end
  if row.state=="done" then
    b.tick=b.tick or Skin.tick(b,size).frame
    place(b.tick,b,x,y,size,size)
  elseif row.state~="never" and row.state~="unknown" then
    b.symbol=b.symbol or Skin.mark(b)
    local kind=row.state=="open" and "take" or row.state=="active" and "progress"
      or row.state=="ready" and "turnin" or "lock"
    b.symbol:Set(kind,kind=="lock" and "grey" or "yellow",size)
    place(b.symbol.frame,b,x,y,size,size)
  end
end
local function crest(b,row,x,y,size)
  local side=row.sideKey
  if side~="A" and side~="H" then
    if b.crest then b.crest:Hide() end
    return 0
  end
  b.crest=b.crest or b:CreateTexture(nil,"ARTWORK")
  b.crest:SetTexture("Interface\\Icons\\pvpcurrency-honor-"..(side=="A" and "alliance" or "horde"))
  place(b.crest,b,x,y,size,size)
  return size+4
end
local function photo(b,boss,near)
  if not b.face then
    b.rim=Skin.rect(b,gold)
    b.rim:SetAllPoints(b)
    b.face=b:CreateTexture(nil,"ARTWORK")
    b.rimMask=art.round(b,b.rim)
    b.faceMask=art.round(b,b.face)
    b.face:SetPoint("TOPLEFT",b,"TOPLEFT",1,-1)
    b.face:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-1,1)
  end
  b.boss=boss
  b.target=NS.WikiDungeon.bossLink(boss)
  b.tip={boss.order..". "..boss.name,near and "Quest location nearby" or boss.place or ""}
  Skin.fill(b.rim,near and dim or gold)
  art.paint(b.face,art.icon(boss))
  b.face:SetAlpha(near and .76 or 1)
end
local function setText(fs,label,x,y,w,h,ink,align)
  local t=tostring(label or "")
  fs:SetJustifyH(align or "LEFT")
  Skin.ink(fs,ink)
  place(fs,fs:GetParent(),x,y,w,h)
  fs:SetText(t)
  local width=fs:GetStringWidth()
  if type(width)=="number" and width>w and #t>3 then
    local count=floor(#t*w/width)-2
    while count>1 and fs:GetStringWidth()>w do
      fs:SetText(t:sub(1,count):gsub("[\194-\244][\128-\191]*$","").."...")
      count=count-1
    end
  end
end
local function field(p,role)
  local b=button(p)
  b.word=Skin.text(b,role or "pgBody")
  return b
end
local function show(b,p,x,y,w,h,label,ink,target,tip,align)
  place(b,p,x,y,w,h)
  b.target,b.tip=target,tip or (label and {tostring(label)} or nil)
  if target then b.hl:Show() else b.hl:Hide() end
  setText(b.word,label,3,0,w-6,h,ink or (target and blue or ivory),align)
end
local function rowFrame(p)
  local b=field(p)
  b:RegisterForClicks("LeftButtonUp","RightButtonUp")
  b.fill=Skin.rect(b,odd)
  b.fill:SetAllPoints(b)
  b.glow=Skin.rect(b,gold,"ARTWORK")
  b.level=Skin.text(b,"pgBody")
  b.side=Skin.text(b,"line")
  b.xp=Skin.text(b,"pgBody")
  b.from,b.zone=field(b),field(b,"line")
  b.more=Skin.text(b,"line")
  b.stops={}
  return b
end
local function stops(b,stops,near,x,y,width,n)
  local shown=min(n,#stops)
  for i=1,shown do
    local boss=stops[i].boss or stops[i]
    local face=b.stops[i] or button(b)
    b.stops[i]=face
    place(face,b,x+20*(i-1),y,18,18)
    photo(face,boss,near[boss.order])
  end
  for i=shown+1,#b.stops do b.stops[i]:Hide() end
  if shown<#stops then
    setText(b.more,"+"..(#stops-shown),x+shown*20,y,width-shown*20,18,dim)
  elseif shown==0 then
    setText(b.more,"—",x,y,width,18,dim)
  else b.more:Hide() end
end
local function row(b,host,r,i,y,c,w,small)
  local ink=r.state=="never" and muted or ivory
  place(b,host,6,y,w,22)
  Skin.fill(b.fill,r.selected and selected or i%2==0 and even or odd)
  b.target,b.open,b.tip=r.action,r.open,r.tip
  if r.selected then place(b.glow,b,0,0,2,22) else b.glow:Hide() end
  mark(b,r,5,3,16)
  setText(b.level,r.level or "—",25,0,27,22,ink,"RIGHT")
  setText(b.word,r.label,c.label+3,0,c.from-c.label-7,22,ink)
  local finish=small and c.xp or c.where
  show(b.from,b,c.from,0,finish-c.from-2,22,r.from or "—",r.giver and blue or dim,r.giver)
  items.bind(b.from,r.item,b.from.tip)
  setText(b.xp,r.xp and NS.Wiki.num(r.xp) or "—",c.xp,0,c.side-c.xp-7,22,ink,"RIGHT")
  local d=crest(b,r,c.side+4,3,16)
  local side=small and (d==0 and "Both" or "") or NS.WikiQuest.sideWord(r.sideKey)
  setText(b.side,side,c.side+4+d,0,w-c.side-6-d,22,dim)
  if small then
    b.zone:Hide()
    b.more:Hide()
    for _,face in ipairs(b.stops) do face:Hide() end
  else
    show(b.zone,b,c.where,0,c.boss-c.where-2,22,r.where or "—",dim,r.whereLink)
    stops(b,r.bosses,r.near,c.boss+3,2,c.xp-c.boss-4,5)
  end
end
local function grip(host)
  local b=button(host)
  Skin.rect(b,Skin.C.wkLine):SetAllPoints(b)
  local function stop(self) self:SetScript("OnUpdate",nil) end
  b:SetScript("OnHide",stop)
  b:SetScript("OnMouseUp",stop)
  b:SetScript("OnMouseDown",function(self,key)
    if key~="LeftButton" or not GetCursorPosition then return end
    local _,start=GetCursorPosition()
    local top=self.top
    self:SetScript("OnUpdate",function(s)
      local _,now=GetCursorPosition()
      local delta=(start-now)/(host:GetEffectiveScale() or 1)
      s.move(floor(top+delta*s.ratio+.5))
    end)
  end)
  return b
end
local function list(host,w,h,v,ctx)
  local ui=host.quests
  if type(ui)~="table" then
    ui={rows={},head={},empty=Skin.text(host,"body",dim),grip=grip(host)}
    host.quests=ui
    Skin.rect(host,strip):SetAllPoints(host)
    host:EnableMouseWheel(true)
  end
  local small=ctx.small
  local width=w-15
  local c={level=0,label=58,side=width-(small and 42 or 83)}
  c.xp=c.side-59
  if not small then
    c.boss=c.xp-126
    c.where=c.boss-floor(width*.135)
  end
  c.from=floor((c.where or c.xp)*.61)
  for i,col in ipairs(v.columns) do
    local x=c[col.key]
    local finish=i==#v.columns and width or c[v.columns[i+1].key]
    local b=ui.head[i]
    if not b then b=field(host,"line") b.bar=Skin.rect(b,gold,"ARTWORK") ui.head[i]=b end
    show(b,host,6+x,1,finish-x-2,23,col.label,col.active and gold or dim,col.action,col.tip,col.key=="xp" and "RIGHT" or nil)
    if col.active then place(b.bar,b,2,21,finish-x-6,2) else b.bar:Hide() end
  end
  for i=#v.columns+1,#ui.head do ui.head[i]:Hide() end
  local count=#v.rows
  if count==0 then
    place(ui.empty,host,12,29,w-22,32)
    ui.empty:SetText(v.empty)
  else ui.empty:Hide() end
  local n=min(count,max(1,floor((h-30)/23)))
  v.visible=n
  local last=max(0,count-n)
  local g=ui.grip
  local size=max(16,floor(n*23*n/max(1,count)))
  local travel=max(1,n*23-size)
  local function move(offset)
    local top=max(0,min(last,offset))
    ctx.state.questTop=top
    for i=1,n do
      local b=ui.rows[i] or rowFrame(host)
      ui.rows[i]=b
      row(b,host,v.rows[top+i],top+i,25+(i-1)*23,c,width,small)
    end
    for i=n+1,#ui.rows do ui.rows[i]:Hide() end
    if last>0 then
      g.ratio,g.top=last/travel,top
      place(g,host,w-8,25+floor(top/g.ratio),7,size)
    else g:Hide() end
  end
  g.move=move
  host:SetScript("OnMouseWheel",function(_,delta) move((ctx.state.questTop or 0)-delta*3) end)
  move(ctx.state.questTop or 0)
end
local function sortValue(row,key)
  if key=="boss" then return row.bosses[1] and row.bosses[1].order or 0 end
  if key=="level" or key=="xp" then return row[key] or 0 end
  return (row[key] or ""):lower()
end
function Q.table(ctx,v)
  local s=ctx.state
  v.customKey,v.customDetail="instanceQuests",true
  v.custom=function(host,w,h) list(host,w,h,v,ctx) end
  v.detailWidth=ctx.small and .34 or .28
  local change=v.filter.change
  v.filter.change=function(t) s.questTop=0 change(t) end
  v.columns={}
  local function column(label,key,tip)
    local active=(s.questSort or "level")==key
    v.columns[#v.columns+1]={key=key,label=label,tip={tip or "Sort by "..label},active=active,action=function()
      s.questSort,s.questDesc,s.questTop=key,active and not s.questDesc or false,0
      ctx.refresh()
    end}
  end
  column("Level","level")
  column("Quest","label")
  column("Starts","from")
  if not ctx.small then
    column("Where","where")
    column("Bosses","boss","Encounter or nearby stop · select a portrait to inspect")
  end
  column("XP","xp","Base quest XP")
  column("Side","side")
  local key=s.questSort or "level"
  table.sort(v.rows,function(a,b)
    local x,y=sortValue(a,key),sortValue(b,key)
    if x==y then
      if a.label~=b.label then return a.label<b.label end
      return a.quest<b.quest
    end
    if s.questDesc then return x>y end
    return x<y
  end)
  local index=1
  for i,r in ipairs(v.rows) do if r.quest==s.quest then index=i break end end
  v.onKey=function(k)
    local delta=k=="UP" and -1 or k=="DOWN" and 1
    if k=="ENTER" and v.rows[index] then return ctx.activate(v.rows[index].open) end
    if delta and v.rows[index+delta] then
      local at=index+delta
      local top=s.questTop or 0
      s.questTop=max(0,max(at-(v.visible or 1),min(top,at-1)))
      v.rows[at].action()
    end
  end
  return v.rows[index]
end

-- Fit the summary and floor choices above the shell's live map. Long routes
-- retain the full list of linked objectives and stops in the scroll area.
function Q.header(host,w,h,d)
  local ui=host.summary
  if type(ui)~="table" then
    ui={title=field(host,"zone"),line=field(host,"line"),take=field(host,"line"),
      who=field(host),where=field(host,"line"),goal=field(host,"line"),targets={},sources={},
      stops=field(host,"line"),floors={},rule=Skin.rect(host,Skin.C.wkLine)}
    host.summary=ui
    ui.stops.stops={}
    ui.stops.more=Skin.text(ui.stops,"line")
    ui.line.status=Skin.text(ui.line,"line")
    ui.title.word:SetWordWrap(true)
    ui.instruction=Skin.text(host,"pgBody",ivory)
    ui.instruction:SetWordWrap(true)
  end
  local r=d.row
  local compact=w<340 or h<550
  local up=compact and 8 or 12
  local room=w-2*up
  local title=ui.title
  place(title,host,up,5,room,44)
  title.target,title.tip=r.open,{r.label,"Open quest"}
  mark(title,r,0,2,22)
  local role=compact and "name" or "zone"
  Skin.font(title.word,role)
  place(title.word,title,27,0,room-28,45)
  -- Long class and giver qualifiers already have their own fields below.
  local name=r.label:find(" (choice,",1,true) and r.q and r.q.name or r.label
  title.word:SetText(name)
  local line=compact and 19 or 23
  local y=(#name*(compact and 8 or 10)>room-27 and 2 or 1)*line+6
  title:SetHeight(y-5)
  title.word:SetHeight(y-5)
  local badge=ui.line
  local side=NS.WikiQuest.sideWord(r.sideKey)
  local level="Level "..(r.level or "—")
  place(badge,host,up,y,room,20)
  badge.tip={r.side,r.reason or r.status,"Minimum level "..(r.minimum or "unknown")}
  badge.hl:Hide()
  local width=68
  local icon=crest(badge,r,width,2,16)
  setText(badge.word,level,0,0,width,20,dim)
  badge.side=badge.side or Skin.text(badge,"line")
  local sideText=r.side~=side and r.side or side
  local stamp=r.side~=side and room-105 or width+icon+70
  setText(badge.side,sideText,width+icon,0,stamp-width-icon,20,dim)
  local statusInk=r.failed and Skin.colour("red") or r.state=="done" and Skin.colour("green") or gold
  setText(badge.status,r.status,stamp,0,room-stamp,20,statusInk,"RIGHT")
  y=y+23
  if d.summary then
    place(ui.instruction,host,up,y,room,84)
    ui.instruction:SetText(table.concat(d.summary," "))
    local height=max(15*#d.summary,math.ceil(Skin.textHeight(ui.instruction,"pgBody"))+2)
    ui.instruction:SetHeight(height)
    y=y+height+4
  else ui.instruction:Hide() end
  local pickup=r.item and "Starts from a drop inside" or r.inside and "Starts inside"
    or r.where and "Pick up before entering" or "Start location unknown"
  local count=min(2,#d.objectives)
  local floors=d.floors or {}
  local showFloors=#floors>1 or #floors==1 and not d.map
  -- A thumbnail smaller than the map's minimum canvas clips the bottom
  -- floor marks. Keep the linked targets first on a tall quest card.
  local roomLeft=h-y-(d.map and NS.Map.MIN_H or 0)-55-26-count*22
    -(#d.stops>0 and 25 or 0)-(showFloors and 23 or 0)
  if roomLeft>=35 then
    show(ui.take,host,up-3,y,room,16,pickup,dim)
    y=y+17
  else ui.take:Hide() end
  local cut=r.where and room-min(floor(room*.43),#r.where*8+12) or room
  show(ui.who,host,up-3,y,cut,21,r.from or "Unknown",nil,r.giver,{r.from or "Unknown",pickup})
  items.bind(ui.who,r.item,ui.who.tip)
  if r.where then show(ui.where,host,up+cut-2,y,room-cut+3,21,r.where,dim,r.whereLink,nil,"RIGHT")
  else ui.where:Hide() end
  y=y+24
  if roomLeft>=18 and (#d.objectives>0 or #d.stops>0) then
    show(ui.goal,host,up-3,y,room,17,#d.objectives==0 and "Quest stops" or "Objectives",dim)
    y=y+18
  else ui.goal:Hide() end
  for i=1,count do
    local o=d.objectives[i]
    local field1=ui.targets[i] or field(host)
    local field2=ui.sources[i] or field(host,"line")
    ui.targets[i],ui.sources[i]=field1,field2
    local cw=o.source and floor(room*.56) or room
    local t=o.label..(o.value and " "..o.value or "")
    local tx=up-3
    if o.icon then
      field1.icon=field1.icon or field1:CreateTexture(nil,"ARTWORK")
      if o.item then
        local spec=NS.WikiPage.icon(o.icon)
        field1.icon:SetVertexColor(1,1,1,1)
        field1.icon:SetTexCoord(0,1,0,1)
        field1.icon:SetTexture(spec and spec.file)
      else art.paint(field1.icon,o.icon) end
      place(field1.icon,field1,3,1,18,18)
    elseif field1.icon then field1.icon:Hide() end
    show(field1,host,tx,y,cw,21,t,ivory,o.action)
    items.bind(field1,o.item,field1.tip)
    local x=o.icon and 25 or 3
    local extra=o.value and #o.value*8+8 or 0
    if o.value then
      field1.amount=field1.amount or Skin.text(field1,"line")
      setText(field1.amount,o.value,cw-extra-3,0,extra,21,gold,"RIGHT")
    elseif field1.amount then field1.amount:Hide() end
    setText(field1.word,o.label,x,0,cw-x-extra-3,21,ivory)
    if o.source then show(field2,host,tx+cw,y,room-cw+5,21,compact and o.source or "from "..o.source,dim,o.sourceLink,{o.source},"RIGHT")
    else field2:Hide() end
    y=y+22
  end
  for i=count+1,#ui.targets do ui.targets[i]:Hide() ui.sources[i]:Hide() end
  if #d.stops>0 then
    local b=ui.stops
    place(b,host,up,y,room,24)
    local first=d.stops[1]
    local text,faceCount="",min(#d.stops,8)
    if #d.stops==1 then
      local near=r.near[first.boss.order]
      text=(near and "Near " or "")..first.label
      if first.boss.floorNo then text=text.." · Floor "..first.boss.floorNo end
    end
    stops(b,d.stops,r.near,0,3,room,faceCount)
    b.target=#d.stops==1 and first.action or nil
    b.tip={#d.stops==1 and text or "Select a boss to inspect"}
    if b.target then b.hl:Show() else b.hl:Hide() end
    setText(b.word,text,23,0,room-23,24,ivory)
    y=y+25
  else ui.stops:Hide() end
  if showFloors then
    local step=min(85,floor(room/#floors))
    for i,n in ipairs(floors) do
      local b=ui.floors[i] or field(host,"line")
      ui.floors[i]=b
      local selected=d.map and d.map.floor==n
      local label=step<65 and tostring(n) or "Floor "..n
      show(b,host,up+(i-1)*step,y,step-3,21,label,selected and gold or blue,function() d.chooseFloor(n) end,
        {"Show quest stops on floor "..n},"CENTER")
    end
    y=y+23
  end
  for i=showFloors and #floors+1 or 1,#ui.floors do ui.floors[i]:Hide() end
  place(ui.rule,host,up,y,room,1)
  return y+2,compact and NS.Map.MIN_H or 200
end

-- The shell owns the floor art and numbered mark placement. Put the linked
-- portraits above those anchors, and dim the remaining bosses for context.
local function pin(p,index,boss,size,near,quiet)
  local b=p.questStops[index]
  if not b then
    b=button(p.over)
    p.questStops[index]=b
    b.badge=Skin.rect(b,odd,"OVERLAY")
    b.num=Skin.text(b,"num",ivory)
    b.num:SetJustifyH("CENTER")
  end
  photo(b,boss,near)
  b:SetSize(size,size)
  b:SetAlpha(quiet and .56 or 1)
  place(b.badge,b,size-10,size-10,15,13)
  place(b.num,b,size-10,size-10,15,13)
  b.num:SetText(boss.order)
  b:ClearAllPoints()
  b:Show()
  return b
end
function Q.pins(frame,spec,bosses,row,size,all)
  local t=NS.WikiMap.thumbOf(frame)
  if not t or not t.over then return end
  -- The heading or floor tabs already identify this map. The generic
  -- thumbnail caption would cover the southernmost quest stops.
  t.at:Hide()
  t.band:Hide()
  t.questStops=t.questStops or {}
  local occupied,seen={},{}
  local n=0
  for i,mk in ipairs(spec.marks) do
    local b=bosses[mk.text]
    local anchor=t.marks[i]
    if b and anchor and anchor.sq:IsShown() then
      n=n+1
      local hit=pin(t,n,b,size,row.near[b.order])
      if mk.unsure then hit.tip[#hit.tip+1]="Estimated floor" end
      hit:SetPoint("CENTER",anchor.sq,"CENTER",0,0)
      local _,_,_,x,y=anchor.sq:GetPoint(1)
      if x and y then occupied[#occupied+1]={x,-y} end
      seen[b.order]=true
      anchor.fs:Hide()
      anchor.sq:Hide()
    end
  end
  local area=t.m:View()
  local function fits(x,y)
    if x<area.x+size/2 or x>area.x+area.w-size/2-4 or y<area.y+size/2 or y>area.y+area.h-size/2-4 then return false end
    for _,p in ipairs(occupied) do
      if math.abs(x-p[1])<size+2 and math.abs(y-p[2])<size+2 then return false end
    end
    return true
  end
  -- Nearby encounters often share a room. Preserve the quest target's
  -- point and offset only the context portrait, by at most one icon.
  local function neighbour(x,y)
    if fits(x,y) then return x,y end
    for radius=6,size+5,6 do
      for step=0,7 do
        local angle=step*math.pi/4
        local a,b=x+radius*math.cos(angle),y+radius*math.sin(angle)
        if fits(a,b) then return a,b end
      end
    end
  end
  for _,mk in ipairs(all or {}) do
    local b=bosses[mk.text]
    if b and not seen[b.order] then
      local x,y=t.m:toView(mk.x,mk.y)
      if x and y then x,y=neighbour(x+area.x,y+area.y) end
      if x and y then
        n=n+1
        local hit=pin(t,n,b,size-5,false,true)
        hit:SetPoint("CENTER",t.m.frame,"TOPLEFT",x,-y)
        occupied[#occupied+1]={x,y}
      end
    end
  end
  return function()
    t.at:Show()
    t.band:Show()
    for _,b in ipairs(t.questStops) do
      b:Hide()
      b.target,b.tip,b.boss=nil,nil,nil
    end
  end
end
