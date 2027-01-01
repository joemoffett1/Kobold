-- Native page renderer. The adapter owns data and history, the shell owns only
-- visible controls and scroll geometry. See notes/compendium-shell.md.
local NS = KoboldsCandleNS
local Skin = NS.Skin
local Items = NS.CompendiumItemActions
local C, call = Skin.C, Skin.call
local Shell = {}
NS.CompendiumShell = Shell
local Page = {}
Page.__index = Page
local floor, max, min = math.floor, math.max, math.min
-- design-system/ds-tokens.css. Gold identifies a choice, ivory its text.
local selectedInk, paper, dim = C.wkTitle, {.914,.871,.765}, {.64,.588,.475}
local ground, base, zebra = {.077,.063,.054}, {.044,.035,.031}, {.073,.063,.056}
local strip, picked = {.115,.091,.073}, {.211,.159,.094}
local blue,green = {.353,.66,1}, {.345,.784,.416}
local gold=C.wkGold
local crests = {
  H={name="Horde",icon="Interface\\Icons\\pvpcurrency-honor-horde"},
  A={name="Alliance",icon="Interface\\Icons\\pvpcurrency-honor-alliance"}
}
-- With both flags lit the clicked one turns off. A sole flag cannot turn itself off.
function Shell.sides(selected,change)
  local function action(side)
    return function()
      if selected~="A" and selected~="H" then return change(side=="A" and "H" or "A") end
      return change(selected==side and side or "both")
    end
  end
  return {selected=selected,H=action("H"),A=action("A")}
end
local function frame(kind, parent)
  if type(CreateFrame)=="function" then
    local ok,f=pcall(CreateFrame,kind,nil,parent)
    if ok then return f end
  end
end
local function place(f,parent,x,y,w,h)
  call(f,"ClearAllPoints")
  call(f,"SetPoint","TOPLEFT",parent,"TOPLEFT",x,-y)
  call(f,"SetSize",max(1,w),max(1,h))
  call(f,"Show")
end
local function text(fs,parent,value,x,y,w,h,colour)
  if w<=0 then call(fs,"Hide") return end
  place(fs,parent,x,y,w,h)
  Skin.ink(fs,colour or paper)
  call(fs,"SetText",tostring(value or ""))
end
-- Use the same client portal atlases as the map pins. A texture may have
-- held a cropped item, a tinted portal or a creature portrait last frame.
local function paintInstanceIcon(tex,spec)
  if type(spec)~="table" or not spec.instanceKind then return false end
  local t=NS.WikiPage.icon(spec)
  if not (t and t.atlas) then call(tex,"Hide") return false end
  local ok,accepted=call(tex,"SetAtlas",t.atlas)
  if not ok or accepted==false then call(tex,"Hide") return false end
  if spec.instanceKind=="raid" then call(tex,"SetVertexColor",1,.75,.48)
  else call(tex,"SetVertexColor",1,1,1) end
  call(tex,"Show")
  return true
end
if NS.WikiPlace then NS.WikiPlace.paintInstanceIcon=paintInstanceIcon end
local function icon(tex,parent,spec,x,y,size)
  if type(spec)=="table" and spec.instanceKind then
    if not paintInstanceIcon(tex,spec) then return 0 end
    place(tex,parent,x,y,size,size)
    return size+7
  end
  if type(spec)=="table" and spec.encounterArt and NS.CompendiumEncounterArt then
    NS.CompendiumEncounterArt.paint(tex,spec)
    place(tex,parent,x,y,size,size)
    return size+7
  end
  local t=spec and NS.WikiPage.icon(spec)
  if t and (t.file or t.atlas) then
    call(tex,"SetVertexColor",1,1,1)
    if t.file then call(tex,"SetTexture",t.file) call(tex,"SetTexCoord",.07,.93,.07,.93)
    else call(tex,"SetAtlas",t.atlas) end
    place(tex,parent,x,y,size,size)
    return size+7
  end
  call(tex,"Hide")
  return 0
end
local function picture(parent)
  local _,tex=call(parent,"CreateTexture",nil,"ARTWORK")
  call(tex,"Hide")
  return tex
end
local function panel(parent,colour,gilded)
  local f=frame("Frame",parent)
  local bg=Skin.rect(f,colour)
  call(bg,"SetAllPoints",f)
  local edge=Skin.edge(f,gilded and C.edge or C.line)
  if gilded then
    local light={.66,.57,.37}
    Skin.fill(edge.top,light)
    for _,top in ipairs({true,false}) do
      for _,left in ipairs({true,false}) do
        local corner=(top and "TOP" or "BOTTOM")..(left and "LEFT" or "RIGHT")
        local function mark(x,y,w,h)
          local t=Skin.rect(f,top and light or C.edge,"BORDER",1)
          call(t,"SetPoint",corner,f,corner,left and x or -x,top and -y or y)
          call(t,"SetSize",w,h)
        end
        mark(4,2,7,1)
        mark(2,4,1,7)
        mark(4,4,2,2)
      end
    end
  end
  return f,edge
end
local function clearLinks(c)
  if not c.links then return end
  for _,link in pairs(c.links) do
    link.target,link.title=nil,nil
    Items.bind(link.button,nil)
    call(link.button,"Hide")
  end
end
local function release(c)
  clearLinks(c)
  if c.hover then c.closeTip() end
  Items.bind(c.button,nil)
  c.action,c.tip,c.spell,c.item,c.preview=nil,nil,nil,nil,nil
  c.itemNote,c.onHover=nil,nil
  call(c.button,"Hide")
end
local function hideRest(pool,n)
  for i=n+1,#pool do release(pool[i]) end
end
local function control(page,parent,pool,index)
  local c=pool[index]
  if c then return c end
  local b=frame("Button",parent)
  local role=pool==page.rows and "pgBody" or "line"
  c={button=b,acceptsRight=false,bg=Skin.rect(b,base),label=Skin.text(b,role),pic=picture(b),
     bar=Skin.rect(b,green,"ARTWORK"),cells={}}
  pool[index]=c
  call(c.bar,"Hide")
  call(c.bg,"SetAllPoints",b)
  local hl=Skin.rect(b,{1,1,1},"HIGHLIGHT",0,.06)
  c.highlight=hl
  call(hl,"SetAllPoints",b)
  local function shade(pressed)
    Skin.fill(hl,pressed and {0,0,0} or {1,1,1},pressed and .15 or .06)
  end
  call(b,"SetScript","OnMouseDown",function() if c.action then shade(true) end end)
  call(b,"SetScript","OnMouseUp",function() shade(false) end)
  local function closeTip()
    if c.hover and c.onHover then c.onHover(false) end
    c.hover=nil
    shade(false)
    if c.spellTip then call(c.spellTip,"Hide") c.spellTip=nil
    elseif not Items.leave(b) then Skin.tipHide() end
  end
  c.closeTip=closeTip
  Items.wire(b,function(_,mouse)
    closeTip()
    local action=c.action
    if mouse=="RightButton" then action=c.preview end
    if action then
      if pool==page.rows and page.model then page:Remember(page.view.first+index-1) end
      page.activate(action)
    end
  end)
  call(b,"SetScript","OnEnter",function()
    c.hover=true
    if c.onHover then c.onHover(true) end
    if c.item and Items.enter(b) then return end
    local tip=rawget(_G,"GameTooltip")
    if c.spell and tip and type(tip.SetSpellByID)=="function" and call(tip,"SetOwner",b,"ANCHOR_RIGHT") then
      local ok,result=call(tip,"SetSpellByID",c.spell)
      if ok and result~=false then
        c.spellTip=tip
        if c.itemNote then call(tip,"AddLine",c.itemNote,selectedInk[1],selectedInk[2],selectedInk[3],true) end
        if c.preview then
          local last=type(c.tip)=="table" and c.tip[#c.tip]
          local hint=type(last)=="string" and last:find("^Right%-click") and last or "Right-click to preview"
          call(tip,"AddLine",hint,selectedInk[1],selectedInk[2],selectedInk[3])
        end
        call(tip,"Show")
        return
      end
    end
    if c.tip then Skin.tipShow(b,type(c.tip)=="table" and c.tip or {c.tip}) end
  end)
  call(b,"SetScript","OnLeave",closeTip)
  call(b,"SetScript","OnHide",function() if c.hover then closeTip() end end)
  return c
end
local function drawButton(c,parent,x,y,w,h,info,colour)
  local item=Items.id(info)
  if c.hover and not (item and c.item) then c.closeTip() end
  place(c.button,parent,x,y,w,h)
  Skin.fill(c.bg,colour)
  c.action,c.tip=info.action,info.tip or info.label
  c.onHover=info.onHover
  if c.acceptsRight~=(info.preview~=nil) then
    c.acceptsRight=info.preview~=nil
    if info.preview then call(c.button,"RegisterForClicks","LeftButtonUp","RightButtonUp")
    else call(c.button,"RegisterForClicks","LeftButtonUp") end
  end
  c.preview=info.preview
  call(c.highlight,(c.action or c.preview) and "Show" or "Hide")
  c.spell=tonumber(info.spell)
  c.item=item
  c.itemNote=info.itemNote
  local hint
  if item and c.preview then
    local last=type(c.tip)=="table" and c.tip[#c.tip]
    hint=type(last)=="string" and last:find("^Right%-click") and last or "Right-click to preview"
  end
  Items.bindRow(c.button,info,hint)
end
function Shell.drawSides(page,parent,pool,sides,rhs,y,size)
  if sides then
    for _,side in ipairs({"A","H"}) do
      local c=control(page,parent,pool,side)
      local crest=crests[side]
      local both=sides.selected~="A" and sides.selected~="H"
      local active=both or sides.selected==side
      local tip=both and "Hide "..crest.name or active and crest.name.." only" or "Also show "..crest.name
      if sides.exclusive then tip=crest.name end
      rhs=rhs-size-4
      drawButton(c,parent,rhs,y,size,size,{tip=tip,action=sides[side]},active and gold or C.line)
      icon(c.pic,c.button,crest.icon,2,2,size-4)
      call(c.pic,"SetDesaturated",not active)
      call(c.pic,"SetAlpha",active and 1 or .42)
    end
  else
    for _,c in pairs(pool) do release(c) end
  end
  return rhs
end
-- Each custom area keeps its own children. The adapter supplies a stable key
-- when the draw callback closes over a different result set on each paint.
local function region(self,area,key,x,y,w,h)
  local hosts=self.regions[area]
  local last=self.activeRegions[area]
  if last and last~=key then call(hosts[last],"Hide") end
  self.activeRegions[area]=key
  if not key then return end
  local host=hosts[key] or frame("Frame",self.frame)
  hosts[key]=host
  place(host,self.frame,x,y,w,h)
  return host
end
local function filterBox(self,parent,x,y,w,h)
  local f=self.model.filter
  place(self.search,parent,x,y,w,h)
  local current=select(2,call(self.edit,"GetText"))
  if current~=(f.value or "") then
    self.muting=true
    call(self.edit,"SetText",f.value or "")
    self.muting=false
  end
  text(self.hint,self.search,(f.value or "")=="" and f.placeholder or "",8,1,w-16,h-2,dim)
end
-- A compact directory can reserve its first row for destinations by
-- specifying a number of tabs. Utility actions then follow the search.
local function tabRows(self,y,inline,compact)
  local m,w,p=self.model,self.w,self.frame
  local tabs=m.barTabs or m.tabs or {}
  local split=tonumber(compact)
  local limit,tx=w-8,8
  if compact then
    limit=Shell.drawSides(self,p,self.inlineCrests,m.sides,limit,y+1,23)
    if split and m.subtitle then
      local sw=min(280,floor(w*.34))
      self.inlineSub=self.inlineSub or Skin.text(p,"line")
      call(self.inlineSub,"SetJustifyH","RIGHT")
      text(self.inlineSub,p,m.subtitle,limit-sw-8,y,sw,24,dim)
      limit=limit-sw-12
    end
  end
  local searchWidth=inline and m.filter and min(220,floor(w*.22)) or 0
  if #tabs>0 or searchWidth>0 or compact then
    if not split and searchWidth>0 then
      limit=limit-searchWidth
      filterBox(self,p,limit,y+1,searchWidth,23)
    end
    for i,t in ipairs(tabs) do
      if split and i==split+1 then
        tx,y,limit=8,y+28,w-8
        if searchWidth>0 then
          filterBox(self,p,tx,y+1,searchWidth,23)
          tx=tx+searchWidth+6
        end
      end
      local c=control(self,p,self.tabs,i)
      call(c.label,"SetWidth",0)
      call(c.label,"SetText",t.label)
      local cw=0
      if t.count~=nil then
        c.count=c.count or Skin.text(c.button,"small")
        call(c.count,"SetWidth",0)
        call(c.count,"SetText",tostring(t.count))
        cw=math.ceil(Skin.textWidth(c.count,"small"))+4
      else call(c.count,"Hide") end
      local tw=min(w-16,max(42,math.ceil(Skin.textWidth(c.label,"line"))+cw+18))
      if tx+tw>limit then tx=8 y=y+27 limit=w-8 end
      local tool=split and i>split
      drawButton(c,p,tx,y,tw,25,t,tool and strip or ground)
      text(c.label,c.button,t.label,7,0,tw-14-cw,24,t.active and selectedInk or tool and paper or dim)
      if cw>0 then text(c.count,c.button,t.count,tw-cw-6,0,cw,24,dim) end
      call(c.label,"SetJustifyH","CENTER")
      if t.active then Skin.fill(c.bar,gold) place(c.bar,c.button,6,23,tw-12,2) else call(c.bar,"Hide") end
      tx=tx+tw+4
    end
    if split and #tabs<=split and searchWidth>0 then
      y=y+28
      filterBox(self,p,8,y+1,searchWidth,23)
    end
    y=y+30
  end
  hideRest(self.tabs,#tabs)
  return y
end
local function itemHeading(self,parent,key,info,x,y,w,h)
  local b=self[key]
  if not (info and info.item) then
    if b then b.itemAction=nil Items.bind(b,nil) call(b,"Hide") end
    return
  end
  if not b then
    b=frame("Button",parent)
    self[key]=b
    Items.target(b,function(me,mouse)
      if mouse=="LeftButton" and rawget(me,"itemAction") then self.activate(me.itemAction) end
    end)
  end
  b.itemAction=info.itemAction
  Items.bind(b,info.item,info.title,info.itemVariant,info.itemNote)
  place(b,parent,x,y,w,h)
end
local function toolbar(self)
  local m,w,p=self.model,self.w,self.frame
  local host=region(self,"toolbar",m.toolbar and (m.toolbarKey or m.toolbar),8,0,w-16,1)
  local header=m.customHeader and not (m.ownHeader or m.toolbar) and (m.customHeaderKey or m.customHeader)
  local h=header and (m.headerHeight or 55) or 50
  local banner=region(self,"header",header,8,6,w-16,h)
  local compact=not (m.ownHeader or m.toolbar or banner) and m.compactHeader
  if compact or banner or m.ownHeader or m.toolbar then itemHeading(self,self.head,"headItem") end
  call(self.inlineSub,"Hide")
  if not compact then Shell.drawSides(self,p,self.inlineCrests,nil,0) end
  if not m.filter or m.ownHeader or m.toolbar then
    call(self.edit,"ClearFocus")
    call(self.search,"Hide")
  end
  if m.ownHeader or m.toolbar then
    call(self.head,"Hide")
    hideRest(self.tabs,0)
    hideRest(self.icons,0)
    Shell.drawSides(self,self.head,self.crests,nil,0)
    if m.toolbar then
      local height=max(1,m.toolbar(host,w-16,self) or 1)
      call(host,"SetHeight",height)
      return height
    end
    return 10
  end
  if banner or compact then
    call(self.head,"Hide")
    Shell.drawSides(self,self.head,self.crests,nil,0)
    if banner then m.customHeader(banner,0,0,w-16,h) end
  else
    place(self.head,p,8,6,w-16,h)
    local x=13+icon(self.pic,self.head,m.icon,13,7,h-14)
    local rhs=Shell.drawSides(self,self.head,self.crests,m.sides,w-29,11,28)
    if m.filter then
      local fw=min(310,floor(w*.30))
      rhs=rhs-fw-10
      filterBox(self,self.head,rhs,11,fw,28)
    end
    text(self.title,self.head,m.title,x,0,rhs-x-8,m.subtitle and 29 or 50,selectedInk)
    text(self.sub,self.head,m.subtitle,x,26,rhs-x-8,20,dim)
    itemHeading(self,self.head,"headItem",m,10,3,rhs-18,h-6)
  end
  local y=tabRows(self,compact and 6 or h+11,banner or compact,compact)
  local icons=m.iconBar or {}
  if #icons>0 then
    local step=floor((w-16)/#icons)
    local size=min(32,step-2)
    for i,t in ipairs(icons) do
      local c=control(self,p,self.icons,i)
      local x=8+floor((i-.5)*step-size/2)
      drawButton(c,p,x,y,size,size,t,t.active and C.gold or C.line)
      icon(c.pic,c.button,t.icon,2,2,size-4)
      call(c.pic,"SetAlpha",t.active and 1 or .78)
    end
    y=y+36
  end
  hideRest(self.icons,#icons)
  return y
end
-- The roomy gear rows use the same letter face at a larger size. Restore
-- default roles when another directory inherits the same pooled controls.
local function rowFont(c,size,baseRole)
  if c.size~=size then
    Skin.font(c.label,baseRole,size)
    c.size=size
  end
end
local function fitGear(fs,value,width)
  if type(value)=="string" and #value*11>width and width>0 and NS.Panel then
    NS.Panel.fitText(fs,value,width-1)
  end
end
local function cell(c,i,value,x,w,h,colour,size)
  local fs=c.cells[i] or Skin.text(c.button,"line")
  c.cells[i]=fs
  if size or c.sizes then
    c.sizes=c.sizes or {}
    if c.sizes[i]~=size then Skin.font(fs,"line",size) c.sizes[i]=size end
  end
  text(fs,c.button,value,x+5,0,w-10,h,colour or dim)
end
-- A row can navigate to the quest while individual contacts open their own pages.
-- Only allocate hit regions for visible links and reuse them across scrolls.
local function cellLink(page,c,i,j,value,target,x,width,height)
  c.links=c.links or {}
  local link=c.links[j]
  if not link then
    local b=frame("Button",c.button)
    link={button=b}
    c.links[j]=link
    call(Skin.rect(b,{1,1,1},"HIGHLIGHT",0,.09),"SetAllPoints",b)
    call(b,"SetScript","OnEnter",function() if not Items.enter(b) then Skin.tipShow(b,{link.title}) end end)
    call(b,"SetScript","OnLeave",function() if not Items.leave(b) then Skin.tipHide() end end)
    call(b,"SetScript","OnHide",function() Items.leave(b) end)
    Items.wire(b,function()
      Skin.tipHide()
      if link.target then
        page:Remember(page.view.first+i-1)
        page.activate(link.target)
      end
    end)
  end
  link.target,link.title=target,value
  Items.bindRow(link.button,{label=value,action=target})
  place(link.button,c.button,x,0,width,height)
end
local function widths(columns,w)
  local total=0
  for _,v in ipairs(columns) do total=total+max(0.1,tonumber(v.width) or 1) end
  local a={}
  for i,v in ipairs(columns) do a[i]=floor(w*max(.1,tonumber(v.width) or 1)/total) end
  return a
end
-- The visit owns only scalar identifiers. Repaint may build entirely new rows
-- and closures, including after a brief empty result while data is loading.
local function rowKey(row)
  if not row then return end
  if row.key then return tostring(row.key) end
  local a=row.action
  if type(a)=="table" then
    return table.concat({tostring(a.kind or a[1]),tostring(a.id or a[2]),
      tostring(a.variant or a[3]),tostring(a.tab)},"/")
  end
  return tostring(row.id or row.spell or row.label)
end
function Page:Remember(at)
  self.cursor=at
  local state=self.model.navigationState
  if state then
    state.shellCursor,state.shellTarget=at,rowKey((self.model.rows or {})[at])
    state.shellQuery=self.query
  end
end
local function list(self)
  local m,v=self.model,self.view
  local rows=m.rows or {}
  local count=#rows
  local w,h=self.listW-9,self.listH
  local cols=m.columns or {}
  local y=#cols>0 and 25 or 2
  local rh=max(19,tonumber(m.rowHeight) or (self.h<700 and 25 or 29))
  local visible=max(0,floor((h-y-2)/rh))
  local state=m.navigationState
  local old=state and state.shellHeight or self.rowHeight
  local resized=old and old~=rh and count>0
  if resized then self.offset=floor(self.offset/old)*rh end
  local top=max(0,min(floor(self.offset/rh),count-visible))
  local prior=top
  if self.cursor and visible>0 then
    top=max(self.cursor-visible,min(top,self.cursor-1))
  end
  v.first,v.visible,v.scroll,v.maxScroll=top+1,min(count,visible),top*rh,max(0,count-visible)*rh
  self.offset=v.scroll
  self.rowHeight=rh
  -- A cold Back can briefly paint another section (for example Locations
  -- before Drops). Its row height and offset do not describe the saved list.
  local restoring=state and state.shellTarget and not self.cursor
    and NS.Wiki and NS.Wiki.work and NS.Wiki.work()
  if not restoring then
    if count>0 and state then state.shellHeight=rh end
    if (resized or prior~=top) and m.onScroll then m.onScroll(v.scroll) end
  end
  local cw=widths(cols,w)
  local roomy=m.gearTable and self.w>=1220
  local labels=roomy and 14 or nil
  local x=1
  for i,col in ipairs(cols) do
    local c=control(self,self.list,self.headers,i)
    rowFont(c,labels,"line")
    drawButton(c,self.list,x,1,cw[i],23,col,m.gearTable and {.165,.124,.087} or strip)
    local left=x==1 and 9 or 5
    text(c.label,c.button,col.label,left,0,cw[i]-left-(col.active and 15 or 5),23,col.active and selectedInk or m.gearTable and {.87,.77,.60} or dim)
    call(c.label,"SetJustifyH",col.numeric and "RIGHT" or "LEFT")
    if col.active then
      Skin.fill(c.bar,gold)
      place(c.bar,c.button,4,21,cw[i]-8,2)
      -- Expressway has no arrow glyphs. Four one-pixel lines form a caret.
      c.arrow=c.arrow or {}
      for n=1,4 do
        local line=c.arrow[n] or Skin.rect(c.button,gold,"ARTWORK")
        c.arrow[n]=line
        place(line,c.button,cw[i]-8-n,col.desc and 13-n or 8+n,2*n-1,1)
      end
    else
      call(c.bar,"Hide")
      if c.arrow then for _,line in ipairs(c.arrow) do call(line,"Hide") end end
    end
    x=x+cw[i]
  end
  hideRest(self.headers,#cols)
  if count==0 then text(self.empty,self.list,m.empty or "No results",12,y,w-24,36,dim)
  else call(self.empty,"Hide") end
  for i=1,v.visible do
    local at=top+i
    local r=rows[at]
    local c=control(self,self.list,self.rows,i)
    rowFont(c,roomy and 15 or nil,"pgBody")
    local selected=at==self.cursor or (not self.cursor and r.selected)
    drawButton(c,self.list,1,y+(i-1)*rh,w,rh-1,r,selected and picked or (at%2==0 and zebra or base))
    if selected then
      c.marker=c.marker or Skin.rect(c.button,gold,"ARTWORK")
      place(c.marker,c.button,0,0,2,rh-1)
    else call(c.marker,"Hide") end
    local start=8+icon(c.pic,c.button,r.icon,7,2,rh-5)
    local cells=r.cells or {}
    local first=#cells==0 and w or cw[1] or floor(w*.47)
    local sub=r.sub and rh>=36
    local lh=sub and floor(rh/2) or rh-1
    text(c.label,c.button,r.label,start,0,first-start-5,lh,r.colour or (selected and selectedInk or paper))
    if m.gearTable then fitGear(c.label,r.label,first-start-5) end
    if sub then
      c.sub=c.sub or Skin.text(c.button,"line")
      text(c.sub,c.button,r.sub,start,lh-1,first-start-5,rh-lh-1,dim)
    else call(c.sub,"Hide") end
    clearLinks(c)
    call(c.cellIcon,"Hide")
    local cx=first
    for j,s in ipairs(cells) do
      local width=cw[j+1] or floor((w-first)/#cells)
      if cx<w then
        local link=r.cellActions and r.cellActions[j]
        local pic=r.cellIcons and r.cellIcons[j]
        local pad=0
        if pic and width>=104 then
          c.cellIcon=c.cellIcon or picture(c.button)
          pad=icon(c.cellIcon,c.button,pic,cx+4,floor((rh-18)/2),18)
        end
        local ink=link and blue or r.cellColours and r.cellColours[j]
        if not ink and m.gearTable and s~="-" then ink=paper end
        if m.gearTable and not roomy and cols[j+1] and cols[j+1].key=="source" then
          s=s:gsub(" %(part (%d+) of (%d+)%)$", " (%1/%2)")
        end
        local available=min(width,w-cx)-pad
        cell(c,j,s,cx+pad,available,rh-1,ink,labels)
        if m.gearTable then fitGear(c.cells[j],s,available-10) end
        call(c.cells[j],"SetJustifyH",cols[j+1] and cols[j+1].numeric and "RIGHT" or "LEFT")
        if link then cellLink(self,c,i,j,s,link,cx,min(width,w-cx),rh-1) end
      else call(c.cells[j],"Hide") end
      cx=cx+width
    end
    for j=#cells+1,#c.cells do call(c.cells[j],"Hide") end
    local ratio=tonumber(r.progress)
    if ratio and ratio>0 then
      place(c.bar,c.button,start,rh-4,floor(max(1,first-start-6)*min(1,ratio)),3)
    else call(c.bar,"Hide") end
  end
  hideRest(self.rows,v.visible)
  if v.maxScroll>0 then
    local grip=max(18,floor((h-y-2)*visible/count))
    self.gripRange=max(1,h-y-grip-2)
    place(self.grip,self.list,w+1,y+floor(self.gripRange*v.scroll/v.maxScroll),7,grip)
  else call(self.grip,"Hide") end
end
-- Scrolling the facts below a map should leave its interactive pins and
-- current hover intact. Only a full draw changes the artwork or bindings.
local function detailHeader(self,d,w,h)
  local p=self.preview
  local y,mapLimit=45
  call(self.dSubtitle,"Hide")
  local inset=d.close and 38 or 0
  local top=d.compare and w>395 and h>435 and 34 or 0
  if top>0 then
    self.dCaption=self.dCaption or Skin.text(p,"name")
    text(self.dCaption,p,"Compare gear",12,2,w-inset-18,31,selectedInk)
    y=y+top
  else call(self.dCaption,"Hide") end
  itemHeading(self,p,"detailItem",not d.header and d or nil,7,top+3,w-16-inset,39)
  if d.close then
    self.detailButtons=self.detailButtons or {}
    local c=control(self,p,self.detailButtons,1)
    drawButton(c,p,w-37,6,30,30,{label="Close",action=d.close},base)
    text(c.label,c.button,"X",0,0,30,30,gold)
    call(c.label,"SetJustifyH","CENTER")
  elseif self.detailButtons then hideRest(self.detailButtons,0) end
  if d.header then
    -- Keep the shell's thumbnail, pin cleanup and second scroll area when
    -- the selected record has a richer heading, e.g. an instance quest.
    call(self.dIcon,"Hide")
    call(self.dTitle,"Hide")
    self.dHeaders=self.dHeaders or {}
    local host=self.dHeaders[d.header] or frame("Frame",p)
    if host~=self.dHeader then call(self.dHeader,"Hide") end
    self.dHeaders[d.header],self.dHeader=host,host
    place(host,p,0,0,w,1)
    y,mapLimit=d.header(host,w,h,d)
    call(host,"SetHeight",y)
  else
    call(self.dHeader,"Hide")
    local left=12+icon(self.dIcon,p,d.icon,11,top+7,31)
    local subtitle=d.compare and d.subtitle
    text(self.dTitle,p,d.title,left,top+1,w-left-9-(top==0 and inset or 0),subtitle and 24 or 42,d.colour or selectedInk)
    if subtitle then
      self.dSubtitle=self.dSubtitle or Skin.text(p,"line")
      text(self.dSubtitle,p,subtitle,left,top+25,w-left-9,17,dim)
    end
  end
  if d.cast and NS.CompendiumArt and NS.CompendiumArt.preview then
    self.cast=self.cast or NS.CompendiumArt.preview(p)
    if self.cast then
      local ch=floor((w-16)/2.44)
      place(self.cast,p,8,y,w-16,ch)
      y=y+ch+6
    end
  else call(self.cast,"Hide") end
  if d.map and NS.WikiMap and NS.WikiMap.thumb then
    self.thumb=self.thumb or frame("Frame",p)
    local mh=min(mapLimit or floor((w-16)*.60),max(0,h-y-55))
    place(self.thumb,p,8,y,w-16,mh)
    if mh>0 and NS.WikiMap.thumb(self.thumb,d.map) then
      y=y+mh+6
      if d.bindMap then self.unbindMap=d.bindMap(self.thumb) end
    else call(self.thumb,"Hide") end
  else call(self.thumb,"Hide") end
  self.detailStart=y
end
local function detail(self,d,w,h)
  local p,y=self.preview,self.detailStart
  local lines=d.afterHeader or d.lines or {}
  local rh=d.rowHeight or 24
  local n=max(0,floor((h-y-4)/rh))
  local top=max(0,min(self.dOffset,#lines-n))
  self.dOffset=top
  if n>0 and #lines>n then
    local grip=max(14,floor(n*n*rh/#lines))
    local above=floor(top*(n*rh-grip)/(#lines-n))
    self.dRange,self.dMax=n*rh-grip,#lines-n
    place(self.dGrip,p,w-8,y+above,7,grip)
    w=w-8
  else call(self.dGrip,"Hide") end
  local state=self.model.navigationState
  if state then
    state.shellDetail=d.key or d.title or ""
    state.shellDetailTop=top
  end
  for i=1,min(n,#lines) do
    local info=lines[top+i]
    if type(info)~="table" then info={label=tostring(info)} end
    local c=control(self,p,self.lines,i)
    local size=d.compare and w>396 and 14 or nil
    rowFont(c,size,"line")
    drawButton(c,p,2,y+(i-1)*rh,w-4,rh-1,info,info.section and strip or i%2==1 and base or zebra)
    local start=7+icon(c.pic,c.button,info.icon,5,2,rh-5)
    local values=d.compare and info.cells
    local split=values and floor(w*.41) or info.value and floor(w*.54) or w-3
    if info.section then
      c.heading=c.heading or Skin.text(c.button,"pgBody")
      call(c.label,"Hide")
      text(c.heading,c.button,info.label,start,0,split-start-5,rh-1,gold)
    else
      call(c.heading,"Hide")
      text(c.label,c.button,info.label,start,0,split-start-5,rh-1,info.colour or (info.action and blue or paper))
    end
    local ink=info.delta and info.delta~=0 and (info.delta>0 and {.35,.9,.45} or {1,.4,.32}) or selectedInk
    if values then
      local span=floor((w-split-6)/3)
      for j=1,3 do
        cell(c,j,values[j],split+(j-1)*span,span,rh-1,info.section and gold or j==3 and ink or paper,size)
        call(c.cells[j],"SetJustifyH","RIGHT")
      end
    elseif info.value then
      cell(c,1,info.value,split,w-split-5,rh-1,ink,size)
      call(c.cells[1],"SetJustifyH","LEFT")
      if not info.tip then c.tip={tostring(info.label or ""), tostring(info.value)} end
    end
    for j=values and 4 or info.value and 2 or 1,#c.cells do call(c.cells[j],"Hide") end
  end
  hideRest(self.lines,min(n,#lines))
end
local function draw(self)
  if not self.model or not self.w then return end
  if self.unbindMap then self.unbindMap() self.unbindMap=nil end
  local m,p=self.model,self.frame
  local y=toolbar(self)
  -- A responsive toolbar can supply a drawer only once it knows the width.
  local d,state=m.detail,m.navigationState
  if d and d.compare and state then
    self.dOffset=state.shellDetail==(d.key or d.title or "") and state.shellDetailTop or 0
  end
  local w,h=self.w-16,self.h-y-7
  local bh=max(0,tonumber(m.bandHeight) or 0)
  local band=region(self,"band",m.band and (m.bandKey or m.band),8,y,w,bh)
  if band then m.band(band,w,bh) y=y+bh h=h-bh end
  local sx=8
  local side=m.sidePanel
  local sw=side and floor(w*min(.8,max(.2,side.fraction or .44))) or 0
  local sideHost=region(self,"sidePanel",side and (side.key or side.draw),sx,y,sw,h)
  if sideHost then
    side.draw(sideHost,sw,h)
    sx=sx+sw+7
    w=w-sw-7
  end
  if m.detail and not side and (not m.custom or m.customDetail) then
    local dw=floor(w*min(.8,max(.2,m.detailWidth or .35)))
    self.detailW,self.detailH=dw,h
    place(self.preview,p,m.detailLeft and sx or sx+w-dw,y,dw,h)
    detailHeader(self,m.detail,dw,h)
    detail(self,m.detail,dw,h)
    if m.detailLeft then sx=sx+dw+7 end
    w=w-dw-7
  else
    self.detailW=nil
    if self.detailButtons then hideRest(self.detailButtons,0) end
    itemHeading(self,self.preview,"detailItem")
    call(self.dHeader,"Hide")
    hideRest(self.lines,0)
    call(self.preview,"Hide")
  end
  local key=m.custom and (m.customKey or m.custom)
  if self.customKey and self.customKey~=key then call(self.bodies[self.customKey],"Hide") end
  self.customKey=key
  if m.custom then
    self.view.first,self.view.visible,self.view.scroll,self.view.maxScroll=1,0,0,0
    hideRest(self.rows,0)
    hideRest(self.headers,0)
    call(self.list,"Hide")
    local host=self.bodies[key] or frame("Frame",p)
    self.bodies[key]=host
    place(host,p,sx,y,w,h)
    m.custom(host,w,h)
    return
  end
  place(self.list,p,sx,y,w,h)
  self.listW,self.listH=w,h
  list(self)
end
function Page:Show(model)
  local rows,state=model.rows or {},model.navigationState
  if self.model and self.model.navigationState~=state then
    -- A pooled editor must not keep the keyboard on the next visit.
    if NS.Window and NS.Window.popupClose then NS.Window.popupClose("new page") end
    call(self.edit,"ClearFocus")
  end
  local query=model.cursorKey or (model.filter and model.filter.value) or ""
  local cursor
  if state and state.shellQuery==query and state.shellCursor then
    cursor=state.shellCursor
    if rowKey(rows[cursor])~=state.shellTarget then
      cursor=nil
      for i,r in ipairs(rows) do
        if rowKey(r)==state.shellTarget then cursor=i break end
      end
      -- A live update can remove the selected quest or item. Keep the
      -- nearest result, retaining the original ID while jobs are pending.
      if model.keepNearest and not cursor and #rows>0 and not model.custom and not model.menu
          and not (NS.Wiki and NS.Wiki.work and NS.Wiki.work()) then
        local near=min(#rows,state.shellCursor)
        if rows[near] and rows[near].action then
          cursor=near
          state.shellCursor,state.shellTarget=near,rowKey(rows[near])
        end
      end
    end
  elseif not state and self.model and model.cursorKey and model.cursorKey==self.model.cursorKey then
    cursor=self.cursor and min(#rows,self.cursor)
  end
  self.query=query
  self.model=model
  self.cursor=not model.custom and cursor and rows[cursor] and cursor or nil
  self.offset=tonumber(model.scroll) or 0
  local d=model.detail
  self.dOffset=d and state and state.shellDetail==(d.key or d.title or "") and state.shellDetailTop or 0
  self.rowHeight=nil
  call(self.frame,"Show")
  draw(self)
end
function Page:Hide()
  if self.unbindMap then self.unbindMap() self.unbindMap=nil end
  itemHeading(self,self.head,"headItem")
  itemHeading(self,self.preview,"detailItem")
  call(self.dHeader,"Hide")
  call(self.edit,"ClearFocus")
  if self.customKey then call(self.bodies[self.customKey],"Hide") end
  for area,key in pairs(self.activeRegions) do call(self.regions[area][key],"Hide") end
  call(self.frame,"Hide")
  if self.detailButtons then hideRest(self.detailButtons,0) end
  for _,pool in ipairs({self.rows,self.lines,self.headers,self.tabs,self.crests,self.inlineCrests,self.icons}) do
    for _,c in pairs(pool) do release(c) end
  end
  self.model=nil
end
function Page:Layout(w,h,defer)
  self.w,self.h=w,h
  if not defer then draw(self) end
end
function Page:ScrollTo(pixel,keepCursor)
  if not self.model or self.model.custom or not self.listW then return end
  if not keepCursor then self:Remember(nil) end
  self.offset=pixel
  list(self)
  if self.model.onScroll then self.model.onScroll(self.view.scroll) end
end
function Page:Scroll(delta) self:ScrollTo(self.offset+delta) end

local function actionable(rows,at,step)
  while rows[at] do
    if rows[at].action then return at end
    at=at+step
  end
end

local function keyboardStart(page,rows)
  if page.cursor then return page.cursor end
  local v=page.view
  for i=v.first,v.first+v.visible-1 do
    if rows[i] and rows[i].selected and rows[i].action then return i end
  end
  return v.first
end

-- The only OnUpdate runs during a thumb drag. Work in native UI coordinates
-- and only recycle visible rows when the drag crosses a complete row.
local function scrollThumb(parent,offset,move)
  local b=frame("Button",parent)
  local fill=Skin.rect(b,C.wkLine,"ARTWORK")
  call(fill,"SetPoint","TOPLEFT",b,"TOPLEFT",1,0)
  call(fill,"SetPoint","BOTTOMRIGHT",b,"BOTTOMRIGHT",-1,0)
  local function stop()
    call(b,"SetScript","OnUpdate",nil)
    Skin.fill(fill,C.wkLine)
  end
  call(b,"SetScript","OnEnter",function() Skin.fill(fill,gold) end)
  call(b,"SetScript","OnLeave",function() Skin.fill(fill,C.wkLine) end)
  call(b,"SetScript","OnHide",stop)
  call(b,"SetScript","OnMouseUp",stop)
  call(b,"SetScript","OnMouseDown",function(_,key)
    local cursor=rawget(_G,"GetCursorPosition")
    if key~="LeftButton" or not cursor then return end
    local _,y=cursor()
    local _,scale=call(parent,"GetEffectiveScale")
    local start=offset()
    call(b,"SetScript","OnUpdate",function()
      local down=rawget(_G,"IsMouseButtonDown")
      if down and not down("LeftButton") then stop() return end
      local _,now=cursor()
      move(start,(y-now)/(scale or 1))
    end)
  end)
  return b
end
Shell.scrollThumb=scrollThumb

function Shell.create(parent,activate)
  local p=frame("Frame",parent)
  if not p then return nil end
  call(p,"SetAllPoints",parent)
  local bg=Skin.rect(p,ground)
  call(bg,"SetAllPoints",p)
  local page=setmetatable({frame=p,view={},activate=activate,offset=0,rows={},lines={},tabs={},headers={},crests={},icons={},bodies={}},Page)
  page.regions={toolbar={},header={},band={},sidePanel={}}
  page.inlineCrests={}
  page.activeRegions={}
  page.head=panel(p,strip,true)
  page.title=Skin.text(page.head,"zone")
  page.sub=Skin.text(page.head,"line")
  page.pic=picture(page.head)
  page.search,page.searchEdge=panel(p,base)
  page.hint=Skin.text(page.search,"input")
  local edit=frame("EditBox",page.search)
  page.edit=edit
  call(edit,"SetAutoFocus",false)
  call(edit,"SetPoint","TOPLEFT",page.search,"TOPLEFT",6,-1)
  call(edit,"SetPoint","BOTTOMRIGHT",page.search,"BOTTOMRIGHT",-6,1)
  Skin.font(edit,"input")
  local typing=false
  call(edit,"SetScript","OnEditFocusGained",function() typing=true Skin.edgeColour(page.searchEdge,gold) end)
  call(edit,"SetScript","OnEditFocusLost",function() typing=false Skin.edgeColour(page.searchEdge,C.line) end)
  call(edit,"SetScript","OnTextChanged",function(box,user)
    if page.muting or user==false then return end
    local f=page.model and page.model.filter
    local _,s=call(box,"GetText")
    if f and f.change then f.change(s or "") end
  end)
  local function selectRow(m,at)
    if not at then return end
    page:Remember(at)
    local v=page.view
    local top=max(at-v.visible,min(at-1,v.first-1))
    page:ScrollTo(top*page.rowHeight,true)
    if m.onCursor then m.onCursor(m.rows[at]) end
  end
  call(edit,"SetScript","OnArrowPressed",function(_,key)
    local m=page.model
    if not m then return end
    if m.custom then
      if m.onKey then m.onKey(key) end
      return
    end
    if key~="UP" and key~="DOWN" then return end
    local rows=m.rows or {}
    local step=key=="UP" and -1 or 1
    local start=keyboardStart(page,rows)
    selectRow(m,actionable(rows,start+step,step) or actionable(rows,start,-step))
  end)
  -- Listen only on the focused search field. Home/End still move the caret
  -- in a query. Page Up/Down move a screen of results even when filtered.
  call(edit,"SetScript","OnKeyDown",function(box,key)
    local m=page.model
    if not typing or not m or not m.filter then return end
    if m.custom then
      if not m.filter.navigate then return end
      if key=="HOME" or key=="END" then
        local _,query=call(box,"GetText")
        if query and query~="" then return end
      elseif key~="PAGEUP" and key~="PAGEDOWN" then return end
      return m.filter.navigate(key)
    end
    if page.view.visible==0 then return end
    local rows=m.rows or {}
    if key=="HOME" or key=="END" then
      local _,query=call(box,"GetText")
      if query and query~="" then return end
      selectRow(m,actionable(rows,key=="HOME" and 1 or #rows,key=="HOME" and 1 or -1))
    elseif key=="PAGEUP" or key=="PAGEDOWN" then
      local step=key=="PAGEUP" and -1 or 1
      local at=max(1,min(#rows,keyboardStart(page,rows)+step*page.view.visible))
      selectRow(m,actionable(rows,at,step) or actionable(rows,at,-step))
    end
  end)
  call(edit,"SetScript","OnEscapePressed",function(box) call(box,"ClearFocus") end)
  call(edit,"SetScript","OnEnterPressed",function(box)
    call(box,"ClearFocus")
    local m=page.model
    if not m then return end
    if m.custom then
      if m.onKey then m.onKey("ENTER") end
      return
    end
    local rows=m.rows or {}
    local at=actionable(rows,keyboardStart(page,rows),1)
    if at then page:Remember(at) activate(rows[at].action) end
  end)
  page.list=panel(p,base)
  page.grip=scrollThumb(page.list,function() return page.view.scroll end,function(start,dy)
    local rh=page.rowHeight
    local pixel=floor((start+dy*page.view.maxScroll/page.gripRange)/rh+.5)*rh
    pixel=min(page.view.maxScroll,max(0,pixel))
    if pixel~=page.view.scroll then page:ScrollTo(pixel) end
  end)
  page.empty=Skin.text(page.list,"body")
  page.preview=panel(p,strip,true)
  page.dGrip=scrollThumb(page.preview,function() return page.dOffset end,function(start,dy)
    local line=min(page.dMax,max(0,floor(start+dy*page.dMax/page.dRange+.5)))
    if line~=page.dOffset and page.model and page.detailW then
      page.dOffset=line
      detail(page,page.model.detail,page.detailW,page.detailH)
    end
  end)
  page.dIcon=picture(page.preview)
  page.dTitle=Skin.text(page.preview,"name")
  call(page.list,"EnableMouseWheel",true)
  call(page.list,"SetScript","OnMouseWheel",function(_,d)
    page:Scroll(-d*3*page.rowHeight)
  end)
  call(page.preview,"EnableMouseWheel",true)
  call(page.preview,"SetScript","OnMouseWheel",function(_,d)
    if page.model and page.model.detail and page.detailW then
      local n=max(0,floor((page.detailH-page.detailStart-4)/(page.model.detail.rowHeight or 24)))
      local lines=page.model.detail.afterHeader or page.model.detail.lines or {}
      local target=max(0,min(page.dOffset-3*d,#lines-n))
      if target==page.dOffset then return end
      page.dOffset=target
      detail(page,page.model.detail,page.detailW,page.detailH)
    end
  end)
  call(p,"Hide")
  return page
end
return Shell
