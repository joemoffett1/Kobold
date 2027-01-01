-- Native boss page. Dungeon records and navigation live in CompendiumInstances.
local NS=KoboldsCandleNS
local Boss={}
NS.CompendiumBoss=Boss
local skin,art=NS.Skin,NS.CompendiumEncounterArt
local min,max,floor=math.min,math.max,math.floor
local gold,ivory,dim=skin.C.wkGold,skin.C.wkTitle,{.74,.67,.55}
local panel,base,edge={.155,.122,.096},{.073,.058,.046},{.32,.26,.19}

local function place(o,parent,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  o:SetSize(max(1,floor(w)),max(1,floor(h)))
  o:Show()
end
local function card(parent)
  local frame=CreateFrame("Frame",nil,parent)
  skin.rect(frame,panel):SetAllPoints(frame)
  skin.edge(frame,edge)
  return frame
end
local function label(host,role,tint)
  local t=skin.text(host,role or "line",tint or ivory)
  t:SetWordWrap(false)
  return t
end
local function drawText(t,parent,text,x,y,w,h)
  place(t,parent,x,y,w,h)
  t:SetText(text or "")
end
local function closeTip(b)
  NS.WikiPage.tipHide()
end
local function button(host,caption)
  local b=CreateFrame("Button",nil,host)
  b.bg=skin.rect(b,base)
  b.bg:SetAllPoints(b)
  skin.rect(b,gold,"HIGHLIGHT",0,.15):SetAllPoints(b)
  if caption then
    b.text=label(b,"line",ivory)
    b.text:SetAllPoints(b)
    b.text:SetJustifyH("CENTER")
    b.text:SetText(caption)
  else
    b.pic=b:CreateTexture(nil,"ARTWORK")
    b.pic:SetPoint("TOPLEFT",b,"TOPLEFT",2,-2)
    b.pic:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-2,2)
  end
  b:SetScript("OnEnter",function(self)
    if self.spell and NS.WikiPage.spellTip(self,self.spell,self.tip) then return end
    if self.tip then skin.tipShow(self,self.tip) end
  end)
  b:SetScript("OnLeave",closeTip)
  b:SetScript("OnClick",function(self)
    closeTip(self)
    if self.action then NS.Redesign.activate(self.action) end
  end)
  return b
end

-- Rate bars follow the pooled physical rows when the list scrolls.
local function rates(page)
  local view=page.view
  for i=1,view.visible do
    local c=page.rows[i]
    if not c then return end
    local r=page.model.rows[view.first+i-1]
    local pct=r and r.chance
    if pct then
      if not c.rateBg then
        c.rateBg=skin.rect(c.button,{.26,.22,.16},"ARTWORK")
        c.rateBg:SetPoint("RIGHT",c.button,"RIGHT",-4,0)
        c.rateBg:SetSize(29,4)
        c.rate=skin.rect(c.button,dim,"OVERLAY")
        c.rate:SetPoint("LEFT",c.rateBg,"LEFT",0,0)
      end
      c.rateBg:Show()
      c.rate:SetSize(max(1,floor(min(100,pct)*.29)),4)
      if pct>0 then c.rate:Show() else c.rate:Hide() end
    elseif c.rateBg then c.rateBg:Hide() c.rate:Hide() end
  end
end

local function crests(page)
  for i=1,page.view.visible do
    local c=page.rows[i]
    if not c then return end
    local r=page.model.rows[page.view.first+i-1]
    if r.side=="A" or r.side=="H" then
      local b=c.button
      c.crest=c.crest or b:CreateTexture(nil,"ARTWORK")
      c.crest:SetTexture("Interface\\Icons\\pvpcurrency-honor-"..(r.side=="A" and "alliance" or "horde"))
      place(c.crest,b,page.listW-35,10,18,18)
      c.label:SetWidth(page.listW-50)
      if c.sub then c.sub:SetWidth(page.listW-50) end
    elseif c.crest then c.crest:Hide() end
  end
end

local function groupInfo(host,x,y,w,h,title,rows,cols,rh,state,key,tabs)
  local list=rawget(host,key)
  if type(list)~="table" then
    list={frame=card(host),tabs={}}
    list.page=NS.CompendiumShell.create(list.frame,NS.Redesign.activate)
    list.heading=label(list.frame,"pgHead")
    host[key]=list
  end
  state[key]=state[key] or {}
  local scroll=state[key]
  local frame=list.frame
  place(frame,host,x,y,w,h)
  local page=list.page
  place(page.frame,frame,1,29,w-2,h-30)
  drawText(list.heading,frame,title,11,2,w-18,26)
  local right=w-7
  for i,nav in ipairs(tabs or {}) do
    local b=list.tabs[i] or button(frame,nav.label)
    list.tabs[i]=b
    right=right-nav.width
    place(b,frame,right,3,nav.width-2,23)
    b.action,b.tip=nav.action,nav.tip
    b.text:SetText(nav.label)
  end
  for i=(tabs and #tabs or 0)+1,#list.tabs do list.tabs[i]:Hide() end
  local decorate=key=="drops" and rates or key=="quests" and crests
  page:Layout(w-2,h-30,true)
  page:Show({toolbarKey="inset",toolbar=function() return 1 end,rows=rows,columns=cols,
    rowHeight=rh,empty="No matching drops",navigationState=scroll,
    scroll=scroll.offset or 0,onScroll=function(y)
      scroll.offset=y
      if decorate then decorate(page) end
    end})
  if decorate then decorate(page) end
end

local function tableHeight(n,rh,columns)
  return 30+1+(columns and 25 or 2)+rh*n+9
end

-- Keep the model's narrow cells stable for search and direct navigation.
-- The wide table adds the two levels without re-reading any loot records.
local function drops(ctx,v,wide)
  local s=ctx.state
  local list=v.dropGroups[1]
  for _,group in ipairs(v.dropGroups) do if group.key==s.lootKind then list=group end end
  if list and #list.filtered==0 then
    for _,g in ipairs(v.dropGroups) do if #g.filtered>0 then list=g break end end
  end
  local order,desc=s.sort or "chance",s.desc~=false
  local function column(key,title,width)
    return {label=title,width=width,active=key==order,desc=desc,action=function()
      local descending=order==key and not desc or order~=key and (key=="chance" or key=="itemLevel" or key=="reqLevel")
      s.sort,s.desc,s.drops=key,descending,nil
      ctx.refresh()
    end}
  end
  local columns={column("label","Item",4.85),column("slot","Slot",2.65)}
  if wide then
    columns[#columns+1]=column("reqLevel","Level",.94)
    columns[#columns+1]=column("itemLevel","iLvl",.9)
  end
  columns[#columns+1]=column("bind","Bind",1.08)
  columns[#columns+1]=column("chance","Chance",1.76)
  local rows={}
  for i,r in ipairs(list and list.filtered or {}) do
    local chance=r.chance and r.cells[3] or "Unknown"
    local level=r.reqLevel and r.reqLevel>0 and r.reqLevel or "—"
    local cells=wide and {r.slot,level,r.itemLevel or "—",r.bind,chance} or {r.slot,r.bind,chance}
    rows[i]=setmetatable({cells=cells,seq=i,sub=list.shared and r.source or nil},{__index=r})
  end
  table.sort(rows,function(a,b)
    local x,y=a[order],b[order]
    if x==y then
      if a.label==b.label then return a.seq<b.seq end
      return a.label<b.label
    end
    if x==nil then return false end
    if y==nil then return true end
    if desc then return x>y end
    return x<y
  end)
  v.drops=rows
  return list,columns,rows
end

local function left(host,w,h,ctx,v)
  local s=ctx.state
  local info={label="Details",width=65,action=function() s.showNotes=not s.showNotes ctx.refresh() end,
    tip={"Encounter details",ctx.model.lead or v.title}}
  local nav={info}
  local list,columns,rows=drops(ctx,v,w>=735)
  local title=(list and list.label or "Drops").."  "..#rows
  local rh=list and list.shared and 36 or 19
  local details=s.showNotes or not list
  if details then
    title,columns,rows,rh="Encounter details",{{width=2},{width=3}},v.notes,23
    columns[1].label,columns[2].label="About","Details"
    if list then info.label,info.width="Drops",70 else nav={} end
  else
    for _,g in ipairs(v.dropGroups) do
      if g~=list and #g.filtered>0 then
        nav[#nav+1]={label=g.label.." "..#g.filtered,width=min(114,44+#g.label*6),action=function()
          s.lootKind,s.drops=g.key,nil
          ctx.refresh()
        end,tip={g.label,#g.rows.." items"}}
      end
    end
  end
  local n=#v.related
  local qs=n>0 and min(tableHeight(n,39),floor(h*.32)) or 0
  local maxDrops=h-(n>0 and qs+8 or 0)
  local full=tableHeight(max(1,#rows),rh,true)
  local height=min(maxDrops,full)
  groupInfo(host,0,0,w,height,title,rows,columns,rh,s,details and "notes" or "drops",nav)
  if n>0 then
    qs=min(h-height-8,tableHeight(n,39))
    groupInfo(host,0,height+8,w,qs,"Quests  "..n,v.related,nil,39,s,"quests",
      {{label="All quests",width=86,action=v.tabs[3].action}})
  elseif rawget(host,"quests") then host.quests.frame:Hide() end
  if rawget(host,"notes") and not details then host.notes.frame:Hide() end
  if rawget(host,"drops") and details then host.drops.frame:Hide() end
end

local function spellCard(host,x,w,ctx,v,room)
  local deck=v.casts
  local n=deck and #deck or 0
  local ui=rawget(host,"spells")
  if n==0 and not v.actors then if ui then ui.frame:Hide() end return 0 end
  if not ui then
    local f=card(host)
    ui={frame=f,tiles={},heading=label(f,"pgHead"),name=label(f,"line",gold),
      meta=label(f,"small",dim),description=label(f,"line",skin.C.wkText)}
    host.spells=ui
    ui.description:SetWordWrap(true)
    ui.prev,ui.next,ui.open=button(f,"<"),button(f,">"),button(f,"Open spell")
    ui.actor=button(f,"All enemies")
  end
  local f=ui.frame
  local step=w>=400 and 43 or (n<4 and 37 or 30)
  if n==1 then step=min(step,room-70) end
  local list=n>0 and n<=(v.detail.map and 4 or 8) and 70+n*step<=room
  local size=w>=400 and 39 or 32
  local cols=min(max(1,floor((w-14)/size)),n>8 and math.ceil(n/2) or max(1,n))
  -- Keep a single strip of spells on short windows. The map below has a
  -- hard minimum projection height even when its host frame is shorter.
  local tight=n>1 and not list and 107+size*(n>cols and 2 or 1)>room
  if tight then
    size=27
    cols=max(1,floor((w-14)/size))
  end
  local i=deck and deck.index or 1
  local per=tight and cols or 2*cols
  local first=floor((i-1)/per)*per+1
  local count=min(n-first+1,per)
  local grid=n>1 and (count>cols and 2 or 1)*size or 0
  local h=list and 70+n*step or grid+(n==0 and 61 or tight and 82 or 107)
  place(f,host,x,0,w,h)
  drawText(ui.heading,f,"Spells  "..n,10,2,98,24)
  local combined
  if v.actors then
    local selected=1
    for j,o in ipairs(v.actors) do if o.selected then selected=j end end
    local current=v.actors[selected]
    combined=current.all
    ui.actor.action=v.actors[selected%#v.actors+1].action
    ui.actor.text:SetText(current.label.." >")
    ui.actor.tip={current.label,"Show "..v.actors[selected%#v.actors+1].label}
    place(ui.actor,f,96,4,w-181,22)
  else ui.actor:Hide() end
  for j=1,count do
    local r=deck[first+j-1]
    local b=ui.tiles[j] or button(f)
    ui.tiles[j]=b
    b.pic:ClearAllPoints()
    b.pic:SetPoint("TOPLEFT",b,"TOPLEFT",2,-2)
    if list then
      place(b,f,8,29+(j-1)*step,w-16,step-1)
      b.pic:SetSize(step-6,step-6)
      b.cast=b.cast or label(b,"line")
      b.facts=b.facts or label(b,"small",dim)
      local name=r.castName..(combined and r.caster and "  ·  "..r.caster or "")
      drawText(b.cast,b,name,step+4,0,w-step-24,(step-1)/2)
      drawText(b.facts,b,r.castMeta,step+4,(step-1)/2-1,w-step-24,(step-1)/2)
      skin.ink(b.cast,r.selected and gold or ivory)
      skin.fill(b.bg,r.selected and {.215,.159,.10} or panel)
    else
      local y=(tight and 26 or 28)+floor((j-1)/cols)*size
      place(b,f,8+((j-1)%cols)*size,y,size-1,size-1)
      b.pic:SetSize(size-5,size-5)
      if b.cast then b.cast:Hide() b.facts:Hide() end
      skin.fill(b.bg,r.selected and gold or base)
    end
    local icon=r.castIcon or NS.WikiPage.icon(r.icon)
    if not NS.WikiPage.paintIcon(b.pic,icon) then NS.WikiPage.paintIcon(b.pic,134400) end
    b.action,b.tip,b.spell=r.preview,r.castTip,r.spell
  end
  for j=count+1,#ui.tiles do ui.tiles[j]:Hide() end
  if n==0 then
    drawText(ui.name,f,"No recorded casts",9,30,w-16,21)
    ui.meta:Hide() ui.description:Hide()
    ui.prev:Hide() ui.next:Hide() ui.open:Hide()
    return h+8
  end
  local nameY=grid+(tight and 26 or 28)
  local function arrow(b,pos,target)
    if n==1 then b:Hide() return end
    place(b,f,pos,nameY,21,20)
    b.action=target and target.preview or false
    b.tip=target and target.castTip or false
    b:SetAlpha(target and 1 or .35)
  end
  local active=deck[i]
  place(ui.open,f,w-82,4,75,22)
  ui.open.action,ui.open.tip=active.action,{active.castName,deck.meta,deck.description}
  if list then
    ui.prev:Hide() ui.next:Hide()
    ui.name:Hide() ui.meta:Hide()
    drawText(ui.description,f,deck.description,10,h-40,w-18,35)
  else
    arrow(ui.prev,w-53,deck[i-1])
    arrow(ui.next,w-30,deck[i+1])
    local text=active.castName.."  ·  "..i.." / "..n..(combined and active.caster and "  ·  "..active.caster or "")
    drawText(ui.name,f,text,10,nameY,w-66,tight and 16 or 20)
    drawText(ui.meta,f,deck.meta,10,nameY+(tight and 16 or 19),w-16,tight and 14 or 17)
    drawText(ui.description,f,deck.description,10,nameY+(tight and 30 or 37),w-18,tight and 25 or 35)
  end
  return h+8
end

local function face(frame)
  local b=button(frame)
  b.rim=skin.rect(b,gold,"BORDER")
  b.rim:SetAllPoints(b)
  b.bg:Hide()
  art.round(b,b.rim)
  art.round(b,b.pic)
  b.badge=skin.rect(b,base,"OVERLAY",0,.95)
  b.count=label(b,"small",gold)
  b.count:SetJustifyH("CENTER")
  return b
end
local function showFace(b,parent,x,y,d,icon,number)
  place(b,parent,x,y,d,d)
  art.paint(b.pic,icon)
  local width=#tostring(number)>2 and 25 or 18
  place(b.badge,b,d-width,d-13,width,14)
  drawText(b.count,b,number,d-width,d-13,width,14)
end

local function where(host,x,y,w,h,ctx,v)
  local spec=v.detail.map
  local ui=rawget(host,"where")
  if not spec then if ui then ui.frame:Hide() end return y end
  if not ui then
    local f=card(host)
    ui={frame=f,title=label(f,"pgHead"),floor=label(f,"line",dim),map=CreateFrame("Button",nil,f),pins={}}
    host.where=ui
    ui.floor:SetJustifyH("RIGHT")
    ui.guide=button(f,"Open guide")
    ui.map:SetScript("OnEnter",function(b) skin.tipShow(b,ui.guide.tip) end)
    ui.map:SetScript("OnLeave",closeTip)
    ui.map:SetScript("OnClick",function() closeTip() ui.guide.action() end)
  end
  local f=ui.frame
  place(f,host,x,y,w,h)
  drawText(ui.title,f,"Where",10,2,90,24)
  drawText(ui.floor,f,spec.floor and "Floor "..spec.floor or spec.label,94,3,w-190,23)
  local target=v.tabs[1].action
  local function guide()
    target()
    local entry,visit=NS.Wiki.current(),NS.Wiki.visit()
    if entry and visit and entry.kind=="dungeon" and entry.id==ctx.id and not entry.variant then
      local _,id=NS.WikiDungeon.variantOf(ctx.variant)
      visit.redesign=visit.redesign or {}
      visit.redesign.encounter=id
      NS.Wiki.pick("mapChoice",{floor=spec.floor,id=id})
    end
  end
  ui.guide.action,ui.guide.tip=guide,{spec.label,"Show this encounter in the guide"}
  place(ui.guide,f,w-88,4,81,22)
  local patch=ui.map
  local mw,mh=w-16,h-36
  place(patch,f,8,28,mw,mh)
  local marks=spec.marks or {}
  local first=marks[1]
  local targetMap={art=spec.art,zone=spec.zone,label=spec.label,floor=spec.floor,marks=marks,
    embed={source=true,zoom=#marks==1 and 2.2 or 1,cx=first and first.x,cy=first and first.y}}
  local ok=NS.WikiMap.thumb(patch,targetMap)
  local thumb=NS.WikiMap.thumbOf(patch)
  local count=0
  if ok and thumb then
    thumb.band:Hide()
    thumb.at:Hide()
    local d=w>=400 and 45 or 35
    for i,m in ipairs(marks) do
      local pin=thumb.marks[i]
      local px,py=thumb.m:toView(m.x,m.y)
      if pin and px and py then
        local viewport=thumb.m:View()
        px,py=px+viewport.x,py+viewport.y
        pin.sq:Hide() pin.fs:Hide()
        count=count+1
        local b=ui.pins[count] or face(thumb.over)
        ui.pins[count]=b
        local left,top=max(0,min(mw-d,px-d/2)),max(0,min(mh-d,py-d/2))
        showFace(b,thumb.over,left,top,d,v.icon,m.text)
        b.tip,b.action={v.title,m.unsure and "Floor uncertain" or spec.label,"Open guide"},guide
      end
    end
  else
    patch:Hide()
    drawText(ui.floor,f,"Floor art unavailable",92,3,w-182,23)
  end
  for i=count+1,#ui.pins do ui.pins[i]:Hide() end
  return y+h+8
end

local function monsters(host,x,y,w,h,ctx,v)
  local ui=rawget(host,"nearby")
  local n=#v.monsters
  if n==0 then if ui then ui.frame:Hide() end return end
  if not ui then
    local f=card(host)
    ui={frame=f,title=label(f,"pgHead"),tiles={},prev=button(f,"<"),next=button(f,">")}
    host.nearby=ui
  end
  local f,s=ui.frame,ctx.state
  place(f,host,x,y,w,h)
  local per=min(6,max(1,floor((w-12)/77)))
  local width=floor((w-12)/per)
  local d=h>=100 and 42 or h>=90 and 31 or 28
  local pages=math.ceil(n/per)
  local page=min(s.nearPage or 1,pages)
  local start=(page-1)*per
  local subtitle=pages>1 and "  ·  "..page.." / "..pages or ""
  drawText(ui.title,f,"Monsters  "..n..subtitle,10,2,w-75,24)
  local function arrow(b,x,delta)
    if pages==1 then b:Hide() return end
    place(b,f,x,4,24,21)
    b.action=function() s.nearPage=(page-1+delta)%pages+1 ctx.refresh() end
    b.tip={delta==1 and "Next monsters" or "Previous monsters"}
  end
  arrow(ui.prev,w-60,-1)
  arrow(ui.next,w-33,1)
  for j=1,min(per,n-start) do
    local r=v.monsters[start+j]
    local b=ui.tiles[j]
    if not b then
      b=face(f)
      b.name=label(b,"small",ivory)
      b.name:SetJustifyH("CENTER")
      b.name:SetWordWrap(true)
      ui.tiles[j]=b
    end
    local left=6+(j-1)*width
    showFace(b,f,left+(width-d)/2,27,d,r.icon,"x"..r.count)
    skin.fill(b.rim,dim)
    b.action,b.tip=r.action,r.tip
    drawText(b.name,f,r.label,left,d+28,width-1,h-d-31)
  end
  for i=min(per,n-start)+1,#ui.tiles do ui.tiles[i]:Hide() end
end

function Boss.page(ctx,v)
  v.customKey="encounter"
  v.custom=function(host,w,h)
    local gap=w<1100 and 8 or 12
    local rhs=floor(w*.36)
    local x=w-rhs
    left(host,x-gap,h,ctx,v)
    -- Keep the keyboard cursor on the displayed loot method and sort order.
    v.onKey=function(key)
      if not v.filter or ctx.state.showNotes or #v.drops==0 then return end
      local page=host.drops.page
      local top=page.view.first
      local i=page.cursor or top
      if key=="ENTER" then
        page:Remember(i)
        return NS.Redesign.activate(v.drops[i].action)
      end
      if key~="UP" and key~="DOWN" then return end
      i=max(1,min(#v.drops,i+(key=="UP" and -1 or 1)))
      page:Remember(i)
      page:ScrollTo(max(i-page.view.visible,min(i,top)-1)*page.rowHeight,true)
    end
    local mh=#v.monsters>0 and (h<445 and 84 or w<1100 and 91 or 108) or 0
    local room=h-(mh>0 and mh+8 or 0)
    local minMap=NS.Map.MIN_H+36
    local y=spellCard(host,x,rhs,ctx,v,room-(v.detail.map and minMap+8 or 0))
    local height=max(minMap,min(room-y,floor(rhs*.65)))
    y=where(host,x,y,rhs,height,ctx,v)
    monsters(host,x,y,rhs,mh,ctx,v)
  end
  return v
end
