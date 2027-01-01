-- The right side of the native Home. Keep game data and navigation separate from pooled drawing.
local NS=KoboldsCandleNS
local Tracker={}
NS.CompendiumHomeTracker=Tracker
local min,max,floor=math.min,math.max,math.floor
local cream={1,.9,.7}
local ink={.93,.86,.76}
local dim={.7,.63,.52}
local blue={.38,.68,1}
local gold={.87,.66,.27}
local green={.38,.78,.45}
local brown={.16,.13,.1}
local dark={.066,.053,.043}
local bronze={.34,.265,.17}
local logTint={.48,.42,.32}
local icon="Interface\\Icons\\"
local function action(k,id,v) return {kind=k,id=id,variant=v} end
local function row(list,label,to,value,pic)
  local r={label=label,action=to,value=value and tostring(value),icon=pic}
  list[#list+1]=r
  return r
end
local function header(list,label,to)
  row(list,label,to).heading=true
end
local function byName(a,b) return a.label<b.label end
local function services(left,m,ctx)
  local z=m.zone
  header(left,"Zone tracker",action("people",z.id))
  local function service(k)
    return function()
      ctx.activate(action("people",z.id))
      local e=NS.Wiki.current()
      if e and e.kind=="people" and e.id==z.id then
        local visit=NS.Wiki.visit()
        visit.redesign=visit.redesign or {}
        visit.redesign.service=k
        ctx.refresh()
      end
    end
  end
  local counts=m.serviceCounts or {}
  local missing=m.scan and "…" or "—"
  row(left,"Trainers",service("trainer"),counts.trainer or missing,icon.."INV_Misc_Book_09").tip="Trainers · Unique recorded NPCs on both sides"
  row(left,"Vendors",service("vendor"),counts.vendor or missing,icon.."INV_Misc_Bag_10").tip="Vendors · Unique recorded NPCs on both sides"
  local boxes=NS.CompendiumMailboxes and NS.CompendiumMailboxes[z.map]
  local seen,n={},0
  for _,b in ipairs(boxes or {}) do
    if b.x and b.y then
      local key=b.x..":"..b.y
      if not seen[key] then seen[key]=true n=n+1 end
    end
  end
  row(left,"Mailboxes",action("people",z.id,"mail"),n>0 and n or "—",icon.."INV_Letter_15").tip="Mailboxes · Known locations only. Coverage may be incomplete."
end

-- Client FileDataIDs from the gathering item index, also available before
-- GetItemInfo resolves. Never draw the cache's question-mark texture here.
local art={
  [2770]=134566,[2771]=134579,[2772]=134572,[2775]=135242,[2776]=134571,
  [3858]=134576,[7911]=134580,[10620]=134578,[11370]=134575,
  [765]=134190,[785]=133436,[2447]=133939,[2449]=134187,[2450]=134412,
  [2453]=134181,[3356]=134183,[3357]=134413,[3820]=134191,[3821]=134196,
  [4625]=134200,[8831]=134198,[8836]=134194,[8846]=134197,[13466]=134219,
}
local function resources(left,nodes,map)
  if not nodes or #nodes==0 then
    row(left,nodes and "No resources recorded" or "Resource data unavailable",action("gathering",nil,tostring(map))).muted=true
    return
  end
  local groups={{title="Mining",id=186},{title="Herbalism",id=182}}
  local seen={}
  for _,n in ipairs(nodes) do
    if n.name and n.object then
      local group=n.kind=="herb" and groups[2] or groups[1]
      local r=seen[n.name]
      if not r then
        local want=n.name:gsub("^Ooze Covered ",""):gsub(" Deposit$"," Ore"):gsub(" Vein$"," Ore"):gsub("^Small ",""):gsub("^Rich ","")
        local item,source
        for _,id in ipairs(n.items or {}) do
          local name=(NS.WikiProfData.item(id) or {}).name
          if name==want or name==n.name or not item then item,source=id,name end
        end
        local fallback=icon..(n.kind=="herb" and "Trade_Herbalism" or "Trade_Mining")
        r=row(group,n.name,action("node",n.object,tostring(map)),nil,art[item] or fallback)
        r.tip=n.name.." · "..(source or group.title)
        r.skill=n.skill or 9999
        r.count,r.points=0,{}
        seen[n.name]=r
      end
      local object=NS.DB.object and NS.DB.object(n.object)
      local points=object and object.spawns and object.spawns[map]
      if points and #points>0 then
        for _,p in ipairs(points) do
          if p[1] and p[2] then
            local key=p[1]..":"..p[2]
            if not r.points[key] then r.points[key]=true r.count=r.count+1 end
          end
        end
      elseif n.spawns then r.count=r.count+n.spawns else r.incomplete=true end
      r.value=r.incomplete and (r.count==0 and "—" or r.count.."+") or tostring(r.count)
    end
  end
  for _,group in ipairs(groups) do
    if #group>0 then
      row(left,group.title.." · recorded points",action("gathering",group.id,tostring(map))).muted=true
      table.sort(group,function(a,b) return a.skill<b.skill or a.skill==b.skill and byName(a,b) end)
      for _,r in ipairs(group) do left[#left+1]=r end
    end
  end
end

local function links(right,m,relevance,ctx)
  local z,env,P=m.zone,m.env or {},NS.WikiPlaceData
  local side=env.side
  for _,f in ipairs(m.flights or {}) do
    if not side or f.side==side or (f.side~="A" and f.side~="H") then
      if #right==0 then header(right,"Flight points",action("place",z.id)) end
      local name=P.fpName(f)
      local r=row(right,name,action("place",z.id,name),nil,icon.."INV_Feather_01")
      r.link=not env.taxi or env.taxi[f.id]
      if env.taxi and env.taxi[f.id] then r.value="Known" r.colour=green end
    end
  end
  local doors=P.doors(z.map)
  local dungeon,raid
  for _,d in ipairs(doors) do
    if d.kind=="raid" then raid=true elseif d.kind=="dungeon" then dungeon=true end
  end
  if dungeon or raid then
    local section=action("dungeons")
    section.tab=dungeon and raid and "all" or raid and "raids" or "dungeons"
    header(right,dungeon and raid and "Dungeons and raids" or raid and "Raids" or "Dungeons",section)
  end
  for _,d in ipairs(doors) do
    if d.kind=="dungeon" or d.kind=="raid" then
      local zone=NS.DB.zone(d.key,side)
      local value
      if zone and zone.quests then
        local done,total=0,0
        for _,id in ipairs(zone.quests) do
          if not NS.Wiki.hidden("quest",id,env) then
            total=total+1
            if env.done and env.done[id] then done=done+1 end
          end
        end
        if total>0 then value=(env.done and done or "—").." / "..total.." quests" end
      end
      local r=row(right,d.name,action("dungeon",d.key),value,NS.WikiPlace.instanceIcon(d.kind=="raid"))
      r.link=true
      local levels=P.levels(d.key)
      if levels and levels.lo then
        r.level="Lv "..levels.lo..(levels.hi and levels.hi~=levels.lo and "–"..levels.hi or "")
        r.tip=d.name.." · "..r.level..(value and " · "..value or "")
      end
    end
  end
  local factions={}
  for _,f in ipairs(m.reps or m.summary or {}) do
    local a=f.action
    if type(a)=="table" and a.kind=="faction" and NS.CompendiumReputation.allowed(a.id) then
      factions[#factions+1]=f
    end
  end
  table.sort(factions,function(a,b)
    local l,r=relevance[a.action.id] or 0,relevance[b.action.id] or 0
    return l>r or l==r and a.label<b.label
  end)
  if #factions>0 then
    local expanded=ctx.state.expandedFactions==z.key
    local title=row(right,"Reputation",action("rep"))
    title.heading=true
    if #factions>2 then
      title.value=expanded and "Show less" or "All "..#factions
      title.action=function()
        ctx.state.expandedFactions=not expanded and z.key or nil
        ctx.refresh()
      end
    end
    for i=1,expanded and #factions or min(#factions,2) do
      local f=factions[i]
      local a=f.action
      local p=NS.WikiFactionData.mine(a.id,env)
      local r=row(right,f.label,a,p and p.standing or "Unknown")
      r.colour=dim
      if p and p.cap and p.cap>0 then
        r.ratio=p.within/p.cap
        r.colour=p.value< -3000 and {.94,.24,.11} or p.value<0 and {.94,.48,.14} or p.value<3000 and gold or green
        r.tip=f.label.." · "..p.standing.." · "..p.within.." / "..p.cap
      end
    end
  end
end

local priority={ready=1,active=2,open=3}
local function chains(right,m,relevance)
  local z,env=m.zone,m.env or {}
  local snapshot=m.progress and m.progress.quests
  local zone=m.progress and m.progress.zone or NS.DB.zone(z.key,env.side)
  local list={}
  -- The count already reconciles refiled quests and filters hidden IDs.
  -- Use the same ordered snapshot for chains and faction relevance.
  for _,id in ipairs(m.progress and m.progress.ids or zone and zone.quests or {}) do
    local q
    if snapshot then q=snapshot[id]
    elseif not NS.Wiki.hidden("quest",id,env) then q=NS.DB.quest(id,env.side) end
    if q then
      for _,reward in ipairs(q.repReward or {}) do
        local id=reward[1]
        if id then relevance[id]=(relevance[id] or 0)+1 end
      end
      local function outside(ids)
        local best,rank=nil,5
        for _,prev in ipairs(ids or {}) do
          local key=type(prev)=="number" and math.abs(prev)
          local before=key and (snapshot and snapshot[key] or NS.DB.quest(key,env.side))
          if before and before.home and before.home~=z.key and not NS.Wiki.hidden("quest",key,env) then
            local state=NS.Rules and NS.Rules.state(before,env)
            local score=priority[state] or 4
            if state~="never" and state~="lost" and state~="done" and score<rank then best,rank=key,score end
          end
        end
        return best,rank
      end
      local before,rank=outside(q.preAny and #q.preAny>0 and q.preAny or q.preAll)
      local state=before and ((m.progress and m.progress.states and m.progress.states[id]) or (NS.Rules and NS.Rules.state(q,env)))
      if before and not priority[state] and state~="done" and state~="never" and state~="lost" then
        local r=row(list,NS.WikiQuest.questName(before,env),action("quest",id))
        local nextName=NS.WikiQuest.questName(id,env)
        r.leadAction=action("quest",before)
        r.rank,r.levelOrder=rank,q.level or 0
        r.repeated=r.label==nextName
        r.note="> "..nextName..(r.repeated and " (next step)" or "")
      end
    end
  end
  header(right,#list>0 and "Zone Chains Started Elsewhere" or "Quest chains",action("questTrees",z.key))
  table.sort(list,function(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if a.repeated~=b.repeated then return not a.repeated end
    if a.levelOrder~=b.levelOrder then return a.levelOrder<b.levelOrder end
    if a.label~=b.label then return byName(a,b) end
    return a.action.id<b.action.id
  end)
  for _,r in ipairs(list) do right[#right+1]=r end
end

function Tracker.rows(m,ctx)
  local left,right={},{}
  if not m.zone then return left,right end
  services(left,m,ctx)
  resources(left,m.nodes,m.zone.map)
  local quests,relevance={},{}
  chains(quests,m,relevance)
  links(right,m,relevance,ctx)
  for _,r in ipairs(quests) do right[#right+1]=r end
  if m.towns and #m.towns>0 then
    header(left,"Towns",action("place",m.zone.id))
    for _,town in ipairs(m.towns) do row(left,town.name,action("place",m.zone.id,town.name)).link=true end
  end
  return left,right
end

local S=NS.Skin
local call=S and S.call
local function place(f,parent,x,y,w,h)
  call(f,"ClearAllPoints")
  call(f,"SetPoint","TOPLEFT",parent,"TOPLEFT",x,-y)
  call(f,"SetSize",max(1,w),max(1,h))
  call(f,"Show")
end
local function text(c,slot,label,x,y,w,h,role,size,colour,align)
  if not label or w<4 then return end
  local f=c[slot] or S.text(c.b,role)
  c[slot]=f
  S.font(f,role,size)
  S.ink(f,colour)
  call(f,"SetJustifyH",align or "LEFT")
  place(f,c.b,x,y,w,h)
  label=tostring(label)
  call(f,"SetText",label)
  local n=#label
  while n>0 and S.textWidth(f,role)>w-1 do
    n=n-1
    while n>0 and label:byte(n+1)>=128 and label:byte(n+1)<192 do n=n-1 end
    call(f,"SetText",label:sub(1,n).."...")
  end
end
local function bar(c,x,y,w,h,ratio,colour)
  c.track=c.track or S.rect(c.b,{.038,.032,.025},"BORDER")
  place(c.track,c.b,x,y,w,h)
  if ratio and ratio>0 then
    c.fill=c.fill or S.rect(c.b,colour,"ARTWORK")
    S.fill(c.fill,colour)
    place(c.fill,c.b,x,y,min(w,floor(w*ratio)),h)
  end
end
local function newControl(parent)
  local ok,b=pcall(CreateFrame,"Button",nil,parent)
  if not ok then error(b) end
  local c={b=b}
  call(S.rect(b,gold,"HIGHLIGHT",0,.10),"SetAllPoints",b)
  call(b,"SetScript","OnClick",function()
    S.tipHide()
    if c.action then c.activate(c.action) end
  end)
  call(b,"SetScript","OnEnter",function() if c.tip then S.tipShow(b,{c.tip}) end end)
  call(b,"SetScript","OnLeave",function() S.tipHide() end)
  return c
end
local function exploration(map,env)
  if not map or not env.mine or not NS.Map or not NS.DataMaps then return end
  local shipped=NS.DataMaps[map]
  if not shipped or #shipped==0 then return end
  local live=NS.Map.livePieces(map)
  if #live==0 then return end
  local pieces,counts=NS.Map.unionPieces({{name="live",list=live},{name="pack",list=shipped}})
  return counts.live.." / "..#pieces
end
local function caption(m)
  local z,P=m.zone,NS.WikiPlaceData
  local parts={}
  local name=P.CONT_NAME[P.continentOf(z.key)]
  if name then parts[1]=name end
  if P.CITIES[z.name] then parts[#parts+1]="City" end
  local side=({A="Alliance",H="Horde",neither="Contested"})[z.side]
  if side then parts[#parts+1]=side end
  if m.levels and m.levels.lo then
    local l=m.levels
    parts[#parts+1]="Levels "..l.lo..(l.hi and l.hi~=l.lo and "–"..l.hi or "")
  end
  return table.concat(parts," · ")
end

function Tracker.draw(parent,w,h,m,ctx)
  local pool=parent.homeTracker or {}
  parent.homeTracker=pool
  local count=0
  local small=w<550
  local function control(x,y,bw,bh,to,tip,wheel)
    count=count+1
    local c=pool[count] or newControl(parent)
    pool[count]=c
    for _,key in ipairs({"label","sub","value","pic","bg","track","fill","line","log"}) do call(c[key],"Hide") end
    c.action,c.activate,c.tip=to,ctx.activate,tip
    place(c.b,parent,x,y,bw,bh)
    call(c.b,"EnableMouseWheel",wheel~=nil)
    call(c.b,"SetScript","OnMouseWheel",wheel)
    return c
  end
  local function finish()
    for i=count+1,#pool do
      local c=pool[i]
      c.action,c.activate,c.tip=nil,nil,nil
      call(c.b,"SetScript","OnMouseWheel",nil)
      call(c.b,"Hide")
    end
  end
  local z,p=m.zone,m.progress
  if not z then
    call(pool.band,"Hide")
    text(control(0,0,w,40),"label","No matching zones",0,0,w,40,"pgTitle",18,cream)
    return finish()
  end
  local zone=action("place",z.id)
  local all=action("quests",nil,z.key)
  local gap=small and 5 or 9
  local bw=small and 84 or 100
  local headH=small and 51 or 63
  local titleW=w-bw*2-3*gap
  local c=control(0,0,titleW,headH,zone,z.name)
  text(c,"label",z.name,0,0,titleW,headH-20,"pgTitle",small and 20 or 27,cream)
  text(c,"sub",caption(m),0,headH-21,titleW,18,"pgNote",11,dim)
  local function button(i,label,to)
    local b=control(w-(bw+gap)*i,2,bw,26,to,label)
    b.bg=b.bg or S.rect(b.b,brown)
    S.fill(b.bg,i==1 and {.26,.19,.105} or brown)
    place(b.bg,b.b,0,0,bw,26)
    if not b.edge then b.edge=S.edge(b.b,i==1 and gold or bronze) end
    text(b,"label",label,2,0,bw-4,26,"pgBody",13,cream,"CENTER")
  end
  button(2,"All quests",all)
  button(1,NS.WikiPlaceData.CITIES[z.name] and "Open city" or "Open zone",zone)
  local bandH=small and 63 or 69
  pool.band=pool.band or S.rect(parent,dark)
  place(pool.band,parent,0,headH,w,bandH)
  local map=exploration(z.map,m.env or {})
  local doneW=min(260,floor(w*(small and .30 or .4)))
  local function stat(x,sw,value,label,to)
    local a=control(x,headH,sw,bandH,to,label)
    text(a,"label",value,9,8,sw-14,21,"pgBody",16,cream)
    text(a,"sub",label,9,28,sw-14,18,"pgNote",11,to and ink or dim)
    if to and label then
      a.line=a.line or S.rect(a.b,gold)
      S.fill(a.line,gold)
      place(a.line,a.b,9,44,min(sw-14,floor(S.textWidth(a.sub,"pgNote"))),1)
    end
    return a
  end
  local done=stat(0,doneW,(p.done or "—").." / "..(p.total or "—"),nil,all)
  bar(done,9,30,doneW-20,8,p.done and p.total and p.total>0 and p.done/p.total,gold)
  if p.total and p.total>0 and p.log and p.log>0 then
    local width=doneW-20
    local offset=floor(width*(p.done or 0)/p.total)
    done.log=done.log or S.rect(done.b,logTint,"ARTWORK")
    if offset<width then place(done.log,done.b,9+offset,30,min(width-offset,floor(width*p.log/p.total)),8) end
  end
  done.tip="Quests done · "..(p.done or "—").." completed, "..(p.log or "—").." in your log"
  text(done,"sub","Quests done",9,40,doneW-14,17,"pgNote",11,dim)
  local sw=floor((w-doneW)/3)
  stat(doneW,sw,p.log or "—","In your log",m.inLog or all)
  stat(doneW+sw,sw,p.available or "—","Available",m.available)
  local uncovered=stat(doneW+2*sw,sw,map or "—","Map uncovered")
  uncovered.tip=map and "Explored map sections · "..map or "Exploration data unavailable for this zone"

  local top=headH+bandH+(small and 6 or 12)
  local half=floor((w-gap*2)/2)
  local state=ctx.state
  if state.trackerZone~=z.key then state.trackerZone=z.key state.leftRow=nil state.rightRow=nil end
  -- Scrolling only changes which rows fit. A normal data refresh replaces
  -- the row snapshot and every visible wheel handler.
  local paintRows
  local function column(x,list,key)
    local unit=small and 20 or 25
    local function height(r) return r.note and unit+17 or r.heading and unit+5 or unit end
    local room=h-top
    local last=#list+1
    local used=0
    while last>1 and used+height(list[last-1])<=room do
      last=last-1
      used=used+height(list[last])
    end
    local start=min(state[key] or 1,max(1,last))
    local function wheel(_,d)
      local target=min(max(1,last),max(1,start-d))
      if target==start then return end
      state[key]=target
      S.tipHide()
      paintRows()
    end
    local y=top
    for i=start,#list do
      local r=list[i]
      local rh=height(r)
      if y+rh>h then break end
      local tip=r.tip or (r.label..(r.value and " · "..r.value or "")..(r.note and " · "..r.note or ""))
      local b=control(x,y,half-4,r.note and unit or rh,r.leadAction or r.action,tip,wheel)
      local l=r.heading and 1 or 6
      local right=half-11
      if r.icon then
        if not b.pic then b.pic=b.b:CreateTexture(nil,"ARTWORK") end
        local visible
        if type(r.icon)=="table" and r.icon.instanceKind then
          visible=NS.WikiPlace.paintInstanceIcon(b.pic,r.icon)
        else
          local resolved=NS.WikiPage.icon(r.icon)
          if resolved and resolved.file then
            call(b.pic,"SetVertexColor",1,1,1)
            call(b.pic,"SetTexture",resolved.file)
            call(b.pic,"SetTexCoord",.07,.93,.07,.93)
            visible=true
          end
        end
        if visible then
          place(b.pic,b.b,l,floor((rh-16)/2),16,16)
          l=l+22
        end
      end
      if r.ratio then
        local width=small and 31 or 54
        right=right-width
        bar(b,right,floor(rh/2)-2,width,4,r.ratio,r.colour)
        right=right-4
      end
      if r.value then
        text(b,"value",r.value,l,0,right-l,rh,"pgBody",small and 12 or 13,r.colour or cream,"RIGHT")
        right=right-floor(S.textWidth(b.value,"pgBody"))-7
      end
      if r.level and not small and right-l>145 then
        text(b,"sub",r.level,right-64,0,64,rh,"pgNote",11,dim,"RIGHT")
        right=right-70
      end
      local role=r.muted and "pgNote" or "pgBody"
      text(b,"label",r.label,l,0,right-l,r.note and unit or rh,role,r.heading and (small and 14 or 16) or r.muted and 11 or 13,
        r.heading and cream or r.link and blue or r.muted and dim or ink)
      if r.note then
        b=control(x,y+unit,half-4,17,r.action,r.note,wheel)
        text(b,"sub",r.note,l,0,right-l,17,"pgNote",11,dim)
      end
      if not r.heading then
        b.line=b.line or S.rect(b.b,brown)
        S.fill(b.line,brown)
        place(b.line,b.b,3,r.note and 16 or rh-1,half-10,1)
      end
      y=y+rh
    end
    if last>1 then
      local bh=max(10,floor(room*room/(room+(last-1)*unit)))
      local c=control(x+half-3,top,3,room,nil,nil,wheel)
      bar(c,0,floor((room-bh)*(start-1)/(last-1)),3,bh,1,bronze)
    end
  end
  local left,right=Tracker.rows(m,ctx)
  local fixed=count
  paintRows=function()
    count=fixed
    column(0,left,"leftRow")
    column(w-half,right,"rightRow")
    finish()
  end
  paintRows()
end
