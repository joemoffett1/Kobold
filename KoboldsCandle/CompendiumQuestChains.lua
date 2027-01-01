-- The browser and single-quest sidebar use the same prerequisite graph,
-- progress and award calculation. The visit stores only IDs and offsets.
local NS = KoboldsCandleNS
local WQ, Rules, Xp = NS.WikiQuest, NS.Rules, NS.Xp
local C = {}
NS.CompendiumQuestChains = C
local min,max,floor=math.min,math.max,math.floor
local function fold(s)
  return (NS.Names and NS.Names.fold(s) or s:lower()) or ""
end
local function number(n) return NS.Wiki.num(n) or "Unknown" end
local function title(n) return n.q and n.q.name or n.name end

-- Named goals can be a subset of a connected component. Welcome to the
-- Jungle opens an unrelated book quest in addition to the three hunts.
-- Attunements end at the actual unlock, before the raid victory quests.
local goals={
  {last=208,shared=583},
  {last=6602},{last=6502},
  -- The two Scholomance paths have separate openers and a common
  -- destination. Earlier watchtower work belongs to the zone story.
  {first=838,last=5511},{first=5533,last=5505},
}
local names={[8413]="Sunken Temple",[6602]="Onyxia Attunement",[6502]="Onyxia Attunement",
  [5511]="Key to Scholomance",[5505]="Key to Scholomance"}
local finales={[208]=true,[592]=true,[3721]=true,[79242]=true,[7046]=true}
local function goalGroups(g)
  local by,groups,claimed={},{},{}
  for _,n in ipairs(g.nodes) do by[n.id]=n end
  for _,goal in ipairs(goals) do
    if by[goal.last] then
      local main={nodes={},key=goal.first or g.key}
      local function include(id)
        if not by[id] or claimed[id] then return end
        claimed[id]=true
        if id~=goal.first then
          for _,before in ipairs(by[id].before) do include(before) end
        end
      end
      include(goal.last)
      for _,n in ipairs(g.nodes) do
        if claimed[n.id]==true then
          main.nodes[#main.nodes+1]=n
          claimed[n.id]=main
        end
      end
      if goal.shared then claimed[goal.shared]=nil end
      groups[#groups+1]=main
    end
  end
  if #groups==0 then return {g} end
  local other={nodes={}}
  for _,n in ipairs(g.nodes) do
    if not claimed[n.id] then
      other.nodes[#other.nodes+1]=n
      if n.id~=583 then other.key=other.key or n.id end
    end
  end
  if other.key then groups[#groups+1]=other end
  return groups
end

-- Some components contain both factions' versions of the same story.
-- A neutral quest can lead to two different hand-ins without an explicit
-- "one of" edge. Keep both routes discoverable, with independent totals.
local function split(group,env)
  local result={}
  local first=env.side=="A" and "A" or "H"
  for _,g in ipairs(goalGroups(group)) do
    local sides,keys={},{}
    for _,n in ipairs(g.nodes) do
      local q=WQ.linkedQuest(n.id,env)
      if q and (q.side=="A" or q.side=="H") then
        sides[n.id]=q.side
        keys[q.side]=keys[q.side] or n.id
      end
    end
    if keys.A and keys.H then
      for _,side in ipairs({first,first=="H" and "A" or "H"}) do
        local route={key=keys[side],side=side,nodes={}}
        for _,n in ipairs(g.nodes) do
          if not sides[n.id] or sides[n.id]==side then route.nodes[#route.nodes+1]=n end
        end
        result[#result+1]=route
      end
    else result[#result+1]=g end
  end
  return result
end

local function idsIn(ids,by)
  local out={}
  for _,id in ipairs(ids or {}) do if by[id] then out[#out+1]=id end end
  return out
end
local function done(id,env)
  if Rules.inLog(env,id) then return false end
  return Rules.isDone(env,id)
end
-- Never add alternatives together. A completed or active path takes
-- precedence. Otherwise equally rewarding choices have a known sum. An
-- unresolved choice between different amounts has no single honest total.
local function choices(s,env)
  local by=s.byId
  -- Some alternative quests pay the same amount, but only one requires
  -- a lengthy lead-in. Compare the actual paths, including those earlier
  -- awards and counting a shared prerequisite once per path.
  local function path(n)
    local seen,xp,count,here={},0,0,0
    local function visit(step)
      if seen[step.id] then return end
      seen[step.id]=true
      xp=xp and step.xp and xp+step.xp or nil
      count=count+1
      if step.here then here=here+1 end
      for _,id in ipairs(step.before) do visit(by[id]) end
    end
    visit(n)
    return xp,count,here,seen
  end
  local function choose(ids)
    local eligible,chosen={},nil
    for _,id in ipairs(ids) do
      local n=by[id]
      if n and not n.omit then
        eligible[#eligible+1]=n
        if n.done or n.inLog then chosen=n end
      end
    end
    if #eligible<2 then return end
    table.sort(eligible,function(a,b) return a.index<b.index end)
    if not chosen and env.side then
      local count=0
      for _,n in ipairs(eligible) do
        if n.q and n.q.side==env.side then chosen=n count=count+1
        elseif not (n.q and n.q.side) then count=count+1 end
      end
      if count~=1 then chosen=nil end
    end
    if not chosen then
      local xp,count,localSteps=path(eligible[1])
      chosen=eligible[1]
      for _,n in ipairs(eligible) do
        local amount,steps,here=path(n)
        if xp~=amount then s.uncertainChoice=true end
        if count~=steps then s.unequalPaths=true end
        if here>localSteps then chosen,localSteps=n,here end
      end
    end
    for _,n in ipairs(eligible) do
      n.choice=chosen.id
      if n~=chosen then n.omit=true end
    end
  end
  -- Drop the unique prerequisites of the alternative arm too. Stop at
  -- common prerequisites and retain the join and its successors.
  local function prune()
    for i=#s.nodes,1,-1 do
      local n=s.nodes[i]
      if #n.after>0 and not n.omit then
        local all=true
        for _,id in ipairs(n.after) do if not by[id].omit then all=false break end end
        if all then n.omit=true end
      end
    end
    for _,n in ipairs(s.nodes) do
      if #n.before>0 and #n.any==0 then
        for _,id in ipairs(n.before) do if by[id].omit then n.omit=true break end end
      end
    end
  end
  for _,n in ipairs(s.nodes) do if #n.any>1 then choose(n.any) end end
  prune()
  -- Exclusive IDs are pairwise constraints, not necessarily one set of
  -- alternatives. Profession paths in particular can block several steps
  -- on the other path. Resolve explicit joins before applying these rules.
  for _,n in ipairs(s.nodes) do
    for _,id in ipairs(n.q and n.q.exclusive or {}) do
      local other=by[id]
      if not n.omit and other and not other.omit and n~=other then
        local newer=n.index>other.index and n or other
        local older=newer==n and other or n
        local _,_,_,parents=path(newer)
        if parents[older.id] then
          -- Conflicting source records cannot establish a second award.
          s.uncertainChoice=true
        else
          choose({n.id,other.id})
        end
      end
    end
  end
  prune()
end

-- Walk parallel legs in display order, not the graph's interleaved
-- breadth-first order. A required join and independent endings differ.
local function fork(s,n)
  if #n.after<2 then return end
  local arms,join={},nil
  for i,id in ipairs(n.after) do
    local arm,at={},s.byId[id]
    while at and (#at.before==1 or n.starts and #arm==0) do
      if #at.after>1 or #arm>=#s.nodes then return end
      arm[#arm+1]=at
      at=s.byId[at.after[1]]
    end
    if #arm==0 or i>1 and at~=join then return end
    arms[i],join=arm,at
  end
  if join and #join.before~=#arms then return end
  if n.starts and not (join and #join.any==#arms) then return end
  local f={arms=arms,join=join,choice=join and #join.any>1}
  n.fork=f
  for _,leg in ipairs(arms) do
    leg.fork,leg.name=f,title(leg[1])
    if #leg>1 then
      for i,step in ipairs(leg) do step.leg,step.part=leg,i end
    end
  end
  return f
end

local function summarize(group,env)
  local s={key=group.key,side=group.side,nodes={},byId={},count=0,localCount=0,progressKnown=true,
    doneCount=0,totalXP=0,remainingXP=0,level=env.level}
  local seen,roots={},{}
  for _,node in ipairs(group.nodes) do seen[node.id]=true end
  for _,node in ipairs(group.nodes) do
    local id=node.id
    local q=WQ.linkedQuest(id,env)
    local parent=q and q.parent
    -- A child objective (e.g. Filling the Soul Gem) has its own quest
    -- record. Keep it on quest detail, not as an additional award or step.
    local part=parent and seen[parent] and #node.after==0 and #node.before==1 and node.before[1]==parent
    if not (part or s.byId[id]) then
      local n={id=id,q=q,name=node.name or WQ.questName(id,env),giver=node.giver,
        zone=node.pickup or node.start or node.outside,here=node.here,source=node,
        xp=Xp.at(q,env.level),done=done(id,env),inLog=Rules.inLog(env,id)}
      if n.here==nil then n.here=not node.outside end
      s.nodes[#s.nodes+1]=n
      s.byId[id]=n
    end
  end
  if #s.nodes==0 then return s end
  local lo,hi,origins=nil,nil,{}
  local first=s.nodes[1]
  s.name,s.start,s.giver=group.name or title(first),first.id,first.giver
  if s.name==first.name then s.name=title(first) end
  for i,n in ipairs(s.nodes) do
    local node=n.source
    n.before=idsIn(node.before,s.byId)
    n.any=idsIn(node.any,s.byId)
    n.after=idsIn(node.after,s.byId)
    n.index=i
    if names[n.id] or finales[n.id] then s.name=names[n.id] or title(n) end
    if #n.before==0 then
      roots[#roots+1]=n
      local here=node.pickupHere
      if here==nil then here=n.here end
      if here then s.localStart=true
      elseif n.zone and not origins[n.zone] then
        origins[n.zone]=true
        s.origin=s.origin and s.origin..", "..n.zone or n.zone
      end
    end
    local q=n.q
    if q and q.level and q.level>0 then
      lo=min(lo or q.level,q.level)
      hi=max(hi or q.level,q.level)
    end
    local reward=q and q.reward or {}
    if reward.choices and #reward.choices>0 then s.choiceReward=true end
    if reward.items and #reward.items>0 then s.fixedReward=true end
    if (reward.money or 0)>0 then s.money=true end
    if n.inLog then s.inLog=true end
  end
  s.roots=roots
  s.levels=lo and (lo==hi and tostring(lo) or lo.."-"..hi) or "?"
  if s.byId[338] and not s.byId[208] then s.name=title(s.byId[338]) end
  choices(s,env)
  if s.unequalPaths and #roots>1 then
    local start={starts=true,after={}}
    for _,n in ipairs(roots) do start.after[#start.after+1]=n.id end
    s.alternatives=fork(s,start)
  end
  for _,n in ipairs(s.nodes) do
    if n.here then s.possibleHere=true end
    if not n.omit then
      s.count=s.count+1
      n.ordinal=s.count
      if n.here then s.localCount=s.localCount+1 end
      if n.done==nil then s.progressKnown=false end
      if n.done then s.doneCount=s.doneCount+1 end
      if n.xp and s.totalXP then s.totalXP=s.totalXP+n.xp else s.totalXP=nil end
      if not n.done and s.remainingXP then
        if n.xp and (n.done~=nil or n.xp==0) then s.remainingXP=s.remainingXP+n.xp
        else s.remainingXP=nil end
      end
    end
    if #n.after>1 then fork(s,n) end
  end
  for _,n in ipairs(s.nodes) do if n.omit and n.choice then n.ordinal=s.byId[n.choice].ordinal end end
  if s.uncertainChoice and s.totalXP~=0 then s.totalXP,s.remainingXP=nil,nil end
  return s
end

function C.summary(group,env,step)
  local groups=split(group,env)
  if step and #groups>1 then
    for _,g in ipairs(groups) do
      for _,n in ipairs(g.nodes) do if n.id==step then return summarize(g,env) end end
    end
  end
  return summarize(groups[1],env)
end

function C.list(groups,env,target)
  local rows={}
  for _,g in ipairs(groups or {}) do
    if not g.single then
      for _,part in ipairs(split(g,env)) do
        local s=summarize(part,env)
        if #s.nodes>1 and (s.localCount>0 or s.byId[target] or s.unequalPaths and s.possibleHere) then
          rows[#rows+1]=s
        end
      end
    end
  end
  table.sort(rows,function(a,b)
    if a.localCount~=b.localCount then return a.localCount>b.localCount end
    if a.name~=b.name then return a.name<b.name end
    return a.key<b.key
  end)
  return rows
end

local function contact(n,env)
  if not n.q then return end
  local z=WQ.zoneOf(n.q,env)
  return WQ.people(n.q.starts,env,z and z.map)[1]
end
local function progress(n,env)
  if not n.q then return "Unknown" end
  if n.done then return "Complete" end
  if n.inLog then
    if env.log[n.id]=="failed" then return "Failed" end
    if env.log[n.id]=="ready" then return "Ready to turn in" end
    local obj=NS.View and NS.View.objectives and NS.View.objectives(n.q,env,WQ.creditMarker)
    local first=obj and obj[1]
    return first and first.have and first.need and ("In log · "..first.have.." / "..first.need) or "In log"
  end
  if n.done==nil then return "Unknown" end
  local state=Rules.state(n.q,NS.Model.gameWins(n.id,env))
  return NS.Box.stateWord(state,n.q.minLevel) or "Unknown"
end
local function segment(rows,label,info,link)
  rows[#rows+1]={heading=label,info=info,action=link}
end
local function legProgress(leg)
  local count=0
  for _,n in ipairs(leg) do
    if n.done==nil then return "Unknown progress" end
    if n.done then count=count+1 end
  end
  return count.." / "..#leg.." complete"
end
local function legXP(leg)
  local xp=0
  for _,n in ipairs(leg) do
    if n.xp==nil then return "Unknown XP" end
    xp=xp+n.xp
  end
  return number(xp).." XP"
end
local function questTarget(id,key,step)
  return {kind="quest",id=id,variant=key and ("route:"..key..":"..step)}
end
function C.target(key,s)
  return {kind="questTrees",id=key,variant="step:"..s.key}
end
local function span(steps)
  local numbers,seen={},{}
  for _,n in ipairs(steps) do
    local index=n.ordinal or n.index
    if not seen[index] then numbers[#numbers+1]=index seen[index]=true end
  end
  return table.concat(numbers,", ")
end

-- One step style throughout. Only add a heading when it explains the
-- relationship between adjacent rows, or a change of zone.
function C.route(s,env,key,current,sidebar)
  local rows,used={},{}
  local active=s.byId[current]
  local selected,focus
  local function step(n,index)
    used[n.id]=true
    local p=contact(n,env)
    local spot=p and p.spot
    local zone=n.zone or spot and spot.zone
    local status=progress(n,env)
    if n.source.deferTag and not n.tagged then n.tagged=WQ.questName(n.id,env) end
    -- Repeated leg names are disambiguated by the visible part number.
    -- The tooltip retains the journal's full tagged name and quest ID.
    local label=n.leg and title(n) or n.tagged or n.name
    if n.choice and #n.before==0 and n.zone and s.origin then label=label.."  ·  "..n.zone end
    local tip={(n.tagged or n.name).."  #"..n.id,status}
    if p then tip[#tip+1]=p.name end
    if zone then tip[#tip+1]=zone..(spot and string.format("   %.1f, %.1f",spot.x,spot.y) or "") end
    if #n.before>0 then
      local requires,any={},{}
      for _,id in ipairs(n.any) do any[id]=true end
      for _,id in ipairs(n.before) do
        local prev=s.byId[id]
        tip[#tip+1]=(any[id] and "One of · " or "Requires · ")..(prev.tagged or prev.name)
      end
    end
    local action
    if not sidebar or not active or active~=n then action=questTarget(n.id,key,s.key) end
    -- Pick the first active quest in *display* order. Parallel legs are
    -- consecutive on screen, but interleaved in the graph.
    local row={step=n,index=index or (s.unequalPaths and "" or n.ordinal) or "-",name=label,status=status,action=action,tip=tip}
    if n==active or not active and not n.omit and
      (not selected or not selected.inLog and (n.inLog or selected.done)) then
      if focus then rows[focus].selected=nil end
      focus,selected,row.selected=#rows+1,n,true
    end
    rows[#rows+1]=row
  end
  if sidebar and active and active.leg then
    local leg=active.leg
    segment(rows,leg.name,"Part "..active.part.." of "..#leg)
    for i,n in ipairs(leg) do step(n,i) end
    local fork=leg.fork
    local label=fork.choice and "Choose one leg" or fork.join and "Complete all legs" or "Independent chains"
    segment(rows,label,fork.join and title(fork.join) or "Shared prerequisite",C.target(key,s))
    for _,other in ipairs(fork.arms) do
      if other~=leg then segment(rows,other.name,legProgress(other),C.target(key,s)) end
    end
    return rows,focus,selected
  end
  local simple=s.roots and #s.roots>1
  local previousZone
  if s.alternatives then
    segment(rows,"Choose one path","Alternative starts")
    for _,leg in ipairs(s.alternatives.arms) do
      segment(rows,leg[1].zone and "Start in "..leg[1].zone or leg.name,legXP(leg))
      for i,n in ipairs(leg) do step(n,i) end
    end
    rows.choice=true
  end
  for _,n in ipairs(s.nodes) do
    if not used[n.id] then
      if n.choice and not n.leg and not rows.choice then
        segment(rows,#n.before==0 and "Choose one starting quest" or "Choose one quest","Alternatives")
        rows.choice=true
      elseif simple and #n.before>1 then
        local req={}
        for _,id in ipairs(n.before) do req[#req+1]=s.byId[id] end
        local choices=#n.any>1
        local options=s.alternatives and "Either path" or #n.any==2 and "Either quest" or "Any one quest"
        segment(rows,choices and "Continue after one" or "Complete all prerequisites",choices and options or "Steps "..span(req))
      elseif #n.before==1 and simple and s.byId[n.before[1]].index~=n.index-1 then
        local parent=s.byId[n.before[1]]
        segment(rows,parent.ordinal and ("After step "..parent.ordinal) or "Alternate path",n.zone)
      elseif not sidebar and not n.choice and s.origin and n.zone and n.zone~=previousZone and #rows>0 then
        segment(rows,"Continue in "..n.zone,n.giver)
      end
      -- A join can itself open the next fork. Show it once, then follow
      -- the next set of requirements before returning to the main route.
      local start=n
      while start and not used[start.id] do
        previousZone=start.zone
        local f=start.fork
        if f and not f.join then
          segment(rows,"Shared prerequisite","Opens "..#f.arms.." independent chains")
        end
        step(start)
        if not f then break end
        if not f.join and start.q then
          local z=WQ.zoneOf(start.q,env)
          local handIn=WQ.people(start.q.ends,env,z and z.map)[1]
          if handIn then
            local spot=handIn.spot
            local where=spot and spot.zone..string.format("   %.1f, %.1f",spot.x,spot.y)
            segment(rows,"Hand in to "..handIn.name,where,handIn.link)
          end
        end
        local parallel=#f.arms
        local short=true
        for _,leg in ipairs(f.arms) do if #leg>1 then short=false end end
        if short then
          local heading=f.choice and "Choose one" or not f.join and "Independent quests" or
            parallel==2 and "Complete both quests" or "Complete all "..parallel.." quests"
          segment(rows,heading,f.choice and "Alternatives" or parallel==2 and "Either order" or "Any order")
        elseif f.join then
          segment(rows,f.choice and "Choose one leg" or parallel==2 and "Complete both legs" or "Complete all "..parallel.." legs",
            f.choice and "Alternatives" or "Any order")
        end
        local exits={}
        for _,leg in ipairs(f.arms) do
          if not short then
            local p=contact(leg[1],env)
            local name=leg.name or title(leg[1])
            if f.join and p then name=name.."  ·  "..p.name end
            segment(rows,name,f.join and legProgress(leg) or legXP(leg),p and p.link)
          end
          for i,child in ipairs(leg) do step(child,not short and i or child.ordinal) end
          exits[#exits+1]=leg[#leg]
        end
        if f.join then
          local heading,tail
          if f.choice then heading,tail="Continue after one","Either quest"
          elseif not short then
            heading=#f.join.after==0 and "Final quest" or "Continue after all legs"
            tail=parallel==2 and "Finish both legs" or "Finish all "..parallel.." legs"
          elseif parallel==2 then
            heading,tail="Continue after both","Requires steps "..(exits[1].ordinal or "-").." and "..(exits[2].ordinal or "-")
          else heading,tail="Continue after all "..parallel,"Steps "..span(exits) end
          segment(rows,heading,tail)
        end
        start=f.join
      end
    end
  end
  return rows,focus,selected
end

local Skin=NS.Skin
local gold,ivory,blue,dim,green={1,.83,.47},{.96,.90,.78},{.39,.73,1},{.75,.68,.58},{.46,.85,.42}
local card,dark,stripe,selected={.132,.108,.085},{.064,.055,.047},{.093,.078,.065},{.246,.17,.088}
local function place(f,parent,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  f:SetSize(max(1,floor(w)),max(1,floor(h)))
  f:Show()
end

-- Use one button per visible row. All cells share its action, focus,
-- tooltip and background, including the spaces between columns.
local function surface(host)
  local ui=rawget(host,"chainUI")
  if not ui then
    ui={pool={}}
    host.chainUI=ui
    host:HookScript("OnHide",function()
      if ui.popup then NS.Window.popupClose(ui.popup) end
      ui.scroll,ui.render,ui.browser=nil,nil,nil
    end)
  end
  local count=0
  local function tile(x,y,w,h,action,bg,tip)
    count=count+1
    local b=ui.pool[count]
    if not b then
      b=CreateFrame("Button",nil,host)
      ui.pool[count]=b
      b.texts={}
      b.fill=Skin.rect(b,dark)
      b.fill:SetAllPoints(b)
      b.hl=Skin.rect(b,gold,"HIGHLIGHT",0,.11)
      b.hl:SetAllPoints(b)
      local function leave()
        if ui.hover==b then ui.hover=nil Skin.tipHide() end
      end
      b:SetScript("OnEnter",function()
        ui.hover=b
        if b.hint then Skin.tipShow(b,b.hint) end
      end)
      b:SetScript("OnLeave",leave)
      b:SetScript("OnHide",function()
        leave()
        b.action,b.hint,b.entry=nil,nil,nil
      end)
      b:SetScript("OnClick",function()
        leave()
        -- Save the clicked step on the browser visit before opening its
        -- own quest visit. A sidebar link leaves its original quest intact.
        if ui.browser and b.entry and b.entry.step then
          ui.browser.chainFocus,ui.browser.revealStep=b.entry.step.id,true
        end
        if b.action then NS.Redesign.activate(b.action) end
      end)
    end
    if ui.hover==b then ui.hover=nil Skin.tipHide() end
    b.action,b.hint,b.entry=action,type(tip)=="table" and tip or tip and {tip} or nil,nil
    if rawget(b,"meter") then b.meter:Hide() b.meterBg:Hide() end
    if action then b.hl:Show() else b.hl:Hide() end
    b:EnableMouse(not not (action or tip))
    Skin.fill(b.fill,bg or dark)
    for _,fs in ipairs(b.texts) do fs:Hide() end
    place(b,host,x,y,w,h)
    return b
  end
  local function finish()
    for i=count+1,#ui.pool do ui.pool[i]:Hide() end
  end
  return ui,tile,finish
end
local function progressBar(b,x,y,w,ratio)
  if not rawget(b,"meter") then
    b.meterBg=Skin.rect(b,dark,"BORDER")
    b.meter=Skin.rect(b,gold,"ARTWORK")
  end
  place(b.meterBg,b,x,y,w,3)
  if ratio>0 then place(b.meter,b,x,y,min(1,ratio)*w,3) else b.meter:Hide() end
end
-- Keep the quest's identity visible when a long disambiguating tag
-- would run into the status column. The hover always has the full name.
function C.fitLabel(fs,label,width,role,id)
  fs:SetText(label or "")
  if type(label)~="string" or #label<12 or #label*9<width or label:find("|",1,true) then return end
  fs:SetWidth(0)
  local function fits(value)
    fs:SetText(value)
    return Skin.textWidth(fs,role)<=width-2
  end
  if fits(label) then return end
  local name=label:match("^(.-) %(.+%)$")
  if name and id and fits(name.."  #"..id) then return end
  if name and fits(name) then return end
  local prefix=label
  repeat
    prefix=prefix:match("^(.+)%s+%S+$")
    if not prefix then break end
    if fits(prefix.."...") then return end
  until false
  fs:SetText(label)
end
local function text(b,i,x,w,label,ink,role,align)
  local fs=b.texts[i] or Skin.text(b,"line")
  b.texts[i]=fs
  Skin.font(fs,role or "line")
  Skin.ink(fs,ink or ivory)
  fs:SetJustifyH(align or "LEFT")
  local step=b.entry and b.entry.step
  if step and i==2 then C.fitLabel(fs,label,w,role or "line",step.id)
  else fs:SetText(label or "") end
  place(fs,b,x,0,w,b:GetHeight())
end
local function linkText(b,w,name,ink)
  text(b,1,4,w-8,name,ink or gold,"line","CENTER")
end
local function splitLine(b,w,name,info,ink,role,tail)
  local right=info and min(w*.48,tail or 220) or 0
  text(b,1,8,w-right-14,name,ink or gold,role)
  if info then text(b,2,w-right-8,right,info,dim,"line","RIGHT") end
end

local function makePanel(s,env,key,state,current,sidebar)
  local rows,focus,chosen=C.route(s,env,key,current,sidebar)
  local first=s.roots[1] or s.nodes[1]
  local p=contact(first,env)
  local where
  if p then
    where=p.name
    if p.spot then where=where.."   ·   "..p.spot.zone..string.format("   %.1f, %.1f",p.spot.x,p.spot.y) end
  end
  local d={title=s.name,key=s.key,summary=s,lines={},rows=rows,focus=focus,chosen=chosen,
    state=state,zone=key,sidebar=sidebar,person=p,where=where,
    firstLevel=first.q and first.q.minLevel}
  d.full=C.target(key,s)
  if chosen then d.open=questTarget(chosen.id,key,s.key) end
  if not sidebar and chosen and chosen.inLog and chosen.q then
    for _,o in ipairs(NS.View.objectives(chosen.q,env,WQ.creditMarker)) do
      if o.game and o.have and o.need and o.need>0 and o.name then
        d.objective={name=o.name,count=o.have.." / "..o.need,progress=o.have/o.need}
        if o.have<o.need then break end
      end
    end
  end
  return d
end

-- Keep the heading, XP and footer fixed. Wheel and drag move only the
-- compact steps. The same pool serves the browser and quest sidebar.
local function panel(host,w,h,d)
  local ui,tile,finish=surface(host)
  local s,state=d.summary,d.state
  local rows=d.rows
  local small=w<500
  local sidebar=d.sidebar
  ui.browser=not sidebar and state or nil
  local stepH=h<480 and 30 or 34
  local headH=h<480 and 24 or 27
  local top=0
  local function line(height,bg,action,tip)
    local b=tile(0,top,w,height,action,bg,tip)
    top=top+height
    return b
  end
  local done=s.progressKnown and s.doneCount.." / "..s.count or "Unknown"
  if s.unequalPaths then done="Varies" end
  local titleRow=line(31,card,nil,s.name)
  splitLine(titleRow,w,s.name,done,gold,small and "pgHead" or "zone",66)
  if s.progressKnown and not s.unequalPaths and s.count>0 then
    progressBar(titleRow,w-74,3,66,s.doneCount/s.count)
  end
  local intro="Lv "..s.levels.."   ·   "..s.count.." quests"
  if s.unequalPaths then intro="Lv "..s.levels.."   ·   Alternative paths" end
  if s.side then intro=intro.."   ·   "..(s.side=="A" and "Alliance" or "Horde") end
  local xpAt="XP at level "..(s.level or "?")
  local xp="Total XP  "..number(s.totalXP).."     XP left  "..number(s.remainingXP)
  local totalsTip={xpAt,xp}
  if not s.progressKnown then totalsTip[#totalsTip+1]="Completion history unavailable" end
  if s.uncertainChoice then totalsTip[#totalsTip+1]="Award depends on the selected path" end
  if not s.totalXP and not s.uncertainChoice then totalsTip[#totalsTip+1]="Some quest awards are unknown" end
  if sidebar then
    splitLine(line(23,card,nil,totalsTip),w,intro,"XP left   "..number(s.remainingXP),dim)
  else
    splitLine(line(23,card,nil,totalsTip),w,intro,xp,dim,nil,310)
  end
  if not sidebar and d.where and #s.roots==1 then
    local level=d.firstLevel and ("Requires level "..d.firstLevel)
    local b=line(26,stripe,d.person.link,d.where)
    splitLine(b,w,d.where,level,d.person.link and blue or ivory,"line",122)
  end
  local xpW,lvW=small and 58 or 72,small and 26 or 35
  local statusW=small and 98 or 135
  local numW=small and 24 or 32
  local function columns(b,width,index,name,status,lv,xp,ink,active)
    local right=width-xpW-lvW-statusW
    text(b,1,1,numW-1,index,ink,"line","CENTER")
    text(b,2,numW,right-numW-5,name,ink,small and "line" or "pgBody")
    text(b,3,right,statusW-3,status,active and gold or ink==green and green or dim)
    text(b,4,width-xpW-lvW,lvW-3,lv,dim,"line","RIGHT")
    text(b,5,width-xpW,xpW-7,xp,ink,"line","RIGHT")
  end
  columns(line(25,dark),w-8,"#","Quest","Progress","Lv","XP",dim)
  local objective=d.objective and h>=650 and d.objective
  local footer=sidebar and 80 or objective and 102 or 42
  local area=h-top-footer
  local last,space=1,0
  local function rowHeight(row) return row.step and stepH or headH end
  for i=#rows,1,-1 do
    space=space+rowHeight(rows[i])
    if space>area then last=i+1 break end
  end
  last=min(#rows,last)
  local offsetKey=sidebar and "legOffset" or "chainOffset"
  local start=min(last,max(1,state[offsetKey] or 1))
  -- Preserve the exact offset on Back unless a resize or a new objective
  -- footer has moved the clicked step outside the visible rows.
  local reveal=not sidebar and state.revealStep
  if d.focus and (reveal or not state[offsetKey]) then
    start=min(start,d.focus)
    local used=0
    for i=d.focus,start,-1 do
      used=used+rowHeight(rows[i])
      if used>area then start=min(last,i+1) break end
    end
    -- A full-height route can still need this adjustment on shrinking.
    if reveal and last>1 then state.revealStep,state[offsetKey]=nil,start end
  end
  local function paint(at)
    at=min(last,max(1,at))
    -- Expanding a small window can fit the entire route. Keep the prior
    -- compact offset for a later resize instead of committing the clamp.
    if last>1 and not state[offsetKey] then state[offsetKey]=at end
    ui.top=at
    local y=top
    local width=w-8
    for i=at,#rows do
      local row=rows[i]
      local height=rowHeight(row)
      if y+height>top+area then break end
      local n=row.step
      local bg=not n and card or row.selected and selected or i%2==0 and dark or stripe
      local b=tile(0,y,width,height-1,row.action,bg,row.tip or {row.heading,row.info})
      b.entry=row
      if n then
        local ink=n.done and green or row.selected and gold or ivory
        columns(b,width,row.index,row.name,row.status,n.q and n.q.level or "?",number(n.xp),ink,row.selected)
      else
        splitLine(b,width,row.heading,row.info,gold,"line",215)
      end
      y=y+height
    end
    if last>1 then
      local thumb=ui.thumb
      if not thumb then
        thumb=NS.CompendiumShell.scrollThumb(host,function() return ui.top end,function(pos,dy)
          if ui.scroll then ui.scroll(floor(pos+dy*ui.ratio+.5)) end
        end)
        ui.thumb=thumb
      end
      local th=max(18,floor(area*(#rows-last+1)/#rows))
      ui.ratio=(last-1)/max(1,area-th)
      place(thumb,host,w-8,top+(at-1)/ui.ratio,8,th)
    elseif ui.thumb then ui.thumb:Hide() end
  end
  paint(start)
  local function scroll(to)
    to=min(last,max(1,to))
    if ui.top==to then return end
    state[offsetKey]=to
    panel(host,w,h,d)
  end
  ui.scroll=scroll
  host:EnableMouseWheel(true)
  host:SetScript("OnMouseWheel",function(_,delta) scroll(ui.top-delta*3) end)
  if sidebar then
    local caption=tile(0,h-80,w,23,nil,card,totalsTip)
    text(caption,1,8,w-16,xpAt,gold)
    local totals=tile(0,h-57,w,26,nil,dark,totalsTip)
    splitLine(totals,w,"Total XP  "..number(s.totalXP),"XP left  "..number(s.remainingXP),ivory)
    local full=tile(0,h-30,w,29,d.returnToBrowser or d.full,stripe,"View full chain")
    text(full,1,8,w-16,"View full chain  >",blue)
  else
    if objective then
      local b=tile(6,h-99,w-12,25,d.open,stripe,d.chosen.name)
      text(b,1,7,w-27,"In your log  ·  "..title(d.chosen),gold)
      local counter=tile(6,h-74,w-12,31,d.open,dark,{objective.name,objective.count})
      splitLine(counter,w-12,objective.name,objective.count,ivory,"pgBody",85)
      progressBar(counter,w-240,14,140,objective.progress)
    end
    local openW=min(290,floor(w*.58))
    local zone=tile(6,h-35,w-openW-20,28,{kind="quests",variant=d.zone},dark,"Open zone quests")
    text(zone,1,5,w-openW-32,"Zone quests  >",blue)
    local open=tile(w-openW-6,h-35,openW,28,d.open,selected,d.chosen.name)
    linkText(open,openW,"Open "..title(d.chosen).."  >")
  end
  finish()
  return h-4
end

function C.sidebar(ctx,v,s,env,key,current)
  local d=makePanel(s,env,key,ctx.state,current,true)
  local history,at=NS.Wiki.history()
  local previous=history[at-1]
  if previous and previous.kind=="questTrees" and (previous.id==key or not previous.id)
      and tostring(ctx.variant):match("^route:") then
    d.returnToBrowser=function() NS.Hub.back() end
  end
  for _,row in ipairs(d.rows) do
    if row.step and row.action then
      row.action.variant=v.route.variant
      row.action.tab=ctx.state.section or ctx.tab
    end
  end
  v.chainPanel=d
  v.sidePanel={key="QuestSidebar",fraction=ctx.small and .46 or .37,
    draw=function(host,w,h) panel(host,w,h,d) end}
end

-- The primary quest destinations stay in the shell. Only controls that
-- apply to this quest (including its step pager) move into the second row.
function C.detailBar(v)
  v.bandKey,v.bandHeight="QuestDetailTabs",34
  v.band=function(host,w)
    local _,tile,finish=surface(host)
    local x=0
    for i,t in ipairs(v.tabs) do
      local width=({100,88,106,76,118})[i]
      local label=t.label
      local hint=label
      if i==5 and v.sidePanel and v.zone and w*(1-v.sidePanel.fraction)-7<700 then
        label,hint="Show map","Hide steps and open the quest map"
      end
      local b=tile(x,0,width,27,t.action,t.active and selected or card,hint)
      linkText(b,width,label,t.active and gold or i==5 and blue or ivory)
      x=x+width+5
    end
    local nav=v.pager
    if nav then
      local full=v.route and C.target(v.route.key,v.route.summary)
      local step=tile(w-189,0,136,27,full or v.tabs[4].action,dark,"View full chain")
      linkText(step,136,"Step  "..nav.number)
      local function direction(left,label,action,hint)
        linkText(tile(left,0,38,27,action,card,hint),38,label,action and gold or dim)
      end
      direction(w-231,"<",nav.previous,nav.previousName or "First quest")
      direction(w-49,">",nav.following,nav.nextName or "Last quest")
      if full and not v.sidePanel and w-x>382 then
        linkText(tile(w-381,0,144,27,full,dark),144,"View full chain  >",blue)
      end
    end
    finish()
  end
end

local origins={"Any step in this zone","Starts in this zone","Starts elsewhere"}
local progressOptions={"Any progress","In my log","Not started","In progress","Complete","Unknown progress"}
local rewards={"Any reward","Item reward","Choice of items","Guaranteed items","Money"}
local function visible(s,state)
  local origin,p,r=state.origin,state.chainProgress,state.chainReward
  if origin==2 and not s.localStart or origin==3 and not s.origin then return false end
  if p==2 and not s.inLog or p==3 and (not s.progressKnown or s.doneCount>0 or s.inLog)
      or p==4 and not (s.inLog or s.doneCount>0 and s.doneCount<s.count)
      or p==5 and (not s.progressKnown or s.doneCount~=s.count)
      or p==6 and s.progressKnown then return false end
  if r==2 and not (s.fixedReward or s.choiceReward) or r==3 and not s.choiceReward
      or r==4 and not s.fixedReward or r==5 and not s.money then return false end
  return true
end
local function search(s,needle,id)
  if needle=="" then return true end
  if id then return s.byId[id]~=nil,id end
  for _,n in ipairs(s.nodes) do
    if (n.source.search or fold(n.name)):find(needle,1,true) then return true,n.id end
  end
  return fold(s.name):find(needle,1,true)~=nil
end

-- The window owns dismissal, including Escape and clicks outside. The
-- zone picker has independent search text; it never mutates the query.
local function pick(host,x,control)
  local ui=host.chainUI
  local p=ui.popup
  if not p then
    p=CreateFrame("Frame",nil,host)
    ui.popup=p
    p:Hide()
    p:EnableMouse(true)
    p:EnableMouseWheel(true)
    Skin.rect(p,dark):SetAllPoints(p)
    Skin.edge(p,Skin.C.wkLine)
    local e=CreateFrame("EditBox",nil,p)
    e:SetAutoFocus(false)
    Skin.font(e,"input")
    p.find=e
    p.hint=Skin.text(p,"line",dim)
    p.hint:SetText("Find a zone")
  end
  local function close() NS.Window.popupClose(p) end
  local function clear()
    p.find:ClearFocus()
    for _,script in ipairs({"OnTextChanged","OnArrowPressed","OnEnterPressed","OnEscapePressed"}) do
      p.find:SetScript(script,nil)
    end
    p:SetScript("OnMouseWheel",nil)
  end
  if not NS.Window.popup(p,clear,"quest chain filter") then return end
  local options,at={},1
  local zone=control.zones
  local y=zone and 34 or 4
  local width=zone and 298 or 215
  local e=p.find
  local level=(p:GetFrameLevel() or 0)+1
  local function choose(i)
    local opt=options[i]
    if opt then close() NS.Redesign.activate(opt.action) end
  end
  local function render()
    local _,tile,finish=surface(p)
    local first=min(max(1,at-4),max(1,#options-9))
    place(p,host,x,28,width,y+max(1,min(#options,10))*26+5)
    for i=first,min(#options,first+9) do
      local option=options[i]
      local b=tile(4,y+26*(i-first),width-8,25,function() choose(i) end,
        i==at and selected or i%2==0 and dark or stripe,option.label)
      b:SetFrameLevel(level)
      text(b,1,6,width-20,option.label,option.active and gold or ivory)
    end
    if #options==0 then
      local b=tile(4,y,width-8,25,nil,dark)
      b:SetFrameLevel(level)
      text(b,1,6,width-20,"No matching zones",dim)
    end
    finish()
  end
  local function filter()
    local query=zone and fold(e:GetText()) or ""
    options,at={},1
    for _,opt in ipairs(control.options) do
      if fold(opt.label):find(query,1,true) then
        options[#options+1]=opt
        if opt.active and query=="" then at=#options end
      end
    end
    if zone and query=="" then p.hint:Show() else p.hint:Hide() end
    render()
  end
  local function move(step)
    at=min(#options,max(1,at+step))
    render()
  end
  p:SetScript("OnMouseWheel",function(_,d) move(-d*3) end)
  e:SetScript("OnTextChanged",nil)
  e:SetText("")
  if zone then
    e:SetFrameLevel(level)
    place(e,p,11,4,width-24,27)
    place(p.hint,p,11,4,width-24,27)
    e:SetScript("OnTextChanged",filter)
    e:SetScript("OnArrowPressed",function(_,k)
      if k=="UP" then move(-1) elseif k=="DOWN" then move(1) end
    end)
    e:SetScript("OnEnterPressed",function() choose(at) end)
    e:SetScript("OnEscapePressed",close)
    e:SetFocus()
  else e:Hide() end
  filter()
end
local function controls(ctx,v,t,clear)
  local state=ctx.state
  local zone={label=t.zone,zones=true,options={}}
  for _,z in ipairs(t.zones) do
    zone.options[#zone.options+1]={label=z.text,active=z.value==t.mark.zone,action={kind="questTrees",id=z.value}}
  end
  local function menu(key,labels)
    local active=state[key] or 1
    local control={label=labels[active],active=active~=1,options={}}
    for i,label in ipairs(labels) do
      control.options[i]={label=label,active=i==active,action=function()
        state[key]=i
        clear()
        ctx.refresh()
      end}
    end
    return control
  end
  v.filters={zone,menu("origin",origins),menu("chainProgress",progressOptions),menu("chainReward",rewards)}
  v.reset=function()
    state.origin,state.chainProgress,state.chainReward,state.chainQuery=nil,nil,nil,nil
    state.chainKey,state.chainFocus=nil,nil
    clear()
    ctx.refresh()
  end
  if ctx.small then
    v.tabs[#v.tabs+1]={label=state.chainControlsHidden and "Show filters" or "Hide filters",action=function()
      state.chainControlsHidden=not state.chainControlsHidden
      ctx.refresh()
    end}
    if state.chainControlsHidden then return end
  end
  v.bandKey,v.bandHeight="QuestChainFilters",34
  v.band=function(host,w)
    local _,tile,finish=surface(host)
    local x=0
    for i,control in ipairs(v.filters) do
      local left=x
      local width=({224,186,160,167})[i]
      local b=tile(left,0,width,27,function() pick(host,left,control) end,
        control.active and selected or card,control.label)
      text(b,1,8,width-28,control.label,control.active and gold or ivory)
      text(b,2,width-18,14,"v",gold)
      x=x+width+6
    end
    linkText(tile(x,0,66,27,v.reset,dark,"Reset filters"),66,"Reset",blue)
    if w-x>210 then
      local jump={kind="quests",variant=t.mark.zone}
      local b=tile(w-132,0,132,27,jump,dark,"Open zone quests")
      linkText(b,132,"Open zone  >",blue)
    end
    finish()
  end
end

-- Text edits and row selection redraw the same zone model. Do not walk
-- the graph on each keypress. The model is replaced by Wiki.refresh on
-- quest and level events and is never written into the visit bookmark.
local function summaries(t,env,target)
  local hit=t.chainSummaries
  if hit and hit.target==target and hit.level==env.level and hit.side==env.side
      and hit.log==env.log and hit.done==env.done and hit.doneSrc==env.doneSrc then return hit.rows end
  local rows=C.list(t.groups,env,target)
  t.chainSummaries={target=target,level=env.level,side=env.side,log=env.log,done=env.done,doneSrc=env.doneSrc,rows=rows}
  return rows
end

function C.browser(ctx)
  local t=ctx.model.questTrees
  if not t then return NS.CompendiumModel.make(ctx) end
  local state,env,key=ctx.state,WQ.env(),t.mark.zone
  local v={title="Quests",rows={},rowHeight=42,empty="No matching chains. Change the zone or reset the filters.",
    icon="Interface\\Icons\\INV_Misc_Book_09",detailWidth=ctx.small and .52 or .535,
    tabs=NS.CompendiumQuestTabs(key,"chains")}
  local function clear()
    state.scroll,state.chainOffset,state.shellTarget,state.shellCursor=0,nil,nil,nil
    state.revealStep=nil
  end
  local target=tonumber(tostring(ctx.variant):match("^step:(%d+)$"))
  if not state.chainOpened then
    if ctx.variant=="elsewhere" then state.origin=3 end
    state.chainOpened=true
  end
  controls(ctx,v,t,clear)
  v.filter={placeholder="Quest, chain, giver, zone or ID",value=state.chainQuery or "",change=function(q)
    state.chainQuery,state.chainFocus=q,nil
    clear()
    ctx.refresh()
  end}
  local needle=fold(v.filter.value:match("^%s*(.-)%s*$"))
  local numeric=tonumber(needle)
  local choice,preferred,active=nil,nil,nil
  local function selectChain(row)
    if state.chainKey==row.key then return end
    state.chainKey,state.chainOffset,state.chainFocus=row.key,nil,row.hit
    ctx.refresh()
  end
  for _,s in ipairs(summaries(t,env,target)) do
    local ok,hit=search(s,needle,numeric)
    if ok and visible(s,state) then
      local where=s.origin and ("From "..s.origin) or s.giver or t.zone
      local display=ctx.small and s.origin and s.origin:find(", ",1,true) and "Multiple starts" or where
      local count=s.localCount.." here of "..s.count
      if s.unequalPaths then count="Varies by path" end
      local cells={count,number(s.totalXP),number(s.remainingXP)}
      if not ctx.small then table.insert(cells,1,s.levels) end
      local label,sub=s.name,display
      if s.side then
        display=(s.side=="A" and "Alliance" or "Horde").." · "..display
        sub=display
      end
      if ctx.small then
        if #label>30 then
          -- Use both lines for a long title. The complete origin and level
          -- range remain available on hover and on the selected route.
          local first,last=label:match("^(.+)%s(.+)$")
          while first and #first>27 do
            local left,word=first:match("^(.+)%s(.+)$")
            if not left then break end
            first,last=left,word.." "..last
          end
          if first then label,sub=first,last end
        elseif display==s.name then sub="Lv "..s.levels
        elseif #display<=21 then sub="Lv "..s.levels.."   ·   "..display end
      end
      local r={key=s.key,label=label,sub=sub,
        cells=cells,summary=s,hit=hit,index=#v.rows+1,
        tip={s.name,where,"Lv "..s.levels.."   ·   "..count,"Total XP  "..number(s.totalXP).."   ·   XP left  "..number(s.remainingXP)}}
      r.action=function() selectChain(r) end
      if state.chainKey==r.key then choice=r end
      if not state.chainKey and target and (s.byId[target] or s.key==target) then preferred=r end
      -- The study opens this zone with Saving Yenniku selected. It is
      -- still sorted by local count, and a deep link always wins.
      if not target and key=="m1434" and s.byId[592] then preferred=r end
      if s.inLog and not active then active=r end
      v.rows[#v.rows+1]=r
    end
  end
  v.columns={{label="Quest chain",width=ctx.small and 2.75 or 3.8},
    {label="Here",width=1.53,active=true,desc=true},{label="Total XP",width=1.12},{label="XP left",width=1.12}}
  if not ctx.small then table.insert(v.columns,2,{label="Levels",width=.95}) end
  local count=#v.rows..(#v.rows==1 and " chain" or " chains")
  v.subtitle=t.zone.."   ·   "..count.."   ·   XP at level "..(env.level or "?")
  choice=choice or preferred or active or v.rows[1]
  if not choice then return v end
  choice.selected=true
  if state.chainKey~=choice.key then
    state.chainOffset,state.chainKey=nil,choice.key
    state.chainFocus=choice.hit or (target and target~=choice.key and target or nil)
    state.scroll=max(0,choice.index-4)*v.rowHeight
  end
  local s=choice.summary
  local d=makePanel(s,env,key,state,state.chainFocus or choice.hit,false)
  d.header=panel
  v.detail=d
  -- Selection previews the route. Enter or a click on that selection
  -- opens the highlighted step, including an exact quest-ID match.
  choice.action=d.open
  v.onCursor=selectChain
  return v
end
