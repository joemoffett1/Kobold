-- Classes and races. Only a playable cell has a target. The player's race and
-- class remain independent of the preview carried by the destination visit.
local NS = KoboldsCandleNS
local Skin, CD, WC = NS.Skin, NS.WikiClassData, NS.WikiClass
local call, floor = Skin.call, math.floor
local C = {}
NS.CompendiumClasses = C

local function pair(r,c)
  return {kind="class",id=c.id,variant="race:"..r.id}
end

local function portrait(r)
  if WC.PORTRAIT[r.file] then return WC.raceIcon(r) end
end

local function initials(name)
  local s=""
  for letter in name:gmatch("%f[%a](%a)") do s=s..letter end
  return s
end

local drawRace

local function startingRep(r)
  local F=NS.WikiFactionData
  local rows={}
  for _,f in ipairs(F.listed()) do
    -- Only explicit race starts count. Exclude the two parent groups.
    if f.id~=67 and f.id~=469 then
      local s=F.startFor(f,r.id)
      if s and s.races and s.max and s.max>-42000 and s.base and s.base>0 then
        local progress=F.progress(s.base)
        rows[#rows+1]={label=f.name,base=s.base,progress=progress,action={kind="faction",id=f.id}}
      end
    end
  end
  table.sort(rows,function(a,b)
    if a.base~=b.base then return a.base>b.base end
    return a.label<b.label
  end)
  return rows
end

-- The race card counts quests restricted to one race across all zones. Read
-- the packed name length and the next four fields once, on first race visit.
-- Decoding thousands of complete quest descriptions here stalls navigation.
local counted,exclusive
local function raceQuestCount(id)
  local k=rawget(_G,"KoboldDB")
  local q=k and k.raw and k.raw.quests
  if not (q and q.quests and k.Quests and k.Quests.QUEST_FIELDS and k.Quests.QUEST_FIELDS[5]=="races") then return end
  if counted~=q.quests then
    exclusive={}
    local function count(s)
      local n,pos=s:match("^%[(%d+)'()")
      if not n then return end
      local key=s:match("^,[~%d%-]+,[~%d%-]+,[~%d%-]+,%[(%d+)%],",pos+tonumber(n))
      if key then exclusive[key]=(exclusive[key] or 0)+1 end
    end
    for _,s in pairs(q.quests) do count(s) end
    for key,s in pairs(q.questsH or {}) do if not q.quests[key] then count(s) end end
    counted=q.quests
  end
  return exclusive[tostring(NS.DB.raceSet(id))]
end

local function firstQuests(r,map,player)
  local list,marks={},{}
  local z=map and NS.DB.zone("m"..map,r.side)
  local raceKey=NS.DB.raceSet(r.id)
  for _,id in ipairs(z and z.quests or {}) do
    local q=NS.DB.quest(id,r.side)
    if q and (not q.races or not next(q.races) or q.races[raceKey]) and not NS.Wiki.hidden("quest",id,player) then
      list[#list+1]=q
    end
  end
  table.sort(list,function(a,b)
    if (a.level or 0)~=(b.level or 0) then return (a.level or 0)<(b.level or 0) end
    return a.id<b.id
  end)
  local rows={}
  for i=1,math.min(16,#list) do
    local q=list[i]
    local state=NS.Rules.state(q,NS.Model.gameWins(q.id,player) or player)
    local row={label=q.name or ("Quest "..q.id),level=q.level,action={kind="quest",id=q.id},
      state=state,status=NS.Box.stateWord(state,q.minLevel)}
    rows[i]=row
    for _,id in ipairs(q.starts and q.starts.npc or {}) do
      local npc=NS.DB.npc(id)
      local points=npc and npc.spawns and npc.spawns[map]
      if npc and npc.name and (not row.giver or (points and points[1])) then
        row.giver=npc.name
        row.giverAction={kind="person",id=id,variant="m"..map}
      end
      if points and points[1] then
        local p=points[1]
        marks[#marks+1]={x=p[1]/100,y=p[2]/100,id=q.id,name=row.label,text="!",active=true}
        break
      end
    end
  end
  -- Native thumbnails group distinct quest IDs by projected position on every resize.
  return rows,{map=map,marks=marks,zone=z and z.name,embed={zoom=1}},#list
end

local function loadout(cid,rid)
  local groups={Armor={},["Starting Skills"]={},["Trained Skills"]={}}
  local levels,training={},{}
  for _,s in ipairs(NS.CompendiumSpells.skills(cid,rid,1)) do
    local name=s.label
    local min=tonumber(s.cells[2]:match("^Level (%d+)$"))
    local t=groups[s.group]
    if min and s.group=="Trained Skills" then
      if not training[min] then levels[#levels+1]=min training[min]={} end
      t=training[min]
    elseif min then name=name.." from "..min end
    if t then t[#t+1]=name end
  end
  table.sort(levels)
  local trained=groups["Trained Skills"]
  for _,level in ipairs(levels) do
    trained[#trained+1]="Level "..level.." · "..table.concat(training[level],", ")
  end
  return {table.concat(groups.Armor,", "),table.concat(groups["Starting Skills"],", "),
    table.concat(trained,"\n")}
end

local function detail(r,player,tabs,ctx)
  local lines,rows,classes={},{},{}
  for _,c in ipairs(CD.classesOfRace(r)) do
    local choice={label=c.name,icon=Skin.CLASS_FILE[c.id],action=pair(r,c),gear=loadout(c.id,r.id),
      value=r.id==player.raceId and c.id==player.classId and "You" or nil}
    lines[#lines+1]=choice
    classes[#classes+1]=choice
  end
  local start,map=WC.startText(r.id)
  local capital=CD.capital(r.id)
  for _,t in ipairs(WC.traitRows(r.id)) do
    local f=NS.Wiki.spellFacts(t.spell) or {}
    local cd=f.cooldownMs and f.cooldownMs>0 and (WC.secs(f.cooldownMs).." cooldown") or f.subtext
    local desc=f.text or "Description unavailable"
    rows[#rows+1]={label=t.name,icon={spell=t.spell},tip={t.name,desc},description=desc,cooldown=cd,spell=t.spell,
      action={kind="spell",id=t.spell,variant="race:"..r.id}}
  end
  local races,position={},1
  for i,other in ipairs(CD.races()) do
    if other.id==r.id then position=i end
    races[i]={label=other.name,icon=portrait(other),action={kind="race",id=other.id},selected=other.id==r.id}
  end
  local quests,spec,total=firstQuests(r,map,player)
  local m={title=r.name,side=r.side,subtitle=WC.SIDE[r.side],icon=portrait(r),tabs=tabs,
    rows=rows,classes=classes,races=races,position=position,start=start,map=map,capital=capital,
    rep=startingRep(r),quests=quests,questMap=spec,total=total,raceQuests=raceQuestCount(r.id),
    detail={title="Playable classes",lines=lines},ownHeader=true,customKey="race"}
  local state=ctx.state or {}
  m.sections={}
  for _,sec in ipairs({{"Traits",rows},{"Classes",classes},{"Reputation",m.rep},{"First quests",quests}}) do
    local key=sec[1]
    if #sec[2]>0 then
      m.sections[#m.sections+1]={label=key,count=#sec[2],action=function()
        state.racePanel=key
        ctx.refresh()
      end}
      if key==state.racePanel then m.active=key end
    end
  end
  m.active=m.active or (m.sections[1] and m.sections[1].label)
  m.custom=function(parent,w,h) drawRace(m,parent,w,h) end
  return m
end

local function matrix(player)
  local m={title="Classes and races",classes={},races={},count=0}
  for _,c in ipairs(CD.classes()) do
    if #CD.racesOfClass(c.id)>0 then
      m.classes[#m.classes+1]={id=c.id,name=c.name,action={kind="class",id=c.id}}
    end
  end
  table.sort(m.classes,function(a,b) return a.name<b.name end)
  for _,r in ipairs(CD.races()) do
    local row={id=r.id,name=r.name,icon=portrait(r),initials=initials(r.name),side=r.side,
      start=WC.startText(r.id),action={kind="race",id=r.id},cells={}}
    local allowed={}
    for _,c in ipairs(CD.classesOfRace(r)) do allowed[c.id]=true end
    for _,c in ipairs(m.classes) do
      local mine=player.raceId==r.id and player.classId==c.id
      local target=allowed[c.id] and pair(r,c)
      if target then m.count=m.count+1 end
      row.cells[c.id]={action=target,mine=mine,icon=Skin.CLASS_FILE[c.id],
        tip=r.name.." "..c.name..(not target and " · Unavailable" or mine and " · You" or "")}
    end
    m.races[#m.races+1]=row
  end
  table.sort(m.races,function(a,b)
    if a.side~=b.side then return (a.side or "")<(b.side or "") end
    return a.name<b.name
  end)
  return m
end

-- Reuse every cell across resizes and visits. Positions are relative to the
-- custom body below the shell's header, never to the outer window.
local paper, muted, gold={.93,.87,.76},{.67,.60,.48},{.96,.76,.31}
local odd,even,head={.065,.055,.047},{.09,.077,.065},{.16,.13,.10}
local rule,metal,shadow={.21,.17,.135},{.43,.34,.20},{.025,.021,.018}
local crest={A="Interface\\Icons\\pvpcurrency-honor-alliance",H="Interface\\Icons\\pvpcurrency-honor-horde"}
local function box(o,parent,x,y,w,h)
  call(o,"ClearAllPoints")
  call(o,"SetPoint","TOPLEFT",parent,"TOPLEFT",x,-y)
  call(o,"SetSize",w,h)
  call(o,"Show")
end

local function control(parent,pool,n)
  if pool[n] then return pool[n] end
  local b=CreateFrame("Button",nil,parent)
  local p={button=b,bg=Skin.rect(b,odd),text=Skin.text(b,"body",paper)}
  local hl=Skin.rect(b,gold,"HIGHLIGHT",0,.13)
  call(hl,"SetAllPoints",b)
  call(p.bg,"SetAllPoints",b)
  call(b,"SetScript","OnClick",function()
    if p.action then Skin.tipHide() NS.Redesign.activate(p.action) end
  end)
  call(b,"SetScript","OnEnter",function()
    if p.row then
      for _,other in ipairs(p.row) do Skin.fill(other.bg,head) end
    end
    if p.focus and p.action then call(p.focus,"Show") end
    local tooltip=rawget(_G,"GameTooltip")
    if p.spell and tooltip and type(tooltip.SetSpellByID)=="function" and call(tooltip,"SetOwner",b,"ANCHOR_RIGHT") then
      local ok,result=call(tooltip,"SetSpellByID",p.spell)
      if ok and result~=false then p.tooltip=tooltip call(tooltip,"Show") return end
    end
    if p.tip then Skin.tipShow(b,type(p.tip)=="table" and p.tip or {p.tip}) end
  end)
  call(b,"SetScript","OnLeave",function()
    if p.row then
      for _,other in ipairs(p.row) do Skin.fill(other.bg,other.shade) end
    end
    call(p.focus,"Hide")
    if p.tooltip then call(p.tooltip,"Hide") p.tooltip=nil else Skin.tipHide() end
  end)
  pool[n]=p
  return p
end

local function pic(b,old,file,x,y,size,alpha)
  if not file then call(old,"Hide") return old end
  local t=old or b:CreateTexture(nil,"ARTWORK")
  call(t,"SetTexture",file)
  call(t,"SetTexCoord",.07,.93,.07,.93)
  call(t,"SetVertexColor",1,1,1,alpha or 1)
  box(t,b,x,y,size,size)
  return t
end

local function label(fs,b,s,x,y,w,h,align)
  if not s then call(fs,"Hide") return end
  call(fs,"SetJustifyH",align or "CENTER")
  call(fs,"SetText",s)
  box(fs,b,x,y,w,h)
end

local function emblem(p,x,y,size,file,caption,active,locked)
  local b=p.button
  local rim=active and 2 or 1
  p.shadow=p.shadow or Skin.rect(b,shadow,"BORDER",-2)
  p.ring=p.ring or Skin.rect(b,metal,"BORDER",-1)
  p.tile=p.tile or Skin.rect(b,head,"BORDER",0)
  Skin.fill(p.ring,active and gold or locked and even or metal)
  Skin.fill(p.tile,locked and odd or head)
  box(p.shadow,b,x-1,y,size+2,size+2)
  if locked then call(p.shadow,"Hide") end
  box(p.ring,b,x,y,size,size)
  box(p.tile,b,x+rim,y+rim,size-2*rim,size-2*rim)
  p.icon=pic(b,p.icon,file,x+rim,y+rim,size-2*rim,locked and .13 or 1)
  if file then
    call(p.icon,"SetDesaturated",locked or false)
    call(p.caption,"Hide")
  else
    p.caption=p.caption or Skin.text(b,"small",muted)
    label(p.caption,b,caption,x,y,size,size)
  end
end

local function draw(m,parent,w,h)
  if type(parent.classPool)~="table" then parent.classPool={} end
  local pool,n=parent.classPool,0
  if type(parent.classesTitle)~="table" then
    parent.classesTitle=Skin.text(parent,"pgTitle",paper)
    parent.classesHint=Skin.text(parent,"pgBody",muted)
  end
  local small=w<1100 or h<650
  local gutter=small and 5 or 10
  local intro=small and 37 or 55
  local title=small and 220 or 264
  Skin.font(parent.classesTitle,"pgTitle",small and 21 or 27)
  label(parent.classesTitle,parent,m.title,gutter,0,title,intro,"LEFT")
  label(parent.classesHint,parent,m.subtitle,gutter+title,0,w-title-gutter*2,intro,"LEFT")
  w,h=w-2*gutter,h-intro-gutter
  local left=math.max(small and 210 or 265,floor(w*(small and .25 or .22)))
  local top=small and 32 or 54
  parent.classesGrid=parent.classesGrid or Skin.rect(parent,rule)
  box(parent.classesGrid,parent,gutter,intro,w,h)
  local row
  local function cell(x,y,cw,ch,shade,action,tip)
    n=n+1
    local p=control(parent,pool,n)
    p.action,p.tip=action,tip
    p.row,p.shade=row,shade
    if row then row[#row+1]=p end
    box(p.button,parent,x+gutter,y+intro,cw-1,ch-1)
    p.focus=p.focus or Skin.rect(p.button,gold,"BACKGROUND",-1)
    box(p.focus,p.button,-1,-1,cw+1,ch+1)
    call(p.focus,"Hide")
    Skin.font(p.text,"pgBody",small and 13 or 16)
    Skin.fill(p.bg,shade)
    call(p.button,"EnableMouse",action~=nil or tip~=nil)
    call(p.text,"Hide")
    for _,key in ipairs({"sub","badge","icon","ring"}) do call(p[key],"Hide") end
    return p
  end
  local function edge(i) return left+floor((w-left)*i/#m.classes) end
  local function line(i) return top+floor((h-top)*i/#m.races) end
  local first=cell(0,0,left,top,head)
  label(first.text,first.button,"Race",8,0,left-12,top-1,"LEFT")
  for j,c in ipairs(m.classes) do
    local x,cw=edge(j-1),edge(j)-edge(j-1)
    local p=cell(x,0,cw,top,head,c.action,c.name)
    label(p.text,p.button,c.name,0,0,cw-1,top-1)
  end
  for i,r in ipairs(m.races) do
    row={}
    local y,ch=line(i-1),line(i)-line(i-1)
    local size=math.min(small and 32 or 48,ch-6)
    local pad=floor((ch-size)/2)
    local shade=i%2==0 and even or odd
    local p=cell(0,y,left,ch,shade,r.action,r.name.." · "..(WC.SIDE[r.side] or ""))
    local b=p.button
    local inset=small and 7 or 12
    emblem(p,inset,pad,size,r.icon,r.initials)
    p.badge=pic(b,p.badge,crest[r.side],left-inset-18,floor((ch-18)/2),18)
    p.sub=p.sub or Skin.text(b,"small",muted)
    Skin.font(p.sub,"small",small and 11 or 13)
    local x=size+2*inset
    local width=left-x-inset-22
    local start=r.icon and ch>=35 and r.start
    local ty=floor((ch-33)/2)
    label(p.text,b,r.name,x,start and ty or 0,width,start and 18 or ch-1,"LEFT")
    if start then label(p.sub,b,start,x,ty+18,width,15,"LEFT") end
    for j,c in ipairs(m.classes) do
      local entry=r.cells[c.id]
      local cx,cw=edge(j-1),edge(j)-edge(j-1)
      local slot=cell(cx,y,cw,ch,shade,entry.action,entry.tip)
      emblem(slot,floor((cw-size)/2),pad,size,entry.icon,initials(c.name),entry.mine,not entry.action)
    end
  end
  for i=n+1,#pool do call(pool[i].button,"Hide") end
end

local blue,green={.42,.72,1},{.35,.78,.42}
local function beginRace(parent)
  if type(parent.raceUI)~="table" then parent.raceUI={buttons={},texts={},fills={}} end
  local ui=parent.raceUI
  ui.b,ui.t,ui.f=0,0,0
  call(ui.map,"Hide")
  return ui
end
local function finishRace(ui)
  for i=ui.b+1,#ui.buttons do call(ui.buttons[i].button,"Hide") end
  for i=ui.t+1,#ui.texts do call(ui.texts[i],"Hide") end
  for i=ui.f+1,#ui.fills do call(ui.fills[i],"Hide") end
end

drawRace=function(m,parent,w,h)
  local ui=beginRace(parent)
  local compact=w<1240 or h<825
  local left=math.floor(w*(compact and .33 or .30))
  local x,right=left+10,w-left-10
  local function fill(px,py,pw,ph,color)
    ui.f=ui.f+1
    local f=ui.fills[ui.f] or Skin.rect(parent,color,"BACKGROUND")
    ui.fills[ui.f]=f
    Skin.fill(f,color)
    box(f,parent,px,py,pw,ph)
  end
  local function text(value,px,py,pw,ph,role,ink,wrap)
    ui.t=ui.t+1
    local t=ui.texts[ui.t] or Skin.text(parent,"pgBody")
    ui.texts[ui.t]=t
    Skin.font(t,role or "pgBody")
    Skin.ink(t,ink or paper)
    call(t,"SetWordWrap",wrap or false)
    call(t,"SetJustifyV",wrap and "TOP" or "MIDDLE")
    label(t,parent,value,px,py,pw,ph,"LEFT")
  end
  local function button(px,py,pw,ph,action,tip,shade)
    ui.b=ui.b+1
    local p=control(parent,ui.buttons,ui.b)
    p.action,p.tip,p.spell=action,tip,nil
    box(p.button,parent,px,py,pw,ph)
    if shade then Skin.fill(p.bg,shade) call(p.bg,"Show") else call(p.bg,"Hide") end
    call(p.text,"Hide")
    call(p.icon,"Hide")
    for _,key in ipairs({"shadow","ring","tile","caption"}) do call(p[key],"Hide") end
    call(p.button,"EnableMouse",action~=nil or tip~=nil)
    return p
  end
  local function choice(c,px,py,size)
    local p=button(px,py,size,size,c.action,c.label)
    emblem(p,0,0,size,c.icon,initials(c.label),c.selected or c.value)
    return size
  end
  -- The character column remains visible when switching compact tabs.
  fill(0,0,left,h,head)
  local pad,size=12,compact and 46 or 62
  local face=button(pad,pad,size,size,nil,m.title,odd)
  emblem(face,0,0,size,m.icon,initials(m.title))
  local nx=pad+size+10
  local long=#m.title>13
  text(m.title,nx,10,left-nx-(long and 5 or 88),27,long and "pgHead" or "pgTitle")
  local badge=button(nx,37,16,16,nil,m.subtitle)
  badge.icon=pic(badge.button,badge.icon,crest[m.side],0,0,16)
  text(m.subtitle or "Race",nx+21,37,left-nx-111,18,"pgBody",muted)
  local navY=long and 35 or 12
  for _,dir in ipairs({-1,1}) do
    local target=m.races[m.position+dir]
    local b=button(left+(dir<0 and -91 or -30),navY,23,22,target and target.action,target and target.label)
    label(b.text,b.button,dir<0 and "<" or ">",0,0,23,22)
    Skin.ink(b.text,target and paper or muted)
  end
  text(m.position.." / "..#m.races,left-65,navY,40,22,"small",muted)
  local y=pad+size+9
  local function fact(key,value,px,pw,action)
    text(value,px,y,pw,20,"pgHead",action and blue or paper)
    text(key,px,y+20,pw,16,"small",muted)
    if action then button(px,y,pw,36,action,value) end
  end
  local col=left-24-(m.raceQuests and 173 or 114)
  fact("Start",m.start or "Unknown",pad,col,m.map and {kind="place",id=m.map})
  fact("Classes",#m.classes,pad+col,52)
  fact("Traits",#m.rows,pad+col+52,43)
  if m.raceQuests then fact("Race quests",m.raceQuests,pad+col+95,78) end
  y=y+46
  fill(pad,y,left-pad*2,1,muted)
  text("Playable classes",pad,y+6,left-24,21,"pgHead")
  local d=compact and 28 or 36
  for i,c in ipairs(m.classes) do choice(c,pad+(i-1)*(d+4),y+32,d) end
  y=y+42+d
  fill(pad,y,left-pad*2,1,muted)
  text("Compare races",pad,y+6,left-24,21,"pgHead")
  local px=pad
  y=y+32
  for _,c in ipairs(m.races) do
    if px+d>left-pad then px=pad y=y+d+5 end
    px=px+choice(c,px,y,d)+4
  end
  y=y+d+10
  if m.capital and m.capital.id then
    text("Capital",pad,y,60,21,"small",muted)
    text(m.capital.name,pad+60,y,left-85,21,"pgBody",blue)
    button(pad,y,left-24,21,{kind="place",id=m.capital.id},m.capital.name)
  end
  local function section(title,count,sx,sy,sw,sh)
    fill(sx,sy,sw,sh,head)
    if compact then return sy+8,sh-16 end
    text(title.."  "..count,sx+10,sy+5,sw-20,23,"pgHead")
    return sy+32,sh-38
  end
  local function traits(sy,sh)
    if compact then sh=math.min(sh,16+math.max(1,#m.rows)*58) end
    local top,room=section("Traits",#m.rows,x,sy,right,sh)
    local cols=compact and 1 or 2
    local cw=floor((right-12)/cols)
    local rh=math.min(83,floor(room/math.max(1,math.ceil(#m.rows/cols))))
    if #m.rows==0 then text("No racial traits recorded.",x+10,top,right-20,22) end
    for i,t in ipairs(m.rows) do
      local tx,ty=x+8+((i-1)%cols)*cw,top+floor((i-1)/cols)*rh
      local b=button(tx,ty,cw-6,rh-1,t.action,t.tip)
      b.spell=t.spell
      local img=NS.WikiPage.icon(t.icon)
      local side=math.min(38,rh-5)
      b.icon=pic(b.button,b.icon,img and img.file or "Interface\\Icons\\INV_Misc_QuestionMark",0,2,side)
      local offset=side>0 and side+8 or 0
      local width=cw-offset-12
      text(t.label,tx+offset,ty,width-(t.cooldown and 120 or 0),19,"pgBody",blue)
      if t.cooldown then text(t.cooldown,tx+offset+width-118,ty,118,19,"small",muted) end
      if rh>=36 then text(t.description,tx+offset,ty+19,width,rh-19,"pgSub",paper,true) end
    end
  end
  local function classes(sy,sh)
    local top,room=section("Classes",#m.classes,x,sy,right,sh)
    local width=right-16
    local starts={6,compact and 94 or 120,floor(width*.365),floor(width*.60),width}
    for i,s in ipairs({"Class","Armor","Starting weapons","Trainable weapons"}) do
      text(s,x+8+starts[i],top,starts[i+1]-starts[i]-3,18,"small",muted)
    end
    local reserved,weights=0,{}
    for i,c in ipairs(m.classes) do
      local longest=math.max(#c.gear[1]*1.5,#c.gear[2]*1.5,#c.gear[3])
      weights[i]=math.ceil(longest/(compact and 34 or 56))+1
      reserved=reserved+weights[i]
    end
    local used=0
    for i,c in ipairs(m.classes) do
      local ty=top+20+floor((room-21)*used/reserved)
      used=used+weights[i]
      local rh=top+20+floor((room-21)*used/reserved)-ty
      fill(x+8,ty,width,rh-1,i%2==0 and even or odd)
      local tip={c.label}
      local b=button(x+8,ty,width,rh-1,c.action,tip)
      b.icon=pic(b.button,b.icon,c.icon,4,3,16)
      text(c.label,x+32,ty+2,starts[2]-20,18,"pgBody",blue)
      for j,gear in ipairs(c.gear) do
        tip[#tip+1]=gear~="" and gear or "Unknown"
        text(tip[#tip],x+8+starts[j+1],ty+2,starts[j+2]-starts[j+1]-5,rh-3,"pgSub",paper,true)
      end
    end
  end
  local function reputation(sx,sy,sw,sh)
    local top,room=section("Starting reputation",#m.rep,sx,sy,sw,sh)
    local rh=math.min(28,floor(room/math.max(1,#m.rep)))
    if #m.rep==0 then text("No race-specific standings recorded.",sx+10,top,sw-20,22) end
    for i,r in ipairs(m.rep) do
      local ty=top+(i-1)*rh
      local p=r.progress
      local value=NS.Wiki.num(p.within).." / "..NS.Wiki.num(p.cap)
      local start=floor(sw*.4)
      fill(sx+8,ty,sw-16,rh-1,i%2==0 and even or odd)
      text(r.label,sx+12,ty,start-13,rh-1,"pgBody")
      text(p.standing,sx+start,ty,67,rh-1,"pgSub",r.base>=3000 and green or gold)
      local length=sw-start-181
      if length>0 then
        fill(sx+start+70,ty+floor(rh/2),length,4,odd)
        fill(sx+start+70,ty+floor(rh/2),math.max(1,floor(length*p.within/math.max(1,p.cap))),4,green)
      end
      text(value,sx+sw-106,ty,100,rh-1,"pgSub")
      button(sx+8,ty,sw-16,rh-1,r.action,{r.label,p.standing.."  "..value})
    end
  end
  local function starts(sx,sy,sw,sh)
    local top,room=section("First quests",#m.quests.." of "..m.total,sx,sy,sw,sh)
    if #m.quests==0 then text("No starting quests recorded.",sx+10,top,sw-20,22) return end
    local mw=math.max(NS.Map.MIN_W,floor(sw*(compact and .30 or .39)))
    if not ui.map then
      ui.map=CreateFrame("Button",nil,parent)
      -- Embedded thumbnails leave map activation to the owning panel.
      ui.map:SetScript("OnClick",function()
        Skin.tipHide()
        if ui.questMap then NS.WikiMap.show(ui.questMap) end
      end)
      ui.map:SetScript("OnEnter",function(b)
        Skin.tipShow(b,{"Show starting zone on map","Numbers group nearby quests."})
      end)
      ui.map:SetScript("OnLeave",function() Skin.tipHide() end)
    end
    ui.questMap=m.questMap
    box(ui.map,parent,sx+7,top,mw,room)
    if not NS.WikiMap.thumb(ui.map,m.questMap) then
      call(ui.map,"Hide")
      mw=0
    end
    local qx,qw=sx+mw+12,sw-mw-19
    local gw=compact and qw>=336 and floor(qw*.37) or 0
    if room>=#m.quests*16+20 then
      text("Level",qx+19,top,36,18,"small",muted)
      text("Quest",qx+56,top,qw-gw-58,18,"small",muted)
      if gw>0 then text("Giver",qx+qw-gw,top,gw,18,"small",muted) end
      top,room=top+20,room-20
    end
    local rh=math.min(26,floor(room/#m.quests))
    for i,r in ipairs(m.quests) do
      local ty=top+(i-1)*rh
      fill(qx,ty,qw,rh-1,i%2==0 and even or odd)
      text(r.level or "?",qx+22,ty,26,rh-1,"small",muted)
      text(r.label,qx+56,ty,qw-gw-58,rh-1,"pgSub")
      local b=button(qx,ty,qw-gw,rh-1,r.action,{r.label,r.status,r.giver})
      local size=math.min(16,rh-2)
      local file=r.state=="done" and "Interface\\Buttons\\UI-CheckBox-Check" or NS.WikiQuest.stateIcon(r)
      b.icon=pic(b.button,b.icon,file,2,floor((rh-size)/2),size)
      if r.state~="open" and r.state~="done" and r.state~="ready" and r.state~="active" then
        call(b.icon,"SetVertexColor",.52,.52,.52,1)
      end
      if gw>0 and r.giver then
        text(r.giver,qx+qw-gw,ty,gw-4,rh-1,"pgSub",blue)
        button(qx+qw-gw,ty,gw,rh-1,r.giverAction,r.giver)
      end
    end
  end
  if compact then
    local tw=floor(right/#m.sections)
    for i,sec in ipairs(m.sections) do
      local tx=x+(i-1)*tw
      local active=m.active==sec.label
      text(sec.label.."  "..sec.count,tx+7,0,tw-10,26,"pgBody",active and paper or muted)
      if active then fill(tx,27,tw-5,2,gold) end
      button(tx,0,tw-4,29,sec.action,sec.label)
    end
    if m.active=="Traits" then traits(33,h-33)
    elseif m.active=="Classes" then classes(33,h-33)
    elseif m.active=="Reputation" then reputation(x,33,right,h-33)
    else starts(x,33,right,h-33) end
  else
    local a=math.max(166,floor(h*.213))
    local b=math.max(230,floor(h*.375))
    traits(0,a)
    classes(a+9,b)
    local bottom=a+b+18
    local mid=floor((right-9)*.43)
    reputation(x,bottom,mid,h-bottom)
    starts(x+mid+9,bottom,right-mid-9,h-bottom)
  end
  finishRace(ui)
end

function C.build(ctx)
  local tabs=ctx.kind=="race" and {{label="Classes and races",action={kind="classes"}}} or nil
  local unavailable={title="Classes and races",empty=WC.MISSING,tabs=tabs}
  if not CD.has() then return unavailable end
  local player=NS.env() or {}
  if ctx.kind=="race" then
    local r=CD.race(ctx.id)
    return r and detail(r,player,tabs,ctx) or unavailable
  end
  local m=matrix(player)
  if m.count==0 then return unavailable end
  m.subtitle="Select a race for traits or a class icon to preview a playable combination."
  m.ownHeader=true
  m.customKey="classes"
  m.custom=function(parent,w,h) draw(m,parent,w,h) end
  return m
end
NS.Redesign.register("Classes",C.build)
