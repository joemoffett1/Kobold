-- Shared instance heading, then the floor, encounter selectors and open stop.
-- Boss art belongs to the encounter. Drop icons stay in the loot line.
local N=KoboldsCandleNS
local S,A=N.Skin,N.CompendiumEncounterArt
local G={}
N.CompendiumGuide=G
local min,max,floor,ceil=math.min,math.max,math.floor,math.ceil
local ink,dim,gold,line=S.C.wkTitle,{.72,.63,.49},S.C.wkGold,S.C.wkLine2
local well,panel,strip,link={.065,.054,.046},{.145,.115,.091},{.19,.15,.113},{.41,.71,1}
local function place(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",floor(x),-floor(y))
  f:SetSize(max(1,floor(w)),max(1,floor(h)))
  f:Show()
end
local function box(p,colour,edge)
  local f=CreateFrame("Frame",nil,p)
  f.bg=S.rect(f,colour)
  f.bg:SetAllPoints(f)
  if edge then f.rim=S.edge(f,edge) end
  return f
end
local function text(f,p,label,x,y,w,h,colour)
  place(f,p,x,y,w,h)
  S.ink(f,colour or ink)
  f:SetText(label or "")
end
local function width(f,label,role)
  f:SetWidth(0)
  f:SetText(label or "")
  return ceil(S.textWidth(f,role or "line"))
end
local function button(p)
  local b=CreateFrame("Button",nil,p)
  S.rect(b,gold,"HIGHLIGHT",0,.10):SetAllPoints(b)
  b:SetScript("OnClick",function(self)
    if self.hover and self.row and self.row.controls then G.highlight(self.row,false) end
    self.hover=nil
    N.WikiPage.tipHide()
    if self.action then N.Redesign.activate(self.action) end
  end)
  b:SetScript("OnEnter",function(self)
    self.hover=true
    if self.row and self.row.controls then G.highlight(self.row,true) end
    if self.spell and N.WikiPage.spellTip(self,self.spell,self.tip) then return end
    if self.tip then S.tipShow(self,self.tip) end
  end)
  b:SetScript("OnLeave",function(self)
    self.hover=nil
    N.WikiPage.tipHide()
    if self.row and self.row.controls then G.highlight(self.row,false) end
  end)
  b:SetScript("OnHide",function(self)
    if self.hover then self:GetScript("OnLeave")(self) end
  end)
  return b
end
local function control(p,pool,i,label,x,y,w,h,action,tip,colour)
  local b=pool[i]
  if not b then
    b=button(p)
    pool[i]=b
    b.label=S.text(b,"line")
    b.label:SetJustifyH("CENTER")
    b.label:SetAllPoints(b)
  end
  b.action,b.tip=action,tip
  place(b,p,x,y,w,h)
  S.ink(b.label,colour or (action and ink or dim))
  b.label:SetText(label)
  return b
end
local function hideRest(pool,n)
  for i=n+1,#pool do
    local b=pool[i]
    b:Hide()
    b.row,b.action,b.tip,b.spell,b.open=nil,nil,nil,nil,nil
  end
end

-- Three concentric discs leave the face clear, even on a small map pin.
local function portrait(p)
  local b=button(p)
  b.edge=S.rect(b,gold)
  b.edge:SetAllPoints(b)
  b.plate=S.rect(b,well,"BORDER")
  b.pic=b:CreateTexture(nil,"ARTWORK")
  A.round(b,b.edge)
  A.round(b,b.plate)
  A.round(b,b.pic)
  return b
end
local function face(b,spec,d,selected)
  local ring=selected and 2 or 1
  local portal=type(spec)=="table" and spec.instanceKind
  local inset=portal and ceil(d*.13) or ring+1
  place(b.plate,b,ring,ring,d-2*ring,d-2*ring)
  place(b.pic,b,inset,inset,d-2*inset,d-2*inset)
  if portal then N.WikiPlace.paintInstanceIcon(b.pic,spec)
  elseif spec then A.paint(b.pic,spec)
  else b.pic:Hide() end
  b.colour=selected and gold or {.56,.44,.25}
  S.fill(b.edge,b.colour)
end
local function badge(b,label,d,on)
  if not b.badge then
    b.badge=box(b,line)
    b.badge.inner=S.rect(b.badge,well,"BORDER")
    A.round(b.badge,b.badge.bg)
    A.round(b.badge,b.badge.inner)
    b.number=S.text(b.badge,"small")
    b.number:SetJustifyH("CENTER")
    b.number:SetAllPoints(b.badge)
  end
  local w=max(16,width(b.number,label,"small")+7)
  place(b.badge,b,d-w+2,d-14,w,16)
  place(b.badge.inner,b.badge,1,1,w-2,14)
  S.fill(b.badge.bg,on and gold or S.C.wkLine)
  S.ink(b.number,on and gold or ink)
end

-- The shell handles search, keyboard movement and regular tabs. Entrance,
-- paging and floor controls keep their existing actions at their new locations.
-- Matching load screens listed by ManifestInterfaceData on client 71542.
-- Without a named screen retain the generic cave, never a different dungeon.
local backgrounds={
  m213=131862,m279=131882,m291=131833,m310=131869,m221=131823,m225=131870,
  m226=131841,m301=131865,m302=131852,m300=131864,m230=131876,m219=131885,
  m280=131850,m220=131872,m242=131824,m253=131825,m234=131835,m317=131871,
  m306=131868,d16544=7963775,d16732=7963777,d16611=7963782,d16597=131847,
}
local function headerFacts(ctx,v,door)
  if v.headFacts then return v.headFacts,v.headline or v.subtitle end
  local group=(ctx.model.infobox and ctx.model.infobox.groups or {})[1]
  local facts,about={},{}
  local function add(k,s)
    if s and s~="..." and s~="" and s~="None" and s~=N.Wiki.noData() then facts[#facts+1]={k,s} end
  end
  local players,lockout
  for _,r in ipairs(group and group.rows or {}) do
    if r.label=="Creature levels" and r.value then add("Levels",(r.value:gsub(" to ","-")))
    elseif r.label=="Group" and r.value then players=r.value:match("%d+")
    elseif r.label=="Lockout" then lockout=r.value end
  end
  if v.encounters then add(#v.encounters==1 and "Boss" or "Bosses",#v.encounters) end
  add("Players",players)
  add("Lockout",lockout)
  if #facts==0 then return facts,v.headline or v.subtitle end
  if ctx.model.tag then about[#about+1]=ctx.model.tag end
  if door and door.zone then about[#about+1]=door.zone end
  if v.floors and #v.floors>1 then about[#about+1]=#v.floors.." floors" end
  return facts,v.headline or table.concat(about," · ")
end
function G.masthead(ctx,v,door)
  local key=N.WikiDungeon.keyOf(ctx.id)
  local uiTabs={}
  v.barTabs=uiTabs
  v.headerHeight=ctx.small and 55 or 68
  v.customHeaderKey="instance-guide"
  v.customHeader=function(host,_,_,w,h)
    local ui=host.instanceHeader
    if type(ui)~="table" then
      ui={buttons={},facts={}}
      host.instanceHeader=ui
      ui.base=S.rect(host,{.12,.09,.065})
      ui.base:SetAllPoints(host)
      ui.image=host:CreateTexture(nil,"BORDER")
      ui.image:SetAllPoints(host)
      S.edge(host,S.C.wkLine,"OVERLAY")
      ui.badge=portrait(host)
      ui.name=S.text(host,"zone")
      ui.summary=S.text(host,"small")
    end
    ui.image:SetTexture(backgrounds[key] or 131829)
    ui.image:SetTexCoord(.07,.93,.39,.49)
    ui.image:SetVertexColor(.42,.40,.37)
    ui.image:SetAlpha(.83)
    local badgeSize=ctx.small and 40 or 46
    place(ui.badge,host,9,(h-badgeSize)/2,badgeSize,badgeSize)
    face(ui.badge,v.icon,badgeSize)
    ui.badge.tip={v.title,v.subtitle or ""}
    local entrance,prev,nextPage,index
    for i=#uiTabs,1,-1 do uiTabs[i]=nil end
    for _,t in ipairs(v.tabs) do
      if t.label=="Entrance" then entrance=t
      elseif t.label=="< Previous" then prev=t
      elseif t.label=="Next >" then nextPage=t
      elseif t.label:match("^Boss %d+ of %d+") then index=t.label
      elseif not t.guideFloor then uiTabs[#uiTabs+1]=t end
    end
    index=v.headIndex or index
    local rhs,n=w-10,0
    door=v.entrance or door
    if entrance and door then
      rhs,n=rhs-208,n+1
      local label=door.x and door.y and string.format("Entrance zone · %.1f, %.1f",door.x,door.y) or "Entrance zone"
      if entrance.active then label="< Return to guide" end
      local b=control(host,ui.buttons,n,label,rhs,(h-27)/2,208,27,entrance.action,{door.zone or "Entrance",label},gold)
      if not b.rim then b.rim=S.edge(b,S.C.wkLine) S.rect(b,well,"BACKGROUND",0,.75):SetAllPoints(b) end
    end
    if index then
      rhs=rhs-146
      local top=(h-31)/2
      control(host,ui.buttons,n+1,"<",rhs,top,24,31,prev and prev.action,prev and prev.tip)
      control(host,ui.buttons,n+2,index,rhs+24,top,92,31,nil,nil,ink)
      control(host,ui.buttons,n+3,">",rhs+116,top,24,31,nextPage and nextPage.action,nextPage and nextPage.tip)
      n=n+3
    end
    ui.badge.action=entrance and entrance.action or nil
    hideRest(ui.buttons,n)
    local facts,summary=headerFacts(ctx,v,door)
    local demand=0
    for i,t in ipairs(facts) do
      local p=ui.facts[i] or {key=S.text(host,"small"),value=S.text(host,"line")}
      ui.facts[i]=p
      p.vw=width(p.value,tostring(t[2]))+3
      p.kw=width(p.key,t[1],"small")+3
      p.w=p.vw+p.kw+16
      demand=demand+p.w
    end
    local need=max(width(ui.name,v.title,"zone"),width(ui.summary,summary,"small"))+6
    local nameWidth=min(need,max(195,rhs-69-demand))
    local start=badgeSize+16
    text(ui.name,host,v.title,start,h/2-22,nameWidth,25)
    text(ui.summary,host,summary,start,h/2+2,nameWidth,20,dim)
    local x=start+12+nameWidth
    for i,p in ipairs(ui.facts) do
      if facts[i] and x+p.w<=rhs+5 then
        place(p.value,host,x,5,p.vw,h-10)
        place(p.key,host,x+p.vw+2,5,p.kw,h-10)
        S.ink(p.value,ink) S.ink(p.key,dim)
        x=x+p.w
      else p.key:Hide() p.value:Hide() end
    end
  end
end

-- Clamp only visible map points. Keep a chosen boss on its true position
-- when possible, displacing neighbours before moving the selected face.
local function nearest(x,y,diameter,used,x1,x2,h)
  local r=ceil(diameter*.5)+2
  local function fits(a,b)
    if a<x1+r or b<r or a>x2-r or b>h-r then return false end
    for _,other in ipairs(used) do
      if math.abs(other.x-a)<other.r+r-1 and math.abs(other.y-b)<other.r+r-1 then return false end
    end
    return true
  end
  x,y=max(x1+r,min(x2-r,x)),max(r,min(h-r,y))
  if fits(x,y) then return x,y,r end
  for radius=4,160,4 do
    for step=0,15 do
      local theta=step*math.pi/8
      local a,b=x+radius*math.cos(theta),y+radius*math.sin(theta)
      if fits(a,b) then return a,b,r end
    end
  end
  return x,y,r
end
function G.spaceMarks(frame,spec,d,selected,crop,keepClear)
  local thumb=N.WikiMap.thumbOf(frame)
  if not thumb or not thumb.marks then return end
  local canvas=thumb.m
  local area=canvas:View()
  local used,visible=keepClear or {},0
  local x1,x2=0,frame:GetWidth()
  if crop then x1,x2=crop.x,crop.x+crop.w end
  local function position(i,mk)
    local pin=thumb.marks[i]
    local px,py=canvas:toView(mk.x,mk.y)
    if pin and px and py and area.x+px>=x1 and area.x+px<=x2 then
      local size=(d or 20)+(mk.text==selected and 6 or 0)
      local x,y,r=nearest(area.x+px,area.y+py,size,used,x1,x2,frame:GetHeight())
      pin.sourceX,pin.sourceY=area.x+px,area.y+py
      pin.guideX,pin.guideY,pin.guideSize=x,y,size
      used[#used+1]={x=x,y=y,r=r}
      pin.sq:ClearAllPoints()
      pin.sq:SetSize(size,size)
      pin.sq:SetPoint("CENTER",canvas.frame,"TOPLEFT",x,-y)
      pin.sq:Show()
      pin.fs:Hide()
      visible=visible+1
    elseif pin then pin.sq:Hide() pin.fs:Hide() end
  end
  if selected then
    for i,mk in ipairs(spec.marks or {}) do if mk.text==selected then position(i,mk) end end
  end
  for i,mk in ipairs(spec.marks or {}) do if not selected or mk.text~=selected then position(i,mk) end end
  thumb.shownMarks=visible
end

-- A stop has one face in the strip and may have additional map pins.
function G.highlight(row,on)
  for _,b in ipairs(row.controls) do
    if b.row==row then
      S.fill(b.edge,on and gold or b.colour)
      b.pic:SetAlpha(on and 1 or b.light)
    end
  end
end
local function selector(pool,p,i,r,x,y,d,selected,pin)
  local b=pool[i]
  if not b then
    b=portrait(p)
    pool[i]=b
    b:SetScript("OnDoubleClick",function(self)
      if self.row and self.row.action then N.Redesign.activate(self.row.action) end
    end)
  end
  b.row,b.selected,b.action,b.tip=r,selected,r.preview,r.tip
  r.controls[#r.controls+1]=b
  if pin then
    b:ClearAllPoints()
    b:SetSize(d,d)
    b:SetPoint("CENTER",pin,"CENTER",0,0)
    b:Show()
    pin:SetAlpha(0)
  else place(b,p,x,y,d,d) end
  face(b,r.icon,d,selected)
  b.light=selected and 1 or .88
  b.pic:SetAlpha(b.light)
  if r.order>0 then badge(b,tostring(r.order),d,selected)
  elseif b.badge then b.badge:Hide() end
  return b
end
local function stepper(ui,v,w,small)
  local n=#v.rows+(v.doorStop and 1 or 0)
  if n==0 then ui.strip:Hide() return 0 end
  local size=small and (v.trash and 30 or 33) or 43
  local inset=v.trash and (small and 53 or 70) or 0
  local cols=min(n,max(1,floor((w-10-inset)/(size+8))))
  local step=min(size+19,(w-8-inset)/cols)
  local h=ceil(n/cols)*(size+7)+5
  place(ui.strip,ui.host,ui.offset+5,5,w,h)
  if v.trash then
    local active=v.trash.active
    local b=control(ui.strip,ui.trashTab,1,"Trash",2,3,inset-3,h-6,v.trash.open,
      {active and "Back to "..v.preview.title or "Browse trash by enemy or ability"},active and gold or ink)
    b.bg=b.bg or S.rect(b,panel)
    b.bg:SetAllPoints(b)
    S.fill(b.bg,active and {.29,.20,.09} or panel)
    if not b.symbol then
      b.symbol=b:CreateTexture(nil,"ARTWORK")
      A.round(b,b.symbol)
      N.WikiPage.paintIcon(b.symbol,137025)
    end
    local d=small and 19 or 28
    place(b.symbol,b,(inset-3-d)/2,1,d,d)
    place(b.label,b,0,d,inset-3,h-7-d)
    S.font(b.label,"line",small and 12 or 14)
    b.rule=b.rule or S.rect(b,gold,"ARTWORK")
    if active then place(b.rule,b,3,h-8,inset-9,2) else b.rule:Hide() end
  else hideRest(ui.trashTab,0) end
  local function put(pool,index,r,j)
    local x=5+inset+(j%cols)*step+(step-size)/2
    local y=4+floor(j/cols)*(size+7)
    selector(pool,ui.strip,index,r,x,y,size,v.chosen==r and not (v.trash and v.trash.active))
  end
  if v.doorStop then put(ui.door,1,v.doorStop,0) else hideRest(ui.door,0) end
  for i,r in ipairs(v.rows) do put(ui.host.selectors,i,r,v.doorStop and i or i-1) end
  hideRest(ui.host.selectors,#v.rows)
  return h+5
end

-- Fit the floor to its panel without stretching rooms. Crop unused side
-- margins only where all recorded stops can remain inside together at 1x.
local function mapCrop(ui,spec,w,h)
  local wide=spec.art.w and spec.art.h and spec.art.w/spec.art.h
  if not ui.clips or not wide or not spec.marks[1] then return {x=0,w=w,width=w} end
  local first,last=1,0
  for _,m in ipairs(spec.marks) do first,last=min(first,m.x),max(last,m.x) end
  local width=max(w,floor(min(h*wide,(w-52)/max(.01,last-first))))
  local minX,maxX=max(0,last*width+26-w),min(width-w,first*width-26)
  local x=max(0,min(width-w,floor(min(maxX,max(minX,(width-w)/2)))))
  return {x=x,w=w,width=width}
end
local function switchMode(ui,ctx,v,x,y)
  local list=ctx.state.guideList
  if not v.map then hideRest(ui.mode,0) return end
  local b=control(ui.host,ui.mode,1,list and "Map" or "List",x,y,44,24,function()
    ctx.state.guideList=not list
    ctx.refresh()
  end,{list and "Show the floor map" or "Show bosses by name and level"},gold)
  b:SetFrameLevel((ui.host:GetFrameLevel() or 1)+3)
end

-- Keep the route and the locator on separate layers. A zoom repaints these
-- from normalized points, never by scaling the already-displaced portraits.
local function routeLayer(ui,t,ctx,v,crop)
  local a=ui.route
  if not a then
    if not v.route then return end
    a={dots={},pins={},swarms={},labels={},buttons={},toggle={},steps={}}
    ui.route=a
    a.panel=box(ui.host,well)
    a.title=S.text(a.panel,"pgHead")
    a.note=S.text(a.panel,"pgBody")
    a.note:SetWordWrap(true)
    a.note:SetJustifyV("TOP")
    a.source=S.text(a.panel,"small")
    a.status=S.text(a.panel,"line")
    local overlay=t.over or ui.host.instanceMap
    a.layer=CreateFrame("Frame",nil,overlay)
    a.layer:EnableMouse(false)
    a.layer:SetAllPoints(overlay)
    a.layer:SetFrameLevel(overlay:GetFrameLevel())
    a.key=box(a.layer,panel,line)
    a.face=portrait(a.key)
    a.face:EnableMouse(false)
    a.enemy=S.text(a.key,"pgBody")
    a.amount=S.text(a.key,"line")
  end
  if not v.route then
    a.layer:Hide() a.panel:Hide() hideRest(a.toggle,0)
    return
  end
  a.layer:Show()
  local view=t.m:View()
  local active=v.route.order
  local small=ctx.small
  local count=0
  local function inside(x,y,r)
    return x>=crop.x+r and x<=crop.x+crop.w-r and y>=view.y+r and y<=view.y+view.h-r
  end
  if not ctx.state.routeHidden then
    for _,path in ipairs(N.CompendiumGuideRoute.paths[v.map.floor] or {}) do
      local lit=path.to==active or (active>6 and path.to==5) or (active==0 and path.to==1)
      local colour=lit and {1,.8,.18} or path.optional and {.47,.88,1} or {.94,.84,.65}
      local d=lit and (small and 4 or 6) or (small and 3 or 4)
      local spacing=small and 8 or 11
      local distance=0
      for j=1,#path-2,2 do
        local x0,y0=view.left+path[j]*view.cw/1002,view.top+path[j+1]*view.ch/668
        local dx,dy=(path[j+2]-path[j])*view.cw/1002,(path[j+3]-path[j+1])*view.ch/668
        local length=math.sqrt(dx*dx+dy*dy)
        while distance<length and count<180 do
          local x,y=x0+distance*dx/length,y0+distance*dy/length
          if inside(x,y,d) then
            count=count+1
            local dot=a.dots[count]
            if not dot then
              dot={bg=S.rect(a.layer,well),core=S.rect(a.layer,colour,"BORDER")}
              a.dots[count]=dot
              A.round(a.layer,dot.bg)
              A.round(a.layer,dot.core)
            end
            place(dot.bg,a.layer,x-d/2-1,y-d/2-1,d+2,d+2)
            place(dot.core,a.layer,x-d/2,y-d/2,d,d)
            S.fill(dot.core,colour)
          end
          distance=distance+spacing
        end
        distance=distance-length
      end
    end
  end
  for i=count+1,#a.dots do a.dots[i].bg:Hide() a.dots[i].core:Hide() end
  local enemy=v.trash and v.trash.picked
  local points=v.trash and v.trash.points or {}
  local keep={}
  count=0
  local sparse=#points<=10
  local d=sparse and (small and 19 or 26) or (small and 7 or 9)
  a.areas={}
  for _,point in ipairs(points) do
    local x,y=view.left+point[2]*view.cw,view.top+point[3]*view.ch
    if inside(x,y,d/2) then
      count=count+1
      local edge=point[5] and {.93,.68,.31} or {1,.23,.12}
      if sparse then
        local b=a.pins[count] or portrait(a.layer)
        a.pins[count]=b
        b.sourceX,b.sourceY=x,y
        x,y=nearest(x,y,d,keep,crop.x,crop.x+crop.w,ui.viewport:GetHeight())
        b.guideX,b.guideY=x,y
        place(b,a.layer,x-d/2,y-d/2,d,d)
        face(b,enemy.icon,d,false)
        S.fill(b.edge,edge)
        b:SetAlpha(point[5] and .8 or 1)
        b.tip={enemy.label,point[5] and "Estimated floor" or "Recorded position","Open enemy details"}
        b.action=enemy.action
        keep[#keep+1]={x=x,y=y,r=d/2+2}
      else
        -- Large clusters take one pair of textures per point, never dozens
        -- of illegible portraits with competing mouse targets.
        local dot=a.swarms[count]
        if not dot then
          dot={bg=S.rect(a.layer,well,"ARTWORK"),core=S.rect(a.layer,edge,"OVERLAY")}
          a.swarms[count]=dot
          A.round(a.layer,dot.bg)
          A.round(a.layer,dot.core)
        end
        place(dot.bg,a.layer,x-d/2-1,y-d/2-1,d+2,d+2)
        place(dot.core,a.layer,x-d/2,y-d/2,d,d)
        S.fill(dot.core,edge)
      end
      a.areas[count]={x-d/2,y-d/2,x+d/2,y+d/2}
    end
  end
  hideRest(a.pins,sparse and count or 0)
  for i=(sparse and 0 or count)+1,#a.swarms do a.swarms[i].bg:Hide() a.swarms[i].core:Hide() end
  a.visible=count
  a.key:Hide()
  if enemy and view.cw<=crop.w+1 then
    local size=small and 26 or 35
    local available=small and 202 or 232
    local x,y=crop.x+crop.w-available-8,small and 38 or 66
    -- Keep the dock and gangway clear on the second floor.
    if v.map.floor==2 then y=ui.viewport:GetHeight()-size-23 end
    local amount=(#points-v.trash.estimated).." mapped"
    if v.trash.estimated>0 then
      amount=v.trash.estimated==#points and (#points.." estimated") or
        ((#points-v.trash.estimated).." + "..v.trash.estimated.." estimated")
    end
    place(a.key,a.layer,x,y,available,size+15)
    place(a.face,a.key,5,7,size,size)
    face(a.face,enemy.icon,size,false)
    S.fill(a.face.edge,{1,.32,.14})
    text(a.enemy,a.key,enemy.label,size+11,3,available-size-14,18,gold)
    text(a.amount,a.key,amount,size+11,small and 20 or 24,available-size-14,18,ink)
    a.areas[#a.areas+1]={x,y,x+available,y+size+15}
  end
  return keep
end

local function routeLabels(ui,v,t,crop)
  local a=ui.route
  if not (a and v.route) then return end
  local occupied=a.areas
  if t.m.zoom==1 then
    occupied[#occupied+1]={crop.x+crop.w*.37,0,crop.x+crop.w*.66,crop.w*.09}
  end
  -- A pair of adjacent recorded points can be closer than a portrait.
  -- Give both a target and point back to their actual map coordinates.
  a.leads=a.leads or {}
  local used=0
  local function leader(pin)
    local dx,dy=pin.guideX-pin.sourceX,pin.guideY-pin.sourceY
    local length=math.sqrt(dx*dx+dy*dy)
    if length<5 then return end
    for dist=0,length,3 do
      local size=dist==0 and 6 or 2
      local x=pin.sourceX+dist*dx/length
      local y=pin.sourceY+dist*dy/length
      if x>=crop.x+size and y>=size and x<=crop.x+crop.w-size and y<=ui.viewport:GetHeight()-size then
        used=used+1
        local dot=a.leads[used]
        if not dot then
          dot={bg=S.rect(a.layer,well,"ARTWORK"),core=S.rect(a.layer,gold,"OVERLAY")}
          a.leads[used]=dot
          A.round(a.layer,dot.bg)
          A.round(a.layer,dot.core)
        end
        place(dot.bg,a.layer,x-size/2-1,y-size/2-1,size+2,size+2)
        place(dot.core,a.layer,x-size/2,y-size/2,size,size)
      end
    end
  end
  for _,pin in ipairs(a.pins) do if pin:IsShown() then leader(pin) end end
  for i,mk in ipairs(v.map.marks) do
    local pin=t.marks[i]
    if pin and pin.sq:IsShown() then
      leader(pin)
      local x,y,r=pin.guideX,pin.guideY,pin.guideSize/2
      occupied[#occupied+1]={x-r,y-r,x+r,y+r}
    end
  end
  local function fits(x,y,w)
    if x<crop.x+2 or x+w>crop.x+crop.w-2 or y<1 or y+19>ui.viewport:GetHeight() then return end
    for _,area in ipairs(occupied) do
      if x<area[3]+2 and y<area[4]+2 and x+w>area[1]-2 and y+19>area[2]-2 then return end
    end
    return true
  end
  local n=0
  for i,mk in ipairs(v.map.marks) do
    local pin=t.marks[i]
    local stop=v.byOrder[mk.text]
    if stop and pin and pin.sq:IsShown() then
      local x,y,r=pin.guideX,pin.guideY,pin.guideSize/2+5
      local label=a.labels[n+1]
      if not label then
        label=box(a.layer,well)
        label.text=S.text(label,"small")
        a.labels[n+1]=label
      end
      local name=stop.boss.name
      if mk.text==3 and crop.w>570 then name=name.."  ·  Optional" end
      S.font(label.text,"pgBody",crop.w>570 and 14 or 12)
      local width=width(label.text,name,"small")+12
      local right=mk.text==0 or mk.text==2 or mk.text==3 or mk.text==4 or mk.text==7
      local u,z=y-10,x-r-width
      if right then z=x+r end
      if not fits(z,u,width) then z=right and x-r-width or x+r end
      if not fits(z,u,width) then z,u=x-width/2,y-r-20 end
      if not fits(z,u,width) then u=y+r end
      if not fits(z,u,width) then
        z=max(crop.x+3,min(crop.x+crop.w-width-3,x-width/2))
        for offset=0,38,19 do
          u=y-r-20-offset
          if fits(z,u,width) then break end
          u=y+r+offset
          if fits(z,u,width) then break end
        end
      end
      if not fits(z,u,width) then
        -- At the ship or beside a dense cloud, try the free space on each
        -- side and connect the displaced label to the numbered portrait.
        for offset=20,100,10 do
          for _,sx in ipairs({x+r,x-r-width}) do
            z=max(crop.x+3,min(crop.x+crop.w-width-3,sx))
            u=y-10-offset
            if fits(z,u,width) then break end
            u=y-10+offset
            if fits(z,u,width) then break end
          end
          if fits(z,u,width) then
            leader({sourceX=x,sourceY=y,guideX=max(z+3,min(x,z+width-3)),guideY=u+9})
            break
          end
        end
      end
      if fits(z,u,width) then
        n=n+1
        place(label,a.layer,z,u,width,19)
        text(label.text,label,name,6,0,width-10,19,stop==v.chosen and gold or ink)
        occupied[#occupied+1]={z,u,z+width,u+19}
      else label:Hide() end
    end
  end
  for i=n+1,#a.labels do a.labels[i]:Hide() end
  for i=used+1,#a.leads do a.leads[i].bg:Hide() a.leads[i].core:Hide() end
end

local function routePanel(ui,ctx,v,w,y,h)
  local a,r=ui.route,v.route
  if not (a and r) then return end
  local p=a.panel
  local compact=h<221 or w<585
  local t=v.trash
  local n=0
  place(p,ui.host,0,y,w,h)
  local rhs=w-8
  local function move(target,label)
    if not target then return end
    local size=compact and 31 or min(173,38+#target.label*8)
    rhs,n=rhs-size,n+1
    local b=control(p,a.buttons,n,compact and label or (label=="<" and "< "..target.label or target.label.." >"),
      rhs,5,size-3,26,target.action,{(label=="<" and "Previous" or "Next").." stop",target.label},gold)
    if not b.rim then b.rim=S.edge(b,line) b.bg=S.rect(b,well) b.bg:SetAllPoints(b) end
    S.fill(b.bg,label=="<" and well or {.29,.18,.068})
    S.font(b.label,"pgBody",14)
  end
  move(r.next,">")
  move(r.previous,"<")
  hideRest(a.buttons,n)
  S.font(a.title,"pgHead",compact and 15 or 21)
  text(a.title,p,r.from.."   >   "..r.to,10,5,rhs-16,26,gold)
  if compact then
    text(a.note,p,r.note,10,32,w-20,h-54,ink)
  else
    a.note:Hide()
    local pitch=floor((h-89)/#r.steps)
    for i,pair in ipairs(r.steps) do
      local row=a.steps[i]
      if not row then
        row={key=S.text(p,"pgBody"),words=S.text(p,"pgBody")}
        for _,f in pairs(row) do f:SetJustifyV("TOP") end
        row.words:SetWordWrap(true)
        a.steps[i]=row
      end
      local top=47+(i-1)*pitch
      S.font(row.key,"pgBody",15)
      S.font(row.words,"pgBody",pitch>=57 and 16 or 14)
      text(row.key,p,pair[1],11,top,116,pitch,gold)
      text(row.words,p,pair[2],130,top,w-144,pitch,ink)
    end
  end
  for i=(compact and 0 or #r.steps)+1,#a.steps do
    a.steps[i].key:Hide() a.steps[i].words:Hide()
  end
  local locator=t and t.picked
  local location=locator and (locator.label.."  ·  "..(#t.points-t.estimated).." mapped"..(t.estimated>0 and ("  ·  "..t.estimated.." estimated") or ""))
  if locator and a.visible<#t.points then location=locator.label.."  ·  "..a.visible.." of "..#t.points.." in view" end
  if a.key:IsShown() then location=nil end
  local status=ctx.state.routeHidden and "Route hidden  ·  Positions are approximate" or "Suggested route  ·  Positions are approximate"
  text(a.status,p,location or status,10,h-(compact and 22 or 44),w-20,22,location and gold or dim)
  if compact then a.source:Hide() else
    text(a.source,p,"Route and floor estimates use the original dungeon layout. Patrols may move.",10,h-23,w-20,19,dim)
  end
end
local function floorMap(ui,ctx,v,w,h)
  local host,small=ui.host,ctx.small
  local map,bar=host.instanceMap,ui.mapBar
  local left=floor(min(w*(small and .555 or .615),h*1.5))
  if v.route then left=floor(w*(small and .466 or .52)) end
  if ui.route then ui.route.panel:Hide() ui.route.layer:Hide() hideRest(ui.route.toggle,0) end
  local function noMap()
    map:Hide() bar:Hide() ui.viewport:Hide()
    hideRest(host.markers,0)
    return 0
  end
  if not v.map or ctx.state.guideList then return noMap() end
  local fw=left-(v.route and 223 or 141)
  local floors=v.floors
  local n=#floors
  local barH=small and 30 or 36
  local mapH=v.route and min(floor(left/1.5),h-barH-93) or h-barH
  place(bar,host,0,0,left,barH)
  local crop=mapCrop(ui,v.map,left,mapH)
  place(ui.viewport,host,0,barH,left,mapH)
  place(map,ui.viewport,-crop.x,0,crop.width,mapH)
  if not N.WikiMap.thumb(map,v.map) then return noMap() end
  local t=N.WikiMap.thumbOf(map)
  local canvas,button=t.m,t.btn
  t.at:Hide() t.band:Hide()
  local saved=ctx.state.floorZoom
  if saved and saved.floor==v.map.floor then canvas:SetView(saved.zoom,saved.cx,saved.cy)
  else ctx.state.floorZoom=nil end
  local active=v.chosen and v.chosen.order
  if v.trash and v.trash.active then active=nil end
  S.call(button,"SetHitRectInsets",crop.x,crop.width-crop.x-crop.w,0,0)
  local d=small and 32 or 42
  if v.route then d=small and 27 or 36 end
  if #v.map.marks>11 then d=small and 26 or 32 end
  local function position()
    local count=0
    for i,r in ipairs(v.rows) do r.controls={host.selectors[i]} end
    if v.doorStop then v.doorStop.controls={ui.door[1]} end
    local keep=routeLayer(ui,t,ctx,v,crop)
    G.spaceMarks(map,v.map,d,active,crop,keep)
    for i,m in ipairs(v.map.marks) do
      local r=v.byOrder[m.text]
      local pin=t.marks[i]
      if pin and pin.sq:IsShown() then
        if r then
          count=count+1
          local selected=active==r.order
          local size=r.order==0 and 20 or d+(selected and 6 or 0)
          local b=selector(host.markers,t.over,count,r,nil,nil,size,selected,pin.sq)
          if m.unsure then
            b.tip={r.boss.name,"Possible position on this floor","Click to inspect · Double-click for details"}
            if not selected then b.light=.57 b.pic:SetAlpha(b.light) end
          end
        else
          -- Keep the native number for an unmatched position.
          pin.fs:ClearAllPoints()
          pin.fs:SetPoint("CENTER",pin.sq,"CENTER",0,0)
          pin.fs:Show()
        end
      end
    end
    hideRest(host.markers,count)
    routeLabels(ui,v,t,crop)
  end
  local function zoom(delta,atPointer)
    if not delta then canvas:ResetView()
    elseif atPointer then
      local x,y=canvas:CursorAt()
      canvas:ZoomAt(x,y,delta)
    else
      local fx,fy=canvas.cx,canvas.cy
      for _,m in ipairs(v.map.marks) do
        if m.text==active then fx,fy=m.x,m.y break end
      end
      local point=v.trash and v.trash.points and v.trash.points[1]
      if point then fx,fy=point[2],point[3] end
      canvas:SetView(N.Map.zoomStep(canvas.zoom,delta,canvas:maxZoom()),fx,fy)
    end
    ctx.state.floorZoom={floor=v.map.floor,zoom=canvas.zoom,cx=canvas.cx,cy=canvas.cy}
    ui.position()
  end
  button:EnableMouseWheel(true)
  button:SetScript("OnMouseWheel",function(_,delta) zoom(delta,true) end)
  button:SetScript("OnMouseDown",function(_,key) if key=="RightButton" then zoom() end end)
  button:SetScript("OnEnter",function()
    S.tipShow(button,{v.map.label or v.title,"Wheel to zoom · Right-click to reset","Click to open the map"})
  end)
  if not ui.mapClick then
    ui.mapClick=function() N.WikiMap.show(t.spec) end
    button:SetScript("OnClick",ui.mapClick)
  end
  local stride=min(76,floor(fw/max(1,n)))
  for i,tb in ipairs(floors) do
    local label=tb.label
    if stride<63 then label=label:match("%d+") or "Map" end
    local b=control(bar,ui.floors,i,label,4+(i-1)*stride,0,stride-2,barH-2,tb.action,tb.tip,tb.active and gold or dim)
    b.rule=b.rule or S.rect(b,gold,"ARTWORK")
    if tb.active then place(b.rule,b,6,barH-4,stride-14,2) else b.rule:Hide() end
  end
  hideRest(ui.floors,n)
  if n==0 then text(ui.floorName,bar,"Map",12,1,fw-24,barH-2,gold) else ui.floorName:Hide() end
  local top=(barH-26)/2
  control(bar,ui.zoom,1,"-",left-132,top,25,26,function() zoom(-1) end,{"Zoom out"})
  control(bar,ui.zoom,2,"+",left-105,top,25,26,function() zoom(1) end,{"Zoom in on this stop"})
  control(bar,ui.zoom,3,"1×",left-78,top,30,26,function() zoom() end,{"Reset map zoom"})
  switchMode(ui,ctx,v,left-46,top)
  ui.position=position
  if v.route then
    ui.position=function()
      position()
      routePanel(ui,ctx,v,left,barH+mapH,h-barH-mapH)
      control(bar,ui.route.toggle,1,ctx.state.routeHidden and "Show route" or "Hide route",left-217,top,82,26,
        function() ctx.state.routeHidden=not ctx.state.routeHidden ctx.refresh() end,
        {"Suggested route","Approximate path on the original floor map. Blue marks show the optional branch."},gold)
    end
  end
  return left+8
end

-- Without a usable floor (including clients without that art), keep the
-- same encounter preview and make the whole roster available by name.
local function roster(ui,ctx,v,w,h)
  local side=ui.roster
  if not side then
    side=box(ui.host,well)
    ui.roster=side
    side.rows={}
    side.trash={}
    side.order=S.text(side,"small")
    side.name=S.text(side,"small")
    side.level=S.text(side,"small")
    side.level:SetJustifyH("RIGHT")
    side.scroll=S.rect(side,gold)
    side:EnableMouseWheel(true)
  end
  local small=ctx.small
  local left=floor(w*.345)
  place(side,ui.host,0,0,left,h)
  local head,rh=small and 23 or 30,small and 29 or 38
  local size=rh-5
  local take=max(1,floor((h-head)/rh))
  local n=#v.rows
  local x=size+33
  if v.map then side.order:Hide() else text(side.order,side,"#",13,0,18,head,dim) end
  text(side.name,side,"Boss",x,0,left-x-56,head,dim)
  text(side.level,side,"Level",left-52,0,42,head,dim)
  if v.trash then
    control(side,side.trash,1,v.trash.active and "< Boss" or "Trash >",left-145,0,74,head,v.trash.open,
      {v.trash.active and "Back to "..v.preview.title or "Browse trash by enemy or ability"},gold)
  else hideRest(side.trash,0) end
  switchMode(ui,ctx,v,1,max(0,(head-24)/2))
  local function redraw(start)
    local skip=max(0,min(start,n-take))
    ctx.state.guideOffset=skip
    for i=1,min(take,n) do
      local b=side.rows[i]
      if not b then
        b=button(side)
        side.rows[i]=b
        b.bg=S.rect(b,well,"BACKGROUND")
        b.bg:SetAllPoints(b)
        b.rule=S.rect(b,gold,"ARTWORK")
        b.number=S.text(b,"small")
        b.number:SetJustifyH("RIGHT")
        b.label=S.text(b,"line")
        b.level=S.text(b,"line")
        b.level:SetJustifyH("RIGHT")
        b.icon=portrait(b)
        b.icon:EnableMouse(false)
        b:SetScript("OnDoubleClick",function(self)
          if self.open then N.Redesign.activate(self.open) end
        end)
      end
      local r=v.rows[skip+i]
      local chosen=v.chosen==r
      b.action,b.tip,b.open=r.preview,r.tip,r.action
      place(b,side,0,head+(i-1)*rh,left-4,rh)
      if chosen then place(b.rule,b,0,0,2,rh) else b.rule:Hide() end
      S.fill(b.bg,chosen and {.25,.19,.12} or i%2==0 and {.094,.081,.07} or well)
      text(b.number,b,tostring(r.order),3,0,18,rh,chosen and gold or dim)
      place(b.icon,b,27,2,size,size)
      face(b.icon,r.icon,size,chosen)
      text(b.label,b,r.boss.name,x,0,left-x-48,rh,chosen and gold or ink)
      text(b.level,b,tostring(r.cells[1]),left-47,0,37,rh,dim)
    end
    hideRest(side.rows,min(n,take))
    if n>take then
      local track=h-head
      place(side.scroll,side,left-3,head+track*skip/n,3,track*take/n)
    else side.scroll:Hide() end
  end
  local start=ctx.state.guideOffset or 0
  for i,r in ipairs(v.rows) do
    if r==v.chosen then start=min(i-1,max(start,i-take)) break end
  end
  side:SetScript("OnMouseWheel",function(_,delta) redraw(ctx.state.guideOffset-delta*3) end)
  redraw(start)
  return left+8
end
local function title(ui,preview,w,small)
  local p=ui.content
  local dragon=not small and preview.icon and preview.icon.encounterArt and not preview.icon.event
  local d=small and 46 or 58
  local h=dragon and 104 or d
  place(ui.hero,p,dragon and 46 or 0,dragon and 14 or 0,d,d)
  face(ui.hero,preview.icon,d,true)
  if dragon then A.dragon(ui.dragon,ui.hero.pic,d-6,preview.order) else ui.dragon:Hide() end
  ui.hero.action,ui.hero.tip=preview.open,{preview.title,preview.subtitle,preview.damageNote}
  local x=dragon and 128 or d+11
  local travel=preview.gear~=nil
  if travel then
    local info={}
    for _,pair in ipairs(preview.numbers) do
      if pair[1]=="Level" then info[#info+1]="Level "..pair[2]
      elseif pair[1]=="HP" then info[#info+1]=pair[2].." HP"
      else info[#info+1]=pair[2].." per hit" end
    end
    ui.routeFacts=ui.routeFacts or S.text(p,"pgBody")
    local top=small and 0 or 10
    S.font(ui.title,"pgTitle",small and 20 or 24)
    S.font(ui.sub,"pgBody",small and 13 or 15)
    S.font(ui.routeFacts,"pgBody",small and 14 or 16)
    text(ui.title,p,preview.title,x,top,w-x-64,28,ink)
    text(ui.sub,p,preview.subtitle,x,top+28,w-x-5,19,dim)
    text(ui.routeFacts,p,table.concat(info,"  ·  "),x,top+49,w-x-4,20,gold)
    control(p,ui.nav,1,"<",w-55,0,25,25,preview.previous,preview.previousTip)
    control(p,ui.nav,2,">",w-28,0,25,25,preview.next,preview.nextTip)
    for _,a in ipairs(ui.facts) do a.value:Hide() a.key:Hide() end
    return small and 75 or h
  elseif ui.routeFacts then ui.routeFacts:Hide() end
  S.font(ui.sub,"line")
  local nameWidth=w-x-59
  S.font(ui.title,"pgTitle")
  if width(ui.title,preview.title,"pgTitle")>nameWidth then S.font(ui.title,"name") end
  text(ui.title,p,preview.title,x,h/2-23,nameWidth,26)
  text(ui.sub,p,preview.subtitle,x,h/2+2,w-x-5,18,dim)
  control(p,ui.nav,1,"<",w-55,0,25,25,preview.previous,preview.previousTip)
  control(p,ui.nav,2,">",w-28,0,25,25,preview.next,preview.nextTip)
  local y=h+7
  local left=0
  for i,f in ipairs(preview.numbers) do
    local a=ui.facts[i] or {value=S.text(p,"name"),key=S.text(p,"small")}
    ui.facts[i]=a
    local field=max(50,width(a.value,f[2],"name")+18,width(a.key,f[1],"small")+16)
    if left+field>w then left,y=0,y+38 end
    text(a.value,p,f[2],left,y,field-4,20)
    text(a.key,p,f[1],left,y+19,field-4,16,dim)
    left=left+field
  end
  for i=#preview.numbers+1,#ui.facts do ui.facts[i].value:Hide() ui.facts[i].key:Hide() end
  return #preview.numbers>0 and y+42 or y
end
local function lootLine(ui,preview,w,y)
  local p=ui.loot
  local row=preview.featured
  place(p,ui.content,0,y,w,32)
  local featured=ui.featured
  if row then
    place(featured,p,4,1,w-121,30)
    featured.action=row.action
    N.CompendiumItemActions.bind(featured,row.item,row.tip)
    place(featured.pic,featured,4,6,18,18)
    N.WikiPage.paintIcon(featured.pic,row.icon)
    local nameW=min(w-202,width(featured.label,row.label)+4)
    text(featured.label,featured,row.label,28,0,nameW,29,row.colour or link)
    text(featured.rate,featured,row.cells[1],32+nameW,0,56,29,dim)
  else N.CompendiumItemActions.bind(featured,nil) featured:Hide() end
  if preview.drops and not row then
    control(p,ui.links,1,preview.drops.label,5,1,96,30,preview.drops.action,preview.drops.tip,link)
  elseif ui.links[1] then ui.links[1]:Hide() end
  local btn=control(p,ui.links,2,preview.openLabel,w-114,1,112,30,preview.open,{preview.title,preview.openLabel},link)
  btn:SetAlpha(preview.open and 1 or .45)
  return y+39
end
local function spellList(ui,p,casts,w,y,first,small)
  local count=first or 0
  for _,r in ipairs(casts) do
    count=count+1
    local b=ui.spells[count]
    if not b then
      b=button(p)
      ui.spells[count]=b
      b.pic=b:CreateTexture(nil,"ARTWORK")
      b.name=S.text(b,"line")
      b.meta=S.text(b,"small")
      b.words=S.text(b,"line")
      b.words:SetWordWrap(true)
    end
    b.spell,b.action,b.tip=r.spell,r.action,r.tip
    local words=r.hint or r.effect
    local rows=words and 32 or 0
    local d=small and 28 or 32
    place(b,p,0,y,w,40+rows)
    place(b.pic,b,3,3,d,d)
    if not N.WikiPage.paintIcon(b.pic,r.icon) then N.WikiPage.paintIcon(b.pic,134400) end
    text(b.name,b,r.label,d+12,0,w-d-18,17)
    text(b.meta,b,r.meta,d+12,16,w-d-18,16,dim)
    if rows>0 then text(b.words,b,words,d+12,32,w-d-18,rows) else b.words:Hide() end
    y=y+40+rows
  end
  return y,count
end

local function ability(pool,p,i,r,w,y,pitch,small)
  local b=pool[i]
  if not b then
    b=button(p)
    b.pic=b:CreateTexture(nil,"ARTWORK")
    b.bg=S.rect(b,well)
    b.bg:SetAllPoints(b)
    b.name=S.text(b,"pgBody")
    b.meta=S.text(b,"line")
    b.meta:SetJustifyH("RIGHT")
    b.hint=S.text(b,"line")
    pool[i]=b
  end
  if b.hover then b:GetScript("OnLeave")(b) end
  b.spell,b.action,b.tip=r.spell,r.action,r.tip
  place(b,p,4,y,w-8,pitch-1)
  S.fill(b.bg,i%2==0 and {.122,.097,.074} or {.09,.071,.056})
  local size=small and 25 or 31
  place(b.pic,b,5,(pitch-size)/2,size,size)
  if not N.WikiPage.paintIcon(b.pic,r.icon) then N.WikiPage.paintIcon(b.pic,134400) end
  local x=size+13
  local meta=r.meta:gsub("instant","Instant"):gsub(" yd range"," yd"):gsub("Lasts ",""):gsub("1800 s","30 min")
  meta=meta:gsub("Sneed's Shredder","Shredder")
  if small and (meta:match("^Shredder") or meta:match("^Sneed")) then meta=meta:gsub(" · 5 yd","") end
  S.font(b.name,"pgBody",small and 14 or 16)
  S.font(b.meta,"pgBody",small and 13 or 14)
  S.font(b.hint,"pgBody",small and 13 or 15)
  local metaW=min(w*.58,width(b.meta,meta)+6)
  local label=small and r.spell==3605 and "Summon Golem" or r.label
  text(b.name,b,label,x,1,w-x-metaW-22,pitch/2,gold)
  text(b.meta,b,meta,w-metaW-16,1,metaW,pitch/2,dim)
  text(b.hint,b,r.hint or "Open for spell details.",x,pitch/2-1,w-x-18,pitch/2,ink)
end

local function createTrash(host)
  local p=box(host,well)
  local a={frame=p,buttons={},rows={},headers={},abilities={},links={}}
  a.name=S.text(p,"pgHead")
  a.count=S.text(p,"small")
  a.empty=S.text(p,"pgBody")
  a.sources=S.text(p,"small")
  a.header=S.rect(p,strip)
  a.scroll=S.rect(p,gold)
  a.search=CreateFrame("EditBox",nil,p)
  local edit=a.search
  S.font(edit,"input")
  edit:SetTextInsets(7,5,0,0)
  edit:SetAutoFocus(false)
  S.rect(edit,{.043,.037,.03}):SetAllPoints(edit)
  S.edge(edit,line)
  a.hint=S.text(edit,"line")
  edit:SetScript("OnTextChanged",function(e,user)
    if not a.mute and user~=false and a.filter then a.filter("trashQuery",e:GetText()) end
  end)
  edit:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
  edit:SetScript("OnEscapePressed",function(e)
    e:ClearFocus()
    if a.filter and e:GetText()~="" then a.filter("trashQuery","") end
  end)
  edit:SetScript("OnHide",function(e) e:ClearFocus() end)
  p:EnableMouseWheel(true)
  p:SetScript("OnHide",function()
    edit:ClearFocus()
    a.filter=nil
    p:SetScript("OnMouseWheel",nil)
    hideRest(a.rows,0)
    hideRest(a.buttons,0)
    hideRest(a.links,0)
    hideRest(a.abilities,0)
  end)
  a.card=box(p,panel)
  a.face=portrait(a.card)
  a.face:EnableMouse(false)
  a.title=S.text(a.card,"pgHead")
  a.meta=S.text(a.card,"line")
  a.noSpells=S.text(a.card,"line")
  return a
end

-- A fixed profile lets the list scroll independently. Cast, school/range
-- and a short response stay in view even at the narrowest window width.
local function enemyProfile(a,m,w,y,h,small)
  local p=a.card
  if not m then
    p:Hide()
    hideRest(a.abilities,0)
    hideRest(a.links,0)
    return
  end
  place(p,a.frame,0,y,w,h)
  local d=small and 33 or 40
  place(a.face,p,5,5,d,d)
  face(a.face,m.icon,d,true)
  local left=d+12
  S.font(a.title,"pgHead",small and 15 or 18)
  S.font(a.meta,"pgBody",small and 13 or 15)
  text(a.title,p,m.label,left,2,w-left-200,23,gold)
  text(a.meta,p,m.meta.."  ·  "..m.note,left,24,w-left-6,19,dim)
  control(p,a.links,1,"All drops >",w-198,1,81,24,m.drops,{m.label,"Open drops"},link)
  control(p,a.links,2,"Enemy details >",w-117,1,116,24,m.action,m.tip,link)
  local pitch=small and 40 or 46
  if #m.spells==0 then
    text(a.noSpells,p,"No special abilities recorded.",left,48,w-left-8,23,dim)
  else a.noSpells:Hide() end
  for i,r in ipairs(m.spells) do
    ability(a.abilities,p,i,r,w,(small and 45 or 51)+(i-1)*pitch,pitch,small)
  end
  hideRest(a.abilities,#m.spells)
end

local function trashTable(ui,ctx,v,w,h)
  local a=ui.trashBrowser or createTrash(ui.host)
  ui.trashBrowser=a
  local p,t,s,small=a.frame,v.trash,ctx.state,ctx.small
  ui.scroll:Hide() ui.track:Hide() ui.empty:Hide()
  place(p,ui.host,ui.offset+5,ui.top+4,w-10,h-8)
  w,h=w-10,h-8
  local y=small and 33 or 42
  local rows=t.rows
  S.font(a.name,"pgHead",small and 16 or 21)
  S.font(a.count,"pgBody",small and 12 or 14)
  text(a.name,p,"Trash",5,0,small and 59 or 78,y,gold)
  text(a.count,p,#rows.." of "..#t.all,small and 64 or 83,0,small and 57 or 72,y,dim)
  local k=small and 90 or 111
  local x=w-2*k-34
  local searchX=small and 121 or 156
  place(a.search,p,searchX,(y-25)/2,x-searchX-6,25)
  local query=s.trashQuery or ""
  a.mute=true
  if a.search:GetText()~=query then a.search:SetText(query) end
  a.mute=nil
  a.filter=t.filter
  text(a.hint,a.search,query=="" and (small and "Enemy or spell" or "Find an enemy or spell") or "",7,0,x-searchX-15,25,dim)
  local function choose(key,value)
    return function()
      a.search:ClearFocus()
      t.filter(key,value)
    end
  end
  local floors=s.trashFloor==1 and 2 or not s.trashFloor and 1 or nil
  local rank=s.trashRank=="Elite" and "Normal" or not s.trashRank and "Elite" or nil
  local function filter(i,label,action,tip,active)
    local b=control(p,a.buttons,i,label,x+(i-1)*k,(y-25)/2,k-3,25,action,tip,gold)
    if not b.edge then
      b.edge=S.edge(b,line)
      b.bg=S.rect(b,well)
      b.bg:SetAllPoints(b)
    end
    S.fill(b.bg,active and {.29,.20,.09} or panel)
  end
  filter(1,s.trashFloor and "Floor "..s.trashFloor or "Both floors",choose("trashFloor",floors),
    {"Filter by floor","Click to cycle through Floor 1, Floor 2 and both floors."},s.trashFloor)
  filter(2,s.trashRank or "All ranks",choose("trashRank",rank),
    {"Filter by rank","Click to cycle through Elite, Normal and all ranks."},s.trashRank)
  control(p,a.buttons,3,"<",w-31,(y-25)/2,28,25,t.open,{"Back to "..v.preview.title},link)
  local heading=small and 21 or 25
  local pitch=small and 26 or 32
  place(a.header,p,0,y,w,heading)
  local widths=small and {55,52,46,65} or {70,67,58,99,71}
  local labels=small and {"Enemy","Rank","Level","Floor","Per hit"} or {"Enemy","Rank","Level","Floor","Attack","Per hit"}
  local right=w-14
  local offsets={}
  for i=#widths,1,-1 do right=right-widths[i] offsets[i]=right end
  for i,label in ipairs(labels) do
    local f=a.headers[i] or S.text(p,"line")
    a.headers[i]=f
    S.font(f,"pgBody",small and 12 or 14)
    text(f,p,label,offsets[i-1] or 9,y,widths[i-1] or right-9,heading,dim)
  end
  for i=#labels+1,#a.headers do a.headers[i]:Hide() end
  y=y+heading
  local cardH=t.picked and ((small and 49 or 55)+(small and 40 or 46)*max(1,#t.picked.spells)) or 0
  local take=max(1,floor((h-y-cardH-24)/pitch))
  local limit=max(0,#rows-take)
  local function draw(offset,persist)
    local top=max(0,min(limit,offset))
    a.top=top
    -- Widening can fit the entire roster. Preserve the narrow list's first
    -- visible row for a subsequent resize or Back from an open destination.
    if persist then
      s.trashTop=top
      s.trashFollow=t.index and t.index>top and t.index<=top+take or false
    end
    for i=1,min(#rows,take) do
      local m=rows[top+i]
      local b=a.rows[i]
      if not b then
        b=button(p)
        b.bg=S.rect(b,well)
        b.bg:SetAllPoints(b)
        b.edge=S.rect(b,gold,"ARTWORK")
        b.icon=portrait(b)
        b.icon:EnableMouse(false)
        b.name=S.text(b,"pgBody")
        b.fields={}
        a.rows[i]=b
      end
      if b.hover then b:GetScript("OnLeave")(b) end
      b.row,b.action,b.tip=m,m.preview,m.tip
      place(b,p,0,y+(i-1)*pitch,w-5,pitch-1)
      S.fill(b.bg,m.selected and {.28,.195,.102} or (top+i)%2==0 and {.103,.084,.066} or well)
      if m.selected then place(b.edge,b,0,0,2,pitch-1) else b.edge:Hide() end
      local d=pitch-5
      place(b.icon,b,6,2,d,d)
      face(b.icon,m.icon,d,m.selected)
      S.font(b.name,"pgBody",small and 14 or 15)
      text(b.name,b,m.label,d+12,0,right-d-16,pitch-1,m.selected and gold or ink)
      local values={m.rank,m.level,m.floorLabel,small and m.perHit or "Melee",not small and m.perHit or nil}
      for j,value in ipairs(values) do
        local f=b.fields[j] or S.text(b,"line")
        b.fields[j]=f
        S.font(f,"pgBody",small and 12 or 14)
        text(f,b,value,offsets[j],0,widths[j]-3,pitch-1,j==1 and m.rank=="Elite" and gold or ink)
      end
      for j=#values+1,#b.fields do b.fields[j]:Hide() end
    end
    hideRest(a.rows,min(#rows,take))
    if limit>0 then
      local track=pitch*take
      place(a.scroll,p,w-4,y+track*top/#rows,3,track*take/#rows)
    else a.scroll:Hide() end
  end
  local start=s.trashTop or 0
  if (s.trashReveal or s.trashFollow) and t.index then start=min(t.index-1,max(start,t.index-take)) end
  draw(start)
  if s.trashReveal or s.trashTop==nil then
    s.trashTop,s.trashFollow=start,t.index~=nil
  end
  s.trashReveal=nil
  p:SetScript("OnMouseWheel",function(_,delta)
    if limit>0 then draw(a.top-delta*3,true) end
  end)
  if #rows==0 then
    text(a.empty,p,"No matching enemies or spells.",10,y+9,w-24,24,dim)
    control(p,a.buttons,4,"Clear filters",10,y+38,92,24,t.clear,{"Show all enemies"},link)
  else a.empty:Hide() hideRest(a.buttons,3) end
  enemyProfile(a,t.picked,w,h-22-cardH,cardH,small)
  text(a.sources,p,small and "Melee damage per hit from combat logs." or "Melee damage per hit comes from combat logs. Locations use the original dungeon.",
    8,h-21,w-16,20,dim)
end

local function monsterList(ui,v,p,w,y,small)
  local preview=v.preview
  local list=preview.monsters
  local count=#list
  local h=small and 72 or 88
  local d=small and 30 or 46
  local cols=max(1,floor(w/(small and 74 or 94)))
  local span=floor(w/cols)
  for i,r in ipairs(list) do
    local b=ui.monsters[i]
    if not b then
      b=portrait(p)
      ui.monsters[i]=b
      b.caption=button(p)
      b.label=S.text(b.caption,"small")
      b.label:SetWordWrap(true)
      b.label:SetJustifyH("CENTER")
      b.warn=S.text(b.caption,"small")
      b.warn:SetJustifyH("CENTER")
    end
    local left,top=((i-1)%cols)*span,y+floor((i-1)/cols)*h
    place(b,p,left+(span-d)/2,top+2,d,d)
    face(b,r.icon,d,r.selected)
    if r.points then badge(b,"×"..r.points,d,r.selected) elseif b.badge then b.badge:Hide() end
    b.action,b.tip=r.preview,r.tip
    place(b.caption,p,left,top+d+4,span,h-d-5)
    b.caption.tip,b.caption.action=r.tip,r.preview
    text(b.label,b.caption,r.label,0,0,span,30,r.selected and gold or ink)
    if preview.warn and r.watch then
      S.fill(b.edge,{1,.36,.13})
      text(b.warn,b.caption,"!",span/2-d/2-14,-d,16,16,{1,.43,.15})
    else b.warn:Hide() end
  end
  for i=count+1,#ui.monsters do ui.monsters[i]:Hide() ui.monsters[i].caption:Hide() end
  return y+ceil(count/cols)*h
end

-- The route introduces a fight, its drops and the enemies on the approach.
-- Reuse the same ability renderer and destination links as the Trash tab.
local function hideGear(pool,n)
  for i=n+1,#pool do N.CompendiumItemActions.bind(pool[i],nil) end
  hideRest(pool,n)
end
local function routeGear(ui,preview,w,y,small)
  local p=ui.content
  local g=preview.gear
  local rows=ui.routeGear
  local function linkTo(i,label,left,width,action,tip)
    local b=control(p,ui.routeLinks,i,label,left,y,width,26,action,tip,link)
    S.font(b.label,"pgBody",small and 13 or 14)
  end
  local heading=preview.phase and "Gear from both phases" or "Gear"
  S.font(ui.gearTitle,"pgHead",small and 15 or 18)
  text(ui.gearTitle,p,heading,4,y,w-226,26,ink)
  linkTo(1,"All drops >",w-100,100,preview.drops.action,preview.drops.tip)
  if preview.phase then
    linkTo(2,"Shredder >",w-206,104,preview.phase.action,{preview.phase.name,"Open drops"})
  else hideRest(ui.routeLinks,1) end
  local cols=small and 1 or 2
  local span,pitch=floor(w/cols),small and 35 or #g>4 and 45 or 49
  y=y+29
  for i,r in ipairs(g) do
    local b=rows[i]
    if not b then
      b=button(p)
      b.bg=S.rect(b,well)
      b.bg:SetAllPoints(b)
      b.icon=b:CreateTexture(nil,"ARTWORK")
      b.name=S.text(b,"pgBody")
      b.slot=S.text(b,"line")
      b.rate=S.text(b,"pgBody")
      b.rate:SetJustifyH("RIGHT")
      N.CompendiumItemActions.target(b,b:GetScript("OnClick"))
      rows[i]=b
    end
    b.action=r.action
    N.CompendiumItemActions.bindRow(b,r)
    place(b,p,(i-1)%cols*span+3,y+floor((i-1)/cols)*pitch,span-6,pitch-4)
    local d=small and 24 or 33
    place(b.icon,b,5,(pitch-d-4)/2,d,d)
    N.WikiPage.paintIcon(b.icon,r.icon)
    local x=d+13
    local slot=r.slot
    if r.bind~="—" then slot=slot.."  ·  "..r.bind end
    local name=preview.phase and (r.source.."  ·  "..r.label) or r.label
    S.font(b.name,"pgBody",small and 13 or 14)
    S.font(b.rate,"pgBody",small and 13 or 15)
    if small then
      text(b.name,b,name,x,0,span-x-70,pitch-4,r.colour or link)
      b.slot:Hide()
    else
      text(b.name,b,r.label,x,2,span-x-70,20,r.colour or link)
      if preview.phase then slot=r.source.." · "..slot end
      text(b.slot,b,slot,x,20,span-x-12,20,dim)
    end
    text(b.rate,b,r.rate,span-68,0,54,small and pitch-4 or 24,gold)
  end
  hideGear(rows,#g)
  y=y+ceil(#g/cols)*pitch
  local note=preview.oldRates and "* Original dungeon rate. Current rates may differ." or "A dash means the rate is unknown."
  text(ui.rateNote,p,note,5,y,w-10,19,dim)
  return y+25
end
local function approach(ui,preview,w,y,small)
  local p=ui.content
  local rows=ui.nearby
  local pitch=small and 40 or 49
  local d=small and 28 or 34
  for i,m in ipairs(preview.approach) do
    local b=rows[i]
    if not b then
      b=button(p)
      b.bg=S.rect(b,well)
      b.bg:SetAllPoints(b)
      b.face=portrait(b)
      b.face:EnableMouse(false)
      b.name=S.text(b,"pgBody")
      b.rank=S.text(b,"line")
      b.attack=S.text(b,"pgBody")
      b.hit=S.text(b,"line")
      b.skill=S.text(b,"pgBody")
      b.note=S.text(b,"line")
      b.pic=b:CreateTexture(nil,"ARTWORK")
      rows[i]=b
    end
    place(b,p,3,y,w-6,pitch-1)
    if b.hover then b:GetScript("OnLeave")(b) end
    b.action,b.tip,b.row=m.preview,m.tip,m
    S.fill(b.bg,i%2==0 and {.155,.124,.097} or {.117,.093,.073})
    place(b.face,b,4,(pitch-d)/2,d,d)
    face(b.face,m.icon,d,false)
    if preview.warn and m.watch then S.fill(b.face.edge,{1,.34,.12}) end
    local x=d+12
    local left=small and 204 or floor(w*.39)
    local right=small and left+71 or left+floor(w*.23)
    local rank=m.rank.."  ·  Level "..m.level
    S.font(b.name,"pgBody",small and 13 or 15)
    S.font(b.skill,"pgBody",small and 13 or 15)
    S.font(b.note,"pgBody",small and 12 or 14)
    S.font(b.rank,"pgBody",small and 12 or 14)
    S.font(b.hit,"pgBody",small and 12 or 14)
    text(b.name,b,m.label,x,0,left-x-4,pitch/2,link)
    text(b.rank,b,rank,x,pitch/2-1,left-x-4,pitch/2,dim)
    text(b.attack,b,"Melee",left,0,right-left-4,pitch/2,ink)
    text(b.hit,b,small and m.perHit or m.perHit.." per hit",left,pitch/2-1,right-left-4,pitch/2,dim)
    local spell=m.spells[1]
    if spell then
      local size=small and 16 or 20
      place(b.pic,b,right,2,size,size)
      N.WikiPage.paintIcon(b.pic,spell.icon)
      local name=spell.spell==3605 and "Summon Golem" or spell.label
      text(b.skill,b,name,right+size+5,0,w-right-size-14,pitch/2,gold)
    else b.pic:Hide() b.skill:Hide() end
    local caution=preview.warn and m.watch or m.caution
    text(b.note,b,caution,right,spell and pitch/2-1 or 0,w-right-10,spell and pitch/2 or pitch-1,
      preview.warn and m.watch and {1,.47,.24} or dim)
    y=y+pitch
  end
  hideRest(rows,#preview.approach)
  return y
end
local function details(ui,ctx,v,w,h)
  local preview=v.preview
  local small,p=ctx.small,ui.content
  if not preview then
    ui.scroll:Hide() ui.track:Hide()
    text(ui.empty,ui.host,v.empty,ui.offset+12,ui.top+17,w-24,22,dim)
    return
  end
  ui.empty:Hide()
  place(ui.scroll,ui.host,ui.offset+9,ui.top+8,w-16,h-14)
  w,h=w-20,h-14
  local y=title(ui,preview,w,small)
  local casts=0
  local travel=preview.gear~=nil
  if travel then
    ui.loot:Hide() ui.spellTitle:Hide()
    N.CompendiumItemActions.bind(ui.featured,nil)
    control(p,ui.direct,1,"Boss details >",w-126,small and 23 or 31,125,24,preview.open,
      {preview.title,"Open boss details"},link)
    if preview.phase then
      local phase=preview.phase
      local summary=phase.name
      if phase.health then summary=summary.."  ·  "..phase.health.." HP" end
      if phase.perHit then summary=summary.."  ·  "..phase.perHit end
      text(ui.phase,p,summary,4,y,w-8,23,gold)
      y=y+25
    else ui.phase:Hide() end
    local pitch=small and 40 or #preview.spells>3 and 44 or 47
    for i,r in ipairs(preview.spells) do
      ability(ui.routeCasts,p,i,r,w,y,pitch,small)
      y=y+pitch
    end
    hideRest(ui.routeCasts,#preview.spells)
    y=routeGear(ui,preview,w,y+7,small)
  else
    hideRest(ui.direct,0)
    hideRest(ui.routeCasts,0)
    hideRest(ui.routeLinks,0)
    hideGear(ui.routeGear,0)
    ui.phase:Hide() ui.gearTitle:Hide() ui.rateNote:Hide()
    y=lootLine(ui,preview,w,y)
    if #preview.spells>0 then
      text(ui.spellTitle,p,"Spells",0,y,w,24)
      y,casts=spellList(ui,p,preview.spells,w,y+26,0,small)
    else ui.spellTitle:Hide() end
  end
  if not v.map and ui.roster and ui.roster:IsShown() and v.entrance and v.entrance.map then
    -- The only reliable location here is the exterior entrance.
    ui.outside=ui.outside or CreateFrame("Frame",nil,p)
    ui.zone=ui.zone or S.text(p,"line")
    local door=v.entrance
    local height=small and 119 or 188
    local mapWidth=min(w,height*1.5)
    place(ui.outside,p,(w-mapWidth)/2,y,mapWidth,height)
    local spec={map=door.map,x=door.x,y=door.y,label=door.zone or door.label}
    local t=N.WikiMap.thumb(ui.outside,spec) and N.WikiMap.thumbOf(ui.outside)
    if t and t.m.model and t.m.model.kind~="empty" then y=y+height+4 else ui.outside:Hide() end
    text(ui.zone,p,"Entrance · "..(spec.label or v.title).." · Floor map unavailable",0,y,w,22,dim)
    y=y+32
  elseif ui.outside then ui.outside:Hide() ui.zone:Hide() end
  local n=0
  if #preview.monsters>0 or preview.showAll then
    local label=preview.all and "Instance monsters" or "Monsters"
    if preview.approach then
      label=preview.order>=5 and "On the ship" or preview.order==0 and "In the first tunnel" or
        (small and "On the way" or "On the way to "..preview.title)
    end
    text(ui.monsterTitle,p,label,0,y,w-182,26)
    if preview.showAll then
      n=n+1
      control(p,ui.more,n,preview.approach and "All trash >" or preview.all and "Nearby" or "All monsters",w-181,y,104,23,preview.showAll,
        {"Browse monsters",preview.all and "Return to this stop" or "Show the entire instance"},link)
    end
    if preview.warning then
      n=n+1
      control(p,ui.more,n,"Warnings",w-78,y,78,23,preview.warning,{"Highlight monsters with recorded special abilities"},preview.warn and gold or dim)
    end
    y=y+29
  else ui.monsterTitle:Hide() end
  hideRest(ui.more,n)
  if preview.approach then
    for _,b in ipairs(ui.monsters) do b:Hide() b.caption:Hide() end
    y=approach(ui,preview,w,y,small)
  else
    hideRest(ui.nearby,0)
    y=monsterList(ui,v,p,w,y,small)
  end
  local picked=preview.picked
  local focus
  if picked then
    focus=y
    place(ui.picked,p,0,y,w,54)
    local b=ui.picked
    text(b.label,b,picked.label,8,0,w-121,20,gold)
    text(b.meta,b,picked.meta,8,18,w-16,17,ink)
    text(b.note,b,picked.watch or picked.note,8,34,w-16,17,dim)
    control(b,b.open,1,"Open creature",w-108,0,106,23,picked.action,picked.tip,link)
    y,casts=spellList(ui,p,picked.spells,w,y+59,casts,small)
  else ui.picked:Hide() end
  hideRest(ui.spells,casts)
  if preview.drops and preview.featured and not travel then
    control(p,ui.tail,1,"All drops",0,y,88,24,preview.drops.action,preview.drops.tip,link)
    y=y+28
  else hideRest(ui.tail,0) end
  local total=max(h,y+4)
  p:SetSize(w,total)
  local function scroll(at,persist)
    local offset=max(0,min(at,total-h))
    ui.scroll:SetVerticalScroll(offset)
    if persist then ctx.state.previewScroll=offset end
    if total>h then
      local thumbH=max(18,floor(h*h/total))
      place(ui.track,ui.host,ui.offset+w+14,ui.top+8,3,h)
      place(ui.thumb,ui.track,0,(h-thumbH)*offset/(total-h),3,thumbH)
    else ui.track:Hide() end
  end
  ui.scroll:EnableMouseWheel(true)
  ui.scroll:SetScript("OnMouseWheel",function(_,delta)
    if total>h then scroll((ui.scroll:GetVerticalScroll() or 0)-delta*48,true) end
  end)
  local at=ctx.state.previewScroll or 0
  if ctx.state.focusMonster and focus then at=max(at,min(focus,total-h)) end
  scroll(at,ctx.state.focusMonster)
  ctx.state.focusMonster=nil
end
local function init(host)
  local ui={host=host,floors={},door={},zoom={},mode={},nav={},links={},facts={},spells={},more={},monsters={},tail={},trashTab={}}
  ui.routeCasts,ui.routeGear,ui.routeLinks,ui.nearby,ui.direct={},{},{},{},{}
  ui.viewport=CreateFrame("Frame",nil,host)
  ui.clips=S.call(ui.viewport,"SetClipsChildren",true)
  host.instanceMap=CreateFrame("Frame",nil,ui.viewport)
  host.selectors,host.markers={},{}
  ui.mapBar=box(host,strip)
  ui.floorName=S.text(ui.mapBar,"line")
  ui.back=S.rect(host,panel)
  ui.strip=box(host,well)
  ui.track=box(host,line)
  ui.thumb=S.rect(ui.track,gold)
  ui.empty=S.text(host,"body")
  ui.scroll=CreateFrame("ScrollFrame",nil,host)
  local p=CreateFrame("Frame",nil,ui.scroll)
  ui.content=p
  p:SetSize(1,1)
  p:SetPoint("TOPLEFT",ui.scroll,"TOPLEFT",0,0)
  ui.scroll:SetScrollChild(p)
  ui.hero=portrait(p)
  ui.dragon=CreateFrame("Frame",nil,ui.hero)
  ui.dragon:EnableMouse(false)
  ui.title=S.text(p,"zone")
  ui.sub=S.text(p,"line")
  ui.loot=box(p,well,line)
  ui.featured=button(ui.loot)
  N.CompendiumItemActions.target(ui.featured,ui.featured:GetScript("OnClick"))
  ui.featured.pic=ui.featured:CreateTexture(nil,"ARTWORK")
  ui.featured.label=S.text(ui.featured,"line")
  ui.featured.rate=S.text(ui.featured,"small")
  ui.spellTitle=S.text(p,"name")
  ui.monsterTitle=S.text(p,"name")
  ui.phase=S.text(p,"pgBody")
  ui.gearTitle=S.text(p,"pgHead")
  ui.rateNote=S.text(p,"small")
  ui.picked=box(p,well,line)
  ui.picked.label=S.text(ui.picked,"line")
  ui.picked.meta=S.text(ui.picked,"small")
  ui.picked.note=S.text(ui.picked,"small")
  ui.picked.open={}
  return ui
end
function G.paint(host,w,h,ctx,v)
  local ui=rawget(host,"guideUI") or init(host)
  host.guideUI=ui
  ui.position=nil
  for _,r in ipairs(v.rows) do r.controls={} end
  if v.doorStop then v.doorStop.controls={} end
  ui.offset=floorMap(ui,ctx,v,w,h)
  ui.top=0
  if ui.offset==0 then
    ui.strip:Hide()
    hideRest(host.selectors,0)
    hideRest(ui.door,0)
    ui.offset=roster(ui,ctx,v,w,h)
  else
    if ui.roster then ui.roster:Hide() end
    ui.top=stepper(ui,v,w-ui.offset-10,ctx.small)
  end
  local width=w-ui.offset
  place(ui.back,host,ui.offset,0,width,h)
  if ui.position then ui.position() end
  if v.trash and v.trash.active then
    trashTable(ui,ctx,v,width,h-ui.top)
  else
    if ui.trashBrowser then ui.trashBrowser.frame:Hide() end
    details(ui,ctx,v,width,h-ui.top)
  end
end
