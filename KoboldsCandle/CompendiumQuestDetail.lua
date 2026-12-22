-- Quest pages reuse the journal's rules, resolved people, text and rewards.
-- The chain view expands the whole prerequisite component, including forks.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Q = {}
NS.CompendiumQuestDetail = Q
local WQ = NS.WikiQuest

local function add(rows,label,value,action,icon,selected)
  local r={label=label, cells=value and {value} or {}, action=action, icon=icon,
    selected=selected, tip=value and {label,value} or label}
  rows[#rows+1]=r
  return r
end

local function quest(id,tab)
  return {kind="quest",id=id,tab=tab}
end

local function text(rows,words)
  -- Longer paragraphs continue on the next list row. Never cut a UTF-8 word.
  for paragraph in (words or ""):gmatch("[^\r\n]+") do
    local line=""
    for word in paragraph:gmatch("%S+") do
      if #line+#word>55 and line~="" then add(rows,line) line="" end
      line=line=="" and word or line.." "..word
    end
    if line~="" then add(rows,line) end
  end
end

local function status(q,env)
  if not q then return "Unknown" end
  local state = NS.Rules.state(q, NS.Model.gameWins(q.id,env) or env)
  if state=="active" and env.log and env.log[q.id]=="failed" then return "Failed" end
  return NS.Box.stateWord(state,q.minLevel) or "Unknown"
end

local function branch(n,index)
  local any, choices, all = {}, {}, {}
  for _,id in ipairs(n.any) do any[id]=true end
  for _,id in ipairs(n.before) do
    local group=any[id] and choices or all
    group[#group+1]=index[id] or ("#"..id)
  end
  if #choices>0 then all[#all+1]="("..table.concat(choices," or ")..")" end
  if #all>0 then return "After "..table.concat(all," + ") end
  return "Start"
end

local function steps(rows,nodes,env,records,current,variant)
  local index,depth,counts,seen={},{},{},{}
  -- Parallel requirements share a depth, so both arms of a fork read as
  -- alternatives or joint requirements instead of a false sequence.
  for _,n in ipairs(nodes) do
    local level=1
    for _,parent in ipairs(n.before) do level=math.max(level,(depth[parent] or 0)+1) end
    depth[n.id]=level
    counts[level]=(counts[level] or 0)+1
  end
  for _,n in ipairs(nodes) do
    local level=depth[n.id]
    seen[level]=(seen[level] or 0)+1
    local suffix=seen[level]<=26 and string.char(96+seen[level]) or ("-"..seen[level])
    index[n.id]=level..(counts[level]>1 and suffix or "")
  end
  for _,n in ipairs(nodes) do
    local q=records[n.id] or WQ.linkedQuest(n.id,env)
    local word=status(q,env)
    local requirement=branch(n,index)
    local name=n.name or WQ.questName(n.id,env)
    local destination=quest(n.id)
    destination.variant=variant
    local r=add(rows,index[n.id]..". "..name, requirement,destination,nil,n.id==current)
    r.node={id=n.id,name=name,number=index[n.id],depth=depth[n.id],before=n.before,level=q and q.level,
      state=word,action={kind="quest",id=n.id,tab="chain",variant=variant},selected=n.id==current}
    r.cells[2]=word
    r.tip={name,requirement,word,n.giver}
  end
  if current and index[current] then return index[current].." of "..#counts end
end

local function chain(ctx,v,env,pagerOnly)
  local records={}
  local id=tonumber(ctx.id)
  local group=NS.Chains.forest({id},function(key)
    records[key]=WQ.linkedQuest(key,env)
    return records[key]
  end)[1]
  local rows=v.rows
  v.columns={{label="Quest",width=4},{label="Prerequisites",width=2},{label="Status",width=2}}
  -- A breadcrumb can point into another chain without being a prerequisite.
  if group and #group.nodes>1 then
    local delivery=type(ctx.variant)=="string" and ctx.variant:match("^delivery:[AH]$") or nil
    -- A child objective belongs inside its parent step (e.g. Soul Gem).
    -- Keep independent prerequisites and steps with successors on the graph.
    local parents,nodes,parts={},{},{}
    for _,n in ipairs(group.nodes) do
      for _,p in ipairs(n.before) do parents[p]=true end
    end
    local current=id
    for _,n in ipairs(group.nodes) do
      local q=records[n.id]
      local parent=q and q.parent
      if parent and records[parent] and not parents[n.id] and #n.before==1 and n.before[1]==parent then
        parts[parent]=parts[parent] or {}
        table.insert(parts[parent],q)
        if n.id==id then current=parent end
      else
        nodes[#nodes+1]=n
      end
    end
    local position=steps(rows,nodes,env,records,current,delivery)
    for _,q in ipairs(parts[current] or {}) do
      local link=quest(q.id,"chain")
      link.variant=delivery
      add(rows,q.name,"Part of step",link,nil,q.id==id)
    end
    if position then table.insert(v.detail.lines,1,{label="Step",value=position}) end
  end
  for _,s in ipairs(ctx.model.sections) do
    if s.questFold and (s.questFold.key=="graph" or #rows==0) and #s.rows>0 then
      add(rows,s.questFold.key=="graph" and "Direct relationships" or "Related steps")
      for _,r in ipairs(s.rows) do
        local item=add(rows,r.name,r.step,s.link(r,"name"),nil,r.here)
        item.cells[2]=r.status
        item.tip={r.name,r.step,r.status}
      end
    end
  end
  v.empty="No chain recorded for this quest"
  v.track={}
  local lanes={}
  for _,r in ipairs(rows) do
    local n=r.node
    if n then
      lanes[n.depth]=(lanes[n.depth] or 0)+1
      n.lane=lanes[n.depth]
      n.tip=r.tip
      v.track[#v.track+1]=n
    end
  end
  -- The graph is topological, but parallel arms may be interleaved.
  table.sort(v.track,function(a,b)
    if a.depth==b.depth then return a.lane<b.lane end
    return a.depth<b.depth
  end)
  local last=v.track[#v.track]
  if not pagerOnly and last and lanes[last.depth]==1 and records[last.id] then
    v.endRewards={}
    for _,groupFacts in ipairs(WQ.rewardFacts(records[last.id],env)) do
      for _,f in ipairs(groupFacts) do
        if f.icon and f.link and f.link.kind=="item" and #v.endRewards<3 then
          table.insert(v.endRewards,f)
        end
      end
    end
  end
  -- Optional lead-ins are deliberately outside the required graph.
  if #v.track==0 then
    for _,s in ipairs(ctx.model.sections) do
      if s.questFold and s.questFold.key=="chain" then
        for _,r in ipairs(s.rows) do
          local q=records[r.id] or WQ.linkedQuest(r.id,env)
          local depth=#v.track+1
          v.track[depth]={id=r.id,name=r.name,level=q and q.level,number=tostring(depth),depth=depth,
            selected=r.id==id,action=quest(r.id,"chain"),lane=1,state=r.status,before={},
            tip={r.name,r.status,r.step=="before" and "Optional lead-in" or "Related step"}}
        end
      end
    end
  end
end

local function trees(ctx)
  local t=ctx.model.questTrees
  if not t then return NS.CompendiumModel.make(ctx) end
  local state,env=ctx.state,WQ.env()
  local v={title="Quest trees",subtitle=t.zone,rows={},empty="No matching quests",
    columns={{label="Quest",width=4},{label="Prerequisites",width=2},{label="Status",width=2}}}
  local function chooseZone(mode)
    return function()
      state.zones,state.scroll=mode,0
      ctx.refresh()
    end
  end
  v.tabs={{label="Quest trees",active=not state.zones,action=chooseZone(false)},
          {label="Change zone",active=state.zones,action=chooseZone(true)}}
  if state.zones then
    v.columns={}
    for _,z in ipairs(t.zones) do
      add(v.rows,z.text,nil,{kind="questTrees",id=z.value},nil,t.mark.zone==z.value)
    end
    return v
  end
  v.filter={value=state.query or "",placeholder="Quest, giver, zone or ID",change=function(value)
    state.query,state.scroll=value,0
    ctx.refresh()
  end}
  local groups=WQ.treeMatches(t,v.filter.value)
  for _,g in ipairs(groups) do
    add(v.rows,g.name)
    if g.single then
      for _,n in ipairs(g.nodes) do
        local r=add(v.rows,n.name,"Standalone",quest(n.id))
        r.cells[2]=status(WQ.linkedQuest(n.id,env),env)
      end
    else steps(v.rows,g.nodes,env,{},nil) end
  end
  return v
end

local function where(v,s)
  local lines=v.detail.lines
  local handIn=false
  for _,r in ipairs(s.rows) do
    v.contacts[#v.contacts+1]=r
    if r.step=="Hand in" then handIn=true end
    local name=r.who or "Unknown"
    lines[#lines+1]={label=r.step.." · "..name,action=r.link}
    if r.zone or r.at then
      lines[#lines+1]={label=(r.zone or "Unknown zone")..(r.at and (" · "..r.at) or ""),
        action=r.map and {kind="place",id=r.map}}
    else lines[#lines+1]={label="Location unknown"} end
  end
  if not handIn then lines[#lines+1]={label="Hand-in unknown"} end
end

local function objectives(v,s)
  if s.kind=="text" then text(v.rows,s.text) return end
  if s.kind~="list" then return end
  if s.loading then add(v.rows,"Loading…") return end
  if s.title and s.title~="Objectives" and #s.rows>0 then
    local title=add(v.rows,s.title)
    title.section=true
    title.related=s.title:match("^Other quests")~=nil
  end
  for _,r in ipairs(s.rows) do
    if r.whatText then
      add(v.rows,r.whatText,r.word,r.link,r.link and r.link.kind=="item" and {item=r.link.id} or nil).objective=true
      if r.fromText then add(v.rows,r.fromText,"Source",r.fromLink) end
    else
      local row=NS.CompendiumModel.row(s,r)
      if #row.cells>1 then row.cells={table.concat(row.cells," · ")} end
      v.rows[#v.rows+1]=row
    end
  end
  text(v.rows,s.note)
end

local function tab(ctx,v,key,label,active)
  v.tabs[#v.tabs+1]={label=label,active=key==active,action=function()
    ctx.state.section,ctx.state.scroll,ctx.state.questLine=key,0,nil
    ctx.state.pinGroup,ctx.state.pointStart=nil,nil
    ctx.refresh()
  end}
end

function Q.build(ctx)
  if ctx.kind=="questTrees" then return trees(ctx) end
  local m=ctx.model
  local v={title=m.title,subtitle=m.sub,tabs={},contacts={},rows={},empty=m.lead or "Quest information unavailable",
    columns={{label="Quest details",width=3},{label="Type",width=2}}}
  if not m.sections or #m.sections==0 then return v end
  local env=WQ.env()
  local q=WQ.linkedQuest(tonumber(ctx.id),env)
  local box=m.infobox or {}
  local lines={}
  v.detail={title="Where",lines=lines,map=box.picture}
  local state
  for _,g in ipairs(box.groups or {}) do
    for _,r in ipairs(g.rows) do if r.label=="You" then state=r.value end end
  end
  -- The legacy count ends at the first fork and contradicts the complete chain.
  local delivery=type(ctx.variant)=="string" and ctx.variant:match("^delivery:([AH])$")
  local side=delivery and (delivery=="A" and "Alliance" or "Horde")
  local info=(m.sub or ""):gsub(" · step %d+ of %d+$","")
  if side then info=info:gsub(" · Both · "," · ").." · "..side.." delivery" end
  v.subtitle=info..(state and ((side and " · Your status · " or " · ")..state) or "")..
    (q and NS.Labels.isRepeatable(q) and " · Repeatable" or "")
  local explicit=ctx.tab=="chain" or ctx.tab=="description" or ctx.tab=="rewards"
  local active=ctx.state.section or (explicit and ctx.tab) or (ctx.variant=="chain" and "chain" or "objectives")
  tab(ctx,v,"objectives","Objectives",active)
  tab(ctx,v,"rewards","Rewards",active)
  tab(ctx,v,"description","Description",active)
  tab(ctx,v,"chain","Chain",active)
  local narrative=false
  for _,s in ipairs(m.sections) do
    if s.title=="Quest text" then narrative=true end
    if s.kind=="list" and (s.title=="Where it is taken, done and handed in" or (s.rows[1] and s.rows[1].who)) then
      where(v,s)
    elseif not s.questFold then
      if (active=="chain" or active=="objectives" and not ctx.small) and narrative and s.kind=="text" then
        v.words=v.words or {}
        text(v.words,s.text)
      elseif active=="description" and narrative and s.kind=="text" then text(v.rows,s.text)
      elseif (active=="objectives" or active=="chain") and not (narrative and s.kind=="text") then objectives(v,s) end
    end
  end
  if active=="chain" then
    v.body,v.rows=v.rows,{}
    chain(ctx,v,env)
  elseif active=="rewards" then
    v.columns={{label="Reward",width=3},{label="Type",width=2}}
    for _,group in ipairs(m.facts or {}) do
      for _,f in ipairs(group) do add(v.rows,f.value or "Unknown",f.label,f.link,f.icon) end
    end
  elseif active=="description" then
    v.columns={}
    if #v.rows==0 then text(v.rows,m.lead) end
  end
  for _,g in ipairs(box.groups or {}) do
    for _,f in ipairs(g.rows) do
      if f.label~="Giver" and f.label~="Hand in to" and f.label~="Step" then
        lines[#lines+1]={label=f.label,value=f.value or "Unknown",action=f.link}
      end
    end
  end
  -- Ordinary quest tabs keep the same fork numbering as the full tree.
  -- Only the tree view draws the graph and all the giver pins.
  local nav=v
  if active~="chain" then
    nav={rows={},detail={lines={}}}
    for _,s in ipairs(m.sections) do
      if s.questFold and #s.rows>0 then
        chain(ctx,nav,env,true)
        break
      end
    end
  end
  if nav.track and #nav.track>1 then
    for i,n in ipairs(nav.track) do
      if n.selected then
        local function target(node)
          if node then return {kind="quest",id=node.id,variant=delivery and ctx.variant,tab=active} end
        end
        local first=nav.detail.lines[1]
        v.pager={previous=target(nav.track[i-1]),following=target(nav.track[i+1]),
          previousName=nav.track[i-1] and nav.track[i-1].name,nextName=nav.track[i+1] and nav.track[i+1].name,
          number=first and first.label=="Step" and first.value or (n.number.." of "..#nav.track)}
        break
      end
    end
  end
  Q.presentation(ctx,v,active,state)
  return v
end

-- The quest and selected chain step share a location card. The journal's
-- tooltip and compact location strings refer to the same recorded position.
local floor,min,max=math.floor,math.min,math.max
local function locations(ctx,v)
  local zones,byMap={},{}
  for i,r in ipairs(v.contacts) do
    if r.map then
      local z=byMap[r.map]
      if not z then
        z={map=r.map,zone=r.zone or "Zone",points={}}
        byMap[r.map]=z
        zones[#zones+1]=z
        z.choose=function()
          ctx.state.questZone=z.map
          ctx.state.pinGroup,ctx.state.pointStart=nil,nil
          ctx.refresh()
        end
      end
      local x,y=(r.at or ""):match("([%d.]+),%s*([%d.]+)")
      if x and y then
        z.points[#z.points+1]={id=i,name=r.who or r.step,tip=r.step.." · "..(r.who or "").." · "..r.at,
          x=tonumber(x),y=tonumber(y),link=r.link,number=r.step=="Hand in" and "?" or r.step=="Take it" and "!" or tostring(i)}
      end
    end
  end
  local ref=v.detail.map
  v.zones=zones
  v.zone=byMap[ctx.state.questZone] or (ref and byMap[ref.map]) or zones[1]
  if not v.zone then return end
  local env=WQ.env()
  for i,n in ipairs(v.track or {}) do
    if not n.selected then
      local q=WQ.linkedQuest(n.id,env)
      local home=q and WQ.zoneOf(q,env)
      local giver=q and WQ.people(q.starts,env,home and home.map)[1]
      local spot=giver and giver.spot
      if spot and spot.map==v.zone.map then
        local points=v.zone.points
        points[#points+1]={id=#v.contacts+i,name=n.name,tip=n.name.." · "..giver.name,
          x=spot.x,y=spot.y,number=n.number,link=n.action}
      end
    end
  end
  v.pickPin=function(pin)
    if pin.count>1 then
      ctx.state.pinGroup,ctx.state.pointStart=pin.group,0
      return ctx.refresh()
    end
    for _,point in ipairs(v.zone.points) do
      if point.id==pin.id and point.link then return ctx.activate(point.link) end
    end
    return ctx.activate({kind="place",id=v.zone.map})
  end
  local group=ctx.state.pinGroup
  if group then
    local choices={}
    for _,point in ipairs(v.zone.points) do
      if group[point.id] then choices[#choices+1]=point end
    end
    if #choices>1 then v.choices=choices end
  end
  v.closePins=function()
    ctx.state.pinGroup,ctx.state.pointStart=nil,nil
    ctx.refresh()
  end
end

local Sk,call=NS.Skin,NS.Skin.call
local gold,ivory,blue,dim,green={1,.83,.47},{.96,.9,.78},{.39,.73,1},{.75,.68,.58},{.46,.85,.42}
local card,dark,highlight,rule={.132,.108,.085},{.064,.055,.047},{.25,.185,.11},{.35,.28,.17}
local function place(o,parent,x,y,w,h)
  call(o,"ClearAllPoints")
  call(o,"SetPoint","TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  call(o,"SetSize",max(1,floor(w)),max(1,floor(h)))
  call(o,"Show")
end
local function frame(kind,parent)
  local ok,b=pcall(CreateFrame,kind,nil,parent)
  if ok then return b end
end
local function paint(host,w,h,v,ctx)
  local ui=host.questUI
  if not ui then
    ui={buttons={},rects={},map=frame("Frame",host)}
    host.questUI=ui
  end
  if ui.unbind then ui.unbind() ui.unbind=nil end
  local nb,nr=0,0
  local function rect(x,y,width,height,ink)
    nr=nr+1
    local t=ui.rects[nr] or Sk.rect(host,ink)
    ui.rects[nr]=t
    Sk.fill(t,ink)
    place(t,host,x,y,width,height)
  end
  local function button(x,y,width,height,label,action,ink,bg,tip,centre,icon)
    nb=nb+1
    local b=ui.buttons[nb]
    if not b then
      b=frame("Button",host)
      ui.buttons[nb]=b
      b.bg=Sk.rect(b,dark)
      call(b.bg,"SetAllPoints",b)
      b.fs=Sk.text(b,"line")
      call(b,"SetScript","OnEnter",function()
        if b.pick then Sk.fill(b.bg,highlight) end
        if b.hint then Sk.tipShow(b,b.hint) end
      end)
      call(b,"SetScript","OnLeave",function()
        Sk.fill(b.bg,b.fill,b.fill and 1 or 0)
        Sk.tipHide()
      end)
      call(b,"SetScript","OnClick",function()
        Sk.tipHide()
        if b.pick then NS.Redesign.activate(b.pick) end
      end)
    end
    b.fill,b.pick,b.hint=bg,action,type(tip)=="table" and tip or {tip or label}
    place(b,host,x,y,width,height)
    Sk.fill(b.bg,bg,bg and 1 or 0)
    local file=icon and NS.WikiPage.icon(icon)
    local inset=centre and 1 or 6
    if file and file.file then
      if not b.pic then b.pic=select(2,call(b,"CreateTexture",nil,"ARTWORK")) end
      call(b.pic,"SetTexture",file.file)
      place(b.pic,b,2,2,height-4,height-4)
      inset=height+4
    elseif b.pic then call(b.pic,"Hide") end
    place(b.fs,b,label=="" and 0 or inset,0,label=="" and width or width-inset-2,height)
    call(b.fs,"SetJustifyH",centre and "CENTER" or "LEFT")
    Sk.ink(b.fs,ink or ivory)
    call(b.fs,"SetText",label or "")
    return b
  end

  -- Consecutive depths share a horizontal lane. Forks receive separate
  -- badges and join each other only at their actual successor.
  local top=0
  local state=ctx.state
  local track=v.track or {}
  if #track>0 then
    local tile=ctx.small and 35 or 46
    local rewards=v.endRewards or {}
    local span=w-54-#rewards*(tile+5)
    local depths=track[#track].depth
    local cap=max(3,floor(span/142))
    if ctx.small and depths>5 and depths<=10 then cap=math.ceil(depths/2) end
    local lines,coords={},{}
    local total=0
    local batch,prevDepth=0,nil
    local selected=1
    for i,n in ipairs(track) do
      if prevDepth~=n.depth then batch=batch+1 end
      prevDepth=n.depth
      local line=floor((batch-1)/cap)+1
      local bucket=lines[line] or {count=0,lanes=1}
      lines[line]=bucket
      local col=(batch-1)%cap+1
      bucket.count=max(bucket.count,col)
      bucket.lanes=max(bucket.lanes,n.lane)
      if n.selected then selected=i end
      coords[n.id]={col=col,line=line,done=n.state=="Done"}
    end
    local laneHeight=ctx.small and 43 or 54
    for _,line in ipairs(lines) do
      line.top=total
      total=total+line.lanes*laneHeight
    end
    local visible=min(total,floor((h*.42)/laneHeight)*laneHeight)
    local offset=0
    local function yFor(n)
      return lines[coords[n.id].line].top+(n.lane-1)*laneHeight
    end
    local maxOffset=total-visible
    offset=max(0,min(maxOffset,state.trackOffset or yFor(track[selected])-visible+laneHeight))
    rect(0,0,w,visible+8,card)
    for _,n in ipairs(track) do
      local c=coords[n.id]
      local line=lines[c.line]
      c.y=yFor(n)-offset+5
      c.width=span/line.count
      c.x=27+(c.col-.5)*c.width
      c.visible=c.y>=5 and c.y<visible
    end
    local function stroke(x,y,len,vertical,done)
      if len<=0 then return end
      -- Bound the number of pooled textures even on wide one-step rows.
      local stride=done and len or max(9,math.ceil(len/7))
      for d=0,len-1,stride do
        local size=done and len or min(len-d,floor(stride/2))
        rect(x+(vertical and 0 or d),y+(vertical and d or 0),vertical and 2 or size,
          vertical and size or 2,done and gold or rule)
      end
    end
    for _,n in ipairs(track) do
      local c=coords[n.id]
      for _,parentId in ipairs(n.before) do
        local p=coords[parentId]
        if p and p.line~=c.line then
          -- Wrapped rows carry the edge off the right and back in on the left.
          if p.visible then stroke(p.x+17,p.y+10,span+27-p.x-17,false,p.done) end
          if c.visible then stroke(27,c.y+10,c.x-44,false,p.done) end
        elseif p and p.x<c.x and (p.visible or c.visible) then
          local mx=floor(c.x-c.width/2)
          if p.visible then stroke(p.x+17,p.y+10,mx-p.x-17,false,p.done) end
          local y=max(2,min(c.y,p.y)+10)
          stroke(mx,y,min(visible+6,max(c.y,p.y)+10)-y,true,p.done)
          if c.visible then stroke(mx,c.y+10,c.x-mx-17,false,p.done) end
        end
      end
    end
    local last=coords[track[#track].id]
    if last.visible and #rewards>0 then
      stroke(last.x+17,last.y+10,span+27-last.x-17,false,last.done)
      for i,r in ipairs(rewards) do
        button(span+29+(i-1)*(tile+5),last.y,tile,tile,"",r.link,gold,rule,
          {r.value,r.label,track[#track].name},false,{item=r.link.id,fallback=134400})
      end
    end
    for _,n in ipairs(track) do
      local c=coords[n.id]
      if c.visible then
        local ink=n.selected and gold or n.state=="Done" and green or n.state=="Locked" and dim or ivory
        local link=n.action
        if n.selected and n.id==tonumber(ctx.id) then link=nil end
        if n.state=="In your log" or n.state=="Ready to turn in" then rect(c.x-16,c.y-3,32,2,gold) end
        if n.state=="Done" then rect(c.x-16,c.y-3,32,2,green) end
        button(c.x-16,c.y,32,21,n.number,link,n.selected and dark or ink,n.selected and gold or dark,n.tip,true)
        local title=(n.level and n.level>0 and (n.level.." ") or "")..n.name
        button(c.x-c.width/2,c.y+21,c.width,20,title,link,ink,nil,n.tip,true)
      end
    end
    local function change(delta)
      state.trackOffset=max(0,min(maxOffset,offset+delta))
      ctx.refresh()
    end
    if offset>0 then button(1,5,23,23,"^",function() change(-laneHeight) end,gold,dark,"Earlier stages",true) end
    if offset<maxOffset then button(w-24,5,23,23,"v",function() change(laneHeight) end,gold,dark,"Later stages",true) end
    top=visible+14
  end

  local left=v.zone and floor(w*(#track>0 and .55 or .47)) or w
  local x,rw=left+7,w-left-7
  local height=h-top
  rect(0,top,left,height,dark)
  if v.zone then rect(x,top,rw,height,card) end
  local nav=v.pager
  local inset=nav and 30 or 4
  if nav then
    button(1,top,left-163,27,#track>0 and v.title or "Quest chain",v.tabs[#track>0 and 1 or 4].action,blue,card)
    button(left-161,top+1,26,25,"<",nav.previous,nav.previous and gold or dim,dark,nav.previousName or "First quest",true)
    button(left-135,top+1,107,25,"Step "..nav.number,v.tabs[4].action,gold,dark,"Quest chain",true)
    button(left-28,top+1,26,25,">",nav.following,nav.following and gold or dim,dark,nav.nextName or "Last quest",true)
  end
  local count=floor((height-inset-2)/23)
  local start=max(0,min(state.scroll or 0,#v.content-count))
  ui.scroll=function(delta)
    state.scroll=max(0,min(start+delta,#v.content-count))
    ctx.refresh()
  end
  call(host,"EnableMouseWheel",true)
  call(host,"SetScript","OnMouseWheel",function(_,delta) ui.scroll(-delta*3) end)
  for i=1,min(count,#v.content-start) do
    local r=v.content[start+i]
    local y=top+inset+(i-1)*23
    local value=r.cells and r.cells[1]
    local width=value and value~="" and floor(left*(#value>28 and .54 or .64)) or left-9
    local selected=state.questLine==start+i
    local bg=selected and highlight or r.section and card or nil
    local ink=r.section and gold or r.action and blue or ivory
    button(3,y,width,22,r.label,r.action,ink,bg,r.tip,false,r.icon)
    if width<left-9 then button(width+3,y,left-width-10,22,value,r.action,dim,bg,r.tip) end
    if r.progress then rect(5,y+21,(left-15)*r.progress,2,green) end
  end
  if count<#v.content then
    local grip=max(12,floor(count*count*23/#v.content))
    rect(left-5,top+inset+floor((count*23-grip)*start/(#v.content-count)),3,grip,rule)
  end

  local function finish()
    for i=nb+1,#ui.buttons do
      local b=ui.buttons[i]
      call(b,"Hide")
      b.pick,b.hint=nil,nil
    end
    for i=nr+1,#ui.rects do call(ui.rects[i],"Hide") end
    v.visible=count
  end
  -- Group the recorded locations by zone and use Candle's own map and
  -- projection. A missing position remains unplotted.
  local zone=v.zone
  call(ui.map,"Hide")
  if not zone then return finish() end
  button(x+2,top+1,80,28,"Where",nil,gold)
  local tw=min(145,floor((rw-90)/#v.zones))
  for i,z in ipairs(v.zones) do
    button(x+rw-4-(#v.zones-i+1)*tw,top+3,tw-2,23,z.zone,z.choose,
      z==zone and gold or dim,z==zone and highlight or dark,z.zone,true)
  end
  local mapHeight=height-93
  local shown
  if not v.choices and mapHeight>50 then
    local spec={map=zone.map,zone=zone.zone,label=zone.zone}
    NS.WikiMap.embed(spec,zone.points,{},"Where")
    place(ui.map,host,x+5,top+31,rw-10,mapHeight)
    shown=NS.WikiMap.thumb(ui.map,spec)
    if shown and NS.CompendiumPlaces and NS.CompendiumPlaces.bind then
      ui.unbind=NS.CompendiumPlaces.bind(ui.map,v.pickPin)
    end
  end
  if not shown then
    call(ui.map,"Hide")
    if #zone.points>0 then
      rect(x+6,top+31,rw-12,mapHeight,dark)
      local points=v.choices or zone.points
      local capacity=max(1,floor(mapHeight/23)-1)
      local start=min(state.pointStart or 0,max(0,#points-capacity))
      local function move(amount)
        return function() state.pointStart=max(0,start+amount) ctx.refresh() end
      end
      button(x+6,top+31,rw-160,23,v.choices and "Nearby stops" or "Recorded positions",nil,dim)
      if v.choices then button(w-77,top+31,71,22,"Map",v.closePins,gold,card,nil,true) end
      if #points>capacity then
        button(w-149,top+31,32,22,"<",start>0 and move(-capacity),start>0 and gold or dim,card,"Earlier stops",true)
        local more=start+capacity<#points
        button(w-114,top+31,32,22,">",more and move(capacity),more and gold or dim,card,"More stops",true)
      end
      for i=1,min(#points-start,capacity) do
        local p=points[start+i]
        local at=string.format("%s  %.1f, %.1f    %s",p.number,p.x,p.y,p.name)
        button(x+6,top+31+i*23,rw-12,23,at,p.link or {kind="place",id=zone.map},blue,nil,p.tip)
      end
    else
      button(x+6,top+31,rw-12,mapHeight,"No recorded position",nil,dim,dark,nil,true)
    end
  end
  local function person(step,caption,x1,width)
    local found
    for _,r in ipairs(v.contacts) do
      if r.step==step then
        found=found or r
        if r.map==zone.map then found=r break end
      end
    end
    local y=h-59
    local name=found and found.who or "Unknown"
    local where=found and found.zone or "Location unknown"
    local a=found and found.link
    local tip={name,where,found and found.at}
    button(x1,y,width,17,caption,nil,dim)
    button(x1,y+16,width,21,name,a,a and blue or ivory,nil,tip)
    button(x1,y+37,width,20,where,found and found.map and {kind="place",id=found.map},dim,nil,tip)
  end
  local cw=floor((rw-85)/2)
  person("Take it","Giver",x+4,cw)
  person("Hand in","Hand-in",x+4+cw,cw)
  button(w-77,h-42,71,28,"Zone",{kind="place",id=zone.map},gold,dark,zone.zone,true)
  finish()
end

-- Use the page's resolved contacts and route links. Delivery variants can
-- change the destination without changing the character's eligibility.
local function nextAction(ctx,v,state,heading)
  local out=v.content
  if state=="Done" then
    for _,s in ipairs(ctx.model.sections) do
      if s.title=="Tree" then
        for _,row in ipairs(s.rows) do
          if row.relation=="opens" or row.relation=="to" or row.relation=="child" then
            if #out==0 then heading("Follow-up quests") end
            add(out,row.name,row.step,s.link(row))
          end
        end
      end
    end
  elseif state=="In your log" then
    local total,done,known=0,0,0
    for _,r in ipairs(v.body or v.rows) do
      if r.objective then
        total=total+1
        local have,need=r.label:match("^(%d+)%s*/%s*(%d+)")
        if have and tonumber(need)>0 then
          known=known+1
          if tonumber(have)>=tonumber(need) then done=done+1 end
        end
      end
    end
    if known>0 and known==total then
      heading("In progress")
      add(out,done.." of "..total.." objectives complete")
    end
  elseif state and (state=="Locked" or state=="Locked out" or state=="Not for you" or state:match("^Needs level")) then
    heading("Requirements")
    for _,f in ipairs(v.detail.lines) do
      if f.label=="Needs" or f.label=="Class" or f.label=="Reputation" or f.label=="Side"
        or (f.action and f.action.kind=="quest" and f.label~="Next" and f.label~="Related step") then
        add(out,f.value,f.label,f.action)
      end
    end
    if #out==1 then add(out,state) end
  else
    local take=state=="Can take"
    for _,r in ipairs(v.contacts) do
      if r.step==(take and "Take it" or "Hand in") then
        if #out==0 then heading(take and "Accept from" or state=="Ready to turn in" and "Turn in to" or "Destination") end
        add(out,r.who or "Unknown",r.zone,r.link)
      end
    end
  end
end

function Q.presentation(ctx,v,active,statusText)
  locations(ctx,v)
  v.icon="Interface\\GossipFrame\\"..(statusText=="Can take" and "AvailableQuestIcon" or "ActiveQuestIcon")
  v.activeLabel=({objectives="Objectives",chain="Quest chain",rewards="Rewards",description="Description"})[active]
  local content={}
  v.content=content
  local function heading(name) add(content,name).section=true end
  local isObjective=active=="objectives" or active=="chain"
  if isObjective then
    nextAction(ctx,v,statusText,heading)
    if active=="chain" or #content>0 then heading("Objectives") end
  end
  local related,secondary={},false
  for i,r in ipairs(v.body or v.rows) do
    local have,need=(r.label or ""):match("^(%d+)%s*/%s*(%d+)")
    if have and tonumber(need)>0 then r.progress=min(1,tonumber(have)/tonumber(need)) end
    if r.related then secondary=true end
    if secondary then related[#related+1]=r
    elseif i~=1 or r.label~=v.activeLabel then content[#content+1]=r end
  end
  if active=="chain" then
    for _,r in ipairs(v.rows) do
      if not r.node then content[#content+1]=r end
    end
    if #(v.track or {})==0 then add(content,v.empty) end
  end
  if #content==0 then add(content,v.empty) end
  if isObjective and (not ctx.small or active=="chain") and #(ctx.model.facts or {})>0 then
    heading("Rewards")
    for _,group in ipairs(ctx.model.facts) do
      for _,f in ipairs(group) do add(content,f.value or "Unknown",f.label,f.link,f.icon) end
    end
  end
  if v.words and #v.words>0 then
    local line=add(content,"Description",ctx.state.showWords and "Hide" or "Show",function()
      ctx.state.showWords=not ctx.state.showWords
      ctx.refresh()
    end)
    line.section=true
    if ctx.state.showWords then
      for _,r in ipairs(v.words) do content[#content+1]=r end
    end
  end
  for _,r in ipairs(related) do content[#content+1]=r end
  heading("Quest information")
  for _,l in ipairs(v.detail.lines) do add(content,l.label,l.value,l.action) end
  v.customKey="QuestDetail"
  v.custom=function(host,w,h) paint(host,w,h,v,ctx) end
  v.onKey=function(k)
    local state=ctx.state
    if (k=="LEFT" or k=="RIGHT") and v.pager then
      local other=v.pager[k=="LEFT" and "previous" or "following"]
      if other then return ctx.activate(other) end
    elseif k=="ENTER" then
      local r=content[state.questLine or 0]
      if r and r.action then return ctx.activate(r.action) end
    elseif k=="UP" or k=="DOWN" then
      local delta=k=="UP" and -1 or 1
      local i=(state.questLine or (state.scroll or 0))+delta
      while content[i] and not content[i].action do i=i+delta end
      if content[i] then
        state.questLine=i
        state.scroll=min(i-1,max(state.scroll or 0,i-(v.visible or 1)))
        ctx.refresh()
      end
    end
  end
end

NS.Redesign.register("QuestDetail",Q.build)
return Q
