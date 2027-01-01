-- Direct values and the More stats menu apply edits as the player types.
-- The compact rule editor waits for Add, Update or Enter.
local N=KoboldsCandleNS
local Skin,G=N.Skin,N.CompendiumGearStats
local P={}
N.CompendiumGearPicker=P
local max,min,floor=math.max,math.min,math.floor
local gold,ink,dim={1,.84,.46},{.95,.89,.8},{.69,.61,.5}
local dark,panel,edge,selected={.055,.048,.044},{.113,.093,.078},{.39,.31,.2},{.24,.18,.105}
local function place(o,parent,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  o:SetSize(max(1,floor(w)),max(1,floor(h)))
  o:Show()
end
local function text(parent,role,c)
  return Skin.text(parent,role or "line",c or ink)
end
local function button(parent,align,arrow)
  local b=CreateFrame("Button",nil,parent)
  b.bg=Skin.rect(b,dark)
  b.bg:SetAllPoints(b)
  b.edge=Skin.edge(b,edge)
  Skin.rect(b,gold,"HIGHLIGHT",0,.12):SetAllPoints(b)
  b.word=text(b)
  b.word:SetJustifyH(align or "CENTER")
  b.word:SetPoint("TOPLEFT",b,"TOPLEFT",5,0)
  b.word:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",arrow and -15 or -5,0)
  if arrow then
    for i=0,3 do
      local line=Skin.rect(b,gold,"ARTWORK")
      line:SetPoint("RIGHT",b,"RIGHT",-5-i,2-i)
      line:SetSize(7-2*i,1)
    end
  end
  b:SetScript("OnEnter",function(self) if self.tip then Skin.tipShow(self,self.tip) end end)
  b:SetScript("OnLeave",function() Skin.tipHide() end)
  b:SetScript("OnClick",function(self)
    Skin.tipHide()
    if self.run then self.run() end
  end)
  return b
end
local function paint(b,label,active,run,tip,flat)
  b.word:SetText(label)
  b.run,b.tip=run,tip
  Skin.fill(b.bg,active and selected or dark)
  Skin.edgeColour(b.edge,active and gold or flat and dark or edge)
  Skin.ink(b.word,active and gold or run and ink or dim)
end
local function field(parent)
  local box=CreateFrame("EditBox",nil,parent)
  box:SetAutoFocus(false)
  box:SetTextInsets(5,3,0,0)
  Skin.font(box,"input")
  Skin.ink(box,gold)
  Skin.rect(box,dark):SetAllPoints(box)
  local rim=Skin.edge(box,edge)
  box:SetScript("OnEditFocusGained",function(self) Skin.edgeColour(rim,gold) self:HighlightText() end)
  box:SetScript("OnEditFocusLost",function() Skin.edgeColour(rim,edge) end)
  return box
end
local function closed(u)
  u.menu=nil
  u.search:ClearFocus()
  Skin.tipHide()
end
local function close(u)
  if u.popup and u.menu then N.Window.popupClose(u.popup) end
end
local function activeRule(u,id)
  for i,r in ipairs(u.model.activeRules) do if r.id==id then return r,i end end
end
local draw,open
local function choose(u,pair)
  close(u)
  local r=activeRule(u,pair[1])
  local previous=u.s.editor or {}
  local keep=not previous.id or previous.id==pair[1]
  u.s.editor={id=pair[1],op=r and r.op or keep and previous.op or ">=",
    value=r and G.number(r.value) or keep and previous.value or "1"}
  draw(u)
  u.value:SetFocus()
  u.value:HighlightText()
end
local function submit(u)
  local t=u.s.editor
  if not (t and t.id) then open(u,"stat") return end
  t.value=u.value:GetText()
  if not G.read(t.id,t.op,t.value) then
    u.value:SetFocus()
    u.message:SetText((t.id=="speed" or t.id=="dps") and "Use 0 to 999999, decimals allowed." or
      t.id=="armor" and "Use whole armor from 0 to 999999." or "Use a whole number up to 999999.")
    u.message:Show()
    return
  end
  u.value:ClearFocus()
  u.model.saveStat(t.id,t.op,t.value)
end

-- A two-column menu avoids a 60-row side panel. Search covers every family,
-- including query abbreviations. Show the active rule beside the stat.
local limit=10
local function renderMenu(u)
  local op=u.menu=="op"
  local needle=(u.search:GetText() or ""):lower():gsub("%-"," "):match("^%s*(.-)%s*$")
  local all=not op and needle~=""
  local entries=op and G.operators or G.groups[u.family].options
  if all then entries=G.search(needle) end
  u.entries=entries
  local size=#entries
  u.index=max(1,min(size,u.index))
  u.offset=max(0,min(u.offset,size-limit))
  if u.index>u.offset+limit then u.offset=u.index-limit end
  if u.index<=u.offset then u.offset=u.index-1 end
  local w=op and 165 or 404
  local pitch=not op and u.height<645 and 20 or 22
  local h=op and #entries*pitch+12 or 42+max(#G.groups,limit)*pitch
  local left=min(u.width-w,max(0,u.x+(op and u.w-170 or u.w-w)))
  local y=u.y+46
  if y+h>u.height-3 then y=max(1,u.y+15-h) end
  place(u.popup,u.parent,left,y,w,h)
  local coverage=not op and u.model.coverage and u.model.coverage() or {}
  if op then
    u.search:Hide()
    u.hint:Hide()
    u.count:Hide()
  else
    place(u.search,u.popup,7,6,w-89,24)
    if all then u.hint:Hide() else place(u.hint,u.search,7,0,w-100,24) end
    place(u.count,u.popup,w-80,6,73,24)
    u.count:SetText(size>limit and (u.offset+1).."-"..min(size,u.offset+limit).." / "..size or size.." stats")
  end
  for i,g in ipairs(G.groups) do
    local b=u.families[i]
    if op then b:Hide() else
      place(b,u.popup,7,34+(i-1)*pitch,134,pitch-1)
      paint(b,g.label,not all and i==u.family,function()
        u.family,u.index,u.offset=i,1,0
        u.search:SetText("")
        renderMenu(u)
        u.search:SetFocus()
      end,nil,true)
    end
  end
  for j,b in ipairs(u.options) do
    local at=u.offset+j
    local pair=entries[at]
    if pair then
      local id=pair[1]
      local rule=not op and activeRule(u,id)
      local tag=rule and ("  "..rule.op..G.number(rule.value)) or ""
      local name=op and (id.."   "..pair[2]) or pair[2]..tag
      local count=coverage[id]
      local tip=not op and {pair[2]..tag,"Query: "..pair[3]..(rule and rule.op..G.number(rule.value) or ">=1")} or nil
      if count then
        tip[3]=count==0 and "No equipment with this stat in your catalogue." or
          count..(count==1 and " piece" or " pieces").." before other filters"
      end
      place(b,u.popup,op and 6 or 146,(op and 6 or 34)+(j-1)*pitch,op and w-12 or w-153,pitch-1)
      paint(b,name,at==u.index,function()
        if not op then choose(u,pair) return end
        close(u)
        u.s.editor=u.s.editor or {value="1"}
        u.s.editor.op=id
        draw(u)
        u.value:SetFocus()
      end,tip,true)
      if not rawget(b,"count") then b.count=text(b,"small",dim) b.count:SetJustifyH("RIGHT") end
      if count and not rule then
        place(b.count,b,w-204,0,43,pitch-1)
        b.count:SetText(count==0 and "None" or tostring(count))
      else b.count:Hide() end
      if count==0 then Skin.ink(b.word,dim)
      elseif rule and at~=u.index then Skin.ink(b.word,gold) end
    else b:Hide() end
  end
  if size==0 then place(u.none,u.popup,155,34,w-164,25) else u.none:Hide() end
end

local function buildMenu(u)
  local p=u.parent
  local f=CreateFrame("Frame",nil,p)
  u.popup=f
  f:Hide()
  f:EnableMouse(true)
  f:EnableMouseWheel(true)
  Skin.rect(f,panel):SetAllPoints(f)
  Skin.edge(f,edge)
  u.search=field(f)
  u.count=text(f,"small",dim)
  u.count:SetJustifyH("CENTER")
  u.hint=text(u.search,"line",dim)
  u.hint:SetText("Find a stat or abbreviation")
  u.none=text(f,"line",dim)
  u.none:SetText("No matching stats")
  u.families,u.options={},{}
  for i=1,#G.groups do u.families[i]=button(f,"LEFT") end
  for i=1,limit do u.options[i]=button(f,"LEFT") end
  local function move(step)
    u.index=u.index+step
    renderMenu(u)
  end
  f:SetScript("OnMouseWheel",function(_,delta)
    if #u.entries<=limit then return end
    u.offset=max(0,min(#u.entries-limit,u.offset-delta*4))
    u.index=u.offset+1
    renderMenu(u)
  end)
  u.search:SetScript("OnTextChanged",function(_,user)
    if user~=false and u.menu=="stat" then u.index,u.offset=1,0 renderMenu(u) end
  end)
  u.search:SetScript("OnArrowPressed",function(_,key)
    if key=="UP" or key=="DOWN" then move(key=="UP" and -1 or 1) end
  end)
  u.search:SetScript("OnEscapePressed",function() close(u) end)
  u.search:SetScript("OnEnterPressed",function()
    if u.entries[u.index] then choose(u,u.entries[u.index]) end
  end)
end
open=function(u,mode)
  if not u.popup then buildMenu(u) end
  u.value:ClearFocus()
  u.menu,u.offset,u.index=mode,0,1
  local t=u.s.editor or {}
  local pair=t.id and G.byId[t.id]
  u.family=pair and pair.group or u.family or 1
  u.search:SetText("")
  for i,p in ipairs(mode=="op" and G.operators or G.groups[u.family].options) do
    if p[1]==(mode=="op" and (t.op or ">=") or t.id) then u.index=i end
  end
  if not N.Window.popup(u.popup,function() closed(u) end,"gear stat") then u.menu=nil return end
  local level=(u.popup:GetFrameLevel() or 5)+1
  for _,b in ipairs(u.families) do b:SetFrameLevel(level) end
  for _,b in ipairs(u.options) do b:SetFrameLevel(level) end
  u.search:SetFrameLevel(level)
  renderMenu(u)
  if mode=="stat" then u.search:SetFocus() end
end

local function create(parent,page)
  local root=CreateFrame("Frame",nil,parent)
  local u={root=root,parent=parent,frame=page.frame,offset=0,first=1,chips={}}
  u.heading=text(root,"line",gold)
  u.message=text(root,"small",dim)
  u.pick=button(root,"LEFT",true)
  u.operator=button(root,"LEFT",true)
  u.value=field(root)
  u.value:SetMaxLetters(9)
  u.save=button(root)
  u.prev,u.next=button(root),button(root)
  u.value:SetScript("OnTextChanged",function(self,user)
    if user==false or u.mute then return end
    u.s.editor=u.s.editor or {op=">="}
    u.s.editor.value=self:GetText()
    u.message:Hide()
  end)
  u.value:SetScript("OnEnterPressed",function() submit(u) end)
  u.value:SetScript("OnEscapePressed",function(self)
    self:ClearFocus()
    u.s.editor=nil
    draw(u)
  end)
  local function dismiss()
    close(u)
    u.value:ClearFocus()
  end
  root:SetScript("OnHide",dismiss)
  return u
end
draw=function(u)
  local s,w,root=u.s,u.w,u.root
  local edit=s.editor or {}
  local pair=G.byId[edit.id]
  local current=pair and activeRule(u,edit.id)
  local active=u.model.activeRules
  local count=#active
  place(u.heading,root,0,0,w,18)
  u.heading:SetText("Stats · match all"..(count>0 and "  ("..count..")" or ""))
  local fieldWidth=w-171
  place(u.pick,root,0,19,fieldWidth,24)
  local label=pair and pair[2] or "Choose a stat"
  paint(u.pick,label,false,function() open(u,"stat") end,{label,"Find a stat by group, name or query abbreviation."})
  place(u.operator,root,fieldWidth+4,19,49,24)
  paint(u.operator,edit.op or ">=",false,function() open(u,"op") end,{"Choose a comparison"})
  place(u.value,root,w-114,19,51,24)
  local value=edit.value or "1"
  if u.value:GetText()~=value then u.mute=true u.value:SetText(value) u.mute=nil end
  place(u.save,root,w-59,19,59,24)
  paint(u.save,current and "Update" or "Add",pair~=nil,function() submit(u) end)
  local span=u.chipWidth
  local width=math.min(152,math.max(105,floor(span/2)))
  local capacity=max(1,floor(span/width))
  local pages=count>capacity
  if pages then capacity=max(1,floor((span-46)/width)) end
  u.first=max(1,min(u.first,max(1,count-capacity+1)))
  if pages then
    place(u.prev,root,0,48,20,22)
    place(u.next,root,span-20,48,20,22)
    paint(u.prev,"<",false,function()
      u.first=u.first==1 and count or max(1,u.first-capacity)
      draw(u)
    end,{"Previous rules"})
    paint(u.next,">",false,function()
      u.first=u.first+capacity>count and 1 or u.first+capacity
      draw(u)
    end,{"Next rules"})
  else u.prev:Hide() u.next:Hide() end
  local step=floor((span-(pages and 46 or 0))/capacity)
  for i=1,min(count,capacity) do
    local r=active[u.first+i-1]
    local c=u.chips[i] or {edit=button(root),remove=button(root)}
    u.chips[i]=c
    local left=(pages and 23 or 0)+(i-1)*step
    local label=r.pair[2].." "..r.op.." "..G.number(r.value)
    local short=#label*6+14<=step-24 and label or r.pair.short.." "..r.op.." "..G.number(r.value)
    place(c.edit,root,left,48,step-24,22)
    place(c.remove,root,left+step-24,48,20,22)
    paint(c.edit,short,r.id==edit.id,function() choose(u,r.pair) end,{label,"Edit this rule"})
    paint(c.remove,"x",false,function() u.model.setFilter(r.field,nil) end,{"Remove "..label})
  end
  for i=min(count,capacity)+1,#u.chips do u.chips[i].edit:Hide() u.chips[i].remove:Hide() end
  -- Reserve a separate spot for validation when the active list is full.
  place(u.message,root,count==0 and 0 or 138,count==0 and 48 or 0,count==0 and span or w-138,18)
  u.message:SetText("School spell damage and resistance are separate.")
  if pair and u.model.coverage and u.model.coverage()[pair[1]]==0 then
    u.message:SetText("No pieces with this stat in your catalogue.")
  elseif count>0 then u.message:Hide() end
end
function P.draw(parent,page,m,s,x,y,w,chipWidth)
  local u=rawget(parent,"rulePicker") or create(parent,page)
  parent.rulePicker=u
  if u.s~=s then close(u) u.value:ClearFocus() u.first,u.family=1,1 end
  u.width,u.height,u.x,u.y,u.w=page.w-16,page.h,x,y,w
  u.model,u.s,u.chipWidth=m,s,chipWidth or w
  place(u.root,parent,x,y,w,72)
  draw(u)
  if u.menu then renderMenu(u) end
end
function P.hide(parent)
  local u=rawget(parent,"rulePicker")
  if u then
    close(u)
    u.root:Hide()
    u.s,u.model=nil,nil
  end
end

-- The filter and column menus live above the list, never in its history.
-- A single pool is shared across these menus. Each draw renews its actions
-- from the current model, including after resizing or a sliced search.
local menuNames={slot="Equipment slots",subtype="Item types",source="Drop type",bind="Binding",
  effect="Effect",suffix="Suffix",columns="Result columns",more="All stats"}
-- A search may settle between the "." and the next digit. Preserve the
-- user's spelling and caret until they finish editing, including a leading
-- decimal or a trailing zero. Invalid text never replaces the active rule.
local function finishNumber(e)
  e.typingNumber=nil
  local value=rawget(e,"ruleValue") or ""
  if e:GetText()~=value then e.mute=true e:SetText(value) e.mute=nil end
  if rawget(e,"placeholder") then
    if value=="" then e.placeholder:Show() else e.placeholder:Hide() end
  end
  Skin.ink(e,e.ruleInk)
end
function P.paintNumber(e,id,op,value,colour)
  if not rawget(e,"ruleInk") then
    e:SetScript("OnEditFocusGained",function(box) box.typingNumber=true end)
    e:SetScript("OnEditFocusLost",finishNumber)
  end
  local text=e:GetText()
  local writing=rawget(e,"typingNumber") and e.statId==id
    and (e.ruleValue==value or tonumber(text)==tonumber(value))
  e.statId,e.ruleValue,e.ruleInk=id,value,colour
  if writing then
    Skin.ink(e,text~="" and not G.read(id,op,text) and {1,.45,.31} or colour)
  else finishNumber(e) end
  return writing and text or value
end
local function retire(u)
  u.key,u.model,u.state,u.onEnter=nil,nil,nil,nil
  u.search:ClearFocus()
  for _,b in ipairs(u.buttons) do b.run,b.tip=nil,nil end
  for _,box in ipairs(u.boxes) do box:ClearFocus() box.write=nil end
  Skin.tipHide()
end
local repaint
local function makeOptions(parent)
  local f=CreateFrame("Frame",nil,parent)
  local u={root=f,parent=parent,buttons={},boxes={}}
  parent.gearMenu=u
  f:Hide()
  f:EnableMouse(true)
  f:EnableMouseWheel(true)
  Skin.rect(f,panel):SetAllPoints(f)
  Skin.edge(f,edge)
  u.title=text(f,"pgHead",gold)
  u.search=field(f)
  u.hint=text(u.search,"line",dim)
  u.hint:SetText("Find a name or abbreviation")
  u.none=text(f,"line",dim)
  u.grip=Skin.rect(f,edge,"ARTWORK")
  u.search:SetScript("OnTextChanged",function(_,user)
    if user~=false and u.key then u.offset=0 repaint(u) end
  end)
  u.search:SetScript("OnEscapePressed",function() N.Window.popupClose(f) end)
  u.search:SetScript("OnEnterPressed",function(box)
    box:ClearFocus()
    if u.onEnter then u.onEnter() end
  end)
  f:SetScript("OnMouseWheel",function(_,delta)
    if u.key then
      u.offset=max(0,min(u.limit,u.offset-delta*3))
      repaint(u)
    end
  end)
  return u
end
local function pick(u,id)
  local i,active=G.find(u.state,id)
  local k=G.suffix(i)
  return active,active and u.state["op"..k] or ">=",active and G.number(u.state["minimum"..k] or 1) or "", "stat"..k
end
local function paintMenu(u)
  local f,m,s,key=u.root,u.model,u.state,u.key
  local aw,ah=u.page.w-16,u.page.h
  local columns,more,op=key=="columns",key=="more",key=="operator"
  local catalog=columns or more
  local search=catalog or key=="suffix" or key=="subtype"
  local wide=aw>=1110
  local slots=key=="slot"
  local size=catalog and min(1260,aw-20) or slots and min(aw-20,730) or
    key=="subtype" and 640 or key=="suffix" and 570 or op and 200 or key=="source" and 304 or 315
  local left=catalog and (aw-size)/2 or min(aw-size,max(0,u.x+u.width-size))
  local top=catalog and 39 or u.y
  local pitch=catalog and (wide and 28 or 26) or slots and 39 or 29
  local n,inputs,level=0,0,(f:GetFrameLevel() or 5)+1
  local function row(label,x,y,w,h,active,run,tip,check,icon,center)
    n=n+1
    local b=u.buttons[n]
    if not b then
      b=button(f,"LEFT")
      u.buttons[n]=b
      b.check=Skin.rect(b,edge,"ARTWORK")
      b.dot=Skin.rect(b,dark,"OVERLAY")
      b.pic=b:CreateTexture(nil,"ARTWORK")
      b:SetScript("OnHide",function(self) self.run,self.tip=nil,nil end)
    end
    b:SetFrameLevel(level)
    place(b,f,x,y,w,h)
    paint(b,label,active,run,{tip or label},not center)
    b.word:ClearAllPoints()
    local start=5
    if check then
      place(b.check,b,5,(h-15)/2,15,15)
      place(b.dot,b,7,(h-11)/2,11,11)
      Skin.fill(b.dot,active and gold or dark)
      start=25
    else b.check:Hide() b.dot:Hide() end
    if icon then
      b.pic:SetTexture(icon)
      local d=min(26,h-3)
      place(b.pic,b,start,(h-d)/2,d,d)
      start=start+d+5
    else b.pic:Hide() end
    place(b.word,b,start,0,w-start-4,h)
    b.word:SetJustifyH(center and "CENTER" or "LEFT")
    if not run then Skin.ink(b.word,gold) end
    return b
  end
  local function done() N.Window.popupClose(f) end
  local function fieldFor(id,op,value,x,y)
    inputs=inputs+1
    local box=u.boxes[inputs]
    if not box then
      box=field(f)
      u.boxes[inputs]=box
      box:SetMaxLetters(9)
      box:SetScript("OnTextChanged",function(e,user)
        if user~=false and not rawget(e,"mute") and rawget(e,"write") then e.write(e:GetText()) end
      end)
      box:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
      box:SetScript("OnEscapePressed",function(e) e:ClearFocus() done() end)
      box:SetScript("OnHide",function(e) e:ClearFocus() e.write=nil end)
    end
    if rawget(box,"statId")~=id then box:ClearFocus() end
    box:SetFrameLevel(level)
    place(box,f,x,y,52,pitch-3)
    box.write=function(t)
      local active,_,_,k=pick(u,id)
      if t=="" then
        if active then m.setFilter(k,nil) end
      elseif not m.saveStat(id,op,t) then Skin.ink(box,{1,.45,.31}) end
    end
    P.paintNumber(box,id,op,value,gold)
  end
  local function mode(id,x,y)
    u.back={key=key,offset=u.offset,query=u.search:GetText()}
    u.key,u.id,u.offset,u.x,u.y,u.width="operator",id,0,x,y,195
    repaint(u)
  end
  local name=op and G.name[u.id] or menuNames[key]
  local needle=search and u.search:GetText():lower():match("^%s*(.-)%s*$") or ""
  local titleWidth=search and size-412 or size-153
  u.title:SetText(name)
  place(u.title,f,14,8,op and size-22 or titleWidth,29)
  if not op then
    row("Done",size-75,8,63,27,true,done,nil,false,nil,true)
    local label=columns and "Restore defaults" or more and "Clear stats" or "Clear"
    local w=catalog and 124 or 62
    row(label,size-w-81,8,w,27,false,function()
      if columns then m.restore()
      elseif more then m.clearStats()
      else done() m.setFilter(key,nil) end
    end,nil,false,nil,true)
  end
  if search then
    u.search:SetFrameLevel(level)
    place(u.search,f,size-(catalog and 431 or 367),8,218,27)
    if needle=="" then place(u.hint,u.search,7,0,208,27) else u.hint:Hide() end
  else u.search:ClearFocus() u.search:Hide() end
  local y=44
  if columns then
    local across=wide and 10 or 5
    local step=(size-22)/across
    for i,d in ipairs(m.metadata) do
      row(d[5] or d[2],11+(i-1)%across*step,y+floor((i-1)/across)*27,step-3,25,m.enabled[d[1]],
        function() m.toggleColumn(d[1]) end,nil,true)
    end
    y=y+math.ceil(#m.metadata/across)*27+3
    row("Follow filters",size-151,y,139,25,not s.manual,m.follow,"Follow the first three active stats",true)
    row("Stat columns",11,y,107,25,false)
    local x=122
    for _,k in ipairs(m.picked) do
      local label=m.defs[k][1]
      local width=#label*7+32
      if x+width>size-155 then break end
      row(label.."  x",x,y,width-3,25,true,function() m.toggleColumn(k) end,"Hide "..label)
      x=x+width
    end
    y=y+31
  end
  local lists={}
  u.onEnter=nil
  if catalog then
    local num=wide and 4 or 3
    for i=1,num do lists[i]={} end
    local names=G.search(needle)
    local included={}
    for _,pair in ipairs(names) do included[pair[1]]=true end
    for _,family in ipairs(G.groups) do
      local col=lists[1]
      for _,list in ipairs(lists) do if #list<#col then col=list end end
      local header
      for _,pair in ipairs(family.options) do
        if included[pair[1]] then
          if not header then col[#col+1]={label=family.label,header=true} header=true end
          local id=pair[1]
          local k="stat:"..pair[3]
          local active,sign,value,fieldKey=pick(u,id)
          local function choose()
            if columns then m.toggleColumn(k)
            elseif active then m.setFilter(fieldKey,nil)
            else m.saveStat(id,">=",1) end
          end
          if pair==names[1] then u.onEnter=choose end
          col[#col+1]={id=id,label=pair[2],check=true,action=choose,
            active=columns and m.enabled[k] or not columns and active,sign=sign,amount=value}
        end
      end
    end
  elseif op then
    local list={}
    lists[1]=list
    local _,sign,value=pick(u,u.id)
    for _,option in ipairs(G.operators) do
      list[#list+1]={label=option[1].."    "..option[2],active=option[1]==sign,action=function()
        local id=u.id
        if u.back then
          u.key,u.offset,u.back=u.back.key,u.back.offset,nil
        else done() end
        m.saveStat(id,option[1],value~="" and value or 1)
      end}
    end
  else
    local options,multi=m.choices(key)
    local matched={}
    for _,v in ipairs(options) do
      if v.label:lower():find(needle,1,true) then matched[#matched+1]=v end
    end
    local num=slots and 4 or key=="subtype" and 4 or key=="suffix" and 3 or 1
    local depth=max(1,math.ceil(#matched/num))
    for i=1,num do lists[i]={} end
    for i,v in ipairs(matched) do
      local list=lists[1+floor((i-1)/depth)]
      local function choose()
        if not multi then done() end
        v.action()
      end
      if i==1 then u.onEnter=choose end
      list[#list+1]={label=v.label,icon=v.icon,active=v.active,action=choose,check=multi}
    end
  end
  local length=0
  for _,list in ipairs(lists) do length=max(length,#list) end
  local visible=min(max(1,length),floor((ah-y-16-(catalog and top or 0))/pitch))
  local h=y+visible*pitch+9
  top=max(1,min(top,ah-h-3))
  place(f,u.parent,left,top,size,h)
  u.limit=max(0,length-visible)
  u.offset=min(u.limit,u.offset)
  if u.limit>0 then
    local track=visible*pitch
    local grip=max(18,track*visible/length)
    place(u.grip,f,size-7,y+u.offset*(track-grip)/u.limit,4,grip)
  else u.grip:Hide() end
  local span=(size-19)/#lists
  for col,list in ipairs(lists) do
    local x=10+(col-1)*span
    for i=u.offset+1,min(#list,u.offset+visible) do
      local item=list[i]
      local topY=y+(i-1-u.offset)*pitch
      local width=span-5
      if more and item.active then
        width=width-87
        local ox=x+width+2
        row(item.sign,ox,topY,29,pitch-3,true,function() mode(item.id,left+ox,top+topY+pitch) end,"Choose comparison",false,nil,true)
        fieldFor(item.id,item.sign,item.amount,ox+32,topY)
      end
      row(item.label,x,topY,width,pitch-3,item.active,item.action,nil,item.check,item.icon)
    end
  end
  if length==0 then
    u.none:SetText("No matching choices.")
    place(u.none,f,16,y,size-28,pitch)
  else u.none:Hide() end
  for i=n+1,#u.buttons do u.buttons[i].run,u.buttons[i].tip=nil,nil u.buttons[i]:Hide() end
  for i=inputs+1,#u.boxes do u.boxes[i]:Hide() end
end
repaint=paintMenu
function P.dismiss(parent)
  local u=rawget(parent,"gearMenu")
  if u and u.key then N.Window.popupClose(u.root) end
end
function P.update(parent,page,m,s)
  local u=rawget(parent,"gearMenu")
  if u and u.key then
    if u.state~=s then P.dismiss(parent) return end
    u.page,u.model=page,m
    repaint(u)
  end
end
function P.menu(parent,page,m,s,key,x,y,width,id)
  local u=rawget(parent,"gearMenu") or makeOptions(parent)
  if u.key then P.dismiss(parent) end
  u.search:SetText("")
  u.page,u.model,u.state,u.key,u.x,u.y,u.width,u.id,u.offset,u.back=page,m,s,key,x,y,width,id,0,nil
  if not N.Window.popup(u.root,function() retire(u) end,"gear "..key) then retire(u) return end
  repaint(u)
  if key=="suffix" or key=="columns" or key=="more" then u.search:SetFocus() end
end
