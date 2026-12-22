-- Quest index and level bands. WikiQuest owns visibility, sliced work and
-- re-evaluation on quest events. Previewing a level only changes the range.
local NS = KoboldsCandleNS
local labels = {done="Completed",active="In log",log="All in log",ready="Ready",never="Ineligible",
  locked="Locked",lost="Locked out",soon="Too low",open="Available",unknown="Unknown"}
local sides = {H="Horde",A="Alliance",both="Both"}
local order = {"open","active","ready","done","locked","soon","lost","never","unknown"}
local function tab(v,name,action,active)
  v.tabs[#v.tabs+1]={label=name,action=action,active=active}
end
local function col(label,width) return {label=label,width=width} end
local function fold(text)
  return NS.Names and NS.Names.fold(text) or string.lower(text)
end

-- The directory needs status and level, not Query's rewards, hubs, drop
-- chances and objective summaries for every quest. Resolve starters on demand.
local recordMeta={__index=function(r,k)
  if k=="folded" then
    r.folded=fold(r.name)
    return r.folded
  elseif k=="starts" and not r.checkedStart then
    local kind,id,who=NS.Model.starterOf(r.q,r.map)
    r.checkedStart=true
    if kind=="item" then r.starts="item: "..(who and who.name or "item "..id)
    elseif who then r.starts=who.name or "?" end
    return rawget(r,"starts")
  elseif k=="group" and NS.Chains and NS.Chains.index then
    local ix=NS.Chains.index(r.playerSide)
    local root=ix.comp[r.id]
    if root and ix.members[root] and #ix.members[root]>1 then r.group=root return root end
  end
end}
function NS.CompendiumQuestIndex(env)
  local W=NS.WikiQuest
  local side=W.side(env)
  local version=W.version()
  local hidden=KoboldDB and KoboldDB.hidden
  local job=W.tableState.directory
  if not job or job.side~=side or job.version~=version or job.hidden~=hidden or job.show~=env.showNotInGame then
    job={side=side,version=version,hidden=hidden,show=env.showNotInGame,rows={}}
    W.tableState.directory=job
    local ids,at,areas,levels,buckets=NS.DB.questIds(),1,{},{},{}
    local bucket=1
    function job.step()
      if at<=#ids then
        local stop=math.min(at+49,#ids)
        for i=at,stop do
          local id=ids[i]
          local q=NS.DB.quest(id,side)
          if q and not W.questHidden(id,env) then
            local zone=q.home and areas[q.home]
            if not zone then
              zone=W.zoneOf(q,env) or {}
              if q.home and zone.key==q.home then areas[q.home]=zone end
            end
            local lv=q.level or math.huge
            local list=buckets[lv]
            if not list then list={} buckets[lv]=list levels[#levels+1]=lv end
            local name=q.name or ("quest "..id)
            list[#list+1]=setmetatable({id=id,name=name,sortName=name:lower(),q=q,level=q.level,minLevel=q.minLevel,
              zoneName=zone.name,zoneKey=zone.key,map=zone.map,sideKey=q.side or "both",playerSide=side,
              state=NS.Rules.state(q,env)},recordMeta)
          end
        end
        at=stop+1
        if at>#ids then table.sort(levels) end
        return true
      end
      -- Sort a single level per slice rather than all five thousand records.
      if bucket<=#levels then
        local list=buckets[levels[bucket]]
        table.sort(list,function(a,b)
          if a.sortName~=b.sortName then return a.sortName<b.sortName end
          return a.id<b.id
        end)
        for _,r in ipairs(list) do job.rows[#job.rows+1]=r end
        bucket=bucket+1
        return true
      end
      if not NS.Model.warmNames(side,150) then return true end
      job.ready,job.step=true,nil
      return false
    end
  end
  if not job.ready then NS.Wiki.wait({step=job.step}) end
  local function title(r)
    return W.questName(r.id,env)
  end
  return {title="Quests",sections={{kind="list",loading=not job.ready,rows=job.ready and job.rows or {},
    columns={{key="name",text=title}},tip=function(r) return {{text=title(r).."  #"..r.id}} end}}}
end
local function base(ctx,title)
  local s=ctx.state
  local function change(key,value)
    s[key],s.scroll,s.cursor=value,0,nil
    ctx.refresh()
  end
  local v={title=title,rows={},tabs={},scroll=s.scroll or 0,empty="No matching quests. Try Reset.",
    filter={value=s.text or "",placeholder="Quest name or ID",change=function(t) change("text",t) end}}
  return v,change
end

-- Resolve the native same-name tags only for the rows in the viewport.
local rowMeta={__index=function(row,k)
  if k=="label" then
    local r=row.record
    row.label=row.nameOf and row.nameOf(r) or r.name or ("Quest #"..r.id)
    return row.label
  elseif k=="icon" and row.record.group then
    row.icon="Interface\\AddOns\\KoboldsCandle\\Art\\chain.tga"
    return row.icon
  elseif k=="action" then
    row.action={kind="quest",id=row.record.id}
    return row.action
  elseif k=="cells" then
    local r=row.record
    row.cells={row.level==-1 and "Scales" or tostring(row.level or "?"),r.zoneName or "Unknown",
      sides[r.sideKey or "both"] or "Unknown",labels[r.state] or "Unknown"}
    return row.cells
  elseif k=="preview" and row.context then
    row.preview=function()
      row.context.state.previewQuest=row.record.id
      row.context.refresh()
    end
    return row.preview
  elseif k=="tip" then
    row.tip=row.label.."  #"..row.record.id.."\n"..table.concat(row.cells," · ")..
      (row.record.starts and "\nStarts with "..row.record.starts or "")..(row.preview and "\nRight-click to preview" or "")
    return row.tip
  end
end}
local function matches(r,term,numeric,words)
  if numeric then return r.id==numeric end
  if term=="" then return true end
  local name=r.folded
  if not name then name=fold(r.name or "") end
  if name:find(term,1,true) then return true end
  if not words or #words<2 then return false end
  for _,word in ipairs(words) do if not name:find(word,1,true) then return false end end
  return true
end

-- Sort a view-owned array, never the live WikiQuest index.
local function sortable(ctx,v,mode)
  local s=ctx.state
  v.rowHeight=19
  for i,c in ipairs(v.columns or {}) do
    local active=s[mode]==i
    c.action=function()
      s[mode.."Desc"]=active and not s[mode.."Desc"] or false
      s[mode],s.scroll=i,0
      ctx.refresh()
    end
    if active then
      local desc=s[mode.."Desc"]
      c.label=c.label..(desc and " -" or " +")
      for j,r in ipairs(v.rows) do
        local t=i==1 and (r.record and r.record.name or r.label) or r.cells[i-1]
        if mode=="localSort" and i>=3 then t=i==3 and (r.record.starts or "") or r.cells[4] end
        if mode=="zoneSort" and i==4 then t=r.n end
        r.ordinal,r.sortValue=j,tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):lower()
        r.sortNumber=tonumber(r.sortValue:match("^(%d+)"))
      end
      table.sort(v.rows,function(a,b)
        if desc then a,b=b,a end
        local x,y=a.sortNumber or -1,b.sortNumber or -1
        if x~=y then return x<y end
        if a.sortValue~=b.sortValue then return a.sortValue<b.sortValue end
        return a.ordinal<b.ordinal
      end)
    end
  end
end

local function preview(ctx,v,section)
  if section.tip then v.onCursor=function(row) if row and row.preview then row.preview() end end end
  if not section.tip or ctx.small and not ctx.state.previewQuest then return end
  local chosen=v.rows[1]
  if ctx.state.previewQuest then
    if ctx.small then chosen=nil end
    for _,row in ipairs(v.rows) do
      if row.record.id==ctx.state.previewQuest then chosen=row break end
    end
  end
  if not chosen then return end
  chosen.selected=true
  local r=chosen.record
  local W=NS.WikiQuest
  local lines={{label="Open quest  #"..r.id.." · "..W.tagWord(r.q and r.q.tag),action=chosen.action},
    "Level "..chosen.cells[1].." · "..chosen.cells[3].." · "..chosen.cells[4],
    chosen.cells[2]}
  if r.group then
    lines[#lines+1]={label="View quest chain",action={kind="quest",id=r.id,tab="chain"}}
  end
  if ctx.small then
    table.insert(lines,1,{label="Close preview",action=function() ctx.state.previewQuest=nil ctx.refresh() end})
  end
  -- Resolve the same live prerequisite, objective, reward and giver links as
  -- the NPC view, but only for the selected quest. Never mutate the player.
  local env=W.env()
  local record=W.npcRow(r.id,env)
  local starts,requirements,rewards,objectives,turnIn,follow={},{},{},{},{},{}
  local groups={Starts=starts,Requires=requirements,Objective=objectives,Needs=objectives,
    ["Turn in"]=turnIn,["Follow-up"]=follow}
  if r.minLevel and r.minLevel>0 then requirements[1]="Minimum level "..r.minLevel end
  local any=r.q and r.q.preAny and #r.q.preAny>0
  for _,d in ipairs(W.npcDetails(record,env)) do
    if d.label~="" and d.label~="Level" and not (d.label=="Coin" and record.money==0) then
      local group=groups[d.label] or rewards
      local prefix=(group==rewards or d.label=="Needs") and d.label.." · " or
        (d.label=="Requires" and any and "One option · " or "")
      local line=prefix..d.value
      group[#group+1]={label=line,tip=line,action=d.link,item=d.link and d.link.kind=="item" and d.link.id or nil}
    end
  end
  if #starts==0 then starts[1]={label=r.starts or "Unknown",action=section.link and section.link(r,"giver")} end
  if #objectives==0 and record.objective then objectives[1]=record.objective end
  local function part(title,group,optional)
    if optional and #group==0 then return end
    lines[#lines+1]={label=title,section=true}
    if #group==0 then lines[#lines+1]="None recorded" end
    for _,entry in ipairs(group) do lines[#lines+1]=entry end
  end
  part("Starts at",starts)
  part("Requirements",requirements)
  part("Rewards",rewards)
  part("Objective",objectives,true)
  part("Turn in",turnIn,true)
  part("Follow-up quests",follow,true)
  lines[#lines+1]="Right-click another quest to preview."
  v.detail={key="quest-"..r.id,title=chosen.label,lines=lines}
end

local floor,max,min=math.floor,math.max,math.min
local S=NS.Skin
local paper,gold,muted={.93,.86,.73},{1,.79,.39},{.72,.70,.63}
local band,ink,selected={.16,.125,.08},{.069,.06,.049},{.25,.18,.09}
local function put(o,p,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  o:SetSize(max(1,w),max(1,h))
  o:Show()
end
local function button(p,i,x,y,w,h,action,tip,bg)
  local b=p.buttons[i]
  if not b then
    b=CreateFrame("Button",nil,p)
    b.fill=S.rect(b,ink)
    b.fill:SetAllPoints(b)
    b.hilite=S.rect(b,gold,"HIGHLIGHT",0,.13)
    b.hilite:SetAllPoints(b)
    b.labels={}
    b:SetScript("OnEnter",function() if b.tip then S.tipShow(b,{b.tip}) end end)
    b:SetScript("OnLeave",function() S.tipHide() end)
    b:SetScript("OnClick",function() S.tipHide() if b.run then b.run() end end)
    p.buttons[i]=b
  end
  b.run,b.tip=action,tip
  for _,fs in ipairs(b.labels) do fs:Hide() end
  if b.track then b.track:Hide() b.span:Hide() b.tick:Hide() end
  S.fill(b.fill,bg or ink)
  put(b,p,x,y,w,h)
  return b
end
local function label(b,i,x,w,text,colour,align)
  local fs=b.labels[i] or S.text(b,"line")
  b.labels[i]=fs
  NS.Panel.fitText(fs,text,w-7)
  S.ink(fs,colour or paper)
  fs:SetJustifyH(align or "LEFT")
  put(fs,b,x+3,0,w-6,b:GetHeight())
end

-- Commit a typed level once, so typing "40" never rebuilds the index at 4.
local function criteria(ctx,v,change,level,counts)
  local s=ctx.state
  v.bandHeight,v.bandKey=29,"questCriteria"
  v.band=function(host,w)
    host.buttons=host.buttons or {}
    for _,b in pairs(host.buttons) do b:Hide() end
    local function entry(key,x,value)
      local e=host[key]
      if not e then
        e=CreateFrame("EditBox",nil,host)
        host[key]=e
        e:SetAutoFocus(false)
        S.font(e,"input")
        S.rect(e,ink):SetAllPoints(e)
        S.edge(e,S.C.edge)
        S.call(e,"SetNumeric",true)
        S.call(e,"SetMaxLetters",2)
        S.call(e,"SetTextInsets",7,2,0,0)
        e:SetScript("OnEditFocusGained",function(box) box:HighlightText() end)
        e:SetScript("OnEnterPressed",function(box) box.submit() end)
        e:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
        e:SetScript("OnEditFocusLost",function(box) box:SetText(box.saved) end)
      end
      e.saved=tostring(value or "")
      e:SetText(e.saved)
      put(e,host,x,0,38,24)
      e.submit=function()
        local n=tonumber(e:GetText())
        e:ClearFocus()
        if n then n=max(1,min(n,NS.Xp and NS.Xp.MAX_LEVEL or 60)) end
        if key=="level" then
          if not n or n==level then return end
          s.zone,s.zoneScroll,s.camp=nil,nil,nil
        end
        change(key,n)
      end
    end
    for _,k in ipairs({"level","lo","hi"}) do
      if host[k] and (k=="level")~=(s.bands==true) then host[k]:Hide() end
    end
    label(button(host,"caption",0,0,53,24),1,0,53,"Level",gold)
    local x=98
    if s.bands then
      entry("level",54,level)
    else
      entry("lo",54,s.lo)
      label(button(host,"dash",93,0,17,24),1,0,17,"–",muted)
      entry("hi",111,s.hi)
      x=155
    end
    local keys={"all"}
    if s.status=="log" then keys[2]="log" end
    for _,key in ipairs(order) do if counts[key] or s.status==key then keys[#keys+1]=key end end
    local cw=min(132,floor((w-x)/#keys))
    for i,key in ipairs(keys) do
      local value=key~="all" and key or nil
      local title=(labels[key] or "All").." "..(counts[key] or 0)
      local active=s.status==value
      local b=button(host,i,x,0,cw-2,24,function()
        s.camp=nil
        change("status",value)
      end,title,active and selected or band)
      label(b,1,0,cw-2,title,active and gold or paper,"CENTER")
      x=x+cw
    end
  end
end

-- The bar encodes the zone's entire range. The count only includes matches.
local function range(b,x,w,z,level)
  if not b.track then
    b.track=S.rect(b,{.21,.18,.13},"BORDER")
    b.span=S.rect(b,{.77,.52,.19},"ARTWORK")
    b.tick=S.rect(b,{1,.95,.67},"OVERLAY")
  end
  local function pos(n) return floor((max(1,min(n,60))-1)*(w-1)/59) end
  put(b.track,b,x,8,w,4)
  put(b.span,b,x+pos(z.start),6,max(2,pos(z.finish)-pos(z.start)),8)
  put(b.tick,b,x+pos(level),2,1,15)
end

local function mapList(ctx,v,zones,zone,level)
  local s=ctx.state
  local grouped=not zone
  local map=tonumber((zone or ""):match("^m(%d+)$"))
  local world=s.bands
  local marks={}
  local data={zones={},env={level=level},sides=v.sides}
  if world then
    -- Show the whole atlas when a filter removes every quest from a zone.
    -- The table remains a list of matches, including places without artwork.
    local pd=NS.WikiPlaceData
    local all={}
    for _,continent in ipairs(pd and pd.CONTINENTS or {}) do
      for _,z in ipairs(pd.contZones(continent.map)) do
        if not pd.hidden(z.key) then all[z.key]=z end
      end
    end
    for k,z in pairs(all) do
      if not zones[k] then
        local key=k
        local pin={map=z.map,key=key,name=z.name,side=pd.zoneSide(key),tip="No matching quests",
          action=function()
            if grouped then s.zoneScroll=s.scroll or 0 end
            s.zone,s.scroll,s.cursor=key,0,nil
            ctx.refresh()
          end}
        data.zones[#data.zones+1]=pin
        if key==zone then data.zone=pin end
      end
    end
    for k,z in pairs(zones) do
      local id=tonumber(k:match("^m(%d+)$"))
      if id then
        local pin={key=k,map=id,name=z.label,action=z.action,side=NS.WikiPlaceData and NS.WikiPlaceData.zoneSide(k),tip=z.n.." matching quests"}
        data.zones[#data.zones+1]=pin
        if k==zone then data.zone=pin end
      end
    end
  elseif map and NS.Model then
    for _,r in ipairs(v.rows) do
      local q=r.record
      local _,_,_,at,x,y=NS.Model.starterOf(q.q,map)
      if at==map and x and y then
        marks[#marks+1]={id=q.id,name=r.label,x=x,y=y,tip=(q.starts or "Unknown").." · "..r.label}
      end
    end
    if s.camp then
      local filtered={}
      for _,r in ipairs(v.rows) do if s.camp[r.record.id] then filtered[#filtered+1]=r end end
      v.rows=filtered
      v.subtitle=v.subtitle.." · "..#filtered.." at pin"
    end
  end
  if grouped and s.areaType then
    local filtered,total={},0
    for _,z in ipairs(v.rows) do
      local rec=NS.WikiPlaceData.zone(z.key)
      local instance=rec and (rec.kind=="dungeon" or rec.kind=="raid") or false
      if instance==(s.areaType=="instances") then
        filtered[#filtered+1]=z
        total=total+z.n
      end
    end
    v.rows=filtered
    v.subtitle=total.." quests · Level "..level.." · Current status"
  end
  v.world,v.marks=data,marks
  v.customKey="questlist"
  v.custom=function(host,w,h)
    host.buttons=host.buttons or {}
    local pane=floor(w*.43)
    local left=pane+10
    local width=w-left-7
    local mh=min(h-31,floor(pane*(world and 668/850 or .667)))
    host.atlas=host.atlas or CreateFrame("Frame",nil,host)
    host.localMap=host.localMap or CreateFrame("Frame",nil,host)
    host.atlas:Hide()
    host.localMap:Hide()
    if host.unbind then host.unbind() host.unbind=nil end
    host:SetScript("OnUpdate",nil)
    if world then
      -- Direct entry need not pass through Home. Finish shared map ranges
      -- incrementally here too, otherwise its labels stay at '?' forever.
      local levels=NS.WikiPlaceData.levelIndex()
      if not levels.ready then
        local clock=type(debugprofilestop)=="function" and debugprofilestop
        host:SetScript("OnUpdate",function()
          local start=clock and clock()
          for i=1,8 do
            if levels.ready or not levels.step() then
              host:SetScript("OnUpdate",nil)
              ctx.refresh()
              return
            end
            if not start or clock()-start>=2 then break end
          end
        end)
      end
      put(host.atlas,host,0,0,pane,mh)
      NS.CompendiumHomeMap.draw(host.atlas,pane,mh,data,ctx)
    elseif map then
      put(host.localMap,host,0,0,pane,mh)
      local spec={map=map}
      NS.WikiMap.embed(spec,marks,{},"Quests")
      if NS.WikiMap.thumb(host.localMap,spec) then
        host.unbind=NS.CompendiumPlaces.bind(host.localMap,function(pin)
          s.camp,s.scroll=pin.group,0
          ctx.refresh()
        end)
      end
    end
    for i=1,3 do if host.buttons["choice"..i] then host.buttons["choice"..i]:Hide() end end
    local fw=grouped and floor(pane*.36) or map and floor(pane*.56) or pane
    local footer=button(host,"map",0,mh+4,fw,24,function()
      if s.camp then s.camp,s.scroll=nil,0 ctx.refresh()
      else NS.CompendiumMap.open(map) end
    end,nil,band)
    label(footer,1,0,fw,s.camp and "Show all quest starts" or "Open world map",gold,"CENTER")
    if grouped then
      local x=fw+3
      for i,pair in ipairs({{"All",nil, .23},{"Zones","zones",.31},{"Instances","instances",.46}}) do
        local key=pair[2]
        local cw=floor((pane-fw-9)*pair[3])
        local choice=button(host,"choice"..i,x,mh+4,cw,24,function()
          s.areaType,s.scroll,s.cursor=key,0,nil
          ctx.refresh()
        end,nil,s.areaType==key and selected or ink)
        label(choice,1,0,cw,pair[1],s.areaType==key and gold or paper,"CENTER")
        x=x+cw+3
      end
    elseif map then
      local choice=button(host,"choice1",fw+3,mh+4,pane-fw-3,24,function()
        ctx.activate({kind="place",id=map})
      end,nil,band)
      label(choice,1,0,pane-fw-3,"Zone overview",gold,"CENTER")
    end
    local cols=grouped and {floor(width*.39),65,width-floor(width*.39)-112,47}
      or {floor(width*.48),53,width-floor(width*.48)-130,77}
    local step=20
    local visible=floor((h-24)/step)
    local limit=max(0,#v.rows-visible)
    local function paint(top)
      top=max(0,min(limit,top))
      v.scroll=top*step
      v.onScroll(v.scroll)
      for i=1,4 do
        local c=v.columns[i]
        local x=0
        for j=1,i-1 do x=x+cols[j] end
        local head=button(host,"head"..i,left+x,0,cols[i]-1,23,c.action,nil,band)
        if grouped and i==3 then
          label(head,1,0,23,"1",gold)
          label(head,2,23,cols[i]-46,"Level "..level,gold,"CENTER")
          label(head,3,cols[i]-25,25,"60",gold,"RIGHT")
        else label(head,1,0,cols[i],c.label,gold) end
      end
      for i,b in ipairs(host.buttons) do b:Hide() b.run=nil end
      if #v.rows==0 then label(button(host,1,left,25,width,28),1,0,width,v.empty,muted) end
      for i=1,min(visible,#v.rows-top) do
        local at=top+i
        local r=v.rows[at]
        local b=button(host,i,left,24+(i-1)*step,width,step-1,function()
          s.cursor=at
          ctx.activate(r.action)
        end,r.tip,s.cursor==at and selected or i%2==0 and ink or {.10,.082,.061})
        label(b,1,0,cols[1],r.label)
        label(b,2,cols[1],cols[2],r.cells[1],gold)
        local x=cols[1]+cols[2]
        if grouped then range(b,x+3,cols[3]-6,r,level)
        else label(b,3,x,cols[3],r.record.starts or "Unknown",muted) end
        label(b,4,x+cols[3],cols[4],grouped and r.cells[2] or r.cells[4],grouped and gold or muted)
      end
      host.grip=host.grip or S.rect(host,gold)
      if limit>0 then
        local gh=max(16,floor((h-24)*visible/#v.rows))
        put(host.grip,host,w-5,24+floor((h-24-gh)*top/limit),4,gh)
      else host.grip:Hide() end
    end
    host:EnableMouseWheel(true)
    host:SetScript("OnMouseWheel",function(_,d) paint(floor(v.scroll/step)-d*3) end)
    v.onKey=function(key)
      local top=floor(v.scroll/step)
      if key=="ENTER" then
        local r=v.rows[s.cursor or top+1]
        if r then ctx.activate(r.action) end
      else
        s.cursor=max(1,min(#v.rows,(s.cursor or top)+(key=="UP" and -1 or 1)))
        paint(max(s.cursor-visible,min(top,s.cursor-1)))
      end
    end
    paint(floor(v.scroll/step))
  end
end

local function kindOf(r)
  return NS.WikiQuest.tagWord(r.q and r.q.tag)
end

-- Use the shell's searchable list for long choices. The menu has its own
-- query so choosing a zone or typing a level preserves the quest text.
local function options(ctx,v,rows,change)
  local s=ctx.state
  local menu=s.menu
  local function option(label,key,value)
    v.rows[#v.rows+1]={label=label,selected=s[key]==value,action=function()
      s.menu,s.findOption=nil,nil
      change(key,value)
    end}
  end
  v.filter=nil
  if menu=="status" then
    option("Any status","status")
    for _,key in ipairs(order) do option(labels[key],"status",key) end
    option(labels.log,"status","log")
  elseif menu=="more" then
    v.columns={col("Chain membership and quest type",1)}
    option("Any chain status","chain")
    option("In a chain","chain",true)
    option("No chain","chain",false)
    option("Any type","kind")
    local kinds,seen={},{}
    for _,r in ipairs(rows) do
      local name=kindOf(r)
      if not seen[name] then kinds[#kinds+1]=name seen[name]=true end
    end
    table.sort(kinds)
    for _,name in ipairs(kinds) do option(name,"kind",name) end
    v.rows[#v.rows+1]={label="Progress by zone",action={kind="questProgress",variant="zone"}}
  else
    local term=fold(s.findOption or "")
    v.filter={value=s.findOption or "",placeholder=menu=="zone" and "Find a zone" or "Find a level",
      change=function(t) change("findOption",t) end}
    if menu=="zone" then
      local zones,seen={},{}
      for _,r in ipairs(rows) do
        local key,name=r.zoneKey or "",r.zoneName or "Unknown"
        if not seen[key] and fold(name):find(term,1,true) then
          zones[#zones+1]={key=key,name=name}
          seen[key]=true
        end
      end
      table.sort(zones,function(a,b) return a.name<b.name end)
      if term=="" then option("All zones","zone") end
      for _,z in ipairs(zones) do option(z.name,"zone",z.key) end
    else
      if term=="" then option(menu=="lo" and "No minimum" or "No maximum",menu) end
      for lv=1,(NS.Xp and NS.Xp.MAX_LEVEL or 60) do
        if term=="" or tonumber(term)==lv then option(tostring(lv),menu,lv) end
      end
    end
  end
  v.empty="No matching choices."
end

local function index(ctx)
  local s,m=ctx.state,ctx.model
  local section=m.sections and m.sections[1]
  local v,change=base(ctx,"Quests")
  v.compactHeader=2
  if not section or not section.rows then v.empty=m.lead or "Quest data unavailable." return v end
  if section.loading then v.empty="Loading quests…" return v end
  local level=s.level or NS.WikiQuest.env().level
  local low,high
  if s.bands and level and NS.ZoneOffer then low,high=NS.ZoneOffer.band(level) end
  -- The design's green through orange survey is a preview only. Retain the
  -- native narrower survey as an option and never change live quest status.
  if s.bands and level and NS.Now and not s.narrow then
    low,high=max(1,level-floor(level/10)-4),level+4
  end
  local zone=ctx.variant or s.zone
  local grouped=s.bands and not zone
  v.sides=NS.CompendiumShell.sides(s.side or "both",function(side) change("side",side) end)
  local function picker(label,key)
    tab(v,label,function()
      s.findOption=nil
      change("menu",s.menu~=key and key or nil)
    end,s.menu==key)
  end
  tab(v,"All quests",function() s.menu=nil change("bands",false) end,not s.bands)
  tab(v,"At my level",function() s.zone,s.menu,s.camp=nil,nil,nil change("bands",true) end,s.bands)
  if s.bands and level then
    local function shift(n)
      if n~=level then s.zone,s.zoneScroll,s.camp=nil,nil,nil change("level",n) end
    end
    tab(v,"Level -",function() shift(math.max(1,level-1)) end)
    tab(v,"Level +",function() shift(math.min(NS.Xp and NS.Xp.MAX_LEVEL or 60,level+1)) end)
    tab(v,s.narrow and "Narrow range" or "Green to orange",function() change("narrow",not s.narrow) end,true)
    if s.zone then
      tab(v,"< Zones",function() s.zone,s.menu,s.cursor,s.scroll=nil,nil,nil,s.zoneScroll or 0 ctx.refresh() end)
    end
  elseif not s.bands then
    if not ctx.variant then picker("Zone","zone") end
    picker(s.lo and "Min "..s.lo or "Min level","lo")
    picker(s.hi and "Max "..s.hi or "Max level","hi")
  end
  picker(labels[s.status] or "Any status","status")
  picker("More","more")
  tab(v,"Reset all",ctx.variant and {kind="quests"} or function()
    s.text,s.zone,s.level,s.side,s.status,s.menu,s.zoneScroll=nil,nil,nil,nil,nil,nil,nil
    s.areaType,s.localSort,s.narrow=nil,nil,nil
    s.camp,s.previewQuest,s.questSort,s.zoneSort=nil,nil,nil,nil
    s.lo,s.hi,s.chain,s.kind,s.findOption=nil,nil,nil,nil,nil
    change("bands",s.bands or false)
  end)
  if zone and (ctx.variant or s.bands) and tostring(zone):match("^m%d+$") and NS.CompendiumMap and NS.CompendiumMap.open then
    tab(v,"Map",function() NS.CompendiumMap.open(zone) end)
  end
  if s.menu then
    options(ctx,v,section.rows,change)
    return v
  end
  if s.bands and not (level and (low or NS.Now and NS.Now.isNear)) then v.empty="Level range unavailable." return v end
  local term=fold((s.text or ""):match("^%s*(.-)%s*$"))
  local words={}
  for word in term:gmatch("%S+") do words[#words+1]=word end
  local numeric=tonumber(term:match("^#?(%d+)$"))
  local zones,nameOf={},nil
  for _,c in ipairs(section.columns or {}) do if c.key=="name" then nameOf=c.text end end
  local count,area=0,nil
  local counts={all=0}
  local localList=s.bands or ctx.variant and ctx.variant:match("^m%d+$")
  local canPreview=not localList and section.tip and ctx
  for _,r in ipairs(section.rows) do
    local side,lv=r.sideKey or "both",r.level
    if (r.zoneKey or "")==zone then area=r.zoneName or "Unknown" end
    if s.bands and lv and lv<0 then lv=level end
    local near=s.bands and ((low and lv and lv>=low and lv<=high) or (not low and NS.Now.isNear(r,level)))
    local state=labels[r.state] and r.state or "unknown"
    if (not zone or s.bands or (r.zoneKey or "")==zone)
      and (not s.side or s.side=="both" or side=="both" or side==s.side)
      and (not s.bands or (near and (r.minLevel or 0)<=level))
      and (s.bands or ((not s.lo or lv and lv>=s.lo) and (not s.hi or lv and lv>0 and lv<=s.hi)))
      and (s.chain==nil or (r.group~=nil)==s.chain)
      and (not s.kind or kindOf(r)==s.kind)
      and matches(r,term,numeric,words) then
      local show=not zone or (r.zoneKey or "")==zone
      if show then
        counts.all=counts.all+1
        counts[state]=(counts[state] or 0)+1
        if state=="active" or state=="ready" then counts.log=(counts.log or 0)+1 end
      end
      if not s.status or state==s.status or s.status=="log" and (state=="active" or state=="ready") then
      if show then count=count+1 end
      local name=r.zoneName or "Unknown"
      if s.bands then
        local key=r.zoneKey or ""
        local z=zones[key]
        if not z then
          z={label=name,n=0,lo=lv,hi=lv,available=0}
          z.key=key
          z.action=function() if grouped then s.zoneScroll=s.scroll or 0 end change("zone",key) end
          zones[key]=z
          if grouped then v.rows[#v.rows+1]=z end
        end
        z.n,z.lo,z.hi=z.n+1,math.min(z.lo,lv),math.max(z.hi,lv)
        if state=="open" then z.available=z.available+1 end
      end
      if not grouped and show then
        v.rows[#v.rows+1]=setmetatable({record=r,nameOf=nameOf,level=lv,context=canPreview},rowMeta)
      end
      end
    end
  end
  criteria(ctx,v,change,level,counts)
  if grouped then
    v.columns={col("Zone",4),col("Levels",1.6),col("Range",2),col("Qty",1.5)}
    for _,z in ipairs(v.rows) do
      z.cells={z.lo==z.hi and tostring(z.lo) or z.lo.."–"..z.hi,tostring(z.n),tostring(z.available)}
      local levels=NS.WikiPlaceData and NS.WikiPlaceData.levels(z.key)
      z.start,z.finish=levels and levels.lo or z.lo,levels and levels.hi or z.hi
      z.cells[1]=z.start==z.finish and tostring(z.start) or z.start.."–"..z.finish
      z.tip=z.label.." · "..z.n.." quests · "..z.available.." available now"
    end
    table.sort(v.rows,function(a,b)
      if a.start~=b.start then return a.start<b.start end
      if a.finish~=b.finish then return a.finish<b.finish end
      return a.label<b.label
    end)
    sortable(ctx,v,"zoneSort")
    v.columns[3].action=nil
  else
    if s.bands or ctx.variant and ctx.variant:match("^m%d+$") then
      v.columns={col("Quest",5),col("Level",1),col("Starts",2.6),col("Status",1.65)}
    else
      v.columns={col("Quest",5),col("Level",1),col("Zone",2.6),col("Side",1.4),col("Status",1.65)}
    end
    sortable(ctx,v,(s.bands or ctx.variant and ctx.variant:match("^m%d+$")) and "localSort" or "questSort")
  end
  v.subtitle=(zone and area and area.." · " or "")..count..
    (not localList and count~=#section.rows and (" of "..#section.rows.." quests") or count==1 and " quest" or " quests")..
    (s.kind and " · "..s.kind or "")..(s.chain==nil and "" or s.chain and " · In a chain" or " · No chain")..
    (s.bands and (" · Level "..level..(low and "" or " ±3").." · Current status") or "")
  if not s.bands and s.lo and s.hi and s.lo>s.hi then v.empty="Minimum level exceeds maximum." end
  if s.bands and zone and #v.rows==0 then v.empty="No matching quests here at level "..level.."." end
  if s.bands or ctx.variant and ctx.variant:match("^m%d+$") then mapList(ctx,v,zones,zone,level)
  else preview(ctx,v,section) end
  if #section.rows==0 then v.empty=section.empty or m.sub or "Quest data unavailable." end
  return v
end

local function offers(ctx)
  local v,change=base(ctx,"At my level")
  local s,offers=ctx.state,ctx.model.offers
  local book=offers and offers.book
  tab(v,"All quests",{kind="quests"})
  tab(v,"Zones",function()
    s.returned,s.offer,s.text,s.scroll=true,nil,s.zoneText,s.zoneScroll or 0
    ctx.refresh()
  end,not s.offer and (s.returned or not ctx.id))
  if not book then
    v.empty=ctx.model.lead or (offers and offers.pending and "Comparing zones…" or "Quest data unavailable.")
    return v
  end
  local key=s.offer or (not s.returned and ctx.id)
  local z=book.byZone[key]
  local term=fold(s.text or "")
  if z then
    local mode=s.offerMode or "now"
    for _,pair in ipairs({{"now","Available now"},{"level","Needs levels"},{"earlier","Needs quests"}}) do
      local name,title=pair[1],pair[2]
      if name=="now" or book.low then
        tab(v,title.." ("..z[name].n..")",function() s.text=nil change("offerMode",name) end,mode==name)
        if mode==name then v.subtitle=z.name.." · "..title end
      end
    end
    v.columns={col("Quest",4),col("Level",1),col("Starts with",2.5),col("Pickup",2.5),
      col(mode=="earlier" and "Path" or "Requirement",2)}
    for _,r in ipairs(NS.WikiQuest.offerList(book,z,mode).rows) do
      if matches(r,term,tonumber(term)) then
        v.rows[#v.rows+1]={label=r.name,cells={tostring(r.level or "?"),r.giver,r.pickup,r.action or r.status},
          action={kind="quest",id=r.id}}
      end
    end
  else
    v.subtitle=ctx.model.sub
    v.filter.placeholder="Find a zone"
    v.columns={col("Zone",4),col("Available now",2)}
    if book.low then
      v.columns[3],v.columns[4]=col("Needs levels",2),col("Needs quests",2)
    end
    for _,entry in ipairs(book.zones) do
      if fold(entry.name):find(term,1,true) then
        local id=entry.key
        local cells={tostring(entry.now.n)}
        if book.low then cells[2],cells[3]=tostring(entry.level.n),tostring(entry.earlier.n) end
        v.rows[#v.rows+1]={label=entry.name,cells=cells,action=function()
          s.zoneText,s.zoneScroll,s.text=s.text,s.scroll,nil
          s.offerMode=nil
          change("offer",id)
        end}
      end
    end
  end
  if s.offerMode~="earlier" or not z then sortable(ctx,v,z and "offerSort" or "regionSort") end
  return v
end

NS.Redesign.register("QuestList",function(ctx)
  if ctx.kind=="offers" then return offers(ctx) end
  if ctx.kind=="questProgress" then
    local v=NS.CompendiumModel.make(ctx)
    local s=ctx.state
    v.filter={value=s.text or "",placeholder=ctx.variant=="chains" and "Find a chain" or "Find a zone",
      change=function(t) s.text,s.scroll=t,0 ctx.refresh() end}
    local found={}
    for _,r in ipairs(v.rows) do
      if fold(r.label.." "..table.concat(r.cells or {}," ")):find(fold(s.text or ""),1,true) then found[#found+1]=r end
    end
    v.rows=found
    if ctx.variant=="chains" and v.columns[7] then
      -- Keep the full journey in the tooltip, including every intermediate zone.
      table.remove(v.columns,6)
      v.columns[1].width,v.columns[2].width=360,240
      v.columns[3].width,v.columns[6].width=90,185
      if ctx.small then table.remove(v.columns,5) end
      for _,r in ipairs(found) do
        if r.cells[5] then
          r.tip=(r.tip or r.label).."\n"..r.cells[4].." · "..r.cells[5]
          table.remove(r.cells,5)
          if ctx.small then table.remove(r.cells,4) end
        end
      end
    elseif v.columns[8] then
      v.columns[8]=nil
      for _,r in ipairs(found) do
        if r.cells[7] then r.tip=(r.tip or r.label).."\n"..r.cells[7] r.cells[7]=nil end
      end
    end
    sortable(ctx,v,"progressSort")
    tab(v,"All quests",{kind="quests"})
    tab(v,"Zones",{kind="questProgress",variant="zone"},ctx.variant~="chains")
    tab(v,"Chains",{kind="questProgress",variant="chains"},ctx.variant=="chains")
    return v
  end
  return index(ctx)
end)
