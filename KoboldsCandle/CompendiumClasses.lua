-- The chooser and class header share the Forever compatibility data and
-- portraits. Only the two preview IDs live on the current chooser visit.
local NS = KoboldsCandleNS
local Skin, CD, WC = NS.Skin, NS.WikiClassData, NS.WikiClass
local call, floor = Skin.call, math.floor
local C = {}
NS.CompendiumClasses = C

local function pair(r,c)
  return {kind="class",id=c.id,variant="race:"..r.id}
end

-- UiTextureAtlasMember. The two Skyborne poses follow the two faction
-- portraits in the study, without guessing the player's own appearance.
local raceAtlas={
  [1]="raceicon128-human-male",[2]="raceicon128-orc-male",[3]="raceicon128-dwarf-male",
  [4]="raceicon128-nightelf-male",[5]="raceicon128-undead-male",[6]="raceicon128-tauren-male",
  [7]="raceicon128-gnome-male",[8]="raceicon128-troll-male",
  [95]="raceicon128-skyborne-female-c60",[96]="raceicon128-skyborne-male-c60",
}
local function portrait(r)
  local name=raceAtlas[r.id]
  if name and Skin.atlasOk(name) then return {atlas=name} end
  if WC.PORTRAIT[r.file] then return WC.raceIcon(r) end
end
C.portrait=portrait

local function startZone(id)
  local name,map=WC.startText(id)
  -- Forever has no race_start row for either Skyborne. Use the known
  -- starting zone, leaving starting classes, coordinates and NPCs absent.
  if not name and (id==95 or id==96) then
    return "Zephras Isle",2521
  end
  return name,map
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
  local start,map=startZone(r.id)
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

local function nameOrder(a,b) return a.name<b.name end
function C.raceOrder(a,b)
  if a.side~=b.side then return (a.side or "")<(b.side or "") end
  return a.name<b.name
end
function C.playableClasses()
  local list={}
  for _,c in ipairs(CD.classes()) do
    if #CD.racesOfClass(c.id)>0 then list[#list+1]=c end
  end
  table.sort(list,nameOrder)
  return list
end

local function matrix(player)
  local m={title="Classes and races",classes=C.playableClasses(),races={},count=0}
  for _,r in ipairs(CD.races()) do
    local start,map=startZone(r.id)
    local row={id=r.id,name=r.name,icon=portrait(r),initials=initials(r.name),side=r.side,
      start=start,map=map,action={kind="race",id=r.id},cells={}}
    local allowed={}
    for _,c in ipairs(CD.classesOfRace(r)) do allowed[c.id]=true end
    for _,c in ipairs(m.classes) do
      local mine=player.raceId==r.id and player.classId==c.id
      local target=allowed[c.id] and pair(r,c)
      if target then m.count=m.count+1 end
      row.cells[c.id]={action=target,mine=mine}
    end
    m.races[#m.races+1]=row
  end
  table.sort(m.races,C.raceOrder)
  return m
end

-- Reuse controls across resizes and visits. Positions are relative to the
-- custom body below the shell's header, never to the outer window.
local paper, muted, gold={.93,.87,.76},{.67,.60,.48},{.96,.76,.31}
local odd,even,head={.065,.055,.047},{.09,.077,.065},{.16,.13,.10}
local metal,shadow={.43,.34,.20},{.025,.021,.018}
local crest={A="Interface\\Icons\\pvpcurrency-honor-alliance",H="Interface\\Icons\\pvpcurrency-honor-horde"}
local function factionIcon(side)
  local atlas="ui-character-info-honor-icon-"..(side=="A" and "alliance" or "horde").."-c60-2x"
  if Skin.atlasOk(atlas) then return {atlas=atlas} end
  return crest[side]
end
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
  p.hover=hl
  call(hl,"SetAllPoints",b)
  call(p.bg,"SetAllPoints",b)
  call(b,"SetScript","OnClick",function()
    if p.action then Skin.tipHide() NS.Redesign.activate(p.action) end
  end)
  call(b,"SetScript","OnEnter",function()
    p.hovered=true
    local tooltip=rawget(_G,"GameTooltip")
    if p.spell and tooltip and type(tooltip.SetSpellByID)=="function" and call(tooltip,"SetOwner",b,"ANCHOR_RIGHT") then
      local ok,result=call(tooltip,"SetSpellByID",p.spell)
      if ok and result~=false then p.tooltip=tooltip call(tooltip,"Show") return end
    end
    if p.tip then Skin.tipShow(b,type(p.tip)=="table" and p.tip or {p.tip}) end
  end)
  function p.leave()
    if p.pressed then p.press(false) end
    if not p.hovered then return end
    p.hovered=nil
    if p.tooltip then call(p.tooltip,"Hide") p.tooltip=nil else Skin.tipHide() end
  end
  function p.release()
    p.leave()
    p.action,p.tip,p.spell=nil,nil,nil
  end
  call(b,"SetScript","OnLeave",p.leave)
  call(b,"SetScript","OnHide",p.leave)
  pool[n]=p
  return p
end

local function pic(b,old,file,x,y,size,alpha)
  if not file then call(old,"Hide") return old end
  local t=old or b:CreateTexture(nil,"ARTWORK")
  if type(file)=="table" and file.atlas then
    call(t,"SetAtlas",file.atlas)
  else
    call(t,"SetTexture",file)
    call(t,"SetTexCoord",.07,.93,.07,.93)
  end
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
  p.icon=pic(b,p.icon,file,x+rim,y+rim,size-2*rim,locked and .42 or 1)
  if file then
    call(p.icon,"SetDesaturated",locked or false)
    call(p.caption,"Hide")
  else
    p.caption=p.caption or Skin.text(b,"small",muted)
    label(p.caption,b,caption,x,y,size,size)
  end
end

-- Reuse this order when switching classes in the detail banner too.
local function compatibleRace(m,r,c,side)
  if r and r.side==side and r.cells[c.id].action then return r end
  for _,v in ipairs(m.races) do
    if v.side==side and v.cells[c.id].action then return v end
  end
end
local function classRace(m,r,c)
  return compatibleRace(m,r,c,r.side) or compatibleRace(m,nil,c,r.side=="H" and "A" or "H")
end
function C.classTarget(rid,c)
  local m=matrix({})
  for _,r in ipairs(m.races) do
    if r.id==rid then
      local nextRace=classRace(m,r,c)
      if nextRace then return pair(nextRace,c) end
    end
  end
  return {kind="class",id=c.id}
end

local function selection(m,ctx,player)
  local state=ctx.state or {}
  local races,classes={},{}
  for _,r in ipairs(m.races) do races[r.id]=r end
  for _,c in ipairs(m.classes) do classes[c.id]=c end
  local function race(r,c)
    if not (c and r.cells[c.id].action) then
      for _,v in ipairs(m.classes) do if r.cells[v.id].action then c=v break end end
    end
    return r,c
  end
  local function commit(r,c)
    state.rosterRace,state.rosterClass=r.id,c.id
    m.race,m.class,m.open=r,c,pair(r,c)
  end
  local me,job=races[player.raceId],classes[player.classId]
  m.me=me and job and (me.name.." "..job.name)
  m.playerRace=me
  commit(race(races[state.rosterRace] or me or m.races[1],classes[state.rosterClass] or job))
  function m.select(kind,id)
    local r,c=m.race,m.class
    if kind=="class" then
      if not classes[id] then return end
      c=classes[id]
      r=classRace(m,r,c)
    elseif kind=="race" and races[id] then r,c=race(races[id],c)
    elseif kind=="side" then
      if r.side==id then return end
      r=compatibleRace(m,nil,c,id)
      if not r then for _,v in ipairs(m.races) do if v.side==id then r,c=race(v,c) break end end end
    elseif kind=="me" and me and job then r,c=race(me,job) end
    if not r or not c or (r==m.race and c==m.class) then return end
    commit(r,c)
    if ctx.refresh then ctx.refresh() end
  end
end

-- Four native TalentFrame tiles per illustration, ordered BL, BR, TL, TR.
local art={[1]=136981,[2]=136916,[3]=136896,[4]=136936,[5]=136924,[7]=136956,[8]=136908,[9]=136969,[11]=136876}
local hue={[1]={.82,.63,.46},[2]={.98,.61,.8},[3]={.67,.86,.47},[4]={1,.91,.4},[5]={.97,.94,.88},
  [7]={.25,.55,1},[8]={.39,.83,1},[9]={.68,.57,1},[11]={1,.52,.18}}
local sideHue={A={.25,.62,1},H={1,.27,.16}}
local fade="Interface\\AddOns\\KoboldsCandle\\Art\\fade.tga"

-- Keep the bevel and its mouse-down travel on the icon, leaving the
-- enclosing target and name in place. Optional masks fail square.
local function mask(parent,t,file)
  local ok,m=call(parent,"CreateMaskTexture")
  if not ok or not m then return end
  local set,accepted=call(m,"SetTexture",file,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
  if not set or accepted==false then return end
  call(m,"SetAllPoints",t)
  call(t,"AddMaskTexture",m)
end

local function layer(p,key,depth,sub,clip)
  if not p[key] then
    p[key]=p.button:CreateTexture(nil,depth,nil,sub)
    if clip then mask(p.button,p[key],clip) end
  end
  return p[key]
end

local function halo(p,x,y,d,color)
  if not color then call(p.glow,"Hide") return end
  local t=layer(p,"glow","BACKGROUND",-3)
  t:SetTexture(3189555) -- neutral Glow128 from the client's UI manifest
  t:SetVertexColor(unpack(color))
  local spread=p.kind=="class" and .64 or .50
  box(t,p.button,x-d*spread,y-d*spread,d*(1+2*spread),d*(1+2*spread))
  t:SetAlpha(.87)
end

-- A soft light behind a picked name, in the colour of what was picked (P5-029).
-- Sized from the text as the client measures it, so it follows the real font.
local function nameGlow(p,left,middle,align,color)
  if not color then call(p.nameGlow,"Hide") return end
  local t=layer(p,"nameGlow","BACKGROUND",-4)
  t:SetTexture(3189555) -- the same neutral Glow128 as the halo
  t:SetVertexColor(unpack(color))
  local tw=Skin.textWidth(p.text,"pgBody")
  local gw,gh=tw*1.7+26,58
  box(t,p.button,align=="CENTER" and left-gw/2 or left-(gw-tw)/2,middle-gh/2,gw,gh)
  t:SetAlpha(.7)
end

local function classButton(p,c,size,active,enabled)
  local b=p.button
  local d=active and floor(size*1.09+.5) or size
  local x,y=floor((b:GetWidth()-d)/2),active and 4-floor((d-size)/2) or 9
  p.kind,p.id,p.active,p.compatible="class",c.id,active,enabled
  halo(p,x,y,d,active and hue[c.id])
  local bevel=2922105 -- Common-IconMask
  local foot=layer(p,"foot","BORDER",-3,bevel)
  local rim=layer(p,"rim","BORDER",-2,bevel)
  local shine=layer(p,"shine","BORDER",-1,bevel)
  local inset=layer(p,"inset","BORDER",0,bevel)
  local icon=layer(p,"icon","ARTWORK",0,bevel)
  Skin.fill(foot,shadow)
  Skin.fill(rim,not enabled and {.26,.26,.26} or active and {.98,.64,.16} or {.65,.42,.17})
  shine:SetTexture(fade)
  shine:SetVertexColor(1,.93,.66,enabled and .77 or .12)
  Skin.fill(inset,shadow)
  local atlas="classicon-"..c.name:lower()
  if Skin.atlasOk(atlas) then icon:SetAtlas(atlas)
  else icon:SetTexture(Skin.CLASS_FILE[c.id]) end
  call(icon,"SetDesaturated",not enabled)
  function p.press(down)
    p.pressed=down
    local top=y+(down and 3 or 0)
    box(foot,b,x-5,y-3,d+10,d+13)
    box(rim,b,x-4,top-4,d+8,d+8)
    box(shine,b,x-4,top-4,d+8,d+8)
    box(inset,b,x-2,top-2,d+4,d+4)
    box(icon,b,x,top,d,d)
    icon:SetAlpha((enabled and 1 or .61)*(down and .7 or 1))
  end
  p.press(false)
  b:SetScript("OnMouseDown",function() p.press(true) end)
  b:SetScript("OnMouseUp",function() p.press(false) end)
  Skin.font(p.text,"pgBody",size>64 and 18 or 14)
  Skin.ink(p.text,active and hue[c.id] or enabled and paper or {.65,.62,.59})
  local ty=size+(size>64 and 27 or 19)
  label(p.text,b,c.name,0,ty,b:GetWidth(),23)
  nameGlow(p,b:GetWidth()/2,ty+11,"CENTER",active and hue[c.id])
end

local function face(p,r,x,y,size,rim,dim)
  local clip=130924 -- TempPortraitAlphaMask
  local back=layer(p,"back","BORDER",-2,clip)
  Skin.fill(back,shadow)
  box(back,p.button,x-3,y-3,size+6,size+7)
  local border=layer(p,"border","BORDER",-1,clip)
  Skin.fill(border,rim)
  box(border,p.button,x-2,y-2,size+4,size+4)
  local icon=layer(p,"icon","ARTWORK",0,clip)
  pic(p.button,icon,r.icon,x,y,size,dim and .6 or 1)
  call(icon,"SetDesaturated",dim or false)
  if not r.icon then
    p.initials=p.initials or Skin.text(p.button,"small",paper)
    label(p.initials,p.button,r.initials,x,y,size,size)
  else call(p.initials,"Hide") end
end

local function reducedMotion()
  local cv=rawget(_G,"C_CVar")
  local read=cv and cv.GetCVarBool or rawget(_G,"GetCVarBool")
  if type(read)~="function" then return false end
  for _,name in ipairs({"reducedMotion","motionSickness"}) do
    local ok,on=pcall(read,name)
    if ok and (on==true or on==1 or on=="1") then return true end
  end
  return false
end

-- Time stays with the pooled body. Resize and repaint keep any active
-- transition in progress. A hidden or freshly reopened chooser never pops.
local function motion(parent,side,crest,race,size)
  if rawget(parent,"side") and parent.side~=side then parent.pop=0 end
  parent.side=side
  if reducedMotion() then
    parent.pop=nil
    parent:SetScript("OnUpdate",nil)
    return
  end
  local function tick(_,dt)
    parent.phase=((rawget(parent,"phase") or 0)+dt)%2.7
    race.glow:SetAlpha(.79+.19*math.sin(parent.phase*math.pi*2/2.7))
    if rawget(parent,"pop") then
      local t=math.min(1,(parent.pop+dt)/.46)
      local grow=size*.09*math.sin(t*math.pi)
      box(crest.icon,crest.button,-grow,-grow,size+2*grow,size+2*grow)
      if t<1 then parent.pop=t*.46 else parent.pop=nil end
    end
  end
  tick(nil,0)
  parent:SetScript("OnUpdate",tick)
end

local function scene(panel,cid,rid,w,h)
  local b=panel.button
  local base=cid==7 and rid==96 and 136948 or art[cid]
  local ink={.06,.112,.177}
  Skin.fill(panel.bg,ink)
  panel.bg:Show()
  if not panel.frame then
    panel.frame=Skin.edge(b,metal)
    for _,top in ipairs({true,false}) do
      for _,left in ipairs({true,false}) do
        local corner=(top and "TOP" or "BOTTOM")..(left and "LEFT" or "RIGHT")
        local function accent(x,y,width,height)
          local t=Skin.rect(b,gold,"OVERLAY")
          t:SetPoint(corner,b,corner,left and x or -x,top and -y or y)
          t:SetSize(width,height)
        end
        accent(5,5,12,1)
        accent(5,5,1,12)
        accent(8,8,3,3)
      end
    end
  end
  local half=floor((w-2)/2)
  local top=math.min(h,half)
  local lower=h-top
  for i=1,4 do
    local t=layer(panel,"tile"..i,"ARTWORK",0)
    local height=i<=2 and top or lower
    if height>0 and base then
      local x=(i-1)%2*half
      t:SetTexture(base+(i+1)%4)
      t:SetTexCoord(0,1,0,math.min(1,height/half))
      box(t,b,x+1,i<=2 and 1 or 1+top,i%2==1 and half or w-2-half,height)
    else t:Hide() end
  end
  local wash=layer(panel,"wash","ARTWORK",1)
  wash:SetTexture(fade)
  wash:SetTexCoord(0,1,1,0)
  wash:SetVertexColor(unpack(ink))
  box(wash,b,1,1+floor(h*.46),w-2,h-floor(h*.46))
end

local function draw(m,parent,w,h)
  local pool=rawget(parent,"classPool")
  if not pool then
    pool={}
    parent.classPool=pool
    parent:SetScript("OnHide",function()
      parent:SetScript("OnUpdate",nil)
      parent.side,parent.pop=nil,nil
      for _,p in ipairs(pool) do p.release() end
    end)
    parent.warm=parent:CreateTexture(nil,"BACKGROUND")
    parent.warm:SetTexture(fade)
    parent.warm:SetVertexColor(.19,.135,.087,.91)
  end
  box(parent.warm,parent,0,0,w,h)
  local compact=w<1100 or h<675
  local pad=compact and 8 or 18
  local n=0
  local function button(x,y,width,height,action,tip,title,ink)
    n=n+1
    local p=control(parent,pool,n)
    p.leave()
    p.action,p.tip=action,tip
    box(p.button,parent,x,y,width,height)
    p.bg:Hide()
    p.hover:Hide()
    Skin.ink(p.text,ink or paper)
    label(p.text,p.button,title,0,0,width,height)
    p.button:EnableMouse(action~=nil or tip~=nil)
    return p
  end
  local function title(x,y,width,text)
    local p=button(x,y,width,35,nil,nil,text)
    Skin.font(p.text,"pgTitle",compact and 20 or 30)
    p.text:SetJustifyH("LEFT")
    return p
  end
  local header=compact and 0 or 11
  title(pad,header,194,"Classes")
  local mine=button(w-pad-321,header,321,32,m.me and function() m.select("me") end,m.me,
    "My character   |cffffeed4"..(m.me or "Unknown").."|r",muted)
  mine.kind="me"
  Skin.font(mine.text,"pgBody",compact and 13 or 15)
  mine.text:SetJustifyH("RIGHT")
  if m.playerRace then
    local tw=Skin.textWidth(mine.text,"pgBody")
    face(mine,m.playerRace,math.max(1,282-tw),3,26,metal)
  else
    for _,k in ipairs({"back","border","icon","initials"}) do call(mine[k],"Hide") end
  end
  local margin=compact and pad or pad-6
  local step=(w-2*margin)/9
  local size=compact and 49 or 93
  local classTop=compact and 35 or 69
  for i,c in ipairs(m.classes) do
    local p=button(margin+(i-1)*step,classTop-2,step,size+48,function() m.select("class",c.id) end,c.name)
    classButton(p,c,size,c==m.class,m.race.cells[c.id].action~=nil)
  end
  local y=classTop+size+(compact and 44 or 73)
  local left=floor(w*.585)
  title(pad,y,150,"Races")
  local pitch=(h-y-(compact and 40 or 90))/6
  local d=math.min(74,floor(pitch*.82))
  local cd=math.min(84,floor(pitch*.93))
  local first=y+(compact and 33 or 68)+pitch/2
  local activeCrest,activeRace
  -- Each side is a column of portraits with the names to their right; the pair sits in the middle of its half.
  local gap=compact and 8 or 13
  local nameW=math.max(60,math.min(compact and 150 or 190,floor(left/2-d-gap-2*pad)))
  for i,side in ipairs({"A","H"}) do
    local center=left*(i-1)/2+(left/2-(d+gap+nameW))/2+d/2 + (i==1 and pad*.25 or -pad*.25)
    local color=sideHue[side]
    local active=m.race.side==side
    local b=button(center-cd/2,first-cd/2,cd,cd,function() m.select("side",side) end,WC.SIDE[side])
    b.kind,b.id,b.active="side",side,active
    b.icon=pic(b.button,b.icon,factionIcon(side),0,0,cd)
    halo(b,0,0,cd,active and color)
    if active then activeCrest=b end
    local row=0
    for _,r in ipairs(m.races) do
      if r.side==side then
        row=row+1
        local p=button(center-d/2,first+row*pitch-d/2,d+gap+nameW,d,function() m.select("race",r.id) end,
          {r.name,r.start or "Starting zone unknown"})
        local enabled=r.cells[m.class.id].action~=nil
        p.kind,p.id,p.active,p.compatible="race",r.id,r==m.race,enabled
        halo(p,0,0,d,p.active and color)
        face(p,r,0,0,d,p.active and color or enabled and metal or {.23,.23,.23},not enabled)
        Skin.font(p.text,"pgBody",compact and 13 or 16)
        Skin.ink(p.text,p.active and {1,.97,.9} or enabled and paper or {.65,.62,.59})
        label(p.text,p.button,r.name,d+gap,0,nameW,d,"LEFT")
        nameGlow(p,d+gap,d/2,"LEFT",p.active and color)
        if p.active then activeRace=p end
      end
    end
  end
  motion(parent,m.race.side,activeCrest,activeRace,cd)
  local width=w-left-pad
  local bottom=h-pad-(compact and 148 or 254)
  local panel=button(left,y,width,h-y-pad,nil)
  scene(panel,m.class.id,m.race.id,width,bottom-y)
  local inset=compact and 13 or 36
  local x=left+inset
  local nameY=bottom+(compact and 6 or 18)
  local portraitSize=compact and 36 or 54
  local selected=button(x,nameY+(compact and 3 or 9),portraitSize,portraitSize,m.race.action,m.race.name)
  face(selected,m.race,0,0,portraitSize,metal)
  local textX=x+portraitSize+13
  local content=width-2*inset
  local textW=content-portraitSize-13
  local color=hue[m.class.id]
  local class=string.format("|cff%02x%02x%02x%s|r",floor(color[1]*255),floor(color[2]*255),floor(color[3]*255),m.class.name)
  local name=title(textX,nameY,textW,m.race.name.." "..class)
  local long=#m.race.name>13
  Skin.font(name.text,"pgTitle",compact and (long and 18 or 22) or (long and 27 or 35))
  label(name.text,name.button,m.race.name.." "..class,0,0,textW,compact and 23 or 36,"LEFT")
  local zone=m.race.start or "Starting zone unknown"
  local place=m.race.map and {kind="place",id=m.race.map}
  local start=button(textX,nameY+(compact and 24 or 41),textW,21,place,zone)
  start.kind,start.id="place",m.race.map
  start.icon=pic(start.button,start.icon,factionIcon(m.race.side),0,1,18)
  Skin.font(start.text,"pgBody",compact and 13 or 16)
  Skin.ink(start.text,place and {.42,.72,1} or muted)
  label(start.text,start.button,zone..(place and " >" or ""),24,0,textW-24,21,"LEFT")
  local specStep=(content+math.max(0,content-440)/2)/3
  for i,t in ipairs(CD.trees(m.class.id)) do
    local span=math.min(specStep,content-(i-1)*specStep)
    local p=button(x+(i-1)*specStep,bottom+(compact and 58 or 113),span,43,nil,t.name)
    local icon=compact and 24 or 36
    p.border=p.border or Skin.rect(p.button,metal,"BORDER")
    box(p.border,p.button,-1,(42-icon)/2-1,icon+2,icon+2)
    p.icon=pic(p.button,p.icon,t.icon,0,(42-icon)/2,icon)
    Skin.font(p.text,"pgBody",compact and 12 or 16)
    local gap=icon+5
    label(p.text,p.button,t.name,gap,1,span-gap,20,"LEFT")
    p.role=p.role or Skin.text(p.button,"small",muted)
    Skin.font(p.role,"small",compact and 11 or 15)
    label(p.role,p.button,NS.CompendiumBanner.roles[t.id] or "",gap,21,span-gap,18,"LEFT")
  end
  local sideName=long and "Skyborne" or m.race.name
  for i,caption in ipairs({"Open "..m.class.name.."  >","View "..sideName.." traits"}) do
    local bw=math.min(158,(content-12)/2)
    local p=button(x+(i-1)*(bw+12),h-pad-(compact and 43 or 74),bw,compact and 31 or 41,
      i==1 and m.open or m.race.action,caption,caption)
    p.kind=i==1 and "open" or "traits"
    p.bg:Show() p.hover:Show()
    Skin.fill(p.bg,i==1 and {.24,.115,.035} or odd)
    local gleam=layer(p,"gleam","BORDER",-1)
    gleam:SetTexture(fade)
    gleam:SetVertexColor(.93,.62,.21,i==1 and .39 or .09)
    box(gleam,p.button,1,1,bw-2,p.button:GetHeight()-2)
    if not p.edge then p.edge=Skin.edge(p.button,i==1 and gold or metal) end
    Skin.font(p.text,"pgBody",compact and 13 or 15)
  end
  for i=n+1,#pool do pool[i].release() pool[i].button:Hide() end
end

local blue,green={.42,.72,1},{.35,.78,.42}
local function beginRace(parent)
  if type(parent.raceUI)~="table" then
    parent.raceUI={buttons={},texts={},fills={}}
    parent:SetScript("OnHide",function()
      local ui=parent.raceUI
      ui.questMap=nil
      for _,p in ipairs(ui.buttons) do p.release() end
    end)
  end
  local ui=parent.raceUI
  ui.b,ui.t,ui.f,ui.questMap=0,0,0,nil
  call(ui.map,"Hide")
  return ui
end
local function finishRace(ui)
  for i=ui.b+1,#ui.buttons do
    ui.buttons[i].release()
    call(ui.buttons[i].button,"Hide")
  end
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
    p.leave()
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
  badge.icon=pic(badge.button,badge.icon,factionIcon(m.side),0,0,16)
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
  text("Race traits",pad,y+6,left-24,21,"pgHead")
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
      ui.map:SetScript("OnHide",function() Skin.tipHide() end)
    end
    ui.questMap=m.questMap
    box(ui.map,parent,sx+7,top,mw,room)
    if not NS.WikiMap.thumb(ui.map,m.questMap) then
      call(ui.map,"Hide")
      mw=0
    end
    local qx,qw=sx+mw+12,sw-mw-19
    local gw=qw>=336 and floor(qw*.37) or 0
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
      text(r.level==-1 and "Scales" or r.level or "?",qx+19,ty,36,rh-1,"small",muted)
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
  selection(m,ctx,player)
  m.ownHeader=true
  m.customKey="classes"
  m.custom=function(parent,w,h) draw(m,parent,w,h) end
  return m
end
NS.Redesign.register("Classes",C.build)
