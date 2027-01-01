-- The quest hub and both entrances to a zone share one chain directory.
-- A visit keeps only filter values, IDs and offsets. Maps and their pins
-- belong to the visible frame and are rebound on each change of context.
local N=KoboldsCandleNS
local D={}
N.CompendiumQuestDiscovery=D
local S,W=N.Skin,N.WikiQuest
local min,max,floor=math.min,math.max,math.floor
local ivory,gold,dim={.96,.91,.82},{1,.81,.45},{.71,.63,.52}
local blue,green={.39,.73,1},{.53,.86,.5}
local dark,zebra,selected,bar={.06,.049,.042},{.085,.072,.063},{.23,.16,.08},{.15,.117,.081}

function D.zoneKey(env)
  local map=env.map
  if not map then return end
  local key=N.WikiPlaceData.dungeonOf(map) or "m"..map
  if not N.WikiPlaceData.hidden(key) and N.DB.zone(key,W.side(env)) then return key end
end

local function number(value)
  return value and N.Wiki.num(value) or "?"
end
local function chainsLink(key,id)
  return {kind="questTrees",id=key,variant=id and ("step:"..id)}
end

local function byZone(key,env)
  local zone=key and not W.placeHidden(key) and N.DB.zone(key,W.side(env))
  if not zone then return {} end
  local groups=W.zoneGroups(key,zone,env,true)
  local chains=N.CompendiumQuestDetail.chainList(groups,env)
  for _,c in ipairs(chains) do c.action=chainsLink(key,c.key) end
  return chains,zone
end

-- Use a quest ID only to find a featured story. The live graph supplies
-- every name, branch, count, level range, XP amount and progress value.
function D.feature(id,env)
  local q=W.linkedQuest(id,env)
  if not q then return end
  local z=W.zoneOf(q,env)
  -- The Horde journal files this quest under the Plaguelands even
  -- though its pickup and the rest of the home leg are in Tirisfal.
  if id==5511 then z=N.DB.zone("m1420",W.side(env)) or z end
  if not z or not z.key or W.placeHidden(z.key) or q.side and q.side~=env.side then return end
  local groups=W.zoneGroups(z.key,{quests={id},kind=z.kind,map=z.map},env,true)
  for _,c in ipairs(N.CompendiumQuestDetail.chainList(groups,env,id)) do
    for _,node in ipairs(c.nodes) do
      if node.id==id then
        c.action=chainsLink(z.key,c.key)
        c.location=z.name
        return c
      end
    end
  end
end

-- Endgame progress also offers other factions' starting quests. Preserve
-- both quest links, and use the browser's whole-chain totals for each row.
function D.board(ctx,v)
  local env=W.env()
  local section=ctx.model.sections and ctx.model.sections[1]
  if not section or section.loading then return end
  v.columns={{label="Quest chain",width=3.2},{label="Starts with",width=3.5},
    {label="Progress",width=1.1},{label="Who",width=1.65},{label="Total XP",width=1},{label="XP left",width=1}}
  v.rows={}
  for i,row in ipairs(section.rows or {}) do
    local q=W.linkedQuest(row.lastId,env)
    local other=q and q.side and q.side~=env.side
    local e=env
    if other then
      e={}
      for k,value in pairs(env) do e[k]=value end
      e.side=q.side
    end
    local c=D.feature(row.lastId,e)
    local progress=c and (c.progressKnown and c.doneCount.." of "..c.count or "Unknown") or row.done or "Unknown"
    local text=c and c.name or row.last
    local firstId=c and c.start or row.firstId
    local first=c and c.nodes[1].name or row.first
    local tip={text,"First quest  ·  "..first,"Final quest  ·  "..row.last,row.group.."  ·  "..row.who}
    if row.zones then tip[#tip+1]=row.zones end
    if c and c.inLog then tip[#tip+1]="In your log" end
    v.rows[i]={label=text,action=c and not other and c.action or {kind="quest",id=row.lastId},
      cells={first,progress,row.who,number(c and c.totalXP),number(c and c.remainingXP)},
      cellActions={[1]={kind="quest",id=firstId},[2]={kind="quest",id=row.lastId}},
      tip=table.concat(tip,"\n")}
  end
  v.subtitle=#v.rows.." chains  ·  XP at level "..(env.level or "?").."  ·  ? Unknown"
end

local function progress(q,env)
  if not (env.log and env.log[q.id]) then return end
  if env.log[q.id]=="ready" then return "Ready to turn in",1 end
  if env.log[q.id]=="failed" then return "Failed" end
  local info
  for _,o in ipairs(W.guideProgress(q,env,W.counts(q.id))) do
    if not o.done and o.have and o.need and o.need>0 then
      return o.have.." / "..o.need,min(1,o.have/o.need),o.name
    end
    if o.text and not o.done then info=info or o.text end
  end
  return info or "In log"
end

local function place(o,p,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",p,"TOPLEFT",floor(x),-floor(y))
  o:SetSize(max(1,floor(w)),max(1,floor(h)))
  o:Show()
end
local function leave(b)
  if b.hovered then b.hovered=nil S.tipHide() end
  if b.pin then b.pin(false) end
end
local function control(p,key,x,y,w,h,bg,action,tip)
  local pool=rawget(p,"questPool") or {}
  p.questPool=pool
  local b=pool[key]
  if not b then
    b=CreateFrame("Button",nil,p)
    pool[key]=b
    b.labels={}
    b.fill=S.rect(b,dark)
    b.fill:SetAllPoints(b)
    b.hilite=S.rect(b,gold,"HIGHLIGHT",0,.11)
    b.hilite:SetAllPoints(b)
    b:SetScript("OnEnter",function(self)
      self.hovered=true
      if self.pin then self.pin(true) end
      if self.tip then S.tipShow(self,self.tip) end
    end)
    b:SetScript("OnLeave",leave)
    b:SetScript("OnHide",function(self)
      leave(self)
      self.action,self.tip,self.pin=nil,nil,nil
    end)
    b:SetScript("OnClick",function(self)
      leave(self)
      if self.action then N.Redesign.activate(self.action) end
    end)
  end
  leave(b)
  b.action,b.tip,b.pin=action,tip,nil
  if action then b.hilite:Show() else b.hilite:Hide() end
  for _,f in ipairs(b.labels) do f:Hide() end
  if b.progress then b.progress:Hide() end
  if b.track then b.track:Hide() end
  if b.questPool and b.questPool.giver then b.questPool.giver:Hide() end
  S.fill(b.fill,bg)
  place(b,p,x,y,w,h)
  return b
end
local function word(b,i,text,x,w,colour,role,align,y,h)
  local f=b.labels[i] or S.text(b,"line")
  b.labels[i]=f
  S.font(f,role or "line")
  S.ink(f,colour or ivory)
  f:SetJustifyH(align or "LEFT")
  f:SetWidth(0)
  N.Panel.fitText(f,text,w-3)
  place(f,b,x,y or 0,w,h or b:GetHeight())
end
local function title(p,key,y,w,h,name,link,action)
  local b=control(p,key,0,y,w,h,dark,action,action and {link or name,name})
  local width=link and min(floor(w*.38),#link*8+25) or 0
  word(b,1,name,9,w-width-15,ivory,h>=35 and "zone" or "pgHead")
  if link then word(b,2,link,w-width-5,width,blue,"line","RIGHT") end
end

-- Each independently scrolling panel paints only its visible rows.
-- Positions are row indices, so changing density keeps the same top record.
local function scrollList(p,key,y,w,h,step,rows,state,empty,draw)
  local frame=rawget(p,key)
  if not frame then
    frame=CreateFrame("Frame",nil,p)
    p[key]=frame
    S.rect(frame,dark):SetAllPoints(frame)
    frame:EnableMouseWheel(true)
    frame.grip=N.CompendiumShell.scrollThumb(frame,function() return frame.top end,function(start,delta)
      frame.paint(floor(start+delta*frame.limit/frame.range+.5))
    end)
    frame:SetScript("OnMouseWheel",function(self,d) self.paint(self.top-d*(self.visible>5 and 3 or 1)) end)
    frame:SetScript("OnHide",function(self) self.paint=nil end)
  end
  place(frame,p,0,y,w,h)
  local visible=max(1,floor(h/step))
  local limit=max(0,#rows-visible)
  frame.visible,frame.limit=visible,limit
  local width=w-(limit>0 and 9 or 0)
  local function paint(top,restore)
    top=min(limit,max(0,top))
    frame.top=top
    -- When a wider viewport can show the entire list, retain the saved
    -- offset for the next compact layout until the reader scrolls.
    if not restore then state[key]=top end
    local n=min(visible,#rows-top)
    if n==0 then
      local b=control(frame,1,0,0,width,step,dark)
      word(b,1,empty,9,width-16,dim)
      n=1
    else
      for i=1,n do
        local row=rows[top+i]
        local bg=row.heading and bar or row.selected and selected or (top+i)%2==0 and zebra or dark
        local b=control(frame,i,0,(i-1)*step,width,step,bg,row.action,row.tip)
        draw(b,row,width,step)
      end
    end
    for i=n+1,#frame.questPool do frame.questPool[i]:Hide() end
    if limit>0 then
      local size=max(16,floor(h*visible/#rows))
      frame.range=max(1,h-size)
      place(frame.grip,frame,w-8,top*frame.range/limit,7,size)
    else frame.grip:Hide() end
  end
  frame.paint=paint
  paint(state[key] or 0,true)
  return frame
end

-- Preserve WikiMap's real pin groups and hit targets. Label the busiest
-- pickups first and leave a point unlabelled if both sides are occupied.
local function pinLabels(host,marks,choose)
  local thumb=N.WikiMap.thumbOf(host)
  local over=thumb and thumb.over
  if not over then return end
  local view=thumb.m:View()
  local names,used,boxes,pins={},{},{},{}
  for _,mark in ipairs(marks) do names[mark.id]=mark.location end
  for i,pin in ipairs(thumb.pins or {}) do
    local marker=thumb.marks[i]
    if pin.px and marker then
      local x,y=view.x+pin.px,view.y+pin.py
      boxes[#boxes+1]={x-14,y-14,x+14,y+14}
      if names[pin.id] then pins[#pins+1]={x=x,y=y,pin=pin,name=names[pin.id]} end
      if pin.count==1 then marker.fs:SetText("!") end
    end
  end
  table.sort(pins,function(a,b)
    if a.pin.count~=b.pin.count then return a.pin.count>b.pin.count end
    return a.pin.id<b.pin.id
  end)
  local function clear(x,y,w)
    if x<0 or x+w>host:GetWidth() or y<view.y or y+22>view.y+view.h then return end
    for _,r in ipairs(boxes) do
      if x<r[3] and x+w>r[1] and y<r[4] and y+22>r[2] then return end
    end
    return true
  end
  local n=0
  for _,a in ipairs(pins) do
    if not used[a.name] then
      local width=min(162,#a.name*6+17)
      local x,y=a.x+16,a.y-11
      if not clear(x,y,width) then x=a.x-16-width end
      if clear(x,y,width) then
        used[a.name]=true
        boxes[#boxes+1]={x-2,y-2,x+width+2,y+24}
        n=n+1
        local b=control(over,n,x,y,width,22,dark,function() choose(a.pin) end,{a.pin.tip})
        word(b,1,a.name,5,width-9,ivory,"line","CENTER")
        if n>=(view.w>460 and 6 or 3) then break end
      end
    end
  end
  for i=n+1,#(over.questPool or {}) do over.questPool[i]:Hide() end
end
local function mapPanel(p,y,w,h,map,marks,choose,rows)
  local host=rawget(p,"localMap")
  if not host then
    host=CreateFrame("Frame",nil,p)
    p.localMap=host
    host:SetScript("OnHide",function(self)
      if self.release then self.release() self.release=nil end
    end)
  end
  if host.release then host.release() host.release=nil end
  if map then
    place(host,p,0,y,w,h)
    local spec={map=map}
    N.WikiMap.embed(spec,marks,{},"Quests")
    if N.WikiMap.thumb(host,spec) then
      if p.questPool.fallback then p.questPool.fallback:Hide() end
      host.release=N.CompendiumPlaces.bind(host,choose,rows)
      pinLabels(host,marks,choose)
      return
    end
  end
  host:Hide()
  local b=control(p,"fallback",0,y,w,h,zebra,{kind="questProgress",variant="zone"})
  word(b,1,"Map unavailable. Browse quests by zone >",7,w-14,blue,"body","CENTER")
end

local function questLink(id) return {kind="quest",id=id} end
local function zoneLink(key)
  if key then return {kind="quests",variant=key} end
  return {kind="questProgress",variant="zone"}
end
local function nearby(towns,spot)
  if not (spot and spot.x and spot.y) then return end
  local best,distance=nil,25
  for _,t in ipairs(towns or {}) do
    if t.x and t.y then
      local d=(spot.x-t.x)^2+(spot.y-t.y)^2
      if d<distance then best,distance=t.name,d end
    end
  end
  return best
end
local function annotate(c,env,map,towns)
  local q=c.nodes[1].q
  local giver=q and W.people(q.starts,env,map)[1]
  local spot=giver and giver.spot
  local town=spot and spot.map==map and nearby(towns,spot)
  c.note=c.location or (c.origin and ("From "..c.origin)) or town or c.giver
  local count=c.unequalPaths and "Quest count varies" or (map and c.localCount.." here of " or "")..c.count.." quests"
  c.tip={c.name,count.."  ·  Levels "..c.levels,
    "Total XP  "..number(c.totalXP).."    XP left  "..number(c.remainingXP),
    c.progressKnown and c.doneCount.." completed" or "Completion unknown"}
  if c.giver then c.tip[#c.tip+1]="Starts with "..c.giver end
  if c.origin then c.tip[#c.tip+1]="Starts in "..c.origin end
end
local function chainCells(b,c,w,h,localCount)
  if c and c.heading then
    word(b,1,c.heading,9,w*.6,gold,"body")
    word(b,2,c.location,w*.6,w*.4-10,dim,"line","RIGHT")
    return
  end
  local xp=w>=550 and 84 or 64
  local count=w>=550 and 71 or 55
  local x=w-8-2*xp-count-54
  if not c then
    word(b,1,"Quest chain",9,x-10,dim)
    word(b,2,"Levels",x,53,dim,"line","RIGHT")
    word(b,3,localCount and "Here" or "Quests",x+54,count,dim,"line","RIGHT")
    word(b,4,"Total XP",x+54+count,xp,dim,"line","RIGHT")
    word(b,5,"XP left",x+54+count+xp,xp,blue,"line","RIGHT")
    return
  end
  word(b,1,c.name,9,x-10,c.inLog and green or ivory,"pgBody","LEFT",0,c.note and h/2 or h)
  if c.note then word(b,2,c.note,9,x-10,dim,"line","LEFT",h/2,h/2) end
  word(b,3,c.levels,x,53,ivory,"line","RIGHT")
  if c.unequalPaths then word(b,4,"Varies",x+54,count,dim,"line","RIGHT")
  elseif localCount then
    word(b,4,c.localCount.." here",x+54,count,ivory,"line","RIGHT",0,h/2)
    word(b,5,"of "..c.count,x+54,count,dim,"line","RIGHT",h/2,h/2)
  else word(b,4,c.count,x+54,count,ivory,"line","RIGHT") end
  word(b,6,number(c.totalXP),x+54+count,xp,ivory,"line","RIGHT")
  word(b,7,number(c.remainingXP),x+54+count+xp,xp,blue,"line","RIGHT")
end
local function elsewhereLink(key)
  return {kind="questTrees",id=key,variant="elsewhere"}
end
local function originRow(b,r,w,h)
  local x=w>=530 and floor(w*.48) or w-67
  word(b,1,r.name,9,x-10,ivory,"pgBody",nil,0,w>=530 and h or h/2)
  if w>=530 then word(b,2,r.origin,x,w-70-x,dim)
  else word(b,2,r.origin,9,x-10,dim,"line","LEFT",h/2,h/2) end
  word(b,3,r.localCount.." here >",w-69,63,blue,"line","RIGHT")
end
local function chainPanel(ctx,v,key,env,rows,away)
  local localCount=away~=nil
  v.customKey=localCount and "zoneChains" or "featuredChains"
  v.custom=function(p,w,h)
    local small=ctx.small or h<520
    local head,step,band,foot=small and 29 or 46,small and 34 or 43,small and 22 or 28,small and 25 or 35
    local heading=localCount and "Quest chains  ·  "..#rows or "Featured chains"
    title(p,"chains",0,w,head,heading,localCount and "Browse chains >" or "Browse all chains >",chainsLink(key))
    local tip={"XP at level "..(env.level or "?"),"Total XP counts the whole chain, including other zones.",
      "XP left excludes completed quests.","? means the award, branch or progress is unknown."}
    local extra=0
    if localCount and #away>0 then
      extra=small and band or (band+min(#away,3)*34)
      local y=h-extra-foot
      title(p,"away",y,w,band,"Starts elsewhere  ·  "..#away,"See all >",elsewhereLink(key))
      if not small then scrollList(p,"originList",y+band,w,extra-band,34,away,ctx.state,"",originRow)
      elseif p.originList then p.originList:Hide() end
    elseif localCount and p.questPool.away then
      p.questPool.away:Hide()
      if p.originList then p.originList:Hide() end
    end
    local room=h-head-band-foot-extra
    local scrollBar=#rows*step>room
    chainCells(control(p,"columns",0,head,w,band,bar,nil,tip),nil,w-(scrollBar and 9 or 0),band,localCount)
    local list=scrollList(p,"chainList",head+band,w,room,step,rows,ctx.state,"No chains recorded here.",function(b,c,width,rh)
      chainCells(b,c,width,rh,localCount)
    end)
    local b=control(p,"footer",0,h-foot,w,foot,dark,zoneLink(),tip)
    word(b,1,"XP at level "..(env.level or "?").."    ·    ? Unknown",9,w-142,dim)
    word(b,2,"Explore by zone >",w-137,130,blue,"line","RIGHT")
    if not localCount then
      v.onKey=function(key)
        if key=="ENTER" then
          for i=list.top+1,#rows do if rows[i].action then ctx.activate(rows[i].action) break end end
        else list.paint(list.top+(key=="UP" and -1 or 1)) end
      end
    end
  end
end

-- Each ID names a real starting point in a class line. The additional
-- faction-specific entries are used for the opposite-faction classes.
local classSeed={[1]=8423,[2]=8414,[3]=8151,[4]=8234,[5]=8255,[7]=8410,[8]=8251,[9]=8419,[11]=9052}
local function features(env,chains,zone)
  local out,seen={},{}
  local function feature(id)
    if not id then return end
    local c=D.feature(id,env)
    if c then annotate(c,env) end
    return c
  end
  local function group(name,location,choices)
    local heading={heading=name,location=location}
    for _,c in ipairs(choices) do
      if c and not seen[c.key] then
        if heading then out[#out+1]=heading heading=nil end
        seen[c.key]=true
        out[#out+1]=c
      end
    end
  end
  local cls=env.classId or env.class
  local first=feature(cls==2 and env.side=="H" and 97175 or cls==7 and env.side=="A" and 97168 or classSeed[cls])
  if first then
    first.note=first.location..(#first.roots>1 and "  ·  Choose a starting quest" or first.giver and "  ·  "..first.giver or "")
    group("Class quests",first.location,{first})
  end
  local keys={}
  for _,id in ipairs({env.side=="H" and 4903 or 4182,3801,7044,env.side=="H" and 5511 or 5505,4742}) do
    local c=feature(id)
    if c and (id==4903 or id==4182) then
      c.note=W.sideWord(env.side).."  ·  Start in "..(c.origin or c.location)
    end
    keys[#keys+1]=c
  end
  group("Attunements & keys","Dungeons and raids",keys)
  local stories={}
  for _,c in ipairs(chains) do if c.inLog then stories[#stories+1]=c end end
  for _,c in ipairs(chains) do if #stories<3 and not c.inLog then stories[#stories+1]=c end end
  group("World stories",zone and zone.name,stories)
  return out
end

-- A quest can be live before its records arrive in the installed pack.
-- Keep both entrances linked to the same log entry in that case.
function D.liveEntry(id,env)
  if W.questHidden(id,env) or N.Model.notInGameHidden(id,env) then return end
  local name=N.Names.quest(id,env.side) or W.questName(id,env)
  local progress=env.log[id]=="ready" and "Ready to turn in" or env.log[id]=="failed" and "Failed" or "In log"
  return {key=id,label=name,note="Live quest log",here=false,progress=progress,
    action=function() N.CompendiumMap.open(nil,id) end,tip={name,"Open the live quest log","XP unknown"}}
end
local function resumed(env,key,chains)
  local rows,here={},0
  for id in pairs(env.log or {}) do
    local q=W.linkedQuest(id,env)
    if q and not W.questHidden(id,env) then
      local z=W.zoneOf(q,env)
      local localQuest=z and z.key==key or false
      local text,ratio,objective=progress(q,env)
      local c
      for _,story in ipairs(chains) do if story.byId[id] then c=story break end end
      local name=W.questName(id,env,q)
      local note=c and c.name or (z and z.name) or "Quest #"..id
      if localQuest then here=here+1 end
      local xp=N.Xp.at(q,env.level)
      rows[#rows+1]={key=id,label=name,level=q.level and q.level>0 and q.level or env.level,
        note=note,progress=text,ratio=ratio,here=localQuest,xp=xp,action=questLink(id),q=q,
        tip={name,note,(objective and objective.."  " or "")..(text or ""),number(xp).." XP"}}
    elseif not q then
      rows[#rows+1]=D.liveEntry(id,env)
    end
  end
  table.sort(rows,function(a,b)
    if a.here~=b.here then return a.here end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
  return rows,here
end
local function resumeRow(b,r,w,h)
  local width=min(150,floor(w*.25))
  local x=w-90-width
  word(b,1,r.level or "?",5,29,gold,"pgBody","CENTER")
  word(b,2,r.label,39,x-45,ivory,"pgBody","LEFT",0,h/2)
  word(b,3,r.note,39,x-45,dim,"line","LEFT",h/2,h/2)
  word(b,4,r.progress,x,width,ivory,"line","LEFT",0,h-(r.ratio and 7 or 0))
  if r.ratio then
    if not b.track then b.track=S.rect(b,bar,"BORDER") b.progress=S.rect(b,gold,"ARTWORK") end
    place(b.track,b,x,h*.72,width-8,4)
    if r.ratio>0 then place(b.progress,b,x,h*.72,(width-8)*r.ratio,4) end
  elseif b.track then b.track:Hide() end
  word(b,5,number(r.xp).." XP >",w-90,84,blue,"line","RIGHT")
end

local function addMark(marks,id,name,spot,map,number,location)
  if not (map and spot and spot.map==map and N.WikiMap.validPoint(spot.x,spot.y,100)) then return end
  marks[#marks+1]={id=id,name=name,tip=name,x=spot.x,y=spot.y,number=number or #marks+1,location=location}
  return true
end
-- Reuse just the last visible zone while typing or resizing. Character
-- events invalidate the graph, including level and completion updates.
-- No visit, control or mutable filtered list is retained in this cache.
local recent
local function zoneData(key,env)
  local version=W.version()
  local hidden=KoboldDB and KoboldDB.hidden
  if version and recent and recent.key==key and recent.version==version and recent.character==env.key
    and recent.level==env.level and recent.side==env.side and recent.class==(env.classId or env.class)
    and recent.visible==env.showNotInGame and recent.hidden==hidden and recent.log==env.log
    and recent.done==env.done and recent.source==env.doneSrc then
    return recent.chains,recent.zone,recent.away,recent.towns
  end
  local chains,zone=byZone(key,env)
  local towns=zone and zone.map and N.WikiPlaceData.towns(zone.map)
  local away={}
  for _,c in ipairs(chains) do
    annotate(c,env,zone.map,towns)
    if c.origin then away[#away+1]=c end
  end
  recent={key=key,version=version,character=env.key,level=env.level,side=env.side,class=env.classId or env.class,
    visible=env.showNotInGame,hidden=hidden,log=env.log,done=env.done,source=env.doneSrc,
    chains=chains,zone=zone,away=away,towns=towns}
  return chains,zone,away,towns
end
function D.home(ctx,v,env)
  local key=D.zoneKey(env)
  local chains,zone,away,towns=zoneData(key,env)
  local log,here=resumed(env,key,chains)
  local map=zone and zone.map
  local marks,travel={},{}
  for _,r in ipairs(log) do
    if r.q and r.here and map then
      local targets=env.log[r.key]=="ready" and W.people(r.q.ends,env,map) or W.objectiveRows(r.q,env,map)
      for _,target in ipairs(targets) do
        if addMark(marks,r.key,r.label,target.spot,map,nil,nearby(towns,target.spot) or target.name) then break end
      end
    end
  end
  for _,id in ipairs(zone and zone.quests or {}) do
    local q=map and W.linkedQuest(id,env)
    if q and N.Rules.state(q,env)=="open" then
      local who=W.people(q.starts,env,map)[1]
      if who then addMark(marks,id,W.questName(id,env,q),who.spot,map,nil,nearby(towns,who.spot) or who.name) end
    end
  end
  -- The browser lists all origins. Home only suggests pickups the current
  -- character can actually take before arriving in this zone.
  for _,c in ipairs(away) do
    if not c.localStart and not c.inLog then
      for _,r in ipairs(c.roots) do
        if r.q and N.Rules.state(r.q,env)=="open" then travel[#travel+1]=c break end
      end
    end
  end
  local function selectPin(pin)
    if pin.count==1 then return ctx.activate(questLink(pin.id)) end
    ctx.activate(zoneLink(key))
    local current=N.Wiki.current()
    if current and current.kind=="quests" and current.variant==key then
      local visit=N.Wiki.visit()
      visit.redesign=visit.redesign or {}
      visit.redesign.camp=pin.group
      ctx.refresh()
    end
  end
  v.zoneKey,v.chains,v.resumables,v.away,v.marks=key,chains,log,away,marks
  v.travel=travel
  v.subtitle=zone and zone.name.."  ·  "..here.." in your log here" or "Browse quests and chains"
  recent.features=recent.features or features(env,chains,zone)
  v.rows=recent.features
  v.filter.change=function(value)
    ctx.state.text=value
    if value~="" then N.Wiki.setTab("all") else ctx.refresh() end
  end
  v.sidePanel={key="questHome",fraction=.47,draw=function(p,w,h)
    local small=ctx.small or h<520
    local head,step,foot=small and 27 or 44,small and 35 or 52,small and 25 or 35
    local count=max(1,min(#log,small and 2 or 3))
    local y=head+count*step
    title(p,"log",0,w,head,"In your log  ·  "..#log,"My log >",{kind="quests",tab="log"})
    scrollList(p,"resumeList",head,w,count*step,step,log,ctx.state,"No quests in your log.",resumeRow)
    title(p,"zone",y,w,head,zone and zone.name or "Current zone",key and "Zone quests >" or "Explore >",zoneLink(key))
    y=y+head
    local extra=#travel>0 and (small and 34 or 37*min(#travel,3)) or 0
    local height=h-y-extra-foot-(#away>0 and foot or 0)
    mapPanel(p,y,w,height,map,marks,selectPin,log)
    y=y+height
    if #away>0 then
      title(p,"travel",y,w,foot,extra>0 and "Before you travel" or "Other starting zones","Starts elsewhere >",elsewhereLink(key))
    elseif p.questPool.travel then p.questPool.travel:Hide() end
    if extra>0 then scrollList(p,"awayList",y+foot,w,extra,small and 34 or 37,travel,ctx.state,"",originRow)
    elseif p.awayList then p.awayList:Hide() end
    local b=control(p,"browse",0,h-foot,w,foot,dark,zoneLink())
    word(b,1,"Browse zones >",9,w-18,blue,"line","LEFT")
    local a=control(p,"map",w-128,h-foot,128,foot,dark,{kind="quests",tab="map"})
    word(a,1,"Quest map >",3,118,blue,"line","RIGHT")
  end}
  chainPanel(ctx,v,key,env,v.rows)
  return v
end

-- Givers, objectives and hand-ins share the quest ID. Changing layer
-- changes the pins, never the destination or progress of a quest.
local function zoneRows(v,env,map,towns,state)
  local rows,marks,places,seen={},{},{},{}
  local layer=state.questLayer or "starts"
  for _,row in ipairs(v.rows) do
    local rec=row.record
    local id=rec and rec.id or row.key
    local q=rec and rec.q or W.linkedQuest(id,env)
    if q then
      local who=W.people(q.starts,env,map)[1]
      local giver=who and who.name or rec and rec.starts or "Unknown"
      local name=W.questName(id,env,q)
      local status=rec and row.cells[4] or row.cells[1]
      local inLog=env.log and env.log[id]
      if inLog then
        local text=progress(q,env)
        status=inLog=="ready" and "Ready" or inLog=="failed" and "Failed" or text
      end
      local xp=N.Xp.at(q,env.level)
      local spots
      if layer=="objectives" then spots=W.objectiveRows(q,env,map)
      elseif layer=="ends" then spots=W.people(q.ends,env,map)
      else spots={who} end
      local info={key=id,label=name,level=q.level==-1 and env.level or q.level,giver=giver,
        giverLink=who and who.link,action=row.action,status=status,inLog=inLog,xp=xp,source=row}
      local include=not state.questPlace
      local tip={name.."  #"..id,"Starts with "..giver,status.."  ·  "..number(xp).." XP"}
      for _,person in ipairs(spots) do
        local spot=person.spot
        if spot and spot.map==map then
          local town=nearby(towns,spot)
          if town and not seen[town] then seen[town]=true places[#places+1]=town end
          if town and town==state.questPlace then include=true end
          if not state.questPlace or state.questPlace==town then
            local caption=name.."  ·  "..(person.name or "Unknown")
            if addMark(marks,id,caption,spot,map,#rows+1,town or person.name) then
              info.number=#rows+1
              tip[#tip+1]=(town and "Near "..town.."  ·  " or "")..string.format("%.1f, %.1f",spot.x,spot.y)
            end
          end
        end
      end
      if include then
        info.tip=tip
        rows[#rows+1]=info
      end
    end
  end
  table.sort(places)
  if not state.localSort then
    local rank={Ready=1,Available=3,Locked=4,Completed=6,Done=6,Ineligible=7}
    table.sort(rows,function(a,b)
      local ax=rank[a.status] or a.inLog and 2 or 5
      local bx=rank[b.status] or b.inLog and 2 or 5
      if ax~=bx then return ax<bx end
      local al,bl=a.level or 999,b.level or 999
      if al~=bl then return al<bl end
      if a.label~=b.label then return a.label<b.label end
      return a.key<b.key
    end)
  end
  return rows,marks,places
end

local function zoneColumns(w)
  local level,status,xp=34,max(86,floor(w*.18)),max(49,floor(w*.09))
  local rest=w-level-status-xp-9
  local quest=floor(rest*.59)
  return {level,quest,rest-quest,status,xp}
end
local function zoneRow(b,r,w,h)
  local cols=zoneColumns(w)
  local x=cols[1]+cols[2]+5
  b.pin=r.onHover
  word(b,1,r.level or "?",5,cols[1],gold)
  word(b,2,r.label,5+cols[1],cols[2]-4,ivory,"pgBody")
  if r.giverLink then
    local giver=control(b,"giver",x,0,cols[3],h,{0,0,0,0},r.giverLink,{"View "..r.giver,unpack(r.tip)})
    S.call(giver.fill,"SetAlpha",0)
    word(giver,1,r.giver,0,cols[3]-2,blue)
    giver.pin=r.onHover
  else
    if b.questPool and b.questPool.giver then b.questPool.giver:Hide() end
    word(b,3,r.giver,x,cols[3]-2,dim)
  end
  word(b,4,r.status,x+cols[3],cols[4],r.inLog and green or r.status=="Available" and gold or dim)
  word(b,5,number(r.xp),w-5-cols[5],cols[5],blue,"line","RIGHT")
end
local function tabs(p,key,y,w,h,items)
  local width=floor(w/#items)
  for i,t in ipairs(items) do
    local b=control(p,key..i,(i-1)*width,y,width-2,h,t.active and selected or bar,t.action,{t.label})
    word(b,1,t.label,2,width-5,t.active and gold or ivory,"line","CENTER")
  end
end
local function zonePanel(ctx,v,key,map,name,rows,marks,places)
  local state=ctx.state
  local function reset()
    state.zoneQuestList,state.camp,state.showPlaces,state.cursor=0,nil,nil,nil
    ctx.refresh()
  end
  local function choose(pin)
    state.camp,state.zoneQuestList,state.cursor=pin.group,0,nil
    ctx.refresh()
  end
  local function setLayer(layer)
    state.questLayer,state.questPlace=layer,nil
    reset()
  end
  local layer=state.questLayer or "starts"
  local layers={
    {label="Quest givers",active=layer=="starts",action=function() setLayer("starts") end},
    {label="Objectives",active=layer=="objectives",action=function() setLayer("objectives") end},
    {label="Turn-ins",active=layer=="ends",action=function() setLayer("ends") end},
    {label=state.showPlaces and "Back to map" or state.questPlace or "All places",active=state.showPlaces or state.questPlace,
      action=function() state.showPlaces=not state.showPlaces ctx.refresh() end},
    {label="Expand >",action=function() N.CompendiumMap.open(key) end},
  }
  local choices={{label="All places",selected=not state.questPlace,action=function() state.questPlace=nil reset() end}}
  for _,city in ipairs(places) do
    choices[#choices+1]={label="Near "..city,selected=city==state.questPlace,action=function() state.questPlace=city reset() end}
  end
  v.layers,v.places=layers,choices
  local filtered={}
  v.rows={}
  for _,r in ipairs(rows) do
    if not state.camp or state.camp[r.key] then
      filtered[#filtered+1]=r
      v.rows[#v.rows+1]=r.source
    end
  end
  v.zoneQuests=filtered
  if ctx.kind=="place" then
    -- Preserve Places' live status filters and its route back to zone facts.
    for _,button in ipairs(v.mapButtons or {}) do
      if button.label~="Quest trees" and button.label~="Quest chains" then v.tabs[#v.tabs+1]=button end
    end
  end
  v.sidePanel={key="questZone",fraction=ctx.small and .5 or .51,draw=function(p,w,h)
    local small=ctx.small or h<520
    local head,step=small and 25 or 34,small and 22 or 27
    local y=0
    if v.filters then tabs(p,"status",y,w,24,v.filters) y=y+27
    else for i=1,6 do if p.questPool and p.questPool["status"..i] then p.questPool["status"..i]:Hide() end end end
    tabs(p,"layer",y,w,head,layers)
    y=y+head+2
    local n=max(3,min(9,floor((h-y-head-23)*.4/step)))
    local mh=max(1,h-y-head-23-n*step)
    if not map then
      -- Journal categories such as Shaman have no geographical surface.
      for i=1,#layers do p.questPool["layer"..i]:Hide() end
      if p.localMap then p.localMap:Hide() end
      if p.questPool.fallback then p.questPool.fallback:Hide() end
      if p.placeList then p.placeList:Hide() end
      y,mh=0,0
      n=floor((h-head-23)/step)
    elseif state.showPlaces then
      if p.localMap then p.localMap:Hide() end
      if p.questPool.fallback then p.questPool.fallback:Hide() end
      scrollList(p,"placeList",y,w,mh,26,choices,state,"No places recorded.",function(b,r,rw)
        word(b,1,r.label,9,rw-19,r.selected and gold or ivory)
      end)
    else
      if p.placeList then p.placeList:Hide() end
      mapPanel(p,y,w,mh,map,marks,choose,rows)
    end
    y=y+mh
    local filteredHere=state.camp or state.questPlace
    local function clear()
      state.questPlace=nil
      reset()
    end
    local label=map and "Quests in "..name or name.." quests"
    title(p,"quests",y,w,head,label.."  ·  "..#filtered,filteredHere and "Show all >" or "All quests >",
      filteredHere and clear or {kind="quests",tab="all"})
    y=y+head
    local cols=zoneColumns(w-(#filtered>n and 9 or 0))
    local x=5
    local order={2,1,3,4}
    for i,label in ipairs({"Lv","Quest","Quest giver","Status","XP"}) do
      local id=order[i]
      local c=id and ctx.kind=="quests" and v.columns[id]
      local b=control(p,"col"..i,x,y,cols[i],23,bar,c and c.action,{c and "Sort by "..label or label})
      word(b,1,c and i~=1 and i~=3 and c.label or label,0,cols[i]-2,dim,"line",i==5 and "RIGHT" or "LEFT")
      x=x+cols[i]
    end
    y=y+23
    if state.cursor and not filtered[state.cursor] then state.cursor=nil end
    if state.cursor then filtered[state.cursor].selected=true end
    local list=scrollList(p,"zoneQuestList",y,w,h-y,step,filtered,state,v.empty or "No matching quests.",zoneRow)
    v.onKey=function(k)
      if #filtered==0 then return end
      if k=="ENTER" then
        -- A live update or wheel scroll can leave the old cursor off screen.
        local at=state.cursor
        if not at or at<=list.top or at>list.top+list.visible then at=list.top+1 end
        local r=filtered[at]
        if r then ctx.activate(r.action) end
      else
        local old=filtered[state.cursor]
        if old then old.selected=nil end
        local delta=k=="PAGEUP" and -list.visible or k=="PAGEDOWN" and list.visible or k=="UP" and -1 or 1
        local to=k=="HOME" and 1 or k=="END" and #filtered or (state.cursor or list.top)+delta
        state.cursor=max(1,min(#filtered,to))
        local r=filtered[state.cursor]
        if r then r.selected=true end
        list.paint(max(state.cursor-list.visible,min(list.top,state.cursor-1)))
      end
    end
    if v.filter then v.filter.navigate=v.onKey end
  end}
end
function D.zone(ctx,v,key,map)
  local env=W.env()
  local chains,zone,away,towns=zoneData(key,env)
  local rows,marks,places=zoneRows(v,env,map,towns,ctx.state)
  v.zoneKey,v.chains,v.away,v.marks=key,chains,away,marks
  v.zoneLabel=zone and zone.name
  zonePanel(ctx,v,key,map,zone and zone.name or "this zone",rows,marks,places)
  chainPanel(ctx,v,key,env,chains,away)
  return v
end
