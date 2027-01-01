-- Independent boss tables for the native Loot tab.
local NS=KoboldsCandleNS
local Loot={}
NS.CompendiumLoot=Loot
local Skin=NS.Skin
local Actions=NS.CompendiumItemActions
local C=Skin.C
local blue={.353,.66,1}
local min,max,floor=math.min,math.max,math.floor
local base,zebra,card={.05,.042,.038},{.085,.071,.062},{.136,.106,.085}
local selectBG,stamp,rateInk={.227,.168,.093},{.248,.18,.10},{.59,.50,.33}
local function place(f,parent,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  f:SetSize(max(1,floor(w)),max(1,floor(h)))
  f:Show()
end
local function label(f,b,s,x,y,w,h,c)
  place(f,b,x,y,w,h)
  Skin.ink(f,c or C.wkText)
  return NS.Panel.fitText(f,s,w-1)
end
local function cell(parent,role,right)
  local f=Skin.text(parent,role)
  if right then f:SetJustifyH("RIGHT") end
  return f
end
-- Each pane recycles only visible rows. Mouse-wheel movement never re-queries
-- the instance (a large raid can have thousands of recorded sources).
local paint
local function move(p,top)
  local pos=min(p.last,max(1,top))
  if pos==p.first then return end
  p.state[p.key]=pos
  p.state.lootCursor=nil
  paint(p)
end
local function pane(host,key,withSet)
  local f=CreateFrame("Frame",nil,host)
  local p={frame=f,pool={},key=key,withSet=withSet}
  Skin.rect(f,card):SetAllPoints(f)
  Skin.edge(f,withSet and C.wkLine or C.wkLine2)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel",function(_,d) move(p,p.first-d*3) end)
  p.thumb=CreateFrame("Button",nil,f)
  local g=p.thumb
  Skin.rect(g,C.wkLine):SetAllPoints(g)
  Skin.rect(g,C.wkGold,"HIGHLIGHT"):SetAllPoints(g)
  local function stop() g:SetScript("OnUpdate",nil) end
  g:SetScript("OnHide",stop)
  g:SetScript("OnMouseUp",stop)
  g:SetScript("OnMouseDown",function(_,button)
    if button~="LeftButton" or not GetCursorPosition then return end
    local _,y=GetCursorPosition()
    local scale,start=f:GetEffectiveScale() or 1,p.first
    g:SetScript("OnUpdate",function()
      if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stop() return end
      local _,now=GetCursorPosition()
      move(p,floor(start+(y-now)/scale*(p.last-1)/p.track+.5))
    end)
  end)
  if withSet then
    p.name=cell(f,"title")
    p.meta=cell(f,"line")
  else
    p.name,p.slot,p.bind=cell(f,"line"),cell(f,"line"),cell(f,"line")
    p.chance=CreateFrame("Button",nil,f)
    p.caption=cell(p.chance,"line",true)
    p.rule=Skin.rect(p.chance,C.wkGold,"ARTWORK")
    p.arrow={}
    for i=1,4 do p.arrow[i]=Skin.rect(p.chance,C.wkGold,"ARTWORK") end
    Skin.rect(p.chance,C.wkGold,"HIGHLIGHT",0,.12):SetAllPoints(p.chance)
    p.chance:SetScript("OnClick",function() Skin.tipHide() p.sort.action() end)
    p.chance:SetScript("OnEnter",function(b)
      Skin.tipShow(b,{"Drop chance",p.sort.desc and "Sort lowest first" or "Sort highest first",
        "A dash means no individual chance is known."})
    end)
    p.chance:SetScript("OnLeave",function() Skin.tipHide() end)
    p.empty=cell(f,"pgBody")
  end
  return p
end
local function control(p,i)
  if p.pool[i] then return p.pool[i] end
  local b=CreateFrame("Button",nil,p.frame)
  local c={button=b,word=cell(b,"pgBody"),pic=b:CreateTexture(nil,"ARTWORK"),
    value=cell(b,"pgBody",true),slot=cell(b,"line"),bg=Skin.rect(b,base)}
  p.pool[i]=c
  c.bg:SetAllPoints(b)
  Skin.rect(b,{1,1,1},"HIGHLIGHT",0,.08):SetAllPoints(b)
  local function leave()
    if c.inside then
      c.inside=nil
      if c.row and c.row.item then Actions.leave(b) else Skin.tipHide() end
    end
  end
  c.leave=leave
  b:SetScript("OnHide",leave)
  b:SetScript("OnLeave",leave)
  c.enter=function()
    local r=c.row
    if not r then return end
    c.inside=true
    if Actions.enter(b) then return end
    Skin.tipShow(b,r.tip or {r.label})
  end
  b:SetScript("OnEnter",c.enter)
  Actions.wire(b,function()
    leave()
    if not c.row then return end
    if not p.withSet then p.state.lootCursor=c.row.index end
    if c.row.action then NS.Redesign.activate(c.row.action) end
  end)
  if p.withSet then
    c.stamp=cell(b,"small",true)
    c.rim=Skin.rect(b,C.wkGold,"ARTWORK")
  else
    c.bind=cell(b,"line")
    c.head=cell(b,"pgHead")
    c.well=Skin.rect(b,base,"ARTWORK")
    c.bar=Skin.rect(b,rateInk,"ARTWORK",1)
    c.note=CreateFrame("Button",nil,b)
    c.link=cell(c.note,"line")
    Skin.rect(c.note,C.wkGold,"HIGHLIGHT",0,.15):SetAllPoints(c.note)
    c.note:SetScript("OnEnter",function() c.hoverNote=true Skin.tipShow(c.note,{c.row.note}) end)
    local function closeNote() if c.hoverNote then c.hoverNote=nil Skin.tipHide() end end
    c.note:SetScript("OnLeave",closeNote)
    c.note:SetScript("OnHide",closeNote)
    c.note:SetScript("OnClick",function()
      Skin.tipHide()
      p.state.lootCursor=c.row.index
      NS.Redesign.activate(c.row.quest)
    end)
  end
  return c
end
local function picture(c,r,x,y,d)
  if r.face or r.boss then
    if not c.face then
      c.ring=Skin.rect(c.button,C.wkLine,"BORDER")
      c.face=c.button:CreateTexture(nil,"ARTWORK")
      NS.CompendiumEncounterArt.round(c.button,c.ring)
      NS.CompendiumEncounterArt.round(c.button,c.face)
    end
    place(c.ring,c.button,x,y,d,d)
    place(c.face,c.button,x+1,y+1,d-2,d-2)
    NS.CompendiumEncounterArt.paint(c.face,r.icon)
  else
    place(c.pic,c.button,x,y,d,d)
    NS.WikiPage.paintIcon(c.pic,r.icon)
  end
end
local function paintSet(p,c,r,h)
  local b,w=c.button,p.body
  Skin.fill(c.bg,r.boe and stamp or card)
  if r.boe then place(c.rim,b,0,0,2,h) else c.rim:Hide() end
  local d=p.small and 27 or 36
  local x=d+12
  if r.item then
    picture(c,r,5,floor((h-d)/2),d)
    label(c.word,b,r.label,x,1,w-x-(r.boe and 37 or 5),h/2,r.colour)
    local caption=r.slot..(r.bind and not r.boe and " · "..r.bind or "")
    if r.noDrops then caption=caption.." · Open for sources" end
    label(c.slot,b,caption,x,h/2-1,w-x-6,h/2,C.wkDim)
    c.value:Hide()
    if r.boe then label(c.stamp,b,"BoE",w-36,1,31,h/2,C.wkGold) else c.stamp:Hide() end
  else
    c.stamp:Hide()
    c.slot:Hide()
    if r.icon then picture(c,r,x,1,h-2) x=x+h+3
    elseif r.trash then x=x+18 end
    local right=w-6
    if r.value then
      -- Reserve the measured rate, leaving short percentages' spare room for the source.
      c.value:SetText(r.value)
      local width=math.ceil(NS.Panel.measure(c.value) or 62)+3
      place(c.value,b,right-width,0,width,h)
      Skin.ink(c.value,C.wkTitle)
      right=right-width-5
    else c.value:Hide() end
    label(c.word,b,r.label,x,0,right-x,h,r.trash and C.wkDim or r.boss and C.wkTitle or C.wkText)
  end
end
local function paintDrop(p,c,r,h,i)
  local b,w=c.button,p.body
  local selected=r.index==p.state.lootCursor
  Skin.fill(c.bg,selected and selectBG or (r.head or r.section) and card or i%2==0 and base or zebra)
  c.note:Hide()
  c.well:Hide()
  c.bar:Hide()
  c.head:Hide()
  if r.head or r.section or r.empty then
    c.slot:Hide()
    c.bind:Hide()
    c.value:Hide()
    if r.head then
      c.word:Hide()
      if r.icon then picture(c,r,5,4,h-8) else c.pic:Hide() end
      local x=r.icon and h+4 or 7
      label(c.head,b,r.label,x,0,w-x-6,h,C.wkTitle)
    else
      c.pic:Hide()
      label(c.word,b,r.label,6,0,w-12,h,C.wkDim)
    end
    return
  end
  picture(c,r,4,2,h-4)
  local slot=p.slotX
  if r.note then
    c.slot:Hide()
    c.bind:Hide()
    slot=min(slot,floor((p.chanceX+10)*.50))
    place(c.note,b,slot,0,p.chanceX-slot,h)
    label(c.link,c.note,r.note,1,0,p.chanceX-slot-3,h,blue)
  else
    local kind=r.cells[1]
    if not p.small then kind=kind:gsub("^Two hand","2H"):gsub("^One hand","1H"):gsub("^Main hand","Main") end
    label(c.slot,b,kind,slot,0,p.bindX-slot-3,h,C.wkDim)
    label(c.bind,b,r.cells[2],p.bindX,0,p.chanceX-p.bindX-1,h,C.wkDim)
  end
  -- Preserve the recipe prefix even on long names. The full linked item is
  -- available on hover if the client's no-wrap label has to ellipsize.
  place(c.word,b,h+5,0,slot-h-8,h)
  c.word:SetText((r.label:gsub("^Formula: Enchant Weapon %- ","Enchant: ")))
  Skin.ink(c.word,r.colour or C.wkText)
  label(c.value,b,r.cells[3],p.chanceX,0,48,h,r.rate>=0 and C.wkTitle or C.wkDim)
  if r.rate>=0 then
    place(c.well,b,w-39,floor(h/2)-2,34,4)
    if r.rate>0 then place(c.bar,b,w-39,floor(h/2)-2,34*min(1,r.rate/100),4) end
  end
end
paint=function(p)
  local f,h=p.frame,p.height
  local first=min(p.last,max(1,p.state[p.key] or 1))
  p.first=first
  local y,n=p.start,0
  for i=first,#p.rows do
    local r=p.rows[i]
    local rh=p.heights[i]
    if y+rh>h-3 then break end
    if (r.head or r.section) and p.heights[i+1] and y+rh+p.heights[i+1]>h-3 then break end
    n=n+1
    local c=control(p,n)
    local hover=c.inside and not (c.row and c.row.item and r.item)
    if hover then c.leave() end
    c.row=r
    Actions.bindRow(c.button,r)
    c.pic:Hide()
    if c.face then c.face:Hide() c.ring:Hide() end
    place(c.button,f,5,y,p.body,rh)
    if p.withSet then paintSet(p,c,r,rh) else paintDrop(p,c,r,rh,i) end
    if hover then c.enter() end
    y=y+rh
  end
  for i=n+1,#p.pool do
    local c=p.pool[i]
    c.leave()
    c.button:Hide()
    Actions.bind(c.button,nil)
    c.row=nil
  end
  p.stop=first+n-1
  if p.last>1 then
    local area=h-p.start-3
    local grip=max(16,floor(area*area/p.total))
    p.track=max(1,area-grip)
    place(p.thumb,f,p.body+6,p.start+p.track*(first-1)/(p.last-1),5,grip)
  else p.thumb:Hide() end
end
local function layout(p,x,w,h,rows,ctx,v)
  local f=p.frame
  place(f,p.host,x,0,w,h)
  p.rows,p.height,p.state,p.small=rows,h,ctx.state,ctx.small
  p.body=w-13
  if p.withSet then
    local d=v.detail
    p.start=p.small and 41 or 49
    label(p.name,f,d.title,11,2,w-22,24,C.wkTitle)
    label(p.meta,f,d.meta,11,23,w-22,16,C.wkDim)
  else
    p.start=25
    p.chanceX=p.body-94
    p.bindX=p.chanceX-33
    p.slotX=p.bindX-min(132,floor(p.body*.24))
    p.sort=v.columns[4]
    label(p.name,f,"Item",10,0,p.slotX-10,24,C.wkDim)
    label(p.slot,f,"Slot",p.slotX+5,0,70,24,C.wkDim)
    label(p.bind,f,"Bind",p.bindX+5,0,33,24,C.wkDim)
    place(p.chance,f,p.chanceX+5,0,78,24)
    label(p.caption,p.chance,"Chance",0,0,58,24,C.wkTitle)
    place(p.rule,p.chance,12,21,46,2)
    for i,line in ipairs(p.arrow) do
      place(line,p.chance,67-i,p.sort.desc and 14-i or 9+i,2*i-1,1)
    end
    if #rows==0 then label(p.empty,f,v.empty,10,40,w-20,28,C.wkDim) else p.empty:Hide() end
  end
  local total,last=0
  p.heights={}
  for i=#rows,1,-1 do
    local r=rows[i]
    local rh
    if p.withSet then rh=r.item and (p.small and 34 or 46) or (p.small and 17 or 20)
    else rh=r.head and 37 or (p.small and 20 or 21) end
    total=total+rh
    p.heights[i]=rh
    if not last and total>h-p.start-3 then last=i+1 end
  end
  p.total,p.last=total,max(1,min(#rows,last or 1))
  paint(p)
end

function Loot.mount(ctx,v,groups)
  local featured=v.detail and v.detail.set
  v.customKey="instanceLoot"
  v.customDetail=not featured
  v.detailWidth=ctx.small and .355 or .25
  v.custom=function(host,w,h)
    local ui=rawget(host,"lootTables")
    if not ui then
      ui={left=pane(host,"lootTop"),right=pane(host,"lootRight"),set=pane(host,"lootSetTop",true)}
      for _,p in pairs(ui) do p.host=host end
      host.lootTables=ui
    end
    local first,second=ui.left,ui.right
    if featured then
      local dw=floor(w*v.detailWidth)
      layout(ui.set,w-dw,dw,h,v.detail.lines,ctx,v)
      w=w-dw-9
    else ui.set.frame:Hide() end
    local split=#groups>1 and w>=920 and not ctx.small
    if split then
      local a,b={},{}
      for i,g in ipairs(groups) do
        local t=i<=math.ceil(#groups/2) and a or b
        for _,r in ipairs(g) do t[#t+1]=r end
      end
      local width=floor((w-9)/2)
      layout(first,0,width,h,a,ctx,v)
      layout(second,width+9,w-width-9,h,b,ctx,v)
    else
      second.frame:Hide()
      layout(first,0,w,h,v.rows,ctx,v)
    end
    v.onKey=function(key)
      local state=ctx.state
      local step=key=="UP" and -1 or 1
      local index=state.lootCursor
      if key=="ENTER" then
        index=index or first.first
        while v.rows[index] and not v.rows[index].item and not state.lootCursor do index=index+1 end
        if v.rows[index] then
          state.lootCursor=index
          NS.Redesign.activate(v.rows[index].action)
        end
        return
      end
      if key~="UP" and key~="DOWN" then return end
      index=index and index+step or first.first
      while v.rows[index] and not v.rows[index].action do index=index+step end
      if not v.rows[index] then return end
      state.lootCursor=index
      local right=split and index>#first.rows
      local p=right and second or first
      local at=right and index-#first.rows or index
      if at<p.first or at>p.stop then state[p.key]=min(p.last,at) end
      paint(first)
      if split then paint(second) end
    end
  end
end
